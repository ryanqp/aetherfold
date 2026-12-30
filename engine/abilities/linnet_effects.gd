extends "res://engine/abilities/doing.gd"
## Carries out what LinnetRows (engine/cards/) says about libraries, piles, secret numbers and luck; SiskinEffects does the battlefield's part.
## Effect kinds:
##   AMPLIFY {times}         cards off your library until a creature: ~'s base size is that many times its size until your next turn
##   HUES                    cards off your library until as many nonland ones as your permanents have colors, one of each color to be exiled
##   UNCAST {to, may, link}  the spell the trigger is about goes to exile or to the bottom of its owner's library;  DIG_KIN {who}: the next card of
##                           that player's library that shares a card type with it is exiled;  CAST_KIN {link}: you may cast such a cheaper one from your hand
##   DIG_OUT {who, filter}   the first card like that of each of those libraries is exiled, the rest shuffled
##   PORTAL {target, n}      that player makes two face-down piles of the top n cards of your library: one is exiled, the other has a card for your hand
##   TWO_PILES {n, up, taken}   two piles of n cards, one of them face up (`up`: SECOND, or the CHOSEN one); an opponent chooses the one that is `taken`
##   SEMESTER {back}         the targets are exiled until the next end step and come back with one more counter
##   CAST_GAINS {query, keywords, text}   the spell just cast this way has those for as long as it's on the battlefield
##   COPY_LAST_CAST {n, slot}   copies of the spell just cast out of that target
##   MIND_SHARE {target, n}  that player exiles the top card of your library, you n of theirs: each may be played by who exiled it
##   TASTE {target, n}       that player reveals n cards of their hand, you choose one to be exiled
##   OFFERS                  the opponents secretly offer damage for one of the exiled cards
##   GUFF {slots}            those permanents go into their owners' libraries, their controllers cast the next nonland card of theirs for free
##   IMITATE {except}        token copies of the creatures on top of the libraries, or the spell returns to its owner's hand
##   SIFT                    an extra turn for whoever has the greatest mana value on top
##   KABOOM                  a nonland card off your library for each target, its mana value dealt to it
##   FIERY {target}         coins for as long as you win and dare
##   DISSECT {target, filter, count}   cards off that library until one like that or so many: it's yours for ~;  OBEY {target, n}: the same by milling creatures
##   HIDDEN, MISFORTUNE {cards}   everybody's secret number
##   TOY {most}              a secret number for an opponent to guess;  RIDDLE: whether the top card of your library is a land
##   TIMED {n}               the card just exiled is suspended with that many time counters
##   CRASH {target}          ~ is sacrificed on a roll of its mana value, for that much damage
##   LAY_SPELL {target}      an instant or sorcery card lies face down as a 3/3 creature;  COPY_NOTED: you may cast a copy of it
## Amounts (`value`): STILL_THERE (the card shown is still on top), BELCH, FOUND_MV, ROLL_STEP {steps}, MV_GAP.
## No class_name: preload it (KiteEffects.LinnetEffects).

const SiskinEffects := preload("res://engine/abilities/siskin_effects.gd")
const Later := preload("res://engine/abilities/play_effects.gd")

const KINDS := ["AMPLIFY", "HUES", "UNCAST", "DIG_KIN", "CAST_KIN", "DIG_OUT", "PORTAL", "TWO_PILES", "SEMESTER", "CAST_GAINS", "COPY_LAST_CAST", "MIND_SHARE", "TASTE", "OFFERS",
	"GUFF", "IMITATE", "SIFT", "KABOOM", "FIERY", "DISSECT", "OBEY", "HIDDEN", "MISFORTUNE", "TOY", "RIDDLE", "TIMED", "CRASH", "LAY_SPELL", "COPY_NOTED"]


