@tool
extends McpTestSuite

## Offers anyone may take, mana paid in any amount, a creature type chosen as it's done, effects that even things out, beam me up, recruit, and
## what was sacrificed, milled or discarded "this way" (OfferWords, MoreWords.done_cond).

const Play := preload("res://tests/engine/catalog_play.gd")
const CARDS := ["Browbeat", "Vexing Devil", "Esgaroth Garrison", "Energize", "Intrepid Adversary", "Tainted Adversary", "Minds Aglow", "Liege of the Hollows",
	"Balancing Act", "Extinction", "Defensive Maneuvers", "Sea Kings' Blessing", "Kjeldoran Elite Guard", "Serendib Djinn", "Thallid Omnivore", "Grindstone",
	"Predict", "Arid Archway"]
const BODIES := ["Grizzly Bears", "Runeclaw Bear", "Llanowar Elves", "Hill Giant", "Goblin Piker", "Island", "Forest", "Swamp", "Mountain", "Plains", "Shock", "Desert"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const YARD := EngineEnums.ZoneId.GRAVEYARD
const LIB := EngineEnums.ZoneId.LIBRARY
const EXILE := EngineEnums.ZoneId.EXILE

var db


func suite_name() -> String:
	return "engine_offers"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _size(e, zone: int, pid: int) -> int:
	return e.state.zones.get_zone(zone, pid).object_ids.size()


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(Array(db.unread_lines(db.definition_for(n))), [], n)


# --- Any player may ---------------------------------------------------------------------------------------

func test_browbeat_hits_the_one_who_agrees() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	e.interactive_seats = [1]
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Browbeat"), [TargetingManager.PLAYER_ID_BASE]).ok)
	var had := _size(e, HAND, 0)
	Play.resolve(e, func(_d) -> Variant: return true)
	assert_eq(Play.life(e, 1), 35)
	assert_eq(Play.life(e, 0), 40)
	assert_eq(_size(e, HAND, 0), had, "nobody draws")


func test_browbeat_draws_when_nobody_agrees() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	e.interactive_seats = [1]
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Browbeat"), [TargetingManager.PLAYER_ID_BASE]).ok)
	var had := _size(e, HAND, 0)
	Play.resolve(e, func(_d) -> Variant: return false)
	assert_eq(Play.life(e, 1), 40)
	assert_eq(_size(e, HAND, 0), had + 3)


func test_vexing_devil_goes_when_it_hurt_someone() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Vexing Devil")
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 36)
	assert_true(Play.on_battlefield(e, 0, "Vexing Devil") == null, "sacrificed")
	var low = Play.new_game(db)
	low.state.players[1].life = 5
	Play.put(low, db, 0, BF, "Vexing Devil")
	Play.resolve(low)
	assert_eq(Play.life(low, 1), 5, "not when it would take most of what's left")
	assert_true(Play.on_battlefield(low, 0, "Vexing Devil") != null)


# --- Mana in any amount ------------------------------------------------------------------------------------

func test_paying_a_cost_several_times() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 5)
	var cat = Play.put(e, db, 0, BF, "Intrepid Adversary")
	Play.resolve(e)
	assert_eq(int(cat.counters.get("valor", 0)), 2, "twice {1}{W} out of five Plains")
	assert_eq(e.power_of(cat), 5, "+2/+2 for its counters")


func test_paying_a_cost_no_times() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 6)
	e.interactive_seats = [0]
	var human = Play.put(e, db, 0, BF, "Tainted Adversary")
	Play.resolve(e, func(_d) -> Variant: return 0)
	assert_eq(int(human.counters.get("+1/+1", 0)), 0)
	assert_eq(Play.tokens(e, 0), 0)
	var again = Play.new_game(db)
	Play.lands(again, db, 0, "Swamp", 6)
	var second = Play.put(again, db, 0, BF, "Tainted Adversary")
	Play.resolve(again)
	assert_eq(int(second.counters.get("+1/+1", 0)), 2)
	assert_eq(Play.tokens(again, 0), 4, "twice that many Zombies")


func test_minds_aglow_adds_up_what_everyone_paid() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 4)
	Play.lands(e, db, 1, "Island", 2)
	e.interactive_seats = [0, 1]
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Minds Aglow")).ok)
	var mine := _size(e, HAND, 0)
	var theirs := _size(e, HAND, 1)
	Play.resolve(e, func(d) -> Variant: return 2 if d.player_id == 0 else 1)
	assert_eq(_size(e, HAND, 0), mine + 3, "two and one")
	assert_eq(_size(e, HAND, 1), theirs + 3)


func test_liege_of_the_hollows_pays_each_for_their_own() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 3)
	Play.lands(e, db, 1, "Forest", 1)
	var liege = Play.put(e, db, 0, BF, "Liege of the Hollows")
	e.state.zones.move(liege.object_id, YARD)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 3)
	assert_eq(Play.tokens(e, 1), 1)


# --- Evening out -------------------------------------------------------------------------------------------

