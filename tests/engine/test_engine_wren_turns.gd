@tool
extends McpTestSuite
## The rules of WrenWords and WrenEffects on real cards, third part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Molten Sentry", "Frantic Scapegoat", "Full Bore", "Fumble", "Glass Asp", "Goblin Spymaster", "Golden Demise", "Grim Contest", "Grizzled Wolverine", "Guard Dogs",
	"Guinan, Ancient Advisor", "Hanweir Battlements", "Henry Wu, InGen Geneticist", "Hour of Glory", "Ian Malcolm, Chaotician", "Illuna, Apex of Wishes",
	"Innkeeper's Talent", "Invoke the Ancients", "Iridescent Hornbeetle", "Fangs of Kalonia", "Iron Fist, Living Weapon", "Kaervek's Purge", "Karmic Justice",
	"Kozilek's Return", "Krovikan Horror", "Lathiel, the Bounteous Dawn", "Lava Burst", "Lethal Exploit", "Mana Web", "Mindstorm Crown", "Mirror of Fate",
	"Mirror of Life Trapping", "Mizzix of the Izmagnus", "Moonring Mirror", "Moonsilver Key", "Mutalith Vortex Beast"]
const BODIES := [
	"Hill Giant", "Grizzly Bears", "Loxodon Warhammer", "Island", "Plains", "Swamp", "Mountain", "Forest", "Llanowar Elves", "Hanweir Garrison",
	"Hanweir, the Writhing Township", "Elite Vanguard", "Kefnet the Mindful", "Shock", "Giant Growth", "Mind Stone", "Doom Blade", "Shatter", "Ulamog's Crusher", "Blaze",
	"Samite Healer", "Lightning Bolt", "Lava Axe", "Ornithopter"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_wren_turns"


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


## Everything that player has on the battlefield with that name.
func _all_of(e: RulesEngine, pid: int, card: String) -> Array:
	return e.state.zones.get_zone(BF).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool:
		return o.controller_id == pid and Query.called(o).get_slice(" // ", 0) == card)


func _yard(e: RulesEngine, pid: int) -> int:
	return e.state.zones.get_zone(GRAVEYARD, pid).object_ids.size()


func test_molten_sentry() -> void:
	var seen := {}
	for n in 8:
		var e := _game()
		e.state.rng.setup(n * 977 + 3)
		_cast(e, "Molten Sentry")
		var rock := Play.on_battlefield(e, 0, "Molten Sentry")
		assert_true(rock != null and [_pt(e, rock), e.has_keyword(rock, "Haste"), e.has_keyword(rock, "Defender")] in [[[5, 2], true, false], [[2, 5], false, true]], "one or the other")
		if rock != null:
			seen[e.power_of(rock)] = true
	assert_eq(seen.size(), 2)


func test_frantic_scapegoat() -> void:
	var e := _game()
	_cast(e, "Frantic Scapegoat")
	var goat := Play.on_battlefield(e, 0, "Frantic Scapegoat")
	assert_true(goat.suspected)
	e.interactive_seats = [0]
	_cast(e, "Hill Giant")
	assert_eq([goat.suspected, Play.on_battlefield(e, 0, "Hill Giant").suspected], [false, true], "the blame is passed on")


func test_full_bore() -> void:
	for warped in [false, true]:
		var e := _game()
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		if warped:
			bear.marks["warped"] = true
			bear.cast_mode = "warped"
		_quiet(e)
		_cast(e, "Full Bore", [bear.object_id])
		assert_eq([_pt(e, bear), e.has_keyword(bear, "Trample"), e.has_keyword(bear, "Haste")], [[5, 4], warped, warped])


func test_fumble() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var hammer := Play.put(e, db, 1, BF, "Loxodon Warhammer")
	hammer.attached_to = giant.object_id
	_quiet(e)
	_cast(e, "Fumble", [giant.object_id])
	assert_eq([_in(e, HAND, 1, ["Hill Giant"]), hammer.attached_to], [[1], bear.object_id])


