extends RefCounted
## Whether the conditions IfWords (engine/cards/if_words.gd) reads hold. LayerManager.condition_met asks after its own keys.
## No class_name: preload it (IfRules).


## The cards exiled with it: how many, how many card types or different mana values among them.
static func _exiled_enough(state: GameState, src: GameObject, want: Dictionary) -> bool:
	var n := 0
	var types := {}
	var values := {}
	for p in state.players:
		var z: Zone = state.zones.get_zone(EngineEnums.ZoneId.EXILE, p.player_id)
		for id in (z.object_ids if z != null else []):
			var o: GameObject = state.objects.get(id)
			if o == null or int(o.marks.get("exiled_with", 0)) != src.object_id or not (o.definition is CardDefinition):
				continue
			if want.has("query") and not Query._matches(o, src, want["query"] as Dictionary):
				continue
			n += 1
			values[int((o.definition as CardDefinition).cmc)] = true
			for t in (o.definition as CardDefinition).type_line.split("—")[0].to_lower().split(" ", false):
				if str(t) in ["artifact", "battle", "creature", "enchantment", "instant", "kindred", "land", "planeswalker", "sorcery"]:
					types[str(t)] = true
	return n >= int(want.get("min", 0)) and types.size() >= int(want.get("types", 0)) and values.size() >= int(want.get("values", 0))


