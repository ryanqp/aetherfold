@tool
extends McpTestSuite

## Sixtieth group of December 2026 wordings, played with real catalog cards: "~ deals N damage ... instead" when the target is
## something or a condition holds - "If that creature is white or blue, ~ deals 4 damage to it instead." (Lightning Dart), "If
## that permanent is green, ..." (Burning Hands), "If that creature has a +1/+1 counter on it, ..." (Bring Low) and a line of its
## own: "Morbid — ~ deals 5 damage instead if a creature died this turn." (Brimstone Volley). The first damage carries the check
## negated (if_target_matches negate / if_cond not), the new one the check.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Lightning Dart", "Burning Hands", "Bring Low", "Brimstone Volley", "Serra Angel", "Hill Giant", "Craw Wurm",
	"Grizzly Bears", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch60"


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


func _damage_after(card_name: String, victim: String, lands: int, setup: Callable = Callable()) -> int:
	var engine := Play.new_game(db)
	var v := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, victim)
	if setup.is_valid():
		setup.call(engine, v)
	Play.lands(engine, db, 0, "Mountain", lands)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, card_name)
	assert_true(Play.cast(engine, 0, spell, [v.object_id]).ok, "cast %s" % card_name)
	Play.resolve(engine)
	var now: GameObject = engine.state.objects.get(v.object_id)
	if now == null or now.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return 99
	return now.damage_marked


func test_lines_are_read() -> void:
	assert_false(_line_unread("Lightning Dart", "instead"), "Lightning Dart")
	assert_false(_line_unread("Burning Hands", "instead"), "Burning Hands")
	assert_false(_line_unread("Bring Low", "instead"), "Bring Low")
	assert_false(_line_unread("Brimstone Volley", "instead"), "Brimstone Volley")


func test_lightning_dart_checks_the_color() -> void:
	## Serra Angel (4/4, white): 4 damage kills it; Craw Wurm (6/4, green): just 1
	assert_eq(_damage_after("Lightning Dart", "Serra Angel", 2), 99, "4 to a white creature")
	assert_eq(_damage_after("Lightning Dart", "Craw Wurm", 2), 1, "1 to a green one")


func test_burning_hands_hits_green_harder() -> void:
	assert_eq(_damage_after("Burning Hands", "Craw Wurm", 2), 99, "6 to a green creature")
	assert_eq(_damage_after("Burning Hands", "Serra Angel", 2), 2, "2 to a white one")


func test_bring_low_with_a_counter() -> void:
	assert_eq(_damage_after("Bring Low", "Craw Wurm", 4), 3, "3 without a counter")
	var add_counter := func(_engine: RulesEngine, v: GameObject) -> void:
		v.counters["+1/+1"] = 1
	assert_eq(_damage_after("Bring Low", "Craw Wurm", 4, add_counter), 99, "5 to a 7/5 with a counter")


func test_brimstone_volley_morbid() -> void:
	var engine := Play.new_game(db)
	var life := Play.life(engine, 1)
	Play.lands(engine, db, 0, "Mountain", 3)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Brimstone Volley")
	assert_true(Play.cast(engine, 0, spell, [TargetingManager.encode_player(1)]).ok, "cast at the opponent")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 3, "no creature died: 3")
	var engine2 := Play.new_game(db)
	var bears := _put(engine2, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	engine2.state.zones.move(bears.object_id, EngineEnums.ZoneId.GRAVEYARD)
	var life2 := Play.life(engine2, 1)
	Play.lands(engine2, db, 0, "Mountain", 3)
	var spell2 := _put(engine2, 0, EngineEnums.ZoneId.HAND, "Brimstone Volley")
	assert_true(Play.cast(engine2, 0, spell2, [TargetingManager.encode_player(1)]).ok, "cast at the opponent")
	Play.resolve(engine2)
	assert_eq(Play.life(engine2, 1), life2 - 5, "a creature died this turn: 5")
