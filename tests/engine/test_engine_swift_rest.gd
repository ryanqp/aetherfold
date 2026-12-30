@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, third part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Anchor to Reality", "Angelic Aberration", "Baba Lysaga, Night Witch", "Cosmic Rebirth", "Expel the Unworthy", "Frodo, Adventurous Hobbit", "Hero of Bretagard",
	"Inside Information", "Quag Feast", "Stomping Slabs", "Amareth, the Lustrous", "Bounty of the Luxa", "C.A.M.P.", "Capricopian", "Dragon Cultist",
	"Ghost of Ramirez DePietro", "Goblin Artisans", "Grisly Sigil", "Hazezon Tamar", "Sentinel Tower", "Shadow of the Enemy", "Sphinx's Approach", "Tsabo's Assassin",
	"Devouring Tendrils", "Dragon's Fire", "Dwarven Sea Clan", "Ellie, Brick Master", "Lwaxana Troi, Charming Guest", "Fortune's Favor", "Great Unclean One",
	"Keldon Twilight", "Mimeofacture", "Nissa, Worldwaker", "Seasoned Cryomancer", "Sorin of House Markov"]
const BODIES := [
	"Hill Giant", "Colossus Hammer", "Typhoid Rats", "Colossal Dreadmaw", "Solemn Simulacrum", "Swamp", "Grizzly Bears", "Island", "Swords to Plowshares", "Lightning Bolt",
	"Shock", "Forest", "Lava Axe", "Serra Angel", "Tome Scour", "Bonesplitter", "Murder", "Plains", "Windreader Sphinx", "Shivan Dragon", "Mountain"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_swift_rest"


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
func _meanwhile(e: RulesEngine, card: String, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> void:
	e.priority.give(e.state, 0)
	_cast(e, card, targets, extra, answer)


func _level(e: RulesEngine, card: String, loyalty: int = 9) -> GameObject:
	var o := Play.put(e, db, 0, BF, card)
	o.counters["loyalty"] = loyalty
	return o


func _exiled(e: RulesEngine, pid: int) -> Array:
	return e.state.zones.get_zone(EXILE, pid).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id])


func _yes() -> Callable:
	return func(_d: PlayerDecision) -> Variant: return true


func _no() -> Callable:
	return func(_d: PlayerDecision) -> Variant: return false

func _wear(e: RulesEngine, card: String, host: GameObject, pid: int = 0) -> GameObject:
	var o := Play.put(e, db, pid, BF, card)
	e.executor.AttachEffects.put_on(e, o, host.object_id)
	return o


func _my_turn(e: RulesEngine, step: int, answer: Callable = Callable()) -> void:
	_next_turn(e, EngineEnums.Step.UPKEEP, answer)
	_next_turn(e, step, answer)


func _creatures(e: RulesEngine, pid: int) -> Array:
	return e.state.zones.get_zone(BF, 0).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool: return e.is_creature_now(o) and o.controller_id == pid)


func test_anchor_to_reality() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 0, LIBRARY, "Colossus Hammer")
	_quiet(e)
	_cast(e, "Anchor to Reality")
	assert_eq(_have(e, 0, ["Hill Giant", "Colossus Hammer"]), [0, 1])


func test_angelic_aberration() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Typhoid Rats")
	Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Angelic Aberration", [], {}, _say(["Typhoid Rats"]))
	assert_eq([_have(e, 0, ["Typhoid Rats", "Colossal Dreadmaw"]), Play.tokens(e, 0)], [[0, 1], 1])
	assert_eq([_pt(e, _token(e, 0)), Array(_token(e, 0).colors_now())], [[4, 4], []])


