extends RefCounted

## Helpers for suites that play real catalog cards through RulesEngine.submit: cast or activate, choose targets, pay from
## lands, pass priority, resolve. Must not be named test_*.gd (it is not a suite).

const Fixtures := preload("res://tests/engine/fixtures.gd")


## The catalog lines found for a list of names: a suite asks for the same cards before each of its tests.
static var _lines_for: Dictionary = {}


## A card database with the shipped catalog's rows for `names` (only those lines are parsed, anew each time: nothing a test does to a card
## is seen by the next one).
static func load_db(names: Array) -> CardDatabase:
	var m := CatalogSource.Memory.new()
	var seen := {}
	for raw in _catalog_lines(names):
		var r: Variant = JSON.parse_string(raw)
		if not (r is Dictionary):
			continue
		var full := str((r as Dictionary).get("name", ""))
		var front := full.split(" // ")[0]
		for n2 in names:
			if (full == n2 or front == n2) and not seen.has(n2):
				seen[n2] = true
				m.add(r)
				## A double-faced card is also found by its front face's name, as the real catalog does.
				m.by_name[CatalogSource.Memory._norm(front)] = r
	var db := CardDatabase.new()
	db.setup(m)
	return db


static func _catalog_lines(names: Array) -> PackedStringArray:
	var key := "|".join(PackedStringArray(names))
	if _lines_for.has(key):
		return _lines_for[key]
	var out := PackedStringArray()
	var f := FileAccess.open("res://data/scryfall/catalog.jsonl", FileAccess.READ)
	## (the names are looked up, not searched for one by one in all 35,000 lines)
	var wanted := {}
	for n in names:
		wanted[str(n).replace("\"", "\\\"")] = true
	while f != null and not f.eof_reached():
		var raw := f.get_line()
		var hit := false
		var at := raw.find("\"name\":\"")
		while at >= 0 and not hit:
			var end := raw.find("\"", at + 8)
			while end > 0 and raw[end - 1] == "\\":
				end = raw.find("\"", end + 1)
			if end < 0:
				break
			var called := raw.substr(at + 8, end - at - 8)
			hit = wanted.has(called) or wanted.has(called.get_slice(" // ", 0))
			at = raw.find("\"name\":\"", end)
		if hit:
			out.append(raw)
	_lines_for[key] = out
	return out


## A 1v1 Commander game in player 0's first main phase on turn 3, both libraries stocked, player 0 holding priority.
static func new_game(db: CardDatabase, library_card: String = "Island") -> RulesEngine:
	var engine := Fixtures.empty_engine_1v1()
	engine.state.turn_number = 3
	engine.state.active_player_id = 0
	engine.state.phase = EngineEnums.Phase.MAIN_1
	engine.state.step = EngineEnums.Step.PRECOMBAT_MAIN
	for pid in 2:
		for _i in 10:
			Fixtures.spawn_named(engine, db, pid, EngineEnums.ZoneId.LIBRARY, library_card)
	engine.priority.give(engine.state, 0)
	return engine


## A card put straight into a zone, ready to use (no summoning sickness). Null when the catalog doesn't have it.
static func put(engine: RulesEngine, db: CardDatabase, pid: int, zone: int, card_name: String) -> GameObject:
	if db.definition_for(card_name) == null:
		return null
	var obj := Fixtures.spawn_named(engine, db, pid, zone, card_name)
	obj.summoned_this_turn = false
	return obj


static func lands(engine: RulesEngine, db: CardDatabase, pid: int, land: String, n: int) -> void:
	for _i in n:
		put(engine, db, pid, EngineEnums.ZoneId.BATTLEFIELD, land)


## Casts with automatic mana payment, choosing `targets` in order (one per target slot).
static func cast(engine: RulesEngine, pid: int, obj: GameObject, targets: Array = [], extra: Dictionary = {}) -> SubmitResult:
	var a := Fixtures.cast_spell(pid, obj.object_id)
	a.extra = {auto_pay = true}
	for k in extra.keys():
		a.extra[k] = extra[k]
	return _then_targets(engine, pid, engine.submit(a), targets)


static func ability(obj: GameObject, kind: StringName = &"ACTIVATED", index: int = 0) -> Ability:
	var n := 0
	for a in (obj.definition as CardDefinition).abilities:
		if (a as Ability).kind == kind:
			if n == index:
				return a
			n += 1
	return null


static func activate(engine: RulesEngine, pid: int, obj: GameObject, ab: Ability, targets: Array = [], extra: Dictionary = {}) -> SubmitResult:
	if ab == null:
		var bad := SubmitResult.new()
		bad.ok = false
		bad.error = "no such ability"
		return bad
	var a := Fixtures.activate_ability(pid, obj.object_id, ab.ability_id)
	a.extra = {auto_pay = true}
	for k in extra.keys():
		a.extra[k] = extra[k]
	return _then_targets(engine, pid, engine.submit(a), targets)


