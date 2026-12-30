extends RefCounted

## Spells and abilities with a number of targets that isn't printed as one word each: "destroy X target artifacts", "up to X target
## creatures", "distribute three +1/+1 counters among one, two, or three target creatures".
##
## In the IR one slot stands for the group:
##   times     how many targets: an amount ({"expr": "X"}, {"count": ...}). It becomes that many slots as the targets are chosen: X is
##             named before them (CR 601.2b, 601.2c)
##   optional  "up to": every one of them may be left out
##   at_least  the first N have to be chosen, the others may be left out
## A slot with `only_if` {"kicked": true / false} is there only for a spell that was (wasn't) kicked (CR 601.2c: "If ~ was kicked, destroy
## another target creature"); otherwise it stays empty and nobody is asked.
## The group is always the last of the ability's targets. Its effects carry each_target (its first slot) and are done for every target
## (AbilityExecutor._repeat_for_targets).
##
## A tie between the targets of a group (TargetingManager.fits_with):
##   relation  SAME_CONTROLLER, OTHER_CONTROLLER, SHARED_TYPE, SHARED_SUBTYPE, NO_SHARED_SUBTYPE, OTHER_NAME, OTHER_MV,
##             YARD_OF_TARGET (cards in the graveyard of the player targeted before them)
##   total     {stat: mv | power, max: amount}: "with total mana value 6 or less"
##
## Effect SPLIT_AMONG {n, from, name}: n counters called `name` (or, with damage: true, n damage) divided as you choose among the targets
## from slot `from` on, at least one each (CR 601.2d).
## Preload this file, it has no class name: const TargetGroups := preload("res://engine/targeting/target_groups.gd").

const MOST := 60


## The slots or effects of a spell's second part (the other half of a fused card, a card spliced onto it), told to look past the `by`
## target slots of what comes before it. `apart` keeps the names its effects remember things under from meeting the first part's.
static func behind(v: Variant, by: int, apart: String = "") -> Variant:
	if v is Array:
		return (v as Array).map(func(x: Variant) -> Variant: return behind(x, by, apart))
	if not (v is Dictionary):
		return v
	var out := {}
	for k in v:
		var was: Variant = v[k]
		if str(k) in ["target", "each_target", "of_slot", "but_target", "slot", "seat_slot", "again"] and (was is int or was is float):
			out[k] = int(was) + by
		elif apart != "" and str(k) in ["link", "if_link", "if_not_link", "did_link", "tally", "key", "once"] and was is String:
			out[k] = apart + str(was)
		elif was is String and RegEx.create_from_string("^(?:CONTROLLER_OF_|OWNER_OF_)?TARGET_\\d+$").search(was) != null:
			var cut := str(was).rfind("_") + 1
			out[k] = str(was).left(cut) + str(int(str(was).substr(cut)) + by)
		else:
			out[k] = behind(was, by, apart)
	return out


## The slots with every group opened up. `amount` turns the group's number into an int.
static func open(slots: Array, amount: Callable, kicked: int = 0, paid: Dictionary = {}) -> Array:
	var out: Array = []
	for raw in slots:
		var slot: Variant = raw
		if slot is Dictionary and (slot as Dictionary).has("only_if"):
			## (kicked, or cast with the gift promised or using teamwork: `paid` is the plan it's cast by)
			var only: Dictionary = (slot as Dictionary)["only_if"]
			var way := str(only.keys()[0])
			## ({"done": amount}: only when there's at least one as it's cast, "for each opponent who has three or more poison counters")
			if bool(only[way]) != ((kicked > 0) if way == "kicked" else bool(paid.get(way, false))) if way != "done" else int(amount.call(only["done"])) < 1:
				out.append({"id": int((slot as Dictionary).get("id", 0)), "kind": "NOTHING", "count": 1, "optional": true, "query": {}})
				continue
			slot = (slot as Dictionary).duplicate(true)
			slot.erase("only_if")
		## (something chosen as the ability resolves, not a target: PICK_OBJECT fills it then)
		if slot is Dictionary and (slot as Dictionary).has("chosen"):
			out.append({"id": int((slot as Dictionary).get("id", 0)), "kind": "NOTHING", "count": 1, "optional": true, "query": {}})
			continue
		if slot is Dictionary and (slot as Dictionary).get("total") is Dictionary and (slot as Dictionary)["total"].get("max") is Dictionary:
			slot = (slot as Dictionary).duplicate(true)
			slot["total"]["max"] = int(amount.call(slot["total"]["max"]))
		if not (slot is Dictionary) or not (slot as Dictionary).has("times"):
			out.append(slot)
			continue
		var n := clampi(int(amount.call((slot as Dictionary)["times"])), 0, MOST)
		var must := int((slot as Dictionary).get("at_least", 0 if bool((slot as Dictionary).get("optional", false)) else n))
		for k in n:
			var one: Dictionary = (slot as Dictionary).duplicate(true)
			one.erase("times")
			one.erase("at_least")
			if k >= must:
				one["optional"] = true
			else:
				one.erase("optional")
			out.append(one)
	return out


