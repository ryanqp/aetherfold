@tool
extends McpTestSuite
## The rules of FinchWords and FinchEffects on real cards, first part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Living Death", "Moratorium Stone", "Pumpkin Bombs", "Scrap Mastery", "Cryptic Gateway", "Soulfire Grand Master", "Halfdane", "Undergrowth", "Inniaz, the Gale Force",
	"Psychotic Episode", "Auron, Venerated Guardian", "Lich's Mirror", "Scotty, Miracle Worker", "Esper Origins", "Pawpatch Recruit", "Thousand-Year Storm",
	"Darigaaz Reincarnated", "Havoc Eater", "Jace, Architect of Thought", "Spark Rupture", "Elven Passage", "Estinien Varlineau", "Skyway Robber", "Wreck Hunter",
	"Charismatic Conqueror", "Monsoon", "Delif's Cone", "Rumbling Ruin", "Gogo, Master of Mimicry", "The Master, Transcendent", "Doubling Chant", "Heroism",
	"Unexplained Absence", "Rakdos Augermage", "Black Panther, Wakandan King", "Locke, Treasure Hunter"]
const BODIES := [
	"Hill Giant", "Grizzly Bears", "Serra Angel", "Colossal Dreadmaw", "Mountain", "Shock", "Forest", "Island", "Prodigal Pyromancer", "Plains", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_robin_lines"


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


func test_scrap_mastery_and_living_death() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	Play.put(e, db, 1, GRAVEYARD, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Living Death")
	assert_eq([_have(e, 0, ["Serra Angel", "Hill Giant"]), _have(e, 1, ["Colossal Dreadmaw", "Grizzly Bears"])], [[1, 0], [1, 0]])
	assert_eq([_in(e, GRAVEYARD, 0, ["Serra Angel", "Hill Giant"]), _in(e, GRAVEYARD, 1, ["Colossal Dreadmaw", "Grizzly Bears"])], [[0, 1], [0, 1]])
	e = _game()
	Play.lands(e, db, 0, "Mountain", 4)
	Play.put(e, db, 0, BF, "Moratorium Stone")
	Play.put(e, db, 0, GRAVEYARD, "Pumpkin Bombs")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	_cast(e, "Scrap Mastery")
	assert_eq(_have(e, 0, ["Pumpkin Bombs", "Moratorium Stone", "Hill Giant"]), [1, 0, 0])


func test_cryptic_gateway() -> void:
	var e := _game()
	var gate := Play.put(e, db, 0, BF, "Cryptic Gateway")
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	Play.put(e, db, 0, HAND, "Hill Giant")
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	_use(e, gate, 0)
	assert_eq([a.tapped, b.tapped, _have(e, 0, ["Grizzly Bears", "Hill Giant"])], [true, true, [3, 0]], "only a Bear will do")


func test_soulfire_grand_master() -> void:
	var e := _game()
	var monk := Play.put(e, db, 0, BF, "Soulfire Grand Master")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [42, 38])
	_use(e, monk, 0)
	_cast(e, "Shock", [FACE])
	assert_eq([_in(e, HAND, 0, ["Shock"]), _in(e, GRAVEYARD, 0, ["Shock"])], [[1], [1]], "the second one is back")
	_cast(e, "Shock", [FACE])
	assert_eq(_in(e, GRAVEYARD, 0, ["Shock"]), [2], "only the next one")


func test_halfdane() -> void:
	var e := _game()
	var shape := Play.put(e, db, 0, BF, "Halfdane")
	var angel := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_pt(e, shape), [3, 3], "the rival's upkeep is not yours")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_pt(e, shape), [6, 6])
	e.destroy_permanent(angel)
	e.sba.check(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_pt(e, shape), [6, 6], "until the end of your next upkeep")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_pt(e, shape), [3, 3], "nothing to copy any more")


