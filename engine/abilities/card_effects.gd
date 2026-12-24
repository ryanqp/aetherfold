class_name CardEffects
extends RefCounted
const MoreEffects = preload("res://engine/abilities/more_effects.gd")

## Effects that more than one card needs but that don't fit AbilityExecutor's basic list: modal spells, optional
## payments, free casts from hand / library / exile, copy effects, riot, graveyard-exile riders.
## Called by AbilityExecutor for kinds it doesn't know (after KeywordEffects). An effect that asks the player
## something asks first and changes the game after: a paused effect runs again from its start once answered.

const KINDS := ["REVEAL_TOP_BRANCH", "DRAW_HAND_SIZE", "WHEEL_GREATEST", "CHOOSE_RANDOM_OPPONENT", "EACH_DAMAGES_CONTROLLER", "SWAP_LIFE_TOTALS", "FIGHT_PAIRS", "EACH_PLAYER_CHOOSES", "DESTROY_CHOSEN", "PERMIT_GRAVEYARD_CAST", "MODAL", "POWER_DAMAGE_EACH", "CAST_FREE_FROM_HAND", "PAY_OPTIONAL", "GRANT_FLASH",
	"GAIN_KEYWORD_CHOICE", "BECOME_COPY", "COPY_PERMANENT", "EXILE_CARD", "GRAVEYARD_EXILED_WITH", "REVEAL_TOP_CAST_FREE",
	"EXILE_TOP_EACH_CAST_FREE", "RIOT"]


static func handles(kind: String) -> bool:
	return KINDS.has(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	match str(fx.kind):
		"SWAP_LIFE_TOTALS":
			## "Two target players exchange life totals." (CR 119.7): each gets the other's total.
			var ta := int(fx.params.get("a", 0))
			var tb := int(fx.params.get("b", 1))
			if ta < entry.targets.size() and tb < entry.targets.size():
				var pa := TargetingManager.decode_player(int(entry.targets[ta]))
				var pb := TargetingManager.decode_player(int(entry.targets[tb]))
				if pa >= 0 and pb >= 0 and pa != pb:
					var la: int = engine.state.players[pa].life
					var lb: int = engine.state.players[pb].life
					entry.ctx["life_diff"] = absi(la - lb)
					## (each gains or loses the difference; when one of them can't gain life, neither changes: CR 119.7)
					var low := pa if la < lb else pb
					if la != lb and not ex.life_gain_blocked(engine, low):
						var high := pb if low == pa else pa
						engine.state.players[high].life -= absi(la - lb)
						engine.state.log.append(EngineEnums.EventType.LIFE_CHANGE, entry.controller_id, {to_player = high, amount = absi(la - lb)})
						engine.gain_life(low, absi(la - lb))
					if engine.sba != null:
						engine.sba.check(engine)
		"REVEAL_TOP_BRANCH":
			## Coiling Oracle / Thrasios: reveal the top card; a land goes onto the battlefield, anything else to your hand.
			var rlib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, entry.controller_id)
			if rlib != null and not rlib.is_empty():
				var rtop: GameObject = engine.state.objects.get(int(rlib.object_ids[0]))
				if rtop != null and rtop.definition is CardDefinition:
					if (rtop.definition as CardDefinition).is_land():
						var rland: GameObject = engine.state.zones.move(rtop.object_id, EngineEnums.ZoneId.BATTLEFIELD, entry.controller_id)
						if rland != null and bool(fx.params.get("tapped", false)):
							engine.land_tapped(rland)
					elif bool(fx.params.get("draw", false)):
						engine.draw_card(entry.controller_id)
					else:
						engine.state.zones.move(rtop.object_id, EngineEnums.ZoneId.HAND, entry.controller_id)
		"DRAW_HAND_SIZE":
			## Ancient Excavation: draw as many cards as are in your hand; the discard that follows matches what was drawn.
			var dhz: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, entry.controller_id)
			var dn := dhz.size() if dhz != null else 0
			var got := 0
			for _k in dn:
				if engine.draw_card(entry.controller_id) != null:
					got += 1
			entry.ctx["drawn_this_way"] = got
		"WHEEL_GREATEST":
			## Windfall: everyone discards their hand, then draws as many as the biggest hand discarded.
			var most := 0
			var live: Array = []
			for wp in engine.state.players:
				if wp.lost:
					continue
				live.append(wp.player_id)
				var hz: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, wp.player_id)
				if hz == null:
					continue
				var hand_ids: Array = hz.object_ids.duplicate()
				most = maxi(most, hand_ids.size())
				for hid in hand_ids:
					engine.discard_card(wp.player_id, int(hid))
			for wpid in live:
				for _d in most:
					engine.draw_card(int(wpid))
		"CHOOSE_RANDOM_OPPONENT":
			## "Choose an opponent at random" (Vial Smasher the Fierce): remembered for "that player" later in the ability.
			var rivals: Array = []
			for rp in engine.state.players:
				if rp.player_id != entry.controller_id and not rp.lost:
					rivals.append(rp.player_id)
			if not rivals.is_empty():
				entry.ctx["chosen_opponent"] = int(rivals[engine.state.rng.randi_range(0, rivals.size() - 1)])
		"EACH_DAMAGES_CONTROLLER":
			## "Each creature deals 1 damage to its controller" (Rakdos Charm).
			var each_n := int(ex._value(engine, entry, source, fx.params.get("n", 1)))
			var bfz: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
			for eid in bfz.object_ids.duplicate():
				var ec: GameObject = engine.state.objects.get(eid)
				if ec != null and engine.is_creature_now(ec):
					ex._damage_player(engine, entry, ec.controller_id, each_n)
		"FIGHT_PAIRS":
			_fight_pairs(ex, engine, entry, source, fx)
		"EACH_PLAYER_CHOOSES":
			_each_player_chooses(ex, engine, entry, source, fx)
		"DESTROY_CHOSEN":
			for cid in entry.ctx.get("chosen_ids", []):
				var victim: GameObject = engine.state.objects.get(int(cid))
				if victim != null and victim.zone == EngineEnums.ZoneId.BATTLEFIELD:
					engine.destroy_permanent(victim)
			if engine.sba != null:
				engine.sba.check(engine)
		"PERMIT_GRAVEYARD_CAST":
			## Zul Ashur: "You may cast target Zombie creature card from your graveyard this turn."
			var pcard := ex._object_ref(engine, entry, source, fx.params.get("target", 0))
			if pcard != null and pcard.zone == EngineEnums.ZoneId.GRAVEYARD:
				pcard.marks["graveyard_cast_turn"] = engine.state.turn_number
		"MODAL":
			_modal(ex, engine, entry, source, fx)
		"POWER_DAMAGE_EACH":
			_power_damage_each(ex, engine, entry, source, fx)
		"CAST_FREE_FROM_HAND":
			_cast_free_from_hand(ex, engine, entry, fx)
		"PAY_OPTIONAL":
			_pay_optional(ex, engine, entry, fx)
		"GRANT_FLASH":
			if source != null and source.chosen_type != "":
				engine.state.flash_grants.append({"pid": entry.controller_id, "subtype": source.chosen_type, "turn": engine.state.turn_number})
		"GAIN_KEYWORD_CHOICE":
			_gain_keyword_choice(ex, engine, entry, source, fx)
		"BECOME_COPY":
			_become_copy(ex, engine, entry, source, fx)
		"COPY_PERMANENT":
			_copy_permanent(ex, engine, entry, source, fx)
		"EXILE_CARD":
			_exile_card(ex, engine, entry, source, fx)
		"GRAVEYARD_EXILED_WITH":
			_graveyard_exiled_with(ex, engine, entry, source)
		"REVEAL_TOP_CAST_FREE":
			_reveal_top_cast_free(ex, engine, entry)
		"EXILE_TOP_EACH_CAST_FREE":
			_exile_top_each_cast_free(ex, engine, entry)
		"RIOT":
			_riot(ex, engine, entry)


