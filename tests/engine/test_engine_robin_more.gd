@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, second part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Wreck Hunter", "Sivriss, Nightmare Speaker", "Geth, Lord of the Vault", "Reincarnation", "Avatar Destiny", "Dyadrine, Synthesis Amalgam", "Turnabout", "Human Torch",
	"Blitzball Stadium", "Flaming Gambit", "Sovereign Okinec Ahau", "Death's Oasis", "Primal Prayers", "Graceful Takedown", "Abstruse Appropriation",
	"Gut, True Soul Zealot", "Toralf, God of Fury", "Explosion of Riches", "Azor's Gateway", "Jeska, Thrice Reborn", "Vault 21: House Gambit", "Lost Isle Calling",
	"Spider-Man 2099", "Boros Strike-Captain", "Lulu, Loyal Hollyphant", "This Is How It Ends", "Grim Reaper, Lethal Legionnaire", "Shadows' Verdict", "Aven Courier",
	"Eon Frolicker", "Moratorium Stone"]
const BODIES := [
	"Serra Angel", "Hill Giant", "Grizzly Bears", "Colossal Dreadmaw", "Island", "Shock", "Wastes", "Llanowar Elves", "Lightning Bolt", "Mountain", "Opt",
	"Faithless Looting", "Forest", "Plains", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_robin_more"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)
	for n in BODIES:
		assert_true(db.definition_for(n) != null, n)


func _game(library_card: String = "Island") -> RulesEngine:
	var e := Play.new_game(db, library_card)
	e.cards = db
	for land in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
		Play.lands(e, db, 0, land, 4)
		Play.lands(e, db, 1, land, 4)
	return e


func _quiet(e: RulesEngine) -> void:
	e.process_zone_events()
	(e.state.stack as MagicStack).entries.clear()


func _next_turn(e: RulesEngine, step: int, answer: Callable = Callable()) -> void:
	if e.state.step == EngineEnums.Step.UPKEEP:
		Play.to_step(e, EngineEnums.Step.DRAW, answer)
	Play.to_step(e, EngineEnums.Step.UPKEEP, answer)
	if step != EngineEnums.Step.UPKEEP:
		Play.to_step(e, step, answer)


func _cast(e: RulesEngine, card: String, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> void:
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, card), targets, extra)
	assert_true(r.ok, "%s: %s" % [card, r.error])
	Play.resolve(e, answer)
	e.sba.check(e)


## The rival casts something in your turn.
func _they_cast(e: RulesEngine, card: String, targets: Array = [], answer: Callable = Callable()) -> void:
	e.priority.give(e.state, 1)
	var r := Play.cast(e, 1, Play.put(e, db, 1, HAND, card), targets)
	assert_true(r.ok, "%s: %s" % [card, r.error])
	Play.resolve(e, answer)
	e.sba.check(e)
	e.priority.give(e.state, 0)


func _use(e: RulesEngine, o: GameObject, index: int, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> void:
	var r := Play.activate(e, 0, o, Play.ability(o, &"ACTIVATED", index), targets, extra)
	assert_true(r.ok, r.error)
	Play.resolve(e, answer)
	e.sba.check(e)


func _crew(e: RulesEngine, o: GameObject) -> void:
	for act in e.kw.special_actions(0):
		var ga := act as GameAction
		if ga.object_id == o.object_id and str(ga.extra.get("special", "")) == "crew":
			var r := e.submit(ga)
			assert_true(r.ok, r.error)
			Play.resolve(e)
			return
	assert_true(false, "nothing to crew with")


func _plus(o: GameObject) -> int:
	return int(o.counters.get("+1/+1", 0))


func _pt(e: RulesEngine, o: GameObject) -> Array:
	return [e.power_of(o), e.toughness_of(o)]


## How many of these cards are on the battlefield for that player.
func _have(e: RulesEngine, pid: int, names: Array) -> Array:
	return names.map(func(n: String) -> int: return Play.count_in(e, BF, pid, n))


## Answers a choice with the first option that has one of these words in it.
func _say(words: Array) -> Callable:
	return func(d: PlayerDecision) -> Variant:
		for w in words:
			for i in d.candidates.size():
				var c: Variant = d.candidates[i]
				var told := str((d.info.get(str(c), {}) as Dictionary).get("label", c))
				if told.contains(str(w)):
					return (c as Dictionary).get("value", c) if c is Dictionary else c
		return null


## These cards on top of that library, the first one on the very top.
func _stack(e: RulesEngine, pid: int, names: Array) -> void:
	for i in range(names.size() - 1, -1, -1):
		var o := Play.put(e, db, pid, LIBRARY, str(names[i]))
		var ids: Array[int] = e.state.zones.get_zone(LIBRARY, pid).object_ids
		ids.erase(o.object_id)
		ids.insert(0, o.object_id)


func _in(e: RulesEngine, zone: int, pid: int, names: Array) -> Array:
	return names.map(func(n: String) -> int: return Play.count_in(e, zone, pid, n))


func _tapped(e: RulesEngine) -> int:
	return e.state.zones.get_zone(BF, 0).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == 0 and (e.state.objects[id] as GameObject).tapped).size()