func test_undergrowth() -> void:
	for paid in [false, true]:
		var e := _game()
		var red := Play.put(e, db, 0, BF, "Hill Giant")
		var white := Play.put(e, db, 0, BF, "Serra Angel")
		_quiet(e)
		assert_eq(Play.combat(e, [red, white], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
		_meanwhile(e, "Undergrowth", [], {"add": true} if paid else {})
		Play.to_step(e, EngineEnums.Step.END_COMBAT)
		assert_eq(Play.life(e, 1), 37 if paid else 40, "paid: %s" % paid)


func test_inniaz() -> void:
	var e := _game()
	var djinn := Play.put(e, db, 0, BF, "Inniaz, the Gale Force")
	var a := Play.put(e, db, 0, BF, "Serra Angel")
	var b := Play.put(e, db, 0, BF, "Serra Angel")
	Play.put(e, db, 0, BF, "Cryptic Gateway")
	Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [djinn, a, b], {}, EngineEnums.Step.DECLARE_ATTACKERS, _say(["Colossal Dreadmaw", "Cryptic Gateway"])), "")
	assert_eq([_have(e, 0, ["Colossal Dreadmaw", "Cryptic Gateway"]), _have(e, 1, ["Colossal Dreadmaw", "Cryptic Gateway"])], [[1, 0], [0, 1]])


func test_psychotic_episode() -> void:
	var e := _game()
	_quiet(e)
	Play.put(e, db, 1, HAND, "Hill Giant")
	Play.put(e, db, 1, HAND, "Shock")
	e.interactive_seats = [0]
	_cast(e, "Psychotic Episode", [FACE], {}, _say(["Hill Giant"]))
	var pile: Array = e.state.zones.get_zone(LIBRARY, 1).object_ids
	assert_eq([_in(e, HAND, 1, ["Hill Giant", "Shock"]), Query.called(e.state.objects[int(pile[-1])])], [[0, 1], "Hill Giant"])


func test_auron() -> void:
	var e := _game()
	var hero := Play.put(e, db, 0, BF, "Auron, Venerated Guardian")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [hero], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([_plus(hero), _have(e, 1, ["Grizzly Bears", "Hill Giant"])], [1, [0, 1]], "a Giant is as strong as Auron is now")
	e.destroy_permanent(hero)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq(_have(e, 1, ["Grizzly Bears"]), [1])


func test_lichs_mirror() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Lich's Mirror")
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 0, GRAVEYARD, "Shock")
	Play.put(e, db, 0, HAND, "Serra Angel")
	_quiet(e)
	_me(e).life = 0
	e.sba.check(e)
	Play.resolve(e)
	assert_eq([_me(e).lost, Play.life(e, 0), Play.hand(e, 0), _in(e, GRAVEYARD, 0, ["Shock"])], [false, 20, 7, [0]])
	assert_true(_have(e, 0, ["Hill Giant", "Lich's Mirror"]) == [0, 0], "all of it went into the library")
	_me(e).life = 0
	e.sba.check(e)
	assert_true(_me(e).lost, "the mirror is gone")


func test_scotty() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Scotty, Miracle Worker")
	_quiet(e)
	var bolt := Play.put(e, db, 0, GRAVEYARD, "Shock")
	assert_true(e.kw.affordable_options(0, bolt).is_empty(), "Scotty can't pay with Scotty")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	var opts := e.kw.affordable_options(0, bolt)
	assert_eq(opts.size(), 1)
	if opts.is_empty():
		return
	var r := Play.cast(e, 0, bolt, [FACE], (opts[0] as Dictionary).get("extra", {"mode": "zone_play"}))
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), _in(e, HAND, 0, ["Grizzly Bears"]), _in(e, EXILE, 0, ["Shock"]), _have(e, 0, ["Scotty, Miracle Worker"])], [38, [1], [1], [1]])


func test_esper_origins() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Forest", 4)
	_quiet(e)
	_cast(e, "Esper Origins")
	assert_eq([Play.life(e, 0), _in(e, GRAVEYARD, 0, ["Esper Origins"])], [42, [1]])
	var card := Play.put(e, db, 0, GRAVEYARD, "Esper Origins")
	assert_true(Play.cast(e, 0, card, [], {"mode": "flashback"}).ok)
	Play.resolve(e)
	var summon := Play.on_battlefield(e, 0, "Summon: Esper Maduin")
	assert_true(summon != null, "it came in transformed")
	if summon != null:
		assert_eq([int(summon.counters.get("finality", 0)), int(summon.counters.get("lore", 0))], [1, 1])


func test_pawpatch_recruit() -> void:
	var e := _game()
	var hare := Play.put(e, db, 0, BF, "Pawpatch Recruit")
	var giant := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	_quiet(e)
	_they_cast(e, "Shock", [giant.object_id])
	assert_eq([_plus(hare), _plus(giant)], [1, 0], "another one than the creature aimed at")


func test_thousand_year_storm() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Mountain", 4)
	Play.put(e, db, 0, BF, "Thousand-Year Storm")
	_quiet(e)
	var left := []
	for _i in 3:
		_cast(e, "Shock", [FACE])
		left.append(Play.life(e, 1))
	assert_eq(left, [38, 34, 28])