static func _then_targets(engine: RulesEngine, pid: int, r: SubmitResult, targets: Array) -> SubmitResult:
	var i := 0
	while r.ok and engine.state.mode == EngineEnums.EngineMode.CASTING and i < targets.size():
		var t := Fixtures.choose_targets(pid, [targets[i]])
		t.extra = {auto_pay = true}
		r = engine.submit(t)
		i += 1
	## Fewer targets than an "up to" spell has slots: the rest stay empty.
	while r.ok and engine.state.mode == EngineEnums.EngineMode.CASTING and engine._cast_targets.size() < engine._cast_queries.size() \
			and bool((engine._cast_queries[engine._cast_targets.size()] as Dictionary).get("optional", false)):
		var none := Fixtures.choose_targets(pid, [TargetingManager.NO_TARGET])
		none.extra = {auto_pay = true}
		r = engine.submit(none)
	return r


## Passes priority until the stack is empty, answering each question with `answer.call(decision)`: false declines, null (or
## no callable) says yes / takes the first option, anything else is the chosen option.
static func resolve(engine: RulesEngine, answer: Callable = Callable()) -> void:
	var guard := 0
	while guard < 80:
		guard += 1
		engine.process_zone_events()
		if engine.state.mode == EngineEnums.EngineMode.AWAITING_DECISION and engine.state.pending_decision is PlayerDecision:
			var dec := engine.state.pending_decision as PlayerDecision
			var a := GameAction.new()
			a.player_id = dec.player_id
			var v: Variant = answer.call(dec) if answer.is_valid() else null
			if v is bool and v == false:
				a.kind = GameAction.Kind.DECLINE_DECISION
			else:
				a.kind = GameAction.Kind.SUBMIT_DECISION
				if v != null and not (v is bool):
					a.extra = {choice = v}
				elif not dec.candidates.is_empty() and dec.kind != &"OPTIONAL_YES_NO":
					a.extra = {choice = dec.candidates[0]}
			engine.submit(a)
			continue
		if (engine.state.stack as MagicStack).is_empty():
			break
		engine.submit(Fixtures.pass_priority(int(engine.state.awaiting.get("player_id", engine.state.priority_player_id))))


## Passes priority (and answers questions, see resolve) until the given step begins and its triggers have resolved.
static func to_step(engine: RulesEngine, step: int, answer: Callable = Callable()) -> void:
	for _i in 60:
		resolve(engine, answer)
		if engine.state.step == step:
			return
		engine.submit(Fixtures.pass_priority(int(engine.state.awaiting.get("player_id", engine.state.priority_player_id))))


## The active player attacks with `attackers`; `blocks` is {attacker: blocker or [blockers]}. Plays on until `until` begins.
static func combat(engine: RulesEngine, attackers: Array, blocks: Dictionary = {}, until: int = EngineEnums.Step.POSTCOMBAT_MAIN, answer: Callable = Callable(),
		at: Dictionary = {}) -> String:
	to_step(engine, EngineEnums.Step.DECLARE_ATTACKERS, answer)
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_ATTACKERS
	a.player_id = engine.state.active_player_id
	a.extra = {attackers = attackers.map(func(o: GameObject) -> int: return o.object_id)}
	## (`at`: {attacker: the planeswalker or battle it attacks})
	if not at.is_empty():
		var aims := {}
		for k in at:
			aims[(k as GameObject).object_id] = (at[k] as GameObject).object_id
		a.extra["at"] = aims
	var r := engine.submit(a)
	if not r.ok:
		return r.error
	if until == EngineEnums.Step.DECLARE_ATTACKERS:
		resolve(engine, answer)
		return ""
	to_step(engine, EngineEnums.Step.DECLARE_BLOCKERS, answer)
	if not blocks.is_empty():
		var by := {}
		for k in blocks:
			var who: Array = blocks[k] if blocks[k] is Array else [blocks[k]]
			by[(k as GameObject).object_id] = who.map(func(o: GameObject) -> int: return o.object_id)
		if int(engine.state.awaiting.get("player_id", -1)) == engine.state.active_player_id:
			engine.submit(Fixtures.pass_priority(engine.state.active_player_id))
		var b := GameAction.new()
		b.kind = GameAction.Kind.DECLARE_BLOCKERS
		b.player_id = 1 - engine.state.active_player_id
		b.extra = {blockers = by}
		r = engine.submit(b)
		if not r.ok:
			return r.error
	to_step(engine, until, answer)
	return ""


static func count_in(engine: RulesEngine, zone: int, pid: int, card_name: String) -> int:
	var z: Zone = engine.state.zones.get_zone(zone, pid) if zone != EngineEnums.ZoneId.BATTLEFIELD else engine.state.zones.get_zone(zone)
	var n := 0
	for oid in z.object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.definition is CardDefinition and (o.definition as CardDefinition).name.split(" // ")[0] == card_name \
				and (zone != EngineEnums.ZoneId.BATTLEFIELD or o.controller_id == pid):
			n += 1
	return n


static func on_battlefield(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.controller_id == pid and o.definition is CardDefinition and (o.definition as CardDefinition).name.split(" // ")[0] == card_name:
			return o
	return null


static func tokens(engine: RulesEngine, pid: int) -> int:
	var n := 0
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.is_token and o.controller_id == pid:
			n += 1
	return n


static func hand(engine: RulesEngine, pid: int) -> int:
	return (engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid) as Zone).size()


static func life(engine: RulesEngine, pid: int) -> int:
	return int(engine.state.players[pid].life)
