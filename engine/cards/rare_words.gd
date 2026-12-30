extends RefCounted
## Sentences and lines that only one or two cards have and that no other reader's shape covers. What they write is carried out by
## RareEffects (engine/abilities/rare_effects.gd) or by an effect that was there already; the statics say where they're used.
##   no_cycling, no_phase_in, keeps_damage: true, proliferates: times more, cant_enter: {query, zones}
## No class_name: preload it (RareWords).

const COLORS := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}
const COUNT := {"two": 2, "three": 3, "four": 4, "five": 5}


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _add(r: OracleIr, kind: String, params: Dictionary) -> bool:
	r._effects.append({"kind": kind, "params": params})
	return true


# --- Sentences -----------------------------------------------------------------------------------------------------------------------------

static func sentence(r: OracleIr, s: String) -> bool:
	match s.to_lower():
		"exile all other spells":
			return _add(r, "COUNTER_ALL", {"what": "SPELLS", "exile": true})
		"exchange your hand and graveyard":
			return _add(r, "SWAP_ZONES", {"with": "HAND_GRAVEYARD"})
		"attacking creatures become blocked":
			return _add(r, "BECOME_BLOCKED", {"each": {"type": "creature", "attacking": true}})
	var m := _m("^look at (target face-down creature)$", s)
	if m != null:
		var f := r._target(m.get_string(1))
		return f >= 0 and _add(r, "LOOK_AT_FACE", {"target": f})
	## "Put all enchantments on top of their owners' libraries.", "Put all creatures on the bottom of their owners' libraries."
	m = _m("^put all (.+?) (?:on (top|the bottom) of|into) their owners' libraries(?: in any order)?$", s)
	if m != null and m.get_string(2) != "":
		var q := OracleIr.EventWords._things(r, m.get_string(1))
		return not q.is_empty() and OracleIr.words_known(q) and _add(r, "ALL_TO_LIBRARY", {"query": q, "bottom": m.get_string(2).to_lower() != "top"})
	## "Choose a creature at random, then destroy the rest.", "Choose up to one creature. Destroy the rest."
	m = _m("^choose (?:(up to one) ([a-z ]+)|an? ([a-z ]+?) at random)(?:, then|\\.) destroy the rest$", s)
	if m != null:
		var kq := OracleIr.EventWords._things(r, m.get_string(2) + m.get_string(3))
		return not kq.is_empty() and OracleIr.words_known(kq) and _add(r, "KEEP_ONE", {"query": kq, "random": m.get_string(1) == ""})
	m = _m("^(target (?:player|opponent)) takes (two|three) extra turns after this one$", s)
	if m != null:
		var et := r._target(m.get_string(1))
		return et >= 0 and _add(r, "EXTRA_TURN", {"n": COUNT[m.get_string(2).to_lower()], "who": "TARGET_%d" % et})
	m = _m("^(target creature(?: [a-z'~ ]+?)?) blocks (target creature(?: [a-z'~ ]+?)?) this turn if able$", s)
	if m != null:
		var mb := r._target(m.get_string(1))
		var of := r._target(m.get_string(2))
		return mb >= 0 and of >= 0 and _add(r, "MUST_BLOCK", {"target": mb, "of": of})
	m = _m("^(target creature(?: [a-z' ]+?)?) attacks or blocks this turn if able$", s)
	if m != null:
		var ab := r._target(m.get_string(1))
		return ab >= 0 and _add(r, "PUMP", {"target": ab, "duration": "END_OF_TURN", "keywords": ["Must attack"]}) and _add(r, "MUST_BLOCK", {"target": ab, "source_only": false})
	m = _m("^(target [a-z' ]+?) fights ((?:another )?target [a-z' ]+?)$", s)
	if m != null:
		var fa := r._target(m.get_string(1))
		var fb := r._target(m.get_string(2))
		return fa >= 0 and fb >= 0 and _add(r, "FIGHT", {"a": fa, "b": fb})
	m = _m("^suspect (enchanted|equipped) creature$", s)
	if m != null:
		return _add(r, "SUSPECT", {"attached": true})
	return _counter(r, s) or _regenerate(r, s) or _either(r, s) or _half_x(r, s) or _odds(r, s)