func _token(e: RulesEngine, pid: int) -> GameObject:
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var o: GameObject = e.state.objects[int(id)]
		if o.is_token and o.controller_id == pid:
			return o
	return null


## Blocks as given ({attacker: blocker or blockers}); true when the engine allows it.
func _block(e: RulesEngine, blocks: Dictionary) -> bool:
	Play.to_step(e, EngineEnums.Step.DECLARE_BLOCKERS)
	if int(e.state.awaiting.get("player_id", -1)) == e.state.active_player_id:
		e.submit(Fixtures.pass_priority(e.state.active_player_id))
	var by := {}
	for k in blocks:
		var who: Array = blocks[k] if blocks[k] is Array else [blocks[k]]
		by[(k as GameObject).object_id] = who.map(func(o: GameObject) -> int: return o.object_id)
	var b := GameAction.new()
	b.kind = GameAction.Kind.DECLARE_BLOCKERS
	b.player_id = 1 - e.state.active_player_id
	b.extra = {blockers = by}
	return e.submit(b).ok


## Something a card in hand can do beside being cast (suspend ...).
func _special(e: RulesEngine, o: GameObject, what: String) -> void:
	for act in e.kw.special_actions(0):
		var ga := act as GameAction
		if ga.object_id == o.object_id and str(ga.extra.get("special", "")) == what:
			var r := e.submit(ga)
			assert_true(r.ok, r.error)
			Play.resolve(e)
			return
	assert_true(false, "no " + what)


## The spell of theirs on top of the stack, left there for you to answer.
func _they_start(e: RulesEngine, card: String, targets: Array = []) -> int:
	e.priority.give(e.state, 1)
	var r := Play.cast(e, 1, Play.put(e, db, 1, HAND, card), targets)
	assert_true(r.ok, "%s: %s" % [card, r.error])
	e.priority.give(e.state, 0)
	return ((e.state.stack as MagicStack).entries[-1] as StackEntry).stack_id


## Casts a card face down and lets it land; the permanent.
func _face_down(e: RulesEngine, card: String, mode: String = "disguise") -> GameObject:
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, card), [], {"mode": mode})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	return Play.on_battlefield(e, 0, card)


## Something a permanent can do besides its abilities (turn face up, unlock ...); the answers go to what that triggers.
func _act(e: RulesEngine, o: GameObject, what: String, answer: Callable = Callable()) -> void:
	for act in e.kw.special_actions(0):
		var ga := act as GameAction
		if ga.object_id == o.object_id and str(ga.extra.get("special", "")) == what:
			var r := e.submit(ga)
			assert_true(r.ok, r.error)
			Play.resolve(e, answer)
			e.sba.check(e)
			return
	assert_true(false, "no " + what)


func _tap_for(e: RulesEngine, o: GameObject, index: int = 0, extra: Dictionary = {}) -> void:
	var a := GameAction.new()
	a.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	a.player_id = 0
	a.object_id = o.object_id
	a.ability_id = Play.ability(o, &"MANA", index).ability_id
	a.extra = extra
	var r := e.submit(a)
	assert_true(r.ok, r.error)
	Play.resolve(e)


func _pool(e: RulesEngine) -> Array:
	var p: Variant = e.mana.pool(0)
	return [p.w, p.u, p.b, p.r, p.g, p.colorless]


func _is(o: GameObject, q: Dictionary) -> bool:
	return Query._matches(o, o, q)


## (a named check that fails says what it got, too)
func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> void:
	super(actual, expected, msg if msg == "" else "%s: expected %s, got %s" % [msg, str(expected), str(actual)])


# --- Cards -------------------------------------------------------------------------------------------------------------

