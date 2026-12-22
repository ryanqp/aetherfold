@tool
extends McpTestSuite

## Forty-third group of December 2026 wordings, played with real catalog cards: "search your library and/or graveyard for a card
## named <name>, reveal it, and put it into your hand. If you search your library this way, shuffle." (SEARCH_LIB_GY_NAMED: the
## planeswalker decks' companions), "reveal that card" in a library search (Goblin Matron) and "a basic land card or a Gate card"
## (Gatecreeper Vine: a filter with `any`).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Ashiok's Forerunner", "Ashiok, Sculptor of Fears", "Goblin Matron", "Gatecreeper Vine", "Goblin Guide",
	"Grizzly Bears", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch43"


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


func _enter(engine: RulesEngine, card_name: String) -> GameObject:
	var o := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, card_name)
	Play.resolve(engine)
	return o


func test_lines_are_read() -> void:
	assert_false(_line_unread("Ashiok's Forerunner", "a card named"), "Ashiok's Forerunner")
	assert_false(_line_unread("Goblin Matron", "reveal that card"), "Goblin Matron")
	assert_false(_line_unread("Gatecreeper Vine", "or a Gate card"), "Gatecreeper Vine")


func test_forerunner_finds_ashiok_in_the_graveyard() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Ashiok, Sculptor of Fears")
	_enter(engine, "Ashiok's Forerunner")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Ashiok, Sculptor of Fears"), 1, "Ashiok comes back to hand")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Ashiok, Sculptor of Fears"), 0, "from the graveyard")


func test_forerunner_finds_ashiok_in_the_library() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.LIBRARY, "Ashiok, Sculptor of Fears")
	_enter(engine, "Ashiok's Forerunner")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Ashiok, Sculptor of Fears"), 1, "found in the library")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.LIBRARY, 0, "Ashiok, Sculptor of Fears"), 0, "and taken out")


func test_goblin_matron_tutors_a_goblin() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.LIBRARY, "Goblin Guide")
	_enter(engine, "Goblin Matron")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Goblin Guide"), 1, "a Goblin to hand")


func test_gatecreeper_vine_finds_a_basic_land() -> void:
	var engine := Play.new_game(db, "Grizzly Bears")
	_put(engine, 0, EngineEnums.ZoneId.LIBRARY, "Forest")
	_enter(engine, "Gatecreeper Vine")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Forest"), 1, "the basic land to hand")