## "~ gets +1/-1 or -1/+1 until end of turn.", "Create a Food token or a Treasure token.", "Put a charge counter on ~ or remove one from it.":
## one of the two, chosen like any "Choose one".
static func _either(r: OracleIr, s: String) -> bool:
	var two: Array = []
	var m := _m("^(~|(?:enchanted|equipped|target) creature|it) gets ([+-]\\d+/[+-]\\d+) or ([+-]\\d+/[+-]\\d+) until end of turn$", s)
	if m != null:
		two = ["%s gets %s until end of turn." % [m.get_string(1), m.get_string(2)], "%s gets %s until end of turn." % [m.get_string(1), m.get_string(3)]]
	if m == null:
		m = _m("^create (?:your choice of )?(an? [a-z0-9/ ]+? tokens?) or (an? [a-z0-9/ ]+? tokens?)$", s)
		if m != null:
			two = ["Create %s." % m.get_string(1), "Create %s." % m.get_string(2)]
	if m == null:
		m = _m("^(put an? ([a-z]+|[+-]1/[+-]1) counter on ~) or remove (?:one|an? \\2 counter) from (?:it|~)$", s)
		if m != null:
			two = [m.get_string(1) + ".", "Remove a %s counter from ~." % m.get_string(2)]
	if two.is_empty():
		return false
	var p := r._modal_params("choose one", two)
	if p.is_empty() or (p["modes"] as Array).any(func(mode: Dictionary) -> bool: return OracleIr.has_note(mode["effects"])):
		return false
	return _add(r, "MODAL", p)


## "create half X Food tokens, rounded up": the sentence with X, which is then half of it.
static func _half_x(r: OracleIr, s: String) -> bool:
	var m := _m("^(.*)\\bhalf x ([a-z].*?),? rounded (up|down)$", s)
	if m == null or r._x_override != null:
		return false
	r._x_override = {"expr": "X", "div": 2, "up": m.get_string(3).to_lower() == "up"}
	var ok := r._clause(m.get_string(1) + "X " + m.get_string(2))
	r._x_override = null
	return ok


