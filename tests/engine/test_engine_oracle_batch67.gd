@tool
extends McpTestSuite

## Sixty-seventh group of December 2026 wordings, played with real catalog cards: linked exile (CR 607.2a, 610.3). Every effect that
## exiles a card for a later line remembers it (AbilityExecutor._remember_exiled) - "return the exiled card to its owner's hand"
## (Tidehollow Sculler), "return the exiled cards to the battlefield" (Worldgorger Dragon, EXILE_ALL), "you may cast spells from
## among cards exiled with ~" (Rona, GRAVE_CARD_MOVE) - and "Exile that card until ~ leaves the battlefield." from a hand
## (Kitesail Freebooter, Brain Maggot: DISCARD_CHOSEN until_leaves, back to the hand).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Tidehollow Sculler", "Worldgorger Dragon", "Rona, Disciple of Gix", "Kitesail Freebooter", "Brain Maggot",
	"Ornithopter", "Hill Giant", "Grizzly Bears", "Lightning Bolt", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch67"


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


func _leaves(engine: RulesEngine, card_name: String) -> void:
	engine.state.zones.move(Play.on_battlefield(engine, 0, card_name).object_id, EngineEnums.ZoneId.GRAVEYARD)
	Play.resolve(engine)


func test_lines_are_read() -> void:
	assert_false(_line_unread("Kitesail Freebooter", "until ~ leaves"), "Kitesail Freebooter")
	assert_false(_line_unread("Brain Maggot", "until ~ leaves"), "Brain Maggot")


func test_tidehollow_sculler_gives_the_card_back() -> void:
	var engine := Play.new_game(db)
	_put(engine, 1, EngineEnums.ZoneId.HAND, "Hill Giant")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Tidehollow Sculler")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 1, "Hill Giant"), 1, "exiled from their hand")
	_leaves(engine, "Tidehollow Sculler")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 1, "Hill Giant"), 0, "no longer exiled")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 1, "Hill Giant"), 1, "back in its owner's hand")


func test_worldgorger_dragon_returns_everything() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Mountain", 2)
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Worldgorger Dragon")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 0, "Grizzly Bears"), 1, "the Bears exiled")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 0, "Mountain"), 2, "both Mountains too")
	assert_true(Play.on_battlefield(engine, 1, "Hill Giant") != null, "not the opponent's")
	_leaves(engine, "Worldgorger Dragon")
	assert_true(Play.on_battlefield(engine, 0, "Grizzly Bears") != null, "the Bears are back")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 0, "Mountain"), 0, "so are the Mountains")


func test_rona_casts_the_card_she_exiled() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Ornithopter")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Rona, Disciple of Gix")
	Play.resolve(engine)
	var thopter: GameObject = null
	for oid in engine.state.objects:
		var o: GameObject = engine.state.objects[oid]
		if o.zone == EngineEnums.ZoneId.EXILE and (o.definition as CardDefinition).name == "Ornithopter":
			thopter = o
	assert_true(thopter != null, "Ornithopter (an artifact: historic) exiled from the graveyard")
	if thopter == null:
		return
	assert_true(engine.can_play_from_exile(0, thopter), "I may cast it")
	assert_false(engine.can_play_from_exile(1, thopter), "the opponent may not")
	_leaves(engine, "Rona, Disciple of Gix")
	assert_false(engine.can_play_from_exile(0, thopter), "not once Rona is gone")


func test_kitesail_freebooter_takes_only_a_noncreature_nonland() -> void:
	var engine := Play.new_game(db)
	for n in ["Hill Giant", "Island", "Lightning Bolt"]:
		_put(engine, 1, EngineEnums.ZoneId.HAND, n)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Kitesail Freebooter")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 1, "Lightning Bolt"), 1, "the Bolt")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 1, "Hill Giant"), 1, "not the creature")
	_leaves(engine, "Kitesail Freebooter")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 1, "Lightning Bolt"), 1, "back to the hand, not the battlefield")


func test_brain_maggot_already_gone_exiles_nothing() -> void:
	var engine := Play.new_game(db)
	_put(engine, 1, EngineEnums.ZoneId.HAND, "Hill Giant")
	var maggot := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Brain Maggot")
	engine.process_zone_events()
	engine.state.zones.move(maggot.object_id, EngineEnums.ZoneId.GRAVEYARD)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 1, "Hill Giant"), 1, "CR 610.3b: the card stays in hand")
