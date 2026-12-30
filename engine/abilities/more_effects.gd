extends RefCounted
## Effects whose words MoreWords (engine/cards/more_words.gd) reads:
##   PICK_OBJECT {slot, query, who, optional, apart}  a permanent chosen as this happens, not a target (CR 608.2d): it goes into target slot
##               `slot` for the effects after it. `apart`: it can't be one of that many slots before it
##   TAKE_COUNTERS {n, any, up_to, name, <whose>}  counters of whatever kinds the player picks come off
##   TURN_UP {<which>}  a face-down permanent is turned face up (CR 708.7)
##   NO_LIFE_GAIN {who}  they can't gain life this turn
##   MODE_SCOPE {targets, slots, forget}  between the chosen modes of a modal spell (CardEffects._modal): the targets of the effects that follow
##   SET_DAY {to}           it becomes day or night (CR 726)
##   SWEEP {zones, who, query, keep, face_down}  exiles all (matching) cards from those zones, but for the bottom `keep` of a library
##   DO_SOME {act, zone, query, n, any, who, tapped}  a player does it to as many of their things as they like, up to n: SACRIFICE, DISCARD, TAP,
##               UNTAP, REVEAL, EXILE, HAND, BOTTOM (of the library), PLAY (onto the battlefield)
## An effect with `tally: key` keeps what it did it to; {"expr": "TALLY", "key", "query", "stat", "max"} counts it: "for each land card discarded
## this way", "their total power". {"done": <amount>, "min", "max"} is the condition ("if a creature was sacrificed this way").
## No class_name: preload it (MoreEffects).

const KINDS := ["PICK_OBJECT", "PICK_PLAYER", "FRIEND_OR_FOE", "KEEP_MANA", "TAKE_COUNTERS", "TURN_UP", "NO_LIFE_GAIN", "MODE_SCOPE", "DO_SOME", "SWEEP", "SET_DAY"]
const BAD_COUNTERS := ["-1/-1", "-0/-1", "-1/-0", "-2/-2", "-2/-1", "-0/-2", "stun", "poison", "finality"]


static func handles(kind: String) -> bool:
	return kind in KINDS


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	match str(fx.kind):
		"PICK_OBJECT":
			_pick_object(ex, engine, entry, source, fx)
		"FRIEND_OR_FOE":
			_friend_or_foe(ex, engine, entry)
		"KEEP_MANA":
			## "Until end of turn, you don't lose unspent red mana as steps and phases end." (ManaManager.on_step_end)
			for kp in ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
				engine.note_fact(int(kp), "keep_mana_" + str(fx.params.get("color", "ALL")), 1)
		"PICK_PLAYER":
			_pick_player(ex, engine, entry, source, fx)
		"TAKE_COUNTERS":
			_take_counters(ex, engine, entry, source, fx)
		"SET_DAY":
			engine.kw.make_it(str(fx.params.get("to", "day")))
		"SWEEP":
			_sweep(ex, engine, entry, source, fx)
		"DO_SOME":
			_do_some(ex, engine, entry, source, fx)
		"TURN_UP":
			for o in ex._affected(engine, entry, source, fx):
				engine.kw.turn_up_now(o as GameObject)
		"NO_LIFE_GAIN":
			for pid in ex._players_for(engine, entry, str(fx.params.get("who", "EACH_OPPONENT"))):
				engine.state.turn_marks["no_life_gain_%d" % int(pid)] = 1 << 30 if bool(fx.params.get("game", false)) else maxi(engine.state.turn_number, int(engine.state.turn_marks.get("no_life_gain_%d" % int(pid), -1)))
		"MODE_SCOPE":
			entry.targets = (fx.params["targets"] as Array).duplicate()
			entry.target_slots = (fx.params["slots"] as Array).duplicate()
			for link in fx.params.get("forget", []):
				if str(link).begins_with("tally:"):
					entry.ctx.erase("tally_" + str(link).substr(6))
					continue
				for known in [entry.choices, entry.ctx]:
					for k in (known as Dictionary).keys():
						if str(k) == str(link) or str(k).begins_with(str(link) + "_"):
							(known as Dictionary).erase(k)
			for key in ["t_seen", "t_names", "target_mvs"]:
				entry.ctx.erase(key)


static func scope(targets: Array, slots: Array, forget: Array = []) -> AbilityEffect:
	var fx := AbilityEffect.new()
	fx.kind = &"MODE_SCOPE"
	fx.params = {"targets": targets.duplicate(), "slots": slots.duplicate(), "forget": forget}
	return fx


