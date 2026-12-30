@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, first part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Head Games", "Guided Passage", "Nissa of Shadowed Boughs", "Backdraft", "Aether Rift", "Chaos Dragon", "Descent into Madness", "Desolation", "Endless Whispers",
	"Fortunate Few", "Gemstone Caverns", "Island Sanctuary", "Knowledge Pool", "Krovikan Vampire", "Lightning, Army of One", "Lilah, Undefeated Slickshot",
	"Lucius the Eternal", "Ugin, the Ineffable", "Make an Example", "Mardu Siegebreaker", "Mirror Match", "Noctis, Heir Apparent", "Old Man of the Sea",
	"Portal Manipulator", "Scrying Glass", "Sin, Unending Cataclysm", "Spirit of Resilience", "Tidal Flats", "The Celestial Toymaker", "Vizier of Many Faces",
	"Yidaro, Wandering Monster", "Zack Fair", "Willie Lumpkin, Postman", "Woodcaller Automaton", "Thunderous Velocipede", "Teferi's Talent"]
const BODIES := [
	"Grizzly Bears", "Shock", "Hill Giant", "Island", "Colossal Dreadmaw", "Lava Axe", "Plains", "Lightning Bolt", "Serra Angel", "Murder", "Lightning Helix",
	"Typhoid Rats", "Raise Dead", "Bonesplitter", "Forest", "Mountain", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_swift_lines"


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


func test_head_games() -> void:
	var e := _game()
	_quiet(e)
	Play.put(e, db, 1, HAND, "Grizzly Bears")
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, LIBRARY, "Hill Giant")
	e.interactive_seats = [0]
	_cast(e, "Head Games", [FACE], {}, _say(["Hill Giant", "Island"]))
	assert_eq([Play.hand(e, 1), _in(e, HAND, 1, ["Hill Giant", "Shock"]), _in(e, LIBRARY, 1, ["Shock", "Grizzly Bears"])], [2, [1, 0], [1, 1]])


func test_guided_passage() -> void:
	var e := _game()
	_quiet(e)
	Play.put(e, db, 0, LIBRARY, "Grizzly Bears")
	Play.put(e, db, 0, LIBRARY, "Shock")
	_cast(e, "Guided Passage")
	assert_eq([Play.hand(e, 0), _in(e, HAND, 0, ["Grizzly Bears", "Shock", "Island"])], [3, [1, 1, 1]])


func test_nissa_of_shadowed_boughs() -> void:
	var e := _game()
	var nissa := _level(e, "Nissa of Shadowed Boughs")
	_quiet(e)
	Play.put(e, db, 0, GRAVEYARD, "Colossal Dreadmaw")
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	_use(e, nissa, 1)
	var maw := Play.on_battlefield(e, 0, "Colossal Dreadmaw")
	assert_true(maw != null, "the best of both zones")
	assert_eq([_plus(maw) if maw != null else -1, int(nissa.counters["loyalty"]), Play.hand(e, 0)], [2, 4, 1])


func test_backdraft() -> void:
	var e := _game()
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Lava Axe"), [ME]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 35)
	_meanwhile(e, "Backdraft")
	assert_eq([Play.life(e, 1), Play.life(e, 0)], [38, 35], "half of 5, rounded down")


func test_aether_rift() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Aether Rift")
	_quiet(e)
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), Play.life(e, 1)], [[1], 40], "nobody pays for a bear")
	e = _game()
	Play.put(e, db, 0, BF, "Aether Rift")
	_quiet(e)
	Play.put(e, db, 0, HAND, "Colossal Dreadmaw")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([_have(e, 0, ["Colossal Dreadmaw"]), _in(e, GRAVEYARD, 0, ["Colossal Dreadmaw"]), Play.life(e, 1)], [[0], [1], 35])


