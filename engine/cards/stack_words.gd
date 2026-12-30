extends RefCounted
## Sentences about spells and abilities on the stack, for OracleIr: "Copy target activated ability you control from an artifact source.",
## "Change the target of target spell with a single target.", "Counter target spell that targets a creature you control.", "Whenever you
## activate an ability that isn't a mana ability, copy it.". StackEffects (engine/abilities/stack_effects.gd) runs them.
## No class_name: preload it (StackWords).

const KIND := "(?:non)?(?:instant|sorcery|creature|artifact|enchantment|planeswalker|permanent|legendary|colorless|multicolored|white|blue|black|red|green|aura)"
const COPIES := ["COPY_TARGET_SPELL", "COPY_SPELL_N", "NEXT_SPELL_COPY", "COPY_ENTRY"]
## Whose ability word a trigger listens for -> the restriction of such an ability, or the name of the special action it is.
const ACT_WORDS := {"exhaust": ["EXHAUST"], "boast": ["BOAST"], "power-up": ["POWER_UP"], "outlast": ["outlast"], "ninjutsu": ["ninjutsu"],
	"eternalize or embalm": ["eternalize", "embalm"]}


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


# --- What is meant ----------------------------------------------------------------------------------------

## The slot for "target spell [that ...]", "target spell or ability with a single target", "target activated ability from an artifact source";
## -1 when it isn't all understood.
static func slot(r: OracleIr, phrase: String) -> int:
	var got := meant(r, phrase)
	if got.is_empty():
		return -1
	var at := r._add_target(str(got["kind"]), got["query"])
	if at >= 0 and got.has("spells"):
		(r._targets[at] as Dictionary)["spells"] = got["spells"]
	return at


## {kind, query} of such a phrase, {} when it isn't understood.
static func meant(r: OracleIr, phrase: String) -> Dictionary:
	var s := phrase.to_lower().strip_edges()
	if not s.begins_with("target "):
		return {}
	s = s.substr(7)
	var q := {}
	var more := true
	while more:
		more = false
		var m := _m("^(.+?) with (a single target|one or more targets)$", s)
		if m != null:
			q["aim"] = {"single": true} if m.get_string(2) == "a single target" else {"any": true}
			s = m.get_string(1)
			more = true
			continue
		m = _m("^(.+?)( you control| an opponent controls| you don't control)? that targets? (.+)$", s)
		if m != null and not q.has("aim"):
			var a := aim(r, m.get_string(3))
			if a.is_empty():
				return {}
			q["aim"] = a
			s = m.get_string(1) + m.get_string(2)
			more = true
			continue
		m = _m("^(.+?) that wasn't cast$", s)
		if m != null:
			q["not_cast"] = true
			s = m.get_string(1)
			more = true
			continue
		m = _m("^(.+?) from (an?|another) ([a-z, -]+?) source$", s)
		if m == null:
			m = _m("^(.+?) from (an?) ((?:artifact|creature|enchantment|land|planeswalker)(?:,? (?:or )?(?:artifact|creature|enchantment|land|planeswalker))*)$", s)
		if m != null and not q.has("from"):
			var from := source_query(r, m.get_string(3))
			if from.is_empty():
				return {}
			if m.get_string(2) == "another":
				from["other"] = true
			q["from"] = from
			s = m.get_string(1)
			more = true
			continue
		m = _m("^(.+?)( you control| an opponent controls| you don't control)$", s)
		if m != null and not q.has("stack_controller"):
			q["stack_controller"] = "YOU" if m.get_string(2) == " you control" else "OPPONENT"
			s = m.get_string(1)
			more = true
			continue
		m = _m("^(.*?\\bspell(?: or (?:nonland )?permanent)?(?: you control| an opponent controls| you don't control)?) with mana value (?:(\\d+)( or less| or greater)?|x)$", s)
		if m != null:
			if m.get_string(2) == "":
				q["limits"] = {"mv": r._x_override if r._x_override != null else {"expr": "X"}}
			else:
				q[{" or less": "mv_max", " or greater": "mv_min"}.get(m.get_string(3), "mv")] = int(m.get_string(2))
			s = m.get_string(1)
			more = true
	## "target spell or permanent", "target spell or nonland permanent an opponent controls"
	var both := _m("^spell or (nonland |)permanent$", s)
	if both != null:
		if q.has("aim") or q.has("from") or q.has("not_cast"):
			return {}
		var pq := q.duplicate()
		pq.erase("stack_controller")
		pq["permanent"] = true
		if q.has("stack_controller"):
			pq["controller"] = "SOURCE_CONTROLLER" if str(q["stack_controller"]) == "YOU" else "OPPONENT"
		if both.get_string(1) != "":
			pq["not_type"] = "land"
		return {"kind": "SPELL_OR_PERMANENT", "query": pq, "spells": q}
	var ab := _m("^(?:(activated or triggered|activated|triggered) ability|(spell or ability|spell, activated ability, or triggered ability|instant spell, sorcery spell, activated ability, or triggered ability)|activated ability, triggered ability, or (%s) spell|triggered ability or (%s) spell)$" % [KIND, KIND], s)
	if ab != null:
		var kind := ab.get_string(1)
		q["activated"] = kind != "triggered" and not s.begins_with("triggered ability or ")
		q["triggered"] = kind != "activated"
		if kind == "":
			var what := ab.get_string(3) + ab.get_string(4)
			if s.begins_with("instant spell"):
				what = "instant or sorcery"
			var sq := {}
			if what != "":
				sq = _spells(r, what + " spell")
				if sq.is_empty():
					return {}
			q["spells"] = sq
		if q.has("mv") or q.has("mv_max") or q.has("mv_min") or q.has("limits") or q.has("not_cast"):
			return {}
		return {"kind": "ABILITY_ON_STACK", "query": q}
	if q.has("from") or not s.ends_with("spell"):
		return {}
	if s != "spell":
		var f := _spells(r, s)
		if f.is_empty():
			return {}
		for k in f:
			if q.has(k):
				return {}
			q[k] = f[k]
	return {"kind": "SPELL_ON_STACK", "query": q}


