extends RefCounted
## The effects WrenWords writes, asked by LarkEffects after its own:
##   NOTE_WORN {target, subtypes}   remembers the Auras / Equipment on it, before it's gone
##   TAKE_WORN {moved_on?}          you gain control of them (moved_on: and attach them to another creature)
##   TALLY_HITS {key, n, cost?}     ~ deals n damage to whoever controlled each permanent of the tally that died, unless they pay
##   EXILE_KINDS {who, tally}       up to one card of each card type from that player's graveyard
##   NAMESAKES_GONE {target, was}   if the exiled creature was one, its controller shows their hand and exiles the cards with its name from it
##   CARD_TOLL {n, shown, life, who, to, else}   the top n cards, one by one: `to` unless `who` pays life, then the others go to `else`
##   FLIP_STREAK                    you choose a number and flip that many coins, until you lose one ({"expr": "STREAK"}: the flips, 0 if any was lost)
##   FOE_COINS {win, lose}          a coin for each opponent, and what a won or lost one does about them
##   EACH_OTHER {a, b, stat}        two creatures deal damage equal to their power / toughness to each other
##   FACE_PILE {n, then}            ~ and the top n cards in a shuffled pile: MANIFEST them or put them back on TOP
##   RE_ATTACK_ALL                  you may choose anew what each attacker attacks
##   STRIP_ANY                      any number of counters from among all permanents ({"expr": "STRIPPED"}: how many)
##   HUE_SHIELD {target}            you choose a permanent of yours; no combat damage from the target this turn if they share a color
##   EATEN_STATS                    as ~ enters, any number of creatures are sacrificed and it's as big as they were together
##   BURST {n, target}              damage; to a creature it can't be prevented or dealt to anything else instead
##   PLUCK {target}                 you may take one counter of any kind off that permanent or opponent
##   TRUCE                          (AS_PLAYERS) in their next turn that player can't attack you or your planeswalkers
##   PASS_AROUND                    each player gains control of the nonland permanents of the next player, left or right
##   SCRAMBLE {untap}               each nonland permanent goes to a player at random
##   GIVE_ONE {tally}               you and defending player each discard a card or sacrifice a permanent
##   LET_HAVE {link}                any opponent may have you put the card just exiled into your hand
##   HAND_TRADE                     your hand goes into exile face down with ~, the cards you own that were there come back
##   COMMANDERS_HOME                your commanders go from the command zone and your graveyard into your hand
##   NEW_LIBRARY {n}                up to n face-up exiled cards of yours become your library
##   RISE_WITHIN {filter, total}    any number of cards from your graveyard to the battlefield, their mana values together at most `total`
##   BOTTOM_BINNED {who, tally}     the bottom card of that library goes to the graveyard
##   REST_BACK   {to, filter?}      every card exiled with ~ but the one just exiled goes to its owner's hand or the battlefield
##   TAKE_ACTS                      ~ has all activated abilities of the spell the event is about until end of turn
##   KIN_TURN                       tap or untap all creatures that share a creature type with the one the event is about
##   LIKE_BACK                      you may return another permanent of yours that shares a permanent type with that one
##   WEB_TAP                        taps that player's lands that could make mana of a type that land could make
##   BACK_WITH_TOKEN, GONE_WITH_ME  when the token dies, ~ comes back; when ~ leaves, the tokens are exiled (GameState.ties)
##   TIED_MOVE {ids, to}            what such a tie does
##   SHIFT_BLAME                    you may suspect one of the creatures that entered instead of ~
##   ONE_LIFE_LESS {name}           ~ returns with one fewer of those counters than it had
##   TWIN_EACH {query}              any number of tokens with different names, and a copy of each
##   COIN_SHAPE {heads, tails}      a coin says what ~ enters as: {pt, keywords}
##   SHOW_FROM_HAND {filter, key}   as ~ enters, any number of such cards from your hand are shown (TALLY key)
##   COPY_COUNTERED {target}        a copy of the spell that was just countered
##   RANDOM_BACK {n}                n of the target cards at random to the battlefield, the others to the bottom of the library
##   RENEWAL {filter}               (a draw rule) shows the top card: such a card goes to the graveyard, any other is drawn
##   MIRROR_NEXT {target}           the next creatures or planeswalkers that enter this turn are copies of that one
##   NO_BLINK                       until end of turn, creatures that would enter from exile are shuffled into libraries instead
## No class_name: preload it (LarkEffects.WrenEffects).

const KINDS := ["NOTE_WORN", "TAKE_WORN", "TALLY_HITS", "EXILE_KINDS", "NAMESAKES_GONE", "CARD_TOLL", "FLIP_STREAK", "FOE_COINS", "EACH_OTHER", "FACE_PILE",
	"RE_ATTACK_ALL", "STRIP_ANY", "HUE_SHIELD", "EATEN_STATS", "BURST", "PLUCK", "TRUCE", "PASS_AROUND", "SCRAMBLE", "GIVE_ONE", "LET_HAVE", "HAND_TRADE",
	"COMMANDERS_HOME", "NEW_LIBRARY", "RISE_WITHIN", "BOTTOM_BINNED", "REST_BACK", "TAKE_ACTS", "KIN_TURN", "LIKE_BACK", "WEB_TAP", "BACK_WITH_TOKEN",
	"GONE_WITH_ME", "TIED_MOVE", "SHIFT_BLAME", "ONE_LIFE_LESS", "TWIN_EACH", "COIN_SHAPE", "SHOW_FROM_HAND", "COPY_COUNTERED", "RANDOM_BACK", "RENEWAL",
	"MIRROR_NEXT", "NO_BLINK"]
