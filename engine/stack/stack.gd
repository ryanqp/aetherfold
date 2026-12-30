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


## Puts `entry` beneath everything that went on the stack since it had `size_before` entries: triggers caused by paying for a spell or
## ability wait until it has been cast or activated and then go on top of it, so they resolve first (CR 603.3b, 601.2i, 602.2b).
func place_at(entry: StackEntry, size_before: int) -> void:
	var at := entries.find(entry)
	if entry == null or at < 0 or size_before < 0 or size_before >= at:
		return
	entries.remove_at(at)
	entries.insert(size_before, entry)


## The spell `object_id` on the stack, wherever it is by now.
func spell_entry(object_id: int) -> StackEntry:
	for i in range(entries.size() - 1, -1, -1):
		var e: StackEntry = entries[i]
		if e != null and e.kind == StackEntry.Kind.SPELL and e.object_id == object_id:
			return e
	return null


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
		_keep_on_top(engine, entry)
		return false
	## An effect may have put something new on top (a free cast), so remove this entry by id.
	remove_by_stack_id(entry.stack_id)
	if entry.kind != StackEntry.Kind.SPELL:
		if entry.ctx.has("final_mv") and not bool(entry.ctx.get("fizzled", false)):
			engine.triggers.final_chapter_done(engine, entry)
		return true
	var obj: GameObject = engine.state.objects.get(entry.object_id)
	if entry.object_id == 0 and bool(entry.ctx.get("copy", false)):
		_land_copy(engine, entry)
		return true
	if obj == null or obj.zone != EngineEnums.ZoneId.STACK:
		return true
	var def: CardDefinition = obj.definition as CardDefinition if obj.definition is CardDefinition else null
	## All of its targets were illegal: it doesn't resolve and goes to the graveyard (CR 608.2b; a flashed-back card to exile).
	if bool(entry.ctx.get("fizzled", false)):
		engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.EXILE if obj.cast_mode == "flashback" else EngineEnums.ZoneId.GRAVEYARD, obj.owner_id)
		return true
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
		var place := int(entry.ctx.get("place_self", 0)) if dest != EngineEnums.ZoneId.EXILE else 0
		if place > 0:
			dest = EngineEnums.ZoneId.LIBRARY
		## "Exile that card instead of putting it into your graveyard as it resolves. If you do, return it to your hand at the beginning of the next end step."
		var homeward: Dictionary = entry.ctx.get("homeward", {}) if dest == EngineEnums.ZoneId.GRAVEYARD and not bool(entry.ctx.get("bottom_self", false)) else {}
		if not homeward.is_empty():
			dest = EngineEnums.ZoneId.EXILE
		## "Exile that card with three time counters on it instead of putting it into your graveyard as it resolves." (Gandalf of the Secret Fire)
		var shelf := int(entry.ctx.get("shelf", 0)) if dest == EngineEnums.ZoneId.GRAVEYARD and not bool(entry.ctx.get("bottom_self", false)) else 0
		if shelf > 0:
			dest = EngineEnums.ZoneId.EXILE
		## "exile that card with a dream counter on it instead of putting it into your graveyard as it resolves" (KEEP_AS)
		var kept: Dictionary = entry.ctx.get("kept_as", {}) if dest == EngineEnums.ZoneId.GRAVEYARD and not bool(entry.ctx.get("bottom_self", false)) else {}
		if not kept.is_empty():
			dest = EngineEnums.ZoneId.EXILE
		var bottom := bool(entry.ctx.get("bottom_self", false)) and dest != EngineEnums.ZoneId.EXILE
		var landed: GameObject = engine.put_library_bottom(obj.object_id, obj.owner_id) if bottom else engine.state.zones.move(obj.object_id, dest, obj.owner_id)
		## ("exile that spell instead of putting it into its owner's graveyard as it resolves": exiled with the permanent that said so)
		if landed != null and landed.zone == EngineEnums.ZoneId.EXILE and entry.ctx.has("exiled_by"):
			landed.marks["exiled_with"] = int(entry.ctx["exiled_by"])
		if landed != null and landed.zone == EngineEnums.ZoneId.EXILE and not kept.is_empty():
			landed.marks["exiled_with"] = int(kept["source"])
			landed.marks["exiled_by"] = int(kept["by"])
			if str(kept["counter"]) != "":
				landed.counters[str(kept["counter"])] = 1
		if landed != null and landed.zone == EngineEnums.ZoneId.EXILE and not homeward.is_empty():
			engine.state.delayed.append({"step": "END", "whose": "ANY", "turn": engine.state.turn_number, "step_index": int(engine.state.step), "controller": int(homeward["pid"]),
				"object_id": landed.object_id, "action": "RETURN_HAND_FROM_EXILE", "source_id": int(homeward["source"])})
		if landed != null and landed.zone == EngineEnums.ZoneId.EXILE and shelf > 0:
			landed.counters["time"] = shelf
			landed.cast_mode = "suspend"
		## "Put ~ into its owner's library seventh from the top."
		if landed != null and place > 0:
			var deck: Array[int] = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, obj.owner_id).object_ids
			deck.erase(landed.object_id)
			deck.insert(mini(place - 1, deck.size()), landed.object_id)
		elif dest == EngineEnums.ZoneId.LIBRARY and not bottom:
			engine.shuffle_library(obj.owner_id)
		## "Exile ~ with three time counters on it." (Inspiring Refrain): a card with suspend is suspended again (CR 702.62a).
		if landed != null and dest == EngineEnums.ZoneId.EXILE:
			for under in entry.ctx.get("exile_under", {}):
				landed.counters[str(under)] = int(landed.counters.get(str(under), 0)) + int(entry.ctx["exile_under"][under])
		if landed != null and dest == EngineEnums.ZoneId.EXILE and int(entry.ctx.get("exile_time", 0)) > 0:
			landed.counters["time"] = int(entry.ctx["exile_time"])
			if landed.definition is CardDefinition and (landed.definition as CardDefinition).kw().has("suspend"):
				landed.cast_mode = "suspend"
		## Cipher (CR 702.99a): exiled encoded on the creature.
		if landed != null and landed.zone == EngineEnums.ZoneId.EXILE and entry.ctx.has("cipher_host"):
			var host: GameObject = engine.state.objects.get(int(entry.ctx["cipher_host"]))
			if host != null and host.zone == EngineEnums.ZoneId.BATTLEFIELD:
				host.encoded.append(landed.object_id)
		engine.kw.after_spell_resolved(obj, landed)
	return true


