extends RefCounted
## Spells and abilities on the stack that something copies, takes over or aims elsewhere (CR 707.10, 115.7, 701.6). StackWords
## (engine/cards/stack_words.gd) reads the texts. Effects:
##   COPY_ENTRY {of, n, by, may, same_targets, except, aim_at, each, pick}  copies it; `by`: who does (AbilityExecutor._players_for, or
##               ITS_CONTROLLER / OTHERS), `aim_at`: every copy is aimed at that (SELF, CREATED), `each`: one copy for each other thing that
##               fits and that it could target (`pick`: for one of them, chosen)
##   RETARGET {of, change, to, must}  new targets for it; `change`: they have to be other ones, `to`: SELF / HOST, `must`: PLAYER or a query
##   TAKE_SPELL {target}  its controller is you now
## `of`: {"target": slot}, "TRIGGER" (what set this off) or "SELF" (the spell this is).
## No class_name: preload it (StackEffects).

const PreconEffects = preload("res://engine/abilities/precon_effects.gd")
const KeywordActions = preload("res://engine/abilities/keyword_actions.gd")
const CardEffects = preload("res://engine/abilities/card_effects.gd")


static func entry_of(engine: RulesEngine, entry: StackEntry, of: Variant) -> StackEntry:
	if of is Dictionary and (of as Dictionary).has("stack_id"):
		return on_stack(engine, int(of["stack_id"]))
	if of is Dictionary:
		var i := int((of as Dictionary).get("target", 0))
		return on_stack(engine, int(entry.targets[i])) if i >= 0 and i < entry.targets.size() else null
	if str(of) == "SELF":
		return entry
	return KeywordActions._cast_entry(engine, int(entry.ctx.get("spell_stack_id", 0)))


## (`stack_id` may be a target as a slot holds it: a "target spell" slot holds the plain id, a "spell or permanent" one has STACK_ID_BASE added)
static func on_stack(engine: RulesEngine, stack_id: int) -> StackEntry:
	if stack_id >= TargetingManager.STACK_ID_BASE:
		stack_id -= TargetingManager.STACK_ID_BASE
	for e in (engine.state.stack as MagicStack).entries:
		if (e as StackEntry).stack_id == stack_id:
			return e as StackEntry
	return null


## The object an entry comes from: the spell itself (for a copy a stand-in with what it's a copy of), or the ability's source as it is or
## last was.
static func object_of(engine: RulesEngine, e: StackEntry) -> GameObject:
	var id := e.object_id if e.kind == StackEntry.Kind.SPELL else e.source_id
	var o: GameObject = engine.state.objects.get(id)
	if o != null:
		return o
	var def := (e.ctx.get("copy_def") if e.kind == StackEntry.Kind.SPELL else engine.state.left_defs.get(e.source_id)) as CardDefinition
	if def == null:
		return null
	var ghost := GameObject.new()
	ghost.object_id = -e.stack_id
	ghost.definition = def
	ghost.zone = EngineEnums.ZoneId.STACK
	ghost.controller_id = e.controller_id
	ghost.owner_id = e.controller_id
	ghost.spell_copy = e.kind == StackEntry.Kind.SPELL
	ghost.x_paid = int((e.ctx.get("copy_choices", {}) as Dictionary).get("x_paid", 0))
	ghost.game = weakref(engine.state)
	return ghost


