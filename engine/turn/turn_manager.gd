class_name TurnManager
extends RefCounted

const PlayEffects = preload("res://engine/abilities/play_effects.gd")
const Lasting = preload("res://engine/layers/lasting.gd")
const Holding = preload("res://engine/layers/holding.gd")
const TurnRules = preload("res://engine/turn/turn_rules.gd")
const STEPS: Array[int] = [
	EngineEnums.Step.UNTAP,
	EngineEnums.Step.UPKEEP,
	EngineEnums.Step.DRAW,
	EngineEnums.Step.PRECOMBAT_MAIN,
	EngineEnums.Step.BEGIN_COMBAT,
	EngineEnums.Step.DECLARE_ATTACKERS,
	EngineEnums.Step.DECLARE_BLOCKERS,
	EngineEnums.Step.COMBAT_DAMAGE,
	EngineEnums.Step.END_COMBAT,
	EngineEnums.Step.POSTCOMBAT_MAIN,
	EngineEnums.Step.END,
	EngineEnums.Step.CLEANUP,
]

var _engine: WeakRef


func bind(engine: RulesEngine) -> void:
	_engine = weakref(engine)


func start_turn(player_id: int) -> void:
	var eng := _eng()
	if eng == null:
		return
	var st := eng.state
	st.active_player_id = player_id
	for i in st.players.size():
		st.land_played[i] = false
	_clear_sickness(st, player_id)
	st.step = EngineEnums.Step.UNTAP
	_sync_phase(st)
	_enter_current_step()


func all_passed() -> void:
	var eng := _eng()
	if eng == null:
		return
	var st := eng.state
	if st.stack != null and st.stack is MagicStack and not (st.stack as MagicStack).is_empty():
		eng.finish_top_resolution()
		return
	_finish_step_and_enter_next()


func advance_until_decision() -> void:
	var eng := _eng()
	if eng == null:
		return
	var guard := 0
	while guard < 48 and not _needs_input(eng.state):
		guard += 1
		_finish_step_and_enter_next()


func _enter_current_step() -> void:
	var eng := _eng()
	if eng == null:
		return
	var st := eng.state
	st.passed_since_action.clear()
	_sync_phase(st)
	if not st.puppets.is_empty() or not st.puppet_orders.is_empty():
		RulesEngine.Puppets.at_step(eng)
	PlayEffects.expire(st, st.step)
	SbaManager.Holding.settle(eng)
	st.log.append(EngineEnums.EventType.STEP_BEGIN, st.active_player_id, {
		step = st.step,
		phase = st.phase,
		turn = st.turn_number,
	})
	_start_tba(eng, st)
	if eng.combat_damage_paused:
		return  ## waiting for the attacking player to divide their damage
	if _receives_priority(st.step):
		eng.priority.give(st, st.active_player_id)
	else:
		_finish_step_and_enter_next()


## The damage step carries on after the attacking player divided their combat damage (see RulesEngine.apply_combat_damage).
func resume_after_combat_damage() -> void:
	var eng := _eng()
	if eng == null:
		return
	if _receives_priority(eng.state.step):
		eng.priority.give(eng.state, eng.state.active_player_id)
	else:
		_finish_step_and_enter_next()