static func handles(kind: String) -> bool:
	return kind in KINDS or SiskinEffects.handles(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if SiskinEffects.handles(str(fx.kind)):
		SiskinEffects.apply(ex, engine, entry, source, fx)
		return
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	var key := "%s_%d" % [str(fx.kind).to_lower(), entry.cursor]
	match str(fx.kind):
		"AMPLIFY":
			var dug := _dig(ex, engine, pid, func(o: GameObject) -> bool: return _is_kind(o, "creature"))
			var big: GameObject = dug[0]
			if big != null:
				var times := int(p["times"])
				_do(ex, engine, entry, source, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": [], "duration": "UNTIL_YOUR_NEXT_TURN",
					"base_pt": [engine.power_of(big) * times, engine.toughness_of(big) * times]})
			_bottom(engine, pid, dug[1] + ([big] if big != null else []), true)
		"HUES":
			_hues(ex, engine, entry, key)
		"UNCAST":
			_uncast(ex, engine, entry, p, key)
		"DIG_KIN":
			var kinds: Array = entry.ctx.get("uncast_types", [])
			var got: Array = []
			for who in ex._players_for(engine, entry, str(p["who"])):
				while not _in(engine, LIB, int(who)).is_empty():
					var top: GameObject = st.zones.move((_in(engine, LIB, int(who))[0] as GameObject).object_id, EX, int(who))
					if top != null and top.zone == EX and kinds.any(func(k: Variant) -> bool: return _is_kind(top, str(k))):
						got.append(top.object_id)
						break
			Later._just(engine, entry, got)
		"CAST_KIN":
			var event: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			if event == null or not (event.definition is CardDefinition):
				entry.choices[str(p["link"])] = false
				return
			_then(entry, [{"kind": "CAST_EXILED", "params": {"cards": "HANDS:CONTROLLER", "n": 1, "did_link": str(p["link"]),
				"filter": {"type_any": _types_now(event), "limits": {"mv_below": {"expr": "EVENT_MV"}}}}}])
		"DIG_OUT":
			var out: Array = []
			var like := Later._settled(ex, engine, entry, source, p.get("filter", {}))
			for who2 in ex._players_for(engine, entry, str(p["who"])):
				var hit: GameObject = _dig(ex, engine, int(who2), func(o: GameObject) -> bool: return Query._matches(o, ex._ref(entry, source), like))[0]
				var away: GameObject = st.zones.move(hit.object_id, EX, hit.owner_id) if hit != null else null
				if away != null and away.zone == EX:
					out.append(away.object_id)
				engine.shuffle_library(int(who2))
			Later._just(engine, entry, out)
		"PORTAL":
			_portal(ex, engine, entry, _seat(entry, p), int(p["n"]), key)
		"TWO_PILES":
			_piles_of(ex, engine, entry, source, p, key)
		"SEMESTER":
			_semester(ex, engine, entry, source, p)
		"CAST_GAINS":
			var cast: Array = entry.ctx.get("all_exiled", [])
			for e in (st.stack as MagicStack).entries:
				var on: GameObject = st.objects.get((e as StackEntry).object_id)
				if (e as StackEntry).kind != StackEntry.Kind.SPELL or on == null or not cast.has(on.linked_from) or not Query._matches(on, on, p.get("query", {})):
					continue
				var was: Variant = entry.ctx.get("object_id")
				entry.ctx["object_id"] = on.object_id
				_do(ex, engine, entry, source, "PUMP", {"trigger_object": true, "power": 0, "toughness": 0, "keywords": p["keywords"], "duration": "PERMANENT", "grant_text": str(p["text"])})
				if was == null:
					entry.ctx.erase("object_id")
				else:
					entry.ctx["object_id"] = was
		"COPY_LAST_CAST":
			var slot := int(p["slot"])
			var card_id := int(entry.targets[slot]) if slot < entry.targets.size() else 0
			for e2 in (st.stack as MagicStack).entries.duplicate():
				var it: GameObject = st.objects.get((e2 as StackEntry).object_id)
				if (e2 as StackEntry).kind == StackEntry.Kind.SPELL and it != null and card_id > 0 and it.linked_from == card_id:
					_then(entry, [{"kind": "COPY_ENTRY", "params": {"of": {"stack_id": (e2 as StackEntry).stack_id}, "n": int(p["n"])}}])
		"MIND_SHARE":
			_mind_share(ex, engine, entry, source, _seat(entry, p), int(p["n"]))
		"TASTE":
			_taste(ex, engine, entry, _seat(entry, p), ex._value(engine, entry, source, p["n"]), key)
		"OFFERS":
			_offers(ex, engine, entry, source, key)
		"GUFF":
			_guff(ex, engine, entry, p["slots"])
		"IMITATE":
			var any := false
			for seat in _seats(engine, st.active_player_id):
				var tops := _in(engine, LIB, int(seat))
				if tops.is_empty():
					continue
				var shown: GameObject = tops[0]
				_tell(engine, int(seat), "%s reveals %s." % [st.players[int(seat)].name, ex._name_of(engine, shown.object_id)])
				if _is_kind(shown, "creature"):
					any = true
					_do(ex, engine, entry, source, "CREATE_TOKEN", {"count": 1, "tapped": false, "copy_of": "ID_%d" % shown.object_id, "except": p["except"]})
			if not any:
				entry.ctx["hand_self"] = true
		"SIFT":
			var left := _seats(engine, st.active_player_id)
			while left.size() > 1 or entry.ctx.get(key, 0) == 0:
				entry.ctx[key] = 1
				var worth := {}
				for seat2 in left:
					var made := _exile_tops(ex, engine, entry, source, "PID_%d" % int(seat2), 1)
					if not made.is_empty():
						worth[seat2] = RulesEngine.mana_value(made[0])
				if worth.is_empty():
					return
				var most: int = worth.values().max()
				left = worth.keys().filter(func(i: Variant) -> bool: return int(worth[i]) == most)
			_do(ex, engine, entry, source, "EXTRA_TURN", {"n": 1, "who": "PID_%d" % int(left[0])})
		"KABOOM":
			var row: Array = []
			for i in entry.targets.size():
				if int(entry.targets[i]) == TargetingManager.NO_TARGET:
					continue
				row.append({"kind": "SHOW", "params": {"until": {"n": 1, "filter": {"not_type": "land"}}, "found": "found", "reveal": true, "tally": "shown"}})
				row.append({"kind": "DEAL_DAMAGE", "params": {"n": {"expr": "FOUND_MV"}, "target": i}})
				row.append({"kind": "SHOWN_PUT", "params": {"cards": "ALL", "to": "BOTTOM", "order": "ANY"}})
			_then(entry, row)
		"FIERY":
			_gambit(ex, engine, entry, source, int(p["target"]), key)
		"DISSECT":
			_dissect(ex, engine, entry, source, p)
		"OBEY":
			_obey(ex, engine, entry, source, p, key)
		"HIDDEN":
			var hid: Variant = _secret(ex, engine, entry, key, _seats(engine, st.active_player_id), "Secretly choose how many items you hide, 1 or more. You lose that much life, whoever hides the fewest half of what is left as well.", 1,
				func(i: int) -> int: return 2 + (entry.stack_id * 5 + i) % 3)
			if not (hid is Dictionary):
				return
			var few: int = (hid as Dictionary).values().min()
			for seat3 in hid:
				_do(ex, engine, entry, source, "LOSE_LIFE", {"n": int(hid[seat3]), "who": "PID_%d" % int(seat3)})
			for seat4 in hid:
				if int(hid[seat4]) == few:
					_do(ex, engine, entry, source, "LOSE_LIFE", {"n": (maxi(0, st.players[int(seat4)].life) + 1) / 2, "who": "PID_%d" % int(seat4)})
		"MISFORTUNE":
			var said: Variant = _secret(ex, engine, entry, key, _seats(engine, st.active_player_id), "Secretly choose a number, 0 or more. The highest one is dealt as damage to whoever chose it; all but the lowest get %d new cards for their hand." % int(p["cards"]), 0,
				func(i: int) -> int: return 0 if st.players[i].life < 8 else (entry.stack_id * 5 + i) % 5)
			if not (said is Dictionary):
				return
			var high: int = (said as Dictionary).values().max()
			var low: int = (said as Dictionary).values().min()
			for seat5 in said:
				if int(said[seat5]) == high:
					_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": high, "who": "PID_%d" % int(seat5)})
			var renew: Array = (said as Dictionary).keys().filter(func(i: Variant) -> bool: return int(said[i]) != low)
			for seat6 in renew:
				_do(ex, engine, entry, source, "DISCARD", {"all": true, "who": "PID_%d" % int(seat6)})
			for seat7 in renew:
				_do(ex, engine, entry, source, "DRAW", {"n": int(p["cards"]), "who": "PID_%d" % int(seat7)})
		"TOY":
			_toy(ex, engine, entry, source, int(p["most"]), key)
		"RIDDLE":
			_riddle(ex, engine, entry, source, key)
		"TIMED":
			for o in _exiled(engine, entry):
				(o as GameObject).counters["time"] = int((o as GameObject).counters.get("time", 0)) + int(p["n"])
				(o as GameObject).cast_mode = "suspend"
		"CRASH":
			var rolled := int(entry.ctx.get("die_result", 0))
			if source == null or source.zone != BF or rolled != RulesEngine.mana_value(source) or not engine.can_be_sacrificed(source):
				return
			_do(ex, engine, entry, source, "SACRIFICE", {"self": true})
			_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": rolled, "target": int(p["target"])})
		"LAY_SPELL":
			var card := _target(engine, entry, p)
			if card == null or card.zone != GY:
				return
			var noted: Variant = card.definition
			ex._carry_out(engine, entry, source, _effect("GRAVE_CARD_MOVE", {"target": int(p["target"]), "to": "BATTLEFIELD", "under_my_control": true, "enters_down": {"type_line": "Creature", "p": 3, "t": 3}}))
			var laid: GameObject = st.objects.get(int(entry.ctx.get("last_moved", 0)))
			if laid == null or laid.zone != BF or laid.definition != noted:
				return
			laid.marks["noted_def"] = noted
			laid.marks["exile if it would leave"] = true
			_do(ex, engine, entry, source, "PUMP", {"moved": true, "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT",
				"grant_text": "Whenever ~ deals combat damage to a player, you may cast a copy of the card noted for ~ without paying its mana cost."})
		"COPY_NOTED":
			var def: Variant = source.marks.get("noted_def") if source != null else null
			if not (def is CardDefinition):
				return
			var copy: GameObject = st.zones.make_spell_copy(pid, def as CardDefinition)
			if copy == null:
				return
			(entry.ctx.get_or_add("loose_copies", []) as Array).append(copy.object_id)
			_then(entry, [{"kind": "CAST_EXILED", "params": {"cards": "ID_%d" % copy.object_id, "n": 1}}])


