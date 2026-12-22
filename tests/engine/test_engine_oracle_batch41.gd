@tool
extends McpTestSuite

## Forty-first group of December 2026 wordings, played with real catalog cards: "tap ~ unless you pay 1 life" (Carnophage),
## "you lose 2 life for each card in your hand" (Demonic Lore), "put a +1/+1 counter on each creature each opponent controls" (Aku
## Djinn), "if you descended this turn" (CR 701.58, PlayerState.descended_this_turn: Child of the Volcano), "sacrifice ~ unless you
## return a land you control to its owner's hand" (SAC_UNLESS_SAC return_it: Living Tsunami) and "~ deals 5 damage to each
## planeswalker" (Flame Blitz).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Carnophage", "Demonic Lore", "Aku Djinn", "Child of the Volcano", "Living Tsunami", "Flame Blitz",
	"Black Market Tycoon", "Sarkhan, Fireblood", "Grizzly Bears", "Hill Giant", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch41"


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


func _upkeep(engine: RulesEngine) -> void:
	engine.state.active_player_id = 0
	engine.state.phase = EngineEnums.Phase.UNTAP
	engine.state.step = EngineEnums.Step.UNTAP
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)


func _end_step(engine: RulesEngine) -> void:
	engine.state.active_player_id = 0
	engine.state.phase = EngineEnums.Phase.MAIN_2
	engine.state.step = EngineEnums.Step.POSTCOMBAT_MAIN
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)


func _lands(engine: RulesEngine, pid: int) -> int:
	var n := 0
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.controller_id == pid and (o.definition as CardDefinition).is_land():
			n += 1
	return n


func test_lines_are_read() -> void:
	assert_false(_line_unread("Carnophage", "unless you pay 1 life"), "Carnophage")
	assert_false(_line_unread("Demonic Lore", "for each card in your hand"), "Demonic Lore")
	assert_false(_line_unread("Aku Djinn", "each opponent controls"), "Aku Djinn")
	assert_false(_line_unread("Child of the Volcano", "descended"), "Child of the Volcano")
	assert_false(_line_unread("Living Tsunami", "unless you return a land"), "Living Tsunami")
	assert_false(_line_unread("Flame Blitz", "each planeswalker"), "Flame Blitz")
	assert_false(_line_unread("Black Market Tycoon", "for each Treasure"), "Black Market Tycoon")


func test_carnophage_pays_life_to_stay_untapped() -> void:
	var engine := Play.new_game(db)
	var carno := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Carnophage")
	var life := Play.life(engine, 0)
	_upkeep(engine)
	assert_eq(Play.life(engine, 0), life - 1, "the bot pays 1 life")
	assert_false(carno.tapped, "so it stays untapped")


func test_demonic_lore_drains_for_each_card_in_hand() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Demonic Lore")
	for _i in 3:
		_put(engine, 0, EngineEnums.ZoneId.HAND, "Hill Giant")
	var life := Play.life(engine, 0)
	_end_step(engine)
	assert_eq(Play.life(engine, 0), life - 6, "three cards: 6 life")


func test_aku_djinn_feeds_the_opponents_creatures() -> void:
	var engine := Play.new_game(db)
	var djinn := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Aku Djinn")
	var theirs := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var mine := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	_upkeep(engine)
	assert_eq(int(theirs.counters.get("+1/+1", 0)), 1, "the opponent's Bears get a counter")
	assert_eq(int(mine.counters.get("+1/+1", 0)), 0, "mine don't")
	assert_eq(int(djinn.counters.get("+1/+1", 0)), 0, "nor the Djinn")


func test_child_of_the_volcano_grows_after_descending() -> void:
	var engine := Play.new_game(db)
	var child := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Child of the Volcano")
	var giant := _put(engine, 0, EngineEnums.ZoneId.HAND, "Hill Giant")
	engine.discard_card(0, giant.object_id)
	assert_true(engine.state.players[0].descended_this_turn, "a permanent card went to the graveyard: descended")
	_end_step(engine)
	assert_eq(int(child.counters.get("+1/+1", 0)), 1, "a counter at the end step")


func test_child_of_the_volcano_without_descending() -> void:
	var engine := Play.new_game(db)
	var child := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Child of the Volcano")
	_end_step(engine)
	assert_eq(int(child.counters.get("+1/+1", 0)), 0, "no descend, no counter")


func test_living_tsunami_returns_a_land_to_stay() -> void:
	var engine := Play.new_game(db)
	var tsunami := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Living Tsunami")
	Play.lands(engine, db, 0, "Island", 2)
	_upkeep(engine)
	assert_eq(tsunami.zone, EngineEnums.ZoneId.BATTLEFIELD, "it stays")
	assert_eq(_lands(engine, 0), 1, "a land went back to the hand")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Island"), 1, "the Island is in hand")


func test_living_tsunami_is_sacrificed_without_a_land() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Living Tsunami")
	_upkeep(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Living Tsunami"), 1, "no land: sacrificed")


func test_flame_blitz_burns_each_planeswalker() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Flame Blitz")
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Sarkhan, Fireblood")
	_end_step(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Sarkhan, Fireblood"), 1, "5 damage: Sarkhan is gone")
