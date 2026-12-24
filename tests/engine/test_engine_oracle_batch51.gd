@tool
extends McpTestSuite

## Fifty-first group of December 2026 wordings, played with real catalog cards: damage prevention for a group or from a group.
## Statics (`prevent_damage`, RulesEngine._static_prevents): "Prevent all damage that would be dealt to ~ by creatures." (Champion
## Lancer), "Prevent all combat damage that would be dealt to and dealt by ~." (Fog Bank). One-turn shields (PREVENT TO_QUERY and
## `query`): "... dealt to creatures this turn" (Forfend), "... dealt this turn to creatures you control" (Divine Light), "... dealt
## to you this turn by attacking creatures" (Heavy Fog).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Champion Lancer", "Fog Bank", "Forfend", "Divine Light", "Heavy Fog", "Grizzly Bears", "Hill Giant",
	"Lightning Bolt", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch51"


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


func _left(engine: RulesEngine, target_obj: GameObject, target_player: int, amount: int, src: GameObject, combat: bool) -> int:
	var was := engine.state.step
	if combat:
		engine.state.step = EngineEnums.Step.COMBAT_DAMAGE
	var left := engine.apply_prevention(target_obj, target_player, amount, src.object_id, combat)
	engine.state.step = was
	return left


func test_lines_are_read() -> void:
	assert_false(_line_unread("Champion Lancer", "by creatures"), "Champion Lancer")
	assert_false(_line_unread("Fog Bank", "to and dealt by"), "Fog Bank")
	assert_false(_line_unread("Forfend", "to creatures this turn"), "Forfend")
	assert_false(_line_unread("Divine Light", "to creatures you control"), "Divine Light")
	assert_false(_line_unread("Heavy Fog", "by attacking creatures"), "Heavy Fog")


func test_champion_lancer_ignores_creature_damage_only() -> void:
	var engine := Play.new_game(db)
	var lancer := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Champion Lancer")
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	assert_eq(_left(engine, lancer, -1, 3, giant, true), 0, "a creature's damage is prevented")
	Play.lands(engine, db, 1, "Mountain", 1)
	engine.state.active_player_id = 1
	engine.priority.give(engine.state, 1)
	var bolt := _put(engine, 1, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(Play.cast(engine, 1, bolt, [lancer.object_id]).ok, "Lightning Bolt the Lancer")
	Play.resolve(engine)
	assert_eq(lancer.damage_marked, 3, "a spell's damage isn't")


func test_fog_bank_prevents_combat_damage_both_ways() -> void:
	var engine := Play.new_game(db)
	var bank := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Fog Bank")
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	assert_eq(_left(engine, bank, -1, 3, giant, true), 0, "combat damage to Fog Bank")
	assert_eq(_left(engine, giant, -1, 2, bank, true), 0, "and from it")
	assert_eq(_left(engine, bank, -1, 3, giant, false), 3, "not noncombat damage")


func test_forfend_protects_every_creature_this_turn() -> void:
	var engine := Play.new_game(db)
	var mine := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var theirs := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Plains", 2)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Forfend")
	assert_true(Play.cast(engine, 0, spell).ok, "cast Forfend")
	Play.resolve(engine)
	assert_eq(_left(engine, mine, -1, 2, theirs, true), 0, "my creature")
	assert_eq(_left(engine, theirs, -1, 2, mine, true), 0, "theirs too")
	assert_eq(_left(engine, null, 1, 2, mine, true), 2, "not players")


func test_divine_light_protects_only_your_creatures() -> void:
	var engine := Play.new_game(db)
	var mine := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var theirs := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Plains", 1)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Divine Light")
	assert_true(Play.cast(engine, 0, spell).ok, "cast Divine Light")
	Play.resolve(engine)
	assert_eq(_left(engine, mine, -1, 3, theirs, true), 0, "my creature is protected")
	assert_eq(_left(engine, theirs, -1, 2, mine, true), 2, "theirs isn't")


func test_heavy_fog_stops_attackers_damage_to_you() -> void:
	var engine := Play.new_game(db)
	var attacker := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var idle := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var cs := CombatState.new()
	cs.defending_player_id = 0
	cs.attacker_ids.append(attacker.object_id)
	engine.state.combat = cs
	engine.state.active_player_id = 1
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_ATTACKERS
	Play.lands(engine, db, 0, "Forest", 2)
	engine.priority.give(engine.state, 0)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Heavy Fog")
	assert_true(Play.cast(engine, 0, spell).ok, "cast Heavy Fog while attacked")
	Play.resolve(engine)
	assert_eq(_left(engine, null, 0, 3, attacker, true), 0, "the attacker's damage to me is prevented")
	assert_eq(_left(engine, null, 0, 2, idle, true), 2, "a creature that isn't attacking still hurts")
