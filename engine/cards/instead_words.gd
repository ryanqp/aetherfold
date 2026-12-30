extends RefCounted
## "If a card would be put into your graveyard from anywhere, exile it instead.", "If a creature dealt damage by ~ this turn would die, exile it
## instead.", "If that creature would leave the battlefield, exile it instead of putting it anywhere else." (CR 614.6). InsteadRules
## (engine/replacement/instead_rules.gd) moves the cards. No class_name: preload it (InsteadWords).
##
## A rule: {"from": "BATTLEFIELD" | "ANY", "died": a creature dying, "self" / "host": ~ or what it's attached to, "query": what moves,
## "tokens": tokens too, "owner": whose graveyard ("YOU", "OPPONENT", "HOST", "ANY"), "dealt_by": "SELF" / "HOST" / "YOURS" dealt it damage this
## turn, "not_yours", "to": "EXILE" | "HAND" | "TOP" | "BOTTOM", "counter": {name, n}, "then": {gain, power_counters, extra_turn}, "when": an ability
## that triggers ("When you do, ...")}

const CombatWords = preload("res://engine/cards/combat_words.gd")


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func line(text: String) -> Array:
	var got := rule(text)
	if got.is_empty() or bool(got.get("this_turn", false)):
		return []
	return [{"kind": "STATIC", "static": {"scope": "NONE", "goes_instead": got}, "costs": [], "targets": [], "effects": [], "restrictions": []}]


static func rule(text: String) -> Dictionary:
	var s := text.strip_edges().trim_suffix(".")
	var when := {}
	var after := _m("^(.+?)\\. When you do, (.+)$", s)
	if after != null:
		var r := OracleIr.new()
		if not r._read_effects(after.get_string(2)) or r._effects.is_empty() or OracleIr.has_note({"e": r._effects}):
			return {}
		when = {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": r._targets, "effects": r._effects, "restrictions": []}
		s = after.get_string(1)
	var cycled := s.contains(" and it wasn't cycled, ")
	s = s.replace(" and it wasn't cycled, ", ", ")
	var m := _m("^if (.+?) would (die|be put into (an?|your|an opponent's|enchanted player's) graveyards?(?: from (anywhere|the battlefield))?)( this turn)?, ([^.]+)$", s)
	if m == null:
		return {}
	var out := _what(m.get_string(1), m.get_string(2).to_lower() == "die")
	if out.is_empty():
		return {}
	out["from"] = "BATTLEFIELD" if m.get_string(2).to_lower() == "die" or m.get_string(4).to_lower() == "the battlefield" else "ANY"
	if out.has("self") and out["from"] == "ANY":
		return {}
	out["owner"] = {"your": "YOU", "an opponent's": "OPPONENT", "enchanted player's": "HOST"}.get(m.get_string(3).to_lower(), str(out.get("owner", "ANY")))
	if m.get_string(5) != "" and not out.has("dealt_by"):
		out["this_turn"] = true
	var to := _where(m.get_string(6))
	if to.is_empty():
		return {}
	out.merge(to)
	if not when.is_empty():
		out["when"] = when
	if cycled:
		out["not_cycled"] = true
	return out


## What the rule is about: "a card or token", "a nontoken creature an opponent controls", "a creature dealt damage by ~ this turn", "~".
static func _what(words: String, dies: bool) -> Dictionary:
	var w := words.to_lower()
	var out := {"tokens": true}
	if w == "~":
		return {"self": true, "tokens": true}
	if w in ["enchanted creature", "equipped creature", "enchanted permanent"]:
		return {"host": true, "tokens": true}
	for by in [[" dealt damage by ~( this turn)?$", "SELF"], [" dealt damage by (?:enchanted|equipped) creature this turn$", "HOST"], [" dealt damage this turn by a source you controlled$", "YOURS"]]:
		if _m(str(by[0]), w) != null:
			out["dealt_by"] = by[1]
			w = RegEx.create_from_string(str(by[0])).sub(w, "")
	if w.ends_with(" you didn't control"):
		out["not_yours"] = true
		w = w.trim_suffix(" you didn't control")
	if w.ends_with(" an opponent owns"):
		out["owner"] = "OPPONENT"
		w = w.trim_suffix(" an opponent owns")
	if w.ends_with(" that's enchanted"):
		w = RegEx.create_from_string("^an? (.+) that's enchanted$").sub(w, "an enchanted $1")
	if w in ["a card or token", "a permanent"] and not dies:
		return out.merged({"query": {}, "from_play": w == "a permanent"})
	if w == "a card":
		return out.merged({"query": {}, "tokens": false}, true)
	if w == "a card that has a cycling ability":
		return out.merged({"query": {"keyword": "Cycling"}, "tokens": false}, true)
	var colors := _m("^an? (white|blue|black|red|green) or (white|blue|black|red|green) permanent, spell, or card not on the battlefield$", w)
	if colors != null:
		const LETTER := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}
		return out.merged({"query": {"any": [{"color": LETTER[colors.get_string(1)]}, {"color": LETTER[colors.get_string(2)]}]}})
	if w == "an instant or sorcery card":
		return out.merged({"query": {"type_any": ["instant", "sorcery"]}, "tokens": false}, true)
	var m := _m("^(an?|another) (.+)$", w)
	if m == null:
		return {}
	var said := m.get_string(2)
	if said.ends_with(" card"):
		out["tokens"] = false
	var q := OracleIr.new()._event_subject(said.trim_suffix(" card") + (" card" if said.ends_with(" card") else ""), false)
	if q.is_empty() or not OracleIr.words_known(q):
		return {}
	if m.get_string(1) == "another":
		q["other"] = true
	if dies and not out.has("dealt_by"):
		if q.has("subtype") and not q.has("type"):
			q["type"] = "creature"
		if str(q.get("type", "")) != "creature":
			return {}
	out["query"] = q
	return out


