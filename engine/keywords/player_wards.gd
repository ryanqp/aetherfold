extends RefCounted
## What a player has, or can't have happen to them, the way permanents have keywords: shroud, hexproof, protection from something (CR 702.11c, 702.16,
## 702.18), a life total that can't change (CR 119.7-119.8), no counters.
##   static `player_has`: {what: [...], who: YOU | OPPONENTS | EACH}
##   PLAYER_GAINS {what: [...], who, until: TURN | NEXT_TURN | THEIR_NEXT_TURN | SOURCE (while ~ is there), color}   for a while (GameState.player_wards); `color`: a color is chosen
## Each of `what`: "shroud", "hexproof", "hexproof from ...", "protection from ...", "life fixed", "no life loss", "cant lose", "no poison", "no counters".
## Read by engine/cards/ward_words.gd. No class_name: preload it (PlayerWards).

const KINDS := ["PLAYER_GAINS"]
const RuleWords = preload("res://engine/cards/rule_words.gd")
const HUES := {"W": "white", "U": "blue", "B": "black", "R": "red", "G": "green"}


static func handles(kind: String) -> bool:
	return kind in KINDS


## [{what, src}]: everything that player has now.
static func of(engine: RulesEngine, pid: int) -> Array:
	var out: Array = []
	for pair in RuleWords.standing(engine.state, "player_has"):
		var src: GameObject = pair[0]
		var has: Dictionary = pair[1]["player_has"]
		var who := str(has.get("who", "YOU"))
		if who != "EACH" and (src.controller_id == pid) != (who == "YOU"):
			continue
		for w in has["what"]:
			var said := LayerManager.settled_keyword(str(w), src).to_lower() if str(w).contains(" the chosen ") else str(w)
			if said != "":
				out.append({"what": said, "src": src})
	for g in engine.state.player_wards:
		if int(g.pid) == pid and _lasts(engine.state, g):
			for w in g.what:
				out.append({"what": str(w), "src": g.src})
	return out


static func _lasts(st: GameState, g: Dictionary) -> bool:
	## ("for as long as ~ remains on the battlefield")
	if str(g.until) == "SOURCE":
		var from := g.src as GameObject
		return from != null and from.zone == EngineEnums.ZoneId.BATTLEFIELD and st.objects.get(from.object_id) == from
	return int(g.turn) == st.turn_number if str(g.until) == "TURN" else int(st.players[int(g.by)].turns_taken) == int(g.turns)


static func has(engine: RulesEngine, pid: int, what: String) -> bool:
	return of(engine, pid).any(func(w: Dictionary) -> bool: return str(w.what) == what)


## Whether a spell or ability of `source`, controlled by `by`, can't target that player.
static func untargetable(engine: RulesEngine, pid: int, source: GameObject, by: int) -> bool:
	for w in of(engine, pid):
		var what := str(w.what)
		if what == "shroud" or (what == "hexproof" and by != pid) or (what.begins_with("protection from ") and _from(engine, pid, source, what)) \
				or (what.begins_with("hexproof from ") and by != pid and engine.has_quality(source, KeywordDb.qualities(what))):
			return true
	return false


## Protection (CR 702.16): damage from such a source is prevented, such Auras fall off.
static func protected(engine: RulesEngine, pid: int, source: GameObject) -> bool:
	return source != null and of(engine, pid).any(func(w: Dictionary) -> bool:
		return str(w.what).begins_with("protection from ") and _from(engine, pid, source, str(w.what)))


static func _from(engine: RulesEngine, pid: int, source: GameObject, what: String) -> bool:
	if source == null:
		return what == "protection from everything"
	if what == "protection from your opponents":
		return source.controller_id != pid
	if what.begins_with("protection from player "):
		return source.controller_id == int(what.trim_prefix("protection from player "))
	if what.begins_with("protection from the name ") and Query.also_named(source, what.to_lower().trim_prefix("protection from the name ")):
		return true
	if what.begins_with("protection from the name "):
		return str((source.definition as CardDefinition).name if source.definition is CardDefinition else "").to_lower() == what.to_lower().trim_prefix("protection from the name ")
	return engine.has_quality(source, KeywordDb.qualities(what))


## Whether that player's life total can go up / down (CR 119.7, 119.8).
static func can_gain(engine: RulesEngine, pid: int) -> bool:
	return not has(engine, pid, "life fixed")


static func can_lose(engine: RulesEngine, pid: int) -> bool:
	return not of(engine, pid).any(func(w: Dictionary) -> bool: return str(w.what) in ["life fixed", "no life loss"])


## Whether that player can get counters of that kind ("poison", "energy", "rad", "experience").
static func can_get(engine: RulesEngine, pid: int, kind: String) -> bool:
	return not of(engine, pid).any(func(w: Dictionary) -> bool: return str(w.what) == "no counters" or str(w.what) == "no " + kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var hue := ""
	if bool(fx.params.get("color", false)):
		var options: Array = []
		for c in _worst_colors(engine, entry.controller_id):
			options.append({"value": c, "label": str(HUES[c]).capitalize()})
		var ans := ex._ask(engine, entry, entry.controller_id, "ward_color_%d" % entry.cursor, "Choose a color.", options)
		if ans.s == "paused":
			return
		hue = str(HUES[str(ans.value) if ans.s == "picked" else str(options[0]["value"])])
	var what: Array = (fx.params.get("what", []) as Array).map(func(w: String) -> String:
		if w.ends_with("the chosen color") and source != null and hue == "":
			return LayerManager.settled_keyword(w, source).to_lower()
		if w == "protection from that player":
			return "protection from player %d" % _named(ex, engine, entry)
		return w.replace("the color of your choice", hue))
	for pid in ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
		var by := int(pid) if str(fx.params.get("until", "TURN")) == "THEIR_NEXT_TURN" else entry.controller_id
		engine.state.player_wards.append({"pid": int(pid), "what": what, "until": str(fx.params.get("until", "TURN")), "by": by, "src": ex._ref(entry, source),
			"turn": engine.state.turn_number, "turns": engine.state.players[by].turns_taken})
		ex._note(engine, int(pid), "%s: %s." % [str(engine.state.players[int(pid)].name), ", ".join(PackedStringArray(what))])


## The player an ability has just named ("target opponent ... protection from that player").
static func _named(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> int:
	for t in entry.targets:
		var pid := TargetingManager.decode_player(int(t))
		if pid >= 0:
			return pid
	var seats: Array = ex._players_for(engine, entry, "TRIGGER_PLAYER")
	return int(seats[0]) if not seats.is_empty() else -1


## Colors, the ones the rivals have most of on the battlefield first.
static func _worst_colors(engine: RulesEngine, pid: int) -> Array:
	var tally := {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0}
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o != null and o.controller_id != pid and o.definition is CardDefinition:
			for c in o.colors_now():
				if tally.has(str(c)):
					tally[str(c)] += 1
	var order: Array = tally.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return int(tally[a]) > int(tally[b]))
	return order
