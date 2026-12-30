extends RefCounted
## Effects HemWords writes:
##   KIND_BY_KIND {target}          for each kind of counter on it: one more of that kind, or one less
##   ONE_MORE {target}              one kind of counter on it is chosen, and there's one more of it
##   EACH_HITS {query, n, target | trigger_object}   each such creature deals n damage to that one (each is its own source)
##   YARD_BOTTOM {who}              those players' graveyards go to the bottom of their libraries, in a random order
##   ALL_COMMANDERS {}              every commander in the command zone enters under your control
##   TOKEN_THIEF {}                 tokens your opponents would create this turn are created under your control
##   PICK_TALLY {tally_of, query, tapped}   up to one card of a tally ("discarded this way") onto the battlefield under your control
## No class_name: preload it (HemEffects).

const KINDS := ["KIND_BY_KIND", "ONE_MORE", "EACH_HITS", "YARD_BOTTOM", "ALL_COMMANDERS", "TOKEN_THIEF", "PICK_TALLY"]


const NookEffects = preload("res://engine/abilities/nook_effects.gd")


static func handles(kind: String) -> bool:
	return kind in KINDS or NookEffects.handles(kind)


static func _aim(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> GameObject:
	if bool(fx.params.get("trigger_object", false)):
		return engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
	var slot := int(fx.params.get("target", 0))
	return engine.state.objects.get(int(entry.targets[slot])) if slot < entry.targets.size() else null


static func _kinds_on(o: GameObject) -> Array:
	var names: Array = o.counters.keys().filter(func(k: Variant) -> bool: return int(o.counters[k]) > 0)
	names.sort()
	return names


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	if NookEffects.handles(str(fx.kind)):
		NookEffects.apply(ex, engine, entry, source, fx)
		return
	match str(fx.kind):
		"KIND_BY_KIND":
			var on := _aim(engine, entry, fx)
			if on == null or on.zone != EngineEnums.ZoneId.BATTLEFIELD:
				return
			var plan := {}
			for k in _kinds_on(on):
				var ans := ex._ask(engine, entry, pid, "kind_%d_%s" % [entry.cursor, str(k)], "%s counters on %s: one more, or one less?" % [str(k), ex._name_of(engine, on.object_id)],
					[{"value": 1, "label": "Put one on"}, {"value": -1, "label": "Remove one"}])
				if ans.s == "paused":
					return
				## (left to itself: more of what helps, on what you control; the other way round on the rival's)
				var good := not str(k) in ["-1/-1", "stun", "time", "bounty", "doom", "rust"]
				plan[k] = int(ans.value) if ans.s == "picked" else (1 if good == (on.controller_id == pid) else -1)
			for k in plan:
				if int(plan[k]) > 0:
					engine.add_counters(on, str(k), 1, pid)
				else:
					KeywordEffects._counters(on, str(k), -1)
			engine.sba.check(engine)
		"ONE_MORE":
			## ("For each non-Saga permanent, choose a counter on it. You may put an additional counter of that kind on that permanent.")
			if fx.params.get("each") is Dictionary:
				var extra := {}
				for raw in ex._each(engine, entry, source, fx.params["each"]):
					var o: GameObject = raw
					var kinds := _kinds_on(o)
					if kinds.is_empty():
						continue
					var list: Array = kinds.map(func(k: Variant) -> Dictionary: return {"value": str(k), "label": "One more %s counter" % str(k)})
					var pick := ex._ask(engine, entry, pid, "one_more_%d_%d" % [entry.cursor, o.object_id], "%s: one more counter?" % ex._name_of(engine, o.object_id), list, true)
					if pick.s == "paused":
						return
					if pick.s == "picked":
						extra[o] = str(pick.value)
					elif pick.s == "auto" and (o.controller_id == pid) != (str(kinds[0]) in ["-1/-1", "stun"]):
						extra[o] = str(kinds[0])
				for o in extra:
					engine.add_counters(o, str(extra[o]), 1, pid)
				engine.sba.check(engine)
				return
			var held := _aim(engine, entry, fx)
			if held == null or held.zone != EngineEnums.ZoneId.BATTLEFIELD or _kinds_on(held).is_empty():
				return
			## ("for each kind of counter ..., give it another counter of that kind")
			if bool(fx.params.get("all", false)):
				for kind in _kinds_on(held):
					engine.add_counters(held, str(kind), 1, pid)
				engine.sba.check(engine)
				return
			var options: Array = _kinds_on(held).map(func(k: Variant) -> Dictionary: return {"value": str(k), "label": str(k).capitalize() if not str(k).contains("/") else str(k)})
			var got := ex._ask(engine, entry, pid, "one_more_%d" % entry.cursor, "One more counter of which kind?", options)
			if got.s == "paused":
				return
			engine.add_counters(held, str(got.value) if got.s == "picked" else str(options[0]["value"]), 1, pid)
			engine.sba.check(engine)
		"EACH_HITS":
			var hit := _aim(engine, entry, fx)
			if hit == null or hit.zone != EngineEnums.ZoneId.BATTLEFIELD:
				return
			for by in ex._each(engine, entry, source, fx.params["query"]):
				engine.damage_object(by, hit, int(fx.params["n"]))
			engine.sba.check(engine)
		"YARD_BOTTOM":
			for who in ex._players_for(engine, entry, str(fx.params["who"])):
				var ids: Array = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, int(who)).object_ids.duplicate()
				engine.state.rng.shuffle(ids)
				for id in ids:
					engine.put_library_bottom(int(id), int(who))
		"ALL_COMMANDERS":
			for p in engine.state.players:
				for id in engine.state.zones.get_zone(EngineEnums.ZoneId.COMMAND, p.player_id).object_ids.duplicate():
					var o: GameObject = engine.state.objects.get(int(id))
					if o != null and o.is_commander and o.definition is CardDefinition:
						engine.state.zones.move(o.object_id, EngineEnums.ZoneId.BATTLEFIELD, pid)
			engine.sba.check(engine)
		"TOKEN_THIEF":
			engine.state.token_thief = [engine.state.turn_number, pid]
		"PICK_TALLY":
			var cards: Array = (entry.ctx.get("tally_" + str(fx.params["tally_of"]), []) as Array).filter(func(o: GameObject) -> bool:
				return o != null and o.zone == EngineEnums.ZoneId.GRAVEYARD and Query._matches(o, source if source != null else o, fx.params["query"]))
			if cards.is_empty():
				return
			var said := ex._ask(engine, entry, pid, "tally_pick_%d" % entry.cursor, "Put one of these onto the battlefield, or none.", cards.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)), true)
			if said.s == "paused" or said.s == "declined":
				return
			var there: GameObject = engine.state.zones.move(int(said.value) if said.s == "picked" else (cards[0] as GameObject).object_id, EngineEnums.ZoneId.BATTLEFIELD, pid)
			if there != null and bool(fx.params.get("tapped", false)):
				engine.land_tapped(there)


## Amounts HemWords writes (AbilityExecutor._value): KINDS_AMONG {among} (how many subtypes the permanents have between them), EVENT_COUNTERS
## {name} (counters on what the trigger is about), EVENT_KICKS (how often the spell of the trigger was kicked); null for others.
static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	match str(d.get("expr", "")):
		"KINDS_AMONG":
			var kinds := {}
			for o in ex._each(engine, entry, source, d["among"]):
				for kind in (engine.layers.snapshot(engine.state, o) as Dictionary).get("subtypes", []):
					kinds[str(kind).to_lower()] = true
			return kinds.size()
		"EVENT_COUNTERS":
			var on: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			if on == null:
				return 0
			var n := 0
			for k in on.counters:
				if str(d.get("name", "*")) in ["*", str(k)]:
					n += int(on.counters[k])
			return n
		"EVENT_KICKS":
			var spell: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			return spell.kicked if spell != null else 0
	return NookEffects.value(ex, engine, entry, source, d)

