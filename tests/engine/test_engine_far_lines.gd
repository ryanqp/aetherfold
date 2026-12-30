@tool
extends McpTestSuite
## The rules of FarWords / FarEffects and of the static keys read with them, played on the cards that have them.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Chatterfang, Squirrel General", "Xorn", "Peregrin Took", "Delney, Streetwise Lookout", "Harmonic Prodigy", "Whirlwind Denial", "Celeborn the Wise",
	"Porphyry Nodes", "Wretched Banquet", "Palace Jailer", "Chancellor of the Spires", "Chancellor of the Tangle", "Psychic Purge", "Gaea's Blessing", "Polukranos, Unchained",
	"Shimatsu the Bloodcloaked", "Mask of Griselbrand", "Zilortha, Strength Incarnate", "Phyrexian Dreadnought", "Averna, the Chaos Bloom", "Retriever Phoenix",
	"Dispersal Shield", "Eerie Ultimatum", "Desecrator Hag", "Witch-king, Bringer of Ruin", "Paranormal Analyst", "Riftsweeper", "Harvest Wurm", "Winnow", "Temporal Extortion",
	"Lumbering Battlement", "The Moment", "Primitive Etchings", "Waylay", "Fires of Invention"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Swamp", "Shock", "Lightning Bolt", "Raise the Alarm", "Doubling Season", "Relentless Advance",
	"Rootborn Defenses", "Strike It Rich", "Doomed Traveler", "Cloudkin Seer", "Preordain", "Mind Rot", "Wall of Stone", "Barkhide Mauler", "Bloodbraid Elf", "Igneous Inspiration", "Doom Blade",
	"Hag Hedge-Mage", "Disenchant", "Demystify"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_far_lines"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)
	for n in BODIES:
		assert_true(db.definition_for(n) != null, n)


## A game with five of each basic land for both.
func _game(library_card: String = "Island") -> RulesEngine:
	var e := Play.new_game(db, library_card)
	e.cards = db
	for land in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
		Play.lands(e, db, 0, land, 5)
		Play.lands(e, db, 1, land, 5)
	return e


## Forgets the triggers that are waiting (what came in was only put there).
func _quiet(e: RulesEngine) -> void:
	e.process_zone_events()
	(e.state.stack as MagicStack).entries.clear()


func _tokens(e: RulesEngine, pid: int) -> Array:
	return e.state.objects.values().filter(func(o: GameObject) -> bool: return o != null and o.zone == BF and o.is_token and o.controller_id == pid)


func _named(e: RulesEngine, pid: int, word: String) -> int:
	return _tokens(e, pid).filter(func(o: GameObject) -> bool: return (o.definition as CardDefinition).name == word).size()


func _next_turn(e: RulesEngine, step: int, answer: Callable = Callable()) -> void:
	if e.state.step == EngineEnums.Step.UPKEEP:
		Play.to_step(e, EngineEnums.Step.DRAW, answer)
	Play.to_step(e, EngineEnums.Step.UPKEEP, answer)
	if step != EngineEnums.Step.UPKEEP:
		Play.to_step(e, step, answer)


func test_tokens_plus_others() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Chatterfang, Squirrel General")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Raise the Alarm")).ok)
	Play.resolve(e)
	assert_eq(_named(e, 0, "Soldier"), 2)
	assert_eq(_named(e, 0, "Squirrel"), 2)
	## a food for each time, not for each token
	e = _game()
	Play.put(e, db, 0, BF, "Peregrin Took")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Raise the Alarm"))
	Play.resolve(e)
	assert_eq(_named(e, 0, "Food"), 1)
	assert_eq(Play.tokens(e, 0), 3)
	## only Treasure tokens get one more Treasure
	e = _game()
	Play.put(e, db, 0, BF, "Xorn")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Raise the Alarm"))
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 2)
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Strike It Rich"))
	Play.resolve(e)
	assert_eq(_named(e, 0, "Treasure"), 2)


