extends "res://engine/abilities/doing.gd"
## Carries out what AvocetLines and the last rows of OspreyRows (engine/cards/) say. Effect kinds:
##   MILLED_AGAIN {query, do}   when one of these was among the cards just milled, `do` and this again
##   ROLL_BASE                  a six-sided die twice: ~'s base power and base toughness (marks.rolled_pt, amount ROLLED {i})
##   STORE_ROLLS / REROLL_STORED   the results just rolled are kept on ~ (marks.stored, amount STORED_SAME); any of them are rolled again
##   PILE / PILE_TOP            the cards just found and exiled are ~'s shuffled face-down pile; its top card goes to its owner's hand
##   NOTE_MANA                  the mana spent to activate this is noted for ~ ({OWN_NOTED}), and which card it exiled last (query `noted_card`)
##   FATE_OUT                   the player who would draw exiles the top card of an opponent's library face down; it's theirs to look at
##   VOLUTE                     the card ~ enchants is exiled and ~ goes on another instant card in a graveyard
##   KIND_HOME                  the card just found: onto the battlefield when it has the creature type chosen for the spell's cost, else into hand
##   GUARD_LATER {cost, target} until end of turn, its controller may pay that to prevent the next 1 damage to it (GUARD), as often as they like
##   STORM_UP {n}               that many charge counters on the spell this is about, then a new target for it (static `on_stack`: every player has this
##       ability while the spell is on the stack; amount STORM: its counters)
##   MEDDLE {target, n} / MEDDLE_BACK   a spell's controller exiles it with that many delay counters; it comes back as a copy of itself without them
##   SECTORS                    each creature without a sector gets one, chosen by its controller (CR 702.158c)
##   RULE_SEAT {who, by, until, again}   a player controls another one during their next turn (until TURN) or combat phase (COMBAT); again: after that turn
##       they take an extra one (Puppets)
##   WORD {target}              Word of Command: that player plays a card of your choice from their hand, and you decide everything about it
## Amounts besides: PAID_TIMES {i} (how often each part of "you may pay {1}{R} and/or {1}{G} any number of times" was paid, or all of them together).
## No class_name: preload it (OspreyEffects.AvocetEffects).

const GannetEffects := preload("res://engine/abilities/gannet_effects.gd")
const KINDS := ["MILLED_AGAIN", "ROLL_BASE", "STORE_ROLLS", "REROLL_STORED", "PILE", "PILE_TOP", "NOTE_MANA", "FATE_OUT", "VOLUTE", "KIND_HOME", "GUARD_LATER", "GUARD", "STORM_UP",
	"MEDDLE", "MEDDLE_BACK", "SECTORS", "RULE_SEAT", "WORD"]
const SECTOR_NAMES := ["alpha", "beta", "gamma"]


static func _as_effects(list: Array) -> Array:
	return list.map(func(row: Dictionary) -> AbilityEffect:
		var one := AbilityEffect.new()
		one.kind = StringName(str(row["kind"]))
		one.params = (row["params"] as Dictionary).duplicate(true)
		return one)


static func handles(kind: String) -> bool:
	return kind in KINDS or GannetEffects.handles(kind)