func test_glass_asp() -> void:
	var e := _game()
	var asp := Play.put(e, db, 0, BF, "Glass Asp")
	_quiet(e)
	assert_eq(Play.combat(e, [asp]), "")
	assert_eq(Play.life(e, 1), 38)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.life(e, 1), 38, "not yet")
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var paid: int = _all_of(e, 1, "Island").size() + _all_of(e, 1, "Plains").size() + _all_of(e, 1, "Swamp").size() + _all_of(e, 1, "Mountain").size() + _all_of(e, 1, "Forest").size()
	assert_true(Play.life(e, 1) == 36 or (Play.life(e, 1) == 38 and paid > 0), "they lose 2 or pay {2}: %d" % Play.life(e, 1))


func test_goblin_spymaster() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Goblin Spymaster")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [0, 0], "only in the rival's")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [0, 1])
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	assert_true(e._must_attack(bear), "all their creatures have to attack")


func test_golden_demise() -> void:
	for blessed in [false, true]:
		var e := _game() if blessed else Play.new_game(db, "Island")
		if not blessed:
			Play.lands(e, db, 0, "Swamp", 3)
		var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
		Play.put(e, db, 1, BF, "Grizzly Bears")
		_quiet(e)
		e.sba.check(e)
		_cast(e, "Golden Demise")
		assert_eq([_have(e, 0, ["Grizzly Bears"]), _have(e, 1, ["Grizzly Bears"])], [[1 if blessed else 0], [0]], "blessed: %s" % blessed)
		assert_true(mine != null)


func test_grim_contest() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Grim Contest", [giant.object_id, bear.object_id])
	assert_eq([_have(e, 1, ["Grizzly Bears"]), giant.damage_marked], [[0], 2])


