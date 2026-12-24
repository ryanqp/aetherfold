@tool
extends McpTestSuite

## Fifteenth group of December 2026 wordings, played with real catalog cards: "destroy it at end of combat" on a block trigger,
## "that creature doesn't untap ..." for the creature it blocks, Finest Hour's extra combat (exalted's "attacks alone" with "if
## it's the first combat phase of the turn"), "Each player draws X cards", "you lose that much life" and "Whenever a creature
## attacks you".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Cinder Wall", "Labyrinth Minotaur", "Finest Hour", "Fascination", "Filthy Cur", "Briar Patch", "Maze of Ith", "Luminous Guardian", "Vampire Nighthawk", "Skola Grovedancer", "Walk the Aeons", "Unshakable Tail", "Yathan Roadwatcher", "Grizzly Bears",
	"Lightning Bolt", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch15"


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
	assert_true(_line_read("Cinder Wall", "destroy it at end of combat"), "Cinder Wall")
	assert_true(_line_read("Labyrinth Minotaur", "doesn't untap"), "Labyrinth Minotaur")
	assert_true(_line_read("Finest Hour", "first combat phase"), "Finest Hour")
	assert_true(_line_read("Filthy Cur", "you lose that much life"), "Filthy Cur")
	assert_true(_line_read("Briar Patch", "attacks you"), "Briar Patch")


func _block(engine: RulesEngine, attacker: GameObject, blocker: GameObject) -> void:
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_BLOCKERS
	var cs := CombatState.new()
	cs.defending_player_id = 1
	cs.attacker_ids.append(attacker.object_id)
	attacker.tapped = true
	engine.state.combat = cs
	engine.priority.give(engine.state, 1)
	var b := GameAction.new()
	b.kind = GameAction.Kind.DECLARE_BLOCKERS
	b.player_id = 1
	b.extra = {blockers = {attacker.object_id: [blocker.object_id]}}
	assert_true(engine.submit(b).ok, "blocks declared")
	Play.resolve(engine)


func test_labyrinth_minotaur_freezes_what_it_blocks() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var mino := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Labyrinth Minotaur")
	_block(engine, bears, mino)
	assert_true(bool(bears.marks.get("frozen", false)), "the blocked creature won't untap next time")


func test_cinder_wall_is_destroyed_after_blocking() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var wall := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Cinder Wall")
	_block(engine, bears, wall)
	assert_true(bool(wall.marks.get("destroy at end of combat", false)), "marked to be destroyed at end of combat")


func test_filthy_cur_loses_life() -> void:
	var engine := _engine()
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Filthy Cur")
	var cur := Play.on_battlefield(engine, 1, "Filthy Cur")
	Play.lands(engine, db, 0, "Mountain", 1)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	var life := Play.life(engine, 1)
	assert_true(Play.cast(engine, 0, bolt, [cur.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 3, "its controller lost as much life as the damage")


func test_fascination_each_player_draws_x() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Island", 4)
	var fas := _put(engine, 0, EngineEnums.ZoneId.HAND, "Fascination")
	var mine := Play.hand(engine, 0)
	var theirs := Play.hand(engine, 1)
	assert_true(Play.cast(engine, 0, fas, [], {"x": 2, "modes": [0]}).ok)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), mine - 1 + 2, "you drew two (Fascination left your hand)")
	assert_eq(Play.hand(engine, 1), theirs + 2, "and so did the opponent")


func test_finest_hour_adds_a_combat() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Finest Hour")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	bears.summoned_this_turn = false
	engine.state.combats_this_turn = 1
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_ATTACKERS
	engine.state.awaiting = {"player_id": 0}
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_ATTACKERS
	a.player_id = 0
	a.extra = {attackers = [bears.object_id]}
	assert_true(engine.submit(a).ok)
	Play.resolve(engine)
	assert_false(bears.tapped, "untapped by Finest Hour")
	assert_eq(engine.state.pending_phases.size(), 1, "an additional combat phase is coming")


func test_maze_of_ith_stops_combat_damage_both_ways() -> void:
	assert_true(_line_read("Maze of Ith", "dealt to and dealt by"), "Maze of Ith")
	assert_true(_line_read("Luminous Guardian", "block an additional creature this turn"), "Luminous Guardian")
	var engine := _engine()
	var hawk := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Vampire Nighthawk")
	var maze := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Maze of Ith")
	var cs := CombatState.new()
	cs.defending_player_id = 1
	cs.attacker_ids.append(hawk.object_id)
	hawk.tapped = true
	engine.state.combat = cs
	engine.priority.give(engine.state, 1)
	assert_true(Play.activate(engine, 1, maze, Play.ability(maze), [hawk.object_id]).ok, "Maze of Ith on the attacker")
	Play.resolve(engine)
	assert_false(hawk.tapped, "untapped")
	engine.state.step = EngineEnums.Step.COMBAT_DAMAGE
	var life1 := Play.life(engine, 1)
	var life0 := Play.life(engine, 0)
	assert_eq(engine.apply_prevention(null, 1, 2, hawk.object_id, true), 0, "its combat damage to the player is prevented")
	assert_eq(Play.life(engine, 1), life1)
	assert_eq(Play.life(engine, 0), life0, "so no lifelink either")

func test_graveyard_from_anywhere_and_extra_turns() -> void:
	assert_true(_line_read("Skola Grovedancer", "from anywhere"), "Skola Grovedancer")
	assert_true(_line_read("Walk the Aeons", "takes an extra turn"), "Walk the Aeons")
	assert_true(_line_read("Unshakable Tail", "from your library"), "Unshakable Tail")
	assert_true(_line_read("Unshakable Tail", "at the beginning of your upkeep"), "enters and at the beginning of your upkeep")
	var engine := Play.new_game(db, "Forest")
	var grove := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Skola Grovedancer")
	Play.lands(engine, db, 0, "Forest", 3)
	var life := Play.life(engine, 0)
	assert_true(Play.activate(engine, 0, grove, Play.ability(grove)).ok, "mill a card")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), life + 1, "a land card went to the graveyard from the library: gain 1 life")

func test_reflexive_trigger_targets_after_the_mill() -> void:
	assert_true(_line_read("Yathan Roadwatcher", "When you do"), "Yathan Roadwatcher")
	var engine := Play.new_game(db, "Grizzly Bears")
	Play.lands(engine, db, 0, "Plains", 1)
	Play.lands(engine, db, 0, "Swamp", 1)
	Play.lands(engine, db, 0, "Forest", 2)
	var yr := _put(engine, 0, EngineEnums.ZoneId.HAND, "Yathan Roadwatcher")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Grizzly Bears"), 0, "nothing in the graveyard yet")
	assert_true(Play.cast(engine, 0, yr).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Grizzly Bears"), 3, "four milled, one came back")
	assert_true(Play.on_battlefield(engine, 0, "Grizzly Bears") != null, "the reflexive trigger chose a card the mill had just put there")