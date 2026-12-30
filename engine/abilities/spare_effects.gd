extends RefCounted
## What SpareWords (engine/cards/spare_words.gd) reads into effects of its own:
##   TIME_COUNTERS {target | all, n, remove}   time counters on a permanent or a suspended card (CR 702.62): with the last one gone, the card is played
##   SPIN_COUNTER {target, name, may}          one counter of a kind it has comes off, or another one is put on
##   LOSE_COUNTERS {who, name}                 a player loses their counters (poison, rad, energy, experience); how many: COUNTERS_REMOVED
##   DOUBLE_PLAYER_COUNTERS {who}
##   INTO_LIBRARY {target, from_top}           into its owner's library, that many from the top
##   MOVE_EXILED {target, to}                  a targeted card in exile: HAND, GRAVEYARD or BOTTOM (of the library)
##   LOSE_AT_LIFE {life}                       each player with exactly that much life loses the game
##   LOSE_THIRD {who}                          a third of their life, rounded up
##   DRAW_DISCARD {draw, n}                    draw, then discard some of the cards drawn
##   DISCARD_DOWN {who, keep}                  they choose the cards to keep and discard the rest
##   FACE_DOWN {target | self | attached | each, as}   a permanent is turned face down (CR 708.2b); `as`: what it looks like, {type_line, p, t}
##   TAP_SWAP {query}                          the tapped ones untap and the untapped ones tap, all at once
##   GY_TOP_UNDER {}                           the top card of your graveyard goes to the bottom of your library
##   PUT_TOP_DOWN {who, n}                     the top cards of a library enter under your control (face down: `enters_down`)
##   SPELL_GAINS {keywords}                    the spell the trigger is about has lifelink or deathtouch while it resolves
##   SWAP_LIFE_STAT {who, stat}                a life total and ~'s power or toughness are exchanged (CR 701.12g)
##   COUNTER_KIN {target}                      the spell is countered if it shares a color with a creature you control
##   NAMED_TOKENS {name, n}                    tokens that are the card with that name
##   SUSPEND_PLAY {id}                         a suspended card with no time counters left is played (CR 702.62a)
## No class_name: preload it (SpareEffects).

const KINDS := ["TIME_COUNTERS", "SPIN_COUNTER", "LOSE_COUNTERS", "DOUBLE_PLAYER_COUNTERS", "INTO_LIBRARY", "MOVE_EXILED", "LOSE_AT_LIFE", "LOSE_THIRD", "DRAW_DISCARD",
	"DISCARD_DOWN", "TAP_SWAP", "GY_TOP_UNDER", "PUT_TOP_DOWN", "FACE_DOWN", "SPELL_GAINS", "SWAP_LIFE_STAT", "COUNTER_KIN", "NAMED_TOKENS", "SUSPEND_PLAY"]
const ON_PLAYERS := ["poison", "rad", "energy", "experience"]


