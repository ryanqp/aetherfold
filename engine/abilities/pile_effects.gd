extends RefCounted
## Cards shown from the top of a library, whose words PileWords (engine/cards/pile_words.gd) reads: "Look at the top five cards of your library.
## You may reveal a creature card from among them and put it into your hand. Put the rest on the bottom of your library in a random order."
## They stay in the library until an effect moves them (CR 701.20b), so each sentence is an effect of its own:
##   SHOW       {n, who, reveal, until, tally, found, from}   the top n cards of WHO's library (each of them), revealed to all or looked at by you.
##              from    RANDOM_HAND or RANDOM_GRAVEYARD: n cards at random from there instead
##              until {filter, n, limits}: cards are revealed until n of them match ("until you reveal a land card"); those are the PICKED ones.
##   SHOWN_PUT  {cards, pick, may, by, to, order, tapped, attacking, under, counter, face_down, reveal}
##              cards   LEFT (shown, and not picked), PICKED (found, or chosen by a SHOWN_PUT to KEEP) or ALL (every shown card still there)
##              pick    a list of {n, any, up_to, all, random, filter, limits, total_mv}: chosen from those cards; without it: all of them
##              may     the chooser can choose none (or is asked first, when there is nothing to pick)
##              by      who chooses: YOU, OWNER (whose library it is) or OPPONENT
##              to      HAND, BATTLEFIELD, GRAVEYARD, DISCARD, EXILE, TOP, BOTTOM, SHUFFLE (into the library) or KEEP (chosen, but not moved)
##              order   for TOP and BOTTOM: ANY (they put them there in the order they like) or RANDOM
##   SHOWN_PILES {split, choose, hidden}  `split` (YOU or OPPONENT) parts the shown cards into two piles and `choose` takes one: those are PICKED now
##              and the others LEFT. hidden: one pile is face down (the other player only sees how many cards it has)
## `tally` works as in MoreEffects: what was shown, found, chosen or moved is kept under that key and counted by {"expr": "TALLY"}.
## No class_name: preload it (PileEffects).

const KINDS := ["SHOW", "SHOWN_PUT", "SHOWN_PILES"]
const PlayEffects := preload("res://engine/abilities/play_effects.gd")
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const SAID := {"HAND": "to put into the hand", "BATTLEFIELD": "to put onto the battlefield", "GRAVEYARD": "to put into the graveyard", "EXILE": "to exile",
	"TOP": "to put on top of the library", "BOTTOM": "to put on the bottom of the library", "SHUFFLE": "to shuffle into the library", "KEEP": ""}


static func handles(kind: String) -> bool:
	return kind in KINDS


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if str(fx.kind) == "SHOW":
		_show(ex, engine, entry, source, fx)
	elif str(fx.kind) == "SHOWN_PILES":
		_piles(ex, engine, entry, fx)
	else:
		_put(ex, engine, entry, source, fx)


## The shown cards of that kind that are still in the library, in the order they were shown.
static func cards(engine: RulesEngine, entry: StackEntry, which: String) -> Array:
	var picked: Array = entry.ctx.get("shown_picked", [])
	var out: Array = []
	for id in entry.ctx.get("shown", []):
		var c: GameObject = engine.state.objects.get(int(id))
		if c == null or c.zone != int(entry.ctx.get("shown_zone", LIBRARY)) or (which == "LEFT" and picked.has(int(id))) or (which == "PICKED" and not picked.has(int(id))):
			continue
		out.append(c)
	return out


