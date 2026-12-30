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


## "If all cards exiled with ~ share a card type" (All Good Things...; none at all share nothing)
static func _exiled_alike(state: GameState, src: GameObject) -> bool:
	var shared: Array = []
	var any := false
	for o in state.objects.values():
		var card := o as GameObject
		if card == null or card.zone != EngineEnums.ZoneId.EXILE or not (card.definition is CardDefinition) \
				or not int(card.marks.get("exiled_with", 0)) in [src.object_id, src.linked_from if src.zone != EngineEnums.ZoneId.BATTLEFIELD else src.object_id]:
			continue
		var own := Array((card.definition as CardDefinition).type_line.split("—")[0].to_lower().split(" ", false)).filter(func(t: Variant) -> bool:
			return str(t) in ["artifact", "battle", "creature", "enchantment", "instant", "kindred", "land", "planeswalker", "sorcery"])
		shared = own if not any else shared.filter(func(t: Variant) -> bool: return own.has(t))
		any = true
	return any and not shared.is_empty()


## MOST_LIFE, LEAST_HAND, MOST_Wizard, MOST_creature: the one player with the most (least) of it, [] when nobody is alone at the top.
static func leader_of(state: GameState, who: String) -> Array:
	var most := who.begins_with("MOST_")
	var what := who.substr(5 if most else 6)
	var best: Array = []
	var top := 0
	for p in state.players:
		if p.lost:
			continue
		var n := 0
		match what:
			"LIFE":
				n = p.life
			"HAND":
				n = state.zones.get_zone(EngineEnums.ZoneId.HAND, p.player_id).object_ids.size()
			_:
				var q := {"type": what} if what == what.to_lower() else {"subtype": what}
				for oid in state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
					var o: GameObject = state.objects.get(oid)
					if o != null and o.controller_id == p.player_id and Query._matches(o, null, q):
						n += 1
		if best.is_empty() or (n > top if most else n < top):
			best = [p.player_id]
			top = n
		elif n == top:
			best.append(p.player_id)
	return best if best.size() == 1 else []


