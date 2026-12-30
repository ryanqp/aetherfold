@tool
extends McpTestSuite
## The rules of TailWords / TailEffects and of the static keys read with them, played on the cards that have them.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Edgar Markov", "Inalla, Archmage Ritualist", "Oloro, Ageless Ascetic", "Deep-Sea Kraken", "Derevi, Empyrial Tactician", "Torrent Elemental", "Mister Immortal",
	"K'rrik, Son of Yawgmoth", "Sunglasses of Urza", "Krark's Thumb", "Yasharn, Implacable Earth", "Angel of Jubilation", "Karn's Sylex", "Terror of the Peaks", "Phyrexian Purge",
	"The Golden Throne", "Topography Tracker", "Birgi, God of Storytelling // Harnfel, Horn of Bounty", "Wonder Man, Hollywood Hero", "Carth the Lion", "Eidolon of Obstruction",
	"Cosmos Charger", "Gavi, Nest Warden", "Thick-Skinned Goblin", "New Perspectives", "The Blue Spirit", "Final-Word Phantom", "Floodtide Serpent", "Blood Sun",
	"Hallowed Moonlight", "Primeval Spawn", "Taunt", "Gideon Jura", "Rowan Kenrith", "Wall of Dust", "Sphinx's Decree", "Irencrag Feat", "Mirri, Weatherlight Duelist",
	"Killing Wave", "Cut the Tethers", "Cleansing", "Break the Ice", "Obsidian Charmaw", "Mox Amber", "Meteor Crater", "Corrupted Grafstone", "The Grey Havens", "Doubling Cube",
	"Whipkeeper", "Surrounded by Orcs", "Reverse Polarity", "Prowl, Stoic Strategist // Prowl, Pursuit Vehicle", "Voldaren Bloodcaster // Bloodbat Summoner", "Aegis of the Legion",
	"V.A.T.S.", "Rivals' Duel", "Windgrace's Judgment", "Magma Burst", "Kamahl's Will", "Mana Maze", "Shadow of the Grave", "Case of the Burning Masks", "Hauntwoods Shrieker",
	"Karlov Watchdog", "Needle Drop", "Coalborn Entity", "Fire and Brimstone", "Crown of Doom", "Titan's Presence", "Desperate Plea", "Cut Short", "Ashes of the Abhorrent",
	"Kraken of the Straits", "Interface Ace", "Flowering Lumberknot", "Bitter Downfall", "Goblin Tinkerer"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Swamp", "Wastes", "Shock", "Lightning Bolt", "Serra Angel", "Bonesplitter",
	"Ornithopter", "Divination", "Doom Blade", "Llanowar Elves", "Wind Drake", "Vampire Nighthawk", "Merfolk Looter", "Fugitive Wizard", "Goblin Bomb", "Shadowcloak Vampire",
	"Seal of Fire", "Jace Beleren", "Tuskeri Firewalker", "Barkhide Mauler", "Albino Troll", "Unsummon", "Mind Stone", "Bad River", "Raise the Alarm", "Counterspell",
	"Isamaru, Hound of Konda", "Strip Mine", "Exotic Orchard", "Reflecting Pool", "Uncharted Haven", "Wall of Stone", "Augury Raven", "Phantom Warrior", "Myr Moonvessel", "Tarfire", "Runeclaw Bear", "Fists of Flame"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const COMMAND := EngineEnums.ZoneId.COMMAND
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_tail_lines"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)
	for n in BODIES:
		assert_true(db.definition_for(n) != null, n)


func _no(_d: PlayerDecision) -> Variant:
	return false


## On to the next turn, then to that step of it.
func _next_turn(e: RulesEngine, step: int, answer: Callable = Callable()) -> void:
	if e.state.step == EngineEnums.Step.UPKEEP:
		Play.to_step(e, EngineEnums.Step.DRAW, answer)
	Play.to_step(e, EngineEnums.Step.UPKEEP, answer)
	if step != EngineEnums.Step.UPKEEP:
		Play.to_step(e, step, answer)


## Whether that card is offered to be cast now.
func _can_cast(e: RulesEngine, pid: int, obj: GameObject) -> bool:
	var plan: Dictionary = e.kw.plan(pid, obj, {})
	return e.legal_actions(pid).any(func(a: GameAction) -> bool: return a.kind == GameAction.Kind.CAST_SPELL and a.object_id == obj.object_id) \
		and e.can_afford_spell(pid, obj, plan.cost)


## Player 1 says nothing attacks; what has to attack does anyway (CR 508.1d).
func _none_attack(e: RulesEngine) -> void:
	var none := GameAction.new()
	none.kind = GameAction.Kind.DECLARE_ATTACKERS
	none.player_id = 1
	none.extra = {attackers = []}
	assert_true(e.submit(none).ok)
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)


func _name(o: GameObject) -> String:
	return (o.definition as CardDefinition).name


## Player 1 gets priority (player 0 passes).
func _pass(e: RulesEngine) -> void:
	e.submit(Play.Fixtures.pass_priority(int(e.state.awaiting.get("player_id", e.state.priority_player_id))))


func _mana(e: RulesEngine, obj: GameObject, index: int = 0, extra: Dictionary = {}) -> bool:
	var a := Play.Fixtures.activate_mana(0, obj.object_id, Play.ability(obj, &"MANA", index).ability_id)
	a.extra = extra
	return e.submit(a).ok


