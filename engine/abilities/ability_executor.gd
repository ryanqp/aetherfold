class_name AbilityExecutor
extends RefCounted

var tokens: TokenCatalog = TokenCatalog.new()


## Returns false when a player decision paused this object. The entry stays on the stack.
func resolve(engine: RulesEngine, entry: StackEntry) -> bool:
	if entry == null:
		return true
	if bool(entry.ctx.get("overload", false)):
		return _resolve_overload(engine, entry)
	return _resolve_once(engine, entry)


## Overload (CR 702.96b): "target" became "each", so the spell's effects run once for every object its target
## could have been, in turn. A decision pauses on the current object and picks up there.
func _resolve_overload(engine: RulesEngine, entry: StackEntry) -> bool:
	if not entry.ctx.has("ov_ids"):
		var spec: Dictionary = entry.ctx.get("ov_spec", {})
		var ids: Array = []
		if engine.targeting != null and not spec.is_empty():
			ids = engine.targeting.legal_ids(engine, spec, entry.object_id)
		entry.ctx["ov_ids"] = ids
		entry.ctx["ov_i"] = 0
	var all: Array = entry.ctx["ov_ids"]
	while int(entry.ctx["ov_i"]) < all.size():
		entry.targets = [all[int(entry.ctx["ov_i"])]]
		if not _resolve_once(engine, entry):
			return false
		entry.ctx["ov_i"] = int(entry.ctx["ov_i"]) + 1
		entry.cursor = 0
		entry.choices = {}
		entry.ctx.erase("target_mvs")
	return true


func _resolve_once(engine: RulesEngine, entry: StackEntry) -> bool:
	var source: GameObject = engine.state.objects.get(entry.source_id)
	if source == null:
		source = engine.state.objects.get(entry.object_id)
	## Targets a person still has to choose (see TriggerManager._put_trigger) are asked first.
	if entry.ctx.has("pick_slots") and not bool(entry.ctx.get("picked_targets", false)):
		if not _pick_trigger_targets(engine, entry, source):
			return false
		entry.ctx["picked_targets"] = true
	## Clone (CR 707.2, 614.1c): a person picks what their permanent spell enters as a copy of, or none; the bot's pick is made
	## as it enters (ZoneManager._enter_as_copy).
	if entry.kind == StackEntry.Kind.SPELL and not bool(entry.ctx.get("copy_asked", false)):
		var cso: GameObject = engine.state.objects.get(entry.object_id)
		var cspec := ZoneManager.enter_copy_spec(cso.definition as CardDefinition) if cso != null and cso.definition is CardDefinition else {}
		if not cspec.is_empty():
			var copts: Array = []
			for cand in engine.state.zones.copy_candidates(engine.state, cso, cspec):
				copts.append({"value": (cand as GameObject).object_id, "label": _name_of(engine, (cand as GameObject).object_id)})
			var cans := _ask(engine, entry, entry.controller_id, "enter_copy", "Have %s enter as a copy of a permanent?" % _name_of(engine, cso.object_id), copts, true)
			if cans.s == "paused":
				return false
			if cans.s == "picked":
				cso.marks["enter_copy_of"] = int(cans.value)
			elif cans.s == "declined":
				cso.marks["enter_copy_of"] = 0
			entry.ctx["copy_asked"] = true
	## "As ~ enters, choose a player / an opponent" (True-Name Nemesis): a person picks as the spell resolves when there's a choice.
	if entry.kind == StackEntry.Kind.SPELL and not bool(entry.ctx.get("player_asked", false)):
		var pso: GameObject = engine.state.objects.get(entry.object_id)
		var pspec := ZoneManager.choose_player_spec(pso.definition as CardDefinition) if pso != null and pso.definition is CardDefinition else {}
		if not pspec.is_empty():
			var popts: Array = []
			for pl in engine.state.players:
				if pl.lost or (bool(pspec.get("opponent", false)) and pl.player_id == entry.controller_id):
					continue
				popts.append({"value": pl.player_id, "label": str(pl.name)})
			if popts.size() > 1:
				var pans := _ask(engine, entry, entry.controller_id, "choose_player", "Choose a player for %s." % _name_of(engine, pso.object_id), popts)
				if pans.s == "paused":
					return false
				if pans.s == "picked":
					pso.marks["chosen_player_pick"] = int(pans.value)
			entry.ctx["player_asked"] = true
	## The targets' mana values as resolution begins, for "you gain life equal to its mana value" after it's destroyed
	## (last-known information, CR 608.2h).
	if not entry.ctx.has("target_mvs"):
		var mvs: Array = []
		for tid in entry.targets:
			var to: GameObject = engine.state.objects.get(int(tid))
			mvs.append((to.definition as CardDefinition).cmc if to != null and to.definition is CardDefinition else 0)
		entry.ctx["target_mvs"] = mvs
	while entry.cursor < entry.effects.size():
		var raw: Variant = entry.effects[entry.cursor]
		if not (raw is AbilityEffect):
			entry.cursor += 1
			continue
		var fx := raw as AbilityEffect
		var link := str(fx.params.get("if_link", ""))
		if link != "" and not bool(entry.choices.get(link, false)):
			entry.cursor += 1
			continue
		## "If it's an Angel, put two +1/+1 counters on it": the card just returned has the subtype.
		if fx.params.has("if_moved_subtype"):
			var mo: GameObject = engine.state.objects.get(int(entry.ctx.get("last_moved", 0)))
			if mo == null or not (mo.definition is CardDefinition) or not (mo.definition as CardDefinition).type_line.contains(str(fx.params["if_moved_subtype"])):
				entry.cursor += 1
				continue
		## "If X is 5 or more, destroy all other creatures."
		if fx.params.has("if_x_min") and int(entry.ctx.get("x", 0)) < int(fx.params["if_x_min"]):
			entry.cursor += 1
			continue
		## "... unless you pay {U}": this effect happens only when the payment was not made.
		var not_link := str(fx.params.get("if_not_link", ""))
		if not_link != "" and bool(entry.choices.get(not_link, false)):
			entry.cursor += 1
			continue
		## "If you didn't put a card into your hand this way, ...": only when the look took nothing.
		if bool(fx.params.get("if_look_none", false)) and int(entry.ctx.get("look_taken", 0)) > 0:
			entry.cursor += 1
			continue
		if str(fx.kind) == "MAY":
			var may_link := str(fx.params.get("link", ""))
			if not entry.choices.has(may_link):
				## A "you may <effect>" read from text (OracleIr._wrap_may): only a person is asked; the bot takes it.
				if bool(fx.params.get("people_only", false)) and not engine.interactive_seats.has(entry.controller_id):
					entry.choices[may_link] = true
					entry.cursor += 1
					continue
				_pause_yes_no(engine, entry, fx, may_link)
				return false
			entry.cursor += 1
			continue
		if str(fx.kind) == "CHOOSE":
			var choose_link := str(fx.params.get("link", "choice"))
			if not entry.choices.has(choose_link):
				_pause_choice(engine, entry, fx, choose_link)
				return false
			entry.cursor += 1
			continue
		## "If it was kicked", "if you cast it", "if <condition>" ... (see _late_gates_pass)
		if not _late_gates_pass(engine, entry, source, fx):
			entry.cursor += 1
			continue
		_apply(engine, entry, source, fx)
		## An effect that needs a player's pick leaves a decision open: wait, and run this effect again after.
		if engine.state.mode == EngineEnums.EngineMode.AWAITING_DECISION and engine.state.pending_decision is PlayerDecision \
				and (engine.state.pending_decision as PlayerDecision).stack_id == entry.stack_id:
			return false
		entry.cursor += 1
	return true


