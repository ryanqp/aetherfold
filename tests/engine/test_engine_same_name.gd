@tool
extends McpTestSuite
## "with the same name as ...": cards, permanents and spells compared by name (Query.named_like, CR 201.2).

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Guardian Project", "Circle of Confinement", "Invader Parasite", "Extraplanar Lens", "Mechanized Production", "Echoing Return",
	"Rat King, Verminister", "Legions to Ashes", "Infernal Tutor", "Assembly Hall", "Mindreaver", "The Apprentice's Folly", "Circu, Dimir Lobotomist",
	"Cylian Sunsinger", "Cornered Market", "Evil Twin"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Vampire Nighthawk", "Mountain", "Island", "Swamp", "Forest", "Plains", "Shock", "Lightning Bolt", "Strip Mine",
	"Ornithopter", "Rat Colony", "Relentless Rats", "Raise the Alarm", "Solemn Simulacrum", "Giant Growth"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const FACE := TargetingManager.PLAYER_ID_BASE + 1

var db


func suite_name() -> String:
	return "engine_same_name"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


func _count(e, pid: int, card_name: String) -> int:
	return Play.count_in(e, BF, pid, card_name)


func test_guardian_project_only_for_new_names() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Guardian Project")
	Play.resolve(e)
	var cards: int = Play.hand(e, 0)
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), cards + 1, "the first of its name")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), cards + 1, "another one is there")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), cards + 1, "one lies in the graveyard")
	Play.put(e, db, 0, BF, "Vampire Nighthawk")
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), cards + 2, "a creature card with another name in the graveyard doesn't matter")


func test_invader_parasite_watches_that_land() -> void:
	var e = Play.new_game(db)
	var land = Play.put(e, db, 1, BF, "Mountain")
	Play.put(e, db, 0, BF, "Invader Parasite")
	Play.resolve(e, func(d): return [land.object_id])
	assert_eq(_count(e, 1, "Mountain"), 0)
	Play.put(e, db, 1, BF, "Island")
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 40)
	Play.put(e, db, 1, BF, "Mountain")
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38)
	Play.put(e, db, 0, BF, "Mountain")
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38, "only an opponent's land")


func test_extraplanar_lens_doubles_that_land() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 3)
	Play.lands(e, db, 0, "Plains", 1)
	Play.put(e, db, 0, BF, "Extraplanar Lens")
	var forest = Play.on_battlefield(e, 0, "Forest")
	Play.resolve(e, func(d): return [forest.object_id])
	assert_eq(_count(e, 0, "Forest"), 2)
	assert_true(e.can_afford(0, ManaCost.parse("{G}{G}{G}{G}{W}")))
	assert_false(e.can_afford(0, ManaCost.parse("{G}{G}{G}{G}{W}{W}")))


func test_mechanized_production_wins_with_eight() -> void:
	for n in [6, 7]:
		var e = Play.new_game(db)
		var thopter = Play.put(e, db, 0, BF, "Ornithopter")
		for i in n - 1:
			Play.put(e, db, 0, BF, "Ornithopter")
		Play.put(e, db, 0, BF, "Solemn Simulacrum")
		Play.resolve(e)
		var aura = Play.put(e, db, 0, BF, "Mechanized Production")
		aura.attached_to = thopter.object_id
		Play.resolve(e)
		for step in [EngineEnums.Step.END, EngineEnums.Step.UPKEEP, EngineEnums.Step.END, EngineEnums.Step.UPKEEP, EngineEnums.Step.DRAW]:
			if e.state.mode != EngineEnums.EngineMode.GAME_OVER:
				Play.to_step(e, step)
		assert_eq(e.state.mode == EngineEnums.EngineMode.GAME_OVER, n == 7, "%d and the new one" % n)


func test_echoing_return_takes_them_all() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 1)
	var one = Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 1, GRAVEYARD, "Grizzly Bears")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Echoing Return"), [one.object_id]).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Grizzly Bears"), 2)
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Hill Giant"), 1)
	assert_eq(Play.count_in(e, GRAVEYARD, 1, "Grizzly Bears"), 1)


func test_rat_king_brings_back_the_colony() -> void:
	var e = Play.new_game(db)
	var king = Play.put(e, db, 0, BF, "Rat King, Verminister")
	king.summoned_this_turn = false
	var colony := []
	for i in 3:
		colony.append(Play.put(e, db, 0, BF, "Rat Colony").object_id)
	var one = Play.put(e, db, 0, GRAVEYARD, "Relentless Rats")
	Play.put(e, db, 0, GRAVEYARD, "Relentless Rats")
	assert_true(Play.activate(e, 0, king, Play.ability(king), [one.object_id], {"cost_picks": {"1": colony}}).ok)
	Play.resolve(e)
	assert_eq(_count(e, 0, "Relentless Rats"), 2)
	assert_eq(_count(e, 0, "Rat Colony"), 0)
	assert_true(Play.on_battlefield(e, 0, "Relentless Rats").tapped)


func test_legions_to_ashes_takes_the_tokens() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 1, "Plains", 2)
	Play.put(e, db, 1, BF, "Grizzly Bears")
	e.state.active_player_id = 0
	Play.lands(e, db, 0, "Swamp", 2)
	Play.lands(e, db, 0, "Plains", 3)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Raise the Alarm")).ok)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 2)
	for id in e.state.zones.get_zone(BF).object_ids:
		if e.state.objects[id].is_token:
			e.state.objects[id].controller_id = 1
	var soldier: int = e.state.zones.get_zone(BF).object_ids.filter(func(i) -> bool: return e.state.objects[i].is_token)[0]
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Legions to Ashes"), [soldier]).ok)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 1), 0)
	assert_eq(_count(e, 1, "Grizzly Bears"), 1)