## "instant or sorcery spell", "creature spell", "noncreature spell": a card query.
static func _spells(r: OracleIr, s: String) -> Dictionary:
	var sub := r._spell_subject(s)
	if sub.is_empty() or sub.keys().any(func(k: Variant) -> bool: return not str(k) in ["who", "filter"]) or str(sub.get("who", "ANY")) != "ANY":
		return {}
	var f: Dictionary = sub.get("filter", {})
	return f if r.words_known(f) else {}


## "artifact", "noncreature", "colorless", "artifact, creature, or planeswalker", "legendary".
static func source_query(r: OracleIr, words: String) -> Dictionary:
	var one := {"colorless": {"colorless": true}, "legendary": {"legendary": true}, "noncreature": {"not_type": "creature"}}
	if one.has(words):
		return (one[words] as Dictionary).duplicate()
	## ("from another legendary source that's not a commander")
	if words.ends_with(" noncommander"):
		var rest := source_query(r, words.trim_suffix(" noncommander"))
		return rest.merged({"none": [{"commander": true}]}) if not rest.is_empty() else {}
	var alts: Array = []
	for w in words.replace(", or ", " ").replace(" or ", " ").replace(", ", " ").split(" ", false):
		if not str(w) in ["artifact", "creature", "enchantment", "land", "planeswalker"]:
			return {}
		alts.append({"type": str(w)})
	return alts[0] if alts.size() == 1 else ({"any": alts} if alts.size() > 1 else {})


## What stands after "that targets": {"only": [...]} / {"has": [...]} for StackEffects.aimed, {} when it isn't understood.
static func aim(r: OracleIr, phrase: String) -> Dictionary:
	var s := phrase.to_lower().strip_edges()
	var key := "has"
	if s.begins_with("only "):
		key = "only"
		s = s.substr(5).trim_prefix("a single ").trim_prefix("one ")
	s = s.trim_prefix("one or more ")
	var whole: Variant = _aim_one(r, s)
	if whole != null:
		return {key: [whole]}
	var list: Array = []
	for part in s.split(" or "):
		var one: Variant = _aim_one(r, str(part))
		if one == null:
			return {}
		list.append(one)
	return {key: list} if not list.is_empty() else {}


