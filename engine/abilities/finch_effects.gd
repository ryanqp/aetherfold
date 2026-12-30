extends RefCounted
## The effects FinchWords writes, asked by WrenEffects after its own:
##   NOTE_AMOUNT {key, n}           a number worked out now, for later ({"expr": "NOTED", "key"})
##   SIDE_UP {link}                 heads or tails: nobody wins or loses such a flip (CR 705.2); `link` is true for heads
##   ALL_FALLEN {key, query, yours} every card of the tally that's in a graveyard now goes onto the battlefield under your control
##   DOOM_PILE {n}                  n cards of your library and graveyard become your library in the order you say, the rest is exiled
##   TWIST {target}                 you and that player gain control of each other's creatures this turn, untapped and with haste
##   HIT_BACK                       each creature DAMAGE_DIVIDED just hit deals damage equal to its power to ~
##   YARD_LOTTERY                   your graveyard in a random order, and one random card of it onto the battlefield (a creature) or into exile
##   ONE_OF_EACH_FOE {query}        one such permanent of each opponent, you choose, is destroyed
##   RANDOM_SACS {target}           that player sacrifices permanents at random until a land goes
##   EITHER_TOLL                    any player may sacrifice two lands or be dealt 5 damage: then ~ is destroyed
##   EUREKA                         players in turn put permanent cards from their hands onto the battlefield until nobody does
##   PHASE_KIND {who}               that player picks a kind of permanent: all nontoken ones phase out
##   DOOM_TWO                       each player picks a creature of their own and one they don't control; then all of those are destroyed
##   LET_DRAW {target, link}        its controller may have you draw a card (`link`: they did)
##   DAMNATION {target}             that player names a number: they lose that much life, or keep only that many permanents, you choose
##   CHOOSE_YARD {slot, query}      you choose such a card in your graveyard; it goes into the target slot
##   HAND_AWAY {target} / HAND_HOME that player's hand goes into exile face down / and back
##   SUMMONS {query, spec}          each player may show such cards from their hand and gets that token for each
##   SKIM {name, query, key}        a counter of that kind off any number of those permanents (NOTED key: how many)
##   GOAD_THOSE                     what got the counters just now is goaded
##   COPY_AIMED {query}             a token that's a copy of one such permanent the event's spell targets
##   FLIP_ANY {query}               you may transform any number of those
##   LAND_GAP {key}                 each opponent with more lands than you is dealt the difference (NOTED key: the damage dealt)
##   CHOOSE_LAND_KIND               a nonbasic land type; your lands of that type are what `picked` finds
##   HAND_OVER {obj, target, unless}  the controller of that creature gains control of the object, unless ~ is like that
##   SPELLS_WITHER                  the spell the event is about and its copies have wither
##   SHELVE_SPELL {n}               the spell the event is about goes into exile with n time counters and suspend
##   CARD_UP                        the card the event is about goes from its graveyard onto the battlefield under your control
##   GROUP_OVER {name}              ~ and all creatures with that name are tapped, then an opponent gains control of them
##   DRAW_TOXIC                     you choose a creature you control and draw as many cards as its toxic adds up to
##   EVIDENCE_X {link}              you may exile any number of cards from your graveyard (NOTED evidence: their mana values together)
##   PILE_CLOAK {target, n}         that creature and your top n cards in a face-down pile, shuffled and cloaked, tapped
##   TAP_FOES {target}              the creatures blocking that attacker are tapped
##   QUIET {target}                 no combat damage this turn from that creature and those blocking it
##   FACE_BACK                      the card of the face-down creature that died comes back face down if it's a permanent card, then turns up
##   BLOCKS_IN {}                   the creature just put onto the battlefield blocks what the event's creature blocked
##   MATE_SHAPE {pt}                the other attacking creature may have that base power and toughness this turn
##   LEND_THOSE {texts}             the cards just exiled have those keywords this turn
##   OFFER_IT {target}              another player of your choice may gain control of that permanent
##   FLOCKS {token}                 for each opponent, those tokens, which attack that opponent this turn if able
##   WHILE_HERE {texts}             ~ has those abilities for as long as it's on the battlefield
## No class_name: preload it (WrenEffects.FinchEffects).

const RobinEffects := preload("res://engine/abilities/robin_effects.gd")
const KINDS := ["NOTE_AMOUNT", "SIDE_UP", "ALL_FALLEN", "DOOM_PILE", "TWIST", "HIT_BACK", "YARD_LOTTERY", "ONE_OF_EACH_FOE", "RANDOM_SACS", "EITHER_TOLL",
	"EUREKA", "PHASE_KIND", "DOOM_TWO", "LET_DRAW", "DAMNATION", "CHOOSE_YARD", "HAND_AWAY", "HAND_HOME", "SUMMONS", "SKIM", "GOAD_THOSE", "COPY_AIMED",
	"FLIP_ANY", "LAND_GAP", "CHOOSE_LAND_KIND", "HAND_OVER", "SPELLS_WITHER", "SHELVE_SPELL", "CARD_UP", "GROUP_OVER", "DRAW_TOXIC", "EVIDENCE_X",
	"PILE_CLOAK", "TAP_FOES", "QUIET", "FACE_BACK", "BLOCKS_IN", "MATE_SHAPE", "LEND_THOSE", "OFFER_IT", "FLOCKS", "WHILE_HERE"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND
const EX := EngineEnums.ZoneId.EXILE
const LIB := EngineEnums.ZoneId.LIBRARY


static func handles(kind: String) -> bool:
	return kind in KINDS or RobinEffects.handles(kind)


static func _do(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, kind: String, params: Dictionary) -> void:
	var one := AbilityEffect.new()
	one.kind = StringName(kind)
	one.params = params
	ex._apply(engine, entry, source, one)


static func _options_of(ex: AbilityExecutor, engine: RulesEngine, list: Array) -> Array:
	return list.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id))