func test_tokens_of_keyword_actions() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Chatterfang, Squirrel General")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Relentless Advance"))
	Play.resolve(e)
	assert_eq(_named(e, 0, "Squirrel"), 1)
	assert_eq(Play.tokens(e, 0), 2)
	## populate: a copy of that Squirrel, and one more with it
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Rootborn Defenses"), [], {"choice": 0})
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 4)
	## and twice as many with Doubling Season
	e = _game()
	Play.put(e, db, 0, BF, "Doubling Season")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Raise the Alarm"))
	Play.resolve(e)
	assert_eq(_named(e, 0, "Soldier"), 4)
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Rootborn Defenses"))
	Play.resolve(e)
	assert_eq(_named(e, 0, "Soldier"), 6)


func test_triggers_an_additional_time() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Delney, Streetwise Lookout")
	var small := Play.put(e, db, 0, BF, "Doomed Traveler")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [small.object_id])
	Play.resolve(e)
	assert_eq(_named(e, 0, "Spirit"), 2)
	e = _game()
	Play.put(e, db, 0, BF, "Harmonic Prodigy")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Cloudkin Seer"))
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 2)


func test_whirlwind_denial() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 1, "Mountain", 1)
	Play.lands(e, db, 0, "Island", 3)
	e.submit(Play.Fixtures.pass_priority(0))
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Lightning Bolt"), [ME]).ok)
	e.submit(Play.Fixtures.pass_priority(1))
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Whirlwind Denial")).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 40)
	assert_eq(Play.count_in(e, GRAVEYARD, 1, "Lightning Bolt"), 1)


func test_scry_counts_the_cards() -> void:
	var e := _game()
	var elf := Play.put(e, db, 0, BF, "Celeborn the Wise")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Preordain"))
	Play.resolve(e)
	assert_eq([e.power_of(elf), e.toughness_of(elf)], [5, 5])


func test_the_least_power() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Porphyry Nodes")
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 1, "Grizzly Bears"), 1)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 1, "Grizzly Bears"), 0)
	assert_eq(Play.count_in(e, BF, 0, "Hill Giant"), 1)
	e = _game()
	var big := Play.put(e, db, 1, BF, "Hill Giant")
	var weak := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Wretched Banquet"), [big.object_id])
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 1, "Hill Giant"), 1)
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Wretched Banquet"), [weak.object_id])
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Grizzly Bears"), 0)


func test_the_defending_player_sacrifices_the_weakest() -> void:
	var e := _game()
	var king := Play.put(e, db, 0, BF, "Witch-king, Bringer of Ruin")
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	assert_eq(Play.combat(e, [king]), "")
	assert_eq(Play.count_in(e, BF, 1, "Grizzly Bears"), 0)
	assert_eq(Play.count_in(e, BF, 1, "Hill Giant"), 1)


func test_jailed_until_the_crown_moves() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Grizzly Bears")
	var bears: GameObject = Play.on_battlefield(e, 1, "Grizzly Bears")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Palace Jailer"))
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return bears.object_id if d.candidates.has(bears.object_id) else null)
	assert_eq(e.state.monarch_id, 0)
	assert_eq(Play.count_in(e, EXILE, 1, "Grizzly Bears"), 1)
	e.set_monarch(1)
	assert_eq(Play.count_in(e, BF, 1, "Grizzly Bears"), 1)
	assert_eq(e.state.till_monarch.size(), 0)


func test_opening_hands() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, HAND, "Chancellor of the Spires")
	assert_eq(e.executor.FarEffects.opening(e).size(), 1)
	Play.resolve(e)
	assert_eq(e.library_size(1), 3)
	assert_eq(e.library_size(0), 10)
	## the other player's first main phase comes a turn later
	e = Play.new_game(db)
	Play.put(e, db, 1, HAND, "Chancellor of the Tangle")
	assert_eq(e.executor.FarEffects.opening(e).size(), 1)
	assert_true((e.state.stack as MagicStack).is_empty())
	assert_eq(e.state.delayed.size(), 1)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.state.delayed.size(), 0)