func test_chaos_dragon() -> void:
	var seen := {}
	for n in 24:
		var e := _game()
		var dragon := Play.put(e, db, 0, BF, "Chaos Dragon")
		_quiet(e)
		e.state.rng.setup(n * 977 + 3)
		Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
		Play.resolve(e)
		var rolls: Array = []
		for ev in e.state.log.events:
			var text := str((ev as GameEvent).payload.get("text", ""))
			if text.ends_with("on a d20."):
				rolls.append(int(text.get_slice(" rolls ", 1).get_slice(" ", 0)))
		assert_eq(rolls.size(), 2)
		if rolls.size() != 2:
			return
		var free := e._legal_attacker_ids(0).has(dragon.object_id)
		assert_eq(free, int(rolls[0]) > int(rolls[1]), str(rolls))
		seen[free] = true
	assert_eq(seen.size(), 2, "both happen")


func test_descent_into_madness() -> void:
	var e := _game()
	var madness := Play.put(e, db, 0, BF, "Descent into Madness")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([int(madness.counters.get("despair", 0)), _exiled(e, 0).size(), _exiled(e, 1).size()], [1, 1, 1])


func test_desolation() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Desolation")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	e.interactive_seats = [0]
	Play.to_step(e, EngineEnums.Step.END, _say(["Plains"]))
	assert_eq([_have(e, 0, ["Plains", "Island"]), _have(e, 1, ["Plains"]), Play.life(e, 0), Play.life(e, 1)], [[3, 4], [4], 38, 38])


func test_endless_whispers() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Endless Whispers")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Lightning Bolt", [bear.object_id])
	assert_eq(_in(e, GRAVEYARD, 0, ["Grizzly Bears"]), [1])
	Play.to_step(e, EngineEnums.Step.END)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _have(e, 1, ["Grizzly Bears"])], [[0], [1]])


func test_fortunate_few() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Serra Angel")
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Fortunate Few", [], {}, _say(["Hill Giant"]))
	assert_eq([_have(e, 0, ["Grizzly Bears", "Serra Angel"]), _have(e, 1, ["Hill Giant", "Colossal Dreadmaw"])], [[1, 0], [1, 0]])


func test_gemstone_caverns() -> void:
	var e := _game()
	_quiet(e)
	Play.put(e, db, 1, HAND, "Gemstone Caverns")
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 0, HAND, "Gemstone Caverns")
	e.executor.FarEffects.opening(e)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Gemstone Caverns"]), _have(e, 1, ["Gemstone Caverns"]), _exiled(e, 1).size()], [[0], [1], 1], "only for who doesn't begin")
	var cave := Play.on_battlefield(e, 1, "Gemstone Caverns")
	assert_eq(int(cave.counters.get("luck", 0)) if cave != null else -1, 1)


func test_island_sanctuary() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Island Sanctuary")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	e.interactive_seats = [0]
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e._legal_attacker_ids(1).size(), 2)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, _yes())
	assert_eq(Play.hand(e, 0), 0, "the draw was skipped")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([e._legal_attacker_ids(1).has(bear.object_id), e._legal_attacker_ids(1).has(angel.object_id)], [false, true])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, _no())
	assert_eq(Play.hand(e, 0), 1)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(e._legal_attacker_ids(1).has(bear.object_id), "only until your next turn")


func test_knowledge_pool() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Shock", "Grizzly Bears", "Hill Giant"])
	_cast(e, "Knowledge Pool")
	assert_eq([_exiled(e, 0).size(), _exiled(e, 1).size()], [3, 3])
	e.interactive_seats = [0]
	_cast(e, "Lightning Bolt", [FACE], {}, _say(["Hill Giant"]))
	assert_eq([Play.life(e, 1), _in(e, EXILE, 0, ["Lightning Bolt", "Hill Giant"]), _have(e, 0, ["Hill Giant"])], [40, [1, 0], [1]])


func test_krovikan_vampire() -> void:
	var e := _game()
	var vampire := Play.put(e, db, 0, BF, "Krovikan Vampire")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [vampire], {vampire: bear}), "")
	assert_eq(_in(e, GRAVEYARD, 1, ["Grizzly Bears"]), [1])
	Play.to_step(e, EngineEnums.Step.END)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _in(e, GRAVEYARD, 1, ["Grizzly Bears"])], [[1], [0]])
	_meanwhile(e, "Murder", [vampire.object_id])
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _in(e, GRAVEYARD, 1, ["Grizzly Bears"])], [[0], [1]])