static func _show(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var me := entry.controller_id
	var link := "shown_%d" % entry.cursor
	if not entry.ctx.has(link):
		entry.ctx[link] = true
		var ids: Array = []
		var found: Array = []
		var open := bool(fx.params.get("reveal", false))
		var from: int = {"RANDOM_HAND": EngineEnums.ZoneId.HAND, "RANDOM_GRAVEYARD": EngineEnums.ZoneId.GRAVEYARD}.get(str(fx.params.get("from", "")), LIBRARY)
		entry.ctx["shown_zone"] = from
		for raw in ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
			var pid := int(raw)
			var lib: Zone = engine.state.zones.get_zone(from, pid)
			if lib == null:
				continue
			entry.ctx["shown_owner"] = pid
			var mine: Array = []
			if from != LIBRARY:
				var bag: Array = Array(lib.object_ids).duplicate()
				engine.state.rng.shuffle(bag)
				mine = bag.slice(0, maxi(0, ex._value(engine, entry, source, fx.params.get("n", 1))))
			elif fx.params.has("until"):
				var stop: Dictionary = fx.params["until"]
				var want := maxi(0, ex._value(engine, entry, source, stop.get("n", 1)))
				var filt := PlayEffects._settled(ex, engine, entry, source, stop.get("filter", {}))
				var hits := 0
				for oid in lib.object_ids:
					if hits >= want:
						break
					var c: GameObject = engine.state.objects.get(oid)
					mine.append(int(oid))
					if c != null and Query._matches(c, ex._ref(entry, source), filt):
						hits += 1
						found.append(int(oid))
			else:
				var n := maxi(0, ex._value(engine, entry, source, fx.params.get("n", 1)))
				for oid in lib.object_ids.slice(0, n):
					mine.append(int(oid))
			ids.append_array(mine)
			if open and not mine.is_empty():
				engine.state.log.append(EngineEnums.EventType.NOTE, pid, {"text": "%s reveals %s." % [str(engine.state.players[pid].name),
					", ".join(PackedStringArray(mine.map(func(o: Variant) -> String: return ex._name_of(engine, int(o)))))]})
		entry.ctx["shown"] = ids
		entry.ctx["shown_picked"] = found
		if fx.params.has("tally"):
			entry.ctx["tally_" + str(fx.params["tally"])] = ids.map(func(o: Variant) -> GameObject: return engine.state.objects[int(o)])
		if fx.params.has("found"):
			entry.ctx["tally_" + str(fx.params["found"])] = found.map(func(o: Variant) -> GameObject: return engine.state.objects[int(o)])
			entry.choices[str(fx.params["found"])] = not found.is_empty()
	## (looked at, and nothing after this lets them see the cards: they see them now)
	if bool(fx.params.get("reveal", false)) or not engine.interactive_seats.has(me) or _seen_later(entry):
		return
	var seen: Array = cards(engine, entry, "ALL")
	if not seen.is_empty():
		ex._ask(engine, entry, me, link + "_seen", "You look at %s. Press Skip when you're done." % ("this card" if seen.size() == 1 else "these cards, the top one first"),
			seen.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)), true)


## Two piles (CR 700.3).
static func _piles(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var there := cards(engine, entry, "ALL")
	var splitter := _chooser(engine, entry, str(fx.params.get("split", "YOU")), there)
	var taker := _chooser(engine, entry, str(fx.params.get("choose", "YOU")), there)
	var hidden := bool(fx.params.get("hidden", false))
	var one: Array = []
	if engine.interactive_seats.has(splitter):
		while one.size() < there.size():
			var open: Array = there.filter(func(o: GameObject) -> bool: return not one.has(o))
			var ans := ex._ask(engine, entry, splitter, "piles_%d_%d" % [entry.cursor, one.size()], "Make two piles: pick a card for the %s pile (%d in it), or stop here and the rest make the %s pile." % [
				"face-down" if hidden else "first", one.size(), "face-up" if hidden else "second"], open.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)), true)
			if ans.s == "paused":
				return
			var card: GameObject = engine.state.objects.get(int(ans.value)) if ans.s == "picked" else null
			if card == null or not open.has(card):
				break
			one.append(card)
	else:
		## (the bot makes them worth about the same)
		var sorted := there.duplicate()
		sorted.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _mv(a) > _mv(b))
		var lead := 0
		for o in sorted:
			if lead <= 0:
				one.append(o)
				lead += _mv(o) + 1
			else:
				lead -= _mv(o) + 1
	var two: Array = there.filter(func(o: GameObject) -> bool: return not one.has(o))
	var names := func(pile: Array) -> String: return ", ".join(PackedStringArray(pile.map(func(o: GameObject) -> String: return ex._name_of(engine, o.object_id)))) if not pile.is_empty() else "no cards"
	var blind := hidden and taker != splitter
	var worth := func(pile: Array) -> int: return pile.reduce(func(sum: int, o: GameObject) -> int: return sum + _mv(o) + 1, 0)
	## (the bot takes the better pile for itself, and leaves you the worse one)
	var take_one := int(worth.call(one)) >= int(worth.call(two)) if taker == entry.controller_id else int(worth.call(one)) < int(worth.call(two))
	if blind:
		take_one = one.size() < two.size()
	var pick := ex._ask(engine, entry, taker, "piles_%d_take" % entry.cursor, "Choose a pile%s." % (" for %s" % str(engine.state.players[entry.controller_id].name) if taker != entry.controller_id else ""), [
		{"value": 1, "label": "The face-down pile (%d cards)" % one.size() if blind else "Pile 1: %s" % str(names.call(one)), "detail": ""},
		{"value": 2, "label": "Pile 2: %s" % str(names.call(two)), "detail": ""}])
	if pick.s == "paused":
		return
	if pick.s == "picked":
		take_one = int(pick.value) == 1
	var got := one if take_one else two
	entry.ctx["shown_picked"] = got.map(func(o: GameObject) -> int: return o.object_id)
	entry.ctx["shown_moved"] = got.size()
	## ("Exile any number of them in a face-down pile and the rest in a face-up pile": the pile nobody chose stays in exile)
	if str(fx.params.get("rest", "")) == "EXILE":
		for o in (two if take_one else one):
			var gone: GameObject = engine.state.zones.move((o as GameObject).object_id, EngineEnums.ZoneId.EXILE, (o as GameObject).owner_id)
			if gone != null and hidden and not take_one:
				gone.face_down = true
	if fx.params.has("tally"):
		(entry.ctx.get_or_add("tally_" + str(fx.params["tally"]), []) as Array).append_array(got)


