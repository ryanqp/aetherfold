extends RefCounted

## How long an effect lasts when it isn't "until end of turn" (CR 611.2b). In the IR a duration is then a Dictionary:
##   {while: CONTROL}         for as long as you control ~
##   {while: SOURCE}          for as long as ~ remains on the battlefield
##   {while: TAPPED}          for as long as ~ remains tapped (CONTROL_TAPPED: and you control it)
##   {while: ATTACHED}        for as long as ~ remains attached to it
##   {while: COUNTER, name}   for as long as it has a <name> counter on it
##   {while: ENCHANTED}       for as long as it's enchanted;  {while: ITS_TAPPED} for as long as it remains tapped
##   {while: HELD}            for as long as you control it (the affected permanent)
##   {while: NOT_CAST}        until ~ (the card this cost exiled) is cast from exile
##   {until: NEXT_TURN_END}   until the end of your next turn
## As the effect begins that becomes a "live" one, {k, src, pid, turn, name}, which is what ContinuousEffect.lasts, GameState.control,
## GameState.when_over and the mark "frozen_while" hold. An effect whose duration is over before it begins does nothing.


static func start(engine: RulesEngine, entry: StackEntry, spec: Dictionary) -> Dictionary:
	return {"k": str(spec.get("while", spec.get("until", ""))), "pid": entry.controller_id,
		"src": int(entry.ctx.get("self_now", entry.source_id)) if str(spec.get("while", "")) == "NOT_CAST" else entry.source_id,
		"turn": engine.state.turn_number, "name": str(spec.get("name", ""))}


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
		"TAPPED":
			return not here or not src.tapped
		"CONTROL_TAPPED":
			return not here or not src.tapped or src.controller_id != int(live.pid)
		"ATTACHED":
			return not here or src.attached_to != oid
		"COUNTER":
			return it == null or int(it.counters.get(str(live.name), 0)) <= 0
		"ENCHANTED":
			return it == null or not _enchanted(st, oid)
		"ITS_TAPPED":
			return it == null or not it.tapped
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
	return ended