func _finish_step_and_enter_next() -> void:
	_note_who_could_attack()
	var eng := _eng()
	if eng == null:
		return
	if eng.state.step == EngineEnums.Step.UPKEEP and TurnRules.offers_skip(eng):
		return
	## Nobody said how they block: no blocks. What triggers on that is played out before the damage.
	if eng.state.step == EngineEnums.Step.DECLARE_BLOCKERS and eng.settle_blocks(true):
		eng.tell_events()
		if eng.state.stack is MagicStack and not (eng.state.stack as MagicStack).is_empty():
			eng.state.passed_since_action.clear()
			eng.priority.give(eng.state, eng.state.active_player_id)
			return
	## First strike makes two combat damage steps, and players may act in both (CR 510.4).
	if eng.state.step == EngineEnums.Step.COMBAT_DAMAGE and eng.state.combat is CombatState and (eng.state.combat as CombatState).by_steps \
			and (eng.state.combat as CombatState).damage_split and (eng.state.combat as CombatState).damage_passes_done == 1:
		eng.mana.on_step_end()
		AbilityExecutor.DipperEffects.MerlinEffects.burnt(eng, eng.mana.last_lost)
		eng.state.passed_since_action.clear()
		if eng.apply_combat_damage():
			eng.priority.give(eng.state, eng.state.active_player_id)
		return
	if eng.state.step == EngineEnums.Step.DECLARE_ATTACKERS and eng.triggers.attack_step_begins(eng):
		eng.state.passed_since_action.clear()
		eng.priority.give(eng.state, eng.state.active_player_id)
		return
	var guard := 0
	var passed_over := false
	while guard < 60:
		guard += 1
		var st := eng.state
		eng.mana.on_step_end()
		AbilityExecutor.DipperEffects.MerlinEffects.burnt(eng, eng.mana.last_lost)
		if not passed_over:
			st.log.append(EngineEnums.EventType.STEP_END, st.active_player_id, {
				step = st.step,
				phase = st.phase,
			})
		passed_over = false
		if st.step == EngineEnums.Step.CLEANUP:
			_rotate_turn(st)
		else:
			_queue_additional_phases(st)
			if not st.step_queue.is_empty():
				st.step = TurnRules.take(st)
			else:
				st.step = _next_step(st.step)
			## CR 508.8: no attackers means the declare blockers and combat damage steps are skipped.
			if st.step == EngineEnums.Step.DECLARE_BLOCKERS and not _has_attackers(st):
				_to_end_of_combat(st)
		## "Skip your next combat phase." (CR 614.10): as though it weren't there, with everything that would happen in it.
		if TurnRules.skipped(st):
			PlayEffects.expire(st, st.step)
			if st.step == EngineEnums.Step.BEGIN_COMBAT:
				_to_end_of_combat(st)
			passed_over = true
			continue
		_sync_phase(st)
		if not st.puppets.is_empty() or not st.puppet_orders.is_empty():
			RulesEngine.Puppets.at_step(eng)
		PlayEffects.expire(st, st.step)
		## ("until your next upkeep", "until the next end step" are over as the step begins, before anything happens in it)
		SbaManager.Holding.settle(eng)
		st.passed_since_action.clear()
		st.log.append(EngineEnums.EventType.STEP_BEGIN, st.active_player_id, {
			step = st.step,
			phase = st.phase,
			turn = st.turn_number,
		})
		_start_tba(eng, st)
		if eng.combat_damage_paused or eng.asking():
			return
		if _receives_priority(st.step):
			eng.priority.give(st, st.active_player_id)
			return


func _to_end_of_combat(st: GameState) -> void:
	st.step = EngineEnums.Step.END_COMBAT
	while not st.step_queue.is_empty() and st.step_queue[0] is int and int(st.step_queue[0]) in [EngineEnums.Step.DECLARE_ATTACKERS, EngineEnums.Step.DECLARE_BLOCKERS,
			EngineEnums.Step.COMBAT_DAMAGE, EngineEnums.Step.END_COMBAT]:
		st.step_queue.pop_front()


## "End the combat phase" (CR 723.2, Mandate of Peace): nothing is attacking or blocking any more, and the next phase begins. The end of
## combat step is skipped, but what lasts "until end of combat" is over.
func end_the_combat() -> void:
	var eng := _eng()
	if eng == null or not eng.state.step in TurnRules.COMBAT_STEPS:
		return
	var st := eng.state
	_leave_combat(st)
	if eng.layers != null:
		eng.layers.clear_until_combat(st)
	_to_end_of_combat(st)
	_sync_phase(st)
	_finish_step_and_enter_next()


func _leave_combat(st: GameState) -> void:
	if not (st.combat is CombatState):
		return
	var cs := st.combat as CombatState
	cs.attacker_ids.clear()
	cs.blockers.clear()
	cs.defenders.clear()
	cs.attacked.clear()
	cs.blocks_declared = false
	cs.damage_plans.clear()
	cs.damage_passes_done = 0
	cs.damage_split = false
	cs.by_steps = false


