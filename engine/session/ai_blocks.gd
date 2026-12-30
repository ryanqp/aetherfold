extends RefCounted

## Chooses blocks for a bot defender. Reads keywords and power/toughness, never card names.
##
## Order of preference for each attacker (biggest attackers first):
##   1. a block that kills the attacker and survives, or one that simply survives;
##   2. an even-or-better trade (blocker worth no more power than the attacker);
##   3. chump blocks, only while the unblocked damage would be lethal.
## Menace attackers are left alone unless chumping is forced (two blockers are spent); "can't be blocked except by three or more
## creatures" likewise with three. Creatures able to block a Lure-style attacker ("all creatures able to block ~ do so") block it.


## The blocks `seat` declares: its own creatures', or the other player's when a card lets `seat` choose them (RulesEngine.block_boss):
## then only what has to block does, and against the attackers that can take it.
static func plan(engine: RulesEngine, seat: int) -> Dictionary:
	var them := engine.blocks_defender()
	return choose(engine, them, true) if engine.block_boss() == seat and them != seat and them >= 0 else choose(engine, seat)


## Returns {attacker_id: [blocker ids]} ready for a DECLARE_BLOCKERS action.
static func choose(engine: RulesEngine, defender_id: int, unwilling: bool = false) -> Dictionary:
	var out := {}
	if engine == null or not (engine.state.combat is CombatState):
		return out
	var cs := engine.state.combat as CombatState
	var attackers: Array = []
	for aid in cs.attacker_ids:
		var atk: GameObject = engine.state.objects.get(int(aid))
		if atk == null or atk.zone != EngineEnums.ZoneId.BATTLEFIELD:
			continue
		if engine.defender_of(int(aid)) != defender_id:
			continue
		attackers.append(atk)
	if attackers.is_empty():
		return out
	attackers.sort_custom(func(x: GameObject, y: GameObject) -> bool:
		return engine.toughness_of(x) > engine.toughness_of(y) if unwilling else threat(engine, x) > threat(engine, y)
	)
	var used := {}
	var incoming := 0
	for atk in attackers:
		incoming += threat(engine, atk)

	# 0. "All creatures able to block ~ do so." and "Target creature blocks ~ this turn if able." (CR 509.1c): every creature
	# under such a requirement blocks an attacker it names.
	for blk0 in _untapped_creatures(engine, defender_id):
		var forced := engine.forced_block(blk0)
		if engine.blocks_each(blk0):
			for each_atk in attackers:
				if engine.can_block_attacker(blk0.object_id, each_atk.object_id):
					out[each_atk.object_id] = (out.get(each_atk.object_id, []) as Array) + [blk0.object_id]
					used[blk0.object_id] = true
			continue
		for atk0 in attackers:
			var required: bool = engine.lures_blockers(atk0, blk0) or forced == 0 or forced == atk0.object_id
			if required and engine.can_block_attacker(blk0.object_id, atk0.object_id):
				var ids: Array = out.get(atk0.object_id, [])
				ids.append(blk0.object_id)
				out[atk0.object_id] = ids
				used[blk0.object_id] = true
				break
	for atk1 in attackers:
		if out.has(atk1.object_id):
			incoming -= _prevented(engine, atk1, (out[atk1.object_id] as Array).map(func(i: int) -> GameObject: return engine.state.objects.get(i)))

	# 1. Good blocks.
	for atk in ([] if unwilling else attackers):
		if out.has(atk.object_id) or engine.min_blockers(atk) > 1:
			continue
		var best: GameObject = null
		var best_score := 0
		for blk in _untapped_creatures(engine, defender_id):
			if used.has(blk.object_id) or not engine.can_block_attacker(blk.object_id, atk.object_id):
				continue
			var res := outcome(engine, atk, blk)
			var score := 0
			if res.attacker_dies and not res.blocker_dies:
				score = 3
			elif not res.blocker_dies:
				score = 2
			## Prefer the smallest blocker that does the job.
			if score > best_score or (score == best_score and score > 0 and best != null and engine.power_of(blk) < engine.power_of(best)):
				best = blk
				best_score = score
		if best != null:
			_assign(out, used, atk, [best])
			incoming -= _prevented(engine, atk, [best])

	# 1b. Gang blocks: two blockers that together kill a big attacker while it can only kill one of them.
	for atk in ([] if unwilling else attackers):
		if out.has(atk.object_id):
			continue
		var pair := _gang_block(engine, atk, defender_id, used)
		if pair.size() == 2:
			_assign(out, used, atk, pair)
			incoming -= _prevented(engine, atk, pair)

	# 2. Trades.
	for atk in ([] if unwilling else attackers):
		if out.has(atk.object_id) or engine.min_blockers(atk) > 1:
			continue
		for blk in _untapped_creatures(engine, defender_id):
			if used.has(blk.object_id) or not engine.can_block_attacker(blk.object_id, atk.object_id):
				continue
			var res := outcome(engine, atk, blk)
			if res.attacker_dies and engine.power_of(blk) <= engine.power_of(atk):
				_assign(out, used, atk, [blk])
				incoming -= _prevented(engine, atk, [blk])
				break

	# 3. Chump only to survive.
	var life := int(engine.state.players[defender_id].life)
	for atk in ([] if unwilling else attackers):
		if incoming < life:
			break
		if out.has(atk.object_id) or threat(engine, atk) == 0:
			continue
		var need := engine.min_blockers(atk)
		var picks: Array = []
		for blk in _weakest_first(engine, _untapped_creatures(engine, defender_id)):
			if used.has(blk.object_id) or not engine.can_block_attacker(blk.object_id, atk.object_id):
				continue
			picks.append(blk)
			if picks.size() == need:
				break
		if picks.size() == need:
			_assign(out, used, atk, picks)
			incoming -= _prevented(engine, atk, picks)

	# 4. "~ must be blocked if able": a free creature has to block it, or the declaration is rejected.
	for atk in attackers:
		## ("... by two or more creatures": as many as that, when there are enough)
		var crowd: int = engine.CombatRules.crowd_wanted(engine, atk)
		var there: Array = out.get(atk.object_id, [])
		if crowd > there.size():
			var more := _weakest_first(engine, _untapped_creatures(engine, defender_id)).filter(func(b: GameObject) -> bool: return not used.has(b.object_id) and engine.can_block_attacker(b.object_id, atk.object_id))
			if there.size() + more.size() >= crowd:
				for b in more.slice(0, crowd - there.size()):
					used[(b as GameObject).object_id] = true
					there = there + [(b as GameObject).object_id]
				out[atk.object_id] = there
		for who in engine.CombatRules.wanted_blockers(engine, atk):
			var on_it: Array = out.get(atk.object_id, [])
			var fits := func(b: GameObject) -> bool: return b != null and ((who as Dictionary).is_empty() or Query._matches(b, atk, who))
			if on_it.any(func(i: Variant) -> bool: return fits.call(engine.state.objects.get(int(i)))):
				continue
			for blk in _weakest_first(engine, _untapped_creatures(engine, defender_id)):
				if not used.has(blk.object_id) and fits.call(blk) and engine.can_block_attacker(blk.object_id, atk.object_id):
					## (another blocker if it already has one)
					used[blk.object_id] = true
					out[atk.object_id] = on_it + [blk.object_id]
					break
	return _settled(engine, out, defender_id)


