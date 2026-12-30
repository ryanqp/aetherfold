extends RefCounted
## Effects FairWords writes, about Attractions and stickers (their rules are in engine/keywords/fair.gd):
##   OPEN_ATTRACTION {n}          open that many Attractions
##   CLAIM_PRIZE     {}           the prize of the Attraction this ability is on: its PRIZE ability triggers
##   TICKETS         {n}          that many tickets ({TK})
##   STICK           {kind: "" | NAME | ART | ABILITY | PT, on: {self} | {query} | {yard: query}, times, apart, free: the most its ticket cost may be}
##                   you put a sticker on that; `free`: without paying its tickets; `times`: up to that many, one after another
##   CHOOSE_LETTER   {}           a letter is chosen for ~
##   ON_A_RIDE       {target}     it phases out until you roll a 3 or less while rolling to visit your Attractions
##   SIDESHOW        {name}       that counter goes on an Attraction of yours without one; whenever you visit it, the card just exiled is copied
## No class_name: preload it (FairEffects).

const Fair = preload("res://engine/keywords/fair.gd")
const KINDS := ["OPEN_ATTRACTION", "CLAIM_PRIZE", "TICKETS", "STICK", "CHOOSE_LETTER", "ON_A_RIDE", "SIDESHOW"]


static func handles(kind: String) -> bool:
	return KINDS.has(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p: Dictionary = fx.params
	var pid := entry.controller_id
	match str(fx.kind):
		"OPEN_ATTRACTION":
			for _i in maxi(0, ex._value(engine, entry, source, p.get("n", 1))):
				if Fair.open(engine, pid) == null:
					break
		"CLAIM_PRIZE":
			var ride: GameObject = engine.state.objects.get(entry.source_id)
			if ride != null and ride.zone == EngineEnums.ZoneId.BATTLEFIELD:
				ex._note(engine, pid, "%s claims the prize of %s!" % [engine.state.players[pid].name, ex._name_of(engine, ride.object_id)])
				engine.triggers.fire_object_event(engine, "PRIZE", ride, engine.triggers._ctx_for(engine, ride))
		"TICKETS":
			var n := maxi(0, ex._value(engine, entry, source, p.get("n", 1)))
			if n > 0:
				engine.state.players[pid].tickets += n
				ex._note(engine, pid, "%s gets %d ticket%s." % [engine.state.players[pid].name, n, "" if n == 1 else "s"])
		"STICK":
			_stick(ex, engine, entry, source, p)
		"CHOOSE_LETTER":
			_letter(ex, engine, entry, source)
		"SIDESHOW":
			var booths := Fair._mine(engine, pid).filter(func(o: GameObject) -> bool: return int(o.counters.get(str(p["name"]), 0)) == 0)
			var act: GameObject = engine.state.objects.get(int(entry.ctx.get("last_moved", 0)))
			if booths.is_empty():
				return
			var ans := ex._ask(engine, entry, pid, "booth_%d" % entry.cursor, "Choose an Attraction.", booths.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)))
			if ans.s == "paused":
				return
			var booth: GameObject = engine.state.objects.get(int(ans.value)) if ans.s == "picked" else booths[0]
			engine.add_counters(booth, str(p["name"]), 1, pid)
			if act != null and act.zone == EngineEnums.ZoneId.EXILE:
				act.marks["exiled_with"] = booth.object_id
				booth.marks["sideshow"] = (booth.marks.get("sideshow", []) as Array) + [{"card": act.object_id, "by": pid}]
		"ON_A_RIDE":
			var rider := AbilityExecutor.SpareEffects._aim(engine, entry, p)
			var wheel: GameObject = engine.state.objects.get(entry.source_id)
			if rider == null or rider.zone != EngineEnums.ZoneId.BATTLEFIELD:
				return
			if wheel != null:
				wheel.marks["rode"] = (wheel.marks.get("rode", []) as Array) + [rider.object_id]
			var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
			var group: Array = [rider]
			for aid in bf.object_ids:
				var att: GameObject = engine.state.objects.get(aid)
				if att != null and att.attached_to == rider.object_id:
					group.append(att)
			for g in group:
				(g as GameObject).phased_out = true
				(g as GameObject).marks["on a ride"] = pid
				bf.object_ids.erase((g as GameObject).object_id)
			for g2 in group:
				engine.triggers.fire_object_event(engine, "PHASED_OUT", g2, engine.triggers._ctx_for(engine, g2))


# --- Putting a sticker on something ----------------------------------------------------------------------------------------------------------------

## The stickers of that kind this player could put somewhere now: still on their sheets, and their tickets can be paid.
static func _at_hand(engine: RulesEngine, pid: int, kind: String, free_up_to: int) -> Array:
	var out: Array = []
	var art := false
	for st in Fair.stickers(engine, pid):
		if int(st["on"]) != 0 or (kind != "" and str(st["kind"]) != kind):
			continue
		if int(st["cost"]) > (free_up_to if free_up_to >= 0 else engine.state.players[pid].tickets):
			continue
		## (one art sticker is as good as another)
		if str(st["kind"]) == "ART":
			if art:
				continue
			art = true
		out.append(st)
	return out


