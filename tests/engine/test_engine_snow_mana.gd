@tool
extends McpTestSuite

## {S} (CR 107.4h): one mana of any type, but only from a snow source.

const Play := preload("res://tests/engine/catalog_play.gd")
const CARDS := ["Icehide Golem", "Frost Augur", "Boreal Centaur", "Rimebound Dead", "Graven Lore", "Tundra Fumarole", "Berg Strider", "Blessing of Frost",
	"Ascendant Spirit", "Venerable Warsinger"]
const BODIES := ["Blood on the Snow", "Snow-Covered Island", "Snow-Covered Forest", "Snow-Covered Mountain", "Island", "Forest", "Mountain", "Swamp", "Command Tower", "Grizzly Bears", "Storm Crow",
	"Wall of Air"]

var db


func suite_name() -> String:
	return "engine_snow_mana"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(Array(db.unread_lines(db.definition_for(n))), [], n)


func test_snow_needs_a_snow_source() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 3)
	var golem = Play.put(e, db, 0, EngineEnums.ZoneId.HAND, "Icehide Golem")
	assert_false(e.can_afford(0, ManaCost.parse("{S}")), "Islands aren't snow")
	assert_true(e.can_afford(0, ManaCost.parse("{3}")))
	Play.lands(e, db, 0, "Snow-Covered Island", 1)
	assert_true(e.can_afford(0, ManaCost.parse("{S}")))
	assert_true(e.can_afford(0, ManaCost.parse("{U}{S}")))
	assert_false(e.can_afford(0, ManaCost.parse("{S}{S}")))
	assert_true(Play.cast(e, 0, golem).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Icehide Golem") != null)
	assert_true(Play.on_battlefield(e, 0, "Snow-Covered Island").tapped, "the snow land paid")


func test_the_snow_land_is_kept_for_the_snow_symbol() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Snow-Covered Forest", 1)
	Play.lands(e, db, 0, "Command Tower", 1)
	Play.lands(e, db, 0, "Forest", 1)
	assert_true(e.can_afford(0, ManaCost.parse("{G}{S}")))
	assert_true(e.pay_now(0, ManaCost.parse("{G}{S}")))
	assert_true(Play.on_battlefield(e, 0, "Snow-Covered Forest").tapped)
	assert_false(Play.on_battlefield(e, 0, "Command Tower").tapped)


func test_floating_snow_mana() -> void:
	var pool := ManaPool.new()
	pool.add_cost(ManaCost.parse("{U}{U}"), true)
	pool.add_cost(ManaCost.parse("{U}"))
	assert_true(pool.can_pay(ManaCost.parse("{U}{S}{S}")))
	assert_false(pool.can_pay(ManaCost.parse("{S}{S}{S}")))
	assert_true(pool.pay(ManaCost.parse("{U}")), "the ordinary blue mana goes first")
	assert_true(pool.can_pay(ManaCost.parse("{S}{S}")))
	assert_true(pool.pay(ManaCost.parse("{1}")))
	assert_false(pool.can_pay(ManaCost.parse("{S}{S}")))
	assert_true(pool.pay(ManaCost.parse("{S}")))
	assert_eq(pool.total(), 0)
	assert_eq(int(pool.spent_snow.get("U", 0)), 2)


func test_restricted_mana_is_not_snow() -> void:
	var pool := ManaPool.new()
	pool.spend_ok = func(_e: Dictionary) -> bool: return true
	pool.add_restricted(ManaCost.parse("{U}{U}"), {"any": true}, 1)
	pool.add_cost(ManaCost.parse("{U}"), true)
	assert_true(pool.can_pay(ManaCost.parse("{U}{U}{S}")))
	assert_false(pool.can_pay(ManaCost.parse("{S}{S}")))
	assert_true(pool.pay(ManaCost.parse("{1}{U}")))
	assert_true(pool.pay(ManaCost.parse("{S}")), "the snow mana was left for last")


func test_graven_lore_counts_the_snow() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 4)
	Play.lands(e, db, 0, "Snow-Covered Island", 3)
	var lore = Play.put(e, db, 0, EngineEnums.ZoneId.HAND, "Graven Lore")
	var hand: int = Play.hand(e, 0)
	var seen: Array = []
	e.interactive_seats = [0]
	assert_true(Play.cast(e, 0, lore).ok)
	Play.resolve(e, func(d: PlayerDecision) -> bool:
		if str(d.prompt).begins_with("Scry"):
			seen.append(str(d.prompt))
		return false)
	assert_eq(Play.hand(e, 0), hand + 2, "drew three, cast one")
	assert_eq(seen.size(), 3, "scry 3: all three snow lands were used; asked %s" % [seen])


func test_tundra_fumarole_gives_mana_for_the_snow() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	Play.lands(e, db, 0, "Snow-Covered Mountain", 2)
	var wall = Play.put(e, db, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var fum = Play.put(e, db, 0, EngineEnums.ZoneId.HAND, "Tundra Fumarole")
	assert_true(Play.cast(e, 0, fum, [wall.object_id]).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, EngineEnums.ZoneId.GRAVEYARD, 1, "Grizzly Bears"), 1)
	assert_eq((e.mana.pool(0) as ManaPool).colorless, 2)


func test_berg_strider_freezes_only_with_snow() -> void:
	for cold in [true, false]:
		var e = Play.new_game(db)
		Play.lands(e, db, 0, "Snow-Covered Island" if cold else "Island", 5)
		var bear = Play.put(e, db, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
		var giant = Play.put(e, db, 0, EngineEnums.ZoneId.HAND, "Berg Strider")
		assert_true(Play.cast(e, 0, giant).ok)
		Play.resolve(e)
		bear = e.state.objects[bear.object_id]
		assert_true(bear.tapped)
		assert_eq(bear.marks.has("frozen"), cold, "snow: %s" % cold)


func test_ascendant_spirit_grows_up() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Snow-Covered Island", 9)
	var sp = Play.put(e, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Ascendant Spirit")
	for i in 3:
		assert_true(Play.activate(e, 0, sp, Play.ability(sp, "ACTIVATED", i)).ok, "step %d" % i)
		Play.resolve(e)
	assert_eq(e.power_of(sp), 6)
	assert_eq(e.toughness_of(sp), 6)
	assert_true(e.has_keyword(sp, "Flying"))


func test_warsinger_returns_by_its_damage() -> void:
	var e = Play.new_game(db)
	var war = Play.put(e, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Venerable Warsinger")
	Play.put(e, db, 0, EngineEnums.ZoneId.GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 0, EngineEnums.ZoneId.GRAVEYARD, "Wall of Air")
	war.summoned_this_turn = false
	assert_eq(Play.combat(e, [war], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null or Play.on_battlefield(e, 0, "Wall of Air") != null, "mana value 2 or 3 with 3 damage")