func test_assembly_hall_finds_another() -> void:
	var e = Play.new_game(db, "Grizzly Bears")
	Play.lands(e, db, 0, "Forest", 4)
	var hall = Play.put(e, db, 0, BF, "Assembly Hall")
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	Play.put(e, db, 0, HAND, "Shock")
	var before: int = Play.count_in(e, EngineEnums.ZoneId.LIBRARY, 0, "Grizzly Bears")
	assert_true(Play.activate(e, 0, hall, Play.ability(hall)).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Grizzly Bears"), 2)
	assert_eq(Play.count_in(e, EngineEnums.ZoneId.LIBRARY, 0, "Grizzly Bears"), before - 1)
	## a card nobody else is like: nothing is found
	e = Play.new_game(db, "Grizzly Bears")
	Play.lands(e, db, 0, "Forest", 4)
	hall = Play.put(e, db, 0, BF, "Assembly Hall")
	Play.put(e, db, 0, HAND, "Hill Giant")
	assert_true(Play.activate(e, 0, hall, Play.ability(hall)).ok)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 1)


func test_infernal_tutor_both_ways() -> void:
	for empty in [false, true]:
		var e = Play.new_game(db, "Shock")
		Play.lands(e, db, 0, "Swamp", 2)
		var spell = Play.put(e, db, 0, HAND, "Infernal Tutor")
		if not empty:
			Play.put(e, db, 0, HAND, "Hill Giant")
		assert_true(Play.cast(e, 0, spell).ok)
		Play.resolve(e)
		assert_eq(Play.count_in(e, HAND, 0, "Shock"), 1 if empty else 0, "hellbent" if empty else "no other Hill Giant")


func test_mindreaver_counters_what_it_took() -> void:
	var e = Play.new_game(db, "Lightning Bolt")
	Play.lands(e, db, 0, "Island", 2)
	Play.lands(e, db, 0, "Forest", 1)
	Play.lands(e, db, 1, "Mountain", 2)
	var mage = Play.put(e, db, 0, BF, "Mindreaver")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Giant Growth"), [mage.object_id]).ok)
	Play.resolve(e, func(d): return [FACE] if (d.candidates as Array).has(FACE) else null)
	assert_eq(e.state.zones.get_zone(EXILE, 1).object_ids.size(), 3)
	Play.put(e, db, 0, HAND, "Shock")
	assert_true(e.submit(Fixtures.pass_priority(0)).ok)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Shock"), [TargetingManager.PLAYER_ID_BASE]).ok)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Lightning Bolt"), [TargetingManager.PLAYER_ID_BASE]).ok)
	assert_eq(e.state.stack.size(), 2)
	assert_true(e.submit(Fixtures.pass_priority(1)).ok)
	var bolt: int = e.state.stack.top().object_id
	var shock: int = e.state.stack.entries[0].object_id
	var q: Dictionary = Play.ability(mage).targets[0]["query"]
	assert_true(Query._matches(e.state.objects[bolt], mage, q))
	assert_false(Query._matches(e.state.objects[shock], mage, q))


func test_folly_makes_one_reflection_of_each() -> void:
	var e = Play.new_game(db)
	var bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "The Apprentice's Folly")
	Play.resolve(e, func(d): return [bear.object_id] if (d.candidates as Array).has(bear.object_id) else null)
	assert_eq(Play.tokens(e, 0), 1)
	var copy = null
	for id in e.state.zones.get_zone(BF).object_ids:
		if e.state.objects[id].is_token:
			copy = e.state.objects[id]
	assert_true(e.has_keyword(copy, "Haste"))
	assert_true(e.layers.has_subtype(e.state, copy, "Reflection"))
	assert_true(e.layers.has_subtype(e.state, copy, "Bear"))


func test_sunsinger_and_its_twins() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	Play.lands(e, db, 0, "Forest", 1)
	Play.lands(e, db, 0, "Plains", 1)
	var one = Play.put(e, db, 0, BF, "Cylian Sunsinger")
	var two = Play.put(e, db, 1, BF, "Cylian Sunsinger")
	var bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_true(Play.activate(e, 0, one, Play.ability(one)).ok)
	Play.resolve(e)
	assert_eq(e.layers.snapshot(e.state, one)["power"], 5)
	assert_eq(e.layers.snapshot(e.state, two)["power"], 5)
	assert_eq(e.layers.snapshot(e.state, bear)["power"], 2)


func test_cornered_market_and_circu_stop_those_names() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 4)
	Play.put(e, db, 1, BF, "Cornered Market")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Strip Mine")
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Grizzly Bears")).ok)
	assert_false(e.submit(Fixtures.play_land(0, Play.put(e, db, 0, HAND, "Strip Mine").object_id)).ok)
	assert_true(e.submit(Fixtures.play_land(0, Play.put(e, db, 0, HAND, "Forest").object_id)).ok, "a basic land")


func test_circle_gains_from_its_vampire() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 1, "Swamp", 6)
	var bat = Play.put(e, db, 1, BF, "Vampire Nighthawk")
	Play.put(e, db, 0, BF, "Circle of Confinement")
	Play.resolve(e, func(d): return [bat.object_id])
	assert_eq(Play.count_in(e, EXILE, 1, "Vampire Nighthawk"), 1)
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.state.active_player_id, 1)
	Play.cast(e, 1, Play.put(e, db, 1, HAND, "Vampire Nighthawk"))
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 42)
