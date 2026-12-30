extends RefCounted
## The effects CrestWords writes, asked by BrimEffects after its own:
##   UNHITCH {slot}             you may unattach an Equipment from a creature you control; that creature goes into the target slot
##   KINDS_ON {}                for each kind of counter on permanents you control, a +1/+1 counter or one of that kind on ~, if you like
##   YARD_PILES {query}         the cards like that in your graveyard in two piles: an opponent picks the one that's exiled, the other comes back
##   SEATS_PICK {query}         each player, you first, may choose one of those permanents (query `picked` afterwards)
##   DRAIN_LANDS {who}          that player taps each of their lands for mana; you get all the mana they have then
##   COLOR_MANA {who, n}        you choose a color; that player gets n mana of it for each thing sacrificed as a cost
## No class_name: preload it (AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects).

##   EITHER_END {target}        that card goes on the top or the bottom of its owner's library, as you like
##   DEALS_DOUBLE {target}      damage that permanent would deal this turn is doubled (DamageMods)
##   SHOW_EXILED {}             the cards exiled with ~ are turned face up
##   EACH_UNPAID {n, cost, life}  n times: you lose that much life unless you pay that
##   WATCH_N {text, n}          the rest of this turn that text holds, with n worked out now in place of %N%
##   FIND_IN {who, filter}      you look through that player's library for a card like that (`cards` LOOKED afterwards), without moving it
##   SHUFFLE_OF {who}           that player shuffles their library
##   DRAW_TAXED {filter, life}  the player of the event draws a card and reveals it; one like that is discarded unless they pay that much life
##   NOTE_GROUP {query}         remembers the permanents like that (query `picked` afterwards)
##   CHOOSE_KIND {}             you choose a card type (query `card_type: "$chosen"` afterwards)
##   NOTE_SPLICED {target}      remembers the names of the cards spliced onto that spell, and whose spell it is
##   STRIP_SPLICED {}           that player reveals their hand and discards the cards with those names
const DuneEffects = preload("res://engine/abilities/dune_effects.gd")
const KINDS := ["UNHITCH", "KINDS_ON", "YARD_PILES", "SEATS_PICK", "DRAIN_LANDS", "COLOR_MANA", "EITHER_END", "DEALS_DOUBLE", "SHOW_EXILED", "EACH_UNPAID", "WATCH_N", "FIND_IN",
	"SHUFFLE_OF", "DRAW_TAXED", "NOTE_GROUP", "CHOOSE_KIND", "NOTE_SPLICED", "STRIP_SPLICED"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const EX := EngineEnums.ZoneId.EXILE
const COLOR_NAMES := {"W": "White", "U": "Blue", "B": "Black", "R": "Red", "G": "Green"}


static func handles(kind: String) -> bool:
	return kind in KINDS or DuneEffects.handles(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var st := engine.state
	if DuneEffects.handles(str(fx.kind)):
		DuneEffects.apply(ex, engine, entry, source, fx)
		return
	match str(fx.kind):
		"UNHITCH":
			var gear: Array = ex._permanents_of(engine, pid, "").filter(func(o: GameObject) -> bool: return engine.is_creature_now(o))
			var worn: Array = []
			for z in st.zones.get_zone(BF).object_ids:
				var g: GameObject = st.objects.get(z)
				if g != null and g.attached_to != 0 and gear.any(func(o: GameObject) -> bool: return o.object_id == g.attached_to) and Query._matches(g, g, {"subtype": "Equipment"}):
					worn.append(g)
			entry.targets[int(fx.params["slot"])] = 0
			if worn.is_empty():
				return
			var ans := ex._ask(engine, entry, pid, "unhitch_%d" % entry.cursor, "Unattach which Equipment?", worn.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)), true)
			if ans.s in ["paused", "declined"]:
				return
			## (the bot does it for a creature that isn't tapped yet: that one becomes indestructible)
			var off: GameObject = st.objects.get(int(ans.value)) if ans.s == "picked" else worn[0]
			entry.targets[int(fx.params["slot"])] = off.attached_to
			off.attached_to = 0
		"KINDS_ON":
			if source == null or source.zone != BF:
				return
			var names: Array = []
			for id in st.zones.get_zone(BF).object_ids:
				var o: GameObject = st.objects.get(id)
				if o != null and o.controller_id == pid:
					for n in o.counters:
						if int(o.counters[n]) > 0 and not names.has(str(n)):
							names.append(str(n))
			names.sort()
			var put: Array = []
			for n in names:
				var options: Array = [{"value": "+1/+1", "label": "A +1/+1 counter"}]
				if str(n) != "+1/+1":
					options.append({"value": str(n), "label": "A %s counter" % n})
				var got := ex._ask(engine, entry, pid, "kind_%s_%d" % [n, entry.cursor], "For the %s counters: put which counter on %s?" % [n, ex._name_of(engine, source.object_id)], options, true)
				if got.s == "paused":
					return
				if got.s != "declined":
					put.append(str(got.value) if got.s == "picked" else "+1/+1")
			for n in put:
				engine.add_counters(source, str(n), 1, pid)
		"YARD_PILES":
			_yard_piles(ex, engine, entry, fx)
		"SEATS_PICK":
			var chosen: Array = []
			var n_seats := st.players.size()
			for i in n_seats:
				var seat := (pid + i) % n_seats
				if st.players[seat].lost:
					continue
				var from: Array = ex._each(engine, entry, source, fx.params["query"])
				if from.is_empty():
					break
				var said := ex._ask(engine, entry, seat, "seat_pick_%d_%d" % [entry.cursor, seat], "Choose one to destroy.", from.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)), true)
				if said.s == "paused":
					return
				if said.s == "picked":
					chosen.append(int(said.value))
				elif said.s != "declined":
					## (a bot takes the best one that isn't its own, if there is one)
					var theirs := from.filter(func(o: GameObject) -> bool: return o.controller_id != seat and not chosen.has(o.object_id))
					theirs.sort_custom(func(a: GameObject, b: GameObject) -> bool: return RulesEngine.mana_value(a) > RulesEngine.mana_value(b))
					if not theirs.is_empty():
						chosen.append((theirs[0] as GameObject).object_id)
			entry.ctx["picked_ids"] = chosen
		"EITHER_END":
			var card: GameObject = st.objects.get(int(entry.targets[int(fx.params["target"])]))
			if card == null:
				return
			var side := ex._ask(engine, entry, pid, "side_%d" % entry.cursor, "Put %s on the top or the bottom of its owner's library?" % ex._name_of(engine, card.object_id),
				[{"value": "top", "label": "Top"}, {"value": "bottom", "label": "Bottom"}])
			if side.s == "paused":
				return
			var to_top := str(side.value) == "top" if side.s == "picked" else card.owner_id == pid
			var there: GameObject = st.zones.move(card.object_id, EngineEnums.ZoneId.LIBRARY, card.owner_id)
			if there != null and not to_top:
				engine.put_library_bottom(there.object_id, there.owner_id)
		"DEALS_DOUBLE":
			var loud: GameObject = st.objects.get(int(entry.targets[int(fx.params["target"])]))
			if loud != null:
				(loud.marks.get_or_add("deals_double", []) as Array).append(st.turn_number)
		"SHOW_EXILED":
			for z in AbilityExecutor.PlayEffects._cards(ex, engine, entry, "WITH"):
				(z as GameObject).face_down = false
		"EACH_UNPAID":
			var bill := ManaCost.parse(str(fx.params["cost"]))
			var key := "unpaid_%d" % entry.cursor
			var times := int(entry.ctx.get(key + "_n", ex._value(engine, entry, source, fx.params["n"])))
			entry.ctx[key + "_n"] = times
			while int(entry.ctx.get(key, 0)) < times:
				var round_no := int(entry.ctx.get(key, 0))
				var pays := false
				if engine.can_afford(pid, bill):
					var yes := ex._ask_yes_no(engine, entry, pid, "%s_%d" % [key, round_no], "Pay %s, or lose %d life? (%d left)" % [str(fx.params["cost"]), int(fx.params["life"]), times - round_no])
					if yes.s == "paused":
						return
					pays = bool(yes.value) if yes.s == "picked" else true
				entry.ctx[key] = round_no + 1
				if not (pays and engine.pay_now(pid, bill)):
					var hurt := AbilityEffect.new()
					hurt.kind = &"LOSE_LIFE"
					hurt.params = {"n": int(fx.params["life"]), "who": "CONTROLLER"}
					ex._apply(engine, entry, source, hurt)
		"WATCH_N":
			var w := AbilityEffect.new()
			w.kind = &"WATCH"
			w.params = {"text": str(fx.params["text"]).replace("%N%", str(ex._value(engine, entry, source, fx.params["n"]))), "until": "END_OF_TURN"}
			ex._apply(engine, entry, source, w)
		"FIND_IN":
			entry.ctx["looked"] = []
			for p in ex._players_for(engine, entry, str(fx.params["who"])):
				var like: Array = []
				for id in st.zones.get_zone(EngineEnums.ZoneId.LIBRARY, int(p)).object_ids:
					var c: GameObject = st.objects.get(id)
					if c != null and Query._matches(c, c, fx.params["filter"]):
						like.append(c)
				like.sort_custom(func(a: GameObject, b: GameObject) -> bool: return RulesEngine.mana_value(a) > RulesEngine.mana_value(b))
				if like.is_empty():
					continue
				var found := ex._ask(engine, entry, pid, "find_%d" % entry.cursor, "Which card?", like.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)), true)
				if found.s == "paused":
					return
				if found.s != "declined":
					entry.ctx["looked"] = [int(found.value) if found.s == "picked" else (like[0] as GameObject).object_id]
					if bool(fx.params.get("reveal", false)):
						ex._note(engine, pid, "%s reveals %s." % [str(st.players[pid].name), ex._name_of(engine, int(entry.ctx["looked"][0]))])
		"SHUFFLE_OF":
			for p in ex._players_for(engine, entry, str(fx.params["who"])):
				engine.shuffle_library(int(p))
		"DRAW_TAXED":
			_draw_taxed(ex, engine, entry, fx)
		"CHOOSE_KIND":
			var kinds := ["artifact", "battle", "creature", "enchantment", "instant", "land", "planeswalker", "sorcery"]
			var said := ex._ask(engine, entry, pid, "kind_%d" % entry.cursor, "Choose a card type.", kinds.map(func(k: String) -> Dictionary: return {"value": k, "label": k.capitalize()}))
			if said.s == "paused":
				return
			entry.ctx["card_type"] = str(said.value) if said.s == "picked" else "creature"
			ex._note(engine, pid, "Chosen card type: %s." % str(entry.ctx["card_type"]))
		"NOTE_SPLICED":
			var spell := AbilityExecutor.StackEffects.on_stack(engine, int(entry.targets[int(fx.params["target"])]))
			if spell != null:
				entry.ctx["spliced_seat"] = spell.controller_id
				var its: GameObject = st.objects.get(spell.object_id)
				entry.ctx["spliced_names"] = (its.marks.get("splice", []) as Array if its != null else []).map(func(id: Variant) -> String:
					var c: GameObject = st.objects.get(int(id))
					return (c.definition as CardDefinition).name if c != null and c.definition is CardDefinition else "")
		"STRIP_SPLICED":
			var seat := int(entry.ctx.get("spliced_seat", -1))
			if seat < 0:
				return
			var names: Array = entry.ctx.get("spliced_names", [])
			ex._note(engine, seat, "%s reveals their hand." % st.players[seat].name)
			for id in st.zones.get_zone(EngineEnums.ZoneId.HAND, seat).object_ids.duplicate():
				var held: GameObject = st.objects.get(id)
				if held != null and names.has((held.definition as CardDefinition).name):
					engine.discard_card(seat, held.object_id)
		"NOTE_GROUP":
			entry.ctx["picked_ids"] = ex._each(engine, entry, source, fx.params["query"]).map(func(o: GameObject) -> int: return o.object_id)
		"DRAIN_LANDS":
			for them in ex._players_for(engine, entry, str(fx.params["who"])):
				_drain(engine, entry, int(them))
		"COLOR_MANA":
			var who: Array = ex._players_for(engine, entry, str(fx.params["who"]))
			if who.is_empty():
				return
			var colors: Array = COLOR_NAMES.keys().map(func(c: String) -> Dictionary: return {"value": c, "label": COLOR_NAMES[c]})
			var pick := ex._ask(engine, entry, pid, "color_mana_%d" % entry.cursor, "Which color of mana?", colors)
			if pick.s == "paused":
				return
			var color := str(pick.value) if pick.s == "picked" else _best_color(engine, int(who[0]))
			var much: int = int(fx.params["n"]) * (entry.ctx.get("tally_cost", []) as Array).size()
			if much > 0:
				engine.mana.add(int(who[0]), ManaCost.parse(("{%s}" % color).repeat(much)), false, engine.mana_maker(source))