func _special(e: RulesEngine, pid: int, obj: GameObject, what: String) -> Array:
	return e.kw.special_actions(pid).filter(func(a: GameAction) -> bool: return a.object_id == obj.object_id and str(a.extra.get("special", "")) == what)


# --- From the command zone and exile ---------------------------------------------------------------------------------------------------------

func test_eminence_works_from_the_command_zone() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 5)
	Play.put(e, db, 0, COMMAND, "Edgar Markov")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Vampire Nighthawk")).ok)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1, "a Vampire token for the Vampire spell")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Doom Blade"), [Play.put(e, db, 1, BF, "Grizzly Bears").object_id]).ok)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1, "not for another spell")


func test_eminence_does_nothing_from_the_graveyard() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 3)
	Play.put(e, db, 0, GRAVEYARD, "Edgar Markov")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Vampire Nighthawk")).ok)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0)


func test_inalla_copies_a_wizard_from_the_command_zone() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 2)
	Play.put(e, db, 0, COMMAND, "Inalla, Archmage Ritualist")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Fugitive Wizard")).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Fugitive Wizard"), 2, "the Wizard and its copy")
	assert_eq(Play.tokens(e, 0), 1)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.tokens(e, 0), 0, "exiled at the end step")


func test_oloro_gains_life_from_the_command_zone_and_the_battlefield() -> void:
	for zone in [COMMAND, BF, GRAVEYARD]:
		var e := Play.new_game(db)
		e.state.active_player_id = 1
		Play.put(e, db, 0, zone, "Oloro, Ageless Ascetic")
		Play.resolve(e, _no)
		Play.to_step(e, EngineEnums.Step.UPKEEP, _no)
		Play.resolve(e, _no)
		assert_eq(Play.life(e, 0), 40 if zone == GRAVEYARD else 42, "zone %d" % zone)


func test_deep_sea_kraken_ticks_down_while_suspended() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 3)
	Play.lands(e, db, 1, "Mountain", 3)
	var kraken := Play.put(e, db, 0, HAND, "Deep-Sea Kraken")
	var ways := _special(e, 0, kraken, "suspend")
	assert_eq(ways.size(), 1)
	assert_true(e.kw.submit_special(ways[0]).ok)
	var away: GameObject = e.state.objects[e.state.zones.get_zone(EXILE, 0).object_ids[0]]
	assert_eq(int(away.counters.get("time", 0)), 9)
	_pass(e)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Shock"), [ME]).ok)
	Play.resolve(e)
	assert_eq(int(away.counters.get("time", 0)), 8, "the opponent cast a spell")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Ornithopter")).ok)
	Play.resolve(e)
	assert_eq(int(away.counters.get("time", 0)), 8, "your own spells don't count")


func test_derevi_comes_in_from_the_command_zone() -> void:
	var e := Play.new_game(db)
	for l in ["Forest", "Plains", "Island", "Swamp"]:
		Play.lands(e, db, 0, l, 1)
	var bird := Play.put(e, db, 0, COMMAND, "Derevi, Empyrial Tactician")
	var here := Play.ability(bird, &"ACTIVATED")
	assert_true(e.legal_actions(0).any(func(a: GameAction) -> bool: return a.object_id == bird.object_id and a.kind == GameAction.Kind.ACTIVATE_ABILITY), "listed as something you can do")
	assert_true(Play.activate(e, 0, bird, here).ok)
	Play.resolve(e, _no)
	var on := Play.on_battlefield(e, 0, "Derevi, Empyrial Tactician")
	assert_true(on != null)
	if on != null:
		Play.lands(e, db, 0, "Forest", 1)
		for l in ["Plains", "Island", "Swamp"]:
			Play.lands(e, db, 0, l, 1)
		assert_false(Play.activate(e, 0, on, Play.ability(on, &"ACTIVATED")).ok, "only while it's in the command zone")


func test_torrent_elemental_from_exile() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 5)
	var fish := Play.put(e, db, 0, EXILE, "Torrent Elemental")
	assert_true(Play.activate(e, 0, fish, Play.ability(fish, &"ACTIVATED")).ok)
	Play.resolve(e)
	var on := Play.on_battlefield(e, 0, "Torrent Elemental")
	assert_true(on != null and on.tapped, "tapped")


func test_mister_immortal_from_the_graveyard_or_exile() -> void:
	for zone in [GRAVEYARD, EXILE]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Forest", 3)
		var man := Play.put(e, db, 0, zone, "Mister Immortal")
		var ok := false
		for i in 2:
			var ab := Play.ability(man, &"ACTIVATED", i)
			ok = ok or (ab != null and Play.activate(e, 0, man, ab).ok)
		assert_true(ok, "zone %d" % zone)
		Play.resolve(e)
		var on := Play.on_battlefield(e, 0, "Mister Immortal")
		assert_true(on != null and on.tapped)


# --- Paying differently ------------------------------------------------------------------------------------------------------------------------

func test_krrik_pays_life_for_black_mana() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "K'rrik, Son of Yawgmoth")
	Play.lands(e, db, 0, "Island", 1)
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Doom Blade"), [bear.object_id]).ok, "{1} from the Island, {B} with life")
	Play.resolve(e)
	assert_eq(Play.count_in(e, GRAVEYARD, 1, "Grizzly Bears"), 1)
	assert_eq(Play.life(e, 0), 38)
	var son := Play.on_battlefield(e, 0, "K'rrik, Son of Yawgmoth")
	assert_eq(int(son.counters.get("+1/+1", 0)), 1, "a black spell")


