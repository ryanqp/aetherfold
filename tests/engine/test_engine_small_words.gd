@tool
extends McpTestSuite

## Real cards read by SmallWords and done by SmallEffects, and what came with them: limits on how often an ability can be used, colors X must be
## paid with, two mana of different colors, permanents that come back with their other face up, flash for a while, free spells from the hand.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const SmallEffects := preload("res://engine/abilities/small_effects.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const LIB := EngineEnums.ZoneId.LIBRARY

const CARDS := ["Haunted Screen", "Withering Wisps", "Initiates of the Ebon Hand", "Firemind Vessel", "Guild Globe", "Crypt Rats", "Consume Spirit", "Retaliate", "Aegis of the Meek",
	"Zndrsplt, Eye of Wisdom", "Denethor, Stone Seer", "Deglamer", "Pendrell Flux", "Retribution", "Trial of Agony", "Blackmail", "Klaw, Sonic Subjugator", "Jade Statue",
	"Indentured Djinn", "Dawn's Truce", "Mischievous Quanar", "Feed the Infection", "Miara, Thorn of the Glade", "Quicken", "Dragon Grip", "Press the Enemy",
	"Electrodominance", "Gandalf, Party Guest", "Azusa's Many Journeys // Likeness of the Seeker", "Tamiyo, Inquisitive Student // Tamiyo, Seasoned Scholar",
	"Accursed Witch // Infectious Curse", "Radiant Grace // Radiant Restraints", "Ojer Taq, Deepest Foundation // Temple of Civilization", "Kogla and Yidaro",
	"Shuri's Fabricator", "Aerid Konstrari", "Shimmering Glasskite", "Greensleeves", "Tarmogoyf Nest", "Mutable Explorer", "Ginger, Queen of Sweets", "Arzakon", "Thomil, the Destroyer",
	"Manaforge Cinder", "Heartwood Crafter", "Bretagard Stronghold", "Vraska's Fall", "Caress of Phyrexia", "Savage Beating"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Memnite", "Lightning Bolt", "Divination", "Healing Salve", "Craw Wurm", "Ornithopter", "Shock", "Izzet Charm", "Boomerang", "Forest", "Plains", "Swamp",
	"Mountain", "Island", "Snow-Covered Swamp", "Mons's Goblin Raiders", "Giant Growth", "Sol Ring"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_small_words"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _cast(e: RulesEngine, name: String, targets: Array = [], extra: Dictionary = {}) -> void:
	var done := Play.cast(e, 0, Play.put(e, db, 0, HAND, name), targets, extra)
	assert_true(done.ok, "%s: %s" % [name, done.error])


func _seat(pid: int) -> int:
	return TargetingManager.encode_player(pid)


func _all_lands(e: RulesEngine) -> void:
	for n in ["Forest", "Plains", "Swamp", "Mountain", "Island"]:
		Play.lands(e, db, 0, n, 4)


func _mana(e: RulesEngine, pid: int, obj: GameObject, index: int = 0) -> SubmitResult:
	return e.submit(Fixtures.activate_mana(pid, obj.object_id, Play.ability(obj, &"MANA", index).ability_id))


## Cast and paid for (not stuck on a payment that can't be made).
func _paid(e: RulesEngine, pid: int, obj: GameObject, targets: Array = [], extra: Dictionary = {}) -> bool:
	return Play.cast(e, pid, obj, targets, extra).ok and e.state.mode != EngineEnums.EngineMode.PAYING_COSTS


## Taps `n` lands for mana, which stays in the pool.
func _float(e: RulesEngine, land: String, n: int) -> void:
	for _i in n:
		assert_true(_mana(e, 0, Play.put(e, db, 0, BF, land)).ok, "tap a " + land)


func test_all_read() -> void:
	for n in CARDS:
		if n in ["Greensleeves", "Savage Beating", "Accursed Witch // Infectious Curse"]:
			continue
		var d := db.definition_for(n)
		assert_true(d != null, n + " is in the catalog")
		if d != null:
			assert_eq(db.unread_lines(d), [], n)


func test_an_ability_that_works_only_once() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 14)
	var screen := Play.put(e, db, 0, BF, "Haunted Screen")
	assert_true(Play.activate(e, 0, screen, Play.ability(screen)).ok, "the first time")
	Play.resolve(e)
	assert_eq(e.power_of(screen), 7, "0/0 with seven counters")
	assert_true(e.layers.has_subtype(e.state, screen, "Spirit"))
	assert_false(Play.activate(e, 0, screen, Play.ability(screen)).ok, "never again")