static func _aim_one(r: OracleIr, words: String) -> Variant:
	var s := RegEx.create_from_string("^(?:an? single|an?|one) ").sub(words.strip_edges(), "")
	if s.ends_with(" other than ~"):
		var rest: Variant = _aim_one(r, s.trim_suffix(" other than ~"))
		if not (rest is Dictionary):
			return null
		(rest as Dictionary)["other"] = true
		return rest
	match s:
		"~", "it":
			return "SELF" if s == "~" else null
		"you":
			return "YOU"
		"player":
			return "PLAYER"
		"opponent":
			return "OPPONENT"
		"enchanted creature", "equipped creature", "enchanted permanent":
			return "HOST"
		"permanent":
			return {"permanent": true}
	## ("a creature or player": in two)
	if RegEx.create_from_string("\\b(?:players?|you|opponent)\\b(?! controls?\\b)").search(s) != null:
		return null
	var q := r._event_subject(s, false)
	if q.is_empty() and s.ends_with("s"):
		q = r._event_subject(s.trim_suffix("s"), false)
	return q if not q.is_empty() and r.words_known(q) else null


# --- Triggers -----------------------------------------------------------------------------------------------

## "you activate a loyalty ability", "an opponent activates an ability of a creature that isn't a mana ability".
static func header(r: OracleIr, h: String) -> Dictionary:
	var m := _m("^(you|an opponent|a player) activates? (.+)$", h)
	if m == null:
		return {}
	var out := {"on": "ABILITY_ACTIVATED", "who": {"you": "YOU", "an opponent": "OPPONENT"}.get(m.get_string(1).to_lower(), "ANY")}
	var s := m.get_string(2).to_lower()
	var sure := false
	var more := true
	while more:
		more = false
		for t in [[" that isn't a mana ability", ""], [" with {x} in its activation cost", "has_x"], [" without {t} in its activation cost", "no_tap"]]:
			if s.ends_with(str(t[0])):
				s = s.trim_suffix(str(t[0]))
				more = true
				if str(t[1]) == "":
					sure = true
				else:
					out[t[1]] = true
	var tm := _m("^(.+?) that targets? (.+)$", s)
	if tm != null:
		## (an ability with a target is never a mana ability, CR 605.1a)
		var a := aim(r, tm.get_string(2))
		if a.is_empty():
			return {}
		out["aim"] = a
		sure = true
		s = tm.get_string(1)
	var am := _m("^(an artifact|a creature|a land)'s ability$", s)
	if am != null:
		s = "an ability of " + am.get_string(1)
	var words := "|".join(PackedStringArray(ACT_WORDS.keys()))
	var bm := _m("^(?:(?:an?|~'s) )(?:(loyalty|%s) )?ability(?: of (.+))?$" % words, s)
	if bm == null:
		return {}
	if bm.get_string(1) == "loyalty":
		out["loyalty"] = true
		sure = true
	elif bm.get_string(1) != "":
		out["words"] = (ACT_WORDS[bm.get_string(1)] as Array).duplicate()
		sure = true
	if s.begins_with("~'s "):
		out["of"] = "SELF"
	if bm.get_string(2) != "":
		var of := bm.get_string(2)
		if of == "~":
			out["of"] = "SELF"
		elif _m("^(?:enchanted|equipped) (?:creature|planeswalker|permanent|artifact|land)$", of) != null:
			out["of"] = "HOST"
		else:
			var pw := _m("^an? ([a-z]+) planeswalker$", of)
			var q := {"subtype": r._cap(pw.get_string(1)), "type": "planeswalker"} if pw != null else r._event_subject(RegEx.create_from_string("^an? ").sub(of, ""), false)
			if of == "a permanent":
				q = {"permanent": true}
			if q.is_empty() or not r.words_known(q):
				return {}
			out["of"] = q
			if pw != null:
				sure = true
	if not sure:
		out["mana_too"] = true
	return out


# --- Lines ----------------------------------------------------------------------------------------------------

