@tool
extends McpTestSuite
## Mana abilities that do more than make mana (CR 605.1a), the color a person asks for, and paying with every color for converge.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"The Great Henge", "Pristine Talisman", "Millikin", "Chromatic Sphere", "Gemstone Mine", "Empowered Autogenerator", "Jack-o'-Lantern", "Tomb of Urami",
	"Pyramid of the Pantheon", "Lion's Eye Diamond", "Rubble Rouser", "Suntouched Myr", "Painful Truths", "Tajuru Stalwart", "Xenagos, the Reveler", "Phyrexian Altar",
	"Jeska's Will", "Grove of the Burnwillows"]
const BODIES := [
	"Island", "Forest", "Grizzly Bears", "Hill Giant", "Shock", "Mountain", "Plains", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_mana_more"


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

func _make(e: RulesEngine, o: GameObject, index: int = 0, extra: Dictionary = {}) -> SubmitResult:
	var a := GameAction.new()
	a.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	a.player_id = 0
	a.object_id = o.object_id
	a.ability_id = Play.ability(o, &"MANA", index).ability_id
	a.extra = extra
	return e.submit(a)


func _bare(library_card: String = "Island") -> RulesEngine:
	var e := Play.new_game(db, library_card)
	e.cards = db
	return e


## (CR 605.1a: whatever else it does)
func test_a_mana_ability_with_more_to_it_uses_no_stack() -> void:
	var e := _bare()
	var henge := Play.put(e, db, 0, BF, "The Great Henge")
	_quiet(e)
	assert_true(_make(e, henge).ok)
	assert_eq([_pool(e)[4], Play.life(e, 0), (e.state.stack as MagicStack).is_empty()], [2, 42, true], "the mana and the life at once")
	var stone := Play.put(e, db, 0, BF, "Pristine Talisman")
	assert_true(_make(e, stone).ok)
	assert_eq([_pool(e)[5], Play.life(e, 0)], [1, 43])


func test_it_pays_for_a_spell() -> void:
	var e := _bare()
	Play.put(e, db, 0, BF, "Pristine Talisman")
	Play.lands(e, db, 0, "Forest", 1)
	_quiet(e)
	var bear := Play.put(e, db, 0, HAND, "Grizzly Bears")
	assert_true(Play.cast(e, 0, bear).ok, "tapped in the middle of casting")
	assert_eq(Play.life(e, 0), 41)


## (September 2026: an ability that moves a card to or from a library isn't a mana ability)
func test_drawing_or_milling_uses_the_stack() -> void:
	var e := _game()
	var doll := Play.put(e, db, 0, BF, "Millikin")
	var ball := Play.put(e, db, 0, BF, "Chromatic Sphere")
	_quiet(e)
	assert_eq([Play.ability(doll, &"MANA"), Play.ability(ball, &"MANA")], [null, null])
	assert_true(Play.activate(e, 0, ball, Play.ability(ball)).ok)
	assert_false((e.state.stack as MagicStack).is_empty())
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 1)


func test_gemstone_mine() -> void:
	var e := _game()
	var mine := Play.put(e, db, 0, BF, "Gemstone Mine")
	mine.counters = {"mining": 2}
	_quiet(e)
	assert_true(_make(e, mine, 0, {"color": ["G"]}).ok)
	assert_eq([_pool(e)[4], int(mine.counters["mining"]), mine.zone], [1, 1, BF])
	mine.tapped = false
	assert_true(_make(e, mine, 0, {"color": ["R"]}).ok)
	assert_eq([_pool(e)[3], _have(e, 0, ["Gemstone Mine"])], [1, [0]], "the last counter")


func test_empowered_autogenerator() -> void:
	var e := _game()
	var gear := Play.put(e, db, 0, BF, "Empowered Autogenerator")
	_quiet(e)
	gear.tapped = false
	assert_true(_make(e, gear, 0, {"color": ["U"]}).ok)
	assert_eq([_pool(e)[1], int(gear.counters.get("charge", 0))], [1, 1], "the counter comes first")
	gear.tapped = false
	assert_true(_make(e, gear, 0, {"color": ["U"]}).ok)
	assert_eq(_pool(e)[1], 3)


