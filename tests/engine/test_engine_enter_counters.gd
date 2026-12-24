@tool
extends McpTestSuite

## Permanents that enter with counters (CR 614.1c, 122.6), and what happens as counters or permanents run out (CR 603.8), on real cards.

const Play := preload("res://tests/engine/catalog_play.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND

const CARDS := ["Metallic Mimic", "Tayam, Luminous Enigma", "Wildgrowth Archaic", "Thing in the Ice", "Tumble Magnet", "Zameck Guildmage", "Realm Seekers",
	"Banner of Kinship", "Vigor Mortis", "Ulasht, the Hate Seed", "Vampire Socialite", "Emperor Crocodile", "Endangered Armodon", "Lurking Jackals",
	"Claim the Kingdom", "Ronom Serpent", "Veiled Crocodile", "Shield Sphere", "Orcish Mine", "Clockwork Beast", "Blood Spatter Analysis",
	"Kappa Cannoneer", "Jugan, the Rising Star"]
const BODIES := ["Grizzly Bears", "Serra Angel", "Raging Goblin", "Hill Giant", "Llanowar Elves", "Bottle Gnomes", "Dark Ritual", "Vampire Nighthawk",
	"Forest", "Plains", "Swamp", "Mountain", "Island", "Snow-Covered Island"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_enter_counters"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _cast(e: RulesEngine, name: String, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> GameObject:
	var done := Play.cast(e, 0, Play.put(e, db, 0, HAND, name), targets, extra)
	assert_true(done.ok, "%s: %s" % [name, done.error])
	Play.resolve(e, answer)
	return Play.on_battlefield(e, 0, name)


func _lose(e: RulesEngine, pid: int, n: int) -> void:
	e.state.players[pid].life -= n
	e.state.players[pid].life_lost_this_turn += n


func _pick(word: String) -> Callable:
	return func(d: PlayerDecision) -> Variant: return word if d.candidates.has(word) else null


func test_all_read() -> void:
	for n in CARDS:
		var def := db.definition_for(n)
		assert_true(def != null, n)
		assert_eq(db.unread_lines(def), [], n)


func test_printed_counters_come_once() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 9)
	assert_eq(int(_cast(e, "Thing in the Ice").counters.get("ice", 0)), 4)
	assert_eq(int(_cast(e, "Tumble Magnet").counters.get("charge", 0)), 3)


func test_mimic_helps_only_its_type() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	Play.lands(e, db, 0, "Forest", 5)
	Play.lands(e, db, 0, "Mountain", 2)
	var mimic := _cast(e, "Metallic Mimic", [], {}, _pick("Goblin"))
	assert_eq(int(mimic.counters.get("+1/+1", 0)), 0, "each other creature")
	assert_eq(e.power_of(_cast(e, "Raging Goblin")), 2)
	assert_eq(e.power_of(_cast(e, "Grizzly Bears")), 2)


func test_tayam_gives_a_vigilance_counter() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 2)
	Play.put(e, db, 0, BF, "Tayam, Luminous Enigma")
	var bear := _cast(e, "Grizzly Bears")
	assert_eq(int(bear.counters.get("vigilance", 0)), 1)
	assert_true(e.has_keyword(bear, "Vigilance"))


func test_archaic_counts_the_colors_of_the_next_spell() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Wildgrowth Archaic").counters["+1/+1"] = 1
	Play.lands(e, db, 0, "Forest", 1)
	Play.lands(e, db, 0, "Mountain", 1)
	assert_eq(e.power_of(_cast(e, "Grizzly Bears")), 4, "green and red mana")


func test_guildmage_lasts_this_turn() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 5)
	Play.lands(e, db, 0, "Island", 1)
	var mage := Play.put(e, db, 0, BF, "Zameck Guildmage")
	var done := Play.activate(e, 0, mage, Play.ability(mage))
	assert_true(done.ok, done.error)
	Play.resolve(e)
	assert_eq(e.power_of(_cast(e, "Grizzly Bears")), 3)
	assert_eq(int(mage.counters.get("+1/+1", 0)), 0, "already there")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(e.power_of(Play.put(e, db, 0, BF, "Grizzly Bears")), 2)


func test_counts_as_it_enters() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 6)
	for _i in 3:
		Play.put(e, db, 1, HAND, "Dark Ritual")
	Play.put(e, db, 0, HAND, "Dark Ritual")
	assert_eq(e.power_of(_cast(e, "Realm Seekers")), 4, "it has left the hand")
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 3)
	Play.lands(e, db, 0, "Mountain", 3)
	Play.put(e, db, 0, BF, "Raging Goblin")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Llanowar Elves")
	Play.put(e, db, 1, BF, "Llanowar Elves")
	assert_eq(e.power_of(_cast(e, "Ulasht, the Hate Seed")), 3)


func test_banner_counts_the_chosen_type() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	Play.lands(e, db, 0, "Forest", 5)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Raging Goblin")
	var banner := _cast(e, "Banner of Kinship", [], {}, _pick("Bear"))
	assert_eq(int(banner.counters.get("fellowship", 0)), 2)
	assert_eq(e.power_of(bear), 4)


func test_vigor_mortis_looks_at_the_mana() -> void:
	for land in ["Swamp", "Forest"]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Swamp", 3)
		Play.lands(e, db, 0, land, 1)
		var bear := Play.put(e, db, 0, GY, "Grizzly Bears")
		_cast(e, "Vigor Mortis", [bear.object_id])
		assert_eq(e.power_of(Play.on_battlefield(e, 0, "Grizzly Bears")), 3 if land == "Forest" else 2, land)