func test_darigaaz() -> void:
	var e := _game()
	var drake := Play.put(e, db, 0, BF, "Darigaaz Reincarnated")
	_quiet(e)
	e.destroy_permanent(drake)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq(_in(e, EXILE, 0, ["Darigaaz Reincarnated"]), [1])
	var seen := []
	for _i in 3:
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		seen.append(_have(e, 0, ["Darigaaz Reincarnated"])[0])
	assert_eq(seen, [0, 0, 1], "one egg counter every upkeep of yours")


func test_havoc_eater() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Mountain", 4)
	var foe := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Havoc Eater")
	assert_eq([_plus(Play.on_battlefield(e, 0, "Havoc Eater")), foe.goaded_by.is_empty()], [6, false])


func test_spark_rupture() -> void:
	var e := _game()
	var jace := _level(e, "Jace, Architect of Thought", 5)
	_quiet(e)
	var held := Play.hand(e, 0)
	_cast(e, "Spark Rupture")
	assert_eq([Play.hand(e, 0), _pt(e, jace), e.is_creature_now(jace), e.layers.abilities_for(e.state, jace).size()], [held + 1, [5, 5], true, 0])
	e.damage_object(null, jace, 2)
	e.sba.check(e)
	assert_eq([_have(e, 0, ["Jace, Architect of Thought"]), jace.damage_marked], [[1], 2], "a creature and no planeswalker any more")


func test_elven_passage() -> void:
	for elf in [true, false]:
		var e := _game("Forest")
		var land := Play.put(e, db, 0, BF, "Elven Passage")
		_quiet(e)
		if elf:
			Play.put(e, db, 0, HAND, "Estinien Varlineau")
		e.interactive_seats = [0]
		var before: Array = e.state.zones.get_zone(BF, 0).object_ids.duplicate()
		_use(e, land, 0)
		var new_one: GameObject = null
		for id in e.state.zones.get_zone(BF, 0).object_ids:
			if not id in before:
				new_one = e.state.objects[int(id)]
		assert_true(new_one != null, "a basic land came")
		if new_one != null:
			assert_eq(new_one.tapped, not elf, "an Elf to show: %s" % elf)
		assert_eq(Play.life(e, 0), 39)


func test_skyway_robber() -> void:
	var e := _game()
	_quiet(e)
	for card in ["Shock", "Island", "Island", "Island", "Island"]:
		Play.put(e, db, 0, GRAVEYARD, card)
	var bird := Play.put(e, db, 0, GRAVEYARD, "Skyway Robber")
	var r := Play.cast(e, 0, bird, [], {"mode": "escape"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	var here := Play.on_battlefield(e, 0, "Skyway Robber")
	assert_true(here != null)
	if here == null:
		return
	here.summoned_this_turn = false
	assert_eq(Play.combat(e, [here], {}, EngineEnums.Step.END_COMBAT, func(d: PlayerDecision) -> Variant: return FACE if FACE in d.candidates else null), "")
	assert_eq([Play.life(e, 1), _in(e, EXILE, 0, ["Shock"])], [35, [0]], "3 damage and the Shock it kept")


func test_wreck_hunter() -> void:
	var e := _game()
	Play.put(e, db, 1, GRAVEYARD, "Serra Angel")
	var a := Play.put(e, db, 1, BF, "Hill Giant")
	var b := Play.put(e, db, 1, BF, "Grizzly Bears")
	var c := Play.put(e, db, 1, BF, "Elven Passage")
	_quiet(e)
	for o in [a, b, c]:
		e.destroy_permanent(o)
	e.sba.check(e)
	e.interactive_seats = [0]
	_cast(e, "Wreck Hunter", [], {}, func(d: PlayerDecision) -> Variant: return FACE if FACE in d.candidates else null)
	assert_eq(Play.tokens(e, 0), 2, "the nonland ones of this turn")


func test_estinien() -> void:
	var e := _game()
	var elf := Play.put(e, db, 0, BF, "Estinien Varlineau")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	assert_eq([_pt(e, elf), e.has_keyword(elf, "Flying")], [[4, 4], true])
	var held := Play.hand(e, 0)
	assert_eq(Play.combat(e, [elf]), "")
	Play.resolve(e)
	assert_eq([Play.life(e, 1), Play.hand(e, 0), Play.life(e, 0)], [34, held + 1, 39])


func test_pumpkin_bombs() -> void:
	var e := _game()
	var bomb := Play.put(e, db, 0, BF, "Pumpkin Bombs")
	_quiet(e)
	for _i in 2:
		Play.put(e, db, 0, HAND, "Hill Giant")
	_use(e, bomb, 0, [FACE])
	assert_eq([Play.hand(e, 0), Play.life(e, 1), bomb.controller_id], [3, 39, 1])


func test_charismatic_conqueror() -> void:
	for tap in [true, false]:
		var e := _game()
		Play.put(e, db, 0, BF, "Charismatic Conqueror")
		_quiet(e)
		e.interactive_seats = [1]
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		_they_cast(e, "Grizzly Bears", [], func(_d: PlayerDecision) -> Variant: return tap)
		var bear := Play.on_battlefield(e, 1, "Grizzly Bears")
		assert_eq([bear.tapped, Play.tokens(e, 0)], [tap, 0 if tap else 1], "they tap it: %s" % tap)


func test_monsoon() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Monsoon")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [36, 40])
	_next_turn(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [36, 36])


func test_delifs_cone() -> void:
	for yes in [true, false]:
		var e := _game()
		var cone := Play.put(e, db, 0, BF, "Delif's Cone")
		var giant := Play.put(e, db, 0, BF, "Hill Giant")
		_quiet(e)
		_use(e, cone, 0, [giant.object_id])
		e.interactive_seats = [0]
		assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.END_COMBAT, func(_d: PlayerDecision) -> Variant: return yes), "")
		assert_eq([Play.life(e, 0), Play.life(e, 1)], [43, 40] if yes else [40, 37], "yes: %s" % yes)