static func _odds(r: OracleIr, s: String) -> bool:
	var low := s.to_lower()
	if low == "regenerate it" and r._targets.is_empty() and not r._other_it:
		return r._clause("Regenerate ~")
	if low == "exile that creature" and r._targets.is_empty():
		## (the creature "destroy that creature" would be about)
		var e0 := r._effects.size()
		if not r._clause("destroy that creature") or r._effects.size() != e0 + 1 or str((r._effects[e0] as Dictionary)["kind"]) != "DESTROY" \
				or not bool(((r._effects[e0] as Dictionary)["params"] as Dictionary).get("trigger_object", false)):
			r._effects.resize(e0)
			return false
		r._effects[e0] = {"kind": "MOVE_ZONE", "params": {"to": "EXILE", "trigger_object": true}}
		return true
	## (the one that blocked or was blocked, and ~)
	if low == "destroy both creatures" and r._targets.is_empty() and not r._host_event:
		return r._clause("destroy that creature") and r._clause("destroy ~")
	var m := _m("^you lose all but (\\d+) life$", s)
	if m != null:
		return _add(r, "LOSE_LIFE", {"n": {"expr": "LIFE", "add": -int(m.get_string(1))}})
	m = _m("^put ~ from your graveyard on (top|the bottom) of your library$", s)
	if m != null:
		return _add(r, "RETURN_SELF_FROM_GY", {"to": "LIBRARY_TOP" if m.get_string(1).to_lower() == "top" else "LIBRARY_BOTTOM"})
	m = _m("^(?:~|it) deals (\\d+) damage to (enchanted|equipped) creature$", s)
	if m != null:
		return _add(r, "DEAL_DAMAGE", {"n": int(m.get_string(1)), "attached": true})
	m = _m("^(?:you may )?tap or untap (?:enchanted|equipped) creature$", s)
	if m != null:
		return _add(r, "TAP_OR_UNTAP", {"attached": true})
	m = _m("^(manifest|cloak) an? card from your hand$", s)
	if m != null:
		return _add(r, "MANIFEST", {"n": 1, "from": "HAND", "cloak": m.get_string(1).to_lower() == "cloak"})
	## "Hurkyl's Recall": what the player owns, whoever has it
	m = _m("^return all (.+?) (target (?:player|opponent)) (owns|controls) to their (?:owner's |owners' )?hands?$", s)
	if m != null:
		var q := OracleIr.EventWords._things(r, m.get_string(1))
		var pl := r._target(m.get_string(2)) if not q.is_empty() and OracleIr.words_known(q) else -1
		return pl >= 0 and _add(r, "MOVE_ALL", {"query": q.merged({("owner" if m.get_string(3).to_lower() == "owns" else "controller"): "TARGET_%d" % pl}), "to": "HAND"})
	m = _m("^(target (?:player|opponent)|that player) adds ((?:\\{[wubrgc]\\})+|one mana of any color)$", s)
	if m != null:
		var who := r._that_player_who() if m.get_string(1).to_lower() == "that player" else ""
		if who == "" and m.get_string(1).to_lower() != "that player":
			var slot := r._target(m.get_string(1))
			who = "TARGET_%d" % slot if slot >= 0 else ""
		return who != "" and _add(r, "ADD_MANA", {"mana": m.get_string(2).to_upper() if m.get_string(2).begins_with("{") else "{W|U|B|R|G}", "who": who})
	m = _m("^exile the bottom card of (target player's|your) graveyard$", s)
	if m != null:
		var g := r._target("target player") if m.get_string(1).to_lower() != "your" else -2
		return g != -1 and _add(r, "EXILE_BOTTOM_GY", {"who": "TARGET_%d" % g if g >= 0 else "CONTROLLER"})
	## "Put a menace counter on a creature you control.": as a +1/+1 counter would be put there
	m = _m("^put (an?|one|two|three|four|five|x) ([a-z]+(?: strike)?) counter(s?) on (an? [a-z ]+? you control)$", s)
	if m != null:
		var was := r._effects.size()
		if not r._clause("put %s +1/+1 counter%s on %s" % ["a" if m.get_string(1).to_lower() == "an" else m.get_string(1), m.get_string(3), m.get_string(4)]):
			return false
		for i in range(was, r._effects.size()):
			if str((r._effects[i] as Dictionary)["kind"]) == "PUT_COUNTER":
				((r._effects[i] as Dictionary)["params"] as Dictionary)["name"] = m.get_string(2).to_lower()
				return true
		return false
	## "Attacking Spirits get +1/+0 until end of turn.", "Creatures with no counters on them get -2/-2 until end of turn."
	m = _m("^((?:attacking |blocking )?[a-z]+?)s( you control| your opponents control| with (?!the )[a-z0-9 ]+?)? get ([+-]\\d+)/([+-]\\d+)(?: and gain ([a-z, ]+?))? until end of turn$", s)
	if m != null and (m.get_string(1).to_lower() == "creature" or SubtypeDb.canonical(m.get_string(1).get_slice(" ", m.get_string(1).get_slice_count(" ") - 1)) != ""):
		var them := OracleIr.EventWords._things(r, m.get_string(1) + m.get_string(2))
		var kws: Array = r._keywords(m.get_string(5)) if m.get_string(5) != "" else []
		return not them.is_empty() and OracleIr.words_known(them) and (m.get_string(5) == "" or not kws.is_empty()) \
			and _add(r, "PUMP", {"each": them, "power": int(m.get_string(3)), "toughness": int(m.get_string(4)), "keywords": kws, "duration": "END_OF_TURN"})
	return false


## "Regenerate target creature with power 5 or greater.", "... target Insect, Rat, Spider, or Squirrel."
static func _regenerate(r: OracleIr, s: String) -> bool:
	var m := _m("^regenerate (target .+)$", s)
	if m == null:
		return false
	var t := r._target(m.get_string(1))
	return t >= 0 and _add(r, "REGENERATE", {"target": t})


## "Counter target spell cast from a graveyard.", "Counter target spell with the chosen name.", "Counter target instant spell if it's blue.",
## "Counter target spell if its mana value is X."
static func _counter(r: OracleIr, s: String) -> bool:
	var m := _m("^counter target ((?:[a-z, ]+ )?spell) (cast from a graveyard|that was cast from a graveyard|with the chosen name|that wasn't cast from its owner's hand)$", s)
	if m != null:
		var q := _spell_kind(r, m.get_string(1))
		if q.has("bad"):
			return false
		match m.get_string(2).to_lower():
			"with the chosen name":
				q["name"] = "$chosen"
			"that wasn't cast from its owner's hand":
				q["not_cast_from"] = "HAND"
			_:
				q["cast_from"] = "GRAVEYARD"
		var slot := r._add_target("SPELL_ON_STACK", q)
		return slot >= 0 and _add(r, "COUNTER_SPELL", {"target": slot})
	m = _m("^counter target ((?:[a-z, ]+ )?spell) if (?:it's (white|blue|black|red|green)|(its mana value is x))$", s)
	if m != null:
		var kind := _spell_kind(r, m.get_string(1))
		var only := {"color": COLORS[m.get_string(2).to_lower()]} if m.get_string(2) != "" else {"mv": "X"}
		var at := r._add_target("SPELL_ON_STACK", kind) if not kind.has("bad") else -1
		return at >= 0 and _add(r, "COUNTER_SPELL", {"target": at, "if_target_matches": {"target": at, "query": only, "spell": true}})
	return false


