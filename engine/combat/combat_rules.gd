extends RefCounted
## What each creature may, can't and must do (CR 508.1c-d, 509.1b-c), from the rules in plain words it has as keywords (CombatWords) and the
## ones printed on it. RulesEngine asks as attackers and blockers are declared; the bot's choices go through the same questions.
## No class_name: preload it (CombatRules).

const CombatWords = preload("res://engine/cards/combat_words.gd")


## Every rule on `obj` now, parsed.
static func on(engine: RulesEngine, obj: GameObject) -> Array:
	var out: Array = []
	if obj == null or engine.layers == null:
		return out
	var seen := {}
	for kw in engine.layers.snapshot(engine.state, obj, "kw").get("keywords", PackedStringArray()):
		var k := str(kw)
		if CombatWords.is_rule(k):
			var said := CombatWords.settle(k, obj.controller_id)
			var rule := CombatWords.parse(said)
			if not rule.is_empty() and (not seen.has(said) or rule.has("more_blocks")):
				out.append(rule)
			seen[said] = true
	if obj.definition is CardDefinition and not obj.face_down and not engine.layers.loses_abilities(engine.state, obj):
		for p in CombatWords.printed(obj.definition as CardDefinition):
			var own := CombatWords.settle(str(p), obj.controller_id, obj)
			if not seen.has(own):
				seen[own] = true
				out.append(CombatWords.parse(own))
	## "During target player's next turn, creatures that player controls attack you if able."
	for order in engine.state.orders:
		## ("Until your next turn, ...": in every turn of theirs till that player's own begins)
		var in_time: bool = int(engine.state.players[int(order["till"]["pid"])].turns_taken) == int(order["till"]["turns"]) if (order as Dictionary).has("till") \
			else int(engine.state.players[obj.controller_id].turns_taken) == int(order["turns"]) + 1
		if int(order["who"]) == obj.controller_id and engine.state.active_player_id == obj.controller_id and in_time \
				and (not (order as Dictionary).has("combat") or int(order["combat"]) == engine.state.combats_this_turn) \
				and (not (order as Dictionary).has("ids") or (order["ids"] as Array).has(obj.object_id)) and not (order.get("but", []) as Array).has(obj.object_id) and (not (order as Dictionary).has("walker") or _still_there(engine, int(order["walker"]))):
			out.append(order["rule"])
	return out


static func _still_there(engine: RulesEngine, id: int) -> bool:
	var o: GameObject = engine.state.objects.get(id)
	return o != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD


## The planeswalker it has to attack if able ("creatures that player controls attack ~ if able"), 0 for none.
static func must_walker(engine: RulesEngine, obj: GameObject) -> int:
	for r in on(engine, obj):
		if r.has("walker"):
			return int(r["walker"])
	return 0


static func has(engine: RulesEngine, obj: GameObject, key: String) -> bool:
	return on(engine, obj).any(func(r: Dictionary) -> bool: return r.has(key))


## May `blocker` block `attacker`, as far as these rules go?
static func block_ok(engine: RulesEngine, attacker: GameObject, attacker_rules: Array, blocker: GameObject, blocker_rules: Array) -> bool:
	for a in attacker_rules:
		if a.has("no_block") or (a.has("not_by") and Query._matches(blocker, attacker, a["not_by"])) or (a.has("only_by") and not Query._matches(blocker, attacker, a["only_by"])) \
				or (a.has("not_by_stronger") and engine.power_of(blocker) > engine.power_of(attacker)):
			return false
	for b in blocker_rules:
		if b.has("wont_block_stronger") and engine.power_of(attacker) > engine.power_of(blocker):
			return false
		if b.has("wont_block_tougher") and engine.power_of(attacker) >= engine.toughness_of(blocker):
			return false
		if (b.has("wont_block") and Query._matches(attacker, blocker, b["wont_block"])) or (b.has("only_blocks") and not Query._matches(attacker, blocker, b["only_blocks"])):
			return false
	return true


