extends RefCounted
## Effects TailWords writes:
##   COME_IN      {tapped}: the card this ability belongs to goes from where it is (command zone, exile, graveyard) onto the battlefield
##   ORDER        {who | target / trigger_object ..., do: ATTACK | NO_ATTACK, at: YOU | SELF | ""}: for that player's (or that creature's controller's)
##                next turn their creatures (or that creature) attack if able, or can't (GameState.orders, CombatRules.on)
##   BLOCK_CAP    {n}: no player can block with more than that many creatures this combat
##   UNCAST_GONE  until end of turn a creature that would enter without having been cast is exiled instead
##   TOLL_EACH    {query, act: SACRIFICE | RETURN | DESTROY, life | mana, any}: that happens to each of those permanents unless its controller
##                (or anybody) pays for it
##   SHOW_FACE    {target, turn_up}: that face-down permanent is shown to everybody; if it's a card of that type you may turn it face up
## No class_name: preload it (TailEffects).

const KINDS := ["COME_IN", "ORDER", "BLOCK_CAP", "UNCAST_GONE", "TOLL_EACH", "SHOW_FACE"]


static func handles(kind: String) -> bool:
	return KINDS.has(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p: Dictionary = fx.params
	match str(fx.kind):
		"COME_IN":
			var card: GameObject = engine.state.objects.get(entry.source_id)
			## (it has to be the same card still in the same place, CR 400.7)
			if card == null or card.zone == EngineEnums.ZoneId.BATTLEFIELD or card.zone == EngineEnums.ZoneId.STACK or not (card.zone in [EngineEnums.ZoneId.COMMAND, EngineEnums.ZoneId.EXILE, EngineEnums.ZoneId.GRAVEYARD]):
				return
			var here: GameObject = engine.state.zones.move(card.object_id, EngineEnums.ZoneId.BATTLEFIELD, entry.controller_id)
			if here != null and here.zone == EngineEnums.ZoneId.BATTLEFIELD:
				here.tapped = here.tapped or bool(p.get("tapped", false))
				entry.ctx["last_moved"] = here.object_id
		"ORDER":
			_order(ex, engine, entry, source, fx)
		"BLOCK_CAP":
			if engine.state.combat is CombatState:
				var cs := engine.state.combat as CombatState
				cs.block_cap = int(p["n"]) if cs.block_cap < 0 else mini(cs.block_cap, int(p["n"]))
		"UNCAST_GONE":
			## ("if a nontoken creature would enter and it wasn't cast")
			if bool(p.get("cards_only", false)):
				engine.state.uncast_cards_turn = engine.state.turn_number
			else:
				engine.state.uncast_exiled_turn = engine.state.turn_number
		"TOLL_EACH":
			_toll(ex, engine, entry, source, fx)
		"SHOW_FACE":
			var down := AbilityExecutor.SpareEffects._aim(engine, entry, p)
			if down == null or down.zone != EngineEnums.ZoneId.BATTLEFIELD or not down.face_down or not (down.definition is CardDefinition):
				return
			var is_kind: bool = not p.has("turn_up") or (down.definition as CardDefinition).type_line.to_lower().contains(str(p["turn_up"]))
			if not entry.ctx.has("shown_%d" % entry.cursor):
				entry.ctx["shown_%d" % entry.cursor] = true
				engine.state.log.append(EngineEnums.EventType.NOTE, entry.controller_id, {text = "%s is revealed." % (down.definition as CardDefinition).name})
			if not p.has("turn_up") or not is_kind:
				return
			var ans := ex._ask_yes_no(engine, entry, entry.controller_id, "turn_%d" % entry.cursor, "Turn %s face up?" % (down.definition as CardDefinition).name, [down.object_id])
			if ans.s == "paused" or (ans.s == "picked" and not bool(ans.value)) or (ans.s != "picked" and down.controller_id != entry.controller_id):
				return
			engine.kw.turn_up_now(down)


## (their next turn: the one they begin after now, CR 500.1)
static func _order(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p: Dictionary = fx.params
	var rule := {"no_attack": true} if str(p["do"]) == "NO_ATTACK" else {"must": "attack"}
	match str(p.get("at", "")):
		"YOU":
			rule["at"] = entry.controller_id
		"SELF":
			rule["walker"] = entry.source_id
	var hold := func(seat: int, ids: Variant) -> void:
		var order := {"who": seat, "turns": engine.state.players[seat].turns_taken, "rule": rule}
		if ids is Array:
			order["ids"] = ids
		if rule.has("walker"):
			order["walker"] = rule["walker"]
		engine.state.orders.append(order)
	if p.has("who"):
		for seat in ex._players_for(engine, entry, str(p["who"])):
			if int(seat) >= 0 and int(seat) < engine.state.players.size():
				hold.call(int(seat), null)
		return
	for o in ex._affected(engine, entry, source, fx):
		hold.call((o as GameObject).controller_id, [(o as GameObject).object_id])


static func _toll(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p: Dictionary = fx.params
	var key := "toll_%d" % entry.cursor
	if not entry.ctx.has(key):
		var ids: Array = []
		var first := engine.state.active_player_id
		var seats: Array = range(engine.state.players.size())
		seats.sort_custom(func(a: int, b: int) -> bool: return posmod(a - first, seats.size()) < posmod(b - first, seats.size()))
		for seat in seats:
			for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
				var o: GameObject = engine.state.objects.get(oid)
				if o != null and o.controller_id == int(seat) and Query._matches(o, source if source != null else o, p["query"]):
					ids.append(o.object_id)
		entry.ctx[key] = {"ids": ids, "at": 0, "seat": 0, "lost": []}
	var kept: Dictionary = entry.ctx[key]
	var life := ex._value(engine, entry, source, p["life"]) if p.has("life") else 0
	var mana := str(p.get("mana", ""))
	while int(kept["at"]) < (kept["ids"] as Array).size():
		var thing: GameObject = engine.state.objects.get(int((kept["ids"] as Array)[int(kept["at"])]))
		var payers: Array = [] if thing == null else [thing.controller_id]
		if thing != null and bool(p.get("any", false)):
			payers = ex._players_for(engine, entry, "EACH_PLAYER")
		var saved := false
		while not saved and int(kept["seat"]) < payers.size():
			var seat: int = int(payers[int(kept["seat"])])
			var who: PlayerState = engine.state.players[seat]
			var able: bool = (who.can_pay(life) if p.has("life") else engine.can_afford(seat, ManaCost.parse(mana)))
			if able:
				var price: String = ("%d life" % life) if p.has("life") else mana
				var ans := ex._ask_yes_no(engine, entry, seat, "%s_%d_%d" % [key, int(kept["at"]), seat], "Pay %s to keep %s?" % [price, ex._name_of(engine, thing.object_id)], [thing.object_id])
				if ans.s == "paused":
					return
				## (a bot keeps its own things while that leaves it enough life)
				var pays: bool = bool(ans.value) if ans.s == "picked" else (thing.controller_id == seat and (not p.has("life") or who.life - life >= 10))
				if pays:
					if p.has("life"):
						engine.pay_life(seat, life)
						saved = true
					else:
						saved = engine.pay_now(seat, ManaCost.parse(mana))
			kept["seat"] = int(kept["seat"]) + 1
		if not saved and thing != null:
			(kept["lost"] as Array).append(thing.object_id)
		kept["at"] = int(kept["at"]) + 1
		kept["seat"] = 0
	## (they all go at once, CR 608.2e)
	for id in kept["lost"]:
		var gone: GameObject = engine.state.objects.get(int(id))
		if gone == null or gone.zone != EngineEnums.ZoneId.BATTLEFIELD:
			continue
		match str(p["act"]):
			"SACRIFICE":
				engine.state.zones.sacrifice(gone.object_id)
			"RETURN":
				engine.state.zones.move(gone.object_id, EngineEnums.ZoneId.HAND, gone.owner_id)
			"DESTROY":
				engine.destroy_permanent(gone)
	entry.ctx.erase(key)
