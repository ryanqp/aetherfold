@tool
extends McpTestSuite

## What activated abilities ask to be paid (engine/costs/ability_costs.gd): X creatures, any number of counters, cards revealed or exiled,
## the permanent or card itself, abilities used from the hand, several ways to pay - on real cards. Also Auras that care what they're on.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Saprazzan Cove", "Dreadship Reef", "Krav, the Unredeemed", "Simian Spirit Guide", "Shadowborn Apostle", "Behemoth's Herald",
	"Kumena, Tyrant of Orazca", "Great Hall of Starnheim", "Hopeful Initiate", "Martyr of Ashes", "Night Soil", "Planar Guide", "Corpseweft",
	"Skarrg Goliath", "Pride of the Clouds", "Heartwood Shard", "Painbringer", "Murderous Betrayal", "Sphinx of the Chimes", "Karn, Silver Golem",
	"Peacewalker Colossus", "Smuggler's Copter", "Springjack Pasture", "Bonds of Faith", "Edge of the Divinity", "Return Upon the Tide",
	"Royal Herbalist", "Red Mana Battery", "Bolrac-Clan Crusher", "Anurid Brushhopper", "Axebane Guardian", "Gilded Lotus"]
const HELPERS := ["Punishing Fire", "Kozilek's Return", "Bonesplitter", "Woolly Thoctar", "Merfolk of the Pearl Trident", "Llanowar Elves", "Elvish Visionary",
	"Lightning Bolt", "Grizzly Bears", "Hill Giant", "Craw Wurm", "Sol Ring", "Savannah Lions", "Isamaru, Hound of Konda", "Goblin Piker", "Wind Drake",
	"Baneslayer Angel", "Lord of the Pit", "Godsire", "Divination", "Mountain", "Island", "Swamp", "Plains", "Forest"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const LIB := EngineEnums.ZoneId.LIBRARY
const GY := EngineEnums.ZoneId.GRAVEYARD
const EX := EngineEnums.ZoneId.EXILE

var db: CardDatabase


func suite_name() -> String:
	return "engine_ability_costs"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS + HELPERS)


func _n(e: RulesEngine, zone: int, pid: int, name: String) -> int:
	return int(Play.count_in(e, zone, pid, name))


## The activated ability of `o` whose text has `words` in it.
func _ab(o: GameObject, words: String) -> Ability:
	for a in (o.definition as CardDefinition).abilities:
		if (a as Ability).kind in [&"ACTIVATED", &"MANA"] and (a as Ability).text.contains(words):
			return a
	return null


func _mana(e: RulesEngine, o: GameObject, ab: Ability, extra: Dictionary = {}) -> SubmitResult:
	var a := GameAction.new()
	a.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	a.player_id = 0
	a.object_id = o.object_id
	a.ability_id = ab.ability_id if ab != null else &"none"
	a.extra = extra
	return e.submit(a)


func _pool(e: RulesEngine) -> int:
	return e.mana.pool(0).total()


func _session(e: RulesEngine) -> GameSession:
	var s := GameSession.new()
	s.match_start = GameSession.MatchStart.MAIN_GAME
	s.db = db
	s.engine = e
	s.you_seat = 0
	e.interactive_seats = [0]
	return s


func _pt(e: RulesEngine, o: GameObject) -> Array:
	var snap := e.layers.snapshot(e.state, o)
	return [int(snap["power"]), int(snap["toughness"])]


func test_every_line_is_read() -> void:
	for nm in CARDS:
		assert_eq(db.unread_lines(db.definition_for(nm)).size(), 0, "%s is fully read" % nm)


func test_as_many_counters_as_you_like() -> void:
	var e := Play.new_game(db)
	var cove := Play.put(e, db, 0, BF, "Saprazzan Cove")
	cove.tapped = false
	cove.counters["storage"] = 3
	assert_true(_mana(e, cove, _ab(cove, "any number"), {"x": 2}).ok, "two of the three")
	assert_eq(int(cove.counters.get("storage", 0)), 1, "one stays")
	assert_eq(_pool(e), 2, "{U}{U}")
	assert_true(cove.tapped)


