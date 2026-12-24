@tool
extends McpTestSuite

## Who controls a permanent and for how long (engine/layers/holding.gd, lasting.gd; CR 613.1b, 611.2b, 701.12): stealing until end of turn,
## for as long as something is true, for good; giving away; exchanging; and what happens when it ends.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Act of Treason", "Threaten", "Sower of Temptation", "Vedalken Shackles", "Rubinia Soulsinger", "Switcheroo", "Control Magic",
	"Harmless Offering", "Homeward Path", "Agent of Treachery", "Grizzly Bears", "Hill Giant", "Craw Wurm", "Sol Ring", "Darksteel Ingot", "Murder",
	"Glorious Anthem", "Mountain", "Island", "Swamp", "Plains", "Forest"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const GY := EngineEnums.ZoneId.GRAVEYARD

var db: CardDatabase


func suite_name() -> String:
	return "engine_control"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


## To the end of this turn, cleanup included, and into the next one.
func _end_turn(e: RulesEngine) -> void:
	var turn := e.state.turn_number
	var guard := 0
	while e.state.turn_number == turn and guard < 60:
		guard += 1
		if e.state.mode == EngineEnums.EngineMode.AWAITING_DECISION or not (e.state.stack as MagicStack).is_empty():
			Play.resolve(e)
			continue
		e.turn._finish_step_and_enter_next()
		Play.resolve(e)


func _kill(e: RulesEngine, o: GameObject) -> void:
	e.state.zones.move(o.object_id, GY, o.owner_id)
	e.sba.check(e)
	Play.resolve(e)


func test_every_line_is_read() -> void:
	for nm in CARDS:
		assert_eq(db.unread_lines(db.definition_for(nm)).size(), 0, "%s is fully read" % nm)


func test_until_end_of_turn() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	bear.tapped = true
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Act of Treason"), [bear.object_id]).ok, "cast")
	Play.resolve(e)
	assert_eq(bear.controller_id, 0, "yours for the turn")
	assert_true(not bear.tapped, "untapped")
	assert_true(e.has_keyword(bear, "Haste"), "with haste")
	_end_turn(e)
	assert_eq(bear.controller_id, 1, "back with its owner")


func test_goes_back_to_who_had_it() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	## Your own Bears, given away for good first: the opponent is the one who had them.
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var ring := Play.put(e, db, 0, HAND, "Harmless Offering")
	assert_true(Play.cast(e, 0, ring, [TargetingManager.encode_player(1), bear.object_id]).ok, "given away")
	Play.resolve(e)
	assert_eq(bear.controller_id, 1, "the opponent has them")
	Play.lands(e, db, 0, "Mountain", 3)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Threaten"), [bear.object_id]).ok, "borrowed back")
	Play.resolve(e)
	assert_eq(bear.controller_id, 0, "yours for the turn")
	_end_turn(e)
	assert_eq(bear.controller_id, 1, "then the opponent's again, though you own them")


func test_for_as_long_as_it_remains_on_the_battlefield() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 4)
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var sower := Play.put(e, db, 0, HAND, "Sower of Temptation")
	assert_true(Play.cast(e, 0, sower).ok, "cast")
	Play.resolve(e)
	assert_eq(wurm.controller_id, 0, "the Sower takes the Wurm")
	_end_turn(e)
	assert_eq(wurm.controller_id, 0, "and keeps it past the turn")
	_kill(e, Play.on_battlefield(e, 0, "Sower of Temptation"))
	assert_eq(wurm.controller_id, 1, "until the Sower dies")


func test_source_gone_before_it_resolves() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 4)
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var sower := Play.put(e, db, 0, HAND, "Sower of Temptation")
	assert_true(Play.cast(e, 0, sower).ok, "cast")
	## The creature lands and its trigger waits: the Sower is destroyed in response.
	var guard := 0
	while Play.on_battlefield(e, 0, "Sower of Temptation") == null and guard < 10:
		guard += 1
		e.submit(Play.Fixtures.pass_priority(int(e.state.awaiting.get("player_id", 0))))
	var there := Play.on_battlefield(e, 0, "Sower of Temptation")
	assert_true(there != null, "it's on the battlefield")
	e.state.zones.move(there.object_id, GY, there.owner_id)
	Play.resolve(e)
	assert_eq(wurm.controller_id, 1, "the duration ended before it began (CR 611.2b)")