## What is asking a question is still resolving (CR 608.2): what triggered since it began waits beneath it until it's done, so the answer goes
## to the right place.
func _keep_on_top(engine: RulesEngine, entry: StackEntry) -> void:
	var dec := engine.state.pending_decision as PlayerDecision
	if dec != null and dec.stack_id == entry.stack_id and top() != entry and entries.has(entry):
		entries.erase(entry)
		entries.append(entry)


## A copy of a permanent spell becomes a token as it resolves (CR 608.3f, 707.10f). A copy of an instant or sorcery just ceases to exist.
func _land_copy(engine: RulesEngine, entry: StackEntry) -> void:
	var def := entry.ctx.get("copy_def") as CardDefinition
	if def == null or not def.is_permanent_type() or bool(entry.ctx.get("fizzled", false)) or bool(entry.ctx.get("aura_fizzle", false)):
		return
	var o: GameObject = engine.state.zones.create(entry.controller_id, EngineEnums.ZoneId.STACK, {definition = def, controller_id = entry.controller_id})
	if o == null:
		return
	o.spell_copy = true
	var choices: Dictionary = entry.ctx.get("copy_choices", {})
	o.kicked = int(choices.get("kicked", 0))
	o.x_paid = int(choices.get("x_paid", 0))
	for mk in choices.get("marks", {}):
		if not str(mk) in ["mutating", "spent_amounts", "spent_snow", "paid_types", "cost_exiled", "counted as cast", "lent"]:
			o.marks[mk] = choices["marks"][mk]
	var landed: GameObject = engine.state.zones.move(o.object_id, EngineEnums.ZoneId.BATTLEFIELD)
	if landed != null and entry.ctx.has("aura_target"):
		landed.attached_to = int(entry.ctx["aura_target"])
	if landed != null:
		engine.kw.after_permanent_landed(landed)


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
		## (face down it has no text: a face-down Aura doesn't look for something to enchant, CR 708.4)
		if sp != null and not moved.face_down:
			entry.ability_id = sp.ability_id
			entry.effects = sp.effects.duplicate()
	entry.targets = targets.duplicate()
	push(entry)
	return entry