## May `obj` attack player `pid`?
## `what`: the planeswalker or battle it would attack instead of that player. "Can't attack you" is about the player alone, "... or
## planeswalkers you control" about both (CR 506.3), neither about a battle.
static func may_attack(engine: RulesEngine, obj: GameObject, pid: int, what: GameObject = null) -> bool:
	## (only as though it had haste, and only against some: Frenzied Saddlebrute)
	if obj.summoned_this_turn and not RulesEngine.RuleWords.standing(engine.state, "quick_at").is_empty() and not engine._has_haste(obj) \
			and not engine.has_keyword(obj, "Can attack as though it had haste") and not AbilityExecutor.DipperEffects.MerlinEffects.quick(engine, obj, pid, what):
		return false
	## "Each opponent who cast a spell this turn can't attack with creatures."
	if not engine.state.players[obj.controller_id].spells_this_turn.is_empty():
		for pair in RulesEngine.RuleWords.standing(engine.state, "no_attack_after_cast"):
			if (pair[0] as GameObject).controller_id != obj.controller_id:
				return false
	## "Creatures can't attack a player unless that player cast a spell or put a nontoken permanent onto the battlefield during their last turn."
	## (about players, not their planeswalkers)
	if what == null and engine.state.players[pid].idle_last_turn and not RulesEngine.RuleWords.standing(engine.state, "no_attack_idle").is_empty():
		return false
	## "Each player may attack only the nearest opponent in the last chosen direction and planeswalkers controlled by that opponent." (Teyo)
	## "This turn and next turn, creatures can't attack" (Peace Talks)
	if engine.state.turn_number - engine.state.hush <= 1:
		return false
	var way := engine.state.one_way
	var ways: Array = [int(way.way)] if not way.is_empty() and int(engine.state.players[int(way.by)].turns_taken) == int(way.turns) else []
	for pair in RulesEngine.RuleWords.standing(engine.state, "one_way"):
		if (pair[0] as GameObject).marks.has("way"):
			ways.append(int((pair[0] as GameObject).marks["way"]))
	for side in ways:
		var n := engine.state.players.size()
		var at := obj.controller_id
		for _i in n:
			at = posmod(at + int(side), n)
			if at == obj.controller_id or not engine.state.players[at].lost:
				break
		if pid != at or (what != null and not engine.is_planeswalker_now(what)):
			return false
	## "Until your next turn, you can't be attacked except by creatures with flying and/or islandwalk." (planeswalkers can)
	if what == null and engine.state.sanctuaries.get(pid, -1) == engine.state.players[pid].turns_taken \
			and not engine.has_keyword(obj, "Flying") and not engine.has_keyword(obj, "Islandwalk"):
		return false
	for r in on(engine, obj):
		if r.has("no_attack"):
			return false
		if (int(r.get("no_attack_seat", -1)) == pid or (r.has("no_attack_owner") and obj.owner_id == pid)) and _covers(engine, str(r.get("reach", "")), what) \
				and (not r.has("walker") or Query._matches(what, what, {"subtype": str(r["walker"])})):
			return false
		## "~ can't attack a player it has already attacked this turn."
		if r.has("no_attack_again") and what == null and int(obj.marks.get("attacked_seats_turn", -1)) == engine.state.turn_number and (obj.marks.get("attacked_seats", []) as Array).has(pid):
			return false
	return true


## Does a rule about attacking a player (`reach` "", "BOTH" with their planeswalkers, "WALKERS" those only) cover attacking `what`?
static func _covers(engine: RulesEngine, reach: String, what: GameObject) -> bool:
	if what == null:
		return reach != "WALKERS"
	return reach != "" and engine.is_planeswalker_now(what)


static func may_attack_someone(engine: RulesEngine, obj: GameObject) -> bool:
	for p in engine.state.players:
		if p.player_id != obj.controller_id and not p.lost and may_attack(engine, obj, p.player_id):
			return true
	if on(engine, obj).any(func(r: Dictionary) -> bool: return r.has("no_attack")):
		return false
	return RulesEngine.AttackTargets.open_to(engine, obj.controller_id).any(func(i: int) -> bool:
		var o: GameObject = engine.state.objects[i]
		return may_attack(engine, obj, RulesEngine.AttackTargets.defended_by(engine, o), o))


## What it costs `obj` to attack player `seat`, to block `other`, or to be blocked by it (`what`: attack, block, blocked): {mana, life}, {} for
## nothing (CR 508.1h, 509.1f). `once`: leave out what is paid for blocking at all.
## `at`: the planeswalker or battle it attacks instead of that player.
static func toll(engine: RulesEngine, obj: GameObject, what: String, seat: int, other: GameObject = null, once: bool = false, at: GameObject = null) -> Dictionary:
	var mana := ""
	var life := 0
	var sac: Array = []
	for r in on(engine, obj):
		var t: Dictionary = r.get("toll", {})
		if t.is_empty() or str(t["on"]) != what or (int(t["seat"]) >= 0 and (int(t["seat"]) != seat or not _covers(engine, str(t.get("reach", "")), at))):
			continue
		if (t["query"] as Dictionary).is_empty():
			if once:
				continue
		elif other == null or not Query._matches(other, obj, t["query"]):
			continue
		var times := 1
		if str(t["per"]) != "":
			times = 0
			for c in obj.counters:
				if str(t["per"]) in ["*", str(c)]:
					times += int(obj.counters[c])
		mana += str(t["mana"]).repeat(times)
		life += int(t["life"]) * times
		if t.has("sac"):
			sac.append(t["sac"])
	mana = mana.replace("{0}", "")
	if mana == "" and life == 0 and sac.is_empty():
		return {}
	return {"mana": mana, "life": life} if sac.is_empty() else {"mana": mana, "life": life, "sac": sac}