func _me(e: RulesEngine) -> PlayerState:
	return e.state.players[0]


func _them(e: RulesEngine) -> PlayerState:
	return e.state.players[1]


## You cast something while the rival is the one to act.
func _meanwhile(e: RulesEngine, card: String, targets: Array = [], extra: Dictionary = {}) -> void:
	e.priority.give(e.state, 0)
	_cast(e, card, targets, extra)


func _level(e: RulesEngine, card: String, loyalty: int = 9) -> GameObject:
	var o := Play.put(e, db, 0, BF, card)
	o.counters["loyalty"] = loyalty
	return o


func _aim_at(ids: Array) -> Callable:
	return func(d: PlayerDecision) -> Variant:
		for id in ids:
			if id in d.candidates:
				return id
		return null


func test_wreck_hunter_counts_their_yard() -> void:
	var e := _game()
	Play.put(e, db, 1, GRAVEYARD, "Serra Angel")
	var gone := [Play.put(e, db, 1, BF, "Hill Giant"), Play.put(e, db, 1, BF, "Grizzly Bears")]
	_quiet(e)
	for o in gone:
		e.destroy_permanent(o)
	e.sba.check(e)
	e.interactive_seats = [0]
	_cast(e, "Wreck Hunter", [], {}, _aim_at([FACE]))
	assert_eq(Play.tokens(e, 0), 2)


func test_sivriss() -> void:
	for pays in [true, false]:
		var e := _game()
		var snake := Play.put(e, db, 0, BF, "Sivriss, Nightmare Speaker")
		Play.put(e, db, 0, BF, "Grizzly Bears")
		_quiet(e)
		_stack(e, 0, ["Serra Angel"])
		e.interactive_seats = [1]
		_use(e, snake, 0, [], {}, func(_d: PlayerDecision) -> Variant: return pays)
		assert_eq([Play.life(e, 1), _in(e, HAND, 0, ["Serra Angel"]), _in(e, GRAVEYARD, 0, ["Serra Angel"])], [37, [0], [1]] if pays else [40, [1], [0]], "pays: %s" % pays)


func test_geth() -> void:
	var e := _game()
	var lord := Play.put(e, db, 0, BF, "Geth, Lord of the Vault")
	_quiet(e)
	var there := Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	var left: int = e.state.zones.get_zone(LIBRARY, 1).object_ids.size()
	assert_false(Play.activate(e, 0, lord, Play.ability(lord, &"ACTIVATED", 0), [there.object_id], {"x": 3}).ok, "X must be its mana value")
	e = _game()
	lord = Play.put(e, db, 0, BF, "Geth, Lord of the Vault")
	_quiet(e)
	there = Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	_use(e, lord, 0, [there.object_id], {"x": 4})
	var mine := Play.on_battlefield(e, 0, "Hill Giant")
	assert_true(mine != null and mine.tapped)
	assert_eq(e.state.zones.get_zone(LIBRARY, 1).object_ids.size(), left - 4)


func test_reincarnation() -> void:
	var e := _game()
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	Play.put(e, db, 1, GRAVEYARD, "Colossal Dreadmaw")
	_cast(e, "Reincarnation", [foe.object_id])
	e.destroy_permanent(foe)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq(_have(e, 1, ["Hill Giant", "Colossal Dreadmaw"]).max(), 1, "one creature card came back to them")
	assert_eq(_have(e, 0, ["Hill Giant", "Colossal Dreadmaw"]), [0, 0])


func test_avatar_destiny() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_cast(e, "Avatar Destiny", [bear.object_id])
	assert_eq([_pt(e, bear), e.layers.has_subtype(e.state, bear, "Avatar")], [[3, 3], true])
	_stack(e, 0, ["Island", "Serra Angel", "Shock", "Colossal Dreadmaw"])
	e.destroy_permanent(bear)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq([_in(e, HAND, 0, ["Avatar Destiny"]), _have(e, 0, ["Serra Angel", "Colossal Dreadmaw"]), _in(e, GRAVEYARD, 0, ["Shock", "Island"])], [[1], [1, 0], [1, 1]])