## Every gate of an effect that needs no question: the "if you did" links, X, kicker, cast, conditions, the target's color...
## (_modal runs a chosen mode's effects through this too.)
func gate_passes(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> bool:
	var link := str(fx.params.get("if_link", ""))
	if link != "" and not bool(entry.choices.get(link, false)):
		return false
	if fx.params.has("if_moved_subtype"):
		var mo: GameObject = engine.state.objects.get(int(entry.ctx.get("last_moved", 0)))
		if mo == null or not (mo.definition is CardDefinition) or not (mo.definition as CardDefinition).type_line.contains(str(fx.params["if_moved_subtype"])):
			return false
	if fx.params.has("if_x_min") and int(entry.ctx.get("x", 0)) < int(fx.params["if_x_min"]):
		return false
	var not_link := str(fx.params.get("if_not_link", ""))
	if not_link != "" and bool(entry.choices.get(not_link, false)):
		return false
	if bool(fx.params.get("if_look_none", false)) and int(entry.ctx.get("look_taken", 0)) > 0:
		return false
	return _late_gates_pass(engine, entry, source, fx)


## The gates checked after a MAY / CHOOSE step in the resolution loop (kicker, bloodthirst, cast, gift, conditions ...).
func _late_gates_pass(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> bool:
	## "If it was kicked" / "if an opponent was dealt damage this turn" gates (kicker, bloodthirst).
	if bool(fx.params.get("if_kicked", false)) and _kicked_count(entry, source) <= 0:
		return false
	if bool(fx.params.get("if_cast", false)) and (source == null or source.cast_from < 0):
		return false
	if bool(fx.params.get("if_cast_from_hand", false)) and (source == null or source.cast_from != EngineEnums.ZoneId.HAND):
		return false
	## "If that creature was a token, ..." (the creature the trigger is about, as it left)
	if bool(fx.params.get("if_trigger_token", false)) and not bool(entry.ctx.get("was_token", false)):
		return false
	if bool(fx.params.get("if_opp_damaged", false)) and not _opponent_damaged(engine, entry):
		return false
	if fx.params.has("if_exiled_creature") and bool(entry.ctx.get("exiled_creature", false)) != bool(fx.params["if_exiled_creature"]) \
			or fx.params.has("if_exiled_noncreature") and (not entry.ctx.has("exiled_creature") or bool(entry.ctx.get("exiled_creature", false)) == bool(fx.params["if_exiled_noncreature"])):
		return false
	if fx.params.has("if_trigger_subtype") and not _trigger_object_has_subtype(engine, entry, str(fx.params["if_trigger_subtype"])):
		return false
	## Gift (CR 702.174): "if the gift was promised".
	if bool(fx.params.get("if_gift", false)) and not (bool(entry.ctx.get("gift", false)) or (source != null and source.gift_promised)):
		return false
	## Dethrone (CR 702.105): the creature is attacking the player with the most life or tied for most.
	if bool(fx.params.get("if_defender_most_life", false)) and not defender_has_most_life(engine, source):
		return false
	## Generic condition (ability words, "if you control ...", "if it's your turn"): see LayerManager.condition_met.
	if fx.params.has("if_cond") and not engine.layers.condition_met(engine.state, source, fx.params["if_cond"] as Dictionary):
		return false
	## "Counter target spell if it's blue." / "Destroy target permanent if it's red." (Hydroblast, Pyroblast): any spell or
	## permanent can be targeted; the effect happens only if the target matches as it resolves.
	if fx.params.get("if_target_matches") is Dictionary and not _target_matches(engine, entry, source, fx.params["if_target_matches"] as Dictionary):
		return false
	## "Reveal the top card of your library. If it's a creature card, ..." (the card REVEAL_TOP showed)
	## (decided the first time it's asked: an earlier effect may have drawn the card, which makes it a new object, CR 400.7)
	if fx.params.get("if_revealed") is Dictionary:
		var rkey := "rv_ok:" + JSON.stringify(fx.params["if_revealed"])
		if not entry.ctx.has(rkey):
			var rv: GameObject = engine.state.objects.get(int(entry.ctx.get("revealed_id", 0)))
			entry.ctx[rkey] = rv != null and Query._matches(rv, source if source != null else rv, fx.params["if_revealed"] as Dictionary)
		if not bool(entry.ctx[rkey]):
			return false
	return true


## The if_target_matches gate: {target: slot, query, spell: the slot holds a spell's stack id}.
func _target_matches(engine: RulesEngine, entry: StackEntry, source: GameObject, gate: Dictionary) -> bool:
	var ti := int(gate.get("target", 0))
	if ti < 0 or ti >= entry.targets.size():
		return false
	var obj: GameObject = null
	if bool(gate.get("spell", false)) and engine.state.stack is MagicStack:
		for pending in (engine.state.stack as MagicStack).entries:
			if (pending as StackEntry).stack_id == int(entry.targets[ti]):
				obj = engine.state.objects.get((pending as StackEntry).object_id)
	else:
		obj = engine.state.objects.get(int(entry.targets[ti]))
	if obj == null:
		return false
	var hit := Query._matches(obj, source if source != null else obj, gate.get("query", {}) as Dictionary)
	## (negate: "deals 2 damage ... If that creature is white or blue, ~ deals 4 damage to it instead" - the first damage)
	return not hit if bool(gate.get("negate", false)) else hit


## True when `attacker` is attacking a player whose life total is the highest (ties count), CR 702.105a.
func defender_has_most_life(engine: RulesEngine, attacker: GameObject) -> bool:
	if attacker == null:
		return false
	var d := engine.defender_of(attacker.object_id)
	if d < 0 or d >= engine.state.players.size():
		return false
	var life := engine.state.players[d].life
	for p in engine.state.players:
		if not p.lost and p.life > life:
			return false
	return true


## "If a Dinosaur is dealt damage this way": the creature that set the trigger off has that subtype.
func _trigger_object_has_subtype(engine: RulesEngine, entry: StackEntry, subtype: String) -> bool:
	var o: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
	if o == null or o.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return false
	return Query._subtype_words((o.definition as CardDefinition).type_line if o.definition is CardDefinition else "").has(subtype) \
		or engine.has_keyword(o, "Changeling")


func _kicked_count(entry: StackEntry, source: GameObject) -> int:
	if entry.ctx.has("kicked"):
		return int(entry.ctx["kicked"])
	return source.kicked if source != null else 0


func _opponent_damaged(engine: RulesEngine, entry: StackEntry) -> bool:
	for p in engine.state.players:
		if p.player_id != entry.controller_id and p.damaged_this_turn:
			return true
	return false


func _apply(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	match str(fx.kind):
		## A sentence of the card the reader could not turn into an effect: the rest of the spell still happens.
		"NOTE_UNREAD":
			_note(engine, entry.controller_id, "Not coded yet: \"%s\" - apply it by hand." % str(fx.params.get("text", "")))
		"DRAW":
			var n := _value(engine, entry, source, fx.params.get("n", 1))
			for pid in _players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
				if not _draw_cards(engine, entry, int(pid), n):
					return
		"CREATE_TOKEN":
			_create_tokens(engine, entry, source, fx)
		"MOVE_ZONE":
			_move_zone(engine, entry, fx)
		"EXILE_UNTIL_LEAVES":
			_exile_until_leaves(engine, entry, source, fx)
		"COUNTER_SPELL":
			_counter_spell(engine, entry, fx)
		"ADD_MANA":
			var mana_text := str(fx.params.get("mana", ""))
			## "Add {R} for each tapped land your opponents control": one mana per match.
			if fx.params.get("per_query") is Dictionary:
				mana_text = mana_text.repeat(Query.count_objects(engine.state, source, fx.params["per_query"] as Dictionary))
			## "Add two mana of any one color.": the one color, that many times (none for X = 0).
			var same_n := _value(engine, entry, source, fx.params.get("same_times", 1))
			if same_n > 0 and mana_text != "":
				var produced := engine.resolve_mana(entry.controller_id, ManaCost.parse(mana_text))
				## "Spend this mana only to cast Dragon spells." (CR 106.6): the mana goes into the pool marked with what it may pay for.
				if fx.params.get("spend_only") is Dictionary:
					var rpool: ManaPool = engine.mana.pool(entry.controller_id)
					if rpool != null:
						rpool.spend_ok = engine.pool_spend_ok
						for _rx in same_n:
							rpool.add_restricted(produced, fx.params["spend_only"] as Dictionary, source.object_id if source != null else 0)
					return
				for _sx in same_n:
					engine.mana.add(entry.controller_id, produced)
				## "Until end of turn, you don't lose this mana as steps and phases end." (Colossal Plow; ManaManager.on_step_end)
				if bool(fx.params.get("keep_turn", false)):
					var kept: Dictionary = engine.state.turn_mana.get(entry.controller_id, {})
					for ck in ["w", "u", "b", "r", "g", "colorless"]:
						var add_n := int(produced.get(ck)) * same_n + (int(produced.generic) * same_n if ck == "colorless" else 0)
						if add_n > 0:
							kept[ck] = int(kept.get(ck, 0)) + add_n
					engine.state.turn_mana[entry.controller_id] = kept
		"DEAL_DAMAGE":
			_deal_damage(engine, entry, source, fx)
		"DEAL_DAMAGE_EACH":
			_deal_damage_each(engine, entry, source, fx)
		"DAMAGE_DIVIDED":
			_damage_divided(engine, entry, source, fx)
		"LOSE_LIFE":
			_lose_life(engine, entry, fx)
		"TAP":
			_set_tapped(engine, entry, fx, true)
		"UNTAP":
			_set_tapped(engine, entry, fx, false)
		"UNTAP_EACH":
			for obj in _each(engine, entry, source, fx.params.get("query", {})):
				obj.tapped = false
		"UNTAP_CHOICE":
			_untap_choice(engine, entry, fx)
		"REORDER_TOP":
			_reorder_top(engine, entry, source, fx)
		"EXILE_IF_DIES":
			var edx := int(fx.params.get("target", 0))
			if edx >= 0 and edx < entry.targets.size():
				var edo: GameObject = engine.state.objects.get(int(entry.targets[edx]))
				if edo != null and edo.zone == EngineEnums.ZoneId.BATTLEFIELD:
					edo.marks["exile_if_dies_turn"] = engine.state.turn_number
		"EXTRA_TURN":
			## "Take an extra turn after this one" (CR 500.7): the most recent extra turn is taken first.
			## ("Target player takes an extra turn after this one.": that player)
			var et_pids: Array = [entry.controller_id] if not fx.params.has("who") else _players_for(engine, entry, str(fx.params["who"]))
			for et_pid in et_pids:
				for _t in int(fx.params.get("n", 1)):
					engine.state.extra_turns.insert(0, {"pid": int(et_pid), "lose": bool(fx.params.get("lose", false))})
		"COPY_EACH":
			## Rhys the Redeemed: "For each creature token you control, create a token that's a copy of that creature."
			for co in _each(engine, entry, source, fx.params.get("query", {})):
				var cdef: CardDefinition = (co as GameObject).definition as CardDefinition if (co as GameObject).definition is CardDefinition else null
				if cdef == null:
					continue
				var cobj: GameObject = engine.state.zones.create(entry.controller_id, EngineEnums.ZoneId.BATTLEFIELD, {definition = cdef, is_token = true, controller_id = entry.controller_id})
				if cobj != null:
					engine.state.log.append(EngineEnums.EventType.ZONE_CHANGE, entry.controller_id, {from_id = 0, to_id = cobj.object_id, from_zone = -1, to_zone = EngineEnums.ZoneId.BATTLEFIELD, linked_from = 0})
		"PILES":
			## Fact or Fiction: reveal the top N; an opponent splits them into two piles (the game balances them by card value); the
			## caster takes one pile into hand and the other goes to the graveyard (or the bottom).
			var pplayer := entry.controller_id
			var plib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pplayer)
			if plib == null or plib.object_ids.is_empty():
				return
			var ptop: Array = []
			for pi in mini(int(fx.params.get("n", 5)), plib.object_ids.size()):
				ptop.append(int(plib.object_ids[pi]))
			var worth := func(oid: int) -> int:
				var po: GameObject = engine.state.objects.get(oid)
				return ((po.definition as CardDefinition).cmc + 1) if po != null and po.definition is CardDefinition else 1
			var ordered := ptop.duplicate()
			ordered.sort_custom(func(x: int, y: int) -> bool: return worth.call(x) > worth.call(y))
			var pile_a: Array = []
			var pile_b: Array = []
			var va := 0
			var vb := 0
			for pid2 in ordered:
				if va <= vb:
					pile_a.append(pid2)
					va += int(worth.call(pid2))
				else:
					pile_b.append(pid2)
					vb += int(worth.call(pid2))
			var names_a: Array = []
			for oa in pile_a:
				names_a.append(_name_of(engine, int(oa)))
			var names_b: Array = []
			for ob in pile_b:
				names_b.append(_name_of(engine, int(ob)))
			var pans := _ask(engine, entry, pplayer, "piles", "Your opponent split the cards into two piles. Which pile goes to your hand?",
				[{"value": "A", "label": "Pile A: " + (", ".join(PackedStringArray(names_a)) if not names_a.is_empty() else "(empty)")},
				 {"value": "B", "label": "Pile B: " + (", ".join(PackedStringArray(names_b)) if not names_b.is_empty() else "(empty)")}])
			if pans.s == "paused":
				return
			var take_a2 := (str(pans.value) == "A") if pans.s == "picked" else va >= vb
			var keep: Array = pile_a if take_a2 else pile_b
			var toss: Array = pile_b if take_a2 else pile_a
			for ko in keep:
				engine.state.zones.move(int(ko), EngineEnums.ZoneId.HAND, pplayer)
			for to_ in toss:
				if str(fx.params.get("rest", "GRAVEYARD")) == "BOTTOM":
					engine.put_library_bottom(int(to_), pplayer)
				else:
					engine.state.zones.move(int(to_), EngineEnums.ZoneId.GRAVEYARD, pplayer)
		"EXILE_BY_PARITY":
			## Extinction Event: choose odd or even, then exile each creature with a mana value of that kind.
			var pans := _ask(engine, entry, entry.controller_id, "parity", "Choose odd or even: exile each creature with that mana value.",
				[{"value": "odd", "label": "Odd"}, {"value": "even", "label": "Even"}])
			if pans.s == "paused":
				return
			var odd_total := 0
			var even_total := 0
			var all_creatures := _each(engine, entry, source, {"type": "creature"})
			for pc in all_creatures:
				var pcd := (pc as GameObject).definition as CardDefinition
				var sign_v := -1 if (pc as GameObject).controller_id == entry.controller_id else 1
				if pcd.cmc % 2 == 1:
					odd_total += sign_v
				else:
					even_total += sign_v
			var take_odd := (str(pans.value) == "odd") if pans.s == "picked" else odd_total >= even_total
			for pc2 in all_creatures:
				var pcd2 := (pc2 as GameObject).definition as CardDefinition
				if (pcd2.cmc % 2 == 1) == take_odd:
					engine.state.zones.move((pc2 as GameObject).object_id, EngineEnums.ZoneId.EXILE, (pc2 as GameObject).owner_id)
		"END_TURN":
			## Exile every other spell and ability on the stack, then end the turn once this resolves (CR 723.1).
			var stk := engine.state.stack as MagicStack
			for other in stk.entries.duplicate():
				var oe := other as StackEntry
				if oe == null or oe.stack_id == entry.stack_id:
					continue
				if oe.kind == StackEntry.Kind.SPELL and engine.state.objects.has(oe.object_id):
					engine.state.zones.move(oe.object_id, EngineEnums.ZoneId.EXILE, (engine.state.objects[oe.object_id] as GameObject).owner_id)
				stk.remove_by_stack_id(oe.stack_id)
			entry.ctx["exile_self"] = true
			engine.state.end_turn_requested = true
		"GET_ENERGY":
			## "You get {E}{E}" (CR 107.14).
			engine.state.players[entry.controller_id].energy += int(fx.params.get("n", 1))
		"BECOME_CREATURE":
			## Creature lands (Restless Prairie ...): the source becomes a creature with set power / toughness for the duration.
			## "Target land you control becomes a 3/3 Elemental creature with haste until end of turn." (the target instead)
			var bsubj: GameObject = source
			if fx.params.has("target"):
				var bti := int(fx.params["target"])
				bsubj = engine.state.objects.get(int(entry.targets[bti])) if bti >= 0 and bti < entry.targets.size() else null
			if bsubj != null and bsubj.zone == EngineEnums.ZoneId.BATTLEFIELD:
				var bc := ContinuousEffect.new()
				bc.object_ids = [bsubj.object_id]
				bc.source_id = entry.source_id
				for bst in fx.params.get("subtypes", []):
					bc.add_subtypes.append(str(bst))
				bc.controller_id = entry.controller_id
				bc.until_eot = str(fx.params.get("duration", "END_OF_TURN")) == "END_OF_TURN"
				bc.add_types.append("Creature")
				bc.sets_power = true
				bc.set_power = int(fx.params.get("power", 0))
				bc.sets_toughness = true
				bc.set_toughness = int(fx.params.get("toughness", 0))
				var bkws: Variant = fx.params.get("keywords", [])
				if bkws is Array:
					for bkw in bkws:
						bc.add_keywords.append(str(bkw))
				bc.timestamp = engine.state.next_timestamp
				engine.state.next_timestamp += 1
				engine.state.effects.append(bc)
		"COMMANDER_TO_HAND":
			## Command Beacon: "Put your commander into your hand from the command zone."
			var cz: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.COMMAND, entry.controller_id)
			if cz != null:
				for coid in cz.object_ids.duplicate():
					engine.state.zones.move(int(coid), EngineEnums.ZoneId.HAND, entry.controller_id)
		"COMMANDERS_TO_COMMAND":
			## Leadership Vacuum: the target player's commanders go from the battlefield to the command zone.
			for cpid in _players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
				for cobj in _each(engine, entry, source, {"controller_id": int(cpid), "commander": true}):
					engine.state.zones.move((cobj as GameObject).object_id, EngineEnums.ZoneId.COMMAND, (cobj as GameObject).owner_id)
		"SELF_TO_LIBRARY":
			## "Put it into your library third from the top." (Enigma Sphinx)
			if source != null and not source.is_token and (source.zone == EngineEnums.ZoneId.GRAVEYARD or source.zone == EngineEnums.ZoneId.BATTLEFIELD):
				var back: GameObject = engine.state.zones.move(source.object_id, EngineEnums.ZoneId.LIBRARY, source.owner_id)
				var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, source.owner_id)
				if back != null and lib != null and lib.object_ids.has(back.object_id):
					lib.object_ids.erase(back.object_id)
					lib.object_ids.insert(mini(maxi(0, int(fx.params.get("from_top", 1)) - 1), lib.object_ids.size()), back.object_id)
		"SELF_TO_LIBRARY_SHUFFLE":
			## "Shuffle it into its owner's library." (Dread, Worldspine Wurm-style): from the graveyard or the battlefield.
			if source != null and not source.is_token and (source.zone == EngineEnums.ZoneId.GRAVEYARD or source.zone == EngineEnums.ZoneId.BATTLEFIELD):
				engine.state.zones.move(source.object_id, EngineEnums.ZoneId.LIBRARY, source.owner_id)
				engine.shuffle_library(source.owner_id)
		"REMOVE_FROM_COMBAT":
			## Reconnaissance: "Remove target attacking creature you control from combat and untap it."
			var ridx := int(fx.params.get("target", 0))
			## (Gustcloak Runner: the source itself)
			var rself := str(fx.params.get("target", "")) == "SELF"
			if (rself or (ridx >= 0 and ridx < entry.targets.size())) and engine.state.combat is CombatState:
				var rid := entry.source_id if rself else int(entry.targets[ridx])
				var rcs := engine.state.combat as CombatState
				if rcs.attacker_ids.has(rid):
					rcs.attacker_ids.erase(rid)
					rcs.defenders.erase(rid)
					rcs.blockers.erase(rid)
					var robj: GameObject = engine.state.objects.get(rid)
					if robj != null:
						robj.tapped = false
		"CHAOS_WARP":
			_chaos_warp(engine, entry, fx)
		"WHEEL_SHUFFLE":
			## "Each player shuffles their hand and graveyard into their library, then draws seven cards." (Timetwister)
			for wp in engine.state.players.size():
				if engine.state.players[wp].lost:
					continue
				for zid in [EngineEnums.ZoneId.HAND, EngineEnums.ZoneId.GRAVEYARD]:
					var wz: Zone = engine.state.zones.get_zone(zid, wp)
					if wz == null:
						continue
					for wid in wz.object_ids.duplicate():
						engine.state.zones.move(int(wid), EngineEnums.ZoneId.LIBRARY, wp)
				engine.shuffle_library(wp)
			var wn := int(fx.params.get("n", 7))
			for wp2 in engine.state.players.size():
				if not engine.state.players[wp2].lost:
					for _d in wn:
						engine.draw_card(wp2)
		"TOP_OR_BOTTOM":
			## "Target creature's owner puts it on their choice of the top or bottom of their library." (the owner chooses)
			var tbi := int(fx.params.get("target", 0))
			var tbo: GameObject = engine.state.objects.get(int(entry.targets[tbi])) if tbi >= 0 and tbi < entry.targets.size() else null
			if tbo != null and tbo.zone == EngineEnums.ZoneId.BATTLEFIELD:
				var owner := tbo.owner_id
				var tba := _ask(engine, entry, owner, "top_or_bottom", "Put %s on the top or the bottom of your library?" % _name_of(engine, tbo.object_id),
					[{"value": "TOP", "label": "Top"}, {"value": "BOTTOM", "label": "Bottom"}])
				if tba.s == "paused":
					return
				## (a bot owner sends it to the bottom, where it is furthest from its hand)
				var where := str(tba.value) if tba.s == "picked" else "BOTTOM"
				var back: GameObject = engine.state.zones.move(tbo.object_id, EngineEnums.ZoneId.LIBRARY, owner)
				if back != null and where == "BOTTOM":
					var blib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, owner)
					blib.object_ids.erase(back.object_id)
					blib.object_ids.append(back.object_id)
		"ROLL_DIE":
			## Roll a die (CR 706.1): the result picks a row of the table, which runs like a chosen mode (its targets are chosen
			## now). The roll is kept in entry.choices so a pause for a choice doesn't roll again.
			var sides := maxi(1, int(fx.params.get("sides", 20)))
			var rkey := "roll_%d" % entry.cursor
			if not entry.choices.has(rkey):
				var rolled := engine.state.rng.randi_range(1, sides) if engine.state.rng != null else randi_range(1, sides)
				entry.choices[rkey] = rolled
				_note(engine, entry.controller_id, "%s rolled %d on a d%d." % [str(engine.state.players[entry.controller_id].name), rolled, sides])
				## "Whenever you roll one or more dice" (Vrondiss): ctx.amount is the result.
				if engine.triggers != null:
					engine.triggers.fire_player_event(engine, "DICE_ROLLED", entry.controller_id, {amount = rolled})
			var result := int(entry.choices[rkey])
			entry.ctx["die_result"] = result
			for row in fx.params.get("table", []):
				var rw: Dictionary = row
				if result >= int(rw.get("min", 0)) and result <= int(rw.get("max", 0)):
					var mfx := AbilityEffect.new()
					mfx.kind = &"MODAL"
					mfx.params = {"modes": [rw], "choose": 1}
					var had_fixed: Variant = entry.ctx.get("modes_fixed")
					entry.ctx["modes_fixed"] = [0]
					CardEffects._modal(self, engine, entry, source, mfx)
					if had_fixed == null:
						entry.ctx.erase("modes_fixed")
					else:
						entry.ctx["modes_fixed"] = had_fixed
					break
		"MARK_TURN":
			## A mark that lasts this turn (its value is the turn number): "can attack this turn as though it didn't have defender".
			var mobj: GameObject = source if bool(fx.params.get("self", false)) else null
			var midx := int(fx.params.get("target", -1))
			if mobj == null and midx >= 0 and midx < entry.targets.size():
				mobj = engine.state.objects.get(int(entry.targets[midx]))
			if mobj != null and mobj.zone == EngineEnums.ZoneId.BATTLEFIELD:
				mobj.marks[str(fx.params.get("mark", ""))] = engine.state.turn_number
		"CANT_BLOCK_SOURCE":
			## "Target creature can't block ~ this turn." (the source, as it is now)
			var cbidx := int(fx.params.get("target", 0))
			var cbobj: GameObject = engine.state.objects.get(int(entry.targets[cbidx])) if cbidx >= 0 and cbidx < entry.targets.size() else null
			if cbobj != null and source != null and cbobj.zone == EngineEnums.ZoneId.BATTLEFIELD:
				if int(cbobj.marks.get("cant_block_turn", -1)) != engine.state.turn_number:
					cbobj.marks["cant_block_ids"] = []
				cbobj.marks["cant_block_turn"] = engine.state.turn_number
				(cbobj.marks["cant_block_ids"] as Array).append(source.object_id)
		"MUST_BLOCK":
			## "Target creature blocks ~ this turn if able." / "... blocks this turn if able." (a blocking requirement, CR 509.1c)
			var mbidx := int(fx.params.get("target", 0))
			var mbobj: GameObject = engine.state.objects.get(int(entry.targets[mbidx])) if mbidx >= 0 and mbidx < entry.targets.size() else null
			if mbobj != null and mbobj.zone == EngineEnums.ZoneId.BATTLEFIELD:
				mbobj.marks["must_block_turn"] = engine.state.turn_number
				mbobj.marks["must_block_id"] = source.object_id if bool(fx.params.get("source_only", false)) and source != null else 0
		"COPY_TARGET_SPELL":
			## "Copy target instant or sorcery spell." (CR 707.10): copies of the targeted spell, controlled by this ability's controller.
			var csidx := int(fx.params.get("target", 0))
			if csidx >= 0 and csidx < entry.targets.size() and engine.state.stack is MagicStack:
				for se in (engine.state.stack as MagicStack).entries:
					if (se as StackEntry).stack_id == int(entry.targets[csidx]) and (se as StackEntry).kind == StackEntry.Kind.SPELL:
						for _c in maxi(1, int(fx.params.get("n", 1))):
							PreconEffects.copy_spell(engine, se as StackEntry, entry.controller_id)
						break
		"DAMAGE_ITSELF":
			## "Target creature deals damage to itself equal to its power." (the creature is the source of that damage)
			var diidx := int(fx.params.get("target", 0))
			var diobj: GameObject = engine.state.objects.get(int(entry.targets[diidx])) if diidx >= 0 and diidx < entry.targets.size() else null
			if diobj != null and diobj.zone == EngineEnums.ZoneId.BATTLEFIELD:
				engine.damage_object(diobj, diobj, maxi(0, engine.power_of(diobj)))
				if engine.sba != null:
					engine.sba.check(engine)
		"MARK_COMBAT_PARTNER":
			## The creature this one blocks or is blocked by gets a mark ("destroy that creature at end of combat").
			var partners: Array = []
			if bool(fx.params.get("trigger_object", false)):
				partners.append(int(entry.ctx.get("object_id", 0)))
			elif entry.ctx.has("attacker_id"):
				partners.append(int(entry.ctx["attacker_id"]))
			for bid in entry.ctx.get("blocker_ids", []):
				partners.append(int(bid))
			for pid3 in partners:
				var po3: GameObject = engine.state.objects.get(pid3)
				if po3 != null and po3.zone == EngineEnums.ZoneId.BATTLEFIELD and (source == null or po3.object_id != source.object_id):
					po3.marks[str(fx.params.get("mark", ""))] = true
		"SWITCH_PT":
			## "Switch target creature's power and toughness until end of turn." (CR 613.4d, applied by LayerManager.snapshot)
			var swidx := int(fx.params.get("target", 0))
			var swobj: GameObject = engine.state.objects.get(int(entry.targets[swidx])) if swidx >= 0 and swidx < entry.targets.size() else null
			if bool(fx.params.get("self", false)):
				swobj = source
			if swobj != null and swobj.zone == EngineEnums.ZoneId.BATTLEFIELD:
				if int(swobj.marks.get("pt_switch_turn", -1)) != engine.state.turn_number:
					swobj.marks["pt_switches"] = 0
				swobj.marks["pt_switch_turn"] = engine.state.turn_number
				swobj.marks["pt_switches"] = int(swobj.marks.get("pt_switches", 0)) + 1
				if engine.sba != null:
					engine.sba.check(engine)
		"FREEZE":
			## "It doesn't untap during its controller's next untap step": the mark is spent by that untap step (TurnManager._untap).
			## "Creatures you control don't untap during your next untap step.": each of them.
			if fx.params.has("each"):
				for fe in _each(engine, entry, source, fx.params["each"]):
					(fe as GameObject).marks["frozen"] = true
				return
			var fidx := int(fx.params.get("target", 0))
			var fobj: GameObject = null
			if bool(fx.params.get("trigger_object", false)):
				fobj = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			elif bool(fx.params.get("self", false)):
				fobj = source
			elif fidx >= 0 and fidx < entry.targets.size():
				fobj = engine.state.objects.get(int(entry.targets[fidx]))
			if fobj != null and fobj.zone == EngineEnums.ZoneId.BATTLEFIELD:
				if bool(fx.params.get("while_source", false)):
					## "... for as long as you control ~": held by TurnManager._untap while the source stays yours.
					if source != null:
						fobj.marks["frozen_while"] = {"id": source.object_id, "controller": source.controller_id, "tapped": bool(fx.params.get("while_tapped", false))}
				else:
					fobj.marks["frozen"] = true
		"SELF_TO_HAND":
			## "When ~ dies, return it to its owner's hand." / "return ~ to its owner's hand": from the graveyard or the battlefield.
			if source != null and not source.is_token and (source.zone == EngineEnums.ZoneId.GRAVEYARD or source.zone == EngineEnums.ZoneId.BATTLEFIELD):
				engine.state.zones.move(source.object_id, EngineEnums.ZoneId.HAND, source.owner_id)
				if engine.sba != null:
					engine.sba.check(engine)
		"TAP_EACH":
			for obj in _each(engine, entry, source, fx.params.get("query", {})):
				obj.tapped = true
		"SET_CHARACTERISTICS":
			_set_characteristics(engine, entry, source, fx)
		"EXILE_TOP":
			_exile_top(engine, entry, fx)
		"PUT_COUNTER":
			_put_counter(engine, entry, source, fx)
		"GAIN_LIFE":
			_gain_life(engine, entry, source, fx)
		"DESTROY":
			_destroy(engine, entry, fx)
		"DESTROY_ALL":
			_destroy_all(engine, entry, source, fx)
		"PUMP":
			_pump(engine, entry, source, fx)
		"SEARCH_LIBRARY":
			_search_library(engine, entry, source, fx)
		"SCRY":
			_scry(engine, entry, fx)
		"FIGHT":
			_fight(engine, entry, source, fx)
		"ATTACH":
			_attach(engine, entry, source, fx)
		"CHOOSE_TYPE":
			_choose_type(engine, entry, source)
		"RETURN_FROM_GRAVEYARD":
			_return_from_graveyard(engine, entry, fx)
		"DISCOVER":
			_discover(engine, entry, source, fx)
		"HIDEAWAY":
			_hideaway(engine, entry, source, fx)
		"PLAY_HIDDEN":
			_play_hidden(engine, entry, source, fx)
		"MILL":
			_mill(engine, entry, fx)
		"DISCARD":
			_discard(engine, entry, fx)
		"SACRIFICE":
			_sacrifice(engine, entry, source, fx)
		"PROLIFERATE":
			_proliferate(engine, entry)
		"COUNTER_UNLESS_PAY":
			_counter_unless_pay(engine, entry, fx)
		"DISCARD_CHOSEN":
			_discard_chosen(engine, entry, fx)
		"REVEAL_HAND":
			_reveal_hand(engine, entry, fx)
		"LOOK_TOP":
			_look_top(engine, entry, source, fx)
		"DELAY":
			_delay(engine, entry, source, fx)
		"DISCARD_TO_HAND_SIZE":
			_discard_to_hand_size(engine, entry)
		"EXTRA_LAND":
			_extra_land(engine, entry, fx)
		"SET_LIFE":
			engine.state.players[entry.controller_id].life = _value(engine, entry, source, fx.params.get("n", 0))
		"OPP_DRAW_OR_MILL":
			_opp_draw_or_mill(engine, entry, source, fx)
		"MOVE_ALL":
			_move_all(engine, entry, source, fx)
		"EXILE_GRAVEYARD":
			_exile_graveyards(engine, entry, fx)
		"DISCARD_ALT":
			_discard_alt(engine, entry, fx)
		"PUT_FROM_HAND":
			_put_from_hand(engine, entry, source, fx)
		"UNLESS_SAC":
			_unless_sacrifice(engine, entry, source, fx)
		"SHUFFLE":
			engine.shuffle_library(entry.controller_id)
		"PUT_BACK":
			_put_back(engine, entry, fx)
		"PREVENT":
			_prevent(engine, entry, source, fx)
		"GAIN_CONTROL":
			_gain_control(engine, entry, source, fx)
		"LOOK_TARGET_TOP":
			## You see the top card of the target player's library (a note only you see); "You may put that card into their
			## graveyard / on the bottom of their library": you're asked (the bot mills or bottoms an opponent's card, never its own).
			for lt in _players_for(engine, entry, "TARGET_%d" % int(fx.params.get("target", 0))):
				var llib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, int(lt))
				if llib == null or llib.object_ids.is_empty():
					continue
				var ltop := int(llib.object_ids[0])
				var lname := _name_of(engine, ltop)
				if not entry.choices.has("ltt_seen"):
					engine.state.log.append(EngineEnums.EventType.NOTE, entry.controller_id, {text = "Top card of %s's library: %s." % [engine.state.players[int(lt)].name, lname], private_to = entry.controller_id})
					entry.choices["ltt_seen"] = true
				var lmove := str(fx.params.get("may_move", ""))
				if lmove == "":
					continue
				var lans := _ask_yes_no(engine, entry, entry.controller_id, "ltt_move", "Put %s %s?" % [lname, "into that player's graveyard" if lmove == "GRAVEYARD" else "on the bottom of that player's library"], [ltop])
				if lans.s == "paused":
					return
				var ldo := bool(lans.value) if lans.s == "picked" else int(lt) != entry.controller_id
				if ldo:
					if lmove == "GRAVEYARD":
						engine.state.zones.move(ltop, EngineEnums.ZoneId.GRAVEYARD, int(lt))
					else:
						engine.put_library_bottom(ltop, int(lt))
		"GRAVEYARD_INTO_LIBRARY":
			## "Target player shuffles their graveyard into their library."
			var gwho := str(fx.params.get("who", "CONTROLLER"))
			var gpids: Array = [entry.controller_id] if gwho == "CONTROLLER" else _players_for(engine, entry, gwho)
			for gp in gpids:
				var ggy: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, int(gp))
				if ggy == null:
					continue
				for gid in ggy.object_ids.duplicate():
					engine.state.zones.move(int(gid), EngineEnums.ZoneId.LIBRARY, int(gp))
				engine.shuffle_library(int(gp))
		"SAME_FOR_ATTACKING_OPPONENT":
			## "Each opponent attacking that player does the same." (Curse of Opulence): the effects before this one run again with the
			## attacking player as their controller, if that's one of your opponents.
			var atk_p := int(entry.ctx.get("attacking_player", -1))
			if atk_p >= 0 and atk_p != entry.controller_id and atk_p < engine.state.players.size() and not engine.state.players[atk_p].lost:
				var saved_ctrl := entry.controller_id
				var here := entry.cursor
				entry.controller_id = atk_p
				for k in here:
					var prior: Variant = entry.effects[k]
					if prior is AbilityEffect and (prior as AbilityEffect).kind != &"SAME_FOR_ATTACKING_OPPONENT":
						_apply(engine, entry, source, prior as AbilityEffect)
				entry.controller_id = saved_ctrl
		"NEXT_SPELL_COPY":
			## "When you next cast an instant or sorcery spell this turn, copy that spell [twice]." (TriggerManager.on_spell_cast)
			var nsc := {"pid": entry.controller_id, "turn": engine.state.turn_number, "types": fx.params.get("types", ["instant", "sorcery"]),
				"times": int(fx.params.get("times", 1)), "source_id": entry.source_id}
			if fx.params.has("mv_max"):
				nsc["mv_max"] = int(fx.params["mv_max"])
			engine.state.next_spell_copies.append(nsc)
		"SKIP_TURN":
			engine.state.players[entry.controller_id].turns_to_skip += 1
		"SET_COLOR":
			## "Target permanent becomes white until end of turn." (Cloudchaser Kestrel): layer 5, CR 613.1e; it's those colors only.
			var sco_obj := _object_ref(engine, entry, source, fx.params.get("target", 0))
			if sco_obj != null and sco_obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
				var set_cols: Array = fx.params.get("colors", [])
				## "... becomes the color of your choice until end of turn": asked (the bot picks a color it isn't now).
				if set_cols.is_empty() and not bool(fx.params.get("colorless", false)):
					var copts: Array = []
					for cl in ["W", "U", "B", "R", "G"]:
						copts.append({"value": cl, "label": {"W": "White", "U": "Blue", "B": "Black", "R": "Red", "G": "Green"}[cl]})
					var cans := _ask(engine, entry, entry.controller_id, "set_color", "Choose a color for %s." % _name_of(engine, sco_obj.object_id), copts)
					if cans.s == "paused":
						return
					var picked_col := str(cans.value) if cans.s == "picked" else ""
					if picked_col == "":
						for cl2 in ["W", "U", "B", "R", "G"]:
							if not sco_obj.colors_now().has(cl2):
								picked_col = cl2
								break
					set_cols = [picked_col]
				sco_obj.color_override = PackedStringArray(set_cols)
				if bool(fx.params.get("eot", false)):
					sco_obj.marks["color_eot"] = true
				else:
					sco_obj.marks.erase("color_eot")
		"SAC_UNLESS_DISCARD":
			_sac_unless_discard(engine, entry, source, fx)
		"SAC_UNLESS_SAC":
			_sac_unless_sac(engine, entry, source, fx)
		"SAC_UNLESS_SPENT":
			## "When ~ enters, sacrifice it unless {G} was spent to cast it." (the colors of mana paid for its spell, CR 601.2h)
			var need_color := str(fx.params.get("color", ""))
			if source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD and not source.colors_spent.has(need_color):
				source.marks["sacrificed"] = true
				engine.state.zones.move(source.object_id, EngineEnums.ZoneId.GRAVEYARD, source.owner_id)
		"EXILE_FROM_HAND":
			## "Target opponent exiles a card from their hand." (Unscrupulous Agent): that player picks it (a bot gives up its least
			## useful card: a spare land, else the cheapest).
			for ep in _players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
				var ehand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, int(ep))
				if ehand == null or ehand.object_ids.is_empty():
					continue
				var eopts: Array = []
				for eid in ehand.object_ids:
					eopts.append(_card_option(engine, int(eid)))
				var eans := _ask(engine, entry, int(ep), "exile_hand_%d" % int(ep), "Exile a card from your hand.", eopts)
				if eans.s == "paused":
					return
				var epick := -1
				if eans.s == "picked":
					epick = int(eans.value)
				else:
					var ebest := 1000000
					for eid2 in ehand.object_ids:
						var ed: CardDefinition = (engine.state.objects[eid2] as GameObject).definition as CardDefinition
						var ev := (0 if ed != null and ed.is_land() else 10) + (ed.cmc if ed != null else 0)
						if ev < ebest:
							ebest = ev
							epick = int(eid2)
				if epick >= 0:
					var eg: GameObject = engine.state.zones.move(epick, EngineEnums.ZoneId.EXILE, int(ep))
					if eg != null:
						entry.ctx["last_moved"] = eg.object_id
						eg.marks["exiled_with"] = entry.source_id
		"TOP_SHARES_TYPE":
			## Kinship: look at the top card; if it shares a creature type with the source, it may be revealed (a person is asked,
			## the bot always reveals). The link says whether it was.
			var klink := str(fx.params.get("link", ""))
			if not entry.choices.has(klink):
				var klib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, entry.controller_id)
				var ktop: GameObject = engine.state.objects.get(int(klib.object_ids[0])) if klib != null and not klib.object_ids.is_empty() else null
				var shares := ktop != null and source != null and _shares_creature_type(engine, ktop, source)
				if not shares:
					entry.choices[klink] = false
				else:
					var kans := _ask_yes_no(engine, entry, entry.controller_id, klink, "Reveal %s (it shares a creature type)?" % _name_of(engine, ktop.object_id), [ktop.object_id])
					if kans.s == "paused":
						return
					entry.choices[klink] = true if kans.s == "auto" else bool(kans.value)
					if bool(entry.choices[klink]):
						_note(engine, entry.controller_id, "Revealed %s." % _name_of(engine, ktop.object_id))
		"SEARCH_LIB_GY_NAMED":
			## "You may search your library and/or graveyard for a card named Ashiok, Sculptor of Fears, reveal it, and put it into your
			## hand. If you search your library this way, shuffle." The graveyard copy is taken first (no shuffle); otherwise the
			## library is searched and shuffled. A person is asked first when it says "you may".
			var snm := str(fx.params.get("name", ""))
			var spid := entry.controller_id
			if bool(fx.params.get("may", false)):
				var sans := _ask_yes_no(engine, entry, spid, "named_search", "Search your library and/or graveyard for %s?" % snm)
				if sans.s == "paused":
					return
				if sans.s == "picked" and not bool(sans.value):
					return
			var found_id := 0
			var from_lib := false
			for zid in [EngineEnums.ZoneId.GRAVEYARD, EngineEnums.ZoneId.LIBRARY]:
				var sz: Zone = engine.state.zones.get_zone(zid, spid)
				if sz == null or found_id != 0:
					continue
				for soid in sz.object_ids:
					var so: GameObject = engine.state.objects.get(soid)
					var sdef := so.definition as CardDefinition if so != null and so.definition is CardDefinition else null
					if sdef != null and (sdef.name == snm or sdef.name.split(" // ")[0] == snm):
						found_id = int(soid)
						from_lib = zid == EngineEnums.ZoneId.LIBRARY
						break
			if found_id != 0:
				_note(engine, spid, "Revealed %s." % _name_of(engine, found_id))
				engine.state.zones.move(found_id, EngineEnums.ZoneId.HAND, spid)
			## (the library was searched when the card wasn't in the graveyard)
			if from_lib or found_id == 0:
				engine.shuffle_library(spid)
		"SHUFFLE_HAND_DRAW":
			## "Shuffle the cards from your hand into your library, then draw that many cards." (Whirlpool Rider)
			var sh_hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, entry.controller_id)
			if sh_hand == null:
				return
			var sh_ids: Array = sh_hand.object_ids.duplicate()
			for sh_id in sh_ids:
				engine.state.zones.move(int(sh_id), EngineEnums.ZoneId.LIBRARY, entry.controller_id)
			engine.shuffle_library(entry.controller_id)
			if not sh_ids.is_empty():
				_draw_cards(engine, entry, entry.controller_id, sh_ids.size())
		"REVEAL_TOP":
			## "Reveal the top card of your library." (CR 701.16): everyone sees it; it stays on top. What it was (mana value, power,
			## toughness) is kept for "that card's mana value", and the card for "if it's a creature card" / "put it into your hand".
			var rlib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, entry.controller_id)
			if rlib == null or rlib.object_ids.is_empty():
				entry.ctx.erase("revealed_id")
				return
			var rtop: GameObject = engine.state.objects.get(int(rlib.object_ids[0]))
			if rtop == null:
				return
			var rdef := rtop.definition as CardDefinition if rtop.definition is CardDefinition else null
			entry.ctx["revealed_id"] = rtop.object_id
			entry.ctx["revealed_mv"] = rdef.cmc if rdef != null else 0
			entry.ctx["revealed_power"] = int(rdef.power) if rdef != null and rdef.power.is_valid_int() else 0
			entry.ctx["revealed_toughness"] = int(rdef.toughness) if rdef != null and rdef.toughness.is_valid_int() else 0
			_note(engine, entry.controller_id, "Revealed %s from the top of the library." % _name_of(engine, rtop.object_id))
		"MOVE_REVEALED":
			## "Put it into your hand." after REVEAL_TOP: only if the card is still on top of the library.
			var mlib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, entry.controller_id)
			var mid := int(entry.ctx.get("revealed_id", 0))
			if mlib == null or mid == 0 or mlib.object_ids.is_empty() or int(mlib.object_ids[0]) != mid:
				return
			match str(fx.params.get("to", "HAND")):
				"HAND":
					engine.state.zones.move(mid, EngineEnums.ZoneId.HAND, entry.controller_id)
				"GRAVEYARD":
					engine.state.zones.move(mid, EngineEnums.ZoneId.GRAVEYARD, entry.controller_id)
				"BOTTOM":
					engine.put_library_bottom(mid, entry.controller_id)
				"BATTLEFIELD":
					var mob: GameObject = engine.state.zones.move(mid, EngineEnums.ZoneId.BATTLEFIELD, entry.controller_id)
					if mob != null and bool(fx.params.get("tapped", false)):
						mob.tapped = true
		"REFLEXIVE":
			## "When you do, ..." (CR 603.12): a reflexive triggered ability triggers now; it goes on the stack and resolves after this,
			## with its targets chosen as it's put there (or, for a person, as it resolves).
			var rload := IrLoader.new()
			var rabs: Array = rload.from_dict({"abilities": [fx.params.get("ability", {})]})
			if rload.errors.is_empty() and not rabs.is_empty() and engine.triggers != null:
				var rsrc: GameObject = source
				if rsrc == null:
					rsrc = GameObject.new()
					rsrc.object_id = entry.source_id
					rsrc.controller_id = entry.controller_id
				## (what the parent knew, such as the card it moved; not its own target bookkeeping)
				var rctx := entry.ctx.duplicate()
				for rk in ["pick_slots", "picked_targets", "target_mvs"]:
					rctx.erase(rk)
				engine.triggers._put_trigger(engine, rsrc, rabs[0] as Ability, rctx)
		"MARK_TURN_CARD":
			## A mark for this turn on a targeted card in any zone ("... gains flashback until end of turn").
			var mtc := int(fx.params.get("target", 0))
			var mto: GameObject = engine.state.objects.get(int(entry.targets[mtc])) if mtc >= 0 and mtc < entry.targets.size() else null
			if mto != null:
				mto.marks[str(fx.params.get("mark", ""))] = engine.state.turn_number
		"MARK_GAME_TURN":
			engine.state.turn_marks[str(fx.params.get("mark", ""))] = engine.state.turn_number
		"PHASE_OUT":
			## CR 702.26: phased out, it's treated as though it doesn't exist; it phases in during its controller's next untap step
			## (KeywordRules.on_untap). Auras and Equipment attached to it phase out with it (CR 702.26g).
			var pbf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
			for pobj in _affected(engine, entry, source, fx):
				var phasing: Array = [pobj]
				for aid2 in pbf.object_ids:
					var att: GameObject = engine.state.objects.get(aid2)
					if att != null and att.attached_to == (pobj as GameObject).object_id:
						phasing.append(att)
				for ph in phasing:
					(ph as GameObject).phased_out = true
					pbf.object_ids.erase((ph as GameObject).object_id)
		"LOSE_GAME":
			for lp in ([entry.controller_id] if str(fx.params.get("who", "YOU")) == "YOU" else _players_for(engine, entry, str(fx.params.get("who", "")))):
				if int(lp) >= 0 and int(lp) < engine.state.players.size():
					engine.state.players[int(lp)].lost = true
			if engine.sba != null:
				engine.sba.check(engine)
		"ADDITIONAL_PHASES":
			## "After this phase, there is an additional combat phase [followed by an additional main phase]." (CR 500.8): they come
			## as the phase this resolves in ends (TurnManager._queue_additional_phases).
			var ap_step := int(engine.state.step)
			var ap_end := -1
			if ap_step in [EngineEnums.Step.PRECOMBAT_MAIN, EngineEnums.Step.POSTCOMBAT_MAIN]:
				ap_end = ap_step
			elif ap_step in [EngineEnums.Step.BEGIN_COMBAT, EngineEnums.Step.DECLARE_ATTACKERS, EngineEnums.Step.DECLARE_BLOCKERS,
					EngineEnums.Step.COMBAT_DAMAGE, EngineEnums.Step.END_COMBAT]:
				ap_end = EngineEnums.Step.END_COMBAT
			elif ap_step in [EngineEnums.Step.UNTAP, EngineEnums.Step.UPKEEP, EngineEnums.Step.DRAW]:
				ap_end = EngineEnums.Step.DRAW
			if ap_end >= 0:
				engine.state.pending_phases.append({"end_step": ap_end, "phases": (fx.params.get("phases", ["COMBAT"]) as Array).duplicate()})
				_note(engine, entry.controller_id, "An additional %s after this phase." % " and ".join(PackedStringArray((fx.params.get("phases", ["COMBAT"]) as Array).map(func(p): return "combat phase" if str(p) == "COMBAT" else "main phase"))))
		"RETURN_ALL_GY":
			## "Return all creature cards from your graveyard to the battlefield [tapped]." (all at once, under your control)
			var rag: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, entry.controller_id)
			if rag != null:
				var rag_ref := _ref(entry, source)
				for rgid in rag.object_ids.duplicate():
					var rgo: GameObject = engine.state.objects.get(rgid)
					if rgo == null or not (rgo.definition is CardDefinition) or not Query._matches(rgo, rag_ref, fx.params.get("query", {})):
						continue
					var rback: GameObject = engine.state.zones.move(rgo.object_id, EngineEnums.ZoneId.BATTLEFIELD, entry.controller_id)
					if rback != null and bool(fx.params.get("tapped", false)):
						rback.tapped = true
		"EXILE_UNTIL_NONLAND":
			## Exile from the top until a nonland card is exiled; that card is "that card" for what follows (ctx.last_moved).
			if not entry.ctx.has("eun_done"):
				entry.ctx["eun_done"] = true
				var eun_lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, entry.controller_id)
				var eun_guard := 0
				while eun_lib != null and not eun_lib.object_ids.is_empty() and eun_guard < 300:
					eun_guard += 1
					var eun: GameObject = engine.state.zones.move(int(eun_lib.object_ids[0]), EngineEnums.ZoneId.EXILE, entry.controller_id)
					if eun == null:
						break
					if eun.definition is CardDefinition and not (eun.definition as CardDefinition).is_land():
						entry.ctx["last_moved"] = eun.object_id
						if str(fx.params.get("may_play", "")) in ["END_OF_TURN", "NEXT_TURN"]:
							eun.may_play_controller = entry.controller_id
							if str(fx.params["may_play"]) == "NEXT_TURN":
								eun.marks["keep_until"] = engine.state.turn_number + engine.state.players.size() + 1
						break
		"CAST_FOUND_FREE":
			## "You may cast that card without paying its mana cost." (the card just exiled; it stays in exile if not cast)
			var cff: GameObject = engine.state.objects.get(int(entry.ctx.get("last_moved", 0)))
			if cff != null and cff.zone == EngineEnums.ZoneId.EXILE:
				var cfa := _ask_yes_no(engine, entry, entry.controller_id, "cast_found_free", "Cast %s without paying its mana cost?" % _name_of(engine, cff.object_id), [cff.object_id])
				if cfa.s == "paused":
					return
				if cfa.s == "auto" or bool(cfa.value):
					engine.cast_free(entry.controller_id, cff.object_id)
		"EXILE_DIED":
			## The card that died or was sacrificed, from the graveyard to exile ("cards exiled with ~" remember it).
			var exd: GameObject = engine.state.objects.get(int(entry.ctx.get("new_id", 0)))
			if exd != null and exd.zone == EngineEnums.ZoneId.GRAVEYARD and not exd.is_token:
				var exm: GameObject = engine.state.zones.move(exd.object_id, EngineEnums.ZoneId.EXILE, exd.owner_id)
				if exm != null:
					exm.marks["exiled_with"] = entry.source_id
					entry.ctx["last_moved"] = exm.object_id
		"RETURN_DIED":
			## The card that died, from the graveyard it went to (only if it's still there: CR 400.7).
			var rdo: GameObject = engine.state.objects.get(int(entry.ctx.get("new_id", 0)))
			if rdo != null and rdo.zone == EngineEnums.ZoneId.GRAVEYARD and not rdo.is_token:
				var rd_to := str(fx.params.get("to", "HAND"))
				if rd_to == "BATTLEFIELD":
					var rd_ctrl := entry.controller_id if bool(fx.params.get("under_my_control", false)) else rdo.owner_id
					var back: GameObject = engine.state.zones.move(rdo.object_id, EngineEnums.ZoneId.BATTLEFIELD, rd_ctrl)
					if back != null:
						entry.ctx["last_moved"] = back.object_id
					if back != null and bool(fx.params.get("tapped", false)):
						back.tapped = true
				else:
					engine.state.zones.move(rdo.object_id, EngineEnums.ZoneId.HAND, rdo.owner_id)
		"GIVE_CONTROL":
			## "Target opponent gains control of ~." (Humble Defector): ~ changes controller for good (CR 800.4 aside).
			for gp in _players_for(engine, entry, "TARGET_%d" % int(fx.params.get("target", 0))):
				if source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD and source.controller_id != int(gp):
					source.controller_id = int(gp)
					source.summoned_this_turn = true
		"DELAYED_ACT":
			_delayed_act(engine, entry, fx)
		"EXPLORE":
			_explore(engine, entry, source, fx)
		"AMASS":
			_amass(engine, entry, source, fx)
		"BOLSTER":
			_bolster(engine, entry, source, fx)
		"POPULATE":
			_populate(engine, entry)
		"FABRICATE":
			_fabricate(engine, entry, source, fx)
		"CASCADE":
			_cascade(engine, entry, source)
		"RETURN_SELF":
			_return_self(engine, entry, source, fx)
		"SURVEIL":
			_surveil(engine, entry, fx)
		"BECOME_MONARCH":
			engine.state.monarch_id = entry.controller_id
		"DOUBLE_COUNTERS":
			## "Double the number of +1/+1 counters on ~."
			var dname := str(fx.params.get("name", "+1/+1"))
			for dobj in _affected(engine, entry, source, fx):
				dobj.counters[dname] = int(dobj.counters.get(dname, 0)) * 2
		"REMOVE_COUNTERS":
			## "Remove all +1/+1 counters from ~." / "Remove a time counter from it."
			var rname := str(fx.params.get("name", "+1/+1"))
			for robj in _affected(engine, entry, source, fx):
				## "Remove all counters from target creature.": every kind.
				if bool(fx.params.get("any_kind", false)) and bool(fx.params.get("all", false)):
					robj.counters.clear()
					continue
				var have := int(robj.counters.get(rname, 0))
				var take := have if bool(fx.params.get("all", false)) else mini(have, _value(engine, entry, source, fx.params.get("n", 1)))
				if take > 0:
					robj.counters[rname] = have - take
					if int(robj.counters[rname]) <= 0:
						robj.counters.erase(rname)
		"WIN_GAME":
			## "You win the game": every other player loses (unless something says they can't).
			for wp in engine.state.players:
				if wp.player_id != entry.controller_id and not wp.lost and not engine.sba._cant_lose(engine.state, wp):
					wp.lost = true
					_note(engine, entry.controller_id, "%s wins the game." % str(engine.state.players[entry.controller_id].name))
		"CHOOSE_NAME":
			_choose_name(engine, entry, source, fx)
		"CHOOSE_COLOR":
			_choose_color(engine, entry, source, fx)
		_:
			if KeywordEffects.handles(str(fx.kind)):
				KeywordEffects.apply(self, engine, entry, source, fx)
			elif CardEffects.handles(str(fx.kind)):
				CardEffects.apply(self, engine, entry, source, fx)
			elif KeywordActions.handles(str(fx.kind)):
				KeywordActions.apply(self, engine, entry, source, fx)
			elif PreconEffects.handles(str(fx.kind)):
				PreconEffects.apply(self, engine, entry, source, fx)
			elif CatalogEffects.handles(str(fx.kind)):
				CatalogEffects.apply(self, engine, entry, source, fx)


