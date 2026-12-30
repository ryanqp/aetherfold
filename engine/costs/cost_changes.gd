@tool
extends RefCounted
## What a cost_change / cost_change_self static (CR 601.2f) and a "this turn" cost change (COST_NOW, GameState.turn_costs) do to the
## cost of one spell. Written by OracleIr._cost_change and CostWords, called by RulesEngine.cost_reduction / effective_cost and
## KeywordRules' cast plans.
##
## A spec: {less, amount, who ANY / YOU / OPPONENT / HOST (the enchanted player), not_own, filter (a spell query), zones, not_hand,
## condition, not_casters_turn, nth_words / first (none like it was cast earlier this turn), targets {self / host / query, zone},
## per_target, per {what, query}, of_caster (the amount is told from the caster's side), cap, mana ("{W}{B}", taken off `amount` times),
## only_colored, also [more specs]}.
## No class_name: preload it (CostChanges).

const SeatEffects = preload("res://engine/abilities/seat_effects.gd")


## How much less the spell costs (more: below 0), for a spec of the permanent or spell `src`; `by`: whose "you" it is. For a spec that
## takes colored mana off, how many times it does.
static func times(engine: RulesEngine, spec: Dictionary, player_id: int, spell: GameObject, src: GameObject, by: int) -> int:
	var state := engine.state
	var who := str(spec.get("who", "ANY"))
	if (who == "YOU" and player_id != by) or (who == "OPPONENT" and player_id == by):
		return 0
	if who == "HOST" and (src == null or TargetingManager.decode_player(src.attached_to) != player_id):
		return 0
	if bool(spec.get("not_own", false)) and spell.owner_id == player_id:
		return 0
	if not fits(engine, spec, spell, src):
		return 0
	if bool(spec.get("not_casters_turn", false)) and state.active_player_id == player_id:
		return 0
	if spec.has("condition") and not engine.layers.condition_met(state, src, spec["condition"]):
		return 0
	## "The first creature spell you cast each turn": no earlier one this turn.
	if spec.has("nth_words"):
		for types in state.players[player_id].spells_this_turn:
			if types is Array and (spec["nth_words"] as Array).all(func(w) -> bool: return (types as Array).has(str(w))):
				return 0
	if bool(spec.get("first", false)) and state.players[player_id].spells_cast.any(func(was: GameObject) -> bool: return fits(engine, spec, was, src)):
		return 0
	var less := bool(spec.get("less", true))
	var many := 1
	if spec.has("targets"):
		if not engine._cost_target_hit(spec["targets"], spell, src, less):
			return 0
	if bool(spec.get("per_target", false)):
		many = 0
		if engine._cast_source == spell.object_id:
			many = engine._cast_targets.filter(func(t) -> bool: return int(t) != TargetingManager.NO_TARGET).size()
	if spec.has("per"):
		many = _per(engine, spec["per"], player_id, spell, src)
	var n := 0
	if many > 0:
		if bool(spec.get("of_caster", false)) and spec.get("amount") is Dictionary:
			var e := StackEntry.new()
			e.source_id = src.object_id if src != null else 0
			e.controller_id = by
			n = SeatEffects.amount(engine.executor, engine, e, src, spec["amount"], player_id)
		else:
			n = engine.amount_now(src, spec.get("amount", 0))
	n = maxi(0, n) * many
	if spec.has("cap"):
		n = mini(n, int(spec["cap"]))
	return n if less else -n


## Is it the kind of spell the change is about, cast from the right place?
static func fits(engine: RulesEngine, spec: Dictionary, spell: GameObject, src: GameObject) -> bool:
	if spell == null:
		return false
	var f: Dictionary = spec.get("filter", {})
	if not f.is_empty() and not Query._matches(spell, src if src != null else spell, f):
		return false
	var from := spell.cast_from if spell.zone == EngineEnums.ZoneId.STACK or bool(spell.marks.get("counted as cast", false)) else int(spell.zone)
	if spec.has("zones") and not (spec["zones"] as Array).any(func(z: Variant) -> bool: return Query._zone_id(str(z)) == from):
		return false
	return not (bool(spec.get("not_hand", false)) and from == EngineEnums.ZoneId.HAND)


