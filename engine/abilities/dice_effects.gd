extends RefCounted
## Dice (CR 706), votes (CR 701.38) and instructions done several times:
##   ROLL_DIE {sides, table, n, keep, add, sub}   n dice; keep: HIGHEST ("ignore the lower roll") or CHOOSE ("choose one result", the other is
##       OTHER); add / sub: "and add the number of cards in your hand"; table: the result's row runs like a chosen mode
##   VOTE {options | query | players, secret}     options: words; query: permanents or cards; players: ALL or OTHERS
##   VOTED_ACT {act}                              what has the most votes, or is tied for it: EXILE, DESTROY, HAND, COLORS (protection from them),
##       STUN (as many stun counters as it got votes, and tapped: everything with a vote)
##   VOTES_FOR_ALL {}                             "You choose how each player votes this turn."
##   REPEAT {n, do}                               the effects, n times
##   SPARE_DIE {target}                           the next time that player rolls dice this turn they roll one more, and you choose one roll to ignore
##   PLANAR {}                                    planeswalking, chaos and the planar die: only in Planechase games (CR 901), so nothing here
## Amounts {"expr": "DIE", of, v, less} (`value`): the result; of OTHER, TOTAL, MAX, EVEN, ODD, DIFFERENT, EQ (how many dice showed v); less: minus an
## amount. {"expr": "VOTES", of, lead}: how many votes it got (@YOU, @FOE: a player); lead: how many more than any other choice.
## Statics: extra_die (one die more, the lowest is ignored), adjust_roll {life | counter, once} (you may pay that to change a result by 1),
## extra_vote n (you vote that many times more).
## No class_name: preload it (DiceEffects).

const RuleWords = preload("res://engine/cards/rule_words.gd")
const KINDS := ["ROLL_DIE", "ROLL_AGAIN", "VOTE", "VOTED_ACT", "VOTES_FOR_ALL", "REPEAT", "PLANAR", "VILLAINOUS_CHOICE", "SPARE_DIE"]


static func handles(kind: String) -> bool:
	return kind in KINDS


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	match str(fx.kind):
		"ROLL_DIE":
			_roll(ex, engine, entry, source, fx)
		"ROLL_AGAIN":
			## (the roll this row belongs to: a new one with the same table)
			for i in range(entry.cursor, -1, -1):
				if (entry.effects[i] as AbilityEffect).kind == &"ROLL_DIE":
					entry.effects = entry.effects.slice(0, entry.cursor + 1) + [entry.effects[i]] + entry.effects.slice(entry.cursor + 1)
					entry.choices.erase("may_again")
					break
		"VILLAINOUS_CHOICE":
			_faced_with(ex, engine, entry, source, fx)
		"VOTE":
			_vote(ex, engine, entry, source, fx.params)
		"VOTED_ACT":
			_voted_act(ex, engine, entry, source, str(fx.params["act"]))
		"VOTES_FOR_ALL":
			engine.state.turn_marks["votes_by_%d" % entry.controller_id] = engine.state.turn_number
		"REPEAT":
			_repeat(ex, engine, entry, source, fx)
		"SPARE_DIE":
			var roller := TargetingManager.decode_player(int(entry.targets[int(fx.params["target"])]))
			if roller >= 0:
				(engine.state.spare_dice.get_or_add(roller, []) as Array).append(entry.controller_id)
		"PLANAR":
			ex._note(engine, entry.controller_id, "This isn't a Planechase game, so planes and the planar die do nothing.")


static func _mine(engine: RulesEngine, pid: int, key: String) -> Array:
	return RuleWords.standing(engine.state, key).filter(func(pair: Array) -> bool: return (pair[0] as GameObject).controller_id == pid)


## What the dice of `pid` show, without the ones ignored (CR 706.6).
static func naturals(engine: RulesEngine, pid: int, sides: int, n: int) -> Array:
	var more := _mine(engine, pid, "extra_die").size() if n > 0 else 0
	var out: Array = []
	for _i in n + more:
		out.append(engine.state.rng.randi_range(1, sides) if engine.state.rng != null else randi_range(1, sides))
	for _j in more:
		out.erase(out.min())
	return out