static func _stick(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var pid := entry.controller_id
	var free_up_to := ex._value(engine, entry, source, p["free"]) if p.has("free") else -1
	var used: Array = entry.choices.get("stuck_%d" % entry.cursor, [])
	for i in range(used.size(), int(p.get("times", 1))):
		var pool := _at_hand(engine, pid, str(p.get("kind", "")), free_up_to)
		var places := _places(ex, engine, entry, source, p["on"])
		if pool.is_empty() or places.is_empty():
			return
		var key := "stick_%d_%d" % [entry.cursor, i]
		## (each one after the first is a choice of its own)
		var more := i > 0 or int(p.get("times", 1)) > 1
		var want := _bot_choice(engine, pool, places)
		var place: GameObject = places[0]
		if places.size() > 1:
			var where := ex._ask(engine, entry, pid, key + "_on", "Put a sticker on which one?", places.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)), more)
			if where.s == "paused" or where.s == "declined":
				return
			place = engine.state.objects.get(int(where.value)) if where.s == "picked" else want[0]
		var which := ex._ask(engine, entry, pid, key + "_what", "Which sticker goes on %s? You have %d ticket%s." % [Fair.name_of(place), engine.state.players[pid].tickets,
			"" if engine.state.players[pid].tickets == 1 else "s"], pool.map(func(st: Dictionary) -> Dictionary: return _option(st)), more and places.size() == 1)
		if which.s == "paused" or which.s == "declined":
			return
		var st: Dictionary = want[1]
		if which.s == "picked":
			for one in pool:
				if str(one["id"]) == str(which.value):
					st = one
		var spot := 0
		if str(st["kind"]) == "NAME":
			var spots := Fair.spots(place)
			spot = int(spots[0])
			if spots.size() > 1:
				var words := Fair.name_of(place).split(" ", false)
				var at := ex._ask(engine, entry, pid, key + "_at", "Where does the word \"%s\" go?" % str(st["word"]), spots.map(func(k: int) -> Dictionary:
					var read := Array(words)
					read.insert(k, str(st["word"]))
					return {"value": k, "label": " ".join(PackedStringArray(read)), "detail": ""}))
				if at.s == "paused":
					return
				if at.s == "picked":
					spot = int(at.value)
		Fair.place(engine, pid, st, place, free_up_to >= 0, spot)
		entry.ctx["sticker_word"] = str(st.get("word", ""))
		used = used + [str(st["id"])]
		entry.choices["stuck_%d" % entry.cursor] = used


static func _option(st: Dictionary) -> Dictionary:
	var cost := "%d ticket%s" % [int(st["cost"]), "" if int(st["cost"]) == 1 else "s"] if int(st["cost"]) > 0 else "free"
	var kind: String = {"NAME": "Name sticker", "ART": "Art sticker", "ABILITY": "Ability sticker", "PT": "Power and toughness sticker"}[str(st["kind"])]
	return {"value": str(st["id"]), "label": Fair.label(st).substr(0, 1).to_upper() + Fair.label(st).substr(1), "detail": "%s, %s (%s)" % [kind, cost, str(st["sheet"])]}


## What a sticker may go on: always something the player owns (CR 123.3).
static func _places(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, where: Dictionary) -> Array:
	var out: Array = []
	if bool(where.get("self", false)):
		var me: GameObject = engine.state.objects.get(entry.source_id)
		if me != null and me.owner_id == entry.controller_id and me.zone in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.STACK]:
			out.append(me)
		return out
	if where.has("yard"):
		for cid in engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, entry.controller_id).object_ids:
			var c: GameObject = engine.state.objects.get(cid)
			if c != null and Query._matches(c, ex._ref(entry, source), where["yard"]):
				out.append(c)
		return out
	for o in ex._each(engine, entry, source, where["query"]):
		if (o as GameObject).owner_id == entry.controller_id:
			out.append(o)
	return out


## The bot: the size sticker that makes one of its creatures grow most, else the dearest ability for its biggest creature, else whatever is free.
static func _bot_choice(engine: RulesEngine, pool: Array, places: Array) -> Array:
	var best: Array = [places[0], pool[0]]
	var most := 0
	for st in pool:
		for o in places:
			var g := o as GameObject
			var beast: bool = g.definition is CardDefinition and (g.definition as CardDefinition).is_creature()
			var worth := 0
			match str((st as Dictionary)["kind"]):
				"PT":
					worth = 10 * (int(st["p"]) + int(st["t"]) - engine.power_of(g) - engine.toughness_of(g)) if beast and g.zone == EngineEnums.ZoneId.BATTLEFIELD else 0
				"ABILITY":
					worth = 5 * int(st["cost"]) + (engine.power_of(g) if g.zone == EngineEnums.ZoneId.BATTLEFIELD else 0) if beast else 0
				_:
					worth = 1
			if worth > most:
				most = worth
				best = [g, st]
	return best


static func _letter(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	if source == null:
		return
	var count := {}
	for st in Fair.on(engine.state, source, "NAME"):
		var first := str(st["word"]).left(1).to_lower()
		count[first] = int(count.get(first, 0)) + 1
	var best := "a"
	var options: Array = []
	for k in 26:
		var c := String.chr(97 + k)
		if int(count.get(c, 0)) > int(count.get(best, 0)):
			best = c
		options.append({"value": c, "label": c.to_upper(), "detail": ""})
	var ans := ex._ask(engine, entry, entry.controller_id, "letter_%d" % entry.cursor, "Choose a letter.", options)
	if ans.s == "paused":
		return
	source.marks["letter"] = str(ans.value) if ans.s == "picked" else best
	ex._note(engine, entry.controller_id, "%s: the letter %s." % [ex._name_of(engine, source.object_id), str(source.marks["letter"]).to_upper()])
