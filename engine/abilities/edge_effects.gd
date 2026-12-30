extends RefCounted
## Effects EdgeWords writes:
##   REPRIEVE {draw, life}  the next time its controller would lose the game this turn, they draw that many cards and have that much life instead
##   OWNERS_TUCK {query}    each of them goes to the top or bottom of its owner's library, as its owner chooses
##   TWIN_TOKENS {query}    the controller of each of them creates a token that's a copy of it
##   EACH_KINDS {who, among, kinds, then}  each of those players chooses one of each kind among what they control; then SACRIFICE_REST (the
##                          others are sacrificed) or HAND (the chosen ones go back)
##   JOIN_ATTACK {}         what this ability just put onto the battlefield is attacking (CR 508.4)
##   SPREAD_COUNTERS {name, query}  any number of the source's counters move onto them, one at a time (CR 122.5)
## and what a regeneration shield does as it's used ("When it regenerates this way, ...").
## No class_name: preload it (EdgeEffects).

const KINDS := ["REPRIEVE", "OWNERS_TUCK", "TWIN_TOKENS", "EACH_KINDS", "JOIN_ATTACK", "SPREAD_COUNTERS"]


static func handles(kind: String) -> bool:
	return KINDS.has(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	match str(fx.kind):
		"REPRIEVE":
			engine.state.reprieves.append({"pid": entry.controller_id, "turn": engine.state.turn_number, "draw": int(fx.params["draw"]), "life": int(fx.params["life"])})
		"OWNERS_TUCK":
			_owners_tuck(ex, engine, entry, source, fx)
		"TWIN_TOKENS":
			for o in ex._each(engine, entry, source, fx.params["query"]):
				AbilityExecutor.SpareEffects._do(ex, engine, entry, source, "CREATE_TOKEN", {"copy_of": "ID_%d" % (o as GameObject).object_id, "count": 1, "for": "PID_%d" % (o as GameObject).controller_id})
		"EACH_KINDS":
			_each_kinds(ex, engine, entry, source, fx)
		"JOIN_ATTACK":
			var landed: GameObject = engine.state.objects.get(int(entry.ctx.get("last_moved", 0)))
			if landed != null and landed.zone == EngineEnums.ZoneId.BATTLEFIELD:
				AbilityExecutor.PileEffects.join_attack(engine, source, landed)
		"SPREAD_COUNTERS":
			_spread(ex, engine, entry, source, fx)


static func _owners_tuck(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var goes: Array = []
	for raw in ex._each(engine, entry, source, fx.params["query"]):
		var o := raw as GameObject
		var ans := ex._ask(engine, entry, o.owner_id, "tuck_%d_%d" % [entry.cursor, o.object_id], "Put %s on the top or the bottom of your library?" % ex._name_of(engine, o.object_id),
			[{"value": "TOP", "label": "Top"}, {"value": "BOTTOM", "label": "Bottom"}])
		if ans.s == "paused":
			return
		goes.append([o, str(ans.value) if ans.s == "picked" else "TOP"])
	for row in goes:
		var it: GameObject = row[0]
		if str(row[1]) == "TOP":
			engine.state.zones.move(it.object_id, EngineEnums.ZoneId.LIBRARY, it.owner_id)
		else:
			engine.put_library_bottom(it.object_id, it.owner_id)


## "Each player chooses from the lands they control a land of each basic land type, then sacrifices the rest.": one permanent may be the choice
## for several kinds. Everybody chooses first (CR 101.4), in turn order, then it happens to all of them at once.
static func _each_kinds(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var count := engine.state.players.size()
	var seats: Array = ex._players_for(engine, entry, str(fx.params["who"]))
	seats.sort_custom(func(a: int, b: int) -> bool:
		return posmod(a - engine.state.active_player_id, count) < posmod(b - engine.state.active_player_id, count))
	var keeps := str(fx.params.get("then", "")) == "SACRIFICE_REST"
	var picked := {}
	var there: Array = []
	for raw in seats:
		var pid := int(raw)
		var mine: Array = ex._permanents_of(engine, pid, "").filter(func(o: GameObject) -> bool: return Query._matches(o, o, fx.params["among"]))
		there.append_array(mine)
		## (what's worth most to keep first; what's worth least to send back)
		mine.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) > _worth(engine, b) if keeps else _worth(engine, a) < _worth(engine, b))
		for i in (fx.params["kinds"] as Array).size():
			var kind: Dictionary = fx.params["kinds"][i]
			var open: Array = mine.filter(func(o: GameObject) -> bool: return Query._matches(o, o, kind))
			if open.is_empty():
				continue
			## (keeping, something not kept yet is better than the same one again; sending back, the same one again is)
			var fresh: Array = open.filter(func(o: GameObject) -> bool: return picked.has(o.object_id) != keeps)
			var best: GameObject = fresh[0] if not fresh.is_empty() else open[0]
			if open.size() == 1:
				picked[(open[0] as GameObject).object_id] = true
				continue
			var ans := ex._ask(engine, entry, pid, "kind_%d_%d_%d" % [entry.cursor, pid, i], "Choose a %s you control to %s." % [
				str(kind.get("subtype", kind.get("type", "permanent"))).to_lower() if not kind.has("subtype") else str(kind["subtype"]), "keep" if keeps else "return"],
				open.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)))
			if ans.s == "paused":
				return
			picked[int(ans.value) if ans.s == "picked" else best.object_id] = true
	for o in there:
		var id := (o as GameObject).object_id
		if keeps and not picked.has(id) and engine.can_be_sacrificed(o):
			engine.state.zones.sacrifice(id)
		elif not keeps and picked.has(id):
			engine.state.zones.move(id, EngineEnums.ZoneId.HAND, (o as GameObject).owner_id)
	engine.sba.check(engine)