func test_rumbling_ruin() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Mountain", 3)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	bear.counters["+1/+1"] = 2
	var small := Play.put(e, db, 1, BF, "Grizzly Bears")
	var big := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Rumbling Ruin")
	assert_eq([e._can_block(small.object_id, 1), e._can_block(big.object_id, 1)], [false, true])


func test_gogo() -> void:
	var e := _game()
	var mimic := Play.put(e, db, 0, BF, "Gogo, Master of Mimicry")
	var pinger := Play.put(e, db, 0, BF, "Prodigal Pyromancer")
	_quiet(e)
	assert_true(Play.activate(e, 0, pinger, Play.ability(pinger, &"ACTIVATED", 0), [FACE]).ok)
	var on_top: StackEntry = (e.state.stack as MagicStack).entries[-1]
	_use(e, mimic, 0, [on_top.stack_id], {"x": 2})
	assert_eq(Play.life(e, 1), 37, "the ability and two copies")


func test_the_master() -> void:
	var e := _game()
	_quiet(e)
	Play.put(e, db, 1, GRAVEYARD, "Serra Angel")
	_stack(e, 1, ["Hill Giant"])
	_cast(e, "The Master, Transcendent", [], {}, func(d: PlayerDecision) -> Variant: return FACE if FACE in d.candidates else null)
	assert_eq(_them(e).rad, 2)
	e.mill(1, 1) if e.has_method("mill") else e.state.zones.move(int(e.state.zones.get_zone(LIBRARY, 1).object_ids[0]), GRAVEYARD, 1)
	var master := Play.on_battlefield(e, 0, "The Master, Transcendent")
	master.summoned_this_turn = false
	var there: GameObject = null
	for id in e.state.zones.get_zone(GRAVEYARD, 1).object_ids:
		if Query.called(e.state.objects[int(id)]) == "Hill Giant":
			there = e.state.objects[int(id)]
	assert_true(there != null)
	if there == null:
		return
	there.marks["gy_milled"] = true
	_use(e, master, 0, [there.object_id])
	var back := Play.on_battlefield(e, 0, "Hill Giant")
	assert_true(back != null and e.layers.has_subtype(e.state, back, "Mutant") and not e.layers.has_subtype(e.state, back, "Giant"))


func test_doubling_chant() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Forest", 3)
	for card in ["Grizzly Bears", "Hill Giant"]:
		Play.put(e, db, 0, BF, card)
	_quiet(e)
	_stack(e, 0, ["Grizzly Bears", "Serra Angel", "Hill Giant"])
	_cast(e, "Doubling Chant")
	assert_eq(_have(e, 0, ["Grizzly Bears", "Hill Giant", "Serra Angel"]), [2, 2, 0])


