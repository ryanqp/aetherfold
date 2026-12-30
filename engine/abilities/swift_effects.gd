extends "res://engine/abilities/doing.gd"
## The effects SwiftWords writes, asked by RobinEffects after its own:
##   LEARN_TEXT      {target, text}: that permanent gains the ability for good, unless it has it already
##   BRING_EXILED    {filter, n, may, whose}: cards just exiled (or anywhere in `whose` exile) onto the battlefield under your control
##   KEEP_CARDS      {n}: everybody keeps up to n cards in hand and shuffles the others into their library
##   SAFE_NOW        {query}: all damage that would be dealt to what fits it now is prevented this turn
##   BOTH_FLIP       {target, n, again}: you and that opponent flip a coin each; tails is n damage; again until both are heads
##   FOE_ORDERS      {n, who}: that player puts the top n cards of your library back in any order
##   EXILE_TO_YARD   {who}: you may put a face-up card of theirs from exile into their graveyard
##   TAKE_ONE        {query, link}: you take one counter off one of them; `link` says whether you did
##   REDEAL          {target}: their hand goes on top of their library; NOTED redeal is how many cards that were
##   BRING_CARD      {zones, filter, may, counter, n}: a card from your hand or graveyard onto the battlefield, with n such counters
##   FOE_FINDS       {kinds [{label, q}]}: an opponent picks one card of each kind from your library, you get them
##   OPEN_FOES       this turn hexproof doesn't keep you from targeting opponents and their creatures
##   AURA_BACK       ~ comes back from the graveyard, attached to what was moved last
##   FETCH_PAIR      ~ and up to one creature that saddled it this turn are exiled and return
##   RIFT            {life}: a random discard; a creature card returns to the battlefield unless anybody pays
##   BACKDRAFT       half the damage of a sorcery cast this turn to the player who cast it
##   ROLL_OFF        everybody rolls a d20: ~ can't attack the opponents with the highest result this combat
##   SHED            {n}: everybody exiles n permanents they control and/or cards from their hand
##   DESOLATE        {n}: who tapped a land for mana this turn sacrifices a land, and takes n damage for a Plains
##   GIVE_DEAD       {who}: the card that died goes onto the battlefield under that player's control
##   FORTUNATE       everybody saves one nonland permanent they don't control, the other ones are destroyed (SWEEP_BUT {ids})
##   START_HERE      {counter}: begin the game with ~ on the battlefield, for a card from your hand
##   SANCTUARY       until your next turn only creatures with flying or islandwalk can attack you
##   POOL            the spell just cast is exiled with ~, and its caster may cast another card exiled with ~
##   BITE_BACK       creatures ~ damaged this turn that died come to you, until you lose control of ~
##   HURT_MORE       {who}: damage to that player and their permanents is doubled until your next turn
##   LATE_PLOT       the spell just cast is exiled as it resolves, plotted
##   WAIT_FOR        {target | created, to}: the exiled card returns (BATTLEFIELD | HAND) when that permanent leaves the battlefield
##   EXAMPLE         each opponent's creatures in two piles, the one you choose is sacrificed
##   LEGION, MIRRORED  copies that attack each opponent / block what attacks you
##   STEP_OUT, STEP_IN  ~ is exiled until its owner's next declare attackers step, and returns attacking
##   LEASH           {target}: a gain of control that ends when that creature's power exceeds ~'s
##   TURNED_ON       {seat, target}: that attacking creature now attacks that player
##   GLASS           {target}: a number and a color; a card if that opponent's hand has exactly that
##   DRAIN_OFF       {query}: all counters off any number of them; STRIPPED is how many
##   TWIN_COPY       a copy of the other card exiled with ~
##   SEEM            {filter}: ~ may become a copy of one of the cards the event is about until end of turn
##   EXILE_COPIED    {id}, FLATS {cost}, PEACE {who}: that player can't attack you during their next turn, LEGACY {target}: ~'s counters and an Equipment
## No class_name: preload it (RobinEffects.SwiftEffects).

const TernEffects := preload("res://engine/abilities/tern_effects.gd")
const KINDS := ["LEARN_TEXT", "BRING_EXILED", "KEEP_CARDS", "SAFE_NOW", "BOTH_FLIP", "FOE_ORDERS", "EXILE_TO_YARD", "TAKE_ONE",
	"REDEAL", "BRING_CARD", "FOE_FINDS", "OPEN_FOES", "AURA_BACK", "FETCH_PAIR", "RIFT", "BACKDRAFT", "ROLL_OFF", "SHED", "DESOLATE", "GIVE_DEAD", "FORTUNATE", "SWEEP_BUT",
	"START_HERE", "SANCTUARY", "POOL", "BITE_BACK", "HURT_MORE", "LATE_PLOT", "WAIT_FOR", "EXAMPLE", "LEGION", "MIRRORED", "STEP_OUT", "STEP_IN", "LEASH", "TURNED_ON",
	"GLASS", "DRAIN_OFF", "TWIN_COPY", "SEEM", "EXILE_COPIED", "FLATS", "PEACE", "LEGACY"]