## Whether an entry on the stack fits what a target slot (or a trigger) says about it. Keys: "stack_controller" YOU / OPPONENT, "aim",
## "from" (a query on the ability's source), "not_cast", and for spells any card query.
static func fits(engine: RulesEngine, e: StackEntry, src: GameObject, spec: Dictionary) -> bool:
	var q := spec.duplicate()
	for k in ["activated", "triggered", "opponents", "spells"]:
		q.erase(k)
	var whose := str(q.get("stack_controller", ""))
	q.erase("stack_controller")
	if whose != "" and src != null and (whose == "YOU") != (e.controller_id == src.controller_id):
		return false
	if q.has("aim"):
		if not aimed(engine, e, src, q["aim"]):
			return false
		q.erase("aim")
	## "... that isn't the target of an ability from another creature named ~"
	if q.has("unaimed_kin"):
		q.erase("unaimed_kin")
		for other in (engine.state.stack as MagicStack).entries:
			var from_kin := object_of(engine, other) if (other as StackEntry).kind != StackEntry.Kind.SPELL and (other as StackEntry).targets.has(e.stack_id) else null
			if from_kin != null and src != null and from_kin != src and from_kin.object_id != src.object_id and Query.called(from_kin) == Query.called(src):
				return false
	## "Counter target loyalty ability of a planeswalker"
	if q.has("loyalty"):
		q.erase("loyalty")
		var its: Ability = null
		var from_card := object_of(engine, e)
		for a in ((from_card.definition as CardDefinition).abilities if from_card != null and from_card.definition is CardDefinition else []):
			if (a as Ability).ability_id == e.ability_id:
				its = a
		if its == null or not its.restrictions.has("LOYALTY"):
			return false
	## "Counter target spell that's the second spell cast this turn"
	if q.has("nth_cast"):
		var nth := int(q["nth_cast"])
		q.erase("nth_cast")
		var casts := engine.state.log.since(engine.state.turn_seq).filter(func(ev: GameEvent) -> bool: return ev.type == EngineEnums.EventType.SPELL_CAST)
		if casts.size() < nth or int((casts[nth - 1] as GameEvent).payload.get("stack_id", 0)) != e.stack_id:
			return false
	if bool(q.get("not_cast", false)):
		if not bool(e.ctx.get("copy", false)):
			return false
	q.erase("not_cast")
	if q.has("from"):
		var from := object_of(engine, e)
		if from == null or not Query._matches(from, src, q["from"]):
			return false
		q.erase("from")
	if q.is_empty() or e.kind != StackEntry.Kind.SPELL:
		return true
	var spell := object_of(engine, e)
	return spell != null and Query._matches(spell, src, q)


## "with a single target" {"single"}, "with one or more targets" {"any"}, "that targets only ~" {"only": [...]}, "that targets you or a creature you control" {"has": [...]}.
## In the lists: SELF, HOST, YOU, OPPONENT, PLAYER or a query for a permanent.
static func aimed(engine: RulesEngine, e: StackEntry, src: GameObject, aim: Dictionary) -> bool:
	var at: Array = e.targets.filter(func(t: Variant) -> bool: return int(t) != TargetingManager.NO_TARGET)
	if at.is_empty():
		return false
	## ("if it's controlled by the chosen player")
	if bool(aim.get("by_chosen", false)) and (src == null or e.controller_id != src.chosen_player):
		return false
	if bool(aim.get("single", false)) and at.size() != 1:
		return false
	if aim.has("only"):
		var one := int(at[0])
		if at.any(func(t: Variant) -> bool: return int(t) != one):
			return false
		return (aim["only"] as Array).any(func(a: Variant) -> bool: return _is_one(engine, one, src, a))
	if aim.has("has"):
		return at.any(func(t: Variant) -> bool: return (aim["has"] as Array).any(func(a: Variant) -> bool: return _is_one(engine, int(t), src, a)))
	return true


static func _is_one(engine: RulesEngine, tid: int, src: GameObject, what: Variant) -> bool:
	var pid := TargetingManager.decode_player(tid)
	if what is String:
		match str(what):
			"SELF":
				return src != null and tid == src.object_id
			"HOST":
				return src != null and src.attached_to != 0 and tid == src.attached_to
			"YOU":
				return pid >= 0 and src != null and pid == src.controller_id
			"OPPONENT":
				return pid >= 0 and src != null and pid != src.controller_id
			"PLAYER":
				return pid >= 0
		return false
	var o: GameObject = engine.state.objects.get(tid) if pid < 0 else null
	return o != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD and Query._matches(o, src, what as Dictionary)


# --- Copies -------------------------------------------------------------------------------------------

