class_name TriggerManager
extends RefCounted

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
	## The spell on the stack, for "copy that spell" (CR 707.10).
	var cast_top: StackEntry = (engine.state.stack as MagicStack).top() if engine.state.stack is MagicStack else null
	if cast_top != null and cast_top.object_id == spell_obj.object_id:
		ctx["spell_stack_id"] = cast_top.stack_id
	## Spells cast this turn, by type ("your first noncreature spell each turn").
	if caster_id >= 0 and caster_id < engine.state.players.size():
		engine.state.players[caster_id].spells_this_turn.append(Array(spell_types))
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
		if not wmatch or not ctx.has("spell_stack_id"):
			continue
		engine.state.next_spell_copies.remove_at(wi)
		var cfx := AbilityEffect.new()
		cfx.kind = &"COPY_SPELL_N"
		cfx.params = {"n": int(wsc.get("times", 1))}
		engine.put_synthetic(null, caster_id, [cfx], ctx, int(wsc.get("source_id", 0)))
	## "When you cast this spell" (cascade): the spell's own abilities, while it is on the stack.
	spell_obj.controller_id = caster_id
	for own in _triggered(engine, spell_obj, "SPELL_CAST"):
		if bool(own.trigger.get("scope_self", false)):
			_put_trigger(engine, spell_obj, own, ctx)
	## Demonstrate (CR 702.144): "when you cast this spell, you may copy it ...".
	if def != null and def.kw().has("demonstrate"):
		var top: StackEntry = (engine.state.stack as MagicStack).top()
		var fx := AbilityEffect.new()
		fx.kind = &"DEMONSTRATE"
		fx.params = {}
		engine.put_synthetic(spell_obj, caster_id, [fx], {"spell_stack_id": top.stack_id if top != null else 0})
	_eng_ref = engine
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, "SPELL_CAST"):
			if _matches_spell_cast(ab, src, caster_id, spell_types, spell_obj):
				_put_trigger(engine, src, ab, ctx)
	_eng_ref = null
	## Prowess granted by an effect ("Creatures you control have prowess", CR 702.108): the same +1/+1 for each noncreature spell.
	if spell_types.has("noncreature"):
		for pw in _battlefield(engine):
			if pw.controller_id != caster_id or not engine.has_keyword(pw, "Prowess") or _prints_prowess(pw):
				continue
			var pfx := AbilityEffect.new()
			pfx.kind = &"PUMP"
			pfx.params = {"self": true, "power": 1, "toughness": 1, "duration": "END_OF_TURN"}
			engine.put_synthetic(pw, caster_id, [pfx], {player_id = caster_id})


## The permanent has a prowess ability of its own (printed or on a token), which triggers by itself.
func _prints_prowess(obj: GameObject) -> bool:
	if not (obj.definition is CardDefinition):
		return false
	for a in (obj.definition as CardDefinition).abilities:
		var ab := a as Ability
		if ab == null or ab.kind != &"TRIGGERED" or str(ab.trigger.get("on", "")) != "SPELL_CAST":
			continue
		var f: Variant = ab.trigger.get("filter", {})
		if not (f is Dictionary) or not ((f as Dictionary).get("types", []) as Array).has("noncreature"):
			continue
		for fx in ab.effects:
			if fx is AbilityEffect and (fx as AbilityEffect).kind == &"PUMP" and bool((fx as AbilityEffect).params.get("self", false)) \
					and str((fx as AbilityEffect).params.get("power", 0)) == "1" and str((fx as AbilityEffect).params.get("toughness", 0)) == "1":
				return true
	return false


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
	var ctrl := str(f.get("controller", "ANY"))
	if ctrl == "SOURCE_CONTROLLER" and source.controller_id != caster_id:
		return false
	## Heroic: "Whenever you cast a spell that targets ~": the spell on top of the stack has this permanent among its targets.
	if bool(f.get("targets_self", false)):
		var top_entry: StackEntry = ((_eng_ref.state.stack as MagicStack).top() if _eng_ref != null else null)
		if top_entry == null or not top_entry.targets.has(source.object_id):
			return false
	## "... from anywhere other than your hand" (Vega, Aerial Extortionist).
	if bool(f.get("not_from_hand", false)) and spell_obj.cast_from == EngineEnums.ZoneId.HAND:
		return false
	## "... from your graveyard" / "... from exile"
	if f.has("from_zone") and spell_obj.cast_from != (EngineEnums.ZoneId.EXILE if str(f["from_zone"]) == "EXILE" else EngineEnums.ZoneId.GRAVEYARD):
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
	## "a spell that targets a creature you control" (Mockingbird-style / heroic for the team).
	if f.get("targets_query") is Dictionary and _eng_ref != null:
		var te: StackEntry = (_eng_ref.state.stack as MagicStack).top()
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
	## "Whenever you cast your second spell each turn": the nth spell of any kind (spells_this_turn already includes this one).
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
	return true


## "When ~ enters": kept for callers that hand over one object.
func on_enter_battlefield(engine: RulesEngine, obj: GameObject) -> void:
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	_fire(engine, "ENTERS_BATTLEFIELD", obj, obj, _ctx_for(engine, obj))