func test_lightning_army_of_one() -> void:
	var e := _game()
	var lightning := Play.put(e, db, 0, BF, "Lightning, Army of One")
	var giant := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	assert_eq(Play.combat(e, [lightning]), "")
	assert_eq(Play.life(e, 1), 37)
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 33)
	_cast(e, "Lightning Bolt", [giant.object_id])
	assert_eq(_have(e, 1, ["Colossal Dreadmaw"]), [0], "3 damage is 6 there")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 31)


func test_lilah() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Lilah, Undefeated Slickshot")
	_quiet(e)
	_cast(e, "Lightning Helix", [FACE])
	assert_eq([_in(e, EXILE, 0, ["Lightning Helix"]), Play.life(e, 1), str((_exiled(e, 0)[0] as GameObject).exile_cast) if not _exiled(e, 0).is_empty() else ""], [[1], 37, "plot"])
	_cast(e, "Shock", [FACE])
	assert_eq(_in(e, GRAVEYARD, 0, ["Shock"]), [1], "one color only")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var r := Play.cast(e, 0, _exiled(e, 0)[0], [FACE], {"mode": "plotted"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), _in(e, GRAVEYARD, 0, ["Lightning Helix"])], [32, [1]])


func test_lucius() -> void:
	var e := _game()
	var lucius := Play.put(e, db, 0, BF, "Lucius the Eternal")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Lightning Bolt", [lucius.object_id])
	assert_eq([_in(e, EXILE, 0, ["Lucius the Eternal"]), _have(e, 0, ["Lucius the Eternal"])], [[1], [0]])
	_cast(e, "Lightning Bolt", [bear.object_id])
	Play.resolve(e)
	assert_eq([_in(e, EXILE, 0, ["Lucius the Eternal"]), _have(e, 0, ["Lucius the Eternal"])], [[0], [1]])


func test_ugin_the_ineffable() -> void:
	var e := _game()
	var ugin := _level(e, "Ugin, the Ineffable", 4)
	_quiet(e)
	_stack(e, 0, ["Hill Giant"])
	_use(e, ugin, 0)
	assert_eq([_in(e, EXILE, 0, ["Hill Giant"]), Play.tokens(e, 0)], [[1], 1])
	assert_true((_exiled(e, 0)[0] as GameObject).face_down)
	_cast(e, "Lightning Bolt", [_token(e, 0).object_id])
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), _in(e, HAND, 0, ["Hill Giant"])], [0, [1]])


func test_make_an_example() -> void:
	var e := _game()
	for n in ["Grizzly Bears", "Hill Giant", "Serra Angel", "Colossal Dreadmaw"]:
		Play.put(e, db, 1, BF, n)
	Play.put(e, db, 0, BF, "Typhoid Rats")
	_quiet(e)
	_cast(e, "Make an Example")
	var left: int = _have(e, 1, ["Grizzly Bears", "Hill Giant", "Serra Angel", "Colossal Dreadmaw"]).reduce(func(a: int, b: int) -> int: return a + b, 0)
	assert_true(left > 0 and left < 4, "one pile of two: %d left" % left)
	assert_eq(_have(e, 0, ["Typhoid Rats"]), [1])


func test_mardu_siegebreaker() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Mardu Siegebreaker", [], {}, _say(["Grizzly Bears"]))
	assert_eq(_in(e, EXILE, 0, ["Grizzly Bears"]), [1])
	e.interactive_seats = []
	assert_eq(Play.combat(e, [Play.on_battlefield(e, 0, "Mardu Siegebreaker")]), "")
	assert_eq([Play.life(e, 1), Play.tokens(e, 0)], [34, 1])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0)


func test_mirror_match() -> void:
	var e := _game()
	var maw := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [maw, bear], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	_meanwhile(e, "Mirror Match")
	assert_eq(Play.tokens(e, 0), 2)
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([Play.life(e, 0), _have(e, 1, ["Colossal Dreadmaw", "Grizzly Bears"]), Play.tokens(e, 0)], [40, [0, 0], 0])