func test_grizzled_wolverine() -> void:
	var e := _game()
	var beast := Play.put(e, db, 0, BF, "Grizzled Wolverine")
	var wall := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_false(Play.activate(e, 0, beast, Play.ability(beast)).ok, "only while it's blocked")
	e.priority.give(e.state, 0)
	assert_eq(Play.combat(e, [beast], {beast: wall}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	e.priority.give(e.state, 0)
	_use(e, beast, 0)
	assert_eq(_pt(e, beast), [4, 2])
	assert_false(Play.activate(e, 0, beast, Play.ability(beast)).ok, "once a turn")


func test_guard_dogs() -> void:
	for green in [true, false]:
		var e := _game()
		var dogs := Play.put(e, db, 0, BF, "Guard Dogs")
		if green:
			Play.put(e, db, 0, BF, "Llanowar Elves")
		var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
		_quiet(e)
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
		e.interactive_seats = [0]
		e.priority.give(e.state, 0)
		_use(e, dogs, 0, [bear.object_id], {}, _say(["Llanowar", "Guard Dogs"]))
		Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
		assert_eq(Play.life(e, 0), 40 if green else 38, "shares green: %s" % green)


func test_guinan() -> void:
	var e := _game()
	var host := Play.put(e, db, 0, BF, "Guinan, Ancient Advisor")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	bear.entered_turn = 1
	host.entered_turn = 1
	_cast(e, "Hill Giant")
	_use(e, host, 0)
	assert_eq([_plus(Play.on_battlefield(e, 0, "Hill Giant")), _plus(bear), Play.hand(e, 0)], [1, 0, 0])
	host.tapped = false
	_cast(e, "Llanowar Elves")
	_use(e, host, 0)
	assert_eq([_plus(Play.on_battlefield(e, 0, "Hill Giant")), _plus(Play.on_battlefield(e, 0, "Llanowar Elves")), Play.hand(e, 0)], [2, 1, 1], "two counters: a card")


func test_hanweir_battlements() -> void:
	var e := _game()
	var town := Play.put(e, db, 0, BF, "Hanweir Battlements")
	Play.put(e, db, 0, BF, "Hanweir Garrison")
	_quiet(e)
	_use(e, town, 1)
	var both := _all_of(e, 0, "Hanweir, the Writhing Township")
	assert_eq([both.size(), _have(e, 0, ["Hanweir Garrison"])], [1, [0]], "melded")
	if not both.is_empty():
		assert_eq(_pt(e, both[0]), [7, 4])


func test_henry_wu() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Henry Wu, InGen Geneticist")
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Elite Vanguard", [], {}, _say(["Hill Giant", "Yes"]))
	assert_eq([_have(e, 0, ["Hill Giant", "Elite Vanguard"]), Play.hand(e, 0), Play.tokens(e, 0)], [[0, 1], 1, 1], "a card and a Treasure")


func test_hour_of_glory() -> void:
	var e := _game()
	var god := Play.put(e, db, 1, BF, "Kefnet the Mindful")
	for n in ["Kefnet the Mindful", "Shock"]:
		Play.put(e, db, 1, HAND, n)
	_quiet(e)
	_cast(e, "Hour of Glory", [god.object_id])
	assert_eq([_in(e, EXILE, 1, ["Kefnet the Mindful"]), _in(e, HAND, 1, ["Kefnet the Mindful", "Shock"])], [[2], [0, 1]])


func test_ian_malcolm() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Ian Malcolm, Chaotician")
	_quiet(e)
	_stack(e, 1, ["Island", "Island", "Shock", "Hill Giant"])
	for _i in 2:
		e.draw_card(1)
		Play.resolve(e)
	assert_eq(_in(e, EXILE, 1, ["Shock"]), [1], "after the second card")
	var spell: GameObject = e.state.objects[int(e.state.zones.get_zone(EXILE, 1).object_ids[0])]
	e.priority.give(e.state, 0)
	var r := Play.cast(e, 0, spell, [FACE])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38, "you don't own it, so you may cast it")


func test_illuna() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_stack(e, 0, ["Island", "Shock", "Hill Giant"])
	_cast(e, "Illuna, Apex of Wishes", [bear.object_id], {"mode": "mutate"})
	assert_eq([_in(e, HAND, 0, ["Hill Giant"])[0] + _have(e, 0, ["Hill Giant"])[0], _in(e, EXILE, 0, ["Shock", "Island"])], [1, [1, 1]])


func test_innkeepers_talent() -> void:
	var e := _game()
	_cast(e, "Innkeeper's Talent")
	var inn := Play.on_battlefield(e, 0, "Innkeeper's Talent")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_use(e, inn, 0)
	_use(e, inn, 1)
	assert_eq(int(inn.counters.get("level", 0)), 2)
	e.add_counters(bear, "+1/+1", 1, 0)
	assert_eq(_plus(bear), 2, "twice as many")
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq(_plus(bear), 4)
	e.priority.give(e.state, 1)
	var shock := Play.cast(e, 1, Play.put(e, db, 1, HAND, "Shock"), [bear.object_id])
	assert_true(shock.ok, shock.error)
	Play.resolve(e)
	assert_true(_tapped_of(e, 1) == 2 or bear.damage_marked == 0, "ward {1}")


func _tapped_of(e: RulesEngine, pid: int) -> int:
	return e.state.zones.get_zone(BF).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == pid and (e.state.objects[id] as GameObject).tapped).size()


func test_invoke_the_ancients() -> void:
	var e := _game()
	_cast(e, "Invoke the Ancients")
	assert_eq(Play.tokens(e, 0), 2)
	for id in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects[id]
		if o.is_token:
			assert_eq([_pt(e, o), int(o.counters.get("reach", 0)) + int(o.counters.get("vigilance", 0)) + int(o.counters.get("trample", 0))], [[4, 5], 1])


func test_iridescent_hornbeetle() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Iridescent Hornbeetle")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Fangs of Kalonia", [bear.object_id])
	assert_eq(_plus(bear), 2)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 2)