func test_sunglasses_turn_white_into_red() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 1)
	var bolt := Play.put(e, db, 0, HAND, "Lightning Bolt")
	assert_false(_can_cast(e, 0, bolt))
	Play.put(e, db, 0, BF, "Sunglasses of Urza")
	assert_true(Play.cast(e, 0, bolt, [FACE]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 37)


func test_nobody_pays_life_or_sacrifices() -> void:
	var e := Play.new_game(db)
	var vamp := Play.put(e, db, 0, BF, "Shadowcloak Vampire")
	var seal := Play.put(e, db, 0, BF, "Seal of Fire")
	assert_true(Play.activate(e, 0, vamp, Play.ability(vamp)).ok)
	Play.resolve(e)
	var boar := Play.put(e, db, 1, BF, "Yasharn, Implacable Earth")
	Play.resolve(e, _no)
	assert_false(Play.activate(e, 0, vamp, Play.ability(vamp)).ok, "no paying life")
	assert_false(Play.activate(e, 0, seal, Play.ability(seal), [FACE]).ok, "no sacrificing a nonland permanent")
	e.destroy_permanent(boar)
	Play.put(e, db, 1, BF, "Angel of Jubilation")
	assert_false(Play.activate(e, 0, vamp, Play.ability(vamp)).ok)
	assert_true(Play.activate(e, 0, seal, Play.ability(seal), [FACE]).ok, "only creatures can't be sacrificed")


func test_targeting_terror_of_the_peaks_costs_life() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	var terror := Play.put(e, db, 1, BF, "Terror of the Peaks")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [FACE]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 40, "another target costs nothing more")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [terror.object_id]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 37)
	e.state.players[0].life = 2
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [terror.object_id]).ok, "2 life can't pay 3")


func test_phyrexian_purge_costs_life_for_each_target() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 2)
	Play.lands(e, db, 0, "Mountain", 2)
	var a := Play.put(e, db, 1, BF, "Grizzly Bears")
	var b := Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Wind Drake")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Phyrexian Purge"), [a.object_id, b.object_id]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 34)
	assert_eq([Play.on_battlefield(e, 1, "Grizzly Bears"), Play.on_battlefield(e, 1, "Hill Giant")], [null, null])
	assert_true(Play.on_battlefield(e, 1, "Wind Drake") != null)


func test_the_first_cycling_is_free_with_gavi() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Gavi, Nest Warden")
	var a := Play.put(e, db, 0, HAND, "Barkhide Mauler")
	var b := Play.put(e, db, 0, HAND, "Barkhide Mauler")
	var ways := _special(e, 0, a, "cycle")
	assert_eq(ways.size(), 1, "free, with no land at all")
	assert_true(e.kw.submit_special(ways[0]).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Island"), 1)
	assert_eq(_special(e, 0, b, "cycle").size(), 0, "the second one costs {2}")


func test_seven_cards_make_cycling_free() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "New Perspectives")
	Play.resolve(e)
	var cat := Play.put(e, db, 0, HAND, "Barkhide Mauler")
	assert_eq(_special(e, 0, cat, "cycle").size(), 0, "four cards in hand")
	for i in 3:
		Play.put(e, db, 0, HAND, "Island")
	assert_eq(_special(e, 0, cat, "cycle").size(), 1)


func test_echo_can_be_free() -> void:
	for with in [false, true]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Forest", 2)
		if with:
			Play.put(e, db, 0, BF, "Thick-Skinned Goblin")
		assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Albino Troll")).ok)
		Play.resolve(e)
		for l in e.state.zones.get_zone(BF).object_ids.duplicate():
			if _name(e.state.objects[l]) == "Forest":
				e.state.zones.move(int(l), EXILE, 0)
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		assert_eq(Play.on_battlefield(e, 0, "Albino Troll") != null, with, "with Thick-Skinned Goblin: %s" % str(with))


func test_foretelling_is_cheaper_and_on_any_turn() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 1, "Island", 1)
	var raven := Play.put(e, db, 1, HAND, "Augury Raven")
	_pass(e)
	assert_eq(_special(e, 1, raven, "foretell").size(), 0, "not on player 0's turn")
	e = Play.new_game(db)
	Play.lands(e, db, 1, "Island", 1)
	raven = Play.put(e, db, 1, HAND, "Augury Raven")
	Play.put(e, db, 1, BF, "Cosmos Charger")
	Play.put(e, db, 0, BF, "Ornithopter")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Ornithopter")).ok)
	_pass(e)
	var ways := _special(e, 1, raven, "foretell")
	assert_eq(ways.size(), 1, "for {1}, on an opponent's turn")
	if ways.size() == 1:
		assert_true(e.kw.submit_special(ways[0]).ok)
		assert_eq(Play.count_in(e, EXILE, 1, "Augury Raven"), 1)


# --- Losing, exploring, boasting ----------------------------------------------------------------------------------------------------------------

func test_the_golden_throne_saves_you_once() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 1, "Mountain", 2)
	Play.put(e, db, 0, BF, "The Golden Throne")
	e.state.players[0].life = 2
	_pass(e)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Shock"), [ME]).ok)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), e.state.players[0].lost], [1, false])
	assert_eq(Play.count_in(e, EXILE, 0, "The Golden Throne"), 1)
	_pass(e)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Shock"), [ME]).ok)
	Play.resolve(e)
	assert_true(e.state.players[0].lost, "nothing saves you the second time")