func test_jack_o_lantern_from_the_graveyard() -> void:
	var e := _bare()
	Play.lands(e, db, 0, "Island", 1)
	var pumpkin := Play.put(e, db, 0, GRAVEYARD, "Jack-o'-Lantern")
	_quiet(e)
	assert_false(_make(e, pumpkin, 0, {"color": ["R"]}).ok, "its {1} has to be there")
	assert_true(_make(e, pumpkin, 0, {"color": ["R"], "auto_pay": true}).ok)
	assert_eq([_pool(e), _in(e, EXILE, 0, ["Jack-o'-Lantern"])], [[0, 0, 0, 1, 0, 0], [1]])


func test_tomb_of_urami() -> void:
	var e := _game()
	var tomb := Play.put(e, db, 0, BF, "Tomb of Urami")
	_quiet(e)
	assert_true(_make(e, tomb).ok)
	assert_eq([_pool(e)[2], Play.life(e, 0)], [1, 39], "no Ogre")


func test_pyramid_pays_from_lands() -> void:
	var e := _bare()
	Play.lands(e, db, 0, "Island", 2)
	var pyramid := Play.put(e, db, 0, BF, "Pyramid of the Pantheon")
	_quiet(e)
	assert_true(_make(e, pyramid, 0, {"auto_pay": true, "color": ["B"]}).ok)
	assert_eq([_pool(e), int(pyramid.counters.get("brick", 0))], [[0, 0, 1, 0, 0, 0], 1])
	assert_true(e.legal_actions(0).all(func(a: GameAction) -> bool: return a.object_id != pyramid.object_id), "it's tapped, and so are the lands")


## (CR 602.5e: only with priority)
func test_lions_eye_diamond() -> void:
	var e := _bare()
	var gem := Play.put(e, db, 0, BF, "Lion's Eye Diamond")
	var hill := Play.put(e, db, 0, HAND, "Hill Giant")
	_quiet(e)
	assert_true(e.kw.affordable_options(0, hill).is_empty(), "it can't pay for a card in the hand it discards")
	assert_true(_make(e, gem, 0, {"color": ["R"]}).ok)
	assert_eq([_pool(e)[3], Play.hand(e, 0), _in(e, GRAVEYARD, 0, ["Hill Giant"])], [3, 0, [1]])


func test_rubble_rouser() -> void:
	var e := _game()
	var dwarf := Play.put(e, db, 0, BF, "Rubble Rouser")
	dwarf.summoned_this_turn = false
	_stack(e, 0, ["Island"])
	Play.put(e, db, 0, GRAVEYARD, "Shock")
	_quiet(e)
	assert_true(_make(e, dwarf).ok)
	assert_eq([_pool(e)[3], Play.life(e, 1)], [1, 40], "the damage is a trigger of its own")
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39)


func test_converge_uses_every_color() -> void:
	var e := _game()
	_cast(e, "Suntouched Myr")
	assert_eq(_pt(e, Play.on_battlefield(e, 0, "Suntouched Myr")), [3, 3])
	e = _game()
	_cast(e, "Painful Truths")
	assert_eq([Play.hand(e, 0), Play.life(e, 0)], [3, 37])
	e = _game()
	_cast(e, "Tajuru Stalwart")
	assert_eq(_pt(e, Play.on_battlefield(e, 0, "Tajuru Stalwart")), [3, 4])
	## (and only what is there)
	e = _bare()
	Play.lands(e, db, 0, "Forest", 2)
	Play.lands(e, db, 0, "Island", 1)
	_cast(e, "Tajuru Stalwart")
	assert_eq(_pt(e, Play.on_battlefield(e, 0, "Tajuru Stalwart")), [2, 3])


