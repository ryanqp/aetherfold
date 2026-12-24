@tool
extends McpTestSuite

## Rules that hold only sometimes ("as long as ...", "if you cast it from your hand", "unless their controller pays ..."), the combat rules of
## real cards, and cards that go somewhere else than the graveyard (IfWords, CombatWords, RuleWords, InsteadWords).

const Play := preload("res://tests/engine/catalog_play.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE

const CARDS := ["Rest in Peace", "Leyline of the Void", "Authority of the Consuls", "Thalia, Heretic Cathar", "Archelos, Lagoon Mystic", "Worship", "Phyrexian Unlife",
	"Leyline of Anticipation", "Quick Sliver", "Propaganda", "Sphere of Safety", "Norn's Annex", "Brainwash", "Scarred Puma", "Orcish Conscripts", "Dearly Departed",
	"Riftstone Portal", "Odric, Lunarch Marshal", "Cairn Wanderer", "Gift of the Deity", "Noble Quarry", "Frostwielder", "Lava Coil", "Goblin Mutant", "Challenger Troll",
	"Dawn Elemental", "Phyrexian Marauder", "Skymarcher Aspirant", "Phage the Untouchable", "Denethor, Ruling Steward", "Rumor Gatherer", "Wheel of Sun and Moon",
	"Seton's Desire", "Tannuk, Memorial Ensign"]
const BODIES := ["Grizzly Bears", "Serra Angel", "Raging Goblin", "Hill Giant", "Llanowar Elves", "Memnite", "Ornithopter", "Elite Vanguard", "Murder", "Lightning Bolt",
	"Divination", "Metallic Sliver", "Typhoid Rats", "Forest", "Plains", "Swamp", "Mountain", "Island", "Wasteland", "Raise Dead"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_if_rules"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _cast(e: RulesEngine, name: String, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> GameObject:
	var done := Play.cast(e, 0, Play.put(e, db, 0, HAND, name), targets, extra)
	assert_true(done.ok, "%s: %s" % [name, done.error])
	Play.resolve(e, answer)
	return Play.on_battlefield(e, 0, name)


func _ready(e: RulesEngine, pid: int, name: String) -> GameObject:
	var o := Play.put(e, db, pid, BF, name)
	o.summoned_this_turn = false
	return o


func test_all_read() -> void:
	for n in CARDS:
		var def := db.definition_for(n)
		assert_true(def != null, n)
		assert_eq(db.unread_lines(def), [], n)


# --- Conditions ----------------------------------------------------------------------------------------------

func test_the_citys_blessing_gives_flying() -> void:
	var e := Play.new_game(db)
	var aspirant := _ready(e, 0, "Skymarcher Aspirant")
	assert_false(e.has_keyword(aspirant, "Flying"))
	Play.lands(e, db, 0, "Plains", 9)
	e.sba.check(e)
	assert_true(e.has_keyword(aspirant, "Flying"), "ten permanents")


func test_phage_must_be_cast_from_hand() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 7)
	_cast(e, "Phage the Untouchable")
	assert_false(e.state.players[0].lost, "cast from hand")
	var e2 := Play.new_game(db)
	e2.state.zones.move(Play.put(e2, db, 0, GY, "Phage the Untouchable").object_id, BF, 0)
	Play.resolve(e2)
	assert_true(e2.state.players[0].lost, "put onto the battlefield")


func test_a_death_this_turn_counts_for_its_side() -> void:
	for mine in [true, false]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Swamp", 3)
		Play.put(e, db, 0, BF, "Denethor, Ruling Steward")
		var bear := Play.put(e, db, 0 if mine else 1, BF, "Grizzly Bears")
		_cast(e, "Murder", [bear.object_id])
		Play.to_step(e, EngineEnums.Step.CLEANUP)
		assert_eq(Play.tokens(e, 0), 1 if mine else 0)


func test_the_second_time_it_resolves() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 1)
	Play.put(e, db, 0, BF, "Rumor Gatherer")
	var before := Play.hand(e, 0)
	_cast(e, "Memnite")
	assert_eq(Play.hand(e, 0), before, "the first time it scries")
	_cast(e, "Ornithopter")
	assert_eq(Play.hand(e, 0), before + 1, "the second time it draws")
	_cast(e, "Memnite")
	assert_eq(Play.hand(e, 0), before + 1, "and the third it scries again")


