extends RefCounted

## "If a source you control would deal damage to an opponent, it deals double that damage instead." (CR 614.1a): static spec `damage_mod`,
## read by OracleIr._damage_mod_line.
##   from   {} any source | self | host (equipped / enchanted creature) | q: a query, spell: only spells, other: not the permanent
##          itself, parity: 1 odd / 0 even mana value | any: several of these
##   to     player: ANY | OPPONENT | YOU | ENCHANTED, object: a query for permanents, self, host
##   combat true: only combat damage, false: only noncombat damage
##   times  2, 3   /   plus  a number or an amount   /   minus  a number   /   half  UP|DOWN   /   set  a number: exactly that much
##   at_least  only when it would be that much or more
##   cond   "as long as ..." (LayerManager.condition_met)
## Preload this file, it has no class name: const DamageMods := preload("res://engine/replacement/damage_mods.gd").


static func changed(engine: RulesEngine, target: GameObject, pid: int, amount: int, source_id: int, combat: bool) -> int:
	if amount <= 0 or engine.state.zones == null:
		return amount
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return amount
	var steps: Array = []
	var dealer: GameObject = engine.state.objects.get(source_id)
	for oid in bf.sources():
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or o.face_down or o.phased_out or not (o.definition is CardDefinition):
			continue
		var mods := LayerManager.damage_mods_of(o.definition as CardDefinition)
		if mods.is_empty() or (engine.layers != null and engine.layers.loses_abilities(engine.state, o)):
			continue
		for m in mods:
			var mod: Dictionary = m
			if mod.has("combat") and bool(mod["combat"]) != combat:
				continue
			if not _to_ok(engine, o, mod["to"], target, pid) or not _from_ok(engine, o, mod["from"], dealer):
				continue
			if mod.has("cond") and not engine.layers.condition_met(engine.state, o, mod["cond"]):
				continue
			steps.append([mod, maxi(0, engine.amount_now(o, mod["plus"])) if mod.has("plus") else 0])
	return _least(amount, steps)


## Whoever is dealt the damage puts them in order (CR 616.1): the order that leaves the least. Each changes it once, and only while it still
## applies ("4 or more damage"). Several at once are rare: past five of them the order is a guess (cuts last, multiplying before adding).
static func _least(amount: int, steps: Array) -> int:
	if steps.is_empty() or amount <= 0:
		return maxi(0, amount)
	if steps.all(func(s: Array) -> bool: return not _cuts(s[0])):
		var times := 1
		var plus := 0
		for s in steps:
			times *= int((s[0] as Dictionary).get("times", 1))
			plus += int(s[1])
		return amount * times + plus
	if steps.size() > 5:
		var sorted := steps.duplicate()
		sorted.sort_custom(func(a: Array, b: Array) -> bool: return _rank(a[0]) < _rank(b[0]))
		var left := amount
		for s2 in sorted:
			left = _one(left, s2)
		return left
	var best := -1
	for i in steps.size():
		var rest := steps.duplicate()
		rest.remove_at(i)
		var now := _one(amount, steps[i])
		var got := _least(now, rest)
		if best < 0 or got < best:
			best = got
	return best


static func _cuts(mod: Dictionary) -> bool:
	return mod.has("minus") or mod.has("half") or mod.has("set") or mod.has("at_least")


static func _rank(mod: Dictionary) -> int:
	return 0 if mod.has("times") else (1 if mod.has("plus") else 2)


static func _applies(amount: int, mod: Dictionary) -> bool:
	return amount > 0 and amount >= int(mod.get("at_least", 1))


static func _one(amount: int, step: Array) -> int:
	var mod: Dictionary = step[0]
	if not _applies(amount, mod):
		return amount
	if mod.has("set"):
		return int(mod["set"])
	if mod.has("half"):
		return (amount + 1) >> 1 if str(mod["half"]) == "UP" else amount >> 1
	return maxi(0, amount * int(mod.get("times", 1)) + int(step[1]) - int(mod.get("minus", 0)))


static func _to_ok(engine: RulesEngine, o: GameObject, to: Dictionary, target: GameObject, pid: int) -> bool:
	if to.has("any_of"):
		return (to["any_of"] as Array).any(func(t: Dictionary) -> bool: return _to_ok(engine, o, t, target, pid))
	if to.has("pid") or to.has("oid"):
		return pid == int(to["pid"]) and target == null if to.has("pid") else target != null and target.object_id == int(to["oid"])
	if target == null:
		match str(to.get("player", "")):
			"ANY":
				return true
			"OPPONENT":
				return pid != o.controller_id
			"YOU":
				return pid == o.controller_id
			"ENCHANTED":
				return o.attached_to != 0 and TargetingManager.decode_player(o.attached_to) == pid
		return false
	if bool(to.get("self", false)):
		return target.object_id == o.object_id
	if bool(to.get("host", false)):
		return target.object_id == o.attached_to
	if bool(to.get("other", false)) and target.object_id == o.object_id:
		return false
	return to.has("object") and _q_ok(engine, target, o, to["object"])


## (a query whose controller was worked out when the shield was made: AbilityExecutor._shield_query)
static func _q_ok(engine: RulesEngine, obj: GameObject, o: GameObject, q_in: Dictionary) -> bool:
	if not q_in.has("not_controller_id"):
		return engine._combat_q(obj, o, q_in)
	var q := q_in.duplicate()
	q.erase("not_controller_id")
	return obj.controller_id != int(q_in["not_controller_id"]) and engine._combat_q(obj, o, q)


static func _from_ok(engine: RulesEngine, o: GameObject, from: Dictionary, dealer: GameObject) -> bool:
	if from.is_empty():
		return true
	if from.has("any"):
		return (from["any"] as Array).any(func(f: Dictionary) -> bool: return _from_ok(engine, o, f, dealer))
	if dealer == null:
		return false
	if from.has("oid"):
		return dealer.object_id == int(from["oid"])
	if from.has("not_oid") and dealer.object_id == int(from["not_oid"]):
		return false
	if bool(from.get("self", false)):
		return dealer.object_id == o.object_id
	if bool(from.get("host", false)):
		return dealer.object_id == o.attached_to
	if bool(from.get("other", false)) and dealer.object_id == o.object_id:
		return false
	if bool(from.get("spell", false)) and dealer.zone != EngineEnums.ZoneId.STACK:
		return false
	if from.has("parity") and not (dealer.definition is CardDefinition and (dealer.definition as CardDefinition).cmc % 2 == int(from["parity"])):
		return false
	return not from.has("q") or _q_ok(engine, dealer, o, from["q"])
