extends RefCounted
## Short rules a permanent sets that need no reading beyond their own shape: the "legend rule" that doesn't apply, hands played revealed, how many
## creatures may attack or block, "if ~ would be destroyed, regenerate it", a spell that can't be copied.
##   no_legend_rule: query      SbaManager._check_legend
##   hands_shown: YOU | OPPONENTS | EACH      TableView (shown_hand)
##   most_fighters: {how: attack | block, n, at: "" | YOU}      CombatRules.over_limit
##   regenerates: true          RulesEngine.destroy_permanent
##   cant_copy: true            PreconEffects.copy_spell
## No class_name: preload it (FixedWords).

const HANDS := {"players play with their hands": "EACH", "your opponents play with their hands": "OPPONENTS", "play with your hand": "YOU", "you play with your hand": "YOU"}
const COUNT := {"one": 1, "two": 2, "three": 3, "four": 4, "five": 5}


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func line(text: String) -> Array:
	var t := text.strip_edges().trim_suffix(".")
	var m := _m("^the \"legend rule\" doesn't apply(?: to (.+))?$", t)
	if m != null:
		var q := {}
		if m.get_string(1) != "":
			q = OracleIr.EventWords._things(OracleIr.new(), m.get_string(1))
			if q.is_empty():
				return []
		return [OracleIr._st({"scope": "NONE", "no_legend_rule": q})]
	m = _m("^(.+?) revealed$", t)
	if m != null and HANDS.has(m.get_string(1).to_lower()):
		return [OracleIr._st({"scope": "NONE", "hands_shown": HANDS[m.get_string(1).to_lower()]})]
	m = _m("^no more than (one|two|three|four|five) creatures? can (attack|block)( you)? each combat$", t)
	if m != null and not (m.get_string(2).to_lower() == "block" and m.get_string(3) != ""):
		return [OracleIr._st({"scope": "NONE", "most_fighters": {"how": m.get_string(2).to_lower(), "n": COUNT[m.get_string(1).to_lower()], "at": "YOU" if m.get_string(3) != "" else ""}})]  ## (planeswalkers: AttackWords.line)
	## (every kind of counter: Solemnity)
	m = _m("^counters can't be put on (.+)$", t)
	if m != null and not m.get_string(1).contains("~"):
		var on := OracleIr.EventWords._things(OracleIr.new(), m.get_string(1))
		if not on.is_empty() and OracleIr.words_known(on):
			return [OracleIr._st({"scope": "NONE", "no_counters": {"query": on}})]
	if _m("^if ~ would be destroyed, regenerate it$", t) != null:
		return [OracleIr._st({"scope": "NONE", "regenerates": true})]
	return []


## Whether that player's hand is there for everyone to see.
static func shown_hand(engine: RulesEngine, pid: int) -> bool:
	## ("for as long as ~ remains on the battlefield": TernEffects OPEN_HAND)
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var by: GameObject = engine.state.objects.get(oid)
		if by != null and (by.marks.get("open_hands", []) as Array).has(pid):
			return true
	## ("This turn, that player plays with their hand revealed. You may play lands and cast spells from that player's hand this turn.")
	for ps in engine.state.players:
		if ps.zone_plays.any(func(z: Dictionary) -> bool: return int(z.get("hand_of", -1)) == pid and int(z.get("turn", -1)) == engine.state.turn_number):
			return true
	return OracleIr.RuleWords.standing(engine.state, "hands_shown").any(func(p: Array) -> bool:
		var who := str(p[1]["hands_shown"])
		return who == "EACH" or ((p[0] as GameObject).controller_id == pid) == (who == "YOU"))


## The "legend rule" leaves this permanent alone.
static func legend_free(state: GameState, obj: GameObject) -> bool:
	return OracleIr.RuleWords.standing(state, "no_legend_rule").any(func(p: Array) -> bool:
		var q: Dictionary = p[1]["no_legend_rule"]
		## ("if there are exactly two permanents named ~ on the battlefield")
		if q.has("pair"):
			var called := Query.called(p[0])
			return Query.called(obj) == called and state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids.filter(func(id: int) -> bool:
				return state.objects.has(id) and Query.called(state.objects[id]) == called).size() == 2
		return q.is_empty() or Query._matches(obj, p[0], q))
