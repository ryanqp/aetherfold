extends RefCounted

## SEEK: a search of your own library (graveyard, hand) told in several sentences (CR 701.19): "Search your library for up to four cards with
## different names and reveal them. Target opponent chooses two of those cards. Put the chosen cards into your graveyard and the rest into your
## hand. Then shuffle." Read by engine/cards/seek_words.gd. Params:
##   zones     ["LIBRARY", "GRAVEYARD", "HAND"]; and_or: any of them, so the library is only shuffled when it was used
##   picks     [{filter, n, any, up_to, like: [{what, of, not}], total_mv}]: n cards of each kind. like: compared with something else, what =
##             name | color | creature type | land type | mana value | enchants, of = {target} {each: query} {trigger} {self} {tally} {attached}
##   different "name", "power": no two of the cards found have the same; exactly: that many or none
##   opp       {n, who, random}: an opponent (or chance) chooses n of the cards found
##   parts     [{n: a number | "ALL" | "CHOSEN" | "REST", to: HAND | BATTLEFIELD | GRAVEYARD | EXILE | TOP | THIRD | SHUFFLE, tapped, under,
##             counters: {name: amount}, face_down}]
##   else_to   [{cond, filter, may, part}]: the first one that holds says where the card goes instead
##   picks_if  [{cond, picks}]: what is looked for instead when that is so
##   also      the card the effect before it exiled goes where the first part says too ("put both cards onto the battlefield")
##   reveal    what was found is shown
## What was found is in ctx.picked_names and ctx.picked_ids, the one put onto the battlefield in ctx.last_moved.
## Preload this file, it has no class name: const SeekEffects := preload("res://engine/abilities/seek_effects.gd").

const SearchEffects := preload("res://engine/abilities/search_effects.gd")
const AttachEffects := preload("res://engine/abilities/attach_effects.gd")
const PlayEffects := preload("res://engine/abilities/play_effects.gd")
const LAND_TYPES := ["Plains", "Island", "Swamp", "Mountain", "Forest"]
const NAMES := {"HAND": "your hand", "BATTLEFIELD": "the battlefield", "GRAVEYARD": "your graveyard", "EXILE": "exile", "TOP": "the top of your library",
	"THIRD": "your library, third from the top", "SHUFFLE": "your library"}