static func _seen_later(entry: StackEntry) -> bool:
	for i in range(entry.cursor + 1, entry.effects.size()):
		var fx := entry.effects[i] as AbilityEffect
		if fx != null and str(fx.kind) == "SHOWN_PILES":
			return true
		if fx == null or not fx.params.has("cards"):
			continue
		if str(fx.kind) != "SHOWN_PUT":
			return false
		if fx.params.has("pick") and not str((fx.params["pick"] as Array)[0]).contains("\"random\": true"):
			return true
		if bool(fx.params.get("may", false)) or (str(fx.params.get("order", "")) == "ANY" and str(fx.params.get("to", "")) == "TOP"):
			return true
		return false
	return false


## Who chooses, for the cards of that library.
static func _chooser(engine: RulesEngine, entry: StackEntry, by: String, there: Array) -> int:
	match by:
		"OWNER":
			return (there[0] as GameObject).owner_id if not there.is_empty() else entry.controller_id
		"OPPONENT":
			for p in engine.state.players:
				if p.player_id != entry.controller_id and not p.lost:
					return p.player_id
	if by.begins_with("TARGET_") and int(by.substr(7)) < entry.targets.size():
		var seat := TargetingManager.decode_player(int(entry.targets[int(by.substr(7))]))
		return seat if seat >= 0 else entry.controller_id
	return entry.controller_id