## "End the turn" (CR 723, Time Stop): everything else leaves the stack and the game goes straight to the cleanup step.
func end_the_turn() -> void:
	var eng := _eng()
	if eng == null:
		return
	var st := eng.state
	st.passed_since_action.clear()
	## (no additional phases are left to come)
	st.pending_phases = []
	st.step_queue = []
	st.step = EngineEnums.Step.CLEANUP
	_sync_phase(st)
	RulesEngine.Puppets.at_step(eng)
	PlayEffects.expire(st, st.step)
	st.log.append(EngineEnums.EventType.STEP_BEGIN, st.active_player_id, {step = st.step, phase = st.phase, turn = st.turn_number})
	_start_tba(eng, st)
	if _receives_priority(st.step):
		eng.priority.give(st, st.active_player_id)
	else:
		_finish_step_and_enter_next()


func _rotate_turn(st: GameState) -> void:
	var n := st.players.size()
	if n <= 0:
		return
	## Extra turns first (CR 500.7), then the player after the one whose normal turn came last. "You skip your next turn." (CR 614.10): that
	## player's turn is passed over, as many times as they must skip.
	var last := st.turn_from if st.turn_from >= 0 else st.active_player_id
	var next_pid := -1
	var extra := {}
	var guard := 0
	while next_pid < 0 and guard < 200:
		guard += 1
		extra = st.extra_turns.pop_front() if not st.extra_turns.is_empty() else {}
		if extra.is_empty():
			last = posmod(last + st.turn_way, n)
		var could := int(extra.get("pid", last))
		if not extra.is_empty() and TurnRules.no_extra(st, could):
			st.log.append(EngineEnums.EventType.NOTE, could, {"text": "%s skips the extra turn." % st.players[could].name})
		elif st.players[could].turns_to_skip > 0:
			st.players[could].turns_to_skip -= 1
			st.log.append(EngineEnums.EventType.NOTE, could, {"text": "%s skips this turn." % st.players[could].name})
		else:
			next_pid = could
	if next_pid < 0:
		next_pid = last
	st.turn_from = last if not extra.is_empty() else -1
	st.extra_turn_now = not extra.is_empty()
	if st.extra_turn_now:
		st.players[next_pid].extra_turns_begun += 1
	var lose_this_turn := bool(extra.get("lose", false))
	if st.active_player_id >= 0 and st.active_player_id < st.players.size():
		st.players[st.active_player_id].last_turn_ended = st.turn_number
		st.players[st.active_player_id].idle_last_turn = st.players[st.active_player_id].spells_cast.is_empty() and st.players[st.active_player_id].put_permanent_turn != st.turn_number
	st.active_player_id = next_pid
	st.turn_number += 1
	TurnRules.turn_begins(st)
	for sk_what in extra.get("skip", []):
		st.players[next_pid].skips.append({"what": str(sk_what), "turn": st.turn_number})
	## "... until your next turn" ends as that player's turn begins (CR 611.2b).
	var lasting: Array = []
	for ce in st.effects:
		if ce is ContinuousEffect and (ce as ContinuousEffect).until_turn_of == next_pid:
			continue
		lasting.append(ce)
	st.effects = lasting
	if _eng() != null and _eng().layers != null:
		_eng().layers.end_watches(st, false, next_pid)
	var copies: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	for cid in (copies.object_ids if copies != null else []):
		var co: GameObject = st.objects.get(cid)
		if co != null and int(co.marks.get("copy_until", -1)) == next_pid and co.marks.has("copy_revert"):
			LayerManager.end_copy(co)
	if lose_this_turn:
		st.lose_at_end_turn = st.turn_number
	## "During that turn, damage can't be prevented."
	for so_then in extra.get("marks", []):
		st.turn_marks[str(so_then)] = st.turn_number
	st.draw_pending = false
	st.pending_phases = []
	st.step_queue = []
	st.combats_this_turn = 0
	st.end_steps_this_turn = 0
	st.turn_mana.clear()
	st.draw_rules.clear()
	st.next_spell_copies.clear()
	st.next_spell_kw.clear()
	st.uncounterable.clear()
	for i in n:
		st.land_played[i] = false
	_clear_sickness(st, st.active_player_id)
	var eng := _eng()
	if eng != null and eng.kw != null:
		eng.kw.on_new_turn()
	st.step = EngineEnums.Step.UNTAP