static func holds(layers: LayerManager, state: GameState, src: GameObject, pid: int, cond: Dictionary) -> bool:
	var me: PlayerState = state.players[pid] if pid >= 0 and pid < state.players.size() else null
	var ctx := layers.event_ctx
	for key in cond:
		var v: Variant = cond[key]
		var ok := true
		match str(key):
			"solved":
				ok = src != null and src.marks.has("solved") == bool(v)
			## "Whenever a player casts a spell, if it's not their turn, ...": the player the trigger is about
			"as_player":
				var seat := int(v["seat"]) if (v as Dictionary).has("seat") else _seat(state, ctx, str(v["who"]))
				ok = seat >= 0 and seat < state.players.size()
				if ok and bool(v.get("is_you", false)):
					ok = seat == pid
				elif ok:
					ok = not (bool(v.get("not_you", false)) and seat == pid) and layers.condition_met(state, _standing_in(src, seat), v["cond"] as Dictionary)
			"their_turn":
				ok = ctx.has("player_id") and (int(ctx["player_id"]) == state.active_player_id) == bool(v)
			## "Whenever ~ deals damage to a creature, if that creature was dealt excess damage this turn"
			"it_excess":
				var it: Variant = ctx.get("was", state.objects.get(int(ctx.get("object_id", 0))))
				ok = it is GameObject and int((it as GameObject).marks.get("excess_turn", -1)) == state.turn_number
			"exiled_with":
				ok = src != null and _exiled_enough(state, src, v as Dictionary)
			"blessing":
				ok = pid >= 0 and LayerManager.citys_blessing(state, pid)
			"dungeons_min":
				ok = me != null and me.dungeons_completed.size() >= int(v)
			"speed_min":
				ok = me != null and me.speed >= int(v)
			"story":
				ok = me != null and me.enduring_story
			"initiative":
				ok = pid >= 0 and state.initiative_id == pid
			"no_monarch":
				ok = state.monarch_id < 0
			"opp_monarch":
				ok = state.monarch_id >= 0 and state.monarch_id != pid
			"main_phase":
				ok = state.phase in [EngineEnums.Phase.MAIN_1, EngineEnums.Phase.MAIN_2]
			## ("during combat", "during the declare attackers step")
			"step":
				ok = state.step >= EngineEnums.Step.BEGIN_COMBAT and state.step <= EngineEnums.Step.END_COMBAT if str(v) == "COMBAT" else state.step == EngineEnums.Step[str(v)]
			"gift":
				ok = (bool(ctx.get("gift", false)) or (src != null and src.gift_promised)) == bool(v)
			"paid_mode":
				ok = src != null and (src.cast_mode == str(v) or str(src.marks.get("paid_mode", "")) == str(v))
			"fact":
				ok = _players(state, pid, str(v["who"])).any(func(p: PlayerState) -> bool: return int(p.turn_facts.get(str(v["what"]), 0)) >= int(v["min"]))
			"damage_taken":
				ok = _players(state, pid, str(v["who"])).any(func(p: PlayerState) -> bool: return p.damage_this_turn >= int(v["min"]))
			"life_lost":
				ok = _players(state, pid, str(v["who"])).any(func(p: PlayerState) -> bool: return p.life_lost_this_turn >= int(v["min"]))
			"deaths":
				var n := 0
				for d in state.deaths_this_turn:
					var gone: GameObject = d["obj"]
					if (str(v["who"]) == "YOU") == (int(d["controller"]) == pid) and Query._matches(gone, src if src != null else gone, v["query"]) \
							and not (bool(v.get("other", false)) and src != null and gone.object_id == src.object_id):
						n += 1
				ok = n >= int(v["min"])
			"zone_size":
				ok = _zone_size(state, pid, v)
			"versus":
				ok = _versus(state, src, pid, v)
			"most":
				var best := -1
				var held := -1
				for p in state.players:
					if p.lost:
						continue
					var c := _count(state, src, p.player_id, v["query"])
					best = maxi(best, c)
					if (str(v["who"]) == "YOU") == (p.player_id == pid):
						held = maxi(held, c)
				ok = held >= best and best >= 0
			"opp_rad_min":
				ok = _players(state, pid, "OPPONENT").any(func(p: PlayerState) -> bool: return p.rad >= int(v))
			"life_vs_start":
				var start := int(state.rules.starting_life) if state.rules != null else 40
				ok = me != null and ((me.life > start) if str(v["cmp"]) == "more" else (me.life < start)) or (me != null and bool(v.get("or_equal", false)) and me.life == start)
			"x_max":
				ok = src != null and src.x_paid <= int(v)
			"nth_resolve":
				ok = int(ctx.get("nth_resolve", 0)) == int(v)
			"ring_bearer":
				ok = src != null and state.players.any(func(p: PlayerState) -> bool: return p.ring_bearer != 0 and p.ring_bearer == src.object_id and p.player_id == src.controller_id)
			"counter_parity":
				var total := 0
				for k in (src.counters if src != null else {}):
					if str(v.get("name", "")) in ["", str(k)]:
						total += int(src.counters[k])
				ok = src != null and (total % 2 == 1) == bool(v["odd"])
			"zone_now":
				ok = src != null and src.zone == int(EngineEnums.ZoneId.get(str(v), -1))
			"opp_below_half":
				var full := int(state.rules.starting_life) if state.rules != null else 40
				ok = _players(state, pid, "OPPONENT").any(func(p: PlayerState) -> bool: return not p.lost and p.life * 2 < full)
			"top_is":
				var pile: Zone = state.zones.get_zone(int(EngineEnums.ZoneId[str(v["zone"])]), pid) if pid >= 0 else null
				var top: GameObject = null
				if pile != null and not pile.object_ids.is_empty():
					top = state.objects.get(pile.object_ids[0] if str(v["zone"]) == "LIBRARY" else pile.object_ids[-1])
				ok = top != null and Query._matches(top, src if src != null else top, v["query"])
			"common_color":
				ok = _common_colors(state).has(str(v))
			"worn":
				var on_it := 0
				for aid in state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
					var att: GameObject = state.objects.get(aid)
					if att != null and src != null and att.attached_to == src.object_id and att.definition is CardDefinition \
							and (att.bestowed or (att.definition as CardDefinition).type_line.contains(str(v["kind"]))):
						on_it += 1
				ok = on_it >= int(v["min"]) and on_it <= int(v["max"])
			"fighting":
				ok = src != null and _foes(state, src).any(func(o: GameObject) -> bool: return Query._matches(o, src, v))
			"blockers_min":
				ok = src != null and state.combat is CombatState and ((state.combat as CombatState).blockers.get(src.object_id, []) as Array).size() >= int(v)
			"stat_parity":
				var stat := 0
				if src != null and str(v["stat"]) == "mana value":
					stat = (src.definition as CardDefinition).cmc if src.definition is CardDefinition else 0
				elif src != null:
					var pt: Dictionary = layers.snapshot(state, src)
					stat = int(pt.get(str(v["stat"]), 0))
				ok = src != null and (absi(stat) % 2 == 1) == bool(v["odd"])
			"host":
				var host: GameObject = state.objects.get(src.attached_to) if src != null and src.attached_to != 0 else null
				ok = host != null and layers.condition_met(state, host, v)
			"host_yours":
				var worn: GameObject = state.objects.get(src.attached_to) if src != null and src.attached_to != 0 else null
				ok = worn != null and (worn.controller_id == pid) == bool(v)
			## "Whenever a creature an opponent controls becomes tapped, if it isn't being declared as an attacker"
			"attack_tap":
				ok = bool(ctx.get("attack_tap", false)) == bool(v)
			"was_sacrificed":
				ok = ctx.get("was") is GameObject and (ctx["was"] as GameObject).marks.has("sacrificed") == bool(v)
			## "Whenever another creature you control leaves the battlefield, if it didn't die"
			"left_to":
				ok = ctx.has("to_zone") and int(ctx["to_zone"]) == int(EngineEnums.ZoneId.get(str(v), -2))
			## "Whenever another creature you control enters, if it has greater power or toughness than ~"
			"it_beats":
				var it2: Variant = ctx.get("was", state.objects.get(int(ctx.get("object_id", 0))))
				var eng: RulesEngine = state.engine.get_ref() if state.engine != null else null
				ok = false
				if it2 is GameObject and src != null and eng != null:
					## (one that died: as it last was, CR 603.10a)
					var gone: Dictionary = (it2 as GameObject).marks if ctx.get("was") is GameObject else {}
					for stat in v:
						var its := int(gone["lki_" + str(stat)]) if gone.has("lki_" + str(stat)) else (eng.power_of(it2) if str(stat) == "power" else eng.toughness_of(it2))
						ok = ok or its > (eng.power_of(src) if str(stat) == "power" else eng.toughness_of(src))
			"was":
				var was: GameObject = ctx.get("was")
				var wants: Dictionary = v
				ok = was != null and not (str(wants.get("type", "")) == "creature" and not bool(ctx.get("was_creature", false)))
				if ok:
					## (a creature that was only one for a while: what it was then decides, not its card)
					var rest := wants.duplicate()
					if str(rest.get("type", "")) == "creature":
						rest.erase("type")
					ok = rest.is_empty() or Query._matches(was, src if src != null else was, rest)
		if not ok:
			return false
	return true


