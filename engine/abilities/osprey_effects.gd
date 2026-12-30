extends "res://engine/abilities/doing.gd"
## Carries out what OspreyRows and OspreyLines (engine/cards/) say. Effect kinds:
##   TWO_OUT {queries, link}    its controller may exile one permanent of theirs for each of these, all different ones; `link`: whether they did
##   BLEED_AGAIN {target}       that player loses as much life as they lost this turn; when that's none, ~ transforms
##   LUCKY_WORD {among}         ~ gains one of these keywords until end of turn, at random
##   LODGE {target}             ~ comes back from its owner's graveyard under that player's control at the beginning of their next upkeep
##   COME_BACK {seat, card}     (what LODGE leaves for later)
##   HUE_COUNTERS               each target gets as many +1/+1 counters as it has colors
##   NOTE_HUES {target, link}   `link`: whether that card is all five colors
##   PICK_HOME {counter}        its controller may put a card they own in exile with such a counter on it into their hand
##   SEATS_OUT {query}          each player from its controller on chooses up to one of these, then those are exiled
##   KEEP_AS {counter}          the spell that triggered this is exiled with ~ (with that counter) instead of going to a graveyard as it resolves
##   MORE_LOYALTY               a loyalty ability of each planeswalker you control can be activated once more this turn
##   TOLL_OR_CALM {each}        the player whose turn it is pays {1} for each of these they control, or creatures can't attack this combat
##   LEAD_ON                    the creature that bolstered gains trample; when it deals combat damage to a player this turn, ~ transforms
##   NAME_FOE                   an opponent is chosen for ~
##   UP_OR_OUT {link}           ~ is turned face up; when it can't be, it's exiled (`link`)
##   UP_OR_COUNTER              the creature this is about is turned face up or gets a +1/+1 counter
##   UNVEIL {bleed}             the cards exiled with ~ are turned face up; its controller loses life equal to the mana value of each that is one of these
##   OUT_OR_HOME {filter}       each card exiled with ~ goes onto the battlefield (one of these, if its controller wants to) or to its owner's hand
##   TELL_KIND                  the type chosen for ~ is told to everyone
##   YARD_SELF                  ~, a card in exile, goes to its owner's graveyard
##   DRAWN_IN {query}           each of these has to block the attacker this is about if able
##   DOUBLE_X                   twice the X of the spell that triggered this
##   SPARE_ONE {query}          its controller chooses one of these of each player's (`picked`)
##   HANDS_OPEN {filter}        each opponent reveals their hand; its controller exiles one of these from each until ~ leaves the battlefield
##   MORE_LORE {n}              up to that many lore counters on the Saga token just made
##   STRIKE_ONE {n}             ~ deals that much damage to a creature or player its controller chooses (no target)
##   NOTE_KIND                  a creature type of the spell that triggered this is noted for ~, one that wasn't yet
## Amounts: SELF_BASE_POWER, SPENT_OF {c, per} (mana of that color spent to cast ~, in groups of `per`), EXILED_MVS {counter} (different mana
## values among nonland cards its controller owns in exile with that counter), KINDS_NOTED {target} (types noted by NOTE_KIND).
## No class_name: preload it (MerlinEffects.OspreyEffects).

const KINDS := ["TWO_OUT", "BLEED_AGAIN", "LUCKY_WORD", "LODGE", "COME_BACK", "HUE_COUNTERS", "NOTE_HUES", "PICK_HOME", "SEATS_OUT", "KEEP_AS", "MORE_LOYALTY", "TOLL_OR_CALM",
	"LEAD_ON", "NAME_FOE", "UP_OR_OUT", "UP_OR_COUNTER", "UNVEIL", "OUT_OR_HOME", "TELL_KIND", "YARD_SELF", "DRAWN_IN", "DOUBLE_X", "SPARE_ONE", "HANDS_OPEN", "MORE_LORE", "STRIKE_ONE",
	"NOTE_KIND"]


static func _as_effects(list: Array) -> Array:
	return list.map(func(row: Dictionary) -> AbilityEffect:
		var one := AbilityEffect.new()
		one.kind = StringName(str(row["kind"]))
		one.params = (row["params"] as Dictionary).duplicate(true)
		return one)


const AvocetEffects := preload("res://engine/abilities/avocet_effects.gd")