## The color most of that player's cards in hand want.
static func _best_color(engine: RulesEngine, pid: int) -> String:
	var best := "G"
	var most := -1
	for c in COLOR_NAMES:
		var n := 0
		for id in engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid).object_ids:
			var o: GameObject = engine.state.objects.get(id)
			if o != null and o.definition is CardDefinition:
				n += (o.definition as CardDefinition).mana_cost.count(c)
		if n > most:
			most = n
			best = c
	return best


static func _drain(engine: RulesEngine, entry: StackEntry, them: int) -> void:
	var lands: Array = []
	for id in engine.state.zones.get_zone(BF).object_ids:
		var o: GameObject = engine.state.objects.get(id)
		if o != null and o.controller_id == them and not o.tapped and Query._matches(o, o, {"type": "land"}):
			lands.append(o.object_id)
	var was := engine._paying_now
	engine._paying_now = true
	for id in lands:
		for ab in engine._active_abilities(engine.state.objects.get(id)):
			if not (ab is Ability) or not (ab as Ability).is_mana():
				continue
			var act := GameAction.new()
			act.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
			act.player_id = them
			act.object_id = int(id)
			act.ability_id = (ab as Ability).ability_id
			if engine._submit_activate_mana(act).ok:
				break
	engine._paying_now = was
	var pool: ManaPool = engine.mana.pool(them)
	if pool == null or them == entry.controller_id:
		return
	var lost := ManaCost.new()
	for ch in ManaPool.CHANNELS:
		lost.set(ch, int(pool.get(ch)))
	for one in pool.restricted:
		lost.set(str(one["c"]), int(lost.get(str(one["c"]))) + int(one["n"]))
	pool.empty()
	pool.restricted.clear()
	engine.mana.add(entry.controller_id, lost)


