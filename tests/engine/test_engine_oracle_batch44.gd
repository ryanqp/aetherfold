@tool
extends McpTestSuite

## Forty-fourth group of December 2026 wordings, played with real catalog cards: "If ~ was kicked, it deals 4 damage instead"
## (Burst Lightning: the first damage only when not kicked), "deals 2 damage to each of two targets" (Furious Reprisal), "deals 2
## damage to any target and 1 damage to any other target" (Arc Trail), "deals 2 damage to target player and each creature that
## player controls" plus a named library/graveyard search (Chandra's Flame Wave), and "Put a -1/-1 counter on that creature" after
## a target (Puncture Bolt).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Burst Lightning", "Furious Reprisal", "Arc Trail", "Chandra's Flame Wave", "Chandra, Flame's Fury",
	"Puncture Bolt", "Grizzly Bears", "Hill Giant", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch44"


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


func test_lines_are_read() -> void:
	assert_false(_line_unread("Burst Lightning", "was kicked"), "Burst Lightning")
	assert_false(_line_unread("Furious Reprisal", "each of two targets"), "Furious Reprisal")
	assert_false(_line_unread("Arc Trail", "any other target"), "Arc Trail")
	assert_false(_line_unread("Chandra's Flame Wave", "each creature that player controls"), "Chandra's Flame Wave")
	assert_false(_line_unread("Puncture Bolt", "that creature"), "Puncture Bolt")


func test_burst_lightning_unkicked_deals_two() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 1)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Burst Lightning")
	var life := Play.life(engine, 1)
	assert_true(Play.cast(engine, 0, bolt, [TargetingManager.encode_player(1)]).ok, "cast it unkicked")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 2, "2 damage, not 2 + 4")


func test_burst_lightning_kicked_deals_four() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 5)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Burst Lightning")
	var life := Play.life(engine, 1)
	assert_true(Play.cast(engine, 0, bolt, [TargetingManager.encode_player(1)], {"kicks": 1}).ok, "cast it kicked")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 4, "kicked: 4 damage instead")


func test_furious_reprisal_hits_two_targets() -> void:
	var engine := Play.new_game(db)
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Mountain", 4)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Furious Reprisal")
	var life := Play.life(engine, 1)
	assert_true(Play.cast(engine, 0, spell, [bears.object_id, TargetingManager.encode_player(1)]).ok, "the Bears and the opponent")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Grizzly Bears"), 1, "2 damage kills the Bears")
	assert_eq(Play.life(engine, 1), life - 2, "and 2 to the player")


func test_arc_trail_splits_two_and_one() -> void:
	var engine := Play.new_game(db)
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Mountain", 2)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Arc Trail")
	var life := Play.life(engine, 1)
	assert_true(Play.cast(engine, 0, spell, [bears.object_id, TargetingManager.encode_player(1)]).ok, "2 to the Bears, 1 to the player")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Grizzly Bears"), 1, "the Bears die")
	assert_eq(Play.life(engine, 1), life - 1, "1 to the player")


func test_chandras_flame_wave_burns_player_and_creatures_and_finds_chandra() -> void:
	var engine := Play.new_game(db)
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var mine := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Chandra, Flame's Fury")
	Play.lands(engine, db, 0, "Mountain", 5)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Chandra's Flame Wave")
	var life := Play.life(engine, 1)
	assert_true(Play.cast(engine, 0, spell, [TargetingManager.encode_player(1)]).ok, "target the opponent")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 2, "2 to the player")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Grizzly Bears"), 1, "2 to each of their creatures")
	assert_eq(mine.zone, EngineEnums.ZoneId.BATTLEFIELD, "not mine")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Chandra, Flame's Fury"), 1, "and Chandra comes to hand")


func test_puncture_bolt_adds_a_counter() -> void:
	var engine := Play.new_game(db)
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Mountain", 2)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Puncture Bolt")
	assert_true(Play.cast(engine, 0, spell, [giant.object_id]).ok, "target Hill Giant")
	Play.resolve(engine)
	assert_eq(giant.damage_marked, 1, "1 damage")
	assert_eq(int(giant.counters.get("-1/-1", 0)), 1, "and a -1/-1 counter")