static func _effect(kind: String, params: Dictionary) -> AbilityEffect:
	var one := AbilityEffect.new()
	one.kind = StringName(kind)
	one.params = params
	return one


## Everybody of `seats` says a number (CR 101.4: they become known together): {seat: number}, or null while somebody is still asked.
## `bot`: what a seat nobody plays says.
static func _secret(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, key: String, seats: Array, prompt: String, from: int, bot: Callable) -> Variant:
	var said := {}
	for i in seats:
		var ans := ex._ask(engine, entry, int(i), "%s_%d" % [key, int(i)], prompt, _numbers(from, _limit(engine, int(i), 20)), false)
		if ans.s == "paused":
			return null
		said[int(i)] = int(ans.value) if ans.s == "picked" else maxi(from, int(bot.call(int(i))))
	for j in said:
		_tell(engine, int(j), "%s chose %d." % [engine.state.players[int(j)].name, int(said[j])])
	return said


# --- Off the library --------------------------------------------------------------------------------------------------------------------------

static func _hues(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, key: String) -> void:
	var pid := entry.controller_id
	if not entry.ctx.has(key):
		var colors: Array = ["W", "U", "B", "R", "G"].filter(func(c: String) -> bool: return _of(engine, pid).any(func(o: GameObject) -> bool: return o.colors_now().has(c)))
		var seen: Array = []
		var spells := 0
		for o in _in(engine, LIB, pid):
			if spells >= colors.size():
				break
			seen.append(o.object_id)
			spells += 0 if _is_kind(o, "land") else 1
		entry.ctx[key] = {"hues": colors, "ids": seen}
		_tell(engine, pid, "%s reveals %s." % [engine.state.players[pid].name, _named(ex, engine, seen.map(func(i: int) -> GameObject: return engine.state.objects[i]))])
	var run: Dictionary = entry.ctx[key]
	var open: Array = (run["ids"] as Array).map(func(i: Variant) -> GameObject: return engine.state.objects.get(int(i)))
	var taken: Array = []
	var words := {"W": "white", "U": "blue", "B": "black", "R": "red", "G": "green"}
	for c in run["hues"]:
		var fit := _by_worth(engine, open.filter(func(o: GameObject) -> bool: return o != null and not taken.has(o) and o.colors_now().has(str(c))), true)
		var one: Variant = _pick(ex, engine, entry, pid, "%s_%s" % [key, str(c)], "Exile a %s card to cast this turn?" % str(words[c]), fit, true)
		if one is String:
			return
		if one is GameObject:
			taken.append(one)
	for t in taken:
		engine.state.zones.move((t as GameObject).object_id, EX, (t as GameObject).owner_id)
	engine.shuffle_library(pid)