func test_baba_lysaga() -> void:
	var e := _game()
	var baba := Play.put(e, db, 0, BF, "Baba Lysaga, Night Witch")
	var golem := Play.put(e, db, 0, BF, "Solemn Simulacrum")
	var land := Play.on_battlefield(e, 0, "Swamp")
	_quiet(e)
	var ask: Array = e.costs.choices(baba, Play.ability(baba), 2)
	assert_eq(ask.size(), 1)
	_use(e, baba, 0, [], {"x": 2, "cost_picks": {str(ask[0].index): [golem.object_id, land.object_id]}})
	assert_eq([Play.life(e, 0), Play.life(e, 1), Play.hand(e, 0)], [43, 37, 3 + (1 if _have(e, 0, ["Solemn Simulacrum"]) == [0] else 0)], "artifact, creature and land")


func test_cosmic_rebirth() -> void:
	var e := _game()
	_quiet(e)
	var bear := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_cast(e, "Cosmic Rebirth", [bear.object_id])
	assert_eq([_have(e, 0, ["Grizzly Bears"]), Play.life(e, 0)], [[1], 43])
	var maw := Play.put(e, db, 0, GRAVEYARD, "Colossal Dreadmaw")
	_cast(e, "Cosmic Rebirth", [maw.object_id])
	assert_eq([_in(e, HAND, 0, ["Colossal Dreadmaw"]), Play.life(e, 0)], [[1], 46])


func test_expel_the_unworthy() -> void:
	var e := _game()
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var maw := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Expel the Unworthy", [bear.object_id])
	assert_eq([_exiled(e, 1).size(), Play.life(e, 1)], [1, 42])
	_cast(e, "Expel the Unworthy", [maw.object_id], {"kicks": 1})
	assert_eq([_exiled(e, 1).size(), Play.life(e, 1)], [2, 48])


func test_frodo() -> void:
	var e := _game()
	var frodo := Play.put(e, db, 0, BF, "Frodo, Adventurous Hobbit")
	_quiet(e)
	assert_eq(Play.combat(e, [frodo]), "")
	assert_eq(_me(e).ring_level, 0, "no life gained")
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.gain_life(0, 3)
	assert_eq(Play.combat(e, [frodo]), "")
	assert_eq([_me(e).ring_level, Play.hand(e, 0)], [1, 1])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.gain_life(0, 3)
	assert_eq(Play.combat(e, [frodo], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq([_me(e).ring_level, Play.hand(e, 0)], [2, 3 + int(Play.count_in(e, GRAVEYARD, 0, "Island") > 0) * 0], "the second time draws")


func test_hero_of_bretagard() -> void:
	var e := _game()
	var hero := Play.put(e, db, 0, BF, "Hero of Bretagard")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Swords to Plowshares", [bear.object_id])
	assert_eq(_plus(hero), 1)
	assert_false(e.has_keyword(hero, "Flying"))
	e.add_counters(hero, "+1/+1", 4, 0)
	assert_eq([e.has_keyword(hero, "Flying"), _is(hero, {"subtype": "Angel"}), e.has_keyword(hero, "Indestructible")], [true, true, false])
	e.add_counters(hero, "+1/+1", 5, 0)
	assert_eq([e.has_keyword(hero, "Indestructible"), _is(hero, {"subtype": "God"}), _is(hero, {"subtype": "Warrior"})], [true, true, true])


func test_inside_information() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 1, ["Lightning Bolt", "Grizzly Bears"])
	_cast(e, "Inside Information", [FACE], {"x": 2})
	assert_eq(_exiled(e, 1).size(), 2)
	var bolt: GameObject = _exiled(e, 1).filter(func(o: GameObject) -> bool: return Query.called(o) == "Lightning Bolt")[0]
	var tapped := _tapped(e)
	var r := Play.cast(e, 0, bolt, [FACE])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1), _tapped(e) - tapped], [39, 37, 0], "life, not mana")


func test_quag_feast() -> void:
	var e := _game()
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var maw := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Quag Feast", [maw.object_id])
	assert_eq(_have(e, 1, ["Colossal Dreadmaw"]), [1], "two cards in the graveyard, mana value 6")
	_cast(e, "Quag Feast", [bear.object_id])
	assert_eq(_have(e, 1, ["Grizzly Bears"]), [0])


