@tool
extends McpTestSuite

## Fifty-eighth group of December 2026 wordings, played with real catalog cards: "target opponent reveals their hand and you choose
## a nonland card from it. Exile that card." (Tidehollow Sculler, DISCARD_CHOSEN exile), "each opponent gains 10 life" (Aria of
## Flame), "each opponent creates a 1/1 white Human creature token" (Slaughter Specialist, CREATE_TOKEN for EACH_OPPONENT), "each
## opponent loses X life and you gain X life, where X is the number of creatures in your party" (Malakir Blood-Priest) and "target
## opponent loses life equal to the number of Elves you control" (Shaman of the Pack).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Tidehollow Sculler", "Aria of Flame", "Slaughter Specialist", "Malakir Blood-Priest", "Shaman of the Pack",
	"Llanowar Elves", "Hill Giant", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch58"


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
	assert_false(_line_unread("Tidehollow Sculler", "you choose a nonland card"), "Tidehollow Sculler")
	assert_false(_line_unread("Aria of Flame", "each opponent gains 10 life"), "Aria of Flame")
	assert_false(_line_unread("Slaughter Specialist", "each opponent creates"), "Slaughter Specialist")
	assert_false(_line_unread("Malakir Blood-Priest", "your party"), "Malakir Blood-Priest")
	assert_false(_line_unread("Shaman of the Pack", "Elves you control"), "Shaman of the Pack")


func test_tidehollow_sculler_exiles_a_nonland_card() -> void:
	var engine := Play.new_game(db)
	_put(engine, 1, EngineEnums.ZoneId.HAND, "Hill Giant")
	_put(engine, 1, EngineEnums.ZoneId.HAND, "Island")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Tidehollow Sculler")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 1, "Hill Giant"), 1, "Hill Giant exiled")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 1, "Island"), 1, "the land stays")


func test_aria_of_flame_gives_the_opponent_life() -> void:
	var engine := Play.new_game(db)
	var life := Play.life(engine, 1)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Aria of Flame")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life + 10, "each opponent gains 10")


func test_slaughter_specialist_gives_the_opponent_a_token() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Slaughter Specialist")
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 1), 1, "the opponent creates a Human")
	assert_eq(Play.tokens(engine, 0), 0, "I don't")


func test_malakir_drains_by_party_size() -> void:
	var engine := Play.new_game(db)
	var theirs := Play.life(engine, 1)
	var mine := Play.life(engine, 0)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Malakir Blood-Priest")
	Play.resolve(engine)
	## (Malakir Blood-Priest is a Vampire Cleric: a party of one)
	assert_eq(Play.life(engine, 1), theirs - 1, "1 from the opponent")
	assert_eq(Play.life(engine, 0), mine + 1, "1 to me")


func test_shaman_of_the_pack_counts_elves() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	var life := Play.life(engine, 1)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Shaman of the Pack")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 2, "two Elves (itself and Llanowar Elves)")