static func _roll(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p := fx.params
	var pid := entry.controller_id
	var sides := maxi(1, int(p.get("sides", 20)))
	var key := "roll_%d" % entry.cursor
	if not entry.choices.has(key):
		var dice := maxi(0, ex._value(engine, entry, source, p.get("n", 1)))
		var judges: Array = engine.state.spare_dice.get(pid, []) if dice > 0 else []
		if not judges.is_empty():
			engine.state.spare_dice.erase(pid)
		entry.choices[key + "_judges"] = judges
		entry.choices[key] = naturals(engine, pid, sides, dice + judges.size())
		if not (entry.choices[key] as Array).is_empty():
			ex._note(engine, pid, "%s rolled %s on %s." % [str(engine.state.players[pid].name), ", ".join(PackedStringArray((entry.choices[key] as Array).map(func(r: Variant) -> String: return str(r)))),
				"a d%d" % sides if (entry.choices[key] as Array).size() == 1 else "d%ds" % sides])
	var rolls: Array = entry.choices[key]
	if not _judged(ex, engine, entry, pid, rolls, key) or not _rerolled(ex, engine, entry, pid, sides, rolls, key):
		return
	if not entry.choices.has(key + "_shown"):
		entry.choices[key + "_shown"] = rolls.duplicate()
	if not _adjusted(ex, engine, entry, pid, rolls) or not _swapped(ex, engine, entry, pid, sides, rolls, key):
		return
	var result: int = 0 if rolls.is_empty() else int(rolls.max())
	var other := 0
	if str(p.get("keep", "")) == "CHOOSE" and rolls.size() == 2:
		var options: Array = [{"value": 0, "label": str(rolls[0]), "detail": ""}, {"value": 1, "label": str(rolls[1]), "detail": ""}]
		var ans := ex._ask(engine, entry, pid, "%s_keep" % key, "Choose one result; the other one is used for the rest.", options)
		if ans.s == "paused":
			return
		var at: int = int(ans.value) if ans.s == "picked" else (0 if int(rolls[0]) >= int(rolls[1]) else 1)
		result = int(rolls[at])
		other = int(rolls[1 - at])
	elif rolls.size() > 1 and str(p.get("keep", "")) == "":
		result = _sum(rolls)
	result += ex._value(engine, entry, source, p.get("add", 0)) - ex._value(engine, entry, source, p.get("sub", 0))
	if not entry.choices.has(key + "_told"):
		entry.choices[key + "_told"] = true
		_tell(engine, pid, rolls, entry.choices[key + "_shown"], sides, result)
		## "roll to visit your Attractions" (CR 701.52)
		if bool(p.get("visit", false)):
			KeywordRules.Fair.visit(engine, pid, result)
	entry.ctx["die_result"] = result
	entry.ctx["die_other"] = other
	entry.ctx["rolls"] = rolls.duplicate()
	for row in p.get("table", []):
		var rw: Dictionary = row
		if result < int(rw.get("min", 0)) or result > int(rw.get("max", 0)):
			continue
		var mfx := AbilityEffect.new()
		mfx.kind = &"MODAL"
		mfx.params = {"modes": [rw], "choose": 1, "row": true}
		var had_fixed: Variant = entry.ctx.get("modes_fixed")
		entry.ctx["modes_fixed"] = [0]
		CardEffects._modal(ex, engine, entry, source, mfx)
		if had_fixed == null:
			entry.ctx.erase("modes_fixed")
		else:
			entry.ctx["modes_fixed"] = had_fixed
		break


static func _sum(rolls: Array) -> int:
	var n := 0
	for r in rolls:
		n += int(r)
	return n


## "... then you choose one of those rolls to ignore": whoever said so chooses (CR 706.6). False while it is being asked.
static func _judged(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, rolls: Array, key: String) -> bool:
	var judges: Array = entry.choices.get(key + "_judges", [])
	while not judges.is_empty():
		var by := int(judges[0])
		var options: Array = []
		for r in rolls:
			options.append({"value": int(r), "label": str(r), "detail": ""})
		var ans := ex._ask(engine, entry, by, "%s_ignore_%d" % [key, judges.size()], "Which roll of %s is ignored?" % engine.state.players[pid].name, options)
		if ans.s == "paused":
			return false
		rolls.erase(int(ans.value) if ans.s == "picked" else (rolls.min() if by == pid else rolls.max()))
		judges.pop_front()
	return true


## "Once each turn, you may pay {1} to reroll one or more dice you rolled." (static `reroll`: that cost)
static func _rerolled(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, sides: int, rolls: Array, key: String) -> bool:
	for pair in _mine(engine, pid, "reroll"):
		var src: GameObject = pair[0]
		var link := "%s_again_%d" % [key, src.object_id]
		var price := ManaCost.parse(str(pair[1]["reroll"]))
		if entry.choices.has(link + "_done") or int(src.marks.get("rerolled_turn", -1)) == engine.state.turn_number or rolls.is_empty() or not engine.can_afford(pid, price):
			continue
		var picks: Array = entry.choices.get_or_add(link + "_picks", [])
		while picks.size() < rolls.size():
			var options: Array = []
			for i in rolls.size():
				if not picks.has(i):
					options.append({"value": i, "label": "Reroll the %d" % int(rolls[i]), "detail": ""})
			var ans := ex._ask(engine, entry, pid, "%s_%d" % [link, picks.size()], "%s: pay %s to reroll?" % [ex._name_of(engine, src.object_id), str(pair[1]["reroll"])] if picks.is_empty() \
				else "Reroll another one too?", options, true)
			if ans.s == "paused":
				return false
			if ans.s != "picked":
				break
			picks.append(int(ans.value))
		entry.choices[link + "_done"] = true
		if picks.is_empty() or not engine.pay_now(pid, price):
			continue
		src.marks["rerolled_turn"] = engine.state.turn_number
		for at in picks:
			rolls[int(at)] = engine.state.rng.randi_range(1, sides) if engine.state.rng != null else randi_range(1, sides)
		ex._note(engine, pid, "%s rerolled: %s." % [engine.state.players[pid].name, ", ".join(PackedStringArray(rolls.map(func(r: Variant) -> String: return str(r))))])
	return true


## "After you roll a die, you may pay 1 life. If you do, increase or decrease the result by 1." False while it is being asked.
static func _adjusted(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, rolls: Array) -> bool:
	for pair in _mine(engine, pid, "adjust_roll"):
		var src: GameObject = pair[0]
		var how: Dictionary = pair[1]["adjust_roll"]
		for i in rolls.size():
			var link := "adjust_%d_%d_%d" % [entry.cursor, src.object_id, i]
			if entry.choices.has(link + "_done"):
				continue
			if (bool(how.get("once", false)) and int(src.marks.get("adjusted_turn", -1)) == engine.state.turn_number) \
					or (how.has("counter") and int(src.counters.get(str(how["counter"]), 0)) < 1) or (how.has("life") and not engine.state.players[pid].can_pay(int(how["life"]))):
				continue
			var ans := ex._ask(engine, entry, pid, link, "You rolled %d. Use %s to change it by 1?" % [int(rolls[i]), ex._name_of(engine, src.object_id)],
				[{"value": 1, "label": "Make it %d" % (int(rolls[i]) + 1), "detail": ""}, {"value": -1, "label": "Make it %d" % (int(rolls[i]) - 1), "detail": ""}], true)
			if ans.s == "paused":
				return false
			entry.choices[link + "_done"] = true
			if ans.s != "picked":
				continue
			src.marks["adjusted_turn"] = engine.state.turn_number
			if how.has("life"):
				engine.pay_life(pid, int(how["life"]))
			else:
				src.counters[str(how["counter"])] = int(src.counters[str(how["counter"])]) - 1
			rolls[i] = int(rolls[i]) + int(ans.value)
	return true


## `rolls` as they count, `shown` what the dice themselves showed (the natural results, CR 706.2).
## "If you would roll one or more six-sided dice, instead roll them and you may exchange one result with ~'s base power or base toughness."
## (static roll_swap: how many sides; marks.rolled_pt is what they are; a bot leaves it as it is)
static func _swapped(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, sides: int, rolls: Array, key: String) -> bool:
	for pair in _mine(engine, pid, "roll_swap"):
		var src: GameObject = pair[0]
		var link := "%s_swap_%d" % [key, src.object_id]
		if int(pair[1]["roll_swap"]) != sides or rolls.is_empty() or entry.choices.has(link + "_done"):
			continue
		var base: Array = (src.marks.get("rolled_pt", [0, 0]) as Array).duplicate()
		var options: Array = []
		for i in rolls.size():
			for k in 2:
				options.append({"value": i * 2 + k, "label": "The %d and its base %s, %d" % [int(rolls[i]), "toughness" if k == 1 else "power", int(base[k])], "detail": ""})
		var ans := ex._ask(engine, entry, pid, link, "Exchange a result with %s's base power or base toughness?" % ex._name_of(engine, src.object_id), options, true)
		if ans.s == "paused":
			return false
		entry.choices[link + "_done"] = true
		if ans.s != "picked":
			continue
		var at := int(ans.value) / 2
		var side := int(ans.value) % 2
		var was := int(rolls[at])
		rolls[at] = int(base[side])
		base[side] = was
		src.marks["rolled_pt"] = base
		ex._note(engine, pid, "%s is now %d/%d." % [ex._name_of(engine, src.object_id), int(base[0]), int(base[1])])
	return true


static func _tell(engine: RulesEngine, pid: int, rolls: Array, shown: Array, sides: int, result: int) -> void:
	if rolls.is_empty() or engine.triggers == null:
		return
	## "Whenever you roll one or more dice": once, with the results together
	RulesEngine.Events.did(engine, pid, "by_chance")
	engine.triggers.fire_player_event(engine, "DICE_ROLLED", pid, {amount = result if rolls.size() == 1 else _sum(rolls), rolls = rolls.duplicate()})
	engine.state.effects = engine.state.effects.filter(func(e: Variant) -> bool: return not (e is ContinuousEffect and (e as ContinuousEffect).ends_on_roll > 0 \
		and rolls.any(func(r: Variant) -> bool: return int(r) == (e as ContinuousEffect).ends_on_roll)))
	for i in rolls.size():
		engine.note_fact(pid, "dice")
		engine.note_fact(pid, "rolled_%d" % int(rolls[i]))
		RulesEngine.Events.tell(engine, "EV_DIE", {"player": pid, "n": int(rolls[i]), "nth": int(engine.state.players[pid].turn_facts["dice"]),
			"is": {"highest": int(shown[i]) == sides, "natural_%d" % int(shown[i]): true}})


# --- Votes ------------------------------------------------------------------------------------------------------------------------------

static func _vote(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	var hostile := bool(p.get("hostile", true))
	var tally := {}
	var voted := {}
	var chooser := -1
	for pl in st.players:
		if int(st.turn_marks.get("votes_by_%d" % pl.player_id, -1)) == st.turn_number:
			chooser = pl.player_id
	for i in st.players.size():
		var pid := (entry.controller_id + i) % st.players.size()
		if st.players[pid].lost:
			continue
		var options := _ballot(ex, engine, entry, source, p, pid)
		voted[pid] = []
		if options.is_empty():
			continue
		var times := 1
		for pair in _mine(engine, pid, "extra_vote"):
			times += int(pair[1]["extra_vote"])
		for k in times:
			var by := chooser if chooser >= 0 else pid
			var ans := ex._ask(engine, entry, by, "vote_%d_%d_%d" % [entry.cursor, pid, k], "Vote%s:" % ("" if by == pid else " for %s" % st.players[pid].name), options,
				bool(p.get("may", false)))
			if ans.s == "paused":
				return
			if ans.s == "declined":
				continue
			var v: Variant = ans.value if ans.s == "picked" else _bot_vote(engine, options, pid, entry.controller_id, p, hostile)
			tally[v] = int(tally.get(v, 0)) + 1
			(voted[pid] as Array).append(v)
	entry.ctx["votes"] = tally
	entry.ctx["voted"] = voted
	for who in voted:
		if not (voted[who] as Array).is_empty():
			ex._note(engine, int(who), "%s voted for %s." % [st.players[int(who)].name, ", ".join(PackedStringArray((voted[who] as Array).map(func(v: Variant) -> String:
				return _called(ex, engine, v))))])
	RulesEngine.Events.tell(engine, "EV_VOTED", {"player": entry.controller_id, "ctx": {"voted": voted}})


static func _called(ex: AbilityExecutor, engine: RulesEngine, v: Variant) -> String:
	if v is int or v is float:
		return engine.state.players[TargetingManager.decode_player(int(v))].name if TargetingManager.decode_player(int(v)) >= 0 else ex._name_of(engine, int(v))
	return str(v)


static func _ballot(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, voter: int) -> Array:
	var out: Array = []
	if p.has("players"):
		for pl in engine.state.players:
			if not pl.lost and (str(p["players"]) != "OTHERS" or pl.player_id != voter):
				out.append({"value": TargetingManager.PLAYER_ID_BASE + pl.player_id, "label": pl.name, "detail": ""})
	elif p.has("query"):
		var ref := ex._ref(entry, source)
		var zone := Query._zone_id(str((p["query"] as Dictionary).get("zone", "BATTLEFIELD")))
		var ids: Array = engine.state.zones.get_zone(zone).object_ids if zone == EngineEnums.ZoneId.BATTLEFIELD else engine.state.zones.get_zone(zone, entry.controller_id).object_ids
		for oid in ids:
			var o: GameObject = engine.state.objects.get(oid)
			if o != null and Query._matches(o, ref, p["query"]):
				out.append(ex._card_option(engine, int(oid)))
	else:
		for o in p.get("options", []):
			out.append({"value": str(o), "label": str(o).capitalize(), "detail": ""})
	return out


## The first word named is the one the card's own player is taken to want, unless it is about things: the best target for them, the least loss for
## whoever owns it.
static func _bot_vote(engine: RulesEngine, options: Array, voter: int, by: int, p: Dictionary, hostile: bool) -> Variant:
	if not p.has("query") and not p.has("players"):
		return options[0 if voter == by else options.size() - 1]["value"]
	if p.has("players"):
		for o in options:
			if (TargetingManager.decode_player(int(o["value"])) != voter) == hostile:
				return o["value"]
		return options[0]["value"]
	var best: Variant = options[0]["value"]
	var most := -1000000
	for o in options:
		var score := TargetingManager.auto_score(engine, int(o["value"]), by, hostile) * (1 if voter == by else -1)
		if score > most:
			most = score
			best = o["value"]
	return best


## The choices with the most votes, tied ones as well.
static func leaders(entry: StackEntry) -> Array:
	var tally: Dictionary = entry.ctx.get("votes", {})
	var most := 0
	for v in tally:
		most = maxi(most, int(tally[v]))
	return tally.keys().filter(func(v: Variant) -> bool: return int(tally[v]) == most)


static func _voted_act(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, act: String) -> void:
	var tally: Dictionary = entry.ctx.get("votes", {})
	for v in (tally.keys() if act == "STUN" else leaders(entry)):
		if act == "COLORS":
			if source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD:
				var guard := AbilityEffect.new()
				guard.kind = &"PUMP"
				guard.params = {"self": true, "keywords": ["Protection from %s" % str(v)], "duration": ""}
				ex._apply(engine, entry, source, guard)
			continue
		var o: GameObject = engine.state.objects.get(int(v))
		if o == null:
			continue
		match act:
			"EXILE":
				engine.state.zones.move(o.object_id, EngineEnums.ZoneId.EXILE, o.owner_id)
			"DESTROY":
				engine.destroy_permanent(o)
			"HAND":
				engine.state.zones.move(o.object_id, EngineEnums.ZoneId.HAND, o.owner_id)
			"STUN":
				engine.add_counters(o, "stun", int(tally[v]), entry.controller_id)
				o.tapped = true


## Opponents who voted for something `entry`'s controller voted for (AGREED), or for something they didn't (DISAGREED).
static func voters(engine: RulesEngine, entry: StackEntry, who: String) -> Array:
	var voted: Dictionary = entry.ctx.get("voted", {})
	if who == "NO_VOTES":
		return voted.keys().filter(func(pid: Variant) -> bool:
			return not engine.state.players[int(pid)].lost and int((entry.ctx["votes"] as Dictionary).get(TargetingManager.PLAYER_ID_BASE + int(pid), 0)) == 0)
	var mine: Array = voted.get(entry.controller_id, [])
	return voted.keys().filter(func(pid: Variant) -> bool:
		return int(pid) != entry.controller_id and not engine.state.players[int(pid)].lost \
			and (voted[pid] as Array).any(func(v: Variant) -> bool: return mine.has(v) == (who == "AGREED")))


# --- Again and again --------------------------------------------------------------------------------------------------------------------

## The effects take their place in the list right after this, once for each time, so a question halfway works as it does anywhere else.
static func _repeat(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var list: Array = entry.effects.slice(0, entry.cursor + 1)
	for _i in clampi(ex._value(engine, entry, source, fx.params.get("n", 1)), 0, 200):
		var its := _copies(fx, fx.params["do"])
		var forget: Array = []
		for f in its:
			for key in ["link", "did_link"]:
				if (f as AbilityEffect).params.has(key):
					forget.append(str((f as AbilityEffect).params[key]))
		list.append(AbilityExecutor.MoreEffects.scope(entry.targets, entry.target_slots, forget))
		list.append_array(its)
	list.append_array(entry.effects.slice(entry.cursor + 1))
	entry.effects = list


## Effects that are part of `fx`, for the same player it is about (SeatEffects.one).
static func _copies(fx: AbilityEffect, list: Array) -> Array:
	var its := CardEffects._effects_of({"effects": list})
	var whose: Dictionary = fx.params.get("whose", fx.params)
	for f in its:
		for key in ["as_player", "about_player"]:
			if whose.has(key):
				(f as AbilityEffect).params[key] = whose[key]
	return its


## "faces a villainous choice" (CR 701.55): that player picks one of the two, and it is done before anything else happens.
static func _faced_with(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p := fx.params
	## (inside "that player faces a villainous choice" done as that player: SeatEffects)
	var acts := entry.ctx.has("as_seat")
	var pid := entry.controller_id if acts else int(entry.ctx.get("player_id", -1))
	if pid < 0:
		return
	var key := "villain_%d" % entry.cursor
	var ans := ex._ask(engine, entry, pid, key, "Face a villainous choice:",
		[{"value": "a", "label": str(p["a_text"]).replace("~", ex._name_of(engine, entry.source_id)), "detail": ""},
		{"value": "b", "label": str(p["b_text"]).replace("~", ex._name_of(engine, entry.source_id)), "detail": ""}])
	if ans.s == "paused":
		return
	var pick := str(ans.value) if ans.s == "picked" else "a"
	var mine := AbilityEffect.new()
	mine.kind = fx.kind
	mine.params = p.duplicate()
	mine.params["as_player" if acts else "about_player"] = pid
	var add: Array = []
	var forget: Array = []
	var its := _copies(mine, p[pick]) if not acts else AbilityExecutor.SeatEffects._for_seat(p[pick], pid)
	for f in its:
		for k in ["link", "did_link"]:
			if (f as AbilityEffect).params.has(k):
				forget.append(str((f as AbilityEffect).params[k]))
	add.append(AbilityExecutor.MoreEffects.scope(entry.targets, entry.target_slots, forget))
	add.append_array(its)
	## "If an opponent would face a villainous choice, they face that choice an additional time." (they may choose differently)
	if not bool(p.get("again", false)):
		for pair in RuleWords.standing(engine.state, "face_twice"):
			if (pair[0] as GameObject).controller_id != pid:
				mine.params["again"] = true
				add.append(mine)
	entry.effects = entry.effects.slice(0, entry.cursor + 1) + add + entry.effects.slice(entry.cursor + 1)


# --- Amounts and events -----------------------------------------------------------------------------------------------------------------

static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> int:
	var of := str(d.get("of", ""))
	if str(d["expr"]) == "VOTES":
		var tally: Dictionary = entry.ctx.get("votes", {})
		if of in ["@AGREED", "@DISAGREED"]:
			return voters(engine, entry, of.substr(1)).size()
		if str(d.get("by", "")) == "THAT":
			return ((entry.ctx.get("voted", {}) as Dictionary).get(int(entry.ctx.get("player_id", -1)), []) as Array).count(of)
		if of == "@THAT":
			return int(tally.get(TargetingManager.PLAYER_ID_BASE + int(entry.ctx.get("player_id", -1)), 0))
		if of.begins_with("@"):
			var n := 0
			for pl in engine.state.players:
				if (pl.player_id == entry.controller_id) == (of == "@YOU"):
					n += int(tally.get(TargetingManager.PLAYER_ID_BASE + pl.player_id, 0))
			return n
		if of == "":
			return _sum(tally.values())
		if not bool(d.get("lead", false)):
			return int(tally.get(of, 0))
		var most := 0
		for v in tally:
			if str(v) != of:
				most = maxi(most, int(tally[v]))
		return int(tally.get(of, 0)) - most
	var rolls: Array = entry.ctx.get("rolls", [])
	var got := int(entry.ctx.get("die_result", 0))
	match of:
		"OTHER":
			got = int(entry.ctx.get("die_other", 0))
		"TOTAL":
			got = _sum(rolls)
		"MAX":
			got = 0 if rolls.is_empty() else int(rolls.max())
		"EVEN", "ODD":
			got = rolls.filter(func(r: Variant) -> bool: return (int(r) % 2 == 0) == (of == "EVEN")).size()
		"EQ":
			got = rolls.count(int(d["v"]))
		"DIFFERENT":
			var seen := {}
			for r in rolls:
				seen[int(r)] = true
			got = seen.size()
	return got - ex._value(engine, entry, source, d.get("less", 0))


## "You face a dilemma as you choose one or more modes for a spell or ability." (a copy has its modes already)
static func faced(engine: RulesEngine, entry: StackEntry) -> void:
	for f in entry.effects:
		if (f as AbilityEffect).kind == &"MODAL" and not bool((f as AbilityEffect).params.get("random", false)):
			engine.note_fact(entry.controller_id, "dilemmas")
			RulesEngine.Events.tell(engine, "EV_DILEMMA", {"player": entry.controller_id})
			return
