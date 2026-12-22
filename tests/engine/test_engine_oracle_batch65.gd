@tool
extends McpTestSuite

## Sixty-fifth group of December 2026 wordings, played with real catalog cards: soulbond statics (CR 702.95) - "As long as ~ is
## paired with another creature, both creatures have flying." (Wingcrafter), "... each of those creatures gets +1/+1." (Trusted
## Forcemage), '... each of those creatures has "{R}: ~ gets +1/+0 until end of turn."' (Stonewright): a static with scope PAIRED,
## it and its partner while they're paired; and "As long as ~ is monstrous, it has flying." (Chillerpillar, condition self_mark).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Wingcrafter", "Trusted Forcemage", "Stonewright", "Chillerpillar", "Grizzly Bears", "Hill Giant", "Plains",
	"Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch65"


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


func _pair(a: GameObject, b: GameObject) -> void:
	a.paired_with = b.object_id
	b.paired_with = a.object_id


func test_lines_are_read() -> void:
	assert_false(_line_unread("Wingcrafter", "paired with another creature"), "Wingcrafter")
	assert_false(_line_unread("Trusted Forcemage", "paired with another creature"), "Trusted Forcemage")
	assert_false(_line_unread("Stonewright", "paired with another creature"), "Stonewright")
	assert_false(_line_unread("Chillerpillar", "monstrous, it has flying"), "Chillerpillar")


func test_wingcrafter_gives_both_flying() -> void:
	var engine := Play.new_game(db)
	var wing := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Wingcrafter")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var giant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	assert_false(engine.has_keyword(wing, "Flying"), "unpaired: no flying")
	_pair(wing, bears)
	assert_true(engine.has_keyword(wing, "Flying"), "paired: Wingcrafter flies")
	assert_true(engine.has_keyword(bears, "Flying"), "and its partner")
	assert_false(engine.has_keyword(giant, "Flying"), "not a third creature")
	engine.state.zones.move(bears.object_id, EngineEnums.ZoneId.GRAVEYARD)
	assert_false(engine.has_keyword(wing, "Flying"), "the partner left: no longer paired")


func test_trusted_forcemage_pumps_both() -> void:
	var engine := Play.new_game(db)
	var mage := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Trusted Forcemage")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_pair(mage, bears)
	assert_eq(int(engine.layers.snapshot(engine.state, mage).power), 3, "2/2 + 1")
	assert_eq(int(engine.layers.snapshot(engine.state, bears).power), 3, "the Bears 3/3")


func test_stonewright_grants_firebreathing() -> void:
	var engine := Play.new_game(db)
	var wright := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Stonewright")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_pair(wright, bears)
	var found := false
	for ab in engine.layers.abilities_for(engine.state, bears):
		if (ab as Ability).kind == &"ACTIVATED":
			found = true
	assert_true(found, "the Bears have the {R} pump")
	Play.lands(engine, db, 0, "Mountain", 1)
	var pump: Ability = null
	for ab2 in engine.layers.abilities_for(engine.state, bears):
		if (ab2 as Ability).kind == &"ACTIVATED":
			pump = ab2
	assert_true(Play.activate(engine, 0, bears, pump).ok, "activate it")
	Play.resolve(engine)
	assert_eq(int(engine.layers.snapshot(engine.state, bears).power), 3, "2 + 1 until end of turn")


func test_chillerpillar_flies_once_monstrous() -> void:
	var engine := Play.new_game(db)
	var pillar := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Chillerpillar")
	assert_false(engine.has_keyword(pillar, "Flying"), "not monstrous")
	pillar.marks["monstrous"] = true
	assert_true(engine.has_keyword(pillar, "Flying"), "monstrous: flying")
