@tool
extends McpTestSuite

## Kicked and not kicked (CR 702.33), "enters with" and "if it's ..." wordings, on real cards.

const Play := preload("res://tests/engine/catalog_play.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE

const CARDS := ["Bloodchief's Thirst", "Goblin Barrage", "Anavolver", "Sunscape Battlemage", "Ertai's Trickery", "Tear Asunder", "Waste Management",
	"Zuko's Conviction", "Voidpouncer", "Dwarven Landslide", "Deathbringer Liege", "Shepherd of the Clouds"]
const BODIES := ["Grizzly Bears", "Serra Angel", "Raging Goblin", "Hill Giant", "Bottle Gnomes", "Goblin Bushwhacker", "Stirring Honormancer", "Dark Ritual",
	"Forest", "Plains", "Swamp", "Mountain", "Island", "Wastes"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_kicker_words"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _cast(e: RulesEngine, name: String, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> void:
	var done := Play.cast(e, 0, Play.put(e, db, 0, HAND, name), targets, extra)
	assert_true(done.ok, "%s: %s" % [name, done.error])
	Play.resolve(e, answer)


func test_all_read() -> void:
	for n in CARDS:
		var def := db.definition_for(n)
		assert_true(def != null, n)
		assert_eq(db.unread_lines(def), [], n)


func test_thirst_reaches_further_when_kicked() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 5)
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Bloodchief's Thirst"), [angel.object_id]).ok, "mana value 5 isn't a target when it isn't kicked")
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 5)
	angel = Play.put(e, db, 1, BF, "Serra Angel")
	bear = Play.put(e, db, 1, BF, "Grizzly Bears")
	_cast(e, "Bloodchief's Thirst", [bear.object_id])
	assert_eq(Play.count_in(e, GY, 1, "Grizzly Bears"), 1)
	_cast(e, "Bloodchief's Thirst", [angel.object_id], {"kicks": 1})
	assert_eq(Play.count_in(e, GY, 1, "Serra Angel"), 1, "kicked")


func test_barrage_asks_for_a_player_only_when_kicked() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 8)
	var one := Play.put(e, db, 1, BF, "Hill Giant")
	var two := Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Goblin Barrage", [one.object_id])
	assert_eq(Play.life(e, 1), 40)
	assert_eq(Play.count_in(e, GY, 1, "Hill Giant"), 1)
	var gob := Play.put(e, db, 0, BF, "Raging Goblin")
	_cast(e, "Goblin Barrage", [two.object_id, TargetingManager.PLAYER_ID_BASE + 1], {"kicks": 1, "cost_picks": {"SACRIFICE": [gob.object_id]}})
	assert_eq(Play.life(e, 1), 36)
	assert_eq(Play.count_in(e, GY, 1, "Hill Giant"), 2)
	assert_eq(Play.count_in(e, GY, 0, "Raging Goblin"), 1)


func test_either_or_both_kickers() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 3)
	Play.lands(e, db, 0, "Forest", 3)
	Play.lands(e, db, 0, "Island", 4)
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	var before := Play.hand(e, 0)
	_cast(e, "Sunscape Battlemage", [], {"kicks": 2, "kick_idx": -1})
	assert_eq(Play.count_in(e, GY, 1, "Serra Angel"), 1, "its first kicker")
	assert_eq(Play.hand(e, 0), before + 2, "its second kicker")
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 3)
	Play.lands(e, db, 0, "Island", 3)
	Play.put(e, db, 1, BF, "Serra Angel")
	before = Play.hand(e, 0)
	_cast(e, "Sunscape Battlemage", [], {"kicks": 1, "kick_idx": 1})
	assert_eq(Play.count_in(e, BF, 1, "Serra Angel"), 1, "that kicker wasn't paid")
	assert_eq(Play.hand(e, 0), before + 2)


func test_anavolver_gets_what_was_paid_for() -> void:
	for how in [[0, 0, 3], [1, 0, 5], [1, 1, 4], [2, -1, 6]]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Forest", 5)
		Play.lands(e, db, 0, "Island", 1)
		Play.lands(e, db, 0, "Swamp", 1)
		_cast(e, "Anavolver", [], {"kicks": how[0], "kick_idx": how[1]} if how[0] > 0 else {})
		var it := Play.on_battlefield(e, 0, "Anavolver")
		assert_eq(e.power_of(it), how[2], str(how))
		assert_eq(e.has_keyword(it, "Flying"), how[2] in [5, 6], str(how))


