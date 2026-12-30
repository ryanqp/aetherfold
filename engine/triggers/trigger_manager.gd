class_name TriggerManager
extends RefCounted

const LentKeywords = preload("res://engine/keywords/lent_keywords.gd")
const StackEffects = preload("res://engine/abilities/stack_effects.gd")

## Triggered abilities (CR 603): "when / whenever / at the beginning of". The engine reads each new
## log event (RulesEngine.process_zone_events) and calls on_event; a matching trigger goes on the stack.
##
## An ability's `trigger` dictionary:
##   on      ENTERS_BATTLEFIELD, DIES, ATTACKS, DAMAGED, LIFE_GAINED, COMBAT_DAMAGE_TO_PLAYER,
##           BEGIN_STEP, SPELL_CAST, BLOCKS, BECOMES_BLOCKED
##   scope   SELF (default), OTHER, ANY (self or another), YOU (LIFE_GAINED / ATTACKS: it's about you)
##   filter  a Query spec the subject must match, read from the watcher's side ("you control" = the
##           watcher's controller)
##   step    UPKEEP, BEGIN_COMBAT or END (BEGIN_STEP);  whose  YOURS, OPPONENT or EACH


var _blocked_seen: Dictionary = {}
## "One or more ..." triggers already put on the stack for the batch of events being read: "<source>_<ability>_<batch>".
var _batch_seen: Dictionary = {}


func on_spell_cast(engine: RulesEngine, spell_obj: GameObject, caster_id: int) -> void:
	if spell_obj == null:
		return
	var def: CardDefinition = spell_obj.definition as CardDefinition if spell_obj.definition is CardDefinition else null
	var spell_types := PackedStringArray()
	if def != null:
		for t in ["instant", "sorcery", "creature", "artifact", "enchantment", "land"]:
			if def.type_line.to_lower().contains(t):
				spell_types.append(t)
		if not def.is_creature():
			spell_types.append("noncreature")
		## Creature types count too, for "Whenever you cast a noncreature or Dragon spell".
		if def.type_line.contains("—"):
			for sub in def.type_line.split("—")[1].strip_edges().split(" ", false):
				spell_types.append(str(sub).to_lower())
		## Colors and "legendary" / "historic" (artifact, legendary or Saga, CR 700.6), for "if you've cast another green spell this
		## turn" / "... a historic spell this turn"
		var cnames := {"W": "white", "U": "blue", "B": "black", "R": "red", "G": "green"}
		for cl in spell_obj.colors_now():
			if cnames.has(str(cl)):
				spell_types.append(str(cnames[str(cl)]))
		if def.type_line.contains("Legendary"):
			spell_types.append("legendary")
		if def.type_line.contains("Legendary") or def.type_line.contains("Artifact") or def.type_line.contains("Saga"):
			spell_types.append("historic")
	var ctx := {object_id = spell_obj.object_id, player_id = caster_id}
	if def != null and def.mana_cost.contains("{X}"):
		ctx["x"] = spell_obj.x_paid
	## The spell on the stack, for "copy that spell" (CR 707.10).
	## (copies made by replicate or conspire may already be above it)
	var cast_top: StackEntry = (engine.state.stack as MagicStack).spell_entry(spell_obj.object_id) if engine.state.stack is MagicStack else null
	_spell_entry = cast_top
	if cast_top != null:
		ctx["spell_stack_id"] = cast_top.stack_id
		engine.DiceEffects.faced(engine, cast_top)
		cast_top.ctx["copy_choices"] = {"kicked": spell_obj.kicked, "x_paid": spell_obj.x_paid, "marks": spell_obj.marks.duplicate()}
		engine.state.cast_entries[cast_top.stack_id] = cast_top
	## Spells cast this turn, by type ("your first noncreature spell each turn").
	if caster_id >= 0 and caster_id < engine.state.players.size():
		spell_types.append("from_" + str({EngineEnums.ZoneId.HAND: "hand", EngineEnums.ZoneId.EXILE: "exile", EngineEnums.ZoneId.GRAVEYARD: "graveyard"}.get(spell_obj.cast_from, "elsewhere")))
		engine.state.players[caster_id].spells_this_turn.append(Array(spell_types))
		engine.state.players[caster_id].spells_cast.append(spell_obj)
		engine.state.players[caster_id].cast_this_game += 1
		engine.state.casts_ever += 1
		spell_obj.marks["cast_no"] = engine.state.casts_ever
		var cast_name := Query.called(spell_obj).to_lower()
		engine.state.players[caster_id].cast_names[cast_name] = int(engine.state.players[caster_id].cast_names.get(cast_name, 0)) + 1
		if Query._matches(spell_obj, spell_obj, {"type": "creature"}):
			engine.state.creature_casts += 1
		engine.state.last_cast = spell_obj
		engine.state.last_cast_turn = engine.state.turn_number
		RulesEngine.CostChanges.on_cast(engine, caster_id, spell_obj)
		if spell_obj.cast_from == EngineEnums.ZoneId.GRAVEYARD:
			engine.note_fact(caster_id, "yard_cast")
		if spell_obj.marks.has("cast then"):
			engine.PlayEffects.and_then(engine, spell_obj.marks["cast then"], spell_obj, caster_id)
			spell_obj.marks.erase("cast then")
		spell_obj.marks["counted as cast"] = true
	## How many spells were cast before this one this turn, by anyone (storm, CR 702.40a: spells cast in response don't add to it)
	var cast_before := -1
	for caster in engine.state.players:
		cast_before += caster.spells_this_turn.size()
	ctx["cast_before"] = maxi(cast_before, 0)
	## ("gain control of those permanents", "put that many counters on ~": what it's aimed at)
	ctx["aimed_ids"] = cast_top.targets.map(func(tid: Variant) -> int: return int(tid)) if cast_top != null else []
	## "When you next cast an instant or sorcery spell this turn, copy that spell." (a delayed trigger, CR 603.7): the first
	## matching spell sets it off, once.
	for wi in range(engine.state.next_spell_copies.size() - 1, -1, -1):
		var wsc: Dictionary = engine.state.next_spell_copies[wi]
		if int(wsc.get("pid", -1)) != caster_id or int(wsc.get("turn", -1)) != engine.state.turn_number:
			continue
		var wmatch := false
		for wt in wsc.get("types", []):
			if spell_types.has(str(wt)):
				wmatch = true
		if wsc.has("mv_max") and (def == null or def.cmc > int(wsc["mv_max"])):
			wmatch = false
		if wsc.has("mv_limit"):
			var from_it: GameObject = engine.state.objects.get(int(wsc.get("source_id", 0)))
			if def == null or from_it == null or def.cmc > engine.amount_now(from_it, wsc["mv_limit"]):
				wmatch = false
		if not wmatch or not ctx.has("spell_stack_id"):
			continue
		engine.state.next_spell_copies.remove_at(wi)
		var cfx := AbilityEffect.new()
		cfx.kind = &"COPY_SPELL_N"
		cfx.params = {"n": int(wsc.get("times", 1)), "same_targets": bool(wsc.get("same_targets", false))}
		engine.put_synthetic(null, caster_id, [cfx], ctx, int(wsc.get("source_id", 0)))
	## "When you cast this spell" (cascade): the spell's own abilities, while it is on the stack.
	spell_obj.controller_id = caster_id
	for own in _triggered(engine, spell_obj, "SPELL_CAST"):
		if bool(own.trigger.get("scope_self", false)):
			_put_trigger(engine, spell_obj, own, ctx)
	## (and what it was given: "Spells you cast have cascade", "The next spell you cast this turn has storm")
	for lent in LentKeywords.on_cast(engine, spell_obj):
		_put_trigger(engine, spell_obj, lent, ctx)
	## Demonstrate (CR 702.144): "when you cast this spell, you may copy it ...".
	if def != null and engine.kw.kw_of(spell_obj).has("demonstrate"):
		var fx := AbilityEffect.new()
		fx.kind = &"DEMONSTRATE"
		fx.params = {}
		engine.put_synthetic(spell_obj, caster_id, [fx], {"spell_stack_id": cast_top.stack_id if cast_top != null else 0})
	_eng_ref = engine
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, "SPELL_CAST"):
			if _matches_spell_cast(ab, src, caster_id, spell_types, spell_obj):
				_put_trigger(engine, src, ab, ctx)
	_eng_ref = null


## A copy of a spell was put on the stack (CR 707.10): "Whenever you cast or copy an instant or sorcery spell" (magecraft)
## triggers. The copy has the original's characteristics, so the original card's types are matched.
func on_spell_copied(engine: RulesEngine, original: GameObject, controller_id: int, copy_stack_id: int) -> void:
	if original == null or not (original.definition is CardDefinition):
		return
	var def := original.definition as CardDefinition
	var spell_types := PackedStringArray()
	for t in ["instant", "sorcery", "creature", "artifact", "enchantment", "land"]:
		if def.type_line.to_lower().contains(t):
			spell_types.append(t)
	if not def.is_creature():
		spell_types.append("noncreature")
	var ctx := {object_id = original.object_id, player_id = controller_id, copy_stack_id = copy_stack_id}
	_spell_entry = null
	for ce in (engine.state.stack as MagicStack).entries:
		if (ce as StackEntry).stack_id == copy_stack_id:
			_spell_entry = ce
	_eng_ref = engine
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, "SPELL_CAST"):
			var filt: Variant = ab.trigger.get("filter", {})
			if filt is Dictionary and bool((filt as Dictionary).get("or_copy", false)) and not (filt as Dictionary).has("nth") \
					and _matches_spell_cast(ab, src, controller_id, spell_types, original):
				_put_trigger(engine, src, ab, ctx)
	_eng_ref = null


func _matches_spell_cast(ab: Ability, source: GameObject, caster_id: int, spell_types: PackedStringArray, spell_obj: GameObject) -> bool:
	if bool(ab.trigger.get("scope_self", false)):
		return false
	var filt: Variant = ab.trigger.get("filter", {})
	if not (filt is Dictionary):
		return true
	var f: Dictionary = filt
	## "an Equipment spell or a spell that targets a creature you control": like either of them
	if f.has("either"):
		return (f["either"] as Array).any(func(one: Variant) -> bool:
			var like := Ability.new()
			like.trigger = {"on": "SPELL_CAST", "filter": (one as Dictionary).merged({"controller": f.get("controller", "ANY")}, true)}
			return _matches_spell_cast(like, source, caster_id, spell_types, spell_obj))
	var ctrl := str(f.get("controller", "ANY"))
	if ctrl == "SOURCE_CONTROLLER" and source.controller_id != caster_id:
		return false
	if ctrl in ["HOST", "CHOSEN"] and not Events.who_ok(source, ctrl, caster_id):
		return false
	if f.has("nth_min") and (_eng_ref == null or _eng_ref.state.players[caster_id].spells_this_turn.size() < int(f["nth_min"])):
		return false
	if bool(f.get("targets_any", false)) and (_spell_entry == null or not _spell_entry.targets.any(func(t: Variant) -> bool: return int(t) != TargetingManager.NO_TARGET)):
		return false
	## Heroic: "Whenever you cast a spell that targets ~": the spell on top of the stack has this permanent among its targets.
	if bool(f.get("targets_self", false)):
		if _eng_ref == null or _spell_entry == null or not _spell_entry.targets.has(source.object_id):
			return false
	## "... from anywhere other than your hand" (Vega, Aerial Extortionist).
	if bool(f.get("not_from_hand", false)) and spell_obj.cast_from == EngineEnums.ZoneId.HAND:
		return false
	## "... from your graveyard" / "... from exile"
	if f.has("from_zone") and spell_obj.cast_from != Query._zone_id(str(f["from_zone"])):
		return false
	## "... from your hand" (Cryptic Pursuit)
	if bool(f.get("from_hand", false)) and spell_obj.cast_from != EngineEnums.ZoneId.HAND:
		return false
	## "... during an opponent's turn" / "... during your turn".
	var when_turn := str(f.get("when_turn", ""))
	if when_turn == "OPPONENT" and _eng_ref != null and _eng_ref.state.active_player_id == source.controller_id:
		return false
	if when_turn == "YOURS" and _eng_ref != null and _eng_ref.state.active_player_id != source.controller_id:
		return false
	if when_turn == "CASTER" and _eng_ref != null and _eng_ref.state.active_player_id != caster_id:
		return false
	## "a spell that targets a creature you control" (Mockingbird-style / heroic for the team).
	if f.get("targets_query") is Dictionary and _eng_ref != null:
		var te := _spell_entry
		var hit_one := false
		if te != null:
			for tid in te.targets:
				var tobj: GameObject = _eng_ref.state.objects.get(int(tid))
				if tobj != null and Query._matches(tobj, source, f["targets_query"] as Dictionary):
					hit_one = true
		if not hit_one:
			return false
	if ctrl == "OPPONENT" and source.controller_id == caster_id:
		return false
	## "a spell with mana value equal to the number of charge counters on ~"
	if f.has("mv_now") and (_eng_ref == null or _eng_ref.amount_now(source, f["mv_now"]) != RulesEngine.mana_value(spell_obj)):
		return false
	if f.has("mv_over") and (_eng_ref == null or _eng_ref.amount_now(source, f["mv_over"]) >= RulesEngine.mana_value(spell_obj)):
		return false
	## "their first spell of the game" (this one is counted already)
	if bool(f.get("first_game", false)) and (_eng_ref == null or _eng_ref.state.players[caster_id].cast_this_game != 1):
		return false
	## "a spell with a single target"
	if bool(f.get("one_target", false)) and (_spell_entry == null or _spell_entry.targets.filter(func(t: Variant) -> bool: return int(t) != TargetingManager.NO_TARGET).size() != 1):
		return false
	## "an instant or sorcery spell that targets only a single creature you control", "a spell that targets you or a creature you control"
	if f.has("aim") and (_eng_ref == null or _spell_entry == null or not StackEffects.aimed(_eng_ref, _spell_entry, source, f["aim"])):
		return false
	## "Whenever you cast your second spell each turn": the nth spell of any kind (spells_this_turn already includes this one).
	if f.has("nth_of_turn"):
		var cast_now := 0
		for pl in _eng_ref.state.players:
			cast_now += (pl as PlayerState).spells_this_turn.size()
		if cast_now != int(f["nth_of_turn"]):
			return false
	## "the first noncreature spell of a turn": whoever cast it
	if f.has("nth_all"):
		var so_far := 0
		for who_cast in _eng_ref.state.players:
			for cast_kinds in engine_ref_spells(source, (who_cast as PlayerState).player_id):
				if (f["types"] as Array).any(func(t: Variant) -> bool: return (cast_kinds as Array).has(str(t))):
					so_far += 1
		if so_far != int(f["nth_all"]):
			return false
	if f.has("nth") and (not (f.get("types", []) is Array) or (f.get("types", []) as Array).is_empty()):
		if caster_id < 0 or caster_id >= _eng_ref.state.players.size() or _eng_ref.state.players[caster_id].spells_this_turn.size() != int(f["nth"]):
			return false
	var types: Variant = f.get("types", [])
	if types is Array and not (types as Array).is_empty():
		var ok := false
		for t in types:
			if str(t) in spell_types:
				ok = true
				break
		if not ok:
			return false
		## (handled below for "your second spell each turn")
		## "Your first noncreature spell each turn": this is the nth spell of those types the caster cast this turn.
		if f.has("nth"):
			var seen := 0
			for cast_types in engine_ref_spells(source, caster_id):
				for t2 in types:
					if (cast_types as Array).has(str(t2)):
						seen += 1
						break
			if seen != int(f["nth"]):
				return false
	var q: Variant = f.get("query", {})
	if q is Dictionary and not (q as Dictionary).is_empty():
		if not Query._matches(spell_obj, source, q):
			return false
	## "your first instant or sorcery spell from your graveyard each turn", "your second creature spell each turn": which of the spells that
	## answer to all of that this one is
	if (f.has("nth_match") or f.has("nth_from")) and _eng_ref != null and caster_id >= 0 and caster_id < _eng_ref.state.players.size():
		var place := 0
		for cast in _eng_ref.state.players[caster_id].spells_cast:
			var was := cast as GameObject
			if f.has("from_zone") and was.cast_from != Query._zone_id(str(f["from_zone"])):
				continue
			if bool(f.get("not_from_hand", false)) and was.cast_from == EngineEnums.ZoneId.HAND:
				continue
			if q is Dictionary and not (q as Dictionary).is_empty() and not Query._matches(was, source, q):
				continue
			place += 1
		if place != int(f.get("nth_match", place)) or place < int(f.get("nth_from", 0)):
			return false
	return true


## "When ~ enters": kept for callers that hand over one object.
func on_enter_battlefield(engine: RulesEngine, obj: GameObject) -> void:
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	_fire(engine, "ENTERS_BATTLEFIELD", obj, obj, _ctx_for(engine, obj))


static var _crown: Ability = null