## ~, or how it was when it isn't there any more.
static func _me(engine: RulesEngine, entry: StackEntry, source: GameObject) -> GameObject:
	return source if source != null else engine.as_it_left(entry.source_id).get("old") as GameObject


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	var key := "%s_%d" % [str(fx.kind).to_lower(), entry.cursor]
	if GannetEffects.handles(str(fx.kind)):
		GannetEffects.apply(ex, engine, entry, source, fx)
		return
	match str(fx.kind):
		"MILLED_AGAIN":
			var all: Array = entry.ctx.get("milled_cards", [])
			var fresh := all.slice(int(entry.ctx.get("milled_seen", 0)))
			entry.ctx["milled_seen"] = all.size()
			entry.ctx["again"] = int(entry.ctx.get("again", 0)) + 1
			if int(entry.ctx["again"]) > 200 or not fresh.any(func(c: GameObject) -> bool: return _like(c, source, p["query"])):
				return
			entry.effects = entry.effects.slice(0, entry.cursor + 1) + AbilityExecutor.DiceEffects._copies(fx, p["do"]) + [fx] + entry.effects.slice(entry.cursor + 1)
		"ROLL_BASE":
			var got: Array = entry.ctx.get_or_add("base_rolls", [])
			var at := entry.cursor
			while got.size() < 2:
				entry.cursor = at + 1000 * (got.size() + 1)
				AbilityExecutor.DiceEffects.apply(ex, engine, entry, source, _as_effects([{"kind": "ROLL_DIE", "params": {"sides": 6, "n": 1}}])[0])
				entry.cursor = at
				if engine.asking():
					return
				got.append(int(entry.ctx["die_result"]))
			if source != null:
				source.marks["rolled_pt"] = got.duplicate()
		"STORE_ROLLS":
			if source != null and source.zone == BF:
				source.marks["stored"] = (entry.ctx.get("rolls", []) as Array).duplicate()
		"REROLL_STORED":
			_reroll(ex, engine, entry, source, pid, key)
		"PILE":
			var pile: Array = (entry.ctx.get("picked_ids", []) as Array).filter(func(id: Variant) -> bool:
				return st.objects.get(int(id)) != null and (st.objects[int(id)] as GameObject).zone == EX)
			st.rng.shuffle(pile)
			for id in pile:
				(st.objects[int(id)] as GameObject).face_down = true
				(st.objects[int(id)] as GameObject).marks.merge({"looker": -1, "exiled_with": entry.source_id}, true)
			var keeper := _me(engine, entry, source)
			if keeper != null:
				keeper.marks["pile"] = pile
		"PILE_TOP":
			var owner := _me(engine, entry, source)
			var left: Array = owner.marks.get("pile", []) if owner != null else []
			while not left.is_empty():
				var top: GameObject = st.objects.get(int(left.pop_front()))
				if top != null and top.zone == EX:
					st.zones.move(top.object_id, HAND, top.owner_id)
					_tell(engine, pid, "The top card of the exiled pile is put into its owner's hand (%d left)." % left.size())
					return
			_tell(engine, pid, "The exiled pile is empty, so nothing is drawn.")
		"NOTE_MANA":
			if source == null:
				return
			var said := ""
			for c in ["W", "U", "B", "R", "G", "C"]:
				said += ("{%s}" % c).repeat(int((entry.ctx.get("act_amounts", {}) as Dictionary).get(c, 0)))
			source.marks["noted_mana"] = said
			_tell(engine, pid, "Noted for %s: %s." % [ex._name_of(engine, entry.source_id), said if said != "" else "no mana"])
			for id in entry.ctx.get("just_exiled", []):
				if st.objects.get(int(id)) != null:
					source.marks["last_out"] = (st.objects[int(id)] as GameObject).instance_uuid
		"FATE_OUT":
			var drawer := int(entry.ctx.get("player_id", pid))
			var foes := _seats(engine, drawer).filter(func(s: int) -> bool: return s != drawer)
			if foes.is_empty():
				return
			var whose := int(foes[0])
			if foes.size() > 1:
				var ans := ex._ask(engine, entry, drawer, key, "Exile the top card of whose library?", foes.map(func(s: int) -> Dictionary: return {"value": s, "label": str(st.players[s].name)}))
				if ans.s == "paused":
					return
				whose = int(ans.value) if ans.s == "picked" else whose
			var deck := _in(engine, LIB, whose)
			if deck.is_empty():
				return
			var out: GameObject = st.zones.move((deck[0] as GameObject).object_id, EX, whose)
			if out != null and out.zone == EX:
				out.face_down = true
				out.marks.merge({"looker": drawer, "exiled_by": drawer, "exiled_with": entry.source_id, "ex_turn": st.turn_number}, true)
				_tell(engine, drawer, "%s exiles the top card of %s's library face down instead of drawing." % [st.players[drawer].name, st.players[whose].name])
		"VOLUTE":
			var aura := _me(engine, entry, source)
			var was: GameObject = st.objects.get(aura.attached_to) if aura != null else null
			var others: Array = []
			if source != null and source.zone == BF:
				for seat in _seats(engine, pid):
					others.append_array(_in(engine, GY, int(seat)).filter(func(o: GameObject) -> bool: return o != was and _like(o, source, {"type": "instant"})))
			var next: Variant = _pick(ex, engine, entry, pid, key, "Attach %s to which instant card?" % ex._name_of(engine, entry.source_id), _by_worth(engine, others, true), false)
			if next is String:
				return
			if was != null and was.zone == GY:
				st.zones.move(was.object_id, EX, was.owner_id)
			if next != null:
				AbilityExecutor.AttachEffects.put_on(engine, source, (next as GameObject).object_id)
		"KIND_HOME":
			var word := str(_paid(entry, source).get("word", ""))
			for id in entry.ctx.get("picked_ids", []):
				var found: GameObject = st.objects.get(int(id))
				if found != null:
					st.zones.move(found.object_id, BF if word != "" and _like(found, source, {"type": "creature", "subtype": word}) else HAND, pid)
		"GUARD_LATER":
			var aimed := int(entry.targets[int(p["target"])])
			var guarded := TargetingManager.decode_player(aimed)
			if guarded < 0 and st.objects.get(aimed) == null:
				return
			var called := ex._name_of(engine, entry.source_id)
			var chip := PreconEffects._ability_object(engine, pid, "%s: Prevent the next 1 damage to what this guards this turn." % str(p["cost"]), called, source)
			chip.marks["guards"] = aimed
			for ab in (chip.definition as CardDefinition).abilities:
				(ab as Ability).restrictions.append("NO_STACK")
			st.emblems.append({"player_id": pid, "turn": st.turn_number, "object_id": chip.object_id, "text": "%s: prevent the next 1 damage to %s this turn (%s)." % [str(p["cost"]),
				str(st.players[guarded].name) if guarded >= 0 else ex._name_of(engine, aimed), called]})
		"GUARD":
			var whom := int(source.marks.get("guards", TargetingManager.NO_TARGET)) if source != null else TargetingManager.NO_TARGET
			if TargetingManager.decode_player(whom) >= 0 or (st.objects.get(whom) != null and (st.objects[whom] as GameObject).zone == BF):
				var had := entry.targets
				entry.targets = [whom]
				_do(ex, engine, entry, source, "PREVENT", {"n": 1, "to": "TARGET_0"})
				entry.targets = had
		"STORM_UP":
			var spell := _on_the_stack(engine, int(source.marks.get("storm", 0)) if source != null else 0)
			if spell == null:
				return
			if not entry.ctx.has("stormed"):
				entry.ctx["stormed"] = true
				spell.ctx["storm"] = int(spell.ctx.get("storm", 0)) + int(p["n"])
				var card: GameObject = st.objects.get(spell.object_id)
				if card != null:
					card.counters["charge"] = int(spell.ctx["storm"])
				_tell(engine, pid, "%s has %d charge counters." % [ex._name_of(engine, spell.source_id), int(spell.ctx["storm"])])
			AbilityExecutor.StackEffects.retarget(ex, engine, entry, source, {"of": {"stack_id": spell.stack_id}})
		"MEDDLE":
			_meddle(ex, engine, entry, p)
		"MEDDLE_BACK":
			_meddle_back(engine, entry)
		"SECTORS":
			_sectors(ex, engine, entry)
		"RULE_SEAT":
			var who: Array = ex._players_for(engine, entry, str(p["who"]))
			var by: Array = ex._players_for(engine, entry, str(p.get("by", "CONTROLLER")))
			if not who.is_empty() and not by.is_empty():
				RulesEngine.Puppets.order(engine, int(who[0]), int(by[0]), str(p.get("until", "TURN")), bool(p.get("again", false)))
				_tell(engine, int(by[0]), "%s will control %s during their next %s." % [st.players[int(by[0])].name, st.players[int(who[0])].name,
					"turn" if str(p.get("until", "TURN")) == "TURN" else "combat phase"])
		"WORD":
			_word(ex, engine, entry, _seat(entry, p), key)