## A line said in other words, which the reader knows; "" when there's nothing to change.
static func reworded(line: String) -> String:
	var s := line
	s = RegEx.create_from_string("(?i)\\ban ability of (equipped|enchanted) (creature|permanent) is activated\\b").sub(s, "a player activates an ability of $1 $2")
	var m := _m("^(whenever (?:you|an opponent|a player) activates? an? [^,]+), if (?:it|that ability) isn't a mana ability, (.+)$", s)
	if m != null:
		s = "%s that isn't a mana ability, %s" % [m.get_string(1), m.get_string(2)]
	return s if s != line else ""


## A legend is "he" or "she": "Put a +1/+1 counter on ~. He gains menace" is about ~. (Not once it has moved or something else could be
## meant: a new object is "it".)
static func named_out(line: String) -> String:
	if _m("\\b(?:returns?|exiled?|transform\\w*|tokens?|copy|becomes|as he|as she|named)\\b", line) != null:
		return ""
	var s := RegEx.create_from_string("(?i)(?<!or )\\b(?:he|she)\\b(?!')").sub(line, "~", true)
	s = RegEx.create_from_string("(?i)\\b(on|from) (?:him|her)\\b(?! [a-z])").sub(s, "$1 ~", true)
	s = RegEx.create_from_string("(?i)\\b(?:his|her) (power|toughness)\\b").sub(s, "~'s $1", true)
	return s if s != line else ""


# --- Sentences --------------------------------------------------------------------------------------------------

static func sentence(r: OracleIr, s: String) -> bool:
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	if _read(r, s):
		return true
	r._effects.resize(e0)
	r._targets.resize(t0)
	return false


## Whether "that spell" / "that ability" / "it" is what set the trigger off.
static func _of_trigger(r: OracleIr, words: String) -> bool:
	match words.to_lower():
		"that spell":
			return r._spell_trigger
		"that ability":
			return r._ability_trigger
		"that spell or ability":
			return r._spell_trigger or r._ability_trigger
		"it":
			return (r._spell_trigger or r._ability_trigger) and r._targets.is_empty()
	return false


## The spell or ability "it" / "that spell" is about: the one targeted before, or what set this off. {} when there's none.
static func _that(r: OracleIr, words: String) -> Dictionary:
	var at := r._last_slot(range(r._targets.size()), ["SPELL_ON_STACK", "ABILITY_ON_STACK"])
	if at >= 0 and words.to_lower() in ["it", "that spell", "that ability", "that spell or ability", "the spell", "the spell or ability"]:
		return {"of": {"target": at}}
	return {"of": "TRIGGER"} if _of_trigger(r, words) else {}


static func _last(r: OracleIr) -> Dictionary:
	return r._effects[r._effects.size() - 1] if not r._effects.is_empty() else {}


static func _read(r: OracleIr, s: String) -> bool:
	var low := s.to_lower()
	## "copy that spell and you may choose new targets for the copy", "copy it, and you may ..."
	var m := _m("^((?:if the player does, )?(?:[^,]+ )?cop(?:y|ies) .+?),? and (?:you )?may choose (?:new targets|a new target) for (?:the|that) (?:copy|copies)(?: they control)?$", s)
	if m != null:
		return r._clause(m.get_string(1)) and r._clause("you may choose new targets for the copy")
	## ("If you do, you may choose new targets for the copy.": copying it is what may be done; "Each of those players may choose new targets
	## for their copy.": whoever copies it chooses)
	if _m("^(?:if you do, )?(?:you |they |that player |each of those players )?may choose (?:new targets|a new target) for (?:the|that|their) (?:copy|copies|additional copy)$", s) != null:
		var one := false
		for fx in r._effects:
			var k := str((fx as Dictionary)["kind"])
			var p: Dictionary = (fx as Dictionary)["params"]
			if k in COPIES:
				p.erase("same_targets")
				one = true
			elif k == "WATCH" and _m("\\bcopy (?:it|that spell|that ability|that spell or ability)\\b", str(p.get("text", ""))) != null:
				p["text"] = str(p["text"]).trim_suffix(".") + ". You may choose new targets for the copy."
				one = true
		return one
	if _copy(r, s, low) or _later_copy(r, s) or _aim_again(r, s) or _off_the_stack(r, s):
		return true
	## "Gain control of target spell." (Commandeer, Aethersnatch)
	m = _m("^gain control of (target [a-z ]*spell(?: that targets .+| with .+)?)$", s)
	if m != null:
		var gt := slot(r, m.get_string(1))
		if gt < 0:
			return false
		r._effects.append({"kind": "TAKE_SPELL", "params": {"target": gt}})
		return true
	## "Counter target spell that targets a permanent you control.", "Counter target spell, activated ability, or triggered ability."
	m = _m("^counter (up to one )?(target .+?)(?: unless (?:its|that ability's|that spell's) controller pays (\\{.+))?$", s)
	if m != null:
		var ct := slot(r, m.get_string(2))
		if ct < 0:
			return false
		if m.get_string(1) != "":
			(r._targets[ct] as Dictionary)["optional"] = true
		if m.get_string(3) != "":
			var price := r._unless_price(m.get_string(3), ct)
			if price.is_empty():
				return false
			price["target"] = ct
			r._effects.append({"kind": "COUNTER_UNLESS_PAY", "params": price})
		else:
			r._effects.append({"kind": "COUNTER_SPELL", "params": {"target": ct}})
		return true
	return false