func on_combat_damage_to_player(engine: RulesEngine, source: GameObject, defender_id: int, amount: int) -> void:
	if source == null or amount <= 0:
		return
	## CR 724.2: combat damage to the monarch makes the attacker's controller the monarch.
	## (a triggered ability of its own: until it resolves the player hit is still the monarch, Tamiyo, Upriser Crowned)
	if defender_id == engine.state.monarch_id and source.controller_id != defender_id:
		if _crown == null:
			_crown = IrLoader.new().from_dict({"abilities": [{"kind": "TRIGGERED", "trigger": {"on": "RULE"}, "costs": [], "targets": [], "restrictions": [],
				"effects": [{"kind": "BECOME_MONARCH", "params": {}}], "text": "Its controller becomes the monarch."}]})[0]
		_put_trigger(engine, source, _crown, _ctx_for(engine, source))
	var ctx := _ctx_for(engine, source)
	ctx["amount"] = amount
	ctx["defender"] = defender_id
	## "... deals combat damage to a player, that player discards a card": the player is the one who was dealt the damage (as for
	## non-combat damage in _on_damage_dealt), not the attacker's controller.
	ctx["player_id"] = defender_id
	_fire(engine, "COMBAT_DAMAGE_TO_PLAYER", source, source, ctx)
	## Cipher (CR 702.99c): "Whenever this creature deals combat damage to a player, you may cast a copy of the encoded card without
	## paying its mana cost.", for each card encoded on it that's still in exile.
	for enc in source.encoded:
		var card: GameObject = engine.state.objects.get(int(enc))
		if card == null or card.zone != EngineEnums.ZoneId.EXILE:
			continue
		var cast_copy := AbilityEffect.new()
		cast_copy.kind = &"PARADIGM_COPY"
		cast_copy.params = {"object_id": int(enc), "label": "Cipher"}
		engine.put_synthetic(source, source.controller_id, [cast_copy], ctx)
	## "Whenever one or more Dragons you control deal combat damage to an opponent" (Parapet Thrasher): once per damage step.
	## (on_combat_damage_to_thing: "... to a player or planeswalker / battle", the other half of those)
	for gw in _battlefield(engine):
		for gab in _triggered(engine, gw, "GROUP_COMBAT_DAMAGE_TO_OPPONENT"):
			if gw.controller_id == defender_id or source.controller_id != gw.controller_id:
				continue
			var gf: Variant = gab.trigger.get("filter", {})
			if gf is Dictionary and not Query._matches(source, gw, gf):
				continue
			var gkey := engine.state.combat_damage_batch
			if int(gw.marks.get("group_cd_key_%s" % str(gab.ability_id), -1)) == gkey:
				continue
			gw.marks["group_cd_key_%s" % str(gab.ability_id)] = gkey
			var gctx := ctx.duplicate()
			gctx["player_id"] = defender_id
			_put_trigger(engine, gw, gab, gctx)


## "Whenever a Dragon you control becomes the target of a spell or ability an opponent controls" (Thunderbreak Regent):
## ctx.player_id is whoever controls the spell or ability.
func on_becomes_target(engine: RulesEngine, target: GameObject, by_player: int) -> void:
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, "OTHER_BECOMES_TARGET"):
			if by_player == target.controller_id:
				continue
			var f: Variant = ab.trigger.get("filter", {})
			if f is Dictionary and not Query._matches(target, src, f):
				continue
			_put_trigger(engine, src, ab, {object_id = target.object_id, player_id = by_player})


## "When you cycle ~": the cycled card (now in the graveyard) triggers itself.
func on_cycled(engine: RulesEngine, card: GameObject, owner_id: int) -> void:
	if card == null:
		return
	var facts: Dictionary = engine.state.players[owner_id].turn_facts
	facts["cycled"] = int(facts.get("cycled", 0)) + 1
	var x := int(card.marks.get("paid_x", 0))
	for ab in _triggered(engine, card, "CYCLED_SELF"):
		_put_trigger(engine, card, ab, {object_id = card.object_id, player_id = owner_id, x = x})


## "Whenever you discard a card": ctx.object_id is the discarded card (now in the graveyard, or in exile with madness).
func on_discarded(engine: RulesEngine, card: GameObject, owner_id: int) -> void:
	if card == null:
		return
	var ctx := {object_id = card.object_id, player_id = owner_id}
	var by := Events.acting(engine)
	## "When you discard ~, ...", "When a spell or ability an opponent controls causes you to discard ~, ...": the card's own ability
	## (CR 603.10a: it looks back)
	for own in _triggered(engine, card, "DISCARDED_SELF", true):
		if bool(own.trigger.get("by_opponent", false)) and (by < 0 or by == owner_id):
			continue
		var octx := ctx.duplicate()
		if by >= 0:
			octx["player_id"] = by if bool(own.trigger.get("by_opponent", false)) else owner_id
		_put_trigger(engine, card, own, octx)
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, "DISCARDED"):
			var who := str(ab.trigger.get("who", "ANY"))
			if (who == "YOU" and src.controller_id != owner_id) or (who == "OPPONENT" and src.controller_id == owner_id):
				continue
			if bool(ab.trigger.get("by_opponent", false)) and (by < 0 or by == owner_id):
				continue
			if ab.trigger.get("filter") is Dictionary and not Query._matches(card, src, ab.trigger["filter"]):
				continue
			if bool(ab.trigger.get("first_each_turn", false)) and not bool(ab.trigger.get("batch", false)) and int(engine.state.players[owner_id].turn_facts.get("discarded", 0)) != 1:
				continue
			## "a noncreature, nonland card" (Waste Not): the discarded card's types.
			var cf: Variant = ab.trigger.get("card_filter", {})
			if cf is Dictionary and card.definition is CardDefinition:
				var tl := (card.definition as CardDefinition).type_line.to_lower()
				var skip := false
				for nt in (cf as Dictionary).get("not_types", []):
					if tl.contains(str(nt)):
						skip = true
				for ot in (cf as Dictionary).get("only_types", []):
					if not tl.contains(str(ot)):
						skip = true
				if skip:
					continue
			## "Whenever you discard one or more cards": once for the cards discarded together (CR 603.2c).
			## ("that many": the trigger already waiting counts each further card of the batch in ctx.amount)
			if bool(ab.trigger.get("batch", false)):
				var dkey := "d%d_%s_%d" % [src.object_id, str(ab.ability_id), engine._zone_seq]
				if _batch_seen.has(dkey):
					var waiting: Variant = _batch_seen[dkey]
					if waiting is StackEntry:
						(waiting as StackEntry).ctx["amount"] = int((waiting as StackEntry).ctx.get("amount", 1)) + 1
						((waiting as StackEntry).ctx.get_or_add("object_ids", []) as Array).append(card.object_id)
					continue
				## ("for the first time each turn": this is the first card of the batch)
				if bool(ab.trigger.get("first_each_turn", false)) and int(engine.state.players[owner_id].turn_facts.get("discarded", 0)) != 1:
					continue
				var bctx := ctx.duplicate()
				bctx["amount"] = 1
				bctx["object_ids"] = [card.object_id]
				_put_trigger(engine, src, ab, bctx)
				var btop: StackEntry = (engine.state.stack as MagicStack).top()
				_batch_seen[dkey] = btop if btop != null and btop.source_id == src.object_id else true
				continue
			_put_trigger(engine, src, ab, ctx)


## "Whenever a player / an opponent / you taps a land for mana": ctx.object_id is the land ("that land"), ctx.player_id who tapped it.
func on_tap_for_mana(engine: RulesEngine, land: GameObject, tapper: int, made: Array = []) -> void:
	var ctx := {object_id = land.object_id, player_id = tapper, mana_made = made}
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, "TAPPED_FOR_MANA"):
			var who := str(ab.trigger.get("who", "ANY"))
			if who == "OPPONENT" and src.controller_id == tapper:
				continue
			if who == "YOU" and src.controller_id != tapper:
				continue
			if str(ab.trigger.get("scope", "")) == "SELF" and src.object_id != land.object_id:
				continue
			## "Whenever fortified land is tapped for mana"
			if str(ab.trigger.get("scope", "")) == "HOST" and src.attached_to != land.object_id:
				continue
			## "a nonbasic land", "an Island", "an artifact"
			var tq: Variant = ab.trigger.get("filter", {"type": "land"})
			if tq is Dictionary and not (tq as Dictionary).is_empty() and not Query._matches(land, src, tq):
				continue
			_put_trigger(engine, src, ab, ctx)


## "Whenever ~ deals combat damage to a creature": ctx.object_id is the creature that was damaged ("that creature").
func on_combat_damage_to_creature(engine: RulesEngine, source: GameObject, damaged: GameObject, amount: int) -> void:
	if source == null or damaged == null or amount <= 0:
		return
	source.marks["struck_creature_turn"] = engine.state.turn_number
	var ctx := _ctx_for(engine, source)
	ctx["amount"] = amount
	ctx["object_id"] = damaged.object_id
	_fire(engine, "COMBAT_DAMAGE_TO_CREATURE", source, source, ctx)


## Reads one log event. Called for every event, in order, by RulesEngine.process_zone_events.
func on_event(engine: RulesEngine, e: GameEvent) -> void:
	var p: Dictionary = e.payload
	match e.type:
		EngineEnums.EventType.ZONE_CHANGE:
			_on_zone_change(engine, p)
		EngineEnums.EventType.ATTACHED, EngineEnums.EventType.UNATTACHED:
			_on_attached(engine, "ATTACHED" if e.type == EngineEnums.EventType.ATTACHED else "UNATTACHED", p)
		EngineEnums.EventType.ATTACK:
			_on_attack(engine, e)
		EngineEnums.EventType.BLOCK:
			_on_block(engine, p)
		EngineEnums.EventType.STEP_BEGIN:
			_on_step_begin(engine, int(p.get("step", -1)), e.player_id)
		EngineEnums.EventType.DAMAGE:
			_on_damage_dealt(engine, p)
			## (the source of the damage and its controller: "that source's controller", Phyrexian Obliterator)
			var dmg_src: GameObject = engine.state.objects.get(int(p.get("object_id", 0)))
			## (a spell that dealt it has already left the stack: the event was logged under its controller)
			var dmg_ctrl := dmg_src.controller_id if dmg_src != null else e.player_id
			if p.has("to_player") and int(p.get("amount", 0)) > 0:
				_tally_life(engine, int(p.get("to_player", -1)), int(p.get("amount", 0)), false)
				## "Whenever you're dealt damage, put that many charge counters on ~." (Sun Droplet)
				## ("whenever a source you control deals exactly 1 damage to you")
				if dmg_ctrl == int(p.get("to_player", -1)):
					Events.tell(engine, "EV_STUNG", {"player": dmg_ctrl, "n": int(p.get("amount", 0))})
				fire_player_event(engine, "YOU_DAMAGED", int(p.get("to_player", -1)), {amount = int(p.get("amount", 0)),
					damage_source = int(p.get("object_id", 0)), source_controller = dmg_ctrl})
			if p.has("to_object") and int(p.get("amount", 0)) > 0:
				## "Whenever ~ is dealt damage" triggers as the damage is dealt (CR 603.2), even if that damage then destroys it:
				## a creature already gone is read as it was (last known information from the event).
				var hurt := _was_hurt(engine, p)
				if hurt != null:
					var ctx := _ctx_for(engine, hurt)
					ctx["amount"] = int(p.get("amount", 0))
					ctx["damage_source"] = int(p.get("object_id", 0))
					ctx["source_controller"] = dmg_ctrl
					ctx["combat"] = bool(p.get("combat", false))
					_fire(engine, "DAMAGED", hurt, hurt, ctx)
					if int(p.get("excess", 0)) > 0:
						var over := ctx.duplicate()
						over["amount"] = int(p["excess"])
						_fire(engine, "EXCESS_DAMAGE", hurt, hurt, over)
		EngineEnums.EventType.DRAW:
			_on_draw(engine, e.player_id, int(p.get("nth", 0)), bool(p.get("step_draw", false)), int(p.get("to_id", 0)))
		EngineEnums.EventType.LIFE_CHANGE:
			_tally_life(engine, int(p.get("to_player", e.player_id)), int(p.get("amount", 0)), bool(p.get("gain", false)))
			if bool(p.get("gain", false)):
				_on_life_gained(engine, int(p.get("to_player", e.player_id)), int(p.get("amount", 0)), p.get("by_spell"))


func _on_zone_change(engine: RulesEngine, p: Dictionary) -> void:
	var from_z := int(p.get("from_zone", -1))
	var to_z := int(p.get("to_zone", -1))
	## "When ~ is put into a graveyard from anywhere" (Worldspine Wurm, Dread): the card itself, now in the graveyard.
	if to_z == EngineEnums.ZoneId.GRAVEYARD:
		var landed: GameObject = engine.state.objects.get(int(p.get("to_id", 0)))
		if landed != null and landed.zone == EngineEnums.ZoneId.GRAVEYARD:
			for gab in _triggered(engine, landed, "PUT_INTO_GRAVEYARD"):
				if gab.trigger.has("came_from") and from_z != Query._zone_id(str(gab.trigger["came_from"])):
					continue
				_put_trigger(engine, landed, gab, {object_id = landed.object_id, player_id = landed.owner_id})
	## "When ~ is put into your hand from your graveyard" (Golgari Brownscale)
	if to_z == EngineEnums.ZoneId.HAND and from_z == EngineEnums.ZoneId.GRAVEYARD:
		var home: GameObject = engine.state.objects.get(int(p.get("to_id", 0)))
		if home != null and home.zone == EngineEnums.ZoneId.HAND:
			for hab in _triggered(engine, home, "GRAVEYARD_TO_HAND"):
				_put_trigger(engine, home, hab, {object_id = home.object_id, player_id = home.owner_id})
	## Syr Konrad: a card reaches a graveyard from anywhere but the battlefield, or leaves its owner's graveyard.
	if to_z == EngineEnums.ZoneId.GRAVEYARD and from_z != EngineEnums.ZoneId.BATTLEFIELD and from_z != -1:
		_graveyard_watch(engine, "CARD_TO_GRAVEYARD", int(p.get("to_id", 0)))
	## "Whenever a land card is put into your graveyard from anywhere" (Skola Grovedancer): any zone, the battlefield too; cards
	## only (a token isn't a card).
	if to_z == EngineEnums.ZoneId.GRAVEYARD and from_z != -1 and not bool(p.get("was_token", false)):
		_graveyard_watch(engine, "CARD_TO_GY_ANY", int(p.get("to_id", 0)), from_z)
	if to_z in [EngineEnums.ZoneId.EXILE, EngineEnums.ZoneId.LIBRARY, EngineEnums.ZoneId.COMMAND] and from_z != to_z and not bool(p.get("was_token", false)):
		var went: GameObject = engine.state.objects.get(int(p.get("to_id", 0)))
		if went != null:
			Events.tell(engine, "EV_MOVED", {"player": went.owner_id, "objs": [went], "from": from_z, "to": to_z, "by": int(p.get("by", -1)),
				"yours": int(p.get("from_controller", went.owner_id)) if from_z == EngineEnums.ZoneId.BATTLEFIELD else went.owner_id})
	if from_z == EngineEnums.ZoneId.GRAVEYARD and to_z != EngineEnums.ZoneId.GRAVEYARD:
		_graveyard_watch(engine, "LEAVES_GRAVEYARD", int(p.get("to_id", 0)))
		var left_card: GameObject = engine.state.objects.get(int(p.get("to_id", 0)))
		if left_card != null and left_card.owner_id >= 0:
			engine.state.players[left_card.owner_id].graveyard_left_turn = engine.state.turn_number
			if left_card.definition is CardDefinition and (left_card.definition as CardDefinition).is_creature():
				engine.note_fact(left_card.owner_id, "creature_left_yard")
	if to_z == EngineEnums.ZoneId.BATTLEFIELD:
		var obj: GameObject = engine.state.objects.get(int(p.get("to_id", 0)))
		if obj != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
			if obj.marks.has("copy_then"):
				AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.DuneEffects.MireEffects.copied(engine, obj)
			AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.DuneEffects.MireEffects.LarkEffects.entered(engine, obj)
			AbilityExecutor.DipperEffects.entered(engine, obj)
			var ectx := _ctx_for(engine, obj)
			ectx["from_zone"] = from_z
			_fire(engine, "ENTERS_BATTLEFIELD", obj, obj, ectx)
			_on_permanent_entered(engine, obj, from_z)
	if from_z == EngineEnums.ZoneId.BATTLEFIELD and to_z != EngineEnums.ZoneId.BATTLEFIELD:
		var self_obj: GameObject = engine.state.objects.get(int(p.get("to_id", 0)))
		var ghost := ghost_of(p, self_obj)
		if ghost == null:
			return
		if self_obj == null:
			self_obj = ghost
		var lki: Dictionary = p.get("lki", {})
		var ctx := {
			object_id = ghost.object_id,
			player_id = ghost.controller_id,
			power = int(lki.get("power", 0)),
			toughness = int(lki.get("toughness", 0)),
			counters = lki.get("counters", {}),
			damaged_by = lki.get("damaged_by", []),
			alone = bool(lki.get("alone", false)),
			base_power = lki.get("base_power"),
			## the card where it went (CR 400.7: a new object), for "return that card to its owner's hand"
			new_id = int(p.get("to_id", 0)),
			was_token = bool(p.get("was_token", false)),
			## what it was ("If that creature was a Cleric, ...")
			was = ghost,
			had = lki.get("abilities"),
			to_zone = to_z,
			by = int(p.get("by", -1)),
			destroyed = bool(p.get("destroyed", false)),
			was_creature = bool(lki.get("creature", ghost.definition is CardDefinition and (ghost.definition as CardDefinition).is_creature())),
		}
		if not engine.state.ties.is_empty():
			AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.DuneEffects.MireEffects.LarkEffects.WrenEffects.left(engine, ghost.object_id, to_z)
		if to_z == EngineEnums.ZoneId.GRAVEYARD or to_z == EngineEnums.ZoneId.EXILE:
			_fire(engine, "DIES_OR_EXILED", ghost, self_obj, ctx)
		if to_z == EngineEnums.ZoneId.GRAVEYARD:
			_fire(engine, "DIES", ghost, self_obj, ctx)
			_enchanted_died(engine, ghost.object_id, ctx)
			_haunted_died(engine, ghost.object_id, ctx)
		## "Whenever you sacrifice a Food" / "Whenever a player sacrifices a permanent": the sacrificed permanent is in ctx.object_id.
		if bool(p.get("sacrificed", false)):
			if ghost.controller_id >= 0 and ghost.definition is CardDefinition:
				engine.state.players[ghost.controller_id].sacrificed_this_turn.append(("Token " if bool(p.get("was_token", false)) else "") + (ghost.definition as CardDefinition).type_line)
			for src in _battlefield(engine):
				for sab in _triggered(engine, src, "SACRIFICED"):
					var who := str(sab.trigger.get("who", "ANY"))
					if (who == "YOU" and src.controller_id != ghost.controller_id) or (who == "OPPONENT" and src.controller_id == ghost.controller_id):
						continue
					if bool(sab.trigger.get("scope_self", false)):
						continue
					var sfilter: Variant = sab.trigger.get("filter", {})
					if sfilter is Dictionary and not (sfilter as Dictionary).is_empty() and not Query._matches(ghost, src, sfilter):
						continue
					if bool(sab.trigger.get("batch", false)):
						var sctx := ctx.duplicate()
						sctx["amount"] = 1
						for _i in trigger_count(engine, "SACRIFICED", ghost, src, ctx):
							_put_together(engine, src, sab, sctx.duplicate(), "sac%d_%s_%d_%d" % [src.object_id, str(sab.ability_id), engine._zone_seq, _i])
						continue
					_put_trigger(engine, src, sab, ctx)
			## "When you sacrifice ~" (Daemogoth Woe-Eater): the card's own trigger, from where it went (it left the battlefield).
			if self_obj != null:
				for own in _triggered(engine, self_obj, "SACRIFICED", true):
					## (or "Whenever a player sacrifices a permanent", which sees its own sacrifice, CR 603.10a; "another" doesn't)
					var ofilter: Variant = own.trigger.get("filter", {})
					var sees_itself: bool = not bool(own.trigger.get("another", false)) and str(own.trigger.get("who", "ANY")) != "OPPONENT" \
						and (bool(own.trigger.get("or_self", false)) or not (ofilter is Dictionary) or (ofilter as Dictionary).is_empty() or Query._matches(ghost, ghost, ofilter))
					if bool(own.trigger.get("scope_self", false)) or sees_itself:
						_put_trigger(engine, self_obj, own, ctx)
		## "Whenever another permanent you control leaves the battlefield" (Angelic Sleuth): any destination.
		_fire(engine, "LEAVES", ghost, self_obj, ctx)


