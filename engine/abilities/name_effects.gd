extends RefCounted

## Choosing a card name (CR 201.4). Two effects share it:
##   CHOOSE_NAME  "As ~ enters, choose a [nonland] card name": the permanent remembers it (GameObject.chosen_name)
##   NAME_CARD    "Choose a nonland card name. Search target player's ... for all cards with that name": only this spell or ability does
##                (entry.ctx["named"]; AbilityExecutor._ref hands it to every filter as "$chosen")
## `filter` says which names are allowed, `about` whose cards the rival should think of (OWN_HAND, OWN_LIBRARY, otherwise an opponent's).
## A person may name any card in the game: the decision has any_name, and the screen offers a box to type in next to the cards in view.
## Preload this file, it has no class name: const NameEffects := preload("res://engine/abilities/name_effects.gd").

const OPEN_ZONES := [EngineEnums.ZoneId.GRAVEYARD, EngineEnums.ZoneId.EXILE, EngineEnums.ZoneId.COMMAND]


static func run(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var lasting := str(fx.kind) == "CHOOSE_NAME"
	if lasting and source == null:
		return
	var pid := entry.controller_id
	var filt: Dictionary = fx.params.get("filter", {})
	if bool(fx.params.get("nonland", false)):
		filt = {"not_type": "land"}
	var seen := _in_view(engine, pid, filt)
	var name := ""
	if engine.interactive_seats.has(pid):
		if not entry.choices.has("chosen_name"):
			_pause(engine, entry, ex._name_of(engine, entry.source_id) if source != null else "this", filt, seen)
			return
		name = str(entry.choices["chosen_name"])
	else:
		name = _rivals_pick(engine, pid, filt, str(fx.params.get("about", "")), seen)
	if name == "":
		return
	if lasting:
		source.chosen_name = name
	else:
		entry.ctx["named"] = name
	ex._note(engine, pid, "%s names %s." % [ex._name_of(engine, entry.source_id) if source != null else engine.state.players[pid].name, name])


## A name said by that player in the middle of an effect ("each player chooses a card name"): null while the question is open.
static func ask(_ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, link: String, what: String, filt: Dictionary = {}, about: String = "") -> Variant:
	var seen := _in_view(engine, pid, filt)
	if not engine.interactive_seats.has(pid):
		return _rivals_pick(engine, pid, filt, about, seen)
	if not entry.choices.has(link):
		_pause(engine, entry, what, filt, seen, pid, link)
		return null
	return str(entry.choices[link])


static func _pause(engine: RulesEngine, entry: StackEntry, what: String, filt: Dictionary, seen: Dictionary, pid: int = -1, link: String = "chosen_name") -> void:
	var dec := PlayerDecision.new()
	dec.decision_id = engine.state.next_stack_id
	dec.kind = &"PICK"
	dec.player_id = pid if pid >= 0 else entry.controller_id
	dec.stack_id = entry.stack_id
	dec.link = link
	dec.prompt = "Choose a card name for %s.\nType any card's name, or pick one that's in view." % what
	dec.any_name = true
	dec.name_filter = filt
	for side in ["theirs", "mine"]:
		var names: Array = (seen[side] as Dictionary).keys()
		names.sort()
		for n in names:
			dec.candidates.append(str(n))
			dec.info[str(n)] = {"label": str(n), "detail": "An opponent's card" if side == "theirs" else "Your card"}
	engine.state.pending_decision = dec
	engine.state.mode = EngineEnums.EngineMode.AWAITING_DECISION
	engine.state.awaiting = {player_id = dec.player_id, type = &"decision", decision_id = dec.decision_id}


## The names of the cards everyone can see that fit: {theirs: {name: true}, mine: {name: true}}, and "useful": what the rival would stop.
static func _in_view(engine: RulesEngine, pid: int, filt: Dictionary) -> Dictionary:
	var out := {"theirs": {}, "mine": {}, "useful": "", "commander": ""}
	var zones: Array = [engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)]
	for p in engine.state.players.size():
		for zid in OPEN_ZONES:
			zones.append(engine.state.zones.get_zone(zid, p))
	for z in zones:
		if z == null:
			continue
		for oid in (z as Zone).object_ids:
			var o: GameObject = engine.state.objects.get(oid)
			if o == null or o.face_down or o.is_token or not (o.definition is CardDefinition) or not fits(o.definition as CardDefinition, filt):
				continue
			var d := o.definition as CardDefinition
			if o.controller_id == pid:
				out["mine"][d.name] = true
				continue
			out["theirs"][d.name] = true
			if o.is_commander and out["commander"] == "":
				out["commander"] = d.name
			if out["useful"] == "" and o.zone == EngineEnums.ZoneId.BATTLEFIELD:
				for a in d.abilities:
					if (a as Ability).is_activated():
						out["useful"] = d.name
						break
	for n in out["theirs"]:
		(out["mine"] as Dictionary).erase(n)
	return out


## The rival names the card it has the most of in its own hand or library when the name is about those; otherwise an opponent's card.
static func _rivals_pick(engine: RulesEngine, pid: int, filt: Dictionary, about: String, seen: Dictionary) -> String:
	if about.begins_with("OWN_"):
		var z: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND if about == "OWN_HAND" else EngineEnums.ZoneId.LIBRARY, pid)
		var many := {}
		for oid in z.object_ids:
			var o: GameObject = engine.state.objects.get(oid)
			if o != null and o.definition is CardDefinition and fits(o.definition as CardDefinition, filt):
				var n := (o.definition as CardDefinition).name
				many[n] = int(many.get(n, 0)) + 1
		var best := ""
		for n in many:
			if best == "" or int(many[n]) > int(many[best]):
				best = str(n)
		if best != "":
			return best
	for guess in [str(seen["useful"]), str(seen["commander"])]:
		if guess != "":
			return guess
	for side in ["theirs", "mine"]:
		var names: Array = (seen[side] as Dictionary).keys()
		names.sort()
		if not names.is_empty():
			return str(names[0])
	return "Sol Ring" if fits(null, filt) else ""


## May a card with this definition be named? ("a nonland card name", "a creature card name", "other than a basic land card name")
static func fits(d: CardDefinition, filt: Dictionary) -> bool:
	if filt.is_empty():
		return true
	if d == null:
		return false
	var o := GameObject.new()
	o.definition = d
	o.zone = EngineEnums.ZoneId.LIBRARY
	return Query._matches(o, null, filt)


## The name as printed when `text` is a card that may be named, else "".
static func named(engine: RulesEngine, text: String, filt: Dictionary) -> String:
	if engine.cards == null or text.strip_edges() == "":
		return ""
	var d := engine.cards.definition_for(text.strip_edges())
	return d.name if d != null and fits(d, filt) else ""