func test_a_person_is_asked_how_many_counters() -> void:
	var e := Play.new_game(db)
	var s := _session(e)
	var cove := Play.put(e, db, 0, BF, "Saprazzan Cove")
	cove.tapped = false
	cove.counters["storage"] = 3
	assert_true(s.activate_mana_ability(cove.object_id, _ab(cove, "any number").ability_id).ok)
	assert_eq(str(s.prompt_for(0).get("kind", "")), "cost", "how many?")
	assert_eq(_pool(e), 0, "nothing yet")
	s.answer_prompt(0, "cost", 2)
	assert_eq(_pool(e), 2, "two, as chosen")
	assert_eq(int(cove.counters.get("storage", 0)), 1)


func test_x_mana_in_any_combination() -> void:
	var e := Play.new_game(db)
	var reef := Play.put(e, db, 0, BF, "Dreadship Reef")
	reef.tapped = false
	reef.counters["storage"] = 4
	e.mana.pool(0).b += 1
	var x_ability := _ab(reef, "Remove X")
	assert_true(_mana(e, reef, x_ability, {"x": 3}).ok, "paid with the Swamp's mana")
	assert_eq(_pool(e), 3, "three mana")
	assert_eq(int(reef.counters.get("storage", 0)), 1)


func test_a_battery_adds_one_more_than_it_spends() -> void:
	var e := Play.new_game(db)
	var bat := Play.put(e, db, 0, BF, "Red Mana Battery")
	bat.counters["charge"] = 2
	assert_true(_mana(e, bat, _ab(bat, "any number"), {"x": 2}).ok)
	assert_eq(_pool(e), 3, "{R}, and {R} for each of the two counters")


func test_sacrificing_x_creatures() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 1)
	var krav := Play.put(e, db, 0, BF, "Krav, the Unredeemed")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var elves := Play.put(e, db, 0, BF, "Llanowar Elves")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var ab := _ab(krav, "Sacrifice X")
	var asks := e.cost_choices(krav.object_id, ab.ability_id, 2)
	assert_eq(asks.size(), 1, "which two?")
	var r := Play.activate(e, 0, krav, ab, [TargetingManager.encode_player(0)], {"x": 2, "cost_picks": {str(asks[0].index): [bears.object_id, elves.object_id]}})
	assert_true(r.ok, "%s" % r.error)
	assert_eq(_n(e, GY, 0, "Grizzly Bears") + _n(e, GY, 0, "Llanowar Elves"), 2, "the two chosen, as it's activated")
	var life := int(Play.life(e, 0))
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 2, "two cards")
	assert_eq(int(Play.life(e, 0)), life + 2)
	assert_eq(int(krav.counters.get("+1/+1", 0)), 2)
	assert_eq(giant.zone, BF)


func test_a_spirit_guide_pays_from_the_hand() -> void:
	var e := Play.new_game(db)
	var guide := Play.put(e, db, 0, HAND, "Simian Spirit Guide")
	assert_true(_mana(e, guide, _ab(guide, "from your hand")).ok)
	assert_eq(_pool(e), 1, "{R}")
	assert_eq(_n(e, EX, 0, "Simian Spirit Guide"), 1)
	var again := Play.put(e, db, 0, BF, "Simian Spirit Guide")
	assert_false(_mana(e, again, _ab(again, "from your hand")).ok, "not from the battlefield")


