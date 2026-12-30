extends RefCounted
## The effects MireWords writes, asked by DuneEffects after its own:
##   COIN_DUEL {win, lose, cost}  flip a coin: won, the permanent in slot `win` is destroyed; lost, you may pay `cost` to flip again, or the one in
##                               slot `lose` is
##   RETURN_SACKED {counters}    the card of what was sacrificed just now comes back under its owner's control with those counters
##   NOTE_YARDS {}               the cards now in the graveyards are remembered; YARDS_BACK {filter}: those like that, still there, all come back,
##                               each under its owner's control
##   EXILE_DISCARDED {filter, tally}  the card discarded just now is exiled from the graveyard when it's like that (LAST_MOVED)
##   FUSED_COPY {subtype}        a creature of each opponent, you choose; one token copying one of them with their total power and toughness
##   NOTE_SEATS {query}          how many such permanents each player controls, and their total power (SEATS_HAD); SEAT_TOKENS {spec, counter}: each
##                               player gets that token with that many counters
##   SHARE_OUT {}                each opponent gets one of the permanents that just landed, you choose which
##   DIG_FOR_NAME {who}          that player reveals cards until the named one: it stays on top, the rest go to the graveyard; none, they shuffle
##   SYMBOL_DRAW {n, min}        the top card of your library goes to your hand; revealed, with `min` colored symbols, for n mana of its colors
##   MAY_FLIP {}                 you may transform the double-faced permanent that just landed
##   FREE_TOP {}                 shuffle was before; the top card may be played for free this turn while it stays on top
##   NOTE_CAP {target}           how much there is to lose: life, loyalty or toughness (CAPPED)
##   REBLOCK {target}            that blocker leaves combat, what only it blocked is unblocked, and it blocks another attacker you choose
##   AVENGE {life, no_regen}     each creature that dealt damage to the source this turn is destroyed unless its controller pays that much life
##   ENERGY_OR_LOSE {target}     you sacrifice it unless you pay energy equal to its mana value
##   TOPS_LIKE {link}            each opponent reveals the top card of their library: does one share a card type with the event's spell?
##   HOLD_CARD {may, filter, n, name, less}  you exile a card from your hand with time counters equal to its mana value; it's cast like a suspended
##                               card when the last one goes, but loses none at upkeep. With `name`: n of those counters, one less each of your
##                               upkeeps (KeywordRules._suspend_tick), then you may cast it for `less` less
##   LEND_CARD {}                the creature the event is about may copy and cast the card just exiled whenever it hits a player
##   SAIL {} / SAIL_ON {}        the source sails off into exile; each time it's asked: another voyage counter, or back home with that many counters
##                               and cards
##   BREACH {} / BREACH_BACK {}  the cards just exiled come back one by one, one of the active player's own each upkeep
##   DRESSED_OUT {} / DRESSED_BACK {}  the enchanted creature leaves with all its Auras, and comes back with them attached
##   TICK_OTHERS {}              a time counter off each card you own in exile but the one just put there
## No class_name: preload it (AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.DuneEffects.MireEffects).
const KINDS := ["COIN_DUEL", "RETURN_SACKED", "NOTE_YARDS", "YARDS_BACK", "EXILE_DISCARDED", "FUSED_COPY", "NOTE_SEATS", "SEAT_TOKENS", "SHARE_OUT",
	"DIG_FOR_NAME", "SYMBOL_DRAW", "MAY_FLIP", "FREE_TOP", "NOTE_CAP", "REBLOCK", "AVENGE", "ENERGY_OR_LOSE", "TOPS_LIKE", "HOLD_CARD", "LEND_CARD", "SAIL", "SAIL_ON",
	"BREACH", "BREACH_BACK", "DRESSED_OUT", "DRESSED_BACK", "TICK_OTHERS"]
const LarkEffects := preload("res://engine/abilities/lark_effects.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const EX := EngineEnums.ZoneId.EXILE
const HAND := EngineEnums.ZoneId.HAND
const LIB := EngineEnums.ZoneId.LIBRARY


static func handles(kind: String) -> bool:
	return kind in KINDS or LarkEffects.handles(kind)


static func _name(o: GameObject) -> String:
	return (o.definition as CardDefinition).name if o != null and o.definition is CardDefinition else ""


static func _options_of(ex: AbilityExecutor, engine: RulesEngine, list: Array) -> Array:
	return list.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id))