func test_noctis() -> void:
	var e := _game()
	var noctis := Play.put(e, db, 0, BF, "Noctis, Heir Apparent")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_use(e, noctis, 0)
	assert_eq([_have(e, 0, ["Noctis, Heir Apparent"]), _in(e, EXILE, 0, ["Noctis, Heir Apparent"])], [[0], [1]])
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq([_have(e, 0, ["Noctis, Heir Apparent"]), Play.life(e, 1)], [[1], 36], "2 from the bear, 2 from Noctis")


func test_old_man_of_the_sea() -> void:
	var e := _game()
	var old := Play.put(e, db, 0, BF, "Old Man of the Sea")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_use(e, old, 0, [bear.object_id])
	assert_eq(bear.controller_id, 0)
	e.add_counters(bear, "+1/+1", 1, 0)
	e.sba.check(e)
	assert_eq(bear.controller_id, 1, "too strong for the old man")
	bear.counters.erase("+1/+1")
	e.sba.check(e)
	assert_eq(bear.controller_id, 1, "and it doesn't come back")


func test_portal_manipulator() -> void:
	var e := _game()
	var nissa := _level(e, "Nissa of Shadowed Boughs")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.DECLARE_ATTACKERS, Callable(), {giant: nissa}), "")
	e.interactive_seats = [0]
	_meanwhile(e, "Portal Manipulator", [], {}, func(d: PlayerDecision) -> Variant:
		for id in [ME, giant.object_id]:
			if id in d.candidates:
				return id
		return false)
	e.interactive_seats = []
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([Play.life(e, 0), int(nissa.counters["loyalty"])], [37, 9])


func test_scrying_glass() -> void:
	var e := _game()
	var glass := Play.put(e, db, 0, BF, "Scrying Glass")
	_quiet(e)
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Grizzly Bears")
	e.interactive_seats = [0]
	_use(e, glass, 0, [FACE], {}, _say(["Red", "1"]))
	assert_eq(Play.hand(e, 0), 1)
	glass.tapped = false
	_use(e, glass, 0, [FACE], {}, _say(["Red", "2"]))
	assert_eq(Play.hand(e, 0), 1, "there is only one red card")


func test_sin() -> void:
	var e := _game()
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	bear.counters["+1/+1"] = 2
	_quiet(e)
	_cast(e, "Sin, Unending Cataclysm")
	var sin := Play.on_battlefield(e, 0, "Sin, Unending Cataclysm")
	assert_eq([_plus(bear), _pt(e, sin)], [0, [9, 9]])


func test_spirit_of_resilience() -> void:
	var e := _game()
	var spirit := Play.put(e, db, 0, BF, "Spirit of Resilience")
	_quiet(e)
	var maw := Play.put(e, db, 0, GRAVEYARD, "Colossal Dreadmaw")
	e.interactive_seats = [0]
	_cast(e, "Raise Dead", [maw.object_id], {}, _say(["Colossal Dreadmaw"]))
	assert_eq([_plus(spirit), _pt(e, spirit), Query.called(spirit)], [1, [7, 7], "Colossal Dreadmaw"])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(_pt(e, spirit), [3, 3])