## "for each creature it targets", "for each other spell that player has cast this turn", "for each card with the same name as that spell
## in your graveyard", "for each card type they share with cards exiled with ~", "for each time it's been cast from the command zone"
static func _per(engine: RulesEngine, per: Dictionary, player_id: int, spell: GameObject, src: GameObject) -> int:
	var state := engine.state
	var n := 0
	match str(per["what"]):
		"TARGETS":
			if engine._cast_source == spell.object_id and not engine._cast_targets.is_empty():
				for t in engine._cast_targets:
					var o: GameObject = state.objects.get(int(t))
					if o != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD and Query._matches(o, src, per["query"]):
						n += 1
				return n
			## (its targets aren't chosen yet: as many as it could have)
			var could := 0
			for id in state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
				if Query._matches(state.objects.get(id), src, per["query"]):
					could += 1
			var most := 0
			if spell.definition is CardDefinition:
				for a in (spell.definition as CardDefinition).abilities:
					if (a as Ability).kind == &"SPELL":
						for slot in (a as Ability).targets:
							if slot is Dictionary and str((slot as Dictionary).get("kind", "")) in ["PERMANENT", "ANY_TARGET"]:
								most += maxi(1, int((slot as Dictionary).get("count", 1)))
			return mini(could, most)
		"CHOSEN_HUES":
			return AbilityExecutor.DipperEffects.MerlinEffects.hues_shared(spell, src)
		"OTHER_SPELLS":
			return state.players[player_id].spells_cast.size()
		"SAME_NAME":
			var mine: Zone = state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, player_id)
			for id2 in (mine.object_ids if mine != null else []):
				var card: GameObject = state.objects.get(id2)
				if card != null and card.object_id != spell.object_id and card.definition is CardDefinition and spell.definition is CardDefinition and not spell.face_down \
						and (card.definition as CardDefinition).name == (spell.definition as CardDefinition).name:
					n += 1
			return n
		"TYPES_EXILED":
			var kinds := {}
			for ex_o in state.objects.values():
				var gone := ex_o as GameObject
				if gone.zone == EngineEnums.ZoneId.EXILE and not gone.face_down and src != null and int(gone.marks.get("exiled_with", 0)) == src.object_id and gone.definition is CardDefinition:
					for t2 in shared_types(spell, gone):
						kinds[t2] = true
			return kinds.size()
		"COMMANDER_CASTS":
			var def := spell.definition as CardDefinition
			return int(state.players[player_id].commander_cast_count.get(def.oracle_id if def.oracle_id != "" else def.name, 0)) if spell.is_commander else 0
	return 0


static func shared_types(a: GameObject, b: GameObject) -> Array:
	var out: Array = []
	if a.face_down or b.face_down or not (a.definition is CardDefinition) or not (b.definition is CardDefinition):
		return out
	for t in ["Artifact", "Battle", "Creature", "Enchantment", "Instant", "Kindred", "Land", "Planeswalker", "Sorcery"]:
		if (a.definition as CardDefinition).type_line.contains(t) and (b.definition as CardDefinition).type_line.contains(t):
			out.append(t)
	return out


## Every change of this spell's cost that is in force: call(spec, times).
static func _each(engine: RulesEngine, player_id: int, spell: GameObject, hit: Callable) -> void:
	var state := engine.state
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	for oid in (bf.sources() if bf != null else []):
		var src: GameObject = state.objects.get(oid)
		if src == null or src.face_down or not (src.definition is CardDefinition) or not (src.definition as CardDefinition).oracle_text.contains(" to cast"):
			continue
		for a in engine.layers.abilities_for(state, src):
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and ab.speaks(src, "cost_change"):
				_told(engine, ab.static_spec["cost_change"], player_id, spell, src, src.controller_id, hit)
	if spell.definition is CardDefinition:
		for a2 in (spell.definition as CardDefinition).abilities:
			var ab2 := a2 as Ability
			if ab2 != null and ab2.kind == &"STATIC" and ab2.speaks(spell, "cost_change_self"):
				_told(engine, ab2.static_spec["cost_change_self"], player_id, spell, spell, spell.controller_id, hit)
	for now in state.turn_costs:
		if (now["pids"] as Array).is_empty() or (now["pids"] as Array).has(player_id):
			_told(engine, now["spec"], player_id, spell, state.objects.get(int(now["source"])), int(now["by"]), hit)


static func _told(engine: RulesEngine, spec: Dictionary, player_id: int, spell: GameObject, src: GameObject, by: int, hit: Callable) -> void:
	var n := times(engine, spec, player_id, spell, src, by)
	if n != 0:
		hit.call(spec, n)
	for more in spec.get("also", []):
		_told(engine, more, player_id, spell, src, by, hit)