const PLACES := {"exile it": "EXILE", "put it into its owner's hand": "HAND", "put it on top of its owner's library": "TOP", "put it on the bottom of its owner's library": "BOTTOM"}


## A spell that leaves the stack without resolving, and what follows from countering something.
static func _off_the_stack(r: OracleIr, s: String) -> bool:
	## "If that spell is countered this way, exile it instead of putting it into its owner's graveyard."
	var m := _m("^if (?:that spell|the spell|it) is countered this way, (.+?) instead of (?:putting it )?into (?:its owner's|that player's) graveyard$", s)
	if m != null:
		var last := _last(r)
		if last.is_empty() or not str(last["kind"]) in ["COUNTER_SPELL", "COUNTER_UNLESS_PAY"]:
			return false
		var to := str(PLACES.get(m.get_string(1).to_lower(), ""))
		if to == "" and _m("^put that card on your choice of the top or bottom of its owner's library$", m.get_string(1)) != null:
			to = "TOP_OR_BOTTOM"
		if to == "":
			return false
		(last["params"] as Dictionary)["to"] = to
		return true
	## "If a permanent's ability is countered this way, destroy that permanent."
	m = _m("^(?:if a permanent's ability is countered this way, )?(destroy that permanent|activated abilities of that permanent can't be activated this turn|that permanent's activated abilities can't be activated this turn)$", s)
	if m != null:
		var last2 := _last(r)
		if last2.is_empty() or str(last2["kind"]) != "COUNTER_SPELL" or r._last_slot(range(r._targets.size()), ["ABILITY_ON_STACK"]) < 0:
			return false
		r._effects.append({"kind": "COUNTERED_SOURCE", "params": {"do": "DESTROY" if m.get_string(1).to_lower().begins_with("destroy") else "LOCK"}})
		return true
	## "Exile target spell that targets you.", "Return target spell or permanent to its owner's hand."
	m = _m("^(exile|return) (target .*?\\bspell\\b.*?)( to its owner's hand)?$", s)
	if m != null and (m.get_string(1).to_lower() == "return") == (m.get_string(3) != ""):
		var t := slot(r, m.get_string(2))
		if t < 0:
			return false
		var both := str((r._targets[t] as Dictionary)["kind"]) == "SPELL_OR_PERMANENT"
		if both and m.get_string(3) == "":
			return false
		r._effects.append({"kind": "TAKE_OFF", "params": {"target": t, "to": "HAND" if m.get_string(3) != "" else "EXILE"}})
		return true
	## "Copy target instant or sorcery spell, then return it to its owner's hand."
	m = _m("^return (?:it|that spell) to its owner's hand$", s)
	if m != null:
		var at := r._last_slot(range(r._targets.size()), ["SPELL_ON_STACK"])
		if at < 0 or r._last_slot(range(at + 1, r._targets.size()), ["PERMANENT", "CARD_IN_ZONE"]) >= 0:
			if not (at < 0 and r._spell_trigger and r._targets.is_empty()):
				return false
			r._effects.append({"kind": "TAKE_OFF", "params": {"trigger_spell": true, "to": "HAND"}})
			return true
		r._effects.append({"kind": "TAKE_OFF", "params": {"target": at, "to": "HAND"}})
		return true
	return false


