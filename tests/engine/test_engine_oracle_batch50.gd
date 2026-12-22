@tool
extends McpTestSuite

## Fiftieth group of December 2026 wordings, played with real catalog cards: an Aura's or Equipment's "gets +N/+N and can't be
## blocked by creatures with flying" (Dust Corona, Skyblinder Staff) and "... can't be blocked except by creatures with flying"
## (Treetop Bracers): the pump is a static, the block rule is read from the text by RulesEngine._block_text_allows.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Dust Corona", "Skyblinder Staff", "Treetop Bracers", "Serra Angel", "Grizzly Bears", "Hill Giant", "Plains",
	"Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch50"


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


func _attacking(engine: RulesEngine, attacker: GameObject) -> void:
	var cs := CombatState.new()
	cs.defending_player_id = 1
	cs.attacker_ids.append(attacker.object_id)
	engine.state.combat = cs
	engine.state.active_player_id = 0


func test_lines_are_read() -> void:
	assert_false(_line_unread("Dust Corona", "can't be blocked by creatures with flying"), "Dust Corona")
	assert_false(_line_unread("Skyblinder Staff", "can't be blocked by creatures with flying"), "Skyblinder Staff")
	assert_false(_line_unread("Treetop Bracers", "except by creatures with flying"), "Treetop Bracers")


func test_dust_corona_pumps_and_dodges_flyers() -> void:
	var engine := Play.new_game(db)
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var corona := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Dust Corona")
	corona.attached_to = bears.object_id
	assert_eq(engine.power_of(bears), 4, "+2/+0")
	var angel := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Serra Angel")
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	_attacking(engine, bears)
	assert_false(engine.can_block_attacker(angel.object_id, bears.object_id), "a flyer can't block it")
	assert_true(engine.can_block_attacker(giant.object_id, bears.object_id), "a ground creature can")


func test_skyblinder_staff_does_the_same_as_equipment() -> void:
	var engine := Play.new_game(db)
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var staff := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Skyblinder Staff")
	staff.attached_to = bears.object_id
	assert_eq(engine.power_of(bears), 3, "+1/+0")
	var angel := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Serra Angel")
	_attacking(engine, bears)
	assert_false(engine.can_block_attacker(angel.object_id, bears.object_id), "a flyer can't block it")


func test_treetop_bracers_only_flyers_block() -> void:
	var engine := Play.new_game(db)
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var bracers := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Treetop Bracers")
	bracers.attached_to = bears.object_id
	var angel := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Serra Angel")
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	_attacking(engine, bears)
	assert_true(engine.can_block_attacker(angel.object_id, bears.object_id), "the flyer can block")
	assert_false(engine.can_block_attacker(giant.object_id, bears.object_id), "the ground creature can't")