## The blocks with the rules about how many creatures may block together heeded: enough of them for menace, one at most for "can't be
## blocked by more than one creature", and never "can't block alone" by itself.
static func _settled(engine: RulesEngine, out: Dictionary, defender_id: int) -> Dictionary:
	var used := {}
	for ids in out.values():
		for i in ids:
			used[int(i)] = true
	for aid in out.keys():
		var atk: GameObject = engine.state.objects.get(int(aid))
		var ids: Array = out[aid]
		if ids.size() > 1 and engine.single_blocker_only(atk):
			ids = ids.slice(0, 1)
		if not ids.is_empty() and ids.size() < engine.min_blockers(atk):
			for blk in _weakest_first(engine, _untapped_creatures(engine, defender_id)):
				if ids.size() < engine.min_blockers(atk) and not used.has(blk.object_id) and engine.can_block_attacker(blk.object_id, atk.object_id):
					used[blk.object_id] = true
					ids = ids + [blk.object_id]
			if ids.size() < engine.min_blockers(atk):
				ids = []
		if ids.is_empty():
			out.erase(aid)
		else:
			out[aid] = ids
	## ("can't block unless at least two other creatures block")
	var all_ids: Array = []
	for b in out.values():
		all_ids.append_array(b)
	## ("no more than one creature can block each combat")
	if engine.CombatRules.over_limit(engine, "block", all_ids, func(_i: int) -> int: return defender_id) > 0:
		out.erase(out.keys().back())
		return _settled(engine, out, defender_id) if not out.is_empty() else {}
	for aid2 in out.keys():
		if (out[aid2] as Array).any(func(i: Variant) -> bool: return engine.CombatRules.lonely(engine, engine.state.objects.get(int(i)), all_ids, "block")):
			out.erase(aid2)
			return _settled(engine, out, defender_id) if not out.is_empty() else {}
	if out.size() == 1 and (out.values()[0] as Array).size() == 1 and engine.CombatRules.has(engine, engine.state.objects.get(int((out.values()[0] as Array)[0])), "not_lone_blocker"):
		return {}
	return out