func test_no_more_times_than_something() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Snow-Covered Swamp", 2)
	Play.lands(e, db, 0, "Swamp", 3)
	var wisps := Play.put(e, db, 0, BF, "Withering Wisps")
	for i in 2:
		assert_true(Play.activate(e, 0, wisps, Play.ability(wisps)).ok, "time %d" % (i + 1))
		Play.resolve(e)
	assert_eq(Play.life(e, 1), 38)
	assert_false(Play.activate(e, 0, wisps, Play.ability(wisps)).ok, "only as often as there are snow Swamps")


func test_a_mana_ability_used_four_times() -> void:
	for times in [3, 4]:
		var e := Play.new_game(db)
		_float(e, "Forest", 5)
		var hand := Play.put(e, db, 0, BF, "Initiates of the Ebon Hand")
		assert_true(Play.ability(hand, &"MANA") != null, "it makes mana, so it doesn't use the stack")
		for _i in int(times):
			assert_true(_mana(e, 0, hand).ok, "a use")
		assert_eq(e.mana.pool(0).b, times)
		Play.to_step(e, EngineEnums.Step.END)
		Play.resolve(e)
		assert_eq(Play.on_battlefield(e, 0, "Initiates of the Ebon Hand") == null, times == 4, "used %d times" % times)


func test_a_limit_on_a_mana_ability() -> void:
	var e := Play.new_game(db)
	_float(e, "Forest", 5)
	var cinder := Play.put(e, db, 0, BF, "Manaforge Cinder")
	for i in 4:
		assert_eq(_mana(e, 0, cinder).ok, i < 3, "use %d" % (i + 1))


func test_two_mana_of_different_colors() -> void:
	var e := Play.new_game(db)
	var vessel := Play.put(e, db, 0, BF, "Firemind Vessel")
	e.state.objects[vessel.object_id].tapped = false
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var boomerang := Play.put(e, db, 0, HAND, "Boomerang")
	assert_false(_paid(e, 0, boomerang, [bear.object_id]), "{U}{U} isn't two different colors")
	e = Play.new_game(db)
	vessel = Play.put(e, db, 0, BF, "Firemind Vessel")
	vessel.tapped = false
	bear = Play.put(e, db, 1, BF, "Grizzly Bears")
	_cast(e, "Izzet Charm", [bear.object_id], {"modes": [1]})
	Play.resolve(e)
	assert_true(vessel.tapped, "{U}{R} is")
	assert_eq(Play.count_in(e, GY, 1, "Grizzly Bears"), 1)


func test_x_paid_with_one_color() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 3)
	Play.lands(e, db, 0, "Swamp", 1)
	var rats := Play.put(e, db, 0, BF, "Crypt Rats")
	assert_false(Play.activate(e, 0, rats, Play.ability(rats), [], {"x": 2}).ok, "one black mana, not two")
	assert_true(Play.activate(e, 0, rats, Play.ability(rats), [], {"x": 1}).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39)
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 3)
	Play.lands(e, db, 0, "Swamp", 3)
	var spirit := Play.put(e, db, 0, HAND, "Consume Spirit")
	assert_false(_paid(e, 0, spirit, [_seat(1)], {"x": 3}), "{B} and {B}{B}{B}")
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 3)
	Play.lands(e, db, 0, "Swamp", 3)
	_cast(e, "Consume Spirit", [_seat(1)], {"x": 2})
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38)
	assert_eq(Play.life(e, 0), 42)


func test_creatures_that_dealt_damage_to_you() -> void:
	var e := Play.new_game(db)
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.lands(e, db, 1, "Plains", 4)
	var spell := Play.put(e, db, 1, HAND, "Retaliate")
	assert_eq(Play.combat(e, [giant]), "")
	assert_true(e.submit(Fixtures.pass_priority(0)).ok)
	assert_true(Play.cast(e, 1, spell).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 0, "Hill Giant"), 1)
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null, "it didn't hit anyone")