## The permanents a player would sacrifice for those prices ([{n, q}]): tapped ones and the cheapest first. [] when there aren't enough.
static func sacrifices(engine: RulesEngine, pid: int, prices: Array) -> Array:
	var out: Array = []
	for price in prices:
		var left: Array = []
		for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
			var o: GameObject = engine.state.objects.get(oid)
			## ("tap an untapped creature you control not declared as an attacking or blocking creature this combat")
			if bool(price.get("tap", false)) and o != null and (o.tapped or engine.busy_in_combat(o.object_id)):
				continue
			if o != null and o.controller_id == pid and not out.has(o.object_id) and (bool(price.get("back", false)) or bool(price.get("tap", false)) or engine.can_be_sacrificed(o)) and Query._matches(o, o, price["q"]):
				left.append(o)
		left.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _keep_worth(a) < _keep_worth(b))
		if left.size() < int(price["n"]):
			return []
		out.append_array(left.slice(0, int(price["n"])).map(func(o: GameObject) -> int: return o.object_id))
	return out


static func _keep_worth(o: GameObject) -> int:
	var def := o.definition as CardDefinition
	return (0 if o.tapped else 1) + (0 if def == null or def.type_line.contains("Basic") else 2) + (0 if def == null else def.cmc * 4)


## "If ~ attacks, all creatures you control attack if able.", "Each opponent must attack with at least one creature each combat if able.": who has
## to come along with `ids`, out of `legal` (CR 508.1d).
static func dragged_along(engine: RulesEngine, pid: int, ids: Array, legal: Array) -> Array:
	var out: Array = []
	for pair in RulesEngine.RuleWords.standing(engine.state, "attack_along"):
		var src: GameObject = pair[0]
		var rule: Dictionary = pair[1]["attack_along"]
		var fits := func(id: Variant, who: Variant) -> bool:
			return int(id) == src.object_id if who is String else Query._matches(engine.state.objects.get(int(id)), src, who)
		if ids.any(func(i: Variant) -> bool: return fits.call(i, rule["if"])):
			out.append_array(legal.filter(func(l: Variant) -> bool: return not ids.has(int(l)) and not out.has(int(l)) and fits.call(l, rule["then"])))
	if ids.is_empty() and out.is_empty() and not legal.is_empty() and RulesEngine.RuleWords.standing(engine.state, "one_attacks").any(func(p: Array) -> bool:
			return (p[0] as GameObject).controller_id != pid):
		var best: Variant = null
		for l in legal:
			if best == null or engine.power_of(engine.state.objects[int(l)]) > engine.power_of(engine.state.objects[int(best)]):
				best = l
		out.append(int(best))
	return out


## Whether `obj` lacks the others it needs beside it among `ids` ("can't attack unless a creature with greater power also attacks").
static func lonely(engine: RulesEngine, obj: GameObject, ids: Array, what: String) -> bool:
	for r in on(engine, obj):
		var c: Dictionary = r.get("company", {})
		if c.is_empty() or str(c["on"]) != what:
			continue
		var n := 0
		for id in ids:
			var o: GameObject = engine.state.objects.get(int(id))
			if o == null or o.object_id == obj.object_id or (bool(c["stronger"]) and engine.power_of(o) <= engine.power_of(obj)):
				continue
			if (c["query"] as Dictionary).is_empty() or Query._matches(o, obj, c["query"]):
				n += 1
		if n < int(c["n"]):
			return true
	return false


static func must(engine: RulesEngine, obj: GameObject, what: String) -> bool:
	return on(engine, obj).any(func(r: Dictionary) -> bool: return str(r.get("must", "")) in [what, "attack or block"])


## The player it has to attack if able ("Target creature attacks target opponent this turn if able"), -1 for none in particular.
static func must_seat(engine: RulesEngine, obj: GameObject) -> int:
	for r in on(engine, obj):
		if r.has("at"):
			return int(r["at"])
	return -1


## Whether that player alone will do, or a planeswalker they control too ("must attack you or a planeswalker you control").
static func must_reach(engine: RulesEngine, obj: GameObject) -> String:
	for r in on(engine, obj):
		if r.has("at"):
			return str(r.get("reach", ""))
	return ""


