@tool
extends McpTestSuite

## Effects about whole groups of cards (engine/cards/mass_words.gd), on real cards: everything with one name, everything from the graveyards,
## what is said about "those creatures" after, cards counted or picked by their own name, and who "it" is in "it deals 2 damage".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Maelstrom Pulse", "Echoing Decay", "Echoing Truth", "Detention Sphere", "Deputy of Detention", "Rise of the Dark Realms",
	"Open the Vaults", "Wake the Past", "Rally the Ancestors", "Storm of Souls", "Push the Limit", "Triumphant Reckoning", "Pyrrhic Revival",
	"Infernal Caretaker", "Extra Arms", "Gempalm Incinerator", "Cyclopean Giant", "Loki's Scepter", "Abigale, Eloquent First-Year",
	"Accumulated Knowledge", "Growth Cycle", "Goblin Gathering", "Demigod of Revenge", "Bloodline Bidding", "Soulquake", "Engineered Plague"]
const HELPERS := ["Grizzly Bears", "Goblin Piker", "Serra Angel", "Air Elemental", "Craw Wurm", "Sol Ring", "Darksteel Ingot", "Gravedigger", "Gluttonous Zombie", "Glorious Anthem", "Vampire Nighthawk",
	"Smuggler's Copter", "Murder", "Mountain", "Island", "Swamp", "Plains", "Forest", "Diregraf Ghoul", "Raging Goblin"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const GY := EngineEnums.ZoneId.GRAVEYARD
const EXILE := EngineEnums.ZoneId.EXILE

var db: CardDatabase


func suite_name() -> String:
	return "engine_mass_words"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS + HELPERS)


## `name` cast by player 0 with every land it could need.
func _cast(e: RulesEngine, name: String, targets: Array = [], extra: Dictionary = {}) -> GameObject:
	for land in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
		Play.lands(e, db, 0, land, 9)
	var card := Play.put(e, db, 0, HAND, name)
	var done := Play.cast(e, 0, card, targets, extra)
	assert_true(done.ok, "%s: %s" % [name, done.error])
	Play.resolve(e)
	return card


func test_all_read() -> void:
	for n in CARDS:
		assert_eq(Array(db.unread_lines(db.definition_for(n))), [], n)


func test_everything_with_that_name_is_destroyed() -> void:
	var e := Play.new_game(db)
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Goblin Piker")
	_cast(e, "Maelstrom Pulse", [bear.object_id])
	assert_eq(Play.count_in(e, BF, 1, "Grizzly Bears") + Play.count_in(e, BF, 0, "Grizzly Bears"), 0, "all three Bears are gone")
	assert_eq(Play.count_in(e, GY, 1, "Grizzly Bears"), 2)
	assert_eq(Play.count_in(e, BF, 1, "Goblin Piker"), 1, "another name stays")


func test_shrinking_everything_with_that_name() -> void:
	var e := Play.new_game(db)
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var twin := Play.put(e, db, 0, BF, "Craw Wurm")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_cast(e, "Echoing Decay", [wurm.object_id])
	assert_eq([e.power_of(wurm), e.power_of(twin), e.power_of(angel)], [4, 4, 4], "both Wurms (6/4) are 4/2, the Angel is still 4/4")
	assert_eq([e.toughness_of(wurm), e.toughness_of(angel)], [2, 4])


func test_bouncing_everything_with_that_name() -> void:
	var e := Play.new_game(db)
	var a := Play.put(e, db, 1, BF, "Air Elemental")
	Play.put(e, db, 1, BF, "Air Elemental")
	Play.put(e, db, 1, BF, "Serra Angel")
	_cast(e, "Echoing Truth", [a.object_id])
	assert_eq(Play.count_in(e, HAND, 1, "Air Elemental"), 2)
	assert_eq(Play.count_in(e, BF, 1, "Serra Angel"), 1)


func test_detention_sphere_holds_them_until_it_leaves() -> void:
	var e := Play.new_game(db)
	var a := Play.put(e, db, 1, BF, "Air Elemental")
	Play.put(e, db, 1, BF, "Air Elemental")
	Play.put(e, db, 1, BF, "Serra Angel")
	_cast(e, "Detention Sphere")
	assert_eq(Play.count_in(e, EXILE, 1, "Air Elemental"), 2, "both are exiled")
	assert_eq(Play.count_in(e, BF, 1, "Serra Angel"), 1)
	assert_false(e.state.objects.has(a.object_id) and (e.state.objects[a.object_id] as GameObject).zone == BF)
	var sphere := Play.on_battlefield(e, 0, "Detention Sphere")
	e.state.zones.move(sphere.object_id, GY, 0)
	e.process_zone_events()
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 1, "Air Elemental"), 2, "both come back")


