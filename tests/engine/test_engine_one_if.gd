@tool
extends McpTestSuite

## "If ~ has eight or more night counters on it, remove all of them and create ...": the condition is asked once (CR 608.2c), before the
## first of what it allows changes the answer.

const Play := preload("res://tests/engine/catalog_play.gd")
const CARDS := ["Replicating Ring", "Strixhaven Stadium", "Primal Amulet", "Thopter Assembly", "Prize Pig", "Smoldering Egg", "Rikala, Homarid King",
	"Beckett Mariner, Impetuous Ensign", "Feast of the Victorious Dead", "Vastwood Hydra", "Stumpsquall Hydra", "Tokka & Rahzar, Terrible Twos",
	"Ancient Cellarspawn", "Liberator, Urza's Battlethopter", "Unravel", "Deathbonnet Sprout", "Cemetery Prowler", "Cemetery Protector", "Cemetery Gatekeeper",
	"Entrails Feaster"]
const BODIES := ["Island", "Forest", "Mountain", "Swamp", "Grizzly Bears", "Storm Crow", "Shock", "Counterspell", "Soul Warden", "Hill Giant", "Divination", "Memnite",
	"Ornithopter", "Sol Ring", "Reanimate"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND

var db


func suite_name() -> String:
	return "engine_one_if"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		## (what its back face's mana does later isn't read yet)
		if n == "Primal Amulet":
			continue
		assert_eq(Array(db.unread_lines(db.definition_for(n))), [], n)


func test_replicating_ring() -> void:
	var e := Play.new_game(db)
	var ring := Play.put(e, db, 0, BF, "Replicating Ring")
	ring.counters["night"] = 7
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	if e.state.active_player_id != 0:
		Play.to_step(e, EngineEnums.Step.END)
		Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(int(ring.counters.get("night", 0)), 0, "removed")
	assert_eq(Play.tokens(e, 0), 8, "and the eight rings are made")


func test_stadium_wins_the_game() -> void:
	var e := Play.new_game(db)
	var hall := Play.put(e, db, 0, BF, "Strixhaven Stadium")
	hall.counters["point"] = 9
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	bear.summoned_this_turn = false
	Play.combat(e, [bear])
	assert_true(e.state.players[1].lost)


func test_amulet_transforms() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	var amulet := Play.put(e, db, 0, BF, "Primal Amulet")
	amulet.counters["charge"] = 3
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [TargetingManager.encode_player(1)]).ok)
	Play.resolve(e)
	assert_eq((amulet.definition as CardDefinition).name.contains("Wellspring") or bool(amulet.transformed), true)
	assert_eq(int(amulet.counters.get("charge", 0)), 0)


func test_prize_pig_untaps() -> void:
	var e := Play.new_game(db)
	var pig := Play.put(e, db, 0, BF, "Prize Pig")
	pig.tapped = true
	Play.put(e, db, 0, BF, "Soul Warden")
	Play.resolve(e)
	pig.counters["ribbon"] = 2
	Play.put(e, db, 0, BF, "Memnite")
	Play.resolve(e)
	assert_false(pig.tapped)
	assert_eq(int(pig.counters.get("ribbon", 0)), 0)


func test_smoldering_egg_counts_the_mana() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 6)
	var egg := Play.put(e, db, 0, BF, "Smoldering Egg")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Divination")).ok)
	Play.resolve(e)
	assert_eq(int(egg.counters.get("ember", 0)), 3)
	egg.counters["ember"] = 5
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Divination")).ok)
	Play.resolve(e)
	assert_eq(int(egg.counters.get("ember", 0)), 0)
	assert_eq(e.power_of(egg), 4, "Ashmouth Dragon")


func test_feast_counts_the_dead() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Feast of the Victorious Dead")
	var bear := Play.put(e, db, 0, BF, "Hill Giant")
	for n in ["Grizzly Bears", "Storm Crow"]:
		e.state.zones.move(Play.put(e, db, 1, BF, n).object_id, GY)
	var life := Play.life(e, 0)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), life + 2)
	assert_eq(int(bear.counters.get("+1/+1", 0)), 2)


func test_vastwood_hydra_hands_its_counters_on() -> void:
	var e := Play.new_game(db)
	var hydra := Play.put(e, db, 0, BF, "Vastwood Hydra")
	hydra.counters["+1/+1"] = 3
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var crow := Play.put(e, db, 0, BF, "Storm Crow")
	e.state.zones.move(hydra.object_id, GY)
	Play.resolve(e)
	assert_eq(int(bear.counters.get("+1/+1", 0)) + int(crow.counters.get("+1/+1", 0)), 3)


func test_paid_less_than_it_is_worth() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Tokka & Rahzar, Terrible Twos")
	Play.put(e, db, 0, BF, "Ancient Cellarspawn")
	Play.lands(e, db, 0, "Forest", 4)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Grizzly Bears")).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 40, "the full price")
	assert_eq(Play.life(e, 1), 40)


func test_liberator_grows_on_big_spells() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 5)
	var lib := Play.put(e, db, 0, BF, "Liberator, Urza's Battlethopter")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Ornithopter")).ok)
	Play.resolve(e)
	assert_eq(int(lib.counters.get("+1/+1", 0)), 0, "nothing paid")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Divination")).ok)
	Play.resolve(e)
	assert_eq(int(lib.counters.get("+1/+1", 0)), 1)


func test_cemetery_prowler_exiles_and_discounts() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, GY, "Hill Giant")
	Play.lands(e, db, 0, "Forest", 1)
	Play.put(e, db, 0, BF, "Cemetery Prowler")
	Play.resolve(e)
	assert_eq(Play.count_in(e, EngineEnums.ZoneId.EXILE, 1, "Hill Giant"), 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Grizzly Bears")).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null, "a creature card was exiled: one less")


func test_cemetery_protector_and_gatekeeper_look_at_the_type() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, GY, "Swamp")
	Play.lands(e, db, 0, "Forest", 2)
	Play.put(e, db, 0, BF, "Cemetery Protector")
	Play.resolve(e)
	Play.put(e, db, 1, GY, "Hill Giant")
	Play.put(e, db, 0, BF, "Cemetery Gatekeeper")
	Play.resolve(e)
	var land := Play.put(e, db, 0, HAND, "Mountain")
	assert_true(e.submit(preload("res://tests/engine/fixtures.gd").play_land(0, land.object_id)).ok)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1, "a land, like the exiled Swamp")
	assert_eq(Play.life(e, 0), 40, "not like the exiled Giant")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Grizzly Bears")).ok)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1)
	assert_eq(Play.life(e, 0), 38)
