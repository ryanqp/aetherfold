@tool
extends McpTestSuite

## Fortieth group of December 2026 wordings, played with real catalog cards: "Target opponent reveals their hand. You choose a
## nonland card from it [and] exile that card." (DISCARD_CHOSEN exile: Castigate, Intimidation Tactics, Appetite for Brains) and
## fog shields for "players" (Defend the Hearth), "by nongreen creatures" (Hunter's Ambush) and "by creatures target opponent
## controls" (Encircling Fissure) - PREVENT to PLAYERS / FROM_QUERY, checked by RulesEngine.apply_prevention.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Castigate", "Intimidation Tactics", "Appetite for Brains", "Defend the Hearth", "Hunter's Ambush",
	"Encircling Fissure", "Grizzly Bears", "Hill Giant", "Lightning Bolt", "Sol Ring", "Plains", "Island", "Swamp", "Mountain",
	"Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch40"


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


func _combat_damage(engine: RulesEngine, target_obj: GameObject, target_player: int, amount: int, src: GameObject) -> int:
	engine.state.step = EngineEnums.Step.COMBAT_DAMAGE
	var left := engine.apply_prevention(target_obj, target_player, amount, src.object_id, true)
	engine.state.step = EngineEnums.Step.PRECOMBAT_MAIN
	return left


func test_lines_are_read() -> void:
	assert_false(_line_unread("Castigate", "exile that card"), "Castigate")
	assert_false(_line_unread("Intimidation Tactics", "Exile that card"), "Intimidation Tactics")
	assert_false(_line_unread("Appetite for Brains", "mana value 4 or greater"), "Appetite for Brains")
	assert_false(_line_unread("Defend the Hearth", "to players"), "Defend the Hearth")
	assert_false(_line_unread("Hunter's Ambush", "nongreen creatures"), "Hunter's Ambush")
	assert_false(_line_unread("Encircling Fissure", "target opponent controls"), "Encircling Fissure")


func test_castigate_exiles_a_nonland_card() -> void:
	var engine := Play.new_game(db)
	_put(engine, 1, EngineEnums.ZoneId.HAND, "Island")
	_put(engine, 1, EngineEnums.ZoneId.HAND, "Hill Giant")
	Play.lands(engine, db, 0, "Plains", 1)
	Play.lands(engine, db, 0, "Swamp", 1)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Castigate")
	assert_true(Play.cast(engine, 0, spell, [TargetingManager.encode_player(1)]).ok, "target the opponent")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 1, "Hill Giant"), 1, "Hill Giant is exiled")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Hill Giant"), 0, "not discarded")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 1, "Island"), 1, "the land stays")


func test_intimidation_tactics_takes_an_artifact_or_creature() -> void:
	var engine := Play.new_game(db)
	_put(engine, 1, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	_put(engine, 1, EngineEnums.ZoneId.HAND, "Sol Ring")
	Play.lands(engine, db, 0, "Swamp", 1)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Intimidation Tactics")
	assert_true(Play.cast(engine, 0, spell, [TargetingManager.encode_player(1)]).ok, "target the opponent")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 1, "Sol Ring"), 1, "the artifact is exiled")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 1, "Lightning Bolt"), 1, "the instant stays")


func test_appetite_for_brains_needs_mana_value_four() -> void:
	var engine := Play.new_game(db)
	_put(engine, 1, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	_put(engine, 1, EngineEnums.ZoneId.HAND, "Hill Giant")
	Play.lands(engine, db, 0, "Swamp", 1)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Appetite for Brains")
	assert_true(Play.cast(engine, 0, spell, [TargetingManager.encode_player(1)]).ok, "target the opponent")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 1, "Hill Giant"), 1, "Hill Giant (4) is exiled")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 1, "Grizzly Bears"), 1, "the Bears (2) can't be chosen")


func test_defend_the_hearth_protects_players_only() -> void:
	var engine := Play.new_game(db)
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var mine := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Forest", 2)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Defend the Hearth")
	assert_true(Play.cast(engine, 0, spell).ok, "cast it")
	Play.resolve(engine)
	assert_eq(_combat_damage(engine, null, 0, 2, bears), 0, "combat damage to a player is prevented")
	assert_eq(_combat_damage(engine, mine, -1, 2, bears), 2, "not to a creature")


func test_hunters_ambush_stops_only_nongreen_attackers() -> void:
	var engine := Play.new_game(db)
	var red := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var green := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Forest", 3)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Hunter's Ambush")
	assert_true(Play.cast(engine, 0, spell).ok, "cast it")
	Play.resolve(engine)
	assert_eq(_combat_damage(engine, null, 0, 3, red), 0, "the red Hill Giant's damage is prevented")
	assert_eq(_combat_damage(engine, null, 0, 2, green), 2, "the green Bears' isn't")


func test_encircling_fissure_stops_that_players_creatures() -> void:
	var engine := Play.new_game(db)
	var theirs := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var mine := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Plains", 3)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Encircling Fissure")
	assert_true(Play.cast(engine, 0, spell, [TargetingManager.encode_player(1)]).ok, "target the opponent")
	Play.resolve(engine)
	assert_eq(_combat_damage(engine, null, 0, 3, theirs), 0, "their creature's combat damage is prevented")
	assert_eq(_combat_damage(engine, null, 1, 2, mine), 2, "mine still hits")
