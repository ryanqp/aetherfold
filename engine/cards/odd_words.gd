extends RefCounted
## The last readers asked, after ShortWords: sentences only a few cards have. `chain` reads those that need their neighbours. Most are other
## words for something an older effect does; the rest are in engine/abilities/short_effects.gd (ShortEffects).
## No class_name: preload it (OddWords).

const NUM := "(an?|one|two|three|four|five|six|seven|eight|nine|ten|\\d+|x)"


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _sub(pattern: String, s: String, to: String) -> String:
	return RegEx.create_from_string("(?i)" + pattern).sub(s, to, true)


static func _what(r: OracleIr, phrase: String) -> Dictionary:
	return r.ShortWords._what(r, phrase)


static func sentence(r: OracleIr, s: String) -> bool:
	for reader in [_reworded, _to_it, _either, _drawn, _everyone, _own_place, _that_card, _held, _shown_hand]:
		var e0 := r._effects.size()
		var t0 := r._targets.size()
		if (reader as Callable).call(r, s):
			return true
		r._effects.resize(e0)
		r._targets.resize(t0)
	return false


static func _add(r: OracleIr, kind: String, p: Dictionary) -> bool:
	r._effects.append({"kind": kind, "params": p})
	return true


## The same thing in words another reader knows (only what depends on where the sentence stands; the rest is MoreWords.SAME).
static func _reworded(r: OracleIr, s: String) -> bool:
	## "Remove two +1/+1 counters from ~: It gets +4/+4 until end of turn.", "you may tap him"
	var m := _m("^(it|he|she) ((?:gets|gains|deals|becomes|can't|doesn't|fights) .+)$", s)
	if m != null and r._targets.is_empty() and r._it_ref().has("self"):
		## ("Whenever enchanted creature becomes blocked, it gets +4/+0": the creature, not the Aura)
		if r._host_event and not r._self_it:
			var e0 := r._effects.size()
			var t0 := r._targets.size()
			if not r.EventWords._with_slot(r, "that creature " + m.get_string(2), true, {"event": "OBJECT"}):
				return false
			## ("it gets +1/+1 for each other creature you control": other than that creature, not than the Equipment)
			for k in range(e0, r._effects.size()):
				_but_that((r._effects[k] as Dictionary)["params"], t0)
			return true
		return r._clause("~ " + m.get_string(2))
	m = _m("^(tap|untap|regenerate|transform|sacrifice|exile) (?:him|her)$", s)
	if m != null and r._it_ref().has("self") and not r._host_event:
		return r._clause(m.get_string(1) + " ~")
	m = _m("^return (?:him|her|it) to (?:his|her|its) owner's hand$", s)
	if m != null and r._it_ref().has("self") and not r._host_event:
		return r._clause("return ~ to its owner's hand")
	## "When it dies this turn, manifest dread.": the creature this just did something to
	m = _m("^when it (dies|leaves the battlefield) this turn, (.+)$", s)
	if m != null and r._it_ref().has("target"):
		return r._clause("when that creature %s this turn, %s" % [m.get_string(1), m.get_string(2)])
	return false