static func run(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p := fx.params
	var me := entry.controller_id
	var key := "seek%d" % entry.cursor
	var got: Variant = _find(ex, engine, entry, source, p, key)
	if not (got is Array):
		return
	var found: Array = got
	if p.has("exactly") and found.size() < ex._value(engine, entry, source, p["exactly"]):
		found = []
	## who goes where: [[id, part]]
	var plan: Array = []
	var chosen: Array = []
	if p.has("opp"):
		var who: Variant = _others_pick(ex, engine, entry, source, p, found, key)
		if not (who is Array):
			return
		chosen = who
	var left := found.duplicate()
	for part in p.get("parts", []):
		var d: Dictionary = part
		var n: Variant = d.get("n", "ALL")
		if n is String and n == "CHOSEN":
			for id in chosen:
				plan.append([id, d])
				left.erase(id)
			continue
		if n is String:
			for id in left:
				plan.append([id, d])
			left = []
			continue
		for i in int(n):
			if left.is_empty():
				break
			var one: Variant = left[0] if left.size() == 1 else _which(ex, engine, entry, left, d, "%s_p%d_%d" % [key, plan.size(), i])
			if one == null:
				return
			plan.append([int(one), d])
			left.erase(int(one))
	## "put it onto the battlefield tapped instead if ...": decided before anything moves
	for i in plan.size():
		for raw in p.get("else_to", []):
			var other: Dictionary = raw
			var card: GameObject = engine.state.objects[int(plan[i][0])]
			if other.has("filter") and not Query._matches(card, ex._ref(entry, source), PlayEffects._settled(ex, engine, entry, source, other["filter"])):
				continue
			if other.has("cond") and not ex._cond_holds(engine, entry, source, other["cond"]):
				continue
			if bool(other.get("may", false)):
				var yes := ex._ask_yes_no(engine, entry, me, "%s_m%d" % [key, i], "Put %s onto %s%s?" % [ex._name_of(engine, card.object_id),
					NAMES[str((other["part"] as Dictionary)["to"])], " tapped" if bool((other["part"] as Dictionary).get("tapped", false)) else ""], [card.object_id])
				if yes.s == "paused":
					return
				if yes.s == "picked" and not bool(yes.value):
					continue
			plan[i][1] = other["part"]
			break
	if bool(p.get("also", false)):
		var with: GameObject = engine.state.objects.get(int(entry.ctx.get("last_moved", 0)))
		if with != null and with.zone == EngineEnums.ZoneId.EXILE:
			plan.insert(0, [with.object_id, (p["parts"] as Array)[0]])
	_carry_out(ex, engine, entry, source, p, plan, found)


static func _carry_out(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, plan: Array, found: Array) -> void:
	var me := entry.controller_id
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, me)
	var used := found.is_empty()
	var names: Array = []
	var ids: Array = []
	var shown: Array = []
	for step in plan:
		var id := int(step[0])
		var c: GameObject = engine.state.objects[id]
		used = used or c.zone == EngineEnums.ZoneId.LIBRARY
		names.append(ex._name_of(engine, id))
		var to := str((step[1] as Dictionary)["to"])
		if bool(p.get("reveal", false)) or to in ["BATTLEFIELD", "GRAVEYARD"] or (to == "EXILE" and not bool((step[1] as Dictionary).get("face_down", false))):
			shown.append(ex._name_of(engine, id))
	entry.ctx["picked_names"] = names
	var top: Array = []
	var third: Array = []
	for step in plan:
		var c2: GameObject = engine.state.objects.get(int(step[0]))
		if c2 == null:
			continue
		var part: Dictionary = step[1]
		var made: GameObject = null
		match str(part["to"]):
			"BATTLEFIELD":
				var pid := me
				if part.has("under"):
					var under: Array = ex._players_for(engine, entry, str(part["under"]))
					if under.is_empty():
						continue
					pid = int(under[0])
				made = engine.state.zones.move(c2.object_id, EngineEnums.ZoneId.BATTLEFIELD, pid)
				if made != null:
					made.tapped = made.tapped or bool(part.get("tapped", false))
					for cn in part.get("counters", {}):
						engine.add_counters(made, str(cn), ex._value(engine, entry, source, part["counters"][cn]), me)
					entry.ctx["last_moved"] = made.object_id
			"EXILE":
				made = engine.state.zones.move(c2.object_id, EngineEnums.ZoneId.EXILE, me)
				if made != null:
					made.face_down = bool(part.get("face_down", false))
					ex._remember_exiled(engine, entry, made)
			"GRAVEYARD":
				made = engine.state.zones.move(c2.object_id, EngineEnums.ZoneId.GRAVEYARD, me)
			"HAND":
				made = engine.state.zones.move(c2.object_id, EngineEnums.ZoneId.HAND, me)
			"TOP", "THIRD":
				if c2.zone != EngineEnums.ZoneId.LIBRARY:
					c2 = engine.state.zones.move(c2.object_id, EngineEnums.ZoneId.LIBRARY, me)
				if c2 != null:
					(top if str(part["to"]) == "TOP" else third).append(c2.object_id)
				made = c2
			"SHUFFLE":
				made = c2 if c2.zone == EngineEnums.ZoneId.LIBRARY else engine.state.zones.move(c2.object_id, EngineEnums.ZoneId.LIBRARY, me)
		if made != null:
			ids.append(made.object_id)
	entry.ctx["picked_ids"] = ids
	if (p.get("zones", []) as Array).has("LIBRARY"):
		engine.searched(me, me)
		if used or not bool(p.get("and_or", false)):
			engine.shuffle_library(me)
	## (put there after the shuffle)
	if not top.is_empty():
		ex._put_on_top(lib, top, engine)
	for id3 in third:
		if lib.object_ids.has(int(id3)):
			lib.object_ids.erase(int(id3))
			lib.object_ids.insert(mini(2, lib.object_ids.size()), int(id3))
	if not shown.is_empty():
		ex._note(engine, me, "Found %s." % ", ".join(PackedStringArray(shown)))