func _graveyard_watch(engine: RulesEngine, on: String, card_id: int, from_z: int = -1) -> void:
	var card: GameObject = engine.state.objects.get(card_id)
	if card == null:
		return
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, on):
			if bool(ab.trigger.get("mine", false)) and card.owner_id != src.controller_id:
				continue
			## "... put into an opponent's graveyard" (Vulturous Zombie)
			if bool(ab.trigger.get("theirs", false)) and card.owner_id == src.controller_id:
				continue
			## "... put into your graveyard from your library" (milled cards only)
			if ab.trigger.has("from_zone") and from_z != Query._zone_id(str(ab.trigger["from_zone"])):
				continue
			if ab.trigger.has("from_zones") and not (ab.trigger["from_zones"] as Array).any(func(z: Variant) -> bool: return from_z == Query._zone_id(str(z))):
				continue
			var f: Variant = ab.trigger.get("filter", {})
			if f is Dictionary and not (f as Dictionary).is_empty() and not Query._matches(card, src, f):
				continue
			## "Whenever one or more cards leave your graveyard": once per batch of events read together (CR 603.2c).
			if bool(ab.trigger.get("batch", false)):
				for _i in trigger_count(engine, on, card, src):
					_put_together(engine, src, ab, {object_id = card.object_id, player_id = card.owner_id, amount = 1},
						"%d_%s_%d_%d" % [src.object_id, str(ab.ability_id), engine._zone_seq, _i])
				continue
			_put_trigger(engine, src, ab, {object_id = card.object_id, player_id = card.owner_id})


func _on_attack(engine: RulesEngine, e: GameEvent) -> void:
	var attackers: Array = e.payload.get("attackers", [])
	for aid in attackers:
		var atk: GameObject = engine.state.objects.get(int(aid))
		if atk != null and atk.zone == EngineEnums.ZoneId.BATTLEFIELD:
			var actx := _ctx_for(engine, atk)
			RulesEngine.AttackTargets.tell(engine, actx, atk.object_id)
			## (all the attackers, for "Whenever ~ and at least two other creatures attack": battalion)
			actx["attacker_ids"] = attackers.duplicate()
			_fire(engine, "ATTACKS", atk, atk, actx)
			if attackers.size() == 1:
				_fire(engine, "SELF_ATTACKS_ALONE", atk, atk, actx)
	if attackers.is_empty():
		return
	Events.attacked(engine, e.player_id, attackers)
	## Curses: "Whenever enchanted player is attacked" / "Whenever a player attacks enchanted player with one or more creatures"
	## (once per combat, however many creatures attack them).
	for curse in _battlefield(engine):
		var cursed := TargetingManager.decode_player(curse.attached_to)
		if cursed < 0:
			continue
		var hit := false
		for caid in attackers:
			if RulesEngine.AttackTargets.player_of(engine, int(caid)) == cursed:
				hit = true
				break
		if not hit:
			continue
		for cab in _triggered(engine, curse, "ENCHANTED_PLAYER_ATTACKED"):
			_put_trigger(engine, curse, cab, {player_id = cursed, attacking_player = e.player_id})
	## "Whenever another player attacks with two or more creatures" (Firemane Commando): the attacker is the trigger's player.
	for opp_src in _battlefield(engine):
		for opp_ab in _triggered(engine, opp_src, "OPP_ATTACKS"):
			if opp_src.controller_id == e.player_id and not bool(opp_ab.trigger.get("any_player", false)):
				continue
			## ("two or more creatures attack you": the ones attacking you; "one or more Goblins attack": the Goblins)
			var oq: Variant = opp_ab.trigger.get("attacker_filter")
			var counted_opp := attackers.filter(func(a) -> bool:
				var ao2: GameObject = engine.state.objects.get(int(a))
				return ao2 != null and (not bool(opp_ab.trigger.get("to_you", false)) \
						or RulesEngine.AttackTargets.attacks(engine, int(a), opp_src.controller_id, bool(opp_ab.trigger.get("walkers", false)))) \
					and (not (oq is Dictionary) or Query._matches(ao2, opp_src, oq)))
			if not counted_opp.is_empty() and counted_opp.size() >= int(opp_ab.trigger.get("attackers_min", 1)):
				_put_trigger(engine, opp_src, opp_ab, {player_id = e.player_id, amount = counted_opp.size(), object_ids = counted_opp})
	var first_attacker: GameObject = engine.state.objects.get(int(attackers[0]))
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, "ATTACKS"):
			## (yours, or watched for you on something of theirs: "Whenever you attack this turn, ... to that creature")
			if int(ab.watch.get("controller", src.controller_id)) != e.player_id:
				continue
			## "one or more Elves you control attack": only the attackers of that kind count.
			var counted := attackers.size()
			var those := attackers.duplicate()
			if ab.trigger.get("attacker_filter") is Dictionary:
				those = attackers.filter(func(aid2: Variant) -> bool:
					var ao: GameObject = engine.state.objects.get(int(aid2))
					return ao != null and Query._matches(ao, src, ab.trigger["attacker_filter"] as Dictionary))
				counted = those.size()
				if counted == 0:
					continue
			if str(ab.trigger.get("scope", "SELF")) == "YOU" and counted >= int(ab.trigger.get("attackers_min", 1)):
				## (creatures attacking cause it, so "triggers an additional time" statics about attacking apply: Isshin)
				for _i in trigger_count(engine, "YOU_ATTACK", first_attacker, src):
					_put_trigger(engine, src, ab, {player_id = e.player_id, amount = counted, object_ids = those}, true)
		if src.controller_id != e.player_id:
			continue
		## Exalted granted by an effect (Merchant of Truth: "Clues you control have exalted"): the same +1/+1.
		if attackers.size() == 1 and _triggered(engine, src, "ATTACKS_ALONE").is_empty() and engine.has_keyword(src, "Exalted"):
			var ex_fx := AbilityEffect.new()
			ex_fx.kind = &"PUMP"
			ex_fx.params = {"trigger_object": true, "power": 1, "toughness": 1, "duration": "END_OF_TURN"}
			engine.put_synthetic(src, e.player_id, [ex_fx], {player_id = e.player_id, object_id = int(attackers[0])})
		## Exalted (CR 702.83): "whenever a creature you control attacks alone".
		if attackers.size() == 1:
			for ab2 in _triggered(engine, src, "ATTACKS_ALONE"):
				## "Whenever a Samurai or Warrior you control attacks alone": the lone attacker must match.
				var aaf: Variant = ab2.trigger.get("filter", {})
				var lone: GameObject = engine.state.objects.get(int(attackers[0]))
				if aaf is Dictionary and not (aaf as Dictionary).is_empty() and (lone == null or not Query._matches(lone, src, aaf)):
					continue
				for _i in trigger_count(engine, "ATTACKS_ALONE", lone, src):
					_put_trigger(engine, src, ab2, {player_id = e.player_id, object_id = int(attackers[0])}, true)


## Blocks: "whenever this creature blocks" (BLOCKS) and "whenever this creature becomes blocked" (BECOMES_BLOCKED,
## once per attacker; ctx has every blocker for flanking and rampage).
func _on_block(engine: RulesEngine, p: Dictionary) -> void:
	_fire_unblocked(engine)
	var bid := int(p.get("blocker_id", 0))
	var aid := int(p.get("attacker_id", 0))
	if bid == 0 or aid == 0:
		return
	var blocker: GameObject = engine.state.objects.get(bid)
	var attacker: GameObject = engine.state.objects.get(aid)
	if blocker != null and blocker.zone == EngineEnums.ZoneId.BATTLEFIELD:
		var ctx := _ctx_for(engine, blocker)
		ctx["attacker_id"] = aid
		ctx["blocker_id"] = bid
		## (a creature that blocks several attackers blocks once: CR 509.3a, 509.3c)
		var now_id := (engine.state.combat as CombatState).get_instance_id() if engine.state.combat is CombatState else 0
		var its_blocks: Array = engine.state.blocks_this_turn.filter(func(b: Dictionary) -> bool: return int(b["combat"]) == now_id and (b["blocker"] as GameObject).object_id == bid)
		ctx["blocking"] = maxi(1, its_blocks.size())
		ctx["blocks_again"] = its_blocks.size() > 1 and (its_blocks[0]["attacker"] as GameObject).object_id != aid
		blocker.marks["fought_turn"] = engine.state.turn_number
		blocker.marks["fought_in"] = (engine.state.combat as CombatState).get_instance_id() if engine.state.combat is CombatState else 0
		_fire(engine, "BLOCKS", blocker, blocker, ctx)
	if attacker == null or attacker.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	## "Whenever ~ becomes blocked by a creature" triggers once for each creature blocking it (CR 509.3d).
	var bctx := _ctx_for(engine, attacker)
	bctx["blocker_ids"] = [bid]
	bctx["blocker_count"] = 1
	RulesEngine.AttackTargets.tell(engine, bctx, aid)
	_fire(engine, "BLOCKED_BY", attacker, attacker, bctx)
	became_blocked(engine, attacker)


## Once in a combat, however many creatures block it, or when an effect says so (CR 509.3c).
func became_blocked(engine: RulesEngine, attacker: GameObject) -> void:
	var aid := attacker.object_id
	var key := "%d_%d_%d" % [engine.state.turn_number, engine.state.combats_this_turn, aid]
	if _blocked_seen.has(key):
		return
	_blocked_seen[key] = true
	var ids: Array = []
	if engine.state.combat is CombatState:
		ids = ((engine.state.combat as CombatState).blockers.get(aid, []) as Array).duplicate()
		ids.erase(0)  ## (blocked by nothing)
	var ctx2 := _ctx_for(engine, attacker)
	ctx2["blocker_ids"] = ids
	ctx2["blocker_count"] = ids.size()
	RulesEngine.AttackTargets.tell(engine, ctx2, aid)
	_fire(engine, "BECOMES_BLOCKED", attacker, attacker, ctx2)


func _on_step_begin(engine: RulesEngine, step: int, active: int) -> void:
	engine.kw.on_step_begin(step, active)
	## CR 714.3b: as the precombat main phase begins, the active player puts a lore counter on each of their Sagas.
	if step == EngineEnums.Step.PRECOMBAT_MAIN:
		for src0 in _battlefield(engine):
			if src0.controller_id == active and (src0.definition as CardDefinition).type_line.contains("Saga") and not src0.face_down:
				add_lore(engine, src0, 1)
	var step_name := ""
	match step:
		EngineEnums.Step.PRECOMBAT_MAIN:
			step_name = "MAIN1"
		EngineEnums.Step.POSTCOMBAT_MAIN:
			step_name = "MAIN2"
		EngineEnums.Step.UPKEEP:
			step_name = "UPKEEP"
		EngineEnums.Step.DRAW:
			step_name = "DRAW"
		EngineEnums.Step.BEGIN_COMBAT:
			step_name = "BEGIN_COMBAT"
		EngineEnums.Step.END:
			step_name = "END"
		EngineEnums.Step.END_COMBAT:
			step_name = "END_COMBAT"
		_:
			return
	_fire_delayed(engine, step_name, active)
	## CR 724.3: the monarch draws a card at the beginning of their end step.
	if step_name == "END" and engine.state.monarch_id == active:
		engine.draw_card(active)
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, "BEGIN_STEP"):
			var at_step := str(ab.trigger.get("step", ""))
			if at_step != step_name and not (at_step == "MAIN" and step_name in ["MAIN1", "MAIN2"]):
				continue
			var whose := str(ab.trigger.get("whose", "YOURS"))
			if whose == "YOURS" and src.controller_id != active:
				continue
			if whose == "OPPONENT" and src.controller_id == active:
				continue
			## "At the beginning of the upkeep of enchanted creature's controller" (an Aura's trigger, on that player's turn)
			if whose == "ENCHANTED_CONTROLLER":
				var host: GameObject = engine.state.objects.get(src.attached_to) if src.attached_to != 0 else null
				if host == null or host.zone != EngineEnums.ZoneId.BATTLEFIELD or host.controller_id != active:
					continue
			## "At the beginning of enchanted player's upkeep" (a Curse, CR 303.4): on that player's turn.
			if whose == "ENCHANTED_PLAYER" and TargetingManager.decode_player(src.attached_to) != active:
				continue
			## "At the beginning of the chosen player's upkeep" (Black Vise, The Rack)
			if whose == "CHOSEN_PLAYER" and src.chosen_player != active:
				continue
			_put_trigger(engine, src, ab, {player_id = active})


## "When the creature it haunts dies" (CR 702.55c): the cards in exile haunting it trigger, for their owners.
func _haunted_died(engine: RulesEngine, creature_id: int, ctx: Dictionary) -> void:
	var exiled: Array = []
	for pl in engine.state.players:
		var exile: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.EXILE, pl.player_id)
		if exile != null:
			exiled.append_array(exile.object_ids)
	for oid in exiled:
		var card: GameObject = engine.state.objects.get(oid)
		if card == null or card.haunting != creature_id:
			continue
		card.haunting = 0
		card.controller_id = card.owner_id
		for ab in _triggered(engine, card, "HAUNTED_DIES"):
			_put_trigger(engine, card, ab, ctx)


## An instant or sorcery with haunt went to the graveyard after resolving (CR 702.55a).
func on_spell_to_graveyard(engine: RulesEngine, card: GameObject) -> void:
	for ab in _triggered(engine, card, "SPELL_TO_GRAVEYARD", true):
		_put_trigger(engine, card, ab, {"object_id": card.object_id, "player_id": card.owner_id})


## Life gained / lost this turn ("if you gained life this turn", "if an opponent lost life this turn", spectacle).
func _tally_life(engine: RulesEngine, pid: int, amount: int, gain: bool) -> void:
	if pid < 0 or pid >= engine.state.players.size() or amount <= 0:
		return
	if gain:
		engine.state.players[pid].life_gained_this_turn += amount
		Events.tell(engine, "EV_LIFE_GAINED", {"player": pid, "n": amount})
	elif not engine.player_held(pid, "less life"):
		Events.tell(engine, "EV_LIFE_LOST", {"player": pid, "n": amount})
		var first := engine.state.players[pid].life_lost_this_turn == 0 and engine.state.active_player_id == pid
		engine.state.players[pid].life_lost_this_turn += amount
		## "Whenever you lose life, ..." (Marina Vendrell's Grimoire): ctx.amount is how much; "... for the first time each turn"
		## (Gonti's Machinations) only for the first loss of the turn.
		var first_loss := engine.state.players[pid].life_lost_this_turn == amount
		for ls in _battlefield(engine):
			if ls.controller_id != pid:
				continue
			for lab in _triggered(engine, ls, "YOU_LOSE_LIFE"):
				if bool(lab.trigger.get("first_each_turn", false)) and not first_loss:
					continue
				_put_trigger(engine, ls, lab, {player_id = pid, amount = amount})
		## "Whenever an opponent loses life for the first time during each of their turns" (Valgavoth).
		if first:
			for src in _battlefield(engine):
				if src.controller_id == pid:
					continue
				for ab in _triggered(engine, src, "OPP_LOSES_LIFE_FIRST"):
					_put_trigger(engine, src, ab, {player_id = pid})


