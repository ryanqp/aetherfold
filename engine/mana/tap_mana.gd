extends RefCounted

## What permanents do to mana that comes from tapping something (CR 106.12, 605.1b): static spec `tap_mana`, read by
## OracleIr._tap_mana_line.
##   who     YOU | OPPONENT | ANY: who taps it
##   query   what is tapped (nothing: any permanent)
##   cond    "if ~ is tapped" (LayerManager.condition_met)
##   times   "it produces twice as much of that mana instead"
##   instead "it produces {B} instead of any other type", one = "and amount", min = only when it makes that many
##   bonus   "add an additional {B}": the mana, SAME ("one mana of any type that land produced") or {CHOSEN}; made = only when it was tapped for this type
##   hurt    damage to whoever tapped it, by_land = dealt by the land; freeze = the land skips its next untap step
## Preload this file, it has no class name: const TapMana := preload("res://engine/mana/tap_mana.gd").


## Every rule there is now: [permanent, spec]. Usually none, and then nothing here costs anything.
static func all_rules(engine: RulesEngine) -> Array:
	var out: Array = []
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) if engine.state.zones != null else null
	if bf == null:
		return out
	## "Until end of turn, lands tapped for mana produce mana of the chosen color instead of any other color." (Hall of Gemstone; colorless stays)
	if int(engine.state.plain_hue.get("turn", -1)) == engine.state.turn_number:
		out.append([null, {"who": "ANY", "query": {"type": "land"}, "hue": str(engine.state.plain_hue["hue"])}])
	for p in engine.state.players:
		var pot: ManaPool = engine.mana.pool((p as PlayerState).player_id) if engine.mana != null else null
		if pot != null and pot.all_white:
			out.append([null, {"who": "SEAT", "seat": (p as PlayerState).player_id, "hue": "W"}])
	if engine.state.pale_lands:
		out.append([null, {"who": "ANY", "query": {"pale": true}, "pale": true}])
	for oid in bf.sources():
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or o.face_down or not (o.definition is CardDefinition):
			continue
		var specs := LayerManager.tap_mana_of(o.definition as CardDefinition)
		if specs.is_empty() or (engine.layers != null and engine.layers.loses_abilities(engine.state, o)):
			continue
		for spec in specs:
			out.append([o, spec])
	return out


static func rules_for(engine: RulesEngine, obj: GameObject, tapper: int) -> Array:
	return _that_apply(engine, all_rules(engine), obj, tapper)


static func _that_apply(engine: RulesEngine, rules: Array, obj: GameObject, tapper: int) -> Array:
	return rules.filter(func(r: Array) -> bool:
		var src: GameObject = r[0]
		var spec: Dictionary = r[1]
		if (str(spec.who) == "YOU" and src.controller_id != tapper) or (str(spec.who) == "OPPONENT" and src.controller_id == tapper):
			return false
		if str(spec.who) == "SEAT" and int(spec["seat"]) != tapper:
			return false
		if spec.has("query") and not Query._matches(obj, src if src != null else obj, spec["query"]):
			return false
		return not spec.has("cond") or engine.layers.condition_met(engine.state, src, spec["cond"]))


static func _amount(m: ManaCost) -> int:
	return m.w + m.u + m.b + m.r + m.g + m.colorless


## The types of mana in `m`, as symbols.
static func types_of(m: ManaCost) -> Array:
	return ["W", "U", "B", "R", "G", "C"].filter(func(t: String) -> bool: return (m.colorless if t == "C" else int(m.get(t.to_lower()))) > 0)


## [mana, how many times it is added] after "instead" and "twice as much" (the one who taps would choose this order, CR 616.1).
static func replaced(engine: RulesEngine, rules: Array, tapper: int, made: ManaCost, times: int) -> Array:
	for r in rules:
		var spec: Dictionary = r[1]
		if spec.has("hue"):
			var plain := ManaCost.new()
			plain.set(str(spec["hue"]).to_lower(), made.w + made.u + made.b + made.r + made.g)
			plain.colorless = made.colorless
			made = plain
		## "it produces colorless mana instead of white mana"
		if spec.has("pale"):
			made = made.duplicate_cost()
			made.colorless += made.w
			made.w = 0
		if not spec.has("instead") or _amount(made) * times < int(spec.get("min", 1)):
			continue
		var n := 1 if bool(spec.get("one", false)) else _amount(made) * times
		made = engine.resolve_mana(tapper, ManaCost.parse(str(spec["instead"])))
		times = n
	for r in rules:
		times *= int((r[1] as Dictionary).get("times", 1))
	return [made, times]