## One copy of a spell or an ability on the stack (CR 707.10b: a copy of an ability has the same source). `except` changes what a copy of a
## permanent spell is; `aim_at`: every target of the copy is that one, -1 = as `same_targets` says.
static func copy_entry(engine: RulesEngine, e: StackEntry, controller: int, same_targets: bool, except: Dictionary = {}, aim_at: int = -1) -> StackEntry:
	var copy: StackEntry = null
	if e.kind == StackEntry.Kind.SPELL:
		copy = PreconEffects.copy_spell(engine, e, controller, same_targets or aim_at >= 0)
		if copy == null:
			return null
	else:
		## ("This ability can't be copied")
		var made: Ability = engine._ability_on(engine.state.objects.get(e.source_id), e.ability_id)
		if made != null and made.restrictions.any(func(b: Variant) -> bool: return b is Dictionary and (b as Dictionary).has("no_copy")):
			return null
		copy = StackEntry.new()
		copy.stack_id = engine.state.next_stack_id
		engine.state.next_stack_id += 1
		copy.kind = e.kind
		copy.object_id = e.object_id
		copy.source_id = e.source_id
		copy.controller_id = controller
		copy.ability_id = e.ability_id
		copy.effects = e.effects.duplicate()
		copy.targets = e.targets.duplicate()
		copy.target_slots = e.target_slots.duplicate()
		copy.ctx = e.ctx.duplicate(true)
		copy.ctx["copy"] = true
		for stale in ["targets_checked", "fizzled", "nth_resolve", "numbers", "picked_targets", "copy_old_targets", "copy_new_targets", "new_targets"]:
			copy.ctx.erase(stale)
		if not same_targets and aim_at < 0 and not copy.targets.is_empty():
			if engine.interactive_seats.has(controller):
				copy.ctx["new_targets"] = true
			else:
				copy.ctx["aimed"] = true
				_bot_aim(engine, copy, controller, {}, false)
		(engine.state.stack as MagicStack).push(copy)
	if copy == null:
		return null
	if aim_at >= 0:
		for i in copy.targets.size():
			if int(copy.targets[i]) != TargetingManager.NO_TARGET:
				copy.targets[i] = aim_at
	if not except.is_empty() and copy.ctx.get("copy_def") is CardDefinition:
		var def := (copy.ctx["copy_def"] as CardDefinition).copy_def()
		ZoneManager.apply_copy_exceptions(def, except)
		copy.ctx["copy_def"] = def
	return copy


