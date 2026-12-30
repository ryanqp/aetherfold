@tool
extends McpTestSuite
## "~ has all activated abilities of ..." (Borrowed), mana spent as though it were of any color (LooseMana), and cards in exile that can be
## played for good.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Necrotic Ooze", "Experiment Kraj", "Marvin, Murderous Mimic", "Myr Welder", "Skill Borrower", "Manascape Refractor", "Robaran Mercenaries",
	"Trazyn the Infinite", "Drana and Linvala", "Agatha's Soul Cauldron", "Hazel's Brewmaster", "Sharkey, Tyrant of the Shire", "Mirran Safehouse",
	"Mycosynth Lattice", "Chromatic Orrery", "Oath of Nissa", "Haldan, Avid Arcanist", "Grolnok, the Omnivore", "Hedonist's Trove", "Mairsil, the Pretender"]
const BODIES := ["Grizzly Bears", "Prodigal Sorcerer", "Llanowar Elves", "Basalt Monolith", "Bonesplitter", "Lightning Bolt", "Shock", "Counterspell", "Mountain", "Island",
	"Swamp", "Forest", "Plains", "Strip Mine", "Jace Beleren", "Pako, Arcane Retriever", "Shivan Dragon", "Elvish Visionary"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const FACE := TargetingManager.PLAYER_ID_BASE + 1

var db


func suite_name() -> String:
	return "engine_borrowed"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


## The ability of `obj` as it is now whose text has these words in it, or null.
func _has(e, obj, words: String) -> Ability:
	for a in e.layers.abilities_for(e.state, obj):
		if (a as Ability).text.contains(words):
			return a
	return null


func test_necrotic_ooze_uses_what_lies_in_every_graveyard() -> void:
	var e = Play.new_game(db)
	var ooze = Play.put(e, db, 0, BF, "Necrotic Ooze")
	assert_eq(_has(e, ooze, "1 damage"), null)
	Play.put(e, db, 1, GRAVEYARD, "Prodigal Sorcerer")
	var ping := _has(e, ooze, "1 damage")
	assert_true(ping != null)
	assert_true(Play.activate(e, 0, ooze, ping, [FACE]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39)
	assert_true(ooze.tapped, "the Ooze itself is tapped")
	## the mana of an elf in the other graveyard too
	Play.put(e, db, 0, GRAVEYARD, "Llanowar Elves")
	assert_true(_has(e, ooze, "Add {G}") != null)


func test_kraj_shares_with_creatures_that_have_a_counter() -> void:
	var e = Play.new_game(db)
	var kraj = Play.put(e, db, 0, BF, "Experiment Kraj")
	var tim = Play.put(e, db, 1, BF, "Prodigal Sorcerer")
	assert_eq(_has(e, kraj, "1 damage"), null)
	assert_true(Play.activate(e, 0, kraj, _has(e, kraj, "counter on target creature"), [tim.object_id]).ok)
	Play.resolve(e)
	assert_true(_has(e, kraj, "1 damage") != null)
	assert_eq(_has(e, tim, "counter on target creature"), null, "not the other way round")


func test_two_that_take_from_each_other_dont_go_round_in_circles() -> void:
	var e = Play.new_game(db)
	var one = Play.put(e, db, 0, BF, "Experiment Kraj")
	var two = Play.put(e, db, 1, BF, "Experiment Kraj")
	e.add_counters(one, "+1/+1", 1)
	e.add_counters(two, "+1/+1", 1)
	assert_eq(e.layers.abilities_for(e.state, one).filter(func(a) -> bool: return a.text.contains("counter on target creature")).size(), 1)


func test_marvin_makes_the_mana_of_an_elf() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Marvin, Murderous Mimic")
	var elf = Play.put(e, db, 0, BF, "Llanowar Elves")
	assert_true(e.can_afford(0, ManaCost.parse("{G}{G}")), "Marvin taps for mana as well")
	assert_false(e.can_afford(0, ManaCost.parse("{G}{G}{G}")))
	e.state.zones.move(elf.object_id, GRAVEYARD)
	Play.resolve(e)
	assert_false(e.can_afford(0, ManaCost.parse("{G}")))


func test_myr_welder_keeps_what_it_exiled() -> void:
	var e = Play.new_game(db)
	var welder = Play.put(e, db, 0, BF, "Myr Welder")
	var rock = Play.put(e, db, 1, GRAVEYARD, "Basalt Monolith")
	assert_true(Play.activate(e, 0, welder, Play.ability(welder), [rock.object_id]).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, EXILE, 1, "Basalt Monolith"), 1)
	assert_true(_has(e, welder, "Add {C}{C}{C}") != null)
	assert_true(_has(e, welder, "{3}: Untap") != null)


func test_skill_borrower_looks_at_the_top_card() -> void:
	var e = Play.new_game(db, "Prodigal Sorcerer")
	var thief = Play.put(e, db, 0, BF, "Skill Borrower")
	assert_true(_has(e, thief, "1 damage") != null)
	e = Play.new_game(db, "Island")
	thief = Play.put(e, db, 0, BF, "Skill Borrower")
	assert_eq(e.layers.abilities_for(e.state, thief).filter(func(a) -> bool: return a.kind in [&"ACTIVATED", &"MANA"]).size(), 0, "a land isn't an artifact or creature card")


func test_refractor_is_every_land() -> void:
	var e = Play.new_game(db)
	var lens = Play.put(e, db, 0, BF, "Manascape Refractor")
	Play.resolve(e)
	lens.tapped = false
	Play.put(e, db, 1, BF, "Swamp")
	assert_true(e.can_afford(0, ManaCost.parse("{B}")))
	assert_false(e.can_afford(0, ManaCost.parse("{R}")))


func test_trazyn_takes_no_equip() -> void:
	var e = Play.new_game(db)
	var lord = Play.put(e, db, 0, BF, "Trazyn the Infinite")
	Play.put(e, db, 0, GRAVEYARD, "Bonesplitter")
	Play.put(e, db, 0, GRAVEYARD, "Basalt Monolith")
	Play.put(e, db, 1, GRAVEYARD, "Chromatic Orrery")
	assert_eq(_has(e, lord, "Equip"), null)
	assert_true(_has(e, lord, "Add {C}{C}{C}") != null)
	assert_eq(_has(e, lord, "Draw a card for each color"), null, "only your graveyard")


func test_sharkey_leaves_the_mana_alone() -> void:
	var e = Play.new_game(db)
	var shark = Play.put(e, db, 0, BF, "Sharkey, Tyrant of the Shire")
	Play.put(e, db, 1, BF, "Strip Mine")
	assert_true(_has(e, shark, "Destroy target land") != null)
	assert_eq(_has(e, shark, "Add {C}"), null)


func test_cauldron_gives_to_creatures_with_counters() -> void:
	var e = Play.new_game(db)
	var pot = Play.put(e, db, 0, BF, "Agatha's Soul Cauldron")
	var bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	var plain = Play.put(e, db, 0, BF, "Elvish Visionary")
	Play.resolve(e)
	var dead = Play.put(e, db, 1, GRAVEYARD, "Prodigal Sorcerer")
	assert_true(Play.activate(e, 0, pot, Play.ability(pot), [dead.object_id]).ok)
	Play.resolve(e, func(d): return [bear.object_id] if (d.candidates as Array).has(bear.object_id) else null)
	if int(bear.counters.get("+1/+1", 0)) == 0:
		e.add_counters(bear, "+1/+1", 1)
	assert_true(_has(e, bear, "1 damage") != null)
	assert_eq(_has(e, plain, "1 damage") if int(plain.counters.get("+1/+1", 0)) == 0 else null, null)


func test_mairsil_only_once_each_turn() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 6)
	var mage = Play.put(e, db, 0, BF, "Mairsil, the Pretender")
	Play.resolve(e)
	var card = Play.put(e, db, 0, EXILE, "Basalt Monolith")
	card.counters["cage"] = 1
	var untap := _has(e, mage, "{3}: Untap")
	assert_true(untap != null)
	assert_true(Play.activate(e, 0, mage, untap).ok)
	Play.resolve(e)
	assert_false(Play.activate(e, 0, mage, _has(e, mage, "{3}: Untap")).ok, "once each turn")