static func _worth(engine: RulesEngine, o: GameObject) -> int:
	return RulesEngine.mana_value(o) * 2 + (engine.power_of(o) if engine.is_creature_now(o) else 0)


## "You may move any number of +1/+1 counters from ~ onto other creatures.": one at a time, until you stop. (The bot leaves them where they are.)
static func _spread(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var called := str(fx.params["name"])
	var had := int(source.counters.get(called, 0))
	var onto: Array = ex._each(engine, entry, source, fx.params["query"])
	var goes := {}
	var moved := 0
	while moved < had and not onto.is_empty() and engine.interactive_seats.has(entry.controller_id):
		var ans := ex._ask(engine, entry, entry.controller_id, "spread_%d_%d" % [entry.cursor, moved], "Move a %s counter onto which creature? (%d left on %s)" % [
			called, had - moved, ex._name_of(engine, source.object_id)], onto.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)), true)
		if ans.s == "paused":
			return
		if ans.s != "picked":
			break
		goes[int(ans.value)] = int(goes.get(int(ans.value), 0)) + 1
		moved += 1
	if moved == 0:
		return
	source.counters[called] = had - moved
	if had == moved:
		source.counters.erase(called)
	for id in goes:
		var o: GameObject = engine.state.objects.get(int(id))
		if o != null:
			ex.put_counters_on(engine, o, called, int(goes[id]))
	engine.sba.check(engine)


# --- Regeneration ------------------------------------------------------------------------------------------------------------------------------------

## Regenerating `o` with something to do as the shield is used: kept with the shield, in order.
static func shield_with(o: GameObject, entry: StackEntry, then: Variant) -> void:
	var rows: Array = o.marks.get_or_add("regen_then", [])
	while rows.size() < o.regen_shields - 1:
		rows.append({})
	rows.append({"do": then, "pid": entry.controller_id, "source_id": entry.source_id, "targets": entry.targets.duplicate()} if then is Array else {})


## A shield of `o` was just used (RulesEngine.destroy_permanent).
static func shield_used(engine: RulesEngine, o: GameObject) -> void:
	var before: Array = o.marks.get("regenerated", [-1, 0])
	o.marks["regenerated"] = [engine.state.turn_number, int(before[1]) + 1 if int(before[0]) == engine.state.turn_number else 1]
	var rows: Array = o.marks.get("regen_then", [])
	if rows.is_empty():
		return
	var row: Dictionary = rows.pop_front()
	if row.is_empty():
		return
	var effects: Array = []
	for d in row["do"]:
		var one := AbilityEffect.new()
		one.kind = StringName(str((d as Dictionary)["kind"]))
		one.params = ((d as Dictionary)["params"] as Dictionary).duplicate(true)
		effects.append(one)
	var made := engine.put_synthetic(engine.state.objects.get(int(row["source_id"])), int(row["pid"]), effects, {"object_id": o.object_id}, int(row["source_id"]))
	made.targets = (row["targets"] as Array).duplicate()


# --- Losing the game ---------------------------------------------------------------------------------------------------------------------------------

## Whether `p` keeps playing after all (SbaManager.lose): the first of their reprieves this turn is used up.
static func reprieved(st: GameState, p: PlayerState) -> bool:
	for row in st.reprieves:
		if int(row["pid"]) != p.player_id or int(row["turn"]) != st.turn_number:
			continue
		st.reprieves.erase(row)
		var engine: RulesEngine = st.engine.get_ref() as RulesEngine if st.engine != null else null
		if engine != null:
			for i in int(row["draw"]):
				engine.draw_card(p.player_id)
		if p.life != int(row["life"]):
			st.log.append(EngineEnums.EventType.LIFE_CHANGE, p.player_id, {to_player = p.player_id, amount = absi(int(row["life"]) - p.life), gain = p.life < int(row["life"])})
		p.life = int(row["life"])
		return true
	return false


## How far ahead of `me` the player `them` is, in what "target opponent who has more life than you do" compares.
static func ahead(engine: RulesEngine, them: int, me: int, what: String) -> int:
	return _much(engine, them, what) - _much(engine, me, what)


static func _much(engine: RulesEngine, pid: int, what: String) -> int:
	match what:
		"LIFE":
			return engine.state.players[pid].life
		"HAND":
			return (engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid) as Zone).object_ids.size()
		"YARD_CREATURES":
			return Array((engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, pid) as Zone).object_ids).filter(func(id: int) -> bool:
				var o: GameObject = engine.state.objects.get(id)
				return o != null and Query._matches(o, o, {"type": "creature"})).size()
		"LANDS":
			return engine.state.objects.values().filter(func(o: GameObject) -> bool:
				return o != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD and o.controller_id == pid and Query._matches(o, o, {"type": "land"})).size()
		"CREATURES":
			return engine.state.objects.values().filter(func(o: GameObject) -> bool:
				return o != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD and o.controller_id == pid and engine.is_creature_now(o)).size()
	return 0


## "a land with the same name as the exiled card" (Query named_as_exiled): the cards exiled with `source`.
static func named_as_exiled(o: GameObject, source: GameObject) -> bool:
	if source == null or source.game == null or not (o.definition is CardDefinition):
		return false
	var gs := source.game.get_ref() as GameState
	return gs != null and source.imprinted.any(func(id: Variant) -> bool:
		var card: GameObject = gs.objects.get(int(id))
		return card != null and card.zone == EngineEnums.ZoneId.EXILE and card.definition is CardDefinition \
			and (card.definition as CardDefinition).name == (o.definition as CardDefinition).name)
