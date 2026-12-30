extends RefCounted
## The effects DuneWords writes, asked by CrestEffects after its own:
##   SHOW_THOSE {}               the cards just exiled are shown cards now (PileEffects), still in exile
##   FROM_EXILE {filter}         you choose a card like that in exile, anyone's: it goes to the battlefield under its owner's control
##   RANDOM_AIM {target, copy}   that spell (and a copy of it, made first) gets new targets at random, never you or a permanent you control
##   NOTE_HOST {target, slot}    what the Equipment in slot `target` is attached to goes into `slot`
##   KINDS_OVER {query}          for each kind of counter among those permanents, one of that kind on one of the tokens just made
##   DEAREST_LOSE {tally}        whoever discarded the card worth most this way loses that much life (all of them, when they tie)
##   CASTERS_LOSE {n}            each opponent who cast a spell this turn with the name of the card FIND_IN found loses n life
##   BUY_OFF {}                  each opponent in turn order: the top card of your library is revealed; they may pay life equal to its mana
##                               value to have it exiled, or you put it into your hand
##   ONE_AT_A_TIME {}            you exile the top card of your library again and again: each time you may put it into your hand and stop,
##                               and two with the same name end it
##   GUESS_HAND {who}            that player says whether a card with the chosen name is in your hand (GUESSED_WRONG)
##   SPARED_BY_TAPS {tap, query, per}  each player taps any number of those creatures they control and chooses up to `per` of the lands for
##                               each; then every land like that nobody chose is destroyed
##   PICK_BY {from, kinds, to, may, total_power}  one card of each of the `kinds` {q, label, any} from there (GRAVEYARD, SHOWN, or TALLY:<key>),
##                               never the same card twice; all of them move together
## No class_name: preload it (AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.DuneEffects).
const MireEffects := preload("res://engine/abilities/mire_effects.gd")
const KINDS := ["SHOW_THOSE", "FROM_EXILE", "RANDOM_AIM", "NOTE_HOST", "KINDS_OVER", "DEAREST_LOSE", "CASTERS_LOSE", "BUY_OFF", "ONE_AT_A_TIME",
	"GUESS_HAND", "SPARED_BY_TAPS", "PICK_BY"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const EX := EngineEnums.ZoneId.EXILE
const HAND := EngineEnums.ZoneId.HAND
const LIB := EngineEnums.ZoneId.LIBRARY


static func handles(kind: String) -> bool:
	return kind in KINDS or MireEffects.handles(kind)


static func _name(o: GameObject) -> String:
	return (o.definition as CardDefinition).name if o != null and o.definition is CardDefinition else ""


static func _options_of(ex: AbilityExecutor, engine: RulesEngine, list: Array) -> Array:
	return list.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id))