static func handles(kind: String) -> bool:
	return kind in KINDS or TernEffects.handles(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if TernEffects.handles(str(fx.kind)):
		TernEffects.apply(ex, engine, entry, source, fx)
		return
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	match str(fx.kind):
		"LEARN_TEXT":
			var o := _target(engine, entry, p)
			if o == null or o.zone != BF or engine.layers.abilities_for(st, o).any(func(a: Ability) -> bool: return _plain(a.text) == _plain(str(p["text"]))):
				return
			_do(ex, engine, entry, source, "PUMP", {"target": int(p["target"]), "power": 0, "toughness": 0, "keywords": [], "grant_text": str(p["text"]), "duration": "PERMANENT"})
		"BRING_EXILED":
			var q: Dictionary = p.get("filter", {})
			var there: Array = []
			if p.has("whose"):
				for who in ex._players_for(engine, entry, str(p["whose"])):
					there += _in(engine, EX, int(who))
			else:
				there = (entry.ctx.get("just_exiled", []) as Array).map(func(id: Variant) -> GameObject: return st.objects.get(int(id)))
			there = there.filter(func(o: GameObject) -> bool: return o != null and o.zone == EX and not o.face_down and (q.is_empty() or _like(o, source, q)))
			there.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) > _worth(engine, b))
			var got: Variant = _pick_many(ex, engine, entry, pid, "bring_%d" % entry.cursor, "Put which one onto the battlefield under your control?", there, mini(int(p.get("n", 1)), there.size()), not bool(p.get("may", false)))
			if got == null:
				return
			for o in got:
				st.zones.move((o as GameObject).object_id, BF, pid)
		"KEEP_CARDS":
			var plan := {}
			for seat in _seats(engine, st.active_player_id):
				var hand := _in(engine, HAND, seat)
				hand.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) > _worth(engine, b))
				if hand.is_empty():
					continue
				var kept: Variant = _pick_many(ex, engine, entry, seat, "keep_%d_%d" % [entry.cursor, seat], "Keep which card in your hand? You can keep up to %d; the rest is shuffled into your library" % int(p["n"]), hand, mini(int(p["n"]), hand.size()))
				if kept == null:
					return
				plan[seat] = hand.filter(func(o: GameObject) -> bool: return not (kept as Array).has(o))
			for seat in _seats(engine, st.active_player_id):
				for o in plan.get(seat, []):
					st.zones.move((o as GameObject).object_id, LIB, seat)
				engine.shuffle_library(seat)
		"SAFE_NOW":
			var ids := _ids(ex._each(engine, entry, source, p["query"]))
			if not ids.is_empty():
				_do(ex, engine, entry, source, "SHIELD", {"from": {}, "to": {"object": {"ids": ids}}})
		"BOTH_FLIP":
			var foe := _seat(entry, p)
			if foe < 0:
				return
			## (a hundred tries: long past any game)
			for _i in 100:
				var mine := engine.flip_coin(pid)
				var theirs := engine.flip_coin(foe)
				_tell(engine, pid, "%s flips %s, %s flips %s." % [st.players[pid].name, "heads" if mine else "tails", st.players[foe].name, "heads" if theirs else "tails"])
				if not mine:
					ex._damage_player(engine, entry, pid, int(p.get("n", 1)))
				if not theirs:
					ex._damage_player(engine, entry, foe, int(p.get("n", 1)))
				if (mine and theirs) or not bool(p.get("again", false)):
					break
		"FOE_ORDERS":
			for who in ex._players_for(engine, entry, str(p["who"])):
				var lib: Zone = st.zones.get_zone(LIB, pid)
				var top := _in(engine, LIB, pid).slice(0, int(p["n"]))
				if top.size() < 2 or lib == null:
					return
				## (a bot puts the worst cards on top)
				top.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) < _worth(engine, b))
				var order: Variant = _pick_many(ex, engine, entry, int(who), "order_%d" % entry.cursor, "Which card goes back next? The first one ends up on top", top, top.size(), true)
				if order == null:
					return
				var ids := _ids(order)
				for i in range(ids.size() - 1, -1, -1):
					lib.object_ids.erase(ids[i])
					lib.object_ids.insert(0, ids[i])
		"EXILE_TO_YARD":
			for who in ex._players_for(engine, entry, str(p["who"])):
				var there := _in(engine, EX, int(who)).filter(func(o: GameObject) -> bool: return not o.face_down and o.owner_id == int(who))
				var one: Variant = _pick(ex, engine, entry, pid, "back_%d" % entry.cursor, "Put a card %s owns from exile into their graveyard?" % st.players[int(who)].name, there, true, null)
				## (a bot leaves them where they are)
				if one is String or one == null or not engine.interactive_seats.has(pid):
					return
				st.zones.move((one as GameObject).object_id, GY, int(who))
		"TAKE_ONE":
			var link := str(p["link"])
			if entry.choices.has(link):
				return
			var there := ex._each(engine, entry, source, p["query"]).filter(func(o: GameObject) -> bool: return o.counters.values().any(func(n: Variant) -> bool: return int(n) > 0))
			## (a bot takes a counter that does harm first, and never the last loyalty)
			var auto: GameObject = null
			for o in there:
				if auto == null or _bad_counter(o) != "" or (_bad_counter(auto) == "" and int(o.counters.get("loyalty", 0)) > int(auto.counters.get("loyalty", 0))):
					auto = o
			var one: Variant = _pick(ex, engine, entry, pid, link + "_at", "Remove a counter from which one?", there, false, auto)
			if one is String:
				return
			if one == null:
				entry.choices[link] = false
				return
			var names: Array = (one as GameObject).counters.keys().filter(func(k: Variant) -> bool: return int((one as GameObject).counters[k]) > 0)
			var kind := str(names[0])
			if _bad_counter(one) != "":
				kind = _bad_counter(one)
			if names.size() > 1:
				var ans := ex._ask(engine, entry, pid, link + "_kind", "Remove which counter from %s?" % ex._name_of(engine, (one as GameObject).object_id),
					names.map(func(k: Variant) -> Dictionary: return {"value": str(k), "label": "%s counter" % str(k)}), false)
				if ans.s == "paused":
					return
				if ans.s == "picked":
					kind = str(ans.value)
			(one as GameObject).counters[kind] = int((one as GameObject).counters[kind]) - 1
			if int((one as GameObject).counters[kind]) <= 0:
				(one as GameObject).counters.erase(kind)
			entry.choices[link] = true
			engine.sba.check(engine)
		_:
			_second(ex, engine, entry, source, fx)


static func _plain(text: String) -> String:
	return text.to_lower().trim_suffix(".").strip_edges()


## A counter its owner would gladly lose, "" when it has none.
static func _bad_counter(o: GameObject) -> String:
	for k in ["-1/-1", "stun", "-0/-1", "bounty", "doom"]:
		if int(o.counters.get(k, 0)) > 0:
			return k
	return ""


## What only an event can answer (a trigger's `only_when`), true for everything else.
static func lets(engine: RulesEngine, source: GameObject, how: Dictionary, ctx: Dictionary) -> bool:
	## ("a spell or ability you control exiles one or more permanents")
	if how.has("by_yours"):
		return source != null and int(ctx.get("by", -1)) == source.controller_id
	return TernEffects.lets(engine, source, how, ctx)


## Player words SwiftWords writes, null for others.
static func players(engine: RulesEngine, entry: StackEntry, who: String) -> Variant:
	match who:
		## one opponent at random, the same one for the whole effect
		"RANDOM_FOE":
			var key := "random_foe_%d" % entry.cursor
			if not entry.ctx.has(key):
				var foes := _seats(engine, entry.controller_id).filter(func(i: int) -> bool: return i != entry.controller_id)
				entry.ctx[key] = foes[engine.state.rng.randi_range(0, foes.size() - 1)] if not foes.is_empty() else -1
			return [int(entry.ctx[key])] if int(entry.ctx[key]) >= 0 else []
	return TernEffects.players(engine, entry, who)


