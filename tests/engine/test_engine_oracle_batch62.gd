@tool
extends McpTestSuite

## Sixty-second group of December 2026 wordings, played with real catalog cards: combat damage triggers about the player who was
## dealt the damage - "create a Treasure token for each artifact they control" (Hoard Hauler; OracleIr._count_expr: the count
## of that player's permanents, AbilityExecutor COUNT through _each), "create that many tapped Treasure tokens" (Prosperous
## Bandit), "that player loses 1 life for each artifact they control" (Emissary of Despair), "that player exiles the top ten cards
## of their library" (Raven Guild Master) and "investigate that many times" (Piper Wright).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Hoard Hauler", "Prosperous Bandit", "Emissary of Despair", "Raven Guild Master", "Piper Wright, Publick Reporter",
	"Ornithopter", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch62"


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


func _hit(engine: RulesEngine, attacker: GameObject, amount: int) -> void:
	engine.triggers.on_combat_damage_to_player(engine, attacker, 1, amount)
	Play.resolve(engine)


func _treasures(engine: RulesEngine, pid: int, tapped_only: bool = false) -> int:
	var n := 0
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.controller_id == pid and o.is_token and (o.definition as CardDefinition).name == "Treasure" and (o.tapped or not tapped_only):
			n += 1
	return n


func test_lines_are_read() -> void:
	assert_false(_line_unread("Hoard Hauler", "for each artifact they control"), "Hoard Hauler")
	assert_false(_line_unread("Prosperous Bandit", "that many tapped Treasure"), "Prosperous Bandit")
	assert_false(_line_unread("Emissary of Despair", "for each artifact they control"), "Emissary of Despair")
	assert_false(_line_unread("Raven Guild Master", "top ten cards"), "Raven Guild Master")
	assert_false(_line_unread("Piper Wright, Publick Reporter", "investigate that many"), "Piper Wright")


func test_hoard_hauler_counts_their_artifacts() -> void:
	var engine := Play.new_game(db)
	for _i in 2:
		_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Ornithopter")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Ornithopter")
	var hauler := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hoard Hauler")
	_hit(engine, hauler, 5)
	assert_eq(_treasures(engine, 0), 2, "two artifacts on their side (mine don't count)")


func test_prosperous_bandit_that_many_tapped() -> void:
	var engine := Play.new_game(db)
	var bandit := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Prosperous Bandit")
	_hit(engine, bandit, 2)
	assert_eq(_treasures(engine, 0, true), 2, "two tapped Treasures")


func test_emissary_of_despair() -> void:
	var engine := Play.new_game(db)
	for _i in 3:
		_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Ornithopter")
	var emissary := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Emissary of Despair")
	var life := Play.life(engine, 1)
	_hit(engine, emissary, 2)
	assert_eq(Play.life(engine, 1), life - 3, "1 for each of their three artifacts (the 2 combat damage was dealt by the test)")


func test_raven_guild_master_exiles_ten() -> void:
	var engine := Play.new_game(db)
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, 1)
	var before := lib.object_ids.size()
	var raven := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Raven Guild Master")
	_hit(engine, raven, 1)
	assert_eq(lib.object_ids.size(), before - mini(10, before), "the top ten of their library")
	assert_eq(engine.state.zones.get_zone(EngineEnums.ZoneId.EXILE, 1).object_ids.size(), mini(10, before), "exiled")


func test_piper_wright_investigates_that_many_times() -> void:
	var engine := Play.new_game(db)
	var piper := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Piper Wright, Publick Reporter")
	_hit(engine, piper, 3)
	assert_eq(Play.tokens(engine, 0), 3, "three Clues")