## "For each player, choose target permanent that player controls" (`if_any`): where there's nothing to aim at there's no target, elsewhere there
## must be one.
static func where_any(engine: RulesEngine, slot: Variant, source_id: int) -> Variant:
	if not (slot is Dictionary) or not (slot as Dictionary).has("if_any"):
		return slot
	var out: Dictionary = (slot as Dictionary).duplicate(true)
	out.erase("if_any")
	if engine.targeting != null and engine.targeting.legal_ids(engine, out, source_id).is_empty():
		out["optional"] = true
	return out


## Whether the slot is a group that needs a target for each of its number ("X target creatures", not "up to X").
static func needs_all(slot: Variant) -> bool:
	return slot is Dictionary and (slot as Dictionary).has("times") and not bool((slot as Dictionary).get("optional", false)) and not (slot as Dictionary).has("at_least")


## The largest X the board allows: "destroy X target artifacts" with two artifacts around can't have X = 3. -1 when nothing limits it.
static func x_cap(engine: RulesEngine, slots: Array, source_id: int) -> int:
	var cap := -1
	for slot in slots:
		if needs_all(slot) and (slot as Dictionary)["times"] is Dictionary and str(((slot as Dictionary)["times"] as Dictionary).get("expr", "")) == "X" and engine.targeting != null:
			var n := engine.targeting.legal_ids(engine, slot, source_id).size()
			cap = n if cap < 0 else mini(cap, n)
	return cap


## "with total mana value 6 or less", and what the targets of a group have to do with each other. `taken` are the targets chosen before.
static func fits(engine: RulesEngine, slot: Dictionary, others: Array, card: GameObject) -> bool:
	match str(slot.get("relation", "")):
		"SAME_CONTROLLER":
			if others.any(func(o: GameObject) -> bool: return o.controller_id != card.controller_id):
				return false
		"SHARED_SUBTYPE":
			if others.any(func(o: GameObject) -> bool: return not _share_creature_type(engine, o, card)):
				return false
		"NO_SHARED_SUBTYPE":
			if others.any(func(o: GameObject) -> bool: return _share_creature_type(engine, o, card)):
				return false
		"SAME_TOUGHNESS":
			if others.any(func(o: GameObject) -> bool: return engine.toughness_of(o) != engine.toughness_of(card)):
				return false
		"OTHER_NAME":
			if others.any(func(o: GameObject) -> bool: return _name(o) == _name(card)):
				return false
		"OTHER_MV":
			if others.any(func(o: GameObject) -> bool: return TargetingManager._mana_value(o) == TargetingManager._mana_value(card)):
				return false
	if slot.get("total") is Dictionary:
		var total: Dictionary = slot["total"]
		var by_power := str(total.get("stat", "mv")) == "power"
		var sum := engine.power_of(card) if by_power else TargetingManager._mana_value(card)
		for o in others:
			sum += engine.power_of(o) if by_power else TargetingManager._mana_value(o)
		if sum > int(total.get("max", 0)):
			return false
	return true


static func _name(o: GameObject) -> String:
	return (o.definition as CardDefinition).name if o.definition is CardDefinition else ""


static func _share_creature_type(engine: RulesEngine, a: GameObject, b: GameObject) -> bool:
	for pair in [[a, b], [b, a]]:
		var line := str(engine.layers.snapshot(engine.state, pair[0]).get("type_line", ""))
		for w in Query._subtype_words(line):
			if SubtypeDb.is_creature_type(w) and Query._matches(pair[1], null, {"subtype": w}):
				return true
	return false


