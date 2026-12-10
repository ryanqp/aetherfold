@tool
extends McpTestSuite

## Tenth group of December 2026 wordings, played with real catalog cards: "whenever you scry or surveil", "deals damage to itself
## equal to its power", "-X/-X", "equal to the sacrificed creature's power", "destroy that creature at end of combat", "switch ~'s
## power and toughness", a Zombie token with decayed (and decayed's "can't block", CR 702.147a), "a creature you control with a
## +1/+1 counter on it dies" and converge.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Denzilore Fatehold", "Repentance", "Death Wind", "Fling", "Infernal Medusa", "Aeromoeba", "Rotten Reunion",
	"Skyclave Shadowcat", "Wildgrowth Archaic", "Preordain", "Grizzly Bears", "Hill Giant", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch10"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


func _line_read(card_name: String, fragment: String) -> bool:
	var def := db.definition_for(card_name)
	if def == null:
		return false
	for st in db.line_status(def):
		if str(st.line).contains(fragment):
			return bool(st.read)
	return false


func test_lines_are_read() -> void:
	assert_true(_line_read("Denzilore Fatehold", "scry or surveil"), "scry or surveil")
	assert_true(_line_read("Repentance", "deals damage to itself"), "Repentance")
	assert_true(_line_read("Death Wind", "-X/-X"), "Death Wind")
	assert_true(_line_read("Fling", "sacrificed creature's power"), "Fling")
	assert_true(_line_read("Infernal Medusa", "blocks a creature, destroy that creature at end of combat"), "Medusa")
	assert_true(_line_read("Aeromoeba", "Switch"), "Aeromoeba")
	assert_true(_line_read("Rotten Reunion", "decayed"), "Rotten Reunion")
	assert_true(_line_read("Skyclave Shadowcat", "+1/+1 counter on it dies"), "Shadowcat")
	assert_true(_line_read("Wildgrowth Archaic", "for each color of mana spent"), "converge")


func test_repentance() -> void:
	var engine := _engine()
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Plains", 3)
	var rep := _put(engine, 0, EngineEnums.ZoneId.HAND, "Repentance")
	assert_true(Play.cast(engine, 0, rep, [giant.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Hill Giant"), 1, "3 damage to a 3/3 from itself")


func test_death_wind_x() -> void:
	var engine := _engine()
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Swamp", 4)
	var dw := _put(engine, 0, EngineEnums.ZoneId.HAND, "Death Wind")
	assert_true(Play.cast(engine, 0, dw, [giant.object_id], {"x": 3}).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Hill Giant"), 1, "-3/-3 kills a 3/3")


func test_fling_uses_the_sacrificed_power() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Mountain", 2)
	var fling := _put(engine, 0, EngineEnums.ZoneId.HAND, "Fling")
	var life := Play.life(engine, 1)
	assert_true(Play.cast(engine, 0, fling, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Hill Giant"), 1, "the Giant was sacrificed")
	assert_eq(Play.life(engine, 1), life - 3, "3 damage: the Giant's power")


func test_decayed_token_cant_block() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Swamp", 1)
	var rr := _put(engine, 0, EngineEnums.ZoneId.HAND, "Rotten Reunion")
	var dead := _put(engine, 1, EngineEnums.ZoneId.GRAVEYARD, "Hill Giant")
	assert_true(Play.cast(engine, 0, rr, [dead.object_id]).ok)
	Play.resolve(engine)
	var zombie: GameObject = null
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.is_token:
			zombie = o
	assert_true(zombie != null, "a Zombie token")
	if zombie == null:
		return
	assert_true(engine.has_keyword(zombie, "Decayed"), "with decayed")
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var cs := CombatState.new()
	cs.defending_player_id = 0
	cs.attacker_ids.append(bears.object_id)
	engine.state.combat = cs
	engine.state.active_player_id = 1
	assert_false(engine.can_block_attacker(zombie.object_id, bears.object_id), "decayed can't block")


func test_counter_creature_dying_draws() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Skyclave Shadowcat")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	bears.counters["+1/+1"] = 1
	var plain := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var hand := Play.hand(engine, 0)
	engine.state.zones.move(plain.object_id, EngineEnums.ZoneId.GRAVEYARD)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand, "no counter: no draw")
	engine.state.zones.move(bears.object_id, EngineEnums.ZoneId.GRAVEYARD)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand + 1, "it had a +1/+1 counter: draw")


func test_scry_triggers_the_counters() -> void:
	var engine := _engine()
	var fate := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Denzilore Fatehold")
	Play.lands(engine, db, 0, "Island", 1)
	var opt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Preordain")
	assert_true(Play.cast(engine, 0, opt).ok)
	Play.resolve(engine)
	assert_eq(int(fate.counters.get("+1/+1", 0)), 1, "a counter on each creature you control after scrying")
