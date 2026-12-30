extends RefCounted
## What RareWords (engine/cards/rare_words.gd) reads into effects of its own:
##   LOOK_AT_FACE {target}             you see what a face-down permanent is
##   ALL_TO_LIBRARY {query, bottom}    every one of them on top or on the bottom of its owner's library, in the order the owner likes (CR 401.4)
##   KEEP_ONE {query, random}          one of them is chosen (by you, or at random) and the others are destroyed
##   EXILE_BOTTOM_GY {who}             the card that has been in that graveyard the longest
## No class_name: preload it (RareEffects).

const KINDS := ["LOOK_AT_FACE", "ALL_TO_LIBRARY", "KEEP_ONE", "EXILE_BOTTOM_GY"]


static func handles(kind: String) -> bool:
	return KINDS.has(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	match str(fx.kind):
		"LOOK_AT_FACE":
			for o in ex._affected(engine, entry, source, fx):
				if engine.interactive_seats.has(entry.controller_id) and (o as GameObject).definition is CardDefinition:
					var card := (o as GameObject).definition as CardDefinition
					var seen: Dictionary = ex._ask(engine, entry, entry.controller_id, "face_%d" % (o as GameObject).object_id, "The face-down creature is %s." % card.name,
						[{"value": (o as GameObject).object_id, "label": card.name, "detail": card.type_line}], false)
					if str(seen["s"]) == "paused":
						return
		"ALL_TO_LIBRARY":
			_to_library(ex, engine, entry, source, fx)
		"KEEP_ONE":
			_keep_one(ex, engine, entry, source, fx)
		"EXILE_BOTTOM_GY":
			for pid in ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
				var gy: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, int(pid))
				if gy != null and not gy.object_ids.is_empty():
					engine.state.zones.move(int(gy.object_ids.back()), EngineEnums.ZoneId.EXILE, int(pid))


static func _to_library(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var bottom := bool(fx.params.get("bottom", false))
	var key := "to_library_%d" % entry.cursor
	if not entry.ctx.has(key):
		entry.ctx[key] = ex._each(engine, entry, source, fx.params["query"]).map(func(o: Variant) -> int: return (o as GameObject).object_id)
	var plan: Array = []
	for step in engine.state.players.size():
		var pid := (engine.state.active_player_id + step) % engine.state.players.size()
		var ids: Array = (entry.ctx[key] as Array).filter(func(i: Variant) -> bool:
			var o: GameObject = engine.state.objects.get(int(i))
			return o != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD and o.owner_id == pid)
		var order: Array = []
		while engine.interactive_seats.has(pid) and ids.size() > 1:
			var options: Array = ids.map(func(i: Variant) -> Dictionary: return ex._card_option(engine, int(i)))
			options.append({"value": -1, "label": "Any order", "detail": "Leave the rest in the order they're listed"})
			var ans: Dictionary = ex._ask(engine, entry, pid, "order_%d_%d" % [pid, order.size()],
				"Which card goes %s?" % ("on the bottom first" if bottom else "on top (first from the top)") if order.is_empty() else "Which card is next under it?", options, false)
			if str(ans["s"]) == "paused":
				return
			if not str(ans["s"]) == "picked" or int(ans["value"]) < 0:
				break
			ids.erase(int(ans["value"]))
			order.append(int(ans["value"]))
		plan.append([pid, order + ids])
	for part in plan:
		var line: Array = part[1]
		## (the first one ends up nearest the top: put the last there first)
		if not bottom:
			line.reverse()
		for id in line:
			var moved: GameObject = engine.state.zones.move(int(id), EngineEnums.ZoneId.LIBRARY, int(part[0]))
			var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, int(part[0]))
			if moved != null and lib != null and lib.object_ids.has(moved.object_id):
				lib.object_ids.erase(moved.object_id)
				if bottom:
					lib.object_ids.append(moved.object_id)
				else:
					lib.object_ids.push_front(moved.object_id)
	engine.sba.check(engine)


static func _keep_one(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var all: Array = ex._each(engine, entry, source, fx.params["query"])
	if all.is_empty():
		return
	var keep := 0
	## ("Choose up to two creatures. Destroy the rest.")
	if int(fx.params.get("n", 1)) > 1:
		var kept: Array = []
		while kept.size() < int(fx.params["n"]):
			var left: Array = all.filter(func(o: Variant) -> bool: return not kept.has((o as GameObject).object_id))
			if left.is_empty():
				break
			var said: Dictionary = ex._ask(engine, entry, entry.controller_id, "keep_%d" % kept.size(), "Choose up to %d to keep. The rest are destroyed." % int(fx.params["n"]),
				left.map(func(o: Variant) -> Dictionary: return ex._card_option(engine, (o as GameObject).object_id)), true)
			if str(said["s"]) == "paused":
				return
			if str(said["s"]) == "picked":
				kept.append(int(said["value"]))
				continue
			if str(said["s"]) == "auto":
				var own: Array = left.filter(func(o: Variant) -> bool: return (o as GameObject).controller_id == entry.controller_id)
				own.sort_custom(func(a: GameObject, b: GameObject) -> bool: return engine.power_of(a) > engine.power_of(b))
				kept.append_array(own.slice(0, int(fx.params["n"]) - kept.size()).map(func(o: Variant) -> int: return (o as GameObject).object_id))
			break
		for gone in all:
			if not kept.has((gone as GameObject).object_id):
				engine.destroy_permanent(gone)
		engine.sba.check(engine)
		return
	if bool(fx.params.get("random", false)):
		keep = (all[engine.state.rng.randi_range(0, all.size() - 1)] as GameObject).object_id
	else:
		var options: Array = all.map(func(o: Variant) -> Dictionary: return ex._card_option(engine, (o as GameObject).object_id))
		var ans: Dictionary = ex._ask(engine, entry, entry.controller_id, "keep_one", "Choose up to one to keep. The rest are destroyed.", options, true)
		if str(ans["s"]) == "paused":
			return
		if str(ans["s"]) == "picked":
			keep = int(ans["value"])
		elif str(ans["s"]) == "auto":
			var best := -1
			for o2 in all:
				if (o2 as GameObject).controller_id == entry.controller_id and engine.power_of(o2) > best:
					best = engine.power_of(o2)
					keep = (o2 as GameObject).object_id
	for o3 in all:
		if (o3 as GameObject).object_id != keep:
			engine.destroy_permanent(o3)
	engine.sba.check(engine)