# --- Values, players and object sets ----------------------------------------------------

## An int, or {"expr": ..., "mult": n, "add": n}: TRIGGER_TOUGHNESS / TRIGGER_POWER (the creature that
## set off the trigger), EVENT_AMOUNT (damage or life that set it off), SELF_POWER, LANDS, COUNT (+ query).
func _value(engine: RulesEngine, entry: StackEntry, source: GameObject, raw: Variant) -> int:
	if not (raw is Dictionary):
		return int(raw)
	var d := raw as Dictionary
	var base := 0
	## {"query": ...} on its own means COUNT (Krenko: "the number of Goblins you control").
	var expr := str(d.get("expr", "COUNT" if d.has("query") else ""))
	match expr:
		"TRIGGER_TOUGHNESS":
			base = int(entry.ctx.get("toughness", 0))
		"TRIGGER_POWER":
			base = int(entry.ctx.get("power", 0))
		"EVENT_AMOUNT":
			base = int(entry.ctx.get("amount", 0))
		"SELF_POWER":
			base = engine.power_of(source) if source != null else 0
		"SELF_TOUGHNESS":
			base = engine.toughness_of(source) if source != null else 0
		## "the number of cards in their hand" (Black Vise, The Rack: the player the trigger is about)
		"TRIGGER_PLAYER_HAND":
			var thp := int(entry.ctx.get("player_id", -1))
			var thz: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, thp) if thp >= 0 else null
			base = thz.object_ids.size() if thz != null else 0
		## "for each creature in your party" (CR 700.8)
		"PARTY":
			base = engine.party_size(entry.controller_id)
		## "for each +1/+1 counter on it" (the source's own counters)
		"SELF_COUNTERS":
			var sco: GameObject = source if source != null else engine.state.objects.get(entry.source_id)
			base = int(sco.counters.get(str(d.get("name", "")), 0)) if sco != null else 0
			## "When ~ dies, draw a card for each +1/+1 counter on it": the counters it had as it left (CR 608.2h)
			if (sco == null or sco.zone != EngineEnums.ZoneId.BATTLEFIELD) and entry.ctx.get("counters") is Dictionary:
				base = int((entry.ctx["counters"] as Dictionary).get(str(d.get("name", "")), 0))
		## Multikicker (CR 702.33c): how many times the kicker cost was paid for this permanent's spell.
		"TIMES_KICKED":
			base = source.kicked if source != null else 0
		"SACRIFICED_TOUGHNESS":
			base = int(entry.ctx.get("sacrificed_toughness", 0))
		## "Add an amount of {B} equal to the sacrificed creature's mana value." (Sacrifice)
		"SACRIFICED_MV":
			base = int(entry.ctx.get("sacrificed_mv", 0))
		## "You gain life equal to the damage dealt this way." (after the prevention, CR 615)
		"DAMAGE_DEALT":
			base = int(entry.ctx.get("damage_dealt", 0))
		## "equal to the amount of mana spent to cast it" (Gyrus): the total paid for its spell.
		"MANA_SPENT":
			var ms_src: GameObject = source if source != null else engine.state.objects.get(entry.source_id)
			base = ms_src.mana_spent if ms_src != null else 0
		## Converge: the number of colors of mana spent to cast this permanent or spell.
		"COLORS_SPENT":
			var cs_src: GameObject = source if source != null else engine.state.objects.get(entry.source_id)
			base = cs_src.colors_spent.size() if cs_src != null else 0
		## The mana value of the card(s) a LOOK_TOP just took ("you lose life equal to its mana value").
		"LOOK_TAKEN_MV":
			base = int(entry.ctx.get("look_taken_mv", 0))
		## "that card's mana value": the card this ability just moved (exiled until a nonland card, ...).
		"LAST_MOVED_MV":
			var lmo: GameObject = engine.state.objects.get(int(entry.ctx.get("last_moved", 0)))
			base = (lmo.definition as CardDefinition).cmc if lmo != null and lmo.definition is CardDefinition else 0
		## "... for each creature blocking it" (Rabid Elephant, rampage-style): the blockers when it became blocked.
		"BLOCKER_COUNT":
			base = int(entry.ctx.get("blocker_count", 0))
		"X":
			base = int(entry.ctx.get("x", 0))
		"TARGET_POWER":
			var tidx := int(d.get("target", 0))
			if tidx >= 0 and tidx < entry.targets.size():
				var tobj: GameObject = engine.state.objects.get(int(entry.targets[tidx]))
				if tobj != null and tobj.zone == EngineEnums.ZoneId.BATTLEFIELD:
					base = engine.power_of(tobj)
				else:
					base = int(entry.ctx.get("target_power", 0))
		"GREATEST_POWER":
			var gbf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
			if gbf != null:
				for gid in gbf.object_ids:
					var go: GameObject = engine.state.objects.get(gid)
					if go != null and go.controller_id == entry.controller_id and engine.is_creature_now(go):
						base = maxi(base, engine.power_of(go))
		"LANDS":
			base = Query.count_objects(engine.state, _ref(entry, source), {"controller": "SOURCE_CONTROLLER", "type": "land"})
		## Hit the Mother Lode: N minus the discovered card's mana value (0 if it was N or more).
		"DISCOVER_DIFF":
			base = maxi(0, int(d.get("n", 0)) - int(entry.ctx.get("dc_mv", int(d.get("n", 0)))))
		"EXILED_COUNT":
			base = int(entry.ctx.get("exiled_count", 0))
		"EXILED_CREATURES":
			base = int(entry.ctx.get("exiled_creatures", 0))
		"DESTROYED_COUNT":
			base = int(entry.ctx.get("destroyed", 0))
		"LIFE_DIFF":
			base = int(entry.ctx.get("life_diff", 0))
		"DISCARDED_TYPES":
			base = int(entry.ctx.get("discarded_types", 0))
		"SACRIFICED_POWER":
			base = int(entry.ctx.get("sacrificed_power", 0))
		"SACRIFICED_COUNT":
			base = int(entry.ctx.get("sacrificed", 0))
		"DISCARDED_COUNT":
			base = int(entry.ctx.get("discarded", 0))
		## Experience counters (CR 122.1, a player's counters): "the number of experience counters you have".
		"EXPERIENCE":
			base = engine.state.players[entry.controller_id].experience
		"OPPONENTS":
			## "the number of opponents you have"
			for op in engine.state.players:
				if op.player_id != entry.controller_id and not op.lost:
					base += 1
		"LIFE_GAINED_TURN":
			base = engine.state.players[entry.controller_id].life_gained_this_turn
			## (life gained earlier in this same resolution - "You gain 2 life. Each creature gets -X/-X ..." - is in the log but not
			## tallied yet: TriggerManager counts it when the log is read)
			for lev in engine.state.log.since(engine._zone_seq):
				var lge := lev as GameEvent
				if lge != null and lge.type == EngineEnums.EventType.LIFE_CHANGE and bool(lge.payload.get("gain", false)) \
						and int(lge.payload.get("to_player", lge.player_id)) == entry.controller_id:
					base += int(lge.payload.get("amount", 0))
		## The card REVEAL_TOP showed: "that card's mana value" / "its power" (as it was revealed).
		"REVEALED_MV":
			base = int(entry.ctx.get("revealed_mv", 0))
		"REVEALED_POWER":
			base = int(entry.ctx.get("revealed_power", 0))
		"REVEALED_TOUGHNESS":
			base = int(entry.ctx.get("revealed_toughness", 0))
		"COUNT":
			var cq: Dictionary = d.get("query", {})
			## "for each artifact they control" (the player the trigger is about) / "... target player controls": _each resolves the player.
			var cqc := str(cq.get("controller", ""))
			if (cqc == "TRIGGER_PLAYER" or cqc.begins_with("TARGET_")) and not cq.has("zone"):
				base = _each(engine, entry, source, cq).size()
			elif cq.has("power_min") or cq.has("attacking"):
				## "with power 4 or greater" needs current power, and "attacking" the combat, so they are counted here (CR 208.3).
				var plain := cq.duplicate()
				plain.erase("power_min")
				for o in _each(engine, entry, source, plain):
					if not cq.has("power_min") or engine.power_of(o) >= int(cq["power_min"]):
						base += 1
			else:
				base = Query.count_objects(engine.state, _ref(entry, source), cq)
		"COLORS_AMONG", "DISTINCT_NAMES":
			var seen := {}
			for ao in _each(engine, entry, source, d.get("among", {})):
				if expr == "COLORS_AMONG":
					for ac in (ao as GameObject).colors_now():
						seen[str(ac)] = true
				elif (ao as GameObject).definition is CardDefinition:
					seen[((ao as GameObject).definition as CardDefinition).name] = true
			base = seen.size()
		## Domain: the number of basic land types among lands you control.
		"DOMAIN":
			var kinds := {}
			for lo in _each(engine, entry, source, {"controller": "SOURCE_CONTROLLER", "type": "land"}):
				var ltl := (lo.definition as CardDefinition).type_line if lo.definition is CardDefinition else ""
				for bt in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
					if ltl.contains(bt):
						kinds[bt] = true
			base = kinds.size()
		## Gray Merchant: your devotion to a color (CR 700.5): its mana symbols among permanents you control.
		"DEVOTION":
			var sym := "{%s}" % str(d.get("color", "B"))
			var hyb := "/%s}" % str(d.get("color", "B"))
			for po in _permanents_of(engine, entry.controller_id):
				var mc := (po.definition as CardDefinition).mana_cost
				base += mc.count(sym) + mc.count(hyb) + mc.count("{" + str(d.get("color", "B")) + "/")
		## "You gain life equal to the life lost this way".
		"LIFE":
			base = engine.state.players[entry.controller_id].life
		"DRAWN_THIS_WAY":
			base = int(entry.ctx.get("drawn_this_way", 0))
		"GREATEST_POWER":
			## "the greatest power among creatures you control" (Monstrous Onslaught).
			var gbf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
			for goid in gbf.object_ids:
				var go: GameObject = engine.state.objects.get(goid)
				if go != null and go.controller_id == entry.controller_id and engine.is_creature_now(go):
					base = maxi(base, engine.power_of(go))
		"LIBRARY":
			var libz: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, entry.controller_id)
			base = libz.size() if libz != null else 0
		"SPELLS_THIS_TURN":
			base = engine.state.players[entry.controller_id].spells_this_turn.size()
		"OPPONENTS":
			for opp in engine.state.players:
				if opp.player_id != entry.controller_id and not opp.lost:
					base += 1
		## Wojek Investigator: opponents with more cards in hand than you.
		"OPP_MORE_HAND":
			var my_hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, entry.controller_id)
			var mine_n := my_hand.size() if my_hand != null else 0
			for opp2 in engine.state.players:
				if opp2.player_id == entry.controller_id or opp2.lost:
					continue
				var oh: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, opp2.player_id)
				if oh != null and oh.size() > mine_n:
					base += 1
		"LIFE_LOST":
			base = int(entry.ctx.get("life_lost", 0))
		## Kaervek: the mana value of the spell that was cast.
		"SPELL_MV":
			var spo: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			if spo != null and spo.definition is CardDefinition:
				base = (spo.definition as CardDefinition).cmc
		"TARGET_MV":
			var mi := int(d.get("target", 0))
			if mi >= 0 and mi < entry.targets.size():
				var mo: GameObject = engine.state.objects.get(int(entry.targets[mi]))
				if mo != null and mo.definition is CardDefinition:
					base = (mo.definition as CardDefinition).cmc
				elif entry.ctx.has("target_mv"):
					base = int(entry.ctx["target_mv"])
				elif mi < (entry.ctx.get("target_mvs", []) as Array).size():
					base = int((entry.ctx["target_mvs"] as Array)[mi])
	if d.has("div"):
		base = base / maxi(1, int(d["div"]))
	return base * int(d.get("mult", 1)) + int(d.get("add", 0))