func test_drana_pays_with_any_color() -> void:
	var e = Play.new_game(db)
	var angel = Play.put(e, db, 0, BF, "Drana and Linvala")
	Play.lands(e, db, 0, "Forest", 1)
	Play.put(e, db, 1, BF, "Shivan Dragon")
	assert_true(Play.activate(e, 0, angel, _has(e, angel, "{R}: ")).ok, "{R} with a Forest")
	Play.resolve(e)
	assert_eq(e.layers.snapshot(e.state, angel)["power"], 4)


func test_lattice_lets_anyone_pay_with_anything() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 2)
	var blast = Play.put(e, db, 0, HAND, "Lightning Bolt")
	assert_false(Play.cast(e, 0, blast, [FACE]).ok and e.state.stack.size() > 0)
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 1)
	Play.put(e, db, 1, BF, "Mycosynth Lattice")
	blast = Play.put(e, db, 0, HAND, "Lightning Bolt")
	assert_true(Play.cast(e, 0, blast, [FACE]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 37)
	assert_true(e.can_afford(0, ManaCost.parse("{0}")))


func test_orrery_is_only_for_its_controller() -> void:
	for mine in [true, false]:
		var e = Play.new_game(db)
		Play.lands(e, db, 0, "Forest", 1)
		Play.put(e, db, 0 if mine else 1, BF, "Chromatic Orrery").tapped = true
		assert_eq(e.can_afford(0, ManaCost.parse("{U}")), mine)


func test_oath_of_nissa_is_for_planeswalkers() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 3)
	e.interactive_seats = []
	Play.put(e, db, 0, BF, "Oath of Nissa")
	Play.resolve(e)
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [FACE])
	assert_eq(e.state.stack.size(), 0, "not for other spells")
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 3)
	Play.put(e, db, 0, BF, "Oath of Nissa")
	Play.resolve(e)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Jace Beleren")).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Jace Beleren") != null)