static func handles(kind: String) -> bool:
	return kind in KINDS or AvocetEffects.handles(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if AvocetEffects.handles(str(fx.kind)):
		AvocetEffects.apply(ex, engine, entry, source, fx)
		return
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	var key := "%s_%d" % [str(fx.kind).to_lower(), entry.cursor]
	match str(fx.kind):
		"TWO_OUT":
			entry.choices[str(p["link"])] = false
			var out: Array = []
			for i in (p["queries"] as Array).size():
				var open := _by_worth(engine, _of(engine, pid).filter(func(o: GameObject) -> bool: return not out.has(o) and _like(o, source, p["queries"][i])), false)
				## (one that is both can't leave the other without)
				if i == 0:
					open = open.filter(func(o: GameObject) -> bool: return _of(engine, pid).any(func(b: GameObject) -> bool: return b != o and _like(b, source, p["queries"][1])))
				var one: Variant = _pick(ex, engine, entry, pid, "%s_%d" % [key, i], "Exile which one? (%d of %d; none: nothing is exiled)" % [i + 1, (p["queries"] as Array).size()], open, i == 0)
				if one is String:
					return
				if one == null:
					return
				out.append(one)
			for o in out:
				st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
			entry.choices[str(p["link"])] = true
		"BLEED_AGAIN":
			var them := _seat(entry, p)
			if them < 0:
				return
			var before := st.players[them].life_lost_this_turn
			var had := st.players[them].life
			if before > 0:
				_do(ex, engine, entry, source, "LOSE_LIFE", {"target": int(p["target"]), "n": before})
			if st.players[them].life >= had and source != null and source.zone == BF:
				_do(ex, engine, entry, source, "TRANSFORM", {"self": true})
		"LUCKY_WORD":
			RulesEngine.Events.did(engine, pid, "by_chance")
			var word := str((p["among"] as Array)[st.rng.randi_range(0, (p["among"] as Array).size() - 1)])
			_tell(engine, pid, "%s: %s." % [ex._name_of(engine, entry.source_id), word.to_lower()])
			_do(ex, engine, entry, source, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": [word], "duration": "END_OF_TURN"})
		"LODGE":
			var host := _seat(entry, p)
			## (sacrificed to pay for this: the card it became)
			var cards: Array = []
			for z in st.players:
				cards.append_array(_in(engine, GY, z.player_id).filter(func(o: GameObject) -> bool: return o.object_id == entry.source_id or o.linked_from == entry.source_id))
			if host < 0 or cards.is_empty():
				return
			st.delayed.append({"step": "UPKEEP", "whose": "PLAYER", "whose_id": host, "turn": st.turn_number, "step_index": int(st.step), "controller": pid, "object_id": entry.source_id,
				"effects": _as_effects([{"kind": "COME_BACK", "params": {"seat": host, "card": (cards[0] as GameObject).object_id}}]), "ctx": {}, "targets": [], "choices": {}})
		"COME_BACK":
			var dead: GameObject = st.objects.get(int(p["card"]))
			if dead != null and dead.zone == GY:
				st.zones.move(dead.object_id, BF, int(p["seat"]))
		"HUE_COUNTERS":
			for t in entry.targets:
				var o: GameObject = st.objects.get(int(t))
				if o != null and o.zone == BF:
					engine.add_counters(o, "+1/+1", o.colors_now().size())
		"NOTE_HUES":
			var card := _target(engine, entry, p)
			entry.choices[str(p["link"])] = card != null and card.colors_now().size() == 5
		"PICK_HOME":
			var kept := _by_worth(engine, _in(engine, EX, pid).filter(func(o: GameObject) -> bool: return int(o.counters.get(str(p["counter"]), 0)) > 0), true)
			var home: Variant = _pick(ex, engine, entry, pid, key, "Put which card into your hand? (or none)", kept, true)
			if home is GameObject:
				st.zones.move((home as GameObject).object_id, HAND, (home as GameObject).owner_id)
		"SEATS_OUT":
			var gone: Array = []
			var there := _by_worth(engine, _bf(engine).filter(func(o: GameObject) -> bool: return _like(o, source, p["query"])), true)
			for seat in _seats(engine, pid):
				## (a bot takes the best of somebody else's, and lets its own be)
				var open := there.filter(func(o: GameObject) -> bool: return not gone.has(o))
				if not engine.interactive_seats.has(seat):
					open = open.filter(func(o: GameObject) -> bool: return o.controller_id != seat)
				var one: Variant = _pick(ex, engine, entry, int(seat), "%s_%d" % [key, int(seat)], "Choose up to one of these to be exiled", open, true)
				if one is String:
					return
				if one != null:
					gone.append(one)
			for o in gone:
				st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
		"KEEP_AS":
			var hot: StackEntry = AbilityExecutor.StackEffects.entry_of(engine, entry, "TRIGGER")
			if hot != null and hot.kind == StackEntry.Kind.SPELL:
				hot.ctx["kept_as"] = {"counter": str(p.get("counter", "")), "source": entry.source_id, "by": pid}
		"MORE_LOYALTY":
			for o in _of(engine, pid):
				if engine.is_planeswalker_now(o) and (not bool(p.get("self", false)) or o == source):
					var had: Array = (o as GameObject).marks.get("loyalty_more", [-1, 0])
					(o as GameObject).marks["loyalty_more"] = [st.turn_number, (int(had[1]) if int(had[0]) == st.turn_number else 0) + int(p.get("n", 1))]
		"TOLL_OR_CALM":
			var payer := st.active_player_id
			var due := ManaCost.parse("{%d}" % _of(engine, payer).filter(func(o: GameObject) -> bool: return _like(o, source, p["each"])).size())
			var says := KeywordEffects._pay_question(ex, engine, entry, payer, key, "Pay %s? (If you don't, creatures can't attack this combat.)" % due.to_text(), engine.can_afford(payer, due))
			if says == "paused" or (says == "yes" and (due.is_zero() or engine.pay_now(payer, due))):
				return
			for seat in _seats(engine, payer):
				st.orders.append({"who": int(seat), "turns": st.players[int(seat)].turns_taken - 1, "combat": st.combats_this_turn, "rule": {"no_attack": true}})
		"LEAD_ON":
			var lead: GameObject = st.objects.get(int(entry.ctx.get("bolstered", 0)))
			if lead == null or lead.zone != BF:
				return
			_do(ex, engine, entry, source, "PUMP", {"each": {"ids": [lead.object_id]}, "power": 0, "toughness": 0, "keywords": ["Trample"], "duration": "END_OF_TURN"})
			_do(ex, engine, entry, source, "WATCH", {"text": "Whenever a creature deals combat damage to a player, transform ~.", "until": "END_OF_TURN", "once": true})
			var eye: GameObject = st.objects.get(int((st.watches.back() as Dictionary)["object_id"]))
			for a in (eye.definition as CardDefinition).abilities:
				((a as Ability).trigger.get_or_add("filter", {}) as Dictionary)["ids"] = [lead.object_id]
		"NAME_FOE":
			var foes := _seats(engine, pid).filter(func(s: int) -> bool: return s != pid)
			if source == null or foes.is_empty():
				return
			var ans := ex._ask(engine, entry, pid, key, "Choose an opponent.", foes.map(func(s: int) -> Dictionary: return {"value": s, "label": st.players[s].name})) if foes.size() > 1 \
				else {"s": "picked", "value": foes[0]}
			if ans.s != "paused":
				source.chosen_player = int(ans.value) if ans.s == "picked" else int(foes[0])
		_:
			_more_kinds(ex, engine, entry, source, fx, key)


static func _more_kinds(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect, key: String) -> void:
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	match str(fx.kind):
		"UP_OR_OUT":
			entry.choices[str(p["link"])] = false
			if source == null or source.zone != BF or not source.face_down:
				return
			engine.kw.turn_up_now(source)
			if source.zone == BF and source.face_down:
				entry.choices[str(p["link"])] = st.zones.move(source.object_id, EX, source.owner_id) != null
		"UP_OR_COUNTER":
			var it: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			if it == null or it.zone != BF:
				return
			## (what can't be done can't be chosen, CR 608.2d)
			var line := (it.definition as CardDefinition).type_line if it.definition is CardDefinition else ""
			if it.face_down and not line.contains("Instant") and not line.contains("Sorcery") and not RulesEngine.CombatRules.has(engine, it, "no_turn_up"):
				var way := ex._ask(engine, entry, pid, key, "Turn it face up, or put a +1/+1 counter on it?", [{"value": 0, "label": "Turn it face up", "detail": (it.definition as CardDefinition).name},
					{"value": 1, "label": "Put a +1/+1 counter on it"}])
				if way.s == "paused":
					return
				if way.s != "picked" or int(way.value) == 0:
					engine.kw.turn_up_now(it)
					return
			engine.add_counters(it, "+1/+1", 1, pid)
		"UNVEIL":
			for c in AbilityExecutor.PlayEffects._cards(ex, engine, entry, "WITH"):
				(c as GameObject).face_down = false
				(c as GameObject).marks.erase("looker")
				_tell(engine, pid, "The exiled card is %s." % ex._name_of(engine, (c as GameObject).object_id))
				if _like(c, source, p["bleed"]):
					_do(ex, engine, entry, source, "LOSE_LIFE", {"n": RulesEngine.mana_value(c), "who": "CONTROLLER"})
		"OUT_OR_HOME":
			var kept: Array = AbilityExecutor.PlayEffects._cards(ex, engine, entry, "WITH")
			var out: Array = []
			for c in kept:
				if _like(c, source, p["filter"]):
					var says := ex._ask_yes_no(engine, entry, pid, "%s_%d" % [key, (c as GameObject).object_id], "Put %s onto the battlefield? (No: into its owner's hand.)" % ex._name_of(engine, (c as GameObject).object_id),
						[(c as GameObject).object_id])
					if says.s == "paused":
						return
					if says.s != "picked" or bool(says.value):
						out.append(c)
			for c in kept:
				if out.has(c):
					st.zones.move((c as GameObject).object_id, BF, pid)
				else:
					st.zones.move((c as GameObject).object_id, HAND, (c as GameObject).owner_id)
		"TELL_KIND":
			if source != null and source.chosen_type != "":
				_tell(engine, pid, "The type chosen for %s is %s." % [ex._name_of(engine, entry.source_id), source.chosen_type])
		"YARD_SELF":
			if source != null and source.zone == EX:
				st.zones.move(source.object_id, GY, source.owner_id)
		"DRAWN_IN":
			var bait: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			if bait != null and bait.zone == BF:
				st.orders.append({"who": bait.controller_id, "turns": st.players[bait.controller_id].turns_taken - 1, "ids": [bait.object_id], "rule": {"lure_by": p["query"]}})
		"DOUBLE_X":
			var cast: StackEntry = AbilityExecutor.StackEffects.entry_of(engine, entry, "TRIGGER")
			var spell: GameObject = st.objects.get(cast.object_id) if cast != null else null
			if spell != null:
				spell.x_paid *= 2
				cast.ctx["x"] = int(cast.ctx.get("x", 0)) * 2
		"SPARE_ONE":
			var safe: Array = []
			for seat in _seats(engine, pid):
				var open := _by_worth(engine, _of(engine, int(seat)).filter(func(o: GameObject) -> bool: return _like(o, source, p["query"])), int(seat) == pid)
				var one: Variant = _pick(ex, engine, entry, pid, "%s_%d" % [key, int(seat)], "Which creature of %s is spared?" % st.players[int(seat)].name, open, false)
				if one is String:
					return
				if one != null:
					safe.append((one as GameObject).object_id)
			entry.ctx["picked_ids"] = safe
		"HANDS_OPEN":
			var taken: Array = []
			for seat in _seats(engine, pid):
				if int(seat) == pid:
					continue
				var hand := _in(engine, HAND, int(seat))
				if not entry.ctx.has("%s_told_%d" % [key, int(seat)]):
					entry.ctx["%s_told_%d" % [key, int(seat)]] = true
					_tell(engine, int(seat), "%s reveals their hand: %s." % [st.players[int(seat)].name, _named(ex, engine, hand)])
				var among := _by_worth(engine, hand.filter(func(o: GameObject) -> bool: return _like(o, source, p["filter"])), true)
				var one: Variant = _pick(ex, engine, entry, pid, "%s_%d" % [key, int(seat)], "%s's hand is %s. Exile which card until %s leaves the battlefield?" % [st.players[int(seat)].name,
					_named(ex, engine, hand), ex._name_of(engine, entry.source_id)], among, false)
				if one is String:
					return
				if one != null:
					taken.append(one)
			for c in taken:
				var gone: GameObject = AbilityExecutor.SearchEffects._exile(ex, engine, entry, (c as GameObject).owner_id, c, {"until_leaves": true})
				if gone != null:
					gone.marks["exiled_with"] = entry.source_id
		"MORE_LORE":
			for id in entry.ctx.get("created_ids", []):
				var saga: GameObject = st.objects.get(int(id))
				if saga == null or saga.zone != BF or not _like(saga, source, {"subtype": "Saga"}):
					continue
				var many := ex._ask(engine, entry, pid, "%s_%d" % [key, int(id)], "Put how many lore counters on %s?" % ex._name_of(engine, int(id)), _numbers(0, int(p["n"])))
				if many.s == "paused":
					return
				var n := int(many.value) if many.s == "picked" else int(p["n"])
				if n > 0:
					engine.triggers.add_lore(engine, saga, n)
		"STRIKE_ONE":
			var hits := ex._value(engine, entry, source, p["n"])
			var foes := _by_worth(engine, _seats(engine, pid).filter(func(s: int) -> bool: return s != pid).reduce(func(all: Array, s: int) -> Array: return all + _creatures(engine, s), []), true)
			var others := _creatures(engine, pid)
			var options := _seats(engine, pid).map(func(s: int) -> Dictionary: return {"value": TargetingManager.encode_player(s), "label": str(st.players[s].name)})
			options.append_array((foes + others).map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)))
			var ans := ex._ask(engine, entry, pid, key, "%d damage to which creature or player?" % hits, options)
			if ans.s == "paused":
				return
			var at := TargetingManager.encode_player(engine.next_opponent(pid))
			if ans.s == "picked":
				at = int(ans.value)
			else:
				for o in foes:
					if engine.toughness_of(o) - (o as GameObject).damage_marked <= hits and st.players[engine.next_opponent(pid)].life > hits:
						at = (o as GameObject).object_id
						break
			_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": hits, "who": "PID_%d" % TargetingManager.decode_player(at)} if TargetingManager.decode_player(at) >= 0 else {"n": hits, "obj": at})
		"NOTE_KIND":
			var made: StackEntry = AbilityExecutor.StackEffects.entry_of(engine, entry, "TRIGGER")
			var beast: GameObject = st.objects.get(made.object_id) if made != null else st.objects.get(int(entry.ctx.get("object_id", 0)))
			if beast == null or source == null:
				return
			var noted: Array = source.marks.get("kinds_noted", [])
			## (a changeling is every one of them)
			var all: Array = Array(SubtypeDb.NAMES) if engine.layers.every_type(st, beast) else Array(Query._subtype_words(engine.layers.line_now(st, beast)))
			var kinds := all.filter(func(k: String) -> bool: return SubtypeDb.is_creature_type(k) and not noted.has(k))
			if kinds.is_empty():
				return
			var pick := ex._ask(engine, entry, pid, key, "Note which creature type? (%d noted)" % noted.size(), kinds.map(func(k: String) -> Dictionary: return {"value": k, "label": k}))
			if pick.s == "paused":
				return
			source.marks["kinds_noted"] = noted + [str(pick.value) if pick.s == "picked" else str(kinds[0])]
			_tell(engine, pid, "Noted for %s: %s." % [ex._name_of(engine, entry.source_id), ", ".join(PackedStringArray(source.marks["kinds_noted"]))])