func test_tidal_flats() -> void:
	var e := _game()
	var flats := Play.put(e, db, 0, BF, "Tidal Flats")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		if (e.state.objects[int(id)] as GameObject).controller_id == 1 and int(id) != giant.object_id:
			(e.state.objects[int(id)] as GameObject).tapped = true
	assert_eq(Play.combat(e, [giant], {giant: bear}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	e.priority.give(e.state, 0)
	_use(e, flats, 0)
	assert_true(e.has_keyword(bear, "First strike"), "they can't pay")


func test_the_celestial_toymaker() -> void:
	var e := _game()
	var toymaker := Play.put(e, db, 0, BF, "The Celestial Toymaker")
	_quiet(e)
	_stack(e, 0, ["Shock", "Grizzly Bears", "Hill Giant"])
	assert_eq(Play.combat(e, [toymaker]), "")
	assert_eq(Play.life(e, 1), 38)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 36, "one ability made piles this turn")
	_next_turn(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 36, "none this turn")


func test_vizier_of_many_faces() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Vizier of Many Faces")
	var twin := Play.on_battlefield(e, 0, "Hill Giant")
	assert_true(twin != null)
	assert_eq([Array(twin.colors_now()), _is(twin, {"subtype": "Zombie"}), RulesEngine.mana_value(twin)], [["R"], false, 4], "cast, it's a plain copy")
	e = _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_special(e, Play.put(e, db, 0, GRAVEYARD, "Vizier of Many Faces"), "embalm")
	twin = _token(e, 0)
	assert_true(twin != null)
	assert_eq([Query.called(twin), Array(twin.colors_now()), _is(twin, {"subtype": "Zombie"}), RulesEngine.mana_value(twin)], ["Hill Giant", ["W"], true, 0])


func test_yidaro() -> void:
	var e := _game()
	_quiet(e)
	_special(e, Play.put(e, db, 0, HAND, "Yidaro, Wandering Monster"), "cycle")
	assert_eq([_in(e, LIBRARY, 0, ["Yidaro, Wandering Monster"]), _have(e, 0, ["Yidaro, Wandering Monster"])], [[1], [0]])
	for _i in 2:
		_special(e, Play.put(e, db, 0, HAND, "Yidaro, Wandering Monster"), "cycle")
	assert_eq(_have(e, 0, ["Yidaro, Wandering Monster"]), [0])
	_special(e, Play.put(e, db, 0, HAND, "Yidaro, Wandering Monster"), "cycle")
	assert_eq(_have(e, 0, ["Yidaro, Wandering Monster"]), [1], "the fourth time")


func test_zack_fair() -> void:
	var e := _game()
	var zack := Play.put(e, db, 0, BF, "Zack Fair")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var sword := Play.put(e, db, 0, BF, "Bonesplitter")
	_quiet(e)
	assert_eq(_pt(e, zack), [1, 2])
	_use(e, sword, 0, [zack.object_id])
	_use(e, zack, 0, [bear.object_id])
	assert_eq([_plus(bear), _pt(e, bear), sword.attached_to == bear.object_id, e.has_keyword(bear, "Indestructible")], [1, [5, 3], true, true])


func test_willie_lumpkin() -> void:
	var e := _game()
	var willie := Play.put(e, db, 0, BF, "Willie Lumpkin, Postman")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [willie]), "")
	assert_eq([Play.hand(e, 0), Play.life(e, 1)], [1, 39])
	var took := Play.hand(e, 1) == 1
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e._legal_attacker_ids(1).has(giant.object_id), not took, "a drawn card keeps them home")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(e._legal_attacker_ids(1).has(giant.object_id), "one turn only")


func test_woodcaller_automaton() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Woodcaller Automaton")
	var woken: Array = e.state.zones.get_zone(BF, 0).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool:
		return _is(o, {"type": "land"}) and e.is_creature_now(o))
	assert_eq(woken.size(), 1)
	if woken.size() == 1:
		assert_eq([_pt(e, woken[0]), e.has_keyword(woken[0], "Haste"), _is(woken[0], {"subtype": "Treefolk"}), (woken[0] as GameObject).tapped], [[8, 8], true, true, false])


func test_thunderous_velocipede() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Thunderous Velocipede")
	_quiet(e)
	_cast(e, "Grizzly Bears")
	_cast(e, "Colossal Dreadmaw")
	assert_eq([_plus(Play.on_battlefield(e, 0, "Grizzly Bears")), _plus(Play.on_battlefield(e, 0, "Colossal Dreadmaw"))], [1, 3])


func test_teferis_talent() -> void:
	var e := _game()
	var nissa := _level(e, "Nissa of Shadowed Boughs", 14)
	_quiet(e)
	_cast(e, "Teferi's Talent", [nissa.object_id])
	var lent: Array = e.layers.abilities_for(e.state, nissa).filter(func(a: Ability) -> bool: return a.kind == &"ACTIVATED")
	assert_eq(lent.size(), 3)
	var r := Play.activate(e, 0, nissa, lent[-1])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(int(nissa.counters["loyalty"]), 2)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.priority.give(e.state, 0)
	var land := Play.on_battlefield(e, 0, "Forest")
	r = Play.activate(e, 0, nissa, Play.ability(nissa, &"ACTIVATED", 0), [land.object_id])
	assert_true(r.ok, "on their turn: " + r.error)
