@tool
extends McpTestSuite

## What paying a cost causes: the triggers go above the spell or ability being paid for (CR 603.3b), a card discarded as a cost is really
## discarded (madness, "whenever you discard"), and the same ability given by two sources is there twice (CR 113.2c).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Dormant Sliver", "Muscle Sliver", "Bone Miser", "Noose Constrictor", "Fiery Temper", "Blood Artist", "Viscera Seer", "Fling",
	"Akroan Crusader", "Battlewise Hoplite", "Archfiend of Ifnir", "Oketra's Attendant", "Grizzly Bears", "Mountain", "Swamp", "Forest", "Island",
	"Divination", "Giant Growth", "Hill Giant", "Tormenting Voice"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const GY := EngineEnums.ZoneId.GRAVEYARD

var db: CardDatabase


func suite_name() -> String:
	return "engine_paying_order"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _entries(e: RulesEngine) -> Array:
	return (e.state.stack as MagicStack).entries


func test_a_trigger_from_sacrificing_resolves_before_the_ability() -> void:
	var e := Play.new_game(db)
	var seer := Play.put(e, db, 0, BF, "Viscera Seer")
	Play.put(e, db, 0, BF, "Blood Artist")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_true(Play.activate(e, 0, seer, Play.ability(seer, &"ACTIVATED")).ok, "sacrifice: scry")
	assert_eq(_entries(e).size(), 2, "the ability and Blood Artist's trigger")
	assert_eq((_entries(e)[0] as StackEntry).kind, StackEntry.Kind.ACTIVATED, "the ability is beneath")
	assert_eq((_entries(e)[1] as StackEntry).kind, StackEntry.Kind.TRIGGERED, "the trigger is on top")


func test_a_trigger_from_a_spells_cost_resolves_before_the_spell() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 2)
	Play.put(e, db, 0, BF, "Blood Artist")
	Play.put(e, db, 0, BF, "Hill Giant")
	var fling := Play.put(e, db, 0, HAND, "Fling")
	assert_true(Play.cast(e, 0, fling, [TargetingManager.encode_player(1)]).ok, "Fling")
	assert_eq((_entries(e)[0] as StackEntry).kind, StackEntry.Kind.SPELL, "the spell is beneath")
	assert_eq(_entries(e).size(), 2, "with the trigger above it")


func test_a_card_discarded_as_a_cost_is_discarded() -> void:
	var e := Play.new_game(db)
	var dog := Play.put(e, db, 0, BF, "Noose Constrictor")
	Play.put(e, db, 0, BF, "Bone Miser")
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	assert_true(Play.activate(e, 0, dog, Play.ability(dog, &"ACTIVATED")).ok, "discard: +1/+1")
	assert_eq((_entries(e)[0] as StackEntry).kind, StackEntry.Kind.ACTIVATED, "the pump is beneath")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1, "Bone Miser saw the discarded creature card")
	assert_eq(e.power_of(dog), 3, "and the pump still happened")


func test_madness_works_when_the_card_is_a_cost() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	var dog := Play.put(e, db, 0, BF, "Noose Constrictor")
	Play.put(e, db, 0, HAND, "Fiery Temper")
	var before: int = Play.life(e, 1)
	assert_true(Play.activate(e, 0, dog, Play.ability(dog, &"ACTIVATED")).ok, "discard Fiery Temper")
	Play.resolve(e, func(_d: Variant) -> Variant: return true)
	assert_eq(Play.life(e, 1), before - 3, "cast for its madness cost")


func test_two_sources_give_the_same_ability_twice() -> void:
	for n in [1, 2]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Forest", 2)
		for _i in n:
			Play.put(e, db, 0, BF, "Dormant Sliver")
		Play.resolve(e)  ## (their own draws as they enter)
		var muscle := Play.put(e, db, 0, HAND, "Muscle Sliver")
		var hand := Play.hand(e, 0)
		assert_true(Play.cast(e, 0, muscle).ok, "Muscle Sliver")
		Play.resolve(e)
		assert_eq(Play.hand(e, 0), hand - 1 + n, "one card for each Dormant Sliver")


func test_one_spell_that_targets_two_heroic_creatures() -> void:
	## (the second one used to look at the first one's trigger instead of the spell)
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 1)
	Play.put(e, db, 0, BF, "Akroan Crusader")
	var hop := Play.put(e, db, 0, BF, "Battlewise Hoplite")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Giant Growth"), [hop.object_id]).ok, "Giant Growth on Hoplite")
	Play.resolve(e)
	assert_eq(int(hop.counters.get("+1/+1", 0)), 1, "Hoplite triggered")
	assert_eq(Play.tokens(e, 0), 0, "Crusader wasn't a target")


func test_cycling_puts_the_draw_beneath_its_triggers() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 2)
	Play.put(e, db, 0, BF, "Archfiend of Ifnir")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var bird := Play.put(e, db, 0, HAND, "Oketra's Attendant")
	var a := GameAction.new()
	a.kind = GameAction.Kind.SPECIAL
	a.player_id = 0
	a.object_id = bird.object_id
	a.extra = {"special": "cycle"}
	assert_true(e.submit(a).ok, "cycled")
	assert_gt(_entries(e).size(), 1, "the draw and Archfiend's trigger")
	assert_eq(int((_entries(e)[0] as StackEntry).source_id), bird.object_id, "the draw is beneath")
	Play.resolve(e)
	assert_eq(int(bears.counters.get("-1/-1", 0)), 1, "once for the one card")
