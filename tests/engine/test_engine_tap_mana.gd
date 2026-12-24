@tool
extends McpTestSuite

## Mana from tapping things (engine/mana/tap_mana.gd, CR 106.12 / 605.1b): "add an additional {B}", "adds one mana of any type that land
## produced", "produces twice as much", "produces {B} instead of any other type and amount" - in the pool and in what a player is told
## they can pay for (RulesEngine.mana_slots).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Crypt Ghast", "Mana Flare", "Mana Reflection", "Contamination", "Damping Sphere", "Kinnan, Bonder Prodigy", "Barbflare Gremlin",
	"High Tide", "Scald", "Storm Cauldron", "Llanowar Elves", "Hill Giant", "Craw Wurm", "Divination", "Ancient Tomb", "Underground Sea",
	"Swamp", "Forest", "Island", "Mountain", "Grizzly Bears", "Grazilaxx, Illithid Scholar"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND

var db: CardDatabase


func suite_name() -> String:
	return "engine_tap_mana"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _tap(e: RulesEngine, pid: int, o: GameObject) -> ManaPool:
	var a := GameAction.new()
	a.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	a.player_id = pid
	a.object_id = o.object_id
	a.ability_id = Play.ability(o, &"MANA").ability_id
	var r := e.submit(a)
	assert_true(r.ok, "tap %s: %s" % [(o.definition as CardDefinition).name, r.error])
	return e.mana.pool(pid)


func test_an_additional_mana_for_a_swamp() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Crypt Ghast")
	var swamp := Play.put(e, db, 0, BF, "Swamp")
	var forest := Play.put(e, db, 0, BF, "Forest")
	assert_eq(e.mana_slots(0).size(), 3, "two from the Swamp, one from the Forest")
	assert_eq(_tap(e, 0, swamp).b, 2, "{B}{B}")
	assert_eq(_tap(e, 0, forest).g, 1, "a Forest is just a Forest")
	var theirs := Play.put(e, db, 1, BF, "Swamp")
	e.priority.give(e.state, 1)
	assert_eq(_tap(e, 1, theirs).b, 1, "only when you tap it")


func test_mana_flare_works_for_everyone_and_pays_for_spells() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, BF, "Mana Flare")
	Play.lands(e, db, 0, "Mountain", 2)
	var giant := Play.put(e, db, 0, HAND, "Hill Giant")
	assert_true(Play.cast(e, 0, giant).ok, "a four-mana spell from two Mountains")


func test_a_two_colored_land_gives_one_type_twice() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Mana Flare")
	Play.put(e, db, 0, BF, "Underground Sea")
	var slots: Array = e.mana_slots(0)
	assert_eq(slots.size(), 2)
	assert_eq(slots.filter(func(s: Array) -> bool: return s.has("U")).size(), 1, "not blue and black at once")


func test_mana_reflection_doubles_and_doubles_again() -> void:
	for n in [1, 2]:
		var e := Play.new_game(db)
		for _i in n:
			Play.put(e, db, 0, BF, "Mana Reflection")
		var elf := Play.put(e, db, 0, BF, "Llanowar Elves")
		assert_eq(e.mana_slots(0).size(), 2 * n)
		assert_eq(_tap(e, 0, elf).g, 2 * n, "%d of them" % n)


func test_contamination_makes_every_land_tap_for_black() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, BF, "Contamination")
	var tomb := Play.put(e, db, 0, BF, "Ancient Tomb")
	assert_eq(e.mana_slots(0), [["B"]], "one black mana")
	var p := _tap(e, 0, tomb)
	assert_eq([p.b, p.colorless], [1, 0], "{B} instead of {C}{C}")


func test_damping_sphere_only_touches_big_lands() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, BF, "Damping Sphere")
	var tomb := Play.put(e, db, 0, BF, "Ancient Tomb")
	var isle := Play.put(e, db, 0, BF, "Island")
	assert_eq(_tap(e, 0, tomb).colorless, 1, "{C} instead of {C}{C}")
	assert_eq(_tap(e, 0, isle).u, 1, "an Island is fine")


func test_kinnan_is_about_nonland_permanents() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Kinnan, Bonder Prodigy")
	var elf := Play.put(e, db, 0, BF, "Llanowar Elves")
	assert_eq(_tap(e, 0, elf).g, 2, "the Elves")
	assert_eq(_tap(e, 0, Play.put(e, db, 0, BF, "Forest")).g, 3, "one more from the Forest, not two")


func test_barbflare_gremlin_only_while_tapped() -> void:
	var e := Play.new_game(db)
	var gremlin := Play.put(e, db, 0, BF, "Barbflare Gremlin")
	var one := Play.put(e, db, 0, BF, "Mountain")
	var two := Play.put(e, db, 0, BF, "Mountain")
	var life: int = Play.life(e, 0)
	assert_eq(_tap(e, 0, one).r, 1, "untapped: nothing extra")
	assert_eq(Play.life(e, 0), life)
	gremlin.tapped = true
	assert_eq(_tap(e, 0, two).r, 3, "tapped: one more")
	assert_eq(Play.life(e, 0), life - 1, "and the land deals 1 damage")
	assert_true((e.state.stack as MagicStack).is_empty(), "a mana ability doesn't use the stack (CR 605.4a)")


func test_high_tide_lasts_this_turn() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "High Tide")).ok, "High Tide")
	Play.resolve(e)
	assert_eq(_tap(e, 0, Play.put(e, db, 0, BF, "Island")).u, 2, "{U}{U}")
	e.state.step = EngineEnums.Step.END
	e.turn._finish_step_and_enter_next()
	assert_eq(TapManaRules.all_rules(e).size(), 0, "over")


const TapManaRules := preload("res://engine/mana/tap_mana.gd")


func test_scald_and_storm_cauldron() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, BF, "Scald")
	var isle := Play.put(e, db, 0, BF, "Island")
	var hill := Play.put(e, db, 0, BF, "Mountain")
	var life: int = Play.life(e, 0)
	_tap(e, 0, hill)
	assert_true((e.state.stack as MagicStack).is_empty(), "a Mountain is safe")
	_tap(e, 0, isle)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), life - 1, "an Island burns")
	var f := Play.new_game(db)
	Play.put(f, db, 1, BF, "Storm Cauldron")
	var land := Play.put(f, db, 0, BF, "Forest")
	var hand := Play.hand(f, 0)
	_tap(f, 0, land)
	Play.resolve(f)
	assert_true(Play.on_battlefield(f, 1, "Storm Cauldron") != null, "the Cauldron stays")
	assert_eq(Play.hand(f, 0), hand + 1, "the land goes back to hand")