static func handles(kind: String) -> bool:
	return KINDS.has(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p: Dictionary = fx.params
	match str(fx.kind):
		"TIME_COUNTERS":
			var n := ex._value(engine, entry, source, p.get("n", 1))
			for o in _timed(engine, entry, p):
				tick(ex, engine, o, -n if bool(p.get("remove", false)) else n)
		"SPIN_COUNTER":
			_spin(ex, engine, entry, p)
		"LOSE_COUNTERS":
			var gone := 0
			for pid in ex._players_for(engine, entry, str(p["who"])):
				for kind in ([str(p["name"])] if str(p.get("name", "")) != "" else ON_PLAYERS):
					gone += int(engine.state.players[int(pid)].get(kind))
					engine.state.players[int(pid)].set(kind, 0)
			entry.ctx["counters_removed"] = gone
		"DOUBLE_PLAYER_COUNTERS":
			for pid in ex._players_for(engine, entry, str(p["who"])):
				for kind in ON_PLAYERS:
					var had := int(engine.state.players[int(pid)].get(kind))
					if had > 0:
						engine.state.players[int(pid)].set(kind, had * 2)
			engine.sba.check(engine)
		"INTO_LIBRARY":
			var card: GameObject = engine.state.objects.get(AbilityExecutor.AttachEffects.host_of(entry, source)) if bool(p.get("attached", false)) else _aim(engine, entry, p)
			if card != null and card.zone == EngineEnums.ZoneId.BATTLEFIELD:
				var pid := card.owner_id
				var now: GameObject = engine.state.zones.move(card.object_id, EngineEnums.ZoneId.LIBRARY, pid)
				var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
				if now != null and lib != null and lib.object_ids.has(now.object_id):
					lib.object_ids.erase(now.object_id)
					lib.object_ids.insert(mini(maxi(0, int(p.get("from_top", 1)) - 1), lib.object_ids.size()), now.object_id)
		"MOVE_EXILED":
			var out := _aim(engine, entry, p)
			if out != null and out.zone == EngineEnums.ZoneId.EXILE:
				match str(p["to"]):
					"HAND":
						engine.state.zones.move(out.object_id, EngineEnums.ZoneId.HAND, out.owner_id)
					"GRAVEYARD":
						engine.state.zones.move(out.object_id, EngineEnums.ZoneId.GRAVEYARD, out.owner_id)
					_:
						engine.put_library_bottom(out.object_id, out.owner_id)
		"LOSE_AT_LIFE":
			for seat in engine.state.players:
				if not seat.lost and int(seat.life) == int(p["life"]) and not engine.sba._cant_lose(engine.state, seat):
					engine.sba.lose(engine.state, seat)
			engine.sba.check(engine)
		"LOSE_THIRD":
			for pid in ex._players_for(engine, entry, str(p["who"])):
				_do(ex, engine, entry, source, "LOSE_LIFE", {"n": ceili(maxi(0, engine.state.players[int(pid)].life) / 3.0), "who": "PID_%d" % int(pid)})
		"DRAW_DISCARD":
			_draw_discard(ex, engine, entry, p)
		"DISCARD_DOWN":
			_discard_down(ex, engine, entry, source, p)
		"FACE_DOWN":
			for o in ex._affected(engine, entry, source, fx):
				turn_down(engine, o, p.get("as", {}))
		"TAP_SWAP":
			var were: Array = ex._each(engine, entry, source, p["query"]).map(func(o: GameObject) -> Array: return [o, o.tapped])
			for pair in were:
				if bool(pair[1]):
					engine.untap(pair[0])
				else:
					(pair[0] as GameObject).tapped = true
		"GY_TOP_UNDER":
			var yard: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, entry.controller_id)
			if yard != null and not yard.object_ids.is_empty():
				engine.put_library_bottom(int(yard.object_ids[0]), entry.controller_id)
		"PUT_TOP_DOWN":
			for pid in ex._players_for(engine, entry, str(p.get("who", "CONTROLLER"))):
				var deck: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, int(pid))
				for id in (deck.object_ids.slice(0, ex._value(engine, entry, source, p.get("n", 1))) if deck != null else []):
					var in_play: GameObject = engine.state.zones.move(int(id), EngineEnums.ZoneId.BATTLEFIELD, entry.controller_id)
					if in_play != null:
						in_play.summoned_this_turn = true
						entry.ctx["last_moved"] = in_play.object_id
		"SPELL_GAINS":
			var spell: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			if spell != null and spell.zone == EngineEnums.ZoneId.STACK:
				spell.marks["stack_kw"] = (spell.marks.get("stack_kw", []) as Array) + (p["keywords"] as Array)
		"SWAP_LIFE_STAT":
			_swap(ex, engine, entry, source, p)
		"COUNTER_KIN":
			var aimed: GameObject = null
			for e in (engine.state.stack as MagicStack).entries:
				if (e as StackEntry).stack_id == int(entry.targets[int(p["target"])]):
					aimed = engine.state.objects.get((e as StackEntry).object_id)
			var hues := {}
			for mine in ex._each(engine, entry, source, {"type": "creature", "controller": "SOURCE_CONTROLLER"}):
				for c in (mine as GameObject).colors_now():
					hues[str(c)] = true
			if aimed != null and Array(aimed.colors_now()).any(func(c: Variant) -> bool: return hues.has(str(c))):
				_do(ex, engine, entry, source, "COUNTER_SPELL", {"target": int(p["target"])})
		"NAMED_TOKENS":
			var def: CardDefinition = engine.cards.definition_for(str(p["name"])) if engine.cards != null else null
			if def != null:
				for i in int(p["n"]):
					var made: GameObject = engine.state.zones.create(entry.controller_id, EngineEnums.ZoneId.BATTLEFIELD, {definition = def, is_token = true, controller_id = entry.controller_id})
					if made != null:
						made.summoned_this_turn = true
						entry.ctx["created_ids"] = (entry.ctx.get("created_ids", []) as Array) + [made.object_id]
						engine.state.log.append(EngineEnums.EventType.ZONE_CHANGE, entry.controller_id, {from_id = 0, to_id = made.object_id,
							from_zone = -1, to_zone = EngineEnums.ZoneId.BATTLEFIELD, linked_from = 0})
		"SUSPEND_PLAY":
			var due: GameObject = engine.state.objects.get(int(p["id"]))
			if due != null and due.zone == EngineEnums.ZoneId.EXILE:
				engine.kw.cast_now(entry.controller_id, due.object_id, {"mode": "suspend"}, true)