static func _target(engine: RulesEngine, entry: StackEntry, p: Dictionary, key: String = "target") -> GameObject:
	var i := int(p[key])
	return engine.state.objects.get(int(entry.targets[i])) if i >= 0 and i < entry.targets.size() else null


## The player in that target slot, -1 when there is none.
static func _seat(entry: StackEntry, p: Dictionary) -> int:
	var i := int(p["target"])
	return TargetingManager.decode_player(int(entry.targets[i])) if i >= 0 and i < entry.targets.size() else -1


static func _bf(engine: RulesEngine) -> Array:
	return _in(engine, BF, 0).filter(func(o: GameObject) -> bool: return not o.phased_out)


static func _in(engine: RulesEngine, zone: int, pid: int) -> Array:
	return Array(engine.state.zones.get_zone(zone, pid).object_ids).map(func(id: int) -> GameObject: return engine.state.objects.get(id)).filter(func(o: Variant) -> bool: return o != null)


static func _of(engine: RulesEngine, pid: int) -> Array:
	return _bf(engine).filter(func(o: GameObject) -> bool: return o.controller_id == pid)


static func _worth(engine: RulesEngine, o: GameObject) -> int:
	return int(engine.kw._value_of(o.object_id))


static func _like(o: GameObject, me: GameObject, q: Dictionary) -> bool:
	return Query._matches(o, me if me != null else o, q)


## Players in turn order from that one on.
static func _seats(engine: RulesEngine, from: int) -> Array:
	var n := engine.state.players.size()
	return range(n).map(func(i: int) -> int: return (from + i) % n).filter(func(i: int) -> bool: return not engine.state.players[i].lost)


## One of them, or null; `auto`: what a bot takes (null: the first). "paused" when the question is open.
static func _pick(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, link: String, prompt: String, list: Array, optional: bool, auto: GameObject = null) -> Variant:
	if list.is_empty():
		return null
	var ans := ex._ask(engine, entry, pid, link, prompt, _options_of(ex, engine, list), optional)
	if ans.s == "paused":
		return "paused"
	if ans.s == "picked":
		return engine.state.objects.get(int(ans.value))
	return (auto if auto != null else list[0]) if ans.s == "auto" else null


## Any number of them up to `most`, null when a question is open.
static func _pick_many(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, link: String, prompt: String, list: Array, most: int, must: bool = false) -> Variant:
	var got: Array = []
	while got.size() < most:
		var open := list.filter(func(o: GameObject) -> bool: return not got.has(o))
		if open.is_empty():
			break
		var one: Variant = _pick(ex, engine, entry, pid, "%s_%d" % [link, got.size()], "%s (%d chosen)" % [prompt, got.size()], open, not must)
		if one is String:
			return null
		if one == null:
			break
		got.append(one)
	return got


