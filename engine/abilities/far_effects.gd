extends RefCounted
## Effects FarWords writes:
##   OUTSIDE  {}: a card from outside the game would come in: a Commander game has none (CR 903.11), which is noted in History
##   OWN_BOTTOM  {}: ~ goes on the bottom of its owner's library, from the battlefield or the graveyard
##   TAX_STACK {cost, what SPELLS | ABILITIES | BOTH}: each of the opponents' spells / abilities is countered unless its controller pays
##   EXILED_HOME {query, to HAND | GRAVEYARD}: every card in exile like that goes to its owner's zone
##   SAC_UNLESS_TOTAL {query, n}: ~ is sacrificed unless its controller sacrifices any number of others like that with total power n or more
##   BINNED_HOME {}: the card manifest dread put into the graveyard goes to its owner's hand
##   PHASE_SWAP  {}: phased-out creatures phase in and creatures with phasing phase out, at the same time (CR 702.26)
##   SHUFFLED_HOME {target}: the targeted card is shuffled into its owner's library
##   SAC_IF_NONE {}: ~ is sacrificed when the choice before (DO_SOME) took nothing
##   EXILE_TILL_MONARCH {target}: exiled until an opponent becomes the monarch (CR 610.3)
## No class_name: preload it (FarEffects).

const KINDS := ["OUTSIDE", "OWN_BOTTOM", "TAX_STACK", "EXILED_HOME", "PHASE_SWAP", "SHUFFLED_HOME", "SAC_IF_NONE", "EXILE_TILL_MONARCH", "BINNED_HOME", "SAC_UNLESS_TOTAL"]


static func handles(kind: String) -> bool:
	return KINDS.has(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	match str(fx.kind):
		"OWN_BOTTOM":
			if source != null and source.zone in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.GRAVEYARD]:
				engine.put_library_bottom(source.object_id, source.owner_id)
		"TAX_STACK":
			_tax_stack(ex, engine, entry, fx)
		"SAC_UNLESS_TOTAL":
			_sac_unless_total(ex, engine, entry, source, fx)
		"PHASE_SWAP":
			_phase_swap(engine)
		"BINNED_HOME":
			var binned: GameObject = engine.state.objects.get(int(entry.ctx.get("binned", 0)))
			if binned != null and binned.zone == EngineEnums.ZoneId.GRAVEYARD:
				engine.state.zones.move(binned.object_id, EngineEnums.ZoneId.HAND, binned.owner_id)
		"SHUFFLED_HOME":
			var slot := int(fx.params["target"])
			var gone: GameObject = engine.state.objects.get(int(entry.targets[slot])) if slot < entry.targets.size() else null
			if gone != null:
				engine.state.zones.move(gone.object_id, EngineEnums.ZoneId.LIBRARY, gone.owner_id)
				engine.shuffle_library(gone.owner_id)
		"SAC_IF_NONE":
			if int(entry.ctx.get("did_some", 0)) == 0 and source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD and source.controller_id == entry.controller_id:
				engine.state.zones.sacrifice(source.object_id)
		"EXILE_TILL_MONARCH":
			var at := int(fx.params["target"])
			var held: GameObject = engine.state.objects.get(int(entry.targets[at])) if at < entry.targets.size() else null
			if held != null and held.zone == EngineEnums.ZoneId.BATTLEFIELD:
				var away: GameObject = engine.state.zones.move(held.object_id, EngineEnums.ZoneId.EXILE, held.owner_id)
				if away != null:
					engine.state.till_monarch.append({"card": away.object_id, "pid": entry.controller_id})
		"EXILED_HOME":
			for o in engine.state.objects.values():
				var card := o as GameObject
				if card != null and card.zone == EngineEnums.ZoneId.EXILE and Query._matches(card, source if source != null else card, fx.params.get("query", {})):
					engine.state.zones.move(card.object_id, Query._zone_id(str(fx.params.get("to", "HAND"))), card.owner_id)
		"OUTSIDE":
			ex._note(engine, entry.controller_id, "Nothing happens: cards from outside the game can't be brought into a Commander game.")


## "You may reveal ~ from your opening hand. If you do, at the beginning of the first upkeep, ...": static `opening` {step, whose, ability}, looked for once,
## as the hands are kept. It costs nothing, so it's always shown; what it says for each comes back. (The game starts in the first player's main phase, so
## what waits for that turn's upkeep or first main phase happens at once.)
static func opening(engine: RulesEngine) -> Array:
	var said: Array = []
	var first := int(engine.state.active_player_id)
	for n in engine.state.players.size():
		var pid := (first + n) % engine.state.players.size()
		for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid).object_ids.duplicate():
			var card: GameObject = engine.state.objects.get(oid)
			if card == null or not (card.definition is CardDefinition):
				continue
			for ab in (card.definition as CardDefinition).abilities:
				if (ab as Ability).kind != &"STATIC" or not (ab as Ability).static_spec.has("opening"):
					continue
				var rule: Dictionary = (ab as Ability).static_spec["opening"]
				var got: Array = IrLoader.new().from_dict({"abilities": [rule["ability"]]})
				if got.is_empty():
					continue
				## ("If ~ is in your opening hand and you're not the starting player": asked before anything else happens)
				if bool(rule.get("second", false)):
					if pid != first:
						engine.put_synthetic(card, pid, (got[0] as Ability).effects, {}, card.object_id)
					continue
				said.append("%s reveals %s from their opening hand." % [str(engine.state.players[pid].name), (card.definition as CardDefinition).name])
				## ("when each opponent casts their first spell of the game, ...": it waits from the very start)
				if str(rule["step"]) == "NOW":
					var waits := StackEntry.new()
					waits.controller_id = pid
					waits.source_id = card.object_id
					for wfx in (got[0] as Ability).effects:
						engine.executor._apply(engine, waits, card, wfx)
				elif str(rule["whose"]) == "ANY" or pid == first:
					engine.put_synthetic(null, pid, (got[0] as Ability).effects, {}, card.object_id)
				else:
					engine.state.delayed.append({"step": str(rule["step"]), "whose": "YOURS", "turn": engine.state.turn_number, "step_index": int(engine.state.step),
						"controller": pid, "object_id": card.object_id, "effects": (got[0] as Ability).effects, "ctx": {}, "targets": [], "choices": {}})
	return said


