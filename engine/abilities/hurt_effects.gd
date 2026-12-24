extends RefCounted
## What an ability's own damage did (HurtWords): effects with `hurt: true` leave every object and player they dealt damage to in
## ctx["hurt"] as {o | player, n, excess}. Preload it (HurtEffects).


static func note(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	if not bool(fx.params.get("hurt", false)):
		return
	var got: Array = entry.ctx.get_or_add("hurt", [])
	for raw in engine.state.log.since(int(entry.ctx.get("tally_at_%d" % entry.cursor, engine.state.log.seq()))):
		var ev := raw as GameEvent
		if ev.type != EngineEnums.EventType.DAMAGE or int(ev.payload.get("amount", 0)) <= 0:
			continue
		if ev.payload.has("to_player"):
			got.append({"player": int(ev.payload["to_player"]), "n": int(ev.payload["amount"]), "excess": 0})
		elif ev.payload.get("to_ref") is GameObject:
			got.append({"o": ev.payload["to_ref"], "n": int(ev.payload["amount"]), "excess": int(ev.payload.get("excess", 0))})


## The objects dealt damage, each once.
static func objects(entry: StackEntry, source: GameObject, q: Dictionary, still_there: bool) -> Array:
	var out: Array = []
	for raw in entry.ctx.get("hurt", []):
		var o: GameObject = (raw as Dictionary).get("o")
		if o == null or out.has(o) or (still_there and o.zone != EngineEnums.ZoneId.BATTLEFIELD):
			continue
		if q.is_empty() or Query._matches(o, source if source != null else o, q):
			out.append(o)
	return out


static func players(engine: RulesEngine, entry: StackEntry) -> Array:
	var out: Array = []
	for raw in entry.ctx.get("hurt", []):
		var pid := int((raw as Dictionary).get("player", -1))
		if pid >= 0 and not out.has(pid) and not engine.state.players[pid].lost:
			out.append(pid)
	return out


static func value(engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> int:
	var q: Dictionary = d.get("query", {})
	match str(d.get("what", "objects")):
		"players":
			return players(engine, entry).size()
		"objects":
			return objects(entry, source, q, false).size()
		"excess_turn":
			## ("if that creature was dealt excess damage this turn, … where X is that excess damage": the creature the trigger is about)
			var it: Variant = entry.ctx.get("was", engine.state.objects.get(int(entry.ctx.get("object_id", 0))))
			return int((it as GameObject).marks.get("excess", 0)) if it is GameObject and int((it as GameObject).marks.get("excess_turn", -1)) == engine.state.turn_number else 0
	var sum := 0
	var fits := objects(entry, source, q, false)
	for raw in entry.ctx.get("hurt", []):
		var h: Dictionary = raw
		if h.has("o") and fits.has(h["o"]):
			sum += int(h["excess"]) if str(d["what"]) == "excess" else int(h["n"])
		elif h.has("player") and str(d["what"]) == "damage" and q.is_empty():
			sum += int(h["n"])
	return sum
