@tool
extends McpTestSuite

## Twenty-fourth group of December 2026 wordings, played with real catalog cards: pitch costs ("You may [pay 1 life and] exile a
## blue card from your hand rather than pay this spell's mana cost", CR 118.9), Spider Climb's "cast as though it had flash ...
## sacrifices it at the beginning of the next cleanup step", and paid flash on a permanent (Harbinger of the Tides) not being
## mistaken for a "cast ... spells as though they had flash" static once it's on the battlefield.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Force of Will", "Force of Negation", "Unmask", "Spider Climb", "Harbinger of the Tides", "Counterspell",
	"Doom Blade", "Grizzly Bears", "Hill Giant", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch24"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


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


func _pitch_options(engine: RulesEngine, pid: int, spell: GameObject) -> Array:
	var out: Array = []
	for o in engine.kw.cast_options(pid, spell):
		if str((o.extra as Dictionary).get("mode", "")) == "alt_pitch":
			out.append(o)
	return out


func test_lines_are_read() -> void:
	assert_true(db.definition_for("Force of Will").kw().has("alt_pitch"), "Force of Will")
	assert_true(bool(db.definition_for("Force of Negation").kw().get("alt_pitch", {}).get("not_your_turn", false)), "Force of Negation")
	assert_true(db.definition_for("Unmask").kw().has("alt_pitch"), "Unmask")
	assert_false(_line_unread("Force of Will", "rather than pay"), "Force of Will's line isn't left unread")
	assert_false(_line_unread("Spider Climb", "as though it had flash"), "Spider Climb")


func test_force_of_will_offers_each_blue_card() -> void:
	var engine := _engine()
	var fow := _put(engine, 0, EngineEnums.ZoneId.HAND, "Force of Will")
	assert_eq(_pitch_options(engine, 0, fow).size(), 0, "no other blue card: no pitch option")
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Counterspell")
	_put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	var opts := _pitch_options(engine, 0, fow)
	assert_eq(opts.size(), 1, "one blue card: one option")
	var plan: Dictionary = engine.kw.plan(0, fow, {"mode": "alt_pitch", "pitch_id": spell.object_id})
	assert_true(bool(plan.ok), "the plan works")
	assert_eq(int(plan.life), 1, "pay 1 life")
	assert_eq(Array(plan.exile_ids), [spell.object_id], "exile the Counterspell")
	assert_true((plan.cost as ManaCost).is_zero(), "no mana")


func test_force_of_negation_only_on_other_turns() -> void:
	var engine := _engine()
	var fon := _put(engine, 0, EngineEnums.ZoneId.HAND, "Force of Negation")
	_put(engine, 0, EngineEnums.ZoneId.HAND, "Counterspell")
	assert_eq(_pitch_options(engine, 0, fon).size(), 0, "your turn: no pitch")
	engine.state.active_player_id = 1
	assert_eq(_pitch_options(engine, 0, fon).size(), 1, "their turn: it can be pitched")


func test_unmask_is_cast_by_exiling_a_black_card() -> void:
	var engine := _engine()
	var unmask := _put(engine, 0, EngineEnums.ZoneId.HAND, "Unmask")
	var blade := _put(engine, 0, EngineEnums.ZoneId.HAND, "Doom Blade")
	var bears := _put(engine, 1, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	var r := Play.cast(engine, 0, unmask, [TargetingManager.encode_player(1)], {"mode": "alt_pitch", "pitch_id": blade.object_id})
	assert_true(r.ok, "cast with no lands: " + str(r.error))
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 0, "Doom Blade"), 1, "the Doom Blade was exiled to pay")
	Play.resolve(engine, func(dec: PlayerDecision) -> Variant: return bears.object_id if dec.candidates.has(bears.object_id) else null)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Grizzly Bears"), 1, "their creature card was discarded")


func test_spider_climb_at_instant_speed_is_sacrificed_at_cleanup() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Forest", 1)
	engine.state.active_player_id = 1
	engine.priority.give(engine.state, 0)
	var climb := _put(engine, 0, EngineEnums.ZoneId.HAND, "Spider Climb")
	assert_true(Play.cast(engine, 0, climb, [bears.object_id]).ok, "cast on the opponent's turn")
	Play.resolve(engine)
	assert_eq(engine.toughness_of(bears), 5, "+0/+3 for now")
	engine.state.step = EngineEnums.Step.END
	engine.turn._finish_step_and_enter_next()
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Spider Climb"), 1, "sacrificed at the cleanup step")


func test_spider_climb_at_sorcery_speed_stays() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Forest", 1)
	var climb := _put(engine, 0, EngineEnums.ZoneId.HAND, "Spider Climb")
	assert_true(Play.cast(engine, 0, climb, [bears.object_id]).ok, "cast in your main phase")
	Play.resolve(engine)
	engine.state.step = EngineEnums.Step.END
	engine.turn._finish_step_and_enter_next()
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Spider Climb"), 0, "it stays")


func test_harbinger_on_the_battlefield_grants_no_flash() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Harbinger of the Tides")
	var giant := _put(engine, 0, EngineEnums.ZoneId.HAND, "Hill Giant")
	assert_false(engine._flash_granted(0, giant), "its own paid flash isn't a flash grant for other spells")
	var harb := _put(engine, 0, EngineEnums.ZoneId.HAND, "Harbinger of the Tides")
	var has_flash_opt := false
	for o in engine.kw.cast_options(0, harb):
		if str((o.extra as Dictionary).get("mode", "")) == "flash_paid":
			has_flash_opt = true
	assert_true(has_flash_opt, "a Harbinger in hand still offers flash for {2} more")
