class_name MagicStack
extends RefCounted

var entries: Array = []


func size() -> int:
	return entries.size()


func is_empty() -> bool:
	return entries.is_empty()


func top() -> StackEntry:
	if entries.is_empty():
		return null
	return entries[entries.size() - 1]


func push(entry: StackEntry) -> void:
	entries.append(entry)


func pop() -> StackEntry:
	if entries.is_empty():
		return null
	return entries.pop_back()


func remove_by_stack_id(stack_id: int) -> StackEntry:
	for i in entries.size():
		var e: StackEntry = entries[i]
		if e != null and e.stack_id == stack_id:
			entries.remove_at(i)
			return e
	return null


## False means a player decision paused the top object. It stays on the stack.
func resolve_top(engine: RulesEngine) -> bool:
	var entry: StackEntry = top()
	if entry == null or engine == null:
		return true
	var done := true
	if engine.executor != null:
		done = engine.executor.resolve(engine, entry)
	if not done:
		return false
	## An effect may have put something new on top (a free cast), so remove this entry by id.
	remove_by_stack_id(entry.stack_id)
	if entry.kind != StackEntry.Kind.SPELL:
		return true
	var obj: GameObject = engine.state.objects.get(entry.object_id)
	if obj == null or obj.zone != EngineEnums.ZoneId.STACK:
		return true
	var def: CardDefinition = obj.definition as CardDefinition if obj.definition is CardDefinition else null
	## An Aura spell whose target is gone doesn't resolve (CR 608.3b); otherwise it enters attached (CR 303.4f).
	if bool(entry.ctx.get("aura_fizzle", false)):
		engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.GRAVEYARD, obj.owner_id)
		return true
	if def != null and def.is_permanent_type():
		## Mutate (CR 702.140b): merges with its target instead of entering.
		if engine.kw.mutate_onto(obj):
			return true
		var landed_perm: GameObject = engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.BATTLEFIELD)
		if landed_perm != null and entry.ctx.has("aura_target"):
			landed_perm.attached_to = int(entry.ctx["aura_target"])
		if landed_perm != null:
			engine.kw.after_permanent_landed(landed_perm)
	else:
		var dest: int = EngineEnums.ZoneId.EXILE if bool(entry.ctx.get("exile_self", false)) else engine.kw.resolved_destination(obj)
		## "Shuffle Black Sun's Zenith into its owner's library." (the spell's last instruction, CR 608.2n)
		if bool(entry.ctx.get("shuffle_self", false)):
			dest = EngineEnums.ZoneId.LIBRARY
		## "Return ~ to its owner's hand." as the spell's own instruction (Research the Deep)
		if bool(entry.ctx.get("hand_self", false)):
			dest = EngineEnums.ZoneId.HAND
		var landed: GameObject = engine.state.zones.move(obj.object_id, dest, obj.owner_id)
		if dest == EngineEnums.ZoneId.LIBRARY:
			engine.shuffle_library(obj.owner_id)
		## "Exile ~ with three time counters on it." (Inspiring Refrain): a card with suspend is suspended again (CR 702.62a).
		if landed != null and dest == EngineEnums.ZoneId.EXILE and int(entry.ctx.get("exile_time", 0)) > 0:
			landed.counters["time"] = int(entry.ctx["exile_time"])
			if landed.definition is CardDefinition and (landed.definition as CardDefinition).kw().has("suspend"):
				landed.cast_mode = "suspend"
		engine.kw.after_spell_resolved(obj, landed)
	return true


func push_spell(moved: GameObject, player_id: int, targets: Array, next_id: int, source_id: int = 0) -> StackEntry:
	var entry := StackEntry.new()
	entry.stack_id = next_id
	entry.kind = StackEntry.Kind.SPELL
	entry.object_id = moved.object_id if moved != null else 0
	entry.source_id = source_id if source_id != 0 else entry.object_id
	entry.controller_id = player_id
	if moved != null and moved.definition is CardDefinition:
		var def := moved.definition as CardDefinition
		var sp: Ability = def.spell_ability()
		if sp != null:
			entry.ability_id = sp.ability_id
			entry.effects = sp.effects.duplicate()
	entry.targets = targets.duplicate()
	push(entry)
	return entry