func test_a_sorcerys_own_triggers() -> void:
	var e := _game()
	Play.put(e, db, 0, HAND, "Psychic Purge")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	for oid in e.state.zones.get_zone(HAND, 1).object_ids.duplicate():
		e.state.zones.move(oid, LIBRARY, 1)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Mind Rot"), [ME]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 35)
	## put into the graveyard from the library
	e = _game()
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	var spell := Play.put(e, db, 0, LIBRARY, "Gaea's Blessing")
	e.state.zones.move(spell.object_id, GRAVEYARD, 0)
	Play.resolve(e)
	assert_eq(e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size(), 0)
	assert_eq(e.library_size(0), 12)


func test_enters_with_as_many() -> void:
	var e := _game()
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Polukranos, Unchained"))
	Play.resolve(e)
	assert_eq(int(Play.on_battlefield(e, 0, "Polukranos, Unchained").counters.get("+1/+1", 0)), 6)
	e = _game()
	for _i in 6:
		Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	var back := Play.put(e, db, 0, GRAVEYARD, "Polukranos, Unchained")
	assert_true(Play.cast(e, 0, back, [], {"mode": "escape"}).ok)
	Play.resolve(e)
	assert_eq(int(Play.on_battlefield(e, 0, "Polukranos, Unchained").counters.get("+1/+1", 0)), 12)
	## Shimatsu: what is sacrificed as it enters
	e = _game()
	e.interactive_seats = [0]
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shimatsu the Bloodcloaked"))
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return bears.object_id if d.candidates.has(bears.object_id) else false)
	var demon: GameObject = Play.on_battlefield(e, 0, "Shimatsu the Bloodcloaked")
	assert_true(demon != null)
	assert_eq(e.power_of(demon), 1)
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Grizzly Bears"), 1)


func test_pays_life_for_its_power() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var bears := Play.put(e, db, 0, BF, "Hill Giant")
	var mask := Play.put(e, db, 0, BF, "Mask of Griselbrand")
	mask.attached_to = bears.object_id
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [bears.object_id])
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 37)
	assert_eq(Play.hand(e, 0), 3)


func test_lethal_by_power() -> void:
	var e := _game()
	var king := Play.put(e, db, 0, BF, "Zilortha, Strength Incarnate")
	var wall := Play.put(e, db, 0, BF, "Wall of Stone")
	var foe := Play.put(e, db, 1, BF, "Wall of Stone")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [king.object_id])
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Zilortha, Strength Incarnate") != null)
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [wall.object_id])
	Play.resolve(e)
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Wall of Stone"), 1)
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [foe.object_id])
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 1, "Wall of Stone") != null)


func test_unless_total_power() -> void:
	var e := _game()
	e.interactive_seats = [0]
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Phyrexian Dreadnought"))
	Play.resolve(e)
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Phyrexian Dreadnought"), 1)
	assert_eq(Play.count_in(e, BF, 0, "Hill Giant"), 1)
	for _i in 3:
		Play.put(e, db, 0, BF, "Barkhide Mauler")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Phyrexian Dreadnought"))
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Phyrexian Dreadnought"), 1)
	assert_eq(Play.count_in(e, BF, 0, "Barkhide Mauler"), 0)


func test_a_land_as_you_cascade() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Averna, the Chaos Bloom")
	var lib: Zone = e.state.zones.get_zone(LIBRARY, 0)
	for n in ["Grizzly Bears", "Forest"]:
		var c := Play.put(e, db, 0, LIBRARY, n)
		lib.object_ids.erase(c.object_id)
		lib.object_ids.push_front(c.object_id)
	var forests := Play.count_in(e, BF, 0, "Forest")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Bloodbraid Elf"))
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Forest"), forests + 1)
	assert_eq(Play.count_in(e, BF, 0, "Grizzly Bears"), 1)


func test_learning_from_the_graveyard() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Retriever Phoenix")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Igneous Inspiration"), [FACE])
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Retriever Phoenix"), 1)