func test_threshold_lure_on_an_aura() -> void:
	var e := Play.new_game(db)
	var bear := _ready(e, 0, "Grizzly Bears")
	Play.lands(e, db, 0, "Forest", 3)
	_cast(e, "Seton's Desire", [bear.object_id])
	assert_false(e.lures_blockers(bear), "no seven cards in the graveyard yet")
	for _i in 7:
		Play.put(e, db, 0, GY, "Forest")
	assert_true(e.lures_blockers(bear))


func test_gift_of_the_deity_follows_the_creatures_color() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 10)
	var bear := _ready(e, 0, "Grizzly Bears")
	var rats := _ready(e, 0, "Typhoid Rats")
	_cast(e, "Gift of the Deity", [bear.object_id])
	_cast(e, "Gift of the Deity", [rats.object_id])
	assert_eq(e.power_of(bear), 3)
	assert_true(e.lures_blockers(bear))
	assert_false(e.has_keyword(bear, "Deathtouch"))
	assert_eq(e.power_of(rats), 2)
	assert_false(e.lures_blockers(rats))


func test_cairn_wanderer_borrows_from_graveyards() -> void:
	var e := Play.new_game(db)
	var w := _ready(e, 0, "Cairn Wanderer")
	assert_false(e.has_keyword(w, "Flying"))
	Play.put(e, db, 1, GY, "Serra Angel")
	assert_true(e.has_keyword(w, "Flying"), "in anybody's graveyard")
	assert_true(e.has_keyword(w, "Vigilance"))
	assert_false(e.has_keyword(w, "Haste"))


func test_odric_shares_what_one_of_them_has() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Odric, Lunarch Marshal")
	Play.put(e, db, 0, BF, "Serra Angel")
	var bear := _ready(e, 0, "Grizzly Bears")
	var theirs := _ready(e, 1, "Grizzly Bears")
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_true(e.has_keyword(bear, "Flying"))
	assert_true(e.has_keyword(bear, "Vigilance"))
	assert_false(e.has_keyword(bear, "Trample"))
	assert_false(e.has_keyword(theirs, "Flying"))


# --- From the graveyard --------------------------------------------------------------------------------------

func test_dearly_departed_works_from_the_graveyard() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 4)
	var onto := Play.put(e, db, 0, BF, "Dearly Departed")
	assert_eq(int(_cast(e, "Elite Vanguard").counters.get("+1/+1", 0)), 0, "not from the battlefield")
	e.state.zones.move(onto.object_id, GY, 0)
	for v in [["Elite Vanguard", 1], ["Memnite", 0]]:
		var had: Array = e.state.zones.get_zone(BF).object_ids.duplicate()
		_cast(e, v[0])
		for id in e.state.zones.get_zone(BF).object_ids:
			if not had.has(id):
				assert_eq(int((e.state.objects[id] as GameObject).counters.get("+1/+1", 0)), v[1], v[0])


func test_riftstone_portal_colors_your_lands() -> void:
	var e := Play.new_game(db)
	var land := Play.put(e, db, 0, BF, "Island")
	var theirs := Play.put(e, db, 1, BF, "Island")
	assert_eq(e.layers.abilities_for(e.state, land).size(), 1)
	Play.put(e, db, 0, GY, "Riftstone Portal")
	assert_eq(e.layers.abilities_for(e.state, land).size(), 2)
	assert_eq(e.layers.abilities_for(e.state, theirs).size(), 1)


# --- Entering tapped, flash ----------------------------------------------------------------------------------

func test_the_consuls_tap_what_enters() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Thalia, Heretic Cathar")
	var enters := func(pid: int, name: String) -> bool:
		return e.state.zones.move(Play.put(e, db, pid, HAND, name).object_id, BF, pid).tapped
	assert_true(enters.call(1, "Grizzly Bears"))
	assert_true(enters.call(1, "Wasteland"))
	assert_false(enters.call(1, "Forest"), "a basic land")
	assert_false(enters.call(0, "Grizzly Bears"), "yours")


func test_archelos_goes_both_ways() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 6)
	var turtle := Play.put(e, db, 0, BF, "Archelos, Lagoon Mystic")
	Play.put(e, db, 1, BF, "Thalia, Heretic Cathar")
	assert_false(_cast(e, "Memnite").tapped, "untapped wins, its controller picks")
	turtle.tapped = true
	assert_true(_cast(e, "Llanowar Elves").tapped)