## "Whenever you / an opponent / a player draws a card": the drawer is the trigger's player.
func _on_draw(engine: RulesEngine, drawer: int, nth: int = 0, step_draw: bool = false, card_id: int = 0) -> void:
	var drawn: GameObject = engine.state.objects.get(card_id)
	## "Reveal the first card you draw each turn." (Primitive Etchings, Rowen)
	if nth == 1 and drawn != null and drawn.definition is CardDefinition:
		for rule in RulesEngine.RuleWords.standing(engine.state, "show_first_draw"):
			## ("You may reveal the first card you draw each turn": only one that does something for being shown)
			var only: Variant = (rule[1] as Dictionary).get("shows")
			if only is Dictionary and not Query._matches(drawn, rule[0], only):
				continue
			if (rule[0] as GameObject).controller_id == drawer and (str((rule[1] as Dictionary)["show_first_draw"]) != "OWN" or engine.state.active_player_id == drawer):
				engine.state.log.append(EngineEnums.EventType.NOTE, drawer, {text = "%s reveals %s." % [str(engine.state.players[drawer].name), (drawn.definition as CardDefinition).name]})
				break
	## "The chosen player reveals each card they draw." (Booby Trap)
	if drawn != null and drawn.definition is CardDefinition and RulesEngine.RuleWords.standing(engine.state, "open_draws").any(func(r: Array) -> bool:
			return (r[0] as GameObject).chosen_player == drawer):
		engine.state.log.append(EngineEnums.EventType.NOTE, drawer, {text = "%s draws and reveals %s." % [str(engine.state.players[drawer].name), (drawn.definition as CardDefinition).name]})
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, "DRAWS"):
			if step_draw and bool(ab.trigger.get("not_draw_step", false)):
				continue
			## "Whenever you draw your second card each turn" (Thopter Fabricator).
			var which: Variant = ab.trigger.get("nth", 0)
			if which is Array and not (which as Array).has(nth) or not which is Array and int(which) > 0 and int(which) != nth:
				continue
			if not Events.who_ok(src, str(ab.trigger.get("who", "YOU")), drawer) or (bool(ab.trigger.get("own_turn", false)) and engine.state.active_player_id != drawer):
				continue
			if bool(ab.trigger.get("in_draw_step", false)) and not step_draw:
				continue
			if ab.trigger.has("card") and (drawn == null or not Query._matches(drawn, src, ab.trigger["card"])):
				continue
			_put_trigger(engine, src, ab, {player_id = drawer, drawn_id = card_id})


func _on_life_gained(engine: RulesEngine, player_id: int, amount: int, by_spell: Variant = null) -> void:
	if amount <= 0:
		return
	for src in _battlefield(engine):
		if src.controller_id != player_id:
			continue
		for ab in _triggered(engine, src, "LIFE_GAINED"):
			## "Whenever you gain life for the first time each turn" (Vanguard Seraph).
			if bool(ab.trigger.get("first_each_turn", false)) and engine.state.players[player_id].life_gained_this_turn != amount:
				continue
			_put_trigger(engine, src, ab, {player_id = player_id, amount = amount}.merged({by_spell = by_spell} if by_spell != null else {}))


## `subject` is the object the event is about; `self_obj` is the object that carries the "this
## creature" abilities (the subject itself, or what it became after leaving the battlefield).
func _fire(engine: RulesEngine, on: String, subject: GameObject, self_obj: GameObject, ctx: Dictionary) -> void:
	var watchers: Array = []
	for o in _battlefield(engine):
		if self_obj == null or o.object_id != self_obj.object_id:
			watchers.append(o)
	if self_obj != null:
		watchers.append(self_obj)
	for w in watchers:
		var same: bool = self_obj != null and w.object_id == self_obj.object_id
		var tlist := _triggered(engine, w, on, same)
		## Leaves-the-battlefield triggers look back in time (CR 603.10a): abilities the permanent had as it left - granted ones
		## too ('gains "When this creature dies, ..." until end of turn') - belong to the old object, not the card in the graveyard.
		if same and subject != null and subject.object_id != w.object_id and on in ["DIES", "DIES_OR_EXILED", "LEAVES"] and ctx.get("had") is Array:
			tlist = tlist.filter(func(t: Ability) -> bool: return str(t.trigger.get("zone", "")) == "GRAVEYARD")
			for gab in ctx["had"]:
				if (gab as Ability).kind == &"TRIGGERED" and not (gab as Ability).unparsed and str((gab as Ability).trigger.get("zone", "")) != "GRAVEYARD" \
						and (str((gab as Ability).trigger.get("on", "")) == on or ((gab as Ability).trigger.get("also_on", []) as Array).has(on)) and not tlist.has(gab):
					tlist.append(gab)
		## Devour, tribute and unleash are part of entering too (CR 702.82, 702.104, 702.98), but may wait for an answer: they go on top of
		## its "when ~ enters" abilities, so those see what was sacrificed or paid.
		var entering: Array = tlist.filter(_as_it_enters) if on == "ENTERS_BATTLEFIELD" else []
		if not entering.is_empty():
			tlist = tlist.filter(func(t: Ability) -> bool: return not entering.has(t))
			if same:
				tlist.append_array(entering)
		for ab in tlist:
			if entering.has(ab):
				_put_trigger(engine, w, ab, ctx, true)
				continue
			## "~ enters with two +1/+1 counters on it" isn't a trigger: it's how the permanent enters (CR 614.1c), so it
			## happens at once (before a 0/0 would die), once, and trigger stoppers or Panharmonicon don't touch it.
			if on == "ENTERS_BATTLEFIELD" and bool(ab.trigger.get("enters_with", false)):
				if same:
					_apply_enters_with(engine, w, ab, ctx)
				continue
			if _scope_ok(engine, ab, w, subject, same):
				## "When you unlock this door": the half the ability is printed on
				if ab.trigger.has("door") and int(ab.trigger["door"]) != int(ctx.get("door", -1)):
					continue
				if _trigger_stopped(engine, on, subject, w):
					continue
				## "Whenever a creature dealt damage by ~ this turn dies" (Sengir Vampire): ~ damaged it this turn (last known).
				if bool(ab.trigger.get("damaged_by_self", false)) and not (ctx.get("damaged_by", []) as Array).has(w.object_id):
					continue
				if bool(ab.trigger.get("damaged_by_host", false)) and (w.attached_to == 0 or not (ctx.get("damaged_by", []) as Array).has(w.attached_to)):
					continue
				## ("Whenever you put one or more +1/+1 counters on ~")
				if on == "COUNTERS_PUT" and bool(ab.trigger.get("by_you", false)) and int(ctx.get("by", w.controller_id)) != w.controller_id:
					continue
				## "Whenever ~ and at least two other creatures attack" (battalion): enough other attackers of that kind.
				if ab.trigger.has("others_min") and on == "ATTACKS":
					var others := 0
					var of_filter: Variant = ab.trigger.get("others_filter", {})
					for oa in ctx.get("attacker_ids", []):
						var oao: GameObject = engine.state.objects.get(int(oa))
						if oao != null and oao.object_id != w.object_id and (not (of_filter is Dictionary) or Query._matches(oao, w, of_filter as Dictionary)):
							others += 1
					if others < int(ab.trigger["others_min"]):
						continue
				## "Whenever ~ is dealt combat damage" (Wall of Essence): combat damage only.
				if on == "DAMAGED" and bool(ab.trigger.get("combat_only", false)) and not bool(ctx.get("combat", false)):
					continue
				if on in ["DAMAGED", "EXCESS_DAMAGE"] and (bool(ab.trigger.get("noncombat_only", false)) and bool(ctx.get("combat", false)) or int(ctx.get("amount", 0)) < int(ab.trigger.get("min", 0))):
					continue
				if on == "DAMAGED" and ab.trigger.get("by") is Dictionary:
					var dealt_it: GameObject = engine.state.objects.get(int(ctx.get("damage_source", 0)))
					if dealt_it == null or not Query._matches(dealt_it, w, ab.trigger["by"]):
						continue
				## ("that source's controller" is who "that player" is)
				if on == "DAMAGED" and str(ab.trigger.get("about", "")) == "DEALER":
					ctx = ctx.duplicate()
					ctx["player_id"] = int(ctx.get("source_controller", -1))
				elif on == "COMBAT_DAMAGE_TO_PLAYER" and str(ab.trigger.get("about", "")) == "DEALER" and subject != null:
					ctx = ctx.duplicate()
					ctx["player_id"] = subject.controller_id
				## (several creatures dealing it combat damage at once: it's dealt damage once, that much in all)
				if on == "DAMAGED" and bool(ctx.get("combat", false)) and not bool(ab.trigger.get("each_source", false)) and not ab.trigger.has("min"):
					for _j in trigger_count(engine, on, subject, w, ctx):
						_put_together(engine, w, ab, ctx, "hurt%d_%d_%s_%d_%d" % [w.object_id, subject.object_id, str(ab.ability_id), engine._zone_seq, _j])
					continue
				## "Whenever a creature deals combat damage to you" (Hixus, Prison Warden): you are the damaged player.
				if bool(ab.trigger.get("to_you", false)) and int(ctx.get("defender", -1)) != w.controller_id:
					continue
				## "attacks you" or "... you or a planeswalker you control", "attacks a battle"; "combat damage to a player or battle"
				if (bool(ab.trigger.get("to_you", false)) or bool(ab.trigger.get("to_opponent", false)) or ab.trigger.has("at_type")) \
						and not RulesEngine.AttackTargets.fits(ab.trigger, str(ctx.get("attacked_kind", ""))):
					continue
				if ctx.has("hit_kind") and str(ab.trigger.get("or_to", "")) != str(ctx["hit_kind"]):
					continue
				## "Whenever ~ blocks a creature with flying" (High-Rise Sawjack): the creature it blocks must match.
				var vs: Variant = ab.trigger.get("vs_filter")
				## ("when a Faerie is championed with ~": the card in exile)
				if on == "CHAMPIONED" and vs is Dictionary:
					var champ: GameObject = engine.state.objects.get(int(ctx.get("partner", 0)))
					if champ == null or not Query._matches(champ, w, vs):
						continue
				if on == "BLOCKS" and int(ctx.get("blocking", 1)) < int(ab.trigger.get("min_blocking", 1)):
					continue
				if on == "BLOCKS" and bool(ctx.get("blocks_again", false)) and not (vs is Dictionary or bool(ab.trigger.get("one_by_one", false)) or str(ab.trigger.get("about", "")) == "PARTNER"):
					continue
				if vs is Dictionary and on == "BLOCKS":
					var other: GameObject = engine.state.objects.get(int(ctx.get("attacker_id", 0)))
					if other == null or not Query._matches(other, w, vs):
						continue
				## "... becomes blocked by a black creature" (each one) / "... by one or more Orcs" (once, if any of them is)
				if vs is Dictionary and on in ["BLOCKED_BY", "BECOMES_BLOCKED"]:
					var blocked_by_one := false
					for vb in ctx.get("blocker_ids", []):
						var vbo: GameObject = engine.state.objects.get(int(vb))
						if vbo != null and Query._matches(vbo, w, vs):
							blocked_by_one = true
					if not blocked_by_one:
						continue
				## "Whenever ~ enters from a graveyard" / "... from your hand"
				if ab.trigger.has("entered_from") and int(ctx.get("from_zone", -1)) != Query._zone_id(str(ab.trigger["entered_from"])):
					continue
				if (ab.trigger.get("not_entered_from", []) as Array).any(func(z: Variant) -> bool: return int(ctx.get("from_zone", -1)) == Query._zone_id(str(z))):
					continue
				## "... is exiled from the battlefield", "... leaves the battlefield without dying"
				if ab.trigger.has("gone_to") and not (ab.trigger["gone_to"] as Array).any(func(z: Variant) -> bool: return int(ctx.get("to_zone", -1)) == Query._zone_id(str(z))):
					continue
				if (ab.trigger.get("not_gone_to", []) as Array).any(func(z: Variant) -> bool: return int(ctx.get("to_zone", -1)) == Query._zone_id(str(z))):
					continue
				## "Whenever you tap an untapped creature an opponent controls": whose doing it was
				if ab.trigger.has("doer") and not Events.who_ok(w, str(ab.trigger["doer"]), int(ctx.get("doer", -1))):
					continue
				## "Whenever a creature you control exploits a nontoken creature": the other thing
				if vs is Dictionary and ctx.has("vs") and not (ctx["vs"] is GameObject and Query._matches(ctx["vs"], w, vs)):
					continue
				## "Whenever a creature attacks one of your opponents"
				if bool(ab.trigger.get("to_opponent", false)) and int(ctx.get("defender", w.controller_id)) == w.controller_id:
					continue
				## ("that player" is the one attacked, not the attacker's controller)
				var tctx := ctx
				## "Whenever ~ blocks or becomes blocked by a creature, that creature ...": what the ability talks about is the other one
				if str(ab.trigger.get("about", "")) == "PARTNER":
					var foes: Array = [ctx.get("attacker_id", 0)] if on == "BLOCKS" else ctx.get("blocker_ids", [])
					var foe: GameObject = engine.state.objects.get(int(foes[0])) if not foes.is_empty() else null
					if foe == null:
						continue
					tctx = ctx.duplicate()
					tctx.merge(_ctx_for(engine, foe), true)
				if bool(ab.trigger.get("to_opponent", false)):
					tctx = ctx.duplicate()
					tctx["player_id"] = int(ctx["defender"])
				## ("Whenever a permanent is returned to a player's hand, that player ...": its owner)
				if str(ab.trigger.get("about", "")) == "OWNER":
					tctx = ctx.duplicate()
					tctx["player_id"] = subject.owner_id
				## "Whenever one or more tokens you control enter": once for all that do at the same time (CR 603.2c), ctx.amount = how many
				if bool(ab.trigger.get("batch", false)):
					var together := tctx.duplicate()
					together["amount"] = 1
					for _k in trigger_count(engine, on, subject, w, ctx):
						_put_together(engine, w, ab, together, "%s%d_%s_%d_%d" % [on, w.object_id, str(ab.ability_id), engine._zone_seq, _k])
					continue
				for _i in trigger_count(engine, on, subject, w, ctx):
					_put_trigger(engine, w, ab, tctx, true)
	## (on top of its "when ~ enters" abilities: they see the counter)
	if on == "ENTERS_BATTLEFIELD" and subject != null and self_obj != null and subject.object_id == self_obj.object_id:
		_riot_on_enter(engine, subject)


static var _rule_texts := {}


## The permanents whose printed text can change how often things trigger (cheap pre-filter: most boards have none).
func _trigger_rule_sources(engine: RulesEngine, spec_key: String) -> Array:
	var out: Array = []
	for o in _battlefield(engine):
		var text := (o.definition as CardDefinition).oracle_text
		if not _rule_texts.has(text):
			var low := text.to_lower()
			_rule_texts[text] = low.contains("additional time") or low.contains("cause abilities") or low.contains("cause triggered abilities")
		if not bool(_rule_texts[text]):
			continue
		for a in _abilities_of(engine, o):
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and ab.speaks(o, spec_key):
				out.append([o, ab.static_spec[spec_key]])
	## (one that something else gave it: 'Equipped creature has "If a creature dying causes ..."')
	for pair in engine.state.layers.handed_statics(engine.state):
		var given := pair[1] as Ability
		if given.static_spec.has(spec_key) and given.speaks(pair[0], spec_key) and not bool(_rule_texts.get(((pair[0] as GameObject).definition as CardDefinition).oracle_text, false)):
			out.append([pair[0], given.static_spec[spec_key]])
	return out


## CR 603.2d: how many times a triggered ability of `watcher` triggers for event `on` about `subject`: once, plus one for each
## "... causes a triggered ability of a permanent you control to trigger, that ability triggers an additional time" static
## (Panharmonicon, Yarok, Teysa Karlov, Drivnod, Isshin, Wayta, Elesh Norn) controlled by the watcher's controller, plus one for each
## "If a triggered ability of a Ninja creature you control triggers, that ability triggers an additional time" (static `twice`: whose abilities).
func trigger_count(engine: RulesEngine, on: String, subject: GameObject, watcher: GameObject, ctx: Dictionary = {}) -> int:
	var n := 1
	if watcher == null:
		return n
	for pair in _trigger_rule_sources(engine, "extra_trigger"):
		var src: GameObject = pair[0]
		var spec: Dictionary = pair[1]
		if src.controller_id != watcher.controller_id or not (spec.get("on", []) as Array).has(on):
			continue
		## ("a triggered ability of ~ or an emblem you own")
		if str(spec.get("maker", "")) == "SELF_OR_EMBLEM" and watcher != src and not (watcher.zone == EngineEnums.ZoneId.COMMAND and not watcher.is_commander \
				and not (engine.state.watches as Array).any(func(w: Dictionary) -> bool: return int(w["object_id"]) == watcher.object_id)):
			continue
		var sq: Variant = spec.get("subject", {})
		if subject != null and sq is Dictionary and not (sq as Dictionary).is_empty() and not Query._matches(subject, src, sq):
			continue
		## ("If you gaining life causes ...", "If you casting or copying an instant or sorcery spell causes ...")
		if bool(spec.get("by_you", false)) and int(ctx.get("player_id", -1)) != src.controller_id:
			continue
		## ("If a creature you control dealing combat damage to a player causes ...")
		if bool(spec.get("combat_hit", false)) and on != "COMBAT_DAMAGE_TO_PLAYER" and not (bool(ctx.get("combat", false)) and ctx.has("defender")):
			continue
		n += 1
	## Whose ability it is: the permanent, as it was when it has just left (CR 603.10a), or the spell on the stack.
	var maker := watcher
	if watcher.zone != EngineEnums.ZoneId.BATTLEFIELD and ctx.get("was") is GameObject and int(ctx.get("new_id", 0)) in [watcher.object_id, 0]:
		maker = ctx["was"]
	if maker.zone in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.STACK]:
		for pair2 in _trigger_rule_sources(engine, "twice"):
			if _is_maker(engine, pair2[0], pair2[1], maker):
				n += 1
		if maker.zone == EngineEnums.ZoneId.BATTLEFIELD and engine.state.objects.has(maker.object_id) and engine.has_keyword(maker, "Triggers twice"):
			n += 1
	return n