## An opponent of whoever exiled them became the monarch: those cards come back at once.
static func monarch_changed(engine: RulesEngine, to: int) -> void:
	var still: Array = []
	var back: Array = []
	for row in engine.state.till_monarch:
		(still if int(row["pid"]) == to else back).append(row)
	engine.state.till_monarch = still
	for row2 in back:
		var card: GameObject = engine.state.objects.get(int(row2["card"]))
		if card != null and card.zone == EngineEnums.ZoneId.EXILE:
			engine.state.zones.move(card.object_id, EngineEnums.ZoneId.BATTLEFIELD, card.owner_id)


## "Sacrifice it unless you sacrifice any number of creatures with total power 12 or greater." (Phyrexian Dreadnought may be one of them itself, which
## is the same as not paying.)
static func _sac_unless_total(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD or source.controller_id != entry.controller_id:
		return
	var pid := entry.controller_id
	var need := int(fx.params["n"])
	var pool: Array = ex._each(engine, entry, source, fx.params["query"]).filter(func(o: GameObject) -> bool:
		return o.controller_id == pid and o != source and engine.can_be_sacrificed(o) and engine.power_of(o) > 0)
	pool.sort_custom(func(a: GameObject, b: GameObject) -> bool: return engine.power_of(a) > engine.power_of(b))
	var total := func(list: Array) -> int:
		return list.reduce(func(sum: int, o: GameObject) -> int: return sum + engine.power_of(o), 0)
	var picked: Array = []
	if int(total.call(pool)) >= need and engine.interactive_seats.has(pid):
		while int(total.call(picked)) < need:
			var options: Array = []
			for o in pool:
				if not picked.has(o):
					options.append(ex._card_option(engine, (o as GameObject).object_id))
			var ans := ex._ask(engine, entry, pid, "sac_total_%d" % picked.size(), "Sacrifice creatures with total power %d or greater to keep %s (%d so far)?" % [need,
				ex._name_of(engine, source.object_id), int(total.call(picked))], options, true)
			if ans.s == "paused":
				return
			if ans.s != "picked":
				picked.clear()
				break
			picked.append(engine.state.objects.get(int(ans.value)))
	if picked.is_empty():
		engine.state.zones.sacrifice(source.object_id)
		return
	for gone in picked:
		engine.state.zones.sacrifice((gone as GameObject).object_id)


static func _phase_swap(engine: RulesEngine) -> void:
	var board: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	var going: Array = []
	for oid in board.object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o != null and engine.is_creature_now(o) and engine.has_keyword(o, "Phasing") and not RulesEngine.CombatRules.has(engine, o, "no_phase"):
			going.append(o)
	var coming: Array = engine.state.objects.values().filter(func(o: GameObject) -> bool:
		return o != null and o.phased_out and o.zone == EngineEnums.ZoneId.BATTLEFIELD and o.definition is CardDefinition and (o.face_down or (o.definition as CardDefinition).is_creature()))
	for back in coming:
		(back as GameObject).phased_out = false
		if not board.object_ids.has((back as GameObject).object_id):
			board.object_ids.append((back as GameObject).object_id)
	for out in going:
		(out as GameObject).phased_out = true
		board.object_ids.erase((out as GameObject).object_id)
		engine.triggers.fire_object_event(engine, "PHASED_OUT", out, engine.triggers._ctx_for(engine, out))
	for back2 in coming:
		engine.triggers.fire_object_event(engine, "PHASED_IN", back2, engine.triggers._ctx_for(engine, back2))


## "For each spell and ability your opponents control, counter it unless its controller pays {4}." (Whirlwind Denial): one after another, the one on
## top first; whoever can't or won't pay loses it.
static func _tax_stack(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var what := str(fx.params.get("what", "BOTH"))
	if not entry.ctx.has("taxed"):
		var ids: Array = []
		for e in (engine.state.stack as MagicStack).entries:
			var on := e as StackEntry
			if on.stack_id != entry.stack_id and on.controller_id != entry.controller_id and (what == "BOTH" or (what == "SPELLS") == (on.object_id != 0)):
				ids.append(on.stack_id)
		entry.ctx["taxed"] = ids
	var price := ManaCost.parse(str(fx.params["cost"]))
	for sid in entry.ctx["taxed"]:
		var key := "tax_%d" % int(sid)
		if entry.choices.has(key + "_done"):
			continue
		var found: StackEntry = null
		for e2 in (engine.state.stack as MagicStack).entries:
			if (e2 as StackEntry).stack_id == int(sid):
				found = e2
		if found == null:
			continue
		var payer := found.controller_id
		var paid := false
		if engine.can_afford(payer, price):
			var a := ex._ask_yes_no(engine, entry, payer, key, "%s: pay %s, or %s is countered?" % [ex._name_of(engine, entry.source_id), str(fx.params["cost"]),
				ex._name_of(engine, found.object_id if found.object_id != 0 else found.source_id)], [])
			if a.s == "paused":
				return
			paid = (a.s == "auto" or bool(a.value)) and a.s != "declined" and engine.pay_now(payer, price)
		entry.choices[key + "_done"] = true
		if not paid:
			engine.counter_entry(int(sid))