func test_iron_fist_punch() -> void:
	var e := _game()
	var fist := Play.put(e, db, 0, BF, "Iron Fist, Living Weapon")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	assert_eq(_lent(e, fist).size(), 0)
	_cast(e, "Giant Growth", [bear.object_id])
	var punch := _lent(e, fist)
	assert_eq(punch.size(), 1)
	if not punch.is_empty():
		var before := Play.life(e, 1)
		var r := Play.activate(e, 0, fist, punch[0], [FACE])
		assert_true(r.ok, r.error)
		Play.resolve(e)
		assert_eq(before - Play.life(e, 1), 2)


func _lent(e: RulesEngine, o: GameObject) -> Array:
	return e.layers.abilities_for(e.state, o).filter(func(a: Ability) -> bool: return a.kind == &"ACTIVATED" and a.text.contains("damage equal to"))


func test_kaerveks_purge() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Kaervek's Purge", [giant.object_id], {"x": 4})
	assert_eq([_have(e, 1, ["Hill Giant"]), Play.life(e, 1)], [[0], 37])


func test_karmic_justice() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Karmic Justice")
	var stone := Play.put(e, db, 0, BF, "Mind Stone")
	Play.put(e, db, 1, BF, "Hill Giant")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	_they_cast(e, "Doom Blade", [bear.object_id], _say(["Hill Giant", "Yes"]))
	assert_eq(_have(e, 1, ["Hill Giant"]), [1], "a creature doesn't count")
	_they_cast(e, "Shatter", [stone.object_id], _say(["Hill Giant", "Yes"]))
	assert_eq(_have(e, 1, ["Hill Giant"]), [0])


func test_kozileks_return() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Kozilek's Return")
	assert_eq([_have(e, 1, ["Grizzly Bears", "Hill Giant"]), giant.damage_marked], [[0, 1], 2])
	giant.damage_marked = 0
	_cast(e, "Ulamog's Crusher")
	assert_eq([_have(e, 1, ["Hill Giant"]), _have(e, 0, ["Ulamog's Crusher"]), _in(e, EXILE, 0, ["Kozilek's Return"])], [[0], [1], [1]])


func test_krovikan_horror() -> void:
	for above in [true, false]:
		var e := _game()
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		var horror := Play.put(e, db, 0, BF, "Krovikan Horror")
		_quiet(e)
		for o in ([horror, bear] if above else [bear, horror]):
			e.destroy_permanent(o)
			Play.resolve(e)
		Play.to_step(e, EngineEnums.Step.END)
		Play.resolve(e)
		assert_eq(_in(e, HAND, 0, ["Krovikan Horror"]), [1 if above else 0], "a creature card directly above: %s" % above)


func test_lathiel() -> void:
	var e := _game()
	var horse := Play.put(e, db, 0, BF, "Lathiel, the Bounteous Dawn")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.gain_life(0, 3)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_plus(horse), _plus(bear), _plus(Play.on_battlefield(e, 1, "Hill Giant"))], [0, 3, 0])


func test_lava_burst() -> void:
	for spell in ["Lava Burst", "Blaze"]:
		var e := _game()
		var giant := Play.put(e, db, 1, BF, "Hill Giant")
		var healer := Play.put(e, db, 1, BF, "Samite Healer")
		_quiet(e)
		e.priority.give(e.state, 1)
		assert_true(Play.activate(e, 1, healer, Play.ability(healer), [giant.object_id]).ok)
		Play.resolve(e)
		e.priority.give(e.state, 0)
		_cast(e, spell, [giant.object_id], {"x": 3})
		assert_eq(_have(e, 1, ["Hill Giant"]), [0 if spell == "Lava Burst" else 1], spell + ": only the Burst can't be prevented")


func test_lethal_exploit() -> void:
	for n in [0, 1]:
		var e := _game()
		var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
		if n == 1:
			mine.counters["+1/+1"] = 1
		var giant := Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		_cast(e, "Lethal Exploit", [giant.object_id])
		assert_eq(_have(e, 1, ["Hill Giant"]), [1 - n])


