@tool
extends McpTestSuite

## Eighteenth group of December 2026 wordings, played with real catalog cards: "If a creature an opponent controls would die,
## exile it instead" (CR 614.6), a spell that shuffles itself back ("Shuffle Black Sun's Zenith into its owner's library"), the
## upkeep of an enchanted land's controller, "Whenever you cast an instant or sorcery spell from your hand" and "Whenever you
## lose life".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Vren, the Relentless", "Black Sun's Zenith", "Cursed Land", "Cryptic Pursuit", "Brazen Dwarf", "Gonti's Machinations", "Wolf-Skull Shaman", "Llanowar Elves", "Tactical Officer", "Unscrupulous Agent", "Crystallization", "Grizzly Bears", "Hill Giant",
	"Lightning Bolt", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch18"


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
	assert_true(_line_read("Vren, the Relentless", "exile it instead"), "Vren")
	assert_true(_line_read("Black Sun's Zenith", "Shuffle"), "Black Sun's Zenith")
	assert_true(_line_read("Cursed Land", "enchanted land's controller"), "Cursed Land")
	assert_true(_line_read("Cryptic Pursuit", "from your hand"), "Cryptic Pursuit")


func test_vren_exiles_opposing_creatures_that_die() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Vren, the Relentless")
	var theirs := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var mine := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	engine.destroy_permanent(theirs)
	engine.destroy_permanent(mine)
	engine.sba.check(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 1, "Grizzly Bears"), 1, "the opponent's creature was exiled")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Hill Giant"), 1, "yours still dies normally")


func test_black_suns_zenith_goes_back_into_the_library() -> void:
	var engine := _engine()
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Swamp", 3)
	var bsz := _put(engine, 0, EngineEnums.ZoneId.HAND, "Black Sun's Zenith")
	var lib := engine.library_size(0)
	assert_true(Play.cast(engine, 0, bsz, [], {"x": 1}).ok)
	Play.resolve(engine)
	assert_eq(int(bears.counters.get("-1/-1", 0)), 1, "a -1/-1 counter on each creature")
	assert_eq(engine.library_size(0), lib + 1, "shuffled into its owner's library")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Black Sun's Zenith"), 0, "not in the graveyard")


func test_cursed_land_on_its_controllers_upkeep() -> void:
	var engine := _engine()
	Play.lands(engine, db, 1, "Forest", 1)
	var forest := Play.on_battlefield(engine, 1, "Forest")
	var curse := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Cursed Land")
	curse.attached_to = forest.object_id
	var life := Play.life(engine, 1)
	engine.state.active_player_id = 1
	engine.state.step = EngineEnums.Step.UNTAP
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 1, "1 damage to the enchanted land's controller at their upkeep")


func test_life_loss_and_dice_triggers_are_read() -> void:
	assert_true(_line_read("Brazen Dwarf", "roll one or more dice"), "Brazen Dwarf")
	assert_true(_line_read("Gonti's Machinations", "lose life for the first time each turn"), "Gonti's Machinations")


func test_gontis_machinations_first_loss_only() -> void:
	var engine := _engine()
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Gonti's Machinations")
	Play.lands(engine, db, 0, "Mountain", 2)
	var b1 := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(Play.cast(engine, 0, b1, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_eq(engine.state.players[1].energy, 1, "first life loss this turn: {E}")
	var b2 := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(Play.cast(engine, 0, b2, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_eq(engine.state.players[1].energy, 1, "not again the same turn")

func test_kinship_needs_a_shared_creature_type() -> void:
	assert_true(_line_read("Wolf-Skull Shaman", "shares a creature type"), "kinship")
	var engine := Play.new_game(db, "Llanowar Elves")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Wolf-Skull Shaman")
	engine.state.active_player_id = 0
	engine.state.step = EngineEnums.Step.UNTAP
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), 1, "an Elf on top shares a type with the Elf Shaman: a Wolf token")
	var engine2 := Play.new_game(db, "Grizzly Bears")
	_put(engine2, 0, EngineEnums.ZoneId.BATTLEFIELD, "Wolf-Skull Shaman")
	engine2.state.active_player_id = 0
	engine2.state.step = EngineEnums.Step.UNTAP
	engine2.turn._finish_step_and_enter_next()
	Play.resolve(engine2)
	assert_eq(Play.tokens(engine2, 0), 0, "a Bear shares nothing: no token")

func test_tactical_officer_needs_total_power_eight() -> void:
	assert_true(_line_read("Tactical Officer", "total power 8 or greater"), "Tactical Officer")
	var engine := _engine()
	var officer := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Tactical Officer")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	officer.summoned_this_turn = false
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_ATTACKERS
	engine.state.awaiting = {"player_id": 0}
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_ATTACKERS
	a.player_id = 0
	a.extra = {attackers = [officer.object_id]}
	assert_true(engine.submit(a).ok)
	Play.resolve(engine)
	assert_eq(int(officer.counters.get("+1/+1", 0)), 1, "creatures you control have total power 8: a +1/+1 counter")
	assert_false(officer.tapped, "and it untapped")

func test_unscrupulous_agent_exiles_from_their_hand() -> void:
	assert_true(_line_read("Unscrupulous Agent", "exiles a card from their hand"), "Unscrupulous Agent")
	var engine := _engine()
	_put(engine, 1, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	_put(engine, 1, EngineEnums.ZoneId.HAND, "Forest")
	var hand := Play.hand(engine, 1)
	var agent := _put(engine, 0, EngineEnums.ZoneId.HAND, "Unscrupulous Agent")
	engine.state.zones.move(agent.object_id, EngineEnums.ZoneId.BATTLEFIELD, 0)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 1), hand - 1, "the opponent exiled a card from their hand")
	assert_eq(engine.state.zones.get_zone(EngineEnums.ZoneId.EXILE, 1).size(), 1, "it's in exile")

func test_crystallization_exiles_when_targeted() -> void:
	assert_true(_line_read("Crystallization", "becomes the target"), "Crystallization")
	var engine := _engine()
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var cry := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Crystallization")
	cry.attached_to = bears.object_id
	Play.lands(engine, db, 0, "Mountain", 1)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(Play.cast(engine, 0, bolt, [bears.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 1, "Grizzly Bears"), 1, "exiled as it became the target")