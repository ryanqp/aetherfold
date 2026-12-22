@tool
extends McpTestSuite

## Fifty-fourth group of December 2026 wordings, played with real catalog cards: "A and B, where X is ..." (the "where X is" now
## reaches both halves: Fell Beast of Mordor - "target opponent loses X life and you gain X life, where X is the number of +1/+1
## counters on it"), "Those creatures gain trample until end of turn" after a group counter (Spider-Man, Miles Morales) and "each
## creature you control with a counter on it gains flying until end of turn" (Baxter).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Fell Beast of Mordor", "Spider-Man, Miles Morales", "Baxter, Fly in the Ointment", "Grizzly Bears",
	"Hill Giant", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch54"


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
	assert_false(_line_unread("Fell Beast of Mordor", "where X is"), "Fell Beast")
	assert_false(_line_unread("Spider-Man, Miles Morales", "Those creatures gain trample"), "Spider-Man")
	assert_false(_line_unread("Baxter, Fly in the Ointment", "with a counter on it gains flying"), "Baxter")


func test_fell_beast_drains_by_its_counters() -> void:
	var engine := Play.new_game(db)
	var beast := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Fell Beast of Mordor")
	beast.counters["+1/+1"] = 3
	var theirs := Play.life(engine, 1)
	var mine := Play.life(engine, 0)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), theirs - 3, "the opponent loses 3")
	assert_eq(Play.life(engine, 0), mine + 3, "and I gain 3 - both halves use X")


func test_spider_man_gives_counters_and_trample() -> void:
	var engine := Play.new_game(db)
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var theirs := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Spider-Man, Miles Morales")
	Play.resolve(engine)
	assert_eq(int(bears.counters.get("+1/+1", 0)), 1, "a counter on my other creature")
	assert_true(engine.has_keyword(bears, "Trample"), "and trample")
	assert_false(engine.has_keyword(theirs, "Trample"), "not the opponent's")


func test_baxter_gives_flying_to_countered_creatures() -> void:
	var engine := Play.new_game(db)
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var giant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	bears.counters["+1/+1"] = 1
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Baxter, Fly in the Ointment")
	Play.resolve(engine)
	assert_true(engine.has_keyword(bears, "Flying"), "the Bears have a counter: flying")
	assert_false(engine.has_keyword(giant, "Flying"), "Hill Giant has none")