## Amounts only these know, null for any other.
static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	match str(d.get("expr", "")):
		"SELF_BASE_POWER":
			if source == null:
				return 0
			var now: Dictionary = engine.layers.snapshot(engine.state, source) if source.zone == BF else engine.as_it_left(source.object_id).get("lki", {})
			return maxi(0, int(now.get("base_power", (source.definition as CardDefinition).power if source.definition is CardDefinition else 0)))
		"SPENT_OF":
			return int((source.marks.get("spent_amounts", {}) as Dictionary).get(str(d["c"]), 0)) / maxi(1, int(d.get("per", 1))) if source != null else 0
		"EXILED_MVS":
			var seen := {}
			for o in _in(engine, EX, entry.controller_id):
				if int((o as GameObject).counters.get(str(d["counter"]), 0)) > 0 and not (o as GameObject).face_down and not _like(o, source, {"type": "land"}):
					seen[RulesEngine.mana_value(o)] = true
			return seen.size()
		"KINDS_NOTED":
			var book: GameObject = engine.state.objects.get(int(entry.targets[int(d["target"])])) if int(d["target"]) < entry.targets.size() else null
			return (book.marks.get("kinds_noted", []) as Array).size() if book != null else 0
	return AvocetEffects.value(ex, engine, entry, source, d)