func on_combat_damage_to_player(engine: RulesEngine, source: GameObject, defender_id: int, amount: int) -> void:
	if source == null or amount <= 0:
		return
	## CR 724.2: combat damage to the monarch makes the attacker's controller the monarch.
	if defender_id == engine.state.monarch_id and source.controller_id != defender_id:
		engine.state.monarch_id = source.controller_id
	var ctx := _ctx_for(engine, source)
	ctx["amount"] = amount
	ctx["defender"] = defender_id
	## "... deals combat damage to a player, that player discards a card": the player is the one who was dealt the damage (as for
	## non-combat damage in _on_damage_dealt), not the attacker's controller.
	ctx["player_id"] = defender_id
	_fire(engine, "COMBAT_DAMAGE_TO_PLAYER", source, source, ctx)
	## "Whenever one or more Dragons you control deal combat damage to an opponent" (Parapet Thrasher): once per damage step.
	for gw in _battlefield(engine):
		for gab in _triggered(engine, gw, "GROUP_COMBAT_DAMAGE_TO_OPPONENT"):
			if gw.controller_id == defender_id or source.controller_id != gw.controller_id:
				continue
			var gf: Variant = gab.trigger.get("filter", {})
			if gf is Dictionary and not Query._matches(source, gw, gf):
				continue
			var gkey := engine.state.turn_number * 100 + engine.state.step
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
	for ab in _triggered(engine, card, "CYCLED_SELF"):
		_put_trigger(engine, card, ab, {object_id = card.object_id, player_id = owner_id})


## "Whenever you discard a card": ctx.object_id is the discarded card (now in the graveyard, or in exile with madness).
func on_discarded(engine: RulesEngine, card: GameObject, owner_id: int) -> void:
	if card == null:
		return
	var ctx := {object_id = card.object_id, player_id = owner_id}
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, "DISCARDED"):
			var who := str(ab.trigger.get("who", "ANY"))
			if (who == "YOU" and src.controller_id != owner_id) or (who == "OPPONENT" and src.controller_id == owner_id):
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
					continue
				var bctx := ctx.duplicate()
				bctx["amount"] = 1
				_put_trigger(engine, src, ab, bctx)
				var btop: StackEntry = (engine.state.stack as MagicStack).top()
				_batch_seen[dkey] = btop if btop != null and btop.source_id == src.object_id else true
				continue
			_put_trigger(engine, src, ab, ctx)


## "Whenever a player / an opponent / you taps a land for mana": ctx.object_id is the land ("that land"), ctx.player_id who tapped it.
func on_tap_for_mana(engine: RulesEngine, land: GameObject, tapper: int) -> void:
	var ctx := {object_id = land.object_id, player_id = tapper}
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, "TAPPED_FOR_MANA"):
			var who := str(ab.trigger.get("who", "ANY"))
			if who == "OPPONENT" and src.controller_id == tapper:
				continue
			if who == "YOU" and src.controller_id != tapper:
				continue
			_put_trigger(engine, src, ab, ctx)


## "Whenever ~ deals combat damage to a creature": ctx.object_id is the creature that was damaged ("that creature").
func on_combat_damage_to_creature(engine: RulesEngine, source: GameObject, damaged: GameObject, amount: int) -> void:
	if source == null or damaged == null or amount <= 0:
		return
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
				fire_player_event(engine, "YOU_DAMAGED", int(p.get("to_player", -1)), {amount = int(p.get("amount", 0)),
					damage_source = int(p.get("object_id", 0)), source_controller = dmg_ctrl})
			if p.has("to_object") and int(p.get("amount", 0)) > 0:
				var hurt: GameObject = engine.state.objects.get(int(p.get("to_object", 0)))
				## "Whenever ~ is dealt damage" triggers as the damage is dealt (CR 603.2), even if that damage then destroys it:
				## a creature already gone is read as it was (last known information from the event).
				if (hurt == null or hurt.zone != EngineEnums.ZoneId.BATTLEFIELD) and p.get("to_def") is CardDefinition:
					hurt = GameObject.new()
					hurt.object_id = int(p.get("to_object", 0))
					hurt.definition = p["to_def"]
					hurt.controller_id = int(p.get("to_controller", 0))
					hurt.owner_id = hurt.controller_id
					hurt.zone = EngineEnums.ZoneId.BATTLEFIELD
				if hurt != null and hurt.zone == EngineEnums.ZoneId.BATTLEFIELD:
					var ctx := _ctx_for(engine, hurt)
					ctx["amount"] = int(p.get("amount", 0))
					ctx["damage_source"] = int(p.get("object_id", 0))
					ctx["source_controller"] = dmg_ctrl
					ctx["combat"] = bool(p.get("combat", false))
					_fire(engine, "DAMAGED", hurt, hurt, ctx)
		EngineEnums.EventType.DRAW:
			_on_draw(engine, e.player_id, int(p.get("nth", 0)))
		EngineEnums.EventType.LIFE_CHANGE:
			_tally_life(engine, int(p.get("to_player", e.player_id)), int(p.get("amount", 0)), bool(p.get("gain", false)))
			if bool(p.get("gain", false)):
				_on_life_gained(engine, int(p.get("to_player", e.player_id)), int(p.get("amount", 0)))


