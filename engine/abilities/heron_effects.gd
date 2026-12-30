extends "res://engine/abilities/doing.gd"
## What HeronWords (engine/cards/heron_words.gd) writes:
##   HUE_HURT       {}: you choose a color, the player it happened to reveals their hand and takes damage for each card of that color
##   REJOIN         {}: each opponent picks a creature card in your graveyard nobody picked yet; those come back under your control
##   NIGHT_OUT      {}: a creature card of your choice from each graveyard comes to you as a black Zombie with decayed
##   RECLAIM        {}: a creature card you choose in an opponent's graveyard and one they choose in yours may both come back
##   PREDICAMENT    {over}: they guess whether a card you choose in your hand costs more than that; guessed wrong, you may cast it free
##   LEAK           {n}: that much damage to the player it happened to, who may pay mana to prevent some of it
##   WALK_KIN       {}: abilities of planeswalkers of a type you choose are copied this turn
##   GATHER         {}: any number of Auras on the battlefield become attached to ~
##   CONCERT        {}: your creatures share the keywords of Concerted Effort until end of turn
##   FREE_PLAY      {from: TOP|HAND}: that player's top card (exiled) or a card at random from their hand is played for free if able
##   WEDDING        {target}: you, then that player, draw two and may suspend a card from their hand for its mana value
##   LEND_GEAR      {target}: an Equipment you control on that creature until the next end step
##   STAND_UP       {pt, kinds}: tokens just made that aren't creatures become creatures of that size and those types as well
##   OFF_AMONG      {n, name, link}: you may take that many counters off among permanents you control
##   BOARDING       {}: the top card is revealed; cheaper than the die's result, it may be exiled to play this turn
##   LIMO           {}: when a creature was exiled just now, the other cards exiled with ~ come back
##   KEEP_OFF       {target}: you can't attack that player this turn
##   TWIN_GEAR      {}: a copy of each nontoken permanent attached to the creature it happened to, attached to it as well
##   TURF           {name}: the controller of the creature that dealt the damage takes a land with such a counter from that player and untaps it
##   MORE_OR_LESS   {name}: the player whose step it is may put such a counter on ~ or take one off
## Amounts: CAME_AT_ME (attacks on you this turn by the player whose turn it is).
## No class_name: preload it (PloverEffects.HeronEffects).

const KINDS := ["HUE_HURT", "REJOIN", "NIGHT_OUT", "RECLAIM", "PREDICAMENT", "LEAK", "WALK_KIN", "GATHER", "CONCERT", "FREE_PLAY", "WEDDING", "LEND_GEAR", "STAND_UP", "OFF_AMONG",
	"BOARDING", "LIMO", "KEEP_OFF", "TWIN_GEAR", "TURF", "MORE_OR_LESS"]
const IbisEffects := preload("res://engine/abilities/ibis_effects.gd")
const HUES := [["W", "White"], ["U", "Blue"], ["B", "Black"], ["R", "Red"], ["G", "Green"]]
## (Concerted Effort's list, without landwalk and protection)
const SHARED: PackedStringArray = ["Flying", "Fear", "First strike", "Double strike", "Trample", "Vigilance"]