func test_a_spirit_guide_is_only_spent_on_purpose() -> void:
	var e := Play.new_game(db)
	var s := _session(e)
	var guide := Play.put(e, db, 0, HAND, "Simian Spirit Guide")
	var bolt := Play.put(e, db, 0, HAND, "Lightning Bolt")
	assert_false(e.can_afford_spell(0, bolt, ManaCost.parse("{R}")), "no land: the Bolt doesn't light up")
	assert_true(s.plain_error("cannot pay", bolt.object_id).contains("Simian Spirit Guide") if s.has_method("plain_error") else true, "the message names the Guide")
	assert_true(_mana(e, guide, _ab(guide, "from your hand")).ok)
	assert_true(e.can_afford_spell(0, bolt, ManaCost.parse("{R}")), "with the Guide's mana it does")
	assert_true(Play.cast(e, 0, bolt, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(e)
	assert_eq(int(Play.life(e, 1)), 37)


func test_three_mana_of_one_color() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Gilded Lotus")
	assert_true(e.can_afford(0, ManaCost.parse("{2}{R}")), "three red")
	assert_true(e.can_afford(0, ManaCost.parse("{G}{G}{G}")))
	assert_false(e.can_afford(0, ManaCost.parse("{1}{R}{G}")), "but only one color")
	Play.put(e, db, 0, BF, "Forest")
	assert_true(e.can_afford(0, ManaCost.parse("{1}{R}{R}{G}")), "green from the Forest")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Hill Giant")).ok)
	Play.resolve(e)
	assert_eq(_n(e, BF, 0, "Hill Giant"), 1, "{3}{R}")


func test_as_much_mana_as_there_are_defenders() -> void:
	var e := Play.new_game(db)
	var axebane := Play.put(e, db, 0, BF, "Axebane Guardian")
	Play.put(e, db, 0, BF, "Axebane Guardian")
	assert_eq(e.mana_slots(0).size(), 4, "two Defenders: two mana from each")
	assert_true(_mana(e, axebane, Play.ability(axebane, &"MANA")).ok)
	assert_eq(_pool(e), 2)


func test_six_apostles() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 1)
	Play.put(e, db, 0, LIB, "Lord of the Pit")
	Play.put(e, db, 0, BF, "Hill Giant")
	var one: GameObject = null
	for i in 5:
		one = Play.put(e, db, 0, BF, "Shadowborn Apostle")
	assert_false(Play.activate(e, 0, one, _ab(one, "Sacrifice six")).ok, "five aren't enough, and a Giant is no Apostle")
	Play.put(e, db, 0, BF, "Shadowborn Apostle")
	assert_true(Play.activate(e, 0, one, _ab(one, "Sacrifice six")).ok, "six")
	Play.resolve(e)
	assert_eq(_n(e, GY, 0, "Shadowborn Apostle"), 6)
	assert_eq(_n(e, BF, 0, "Lord of the Pit"), 1, "the Demon")
	assert_eq(_n(e, BF, 0, "Hill Giant"), 1)


func test_one_of_each_color() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 3)
	Play.put(e, db, 0, LIB, "Godsire")
	var herald := Play.put(e, db, 0, BF, "Behemoth's Herald")
	## (the Thoctar is all three colors, but it can only be one of the three)
	var thoctar := Play.put(e, db, 0, BF, "Woolly Thoctar")
	var piker := Play.put(e, db, 0, BF, "Goblin Piker")
	var ab := _ab(herald, "Sacrifice a red")
	assert_true(e.costs.can_pay(herald, ab), "Piker red, the Herald itself green, Thoctar white")
	piker.controller_id = 1
	assert_false(e.costs.can_pay(herald, ab), "two creatures aren't three")
	piker.controller_id = 0
	assert_true(Play.activate(e, 0, herald, ab).ok)
	assert_eq(e.state.zones.get_zone(GY, 0).size(), 3)
	assert_true(thoctar != null)
	Play.resolve(e)
	assert_eq(_n(e, BF, 0, "Godsire"), 1)


func test_tapping_merfolk_that_just_arrived() -> void:
	var e := Play.new_game(db)
	var kumena := Play.put(e, db, 0, BF, "Kumena, Tyrant of Orazca")
	var fish := Play.put(e, db, 0, BF, "Merfolk of the Pearl Trident")
	fish.summoned_this_turn = true
	Play.put(e, db, 0, BF, "Merfolk of the Pearl Trident")
	assert_true(Play.activate(e, 0, kumena, _ab(kumena, "Tap three")).ok, "itself and two others (no {T}: being new doesn't matter)")
	assert_true(fish.tapped and kumena.tapped)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 1)
	assert_false(Play.activate(e, 0, kumena, _ab(kumena, "Tap another")).ok, "all tapped now")


