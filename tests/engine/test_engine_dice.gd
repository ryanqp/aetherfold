@tool
extends McpTestSuite

## Rolling a die (CR 706) with a result table: "Roll a d20." and its rows "1—9 | ...", "10—19 | ...", "20 | ..." read from Oracle
## text; the roll is announced in History and only the row it lands in happens. Real catalog cards.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Contact Other Plane", "Recruitment Drive", "Thunderwave", "Island", "Plains", "Mountain", "Grizzly Bears"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_dice"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _rolled(engine: RulesEngine) -> int:
	var re := RegEx.create_from_string("rolled (\\d+) on a d20")
	for ev in engine.state.log.since(0):
		var e := ev as GameEvent
		if e != null and e.type == EngineEnums.EventType.NOTE:
			var m := re.search(str(e.payload.get("text", "")))
			if m != null:
				return int(m.get_string(1))
	return -1


func test_dice_cards_are_read() -> void:
	for n in ["Contact Other Plane", "Recruitment Drive"]:
		var def := db.definition_for(n)
		assert_true(def != null, n)
		if def == null:
			continue
		for st in db.line_status(def):
			assert_true(bool(st.read), "%s: %s" % [n, str(st.line)])


func test_a_table_with_an_unreadable_row_is_not_counted_as_read() -> void:
	## A row nobody can play: its roll is listed as not played, not half-played.
	var def := CardDefinition.new()
	def.name = "Test Wave"
	def.type_line = "Sorcery"
	def.mana_cost = "{3}{R}"
	def.oracle_text = "Roll a d20.\n1—9 | Draw a card.\n10—20 | Frobnicate each creature twice."
	var roll_read := true
	for st in db.line_status(def):
		if str(st.line).begins_with("Roll a d20"):
			roll_read = bool(st.read)
	assert_false(roll_read, "the roll line is reported as unread")


func test_only_the_rolled_row_happens() -> void:
	## Several seeds, so more than one row gets exercised.
	for seed_n in [1, 7, 23, 99]:
		var engine := Play.new_game(db)
		engine.state.rng.setup(seed_n)
		Play.lands(engine, db, 0, "Island", 4)
		var spell := Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Contact Other Plane")
		var hand := Play.hand(engine, 0)
		assert_true(Play.cast(engine, 0, spell).ok)
		Play.resolve(engine)
		var roll := _rolled(engine)
		assert_true(roll >= 1 and roll <= 20, "the roll is in History (%d)" % roll)
		var drawn := Play.hand(engine, 0) - (hand - 1)
		assert_eq(drawn, 3 if roll == 20 else 2, "roll %d: %d cards drawn" % [roll, drawn])


func test_token_rows() -> void:
	var engine := Play.new_game(db)
	engine.state.rng.setup(5)
	Play.lands(engine, db, 0, "Plains", 3)
	var spell := Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Recruitment Drive")
	assert_true(Play.cast(engine, 0, spell).ok)
	Play.resolve(engine)
	var roll := _rolled(engine)
	assert_eq(Play.tokens(engine, 0), 3 if roll == 20 else 2, "roll %d" % roll)