static func handles(kind: String) -> bool:
	return kind in KINDS or IbisEffects.handles(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if IbisEffects.handles(str(fx.kind)):
		IbisEffects.apply(ex, engine, entry, source, fx)
		return
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	var them := int(entry.ctx.get("player_id", -1))
	var key := "%s_%d" % [str(fx.kind).to_lower(), entry.cursor]
	match str(fx.kind):
		"HUE_HURT":
			if them < 0:
				return
			var options: Array = []
			for i in HUES.size():
				options.append({"value": i, "label": HUES[i][1], "detail": ""})
			var hue := ex._ask(engine, entry, pid, key, "Choose a color. %s then reveals their hand." % st.players[them].name, options, false)
			if hue.s == "paused":
				return
			var color := str(HUES[int(hue.value)][0]) if hue.s == "picked" else _most_seen(engine, them)
			var hand := _in(engine, HAND, them)
			_tell(engine, them, "%s reveals their hand: %s." % [st.players[them].name, _named(ex, engine, hand) if not hand.is_empty() else "(empty)"])
			var many := hand.filter(func(c: GameObject) -> bool: return c.colors_now().has(color)).size()
			if many > 0:
				_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": many, "who": "TRIGGER_PLAYER"})
		"REJOIN":
			var dead := _dead_creatures(engine, pid)
			var picked: Array = []
			for foe in _seats(engine, pid):
				if int(foe) == pid:
					continue
				var open := dead.filter(func(c: GameObject) -> bool: return not picked.has(c))
				open.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) < _worth(engine, b))
				var one: Variant = _pick(ex, engine, entry, int(foe), "%s_%d" % [key, int(foe)], "Choose a creature card in %s's graveyard. It returns to the battlefield under their control." % st.players[pid].name, open, false)
				if one is String:
					return
				if one != null:
					picked.append(one)
			if not picked.is_empty():
				_do(ex, engine, entry, source, "RETURN_ALL_GY", {"query": {"ids": _ids(picked)}})
		"NIGHT_OUT":
			var raised: Array = []
			for seat in _seats(engine, pid):
				var lot := _dead_creatures(engine, int(seat))
				lot.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) > _worth(engine, b))
				var best: Variant = _pick(ex, engine, entry, pid, "%s_%d" % [key, int(seat)], "Choose a creature card in %s graveyard." % ("your" if int(seat) == pid else st.players[int(seat)].name + "'s"), lot, false)
				if best is String:
					return
				if best != null:
					raised.append(best)
			if raised.is_empty():
				return
			var before := st.next_object_id
			_do(ex, engine, entry, source, "RETURN_ALL_GY", {"everyones": true, "query": {"ids": _ids(raised)}})
			_do(ex, engine, entry, source, "PUMP", {"each": {"ids": _made_since(engine, before, BF)}, "power": 0, "toughness": 0, "keywords": ["Decayed"], "duration": "PERMANENT",
				"change": {"creature_add": ["Zombie"], "color_add": ["B"]}})
		"RECLAIM":
			var theirs: Array = []
			for foe2 in _seats(engine, pid):
				if int(foe2) != pid:
					theirs.append_array(_dead_creatures(engine, int(foe2)))
			theirs.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) < _worth(engine, b))
			var given: Variant = _pick(ex, engine, entry, pid, key + "_a", "Choose a creature card in an opponent's graveyard.", theirs, false)
			if given is String or given == null:
				return
			var owner := (given as GameObject).owner_id
			var mine := _dead_creatures(engine, pid)
			mine.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) < _worth(engine, b))
			var got: Variant = _pick(ex, engine, entry, owner, key + "_b", "Choose a creature card in %s's graveyard. They may return it together with %s." % [st.players[pid].name, ex._name_of(engine, (given as GameObject).object_id)], mine, false)
			if got is String:
				return
			var both := [given] if got == null else [given, got]
			var sure := ex._ask_yes_no(engine, entry, pid, key + "_c", "Return %s to the battlefield under their owners' control?" % _named(ex, engine, both), _ids(both))
			if sure.s == "paused":
				return
			if bool(sure.value) if sure.s == "picked" else (got != null and _worth(engine, got) >= _worth(engine, given)):
				_do(ex, engine, entry, source, "RETURN_ALL_GY", {"everyones": true, "owners": true, "query": {"ids": _ids(both)}})
		"PREDICAMENT":
			var over := ex._value(engine, entry, source, p["over"])
			if p.has("who"):
				them = int((ex._players_for(engine, entry, str(p["who"])) + [-1])[0])
			if them < 0:
				return
			if not entry.ctx.has(key):
				var cards := _in(engine, HAND, pid)
				cards.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) > _worth(engine, b))
				var card: Variant = _pick(ex, engine, entry, pid, key + "_card", "Choose a card in your hand. %s guesses whether its mana value is greater than %d." % [st.players[them].name, over], cards, false)
				if card is String or card == null:
					return
				var said := ex._ask_yes_no(engine, entry, them, key + "_guess", "%s chose a card in their hand. Is its mana value greater than %d? If you're wrong, they may cast it for free." % [st.players[pid].name, over])
				if said.s == "paused":
					return
				var guess: bool = bool(said.value) if said.s == "picked" else st.rng.randi_range(0, 1) == 1
				var right := guess == (RulesEngine.mana_value(card) > over)
				_tell(engine, them, "%s guessed that the card's mana value is %s: %s." % [st.players[them].name, ("greater than %d" if guess else "%d or less") % over, "right" if right else "wrong"])
				entry.ctx[key] = 0 if right else (card as GameObject).object_id
			if int(entry.ctx[key]) != 0:
				entry.ctx["picked_ids"] = [int(entry.ctx[key])]
				_do(ex, engine, entry, source, "CAST_EXILED", {"cards": "PICKED"})
		"LEAK":
			if them < 0 or entry.ctx.has(key):
				return
			var full := int(p["n"])
			var most := full
			while most > 0 and not engine.can_afford(them, ManaCost.parse("{%d}" % most)):
				most -= 1
			var paid := 0
			if most > 0:
				var sums: Array = []
				for k in range(most, -1, -1):
					sums.append({"value": k, "label": "Pay {%d}" % k if k > 0 else "Pay nothing", "detail": "%d damage" % (full - k)})
				var pays := ex._ask(engine, entry, them, key + "_pay", "%s deals %d damage to you. Pay mana to prevent that much of it?" % [ex._name_of(engine, entry.source_id), full], sums, false)
				if pays.s == "paused":
					return
				paid = int(pays.value) if pays.s == "picked" else most
				if paid > 0 and not engine.pay_now(them, ManaCost.parse("{%d}" % paid)):
					paid = 0
			entry.ctx[key] = true
			var hurts := full if engine._unpreventable(entry.source_id) else full - paid
			if hurts > 0:
				_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": hurts, "who": "TRIGGER_PLAYER"})
		"WALK_KIN":
			var kinds := _walkers(engine, pid)
			if kinds.is_empty():
				return
			var which := ex._ask(engine, entry, pid, key, "Choose a planeswalker type. Loyalty abilities you activate of planeswalkers of that type are copied this turn.",
				range(kinds.size()).map(func(i: int) -> Dictionary: return {"value": i, "label": str(kinds[i]), "detail": ""}), false)
			if which.s == "paused":
				return
			_do(ex, engine, entry, source, "WATCH", {"text": "Whenever you activate an ability of a %s planeswalker, copy that ability. You may choose new targets for the copy." % str(kinds[int(which.value) if which.s == "picked" else 0]), "until": "END_OF_TURN"})
		"GATHER":
			var me := ex._own(engine, entry)
			if me == null or me.zone != BF:
				return
			var about: bool = engine.interactive_seats.has(pid)
			var auras := _bf(engine).filter(func(a: GameObject) -> bool:
				var host: GameObject = st.objects.get(a.attached_to)
				return a.attached_to != me.object_id and engine.layers.has_subtype(st, a, "Aura") and AbilityExecutor.AttachEffects.may_be_on(engine, a, me.object_id) \
					and (about or (a.controller_id == pid and host != null and host.controller_id == pid)))
			var worn: Variant = _pick_many(ex, engine, entry, pid, key, "Attach which Auras to %s?" % ex._name_of(engine, me.object_id), auras, auras.size())
			if worn == null:
				return
			for a2 in worn:
				AbilityExecutor.AttachEffects.put_on(engine, a2, me.object_id)
		"CONCERT":
			var has: Array = []
			for c in _creatures(engine, pid):
				for kw in SHARED:
					if engine.has_keyword(c, kw) and not has.has(kw):
						has.append(kw)
				for land in engine.landwalks_of(c):
					if not has.has(str(land).capitalize() + "walk"):
						has.append(str(land).capitalize() + "walk")
				for guard in _guards(engine, c):
					if not has.has(guard):
						has.append(guard)
			if not has.is_empty():
				_do(ex, engine, entry, source, "PUMP", {"each": {"controller_id": pid, "type": "creature"}, "power": 0, "toughness": 0, "keywords": has, "duration": "END_OF_TURN"})
		"FREE_PLAY":
			## (`who`: whose card, `by`: who plays it, `may`: a spell or, for somebody else's card, a land they don't have to)
			var owners: Array = ex._players_for(engine, entry, str(p.get("who", "TRIGGER_PLAYER")))
			if owners.is_empty() or int(owners[0]) < 0:
				return
			them = int(owners[0])
			var player := pid if str(p.get("by", "")) == "CONTROLLER" else them
			if not entry.ctx.has(key):
				entry.ctx[key] = 0
				if str(p["from"]) == "TOP":
					var off := _exile_tops(ex, engine, entry, source, "PID_%d" % them, 1)
					if not off.is_empty():
						entry.ctx[key] = (off[0] as GameObject).object_id
				elif str(p["from"]) == "HAND_EXILED":
					var before_it := st.next_object_id
					_do(ex, engine, entry, source, "EXILE_FROM", {"who": "PID_%d" % them, "zones": ["HAND"], "n": 1, "random": true})
					for gone_id in _made_since(engine, before_it, EX):
						entry.ctx[key] = int(gone_id)
				else:
					var bag := _in(engine, HAND, them)
					if not bag.is_empty():
						st.rng.shuffle(bag)
						entry.ctx[key] = (bag[0] as GameObject).object_id
						_tell(engine, them, "%s reveals %s." % [st.players[them].name, ex._name_of(engine, int(entry.ctx[key]))])
			var it: GameObject = st.objects.get(int(entry.ctx[key]))
			if it == null or not it.zone in [EX, HAND]:
				return
			if (it.definition as CardDefinition).is_land():
				if player != them:
					var lays := ex._ask_yes_no(engine, entry, player, key + "_land", "Put %s onto the battlefield under your control?" % ex._name_of(engine, it.object_id), [it.object_id])
					if lays.s == "paused" or (lays.s == "picked" and not bool(lays.value)):
						return
				st.zones.move(it.object_id, BF, player)
				return
			entry.ctx["picked_ids"] = [it.object_id]
			_do(ex, engine, entry, source, "CAST_EXILED", {"cards": "PICKED", "who": "PID_%d" % player, "must": not bool(p.get("may", false))})
		"WEDDING":
			for seat2 in [pid, _seat(entry, p)]:
				var part := "%s_%d" % [key, int(seat2)]
				if int(seat2) < 0:
					continue
				if not entry.ctx.has(part):
					entry.ctx[part] = 1
					_do(ex, engine, entry, source, "DRAW", {"n": 2, "who": "PID_%d" % int(seat2)})
				if int(entry.ctx[part]) == 2:
					continue
				var some := _in(engine, HAND, int(seat2)).filter(func(c: GameObject) -> bool: return not (c.definition as CardDefinition).is_land())
				some.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) > _worth(engine, b))
				var put: Variant = _pick(ex, engine, entry, int(seat2), part + "_card", "Exile a nonland card from your hand with a time counter on it for each point of its mana value? It's cast for free when the last one comes off.", some, true)
				if put is String:
					return
				entry.ctx[part] = 2
				if put != null:
					var n := RulesEngine.mana_value(put as GameObject)
					var away: GameObject = st.zones.move((put as GameObject).object_id, EX, (put as GameObject).owner_id)
					if away != null:
						away.counters["time"] = int(away.counters.get("time", 0)) + n
						away.cast_mode = "suspend"
						_tell(engine, int(seat2), "%s exiles %s with %d time counter%s on it." % [st.players[int(seat2)].name, ex._name_of(engine, away.object_id), n, "" if n == 1 else "s"])
		"LEND_GEAR":
			var wearer := _target(engine, entry, p)
			if wearer == null:
				return
			var gear := _of(engine, pid).filter(func(g: GameObject) -> bool:
				return engine.layers.has_subtype(st, g, "Equipment") and g.attached_to != wearer.object_id and AbilityExecutor.AttachEffects.may_be_on(engine, g, wearer.object_id))
			var lent: Variant = _pick(ex, engine, entry, pid, key, "Attach an Equipment you control to %s until the next end step?" % ex._name_of(engine, wearer.object_id), gear, true)
			if lent is GameObject and AbilityExecutor.AttachEffects.put_on(engine, lent, wearer.object_id):
				st.delayed.append({"step": "END", "whose": "ANY", "turn": st.turn_number, "step_index": int(st.step), "controller": pid, "object_id": (lent as GameObject).object_id, "action": "UNATTACH"})
		"STAND_UP":
			var flat := (entry.ctx.get("created_ids", []) as Array).filter(func(i: Variant) -> bool:
				return st.objects.has(int(i)) and (st.objects[int(i)] as GameObject).zone == BF and not engine.is_creature_now(st.objects[int(i)]))
			if not flat.is_empty():
				_do(ex, engine, entry, source, "PUMP", {"each": {"ids": flat}, "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT", "base_pt": p["pt"],
					"change": {"card_add": ["Creature"], "creature_add": p["kinds"]}})
		"OFF_AMONG":
			_off_among(ex, engine, entry, p, key)
		"BOARDING":
			var lib := _in(engine, LIB, pid)
			if lib.is_empty():
				return
			var top := lib[0] as GameObject
			if not entry.ctx.has(key):
				entry.ctx[key] = top.object_id
				_tell(engine, pid, "%s reveals %s from the top of their library." % [st.players[pid].name, ex._name_of(engine, top.object_id)])
			if int(entry.ctx[key]) != top.object_id or RulesEngine.mana_value(top) >= int(entry.ctx.get("amount", 0)):
				return
			var keep := ex._ask_yes_no(engine, entry, pid, key + "_yes", "Exile %s? You may play it this turn." % ex._name_of(engine, top.object_id), [top.object_id])
			if keep.s == "paused" or (keep.s == "picked" and not bool(keep.value)):
				return
			_exile_tops(ex, engine, entry, source, "CONTROLLER", 1)
			_do(ex, engine, entry, source, "PERMIT", {"cards": "IT", "until": "TURN"})
		"LIMO":
			var aimed := int(entry.targets[0]) if not entry.targets.is_empty() else TargetingManager.NO_TARGET
			var gone: GameObject = st.objects.get(aimed)
			if aimed == TargetingManager.NO_TARGET or aimed <= 0 or (gone != null and gone.zone == BF):
				return
			var fresh := AbilityExecutor.PlayEffects._cards(ex, engine, entry, "IT")
			for old in AbilityExecutor.PlayEffects._cards(ex, engine, entry, "WITH"):
				if not fresh.has(old):
					st.zones.move((old as GameObject).object_id, BF, (old as GameObject).owner_id)
		"KEEP_OFF":
			var calm := _seat(entry, p)
			if calm >= 0:
				st.orders.append({"who": pid, "turns": st.players[pid].turns_taken - 1, "rule": {"no_attack_seat": calm}})
		"TWIN_GEAR":
			var bearer: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			if bearer == null or bearer.zone != BF:
				return
			for on in _bf(engine).filter(func(a: GameObject) -> bool: return a.attached_to == bearer.object_id and not a.is_token):
				_do(ex, engine, entry, source, "CREATE_TOKEN", {"copy_of": "ID_%d" % (on as GameObject).object_id, "count": 1, "attach_to": {"trigger_object": true}})
		"TURF":
			var lands := _of(engine, them).filter(func(l: GameObject) -> bool: return int(l.counters.get(str(p["name"]), 0)) > 0 and _like(l, l, {"type": "land"}))
			var taker := int(entry.ctx.get("source_controller", -1))
			if taker < 0 or taker == them:
				return
			var won: Variant = _pick(ex, engine, entry, taker, key, "Choose a land to gain control of.", lands, false)
			if won is GameObject:
				AbilityExecutor.Holding.give(engine, entry, won, taker, "PERMANENT")
				engine.untap(won)
		"MORE_OR_LESS":
			var here := ex._own(engine, entry)
			if here == null or here.zone != BF or them < 0:
				return
			var word := str(p["name"])
			var ways: Array = [{"value": 1, "label": "Put a %s counter on it" % word, "detail": ""}]
			if int(here.counters.get(word, 0)) > 0:
				ways.append({"value": 2, "label": "Remove a %s counter from it" % word, "detail": ""})
			var does := ex._ask(engine, entry, them, key, "%s has %d %s counter%s on it. Change that?" % [ex._name_of(engine, here.object_id), int(here.counters.get(word, 0)), word,
				"" if int(here.counters.get(word, 0)) == 1 else "s"], ways, true)
			if does.s != "picked":
				return
			if int(does.value) == 1:
				engine.add_counters(here, word, 1, them)
			else:
				_do(ex, engine, entry, source, "REMOVE_COUNTERS", {"self": true, "name": word, "n": 1})