## Done to what was just named: "~ loses defender and gains trample", "It has base power and toughness 4/4.", "Remove all counters from that
## creature.", "put a loyalty counter on enchanted planeswalker"
static func _to_it(r: OracleIr, s: String) -> bool:
	var m := _m("^~ loses ([a-z ]+) and gains ([a-z ,]+)$", s)
	if m != null:
		var off := r._keywords(m.get_string(1))
		var on := r._keywords(m.get_string(2))
		if off.is_empty() or on.is_empty():
			return false
		return _add(r, "PUMP", {"self": true, "power": 0, "toughness": 0, "lose_keywords": off, "keywords": on, "duration": "PERMANENT"})
	m = _m("^(it|he|she|that creature|the creature|the token) has base power and toughness (\\d+)/(\\d+)( until end of turn)?$", s)
	if m != null:
		var who := _what(r, "that creature" if m.get_string(1).to_lower() == "the creature" else ("it" if m.get_string(1).length() < 4 else m.get_string(1)))
		if who.is_empty() or who.has("self"):
			return false
		who.merge({"base_pt": [int(m.get_string(2)), int(m.get_string(3))], "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT" if m.get_string(4) == "" else "END_OF_TURN"})
		return _add(r, "PUMP", who)
	m = _m("^remove all (?:(\\S+) )?counters from (it|that creature|that permanent|them|those creatures)$", s)
	if m != null:
		var from := _what(r, m.get_string(2))
		if from.is_empty():
			return false
		from["all"] = true
		if m.get_string(1) != "":
			from["name"] = m.get_string(1).to_lower()
		else:
			from["any_kind"] = true
		return _add(r, "REMOVE_COUNTERS", from)
	m = _m("^put %s (\\S+|first strike|double strike) counters? on (that creature|that permanent|enchanted (?:creature|permanent|planeswalker|land|artifact|vehicle))$" % NUM, s)
	if m != null:
		var on2 := _what(r, m.get_string(3))
		var n: Variant = r._amt(m.get_string(1))
		if on2.is_empty() or on2.has("self") or n == null or (n is int and int(n) <= 0) or m.get_string(2).to_lower() in ["additional", "of"]:
			return false
		on2.merge({"name": m.get_string(2).to_lower(), "n": n})
		return _add(r, "PUT_COUNTER", on2)
	## "When ~ enters, remove enchanted creature from combat."
	if _m("^remove enchanted creature from combat$", s) != null:
		return _add(r, "REMOVE_FROM_COMBAT", {"attached": true, "untap": false})
	if _m("^enchanted (?:permanent|creature|land|artifact)'s controller sacrifices it$", s) != null:
		return _add(r, "ATTACHED_ACT", {"act": "sacrifice"})
	## "Up to three target creatures can't block this turn. Destroy any of them that are Walls."
	m = _m("^(destroy|exile|tap|untap) any of them that are (.+)$", s)
	if m != null:
		var q := r._group_of(m.get_string(2))
		if q.is_empty() or not r.words_known(q):
			return false
		var any := false
		for at in r._targets.size():
			var slot: Dictionary = r._targets[at]
			if str(slot.get("kind", "")) != "PERMANENT":
				continue
			var p := {"target": at, "if_target_matches": {"query": q.duplicate(true), "target": at}}
			if m.get_string(1).to_lower() == "exile":
				p["to"] = "EXILE"
			if slot.has("times") or bool(slot.get("any_number", false)):
				p["each_target"] = at
			any = _add(r, "MOVE_ZONE" if p.has("to") else m.get_string(1).to_upper(), p)
		return any
	return false


## "Destroy all lands or all creatures.": which one is chosen as it happens (CR 608.2d).
static func _either(r: OracleIr, s: String) -> bool:
	var m := _m("^(destroy|exile|return|tap|untap) (all .+?) or (all .+)$", s)
	var said: Array = []
	if m != null:
		said = [m.get_string(1) + " " + m.get_string(2), m.get_string(1) + " " + m.get_string(3)]
	else:
		m = _m("^((?:destroy|exile|tap|untap|discard|sacrifice|draw|gain|lose|create|scry|surveil|mill|proliferate|investigate|return|put)\\b.*?),? or ((?:destroy|exile|tap|untap|discard|sacrifice|draw|gain|get|lose|create|scry|surveil|mill|proliferate|investigate|return|put)\\b.+)$", s)
		if m == null:
			return false
		said = [m.get_string(1), m.get_string(2)]
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	r._pay_links += 1
	var link := "pick_%d" % r._pay_links
	var all: Array = []
	var known := r._effects.duplicate(true)
	for i in said.size():
		## (each as if it stood alone: no "it" that means the other half)
		if not r._clause(str(said[i])) or r._targets.size() != t0 or r._effects.size() == e0 or str(r._effects.slice(e0)).contains("NOTE_UNREAD"):
			r._effects = known
			return false
		for fx in r._effects.slice(e0):
			var p: Dictionary = (fx as Dictionary)["params"]
			if p.has("if_picked") or str((fx as Dictionary)["kind"]) in ["MODAL", "REFLEXIVE", "SELF_EXILE_ON_RESOLVE"]:
				r._effects = known
				return false
			p["if_picked"] = {"link": link, "is": i}
			all.append(fx)
		r._effects.resize(e0)
	r._effects.append({"kind": "PICK_ONE", "params": {"link": link, "prompt": "Choose one.", "options": said, "able": true}})
	r._effects.append_array(all)
	return true


