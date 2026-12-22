@tool
extends McpTestSuite

## Forty-seventh group of December 2026 wordings, played with real catalog cards: subjects "a creature you control with a
## [+1/+1] counter on it" (`_general_query` has_counter / has_any_counter) in combat-damage triggers (Ray Fillet, Oona's Blackguard,
## Yathan Tombguard: "Whenever a creature you control <group> deals combat damage to a player").

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Ray Fillet, Wave Warrior", "Oona's Blackguard", "Yathan Tombguard", "Grizzly Bears", "Hill Giant", "Plains",
	"Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch47"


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


func test_lines_are_read() -> void:
	assert_false(_line_unread("Ray Fillet, Wave Warrior", "with a counter on it"), "Ray Fillet")
	assert_false(_line_unread("Oona's Blackguard", "with a +1/+1 counter on it"), "Oona's Blackguard")
	assert_false(_line_unread("Yathan Tombguard", "with a counter on it"), "Yathan Tombguard")


func test_ray_fillet_draws_only_for_a_creature_with_a_counter() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Ray Fillet, Wave Warrior")
	var plain := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var marked := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	marked.counters["stun"] = 1
	var hand := Play.hand(engine, 0)
	_hit(engine, plain, 2)
	assert_eq(Play.hand(engine, 0), hand, "no counter: no card")
	_hit(engine, marked, 3)
	assert_eq(Play.hand(engine, 0), hand + 1, "any counter: a card")


func test_oonas_blackguard_makes_that_player_discard() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Oona's Blackguard")
	var giant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	giant.counters["+1/+1"] = 1
	_put(engine, 1, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	var hand := Play.hand(engine, 1)
	_hit(engine, giant, 4)
	assert_eq(Play.hand(engine, 1), hand - 1, "the damaged player discards")


func test_yathan_tombguard_draws_and_pays_life() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Yathan Tombguard")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	bears.counters["+1/+1"] = 1
	var hand := Play.hand(engine, 0)
	var life := Play.life(engine, 0)
	_hit(engine, bears, 3)
	assert_eq(Play.hand(engine, 0), hand + 1, "a card")
	assert_eq(Play.life(engine, 0), life - 1, "and 1 life")