static func _put(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p := fx.params
	var there := cards(engine, entry, str(p.get("cards", "LEFT")))
	entry.ctx["shown_moved"] = 0
	if p.has("pick") or str(p.get("cards", "LEFT")) != "LEFT":
		entry.ctx["last_moved"] = 0
	var chosen: Array = there
	var pid := _chooser(engine, entry, str(p.get("by", "YOU")), there)
	if p.has("pick"):
		var got: Variant = _choose(ex, engine, entry, source, fx, there, pid)
		if got == null:
			return
		chosen = got
	elif bool(p.get("may", false)) and not there.is_empty():
		var names := ", ".join(PackedStringArray(there.map(func(o: GameObject) -> String: return ex._name_of(engine, o.object_id))))
		var ans := ex._ask_yes_no(engine, entry, pid, "shown_may_%d" % entry.cursor, _may_words(str(p.get("to", "")), names, bool(p.get("tapped", false))),
			there.map(func(o: GameObject) -> int: return o.object_id))
		if ans.s == "paused":
			return
		if ans.s != "auto" and not bool(ans.value):
			return
	var to := str(p.get("to", "HAND"))
	## ("on the top or bottom of your library")
	if bool(p.get("either", false)) and not chosen.is_empty():
		var where := ex._ask(engine, entry, pid, "shown_either_%d" % entry.cursor, "Put %s on the top or on the bottom of the library?" % ", ".join(PackedStringArray(chosen.map(func(o: GameObject) -> String:
			return ex._name_of(engine, o.object_id)))), [{"value": 1, "label": "On the top", "detail": ""}, {"value": 2, "label": "On the bottom", "detail": ""}])
		if where.s == "paused":
			return
		if where.s == "picked" and int(where.value) == 2:
			to = "BOTTOM"
	if to in ["TOP", "BOTTOM"]:
		var ordered: Variant = _ordered(ex, engine, entry, pid, chosen, str(p.get("order", "")), to)
		if ordered == null:
			return
		chosen = ordered
	_move(ex, engine, entry, source, p, chosen, pid, to)


## PUT_FROM_HAND {pick, optional, tapped, attacking}: "You may put up to two creature cards from your hand onto the battlefield tapped and
## attacking"; {self}: "Put ~ from your hand onto the battlefield" (an ability used from the hand).
static func from_hand(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	entry.ctx.erase("last_moved")
	var how := {"pick": fx.params.get("pick", []), "may": bool(fx.params.get("optional", false)), "to": "BATTLEFIELD", "tapped": bool(fx.params.get("tapped", false)),
		"attacking": bool(fx.params.get("attacking", false))}
	if bool(fx.params.get("self", false)):
		if source != null and source.zone == EngineEnums.ZoneId.HAND:
			_move(ex, engine, entry, null, how, [source], pid, "BATTLEFIELD")
		return
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	if hand == null:
		return
	## (only the cards that could be put there are offered)
	var there: Array = hand.object_ids.map(func(id: int) -> GameObject: return engine.state.objects.get(id)).filter(func(o: GameObject) -> bool:
		return o != null and (how["pick"] as Array).any(func(want: Dictionary) -> bool:
			return Query._matches(o, ex._ref(entry, source), PlayEffects._settled(ex, engine, entry, source, want.get("filter", {})))))
	if there.is_empty():
		return
	var ask := AbilityEffect.new()
	ask.kind = fx.kind
	ask.params = how
	var got: Variant = _choose(ex, engine, entry, source, ask, there, pid)
	if got != null:
		_move(ex, engine, entry, source, how, got, pid, "BATTLEFIELD")


static func _may_words(to: String, names: String, tapped: bool) -> String:
	match to:
		"HAND":
			return "Put %s into the hand?" % names
		"BATTLEFIELD":
			return "Put %s onto the battlefield%s?" % [names, " tapped" if tapped else ""]
		"GRAVEYARD":
			return "Put %s into the graveyard?" % names
		"DISCARD":
			return "Discard %s?" % names
		"EXILE":
			return "Exile %s?" % names
		"BOTTOM":
			return "Put %s on the bottom of the library?" % names
		"SHUFFLE":
			return "Shuffle %s into the library?" % names
		"KEEP":
			return "Reveal %s?" % names
	return "Put %s on top of the library?" % names


## The cards chosen for each pick, or null while a player is asked.
static func _choose(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect, there: Array, pid: int) -> Variant:
	var p := fx.params
	var picked: Array = []
	var to := str(p.get("to", "HAND"))
	## (a bot exiles the best one when that's the one it may cast or play after)
	var good := "HAND" if to == "EXILE" and entry.effects.slice(entry.cursor + 1).any(func(x: Variant) -> bool: return x is AbilityEffect and str((x as AbilityEffect).kind) in ["CAST_EXILED", "PERMIT"]) else to
	var k := 0
	for raw in p["pick"]:
		k += 1
		var want: Dictionary = raw
		var filt := PlayEffects._settled(ex, engine, entry, source, want.get("filter", {}))
		var worth := ex._value(engine, entry, source, want["total_mv"]) if want.has("total_mv") else 1000000
		var fits: Array = there.filter(func(o: GameObject) -> bool: return Query._matches(o, ex._ref(entry, source), filt))
		if bool(want.get("all", false)):
			picked.append_array(fits.filter(func(o: GameObject) -> bool: return not picked.has(o)))
			continue
		var most := fits.size() if bool(want.get("any", false)) else maxi(0, ex._value(engine, entry, source, want.get("n", 1)))
		## ("all but one of them")
		if want.has("but"):
			most = maxi(0, there.size() - int(want["but"]))
		var optional := bool(p.get("may", false)) or bool(want.get("any", false)) or bool(want.get("up_to", false))
		if bool(want.get("random", false)):
			var bag := fits.duplicate()
			engine.state.rng.shuffle(bag)
			picked.append_array(bag.slice(0, most))
			continue
		var mine: Array = []
		while mine.size() < most:
			var used := 0
			for o in mine:
				used += _mv(o)
			var open: Array = fits.filter(func(o: GameObject) -> bool: return not mine.has(o) and not picked.has(o) and used + _mv(o) <= worth \
				and (str(want.get("unlike", "")) != "power" or not mine.any(func(m: GameObject) -> bool: return engine.power_of(m) == engine.power_of(o))))
			if open.is_empty():
				break
			if not optional and open.size() == 1 and mine.size() + 1 >= mini(most, fits.size()) and fits.size() == there.size():
				mine.append(open[0])
				break
			var ans := ex._ask(engine, entry, pid, "shown_%d_%d_%d" % [entry.cursor, k, mine.size()], _question(ex, engine, there, open, mine.size(), most, to, optional, bool(p.get("tapped", false))),
				open.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)), optional)
			if ans.s == "paused":
				if engine.state.pending_decision is PlayerDecision:
					(engine.state.pending_decision as PlayerDecision).show_ids = there.filter(func(o: GameObject) -> bool: return not open.has(o) and not mine.has(o)).map(func(o: GameObject) -> int: return o.object_id)
				return null
			if ans.s == "picked":
				var one: GameObject = engine.state.objects.get(int(ans.value))
				if one == null or not open.has(one):
					break
				mine.append(one)
			elif ans.s == "auto":
				var best := _best(ex, engine, pid, open, good)
				if best == null:
					if optional:
						break
					best = open[0]
				mine.append(best)
			else:
				break
		picked.append_array(mine)
		## (nothing to pick from: they still see the cards they look at)
		if fits.is_empty() and k == (p["pick"] as Array).size() and picked.is_empty() and not there.is_empty() and engine.interactive_seats.has(pid):
			var none := ex._ask(engine, entry, pid, "shown_%d_none" % entry.cursor, "None of these cards can be chosen. Press Skip to go on.",
				there.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)), true)
			if none.s == "paused":
				return null
	return picked


