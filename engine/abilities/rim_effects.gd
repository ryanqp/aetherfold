extends RefCounted
## Effects RimWords writes:
##   ONE_OF_THEM {name, among}      a counter on one of the targets in the slots `among`, its controller's choice as it happens
##   OWNER_TUCKS {target}           the owner of a spell or permanent puts it on the top or the bottom of their library, their choice
##   HIT_EACH {query, n}            damage to each such creature, worked out for each one ("for each Aura attached to that creature")
##   STRIP_COUNTERS {name, who}     every counter of that name off everything those players control
##   DOUBLE_TOUGH {query}           the toughness of each such creature doubled until end of turn (CR 701.10)
##   SHUFFLE_THESE {query, self}    each of those (and ~) shuffled into its owner's library
## No class_name: preload it (RimEffects).

const KINDS := ["HIT_ONE_OF", "SHUFFLE_THESE", "ONE_OF_THEM", "OWNER_TUCKS", "HIT_EACH", "STRIP_COUNTERS", "DOUBLE_TOUGH"]


static func handles(kind: String) -> bool:
	return kind in KINDS


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	match str(fx.kind):
		## "~ deals 1 damage to that player or a planeswalker that player controls."
		"HIT_ONE_OF":
			for pid0 in ex._players_for(engine, entry, str(fx.params["who"])).slice(0, 1):
				var walkers: Array = ex._permanents_of(engine, int(pid0), "").filter(func(o: GameObject) -> bool: return Query._matches(o, o, {"type": "planeswalker"}))
				var at := int(TargetingManager.encode_player(int(pid0)))
				if not walkers.is_empty():
					var options: Array = [{"value": at, "label": str(engine.state.players[int(pid0)].name)}]
					for w in walkers:
						options.append(ex._card_option(engine, (w as GameObject).object_id))
					var ans := ex._ask(engine, entry, entry.controller_id, "hit_%d" % entry.cursor, "Deal the damage to which one?", options)
					if ans.s == "paused":
						return
					if ans.s == "picked":
						at = int(ans.value)
				if TargetingManager.decode_player(at) >= 0:
					ex._damage_player(engine, entry, int(pid0), int(fx.params["n"]), entry.source_id)
				elif engine.state.objects.has(at):
					engine.damage_object(source, engine.state.objects[at], int(fx.params["n"]))
					engine.sba.check(engine)
		"SHUFFLE_THESE":
			var goes: Array = ex._each(engine, entry, source, fx.params["query"])
			if bool(fx.params.get("self", false)) and source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD and not goes.has(source):
				goes.append(source)
			var owners := {}
			for o in goes:
				owners[(o as GameObject).owner_id] = true
				engine.state.zones.move((o as GameObject).object_id, EngineEnums.ZoneId.LIBRARY, (o as GameObject).owner_id)
			for pid in owners:
				engine.shuffle_library(int(pid))
		"ONE_OF_THEM":
			_one_of_them(ex, engine, entry, fx)
		"OWNER_TUCKS":
			_owner_tucks(ex, engine, entry, fx)
		"HIT_EACH":
			## (all of it is dealt at once: worked out first)
			var hits: Array = []
			for o in ex._each(engine, entry, source, fx.params["query"]):
				hits.append([o, ex._value(engine, entry, o, fx.params["n"])])
			for hit in hits:
				if int(hit[1]) > 0:
					entry.ctx["damage_dealt"] = int(entry.ctx.get("damage_dealt", 0)) + engine.damage_object(source, hit[0], int(hit[1]))
			engine.sba.check(engine)
		"STRIP_COUNTERS":
			for pid in ex._players_for(engine, entry, str(fx.params["who"])):
				for o in ex._permanents_of(engine, int(pid), ""):
					for kind in ((o as GameObject).counters.keys() if str(fx.params["name"]) == "*" else [str(fx.params["name"])]):
						var there := int((o as GameObject).counters.get(str(kind), 0))
						if there > 0:
							KeywordEffects._counters(o, str(kind), -there)
							entry.ctx["picked_number"] = int(entry.ctx.get("picked_number", 0)) + there
		"DOUBLE_TOUGH":
			for o in ex._each(engine, entry, source, fx.params["query"]):
				if engine.is_creature_now(o):
					var eff := ContinuousEffect.new()
					eff.object_ids = [(o as GameObject).object_id]
					eff.source_id = entry.source_id
					eff.controller_id = entry.controller_id
					eff.timestamp = engine.state.next_timestamp
					engine.state.next_timestamp += 1
					eff.until_eot = true
					eff.toughness = engine.toughness_of(o)
					engine.state.effects.append(eff)