func _on_zone_change(engine: RulesEngine, p: Dictionary) -> void:
	var from_z := int(p.get("from_zone", -1))
	var to_z := int(p.get("to_zone", -1))
	## "When ~ is put into a graveyard from anywhere" (Worldspine Wurm, Dread): the card itself, now in the graveyard.
	if to_z == EngineEnums.ZoneId.GRAVEYARD:
		var landed: GameObject = engine.state.objects.get(int(p.get("to_id", 0)))
		if landed != null and landed.zone == EngineEnums.ZoneId.GRAVEYARD:
			for gab in _triggered(engine, landed, "PUT_INTO_GRAVEYARD"):
				_put_trigger(engine, landed, gab, {object_id = landed.object_id, player_id = landed.owner_id})
	## Syr Konrad: a card reaches a graveyard from anywhere but the battlefield, or leaves its owner's graveyard.
	if to_z == EngineEnums.ZoneId.GRAVEYARD and from_z != EngineEnums.ZoneId.BATTLEFIELD and from_z != -1:
		_graveyard_watch(engine, "CARD_TO_GRAVEYARD", int(p.get("to_id", 0)))
	## "Whenever a land card is put into your graveyard from anywhere" (Skola Grovedancer): any zone, the battlefield too; cards
	## only (a token isn't a card).
	if to_z == EngineEnums.ZoneId.GRAVEYARD and from_z != -1 and not bool(p.get("was_token", false)):
		_graveyard_watch(engine, "CARD_TO_GY_ANY", int(p.get("to_id", 0)), from_z)
	if from_z == EngineEnums.ZoneId.GRAVEYARD and to_z != EngineEnums.ZoneId.GRAVEYARD:
		_graveyard_watch(engine, "LEAVES_GRAVEYARD", int(p.get("to_id", 0)))
	if to_z == EngineEnums.ZoneId.BATTLEFIELD:
		var obj: GameObject = engine.state.objects.get(int(p.get("to_id", 0)))
		if obj != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
			_fire(engine, "ENTERS_BATTLEFIELD", obj, obj, _ctx_for(engine, obj))
			_on_permanent_entered(engine, obj, from_z)
	if from_z == EngineEnums.ZoneId.BATTLEFIELD and to_z != EngineEnums.ZoneId.BATTLEFIELD:
		## The permanent is gone, so it is read from what was recorded as it left (last known information).
		var ghost := GameObject.new()
		ghost.object_id = int(p.get("from_id", 0))
		ghost.definition = p.get("definition", null)
		ghost.controller_id = int(p.get("from_controller", 0))
		ghost.owner_id = ghost.controller_id
		ghost.is_token = bool(p.get("was_token", false))
		ghost.zone = EngineEnums.ZoneId.BATTLEFIELD
		if ghost.definition == null:
			return
		var self_obj: GameObject = engine.state.objects.get(int(p.get("to_id", 0)))
		if self_obj == null:
			self_obj = ghost
		var lki: Dictionary = p.get("lki", {})
		## (its counters as it left: "a creature you control with a +1/+1 counter on it dies")
		ghost.counters = (lki.get("counters", {}) as Dictionary).duplicate()
		## ("whenever a modified creature you control dies": what it was doing and wearing as it left, CR 603.10a)
		if lki.has("situation"):
			ghost.marks["lki_situation"] = lki["situation"]
		var ctx := {
			object_id = ghost.object_id,
			player_id = ghost.controller_id,
			power = int(lki.get("power", 0)),
			toughness = int(lki.get("toughness", 0)),
			counters = lki.get("counters", {}),
			damaged_by = lki.get("damaged_by", []),
			## the card where it went (CR 400.7: a new object), for "return that card to its owner's hand"
			new_id = int(p.get("to_id", 0)),
			was_token = bool(p.get("was_token", false)),
		}
		if to_z == EngineEnums.ZoneId.GRAVEYARD or to_z == EngineEnums.ZoneId.EXILE:
			_fire(engine, "DIES_OR_EXILED", ghost, self_obj, ctx)
		if to_z == EngineEnums.ZoneId.GRAVEYARD:
			_fire(engine, "DIES", ghost, self_obj, ctx)
			_enchanted_died(engine, ghost.object_id, ctx)
		## "Whenever you sacrifice a Food" / "Whenever a player sacrifices a permanent": the sacrificed permanent is in ctx.object_id.
		if bool(p.get("sacrificed", false)):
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
					_put_trigger(engine, src, sab, ctx)
			## "When you sacrifice ~" (Daemogoth Woe-Eater): the card's own trigger, from where it went (it left the battlefield).
			if self_obj != null:
				for own in _triggered(engine, self_obj, "SACRIFICED"):
					if bool(own.trigger.get("scope_self", false)):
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
			var f: Variant = ab.trigger.get("filter", {})
			if f is Dictionary and not (f as Dictionary).is_empty() and not Query._matches(card, src, f):
				continue
			## "Whenever one or more cards leave your graveyard": once per batch of events read together (CR 603.2c).
			if bool(ab.trigger.get("batch", false)):
				var bkey := "%d_%s_%d" % [src.object_id, str(ab.ability_id), engine._zone_seq]
				if _batch_seen.has(bkey):
					continue
				_batch_seen[bkey] = true
			_put_trigger(engine, src, ab, {object_id = card.object_id, player_id = card.owner_id})


