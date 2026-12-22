@tool
extends McpTestSuite

## Nineteenth group of December 2026 wordings, played with real catalog cards: "You may cast ~ as though it had flash if you pay
## {2} more to cast it" (a cast option with the extra cost, KeywordRules.flash_for).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Ghitu Fire", "Harbinger of the Tides", "Toxic Deluge", "Bond of Agony", "Plaxmanta", "Hill Giant", "Grizzly Bears", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch19"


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
	assert_true(_line_read("Ghitu Fire", "as though it had flash"), "Ghitu Fire")
	assert_true(_line_read("Harbinger of the Tides", "as though it had flash"), "Harbinger of the Tides")


func test_ghitu_fire_at_instant_speed_costs_two_more() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Mountain", 4)
	var fire := _put(engine, 0, EngineEnums.ZoneId.HAND, "Ghitu Fire")
	## The opponent's turn: a sorcery can't normally be cast now.
	engine.state.active_player_id = 1
	engine.priority.give(engine.state, 0)
	assert_false(engine.kw.timing_ok(0, fire, ""), "not as a sorcery on the opponent's turn")
	assert_true(engine.kw.timing_ok(0, fire, "flash_paid"), "but as though it had flash")
	var plan: Dictionary = engine.kw.plan(0, fire, {"mode": "flash_paid", "x": 1})
	assert_true(bool(plan.ok), "the flash cast is planned")
	assert_eq((plan.cost as ManaCost).cmc(), 4, "{X}{R} with X = 1, plus {2}")
	var life := Play.life(engine, 1)
	assert_true(Play.cast(engine, 0, fire, [TargetingManager.encode_player(1)], {"mode": "flash_paid", "x": 1}).ok, "cast at instant speed")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 1, "X = 1 damage")


func test_pay_x_life_lines_are_read() -> void:
	## (the cost line is a keyword line: read by KeywordLines, so it isn't listed among the card's lines)
	assert_true(bool(db.definition_for("Toxic Deluge").kw().get("additional_life_x", false)), "Toxic Deluge cost")
	assert_true(_line_read("Toxic Deluge", "-X/-X"), "Toxic Deluge effect")
	assert_true(_line_read("Bond of Agony", "loses X life"), "Bond of Agony")


func test_toxic_deluge_pays_x_life() -> void:
	var engine := _engine()
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Swamp", 3)
	var td := _put(engine, 0, EngineEnums.ZoneId.HAND, "Toxic Deluge")
	var labels: Array = []
	for o in engine.kw.cast_options(0, td):
		labels.append(str((o as Dictionary).label))
	assert_true(labels.has("Cast with X = 2 (pay 2 life)"), "an option for each X: %s" % str(labels.slice(0, 4)))
	var life := Play.life(engine, 0)
	assert_true(Play.cast(engine, 0, td, [], {"x": 2}).ok, "cast with X = 2")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), life - 2, "paid 2 life")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Grizzly Bears"), 1, "the 2/2 died")
	assert_true(Play.on_battlefield(engine, 1, "Hill Giant") != null, "the 3/3 survived as a 1/1")
	assert_true(bears != null and giant != null)

func test_plaxmanta_needs_green_mana() -> void:
	assert_true(_line_read("Plaxmanta", "unless {G} was spent"), "Plaxmanta")
	var engine := _engine()
	Play.lands(engine, db, 0, "Island", 2)
	var pm := _put(engine, 0, EngineEnums.ZoneId.HAND, "Plaxmanta")
	assert_true(Play.cast(engine, 0, pm).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Plaxmanta"), 1, "no {G} was spent: sacrificed")
	var engine2 := _engine()
	Play.lands(engine2, db, 0, "Island", 1)
	Play.lands(engine2, db, 0, "Forest", 1)
	var pm2 := _put(engine2, 0, EngineEnums.ZoneId.HAND, "Plaxmanta")
	assert_true(Play.cast(engine2, 0, pm2).ok)
	Play.resolve(engine2)
	assert_true(Play.on_battlefield(engine2, 0, "Plaxmanta") != null, "{G} was spent: it stays")