static func _dearest(list: Array) -> GameObject:
	var best: GameObject = null
	for o in list:
		if best == null or RulesEngine.mana_value(o) > RulesEngine.mana_value(best):
			best = o
	return best


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if MireEffects.handles(str(fx.kind)):
		MireEffects.apply(ex, engine, entry, source, fx)
		return
	var pid := entry.controller_id
	var st := engine.state
	var p := fx.params
	match str(fx.kind):
		"SHOW_THOSE":
			entry.ctx["shown"] = (entry.ctx.get("just_exiled", []) as Array).duplicate()
			entry.ctx["shown_picked"] = []
			entry.ctx["shown_zone"] = EX
			entry.ctx["shown_owner"] = pid
		"FROM_EXILE":
			var there: Array = []
			for i in st.players.size():
				for id in st.zones.get_zone(EX, i).object_ids:
					var c: GameObject = st.objects.get(id)
					## (a face-down card in exile has no name)
					if c != null and not c.face_down and not c.spell_copy and Query._matches(c, c, p["filter"]):
						there.append(c)
			if there.is_empty():
				return
			var ans := ex._ask(engine, entry, pid, "from_exile_%d" % entry.cursor, "Return which card to the battlefield?", _options_of(ex, engine, there)) if there.size() > 1 else {"s": "auto"}
			if ans.s == "paused":
				return
			var mine := there.filter(func(o: GameObject) -> bool: return o.owner_id == pid)
			var back: GameObject = st.objects.get(int(ans.value)) if ans.s == "picked" else (mine[0] if not mine.is_empty() else there[0])
			var now: GameObject = st.zones.move(back.object_id, BF, back.owner_id)
			if now != null:
				entry.ctx["last_moved"] = now.object_id
		"RANDOM_AIM":
			_random_aim(engine, entry, source, p)
		"NOTE_HOST":
			var at := int(p["target"])
			var gear: GameObject = st.objects.get(int(entry.targets[at])) if at < entry.targets.size() else null
			while entry.targets.size() <= int(p["slot"]):
				entry.targets.append(TargetingManager.NO_TARGET)
			var on: GameObject = st.objects.get(gear.attached_to) if gear != null and gear.attached_to != 0 else null
			entry.targets[int(p["slot"])] = on.object_id if on != null and on.zone == BF and engine.is_creature_now(on) else TargetingManager.NO_TARGET
		"KINDS_OVER":
			_kinds_over(ex, engine, entry, source, p)
		"DEAREST_LOSE":
			var gone: Array = (entry.ctx.get("tally_" + str(p["tally"]), []) as Array).filter(func(o: Variant) -> bool: return o is GameObject)
			var top := _dearest(gone)
			if top == null:
				return
			var worth := RulesEngine.mana_value(top)
			for i in st.players.size():
				if gone.any(func(o: GameObject) -> bool: return o.owner_id == i and RulesEngine.mana_value(o) == worth):
					_do(ex, engine, entry, source, "LOSE_LIFE", {"n": worth, "who": "PID_%d" % i})
		"CASTERS_LOSE":
			var found: Array = entry.ctx.get("looked", [])
			var its := _name(st.objects.get(int(found[0]))) if not found.is_empty() else ""
			for who in ex._players_for(engine, entry, "EACH_OPPONENT"):
				if its != "" and (st.players[int(who)] as PlayerState).spells_cast.any(func(o: GameObject) -> bool: return Query.called(o).to_lower() == its.to_lower()):
					_do(ex, engine, entry, source, "LOSE_LIFE", {"n": int(p["n"]), "who": "PID_%d" % int(who)})
		"BUY_OFF":
			_buy_off(ex, engine, entry)
		"ONE_AT_A_TIME":
			_one_at_a_time(ex, engine, entry)
		"GUESS_HAND":
			var seats: Array = ex._players_for(engine, entry, str(p["who"]))
			if seats.is_empty():
				return
			var said := str(entry.ctx.get("named", ""))
			var held: Array = Array(st.zones.get_zone(HAND, pid).object_ids).map(func(id: int) -> String: return _name(st.objects.get(id)).to_lower())
			var guess := ex._ask_yes_no(engine, entry, int(seats[0]), "guess_%d" % entry.cursor, "Is a card named %s in %s's hand?" % [said, str(st.players[pid].name)])
			if guess.s == "paused":
				return
			## (a bot can only guess: it can't see the hand)
			var yes := bool(guess.value) if guess.s != "auto" else st.rng.randi_range(0, 1) == 1
			ex._note(engine, int(seats[0]), "%s guesses that %s %s in hand." % [str(st.players[int(seats[0])].name), said, "is" if yes else "isn't"])
			entry.ctx["guessed_wrong"] = yes != held.has(said.to_lower())
		"SPARED_BY_TAPS":
			_spared_by_taps(ex, engine, entry, source, p)
		"PICK_BY":
			_pick_by(ex, engine, entry, source, p)


static func _do(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, kind: String, params: Dictionary) -> void:
	var one := AbilityEffect.new()
	one.kind = StringName(kind)
	one.params = params
	ex._apply(engine, entry, source, one)