func test_heroism() -> void:
	for pays in [true, false]:
		var e := _game()
		var shield := Play.put(e, db, 0, BF, "Heroism")
		var red := Play.put(e, db, 0, BF, "Hill Giant")
		var green := Play.put(e, db, 0, BF, "Grizzly Bears")
		Play.put(e, db, 0, BF, "Serra Angel")
		_quiet(e)
		assert_eq(Play.combat(e, [red, green], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
		e.interactive_seats = [0]
		e.priority.give(e.state, 0)
		_use(e, shield, 0, [], {}, func(_d: PlayerDecision) -> Variant: return pays)
		Play.to_step(e, EngineEnums.Step.END_COMBAT)
		assert_eq([Play.life(e, 1), _have(e, 0, ["Serra Angel"])], [35 if pays else 38, [0]], "pays: %s" % pays)


func test_unexplained_absence() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Hill Giant")
	var b := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Unexplained Absence", [a.object_id, b.object_id])
	assert_eq([_in(e, EXILE, 0, ["Hill Giant"]), _in(e, EXILE, 1, ["Colossal Dreadmaw"])], [[1], [1]])
	var cloaked := [0, 0]
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var o: GameObject = e.state.objects[int(id)]
		if o.face_down:
			cloaked[o.controller_id] += 1
	assert_eq(cloaked, [1, 1])


func test_jace_architect() -> void:
	var e := _game()
	var jace := _level(e, "Jace, Architect of Thought", 9)
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_use(e, jace, 0)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [foe], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq(_pt(e, foe), [2, 3])
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	jace.counters["loyalty"] = 10
	_stack(e, 0, ["Shock"])
	_stack(e, 1, ["Serra Angel"])
	e.interactive_seats = [0]
	_use(e, jace, 2, [], {}, func(d: PlayerDecision) -> Variant: return FACE if FACE in d.candidates else null)
	assert_eq([_have(e, 0, ["Serra Angel"]), Play.life(e, 1)], [[1], 38], "one from each library, cast for free")


func test_rakdos_augermage() -> void:
	var e := _game()
	var mage := Play.put(e, db, 0, BF, "Rakdos Augermage")
	_quiet(e)
	for pid in 2:
		Play.put(e, db, pid, HAND, "Hill Giant")
		Play.put(e, db, pid, HAND, "Serra Angel")
	e.interactive_seats = [0, 1]
	_use(e, mage, 0, [FACE], {}, func(d: PlayerDecision) -> Variant: return _say(["Serra Angel"]).call(d) if d.player_id == 0 else _say(["Hill Giant"]).call(d))
	assert_eq([_in(e, HAND, 0, ["Hill Giant", "Serra Angel"]), _in(e, HAND, 1, ["Hill Giant", "Serra Angel"])], [[0, 1], [1, 0]])


func test_black_panther() -> void:
	var e := _game()
	var king := Play.put(e, db, 0, BF, "Black Panther, Wakandan King")
	_quiet(e)
	var land := Play.on_battlefield(e, 0, "Forest")
	e.interactive_seats = [0]
	_cast(e, "Grizzly Bears", [], {}, func(d: PlayerDecision) -> Variant: return land.object_id if land.object_id in d.candidates else null)
	assert_eq(_plus(land), 1)
	land.counters["+1/+1"] = 3
	var held := Play.hand(e, 0)
	_use(e, king, 0, [land.object_id, king.object_id])
	assert_eq([_plus(land), _plus(king), Play.life(e, 0), Play.hand(e, 0)], [0, 3, 43, held + 1])
	_use(e, king, 0, [land.object_id, king.object_id])
	assert_eq(Play.hand(e, 0), held + 1, "nothing moved, nothing drawn")


func test_locke() -> void:
	var e := _game()
	var thief := Play.put(e, db, 0, BF, "Locke, Treasure Hunter")
	_quiet(e)
	_stack(e, 0, ["Island"])
	_stack(e, 1, ["Shock"])
	assert_eq(Play.combat(e, [thief], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq(Play.tokens(e, 0), 1, "a land was milled")
	var bolt: GameObject = null
	for id in e.state.zones.get_zone(GRAVEYARD, 1).object_ids:
		bolt = e.state.objects[int(id)]
	assert_true(bolt != null and not e.kw.affordable_options(0, bolt).is_empty(), "their Shock may be cast")
	assert_true(Play.cast(e, 0, bolt, [FACE]).ok)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), _in(e, GRAVEYARD, 1, ["Shock"])], [38, [1]])