func _on_attack(engine: RulesEngine, e: GameEvent) -> void:
	var attackers: Array = e.payload.get("attackers", [])
	for aid in attackers:
		var atk: GameObject = engine.state.objects.get(int(aid))
		if atk != null and atk.zone == EngineEnums.ZoneId.BATTLEFIELD:
			var actx := _ctx_for(engine, atk)
			actx["defender"] = engine.defender_of(atk.object_id)
			## (all the attackers, for "Whenever ~ and at least two other creatures attack": battalion)
			actx["attacker_ids"] = attackers.duplicate()
			_fire(engine, "ATTACKS", atk, atk, actx)
			if attackers.size() == 1:
				_fire(engine, "SELF_ATTACKS_ALONE", atk, atk, actx)
	if attackers.is_empty():
		return
	## Curses: "Whenever enchanted player is attacked" / "Whenever a player attacks enchanted player with one or more creatures"
	## (once per combat, however many creatures attack them).
	for curse in _battlefield(engine):
		var cursed := TargetingManager.decode_player(curse.attached_to)
		if cursed < 0:
			continue
		var hit := false
		for caid in attackers:
			if engine.defender_of(int(caid)) == cursed:
				hit = true
				break
		if not hit:
			continue
		for cab in _triggered(engine, curse, "ENCHANTED_PLAYER_ATTACKED"):
			_put_trigger(engine, curse, cab, {player_id = cursed, attacking_player = e.player_id})
	## "Whenever another player attacks with two or more creatures" (Firemane Commando): the attacker is the trigger's player.
	for opp_src in _battlefield(engine):
		if opp_src.controller_id == e.player_id:
			continue
		for opp_ab in _triggered(engine, opp_src, "OPP_ATTACKS"):
			if attackers.size() >= int(opp_ab.trigger.get("attackers_min", 1)):
				_put_trigger(engine, opp_src, opp_ab, {player_id = e.player_id})
	var first_attacker: GameObject = engine.state.objects.get(int(attackers[0]))
	for src in _battlefield(engine):
		if src.controller_id != e.player_id:
			continue
		for ab in _triggered(engine, src, "ATTACKS"):
			## "one or more Elves you control attack": only the attackers of that kind count.
			var counted := attackers.size()
			if ab.trigger.get("attacker_filter") is Dictionary:
				counted = 0
				for aid in attackers:
					var ao: GameObject = engine.state.objects.get(int(aid))
					if ao != null and Query._matches(ao, src, ab.trigger["attacker_filter"] as Dictionary):
						counted += 1
				if counted == 0:
					continue
			if str(ab.trigger.get("scope", "SELF")) == "YOU" and counted >= int(ab.trigger.get("attackers_min", 1)):
				## (creatures attacking cause it, so "triggers an additional time" statics about attacking apply: Isshin)
				for _i in trigger_count(engine, "YOU_ATTACK", first_attacker, src):
					_put_trigger(engine, src, ab, {player_id = e.player_id})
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
					_put_trigger(engine, src, ab2, {player_id = e.player_id, object_id = int(attackers[0])})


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
		_fire(engine, "BLOCKS", blocker, blocker, ctx)
	if attacker == null or attacker.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var key := "%d_%d" % [engine.state.turn_number, aid]
	if _blocked_seen.has(key):
		return
	_blocked_seen[key] = true
	var ids: Array = []
	if engine.state.combat is CombatState:
		ids = ((engine.state.combat as CombatState).blockers.get(aid, []) as Array).duplicate()
	var ctx2 := _ctx_for(engine, attacker)
	ctx2["blocker_ids"] = ids
	ctx2["blocker_count"] = ids.size()
	ctx2["defender"] = engine.defender_of(aid)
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
		_:
			return
	_fire_delayed(engine, step_name, active)
	## CR 724.3: the monarch draws a card at the beginning of their end step.
	if step_name == "END" and engine.state.monarch_id == active:
		engine.draw_card(active)
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, "BEGIN_STEP"):
			if str(ab.trigger.get("step", "")) != step_name:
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


## Life gained / lost this turn ("if you gained life this turn", "if an opponent lost life this turn", spectacle).
func _tally_life(engine: RulesEngine, pid: int, amount: int, gain: bool) -> void:
	if pid < 0 or pid >= engine.state.players.size() or amount <= 0:
		return
	if gain:
		engine.state.players[pid].life_gained_this_turn += amount
	else:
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
func _on_draw(engine: RulesEngine, drawer: int, nth: int = 0) -> void:
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, "DRAWS"):
			## "Whenever you draw your second card each turn" (Thopter Fabricator).
			if int(ab.trigger.get("nth", 0)) > 0 and int(ab.trigger.get("nth", 0)) != nth:
				continue
			var who := str(ab.trigger.get("who", "YOU"))
			if who == "YOU" and drawer != src.controller_id:
				continue
			if who == "OPPONENT" and drawer == src.controller_id:
				continue
			_put_trigger(engine, src, ab, {player_id = drawer})