static func _question(ex: AbilityExecutor, engine: RulesEngine, there: Array, open: Array, so_far: int, most: int, to: String, optional: bool, tapped: bool) -> String:
	var many := "a card" if most == 1 else ("card %d of %d" % [so_far + 1, most] if not optional else "a card (%d chosen, up to %d)" % [so_far, mini(most, there.size())])
	var said := "Choose %s%s%s." % [many, " " + str(SAID.get(to, "")) if str(SAID.get(to, "")) != "" else "", " tapped" if tapped and to == "BATTLEFIELD" else ""]
	if optional:
		said += " Or stop here."
	var others: Array = there.filter(func(o: GameObject) -> bool: return not open.has(o))
	if not others.is_empty() and so_far == 0:
		said += "\nThe other cards: %s." % ", ".join(PackedStringArray(others.map(func(o: GameObject) -> String: return ex._name_of(engine, o.object_id))))
	return said


static func _mv(o: GameObject) -> int:
	return (o.definition as CardDefinition).cmc if o.definition is CardDefinition else 0


## What the bot takes: the best card for itself, the worst to lose or for the bottom.
static func _best(ex: AbilityExecutor, engine: RulesEngine, pid: int, open: Array, to: String) -> GameObject:
	var theirs := (open[0] as GameObject).owner_id != pid
	var low := (to in ["GRAVEYARD", "DISCARD", "BOTTOM", "EXILE"]) != theirs
	var best: GameObject = null
	var top := 0
	for o in open:
		var sc := ex._search_score(engine, pid, o)
		if low:
			sc = -sc
		if best == null or sc > top:
			best = o
			top = sc
	return best


static func _ordered(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, chosen: Array, order: String, to: String) -> Variant:
	var left := chosen.duplicate()
	if order == "RANDOM":
		engine.state.rng.shuffle(left)
		return left
	if order != "ANY" or left.size() < 2 or not engine.interactive_seats.has(pid):
		return left
	var out: Array = []
	while left.size() > 1:
		var options: Array = [{"value": -7, "label": "Keep this order" if out.is_empty() else "The rest in this order", "detail": "Put them there as they're listed here"}]
		for o in left:
			options.append(ex._card_option(engine, (o as GameObject).object_id))
		var ans := ex._ask(engine, entry, pid, "shown_order_%d_%d" % [entry.cursor, out.size()], "Which card goes %s? (%d left)" % [
			("on top" if to == "TOP" else "first, nearest the top") if out.is_empty() else "next, under the last one", left.size()], options)
		if ans.s == "paused":
			return null
		if ans.s != "picked" or int(ans.value) == -7:
			break
		var one: GameObject = engine.state.objects.get(int(ans.value))
		if not left.has(one):
			break
		out.append(one)
		left.erase(one)
	out.append_array(left)
	return out


