extends RefCounted

## How long an effect lasts when it isn't "until end of turn" (CR 611.2b). In the IR a duration is then a Dictionary:
##   {while: CONTROL}         for as long as you control ~
##   {while: SOURCE}          for as long as ~ remains on the battlefield
##   {while: TAPPED}          for as long as ~ remains tapped (CONTROL_TAPPED: and you control it)
##   {while: ATTACHED}        for as long as ~ remains attached to it
##   {while: WORN}            for as long as the Aura or Equipment the trigger is about remains attached to it
##   {while: COUNTER, name}   for as long as it has a <name> counter on it
##   {while: ENCHANTED}       for as long as it's enchanted;  {while: ITS_TAPPED} for as long as it remains tapped
##   {while: HELD}            for as long as you control it (the affected permanent)
##   {while: NOT_CAST}        until ~ (the card this cost exiled) is cast from exile
##   {while: NO_CREATURE_CAST} until a player casts a creature spell
##   {while: MODEL_TAPPED}    (copies) for as long as the creature copied remains tapped
##   {until: NEXT_TURN_END}   until the end of your next turn
##   {until: END_STEP}        until the next end step
##   {until: NEXT_UPKEEP}     until your next upkeep
##   {until: COMBAT}          until end of combat
##   {while: MONARCH}         for as long as the player the trigger is about is the monarch
## As the effect begins that becomes a "live" one, {k, src, pid, turn, name}, which is what ContinuousEffect.lasts, GameState.control,
## GameState.when_over and the mark "frozen_while" hold. An effect whose duration is over before it begins does nothing.


static func start(engine: RulesEngine, entry: StackEntry, spec: Dictionary) -> Dictionary:
	return {"k": str(spec.get("while", spec.get("until", ""))), "pid": entry.controller_id if str(spec.get("while", "")) != "MONARCH" else int(entry.ctx.get("player_id", -1)),
		"src": int(entry.ctx.get("self_now", entry.source_id)) if str(spec.get("while", "")) == "NOT_CAST" else int(entry.ctx.get("attached_id", 0)) if str(spec.get("while", "")) == "WORN" else entry.source_id,
		"this_turn": bool(spec.get("this_turn", false)),
		"casts": engine.state.creature_casts, "turn": engine.state.turn_number, "name": str(spec.get("name", "")), "late": engine.state.step in [EngineEnums.Step.END, EngineEnums.Step.CLEANUP]}


## Whether it has ended for the permanent `oid`. (NEXT_TURN_END only ends in a cleanup step: ends_now.)
static func over(st: GameState, live: Dictionary, oid: int) -> bool:
	var src: GameObject = st.objects.get(int(live.src))
	var here := src != null and src.zone == EngineEnums.ZoneId.BATTLEFIELD and not src.phased_out
	var it: GameObject = st.objects.get(oid)
	match str(live.k):
		"CONTROL":
			return not here or src.controller_id != int(live.pid)
		"SOURCE":
			return not here
		"NO_CREATURE_CAST":
			return st.creature_casts > int(live.get("casts", 0))
		"TAPPED":
			return not here or not src.tapped
		"CONTROL_TAPPED":
			return not here or not src.tapped or src.controller_id != int(live.pid)
		## (and its power stays no greater than ~'s: SwiftEffects.slipped notes when that ends)
		"LEASH":
			return not here or not src.tapped or st.leashes.get("%d:%d" % [int(live.src), oid], true) == false
		## (it really left: phasing out isn't leaving)
		"GONE":
			return src == null or src.zone != EngineEnums.ZoneId.BATTLEFIELD
		"ATTACHED", "WORN":
			return not here or src.attached_to != oid
		"COUNTER":
			return it == null or int(it.counters.get(str(live.name), 0)) <= 0
		"ENCHANTED":
			return it == null or not _enchanted(st, oid)
		"ITS_TAPPED":
			return it == null or not it.tapped
		"MODEL_TAPPED":
			var model: GameObject = st.objects.get(int(live.get("of", 0)))
			return not here or model == null or model.zone != EngineEnums.ZoneId.BATTLEFIELD or not model.tapped
		"END_STEP":
			return st.step == EngineEnums.Step.END and not (bool(live.late) and st.turn_number == int(live.turn))
		"COMBAT":
			return st.turn_number != int(live.turn) or st.step < EngineEnums.Step.BEGIN_COMBAT or st.step > EngineEnums.Step.END_COMBAT
		"MONARCH":
			return st.monarch_id != int(live.pid)
		"NEXT_UPKEEP":
			var its: PlayerState = st.players[int(live.pid)]
			return st.turn_number > int(live.turn) and ((st.active_player_id == int(live.pid) and st.step >= EngineEnums.Step.UPKEEP) or its.last_turn_ended > int(live.turn))
		"NEXT_UPKEEP_END":
			var whose: PlayerState = st.players[int(live.pid)]
			return st.turn_number > int(live.turn) and ((st.active_player_id == int(live.pid) and st.step > EngineEnums.Step.UPKEEP) or whose.last_turn_ended > int(live.turn))
		"NOT_CAST":
			return it == null or it.zone != EngineEnums.ZoneId.BATTLEFIELD or st.cast_from_exile.has(int(live.src))
		"HELD":
			return it == null or it.zone != EngineEnums.ZoneId.BATTLEFIELD or it.controller_id != int(live.pid)
	return false


## "Until the end of your next turn" is over in the cleanup step of that turn (CR 514.2).
static func ends_now(st: GameState, live: Dictionary) -> bool:
	return str(live.get("k", "")) == "NEXT_TURN_END" and st.active_player_id == int(live.pid) and st.turn_number > int(live.turn)


static func _enchanted(st: GameState, oid: int) -> bool:
	for aid in st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var a: GameObject = st.objects.get(aid)
		if a != null and a.attached_to == oid and a.definition is CardDefinition and (a.definition as CardDefinition).type_line.contains("Aura"):
			return true
	return false


## Drops the continuous effects that are over; an effect on several permanents ends for each of them on its own ("for as long as it has
## a flood counter on it"). True when something changed.
static func sweep(st: GameState, at_cleanup: bool = false) -> bool:
	var ended := false
	var kept: Array = []
	for e in st.effects:
		var fx := e as ContinuousEffect
		if fx == null or fx.lasts.is_empty():
			kept.append(e)
			continue
		var still: Array = []
		if not (at_cleanup and ends_now(st, fx.lasts)):
			still = fx.object_ids.filter(func(oid: Variant) -> bool: return not over(st, fx.lasts, int(oid)))
		if still.size() < fx.object_ids.size():
			ended = true

		if not still.is_empty():
			fx.object_ids = still
			kept.append(fx)
	st.effects = kept
	## (a permanent that is a copy "for as long as ...": what it was before again)
	for oid in st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = st.objects.get(oid)
		if o == null or not o.marks.has("copy_lasts"):
			continue
		var held: Dictionary = o.marks["copy_lasts"]
		if over(st, held, int(oid)) or (at_cleanup and ends_now(st, held)):
			if o.marks.has("copy_revert"):
				LayerManager.end_copy(o)
			o.marks.erase("copy_lasts")
			ended = true
	return ended