static func _copy(r: OracleIr, s: String, low: String) -> bool:
	## "The copy targets ~.", "The copy targets that token." after a copy
	var m := _m("^the copy targets (~|that token|the chosen creature|the chosen permanent)$", s)
	if m != null:
		var last := _last(r)
		if last.is_empty() or not str(last["kind"]) in ["COPY_SPELL_N", "COPY_ENTRY"]:
			return false
		var at := m.get_string(1).to_lower()
		if at.begins_with("the chosen"):
			return bool((last["params"] as Dictionary).get("pick", false))
		if at == "that token" and not r._effects.any(func(f: Variant) -> bool: return str((f as Dictionary)["kind"]) == "CREATE_TOKEN"):
			return false
		if str(last["kind"]) == "COPY_SPELL_N":
			if not r._spell_trigger:
				return false
			last["kind"] = "COPY_ENTRY"
			(last["params"] as Dictionary)["of"] = "TRIGGER"
		(last["params"] as Dictionary)["aim_at"] = "SELF" if at == "~" else "CREATED"
		return true
	## "If the copy is a permanent spell, it gains haste.", "The copy gains haste."
	m = _m("^(?:if (?:the copy|it)(?: is|'s) a permanent spell, )?(?:the copy|it) gains (haste)(?: and \"(at the beginning of (?:the|your) end step, sacrifice ~\\.)\")?$", s)
	if m != null and not _last(r).is_empty() and str(_last(r)["kind"]) in ["COPY_SPELL_N", "COPY_ENTRY"]:
		var ex := r._copy_exceptions("it has haste" + (" and \"%s\"" % m.get_string(2) if m.get_string(2) != "" else ""))
		return not ex.is_empty() and _except(r, _last(r), ex)
	## "Each copy targets a different one of those creatures."
	if _m("^each (?:copy|of the copies) targets a different one of (?:those|them)\\b", s) != null:
		return not _last(r).is_empty() and (_last(r)["params"] as Dictionary).has("each")
	if not low.begins_with("copy ") and not low.begins_with("then copy "):
		return _who_copies(r, s)
	s = s.trim_prefix("then ").trim_prefix("Then ")
	## "Copy that spell for each other creature you control that the spell could target."
	m = _m("^copy (that spell|that ability|that spell or ability|it) for each other (.+?) (?:that )?(?:that|the|it) ?(?:spell |ability |spell or ability )?could target$", s)
	if m != null:
		var of := _that(r, m.get_string(1))
		var a := aim(r, m.get_string(2))
		if of.is_empty() or a.is_empty():
			return false
		of.merge({"each": a["has"]})
		r._effects.append({"kind": "COPY_ENTRY", "params": of})
		return true
	m = _m("^copy (.+?)( twice| three times| x times)?(?:,? except (?:that )?(.+))?$", s)
	if m == null:
		return false
	var p := {"same_targets": true}
	match m.get_string(2).to_lower():
		" twice":
			p["n"] = 2
		" three times":
			p["n"] = 3
		" x times":
			p["n"] = r._x_override if r._x_override != null else {"expr": "X"}
	var what := m.get_string(1)
	if what.to_lower().begins_with("target "):
		var t := slot(r, what)
		if t < 0:
			return false
		p["of"] = {"target": t}
	else:
		var of2 := _that(r, what)
		if of2.is_empty():
			return false
		p.merge(of2)
	## ("If that spell targets a permanent or player, copy it": what it's aimed at is asked as it's copied)
	if m.get_string(3) != "":
		var said := m.get_string(3)
		if _m("^it isn't legendary if the spell is legendary$", said) != null:
			said = "it isn't legendary"
		var ex2 := r._copy_exceptions(RegEx.create_from_string("(?i)^the cop(?:y|ies) (is|are|isn't|aren't|has|have) ").sub(said, "it $1 "))
		if ex2.is_empty() or ex2.has("this_ability") or ex2.has("name"):
			return false
		p["except"] = ex2
	r._effects.append({"kind": "COPY_ENTRY", "params": p})
	return true