static func _draw_taxed(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var who := int(entry.ctx.get("player_id", entry.controller_id))
	if not entry.ctx.has("taxed_card"):
		var drawn := engine.draw_card(who, entry.ctx.get("draw_used", []))
		entry.ctx["taxed_card"] = drawn.object_id if drawn != null else 0
		if drawn != null:
			engine.state.log.append(EngineEnums.EventType.NOTE, who, {"text": "%s reveals %s." % [engine.state.players[who].name, ex._name_of(engine, drawn.object_id)]})
	var card: GameObject = engine.state.objects.get(int(entry.ctx["taxed_card"]))
	if card == null or card.zone != EngineEnums.ZoneId.HAND or not Query._matches(card, card, fx.params["filter"]):
		return
	var life := int(fx.params["life"])
	var keep := false
	if engine.state.players[who].life >= life:
		var yes := ex._ask_yes_no(engine, entry, who, "taxed_%d" % entry.cursor, "Pay %d life to keep %s?" % [life, ex._name_of(engine, card.object_id)])
		if yes.s == "paused":
			return
		keep = bool(yes.value) if yes.s == "picked" else engine.state.players[who].life > 15
	if keep:
		engine.pay_life(who, life)
		return
	engine.discard_card(who, card.object_id)


static func _yard_piles(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var pool: Array = []
	for id in st.zones.get_zone(GY, pid).object_ids:
		var c: GameObject = st.objects.get(id)
		if c != null and Query._matches(c, c, fx.params["query"]):
			pool.append(c)
	if pool.is_empty():
		return
	var worth := func(o: GameObject) -> int: return RulesEngine.mana_value(o) + 1
	var first: Array = []
	if engine.interactive_seats.has(pid):
		while first.size() < pool.size():
			var left := pool.filter(func(o: GameObject) -> bool: return not first.has(o.object_id))
			var ans := ex._ask(engine, entry, pid, "yard_pile_%d" % first.size(), "Put which into the first pile? Stop when it's done; the rest is the second pile (%d so far)." % first.size(),
				left.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)), true)
			if ans.s == "paused":
				return
			if ans.s != "picked":
				break
			first.append(int(ans.value))
	else:
		pool.sort_custom(func(a: GameObject, b: GameObject) -> bool: return int(worth.call(a)) > int(worth.call(b)))
		var sums := [0, 0]
		for o in pool:
			var at := 0 if int(sums[0]) <= int(sums[1]) else 1
			sums[at] = int(sums[at]) + int(worth.call(o))
			if at == 0:
				first.append((o as GameObject).object_id)
	var piles := [first, pool.map(func(o: GameObject) -> int: return o.object_id).filter(func(id: Variant) -> bool: return not first.has(id))]
	var total := piles.map(func(ids: Variant) -> int:
		var n := 0
		for id in ids:
			n += int(worth.call(st.objects[int(id)]))
		return n)
	var foe := maxi(0, engine.next_opponent(pid))
	var options: Array = []
	for i in 2:
		var names: Array = (piles[i] as Array).map(func(id: Variant) -> String: return ex._name_of(engine, int(id)))
		options.append({"value": i, "label": "Pile %d: %s" % [i + 1, "nothing" if names.is_empty() else ", ".join(PackedStringArray(names))]})
	var which := ex._ask(engine, entry, foe, "yard_which_%d" % entry.cursor, "Which pile is exiled? The other one comes back to the battlefield.", options)
	if which.s == "paused":
		return
	var gone: int = int(which.value) if which.s == "picked" else (0 if int(total[0]) >= int(total[1]) else 1)
	for id in piles[gone]:
		st.zones.move(int(id), EX, pid)
	for id in piles[1 - gone]:
		var up: GameObject = st.zones.move(int(id), BF, pid)
		if up != null:
			(entry.ctx.get_or_add("landed_ids", []) as Array).append(up.object_id)