static func _spell_kind(r: OracleIr, words: String) -> Dictionary:
	if words.to_lower() == "spell":
		return {}
	var q := r._general_query("target " + words)
	return q.duplicate(true) if not q.is_empty() and OracleIr.words_known(q) else {"bad": true}


# --- Lines ---------------------------------------------------------------------------------------------------------------------------------

static func line(def: CardDefinition, text: String) -> Array:
	var t := text.strip_edges().trim_suffix(".")
	match t.to_lower():
		"players can cast spells only during their own turns":
			return [OracleIr._st({"scope": "NONE", "ban": {"cast": {"filter": {}}, "who": "ANY", "turn": "NOT_THEIRS"}})]
		"players can cast spells and activate abilities only during their own turns":
			return [OracleIr._st({"scope": "NONE", "ban": {"cast": {"filter": {}}, "activate": {"any": true, "mana_too": true}, "who": "ANY", "turn": "NOT_THEIRS"}})]
		"players can't cycle cards":
			return [OracleIr._st({"scope": "NONE", "no_cycling": true})]
		"permanents can't phase in":
			return [OracleIr._st({"scope": "NONE", "no_phase_in": true})]
		"damage isn't removed from ~ during cleanup steps":
			return [OracleIr._st({"scope": "NONE", "keeps_damage": true})]
		"if you would proliferate, proliferate twice instead":
			return [OracleIr._st({"scope": "NONE", "proliferates": 2})]
		"you may play two additional lands on each of your turns":
			return [OracleIr._st({"scope": "NONE", "extra_land": 2})]
		"you may play an additional land on each of your turns":
			return [OracleIr._st({"scope": "NONE", "extra_land": 1})]
		"each player may play an additional land on each of their turns":
			return [OracleIr._st({"scope": "NONE", "extra_land": 1, "extra_land_who": "EACH"})]
		"lands can't enter the battlefield":
			return [OracleIr._st({"scope": "NONE", "cant_enter": {"query": {"type": "land"}}})]
		"~ isn't legendary if it's a token":
			return [OracleIr._st({"scope": "SELF", "change": {"super_remove": ["Legendary"]}, "condition": {"self_is": {"token": true}}})]
		"if you would gain life, draw that many cards instead":
			return [OracleIr._st({"scope": "NONE", "life_gain_draw": true})]
		"~ enters under the control of an opponent of your choice":
			return [OracleIr._st({"scope": "NONE", "enters_under": "OPPONENT"})]
		"enchanted player can't gain life":
			return [OracleIr._st({"scope": "NONE", "no_life_gain": "ENCHANTED"})]
		"players play with the top card of their libraries revealed":
			return [OracleIr._st({"scope": "NONE", "top_shown": "EACH"})]
	## "Nonland permanent cards in graveyards and libraries can't enter the battlefield." (Weathered Runestone)
	var m := _m("^((?:[a-z]+ )*)cards in graveyards( and libraries)? can't enter the battlefield$", t)
	if m != null:
		var q: Variant = OracleIr.new()._card_filter(m.get_string(1).strip_edges())
		if q is Dictionary and not (q as Dictionary).is_empty() and OracleIr.words_known(q):
			return [OracleIr._st({"scope": "NONE", "cant_enter": {"query": q, "zones": ["GRAVEYARD", "LIBRARY"] if m.get_string(2) != "" else ["GRAVEYARD"]}})]
	## "Instant and sorcery spells you control have lifelink." (RulesEngine.has_keyword, for what is on the stack)
	m = _m("^((?:[a-z, -]+ )?spells you (?:control|cast)) have (lifelink|deathtouch)$", t)
	if m != null:
		var sp := OracleIr.new()._spell_subject(m.get_string(1).to_lower().replace(" you control", " you cast"))
		if not sp.is_empty() and (not sp.has("filter") or OracleIr.words_known(sp["filter"])):
			return [OracleIr._st({"scope": "NONE", "spells_have": {"keyword": m.get_string(2).to_lower(), "spell": sp}})]
	## "[During your turn,] ~ and other Knights you control have flying.": the one and the others
	m = _m("^((?:during your turn, |as long as [^,]+, ))?~ and (?:(other) )?([a-z' -]+? you control) (have|get) (.+)$", t)
	if m != null and not t.contains("\""):
		var rest := OracleIr.new()._read_line(def, "%sother %s %s %s." % [m.get_string(1), m.get_string(3), m.get_string(4), m.get_string(5)])
		if rest.size() == 1 and str((rest[0] as Dictionary)["kind"]) == "STATIC" and str(((rest[0] as Dictionary)["static"] as Dictionary).get("scope", "")) == "OTHERS":
			var own: Dictionary = (rest[0] as Dictionary).duplicate(true)
			(own["static"] as Dictionary)["scope"] = "SELF"
			(own["static"] as Dictionary).erase("query")
			return [own, rest[0]]
	## "Creatures your opponents control have base toughness 1."
	m = _m("^(creatures(?: [a-z' ]+?)?) have base (power|toughness) (\\d+)$", t)
	if m != null:
		var grp := OracleIr.TypeWords._group(OracleIr.new(), m.get_string(1))
		if not grp.is_empty():
			var only: Array = [int(m.get_string(3)), null] if m.get_string(2).to_lower() == "power" else [null, int(m.get_string(3))]
			return [OracleIr._st({"scope": grp["scope"], "query": grp["query"], "base_pt": only})]
	## "~ gets +2/+0 for every seven cards in your graveyard."
	m = _m("^~ gets ([+-]\\d+)/([+-]\\d+) for every (two|three|four|five|six|seven|ten) (.+)$", t)
	if m != null:
		var each_one := OracleIr.new()._read_line(def, "~ gets %s/%s for each %s." % [m.get_string(1), m.get_string(2), OracleIr.MoreWords.singular(m.get_string(4))])
		var counted: Dictionary = (each_one[0] as Dictionary).get("static", {}) if each_one.size() == 1 else {}
		if counted.has("per"):
			counted["per_div"] = OracleIr._num(m.get_string(3))
			return each_one
		for side in ["x_power", "x_toughness"]:
			if counted.get(side) is Dictionary:
				(counted[side] as Dictionary)["div"] = OracleIr._num(m.get_string(3))
		if counted.has("x_power") or counted.has("x_toughness"):
			return each_one
	## "Creatures without flying or islandwalk can't attack." (Stormtide Leviathan)
	m = _m("^creatures without ([a-z ]+?) or ([a-z ]+?) can't (attack|block)$", t)
	if m != null:
		var kws := OracleIr.new()._keywords(m.get_string(1) + ", " + m.get_string(2))
		if kws.size() == 2:
			return [OracleIr._st({"scope": "ALL", "query": {"type": "creature", "none": kws.map(func(k: Variant) -> Dictionary: return {"keyword": str(k)})}, "keywords": ["Can't " + m.get_string(3).to_lower()]})]
	return _as_it_enters(def, t)


