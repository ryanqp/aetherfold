extends RefCounted

## Who controls each permanent (layer 2, CR 613.1b). GameObject.controller_id is the answer; nothing but this file should change it for a
## permanent that stays on the battlefield. GameState.control lists the effects that give control of something to somebody,
## {oid, to, ts, eot, lasts}: the latest one that still applies wins, together with "You control enchanted creature." Auras. When none is
## left the permanent goes back to `GameState.home`, the player who controlled it before the first of them - not simply its owner.

const Lasting := preload("res://engine/layers/lasting.gd")


## `to` gains control of a permanent. duration: "" for good, "END_OF_TURN", or a Dictionary (see Lasting). True when they control it now.
static func give(engine: RulesEngine, entry: StackEntry, o: GameObject, to: int, duration: Variant = "") -> bool:
	var st := engine.state
	if o == null or o.zone != EngineEnums.ZoneId.BATTLEFIELD or to < 0 or to >= st.players.size() or st.players[to].lost:
		return false
	var e := {"oid": o.object_id, "to": to, "ts": st.next_timestamp, "eot": str(duration) == "END_OF_TURN", "lasts": {}}
	if duration is Dictionary:
		e.lasts = Lasting.start(engine, entry, duration)
		## CR 611.2b: "for as long as ..." that is already over: nothing happens
		if Lasting.over(st, e.lasts, o.object_id):
			return false
	st.next_timestamp += 1
	if not st.home.has(o.object_id):
		st.home[o.object_id] = o.controller_id
	st.control.append(e)
	settle(engine)
	return o.controller_id == to


## Exchange control of two permanents (CR 701.12b): nothing happens unless both are there and different players control them.
static func exchange(engine: RulesEngine, entry: StackEntry, a: GameObject, b: GameObject, duration: Variant = "") -> bool:
	if a == null or b == null or a.zone != EngineEnums.ZoneId.BATTLEFIELD or b.zone != EngineEnums.ZoneId.BATTLEFIELD or a.controller_id == b.controller_id:
		return false
	var pa := a.controller_id
	var pb := b.controller_id
	give(engine, entry, a, pb, duration)
	give(engine, entry, b, pa, duration)
	return true


## Works out again who controls what, after anything that may have changed it (called with every state-based check).
static func settle(engine: RulesEngine) -> void:
	var st := engine.state
	var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return
	for _pass in 12:
		var held := {}
		var keep: Array = []
		for e in st.control:
			var o: GameObject = st.objects.get(int(e.oid))
			if o == null or o.zone != EngineEnums.ZoneId.BATTLEFIELD or st.players[int(e.to)].lost:
				continue
			if not (e.lasts as Dictionary).is_empty() and Lasting.over(st, e.lasts, o.object_id):
				continue
			keep.append(e)
			_hold(held, o.object_id, int(e.ts), int(e.to))
		st.control = keep
		for oid in bf.object_ids:
			var aura: GameObject = st.objects.get(oid)
			if aura == null or aura.attached_to == 0 or aura.phased_out or not (aura.definition is CardDefinition) \
					or not (aura.definition as CardDefinition).oracle_text.to_lower().contains("you control enchanted "):
				continue
			var host: GameObject = st.objects.get(aura.attached_to)
			if host != null and host.zone == EngineEnums.ZoneId.BATTLEFIELD:
				if not st.home.has(host.object_id):
					st.home[host.object_id] = host.controller_id
				_hold(held, host.object_id, aura.timestamp, aura.controller_id)
		var moved := false
		for hid in st.home.keys():
			var h: GameObject = st.objects.get(int(hid))
			if h == null or h.zone != EngineEnums.ZoneId.BATTLEFIELD:
				st.home.erase(hid)
				continue
			var to := int((held[hid] as Array)[1]) if held.has(hid) else int(st.home[hid])
			if h.controller_id != to:
				_change(engine, h, to)
				moved = true
			if not held.has(hid):
				st.home.erase(hid)
		if Lasting.sweep(st):
			moved = true
		if not moved:
			break
	_when_over(engine)


static func _hold(held: Dictionary, oid: int, ts: int, pid: int) -> void:
	if not held.has(oid) or ts >= int((held[oid] as Array)[0]):
		held[oid] = [ts, pid]


static func _change(engine: RulesEngine, o: GameObject, to: int) -> void:
	var st := engine.state
	var was := o.controller_id
	o.controller_id = to
	## CR 302.6: they haven't controlled it continuously since their turn began
	o.summoned_this_turn = true
	leave_combat(engine, o.object_id)
	st.log.append(EngineEnums.EventType.NOTE, to, {"text": "%s now controls %s." % [st.players[to].name,
		"a face-down permanent" if o.face_down or not (o.definition is CardDefinition) else (o.definition as CardDefinition).name]})
	if engine.layers != null:
		engine.layers.forget_grants()
	if engine.triggers != null:
		engine.triggers.on_control_changed(engine, o, was, to)


## "Until end of turn" and "until the end of your next turn" are over (CR 514.2).
static func cleanup(engine: RulesEngine) -> void:
	var st := engine.state
	st.control = st.control.filter(func(e: Dictionary) -> bool: return not bool(e.eot) and not Lasting.ends_now(st, e.lasts))
	Lasting.sweep(st, true)
	settle(engine)


## CR 506.4: a permanent that changes controller (or is removed from combat) stops attacking and blocking. A creature it was blocking stays
## blocked.
static func leave_combat(engine: RulesEngine, oid: int) -> bool:
	if not (engine.state.combat is CombatState):
		return false
	var cs := engine.state.combat as CombatState
	var was := cs.attacker_ids.has(oid)
	if was:
		cs.attacker_ids.erase(oid)
		cs.defenders.erase(oid)
		cs.blockers.erase(oid)
	for k in cs.blockers.keys():
		if (cs.blockers[k] as Array).has(oid):
			(cs.blockers[k] as Array).erase(oid)
			was = true
	return was


## "When you lose control of the creature, tap it.", "Sacrifice it when you lose control of ~." (delayed triggers, CR 603.7):
## GameState.when_over {lasts, oid, act, pid, src} goes onto the stack once its duration is over.
static func _when_over(engine: RulesEngine) -> void:
	var st := engine.state
	if st.when_over.is_empty():
		return
	var still: Array = []
	var due: Array = []
	for w in st.when_over:
		if not Lasting.over(st, w.lasts, int(w.oid)):
			still.append(w)
		else:
			due.append(w)
	st.when_over = still
	for d in due:
		var fx := AbilityEffect.new()
		fx.kind = &"DELAYED_ACT"
		fx.params = {"action": str(d.act), "object_id": int(d.oid)}
		engine.put_synthetic(st.objects.get(int(d.src)) as GameObject, int(d.pid), [fx], {}, int(d.src))
