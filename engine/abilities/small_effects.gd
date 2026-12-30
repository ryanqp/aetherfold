extends RefCounted
## What the sentences of SmallWords (engine/cards/small_words.gd) do:
##   TURN_DOWN {}                      ~ is turned face down (CR 708.2b); a double-faced card can't be (CR 712.9)
##   PLAYER_SHIELD {who}               they have hexproof this turn (TargetingManager asks `shielded`)
##   DRAW_UP_TO {who, n}               each of them draws as many cards as they like, up to n
##   SHOW_SOME_DISCARD {who, n}        they show n cards of their hand (their pick); you choose one of those, which they discard
##   PICK_OF_TWO {who}                 one of the two targets is picked: it becomes the first target, the other the second
##   PICK_PUT {who, n, name, query}    a player puts counters on a permanent they choose
##   DOOR {target | pick, do}          a door of a Room is unlocked, or locked (Rooms.apply)
##   FLIP_UNTIL {}                     coins until one is lost; {"expr": "FLIPS_WON"} is how many were won
##   ATTACH_AT_RANDOM {}               ~, a Curse, moves to another opponent picked at random (it stays when there is none)
##   UNDER_TOP {target, n}             a permanent goes into its owner's library just beneath the top n cards
## No class_name: preload it (SmallEffects).

const KINDS := ["TURN_DOWN", "PLAYER_SHIELD", "DRAW_UP_TO", "SHOW_SOME_DISCARD", "PICK_OF_TWO", "PICK_PUT", "FLIP_UNTIL", "DOOR", "ATTACH_AT_RANDOM", "UNDER_TOP"]


static func handles(kind: String) -> bool:
	return kind in KINDS


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	match str(fx.kind):
		"TURN_DOWN":
			if source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD and not source.face_down and source.front_def == null \
					and not (source.definition is CardDefinition and (source.definition as CardDefinition).back_face != null):
				source.marks.erase("manifested")
				AbilityExecutor.SpareEffects.turn_down(engine, source)
		"PLAYER_SHIELD":
			for pid in ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
				engine.state.turn_marks["hexproof_%d" % int(pid)] = engine.state.turn_number
		"DRAW_UP_TO":
			_draw_up_to(ex, engine, entry, source, fx)
		"DOOR":
			ZoneManager.Rooms.apply(ex, engine, entry, source, fx)
		"SHOW_SOME_DISCARD":
			_show_some(ex, engine, entry, source, fx)
		"PICK_OF_TWO":
			_pick_of_two(ex, engine, entry, fx)
		"PICK_PUT":
			_pick_put(ex, engine, entry, source, fx)
		"ATTACH_AT_RANDOM":
			var others := engine.state.players.filter(func(p: PlayerState) -> bool:
				return p.player_id != entry.controller_id and not p.lost and source != null and TargetingManager.decode_player(source.attached_to) != p.player_id)
			if source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD and not others.is_empty():
				source.attached_to = TargetingManager.PLAYER_ID_BASE + (others[engine.state.rng.randi_range(0, others.size() - 1)] as PlayerState).player_id
		"UNDER_TOP":
			var under := ex._object_ref(engine, entry, source, fx.params.get("target", 0))
			if under == null or under.zone != EngineEnums.ZoneId.BATTLEFIELD:
				return
			var gone: GameObject = engine.state.zones.move(under.object_id, EngineEnums.ZoneId.LIBRARY, under.owner_id)
			if gone != null and gone.zone == EngineEnums.ZoneId.LIBRARY:
				var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, gone.owner_id)
				lib.object_ids.erase(gone.object_id)
				lib.object_ids.insert(clampi(ex._value(engine, entry, source, fx.params.get("n", 0)), 0, lib.object_ids.size()), gone.object_id)
		"FLIP_UNTIL":
			var won := 0
			var sure := engine.coins_are_won(entry.controller_id)
			while won < 100 and engine.flip_coin(entry.controller_id, sure and won == 0):
				won += 1
				RulesEngine.Events.tell(engine, "EV_COIN", {"player": entry.controller_id, "is": {"won": true}})
			RulesEngine.Events.tell(engine, "EV_COIN", {"player": entry.controller_id, "is": {"won": false}})
			entry.ctx["flips_won"] = won
			engine.state.log.append(EngineEnums.EventType.NOTE, entry.controller_id, {text = "Coin flips: %d won before the first one lost." % won})


## Whether an effect gave this player hexproof this turn.
static func shielded(state: GameState, pid: int) -> bool:
	return int(state.turn_marks.get("hexproof_%d" % pid, -1)) == state.turn_number


