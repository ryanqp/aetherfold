@tool
extends McpTestSuite

## Twenty-sixth group of December 2026 wordings, played with real catalog cards: "You may have ~ assign its combat damage as though
## it weren't blocked" (CR 510.1c): asked of a person before combat damage; a bot does it when it couldn't kill every blocker.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Thorn Elemental", "Pride of Lions", "Wall of Stone", "Grizzly Bears", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch26"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


func _blocked(engine: RulesEngine, attacker: GameObject, blocker: GameObject) -> CombatState:
	var cs := CombatState.new()
	cs.defending_player_id = 1
	cs.attacker_ids.append(attacker.object_id)
	cs.blockers[attacker.object_id] = [blocker.object_id]
	cs.blocks_declared = true
	attacker.tapped = true
	engine.state.combat = cs
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.COMBAT_DAMAGE
	return cs


func _line_unread(card_name: String, fragment: String) -> bool:
	var def := db.definition_for(card_name)
	if def == null:
		return true
	for st in db.line_status(def):
		if str(st.line).contains(fragment) and not bool(st.read):
			return true
	return false


func test_lines_are_handled() -> void:
	assert_false(_line_unread("Thorn Elemental", "as though it weren't blocked"), "Thorn Elemental")
	assert_false(_line_unread("Pride of Lions", "as though it weren't blocked"), "Pride of Lions")


func test_bot_tramples_over_a_wall_it_cant_kill() -> void:
	var engine := _engine()
	var thorn := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Thorn Elemental")
	var wall := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Wall of Stone")
	_blocked(engine, thorn, wall)
	var life := Play.life(engine, 1)
	engine.apply_combat_damage()
	assert_eq(Play.life(engine, 1), life - 7, "7 to the player: the 0/8 Wall couldn't be killed")
	assert_eq(wall.damage_marked, 0, "none to the Wall")


func test_bot_kills_a_blocker_it_can_kill() -> void:
	var engine := _engine()
	var thorn := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Thorn Elemental")
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_blocked(engine, thorn, bears)
	var life := Play.life(engine, 1)
	engine.apply_combat_damage()
	assert_eq(Play.life(engine, 1), life, "the player takes nothing")
	assert_eq(bears.damage_marked, 7, "the Bears take it")


func test_a_person_is_asked() -> void:
	var engine := _engine()
	engine.interactive_seats = [0]
	var thorn := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Thorn Elemental")
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_blocked(engine, thorn, bears)
	var life := Play.life(engine, 1)
	engine.apply_combat_damage()
	assert_true(engine.state.pending_decision is PlayerDecision, "asked whether to assign as though unblocked")
	if not (engine.state.pending_decision is PlayerDecision):
		return
	var a := GameAction.new()
	a.kind = GameAction.Kind.SUBMIT_DECISION
	a.player_id = 0
	assert_true(engine.submit(a).ok, "yes")
	assert_eq(Play.life(engine, 1), life - 7, "all 7 to the player")
	assert_eq(bears.damage_marked, 0, "the Bears take none")