static func _do(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, kind: String, params: Dictionary) -> void:
	var one := AbilityEffect.new()
	one.kind = StringName(kind)
	one.params = params
	ex._apply(engine, entry, source, one)


## The permanent (or nothing) in that target slot.
static func _aimed(engine: RulesEngine, entry: StackEntry, slot: int) -> GameObject:
	var o: GameObject = engine.state.objects.get(int(entry.targets[slot])) if slot >= 0 and slot < entry.targets.size() else null
	return o if o != null and o.zone == BF else null


static func _cards_in(engine: RulesEngine, zone: int, pid: int) -> Array:
	return Array(engine.state.zones.get_zone(zone, pid).object_ids).map(func(id: int) -> GameObject: return engine.state.objects.get(id)).filter(func(o: GameObject) -> bool: return o != null)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var st := engine.state
	var p := fx.params
	if LarkEffects.handles(str(fx.kind)):
		LarkEffects.apply(ex, engine, entry, source, fx)
		return
	match str(fx.kind):
		"COIN_DUEL":
			_coin_duel(ex, engine, entry, p)
		"RETURN_SACKED":
			var sacked: Array = entry.ctx.get("sac_objs", [])
			if sacked.is_empty():
				return
			var was: GameObject = sacked[-1]
			for c in _cards_in(engine, GY, was.owner_id):
				if (c as GameObject).linked_from == was.object_id:
					var back: GameObject = st.zones.move((c as GameObject).object_id, BF, was.owner_id)
					if back != null:
						entry.ctx["last_moved"] = back.object_id
						for n in p["counters"]:
							engine.add_counters(back, str(n), int(p["counters"][n]), pid)
					return
		"NOTE_YARDS":
			var ids: Array = []
			for i in st.players.size():
				ids.append_array(Array(st.zones.get_zone(GY, i).object_ids))
			entry.ctx["yards"] = ids
		"YARDS_BACK":
			var those: Array = []
			for i in st.players.size():
				those.append_array(_cards_in(engine, GY, i).filter(func(c: GameObject) -> bool:
					return (entry.ctx.get("yards", []) as Array).has(c.object_id) and Query._matches(c, c, p["filter"])))
			for c in those:
				st.zones.move((c as GameObject).object_id, BF, (c as GameObject).owner_id)
		"EXILE_DISCARDED":
			for was in entry.ctx.get("tally_" + str(p["tally"]), []):
				for c in _cards_in(engine, GY, pid):
					var card := c as GameObject
					if was is GameObject and (card == was or card.linked_from == (was as GameObject).object_id) and Query._matches(card, card, p["filter"]):
						var gone: GameObject = st.zones.move(card.object_id, EX, pid)
						entry.ctx["last_moved"] = gone.object_id if gone != null else 0
						return
		"FUSED_COPY":
			_fused_copy(ex, engine, entry, source, p)
		"NOTE_SEATS":
			var had := {}
			for o in ex._each(engine, entry, source, p["query"]):
				var row: Dictionary = had.get_or_add((o as GameObject).controller_id, {"n": 0, "power": 0})
				row["n"] = int(row["n"]) + 1
				row["power"] = int(row["power"]) + (engine.power_of(o) if engine.is_creature_now(o) else 0)
			entry.ctx["seats_had"] = had
		"SEAT_TOKENS":
			var each: Dictionary = entry.ctx.get("seats_had", {})
			for i in st.players.size():
				var seat := (pid + i) % st.players.size()
				if st.players[seat].lost:
					continue
				var before: Array = (entry.ctx.get("created_ids", []) as Array).duplicate()
				_do(ex, engine, entry, source, "CREATE_TOKEN", {"spec": p["spec"], "count": 1, "tapped": false, "for": "PID_%d" % seat})
				var n := int((each.get(seat, {}) as Dictionary).get("power", 0))
				for id in entry.ctx.get("created_ids", []):
					if n > 0 and not before.has(id) and st.objects.has(int(id)):
						engine.add_counters(st.objects[int(id)], str(p["counter"]), n, seat)
		"SHARE_OUT":
			_share_out(ex, engine, entry, source)
		"DIG_FOR_NAME":
			for who in ex._players_for(engine, entry, str(p["who"])):
				_dig_for_name(ex, engine, entry, int(who))
		"SYMBOL_DRAW":
			_symbol_draw(ex, engine, entry, source, p)
		"MAY_FLIP":
			var here: GameObject = st.objects.get(int(entry.ctx.get("last_moved", 0)))
			if here == null or here.zone != BF or not (here.definition is CardDefinition) or (here.definition as CardDefinition).back_face == null:
				return
			var turn := ex._ask_yes_no(engine, entry, pid, "flip_%d" % entry.cursor, "Transform %s?" % _name(here), [here.object_id])
			if turn.s == "paused":
				return
			if turn.s != "auto" and bool(turn.value):
				KeywordActions.transform(engine, here)
		"FREE_TOP":
			var lib: Zone = st.zones.get_zone(LIB, pid)
			if lib.object_ids.is_empty():
				return
			var top: GameObject = st.objects[lib.object_ids[0]]
			ex._note(engine, pid, "%s reveals %s and may play it for free this turn while it stays on top of their library." % [str(st.players[pid].name), _name(top)])
			(top.marks.get_or_add("permits", []) as Array).append({"pid": pid, "until": "TOP", "turn": st.turn_number, "source": entry.source_id, "holder": pid, "free": true})
		"NOTE_CAP":
			var slot := int(p["target"])
			var tid := int(entry.targets[slot]) if slot < entry.targets.size() else TargetingManager.NO_TARGET
			var face := TargetingManager.decode_player(tid)
			var o: GameObject = st.objects.get(tid)
			var cap := 0
			if face >= 0:
				cap = st.players[face].life
			elif o != null and o.zone == BF:
				cap = engine.toughness_of(o) if engine.is_creature_now(o) else int(o.counters.get("loyalty", 0))
			entry.ctx["cap"] = maxi(0, cap)
		"REBLOCK":
			_reblock(ex, engine, entry, p)
		"AVENGE":
			_avenge(ex, engine, entry, source, p)
		"ENERGY_OR_LOSE":
			## (`created`: the token this ability made)
			var it: GameObject = _aimed(engine, entry, int(p["target"])) if p.has("target") else st.objects.get(int((Array(entry.ctx.get("created_ids", [])) + [0])[0]))
			if it == null or it.zone != BF:
				return
			var price := RulesEngine.mana_value(it)
			var pays := false
			if st.players[pid].energy >= price:
				var ans := ex._ask_yes_no(engine, entry, pid, "keep_%d" % entry.cursor, "Pay %d {E} to keep %s? Otherwise you sacrifice it." % [price, _name(it)], [it.object_id])
				if ans.s == "paused":
					return
				pays = ans.s == "auto" or bool(ans.value)
			if pays:
				st.players[pid].energy -= price
			elif it.controller_id == pid and engine.can_be_sacrificed(it):
				st.zones.sacrifice(it.object_id)
		"TOPS_LIKE":
			var spell: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			var line := str((spell.definition as CardDefinition).type_line).to_lower() if spell != null and spell.definition is CardDefinition else ""
			var kinds: Array = ["artifact", "battle", "creature", "enchantment", "instant", "kindred", "land", "planeswalker", "sorcery"].filter(func(t: String) -> bool: return line.contains(t))
			var hit := false
			for who in ex._players_for(engine, entry, "EACH_OPPONENT"):
				var pile: Zone = st.zones.get_zone(LIB, int(who))
				if pile.object_ids.is_empty():
					continue
				var card: GameObject = st.objects[pile.object_ids[0]]
				ex._note(engine, int(who), "%s reveals %s." % [str(st.players[int(who)].name), _name(card)])
				hit = hit or kinds.any(func(t: String) -> bool: return str((card.definition as CardDefinition).type_line).to_lower().contains(t))
			entry.choices[str(p["link"])] = hit
		"HOLD_CARD":
			var held := _cards_in(engine, HAND, pid).filter(func(o: GameObject) -> bool: return Query._matches(o, o, p.get("filter", {})))
			if held.is_empty():
				return
			if bool(p.get("may", false)):
				var ok := ex._ask_yes_no(engine, entry, pid, "hold_it_%d" % entry.cursor, "Exile a card from your hand to cast it later?", held.map(func(o: GameObject) -> int: return o.object_id))
				if ok.s == "paused" or (ok.s != "auto" and not bool(ok.value)):
					return
			held.sort_custom(func(a: GameObject, b: GameObject) -> bool: return RulesEngine.mana_value(a) > RulesEngine.mana_value(b))
			var pick := ex._ask(engine, entry, pid, "hold_%d" % entry.cursor, "Exile which card from your hand?", _options_of(ex, engine, held)) if held.size() > 1 else {"s": "auto"}
			if pick.s == "paused":
				return
			var chosen: GameObject = st.objects[int(pick.value)] if pick.s == "picked" else held[0]
			var kept: GameObject = st.zones.move(chosen.object_id, EX, pid)
			if kept != null and p.has("name"):
				entry.ctx["last_moved"] = kept.object_id
				kept.counters[str(p["name"])] = int(p["n"])
				kept.marks["held"] = {"name": str(p["name"]), "less": int(p.get("less", 0)), "pid": pid}
			elif kept != null:
				entry.ctx["last_moved"] = kept.object_id
				kept.cast_mode = "suspend"
				kept.marks["held_still"] = true
				var worth := RulesEngine.mana_value(kept)
				if worth > 0:
					kept.counters["time"] = worth
		"LEND_CARD":
			var gone: Array = entry.ctx.get("just_exiled", [])
			var who: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			if gone.is_empty() or who == null or who.zone != BF or not st.objects.has(int(gone[-1])):
				return
			_do(ex, engine, entry, source, "PUMP", {"trigger_object": true, "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT",
				"grant_text": "Whenever ~ deals combat damage to a player, copy the exiled card #%d (%s). You may cast the copy without paying its mana cost." % [int(gone[-1]), _name(st.objects[int(gone[-1])])]})
		"SAIL":
			if source == null or source.zone != BF:
				return
			var off: GameObject = st.zones.move(source.object_id, EX, source.owner_id)
			if off != null and off.zone == EX:
				off.cast_mode = "voyage"
		"SAIL_ON":
			_sail_on(ex, engine, entry, source)
		"TICK_OTHERS":
			for c in _cards_in(engine, EX, pid):
				if (c as GameObject).object_id != int(entry.ctx.get("last_moved", 0)) and int((c as GameObject).counters.get("time", 0)) > 0:
					AbilityExecutor.SpareEffects.tick(ex, engine, c, -1)
		"DRESSED_OUT":
			var host: GameObject = st.objects.get(AbilityExecutor.AttachEffects.host_of(entry, source))
			if host == null or host.zone != BF:
				return
			var worn := ex._each(engine, entry, source, {"subtype": "Aura"}).filter(func(o: GameObject) -> bool: return o.attached_to == host.object_id)
			var out: Array = []
			for o in [host] + worn:
				var gone: GameObject = st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
				out.append(gone.object_id if gone != null and gone.zone == EX else 0)
			entry.ctx["dressed"] = out
		"DRESSED_BACK":
			var those: Array = entry.ctx.get("dressed", [])
			var first: GameObject = st.objects.get(int(those[0])) if not those.is_empty() else null
			if first == null or first.zone != EX:
				return
			var here: GameObject = st.zones.move(first.object_id, BF, first.owner_id)
			if here == null:
				return
			for id in those.slice(1):
				var aura: GameObject = st.objects.get(int(id))
				## (one that can't enchant it stays in exile, CR 303.4g)
				if aura != null and aura.zone == EX and engine.attachment_ok(aura, here):
					st.entering_host = here.object_id
					st.zones.move(aura.object_id, BF, aura.owner_id)
					st.entering_host = 0
		"BREACH":
			for id in entry.ctx.get("just_exiled", []):
				if st.objects.has(int(id)):
					(st.objects[int(id)] as GameObject).marks["breached"] = true
		"BREACH_BACK":
			var own := _cards_in(engine, EX, st.active_player_id).filter(func(o: GameObject) -> bool: return o.marks.has("breached"))
			if own.is_empty():
				return
			own.sort_custom(func(a: GameObject, b: GameObject) -> bool: return RulesEngine.mana_value(a) > RulesEngine.mana_value(b))
			var one := ex._ask(engine, entry, st.active_player_id, "breach_%d" % entry.cursor, "Return which of your exiled cards to the battlefield?", _options_of(ex, engine, own)) if own.size() > 1 else {"s": "auto"}
			if one.s == "paused":
				return
			var home: GameObject = st.objects[int(one.value)] if one.s == "picked" else own[0]
			st.zones.move(home.object_id, BF, home.owner_id)


