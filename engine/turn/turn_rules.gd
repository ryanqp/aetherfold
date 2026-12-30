extends RefCounted
## Steps, phases and turns that don't happen, what stays tapped, and combat phases with a rule of their own (read by TurnWords).
##   PlayerState.skips     [{what: UNTAP | UPKEEP | DRAW | MAIN | COMBAT, turn?: only that turn, all?: each of that turn, next_turn?: their next
##                         turn (it becomes `turn` as that turn begins)}]: used up as the step or phase would begin (CR 614.10)
##   PlayerState.no_untap  [query]: what doesn't untap during their next untap step, whatever it is by then (CR 611.2c)
##   statics: skip_step {what, who}, untap_limit {n, query, who}, untap_kind (Storage Matrix), untap_others {query, foes},
##            no_extra_turns {who}; `who` is EACH, YOU or FOES
##   effects: SKIP, HOLD_TAPPED, ATTACK_NEXT, UNTAP_PICK (made by the untap step itself, when a limit makes its player choose)
## No class_name: preload it (TurnRules).

const RuleWords = preload("res://engine/cards/rule_words.gd")
const WHAT := {EngineEnums.Step.UNTAP: "UNTAP", EngineEnums.Step.UPKEEP: "UPKEEP", EngineEnums.Step.DRAW: "DRAW", EngineEnums.Step.PRECOMBAT_MAIN: "MAIN",
	EngineEnums.Step.POSTCOMBAT_MAIN: "MAIN", EngineEnums.Step.BEGIN_COMBAT: "COMBAT"}
const SAID := {"UNTAP": "untap step", "UPKEEP": "upkeep step", "DRAW": "draw step", "MAIN": "main phase", "COMBAT": "combat phase"}


static func _is_for(src: GameObject, who: String, pid: int) -> bool:
	return who == "EACH" or (who == "YOU") == (src.controller_id == pid)


## Whether the step (or phase) about to begin is skipped, and why it won't be next time.
## "If you would begin your draw step, you may skip that step instead. If you do, you gain 2 life." (Fasting): asked as the step before it ends.
## Whether something was asked, so that step isn't over yet.
static func offers_skip(eng: RulesEngine) -> bool:
	var st := eng.state
	if st.step != EngineEnums.Step.UPKEEP or st.zones == null or not st.stack is MagicStack or not (st.stack as MagicStack).is_empty():
		return false
	var pid := st.active_player_id
	if (st.players[pid] as PlayerState).skips.any(func(sk: Dictionary) -> bool: return str(sk["what"]) == "DRAW" and int(sk.get("turn", -1)) == st.turn_number):
		return false
	for pair in RuleWords.standing(st, "fast"):
		var src: GameObject = pair[0]
		if src.controller_id != pid or int(src.marks.get("fast_asked", -1)) == st.turn_number:
			continue
		src.marks["fast_asked"] = st.turn_number
		var fx := AbilityEffect.new()
		fx.kind = &"FAST_STEP"
		fx.params = {"n": int(pair[1]["fast"])}
		st.passed_since_action.clear()
		eng.put_synthetic(src, pid, [fx], {"at_once": true, "back_to": pid})
		eng.do_at_once()
		return true
	return false


static func skipped(st: GameState) -> bool:
	var what := str(WHAT.get(st.step, ""))
	if what == "":
		return false
	var p: PlayerState = st.players[st.active_player_id]
	for sk in p.skips:
		if str(sk["what"]) != what or sk.has("next_turn") or int(sk.get("turn", st.turn_number)) != st.turn_number:
			continue
		if not bool(sk.get("all", false)):
			p.skips.erase(sk)
		return _say(st, what)
	for pair in RuleWords.standing(st, "skip_step"):
		var r: Dictionary = pair[1]["skip_step"]
		if str(r["what"]) == what and _is_for(pair[0], str(r["who"]), st.active_player_id):
			return _say(st, what)
	return false