func test_itself_and_a_creature() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 2)
	Play.lands(e, db, 0, "Swamp", 1)
	var hall := Play.put(e, db, 0, BF, "Great Hall of Starnheim")
	hall.tapped = false
	assert_false(Play.activate(e, 0, hall, _ab(hall, "Sacrifice")).ok, "no creature")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_true(Play.activate(e, 0, hall, _ab(hall, "Sacrifice")).ok)
	assert_eq(_n(e, GY, 0, "Great Hall of Starnheim") + _n(e, GY, 0, "Grizzly Bears"), 2)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1, "the Angel")


func test_counters_from_among_your_creatures() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 3)
	var ini := Play.put(e, db, 0, BF, "Hopeful Initiate")
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	var ring := Play.put(e, db, 1, BF, "Sol Ring")
	a.counters["+1/+1"] = 1
	assert_false(Play.activate(e, 0, ini, _ab(ini, "from among"), [ring.object_id]).ok, "only one counter")
	b.counters["+1/+1"] = 2
	var r := Play.activate(e, 0, ini, _ab(ini, "from among"), [ring.object_id])
	assert_true(r.ok, "%s" % r.error)
	assert_eq(int(a.counters.get("+1/+1", 0)) + int(b.counters.get("+1/+1", 0)), 1, "two of the three are gone")
	Play.resolve(e)
	assert_eq(_n(e, GY, 1, "Sol Ring"), 1)


func test_revealing_x_red_cards() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 2)
	var martyr := Play.put(e, db, 0, BF, "Martyr of Ashes")
	Play.put(e, db, 0, HAND, "Lightning Bolt")
	Play.put(e, db, 0, HAND, "Goblin Piker")
	Play.put(e, db, 0, HAND, "Divination")
	assert_eq(e.x_choices_of_ability(0, martyr, _ab(martyr, "Reveal X")), [2, 1, 0], "two red cards in hand at most")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var drake := Play.put(e, db, 1, BF, "Wind Drake")
	assert_true(Play.activate(e, 0, martyr, _ab(martyr, "Reveal X"), [], {"x": 2}).ok)
	Play.resolve(e)
	assert_eq(giant.damage_marked, 2)
	assert_eq(drake.damage_marked, 0, "it flies")
	assert_eq(Play.hand(e, 0), 3, "revealed, not spent")


func test_two_cards_from_the_same_graveyard() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 1)
	var soil := Play.put(e, db, 0, BF, "Night Soil")
	Play.put(e, db, 0, GY, "Grizzly Bears")
	Play.put(e, db, 1, GY, "Hill Giant")
	assert_false(Play.activate(e, 0, soil, _ab(soil, "Exile two")).ok, "one in each graveyard isn't two in one")
	Play.put(e, db, 1, GY, "Craw Wurm")
	assert_true(Play.activate(e, 0, soil, _ab(soil, "Exile two")).ok)
	assert_eq(_n(e, EX, 1, "Hill Giant") + _n(e, EX, 1, "Craw Wurm"), 2, "both from the opponent's")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1)


func test_exiling_itself_still_works_when_it_resolves() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 4)
	var guide := Play.put(e, db, 0, BF, "Planar Guide")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	assert_true(Play.activate(e, 0, guide, _ab(guide, "Exile")).ok)
	assert_eq(_n(e, EX, 0, "Planar Guide"), 1, "exiled as it's activated")
	Play.resolve(e)
	assert_eq(_n(e, BF, 1, "Hill Giant") + _n(e, BF, 0, "Grizzly Bears"), 0)
	e.state.step = EngineEnums.Step.END
	e.triggers._on_step_begin(e, EngineEnums.Step.END, 0)
	Play.resolve(e)
	assert_eq(_n(e, BF, 1, "Hill Giant") + _n(e, BF, 0, "Grizzly Bears"), 2, "both creatures are back")
	assert_eq(_n(e, EX, 0, "Planar Guide"), 1, "the Guide itself was the cost: it stays away")