func test_a_target_of_a_size() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 2)
	var aegis := Play.put(e, db, 0, BF, "Aegis of the Meek")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var small := Play.put(e, db, 0, BF, "Memnite")
	assert_false(Play.activate(e, 0, aegis, Play.ability(aegis), [bear.object_id]).ok, "2/2")
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 2)
	aegis = Play.put(e, db, 0, BF, "Aegis of the Meek")
	small = Play.put(e, db, 0, BF, "Memnite")
	assert_true(Play.activate(e, 0, aegis, Play.ability(aegis), [small.object_id]).ok, "1/1")
	Play.resolve(e)
	assert_eq(e.toughness_of(small), 3)


func test_coins_until_one_is_lost() -> void:
	var drew := 0
	for i in 12:
		var e := Play.new_game(db)
		e.state.rng.setup(100 + i)
		Play.put(e, db, 0, BF, "Zndrsplt, Eye of Wisdom")
		var before := Play.hand(e, 0)
		Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
		Play.resolve(e)
		drew += Play.hand(e, 0) - before
	assert_true(drew > 0, "a card for every coin won (12 games: %d)" % drew)


func test_somebody_else_becomes_the_monarch() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 4)
	var steward := Play.put(e, db, 0, BF, "Denethor, Stone Seer")
	steward.summoned_this_turn = false
	assert_true(Play.activate(e, 0, steward, Play.ability(steward), [_seat(1), _seat(1)]).ok)
	Play.resolve(e)
	assert_eq(e.state.monarch_id, 1)
	assert_eq(Play.life(e, 1), 37)


func test_its_owner_shuffles_it_away() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	var thing := Play.put(e, db, 1, BF, "Ornithopter")
	_cast(e, "Deglamer", [thing.object_id])
	Play.resolve(e)
	assert_eq(Play.count_in(e, LIB, 1, "Ornithopter"), 1)
	assert_eq(Play.count_in(e, BF, 1, "Ornithopter"), 0)


func test_paying_a_permanents_own_cost() -> void:
	for pays in [true, false]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Forest", 2)
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		var flux := Play.put(e, db, 1, BF, "Pendrell Flux")
		flux.attached_to = bear.object_id
		e.interactive_seats = [0]
		for _i in 2:
			Play.to_step(e, EngineEnums.Step.END)
			Play.to_step(e, EngineEnums.Step.UPKEEP, func(_d: PlayerDecision) -> Variant: return bool(pays))
		Play.resolve(e, func(_d: PlayerDecision) -> Variant: return bool(pays))
		assert_eq(Play.on_battlefield(e, 0, "Grizzly Bears") != null, pays, "paid {1}{G}: %s" % pays)


func test_two_targets_one_of_which_is_picked() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var mine := Play.put(e, db, 0, BF, "Craw Wurm")
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Retribution"), [bear.object_id, mine.object_id]).ok, "both of one opponent")
	e = Play.new_game(db)
	_all_lands(e)
	bear = Play.put(e, db, 1, BF, "Grizzly Bears")
	giant = Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Retribution", [bear.object_id, giant.object_id])
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 1, "Grizzly Bears"), 1, "they give up the lesser one")
	assert_eq(int(giant.counters.get("-1/-1", 0)), 1, "the other gets the counter")
	e = Play.new_game(db)
	_all_lands(e)
	bear = Play.put(e, db, 1, BF, "Grizzly Bears")
	giant = Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Trial of Agony", [giant.object_id, bear.object_id])
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 1, "Grizzly Bears"), 1, "5 damage to the one they chose")
	assert_true(e.has_keyword(giant, "Can't block"), "the other can't block")


func test_a_part_of_a_hand_is_shown() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	for n in ["Craw Wurm", "Shock", "Giant Growth", "Hill Giant"]:
		Play.put(e, db, 1, HAND, n)
	_cast(e, "Blackmail", [_seat(1)])
	var before := Play.hand(e, 1)
	Play.resolve(e)
	assert_eq(Play.hand(e, 1), before - 1)
	assert_eq(Play.count_in(e, GY, 1, "Craw Wurm"), 0, "they don't show their best card")


