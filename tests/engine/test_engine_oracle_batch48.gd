@tool
extends McpTestSuite

## Forty-eighth group of December 2026 wordings, played with real catalog cards: "As long as ~ is equipped / untapped / renowned,
## it gets +N/+N and has <keyword>" (the "it" after the condition is the creature itself; "renowned" is the renowned counter).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Leonin Den-Guard", "Kor Duelist", "Skyhunter Cub", "Bonesplitter", "Plains", "Island", "Swamp", "Mountain",
	"Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch48"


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
	assert_false(_line_unread("Leonin Den-Guard", "is equipped"), "Leonin Den-Guard")
	assert_false(_line_unread("Kor Duelist", "is equipped"), "Kor Duelist")
	assert_false(_line_unread("Skyhunter Cub", "is equipped"), "Skyhunter Cub")


func test_den_guard_grows_when_equipped() -> void:
	var engine := Play.new_game(db)
	var guard := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Leonin Den-Guard")
	assert_eq(engine.power_of(guard), 1, "1/3 unequipped")
	assert_false(engine.has_keyword(guard, "Vigilance"), "no vigilance yet")
	var blade := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Bonesplitter")
	blade.attached_to = guard.object_id
	assert_eq(engine.power_of(guard), 1 + 1 + 2, "equipped: +1/+1 of its own and Bonesplitter's +2/+0")
	assert_true(engine.has_keyword(guard, "Vigilance"), "and vigilance")


func test_kor_duelist_gets_double_strike_when_equipped() -> void:
	var engine := Play.new_game(db)
	var duelist := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Kor Duelist")
	assert_false(engine.has_keyword(duelist, "Double strike"), "not yet")
	var blade := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Bonesplitter")
	blade.attached_to = duelist.object_id
	assert_true(engine.has_keyword(duelist, "Double strike"), "double strike while equipped")


func test_skyhunter_cub_flies_when_equipped() -> void:
	var engine := Play.new_game(db)
	var cub := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Skyhunter Cub")
	var blade := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Bonesplitter")
	blade.attached_to = cub.object_id
	assert_true(engine.has_keyword(cub, "Flying"), "flying while equipped")
	blade.attached_to = 0
	assert_false(engine.has_keyword(cub, "Flying"), "and not after")