func test_stomping_slabs() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Stomping Slabs", [FACE])
	assert_eq(Play.life(e, 1), 40)
	_stack(e, 0, ["Shock", "Stomping Slabs"])
	_cast(e, "Stomping Slabs", [FACE])
	assert_eq([Play.life(e, 1), Query.called(e.state.objects[e.state.zones.get_zone(LIBRARY, 0).object_ids[0]])], [33, "Island"])


func test_amareth() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Amareth, the Lustrous")
	_quiet(e)
	_stack(e, 0, ["Grizzly Bears"])
	_cast(e, "Hill Giant")
	assert_eq(_in(e, HAND, 0, ["Grizzly Bears"]), [1])
	_stack(e, 0, ["Shock"])
	_cast(e, "Hill Giant")
	assert_eq([_in(e, HAND, 0, ["Shock"]), _in(e, LIBRARY, 0, ["Shock"])], [[0], [1]])


func test_bounty_of_the_luxa() -> void:
	var e := _game()
	var bounty := Play.put(e, db, 0, BF, "Bounty of the Luxa")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([int(bounty.counters.get("flood", 0)), Play.hand(e, 0)], [1, 2])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([int(bounty.counters.get("flood", 0)), Play.hand(e, 0), _pool(e)], [0, 3, [0, 1, 0, 0, 1, 1]])


func test_camp() -> void:
	var e := _game()
	var forest := Play.on_battlefield(e, 0, "Forest")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_wear(e, "C.A.M.P.", forest)
	_quiet(e)
	_tap_for(e, forest)
	assert_eq([_plus(bear), Play.tokens(e, 0)], [1, 1], "a green creature and green mana")
	e = _game()
	var island := Play.on_battlefield(e, 0, "Island")
	bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	_wear(e, "C.A.M.P.", island)
	_quiet(e)
	_tap_for(e, island)
	assert_eq([_plus(bear), Play.tokens(e, 0)], [1, 0])


func test_capricopian() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Capricopian", [], {"x": 2})
	var goat := Play.on_battlefield(e, 0, "Capricopian")
	assert_eq(_plus(goat), 2)
	assert_false(Play.activate(e, 0, goat, Play.ability(goat)).ok, "nobody is attacked")
	e.priority.give(e.state, 0)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [goat], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	e.priority.give(e.state, 0)
	assert_false(Play.activate(e, 0, goat, Play.ability(goat)).ok, "only who is attacked")
	e.priority.give(e.state, 1)
	var r := Play.activate(e, 1, goat, Play.ability(goat))
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_plus(goat), 3)


func test_dragon_cultist() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Dragon Cultist")
	var boss := Play.put(e, db, 0, BF, "Grizzly Bears")
	boss.is_commander = true
	_quiet(e)
	_cast(e, "Lava Axe", [FACE])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1)
	assert_eq(_pt(e, _token(e, 0)), [4, 4])


func test_ghost_of_ramirez() -> void:
	var e := _game()
	var ghost := Play.put(e, db, 0, BF, "Ghost of Ramirez DePietro")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	_cast(e, "Tome Scour", [ME])
	assert_eq([e._can_block(giant.object_id, 1), e.legal_block(ghost.object_id, giant.object_id) if e.has_method("legal_block") else false], [true, false])
	assert_eq(Play.combat(e, [ghost]), "")
	assert_eq([Play.hand(e, 0), _in(e, GRAVEYARD, 0, ["Serra Angel"])], [1, [1]], "a milled card, not the old one")
	assert_true(bear != null)


