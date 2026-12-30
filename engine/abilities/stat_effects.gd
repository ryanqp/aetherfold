extends RefCounted
## Effects about a creature's own numbers (read by engine/cards/stat_words.gd).
## No class_name: preload it (StatEffects).
##
## BITE: creatures deal damage themselves (CR 120.1), each as much as its own power: "target creature you control deals damage equal to its power to
##   each opponent", "each tapped creature deals damage to itself equal to its power".
##   by: whose damage it is: {target: slot} / {self} / {trigger_object} / {attached} / {moved} / {created} / {each: query}
##   to: [{target: slot} / {who: player word} / {each: query} ("other" is about the dealer) / {self} (the source) / {trigger_object} /
##        {itself} / {its_controller} / {its_owner}]
##   stat "power"/"toughness", mult, add; or n: an amount instead of its own number.
## DOUBLE_PT: which (self / target / trigger_object / attached / moved / each), power_only, times (2, 3 for triple) until end of turn (CR 701.10).

const KINDS := ["BITE", "DOUBLE_PT"]


static func handles(kind: String) -> bool:
	return kind in KINDS


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	match str(fx.kind):
		"BITE":
			_bite(ex, engine, entry, source, fx)
		"DOUBLE_PT":
			_double(ex, engine, entry, source, fx)


static func _which(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, ref: Dictionary) -> Array:
	var ask := AbilityEffect.new()
	ask.kind = &"BITE"
	ask.params = ref
	return ex._affected(engine, entry, source, ask)


static func _bite(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var by: Dictionary = fx.params["by"]
	var stat := str(fx.params.get("stat", "power"))
	var hits: Array = []
	for raw in _which(ex, engine, entry, source, by):
		var o := raw as GameObject
		hits.append([o, int(o.counters.get("loyalty", 0)) if stat == "loyalty" else (engine.power_of(o) if stat == "power" else engine.toughness_of(o))])
	## A creature that has left still deals it, as it last was (CR 608.2h); a target that has left doesn't (CR 608.2b).
	if hits.is_empty() and (by.has("trigger_object") or by.has("self")):
		var was := "" if by.has("trigger_object") else "self_"
		var gone: GameObject = entry.ctx["was"] if by.has("trigger_object") and entry.ctx.get("was") is GameObject else source
		if gone != null and entry.ctx.has(was + stat):
			hits.append([gone, int(entry.ctx[was + stat])])
	## ("... and destroy it. That creature deals 4 damage to its controller.": the one the event was about)
	if hits.is_empty() and by.has("target") and int(by["target"]) < entry.target_slots.size() \
			and str((entry.target_slots[int(by["target"])] as Dictionary).get("kind", "")) == "NOTHING":
		var left := engine.as_it_left(int(entry.targets[int(by["target"])]))
		if not left.is_empty():
			hits.append([left["old"], int((left["lki"] as Dictionary).get(stat, 0))])
	for hit in hits:
		var dealer: GameObject = hit[0]
		var n := ex._value(engine, entry, source, fx.params["n"]) if fx.params.has("n") else int(hit[1]) * int(fx.params.get("mult", 1)) + int(fx.params.get("add", 0))
		if n <= 0:
			continue
		for to in fx.params["to"]:
			_hit(ex, engine, entry, source, dealer, n, to)
	if engine.sba != null:
		engine.sba.check(engine)


static func _hit(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, dealer: GameObject, n: int, to: Dictionary) -> void:
	if to.has("who"):
		for pid in ex._players_for(engine, entry, str(to["who"])):
			ex._damage_player(engine, entry, int(pid), n, dealer.object_id)
		return
	if to.has("its_controller") or to.has("its_owner"):
		ex._damage_player(engine, entry, dealer.controller_id if to.has("its_controller") else dealer.owner_id, n, dealer.object_id)
		return
	var struck: Array = []
	if to.has("itself"):
		struck = [dealer]
	elif to.has("each"):
		struck = ex._each(engine, entry, dealer if (to["each"] as Dictionary).has("other") else source, to["each"])
	elif to.has("target"):
		var slot := int(to["target"])
		var pid2 := TargetingManager.decode_player(int(entry.targets[slot])) if slot < entry.targets.size() else -1
		if pid2 >= 0 and pid2 < engine.state.players.size():
			ex._damage_player(engine, entry, pid2, n, dealer.object_id)
			return
		struck = _which(ex, engine, entry, source, to)
	else:
		struck = _which(ex, engine, entry, source, to)
	for o in struck:
		if (o as GameObject).zone == EngineEnums.ZoneId.BATTLEFIELD:
			entry.ctx["damage_dealt"] = int(entry.ctx.get("damage_dealt", 0)) + engine.damage_object(dealer, o, n)


## Doubling gives +X/+X where X is its current power (and toughness); a negative power goes down by that much (CR 701.10b-c).
static func _double(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var more := int(fx.params.get("times", 2)) - 1
	for raw in _which(ex, engine, entry, source, fx.params):
		var o := raw as GameObject
		if not engine.is_creature_now(o):
			continue
		var eff := ContinuousEffect.new()
		eff.object_ids = [o.object_id]
		eff.source_id = entry.source_id
		eff.controller_id = entry.controller_id
		eff.timestamp = engine.state.next_timestamp
		engine.state.next_timestamp += 1
		eff.until_eot = true
		eff.power = engine.power_of(o) * more
		if not bool(fx.params.get("power_only", false)):
			eff.toughness = engine.toughness_of(o) * more
		for kw in fx.params.get("keywords", []):
			eff.add_keywords.append(str(kw))
		engine.state.effects.append(eff)