static func holds(layers: LayerManager, state: GameState, src: GameObject, pid: int, cond: Dictionary) -> bool:
	var me: PlayerState = state.players[pid] if pid >= 0 and pid < state.players.size() else null
	var ctx := layers.event_ctx
	for key in cond:
		var v: Variant = cond[key]
		var ok := true
		match str(key):
			## (Eminence, "if ~ is in the command zone", "if ~ is suspended")
			"self_zone":
				ok = src != null and (v as Array).any(func(z: Variant) -> bool: return Query._zone_id(str(z)) == src.zone)
			"paired_with":
				var mate: GameObject = state.objects.get(src.paired_with) if src != null and src.paired_with != 0 else null
				ok = mate != null and mate.zone == EngineEnums.ZoneId.BATTLEFIELD and Query._matches(mate, src, v)
			"fewest":
				var least := 1 << 30
				var mine := 1 << 30
				for each in state.players:
					if each.lost:
						continue
					var has_now := _count(state, src, each.player_id, v["query"])
					least = mini(least, has_now)
					if (str(v["who"]) == "YOU") == (each.player_id == pid):
						mine = mini(mine, has_now)
				ok = mine <= least
			"solved":
				ok = src != null and src.marks.has("solved") == bool(v)
			## "if ~ and at least two other creatures attacked this combat" (also as the combat ends, and those that are gone since)
			## "if two or more players have lost the game"
			"players_out":
				ok = state.players.filter(func(p: PlayerState) -> bool: return p.lost).size() >= int(v)
			## "~ has another activated ability" (besides the one that asks)
			"other_act":
				ok = src != null and state.layers != null and Query.acts_on(src, state.layers.abilities_for(state, src)) >= 2
			## "if a player controls no creatures"
			"someone_without":
				var with := {}
				for oid in state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
					var held: GameObject = state.objects.get(oid)
					if held != null and not held.phased_out and Query._matches(held, src, v):
						with[held.controller_id] = true
				ok = state.players.any(func(p: PlayerState) -> bool: return not p.lost and not with.has(p.player_id))
			## "the chosen color is the most common color among nontoken permanents the chosen player controls but isn't tied for most common"
			"top_hue":
				var hues := {}
				for oid2 in state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
					var of_them: GameObject = state.objects.get(oid2)
					if src != null and of_them != null and not of_them.phased_out and not of_them.is_token and of_them.controller_id == src.chosen_player:
						for hue in "WUBRG":
							if Query._matches(of_them, src, {"color": hue}):
								hues[hue] = int(hues.get(hue, 0)) + 1
				ok = src != null and int(hues.get(src.chosen_color, 0)) > 0 and hues.keys().all(func(h: String) -> bool:
					return h == src.chosen_color or int(hues[h]) < int(hues[src.chosen_color]))
			"fought_beside":
				var fray := (state.combat as CombatState).get_instance_id() if state.combat is CombatState else 0
				var there := {}
				for row in state.attacks_this_turn:
					if row.obj is GameObject and int((row.obj as GameObject).marks.get("fought_in", -1)) == fray:
						there[int(row.id)] = true
				ok = src != null and there.has(src.object_id) and there.size() - 1 >= int(v)
			## "only if red sources you controlled dealt 4 or more noncombat damage this turn"
			"seared":
				var burn := 0
				for e in state.log.since(state.turn_seq):
					var hit: Dictionary = (e as GameEvent).payload
					if (e as GameEvent).type != EngineEnums.EventType.DAMAGE or bool(hit.get("combat", false)) or not hit.get("by") is GameObject:
						continue
					if int(hit.get("seat", (hit["by"] as GameObject).controller_id)) == pid and Query._matches(hit["by"], hit["by"], v["query"]):
						burn += int(hit.get("amount", 0))
				ok = burn >= int(v["min"])
			## "only if you were dealt damage this turn by a red instant or sorcery spell"
			"burnt_by":
				ok = OracleIr.RuleWords.burner(state, pid, v) >= 0
			## "Whenever a player casts a spell, if it's not their turn, ...": the player the trigger is about
			"as_player":
				var seat := int(v["seat"]) if (v as Dictionary).has("seat") else _seat(state, ctx, str(v["who"]))
				ok = seat >= 0 and seat < state.players.size()
				if ok and bool(v.get("is_you", false)):
					ok = seat == pid
				elif ok:
					ok = not (bool(v.get("not_you", false)) and seat == pid) and layers.condition_met(state, _standing_in(src, seat), v["cond"] as Dictionary)
			"extra_turn":
				ok = state.extra_turn_now == bool(v)
			"played_land":
				ok = pid >= 0 and state.engine != null and (state.engine.get_ref() as RulesEngine).land_drops_used(pid) > 0 == bool(v)
			"devoured":
				ok = src != null and (src.marks.get("devoured", []) as Array).is_empty() != bool(v)
			"their_turn":
				ok = ctx.has("player_id") and (int(ctx["player_id"]) == state.active_player_id) == bool(v)
			## "Whenever ~ deals damage to a creature, if that creature was dealt excess damage this turn"
			"it_excess":
				var it: Variant = ctx.get("was", state.objects.get(int(ctx.get("object_id", 0))))
				ok = it is GameObject and int((it as GameObject).marks.get("excess_turn", -1)) == state.turn_number
			"exiled_with":
				ok = src != null and _exiled_enough(state, src, v as Dictionary)
			## "If ~ is the first spell you've cast this game" (asked before it's cast)
			"first_this_game":
				ok = me != null and me.spells_cast.is_empty() == bool(v)
			"exiled_share_type":
				ok = src != null and _exiled_alike(state, src)
			"blessing":
				ok = pid >= 0 and LayerManager.citys_blessing(state, pid)
			"dungeon_done":
				ok = me != null and me.dungeons_completed.any(func(n: Variant) -> bool: return str(n).to_lower() == str(v))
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
			## "as long as they all share a color"
			"share_color":
				var hues: Variant = null
				for sid in state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
					var one: GameObject = state.objects.get(sid)
					if one != null and not one.phased_out and Query._matches(one, src if src != null else one, v):
						var its := Array(one.colors_now())
						hues = its if hues == null else (hues as Array).filter(func(h: Variant) -> bool: return its.has(h))
				ok = hues == null or not (hues as Array).is_empty()
			"paid_mode":
				ok = src != null and (src.cast_mode == str(v) or str(src.marks.get("paid_mode", "")) == str(v))
			"fact":
				ok = _players(state, pid, str(v["who"])).any(func(p: PlayerState) -> bool: return int(p.turn_facts.get(str(v["what"]), 0)) >= int(v["min"]))
			"damage_taken":
				ok = _players(state, pid, str(v["who"])).any(func(p: PlayerState) -> bool: return p.damage_this_turn >= int(v["min"]))
			"was_monarch":
				ok = state.monarch_was == pid
			## "if ~'s additional cost was paid" (one that may be declined)
			## "... to a player who doesn't have a contract counter" / "if another player spent mana to cast it"
			"no_contract":
				var hit := int(ctx.get("player_id", -1))
				ok = hit >= 0 and hit < state.players.size() and (state.players[hit].contract_by < 0) == bool(v)
			"one_aim":
				ok = AbilityExecutor.DipperEffects.MerlinEffects.OspreyEffects.AvocetEffects.GannetEffects.one_aim(state, int(ctx.get("spell_stack_id", 0))) == bool(v)
			"helped":
				ok = state.helpers.has(int(ctx.get("object_id", 0))) == bool(v)
			"extra_paid":
				ok = src != null and src.marks.has("extra_paid") == bool(v)
			"none_attack_you":
				var fight := state.combat as CombatState
				ok = fight == null or not fight.attacker_ids.any(func(aid: int) -> bool: return int(fight.defenders.get(aid, -1)) == pid and not fight.attacked.has(aid))
			## "you've done all four this turn": waterbend, earthbend, firebend and airbend
			"bent_all":
				ok = me != null and ["WATERBENDS", "EARTHBENDS", "FIREBENDS", "AIRBENDS"].all(func(way: String) -> bool: return me.turn_facts.has("did " + way))
			## "if that spell targets a permanent you control": what the spell in that slot is aimed at
			"spell_aims":
				var amount_by: Variant = (state.engine.get_ref() as RulesEngine).amount_entry if state.engine != null else null
				ok = false
				if amount_by is StackEntry and int(v["slot"]) < (amount_by as StackEntry).targets.size() and state.stack is MagicStack:
					var aimed_at := int((amount_by as StackEntry).targets[int(v["slot"])])
					for on_it in (state.stack as MagicStack).entries:
						if (on_it as StackEntry).stack_id in [aimed_at, aimed_at - TargetingManager.STACK_ID_BASE]:
							ok = (on_it as StackEntry).targets.any(func(tid: Variant) -> bool:
								var hit: GameObject = state.objects.get(int(tid))
								return hit != null and Query._matches(hit, src if src != null else hit, v["query"]))
			"self_left":
				ok = src == null or state.objects.get(src.object_id) == null or src.zone != EngineEnums.ZoneId.BATTLEFIELD
			"turn_fact":
				ok = me != null and int(me.turn_facts.get(str(v), 0)) > 0
			"regenerated":
				ok = src != null and int((src.marks.get("regenerated", [-1, 0]) as Array)[0]) == state.turn_number
			## (a clash, a vote ...: "if you won")
			"event_is":
				ok = (v as Dictionary).keys().all(func(k: Variant) -> bool: return bool((ctx.get("is", {}) as Dictionary).get(k, ctx.get(k, false))) == bool(v[k]))
			## "if it's the first time that creature has become tapped this turn"
			"first_tap":
				var tapped_one: Variant = ctx.get("was", state.objects.get(int(ctx.get("object_id", 0))))
				ok = tapped_one is GameObject and int(((tapped_one as GameObject).marks.get("taps", [-1, 0]) as Array)[1]) == 1
			## "if no opponent has more life than that player" (the one attacked)
			"no_foe_richer":
				var hit := int(ctx.get("defender", ctx.get("player_id", -1)))
				ok = hit >= 0 and state.players.all(func(p: PlayerState) -> bool: return p.player_id == pid or p.lost or p.life <= state.players[hit].life)
			"cast_cond":
				ok = bool((ctx.get("cast_conds", {}) as Dictionary).get(str(v), false))
			## "if ~ attacked this combat": whatever became of it since
			"attacked_combat":
				ok = src != null and state.combat is CombatState and int(src.marks.get("attacked_combat", 0)) == state.combat.get_instance_id()
			"deck_began":
				ok = me != null and me.deck_began >= int(v)
			## "unless it shares a color with the most common color among all permanents": what ~ is attached to
			"host_common":
				var worn_by: GameObject = state.objects.get(src.attached_to) if src != null else null
				ok = worn_by != null and _common_colors(state).any(func(c: String) -> bool: return Query._matches(worn_by, worn_by, {"color": c}))
			"yard_above":
				ok = false
				var yard: Zone = state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, src.owner_id) if src != null else null
				var at: int = yard.object_ids.find(src.object_id) if yard != null else -1
				## ("with three or more creature cards above it")
				if v.has("min"):
					ok = at >= 0 and yard.object_ids.slice(0, at).filter(func(i: int) -> bool:
						return state.objects.has(i) and Query._matches(state.objects[i], src, v["query"])).size() >= int(v["min"])
				elif at > 0:
					var over: GameObject = state.objects.get(int(yard.object_ids[at - 1]))
					ok = over != null and Query._matches(over, src, v)
			"opp_last_turn":
				ok = state.players.any(func(p: PlayerState) -> bool:
					return p.player_id != pid and (p.life_lost_last_turn > 0 if str(v) == "LOST_LIFE" else p.noncombat_damaged_turn == state.turn_number - 1))
			"unhurt_since":
				ok = me != null and me.combat_damaged_turn <= me.last_turn_ended
			## "a player controls more Wizards than each other player" (whoever it is: AbilityExecutor._leader)
			"leader":
				ok = not leader_of(state, str(v)).is_empty()
			"life_leader":
				var lives: Array = state.players.filter(func(p: PlayerState) -> bool: return not p.lost).map(func(p: PlayerState) -> int: return p.life)
				ok = lives.size() < 2 or lives.count(lives.max()) == 1
			"entered_last":
				ok = state.entered_last_turn.any(func(e: Dictionary) -> bool:
					return int(e["controller"]) == pid and e["obj"] != src and Query._matches(e["obj"], src if src != null else e["obj"], (v as Dictionary).merged({"controller": "ANY"}, true)))
			"life_lost_last":
				ok = me != null and (me.life_lost_last_turn > 0) == bool(v)
			"turns_max":
				ok = me != null and state.active_player_id == pid and me.turns_taken <= int(v)
			"has_bearer":
				var worn_by: GameObject = state.objects.get(me.ring_bearer) if me != null and me.ring_bearer != 0 else null
				ok = (worn_by != null and worn_by.zone == EngineEnums.ZoneId.BATTLEFIELD and worn_by.controller_id == pid) == bool(v)
			## "Whenever the Ring tempts you, if you chose a creature other than ~ as your Ring-bearer, ..."
			"ring_other":
				ok = src != null and int(ctx.get("ring_chosen", 0)) != 0 and (int(ctx.get("ring_chosen", 0)) != src.object_id) == bool(v)
			## "If ~ is the first spell you've cast this game, ..."
			"first_spell":
				ok = (state.players[pid].cast_this_game == 0) == bool(v)
			## "Whenever a creature an opponent controls dies, if ~ dealt damage to it this turn, ..."
			"hurt_the_dead":
				ok = src != null and (ctx.get("damaged_by", []) as Array).has(src.object_id) == bool(v)
			## "if mana from a Treasure was spent to cast it": {kinds | mine, min, of SELF | EVENT}
			"spent_from":
				var used: Variant = src.marks.get("spent_from") if src != null else null
				if str((v as Dictionary).get("of", "SELF")) == "EVENT":
					var put_there := state.cast_entries.get(int(ctx.get("spell_stack_id", 0))) as StackEntry
					used = put_there.ctx.get("spent_from") if put_there != null else (layers.event_object.marks.get("spent_from") if layers.event_object != null else null)
				ok = ManaPool.came_from(used, v, src.object_id if src != null else 0) >= int(v.get("min", 1))
			"nothing_spent":
				ok = src != null and (src.mana_spent == 0) == bool(v)
			"lives_max":
				ok = state.players.all(func(p: PlayerState) -> bool: return p.lost or p.life <= int(v))
			"same_named":
				var named := {}
				## (a creature with every name has the same name as each of them)
				var every := 0
				for nid in state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
					var no: GameObject = state.objects.get(nid)
					if no != null and src != null and not no.face_down and no.definition is CardDefinition and Query._matches(no, src, v["query"]):
						if state.all_names.has(nid):
							every += 1
							continue
						var called := (no.definition as CardDefinition).name
						named[called] = int(named.get(called, 0)) + 1
				for called in named:
					named[called] += every if every > 0 and Query.is_common_name(state, called) else 0
				ok = maxi(every, 0 if named.is_empty() else int(named.values().max())) >= int(v["min"])
			"life_lost":
				ok = _players(state, pid, str(v["who"])).any(func(p: PlayerState) -> bool: return p.life_lost_this_turn >= int(v["min"]))
			"deaths":
				var n := 0
				for d in state.deaths_this_turn:
					var gone: GameObject = d["obj"]
					if (str(v["who"]) == "ANY" or (str(v["who"]) == "YOU") == (int(d["controller"]) == pid)) and Query._matches(gone, src if src != null else gone, v["query"]) \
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
			"foe_attacked_last_turn":
				ok = me != null and state.players.any(func(p: PlayerState) -> bool:
					return p.player_id != pid and p.last_turn_ended >= 0 and int(me.attacked_by.get(p.player_id, -1)) == p.last_turn_ended)
			"you_defend":
				ok = int(ctx.get("defender", -1)) == pid
			"attacked_a":
				ok = src != null and state.attacks_this_turn.any(func(a: Dictionary) -> bool: return int(a["id"]) == src.object_id and str(a.get("kind", "PLAYER")) == str(v))
			"x_max":
				ok = src != null and src.x_paid <= int(v)
			"nth_resolve":
				ok = int(ctx.get("nth_resolve", 0)) == int(v)
			## "if this ability has been activated four or more times this turn"
			"acts_min":
				ok = src != null and state.engine != null and (state.engine.get_ref() as RulesEngine).acts_this_turn(src, str(ctx.get("act_key", ""))) >= int(v)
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
					top = state.objects.get(pile.object_ids[0])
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