static func _dead_creatures(engine: RulesEngine, pid: int) -> Array:
	return _in(engine, GY, pid).filter(func(c: GameObject) -> bool: return Query._matches(c, c, {"type": "creature"}))


## The color most of that player's permanents have (a bot's guess at their hand).
static func _most_seen(engine: RulesEngine, pid: int) -> String:
	var best := "B"
	var most := -1
	for h in HUES:
		var n := _of(engine, pid).filter(func(o: GameObject) -> bool: return o.colors_now().has(h[0])).size()
		if n > most:
			most = n
			best = str(h[0])
	return best


## The planeswalker types among that player's own cards, those on the battlefield first.
static func _walkers(engine: RulesEngine, pid: int) -> Array:
	var out: Array = []
	var cards := _of(engine, pid) + engine.state.objects.values().filter(func(o: GameObject) -> bool: return o.owner_id == pid)
	for o in cards:
		var def := (o as GameObject).definition as CardDefinition
		if def == null or not def.type_line.contains("Planeswalker") or not def.type_line.contains("—"):
			continue
		for word in def.type_line.get_slice("—", 1).split("//")[0].split(" ", false):
			if not out.has(str(word)):
				out.append(str(word))
	return out


## "Protection from ..." as that creature has it, in words.
static func _guards(engine: RulesEngine, o: GameObject) -> Array:
	var out: Array = []
	if not o.face_down and not engine.layers.loses_abilities(engine.state, o):
		for raw in (o.definition as CardDefinition).oracle_text.split("\n"):
			var low := str(raw).to_lower().strip_edges()
			var i := low.find("protection from ")
			if i == 0 or (i > 0 and low.substr(0, i).strip_edges().ends_with(",")):
				out.append(OracleIr._cap(low.substr(i).split("(")[0].split(";")[0].strip_edges()))
	for kw in engine.layers.snapshot(engine.state, o).get("keywords", PackedStringArray()):
		if str(kw).to_lower().begins_with("protection from ") and not out.has(str(kw)):
			out.append(str(kw))
	return out