func test_a_creature_for_the_combat_only() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 2)
	var statue := Play.put(e, db, 0, BF, "Jade Statue")
	assert_false(Play.activate(e, 0, statue, Play.ability(statue)).ok, "only during combat")
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	assert_true(Play.activate(e, 0, statue, Play.ability(statue)).ok)
	Play.resolve(e)
	assert_eq([e.power_of(statue), e.toughness_of(statue)], [3, 6])
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_false(e.layers.snapshot(e.state, statue).type_line.contains("Creature"), "an artifact again")


func test_a_rival_draws_up_to_three() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	var before := Play.hand(e, 1)
	_cast(e, "Indentured Djinn")
	Play.resolve(e)
	assert_eq(Play.hand(e, 1), before + 3)


func test_a_player_can_have_hexproof() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	Play.lands(e, db, 1, "Mountain", 2)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_cast(e, "Dawn's Truce")
	Play.resolve(e)
	assert_true(SmallEffects.shielded(e.state, 0))
	assert_true(e.has_keyword(bear, "Hexproof"))
	assert_true(e.submit(Fixtures.pass_priority(0)).ok)
	assert_false(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Lightning Bolt"), [_seat(0)]).ok, "you can't be the target")


func test_turning_itself_face_down_and_up() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 8)
	var beast := Play.put(e, db, 0, BF, "Mischievous Quanar")
	assert_true(Play.activate(e, 0, beast, Play.ability(beast)).ok)
	Play.resolve(e)
	assert_true(beast.face_down)
	assert_eq([e.power_of(beast), e.toughness_of(beast)], [2, 2])


func test_poison_counters_matter() -> void:
	for n in [2, 3]:
		var e := Play.new_game(db)
		_all_lands(e)
		e.state.players[1].poison = n
		_cast(e, "Feed the Infection")
		Play.resolve(e)
		assert_eq(Play.life(e, 1), 37 if n == 3 else 40, "%d poison counters" % n)
		assert_eq(Play.life(e, 0), 37)
	var f := Play.new_game(db)
	_all_lands(f)
	var before := Play.hand(f, 1)
	_cast(f, "Caress of Phyrexia", [_seat(1)])
	Play.resolve(f)
	assert_eq([Play.hand(f, 1) - before, Play.life(f, 1), f.state.players[1].poison], [3, 37, 3])
	Play.put(f, db, 1, BF, "Grizzly Bears")
	_cast(f, "Vraska's Fall")
	Play.resolve(f)
	assert_eq(Play.count_in(f, GY, 1, "Grizzly Bears"), 1)
	assert_eq(f.state.players[1].poison, 4)


func test_mana_and_life_together() -> void:
	for n in [0, 1]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Mountain", 1 + n)
		var scout := Play.put(e, db, 0, BF, "Miara, Thorn of the Glade")
		var before := Play.hand(e, 0)
		_cast(e, "Shock", [scout.object_id])
		Play.resolve(e)
		assert_eq([Play.hand(e, 0) - before, Play.life(e, 0)], [n, 40 - n], "{1} and 1 life with %d land left" % n)


func test_flash_for_the_next_sorcery() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 9)
	var first := Play.put(e, db, 0, HAND, "Divination")
	var second := Play.put(e, db, 0, HAND, "Divination")
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	assert_false(Play.cast(e, 0, first).ok, "a sorcery in combat")
	_cast(e, "Quicken")
	Play.resolve(e)
	assert_true(Play.cast(e, 0, first).ok, "the next sorcery")
	Play.resolve(e)
	assert_false(Play.cast(e, 0, second).ok, "only that one")


func test_flash_with_a_big_creature() -> void:
	for body in ["Grizzly Bears", "Craw Wurm"]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Mountain", 3)
		var on := Play.put(e, db, 0, BF, body)
		var grip := Play.put(e, db, 0, HAND, "Dragon Grip")
		Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
		assert_eq(Play.cast(e, 0, grip, [on.object_id]).ok, body == "Craw Wurm", body)


func test_a_free_spell_from_your_hand() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 4)
	Play.put(e, db, 0, HAND, "Memnite")
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	Play.put(e, db, 0, HAND, "Craw Wurm")
	_cast(e, "Electrodominance", [_seat(1)], {"x": 2})
	e.interactive_seats = [0]
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		for c in d.candidates:
			var o: GameObject = e.state.objects.get(int(c)) if str(c).is_valid_int() else null
			if o != null:
				assert_true((o.definition as CardDefinition).name != "Craw Wurm", "mana value 6 is more than X")
				if (o.definition as CardDefinition).name == "Grizzly Bears":
					return c
		return null)
	assert_eq(Play.life(e, 1), 38)
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null, "cast without paying")
	assert_true(Play.on_battlefield(e, 0, "Craw Wurm") == null)