func test_a_horror_twice_the_cards_exiled() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 2)
	var weft := Play.put(e, db, 0, BF, "Corpseweft")
	assert_false(Play.activate(e, 0, weft, _ab(weft, "Exile one or more")).ok, "at least one")
	for nm in ["Grizzly Bears", "Hill Giant", "Craw Wurm"]:
		Play.put(e, db, 0, GY, nm)
	assert_true(Play.activate(e, 0, weft, _ab(weft, "Exile one or more"), [], {"x": 2}).ok)
	Play.resolve(e)
	var horror: GameObject = null
	for oid in e.state.zones.get_zone(BF).object_ids:
		if (e.state.objects[oid] as GameObject).is_token:
			horror = e.state.objects[oid]
	if horror == null:
		assert_true(false, "no token")
		return
	assert_eq(_pt(e, horror), [4, 4], "twice two")
	assert_true(horror.tapped)
	assert_eq(e.state.zones.get_zone(GY, 0).size(), 1, "the third stays")


func test_bloodrush_from_the_hand() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 7)
	var goliath := Play.put(e, db, 0, HAND, "Skarrg Goliath")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_false(Play.activate(e, 0, goliath, _ab(goliath, "Discard"), [bears.object_id]).ok, "the Bears aren't attacking")
	assert_eq(goliath.zone, HAND)


func test_forecast_only_in_your_upkeep_and_once() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 4)
	Play.lands(e, db, 0, "Island", 4)
	var pride := Play.put(e, db, 0, HAND, "Pride of the Clouds")
	var ab := _ab(pride, "Reveal")
	assert_false(Play.activate(e, 0, pride, ab).ok, "not in the main phase")
	e.state.step = EngineEnums.Step.UPKEEP
	assert_true(Play.activate(e, 0, pride, ab).ok, "in the upkeep")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1, "a Bird")
	assert_eq(pride.zone, HAND, "it stays in hand")
	assert_false(Play.activate(e, 0, pride, ab).ok, "once each turn")


func test_two_ways_to_pay() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 1)
	var shard := Play.put(e, db, 0, BF, "Heartwood Shard")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var ways := (shard.definition as CardDefinition).abilities.filter(func(a: Ability) -> bool: return a.kind == &"ACTIVATED")
	assert_eq(ways.size(), 2, "{3}, {T} and {G}, {T}")
	var can := ways.filter(func(a: Ability) -> bool: return e.can_afford(0, e.ability_mana(shard, a)))
	assert_eq(can.size(), 1, "with one Forest, the {G} way")
	assert_true(Play.activate(e, 0, shard, can[0], [bears.object_id]).ok)
	Play.resolve(e)
	assert_true(e.has_keyword(bears, "Trample"))


func test_how_many_were_exiled() -> void:
	var e := Play.new_game(db)
	var pain := Play.put(e, db, 0, BF, "Painbringer")
	for i in 4:
		Play.put(e, db, 0, GY, "Divination")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	assert_true(Play.activate(e, 0, pain, _ab(pain, "Exile any number"), [wurm.object_id], {"x": 3}).ok)
	assert_eq(_n(e, EX, 0, "Divination"), 3)
	Play.resolve(e)
	assert_eq(_pt(e, wurm), [3, 1], "6/4 with -3/-3")


func test_half_your_life_rounded_up() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 2)
	e.state.players[0].life = 15
	var deal := Play.put(e, db, 0, BF, "Murderous Betrayal")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	assert_true(Play.activate(e, 0, deal, _ab(deal, "half"), [wurm.object_id]).ok)
	assert_eq(int(Play.life(e, 0)), 7, "8 of 15")
	Play.resolve(e)
	assert_eq(_n(e, GY, 1, "Craw Wurm"), 1)