static func _do(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, kind: String, params: Dictionary) -> void:
	var one := AbilityEffect.new()
	one.kind = StringName(kind)
	one.params = params
	ex._apply(engine, entry, source, one)


static func _aim(engine: RulesEngine, entry: StackEntry, p: Dictionary) -> GameObject:
	var at := int(p.get("target", 0))
	return engine.state.objects.get(int(entry.targets[at])) if at >= 0 and at < entry.targets.size() else null


# --- Time counters ----------------------------------------------------------------------------------------------------------------------------

## A card in exile with suspend and a time counter on it (CR 702.62b).
static func suspended(o: GameObject) -> bool:
	return o != null and o.zone == EngineEnums.ZoneId.EXILE and o.cast_mode == "suspend" and int(o.counters.get("time", 0)) > 0


static func all_suspended(engine: RulesEngine) -> Array:
	var out: Array = []
	for pid in engine.state.players.size():
		for oid in (engine.state.zones.get_zone(EngineEnums.ZoneId.EXILE, pid) as Zone).object_ids:
			if suspended(engine.state.objects.get(oid)):
				out.append(engine.state.objects[oid])
	return out


static func _timed(engine: RulesEngine, entry: StackEntry, p: Dictionary) -> Array:
	if not bool(p.get("all", false)):
		var one: GameObject = engine.state.objects.get(entry.source_id) if bool(p.get("self", false)) else _aim(engine, entry, p)
		return [one] if one != null and (one.zone == EngineEnums.ZoneId.BATTLEFIELD or suspended(one)) else []
	var out := all_suspended(engine)
	for oid in (engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) as Zone).object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o != null and int(o.counters.get("time", 0)) > 0:
			out.append(o)
	return out


## `by` time counters more (or fewer) on a permanent or a suspended card. When the last one leaves a suspended card, its owner plays it without
## paying its mana cost, whatever took the counter off (CR 702.62a).
static func tick(ex: AbilityExecutor, engine: RulesEngine, o: GameObject, by: int) -> void:
	var was := int(o.counters.get("time", 0))
	if by > 0 and o.zone == EngineEnums.ZoneId.BATTLEFIELD:
		ex.put_counters_on(engine, o, "time", by)
		return
	var left := maxi(0, was + by)
	if left > 0:
		o.counters["time"] = left
		return
	o.counters.erase("time")
	if was > 0 and o.zone == EngineEnums.ZoneId.EXILE and o.cast_mode == "suspend":
		var play := AbilityEffect.new()
		play.kind = &"SUSPEND_PLAY"
		play.params = {"id": o.object_id}
		engine.put_synthetic(null, o.owner_id, [play], {}, o.object_id)


static func _spin(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	var o := _aim(engine, entry, p)
	if o == null:
		return
	var options: Array = []
	var mine := o.controller_id == entry.controller_id
	for k in o.counters:
		if int(o.counters[k]) > 0 and str(p.get("name", str(k))) == str(k):
			options.append({"value": "-" + str(k), "label": "Remove a %s counter" % str(k)})
			options.append({"value": "+" + str(k), "label": "Put another %s counter" % str(k)})
	if options.is_empty():
		return
	var ans: Dictionary = ex._ask(engine, entry, entry.controller_id, "spin_%d" % entry.cursor, "%s: which counter?" % ex._name_of(engine, o.object_id), options, bool(p.get("may", false)))
	if str(ans["s"]) == "paused" or str(ans["s"]) == "declined":
		return
	var said := str(ans["value"]) if str(ans["s"]) == "picked" else ""
	if said == "":
		## (the rival: its own suspended cards sooner, good counters up and bad ones down on its own side, the other way round on the other)
		var kind := str((options[0] as Dictionary)["value"]).substr(1)
		var good := not (kind == "time" or kind.begins_with("-") or kind in ["stun", "doom", "fuse", "bounty"])
		said = ("+" if good == mine else "-") + kind
	var name := said.substr(1)
	if name == "time":
		tick(ex, engine, o, -1 if said.begins_with("-") else 1)
	elif said.begins_with("+"):
		ex.put_counters_on(engine, o, name, 1)
	else:
		o.counters[name] = int(o.counters.get(name, 0)) - 1
		if int(o.counters[name]) <= 0:
			o.counters.erase(name)
	engine.sba.check(engine)


# --- Hands ------------------------------------------------------------------------------------------------------------------------------------

static func _hand(engine: RulesEngine, pid: int) -> Array:
	return (engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid) as Zone).object_ids.duplicate()


