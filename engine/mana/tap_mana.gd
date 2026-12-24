extends RefCounted

## What permanents do to mana that comes from tapping something (CR 106.12, 605.1b): static spec `tap_mana`, read by
## OracleIr._tap_mana_line.
##   who     YOU | OPPONENT | ANY: who taps it
##   query   what is tapped (nothing: any permanent)
##   cond    "if ~ is tapped" (LayerManager.condition_met)
##   times   "it produces twice as much of that mana instead"
##   instead "it produces {B} instead of any other type", one = "and amount", min = only when it makes that many
##   bonus   "add an additional {B}": the mana, SAME ("one mana of any type that land produced") or {CHOSEN}
##   hurt    damage to whoever tapped it, by_land = dealt by the land; freeze = the land skips its next untap step
## Preload this file, it has no class name: const TapMana := preload("res://engine/mana/tap_mana.gd").


## Every rule there is now: [permanent, spec]. Usually none, and then nothing here costs anything.
static func all_rules(engine: RulesEngine) -> Array:
	var out: Array = []
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) if engine.state.zones != null else null
	if bf == null:
		return out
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
		if spec.has("query") and not Query._matches(obj, src, spec["query"]):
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
		engine.mana.add(tapper, engine.resolve_mana(tapper, ManaCost.parse(text)))
		if spec.has("hurt"):
			var e := StackEntry.new()
			e.source_id = obj.object_id if bool(spec.get("by_land", false)) else src.object_id
			e.controller_id = src.controller_id
			engine.state.next_damage_event()
			engine.executor._damage_player(engine, e, tapper, int(spec["hurt"]))
		if bool(spec.get("freeze", false)):
			obj.marks["frozen"] = true


static func _bonus_text(src: GameObject, spec: Dictionary, types: Array) -> String:
	if bool(spec.get("of_chosen", false)):
		return "{%s}" % src.chosen_color if src.chosen_color != "" and types.has(src.chosen_color) else ""
	if str(spec["bonus"]) == "SAME":
		return "{%s}" % "|".join(PackedStringArray(types)) if not types.is_empty() else ""
	return str(spec["bonus"])


## The mana `obj` could give (RulesEngine.mana_slots): one entry per mana, the types it can be. A second mana that has to be the same type as
## the first only counts towards generic costs when that type is still open (ANY), so nothing is promised that can't be paid.
const ANY := "*"


static func slots(engine: RulesEngine, rules: Array, tapper: int, obj: GameObject, ways: Array, identity: Array) -> Array:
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
	var mine := _that_apply(engine, rules, obj, tapper)
	for r in mine:
		var spec: Dictionary = r[1]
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
	for r in mine:
		var spec: Dictionary = r[1]
		if not spec.has("bonus"):
			continue
		var types: Array = []
		for slot in base:
			for c in slot:
				if not types.has(c) and str(c) != ANY:
					types.append(c)
		var text := _bonus_text(r[0], spec, types)
		if text != "":
			out.append_array([[ANY]] if types.size() > 1 and str(spec["bonus"]) == "SAME" else engine._slots_of(ManaCost.parse(text), identity))
	return out