func test_a_free_spell_no_dearer_than_the_one_returned() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 4)
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 0, HAND, "Divination")
	var before := Play.hand(e, 0)
	_cast(e, "Press the Enemy", [giant.object_id])
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 1, "Hill Giant"), 1)
	assert_eq(Play.count_in(e, GY, 0, "Divination"), 1, "mana value 3 for a permanent of mana value 4")
	assert_eq(Play.hand(e, 0), before + 1, "Divination left it, and drew two")


func test_the_same_target_for_two_words() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	var d := db.definition_for("Denethor, Stone Seer")
	var act := Play.ability(Play.put(e, db, 0, BF, "Denethor, Stone Seer"))
	assert_true(bool((act.targets[1] as Dictionary).get("again", false)), d.name)
	var pair := db.definition_for("Retribution")
	for ab in pair.abilities:
		for slot in (ab as Ability).targets:
			assert_false((slot as Dictionary).has("again"), "two target creatures are two creatures")


func test_a_saga_comes_back_with_its_other_face() -> void:
	var e := Play.new_game(db)
	var saga := Play.put(e, db, 0, BF, "Azusa's Many Journeys // Likeness of the Seeker")
	var old := saga.object_id
	saga.counters["lore"] = 2
	Play.to_step(e, EngineEnums.Step.END)
	for _i in 2:
		Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
		Play.resolve(e)
		if Play.on_battlefield(e, 0, "Likeness of the Seeker") != null:
			break
		Play.to_step(e, EngineEnums.Step.END)
	var back := Play.on_battlefield(e, 0, "Likeness of the Seeker")
	assert_true(back != null, "a creature now")
	if back != null:
		assert_true(back.object_id != old, "a new object")
		assert_eq(e.power_of(back), 3)
		assert_true(back.summoned_this_turn)
		assert_eq(int(back.counters.get("lore", 0)), 0)


func test_a_creature_comes_back_as_a_planeswalker() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	var student := Play.put(e, db, 0, BF, "Tamiyo, Inquisitive Student // Tamiyo, Seasoned Scholar")
	student.counters["+1/+1"] = 1
	_cast(e, "Divination")
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Tamiyo, Seasoned Scholar") == null, "two cards")
	_cast(e, "Divination")
	Play.resolve(e)
	var walker := Play.on_battlefield(e, 0, "Tamiyo, Seasoned Scholar")
	assert_true(walker != null, "three cards")
	if walker != null:
		assert_eq(int(walker.counters.get("loyalty", 0)), 2)
		assert_eq(int(walker.counters.get("+1/+1", 0)), 0)


func test_a_dead_creature_comes_back_as_something_else() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	var witch := Play.put(e, db, 0, BF, "Accursed Witch // Infectious Curse")
	_cast(e, "Lightning Bolt", [witch.object_id])
	_cast(e, "Shock", [witch.object_id])
	Play.resolve(e)
	Play.resolve(e)
	var curse := Play.on_battlefield(e, 0, "Infectious Curse")
	assert_true(curse != null, "a Curse on the rival")
	if curse != null:
		assert_eq(curse.attached_to, _seat(1))
	e = Play.new_game(db)
	_all_lands(e)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_cast(e, "Radiant Grace // Radiant Restraints", [bear.object_id])
	Play.resolve(e)
	assert_eq(e.power_of(bear), 3)
	_cast(e, "Lightning Bolt", [bear.object_id])
	Play.resolve(e)
	var held := Play.on_battlefield(e, 0, "Radiant Restraints")
	assert_true(held != null, "it comes back with the other face up")
	if held != null:
		assert_eq(held.attached_to, _seat(1))
	e = Play.new_game(db)
	_all_lands(e)
	var god := Play.put(e, db, 0, BF, "Ojer Taq, Deepest Foundation // Temple of Civilization")
	e.state.zones.move(god.object_id, GY, 0)
	Play.resolve(e)
	var temple := Play.on_battlefield(e, 0, "Temple of Civilization")
	assert_true(temple != null and temple.tapped, "a tapped land")