func test_flash_for_everyone_or_only_you() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 1, "Forest", 4)
	Play.put(e, db, 0, BF, "Quick Sliver")
	var sliver := Play.put(e, db, 1, HAND, "Metallic Sliver")
	var bear := Play.put(e, db, 1, HAND, "Grizzly Bears")
	assert_true(e._timing_ok_to_cast(1, sliver), "any player")
	assert_false(e._timing_ok_to_cast(1, bear))
	Play.put(e, db, 0, BF, "Leyline of Anticipation")
	assert_false(e._timing_ok_to_cast(1, bear), "you, not they")
	Play.put(e, db, 1, BF, "Leyline of Anticipation")
	assert_true(e._timing_ok_to_cast(1, bear))


# --- Damage and life -----------------------------------------------------------------------------------------

func test_worship_needs_a_creature() -> void:
	for guarded in [true, false]:
		var e := Play.new_game(db)
		Play.put(e, db, 1, BF, "Worship")
		if guarded:
			Play.put(e, db, 1, BF, "Memnite")
		e.state.players[1].life = 2
		Play.lands(e, db, 0, "Mountain", 1)
		_cast(e, "Lightning Bolt", [TargetingManager.encode_player(1)])
		assert_eq(Play.life(e, 1), 1 if guarded else -1)


func test_unlife_turns_damage_into_poison() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, BF, "Phyrexian Unlife")
	e.state.players[1].life = 2
	Play.lands(e, db, 0, "Mountain", 2)
	_cast(e, "Lightning Bolt", [TargetingManager.encode_player(1)])
	assert_eq(Play.life(e, 1), -1)
	assert_eq(e.state.players[1].poison, 0)
	assert_false(e.state.players[1].lost)
	_cast(e, "Lightning Bolt", [TargetingManager.encode_player(1)])
	assert_eq(Play.life(e, 1), -1)
	assert_eq(e.state.players[1].poison, 3)


func test_dawn_elemental_takes_no_damage() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	var el := Play.put(e, db, 1, BF, "Dawn Elemental")
	_cast(e, "Lightning Bolt", [el.object_id])
	assert_eq(el.damage_marked, 0)
	assert_eq(el.zone, BF)


# --- Combat --------------------------------------------------------------------------------------------------

func test_propaganda_charges_for_each_attacker() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, BF, "Propaganda")
	Play.lands(e, db, 0, "Forest", 2)
	var one := _ready(e, 0, "Grizzly Bears")
	var two := _ready(e, 0, "Hill Giant")
	assert_eq(Play.combat(e, [one, two]), "")
	assert_eq(Play.life(e, 1), 38, "only one of them could be paid for")
	assert_eq(e.state.zones.get_zone(BF).object_ids.filter(func(i: int) -> bool:
		var o: GameObject = e.state.objects[i]
		return o.controller_id == 0 and o.tapped and (o.definition as CardDefinition).is_land()).size(), 2)


func test_sphere_of_safety_counts_enchantments() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, BF, "Sphere of Safety")
	Play.put(e, db, 1, BF, "Worship")
	var bear := _ready(e, 0, "Grizzly Bears")
	assert_eq(e.CombatRules.toll(e, bear, "attack", 1).get("mana", ""), "{2}")
	assert_true(e.CombatRules.toll(e, bear, "attack", 0).is_empty())


func test_the_annex_takes_two_life() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, BF, "Norn's Annex")
	var bear := _ready(e, 0, "Grizzly Bears")
	Play.lands(e, db, 0, "Forest", 1)
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq(Play.life(e, 0), 38)
	assert_eq(Play.life(e, 1), 38)


func test_brainwash_and_the_marauder_pay_to_attack() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 1)
	var bear := _ready(e, 0, "Grizzly Bears")
	_cast(e, "Brainwash", [bear.object_id])
	var bot := _ready(e, 0, "Phyrexian Marauder")
	bot.counters["+1/+1"] = 2
	assert_eq(e.CombatRules.toll(e, bear, "attack", 1).get("mana", ""), "{3}")
	assert_eq(e.CombatRules.toll(e, bot, "attack", 1).get("mana", ""), "{1}{1}")
	Play.combat(e, [bear])
	assert_eq(Play.life(e, 1), 40, "it couldn't be paid")


