@tool
extends McpTestSuite

## Fifty-ninth group of December 2026 wordings, played with real catalog cards: a group granted a quoted ability by a static
## ('Sliver creatures you control have "When this creature enters, it deals 1 damage to target player or planeswalker and you gain
## 1 life."' - Lavabelly Sliver; 'Commander creatures you own have "Whenever an artifact or creature you control dies, each opponent
## loses 1 life."' - Agent of the Iron Throne, Query `owner: SOURCE_CONTROLLER`).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Lavabelly Sliver", "Metallic Sliver", "Agent of the Iron Throne", "Grizzly Bears", "Hill Giant", "Lightning Bolt",
	"Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch59"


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
	assert_false(_line_unread("Lavabelly Sliver", "Sliver creatures you control have"), "Lavabelly Sliver")
	assert_false(_line_unread("Agent of the Iron Throne", "Commander creatures you own have"), "Agent of the Iron Throne")


func test_lavabelly_gives_every_sliver_its_etb() -> void:
	var engine := Play.new_game(db)
	var theirs := Play.life(engine, 1)
	var mine := Play.life(engine, 0)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Lavabelly Sliver")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), theirs - 1, "its own entering: 1 damage")
	assert_eq(Play.life(engine, 0), mine + 1, "and 1 life")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Metallic Sliver")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), theirs - 2, "another Sliver entering has it too")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), theirs - 2, "a non-Sliver doesn't")


func test_agent_of_the_iron_throne_arms_the_commander() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Agent of the Iron Throne")
	var commander := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	commander.is_commander = true
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var life := Play.life(engine, 1)
	Play.lands(engine, db, 0, "Mountain", 1)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(Play.cast(engine, 0, bolt, [bears.object_id]).ok, "Lightning Bolt my own Bears")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 1, "the commander's granted trigger: each opponent loses 1")


func test_a_non_commander_gets_nothing() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Agent of the Iron Throne")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var life := Play.life(engine, 1)
	Play.lands(engine, db, 0, "Mountain", 1)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(Play.cast(engine, 0, bolt, [bears.object_id]).ok, "Lightning Bolt my own Bears")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life, "no commander: no trigger")