## Damage this attacker deals to the player if unblocked: none when it goes for a planeswalker or a battle.
static func threat(engine: RulesEngine, atk: GameObject) -> int:
	if engine.AttackTargets.aimed(engine, atk.object_id):
		return 0
	var p := maxi(0, engine.power_of(atk))
	return p * 2 if engine.has_keyword(atk, "Double strike") else p


## Who dies in a one-on-one block, honouring first strike, deathtouch and indestructible.
static func outcome(engine: RulesEngine, atk: GameObject, blk: GameObject) -> Dictionary:
	var a_first := _strikes_first(engine, atk)
	var b_first := _strikes_first(engine, blk)
	var a_kills := kills(engine, atk, blk)
	var b_kills := kills(engine, blk, atk)
	var attacker_dies := b_kills
	var blocker_dies := a_kills
	if a_first and not b_first:
		attacker_dies = b_kills and not a_kills
	elif b_first and not a_first:
		blocker_dies = a_kills and not b_kills
	return {attacker_dies = attacker_dies, blocker_dies = blocker_dies}


static func kills(engine: RulesEngine, src: GameObject, dst: GameObject) -> bool:
	var p := engine.power_of(src)
	if p <= 0 or engine.has_keyword(dst, "Indestructible"):
		return false
	if engine.has_keyword(src, "Deathtouch"):
		return true
	var hits := 2 if engine.has_keyword(src, "Double strike") else 1
	return p * hits >= engine.toughness_of(dst) - dst.damage_marked


static func _strikes_first(engine: RulesEngine, obj: GameObject) -> bool:
	return engine.has_keyword(obj, "First strike") or engine.has_keyword(obj, "Double strike")


## How much player damage a block stops (trample still pushes the excess through).
static func _prevented(engine: RulesEngine, atk: GameObject, blockers: Array) -> int:
	var full := threat(engine, atk)
	if not engine.has_keyword(atk, "Trample"):
		return full
	var soak := 0
	for blk in blockers:
		soak += maxi(0, engine.toughness_of(blk) - (blk as GameObject).damage_marked)
	return mini(full, soak)


static func _assign(out: Dictionary, used: Dictionary, atk: GameObject, blockers: Array) -> void:
	var ids: Array = []
	for blk in blockers:
		ids.append((blk as GameObject).object_id)
		used[(blk as GameObject).object_id] = true
	out[atk.object_id] = ids


static func _untapped_creatures(engine: RulesEngine, player_id: int) -> Array:
	var out: Array = []
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return out
	for oid in bf.object_ids:
		var obj: GameObject = engine.state.objects.get(oid)
		if obj == null or obj.controller_id != player_id or obj.tapped:
			continue
		if engine.is_creature_now(obj):
			out.append(obj)
	return out


static func _weakest_first(engine: RulesEngine, objs: Array) -> Array:
	var sorted := objs.duplicate()
	sorted.sort_custom(func(x: GameObject, y: GameObject) -> bool:
		return engine.power_of(x) + engine.toughness_of(x) < engine.power_of(y) + engine.toughness_of(y)
	)
	return sorted


## Which of the bot's legal attackers to send at defender_id.
## A creature attacks unless some untapped defender could block it, kill it and survive.
## If everything together is lethal against an open board, it all goes in.
static func choose_attackers(engine: RulesEngine, player_id: int, defender_id: int) -> Array:
	var legal: Array = engine.legal_attacker_ids(player_id)
	var blockers := _untapped_creatures(engine, defender_id)
	var out: Array = []
	var total := 0
	for raw in legal:
		var atk: GameObject = engine.state.objects.get(int(raw))
		if atk == null:
			continue
		total += threat(engine, atk)
		var eaten := false
		for blk in blockers:
			if not engine.can_block_as(blk.object_id, defender_id, atk.object_id):
				continue
			var res := outcome(engine, atk, blk)
			if res.attacker_dies and not res.blocker_dies:
				eaten = true
				break
		if not eaten:
			out.append(atk.object_id)
	if blockers.is_empty() and total >= int(engine.state.players[defender_id].life):
		return legal.duplicate()
	return out