func test_dyadrine() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Dyadrine, Synthesis Amalgam", [], {"x": 2})
	var bot := Play.on_battlefield(e, 0, "Dyadrine, Synthesis Amalgam")
	assert_eq(_plus(bot), 4, "all the mana spent")
	bot.summoned_this_turn = false
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	bear.counters["+1/+1"] = 1
	var held := Play.hand(e, 0)
	assert_eq(Play.combat(e, [bot], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([_plus(bot), _plus(bear), Play.hand(e, 0), Play.tokens(e, 0)], [3, 0, held + 1, 1])


func test_turnabout() -> void:
	var e := _game()
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	var seen := []
	_cast(e, "Turnabout", [FACE], {}, func(d: PlayerDecision) -> Variant:
		seen.append([d.prompt, d.candidates, d.info])
		for c in d.candidates:
			var told := (str((d.info.get(str(c), {}) as Dictionary).get("label", "")) + str(c)).to_lower()
			if told.contains("creature"):
				return (c as Dictionary).get("value", c) if c is Dictionary else c
		return null)
	assert_true(foe.tapped, str(seen).left(400))


func test_human_torch() -> void:
	var e := _game()
	var hero := Play.put(e, db, 0, BF, "Human Torch")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	assert_eq(Play.combat(e, [hero], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_true(e.has_keyword(hero, "Flying") and e.has_keyword(hero, "Double strike"))
	var p: int = e.power_of(hero)
	Play.to_step(e, EngineEnums.Step.END_COMBAT)
	assert_eq(Play.life(e, 1), 38 - 2 * p, "no other opponent to burn")


func test_blitzball_stadium() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Blitzball Stadium", [], {"x": 2})
	assert_eq([_plus(a), _plus(b)], [1, 1])
	a.counters["charge"] = 2
	_use(e, Play.on_battlefield(e, 0, "Blitzball Stadium"), 0, [a.object_id])
	var held := Play.hand(e, 0)
	var wall := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	assert_eq(Play.combat(e, [a], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_false(e._can_block(wall.object_id, 1) and _block(e, {a: wall}), "it can't be blocked")
	Play.to_step(e, EngineEnums.Step.END_COMBAT)
	assert_eq([Play.life(e, 1), Play.hand(e, 0)], [37, held + 2], "two kinds of counters")


func test_flaming_gambit() -> void:
	for away in [true, false]:
		var e := _game()
		var foe := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
		_quiet(e)
		e.interactive_seats = [1]
		_cast(e, "Flaming Gambit", [FACE], {"x": 3}, func(d: PlayerDecision) -> Variant: return foe.object_id if away and foe.object_id in d.candidates else false)
		assert_eq([Play.life(e, 1), foe.damage_marked], [40, 3] if away else [37, 0], "onto the creature: %s" % away)


func test_okinec_ahau() -> void:
	var e := _game()
	var king := Play.put(e, db, 0, BF, "Sovereign Okinec Ahau")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	bear.counters["+1/+1"] = 2
	_quiet(e)
	assert_eq(Play.combat(e, [king], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([_plus(bear), _plus(giant)], [4, 0])


func test_deaths_oasis() -> void:
	var e := _game()
	var oasis := Play.put(e, db, 0, BF, "Death's Oasis")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	_quiet(e)
	_stack(e, 0, ["Serra Angel", "Grizzly Bears"])
	e.destroy_permanent(giant)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq([_in(e, HAND, 0, ["Grizzly Bears", "Serra Angel", "Hill Giant"]), _in(e, GRAVEYARD, 0, ["Serra Angel"])], [[1, 0, 0], [1]])
	_use(e, oasis, 0)
	assert_eq(Play.life(e, 0), 46)


func test_primal_prayers() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Primal Prayers")
	assert_eq(_me(e).energy, 2)
	var bear := Play.put(e, db, 0, HAND, "Grizzly Bears")
	var giant := Play.put(e, db, 0, HAND, "Hill Giant")
	var ways := func(o: GameObject) -> Array: return e.kw.affordable_options(0, o).filter(func(x: Dictionary) -> bool: return str((x.get("extra", {}) as Dictionary).get("mode", "")) != "")
	assert_eq([(ways.call(bear) as Array).size(), (ways.call(giant) as Array).size()], [1, 0], "mana value 3 or less")
	var free := _tapped(e)
	assert_true(Play.cast(e, 0, bear, [], (ways.call(bear) as Array)[0]["extra"]).ok)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _me(e).energy, _tapped(e)], [[1], 1, free])


func test_graceful_takedown() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	var foe := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Avatar Destiny", [a.object_id])
	_cast(e, "Graceful Takedown", [foe.object_id, b.object_id, a.object_id])
	assert_eq([foe.damage_marked, a.damage_marked, b.damage_marked], [5, 0, 0])


func test_abstruse_appropriation() -> void:
	var e := _game()
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	Play.lands(e, db, 0, "Wastes", 4)
	_quiet(e)
	_cast(e, "Abstruse Appropriation", [foe.object_id])
	var card: GameObject = null
	for id in e.state.zones.get_zone(EXILE, 1).object_ids:
		card = e.state.objects[int(id)]
	assert_true(card != null and Query.called(card) == "Hill Giant")
	if card == null:
		return
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var o: GameObject = e.state.objects[int(id)]
		if o.controller_id == 0 and Query.called(o) != "Wastes" and e.mana_maker(o):
			o.tapped = true
	var r := Play.cast(e, 0, card)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Hill Giant"]), [1], "the red mana came from Wastes")


func test_gut() -> void:
	var e := _game()
	var goblin := Play.put(e, db, 0, BF, "Gut, True Soul Zealot")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [goblin], {}, EngineEnums.Step.END_COMBAT), "")
	assert_eq([Play.life(e, 1), _have(e, 0, ["Grizzly Bears"]), Play.tokens(e, 0)], [34, [0], 1])


func test_toralf() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Toralf, God of Fury")
	var small := Play.put(e, db, 1, BF, "Llanowar Elves")
	_quiet(e)
	e.interactive_seats = [0]
	var offered := []
	_cast(e, "Lightning Bolt", [small.object_id], {}, func(d: PlayerDecision) -> Variant:
		offered.append(small.object_id in d.candidates)
		return FACE if FACE in d.candidates else null)
	assert_eq([Play.life(e, 1), offered.has(true)], [38, false], "2 too many, and not at the Elves again")


func test_explosion_of_riches() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Mountain", 4)
	_quiet(e)
	e.interactive_seats = [0, 1]
	var held := [Play.hand(e, 0), Play.hand(e, 1)]
	_cast(e, "Explosion of Riches", [], {}, func(d: PlayerDecision) -> Variant: return d.player_id == 0)
	assert_eq([Play.hand(e, 0) - held[0], Play.hand(e, 1) - held[1], Play.life(e, 1)], [1, 0, 35], "you drew, they'd rather not")


func test_azors_gateway() -> void:
	var e := _game()
	var gate := Play.put(e, db, 0, BF, "Azor's Gateway")
	_quiet(e)
	for card in ["Shock", "Grizzly Bears", "Hill Giant", "Serra Angel"]:
		Play.put(e, db, 0, EXILE, card).marks["exiled_with"] = gate.object_id
	Play.put(e, db, 0, HAND, "Colossal Dreadmaw")
	e.interactive_seats = [0]
	_use(e, gate, 0, [], {}, _say(["Colossal Dreadmaw"]))
	assert_eq([Play.life(e, 0), gate.tapped, Query.called(gate)], [45, false, "Sanctum of the Sun"])


func test_jeska() -> void:
	var e := _game()
	var jeska := _level(e, "Jeska, Thrice Reborn", 3)
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_use(e, jeska, 0, [giant.object_id])
	assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.END_COMBAT), "")
	assert_eq(Play.life(e, 1), 31)
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.END_COMBAT), "")
	assert_eq(Play.life(e, 1), 28, "only until your next turn")