func test_exploring_twice() -> void:
	var e := Play.new_game(db, "Divination")
	Play.lands(e, db, 0, "Forest", 1)
	Play.put(e, db, 0, BF, "Topography Tracker")
	Play.resolve(e)
	var map := Play.on_battlefield(e, 0, "Map")
	assert_true(map != null)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_true(Play.activate(e, 0, map, Play.ability(map), [bear.object_id]).ok)
	Play.resolve(e, _no)
	assert_eq(int(bear.counters.get("+1/+1", 0)), 2, "it explored, then explored again")


func test_boasting_twice_on_your_turn() -> void:
	for with in [false, true]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Mountain", 3)
		var man := Play.put(e, db, 0, BF, "Tuskeri Firewalker")
		if with:
			Play.put(e, db, 0, BF, "Birgi, God of Storytelling // Harnfel, Horn of Bounty")
		assert_eq(Play.combat(e, [man], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
		var boast := Play.ability(man, &"ACTIVATED")
		assert_true(Play.activate(e, 0, man, boast).ok)
		Play.resolve(e)
		assert_eq(Play.activate(e, 0, man, boast).ok, with)
		Play.resolve(e)
		assert_false(Play.activate(e, 0, man, boast).ok)


func test_power_up_one_more_time() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 21)
	var man := Play.put(e, db, 0, BF, "Wonder Man, Hollywood Hero")
	var up := Play.ability(man, &"ACTIVATED")
	assert_true(Play.activate(e, 0, man, up).ok)
	Play.resolve(e)
	assert_true(Play.activate(e, 0, man, up).ok, "an additional time")
	Play.resolve(e)
	assert_false(Play.activate(e, 0, man, up).ok, "but not a third")
	assert_eq(int(man.counters.get("+1/+1", 0)), 4)


# --- Planeswalkers -------------------------------------------------------------------------------------------------------------------------------

func test_loyalty_costs_one_more() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Carth the Lion")
	Play.resolve(e, _no)
	var jace := Play.put(e, db, 0, BF, "Jace Beleren")
	jace.counters["loyalty"] = 3
	assert_true(Play.activate(e, 0, jace, Play.ability(jace, &"ACTIVATED", 1), [ME]).ok)
	Play.resolve(e)
	assert_eq(int(jace.counters["loyalty"]), 3, "−1 with [+1] more is 0")


func test_eidolon_taxes_loyalty_abilities() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, BF, "Eidolon of Obstruction")
	var jace := Play.put(e, db, 0, BF, "Jace Beleren")
	jace.counters["loyalty"] = 3
	assert_false(Play.activate(e, 0, jace, Play.ability(jace, &"ACTIVATED", 0)).ok, "{1} more")
	Play.lands(e, db, 0, "Island", 1)
	assert_true(Play.activate(e, 0, jace, Play.ability(jace, &"ACTIVATED", 0)).ok)
	Play.resolve(e)
	assert_eq(int(jace.counters["loyalty"]), 5)


func test_gideon_draws_the_attack() -> void:
	var e := Play.new_game(db)
	var gideon := Play.put(e, db, 0, BF, "Gideon Jura")
	gideon.counters["loyalty"] = 6
	assert_true(Play.activate(e, 0, gideon, Play.ability(gideon, &"ACTIVATED", 0), [FACE]).ok)
	Play.resolve(e)
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_next_turn(e, EngineEnums.Step.DECLARE_ATTACKERS)
	assert_eq(e.state.active_player_id, 1)
	assert_true(bear != null)
	_none_attack(e)
	assert_eq([int(gideon.counters["loyalty"]), Play.life(e, 0)], [6, 40], "it attacked Gideon, not the player")


func test_rowan_makes_everything_attack_next_turn() -> void:
	var e := Play.new_game(db)
	var rowan := Play.put(e, db, 0, BF, "Rowan Kenrith")
	rowan.counters["loyalty"] = 4
	assert_true(Play.activate(e, 0, rowan, Play.ability(rowan, &"ACTIVATED", 0), [FACE]).ok)
	Play.resolve(e)
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_next_turn(e, EngineEnums.Step.DECLARE_ATTACKERS)
	_none_attack(e)
	assert_true(bear.tapped, "it attacked")
	assert_eq(Play.life(e, 0) + int(rowan.counters["loyalty"]), 44, "somebody took 2")


func test_wall_of_dust_keeps_the_attacker_home_next_turn() -> void:
	var e := Play.new_game(db)
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var wall := Play.put(e, db, 1, BF, "Wall of Dust")
	assert_eq(Play.combat(e, [giant], {giant: wall}), "")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.DECLARE_ATTACKERS)
	assert_eq(e.state.active_player_id, 0)
	assert_true(Play.combat(e, [giant]) != "", "not during that turn")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.DECLARE_ATTACKERS)
	assert_eq(Play.combat(e, [giant]), "", "the turn after that it can")


# --- Casting limits ------------------------------------------------------------------------------------------------------------------------------

func test_irencrag_feat_leaves_one_more_spell() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 4)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Irencrag Feat")).ok)
	Play.resolve(e)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [FACE]).ok, "one more")
	Play.resolve(e)
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [FACE]).ok)