## A person says which color.
func test_the_color_of_mana_made_as_something_resolves() -> void:
	var e := _game()
	var boss := Play.put(e, db, 0, BF, "Xenagos, the Reveler")
	boss.counters["loyalty"] = 3
	for i in 3:
		Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	assert_true(Play.activate(e, 0, boss, Play.ability(boss)).ok)
	var asked: Array = []
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		asked.append(d.prompt)
		return "WUBRG".find("G") if asked.size() < 3 else "WUBRG".find("R"))
	assert_eq([_pool(e)[4], _pool(e)[3], asked.size()], [2, 1, 3], "each of the three")


func test_the_menu_asks_for_the_color() -> void:
	var g := GameSession.new()
	g.match_start = GameSession.MatchStart.MAIN_GAME
	g.engine = _bare()
	g.db = db
	g.you_seat = 0
	g.engine.interactive_seats = [0]
	var altar := Play.put(g.engine, db, 0, BF, "Phyrexian Altar")
	var bear := Play.put(g.engine, db, 0, BF, "Grizzly Bears")
	Play.put(g.engine, db, 0, BF, "Hill Giant")
	_quiet(g.engine)
	g.rebuild_view()
	var mine: Array = g.card_menu(altar.object_id).filter(func(o: Dictionary) -> bool: return str(o["kind"]) == "mana")
	assert_eq(mine.size(), 1)
	assert_true(g.run_card_entry(altar.object_id, mine[0]).ok)
	assert_true(g.choose_cost(bear.object_id).ok)
	assert_eq(str(g._cost_prompt_data()["title"]), "Which color of mana?")
	assert_eq((g._cost_prompt_data()["options"] as Array).size(), 5)
	assert_true(g.choose_cost(3).ok)
	assert_eq([_pool(g.engine)[3], _have(g.engine, 0, ["Grizzly Bears"])], [1, [0]])


func test_the_menu_offers_mana_with_more_to_it() -> void:
	var g := GameSession.new()
	g.match_start = GameSession.MatchStart.MAIN_GAME
	g.engine = _bare()
	g.db = db
	g.you_seat = 0
	g.engine.interactive_seats = [0]
	var henge := Play.put(g.engine, db, 0, BF, "The Great Henge")
	var isle := Play.put(g.engine, db, 0, BF, "Island")
	_quiet(g.engine)
	g.rebuild_view()
	var mine: Array = g.card_menu(henge.object_id).filter(func(o: Dictionary) -> bool: return str(o["kind"]) == "mana")
	assert_eq([mine.size(), g.card_menu(isle.object_id).filter(func(o: Dictionary) -> bool: return str(o["kind"]) == "mana").size()], [1, 0], "a plain land isn't listed")
	assert_true(g.run_card_entry(henge.object_id, mine[0]).ok)
	assert_eq(Play.life(g.engine, 0), 42)


## "A commander" is any player's; "as you cast this spell" is looked at then.
func test_controlling_a_commander() -> void:
	var e := _game()
	var theirs := Play.put(e, db, 0, BF, "Hill Giant")
	theirs.is_commander = true
	Play.put(e, db, 1, HAND, "Shock")
	_stack(e, 0, ["Island", "Island", "Island"])
	_quiet(e)
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Jeska's Will"))
	assert_true(r.ok, r.error)
	theirs.is_commander = false
	Play.resolve(e)
	assert_eq([_pool(e)[3], _in(e, EXILE, 0, ["Island"])], [1, [3]], "both, though it no longer is one")


## (what only taps goes first)
func test_lands_before_what_costs_something() -> void:
	var e := _bare()
	var mine := Play.put(e, db, 0, BF, "Gemstone Mine")
	mine.counters = {"mining": 3}
	Play.put(e, db, 0, BF, "Grove of the Burnwillows")
	Play.lands(e, db, 0, "Mountain", 1)
	_quiet(e)
	_cast(e, "Shock", [FACE])
	assert_eq([int(mine.counters["mining"]), Play.life(e, 1)], [3, 38])
