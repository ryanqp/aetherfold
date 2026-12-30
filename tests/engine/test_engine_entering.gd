@tool
extends McpTestSuite

## How a permanent arrives: "~ enters tapped" said about the card itself and not about a token or in a reminder, together with counters, a
## color, or "doesn't untap", "when ~ enters untapped", and counters that depend on X (CR 614.1c, 614.12), with real cards.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const GY := EngineEnums.ZoneId.GRAVEYARD
const LIB := EngineEnums.ZoneId.LIBRARY

const CARDS := ["Ghired, Conclave Exile", "Kari Zev, Skyship Raider", "Leonardo, Big Brother", "Tiller Engine", "Thriving Bluff", "Uncharted Haven", "Mystic Sanctuary",
	"Dwarven Mine", "Sphere of the Suns", "Noble's Purse", "Steel Dromedary", "Eddymurk Crab", "Slumbering Trudge", "Grimgrin, Corpse-Born", "Vivid Creek",
	"Forgotten Cave", "Amulet of Vigor", "Evolving Wilds"]
const BODIES := ["Island", "Mountain", "Forest", "Swamp", "Plains", "Shock", "Grizzly Bears"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_entering"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


func test_who_enters_tapped() -> void:
	## the card itself, never what it makes, what others do or what a reminder says
	for n in ["Ghired, Conclave Exile", "Kari Zev, Skyship Raider", "Leonardo, Big Brother", "Tiller Engine", "Eddymurk Crab", "Mystic Sanctuary", "Dwarven Mine",
			"Slumbering Trudge", "Amulet of Vigor", "Evolving Wilds", "Grizzly Bears"]:
		assert_false(db.definition_for(n).enters_tapped(), n)
	for n in ["Thriving Bluff", "Uncharted Haven", "Sphere of the Suns", "Noble's Purse", "Steel Dromedary", "Grimgrin, Corpse-Born", "Vivid Creek", "Forgotten Cave"]:
		assert_true(db.definition_for(n).enters_tapped(), n)


func _cast(e: RulesEngine, card_name: String, extra: Dictionary = {}) -> GameObject:
	var had := (e.state.zones.get_zone(BF) as Zone).object_ids.duplicate()
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, card_name), [], extra)
	assert_true(r.ok and e.state.mode != EngineEnums.EngineMode.PAYING_COSTS, "%s: %s" % [card_name, r.error])
	Play.resolve(e)
	for oid in (e.state.zones.get_zone(BF) as Zone).object_ids:
		if not had.has(oid) and not (e.state.objects[oid] as GameObject).is_token:
			return e.state.objects[oid]
	return null


func _rich() -> RulesEngine:
	var e := Play.new_game(db)
	for l in ["Island", "Mountain", "Forest", "Swamp", "Plains"]:
		Play.lands(e, db, 0, l, 3)
	Play.resolve(e)
	return e


func test_attackers_arrive_ready() -> void:
	var e := _rich()
	assert_false(_cast(e, "Kari Zev, Skyship Raider").tapped)
	assert_false(_cast(e, "Leonardo, Big Brother").tapped, "cast normally, not with sneak")


func test_counters_and_tapped() -> void:
	var e := _rich()
	var sphere := _cast(e, "Sphere of the Suns")
	assert_true(sphere.tapped)
	assert_eq(int(sphere.counters.get("charge", 0)), 3)
	var purse := _cast(e, "Noble's Purse")
	assert_true(purse.tapped)
	assert_eq(int(purse.counters.get("coin", 0)), 3)
	var camel := _cast(e, "Steel Dromedary")
	assert_true(camel.tapped)
	assert_eq(int(camel.counters.get("+1/+1", 0)), 2)


func test_counters_from_x() -> void:
	for x in [0, 2, 3, 4]:
		var e := _rich()
		var plant := _cast(e, "Slumbering Trudge", {"x": x})
		assert_eq(int(plant.counters.get("stun", 0)), maxi(0, 3 - x), "X = %d" % x)
		assert_eq(plant.tapped, x <= 2)


func test_tapped_only_on_the_others_turn() -> void:
	var e := _rich()
	assert_false(_cast(e, "Eddymurk Crab").tapped, "your own turn")
	e = _rich()
	e.state.active_player_id = 1
	e.priority.give(e.state, 0)
	assert_true(_cast(e, "Eddymurk Crab").tapped, "flashed in on the other turn")


func test_enters_untapped_trigger() -> void:
	for n in [2, 3]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Mountain", n)
		Play.resolve(e)
		var mine := Play.put(e, db, 0, HAND, "Dwarven Mine")
		e.submit(Fixtures.play_land(0, mine.object_id))
		Play.resolve(e)
		assert_eq(Play.on_battlefield(e, 0, "Dwarven Mine").tapped, n < 3, "%d other Mountains" % n)
		assert_eq(Play.tokens(e, 0), 1 if n >= 3 else 0)


func test_a_color_as_it_enters() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	var bluff := Play.put(e, db, 0, HAND, "Thriving Bluff")
	e.submit(Fixtures.play_land(0, bluff.object_id))
	var red := [true]
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		red[0] = d.candidates.has("R")
		return "U" if d.candidates.has("U") else null)
	bluff = Play.on_battlefield(e, 0, "Thriving Bluff")
	assert_true(bluff.tapped)
	assert_false(red[0], "a color other than red")
	assert_eq(bluff.chosen_color, "U")


func test_stays_tapped() -> void:
	var e := _rich()
	var grim := _cast(e, "Grimgrin, Corpse-Born")
	assert_true(grim.tapped)
	for _i in 2:
		Play.to_step(e, EngineEnums.Step.END)
		Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(e.state.active_player_id, 0)
	assert_true(grim.tapped, "doesn't untap during your untap step")