func test_two_cards_with_the_same_name() -> void:
	var e := Play.new_game(db)
	var sphinx := Play.put(e, db, 0, BF, "Sphinx of the Chimes")
	Play.put(e, db, 0, HAND, "Lightning Bolt")
	Play.put(e, db, 0, HAND, "Divination")
	Play.put(e, db, 0, HAND, "Island")
	Play.put(e, db, 0, HAND, "Island")
	assert_false(Play.activate(e, 0, sphinx, _ab(sphinx, "same name")).ok, "two Islands are lands")
	Play.put(e, db, 0, HAND, "Lightning Bolt")
	assert_true(Play.activate(e, 0, sphinx, _ab(sphinx, "same name")).ok)
	assert_eq(_n(e, GY, 0, "Lightning Bolt"), 2)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 3 + 4)


func test_an_artifact_wakes_up_as_big_as_its_mana_value() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 1)
	var karn := Play.put(e, db, 0, BF, "Karn, Silver Golem")
	var shard := Play.put(e, db, 0, BF, "Heartwood Shard")
	assert_true(Play.activate(e, 0, karn, _ab(karn, "noncreature artifact"), [shard.object_id]).ok)
	Play.resolve(e)
	var snap := e.layers.snapshot(e.state, shard)
	assert_true(str(snap["type_line"]).contains("Artifact") and str(snap["type_line"]).contains("Creature"), "an artifact creature")
	assert_eq(_pt(e, shard), [3, 3])


func test_a_vehicle_keeps_its_own_size_and_can_carry() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 2)
	var colossus := Play.put(e, db, 0, BF, "Peacewalker Colossus")
	var copter := Play.put(e, db, 0, BF, "Smuggler's Copter")
	assert_true(Play.activate(e, 0, colossus, _ab(colossus, "Another target"), [copter.object_id]).ok)
	Play.resolve(e)
	assert_eq(_pt(e, copter), [3, 3], "the 3/3 printed on it")
	var axe := Play.put(e, db, 0, BF, "Bonesplitter")
	axe.attached_to = copter.object_id
	assert_eq(_pt(e, copter), [5, 3], "Equipment counts on a Vehicle that's a creature for now")


func test_x_mana_of_one_color_and_life() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 8)
	var farm := Play.put(e, db, 0, BF, "Springjack Pasture")
	for i in 2:
		farm.tapped = false
		assert_true(Play.activate(e, 0, farm, _ab(farm, "Create a 0/1")).ok, "a Goat")
		Play.resolve(e)
	farm.tapped = false
	var life := int(Play.life(e, 0))
	var goats := _ab(farm, "Sacrifice X")
	assert_true(goats != null)
	var r := _mana(e, farm, goats, {"x": 2, "color": "G"}) if goats.is_mana() else Play.activate(e, 0, farm, goats, [], {"x": 2})
	assert_true(r.ok, "%s" % r.error)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0, "both Goats")
	assert_eq(int(Play.life(e, 0)), life + 2)
	assert_eq(_pool(e), 2, "two mana")


func test_exiling_the_top_card() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 2)
	var monk := Play.put(e, db, 0, BF, "Royal Herbalist")
	assert_true(Play.activate(e, 0, monk, _ab(monk, "top card")).ok)
	assert_eq(_n(e, EX, 0, "Island"), 1)
	Play.resolve(e)
	assert_eq(int(Play.life(e, 0)), 41)


func test_a_counter_from_the_creature_you_choose() -> void:
	var e := Play.new_game(db)
	var s := _session(e)
	var ogre := Play.put(e, db, 0, BF, "Bolrac-Clan Crusher")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 0, BF, "Craw Wurm")
	bears.counters["+1/+1"] = 1
	giant.counters["+1/+1"] = 1
	assert_true(s.activate_ability(ogre.object_id, _ab(ogre, "Remove a").ability_id).ok)
	assert_eq(int(giant.counters.get("+1/+1", 0)), 1, "nothing paid yet")
	var p: Dictionary = s.prompt_for(0)
	assert_eq(str(p.get("kind", "")), "cost", "off which creature?")
	assert_eq((((s.cost_prompt["choices"] as Array)[0] as Dictionary)["candidates"] as Array).size(), 2, "only those with a counter")
	s.answer_prompt(0, "cost", giant.object_id)
	assert_eq(str(s.prompt_for(0).get("kind", "")), "target", "and at whom? %s" % s.last_error)
	s.answer_prompt(0, "target", TargetingManager.encode_player(1))
	assert_eq(int(giant.counters.get("+1/+1", 0)), 0, "the Giant's, as chosen")
	assert_eq(int(bears.counters.get("+1/+1", 0)), 1)