## Where it goes and what comes with it: "exile it instead", "instead exile it and you gain 2 life", "put it on top of its owner's library instead".
static func _where(words: String) -> Dictionary:
	var w := words.to_lower()
	if w.count("instead") != 1:
		return {}
	w = w.trim_prefix("instead ").trim_suffix(" instead").strip_edges()
	const IT := "(?:it|that card|that creature|that permanent)"
	if _m("^exile %s$" % IT, w) != null:
		return {"to": "EXILE"}
	var m := _m("^exile %s (?:with|and put) (an?|one|two|three|four|five) ([^ ]+) counters? on it$" % IT, w)
	if m != null:
		return {"to": "EXILE", "counter": {"name": m.get_string(2), "n": 1 if m.get_string(1).begins_with("a") else OracleIr._num(m.get_string(1))}}
	m = _m("^exile %s and you gain (\\d+) life$" % IT, w)
	if m != null:
		return {"to": "EXILE", "then": {"gain": int(m.get_string(1))}}
	if _m("^exile %s and put a number of \\+1/\\+1 counters equal to that creature's power on ~$" % IT, w) != null:
		return {"to": "EXILE", "then": {"power_counters": true}}
	if _m("^exile %s and take an extra turn after this one$" % IT, w) != null:
		return {"to": "EXILE", "then": {"extra_turn": true}}
	if _m("^return %s to its owner's hand$" % IT, w) != null:
		return {"to": "HAND"}
	m = _m("^put %s on (top|the bottom) of its owner's library$" % IT, w)
	if m != null:
		return {"to": "TOP" if m.get_string(1) == "top" else "BOTTOM"}
	if _m("^that card is revealed and put on the bottom of that player's library$", w) != null:
		return {"to": "BOTTOM"}
	return {}


## What an earlier sentence put onto the battlefield ("Return target creature card ... It gains haste. Exile it at the beginning of the next
## end step. If it would leave ..."), as effect params.
static func _put_there(r: OracleIr) -> Dictionary:
	var all: Array = r._effects
	var about := {}
	for n in range(all.size(), 0, -1):
		r._effects = all.slice(0, n)
		var ref := r._it_ref()
		if ref.has("moved") or ref.has("created"):
			about = ref
			break
	r._effects = all
	if about.is_empty():
		var now := r._it_ref()
		about = {} if now.has("self") else now
	return about


## Sentences of an effect. The reader's effects hold it when true.
static func sentence(r: OracleIr, text: String) -> bool:
	var s := text.strip_edges().trim_suffix(".")
	const IT := "(?:it|he|she|that creature|that permanent|that card|the creature|the permanent)"
	## "If it would leave the battlefield, exile it instead of putting it anywhere else.", 'It gains "If ~ would leave the battlefield, ..."'
	var m := _m("^(?:and )?if (%s|those (?:auras|creatures|permanents)) would leave the battlefield, exile (?:it|them|him|her) instead of putting (?:it|them|him|her) anywhere else$" % IT, s)
	if m == null:
		m = _m("^(%s) gains \"if ~ would (?:leave the battlefield, exile it instead of putting it anywhere else|die, exile it instead)\\.?\"$" % IT, s)
	if m != null:
		var about := _put_there(r)
		if about.is_empty():
			return false
		about["mark"] = "DIES" if s.contains("would die") else "LEAVES"
		r._effects.append({"kind": "GOES_INSTEAD", "params": about})
		return true
	## "If a permanent dealt damage this way would die this turn, exile it instead." after damage, "it can't be regenerated this turn, and if it would die ..."
	var regen := _m("^(?:if it's a creature, )?(?:it|that creature) can't be regenerated this turn,? and if it would die this turn, exile it instead$", s)
	if regen != null or _m("^if (?:it|that creature|that permanent|an? (?:permanent|creature) dealt damage this way|the creature an opponent controls) would die this turn, exile it instead$", s) != null:
		var hit := false
		for i in r._targets.size():
			var t: Dictionary = r._targets[i]
			if str(t.get("kind", "")) in ["PERMANENT", "ANY_TARGET"] and not (s.contains("an opponent controls") and str((t.get("query", {}) as Dictionary).get("controller", "")) != "OPPONENT") \
					and (not s.contains("dealt damage this way") or r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]).contains("DAMAGE") and str((fx["params"] as Dictionary).get("target", -1)) == str(i))) \
					and (s.contains("dealt damage this way") or s.contains("an opponent controls") or i == r._targets.size() - 1):
				## (state-based actions wait until the whole spell or ability is done, so it's in time after the damage)
				r._effects.append({"kind": "EXILE_IF_DIES", "params": {"target": i}})
				if regen != null:
					r._effects.append({"kind": "MARK_TURN", "params": {"target": i, "mark": "no_regen_turn"}})
				hit = true
		for fx in r._effects:
			if str(fx["kind"]) == "DEAL_DAMAGE_EACH" and s.contains("dealt damage this way"):
				(fx["params"] as Dictionary)["exile_if_dies"] = true
				hit = true
		return hit
	## "If a creature would die this turn, exile it instead."
	var for_turn := rule(s)
	if bool(for_turn.get("this_turn", false)) and not for_turn.has("self") and not for_turn.has("host") and not for_turn.has("dealt_by"):
		for_turn.erase("this_turn")
		r._effects.append({"kind": "GOES_INSTEAD", "params": {"rule": for_turn}})
		return true
	return false