func _on_life_gained(engine: RulesEngine, player_id: int, amount: int) -> void:
	if amount <= 0:
		return
	for src in _battlefield(engine):
		if src.controller_id != player_id:
			continue
		for ab in _triggered(engine, src, "LIFE_GAINED"):
			## "Whenever you gain life for the first time each turn" (Vanguard Seraph).
			if bool(ab.trigger.get("first_each_turn", false)) and engine.state.players[player_id].life_gained_this_turn != amount:
				continue
			_put_trigger(engine, src, ab, {player_id = player_id, amount = amount})


## `subject` is the object the event is about; `self_obj` is the object that carries the "this
## creature" abilities (the subject itself, or what it became after leaving the battlefield).
func _fire(engine: RulesEngine, on: String, subject: GameObject, self_obj: GameObject, ctx: Dictionary) -> void:
	var watchers: Array = []
	for o in _battlefield(engine):
		if self_obj == null or o.object_id != self_obj.object_id:
			watchers.append(o)
	if self_obj != null:
		watchers.append(self_obj)
	if on == "ENTERS_BATTLEFIELD" and subject != null and self_obj != null and subject.object_id == self_obj.object_id:
		_riot_on_enter(engine, subject)
	for w in watchers:
		var same: bool = self_obj != null and w.object_id == self_obj.object_id
		var tlist := _triggered(engine, w, on)
		## Leaves-the-battlefield triggers look back in time (CR 603.10a): abilities the permanent had as it left - granted ones
		## too ('gains "When this creature dies, ..." until end of turn') - belong to the old object, not the card in the graveyard.
		if same and subject != null and subject.object_id != w.object_id and on in ["DIES", "DIES_OR_EXILED"]:
			for gab in _triggered(engine, subject, on):
				if not tlist.has(gab):
					tlist.append(gab)
		for ab in tlist:
			## "~ enters with two +1/+1 counters on it" isn't a trigger: it's how the permanent enters (CR 614.1c), so it
			## happens at once (before a 0/0 would die), once, and trigger stoppers or Panharmonicon don't touch it.
			if on == "ENTERS_BATTLEFIELD" and bool(ab.trigger.get("enters_with", false)):
				if same:
					_apply_enters_with(engine, w, ab, ctx)
				continue
			if _scope_ok(engine, ab, w, subject, same):
				if _trigger_stopped(engine, on, subject, w):
					continue
				## "Whenever a creature dealt damage by ~ this turn dies" (Sengir Vampire): ~ damaged it this turn (last known).
				if bool(ab.trigger.get("damaged_by_self", false)) and not (ctx.get("damaged_by", []) as Array).has(w.object_id):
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
				## "Whenever a creature deals combat damage to you" (Hixus, Prison Warden): you are the damaged player.
				if bool(ab.trigger.get("to_you", false)) and int(ctx.get("defender", -1)) != w.controller_id:
					continue
				## "Whenever ~ blocks a creature with flying" (High-Rise Sawjack): the creature it blocks must match.
				var vs: Variant = ab.trigger.get("vs_filter")
				if vs is Dictionary and on == "BLOCKS":
					var other: GameObject = engine.state.objects.get(int(ctx.get("attacker_id", 0)))
					if other == null or not Query._matches(other, w, vs):
						continue
				for _i in trigger_count(engine, on, subject, w):
					_put_trigger(engine, w, ab, ctx)


## The permanents whose printed text can change how often things trigger (cheap pre-filter: most boards have none).
func _trigger_rule_sources(engine: RulesEngine, spec_key: String) -> Array:
	var out: Array = []
	for o in _battlefield(engine):
		var low := (o.definition as CardDefinition).oracle_text.to_lower()
		if not (low.contains("additional time") or low.contains("cause abilities") or low.contains("cause triggered abilities")):
			continue
		for a in _abilities_of(engine, o):
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and ab.static_spec.has(spec_key):
				out.append([o, ab.static_spec[spec_key]])
	return out


## CR 603.2d: how many times a triggered ability of `watcher` triggers for event `on` about `subject`: once, plus one for each
## "... causes a triggered ability of a permanent you control to trigger, that ability triggers an additional time" static
## (Panharmonicon, Yarok, Teysa Karlov, Drivnod, Isshin, Wayta, Elesh Norn) controlled by the watcher's controller.
func trigger_count(engine: RulesEngine, on: String, subject: GameObject, watcher: GameObject) -> int:
	var n := 1
	if watcher == null:
		return n
	for pair in _trigger_rule_sources(engine, "extra_trigger"):
		var src: GameObject = pair[0]
		var spec: Dictionary = pair[1]
		if src.controller_id != watcher.controller_id or not (spec.get("on", []) as Array).has(on):
			continue
		var sq: Variant = spec.get("subject", {})
		if subject != null and sq is Dictionary and not (sq as Dictionary).is_empty() and not Query._matches(subject, src, sq):
			continue
		n += 1
	return n


