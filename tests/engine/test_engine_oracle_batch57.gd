@tool
extends McpTestSuite

## Fifty-seventh group of December 2026 wordings, played with real catalog cards: "As an additional cost to cast this spell,
## sacrifice a creature or pay {3}{B}." / "... discard a card or pay {5}." (CR 118.8: KeywordLines or_pay_sacrifice /
## or_pay_discard; "Cast" pays the mana, the cast option {or_pay_alt} sacrifices / discards instead) - Eaten Alive, Lightning Axe.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Eaten Alive", "Lightning Axe", "Grizzly Bears", "Hill Giant", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch57"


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


func _untapped_lands(engine: RulesEngine) -> int:
	var n := 0
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.controller_id == 0 and (o.definition as CardDefinition).is_land() and not o.tapped:
			n += 1
	return n


func test_lines_are_read() -> void:
	assert_false(_line_unread("Eaten Alive", "or pay"), "Eaten Alive")
	assert_false(_line_unread("Lightning Axe", "or pay"), "Lightning Axe")


func test_eaten_alive_paying_the_mana() -> void:
	var engine := Play.new_game(db)
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Swamp", 5)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Eaten Alive")
	assert_true(Play.cast(engine, 0, spell, [giant.object_id]).ok, "cast, paying {3}{B} more")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 1, "Hill Giant"), 1, "Hill Giant exiled")
	assert_eq(bears.zone, EngineEnums.ZoneId.BATTLEFIELD, "nothing sacrificed")
	assert_eq(_untapped_lands(engine), 0, "{B} + {3}{B}: all five Swamps")


func test_eaten_alive_sacrificing_a_creature() -> void:
	var engine := Play.new_game(db)
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Swamp", 1)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Eaten Alive")
	assert_true(Play.cast(engine, 0, spell, [giant.object_id], {"or_pay_alt": true}).ok, "cast, sacrificing the Bears")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 1, "Hill Giant"), 1, "Hill Giant exiled")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Grizzly Bears"), 1, "the Bears were sacrificed")


func test_lightning_axe_discarding_a_card() -> void:
	var engine := Play.new_game(db)
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	_put(engine, 0, EngineEnums.ZoneId.HAND, "Island")
	Play.lands(engine, db, 0, "Mountain", 1)
	var axe := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Axe")
	assert_true(Play.cast(engine, 0, axe, [giant.object_id], {"or_pay_alt": true}).ok, "cast, discarding")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Hill Giant"), 1, "5 damage kills Hill Giant")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Island"), 1, "the Island was discarded")