## The fewest creatures that can block it together (1 for no rule), and whether only one can.
static func fewest_blockers(engine: RulesEngine, attacker: GameObject) -> int:
	var need := 1
	for r in on(engine, attacker):
		need = maxi(need, int(r.get("min_blockers", 1)))
		if r.has("all_block"):
			for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
				var o: GameObject = engine.state.objects.get(oid)
				if o != null and o.controller_id != attacker.controller_id and engine.is_creature_now(o):
					need += 1
			need = maxi(1, need - 1)
	return need


## "~ must be blocked by two or more creatures if able.": how many, 0 when nothing says so.
static func crowd_wanted(engine: RulesEngine, attacker: GameObject) -> int:
	var n := 0
	for r in on(engine, attacker):
		n = maxi(n, int(r.get("block_crowd", 0)))
	return n


## Who has to block it if able: {} anybody, a query for "must be blocked by an Eldrazi", null for nobody.
static func wanted_blockers(engine: RulesEngine, attacker: GameObject) -> Array:
	var out: Array = []
	for r in on(engine, attacker):
		if r.has("must_be_blocked"):
			out.append(r["must_be_blocked"])
	return out


static func more_blocks(engine: RulesEngine, obj: GameObject) -> int:
	var n := 0
	for r in on(engine, obj):
		n += int(r.get("more_blocks", 0))
	## "~ can block an additional creature each combat for each Equipment attached to ~."
	if obj.definition is CardDefinition and not obj.face_down and not engine.layers.loses_abilities(engine.state, obj):
		for a in (obj.definition as CardDefinition).abilities:
			if a is Ability and (a as Ability).kind == &"STATIC" and (a as Ability).speaks(obj, "more_blocks_each"):
				n += engine.amount_now(obj, (a as Ability).static_spec["more_blocks_each"])
	return clampi(n, 0, 99)


## "~ can't be the target of white spells or abilities from white sources.": may `src` (a spell, or the source of an ability) target `obj`?
static func untargetable(engine: RulesEngine, obj: GameObject, src: GameObject) -> bool:
	if src == null:
		return false
	var ability := src.zone in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.GRAVEYARD]
	for r in on(engine, obj):
		for part in r.get("no_target", []):
			if bool(part["abilities"]) == ability and (not bool(part["opp"]) or src.controller_id != obj.controller_id) \
					and ((part["query"] as Dictionary).is_empty() or Query._matches(src, obj, part["query"])):
				return true
	return false


## "No more than one creature can attack each combat." / "... can attack you each combat." / "... can block each combat.": how many of `ids` are too
## many. Negative: that many more could still join (-99 without such a rule). `at` says which player an attacker goes for.
static func over_limit(engine: RulesEngine, how: String, ids: Array, at: Callable) -> int:
	var worst := -99
	if how == "block" and engine.state.combat is CombatState and (engine.state.combat as CombatState).block_cap >= 0:
		worst = ids.size() - (engine.state.combat as CombatState).block_cap
	for pair in RulesEngine.RuleWords.standing(engine.state, "most_fighters"):
		var lim: Dictionary = pair[1]["most_fighters"]
		if str(lim["how"]) != how:
			continue
		var src: GameObject = pair[0]
		var n := ids.filter(func(i: Variant) -> bool:
			var aim: Variant = at.call(int(i))
			var seat := int(aim[0]) if aim is Array else int(aim)
			var thing: GameObject = aim[1] if aim is Array else null
			match str(lim.get("at", "")):
				"":
					return true
				"SELF":
					return thing == src
			return seat == src.controller_id and _covers(engine, str(lim.get("reach", "")), thing)).size()
		worst = maxi(worst, n - int(lim["n"]))
	return worst


## The attackers a declaration is left with once "can't attack alone" and "can only attack alone" are heeded, for a seat no person plays.
static func settled_attackers(engine: RulesEngine, ids: Array) -> Array:
	var out := ids.duplicate()
	if not out.is_empty() and engine.state.objects.get(int(out[0])) != null:
		var foe := engine._default_defender((engine.state.objects[int(out[0])] as GameObject).controller_id)
		while over_limit(engine, "attack", out, func(_i: int) -> int: return foe) > 0:
			out.pop_back()
	if out.size() > 1:
		for id in ids:
			if out.size() > 1 and has(engine, engine.state.objects.get(int(id)), "lone_attacker"):
				out.erase(id)
	var again := true
	while again:
		again = false
		for id2 in out.duplicate():
			if lonely(engine, engine.state.objects.get(int(id2)), out, "attack"):
				out.erase(id2)
				again = true
	if out.size() == 1 and has(engine, engine.state.objects.get(int(out[0])), "not_lone_attacker"):
		out.clear()
	return out