static func _best(engine: RulesEngine, list: Array, most: bool = true) -> GameObject:
	var out: GameObject = null
	for o in list:
		if out == null or (_worth(engine, o) > _worth(engine, out)) == most and _worth(engine, o) != _worth(engine, out):
			out = o
	return out


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if RobinEffects.handles(str(fx.kind)):
		RobinEffects.apply(ex, engine, entry, source, fx)
		return
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	match str(fx.kind):
		"NOTE_AMOUNT":
			entry.ctx["noted_" + str(p["key"])] = ex._value(engine, entry, source, p["n"])
		"SIDE_UP":
			var up := st.rng.randi_range(0, 1) == 0
			entry.choices[str(p["link"])] = up
			ex._note(engine, pid, "%s: %s." % [ex._name_of(engine, entry.source_id), "heads" if up else "tails"])
		"ALL_FALLEN":
			var were: Array = (entry.ctx.get("tally_" + str(p["key"]), []) as Array).filter(func(o: Variant) -> bool: return o is GameObject).map(func(o: GameObject) -> int: return o.object_id)
			var q := AbilityExecutor.PlayEffects._settled(ex, engine, entry, source, p.get("query", {}))
			var fallen: Array = []
			for seat in st.players:
				if not bool(p.get("yours", false)) or seat.player_id == pid:
					fallen.append_array(_in(engine, GY, seat.player_id).filter(func(o: GameObject) -> bool: return (were.has(o.linked_from) or were.has(o.object_id)) and _like(o, source, q)))
			for o in fallen:
				st.zones.move((o as GameObject).object_id, BF, pid)
		"DOOM_PILE":
			_doom_pile(ex, engine, entry, int(p["n"]))
		"TWIST":
			var foe := _seat(entry, p)
			if foe < 0:
				return
			var both := _bf(engine).filter(func(o: GameObject) -> bool: return o.controller_id in [pid, foe] and engine.is_creature_now(o))
			var ids: Array = both.map(func(o: GameObject) -> int: return o.object_id)
			for o in both:
				AbilityExecutor.Holding.give(engine, entry, o, foe if (o as GameObject).controller_id == pid else pid, "END_OF_TURN")
			if not ids.is_empty():
				_do(ex, engine, entry, source, "UNTAP_EACH", {"query": {"ids": ids}})
				_do(ex, engine, entry, source, "PUMP", {"each": {"ids": ids}, "power": 0, "toughness": 0, "keywords": ["Haste"], "duration": "END_OF_TURN"})
		"HIT_BACK":
			for id in entry.ctx.get("divided_on", []):
				var hitter: GameObject = st.objects.get(int(id))
				if hitter != null and hitter.zone == BF and source != null and source.zone == BF and engine.power_of(hitter) > 0:
					engine.damage_object(hitter, source, engine.power_of(hitter))
		"YARD_LOTTERY":
			var yard: Zone = st.zones.get_zone(GY, pid)
			if yard.object_ids.is_empty():
				return
			var order: Array = Array(yard.object_ids).duplicate()
			st.rng.shuffle(order)
			for i in order.size():
				yard.object_ids[i] = int(order[i])
			var drawn: GameObject = st.objects[int(order[st.rng.randi_range(0, order.size() - 1)])]
			st.zones.move(drawn.object_id, BF if _like(drawn, drawn, {"type": "creature"}) else EX, pid if _like(drawn, drawn, {"type": "creature"}) else drawn.owner_id)
		"ONE_OF_EACH_FOE":
			var doomed: Array = []
			for seat in _seats(engine, pid).filter(func(i: int) -> bool: return i != pid):
				var theirs := _of(engine, int(seat)).filter(func(o: GameObject) -> bool: return _like(o, source, p["query"]))
				var one: Variant = _pick(ex, engine, entry, pid, "each_foe_%d" % int(seat), "Destroy which one of %s's?" % st.players[int(seat)].name, theirs, false, _best(engine, theirs))
				if one is String:
					return
				if one != null:
					doomed.append(one)
			for o in doomed:
				engine.destroy_permanent(o)
		"RANDOM_SACS":
			var loser := _seat(entry, p)
			for _i in 500:
				var rest := _of(engine, loser).filter(func(o: GameObject) -> bool: return o.zone == BF) if loser >= 0 else []
				if rest.is_empty():
					return
				var lot: GameObject = rest[st.rng.randi_range(0, rest.size() - 1)]
				var land := _like(lot, lot, {"type": "land"})
				if not engine.can_be_sacrificed(lot) or not st.zones.gave_up(lot.object_id) or land:
					return
		"EITHER_TOLL":
			_either_toll(ex, engine, entry, source)
		"EUREKA":
			_eureka(ex, engine, entry, p.get("filter", {"permanent": true}))
		"PHASE_KIND":
			for raw in ex._players_for(engine, entry, str(p["who"])):
				var kinds := {"artifact": {"type": "artifact"}, "creature": {"type": "creature"}, "land": {"type": "land"}, "non-Aura enchantment": {"type": "enchantment", "not_subtype": "Aura"}}
				var ans := ex._ask(engine, entry, int(raw), "phase_kind", "All nontoken permanents of which kind phase out?", kinds.keys().map(func(k: String) -> Dictionary: return {"value": k, "label": k.capitalize() if k != "non-Aura enchantment" else k}))
				if ans.s == "paused":
					return
				var kind := str(ans.value) if ans.s == "picked" else ""
				if kind == "":
					## (a bot: what the others have most of, compared to itself)
					var most := -1000
					for k in kinds:
						var gain := _bf(engine).reduce(func(sum: int, o: GameObject) -> int: return sum + ((1 if o.controller_id != int(raw) else -1) if not o.is_token and _like(o, o, kinds[k]) else 0), 0) as int
						if gain > most:
							most = gain
							kind = str(k)
				_do(ex, engine, entry, source, "PHASE_OUT", {"each": (kinds[kind] as Dictionary).merged({"nontoken": true, "controller": "ANY"})})
		"DOOM_TWO":
			var marked: Array = []
			for seat in _seats(engine, pid):
				for mine in [true, false]:
					var there := _bf(engine).filter(func(o: GameObject) -> bool: return engine.is_creature_now(o) and (o.controller_id == int(seat)) == mine)
					var one: Variant = _pick(ex, engine, entry, int(seat), "doom_%d_%s" % [int(seat), mine], "Choose a creature you %s. The chosen creatures are destroyed." % ("control" if mine else "don't control"),
						there, false, _best(engine, there, not mine))
					if one is String:
						return
					if one != null and not marked.has(one):
						marked.append(one)
			for o in marked:
				engine.destroy_permanent(o)
		"LET_DRAW":
			var hit := _target(engine, entry, p)
			entry.choices[str(p["link"])] = false
			if hit == null or hit.zone != BF:
				return
			var let := ex._ask_yes_no(engine, entry, hit.controller_id, "let_draw", "Have %s draw a card? If you don't, %s goes back to its owner's hand." % [st.players[pid].name, ex._name_of(engine, hit.object_id)], [hit.object_id])
			if let.s == "paused":
				entry.choices.erase(str(p["link"]))
				return
			entry.choices[str(p["link"])] = bool(let.value) if let.s == "picked" else RulesEngine.mana_value(hit) >= 3
			if entry.choices[str(p["link"])]:
				engine.draw_card(pid)
		"DAMNATION":
			_damnation(ex, engine, entry, source, p)
		"CHOOSE_YARD":
			var fits := _in(engine, GY, pid).filter(func(o: GameObject) -> bool: return _like(o, source, p["query"]))
			var card: Variant = _pick(ex, engine, entry, pid, "yard_%d" % entry.cursor, "Choose a card in your graveyard.", fits, false, _best(engine, fits))
			if card is String:
				return
			while entry.targets.size() <= int(p["slot"]):
				entry.targets.append(TargetingManager.NO_TARGET)
			entry.targets[int(p["slot"])] = (card as GameObject).object_id if card != null else TargetingManager.NO_TARGET
		"HAND_AWAY":
			var whose := _seat(entry, p)
			var away: Array = []
			for o in _in(engine, HAND, whose) if whose >= 0 else []:
				var out: GameObject = st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
				if out != null and out.zone == EX:
					out.face_down = true
					away.append(out.object_id)
			entry.ctx["hand_away"] = away
		"HAND_HOME":
			for id in entry.ctx.get("hand_away", []):
				var back: GameObject = st.objects.get(int(id))
				if back != null and back.zone == EX:
					st.zones.move(back.object_id, HAND, back.owner_id)
		"SUMMONS":
			var shows := {}
			for seat in _seats(engine, pid):
				var some: Variant = _pick_many(ex, engine, entry, int(seat), "summons_%d" % int(seat), "Reveal a creature card from your hand? Each gets you a token",
					_in(engine, HAND, int(seat)).filter(func(o: GameObject) -> bool: return _like(o, o, p["query"])), 99)
				if some == null:
					return
				shows[seat] = some
			for seat in shows:
				if not (shows[seat] as Array).is_empty():
					st.log.append(EngineEnums.EventType.NOTE, int(seat), {"text": "%s reveals %s." % [st.players[int(seat)].name, ", ".join(PackedStringArray((shows[seat] as Array).map(func(o: GameObject) -> String: return ex._name_of(engine, o.object_id))))]})
					_do(ex, engine, entry, source, "AS_PLAYERS", {"who": "PID_%d" % int(seat), "link": "summoner_%d" % int(seat), "do": [{"kind": "CREATE_TOKEN", "params": {"spec": p["spec"], "count": (shows[seat] as Array).size(), "as_seat": true}}]})
		"SKIM":
			var with := _of(engine, pid).filter(func(o: GameObject) -> bool: return int(o.counters.get(str(p["name"]), 0)) > (0 if engine.interactive_seats.has(pid) or str(p["name"]) != "loyalty" else 1) and _like(o, source, p["query"]))
			var some: Variant = _pick_many(ex, engine, entry, pid, "skim", "Take a %s counter off which permanent?" % str(p["name"]), with, 99)
			if some == null:
				return
			entry.ctx["noted_" + str(p["key"])] = (some as Array).size()
			if not (some as Array).is_empty():
				_do(ex, engine, entry, source, "REMOVE_COUNTERS", {"name": p["name"], "n": 1, "each": {"ids": (some as Array).map(func(o: GameObject) -> int: return o.object_id)}})
		"GOAD_THOSE":
			var got: Array = entry.ctx.get("put_on", [])
			if not got.is_empty():
				_do(ex, engine, entry, source, "GOAD", {"each": {"ids": got.duplicate()}})
		"COPY_AIMED":
			var spell := AbilityExecutor.StackEffects.on_stack(engine, int(entry.ctx.get("spell_stack_id", 0)))
			if spell == null:
				spell = st.cast_entries.get(int(entry.ctx.get("spell_stack_id", 0)))
			var aimed: Array = (spell.targets if spell != null else []).map(func(i: Variant) -> Variant: return st.objects.get(int(i))).filter(func(o: Variant) -> bool:
				return o != null and (o as GameObject).zone == BF and _like(o, source, p["query"]))
			var one: Variant = _pick(ex, engine, entry, pid, "copy_aimed", "Create a token that's a copy of which one?", aimed, false, _best(engine, aimed))
			if one is GameObject:
				_do(ex, engine, entry, source, "CREATE_TOKEN", {"copy_of": "ID_%d" % (one as GameObject).object_id, "count": 1}.merged({"except": p["except"]} if p.has("except") else {}))
		"FLIP_ANY":
			var flips: Variant = _pick_many(ex, engine, entry, pid, "flip_any", "Transform which one?", _bf(engine).filter(func(o: GameObject) -> bool: return _like(o, source, p["query"])), 99)
			if flips != null and not (flips as Array).is_empty():
				_do(ex, engine, entry, source, "TRANSFORM", {"each": {"ids": (flips as Array).map(func(o: GameObject) -> int: return o.object_id)}})
		"LAND_GAP":
			var dealt := 0
			var lands := func(who: int) -> int: return _of(engine, who).filter(func(o: GameObject) -> bool: return _like(o, o, {"type": "land"})).size()
			var own: int = lands.call(pid)
			for seat in _seats(engine, pid):
				if int(seat) != pid and int(lands.call(int(seat))) > own:
					var before: int = st.players[int(seat)].damage_this_turn
					ex._damage_player(engine, entry, int(seat), int(lands.call(int(seat))) - own)
					dealt += st.players[int(seat)].damage_this_turn - before
			entry.ctx["noted_" + str(p["key"])] = dealt
		_:
			_more(ex, engine, entry, source, fx)