## "You may remove up to three stun counters from among all permanents." A bot frees its own permanents first, and takes as many as it can.
static func _some_off(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, word: String, most: int, left: Dictionary, link: String, key: String) -> void:
	var pid := entry.controller_id
	var off := {}
	for i in most:
		var open := left.keys().filter(func(id: int) -> bool: return int(left[id]) > int(off.get(id, 0)))
		open.sort_custom(func(a: int, b: int) -> bool: return int((engine.state.objects[a] as GameObject).controller_id != pid) < int((engine.state.objects[b] as GameObject).controller_id != pid))
		if open.is_empty():
			break
		var ans := ex._ask(engine, entry, pid, "%s_%d" % [key, i], "Remove a %s counter from which permanent? (%d of up to %d)" % [word, i + 1, most],
			open.map(func(id: int) -> Dictionary: return ex._card_option(engine, id)), true)
		if ans.s == "paused":
			return
		if ans.s == "declined":
			break
		var at := int(ans.value) if ans.s == "picked" else int(open[0])
		off[at] = int(off.get(at, 0)) + 1
	var gone := 0
	for id in off:
		KeywordEffects._counters(engine.state.objects[id], word, -int(off[id]))
		gone += int(off[id])
	entry.ctx["counters_removed"] = gone
	entry.choices[link] = gone > 0