func test_sphinxs_decree_is_about_the_next_turn() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 2)
	Play.lands(e, db, 1, "Mountain", 4)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Sphinx's Decree")).ok)
	Play.resolve(e)
	_pass(e)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Shock"), [ME]).ok, "still this turn")
	Play.resolve(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.state.active_player_id, 1)
	assert_false(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Shock"), [ME]).ok, "not in their next turn")
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Hill Giant")).ok, "a creature is fine")


func test_mana_maze_blocks_the_same_color() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 4)
	Play.lands(e, db, 0, "Island", 4)
	Play.put(e, db, 1, BF, "Mana Maze")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [FACE]).ok)
	Play.resolve(e)
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [FACE]).ok, "red after red")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Fugitive Wizard")).ok, "blue after red")
	Play.resolve(e)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [FACE]).ok, "red after blue")


func test_ashes_of_the_abhorrent() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 6)
	var man := Play.put(e, db, 0, GRAVEYARD, "Mister Immortal")
	Play.put(e, db, 1, BF, "Ashes of the Abhorrent")
	assert_false(Play.activate(e, 0, man, Play.ability(man, &"ACTIVATED", 0)).ok, "a card in a graveyard")
	var out := Play.put(e, db, 0, EXILE, "Mister Immortal")
	assert_true(Play.activate(e, 0, out, Play.ability(out, &"ACTIVATED", 1)).ok, "from exile it still works")


func test_the_blue_spirit_gives_one_flash_creature_a_turn() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 4)
	Play.put(e, db, 0, BF, "The Blue Spirit")
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Grizzly Bears")).ok)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 1, "it entered during combat: draw a card")
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Grizzly Bears")).ok, "only the first")


func test_final_word_phantom_in_the_opponents_end_step() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 1, "Forest", 4)
	Play.put(e, db, 1, BF, "Final-Word Phantom")
	var bear := Play.put(e, db, 1, HAND, "Grizzly Bears")
	_pass(e)
	assert_false(Play.cast(e, 1, bear).ok, "main phase")
	e = Play.new_game(db)
	Play.lands(e, db, 1, "Forest", 4)
	Play.put(e, db, 1, BF, "Final-Word Phantom")
	bear = Play.put(e, db, 1, HAND, "Grizzly Bears")
	Play.to_step(e, EngineEnums.Step.END)
	if int(e.state.awaiting.get("player_id", -1)) == 0:
		_pass(e)
	assert_true(Play.cast(e, 1, bear).ok)


# --- Entering ------------------------------------------------------------------------------------------------------------------------------------

func test_hallowed_moonlight_exiles_what_wasnt_cast() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 6)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Hallowed Moonlight")).ok)
	Play.resolve(e)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Raise the Alarm")).ok)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0, "tokens aren't cast")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Ornithopter")).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Ornithopter") != null, "this one was")


func test_primeval_spawn_has_to_be_paid_for() -> void:
	var e := Play.new_game(db)
	var spawn := Play.put(e, db, 0, GRAVEYARD, "Primeval Spawn")
	e.state.zones.move(spawn.object_id, BF, 0)
	Play.resolve(e)
	assert_eq([Play.count_in(e, BF, 0, "Primeval Spawn"), Play.count_in(e, EXILE, 0, "Primeval Spawn")], [0, 1])
	Play.lands(e, db, 0, "Plains", 6)
	for l in ["Island", "Swamp", "Mountain", "Forest"]:
		Play.lands(e, db, 0, l, 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Primeval Spawn")).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Primeval Spawn"), 1)


func test_blood_sun_leaves_mana_abilities() -> void:
	var e := Play.new_game(db)
	var mine := Play.put(e, db, 0, BF, "Strip Mine")
	Play.put(e, db, 1, BF, "Blood Sun")
	Play.resolve(e)
	var land := Play.put(e, db, 1, BF, "Island")
	assert_false(Play.activate(e, 0, mine, Play.ability(mine, &"ACTIVATED"), [land.object_id]).ok)
	assert_true(_mana(e, mine), "it still makes mana")


# --- Combat --------------------------------------------------------------------------------------------------------------------------------------

func test_floodtide_serpent_returns_an_enchantment() -> void:
	var e := Play.new_game(db)
	var snake := Play.put(e, db, 0, BF, "Floodtide Serpent")
	Play.combat(e, [snake])
	assert_eq(Play.life(e, 1), 40, "no enchantment to return: it stays home")
	e = Play.new_game(db)
	snake = Play.put(e, db, 0, BF, "Floodtide Serpent")
	Play.put(e, db, 0, BF, "Seal of Fire")
	assert_eq(Play.combat(e, [snake]), "")
	assert_eq(Play.count_in(e, HAND, 0, "Seal of Fire"), 1)
	assert_eq(Play.life(e, 1), 36)


func test_mirri_lets_one_creature_block() -> void:
	var e := Play.new_game(db)
	var mirri := Play.put(e, db, 0, BF, "Mirri, Weatherlight Duelist")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var a := Play.put(e, db, 1, BF, "Hill Giant")
	var b := Play.put(e, db, 1, BF, "Wall of Stone")
	assert_true(Play.combat(e, [mirri, bear], {mirri: a, bear: b}) != "", "two blockers")
	var one := GameAction.new()
	one.kind = GameAction.Kind.DECLARE_BLOCKERS
	one.player_id = 1
	one.extra = {blockers = {bear.object_id: [b.object_id]}}
	assert_true(e.submit(one).ok, "one is fine")


func test_mirri_tapped_lets_one_creature_attack() -> void:
	var e := Play.new_game(db)
	var mirri := Play.put(e, db, 1, BF, "Mirri, Weatherlight Duelist")
	mirri.tapped = true
	var a := Play.put(e, db, 0, BF, "Hill Giant")
	var b := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_true(Play.combat(e, [a, b]) != "")
	assert_eq(Play.combat(e, [a]), "")