static func _more(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	match str(fx.kind):
		"LEND_THOSE":
			for id in entry.ctx.get("just_exiled", []):
				var card: GameObject = st.objects.get(int(id))
				if card != null:
					for t in p["texts"]:
						(card.marks.get_or_add("lent_turn", []) as Array).append({"turn": st.turn_number, "text": str(t)})
		"OFFER_IT":
			var gift := _target(engine, entry, p)
			var others := _seats(engine, pid).filter(func(i: int) -> bool: return i != pid)
			if gift == null or gift.zone != BF or others.is_empty():
				return
			var who := ex._ask(engine, entry, pid, "offer_to", "Which player may gain control of %s?" % ex._name_of(engine, gift.object_id), others.map(func(i: int) -> Dictionary: return {"value": i, "label": st.players[i].name})) \
				if others.size() > 1 else {"s": "auto"}
			if who.s == "paused":
				return
			var to := int(who.value) if who.s == "picked" else int(others[0])
			var takes := ex._ask_yes_no(engine, entry, to, "offer_taken", "Gain control of %s?" % ex._name_of(engine, gift.object_id), [gift.object_id])
			if takes.s != "paused" and (bool(takes.value) if takes.s == "picked" else _worth(engine, gift) > 0):
				AbilityExecutor.Holding.give(engine, entry, gift, to, "")
		"FLOCKS":
			var all: Array = []
			for seat in _seats(engine, pid).filter(func(i: int) -> bool: return i != pid):
				entry.ctx["created_ids"] = []
				_do(ex, engine, entry, source, "CREATE_TOKEN", (p["token"] as Dictionary).duplicate(true))
				var new: Array = (entry.ctx.get("created_ids", []) as Array).duplicate()
				all.append_array(new)
				if not new.is_empty():
					_do(ex, engine, entry, source, "PUMP", {"each": {"ids": new}, "power": 0, "toughness": 0, "keywords": ["Must attack that player"], "seat_of": "PID_%d" % int(seat), "duration": "END_OF_TURN"})
			entry.ctx["created_ids"] = all
		"WHILE_HERE":
			if source != null and source.zone == BF:
				for t in p["texts"]:
					PreconEffects.watch_while(engine, entry, source, str(t))
		"CHOOSE_LAND_KIND":
			var kinds: Array = []
			var mine := _of(engine, pid).filter(func(o: GameObject) -> bool: return _like(o, o, {"type": "land"}))
			for o in mine:
				for w in str(engine.layers.snapshot(st, o).get("type_line", ((o as GameObject).definition as CardDefinition).type_line)).get_slice("—", 1).split(" ", false):
					if not str(w) in ["Plains", "Island", "Swamp", "Mountain", "Forest"] and not kinds.has(str(w)) and not SubtypeDb.is_creature_type(str(w)):
						kinds.append(str(w))
			entry.ctx["picked_ids"] = []
			if kinds.is_empty():
				return
			var with := func(k: String) -> Array: return mine.filter(func(o: GameObject) -> bool: return _like(o, o, {"subtype": k}))
			var ans := ex._ask(engine, entry, pid, "land_kind", "Choose a nonbasic land type.", kinds.map(func(k: String) -> Dictionary: return {"value": k, "label": "%s (%d)" % [k, (with.call(k) as Array).size()]}))
			if ans.s == "paused":
				return
			kinds.sort_custom(func(a: String, b: String) -> bool: return (with.call(a) as Array).size() > (with.call(b) as Array).size())
			entry.ctx["picked_ids"] = (with.call(str(ans.value) if ans.s == "picked" else str(kinds[0])) as Array).map(func(o: GameObject) -> int: return o.object_id)
		"HAND_OVER":
			var thing: GameObject = st.objects.get(int(p["obj"]))
			var hit := _target(engine, entry, p)
			if hit == null and int(p["target"]) < entry.targets.size():
				hit = engine.as_it_left(int(entry.targets[int(p["target"])])).get("old")
			if thing != null and thing.zone == BF and hit != null and not (source != null and _like(source, source, p["unless"])):
				AbilityExecutor.Holding.give(engine, entry, thing, hit.controller_id, "")
		"SPELLS_WITHER":
			var cast: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			for e in (st.stack as MagicStack).entries:
				var o: GameObject = st.objects.get((e as StackEntry).object_id)
				if o != null and o.zone == EngineEnums.ZoneId.STACK and (o == cast or (o.spell_copy and (e as StackEntry).stack_id > entry.stack_id and cast != null and Query.called(o) == Query.called(cast))):
					o.marks["stack_kw"] = (o.marks.get("stack_kw", []) as Array) + ["wither"]
		"SHELVE_SPELL":
			var spell: StackEntry = AbilityExecutor.StackEffects.on_stack(engine, int(entry.ctx.get("spell_stack_id", 0)))
			var on: GameObject = st.objects.get(spell.object_id) if spell != null else null
			if on == null or on.zone != EngineEnums.ZoneId.STACK:
				return
			(st.stack as MagicStack).remove_by_stack_id(spell.stack_id)
			var gone: GameObject = st.zones.move(on.object_id, EX, on.owner_id)
			if gone != null and gone.zone == EX and not gone.spell_copy:
				gone.counters["time"] = int(gone.counters.get("time", 0)) + int(p["n"])
				gone.cast_mode = "suspend"
		"CARD_UP":
			var was := int(entry.ctx.get("object_id", 0))
			for seat in st.players:
				for o in _in(engine, GY, seat.player_id):
					var card := o as GameObject
					if card.object_id in [was, int(entry.ctx.get("new_id", 0))] or (was != 0 and card.linked_from == was):
						st.zones.move(card.object_id, BF, pid)
						return
		"GROUP_OVER":
			var foe := engine.next_opponent(pid)
			for o in _bf(engine).filter(func(o: GameObject) -> bool: return o == source or (engine.is_creature_now(o) and Query.called(o).to_lower() == str(p["name"]).to_lower())):
				(o as GameObject).tapped = true
				if foe >= 0:
					AbilityExecutor.Holding.give(engine, entry, o, foe, "")
		"DRAW_TOXIC":
			var beasts := _of(engine, pid).filter(func(o: GameObject) -> bool: return engine.is_creature_now(o))
			beasts.sort_custom(func(a: GameObject, b: GameObject) -> bool: return engine.keyword_n(a, "toxic") > engine.keyword_n(b, "toxic"))
			var one: Variant = _pick(ex, engine, entry, pid, "toxic", "Draw cards equal to the toxic of which creature?", beasts, false)
			if one is GameObject:
				for _i in engine.keyword_n(one, "toxic"):
					engine.draw_card(pid)
		"EVIDENCE_X":
			entry.choices[str(p["link"])] = false
			var some: Variant = _pick_many(ex, engine, entry, pid, "evidence", "Collect evidence: exile which card from your graveyard?", _in(engine, GY, pid), 99)
			if some == null:
				entry.choices.erase(str(p["link"]))
				return
			if (some as Array).is_empty():
				return
			var worth := 0
			for o in some:
				worth += RulesEngine.mana_value(o)
			for o in some:
				var out: GameObject = st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
				if out != null and source != null:
					out.marks["exiled_with"] = source.object_id
			entry.ctx["noted_evidence"] = worth
			entry.choices[str(p["link"])] = true
			RulesEngine.Events.did(engine, pid, "evidence")
		"PILE_CLOAK":
			var first := _target(engine, entry, p)
			if first == null or first.zone != BF:
				return
			var pile: Array = []
			var out: GameObject = st.zones.move(first.object_id, EX, first.owner_id)
			if out != null and out.zone == EX and not out.is_token:
				pile.append(out.object_id)
			for id in Array(st.zones.get_zone(LIB, pid).object_ids).slice(0, int(p["n"])):
				var c: GameObject = st.zones.move(int(id), EX, pid)
				if c != null and c.zone == EX:
					pile.append(c.object_id)
			st.rng.shuffle(pile)
			for id in pile:
				st.entering_face_down = true
				var m: GameObject = st.zones.move(int(id), BF, pid)
				st.entering_face_down = false
				if m != null and m.zone == BF:
					m.face_down = true
					m.cast_mode = "cloak"
					m.tapped = true
		"TAP_FOES", "QUIET":
			var fighter := _target(engine, entry, p)
			var cs := st.combat as CombatState
			if fighter == null or cs == null:
				return
			var against: Array = (cs.blockers.get(fighter.object_id, []) as Array).filter(func(i: Variant) -> bool: return int(i) != 0 and st.objects.has(int(i)) and (st.objects[int(i)] as GameObject).zone == BF)
			if str(fx.kind) == "TAP_FOES":
				if not against.is_empty():
					_do(ex, engine, entry, source, "TAP_EACH", {"query": {"ids": against}})
				return
			for id in [fighter.object_id] + against:
				_do(ex, engine, entry, source, "SHIELD", {"combat": true, "from": {"oid": int(id)}, "to": {"object": {}, "player": "ANY"}})
		"FACE_BACK":
			var was := int(entry.ctx.get("object_id", 0))
			for seat in st.players:
				for o in _in(engine, GY, seat.player_id):
					var card := o as GameObject
					if (card.object_id != int(entry.ctx.get("new_id", 0)) and card.linked_from != was) or not _like(card, card, {"permanent": true}):
						continue
					st.entering_face_down = true
					var m: GameObject = st.zones.move(card.object_id, BF, card.owner_id)
					st.entering_face_down = false
					if m != null and m.zone == BF:
						m.face_down = true
						m.cast_mode = "manifest"
						entry.ctx["last_moved"] = m.object_id
						entry.ctx["moved_ids"] = [m.object_id]
						engine.kw.turn_up_now(m)
					return
		"BLOCKS_IN":
			var cs := st.combat as CombatState
			var foe := int(entry.ctx.get("attacker_id", entry.ctx.get("vs", 0)))
			var joins: GameObject = st.objects.get(int(entry.ctx.get("last_moved", 0)))
			## ("Create a token that's blocking target creature attacking you.")
			if p.has("target"):
				foe = int(entry.targets[int(p["target"])])
				joins = st.objects.get(int(entry.ctx.get("last_created", 0)))
			if cs == null or not cs.attacker_ids.has(foe) or joins == null or joins.zone != BF or not engine.is_creature_now(joins):
				return
			var by: Array = cs.blockers.get_or_add(foe, [])
			by.erase(0)
			by.append(joins.object_id)
			st.blocks_this_turn.append({"attacker": st.objects[foe], "blocker": joins, "combat": cs.get_instance_id()})
			(st.objects[foe] as GameObject).marks["met_block"] = st.turn_number
			joins.marks["met_block"] = st.turn_number
		"MATE_SHAPE":
			var cs := st.combat as CombatState
			var mates: Array = cs.attacker_ids.filter(func(i: int) -> bool: return i != entry.source_id and st.objects.has(i) and (st.objects[i] as GameObject).zone == BF) if cs != null else []
			if mates.size() != 1:
				return
			var mate: GameObject = st.objects[int(mates[0])]
			var ans := ex._ask_yes_no(engine, entry, pid, "mate_shape", "Have %s become %d/%d until end of turn?" % [ex._name_of(engine, mate.object_id), int(p["pt"][0]), int(p["pt"][1])], [mate.object_id])
			if ans.s == "paused":
				return
			if bool(ans.value) if ans.s == "picked" else engine.power_of(mate) + engine.toughness_of(mate) < int(p["pt"][0]) + int(p["pt"][1]):
				_do(ex, engine, entry, source, "PUMP", {"each": {"ids": [mate.object_id]}, "power": 0, "toughness": 0, "keywords": [], "base_pt": p["pt"], "duration": "END_OF_TURN"})


static func _doom_pile(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, n: int) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var all := _in(engine, LIB, pid) + _in(engine, GY, pid)
	all.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) > _worth(engine, b))
	var kept: Variant = _pick_many(ex, engine, entry, pid, "doom", "Your new library: the first card you choose is on top", all, mini(n, all.size()), true)
	if kept == null:
		return
	for o in all:
		if not (kept as Array).has(o):
			st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
	var lib: Zone = st.zones.get_zone(LIB, pid)
	for i in range((kept as Array).size() - 1, -1, -1):
		var o: GameObject = kept[i]
		if o.zone == LIB and lib.object_ids.has(o.object_id):
			lib.object_ids.erase(o.object_id)
			lib.object_ids.insert(0, o.object_id)
		else:
			st.zones.move(o.object_id, LIB, pid)


