@tool
extends McpTestSuite

## Twenty-fifth group of December 2026 wordings, played with real catalog cards: "When you next cast an instant or sorcery spell this
## turn, copy that spell" (a delayed trigger, CR 603.7) and its raid "copy that spell an additional time", and "Add {B} for each
## charge counter on ~".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Doublecast", "Howl of the Horde", "Galvanic Iteration", "Ral, Storm Conduit", "Black Market", "Lightning Bolt",
	"Grizzly Bears", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch25"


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
	assert_true(_line_read("Doublecast", "When you next cast"), "Doublecast")
	assert_true(_line_read("Galvanic Iteration", "When you next cast"), "Galvanic Iteration")
	assert_true(_line_read("Ral, Storm Conduit", "When you next cast"), "Ral, Storm Conduit")
	assert_true(_line_read("Howl of the Horde", "an additional time"), "Howl of the Horde's raid")
	assert_true(_line_read("Black Market", "for each charge counter"), "Black Market")


func test_doublecast_copies_the_next_bolt() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Mountain", 3)
	var dc := _put(engine, 0, EngineEnums.ZoneId.HAND, "Doublecast")
	assert_true(Play.cast(engine, 0, dc).ok)
	Play.resolve(engine)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	var life := Play.life(engine, 1)
	assert_true(Play.cast(engine, 0, bolt, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 6, "the Bolt and its copy")
	var bolt2 := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	Play.lands(engine, db, 0, "Mountain", 1)
	assert_true(Play.cast(engine, 0, bolt2, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 9, "only the next spell is copied")


func test_doublecast_ignores_creature_spells() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Mountain", 2)
	Play.lands(engine, db, 0, "Forest", 2)
	var dc := _put(engine, 0, EngineEnums.ZoneId.HAND, "Doublecast")
	assert_true(Play.cast(engine, 0, dc).ok)
	Play.resolve(engine)
	var bears := _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	assert_true(Play.cast(engine, 0, bears).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.BATTLEFIELD, 0, "Grizzly Bears"), 1, "one Bears: a creature spell isn't copied")
	assert_eq(engine.state.next_spell_copies.size(), 1, "still waiting for an instant or sorcery")


func test_howl_of_the_horde_raid_copies_twice() -> void:
	var engine := _engine()
	engine.state.players[0].attacked_this_turn = true
	Play.lands(engine, db, 0, "Mountain", 4)
	var howl := _put(engine, 0, EngineEnums.ZoneId.HAND, "Howl of the Horde")
	assert_true(Play.cast(engine, 0, howl).ok)
	Play.resolve(engine)
	assert_eq(engine.state.next_spell_copies.size(), 2, "raid: two delayed triggers")
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	var life := Play.life(engine, 1)
	assert_true(Play.cast(engine, 0, bolt, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 9, "the Bolt and two copies")


func test_howl_without_raid_copies_once() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Mountain", 3)
	var howl := _put(engine, 0, EngineEnums.ZoneId.HAND, "Howl of the Horde")
	assert_true(Play.cast(engine, 0, howl).ok)
	Play.resolve(engine)
	assert_eq(engine.state.next_spell_copies.size(), 1, "no attack: one")


func test_black_market_adds_black_per_counter() -> void:
	var engine := _engine()
	var market := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Black Market")
	market.counters["charge"] = 3
	engine.state.step = EngineEnums.Step.DRAW
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	assert_eq((engine.state.players[0].mana as ManaPool).b, 3, "three {B}")