func test_kraken_of_the_straits_slips_past_small_ones() -> void:
	var e := Play.new_game(db)
	var kraken := Play.put(e, db, 0, BF, "Kraken of the Straits")
	Play.lands(e, db, 0, "Island", 3)
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	assert_false(e.can_block_attacker(bear.object_id, kraken.object_id), "2 is less than 3 Islands")
	assert_true(e.can_block_attacker(giant.object_id, kraken.object_id))


# --- Coins ----------------------------------------------------------------------------------------------------------------------------------------

func test_krarks_thumb_flips_twice() -> void:
	var won := [0, 0]
	for with in 2:
		var e := Play.new_game(db)
		if with == 1:
			Play.put(e, db, 0, BF, "Krark's Thumb")
		for i in 200:
			if e.flip_coin(0):
				won[with] += 1
	assert_true(won[0] > 70 and won[0] < 130, "about half without it: %d" % won[0])
	assert_true(won[1] > 130 and won[1] < 170, "about three in four with it: %d" % won[1])


# --- For each, unless paid -------------------------------------------------------------------------------------------------------------------------

func test_killing_wave_asks_for_each_creature() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0, 1]
	Play.lands(e, db, 0, "Swamp", 3)
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Killing Wave"), [], {"x": 2}).ok)
	var asked := [0]
	Play.resolve(e, func(_d: PlayerDecision) -> Variant:
		asked[0] += 1
		return null if asked[0] == 1 else false)
	assert_eq(asked[0], 2)
	assert_eq(Play.life(e, 1), 38, "paid for one")
	assert_eq(Play.count_in(e, GRAVEYARD, 1, "Grizzly Bears") + Play.count_in(e, GRAVEYARD, 1, "Hill Giant"), 1)


func test_cleansing_lets_any_player_pay() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0, 1]
	Play.lands(e, db, 0, "Plains", 3)
	var mine: Array = e.state.zones.get_zone(BF).object_ids.duplicate()
	var land := Play.put(e, db, 1, BF, "Island")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Cleansing")).ok)
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return null if d.player_id == 1 else false)
	assert_true(Play.on_battlefield(e, 1, "Island") != null, "its player paid")
	assert_true(land != null)
	assert_eq(Play.life(e, 0), 40)
	assert_eq(Play.life(e, 1), 40 - 1 - mine.size(), "and may pay for the others too")


func test_cut_the_tethers() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 4)
	Play.put(e, db, 1, BF, "Phantom Warrior")
	Play.put(e, db, 1, BF, "Eidolon of Obstruction")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Cut the Tethers")).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 1, "Eidolon of Obstruction"), 1, "a Spirit goes back")
	assert_true(Play.on_battlefield(e, 1, "Phantom Warrior") != null)


# --- Mana ------------------------------------------------------------------------------------------------------------------------------------------

func test_break_the_ice_and_obsidian_charmaw_know_colorless_lands() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 2)
	Play.lands(e, db, 0, "Mountain", 2)
	var plain := Play.put(e, db, 1, BF, "Island")
	var strip := Play.put(e, db, 1, BF, "Strip Mine")
	var ice := Play.put(e, db, 0, HAND, "Break the Ice")
	var maw := Play.put(e, db, 0, HAND, "Obsidian Charmaw")
	assert_eq(e.kw.plan(0, maw, {}).cost.generic, 2, "one land that could produce {C}")
	assert_false(Play.cast(e, 0, ice, [plain.object_id]).ok)
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 2)
	strip = Play.put(e, db, 1, BF, "Strip Mine")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Break the Ice"), [strip.object_id]).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, GRAVEYARD, 1, "Strip Mine"), 1)


func test_mana_of_the_colors_around() -> void:
	for row in [["Mox Amber", "Isamaru, Hound of Konda", BF, "Swords", "W"], ["Meteor Crater", "Grizzly Bears", BF, "", "G"], ["Corrupted Grafstone", "Hill Giant", GRAVEYARD, "", "R"],
			["The Grey Havens", "Isamaru, Hound of Konda", GRAVEYARD, "", "W"]]:
		var e := Play.new_game(db)
		var stone := Play.put(e, db, 0, BF, row[0])
		Play.resolve(e, _no)
		stone.tapped = false
		var at := 1 if row[0] == "The Grey Havens" else 0
		_mana(e, stone, at)
		assert_eq((e.mana.pool(0) as ManaPool).total(), 0, "%s: nothing to take a color from" % row[0])
		stone.tapped = false
		Play.put(e, db, 0, row[2], row[1])
		assert_true(_mana(e, stone, at), row[0])
		var pool: ManaPool = e.mana.pool(0)
		assert_eq(int(pool.get(str(row[4]).to_lower())), 1, "%s makes {%s}" % [row[0], row[4]])


func test_mox_amber_wants_a_legendary_creature() -> void:
	var e := Play.new_game(db)
	var mox := Play.put(e, db, 0, BF, "Mox Amber")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_mana(e, mox)
	assert_eq((e.mana.pool(0) as ManaPool).total(), 0, "the Bears aren't legendary")
	mox.tapped = false
	Play.put(e, db, 0, BF, "Jace Beleren").counters["loyalty"] = 3
	assert_true(_mana(e, mox))
	assert_eq(int((e.mana.pool(0) as ManaPool).u), 1)