## What set a trigger off, for a slot of its targets: OBJECT (the permanent), OTHER (the Vehicle it crewed), CARD (the card it became, or the card
## that was put there).
static func event_object(engine: RulesEngine, entry: StackEntry, which: String) -> int:
	var ids: Array = [entry.ctx.get("object_id", 0)]
	match which:
		## (what ~ chose as it entered: also once ~ itself is gone)
		"CHOSEN":
			var chooser: GameObject = engine.state.objects.get(entry.source_id)
			ids = [chooser.marks.get("chosen_object", 0) if chooser != null else 0]
			for oid in engine.state.objects:
				var was: GameObject = engine.state.objects[oid]
				if was != null and was.linked_from == entry.source_id and was.marks.has("was_chosen_object"):
					ids.append(was.marks["was_chosen_object"])
		"OTHER":
			ids = [entry.ctx.get("other_id", 0)]
		"CARD":
			ids = [entry.ctx.get("new_id", 0), entry.ctx.get("object_id", 0)]
	for id in ids:
		var o: GameObject = engine.state.objects.get(int(id))
		if o != null and (o.zone == EngineEnums.ZoneId.BATTLEFIELD) != (which == "CARD") and not (which == "CARD" and o.is_token):
			return o.object_id
	return TargetingManager.NO_TARGET


## "Those creatures": every permanent a trigger is about, each in a slot of its own from the group's first on (AbilityExecutor._repeat_for_targets).
static func fill_groups(engine: RulesEngine, entry: StackEntry) -> void:
	for i in entry.effects.size():
		var fx := entry.effects[i] as AbilityEffect
		if fx == null or str(fx.kind) != "PICK_OBJECT" or str(fx.params.get("event", "")) != "EACH":
			continue
		var slot := int(fx.params.get("slot", 0))
		while entry.targets.size() <= slot:
			entry.targets.append(TargetingManager.NO_TARGET)
		var at := slot
		for id in event_objects(engine, entry):
			if at < entry.targets.size():
				entry.targets[at] = id
			else:
				entry.targets.append(id)
			at += 1
		## (the effects belong to the card: this entry gets its own)
		var done := AbilityEffect.new()
		done.kind = &"PICK_OBJECT"
		done.params = {"slot": -1}
		entry.effects = entry.effects.duplicate()
		entry.effects[i] = done


static func event_objects(engine: RulesEngine, entry: StackEntry) -> Array:
	var out: Array = []
	for id in entry.ctx.get("object_ids", [entry.ctx.get("object_id", 0)]):
		var o: GameObject = engine.state.objects.get(int(id))
		if o != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD and not out.has(o.object_id):
			out.append(o.object_id)
	return out