## "Any player may sacrifice two lands of their choice or have ~ deal 5 damage to that player." The first who does ends it.
static func _either_toll(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	var st := engine.state
	if source == null or source.zone != BF:
		return
	for seat in _seats(engine, st.active_player_id):
		var who := int(seat)
		var lands := _of(engine, who).filter(func(o: GameObject) -> bool: return _like(o, o, {"type": "land"}) and engine.can_be_sacrificed(o))
		var ways: Array = [{"value": "DAMAGE", "label": "Be dealt 5 damage"}]
		if lands.size() >= 2:
			ways.append({"value": "LANDS", "label": "Sacrifice two lands"})
		var ans := ex._ask(engine, entry, who, "toll_%d" % who, "Destroy %s? You may pay for it." % ex._name_of(engine, source.object_id), ways, true)
		if ans.s == "paused":
			return
		var way := str(ans.value) if ans.s == "picked" else ""
		if ans.s == "auto" and who != entry.controller_id:
			way = "DAMAGE" if st.players[who].life > 12 else ("LANDS" if lands.size() > 5 else "")
		if way == "":
			continue
		if way == "LANDS":
			lands.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) < _worth(engine, b))
			var two: Variant = _pick_many(ex, engine, entry, who, "toll_land_%d" % who, "Sacrifice which land?", lands, 2, true)
			if two == null:
				return
			for o in two:
				st.zones.sacrifice((o as GameObject).object_id)
		else:
			ex._damage_player(engine, entry, who, 5)
		engine.destroy_permanent(source)
		return