## Amounts CrestWords writes, null for others: SHARED_WITH_PAID {target} (card types that target and the card paid as a cost have in common),
## KIN_FIGHTING (other attacking creatures that share a creature type with the one of the event), PAID_FITS {query} (things paid as a cost that
## are like that), SPELL_PIPS {color} (mana symbols of that color in the cost of the spell of the event), SUSPENDED (suspended cards you own),
## RAD {who} (that player's rad counters), DUNGEONS_DONE (differently named dungeons you've completed), REGENERATED (times ~ did this turn).
static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	match str(d.get("expr", "")):
		"SHARED_WITH_PAID":
			var at := int(d["target"])
			var card: GameObject = engine.state.objects.get(int(entry.targets[at])) if at < entry.targets.size() else null
			return kinds_of(card).filter(func(k: Variant) -> bool: return paid(entry).any(func(o: Variant) -> bool: return kinds_of(o).has(k))).size()
		"KIN_FIGHTING":
			var it: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			if it == null:
				return 0
			return ex._each(engine, entry, source, {"type": "creature", "attacking": true}).filter(func(o: GameObject) -> bool:
				return o != it and ex._shares_creature_type(engine, it, o)).size()
		"PAID_FITS":
			return paid(entry).filter(func(o: Variant) -> bool: return Query._matches(o, o, d["query"])).size()
		"SPELL_PIPS":
			var spell: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			return pips(spell, str(d["color"]))
		"SUSPENDED":
			return AbilityExecutor.SpareEffects.all_suspended(engine).filter(func(o: GameObject) -> bool: return o.owner_id == entry.controller_id).size()
		## (how many cards this spell or ability has cast)
		"CASTS_DONE":
			var cast := 0
			for k in entry.ctx:
				if str(k).begins_with("cast_") and entry.ctx[k] is Dictionary and (entry.ctx[k] as Dictionary).has("tried"):
					cast += int(entry.ctx[k]["n"])
			return cast
		## (the mana value of what was used to pay)
		"PAID_MV":
			return int((entry.ctx.get("cost", {}) as Dictionary).get("mv", 0))
		## (cards like that in that player's hand)
		"HAND_LIKE":
			var held := 0
			for p in ex._players_for(engine, entry, str(d.get("who", "CONTROLLER"))):
				for id in engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, int(p)).object_ids:
					var c: GameObject = engine.state.objects.get(id)
					var q := AbilityExecutor.settled_query(entry, d.get("query", {}))
					if c != null and Query._matches(c, source if source != null else c, q):
						held += 1
			return held
		"DOORS_OPEN":
			return engine.kw.Rooms.doors_open(engine, entry.controller_id)
		"DUNGEONS_DONE":
			var seen := {}
			for name in engine.state.players[entry.controller_id].dungeons_completed:
				seen[str(name).to_lower()] = true
			return seen.size()
		## "for each time it regenerated this turn"
		"REGENERATED":
			var times: Array = source.marks.get("regenerated", [-1, 0]) if source != null else [-1, 0]
			return int(times[1]) if int(times[0]) == engine.state.turn_number else 0
		"RAD":
			var n := 0
			for p in ex._players_for(engine, entry, str(d["who"])):
				n += engine.state.players[int(p)].rad
			return n
	return DuneEffects.value(ex, engine, entry, source, d)