## The source as a reference for queries; a stand-in with the right controller if it is gone.
func _ref(entry: StackEntry, source: GameObject) -> GameObject:
	if source != null:
		return source
	var ghost := GameObject.new()
	ghost.object_id = entry.source_id
	ghost.controller_id = entry.controller_id
	ghost.owner_id = entry.controller_id
	return ghost


func _players_for(engine: RulesEngine, entry: StackEntry, who: String) -> Array:
	var out: Array = []
	## "TARGET_<n>": the player chosen for target slot n ("target player draws two cards").
	## "CONTROLLER_OF_TARGET_<n>": whoever controls the permanent chosen for target slot n (Star Athlete, Enchanter's Bane).
	if who.begins_with("CONTROLLER_OF_TARGET_"):
		var cslot := int(who.substr(21))
		if cslot >= 0 and cslot < entry.targets.size():
			var cobj: GameObject = engine.state.objects.get(int(entry.targets[cslot]))
			if cobj != null and cobj.zone == EngineEnums.ZoneId.BATTLEFIELD and cobj.controller_id >= 0 and cobj.controller_id < engine.state.players.size() and not engine.state.players[cobj.controller_id].lost:
				out.append(cobj.controller_id)
			elif entry.ctx.has("target_controller"):
				## The target already left (destroyed, exiled): "its controller" is who controlled it then.
				var gone_ctrl := int(entry.ctx["target_controller"])
				if gone_ctrl >= 0 and gone_ctrl < engine.state.players.size() and not engine.state.players[gone_ctrl].lost:
					out.append(gone_ctrl)
		return out
	## "that player" after a target was chosen and affected: its controller (Suspended Sentence: "that player loses 3 life").
	## "that player" after "choose an opponent at random".
	## "the chosen player" (As ~ enters, choose a player: True-Name Nemesis, Stuffy Doll, Saskia)
	if who == "CHOSEN_PLAYER":
		var csrc: GameObject = engine.state.objects.get(entry.source_id)
		var cpl := csrc.chosen_player if csrc != null else -1
		if cpl >= 0 and cpl < engine.state.players.size() and not engine.state.players[cpl].lost:
			out.append(cpl)
		return out
	if who == "CHOSEN_OPPONENT":
		var cop := int(entry.ctx.get("chosen_opponent", -1))
		if cop >= 0 and cop < engine.state.players.size() and not engine.state.players[cop].lost:
			out.append(cop)
		return out
	if who == "TARGET_CONTROLLER":
		var tcp := int(entry.ctx.get("target_controller", -1))
		if tcp >= 0 and tcp < engine.state.players.size() and not engine.state.players[tcp].lost:
			out.append(tcp)
		return out
	## "that source's controller": whoever controlled the source of the damage that set the trigger off.
	if who == "DAMAGE_SOURCE_CONTROLLER":
		var dsc := int(entry.ctx.get("source_controller", -1))
		if dsc >= 0 and dsc < engine.state.players.size() and not engine.state.players[dsc].lost:
			out.append(dsc)
		return out
	## "that player": the player whose event set the trigger off (a draw, a life change).
	if who == "TRIGGER_PLAYER":
		var tpid := int(entry.ctx.get("player_id", -1))
		if tpid >= 0 and tpid < engine.state.players.size() and not engine.state.players[tpid].lost:
			out.append(tpid)
		return out
	if who.begins_with("TARGET_"):
		var slot := int(who.substr(7))
		if slot >= 0 and slot < entry.targets.size():
			var tp := TargetingManager.decode_player(int(entry.targets[slot]))
			if tp >= 0 and tp < engine.state.players.size() and not engine.state.players[tp].lost:
				out.append(tp)
		return out
	for p in engine.state.players:
		if p.lost:
			continue
		match who:
			"DEFENDER":
				## The player the source is attacking or dealt combat damage to (afflict, ingest, poisonous).
				var dfd := int(entry.ctx.get("defender", engine.defender_of(entry.source_id)))
				if p.player_id == dfd:
					out.append(p.player_id)
			"EACH_OPPONENT":
				if p.player_id != entry.controller_id:
					out.append(p.player_id)
			"EACH_OTHER_OPPONENT":
				## "each other opponent": every opponent except the one whose event set the trigger off.
				var spared_opp := int(entry.ctx.get("defender", entry.ctx.get("player_id", -1)))
				if p.player_id != entry.controller_id and p.player_id != spared_opp:
					out.append(p.player_id)
			"EACH_PLAYER":
				out.append(p.player_id)
			_:
				if p.player_id == entry.controller_id:
					out.append(p.player_id)
	return out


