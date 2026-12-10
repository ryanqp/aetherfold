extends RefCounted

## Helpers for suites that play real catalog cards through RulesEngine.submit: cast or activate, choose targets, pay from
## lands, pass priority, resolve. Must not be named test_*.gd (it is not a suite).

const Fixtures := preload("res://tests/engine/fixtures.gd")


## A card database with the shipped catalog's rows for `names` (only those lines are parsed).
static func load_db(names: Array) -> CardDatabase:
	var m := CatalogSource.Memory.new()
	var f := FileAccess.open("res://data/scryfall/catalog.jsonl", FileAccess.READ)
	var seen := {}
	while f != null and not f.eof_reached():
		var raw := f.get_line()
		var hit := false
		for n in names:
			if raw.contains("\"name\":\"%s" % n):
				hit = true
				break
		if not hit:
			continue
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