func _is_maker(_engine: RulesEngine, src: GameObject, spec: Dictionary, maker: GameObject) -> bool:
	if bool(spec.get("host", false)):
		return src.attached_to != 0 and src.attached_to == maker.object_id
	if maker.zone == EngineEnums.ZoneId.STACK:
		return spec.has("spell") and Query._matches(maker, src, spec["spell"])
	return spec.has("query") and Query._matches(maker, src, spec["query"])


## "Creatures entering the battlefield don't cause abilities to trigger." (Torpor Orb, Hushbringer; Elesh Norn: only abilities
## of permanents its controller's opponents control). True when the event can't trigger `watcher`'s abilities.
## The names of the events that are about something entering (OracleIr knows them).
static var _enter_names: Array = []


func _trigger_stopped(engine: RulesEngine, on: String, subject: GameObject, watcher: GameObject) -> bool:
	if subject == null or watcher == null:
		return false
	for pair in _trigger_rule_sources(engine, "no_trigger"):
		var src: GameObject = pair[0]
		var spec: Dictionary = pair[1]
		if not (spec.get("on", []) as Array).has(on):
			continue
		if bool(spec.get("opponents_only", false)) and watcher.controller_id == src.controller_id:
			continue
		var sq: Variant = spec.get("subject", {})
		if sq is Dictionary and not (sq as Dictionary).is_empty() and not Query._matches(subject, src, sq):
			continue
		return true
	return false


func _scope_ok(engine: RulesEngine, ab: Ability, watcher: GameObject, subject: GameObject, same: bool) -> bool:
	var scope := str(ab.trigger.get("scope", "SELF"))
	if scope == "SELF":
		return same
	## "When enchanted creature dies": the Aura watches what it is attached to.
	if scope == "ENCHANTED":
		return subject != null and (watcher.attached_to == subject.object_id or watcher.aura_host_left == subject.object_id)
	## "Whenever equipped creature attacks" (Adaptive Omnitool): the Equipment watches what it is attached to.
	if scope == "EQUIPPED":
		return subject != null and watcher.attached_to == subject.object_id
	if scope == "OTHER" and same:
		return false
	if same and bool(ab.trigger.get("or_self", false)):
		return true
	if scope != "OTHER" and scope != "ANY":
		return false
	## Evolve (CR 702.100): the creature that entered has greater power or toughness than the watcher.
	if bool(ab.trigger.get("greater_pt", false)):
		if engine.power_of(subject) <= engine.power_of(watcher) and engine.toughness_of(subject) <= engine.toughness_of(watcher):
			return false
	var f: Variant = ab.trigger.get("filter", {})
	if f is Dictionary and not (f as Dictionary).is_empty():
		return Query._matches(subject, watcher, f)
	return true


## Combat damage to a planeswalker or battle, for "Whenever ~ deals combat damage to a player or planeswalker" (`or_to`).
func on_combat_damage_to_thing(engine: RulesEngine, source: GameObject, target: GameObject, amount: int) -> void:
	var ctx := _ctx_for(engine, source)
	ctx["amount"] = amount
	ctx["defender"] = RulesEngine.AttackTargets.defended_by(engine, target)
	ctx["player_id"] = ctx["defender"]
	ctx["hit_kind"] = RulesEngine.AttackTargets.kind_of(engine, target)
	ctx["attacked_object"] = target.object_id
	_fire(engine, "COMBAT_DAMAGE_TO_PLAYER", source, source, ctx)


func _ctx_for(engine: RulesEngine, obj: GameObject) -> Dictionary:
	return {
		object_id = obj.object_id,
		player_id = obj.controller_id,
		power = engine.power_of(obj),
		toughness = engine.toughness_of(obj),
	}


## A permanent that's gone, from what was recorded as it left (the ZONE_CHANGE event's payload; last known information, CR 603.10a). `now`: the
## card where it went.
static func ghost_of(p: Dictionary, now: GameObject) -> GameObject:
	if p.get("definition") == null:
		return null
	var ghost := GameObject.new()
	ghost.object_id = int(p.get("from_id", 0))
	ghost.definition = p["definition"]
	ghost.controller_id = int(p.get("from_controller", 0))
	ghost.owner_id = now.owner_id if now != null else ghost.controller_id
	ghost.is_token = bool(p.get("was_token", false))
	ghost.zone = EngineEnums.ZoneId.BATTLEFIELD
	if bool(p.get("sacrificed", false)):
		ghost.marks["sacrificed"] = true
	var lki: Dictionary = p.get("lki", {})
	if str(lki.get("gone_for", "")) != "":
		ghost.marks["gone_for"] = lki["gone_for"]
	## (its counters as it left: "a creature you control with a +1/+1 counter on it dies")
	ghost.counters = (lki.get("counters", {}) as Dictionary).duplicate()
	ghost.marks["lki_power"] = int(lki.get("power", 0))
	ghost.marks["lki_toughness"] = int(lki.get("toughness", 0))
	if p.get("old") is GameObject and (p["old"] as GameObject).face_down:
		ghost.marks["lki_down"] = true
	## (which permanent made it or put it there: "when the token leaves the battlefield", "the creature put onto the battlefield with ~")
	if p.get("old") is GameObject:
		for tie in ["made_by", "put_by"]:
			if (p["old"] as GameObject).marks.has(tie):
				ghost.marks[tie] = (p["old"] as GameObject).marks[tie]
	## ("whenever a modified creature you control dies": what it was doing and wearing as it left, CR 603.10a)
	if lki.has("situation"):
		ghost.marks["lki_situation"] = lki["situation"]
		ghost.tapped = bool((lki["situation"] as Dictionary).get("tapped", false))
		ghost.suspected = bool((lki["situation"] as Dictionary).get("suspected", false))
	ghost.is_commander = now != null and now.is_commander
	if lki.has("now"):
		ghost.marks["lki_now"] = lki["now"]
		ghost.color_override = lki["colors"]
	return ghost


func _battlefield(engine: RulesEngine) -> Array:
	var out: Array = []
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return out
	var later := _came_later(engine)
	for oid in bf.sources():
		var o: GameObject = engine.state.objects.get(oid)
		if o != null and o.definition is CardDefinition and not later.has(oid):
			out.append(o)
	out.append_array(gone_by_now(engine))
	out.append_array(_graveyard_listeners(engine))
	return out


## The permanents that were there for the event being told but have left since: those that left later, and for something leaving the
## battlefield what left at the same time (Blood Artist sees every creature that is destroyed with it, CR 603.10a). Each as it was.
static func gone_by_now(engine: RulesEngine) -> Array:
	var now := engine.telling
	var out: Array = []
	if now == null or engine.happened.size() < 2:
		return out
	var left: bool = now.type == EngineEnums.EventType.ZONE_CHANGE and int(now.payload.get("from_zone", -1)) == EngineEnums.ZoneId.BATTLEFIELD
	var passed := false
	var came := {}
	for raw in engine.happened:
		var ev := raw as GameEvent
		if ev == now:
			passed = true
			continue
		if ev == null or ev.type != EngineEnums.EventType.ZONE_CHANGE:
			continue
		if passed and int(ev.payload.get("to_zone", -1)) == EngineEnums.ZoneId.BATTLEFIELD:
			came[int(ev.payload.get("to_id", 0))] = true
		if int(ev.payload.get("from_zone", -1)) != EngineEnums.ZoneId.BATTLEFIELD or not (ev.payload.get("old") is GameObject):
			continue
		var was: GameObject = ev.payload["old"]
		if (passed and not came.has(was.object_id)) or (not passed and left and ev.payload.has("group") and ev.payload["group"] == now.payload.get("group")):
			if was.definition is CardDefinition and not was.face_down:
				was.marks["as_left"] = ev.payload.get("lki", {})
				was.marks["had_abilities"] = (was.marks["as_left"] as Dictionary).get("abilities", [])
				out.append(was)
	return out


## What entered only after the event being told ("Destroy target creature. Return Blood Artist ..."): it didn't see it. What enters at the
## same time sees the others enter.
func _came_later(engine: RulesEngine) -> Dictionary:
	var now := engine.telling
	var out := {}
	if now == null or engine.happened.size() < 2:
		return out
	var entering: bool = now.type == EngineEnums.EventType.ZONE_CHANGE and int(now.payload.get("to_zone", -1)) == EngineEnums.ZoneId.BATTLEFIELD
	var passed := false
	for raw in engine.happened:
		var ev := raw as GameEvent
		if ev == now:
			passed = true
		elif passed and ev != null and ev.type == EngineEnums.EventType.ZONE_CHANGE and int(ev.payload.get("to_zone", -1)) == EngineEnums.ZoneId.BATTLEFIELD \
				and not (entering and (not ev.payload.has("group") or not now.payload.has("group") or ev.payload["group"] == now.payload["group"])):
			out[int(ev.payload.get("to_id", 0))] = true
	return out


## Cards in graveyards, exile and the command zone with a triggered ability that works there (CR 113.6k: "Landfall - Whenever a land you control
## enters, you may return ~ from your graveyard to the battlefield"; eminence: "if ~ is in the command zone or on the battlefield"). Looked up
## again only after something has moved.
var _gy_listeners: Array = []
var _gy_seen: int = -1


func _graveyard_listeners(engine: RulesEngine) -> Array:
	if engine.layers == null:
		return []
	if _gy_seen != engine.state.next_object_id:
		_gy_seen = engine.state.next_object_id
		_gy_listeners = []
		for p in engine.state.players:
			for place in [EngineEnums.ZoneId.GRAVEYARD, EngineEnums.ZoneId.EXILE, EngineEnums.ZoneId.COMMAND]:
				var pile: Zone = engine.state.zones.get_zone(place, p.player_id)
				for oid in (pile.object_ids if pile != null else []):
					var o: GameObject = engine.state.objects.get(oid)
					if o != null and not o.face_down and o.definition is CardDefinition and not _gy_listeners.has(o) and engine.layers.graveyard_trigger(o.definition as CardDefinition):
						_gy_listeners.append(o)
	return _gy_listeners.filter(func(g: GameObject) -> bool: return g.zone in [EngineEnums.ZoneId.GRAVEYARD, EngineEnums.ZoneId.EXILE, EngineEnums.ZoneId.COMMAND])


## Whether an ability works where its card is now: `trigger.zone` is GRAVEYARD, EXILE, COMMAND or COMMAND_TOO (there and on the battlefield);
## without it, only on the battlefield (or as the card left it, `leaving`).
func _works_here(src: GameObject, ab: Ability, leaving: bool) -> bool:
	match str(ab.trigger.get("zone", "")):
		"GRAVEYARD":
			return src.zone == EngineEnums.ZoneId.GRAVEYARD
		"EXILE":
			return src.zone == EngineEnums.ZoneId.EXILE
		"COMMAND":
			return src.zone == EngineEnums.ZoneId.COMMAND
		"COMMAND_TOO":
			return src.zone in [EngineEnums.ZoneId.COMMAND, EngineEnums.ZoneId.BATTLEFIELD]
		"GRAVEYARD_TOO":
			return src.zone in [EngineEnums.ZoneId.GRAVEYARD, EngineEnums.ZoneId.BATTLEFIELD]
	return leaving or (src.zone != EngineEnums.ZoneId.GRAVEYARD and not (src.zone in [EngineEnums.ZoneId.EXILE, EngineEnums.ZoneId.COMMAND] and _gy_listeners.has(src)))


## `as_self`: the event is about `src` itself, which has already left the battlefield ("when ~ dies", CR 603.10a).
func _triggered(engine: RulesEngine, src: GameObject, on: String, as_self: bool = false) -> Array:
	var out: Array = []
	## Quick reject: a card without a printed ability for this event, and that nothing gives one, has nothing to find.
	## Building its full ability list for every event and every permanent is what made late turns slow.
	if engine.layers != null and src != null and src.definition is CardDefinition and not src.marks.has("had_abilities") \
			and not engine.layers.trigger_ons(src.definition as CardDefinition).has(on) and not engine.layers.statics_give(engine.state, on) \
			and not engine.layers.effects_give(engine.state, src, on):
		return out
	for a in _abilities_of(engine, src):
		var ab := a as Ability
		## "Whenever ~ attacks or blocks": one ability listening to several events (`also_on`).
		if ab != null and ab.kind == &"TRIGGERED" and not ab.unparsed and (str(ab.trigger.get("on", "")) == on or (ab.trigger.get("also_on", []) as Array).has(on)):
			if not _works_here(src, ab, as_self or on in ["CYCLED_SELF", "PUT_INTO_GRAVEYARD", "DISCARDED_SELF"]):
				continue
			## ("As ~ transforms, ...": done as it happened, KeywordRules.does_at_once)
			if bool(ab.trigger.get("at_once", false)):
				continue
			out.append(ab)
	return out


func _abilities_of(engine: RulesEngine, src: GameObject) -> Array:
	## (one that has just left, gone_by_now: as it was)
	if src != null and src.marks.get("had_abilities") is Array:
		return src.marks["had_abilities"]
	if engine.layers != null:
		return engine.layers.abilities_for(engine.state, src)
	if src == null or not (src.definition is CardDefinition):
		return []
	var out: Array = []
	for a in (src.definition as CardDefinition).abilities:
		if a is Ability and not (a as Ability).granted:
			out.append(a)
	return out


static func _as_it_enters(ab: Ability) -> bool:
	if ab.effects.is_empty() or not (ab.effects[0] is AbilityEffect):
		return false
	var fx := ab.effects[0] as AbilityEffect
	return str(fx.kind) == "AS_ENTERS" and str(fx.params.get("what", "")) in ["devour", "tribute", "unleash"]


## An "enters with N counters" line (read as an ENTERS_BATTLEFIELD ability marked enters_with): its effects run now, off the
## stack (CR 614.1c), if its condition ("if it was kicked", "if you attacked this turn") holds.
func _apply_enters_with(engine: RulesEngine, source: GameObject, ab: Ability, ctx: Dictionary) -> void:
	if engine.executor == null or not _intervening_if(engine, source, ab.trigger, ctx):
		return
	var entry := StackEntry.new()
	entry.stack_id = -1
	entry.kind = StackEntry.Kind.TRIGGERED
	entry.source_id = source.object_id
	entry.controller_id = source.controller_id
	entry.ability_id = ab.ability_id
	entry.effects = ab.effects.duplicate()
	entry.ctx = ctx.duplicate()
	entry.ctx["x"] = source.x_paid
	engine.executor.resolve(engine, entry)


## ctx.mv: "that creature's mana value", should it be gone when the ability resolves.
func _with_mv(engine: RulesEngine, ctx: Dictionary) -> Dictionary:
	if not ctx.has("mv"):
		var about: GameObject = engine.state.objects.get(int(ctx.get("object_id", 0)))
		if about == null:
			about = ctx["was"] if ctx.get("was") is GameObject else engine.state.objects.get(int(ctx.get("new_id", 0)))
		if about != null:
			ctx["mv"] = RulesEngine.mana_value(about)
	return ctx


## Puts the trigger on the stack. There is no target picker for triggers yet: each slot is filled by
## TargetingManager.auto_pick (harmful at the opponent, helpful at you). A trigger whose required
## target has no legal choice is not put on the stack (CR 603.3d).
## `counted`: how often it triggers has been worked out already (trigger_count).
## Whether it's an ability of an attacking creature that triggered because it attacked.
static func on_attack(engine: RulesEngine, source: GameObject, ab: Ability, ctx: Dictionary) -> bool:
	if not str(ab.trigger.get("on", "")) in ["ATTACKS", "EV_ATTACK"] or not engine.state.combat is CombatState or not engine.is_creature_now(source) \
			or not (engine.state.combat as CombatState).attacker_ids.has(source.object_id):
		return false
	var about: Array = ctx.get("object_ids", [ctx.get("object_id", source.object_id)])
	return about.is_empty() or about.has(source.object_id)