## PICKED: how many of the cards found match ("if it's an instant or sorcery card").
static func picked(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> int:
	var q := PlayEffects._settled(ex, engine, entry, source, d.get("query", {}))
	var n := 0
	for id in entry.ctx.get("picked_ids", []):
		var o: GameObject = engine.state.objects.get(int(id))
		n += 1 if o != null and (q.is_empty() or Query._matches(o, source if source != null else o, q)) else 0
	return n


# --- Finding ---------------------------------------------------------------------------------------------------------------------------------

## The ids found, or null while a person is still looking.
static func _find(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, key: String) -> Variant:
	var me := entry.controller_id
	var ref := ex._ref(entry, source)
	var out: Array = []
	var seen := {}
	var pi := 0
	var picks: Array = p.get("picks", [])
	for alt in p.get("picks_if", []):
		if ex._cond_holds(engine, entry, source, (alt as Dictionary)["cond"]):
			picks = (alt as Dictionary)["picks"]
	for raw in picks:
		var pick: Dictionary = raw
		var any := bool(pick.get("any", false))
		var n := 9999 if any else ex._value(engine, entry, source, pick.get("n", 1))
		var filt := PlayEffects._settled(ex, engine, entry, source, pick.get("filter", {}))
		var budget := ex._value(engine, entry, source, pick["total_mv"]) if pick.has("total_mv") else 1 << 30
		var spare := _spare(engine, me, p, any)
		## (a card of a certain kind needn't be found, any card must be, CR 701.19b, 701.19c)
		var may_stop := any or bool(pick.get("up_to", false)) or p.has("different") or not filt.is_empty() or pick.has("like")
		for i in n:
			var options: Array = []
			for id in _fitting(ex, engine, entry, source, p, pick, filt, ref, out, seen):
				var c: GameObject = engine.state.objects[id]
				if (c.definition as CardDefinition).cmc > budget:
					continue
				var o := ex._card_option(engine, id)
				if (p.get("zones", []) as Array).size() > 1:
					o["label"] = "%s (%s)" % [str(o["label"]), {EngineEnums.ZoneId.LIBRARY: "library", EngineEnums.ZoneId.GRAVEYARD: "graveyard"}.get(c.zone, "hand")]
				options.append(o)
			if options.is_empty():
				break
			var got := -1
			if not engine.interactive_seats.has(me):
				if i >= spare:
					break
				got = SearchEffects._best(ex, engine, me, options, false)
			else:
				var ans := ex._ask(engine, entry, me, "%s_%d_%d" % [key, pi, i], _question(p, pick, out.size(), may_stop), options, may_stop)
				if ans.s == "paused":
					return null
				if ans.s != "picked":
					break
				got = int(ans.value)
			out.append(got)
			var def := (engine.state.objects[got] as GameObject).definition as CardDefinition
			budget -= def.cmc
			if p.has("different"):
				seen[_mark(def, str(p["different"]))] = true
		pi += 1
	return out


## (the bot doesn't exile or stack its whole library when it may take as many as it likes)
static func _spare(engine: RulesEngine, me: int, p: Dictionary, any: bool) -> int:
	if not any or not (p.get("parts", []) as Array).any(func(d: Dictionary) -> bool: return str(d["to"]) in ["EXILE", "GRAVEYARD"]):
		return 9999
	return maxi(0, engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, me).object_ids.size() - 30)