static func add_bonuses(engine: RulesEngine, rules: Array, tapper: int, obj: GameObject, types: Array) -> void:
	for r in rules:
		var src: GameObject = r[0]
		var spec: Dictionary = r[1]
		if not spec.has("bonus"):
			continue
		var text := _bonus_text(src, spec, types)
		if text == "":
			continue
		var times := _bonus_times(engine, spec, obj)
		if times <= 0:
			continue
		var more := engine.resolve_mana(tapper, ManaCost.parse(text.repeat(times)))
		## ("Spend this mana only to pay cumulative upkeep costs")
		if spec.has("spend_only"):
			var pot: ManaPool = engine.mana.pool(tapper)
			pot.spend_ok = engine.pool_spend_ok
			pot.add_restricted(more, spec["spend_only"], obj.object_id, engine.mana_maker(src)["kinds"])
		else:
			engine.mana.add(tapper, more, false, engine.mana_maker(src))
		if spec.has("hurt"):
			var e := StackEntry.new()
			e.source_id = obj.object_id if bool(spec.get("by_land", false)) else src.object_id
			e.controller_id = src.controller_id
			engine.state.next_damage_event()
			engine.executor._damage_player(engine, e, tapper, int(spec["hurt"]))
		if bool(spec.get("freeze", false)):
			obj.marks["frozen"] = true


## "for each other land you control with the same name as it" (Sasaya's Essence); once for any other.
static func _bonus_times(engine: RulesEngine, spec: Dictionary, obj: GameObject) -> int:
	if not bool(spec.get("namesakes", false)):
		return 1
	var n := 0
	for id in (engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) as Zone).object_ids:
		var o: GameObject = engine.state.objects.get(id)
		if o != null and o != obj and not o.phased_out and not o.face_down and o.controller_id == obj.controller_id and engine._is_land(o) and Query.called(o) == Query.called(obj):
			n += 1
	return n


static func _bonus_text(src: GameObject, spec: Dictionary, types: Array) -> String:
	if spec.has("made") and not types.has(str(spec["made"])):
		return ""
	if bool(spec.get("of_chosen", false)):
		return "{%s}" % src.chosen_color if src.chosen_color != "" and types.has(src.chosen_color) else ""
	if str(spec["bonus"]) == "SAME":
		return "{%s}" % "|".join(PackedStringArray(types)) if not types.is_empty() else ""
	return str(spec["bonus"])


## The mana `obj` could give (RulesEngine.mana_slots): one entry per mana, the types it can be. A second mana that has to be the same type as
## the first only counts towards generic costs when that type is still open (ANY), so nothing is promised that can't be paid.
const ANY := "*"


static func slots(engine: RulesEngine, rules: Array, tapper: int, obj: GameObject, ways: Array, identity: Array, from_snow: bool = false) -> Array:
	var base: Array = []
	if ways.size() > 1:
		var union: Array = []
		for raw in ways:
			for slot in engine._slots_of(raw, identity):
				for c in slot:
					if not union.has(c):
						union.append(c)
		base = [union]
	else:
		base = engine._slots_of(ways[0], identity)
	if obj == null:
		return base
	var cold := func(list: Array) -> Array: return list.map(func(sl: Array) -> Array: return sl + ["S"]) if from_snow else list
	var mine := _that_apply(engine, rules, obj, tapper)
	for r in mine:
		var spec: Dictionary = r[1]
		if spec.has("hue"):
			base = base.map(func(sl: Array) -> Array:
				var kept := sl.filter(func(c: Variant) -> bool: return not str(c) in ["W", "U", "B", "R", "G"])
				return kept + [str(spec["hue"])] if kept.size() < sl.size() else sl)
		if spec.has("pale"):
			base = base.map(func(sl: Array) -> Array: return sl.map(func(c: Variant) -> Variant: return "C" if str(c) == "W" else c))
		if spec.has("instead") and base.size() >= int(spec.get("min", 1)):
			var one := engine._slots_of(ManaCost.parse(str(spec["instead"])), identity)
			var n := 1 if bool(spec.get("one", false)) else base.size()
			base = []
			for _i in n:
				base.append_array(one)
	var out := base.duplicate()
	for r in mine:
		var more: Array = []
		for _i in int((r[1] as Dictionary).get("times", 1)) - 1:
			for slot in out:
				more.append(slot if (slot as Array).size() == 1 else [ANY])
		out.append_array(more)
	## (all of that comes from the permanent itself; what other cards add comes from them)
	out = cold.call(out)
	for r in mine:
		var spec: Dictionary = r[1]
		if not spec.has("bonus") or (spec.has("spend_only") and not engine._spend_spec_ok(spec["spend_only"], null)):
			continue
		var types: Array = []
		for slot in base:
			for c in slot:
				if not types.has(c) and str(c) != ANY:
					types.append(c)
		var text := _bonus_text(r[0], spec, types)
		for _i in (_bonus_times(engine, spec, obj) if text != "" else 0):
			out.append_array([[ANY]] if types.size() > 1 and str(spec["bonus"]) == "SAME" else engine._slots_of(ManaCost.parse(text), identity))
	return out