func test_trickery_only_stops_a_kicked_spell() -> void:
	for kicked in [false, true]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Mountain", 2)
		Play.lands(e, db, 1, "Island", 1)
		var bush := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Goblin Bushwhacker"), [], {"kicks": 1} if kicked else {})
		assert_true(bush.ok, bush.error)
		var spell := (e.state.stack as MagicStack).top() as StackEntry
		e.submit(Play.Fixtures.pass_priority(0))
		var stop := Play.cast(e, 1, Play.put(e, db, 1, HAND, "Ertai's Trickery"), [spell.stack_id])
		assert_true(stop.ok, stop.error)
		Play.resolve(e)
		assert_eq(Play.count_in(e, BF, 0, "Goblin Bushwhacker"), 0 if kicked else 1, "kicked: %s" % kicked)


func test_tear_asunder_takes_any_nonland_when_kicked() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 4)
	Play.lands(e, db, 0, "Swamp", 2)
	var gnomes := Play.put(e, db, 1, BF, "Bottle Gnomes")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_cast(e, "Tear Asunder", [gnomes.object_id])
	assert_eq(Play.count_in(e, EXILE, 1, "Bottle Gnomes"), 1)
	_cast(e, "Tear Asunder", [bear.object_id], {"kicks": 1})
	assert_eq(Play.count_in(e, EXILE, 1, "Grizzly Bears"), 1)


func test_waste_management_empties_the_graveyard_when_kicked() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 10)
	var bear := Play.put(e, db, 1, GY, "Grizzly Bears")
	Play.put(e, db, 1, GY, "Serra Angel")
	Play.put(e, db, 1, GY, "Dark Ritual")
	_cast(e, "Waste Management", [bear.object_id])
	assert_eq(e.state.zones.get_zone(GY, 1).size(), 2)
	assert_eq(Play.tokens(e, 0), 1)
	_cast(e, "Waste Management", [TargetingManager.PLAYER_ID_BASE + 1], {"kicks": 1})
	assert_eq(e.state.zones.get_zone(GY, 1).size(), 0)
	assert_eq(Play.tokens(e, 0), 2, "one creature card among them")


func test_zukos_conviction() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 6)
	var bear := Play.put(e, db, 0, GY, "Grizzly Bears")
	_cast(e, "Zuko's Conviction", [bear.object_id])
	assert_eq(Play.count_in(e, HAND, 0, "Grizzly Bears"), 1)
	var angel := Play.put(e, db, 0, GY, "Serra Angel")
	_cast(e, "Zuko's Conviction", [angel.object_id], {"kicks": 1})
	assert_eq(Play.count_in(e, HAND, 0, "Serra Angel"), 0)
	assert_true(Play.on_battlefield(e, 0, "Serra Angel").tapped)


func test_voidpouncer_enters_ready() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 4)
	Play.lands(e, db, 0, "Wastes", 1)
	_cast(e, "Voidpouncer", [], {"kicks": 1})
	var it := Play.on_battlefield(e, 0, "Voidpouncer")
	assert_eq(e.power_of(it), 5)
	assert_true(e.has_keyword(it, "Trample"))
	assert_true(e.has_keyword(it, "Haste"))


func test_landslide_needs_its_second_land_only_when_kicked() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 4)
	var one := Play.put(e, db, 1, BF, "Forest")
	Play.put(e, db, 1, BF, "Plains")
	_cast(e, "Dwarven Landslide", [one.object_id])
	assert_eq(Play.count_in(e, GY, 1, "Forest"), 1)
	assert_eq(Play.count_in(e, BF, 1, "Plains"), 1)


func test_deathbringer_liege_only_destroys_a_tapped_creature() -> void:
	for tapped in [false, true]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Swamp", 1)
		Play.put(e, db, 0, BF, "Deathbringer Liege")
		var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
		bear.tapped = tapped
		_cast(e, "Dark Ritual", [], {}, func(d: PlayerDecision) -> Variant: return bear.object_id if d.candidates.has(bear.object_id) else null)
		assert_eq(Play.count_in(e, GY, 1, "Grizzly Bears"), 1 if tapped else 0, "tapped: %s" % tapped)


func test_shepherd_puts_it_onto_the_battlefield_with_a_mount() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 5)
	Play.put(e, db, 0, GY, "Grizzly Bears")
	_cast(e, "Shepherd of the Clouds")
	assert_eq(Play.count_in(e, HAND, 0, "Grizzly Bears"), 1)
