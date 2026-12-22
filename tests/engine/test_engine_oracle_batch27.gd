@tool
extends McpTestSuite

## Twenty-seventh group of December 2026 wordings, played with real catalog cards: "Whenever a creature deals damage to you, destroy
## it" (the damage's source), "When a source an opponent controls deals damage to you", "Target opponent exiles the top card of
## their library. Until end of turn, you may play that card.", an Aura's "Enchanted creature's controller may have it assign its
## combat damage as though it weren't blocked", and Dread's "When ~ is put into a graveyard from anywhere, shuffle it into its
## owner's library".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Dread", "No Mercy", "Awaken the Sky Tyrant", "Knacksaw Clique", "Indomitable Might", "Lightning Bolt",
	"Grizzly Bears", "Hill Giant", "Wall of Stone", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch27"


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
	assert_true(_line_read("No Mercy", "deals damage to you"), "No Mercy")
	assert_true(_line_read("Dread", "deals damage to you"), "Dread")
	assert_true(_line_read("Awaken the Sky Tyrant", "deals damage to you"), "Awaken the Sky Tyrant")
	assert_true(_line_read("Knacksaw Clique", "exiles the top card"), "Knacksaw Clique")


func test_no_mercy_destroys_a_creature_that_hurts_you() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "No Mercy")
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	engine._combat_damage_to_player(giant, 0, 3)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Hill Giant"), 1, "the Giant is destroyed")


func test_no_mercy_ignores_a_bolt() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "No Mercy")
	Play.lands(engine, db, 1, "Mountain", 1)
	engine.state.active_player_id = 1
	engine.priority.give(engine.state, 1)
	var bolt := _put(engine, 1, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	var life := Play.life(engine, 0)
	assert_true(Play.cast(engine, 1, bolt, [TargetingManager.encode_player(0)]).ok)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), life - 3, "the Bolt hits")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.BATTLEFIELD, 0, "No Mercy"), 1, "nothing to destroy (not a creature)")


func test_sky_tyrant_wakes_when_an_opponent_hurts_you() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Awaken the Sky Tyrant")
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	engine._combat_damage_to_player(bears, 0, 2)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Awaken the Sky Tyrant"), 1, "sacrificed")
	assert_eq(Play.tokens(engine, 0), 1, "a 5/5 Dragon")


func test_knacksaw_clique_lets_you_play_their_top_card() -> void:
	var engine := _engine()
	var clique := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Knacksaw Clique")
	clique.tapped = true
	Play.lands(engine, db, 0, "Island", 2)
	assert_true(Play.activate(engine, 0, clique, Play.ability(clique), [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	var ex: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.EXILE, 1)
	assert_eq(ex.object_ids.size(), 1, "their top card is exiled")
	if ex.object_ids.size() == 1:
		assert_true(engine.can_play_from_exile(0, engine.state.objects[ex.object_ids[0]]), "and you may play it this turn")


func test_indomitable_might_lets_its_creature_go_around_a_wall() -> void:
	var engine := _engine()
	var giant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var might := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Indomitable Might")
	might.attached_to = giant.object_id
	var wall := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Wall of Stone")
	var cs := CombatState.new()
	cs.defending_player_id = 1
	cs.attacker_ids.append(giant.object_id)
	cs.blockers[giant.object_id] = [wall.object_id]
	cs.blocks_declared = true
	engine.state.combat = cs
	engine.state.step = EngineEnums.Step.COMBAT_DAMAGE
	var life := Play.life(engine, 1)
	engine.apply_combat_damage()
	assert_eq(Play.life(engine, 1), life - 6, "a 6/6 that can't kill the 0/8 Wall hits the player instead")


func test_dread_shuffles_itself_back() -> void:
	var engine := _engine()
	var dread := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Dread")
	var lib_before: int = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, 0).object_ids.size()
	engine.destroy_permanent(dread)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Dread"), 0, "not in the graveyard")
	assert_eq(engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, 0).object_ids.size(), lib_before + 1, "shuffled into the library")