func test_a_discarded_card_shuffles_itself_back() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	var ape := Play.put(e, db, 0, HAND, "Kogla and Yidaro")
	var thing := Play.put(e, db, 1, BF, "Ornithopter")
	var before := Play.hand(e, 0)
	assert_true(Play.activate(e, 0, ape, Play.ability(ape), [thing.object_id]).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 1, "Ornithopter"), 1)
	assert_eq(Play.count_in(e, GY, 0, "Kogla and Yidaro"), 0)
	assert_eq(Play.count_in(e, LIB, 0, "Kogla and Yidaro") + Play.count_in(e, HAND, 0, "Kogla and Yidaro"), 1)
	assert_eq(Play.hand(e, 0), before, "one discarded, one drawn")


func test_tokens_called_after_a_material() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	_cast(e, "Shuri's Fabricator")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 2)
	var metal := Play.on_battlefield(e, 0, "Vibranium")
	assert_true(metal != null and metal.tapped)
	assert_true(e.has_keyword(metal, "Indestructible"))
	for card in ["Grizzly Bears", "Haunted Screen"]:
		e = Play.new_game(db)
		Play.lands(e, db, 0, "Forest", 4)
		_cast(e, "Shuri's Fabricator")
		Play.resolve(e)
		for o in e.state.objects.values():
			if (o as GameObject).is_token:
				(o as GameObject).tapped = false
		Play.lands(e, db, 0, "Forest", 1)
		assert_eq(_paid(e, 0, Play.put(e, db, 0, HAND, card)), card == "Haunted Screen", "only for an artifact spell: " + card)


func test_tokens_called_after_a_card() -> void:
	var catalog := TokenCatalog.new()
	for n in ["tarmogoyf", "akroma, angel of wrath", "mutavault", "black lotus", "giant badger", "lord of the pit", "gingerbrute", "heartwood", "vibranium", "walker"]:
		var d := catalog.definition_for(n)
		assert_true(d != null, n)
		if d != null:
			assert_eq(db.unread_lines(d), [], n)
	var e := Play.new_game(db)
	_all_lands(e)
	_cast(e, "Mutable Explorer")
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Mutavault") != null)
	Play.put(e, db, 0, GY, "Grizzly Bears")
	Play.put(e, db, 0, GY, "Ornithopter")
	Play.put(e, db, 0, GY, "Shock")


func test_countering_what_aims_at_it() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	var kite := Play.put(e, db, 0, BF, "Shimmering Glasskite")
	_cast(e, "Giant Growth", [kite.object_id])
	Play.resolve(e)
	assert_eq(e.power_of(kite), 2, "the first one is countered")
	_cast(e, "Giant Growth", [kite.object_id])
	Play.resolve(e)
	assert_eq(e.power_of(kite), 5, "the second isn't")


func test_mana_that_doesnt_buy_spells_in_hand() -> void:
	var e := Play.new_game(db)
	var elf := Play.put(e, db, 0, BF, "Heartwood Crafter")
	elf.summoned_this_turn = false
	assert_false(_paid(e, 0, Play.put(e, db, 0, HAND, "Sol Ring")), "a spell in your hand")
	e = Play.new_game(db)
	elf = Play.put(e, db, 0, BF, "Heartwood Crafter")
	elf.summoned_this_turn = false
	var aegis := Play.put(e, db, 0, BF, "Aegis of the Meek")
	var small := Play.put(e, db, 0, BF, "Memnite")
	assert_true(Play.activate(e, 0, aegis, Play.ability(aegis), [small.object_id]).ok, "an ability")
	Play.resolve(e)
	assert_eq(e.power_of(small), 2)
	assert_true(elf.tapped)


func test_counters_on_two_and_then_abilities() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	var hall := Play.put(e, db, 0, BF, "Bretagard Stronghold")
	hall.tapped = false
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	assert_true(Play.activate(e, 0, hall, Play.ability(hall), [bear.object_id, giant.object_id]).ok)
	Play.resolve(e)
	for o in [bear, giant]:
		assert_eq(int((o as GameObject).counters.get("+1/+1", 0)), 1)
		assert_true(e.has_keyword(o, "Vigilance") and e.has_keyword(o, "Lifelink"))