func test_socialite_waits_for_lost_life() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 6)
	Play.put(e, db, 0, BF, "Vampire Socialite")
	assert_eq(e.power_of(_cast(e, "Vampire Nighthawk")), 2)
	_lose(e, 1, 1)
	var both := 0
	_cast(e, "Vampire Nighthawk")
	for oid in e.state.zones.get_zone(BF).object_ids:
		both += int((e.state.objects[oid] as GameObject).counters.get("+1/+1", 0))
	assert_eq(both, 1)


func test_alone_or_in_bad_company() -> void:
	var e := Play.new_game(db)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Emperor Crocodile")
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Emperor Crocodile"), 1)
	e.state.zones.move(bear.object_id, GY, 0)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 0, "Emperor Crocodile"), 1)
	Play.put(e, db, 0, BF, "Endangered Armodon")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Endangered Armodon"), 1, "the opponent's bear doesn't count")
	Play.lands(e, db, 0, "Forest", 2)
	_cast(e, "Grizzly Bears")
	assert_eq(Play.count_in(e, GY, 0, "Endangered Armodon"), 1)


func test_ronom_serpent_needs_snow() -> void:
	var e := Play.new_game(db)
	var land := Play.put(e, db, 0, BF, "Snow-Covered Island")
	Play.put(e, db, 0, BF, "Ronom Serpent")
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Ronom Serpent"), 1)
	e.state.zones.move(land.object_id, GY, 0)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 0, "Ronom Serpent"), 1)


func test_enchantments_that_wake_up() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, HAND, "Island")
	Play.put(e, db, 1, HAND, "Island")
	var jackals := Play.put(e, db, 0, BF, "Lurking Jackals")
	var croc := Play.put(e, db, 0, BF, "Veiled Crocodile")
	Play.resolve(e)
	assert_false(e.is_creature_now(jackals))
	assert_false(e.is_creature_now(croc))
	_lose(e, 1, 30)
	e.sba.check(e)
	Play.resolve(e)
	assert_true(e.is_creature_now(jackals))
	assert_eq(e.power_of(jackals), 3)
	e.state.zones.move(e.state.zones.get_zone(HAND, 1).object_ids[0], GY, 1)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq(e.power_of(croc), 4)


func test_claim_the_kingdom_pays_off_with_its_fourth_counter() -> void:
	var e := Play.new_game(db)
	var plan := Play.put(e, db, 0, BF, "Claim the Kingdom")
	plan.counters["plan"] = 2
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	for i in 2:
		e.state.land_played[0] = false
		var land := Play.put(e, db, 0, HAND, "Forest")
		assert_true(e.submit(Play.Fixtures.play_land(0, land.object_id)).ok)
		Play.resolve(e)
		assert_eq(Play.count_in(e, BF, 0, "Claim the Kingdom"), 1 - i)
	assert_eq(int(bear.counters.get("+1/+1", 0)), 2)
	assert_true(e.has_keyword(bear, "Indestructible"))


func test_orcish_mine_blows_up() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	var land := Play.put(e, db, 1, BF, "Forest")
	var mine := _cast(e, "Orcish Mine", [land.object_id])
	assert_eq(int(mine.counters.get("ore", 0)), 3)
	mine.counters["ore"] = 1
	land.tapped = true
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 1, "Forest"), 1)
	assert_eq(Play.life(e, 1), 38)
	assert_eq(Play.count_in(e, GY, 0, "Orcish Mine"), 1)


func test_odd_counters_in_combat() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 6)
	var beast := _cast(e, "Clockwork Beast")
	assert_eq(e.power_of(beast), 7)
	beast.summoned_this_turn = false
	var ball := Play.put(e, db, 1, BF, "Shield Sphere")
	assert_eq(Play.combat(e, [beast], {beast: ball}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	Play.resolve(e)
	assert_eq(e.toughness_of(ball), 5)
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(e.power_of(beast), 6)
	assert_eq(Play.count_in(e, GY, 1, "Shield Sphere"), 1)


func test_analysis_returns_a_creature_only_when_sacrificed() -> void:
	for start in [1, 4]:
		var e := Play.new_game(db)
		Play.put(e, db, 0, BF, "Blood Spatter Analysis").counters["bloodstain"] = start
		var gob := Play.put(e, db, 0, BF, "Raging Goblin")
		e.destroy_permanent(gob)
		Play.resolve(e)
		assert_eq(Play.count_in(e, BF, 0, "Blood Spatter Analysis"), 1 if start == 1 else 0)
		assert_eq(Play.count_in(e, HAND, 0, "Raging Goblin"), 0 if start == 1 else 1, "started with %d" % start)


func test_cannoneer_itself_cant_be_blocked() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	var turtle := Play.put(e, db, 0, BF, "Kappa Cannoneer")
	var gnomes := _cast(e, "Bottle Gnomes")
	assert_eq(e.power_of(turtle), 6, "for itself and the Gnomes")
	assert_true(e.has_keyword(turtle, "Unblockable"))
	assert_false(e.has_keyword(gnomes, "Unblockable"))


func test_jugan_may_be_declined() -> void:
	for yes in [false, true]:
		var e := Play.new_game(db)
		e.interactive_seats = [0]
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		e.destroy_permanent(Play.put(e, db, 0, BF, "Jugan, the Rising Star"))
		Play.resolve(e, func(d: PlayerDecision) -> Variant:
			if d.kind == &"OPTIONAL_YES_NO":
				return null if yes else false
			return bear.object_id if d.candidates.has(bear.object_id) else null)
		assert_eq(int(bear.counters.get("+1/+1", 0)), 5 if yes else 0, "said %s" % yes)
