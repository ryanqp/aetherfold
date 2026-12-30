extends RefCounted
## Sentences and lines about the turn itself: steps, phases and turns that are skipped, permanents that don't untap (or do in other players'
## untap steps), and additional phases with what happens in them. What they do is in engine/turn/turn_rules.gd (TurnRules).
## No class_name: preload it (TurnWords).

const SmallWords = preload("res://engine/cards/small_words.gd")
const COUNTS := {"a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5}
const STEPS := {"untap": "UNTAP", "upkeep": "UPKEEP", "draw": "DRAW", "combat": "COMBAT", "main": "MAIN"}


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func sentence(r: OracleIr, s: String) -> bool:
	for reader in [_skip, _phases, _stay_tapped, _for_now]:
		var e0 := r._effects.size()
		var t0 := r._targets.size()
		if (reader as Callable).call(r, s):
			return true
		r._effects.resize(e0)
		r._targets.resize(t0)
	return false


## "Until your next turn, creatures your opponents control enter tapped.", "Creatures can't be sacrificed this turn.": a rule that holds for a
## while (WATCH, like a trigger that lasts), when it's about players or all things of a kind and doesn't change what they are (CR 611.2c: those
## that do are only for what's there now).
static func _for_now(r: OracleIr, s: String) -> bool:
	var m := _m("^until (end of turn|your next turn), (.+)$", s)
	var body := ""
	var when := ""
	if m != null:
		when = m.get_string(1).to_lower()
		body = m.get_string(2)
	else:
		m = _m("^(.+?) (?:(until end of turn|this turn)|until your next turn)$", s)
		if m == null:
			return false
		when = "end of turn" if m.get_string(2) != "" else "your next turn"
		body = m.get_string(1)
	if _m("~|\\bx\\b|\\b(?:target|chosen|he|she|this|first|next)\\b|^(?:when|whenever|at|you may|it|they|those|that)\\b", body) != null:
		return false
	var text := body.substr(0, 1).to_upper() + body.substr(1) + "."
	var def := OracleIr.emblem_def(text)
	if def.abilities.is_empty() or not def.abilities.all(func(a: Ability) -> bool:
			return a != null and not a.unparsed and str(a.kind) == "STATIC" and str(a.static_spec.get("scope", "")) == "NONE" and a.static_spec.keys().any(func(k: Variant) -> bool: return str(k) in FOR_NOW)):
		return false
	r._effects.append({"kind": "WATCH", "params": {"text": text, "until": "END_OF_TURN" if when == "end of turn" else "UNTIL_YOUR_NEXT_TURN"}})
	return true


## Rules that are looked up among everything with abilities now (RuleWords.standing), so also in what only lasts for a while.
const FOR_NOW := ["group_enters", "damage_life", "life_floor", "unpreventable", "draw_limit", "draw_rule", "no_search", "search_top", "counter_repl", "token_mult", "no_legend_rule", "fast_acts"]


# --- Skipping ---------------------------------------------------------------------------------------------------------------------------

## "That player skips their next untap step", "target opponent skips all combat phases of their next turn", "you skip your next two turns",
## "skip the untap step of that turn".
static func _skip(r: OracleIr, s: String) -> bool:
	var m := _m("^skip the (untap|upkeep|draw) step of that turn$", s)
	if m != null:
		var last: Dictionary = r._effects.back() if not r._effects.is_empty() else {}
		if str(last.get("kind", "")) != "EXTRA_TURN":
			return false
		(last["params"] as Dictionary)["skip"] = [STEPS[m.get_string(1).to_lower()]]
		return true
	m = _m("^(?:(you|target player|target opponent|that player|each player|each opponent|its controller) )?skips? (.+)$", s)
	if m == null:
		return false
	var p := {}
	var what := m.get_string(2).to_lower()
	var one := _m("^(?:your|their|the) next (?:(two|three|four|five) )?(?:(untap|upkeep|draw) steps?|(combat) phases?|turns?)( this turn)?$", what)
	var now := _m("^(?:your|their|the) (untap|upkeep|draw) step this turn$", what)
	if one != null:
		var step := one.get_string(2) + one.get_string(3)
		p["what"] = str(STEPS[step]) if step != "" else "TURN"
		if one.get_string(1) != "":
			p["n"] = COUNTS[one.get_string(1)]
		if one.get_string(4) != "":
			if step == "":
				return false
			p["this_turn"] = true
	elif now != null:
		p = {"what": STEPS[now.get_string(1)], "this_turn": true}
	elif _m("^all combat phases of (?:your|their) next turn$", what) != null:
		p = {"what": "COMBAT", "all": true, "next_turn": true}
	elif _m("^(?:their|your) draw step, main phases, or combat phases this turn$", what) != null:
		p = {"what": "CHOOSE", "all": true, "this_turn": true}
	else:
		return false
	var who := SmallWords._who(r, m.get_string(1) if m.get_string(1) != "" else "you")
	if who == "":
		return false
	if who != "CONTROLLER":
		p["who"] = who
	r._effects.append({"kind": "SKIP", "params": p})
	return true


# --- Additional phases ------------------------------------------------------------------------------------------------------------------

static func _phases(r: OracleIr, s: String) -> bool:
	if _m("^end the combat phase$", s) != null:
		r._effects.append({"kind": "END_TURN", "params": {"combat": true}})
		return true
	var last: Dictionary = r._effects.back() if not r._effects.is_empty() else {}
	var made: Dictionary = last["params"] if str(last.get("kind", "")) == "ADDITIONAL_PHASES" else {}
	## what happens in the phase just made
	var m := _m("^at the beginning of that combat, (.+)$", s)
	if m != null:
		if made.is_empty() or made.has("begin") or not (made["phases"] as Array).has("COMBAT"):
			return false
		var ab := _then(r, m.get_string(1))
		if ab.is_empty():
			return false
		made["begin"] = ab
		return true
	m = _m("^only (.+) can attack during that combat phase$", s)
	if m != null:
		if made.is_empty() or made.has("only"):
			return false
		if m.get_string(1).to_lower() in ["the chosen creatures", "those creatures"]:
			if r._targets.is_empty() or r._targets.any(func(t) -> bool: return str((t as Dictionary).get("kind", "")) != "PERMANENT"):
				return false
			made["only"] = {"targets": true}
			return true
		var q := r._group_of(m.get_string(1))
		if q.is_empty() or not OracleIr.words_known(q):
			return false
		made["only"] = q
		return true
	## "you get that many additional upkeep steps after this phase", "there is an additional beginning phase after this phase"
	const ADDED := "(an|one|two|three|that many) additional (?:(combat|beginning) phases?|(upkeep) steps?)"
	var p := {}
	var n := ""
	m = _m("^(?:you get|that player gets|there(?:'s| is| are)) " + ADDED + " after this (phase|step)(?:,? followed by an additional (main) phase)?$", s)
	if m != null:
		n = m.get_string(1)
		p["phases"] = [(m.get_string(2) + m.get_string(3)).to_upper()] + (["MAIN"] if m.get_string(5) != "" else [])
		if m.get_string(4).to_lower() == "step":
			p["when"] = "STEP"
	else:
		m = _m("^after (this|the second main|the first combat)(?: (?:main|combat))? phase(?: this turn)?, there(?:'s| is| are) " + ADDED + "(?:,? followed by an additional (main) phase)?$", s)
		if m == null:
			return false
		n = m.get_string(2)
		p["phases"] = [(m.get_string(3) + m.get_string(4)).to_upper()] + (["MAIN"] if m.get_string(5) != "" else [])
		var when := m.get_string(1).to_lower()
		if when != "this":
			p["when"] = "SECOND_MAIN" if when.contains("main") else "FIRST_COMBAT"
	if n.to_lower() == "that many":
		p["n"] = r._that_much()
		if p["n"] == null:
			return false
	elif int(COUNTS[n.to_lower()]) > 1:
		p["n"] = COUNTS[n.to_lower()]
	r._effects.append({"kind": "ADDITIONAL_PHASES", "params": p})
	return true


## A sentence done later as an ability of its own (like OracleIr._later); {} when it can't be read or wants a target.
static func _then(r: OracleIr, body: String) -> Dictionary:
	var t0 := r._targets.size()
	var e0 := r._effects.size()
	var was := [r._ability_text, r._prev_start, r._cur_start, r.lenient]
	r.lenient = false
	var fine := r._read_effects_text(body)
	r._ability_text = was[0]
	r._prev_start = was[1]
	r._cur_start = was[2]
	r.lenient = was[3]
	var inner := r._effects.slice(e0)
	r._effects.resize(e0)
	if not fine or inner.is_empty() or r._targets.size() != t0 or inner.any(func(fx) -> bool: return str((fx as Dictionary).kind) in ["NOTE_UNREAD", "SELF_EXILE_ON_RESOLVE"]):
		r._targets.resize(t0)
		return {}
	var abd := {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": r._targets.duplicate(true), "effects": inner, "restrictions": [], "text": body}
	var loader := IrLoader.new()
	loader.from_dict({"abilities": [abd]})
	return abd if loader.errors.is_empty() else {}


# --- Staying tapped ---------------------------------------------------------------------------------------------------------------------

## "Target creature an opponent controls doesn't untap during its controller's next untap step", "they don't untap during their controllers'
## next untap steps" after what was tapped, "lands that player controls don't untap during that player's next untap step".
static func _stay_tapped(r: OracleIr, s: String) -> bool:
	## "During that player's next untap step, creatures they control don't untap."
	var turned := _m("^during that player's next untap step, (.+?) they control don't untap$", s)
	if turned != null:
		return _stay_tapped(r, turned.get_string(1) + " that player controls don't untap during that player's next untap step")
	if _m("^(?:untap|tap) it$", s) != null and (r._host_event or (r._other_it and not r._self_it)) and r._targets.is_empty():
		return r._clause(s.left(s.length() - 2) + "that creature")
	var next := _m("^(.+?) attacks during its controller's next combat phase if able$", s)
	if next != null:
		var who_goes := r._permanent_ref(next.get_string(1))
		if who_goes.is_empty() or who_goes.has("each"):
			return false
		r._effects.append({"kind": "ATTACK_NEXT", "params": who_goes})
		return true
	## "Tap all other artifacts. They don't untap during their controllers' untap steps for as long as ~ remains tapped."
	var long := _m("^(?:they|those (?:creatures|permanents|artifacts|lands)) don't untap during their controllers?'?s?'? untap steps for as long as (~ remains tapped|you control ~)$", s)
	if long != null and not r._effects.is_empty() and str((r._effects.back() as Dictionary)["kind"]) == "TAP_EACH":
		var all := {"each": (((r._effects.back() as Dictionary)["params"] as Dictionary)["query"] as Dictionary).duplicate(true), "while_source": true}
		if long.get_string(1).begins_with("~"):
			all["while_tapped"] = true
		r._effects.append({"kind": "FREEZE", "params": all})
		return true
	var m := _m("^(.+?) (?:doesn't|don't) untap during ((?:its|their|that|the|your) ?(?:controllers?'?s?'?|player's|player)?) ?next (?:(two|three) )?untap steps?$", s)
	if m == null:
		return false
	var what := m.get_string(1)
	var low := what.to_lower()
	var more := {}
	if m.get_string(3) != "":
		more["n"] = COUNTS[m.get_string(3).to_lower()]
	## a player's permanents of some kind, whatever they'll be by then
	var g := _m("^((?:(?!\\btarget\\b|\\bcontrols?\\b).)+?) (?:(target player|target opponent|that player) controls|(you control))$", what)
	if g != null and not _m("^(?:each|all|up to|that|those|the)\\b", g.get_string(1)):
		var q := r._group_of(g.get_string(1))
		var who := SmallWords._who(r, g.get_string(2)) if g.get_string(2) != "" else "CONTROLLER"
		if q.is_empty() or not OracleIr.words_known(q) or who == "" or not more.is_empty():
			return false
		var hp := {"query": q}
		if who != "CONTROLLER":
			hp["who"] = who
		r._effects.append({"kind": "HOLD_TAPPED", "params": hp})
		return true
	## the ones just tapped
	if low in ["they", "those creatures", "those permanents", "those lands", "those artifacts", "each of those creatures"]:
		var held: Array = []
		for i in range(r._effects.size() - 1, -1, -1):
			var fx: Dictionary = r._effects[i]
			var fp: Dictionary = fx["params"]
			if str(fx["kind"]) == "TAP_EACH":
				held.push_front({"each": (fp["query"] as Dictionary).duplicate(true)})
			elif str(fx["kind"]) == "TAP" and (fp.has("target") or bool(fp.get("self", false))):
				held.push_front({"target": fp["target"]} if fp.has("target") else {"self": true})
			else:
				break
			## ("If you have 5 or less life, tap all attacking creatures. Those creatures ...": only then)
			for gate in ["if_cond", "if_link", "if_not_link", "if_target_matches", "each_target"]:
				if fp.has(gate):
					(held[0] as Dictionary)[gate] = fp[gate]
		if held.is_empty():
			return false
		for one in held:
			(one as Dictionary).merge(more)
			r._effects.append({"kind": "FREEZE", "params": one})
		return true
	## "Each attacking creature and each blocking creature doesn't untap ..."
	if low.begins_with("each ") and low.contains(" and each "):
		for part in low.split(" and "):
			if not _stay_tapped(r, "%s doesn't untap during its controller's next untap step" % part):
				return false
		return true
	var slots := _m("^up to (two|three|four|five) (target .+?)s$", low)
	if slots != null and r._targets.is_empty() and int(COUNTS[slots.get_string(1)]) <= 4:
		for _i in int(COUNTS[slots.get_string(1)]):
			var at := r._target("up to one " + ("" if r._targets.is_empty() else "other ") + slots.get_string(2))
			if at < 0:
				return false
			r._effects.append({"kind": "FREEZE", "params": {"target": at}})
		return true
	var ref := {}
	if low in ["the chosen creature", "the chosen permanent"] and r._targets.size() == 1:
		ref = {"target": 0}
	else:
		ref = r._permanent_ref(what)
	if ref.is_empty():
		return false
	ref = ref.duplicate(true)
	ref.merge(more)
	r._effects.append({"kind": "FREEZE", "params": ref})
	return true


# --- Whole lines ------------------------------------------------------------------------------------------------------------------------

const WHO := {"players": "EACH", "each player": "EACH", "a player": "EACH", "you": "YOU", "an opponent": "FOES", "your opponents": "FOES", "each opponent": "FOES"}


static func line(text: String) -> Array:
	var s := text.strip_edges().trim_suffix(".")
	var spec := {}
	var m := _m("^(?:(players|each player|your opponents|each opponent) )?skips? (?:their|your) (untap|upkeep) steps?$", s)
	if m != null:
		spec = {"skip_step": {"what": STEPS[m.get_string(2).to_lower()], "who": WHO[m.get_string(1).to_lower()] if m.get_string(1) != "" else "YOU"}}
	m = _m("^if (a player|an opponent) would begin an extra turn, that player skips that turn instead$", s)
	if m != null:
		spec = {"no_extra_turns": {"who": WHO[m.get_string(1).to_lower()]}}
	m = _m("^(?:as long as (.+?), )?each player chooses artifact, creature, or land during their untap step\\. That player can untap only permanents of the chosen type this step$", s)
	if m != null:
		spec = {"untap_kind": true}
		if m.get_string(1) != "":
			var held := OracleIr.IfWords.while_condition(m.get_string(1))
			if held.is_empty():
				return []
			spec["condition"] = held
	m = _m("^(players|you|your opponents) can't untap more than (one|two|three) ([a-z ]+?) during (?:their|your) untap steps?$", s)
	if m != null:
		var q := _query(m.get_string(3))
		if q.is_empty() and not _m("^permanents?$", m.get_string(3)):
			return []
		spec = {"untap_limit": {"n": COUNTS[m.get_string(2).to_lower()], "query": q, "who": WHO[m.get_string(1).to_lower()]}}
	m = _m("^untap (?:all|each) (.+?) during each (?:other player|opponent)'s untap step$", s)
	if m != null:
		var mine := _m("^(.+?) you control( .+)?$", m.get_string(1))
		if mine == null:
			return []
		var uq := _query(mine.get_string(1) + mine.get_string(2))
		if uq.is_empty() and not _m("^permanents?$", mine.get_string(1)):
			return []
		spec = {"untap_others": {"query": uq}}
	if spec.is_empty():
		return []
	spec["scope"] = "NONE"
	return [OracleIr._st(spec)]


static func _query(words: String) -> Dictionary:
	if _m("^permanents?$", words) != null:
		return {}
	var q := OracleIr.new()._group_of(words)
	return q if OracleIr.words_known(q) else {}