static func copy_it(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var e := entry_of(engine, entry, p.get("of", "TRIGGER"))
	if e == null:
		return
	var by := str(p.get("by", "CONTROLLER"))
	var who: Array = []
	if bool(p.get("wait", false)):
		return
	if by == "ITS_CONTROLLER":
		who = [e.controller_id]
	elif by == "OTHERS":
		for pl in engine.state.players:
			if pl.player_id != e.controller_id and not pl.lost:
				who.append(pl.player_id)
	else:
		who = ex._players_for(engine, entry, by)
	if bool(p.get("may", false)):
		var ready: Array = []
		for pid in who:
			var ans := ex._ask_yes_no(engine, entry, int(pid), "copy_%d_by_%d" % [entry.cursor, int(pid)], "Copy %s?" % ex._name_of(engine, e.source_id))
			if ans.s == "paused":
				return
			## (the bot copies when that's worth it, and not forever: Chain of Smog)
			if (ans.s == "picked" and bool(ans.value)) or (ans.s == "auto" and int(e.ctx.get("chain", 0)) < 3 and _worth_copying(engine, e, int(pid))):
				ready.append(int(pid))
		who = ready
		## "That creature's controller may sacrifice a land of their choice. If the player does, they may copy ~"
		if p.has("price"):
			var paid: Array = []
			for payer in who:
				var pay := AbilityEffect.new()
				pay.kind = &"PAY_OPTIONAL"
				pay.params = {"costs": p["price"], "prompt": "Pay to copy %s?" % ex._name_of(engine, e.source_id), "stake": 3.0}
				var got := CardEffects._pay_one_of(ex, engine, entry, int(payer), pay, "copy_price_%d" % int(payer))
				if got == "paused":
					return
				if got == "paid":
					paid.append(int(payer))
			who = paid
	var except: Dictionary = p.get("except", {})
	var same := bool(p.get("same_targets", false))
	if p.has("each"):
		_copy_for_each(ex, engine, entry, source, e, p)
		return
	var at := -1
	if p.has("aim_at"):
		at = source.object_id if str(p["aim_at"]) == "SELF" and source != null else -1
		if str(p["aim_at"]) == "CREATED" and not (entry.ctx.get("created_ids", []) as Array).is_empty():
			at = int(entry.ctx["created_ids"][-1])
		if at < 0 or not could_target(engine, e, at):
			return
	var n := ex._value(engine, entry, source, p.get("n", 1))
	for pid2 in who:
		for _i in n:
			var made := copy_entry(engine, e, int(pid2), same, except, at)
			if made != null and str(p.get("of", "")) == "SELF":
				made.ctx["chain"] = int(e.ctx.get("chain", 0)) + 1


static func _worth_copying(engine: RulesEngine, e: StackEntry, pid: int) -> bool:
	var hostile := TargetingManager.effects_hostile(e.effects)
	for slot in e.target_slots:
		var best := engine.targeting.auto_pick(engine, slot, e.source_id, pid, TargetingManager.slot_hostile(slot, hostile), [])
		if best < 0 or TargetingManager.auto_score(engine, best, pid, TargetingManager.slot_hostile(slot, hostile)) < 0:
			return false
	return true


## "Copy that spell for each other creature you control that the spell could target. Each copy targets a different one of those creatures."
static func _copy_for_each(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, e: StackEntry, p: Dictionary) -> void:
	var now: Array = e.targets.filter(func(t: Variant) -> bool: return int(t) != TargetingManager.NO_TARGET)
	var ids: Array = []
	## ("each other creature they control": the spell's caster)
	p = p.duplicate(true)
	for q in p["each"]:
		if q is Dictionary and str((q as Dictionary).get("controller", "")) == "ITS_CONTROLLER":
			(q as Dictionary).erase("controller")
			(q as Dictionary)["controller_id"] = e.controller_id
	for o in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		if not now.has(int(o)) and (p["each"] as Array).any(func(a: Variant) -> bool: return _is_one(engine, int(o), source, a)) and could_target(engine, e, int(o)):
			ids.append(int(o))
	for pl in engine.state.players:
		var tid := TargetingManager.encode_player(pl.player_id)
		if not now.has(tid) and (p["each"] as Array).any(func(a: Variant) -> bool: return _is_one(engine, tid, source, a)) and could_target(engine, e, tid):
			ids.append(tid)
	var by := e.controller_id if str(p.get("by", "")) == "ITS_CONTROLLER" else entry.controller_id
	if bool(p.get("pick", false)) and ids.size() > 1:
		var ans := ex._ask(engine, entry, by, "copy_for_%d" % entry.cursor, "Copy %s for which one?" % ex._name_of(engine, e.source_id),
			ids.map(func(i: int) -> Dictionary: return ex._target_option(engine, i)))
		if ans.s == "paused":
			return
		var hostile := TargetingManager.effects_hostile(e.effects)
		ids.sort_custom(func(a: int, b: int) -> bool: return TargetingManager.auto_score(engine, a, by, hostile) > TargetingManager.auto_score(engine, b, by, hostile))
		ids = [int(ans.value)] if ans.s == "picked" else [ids[0]]
	for i in ids:
		copy_entry(engine, e, by, true, p.get("except", {}), int(i))


## Whether the spell or ability could have been aimed at that instead of what it's aimed at.
static func could_target(engine: RulesEngine, e: StackEntry, tid: int) -> bool:
	var sid := e.object_id if e.kind == StackEntry.Kind.SPELL and e.object_id != 0 else e.source_id
	var any := false
	for i in mini(e.targets.size(), e.target_slots.size()):
		if int(e.targets[i]) == TargetingManager.NO_TARGET:
			continue
		any = true
		if not engine.targeting.legal_ids(engine, e.target_slots[i], sid).has(tid):
			return false
	return any


# --- New targets ----------------------------------------------------------------------------------------

## What slot `i` of `e` could be aimed at. `change`: anything but what it's aimed at now.
static func _options(engine: RulesEngine, e: StackEntry, i: int, picked: Array, p: Dictionary, source: GameObject) -> Array:
	var sid := e.object_id if e.kind == StackEntry.Kind.SPELL and e.object_id != 0 else e.source_id
	var out: Array = []
	var only := -1
	if p.has("to"):
		if source == null:
			return []
		only = source.object_id if str(p["to"]) == "SELF" else source.attached_to
	for tid in engine.targeting.legal_ids(engine, e.target_slots[i], sid):
		var t := int(tid)
		## (a spell can't be aimed at itself, CR 115.5; two "target ..." of one kind can't share one, CR 601.2c)
		if t == e.stack_id or TargetingManager.taken(e.target_slots[i], picked, t) or not TargetingManager.fits_with(engine, e.target_slots[i], picked, t):
			continue
		if only >= 0 and t != only:
			continue
		if p.has("must") and not _is_one(engine, t, source, p["must"]):
			continue
		if t == int(e.targets[i]) and bool(p.get("change", false)):
			continue
		out.append(t)
	return out


static func _bot_aim(engine: RulesEngine, e: StackEntry, pid: int, p: Dictionary, change: bool, source: GameObject = null) -> void:
	var hostile := TargetingManager.effects_hostile(e.effects)
	var picked: Array = []
	for i in e.targets.size():
		var was := int(e.targets[i])
		var best := was
		if was != TargetingManager.NO_TARGET and i < e.target_slots.size() and e.target_slots[i] is Dictionary:
			var aim := TargetingManager.slot_hostile(e.target_slots[i], hostile)
			## (whose side it's on is seen from the one who chooses: "target creature you control" of a stolen spell too)
			var score := -100000 if change else TargetingManager.auto_score(engine, was, pid, aim)
			for t in _options(engine, e, i, picked, p, source):
				var s := TargetingManager.auto_score(engine, int(t), pid, aim)
				if s > score:
					score = s
					best = int(t)
		picked.append(best)
	e.targets = picked


static func retarget(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var e := entry_of(engine, entry, p.get("of", "TRIGGER"))
	if e == null or e.targets.is_empty() or e.targets.size() != e.target_slots.size() or engine.targeting == null:
		return
	if p.has("if_aim") and not aimed(engine, e, source, p["if_aim"]):
		return
	reaim(ex, engine, entry, e, source, p)


## The targets of `e` are chosen anew by that seat, asked in the name of `entry`. False while a question is open.
static func reaim(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, e: StackEntry, source: GameObject, p: Dictionary) -> bool:
	var pid := int(p.get("by_seat", entry.controller_id))
	var untold := bool(p.get("untold", false))
	var change := bool(p.get("change", false))
	var old: Array = e.targets.duplicate()
	if not engine.interactive_seats.has(pid):
		_bot_aim(engine, e, pid, p, change, source)
		_new_aim(engine, e, old, untold)
		return true
	var what := ex._name_of(engine, e.source_id)
	var picked: Array = []
	for i in old.size():
		if int(old[i]) == TargetingManager.NO_TARGET or not (e.target_slots[i] is Dictionary):
			picked.append(int(old[i]))
			continue
		var options := _options(engine, e, i, picked, p, source)
		if not change:
			options.erase(int(old[i]))
		if options.is_empty():
			picked.append(int(old[i]))
			continue
		var now := str(ex._target_option(engine, int(old[i])).get("label", "?"))
		var ans := ex._ask(engine, entry, pid, "%s_%d" % [str(p.get("link", "aim_%d" % entry.cursor)), i], "Choose a new target for %s. It's aimed at %s." % [what, now] if change
			else "Choose a new target for %s, or leave it aimed at %s." % [what, now], options.map(func(t: int) -> Dictionary: return ex._target_option(engine, t)), not change)
		if ans.s == "paused":
			return false
		picked.append(int(ans.value) if ans.s == "picked" else int(old[i]))
	e.targets = picked
	_new_aim(engine, e, old, untold)
	return true


## What became a target just now: ward and "becomes the target" (CR 115.7f, 702.21a).
## (`untold`: nobody chose these, or Psychic Battle did)
static func _new_aim(engine: RulesEngine, e: StackEntry, old: Array, untold: bool = false) -> void:
	var fresh: Array = []
	for i in e.targets.size():
		if int(e.targets[i]) != int(old[i]):
			fresh.append(int(e.targets[i]))
	if fresh.is_empty():
		return
	if not untold:
		RulesEngine.Events.tell(engine, "EV_AIMED", {"player": e.controller_id, "ctx": {"spell_stack_id": e.stack_id}})
	var seen := StackEntry.new()
	seen.stack_id = e.stack_id
	seen.kind = e.kind
	seen.object_id = e.object_id
	seen.source_id = e.source_id
	seen.controller_id = e.controller_id
	seen.targets = fresh
	engine.kw.check_ward(seen)


static func take(engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	var e := entry_of(engine, entry, {"target": int(p.get("target", 0))})
	if e == null:
		return
	e.controller_id = entry.controller_id
	var o: GameObject = engine.state.objects.get(e.object_id) if e.object_id != 0 else null
	if o != null:
		o.controller_id = entry.controller_id


## A spell leaves the stack for its owner's hand or for exile without being countered; a permanent the same way (TAKE_OFF {target, to}).
static func take_off(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	var tid := int(entry.ctx.get("spell_stack_id", 0))
	if not bool(p.get("trigger_spell", false)):
		var i := int(p.get("target", 0))
		tid = int(entry.targets[i]) if i >= 0 and i < entry.targets.size() else TargetingManager.NO_TARGET
	var to: int = EngineEnums.ZoneId.HAND if str(p.get("to", "")) == "HAND" else EngineEnums.ZoneId.EXILE
	## (LIBRARY_2: second from the top of its owner's library)
	var deep := int(str(p.get("to", "")).trim_prefix("LIBRARY_")) if str(p.get("to", "")).begins_with("LIBRARY_") else 0
	if deep > 0:
		to = EngineEnums.ZoneId.LIBRARY
	var o: GameObject = engine.state.objects.get(tid)
	if o != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD:
		_sink(engine, engine.state.zones.move(tid, to, o.owner_id), deep)
		return
	var e := on_stack(engine, tid if tid < TargetingManager.STACK_ID_BASE else tid - TargetingManager.STACK_ID_BASE)
	if e == null or e.kind != StackEntry.Kind.SPELL:
		return
	(engine.state.stack as MagicStack).remove_by_stack_id(e.stack_id)
	var spell: GameObject = engine.state.objects.get(e.object_id) if e.object_id != 0 else null
	if spell != null and spell.zone == EngineEnums.ZoneId.STACK:
		_sink(engine, engine.state.zones.move(spell.object_id, to, spell.owner_id), deep)


## A card just put on top of its owner's library goes `deep` cards down.
static func _sink(engine: RulesEngine, card: GameObject, deep: int) -> void:
	if deep <= 0 or card == null or card.zone != EngineEnums.ZoneId.LIBRARY:
		return
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, card.owner_id)
	lib.object_ids.erase(card.object_id)
	lib.object_ids.insert(mini(deep - 1, lib.object_ids.size()), card.object_id)


## Where a countered spell goes (CR 701.6a): the graveyard, or what the effect says instead.
static func countered_to(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, stack_id: int, to: String) -> void:
	var e := on_stack(engine, stack_id)
	if e == null or engine.entry_cant_be_countered(e):
		return
	var spot := to
	if to == "TOP_OR_BOTTOM":
		var ans := ex._ask(engine, entry, entry.controller_id, "countered_to", "Put %s on the top or the bottom of its owner's library?" % ex._name_of(engine, e.source_id),
			[{"value": "TOP", "label": "On top"}, {"value": "BOTTOM", "label": "On the bottom"}])
		if ans.s == "paused":
			return
		## (a rival's spell is better buried)
		spot = str(ans.value) if ans.s == "picked" else ("BOTTOM" if e.controller_id != entry.controller_id else "TOP")
	(engine.state.stack as MagicStack).remove_by_stack_id(stack_id)
	_note_countered(engine, entry, e)
	var spell: GameObject = engine.state.objects.get(e.object_id) if e.object_id != 0 else null
	if spell == null or spell.zone != EngineEnums.ZoneId.STACK:
		return
	var zone: int = {"EXILE": EngineEnums.ZoneId.EXILE, "HAND": EngineEnums.ZoneId.HAND, "TOP": EngineEnums.ZoneId.LIBRARY, "BOTTOM": EngineEnums.ZoneId.LIBRARY}.get(spot, EngineEnums.ZoneId.GRAVEYARD)
	var landed: GameObject = engine.state.zones.move(spell.object_id, zone, spell.owner_id)
	if landed != null and zone == EngineEnums.ZoneId.LIBRARY:
		var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, landed.owner_id)
		lib.object_ids.erase(landed.object_id)
		if spot == "TOP":
			lib.object_ids.push_front(landed.object_id)
		else:
			lib.object_ids.append(landed.object_id)


static func _note_countered(engine: RulesEngine, entry: StackEntry, e: StackEntry) -> void:
	engine.note_countered(e)
	entry.ctx["countered_source"] = e.source_id if e.kind != StackEntry.Kind.SPELL else 0
	entry.ctx["countered_seat"] = e.controller_id
	if e.kind == StackEntry.Kind.SPELL:
		RulesEngine.Events.tell(engine, "EV_COUNTERED", {"player": entry.controller_id, "at": e.controller_id, "ctx": {"object_id": e.object_id}})


## "If a permanent's ability is countered this way, destroy that permanent." (COUNTERED_SOURCE {do: DESTROY / LOCK})
static func countered_source(engine: RulesEngine, entry: StackEntry, p: Dictionary, ex: AbilityExecutor = null, source: GameObject = null) -> void:
	var o: GameObject = engine.state.objects.get(int(entry.ctx.get("countered_source", 0)))
	if o == null or o.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	if str(p.get("do", "")) == "DESTROY":
		engine.destroy_permanent(o)
	## ("If an ability of an artifact, creature, or planeswalker is countered this way, that permanent loses all abilities for as long as ~ remains ...")
	elif str(p.get("do", "")) == "BLANK":
		if ex != null and Query._matches(o, o, p.get("query", {})):
			entry.targets.append(o.object_id)
			var fx := AbilityEffect.new()
			fx.kind = &"PUMP"
			fx.params = {"target": entry.targets.size() - 1, "keywords": [], "lose_all": true, "duration": {"while": "SOURCE"}}
			ex._apply(engine, entry, source, fx)
			entry.targets.pop_back()
	else:
		o.marks["no_activate_turn"] = engine.state.turn_number


# --- "Whenever you activate an ability ..." -----------------------------------------------------------------

## trigger: {who, of: SELF / HOST / a query on the ability's source, loyalty, word (its restriction, or the keyword a special action has),
## aim, has_x, no_tap}. A mana ability never counts: the texts that are read all say so, or can't be one (CR 605).
static func activation_fits(engine: RulesEngine, src: GameObject, trig: Dictionary, from: GameObject, activator: int, e: StackEntry, ab: Ability, word: String) -> bool:
	var who := str(trig.get("who", "ANY"))
	if (who == "YOU") and src.controller_id != activator or who == "OPPONENT" and src.controller_id == activator:
		return false
	var of: Variant = trig.get("of")
	if of is String:
		if from.object_id != (src.object_id if str(of) == "SELF" else src.attached_to):
			return false
	elif of is Dictionary and not Query._matches(from, src, of):
		return false
	## ("an ability of a card in your graveyard")
	if of is Dictionary and str((of as Dictionary).get("zone", "")) == "GRAVEYARD" and from.zone != EngineEnums.ZoneId.GRAVEYARD \
			and not (ab != null and (ab.restrictions.has("FROM_GRAVEYARD") or ab.restrictions.has("GRAVEYARD"))):
		return false
	if trig.has("words"):
		var hit := false
		for w in trig["words"]:
			hit = hit or word == str(w) or (ab != null and ab.restrictions.has(str(w)))
		if not hit:
			return false
	if ab == null:
		return trig.has("words")
	if is_mana(ab) and not bool(trig.get("mana_too", false)):
		return false
	if bool(trig.get("loyalty", false)) and not ab.restrictions.has("LOYALTY"):
		return false
	if bool(trig.get("no_tap", false)) and ab.has_tap_cost():
		return false
	## ("by spending four or more mana to activate it")
	if trig.has("spent_min") and (e == null or int(e.ctx.get("act_spent", 0)) < int(trig["spent_min"])):
		return false
	if bool(trig.get("has_x", false)) and not engine.costs.mana_cost(ab).x > 0:
		return false
	return not trig.has("aim") or (e != null and aimed(engine, e, src, trig["aim"]))


static func is_mana(ab: Ability) -> bool:
	return IrLoader.is_mana_ability(ab)