static func _question(p: Dictionary, pick: Dictionary, so_far: int, may_stop: bool) -> String:
	var parts: Array = p.get("parts", [])
	var goes := ""
	if parts.size() == 1:
		goes = " to put onto %s" % NAMES["BATTLEFIELD"] if str(parts[0]["to"]) == "BATTLEFIELD" else " for %s" % NAMES[str(parts[0]["to"])]
		if str(parts[0]["to"]) == "TOP" and (bool(pick.get("any", false)) or str(pick.get("n", 1)) != "1"):
			goes += " (the first one you choose ends up on top)"
	if not (p.get("zones", []) as Array).has("LIBRARY"):
		return "Choose a card from your %s%s%s." % [" or ".join(PackedStringArray((p.get("zones", []) as Array).map(func(z: Variant) -> String: return str(z).to_lower()))),
			goes, " (or skip)" if may_stop else ""]
	return "Search your %s: choose a card%s%s%s." % [" and ".join(PackedStringArray((p.get("zones", []) as Array).map(func(z: Variant) -> String: return str(z).to_lower()))),
		goes, ", %d chosen" % so_far if so_far > 0 else "", " (or skip)" if may_stop else ""]


static func _fitting(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, pick: Dictionary, filt: Dictionary,
		ref: GameObject, picked: Array, seen: Dictionary) -> Array:
	var out: Array = []
	var names := {}
	for z in p.get("zones", ["LIBRARY"]):
		var zone: Zone = engine.state.zones.get_zone(int(SearchEffects.ZONES[str(z)]), entry.controller_id)
		for oid in (SearchEffects.open(engine, entry.controller_id, entry.controller_id) if str(z) == "LIBRARY" else zone.object_ids):
			var c: GameObject = engine.state.objects.get(oid)
			if c == null or picked.has(int(oid)) or not (c.definition is CardDefinition) or not Query._matches(c, ref, filt):
				continue
			var def := c.definition as CardDefinition
			if names.has(def.name + str(z)) or (p.has("different") and seen.has(_mark(def, str(p["different"])))):
				continue
			if not (pick.get("like", []) as Array).all(func(l: Dictionary) -> bool: return _like(ex, engine, entry, source, c, l) != bool(l.get("not", false))):
				continue
			names[def.name + str(z)] = true
			out.append(int(oid))
	return out


static func _mark(def: CardDefinition, what: String) -> String:
	return def.name if what == "name" else str(def.power)


## Is `card` like one of the things it's compared with? "with the same name as that creature", "that shares a color with ~", "that could enchant it"
static func _like(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, card: GameObject, l: Dictionary) -> bool:
	var what := str(l["what"])
	var others := _others(ex, engine, entry, source, l.get("of", {}))
	if what == "enchants":
		return others.any(func(o: GameObject) -> bool: return AttachEffects.may_be_on(engine, card, o.object_id, entry.controller_id))
	var def := card.definition as CardDefinition
	for raw in others:
		var o: GameObject = raw
		if not (o.definition is CardDefinition) or (o.face_down and what == "name"):
			continue
		var od := o.definition as CardDefinition
		match what:
			"name":
				if od.name == def.name or Query.also_named(o, def.name):
					return true
			"mana value":
				if od.cmc == def.cmc:
					return true
			"total":
				if engine.power_of(o) + engine.toughness_of(o) == int(def.power) + int(def.toughness) if o.zone == EngineEnums.ZoneId.BATTLEFIELD \
						else int(od.power) + int(od.toughness) == int(def.power) + int(def.toughness):
					return true
			"color":
				if Array(o.colors_now()).any(func(col: Variant) -> bool: return card.colors_now().has(col)):
					return true
			"creature type":
				if o.zone == EngineEnums.ZoneId.BATTLEFIELD and ex._shares_creature_type(engine, card, o):
					return true
			"land type":
				if LAND_TYPES.any(func(t: String) -> bool: return Query._matches(o, o, {"subtype": t}) and def.type_line.contains(t)):
					return true
	return false


