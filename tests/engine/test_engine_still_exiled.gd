@tool
extends McpTestSuite
## "If you haven't cast it, return it ..." and "has controlled continuously since the beginning of the turn".

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Norritt", "Nettling Imp", "Siren's Call", "Total War", "Rocket Launcher", "Psychic Theft", "Planeswalker's Mischief", "Glimpse the Impossible",
	"Mnemonic Betrayal", "Dragonhawk, Fate's Tempest"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Craw Wurm", "Shock", "Lightning Bolt", "Mountain", "Island", "Swamp", "Forest", "Wall of Stone"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD

var db


func suite_name() -> String:
	return "engine_still_exiled"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


## (Play.put has what it puts there count as having been there since the turn began)
func _fresh(o: GameObject) -> GameObject:
	o.summoned_this_turn = true
	return o


func _old(o):
	o.summoned_this_turn = false
	return o


func test_norritt_only_takes_creatures_there_since_the_turn_began() -> void:
	for pick in 3:
		var e = Play.new_game(db)
		var imp = _old(Play.put(e, db, 0, BF, "Norritt"))
		var fresh = _fresh(Play.put(e, db, 0, BF, "Grizzly Bears"))
		var old = _old(Play.put(e, db, 0, BF, "Hill Giant"))
		var theirs = _old(Play.put(e, db, 1, BF, "Craw Wurm"))
		var ab = Play.ability(imp, &"ACTIVATED", 1)
		var got = Play.activate(e, 0, imp, ab, [[old, fresh, theirs][pick].object_id]).ok
		if pick > 0:
			assert_false(got, "it just came" if pick == 1 else "not the active player's")
			continue
		assert_true(got)
		Play.resolve(e)
		Play.to_step(e, EngineEnums.Step.CLEANUP)
		assert_eq(Play.on_battlefield(e, 0, "Hill Giant"), null, "it stayed home")
		assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null)


func test_total_war_destroys_those_who_stay_home() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 1, BF, "Total War")
	var hero = _old(Play.put(e, db, 0, BF, "Craw Wurm"))
	_old(Play.put(e, db, 0, BF, "Hill Giant"))
	_old(Play.put(e, db, 0, BF, "Wall of Stone"))
	_fresh(Play.put(e, db, 0, BF, "Grizzly Bears"))
	_old(Play.put(e, db, 1, BF, "Hill Giant"))
	assert_eq(Play.combat(e, [hero]), "")
	assert_true(Play.on_battlefield(e, 0, "Craw Wurm") != null, "it attacked")
	assert_eq(Play.on_battlefield(e, 0, "Hill Giant"), null)
	assert_true(Play.on_battlefield(e, 0, "Wall of Stone") != null, "a Wall")
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null, "new this turn")
	assert_true(Play.on_battlefield(e, 1, "Hill Giant") != null, "not the attacking player's")


func test_rocket_launcher_waits_a_turn() -> void:
	var e = Play.new_game(db)
	var gun = _fresh(Play.put(e, db, 0, BF, "Rocket Launcher"))
	Play.lands(e, db, 0, "Mountain", 2)
	var ab = Play.ability(gun, &"ACTIVATED")
	assert_false(Play.activate(e, 0, gun, ab, [TargetingManager.PLAYER_ID_BASE + 1]).ok, "just built")
	_old(gun)
	assert_true(Play.activate(e, 0, gun, ab, [TargetingManager.PLAYER_ID_BASE + 1]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39)
	Play.to_step(e, EngineEnums.Step.CLEANUP)
	assert_eq(Play.on_battlefield(e, 0, "Rocket Launcher"), null)


func test_psychic_theft_gives_back_what_wasnt_cast() -> void:
	for cast_it in [false, true]:
		var e = Play.new_game(db)
		Play.lands(e, db, 0, "Island", 2)
		Play.lands(e, db, 0, "Mountain", 1)
		Play.put(e, db, 1, HAND, "Shock")
		assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Psychic Theft"), [TargetingManager.PLAYER_ID_BASE + 1]).ok)
		Play.resolve(e)
		assert_eq(Play.count_in(e, EXILE, 1, "Shock"), 1)
		if cast_it:
			var held = e.state.objects[e.state.zones.get_zone(EXILE, 1).object_ids[0]]
			assert_true(Play.cast(e, 0, held, [TargetingManager.PLAYER_ID_BASE + 1]).ok)
			Play.resolve(e)
			assert_eq(Play.life(e, 1), 38)
		Play.to_step(e, EngineEnums.Step.CLEANUP)
		assert_eq(Play.count_in(e, HAND, 1, "Shock"), 0 if cast_it else 1)
		assert_eq(Play.count_in(e, GRAVEYARD, 1, "Shock"), 1 if cast_it else 0)


func test_glimpse_makes_spawn_of_what_is_left() -> void:
	var e = Play.new_game(db, "Mountain")
	Play.lands(e, db, 0, "Mountain", 3)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Glimpse the Impossible")).ok)
	Play.resolve(e)
	var ids: Array = e.state.zones.get_zone(EXILE, 0).object_ids.duplicate()
	assert_eq(ids.size(), 3)
	assert_true(e.submit(Fixtures.play_land(0, ids[0])).ok)
	Play.to_step(e, EngineEnums.Step.CLEANUP)
	assert_eq(e.state.zones.get_zone(EXILE, 0).object_ids.size(), 0)
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Mountain"), 2)
	assert_eq(Play.tokens(e, 0), 2, "a Spawn for each of the two")