## "Creatures entering the battlefield don't cause abilities to trigger." (Torpor Orb, Hushbringer; Elesh Norn: only abilities
## of permanents its controller's opponents control). True when the event can't trigger `watcher`'s abilities.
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


func _ctx_for(engine: RulesEngine, obj: GameObject) -> Dictionary:
	return {
		object_id = obj.object_id,
		player_id = obj.controller_id,
		power = engine.power_of(obj),
		toughness = engine.toughness_of(obj),
	}


func _battlefield(engine: RulesEngine) -> Array:
	var out: Array = []
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return out
	for oid in bf.object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o != null and o.definition is CardDefinition:
			out.append(o)
	return out


func _triggered(engine: RulesEngine, src: GameObject, on: String) -> Array:
	var out: Array = []
	## Quick reject: with no continuous effects around (which could grant abilities), a card without a printed ability for this event
	## has nothing to find. Building its full ability list for every event and every permanent is what made late turns slow.
	if engine.layers != null and engine.state.effects.is_empty() and src != null and src.definition is CardDefinition \
			and not engine.layers.trigger_ons(src.definition as CardDefinition).has(on) and not engine.layers.any_ability_grants(engine.state):
		return out
	for a in _abilities_of(engine, src):
		var ab := a as Ability
		## "Whenever ~ attacks or blocks": one ability listening to several events (`also_on`).
		if ab != null and ab.kind == &"TRIGGERED" and not ab.unparsed and (str(ab.trigger.get("on", "")) == on or (ab.trigger.get("also_on", []) as Array).has(on)):
			out.append(ab)
	return out


func _abilities_of(engine: RulesEngine, src: GameObject) -> Array:
	if engine.layers != null:
		return engine.layers.abilities_for(engine.state, src)
	if src == null or not (src.definition is CardDefinition):
		return []
	var out: Array = []
	for a in (src.definition as CardDefinition).abilities:
		if a is Ability and not (a as Ability).granted:
			out.append(a)
	return out


## An "enters with N counters" line (read as an ENTERS_BATTLEFIELD ability marked enters_with): its effects run now, off the
## stack (CR 614.1c), if its condition ("if it was kicked", "if you attacked this turn") holds.
func _apply_enters_with(engine: RulesEngine, source: GameObject, ab: Ability, ctx: Dictionary) -> void:
	if engine.executor == null or not _intervening_if(engine, source, ab.trigger):
		return
	var entry := StackEntry.new()
	entry.stack_id = -1
	entry.kind = StackEntry.Kind.TRIGGERED
	entry.source_id = source.object_id
	entry.controller_id = source.controller_id
	entry.ability_id = ab.ability_id
	entry.effects = ab.effects.duplicate()
	entry.ctx = ctx.duplicate()
	engine.executor.resolve(engine, entry)


## Puts the trigger on the stack. There is no target picker for triggers yet: each slot is filled by
## TargetingManager.auto_pick (harmful at the opponent, helpful at you). A trigger whose required
## target has no legal choice is not put on the stack (CR 603.3d).
func _put_trigger(engine: RulesEngine, source: GameObject, ab: Ability, ctx: Dictionary = {}) -> void:
	## "Unless it has a ... counter" gates: renown (once ever), undying / persist (checked on what it had).
	var unless := str(ab.trigger.get("unless_counter", ""))
	if unless != "":
		var had: Dictionary = ctx.get("counters", source.counters) if ab.trigger.get("on", "") == "DIES" else source.counters
		if int(had.get(unless, 0)) > 0:
			return
	if not _intervening_if(engine, source, ab.trigger):
		return
	## "..., if it had counters on it, ...": what it had as it left (last known information).
	if bool(ab.trigger.get("if_had_counters", false)):
		var had_any := false
		for cn in (ctx.get("counters", {}) as Dictionary).values():
			if int(cn) > 0:
				had_any = true
		if not had_any:
			return
	var entry := StackEntry.new()
	entry.stack_id = engine.state.next_stack_id
	entry.kind = StackEntry.Kind.TRIGGERED
	entry.object_id = 0
	entry.source_id = source.object_id
	entry.controller_id = source.controller_id
	entry.ability_id = ab.ability_id
	entry.effects = ab.effects.duplicate()
	entry.ctx = ctx.duplicate()
	var hostile := TargetingManager.effects_hostile(ab.effects)
	for slot in ab.targets:
		if not (slot is Dictionary) or engine.targeting == null:
			continue
		## A person chooses their own trigger targets when there is a real choice (more than one legal target, or the
		## "you may" kind): that is asked when the trigger resolves (AbilityExecutor.pick_trigger_targets).
		if engine.interactive_seats.has(source.controller_id):
			var legal: Array = engine.targeting.legal_ids(engine, slot, source.object_id)
			if legal.size() > 1 or (legal.size() == 1 and bool((slot as Dictionary).get("optional", false))):
				var pend: Array = entry.ctx.get("pick_slots", [])
				pend.append(slot)
				entry.ctx["pick_slots"] = pend
				continue
		var tid := engine.targeting.auto_pick(engine, slot, source.object_id, source.controller_id,
			TargetingManager.slot_hostile(slot, hostile), entry.targets)
		if tid >= 0:
			entry.targets.append(tid)
		elif not bool((slot as Dictionary).get("optional", false)):
			return
	if bool(ab.trigger.get("once_per_turn", false)):
		if int(source.trigger_turns.get(str(ab.ability_id), -1)) == engine.state.turn_number:
			return
		source.trigger_turns[str(ab.ability_id)] = engine.state.turn_number
	engine.state.next_stack_id += 1
	(engine.state.stack as MagicStack).push(entry)
	engine.state.log.append(EngineEnums.EventType.ABILITY_ACTIVATED, source.controller_id, {
		object_id = source.object_id,
		stack_id = entry.stack_id,
		trigger = true,
	})
	## CR 700.13: a trigger put on the stack with a target an opponent has is a crime too. (A trigger whose controller chooses
	## the targets as it resolves isn't counted here: see CLAUDE.md, CR 603.3d.)
	## (a crime trigger targeting an opponent doesn't set itself off again here: the once-each-turn printed on most of them is the
	## real limit, and an unlimited loop would never end)
	if not entry.targets.is_empty() and str(ab.trigger.get("on", "")) != "CRIME" and on_crime_watch(engine):
		check_crime(engine, entry.controller_id, entry.targets)