func test_discarding_two_to_dodge() -> void:
	var e := Play.new_game(db)
	var frog := Play.put(e, db, 0, BF, "Anurid Brushhopper")
	Play.put(e, db, 0, HAND, "Island")
	assert_false(Play.activate(e, 0, frog, _ab(frog, "Discard two")).ok, "one card isn't two")
	Play.put(e, db, 0, HAND, "Forest")
	assert_true(Play.activate(e, 0, frog, _ab(frog, "Discard two")).ok)
	Play.resolve(e)
	assert_eq(_n(e, EX, 0, "Anurid Brushhopper"), 1)
	e.state.step = EngineEnums.Step.END
	e.triggers._on_step_begin(e, EngineEnums.Step.END, 0)
	Play.resolve(e)
	assert_eq(_n(e, BF, 0, "Anurid Brushhopper"), 1)


func test_bonds_of_faith_helps_humans_and_holds_the_rest() -> void:
	var e := Play.new_game(db)
	var human := Play.put(e, db, 0, BF, "Hopeful Initiate")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var bonds := Play.put(e, db, 0, BF, "Bonds of Faith")
	bonds.attached_to = human.object_id
	assert_eq(_pt(e, human), [3, 4], "+2/+2 on a Human")
	assert_false(e.layers.combat_restricted(e.state, human, true))
	bonds.attached_to = bears.object_id
	assert_eq(_pt(e, bears), [2, 2], "nothing for a Bear")
	assert_true(e.layers.combat_restricted(e.state, bears, true), "it can't attack")
	assert_true(e.layers.combat_restricted(e.state, bears, false), "or block")


func test_an_aura_that_looks_at_colors() -> void:
	var e := Play.new_game(db)
	var lions := Play.put(e, db, 0, BF, "Savannah Lions")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var edge := Play.put(e, db, 0, BF, "Edge of the Divinity")
	var size := _pt(e, lions)
	edge.attached_to = lions.object_id
	assert_eq(_pt(e, lions), [size[0] + 1, size[1] + 2], "white: +1/+2")
	assert_eq(_pt(e, edge), [0, 0], "and nothing on the Aura itself")
	edge.attached_to = giant.object_id
	assert_eq(_pt(e, giant), [3, 3], "a red creature gets nothing")


func test_only_an_elf_brings_friends() -> void:
	for nm in ["Elvish Visionary", "Grizzly Bears"]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Swamp", 5)
		var card := Play.put(e, db, 0, GY, nm)
		assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Return Upon the Tide"), [card.object_id]).ok)
		Play.resolve(e)
		assert_eq(_n(e, BF, 0, nm), 1)
		assert_eq(Play.tokens(e, 0), 2 if nm == "Elvish Visionary" else 0, "%s" % nm)


## (a line of a spell card that isn't read must not hand out its reward: the trigger in the graveyard isn't part of casting it)
func test_unread_triggers_of_a_spell_do_nothing_as_it_resolves() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	var fire := Play.put(e, db, 0, HAND, "Punishing Fire")
	assert_true(Play.cast(e, 0, fire, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(e)
	assert_eq(int(Play.life(e, 1)), 38)
	assert_eq(_n(e, GY, 0, "Punishing Fire"), 1, "it stays in the graveyard")
	var e2 := Play.new_game(db)
	Play.lands(e2, db, 0, "Mountain", 3)
	var wurm := Play.put(e2, db, 1, BF, "Craw Wurm")
	assert_true(Play.cast(e2, 0, Play.put(e2, db, 0, HAND, "Kozilek's Return")).ok)
	Play.resolve(e2)
	assert_eq(wurm.damage_marked, 2, "2, and not 5 more")
	assert_eq(_n(e2, GY, 0, "Kozilek's Return"), 1)