static func _draw_up_to(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var most := maxi(0, ex._value(engine, entry, source, fx.params.get("n", 1)))
	var plan: Array = []
	for raw in ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
		var pid := int(raw)
		var options: Array = []
		for n in range(most, -1, -1):
			options.append({"value": n, "label": "Draw %d card%s" % [n, "" if n == 1 else "s"] if n > 0 else "Draw none", "detail": ""})
		var ans := ex._ask(engine, entry, pid, "upto_%d_%d" % [entry.cursor, pid], "%s: draw how many cards?" % ex._name_of(engine, entry.source_id), options)
		if ans.s == "paused":
			return
		## (the bot takes them all, but never its last cards)
		var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
		plan.append([pid, int(ans.value) if ans.s == "picked" else mini(most, maxi(0, lib.object_ids.size() - 1))])
	for row in plan:
		for _i in int(row[1]):
			engine.draw_card(int(row[0]))


static func _show_some(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var n := maxi(0, ex._value(engine, entry, source, fx.params.get("n", 1)))
	for raw in ex._players_for(engine, entry, str(fx.params.get("who", "TARGET_0"))):
		var pid := int(raw)
		var hand: Array = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid).object_ids.duplicate()
		var shown: Array = hand
		if hand.size() > n:
			shown = []
			while shown.size() < n:
				var options: Array = []
				for oid in hand:
					if not shown.has(oid):
						options.append(ex._card_option(engine, int(oid)))
				var ans := ex._ask(engine, entry, pid, "show_%d_%d_%d" % [entry.cursor, pid, shown.size()], "Choose a card to show (%d of %d)." % [shown.size() + 1, n], options)
				if ans.s == "paused":
					return
				## (the bot shows what it needs least: its cheapest cards)
				var id := int(ans.value) if ans.s == "picked" else _cheapest(engine, options)
				shown.append(id)
		if shown.is_empty():
			continue
		var from: Array = shown.map(func(oid: Variant) -> Dictionary: return ex._card_option(engine, int(oid)))
		## ("you choose two of them")
		var goes: Array = []
		for k in mini(int(fx.params.get("picks", 1)), from.size()):
			var open: Array = from.filter(func(o: Dictionary) -> bool: return not goes.has(int(o["value"])))
			var pick := ex._ask(engine, entry, entry.controller_id, "shown_%d_%d_%d" % [entry.cursor, pid, k], "Choose %s card they discard." % ("the" if k == 0 else "another"), open)
			if pick.s == "paused":
				return
			goes.append(int(pick.value) if pick.s == "picked" else _dearest(engine, open))
		var names: Array = shown.map(func(oid: Variant) -> String: return ex._name_of(engine, int(oid)))
		engine.state.log.append(EngineEnums.EventType.NOTE, pid, {text = "%s shows %s." % [engine.state.players[pid].name, ", ".join(PackedStringArray(names))]})
		for gone in goes:
			if bool(fx.params.get("exile", false)):
				engine.state.zones.move(int(gone), EngineEnums.ZoneId.EXILE, pid)
			else:
				engine.discard_card(pid, int(gone))


static func _cmc(engine: RulesEngine, oid: int) -> int:
	var o: GameObject = engine.state.objects.get(oid)
	return (o.definition as CardDefinition).cmc if o != null and o.definition is CardDefinition else 0


static func _cheapest(engine: RulesEngine, options: Array) -> int:
	var best := int((options[0] as Dictionary)["value"])
	for op in options:
		if _cmc(engine, int((op as Dictionary)["value"])) < _cmc(engine, best):
			best = int((op as Dictionary)["value"])
	return best


static func _dearest(engine: RulesEngine, options: Array) -> int:
	var best := int((options[0] as Dictionary)["value"])
	for op in options:
		if _cmc(engine, int((op as Dictionary)["value"])) > _cmc(engine, best):
			best = int((op as Dictionary)["value"])
	return best


## The first two targets change places when the second is the one picked. With one of them gone, the one left is the only pick.
static func _pick_of_two(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var there: Array = []
	for i in mini(2, entry.targets.size()):
		var o: GameObject = engine.state.objects.get(int(entry.targets[i]))
		if o != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD:
			there.append(o)
	if there.is_empty():
		return
	var pick := (there[0] as GameObject).object_id
	if there.size() == 2:
		var who := str(fx.params.get("who", "CONTROLLER"))
		var seats: Array = ex._players_for(engine, entry, who)
		var pid := int(seats[0]) if not seats.is_empty() else entry.controller_id
		var options: Array = there.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id))
		var ans := ex._ask(engine, entry, pid, "of_two_%d" % entry.cursor, "%s: choose one of the two." % ex._name_of(engine, entry.source_id), options)
		if ans.s == "paused":
			return
		## (the bot gives up the lesser of its own, and picks the better of somebody else's)
		var second_better := engine.power_of(there[1]) + engine.toughness_of(there[1]) > engine.power_of(there[0]) + engine.toughness_of(there[0])
		var own := (there[0] as GameObject).controller_id == pid
		pick = int(ans.value) if ans.s == "picked" else (there[1 if second_better != own else 0] as GameObject).object_id
	if entry.targets.size() < 2:
		return
	if int(entry.targets[0]) != pick:
		entry.targets[1] = entry.targets[0]
		entry.targets[0] = pick
	elif there.size() == 1:
		entry.targets[1] = TargetingManager.NO_TARGET
	for key in ["t_seen", "t_names", "target_mvs"]:
		entry.ctx.erase(key)


static func _pick_put(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	for raw in ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
		var pid := int(raw)
		var q: Dictionary = fx.params.get("query", {})
		var name := str(fx.params.get("name", "+1/+1"))
		var options: Array = []
		var best := 0
		var best_power := -1000
		for o in ex._permanents_of(engine, pid, ""):
			if not Query._matches(o, o, q):
				continue
			options.append(ex._card_option(engine, (o as GameObject).object_id))
			var worth := engine.power_of(o) * (-1 if name in AbilityExecutor.MoreEffects.BAD_COUNTERS else 1)
			if worth > best_power:
				best_power = worth
				best = (o as GameObject).object_id
		if options.is_empty():
			continue
		var ans := ex._ask(engine, entry, pid, "put_%d_%d" % [entry.cursor, pid], "Choose what gets the counters (%s)." % name, options)
		if ans.s == "paused":
			return
		var on: GameObject = engine.state.objects.get(int(ans.value) if ans.s == "picked" else best)
		if on != null:
			ex.put_counters_on(engine, on, name, maxi(0, ex._value(engine, entry, source, fx.params.get("n", 1))))
			(entry.ctx.get_or_add("put_on", []) as Array).append(on.object_id)