## The spell the trigger is about leaves the stack (what it was stays known: `uncast_mv`, `uncast_types`).
static func _uncast(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary, key: String) -> void:
	var st := engine.state
	var link := str(p.get("link", ""))
	var event: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
	entry.ctx["uncast_types"] = _types_now(event) if event != null else []
	entry.ctx["uncast_mv"] = ex._value(engine, entry, null, {"expr": "EVENT_MV"})
	var spell: StackEntry = AbilityExecutor.StackEffects.on_stack(engine, int(entry.ctx.get("spell_stack_id", 0)))
	var on: GameObject = st.objects.get(spell.object_id) if spell != null else null
	if on == null or on.zone != EngineEnums.ZoneId.STACK:
		if link != "":
			entry.choices[link] = false
		return
	if bool(p.get("may", false)):
		var ans := ex._ask_yes_no(engine, entry, entry.controller_id, key, "Put %s on the bottom of its owner's library for the next nonland card of yours?" % ex._name_of(engine, on.object_id), [on.object_id])
		if ans.s == "paused":
			return
		## (a bot only gives up a cheap spell)
		var yes: bool = bool(ans.value) if ans.s == "picked" else RulesEngine.mana_value(on) <= 2
		entry.choices[link] = yes
		if not yes:
			return
	(st.stack as MagicStack).remove_by_stack_id(spell.stack_id)
	if str(p["to"]) == "BOTTOM":
		engine.put_library_bottom(on.object_id, on.owner_id)
	else:
		st.zones.move(on.object_id, EX, on.owner_id)