func test_vault_21() -> void:
	var e := _game()
	var saga := Play.put(e, db, 0, BF, "Vault 21: House Gambit")
	_quiet(e)
	for card in ["Shock", "Lightning Bolt", "Hill Giant", "Colossal Dreadmaw", "Island"]:
		Play.put(e, db, 0, HAND, card)
	saga.counters["lore"] = 2
	e.triggers.add_lore(e, saga, 1)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 2, "the two cards worth 1")


func test_lost_isle_calling() -> void:
	for n in [3, 7]:
		var e := _game()
		var isle := Play.put(e, db, 0, BF, "Lost Isle Calling")
		_quiet(e)
		_cast(e, "Opt")
		assert_eq(int(isle.counters.get("verse", 0)), 1)
		isle.counters["verse"] = n
		var held := Play.hand(e, 0)
		_use(e, isle, 0)
		assert_eq(Play.hand(e, 0), held + n)
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		assert_eq(e.state.active_player_id, 0 if n == 7 else 1, "%d counters" % n)


func test_spider_man_2099() -> void:
	var e := _game()
	var hero := Play.put(e, db, 0, BF, "Spider-Man 2099")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 40)
	e = _game()
	hero = Play.put(e, db, 0, BF, "Spider-Man 2099")
	_quiet(e)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, GRAVEYARD, "Faithless Looting"), [], {"mode": "flashback"}).ok)
	Play.resolve(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 40 - e.power_of(hero))


