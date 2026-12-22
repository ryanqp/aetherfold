@tool
extends McpTestSuite

## Thirty-first group of December 2026 wordings, played with real catalog cards: "Its controller may search their library for a basic
## land card, put it onto the battlefield [tapped], then shuffle" (Assassin's Trophy, Erode), the Phantoms' "If damage would be dealt
## to ~, prevent that damage. Remove a +1/+1 counter from ~", "Untap those creatures" after several targets, and "Exile ~ with three
## time counters on it" (suspended again, CR 702.62a).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Assassin's Trophy", "Erode", "Phantom Nantuko", "Triton Tactics", "Inspiring Refrain", "Lightning Bolt",
	"Grizzly Bears", "Hill Giant", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch31"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db, "Forest")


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


func _line_unread(card_name: String, fragment: String) -> bool:
	var def := db.definition_for(card_name)
	if def == null:
		return true
	for st in db.line_status(def):
		if str(st.line).contains(fragment) and not bool(st.read):
			return true
	return false


func test_lines_are_read() -> void:
	assert_true(_line_read("Assassin's Trophy", "basic land card"), "Assassin's Trophy")
	assert_true(_line_read("Erode", "basic land card"), "Erode")
	assert_false(_line_unread("Phantom Nantuko", "prevent that damage"), "Phantom Nantuko")
	assert_true(_line_read("Inspiring Refrain", "time counters"), "Inspiring Refrain")


func test_assassins_trophy_gives_them_an_untapped_basic() -> void:
	var engine := _engine()
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Swamp", 1)
	Play.lands(engine, db, 0, "Forest", 1)
	var trophy := _put(engine, 0, EngineEnums.ZoneId.HAND, "Assassin's Trophy")
	assert_true(Play.cast(engine, 0, trophy, [giant.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Hill Giant"), 1, "destroyed")
	var land := Play.on_battlefield(engine, 1, "Forest")
	assert_true(land != null, "they found a basic land")
	if land != null:
		assert_false(land.tapped, "untapped")


func test_erode_gives_a_tapped_basic() -> void:
	var engine := _engine()
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Plains", 1)
	var erode := _put(engine, 0, EngineEnums.ZoneId.HAND, "Erode")
	assert_true(Play.cast(engine, 0, erode, [giant.object_id]).ok)
	Play.resolve(engine)
	var land := Play.on_battlefield(engine, 1, "Forest")
	assert_true(land != null and land.tapped, "a tapped basic land for them")


func test_phantom_nantuko_prevents_and_shrinks() -> void:
	var engine := _engine()
	var nan := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Phantom Nantuko")
	engine.process_zone_events()
	assert_eq(int(nan.counters.get("+1/+1", 0)), 2, "two counters as it enters")
	Play.lands(engine, db, 0, "Mountain", 1)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(Play.cast(engine, 0, bolt, [nan.object_id]).ok)
	Play.resolve(engine)
	assert_eq(nan.damage_marked, 0, "the damage is prevented")
	assert_eq(int(nan.counters.get("+1/+1", 0)), 1, "and it loses a counter")


func test_triton_tactics_untaps_both_targets() -> void:
	var def := db.definition_for("Triton Tactics")
	var untaps: Array = []
	for a in def.abilities:
		if a is Ability:
			for e in (a as Ability).effects:
				if (e as AbilityEffect).kind == &"UNTAP":
					untaps.append(int((e as AbilityEffect).params.get("target", -1)))
	assert_eq(untaps, [0, 1], "\"Untap those creatures\": both target slots")


func test_inspiring_refrain_suspends_itself_again() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Island", 6)
	var refrain := _put(engine, 0, EngineEnums.ZoneId.HAND, "Inspiring Refrain")
	var hand := Play.hand(engine, 0)
	assert_true(Play.cast(engine, 0, refrain).ok)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand - 1 + 2, "drew two")
	var ex: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.EXILE, 0)
	assert_eq(ex.object_ids.size(), 1, "exiled, not in the graveyard")
	if ex.object_ids.size() == 1:
		var card: GameObject = engine.state.objects[ex.object_ids[0]]
		assert_eq(int(card.counters.get("time", 0)), 3, "with three time counters")
		assert_eq(card.cast_mode, "suspend", "suspended")