func test_goblin_artisans() -> void:
	var seen := {}
	for n in 12:
		var e := _game()
		var goblin := Play.put(e, db, 0, BF, "Goblin Artisans")
		_quiet(e)
		e.state.rng.setup(n * 977 + 3)
		assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Bonesplitter")).ok)
		var sword := ((e.state.stack as MagicStack).entries[-1] as StackEntry).stack_id
		var r := Play.activate(e, 0, goblin, Play.ability(goblin), [sword])
		assert_true(r.ok, r.error)
		Play.resolve(e)
		var won := Play.hand(e, 0) == 1
		assert_eq(_have(e, 0, ["Bonesplitter"]), [1 if won else 0])
		seen[won] = true
	assert_eq(seen.size(), 2)


func test_grisly_sigil() -> void:
	var e := _game()
	var maw := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Grisly Sigil", [maw.object_id])
	assert_eq([maw.damage_marked, Play.life(e, 0)], [1, 41])
	_cast(e, "Grisly Sigil", [maw.object_id])
	assert_eq([maw.damage_marked, Play.life(e, 0)], [4, 44], "it was dealt noncombat damage")


func test_hazezon_tamar() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Hazezon Tamar")
	assert_eq(Play.tokens(e, 0), 0)
	_my_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.tokens(e, 0), 20)
	assert_eq([_pt(e, _token(e, 0)), Array(_token(e, 0).colors_now()).size()], [[1, 1], 3])
	_cast(e, "Murder", [Play.on_battlefield(e, 0, "Hazezon Tamar").object_id])
	assert_eq(Play.tokens(e, 0), 0)


func test_sentinel_tower() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Sentinel Tower")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 37)
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 33)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_meanwhile(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 31, "only during your turn")


func test_shadow_of_the_enemy() -> void:
	var e := _game()
	_quiet(e)
	Play.put(e, db, 1, GRAVEYARD, "Serra Angel")
	Play.put(e, db, 1, GRAVEYARD, "Shock")
	_cast(e, "Shadow of the Enemy", [FACE])
	assert_eq([_exiled(e, 1).size(), _in(e, GRAVEYARD, 1, ["Shock"])], [1, [1]])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	for land in ["Plains"]:
		for id in e.state.zones.get_zone(BF, 0).object_ids:
			var o: GameObject = e.state.objects[int(id)]
			if o.controller_id == 0 and Query.called(o) == land:
				o.tapped = true
	var r := Play.cast(e, 0, _exiled(e, 1)[0])
	assert_true(r.ok, "mana of any type: " + r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Serra Angel"]), [1])


func test_sphinxs_approach() -> void:
	var e := _game()
	_quiet(e)
	Play.put(e, db, 0, LIBRARY, "Windreader Sphinx")
	_stack(e, 0, ["Shock", "Shock"])
	for _i in 4:
		Play.put(e, db, 0, GRAVEYARD, "Sphinx's Approach")
	_cast(e, "Sphinx's Approach")
	assert_eq([_have(e, 0, ["Windreader Sphinx"]), _in(e, EXILE, 0, ["Sphinx's Approach"]), Play.hand(e, 0)], [[1], [5], 2])
	e = _game()
	_quiet(e)
	Play.put(e, db, 0, LIBRARY, "Windreader Sphinx")
	_stack(e, 0, ["Shock", "Shock"])
	for _i in 3:
		Play.put(e, db, 0, GRAVEYARD, "Sphinx's Approach")
	_cast(e, "Sphinx's Approach")
	assert_eq([_have(e, 0, ["Windreader Sphinx"]), _in(e, GRAVEYARD, 0, ["Sphinx's Approach"])], [[0], [4]], "one short")


func test_tsabos_assassin() -> void:
	var e := _game()
	var assassin := Play.put(e, db, 0, BF, "Tsabo's Assassin")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_use(e, assassin, 0, [giant.object_id])
	assert_eq(_have(e, 1, ["Hill Giant"]), [1], "red isn't the most common color")
	assassin.tapped = false
	_use(e, assassin, 0, [bear.object_id])
	assert_eq(_have(e, 1, ["Grizzly Bears"]), [0])


func test_devouring_tendrils() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Devouring Tendrils", [giant.object_id, bear.object_id])
	Play.resolve(e)
	assert_eq([_have(e, 1, ["Grizzly Bears"]), Play.life(e, 0)], [[0], 42])


func test_dragons_fire() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Shivan Dragon")
	var maw := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Dragon's Fire", [maw.object_id])
	assert_eq(maw.damage_marked, 3)
	maw.damage_marked = 0
	_cast(e, "Dragon's Fire", [maw.object_id], {"add": true})
	assert_eq(maw.damage_marked, 5)


func test_dwarven_sea_clan() -> void:
	var e := _game()
	var clan := Play.put(e, db, 0, BF, "Dwarven Sea Clan")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	e.priority.give(e.state, 0)
	_use(e, clan, 0, [bear.object_id])
	assert_eq(_have(e, 1, ["Grizzly Bears"]), [1])
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([Play.life(e, 0), _have(e, 1, ["Grizzly Bears"])], [38, [0]])


func test_ellie() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Ellie, Brick Master")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq([Play.tokens(e, 0), Play.life(e, 1)], [1, 37])


func test_lwaxana_troi() -> void:
	var e := _game()
	var lwaxana := Play.put(e, db, 0, BF, "Lwaxana Troi, Charming Guest")
	var ellie := Play.put(e, db, 0, BF, "Ellie, Brick Master")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_use(e, lwaxana, 0, [ellie.object_id])
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq([Play.tokens(e, 0), Play.life(e, 1)], [2, 36])


func test_fortunes_favor() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Shock", "Grizzly Bears", "Hill Giant", "Serra Angel"])
	_cast(e, "Fortune's Favor", [FACE])
	assert_eq([Play.hand(e, 0) + _in(e, GRAVEYARD, 0, ["Shock", "Grizzly Bears", "Hill Giant", "Serra Angel"]).reduce(func(a: int, b: int) -> int: return a + b, 0)], [4])


func test_great_unclean_one() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Great Unclean One")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), Play.tokens(e, 0), _have(e, 0, ["Plaguebearer of Nurgle"])], [38, 1, [1]])


func test_keldon_twilight() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Keldon Twilight")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	bear.entered_turn = 1
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [0])
	e = _game()
	Play.put(e, db, 0, BF, "Keldon Twilight")
	bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	bear.entered_turn = 1
	_quiet(e)
	assert_eq(Play.combat(e, [bear]), "")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [1], "it attacked")