func test_boros_strike_captain() -> void:
	var e := _game()
	var cap := Play.put(e, db, 0, BF, "Boros Strike-Captain")
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_stack(e, 0, ["Shock"])
	assert_eq(Play.combat(e, [cap, a, b]), "")
	var card: GameObject = null
	for id in e.state.zones.get_zone(EXILE, 0).object_ids:
		card = e.state.objects[int(id)]
	assert_true(card != null and not e.kw.affordable_options(0, card).is_empty(), "this turn you attacked with three")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(card != null and e.kw.affordable_options(0, card).is_empty(), "not before you attack again")


func test_lulu() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Lulu, Loyal Hollyphant")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	giant.tapped = true
	e.destroy_permanent(bear)
	e.sba.check(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_plus(giant), giant.tapped], [1, false])


func test_this_is_how_it_ends() -> void:
	for life in [true, false]:
		var e := _game()
		var foe := Play.put(e, db, 1, BF, "Hill Giant")
		Play.put(e, db, 1, BF, "Grizzly Bears")
		_quiet(e)
		e.interactive_seats = [1]
		_cast(e, "This Is How It Ends", [foe.object_id], {}, _say(["lose 5 life"] if life else ["shuffle another", "Grizzly Bears"]))
		assert_eq([_have(e, 1, ["Hill Giant", "Grizzly Bears"]), Play.life(e, 1)], [[0, 1], 35] if life else [[0, 0], 40])


func test_grim_reaper() -> void:
	var e := _game()
	var reaper := Play.put(e, db, 0, BF, "Grim Reaper, Lethal Legionnaire")
	_quiet(e)
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	assert_eq(Play.combat(e, [reaper], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	var angel := Play.on_battlefield(e, 0, "Serra Angel")
	assert_true(angel != null and angel.tapped and int(angel.counters.get("finality", 0)) == 1)
	var p: int = e.power_of(reaper)
	Play.to_step(e, EngineEnums.Step.END_COMBAT)
	assert_eq(Play.life(e, 1), 36 - p)


func test_shadows_verdict() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, GRAVEYARD, "Llanowar Elves")
	Play.put(e, db, 1, GRAVEYARD, "Shock")
	_quiet(e)
	_cast(e, "Shadows' Verdict")
	assert_eq([_in(e, EXILE, 0, ["Grizzly Bears"]), _have(e, 1, ["Hill Giant"]), _in(e, GRAVEYARD, 1, ["Llanowar Elves", "Shock"])], [[1], [1], [0, 1]])


func test_aven_courier() -> void:
	var e := _game()
	var bird := Play.put(e, db, 0, BF, "Aven Courier")
	var a := Play.put(e, db, 0, BF, "Hill Giant")
	a.counters["+1/+1"] = 1
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [bird], {}, EngineEnums.Step.DECLARE_ATTACKERS, _aim_at([bird.object_id])), "")
	assert_eq([_plus(bird), _plus(a)], [1, 1])


func test_eon_frolicker() -> void:
	var e := _game()
	_level(e, "Jeska, Thrice Reborn", 3)
	_quiet(e)
	_cast(e, "Eon Frolicker", [], {}, _aim_at([FACE]))
	e.priority.give(e.state, 1)
	assert_false(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Shock"), [ME]).ok, "protected from them")
	e = _game()
	_quiet(e)
	_cast(e, "Eon Frolicker", [], {}, _aim_at([FACE]))
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.state.active_player_id, 1)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.state.active_player_id, 1, "their extra turn")


func test_moratorium_stone() -> void:
	var e := _game()
	var stone := Play.put(e, db, 0, BF, "Moratorium Stone")
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 1, GRAVEYARD, "Shock")
	var card := Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	_quiet(e)
	_use(e, stone, 1, [card.object_id])
	assert_eq([_have(e, 1, ["Hill Giant"]), _in(e, GRAVEYARD, 0, ["Hill Giant"]), _in(e, GRAVEYARD, 1, ["Hill Giant", "Shock"])], [[0], [0], [0, 1]])