## "Copy it, then reselect the targets at random for the spell and the copy. The new targets can't be you or a permanent you control."
static func _random_aim(engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var at := int(p["target"])
	var spell := AbilityExecutor.StackEffects.on_stack(engine, int(entry.targets[at])) if at < entry.targets.size() else null
	if spell == null:
		return
	var both: Array = [spell]
	if bool(p.get("copy", false)):
		both.push_front(AbilityExecutor.StackEffects.copy_entry(engine, spell, entry.controller_id, true))
	for e in both:
		var one := e as StackEntry
		if one == null or one.targets.size() != one.target_slots.size():
			continue
		var old: Array = one.targets.duplicate()
		var now: Array = []
		for i in old.size():
			var open: Array = [] if int(old[i]) == TargetingManager.NO_TARGET or not (one.target_slots[i] is Dictionary) else \
				AbilityExecutor.StackEffects._options(engine, one, i, now, {}, source).filter(func(t: int) -> bool: return not _is_yours(engine, t, entry.controller_id))
			now.append(int(old[i]) if open.is_empty() else int(open[engine.state.rng.randi_range(0, open.size() - 1)]))
		one.targets = now
		AbilityExecutor.StackEffects._new_aim(engine, one, old)


static func _is_yours(engine: RulesEngine, tid: int, pid: int) -> bool:
	if TargetingManager.decode_player(tid) >= 0:
		return TargetingManager.decode_player(tid) == pid
	var o: GameObject = engine.state.objects.get(tid)
	return o != null and o.zone == BF and o.controller_id == pid


## "Then for each kind of counter among creatures you control, put a counter of that kind on either of those tokens."
static func _kinds_over(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var toks: Array = (entry.ctx.get("created_ids", []) as Array).map(func(id: Variant) -> GameObject: return engine.state.objects.get(int(id))) \
		.filter(func(o: GameObject) -> bool: return o != null and o.zone == BF)
	if toks.is_empty():
		return
	var kinds: Array = []
	for o in ex._each(engine, entry, source, p["query"]):
		for n in (o as GameObject).counters:
			if int((o as GameObject).counters[n]) > 0 and not kinds.has(str(n)):
				kinds.append(str(n))
	kinds.sort()
	var plan: Array = []
	for n in kinds:
		var ans := ex._ask(engine, entry, entry.controller_id, "kind_over_%d_%s" % [entry.cursor, n], "Put a %s counter on which of them?" % n, _options_of(ex, engine, toks)) if toks.size() > 1 else {"s": "auto"}
		if ans.s == "paused":
			return
		plan.append([int(ans.value) if ans.s == "picked" else (toks[0] as GameObject).object_id, n])
	for row in plan:
		engine.add_counters(engine.state.objects[int(row[0])], str(row[1]), 1, entry.controller_id)


## "Repeat the following process for each opponent in turn order. Reveal the top card of your library. That player may pay life equal to that
## card's mana value. If they do, exile that card. Otherwise, put it into your hand."
static func _buy_off(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> void:
	var pid := entry.controller_id
	var n := engine.state.players.size()
	var key := "buy_%d" % entry.cursor
	while int(entry.ctx.get(key, 1)) < n:
		var step := int(entry.ctx.get(key, 1))
		var them := (pid + step) % n
		var lib: Zone = engine.state.zones.get_zone(LIB, pid)
		if engine.state.players[them].lost or lib.object_ids.is_empty():
			entry.ctx[key] = step + 1
			continue
		var card: GameObject = engine.state.objects[lib.object_ids[0]]
		var worth := RulesEngine.mana_value(card)
		if not entry.ctx.has("%s_%d" % [key, step]):
			entry.ctx["%s_%d" % [key, step]] = true
			ex._note(engine, pid, "%s reveals %s." % [str(engine.state.players[pid].name), _name(card)])
		var pays := false
		if engine.state.players[them].life >= worth:
			var ans := ex._ask_yes_no(engine, entry, them, "%s_pay_%d" % [key, step], "Pay %d life to have %s exiled? Otherwise %s puts it into their hand." % [worth, _name(card), str(engine.state.players[pid].name)], [card.object_id])
			if ans.s == "paused":
				return
			pays = bool(ans.value) if ans.s != "auto" else (worth > 0 and worth <= 4 and engine.state.players[them].life > 10 + worth)
		entry.ctx[key] = step + 1
		if pays:
			engine.pay_life(them, worth)
			engine.state.zones.move(card.object_id, EX, card.owner_id)
		else:
			engine.state.zones.move(card.object_id, HAND, card.owner_id)


## Tainted Pact: "Exile the top card of your library. You may put that card into your hand unless it has the same name as another card exiled
## this way. Repeat this process until you put a card into your hand or you exile two cards with the same name, whichever comes first."
static func _one_at_a_time(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> void:
	var pid := entry.controller_id
	var key := "pact_%d" % entry.cursor
	var names: Array = entry.ctx.get_or_add(key, [])
	while true:
		var id := int(entry.ctx.get(key + "_now", 0))
		if id == 0:
			var lib: Zone = engine.state.zones.get_zone(LIB, pid)
			if lib.object_ids.is_empty():
				return
			var gone: GameObject = engine.state.zones.move(int(lib.object_ids[0]), EX, pid)
			if gone == null:
				return
			var its := _name(gone)
			ex._note(engine, pid, "%s exiles %s." % [str(engine.state.players[pid].name), its])
			if names.has(its):
				return
			names.append(its)
			id = gone.object_id
			entry.ctx[key + "_now"] = id
		var card: GameObject = engine.state.objects.get(id)
		var ans := ex._ask_yes_no(engine, entry, pid, "%s_%d" % [key, names.size()], "Put %s into your hand? Otherwise the next card is exiled." % _name(card), [id])
		if ans.s == "paused":
			return
		entry.ctx.erase(key + "_now")
		## (the bot takes the first card that isn't a land, and any card once it has gone deep)
		if bool(ans.value) if ans.s != "auto" else (not (card.definition as CardDefinition).is_land() or names.size() >= 6):
			engine.state.zones.move(id, HAND, pid)
			return


## "Each player may tap any number of untapped white creatures they control. For each creature tapped this way, that player chooses up to two
## Plains. Then destroy all Plains that weren't chosen this way by any player." (Raiding Party)
static func _spared_by_taps(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	var key := "spare_%d" % entry.cursor
	var state: Dictionary = entry.ctx.get_or_add(key, {"tapped": {}, "kept": []})
	var n := st.players.size()
	for i in n:
		var seat := (entry.controller_id + i) % n
		if st.players[seat].lost:
			continue
		var lands: Array = ex._each(engine, entry, source, p["query"]).filter(func(o: GameObject) -> bool: return not (state["kept"] as Array).has(o.object_id))
		var held := lands.filter(func(o: GameObject) -> bool: return o.controller_id == seat).size()
		if not (state["tapped"] as Dictionary).has(seat):
			var able: Array = ex._each(engine, entry, source, p["tap"]).filter(func(o: GameObject) -> bool: return o.controller_id == seat and not o.tapped)
			var picked: Array = []
			while picked.size() < able.size():
				var open := able.filter(func(o: GameObject) -> bool: return not picked.has(o))
				var ans := ex._ask(engine, entry, seat, "%s_tap_%d_%d" % [key, seat, picked.size()], "Tap a creature to save up to %d lands? (%d tapped so far)" % [int(p["per"]), picked.size()], _options_of(ex, engine, open), true)
				if ans.s == "paused":
					return
				if ans.s == "picked":
					picked.append(st.objects[int(ans.value)])
				elif ans.s == "auto" and picked.size() * int(p["per"]) < held:
					picked.append(open[0])
				else:
					break
			for o in picked:
				(o as GameObject).tapped = true
			state["tapped"][seat] = picked.size()
		var may := int(state["tapped"][seat]) * int(p["per"])
		var saved: Array = state.get_or_add("saved_%d" % seat, [])
		if state.has("done_%d" % seat):
			continue
		while saved.size() < may:
			var left := lands.filter(func(o: GameObject) -> bool: return not saved.has(o.object_id))
			if left.is_empty():
				break
			var keep := ex._ask(engine, entry, seat, "%s_keep_%d_%d" % [key, seat, saved.size()], "Save which land? (%d of %d)" % [saved.size() + 1, may], _options_of(ex, engine, left), true)
			if keep.s == "paused":
				state["saved_%d" % seat] = []
				return
			var own := left.filter(func(o: GameObject) -> bool: return o.controller_id == seat)
			if keep.s == "picked":
				saved.append(int(keep.value))
			elif keep.s == "auto" and not own.is_empty():
				saved.append((own[0] as GameObject).object_id)
			else:
				break
		state["done_%d" % seat] = true
		(state["kept"] as Array).append_array(saved)
	for o in ex._each(engine, entry, source, p["query"]):
		if not (state["kept"] as Array).has((o as GameObject).object_id):
			engine.destroy_permanent(o)


## One card of each kind, never the same one twice ("For each permanent type, return up to one card of that type from your graveyard to the
## battlefield."); a kind with `any` takes as many as wanted. total_power: that much power together at most.
static func _pick_by(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var from := str(p.get("from", "GRAVEYARD"))
	var there: Array = []
	if from == "GRAVEYARD":
		there = Array(st.zones.get_zone(GY, pid).object_ids).map(func(id: int) -> GameObject: return st.objects.get(id))
	elif from == "SHOWN":
		there = AbilityExecutor.PileEffects.cards(engine, entry, "LEFT")
	else:
		## (the cards discarded this way, where they are now)
		for was in entry.ctx.get("tally_" + from.get_slice(":", 1), []):
			for id in st.zones.get_zone(GY, pid).object_ids:
				var c: GameObject = st.objects.get(id)
				if c != null and was is GameObject and (c == was or c.linked_from == (was as GameObject).object_id):
					there.append(c)
	var to := str(p.get("to", "HAND"))
	var most_power := ex._value(engine, entry, source, p["total_power"]) if p.has("total_power") else 1000000
	var picked: Array = []
	var kinds: Array = p["kinds"] if p["kinds"] is Array else _spell_types(engine, pid)
	for k in kinds.size():
		var kind: Dictionary = kinds[k]
		while true:
			var used := 0
			for o in picked:
				used += _power(o)
			var open: Array = there.filter(func(o: GameObject) -> bool:
				return o != null and not picked.has(o) and not (bool(kind.get("other", false)) and entry.source_id in [o.object_id, o.linked_from]) and used + _power(o) <= most_power \
					and Query._matches(o, source if source != null else o, kind["q"]))
			if open.is_empty():
				break
			var ans := ex._ask(engine, entry, pid, "pick_by_%d_%d_%d" % [entry.cursor, k, picked.size()], "Choose %s%s (or none)." % [str(kind.get("label", "a card")),
				" to put onto the battlefield" if to == "BATTLEFIELD" else ""], _options_of(ex, engine, open), not bool(p.get("must", false)))
			if ans.s == "paused":
				return
			if ans.s == "declined":
				break
			picked.append(st.objects[int(ans.value)] if ans.s == "picked" else _dearest(open))
			if not bool(kind.get("any", false)):
				break
	(entry.ctx.get_or_add("tally_returned", []) as Array).append_array(picked)
	for o in picked:
		var card := o as GameObject
		(entry.ctx.get("shown", []) as Array).erase(card.object_id)
		var now: GameObject = st.zones.move(card.object_id, {"HAND": HAND, "BATTLEFIELD": BF, "GRAVEYARD": GY}[to], card.owner_id)
		if now != null:
			entry.ctx["last_moved"] = now.object_id


static func _power(o: GameObject) -> int:
	return int((o.definition as CardDefinition).power) if o != null and o.definition is CardDefinition and str((o.definition as CardDefinition).power).is_valid_int() else 0


## The card types among noncreature spells that player has cast this turn, as kinds for PICK_BY.
static func _spell_types(engine: RulesEngine, pid: int) -> Array:
	var out: Array = []
	for t in ["artifact", "battle", "enchantment", "instant", "kindred", "planeswalker", "sorcery"]:
		if (engine.state.players[pid] as PlayerState).spells_cast.any(func(o: GameObject) -> bool:
				var said := str((o.definition as CardDefinition).type_line).to_lower() if o.definition is CardDefinition else ""
				return said.contains(t) and not said.contains("creature")):
			out.append({"q": {"type": t}, "label": "%s %s card" % ["an" if t[0] in ["a", "e", "i"] else "a", t]})
	return out


## Amounts DuneWords writes, null for others: MADE {query} (tokens this made that are like that), RANDOM {min, max}, GUESSED_WRONG (1 when
## GUESS_HAND's guess was wrong).
static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	match str(d.get("expr", "")):
		"MADE":
			return (entry.ctx.get("created_ids", []) as Array).filter(func(id: Variant) -> bool:
				var o: GameObject = engine.state.objects.get(int(id))
				return o != null and Query._matches(o, o, d["query"])).size()
		"RANDOM":
			return engine.state.rng.randi_range(int(d["min"]), int(d["max"]))
		"GUESSED_WRONG":
			return 1 if bool(entry.ctx.get("guessed_wrong", false)) else 0
	return MireEffects.value(ex, engine, entry, source, d)