## The generic mana all of them take off (a tax: below 0).
static func generic(engine: RulesEngine, player_id: int, spell: GameObject) -> int:
	var total := [0]
	_each(engine, player_id, spell, func(spec: Dictionary, n: int) -> void: total[0] += n if not spec.has("mana") else 0)
	return int(total[0])


## The colored mana they take off `cost` (CR 118.7): "{W}{B} less" takes generic mana where the cost has none of that color, unless it
## "reduces only the amount of colored mana you pay". And the Defilers: one {R} of a red permanent spell may be paid with 2 life.
static func colored(engine: RulesEngine, player_id: int, spell: GameObject, cost: ManaCost) -> ManaCost:
	var only: Array = []
	var whole: Array = []
	_each(engine, player_id, spell, func(spec: Dictionary, n: int) -> void:
		if spec.has("mana"):
			for _i in maxi(0, n):
				(only if bool(spec.get("only_colored", false)) else whole).append(str(spec["mana"])))
	for off in only:
		cost = cost.minus(ManaCost.parse(str(off)), true)
	for off2 in whole:
		cost = cost.minus(ManaCost.parse(str(off2)))
	return _defiled(engine, player_id, spell, cost)


static func _defiled(engine: RulesEngine, player_id: int, spell: GameObject, cost: ManaCost) -> ManaCost:
	if spell.face_down or not (spell.definition is CardDefinition):
		return cost
	var line := (spell.definition as CardDefinition).type_line
	if line.contains("Instant") or line.contains("Sorcery"):
		return cost
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	for oid in (bf.sources() if bf != null else []):
		var src: GameObject = engine.state.objects.get(oid)
		if src == null or src.controller_id != player_id or src.face_down or not (src.definition is CardDefinition) or not (src.definition as CardDefinition).oracle_text.contains("if you paid life this way"):
			continue
		for a in engine.layers.abilities_for(engine.state, src):
			var ab := a as Ability
			if ab == null or ab.kind != &"STATIC" or not ab.speaks(src, "life_for"):
				continue
			var color := str(ab.static_spec["life_for"])
			var key := color.to_lower()
			if spell.colors_now().has(color) and int(cost.get(key)) > 0:
				cost = cost.duplicate_cost()
				cost.set(key, int(cost.get(key)) - 1)
				cost.hybrid.append([color, "P"])
	return cost


## COST_NOW: "The next instant or sorcery spell you cast this turn costs {X} less to cast", "Until your next turn, ...": the amount is
## worked out now (CR 608.2h).
static func start(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var spec: Dictionary = (p["spec"] as Dictionary).duplicate(true)
	if spec.get("amount") is Dictionary:
		spec["amount"] = ex._value(engine, entry, source, spec["amount"])
	var f: Dictionary = spec.get("filter", {})
	if str(f.get("name", "")) == "$chosen":
		f["name"] = str(entry.ctx.get("named", source.chosen_name if source != null else ""))
	var pids: Array = []
	if p.has("who"):
		pids = ex._players_for(engine, entry, str(p["who"])).duplicate()
		if pids.is_empty():
			return
	engine.state.turn_costs.append({"spec": spec, "by": entry.controller_id, "pids": pids, "source": entry.source_id, "once": bool(p.get("once", false)),
		"until": str(p.get("until", "TURN"))})


## A spell was cast: "the next creature spell you cast this turn" was this one.
static func on_cast(engine: RulesEngine, player_id: int, spell: GameObject) -> void:
	for i in range(engine.state.turn_costs.size() - 1, -1, -1):
		var now: Dictionary = engine.state.turn_costs[i]
		if not bool(now["once"]) or (not (now["pids"] as Array).is_empty() and not (now["pids"] as Array).has(player_id)):
			continue
		if (now["pids"] as Array).is_empty() and str((now["spec"] as Dictionary).get("who", "ANY")) == "YOU" and player_id != int(now["by"]):
			continue
		if fits(engine, now["spec"], spell, engine.state.objects.get(int(now["source"]))):
			engine.state.turn_costs.remove_at(i)


static func on_new_turn(state: GameState) -> void:
	state.turn_costs = state.turn_costs.filter(func(now: Dictionary) -> bool: return str(now["until"]) == "YOUR_NEXT_TURN" and state.active_player_id != int(now["by"]))
