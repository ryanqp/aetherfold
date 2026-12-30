extends RefCounted
## The effects LarkWords writes, asked by MireEffects after its own:
##   SPREAD_KIND {query}         a kind of counter on one of those permanents, you choose: one of that kind on each of the others
##   COUNTER_ON_PAID {name, n}   counters on the creature tapped to cast the spell
##   BRING {zones, query, n, may, total, tapped}  up to n cards like that from your hand and/or graveyard onto the battlefield (total mana value at
##                               most `total`); with `onto` they enter attached to that
##   FOUND_HOME {}             the card just looked for goes to its owner's hand or graveyard, you choose

##   RETARGET_ANY {}             new targets for any number of the other spells and abilities on the stack
##   BINNED_BACK {filter}        a card like that which surveilling just put into your graveyard goes to your hand
##   PROTECT_KIND {target}       protection from a card type you choose, until end of turn
##   KEEP_A_COLOR {}             each player keeps one card of each color of their hand, and their lands; the rest is discarded
##   DEALER_BITES {}             the source of the damage the event is about deals that much to its controller
##   CARD_BITES {}               the card just exiled deals damage equal to its power to the source
##   PAY_FOR_EACH {n}               n times: sacrifice another permanent unless you discard a card
##   ENTER_ON {query}            as it enters: attached to one of those, you choose
##   IGNORES {what}              that rule doesn't stop you this turn (PlayerState.ignores)
##   SWAP_POWER {target}         ~ and that creature exchange power until end of combat
##   YARD_TOP_UP {who, filter}   the top card of that player's graveyard goes on top of their library if it's like that
##   DROP_COLORS {who}           that player reveals their hand and discards every card sharing a color with the creature sacrificed to pay
##   ADAPTS_ANYWAY {target}      the next time it adapts this turn, its +1/+1 counters don't stop it (KeywordEffects ADAPT)
##   HITTERS_BECOME {base_pt}    each creature that dealt damage to the one that died this turn has that base power and toughness
##   SHIELD_OFF, HITS_STAY       this turn ~ has no damage prevention of its own / what it damages can't be regenerated
##   WEARER_DIES                 destroys the creature the enchanted Equipment is on
##   RISE_BY_EVIDENCE {n}        you may exile ~ from the graveyard and collect evidence n: it returns tapped
##   GOAD_HELD                   ~ is goaded for as long as its new controller controls it
##   FOE_EXILED                  you may exile one of the creatures fighting the one ~ is on, with ~
##   GROUP_BACK {tapped}         the cards the event is about go from your graveyard onto the battlefield
##   MANA_HUE                    ~ becomes the color of the mana it just made, until end of turn
##   NAME_SHOWN                  as ~ enters: opponents reveal their hands, a nonland card's name of those is the chosen name
##   PICK_PAIR {pairs}           as ~ enters: one of those [color, creature type] pairs is the chosen color and type
##   CREW_FREE                   ~ is crewed without tapping anything
##   LEAVE_YARD {link}           you may exile ~ from your graveyard; `link` says whether you did
##   FIND_SOME {filter, n}       up to n cards like that from your library, revealed and kept aside for PLACE_FOUND {bf, tapped}: that many of
##                               them ("ALL") onto the battlefield, the others into your hand, then the library is shuffled
## Triggers' `only_when` {lone_at, at_poisoned, by_spell, removed_min, fought_alone, power_off_base, under_you, hunted_by, dealt_it, gone_for, once_a_hit}
## is looked at in `lets`; `enters_as` (a static) in `entered`; what a mana ability makes from what paid for it in `paid_mana`.
## No class_name: preload it (AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.DuneEffects.MireEffects.LarkEffects).
const KINDS := ["SPREAD_KIND", "COUNTER_ON_PAID", "BRING", "FOUND_HOME", "RETARGET_ANY", "BINNED_BACK", "PROTECT_KIND", "KEEP_A_COLOR",
	"DEALER_BITES", "CARD_BITES", "PAY_FOR_EACH", "ENTER_ON", "IGNORES", "SWAP_POWER", "YARD_TOP_UP", "DROP_COLORS", "ADAPTS_ANYWAY", "HITTERS_BECOME",
	"SHIELD_OFF", "HITS_STAY", "WEARER_DIES", "RISE_BY_EVIDENCE", "GOAD_HELD", "FOE_EXILED", "GROUP_BACK", "MANA_HUE", "NAME_SHOWN", "PICK_PAIR", "CREW_FREE",
	"LEAVE_YARD", "FIND_SOME", "PLACE_FOUND"]
const WrenEffects := preload("res://engine/abilities/wren_effects.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND
const CARD_TYPES := ["artifact", "battle", "creature", "enchantment", "instant", "land", "planeswalker", "sorcery"]


static func handles(kind: String) -> bool:
	return kind in KINDS or WrenEffects.handles(kind)


static func _options_of(ex: AbilityExecutor, engine: RulesEngine, list: Array) -> Array:
	return list.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id))