## "As ~ enters, discard your hand.", "As ~ enters, sacrifice all lands you control.", "As ~ enters, if it was kicked, mill four cards.": done as
## it enters, before anything can respond (CR 614.12). Only what asks nobody for a target.
static func _as_it_enters(_def: CardDefinition, t: String) -> Array:
	var m := _m("^as ~ enters, (?:if it was kicked, )?((?:discard|sacrifice all|mill|you lose|turn all|exile an?) .+)$", t)
	if m == null:
		return []
	var r := OracleIr.new()
	if not r._read_effects(m.get_string(1).left(1).to_upper() + m.get_string(1).substr(1) + ".") or not r._targets.is_empty() or OracleIr.has_note(r._effects):
		return []
	if not r._effects.all(func(fx: Dictionary) -> bool: return str(fx["kind"]) in ["EXILE_FROM", "DISCARD", "DISCARD_HAND", "SACRIFICE", "SACRIFICE_ALL", "MOVE_ALL", "MILL", "LOSE_LIFE", "FACE_DOWN"]):
		return []
	var trig := {"on": "AS_ENTERS"}
	if t.to_lower().begins_with("as ~ enters, if it was kicked, "):
		trig["condition"] = {"kicked": true}
	return [{"kind": "TRIGGERED", "trigger": trig, "costs": [], "targets": [], "restrictions": [], "effects": r._effects}]