## Amounts SwiftWords writes, null for others.
static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	var st := engine.state
	var pid := entry.controller_id
	match str(d.get("expr", "")):
		## permanents that fit, without ~ and without that target
		"OTHERS_OF":
			var i := int(d["target"])
			var its := int(entry.targets[i]) if i < entry.targets.size() else 0
			return ex._each(engine, entry, source, d["query"]).filter(func(o: GameObject) -> bool: return o.object_id != its).size()
		"POORER_FOES":
			return _seats(engine, pid).filter(func(i: int) -> bool: return i != pid and st.players[i].life < st.players[pid].life).size()
		"BLED":
			var foe := _seat(entry, d)
			return st.players[foe].life_lost_this_turn if foe >= 0 else 0
		"CAST_BEFORE_IT":
			var its := int(entry.ctx.get("object_id", 0))
			var n := 0
			for pl in st.players:
				for spell in (pl as PlayerState).spells_cast:
					if (spell as GameObject).object_id != its and _like(spell, source, d["query"]) and int((spell as GameObject).marks.get("cast_no", 0)) < _cast_no(engine, its):
						n += 1
			return n
		"FOES_HURT_TURN":
			var all := 0
			for e in AbilityExecutor.TurnLog._events(engine, EngineEnums.EventType.DAMAGE):
				var at := int((e as GameEvent).payload.get("to_player", -1))
				all += int((e as GameEvent).payload.get("amount", 0)) if at >= 0 and at != pid else 0
			return all
		## the creatures the trigger is about: as they are now, or as they last were
		"POWER_OF_THOSE":
			var sum := 0
			var done := {}
			for id in entry.ctx.get("object_ids", []):
				if done.has(int(id)):
					continue
				done[int(id)] = true
				var o: GameObject = st.objects.get(int(id))
				if o != null and o.zone == BF:
					sum += maxi(0, engine.power_of(o))
				else:
					sum += maxi(0, int((engine.as_it_left(int(id)).get("lki", {}) as Dictionary).get("power", 0)))
			return sum
		"CAST_NAMED":
			return int(st.players[pid].cast_names.get(_own_name(ex, engine, entry, source), 0))
		"CYCLED_NAMED":
			return int(st.players[pid].cycled_names.get(_own_name(ex, engine, entry, source), 0))
		## in how many of these zones you own a card with ~'s name: exile, your hand, your graveyard, the battlefield
		"ZONES_NAMED":
			var called := _own_name(ex, engine, entry, source)
			var n := 0
			for z in [EX, HAND, GY]:
				n += 1 if _in(engine, z, pid).any(func(o: GameObject) -> bool: return not o.face_down and Query.called(o).to_lower() == called) else 0
			return n + (1 if _bf(engine).any(func(o: GameObject) -> bool: return o.owner_id == pid and not o.is_token and Query.called(o).to_lower() == called) else 0)
		"RING_TIMES":
			return st.players[pid].ring_level
		"SHOWN_TWIN":
			var called := _own_name(ex, engine, entry, source)
			return (entry.ctx.get("tally_shown", []) as Array).filter(func(o: Variant) -> bool: return o is GameObject and Query.called(o).to_lower() == called).size()
		## the most damage one source of yours has dealt this turn, all of it together
		"BIG_SOURCE":
			var by := {}
			for e in AbilityExecutor.TurnLog._events(engine, EngineEnums.EventType.DAMAGE):
				if int((e as GameEvent).payload.get("seat", (e as GameEvent).player_id)) == pid:
					var id := int((e as GameEvent).payload.get("object_id", 0))
					by[id] = int(by.get(id, 0)) + int((e as GameEvent).payload.get("amount", 0))
			return by.values().reduce(func(a: int, b: Variant) -> int: return maxi(a, int(b)), 0)
		"HURT_OFF_COMBAT":
			var i := int(d["target"])
			var its := int(entry.targets[i]) if i < entry.targets.size() else 0
			return AbilityExecutor.TurnLog._events(engine, EngineEnums.EventType.DAMAGE).filter(func(e: GameEvent) -> bool:
				return its != 0 and int(e.payload.get("to_object", 0)) == its and not bool(e.payload.get("combat", false)) and int(e.payload.get("amount", 0)) > 0).size()
		## 1 when the card just found costs less than what was sacrificed for this
		"UNDER_PAID":
			var found: GameObject = st.objects.get(int(entry.ctx.get("last_moved", 0)))
			if found == null or found.zone != BF:
				return 0
			var paid: Array = entry.ctx.get("tally_cost", [])
			return 1 if paid.any(func(o: Variant) -> bool: return o is GameObject and RulesEngine.mana_value(o) > RulesEngine.mana_value(found)) else 0
		## the other creatures of that kind blocking what ~ blocks
		"BLOCKS_ALONG":
			var cs := st.combat as CombatState
			if cs == null or source == null:
				return 0
			var beside: Array = cs.blockers.get(int(entry.ctx.get("object_id", entry.ctx.get("attacker_id", 0))), [])
			if not beside.has(source.object_id):
				for at in cs.blockers:
					if (cs.blockers[at] as Array).has(source.object_id):
						beside = cs.blockers[at]
			return beside.filter(func(id: Variant) -> bool: return int(id) != source.object_id and st.objects.get(int(id)) != null and _like(st.objects[int(id)], source, d["query"])).size()
		## 1 when two of the cards just milled have exactly the same card types
		"TWIN_MILLED":
			var seen := {}
			for id in entry.ctx.get("milled_cards", []):
				var o: GameObject = id if id is GameObject else st.objects.get(int(id))
				if o == null or not o.definition is CardDefinition:
					continue
				var kinds := ", ".join(PackedStringArray(TYPES.filter(func(t: String) -> bool: return (o.definition as CardDefinition).type_line.contains(t))))
				if seen.has(kinds) and kinds != "":
					return 1
				seen[kinds] = true
			return 0
		"EXERTED_NOW":
			return 1 if source != null and int(source.marks.get("exerted_turn", -1)) == st.turn_number else 0
		## how many creatures crewed ~ this turn
		"CREW_SIZE":
			return (source.marks.get("crewed_by", []) as Array).size() if source != null and int(source.marks.get("crewed_turn", -1)) == st.turn_number else 0
		"BITTEN_DEAD":
			return _bitten(engine, entry.source_id if entry.source_id != 0 or source == null else source.object_id).size()
		"GUESSES":
			return st.pile_makers.values().count(st.turn_number)
		## 1 when that creature shares a color with the mana the land made
		"LAND_HUE":
			var i := int(d["target"])
			var it: GameObject = st.objects.get(int(entry.targets[i])) if i < entry.targets.size() else null
			return 1 if it != null and (entry.ctx.get("mana_made", []) as Array).any(func(c: Variant) -> bool: return Array(it.colors_now()).has(str(c))) else 0
	return TernEffects.value(ex, engine, entry, source, d)


const TYPES := ["Artifact", "Battle", "Creature", "Enchantment", "Instant", "Kindred", "Land", "Planeswalker", "Sorcery"]