static func _one_of_them(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var options: Array = []
	var there: Array = []
	for slot in fx.params["among"]:
		var o: GameObject = engine.state.objects.get(int(entry.targets[int(slot)])) if int(slot) < entry.targets.size() else null
		if o != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD and not there.has(o):
			there.append(o)
			options.append(ex._card_option(engine, o.object_id))
	if there.is_empty():
		return
	var name := str(fx.params["name"])
	var ans := ex._ask(engine, entry, entry.controller_id, "one_of_%d" % entry.cursor, "Put a %s counter on which one?" % name, options)
	if ans.s == "paused":
		return
	var on: GameObject = engine.state.objects.get(int(ans.value)) if ans.s == "picked" else null
	if on == null:
		## (the biggest one of the rival's that hasn't got one yet)
		there.sort_custom(func(a: GameObject, b: GameObject) -> bool:
			return _pull(engine, entry, a, name) > _pull(engine, entry, b, name))
		on = there[0]
	ex.put_counters_on(engine, on, name, 1)


static func _pull(engine: RulesEngine, entry: StackEntry, o: GameObject, name: String) -> int:
	return engine.power_of(o) + (100 if (o.controller_id != entry.controller_id) == (name == "stun") else 0) - (50 if int(o.counters.get(name, 0)) > 0 else 0)


static func _owner_tucks(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var slot := int(fx.params["target"])
	if slot >= entry.targets.size() or int(entry.targets[slot]) == TargetingManager.NO_TARGET:
		return
	var tid := int(entry.targets[slot])
	var it: GameObject = engine.state.objects.get(tid)
	var spell := AbilityExecutor.StackEffects.on_stack(engine, tid)
	if spell != null:
		it = engine.state.objects.get(spell.object_id)
	if it == null:
		return
	var ans := ex._ask(engine, entry, it.owner_id, "own_tuck_%d" % entry.cursor, "Put %s on the top or the bottom of your library?" % ex._name_of(engine, it.object_id),
		[{"value": "TOP", "label": "Top"}, {"value": "BOTTOM", "label": "Bottom"}])
	if ans.s == "paused":
		return
	if spell != null:
		(engine.state.stack as MagicStack).remove_by_stack_id(spell.stack_id)
	if ans.s != "picked" or str(ans.value) == "TOP":
		engine.state.zones.move(it.object_id, EngineEnums.ZoneId.LIBRARY, it.owner_id)
	else:
		engine.put_library_bottom(it.object_id, it.owner_id)


## "If enchanted land would be destroyed, instead sacrifice ~ and that land gains indestructible until end of turn." True when an Aura did that.
static func guarded(engine: RulesEngine, obj: GameObject) -> bool:
	for pair in RulesEngine.RuleWords.standing(engine.state, "guards_host"):
		var aura: GameObject = pair[0]
		if aura.attached_to == obj.object_id and engine.can_be_sacrificed(aura):
			engine.state.zones.sacrifice(aura.object_id)
			var eff := ContinuousEffect.new()
			eff.object_ids = [obj.object_id]
			eff.source_id = aura.object_id
			eff.controller_id = aura.controller_id
			eff.timestamp = engine.state.next_timestamp
			engine.state.next_timestamp += 1
			eff.until_eot = true
			eff.add_keywords.append("Indestructible")
			engine.state.effects.append(eff)
			return true
	return false


## "Effects from spells named Muscle Burst count it as a card named Muscle Burst" while it's in a graveyard (Diligent Farmhand).
static func counts_as(obj: GameObject, source: GameObject, name: String) -> bool:
	if obj == null or source == null or obj.zone != EngineEnums.ZoneId.GRAVEYARD or not obj.definition is CardDefinition or not source.definition is CardDefinition \
			or (source.definition as CardDefinition).name.to_lower() != name.to_lower():
		return false
	return (obj.definition as CardDefinition).abilities.any(func(a: Variant) -> bool:
		return a is Ability and str((a as Ability).static_spec.get("yard_name", "")).to_lower() == name.to_lower())
