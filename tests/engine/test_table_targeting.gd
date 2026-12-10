@tool
extends McpTestSuite

## The table screen while a target is chosen: the legal targets on the table glow and the rest is dimmed, the target list docks
## at the side (the table stays clickable), and a click on a glowing card picks it. Runs the real table scene on a game set up
## through GameSession.

const Play := preload("res://tests/engine/catalog_play.gd")

var db: CardDatabase


func suite_name() -> String:
	return "table_targeting"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(["Lightning Bolt", "Grizzly Bears", "Hill Giant", "Mountain", "Island"])


func _table_with_session() -> Array:
	var table: Node = (load("res://scenes/table.tscn") as PackedScene).instantiate()
	## (suites run before the scene tree starts, so the table is built by calling _ready by hand; each test frees it)
	table._ready()
	var session := GameSession.new()
	session.match_start = GameSession.MatchStart.MAIN_GAME
	session.engine = Play.new_game(db)
	session.db = db
	session.you_seat = 0
	session.engine.interactive_seats = [0]
	table.session = session
	return [table, session]


func _chip_for(table: Node, card_id: String) -> Button:
	for zone in [table.you_zones, table.rival_zones]:
		for key in (zone as Dictionary).keys():
			var row: Variant = (zone as Dictionary)[key]
			if row is Node:
				for c in (row as Node).get_children():
					if c is Button and (c as Button).tooltip_text != "" and _chip_id(table, c as Button) == card_id:
						return c
	return null


## (chips don't store their id; the pressed signal is bound with it)
func _chip_id(_table: Node, b: Button) -> String:
	for conn in b.pressed.get_connections():
		var cb: Callable = conn.get("callable")
		if cb.get_bound_arguments_count() > 0:
			return str(cb.get_bound_arguments()[0])
	return ""


func test_legal_targets_glow_and_a_click_on_one_picks_it() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	var session: GameSession = pair[1]
	var engine := session.engine
	var bears := Play.put(engine, db, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var giant := Play.put(engine, db, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var mountain := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Mountain")
	var bolt := Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	session.rebuild_view()
	var r: SubmitResult = session.cast_auto(0, bolt.object_id)
	assert_true(r.ok, r.error)
	table._refresh()
	var glowing: Dictionary = table._targeting
	assert_true(glowing.has(str(bears.object_id)) and glowing.has(str(giant.object_id)), "both creatures are legal targets: %s" % str(glowing.keys()))
	assert_false(glowing.has(str(mountain.object_id)), "a land is not (Bolt: any target = creature, player, planeswalker, battle)")
	assert_true(table._choice_dialog != null and table._choice_dialog.docked, "the target list is docked, not covering the table")
	var giant_chip := _chip_for(table, str(giant.object_id))
	assert_true(giant_chip != null, "the Giant is drawn on the table")
	if giant_chip != null:
		assert_eq(giant_chip.modulate.a, 1.0, "a legal target is shown at full strength")
		assert_true(giant_chip.tooltip_text.begins_with("Legal target: click to choose it."), giant_chip.tooltip_text)
	var mountain_chip := _chip_for(table, str(mountain.object_id))
	assert_true(mountain_chip != null, "the Mountain is drawn on the table")
	if mountain_chip != null:
		assert_true(mountain_chip.modulate.a < 0.5, "a card that can't be targeted is dimmed")
	## Click the Giant on the table.
	table._on_select(str(giant.object_id))
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Hill Giant"), 1, "the Giant was the target")
	assert_true(engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).has(bears.object_id), "the Bears were not")
	table._refresh()
	assert_true(table._targeting.is_empty(), "no glow once the target is chosen")
	table.free()


func test_clicking_a_card_that_is_not_a_target_does_nothing() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	var session: GameSession = pair[1]
	var engine := session.engine
	Play.put(engine, db, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.put(engine, db, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var mountain := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Mountain")
	var bolt := Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	session.rebuild_view()
	assert_true(session.cast_auto(0, bolt.object_id).ok)
	table._refresh()
	table._on_select(str(mountain.object_id))
	assert_eq(str(session.prompt_for(0).get("kind", "")), "target", "still choosing")
	assert_eq((engine.state.stack as MagicStack).size(), 0, "nothing was cast at the land")
	table.free()
