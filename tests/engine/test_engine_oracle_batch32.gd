@tool
extends McpTestSuite

## Thirty-second group of December 2026 wordings, played with real catalog cards: "Red spells and white spells you cast cost {1}
## less", "Your opponents can't cast spells during your turn", the Spheres ("If a red source would deal damage to you, prevent 2 of
## that damage"), "~ doesn't untap during your untap step if it has a depletion counter on it", "~ escapes with a +1/+1 counter on
## it" (CR 702.138c) and "Activate no more than twice each turn" (CR 602.5b).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Thornscape Familiar", "Kutzil, Malamet Exemplar", "Sphere of Law", "Veldt", "Phoenix of Ash", "Pit Imp",
	"Lightning Bolt", "Serra Angel", "Hill Giant", "Grizzly Bears", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch32"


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


func test_lines_are_read() -> void:
	assert_false(_line_unread("Thornscape Familiar", "cost {1} less"), "Thornscape Familiar")
	assert_false(_line_unread("Kutzil, Malamet Exemplar", "can't cast spells during your turn"), "Kutzil")
	assert_false(_line_unread("Sphere of Law", "prevent 2 of that damage"), "Sphere of Law")
	assert_false(_line_unread("Veldt", "doesn't untap"), "Veldt")
	assert_false(_line_unread("Phoenix of Ash", "escapes with"), "Phoenix of Ash")
	assert_false(_line_unread("Pit Imp", "no more than twice"), "Pit Imp")


func test_thornscape_familiar_discounts_red_and_white() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Thornscape Familiar")
	assert_eq(engine.effective_cost(0, _put(engine, 0, EngineEnums.ZoneId.HAND, "Hill Giant")).generic, 2, "red: {3} becomes {2}")
	assert_eq(engine.effective_cost(0, _put(engine, 0, EngineEnums.ZoneId.HAND, "Serra Angel")).generic, 2, "white: {3} becomes {2}")
	assert_eq(engine.effective_cost(0, _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")).generic, 1, "green: unchanged")


func test_kutzil_stops_opponents_on_your_turn() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Kutzil, Malamet Exemplar")
	var bolt := _put(engine, 1, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	engine.state.active_player_id = 0
	assert_true(engine._cast_forbidden(bolt), "your turn: they can't cast")
	engine.state.active_player_id = 1
	assert_false(engine._cast_forbidden(bolt), "their turn: they can")
	var mine := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	engine.state.active_player_id = 0
	assert_false(engine._cast_forbidden(mine), "you still can")


func test_sphere_of_law_softens_red_damage() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Sphere of Law")
	Play.lands(engine, db, 1, "Mountain", 1)
	engine.state.active_player_id = 1
	engine.priority.give(engine.state, 1)
	var bolt := _put(engine, 1, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	var life := Play.life(engine, 0)
	assert_true(Play.cast(engine, 1, bolt, [TargetingManager.encode_player(0)]).ok)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), life - 1, "3 red damage, 2 prevented")
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	engine._combat_damage_to_player(bears, 0, 2)
	assert_eq(Play.life(engine, 0), life - 3, "a green source isn't softened")


func test_veldt_stays_tapped_with_a_depletion_counter() -> void:
	var engine := _engine()
	var veldt := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Veldt")
	veldt.tapped = true
	veldt.counters["depletion"] = 1
	engine.state.active_player_id = 0
	engine.turn._untap(engine.state)
	assert_true(veldt.tapped, "a depletion counter: it stays tapped")
	veldt.counters.erase("depletion")
	engine.turn._untap(engine.state)
	assert_false(veldt.tapped, "none: it untaps")


func test_phoenix_escapes_with_a_counter() -> void:
	var engine := _engine()
	var phoenix := _put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Phoenix of Ash")
	for i in 3:
		_put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Mountain", 4)
	var r := Play.cast(engine, 0, phoenix, [], {"mode": "escape"})
	assert_true(r.ok, "escaped: " + str(r.error))
	Play.resolve(engine)
	var p := Play.on_battlefield(engine, 0, "Phoenix of Ash")
	assert_true(p != null, "on the battlefield")
	if p != null:
		assert_eq(int(p.counters.get("+1/+1", 0)), 1, "with a +1/+1 counter")


func test_pit_imp_pumps_only_twice() -> void:
	var engine := _engine()
	var imp := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Pit Imp")
	Play.lands(engine, db, 0, "Swamp", 3)
	var ab := Play.ability(imp)
	assert_true(Play.activate(engine, 0, imp, ab).ok, "once")
	Play.resolve(engine)
	assert_true(Play.activate(engine, 0, imp, ab).ok, "twice")
	Play.resolve(engine)
	assert_false(Play.activate(engine, 0, imp, ab).ok, "not a third time")
	assert_eq(engine.power_of(imp), 2, "+2/+0")