static func paid(entry: StackEntry) -> Array:
	return (entry.ctx.get("tally_cost", []) as Array).filter(func(o: Variant) -> bool: return o is GameObject)


static func kinds_of(o: GameObject) -> Array:
	if o == null or not (o.definition is CardDefinition):
		return []
	return ["Artifact", "Battle", "Creature", "Enchantment", "Instant", "Kindred", "Land", "Planeswalker", "Sorcery"].filter(func(k: String) -> bool:
		return (o.definition as CardDefinition).type_line.contains(k))


## Mana symbols of a color in an object's mana cost, hybrid ones too (CR 202.1).
static func pips(o: GameObject, color: String) -> int:
	if o == null or not (o.definition is CardDefinition):
		return 0
	var n := 0
	for part in (o.definition as CardDefinition).mana_cost.split("}", false):
		if ("/" + str(part).trim_prefix("{") + "/").contains("/%s/" % color):
			n += 1
	return n


## What a spell's text asks about the moment it was cast: conditions {"cast_cond": cond} and amounts {"expr": "AT_CAST", "of": amount} anywhere
## in it, answered now (CR 601.2) and kept in the entry's ctx.
static func as_cast(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, spell: GameObject, v: Variant) -> void:
	if v is Array:
		for one in v:
			as_cast(ex, engine, entry, spell, one)
	if not (v is Dictionary):
		return
	var d := v as Dictionary
	if d.get("cast_cond") is Dictionary:
		(entry.ctx.get_or_add("cast_conds", {}) as Dictionary)[str(d["cast_cond"])] = engine.layers.condition_met(engine.state, spell, d["cast_cond"])
	if str(d.get("expr", "")) == "AT_CAST":
		(entry.ctx.get_or_add("at_cast", {}) as Dictionary)[str(d["of"])] = ex._value(engine, entry, spell, d["of"])
	for k in d:
		if d[k] is Dictionary or d[k] is Array:
			as_cast(ex, engine, entry, spell, d[k])