## Two untapped blockers that together kill `atk`, where the attacker's damage can't kill both and what it can kill is worth less
## than the attacker. [] when no such pair exists. Pairs the weakest combination first.
## What the attackers go for besides the player ({attacker id: planeswalker or battle id}): all at the player when that wins the game,
## else enough power at each planeswalker to finish it, and then at a battle that can be defeated.
static func choose_aims(engine: RulesEngine, player_id: int, defender_id: int, ids: Array) -> Dictionary:
	var out := {}
	var going: Array = ids.map(func(i: Variant) -> GameObject: return engine.state.objects.get(int(i))).filter(func(o: Variant) -> bool: return o != null)
	var total := 0
	for atk in going:
		total += threat(engine, atk)
	if total >= int(engine.state.players[defender_id].life):
		return out
	var things: Array = engine.AttackTargets.open_to(engine, player_id).map(func(i: int) -> GameObject: return engine.state.objects[i])
	things = things.filter(func(o: GameObject) -> bool: return engine.AttackTargets.defended_by(engine, o) == defender_id)
	things.sort_custom(func(x: GameObject, y: GameObject) -> bool:
		var wx := engine.is_planeswalker_now(x)
		if wx != engine.is_planeswalker_now(y):
			return wx
		return engine.damage_room(null, x) < engine.damage_room(null, y))
	for what in things:
		var able: Array = going.filter(func(a: GameObject) -> bool: return not out.has(a.object_id) and engine.CombatRules.may_attack(engine, a, defender_id, what))
		able.sort_custom(func(x: GameObject, y: GameObject) -> bool: return engine.power_of(x) < engine.power_of(y))
		var need := engine.damage_room(null, what)
		var sent: Array = able.filter(func(a: GameObject) -> bool: return engine.power_of(a) >= need).slice(0, 1)
		if sent.is_empty():
			var sum := 0
			able.reverse()
			for a in able:
				if sum < need and engine.power_of(a) > 0:
					sent.append(a)
					sum += engine.power_of(a)
			if sum < need:
				sent = sent.slice(0, 1) if engine.is_planeswalker_now(what) else []
		for a in sent:
			out[(a as GameObject).object_id] = (what as GameObject).object_id
	return out


static func _gang_block(engine: RulesEngine, atk: GameObject, defender_id: int, used: Dictionary) -> Array:
	if engine.single_blocker_only(atk) or engine.min_blockers(atk) > 2:
		return []
	var pool: Array = []
	for blk in _untapped_creatures(engine, defender_id):
		if not used.has(blk.object_id) and engine.can_block_attacker(blk.object_id, atk.object_id):
			pool.append(blk)
	if pool.size() < 2:
		return []
	var atk_value := engine.power_of(atk) + engine.toughness_of(atk)
	var atk_power := engine.power_of(atk)
	var best: Array = []
	var best_cost := 1000000
	for i in pool.size():
		for j in range(i + 1, pool.size()):
			var a: GameObject = pool[i]
			var b: GameObject = pool[j]
			var dmg := engine.power_of(a) + engine.power_of(b)
			var deathtouch := engine.has_keyword(a, "Deathtouch") or engine.has_keyword(b, "Deathtouch")
			var kills_it := deathtouch or dmg >= engine.toughness_of(atk) - atk.damage_marked
			if not kills_it or engine.has_keyword(atk, "Indestructible"):
				continue
			var ta := maxi(1, engine.toughness_of(a) - a.damage_marked)
			var tb := maxi(1, engine.toughness_of(b) - b.damage_marked)
			## The attacker can kill both only with enough power (deathtouch kills each with 1 damage).
			var kills_both := (engine.has_keyword(atk, "Deathtouch") and atk_power >= 2) or atk_power >= ta + tb
			if kills_both:
				continue
			var lost := 0
			if atk_power >= ta or engine.has_keyword(atk, "Deathtouch"):
				lost = mini(engine.power_of(a) + engine.toughness_of(a), engine.power_of(b) + engine.toughness_of(b))
			if lost >= atk_value:
				continue
			var cost := engine.power_of(a) + engine.toughness_of(a) + engine.power_of(b) + engine.toughness_of(b)
			if cost < best_cost:
				best_cost = cost
				best = [a, b]
	return best
