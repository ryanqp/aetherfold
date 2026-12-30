extends RefCounted
## Cards on their way to a graveyard that go somewhere else (CR 614.6), from the rules InsteadWords reads: statics `goes_instead` of what is
## on the battlefield, and the ones an effect made for this turn (GameState.goes_instead). ZoneManager.move asks as something moves.
## No class_name: preload it (InsteadRules).

const ZONES := {"EXILE": EngineEnums.ZoneId.EXILE, "HAND": EngineEnums.ZoneId.HAND, "TOP": EngineEnums.ZoneId.LIBRARY, "BOTTOM": EngineEnums.ZoneId.LIBRARY}


## {rule, src} for `obj` about to be put into a graveyard, {} when nothing is said about it.
static func on_the_way(state: GameState, obj: GameObject) -> Dictionary:
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return {}
	for oid in bf.sources():
		var src: GameObject = state.objects.get(oid)
		if src == null or src.phased_out or src.face_down or not (src.definition is CardDefinition):
			continue
		for a in (src.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and ab.static_spec.has("goes_instead") and ab.speaks(src, "goes_instead") \
					and _covers(state, src, ab.static_spec["goes_instead"], obj) and not (state.layers != null and state.layers.loses_abilities(state, src)):
				return {"rule": ab.static_spec["goes_instead"], "src": src}
	for g in state.goes_instead:
		if int(g["turn"]) == state.turn_number and _covers(state, g["src"], g["rule"], obj):
			return {"rule": g["rule"], "src": g["src"]}
	return {}


static func _covers(state: GameState, src: GameObject, rule: Dictionary, obj: GameObject) -> bool:
	var here := obj.zone == EngineEnums.ZoneId.BATTLEFIELD
	if (str(rule["from"]) == "BATTLEFIELD" or bool(rule.get("from_play", false))) and not here:
		return false
	## ("a creature card not on the battlefield")
	if str(rule["from"]) == "ELSEWHERE" and here:
		return false
	if not bool(rule.get("tokens", true)) and (obj.is_token or obj.spell_copy):
		return false
	if bool(rule.get("not_cycled", false)) and obj.marks.has("being_cycled"):
		return false
	if rule.has("self"):
		return obj == src
	if rule.has("host"):
		return src.attached_to == obj.object_id
	match str(rule.get("owner", "ANY")):
		"YOU":
			if obj.owner_id != src.controller_id:
				return false
		"OPPONENT":
			if obj.owner_id == src.controller_id:
				return false
		"HOST":
			if src.attached_to != TargetingManager.PLAYER_ID_BASE + obj.owner_id:
				return false
	if bool(rule.get("not_yours", false)) and obj.controller_id == src.controller_id:
		return false
	if rule.has("dealt_by"):
		var by: Dictionary = obj.marks.get("damaged_by", {}) if int(obj.marks.get("damaged_by_turn", -1)) == state.turn_number else {}
		match str(rule["dealt_by"]):
			"SELF":
				if not by.has(src.object_id):
					return false
			"HOST":
				if src.attached_to == 0 or not by.has(src.attached_to):
					return false
			"YOURS":
				if not by.values().has(src.controller_id):
					return false
	var q: Dictionary = rule.get("query", {})
	return q.is_empty() or Query._matches(obj, src, q)


## What comes with it, after the card has moved (`card` is null when it was a token).
static func afterwards(engine: RulesEngine, hit: Dictionary, was: GameObject, card: GameObject, power: int) -> void:
	var rule: Dictionary = hit["rule"]
	var src: GameObject = hit["src"]
	if card != null and rule.has("counter"):
		card.counters[str(rule["counter"]["name"])] = int(rule["counter"]["n"])
	## ("Until that player's next turn, that player plays with that card revealed in their hand and can't play it.")
	if card != null and bool(rule.get("held_open", false)):
		card.marks["held_open"] = engine.state.players[card.owner_id].turns_taken
	## ("Return it to the battlefield under its owner's control at the beginning of the next end step.")
	if card != null and bool(rule.get("back", false)):
		engine.state.delayed.append({"step": "END", "whose": "ANY", "turn": engine.state.turn_number, "step_index": int(engine.state.step), "controller": src.controller_id,
			"object_id": card.object_id, "action": "RETURN_BATTLEFIELD"})
	var then: Dictionary = rule.get("then", {})
	if then.has("gain"):
		engine.gain_life(src.controller_id, int(then["gain"]))
	if then.has("power_counters") and power > 0 and src.zone == EngineEnums.ZoneId.BATTLEFIELD:
		engine.executor.put_counters_on(engine, src, "+1/+1", power)
	if then.has("extra_turn"):
		engine.state.extra_turns.insert(0, {"pid": was.controller_id, "lose": false})
	if rule.has("when") and engine.triggers != null:
		var loader := IrLoader.new()
		var made: Array = loader.from_dict({"abilities": [rule["when"]]})
		if loader.errors.is_empty() and not made.is_empty():
			engine.triggers._put_trigger(engine, src, made[0] as Ability, {"last_moved": card.object_id} if card != null else {})