## Whether anything on the battlefield cares about crimes (a cheap check before working one out).
func on_crime_watch(engine: RulesEngine) -> bool:
	for o in _battlefield(engine):
		if (o.definition as CardDefinition).oracle_text.contains("commit a crime"):
			return true
	return false


## Riot (CR 702.136): "enters with your choice of a +1/+1 counter or haste", from the card or from a static
## "nontoken creatures you control have riot".
func _riot_on_enter(engine: RulesEngine, obj: GameObject) -> void:
	if not engine.is_creature_now(obj) or not (obj.definition is CardDefinition):
		return
	var def := obj.definition as CardDefinition
	var has_riot := RegEx.create_from_string("(?im)^riot\\b").search(def.oracle_text) != null
	if not has_riot and not obj.is_token:
		for o in _battlefield(engine):
			if o.controller_id == obj.controller_id and o.definition is CardDefinition \
					and (o.definition as CardDefinition).oracle_text.to_lower().contains("nontoken creatures you control have riot"):
				has_riot = true
				break
	if not has_riot:
		return
	var fx := AbilityEffect.new()
	fx.kind = &"RIOT"
	fx.params = {}
	engine.put_synthetic(null, obj.controller_id, [fx], {"object_id": obj.object_id}, obj.object_id)



## Intervening "if" clauses (CR 603.4) on a trigger: checked as it would go on the stack.
##   if_gift                  the gift was promised for this permanent (CR 702.174)
##   attack_power_min n       you attacked with creatures with total power n or more this combat (pack tactics)
##   if_controls_commander    you control your commander (lieutenant)
##   if_defender_most_life    it's attacking the player with the most life or tied (Scourge of the Throne)
func _intervening_if(engine: RulesEngine, source: GameObject, trig: Dictionary) -> bool:
	if bool(trig.get("if_gift", false)) and not source.gift_promised:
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
	if trig.has("condition") and not engine.layers.condition_met(engine.state, source, trig["condition"]):
		return false
	return true


## The spells `caster_id` cast this turn (each an Array of lower-case types).
func engine_ref_spells(_source: GameObject, caster_id: int) -> Array:
	var eng := _eng_ref
	if eng == null or caster_id < 0 or caster_id >= eng.state.players.size():
		return []
	return eng.state.players[caster_id].spells_this_turn


var _eng_ref: RulesEngine = null


## Things that happen as a permanent enters (not "when ~ enters" triggers of its own text):
##   gift: a promised gift on a permanent spell is given as it enters (CR 702.174b)
##   Sagas: a lore counter, or the chapter its controller picks for read ahead (CR 714.3a, 714.3d)
##   Probing Telepathy: a creature's own enter trigger is copied for an opponent who has it
func _on_permanent_entered(engine: RulesEngine, obj: GameObject, from_zone: int) -> void:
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
	var from_ch := after if set_exact else before + 1
	for ab in _triggered(engine, saga, "CHAPTER"):
		var chs: Array = ab.trigger.get("chapters", [])
		for c in range(from_ch, after + 1):
			if chs.has(c):
				_put_trigger(engine, saga, ab, {player_id = saga.controller_id, chapter = c})


## Triggers about a player rather than an object: "whenever you win a clash".
## CR 700.13: a player commits a crime as they cast a spell, activate an ability or put a triggered ability on the stack that
## targets an opponent, anything an opponent controls, or a card in an opponent's graveyard. "Whenever you commit a crime" triggers
## once for that spell or ability.
func check_crime(engine: RulesEngine, pid: int, targets: Array) -> void:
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
			fire_player_event(engine, "CRIME", pid, {})
			return


func fire_player_event(engine: RulesEngine, on: String, pid: int, ctx: Dictionary = {}) -> void:
	for src in _battlefield(engine):
		if src.controller_id != pid:
			continue
		for ab in _triggered(engine, src, on):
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
			var c := ctx.duplicate()
			c["player_id"] = pid
			_put_trigger(engine, src, ab, c)