## "For each creature your opponents control, create a 4/4 Beast. Each of those tokens fights a different one of those creatures."
## The i-th token made by this spell fights the i-th matching creature.
static func _fight_pairs(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var tokens: Array = entry.ctx.get("created_ids", [])
	var targets: Array = ex._each(engine, entry, source, fx.params.get("query", {}))
	for i in mini(tokens.size(), targets.size()):
		var a: GameObject = engine.state.objects.get(int(tokens[i]))
		var b: GameObject = targets[i]
		if a == null or b == null or a.zone != EngineEnums.ZoneId.BATTLEFIELD or b.zone != EngineEnums.ZoneId.BATTLEFIELD:
			continue
		var pa := engine.power_of(a)
		var pb := engine.power_of(b)
		engine.damage_object(a, b, pa)
		engine.damage_object(b, a, pb)
	if engine.sba != null:
		engine.sba.check(engine)


## "Starting with the next opponent in turn order, each player chooses a creature you don't control": every player picks one
## matching creature (a person is asked; the bot picks the biggest threat for the caster and its own weakest for itself).
## The picks are remembered for DESTROY_CHOSEN.
static func _each_player_chooses(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var picked: Array = entry.ctx.get("chosen_ids", [])
	var order: Array = []
	for step in range(1, engine.state.players.size() + 1):
		order.append((entry.controller_id + step) % engine.state.players.size())
	for pid in order:
		if engine.state.players[int(pid)].lost:
			continue
		var link := "choose_%d" % int(pid)
		var pool: Array = []
		for o in ex._each(engine, entry, source, fx.params.get("query", {})):
			if not picked.has((o as GameObject).object_id):
				pool.append(o)
		if pool.is_empty():
			continue
		var options: Array = []
		for o2 in pool:
			options.append(ex._card_option(engine, (o2 as GameObject).object_id))
		var ans := ex._ask(engine, entry, int(pid), link, "Choose a creature you don't control... (it will be destroyed)", options)
		if ans.s == "paused":
			return
		if ans.s == "picked":
			picked.append(int(ans.value))
			continue
		## No person to ask: the caster takes the strongest, anyone else gives up their weakest.
		var best: GameObject = null
		for o3 in pool:
			var obj: GameObject = o3
			if best == null:
				best = obj
			elif int(pid) == entry.controller_id:
				if engine.power_of(obj) > engine.power_of(best):
					best = obj
			elif engine.power_of(obj) < engine.power_of(best):
				best = obj
		if best != null:
			picked.append(best.object_id)
	entry.ctx["chosen_ids"] = picked


## "At the beginning of your next upkeep, <effects>" (CR 603.7): a delayed triggered ability with these effects. It keeps the targets and
## what was done so far, for "that creature", "those cards", "that spell's mana value".
static func later(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var load := IrLoader.new()
	var abs: Array = load.from_dict({"abilities": [fx.params.get("ability", {})]})
	if abs.is_empty():
		return
	var ctx := entry.ctx.duplicate(true)
	for k in ["pick_slots", "picked_targets", "target_mvs", "still_if"]:
		ctx.erase(k)
	## (of what was answered, only what these effects depend on: a pick made then isn't an answer now)
	var known := {}
	for lfx in (abs[0] as Ability).effects:
		for gate in ["if_link", "if_not_link"]:
			var gl := str((lfx as AbilityEffect).params.get(gate, ""))
			if gl != "" and entry.choices.has(gl):
				known[gl] = entry.choices[gl]
	var d := {"step": str(fx.params.get("step", "END")), "whose": str(fx.params.get("whose", "ANY")), "turn": engine.state.turn_number, "step_index": int(engine.state.step),
		"controller": entry.controller_id, "object_id": entry.source_id, "effects": (abs[0] as Ability).effects, "ctx": ctx, "targets": entry.targets.duplicate(),
		"choices": known, "this_turn": bool(fx.params.get("this_turn", false))}
	if fx.params.has("who"):
		var pids := ex._players_for(engine, entry, str(fx.params["who"]))
		if pids.is_empty():
			return
		d["whose"] = "PLAYER"
		d["whose_id"] = int(pids[0])
	engine.state.delayed.append(d)


## "Return that card / those cards / them to the battlefield under their owners' control": the cards this ability moved, if they're still
## in the zone it put them in.
static func return_moved(engine: RulesEngine, entry: StackEntry, _source: GameObject, fx: AbilityEffect) -> void:
	var from := Query._zone_id(str(fx.params.get("from", "EXILE")))
	var ids: Array = (entry.ctx.get("moved_ids", []) as Array).filter(func(i) -> bool: return engine.state.objects.has(int(i)) and (engine.state.objects[int(i)] as GameObject).zone == from)
	if fx.params.has("of_slot"):
		var gone := int(entry.targets[int(fx.params["of_slot"])]) if int(fx.params["of_slot"]) < entry.targets.size() else 0
		ids = ids.filter(func(i) -> bool: return (engine.state.objects[int(i)] as GameObject).linked_from == gone)
	elif bool(fx.params.get("one", false)) and ids.size() > 1:
		ids = [ids[-1]]
	for id in ids:
		var o: GameObject = engine.state.objects[int(id)]
		match str(fx.params.get("to", "HAND")):
			"BATTLEFIELD":
				var back: GameObject = engine.state.zones.move(o.object_id, EngineEnums.ZoneId.BATTLEFIELD, entry.controller_id if bool(fx.params.get("mine", false)) else o.owner_id)
				if back == null:
					continue
				entry.ctx["last_moved"] = back.object_id
				back.tapped = back.tapped or bool(fx.params.get("tapped", false))
				var put: Dictionary = fx.params.get("counters", {})
				for c in put:
					back.counters[str(c)] = int(back.counters.get(str(c), 0)) + int(put[c])
			"GRAVEYARD":
				engine.state.zones.move(o.object_id, EngineEnums.ZoneId.GRAVEYARD, o.owner_id)
			"BOTTOM":
				engine.put_library_bottom(o.object_id, o.owner_id)
			_:
				engine.state.zones.move(o.object_id, EngineEnums.ZoneId.HAND, o.owner_id)


## "You may put a land card from among the milled cards into your hand" (they can be found in whatever public zone they went to, CR
## 701.17c), and "return a creature card from your graveyard to your hand", "exile two cards from your graveyard" with no target (`pool`).
static func take_cards(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var to := str(fx.params.get("to", "HAND"))
	var pool := str(fx.params.get("pool", "MILLED"))
	var ids: Array = entry.ctx.get("milled", [])
	if pool != "MILLED":
		ids = []
		for p in engine.state.players:
			if pool == "ANY" or p.player_id == pid:
				ids.append_array((engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, p.player_id) as Zone).object_ids)
	var legal: Array = []
	for id in ids:
		var o: GameObject = engine.state.objects.get(int(id))
		if o != null and o.zone in [EngineEnums.ZoneId.GRAVEYARD, EngineEnums.ZoneId.EXILE] and Query._matches(o, source if source != null else o, fx.params.get("filter", {}) as Dictionary) \
				and not (bool(fx.params.get("other", false)) and o.object_id == entry.source_id):
			legal.append(o.object_id)
	var picks: Array = []
	var want := ex._value(engine, entry, source, fx.params.get("n", 1))
	if bool(fx.params.get("all", false)):
		picks = legal
	elif bool(fx.params.get("random", false)):
		while picks.size() < want and picks.size() < legal.size():
			var left := legal.filter(func(l) -> bool: return not picks.has(l))
			picks.append(left[engine.state.rng.randi_range(0, left.size() - 1)])
	else:
		var place := {"HAND": "put into your hand", "TOP": "put on top of your library", "BOTTOM": "put on the bottom of your library", "BATTLEFIELD": "put onto the battlefield", "EXILE": "exile"}
		while picks.size() < want and picks.size() < legal.size():
			var options: Array = []
			var best := -1
			var best_mv := -1
			for id2 in legal:
				if picks.has(id2):
					continue
				options.append(ex._card_option(engine, int(id2)))
				var d := (engine.state.objects[id2] as GameObject).definition as CardDefinition
				## (the rival takes its best card back, and exiles its worst)
				var worth := 0 if d == null else (d.cmc if to != "EXILE" else 100 - d.cmc)
				if worth > best_mv:
					best_mv = worth
					best = int(id2)
			var ans := ex._ask(engine, entry, pid, "take_%d_%d" % [entry.cursor, picks.size()], "Choose a card to %s." % str(place.get(to, "")), options, bool(fx.params.get("may", false)))
			if ans.s == "paused":
				return
			if ans.s == "declined":
				break
			picks.append(int(ans.value) if ans.s == "picked" else best)
	var taken: Array = entry.ctx.get_or_add("milled_taken", [])
	for pk in picks:
		var card: GameObject = engine.state.objects.get(int(pk))
		if card == null:
			continue
		if to == "BOTTOM":
			engine.put_library_bottom(card.object_id, card.owner_id)
			continue
		var zone: int = {"HAND": EngineEnums.ZoneId.HAND, "TOP": EngineEnums.ZoneId.LIBRARY, "EXILE": EngineEnums.ZoneId.EXILE}.get(to, EngineEnums.ZoneId.BATTLEFIELD)
		var moved: GameObject = engine.state.zones.move(card.object_id, zone, pid if to == "BATTLEFIELD" else card.owner_id)
		if moved == null:
			continue
		if to == "TOP":
			var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, card.owner_id)
			lib.object_ids.erase(moved.object_id)
			lib.object_ids.push_front(moved.object_id)
		if bool(fx.params.get("tapped", false)):
			engine.land_tapped(moved)
		entry.ctx["last_moved"] = moved.object_id
		taken.append(moved)


# --- Modal spells (CR 700.2) ----------------------------------------------------------------------------

## "Choose one / three. You may choose the same mode more than once. If you control a commander, you may choose
## both instead." The modes are picked as the spell resolves (targets of a mode too), then run in printed order.
static func _mode_used_this_turn(engine: RulesEngine, source: GameObject, mode_index: int) -> bool:
	if source == null or (int(source.marks.get("modes_used_turn", -1)) != engine.state.turn_number and int(source.marks.get("modes_used_turn", -1)) != 0):
		return false
	return (source.marks.get("modes_used", []) as Array).has(mode_index)


static func _modal(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var modes: Array = fx.params.get("modes", [])
	if modes.is_empty():
		return
	## "Choose one that hasn't been chosen [this turn]": the modes taken before are out (Demonic Pact, Parapet Thrasher).
	var no_again := bool(fx.params.get("no_repeat_turn", false)) or bool(fx.params.get("no_repeat", false))
	var choose := mini(int(fx.params.get("choose", 1)), modes.size() if not bool(fx.params.get("repeat", false)) else 99)
	## Escalate (CR 702.120): the number of modes was chosen, and paid for, as the spell was cast.
	if entry.ctx.has("modes_n"):
		choose = clampi(int(entry.ctx["modes_n"]), 1, modes.size())
	## "Choose one or more" / "one or both" with no escalate: after the first mode the rest are optional.
	var up_to := int(fx.params.get("any_up_to", 0))
	if entry.ctx.has("modes_n"):
		up_to = 0
	var picks: Array = []
	## Spree / tiered: the modes were picked as it was cast.
	if entry.ctx.has("modes_fixed"):
		for i in entry.ctx["modes_fixed"]:
			if int(i) >= 0 and int(i) < modes.size():
				picks.append(int(i))
		choose = 0
		up_to = 0
	## "If you control a Wizard as you cast ~, you may choose two instead" (as_cast: what was true then, RulesEngine._spell_extras)
	if fx.params.get("more_if") is Dictionary and not entry.ctx.has("modes_n") and not entry.ctx.has("modes_fixed"):
		var more_if: Dictionary = fx.params["more_if"]
		if bool(entry.ctx["more_modes"]) if bool(more_if.get("cast", false)) and entry.ctx.has("more_modes") else ex._cond_holds(engine, entry, source, more_if["cond"]):
			choose = mini(int(more_if.get("min", 1)), modes.size())
			up_to = mini(int(more_if.n), modes.size())
	var both := false
	if bool(fx.params.get("both_if_commander", false)) and modes.size() == 2 and _controls_commander(engine, pid):
		var yn := ex._ask_yes_no(engine, entry, pid, "both_modes", "You control a commander: choose both modes?")
		if yn.s == "paused":
			return
		both = true if yn.s == "auto" else bool(yn.value)
	if both:
		for i in modes.size():
			picks.append(i)
	else:
		for n in choose:
			var options: Array = []
			for i in modes.size():
				if picks.has(i) and not bool(fx.params.get("repeat", false)):
					continue
				if no_again and _mode_used_this_turn(engine, source, i):
					continue
				options.append({"value": i, "label": _short(str((modes[i] as Dictionary).get("text", "Mode"))), "detail": str((modes[i] as Dictionary).get("text", ""))})
			if options.is_empty():
				break
			## "Choose one at random"
			if bool(fx.params.get("random", false)):
				if not entry.ctx.has("mode_rnd_%d" % n):
					entry.ctx["mode_rnd_%d" % n] = int((options[engine.state.rng.randi_range(0, options.size() - 1)] as Dictionary).value)
				picks.append(int(entry.ctx["mode_rnd_%d" % n]))
				continue
			var ans := ex._ask(engine, entry, pid, "mode_%d" % n, "Choose a mode (%d of %d)." % [n + 1, choose], options)
			if ans.s == "paused":
				return
			picks.append(int(ans.value) if ans.s == "picked" else _auto_mode(modes, picks if not no_again else range(modes.size()).filter(func(mi: int) -> bool: return picks.has(mi) or _mode_used_this_turn(engine, source, mi)), bool(fx.params.get("repeat", false))))
		## Further optional modes ("one or both", "one or more").
		var extra_n := 0
		while up_to > picks.size() and extra_n < 6:
			extra_n += 1
			var more: Array = []
			for i2 in modes.size():
				if not picks.has(i2):
					more.append({"value": i2, "label": _short(str((modes[i2] as Dictionary).get("text", "Mode"))), "detail": str((modes[i2] as Dictionary).get("text", ""))})
			if more.is_empty():
				break
			var ans2 := ex._ask(engine, entry, pid, "mode_more_%d" % extra_n, "Choose another mode? (%d chosen)" % picks.size() if not picks.is_empty() else "Choose a mode, or none.", more, true)
			if ans2.s == "paused":
				return
			## (the rival takes a mode when none is chosen yet: "choose up to one")
			if ans2.s == "auto" and picks.is_empty():
				picks.append(_auto_mode(modes, picks, false))
				continue
			if ans2.s != "picked":
				break
			picks.append(int(ans2.value))
		picks.sort()
	## "Choose one that hasn't been chosen this turn" (Parapet Thrasher): remember which modes were taken.
	if no_again and source != null:
		## (turn 0 = for as long as it's on the battlefield)
		var when := engine.state.turn_number if bool(fx.params.get("no_repeat_turn", false)) else 0
		var used: Array = source.marks.get("modes_used", []) if int(source.marks.get("modes_used_turn", -1)) == when else []
		for pk in picks:
			if not used.has(int(pk)):
				used.append(int(pk))
		source.marks["modes_used"] = used
		source.marks["modes_used_turn"] = when
	## Targets of each chosen mode.
	var chosen_targets: Array = []
	for k in picks.size():
		var mode: Dictionary = modes[int(picks[k])]
		var specs: Array = mode.get("targets", [])
		var ids: Array = []
		var hostile := TargetingManager.effects_hostile(_effects_of(mode))
		for j in specs.size():
			var spec: Dictionary = specs[j]
			var legal: Array = engine.targeting.legal_ids(engine, spec, source.object_id if source != null else -1)
			for taken in ids:
				legal.erase(taken)
			legal = legal.filter(func(lt: int) -> bool: return TargetingManager.fits_with(engine, spec, ids, lt))
			if legal.is_empty():
				ids.append(-1)
				continue
			var slot_hostile := TargetingManager.slot_hostile(spec, hostile)
			var best := -1
			var best_score := -1000000
			var options2: Array = []
			for tid in legal:
				var sc := TargetingManager.auto_score(engine, int(tid), pid, slot_hostile)
				if sc > best_score:
					best_score = sc
					best = int(tid)
				options2.append(_target_option(ex, engine, int(tid), pid))
			## ("up to one target ..." in a mode can be left empty)
			var may_skip := bool(spec.get("optional", false))
			var tans := ex._ask(engine, entry, pid, "mt_%d_%d" % [k, j], "Choose a target%s." % (" (or skip it)" if may_skip else ""), options2, may_skip)
			if tans.s == "paused":
				return
			if tans.s == "declined" or (tans.s == "auto" and may_skip and best_score < 0):
				ids.append(TargetingManager.NO_TARGET)
				continue
			ids.append(int(tans.value) if tans.s == "picked" else best)
		chosen_targets.append(ids)
	## The chosen modes take their place in the list right after this, each with its own targets, so a question halfway, "if you do" and
	## the rest work as they do anywhere else.
	var here := entry.effects[entry.cursor] as AbilityEffect if entry.cursor < entry.effects.size() else null
	if here != null and str(here.kind) in ["MODAL", "ROLL_DIE"] and str(here.kind) == str(fx.kind if not fx.params.has("row") else &"ROLL_DIE"):
		var list: Array = entry.effects.slice(0, entry.cursor + 1)
		for k3 in picks.size():
			var chosen_mode: Dictionary = modes[int(picks[k3])]
			var its := _effects_of(chosen_mode)
			var forget: Array = []
			for f3 in its:
				for key3 in ["link", "did_link"]:
					if (f3 as AbilityEffect).params.has(key3):
						forget.append(str((f3 as AbilityEffect).params[key3]))
			list.append(MoreEffects.scope(chosen_targets[k3], chosen_mode.get("targets", []), forget))
			list.append_array(its)
		list.append(MoreEffects.scope(entry.targets, entry.target_slots))
		list.append_array(entry.effects.slice(entry.cursor + 1))
		entry.effects = list
		return
	## A mode's "you may ..." is asked now, before any mode runs (a question asked halfway would run the earlier effects twice when
	## resolution picks up again).
	for k1 in picks.size():
		for raw1 in (modes[int(picks[k1])] as Dictionary).get("effects", []):
			var d1: Dictionary = raw1
			if str(d1.get("kind", "")) != "MAY":
				continue
			var mp: Dictionary = d1.get("params", {})
			var mlink := str(mp.get("link", ""))
			if mlink == "" or entry.choices.has(mlink):
				continue
			if bool(mp.get("people_only", false)) and not engine.interactive_seats.has(pid):
				entry.choices[mlink] = true
				continue
			var mans := ex._ask_yes_no(engine, entry, pid, mlink, str(mp.get("prompt", "You may.")))
			if mans.s == "paused":
				return
			entry.choices[mlink] = true if mans.s == "auto" else bool(mans.value)
	## Everything is decided: run the modes, each effect behind its gates ("if you do", "if it's blue", kicker ...).
	var saved: Array = entry.targets.duplicate()
	for k2 in picks.size():
		var mode2: Dictionary = modes[int(picks[k2])]
		entry.targets = (chosen_targets[k2] as Array).duplicate()
		entry.ctx.erase("t_seen")
		for raw in mode2.get("effects", []):
			var d: Dictionary = raw
			var f := AbilityEffect.new()
			f.kind = StringName(str(d.get("kind", "")))
			f.params = (d.get("params", {}) as Dictionary).duplicate(true)
			if str(f.kind) == "MAY" or not ex.gate_passes(engine, entry, source, f):
				continue
			ex._remember_targets(engine, entry)
			ex._apply(engine, entry, source, f)
	entry.targets = saved


static func _effects_of(mode: Dictionary) -> Array:
	var out: Array = []
	for raw in mode.get("effects", []):
		var f := AbilityEffect.new()
		f.kind = StringName(str((raw as Dictionary).get("kind", "")))
		f.params = ((raw as Dictionary).get("params", {}) as Dictionary).duplicate(true)
		out.append(f)
	return out


static func _short(t: String) -> String:
	return t if t.length() <= 70 else t.substr(0, 67) + "..."


static func _controls_commander(engine: RulesEngine, pid: int) -> bool:
	for cid in engine.state.players[pid].commander_ids:
		var c: GameObject = engine.state.objects.get(cid)
		if c != null and c.zone == EngineEnums.ZoneId.BATTLEFIELD and c.controller_id == pid:
			return true
	return false


## The rival's pick: damage to the opponent first, then drawing, then anything else; repeats the best mode.
static func _auto_mode(modes: Array, taken: Array, repeat: bool) -> int:
	var best := 0
	var best_score := -1
	for i in modes.size():
		if taken.has(i) and not repeat:
			continue
		var score := 0
		for raw in (modes[i] as Dictionary).get("effects", []):
			var d: Dictionary = raw
			var kind := str(d.get("kind", ""))
			var params: Dictionary = d.get("params", {})
			if kind == "DEAL_DAMAGE" and str(params.get("who", "")) == "EACH_OPPONENT":
				score += 4
			elif kind == "DRAW":
				score += 3
			elif kind == "PUMP":
				score += 2
			elif kind == "DEAL_DAMAGE_EACH":
				score += 1
			else:
				score += 1
		if score > best_score:
			best_score = score
			best = i
	return best


static func _target_option(ex: AbilityExecutor, engine: RulesEngine, tid: int, me: int) -> Dictionary:
	var pid := TargetingManager.decode_player(tid)
	if pid >= 0:
		return {"value": tid, "label": "You" if pid == me else "Opponent", "detail": "Player"}
	return ex._card_option(engine, tid)


# --- One-card effects -------------------------------------------------------------------------------------

## "Target creature you control deals damage equal to its power to each other creature and each opponent."
static func _power_damage_each(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var dealer := ex._object_ref(engine, entry, source, fx.params.get("source", 0))
	if dealer == null or dealer.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var dmg := engine.power_of(dealer)
	if dmg <= 0:
		return
	var victims: Array = []
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf != null:
		for oid in bf.object_ids:
			var o: GameObject = engine.state.objects.get(oid)
			if o != null and o.object_id != dealer.object_id and engine.is_creature_now(o):
				victims.append(o)
	for v in victims:
		engine.damage_object(dealer, v, dmg)
	for p in engine.state.players:
		if p.player_id != entry.controller_id and not p.lost:
			ex._damage_player(engine, entry, p.player_id, dmg)
	if engine.sba != null:
		engine.sba.check(engine)


## "You may cast a spell with mana value N or less from your hand without paying its mana cost."
static func _cast_free_from_hand(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	if hand == null:
		return
	var limit := int(fx.params.get("max_mv", 0))
	var cands: Array = []
	for oid in hand.object_ids:
		var c: GameObject = engine.state.objects.get(oid)
		if c != null and c.definition is CardDefinition:
			var d := c.definition as CardDefinition
			if not d.is_land() and d.cmc <= limit:
				cands.append(int(oid))
	if cands.is_empty():
		return
	var options: Array = []
	for oid in cands:
		options.append(ex._card_option(engine, int(oid)))
	var ans := ex._ask(engine, entry, pid, "free_hand", "Cast a spell with mana value %d or less for free?" % limit, options, true)
	if ans.s == "paused" or ans.s == "declined":
		return
	if ans.s == "picked":
		AbilityExecutor.PlayEffects.cast_asking(ex, engine, entry, pid, int(ans.value))
		return
	## The rival casts the most expensive card it can.
	cands.sort_custom(func(a, b) -> bool: return (engine.state.objects[a].definition as CardDefinition).cmc > (engine.state.objects[b].definition as CardDefinition).cmc)
	for oid in cands:
		if engine.cast_free(pid, int(oid)):
			return


## "You may pay {G}. If you do, ...": records whether the cost was paid in entry.choices[link] for if_link effects.
## `who` names another payer: "... unless that player pays {1}" (Rhystic Study) asks the player the trigger is about.
## "... unless that player sacrifices a creature or pays 3 life": the player picks one of `costs` they can pay, or doesn't pay. The link
## holds when it was paid. For "each opponent ... unless they ...", everyone is asked in turn order; the ones who didn't pay are kept
## for the effects that say "UNPAID" (AbilityExecutor._players_for).
static func _pay_costs(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect, link: String) -> void:
	var payers: Array = ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER")))
	var unpaid: Array = []
	for raw in payers:
		var pid := int(raw)
		var got := _pay_one_of(ex, engine, entry, pid, fx, "%s_p%d" % [link, pid])
		if got == "paused":
			return
		if got != "paid":
			unpaid.append(pid)
	entry.ctx["unpaid"] = unpaid
	entry.choices[link] = not payers.is_empty() and unpaid.is_empty()
	if engine.sba != null:
		engine.sba.check(engine)


## How many (or how much) a cost takes. "Pay life equal to ~'s power" depends on the permanent.
static func _cost_n(engine: RulesEngine, source: GameObject, c: Dictionary) -> int:
	if str(c.get("of", "")) == "SELF_POWER":
		return maxi(0, engine.power_of(source)) if source != null else 0
	return int(c.get("n", 1))


## The cards a player could use for one of those costs ([] for mana, life and the like).
static func _cost_cards(engine: RulesEngine, pid: int, source: GameObject, c: Dictionary) -> Array:
	var zone: int = {"discard": EngineEnums.ZoneId.HAND, "put_top": EngineEnums.ZoneId.HAND, "exile_gy": EngineEnums.ZoneId.GRAVEYARD}.get(str(c["kind"]), EngineEnums.ZoneId.BATTLEFIELD)
	var z: Zone = engine.state.zones.get_zone(zone, -1 if zone == EngineEnums.ZoneId.BATTLEFIELD else pid)
	var out: Array = []
	var q: Dictionary = c.get("query", {})
	for oid in (z.object_ids if z != null else []):
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or not (o.definition is CardDefinition) or (zone == EngineEnums.ZoneId.BATTLEFIELD and o.controller_id != pid and not bool(c.get("anyones", false))):
			continue
		if bool(c.get("other", false)) and source != null and o.object_id == source.object_id:
			continue
		if str(c["kind"]) == "tap" and o.tapped:
			continue
		if q.is_empty() or Query._matches(o, source if source != null else o, q):
			out.append(o.object_id)
	return out


static func _pay_one_of(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, fx: AbilityEffect, key: String) -> String:
	if entry.ctx.has(key + "_done"):
		return str(entry.ctx[key + "_done"])
	var source: GameObject = engine.state.objects.get(entry.source_id)
	var ps: PlayerState = engine.state.players[pid]
	var costs: Array = fx.params.get("costs", [])
	var options: Array = []
	var cards := {}
	for i in costs.size():
		var c: Dictionary = costs[i]
		var n := _cost_n(engine, source, c)
		var label := ""
		match str(c["kind"]):
			"mana":
				if engine.can_afford(pid, ManaCost.parse(str(c["cost"]))):
					label = "Pay %s" % str(c["cost"])
			"life":
				if ps.life >= n:
					label = "Pay %d life (you have %d)" % [n, ps.life]
			"energy":
				if ps.energy >= n:
					label = "Pay %s" % "{E}".repeat(n)
			"damage":
				label = "Take %d damage" % n
			"poison":
				label = "Get %d poison counter%s (you have %d)" % [n, "" if n == 1 else "s", ps.poison]
			_:
				cards[i] = _cost_cards(engine, pid, source, c)
				if (cards[i] as Array).size() >= n:
					label = "%s %s" % [{"sacrifice": "Sacrifice", "discard": "Discard", "exile_gy": "Exile from your graveyard:", "return": "Return to hand:", "exile": "Exile",
						"tap": "Tap", "put_top": "Put on top of your library:", "counter": "Put %d -1/-1 counter(s) on" % int(c.get("counters", 1))}[str(c["kind"])], "%d of these" % n if n > 1 else "one"]
		if label != "":
			options.append({"value": i, "label": label})
	if options.is_empty():
		entry.ctx[key + "_done"] = "unpaid"
		return "unpaid"
	var name := ex._name_of(engine, entry.source_id)
	var ans := ex._ask(engine, entry, pid, key, str(fx.params.get("prompt", "%s: pay to stop its effect? (or decline)" % name)), options, true)
	if ans.s == "paused":
		return "paused"
	var pick := -1
	if ans.s == "picked":
		pick = int(ans.value)
	elif ans.s == "auto":
		pick = _bot_cost(engine, entry, pid, costs, options, cards, float(fx.params.get("stake", -1.0)))
	if pick < 0:
		entry.ctx[key + "_done"] = "unpaid"
		return "unpaid"
	var cost: Dictionary = costs[pick]
	var need := _cost_n(engine, source, cost)
	match str(cost["kind"]):
		"poison":
			ps.poison += need
		"mana":
			if not engine.pay_now(pid, ManaCost.parse(str(cost["cost"]))):
				entry.ctx[key + "_done"] = "unpaid"
				return "unpaid"
		"energy":
			ps.spend_energy(need)
		"life":
			var lf := AbilityEffect.new()
			lf.kind = &"LOSE_LIFE"
			lf.params = {"n": need, "who": "PID_%d" % pid}
			ex._apply(engine, entry, source, lf)
		"damage":
			ex._damage_player(engine, entry, pid, need)
		_:
			var left: Array = (cards[pick] as Array).duplicate()
			left.sort_custom(func(a, b) -> bool: return engine.kw._value_of(int(a)) < engine.kw._value_of(int(b)))
			var chosen: Array = []
			if bool(cost.get("random", false)):
				engine.state.rng.shuffle(left)
				chosen = left.slice(0, need)
			while chosen.size() < need:
				var opts: Array = []
				for oid in left:
					opts.append(ex._card_option(engine, int(oid)))
				var which := ex._ask(engine, entry, pid, "%s_card%d" % [key, chosen.size()], "%s: which one?" % name, opts) if left.size() > 1 else {"s": "auto"}
				if which.s == "paused":
					return "paused"
				var got := int(which.value) if which.s == "picked" else int(left[0])
				chosen.append(got)
				left.erase(got)
			for oid2 in chosen:
				var o: GameObject = engine.state.objects.get(int(oid2))
				if o == null:
					continue
				match str(cost["kind"]):
					"sacrifice":
						ex.note_sacrificed(engine, entry, o)
						engine.state.zones.sacrifice(o.object_id)
					"discard":
						engine.discard_card(pid, o.object_id)
					"exile_gy", "exile":
						var xo: GameObject = engine.state.zones.move(o.object_id, EngineEnums.ZoneId.EXILE, o.owner_id)
						## (Wormfang Drake returns "the exiled card" later, CR 607.2a)
						if xo != null and source != null:
							var links: Array = engine.state.exile_links.get(source.object_id, [])
							links.append(xo.object_id)
							engine.state.exile_links[source.object_id] = links
							xo.marks["exiled_with"] = source.object_id
					"return":
						engine.state.zones.move(o.object_id, EngineEnums.ZoneId.HAND, o.owner_id)
					"tap":
						o.tapped = true
					"counter":
						engine.add_counters(o, "-1/-1", int(cost.get("counters", 1)))
					"put_top":
						engine.state.zones.move(o.object_id, EngineEnums.ZoneId.LIBRARY, pid)
	entry.ctx[key + "_done"] = "paid"
	return "paid"


## What the bot pays: the cheapest way, when it costs less than what happens otherwise. -1 = it doesn't pay.
static func _bot_cost(engine: RulesEngine, entry: StackEntry, pid: int, costs: Array, options: Array, cards: Dictionary, known: float = -1.0) -> int:
	## how bad not paying is, roughly, on the scale of KeywordRules._value_of
	var stake := known if known >= 0.0 else 6.0
	if known < 0.0 and entry.cursor + 1 < entry.effects.size() and entry.effects[entry.cursor + 1] is AbilityEffect:
		var next := entry.effects[entry.cursor + 1] as AbilityEffect
		var amount: Variant = next.params.get("n", 0)
		if str(next.kind) in ["LOSE_LIFE", "DEAL_DAMAGE"] and not (amount is Dictionary):
			stake = float(amount) * (2.0 if engine.state.players[pid].life > 10 else 5.0)
		elif str(next.kind) in ["SACRIFICE", "TAP"] and bool(next.params.get("self", false)):
			stake = float(engine.kw._value_of(entry.source_id)) * (1.0 if str(next.kind) == "SACRIFICE" else 0.4)
	var best := -1
	var best_price := stake
	for o in options:
		var c: Dictionary = costs[int(o.value)]
		var n := float(_cost_n(engine, engine.state.objects.get(entry.source_id), c))
		var price := 0.0
		match str(c["kind"]):
			"mana":
				price = 1.0
			"energy", "tap":
				price = n
			"poison":
				price = n * 2.0
				if engine.state.players[pid].poison + int(n) >= 10:
					continue
			"life", "damage":
				price = n * (1.0 if engine.state.players[pid].life > 10 else 4.0)
				if engine.state.players[pid].life <= int(n):
					continue
			_:
				var vals: Array = (cards[int(o.value)] as Array).map(func(id) -> int:
					var co: GameObject = engine.state.objects.get(int(id))
					return 1 if co != null and co.is_token else maxi(3, engine.kw._value_of(int(id))))
				vals.sort()
				for i in int(n):
					price += float(vals[i]) * (0.6 if str(c["kind"]) in ["discard", "return", "put_top"] else (0.2 if str(c["kind"]) == "exile_gy" else 1.0))
		if price < best_price:
			best_price = price
			best = int(o.value)
	return best


static func _pay_optional(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var link := str(fx.params.get("link", "paid"))
	if fx.params.get("costs") is Array:
		_pay_costs(ex, engine, entry, fx, link)
		return
	## ("You may sacrifice ~ and pay {2}": not when ~ isn't there any more)
	if bool(fx.params.get("with_self", false)):
		var here: GameObject = engine.state.objects.get(entry.source_id)
		if here == null or here.zone != EngineEnums.ZoneId.BATTLEFIELD or here.controller_id != pid:
			entry.choices[link] = false
			return
	var who := str(fx.params.get("who", ""))
	if who != "":
		var payers: Array = ex._players_for(engine, entry, who)
		if payers.is_empty():
			entry.choices[link] = false
			return
		pid = int(payers[0])
		var tax := ManaCost.parse(str(fx.params.get("cost", "")))
		## "... unless that player pays {X}, where X is ~'s power." (Esper Sentinel): X worked out now.
		if fx.params.has("x"):
			tax = ManaCost.new()
			tax.generic = maxi(0, ex._value(engine, entry, engine.state.objects.get(entry.source_id), fx.params["x"]))
		## "... unless that player pays 3 life." (CR 119.4: only with that much life)
		var tlife := int(fx.params.get("life", 0))
		if not engine.can_afford(pid, tax) or engine.state.players[pid].life < tlife:
			entry.choices[link] = false
			return
		var src_name := ex._name_of(engine, entry.source_id)
		var tprice := tax.to_text() if tlife == 0 else ("%d life" % tlife if tax.is_zero() else "%s and %d life" % [tax.to_text(), tlife])
		var tans := ex._ask_yes_no(engine, entry, pid, link + "_q", "Pay %s for %s? If you don't, its effect happens (%s controls it)." % [tprice, src_name, engine.state.players[entry.controller_id].name])
		if tans.s == "paused":
			return
		var tyes := true if tans.s == "auto" else bool(tans.value)
		entry.choices[link] = tyes and engine.pay_now(pid, tax)
		if bool(entry.choices[link]) and tlife > 0:
			var tlf := AbilityEffect.new()
			tlf.kind = &"LOSE_LIFE"
			tlf.params = {"n": tlife, "who": who}
			ex._apply(engine, entry, engine.state.objects.get(entry.source_id), tlf)
		return
	## Energy or life instead of mana: "you may pay {E}{E}" / "you may pay 2 life".
	if fx.params.has("energy") or fx.params.has("life"):
		var ps: PlayerState = engine.state.players[pid]
		var psrc: GameObject = engine.state.objects.get(entry.source_id)
		if fx.params.get("energy") is String:
			_any_energy(ex, engine, entry, ps, link, str(fx.params["energy"]) == "SOME")
			return
		var energy := ex._value(engine, entry, psrc, fx.params.get("energy", 0))
		## (an amount that comes to 0 is paid by saying yes)
		if fx.params.get("energy") is Dictionary and energy <= 0:
			entry.ctx["energy_paid"] = 0
			entry.choices[link] = true
			return
		var life := ex._value(engine, entry, psrc, fx.params.get("life", 0))
		if (energy > 0 and ps.energy < energy) or (fx.params.has("life") and ps.life < life):
			entry.choices[link] = false
			return
		var what := ("{E}".repeat(energy) + " (you have %d)" % ps.energy) if energy > 0 else "%d life" % life
		var pans := ex._ask_yes_no(engine, entry, pid, link + "_q", "Pay %s?" % what)
		if pans.s == "paused":
			return
		var pyes := true if pans.s == "auto" else bool(pans.value)
		if pyes:
			if energy > 0:
				ps.spend_energy(energy)
				entry.ctx["energy_paid"] = energy
			else:
				var lf := AbilityEffect.new()
				lf.kind = &"LOSE_LIFE"
				lf.params = {"n": life, "who": "CONTROLLER"}
				ex._apply(engine, entry, psrc, lf)
		entry.choices[link] = pyes
		return
	## "You may tap another untapped Citizen you control. If you do, ..." (Civil Servant): the payment is tapping one of your
	## untapped permanents that matches (not the source); "if you do" only when one was tapped.
	## "You may sacrifice another creature / discard a land card / exile a creature card from your graveyard. If you do, ...": the
	## payer picks what (or declines); the link holds only when it was all paid (the bot pays with the least valuable cards).
	if fx.params.get("opt_cost") is Dictionary:
		var oc: Dictionary = fx.params["opt_cost"]
		var osrc: GameObject = engine.state.objects.get(entry.source_id)
		var okind := str(oc.get("kind", ""))
		var oneed := maxi(1, int(oc.get("n", 1)))
		var oq: Dictionary = (oc.get("query", {}) as Dictionary).duplicate()
		var ocands: Array = []
		var ozones := {"discard": EngineEnums.ZoneId.HAND, "exile_gy": EngineEnums.ZoneId.GRAVEYARD}
		var ozone: int = ozones.get(okind, EngineEnums.ZoneId.BATTLEFIELD)
		## ("sacrifice an artifact or discard a card": either one, and how each card would be paid)
		var way := {}
		var either: Dictionary = oc.get("or", {})
		for one in ([oc] if either.is_empty() else [oc, either]):
			var onez: int = ozones.get(str(one["kind"]), EngineEnums.ZoneId.BATTLEFIELD)
			var oneq: Dictionary = one.get("query", {})
			var oz: Zone = engine.state.zones.get_zone(onez, -1 if onez == EngineEnums.ZoneId.BATTLEFIELD else pid)
			for ooid in (oz.object_ids if oz != null else []):
				var oo: GameObject = engine.state.objects.get(ooid)
				if oo == null or not (oo.definition is CardDefinition):
					continue
				if onez == EngineEnums.ZoneId.BATTLEFIELD and oo.controller_id != pid:
					continue
				if str(one["kind"]) == "tap" and oo.tapped:
					continue
				if bool(one.get("other", false)) and osrc != null and oo.object_id == osrc.object_id:
					continue
				if not oneq.is_empty() and not Query._matches(oo, osrc if osrc != null else oo, oneq):
					continue
				ocands.append(oo.object_id)
				way[oo.object_id] = str(one["kind"])
		## ("you may pay {1} and discard a card": both or neither)
		var omana := ManaCost.parse(str(fx.params.get("cost", "")))
		if ocands.size() < oneed or (not omana.is_zero() and not engine.can_afford(pid, omana)):
			entry.choices[link] = false
			return
		var opicked: Array = (entry.ctx.get(link + "_opt_picked", []) as Array).duplicate()
		while opicked.size() < oneed:
			var oleft: Array = ocands.filter(func(c): return not opicked.has(int(c)))
			oleft.sort_custom(func(a, b) -> bool: return engine.kw._value_of(int(a)) < engine.kw._value_of(int(b)))
			var oopts: Array = []
			for oc_id in oleft:
				oopts.append(ex._card_option(engine, int(oc_id)))
			var verbs := {"sacrifice": "Sacrifice", "discard": "Discard", "exile_gy": "Exile from your graveyard", "tap": "Tap"}
			var overb := str(verbs.get(okind, "Pay with"))
			if not either.is_empty():
				overb = "%s (from the battlefield) or %s (from your hand)" % [overb, str(verbs.get(str(either["kind"]), "")).to_lower()] if okind == "sacrifice" \
					else "%s (from your hand) or %s (from the battlefield)" % [overb, str(verbs.get(str(either["kind"]), "")).to_lower()]
			var oans := ex._ask(engine, entry, pid, "%s_opt_%d" % [link, opicked.size()], "%s one%s for %s? (or decline)" % [overb, "" if omana.is_zero() else " and pay %s" % omana.to_text(),
				ex._name_of(engine, entry.source_id)], oopts, true)
			if oans.s == "paused":
				entry.ctx[link + "_opt_picked"] = opicked
				return
			if oans.s == "declined":
				entry.choices[link] = false
				return
			opicked.append(int(oans.value) if oans.s == "picked" else int(oleft[0]))
		entry.ctx.erase(link + "_opt_picked")
		for opid in opicked:
			var po: GameObject = engine.state.objects.get(int(opid))
			if po == null or po.zone != (ozone if either.is_empty() else int(ozones.get(str(way.get(int(opid), "")), EngineEnums.ZoneId.BATTLEFIELD))):
				entry.choices[link] = false
				return
		if not omana.is_zero() and not engine.pay_now(pid, omana):
			entry.choices[link] = false
			return
		for opid2 in opicked:
			var po2: GameObject = engine.state.objects.get(int(opid2))
			match str(way.get(int(opid2), okind)):
				"sacrifice":
					## ("When you do, ~ deals damage equal to that creature's power": the sacrificed creature's last power)
					ex.note_sacrificed(engine, entry, po2)
					engine.state.zones.sacrifice(po2.object_id)
				"discard":
					engine.discard_card(pid, po2.object_id)
				"tap":
					po2.tapped = true
				"exile_gy":
					var pxo: GameObject = engine.state.zones.move(po2.object_id, EngineEnums.ZoneId.EXILE, po2.owner_id)
					entry.ctx["paid_card"] = pxo.object_id if pxo != null else 0
		if engine.sba != null:
			engine.sba.check(engine)
		entry.choices[link] = true
		return
	if fx.params.get("tap_own") is Dictionary:
		var tsrc: GameObject = engine.state.objects.get(entry.source_id)
		var tq: Dictionary = (fx.params["tap_own"] as Dictionary).duplicate()
		tq["controller"] = "SOURCE_CONTROLLER"
		var cands: Array = []
		for o in ex._each(engine, entry, tsrc, tq):
			var go := o as GameObject
			if not go.tapped and (tsrc == null or go.object_id != tsrc.object_id):
				cands.append(go.object_id)
		if cands.is_empty():
			entry.choices[link] = false
			return
		var topts: Array = []
		for cid in cands:
			topts.append(ex._card_option(engine, int(cid)))
		var tans := ex._ask(engine, entry, pid, link + "_tap", "Tap one to pay for %s? (or decline)" % ex._name_of(engine, entry.source_id), topts, true)
		if tans.s == "paused":
			return
		if tans.s == "declined":
			entry.choices[link] = false
			return
		var tpick := int(tans.value) if tans.s == "picked" else int(cands[0])
		var tobj: GameObject = engine.state.objects.get(tpick)
		if tobj == null or tobj.tapped:
			entry.choices[link] = false
			return
		tobj.tapped = true
		entry.choices[link] = true
		return
	var cost := ManaCost.parse(str(fx.params.get("cost", "")))
	## "You may pay {X}. When you do, ~ deals X damage to any target." / "... pay {X}{R}. If you do, ..." (Flameblast Dragon): the
	## payer picks X (0 means not paying; the bot pays the most it can) and what follows uses that X (CR 107.3).
	## (an X the card sets - "where X is the number of +1/+1 counters on it" - is worked out, not chosen)
	if cost.x > 0 and fx.params.has("x"):
		var fixed_x := maxi(0, ex._value(engine, entry, engine.state.objects.get(entry.source_id), fx.params["x"]))
		var per_f := cost.x
		cost = cost.duplicate_cost()
		cost.x = 0
		cost.generic += fixed_x * per_f
	if cost.x > 0:
		var per := cost.x
		var base := cost.duplicate_cost()
		base.x = 0
		var most := mini(engine.max_x_for(pid, base, per), 20)
		if most <= 0:
			entry.choices[link] = false
			return
		var xopts: Array = []
		for xv in range(1, most + 1):
			xopts.append({"value": xv, "label": "X = %d" % xv, "detail": ""})
		var xans := ex._ask(engine, entry, pid, link + "_x", "Pay %s: choose X (or decline)." % cost.to_text(), xopts, true)
		if xans.s == "paused":
			return
		if xans.s == "declined":
			entry.choices[link] = false
			return
		var xpick := most if xans.s == "auto" else int(xans.value)
		var full := base.duplicate_cost()
		full.generic += xpick * per
		var xpaid := engine.pay_now(pid, full)
		if xpaid:
			entry.ctx["x"] = xpick
		entry.choices[link] = xpaid
		return
	if not engine.can_afford(pid, cost):
		entry.choices[link] = false
		return
	var ans := ex._ask_yes_no(engine, entry, pid, link + "_q", "Pay %s?" % cost.to_text())
	if ans.s == "paused":
		return
	var yes := true if ans.s == "auto" else bool(ans.value)
	entry.choices[link] = yes and engine.pay_now(pid, cost)


## "{G}: ~ gains your choice of reach, trample, or haste until end of turn."
static func _gain_keyword_choice(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var opts: Array = fx.params.get("options", [])
	var options: Array = []
	for o in opts:
		options.append({"value": str(o), "label": str(o), "detail": ""})
	var ans := ex._ask(engine, entry, entry.controller_id, "kw_choice", "Choose a keyword.", options)
	if ans.s == "paused":
		return
	var pick := str(ans.value) if ans.s == "picked" else ("Trample" if opts.has("Trample") else str(opts[0]))
	var pump := AbilityEffect.new()
	pump.kind = &"PUMP"
	pump.params = {"self": true, "keywords": [pick], "duration": "END_OF_TURN"}
	ex._apply(engine, entry, source, pump)


## Layer 1 (CR 707): the source becomes a copy of the target, keeping its name and this ability.
static func _become_copy(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var target := ex._object_ref(engine, entry, source, fx.params.get("target", 0))
	if target == null or target.zone != EngineEnums.ZoneId.BATTLEFIELD or target.object_id == source.object_id or not (target.definition is CardDefinition):
		return
	var ans := ex._ask_yes_no(engine, entry, entry.controller_id, "copy_it", "Have %s become a copy of %s?" % [ex._name_of(engine, source.object_id), ex._name_of(engine, target.object_id)], [target.object_id])
	if ans.s == "paused":
		return
	if ans.s == "picked" and not bool(ans.value):
		return
	if ans.s == "auto" and engine.power_of(target) <= engine.power_of(source):
		return
	## CR 707.2: it takes the copiable values of the other permanent (no duration here, so for good), "except its name is ~ and it has
	## this ability": the name stays and the copying ability is kept next to the copied ones.
	var own: CardDefinition = source.definition as CardDefinition
	var copy := (target.definition as CardDefinition).copy_def()
	copy.name = own.name
	var kept: Ability = null
	for a in own.abilities:
		if a is Ability and str((a as Ability).ability_id) == str(entry.ability_id):
			kept = a
	if kept == null:
		## Not found by id (an ability put on the stack by hand): the one that holds this effect.
		for a in own.abilities:
			if a is Ability:
				for e in (a as Ability).effects:
					if (e as AbilityEffect).kind == &"BECOME_COPY":
						kept = a
	if kept != null:
		var abilities: Array = []
		for a in copy.abilities:
			if not (a is Ability and str((a as Ability).ability_id) == str(kept.ability_id)):
				abilities.append(a)
		abilities.append(kept)
		copy.abilities = abilities
	## "... until end of turn": the printed card comes back at cleanup (LayerManager.clear_until_eot).
	if str(fx.params.get("duration", "")) == "END_OF_TURN" and not source.marks.has("copy_revert"):
		source.marks["copy_revert"] = own
	## (it's its own card again once it leaves the battlefield, CR 400.7)
	if source.printed_def == null:
		source.printed_def = own
	source.definition = copy
	if engine.sba != null:
		engine.sba.check(engine)


## "Each other creature you control becomes a copy of target creature until end of turn, except it isn't legendary." (CR 707.2): the
## permanents named (AbilityExecutor._affected) take the copiable values of `of` - a target's number, "SELF", "TRIGGER_OBJECT" - with the
## exceptions (OracleIr._copy_exceptions; `this_ability` keeps the ability this effect is from).
static func _copy_permanent(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var ref: Variant = fx.params.get("of", 0)
	var model := ex._object_ref(engine, entry, source, ref)
	var values: CardDefinition = null
	if model != null:
		values = null if model.face_down else model.definition as CardDefinition
	else:
		## It's gone ("whenever a creature dies, ... becomes a copy of that creature"): what it was as it left (CR 608.2h).
		var gone := 0
		if str(ref) == "TRIGGER_OBJECT":
			gone = int(entry.ctx.get("object_id", 0))
		elif str(ref) == "SELF":
			gone = entry.source_id
		elif not (ref is String) and int(ref) >= 0 and int(ref) < entry.targets.size():
			gone = int(entry.targets[int(ref)])
		values = engine.state.left_defs.get(gone) as CardDefinition
	if values == null:
		return
	for o0 in ex._affected(engine, entry, source, fx):
		var o := o0 as GameObject
		if (model != null and o.object_id == model.object_id) or o.face_down or not (o.definition is CardDefinition):
			continue
		var own := o.definition as CardDefinition
		var copy := values.copy_def()
		var spec: Dictionary = (fx.params.get("except", {}) as Dictionary).duplicate(true)
		if str(spec.get("name", "")) == "~":
			spec["name"] = own.name
		ZoneManager.apply_copy_exceptions(copy, spec)
		if bool(spec.get("this_ability", false)):
			for a in own.abilities:
				if a is Ability and str((a as Ability).ability_id) == str(entry.ability_id):
					var others: Array = copy.abilities.filter(func(b) -> bool: return not (b is Ability) or str((b as Ability).ability_id) != str(entry.ability_id))
					others.append(a)
					copy.abilities = others
					break
		var lasts := str(fx.params.get("duration", ""))
		if lasts == "":
			o.marks.erase("copy_revert")
		elif not o.marks.has("copy_revert"):
			o.marks["copy_revert"] = own
		o.marks.erase("copy_until")
		if lasts == "UNTIL_YOUR_NEXT_TURN":
			o.marks["copy_until"] = entry.controller_id
		if o.printed_def == null:
			o.printed_def = own
		o.definition = copy
		engine.state.log.append(EngineEnums.EventType.NOTE, entry.controller_id, {"text": "%s becomes a copy of %s." % [own.name, values.name]})
	if engine.sba != null:
		engine.sba.check(engine)


## Exile a card from a graveyard; remembers whether it was a creature card (Deathgorge Scavenger's riders).
static func _exile_card(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var card := ex._object_ref(engine, entry, source, fx.params.get("target", 0))
	if card == null or card.zone != EngineEnums.ZoneId.GRAVEYARD or not (card.definition is CardDefinition):
		return
	var is_creature := (card.definition as CardDefinition).is_creature()
	var moved: GameObject = engine.state.zones.move(card.object_id, EngineEnums.ZoneId.EXILE, card.owner_id)
	if moved != null:
		entry.ctx["exiled_creature"] = is_creature
		entry.ctx["exiled_noncreature"] = not is_creature


## Bronzebeak Foragers: "Put target card with mana value X exiled with ~ into its owner's graveyard. You gain X life."
## X is known only when the ability is paid for, so the card is picked as it resolves. With no such card X becomes 0.
static func _graveyard_exiled_with(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	if source == null:
		return
	var x := int(entry.ctx.get("x", 0))
	var linked: Array = engine.state.exile_links.get(source.object_id, [])
	var cands: Array = []
	for oid in linked:
		var c: GameObject = engine.state.objects.get(int(oid))
		if c != null and c.zone == EngineEnums.ZoneId.EXILE and c.definition is CardDefinition and (c.definition as CardDefinition).cmc == x:
			cands.append(int(oid))
	if cands.is_empty():
		entry.ctx["x"] = 0
		return
	var pick := int(cands[0])
	if cands.size() > 1:
		var options: Array = []
		for oid in cands:
			options.append(ex._card_option(engine, int(oid)))
		var ans := ex._ask(engine, entry, entry.controller_id, "exiled_with", "Choose a card exiled with %s." % ex._name_of(engine, source.object_id), options)
		if ans.s == "paused":
			return
		if ans.s == "picked":
			pick = int(ans.value)
	var card: GameObject = engine.state.objects.get(pick)
	linked.erase(pick)
	engine.state.exile_links[source.object_id] = linked
	engine.state.zones.move(pick, EngineEnums.ZoneId.GRAVEYARD, card.owner_id)


## Descendants' Path: reveal the top card; a creature card that shares a creature type with a creature you control
## may be cast for free; otherwise it goes to the bottom of the library.
static func _reveal_top_cast_free(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> void:
	var pid := entry.controller_id
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	if lib == null or lib.is_empty():
		return
	var top_id := int(lib.object_ids[0])
	var top: GameObject = engine.state.objects.get(top_id)
	if top == null or not (top.definition is CardDefinition):
		return
	var def := top.definition as CardDefinition
	var qualifies := false
	if def.is_creature():
		var mine := Query._subtype_words(def.type_line)
		var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
		if bf != null:
			for oid in bf.object_ids:
				var o: GameObject = engine.state.objects.get(oid)
				if o == null or o.controller_id != pid or not engine.is_creature_now(o) or not (o.definition is CardDefinition):
					continue
				var theirs: PackedStringArray = Query._subtype_words((o.definition as CardDefinition).type_line)
				for t in theirs:
					if mine.has(t):
						qualifies = true
				if Query._is_changeling(def, def.type_line) or Query._is_changeling(o.definition as CardDefinition, (o.definition as CardDefinition).type_line):
					qualifies = true
	if qualifies:
		var ans := ex._ask_yes_no(engine, entry, pid, "reveal_cast", "%s shares a creature type with one of yours. Cast it without paying its mana cost? (No puts it on the bottom of your library.)" % def.name, [top_id])
		if ans.s == "paused":
			return
		if (ans.s == "auto" or bool(ans.value)) and AbilityExecutor.PlayEffects.cast_asking(ex, engine, entry, pid, top_id) != "no":
			return
	engine.put_library_bottom(top_id, pid)


## Etali: exile the top card of each player's library, then cast any number of the spells for free.
static func _exile_top_each_cast_free(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> void:
	var pid := entry.controller_id
	if not entry.ctx.has("et_ids"):
		var ids: Array = []
		for p in engine.state.players:
			var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, p.player_id)
			if lib == null or lib.is_empty():
				continue
			var moved: GameObject = engine.state.zones.move(int(lib.object_ids[0]), EngineEnums.ZoneId.EXILE, p.player_id)
			if moved != null:
				ids.append(moved.object_id)
		entry.ctx["et_ids"] = ids
	var done: Array = entry.ctx.get("et_done", [])
	for oid in entry.ctx["et_ids"]:
		if done.has(oid):
			continue
		var c: GameObject = engine.state.objects.get(int(oid))
		if c == null or c.zone != EngineEnums.ZoneId.EXILE or not (c.definition is CardDefinition) or (c.definition as CardDefinition).is_land():
			done.append(oid)
			entry.ctx["et_done"] = done
			continue
		var ans := ex._ask_yes_no(engine, entry, pid, "et_%d" % int(oid), "Cast %s without paying its mana cost?" % (c.definition as CardDefinition).name, [int(oid)])
		if ans.s == "paused":
			return
		if (ans.s == "auto" or bool(ans.value)) and AbilityExecutor.PlayEffects.cast_asking(ex, engine, entry, pid, int(oid)) == "paused":
			return
		done.append(oid)
		entry.ctx["et_done"] = done


## Riot (CR 702.136): the creature enters with your choice of a +1/+1 counter or haste.
static func _riot(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> void:
	var obj: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var ans := ex._ask_yes_no(engine, entry, entry.controller_id, "riot", "Riot: put a +1/+1 counter on %s? (No: it gains haste.)" % ex._name_of(engine, obj.object_id), [obj.object_id])
	if ans.s == "paused":
		return
	if ans.s == "auto" or bool(ans.value):
		engine.add_counters(obj, "+1/+1", 1)
	else:
		obj.granted_haste = true


## "You may pay any amount of {E}" (at_least_one: "one or more {E}"): how much is the payer's choice; the bot pays it all.
static func _any_energy(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, ps: PlayerState, link: String, at_least_one: bool) -> void:
	var options: Array = []
	for n in range(1 if at_least_one else 0, ps.energy + 1):
		options.append({"value": n, "label": "Pay %d {E}" % n})
	if options.is_empty() or (options.size() == 1 and not at_least_one):
		entry.ctx["energy_paid"] = 0
		entry.choices[link] = not at_least_one
		return
	var ans := ex._ask(engine, entry, ps.player_id, link + "_q", "Pay how much energy? (you have %d)" % ps.energy, options, at_least_one)
	if ans.s == "paused":
		return
	var pays := ps.energy if ans.s == "auto" else (0 if ans.s == "declined" else int(ans.value))
	ps.spend_energy(pays)
	entry.ctx["energy_paid"] = pays
	entry.choices[link] = pays > 0 or not at_least_one
