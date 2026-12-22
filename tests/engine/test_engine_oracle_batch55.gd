@tool
extends McpTestSuite

## Fifty-fifth group of December 2026 wordings, played with real catalog cards: library searches "for a green creature card with
## mana value X or less" (filter mv_max_x, worked out from the X paid as the search happens: Green Sun's Zenith) and "for up to two
## basic land cards and/or Gate cards" (Circuitous Route; counts up to ten and X are read too).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Green Sun's Zenith", "Circuitous Route", "Grizzly Bears", "Hill Giant", "Llanowar Elves", "Plains", "Island",
	"Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch55"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


func _line_unread(card_name: String, fragment: String) -> bool:
	var def := db.definition_for(card_name)
	if def == null:
		return true
	for st in db.line_status(def):
		if str(st.line).contains(fragment) and not bool(st.read):
			return true
	return false


func test_lines_are_read() -> void:
	assert_false(_line_unread("Green Sun's Zenith", "mana value X or less"), "Green Sun's Zenith")
	assert_false(_line_unread("Circuitous Route", "and/or Gate cards"), "Circuitous Route")


func test_green_suns_zenith_respects_x() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.LIBRARY, "Grizzly Bears")
	_put(engine, 0, EngineEnums.ZoneId.LIBRARY, "Hill Giant")
	Play.lands(engine, db, 0, "Forest", 3)
	var gsz := _put(engine, 0, EngineEnums.ZoneId.HAND, "Green Sun's Zenith")
	assert_true(Play.cast(engine, 0, gsz, [], {"x": 2}).ok, "cast with X = 2")
	Play.resolve(engine)
	assert_true(Play.on_battlefield(engine, 0, "Grizzly Bears") != null, "a green creature with mana value 2 found")
	assert_true(Play.on_battlefield(engine, 0, "Hill Giant") == null, "Hill Giant isn't green (and costs 4)")


func test_green_suns_zenith_x_one_misses_the_bears() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.LIBRARY, "Grizzly Bears")
	Play.lands(engine, db, 0, "Forest", 2)
	var gsz := _put(engine, 0, EngineEnums.ZoneId.HAND, "Green Sun's Zenith")
	assert_true(Play.cast(engine, 0, gsz, [], {"x": 1}).ok, "cast with X = 1")
	Play.resolve(engine)
	assert_true(Play.on_battlefield(engine, 0, "Grizzly Bears") == null, "mana value 2 is more than X")


func test_circuitous_route_finds_two_basics() -> void:
	var engine := Play.new_game(db, "Grizzly Bears")
	_put(engine, 0, EngineEnums.ZoneId.LIBRARY, "Island")
	_put(engine, 0, EngineEnums.ZoneId.LIBRARY, "Swamp")
	Play.lands(engine, db, 0, "Forest", 4)
	var route := _put(engine, 0, EngineEnums.ZoneId.HAND, "Circuitous Route")
	assert_true(Play.cast(engine, 0, route).ok, "cast it")
	Play.resolve(engine)
	var island := Play.on_battlefield(engine, 0, "Island")
	var swamp := Play.on_battlefield(engine, 0, "Swamp")
	assert_true(island != null and swamp != null, "both basics onto the battlefield")
	if island != null:
		assert_true(island.tapped, "tapped")