static func _except(r: OracleIr, fx: Dictionary, ex: Dictionary) -> bool:
	if str(fx["kind"]) == "COPY_SPELL_N":
		if not r._spell_trigger:
			return false
		fx["kind"] = "COPY_ENTRY"
		(fx["params"] as Dictionary)["of"] = "TRIGGER"
	var p: Dictionary = fx["params"]
	if p.has("except"):
		return false
	p["except"] = ex
	return true


## Someone else copies: "Then that creature's controller may copy ~", "Each other player copies that spell".
static func _who_copies(r: OracleIr, s: String) -> bool:
	## "The controller of target instant or sorcery spell copies it."
	var m := _m("^the controller of (target .+? spell) copies it$", s)
	if m != null:
		var ct := slot(r, m.get_string(1))
		if ct < 0:
			return false
		r._effects.append({"kind": "COPY_ENTRY", "params": {"of": {"target": ct}, "by": "ITS_CONTROLLER", "same_targets": true}})
		return true
	## The Chain spells: "Then that creature's controller may pay {U}{U}. If the player does, they may copy ~ ..."
	m = _m("^then (that player|that creature's controller|that permanent's controller|that player or that permanent's controller) may (?:pay ((?:\\{[^}]+\\})+)|(sacrifice a land of their choice)|(discard a card))$", s)
	if m != null:
		var payer := _that_player(r, m.get_string(1).to_lower()) if r._is_spell else ""
		if payer == "":
			return false
		var price := {"kind": "mana", "cost": m.get_string(2).to_upper()}
		if m.get_string(3) != "":
			price = {"kind": "sacrifice", "query": {"type": "land"}, "n": 1}
		elif m.get_string(4) != "":
			price = {"kind": "discard", "query": {}, "n": 1}
		r._effects.append({"kind": "COPY_ENTRY", "params": {"of": "SELF", "by": payer, "may": true, "same_targets": true, "price": [price], "wait": true}})
		return true
	if _m("^if the player does, they may copy ~$", s) != null:
		## ("... may sacrifice a land of their choice" was read as something they may do)
		var did := _last(r)
		if not did.is_empty() and str(did["kind"]) == "AS_PLAYERS" and r._is_spell:
			var dp: Dictionary = did["params"]
			var acts: Array = dp.get("do", [])
			if not bool(dp.get("may", false)) or dp.has("pay") or acts.size() != 1 or not str((acts[0] as Dictionary)["kind"]) in ["SACRIFICE", "DISCARD"]:
				return false
			var ap: Dictionary = (acts[0] as Dictionary)["params"]
			did["kind"] = "COPY_ENTRY"
			did["params"] = {"of": "SELF", "by": dp["who"], "may": true, "same_targets": true,
				"price": [{"kind": str((acts[0] as Dictionary)["kind"]).to_lower(), "query": ap.get("query", {}), "n": int(ap.get("n", 1))}]}
			return true
		if _last(r).is_empty() or str(_last(r)["kind"]) != "COPY_ENTRY" or not (_last(r)["params"] as Dictionary).has("wait"):
			return false
		(_last(r)["params"] as Dictionary).erase("wait")
		return true
	m = _m("^(?:then )?(.+?) (?:(may) copy|copies) (~|that spell|it)$", s)
	if m == null:
		return false
	var who := m.get_string(1).to_lower()
	var p := {}
	if m.get_string(3) == "~":
		if not r._is_spell:
			return false
		p["of"] = "SELF"
	else:
		p = _that(r, m.get_string(3))
		if p.is_empty():
			return false
	if m.get_string(2) != "":
		p["may"] = true
	p["same_targets"] = true
	var by := ""
	match who:
		"you":
			by = "CONTROLLER"
		"each other player":
			by = "OTHERS"
		"each opponent":
			by = "EACH_OPPONENT"
		"that player", "that creature's controller", "that permanent's controller", "that player or that permanent's controller", "the player", "they":
			by = _that_player(r, who)
	if by == "":
		return false
	p["by"] = by
	r._effects.append({"kind": "COPY_ENTRY", "params": p})
	return true