static func _move(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, chosen: Array, pid: int, to: String) -> void:
	var shown: Array = entry.ctx.get("shown", [])
	var keep_tally: Array = entry.ctx.get_or_add("tally_" + str(p["tally"]), []) if p.has("tally") else []
	if bool(p.get("reveal", false)) and not chosen.is_empty():
		engine.state.log.append(EngineEnums.EventType.NOTE, pid, {"text": "%s reveals %s." % [str(engine.state.players[pid].name),
			", ".join(PackedStringArray(chosen.map(func(o: GameObject) -> String: return ex._name_of(engine, o.object_id))))]})
	entry.ctx["shown_moved"] = chosen.size()
	match to:
		"KEEP":
			entry.ctx["shown_picked"] = chosen.map(func(o: GameObject) -> int: return o.object_id)
			keep_tally.append_array(chosen)
			return
		"TOP", "BOTTOM", "SHUFFLE":
			var libs := {}
			for o in chosen:
				var card := o as GameObject
				if card.zone != LIBRARY:
					shown.erase(card.object_id)
					card = engine.state.zones.move(card.object_id, LIBRARY, card.owner_id)
					if card == null:
						continue
				var lib: Zone = engine.state.zones.get_zone(LIBRARY, card.owner_id)
				libs[card.owner_id] = (libs.get(card.owner_id, []) as Array) + [card.object_id]
				lib.object_ids.erase(card.object_id)
				shown.erase(card.object_id)
			keep_tally.append_array(chosen)
			for owner in libs:
				var lib2: Zone = engine.state.zones.get_zone(LIBRARY, int(owner))
				if to == "TOP":
					for i in range((libs[owner] as Array).size() - 1, -1, -1):
						lib2.object_ids.push_front(int(libs[owner][i]))
				else:
					lib2.object_ids.append_array(libs[owner])
				if to == "SHUFFLE":
					engine.shuffle_library(int(owner))
			if to == "SHUFFLE" and libs.is_empty():
				engine.shuffle_library(_library_of(engine, entry))
			return
	if to == "DISCARD":
		for o in chosen:
			shown.erase((o as GameObject).object_id)
			var thrown: GameObject = engine.discard_card((o as GameObject).owner_id, (o as GameObject).object_id)
			if thrown != null:
				keep_tally.append(thrown)
		return
	for o in chosen:
		var card2 := o as GameObject
		var owner2 := card2.owner_id
		var goes_to := owner2
		if to == "BATTLEFIELD":
			goes_to = owner2 if str(p.get("under", "")) == "OWNER" else (pid if str(p.get("under", "")) == "" else entry.controller_id)
		if str(p.get("face_down", "")) in ["manifest", "cloak"]:
			engine.state.entering_face_down = true
		var now: GameObject = engine.state.zones.move(card2.object_id, {"HAND": EngineEnums.ZoneId.HAND, "BATTLEFIELD": EngineEnums.ZoneId.BATTLEFIELD,
			"GRAVEYARD": EngineEnums.ZoneId.GRAVEYARD, "EXILE": EngineEnums.ZoneId.EXILE}[to], goes_to)
		engine.state.entering_face_down = false
		shown.erase(card2.object_id)
		if now == null:
			continue

		if p.has("pick") or str(p.get("cards", "LEFT")) != "LEFT":
			entry.ctx["last_moved"] = now.object_id
		if to == "BATTLEFIELD":
			(entry.ctx.get_or_add("landed_ids", []) as Array).append(now.object_id)
			if str(p.get("face_down", "")) != "":
				now.face_down = true
				now.cast_mode = str(p["face_down"])
				if str(p["face_down"]) == "cloak":
					now.ward_extra = "{2}"
			if bool(p.get("tapped", false)) or bool(p.get("attacking", false)):
				engine.land_tapped(now)
			if bool(p.get("attacking", false)):
				join_attack(engine, source, now)
		elif to == "EXILE" and bool(p.get("face_down", false)):
			now.face_down = true
		if p.has("counter"):
			engine.add_counters(now, str((p["counter"] as Dictionary)["name"]), ex._value(engine, entry, source, (p["counter"] as Dictionary).get("n", 1)))


static func _library_of(engine: RulesEngine, entry: StackEntry) -> int:
	return clampi(int(entry.ctx.get("shown_owner", entry.controller_id)), 0, engine.state.players.size() - 1)


## Put onto the battlefield attacking (CR 508.4): the player its source attacks, else the one who is attacked now.
static func join_attack(engine: RulesEngine, source: GameObject, obj: GameObject) -> void:
	if not (engine.state.combat is CombatState) or not engine.is_creature_now(obj):
		return
	var cs := engine.state.combat as CombatState
	cs.join(obj.object_id, source.object_id if source != null else 0)