func test_doubling_cube() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 4)
	Play.lands(e, db, 0, "Island", 2)
	var cube := Play.put(e, db, 0, BF, "Doubling Cube")
	for oid in e.state.zones.get_zone(BF).object_ids.duplicate():
		if _name(e.state.objects[oid]) in ["Mountain", "Island"]:
			e.submit(Play.Fixtures.activate_mana(0, oid))
	assert_true(_mana(e, cube, 0, {auto_pay = true}))
	var pool: ManaPool = e.mana.pool(0)
	assert_eq(int(pool.r) + int(pool.u), 6, "three left, doubled")


# --- Damage counted --------------------------------------------------------------------------------------------------------------------------------

func test_whipkeeper_repeats_the_damage_taken() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	var man := Play.put(e, db, 0, BF, "Whipkeeper")
	var wall := Play.put(e, db, 1, BF, "Wall of Stone")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [wall.object_id]).ok)
	Play.resolve(e)
	assert_true(Play.activate(e, 0, man, Play.ability(man), [wall.object_id]).ok)
	Play.resolve(e)
	assert_eq(wall.damage_marked, 6)


func test_reverse_polarity() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 2)
	e.state.active_player_id = 1
	e.priority.give(e.state, 1)
	var myr := Play.put(e, db, 1, BF, "Myr Moonvessel")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	assert_eq(Play.combat(e, [myr, bear]), "")
	assert_eq(Play.life(e, 0), 37)
	if int(e.state.awaiting.get("player_id", -1)) == 1:
		_pass(e)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Reverse Polarity")).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 39, "twice the 1 from the artifact creature")


func test_needle_drop_and_fire_and_brimstone_need_the_right_target() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 2)
	var wall := Play.put(e, db, 1, BF, "Wall of Stone")
	var drop := Play.put(e, db, 0, HAND, "Needle Drop")
	assert_false(_can_cast(e, 0, drop), "nothing was dealt damage")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [wall.object_id]).ok)
	Play.resolve(e)
	assert_true(Play.cast(e, 0, drop, [wall.object_id]).ok)
	Play.resolve(e)
	assert_eq([wall.damage_marked, Play.hand(e, 0)], [3, 1])
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 5)
	assert_false(_can_cast(e, 0, Play.put(e, db, 0, HAND, "Fire and Brimstone")), "nobody attacked")


func test_coalborn_entity_wants_tokens() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	Play.lands(e, db, 1, "Plains", 2)
	var imp := Play.put(e, db, 0, BF, "Coalborn Entity")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_pass(e)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Raise the Alarm")).ok)
	Play.resolve(e)
	assert_false(Play.activate(e, 0, imp, Play.ability(imp), [bear.object_id]).ok, "not a token")
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	imp = Play.put(e, db, 0, BF, "Coalborn Entity")
	assert_true(Play.activate(e, 0, imp, Play.ability(imp), [FACE]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39)


# --- Tokens, armies, mentors -----------------------------------------------------------------------------------------------------------------------

func test_surrounded_by_orcs_mills_the_armys_power() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 4)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Surrounded by Orcs"), [FACE]).ok)
	Play.resolve(e)
	assert_eq(e.state.zones.get_zone(GRAVEYARD, 1).object_ids.size(), 3)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Ornithopter")).ok)
	Play.resolve(e)
	for oid in e.state.zones.get_zone(BF).object_ids:
		(e.state.objects[oid] as GameObject).tapped = false
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Surrounded by Orcs"), [FACE]).ok)
	Play.resolve(e)
	assert_eq(e.state.zones.get_zone(GRAVEYARD, 1).object_ids.size(), 9, "a 6/6 Army now")


func test_bloodcaster_transforms_at_five_blood() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 2)
	Play.put(e, db, 0, BF, "Voldaren Bloodcaster // Bloodbat Summoner")
	for i in 5:
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		e.destroy_permanent(bear)
		Play.resolve(e)
		assert_eq(Play.count_in(e, BF, 0, "Blood"), i + 1)
		assert_eq(Play.on_battlefield(e, 0, "Voldaren Bloodcaster") == null, i == 4, "after %d Blood" % (i + 1))


func test_aegis_shields_the_student() -> void:
	var e := Play.new_game(db)
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Aegis of the Legion").attached_to = giant.object_id
	assert_eq(Play.combat(e, [giant, bear], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq([int(bear.counters.get("+1/+1", 0)), int(bear.counters.get("shield", 0))], [1, 1])


# --- Cards played out of exile ---------------------------------------------------------------------------------------------------------------------

func test_prowl_draws_when_the_exiled_card_is_played() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 1, "Forest", 2)
	var prowl := Play.put(e, db, 0, BF, "Prowl, Stoic Strategist // Prowl, Pursuit Vehicle")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	bear.tapped = true
	assert_eq(Play.combat(e, [prowl], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	assert_eq(Play.count_in(e, EXILE, 1, "Grizzly Bears"), 1)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.state.active_player_id, 1)
	var hand := Play.hand(e, 0)
	assert_true(Play.cast(e, 1, e.state.objects[e.state.zones.get_zone(EXILE, 1).object_ids[0]]).ok, "its owner may play it")
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), hand + 1)
	assert_true(Play.on_battlefield(e, 0, "Prowl, Stoic Strategist") == null, "converted")


func test_shadow_of_the_grave() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 6)
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	var cat := Play.put(e, db, 0, HAND, "Barkhide Mauler")
	assert_true(e.kw.submit_special(_special(e, 0, cat, "cycle")[0]).ok)
	Play.resolve(e)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shadow of the Grave")).ok)
	Play.resolve(e)
	assert_eq([Play.count_in(e, HAND, 0, "Barkhide Mauler"), Play.count_in(e, HAND, 0, "Hill Giant")], [1, 0])