static func _do(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, kind: String, params: Dictionary) -> void:
	var one := AbilityEffect.new()
	one.kind = StringName(kind)
	one.params = params
	ex._apply(engine, entry, source, one)


static func _worth(o: GameObject) -> int:
	return RulesEngine.mana_value(o)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if WrenEffects.handles(str(fx.kind)):
		WrenEffects.apply(ex, engine, entry, source, fx)
		return
	var p := fx.params
	var pid := entry.controller_id
	var st := engine.state
	match str(fx.kind):
		"SPREAD_KIND":
			_spread_kind(ex, engine, entry, source, p)
		"COUNTER_ON_PAID":
			for o in entry.ctx.get("tally_cost", []):
				if o is GameObject and st.objects.get((o as GameObject).object_id) == o and (o as GameObject).zone == BF:
					engine.add_counters(o, str(p["name"]), ex._value(engine, entry, source, p.get("n", 1)), pid)
		"BRING":
			_bring(ex, engine, entry, source, p)
		"FOUND_HOME":
			var found: GameObject = st.objects.get(int((entry.ctx.get("looked", []) as Array)[0])) if not (entry.ctx.get("looked", []) as Array).is_empty() else null
			if found == null:
				return
			var where := ex._ask(engine, entry, pid, "home_%d" % entry.cursor, "Put %s into your hand or your graveyard?" % ex._name_of(engine, found.object_id),
				[{"value": "HAND", "label": "Hand"}, {"value": "GRAVEYARD", "label": "Graveyard"}])
			if where.s == "paused":
				return
			st.zones.move(found.object_id, GY if where.s == "picked" and str(where.value) == "GRAVEYARD" else HAND, found.owner_id)

		"RETARGET_ANY":
			_retarget_any(ex, engine, entry, source)
		"BINNED_BACK":
			var kept := (entry.ctx.get("binned", []) as Array).filter(func(o: Variant) -> bool:
				return o is GameObject and st.objects.get((o as GameObject).object_id) == o and (o as GameObject).zone == GY and Query._matches(o, source if source != null else o, p["filter"]))
			for o in kept:
				st.zones.move((o as GameObject).object_id, HAND, (o as GameObject).owner_id)
		"PROTECT_KIND":
			_protect_kind(ex, engine, entry, source, p)
		"KEEP_A_COLOR":
			_keep_a_color(ex, engine, entry)
		"DEALER_BITES":
			var dealer: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			if dealer == null and entry.ctx.get("was") is GameObject:
				dealer = entry.ctx["was"]
			if dealer != null:
				engine.damage_player(dealer, dealer.controller_id, int(entry.ctx.get("amount", 0)))
		"CARD_BITES":
			var card: GameObject = st.objects.get(int(entry.ctx.get("last_moved", 0)))
			if card != null and source != null:
				engine._damage_object(card, source, maxi(0, engine.power_of(card)))
				engine.sba.check(engine)
		"PAY_FOR_EACH":
			_toll_each(ex, engine, entry, source, p)
		"ENTER_ON":
			if source == null:
				return
			var hosts := ex._permanents_of(engine, pid).filter(func(o: GameObject) -> bool: return Query._matches(o, source, p["query"]) and engine.attachment_ok(source, o))
			if hosts.is_empty():
				return
			hosts.sort_custom(func(a: GameObject, b: GameObject) -> bool: return engine.power_of(a) > engine.power_of(b))
			var on := ex._ask(engine, entry, pid, "enter_on", "Enter attached to which creature?", _options_of(ex, engine, hosts), true)
			if on.s == "paused" or on.s == "declined":
				return
			source.attached_to = int(on.value) if on.s == "picked" else (hosts[0] as GameObject).object_id
			source.marks["enters_on"] = true
		"IGNORES":
			st.players[pid].turn_facts["ignores_" + str(p["what"])] = 1
		"SWAP_POWER":
			var foe := ex._object_ref(engine, entry, source, p["target"])
			if foe == null or source == null or st.objects.get(source.object_id) != source or source.zone != BF or foe.zone != BF:
				return
			var mine := engine.power_of(source)
			var theirs := engine.power_of(foe)
			_set_power(ex, engine, entry, source, source, theirs)
			_set_power(ex, engine, entry, source, foe, mine)
		"YARD_TOP_UP":
			for s in ex._players_for(engine, entry, str(p["who"])):
				var pile: Array = st.zones.get_zone(GY, int(s)).object_ids
				var top: GameObject = st.objects.get(pile[0]) if not pile.is_empty() else null
				if top != null and Query._matches(top, source if source != null else top, p["filter"]):
					var up: GameObject = st.zones.move(top.object_id, EngineEnums.ZoneId.LIBRARY, top.owner_id)
					if up != null:
						var lib: Array = st.zones.get_zone(EngineEnums.ZoneId.LIBRARY, up.owner_id).object_ids
						lib.erase(up.object_id)
						lib.push_front(up.object_id)
		"DROP_COLORS":
			var hues := {}
			for o in entry.ctx.get("tally_cost", []):
				for c in (o as GameObject).colors_now() if o is GameObject else []:
					hues[str(c)] = true
			for s in ex._players_for(engine, entry, str(p["who"])):
				_show_hand(ex, engine, int(s))
				for id in st.zones.get_zone(HAND, int(s)).object_ids.duplicate():
					var held: GameObject = st.objects.get(id)
					if held != null and Array(held.colors_now()).any(func(c: Variant) -> bool: return hues.has(str(c))):
						engine.discard_card(int(s), int(id))
		"ADAPTS_ANYWAY":
			var it := ex._object_ref(engine, entry, source, p["target"])
			if it != null:
				it.marks["adapts_anyway"] = st.turn_number
		"HITTERS_BECOME":
			var hit: Array = entry.ctx.get("damaged_by", [])
			if not hit.is_empty():
				_do(ex, engine, entry, source, "PUMP", {"each": {"type": "creature", "ids": hit.duplicate()}, "power": 0, "toughness": 0, "keywords": [], "base_pt": p["base_pt"], "duration": "PERMANENT"})
		"SHIELD_OFF", "HITS_STAY":
			if source != null:
				source.marks[str(fx.kind).to_lower()] = st.turn_number
		"WEARER_DIES":
			var gear: GameObject = st.objects.get(source.attached_to) if source != null else null
			var wearer: GameObject = st.objects.get(gear.attached_to) if gear != null else null
			if wearer != null and wearer.zone == BF:
				engine.destroy_permanent(wearer)
		"RISE_BY_EVIDENCE":
			_rise_by_evidence(ex, engine, entry, source, p)
		"GOAD_HELD":
			if source != null and source.zone == BF:
				(source.marks.get_or_add("goaded_while", []) as Array).append({"under": source.controller_id})
		"FOE_EXILED":
			_foe_exiled(ex, engine, entry, source)
		"GROUP_BACK":
			for id in entry.ctx.get("object_ids", [entry.ctx.get("object_id", 0)]):
				var card_back: GameObject = st.objects.get(int(id))
				if card_back != null and card_back.zone == GY:
					var home: GameObject = st.zones.move(card_back.object_id, BF, pid)
					if home != null and home.zone == BF and bool(p.get("tapped", false)):
						engine.land_tapped(home)
		"MANA_HUE":
			var made: Array = (entry.ctx.get("mana_made", []) as Array).filter(func(c: Variant) -> bool: return str(c) != "C")
			if source != null and not made.is_empty():
				_do(ex, engine, entry, source, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": [], "duration": "END_OF_TURN", "change": {"color_set": made.slice(0, 1)}})
		"NAME_SHOWN":
			_name_shown(ex, engine, entry, source)
		"PICK_PAIR":
			var pairs: Array = p["pairs"]
			var which := ex._ask(engine, entry, pid, "pick_pair", "Which color and creature type?", range(pairs.size()).map(func(i: int) -> Dictionary:
				return {"value": i, "label": "%s %s" % [CatalogEffects.COLOR_NAMES[str(pairs[i][0])], str(pairs[i][1])]}))
			if which.s == "paused" or source == null:
				return
			var pair: Array = pairs[int(which.value) if which.s == "picked" else 0]
			source.chosen_color = str(pair[0])
			source.chosen_type = str(pair[1])
		"LEAVE_YARD":
			var link := str(p["link"])
			if entry.choices.has(link):
				return
			var me: GameObject = st.objects.get(entry.source_id)
			if me == null or me.zone != GY:
				entry.choices[link] = false
				return
			var goes := ex._ask_yes_no(engine, entry, pid, "leave_yard", "Exile %s from your graveyard?" % ex._name_of(engine, me.object_id))
			if goes.s == "paused":
				return
			entry.choices[link] = goes.s == "auto" or bool(goes.value)
			if bool(entry.choices[link]):
				st.zones.move(me.object_id, EngineEnums.ZoneId.EXILE, me.owner_id)
		"FIND_SOME":
			_find_some(ex, engine, entry, source, p)
		"PLACE_FOUND":
			_place_found(ex, engine, entry, p)
		"CREW_FREE":
			if source != null and source.zone == BF:
				source.marks["crewed_turn"] = st.turn_number
				engine.animate_until_eot(source, ["Artifact", "Creature"])
				engine.kw._crewed(source, [], "CREWED", "CREWS")


static func _find_some(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var picks: Array = []
	if not AbilityExecutor.SearchEffects.cant(engine, pid):
		var like: Array = st.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid).object_ids.map(func(id: int) -> GameObject: return st.objects.get(id)).filter(func(c: GameObject) -> bool:
			return c != null and Query._matches(c, source if source != null else c, p["filter"]))
		like.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(a) > _worth(b))
		while picks.size() < int(p["n"]):
			var left := like.filter(func(c: GameObject) -> bool: return not picks.has(c.object_id))
			if left.is_empty():
				break
			var ans := ex._ask(engine, entry, pid, "some_%d_%d" % [entry.cursor, picks.size()], "Which card? (%d of %d)" % [picks.size() + 1, int(p["n"])], _options_of(ex, engine, left), true)
			if ans.s == "paused":
				return
			if ans.s == "declined":
				break
			picks.append(int(ans.value) if ans.s == "picked" else (left[0] as GameObject).object_id)
	entry.ctx["found_some"] = picks
	if not picks.is_empty():
		ex._note(engine, pid, "%s reveals %s." % [str(st.players[pid].name), ", ".join(PackedStringArray(picks.map(func(id: int) -> String: return ex._name_of(engine, id))))])