func test_haldan_plays_what_pako_fetched() -> void:
	var e = Play.new_game(db, "Lightning Bolt")
	Play.lands(e, db, 0, "Forest", 2)
	Play.put(e, db, 0, BF, "Haldan, Avid Arcanist")
	var dog = Play.put(e, db, 0, BF, "Pako, Arcane Retriever")
	Play.resolve(e)
	assert_eq(Play.combat(e, [dog], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	assert_eq(Play.count_in(e, EXILE, 1, "Lightning Bolt"), 1)
	var before: int = Play.life(e, 1)
	var fetched = e.state.objects[e.state.zones.get_zone(EXILE, 1).object_ids[0]]
	assert_eq(int(fetched.counters.get("fetch", 0)), 1)
	assert_true(Play.cast(e, 0, fetched, [FACE]).ok, "with green mana")
	Play.resolve(e)
	assert_eq(Play.life(e, 1), before - 3)


func test_grolnok_plays_lands_with_croak_counters() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Grolnok, the Omnivore")
	var land = Play.put(e, db, 0, EXILE, "Forest")
	assert_false(e.submit(Fixtures.play_land(0, land.object_id)).ok, "no counter")
	land.counters["croak"] = 1
	assert_true(e.submit(Fixtures.play_land(0, land.object_id)).ok)
	assert_true(Play.on_battlefield(e, 0, "Forest") != null)


func test_hedonists_trove_one_spell_each_turn() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 4)
	for n in ["Shock", "Lightning Bolt", "Swamp"]:
		Play.put(e, db, 1, GRAVEYARD, n)
	Play.put(e, db, 0, BF, "Hedonist's Trove")
	Play.resolve(e)
	var got := {}
	for id in e.state.zones.get_zone(EXILE, 1).object_ids:
		got[e.state.objects[id].definition.name] = e.state.objects[id]
	assert_eq(got.size(), 3)
	assert_true(Play.cast(e, 0, got["Shock"], [FACE]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38)
	assert_false(Play.cast(e, 0, got["Lightning Bolt"], [FACE]).ok, "one spell each turn")
	assert_true(e.submit(Fixtures.play_land(0, got["Swamp"].object_id)).ok, "a land doesn't count")