func test_deputy_of_detention_only_takes_that_players() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, BF, "Air Elemental")
	Play.put(e, db, 1, BF, "Air Elemental")
	Play.put(e, db, 0, BF, "Air Elemental")
	_cast(e, "Deputy of Detention")
	assert_eq(Play.count_in(e, EXILE, 1, "Air Elemental"), 2)
	assert_eq(Play.count_in(e, BF, 0, "Air Elemental"), 1, "yours isn't that player's")
	var deputy := Play.on_battlefield(e, 0, "Deputy of Detention")
	e.state.zones.move(deputy.object_id, GY, 0)
	e.process_zone_events()
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 1, "Air Elemental"), 2, "and they return when it leaves")


func test_rise_of_the_dark_realms_takes_both_graveyards() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, GY, "Serra Angel")
	Play.put(e, db, 1, GY, "Air Elemental")
	Play.put(e, db, 1, GY, "Sol Ring")
	_cast(e, "Rise of the Dark Realms")
	var theirs := Play.on_battlefield(e, 0, "Air Elemental")
	assert_true(theirs != null and Play.on_battlefield(e, 0, "Serra Angel") != null, "you control both")
	assert_eq(theirs.owner_id, 1, "though one of them is still the opponent's card")
	assert_eq(Play.count_in(e, GY, 1, "Sol Ring"), 1, "only creatures")


func test_open_the_vaults_gives_each_player_their_own() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, GY, "Sol Ring")
	Play.put(e, db, 1, GY, "Glorious Anthem")
	Play.put(e, db, 1, GY, "Serra Angel")
	_cast(e, "Open the Vaults")
	assert_true(Play.on_battlefield(e, 0, "Sol Ring") != null and Play.on_battlefield(e, 1, "Glorious Anthem") != null)
	assert_eq(Play.count_in(e, GY, 1, "Serra Angel"), 1)


func test_they_gain_haste() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, GY, "Smuggler's Copter")
	Play.put(e, db, 0, GY, "Sol Ring")
	var old := Play.put(e, db, 0, BF, "Darksteel Ingot")
	_cast(e, "Wake the Past")
	var copter := Play.on_battlefield(e, 0, "Smuggler's Copter")
	assert_true(copter != null and e.has_keyword(copter, "Haste") and e.has_keyword(Play.on_battlefield(e, 0, "Sol Ring"), "Haste"))
	assert_false(e.has_keyword(old, "Haste"), "only what came back")
	e.layers.clear_until_eot(e.state)
	assert_false(e.has_keyword(copter, "Haste"))


func test_rally_the_ancestors_for_two() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, GY, "Grizzly Bears")
	Play.put(e, db, 0, GY, "Goblin Piker")
	Play.put(e, db, 0, GY, "Serra Angel")
	Play.put(e, db, 1, GY, "Grizzly Bears")
	_cast(e, "Rally the Ancestors", [], {"x": 2})
	assert_eq([Play.count_in(e, BF, 0, "Grizzly Bears"), Play.count_in(e, BF, 0, "Goblin Piker"), Play.count_in(e, BF, 0, "Serra Angel")], [1, 1, 0])
	assert_eq(Play.count_in(e, BF, 1, "Grizzly Bears"), 0, "not theirs")
	assert_eq(Play.count_in(e, EXILE, 0, "Rally the Ancestors"), 1)
	## one of them died meanwhile; the other is exiled at your next upkeep, an old creature isn't
	Play.put(e, db, 0, BF, "Air Elemental")
	e.state.zones.move(Play.on_battlefield(e, 0, "Goblin Piker").object_id, GY, 0)
	e.state.turn_number += 2
	e.state.step = EngineEnums.Step.UPKEEP
	e.triggers._on_step_begin(e, EngineEnums.Step.UPKEEP, 0)
	Play.resolve(e)
	assert_eq(Play.count_in(e, EXILE, 0, "Grizzly Bears"), 1)
	assert_eq([Play.count_in(e, GY, 0, "Goblin Piker"), Play.count_in(e, BF, 0, "Air Elemental")], [1, 1])


func test_storm_of_souls_makes_little_spirits() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, GY, "Craw Wurm")
	_cast(e, "Storm of Souls")
	var wurm := Play.on_battlefield(e, 0, "Craw Wurm")
	assert_eq([e.power_of(wurm), e.toughness_of(wurm)], [1, 1])
	assert_true(e.has_keyword(wurm, "Flying") and e.layers.has_subtype(e.state, wurm, "Spirit") and e.layers.has_subtype(e.state, wurm, "Wurm"))


func test_pyrrhic_revival_shrinks_everyone() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, GY, "Serra Angel")
	Play.put(e, db, 1, GY, "Air Elemental")
	Play.put(e, db, 1, GY, "Raging Goblin")
	_cast(e, "Pyrrhic Revival")
	assert_eq(e.power_of(Play.on_battlefield(e, 0, "Serra Angel")), 3)
	assert_eq(e.power_of(Play.on_battlefield(e, 1, "Air Elemental")), 3)
	assert_eq(Play.count_in(e, GY, 1, "Raging Goblin"), 1, "a 1/1 comes back as a 0/0 and dies")