## A card held with counters of its own (HOLD_CARD with a `name`): one less each of its owner's upkeeps; the last one gone, they may cast it.
static func wear_off(engine: RulesEngine, o: GameObject) -> void:
	var how: Dictionary = o.marks["held"]
	var left := int(o.counters.get(str(how["name"]), 0)) - 1
	if left > 0:
		o.counters[str(how["name"])] = left
		return
	o.counters.erase(str(how["name"]))
	o.marks.erase("held")
	var one := AbilityEffect.new()
	one.kind = &"CAST_EXILED"
	one.params = {"cards": "ID_%d" % o.object_id, "pay": true, "may": true, "less": int(how["less"])}
	engine.put_synthetic(null, int(how["pid"]), [one], {}, o.object_id)


## What a permanent that entered as a copy does then (`marks["copy_then"]`: [HOLD or HASTE, what it copied]).
static func copied(engine: RulesEngine, o: GameObject) -> void:
	var how: Array = o.marks["copy_then"]
	o.marks.erase("copy_then")
	## (the two cards The Mimeoplasm was made from)
	if str(how[0]) == "PAIR":
		for id in how.slice(1):
			if engine.state.objects.has(int(id)):
				engine.state.zones.move(int(id), EngineEnums.ZoneId.EXILE, (engine.state.objects[int(id)] as GameObject).owner_id)
		return
	## "When you do, exile that card."
	if str(how[0]) == "EXILE":
		var away := AbilityEffect.new()
		away.kind = &"EXILE_COPIED"
		away.params = {"id": int(how[1])}
		engine.put_synthetic(o, o.controller_id, [away], {})
		return
	var fxs: Array = []
	for row in ([["TAP", {"target": 0}], ["FREEZE", {"target": 0, "duration": {"while": "CONTROL"}}]] if str(how[0]) == "HOLD" else [["PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": ["Haste"], "duration": "END_OF_TURN"}]]):
		var one := AbilityEffect.new()
		one.kind = StringName(str(row[0]))
		one.params = row[1]
		fxs.append(one)
	if str(how[0]) == "HOLD":
		var trigger := engine.put_synthetic(o, o.controller_id, fxs, {})
		trigger.targets = [int(how[1])]
		return
	var now := StackEntry.new()
	now.kind = StackEntry.Kind.TRIGGERED
	now.source_id = o.object_id
	now.controller_id = o.controller_id
	engine.executor._apply(engine, now, o, fxs[0])


