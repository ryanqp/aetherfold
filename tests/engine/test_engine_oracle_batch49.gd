@tool
extends McpTestSuite

## Forty-ninth group of December 2026 wordings, played with real catalog cards: Aura / Equipment clause lists with "and loses
## flying" (static `lose_keywords`, applied by LayerManager as the oldest loss) and "and can't be blocked" (Unblockable):
## Tightening Coils, Colossus Hammer, Aether Tunnel.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Tightening Coils", "Colossus Hammer", "Aether Tunnel", "Serra Angel", "Grizzly Bears", "Plains", "Island",
	"Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch49"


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
	assert_false(_line_unread("Tightening Coils", "loses flying"), "Tightening Coils")
	assert_false(_line_unread("Colossus Hammer", "loses flying"), "Colossus Hammer")
	assert_false(_line_unread("Aether Tunnel", "can't be blocked"), "Aether Tunnel")


func test_tightening_coils_grounds_the_angel() -> void:
	var engine := Play.new_game(db)
	var angel := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Serra Angel")
	assert_true(engine.has_keyword(angel, "Flying"), "Serra Angel flies")
	var coils := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Tightening Coils")
	coils.attached_to = angel.object_id
	assert_false(engine.has_keyword(angel, "Flying"), "enchanted: it loses flying")
	assert_eq(engine.power_of(angel), 4 - 6, "and gets -6/-0 (power can be negative, CR 107.1b)")
	assert_true(engine.has_keyword(angel, "Vigilance"), "its other keywords stay")


func test_colossus_hammer_grounds_its_bearer() -> void:
	var engine := Play.new_game(db)
	var angel := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Serra Angel")
	var hammer := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Colossus Hammer")
	hammer.attached_to = angel.object_id
	assert_false(engine.has_keyword(angel, "Flying"), "equipped: no flying")
	assert_eq(engine.power_of(angel), 14, "4 + 10")
	hammer.attached_to = 0
	assert_true(engine.has_keyword(angel, "Flying"), "unequipped, it flies again")


func test_aether_tunnel_makes_unblockable() -> void:
	var engine := Play.new_game(db)
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var tunnel := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Aether Tunnel")
	tunnel.attached_to = bears.object_id
	assert_true(engine.has_keyword(bears, "Unblockable"), "can't be blocked")
	assert_eq(engine.power_of(bears), 3, "+1/+0")