## CR 514.2: damage wears off in the cleanup step.
func _clear_damage(st: GameState) -> void:
	var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return
	## ("Damage isn't removed from ~ during cleanup steps.")
	var keep: Array = OracleIr.RuleWords.standing(st, "keeps_damage").map(func(p: Array) -> int: return (p[0] as GameObject).object_id)
	for oid in bf.object_ids:
		var obj: GameObject = st.objects.get(oid)
		if obj != null and not keep.has(obj.object_id):
			obj.damage_marked = 0
			obj.deathtouch_damage = false
		## (a regeneration shield is for "the next time this turn", CR 701.19a)
		if obj != null:
			obj.regen_shields = 0
			obj.marks.erase("regen_then")


func _start_tba(eng: RulesEngine, st: GameState) -> void:
	match st.step:
		EngineEnums.Step.UNTAP:
			if eng.kw != null:
				eng.kw.on_untap(st.active_player_id)
			_untap(st)
		EngineEnums.Step.DRAW:
			var skip := st.turn_number == 1 and st.rules.first_player_skips_draw
			## "Skip your draw step." (Necropotence, Yawgmoth's Bargain) on a permanent its player controls.
			if not skip and _has_skip_draw(st, st.active_player_id):
				skip = true
			if not skip:
				if eng.manual_draw_seats.has(st.active_player_id) and not eng.DrawRules.cant(st, st.active_player_id):
					st.draw_pending = true
				else:
					eng.draw_card(st.active_player_id)
		EngineEnums.Step.BEGIN_COMBAT:
			## An additional combat phase (CR 500.8): the creatures of the last combat were removed from combat as it ended (CR 511.3).
			st.combats_this_turn += 1
			st.players[st.active_player_id].combats += 1
			if not st.combat_note.erase("fresh"):
				st.combat_note = {}
			if st.combats_this_turn > 1 and st.combat is CombatState:
				var pcs := st.combat as CombatState
				pcs.attacker_ids.clear()
				pcs.blockers.clear()
				pcs.defenders.clear()
				pcs.attacked.clear()
				pcs.blocks_declared = false
				pcs.damage_plans.clear()
				pcs.damage_passes_done = 0
				pcs.damage_split = false
		EngineEnums.Step.DECLARE_BLOCKERS:
			if not AbilityExecutor.Gannet.divide(eng):
				eng.settle_blocks(false)
		EngineEnums.Step.COMBAT_DAMAGE:
			if st.combat is CombatState:
				(st.combat as CombatState).by_steps = true
			eng.apply_combat_damage()
		EngineEnums.Step.END_COMBAT:
			## Decayed (CR 702.147a) and "When ~ attacks or blocks, sacrifice it at end of combat.": done as the end of combat step
			## begins (the delayed trigger, applied directly).
			var bfz: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
			if bfz != null:
				for soid in bfz.object_ids.duplicate():
					var so: GameObject = st.objects.get(soid)
					if so != null and so.controller_id == st.active_player_id:
						so.marks.erase("attack_next")
					if so != null and bool(so.marks.get("sacrifice at end of combat", false)):
						so.marks.erase("sacrifice at end of combat")
						so.marks["sacrificed"] = true
						st.zones.move(so.object_id, EngineEnums.ZoneId.GRAVEYARD, so.owner_id)
					## "Destroy that creature at end of combat." (Infernal Medusa, Cockatrice)
					elif so != null and bool(so.marks.get("destroy at end of combat", false)):
						so.marks.erase("destroy at end of combat")
						if eng.destroy_permanent(so):
							st.felled.append([int(soid), st.turn_number])
					## "Whenever ~ blocks, return it to its owner's hand at end of combat." (Wall of Junk)
					elif so != null and int(so.marks.get("return_hand_end_combat", -1)) == st.turn_number:
						so.marks.erase("return_hand_end_combat")
						st.zones.move(so.object_id, EngineEnums.ZoneId.HAND, so.owner_id)
				RulesEngine.Shields.combat_over(eng)
				if eng.sba != null:
					eng.sba.check(eng)
			if eng.layers != null:
				eng.layers.clear_until_combat(st)
				eng.layers.end_watches(st, false, -1, true)
		EngineEnums.Step.CLEANUP:
			eng.triggers._fire_delayed(eng, "CLEANUP", st.active_player_id)
			## Spider Climb cast when a sorcery couldn't have been: "the controller of the permanent it becomes sacrifices it at the
			## beginning of the next cleanup step."
			var cbf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
			if cbf != null:
				for cid in cbf.object_ids.duplicate():
					var co: GameObject = st.objects.get(cid)
					if co != null and bool(co.marks.get("sac_cleanup", false)):
						co.marks["sacrificed"] = true
						st.zones.move(co.object_id, EngineEnums.ZoneId.GRAVEYARD, co.owner_id)
			## CR 514.1: discard down to the maximum hand size (the player picks which cards).
			var over := eng.hand_size(st.active_player_id) - eng.max_hand_size(st.active_player_id)
			if over > 0:
				var dfx := AbilityEffect.new()
				dfx.kind = &"DISCARD_TO_HAND_SIZE"
				dfx.params = {}
				eng.put_synthetic(null, st.active_player_id, [dfx], {})
			_clear_may_play(st)
			_clear_damage(st)
			if eng.layers != null:
				eng.layers.clear_until_eot(st)
			Holding.cleanup(eng)
			if st.combat is CombatState:
				var cs := st.combat as CombatState
				cs.attacker_ids.clear()
				cs.blockers.clear()
				cs.defenders.clear()
				cs.attacked.clear()
				cs.blocks_declared = false
				cs.damage_plans.clear()
				cs.damage_passes_done = 0
				cs.damage_split = false
		EngineEnums.Step.END:
			st.end_steps_this_turn += 1
			## "At the beginning of that turn's end step, you lose the game" (Last Chance).
			if st.lose_at_end_turn == st.turn_number:
				st.players[st.active_player_id].lost = true
		_:
			pass