static func _portal(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, them: int, n: int, key: String) -> void:
	var pid := entry.controller_id
	var tops := _in(engine, LIB, pid).slice(0, n)
	if tops.size() < n or them < 0:
		return
	var piles: Variant = _two_piles(ex, engine, entry, them, key, tops)
	if not (piles is Array):
		return
	var sizes: Array = (piles as Array).map(func(l: Array) -> int: return l.size())
	var ans := ex._ask(engine, entry, pid, key + "_out", "Which face-down pile do you exile? You take a card of the other one.",
		[{"value": 0, "label": "The first pile (%d cards)" % int(sizes[0]), "detail": ""}, {"value": 1, "label": "The second pile (%d cards)" % int(sizes[1]), "detail": ""}], false)
	if ans.s == "paused":
		return
	var out := int(ans.value) if ans.s == "picked" else (0 if int(sizes[0]) < int(sizes[1]) else 1)
	var kept: Array = _by_worth(engine, (piles as Array)[1 - out], true)
	var mine: Variant = _pick(ex, engine, entry, pid, key + "_take", "Put which card into your hand?", kept, false)
	if mine is String:
		return
	for o in (piles as Array)[out]:
		engine.state.zones.move((o as GameObject).object_id, EX, pid)
	if mine is GameObject:
		engine.state.zones.move((mine as GameObject).object_id, HAND, pid)
	engine.shuffle_library(pid)