static func _coin_duel(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	var pid := entry.controller_id
	var key := "duel_%d" % entry.cursor
	for _round in 200:
		var n := int(entry.ctx.get(key, 0))
		var flipped := "%s_%d" % [key, n]
		if not entry.ctx.has(flipped):
			entry.ctx[flipped] = engine.flip_coin(pid)
		if bool(entry.ctx[flipped]):
			var foe := _aimed(engine, entry, int(p["win"]))
			if foe != null:
				engine.destroy_permanent(foe)
			return
		var mine := _aimed(engine, entry, int(p["lose"]))
		var again := false
		if engine.can_afford(pid, ManaCost.parse(str(p["cost"]))):
			var ans := ex._ask_yes_no(engine, entry, pid, "%s_pay_%d" % [key, n], "You lost the flip. Pay %s and flip again? Otherwise %s is destroyed." % [str(p["cost"]), _name(mine) if mine != null else "nothing"], [mine.object_id] if mine != null else [])
			if ans.s == "paused":
				return
			again = bool(ans.value) if ans.s != "auto" else mine != null
		if not again or not engine.pay_now(pid, ManaCost.parse(str(p["cost"]))):
			if mine != null:
				engine.destroy_permanent(mine)
			return
		entry.ctx[key] = n + 1


static func _fused_copy(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var picked: Array = []
	for who in ex._players_for(engine, entry, "EACH_OPPONENT"):
		var theirs: Array = _cards_in(engine, BF, int(who)).filter(func(o: GameObject) -> bool: return o.controller_id == int(who) and engine.is_creature_now(o))
		if theirs.is_empty():
			theirs = ex._each(engine, entry, source, {"type": "creature"}).filter(func(o: GameObject) -> bool: return o.controller_id == int(who))
		if theirs.is_empty():
			continue
		theirs.sort_custom(func(a: GameObject, b: GameObject) -> bool: return engine.power_of(a) + engine.toughness_of(a) > engine.power_of(b) + engine.toughness_of(b))
		var ans := ex._ask(engine, entry, pid, "fuse_%d_%d" % [entry.cursor, int(who)], "Choose a creature %s controls." % str(st.players[int(who)].name), _options_of(ex, engine, theirs)) if theirs.size() > 1 else {"s": "auto"}
		if ans.s == "paused":
			return
		picked.append(st.objects[int(ans.value)] if ans.s == "picked" else theirs[0])
	if picked.is_empty():
		return
	var which := ex._ask(engine, entry, pid, "fuse_of_%d" % entry.cursor, "Copy which of them?", _options_of(ex, engine, picked)) if picked.size() > 1 else {"s": "auto"}
	if which.s == "paused":
		return
	var model: GameObject = st.objects[int(which.value)] if which.s == "picked" else picked[0]
	var pow_all := 0
	var tou_all := 0
	for o in picked:
		pow_all += engine.power_of(o)
		tou_all += engine.toughness_of(o)
	var how := {"base_pt": [str(pow_all), str(tou_all)], "set_colors": [], "only_types": ["Creature"], "creature_types": [str(p["subtype"])]}
	_do(ex, engine, entry, source, "CREATE_TOKEN", {"copy_of": "ID_%d" % model.object_id, "count": 1, "except": how})


## "For each of those permanents, choose a different opponent. Each opponent gains control of the permanent for which they were chosen."
static func _share_out(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	var st := engine.state
	var left: Array = (entry.ctx.get("landed_ids", []) as Array).map(func(id: Variant) -> GameObject: return st.objects.get(int(id))).filter(func(o: GameObject) -> bool: return o != null and o.zone == BF)
	left.sort_custom(func(a: GameObject, b: GameObject) -> bool: return engine.power_of(a) < engine.power_of(b))
	var plan: Array = []
	for who in ex._players_for(engine, entry, "EACH_OPPONENT"):
		if left.is_empty():
			break
		var ans := ex._ask(engine, entry, entry.controller_id, "share_%d_%d" % [entry.cursor, int(who)], "Which of them does %s get?" % str(st.players[int(who)].name), _options_of(ex, engine, left)) if left.size() > 1 else {"s": "auto"}
		if ans.s == "paused":
			return
		var one: GameObject = st.objects[int(ans.value)] if ans.s == "picked" else left[0]
		left.erase(one)
		plan.append([one.object_id, int(who)])
	for row in plan:
		entry.targets.append(int(row[0]))
		_do(ex, engine, entry, source, "GAIN_CONTROL", {"target": entry.targets.size() - 1, "who": "PID_%d" % int(row[1]), "duration": "PERMANENT"})
		entry.targets.pop_back()


static func _dig_for_name(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, who: int) -> void:
	var want := str(entry.ctx.get("named", "")).to_lower()
	var ids: Array = Array(engine.state.zones.get_zone(LIB, who).object_ids).duplicate()
	var at := -1
	for i in ids.size():
		if _name(engine.state.objects[ids[i]]).to_lower() == want:
			at = i
			break
	if want == "" or at < 0:
		ex._note(engine, who, "%s reveals their library: the card isn't there. They shuffle." % str(engine.state.players[who].name))
		engine.shuffle_library(who)
		return
	ex._note(engine, who, "%s reveals %d cards; %s stays on top, the rest go to the graveyard." % [str(engine.state.players[who].name), at + 1, _name(engine.state.objects[ids[at]])])
	for i in at:
		engine.state.zones.move(int(ids[i]), GY, who)


static func _symbol_draw(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var pid := entry.controller_id
	var lib: Zone = engine.state.zones.get_zone(LIB, pid)
	if lib.object_ids.is_empty():
		return
	var top: GameObject = engine.state.objects[lib.object_ids[0]]
	var cost := str((top.definition as CardDefinition).mana_cost)
	var symbols := RegEx.create_from_string("\\{[^}]*[WUBRG][^}]*\\}").search_all(cost).size()
	var mana: Array = []
	if symbols >= int(p["min"]):
		var show := ex._ask_yes_no(engine, entry, pid, "bare_%d" % entry.cursor, "Reveal %s to add %d mana of its colors? It goes to your hand either way." % [_name(top), int(p["n"])], [top.object_id])
		if show.s == "paused":
			return
		if show.s == "auto" or bool(show.value):
			var colors: Array = ["W", "U", "B", "R", "G"].filter(func(c: String) -> bool: return cost.contains(c))
			for i in int(p["n"]):
				var ans := ex._ask(engine, entry, pid, "bare_%d_%d" % [entry.cursor, i], "Add which color? (%d of %d)" % [i + 1, int(p["n"])],
					colors.map(func(c: String) -> Dictionary: return {"value": c, "label": "{%s}" % c})) if colors.size() > 1 else {"s": "auto"}
				if ans.s == "paused":
					return
				mana.append(str(ans.value) if ans.s == "picked" else str(colors[i % colors.size()]))
			ex._note(engine, pid, "%s reveals %s." % [str(engine.state.players[pid].name), _name(top)])
	engine.state.zones.move(top.object_id, HAND, pid)
	for c in mana:
		_do(ex, engine, entry, source, "ADD_MANA", {"mana": "{%s}" % c})


## "Remove target blocking creature from combat. Creatures it was blocking that hadn't become blocked by another creature this combat become
## unblocked, then it blocks an attacking creature of your choice."
static func _reblock(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	var it := _aimed(engine, entry, int(p["target"]))
	var cs := engine.state.combat as CombatState
	if it == null or cs == null:
		return
	var key := "reblock_%d" % entry.cursor
	if not entry.ctx.has(key):
		entry.ctx[key] = true
		for a in cs.blockers.keys():
			var by: Array = cs.blockers[a]
			if by.has(it.object_id):
				by.erase(it.object_id)
				## (another blocker that has left since still counts: 0 stands for it, CR 509.1h)
				if by.is_empty():
					cs.blockers.erase(a)
	var could: Array = cs.attacker_ids.map(func(id: int) -> GameObject: return engine.state.objects.get(id)).filter(func(a: GameObject) -> bool:
		return a != null and a.zone == BF and engine.can_block_as(it.object_id, it.controller_id, a.object_id))
	if could.is_empty():
		return
	could.sort_custom(func(a: GameObject, b: GameObject) -> bool: return engine.power_of(a) < engine.power_of(b))
	var may := bool(p.get("may", false))
	var ans := ex._ask(engine, entry, entry.controller_id, key, "%s blocks which attacking creature?" % _name(it), _options_of(ex, engine, could), may) if could.size() > 1 or may else {"s": "auto"}
	## ("You may have it block ...": a bot rather leaves it out)
	if ans.s == "paused" or (may and ans.s != "picked"):
		return
	var now: GameObject = engine.state.objects[int(ans.value)] if ans.s == "picked" else could[0]
	(cs.blockers.get_or_add(now.object_id, []) as Array).append(it.object_id)
	it.marks["blocked_turn"] = engine.state.turn_number
	now.marks["got_blocked_turn"] = engine.state.turn_number
	engine.state.blocks_this_turn.append({"attacker": now, "blocker": it, "combat": cs.get_instance_id()})
	engine.state.log.append(EngineEnums.EventType.BLOCK, it.controller_id, {"blocker_id": it.object_id, "attacker_id": now.object_id})


## "For each creature that dealt damage to ~ this turn, destroy that creature unless its controller pays 2 life." (Giant Albatross)
static func _avenge(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, _source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	var hurt: Array = (entry.ctx.get("damaged_by", []) as Array).map(func(id: Variant) -> GameObject: return st.objects.get(int(id))) \
		.filter(func(o: GameObject) -> bool: return o != null and o.zone == BF and engine.is_creature_now(o))
	var doomed: Array = []
	for o in hurt:
		var c := o as GameObject
		var life := int(p["life"])
		var pays := false
		if st.players[c.controller_id].life >= life:
			var ans := ex._ask_yes_no(engine, entry, c.controller_id, "avenge_%d_%d" % [entry.cursor, c.object_id], "Pay %d life to save %s?" % [life, _name(c)], [c.object_id])
			if ans.s == "paused":
				return
			pays = bool(ans.value) if ans.s != "auto" else st.players[c.controller_id].life > life + 5
		if not pays:
			doomed.append(c)
		else:
			entry.ctx.get_or_add("avenge_pay", {})[c.object_id] = c.controller_id
	for id in entry.ctx.get("avenge_pay", {}):
		engine.pay_life(int(entry.ctx["avenge_pay"][id]), int(p["life"]))
	var was := engine.no_regeneration
	engine.no_regeneration = bool(p.get("no_regen", false))
	for c in doomed:
		engine.destroy_permanent(c)
	engine.no_regeneration = was


## "... if Cosima is exiled, you may put a voyage counter on it. If you don't, return Cosima to the battlefield with X +1/+1 counters on it and draw
## X cards, where X is the number of voyage counters on it."
static func _sail_on(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	if source == null or source.zone != EX or source.cast_mode != "voyage":
		return
	var n := int(source.counters.get("voyage", 0))
	var ans := ex._ask_yes_no(engine, entry, entry.controller_id, "sail_%d" % entry.cursor, "Put another voyage counter on %s (it has %d)? Otherwise it comes back with %d +1/+1 counters and you draw %d cards." % [_name(source), n, n, n], [source.object_id])
	if ans.s == "paused":
		return
	if bool(ans.value) if ans.s != "auto" else n < 3:
		source.counters["voyage"] = n + 1
		return
	var back: GameObject = engine.state.zones.move(source.object_id, BF, source.owner_id)
	if back != null and n > 0:
		engine.add_counters(back, "+1/+1", n, entry.controller_id)
	for i in n:
		engine.draw_card(entry.controller_id)


## Amounts MireWords writes, null for others (`mult` and `add` as for any amount): SEATS_HAD (how many opponents had one of those), CAPPED (the damage
## dealt, at most what there was to lose), GONE_COLORS (colors of the creature sacrificed to pay), GONE_MV (mana value of the card discarded to pay), MAX_MV {query},
## SPILLED (excess damage dealt to a controller instead), AT_FOE (1 when what's attacked is one of your opponents).
static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	match str(d.get("expr", "")):
		"SEATS_HAD":
			var had: Dictionary = entry.ctx.get("seats_had", {})
			return ex._players_for(engine, entry, "EACH_OPPONENT").filter(func(i: Variant) -> bool: return had.has(int(i))).size()
		"CAPPED":
			return mini(ex._value(engine, entry, source, {"expr": "DAMAGE_DEALT"}), int(entry.ctx.get("cap", 0)))
		"GONE_COLORS":
			var paid: Array = (entry.ctx.get("tally_cost", []) as Array).filter(func(o: Variant) -> bool: return o is GameObject)
			return (paid[0] as GameObject).colors_now().size() if not paid.is_empty() else 0
		"GONE_MV":
			var gone: Array = entry.ctx.get("paid_discards", [])
			return RulesEngine.mana_value(gone[-1]) if not gone.is_empty() else 0
		"MAX_MV":
			var most := 0
			var among: Array = ex._each(engine, entry, source, d["query"])
			if str((d["query"] as Dictionary).get("zone", "BATTLEFIELD")) != "BATTLEFIELD":
				var plain: Dictionary = (d["query"] as Dictionary).duplicate()
				plain.erase("zone")
				plain.erase("owners")
				among = []
				for pl in engine.state.players:
					if str(d["query"].get("owners", "ALL")) == "ALL" or (pl as PlayerState).player_id == entry.controller_id:
						among.append_array(_cards_in(engine, Query._zone_id(str(d["query"]["zone"])), (pl as PlayerState).player_id).filter(
							func(c: GameObject) -> bool: return Query._matches(c, source if source != null else c, plain)))
			for o in among:
				most = maxi(most, RulesEngine.mana_value(o))
			return most
		"SPILLED":
			return int(entry.ctx.get("spilled", 0))
		"NAMED_HELD":
			var said := str(entry.ctx.get("named", "")).to_lower()
			return 1 if said != "" and ex._players_for(engine, entry, str(d["who"])).any(func(i: Variant) -> bool:
				return _cards_in(engine, HAND, int(i)).any(func(o: GameObject) -> bool: return _name(o).to_lower() == said)) else 0
		"NAMES_CAST":
			return (d["names"] as Array).filter(func(n: Variant) -> bool:
				return (engine.state.players[entry.controller_id] as PlayerState).spells_cast.any(func(o: GameObject) -> bool: return Query.called(o).to_lower() == str(n).to_lower())).size()
		"AT_FOE":
			return 1 if int(entry.ctx.get("at", -1)) >= 0 and int(entry.ctx.get("at", -1)) != entry.controller_id else 0
	return LarkEffects.value(ex, engine, entry, source, d)