## "Draw a card and reveal it. If it isn't a land card, discard it."
static func _but_that(v: Variant, slot: int) -> void:
	if v is Dictionary:
		var q: Variant = (v as Dictionary).get("query")
		if q is Dictionary and bool((q as Dictionary).get("other", false)) and str((q as Dictionary).get("type", "")) == "creature":
			(q as Dictionary).erase("other")
			(q as Dictionary)["but_target"] = slot
		for k in v:
			_but_that((v as Dictionary)[k], slot)


static func _drawn(r: OracleIr, s: String) -> bool:
	if _m("^draw a card and reveal it$", s) != null:
		_add(r, "DRAW", {"n": 1})
		r._revealed_top = true
		return _add(r, "SHOW_DRAWN", {})
	if r._effects.is_empty():
		return false
	var shown := r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "SHOW_DRAWN")
	if not shown:
		return false
	var m := _m("^if (?:it|that card) (?:isn't|is not) (?:an? )?(.+?) card, (.+)$", s)
	if m != null:
		var f: Variant = r._card_filter(m.get_string(1))
		var e0 := r._effects.size()
		if not (f is Dictionary) or (f as Dictionary).is_empty() or not r._clause(m.get_string(2)) or r._effects.size() == e0:
			return false
		for k in range(e0, r._effects.size()):
			((r._effects[k] as Dictionary)["params"] as Dictionary)["if_revealed"] = {"none": [f]}
		return true
	if _m("^discard (?:it|that card)$", s) != null:
		return _add(r, "DISCARD_SHOWN", {})
	return false


## Groups: "each creature you control is no longer goaded", "Transform all Humans.", "Creatures you control gain indestructible."
static func _everyone(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:each|all) (.+?) (?:is|are) no longer (goaded|suspected)$", s)
	if m != null:
		var q := r._group_of(m.get_string(1))
		if q.is_empty() or not r.words_known(q):
			return false
		return _add(r, "GOAD" if m.get_string(2).to_lower() == "goaded" else "SUSPECT", {"each": q, "off": true})
	m = _m("^(transform|convert) (?:all|each) (.+)$", s)
	if m != null:
		var tq := r._group_of(m.get_string(2))
		if tq.is_empty() or not r.words_known(tq):
			return false
		return _add(r, "TRANSFORM", {"each": tq})
	## (no "until": they keep it)
	m = _m("^((?:other )?(?:creatures|permanents) you control) gain ([a-z ,]+)$", s)
	if m != null and r._is_spell and not r._ability_text.to_lower().contains(s.to_lower() + " until"):
		var kws := r._keywords(m.get_string(2))
		var g := r._group_of(m.get_string(1))
		if kws.is_empty() or g.is_empty() or _sub("(?:,? and |, )", m.get_string(2), "|").split("|").size() != kws.size():
			return false
		return _add(r, "PUMP", {"each": g, "power": 0, "toughness": 0, "keywords": kws, "duration": "PERMANENT"})
	## "that player untaps a land they control"
	m = _m("^(that player|target player|target opponent|each player|each opponent) untaps (?:a|up to (one|two|three|four|five)) ([a-z ]+?)s? (?:they|that player) controls?$", s)
	if m != null:
		var uq := r._general_query("target " + m.get_string(3))
		var who := r.SmallWords._who(r, m.get_string(1))
		if uq.is_empty() or uq.has("controller") or who == "" or who == "EVENT_CONTROLLER" or not r.words_known(uq):
			return false
		var p := {"act": "UNTAP", "query": uq, "n": 1 if m.get_string(2) == "" else OracleIr._num(m.get_string(2)), "who": who}
		if m.get_string(2) == "":
			p["must"] = true
		return _add(r, "DO_SOME", p)
	## "Whenever a land enters, tap all lands its controller controls."
	m = _m("^(tap|untap) all ([a-z ]+?)s its controller controls$", s)
	if m != null and r._targets.is_empty() and r._other_it and not r._self_it and not r._host_event:
		var hq := r._general_query("target " + m.get_string(2))
		if hq.is_empty() or hq.has("controller"):
			return false
		hq = hq.duplicate(true)
		hq["controller"] = "TRIGGER_PLAYER"
		return _add(r, m.get_string(1).to_upper() + "_EACH", {"query": hq})
	return false


