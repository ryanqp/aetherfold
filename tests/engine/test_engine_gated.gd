@tool
extends McpTestSuite
## Rules that only count some of the time: "Max speed — ..." (CR 702.179), a Class's levels (CR 716), exhaust. Every kind of ability has to
## respect it, a rule kept in one of LayerManager's per-card lists too.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Endrider Spikespitter", "Nesting Bot", "Endrider Catalyzer", "Vnwxt, Verbose Host", "Far Fortune, End Boss", "Lightwheel Enhancements",
	"Artist's Talent", "Loot, the Pathfinder", "Mana Seism"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Shock", "Divination"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db



func suite_name() -> String:
	return "engine_gated"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


func _count(e, pid: int, card_name: String) -> int:
	return Play.count_in(e, BF, pid, card_name)


func _speed(e, pid: int, n: int) -> void:
	e.state.players[pid].speed = n


func _mana(e, obj) -> SubmitResult:
	var a := GameAction.new()
	a.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	a.player_id = 0
	a.object_id = obj.object_id
	a.ability_id = Play.ability(obj, &"MANA").ability_id
	a.extra = {auto_pay = true}
	return e.submit(a)


func test_max_speed_trigger() -> void:
	for speed in [3, 4]:
		var e = Play.new_game(db)
		Play.put(e, db, 1, BF, "Endrider Spikespitter")
		_speed(e, 1, speed)
		Play.to_step(e, EngineEnums.Step.END)
		Play.to_step(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		assert_eq(e.state.active_player_id, 1)
		assert_eq(e.state.zones.get_zone(EXILE, 1).object_ids.size(), 1 if speed == 4 else 0, "speed %d" % speed)


func test_max_speed_own_size() -> void:
	var e = Play.new_game(db)
	var bot = Play.put(e, db, 0, BF, "Nesting Bot")
	_speed(e, 0, 3)
	assert_eq(e.power_of(bot), 1)
	_speed(e, 0, 4)
	assert_eq(e.power_of(bot), 2)


func test_max_speed_mana() -> void:
	for speed in [3, 4]:
		var e = Play.new_game(db)
		var one = Play.put(e, db, 0, BF, "Endrider Catalyzer")
		_speed(e, 0, speed)
		var r = _mana(e, one)
		assert_eq(r.ok, speed == 4, "speed %d" % speed)
		assert_eq(one.tapped, speed == 4, "speed %d" % speed)


func test_max_speed_draws() -> void:
	for speed in [3, 4]:
		var e = Play.new_game(db)
		Play.put(e, db, 0, BF, "Vnwxt, Verbose Host")
		Play.lands(e, db, 0, "Island", 3)
		_speed(e, 0, speed)
		var spell = Play.put(e, db, 0, HAND, "Divination")
		var cards: int = Play.hand(e, 0)
		assert_true(Play.cast(e, 0, spell).ok)
		Play.resolve(e)
		assert_eq(Play.hand(e, 0), cards - 1 + (4 if speed == 4 else 2), "speed %d" % speed)


func test_max_speed_damage() -> void:
	for speed in [3, 4]:
		var e = Play.new_game(db)
		Play.put(e, db, 0, BF, "Far Fortune, End Boss")
		Play.lands(e, db, 0, "Mountain", 1)
		_speed(e, 0, speed)
		assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [FACE]).ok)
		Play.resolve(e)
		assert_eq(Play.life(e, 1), 37 if speed == 4 else 38, "speed %d" % speed)


func test_max_speed_cast_from_graveyard() -> void:
	for speed in [3, 4]:
		var e = Play.new_game(db)
		var bear = Play.put(e, db, 0, BF, "Grizzly Bears")
		Play.lands(e, db, 0, "Plains", 1)
		_speed(e, 0, speed)
		var card = Play.put(e, db, 0, GRAVEYARD, "Lightwheel Enhancements")
		Play.cast(e, 0, card, [bear.object_id], {"mode": "own_cast", "own_idx": 0})
		if speed == 4:
			Play.resolve(e)
		assert_eq(_count(e, 0, "Lightwheel Enhancements"), 1 if speed == 4 else 0, "speed %d" % speed)


func test_a_class_rule_waits_for_its_level() -> void:
	for level in [1, 2, 3]:
		var e = Play.new_game(db)
		var talent = Play.put(e, db, 0, BF, "Artist's Talent")
		talent.counters["level"] = level - 1
		Play.lands(e, db, 0, "Mountain", 1)
		assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [FACE]).ok)
		Play.resolve(e, func(_d): return false)
		assert_eq(Play.life(e, 1), 36 if level == 3 else 38, "level %d" % level)


func test_exhaust_mana_once() -> void:
	var e = Play.new_game(db)
	var loot = Play.put(e, db, 0, BF, "Loot, the Pathfinder")
	Play.lands(e, db, 0, "Forest", 2)
	e.state.players[0].mana.add_cost(ManaCost.parse("{G}{G}"))
	assert_true(_mana(e, loot).ok)
	loot.tapped = false
	assert_true(not _mana(e, loot).ok, "only once")


func test_mana_for_what_was_sacrificed() -> void:
	var e = Play.new_game(db)
	e.interactive_seats = [0]
	Play.lands(e, db, 0, "Mountain", 5)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Mana Seism")).ok)
	var left := [2]
	Play.resolve(e, func(d):
		if left[0] == 0 or d.candidates.is_empty():
			return false
		left[0] -= 1
		return d.candidates[1])
	assert_eq(_count(e, 0, "Mountain"), 3)
	assert_eq(e.state.players[0].mana.total(), 2, "one for each land sacrificed, not for each land left")
