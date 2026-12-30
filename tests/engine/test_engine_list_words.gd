@tool
extends McpTestSuite

## Sentences that list several things to do ("A, B, then C"), cards shuffled away or put in from the hand or graveyard, counters on what was
## just made or exiled, and what a spell just cast gains.

const Play := preload("res://tests/engine/catalog_play.gd")
const CARDS := ["Faithful Mending", "See Beyond", "Credit Voucher", "Sway of the Stars", "Bloodlord of Vaasgoth", "Gelatinous Genesis", "Devastating Summons",
	"Assemble the Entmoot", "Runadi, Behemoth Caller", "Astral Drift", "Dread Tiller", "Swift Warkite", "Mind Drain", "Treasure Map",
	"Storm King's Thunder"]
const BODIES := ["Grizzly Bears", "Serra Angel", "Hill Giant", "Memnite", "Island", "Forest", "Swamp", "Mountain", "Plains", "Lightning Bolt",
	"Obzedat, Ghost Council", "Evelyn, the Covetous", "Vampire Nighthawk", "Angel's Mercy", "Craw Wurm", "Shock"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const YARD := EngineEnums.ZoneId.GRAVEYARD
const LIB := EngineEnums.ZoneId.LIBRARY
const EXILE := EngineEnums.ZoneId.EXILE

var db


func suite_name() -> String:
	return "engine_list_words"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _made(e) -> Array:
	return e.state.objects.values().filter(func(o) -> bool: return o.is_token and o.zone == BF)


func _size(e, zone: int, pid: int) -> int:
	return e.state.zones.get_zone(zone, pid).object_ids.size()


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(Array(db.unread_lines(db.definition_for(n))), [], n)


func test_faithful_mending_does_all_three() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 1)
	Play.lands(e, db, 0, "Plains", 1)
	Play.put(e, db, 0, HAND, "Hill Giant")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Faithful Mending")).ok)
	var before := _size(e, HAND, 0)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 42)
	assert_eq(_size(e, HAND, 0), before, "two in, two out")
	assert_eq(_size(e, YARD, 0), 3, "two cards and the spell")


func test_mind_drain_hits_one_and_heals_the_other() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 3)
	for i in 3:
		Play.put(e, db, 1, HAND, "Hill Giant")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Mind Drain"), [TargetingManager.PLAYER_ID_BASE + 1]).ok)
	var hand := _size(e, HAND, 1)
	Play.resolve(e)
	assert_eq(_size(e, HAND, 1), hand - 2)
	assert_eq(_size(e, YARD, 1), 3)
	assert_eq(Play.life(e, 1), 39)
	assert_eq(Play.life(e, 0), 41)


func test_see_beyond_shuffles_one_back() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 2)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "See Beyond")).ok)
	var hand := _size(e, HAND, 0)
	var lib := _size(e, LIB, 0)
	Play.resolve(e)
	assert_eq(_size(e, HAND, 0), hand + 1)
	assert_eq(_size(e, LIB, 0), lib - 1)


func test_sway_of_the_stars_starts_over() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 10)
	Play.put(e, db, 1, BF, "Serra Angel")
	Play.put(e, db, 1, YARD, "Hill Giant")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Sway of the Stars")).ok)
	Play.resolve(e)
	for pid in 2:
		assert_eq(Play.life(e, pid), 7)
		assert_eq(_size(e, HAND, pid), 7)
	assert_true(Play.on_battlefield(e, 1, "Serra Angel") == null)
	assert_eq(Play.count_in(e, YARD, 1, "Hill Giant"), 0)


func test_x_tokens_of_size_x() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 7)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Gelatinous Genesis"), [], {"x": 3}).ok)
	Play.resolve(e)
	var made := _made(e)
	assert_eq(made.size(), 3)
	for t in made:
		assert_eq(e.power_of(t), 3)