const FinchEffects := preload("res://engine/abilities/finch_effects.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND
const EX := EngineEnums.ZoneId.EXILE
const LIB := EngineEnums.ZoneId.LIBRARY


static func handles(kind: String) -> bool:
	return kind in KINDS or FinchEffects.handles(kind)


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


static func _worth(o: GameObject) -> int:
	return RulesEngine.mana_value(o)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if FinchEffects.handles(str(fx.kind)):
		FinchEffects.apply(ex, engine, entry, source, fx)
		return
	var p := fx.params
	var pid := entry.controller_id
	var st := engine.state
	match str(fx.kind):
		"NOTE_WORN":
			var bare := _target(engine, entry, p)
			entry.ctx["worn"] = [] if bare == null else Array(st.zones.get_zone(BF).object_ids).filter(func(id: int) -> bool:
				var o: GameObject = st.objects.get(id)
				return o != null and o.attached_to == bare.object_id and Query._matches(o, source if source != null else o, {"subtype_any": p["subtypes"]}))
		"TAKE_WORN":
			_take_worn(ex, engine, entry, source, bool(p.get("moved_on", false)))
		"TALLY_HITS":
			_tally_hits(ex, engine, entry, source, p)
		"EXILE_KINDS":
			_exile_kinds(ex, engine, entry, source, p)
		"NAMESAKES_GONE":
			_namesakes(ex, engine, entry, source, p)
		"CARD_TOLL":
			_card_toll(ex, engine, entry, source, p)
		"FLIP_STREAK":
			var many := ex._ask(engine, entry, pid, "streak", "How many coins?", range(1, 11).map(func(n: int) -> Dictionary: return {"value": n, "label": "%d coin%s" % [n, "" if n == 1 else "s"]}))
			if many.s == "paused":
				return
			var want := int(many.value) if many.s == "picked" else 1
			var sure := engine.coins_are_won(pid)
			var won := 0
			while won < want and engine.flip_coin(pid, sure):
				won += 1
			entry.ctx["streak"] = want if won == want else 0
			ex._note(engine, pid, "%s flips %d coin%s and %s." % [st.players[pid].name, mini(won + 1, want), "" if mini(won + 1, want) == 1 else "s", "wins them all" if won == want else "loses the last one"])
		"FOE_COINS":
			var luck := engine.coins_are_won(pid)
			var was: Variant = entry.ctx.get("player_id")
			for foe in ex._players_for(engine, entry, "EACH_OPPONENT"):
				var good := engine.flip_coin(pid, luck)
				ex._note(engine, pid, "%s %s the flip for %s." % [st.players[pid].name, "wins" if good else "loses", st.players[int(foe)].name])
				entry.ctx["player_id"] = int(foe)
				for one in p["win" if good else "lose"]:
					_do(ex, engine, entry, source, str(one["kind"]), one["params"])
			entry.ctx["player_id"] = was
		"EACH_OTHER":
			var a := _target(engine, entry, p, "a")
			var b := _target(engine, entry, p, "b")
			if a == null or b == null or a.zone != BF or b.zone != BF:
				return
			var by_tough := str(p["stat"]) == "TOUGHNESS"
			var from_a := engine.toughness_of(a) if by_tough else engine.power_of(a)
			var from_b := engine.toughness_of(b) if by_tough else engine.power_of(b)
			engine._damage_object(a, b, maxi(0, from_a))
			engine._damage_object(b, a, maxi(0, from_b))
			engine.sba.check(engine)
		"FACE_PILE":
			_face_pile(engine, entry, source, p)
		"RE_ATTACK_ALL":
			if st.combat is CombatState:
				var ids: Array = entry.ctx.get_or_add("re_attackers", (st.combat as CombatState).attacker_ids.duplicate())
				for i in ids.size():
					var one_by_one := entry.targets
					entry.targets = [int(ids[i])]
					var at := entry.cursor
					entry.cursor = 1000 + i
					_do(ex, engine, entry, source, "RE_ATTACK", {"target": 0})
					entry.cursor = at
					entry.targets = one_by_one
					if engine.asking():
						return
		"STRIP_ANY":
			_strip_any(ex, engine, entry, source)
		"HUE_SHIELD":
			var dog := _target(engine, entry, p)
			if dog == null:
				return
			var mine := ex._permanents_of(engine, pid)
			var alike := func(o: GameObject) -> bool: return Array(o.colors_now()).any(func(c: Variant) -> bool: return Array(dog.colors_now()).has(c))
			mine.sort_custom(func(x: GameObject, y: GameObject) -> bool: return bool(alike.call(x)) and not bool(alike.call(y)))
			var one := ex._ask(engine, entry, pid, "hue", "Choose a permanent you control.", _options_of(ex, engine, mine))
			if one.s == "paused" or mine.is_empty():
				return
			var like: GameObject = st.objects.get(int(one.value)) if one.s == "picked" else mine[0]
			if like != null and bool(alike.call(like)):
				_do(ex, engine, entry, source, "PREVENT", {"to": "FROM_TARGET_%d" % int(p["target"]), "combat_only": true})
		"EATEN_STATS":
			_eaten_stats(ex, engine, entry, source)
		"BURST":
			var hit := _target(engine, entry, p)
			engine.stuck_damage = hit != null and engine.is_creature_now(hit)
			engine.sure_damage = engine.stuck_damage
			_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": p["n"], "target": int(p["target"])})
			engine.stuck_damage = false
			engine.sure_damage = false
		_:
			_more(ex, engine, entry, source, str(fx.kind), p)


# --- What was there a moment ago --------------------------------------------------------------------------------------------------

static func _take_worn(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, onto: bool) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var worn: Array = (entry.ctx.get("worn", []) as Array).map(func(id: Variant) -> GameObject: return st.objects.get(int(id))).filter(func(o: GameObject) -> bool: return o != null and o.zone == BF)
	if onto:
		var hosts: Array = Array(st.zones.get_zone(BF).object_ids).map(func(id: int) -> GameObject: return st.objects.get(id)).filter(func(o: GameObject) -> bool:
			return engine.is_creature_now(o) and worn.any(func(w: GameObject) -> bool: return engine.attachment_ok(w, o)))
		if not hosts.is_empty() and not worn.is_empty():
			hosts.sort_custom(func(a: GameObject, b: GameObject) -> bool: return engine.power_of(a) + (100 if a.controller_id == pid else 0) > engine.power_of(b) + (100 if b.controller_id == pid else 0))
			var on := ex._ask(engine, entry, pid, "worn_on_%d" % entry.cursor, "Attach them to which creature?", _options_of(ex, engine, hosts))
			if on.s == "paused":
				return
			var host: GameObject = st.objects.get(int(on.value)) if on.s == "picked" else hosts[0]
			for w in worn:
				if engine.attachment_ok(w, host):
					(w as GameObject).attached_to = host.object_id
	for w in worn:
		AbilityExecutor.Holding.give(engine, entry, w, pid, "")
	engine.sba.check(engine)


static func _tally_hits(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	var died: Array = (entry.ctx.get("tally_" + str(p["key"]), []) as Array).filter(func(o: Variant) -> bool: return o is GameObject and st.objects.get((o as GameObject).object_id) != o)
	var hurt := {}
	for i in died.size():
		var seat := (died[i] as GameObject).controller_id
		if p.has("cost"):
			var price := ManaCost.parse(str(p["cost"]))
			var link := "toll_%d_%d" % [entry.cursor, i]
			if not entry.choices.has(link + "_done"):
				var pays := false
				if engine.can_afford(seat, price):
					var ans := ex._ask_yes_no(engine, entry, seat, link, "Pay %s for %s, so you aren't dealt %d damage?" % [p["cost"], ex._name_of(engine, (died[i] as GameObject).object_id), int(p["n"])])
					if ans.s == "paused":
						return
					pays = bool(ans.value) if ans.s == "picked" else st.players[seat].life < 15
				entry.choices[link + "_done"] = pays and engine.pay_now(seat, price)
			if bool(entry.choices[link + "_done"]):
				continue
		var dead := died[i] as GameObject
		var much := int(p["n"]) if not p.has("stat") else (int(dead.marks["lki_power"]) if dead.marks.has("lki_power") else engine.power_of(dead))
		hurt[seat] = int(hurt.get(seat, 0)) + much
	for seat in hurt:
		if p.has("cost"):
			for _i in int(hurt[seat]) / int(p["n"]):
				ex._damage_player(engine, entry, int(seat), int(p["n"]), entry.source_id)
		else:
			ex._damage_player(engine, entry, int(seat), int(hurt[seat]), entry.source_id)
	engine.sba.check(engine)


static func _exile_kinds(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	var taken: Array = []
	for raw in ex._players_for(engine, entry, str(p["who"])):
		var there: Array = Array(st.zones.get_zone(GY, int(raw)).object_ids).map(func(id: int) -> GameObject: return st.objects.get(id))
		for kind in ["artifact", "battle", "creature", "enchantment", "instant", "land", "planeswalker", "sorcery"]:
			var such := there.filter(func(o: GameObject) -> bool: return not taken.has(o) and Query._matches(o, source if source != null else o, {"type": kind}))
			if such.is_empty():
				continue
			such.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(a) > _worth(b))
			var ans := ex._ask(engine, entry, entry.controller_id, "kind_%d_%s" % [entry.cursor, kind], "Exile which %s card?" % kind, _options_of(ex, engine, such), true)
			if ans.s == "paused":
				return
			if ans.s != "declined":
				taken.append(st.objects.get(int(ans.value)) if ans.s == "picked" else such[0])
	## (counted by `tally`, AbilityExecutor)
	for o in taken:
		var gone: GameObject = st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
		if gone != null:
			ex._remember_exiled(engine, entry, gone)


static func _namesakes(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	var was: GameObject = st.objects.get(int(entry.ctx.get("last_moved", 0)))
	if was == null or not Query._matches(was, source if source != null else was, p["was"]):
		return
	var seat := ex._target_was(entry, int(p["target"]), "controller", was.owner_id)
	AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.DuneEffects.MireEffects.LarkEffects._show_hand(ex, engine, seat)
	var called := Query.called(was)
	for id in Array(st.zones.get_zone(HAND, seat).object_ids).duplicate():
		if Query.called(st.objects.get(id)) == called:
			st.zones.move(int(id), EX, seat)


# --- One after another --------------------------------------------------------------------------------------------------------------

static func _card_toll(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, _source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var life := int(p["life"])
	var n := ex._value(engine, entry, _source, p["n"])
	var ids: Array = entry.ctx.get_or_add("toll_cards", Array(st.zones.get_zone(LIB, pid).object_ids).slice(0, n))
	if bool(p.get("shown", false)) and not bool(entry.ctx.get("toll_told", false)):
		entry.ctx["toll_told"] = true
		ex._note(engine, pid, "%s reveals %s." % [st.players[pid].name, ", ".join(PackedStringArray(ids.map(func(id: int) -> String: return ex._name_of(engine, id))))])
	var kept: Array = []
	for id in ids:
		var link := "toll_%d" % int(id)
		if not entry.choices.has(link + "_paid"):
			var paid := false
			for raw in ex._players_for(engine, entry, str(p["who"])):
				var seat := int(raw)
				if not st.players[seat].can_pay(life):
					continue
				var ans := ex._ask_yes_no(engine, entry, seat, "%s_%d" % [link, seat], "Pay %d life, so %s doesn't go to %s %s?" % [life, ex._name_of(engine, int(id)),
					"your" if seat == pid else "their", str(p["to"]).to_lower()])
				if ans.s == "paused":
					return
				var says := bool(ans.value) if ans.s == "picked" else st.players[seat].life > life * 5 and _worth(st.objects.get(int(id))) >= life
				if says:
					engine.pay_life(seat, life)
					paid = true
					break
			entry.choices[link + "_paid"] = paid
			if not paid:
				_put(engine, int(id), str(p["to"]), pid)
		if bool(entry.choices[link + "_paid"]):
			kept.append(int(id))
	for id in kept:
		_put(engine, int(id), str(p["else"]), pid)


static func _put(engine: RulesEngine, id: int, to: String, pid: int) -> void:
	engine.state.zones.move(id, HAND if to == "HAND" else (GY if to == "GRAVEYARD" else EX), pid)


static func _strip_any(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, _source: GameObject) -> void:
	var st := engine.state
	var pid := entry.controller_id
	if not entry.ctx.has("strip"):
		entry.ctx["strip"] = {}
	var plan: Dictionary = entry.ctx["strip"]
	for _i in 200:
		var options: Array = []
		var i := 0
		for id in st.zones.get_zone(BF).object_ids:
			var o: GameObject = st.objects.get(id)
			for kind in o.counters:
				var left := int(o.counters[kind]) - int(plan.get("%d:%s" % [int(id), kind], 0))
				if left > 0:
					options.append({"value": i, "label": "%s: %s counter (%d left)" % [ex._name_of(engine, int(id)), kind, left], "key": "%d:%s" % [int(id), kind], "good": (o.controller_id != pid) != str(kind).begins_with("-")})
				i += 1
		if options.is_empty():
			break
		var total: int = plan.values().reduce(func(s: int, v: Variant) -> int: return s + int(v), 0)
		var ans := ex._ask(engine, entry, pid, "strip_%d_%d" % [entry.cursor, total], "Remove which counter? (%d so far)" % total, options, true)
		if ans.s == "paused":
			return
		if ans.s == "declined":
			break
		var key := ""
		if ans.s == "picked":
			for opt in options:
				if int(opt["value"]) == int(ans.value):
					key = str(opt["key"])
		else:
			## (the bot takes the rival's, while it can spare the life)
			var good := options.filter(func(opt: Dictionary) -> bool: return bool(opt["good"]))
			if good.is_empty() or total + 1 >= mini(st.players[pid].life - 5, 6):
				break
			key = str(good[0]["key"])
		if key == "":
			break
		plan[key] = int(plan.get(key, 0)) + 1
	var gone := 0
	for key in plan:
		var o: GameObject = st.objects.get(int(str(key).get_slice(":", 0)))
		var kind := str(key).substr(str(key).find(":") + 1)
		if o != null and o.zone == BF and int(o.counters.get(kind, 0)) > 0:
			gone += mini(int(o.counters[kind]), int(plan[key]))
			_do(ex, engine, entry, _source, "REMOVE_COUNTERS", {"each": {"ids": [o.object_id]}, "name": kind, "n": int(plan[key])})
	entry.ctx["stripped"] = gone


# --- Piles, and what was eaten ----------------------------------------------------------------------------------------------------------

## ~ (it may be in a graveyard by now) and the top cards of your library, face down and shuffled together.
static func _face_pile(engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var me: GameObject = st.objects.get(int(entry.ctx.get("new_id", source.object_id if source != null else entry.source_id)))
	if me == null or me.zone not in [BF, GY]:
		return
	var token := me.is_token
	var owner := me.owner_id
	var gone: GameObject = st.zones.move(me.object_id, EX, owner)
	var pile: Array = []
	if gone != null and gone.zone == EX and not token:
		pile.append(gone)
	for id in Array(st.zones.get_zone(LIB, pid).object_ids).slice(0, int(p["n"])):
		var c: GameObject = st.zones.move(int(id), EX, pid)
		if c != null and c.zone == EX:
			pile.append(c)
	if str(p["then"]) == "NONE" or pile.is_empty():
		return
	for i in range(pile.size() - 1, 0, -1):
		var j := st.rng.randi_range(0, i)
		var kept: GameObject = pile[i]
		pile[i] = pile[j]
		pile[j] = kept
	for raw in pile:
		var c := raw as GameObject
		if str(p["then"]) == "TOP":
			st.zones.move(c.object_id, LIB, c.owner_id)
			continue
		st.entering_face_down = true
		var m: GameObject = st.zones.move(c.object_id, BF, c.owner_id)
		st.entering_face_down = false
		if m != null and m.zone == BF:
			m.face_down = true
			m.cast_mode = "manifest"
			if m.controller_id != pid:
				AbilityExecutor.Holding.give(engine, entry, m, pid, "")


## The size (and keywords) ~ has from the moment it enters. A creature spell settles that while it resolves, still on the stack: the permanent it
## becomes gets it as it lands (LarkEffects.entered).
static func _shape(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, pt: Array, keywords: Array) -> void:
	var how := {"self": true, "power": 0, "toughness": 0, "keywords": keywords, "base_pt": pt, "duration": "PERMANENT"}
	if source != null and source.zone == EngineEnums.ZoneId.STACK:
		source.marks["shape"] = how
	else:
		_do(ex, engine, entry, source, "PUMP", how)


static func _eaten_stats(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	if source == null:
		return
	var st := engine.state
	var pid := entry.controller_id
	var food: Array = entry.ctx.get_or_add("eaten_ids", [])
	var all := ex._permanents_of(engine, pid).filter(func(o: GameObject) -> bool: return o != source and engine.is_creature_now(o) and engine.can_be_sacrificed(o))
	while true:
		var rest := all.filter(func(o: GameObject) -> bool: return not food.has(o.object_id))
		if rest.is_empty():
			break
		var ans := ex._ask(engine, entry, pid, "eat_%d" % food.size(), "Sacrifice a creature to %s, or stop here (%d chosen)?" % [ex._name_of(engine, source.object_id), food.size()], _options_of(ex, engine, rest), true)
		if ans.s == "paused":
			return
		if ans.s == "declined":
			break
		if ans.s == "auto":
			## (the bot gives its smallest creature, so that it lives)
			if not food.is_empty():
				break
			rest.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(a) < _worth(b))
		food.append(int(ans.value) if ans.s == "picked" else (rest[0] as GameObject).object_id)
	var pow_all := 0
	var tou_all := 0
	for id in food:
		pow_all += engine.power_of(st.objects.get(int(id)))
		tou_all += engine.toughness_of(st.objects.get(int(id)))
	_shape(ex, engine, entry, source, [pow_all, tou_all], [])
	for id in food:
		st.zones.sacrifice(int(id))


# --- What rules ask -----------------------------------------------------------------------------------------------------------------------

## Whether a trigger's `only_when` lets it happen for this event (asked by LarkEffects.lets).
static func lets(engine: RulesEngine, source: GameObject, how: Dictionary, ctx: Dictionary) -> bool:
	if not FinchEffects.lets(engine, source, how, ctx):
		return false
	if how.has("step") and engine.state.step != int(EngineEnums.Step.get(str(how["step"]), -1)):
		return false
	## "if none of them were cast or no mana was spent to cast them"
	if bool(how.get("all_unpaid", false)):
		var it: GameObject = engine.state.objects.get(int(ctx.get("object_id", 0)))
		if it == null or not engine.layers.condition_met(engine.state, it, {"nothing_spent": true}):
			return false
	## "a spell that shares a creature type with ~", "that doesn't share a creature type with a creature you control or a creature card in your
	## graveyard"
	if source == null:
		return false
	var spell: GameObject = engine.state.objects.get(int(ctx.get("object_id", 0)))
	if bool(how.get("spell_kin", false)) and (spell == null or not TargetingManager.TargetGroups._share_creature_type(engine, spell, source)):
		return false
	if bool(how.get("spell_alone", false)):
		var others: Array = _bf(engine).filter(func(o: GameObject) -> bool: return o.controller_id == source.controller_id and engine.is_creature_now(o))
		for id in engine.state.zones.get_zone(GY, source.controller_id).object_ids:
			var lies: GameObject = engine.state.objects.get(id)
			if lies != null and Query._matches(lies, lies, {"type": "creature"}):
				others.append(lies)
		if spell == null or others.any(func(o: GameObject) -> bool: return TargetingManager.TargetGroups._share_creature_type(engine, spell, o)):
			return false
	## "with the greatest power among creatures that player controls": those that are still there, and those that died together with it
	if bool(how.get("was_biggest", false)):
		var seat := int(ctx.get("player_id", -1))
		var mine := int(ctx.get("power", 0))
		if _bf(engine).any(func(o: GameObject) -> bool: return o.controller_id == seat and engine.is_creature_now(o) and engine.power_of(o) > mine):
			return false
		for o in TriggerManager.gone_by_now(engine):
			var was: Dictionary = (o as GameObject).marks.get("as_left", {})
			if (o as GameObject).controller_id == seat and bool(was.get("creature", false)) and int(was.get("power", 0)) > mine:
				return false
	## "a creature attacking one of your opponents becomes blocked by two or more creatures"
	if how.has("blockers") and (ctx.get("blocker_ids", []) as Array).size() < int(how["blockers"]):
		return false
	if bool(how.get("at_foe", false)):
		var at := RulesEngine.AttackTargets.player_of(engine, int(ctx.get("object_id", 0)))
		if at < 0 or at == source.controller_id or not RulesEngine.AttackTargets.attacks(engine, int(ctx.get("object_id", 0)), at, false):
			return false
	## "a spell or ability an opponent controls destroys ..." / "... causes ... to be put into your graveyard" (not damage, not a cost)
	if how.has("foe_did"):
		var by := int(ctx.get("by", -1))
		if by < 0 or by == source.controller_id or (str(how["foe_did"]) == "destroyed" and not bool(ctx.get("destroyed", false))):
			return false
	return true


static func players(engine: RulesEngine, entry: StackEntry, who: String) -> Variant:
	match who:
		"ATTACKED_BY_ME":
			var me: GameObject = engine.state.objects.get(entry.source_id)
			if me == null or int(me.marks.get("attacked_seats_turn", -1)) != engine.state.turn_number:
				return []
			return (me.marks.get("attacked_seats", []) as Array).filter(func(s: Variant) -> bool: return not engine.state.players[int(s)].lost)
		"HOST_PLAYER":
			var aura: GameObject = engine.state.objects.get(entry.source_id)
			var on := TargetingManager.decode_player(int(entry.ctx.get("host_was", aura.attached_to if aura != null else 0)))
			return [on] if on >= 0 and not engine.state.players[on].lost else []
	return FinchEffects.players(engine, entry, who)


## Amounts WrenWords writes, null for others.
static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, _source: GameObject, d: Dictionary) -> Variant:
	var st := engine.state
	match str(d.get("expr", "")):
		"STREAK":
			return int(entry.ctx.get("streak", 0))
		"STRIPPED":
			return int(entry.ctx.get("stripped", 0))
		"SACKED_TURN":
			return st.players[entry.controller_id].sacrificed_this_turn.filter(func(tl: Variant) -> bool: return str(tl).get_slice("—", 1).split(" ", false).has(str(d["subtype"]))).size()
		"EVENT_MINE":
			var about: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			if about == null or about.zone != BF:
				about = entry.ctx["was"] if entry.ctx.get("was") is GameObject else about
			return 1 if about != null and about.controller_id == entry.controller_id else 0
		"EVENT_MV":
			return int(entry.ctx.get("mv", 0))
		"NAMESAKES":
			var spell: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			if spell == null or spell.face_down:
				return 0
			var called := Query.called(spell)
			var n := _bf(engine).filter(func(o: GameObject) -> bool: return not o.is_token and not o.face_down and (Query.called(o) == called or Query.also_named(o, called))).size()
			for pl in st.players:
				n += Array(st.zones.get_zone(GY, pl.player_id).object_ids).filter(func(id: int) -> bool: return Query.called(st.objects.get(id)) == called).size()
			return n
		"EATEN_POWER":
			return int(entry.ctx.get("eaten_power", 0))
		"EATEN_TOUGHNESS":
			return int(entry.ctx.get("eaten_toughness", 0))
		"CAST_AS":
			var how := _target(engine, entry, d)
			return 1 if how != null and how.zone == BF and how.cast_mode == str(d["mode"]) else 0
		"PLACED_HERE":
			return st.counters_this_turn.reduce(func(s: int, row: Dictionary) -> int: return s + (int(row["n"]) if int(row["entry"]) == entry.stack_id and bool(row["on"]) else 0), 0)
		"COUNTERS_PUT_TURN":
			return st.counters_this_turn.reduce(func(s: int, row: Dictionary) -> int:
				return s + (int(row["n"]) if str(row["name"]) == str(d["name"]) and int(row["by"]) == entry.controller_id and int(row["controller"]) == entry.controller_id and bool(row["on"]) else 0), 0)
		"HAND_AT_TURN_START":
			return st.players[entry.controller_id].hand_as_turn_began
		"BINNED_TURN":
			var on := TargetingManager.decode_player(_source.attached_to) if _source != null and _source.attached_to != 0 else -1
			return st.players[on if on >= 0 else entry.controller_id].graveyard_cards_turn
		"HAND_OF_KIND":
			var seat := TargetingManager.decode_player(int(entry.targets[0])) if not entry.targets.is_empty() else -1
			return 0 if seat < 0 else Array(st.zones.get_zone(HAND, seat).object_ids).filter(func(id: int) -> bool:
				return Query._matches(st.objects.get(id), null, {"type": str(entry.ctx.get("card_type", ""))})).size()
		"THEIR_POWER":
			var sum := 0
			for id in entry.ctx.get("object_ids", []):
				var o: GameObject = st.objects.get(int(id))
				sum += engine.power_of(o) if o != null and o.zone == BF else 0
			return sum
		"KINFOLK":
			return 0 if _source == null else _bf(engine).filter(func(o: GameObject) -> bool:
				return o != _source and o.controller_id == entry.controller_id and engine.is_creature_now(o) and TargetingManager.TargetGroups._share_creature_type(engine, o, _source)).size()
		"FOE_HAND_OVER":
			var most := 0
			for foe in ex._players_for(engine, entry, "EACH_OPPONENT"):
				most = maxi(most, st.zones.get_zone(HAND, int(foe)).object_ids.size())
			return most - st.zones.get_zone(HAND, entry.controller_id).object_ids.size()
	return FinchEffects.value(ex, engine, entry, _source, d)


# --- More of them ---------------------------------------------------------------------------------------------------------------------------

const PERMANENT_TYPES := ["artifact", "battle", "creature", "enchantment", "land", "planeswalker"]


static func _here(engine: RulesEngine, o: GameObject) -> bool:
	return o != null and engine.state.objects.get(o.object_id) == o and o.zone == BF


static func _bf(engine: RulesEngine) -> Array:
	return Array(engine.state.zones.get_zone(BF).object_ids).map(func(id: int) -> GameObject: return engine.state.objects.get(id)).filter(func(o: Variant) -> bool: return o != null and not (o as GameObject).phased_out)


## The player `pid` is asked for one of `list`: null while they're asked and when they say no (`auto`: what the bot takes, null = nothing).
static func _pick(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, link: String, prompt: String, list: Array, optional: bool, auto: GameObject) -> GameObject:
	if list.is_empty():
		return null
	var ans := ex._ask(engine, entry, pid, link, prompt, _options_of(ex, engine, list), optional)
	if ans.s == "picked":
		return engine.state.objects.get(int(ans.value))
	return auto if ans.s == "auto" else null


## Any number of them, one after another (`ok`: which may still be added to those chosen). Null while a person is asked.
static func _pick_many(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, link: String, prompt: String, list: Array, most: int, ok: Callable) -> Variant:
	var got: Array = []
	while got.size() < most:
		var open := list.filter(func(o: GameObject) -> bool: return not got.has(o) and bool(ok.call(o, got)))
		if open.is_empty():
			break
		var ans := ex._ask(engine, entry, pid, "%s_%d" % [link, got.size()], "%s (%d chosen)" % [prompt, got.size()], _options_of(ex, engine, open), true)
		if ans.s == "paused":
			return null
		if ans.s == "declined":
			break
		got.append(engine.state.objects.get(int(ans.value)) if ans.s == "picked" else open[0])
	return got


static func _more(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, kind: String, p: Dictionary) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var me := source if source != null else st.objects.get(entry.source_id) as GameObject
	match kind:
		"PLUCK":
			_pluck(ex, engine, entry, source, p)
		"TRUCE":
			## (the player who "you" is for the ability, not the one who drew)
			var friend := me.controller_id if me != null else pid
			if pid != friend:
				st.orders.append({"who": pid, "turns": st.players[pid].turns_taken, "rule": {"no_attack_seat": friend, "reach": "BOTH"}})
		"PASS_AROUND":
			var seats: Array = st.players.filter(func(pl: PlayerState) -> bool: return not pl.lost).map(func(pl: PlayerState) -> int: return pl.player_id)
			var left := true
			if seats.size() > 2:
				var way := ex._ask(engine, entry, pid, "way", "Choose left or right.", [{"value": 0, "label": "Left"}, {"value": 1, "label": "Right"}])
				if way.s == "paused":
					return
				left = way.s != "picked" or int(way.value) == 0
			var goes: Array = []
			for o in _bf(engine):
				if o != source and not Query._matches(o, o, {"type": "land"}):
					var at := seats.find((o as GameObject).controller_id)
					if at >= 0:
						goes.append([o, int(seats[(at + (seats.size() - 1 if left else 1)) % seats.size()])])
			for pair in goes:
				AbilityExecutor.Holding.give(engine, entry, pair[0], int(pair[1]), "")
			engine.sba.check(engine)
		"SCRAMBLE":
			var all: Array = st.players.filter(func(pl: PlayerState) -> bool: return not pl.lost).map(func(pl: PlayerState) -> int: return pl.player_id)
			var those := _bf(engine).filter(func(o: GameObject) -> bool: return not Query._matches(o, o, {"type": "land"}))
			var lots := those.map(func(_o: GameObject) -> int: return int(all[st.rng.randi_range(0, all.size() - 1)]))
			for i in those.size():
				if (those[i] as GameObject).controller_id != int(lots[i]):
					AbilityExecutor.Holding.give(engine, entry, those[i], int(lots[i]), "")
			if bool(p.get("untap", false)):
				_do(ex, engine, entry, source, "UNTAP_EACH", {"query": {"ids": those.map(func(o: GameObject) -> int: return o.object_id)}})
			engine.sba.check(engine)
		"GIVE_ONE":
			_give_one(ex, engine, entry, source)
		"LET_HAVE":
			var found: Array = AbilityExecutor.PlayEffects._cards(ex, engine, entry, "IT")
			entry.choices[str(p["link"])] = false
			for foe in ex._players_for(engine, entry, "EACH_OPPONENT"):
				if found.is_empty():
					break
				var ans := ex._ask_yes_no(engine, entry, int(foe), "have_%d" % int(foe), "Let %s have %s? If nobody does, they draw three cards." % [st.players[pid].name, ex._name_of(engine, (found[0] as GameObject).object_id)])
				if ans.s == "paused":
					return
				if ans.s != "picked" or bool(ans.value):
					st.zones.move((found[0] as GameObject).object_id, HAND, pid)
					entry.choices[str(p["link"])] = true
					break
		"HAND_TRADE":
			var back: Array = AbilityExecutor.PlayEffects._cards(ex, engine, entry, "WITH").filter(func(o: GameObject) -> bool: return o.owner_id == pid)
			for id in Array(st.zones.get_zone(HAND, pid).object_ids).duplicate():
				var gone: GameObject = st.zones.move(int(id), EX, pid)
				if gone != null and gone.zone == EX:
					gone.face_down = true
					ex._remember_exiled(engine, entry, gone)
			for o in back:
				st.zones.move((o as GameObject).object_id, HAND, pid)
		"COMMANDERS_HOME":
			for zone in [EngineEnums.ZoneId.COMMAND, GY]:
				for id in Array(st.zones.get_zone(zone, pid).object_ids).duplicate():
					var chief: GameObject = st.objects.get(id)
					if chief != null and chief.is_commander and chief.owner_id == pid and chief.definition is CardDefinition:
						st.zones.move(int(id), HAND, pid)
		"NEW_LIBRARY":
			var mine: Array = Array(st.zones.get_zone(EX, pid).object_ids).map(func(id: int) -> GameObject: return st.objects.get(id)).filter(func(o: GameObject) -> bool:
				return o != null and not o.face_down and not o.is_token and not o.spell_copy)
			mine.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(a) > _worth(b))
			var kept: Variant = _pick_many(ex, engine, entry, pid, "keep", "Choose a card for your new library, the top one first.", mine, int(p["n"]), func(_o: GameObject, _got: Array) -> bool: return true)
			if kept == null:
				return
			for id in Array(st.zones.get_zone(LIB, pid).object_ids).duplicate():
				st.zones.move(int(id), EX, pid)
			(kept as Array).reverse()
			for o in kept:
				st.zones.move((o as GameObject).object_id, LIB, pid)
		"RISE_WITHIN":
			var most := ex._value(engine, entry, source, p["total"])
			var there: Array = Array(st.zones.get_zone(GY, pid).object_ids).map(func(id: int) -> GameObject: return st.objects.get(id)).filter(func(o: GameObject) -> bool: return Query._matches(o, me if me != null else o, p["filter"]))
			there.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(a) > _worth(b))
			var rise: Variant = _pick_many(ex, engine, entry, pid, "rise", "Return which card? (total mana value %d or less)" % most, there, 99, func(o: GameObject, got: Array) -> bool:
				return _worth(o) + int(got.reduce(func(s: int, g: GameObject) -> int: return s + _worth(g), 0)) <= most)
			if rise == null:
				return
			for o in rise:
				st.zones.move((o as GameObject).object_id, HAND if str(p.get("to", "")) == "HAND" else BF, pid)
		"BOTTOM_BINNED":
			for raw in ex._players_for(engine, entry, str(p["who"])):
				var lib: Array = st.zones.get_zone(LIB, int(raw)).object_ids
				if not lib.is_empty():
					st.zones.move(int(lib[lib.size() - 1]), GY, int(raw))
		"REST_BACK":
			var now: Array = (entry.ctx.get("just_exiled", []) as Array) + [int(entry.ctx.get("last_moved", 0))]
			for o in AbilityExecutor.PlayEffects._cards(ex, engine, entry, "WITH"):
				var card := o as GameObject
				if not now.has(card.object_id) and Query._matches(card, me if me != null else card, p.get("filter", {})):
					st.zones.move(card.object_id, HAND if str(p["to"]) == "HAND" else BF, card.owner_id)

		_:
			_more_still(ex, engine, entry, source, me, kind, p)


static func _more_still(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, me: GameObject, kind: String, p: Dictionary) -> void:
	var st := engine.state
	var pid := entry.controller_id
	match kind:
		"KIN_TURN":
			var kin: Dictionary = ex._kin(engine, entry, source, {"type": "creature", "kin_of": "EVENT"})
			var alike := _bf(engine).filter(func(o: GameObject) -> bool: return Query._matches(o, me if me != null else o, kin))
			var down := alike.filter(func(o: GameObject) -> bool: return not o.tapped)
			var up := alike.filter(func(o: GameObject) -> bool: return o.tapped)
			var gain := func(list: Array) -> int: return list.reduce(func(s: int, o: GameObject) -> int: return s + (1 if o.controller_id == pid else -1), 0)
			var way := ex._ask(engine, entry, pid, "kin_turn", "Tap or untap the creatures that share a creature type with it?",
				[{"value": 0, "label": "Tap %d untapped" % down.size()}, {"value": 1, "label": "Untap %d tapped" % up.size()}])
			if way.s == "paused":
				return
			var tap := int(way.value) == 0 if way.s == "picked" else -int(gain.call(down)) > int(gain.call(up))
			_do(ex, engine, entry, source, "TAP_EACH" if tap else "UNTAP_EACH", {"query": {"ids": (down if tap else up).map(func(o: GameObject) -> int: return o.object_id)}})
		"LIKE_BACK":
			var it: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			if it == null:
				return
			var types := PERMANENT_TYPES.filter(func(t: String) -> bool: return Query._matches(it, it, {"type": t}))
			var such := ex._permanents_of(engine, pid).filter(func(o: GameObject) -> bool: return o != it and types.any(func(t: String) -> bool: return Query._matches(o, o, {"type": t})))
			var one := _pick(ex, engine, entry, pid, "like_back", "Return a permanent to its owner's hand?", such, true, null)
			if one != null:
				st.zones.move(one.object_id, HAND, one.owner_id)
		"WEB_TAP":
			var land: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			if land == null or land.zone != BF:
				return
			var makes := engine.could_make(land)
			var web := ex._permanents_of(engine, land.controller_id).filter(func(o: GameObject) -> bool:
				return not o.tapped and Query._matches(o, o, {"type": "land"}) and engine.could_make(o).any(func(c: Variant) -> bool: return makes.has(c)))
			_do(ex, engine, entry, source, "TAP_EACH", {"query": {"ids": web.map(func(o: GameObject) -> int: return o.object_id)}})
		"BACK_WITH_TOKEN":
			for id in entry.ctx.get("created_ids", []):
				st.ties.append({"gone": int(id), "dies": true, "by": pid, "source": entry.source_id, "ids": [int(entry.ctx.get("self_now", 0))], "to": "BATTLEFIELD"})
		"GONE_WITH_ME":
			if me != null and _here(engine, me):
				st.ties.append({"gone": me.object_id, "dies": false, "by": pid, "source": entry.source_id, "ids": (entry.ctx.get("created_ids", []) as Array).duplicate(), "to": "EXILE"})
		"TIED_MOVE":
			for id in p["ids"]:
				var o: GameObject = st.objects.get(int(id))
				if o != null and o.zone == (EX if str(p["to"]) == "BATTLEFIELD" else BF):
					st.zones.move(o.object_id, BF if str(p["to"]) == "BATTLEFIELD" else EX, o.owner_id)
		"SHIFT_BLAME":
			var came: Array = (entry.ctx.get("object_ids", [entry.ctx.get("object_id", 0)]) as Array).map(func(id: Variant) -> GameObject: return st.objects.get(int(id))).filter(func(o: Variant) -> bool:
				return o != null and o != source and _here(engine, o))
			came.sort_custom(func(a: GameObject, b: GameObject) -> bool: return engine.power_of(a) > engine.power_of(b))
			var next := _pick(ex, engine, entry, pid, "blame", "Suspect one of them instead of %s?" % ex._name_of(engine, entry.source_id), came, true, came[0] if not came.is_empty() else null)
			if next != null:
				next.suspected = not engine.has_keyword(next, "Can't become suspected")
				if me != null and _here(engine, me):
					me.suspected = false
		"ONE_LIFE_LESS":
			var lies: GameObject = st.objects.get(int(entry.ctx.get("new_id", 0)))
			if lies == null or lies.zone != GY:
				return
			var left := int((entry.ctx.get("counters", {}) as Dictionary).get(str(p["name"]), 0)) - 1
			var up: GameObject = st.zones.move(lies.object_id, BF, lies.owner_id)
			if up != null and up.zone == BF and left > 0:
				engine.add_counters(up, str(p["name"]), left)
		"TWIN_EACH":
			var pool := _bf(engine).filter(func(o: GameObject) -> bool: return Query._matches(o, me if me != null else o, p["query"]))
			pool.sort_custom(func(a: GameObject, b: GameObject) -> bool: return engine.power_of(a) > engine.power_of(b))
			var twins: Variant = _pick_many(ex, engine, entry, pid, "twin", "Choose a token to copy.", pool, 99, func(o: GameObject, got: Array) -> bool:
				return not got.any(func(g: GameObject) -> bool: return Query.called(g) == Query.called(o)))
			if twins == null:
				return
			for o in twins:
				_do(ex, engine, entry, source, "CREATE_TOKEN", {"copy_of": "ID_%d" % (o as GameObject).object_id, "count": 1})
		"COIN_SHAPE":
			var heads := st.rng.randi_range(0, 1) == 0
			var shape: Dictionary = p["heads" if heads else "tails"]
			ex._note(engine, pid, "The coin comes up %s." % ("heads" if heads else "tails"))
			_shape(ex, engine, entry, source, shape["pt"], shape["keywords"])
		"SHOW_FROM_HAND":
			var held: Array = Array(st.zones.get_zone(HAND, pid).object_ids).map(func(id: int) -> GameObject: return st.objects.get(id)).filter(func(o: GameObject) -> bool: return Query._matches(o, o, p["filter"]))
			var shown: Variant = _pick_many(ex, engine, entry, pid, "hand_shown", "Reveal which card?", held, 99, func(_o: GameObject, _got: Array) -> bool: return true)
			if shown == null:
				return
			entry.ctx["tally_" + str(p["key"])] = shown
			if not (shown as Array).is_empty():
				ex._note(engine, pid, "%s reveals %s." % [st.players[pid].name, ", ".join(PackedStringArray((shown as Array).map(func(o: GameObject) -> String: return ex._name_of(engine, o.object_id))))])
		"COPY_COUNTERED":
			var at := int(entry.targets[int(p["target"])]) % TargetingManager.STACK_ID_BASE if int(p["target"]) < entry.targets.size() else -1
			var was := st.cast_entries.get(at) as StackEntry
			if was != null and (st.stack as MagicStack).entries.all(func(e: StackEntry) -> bool: return e.stack_id != at):
				PreconEffects.copy_spell(engine, was, pid)
		"RANDOM_BACK":
			var cards: Array = entry.targets.map(func(t: Variant) -> GameObject: return st.objects.get(int(t))).filter(func(o: Variant) -> bool: return o != null and (o as GameObject).zone == GY)
			for i in range(cards.size() - 1, 0, -1):
				var j := st.rng.randi_range(0, i)
				var swap: GameObject = cards[i]
				cards[i] = cards[j]
				cards[j] = swap
			for i in cards.size():
				if i < int(p["n"]):
					st.zones.move((cards[i] as GameObject).object_id, BF, pid)
				else:
					engine.put_library_bottom((cards[i] as GameObject).object_id, (cards[i] as GameObject).owner_id)
		"RENEWAL":
			var who := int(entry.ctx.get("player_id", pid))
			var top: Zone = st.zones.get_zone(LIB, who)
			if top.object_ids.is_empty():
				engine.draw_card(who, entry.ctx.get("draw_used", []))
				return
			var seen: GameObject = st.objects.get(int(top.object_ids[0]))
			ex._note(engine, who, "%s reveals %s." % [st.players[who].name, ex._name_of(engine, seen.object_id)])
			if Query._matches(seen, seen, p["filter"]):
				st.zones.move(seen.object_id, GY, who)
			else:
				engine.draw_card(who, entry.ctx.get("draw_used", []))
		"TAKE_ACTS":
			var spell: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			if spell == null or not (spell.definition is CardDefinition) or me == null or not _here(engine, me):
				return
			var before := st.effects.size()
			_do(ex, engine, entry, source, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": [], "duration": "END_OF_TURN"})
			if st.effects.size() <= before:
				return
			for a in (spell.definition as CardDefinition).abilities:
				var ab := a as Ability
				if ab != null and not ab.unparsed and ab.kind in [&"ACTIVATED", &"MANA"]:
					var got := LayerManager.copy_ability(ab, "%s@%d" % [str(ab.ability_id), st.next_timestamp])
					got.granted = true
					(st.effects.back() as ContinuousEffect).add_abilities.append(got)
			engine.layers.forget_grants()
		"MIRROR_NEXT":
			var model := _target(engine, entry, p)
			if model != null and _here(engine, model):
				st.mirror_next = {"model": model, "turn": st.turn_number, "batch": ""}
		"NO_BLINK":
			st.no_blink_turn = st.turn_number


static func _pluck(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var tid := int(entry.targets[int(p["target"])]) if int(p["target"]) < entry.targets.size() else TargetingManager.NO_TARGET
	var seat := TargetingManager.decode_player(tid)
	var on: GameObject = st.objects.get(tid) if seat < 0 else null
	var has: Array = []
	if seat >= 0:
		for kind in ["energy", "experience", "rad", "poison"]:
			if int(st.players[seat].get(kind)) > 0:
				has.append(kind)
	elif on != null and on.zone == BF:
		has = on.counters.keys().filter(func(k: Variant) -> bool: return int(on.counters[k]) > 0)
	if has.is_empty():
		return
	var ans := ex._ask(engine, entry, pid, "pluck", "Remove which counter?", range(has.size()).map(func(i: int) -> Dictionary: return {"value": i, "label": "%s counter" % str(has[i])}), true)
	if ans.s in ["paused", "declined"]:
		return
	var pick := str(has[int(ans.value)]) if ans.s == "picked" else str(has[0])
	if seat >= 0:
		st.players[seat].set(pick, int(st.players[seat].get(pick)) - 1)
	else:
		_do(ex, engine, entry, source, "REMOVE_COUNTERS", {"each": {"ids": [on.object_id]}, "name": pick, "n": 1})


## You and defending player choose first, then both at once (CR 101.4).
static func _give_one(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, _source: GameObject) -> void:
	var st := engine.state
	var gives: Array = []
	for raw in [entry.controller_id] + ex._players_for(engine, entry, "DEFENDER"):
		var seat := int(raw)
		var cards: Array = Array(st.zones.get_zone(HAND, seat).object_ids).map(func(id: int) -> GameObject: return st.objects.get(id))
		var things := ex._permanents_of(engine, seat).filter(func(o: GameObject) -> bool: return engine.can_be_sacrificed(o))
		if cards.is_empty() and things.is_empty():
			continue
		var options: Array = cards.map(func(o: GameObject) -> Dictionary: return {"value": o.object_id, "label": "Discard %s" % ex._name_of(engine, o.object_id)})
		options.append_array(things.map(func(o: GameObject) -> Dictionary: return {"value": o.object_id, "label": "Sacrifice %s" % ex._name_of(engine, o.object_id)}))
		var ans := ex._ask(engine, entry, seat, "give_%d" % seat, "Discard a card or sacrifice a permanent.", options)
		if ans.s == "paused":
			return
		var one: GameObject = st.objects.get(int(ans.value)) if ans.s == "picked" else null
		if one == null:
			## (the bot: a land card from hand for its own trigger's sake, else its cheapest card, else its cheapest permanent)
			var from: Array = cards if not cards.is_empty() else things
			from.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(a) < _worth(b))
			one = from[0]
		gives.append([seat, one])
	for pair in gives:
		var o := pair[1] as GameObject
		if o.zone == HAND:
			engine.discard_card(int(pair[0]), o.object_id)
		else:
			st.zones.sacrifice(o.object_id)


## A permanent left the battlefield: what was tied to it goes on the stack (CR 603.7).
static func left(engine: RulesEngine, id: int, to_zone: int) -> void:
	for tie in engine.state.ties.duplicate():
		if int(tie["gone"]) != id:
			continue
		engine.state.ties.erase(tie)
		if bool(tie["dies"]) and to_zone != GY:
			continue
		var fx := AbilityEffect.new()
		fx.kind = &"TIED_MOVE"
		fx.params = {"ids": tie["ids"], "to": tie["to"]}
		engine.put_synthetic(engine.state.objects.get(int(tie["source"])), int(tie["by"]), [fx], {}, int(tie["source"]))


## "The next time one or more creatures or planeswalkers enter this turn, they enter as copies of the chosen creature.": all that one effect
## or spell brings.
static func mirrored(engine: RulesEngine, o: GameObject) -> GameObject:
	var next: Dictionary = engine.state.mirror_next
	if next.is_empty() or int(next["turn"]) != engine.state.turn_number or not (o.definition is CardDefinition):
		return null
	var line := (o.definition as CardDefinition).type_line
	if not line.contains("Creature") and not line.contains("Planeswalker"):
		return null
	var by: StackEntry = engine.state.acting.back() if not engine.state.acting.is_empty() else null
	var now := "%d:%d" % [by.stack_id, by.cursor] if by != null else "seq %d" % engine.state.next_object_id
	if str(next["batch"]) != "" and str(next["batch"]) != now:
		return null
	next["batch"] = now
	return next["model"]