# --- Targets ---------------------------------------------------------------------------------------------------------------------------------------

func test_vats_takes_creatures_of_one_toughness() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 4)
	var a := Play.put(e, db, 1, BF, "Grizzly Bears")
	var b := Play.put(e, db, 1, BF, "Runeclaw Bear")
	var c := Play.put(e, db, 1, BF, "Hill Giant")
	var gun := Play.put(e, db, 0, HAND, "V.A.T.S.")
	assert_true(Play.cast(e, 0, gun, [a.object_id, b.object_id]).ok)
	Play.resolve(e)
	assert_eq([Play.count_in(e, BF, 1, "Grizzly Bears"), Play.count_in(e, BF, 1, "Runeclaw Bear"), Play.count_in(e, BF, 1, "Hill Giant")], [0, 0, 1])
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 4)
	a = Play.put(e, db, 1, BF, "Grizzly Bears")
	c = Play.put(e, db, 1, BF, "Hill Giant")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "V.A.T.S."), [a.object_id, c.object_id])
	Play.resolve(e)
	assert_eq([Play.count_in(e, BF, 1, "Grizzly Bears"), Play.count_in(e, BF, 1, "Hill Giant")], [0, 1], "nothing left with toughness 2 to add")


func test_rivals_duel() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 4)
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var twin := Play.put(e, db, 1, BF, "Runeclaw Bear")
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Rivals' Duel"), [bear.object_id, twin.object_id]).ok, "both Bears")
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 4)
	bear = Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Rivals' Duel"), [bear.object_id, Play.on_battlefield(e, 1, "Hill Giant").object_id]).ok)
	Play.resolve(e)
	assert_eq([Play.count_in(e, BF, 1, "Grizzly Bears"), Play.count_in(e, BF, 1, "Hill Giant")], [0, 1])


func test_magma_burst_kicked() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 6)
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Magma Burst"), [FACE, bear.object_id], {"kicks": 1}).ok)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), Play.count_in(e, BF, 1, "Grizzly Bears")], [37, 0])


func test_kamahls_will_takes_any_number_of_lands() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	Play.lands(e, db, 0, "Forest", 6)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Kamahl's Will")).ok)
	var picks := [0]
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		if str(d.prompt).contains("mode"):
			return null
		picks[0] += 1
		return null if picks[0] <= 2 else false)
	var grown := 0
	for oid in e.state.zones.get_zone(BF).object_ids:
		if e.is_creature_now(e.state.objects[oid]):
			grown += 1
			assert_eq(e.power_of(e.state.objects[oid]), 1)
			assert_true(e.has_keyword(e.state.objects[oid], "Vigilance"))
	assert_eq(grown, 2, "stopped after two")


func test_titans_presence_and_desperate_plea_compare_power() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 5)
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	assert_eq(db.unread_lines(db.definition_for("Desperate Plea")), [])
	var plea := Play.put(e, db, 0, HAND, "Desperate Plea")
	e.interactive_seats = [0]
	assert_true(Play.cast(e, 0, plea).ok)
	Play.resolve(e, _plea.bind(e, "Grizzly Bears"))
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null, "power 2 is at most the Giant's 3")
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 5)
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	e.interactive_seats = [0]
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Desperate Plea")).ok)
	Play.resolve(e, _plea.bind(e, "Serra Angel"))
	assert_true(Play.on_battlefield(e, 0, "Serra Angel") == null, "4 is more than 3")


## The first mode only, about that card.
func _plea(d: PlayerDecision, e: RulesEngine, wanted: String) -> Variant:
	if str(d.prompt).contains("another mode"):
		return false
	for c in d.candidates:
		if str(d.prompt).contains("target") and _name(e.state.objects[int(c)]) == wanted:
			return c
	return null


func test_lands_that_copy_or_chose_a_color() -> void:
	for row in [["Exotic Orchard", "g"], ["Reflecting Pool", "r"], ["Uncharted Haven", "w"]]:
		var e := Play.new_game(db)
		var land := Play.put(e, db, 0, BF, row[0])
		Play.put(e, db, 0, BF, "Mountain")
		Play.put(e, db, 1, BF, "Forest")
		Play.resolve(e)
		land.tapped = false
		if row[1] == "w":
			land.chosen_color = "W"
		assert_true(e.submit(Play.Fixtures.activate_mana(0, land.object_id)).ok)
		assert_eq(int((e.mana.pool(0) as ManaPool).get(row[1])), 1, row[0])


func test_windgraces_judgment() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 3)
	Play.lands(e, db, 0, "Forest", 2)
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Windgrace's Judgment"), [bear.object_id]).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 1, "Grizzly Bears"), 0)


func test_crown_of_doom_goes_round() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 4)
	var crown := Play.put(e, db, 0, BF, "Crown of Doom")
	assert_false(Play.activate(e, 0, crown, Play.ability(crown), [ME]).ok, "not its owner")
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 4)
	crown = Play.put(e, db, 0, BF, "Crown of Doom")
	assert_true(Play.activate(e, 0, crown, Play.ability(crown), [FACE]).ok)
	Play.resolve(e)
	assert_eq(crown.controller_id, 1)
	assert_true(Play.on_battlefield(e, 1, "Crown of Doom") != null)