func test_mana_web() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Mana Web")
	_quiet(e)
	_they_cast(e, "Shock", [ME])
	assert_eq([_all_of(e, 1, "Mountain").filter(func(o: GameObject) -> bool: return o.tapped).size(), _tapped_of(e, 1)], [4, 4], "every Mountain, nothing else")


func test_mindstorm_crown() -> void:
	for full in [true, false]:
		var e := _game()
		Play.put(e, db, 0, BF, "Mindstorm Crown")
		if full:
			Play.put(e, db, 0, HAND, "Shock")
		_quiet(e)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		assert_eq([Play.hand(e, 0), Play.life(e, 0)], [1, 39] if full else [1, 40])


func test_mirror_of_fate() -> void:
	var e := _game()
	var glass := Play.put(e, db, 0, BF, "Mirror of Fate")
	for n in ["Hill Giant", "Shock"]:
		Play.put(e, db, 0, EXILE, n)
	_quiet(e)
	e.interactive_seats = [0]
	_use(e, glass, 0)
	assert_eq([e.state.zones.get_zone(LIBRARY, 0).object_ids.size(), _in(e, LIBRARY, 0, ["Hill Giant", "Shock"])], [2, [1, 1]])


func test_mirror_of_life_trapping() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Mirror of Life Trapping")
	_quiet(e)
	_cast(e, "Grizzly Bears")
	assert_eq(_in(e, EXILE, 0, ["Grizzly Bears"]), [1])
	_cast(e, "Hill Giant")
	assert_eq([_have(e, 0, ["Grizzly Bears", "Hill Giant"]), _in(e, EXILE, 0, ["Hill Giant"])], [[1, 0], [1]], "the one before comes back")


func test_mizzix() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Mizzix of the Izmagnus")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	assert_eq(_me(e).experience, 1)
	_cast(e, "Lightning Bolt", [FACE])
	assert_eq(_me(e).experience, 1, "one isn't more than one")
	var before := _tapped(e)
	_cast(e, "Lava Axe", [FACE])
	assert_eq([_me(e).experience, _tapped(e) - before], [2, 4], "{1} less")


func test_moonring_mirror() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Moonring Mirror")
	_quiet(e)
	_stack(e, 0, ["Shock", "Hill Giant"])
	e.draw_card(0)
	Play.resolve(e)
	assert_eq([_in(e, HAND, 0, ["Shock"]), e.state.zones.get_zone(EXILE, 0).object_ids.size()], [[1], 1])
	e.interactive_seats = [0]
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([_in(e, HAND, 0, ["Hill Giant", "Shock"]), e.state.zones.get_zone(EXILE, 0).object_ids.size()], [[1, 0], 1], "traded")


func test_moonsilver_key() -> void:
	var e := _game()
	var key := Play.put(e, db, 0, BF, "Moonsilver Key")
	_stack(e, 0, ["Ornithopter", "Mind Stone"])
	_quiet(e)
	e.interactive_seats = [0]
	var offered: Array = []
	_use(e, key, 0, [], {}, func(d: PlayerDecision) -> Variant:
		offered.append(str(d.info))
		return _say(["Mind Stone"]).call(d))
	assert_eq(_in(e, HAND, 0, ["Mind Stone"]), [1])
	assert_false(offered.any(func(t: String) -> bool: return t.contains("Ornithopter")), "no mana from an Ornithopter")


func test_mutalith_vortex_beast() -> void:
	var seen := {}
	for n in 8:
		var e := _game()
		e.state.rng.setup(n * 977 + 3)
		_cast(e, "Mutalith Vortex Beast")
		seen[[Play.hand(e, 0), Play.life(e, 1)]] = true
	assert_true(seen.size() == 2 and seen.has([1, 40]) and seen.has([0, 37]), str(seen))