## Battlefield objects matching a query, read from the source's side ("you control").
## "Players can't gain life" / "Your opponents can't gain life" (Rampaging Ferocidon, The Lord of Pain).
## "If you would gain life, you gain that much life plus 1 instead." (Angel of Vitality): the extra life from your replacements.
func life_gain_bonus(engine: RulesEngine, pid: int) -> int:
	var bonus := 0
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return 0
	for oid in bf.object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or o.controller_id != pid or not (o.definition is CardDefinition):
			continue
		for a in (o.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and ab.static_spec.has("life_gain_plus"):
				bonus += int(ab.static_spec["life_gain_plus"])
	return bonus


## "If you would gain life, you gain twice that much life instead" (Hatsune Miku's lifegain doublers).
func life_gain_mult(engine: RulesEngine, pid: int) -> int:
	var mult := 1
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return 1
	for oid in bf.object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or o.controller_id != pid or not (o.definition is CardDefinition):
			continue
		for a in (o.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and ab.static_spec.has("life_gain_mult"):
				mult *= int(ab.static_spec["life_gain_mult"])
	return mult


func life_gain_blocked(engine: RulesEngine, pid: int) -> bool:
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return false
	for oid in bf.object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or not (o.definition is CardDefinition):
			continue
		for a in (o.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab == null or ab.kind != &"STATIC" or not ab.static_spec.has("no_life_gain"):
				continue
			var who := str(ab.static_spec["no_life_gain"])
			if who == "ALL" or (who == "OPPONENTS" and o.controller_id != pid):
				return true
	return false


func _each(engine: RulesEngine, entry: StackEntry, source: GameObject, query: Variant) -> Array:
	var out: Array = []
	if not (query is Dictionary):
		return out
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return out
	var ref := _ref(entry, source)
	## "Tap all creatures target player controls." (Dawnglare Invoker): "controller": "TARGET_n" is that targeted player.
	var qctrl := str((query as Dictionary).get("controller", ""))
	if qctrl.begins_with("TARGET_"):
		var tslot := int(qctrl.substr(7))
		var tpid := TargetingManager.decode_player(int(entry.targets[tslot])) if tslot >= 0 and tslot < entry.targets.size() else -1
		if tpid < 0:
			return out
		query = (query as Dictionary).duplicate()
		query.erase("controller")
		query["controller_id"] = tpid
	## "... to each creature that player controls" (Balefire Dragon): the player the trigger is about.
	elif qctrl == "TRIGGER_PLAYER":
		var trp: Array = _players_for(engine, entry, "TRIGGER_PLAYER")
		if trp.is_empty():
			return out
		query = (query as Dictionary).duplicate()
		query.erase("controller")
		query["controller_id"] = int(trp[0])
	for oid in bf.object_ids.duplicate():
		var obj: GameObject = engine.state.objects.get(oid)
		if obj != null and Query._matches(obj, ref, query):
			if not TargetingManager.combat_ok(engine, obj, query as Dictionary):
				continue
			out.append(obj)
	return out


func _is_attacking(engine: RulesEngine, obj: GameObject) -> bool:
	return engine.state.combat is CombatState and (engine.state.combat as CombatState).attacker_ids.has(obj.object_id)


## What an effect acts on: the source itself ("self"), every object matching "each", or its target.
func _affected(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> Array:
	if bool(fx.params.get("self", false)):
		if source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD:
			return [source]
		return []
	if fx.params.has("each"):
		return _each(engine, entry, source, fx.params["each"])
	## "Enchanted creature gets +1/+1 until end of turn" on an Aura or Equipment: what the source is attached to.
	if bool(fx.params.get("attached", false)):
		var host: GameObject = engine.state.objects.get(source.attached_to) if source != null and source.attached_to != 0 else null
		return [host] if host != null and host.zone == EngineEnums.ZoneId.BATTLEFIELD else []
	## The tokens an earlier effect of this ability just made ("Create a 1/1 red Goblin creature token. That token gains haste until
	## end of turn and attacks this combat if able.")
	if bool(fx.params.get("created", false)):
		var made: Array = []
		for cid in entry.ctx.get("created_ids", []):
			var co: GameObject = engine.state.objects.get(int(cid))
			if co != null and co.zone == EngineEnums.ZoneId.BATTLEFIELD:
				made.append(co)
		return made
	## The card just put onto the battlefield by an earlier effect of this ability ("If it's an Angel, put two counters on it").
	if bool(fx.params.get("moved", false)):
		var mv_obj: GameObject = engine.state.objects.get(int(entry.ctx.get("last_moved", 0)))
		return [mv_obj] if mv_obj != null and mv_obj.zone == EngineEnums.ZoneId.BATTLEFIELD else []
	## The creature that set the trigger off (exalted: the lone attacker).
	if bool(fx.params.get("trigger_object", false)):
		var trig: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
		return [trig] if trig != null and trig.zone == EngineEnums.ZoneId.BATTLEFIELD else []
	var idx := int(fx.params.get("target", 0))
	if idx < 0 or idx >= entry.targets.size():
		return []
	var obj: GameObject = engine.state.objects.get(int(entry.targets[idx]))
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return []
	return [obj]


## Who does the effect: its controller, or "the target's controller" for "Its controller creates / may search".
func _acting_player(entry: StackEntry, fx: AbilityEffect) -> int:
	if str(fx.params.get("for", "")) == "TARGET_CONTROLLER":
		return int(entry.ctx.get("target_controller", entry.controller_id))
	## "Target player creates two Treasure tokens": the player chosen in target slot n.
	var forp := str(fx.params.get("for", ""))
	if forp.begins_with("TARGET_PLAYER_"):
		var tslot := int(forp.substr(14))
		if tslot >= 0 and tslot < entry.targets.size() and TargetingManager.decode_player(int(entry.targets[tslot])) >= 0:
			return TargetingManager.decode_player(int(entry.targets[tslot]))
	return entry.controller_id


func _create_tokens(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var def: CardDefinition = null
	## "Create a token that's a copy of ~ / target creature / it" (CR 707.2): the token has the copiable values of the original.
	if fx.params.has("copy_of"):
		var cref := str(fx.params["copy_of"])
		var cid := 0
		if cref == "SELF":
			cid = entry.source_id
		elif cref == "TRIGGER_OBJECT":
			cid = int(entry.ctx.get("object_id", 0))
		elif cref.begins_with("TARGET_"):
			var cslot := int(cref.substr(7))
			if cslot >= 0 and cslot < entry.targets.size():
				cid = int(entry.targets[cslot])
		var csrc: GameObject = engine.state.objects.get(cid)
		if csrc != null and csrc.definition is CardDefinition:
			def = csrc.definition as CardDefinition
		elif cref.begins_with("TARGET_") and entry.ctx.get("target_definition") is CardDefinition:
			## The target was exiled earlier in this spell: its last known copiable values are used.
			def = entry.ctx["target_definition"] as CardDefinition
	elif fx.params.has("spec"):
		def = tokens.from_spec(fx.params["spec"])
	else:
		def = tokens.definition_for(str(fx.params.get("token", "")))
	if def == null:
		return
	var n := _value(engine, entry, source, fx.params.get("count", 1))
	## One maker, or every player ("Each player creates a 1/1 green Plant creature token").
	var makers: Array = [_acting_player(entry, fx)]
	if str(fx.params.get("for", "")) == "EACH_PLAYER":
		makers = []
		for tp in engine.state.players:
			if not tp.lost:
				makers.append(tp.player_id)
	elif str(fx.params.get("for", "")) == "EACH_PLAYER_EXCEPT_TARGET_CONTROLLER":
		makers = []
		for tp2 in engine.state.players:
			if not tp2.lost and tp2.player_id != int(entry.ctx.get("target_controller", -1)):
				makers.append(tp2.player_id)
	## "Each opponent creates a 1/1 white Human creature token." (Slaughter Specialist)
	elif str(fx.params.get("for", "")) == "EACH_OPPONENT":
		makers = []
		for tp3 in engine.state.players:
			if not tp3.lost and tp3.player_id != entry.controller_id:
				makers.append(tp3.player_id)
	var plan: Array = []
	for mk in makers:
		## Replacement statics change how many: Doubling Season, Anointed Procession, Parallel Lives ... (CR 614.1a)
		for _k in engine.tokens_to_create(int(mk), def.is_creature(), n):
			plan.append(mk)
	var made_creature_tokens: Array = []
	## Token with X/X: the size is X (Mirror-style "X 1/1"), set from the spell's X.
	var x_size := int(entry.ctx.get("x", 0))
	## "an X/X Shark token, where X is that spell's mana value": the size is a counted amount, not the spell's X.
	if fx.params.has("pt_amount"):
		x_size = _value(engine, entry, source, fx.params["pt_amount"])
	for maker in plan:
		var opts := {
			definition = def,
			is_token = true,
			controller_id = maker,
		}
		if bool(fx.params.get("tapped", false)):
			opts["tapped"] = true
		var obj: GameObject = engine.state.zones.create(maker, EngineEnums.ZoneId.BATTLEFIELD, opts)
		if obj == null:
			continue
		entry.ctx["last_created"] = obj.object_id
		var made_ids: Array = entry.ctx.get("created_ids", [])
		made_ids.append(obj.object_id)  ## "destroy all other creatures" and "each of those tokens fights ..." read these
		entry.ctx["created_ids"] = made_ids
		## "Create two 1/1 red Human creature tokens that are tapped and attacking." (CR 506.3: attacking, but never declared as
		## attackers - no attack triggers): the player the source attacks, during combat only.
		if bool(fx.params.get("attacking", false)):
			if engine.state.combat is CombatState:
				var acs := engine.state.combat as CombatState
				acs.attacker_ids.append(obj.object_id)
				var adef := acs.defending_player_id
				if source != null and acs.defenders.has(source.object_id):
					adef = int(acs.defenders[source.object_id])
				acs.defenders[obj.object_id] = adef
		if (bool(fx.params.get("pt_x", false)) or fx.params.has("pt_amount")) and x_size > 0:
			obj.counters["+1/+1"] = int(obj.counters.get("+1/+1", 0)) + x_size
		## Logged like any zone change so "enters" triggers and the History see tokens too.
		engine.state.log.append(EngineEnums.EventType.ZONE_CHANGE, entry.controller_id, {
			from_id = 0,
			to_id = obj.object_id,
			from_zone = -1,
			to_zone = EngineEnums.ZoneId.BATTLEFIELD,
			linked_from = 0,
		})
		if def.is_creature() and not made_creature_tokens.has(maker):
			made_creature_tokens.append(maker)
	## "Whenever you create one or more creature tokens": once per effect, for the player who made them.
	for tmaker in made_creature_tokens:
		engine.triggers.fire_player_event(engine, "TOKENS_CREATED", int(tmaker))


func _move_zone(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var dest := Query._zone_id(str(fx.params.get("to", "HAND")))
	var target_id := 0
	## "exile that creature" about the creature the trigger is about (Crystallization)
	if bool(fx.params.get("trigger_object", false)):
		target_id = int(entry.ctx.get("object_id", 0))
	else:
		var idx := int(fx.params.get("target", 0))
		if idx < 0 or idx >= entry.targets.size():
			return
		target_id = int(entry.targets[idx])
	var obj: GameObject = engine.state.objects.get(target_id)
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	entry.ctx["target_controller"] = obj.controller_id
	entry.ctx["target_power"] = engine.power_of(obj)
	entry.ctx["target_definition"] = obj.definition  ## a token copy of it can still be made after it left (Parallax Wave-style "each other player ...")
	var moved: GameObject = engine.state.zones.move(target_id, dest, obj.owner_id)
	## The card as it is now (CR 400.7), for "Return that card to the battlefield ... at the beginning of the next end step".
	if moved != null:
		entry.ctx["last_moved"] = moved.object_id
	## Imprint: a permanent remembers the cards it exiled (Duplicant reads the last creature card).
	if moved != null and dest == EngineEnums.ZoneId.EXILE:
		_remember_exiled(engine, entry, moved)


## Linked abilities (CR 607.2a): a permanent remembers the cards its own ability exiled, both for "return the exiled card" /
## imprint (GameObject.imprinted, RETURN_EXILED) and for "cards exiled with ~" (marks.exiled_with). Call it on the exiled card.
func _remember_exiled(engine: RulesEngine, entry: StackEntry, moved: GameObject) -> void:
	if moved == null or moved.zone != EngineEnums.ZoneId.EXILE:
		return
	moved.marks["exiled_with"] = entry.source_id
	var src: GameObject = engine.state.objects.get(entry.source_id)
	if src != null and src.zone == EngineEnums.ZoneId.BATTLEFIELD and not src.imprinted.has(moved.object_id):
		src.imprinted.append(moved.object_id)


## CR 610.3: exile the target until the source leaves the battlefield. If the source is already gone
## when this resolves, nothing is exiled.
func _exile_until_leaves(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var idx := int(fx.params.get("target", 0))
	if idx < 0 or idx >= entry.targets.size():
		return
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var obj: GameObject = engine.state.objects.get(int(entry.targets[idx]))
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var moved: GameObject = engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.EXILE, obj.owner_id)
	if moved == null:
		return
	var linked: Array = engine.state.exile_links.get(source.object_id, [])
	linked.append(moved.object_id)
	engine.state.exile_links[source.object_id] = linked


func _counter_spell(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var idx := int(fx.params.get("target", 0))
	if idx < 0 or idx >= entry.targets.size():
		return
	var sid := int(entry.targets[idx])
	if not (engine.state.stack is MagicStack):
		return
	var stack := engine.state.stack as MagicStack
	for pending in stack.entries:
		if (pending as StackEntry).stack_id == sid and engine.cant_be_countered(engine.state.objects.get((pending as StackEntry).object_id)):
			return
	var found: StackEntry = stack.remove_by_stack_id(sid)
	if found == null:
		return
	if found.object_id == 0:
		return
	var obj: GameObject = engine.state.objects.get(found.object_id)
	if obj != null and obj.zone == EngineEnums.ZoneId.STACK:
		## "If that spell is countered this way, exile it instead of putting it into its owner's graveyard."
		var dest := EngineEnums.ZoneId.EXILE if bool(fx.params.get("exile", false)) else EngineEnums.ZoneId.GRAVEYARD
		engine.state.zones.move(obj.object_id, dest, obj.owner_id)


func _lose_life(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	## "Loses half their life, rounded up." (Quietus Spike): worked out for each player who loses it.
	var half := ""
	var raw_n: Variant = fx.params.get("n", 0)
	if raw_n is Dictionary and str((raw_n as Dictionary).get("expr", "")).begins_with("HALF_LIFE"):
		half = str((raw_n as Dictionary)["expr"])
	var n := 1 if half != "" else _value(engine, entry, engine.state.objects.get(entry.source_id), raw_n)
	## Archfiend of Despair: each player loses as much as they already lost this turn.
	var as_much_as_lost := bool(fx.params.get("as_lost_this_turn", false))
	if n <= 0 and not as_much_as_lost:
		return
	var pids: Array = []
	if fx.params.has("who"):
		pids = _players_for(engine, entry, str(fx.params["who"]))
	else:
		var idx := int(fx.params.get("target", 0))
		if idx < 0 or idx >= entry.targets.size():
			return
		var tid := int(entry.targets[idx])
		var tp := TargetingManager.decode_player(tid)
		if tp >= 0:
			pids = [tp]
		else:
			var obj: GameObject = engine.state.objects.get(tid)
			if obj != null:
				pids = [obj.controller_id]
	for pid in pids:
		if pid < 0 or pid >= engine.state.players.size():
			continue
		if as_much_as_lost:
			n = engine.state.players[pid].life_lost_this_turn
			if n <= 0:
				continue
		if half != "":
			var lf := maxi(0, int(engine.state.players[pid].life))
			n = (lf + 1) / 2 if half == "HALF_LIFE_UP" else lf / 2
			if n <= 0:
				continue
		engine.state.players[pid].life -= n
		entry.ctx["life_lost"] = int(entry.ctx.get("life_lost", 0)) + n
		engine.state.log.append(EngineEnums.EventType.LIFE_CHANGE, entry.controller_id, {
			to_player = pid,
			amount = n,
		})
	if engine.sba != null:
		engine.sba.check(engine)


func _deal_damage(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var n := _value(engine, entry, source, fx.params.get("n", 0))
	if n <= 0:
		return
	## "Whenever ~ blocks or becomes blocked by a creature, ~ deals 2 damage to that creature." (Inferno Elemental): the creature
	## it blocks, or each creature blocking it.
	if bool(fx.params.get("combat_partner", false)):
		var partners: Array = []
		if entry.ctx.has("attacker_id"):
			partners.append(int(entry.ctx["attacker_id"]))
		for bid in entry.ctx.get("blocker_ids", []):
			partners.append(int(bid))
		for pid2 in partners:
			var po: GameObject = engine.state.objects.get(pid2)
			if po != null and po.zone == EngineEnums.ZoneId.BATTLEFIELD and (source == null or po.object_id != source.object_id):
				engine.damage_object(source if source != null else _ref(entry, null), po, n)
		if engine.sba != null:
			engine.sba.check(engine)
		return
	## Stuffy Doll: "{T}: ~ deals 1 damage to itself." (it is both the source and the creature dealt damage)
	if bool(fx.params.get("to_self", false)):
		if source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD:
			engine.damage_object(source, source, n)
			if engine.sba != null:
				engine.sba.check(engine)
		return
	## "~ deals 2 damage to it" (the creature that set the trigger off).
	if bool(fx.params.get("trigger_object", false)):
		var hit: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
		if hit != null and hit.zone == EngineEnums.ZoneId.BATTLEFIELD:
			engine.damage_object(source if source != null else _ref(entry, null), hit, n)
			if engine.sba != null:
				engine.sba.check(engine)
		return
	## Wayta-style "deals that much damage": the damage comes from the creature that was dealt it.
	if bool(fx.params.get("from_trigger_object", false)):
		var dealer: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
		if dealer != null:
			source = dealer
	if fx.params.has("who"):
		for pid in _players_for(engine, entry, str(fx.params["who"])):
			_damage_player(engine, entry, pid, n)
		return
	var idx := int(fx.params.get("target", 0))
	if idx < 0 or idx >= entry.targets.size():
		return
	var tid := int(entry.targets[idx])
	var pid2 := TargetingManager.decode_player(tid)
	if pid2 >= 0 and pid2 < engine.state.players.size():
		_damage_player(engine, entry, pid2, n)
		return
	var obj: GameObject = engine.state.objects.get(tid)
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var dealt := engine.damage_object(source if source != null else _ref(entry, null), obj, n)
	## ("You gain life equal to the damage dealt this way.")
	entry.ctx["damage_dealt"] = int(entry.ctx.get("damage_dealt", 0)) + dealt
	## Lethal damage is a state-based action (CR 704.5g), so indestructible is respected.
	if engine.sba != null:
		engine.sba.check(engine)


func _damage_player(engine: RulesEngine, entry: StackEntry, pid: int, n: int) -> void:
	## (a spell's damage comes from the spell on the stack: its card in hand was another object, CR 400.7)
	var dmg_src := entry.object_id if entry.kind == StackEntry.Kind.SPELL and engine.state.objects.has(entry.object_id) else entry.source_id
	n = engine.apply_prevention(null, pid, n, dmg_src)
	if n <= 0:
		return
	engine.state.players[pid].life -= n
	var dsrc: GameObject = engine.state.objects.get(dmg_src)
	engine.kw.note_player_damaged(pid, dsrc, false)
	engine.state.log.append(EngineEnums.EventType.DAMAGE, entry.controller_id, {
		to_player = pid,
		amount = n,
		object_id = dmg_src,
	})
	entry.ctx["damage_dealt"] = int(entry.ctx.get("damage_dealt", 0)) + n
	## Lifelink applies to any damage its source deals (CR 702.15b), not only combat damage.
	if dsrc != null:
		engine._apply_lifelink(dsrc, n)
	if engine.sba != null:
		engine.sba.check(engine)


## "deals N damage to each other creature".
## "~ deals 3 damage divided as you choose among one, two, or three targets" (Arc Lightning, Forked Bolt, Monstrous Onslaught).
## The targets and the split are chosen together as the spell resolves (the rules ask for the targets when it is cast).
func _damage_divided(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var total := _value(engine, entry, source, fx.params.get("n", 0))
	if total <= 0:
		return
	var creatures_only := str(fx.params.get("pool", "ANY")) == "CREATURE"
	var max_targets := int(fx.params.get("max", 0))
	var pid := entry.controller_id
	var options: Array = []
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	var rivals_first: Array = []
	var mine: Array = []
	for oid in bf.object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or not (o.definition is CardDefinition) or not (engine.is_creature_now(o) or (not creatures_only and engine.is_planeswalker_now(o))):
			continue
		var opt := {"value": o.object_id, "label": (o.definition as CardDefinition).name, "lethal": maxi(0, engine.toughness_of(o) - o.damage_marked),
			"detail": "%s %d/%d" % [(o.definition as CardDefinition).type_line, engine.power_of(o), engine.toughness_of(o)]}
		(mine if o.controller_id == pid else rivals_first).append(opt)
	var players: Array = []
	if not creatures_only:
		for p in engine.state.players:
			if not p.lost:
				players.append({"value": TargetingManager.encode_player(p.player_id), "label": "You" if p.player_id == pid else str(p.name),
					"detail": "%d life" % p.life, "lethal": 0, "player": true})
	options = rivals_first + players + mine
	if options.is_empty():
		return
	## What the bot (or a declined question) does: lethal to the rival's creatures that can be killed, the rest at the rival.
	var auto := {}
	var left := total
	var used := 0
	for opt2 in rivals_first:
		if left <= 0 or (max_targets > 0 and used >= max_targets):
			break
		var need := int((opt2 as Dictionary).lethal)
		if need > 0 and need <= left:
			auto[int((opt2 as Dictionary).value)] = need
			left -= need
			used += 1
	if left > 0:
		var fallback_id := 0
		for pl in players:
			if int((pl as Dictionary).value) != TargetingManager.encode_player(pid):
				fallback_id = int((pl as Dictionary).value)
				break
		if fallback_id == 0 and not rivals_first.is_empty():
			fallback_id = int((rivals_first[0] as Dictionary).value)
		if fallback_id == 0 and not options.is_empty():
			fallback_id = int((options[0] as Dictionary).value)
		if auto.has(fallback_id) or max_targets <= 0 or used < max_targets:
			auto[fallback_id] = int(auto.get(fallback_id, 0)) + left
		elif not auto.is_empty():
			var first_key: Variant = auto.keys()[0]
			auto[first_key] = int(auto[first_key]) + left
	var ans := _ask_distribution(engine, entry, pid, "divide_%d" % entry.cursor, "Divide %d damage%s." % [total, " among up to %d targets" % max_targets if max_targets > 0 else ""], total, options, max_targets, auto)
	if ans.s == "paused":
		return
	var split: Dictionary = ans.value if ans.s == "picked" else auto
	for k in split.keys():
		var amount := int(split[k])
		if amount <= 0:
			continue
		var who := TargetingManager.decode_player(int(k))
		if who >= 0:
			_damage_player(engine, entry, who, amount)
			continue
		var victim: GameObject = engine.state.objects.get(int(k))
		if victim != null and victim.zone == EngineEnums.ZoneId.BATTLEFIELD:
			engine.damage_object(source if source != null else _ref(entry, null), victim, amount)
	if engine.sba != null:
		engine.sba.check(engine)


## Asks `pid` to divide `total` among `options` ({value, label, detail, lethal, player}); the answer is kept in entry.choices.
## Like _ask: {s: "picked", value: {id: amount}} / "paused" (the game waits) / "auto" (nobody to ask).
func _ask_distribution(engine: RulesEngine, entry: StackEntry, pid: int, link: String, prompt: String, total: int, options: Array, max_targets: int, default_split: Dictionary) -> Dictionary:
	if entry.choices.has(link):
		return {"s": "picked", "value": entry.choices[link]}
	if options.is_empty() or not engine.interactive_seats.has(pid):
		return {"s": "auto"}
	var dec := PlayerDecision.new()
	dec.decision_id = engine.state.next_stack_id
	dec.kind = &"DISTRIBUTE"
	dec.player_id = pid
	dec.stack_id = entry.stack_id
	dec.link = link
	dec.prompt = prompt
	dec.total = total
	dec.max_targets = max_targets
	dec.min_count = 0
	dec.max_count = total
	for o in options:
		dec.candidates.append(int(o.get("value")))
		dec.info[str(o.get("value"))] = {"label": str(o.get("label", "")), "detail": str(o.get("detail", "")), "lethal": int(o.get("lethal", 0)), "player": bool(o.get("player", false))}
	var auto_str := {}
	for k in default_split.keys():
		auto_str[str(k)] = default_split[k]
	dec.info["default"] = auto_str
	engine.state.pending_decision = dec
	engine.state.mode = EngineEnums.EngineMode.AWAITING_DECISION
	engine.state.awaiting = {player_id = pid, type = &"decision", decision_id = dec.decision_id}
	return {"s": "paused"}


func _deal_damage_each(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var n := _value(engine, entry, source, fx.params.get("n", 0))
	if n <= 0:
		return
	var src := source if source != null else _ref(entry, null)
	for obj in _each(engine, entry, source, fx.params.get("query", {})):
		## "If a creature dealt damage this way would die this turn, exile it instead." (Anger of the Gods)
		if bool(fx.params.get("exile_if_dies", false)):
			(obj as GameObject).marks["exile_if_dies_turn"] = engine.state.turn_number
		engine.damage_object(src, obj, n)
	if engine.sba != null:
		engine.sba.check(engine)


## CR 119.3: gaining life. With no `target` the effect's controller gains it.
func _gain_life(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var n := _value(engine, entry, source, fx.params.get("n", 0))
	if n <= 0:
		return
	var pids: Array = [entry.controller_id]
	if fx.params.has("who"):
		pids = _players_for(engine, entry, str(fx.params["who"]))
	elif fx.params.has("target"):
		var idx := int(fx.params.get("target", 0))
		if idx < 0 or idx >= entry.targets.size():
			return
		var tid := int(entry.targets[idx])
		var tp := TargetingManager.decode_player(tid)
		if tp >= 0:
			pids = [tp]
		else:
			var obj: GameObject = engine.state.objects.get(tid)
			if obj == null:
				return
			pids = [obj.controller_id]
	for pid in pids:
		if pid < 0 or pid >= engine.state.players.size():
			continue
		if life_gain_blocked(engine, pid):
			continue
		var gained := n * life_gain_mult(engine, pid) + life_gain_bonus(engine, pid)
		engine.state.players[pid].life += gained
		engine.state.log.append(EngineEnums.EventType.LIFE_CHANGE, pid, {
			to_player = pid,
			amount = n,
			gain = true,
		})


## CR 701.7: destroy puts the permanent into its owner's graveyard unless it has indestructible (CR 702.12b).
func _destroy(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var idx := int(fx.params.get("target", 0))
	var obj: GameObject
	if bool(fx.params.get("trigger_object", false)):
		## "Whenever ~ deals combat damage to a creature, destroy that creature."
		obj = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
	elif bool(fx.params.get("self", false)):
		## "When you draw a card, destroy ~." (Fasting): the source itself.
		obj = engine.state.objects.get(entry.source_id)
	else:
		if idx < 0 or idx >= entry.targets.size():
			return
		obj = engine.state.objects.get(int(entry.targets[idx]))
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	entry.ctx["target_controller"] = obj.controller_id
	if obj.definition is CardDefinition:
		entry.ctx["target_mv"] = (obj.definition as CardDefinition).cmc
	if bool(fx.params.get("no_regen", false)):
		obj.marks["no_regen_turn"] = engine.state.turn_number
	engine.destroy_permanent(obj)


## A temporary +X/+Y (layer 7c) and keywords (layer 6) on the affected objects (CR 611.2).
## The effect follows those objects only; a new object id after a zone change is not affected (CR 400.7).
func _pump(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var objs := _affected(engine, entry, source, fx)
	if objs.is_empty():
		return
	var effect := ContinuousEffect.new()
	for o in objs:
		effect.object_ids.append((o as GameObject).object_id)
	effect.source_id = entry.source_id
	effect.controller_id = entry.controller_id
	effect.timestamp = engine.state.next_timestamp
	engine.state.next_timestamp += 1
	effect.power = _value(engine, entry, source, fx.params.get("power", 0))
	effect.toughness = _value(engine, entry, source, fx.params.get("toughness", 0))
	effect.until_eot = str(fx.params.get("duration", "END_OF_TURN")) == "END_OF_TURN"
	## "... until your next turn" (CR 611.2b): it lasts through the other players' turns.
	if str(fx.params.get("duration", "")) == "UNTIL_YOUR_NEXT_TURN":
		effect.until_turn_of = entry.controller_id
	var kws: Variant = fx.params.get("keywords", [])
	if kws is Array:
		for kw in kws:
			effect.add_keywords.append(str(kw))
	## 'Until end of turn, target creature gains "When this creature dies, return it to the battlefield tapped under its owner's
	## control."' (layer 6: the quoted ability is the creature's own while the effect lasts)
	if str(fx.params.get("grant_text", "")) != "":
		effect.add_abilities.append_array(LayerManager.granted_abilities(str(fx.params["grant_text"])))
	## "Target creature loses flying until end of turn." (layer 6, CR 613.1f)
	var lkws: Variant = fx.params.get("lose_keywords", [])
	if lkws is Array:
		for lkw in lkws:
			effect.remove_keywords.append(str(lkw))
	## "Until end of turn, target creature loses all abilities and becomes a blue Frog with base power and toughness 1/1."
	## (layer 6 lose_all; layer 7b base_pt; layer 4 set_subtypes - it's a Frog instead of its other creature types - or
	## add_subtypes "in addition to its other types"; layer 5 set_colors)
	effect.lose_all = bool(fx.params.get("lose_all", false))
	var bpt: Variant = fx.params.get("base_pt", [])
	if bpt is Array and (bpt as Array).size() == 2:
		effect.sets_power = true
		effect.set_power = int(bpt[0])
		effect.sets_toughness = true
		effect.set_toughness = int(bpt[1])
	for sst in fx.params.get("set_subtypes", []):
		effect.set_subtypes.append(str(sst))
	for ast in fx.params.get("add_subtypes", []):
		effect.add_subtypes.append(str(ast))
	var scols: Variant = fx.params.get("set_colors", [])
	if scols is Array and not (scols as Array).is_empty() and effect.until_eot:
		for co in objs:
			(co as GameObject).color_override = PackedStringArray(scols)
			(co as GameObject).marks["color_eot"] = true
	engine.state.effects.append(effect)
	## A negative toughness can kill it (CR 704.5f).
	if engine.sba != null:
		engine.sba.check(engine)


func _set_tapped(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect, tap: bool) -> void:
	if bool(fx.params.get("self", false)):
		var me: GameObject = engine.state.objects.get(entry.source_id)
		if me != null and me.zone == EngineEnums.ZoneId.BATTLEFIELD:
			me.tapped = tap
		return
	if bool(fx.params.get("trigger_object", false)):
		var to: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
		if to != null and to.zone == EngineEnums.ZoneId.BATTLEFIELD:
			to.tapped = tap
		return
	var idx := int(fx.params.get("target", 0))
	if idx < 0 or idx >= entry.targets.size():
		return
	var obj: GameObject = engine.state.objects.get(int(entry.targets[idx]))
	if obj != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
		obj.tapped = tap


func _pause_yes_no(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect, link: String) -> void:
	var dec := PlayerDecision.new()
	dec.decision_id = engine.state.next_stack_id
	dec.kind = &"OPTIONAL_YES_NO"
	dec.player_id = entry.controller_id
	dec.stack_id = entry.stack_id
	dec.link = link
	dec.prompt = str(fx.params.get("prompt", "You may."))
	dec.optional = true
	dec.min_count = 0
	dec.max_count = 1
	engine.state.pending_decision = dec
	engine.state.mode = EngineEnums.EngineMode.AWAITING_DECISION
	engine.state.awaiting = {
		player_id = entry.controller_id,
		type = &"decision",
		decision_id = dec.decision_id,
	}


func _pause_choice(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect, link: String) -> void:
	var options: Array = []
	var raw: Variant = fx.params.get("options", [])
	if raw is Array:
		options = raw
	var dec := PlayerDecision.new()
	dec.decision_id = engine.state.next_stack_id
	dec.kind = StringName(str(fx.params.get("choice", "CHOOSE")))
	dec.player_id = entry.controller_id
	dec.stack_id = entry.stack_id
	dec.link = link
	dec.prompt = str(fx.params.get("prompt", "Choose."))
	dec.optional = bool(fx.params.get("optional", false))
	dec.min_count = 0 if dec.optional else 1
	dec.max_count = 1
	dec.candidates = options.duplicate()
	engine.state.pending_decision = dec
	engine.state.mode = EngineEnums.EngineMode.AWAITING_DECISION
	engine.state.awaiting = {
		player_id = entry.controller_id,
		type = &"decision",
		decision_id = dec.decision_id,
	}


func _set_characteristics(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	## "Target creature has base power and toughness 1/1 until end of turn": the subject is the chosen target.
	if fx.params.has("target"):
		var tidx := int(fx.params["target"])
		source = engine.state.objects.get(int(entry.targets[tidx])) if tidx >= 0 and tidx < entry.targets.size() else null
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var need := str(fx.params.get("if_subtype", ""))
	if need != "":
		if engine.layers == null or not engine.layers.has_subtype(engine.state, source, need):
			return
	var effect := ContinuousEffect.new()
	effect.object_ids = [source.object_id]
	effect.source_id = source.object_id
	effect.controller_id = entry.controller_id
	effect.timestamp = engine.state.next_timestamp
	engine.state.next_timestamp += 1
	var duration := str(fx.params.get("duration", "PERMANENT"))
	effect.until_eot = duration == "END_OF_TURN"
	var subs: Variant = fx.params.get("subtypes", [])
	if subs is Array:
		for s in subs:
			## "$chosen": the creature type just chosen (Mistform Wall: "becomes the creature type of your choice").
			var sub := str(s)
			if sub == "$chosen":
				sub = source.chosen_type if source != null else ""
				if sub == "":
					continue
			effect.set_subtypes.append(sub)
	if fx.params.has("power"):
		effect.sets_power = true
		effect.set_power = int(fx.params.get("power", 0))
	if fx.params.has("toughness"):
		effect.sets_toughness = true
		effect.set_toughness = int(fx.params.get("toughness", 0))
	var kws: Variant = fx.params.get("keywords", [])
	if kws is Array:
		for kw in kws:
			effect.add_keywords.append(str(kw))
	var gains: Variant = fx.params.get("gain_abilities", [])
	if gains is Array:
		effect.gain_ability_ids = (gains as Array).duplicate()
	engine.state.effects.append(effect)


func _exile_top(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	## "Exile the top X cards of your library." (n may be an amount like X)
	var n := _value(engine, entry, engine.state.objects.get(entry.source_id), fx.params.get("n", 1))
	var pids: Array = [entry.controller_id]
	if fx.params.has("who"):
		pids = _players_for(engine, entry, str(fx.params["who"]))
	for pid in pids:
		_exile_top_of(engine, entry, fx, int(pid), n)


func _exile_top_of(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect, pid: int, n: int) -> void:
	var may_play := str(fx.params.get("may_play", ""))
	for _i in n:
		var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
		if lib == null or lib.is_empty():
			return
		var top_id := int(lib.object_ids[0])
		var moved: GameObject = engine.state.zones.move(top_id, EngineEnums.ZoneId.EXILE, pid)
		if moved != null and may_play in ["END_OF_TURN", "NEXT_TURN"]:
			## "Exile the top card of target opponent's library. You may play it this turn.": you play it, not its owner.
			moved.may_play_controller = entry.controller_id
			if may_play == "NEXT_TURN":
				moved.marks["keep_until"] = engine.state.turn_number + engine.state.players.size() + 1
		## "cards exiled with ~": remembered so a later permission (Theater of Horrors) can find them.
		if moved != null and bool(fx.params.get("link", false)):
			moved.marks["exiled_with"] = entry.source_id


func _put_counter(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var cname := str(fx.params.get("name", "+1/+1"))
	var n := _value(engine, entry, source, fx.params.get("n", 1))
	for obj in _affected(engine, entry, source, fx):
		## (through replacement statics: Doubling Season, Hardened Scales ...; Darksteel Angel's "can't have ... put on them")
		var put := engine.add_counters(obj, cname, n)
		## "Whenever you put one or more +1/+1 counters on ~" (Exemplar of Light).
		if cname == "+1/+1" and put > 0 and engine.triggers != null:
			engine.triggers.fire_object_event(engine, "COUNTERS_PUT", obj, {player_id = obj.controller_id})
		## "When this Class becomes level 2, ..." (CR 716): a Class is level 1 plus its level counters.
		if cname == "level" and put > 0 and engine.triggers != null:
			engine.triggers.fire_class_level(engine, obj, 1 + int(obj.counters.get("level", 0)))


## Draws `n` cards for `pid`. A card with dredge in their graveyard may replace each draw (CR 702.52a): the player
## is asked first. Returns false while the game waits for the answer; progress is kept in entry.choices so the effect
## picks up where it stopped.
func _draw_cards(engine: RulesEngine, entry: StackEntry, pid: int, n: int) -> bool:
	var key := "drawn_%d_%d" % [entry.cursor, pid]
	var done := int(entry.choices.get(key, 0))
	while done < n:
		var opts := dredge_options(engine, pid)
		if not opts.is_empty():
			var ans := _ask(engine, entry, pid, "dredge_%d_%d_%d" % [entry.cursor, pid, done], "Dredge instead of drawing? Pick a card to return (or decline to draw).", opts, true)
			if ans.s == "paused":
				entry.choices[key] = done
				return false
			if ans.s == "picked":
				engine.kw.do_dredge(pid, int(ans.value))
				done += 1
				continue
		engine.draw_card(pid)
		done += 1
	entry.choices[key] = done
	return true


## Choices {value, label, detail} for dredging in place of a draw; empty when the seat isn't a person.
func dredge_options(engine: RulesEngine, pid: int) -> Array:
	var out: Array = []
	if not engine.interactive_seats.has(pid):
		return out
	for opt in engine.kw.dredge_cards(pid):
		var o := _card_option(engine, int(opt.id))
		o["label"] = "Dredge %d: %s" % [int(opt.n), str(o.get("label", "card"))]
		o["detail"] = "Mill %d cards, then return it to your hand instead of drawing.\n%s" % [int(opt.n), str(o.get("detail", ""))]
		out.append(o)
	return out


# --- Asking the player ---------------------------------------------------------------------
## Asks `pid` to pick one of `options` ({value, label, detail}). Returns {"s": status, "value": v}:
##   "picked"   the player chose `value`
##   "declined" the player passed on an optional choice
##   "paused"   the game now waits for the answer; the effect must return before changing anything
##   "auto"     nobody to ask (rival or no options): the effect decides itself
## Answers are kept in entry.choices under `link`, so running the effect again after the answer finds them.
func _ask(engine: RulesEngine, entry: StackEntry, pid: int, link: String, prompt: String, options: Array, optional: bool = false, kind: String = "PICK") -> Dictionary:
	if entry.choices.has(link):
		var got: Variant = entry.choices[link]
		if got is bool:
			return {"s": "picked" if got else "declined", "value": got}
		return {"s": "picked", "value": got}
	if options.is_empty() or not engine.interactive_seats.has(pid):
		return {"s": "auto"}
	var dec := PlayerDecision.new()
	dec.decision_id = engine.state.next_stack_id
	dec.kind = StringName(kind)
	dec.player_id = pid
	dec.stack_id = entry.stack_id
	dec.link = link
	dec.prompt = prompt
	dec.optional = optional
	dec.min_count = 0 if optional else 1
	dec.max_count = 1
	for o in options:
		dec.candidates.append(o.get("value"))
		dec.info[str(o.get("value"))] = {"label": str(o.get("label", o.get("value"))), "detail": str(o.get("detail", ""))}
	engine.state.pending_decision = dec
	engine.state.mode = EngineEnums.EngineMode.AWAITING_DECISION
	engine.state.awaiting = {player_id = pid, type = &"decision", decision_id = dec.decision_id}
	return {"s": "paused"}


func _ask_yes_no(engine: RulesEngine, entry: StackEntry, pid: int, link: String, prompt: String, show_ids: Array = []) -> Dictionary:
	if entry.choices.has(link):
		return {"s": "picked", "value": bool(entry.choices[link])}
	if not engine.interactive_seats.has(pid):
		return {"s": "auto"}
	var dec := PlayerDecision.new()
	dec.decision_id = engine.state.next_stack_id
	dec.kind = &"OPTIONAL_YES_NO"
	dec.player_id = pid
	dec.stack_id = entry.stack_id
	dec.link = link
	dec.prompt = prompt
	dec.show_ids = show_ids.duplicate()
	dec.optional = true
	dec.min_count = 0
	dec.max_count = 1
	engine.state.pending_decision = dec
	engine.state.mode = EngineEnums.EngineMode.AWAITING_DECISION
	engine.state.awaiting = {player_id = pid, type = &"decision", decision_id = dec.decision_id}
	return {"s": "paused"}


## {value, label, detail} for choosing a card.
func _card_option(engine: RulesEngine, oid: int) -> Dictionary:
	var c: GameObject = engine.state.objects.get(oid)
	var def := c.definition as CardDefinition if c != null and c.definition is CardDefinition else null
	if def == null:
		return {"value": oid, "label": "Card", "detail": ""}
	var rules := def.oracle_text.replace("\n", " ")
	if rules.length() > 170:
		rules = rules.substr(0, 167) + "..."
	return {"value": oid, "label": def.name, "detail": ("%s  %s\n%s" % [def.mana_cost, def.type_line, rules]).strip_edges()}


func _name_of(engine: RulesEngine, oid: int) -> String:
	var c: GameObject = engine.state.objects.get(oid)
	return (c.definition as CardDefinition).name if c != null and c.definition is CardDefinition else "the card"


## Kinship: the card (from its printed type line) shares a creature type with the permanent (as it is now); changeling has them all.
func _shares_creature_type(engine: RulesEngine, card: GameObject, perm: GameObject) -> bool:
	if not (card.definition is CardDefinition) or not (perm.definition is CardDefinition):
		return false
	var cdef := card.definition as CardDefinition
	if not cdef.type_line.contains("Creature") and not cdef.type_line.contains("Kindred") and not cdef.type_line.contains("Tribal"):
		return false
	var card_subs: Array = []
	if cdef.type_line.contains("—"):
		for w in cdef.type_line.split("—")[1].strip_edges().split(" ", false):
			card_subs.append(str(w))
	var card_all := cdef.keywords.has("Changeling")
	var perm_all := engine.has_keyword(perm, "Changeling")
	var perm_subs: Array = []
	var snap_subs: Variant = engine.layers.snapshot(engine.state, perm).get("subtypes", PackedStringArray()) if engine.layers != null else PackedStringArray()
	for s in snap_subs:
		perm_subs.append(str(s))
	if (card_all and not perm_subs.is_empty()) or (perm_all and not card_subs.is_empty()) or (card_all and perm_all):
		return true
	for s2 in card_subs:
		if perm_subs.has(s2):
			return true
	return false


# --- Keyword actions ------------------------------------------------------------------------

func _spawn_token(engine: RulesEngine, pid: int, def: CardDefinition) -> GameObject:
	var obj: GameObject = engine.state.zones.create(pid, EngineEnums.ZoneId.BATTLEFIELD, {definition = def, is_token = true, controller_id = pid})
	if obj != null:
		engine.state.log.append(EngineEnums.EventType.ZONE_CHANGE, pid, {
			from_id = 0, to_id = obj.object_id, from_zone = -1, to_zone = EngineEnums.ZoneId.BATTLEFIELD, linked_from = 0,
		})
	return obj


func _permanents_of(engine: RulesEngine, pid: int, kind: String = "") -> Array:
	var out: Array = []
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return out
	for oid in bf.object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or o.controller_id != pid or not (o.definition is CardDefinition):
			continue
		if kind != "" and not (o.definition as CardDefinition).type_line.to_lower().contains(kind.to_lower()):
			continue
		out.append(o)
	return out


## Sacrifice N (CR 701.17): each affected player picks their own. The rival gives up its cheapest first.
func _sacrifice(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var n := int(fx.params.get("n", 1))
	if bool(fx.params.get("self", false)):
		## "Sacrifice ~" as an effect.
		if source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD:
			source.marks["sacrificed"] = true
			engine.state.zones.move(source.object_id, EngineEnums.ZoneId.GRAVEYARD, source.owner_id)
			if engine.sba != null:
				engine.sba.check(engine)
		return
	var plan := {}
	for pid in _players_for(engine, entry, str(fx.params.get("who", "EACH_OPPONENT"))):
		var mine := _permanents_of(engine, int(pid), str(fx.params.get("type", "")))
		## A full query ("another artifact or creature") narrows what can be sacrificed.
		var sq: Variant = fx.params.get("query", null)
		if sq is Dictionary:
			mine = mine.filter(func(o: GameObject) -> bool: return Query._matches(o, source, sq as Dictionary))
		var chosen: Array = []
		for i in mini(n, mine.size()):
			var options: Array = []
			for o in mine:
				if not chosen.has(o.object_id):
					options.append(_card_option(engine, o.object_id))
			var ans := _ask(engine, entry, int(pid), "sac_%d_%d" % [pid, i], "Sacrifice a permanent (%d of %d)." % [i + 1, n], options)
			if ans.s == "paused":
				return
			if ans.s == "picked":
				chosen.append(int(ans.value))
			else:
				var worst: GameObject = null
				var worst_score := 1000000
				for o2 in mine:
					if chosen.has(o2.object_id):
						continue
					var d2 := o2.definition as CardDefinition
					var sc := -1 if o2.is_token else d2.cmc * 2 + engine.power_of(o2) + (6 if d2.is_land() else 0)
					if sc < worst_score:
						worst_score = sc
						worst = o2
				if worst != null:
					chosen.append(worst.object_id)
		plan[pid] = chosen
	var gone := 0
	for pid in plan.keys():
		for oid in plan[pid]:
			var o3: GameObject = engine.state.objects.get(int(oid))
			if o3 != null and o3.zone == EngineEnums.ZoneId.BATTLEFIELD:
				gone += 1
				o3.marks["sacrificed"] = true
				engine.state.zones.move(o3.object_id, EngineEnums.ZoneId.HAND if str(fx.params.get("to", "")) == "HAND" else (EngineEnums.ZoneId.EXILE if str(fx.params.get("to", "")) == "EXILE" else EngineEnums.ZoneId.GRAVEYARD), o3.owner_id)
	entry.ctx["sacrificed"] = gone  ## "... for each creature sacrificed this way"
	if engine.sba != null:
		engine.sba.check(engine)


## Proliferate (CR 701.34): your good counters and your opponents' bad ones grow by one.
func _proliferate(engine: RulesEngine, entry: StackEntry) -> void:
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf != null:
		for oid in bf.object_ids:
			var o: GameObject = engine.state.objects.get(oid)
			if o == null:
				continue
			var mine := o.controller_id == entry.controller_id
			for k in o.counters.keys():
				if int(o.counters[k]) <= 0 or str(k) == "renowned":
					continue
				if mine != (str(k) == "-1/-1"):
					o.counters[k] = int(o.counters[k]) + 1
	for p in engine.state.players:
		if p.player_id != entry.controller_id and p.poison > 0:
			p.poison += 1


## Explore (CR 701.44): reveal the top card. A land goes to your hand; otherwise the creature gets a
## +1/+1 counter and you may put the card into your graveyard.
func _explore(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect = null) -> void:
	## A Map token: "Target creature you control explores."
	if fx != null and fx.params.has("target"):
		var tslot := int(fx.params["target"])
		source = engine.state.objects.get(int(entry.targets[tslot])) if tslot >= 0 and tslot < entry.targets.size() else null
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var pid := entry.controller_id
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	if lib == null or lib.is_empty():
		return
	var top_id := int(lib.object_ids[0])
	var top: GameObject = engine.state.objects.get(top_id)
	var def := top.definition as CardDefinition if top != null and top.definition is CardDefinition else null
	if def == null:
		return
	if def.is_land():
		engine.state.zones.move(top_id, EngineEnums.ZoneId.HAND, pid)
		return
	var ans := _ask_yes_no(engine, entry, pid, "explore_gy", "Explore: %s is not a land. Put it into your graveyard? (No leaves it on top.)" % def.name, [top_id])
	if ans.s == "paused":
		return
	source.counters["+1/+1"] = int(source.counters.get("+1/+1", 0)) + 1
	if ans.s == "picked" and bool(ans.value):
		engine.state.zones.move(top_id, EngineEnums.ZoneId.GRAVEYARD, pid)


## Amass N (CR 701.47): +N counters on your Army, making a 0/0 Army token first if you have none.
func _amass(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var n := _value(engine, entry, source, fx.params.get("n", 1))
	var army: GameObject = null
	for o in _permanents_of(engine, entry.controller_id, "Army"):
		army = o
		break
	if army == null:
		army = _spawn_token(engine, entry.controller_id, tokens.from_spec({"subtypes": ["Army"], "colors": ["B"], "p": "0", "t": "0"}))
	if army != null:
		army.counters["+1/+1"] = int(army.counters.get("+1/+1", 0)) + n


## Bolster N (CR 701.39): +N counters on the creature you control with the least toughness.
func _bolster(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var n := _value(engine, entry, source, fx.params.get("n", 1))
	var weakest: GameObject = null
	for o in _permanents_of(engine, entry.controller_id, "Creature"):
		if weakest == null or engine.toughness_of(o) < engine.toughness_of(weakest):
			weakest = o
	if weakest != null:
		weakest.counters["+1/+1"] = int(weakest.counters.get("+1/+1", 0)) + n


## Populate (CR 701.36): a copy of your token with the most power.
func _populate(engine: RulesEngine, entry: StackEntry) -> void:
	var best: GameObject = null
	for o in _permanents_of(engine, entry.controller_id, "Creature"):
		if o.is_token and (best == null or engine.power_of(o) > engine.power_of(best)):
			best = o
	if best != null:
		_spawn_token(engine, entry.controller_id, best.definition as CardDefinition)


## Fabricate N (CR 702.123): N +1/+1 counters on it, or N 1/1 Servo artifact creatures.
func _fabricate(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var n := int(fx.params.get("n", 1))
	var pid := entry.controller_id
	var nm := (source.definition as CardDefinition).name if source != null and source.definition is CardDefinition else "it"
	var ans := _ask_yes_no(engine, entry, pid, "fabricate", "Fabricate %d: put %d +1/+1 counter(s) on %s? (No creates %d Servo token(s).)" % [n, n, nm, n])
	if ans.s == "paused":
		return
	var counters := true if ans.s == "auto" else bool(ans.value)
	if counters and source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD:
		source.counters["+1/+1"] = int(source.counters.get("+1/+1", 0)) + n
		return
	for _i in n:
		_spawn_token(engine, pid, tokens.from_spec({"subtypes": ["Servo"], "colors": [], "p": "1", "t": "1", "artifact": true}))


## Cascade (CR 702.85): exile cards from the top until a nonland card with lesser mana value, cast it free.
func _cascade(engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	var pid := entry.controller_id
	var spell: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
	var limit := (spell.definition as CardDefinition).cmc if spell != null and spell.definition is CardDefinition else (source.definition as CardDefinition).cmc if source != null and source.definition is CardDefinition else 0
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	if lib == null:
		return
	if not entry.ctx.has("cas_done"):
		var skipped: Array = []
		var found_id := -1
		var guard := 0
		while not lib.object_ids.is_empty() and guard < 200:
			guard += 1
			var top: GameObject = engine.state.objects.get(lib.object_ids[0])
			if top == null:
				lib.object_ids.remove_at(0)
				continue
			var moved: GameObject = engine.state.zones.move(top.object_id, EngineEnums.ZoneId.EXILE, pid)
			if moved == null:
				break
			var def := moved.definition as CardDefinition if moved.definition is CardDefinition else null
			if def != null and not def.is_land() and def.cmc < limit:
				found_id = moved.object_id
				break
			skipped.append(moved.object_id)
		engine.state.rng.shuffle(skipped)
		for oid in skipped:
			engine.put_library_bottom(int(oid), pid)
		entry.ctx["cas_done"] = true
		entry.ctx["cas_found"] = found_id
	var fid := int(entry.ctx.get("cas_found", -1))
	var found: GameObject = engine.state.objects.get(fid)
	if found == null or found.zone != EngineEnums.ZoneId.EXILE:
		return
	var ans := _ask_yes_no(engine, entry, pid, "cascade_cast", "Cascade: cast %s without paying its mana cost? (No puts it on the bottom of your library.)" % _name_of(engine, fid), [fid])
	if ans.s == "paused":
		return
	var cast_it := true if ans.s == "auto" else bool(ans.value)
	if cast_it and engine.cast_free(pid, fid):
		return
	engine.put_library_bottom(fid, pid)


## Undying / persist (CR 702.93, 702.79): the creature that just died comes back with a counter.
func _return_self(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.GRAVEYARD or source.is_token:
		return
	var back: GameObject = engine.state.zones.move(source.object_id, EngineEnums.ZoneId.BATTLEFIELD, source.owner_id)
	if back != null:
		var cname := str(fx.params.get("name", "+1/+1"))
		back.counters[cname] = int(back.counters.get(cname, 0)) + 1


# --- Search, scry, fights, equipment -----------------------------------------------------

## "Search your library for a basic land card, put it onto the battlefield tapped, then shuffle."
## The game picks the card: for lands, a type you have fewer of, favouring your commander's colors.
func _search_library(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	## Several different cards ("a Forest card and a Plains card"): one search for each filter.
	if fx.params.has("filters"):
		var fi := 0
		for one_filter in fx.params["filters"]:
			var sub := AbilityEffect.new()
			sub.kind = fx.kind
			sub.params = fx.params.duplicate()
			sub.params.erase("filters")
			sub.params["filter"] = one_filter
			sub.params["n"] = 1
			sub.params["link_prefix"] = "f%d_" % fi
			sub.params["no_shuffle"] = fi < (fx.params["filters"] as Array).size() - 1
			_search_library(engine, entry, source, sub)
			if engine.state.mode == EngineEnums.EngineMode.AWAITING_DECISION:
				return
			fi += 1
		return
	var pid := _acting_player(entry, fx)
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	if lib == null:
		return
	var filt: Dictionary = fx.params.get("filter", {})
	## "... with mana value X or less" (Green Sun's Zenith-style): X as the spell was cast (or the "where X is" amount)
	if filt.has("mv_max_x"):
		filt = filt.duplicate()
		filt["mv_max"] = _value(engine, entry, source, filt["mv_max_x"])
		filt.erase("mv_max_x")
	## ("up to X cards": a counted amount)
	var want := _value(engine, entry, source, fx.params.get("n", 1))
	var dest := EngineEnums.ZoneId.BATTLEFIELD if str(fx.params.get("to", "HAND")) == "BATTLEFIELD" else EngineEnums.ZoneId.HAND
	var put_top := str(fx.params.get("to", "HAND")) == "TOP"
	var top_ids: Array = []
	var lprefix := str(fx.params.get("link_prefix", ""))
	var ref := _ref(entry, source)
	var shared_type := ""
	## A person at the table picks the card (one entry per card name; they may also decline to find one).
	if engine.interactive_seats.has(pid) and not bool(fx.params.get("same_type", false)):
		var picked: Array = []
		for i in want:
			var options: Array = []
			var seen := {}
			for oid in lib.object_ids:
				var cand0: GameObject = engine.state.objects.get(oid)
				if cand0 == null or picked.has(int(oid)) or not Query._matches(cand0, ref, filt):
					continue
				var nm := _name_of(engine, int(oid))
				if seen.has(nm):
					continue
				seen[nm] = true
				options.append(_card_option(engine, int(oid)))
			if options.is_empty():
				break
			var ans := _ask(engine, entry, pid, "%ssearch_%d" % [lprefix, i], "Search your library: choose a card (or decline to find nothing).", options, true)
			if ans.s == "paused":
				return
			if ans.s != "picked":
				break
			picked.append(int(ans.value))
		for pid_card in picked:
			if put_top:
				top_ids.append(int(pid_card))
				continue
			var got: GameObject = engine.state.zones.move(int(pid_card), dest, pid)
			if got != null and dest == EngineEnums.ZoneId.BATTLEFIELD and bool(fx.params.get("tapped", false)):
				got.tapped = true
		if not bool(fx.params.get("no_shuffle", false)):
			engine.shuffle_library(pid)
		_put_on_top(lib, top_ids)
		return
	for _i in want:
		var best_id := -1
		var best_score := -1000000
		for oid in lib.object_ids:
			var cand: GameObject = engine.state.objects.get(oid)
			if cand == null or top_ids.has(int(oid)) or not Query._matches(cand, ref, filt):
				continue
			## "that share a land type": the second land must share a basic land type with the first.
			if bool(fx.params.get("same_type", false)) and shared_type != "" and not (cand.definition as CardDefinition).type_line.contains(shared_type):
				continue
			var sc := _search_score(engine, pid, cand)
			if sc > best_score:
				best_score = sc
				best_id = int(oid)
		if best_id < 0:
			break
		var found_def := (engine.state.objects[best_id] as GameObject).definition as CardDefinition
		if bool(fx.params.get("same_type", false)) and shared_type == "":
			for bt in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
				if found_def.type_line.contains(bt):
					shared_type = bt
					break
		if put_top:
			top_ids.append(best_id)
			continue
		var moved: GameObject = engine.state.zones.move(best_id, dest, pid)
		if moved != null and dest == EngineEnums.ZoneId.BATTLEFIELD and bool(fx.params.get("tapped", false)):
			moved.tapped = true
	if not bool(fx.params.get("no_shuffle", false)):
		engine.shuffle_library(pid)
	_put_on_top(lib, top_ids)


## Cards a search found stay in the library; after the shuffle they go on top (the first found ends up topmost).
func _put_on_top(lib: Zone, ids: Array) -> void:
	for i in range(ids.size() - 1, -1, -1):
		if lib.object_ids.has(int(ids[i])):
			lib.object_ids.erase(int(ids[i]))
			lib.object_ids.insert(0, int(ids[i]))


func _search_score(engine: RulesEngine, pid: int, cand: GameObject) -> int:
	var def := cand.definition as CardDefinition if cand.definition is CardDefinition else null
	if def == null:
		return 0
	if not def.is_land():
		return def.cmc
	var identity := engine.commander_identity(pid)
	var score := 5
	for pair in [["Plains", "W"], ["Island", "U"], ["Swamp", "B"], ["Mountain", "R"], ["Forest", "G"]]:
		if def.type_line.contains(str(pair[0])):
			if identity.has(str(pair[1])):
				score += 10
			score -= 3 * _controlled_of_type(engine, pid, str(pair[0]))
	return score


func _controlled_of_type(engine: RulesEngine, pid: int, subtype: String) -> int:
	var n := 0
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return 0
	for oid in bf.object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o != null and o.controller_id == pid and o.definition is CardDefinition and (o.definition as CardDefinition).type_line.contains(subtype):
			n += 1
	return n


## Scry N (CR 701.22): see _look_at_top.
func _scry(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	_look_at_top(engine, entry, int(fx.params.get("n", 1)), false)


## CR 701.14: each creature deals damage equal to its power to the other. "one_sided": only `a` deals damage.
func _fight(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var a := _object_ref(engine, entry, source, fx.params.get("a", "SELF"))
	var b := _object_ref(engine, entry, source, fx.params.get("b", 0))
	if a == null or b == null or a.object_id == b.object_id:
		return
	if a.zone != EngineEnums.ZoneId.BATTLEFIELD or b.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var pa := engine.power_of(a)
	var pb := engine.power_of(b)
	engine.damage_object(a, b, pa)
	if not bool(fx.params.get("one_sided", false)):
		engine.damage_object(b, a, pb)
	if engine.sba != null:
		engine.sba.check(engine)


func _object_ref(engine: RulesEngine, entry: StackEntry, source: GameObject, ref: Variant) -> GameObject:
	if str(ref) == "SELF":
		return source
	## "that card" / "that land": the object that set the trigger off.
	if str(ref) == "TRIGGER_OBJECT":
		return engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
	var idx := int(ref)
	if idx < 0 or idx >= entry.targets.size():
		return null
	return engine.state.objects.get(int(entry.targets[idx]))


## Equip (CR 702.6): attach the source to the target creature.
func _attach(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var host: GameObject = null
	## "attach this Equipment to it": the creature that set the trigger off.
	if bool(fx.params.get("trigger_object", false)):
		host = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
	elif bool(fx.params.get("created", false)):
		## "When ~ enters, create a 1/1 white Soldier creature token, then attach ~ to it." (Ancestral Blade): the token just made
		var made: Array = entry.ctx.get("created_ids", [])
		if made.is_empty():
			return
		host = engine.state.objects.get(int(made[made.size() - 1]))
	else:
		var idx := int(fx.params.get("target", 0))
		if idx < 0 or idx >= entry.targets.size():
			return
		host = engine.state.objects.get(int(entry.targets[idx]))
	if host == null or host.zone != EngineEnums.ZoneId.BATTLEFIELD or not engine.is_creature_now(host):
		return
	source.attached_to = host.object_id


## "As ~ enters, choose a creature type": the player picks (the rival takes the type it has most of).
func _choose_type(engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	if source == null:
		return
	var pid := entry.controller_id
	var counts := {}
	for zid in [EngineEnums.ZoneId.LIBRARY, EngineEnums.ZoneId.HAND, EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.GRAVEYARD, EngineEnums.ZoneId.COMMAND]:
		var z: Zone = engine.state.zones.get_zone(zid, pid)
		if z == null:
			continue
		for oid in z.object_ids:
			var o: GameObject = engine.state.objects.get(oid)
			if o == null or o.owner_id != pid or not (o.definition is CardDefinition):
				continue
			var def := o.definition as CardDefinition
			if not def.is_creature():
				continue
			for t in Query._subtype_words(def.type_line):
				counts[str(t)] = int(counts.get(str(t), 0)) + 1
	var names: Array = counts.keys()
	names.sort_custom(func(a, b) -> bool: return int(counts[a]) > int(counts[b]) or (int(counts[a]) == int(counts[b]) and str(a) < str(b)))
	var options: Array = []
	for t in names:
		options.append({"value": str(t), "label": str(t), "detail": "%d of your cards" % int(counts[t])})
	var ans := _ask(engine, entry, pid, "chosen_type", "Choose a creature type.", options)
	if ans.s == "paused":
		return
	if ans.s == "picked":
		source.chosen_type = str(ans.value)
	elif not names.is_empty():
		source.chosen_type = str(names[0])


## Discover X (CR 701.57): exile cards from the top of your library until a nonland card with mana
## value X or less. You may cast it without paying its mana cost; if you don't (or can't) it goes to
## your hand. The rest go to the bottom of the library in a random order.
func _discover(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var x := _value(engine, entry, source, fx.params.get("n", 0))
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	if lib == null:
		return
	## The exile step runs once; a pause for the cast question re-runs this effect afterwards.
	if not entry.ctx.has("dc_done"):
		var skipped: Array = []
		var found_id := -1
		var guard := 0
		while not lib.object_ids.is_empty() and guard < 200:
			guard += 1
			var top: GameObject = engine.state.objects.get(lib.object_ids[0])
			if top == null:
				lib.object_ids.remove_at(0)
				continue
			var moved: GameObject = engine.state.zones.move(top.object_id, EngineEnums.ZoneId.EXILE, pid)
			if moved == null:
				break
			var def := moved.definition as CardDefinition if moved.definition is CardDefinition else null
			if def != null and not def.is_land() and def.cmc <= x:
				found_id = moved.object_id
				break
			skipped.append(moved.object_id)
		engine.state.rng.shuffle(skipped)
		for oid in skipped:
			var back: GameObject = engine.state.zones.move(int(oid), EngineEnums.ZoneId.LIBRARY, pid)
			if back != null:
				lib.object_ids.erase(back.object_id)
				lib.object_ids.append(back.object_id)
		entry.ctx["dc_done"] = true
		entry.ctx["dc_found"] = found_id
		var fd: GameObject = engine.state.objects.get(found_id)
		entry.ctx["dc_mv"] = (fd.definition as CardDefinition).cmc if fd != null and fd.definition is CardDefinition else x
	var fid := int(entry.ctx.get("dc_found", -1))
	var found: GameObject = engine.state.objects.get(fid)
	if found == null or found.zone != EngineEnums.ZoneId.EXILE:
		return
	var ans := _ask_yes_no(engine, entry, pid, "discover_cast", "Discover: cast %s without paying its mana cost? (No puts it into your hand.)" % _name_of(engine, fid), [fid])
	if ans.s == "paused":
		return
	var cast_it := true if ans.s == "auto" else bool(ans.value)
	if cast_it and engine.cast_free(pid, fid):
		return
	engine.state.zones.move(fid, EngineEnums.ZoneId.HAND, pid)


## "As ~ enters, choose a [nonland] card name" (Pithing Needle, Phyrexian Revoker, Meddling Mage): the player picks from the
## names of the cards everyone can see (on the battlefield, in graveyards and exile, commanders), opponents' first. The rival
## names an opponent's permanent that has an activated ability (else the opponent's commander). Sets source.chosen_name.
func _choose_name(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null:
		return
	var pid := entry.controller_id
	var nonland := bool(fx.params.get("nonland", false))
	var theirs := {}
	var everyone := {}
	var useful := ""  ## the rival's pick
	var their_commander := ""
	var zones_seen: Array = [engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)]
	for p in engine.state.players.size():
		for zid in [EngineEnums.ZoneId.GRAVEYARD, EngineEnums.ZoneId.EXILE, EngineEnums.ZoneId.COMMAND]:
			zones_seen.append(engine.state.zones.get_zone(zid, p))
	for z in zones_seen:
		if z == null:
			continue
		for oid in (z as Zone).object_ids:
			var o: GameObject = engine.state.objects.get(oid)
			if o == null or o.face_down or o.is_token or not (o.definition is CardDefinition):
				continue
			var d := o.definition as CardDefinition
			if nonland and d.is_land():
				continue
			everyone[d.name] = true
			if o.controller_id != pid:
				theirs[d.name] = true
				if o.is_commander and their_commander == "":
					their_commander = d.name
				if useful == "" and o.zone == EngineEnums.ZoneId.BATTLEFIELD:
					for a in d.abilities:
						if (a as Ability).is_activated():
							useful = d.name
							break
	var names: Array = theirs.keys()
	names.sort()
	var mine: Array = []
	for n in everyone.keys():
		if not theirs.has(n):
			mine.append(n)
	mine.sort()
	names.append_array(mine)
	if names.is_empty():
		return
	var options: Array = []
	for n2 in names:
		options.append({"value": str(n2), "label": str(n2), "detail": "An opponent's card" if theirs.has(n2) else "Your card"})
	var ans := _ask(engine, entry, pid, "chosen_name", "Choose a %scard name for %s." % ["nonland " if nonland else "", _name_of(engine, source.object_id)], options)
	if ans.s == "paused":
		return
	if ans.s == "picked":
		source.chosen_name = str(ans.value)
	elif useful != "":
		source.chosen_name = useful
	else:
		source.chosen_name = their_commander if their_commander != "" else str(names[0])
	_note(engine, pid, "%s names %s." % [_name_of(engine, source.object_id), source.chosen_name])


## "As ~ enters, choose a color other than green": the player picks; the rival takes the first fitting
## color of its commander's identity.
func _choose_color(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null:
		return
	var avoid := str(fx.params.get("not", ""))
	var names := {"W": "White", "U": "Blue", "B": "Black", "R": "Red", "G": "Green"}
	var order: Array = []
	for c in engine.commander_identity(entry.controller_id):
		if str(c) != avoid:
			order.append(str(c))
	for c2 in ["W", "U", "B", "R", "G"]:
		if c2 != avoid and not order.has(c2):
			order.append(c2)
	var options: Array = []
	for c3 in order:
		options.append({"value": c3, "label": names[c3], "detail": ""})
	var ans := _ask(engine, entry, entry.controller_id, "chosen_color", "Choose a color.", options)
	if ans.s == "paused":
		return
	source.chosen_color = str(ans.value) if ans.s == "picked" else str(order[0])


## Hideaway N (CR 702.75): look at the top N cards, exile one face down, put the rest on the bottom in a
## random order. The permanent remembers which card (hideaway_card). The player picks; the rival takes the best.
func _hideaway(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null:
		return
	var pid := entry.controller_id
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	if lib == null or lib.is_empty():
		return
	var ids: Array = []
	for i in mini(int(fx.params.get("n", 1)), lib.object_ids.size()):
		ids.append(int(lib.object_ids[i]))
	var options: Array = []
	for oid in ids:
		options.append(_card_option(engine, int(oid)))
	var ans := _ask(engine, entry, pid, "hideaway", "Hideaway: choose a card to exile face down. The rest go to the bottom.", options)
	if ans.s == "paused":
		return
	var best_id := -1
	if ans.s == "picked":
		best_id = int(ans.value)
	else:
		var best_score := -1
		for oid in ids:
			var c: GameObject = engine.state.objects.get(oid)
			if c == null or not (c.definition is CardDefinition):
				continue
			var def := c.definition as CardDefinition
			var sc := 1 if def.is_land() else 2 + def.cmc
			if sc > best_score:
				best_score = sc
				best_id = int(oid)
	if best_id < 0:
		return
	var hidden: GameObject = engine.state.zones.move(best_id, EngineEnums.ZoneId.EXILE, pid)
	if hidden != null:
		source.hideaway_card = hidden.object_id
	ids.erase(best_id)
	engine.state.rng.shuffle(ids)
	for oid in ids:
		engine.put_library_bottom(int(oid), pid)


## "You may play the exiled card without paying its mana cost [if creatures you control have total power N
## or greater]": checked as the ability resolves. Lands are played (if a land drop is left), spells are cast.
func _play_hidden(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.hideaway_card == 0:
		return
	var pid := entry.controller_id
	var need := int(fx.params.get("min_total_power", 0))
	if need > 0:
		var total := 0
		for o in _each(engine, entry, source, {"controller": "SOURCE_CONTROLLER", "type": "creature"}):
			total += engine.power_of(o)
		if total < need:
			_note(engine, pid, "%s: creatures you control have total power %d, and you need %d to play the exiled card." % [_name_of(engine, source.object_id), total, need])
			return
	var card: GameObject = engine.state.objects.get(source.hideaway_card)
	if card == null or card.zone != EngineEnums.ZoneId.EXILE or not (card.definition is CardDefinition):
		return
	var def := card.definition as CardDefinition
	var yn := _ask_yes_no(engine, entry, pid, "play_hidden", "Play %s from exile without paying its mana cost?" % def.name, [card.object_id])
	if yn.s == "paused":
		return
	if yn.s == "picked" and not bool(yn.value):
		return
	if def.is_land():
		if not engine.can_play_land_now(pid):
			_note(engine, pid, "You can't play another land this turn, so %s stays exiled." % def.name)
			return
		engine.state.zones.move(card.object_id, EngineEnums.ZoneId.BATTLEFIELD, pid)
		engine.note_land_played(pid)
		source.hideaway_card = 0
		return
	if engine.cast_free(pid, card.object_id):
		source.hideaway_card = 0
	else:
		_note(engine, pid, "%s couldn't be cast right now, so it stays exiled." % def.name)


func _mill(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	## (an amount like "that many" or X too)
	var n := _value(engine, entry, engine.state.objects.get(entry.source_id), fx.params.get("n", 1))
	for pid in _players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
		var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
		for _i in n:
			if lib == null or lib.is_empty():
				break
			engine.state.zones.move(int(lib.object_ids[0]), EngineEnums.ZoneId.GRAVEYARD, pid)


## Discard N (CR 701.8): the player picks the cards; the rival throws away its cheapest (extra lands first).
func _discard(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	## "Discard your hand" / "Each player discards their hand": no choices; the controller's count feeds "draw that many cards".
	if bool(fx.params.get("all", false)):
		for hpid in _players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
			var hz: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, int(hpid))
			var count := 0
			if hz != null:
				for hoid in hz.object_ids.duplicate():
					engine.discard_card(int(hpid), int(hoid))
					count += 1
			if int(hpid) == entry.controller_id:
				entry.ctx["discarded"] = count
		return
	var n := _value(engine, entry, null, fx.params.get("n", 1))
	var plan := {}
	for pid in _players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
		var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
		var chosen: Array = []
		## "discards X cards at random": no choice, the engine's own dice.
		if bool(fx.params.get("random", false)):
			var pool: Array = hand.object_ids.duplicate() if hand != null else []
			engine.state.rng.shuffle(pool)
			plan[pid] = pool.slice(0, mini(n, pool.size()))
			continue
		for i in n:
			var left: Array = []
			if hand != null:
				for oid in hand.object_ids:
					if not chosen.has(int(oid)):
						left.append(int(oid))
			if left.is_empty():
				break
			var options: Array = []
			for oid in left:
				options.append(_card_option(engine, int(oid)))
			var ans := _ask(engine, entry, int(pid), "discard_%d_%d" % [pid, i], "Discard a card (%d of %d)." % [i + 1, n], options)
			if ans.s == "paused":
				return
			if ans.s == "picked":
				chosen.append(int(ans.value))
			else:
				chosen.append(_cheapest_in_hand(engine, int(pid), chosen))
		plan[pid] = chosen
	var kinds_seen := {}
	for pid in plan.keys():
		for oid in plan[pid]:
			if int(oid) >= 0 and engine.state.objects.has(int(oid)):
				var dobj: GameObject = engine.state.objects[int(oid)]
				if dobj.definition is CardDefinition:
					for tw in ["Artifact", "Battle", "Creature", "Enchantment", "Instant", "Kindred", "Land", "Planeswalker", "Sorcery"]:
						if (dobj.definition as CardDefinition).type_line.split("—")[0].contains(tw):
							kinds_seen[tw] = true
				engine.discard_card(int(pid), int(oid))
	entry.ctx["discarded_types"] = kinds_seen.size()  ## "for each card type among cards discarded this way"


func _cheapest_in_hand(engine: RulesEngine, pid: int, exclude: Array) -> int:
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	var lands := _controlled_of_type(engine, pid, "Land")
	var worst := -1
	var worst_score := 1000000
	if hand == null:
		return -1
	for oid in hand.object_ids:
		if exclude.has(int(oid)):
			continue
		var c: GameObject = engine.state.objects.get(oid)
		if c == null or not (c.definition is CardDefinition):
			continue
		var def := c.definition as CardDefinition
		var sc := def.cmc * 2 + (-3 if def.is_land() and lands >= 5 else (4 if def.is_land() else 0))
		if sc < worst_score:
			worst_score = sc
			worst = int(oid)
	return worst


## Surveil N (CR 701.46): for each of the top N cards the player chooses graveyard or stay on top.
## The rival puts spare lands (once it has six) into the graveyard.
func _surveil(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	_look_at_top(engine, entry, int(fx.params.get("n", 1)), true)


## Shared by surveil (to the graveyard) and scry (to the bottom).
func _look_at_top(engine: RulesEngine, entry: StackEntry, n: int, to_graveyard: bool) -> void:
	var pid := entry.controller_id
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	if lib == null:
		return
	var lands := _controlled_of_type(engine, pid, "Land")
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	if hand != null:
		for oid in hand.object_ids:
			var h: GameObject = engine.state.objects.get(oid)
			if h != null and h.definition is CardDefinition and (h.definition as CardDefinition).is_land():
				lands += 1
	var top_ids: Array = []
	for i in mini(n, lib.object_ids.size()):
		top_ids.append(int(lib.object_ids[i]))
	var away: Array = []
	for i in top_ids.size():
		var oid := int(top_ids[i])
		var word := "graveyard" if to_graveyard else "bottom of your library"
		var ans := _ask_yes_no(engine, entry, pid, "look_%d" % i, "%s: put %s into the %s? (No keeps it on top.)" % ["Surveil" if to_graveyard else "Scry", _name_of(engine, oid), word], [oid])
		if ans.s == "paused":
			return
		if ans.s == "picked":
			if bool(ans.value):
				away.append(oid)
		else:
			var c: GameObject = engine.state.objects.get(oid)
			if c != null and c.definition is CardDefinition and (c.definition as CardDefinition).is_land() and lands >= 6:
				away.append(oid)
	for oid in away:
		if to_graveyard:
			engine.state.zones.move(int(oid), EngineEnums.ZoneId.GRAVEYARD, pid)
		else:
			engine.put_library_bottom(int(oid), pid)
	## "Whenever you surveil" / "whenever you scry" (after every choice is made, so a paused question doesn't fire it twice).
	if engine.triggers != null:
		engine.triggers.fire_player_event(engine, "SURVEILED" if to_graveyard else "SCRIED", pid)


func _return_from_graveyard(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var idx := int(fx.params.get("target", 0))
	if idx < 0 or idx >= entry.targets.size():
		return
	var card: GameObject = engine.state.objects.get(int(entry.targets[idx]))
	if card == null or card.zone != EngineEnums.ZoneId.GRAVEYARD:
		return
	var dest := EngineEnums.ZoneId.BATTLEFIELD if str(fx.params.get("to", "HAND")) == "BATTLEFIELD" else EngineEnums.ZoneId.HAND
	if card.definition is CardDefinition:
		entry.ctx["target_mv"] = (card.definition as CardDefinition).cmc
	var back: GameObject = engine.state.zones.move(card.object_id, dest, card.owner_id)
	## Finality counter (CR 122.1g): if it would die, it is exiled instead (see ZoneManager).
	if back != null:
		entry.ctx["last_moved"] = back.object_id
		## "Put target creature card from a graveyard onto the battlefield under your control" (Grave Upheaval).
		if bool(fx.params.get("under_my_control", false)) and dest == EngineEnums.ZoneId.BATTLEFIELD:
			back.controller_id = entry.controller_id
	if back != null and bool(fx.params.get("finality", false)) and dest == EngineEnums.ZoneId.BATTLEFIELD:
		back.counters["finality"] = 1


## CR 701.7: destroy all permanents matching the query (indestructible ones survive).
func _destroy_all(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var doomed: Array = []
	var spared: Array = entry.ctx.get("created_ids", []) if bool((fx.params.get("query", {}) as Dictionary).get("except_created", false)) else []
	for obj in _each(engine, entry, source, fx.params.get("query", {})):
		if spared.has((obj as GameObject).object_id):
			continue  ## the tokens this spell just made are not "other creatures"
		doomed.append((obj as GameObject).object_id)
		if bool(fx.params.get("no_regen", false)):
			(obj as GameObject).marks["no_regen_turn"] = engine.state.turn_number
		engine.destroy_permanent(obj)
	## "Draw a card for each creature destroyed this way": those that really left the battlefield (not indestructible ones).
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	var gone := 0
	for did in doomed:
		if bf == null or not bf.object_ids.has(did):
			gone += 1
	entry.ctx["destroyed"] = gone


func _count(engine: RulesEngine, source: GameObject, raw: Variant) -> int:
	if raw is Dictionary and (raw as Dictionary).has("query"):
		var q: Variant = (raw as Dictionary).get("query", {})
		if q is Dictionary:
			return Query.count_objects(engine.state, source, q)
	return int(raw)


## A message in the History panel (why something did nothing).
func _note(engine: RulesEngine, pid: int, text: String) -> void:
	engine.state.log.append(EngineEnums.EventType.NOTE, pid, {"text": text})


## The rules text of the ability on the stack ("Whenever ~ attacks, it deals 1 damage to any target."), with the card's name in
## place of the tilde, so a target prompt says what the pick is for.
func ability_text(source: GameObject, entry: StackEntry) -> String:
	if source == null or not (source.definition is CardDefinition):
		return ""
	var def := source.definition as CardDefinition
	var text := ""
	for a in def.abilities:
		var ab := a as Ability
		if ab != null and ab.ability_id == entry.ability_id and str(ab.text).strip_edges() != "":
			text = str(ab.text).strip_edges()
			break
	return text.replace("~", def.name)


## Asks the controller to choose each target a trigger left open. Returns false while the game waits for an answer.
## A "you may" slot can be skipped. The answers are added to entry.targets in slot order.
func _pick_trigger_targets(engine: RulesEngine, entry: StackEntry, source: GameObject) -> bool:
	var slots: Array = entry.ctx.get("pick_slots", [])
	var pid := entry.controller_id
	var chosen: Array = []
	var src_name := _name_of(engine, source.object_id) if source != null else "the ability"
	for i in slots.size():
		var slot: Dictionary = slots[i]
		var options: Array = []
		for tid in engine.targeting.legal_ids(engine, slot, entry.source_id):
			if chosen.has(int(tid)) or entry.targets.has(int(tid)):
				continue
			options.append(_target_option(engine, int(tid)))
		if options.is_empty():
			continue
		var optional := bool(slot.get("optional", false))
		var prompt := "%s: choose a target%s." % [src_name, " (or skip it)" if optional else ""]
		var what := ability_text(source, entry)
		if what != "":
			prompt += "\n" + what
		var ans := _ask(engine, entry, pid, "trigger_target_%d" % i, prompt, options, optional)
		if ans.s == "paused":
			return false
		if ans.s == "picked":
			chosen.append(int(ans.value))
		elif ans.s == "auto" and not options.is_empty():
			chosen.append(int((options[0] as Dictionary).value))
	entry.targets.append_array(chosen)
	return true


## {value, label, detail} for choosing a target: a player, a card (with its rules text) or a spell on the stack.
func _target_option(engine: RulesEngine, tid: int) -> Dictionary:
	var player := TargetingManager.decode_player(tid)
	if player >= 0:
		return {"value": tid, "label": str(engine.state.players[player].name), "detail": "Player · %d life" % int(engine.state.players[player].life)}
	var obj: GameObject = engine.state.objects.get(tid)
	if obj != null and obj.definition is CardDefinition:
		var o := _card_option(engine, tid)
		var where := ""
		if obj.zone == EngineEnums.ZoneId.GRAVEYARD:
			where = "  (in %s's graveyard)" % str(engine.state.players[obj.owner_id].name)
		elif obj.zone == EngineEnums.ZoneId.EXILE:
			where = "  (in exile)"
		o["detail"] = str(o.get("detail", "")) + where
		return o
	return {"value": tid, "label": "Spell on the stack", "detail": ""}


## "Look at the top N cards of your library. You may put a X card from among them into your hand / onto the battlefield.
## Put the rest on the bottom (in a random order) / into your graveyard." The pick is asked of a person; the rival takes
## the best card. Nothing moves until every question is answered, so the effect can pause and run again.
func _look_top(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	if lib == null:
		return
	var n := _value(engine, entry, source, fx.params.get("n", 1))
	var top: Array = []
	for k in mini(n, lib.object_ids.size()):
		top.append(int(lib.object_ids[k]))
	var taken: Array = []
	var take: Dictionary = fx.params.get("take", {})
	## "Put all Merfolk cards revealed this way into your hand": every match, no choice.
	if bool(take.get("all", false)):
		for oid in top:
			var ac: GameObject = engine.state.objects.get(oid)
			if ac != null and Query._matches(ac, _ref(entry, source), take.get("filter", {})):
				taken.append(int(oid))
	elif not take.is_empty():
		var ref := _ref(entry, source)
		var flt: Dictionary = take.get("filter", {})
		for i in int(take.get("count", 1)):
			var options: Array = []
			for oid in top:
				var c: GameObject = engine.state.objects.get(oid)
				if c != null and not taken.has(oid) and Query._matches(c, ref, flt):
					options.append(_card_option(engine, oid))
			if options.is_empty():
				break
			var ans := _ask(engine, entry, pid, "look_%d_%d" % [entry.cursor, i], "Choose a card from the top %d of your library." % n, options, bool(take.get("optional", true)))
			if ans.s == "paused":
				return
			if ans.s == "picked":
				taken.append(int(ans.value))
			elif ans.s == "auto":
				var best := -1
				var best_score := -1000000
				for o in options:
					var sc := _search_score(engine, pid, engine.state.objects[int(o.value)])
					if sc > best_score:
						best_score = sc
						best = int(o.value)
				if best >= 0:
					taken.append(best)
			else:
				break
	var to_name := str(take.get("to", "HAND"))
	var to := EngineEnums.ZoneId.HAND
	match to_name:
		"BATTLEFIELD":
			to = EngineEnums.ZoneId.BATTLEFIELD
		"GRAVEYARD":
			to = EngineEnums.ZoneId.GRAVEYARD
	entry.ctx["look_taken"] = taken.size()
	## "You lose life equal to its mana value." (Dark Tutelage): the mana value of what was taken, read by LOOK_TAKEN_MV.
	var taken_mv := 0
	for tid in taken:
		var tc: GameObject = engine.state.objects.get(int(tid))
		if tc != null and tc.definition is CardDefinition:
			taken_mv += int((tc.definition as CardDefinition).cmc)
	entry.ctx["look_taken_mv"] = taken_mv
	## "You may put one of those cards back on top of your library" (Sage of Days): the chosen cards stay where they are, on
	## top; only the rest move.
	if to_name != "TOP":
		for oid in taken:
			var moved: GameObject = engine.state.zones.move(int(oid), to, pid)
			if moved != null and to == EngineEnums.ZoneId.BATTLEFIELD and bool(take.get("tapped", false)):
				moved.tapped = true
	var rest: Array = []
	for oid in top:
		if not taken.has(oid):
			rest.append(oid)
	match str(fx.params.get("rest", "")):
		"GRAVEYARD":
			for oid in rest:
				engine.state.zones.move(int(oid), EngineEnums.ZoneId.GRAVEYARD, pid)
		## "If it's a creature card, put it onto the battlefield. Otherwise, put it into your hand."
		"HAND":
			for oid in rest:
				engine.state.zones.move(int(oid), EngineEnums.ZoneId.HAND, pid)
		"BOTTOM", "BOTTOM_RANDOM":
			if str(fx.params.get("rest", "")) == "BOTTOM_RANDOM":
				engine.state.rng.shuffle(rest)
			for oid in rest:
				lib.object_ids.erase(oid)
				lib.object_ids.append(oid)


## "At the beginning of the next end step, sacrifice it": remember what "it" is now (the source, a chosen target or the
## token just made) and let TriggerManager._fire_delayed ask for the action when the step comes.
func _delay(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var ref := str(fx.params.get("ref", "SELF"))
	var oid := 0
	## "Exile them at the beginning of the next end step." (Chandra, Flamecaller's Elementals): every token just made.
	if ref == "ALL_CREATED":
		for cid in entry.ctx.get("created_ids", []):
			engine.state.delayed.append({
				"step": str(fx.params.get("step", "END")), "whose": str(fx.params.get("whose", "ANY")),
				"turn": engine.state.turn_number, "step_index": int(engine.state.step),
				"controller": entry.controller_id, "object_id": int(cid), "action": str(fx.params.get("action", "SACRIFICE")),
			})
		return
	if ref == "SELF":
		oid = entry.source_id
	elif ref == "LAST_CREATED":
		oid = int(entry.ctx.get("last_created", 0))
	elif ref == "LAST_MOVED":
		oid = int(entry.ctx.get("last_moved", 0))
	elif ref == "DIED_CARD":
		## "Whenever another creature dies, return it to its owner's hand at the beginning of the next end step." (the card)
		oid = int(entry.ctx.get("new_id", 0))
	elif ref.begins_with("TARGET_"):
		var slot := int(ref.substr(7))
		if slot >= 0 and slot < entry.targets.size():
			oid = int(entry.targets[slot])
	if oid == 0:
		return
	engine.state.delayed.append({
		"step": str(fx.params.get("step", "END")), "whose": str(fx.params.get("whose", "ANY")),
		"turn": engine.state.turn_number, "step_index": int(engine.state.step),
		"controller": entry.controller_id, "object_id": oid, "action": str(fx.params.get("action", "SACRIFICE")),
	})


## "Look at the top N cards of your library, then put them back in any order" (Sensei's Divining Top, Soothsaying): the
## player picks the new top card, then the next one, and so on (the last card is forced). A bot keeps the order.
func _reorder_top(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	if lib == null:
		return
	var total := mini(_value(engine, entry, source, fx.params.get("n", 1)), lib.object_ids.size())
	if total <= 1:
		return
	var remaining: Array = []
	for i in total:
		remaining.append(int(lib.object_ids[i]))
	var order: Array = []
	while remaining.size() > 1:
		var options: Array = []
		for oid in remaining:
			options.append(_card_option(engine, int(oid)))
		var ans := _ask(engine, entry, pid, "reorder_%d" % order.size(), "Put back on top, card %d of %d (first pick is the new top card)." % [order.size() + 1, total], options)
		if ans.s == "paused":
			return
		var pick := int(ans.value) if ans.s == "picked" else int(remaining[0])
		order.append(pick)
		remaining.erase(pick)
	order.append_array(remaining)
	for i in total:
		lib.object_ids[i] = order[i]


## Chaos Warp: the owner shuffles the permanent into their library, then reveals the top card; a permanent card enters.
func _chaos_warp(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var idx := int(fx.params.get("target", 0))
	if idx < 0 or idx >= entry.targets.size():
		return
	var obj: GameObject = engine.state.objects.get(int(entry.targets[idx]))
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var owner := obj.owner_id
	engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.LIBRARY, owner)
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, owner)
	if lib == null or lib.object_ids.is_empty():
		return
	lib.object_ids.shuffle()
	var top: GameObject = engine.state.objects.get(int(lib.object_ids[0]))
	if top != null and top.definition is CardDefinition:
		var d := top.definition as CardDefinition
		if not (d.is_instant() or d.is_sorcery()):
			engine.state.zones.move(top.object_id, EngineEnums.ZoneId.BATTLEFIELD, owner)


## "You may choose not to untap ~ during your untap step": ask once; a bot (or an unanswered question) untaps it.
func _untap_choice(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var obj: GameObject = engine.state.objects.get(int(fx.params.get("object_id", 0)))
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD or not obj.tapped:
		return
	var ans := _ask_yes_no(engine, entry, entry.controller_id, "untap_%d" % obj.object_id,
		"Untap %s? (Say no to keep it tapped.)" % _name_of(engine, obj.object_id), [obj.object_id])
	if ans.s == "paused":
		return
	if ans.s != "picked" or bool(ans.value):
		obj.tapped = false


func _delayed_act(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	## "Draw a card at the beginning of the next turn's upkeep": the player draws, whatever became of the source.
	if str(fx.params.get("action", "")) == "DRAW":
		engine.draw_card(entry.controller_id)
		return
	var obj: GameObject = engine.state.objects.get(int(fx.params.get("object_id", 0)))
	## "Return that card to the battlefield under its owner's control at the beginning of the next end step." (flicker): from exile.
	if str(fx.params.get("action", "")) == "RETURN_BATTLEFIELD":
		if obj != null and obj.zone == EngineEnums.ZoneId.EXILE:
			engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.BATTLEFIELD, obj.owner_id)
		return
	## "... return it to its owner's hand at the beginning of the next end step" for a card that died (still in the graveyard).
	if str(fx.params.get("action", "")) == "RETURN_HAND_FROM_GRAVEYARD":
		if obj != null and obj.zone == EngineEnums.ZoneId.GRAVEYARD:
			engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.HAND, obj.owner_id)
		return
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	match str(fx.params.get("action", "")):
		"EXILE":
			engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.EXILE, obj.owner_id)
		"RETURN_HAND":
			engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.HAND, obj.owner_id)
		"RETURN_CONTROL":
			obj.controller_id = obj.owner_id
			obj.summoned_this_turn = true
		"DESTROY":
			engine.destroy_permanent(obj)
		_:
			engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.GRAVEYARD, obj.owner_id)
	if engine.sba != null:
		engine.sba.check(engine)


## Gain control of target permanent (CR 108.4 / 613.1b), for good or until end of turn (returned at the end step).
func _gain_control(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	for obj in _affected(engine, entry, source, fx):
		var o := obj as GameObject
		if o.controller_id == entry.controller_id:
			continue
		o.controller_id = entry.controller_id
		o.summoned_this_turn = true
		if str(fx.params.get("duration", "")) == "END_OF_TURN":
			engine.state.delayed.append({"step": "END", "whose": "ANY", "turn": engine.state.turn_number, "step_index": int(engine.state.step),
				"controller": o.owner_id, "object_id": o.object_id, "action": "RETURN_CONTROL"})


## "Counter target spell unless its controller pays {1}": the spell's controller is asked (the rival pays when it can).
func _counter_unless_pay(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var idx := int(fx.params.get("target", 0))
	if idx < 0 or idx >= entry.targets.size():
		return
	var w := AbilityEffect.new()
	w.kind = &"WARD"
	w.params = {"cost": str(fx.params.get("cost", "")), "life": 0, "target_stack_id": int(entry.targets[idx])}
	KeywordEffects._ward(self, engine, entry, w)


## "Target opponent reveals their hand" (shown in History).
func _reveal_hand(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	for pid in _players_for(engine, entry, "TARGET_%d" % int(fx.params.get("target", 0))):
		var names: Array = []
		var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, int(pid))
		if hand != null:
			for oid in hand.object_ids:
				names.append(_name_of(engine, int(oid)))
		_note(engine, entry.controller_id, "%s reveals their hand: %s." % [engine.state.players[int(pid)].name, ", ".join(PackedStringArray(names)) if not names.is_empty() else "(empty)"])


## "Target opponent reveals their hand. You choose a nonland card from it. That player discards that card." (Duress,
## Thoughtseize ...). You choose; the rival chooses its most expensive match.
func _discard_chosen(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var source := engine.state.objects.get(entry.source_id) as GameObject
	var flt: Dictionary = fx.params.get("filter", {})
	for pid in _players_for(engine, entry, "TARGET_%d" % int(fx.params.get("target", 0))):
		var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, int(pid))
		if hand == null:
			continue
		var options: Array = []
		for oid in hand.object_ids:
			var c: GameObject = engine.state.objects.get(oid)
			if c != null and Query._matches(c, _ref(entry, source), flt):
				options.append(_card_option(engine, int(oid)))
		if options.is_empty():
			continue
		var exiling := bool(fx.params.get("exile", false))
		var ans := _ask(engine, entry, entry.controller_id, "discard_chosen_%d" % int(pid), "Choose a card to exile from their hand." if exiling else "Choose a card to make them discard.", options)
		if ans.s == "paused":
			return
		var pick := -1
		if ans.s == "picked":
			pick = int(ans.value)
		else:
			var best := -1
			for o in options:
				var cd: GameObject = engine.state.objects[int(o.value)]
				var mv := (cd.definition as CardDefinition).cmc if cd.definition is CardDefinition else 0
				if mv > best:
					best = mv
					pick = int(o.value)
		if pick >= 0:
			## ("You choose a nonland card from it. Exile that card." (Castigate): exiled, not discarded - no discard triggers)
			## "... until ~ leaves the battlefield" (CR 610.3): nothing happens if ~ already left (610.3b); the card goes back to the hand.
			if exiling and bool(fx.params.get("until_leaves", false)):
				var holder: GameObject = engine.state.objects.get(entry.source_id)
				if holder != null and holder.zone == EngineEnums.ZoneId.BATTLEFIELD:
					var held: GameObject = engine.state.zones.move(pick, EngineEnums.ZoneId.EXILE, int(pid))
					if held != null:
						held.marks["return_zone"] = EngineEnums.ZoneId.HAND
						var links: Array = engine.state.exile_links.get(holder.object_id, [])
						links.append(held.object_id)
						engine.state.exile_links[holder.object_id] = links
			elif exiling:
				_remember_exiled(engine, entry, engine.state.zones.move(pick, EngineEnums.ZoneId.EXILE, int(pid)))
			else:
				engine.discard_card(int(pid), pick)


## "Prevent the next 3 damage that would be dealt to any target this turn" / "Prevent all combat damage that would be dealt
## this turn": adds a shield (see RulesEngine.apply_prevention).
func _prevent(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var to := str(fx.params.get("to", "ANY"))
	var shield := {"to": "ANY", "combat_only": bool(fx.params.get("combat_only", false)), "n": int(_value(engine, entry, source, fx.params.get("n", -1)))}
	if to == "YOU":
		shield["to"] = "PLAYER"
		shield["player_id"] = entry.controller_id
	elif to == "YOUR_STUFF":
		shield["to"] = "YOUR_STUFF"
		shield["player_id"] = entry.controller_id
	elif to == "SELF":
		shield["to"] = "OBJECT"
		shield["object_id"] = entry.source_id
	elif to.begins_with("TARGET_"):
		var slot := int(to.substr(7))
		if slot < 0 or slot >= entry.targets.size():
			return
		var tp := TargetingManager.decode_player(int(entry.targets[slot]))
		if tp >= 0:
			shield["to"] = "PLAYER"
			shield["player_id"] = tp
		else:
			shield["to"] = "OBJECT"
			shield["object_id"] = int(entry.targets[slot])
	elif to.begins_with("FROM_TARGET_"):
		## "Prevent all combat damage that would be dealt by that creature this turn." (Maze of Ith): damage from that source.
		var fslot := int(to.substr(12))
		if fslot < 0 or fslot >= entry.targets.size():
			return
		shield["to"] = "FROM_OBJECT"
		shield["object_id"] = int(entry.targets[fslot])
	elif to == "PLAYERS":
		shield["to"] = "PLAYERS"
	elif to == "YOU_AND_CREATURES":
		shield["to"] = "YOU_AND_CREATURES"
		shield["player_id"] = entry.controller_id
	elif to == "FROM_QUERY":
		var pq := _shield_query(entry, fx.params.get("query", {}) as Dictionary)
		if pq.is_empty() and not (fx.params.get("query", {}) as Dictionary).is_empty():
			return
		shield["to"] = "FROM_QUERY"
		shield["query"] = pq
	elif to == "TO_QUERY":
		## "Prevent all damage that would be dealt to creatures you control this turn."
		var tq := _shield_query(entry, fx.params.get("to_query", {}) as Dictionary)
		if tq.is_empty():
			return
		shield["to"] = "TO_QUERY"
		shield["to_q"] = tq
	## "... to you this turn by attacking creatures": the sources it covers, on top of what it protects.
	if to != "FROM_QUERY" and (fx.params.get("query", {}) as Dictionary).size() > 0:
		var fq := _shield_query(entry, fx.params["query"] as Dictionary)
		if fq.is_empty():
			return
		shield["from_q"] = fq
	engine.state.prevention.append(shield)


## A prevention shield's group with its controller fixed as the spell resolves: "creatures target opponent controls" -> that player
## (controller_id), "you control" -> you, "your opponents control" -> anyone but you (not_controller_id). {} when the target is gone.
func _shield_query(entry: StackEntry, q_in: Dictionary) -> Dictionary:
	var pq: Dictionary = q_in.duplicate(true)
	var pc := str(pq.get("controller", ""))
	pq.erase("controller")
	if pc.begins_with("TARGET_"):
		var ps := int(pc.substr(7))
		var pp := TargetingManager.decode_player(int(entry.targets[ps])) if ps >= 0 and ps < entry.targets.size() else -1
		if pp < 0:
			return {}
		pq["controller_id"] = pp
	elif pc == "SOURCE_CONTROLLER":
		pq["controller_id"] = entry.controller_id
	elif pc == "OPPONENT":
		pq["not_controller_id"] = entry.controller_id
	if pq.is_empty():
		pq["any"] = [{}]
	return pq


## "Put two cards from your hand on top of your library in any order" (Brainstorm, Ponder): you pick them; the rival puts
## back what it wants least. The last card picked ends up on top.
func _put_back(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	if hand == null:
		return
	var chosen: Array = []
	for i in int(fx.params.get("n", 1)):
		var options: Array = []
		for oid in hand.object_ids:
			if not chosen.has(int(oid)):
				options.append(_card_option(engine, int(oid)))
		if options.is_empty():
			break
		var ans := _ask(engine, entry, pid, "putback_%d_%d" % [entry.cursor, i], "Put a card from your hand on top of your library (%d of %d)." % [i + 1, int(fx.params.get("n", 1))], options)
		if ans.s == "paused":
			return
		if ans.s == "picked":
			chosen.append(int(ans.value))
		else:
			var worst := -1
			var worst_score := 1000000
			for o in options:
				var cd := (engine.state.objects[int(o.value)] as GameObject).definition as CardDefinition
				var sc := cd.cmc * 2 + (-3 if cd.is_land() else 0)
				if sc < worst_score:
					worst_score = sc
					worst = int(o.value)
			chosen.append(worst)
	for oid2 in chosen:
		engine.state.zones.move(int(oid2), EngineEnums.ZoneId.LIBRARY, pid)


## "~ deals 2 damage to that player unless they sacrifice a creature of their choice" (Mogis), "Its controller may sacrifice it.
## If they don't, ~ deals 5 damage to that player" (Star Athlete), "target enchantment deals damage equal to its mana value to
## its controller unless that player sacrifices it" (Enchanter's Bane). The player is asked; a rival pays with a token or a cheap
## permanent when the damage would hurt, otherwise takes it.
func _unless_sacrifice(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var ref := _ref(entry, source)
	for pid in _players_for(engine, entry, str(fx.params.get("who", "TRIGGER_PLAYER"))):
		var cands: Array = []
		if fx.params.has("sac_target"):
			var slot := int(fx.params["sac_target"])
			if slot >= 0 and slot < entry.targets.size():
				var tobj: GameObject = engine.state.objects.get(int(entry.targets[slot]))
				if tobj != null and tobj.zone == EngineEnums.ZoneId.BATTLEFIELD and tobj.controller_id == int(pid):
					cands.append(tobj)
		else:
			var q: Dictionary = fx.params.get("query", {})
			for o in _permanents_of(engine, int(pid)):
				if q.is_empty() or Query._matches(o, ref, q):
					cands.append(o)
		var dmg := _value(engine, entry, source, fx.params.get("n", 0))
		var gave := false
		if not cands.is_empty():
			var prompt := "Sacrifice %s to avoid %d damage?" % [_name_of(engine, (cands[0] as GameObject).object_id) if cands.size() == 1 else "a permanent", dmg]
			var ans := _ask_yes_no(engine, entry, int(pid), "unless_sac_%d" % int(pid), prompt)
			if ans.s == "paused":
				return
			var yes := false
			if ans.s == "picked":
				yes = bool(ans.value)
			else:
				## The rival gives up a token or a one-mana permanent when the damage is real.
				var cheap := false
				for c in cands:
					var cd := (c as GameObject).definition as CardDefinition
					if (c as GameObject).is_token or (cd != null and cd.cmc <= 1):
						cheap = true
				yes = cheap and dmg >= 2
			if yes:
				var victim: GameObject = cands[0]
				if cands.size() > 1:
					var options: Array = []
					for c2 in cands:
						options.append(_card_option(engine, (c2 as GameObject).object_id))
					var pick := _ask(engine, entry, int(pid), "unless_sac_pick_%d" % int(pid), "Choose what to sacrifice.", options)
					if pick.s == "paused":
						return
					if pick.s == "picked":
						victim = engine.state.objects.get(int(pick.value))
					else:
						var best_score := 1000000
						for c3 in cands:
							var cd3 := (c3 as GameObject).definition as CardDefinition
							var sc := -1 if (c3 as GameObject).is_token else (cd3.cmc if cd3 != null else 0)
							if sc < best_score:
								best_score = sc
								victim = c3
				if victim != null:
					engine.state.zones.move(victim.object_id, EngineEnums.ZoneId.GRAVEYARD, victim.owner_id)
					gave = true
					if engine.sba != null:
						engine.sba.check(engine)
		if not gave and dmg > 0:
			_damage_player(engine, entry, int(pid), dmg)


## "Discard two cards unless you discard an artifact card" (Thirst for Knowledge): you may give up one card of the type instead.
func _discard_alt(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	if hand == null:
		return
	var utype := str(fx.params.get("unless_type", "")).to_lower()
	var n := int(fx.params.get("n", 1))
	var matching: Array = []
	for oid in hand.object_ids:
		var c: GameObject = engine.state.objects.get(oid)
		if c != null and c.definition is CardDefinition and (c.definition as CardDefinition).type_line.to_lower().contains(utype):
			matching.append(int(oid))
	var use_alt := false
	if not matching.is_empty():
		var ans := _ask_yes_no(engine, entry, pid, "discard_alt", "Discard one %s card instead of %d cards?" % [utype, n])
		if ans.s == "paused":
			return
		use_alt = true if ans.s == "auto" else bool(ans.value)
	if use_alt:
		var pick: int = int(matching[0])
		if matching.size() > 1:
			var options: Array = []
			for mid in matching:
				options.append(_card_option(engine, int(mid)))
			var pa := _ask(engine, entry, pid, "discard_alt_pick", "Choose the %s card to discard." % utype, options)
			if pa.s == "paused":
				return
			if pa.s == "picked":
				pick = int(pa.value)
			else:
				var cheapest := 1000000
				for mid2 in matching:
					var cd := (engine.state.objects[int(mid2)] as GameObject).definition as CardDefinition
					if cd.cmc < cheapest:
						cheapest = cd.cmc
						pick = int(mid2)
		engine.discard_card(pid, int(pick))
		return
	var plain := AbilityEffect.new()
	plain.kind = &"DISCARD"
	plain.params = {"n": n, "who": "CONTROLLER"}
	_discard(engine, entry, plain)


## "Sacrifice ~ unless you discard a card." / "... unless you discard a land card." (Molten-Tail Masticore, Cursed Monstrosity): the
## controller chooses; with no such card in hand it's sacrificed. The bot keeps the permanent, discarding its cheapest such card.
func _sac_unless_discard(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var pid := entry.controller_id
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	var utype := str(fx.params.get("type", "")).to_lower()
	var matching: Array = []
	if hand != null:
		for oid in hand.object_ids:
			var c: GameObject = engine.state.objects.get(oid)
			if c != null and c.definition is CardDefinition and (utype == "" or (c.definition as CardDefinition).type_line.to_lower().contains(utype)):
				matching.append(int(oid))
	var keep := false
	if not matching.is_empty():
		var what := "a card" if utype == "" else "a %s card" % utype
		var ans := _ask_yes_no(engine, entry, pid, "sac_unless_discard", "Discard %s to keep %s?" % [what, _name_of(engine, source.object_id)], [source.object_id])
		if ans.s == "paused":
			return
		keep = true if ans.s == "auto" else bool(ans.value)
	if keep:
		var pick: int = int(matching[0])
		if matching.size() > 1:
			var options: Array = []
			for mid in matching:
				options.append(_card_option(engine, int(mid)))
			var pa := _ask(engine, entry, pid, "sac_unless_discard_pick", "Choose the card to discard.", options)
			if pa.s == "paused":
				return
			if pa.s == "picked":
				pick = int(pa.value)
			else:
				var cheapest := 1000000
				for mid2 in matching:
					var cd := (engine.state.objects[int(mid2)] as GameObject).definition as CardDefinition
					if cd.cmc < cheapest:
						cheapest = cd.cmc
						pick = int(mid2)
		engine.discard_card(pid, pick)
		return
	source.marks["sacrificed"] = true
	engine.state.zones.move(source.object_id, EngineEnums.ZoneId.GRAVEYARD, source.owner_id)


## "Sacrifice ~ unless you sacrifice a creature." (Contamination, Lord of the Pit-style upkeeps): the controller chooses; with no
## other such permanent it's sacrificed. The bot keeps it, giving up its cheapest such permanent.
func _sac_unless_sac(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var pid := entry.controller_id
	var q: Dictionary = (fx.params.get("query", {}) as Dictionary).duplicate()
	q["controller"] = "SOURCE_CONTROLLER"
	var matching: Array = []
	for o in _each(engine, entry, source, q):
		if (o as GameObject).object_id != source.object_id:
			matching.append((o as GameObject).object_id)
	var keep := false
	if not matching.is_empty():
		## ("Sacrifice ~ unless you return a land you control to its owner's hand": `return_it`, Vapor Snare)
		var verb := "Return" if bool(fx.params.get("return_it", false)) else "Sacrifice"
		var ans := _ask_yes_no(engine, entry, pid, "sac_unless_sac", "%s a %s to keep %s?" % [verb, str(fx.params.get("what", "permanent")), _name_of(engine, source.object_id)], [source.object_id])
		if ans.s == "paused":
			return
		keep = true if ans.s == "auto" else bool(ans.value)
	if keep:
		var pick: int = int(matching[0])
		if matching.size() > 1:
			var options: Array = []
			for mid in matching:
				options.append(_card_option(engine, int(mid)))
			var pa := _ask(engine, entry, pid, "sac_unless_sac_pick", "Choose what to sacrifice.", options)
			if pa.s == "paused":
				return
			if pa.s == "picked":
				pick = int(pa.value)
			else:
				var cheapest := 1000000
				for mid2 in matching:
					var cd := (engine.state.objects[int(mid2)] as GameObject).definition as CardDefinition
					if cd != null and cd.cmc < cheapest:
						cheapest = cd.cmc
						pick = int(mid2)
		var victim: GameObject = engine.state.objects.get(pick)
		if victim != null:
			if bool(fx.params.get("return_it", false)):
				engine.state.zones.move(pick, EngineEnums.ZoneId.HAND, victim.owner_id)
			else:
				victim.marks["sacrificed"] = true
				engine.state.zones.move(pick, EngineEnums.ZoneId.GRAVEYARD, victim.owner_id)
		return
	source.marks["sacrificed"] = true
	engine.state.zones.move(source.object_id, EngineEnums.ZoneId.GRAVEYARD, source.owner_id)


## "You may put an artifact card from your hand onto the battlefield" (Master Transmuter): you pick; the rival puts its best.
func _put_from_hand(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	if hand == null:
		return
	var ref := _ref(entry, source)
	var q: Dictionary = fx.params.get("query", {})
	var options: Array = []
	for oid in hand.object_ids:
		var c: GameObject = engine.state.objects.get(oid)
		if c != null and Query._matches(c, ref, q):
			options.append(_card_option(engine, int(oid)))
	if options.is_empty():
		return
	var ans := _ask(engine, entry, pid, "put_from_hand_%d" % entry.cursor, "Choose a card from your hand to put onto the battlefield.", options, bool(fx.params.get("optional", true)))
	if ans.s == "paused":
		return
	var pick := -1
	if ans.s == "picked":
		pick = int(ans.value)
	elif ans.s == "auto":
		var best := -1
		for o in options:
			var cd := (engine.state.objects[int(o.value)] as GameObject).definition as CardDefinition
			if cd.cmc > best:
				best = cd.cmc
				pick = int(o.value)
	if pick < 0:
		return
	var moved: GameObject = engine.state.zones.move(pick, EngineEnums.ZoneId.BATTLEFIELD, pid)
	if moved != null and bool(fx.params.get("tapped", false)):
		moved.tapped = true


## "Return all attacking creatures to their owners' hands" (Aetherize), "Each player sacrifices all permanents they control that
## are one or more colors" (All Is Dust, `to` = GRAVEYARD): every permanent matching the query changes zone.
func _move_all(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var dest := Query._zone_id(str(fx.params.get("to", "HAND")))
	for obj in _each(engine, entry, source, fx.params.get("query", {})):
		var o := obj as GameObject
		if o.zone == EngineEnums.ZoneId.BATTLEFIELD:
			engine.state.zones.move(o.object_id, dest, o.owner_id)
	if engine.sba != null:
		engine.sba.check(engine)


## "Exile each opponent's graveyard" (Soul-Guide Lantern).
func _exile_graveyards(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	for pid in _players_for(engine, entry, str(fx.params.get("who", "EACH_OPPONENT"))):
		var gy: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, int(pid))
		if gy == null:
			continue
		for oid in gy.object_ids.duplicate():
			var gx: GameObject = engine.state.objects.get(int(oid))
			## (counted for "for each creature card exiled this way", Release to Memory)
			if gx != null and gx.definition is CardDefinition:
				entry.ctx["exiled_count"] = int(entry.ctx.get("exiled_count", 0)) + 1
				if (gx.definition as CardDefinition).is_creature():
					entry.ctx["exiled_creatures"] = int(entry.ctx.get("exiled_creatures", 0)) + 1
			engine.state.zones.move(int(oid), EngineEnums.ZoneId.EXILE, int(pid))


## Combustible Gearhulk: the chosen opponent decides whether you draw three cards; if not you mill three and ~ deals damage to them
## equal to the total mana value of the milled cards.
func _opp_draw_or_mill(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pids := _players_for(engine, entry, "TARGET_%d" % int(fx.params.get("target", 0)))
	if pids.is_empty():
		return
	var opp := int(pids[0])
	var me := entry.controller_id
	var ans := _ask_yes_no(engine, entry, opp, "gearhulk", "Let %s draw three cards? (If not, they mill three cards and you take damage equal to their total mana value.)" % engine.state.players[me].name)
	if ans.s == "paused":
		return
	## The rival lets you draw only when the milling could hurt more than the cards help.
	var let_draw := bool(ans.value) if ans.s == "picked" else (engine.state.players[opp].life <= 20)
	if let_draw:
		for _i in 3:
			engine.draw_card(me)
		return
	var total := 0
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, me)
	for _j in 3:
		if lib == null or lib.is_empty():
			break
		var top: GameObject = engine.state.objects.get(int(lib.object_ids[0]))
		if top != null and top.definition is CardDefinition:
			total += (top.definition as CardDefinition).cmc
		engine.state.zones.move(int(lib.object_ids[0]), EngineEnums.ZoneId.GRAVEYARD, me)
	if total > 0:
		_damage_player(engine, entry, opp, total)


## "You may play an additional land this turn": adds to this turn's extra land drops.
func _extra_land(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var prev: Dictionary = engine.state.extra_land_once.get(entry.controller_id, {})
	var have := int(prev.get("n", 0)) if int(prev.get("turn", -1)) == engine.state.turn_number else 0
	engine.state.extra_land_once[entry.controller_id] = {"turn": engine.state.turn_number, "n": have + int(fx.params.get("n", 1))}


## Cleanup step (CR 514.1): the active player discards until they have no more than their maximum hand size. A person chooses
## each card; the rival discards its cheapest (extra lands first).
func _discard_to_hand_size(engine: RulesEngine, entry: StackEntry) -> void:
	var pid := entry.controller_id
	var over := engine.hand_size(pid) - engine.max_hand_size(pid)
	if over <= 0:
		return
	var plain := AbilityEffect.new()
	plain.kind = &"DISCARD"
	plain.params = {"n": over, "who": "CONTROLLER"}
	_discard(engine, entry, plain)