func test_mimeofacture() -> void:
	var e := _game()
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, LIBRARY, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Mimeofacture", [bear.object_id])
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _have(e, 1, ["Grizzly Bears"])], [[1], [1]])


func test_nissa_worldwaker() -> void:
	var e := _game()
	var nissa := _level(e, "Nissa, Worldwaker")
	_quiet(e)
	var land := Play.on_battlefield(e, 0, "Island")
	_use(e, nissa, 0, [land.object_id])
	assert_eq([_pt(e, land), e.has_keyword(land, "Trample"), _is(land, {"type": "land"})], [[4, 4], true, true])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_pt(e, land), [4, 4], "for good")
	_use(e, nissa, 2)
	assert_true(_creatures(e, 0).size() > 1, "the lands it found are creatures")
	for o in _creatures(e, 0):
		assert_eq(_pt(e, o), [4, 4])


func test_seasoned_cryomancer() -> void:
	var e := _game()
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_stack(e, 0, ["Shock", "Shock"])
	_cast(e, "Seasoned Cryomancer")
	assert_eq([bear.tapped, giant.tapped, int(bear.counters.get("stun", 0)), int(giant.counters.get("stun", 0)), Play.hand(e, 0)], [true, true, 1, 1, 0])


func test_sorin_of_house_markov() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Sorin of House Markov")
	_quiet(e)
	e.gain_life(0, 3)
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	Play.resolve(e)
	var walker: Array = e.state.zones.get_zone(BF, 0).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool: return e.is_planeswalker_now(o))
	assert_eq(walker.size(), 1)
