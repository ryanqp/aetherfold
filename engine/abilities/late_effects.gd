extends RefCounted
## Effects LateWords writes:
##   FOES_HOME     {target}: every creature blocking or blocked by that one goes back to its owner's hand
##   KEEP_IN_YARD  {n}: you choose that many cards in your graveyard to keep and exile the rest
##   EXILED_BACK   {to HAND | GRAVEYARD}: each card exiled with this permanent goes there, to its owner's; "that much" afterwards is how many
##   YARD_SHUFFLED {who, query}: those cards in that player's graveyard are shuffled into their library
##   YARD_EXILED   {who}: every card in that player's graveyard is exiled
##   CRAFTED       the card this ability's cost exiled comes back transformed; it remembers the cards exiled to craft it (CR 702.167)
## No class_name: preload it (LateEffects).

const KINDS := ["FOES_HOME", "KEEP_IN_YARD", "EXILED_BACK", "YARD_SHUFFLED", "YARD_EXILED", "CRAFTED"]


static func handles(kind: String) -> bool:
	return KINDS.has(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p: Dictionary = fx.params
	match str(fx.kind):
		"FOES_HOME":
			var one := AbilityExecutor.SpareEffects._aim(engine, entry, p)
			if one != null and engine.state.combat is CombatState:
				var cs := engine.state.combat as CombatState
				var ids: Array = (cs.blockers.get(one.object_id, []) as Array).duplicate()
				for aid in cs.blockers:
					if (cs.blockers[aid] as Array).has(one.object_id):
						ids.append(int(aid))
				for id in ids:
					var foe: GameObject = engine.state.objects.get(int(id))
					if foe != null and foe.zone == EngineEnums.ZoneId.BATTLEFIELD:
						engine.state.zones.move(foe.object_id, EngineEnums.ZoneId.HAND, foe.owner_id)
		"KEEP_IN_YARD":
			_keep_in_yard(ex, engine, entry, int(p["n"]))
		"EXILED_BACK":
			var to: int = EngineEnums.ZoneId.HAND if str(p["to"]) == "HAND" else EngineEnums.ZoneId.GRAVEYARD
			var moved := 0
			for card in AbilityExecutor.PlayEffects._cards(ex, engine, entry, "WITH"):
				if engine.state.zones.move((card as GameObject).object_id, to, (card as GameObject).owner_id) != null:
					moved += 1
			entry.ctx["amount"] = moved
		"CRAFTED":
			var card: GameObject = engine.state.objects.get(int(entry.ctx.get("self_now", 0)))
			if card == null or card.zone != EngineEnums.ZoneId.EXILE or card.is_token or not CatalogEffects.turn_over(card):
				return
			## (before it lands: "When ~ enters, ... the exiled card used to craft it")
			for xid in entry.ctx.get("all_exiled", []):
				var used: GameObject = engine.state.objects.get(int(xid))
				if used != null and used.zone == EngineEnums.ZoneId.EXILE:
					used.marks["exiled_with"] = card.object_id
			var back: GameObject = engine.state.zones.move(card.object_id, EngineEnums.ZoneId.BATTLEFIELD, card.owner_id)
			if back == null:
				return
			entry.ctx["last_moved"] = back.object_id
			for xid2 in entry.ctx.get("all_exiled", []):
				var mat: GameObject = engine.state.objects.get(int(xid2))
				if mat != null and mat.zone == EngineEnums.ZoneId.EXILE:
					mat.marks["exiled_with"] = back.object_id
		"YARD_EXILED":
			for who in ex._players_for(engine, entry, str(p["who"])):
				for yid in engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, int(who)).object_ids.duplicate():
					engine.state.zones.move(int(yid), EngineEnums.ZoneId.EXILE, int(who))
		"YARD_SHUFFLED":
			for pid in ex._players_for(engine, entry, str(p["who"])):
				var yard: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, int(pid))
				for gid in yard.object_ids.duplicate():
					var dead: GameObject = engine.state.objects.get(int(gid))
					if dead != null and Query._matches(dead, source if source != null else dead, p["query"]):
						engine.state.zones.move(dead.object_id, EngineEnums.ZoneId.LIBRARY, int(pid))
				engine.shuffle_library(int(pid))


static func _keep_in_yard(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, n: int) -> void:
	var pid := entry.controller_id
	var ids: Array = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, pid).object_ids.duplicate()
	var keep: Array = []
	while keep.size() < n and keep.size() < ids.size() and ids.size() > n:
		var open: Array = ids.filter(func(i: Variant) -> bool: return not keep.has(int(i)))
		var ans := ex._ask(engine, entry, pid, "keep_yard_%d_%d_%d" % [entry.cursor, pid, keep.size()], "Choose a card in your graveyard to keep (%d of %d). The rest are exiled." % [keep.size() + 1, n],
			open.map(func(i: Variant) -> Dictionary: return ex._card_option(engine, int(i))))
		if ans.s == "paused":
			return
		if ans.s == "picked":
			keep.append(int(ans.value))
			continue
		## (the bot keeps its most expensive cards)
		open.sort_custom(func(a: Variant, b: Variant) -> bool: return RulesEngine.mana_value(engine.state.objects[int(a)]) > RulesEngine.mana_value(engine.state.objects[int(b)]))
		keep.append(int(open[0]))
	if ids.size() <= n:
		return
	for id in ids:
		if not keep.has(int(id)):
			engine.state.zones.move(int(id), EngineEnums.ZoneId.EXILE, pid)