static func _off_among(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary, key: String) -> void:
	var pid := entry.controller_id
	var word := str(p["name"])
	var need := int(p["n"])
	var link := str(p["link"])
	var left := {}
	for o in (_bf(engine) if bool(p.get("everyones", false)) else _of(engine, pid)):
		if int(o.counters.get(word, 0)) > 0:
			left[o.object_id] = int(o.counters[word])
	entry.choices[link] = false
	if bool(p.get("up_to", false)):
		_some_off(ex, engine, entry, word, need, left, link, key)
		return
	if left.values().reduce(func(sum: int, n: int) -> int: return sum + n, 0) < need:
		return
	var sure := ex._ask_yes_no(engine, entry, pid, key + "_may", "Remove %d %s counters from among permanents you control?" % [need, word])
	if sure.s == "paused" or (sure.s == "picked" and not bool(sure.value)):
		return
	var off := {}
	for i in need:
		var open := left.keys().filter(func(id: int) -> bool: return int(left[id]) > int(off.get(id, 0)))
		var at := int(open[0])
		if open.size() > 1:
			var ans := ex._ask(engine, entry, pid, "%s_%d" % [key, i], "Remove a %s counter from which one? (%d of %d)" % [word, i + 1, need],
				open.map(func(id: int) -> Dictionary: return ex._card_option(engine, id)), false)
			if ans.s == "paused":
				return
			if ans.s == "picked":
				at = int(ans.value)
		off[at] = int(off.get(at, 0)) + 1
	for id in off:
		var o2: GameObject = engine.state.objects[id]
		o2.counters[word] = int(o2.counters[word]) - int(off[id])
		if int(o2.counters[word]) <= 0:
			o2.counters.erase(word)
	entry.ctx["counters_removed"] = need
	entry.choices[link] = true