func test_counters_only_what_is_small_enough() -> void:
	for row in [["Grizzly Bears", 37], ["Hill Giant", 40]]:
		var e := _game()
		Play.put(e, db, 0, BF, str(row[0]))
		e.submit(Play.Fixtures.pass_priority(0))
		## (Igneous Inspiration costs three: Grizzly Bears aren't enough, a Hill Giant is)
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		Play.cast(e, 1, Play.put(e, db, 1, HAND, "Igneous Inspiration"), [ME])
		e.submit(Play.Fixtures.pass_priority(1))
		var top := ((e.state.stack as MagicStack).entries[-1] as StackEntry).stack_id
		assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Dispersal Shield"), [top]).ok)
		Play.resolve(e)
		assert_eq(Play.life(e, 0), int(row[1]), str(row[0]))


func test_back_from_the_graveyard() -> void:
	var e := _game()
	for n in ["Grizzly Bears", "Grizzly Bears", "Hill Giant", "Shock"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Eerie Ultimatum"))
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Grizzly Bears"), 1)
	assert_eq(Play.count_in(e, BF, 0, "Hill Giant"), 1)
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Shock"), 1)
	e = _game()
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Desecrator Hag"))
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Hill Giant"), 1)
	assert_eq(Play.count_in(e, HAND, 0, "Grizzly Bears"), 0)


func test_unless_a_land_comes_back() -> void:
	var e := _game()
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Harvest Wurm"))
	Play.resolve(e)
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Harvest Wurm"), 1)
	e = _game()
	e.interactive_seats = [0]
	Play.put(e, db, 0, GRAVEYARD, "Forest")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Harvest Wurm"))
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Harvest Wurm"), 1)
	assert_eq(Play.count_in(e, HAND, 0, "Forest"), 1)


func test_exiled_card_home() -> void:
	var e := _game()
	var gone := Play.put(e, db, 1, EXILE, "Grizzly Bears")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Riftsweeper"))
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return gone.object_id if d.candidates.has(gone.object_id) else null)
	assert_eq(Play.count_in(e, LIBRARY, 1, "Grizzly Bears"), 1)


func test_another_of_the_same_name() -> void:
	var e := _game()
	var one := Play.put(e, db, 1, BF, "Hill Giant")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Winnow"), [one.object_id])
	Play.resolve(e)
	assert_eq(one.zone, BF)
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Winnow"), [one.object_id])
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 1, "Hill Giant"), 0)


func test_half_their_life() -> void:
	var e := _game()
	e.interactive_seats = [1]
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Temporal Extortion"))
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 20)
	assert_eq(Play.life(e, 0), 40)
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Temporal Extortion"), 1)


func test_until_it_leaves() -> void:
	var e := _game()
	e.interactive_seats = [0]
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lumbering Battlement"))
	Play.resolve(e)
	var beast: GameObject = Play.on_battlefield(e, 0, "Lumbering Battlement")
	assert_eq(Play.count_in(e, BF, 0, "Grizzly Bears"), 0)
	assert_eq(e.power_of(beast), 6)
	e.destroy_permanent(beast)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Grizzly Bears"), 1)


func test_phased_out_as_long_as() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var clock := Play.put(e, db, 0, BF, "The Moment")
	assert_true(Play.activate(e, 0, clock, Play.ability(clock), [bears.object_id]).ok)
	Play.resolve(e)
	assert_true(bears.phased_out)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_true(bears.phased_out)
	e.destroy_permanent(clock)
	Play.resolve(e)
	e.sba.check(e)
	assert_false(bears.phased_out)
	assert_eq(Play.count_in(e, BF, 0, "Grizzly Bears"), 1)


func test_the_first_card_drawn() -> void:
	for row in [["Grizzly Bears", 2], ["Island", 1]]:
		var e := _game(str(row[0]))
		Play.put(e, db, 0, BF, "Primitive Etchings")
		_next_turn(e, EngineEnums.Step.UPKEEP)
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		assert_eq(Play.hand(e, 0), int(row[1]), str(row[0]))


func test_until_the_cleanup_step() -> void:
	var e := _game()
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Waylay"))
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 3)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 3)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.tokens(e, 0), 0)


func test_two_spells_on_your_turn() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Fires of Invention")
	for i in 3:
		var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [FACE])
		assert_eq(r.ok, i < 2, str(i))
		if r.ok:
			Play.resolve(e)