static func _place_found(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var ids: Array = (entry.ctx.get("found_some", []) as Array).filter(func(id: Variant) -> bool: return st.objects.has(int(id)) and (st.objects[int(id)] as GameObject).zone == EngineEnums.ZoneId.LIBRARY)
	var many := ids.size() if str(p["bf"]) == "ALL" else mini(int(p["bf"]), ids.size())
	var down: Array = []
	while down.size() < many:
		var left := ids.filter(func(id: Variant) -> bool: return not down.has(int(id)))
		var ans := {"s": "auto"} if left.size() == 1 or many == ids.size() else ex._ask(engine, entry, pid, "place_%d" % down.size(), "Which card goes onto the battlefield?",
			left.map(func(id: Variant) -> Dictionary: return ex._card_option(engine, int(id))))
		if ans.s == "paused":
			return
		down.append(int(ans.value) if ans.s == "picked" else int(left[0]))
	for id in ids:
		if not down.has(int(id)):
			st.zones.move(int(id), HAND, pid)
			continue
		var there: GameObject = st.zones.move(int(id), BF, pid)
		if there != null and there.zone == BF and bool(p.get("tapped", false)):
			engine.land_tapped(there)
	engine.shuffle_library(pid)


static func _set_power(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, o: GameObject, n: int) -> void:
	_do(ex, engine, entry, source, "PUMP", {"each": {"ids": [o.object_id]}, "power": 0, "toughness": 0, "keywords": [], "base_pt": [n, null], "duration": "END_OF_COMBAT"})


static func _show_hand(ex: AbilityExecutor, engine: RulesEngine, s: int) -> void:
	var held: Array = engine.state.zones.get_zone(HAND, s).object_ids.map(func(id: int) -> String: return ex._name_of(engine, id))
	ex._note(engine, s, "%s reveals: %s." % [str(engine.state.players[s].name), ", ".join(PackedStringArray(held)) if not held.is_empty() else "no cards"])


## "you may exile it and collect evidence 4. If you do, return ~ to the battlefield tapped." The other cards of your graveyard pay, the
## fewest that do (CR 701.59a).
static func _rise_by_evidence(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var card: GameObject = st.objects.get(int(entry.ctx.get("new_id", 0)))
	if card == null or card.zone != GY or card.owner_id != pid:
		return
	var proof: Array = engine.kw._evidence(pid, card.object_id, int(p["n"]))
	if proof.is_empty():
		return
	var names := ", ".join(PackedStringArray(proof.map(func(id: Variant) -> String: return ex._name_of(engine, int(id)))))
	var said := ex._ask_yes_no(engine, entry, pid, "rise", "Exile %s and collect evidence %d (%s) to return it to the battlefield tapped?" % [ex._name_of(engine, card.object_id), int(p["n"]), names])
	if said.s == "paused" or (said.s == "picked" and not bool(said.value)):
		return
	var out: GameObject = st.zones.move(card.object_id, EngineEnums.ZoneId.EXILE, pid)
	for id in proof:
		st.zones.move(int(id), EngineEnums.ZoneId.EXILE, pid)
	RulesEngine.Events.did(engine, pid, "evidence")
	if out == null or out.zone != EngineEnums.ZoneId.EXILE:
		return
	var back: GameObject = st.zones.move(out.object_id, BF, pid)
	if back != null and back.zone == BF:
		engine.land_tapped(back)


## Godsend: one of the creatures blocking or blocked by the equipped one, chosen as this resolves.
static func _foe_exiled(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	var st := engine.state
	var host := int(entry.ctx.get("object_id", source.attached_to if source != null else 0))
	var ids: Array = (entry.ctx.get("blocker_ids", []) as Array).duplicate()
	if entry.ctx.has("attacker_id"):
		ids.append(int(entry.ctx["attacker_id"]))
	if st.combat is CombatState:
		for aid in (st.combat as CombatState).blockers:
			if (st.combat as CombatState).blockers[aid] is Array and ((st.combat as CombatState).blockers[aid] as Array).has(host) and not ids.has(int(aid)):
				ids.append(int(aid))
	var foes := ids.map(func(id: Variant) -> GameObject: return st.objects.get(int(id))).filter(func(o: GameObject) -> bool: return o != null and o.zone == BF)
	if foes.is_empty():
		return
	foes.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(a) > _worth(b))
	var ans := ex._ask(engine, entry, entry.controller_id, "foe_exiled", "Exile which creature?", _options_of(ex, engine, foes), true)
	if ans.s == "paused" or ans.s == "declined":
		return
	var gone := int(ans.value) if ans.s == "picked" else (foes[0] as GameObject).object_id
	var there: GameObject = st.zones.move(gone, EngineEnums.ZoneId.EXILE, (st.objects[gone] as GameObject).owner_id)
	if there != null and source != null:
		there.marks["exiled_with"] = entry.source_id


## "each opponent reveals their hand. You choose the name of a nonland card revealed this way." (no such card: no name)
static func _name_shown(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	var st := engine.state
	var seen: Array = []
	for s in ex._players_for(engine, entry, "EACH_OPPONENT"):
		if not entry.ctx.has("shown_hands"):
			_show_hand(ex, engine, int(s))
		for id in st.zones.get_zone(HAND, int(s)).object_ids:
			var c: GameObject = st.objects.get(id)
			if c != null and c.definition is CardDefinition and not (c.definition as CardDefinition).is_land() and not seen.any(func(o: GameObject) -> bool: return Query.called(o) == Query.called(c)):
				seen.append(c)
	entry.ctx["shown_hands"] = true
	if seen.is_empty() or source == null:
		return
	seen.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(a) > _worth(b))
	var ans := ex._ask(engine, entry, entry.controller_id, "name_shown", "Which card can't they cast?", _options_of(ex, engine, seen))
	if ans.s == "paused":
		return
	source.chosen_name = Query.called(st.objects.get(int(ans.value)) if ans.s == "picked" else seen[0])
	ex._note(engine, entry.controller_id, "%s names %s." % [ex._name_of(engine, source.object_id), source.chosen_name])


## "Choose a kind of counter on a creature you control. Put a counter of that kind on each other creature you control."
static func _spread_kind(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var those: Array = ex._each(engine, entry, source, p["query"])
	var options: Array = []
	for o in those:
		for kind in (o as GameObject).counters:
			if int((o as GameObject).counters[kind]) > 0:
				options.append({"value": "%d|%s" % [(o as GameObject).object_id, kind], "label": "%s counter on %s" % [kind, ex._name_of(engine, (o as GameObject).object_id)]})
	if options.is_empty():
		return
	var ans := ex._ask(engine, entry, entry.controller_id, "spread_%d" % entry.cursor, "Which kind of counter?", options)
	if ans.s == "paused":
		return
	var best: String = str(options[0]["value"])
	for one in options:
		if str(one["value"]).get_slice("|", 1) == "+1/+1":
			best = str(one["value"])
	## (the bot wouldn't hand on something bad)
	if ans.s == "auto" and best.get_slice("|", 1) in ["-1/-1", "stun"]:
		return
	var said := str(ans.value) if ans.s == "picked" else best
	for o in those:
		if (o as GameObject).object_id != int(said.get_slice("|", 0)):
			engine.add_counters(o, said.get_slice("|", 1), 1, entry.controller_id)


static func _bring(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var most := ex._value(engine, entry, source, p.get("n", 1))
	var host: GameObject = st.objects.get(st.entering_host) if st.entering_host > 0 else null
	var open: Array = []
	for zone in p["zones"]:
		for id in st.zones.get_zone(HAND if str(zone) == "HAND" else GY, pid).object_ids:
			var c: GameObject = st.objects.get(id)
			if c != null and Query._matches(c, source if source != null else c, p["query"]) and (not p.has("onto") or (host != null and engine.attachment_ok(c, host))):
				open.append(c)
	open.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(a) > _worth(b))
	var picks: Array = []
	while picks.size() < most:
		var spent := 0
		for got in picks:
			spent += _worth(got)
		var left := open.filter(func(c: GameObject) -> bool: return not picks.has(c) and (not p.has("total") or spent + _worth(c) <= int(p["total"])))
		if left.is_empty():
			break
		var ans := ex._ask(engine, entry, pid, "bring_%d_%d" % [entry.cursor, picks.size()], "Which card do you put onto the battlefield?", _options_of(ex, engine, left), bool(p.get("may", false)))
		if ans.s == "paused":
			return
		if ans.s == "declined":
			break
		picks.append(st.objects.get(int(ans.value)) if ans.s == "picked" else left[0])
	entry.ctx["landed_ids"] = []
	for c in picks:
		if c == null:
			continue
		var there: GameObject = st.zones.move((c as GameObject).object_id, BF, pid)
		if there != null:
			if bool(p.get("tapped", false)):
				engine.land_tapped(there)
			entry.ctx["last_moved"] = there.object_id
			(entry.ctx["landed_ids"] as Array).append(there.object_id)


## Any number of the other spells and abilities: asked one by one, each like "you may choose new targets for that spell".
static func _retarget_any(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	if not entry.ctx.has("aim_list"):
		entry.ctx["aim_list"] = (engine.state.stack as MagicStack).entries.filter(func(e: StackEntry) -> bool:
			return e != entry and not e.targets.is_empty() and e.targets.size() == e.target_slots.size()).map(func(e: StackEntry) -> int: return e.stack_id)
		entry.ctx["aim_done"] = 0
	var list: Array = entry.ctx["aim_list"]
	while int(entry.ctx["aim_done"]) < list.size():
		var id := int(list[int(entry.ctx["aim_done"])])
		var cursor := entry.cursor
		entry.cursor = 1000 + id
		AbilityExecutor.StackEffects.retarget(ex, engine, entry, source, {"of": {"stack_id": id}})
		entry.cursor = cursor
		if engine.state.pending_decision != null:
			return
		entry.ctx["aim_done"] = int(entry.ctx["aim_done"]) + 1


static func _protect_kind(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	## (the bot: the kind the rival has most of)
	var best := "creature"
	var most := 0
	for kind in CARD_TYPES:
		var n := 0
		for o in engine.state.players.size():
			if o != entry.controller_id:
				n += ex._permanents_of(engine, o).filter(func(g: GameObject) -> bool: return kind != "land" and g.definition is CardDefinition and (g.definition as CardDefinition).type_line.to_lower().contains(kind)).size()
		if n > most:
			most = n
			best = kind
	var ans := ex._ask(engine, entry, entry.controller_id, "protect_kind", "Protection from which card type?", CARD_TYPES.map(func(k: String) -> Dictionary: return {"value": k, "label": k.capitalize()}))
	if ans.s == "paused":
		return
	var said := str(ans.value) if ans.s == "picked" else best
	var many: String = {"sorcery": "sorceries"}.get(said, said + "s")
	_do(ex, engine, entry, source, "PUMP", {"target": p["target"], "power": 0, "toughness": 0, "keywords": ["Protection from " + many], "duration": "END_OF_TURN"})


## Noxious Vapors: everyone chooses first, in turn order, then the rest is discarded.
static func _keep_a_color(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> void:
	var st := engine.state
	if not entry.ctx.has("keep_list"):
		entry.ctx["keep_list"] = {}
		for s in ex._players_for(engine, entry, "EACH_PLAYER"):
			ex._note(engine, int(s), "%s reveals: %s." % [str(st.players[int(s)].name), ", ".join(PackedStringArray(st.zones.get_zone(HAND, int(s)).object_ids.map(func(id: int) -> String: return ex._name_of(engine, id))))])
	var kept: Dictionary = entry.ctx["keep_list"]
	for s in ex._players_for(engine, entry, "EACH_PLAYER"):
		var own: Array = kept.get_or_add(int(s), [])
		for color in ["W", "U", "B", "R", "G"]:
			var done := "%d_%s" % [int(s), color]
			if entry.ctx.has("keep_" + done):
				continue
			var fits: Array = st.zones.get_zone(HAND, int(s)).object_ids.map(func(id: int) -> GameObject: return st.objects.get(id)).filter(func(c: GameObject) -> bool:
				return Array(c.colors_now()).has(color) and not (c.definition as CardDefinition).is_land())
			if fits.is_empty():
				continue
			fits.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(a) > _worth(b) if own.has(a.object_id) == own.has(b.object_id) else own.has(b.object_id))
			var ans := {"s": "auto"} if fits.size() == 1 else ex._ask(engine, entry, int(s), "keep_" + done, "Keep which %s card?" % CatalogEffects.COLOR_NAMES[color].to_lower(), _options_of(ex, engine, fits))
			if ans.s == "paused":
				return
			own.append(int(ans.value) if ans.s == "picked" else (fits[0] as GameObject).object_id)
			entry.ctx["keep_" + done] = true
	for s in ex._players_for(engine, entry, "EACH_PLAYER"):
		for id in st.zones.get_zone(HAND, int(s)).object_ids.duplicate():
			var c: GameObject = st.objects.get(id)
			if c != null and not (c.definition as CardDefinition).is_land() and not (kept.get(int(s), []) as Array).has(int(id)):
				engine.discard_card(int(s), int(id))


## Oath of Lim-Dûl: each time a card from hand or a permanent, as you like, as long as there's something to give.
static func _toll_each(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var n := int(entry.ctx.get_or_add("toll_n", ex._value(engine, entry, source, p["n"])))
	while int(entry.ctx.get("toll_i", 0)) < n:
		var i := int(entry.ctx.get("toll_i", 0))
		var hand: Array = Array(st.zones.get_zone(HAND, pid).object_ids).map(func(id: int) -> GameObject: return st.objects.get(id))
		var own := ex._permanents_of(engine, pid).filter(func(o: GameObject) -> bool: return (source == null or o != source) and engine.can_be_sacrificed(o))
		if hand.is_empty() and own.is_empty():
			return
		hand.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(a) < _worth(b))
		own.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(a) < _worth(b))
		var options := hand.map(func(o: GameObject) -> Dictionary: return {"value": o.object_id, "label": "Discard " + ex._name_of(engine, o.object_id)}) \
			+ own.map(func(o: GameObject) -> Dictionary: return {"value": o.object_id, "label": "Sacrifice " + ex._name_of(engine, o.object_id)})
		var ans := ex._ask(engine, entry, pid, "toll_%d_%d" % [entry.cursor, i], "Discard a card or sacrifice another permanent (%d of %d)." % [i + 1, n], options)
		if ans.s == "paused":
			return
		var gone: GameObject = st.objects.get(int(ans.value) if ans.s == "picked" else int(options[0]["value"]))
		entry.ctx["toll_i"] = i + 1
		if gone == null:
			continue
		if gone.zone == HAND:
			engine.discard_card(pid, gone.object_id)
		else:
			st.zones.sacrifice(gone.object_id)


# --- What rules ask -------------------------------------------------------------------------------------------------------------

## Whether a trigger's `only_when` lets it happen for this event.
static func lets(engine: RulesEngine, source: GameObject, ab: Ability, ctx: Dictionary) -> bool:
	var how: Dictionary = ab.trigger["only_when"]
	var st := engine.state
	var you := int(ab.watch.get("controller", source.controller_id))
	if not WrenEffects.lets(engine, source, how, ctx):
		return false
	## "if its power was different from its base power"
	if bool(how.get("power_off_base", false)) and (ctx.get("base_power") == null or int(ctx.get("power", 0)) == int(ctx["base_power"])):
		return false
	## "When it dies under your control this turn"
	if bool(how.get("under_you", false)) and int(ctx.get("player_id", -1)) != you:
		return false
	## "if they were attacked this turn by an Assassin you controlled" (the attackers, the ones that have died too)
	if how.has("hunted_by"):
		var prey := int(ctx.get("player_id", -1))
		if not st.objects.values().any(func(o: Variant) -> bool:
				return o is GameObject and int((o as GameObject).marks.get("attacked_seats_turn", -1)) == st.turn_number and (o as GameObject).controller_id == you \
					and ((o as GameObject).marks.get("attacked_seats", []) as Array).has(prey) and Query._matches(o, source, how["hunted_by"])):
			return false
	## "if it has dealt 10 or more damage to that player this turn"
	if how.has("dealt_it"):
		var hurt := int(ctx.get("defender", -1))
		if hurt < 0 or int(st.players[hurt].turn_facts.get("hit_by_%d" % source.object_id, 0)) < int(how["dealt_it"]):
			return false
	## "while casting a spell with emerge", "while you're activating a craft ability"
	if how.has("gone_for"):
		var left: GameObject = ctx["was"] if ctx.get("was") is GameObject else source
		if str(left.marks.get("gone_for", "")) != str(how["gone_for"]):
			return false
	## "Whenever one or more creatures ... are dealt excess noncombat damage": once for each time damage was dealt
	if bool(how.get("once_a_hit", false)):
		if int(source.marks.get("hit_seen", -1)) == st.damage_event:
			return false
		source.marks["hit_seen"] = st.damage_event
	var cs := st.combat as CombatState if st.combat is CombatState else null
	## "Whenever a creature you control attacks a player, if no other creatures are attacking that player"
	if bool(how.get("lone_at", false)):
		var one := int(ctx.get("object_id", 0))
		if cs == null or int(cs.attacked.get(one, 0)) > 0:
			return false
		var at := int(cs.defenders.get(one, -1))
		if at < 0 or cs.attacker_ids.any(func(id: Variant) -> bool: return int(id) != one and int(cs.attacked.get(int(id), 0)) <= 0 and int(cs.defenders.get(int(id), -1)) == at):
			return false
	## "if one or more players being attacked are poisoned"
	if bool(how.get("at_poisoned", false)) and (cs == null or not cs.attacker_ids.any(func(id: Variant) -> bool:
			var seat := int(cs.defenders.get(int(id), -1))
			return int(cs.attacked.get(int(id), 0)) <= 0 and seat >= 0 and st.players[seat].poison > 0)):
		return false
	## "Whenever a white instant or sorcery spell causes you to gain life"
	if how.has("by_spell"):
		if not (ctx.get("by_spell") is GameObject) or not Query._matches(ctx["by_spell"], source, how["by_spell"]):
			return false
	if how.has("removed_min") and int(ctx.get("removed", 0)) < int(how["removed_min"]):
		return false
	## "if it was attacking or blocking alone" (the creature that died, as it was: the engine's last known information)
	if bool(how.get("fought_alone", false)) and not bool(ctx.get("alone", false)):
		return false
	return true


## "As a historic permanent you control enters, it becomes a 7/7 Dinosaur creature in addition to its other types." (static enters_as)
static func entered(engine: RulesEngine, o: GameObject) -> void:
	## (settled as its spell resolved: Dracoplasm, Molten Sentry)
	if o.marks.has("shape"):
		var own := StackEntry.new()
		own.controller_id = o.controller_id
		own.source_id = o.object_id
		_do(engine.executor, engine, own, o, "PUMP", o.marks["shape"])
		o.marks.erase("shape")
	for pair in RulesEngine.RuleWords.standing(engine.state, "enters_as"):
		var src: GameObject = pair[0]
		var spec: Dictionary = pair[1]["enters_as"]
		if src == o or not Query._matches(o, src, spec["query"]):
			continue
		var entry := StackEntry.new()
		entry.controller_id = src.controller_id
		entry.source_id = src.object_id
		var becomes := {"self": true, "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT", "change": {"card_add": spec["card_add"], "creature_add": spec["creature_add"]}}
		## (Master Biomancer's Mutants keep their size)
		if spec.has("base_pt"):
			becomes["base_pt"] = spec["base_pt"]
		_do(engine.executor, engine, entry, o, "PUMP", becomes)


## Mana made from what paid for it: {PAID_PIPS} one of each colored symbol of the milled card, {PAID_LAND} a type the untapped land could produce.
static func paid_mana(engine: RulesEngine, entry: StackEntry, text: String) -> String:
	var ids: Array = (entry.ctx.get("cost", {}) as Dictionary).get("cards", []) if entry.ctx.get("cost") is Dictionary else []
	var out := ""
	for id in ids:
		var o: GameObject = engine.state.objects.get(int(id))
		if o == null or not (o.definition is CardDefinition):
			continue
		if text == "{PAID_LAND}":
			var types := engine.could_make(o)
			return "{%s}" % "|".join(PackedStringArray(types)) if not types.is_empty() else ""
		for sym in RegEx.create_from_string("\\{([^}]+)\\}").search_all((o.definition as CardDefinition).mana_cost.to_upper()):
			var hues := Array(["W", "U", "B", "R", "G"]).filter(func(c: String) -> bool: return (sym as RegExMatch).get_string(1).split("/").has(c))
			out += "{%s}" % "|".join(PackedStringArray(hues)) if not hues.is_empty() else ""
	return out


# --- Amounts ----------------------------------------------------------------------------------------------------------------------

## Amounts LarkWords writes, null for others: SWAP_LOST (life you lost as totals were exchanged), PIPS_OF {key, color} (mana symbols of that color
## in the costs of the cards an effect tallied), KEPT_ON_TOP (cards surveilling left on top), SAME_COLORS {a, b} (1 when the two targets are exactly
## the same colors), TYPE_WORDS {target} (its supertypes, card types and subtypes), RAD_ALL (rad counters of all players), SEATS_SHORT {max}
## (opponents with at most that many cards in hand), LIFE_AT_TURN_START (the event's player's life as the turn began), UPKEEP_SPENT {colors} (mana
## of those colors spent on ~'s cumulative upkeep), COST_DISCARD_MV (mana value of the card discarded to cast ~), CHOSEN_CAST (spells with the
## chosen name you've cast this turn).
static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, _source: GameObject, d: Dictionary) -> Variant:
	var st := engine.state
	match str(d.get("expr", "")):
		"SWAP_LOST":
			return int(entry.ctx.get("swap_lost", 0))
		"UPKEEP_SPENT":
			var paid: Dictionary = _source.marks.get("upkeep_spent", {}) if _source != null else {}
			return (d["colors"] as Array).reduce(func(sum: int, c: Variant) -> int: return sum + int(paid.get(str(c), 0)), 0)
		"COST_DISCARD_MV":
			return int(_source.marks.get("discarded_mv", 0)) if _source != null else 0
		"CHOSEN_CAST":
			return (st.players[entry.controller_id] as PlayerState).spells_cast.filter(func(o: GameObject) -> bool: return _source != null and Query.called(o) == _source.chosen_name).size()
		"KEPT_ON_TOP":
			return int(entry.ctx.get("kept_on_top", 0))
		"PIPS_OF":
			var n := 0
			for o in entry.ctx.get("tally_" + str(d["key"]), []):
				if o is GameObject and (o as GameObject).definition is CardDefinition:
					for sym in RegEx.create_from_string("\\{([^}]+)\\}").search_all(((o as GameObject).definition as CardDefinition).mana_cost):
						n += 1 if (sym as RegExMatch).get_string(1).contains(str(d["color"])) else 0
			return n
		"SAME_COLORS":
			var two: Array = [d["a"], d["b"]].map(func(i: Variant) -> GameObject: return st.objects.get(int(entry.targets[int(i)])) if int(i) < entry.targets.size() else null)
			## (one that's gone or no longer a legal target: what it was can't be told apart from a match any more)
			if two[0] == null or two[1] == null:
				return 0
			var a := Array((two[0] as GameObject).colors_now())
			var b := Array((two[1] as GameObject).colors_now())
			a.sort()
			b.sort()
			return 1 if a == b else 0
		"TYPE_WORDS":
			var it := ex._object_ref(engine, entry, _source, d["target"])
			if it == null:
				return 0
			var words := {}
			for w in st.layers.line_now(st, it).replace("—", " ").replace("-", " ").split(" ", false):
				words[w] = true
			return words.size()
		"RAD_ALL":
			var all := 0
			for pl in st.players:
				all += int(ex._value(engine, entry, _source, {"expr": "RAD", "who": "PID_%d" % pl.player_id}))
			return all
		"SEATS_SHORT":
			return ex._players_for(engine, entry, "EACH_OPPONENT").filter(func(s: Variant) -> bool: return st.zones.get_zone(HAND, int(s)).object_ids.size() <= int(d["max"])).size()
		"LIFE_AT_TURN_START":
			var seat := int(entry.ctx.get("player_id", -1))
			return st.players[seat].life_as_turn_began if seat >= 0 and seat < st.players.size() else 0
	return WrenEffects.value(ex, engine, entry, _source, d)