static func _others(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, of: Dictionary) -> Array:
	var out: Array = []
	if of.has("target"):
		var o: GameObject = engine.state.objects.get(int(entry.targets[int(of["target"])])) if int(of["target"]) < entry.targets.size() else null
		out = [o]
	elif bool(of.get("trigger", false)):
		var was: Variant = entry.ctx.get("was")
		out = [was if was is GameObject else engine.state.objects.get(int(entry.ctx.get("object_id", 0)))]
	elif bool(of.get("self", false)):
		out = [source]
	elif bool(of.get("attached", false)):
		out = [engine.state.objects.get(AttachEffects.host_of(entry, source))]
	elif of.has("tally"):
		out = (entry.ctx.get("tally_" + str(of["tally"]), []) as Array).duplicate()
	elif of.has("each"):
		var q := PlayEffects._settled(ex, engine, entry, source, of["each"])
		var where: int = EngineEnums.ZoneId.GRAVEYARD if str(q.get("zone", "")) == "GRAVEYARD" else EngineEnums.ZoneId.BATTLEFIELD
		for oid in engine.state.zones.get_zone(where, entry.controller_id).object_ids:
			var c: GameObject = engine.state.objects.get(oid)
			if c != null and Query._matches(c, ex._ref(entry, source), q):
				out.append(c)
	return out.filter(func(o2: Variant) -> bool: return o2 is GameObject)


# --- Choosing among them -----------------------------------------------------------------------------------------------------------------------

## "An opponent chooses two of those cards.", "choose one of them at random": the ids, or null while someone is choosing.
static func _others_pick(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, found: Array, key: String) -> Variant:
	var opp: Dictionary = p["opp"]
	var n := mini(ex._value(engine, entry, source, opp.get("n", 1)), found.size())
	var out: Array = []
	var pool := found.duplicate()
	if bool(opp.get("random", false)):
		for i in n:
			var got := SearchEffects._at_random(engine, entry, pool.map(func(id: Variant) -> Dictionary: return {"value": int(id)}), "%s_r%d" % [key, i])
			out.append(got)
			pool.erase(got)
		return out
	var who: Array = ex._players_for(engine, entry, str(opp.get("who", "EACH_OPPONENT")))
	if who.is_empty():
		return []
	var place := ""
	for part in p.get("parts", []):
		if str((part as Dictionary).get("n", "")) == "CHOSEN":
			place = str((part as Dictionary)["to"])
	for i in n:
		if pool.size() == n - i:
			out.append_array(pool)
			break
		var options: Array = pool.map(func(id: Variant) -> Dictionary: return ex._card_option(engine, int(id)))
		var ans := ex._ask(engine, entry, int(who[0]), "%s_o%d" % [key, i], "%s found these cards. Choose one: it goes to %s." % [engine.state.players[entry.controller_id].name,
			str(NAMES.get(place, "")).replace("your", "their")], options)
		if ans.s == "paused":
			return null
		var pick: int = int(ans.value) if ans.s == "picked" else _denied(ex, engine, entry.controller_id, options, place in ["GRAVEYARD", "SHUFFLE", "EXILE"])
		out.append(pick)
		pool.erase(pick)
	return out


## (the bot keeps the best card from its rival)
static func _denied(ex: AbilityExecutor, engine: RulesEngine, me: int, options: Array, best: bool) -> int:
	var sorted := options.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return ex._search_score(engine, me, engine.state.objects[int(a.value)]) > ex._search_score(engine, me, engine.state.objects[int(b.value)]))
	return int((sorted[0] if best else sorted[-1])["value"])


## "Put one onto the battlefield tapped and the other into your hand": which, or null while a person is choosing.
static func _which(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, left: Array, part: Dictionary, key: String) -> Variant:
	var options: Array = left.map(func(id: Variant) -> Dictionary: return ex._card_option(engine, int(id)))
	var ans := ex._ask(engine, entry, entry.controller_id, key, "Which one goes to %s%s?" % [NAMES[str(part["to"])], " tapped" if bool(part.get("tapped", false)) else ""], options)
	if ans.s == "paused":
		return null
	if ans.s == "picked":
		return int(ans.value)
	return _denied(ex, engine, entry.controller_id, options, str(part["to"]) in ["BATTLEFIELD", "HAND"])