## "When enchanted creature dies" for an Aura already put into the graveyard by state-based actions.
func _enchanted_died(engine: RulesEngine, dead_id: int, ctx: Dictionary) -> void:
	for pid in engine.state.players.size():
		var gy: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, pid)
		if gy == null:
			continue
		for gid in gy.object_ids.duplicate():
			var aura: GameObject = engine.state.objects.get(gid)
			if aura == null or aura.aura_host_left != dead_id or not (aura.definition is CardDefinition):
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
	for slot in ab.targets:
		if not (slot is Dictionary) or engine.targeting == null:
			continue
		var tid := engine.targeting.auto_pick(engine, slot, 0, controller, TargetingManager.slot_hostile(slot, hostile), entry.targets)
		if tid >= 0:
			entry.targets.append(tid)
		elif not bool((slot as Dictionary).get("optional", false)):
			return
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
	var key := "nb_%d" % engine.state.turn_number
	if _blocked_seen.has(key):
		return
	_blocked_seen[key] = true
	for aid in cs.attacker_ids:
		var b: Variant = cs.blockers.get(aid, [])
		var a: GameObject = engine.state.objects.get(int(aid))
		if a != null and a.zone == EngineEnums.ZoneId.BATTLEFIELD and (not (b is Array) or (b as Array).is_empty()):
			var c := _ctx_for(engine, a)
			c["defender"] = engine.defender_of(a.object_id)
			_fire(engine, "NOT_BLOCKED", a, a, c)


## "Whenever ~ deals damage [to a player / an opponent / a creature]" (Spirit Link, Sabertooth Cobra, Spiritmonger): the source
## of any damage event. ctx.amount is how much, ctx.player_id / ctx.object_id who or what took it.
func _on_damage_dealt(engine: RulesEngine, p: Dictionary) -> void:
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
			if to == "PLAYER" and to_player < 0:
				continue
			if to == "OPPONENT" and (to_player < 0 or to_player == w.controller_id):
				continue
			if to == "CREATURE" and (hit == null or not engine.is_creature_now(hit)):
				continue
			if bool(ab.trigger.get("combat_only", false)) and not bool(ctx.combat):
				continue
			if bool(ab.trigger.get("noncombat_only", false)) and bool(ctx.combat):
				continue
			_put_trigger(engine, w, ab, ctx.duplicate())


## Tapped / untapped since the last look ("Whenever ~ becomes tapped", "Whenever enchanted land becomes tapped").
func fire_tap_change(engine: RulesEngine, obj: GameObject, tapped: bool) -> void:
	_fire(engine, "TAPPED" if tapped else "UNTAPPED", obj, obj, _ctx_for(engine, obj))


## Triggers about one object that aren't zone changes: "when ~ becomes monstrous", "when ~ exploits a creature" ...
func fire_object_event(engine: RulesEngine, on: String, obj: GameObject, ctx: Dictionary) -> void:
	for ab in _triggered(engine, obj, on):
		_put_trigger(engine, obj, ab, ctx)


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


## Delayed effects whose step has come: "at the beginning of the next end step, sacrifice it". One that was made earlier in
## this same step waits for the next one; "your" steps wait for the controller's turn.
func _fire_delayed(engine: RulesEngine, step_name: String, active: int) -> void:
	var st := engine.state
	var keep: Array = []
	for raw in st.delayed:
		var d: Dictionary = raw
		var due := str(d.get("step", "")) == step_name \
			and (int(d.get("turn", 0)) < st.turn_number or int(d.get("step_index", 0)) < int(st.step)) \
			and (str(d.get("whose", "ANY")) != "YOURS" or active == int(d.get("controller", -1)))
		if not due:
			keep.append(d)
			continue
		var fx := AbilityEffect.new()
		fx.kind = &"DELAYED_ACT"
		fx.params = {"action": str(d.get("action", "")), "object_id": int(d.get("object_id", 0))}
		engine.put_synthetic(null, int(d.get("controller", active)), [fx], {}, int(d.get("object_id", 0)))
	st.delayed = keep


## "Whenever an opponent activates an ability of an artifact, creature, or land" (Harsh Mentor): a non-mana ability was put
## on the stack by `activator`. The trigger's `types` (if any) limit which permanents count.
func on_ability_activated(engine: RulesEngine, source: GameObject, activator: int) -> void:
	if source == null or not (source.definition is CardDefinition):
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


## State triggers ("When there are four or more page counters on ~, exile it" - Mazemind Tome): they trigger once each time the
## state becomes true, and again only after it has stopped being true.
func check_state(engine: RulesEngine) -> void:
	check_state_no_type(engine)
	for src in _battlefield(engine):
		for ab in _triggered(engine, src, "STATE_COUNTERS"):
			var key := "state_%s" % str(ab.ability_id)
			var met := int(src.counters.get(str(ab.trigger.get("counter", "")), 0)) >= int(ab.trigger.get("min", 1))
			if met and not bool(src.marks.get(key, false)):
				src.marks[key] = true
				_put_trigger(engine, src, ab, {player_id = src.controller_id})
			elif not met:
				src.marks.erase(key)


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