static func _piles_of(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, _source: GameObject, p: Dictionary, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	if not entry.ctx.has(key):
		var made: Array = [[], []]
		for i in 2:
			for _k in int(p["n"]):
				if _in(engine, LIB, pid).is_empty():
					break
				var gone: GameObject = st.zones.move((_in(engine, LIB, pid)[0] as GameObject).object_id, EX, pid)
				if gone != null and gone.zone == EX:
					gone.face_down = i == 0 or str(p["up"]) == "CHOSEN"
					gone.marks["looker"] = pid if str(p["up"]) == "CHOSEN" else -1
					(made[i] as Array).append(gone.object_id)
		entry.ctx[key] = made
	var piles: Array = (entry.ctx[key] as Array).map(func(l: Array) -> Array: return l.map(func(i: Variant) -> GameObject: return st.objects.get(int(i))).filter(func(o: Variant) -> bool: return o != null))
	var up := 1
	if str(p["up"]) == "CHOSEN":
		var which := ex._ask(engine, entry, pid, key + "_up", "Turn which pile face up? An opponent then chooses the one you get.",
			range(2).map(func(i: int) -> Dictionary: return {"value": i, "label": "Pile %d: %s" % [i + 1, _named(ex, engine, piles[i])], "detail": ""}), false)
		if which.s == "paused":
			return
		up = int(which.value) if which.s == "picked" else 0
		for o in piles[up]:
			(o as GameObject).face_down = false
	var them := engine.next_opponent(pid)
	var to_hand := str(p["taken"]) == "HAND"
	var says := "goes to their hand" if to_hand else "goes to their graveyard"
	var ans := ex._ask(engine, entry, them, key + "_opp", "Choose the pile that %s." % says, [{"value": up, "label": "Face up: %s" % _named(ex, engine, piles[up]), "detail": ""},
		{"value": 1 - up, "label": "The face-down pile (%d cards)" % (piles[1 - up] as Array).size(), "detail": ""}], false)
	if ans.s == "paused":
		return
	## (a bot goes by what it sees: a pile worth more than most goes where it does the least good)
	var dear: int = (piles[up] as Array).reduce(func(sum: int, o: GameObject) -> int: return sum + RulesEngine.mana_value(o), 0)
	var good := dear >= 3 * (piles[up] as Array).size()
	var one := int(ans.value) if ans.s == "picked" else (up if good != to_hand else 1 - up)
	for o in piles[one]:
		(o as GameObject).face_down = false
		st.zones.move((o as GameObject).object_id, HAND if to_hand else GY, (o as GameObject).owner_id)
	for o in piles[1 - one]:
		if to_hand:
			(o as GameObject).face_down = false
			st.zones.move((o as GameObject).object_id, GY, (o as GameObject).owner_id)
		else:
			(o as GameObject).marks["looker"] = pid
	entry.ctx["picked_ids"] = _ids(piles[1 - one]) if not to_hand else []


## (exiled until the next end step; `back`: that is now)
static func _semester(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	if p.has("back"):
		for id in p["back"]:
			var card: GameObject = st.objects.get(int(id))
			if card == null or card.zone != EX:
				continue
			var here: GameObject = st.zones.move(card.object_id, BF, card.owner_id)
			if here == null or here.zone != BF:
				continue
			if engine.is_creature_now(here):
				engine.add_counters(here, "+1/+1", 1)
			if engine.is_planeswalker_now(here):
				engine.add_counters(here, "loyalty", 1)
		return
	var out: Array = []
	for t in entry.targets:
		var o: GameObject = st.objects.get(int(t))
		if o == null or o.zone != BF:
			continue
		var gone: GameObject = st.zones.move(o.object_id, EX, o.owner_id)
		if gone != null and gone.zone == EX:
			out.append(gone.object_id)
	if not out.is_empty():
		_do(ex, engine, entry, source, "LATER", {"step": "END", "whose": "ANY", "ability": _next_time([{"kind": "SEMESTER", "params": {"back": out}}])})


static func _mind_share(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, them: int, n: int) -> void:
	if them < 0:
		return
	var pid := entry.controller_id
	for row in [[pid, 1, them], [them, n, pid]]:
		for _k in int(row[1]):
			var lib := _in(engine, LIB, int(row[0]))
			if lib.is_empty():
				break
			var gone: GameObject = engine.state.zones.move((lib[0] as GameObject).object_id, EX, int(row[0]))
			if gone == null or gone.zone != EX:
				continue
			gone.face_down = true
			gone.marks["looker"] = int(row[2])
			_do(ex, engine, entry, source, "PERMIT", {"cards": "ID_%d" % gone.object_id, "who": "PID_%d" % int(row[2]), "until": "EXILED", "any": "TYPE"})


static func _taste(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, them: int, n: int, key: String) -> void:
	if them < 0 or n <= 0:
		return
	var held := _by_worth(engine, _in(engine, HAND, them), false)
	var shown: Variant = held
	if held.size() > n:
		shown = _pick_many(ex, engine, entry, them, key, "Reveal %d cards of your hand" % n, held, n, true)
		if shown == null:
			return
	var one: Variant = _pick(ex, engine, entry, entry.controller_id, key + "_take", "Exile which of the revealed cards?", _by_worth(engine, shown, true), false)
	if one is String:
		return
	_tell(engine, them, "%s reveals %s." % [engine.state.players[them].name, _named(ex, engine, shown)])
	if one is GameObject:
		engine.state.zones.move((one as GameObject).object_id, EX, them)


static func _offers(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var foes := _seats(engine, pid).filter(func(i: Variant) -> bool: return int(i) != pid)
	var cards := _exiled(engine, entry, true).filter(func(o: GameObject) -> bool: return not _is_kind(o, "land"))
	var best: int = cards.reduce(func(most: int, o: GameObject) -> int: return maxi(most, RulesEngine.mana_value(o)), 0)
	if foes.is_empty():
		return
	var said: Variant = _secret(ex, engine, entry, key, foes, "Secretly choose a number, 0 or more. The highest one is dealt to you as damage, for one of these spells for free: %s" % _named(ex, engine, cards), 0,
		func(i: int) -> int: return mini(best, st.players[i].life / 6))
	if not (said is Dictionary):
		return
	var high: int = (said as Dictionary).values().max()
	var tied: Array = (said as Dictionary).keys().filter(func(i: Variant) -> bool: return int(said[i]) == high)
	var who := int(tied[0])
	if tied.size() > 1:
		var ans := ex._ask(engine, entry, pid, key + "_who", "Which opponent with the highest number?", tied.map(func(i: Variant) -> Dictionary: return {"value": int(i), "label": str(st.players[int(i)].name), "detail": ""}), false)
		if ans.s == "paused":
			return
		who = int(ans.value) if ans.s == "picked" else who
	if high > 0:
		_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": high, "who": "PID_%d" % who})
	_then(entry, [{"kind": "CAST_EXILED", "params": {"cards": "ALL", "n": 1, "who": "PID_%d" % who}}])


static func _guff(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, slots: Array) -> void:
	var st := engine.state
	var had: Array = []
	var owners: Array = []
	for i in slots:
		var o := _target(engine, entry, {"target": int(i)})
		if o == null or o.zone != BF:
			continue
		had.append(o.controller_id)
		if not owners.has(o.owner_id):
			owners.append(o.owner_id)
		st.zones.move(o.object_id, LIB, o.owner_id)
	for pid in owners:
		engine.shuffle_library(int(pid))
	var casts: Array = []
	for pid in _seats(engine, st.active_player_id):
		if not had.has(int(pid)):
			continue
		var dug := _dig(ex, engine, int(pid), func(o: GameObject) -> bool: return not _is_kind(o, "land"))
		if dug[0] != null:
			var gone: GameObject = st.zones.move((dug[0] as GameObject).object_id, EX, int(pid))
			if gone != null and gone.zone == EX:
				casts.append({"kind": "CAST_EXILED", "params": {"cards": "ID_%d" % gone.object_id, "n": 1, "who": "PID_%d" % int(pid)}})
		_bottom(engine, int(pid), dug[1], true)
	_then(entry, casts)


# --- Luck -------------------------------------------------------------------------------------------------------------------------------------

static func _gambit(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, target: int, key: String) -> void:
	var pid := entry.controller_id
	var run: Dictionary = entry.ctx.get_or_add(key, {"wins": 0, "flipped": 0})
	while true:
		if int(run["flipped"]) > 0:
			var more := ex._ask_yes_no(engine, entry, pid, "%s_%d" % [key, int(run["flipped"])], "%d won in a row. Flip again? Losing one loses it all." % int(run["wins"]))
			if more.s == "paused":
				return
			## (a bot stops at the first win when that kills, else at the second one)
			if not (bool(more.value) if more.s == "picked" else int(run["wins"]) < 2):
				break
		var won := engine.flip_coin(pid)
		run["flipped"] = int(run["flipped"]) + 1
		_tell(engine, pid, "%s %s the flip." % [engine.state.players[pid].name, "wins" if won else "loses"])
		if not won:
			return
		run["wins"] = int(run["wins"]) + 1
	var wins := int(run["wins"])
	_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": 3, "target": target})
	if wins >= 2:
		_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": 6, "who": "EACH_OPPONENT"})
	if wins >= 3:
		_do(ex, engine, entry, source, "DRAW", {"n": 9})
		_do(ex, engine, entry, source, "UNTAP_EACH", {"query": {"type": "land", "controller": "SOURCE_CONTROLLER"}})


static func _dissect(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	var them := _seat(entry, p)
	if them < 0:
		return
	var tops := _in(engine, LIB, them).slice(0, maxi(0, ex._value(engine, entry, source, p["count"])))
	var found: GameObject = null
	var seen: Array = []
	for o in tops:
		seen.append(o)
		if Query._matches(o, o, p["filter"]):
			found = o
			break
	_tell(engine, them, "%s reveals %s." % [st.players[them].name, _named(ex, engine, seen)])
	if found != null:
		st.zones.move(found.object_id, BF, entry.controller_id)
		if source != null and source.zone == BF and source.controller_id == entry.controller_id and engine.can_be_sacrificed(source):
			st.zones.sacrifice(source.object_id)
	for o in seen:
		if o != found:
			st.zones.move((o as GameObject).object_id, GY, them)


static func _obey(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, key: String) -> void:
	var st := engine.state
	var them := _seat(entry, p)
	if them < 0:
		return
	if not entry.ctx.has(key):
		var most := ex._value(engine, entry, source, p["n"])
		var got: Array = []
		var count := 0
		while count < most and got.is_empty() and not _in(engine, LIB, them).is_empty():
			var from: int = st.next_object_id
			_do(ex, engine, entry, source, "MILL", {"n": 1, "who": "PID_%d" % them})
			var fallen := _made_since(engine, from, GY).map(func(i: Variant) -> GameObject: return st.objects.get(int(i))).filter(func(o: GameObject) -> bool: return o != null and o.owner_id == them)
			count += fallen.size()
			got.append_array(_ids(fallen.filter(func(o: GameObject) -> bool: return _is_kind(o, "creature"))))
		entry.ctx[key] = got
	var list: Array = (entry.ctx[key] as Array).map(func(i: Variant) -> GameObject: return st.objects.get(int(i))).filter(func(o: GameObject) -> bool: return o != null and o.zone == GY)
	var one: Variant = _pick(ex, engine, entry, entry.controller_id, key, "Put which creature onto the battlefield under your control?", _by_worth(engine, list, true), false)
	if one is String or (entry.ctx[key] as Array).is_empty():
		return
	if source != null and source.zone == BF and source.controller_id == entry.controller_id and engine.can_be_sacrificed(source):
		st.zones.sacrifice(source.object_id)
	if one is GameObject:
		st.zones.move((one as GameObject).object_id, BF, entry.controller_id)


static func _toy(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, most: int, key: String) -> void:
	var pid := entry.controller_id
	var used: Array = source.marks.get("toy_numbers", []) if source != null else []
	var open: Array = range(1, most + 1).filter(func(i: int) -> bool: return not used.has(i))
	if open.is_empty():
		return
	var as_options := func(list: Array) -> Array: return list.map(func(i: int) -> Dictionary: return {"value": i, "label": str(i), "detail": ""})
	var mine := ex._ask(engine, entry, pid, key, "Secretly choose a number that hasn't been chosen. An opponent guesses it.", as_options.call(open), false)
	if mine.s == "paused":
		return
	if mine.s != "picked" and not entry.ctx.has(key):
		entry.ctx[key] = int(open[engine.state.rng.randi_range(0, open.size() - 1)])
	var number := int(mine.value) if mine.s == "picked" else int(entry.ctx[key])
	var foe := engine.next_opponent(pid)
	var guess := ex._ask(engine, entry, foe, key + "_guess", "Guess the number your opponent chose. Wrong, and you lose that much life. Chosen before: %s." % (", ".join(PackedStringArray(used.map(func(i: Variant) -> String: return str(i)))) if not used.is_empty() else "none"),
		as_options.call(range(1, most + 1)), false)
	if guess.s == "paused":
		return
	var said := int(guess.value) if guess.s == "picked" else int(open[engine.state.rng.randi_range(0, open.size() - 1)])
	if source != null:
		source.marks["toy_numbers"] = used + [number]
	_tell(engine, foe, "%s guessed %d. The number was %d." % [engine.state.players[foe].name, said, number])
	if said == number:
		_do(ex, engine, entry, source, "SACRIFICE", {"self": true})
		return
	_do(ex, engine, entry, source, "LOSE_LIFE", {"n": said, "who": "PID_%d" % foe})
	_do(ex, engine, entry, source, "DRAW", {"n": 1})


static func _riddle(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, key: String) -> void:
	var pid := entry.controller_id
	var tops := _in(engine, LIB, pid).slice(0, 2)
	var first: Variant = _pick(ex, engine, entry, pid, key, "Which card goes on top of your library?", tops, false)
	if first is String:
		return
	var said := ex._ask(engine, entry, pid, key + "_kind", "Choose land or nonland. An opponent guesses whether the top card of your library is that.",
		[{"value": "land", "label": "Land", "detail": ""}, {"value": "nonland", "label": "Nonland", "detail": ""}], false)
	if said.s == "paused":
		return
	var kind := str(said.value) if said.s == "picked" else ("nonland" if (entry.stack_id + engine.state.turn_number) % 2 == 0 else "land")
	var foe := engine.next_opponent(pid)
	var guess := ex._ask(engine, entry, foe, key + "_guess", "Is the top card of your opponent's library a %s card?" % kind, [{"value": "yes", "label": "Yes, it is", "detail": ""}, {"value": "no", "label": "No, it isn't", "detail": ""}], false)
	if guess.s == "paused":
		return
	var yes := str(guess.value) == "yes" if guess.s == "picked" else (engine.state.rng.randi_range(0, 99) < 40) == (kind == "land")
	if tops.is_empty():
		return
	if tops.size() == 2 and first == tops[1]:
		var lib: Zone = engine.state.zones.get_zone(LIB, pid)
		lib.object_ids.erase((first as GameObject).object_id)
		lib.object_ids.insert(0, (first as GameObject).object_id)
	var top: GameObject = _in(engine, LIB, pid)[0]
	_tell(engine, pid, "%s reveals %s." % [engine.state.players[pid].name, ex._name_of(engine, top.object_id)])
	if (_is_kind(top, "land") == (kind == "land")) == yes:
		_do(ex, engine, entry, source, "REMOVE_FROM_COMBAT", {"target": "SELF", "untap": false})
		return
	_do(ex, engine, entry, source, "DRAW", {"n": 1})
	_do(ex, engine, entry, source, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": ["Unblockable"], "duration": "END_OF_TURN"})


# --- Amounts ----------------------------------------------------------------------------------------------------------------------------------

static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	var st := engine.state
	var picked: Array = (entry.ctx.get("shown_picked", []) as Array).map(func(i: Variant) -> GameObject: return st.objects.get(int(i))).filter(func(o: Variant) -> bool: return o != null)
	match str(d.get("expr", "")):
		"STILL_THERE":
			var shown: Array = entry.ctx.get("shown", [])
			var lib := _in(engine, LIB, int(entry.ctx.get("shown_owner", entry.controller_id)))
			return 1 if not shown.is_empty() and not lib.is_empty() and (lib[0] as GameObject).object_id == int(shown[0]) else 0
		"BELCH":
			var others: int = (entry.ctx.get("shown", []) as Array).size() - picked.size()
			return others * (2 if picked.any(func(o: GameObject) -> bool: return _like(o, source, {"subtype": "Mountain"})) else 1)
		"FOUND_MV":
			return RulesEngine.mana_value(picked[0]) if not picked.is_empty() else 0
		"ROLL_STEP":
			var rolled := int(entry.ctx.get("die_result", 0))
			return 1 + (d["steps"] as Array).filter(func(s: Variant) -> bool: return rolled >= int(s)).size()
		"MV_GAP":
			var found := _exiled(engine, entry)
			return absi(int(entry.ctx.get("uncast_mv", 0)) - RulesEngine.mana_value(found[0])) if not found.is_empty() else 0
	return SiskinEffects.value(ex, engine, entry, source, d)