func _has_skip_draw(st: GameState, player_id: int) -> bool:
	var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return false
	for oid in bf.object_ids:
		var obj: GameObject = st.objects.get(oid)
		if obj != null and obj.controller_id == player_id and obj.definition is CardDefinition \
				and (obj.definition as CardDefinition).oracle_text.to_lower().contains("skip your draw step.") and (_eng() == null or _eng().text_works(obj)):
			return true
	return false


func _untap(st: GameState) -> void:
	var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return
	var eng := _eng()
	var optional: Array = []
	var ready: Array = []
	if eng != null:
		TurnRules.others(eng, st)
	for oid in bf.object_ids:
		var obj: GameObject = st.objects.get(oid)
		if obj != null and obj.controller_id == st.active_player_id:
			if eng != null and eng.layers != null and _held_tapped(st, eng.layers, obj):
				continue
			## "Doesn't untap during its controller's next untap step" (frozen): this is that step.
			## (or one of its next two)
			if obj.marks.has("frozen"):
				var still := int(obj.marks["frozen"]) - 1
				if still > 0:
					obj.marks["frozen"] = still
				else:
					obj.marks.erase("frozen")
				continue
			if TurnRules.held_back(st, obj):
				continue
			## "That creature doesn't untap during its controller's untap step for as long as you control ~." (Icefall Regent,
			## Frost Titan-style): held while that permanent is still on the battlefield under the same player.
			if obj.marks.has("frozen_while"):
				if not Lasting.over(st, obj.marks["frozen_while"], obj.object_id):
					continue
				obj.marks.erase("frozen_while")
			if obj.tapped and TurnRules.fee_unpaid(st, obj):
				continue
			## Stun counter (CR 122.1g): instead of untapping, a stunned permanent loses one stun counter.
			## "Stun counters can't be removed from permanents your opponents control.": then it just stays tapped
			if obj.tapped and int(obj.counters.get("stun", 0)) > 0 and OracleIr.RuleWords.standing(st, "stuns_stay").any(func(p: Array) -> bool: return (p[0] as GameObject).controller_id != obj.controller_id):
				continue
			if obj.tapped and int(obj.counters.get("stun", 0)) > 0:
				obj.counters["stun"] = int(obj.counters["stun"]) - 1
				if int(obj.counters["stun"]) <= 0:
					obj.counters.erase("stun")
				continue
			## "You may choose not to untap ~ during your untap step.": the player is asked once the step has begun.
			if obj.tapped and obj.definition is CardDefinition \
					and (obj.definition as CardDefinition).oracle_text.to_lower().contains("you may choose not to untap") and (eng == null or eng.text_works(obj)):
				optional.append(obj)
				continue
			if eng != null:
				ready.append(obj)
			else:
				obj.tapped = false
	st.players[st.active_player_id].no_untap.clear()
	if eng != null:
		TurnRules.untap_all(eng, st, ready)
	## "During your next untap step, as you untap your permanents, return ~ to its owner's hand."
	for hid in (st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) as Zone).object_ids.duplicate():
		var back: GameObject = st.objects.get(hid)
		if back != null and back.controller_id == st.active_player_id and back.marks.has("home at untap"):
			st.zones.move(back.object_id, EngineEnums.ZoneId.HAND, back.owner_id)
	for o in optional:
		var fx := AbilityEffect.new()
		fx.kind = &"UNTAP_CHOICE"
		fx.params = {"object_id": (o as GameObject).object_id}
		eng.put_synthetic(o as GameObject, st.active_player_id, [fx], {})


