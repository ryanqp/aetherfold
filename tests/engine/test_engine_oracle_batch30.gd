@tool
extends McpTestSuite

## Thirtieth group of December 2026 wordings, played with real catalog cards: "That player may pay {2}. If the player doesn't, you
## create a Treasure token." (Smothering Tithe) and "Sacrifice ~ unless you sacrifice a creature." (Contamination).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Smothering Tithe", "Contamination", "Esper Sentinel", "Lightning Bolt", "Grizzly Bears", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch30"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


func _line_read(card_name: String, fragment: String) -> bool:
	var def := db.definition_for(card_name)
	if def == null:
		return false
	for st in db.line_status(def):
		if str(st.line).contains(fragment):
			return bool(st.read)
	return false


func test_lines_are_read() -> void:
	assert_true(_line_read("Smothering Tithe", "may pay {2}"), "Smothering Tithe")
	assert_true(_line_read("Contamination", "unless you sacrifice a creature"), "Contamination")


func test_tithe_makes_treasure_when_they_cant_pay() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Smothering Tithe")
	engine.draw_card(1)
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), 1, "no mana to pay: a Treasure for you")


func test_tithe_ignores_your_own_draws() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Smothering Tithe")
	engine.draw_card(0)
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), 0, "only an opponent's draw")


func test_contamination_eats_a_creature_or_itself() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Contamination")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	engine.state.step = EngineEnums.Step.UNTAP
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Grizzly Bears"), 1, "the Bears were sacrificed")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.BATTLEFIELD, 0, "Contamination"), 1, "Contamination stays")
	var engine2 := _engine()
	_put(engine2, 0, EngineEnums.ZoneId.BATTLEFIELD, "Contamination")
	engine2.state.step = EngineEnums.Step.UNTAP
	engine2.turn._finish_step_and_enter_next()
	Play.resolve(engine2)
	assert_eq(Play.count_in(engine2, EngineEnums.ZoneId.GRAVEYARD, 0, "Contamination"), 1, "no creature: it's sacrificed")


func test_esper_sentinel_draws_unless_they_pay_its_power() -> void:
	assert_true(_line_read("Esper Sentinel", "unless that player pays {X}"), "Esper Sentinel")
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Esper Sentinel")
	Play.lands(engine, db, 1, "Mountain", 1)
	engine.state.active_player_id = 1
	engine.priority.give(engine.state, 1)
	var bolt := _put(engine, 1, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	var hand := Play.hand(engine, 0)
	assert_true(Play.cast(engine, 1, bolt, [TargetingManager.encode_player(0)]).ok)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand + 1, "they couldn't pay {1}: you draw")