## Round and round from you on, until a whole round passes without a card (what was done so far is in the entry: a question starts this over).
static func _eureka(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, which: Dictionary) -> void:
	var st := engine.state
	var seats := _seats(engine, entry.controller_id)
	var done: Dictionary = entry.ctx.get_or_add("eureka", {"asked": 0, "put": 0})
	for _i in 2000:
		## (everybody has had their turn: once more, unless nobody put a card)
		if int(done["asked"]) % seats.size() == 0:
			if int(done["asked"]) > 0 and int(done["put"]) == 0:
				return
			done["put"] = 0
		var who := int(seats[int(done["asked"]) % seats.size()])
		var cards := _in(engine, HAND, who).filter(func(o: GameObject) -> bool: return _like(o, o, which))
		var one: Variant = _pick(ex, engine, entry, who, "eureka_%d" % int(done["asked"]), "Put a card from your hand onto the battlefield?", cards, true, _best(engine, cards))
		if one is String:
			return
		done["asked"] = int(done["asked"]) + 1
		if one == null:
			continue
		done["put"] = int(done["put"]) + 1
		st.zones.move((one as GameObject).object_id, BF, who)


static func _damnation(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var foe := _seat(entry, p)
	if foe < 0:
		return
	var life: int = engine.state.players[foe].life
	var have := _of(engine, foe).size()
	var ans := ex._ask(engine, entry, foe, "damned", "Choose a number: either you lose that much life, or you keep only that many permanents (you have %d). %s decides." % [have, engine.state.players[entry.controller_id].name],
		range(0, maxi(have, life) + 1).map(func(i: int) -> Dictionary: return {"value": i, "label": str(i)}))
	if ans.s == "paused":
		return
	var n := int(ans.value) if ans.s == "picked" else clampi(have * 2 / 3, 0, maxi(0, life - 1))
	var burn := ex._ask_yes_no(engine, entry, entry.controller_id, "damned_life", "%s chose %d. Have them lose %d life? If not, they sacrifice all but %d of their %d permanents." % [engine.state.players[foe].name, n, n, n, have])
	if burn.s == "paused":
		return
	if bool(burn.value) if burn.s == "picked" else (n >= life or n > 2 * (have - n)):
		_do(ex, engine, entry, source, "LOSE_LIFE", {"n": n, "who": "PID_%d" % foe})
	elif have > n:
		_do(ex, engine, entry, source, "SACRIFICE", {"n": have - n, "who": "PID_%d" % foe, "query": {"permanent": true}})


## Whether a trigger's `only_when` lets it happen for this event (asked by WrenEffects.lets).
static func lets(engine: RulesEngine, source: GameObject, how: Dictionary, ctx: Dictionary) -> bool:
	var st := engine.state
	## "an instant or sorcery spell you control that targets only a single creature deals damage to that creature"
	if bool(how.get("lone_aim", false)):
		var at: Array = ctx.get("aims", [])
		if at.is_empty() or at.any(func(t: Variant) -> bool: return int(t) != int(ctx.get("object_id", 0))):
			return false
	## "if an Aura you controlled was attached to it": those still there, and those that left with it
	if bool(how.get("your_aura", false)):
		var it := int(ctx.get("object_id", 0))
		var auras := _bf(engine) + TriggerManager.gone_by_now(engine) + st.objects.values()
		if source == null or not auras.any(func(o: GameObject) -> bool: return o.attached_to == it and it != 0 and o.controller_id == source.controller_id and _like(o, o, {"subtype": "Aura"})):
			return false
	## "if that creature had to attack this combat"
	if bool(how.get("was_driven", false)):
		var beast: GameObject = st.objects.get(int(ctx.get("source_id", ctx.get("object_id", 0))))
		if beast == null or st.combat == null or int(beast.marks.get("driven_in", 0)) != st.combat.get_instance_id():
			return false
	return RobinEffects.lets(engine, source, how, ctx)


static func players(engine: RulesEngine, entry: StackEntry, who: String) -> Variant:
	var st := engine.state
	var me := entry.controller_id
	match who:
		## the opponents attacking the player this is about
		"ATTACKING_FOES":
			var foes: Array = []
			var cs := st.combat as CombatState
			for id in cs.attacker_ids if cs != null else []:
				var o: GameObject = st.objects.get(id)
				if o != null and o.controller_id != me and not foes.has(o.controller_id) and RulesEngine.AttackTargets.player_of(engine, id) == int(entry.ctx.get("player_id", -1)):
					foes.append(o.controller_id)
			return foes
		## opponents dealt combat damage this game by a creature with this one's name
		"BITTEN":
			var called := AbilityExecutor.SwiftEffects._own_name(engine.executor, engine, entry, null)
			return range(st.players.size()).filter(func(i: int) -> bool: return i != me and not st.players[i].lost and called != "" and st.players[i].bitten_by.has(called))
		## opponents who discarded a card that shares a card type with one you discarded, just now
		"LIKE_DISCARD":
			var mine: Array = []
			var by := {}
			for o in entry.ctx.get("tally_like_discard", []):
				if not o is GameObject or not (o as GameObject).definition is CardDefinition:
					continue
				var types := _types_of(o)
				if (o as GameObject).owner_id == me:
					mine.append_array(types)
				else:
					by[(o as GameObject).owner_id] = (by.get((o as GameObject).owner_id, []) as Array) + types
			return by.keys().filter(func(i: int) -> bool: return not st.players[i].lost and (by[i] as Array).any(func(t: String) -> bool: return mine.has(t)))
		"CLASHED":
			var foe := int(entry.ctx.get("clash_with", engine.next_opponent(me)))
			return [foe] if foe >= 0 and not st.players[foe].lost else []
		## who controls (or last controlled) what dealt the damage the event is about
		"DEALER_SEAT":
			var ids: Array = entry.ctx.get("source_ids", [entry.ctx.get("source_id", 0)])
			for id in ids:
				var o: GameObject = st.objects.get(int(id))
				if o == null:
					o = engine.as_it_left(int(id)).get("old")
				if o != null:
					return [o.controller_id] if not st.players[o.controller_id].lost else []
			return []
	return RobinEffects.players(engine, entry, who)


## A card that has to be kept in hand, shown, until its owner's next turn begins (Firestorm Phoenix).
static func held_open(st: GameState, o: GameObject) -> bool:
	return o != null and o.zone == HAND and o.marks.has("held_open") and st.players[o.owner_id].turns_taken <= int(o.marks["held_open"])


static func _types_of(o: GameObject) -> Array:
	return Array((o.definition as CardDefinition).type_line.get_slice("—", 0).strip_edges().split(" ", false)).filter(func(w: String) -> bool:
		return not w in ["Legendary", "Basic", "Snow", "World", "Token"])


## Amounts FinchWords writes, null for others.
static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	var st := engine.state
	var me := entry.controller_id
	match str(d.get("expr", "")):
		"NOTED":
			return int(entry.ctx.get("noted_" + str(d["key"]), 0))
		"IF_HERE":
			return int(d["yes"]) if _bf(engine).any(func(o: GameObject) -> bool: return _like(o, source, d["query"])) else int(d["no"])
		## how many of the targets from that slot on that player controls now
		"NOW_THEIRS":
			var foe := TargetingManager.decode_player(int(entry.targets[int(d["target"])]))
			var n := 0
			for i in range(int(d["from"]), entry.targets.size()):
				var o: GameObject = st.objects.get(int(entry.targets[i]))
				n += 1 if o != null and o.zone == BF and o.controller_id == foe and o.owner_id >= 0 else 0
			return n
		## "X is its toughness minus 1", at most `most`
		"LEAVE_ONE":
			var weak := _target(engine, entry, d)
			return clampi(engine.toughness_of(weak) - 1, 0, int(d["most"])) if weak != null and weak.zone == BF else 0
		## 1 when that permanent has a color that's the most common among all permanents (or tied for it)
		"COMMON_COLOR":
			var it := _target(engine, entry, d)
			var seen := {}
			for o in _bf(engine):
				for c in (o as GameObject).colors_now():
					seen[c] = int(seen.get(c, 0)) + 1
			if it == null or seen.is_empty():
				return 0
			var most: int = seen.values().max()
			return 1 if Array(it.colors_now()).any(func(c: Variant) -> bool: return int(seen.get(c, 0)) == most) else 0
		## the target players who didn't discard such a card just now
		"SPARED_SEATS":
			var spared := 0
			for t in entry.targets:
				var seat := TargetingManager.decode_player(int(t))
				if seat >= 0 and not st.players[seat].lost and not (entry.ctx.get("tally_like_discard", []) as Array).any(func(o: Variant) -> bool:
						return o is GameObject and (o as GameObject).owner_id == seat and _like(o, o, d["query"])):
					spared += 1
			return spared
		## 1 when the card just revealed has the same mana value as the spell the event is about
		"SAME_MV_SHOWN":
			var shown: Array = entry.ctx.get("shown", [])
			var top: GameObject = st.objects.get(int(shown[-1])) if not shown.is_empty() else null
			var spell: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			return 1 if top != null and spell != null and RulesEngine.mana_value(top) == RulesEngine.mana_value(spell) else 0
		"HAND_MVS":
			var values := {}
			for o in _in(engine, HAND, me):
				values[RulesEngine.mana_value(o)] = true
			return values.size() if bool(entry.choices.get(str(d.get("link", "")), true)) else 0
		"UNTAPPED_AT_START":
			var who := int(entry.ctx.get("player_id", me))
			return st.players[who].untapped_lands_at_start if who >= 0 and who < st.players.size() else 0
		"PUT_ON_ME":
			return st.counters_this_turn.filter(func(row: Dictionary) -> bool:
				return int(row.get("by", -1)) == me and int(row.get("obj", 0)) == entry.source_id).size()
		## opponents of the attacking player other than you who aren't being attacked
		"UNATTACKED_RIVALS":
			var cs := st.combat as CombatState
			return range(st.players.size()).filter(func(i: int) -> bool: return not i in [st.active_player_id, me] and not st.players[i].lost and not (cs != null and cs.attacker_ids.any(func(a: int) -> bool:
				return RulesEngine.AttackTargets.player_of(engine, a) == i))).size()
		"MET_BLOCK":
			return 1 if source != null and int(source.marks.get("met_block", -1)) >= st.players[me].last_turn_ended and source.marks.has("met_block") else 0
		## (exactly half: an odd X is twice nothing)
		"HALF_X":
			var x := int(entry.ctx.get("x", 0))
			return x / 2 if x % 2 == 0 else -1
		"INITIATIVE_NEAR":
			var held := st.initiative_id
			var fight := st.combat as CombatState
			return 1 if held >= 0 and (held == me or (fight != null and fight.attacker_ids.any(func(a: int) -> bool: return RulesEngine.AttackTargets.player_of(engine, a) == held))) else 0
		"EXTRA_TURNS":
			return st.players[me].extra_turns_begun

		"NO_AIM":
			return 0 if int(d["target"]) < entry.targets.size() and int(entry.targets[int(d["target"])]) not in [TargetingManager.NO_TARGET, 0] else 1
		## what X is for the kinder price: the X paid when it was cast that way, else a set number
		"MODE_X":
			var card: GameObject = st.objects.get(entry.object_id if entry.object_id != 0 else entry.source_id)
			return ex._value(engine, entry, source, {"expr": "X"}) if card != null and card.cast_mode == str(d["mode"]) else int(d["else"])
		"TARGET_TOUGH":
			var hit := _target(engine, entry, d)
			return engine.toughness_of(hit) if hit != null and hit.zone == BF else 1000
		"MATES":
			var cs := st.combat as CombatState
			return cs.attacker_ids.size() - 1 if cs != null and cs.attacker_ids.has(entry.source_id) else -1
	return RobinEffects.value(ex, engine, entry, source, d)