## CR 502.3: "doesn't untap during its controller's untap step" (unless that player is the monarch: Fall from Favor).
func _held_tapped(st: GameState, layers: LayerManager, obj: GameObject) -> bool:
	## "~ doesn't untap during your untap step." printed on the permanent (no condition on the line).
	if obj.definition is CardDefinition and not obj.face_down and not layers.loses_abilities(st, obj):
		for raw_line in (obj.definition as CardDefinition).oracle_text.to_lower().split("\n"):
			var l := str(raw_line).strip_edges()
			if l.contains("doesn't untap during your untap step") and not l.contains(" if ") and not l.contains("unless") and not l.begins_with("enchanted") and not l.begins_with("equipped"):
				return true
			## "~ doesn't untap during your untap step if it has a depletion counter on it." (Veldt, Bottomless Vault's cousins)
			var dm := RegEx.create_from_string("doesn't untap during your untap step if it has an? ([a-z]+) counter on it").search(l)
			if dm != null and int(obj.counters.get(dm.get_string(1), 0)) > 0:
				return true
	var eng: RulesEngine = st.engine.get_ref() if st.engine != null else null
	if eng != null and eng.CombatRules.has(eng, obj, "stays_tapped"):
		return true
	for spec in layers.attached_specs(st, obj, "doesnt_untap"):
		var sp: Dictionary = spec
		if bool(sp.get("unless_monarch", false)) and st.monarch_id == obj.controller_id:
			continue
		return true
	## ("Creatures don't untap during their controllers' untap steps.", "Nonbasic lands don't untap ...": the static with "Doesn't untap",
	## asked as `stays_tapped` above)
	return false


func _clear_may_play(st: GameState) -> void:
	for id in st.objects.keys():
		var obj: GameObject = st.objects[id]
		if obj != null:
			## "Until the end of your next turn" (Light Up the Stage) outlives this turn.
			if int(obj.marks.get("keep_until", 0)) > st.turn_number:
				continue
			obj.may_play_controller = -1


func _clear_sickness(st: GameState, player_id: int) -> void:
	var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return
	for oid in bf.object_ids:
		var obj: GameObject = st.objects.get(oid)
		if obj != null and obj.controller_id == player_id:
			obj.summoned_this_turn = false


