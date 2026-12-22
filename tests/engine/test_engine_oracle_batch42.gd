@tool
extends McpTestSuite

## Forty-second group of December 2026 wordings, played with real catalog cards: combat-damage triggers - "it deals that much
## damage to each creature that player controls" (Balefire Dragon, `controller: TRIGGER_PLAYER`), "you and that player each draw
## that many cards" (Diviner Spirit), "that player loses life equal to the number of creature cards in your graveyard" (Graveblade
## Marauder) and "you may pay {2}{G}. If you do, put six +1/+1 counters on ~" (Vorosh, the Hunter).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Balefire Dragon", "Diviner Spirit", "Graveblade Marauder", "Vorosh, the Hunter", "Amarant Coral",
	"Grizzly Bears", "Hill Giant", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch42"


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
	assert_false(_line_unread("Balefire Dragon", "each creature that player controls"), "Balefire Dragon")
	assert_false(_line_unread("Diviner Spirit", "each draw that many"), "Diviner Spirit")
	assert_false(_line_unread("Graveblade Marauder", "loses life equal"), "Graveblade Marauder")
	assert_false(_line_unread("Vorosh, the Hunter", "six +1/+1 counters"), "Vorosh")
	assert_false(_line_unread("Amarant Coral", "each other opponent"), "Amarant Coral")


func test_balefire_dragon_burns_that_players_creatures() -> void:
	var engine := Play.new_game(db)
	var dragon := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Balefire Dragon")
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var mine := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_hit(engine, dragon, 6)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Hill Giant"), 1, "6 damage kills Hill Giant")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Grizzly Bears"), 1, "and their Bears")
	assert_eq(mine.zone, EngineEnums.ZoneId.BATTLEFIELD, "my Bears are spared")


func test_diviner_spirit_both_draw() -> void:
	var engine := Play.new_game(db)
	var spirit := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Diviner Spirit")
	var mine := Play.hand(engine, 0)
	var theirs := Play.hand(engine, 1)
	_hit(engine, spirit, 2)
	assert_eq(Play.hand(engine, 0), mine + 2, "I draw two")
	assert_eq(Play.hand(engine, 1), theirs + 2, "so do they")


func test_graveblade_marauder_counts_creature_cards() -> void:
	var engine := Play.new_game(db)
	var marauder := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Graveblade Marauder")
	for _i in 3:
		_put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Grizzly Bears")
	_put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Island")
	var life := Play.life(engine, 1)
	_hit(engine, marauder, 1)
	assert_eq(Play.life(engine, 1), life - 3, "three creature cards: 3 life (the damage itself is dealt by combat, not here)")


func test_vorosh_pays_for_six_counters() -> void:
	var engine := Play.new_game(db)
	var vorosh := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Vorosh, the Hunter")
	Play.lands(engine, db, 0, "Forest", 3)
	_hit(engine, vorosh, 6)
	assert_eq(int(vorosh.counters.get("+1/+1", 0)), 6, "paid {2}{G}: six counters")
