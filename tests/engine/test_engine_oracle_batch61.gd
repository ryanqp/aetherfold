@tool
extends McpTestSuite

## Sixty-first group of December 2026 wordings, played with real catalog cards: "Until end of turn, target creature loses all
## abilities and becomes a blue Frog with base power and toughness 1/1." (Turn to Frog), "... becomes a blue Dragon Illusion with
## base power and toughness 4/4, loses all abilities, and gains flying." (Dance of the Skywise), "... becomes an Avatar in addition
## to its other types and gains flying, first strike, lifelink, and hexproof." (Enter the Avatar State) and "... loses all
## abilities and has base power and toughness 0/1." (Humble). PUMP lose_all / base_pt / set_subtypes / add_subtypes / set_colors;
## a permanent that lost its abilities has no static abilities working either (LayerManager.timed_loss, CR 613.1f).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Turn to Frog", "Dance of the Skywise", "Enter the Avatar State", "Humble", "Benalish Marshal", "Serra Angel",
	"Grizzly Bears", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch61"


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


func _cast_on(engine: RulesEngine, card_name: String, land: String, n: int, target: GameObject) -> void:
	Play.lands(engine, db, 0, land, n)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, card_name)
	assert_true(Play.cast(engine, 0, spell, [target.object_id]).ok, "cast %s" % card_name)
	Play.resolve(engine)


func test_lines_are_read() -> void:
	assert_false(_line_unread("Turn to Frog", "Frog"), "Turn to Frog")
	assert_false(_line_unread("Dance of the Skywise", "Dragon Illusion"), "Dance of the Skywise")
	assert_false(_line_unread("Enter the Avatar State", "Avatar"), "Enter the Avatar State")
	assert_false(_line_unread("Humble", "base power"), "Humble")


func test_turn_to_frog() -> void:
	var engine := Play.new_game(db)
	var angel := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Serra Angel")
	_cast_on(engine, "Turn to Frog", "Island", 2, angel)
	var snap: Dictionary = engine.layers.snapshot(engine.state, angel)
	assert_eq(int(snap.power), 1, "base power 1")
	assert_eq(int(snap.toughness), 1, "base toughness 1")
	assert_false(engine.has_keyword(angel, "Flying"), "lost flying")
	assert_false(engine.has_keyword(angel, "Vigilance"), "lost vigilance")
	assert_true(str(snap.type_line).contains("Frog") and not str(snap.type_line).contains("Angel"), "a Frog, not an Angel: %s" % str(snap.type_line))
	assert_eq(Array(angel.colors_now()), ["U"], "blue")
	engine.layers.clear_until_eot(engine.state)
	assert_true(engine.has_keyword(angel, "Flying"), "flying again after the turn")
	assert_eq(Array(angel.colors_now()), ["W"], "white again")


func test_dance_of_the_skywise_keeps_the_flying_it_gives() -> void:
	var engine := Play.new_game(db)
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_cast_on(engine, "Dance of the Skywise", "Island", 2, bears)
	var snap: Dictionary = engine.layers.snapshot(engine.state, bears)
	assert_eq(int(snap.power), 4, "4/4")
	assert_true(engine.has_keyword(bears, "Flying"), "gains flying after losing everything")
	assert_true(str(snap.type_line).contains("Dragon") and str(snap.type_line).contains("Illusion"), "a Dragon Illusion")


func test_enter_the_avatar_state_adds_a_type() -> void:
	var engine := Play.new_game(db)
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_cast_on(engine, "Enter the Avatar State", "Plains", 1, bears)
	var snap: Dictionary = engine.layers.snapshot(engine.state, bears)
	assert_true(str(snap.type_line).contains("Bear") and str(snap.type_line).contains("Avatar"), "a Bear Avatar: %s" % str(snap.type_line))
	for kw in ["Flying", "First strike", "Lifelink", "Hexproof"]:
		assert_true(engine.has_keyword(bears, kw), kw)
	assert_eq(int(snap.power), 2, "still 2/2")


func test_humble_turns_off_a_lord() -> void:
	var engine := Play.new_game(db)
	var marshal := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Benalish Marshal")
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	assert_eq(int(engine.layers.snapshot(engine.state, bears).power), 3, "the Marshal's +1/+1")
	_cast_on(engine, "Humble", "Plains", 2, marshal)
	var ms: Dictionary = engine.layers.snapshot(engine.state, marshal)
	assert_eq(int(ms.power), 0, "0/1")
	assert_eq(int(ms.toughness), 1, "0/1")
	assert_eq(int(engine.layers.snapshot(engine.state, bears).power), 2, "the Marshal lost its static: the Bears are 2/2")