func test_for_as_long_as_it_remains_tapped() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 4)
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var shackles := Play.put(e, db, 0, BF, "Vedalken Shackles")
	var ab := Play.ability(shackles, &"ACTIVATED")
	assert_true(not Play.activate(e, 0, shackles, ab, [wurm.object_id]).ok or e.state.mode == EngineEnums.EngineMode.CASTING, "power 6 is more than four Islands")
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 4)
	bear = Play.put(e, db, 1, BF, "Grizzly Bears")
	shackles = Play.put(e, db, 0, BF, "Vedalken Shackles")
	assert_true(Play.activate(e, 0, shackles, Play.ability(shackles, &"ACTIVATED"), [bear.object_id]).ok, "activated")
	Play.resolve(e)
	assert_eq(bear.controller_id, 0, "yours while the Shackles stay tapped")
	shackles.tapped = false
	e.sba.check(e)
	assert_eq(bear.controller_id, 1, "untapping them gives it back")


func test_exchange() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 5)
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	var theirs := Play.put(e, db, 1, BF, "Craw Wurm")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Switcheroo"), [mine.object_id, theirs.object_id]).ok, "cast")
	Play.resolve(e)
	assert_eq(mine.controller_id, 1, "yours goes over")
	assert_eq(theirs.controller_id, 0, "theirs comes to you")
	_end_turn(e)
	assert_eq(theirs.controller_id, 0, "for good")


func test_exchange_needs_two_controllers() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 5)
	var a := Play.put(e, db, 1, BF, "Grizzly Bears")
	var b := Play.put(e, db, 1, BF, "Craw Wurm")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Switcheroo"), [a.object_id, b.object_id]).ok, "cast")
	Play.resolve(e)
	assert_eq([a.controller_id, b.controller_id], [1, 1], "nothing changes when one player has both (CR 701.12b)")


func test_aura_takes_and_a_later_effect_wins() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 4)
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Control Magic"), [wurm.object_id]).ok, "cast")
	Play.resolve(e)
	assert_eq(wurm.controller_id, 0, "enchanted: yours")
	e.state.active_player_id = 1
	e.priority.give(e.state, 1)
	Play.lands(e, db, 1, "Mountain", 3)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Threaten"), [wurm.object_id]).ok, "borrowed by the opponent")
	Play.resolve(e)
	assert_eq(wurm.controller_id, 1, "the later effect wins (CR 613.7)")
	_end_turn(e)
	assert_eq(wurm.controller_id, 0, "and the Aura again once it's over")
	_kill(e, Play.on_battlefield(e, 0, "Control Magic"))
	assert_eq(wurm.controller_id, 1, "without the Aura it goes back")


func test_everyone_gets_their_own_back() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Harmless Offering"), [TargetingManager.encode_player(1), bear.object_id]).ok, "given away")
	Play.resolve(e)
	var path := Play.put(e, db, 0, BF, "Homeward Path")
	assert_true(Play.activate(e, 0, path, Play.ability(path, &"ACTIVATED")).ok, "activated")
	Play.resolve(e)
	assert_eq(bear.controller_id, 0, "yours again")


func test_a_stolen_creature_stops_attacking() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 1, "Mountain", 3)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_true(AbilityExecutor.Holding.give(e, StackEntry.new(), bear, 1, ""), "control changes")
	assert_true(not AbilityExecutor.Holding.leave_combat(e, bear.object_id), "it isn't in combat")
	assert_eq(bear.controller_id, 1, "the new controller")
	assert_true(bear.summoned_this_turn, "it has summoning sickness for them (CR 302.6)")