## "Draw three cards, then discard one of them.": only the cards just drawn can be chosen.
static func _draw_discard(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	var pid := entry.controller_id
	var key := "dd_%d" % entry.cursor
	if not entry.ctx.has(key):
		if not entry.ctx.has(key + "_had"):
			entry.ctx[key + "_had"] = _hand(engine, pid)
		if not ex._draw_cards(engine, entry, pid, int(p["draw"])):
			return
		var had: Array = entry.ctx[key + "_had"]
		entry.ctx[key] = _hand(engine, pid).filter(func(i: Variant) -> bool: return not had.has(i))
	var gone: Array = []
	for i in int(p["n"]):
		var left := (entry.ctx[key] as Array).filter(func(c: Variant) -> bool: return not gone.has(c) and _hand(engine, pid).has(c))
		if left.is_empty():
			break
		var ans: Dictionary = ex._ask(engine, entry, pid, "%s_%d" % [key, i], "Discard one of the cards you drew.", left.map(func(c: Variant) -> Dictionary: return ex._card_option(engine, int(c))), false)
		if str(ans["s"]) == "paused":
			return
		gone.append(int(ans["value"]) if str(ans["s"]) == "picked" else int(left[0]))
	for c in gone:
		engine.discard_card(pid, int(c))


static func _discard_down(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var keep := maxi(0, ex._value(engine, entry, source, p.get("keep", 1)))
	var plan := {}
	for pid in ex._players_for(engine, entry, str(p["who"])):
		var hand := _hand(engine, int(pid))
		var kept: Array = []
		while kept.size() < mini(keep, hand.size()):
			var left := hand.filter(func(c: Variant) -> bool: return not kept.has(c))
			if left.size() + kept.size() <= keep:
				kept.append_array(left)
				break
			var ans: Dictionary = ex._ask(engine, entry, int(pid), "keep_%d_%d_%d" % [entry.cursor, int(pid), kept.size()], "Choose a card to keep (%d of %d). You discard the rest." % [kept.size() + 1, keep],
				left.map(func(c: Variant) -> Dictionary: return ex._card_option(engine, int(c))), false)
			if str(ans["s"]) == "paused":
				return
			var best := int(left[0])
			for c in left:
				var here: Variant = (engine.state.objects[int(c)] as GameObject).definition
				var top: Variant = (engine.state.objects[best] as GameObject).definition
				if here is CardDefinition and top is CardDefinition and (here as CardDefinition).cmc > (top as CardDefinition).cmc:
					best = int(c)
			kept.append(int(ans["value"]) if str(ans["s"]) == "picked" else best)
		plan[int(pid)] = hand.filter(func(c: Variant) -> bool: return not kept.has(c))
	for pid in plan:
		for c in plan[pid]:
			engine.discard_card(int(pid), int(c))


# --- The rest ---------------------------------------------------------------------------------------------------------------------------------

## A permanent with two faces can't be turned face down (CR 712.16), and neither can one that already is.
static func turn_down(engine: RulesEngine, o: GameObject, as_what: Dictionary = {}) -> void:
	if o == null or o.zone != EngineEnums.ZoneId.BATTLEFIELD or o.face_down or not (o.definition is CardDefinition):
		return
	## ("until ~ is turned face down, it becomes a copy of that creature")
	if o.marks.has("until_down") and o.printed_def != null:
		o.definition = o.printed_def
		o.printed_def = null
		o.marks.erase("until_down")
	var def := o.definition as CardDefinition
	if def.other_half != null and def.layout in ["transform", "modal_dfc", "meld"]:
		return
	o.face_down = true
	o.marks.erase("down_as")
	if not as_what.is_empty():
		o.marks["down_as"] = as_what
	engine.state.log.append(EngineEnums.EventType.NOTE, o.controller_id, {"text": "%s is turned face down." % def.name})
	engine.sba.check(engine)


static func _swap(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var seats: Array = ex._players_for(engine, entry, str(p["who"]))
	if seats.is_empty() or source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var pid := int(seats[0])
	var power := str(p["stat"]) == "power"
	var stat := engine.power_of(source) if power else engine.toughness_of(source)
	var life := int(engine.state.players[pid].life)
	## (a player who can't gain or lose the life: the exchange doesn't happen, CR 119.7-119.8)
	if stat > life and ex.life_gain_blocked(engine, pid):
		return
	_do(ex, engine, entry, source, "SET_LIFE", {"n": stat, "who": "PID_%d" % pid})
	if int(engine.state.players[pid].life) == life and stat != life:
		return
	_do(ex, engine, entry, source, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT", "base_pt": [life, null] if power else [null, life]})