static func _say(st: GameState, what: String) -> bool:
	st.log.append(EngineEnums.EventType.NOTE, st.active_player_id, {"text": "%s skips this %s." % [st.players[st.active_player_id].name, SAID[what]]})
	return true


## A turn begins: "their next turn" is this one, and what was only for a turn that's over is forgotten.
static func turn_begins(st: GameState) -> void:
	st.spare_dice.clear()
	for p in st.players:
		var keep: Array = []
		for sk in (p as PlayerState).skips:
			if sk.has("next_turn") and (p as PlayerState).player_id == st.active_player_id:
				sk.erase("next_turn")
				sk["turn"] = st.turn_number
			if int(sk.get("turn", st.turn_number)) >= st.turn_number:
				keep.append(sk)
		(p as PlayerState).skips = keep


## "If a player would begin an extra turn, that player skips that turn instead." (Ugin's Nexus, Stranglehold)
static func no_extra(st: GameState, pid: int) -> bool:
	return RuleWords.standing(st, "no_extra_turns").any(func(pair) -> bool: return _is_for(pair[0], str(pair[1]["no_extra_turns"]["who"]), pid))


# --- The untap step (CR 502.3) ----------------------------------------------------------------------------------------------------------

## "Creatures target player controls don't untap during their next untap step": this is that step for the active player's permanents.
static func held_back(st: GameState, o: GameObject) -> bool:
	return (st.players[st.active_player_id] as PlayerState).no_untap.any(func(q) -> bool: return Query._matches(o, null, q as Dictionary))


## "Untap all creatures you control during each other player's untap step." (Seedborn Muse, Drumbellower)
static func others(eng: RulesEngine, st: GameState) -> void:
	for pair in RuleWords.standing(st, "untap_others"):
		var src: GameObject = pair[0]
		if src.controller_id == st.active_player_id:
			continue
		for oid in st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
			var o: GameObject = st.objects.get(oid)
			if o != null and o.tapped and o.controller_id == src.controller_id and Query._matches(o, src, pair[1]["untap_others"]["query"]):
				eng.untap(o)


## "If ~ would untap during your untap step, remove a +1/+1 counter from it instead. If you do, untap it."
static func fee_unpaid(st: GameState, o: GameObject) -> bool:
	return AbilityExecutor.HemEffects.NookEffects.untap_fee(st, o)


static func _limits(st: GameState) -> Array:
	return RuleWords.standing(st, "untap_limit").filter(func(pair) -> bool: return _is_for(pair[0], str(pair[1]["untap_limit"]["who"]), st.active_player_id))


static func _counts(o: GameObject, pair: Array) -> bool:
	return Query._matches(o, pair[0], pair[1]["untap_limit"]["query"])


## What untaps now. "Players can't untap more than one land during their untap steps": with more of them tapped their controller says which.
static func untap_all(eng: RulesEngine, st: GameState, ready: Array) -> void:
	var limits := _limits(st)
	var kinds := not RuleWords.standing(st, "untap_kind").is_empty()
	var held: Array = []
	var asleep := ready.filter(func(o: GameObject) -> bool: return o.tapped).size()
	for o in ready:
		if o.tapped and (kinds or limits.any(func(pair) -> bool: return _counts(o, pair))):
			if eng.can_untap(o):
				held.append(o)
		else:
			eng.untap(o)
	## "Whenever you untap one or more permanents during your untap step"
	asleep -= ready.filter(func(o: GameObject) -> bool: return o.tapped).size()
	if asleep > 0:
		RulesEngine.Events.tell(eng, "EV_UNTAP_STEP", {"player": st.active_player_id, "n": asleep})
	if held.is_empty():
		return
	if not kinds and limits.all(func(pair) -> bool: return held.filter(func(o) -> bool: return _counts(o, pair)).size() <= int(pair[1]["untap_limit"]["n"])):
		for o2 in held:
			eng.untap(o2)
		return
	var fx := AbilityEffect.new()
	fx.kind = &"UNTAP_PICK"
	fx.params = {"ids": held.map(func(o) -> int: return o.object_id), "kind": kinds}
	eng.put_synthetic(null, st.active_player_id, [fx], {})