func test_balancing_act() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 4)
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.lands(e, db, 1, "Island", 2)
	for i in 3:
		Play.put(e, db, 1, HAND, "Shock")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Balancing Act")).ok)
	var low := mini(_size(e, HAND, 0), _size(e, HAND, 1))
	Play.resolve(e)
	var per := func(pid: int) -> int:
		return e.state.zones.get_zone(BF).object_ids.filter(func(id) -> bool: return e.state.objects[id].controller_id == pid).size()
	assert_eq(per.call(0), 2)
	assert_eq(per.call(1), 2)
	assert_eq(_size(e, HAND, 0), low)
	assert_eq(_size(e, HAND, 1), low)


# --- The type of your choice, colors, watching ---------------------------------------------------------------

func test_extinction_takes_one_type() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 5)
	Play.put(e, db, 0, BF, "Llanowar Elves")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Runeclaw Bear")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Extinction")).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 1, "Grizzly Bears") == null)
	assert_true(Play.on_battlefield(e, 1, "Runeclaw Bear") == null)
	assert_true(Play.on_battlefield(e, 0, "Llanowar Elves") != null)


func test_sea_kings_blessing_colors_several() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 1)
	var bears = Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant = Play.put(e, db, 1, BF, "Hill Giant")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Sea Kings' Blessing"), [bears.object_id, giant.object_id]).ok)
	Play.resolve(e)
	assert_eq(Array(bears.colors_now()), ["U"])
	assert_eq(Array(giant.colors_now()), ["U"])


func test_elite_guard_goes_with_the_one_it_helped() -> void:
	var e = Play.new_game(db)
	var guard = Play.put(e, db, 0, BF, "Kjeldoran Elite Guard")
	guard.summoned_this_turn = false
	var bears = Play.put(e, db, 0, BF, "Grizzly Bears")
	bears.summoned_this_turn = false
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	assert_true(Play.activate(e, 0, guard, Play.ability(guard), [bears.object_id]).ok)
	Play.resolve(e)
	assert_eq(e.power_of(bears), 4)
	assert_true(Play.on_battlefield(e, 0, "Kjeldoran Elite Guard") != null)
	e.state.zones.move(bears.object_id, HAND)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Kjeldoran Elite Guard") == null, "sacrificed")


# --- This way ----------------------------------------------------------------------------------------------

func test_serendib_djinn_wants_islands_kept() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Serendib Djinn")
	Play.lands(e, db, 0, "Island", 1)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.to_step(e, EngineEnums.Step.DRAW)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 37)
	assert_eq(Play.count_in(e, YARD, 0, "Island"), 1)


func test_thallid_omnivore_likes_saprolings() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 1)
	var eater = Play.put(e, db, 0, BF, "Thallid Omnivore")
	var bears = Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_true(Play.activate(e, 0, eater, Play.ability(eater), [], {"cost_picks": {"1": [bears.object_id]}}).ok)
	Play.resolve(e)
	assert_eq(e.power_of(eater), 5)
	assert_eq(Play.life(e, 0), 40, "a Bear isn't a Saproling")


func test_grindstone_goes_on_while_colors_match() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 3)
	var stone = Play.put(e, db, 0, BF, "Grindstone")
	var top: Array = []
	for i in 4:
		top.append(Play.put(e, db, 1, LIB, "Goblin Piker").object_id)
	var lib = e.state.zones.get_zone(LIB, 1)
	var rest: Array = Array(lib.object_ids).filter(func(id) -> bool: return not top.has(id))
	lib.object_ids.assign(top + rest)
	assert_true(Play.activate(e, 0, stone, Play.ability(stone), [TargetingManager.PLAYER_ID_BASE + 1]).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, YARD, 1, "Goblin Piker"), 4)
	assert_eq(Play.count_in(e, YARD, 1, "Island"), 2, "two Islands have no color in common")


# --- Beam me up, recruit -------------------------------------------------------------------------------------

func test_energize_beams_up_from_the_graveyard() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 4)
	var spell = Play.put(e, db, 0, YARD, "Energize")
	var bears = Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant = Play.put(e, db, 1, BF, "Hill Giant")
	assert_true(Play.cast(e, 0, spell, [giant.object_id], {"mode": "own_cast", "own_idx": 0, "cost_picks": {"add0": [bears.object_id]}}).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Grizzly Bears"), 1, "beamed up")
	assert_eq(Play.count_in(e, HAND, 1, "Hill Giant"), 1)
	assert_eq(Play.count_in(e, EXILE, 0, "Energize"), 1)


func test_recruit_makes_a_soldier_of_a_nonland_card() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, HAND, "Shock")
	e.interactive_seats = [0]
	Play.put(e, db, 0, BF, "Esgaroth Garrison")
	Play.resolve(e, func(d) -> Variant:
		for o in d.candidates:
			if e.state.objects.has(int(o)) and e.state.objects[int(o)].definition.name == "Shock":
				return o
		return true)
	assert_eq(Play.count_in(e, YARD, 0, "Shock"), 1)
	assert_eq(Play.tokens(e, 0), 1)