## "Choose an opponent.", "Choose a player with the most life or tied for most life.": who, as the ability resolves (no target, CR 115.10a).
## The player goes in the slot, where "that player" finds them.
## "Target player's life total becomes 10.": they gain or lose the difference (CR 119.5). `who` (you), one total for all of them.
static func set_life(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var total := ex._value(engine, entry, source, fx.params.get("n", 0))
	for pid in ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
		var gap: int = total - int(engine.state.players[int(pid)].life)
		if gap > 0:
			engine.gain_life(int(pid), gap)
		elif gap < 0 and not engine.player_held(int(pid), "less life"):
			engine.state.players[int(pid)].life += gap
			engine.state.log.append(EngineEnums.EventType.LIFE_CHANGE, entry.controller_id, {to_player = int(pid), amount = -gap})
	if engine.sba != null:
		engine.sba.check(engine)


static func _pick_player(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var slot := int(fx.params.get("slot", 0))
	while entry.targets.size() <= slot:
		entry.targets.append(TargetingManager.NO_TARGET)
	entry.targets[slot] = TargetingManager.NO_TARGET
	var me := entry.controller_id
	var living := engine.state.players.filter(func(p: PlayerState) -> bool: return not p.lost)
	var most := 0
	for p in living:
		if not bool(fx.params.get("opponent", false)) or p.player_id != me:
			most = maxi(most, int(p.life))
	var taken: Array = entry.targets.slice(maxi(0, slot - int(fx.params.get("apart", 0))), slot)
	var options: Array = []
	for p in living:
		if (bool(fx.params.get("opponent", false)) or bool(fx.params.get("other", false))) and p.player_id == me:
			continue
		if bool(fx.params.get("most_life", false)) and int(p.life) < most:
			continue
		if taken.has(TargetingManager.encode_player(p.player_id)):
			continue
		if fx.params.get("cond") is Dictionary:
			var asked: Dictionary = (fx.params["cond"] as Dictionary).duplicate()
			asked["seat"] = p.player_id
			if not engine.layers.condition_about(engine.state, source, {"as_player": asked}, null, entry.ctx):
				continue
		options.append({"value": TargetingManager.encode_player(p.player_id), "label": "You" if p.player_id == me else str(p.name)})
	if options.is_empty():
		return
	var pick := int((options[0] as Dictionary).value)
	if options.size() == 1 and bool(fx.params.get("may", false)) and not bool(fx.params.get("random", false)):
		var sure := ex._ask(engine, entry, me, "pick_player_%d_%d" % [entry.cursor, slot], "%s: choose a player, or nobody." % (ex._name_of(engine, entry.source_id)), options, true)
		if sure.s in ["paused", "declined"]:
			return
	if bool(fx.params.get("random", false)):
		var link := "random_player_%d" % entry.cursor
		if not entry.ctx.has(link):
			entry.ctx[link] = int((options[engine.state.rng.randi_range(0, options.size() - 1)] as Dictionary).value)
		pick = int(entry.ctx[link])
		_say(engine, me, "Chosen at random: %s." % engine.state.players[TargetingManager.decode_player(pick)].name)
	elif options.size() > 1:
		var mine: Array = []
		for i in range(entry.cursor + 1, entry.effects.size()):
			var f := entry.effects[i] as AbilityEffect
			if f != null and (int(f.params.get("target", -1)) == slot or JSON.stringify(f.params).contains("TARGET_%d" % slot)):
				mine.append(f)
		if TargetingManager.effects_hostile(mine):
			for o in options:
				if int((o as Dictionary).value) != TargetingManager.encode_player(me):
					pick = int((o as Dictionary).value)
		else:
			for o in options:
				if int((o as Dictionary).value) == TargetingManager.encode_player(me):
					pick = int((o as Dictionary).value)
		var ans := ex._ask(engine, entry, me, "pick_player_%d_%d" % [entry.cursor, slot], "%s: choose a player." % (ex._name_of(engine, entry.source_id)), options, bool(fx.params.get("may", false)))
		if ans.s in ["paused", "declined"]:
			return
		if ans.s == "picked":
			pick = int(ans.value)
	entry.targets[slot] = pick
	## (kept on ~ for the ability it sets off: "When you do, ~ fights another target creature that player controls")
	if bool(fx.params.get("keep", false)) and source != null:
		source.chosen_player = TargetingManager.decode_player(pick)


## "For each player, choose friend or foe." You choose for everyone, yourself too; "each friend" and "each foe" are FRIENDS and FOES.
static func _friend_or_foe(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> void:
	var friends: Array = []
	for p in engine.state.players:
		if p.lost:
			continue
		var kind := "FRIEND" if p.player_id == entry.controller_id else "FOE"
		var ans := ex._ask(engine, entry, entry.controller_id, "friend_or_foe_%d_%d" % [entry.cursor, p.player_id],
			"Is %s a friend or a foe?" % ("you (yourself)" if p.player_id == entry.controller_id else str(p.name)),
			[{"value": 1 if kind == "FRIEND" else 2, "label": kind.capitalize()}, {"value": 2 if kind == "FRIEND" else 1, "label": "Foe" if kind == "FRIEND" else "Friend"}])
		if ans.s == "paused":
			return
		if ans.s == "picked":
			kind = "FRIEND" if int(ans.value) == 1 else "FOE"
		if kind == "FRIEND":
			friends.append(p.player_id)
	entry.ctx["friends"] = friends


static func _say(engine: RulesEngine, pid: int, text: String) -> void:
	engine.state.log.append(EngineEnums.EventType.NOTE, pid, {text = text})


static func _pick_object(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var slot := int(fx.params.get("slot", 0))
	if slot < 0:
		return
	var seats: Array = ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER")))
	if seats.is_empty():
		return
	var pid := int(seats[0])
	while entry.targets.size() <= slot:
		entry.targets.append(TargetingManager.NO_TARGET)
	entry.targets[slot] = TargetingManager.NO_TARGET
	if fx.params.has("event"):
		entry.targets[slot] = event_object(engine, entry, str(fx.params["event"]))
		for seen in ["t_seen", "t_names"]:
			if entry.ctx.get(seen) is Dictionary:
				(entry.ctx[seen] as Dictionary).erase(slot)
		return
	var taken: Array = entry.targets.slice(maxi(0, slot - int(fx.params.get("apart", 0))), slot)
	var options: Array = []
	var best := 0
	var best_score := -1000000
	var mine: Array = []
	for i in range(entry.cursor + 1, entry.effects.size()):
		var f := entry.effects[i] as AbilityEffect
		if f != null and str(f.kind) != "MODE_SCOPE" and int(f.params.get("target", -1)) == slot:
			mine.append(f)
	## ("Choose a creature. ... each become a copy of that creature": the bot takes the best one around)
	var model: bool = entry.effects.slice(entry.cursor + 1).any(func(f: Variant) -> bool:
		return f is AbilityEffect and str((f as AbilityEffect).kind) == "COPY_PERMANENT" and (f as AbilityEffect).params.get("of") is int and int((f as AbilityEffect).params["of"]) == slot)
	var hostile := TargetingManager.slot_hostile({"query": fx.params.get("query", {})}, TargetingManager.effects_hostile(mine) if not mine.is_empty() else false)
	for o in ex._each(engine, entry, source, fx.params.get("query", {})):
		var oid := (o as GameObject).object_id
		if taken.has(oid):
			continue
		options.append(ex._card_option(engine, oid))
		var score := TargetingManager.auto_score(engine, oid, pid, hostile)
		if model:
			score = RulesEngine.mana_value(o as GameObject) + engine.power_of(o as GameObject)
		if score > best_score:
			best_score = score
			best = oid
	if options.is_empty():
		return
	## "a creature an opponent controls chosen at random"
	if bool(fx.params.get("random", false)):
		engine.state.rng.shuffle(options)
		entry.targets[slot] = int((options[0] as Dictionary)["value"])
		return
	var may := bool(fx.params.get("optional", false))
	var ans := ex._ask(engine, entry, pid, "pick_%d_%d" % [entry.cursor, slot], "%s: choose a permanent%s." % [ex._name_of(engine, entry.source_id), " (or none)" if may else ""], options, may)
	if ans.s == "paused" or ans.s == "declined":
		return
	if ans.s != "picked" and may and best_score < 0:
		return
	entry.targets[slot] = int(ans.value) if ans.s == "picked" else best
	for key in ["t_seen", "t_names"]:
		if entry.ctx.get(key) is Dictionary:
			(entry.ctx[key] as Dictionary).erase(slot)


## "Remove up to three counters from target permanent.": first every question (how many of which kind), then all of them at once.
static func _take_counters(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var up_to := bool(fx.params.get("up_to", false))
	var plan: Array = []
	## `move_to`: they go onto that one instead (CR 122.5). When they can't be put there, none is taken off either.
	var onto: GameObject = null
	entry.ctx["counters_removed"] = 0
	if fx.params.has("move_to"):
		var there_too := AbilityEffect.new()
		there_too.kind = fx.kind
		there_too.params = fx.params["move_to"]
		var ends := ex._affected(engine, entry, source, there_too)
		if ends.size() != 1:
			return
		onto = ends[0]
	for raw in ex._affected(engine, entry, source, fx):
		var o: GameObject = raw
		if o == onto:
			continue
		var kinds: Array = []
		for k in o.counters:
			if int(o.counters[k]) > 0 and str(fx.params.get("name", str(k))) == str(k) and (onto == null or not engine.counters_prevented(onto, str(k))):
				kinds.append(str(k))
		## ("a counter of each kind not on ~")
		if bool(fx.params.get("new_kinds", false)):
			for kn in kinds:
				if onto != null and int(onto.counters.get(kn, 0)) <= 0:
					plan.append([o, str(kn), 1])
			continue
		if bool(fx.params.get("all", false)):
			for ka in kinds:
				plan.append([o, str(ka), int(o.counters[ka])])
			continue
		var there := 0
		for k1 in kinds:
			there += int(o.counters[k1])
		var left := there if bool(fx.params.get("any", false)) else mini(there, ex._value(engine, entry, source, fx.params.get("n", 1)))
		var after := there
		for k2 in kinds:
			var have := int(o.counters[k2])
			after -= have
			var hi := mini(have, left)
			var lo := 0 if up_to else maxi(0, left - after)
			## ("one or more")
			if bool(fx.params.get("some", false)) and plan.is_empty() and after <= 0:
				lo = mini(1, hi)
			var bad := str(k2) in BAD_COUNTERS
			var n := hi if (o.controller_id == pid) == bad else lo
			if onto != null and up_to:
				n = hi if (o.controller_id != pid and onto.controller_id == pid and not bad) or (o.controller_id == pid and onto.controller_id != pid and bad) else lo
			if hi > lo:
				var options: Array = []
				for i in range(hi, lo - 1, -1):
					options.append({"value": i, "label": str(i), "detail": "%d %s counter%s" % [i, k2, "" if i == 1 else "s"]})
				var ans := ex._ask(engine, entry, pid, "tc_%d_%d_%s" % [entry.cursor, o.object_id, k2],
					("How many %s counters do you remove from %s? (it has %d)" % [k2, ex._name_of(engine, o.object_id), have]) if onto == null \
						else "How many %s counters do you move from %s onto %s? (it has %d)" % [k2, ex._name_of(engine, o.object_id), ex._name_of(engine, onto.object_id), have], options)
				if ans.s == "paused":
					return
				if ans.s == "picked":
					n = int(ans.value)
			if n > 0:
				plan.append([o, str(k2), n])
				left -= n
	var gone := 0
	for row in plan:
		var c := row[0] as GameObject
		c.counters[row[1]] = int(c.counters[row[1]]) - int(row[2])
		if int(c.counters[row[1]]) <= 0:
			c.counters.erase(row[1])
		gone += int(row[2])
	if onto != null:
		var came := {}
		for put in plan:
			came[put[1]] = int(came.get(put[1], 0)) + int(put[2])
		for kind in came:
			engine.add_counters(onto, str(kind), int(came[kind]))
	entry.ctx["counters_removed"] = gone


# --- Doing something to any number of things --------------------------------------------------------------

const ASK_WORDS := {"SACRIFICE": "sacrifice", "DISCARD": "discard", "TAP": "tap", "UNTAP": "untap", "REVEAL": "reveal", "EXILE": "exile", "HAND": "return to hand",
	"BOTTOM": "put on the bottom of your library", "PLAY": "put onto the battlefield"}


static func _do_some(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var act := str(fx.params.get("act", ""))
	var q: Dictionary = AbilityExecutor.settled_query(entry, fx.params.get("query", {}))
	var zone_id := Query._zone_id(str(fx.params.get("zone", "BATTLEFIELD")))
	if bool(fx.params.get("until_leaves", false)) and (source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD):
		return
	var most := 100000 if bool(fx.params.get("any", false)) else maxi(0, ex._value(engine, entry, source, fx.params.get("n", 1)))
	## ("a card with that name": the name just chosen)
	var by := ex._ref(entry, source)
	var plan: Array = []
	for raw in ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
		var pid := int(raw)
		var there: Array = []
		if zone_id == EngineEnums.ZoneId.BATTLEFIELD:
			there = ex._each(engine, entry, source, q)
			if act == "SACRIFICE":
				there = there.filter(func(o: GameObject) -> bool: return o.controller_id == pid and engine.can_be_sacrificed(o))
			## ("that player chooses a permanent for each card in their graveyard": any player's)
			elif pid != entry.controller_id and not bool(fx.params.get("any_seat", false)):
				there = ex._permanents_of(engine, pid, "").filter(func(o: GameObject) -> bool: return Query._matches(o, o, q))
		else:
			var z: Zone = engine.state.zones.get_zone(zone_id, pid)
			for oid in (z.object_ids if z != null else []):
				var c: GameObject = engine.state.objects.get(oid)
				if c != null and Query._matches(c, by if by != null else c, q):
					there.append(c)
		## ("any number of permanent cards with different names")
		var unlike := str(fx.params.get("unlike", "")) == "name"
		## ("any number of cards with different mana values": which one of each is the player's choice)
		var by_mv := str(fx.params.get("unlike", "")) in ["mv", "power"]
		## ("creatures with different powers")
		var stat := (func(o: GameObject) -> int: return engine.power_of(o)) if str(fx.params.get("unlike", "")) == "power" else (func(o: GameObject) -> int: return RulesEngine.mana_value(o))
		if by_mv:
			var values := {}
			for o in there:
				values[int(stat.call(o))] = true
			most = values.size()
			there.sort_custom(func(a: GameObject, b: GameObject) -> bool: return int(stat.call(a)) < int(stat.call(b)))
			if not engine.interactive_seats.has(pid):
				var had := {}
				if act == "PICK":
					there = there.filter(func(o: GameObject) -> bool: return o.controller_id == pid)
				there = there.filter(func(o: GameObject) -> bool:
					var fresh := not had.has(int(stat.call(o)))
					had[int(stat.call(o))] = true
					return fresh)
		if unlike:
			var named := {}
			there = there.filter(func(o: GameObject) -> bool:
				var its := (o.definition as CardDefinition).name if o.definition is CardDefinition else ""
				var new_one := not named.has(its)
				named[its] = true
				return new_one)
		var picked: Array = []
		## ("exile a creature card from each graveyard": you choose, from everyone's)
		var asked := entry.controller_id if str(fx.params.get("asks", "")) == "YOU" else pid
		## ("return a nonland card of an opponent's choice from your graveyard to your hand")
		var foes := str(fx.params.get("asks", "")) == "FOE"
		if foes:
			asked = maxi(0, engine.next_opponent(entry.controller_id))
		## ("defending player chooses a nonland card in your graveyard")
		if str(fx.params.get("asks", "")) == "DEFENDER":
			foes = true
			var at := ex._players_for(engine, entry, "DEFENDER")
			asked = int(at[0]) if not at.is_empty() else maxi(0, engine.next_opponent(entry.controller_id))
		## ("tap all creatures that blocked ~", "untap them": there's nothing to choose)
		if bool(fx.params.get("any", false)) and bool(fx.params.get("must", false)):
			picked = there.map(func(o: GameObject) -> int: return o.object_id)
		elif engine.interactive_seats.has(asked):
			while picked.size() < mini(most, there.size()):
				var options: Array = []
				for o in there:
					if not picked.has((o as GameObject).object_id) and not (by_mv and picked.any(func(i: Variant) -> bool:
							return int(stat.call(engine.state.objects[int(i)])) == int(stat.call(o)))):
						options.append(ex._card_option(engine, (o as GameObject).object_id))
				if options.is_empty():
					break
				if picked.is_empty() and options.size() > 1 and options.size() <= most and not by_mv:
					options.push_front({"value": -7, "label": "All %d of them" % options.size(), "detail": "%s every one listed here" % str(ASK_WORDS.get(act, act)).capitalize()})
				var limit := "any number" if most > there.size() else "up to %d" % most
				var must := bool(fx.params.get("must", false))
				var ans := ex._ask(engine, entry, asked, "some_%d_%d_%d" % [entry.cursor, pid, picked.size()], "Choose %s to %s%s." % [limit if not must else "one", str(ASK_WORDS.get(act, act)),
					"" if must else (", or stop here (%d chosen)" % picked.size() if not picked.is_empty() else ", or none")], options, not must)
				if ans.s == "paused":
					return
				if ans.s != "picked":
					break
				if int(ans.value) == -7:
					picked = there.map(func(o: GameObject) -> int: return o.object_id)
					break
				picked.append(int(ans.value))
		## (what the bot gladly does: "chooses up to two permanents they control and returns them", with everything about to be destroyed)
		elif bool(fx.params.get("bot", false)):
			there.sort_custom(func(a: GameObject, b: GameObject) -> bool: return RulesEngine.mana_value(a) > RulesEngine.mana_value(b))
			for o in there.slice(0, most):
				picked.append((o as GameObject).object_id)
		elif foes or bool(fx.params.get("mine", false)):
			there.sort_custom(func(a: GameObject, b: GameObject) -> bool: return RulesEngine.mana_value(a) < RulesEngine.mana_value(b))
			for o in there.slice(0, most):
				picked.append((o as GameObject).object_id)
		elif bool(fx.params.get("must", false)) and act in ["HAND", "PLAY", "EXILE", "SACRIFICE", "DESTROY", "TAP", "PICK", "DISCARD"] and asked == pid:
			for o in there.slice(0, most):
				picked.append((o as GameObject).object_id)
		elif asked != pid or (fx.params.has("asks") and act == "EXILE"):
			there.sort_custom(func(a: GameObject, b: GameObject) -> bool: return RulesEngine.mana_value(a) > RulesEngine.mana_value(b))
			for o in there.slice(0, most):
				picked.append((o as GameObject).object_id)
		elif act in ["UNTAP", "REVEAL", "PLAY"] or (act == "HAND" and zone_id == EngineEnums.ZoneId.GRAVEYARD) or (act == "PICK" and by_mv):
			## (the bot does what can only help; the rest it leaves alone)
			for o in there:
				if picked.size() < most and (act != "UNTAP" or ((o as GameObject).tapped and (o as GameObject).controller_id == pid)):
					picked.append((o as GameObject).object_id)
		plan.append([pid, picked])
	var did: Array = []
	for row in plan:
		for id in row[1]:
			var was: GameObject = engine.state.objects.get(int(id))
			if was == null:
				continue
			did.append(was)
			match act:
				"SACRIFICE":
					engine.state.zones.sacrifice(int(id))
				"DISCARD":
					engine.discard_card(int(row[0]), int(id))
				"DESTROY":
					engine.destroy_permanent(was)
				"TAP":
					was.tapped = true
				"UNTAP":
					engine.untap(was)
				"PHASE_OUT":
					var gone := AbilityEffect.new()
					gone.kind = &"PHASE_OUT"
					gone.params = {"each": {"ids": [int(id)]}}
					ex._apply(engine, entry, source, gone)
				"EXILE":
					var away: GameObject = engine.state.zones.move(int(id), EngineEnums.ZoneId.EXILE, was.owner_id)
					## ("until ~ leaves the battlefield")
					if away != null and bool(fx.params.get("until_leaves", false)):
						(engine.state.exile_links.get_or_add(source.object_id, []) as Array).append(away.object_id)
				"HAND":
					engine.state.zones.move(int(id), EngineEnums.ZoneId.HAND, was.owner_id)
				"BOTTOM":
					engine.put_library_bottom(int(id), was.owner_id)
				"SHUFFLE":
					engine.state.zones.move(int(id), EngineEnums.ZoneId.LIBRARY, was.owner_id)
				"PLAY":
					var here: GameObject = engine.state.zones.move(int(id), EngineEnums.ZoneId.BATTLEFIELD, entry.controller_id if bool(fx.params.get("mine", false)) else int(row[0]))
					if here != null and bool(fx.params.get("tapped", false)):
						engine.land_tapped(here)
	if act == "REVEAL" and not did.is_empty():
		engine.state.log.append(EngineEnums.EventType.NOTE, entry.controller_id, {text = "%s reveals %s." % [str(engine.state.players[int(plan[0][0])].name),
			", ".join(PackedStringArray(did.map(func(o: GameObject) -> String: return (o.definition as CardDefinition).name)))]})
	if act == "SHUFFLE":
		for row in plan:
			if not (row[1] as Array).is_empty():
				engine.shuffle_library(int(row[0]))
	entry.ctx["did_some"] = did.size()
	## ("Those creatures gain ...", "You may cast a spell from among them ...")
	if act in ["PICK", "TAP", "UNTAP"]:
		entry.ctx["picked_ids"] = did.map(func(o: GameObject) -> int: return o.object_id)
	## ("... the number of cards they discarded this way": each player's own)
	if bool(fx.params.get("seat_did", false)):
		var each_did := {}
		for row in plan:
			each_did[int(row[0])] = (row[1] as Array).size()
		entry.ctx["seat_did"] = each_did
	## ("you may tap X untapped Myr you control. If you do, ... +X/+0")
	if bool(fx.params.get("counts", false)):
		entry.ctx["picked_number"] = did.size()
	if fx.params.has("tally") and act in ["TAP", "UNTAP", "REVEAL", "PICK"]:
		(entry.ctx.get_or_add("tally_" + str(fx.params["tally"]), []) as Array).append_array(did)


static func _sweep(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var q: Dictionary = AbilityExecutor.settled_query(entry, fx.params.get("query", {}))
	## ("all other cards from graveyards with the same name as that card": the name, before that card is gone too)
	if q.has("same_name_as"):
		q = q.duplicate()
		q["name"] = AbilityExecutor.SearchEffects._name_meant(engine, entry, source, str(q["same_name_as"]))
		q.erase("same_name_as")
		if str(q["name"]) == "":
			return
	for raw in ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
		for zname in fx.params.get("zones", []):
			var z: Zone = engine.state.zones.get_zone(Query._zone_id(str(zname)), int(raw))
			if z == null:
				continue
			var ids: Array = z.object_ids.duplicate()
			ids = ids.slice(0, maxi(0, ids.size() - int(fx.params.get("keep", 0))))
			for id in ids:
				var o: GameObject = engine.state.objects.get(int(id))
				if o == null or not (q.is_empty() or Query._matches(o, source if source != null else o, q)):
					continue
				var gone: GameObject = engine.state.zones.move(int(id), EngineEnums.ZoneId.EXILE, int(raw))
				if gone != null and bool(fx.params.get("face_down", false)):
					gone.face_down = true


# --- What an effect did things to -------------------------------------------------------------------------

static func tally_from(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var at := "tally_at_%d" % entry.cursor
	if (fx.params.has("tally") or fx.params.has("hurt")) and not entry.ctx.has(at):
		entry.ctx[at] = engine.state.log.seq()


## After the effect: everything it moved, as it was (CR 608.2h).
static func tally_up(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	if not fx.params.has("tally"):
		return
	var key := "tally_" + str(fx.params["tally"])
	(entry.ctx.get_or_add(key, []) as Array).append_array(moved(engine, int(entry.ctx.get("tally_at_%d" % entry.cursor, engine.state.log.seq()))))


## Everything that changed zones since then: a permanent as it last was, any other card as it is now.
static func moved(engine: RulesEngine, since: int) -> Array:
	var got: Array = []
	for raw in engine.state.log.since(since):
		var ev := raw as GameEvent
		if ev.type != EngineEnums.EventType.ZONE_CHANGE or int(ev.payload.get("from_id", 0)) == 0:
			continue
		var now: GameObject = engine.state.objects.get(int(ev.payload.get("to_id", 0)))
		if int(ev.payload.get("from_zone", -1)) != EngineEnums.ZoneId.BATTLEFIELD:
			if now != null:
				got.append(now)
			continue
		var was := TriggerManager.ghost_of(ev.payload, now)
		if was != null:
			was.marks["to_zone"] = int(ev.payload.get("to_zone", -1))
			got.append(was)
	return got


static func tally_value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> int:
	var q: Dictionary = AbilityExecutor.PlayEffects._settled(ex, engine, entry, source, d.get("query", {}))
	var out := 0
	var kinds := {}
	var alike := {}
	for raw in entry.ctx.get("tally_" + str(d.get("key", "")), []):
		var o := raw as GameObject
		if not q.is_empty() and not Query._matches(o, source if source != null else o, q):
			continue
		if bool(d.get("mine", false)) and (o.controller_id if o.marks.has("lki_power") or o.zone == EngineEnums.ZoneId.BATTLEFIELD else o.owner_id) != entry.controller_id:
			continue
		if bool(d.get("died", false)) and int(o.marks.get("to_zone", EngineEnums.ZoneId.GRAVEYARD)) != EngineEnums.ZoneId.GRAVEYARD:
			continue
		var n := 1
		match str(d.get("stat", "count")):
			"power":
				n = int(o.marks["lki_power"]) if o.marks.has("lki_power") else engine.power_of(o)
			"toughness":
				n = int(o.marks["lki_toughness"]) if o.marks.has("lki_toughness") else engine.toughness_of(o)
			"mana value":
				n = (o.definition as CardDefinition).cmc if o.definition is CardDefinition else 0
			"types":
				for t in ["Artifact", "Battle", "Creature", "Enchantment", "Instant", "Kindred", "Land", "Planeswalker", "Sorcery"]:
					if o.definition is CardDefinition and (o.definition as CardDefinition).type_line.contains(t):
						kinds[t] = true
				continue
			"same color", "same card type":
				## (how many have the most common one)
				var shared: Array = []
				if str(d["stat"]) == "same color":
					shared = Array(o.definition.colors) if o.definition is CardDefinition else []
				else:
					shared = ["Artifact", "Battle", "Creature", "Enchantment", "Instant", "Kindred", "Land", "Planeswalker", "Sorcery"].filter(func(w: String) -> bool:
						return o.definition is CardDefinition and (o.definition as CardDefinition).type_line.contains(w))
				for one in shared:
					alike[one] = int(alike.get(one, 0)) + 1
				continue
		out = maxi(out, n) if bool(d.get("max", false)) else out + n
	if str(d.get("stat", "")).begins_with("same "):
		return int(alike.values().max()) if not alike.is_empty() else 0
	return kinds.size() if str(d.get("stat", "")) == "types" else out