func _put_trigger(engine: RulesEngine, source: GameObject, ab: Ability, ctx: Dictionary = {}, counted: bool = false) -> void:
	if ab.trigger.has("only_when") and not ctx.has("let"):
		if not AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.DuneEffects.MireEffects.LarkEffects.lets(engine, source, ab, ctx):
			return
		ctx = ctx.merged({"let": true})
		## ("... destroys a noncreature permanent you control, you may destroy target permanent that opponent controls")
		if (ab.trigger["only_when"] as Dictionary).has("foe_did"):
			ctx["player_id"] = int(ctx.get("by", -1))
	if not counted:
		var about: GameObject = engine.state.objects.get(int(ctx.get("object_id", 0)))
		if about == null and ctx.get("was") is GameObject:
			about = ctx["was"]
		for _i in trigger_count(engine, str(ab.trigger.get("on", "")), about, source, ctx):
			_put_trigger(engine, source, ab, ctx, true)
		return

	## "Unless it has a ... counter" gates: renown (once ever), undying / persist (checked on what it had).
	var unless := str(ab.trigger.get("unless_counter", ""))
	if unless != "":
		var had: Dictionary = ctx.get("counters", source.counters) if ab.trigger.get("on", "") == "DIES" else source.counters
		if int(had.get(unless, 0)) > 0:
			return
	if not _intervening_if(engine, source, ab.trigger, ctx):
		return
	## "..., if it had counters on it, ...": what it had as it left (last known information).
	if bool(ab.trigger.get("if_had_counters", false)):
		var had_any := false
		for cn in (ctx.get("counters", {}) as Dictionary).values():
			if int(cn) > 0:
				had_any = true
		if not had_any:
			return
	if bool(source.marks.get("watch_once", false)):
		if bool(source.marks.get("watch_used", false)):
			return
		source.marks["watch_used"] = true
	var entry := StackEntry.new()
	entry.stack_id = engine.state.next_stack_id
	entry.kind = StackEntry.Kind.TRIGGERED
	entry.object_id = 0
	entry.source_id = int(source.marks.get("watch_of", source.object_id))
	entry.controller_id = int(ab.watch.get("controller", source.controller_id))
	entry.ability_id = ab.ability_id
	entry.effects = ab.effects.duplicate()
	entry.ctx = _with_mv(engine, ctx.duplicate())
	## ("When you do, ..." knows what the ability before it knew, but its own targets are still to be chosen and checked, CR 603.12a, 608.2b)
	for spent in ["pick_slots", "pick_base", "picked_targets", "target_mvs", "targets_checked", "fizzled", "pick_failed", "new_targets", "still_if", "still_ok"]:
		entry.ctx.erase(spent)
	if bool(ab.trigger.get("intervening", false)) and ab.trigger.get("condition") is Dictionary:
		entry.ctx["still_if"] = ab.trigger["condition"]
	## "Whenever one or more creatures you control deal combat damage to a player": once for everything dealt at the same time.
	var waits: StackEntry = null
	if bool(ab.trigger.get("once_per_damage", false)):
		var hit := "%d to %d" % [engine.state.combat_damage_batch, int(ctx.get("defender", -1))]
		var sum_key := "dealt by %s" % str(ab.ability_id)
		var sum: Dictionary = source.marks.get(sum_key, {})
		if str(sum.get("hit", "")) != hit:
			sum = {"hit": hit, "amount": 0, "ids": []}
			source.marks[sum_key] = sum
		## ("you may return one of them to its owner's hand": all that did it)
		(sum["ids"] as Array).append(int(ctx.get("object_id", 0)))
		## ("mana value less than or equal to that damage": all of it)
		sum["amount"] = int(sum["amount"]) + int(ctx.get("amount", 0))
		entry.ctx.merge({"dealt": hit, "object_ids": (sum["ids"] as Array).duplicate(), "amount": int(sum["amount"])}, true)
		for se in (engine.state.stack as MagicStack).entries:
			var was := se as StackEntry
			if was.ability_id == str(ab.ability_id) and was.source_id == source.object_id and str(was.ctx.get("dealt", "")) == hit:
				was.ctx.merge({"object_ids": entry.ctx["object_ids"], "amount": entry.ctx["amount"]}, true)
				waits = was
		if waits != null and ab.targets.is_empty():
			return
	var outer_entry := engine.amount_entry
	engine.amount_entry = entry
	var settled := _choose_trigger_targets(engine, source, ab, entry)
	engine.amount_entry = outer_entry
	if waits != null:
		## ("target card with mana value equal to the damage dealt": chosen again for the whole of it)
		if settled:
			waits.targets = entry.targets
			waits.target_slots = entry.target_slots
			waits.ctx.erase("pick_slots")
			if entry.ctx.has("pick_slots"):
				waits.ctx["pick_slots"] = entry.ctx["pick_slots"]
		else:
			(engine.state.stack as MagicStack).remove_by_stack_id(waits.stack_id)
		return
	if not settled:
		return
	## "This ability triggers only once.": ever, for as long as it's this object
	var limit := str(ab.trigger.get("share", ab.ability_id))
	if bool(ab.trigger.get("only_once", false)) and source.trigger_turns.has(limit):
		return
	if bool(ab.trigger.get("once_per_turn", false)) or bool(ab.trigger.get("only_once", false)):
		if int(source.trigger_turns.get(limit, -1)) == engine.state.turn_number:
			return
		## ("You may ... Do this only once each turn.": it counts once they do it, AbilityExecutor.resolve)
		if bool(ab.trigger.get("if_done", false)):
			entry.ctx["if_done"] = limit
		else:
			source.trigger_turns[limit] = engine.state.turn_number
	engine.state.next_stack_id += 1
	(engine.state.stack as MagicStack).push(entry)
	engine.DiceEffects.faced(engine, entry)
	engine.state.log.append(EngineEnums.EventType.ABILITY_ACTIVATED, source.controller_id, {
		object_id = source.object_id,
		stack_id = entry.stack_id,
		trigger = true,
	})
	## "Whenever a permanent entering causes a triggered ability to trigger" (Strict Proctor)
	if _enter_names.is_empty():
		_enter_names = OracleIr.new()._trigger_event_names("entering")
	if _enter_names.has(str(ab.trigger.get("on", ""))):
		Events.tell(engine, "EV_ENTER_TRIGGER", {"player": entry.controller_id, "objs": [source], "ctx": {"spell_stack_id": entry.stack_id, "object_id": source.object_id}})
	## "Whenever a creature you control attacking causes a triggered ability of that creature to trigger" (Firebender Ascension)
	if on_attack(engine, source, ab, ctx):
		Events.did(engine, source.controller_id, "attack_trigger", {"objs": [source], "ctx": {"spell_stack_id": entry.stack_id, "object_id": source.object_id}})
	## CR 700.13: a trigger put on the stack with a target an opponent has is a crime too. (A trigger whose controller chooses
	## the targets as it resolves isn't counted here: see CLAUDE.md, CR 603.3d.)
	## (a crime trigger targeting an opponent doesn't set itself off again here: the once-each-turn printed on most of them is the
	## real limit, and an unlimited loop would never end)
	if entry.targets.any(func(t) -> bool: return int(t) != TargetingManager.NO_TARGET):
		check_crime(engine, entry.controller_id, entry.targets, str(ab.trigger.get("on", "")) == "CRIME" or not on_crime_watch(engine))


## Fills the target slots of a trigger going on the stack; false when a required one has nothing legal (CR 603.3d).
func _choose_trigger_targets(engine: RulesEngine, source: GameObject, ab: Ability, entry: StackEntry) -> bool:
	engine.picks_for_trigger = true
	var done := _choose_targets_of(engine, source, ab, entry, TargetingManager.effects_hostile(ab.effects))
	engine.picks_for_trigger = false
	return done


func _choose_targets_of(engine: RulesEngine, source: GameObject, ab: Ability, entry: StackEntry, hostile: bool) -> bool:
	for slot in TargetingManager.TargetGroups.open(ab.targets, func(n: Variant) -> int: return engine.executor._value(engine, entry, source, n), source.kicked):
		slot = TargetingManager.TargetGroups.where_any(engine, slot, source.object_id)
		if not (slot is Dictionary) or engine.targeting == null:
			continue
		## "... target opponent chosen at random"
		if bool((slot as Dictionary).get("random", false)):
			var luck := engine.random_target(slot, source.object_id, entry.targets)
			if luck == TargetingManager.NO_TARGET and not bool((slot as Dictionary).get("optional", false)):
				return false
			entry.targets.append(luck)
			entry.target_slots.append(slot)
			continue
		## A person chooses their own trigger targets when there is a real choice (more than one legal target, or the
		## "you may" kind): that is asked when the trigger resolves (AbilityExecutor.pick_trigger_targets).
		## ("... target creature of defending player's choice")
		var foe: int = engine.picker_of(slot, entry.controller_id, entry.ctx)
		if engine.interactive_seats.has(entry.controller_id if foe < 0 else foe):
			var legal: Array = engine.targeting.legal_ids(engine, slot, source.object_id)
			if legal.size() > 1 or (legal.size() == 1 and bool((slot as Dictionary).get("optional", false))):
				var pend: Array = entry.ctx.get("pick_slots", [])
				## (its place in the list is kept: the slots around it may be filled already)
				pend.append({"slot": slot, "at": entry.targets.size()})
				entry.ctx["pick_slots"] = pend
				entry.targets.append(TargetingManager.NO_TARGET)
				entry.target_slots.append(slot)
				continue
		var tid := engine.targeting.auto_pick(engine, slot, source.object_id, entry.controller_id if foe < 0 else foe,
			TargetingManager.slot_hostile(slot, hostile), entry.targets)
		if tid < 0 and not bool((slot as Dictionary).get("optional", false)):
			return false
		entry.targets.append(tid)
		entry.target_slots.append(slot)
		## "any number of target creatures": as many as help
		while tid >= 0 and bool((slot as Dictionary).get("any_number", false)):
			tid = engine.targeting.auto_pick(engine, slot, source.object_id, entry.controller_id, TargetingManager.slot_hostile(slot, hostile), entry.targets)
			if tid >= 0:
				entry.targets.append(tid)
				entry.target_slots.append(slot)
	return true


## Whether anything on the battlefield cares about crimes (a cheap check before working one out).
func on_crime_watch(engine: RulesEngine) -> bool:
	for o in _battlefield(engine):
		if (o.definition as CardDefinition).oracle_text.contains("commit a crime"):
			return true
	return false


## "Nontoken creatures you control have riot.", "Other Spiders you control have riot."
const RIOT_FOR := "(?im)^(other )?(nontoken )?([a-z]+) you control have riot\\b"


## How many times that creature has riot as it enters (CR 702.136b): its own, and what others give it.
func riots(engine: RulesEngine, obj: GameObject) -> int:
	if obj == null or obj.face_down or not (obj.definition is CardDefinition):
		return 0
	var out := RegEx.create_from_string("(?im)^riot\\b").search_all((obj.definition as CardDefinition).oracle_text).size() if engine.text_works(obj) else 0
	for o in _battlefield(engine):
		if o.controller_id != obj.controller_id or not (o.definition is CardDefinition) or not (o.definition as CardDefinition).oracle_text.contains(" have riot") or not engine.text_works(o):
			continue
		for m in RegEx.create_from_string(RIOT_FOR).search_all((o.definition as CardDefinition).oracle_text):
			var kind := SubtypeDb.canonical(m.get_string(3))
			if (m.get_string(1) == "" or o != obj) and (m.get_string(2) == "" or not obj.is_token) \
					and (m.get_string(3).to_lower() == "creatures" or (kind != "" and Query._matches(obj, o, {"subtype": kind}))):
				out += 1
	return out


## Riot (CR 702.136): "enters with your choice of a +1/+1 counter or haste". A creature spell's controller has chosen before it entered (mark `riot`,
## AbilityExecutor._resolve_once); for one that enters another way they choose now, before anything else happens.
func _riot_on_enter(engine: RulesEngine, obj: GameObject) -> void:
	if obj.marks.has("riot"):
		obj.marks.erase("riot")
		return
	if not engine.is_creature_now(obj):
		return
	for _i in riots(engine, obj):
		var fx := AbilityEffect.new()
		fx.kind = &"RIOT"
		fx.params = {}
		engine.put_synthetic(null, obj.controller_id, [fx], {"object_id": obj.object_id, "at_once": true, "back_to": engine.state.active_player_id}, obj.object_id)



## Intervening "if" clauses (CR 603.4) on a trigger: checked as it would go on the stack.
##   if_gift                  the gift was promised for this permanent (CR 702.174)
##   attack_power_min n       you attacked with creatures with total power n or more this combat (pack tactics)
##   if_controls_commander    you control your commander (lieutenant)
##   if_defender_most_life    it's attacking the player with the most life or tied (Scourge of the Throne)
func _intervening_if(engine: RulesEngine, source: GameObject, trig: Dictionary, ctx: Dictionary = {}) -> bool:
	if bool(trig.get("if_gift", false)) and not source.gift_promised:
		return false
	## "Whenever another creature enters, if its power is greater than ~'s, ...": numbers of what set it off (StatWords.cond)
	if trig.has("if_now"):
		var ask := StackEntry.new()
		ask.source_id = source.object_id
		ask.controller_id = source.controller_id
		ask.ctx = _with_mv(engine, ctx.duplicate())
		if not engine.executor._cond_holds(engine, ask, source, trig["if_now"]):
			return false
	if trig.has("attack_power_min"):
		var total := 0
		if engine.state.combat is CombatState:
			for aid in (engine.state.combat as CombatState).attacker_ids:
				var a: GameObject = engine.state.objects.get(int(aid))
				if a != null and a.controller_id == source.controller_id:
					total += engine.power_of(a)
		if total < int(trig["attack_power_min"]):
			return false
	## "Whenever you attack while creatures you control have total power 8 or greater" (all your creatures, not just the attackers)
	if trig.has("you_power_min"):
		var ytotal := 0
		for yc in _battlefield(engine):
			if yc.controller_id == source.controller_id and engine.is_creature_now(yc):
				ytotal += maxi(0, engine.power_of(yc))
		if ytotal < int(trig["you_power_min"]):
			return false
	if bool(trig.get("if_controls_commander", false)):
		var mine := false
		for cid in engine.state.players[source.controller_id].commander_ids:
			var c: GameObject = engine.state.objects.get(int(cid))
			if c != null and c.zone == EngineEnums.ZoneId.BATTLEFIELD and c.controller_id == source.controller_id:
				mine = true
		if not mine:
			return false
	if bool(trig.get("if_not_token", false)) and source.is_token:
		return false
	if bool(trig.get("if_harnessed", false)) and not bool(source.marks.get("harnessed", false)):
		return false
	if bool(trig.get("if_defender_most_life", false)) and not engine.executor.defender_has_most_life(engine, source):
		return false
	## Training (CR 702.149): it attacks along with a creature with greater power.
	if bool(trig.get("with_greater_power", false)):
		var bigger := false
		if engine.state.combat is CombatState:
			for aid2 in (engine.state.combat as CombatState).attacker_ids:
				var o2: GameObject = engine.state.objects.get(int(aid2))
				if o2 != null and o2.object_id != source.object_id and o2.controller_id == source.controller_id and engine.power_of(o2) > engine.power_of(source):
					bigger = true
		if not bigger:
			return false
	## Generic "if" conditions on a trigger (read by OracleIr): life gained this turn, monarch, more creatures ...
	## ("When ~ dies while its power is 4 or greater": as it was, not the card where it went, CR 603.10a)
	var as_it_was: GameObject = ctx["was"] if ctx.get("was") is GameObject and int(ctx.get("new_id", 0)) == source.object_id and trig.get("condition") is Dictionary \
		and (trig["condition"] as Dictionary).has("is") else source
	if trig.has("condition") and not engine.layers.condition_about(engine.state, as_it_was, trig["condition"], engine.state.objects.get(int(ctx.get("object_id", 0))), ctx):
		return false
	return true


## The spells `caster_id` cast this turn (each an Array of lower-case types).
func engine_ref_spells(_source: GameObject, caster_id: int) -> Array:
	var eng := _eng_ref
	if eng == null or caster_id < 0 or caster_id >= eng.state.players.size():
		return []
	return eng.state.players[caster_id].spells_this_turn


var _eng_ref: RulesEngine = null
## The spell being cast right now, for "that targets ~" (another trigger may already be above it on the stack).
var _spell_entry: StackEntry = null


## Things that happen as a permanent enters (not "when ~ enters" triggers of its own text):
##   gift: a promised gift on a permanent spell is given as it enters (CR 702.174b)
##   Sagas: a lore counter, or the chapter its controller picks for read ahead (CR 714.3a, 714.3d)
##   Probing Telepathy: a creature's own enter trigger is copied for an opponent who has it
func _on_permanent_entered(engine: RulesEngine, obj: GameObject, from_zone: int) -> void:
	## (the counters it entered with were put on it too, by its controller, CR 122.6a)
	for cn in obj.counters.keys():
		Events.counters_put(engine, obj, str(cn), int(obj.counters[cn]), obj.controller_id)
	if not (obj.definition is CardDefinition) or obj.face_down:
		return
	var def := obj.definition as CardDefinition
	if obj.gift_promised and from_zone == EngineEnums.ZoneId.STACK and def.kw().has("gift"):
		var gfx := AbilityEffect.new()
		gfx.kind = &"GIFT"
		gfx.params = {"kind": str(def.kw().gift)}
		engine.put_synthetic(obj, obj.controller_id, [gfx], {})
	if def.type_line.contains("Saga"):
		if def.kw().has("read_ahead"):
			var rfx := AbilityEffect.new()
			rfx.kind = &"READ_AHEAD"
			rfx.params = {"final": def.saga_final_chapter()}
			engine.put_synthetic(obj, obj.controller_id, [rfx], {})
		else:
			add_lore(engine, obj, 1)
	if engine.is_creature_now(obj):
		_probing_telepathy(engine, obj)