static func _own_name(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> String:
	var me: GameObject = source if source != null else ex._own(engine, entry)
	if me == null:
		## (a card that has moved since, like one that was cycled: the name it had)
		me = engine.as_it_left(entry.source_id).get("old")
	return Query.called(me).to_lower() if me != null else ""


## When that spell was cast, counted over the whole game.
static func _cast_no(engine: RulesEngine, object_id: int) -> int:
	for pl in engine.state.players:
		for spell in (pl as PlayerState).spells_cast:
			if (spell as GameObject).object_id == object_id:
				return int((spell as GameObject).marks.get("cast_no", 0))
	return 1 << 30


# --- Tokens that become others, and what a kind of effect counts as ----------------------------------------------------------------------

const PILE_KINDS := ["SPLIT_UP", "GUESS_HAND", "THREE_PILES", "SHOWN_PILES", "YARD_PILES", "FACE_PILE", "PILES", "PILE_CLOAK", "MANIFEST_YARD", "EXAMPLE"]
const TOKEN_KINDS := ["CREATE_TOKEN", "AMASS", "FABRICATE", "INCUBATE", "POPULATE", "MOBILIZE", "EQUIP_TOKEN", "ENDURE", "RECRUIT", "OFFSPRING_COPY", "SQUAD_COPIES", "NAMED_TOKENS",
	"LIVING_WEAPON"]


## Asked before every effect is carried out (AbilityExecutor._apply). True while a question is open.
static func before(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> bool:
	var kind := str(fx.kind)
	if kind in ["SEARCH_LIBRARY", "SEARCH", "SEEK"] and AbilityExecutor.DipperEffects.cast_in_search(ex, engine, entry, source, fx):
		return true
	if kind in PILE_KINDS:
		engine.state.pile_makers[entry.stack_id] = engine.state.turn_number
	return kind in TOKEN_KINDS and swap_tokens(ex, engine, entry, source, fx)


## "The first time you would create one or more tokens each turn, you may instead create that many tokens that are copies of enchanted permanent."
## (static `token_swap` {first: TURN | YOURS, and host | pick: query | specs}, CR 614.1a): asked before the effect that makes them, and what they
## are instead waits in GameState.token_swap for ZoneManager.create.
static func swap_tokens(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> bool:
	var st := engine.state
	var rules := RulesEngine.RuleWords.standing(st, "token_swap")
	if rules.is_empty():
		return false
	var p := fx.params
	var makers: Array = [entry.controller_id]
	if str(fx.kind) == "CREATE_TOKEN":
		if p.has("attach_to") or (not p.has("of_each") and ex._value(engine, entry, source, p.get("count", 1)) <= 0):
			return false
		var whose := str(p.get("for", ""))
		if whose.begins_with("EACH_"):
			makers = _seats(engine, entry.controller_id).filter(func(i: int) -> bool:
				return not (whose == "EACH_OPPONENT" and i == entry.controller_id) and not (whose.contains("EXCEPT") and i == int(entry.ctx.get("target_controller", -1))))
		else:
			makers = [ex._acting_player(entry, fx)]
	for pair in rules:
		var src: GameObject = pair[0]
		var rule: Dictionary = pair[1]["token_swap"]
		var pid := src.controller_id
		if not makers.has(pid) or st.token_swap.has(pid):
			continue
		if rule.has("first") and (int(st.players[pid].turn_facts.get("tokens", 0)) > 0 or (str(rule["first"]) == "YOURS" and st.active_player_id != pid)):
			continue
		var options: Array = []
		var made: Array = []
		if bool(rule.get("host", false)):
			var host: GameObject = st.objects.get(src.attached_to)
			if host != null and host.zone == BF and (engine.is_creature_now(host) or str(rule.get("on", "")) != "creature"):
				made.append(host)
		elif rule.has("pick"):
			made = _bf(engine).filter(func(o: GameObject) -> bool: return o != src and _like(o, src, rule["pick"]))
		for o in made:
			options.append(ex._card_option(engine, (o as GameObject).object_id))
		for i in (rule.get("specs", []) as Array).size():
			options.append({"value": -1 - i, "label": str(rule["specs"][i]["called"])})
		if options.is_empty() or (made.is_empty() and (rule.get("specs", []) as Array).all(func(s: Dictionary) -> bool: return s.has("token") and str(s["token"]) == str(p.get("token", "")))):
			continue
		var ans := ex._ask(engine, entry, pid, "swap_%d_%d_%d" % [entry.cursor, src.object_id, str(p).hash()], "%s: create these tokens instead?" % ex._name_of(engine, src.object_id), options, true)
		if ans.s == "paused":
			return true
		var pick := int(ans.value) if ans.s == "picked" else (_bot_swap(engine, pid, made, p, rule) if ans.s == "auto" else 0)
		if pick > 0 and st.objects.has(pick) and (st.objects[pick] as GameObject).definition is CardDefinition:
			st.token_swap[pid] = ZoneManager.Rooms.copiable((st.objects[pick] as GameObject).definition as CardDefinition).copy_def()
		elif pick < 0:
			var into: Dictionary = rule["specs"][-1 - pick]
			st.token_swap[pid] = engine._token_def(into)
	return false


## The best creature that won't fall to the legend rule; of printed tokens the bigger one when it would only make small creatures.
static func _bot_swap(engine: RulesEngine, pid: int, made: Array, p: Dictionary, rule: Dictionary) -> int:
	var fine := made.filter(func(o: GameObject) -> bool:
		return engine.is_creature_now(o) and engine.power_of(o) > 1 and not (o.controller_id == pid and str(engine.layers.snapshot(engine.state, o).get("type_line", "")).contains("Legendary")))
	if not fine.is_empty():
		return _best(engine, fine).object_id
	if (rule.get("specs", []) as Array).size() > 1 and p.get("spec") is Dictionary and str((p["spec"] as Dictionary).get("p", "")).is_valid_int() and int(str(p["spec"]["p"])) <= 2:
		return -1 - ((rule["specs"] as Array).size() - 1)
	return 0


# --- One-of-a-kind effects ---------------------------------------------------------------------------------------------------------------

## The spell the trigger is about, taken off the stack and put into exile; null when it's gone, or was only a copy.
static func _spell_out(engine: RulesEngine, entry: StackEntry) -> GameObject:
	var e: StackEntry = AbilityExecutor.StackEffects.entry_of(engine, entry, "TRIGGER")
	if e == null or e.kind != StackEntry.Kind.SPELL:
		return null
	var card: GameObject = AbilityExecutor.StackEffects.object_of(engine, e)
	(engine.state.stack as MagicStack).remove_by_stack_id(e.stack_id)
	return engine.state.zones.move(card.object_id, EX, card.owner_id) if card != null else null


## The creatures ~ dealt damage to this turn that died: [the creature as it was, its card in a graveyard or null].
static func _bitten(engine: RulesEngine, source_id: int) -> Array:
	var out: Array = []
	for row in engine.state.deaths_this_turn:
		var was: GameObject = row["obj"]
		if int(was.marks.get("damaged_by_turn", -1)) != engine.state.turn_number or not (was.marks.get("damaged_by", {}) as Dictionary).has(source_id):
			continue
		var card: GameObject = null
		for seat in engine.state.players.size():
			for o in _in(engine, GY, seat):
				if (o as GameObject).linked_from == was.object_id:
					card = o
		out.append([was, card])
	return out


## `act` happens to `oid` once that permanent is gone, or its controller changes (GameState.when_over).
static func _once(engine: RulesEngine, entry: StackEntry, k: String, watched: int, oid: int, act: String) -> void:
	engine.state.when_over.append({"lasts": {"k": k, "pid": entry.controller_id, "src": watched, "this_turn": false, "casts": 0, "turn": engine.state.turn_number, "name": "", "late": false},
		"oid": oid, "act": act, "pid": entry.controller_id, "src": entry.source_id})


## Delayed: `act` happens to that permanent at that step (GameState.delayed).
static func _at_step(engine: RulesEngine, entry: StackEntry, step: String, whose: String, oid: int, act: String) -> void:
	engine.state.delayed.append({"step": step, "whose": whose, "turn": engine.state.turn_number, "step_index": int(engine.state.step), "controller": entry.controller_id,
		"object_id": oid, "action": act})


## Old Man of the Sea: whether each creature held that way has outgrown what holds it.
static func slipped(engine: RulesEngine) -> void:
	var st := engine.state
	for key in st.leashes.keys():
		if not bool(st.leashes[key]):
			continue
		var by: GameObject = st.objects.get(int(str(key).get_slice(":", 0)))
		var it: GameObject = st.objects.get(int(str(key).get_slice(":", 1)))
		if by == null or it == null or by.zone != BF or it.zone != BF:
			st.leashes.erase(key)
		elif engine.power_of(it) > engine.power_of(by):
			st.leashes[key] = false


static func _second(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	match str(fx.kind):
		"REDEAL":
			var foe := _seat(entry, p)
			if foe < 0:
				return
			var hand := _in(engine, HAND, foe)
			for o in hand:
				st.zones.move((o as GameObject).object_id, LIB, foe)
			entry.ctx["noted_redeal"] = hand.size()
		"BRING_CARD":
			var q: Dictionary = AbilityExecutor.PlayEffects._settled(ex, engine, entry, source, p.get("filter", {}))
			var there: Array = []
			for z in p.get("zones", ["HAND"]):
				there += _in(engine, HAND if str(z) == "HAND" else GY, pid).filter(func(o: GameObject) -> bool: return _like(o, source, q))
			var one: Variant = _pick(ex, engine, entry, pid, "bring_card_%d" % entry.cursor, "Put which card onto the battlefield?", there, bool(p.get("may", false)), _best(engine, there))
			if one is String or one == null:
				return
			if p.has("counter"):
				((one as GameObject).marks.get_or_add("enter_with", []) as Array).append({"name": str(p["counter"]), "n": int(p.get("n", 1))})
			st.zones.move((one as GameObject).object_id, BF, pid)
		"FOE_FINDS":
			var lib := _in(engine, LIB, pid)
			var foe := engine.next_opponent(pid)
			var taken: Array = []
			for i in (p["kinds"] as Array).size():
				var kind: Dictionary = p["kinds"][i]
				var open := lib.filter(func(o: GameObject) -> bool: return not taken.has(o) and _like(o, source, kind["q"]))
				var one: Variant = _pick(ex, engine, entry, foe, "finds_%d_%d" % [entry.cursor, i], "Your rival gets %s: which one?" % str(kind["label"]), open, false, _best(engine, open, false))
				if one is String:
					return
				if one != null:
					taken.append(one)
			_tell(engine, pid, "%s reveals their library; %s chooses %s." % [st.players[pid].name, st.players[foe].name, _named(ex, engine, taken)])
			for o in taken:
				st.zones.move((o as GameObject).object_id, HAND, pid)
			engine.shuffle_library(pid)
		"OPEN_FOES":
			engine.note_fact(pid, "sees_through")
		"AURA_BACK":
			## (~ is a new object in the graveyard, and comes back only onto that very creature, CR 303.4g)
			var host: GameObject = st.objects.get(int(entry.ctx.get("last_moved", 0)))
			var aura: GameObject = null
			for seat in st.players.size():
				for o in _in(engine, GY, seat):
					if (o as GameObject).object_id == entry.source_id or (o as GameObject).linked_from == entry.source_id:
						aura = o
			if host == null or host.zone != BF or aura == null:
				return
			st.entering_host = host.object_id
			st.zones.move(aura.object_id, BF, pid)
			st.entering_host = 0
		"FETCH_PAIR":
			if source == null or source.zone != BF:
				return
			var riders: Array = []
			if int(source.marks.get("saddled_turn", -1)) == st.turn_number:
				riders = (source.marks.get("saddled_by", []) as Array).map(func(id: Variant) -> GameObject: return st.objects.get(int(id))).filter(func(o: GameObject) -> bool:
					return o != null and o.zone == BF and engine.is_creature_now(o) and (engine.interactive_seats.has(pid) or not o.is_token))
			var one: Variant = _pick(ex, engine, entry, pid, "pair_%d" % entry.cursor, "Exile and return which creature with it?", riders, true)
			if one is String:
				return
			var gone: Array = []
			for o in [source, one] if one != null else [source]:
				var out: GameObject = st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
				if out != null:
					gone.append(out)
			for o in gone:
				st.zones.move((o as GameObject).object_id, BF, (o as GameObject).owner_id)
		"RIFT":
			if not entry.ctx.has("rift"):
				var hand := _in(engine, HAND, pid)
				if hand.is_empty():
					return
				var out: GameObject = engine.discard_card(pid, (hand[st.rng.randi_range(0, hand.size() - 1)] as GameObject).object_id)
				entry.ctx["rift"] = out.object_id if out != null and out.zone == GY and _like(out, source, {"type": "creature"}) else 0
			var card: GameObject = st.objects.get(int(entry.ctx["rift"]))
			if card == null or card.zone != GY:
				return
			var life := int(p["life"])
			for seat in _seats(engine, st.active_player_id):
				if not st.players[seat].can_pay(life):
					continue
				var ans := ex._ask_yes_no(engine, entry, seat, "rift_%d_%d" % [entry.cursor, seat], "Pay %d life to leave %s in the graveyard?" % [life, ex._name_of(engine, card.object_id)], [card.object_id])
				if ans.s == "paused":
					return
				if bool(ans.value) if ans.s == "picked" else (seat != pid and st.players[seat].life > 3 * life and RulesEngine.mana_value(card) >= 4):
					engine.pay_life(seat, life)
					_tell(engine, seat, "%s pays %d life." % [st.players[seat].name, life])
					return
			st.zones.move(card.object_id, BF, pid)
		"BACKDRAFT":
			var rows: Array = []
			var hits: Array = AbilityExecutor.TurnLog._events(engine, EngineEnums.EventType.DAMAGE)
			for pl in st.players:
				for spell in (pl as PlayerState).spells_cast:
					if not _like(spell, source, {"type": "sorcery"}):
						continue
					var sum := 0
					for e in hits:
						sum += int((e as GameEvent).payload.get("amount", 0)) if int((e as GameEvent).payload.get("object_id", 0)) == (spell as GameObject).object_id else 0
					rows.append([(pl as PlayerState).player_id, sum, Query.called(spell)])
			if rows.is_empty():
				return
			var options: Array = []
			var auto := 0
			for i in rows.size():
				options.append({"value": i, "label": "%s: %s" % [st.players[int(rows[i][0])].name, str(rows[i][2])], "detail": "It dealt %d damage: %d to them" % [int(rows[i][1]), int(rows[i][1]) / 2]})
				var better: bool = int(rows[i][0]) != pid and (int(rows[auto][0]) == pid or int(rows[i][1]) > int(rows[auto][1]))
				auto = i if better else auto
			var ans := ex._ask(engine, entry, pid, "backdraft_%d" % entry.cursor, "Which player, and which of their sorceries?", options)
			if ans.s == "paused":
				return
			var row: Array = rows[int(ans.value) if ans.s == "picked" else auto]
			ex._damage_player(engine, entry, int(row[0]), int(row[1]) / 2)
		"ROLL_OFF":
			var rolls := {}
			for seat in _seats(engine, st.active_player_id):
				rolls[seat] = int(AbilityExecutor.DiceEffects.naturals(engine, seat, 20, 1).max())
				AbilityExecutor.DiceEffects._tell(engine, seat, [rolls[seat]], [rolls[seat]], 20, int(rolls[seat]))
				_tell(engine, seat, "%s rolls %d on a d20." % [st.players[seat].name, int(rolls[seat])])
			for seat in rolls:
				if seat != pid and int(rolls[seat]) == int(rolls.values().max()) and source != null and source.zone == BF:
					st.orders.append({"who": source.controller_id, "turns": st.players[source.controller_id].turns_taken - 1, "combat": st.combats_this_turn, "ids": [source.object_id],
						"rule": {"no_attack_seat": seat, "reach": "BOTH"}})
		"SHED":
			var n := ex._value(engine, entry, source, p["n"])
			var plan: Array = []
			for seat in _seats(engine, st.active_player_id):
				var has := _of(engine, seat) + _in(engine, HAND, seat)
				has.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) < _worth(engine, b))
				var got: Variant = _pick_many(ex, engine, entry, seat, "shed_%d_%d" % [entry.cursor, seat], "Exile %d permanents and/or cards from your hand" % mini(n, has.size()), has, mini(n, has.size()), true)
				if got == null:
					return
				plan += got
			for o in plan:
				st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
		"DESOLATE":
			var plan := {}
			for seat in _seats(engine, st.active_player_id):
				if int(st.players[seat].turn_facts.get("tapped_land", 0)) <= 0:
					continue
				var lands := _of(engine, seat).filter(func(o: GameObject) -> bool: return _like(o, source, {"type": "land"}) and engine.can_be_sacrificed(o))
				var other := lands.filter(func(o: GameObject) -> bool: return not _like(o, source, {"subtype": "Plains"}))
				var one: Variant = _pick(ex, engine, entry, seat, "desolate_%d_%d" % [entry.cursor, seat], "Sacrifice which land? A Plains costs you %d damage as well" % int(p["n"]), lands, false,
					_best(engine, other if not other.is_empty() else lands, false))
				if one is String:
					return
				if one != null:
					plan[seat] = one
			var burnt: Array = []
			for seat in plan:
				var plains := _like(plan[seat], source, {"subtype": "Plains"})
				if st.zones.gave_up((plan[seat] as GameObject).object_id) and plains:
					burnt.append(seat)
			for seat in burnt:
				ex._damage_player(engine, entry, int(seat), int(p["n"]))
		"GIVE_DEAD":
			var card: GameObject = st.objects.get(int(entry.ctx.get("new_id", 0)))
			for who in ex._players_for(engine, entry, str(p["who"])):
				if card != null and card.zone == GY:
					st.zones.move(card.object_id, BF, int(who))
					return
		"FORTUNATE":
			var safe: Array = []
			for seat in _seats(engine, pid):
				var open := _bf(engine).filter(func(o: GameObject) -> bool: return o.controller_id != seat and not safe.has(o) and not _like(o, source, {"type": "land"}))
				var one: Variant = _pick(ex, engine, entry, seat, "fortunate_%d_%d" % [entry.cursor, seat], "Save which nonland permanent you don't control?", open, false, _best(engine, open, false))
				if one is String:
					return
				if one != null:
					safe.append(one)
			_tell(engine, pid, "Spared: %s." % _named(ex, engine, safe))
			_do(ex, engine, entry, source, "SWEEP_BUT", {"ids": _ids(safe)})
		_:
			_third(ex, engine, entry, source, fx)


static func _third(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	match str(fx.kind):
		"SWEEP_BUT":
			for o in _bf(engine).filter(func(x: GameObject) -> bool: return not (p["ids"] as Array).has(x.object_id) and not _like(x, source, {"type": "land"})):
				engine.destroy_permanent(o)
		"START_HERE":
			var card: GameObject = st.objects.get(entry.source_id)
			if card == null or card.zone != HAND:
				return
			var others := _in(engine, HAND, pid).filter(func(o: GameObject) -> bool: return o != card)
			var yes := ex._ask_yes_no(engine, entry, pid, "start_here", "Begin the game with %s on the battlefield, with a %s counter on it? You exile a card from your hand for it." % [Query.called(card), str(p["counter"])], [card.object_id])
			if yes.s == "paused" or (yes.s == "picked" and not bool(yes.value)):
				return
			var one: Variant = _pick(ex, engine, entry, pid, "start_cost", "Exile which card from your hand?", others, false, _best(engine, others, false))
			if one is String:
				return
			(card.marks.get_or_add("enter_with", []) as Array).append({"name": str(p["counter"]), "n": 1})
			st.zones.move(card.object_id, BF, pid)
			if one != null:
				st.zones.move((one as GameObject).object_id, EX, pid)
			_tell(engine, pid, "%s begins the game with %s on the battlefield." % [st.players[pid].name, Query.called(card)])
		"SANCTUARY":
			st.sanctuaries[pid] = st.players[pid].turns_taken
		"POOL":
			if not entry.ctx.has("pool"):
				var out: GameObject = _spell_out(engine, entry)
				if out == null:
					return
				out.marks["exiled_with"] = entry.source_id
				entry.ctx["pool"] = out.object_id
			_do(ex, engine, entry, source, "CAST_EXILED", {"cards": "WITH", "who": "TRIGGER_PLAYER", "filter": {"not_ids": [int(entry.ctx["pool"])]}})
		"BITE_BACK":
			for pair in _bitten(engine, entry.source_id):
				if pair[1] == null:
					continue
				var back: GameObject = st.zones.move((pair[1] as GameObject).object_id, BF, pid)
				## (~ is out of your control already: you never lose it again, and keep the card)
				if back != null and source != null and source.zone == BF and source.controller_id == pid:
					_once(engine, entry, "CONTROL", entry.source_id, back.object_id, "SACRIFICE")
		"HURT_MORE":
			for who in ex._players_for(engine, entry, str(p["who"])):
				st.hurt_more.append({"pid": int(who), "by": pid, "turns": st.players[pid].turns_taken})
		"LATE_PLOT":
			var e: StackEntry = AbilityExecutor.StackEffects.entry_of(engine, entry, "TRIGGER")
			var spell: GameObject = AbilityExecutor.StackEffects.object_of(engine, e) if e != null else null
			if spell != null:
				spell.marks["exile instead of graveyard"] = true
				spell.marks["plot_after"] = true
		"WAIT_FOR":
			var card := int(entry.ctx.get("last_moved", 0))
			if p.has("created"):
				card = int((entry.ctx.get("just_exiled", [0]) as Array).back()) if not (entry.ctx.get("just_exiled", []) as Array).is_empty() else 0
			var watched: Array = (entry.ctx.get("created_ids", []) as Array).duplicate() if p.has("created") else [int(entry.targets[int(p["target"])])]
			if not st.objects.has(card) or (st.objects[card] as GameObject).zone != EX:
				return
			for id in watched:
				_once(engine, entry, "GONE", int(id), card, "RETURN_BATTLEFIELD" if str(p["to"]) == "BATTLEFIELD" else "RETURN_HAND_FROM_EXILE")
		"EXAMPLE":
			var doomed: Array = []
			for foe in _seats(engine, pid):
				if foe == pid:
					continue
				var mine := _creatures(engine, foe)
				if mine.is_empty():
					continue
				mine.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) > _worth(engine, b))
				var one: Variant = []
				if engine.interactive_seats.has(foe):
					one = _pick_many(ex, engine, entry, foe, "split_%d_%d" % [entry.cursor, foe], "Put which creatures into the first pile? The rest is the second one", mine, mine.size())
					if one == null:
						return
				else:
					## (a bot makes the two as even as it can)
					var sums := [0, 0]
					for o in mine:
						var into := 0 if int(sums[0]) <= int(sums[1]) else 1
						sums[into] = int(sums[into]) + _worth(engine, o)
						if into == 0:
							(one as Array).append(o)
				var two := mine.filter(func(o: GameObject) -> bool: return not (one as Array).has(o))
				var worth := func(list: Array) -> int: return list.reduce(func(a: int, o: GameObject) -> int: return a + _worth(engine, o), 0)
				var ans := ex._ask(engine, entry, pid, "example_%d_%d" % [entry.cursor, foe], "Which pile does %s sacrifice?" % st.players[foe].name,
					[{"value": 0, "label": _named(ex, engine, one)}, {"value": 1, "label": _named(ex, engine, two)}])
				if ans.s == "paused":
					return
				var at := int(ans.value) if ans.s == "picked" else (0 if int(worth.call(one)) >= int(worth.call(two)) else 1)
				doomed += one if at == 0 else two
			for o in doomed:
				if engine.can_be_sacrificed(o):
					st.zones.sacrifice((o as GameObject).object_id)
		"LEGION", "MIRRORED":
			_copies_in_combat(ex, engine, entry, source, str(fx.kind) == "MIRRORED")
		"STEP_OUT":
			if source == null or source.zone != BF:
				return
			var owner := source.owner_id
			var out: GameObject = st.zones.move(source.object_id, EX, owner)
			if out == null:
				return
			var back := AbilityEffect.new()
			back.kind = &"STEP_IN"
			st.delayed.append({"step": "DECLARE_ATTACKERS", "whose": "PLAYER", "whose_id": owner, "turn": st.turn_number, "step_index": int(st.step), "controller": pid, "object_id": out.object_id,
				"effects": [back], "ctx": {"last_moved": out.object_id}, "targets": [], "choices": {}})
		"STEP_IN":
			var out: GameObject = st.objects.get(int(entry.ctx.get("last_moved", 0)))
			if out == null or out.zone != EX:
				return
			var here: GameObject = st.zones.move(out.object_id, BF, out.owner_id)
			if here == null:
				return
			AbilityExecutor.PileEffects.join_attack(engine, null, here)
			_do(ex, engine, entry, here, "PUMP", {"obj": here.object_id, "power": 0, "toughness": 0, "keywords": ["Can't be blocked"], "duration": "END_OF_COMBAT"})
		"LEASH":
			var held := _target(engine, entry, p)
			if held != null:
				st.leashes["%d:%d" % [entry.source_id, held.object_id]] = true
		"TURNED_ON":
			var seat := TargetingManager.decode_player(int(entry.targets[int(p["seat"])]))
			var o := _target(engine, entry, p)
			var cs := st.combat as CombatState
			if o == null or cs == null or seat < 0 or not cs.attacker_ids.has(o.object_id) or o.controller_id == seat:
				return
			cs.attacked.erase(o.object_id)
			cs.defenders[o.object_id] = seat
		"GLASS":
			_glass(ex, engine, entry, source, _seat(entry, p))
		"DRAIN_OFF":
			var there: Array = ex._each(engine, entry, source, p["query"]).filter(func(o: GameObject) -> bool:
				return o.object_id != entry.source_id and o.counters.values().any(func(n: Variant) -> bool: return int(n) > 0))
			if not engine.interactive_seats.has(pid):
				there = there.filter(func(o: GameObject) -> bool: return (o.controller_id == pid) == (_bad_counter(o) != ""))
			var got: Variant = _pick_many(ex, engine, entry, pid, "drain_%d" % entry.cursor, "Remove all counters from which permanents?", there, there.size())
			if got == null:
				return
			var gone := 0
			for o in got:
				for kind in (o as GameObject).counters.keys():
					var n := int((o as GameObject).counters.get(kind, 0))
					if n > 0:
						gone += n
						_do(ex, engine, entry, source, "REMOVE_COUNTERS", {"each": {"ids": [(o as GameObject).object_id]}, "name": str(kind), "n": n})
			entry.ctx["stripped"] = gone
		"TWIN_COPY":
			var with: Array = AbilityExecutor.PlayEffects._cards(ex, engine, entry, "WITH")
			var cast: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			var name := Query.called(cast) if cast != null else ""
			for o in with:
				if name != "" and Query.called(o) == name:
					with.erase(o)
					break
			var one: Variant = _pick(ex, engine, entry, pid, "twin_%d" % entry.cursor, "Copy which card?", with, false, _best(engine, with))
			if one is String:
				return
			if one != null:
				_do(ex, engine, entry, source, "COPY_CARD", {"cards": "ID_%d" % (one as GameObject).object_id})
		"SEEM":
			var seen: Array = []
			for id in entry.ctx.get("object_ids", [entry.ctx.get("object_id", 0)]):
				var o: GameObject = st.objects.get(int(id))
				if o != null and not seen.has(o) and o.definition is CardDefinition and _like(o, source, p["filter"]):
					seen.append(o)
			if source == null or source.zone != BF or seen.is_empty():
				return
			if not engine.interactive_seats.has(pid):
				var big := func(o: GameObject) -> int: return int((o.definition as CardDefinition).power) if str((o.definition as CardDefinition).power).is_valid_int() else 0
				seen = seen.filter(func(o: GameObject) -> bool: return int(big.call(o)) > engine.power_of(source))
			var one: Variant = _pick(ex, engine, entry, pid, "seem_%d" % entry.cursor, "Become a copy of which card until end of turn?", seen, true)
			if one is GameObject:
				_do(ex, engine, entry, source, "COPY_PERMANENT", {"self": true, "of": "ID_%d" % (one as GameObject).object_id, "duration": "END_OF_TURN"})
		"EXILE_COPIED":
			var card: GameObject = st.objects.get(int(p["id"]))
			if card != null and card.zone == GY:
				st.zones.move(card.object_id, EX, card.owner_id)
		"FLATS":
			var cs := st.combat as CombatState
			if cs == null:
				return
			var strong: Array = []
			var cost := ManaCost.parse(str(p["cost"]))
			for id in cs.attacker_ids.duplicate():
				var o: GameObject = st.objects.get(int(id))
				var before_it: Array = (cs.blockers.get(id, []) as Array).filter(func(b: Variant) -> bool: return int(b) != 0 and st.objects.has(int(b)) and (st.objects[int(b)] as GameObject).controller_id == pid)
				if o == null or before_it.is_empty() or engine.has_keyword(o, "Flying"):
					continue
				var key := "flats_%d" % int(id)
				if not entry.ctx.has(key):
					var said := KeywordEffects._pay_question(ex, engine, entry, o.controller_id, key, "Pay %s? Otherwise the creatures blocking %s gain first strike." % [str(p["cost"]), ex._name_of(engine, int(id))],
						KeywordEffects._can_pay(engine, o.controller_id, cost, 0))
					if said == "paused":
						return
					entry.ctx[key] = said == "yes" and KeywordEffects._pay(engine, o.controller_id, cost, 0)
				if not bool(entry.ctx[key]):
					strong += before_it
			if not strong.is_empty():
				_do(ex, engine, entry, source, "PUMP", {"each": {"ids": strong}, "power": 0, "toughness": 0, "keywords": ["First strike"], "duration": "END_OF_TURN"})
		"PEACE":
			for who in ex._players_for(engine, entry, str(p["who"])):
				## (`now`: this turn, not their next one)
				st.orders.append({"who": int(who), "turns": st.players[int(who)].turns_taken - (1 if bool(p.get("now", false)) else 0), "rule": {"no_attack_seat": pid} if bool(p.get("only_you", false)) else {"no_attack_seat": pid, "reach": "BOTH"}})
		"LEGACY":
			var heir := _target(engine, entry, p)
			var left := engine.as_it_left(entry.source_id)
			if heir == null or heir.zone != BF or left.is_empty():
				return
			var worn: Array = ((left["lki"] as Dictionary).get("wore", []) as Array).map(func(id: Variant) -> GameObject: return st.objects.get(int(id))).filter(func(o: GameObject) -> bool:
				return o != null and o.zone == BF and _like(o, source, {"subtype": "Equipment"}) and engine.attachment_ok(o, heir))
			var one: Variant = _pick(ex, engine, entry, pid, "legacy_%d" % entry.cursor, "Attach which Equipment to %s?" % ex._name_of(engine, heir.object_id), worn, false, _best(engine, worn))
			if one is String:
				return
			for kind in (left["old"] as GameObject).counters:
				if int((left["old"] as GameObject).counters[kind]) > 0:
					engine.add_counters(heir, str(kind), int((left["old"] as GameObject).counters[kind]), pid)
			if one != null:
				AbilityExecutor.AttachEffects.put_on(engine, one, heir.object_id)


## Mardu Siegebreaker: for each opponent a tapped copy of the exiled card attacking them, sacrificed at your next end step. Mirror Match: for each
## creature attacking you a copy of it blocking it, exiled at end of combat. (Making a token may stop for a question, so what is done is noted.)
static func _copies_in_combat(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, blocks: bool) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var cs := st.combat as CombatState
	if cs == null and blocks:
		return
	var done: Array = entry.ctx.get_or_add("copied_for", [])
	var against: Array = cs.attacker_ids.duplicate().filter(func(id: Variant) -> bool: return RulesEngine.AttackTargets.attacks(engine, int(id), pid, true)) if blocks \
		else _seats(engine, pid).filter(func(i: int) -> bool: return i != pid)
	for at in against:
		if done.has(int(at)):
			continue
		entry.ctx["created_ids"] = []
		_do(ex, engine, entry, source, "CREATE_TOKEN", {"copy_of": "ID_%d" % int(at), "count": 1} if blocks else {"copy_of": "CARD_WITH", "count": 1, "tapped": true, "attacking": true})
		if engine.asking():
			return
		done.append(int(at))
		for id in (entry.ctx.get("created_ids", []) as Array).duplicate():
			if blocks:
				if st.objects.has(int(id)) and engine.is_creature_now(st.objects[int(id)]):
					var by: Array = cs.blockers.get_or_add(int(at), [])
					by.erase(0)
					by.append(int(id))
					st.blocks_this_turn.append({"attacker": st.objects[int(at)], "blocker": st.objects[int(id)], "combat": cs.get_instance_id()})
				_at_step(engine, entry, "END_COMBAT", "ANY", int(id), "EXILE")
			else:
				if cs != null and cs.attacker_ids.has(int(id)):
					cs.attacked.erase(int(id))
					cs.defenders[int(id)] = int(at)
				_at_step(engine, entry, "END", "YOURS", int(id), "SACRIFICE")


## Scrying Glass: a number and a color, then whether the hand shows exactly that.
static func _glass(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, foe: int) -> void:
	if foe < 0:
		return
	var pid := entry.controller_id
	var hand := _in(engine, HAND, foe)
	var numbers := range(1, maxi(1, hand.size()) + 1)
	var n := ex._ask(engine, entry, pid, "glass_n_%d" % entry.cursor, "Choose a number.", numbers.map(func(i: int) -> Dictionary: return {"value": i, "label": str(i)}))
	if n.s == "paused":
		return
	## (a bot goes by the colors of what the rival has on the battlefield)
	var seen := {}
	for o in _of(engine, foe):
		for c in Array((o as GameObject).colors_now()):
			seen[str(c)] = int(seen.get(str(c), 0)) + 1
	var likely := "W"
	for c in seen:
		likely = c if int(seen[c]) > int(seen.get(likely, 0)) else likely
	var hue := ex._ask(engine, entry, pid, "glass_c_%d" % entry.cursor, "Choose a color.", [["W", "White"], ["U", "Blue"], ["B", "Black"], ["R", "Red"], ["G", "Green"]].map(
		func(c: Array) -> Dictionary: return {"value": c[0], "label": c[1]}))
	if hue.s == "paused":
		return
	var want := int(n.value) if n.s == "picked" else 1
	var color := str(hue.value) if hue.s == "picked" else likely
	_tell(engine, foe, "%s reveals their hand: %s." % [engine.state.players[foe].name, _named(ex, engine, hand)])
	if hand.filter(func(o: GameObject) -> bool: return Array(o.colors_now()).has(color)).size() == want:
		_do(ex, engine, entry, source, "DRAW", {"n": 1})