## SPLIT_AMONG {n, name, among: query, with_self}: "Distribute X +1/+1 counters among any number of creatures you control" - nothing is targeted;
## which ones get counters, and how many, is chosen now.
static func _split_group(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var total := ex._value(engine, entry, source, fx.params.get("n", 0))
	var cname := str(fx.params.get("name", "+1/+1"))
	var options: Array = []
	var ids: Array = []
	var group := ex._each(engine, entry, source, fx.params["among"])
	if bool(fx.params.get("with_self", false)) and source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD and not group.has(source):
		group = [source] + group
	for o in group:
		ids.append((o as GameObject).object_id)
		options.append(ex._target_option(engine, (o as GameObject).object_id))
	if total <= 0 or ids.is_empty():
		return
	var auto := {}
	for i in total:
		auto[ids[i % ids.size()]] = int(auto.get(ids[i % ids.size()], 0)) + 1
	var share: Dictionary = {ids[0]: total}
	if ids.size() > 1:
		var ans: Dictionary = ex._ask_distribution(engine, entry, entry.controller_id, "split_%d" % entry.cursor,
			"Distribute %d %s counter%s." % [total, cname, "" if total == 1 else "s"], total, options, 0, auto)
		if ans.s == "paused":
			return
		share = ans.value if ans.s == "picked" else auto
	for key in share:
		var obj: GameObject = engine.state.objects.get(int(key))
		if obj != null and ids.has(int(key)) and int(share[key]) > 0:
			ex.put_counters_on(engine, obj, cname, int(share[key]))
	if engine.sba != null:
		engine.sba.check(engine)


## SPLIT_AMONG: every target gets one, then the rest is divided.
static func split(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if fx.params.has("among"):
		_split_group(ex, engine, entry, source, fx)
		return
	var from := int(fx.params.get("from", 0))
	var total := maxi(entry.targets.size(), entry.target_slots.size()) - from if bool(fx.params.get("as_chosen", false)) \
		else ex._value(engine, entry, source, fx.params.get("n", 0))
	var ids: Array = []
	for i in range(from, entry.targets.size()):
		var tid := int(entry.targets[i])
		if tid != TargetingManager.NO_TARGET and not ids.has(tid):
			ids.append(tid)
	if total <= 0 or ids.is_empty():
		return
	var damage := bool(fx.params.get("damage", false))
	var cname := str(fx.params.get("name", "+1/+1"))
	## ("distribute up to that many": some may be left out)
	var fewer := bool(fx.params.get("up_to", false))
	var each := 1 if ids.size() > 1 or fewer else total
	var share := {}
	var left := total
	for tid in ids:
		if left > 0:
			share[tid] = mini(each, left)
			left -= int(share[tid])
	if left > 0:
		var options: Array = []
		for tid in ids:
			var opt: Dictionary = ex._target_option(engine, tid)
			var o: GameObject = engine.state.objects.get(tid)
			if damage and o != null and engine.is_creature_now(o):
				opt["lethal"] = maxi(0, engine.toughness_of(o) - o.damage_marked - 1)
			opt["player"] = TargetingManager.decode_player(tid) >= 0
			options.append(opt)
		if fewer:
			options.append({"value": 0, "label": "Leave these out"})
		## (nobody to ask: damage where it kills first, counters one after another)
		var auto := {}
		var rest := left
		if damage:
			for opt2 in options:
				var need := int((opt2 as Dictionary).get("lethal", 0))
				if need > 0 and need <= rest:
					auto[int((opt2 as Dictionary).value)] = need
					rest -= need
		var k := 0
		while rest > 0:
			auto[ids[k % ids.size()]] = int(auto.get(ids[k % ids.size()], 0)) + 1
			rest -= 1
			k += 1
		var what := "damage" if damage else "%s counter%s" % [cname, "" if left == 1 else "s"]
		var ans: Dictionary = ex._ask_distribution(engine, entry, entry.controller_id, "split_%d" % entry.cursor,
			"Each target gets 1. Divide the other %d %s." % [left, what], left, options, 0, auto)
		if ans.s == "paused":
			return
		var more: Dictionary = ans.value if ans.s == "picked" else auto
		for key in more:
			if share.has(int(key)):
				share[int(key)] = int(share[int(key)]) + maxi(0, int(more[key]))
	for tid in share:
		var n := int(share[tid])
		var who := TargetingManager.decode_player(int(tid))
		if who >= 0:
			if damage:
				ex._damage_player(engine, entry, who, n)
			continue
		var obj: GameObject = engine.state.objects.get(int(tid))
		if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
			continue
		if damage:
			engine.damage_object(source if source != null else ex._ref(entry, null), obj, n)
		else:
			ex.put_counters_on(engine, obj, cname, n)
	if engine.sba != null:
		engine.sba.check(engine)