static func lets(engine: RulesEngine, source: GameObject, how: Dictionary, ctx: Dictionary) -> bool:
	## ("if that player controls one or more lands with contested counters on them")
	if how.has("hit_holds"):
		var seat := int(ctx.get("player_id", -1))
		return _of(engine, seat).any(func(o: GameObject) -> bool: return Query._matches(o, source, how["hit_holds"]))
	## ("with mana value less than or equal to that Aura's mana value")
	if how.has("no_dearer"):
		var host: GameObject = engine.state.objects.get(int(ctx.get("object_id", 0)))
		return host != null and RulesEngine.mana_value(host) <= int(ctx.get("attached_mv", 0))
	return IbisEffects.lets(engine, source, how, ctx)


static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	var next: Variant = IbisEffects.value(ex, engine, entry, source, d)
	if next != null:
		return next
	match str(d.get("expr", "")):
		"CAME_AT_ME":
			return engine.state.attacks_this_turn.filter(func(a: Dictionary) -> bool:
				return int(a["controller"]) == engine.state.active_player_id and int(a["defender"]) == entry.controller_id and str(a["kind"]) == RulesEngine.AttackTargets.PLAYER).size()
		"MY_COMMANDER":
			return _of(engine, entry.controller_id).filter(func(o: GameObject) -> bool: return o.is_commander and o.owner_id == entry.controller_id).size()
		## (`turn_facts` by RulesEngine._check_counters_lost)
		"TAKEN_OFF":
			return int(engine.state.players[entry.controller_id].turn_facts.get("took_off_" + str(d["name"]), 0))
		"BURIED_WITH":
			return AbilityExecutor.TurnLog._events(engine, EngineEnums.EventType.ZONE_CHANGE).filter(func(e: GameEvent) -> bool:
				return int(e.payload.get("from_zone", -1)) == BF and int(e.payload.get("to_zone", -1)) == GY and int(((e.payload.get("lki", {}) as Dictionary).get("counters", {}) as Dictionary).get(str(d["name"]), 0)) > 0).size()
	return null