func test_bloodline_bidding_brings_back_one_type() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, GY, "Gravedigger")
	Play.put(e, db, 0, GY, "Diregraf Ghoul")
	Play.put(e, db, 0, GY, "Serra Angel")
	for land in ["Swamp"]:
		Play.lands(e, db, 0, land, 8)
	var card := Play.put(e, db, 0, HAND, "Bloodline Bidding")
	assert_true(Play.cast(e, 0, card).ok)
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return "Zombie" if d.candidates.has("Zombie") else null)
	assert_eq([Play.count_in(e, BF, 0, "Gravedigger"), Play.count_in(e, BF, 0, "Diregraf Ghoul"), Play.count_in(e, BF, 0, "Serra Angel")], [1, 1, 0])


func test_soulquake_empties_board_and_graveyards_of_creatures() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Serra Angel")
	Play.put(e, db, 1, GY, "Air Elemental")
	Play.put(e, db, 1, BF, "Sol Ring")
	_cast(e, "Soulquake")
	assert_eq([Play.count_in(e, HAND, 0, "Serra Angel"), Play.count_in(e, HAND, 1, "Air Elemental"), Play.count_in(e, BF, 1, "Sol Ring")], [1, 1, 1])


func test_the_enchanted_creature_deals_the_damage() -> void:
	## Extra Arms on a lifelinker: "it deals 2 damage" is the creature, so you gain 2 life.
	var e := Play.new_game(db)
	var hawk := Play.put(e, db, 0, BF, "Vampire Nighthawk")
	var arms := Play.put(e, db, 0, BF, "Extra Arms")
	arms.attached_to = hawk.object_id
	var life := Play.life(e, 0)
	e.triggers._fire(e, "ATTACKS", hawk, hawk, e.triggers._ctx_for(e, hawk))
	e.priority.give(e.state, 0)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38)
	assert_eq(Play.life(e, 0), life + 2, "lifelink of the enchanted creature")


func test_cycling_gempalm_incinerator() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Goblin Piker")
	Play.put(e, db, 1, BF, "Raging Goblin")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.lands(e, db, 0, "Mountain", 2)
	var gem := Play.put(e, db, 0, HAND, "Gempalm Incinerator")
	var cycled: Array = e.kw.special_actions(0).filter(func(a: GameAction) -> bool: return a.object_id == gem.object_id and str(a.extra.get("special", "")) == "cycle")
	assert_true(cycled.size() == 1 and e.submit(cycled[0]).ok, "cycled")
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 0, "Gempalm Incinerator"), 1)
	assert_eq(Play.count_in(e, GY, 1, "Grizzly Bears") + Play.count_in(e, GY, 1, "Raging Goblin"), 1, "2 damage to one of their creatures")


func test_cyclopean_giant_exiles_itself_from_the_graveyard() -> void:
	var e := Play.new_game(db)
	var giant := Play.put(e, db, 0, BF, "Cyclopean Giant")
	var land := Play.put(e, db, 1, BF, "Forest")
	e.state.zones.move(giant.object_id, GY, 0)
	e.process_zone_events()
	e.priority.give(e.state, 0)
	Play.resolve(e)
	assert_eq(Play.count_in(e, EXILE, 0, "Cyclopean Giant"), 1, "\"Exile ~\" finds the card that died")
	assert_true(e.layers.has_subtype(e.state, land, "Swamp"))


func test_lokis_scepter_dresses_the_stolen_creature() -> void:
	var e := Play.new_game(db)
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_cast(e, "Loki's Scepter")
	assert_eq(angel.controller_id, 0)
	assert_true(e.has_keyword(angel, "Haste") and e.layers.has_subtype(e.state, angel, "Villain"), "the Angel, not the Scepter")
	assert_false(e.layers.has_subtype(e.state, Play.on_battlefield(e, 0, "Loki's Scepter"), "Villain"))


func test_abigales_counters_still_work_on_a_creature_without_abilities() -> void:
	var e := Play.new_game(db)
	var wurm := Play.put(e, db, 0, BF, "Serra Angel")
	_cast(e, "Abigale, Eloquent First-Year")
	assert_false(e.has_keyword(wurm, "Vigilance"), "it lost its own")
	assert_true(e.has_keyword(wurm, "Flying") and e.has_keyword(wurm, "First strike") and e.has_keyword(wurm, "Lifelink"), "counters put on after")
	## the counters go: the abilities they gave go with them
	wurm.counters.erase("flying")
	assert_false(e.has_keyword(wurm, "Flying"))