## Adds `n` lore counters to a Saga (or sets them, for read ahead) and triggers each chapter reached (CR 714.2c).
func add_lore(engine: RulesEngine, saga: GameObject, n: int, set_exact: bool = false) -> void:
	if saga == null or saga.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var before := int(saga.counters.get("lore", 0))
	var after := n if set_exact else before + n
	saga.counters["lore"] = after
	RulesEngine.Events.counters_put(engine, saga, "lore", after - before, saga.controller_id)
	var from_ch := after if set_exact else before + 1
	for ab in _triggered(engine, saga, "CHAPTER"):
		var chs: Array = ab.trigger.get("chapters", [])
		for c in range(from_ch, after + 1):
			if chs.has(c):
				var last: bool = saga.definition is CardDefinition and c == (saga.definition as CardDefinition).saga_final_chapter()
				_put_trigger(engine, saga, ab, {player_id = saga.controller_id, chapter = c}.merged({"final_mv": RulesEngine.mana_value(saga)} if last else {}))
				## "Whenever the final chapter ability of a Saga you control triggers, ..."
				if last:
					for w in _battlefield(engine):
						for fab in _triggered(engine, w, "FINAL_CHAPTER"):
							if (w as GameObject).controller_id == saga.controller_id:
								_put_trigger(engine, w, fab, {player_id = saga.controller_id, object_id = saga.object_id})


## "Whenever the final chapter ability of a Saga you control resolves, ..." (Narci, Fable Singer)
func final_chapter_done(engine: RulesEngine, chapter: StackEntry) -> void:
	for w in _battlefield(engine):
		if (w as GameObject).controller_id != chapter.controller_id:
			continue
		for ab in _triggered(engine, w, "FINAL_RESOLVED"):
			_put_trigger(engine, w, ab, {player_id = chapter.controller_id, object_id = chapter.source_id, mv = int(chapter.ctx["final_mv"])})


## Triggers about a player rather than an object: "whenever you win a clash".
## CR 700.13: a player commits a crime as they cast a spell, activate an ability or put a triggered ability on the stack that
## targets an opponent, anything an opponent controls, or a card in an opponent's graveyard. "Whenever you commit a crime" triggers
## once for that spell or ability.
func check_crime(engine: RulesEngine, pid: int, targets: Array, quiet: bool = false) -> void:
	if pid < 0 or targets.is_empty():
		return
	for raw in targets:
		var tid := int(raw)
		var tp := TargetingManager.decode_player(tid)
		var crime := false
		if tp >= 0:
			crime = tp != pid
		else:
			var obj: GameObject = engine.state.objects.get(tid)
			if obj != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
				crime = obj.controller_id != pid
			elif obj != null and obj.zone == EngineEnums.ZoneId.GRAVEYARD:
				crime = obj.owner_id != pid
			elif engine.state.stack is MagicStack:
				for e in (engine.state.stack as MagicStack).entries:
					if (e as StackEntry).stack_id == tid:
						crime = (e as StackEntry).controller_id != pid
		if crime:
			engine.state.players[pid].crime_turn = engine.state.turn_number
			if not quiet:
				fire_player_event(engine, "CRIME", pid, {})
				for seat in engine.state.players:
					if seat.player_id != pid and not seat.lost:
						fire_player_event(engine, "CRIME_OPP", seat.player_id, {"trigger_player": pid})
			return


func fire_player_event(engine: RulesEngine, on: String, pid: int, ctx: Dictionary = {}) -> void:
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, on):
			## ("Whenever an opponent scries": scope OPPONENT; everything else here is about its controller)
			if (src.controller_id != pid) != (str(ab.trigger.get("scope", "")) == "OPPONENT"):
				continue
			if bool(ab.trigger.get("creature", false)) and not bool(ctx.get("creature_tokens", true)):
				continue

			var c := ctx.duplicate()
			c["player_id"] = pid
			## "Whenever a creature deals damage to you, destroy it." (Dread): the damage's source must match; "it" is that source.
			var sf: Variant = ab.trigger.get("source_filter")
			if sf is Dictionary:
				var dsrc: GameObject = engine.state.objects.get(int(ctx.get("damage_source", 0)))
				if dsrc == null or not Query._matches(dsrc, src, sf as Dictionary) or not (not (sf as Dictionary).has("type") or str((sf as Dictionary)["type"]) != "creature" or engine.is_creature_now(dsrc)):
					continue
				c["object_id"] = dsrc.object_id
			_put_trigger(engine, src, ab, c)


## The same event watched by every permanent: "Whenever a player cycles a card" (who ANY) / "an opponent ..." (who OPPONENT).
func fire_any_player_event(engine: RulesEngine, on: String, pid: int, ctx: Dictionary = {}) -> void:
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, on):
			var who := str(ab.trigger.get("who", "ANY"))
			if (who == "OPPONENT" and src.controller_id == pid) or (who == "YOU" and src.controller_id != pid):
				continue
			## "you play a land from exile", "an opponent plays a nonbasic land"
			if ab.trigger.has("from") and int(ctx.get("played_from", -1)) != Query._zone_id(str(ab.trigger["from"])):
				continue
			if on == "LAND_PLAYED" and ab.trigger.get("filter") is Dictionary:
				var land: GameObject = engine.state.objects.get(int(ctx.get("object_id", 0)))
				if land == null or not Query._matches(land, src, ab.trigger["filter"]):
					continue
			var c := ctx.duplicate()
			c["player_id"] = pid
			_put_trigger(engine, src, ab, c)


## "When enchanted creature dies" for an Aura already put into the graveyard by state-based actions.
func _enchanted_died(engine: RulesEngine, dead_id: int, ctx: Dictionary) -> void:
	var gone := gone_by_now(engine)
	for pid in engine.state.players.size():
		var gy: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, pid)
		if gy == null:
			continue
		for gid in gy.object_ids.duplicate():
			var aura: GameObject = engine.state.objects.get(gid)
			if aura == null or aura.aura_host_left != dead_id or not (aura.definition is CardDefinition):
				continue
			## (it left together with it, and has seen it already)
			if gone.any(func(o: GameObject) -> bool: return o.object_id == aura.linked_from):
				continue
			for a in (aura.definition as CardDefinition).abilities:
				var ab := a as Ability
				if ab != null and ab.kind == &"TRIGGERED" and str(ab.trigger.get("on", "")) == "DIES" and str(ab.trigger.get("scope", "")) == "ENCHANTED":
					_put_trigger(engine, aura, ab, ctx)


## Probing Telepathy (Aboleth Spawn): "Whenever a creature entering under an opponent's control causes a triggered
## ability of that creature to trigger, you may copy that ability." The copy is yours; its targets are picked for you.
func _probing_telepathy(engine: RulesEngine, entered: GameObject) -> void:
	var own: Array = []
	for ab in _triggered(engine, entered, "ENTERS_BATTLEFIELD"):
		if str(ab.trigger.get("scope", "SELF")) == "SELF":
			own.append(ab)
	if own.is_empty():
		return
	for w in _battlefield(engine):
		if w.controller_id == entered.controller_id or not (w.definition is CardDefinition):
			continue
		if not (w.definition as CardDefinition).oracle_text.to_lower().contains("whenever a creature entering under an opponent's control causes a triggered ability of that creature to trigger"):
			continue
		for ab2 in own:
			var ghost := GameObject.new()
			ghost.object_id = entered.object_id
			ghost.definition = entered.definition
			ghost.controller_id = w.controller_id
			ghost.owner_id = w.controller_id
			ghost.zone = EngineEnums.ZoneId.BATTLEFIELD
			if _intervening_if(engine, entered, (ab2 as Ability).trigger):
				_put_trigger_as(engine, ghost, ab2 as Ability, w.controller_id)


func _put_trigger_as(engine: RulesEngine, ghost: GameObject, ab: Ability, controller: int) -> void:
	var entry := StackEntry.new()
	entry.stack_id = engine.state.next_stack_id
	entry.kind = StackEntry.Kind.TRIGGERED
	entry.source_id = ghost.object_id
	entry.controller_id = controller
	entry.ability_id = ab.ability_id
	entry.effects = ab.effects.duplicate()
	entry.ctx = {player_id = controller, copy = true}
	var hostile := TargetingManager.effects_hostile(ab.effects)
	for slot in TargetingManager.TargetGroups.open(ab.targets, func(n: Variant) -> int: return engine.executor._value(engine, entry, ghost, n)):
		slot = TargetingManager.TargetGroups.where_any(engine, slot, 0)
		if not (slot is Dictionary) or engine.targeting == null:
			continue
		engine.picks_for_trigger = true
		var tid := engine.targeting.auto_pick(engine, slot, 0, controller, TargetingManager.slot_hostile(slot, hostile), entry.targets)
		engine.picks_for_trigger = false
		if tid < 0 and not bool((slot as Dictionary).get("optional", false)):
			return
		entry.targets.append(tid)
	engine.state.next_stack_id += 1
	(engine.state.stack as MagicStack).push(entry)
	engine.state.log.append(EngineEnums.EventType.ABILITY_ACTIVATED, controller, {object_id = ghost.object_id, stack_id = entry.stack_id, trigger = true, copy = true})



## Once blockers are declared: "whenever this creature attacks and isn't blocked" (frenzy, CR 509.1h).
func _fire_unblocked(engine: RulesEngine) -> void:
	if not (engine.state.combat is CombatState):
		return
	var cs := engine.state.combat as CombatState
	if not cs.blocks_declared:
		return
	if cs.unblocked_told:
		return
	cs.unblocked_told = true
	## "Whenever one or more creatures an opponent controls attack you and aren't blocked, that player ..." (Coveted Jewel)
	for w in _battlefield(engine):
		for ab in _triggered(engine, w, "SOME_NOT_BLOCKED"):
			var free: Array = cs.attacker_ids.filter(func(aid0: Variant) -> bool:
				var hit: Variant = cs.blockers.get(aid0, [])
				return (not (hit is Array) or (hit as Array).is_empty()) and RulesEngine.AttackTargets.attacks(engine, int(aid0), w.controller_id))
			if not free.is_empty() and engine.state.active_player_id != w.controller_id:
				_put_trigger(engine, w, ab, {"player_id": engine.state.active_player_id, "object_id": int(free[0]), "object_ids": free})
	for aid in cs.attacker_ids:
		var b: Variant = cs.blockers.get(aid, [])
		var a: GameObject = engine.state.objects.get(int(aid))
		if a != null and a.zone == EngineEnums.ZoneId.BATTLEFIELD and (not (b is Array) or (b as Array).is_empty()):
			var c := _ctx_for(engine, a)
			RulesEngine.AttackTargets.tell(engine, c, a.object_id)
			_fire(engine, "NOT_BLOCKED", a, a, c)
			## ("When a legendary creature you control attacks and isn't blocked, if ~ is exiled, ...")
			for out_there in engine.state.zones.get_zone(EngineEnums.ZoneId.EXILE, a.controller_id).object_ids.duplicate():
				var card: GameObject = engine.state.objects.get(int(out_there))
				if card == null or card.face_down or not (card.definition is CardDefinition):
					continue
				for ab2 in (card.definition as CardDefinition).abilities:
					var waits := ab2 as Ability
					if waits != null and waits.kind == &"TRIGGERED" and str(waits.trigger.get("on", "")) == "NOT_BLOCKED" and str(waits.trigger.get("zone", "")) == "EXILE" \
							and Query._matches(a, card, waits.trigger.get("filter", {})):
						_put_trigger(engine, card, waits, c.duplicate())


## "Whenever ~ deals damage [to a player / an opponent / a creature]" (Spirit Link, Sabertooth Cobra, Spiritmonger): the source
## of any damage event. ctx.amount is how much, ctx.player_id / ctx.object_id who or what took it.
func _on_damage_dealt(engine: RulesEngine, p: Dictionary) -> void:
	_on_source_damage(engine, p)
	var amount := int(p.get("amount", 0))
	var src: GameObject = engine.state.objects.get(int(p.get("object_id", 0)))
	if amount <= 0 or src == null:
		return
	var to_player := int(p.get("to_player", -1)) if p.has("to_player") else -1
	var hit: GameObject = engine.state.objects.get(int(p.get("to_object", 0))) if p.has("to_object") else null
	var ctx := {amount = amount, source_id = src.object_id, combat = bool(p.get("combat", false))}
	if to_player >= 0:
		ctx["player_id"] = to_player
		ctx["defender"] = to_player
	if hit != null:
		ctx["object_id"] = hit.object_id
		ctx["player_id"] = hit.controller_id
	var watchers: Array = _battlefield(engine)
	if not watchers.has(src):
		watchers.append(src)
	for w in watchers:
		for ab in _triggered(engine, w, "DEALS_DAMAGE"):
			if not _scope_ok(engine, ab, w, src, w == src):
				continue
			var to := str(ab.trigger.get("to", "ANY"))
			var also: bool = hit != null and ab.trigger.has("or_to") and str(ab.trigger["or_to"]) == RulesEngine.AttackTargets.kind_of(engine, hit)
			if to == "PLAYER" and to_player < 0 and not also:
				continue
			if to == "OPPONENT" and (to_player < 0 or to_player == w.controller_id) and not also:
				continue
			if to == "CREATURE" and (hit == null or not engine.is_creature_now(hit)):
				continue
			if to in ["PLANESWALKER", "BATTLE"] and (hit == null or not Query._matches(hit, w, {"type": to.to_lower()})):
				continue
			if bool(ab.trigger.get("combat_only", false)) and not bool(ctx.combat):
				continue
			if bool(ab.trigger.get("noncombat_only", false)) and bool(ctx.combat):
				continue
			## "Whenever a Sliver deals damage, its controller gains that much life.": nobody is named as taking it, so "it" is the one dealing it
			var told := ctx.duplicate()
			if to == "ANY":
				told["object_id"] = src.object_id
				told["player_id"] = src.controller_id
			_put_trigger(engine, w, ab, told)


const DamageMods := preload("res://engine/replacement/damage_mods.gd")
const Events := preload("res://engine/triggers/events.gd")


## "Whenever a source you control deals noncombat damage to an opponent" / "Whenever an opponent is dealt noncombat damage": the trigger
## `SOURCE_DAMAGE` {from, to: as DamageMods, combat, min, exactly, together}. ctx: amount, source_controller, defender (the player dealt
## the damage), object_id (what was dealt it, or for a player what dealt it), player_id (that player, or whoever controls the permanent;
## with about: DEALER the dealer's controller).
## together SOURCE: once for all one source deals at the same time, PLAYER: once for all a player is dealt, ALL: once.
func _on_source_damage(engine: RulesEngine, p: Dictionary) -> void:
	var amount := int(p.get("amount", 0))
	if amount <= 0:
		return
	## (a spell that dealt it has left the stack by now: it's looked at as it was)
	var src: GameObject = engine.state.objects.get(int(p.get("object_id", 0)))
	if src == null and p.get("by") is GameObject:
		src = p["by"]
	if src == null:
		return
	var to_player := int(p.get("to_player", -1))
	var hit := _was_hurt(engine, p)
	if to_player < 0 and hit == null:
		return
	var combat := bool(p.get("combat", false))
	for w in _battlefield(engine):
		for ab in _triggered(engine, w, "SOURCE_DAMAGE"):
			var t: Dictionary = (ab as Ability).trigger
			if (t.has("combat") and bool(t["combat"]) != combat) or amount < int(t.get("min", 0)) or (t.has("exactly") and amount != int(t["exactly"])):
				continue
			## ("equal to that creature's toughness": what it was as the damage was dealt)
			if bool(t.get("as_toughness", false)) and (hit == null or amount != int(p.get("to_toughness", -1))):
				continue
			var also: bool = hit != null and t.has("or_to") and str(t["or_to"]) == RulesEngine.AttackTargets.kind_of(engine, hit)
			if (not also and not DamageMods._to_ok(engine, w, t["to"], hit, to_player)) or not DamageMods._from_ok(engine, w, t["from"], src):
				continue
			var ctx := {amount = amount, source_id = src.object_id, damage_source = src.object_id, source_controller = src.controller_id, combat = combat}
			ctx["object_id"] = hit.object_id if hit != null else src.object_id
			ctx["player_id"] = hit.controller_id if hit != null else to_player
			ctx["aims"] = p.get("aims", [])
			if to_player >= 0:
				ctx["defender"] = to_player
			if bool(t.get("to_its_owner", false)) and to_player != src.owner_id:
				continue
			if str(t.get("about", "")) == "DEALER":
				ctx["player_id"] = src.controller_id
			## ("that creature" is the one that dealt it)
			if str(t.get("object", "")) == "DEALER":
				ctx["object_id"] = src.object_id
				ctx["player_id"] = src.controller_id
			var with := str(t.get("together", ""))
			if with == "":
				_put_trigger(engine, w, ab, ctx)
				continue
			## (what a spell deals as it resolves counts as one, whatever happens in between)
			var part := "a"
			if with == "SOURCE":
				part = "s%d" % src.object_id
			elif with == "PLAYER":
				part = "p%d" % to_player
			## (once for the player and once for each permanent)
			elif with == "HIT":
				part = "p%d" % to_player if to_player >= 0 else "o%d" % hit.object_id
			var key := "dmg%d_%s_%s_%d" % [w.object_id, str(ab.ability_id), part, 0 if with == "SOURCE" and src.zone == EngineEnums.ZoneId.STACK else engine._zone_seq]
			for _i in trigger_count(engine, str(t.get("on", "")), src, w, ctx):
				_put_together(engine, w, ab, ctx.duplicate(), "%s_%d" % [key, _i])