func test_two_elementals_not_one() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 4)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Devastating Summons"), [], {"x": 3}).ok)
	Play.resolve(e)
	var made := _made(e)
	assert_eq(made.size(), 2)
	for t in made:
		assert_eq(e.toughness_of(t), 3)


func test_entmoot_treefolk_have_reach() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 4)
	var moot = Play.put(e, db, 0, BF, "Assemble the Entmoot")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Angel's Mercy")).ok)
	Play.resolve(e)
	assert_true(Play.activate(e, 0, moot, Play.ability(moot, "ACTIVATED", 0)).ok)
	Play.resolve(e)
	var made := _made(e)
	assert_eq(made.size(), 3)
	for t in made:
		assert_eq(e.power_of(t), 7, "seven life gained")
		assert_true(t.tapped)
		assert_true(e.has_keyword(t, "Reach"))


func test_runadi_gives_haste_from_three_counters_on() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Runadi, Behemoth Caller")
	var bears = Play.put(e, db, 0, BF, "Grizzly Bears")
	bears.counters["+1/+1"] = 2
	assert_false(e.has_keyword(bears, "Haste"))
	bears.counters["+1/+1"] = 3
	assert_true(e.has_keyword(bears, "Haste"))


func test_evelyn_marks_what_she_exiles() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Evelyn, the Covetous")
	Play.resolve(e)
	for pid in 2:
		var gone: Array = e.state.zones.get_zone(EXILE, pid).object_ids
		assert_eq(gone.size(), 1)
		assert_eq(int((e.state.objects[gone[0]] as GameObject).counters.get("collection", 0)), 1)


func test_the_vampire_spell_gains_bloodthirst() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 3)
	Play.lands(e, db, 0, "Mountain", 1)
	var lord = Play.put(e, db, 0, BF, "Bloodlord of Vaasgoth")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [TargetingManager.PLAYER_ID_BASE + 1]).ok)
	Play.resolve(e)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Vampire Nighthawk")).ok)
	Play.resolve(e)
	var hawk = Play.on_battlefield(e, 0, "Vampire Nighthawk")
	assert_true(hawk != null)
	assert_eq(int(hawk.counters.get("+1/+1", 0)), 3)
	assert_eq(int(lord.counters.get("+1/+1", 0)), 0)


func test_obzedat_comes_back_with_haste() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Obzedat, Ghost Council")
	Play.resolve(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Obzedat, Ghost Council") == null)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.to_step(e, EngineEnums.Step.DRAW)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	var back = Play.on_battlefield(e, 0, "Obzedat, Ghost Council")
	assert_true(back != null, "back at your next upkeep")
	assert_true(back != null and e.has_keyword(back, "Haste"))


func test_swift_warkite_lends_a_creature() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, YARD, "Grizzly Bears")
	Play.put(e, db, 0, YARD, "Craw Wurm")
	Play.put(e, db, 0, BF, "Swift Warkite")
	Play.resolve(e)
	var bears = Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(bears != null, "the only one cheap enough")
	assert_true(bears != null and e.has_keyword(bears, "Haste"))
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") == null)
	assert_eq(Play.count_in(e, HAND, 0, "Grizzly Bears"), 1)


func test_treasure_map_turns_over() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 1)
	var map = Play.put(e, db, 0, BF, "Treasure Map")
	map.counters["landmark"] = 2
	assert_true(Play.activate(e, 0, map, Play.ability(map, "ACTIVATED", 0)).ok)
	Play.resolve(e)
	assert_eq(int(map.counters.get("landmark", 0)), 0)
	assert_eq((map.definition as CardDefinition).name, "Treasure Cove")
	assert_eq(_made(e).size(), 3)


func test_storm_kings_thunder_copies_x_times() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 6)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Storm King's Thunder"), [], {"x": 2}).ok)
	Play.resolve(e)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [TargetingManager.PLAYER_ID_BASE + 1]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 34, "the spell and two copies")