func test_attackers_that_need_company() -> void:
	var e := Play.new_game(db)
	var puma := _ready(e, 0, "Scarred Puma")
	assert_false(e.CombatRules.lonely(e, puma, [puma.object_id], "attack") == false, "alone")
	var bear := _ready(e, 0, "Grizzly Bears")
	assert_false(e.CombatRules.lonely(e, puma, [puma.object_id, bear.object_id], "attack"))
	var orc := _ready(e, 0, "Orcish Conscripts")
	assert_true(e.CombatRules.lonely(e, orc, [orc.object_id, bear.object_id], "attack"))
	assert_false(e.CombatRules.lonely(e, orc, [orc.object_id, bear.object_id, puma.object_id], "attack"))


func test_goblin_mutant_is_afraid_of_big_ones() -> void:
	var e := Play.new_game(db)
	var mutant := _ready(e, 0, "Goblin Mutant")
	var giant := _ready(e, 1, "Hill Giant")
	assert_ne(Play.combat(e, [mutant]), "", "an untapped creature with power 3 or greater")
	giant.tapped = true
	var e2 := Play.new_game(db)
	mutant = _ready(e2, 0, "Goblin Mutant")
	_ready(e2, 1, "Grizzly Bears")
	assert_eq(Play.combat(e2, [mutant]), "")
	assert_eq(Play.life(e2, 1), 35)


func test_challenger_troll_helps_the_big_ones() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Challenger Troll")
	var angel := _ready(e, 0, "Serra Angel")
	var bear := _ready(e, 0, "Grizzly Bears")
	assert_true(e.single_blocker_only(angel))
	assert_false(e.single_blocker_only(bear))


func test_noble_quarry_lures_both_ways() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 6)
	var bear := _ready(e, 0, "Grizzly Bears")
	_cast(e, "Noble Quarry", [bear.object_id], {"mode": "bestow"})
	assert_true(e.lures_blockers(bear))
	assert_true(e.lures_blockers(_ready(e, 0, "Noble Quarry")))
	assert_false(e.lures_blockers(_ready(e, 0, "Hill Giant")))


# --- Somewhere else than the graveyard -----------------------------------------------------------------------

func test_rest_in_peace_exiles_everything() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 6)
	Play.put(e, db, 1, GY, "Grizzly Bears")
	Play.lands(e, db, 0, "Plains", 2)
	_cast(e, "Rest in Peace")
	assert_eq(Play.count_in(e, GY, 1, "Grizzly Bears"), 0)
	var bear := Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Murder", [bear.object_id])
	assert_eq(Play.count_in(e, EXILE, 1, "Hill Giant"), 1)
	assert_eq(Play.count_in(e, EXILE, 0, "Murder"), 1, "the spell as well")
	assert_eq(Play.count_in(e, GY, 0, "Murder"), 0)


func test_leyline_of_the_void_is_for_opponents() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 6)
	Play.put(e, db, 0, BF, "Leyline of the Void")
	_cast(e, "Murder", [Play.put(e, db, 1, BF, "Hill Giant").object_id])
	assert_eq(Play.count_in(e, EXILE, 1, "Hill Giant"), 1)
	assert_eq(Play.count_in(e, GY, 0, "Murder"), 1)


func test_lava_coil_exiles_only_what_dies() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 4)
	_cast(e, "Lava Coil", [Play.put(e, db, 1, BF, "Hill Giant").object_id])
	assert_eq(Play.count_in(e, EXILE, 1, "Hill Giant"), 1)
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	angel.counters["+1/+1"] = 1
	_cast(e, "Lava Coil", [angel.object_id])
	assert_eq(angel.zone, BF)


func test_frostwielder_remembers_whom_it_hurt() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 6)
	var witch := _ready(e, 0, "Frostwielder")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	assert_true(Play.activate(e, 0, witch, Play.ability(witch), [giant.object_id]).ok)
	Play.resolve(e)
	_cast(e, "Murder", [giant.object_id])
	assert_eq(Play.count_in(e, EXILE, 1, "Hill Giant"), 1)
	_cast(e, "Murder", [Play.put(e, db, 1, BF, "Grizzly Bears").object_id])
	assert_eq(Play.count_in(e, GY, 1, "Grizzly Bears"), 1)


func test_the_wheel_puts_cards_back() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 2)
	Play.lands(e, db, 0, "Swamp", 3)
	_cast(e, "Wheel of Sun and Moon", [TargetingManager.encode_player(1)])
	_cast(e, "Murder", [Play.put(e, db, 1, BF, "Hill Giant").object_id])
	var lib: Zone = e.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, 1)
	assert_eq(str((e.state.objects[lib.object_ids[-1]].definition as CardDefinition).name), "Hill Giant")
	assert_eq(Play.count_in(e, GY, 0, "Murder"), 1)