func _has_attackers(st: GameState) -> bool:
	return st.combat is CombatState and not (st.combat as CombatState).attacker_ids.is_empty()


## "... except for creatures that couldn't attack": looked at as the first main phase ends and as attackers are declared.
func _note_who_could_attack() -> void:
	var engine: RulesEngine = _eng()
	if engine == null:
		return
	var st: GameState = engine.state
	if not st.step in [EngineEnums.Step.PRECOMBAT_MAIN, EngineEnums.Step.BEGIN_COMBAT] or st.active_player_id < 0 or not engine._battlefield_text_has("couldn't attack"):
		return
	for id in engine.legal_attacker_ids(st.active_player_id):
		(st.objects[int(id)] as GameObject).marks["could_attack_turn"] = st.turn_number


func _receives_priority(step: int) -> bool:
	if step == EngineEnums.Step.CLEANUP or step == EngineEnums.Step.UNTAP:
		## Only while something is on the stack (the discard down to the maximum hand size; "you may choose not to untap").
		var eng := _eng()
		return eng != null and eng.state.stack is MagicStack and not (eng.state.stack as MagicStack).is_empty()
	return true


## "After this phase, there is an additional combat phase [followed by an additional main phase]." (CR 500.8): as the phase they
## were made in ends, its additional phases come next, the most recently made first, then the step that would have followed.
func _queue_additional_phases(st: GameState) -> void:
	if st.pending_phases.is_empty():
		return
	var ending := st.step
	var due: Array = []
	var keep: Array = []
	for pp in st.pending_phases:
		if int((pp as Dictionary).get("end_step", -1)) == ending:
			due.append(pp)
		else:
			keep.append(pp)
	if due.is_empty():
		return
	st.pending_phases = keep
	var inserted: Array = []
	for pp2 in due:
		var steps: Array = []
		for ph in (pp2 as Dictionary).get("phases", []):
			steps.append_array(TurnRules.steps_of(str(ph), pp2))
		inserted = steps + inserted
	## then what would have come next (unless steps were already queued after this one)
	if st.step_queue.is_empty():
		inserted.append(_next_step(ending))
	st.step_queue = inserted + st.step_queue


func _next_step(step: int) -> int:
	var idx := STEPS.find(step)
	if idx < 0 or idx >= STEPS.size() - 1:
		return EngineEnums.Step.UNTAP
	return STEPS[idx + 1]


func _sync_phase(st: GameState) -> void:
	match st.step:
		EngineEnums.Step.UNTAP:
			st.phase = EngineEnums.Phase.UNTAP
		EngineEnums.Step.UPKEEP:
			st.phase = EngineEnums.Phase.UPKEEP
		EngineEnums.Step.DRAW:
			st.phase = EngineEnums.Phase.DRAW
		EngineEnums.Step.PRECOMBAT_MAIN:
			st.phase = EngineEnums.Phase.MAIN_1
		EngineEnums.Step.POSTCOMBAT_MAIN:
			st.phase = EngineEnums.Phase.MAIN_2
		EngineEnums.Step.END, EngineEnums.Step.CLEANUP:
			st.phase = EngineEnums.Phase.ENDING
		_:
			st.phase = EngineEnums.Phase.COMBAT


func _needs_input(st: GameState) -> bool:
	match st.mode:
		EngineEnums.EngineMode.GIVING_PRIORITY, EngineEnums.EngineMode.CASTING, EngineEnums.EngineMode.ACTIVATING, EngineEnums.EngineMode.PAYING_COSTS, EngineEnums.EngineMode.CHOOSING_SBA, EngineEnums.EngineMode.CHOOSING_REPLACEMENT, EngineEnums.EngineMode.DECLARING_ATTACKERS, EngineEnums.EngineMode.DECLARING_BLOCKERS, EngineEnums.EngineMode.ASSIGNING_COMBAT_DAMAGE, EngineEnums.EngineMode.AWAITING_DECISION, EngineEnums.EngineMode.GAME_OVER:
			return true
		_:
			return false


func _eng() -> RulesEngine:
	if _engine == null:
		return null
	return _engine.get_ref() as RulesEngine
