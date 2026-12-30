extends RefCounted

## Things another player does, or may do: "That player may draw a card. If they do, ...", "Each player creates a Treasure token",
## "Target opponent may sacrifice a permanent. If they don't, ...". Effect AS_PLAYERS:
##   who    whose turn it is to do it (AbilityExecutor._players_for), asked and done in turn order (CR 101.4)
##   only   a condition that player meets ("each player who controls a white creature"); but: not that one ("other than target player")
##   may    they choose whether to; prompt: the question; bot: what the bot answers
##   pay / pay_life  what they may do is pay that mana or that much life (nobody is asked who can't, CR 119.4)
##   first  "any player may": only the first one who does
##   do     what they do; then: what follows for each who did; else: for each who didn't (with first: once if nobody did)
##   check  they only did it if something moved ("may sacrifice a creature": not without one)
##   then_opp / else_opp   that part is only about your opponents ("each player may ..., then each opponent who didn't draws a card")
## An effect in those lists with as_seat is done as that player (the "you" in it is them); in the others "that player" is them.
## Preload this file, it has no class name: const SeatEffects := preload("res://engine/abilities/seat_effects.gd").


static func run(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p := fx.params
	var link := "%s_%d" % [str(p.get("link", "seat")), entry.cursor]
	if not entry.ctx.has(link):
		var who: Array = ex._players_for(engine, entry, str(p.get("who", "")))
		if p.has("but"):
			var spared: Array = ex._players_for(engine, entry, str(p["but"]))
			who = who.filter(func(w: Variant) -> bool: return not spared.has(int(w)))
		if p.has("only"):
			who = who.filter(func(w: Variant) -> bool: return engine.layers.condition_met(engine.state, LayerManager.IfRules._standing_in(source, int(w)), p["only"]))
		entry.ctx[link] = _in_turn_order(engine, who)
	var seats: Array = entry.ctx[link]
	var first := bool(p.get("first", false))
	var did: Array = []
	for s in seats:
		var pid := int(s)
		if not bool(p.get("may", false)):
			did.append(pid)
			continue
		if not _able(engine, entry, source, p.get("do", []), pid) or not _can_pay(ex, engine, entry, source, p, pid):
			continue
		var ans := ex._ask_yes_no(engine, entry, pid, "%s_%d" % [link, pid], "%s: %s" % [ex._name_of(engine, entry.source_id), str(p.get("prompt", "Do it?"))])
		if ans.s == "paused":
			return
		## (and it doesn't pay the price of its own "any player may ...")
		if bool(ans.value) if ans.s == "picked" else bool(p.get("bot", true)) and not _deadly(engine, p, pid) and not (first and pid == entry.controller_id):
			did.append(pid)
			if first:
				break
	if first:
		entry.choices[str(p.get("link", "seat")) + "_any"] = not did.is_empty()
	var add: Array = []
	for d in did:
		var list := _for_seat(p.get("do", []), int(d))
		if p.has("pay") or p.has("pay_life"):
			var lose := _life_price(ex, engine, entry, source, p, int(d))
			entry.choices["%s_did_%d" % [link, d]] = not p.has("pay") or engine.pay_now(int(d), _price(ex, engine, entry, source, p))
			if lose > 0:
				list = _for_seat([{"kind": "LOSE_LIFE", "params": {"n": lose, "who": "CONTROLLER", "as_seat": true}}], int(d))
			add.append_array(list)
			continue
		if bool(p.get("check", false)) and not list.is_empty():
			(list[0] as AbilityEffect).params["did_link"] = "%s_did_%d" % [link, d]
		else:
			entry.choices["%s_did_%d" % [link, d]] = true
		add.append_array(list)
	if first:
		if did.is_empty():
			add.append_array(_for_seat(p.get("else", []), entry.controller_id))
		seats = did
	for s2 in seats:
		var key := "%s_did_%d" % [link, int(s2)]
		var yours := int(s2) == entry.controller_id
		if not (yours and bool(p.get("then_opp", false))):
			for t in _for_seat(p.get("then", []), int(s2)):
				(t as AbilityEffect).params["if_link"] = key
				add.append(t)
		if not first and not (yours and bool(p.get("else_opp", false))):
			for e in _for_seat(p.get("else", []), int(s2)):
				(e as AbilityEffect).params["if_not_link"] = key
				add.append(e)
	entry.effects = entry.effects.slice(0, entry.cursor + 1) + add + entry.effects.slice(entry.cursor + 1)


## (the bot doesn't agree to damage that would take most of its life)
static func _deadly(engine: RulesEngine, p: Dictionary, pid: int) -> bool:
	var hurt := 0
	for fx in p.get("do", []):
		if str((fx as Dictionary)["kind"]) == "DEAL_DAMAGE" and typeof(((fx as Dictionary)["params"] as Dictionary).get("n")) in [TYPE_INT, TYPE_FLOAT]:
			hurt += int(((fx as Dictionary)["params"] as Dictionary)["n"])
	return hurt > 0 and hurt * 2 >= (engine.state.players[pid] as PlayerState).life


## The mana asked for, {X} being the X of the spell or ability ("unless any player pays {X}").
static func _price(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> ManaCost:
	var text := str(p["pay"])
	## ("any other player may pay that spell's mana cost": with the X chosen for it, CR 202.3e)
	if text == "SPELL_COST":
		var spell: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
		if spell == null or not (spell.definition is CardDefinition):
			return ManaCost.parse("{0}")
		text = (spell.definition as CardDefinition).mana_cost.replace("{X}", "{%d}" % spell.x_paid)
		return ManaCost.parse(text if text != "" else "{0}")
	return ManaCost.parse(text.replace("{X}", "{%d}" % ex._value(engine, entry, source, {"expr": "X"})) if text.contains("{X}") else text)


static func _can_pay(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, pid: int) -> bool:
	if p.has("pay") and not engine.can_afford(pid, _price(ex, engine, entry, source, p)):
		return false
	return not p.has("pay_life") or (engine.state.players[pid] as PlayerState).can_pay(_life_price(ex, engine, entry, source, p, pid))


## (HALF_UP: half their life, rounded up)
static func _life_price(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, pid: int) -> int:
	if str(p.get("pay_life", "")) == "HALF_UP":
		return ceili((engine.state.players[pid] as PlayerState).life / 2.0)
	return int(ex._value(engine, entry, source, p.get("pay_life", 0)))


## One effect done as a player (as_player) or about one (about_player).
static func one(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var bare := AbilityEffect.new()
	bare.kind = fx.kind
	bare.params = fx.params.duplicate()
	bare.params.erase("as_player")
	bare.params.erase("about_player")
	## (what is repeated is still theirs: DiceEffects.REPEAT)
	if str(fx.kind) == "REPEAT":
		bare.params["whose"] = {"as_player": fx.params["as_player"]} if fx.params.has("as_player") else {"about_player": fx.params["about_player"]}
	var owner := entry.controller_id
	var was := [entry.ctx.get("player_id"), entry.ctx.get("defender")]
	var outer := not entry.ctx.has("seat_owner")
	if outer:
		entry.ctx["seat_owner"] = owner
	if fx.params.has("as_player"):
		entry.controller_id = int(fx.params["as_player"])
		entry.ctx["as_seat"] = true
	else:
		entry.ctx["player_id"] = int(fx.params["about_player"])
		entry.ctx["defender"] = int(fx.params["about_player"])
	ex._apply(engine, entry, source, bare)
	entry.controller_id = owner
	entry.ctx.erase("as_seat")
	if outer:
		entry.ctx.erase("seat_owner")
	for i in 2:
		var k: String = ["player_id", "defender"][i]
		if was[i] == null:
			entry.ctx.erase(k)
		else:
			entry.ctx[k] = was[i]


## An amount counted as that player would ("the number of cards in their hand").
static func amount(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, raw: Variant, pid: int) -> int:
	if not raw is Dictionary:
		return int(raw)
	var n: Dictionary = (raw as Dictionary).duplicate(true)
	_yours(n, pid)
	_own_numbers(n, pid)
	var owner := entry.controller_id
	var had := entry.ctx.has("as_seat")
	entry.controller_id = pid
	entry.ctx["as_seat"] = true
	var got := ex._value(engine, entry, source, n)
	entry.controller_id = owner
	if not had:
		entry.ctx.erase("as_seat")
	return got


static func _for_seat(list: Array, pid: int) -> Array:
	var out: Array = []
	for raw in list:
		var d: Dictionary = raw
		var fx := AbilityEffect.new()
		fx.kind = StringName(str(d.get("kind", "")))
		fx.params = (d.get("params", {}) as Dictionary).duplicate(true)
		if bool(fx.params.get("as_seat", false)):
			fx.params.erase("as_seat")
			_yours(fx.params, pid)
			fx.params["as_player"] = pid
		else:
			fx.params["about_player"] = pid
		_own_numbers(fx.params, pid)
		out.append(fx)
	return out


## An X worked out once is worked out once for each player ("mills X cards, where X is the number of cards in their hand").
static func _own_numbers(v: Variant, pid: int) -> void:
	if v is Dictionary:
		if (v as Dictionary).has("memo"):
			(v as Dictionary)["memo"] = "%s_p%d" % [str((v as Dictionary)["memo"]), pid]
		for k in v:
			_own_numbers(v[k], pid)
	elif v is Array:
		for x in v:
			_own_numbers(x, pid)


## "a creature you control" in a query is one that player controls, and "your hand" theirs (a query's "you" is otherwise the source's
## controller).
static func _yours(v: Variant, pid: int) -> void:
	## (an amount told from the ability's own player's side stays theirs: "each player sacrifices a land for each card in your hand")
	if v is Dictionary and str((v as Dictionary).get("expr", "")) == "CASTER":
		return
	if v is Dictionary:
		if str((v as Dictionary).get("controller", "")) == "SOURCE_CONTROLLER":
			(v as Dictionary).erase("controller")
			(v as Dictionary)["controller_id"] = pid
		if (v as Dictionary).has("zone") and not (v as Dictionary).has("owners"):
			(v as Dictionary)["owner_id"] = pid
		for k in v:
			_yours(v[k], pid)
	elif v is Array:
		for x in v:
			_yours(x, pid)


static func _in_turn_order(engine: RulesEngine, pids: Array) -> Array:
	var n := engine.state.players.size()
	var out: Array = pids.duplicate()
	out.sort_custom(func(a, b) -> bool: return posmod(int(a) - engine.state.active_player_id, n) < posmod(int(b) - engine.state.active_player_id, n))
	return out


## Nobody is asked to discard or sacrifice what they don't have.
static func _able(engine: RulesEngine, entry: StackEntry, source: GameObject, list: Array, pid: int) -> bool:
	if list.is_empty():
		return true
	var d: Dictionary = list[0]
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	match str(d.get("kind", "")):
		"DISCARD", "PUT_FROM_HAND":
			return hand != null and not hand.object_ids.is_empty()
		## (one of several things: at least one of them has to be possible)
		"PICK_ONE":
			var link := str((d["params"] as Dictionary).get("link", ""))
			for i in ((d["params"] as Dictionary).get("options", []) as Array).size():
				var part: Array = []
				for o in list.slice(1):
					var gate: Dictionary = ((o as Dictionary)["params"] as Dictionary).get("if_picked", {})
					if str(gate.get("link", "")) == link and int(gate.get("is", -1)) == i:
						part.append(o)
				if _able(engine, entry, source, part, pid):
					return true
			return false
		"SACRIFICE":
			var q: Dictionary = ((d.get("params", {}) as Dictionary).get("query", {}) as Dictionary).duplicate(true)
			_yours(q, pid)
			var ref: GameObject = source if source != null else engine.state.objects.get(entry.source_id)
			var need: Variant = (d.get("params", {}) as Dictionary).get("n", 1)
			var have := 0
			for oid in (engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) as Zone).object_ids:
				var o: GameObject = engine.state.objects.get(oid)
				if o != null and o.controller_id == pid and Query._matches(o, ref, q):
					have += 1
			return have >= (1 if need is Dictionary else maxi(1, int(need)))
	return true