## The player a trigger is about: DEFENDER (dealt the damage), TRIGGER_PLAYER, or EVENT_CONTROLLER (who controls the permanent it's about).
static func _seat(state: GameState, ctx: Dictionary, who: String) -> int:
	if who == "DEFENDER":
		return int(ctx.get("defender", ctx.get("player_id", -1)))
	if who == "EVENT_CONTROLLER":
		var it: Variant = ctx.get("was", state.objects.get(int(ctx.get("object_id", 0))))
		return (it as GameObject).controller_id if it is GameObject else int(ctx.get("player_id", -1))
	return int(ctx.get("player_id", -1))


## The source as if that player controlled it: "you" in the condition is that player.
static func _standing_in(src: GameObject, seat: int) -> GameObject:
	var o := GameObject.new()
	o.controller_id = seat
	o.owner_id = seat
	o.zone = EngineEnums.ZoneId.BATTLEFIELD
	if src != null:
		o.definition = src.definition
	return o


static func _players(state: GameState, pid: int, who: String) -> Array:
	return state.players.filter(func(p: PlayerState) -> bool: return who == "ANY" or (p.player_id == pid) == (who == "YOU"))


static func _count(state: GameState, src: GameObject, pid: int, query: Dictionary) -> int:
	var q := query.duplicate()
	q["controller_id"] = pid
	return Query.count_objects(state, src, q)


static func _zone_size(state: GameState, pid: int, v: Dictionary) -> bool:
	var zone_id: int = EngineEnums.ZoneId[str(v["zone"])]
	var sizes: Array = []
	if ZoneManager.is_shared(zone_id):
		var z: Zone = state.zones.get_zone(zone_id)
		var ids: Array = z.object_ids if z != null else []
		sizes = [ids.size() if str(v["who"]) == "ANY" else ids.filter(func(i: int) -> bool: return state.objects.has(i) and (state.objects[i].owner_id == pid) == (str(v["who"]) == "YOU")).size()]
	else:
		for p in _players(state, pid, str(v["who"])):
			var pz: Zone = state.zones.get_zone(zone_id, (p as PlayerState).player_id)
			sizes.append(pz.object_ids.size() if pz != null else 0)
	return sizes.any(func(n: int) -> bool: return n >= int(v.get("min", 0)) and n <= int(v.get("max", 1 << 30)))


## The colors that most permanents are (all of them when tied, none when nothing has a color).
static func _common_colors(state: GameState) -> Array:
	var n := {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0}
	for oid in state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = state.objects.get(oid)
		if o == null or o.phased_out:
			continue
		for c in n:
			if Query._matches(o, o, {"color": c}):
				n[c] += 1
	var best: int = n.values().max()
	return n.keys().filter(func(c: String) -> bool: return best > 0 and n[c] == best)


## The creatures blocking it or blocked by it.
static func _foes(state: GameState, src: GameObject) -> Array:
	var out: Array = []
	if state.combat is CombatState:
		var pairs: Dictionary = (state.combat as CombatState).blockers
		for aid in pairs:
			for bid in pairs[aid]:
				if int(aid) == src.object_id and state.objects.has(bid):
					out.append(state.objects[bid])
				elif int(bid) == src.object_id and state.objects.has(int(aid)):
					out.append(state.objects[int(aid)])
	return out


static func _versus(state: GameState, src: GameObject, pid: int, v: Dictionary) -> bool:
	var size_of := func(p: PlayerState) -> int:
		if v["of"] is Dictionary:
			return _count(state, src, p.player_id, v["of"])
		if str(v["of"]) == "LIFE":
			return p.life
		var hz: Zone = state.zones.get_zone(EngineEnums.ZoneId.HAND, p.player_id)
		return hz.object_ids.size() if hz != null else 0
	if pid < 0 or pid >= state.players.size():
		return false
	var mine: int = size_of.call(state.players[pid])
	var others := _players(state, pid, "OPPONENT").filter(func(p: PlayerState) -> bool: return not p.lost)
	var beats := func(p: PlayerState) -> bool: return mine > size_of.call(p) if str(v["cmp"]) == "more" else mine < size_of.call(p)
	return others.all(beats) if bool(v.get("each", false)) else others.any(beats)