## One trigger for everything that happens under the same key: the one already waiting counts the rest in ctx.amount.
func _put_together(engine: RulesEngine, w: GameObject, ab: Ability, ctx: Dictionary, key: String) -> void:
	if _batch_seen.has(key):
		if _batch_seen[key] is StackEntry:
			var waiting: StackEntry = _batch_seen[key]
			waiting.ctx["amount"] = int(waiting.ctx.get("amount", 0)) + int(ctx.get("amount", 0))
			(waiting.ctx.get_or_add("player_ids", [waiting.ctx.get("player_id", -1)]) as Array).append(ctx.get("player_id", -1))
			if waiting.ctx.has("object_ids"):
				(waiting.ctx["object_ids"] as Array).append_array(ctx.get("object_ids", [ctx.get("object_id", 0)]))
		return
	if not ctx.has("object_ids"):
		ctx["object_ids"] = [ctx.get("object_id", 0)]
	var before: int = engine.state.next_stack_id
	_put_trigger(engine, w, ab, ctx, true)
	var top: StackEntry = (engine.state.stack as MagicStack).top()
	_batch_seen[key] = top if engine.state.next_stack_id != before and top != null else true


## The permanent a damage event is about; one that has left since is read as it was.
func _was_hurt(engine: RulesEngine, p: Dictionary) -> GameObject:
	if not p.has("to_object"):
		return null
	var hurt: GameObject = engine.state.objects.get(int(p.get("to_object", 0)))
	if (hurt == null or hurt.zone != EngineEnums.ZoneId.BATTLEFIELD) and p.get("to_def") is CardDefinition:
		hurt = GameObject.new()
		hurt.object_id = int(p.get("to_object", 0))
		hurt.definition = p["to_def"]
		hurt.controller_id = int(p.get("to_controller", 0))
		hurt.owner_id = hurt.controller_id
		hurt.zone = EngineEnums.ZoneId.BATTLEFIELD
	return hurt if hurt != null and hurt.zone == EngineEnums.ZoneId.BATTLEFIELD else null


## Tapped / untapped since the last look ("Whenever ~ becomes tapped", "Whenever enchanted land becomes tapped").
func fire_tap_change(engine: RulesEngine, obj: GameObject, tapped: bool) -> void:
	var ctx := _ctx_for(engine, obj)
	var by := Events.acting(engine)
	ctx["doer"] = by if by >= 0 else obj.controller_id
	if tapped:
		ctx["attack_tap"] = obj.marks.has("attack_tap")
		var taps: Array = obj.marks.get("taps", [-1, 0])
		obj.marks["taps"] = [engine.state.turn_number, int(taps[1]) + 1 if int(taps[0]) == engine.state.turn_number else 1]
	obj.marks.erase("attack_tap")
	_fire(engine, "TAPPED" if tapped else "UNTAPPED", obj, obj, ctx)


## Triggers about one object that aren't zone changes: "when ~ becomes monstrous", "when ~ exploits a creature" ...
func fire_object_event(engine: RulesEngine, on: String, obj: GameObject, ctx: Dictionary) -> void:
	## ("Whenever a creature you control explores": the other permanents hear it too)
	_fire(engine, on, obj, obj, ctx)


## Expend: "Whenever you expend 4" triggers as the player spends their fourth total mana to cast spells this turn.
func on_expend(engine: RulesEngine, pid: int, spent: int) -> void:
	if pid < 0 or pid >= engine.state.players.size() or spent <= 0:
		return
	var p: PlayerState = engine.state.players[pid]
	var before := p.mana_spent_spells_turn
	p.mana_spent_spells_turn += spent
	for w in _battlefield(engine):
		if (w as GameObject).controller_id != pid:
			continue
		for ab in _triggered(engine, w, "EXPEND"):
			var n := int((ab as Ability).trigger.get("n", 0))
			if before < n and n <= p.mana_spent_spells_turn:
				_put_trigger(engine, w, ab, {player_id = pid})


## "When this Class becomes level N, ..." (CR 716): only the trigger for the level it just reached.
func fire_class_level(engine: RulesEngine, obj: GameObject, level: int) -> void:
	for ab in _triggered(engine, obj, "CLASS_LEVEL"):
		if int((ab as Ability).trigger.get("level", 0)) == level:
			_put_trigger(engine, obj, ab, {player_id = obj.controller_id, object_id = obj.object_id})


## "Whenever ~ becomes attached to a creature", "Whenever an Aura you control becomes attached to a creature you control", "Whenever ~ becomes
## unattached from a permanent". `scope` and `filter` are about what was attached, `vs_filter` about what it's on; with `host_self` that is the
## permanent whose ability it is ("Whenever an Aura becomes attached to ~"). "That creature" is what it's on.
func _on_attached(engine: RulesEngine, on: String, p: Dictionary) -> void:
	var att: GameObject = engine.state.objects.get(int(p.get("object_id", 0)))
	if att == null:
		att = engine.state.objects.get(int(p.get("now_id", 0)))
	if att == null:
		return
	var host_id := int(p.get("host", 0))
	var host: GameObject = engine.state.objects.get(host_id)
	var player := TargetingManager.decode_player(host_id)
	## "As ~ becomes attached to a creature, choose a color." (not a trigger: Sanctuary Blade)
	if on == "ATTACHED" and att.zone == EngineEnums.ZoneId.BATTLEFIELD and att.attached_to == host_id:
		engine.kw.does_at_once(att, "AS_WORN", {"object_id": host_id})
	var ctx := {object_id = host_id if player < 0 else 0, player_id = player if player >= 0 else (host.controller_id if host != null else -1),
		attached_id = att.object_id, attached_mv = (att.definition as CardDefinition).cmc if att.definition is CardDefinition else 0}
	var watchers := _battlefield(engine)
	if not watchers.has(att):
		watchers.append(att)
	for w in watchers:
		for ab in _triggered(engine, w, on, w == att):
			var t: Dictionary = ab.trigger
			if bool(t.get("host_self", false)):
				if (w as GameObject).object_id != host_id:
					continue
			elif str(t.get("scope", "SELF")) == "SELF" and w != att:
				continue
			elif str(t.get("scope", "SELF")) == "OTHER" and w == att:
				continue
			if t.get("filter") is Dictionary and not Query._matches(att, w, t["filter"]):
				continue
			if t.get("vs_filter") is Dictionary and (host == null or not Query._matches(host, w, t["vs_filter"])):
				continue
			for _i in trigger_count(engine, on, att, w, ctx):
				_put_trigger(engine, w, ab, ctx, true)


## Something a player did ("Whenever you foretell a card"): the triggers of that player's permanents.
func on_you(engine: RulesEngine, event: String, pid: int, obj: GameObject = null) -> void:
	for src in _battlefield(engine):
		if src.controller_id != pid:
			continue
		for ab in _triggered(engine, src, event):
			_put_trigger(engine, src, ab, {player_id = pid, object_id = obj.object_id if obj != null else 0})


## A permanent changed controller without leaving the battlefield: "When you lose control of ~, ..." is the last controller's trigger.
func on_control_changed(engine: RulesEngine, obj: GameObject, was: int, to: int) -> void:
	obj.controller_id = was
	for ab in _triggered(engine, obj, "CONTROL_LOST"):
		_put_trigger(engine, obj, ab, {player_id = was, object_id = obj.object_id})
	obj.controller_id = to
	for ab in _triggered(engine, obj, "CONTROL_GAINED"):
		_put_trigger(engine, obj, ab, {player_id = to, object_id = obj.object_id})
	## "Whenever an opponent gains control of a permanent from you, ..."
	for src in _battlefield(engine):
		if to != was and src.controller_id == was:
			for ab2 in _triggered(engine, src, "TAKEN_FROM_YOU"):
				_put_trigger(engine, src, ab2, {player_id = to, object_id = obj.object_id})


## "Whenever one or more nonland cards are milled": once for all the cards milled at the same time.
func on_milled(engine: RulesEngine, cards: Array) -> void:
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, "MILLED"):
			var who := str(ab.trigger.get("who", "ANY"))
			var hits := cards.filter(func(c) -> bool: return Query._matches(c, src, ab.trigger.get("filter", {}) as Dictionary) \
				and (who == "ANY" or ((c as GameObject).owner_id == src.controller_id) == (who == "YOU")))
			if hits.is_empty():
				continue
			if bool(ab.trigger.get("each", false)):
				for one in hits:
					_put_trigger(engine, src, ab, {player_id = (one as GameObject).owner_id, object_id = (one as GameObject).object_id, amount = 1})
			else:
				_put_trigger(engine, src, ab, {player_id = src.controller_id, amount = hits.size(), milled_cards = hits, milled = hits.map(func(h) -> int: return h.object_id)})


## "At the beginning of the declare attackers step on your next turn": once the attackers are known, or it's clear there are none.
func attack_step_begins(engine: RulesEngine) -> bool:
	var st := engine.state
	if not st.delayed.any(func(d: Variant) -> bool: return str((d as Dictionary).get("step", "")) == "DECLARE_ATTACKERS"):
		return false
	if not (st.combat is CombatState):
		st.combat = CombatState.new()
	var cs := st.combat as CombatState
	if cs.attacker_ids.is_empty():
		cs.defending_player_id = engine.next_opponent(st.active_player_id)
	var before := st.delayed.size()
	_fire_delayed(engine, "DECLARE_ATTACKERS", st.active_player_id)
	return st.delayed.size() < before


## Delayed effects whose step has come: "at the beginning of the next end step, sacrifice it". One that was made earlier in
## this same step waits for the next one; "your" steps wait for the controller's turn.
func _fire_delayed(engine: RulesEngine, step_name: String, active: int) -> void:
	var st := engine.state
	var keep: Array = []
	for raw in st.delayed:
		var d: Dictionary = raw
		## ("... at the beginning of the next main phase this turn")
		if bool(d.get("this_turn", false)) and int(d.get("turn", 0)) != st.turn_number:
			continue
		var due := (str(d.get("step", "")) == step_name or (str(d.get("step", "")) == "MAIN" and step_name in ["MAIN1", "MAIN2"])) \
			and (int(d.get("turn", 0)) < st.turn_number or (int(d.get("step_index", 0)) < int(st.step) and not bool(d.get("later_turn", false)))) \
			and (str(d.get("whose", "ANY")) != "YOURS" or active == int(d.get("controller", -1))) \
			and (str(d.get("whose", "ANY")) != "PLAYER" or active == int(d.get("whose_id", -1)))
		if not due:
			## (a rival pays what it owes on its own turn, while it can)
			if d.has("debt") and step_name == "END":
				AbilityExecutor.DipperEffects.MerlinEffects.settle_own(engine, int(d["debt"]))
			keep.append(d)
			continue
		## "... unless they pay {2} before that step": paid already, or it's too late now
		if d.has("debt") and not AbilityExecutor.DipperEffects.MerlinEffects.drop_debt(engine, int(d["debt"])):
			continue
		## A whole ability of its own (LATER): it remembers what the spell or ability that made it did.
		if d.get("effects") is Array:
			var late := engine.put_synthetic(null, int(d.get("controller", active)), d["effects"], d.get("ctx", {}), int(d.get("object_id", 0)))
			late.targets = (d.get("targets", []) as Array).duplicate()
			late.choices = (d.get("choices", {}) as Dictionary).duplicate()
			continue
		var fx := AbilityEffect.new()
		fx.kind = &"DELAYED_ACT"
		fx.params = {"action": str(d.get("action", "")), "object_id": int(d.get("object_id", 0))}
		engine.put_synthetic(null, int(d.get("controller", active)), [fx], {}, int(d.get("object_id", 0)))
	st.delayed = keep


## "Whenever an opponent activates an ability of an artifact, creature, or land" (Harsh Mentor): a non-mana ability was put
## on the stack by `activator`. The trigger's `types` (if any) limit which permanents count.
## `entry`: the ability on the stack, `used`: which one; `word`: a special action instead (outlast, ninjutsu ...).
func on_ability_activated(engine: RulesEngine, source: GameObject, activator: int, entry: StackEntry = null, used: Ability = null, word: String = "") -> void:
	if source == null or not (source.definition is CardDefinition):
		return
	if source.zone == EngineEnums.ZoneId.GRAVEYARD:
		engine.note_fact(activator, "yard_act")
	for by in _battlefield(engine):
		for act in _triggered(engine, by, "ABILITY_ACTIVATED"):
			if StackEffects.activation_fits(engine, by, act.trigger, source, activator, entry, used, word):
				var actx := {player_id = activator, object_id = source.object_id, removed = engine.loyalty_spent if used != null and used.restrictions.has("LOYALTY") else 0}
				if entry != null:
					actx["spell_stack_id"] = entry.stack_id
					engine.state.cast_entries[entry.stack_id] = entry
				_put_trigger(engine, by, act, actx)
	if word != "":
		return
	var tl := (source.definition as CardDefinition).type_line.to_lower()
	for src in _battlefield(engine):
		if src.controller_id == activator:
			continue
		for ab in _triggered(engine, src, "OPP_ACTIVATES"):
			var types: Array = ab.trigger.get("types", [])
			var hit := types.is_empty()
			for t in types:
				if tl.contains(str(t)):
					hit = true
			if hit:
				_put_trigger(engine, src, ab, {player_id = activator, object_id = source.object_id})


## A mana ability was activated (CR 605.3b: it doesn't use the stack, but it's an activated ability): "Whenever you activate an ability of an Elemental".
func on_mana_ability(engine: RulesEngine, source: GameObject, activator: int, used: Ability, made: int = 0) -> void:
	if source == null or not (source.definition is CardDefinition):
		return
	## "Whenever a mana ability of ~ resolves, put a number of +1/+1 counters on it equal to the amount of mana ~ produced."
	if source.zone == EngineEnums.ZoneId.BATTLEFIELD:
		for own in _triggered(engine, source, "MANA_RESOLVED"):
			_put_trigger(engine, source, own, {player_id = activator, object_id = source.object_id, amount = made})
	for by in _battlefield(engine):
		for act in _triggered(engine, by, "ABILITY_ACTIVATED"):
			if bool(act.trigger.get("mana_too", false)) and StackEffects.activation_fits(engine, by, act.trigger, source, activator, null, used, ""):
				_put_trigger(engine, by, act, {player_id = activator, object_id = source.object_id})


## State triggers ("When there are four or more page counters on ~, exile it" - Mazemind Tome): they trigger once each time the
## state becomes true, and again only after it has stopped being true.
func check_state(engine: RulesEngine) -> void:
	check_state_no_type(engine)
	## "When you control no artifacts, ...", "When there are no creatures on the battlefield, ...": any state the conditions know
	for src0 in _battlefield(engine):
		for ab0 in _triggered(engine, src0, "STATE_COND"):
			## (what is chosen or done as it enters comes first: Phylactery Lich puts its counter on)
			if not src0.marks.has("as_chosen") and not AbilityExecutor.as_enters(src0).is_empty():
				continue
			var key0 := "state_%s" % str(ab0.ability_id)
			var met0: bool = engine.layers.condition_met(engine.state, src0, ab0.trigger.get("state", {}))
			if met0 and not bool(src0.marks.get(key0, false)):
				src0.marks[key0] = true
				_put_trigger(engine, src0, ab0, {player_id = src0.controller_id})
			elif not met0:
				src0.marks.erase(key0)
	_check_counters_gone(engine)
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, "STATE_COUNTERS"):
			var key := "state_%s" % str(ab.ability_id)
			var met := int(src.counters.get(str(ab.trigger.get("counter", "")), 0)) >= int(ab.trigger.get("min", 1))
			if met and not bool(src.marks.get(key, false)):
				src.marks[key] = true
				_put_trigger(engine, src, ab, {player_id = src.controller_id})
			elif not met:
				src.marks.erase(key)


## "Whenever a +1/+1 counter is removed from ~" (one trigger for each), "one or more loyalty counters" (one, with how many), "When the last
## ore counter is removed from ~", and the same for a suspended card ("while it's exiled"). Whatever took them off, there are fewer now.
func _check_counters_gone(engine: RulesEngine) -> void:
	var watched: Array = _battlefield(engine).duplicate()
	for p in engine.state.players.size():
		for oid in (engine.state.zones.get_zone(EngineEnums.ZoneId.EXILE, p) as Zone).object_ids:
			var card: GameObject = engine.state.objects.get(oid)
			if card != null and (not card.counters.is_empty() or card.marks.has("counters_were")):
				watched.append(card)
	for src in watched:
		for ab in _triggered(engine, src, "COUNTERS_GONE"):
			if bool(ab.trigger.get("exiled", false)) != (src.zone == EngineEnums.ZoneId.EXILE):
				continue
			var what := str(ab.trigger.get("counter", ""))
			var were: Dictionary = (src.marks.get("counters_were", {}) as Dictionary).duplicate()
			var key := "%s %s" % [str(ab.ability_id), what]
			var now := int(src.counters.get(what, 0))
			var gone := int(were.get(key, now)) - now
			were[key] = now
			src.marks["counters_were"] = were
			if gone <= 0 or (bool(ab.trigger.get("last", false)) and now > 0):
				continue
			for i in (1 if ab.trigger.has("last") or ab.trigger.has("batch") else gone):
				_put_trigger(engine, src, ab, {player_id = src.controller_id, amount = gone})


## "When you control no Islands, sacrifice ~." (CR 603.8): a state trigger on the controller's permanents.
func check_state_no_type(engine: RulesEngine) -> void:
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, "STATE_NO_TYPE"):
			var key := "state_%s" % str(ab.ability_id)
			var want := str(ab.trigger.get("subtype", ""))
			var met := Query.count_objects(engine.state, src, {"controller": "SOURCE_CONTROLLER", "subtype": want}) == 0
			if met and not bool(src.marks.get(key, false)):
				src.marks[key] = true
				_put_trigger(engine, src, ab, {player_id = src.controller_id})
			elif not met:
				src.marks.erase(key)