## UNTAP_PICK: as many as the limits allow, chosen one after another.
static func pick(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var st := engine.state
	var left: Array = []
	for id in fx.params["ids"]:
		var o: GameObject = st.objects.get(int(id))
		if o != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD and o.tapped:
			left.append(o)
	if bool(fx.params.get("kind", false)):
		var count := func(t: String) -> int: return left.filter(func(o) -> bool: return Query._matches(o, null, {"type": t})).size()
		var best := "land"
		for t in ["creature", "artifact"]:
			if int(count.call(t)) > int(count.call(best)):
				best = t
		var ans := ex._ask(engine, entry, entry.controller_id, "untap_kind", "You can untap only one kind of permanent this step. Which?",
			["artifact", "creature", "land"].map(func(t) -> Dictionary: return {"value": t, "label": "%ss" % str(t).capitalize(), "detail": "%d tapped" % int(count.call(t))}))
		if ans.s == "paused":
			return
		if ans.s == "picked":
			best = str(ans.value)
		left = left.filter(func(o) -> bool: return Query._matches(o, null, {"type": best}))
	var limits := _limits(st)
	var picks: Array = []
	var fits := func(o: GameObject) -> bool:
		return not picks.has(o) and limits.all(func(pair) -> bool:
			return not _counts(o, pair) or picks.filter(func(q) -> bool: return _counts(q, pair)).size() < int(pair[1]["untap_limit"]["n"]))
	while true:
		var can := left.filter(fits)
		if can.is_empty():
			break
		## (nothing to decide any more: all of them fit together)
		if limits.all(func(pair) -> bool: return picks.filter(func(q) -> bool: return _counts(q, pair)).size() + can.filter(func(q) -> bool: return _counts(q, pair)).size() <= int(pair[1]["untap_limit"]["n"])):
			picks.append_array(can)
			break
		can.sort_custom(func(a, b) -> bool: return _worth(engine, a) > _worth(engine, b))
		var got := ex._ask(engine, entry, entry.controller_id, "untap_pick_%d" % picks.size(), "You can't untap everything this step. Untap which?",
			can.map(func(o) -> Dictionary: return ex._card_option(engine, o.object_id)))
		if got.s == "paused":
			return
		var one: GameObject = can[0]
		if got.s == "picked":
			for c in can:
				if c.object_id == int(got.value):
					one = c
		picks.append(one)
	for o3 in picks:
		engine.untap(o3)


## What a bot untaps first: a land, then the biggest creature.
static func _worth(engine: RulesEngine, o: GameObject) -> int:
	return 100 if engine._is_land(o) else engine.power_of(o) + int((o.definition as CardDefinition).cmc)


# --- Effects ----------------------------------------------------------------------------------------------------------------------------

## SKIP {what, who, n?, this_turn?, all?, next_turn?}; what CHOOSE: that player picks the draw step, the main phases or the combat phases.
static func skip(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	for pid in ex._players_for(engine, entry, str(p.get("who", "CONTROLLER"))):
		var who: PlayerState = engine.state.players[int(pid)]
		var what := str(p["what"])
		if what == "CHOOSE":
			var ans := ex._ask(engine, entry, int(pid), "skip_what_%d" % int(pid), "Which do you skip this turn?",
				[{"value": "DRAW", "label": "Draw step", "detail": ""}, {"value": "MAIN", "label": "Main phases", "detail": ""}, {"value": "COMBAT", "label": "Combat phases", "detail": ""}])
			if ans.s == "paused":
				return
			what = str(ans.value) if ans.s == "picked" else "COMBAT"
		for _i in ex._value(engine, entry, source, p.get("n", 1)):
			if what == "TURN":
				who.turns_to_skip += 1
				continue
			var sk := {"what": what}
			if bool(p.get("this_turn", false)):
				sk["turn"] = engine.state.turn_number
			for k in ["all", "next_turn"]:
				if bool(p.get(k, false)):
					sk[k] = true
			who.skips.append(sk)


## HOLD_TAPPED {who, query}
static func hold(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	for pid in ex._players_for(engine, entry, str(p.get("who", "CONTROLLER"))):
		(engine.state.players[int(pid)] as PlayerState).no_untap.append(ex.settled_query(entry, p.get("query", {}) as Dictionary).duplicate(true))


# --- More phases (CR 500.8) -------------------------------------------------------------------------------------------------------------

const COMBAT_STEPS := [EngineEnums.Step.BEGIN_COMBAT, EngineEnums.Step.DECLARE_ATTACKERS, EngineEnums.Step.DECLARE_BLOCKERS, EngineEnums.Step.COMBAT_DAMAGE,
	EngineEnums.Step.END_COMBAT]


## The step after which phases made now come; -1 when that moment is over already.
static func after(st: GameState, when: String) -> int:
	match when:
		"STEP":
			return st.step
		"SECOND_MAIN":
			return EngineEnums.Step.POSTCOMBAT_MAIN if st.step <= EngineEnums.Step.POSTCOMBAT_MAIN else -1
		"FIRST_COMBAT":
			return EngineEnums.Step.END_COMBAT if st.combats_this_turn == 0 or (st.combats_this_turn == 1 and st.step in COMBAT_STEPS) else -1
	if st.step in [EngineEnums.Step.PRECOMBAT_MAIN, EngineEnums.Step.POSTCOMBAT_MAIN]:
		return st.step
	if st.step in COMBAT_STEPS:
		return EngineEnums.Step.END_COMBAT
	if st.step in [EngineEnums.Step.UNTAP, EngineEnums.Step.UPKEEP, EngineEnums.Step.DRAW]:
		return EngineEnums.Step.DRAW
	return -1


## The steps of one additional phase, for GameState.step_queue. A combat phase with a rule of its own ("At the beginning of that combat, ...",
## "Only land creatures can attack during that combat phase") starts with {step, only?, begin?} instead of the bare step.
static func steps_of(phase: String, made: Dictionary) -> Array:
	match phase:
		"COMBAT":
			var out: Array = COMBAT_STEPS.duplicate()
			if made.has("only") or made.has("begin"):
				var first := {"step": EngineEnums.Step.BEGIN_COMBAT}
				for k in ["only", "begin"]:
					if made.has(k):
						first[k] = made[k]
				out[0] = first
			return out
		"MAIN":
			return [EngineEnums.Step.POSTCOMBAT_MAIN]
		"UPKEEP":
			return [EngineEnums.Step.UPKEEP]
		"END":
			return [EngineEnums.Step.END]
		"BEGINNING":
			return [EngineEnums.Step.UNTAP, EngineEnums.Step.UPKEEP, EngineEnums.Step.DRAW]
	return []


## The next step out of the queue; what a combat phase of its own brings begins with it.
static func take(st: GameState) -> int:
	var nx: Variant = st.step_queue.pop_front()
	if not (nx is Dictionary):
		return int(nx)
	st.combat_note = (nx as Dictionary).duplicate()
	st.combat_note["fresh"] = true
	if st.combat_note.has("begin"):
		st.delayed.append(st.combat_note["begin"])
	return int(nx["step"])


static func may_attack(st: GameState, o: GameObject) -> bool:
	if not st.combat_note.has("only"):
		return true
	var only: Dictionary = st.combat_note["only"]
	return (only["ids"] as Array).has(o.object_id) if only.has("ids") else Query._matches(o, null, only)