func test_a_keyword_counter_gives_the_keyword() -> void:
	## CR 122.1b, and what the keyword does: an indestructible counter keeps the creature from being destroyed, a trample counter tramples.
	var e := Play.new_game(db)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_false(e.has_keyword(bear, "Indestructible"))
	e.add_counters(bear, "indestructible", 1)
	e.add_counters(bear, "double strike", 1)
	assert_true(e.has_keyword(bear, "Indestructible") and e.has_keyword(bear, "Double strike"))
	e.destroy_permanent(bear)
	e.sba.check(e)
	assert_eq(Play.count_in(e, BF, 0, "Grizzly Bears"), 1, "destroy does nothing")
	assert_false(e.has_keyword(Play.put(e, db, 0, BF, "Grizzly Bears"), "Double strike"), "only the one with the counter")


func test_counting_cards_by_their_own_name() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, GY, "Accumulated Knowledge")
	Play.put(e, db, 1, GY, "Accumulated Knowledge")
	var had := Play.hand(e, 0)
	_cast(e, "Accumulated Knowledge")
	assert_eq(Play.hand(e, 0), had + 3, "one, and one for each in all graveyards")
	Play.put(e, db, 0, GY, "Goblin Gathering")
	Play.put(e, db, 1, GY, "Goblin Gathering")
	_cast(e, "Goblin Gathering")
	assert_eq(Play.tokens(e, 0), 3, "two plus your one")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, GY, "Growth Cycle")
	Play.put(e, db, 0, GY, "Growth Cycle")
	_cast(e, "Growth Cycle", [bear.object_id])
	assert_eq(e.power_of(bear), 2 + 3 + 4)


func test_demigod_of_revenge_brings_the_others_back() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, GY, "Demigod of Revenge")
	Play.put(e, db, 0, GY, "Serra Angel")
	_cast(e, "Demigod of Revenge")
	assert_eq(Play.count_in(e, BF, 0, "Demigod of Revenge"), 2)
	assert_eq(Play.count_in(e, GY, 0, "Serra Angel"), 1)


func test_any_creature_type_can_be_chosen_and_harm_looks_at_the_opponent() -> void:
	## Engineered Plague: the opponent's Goblins are what you'd name, though you have none; and any other type can be named too.
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	Play.put(e, db, 0, BF, "Serra Angel")
	var goblin := Play.put(e, db, 1, BF, "Raging Goblin")
	Play.lands(e, db, 0, "Swamp", 3)
	var plague := Play.put(e, db, 0, HAND, "Engineered Plague")
	assert_true(Play.cast(e, 0, plague).ok)
	var offered: Array = []
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		offered.assign(d.candidates)
		return null)
	assert_true(offered.size() > 200 and offered.has("Merfolk") and offered.has("Angel"), "every type")
	assert_eq(e.toughness_of(goblin), 0, "the first offered is the opponent's: the Goblin is dead")
	assert_eq(Play.count_in(e, GY, 1, "Raging Goblin"), 1)


func test_a_shield_counter_takes_the_blow_once() -> void:
	## CR 122.1c: damage to it is prevented and the counter goes; "destroy" does nothing and the counter goes.
	var e := Play.new_game(db)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	e.add_counters(bear, "shield", 2)
	e.state.next_damage_event()
	assert_eq(e.damage_object(angel, bear, 4), 0, "no damage is dealt")
	assert_eq(int(bear.counters.get("shield", 0)), 1, "one counter for it")
	assert_false(e.destroy_permanent(bear))
	assert_eq(int(bear.counters.get("shield", 0)), 0, "the other one")
	e.state.next_damage_event()
	assert_true(e.damage_object(angel, bear, 4) == 4, "nothing is left to stop this")
	## lethal damage already on it destroys it by the rules: a shield counter put on afterwards doesn't help
	e.add_counters(bear, "shield", 1)
	e.sba.check(e)
	assert_eq(Play.count_in(e, GY, 0, "Grizzly Bears"), 1, "dead")


func test_two_blockers_take_one_shield_counter_together() -> void:
	var e := Play.new_game(db)
	var angel := Play.put(e, db, 0, BF, "Serra Angel")
	var one := Play.put(e, db, 1, BF, "Grizzly Bears")
	var two := Play.put(e, db, 1, BF, "Grizzly Bears")
	e.add_counters(angel, "shield", 2)
	e.state.next_damage_event()
	e._combat_damage_to_object(one, angel, 2)
	e._combat_damage_to_object(two, angel, 2)
	assert_eq(angel.damage_marked, 0, "all of it is prevented")
	assert_eq(int(angel.counters.get("shield", 0)), 1, "for one counter")
	e.state.next_damage_event()
	e._combat_damage_to_object(two, angel, 2)
	assert_eq(int(angel.counters.get("shield", 0)), 0, "the next damage takes the next one")