## "Put ~ on the bottom of its owner's library." (the spell's own last words)
static func _own_place(r: OracleIr, s: String) -> bool:
	if _m("^put ~ on the bottom of its owner's library$", s) != null and r._is_spell:
		return _add(r, "SELF_SHUFFLE_ON_RESOLVE", {"where": "BOTTOM"})
	return false


## "Choose target artifact card in your graveyard. You may cast that card this turn.", "any number of target players each mill that many cards",
## "exile any number of target players' graveyards"
static func _that_card(r: OracleIr, s: String) -> bool:
	if _m("^you may (?:cast|play) (?:that|the chosen) card this turn$", s) != null:
		var at := r._last_slot(range(r._targets.size()), ["CARD_IN_ZONE"])
		if at < 0 or not str(((r._targets[at] as Dictionary)["query"] as Dictionary).get("controller", "")) in ["SOURCE_CONTROLLER"] \
				or str(((r._targets[at] as Dictionary)["query"] as Dictionary).get("zone", "")) != "GRAVEYARD":
			return false
		return _add(r, "PERMIT_GRAVEYARD_CAST", {"target": at})
	var m := _m("^any number of target players each (mill|draw) (.+) cards$", s)
	if m != null:
		var n: Variant = r._that_much() if m.get_string(2).to_lower() == "that many" else r._amt(m.get_string(2))
		if n == null:
			return false
		r._targets.append({"kind": "PLAYER", "count": 1, "id": r._targets.size(), "optional": true, "any_number": true})
		var slot := r._targets.size() - 1
		return _add(r, m.get_string(1).to_upper(), {"n": n, "who": "TARGET_%d" % slot, "each_target": slot})
	if _m("^exile any number of target players' graveyards$", s) != null:
		r._targets.append({"kind": "PLAYER", "count": 1, "id": r._targets.size(), "optional": true, "any_number": true})
		return _add(r, "EXILE_GRAVEYARD", {"who": "TARGET_%d" % (r._targets.size() - 1), "each_target": r._targets.size() - 1})
	return false


## "You can't become the monarch this turn.", "You can't attack that player this turn."
static func _held(r: OracleIr, s: String) -> bool:
	if _m("^you can't become the monarch this turn$", s) != null:
		return _add(r, "NO_MONARCH", {"who": "CONTROLLER"})
	return false


## "Target opponent reveals their hand. ~ deals 3 damage to that player for each artifact card revealed this way.": the whole hand was
static func _shown_hand(r: OracleIr, s: String) -> bool:
	var m := _m("^(create|~ deals|you gain|gain|draw|that player loses) (%s) (.+?) for each (.+?) cards? revealed this way$" % NUM.trim_prefix("(").trim_suffix(")"), s)
	if m == null or r._x_override != null or r._effects.is_empty():
		return false
	var last: Dictionary = r._effects[-1]
	var who := str((last["params"] as Dictionary).get("who", "")) if str(last["kind"]) == "AS_PLAYERS" and str(last["params"]).contains("SHOW_HAND") else ""
	if str(last["kind"]) == "REVEAL_HAND":
		who = "TARGET_%d" % int((last["params"] as Dictionary).get("target", 0))
	if not who.begins_with("TARGET_"):
		return false
	var f: Variant = r._card_filter(m.get_string(4))
	var times := OracleIr._num(m.get_string(2))
	if not (f is Dictionary) or (f as Dictionary).is_empty() or times <= 0:
		return false
	var q: Dictionary = (f as Dictionary).duplicate(true)
	q["zone"] = "HAND"
	q["controller"] = who
	var rest := m.get_string(3) if m.get_string(1).to_lower() != "create" else _sub(" token\\b", m.get_string(3), " tokens")
	r._x_override = {"query": q, "mult": times}
	var good := r._clause("%s x %s" % [m.get_string(1), rest])
	r._x_override = null
	return good


# --- Sentences that belong together -----------------------------------------------------------------------------------------------------

static func chain(_r: OracleIr, _sentences: Array, _i: int, _from: int) -> int:
	return 0
