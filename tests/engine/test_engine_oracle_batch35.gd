@tool
extends McpTestSuite

## Thirty-fifth group of December 2026 wordings, played with real catalog cards: "As ~ enters, choose a player / an opponent"
## (`GameObject.chosen_player`), True-Name Nemesis's protection from the chosen player (CR 702.16j), Stuffy Doll ("deals that much
## damage to the chosen player", "deals 1 damage to itself"), and "At the beginning of the chosen player's upkeep" with "where X is
## the number of cards in their hand minus 4" (Black Vise) / "3 minus the number of cards in their hand" (The Rack).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["True-Name Nemesis", "Stuffy Doll", "Black Vise", "The Rack", "Lightning Bolt", "Grizzly Bears", "Hill Giant",
	"Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch35"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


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


func _upkeep_of(engine: RulesEngine, pid: int) -> void:
	engine.state.active_player_id = pid
	engine.state.step = EngineEnums.Step.UNTAP
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)


func test_lines_are_read() -> void:
	assert_false(_line_unread("True-Name Nemesis", "choose a player"), "True-Name Nemesis's choice")
	assert_false(_line_unread("True-Name Nemesis", "protection from the chosen player"), "its protection")
	assert_false(_line_unread("Stuffy Doll", "the chosen player"), "Stuffy Doll's trigger")
	assert_false(_line_unread("Stuffy Doll", "damage to itself"), "Stuffy Doll's ability")
	assert_false(_line_unread("Black Vise", "chosen player's upkeep"), "Black Vise")
	assert_false(_line_unread("The Rack", "chosen player's upkeep"), "The Rack")


func test_true_name_nemesis_is_protected_from_the_opponent() -> void:
	var engine := _engine()
	var tnn := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "True-Name Nemesis")
	assert_eq(tnn.chosen_player, 1, "the bot's choice: the opponent")
	Play.lands(engine, db, 1, "Mountain", 1)
	engine.state.active_player_id = 1
	engine.priority.give(engine.state, 1)
	var bolt := _put(engine, 1, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_false(Play.cast(engine, 1, bolt, [tnn.object_id]).ok, "the chosen player can't target it")
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var cs := CombatState.new()
	cs.defending_player_id = 1
	cs.attacker_ids.append(tnn.object_id)
	engine.state.combat = cs
	engine.state.active_player_id = 0
	assert_false(engine.can_block_attacker(giant.object_id, tnn.object_id), "nor block it")


func test_stuffy_doll_passes_its_damage_on() -> void:
	var engine := _engine()
	var doll := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Stuffy Doll")
	var life := Play.life(engine, 1)
	var ab := Play.ability(doll)
	assert_true(Play.activate(engine, 0, doll, ab).ok, "{T}: 1 damage to itself")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 1, "and 1 to the chosen player")
	assert_eq(doll.zone, EngineEnums.ZoneId.BATTLEFIELD, "indestructible, it stays")


func test_black_vise_punishes_a_full_hand() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Black Vise")
	for i in 6:
		_put(engine, 1, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	var life := Play.life(engine, 1)
	_upkeep_of(engine, 1)
	## (their draw step comes after the upkeep: six cards at the upkeep)
	assert_eq(Play.life(engine, 1), life - 2, "six cards: 2 damage")


func test_the_rack_punishes_an_empty_hand() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "The Rack")
	_put(engine, 1, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	var life := Play.life(engine, 1)
	_upkeep_of(engine, 1)
	assert_eq(Play.life(engine, 1), life - 2, "one card: 2 damage")
	var life2 := Play.life(engine, 0)
	_upkeep_of(engine, 0)
	assert_eq(Play.life(engine, 0), life2, "not on your own upkeep")