## "that player": the one targeted, or the controller of what was; else who set this off. "they" after "that player may pay": the same one.
static func _that_player(r: OracleIr, who: String) -> String:
	if who == "they" or who == "the player":
		for i in range(r._effects.size() - 1, -1, -1):
			var p: Dictionary = (r._effects[i] as Dictionary)["params"]
			if p.has("who"):
				return str(p["who"])
		return ""
	for i2 in range(r._targets.size() - 1, -1, -1):
		var kind := str((r._targets[i2] as Dictionary).get("kind", ""))
		if kind == "ANY_TARGET" and who == "that player or that permanent's controller":
			return "CONTROLLER_OF_TARGET_%d" % i2
		if kind == "PLAYER" and who == "that player":
			return "TARGET_%d" % i2
		if kind == "PERMANENT" and who.ends_with("controller"):
			return "CONTROLLER_OF_TARGET_%d" % i2
	return "TRIGGER_PLAYER" if who == "that player" and r._player_event and r._targets.is_empty() else ""


## "When you next cast a creature spell this turn, copy it", "Copy the next spell you cast this turn when you cast it": WATCH, once.
static func _later_copy(r: OracleIr, s: String) -> bool:
	var m := _m("^copy the next (.+?) you (cast|activate) this turn when you (?:cast|activate) it$", s)
	var head := ""
	var body := "copy it"
	if m != null:
		var what := m.get_string(1)
		head = "%s %s %s" % [m.get_string(2).to_lower(), "an" if what[0].to_lower() in ["a", "e", "i", "o", "u"] else "a", what]
	else:
		m = _m("^when you next ((?:cast|activate) .+?) this turn, (copy (?:it|that spell|that ability|that spell or ability)\\b.*)$", s)
		if m == null:
			return false
		head = m.get_string(1)
		body = m.get_string(2)
	if head.contains("~") or body.contains("~") or _m("\\bx\\b", body) != null:
		return false
	var text := "When you %s, %s." % [head, body]
	var was := OracleIr.own_name
	var fine := OracleIr.emblem_reads(text)
	OracleIr.own_name = was
	if not fine:
		return false
	r._effects.append({"kind": "WATCH", "params": {"text": text, "until": "END_OF_TURN", "once": true}})
	return true


static func _aim_again(r: OracleIr, s: String) -> bool:
	## "If target spell has only one target and that target is ~, change that spell's target to another creature." (Jaded Response-type)
	var only := _m("^if target spell has only one target and that target is (~|a creature), change that spell's target to another creature$", s)
	if only != null:
		var ot := slot(r, "target spell")
		if ot < 0:
			return false
		r._effects.append({"kind": "RETARGET", "params": {"of": {"target": ot}, "change": true, "must": {"type": "creature"},
			"if_aim": {"single": true, "only": ["SELF" if only.get_string(1) == "~" else {"type": "creature"}]}}})
		return true
	## "Change the target of target spell to ~.", "Change a target of target spell or ability to ~."
	var m := _m("^change (the targets?|a target) of (target .+?)(?: to (~|enchanted creature))?$", s)
	if m != null:
		if m.get_string(1).to_lower() == "a target" and m.get_string(3) == "":
			return false
		var t := slot(r, m.get_string(2))
		if t < 0:
			return false
		var p := {"of": {"target": t}, "change": true}
		if m.get_string(3) != "":
			p["to"] = "SELF" if m.get_string(3) == "~" else "HOST"
		r._effects.append({"kind": "RETARGET", "params": p})
		return true
	m = _m("^the new target must be (a player|a creature|an opponent)$", s)
	if m != null:
		if _last(r).is_empty() or str(_last(r)["kind"]) != "RETARGET":
			return false
		(_last(r)["params"] as Dictionary)["must"] = {"a player": "PLAYER", "an opponent": "OPPONENT"}.get(m.get_string(1).to_lower(), {"type": "creature"})
		return true
	m = _m("^you may choose (?:new targets|a new target) for (target .+|that spell|that ability|that spell or ability|the spell|it)$", s)
	if m != null:
		var what := m.get_string(1)
		var p2 := {}
		if what.to_lower().begins_with("target "):
			var t2 := slot(r, what)
			if t2 < 0:
				return false
			p2["of"] = {"target": t2}
		else:
			p2 = _that(r, what)
			if p2.is_empty():
				return false
		r._effects.append({"kind": "RETARGET", "params": p2})
		return true
	return false