## "Look at target opponent's hand and choose a card from it. You control that player until ~ finishes resolving. The player plays that card if able. ...
## If the chosen card is cast as a spell, you control the player while that spell is resolving." What it costs comes from that player's own lands.
static func _word(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, them: int, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	if them < 0:
		return
	if not entry.ctx.has(key):
		var card: Variant = _pick(ex, engine, entry, pid, key + "_card", "%s's hand: which card do they play?" % st.players[them].name, _by_worth(engine, _in(engine, HAND, them), true), false)
		if card is String:
			return
		entry.ctx[key] = (card as GameObject).object_id if card != null else 0
		RulesEngine.Puppets.take(engine, them, pid, entry.stack_id)
	var it: GameObject = st.objects.get(int(entry.ctx[key]))
	if it == null or it.zone != HAND:
		return
	var called := ex._name_of(engine, it.object_id)
	if _is_kind(it, "land"):
		## (only in their own turn, and only if they can still play one, CR 305.2b, 305.3)
		if st.active_player_id == them and engine._can_play_land(them) and st.zones.move(it.object_id, BF, them) != null:
			engine.note_land_played(them)
			_tell(engine, them, "%s plays %s." % [st.players[them].name, called])
			return
		_tell(engine, them, "%s can't play %s now." % [st.players[them].name, called])
		return
	var size := (st.stack as MagicStack).size()
	var went: String = AbilityExecutor.PlayEffects.cast_asking(ex, engine, entry, them, it.object_id, {"only_from": ["land"]}, false)
	if went == "paused":
		return
	if went == "cast" and (st.stack as MagicStack).size() > size:
		RulesEngine.Puppets.take(engine, them, pid, (st.stack as MagicStack).top().stack_id)
	else:
		_tell(engine, them, "%s can't play %s." % [st.players[them].name, called])


static func _on_the_stack(engine: RulesEngine, stack_id: int) -> StackEntry:
	for e in (engine.state.stack as MagicStack).entries:
		if (e as StackEntry).stack_id == stack_id:
			return e
	return null


## What was paid for the spell's own additional cost (marks.cost), also for a copy of it.
static func _paid(entry: StackEntry, source: GameObject) -> Dictionary:
	if entry.ctx.has("copy_choices"):
		return ((entry.ctx["copy_choices"] as Dictionary).get("marks", {}) as Dictionary).get("cost", {})
	return source.marks.get("cost", {}) if source != null else {}


## "you may reroll any number of ~'s stored results"
static func _reroll(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, pid: int, key: String) -> void:
	if source == null or source.zone != BF or (source.marks.get("stored", []) as Array).is_empty():
		return
	var kept: Array = source.marks["stored"]
	var picks: Array = []
	if engine.interactive_seats.has(pid):
		while picks.size() < kept.size():
			var options: Array = []
			for i in kept.size():
				if not picks.has(i):
					options.append({"value": i, "label": "Reroll the %d" % int(kept[i]), "detail": ""})
			var ans := ex._ask(engine, entry, pid, "%s_%d" % [key, picks.size()], "Stored: %s. Reroll one%s?" % [", ".join(PackedStringArray(kept.map(func(r: Variant) -> String: return str(r)))),
				" more" if not picks.is_empty() else ""], options, true)
			if ans.s == "paused":
				return
			if ans.s != "picked":
				break
			picks.append(int(ans.value))
	else:
		var best := 0
		for r in kept:
			best = int(r) if kept.count(r) > kept.count(best) or (kept.count(r) == kept.count(best) and int(r) > best) else best
		picks = range(kept.size()).filter(func(i: int) -> bool: return int(kept[i]) != best)
	if picks.is_empty():
		return
	var fresh: Array = AbilityExecutor.DiceEffects.naturals(engine, pid, 6, picks.size())
	var now := kept.duplicate()
	for i in picks.size():
		now[int(picks[i])] = int(fresh[i])
	source.marks["stored"] = now
	_tell(engine, pid, "%s rerolled %d of them. Stored now: %s." % [engine.state.players[pid].name, picks.size(), ", ".join(PackedStringArray(now.map(func(r: Variant) -> String: return str(r))))])
	AbilityExecutor.DiceEffects._tell(engine, pid, fresh, fresh, 6, fresh.reduce(func(a: int, b: int) -> int: return a + b, 0))


## "Target spell's controller exiles it with X delay counters on it."
static func _meddle(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	var st := engine.state
	var on: StackEntry = AbilityExecutor.StackEffects.on_stack(engine, int(entry.targets[int(p["target"])]))
	if on == null or on.kind != StackEntry.Kind.SPELL:
		return
	var spell: GameObject = st.objects.get(on.object_id)
	(st.stack as MagicStack).remove_by_stack_id(on.stack_id)
	## (a copy of a spell isn't a card: it's gone, CR 707.10a)
	if spell == null or spell.zone != EngineEnums.ZoneId.STACK:
		return
	var seat := on.controller_id
	var face: Variant = spell.definition if spell.front_def != null else null
	var held := {"entry": on, "face": face, "x": spell.x_paid, "kicked": spell.kicked, "mode": spell.cast_mode, "marks": spell.marks.duplicate(true)}
	var gone: GameObject = st.zones.move(spell.object_id, EX, spell.owner_id)
	if gone == null or gone.zone != EX or gone.spell_copy:
		return
	gone.counters["delay"] = maxi(1, ex._value(engine, entry, null, p["n"]))
	gone.marks["meddled"] = held
	_wait_for(engine, entry.controller_id, entry.source_id, gone.object_id, seat)


static func _wait_for(engine: RulesEngine, by: int, from: int, card: int, seat: int) -> void:
	var st := engine.state
	st.delayed.append({"step": "UPKEEP", "whose": "PLAYER", "whose_id": seat, "turn": st.turn_number, "step_index": int(st.step), "controller": by, "object_id": from,
		"effects": _as_effects([{"kind": "MEDDLE_BACK", "params": {}}]), "ctx": {"held_card": card, "held_seat": seat}, "targets": [], "choices": {}})


## "At the beginning of each of that player's upkeeps, if that card is exiled, remove a delay counter from it. If the card has no delay counters on
## it, the player puts it onto the stack as a copy of the original spell." It isn't cast: nothing triggers on that.
static func _meddle_back(engine: RulesEngine, entry: StackEntry) -> void:
	var st := engine.state
	var card: GameObject = st.objects.get(int(entry.ctx["held_card"]))
	var seat := int(entry.ctx["held_seat"])
	if card == null or card.zone != EX or not card.marks.has("meddled"):
		return
	card.counters["delay"] = maxi(0, int(card.counters.get("delay", 0)) - 1)
	if int(card.counters["delay"]) > 0:
		_wait_for(engine, entry.controller_id, entry.source_id, card.object_id, seat)
		return
	var held: Dictionary = card.marks["meddled"]
	if held["face"] is CardDefinition:
		card.front_def = card.definition
		card.definition = held["face"]
		card.marks["back up"] = true
	card.counters.erase("delay")
	var up: GameObject = st.zones.move(card.object_id, EngineEnums.ZoneId.STACK, seat)
	if up == null:
		return
	up.controller_id = seat
	up.x_paid = int(held["x"])
	up.kicked = int(held["kicked"])
	up.cast_mode = str(held["mode"])
	up.marks.merge(held["marks"], true)
	var old: StackEntry = held["entry"]
	var again := StackEntry.new()
	again.stack_id = st.next_stack_id
	st.next_stack_id += 1
	again.kind = StackEntry.Kind.SPELL
	again.object_id = up.object_id
	again.source_id = up.object_id
	again.controller_id = seat
	again.ability_id = old.ability_id
	again.effects = old.effects.duplicate()
	again.targets = old.targets.duplicate()
	again.target_slots = old.target_slots.duplicate()
	again.ctx = old.ctx.duplicate(true)
	for stale in ["targets_checked", "new_targets"]:
		again.ctx.erase(stale)
	(st.stack as MagicStack).push(again)
	_tell(engine, seat, "%s is back on the stack." % (up.definition as CardDefinition).name)


# --- Looked at with the state-based actions (SbaManager.check) ----------------------------------------------------------------------------

static func settle(engine: RulesEngine) -> void:
	_storms(engine)
	_space(engine)
	GannetEffects.settle(engine)


## "Any player may activate this ability but only if ~ is on the stack": each player has it beside their commander while the spell is there.
static func _storms(engine: RulesEngine) -> void:
	var st := engine.state
	if not (st.stack is MagicStack):
		return
	var live := {}
	for e in (st.stack as MagicStack).entries:
		var on := e as StackEntry
		if on.kind != StackEntry.Kind.SPELL:
			continue
		var card: GameObject = st.objects.get(on.object_id)
		var def: CardDefinition = card.definition as CardDefinition if card != null else on.ctx.get("copy_def") as CardDefinition
		var says: Variant = KeywordRules.static_of(def, "on_stack", null) if def != null and not (card != null and card.face_down) else null
		if says == null:
			continue
		live[on.stack_id] = true
		if st.emblems.any(func(row: Dictionary) -> bool: return int(row.get("storm", 0)) == on.stack_id):
			continue
		for seat in st.players:
			if seat.lost:
				continue
			var chip := PreconEffects._ability_object(engine, seat.player_id, str(says), "", card)
			(chip.definition as CardDefinition).name = def.name
			chip.marks["storm"] = on.stack_id
			st.emblems.append({"player_id": seat.player_id, "object_id": chip.object_id, "storm": on.stack_id, "text": "%s is on the stack. %s" % [def.name, str(says)]})
	for row in st.emblems.duplicate():
		if (row as Dictionary).has("storm") and not live.has(int(row["storm"])):
			st.emblems.erase(row)
			st.zones.get_zone(BF).emblem_ids.erase(int(row["object_id"]))
			engine.layers.forget_grants()


static func _sculpts(o: GameObject) -> bool:
	return o != null and not o.face_down and o.definition is CardDefinition and (o.definition as CardDefinition).kw().has("space_sculptor")


## While a permanent with space sculptor is there, each creature without a sector gets one (CR 702.158c, 704.5u); without any, they're gone (702.158b).
static func _space(engine: RulesEngine) -> void:
	var st := engine.state
	var here := _bf(engine)
	var by := here.filter(_sculpts)
	if by.is_empty():
		if st.turn_marks.has("sectored") and not (st.stack as MagicStack).entries.any(func(e: StackEntry) -> bool:
				return _sculpts(st.objects.get(e.source_id)) or _sculpts(engine.as_it_left(e.source_id).get("old") as GameObject)):
			st.turn_marks.erase("sectored")
			for o in here:
				(o as GameObject).sector = ""
		return
	var open := here.filter(func(o: GameObject) -> bool: return o.sector == "" and engine.is_creature_now(o))
	if open.is_empty() or (st.stack as MagicStack).entries.any(func(e: StackEntry) -> bool: return bool(e.ctx.get("sectors", false))):
		return
	st.turn_marks["sectored"] = st.turn_number
	if open.any(func(o: GameObject) -> bool: return engine.interactive_seats.has(o.controller_id)):
		engine.put_synthetic(by[0], st.active_player_id, _as_effects([{"kind": "SECTORS", "params": {}}]), {"at_once": true, "sectors": true, "back_to": st.active_player_id})
		return
	for o in open:
		(o as GameObject).sector = _some_sector(engine, o)


## Where a bot puts a creature: with as few of the others as possible, so that one choice of a sector hits few of them.
static func _some_sector(engine: RulesEngine, o: GameObject) -> String:
	var best := "alpha"
	var fewest := 1000
	for name in SECTOR_NAMES:
		var n := _creatures(engine, o.controller_id).filter(func(c: GameObject) -> bool: return c.sector == name).size()
		if n < fewest:
			fewest = n
			best = name
	return best


static func _sectors(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> void:
	var here := _bf(engine)
	var seats := _seats(engine, engine.state.active_player_id)
	var sculptors := here.filter(_sculpts).map(func(o: GameObject) -> int: return o.controller_id)
	## (the players without a permanent with space sculptor choose first)
	for seat in seats.filter(func(s: int) -> bool: return not sculptors.has(s)) + seats.filter(func(s: int) -> bool: return sculptors.has(s)):
		for o in _creatures(engine, int(seat)):
			var c := o as GameObject
			if c.sector != "":
				continue
			var options: Array = []
			for n in SECTOR_NAMES:
				var there: Array = here.filter(func(b: GameObject) -> bool: return b.sector == n)
				options.append({"value": n, "label": "%s sector" % str(n).capitalize(), "detail": _named(ex, engine, there)})
			var ans := ex._ask(engine, entry, int(seat), "sector_%d" % c.object_id, "Which sector is %s in?" % ex._name_of(engine, c.object_id), options)
			if ans.s == "paused":
				return
			c.sector = str(ans.value) if ans.s == "picked" else _some_sector(engine, c)


static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	match str(d.get("expr", "")):
		"ROLLED":
			var base: Array = source.marks.get("rolled_pt", []) if source != null else []
			return int(base[int(d["i"])]) if int(d["i"]) < base.size() else 0
		"STORED_SAME":
			var kept: Array = source.marks.get("stored", []) if source != null else []
			return kept.reduce(func(most: int, r: Variant) -> int: return maxi(most, kept.count(r)), 0)
		"STORM":
			return int(entry.ctx.get("storm", 0))
		"PAID_TIMES":
			var ns: Array = entry.ctx["add_ns"] if entry.ctx.has("add_ns") else _paid(entry, source).get("ns", [])
			if d.has("i"):
				return int(ns[int(d["i"])]) if int(d["i"]) < ns.size() else 0
			return ns.reduce(func(sum: int, n: Variant) -> int: return sum + int(n), 0)
	return GannetEffects.value(ex, engine, entry, source, d)
