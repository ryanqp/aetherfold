@tool
extends McpTestSuite

## Abilities an Aura or Equipment gives in quotes: the ones that name the card giving them ("Sacrifice Blazing Torch: Blazing Torch deals 2
## damage ..."), several at once, with keywords and types around them - on real cards. The creature isn't what's sacrificed.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Blazing Torch", "Razor Boomerang", "Leonin Bola", "Hankyu", "Trusty Boomerang", "Sunfire Torch", "Archery Training", "Blade of the Bloodchief",
	"Trickster's Talisman", "Citizen's Crowbar", "Wolfhunter's Quiver", "Thief's Knife", "Draconic Destiny", "Lotus Ring", "Swashbuckler's Whip",
	"Lightning Prowess"]
const HELPERS := ["Mana Sculpt", "Fugitive Wizard", "Counterspell", "Lava Spike", "Grizzly Bears", "Hill Giant", "Craw Wurm", "Vampire Nighthawk", "Rules of Acquisition", "Plasm Capture", "Murder", "Sol Ring", "Air Elemental",
	"Mountain", "Island", "Swamp", "Plains", "Forest"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const GY := EngineEnums.ZoneId.GRAVEYARD

var db: CardDatabase


func suite_name() -> String:
	return "engine_given_abilities"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS + HELPERS)


## `gear` on a creature of player 0; [engine, creature, gear].
func _worn(gear: String, creature: String = "Hill Giant") -> Array:
	var e := Play.new_game(db)
	var c := Play.put(e, db, 0, BF, creature)
	var g := Play.put(e, db, 0, BF, gear)
	g.attached_to = c.object_id
	Play.lands(e, db, 0, "Mountain", 3)
	Play.lands(e, db, 0, "Plains", 3)
	Play.lands(e, db, 0, "Forest", 2)
	return [e, c, g]


## The ability the creature has now with `words` in it.
func _ab(e: RulesEngine, o: GameObject, words: String) -> Ability:
	for a in e.layers.abilities_for(e.state, o):
		if (a as Ability).text.contains(words):
			return a
	return null


func _attack(e: RulesEngine, oid: int) -> void:
	(e.state.objects[oid] as GameObject).summoned_this_turn = false
	e.state.phase = EngineEnums.Phase.COMBAT
	e.state.step = EngineEnums.Step.DECLARE_ATTACKERS
	e.state.awaiting = {"player_id": 0}
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_ATTACKERS
	a.player_id = 0
	a.extra = {attackers = [oid]}
	assert_true(e.submit(a).ok, "attack declared")
	Play.resolve(e)


func _n(e: RulesEngine, zone: int, pid: int, name: String) -> int:
	return int(Play.count_in(e, zone, pid, name))


func test_every_line_is_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


func test_the_torch_is_sacrificed_not_the_creature() -> void:
	var w := _worn("Blazing Torch")
	var e: RulesEngine = w[0]
	var ab := _ab(e, w[1], "Blazing Torch deals 2")
	assert_true(ab != null, "the ability is there, by the Torch's name")
	assert_true(Play.activate(e, 0, w[1], ab, [TargetingManager.PLAYER_ID_BASE + 1]).ok, "activated")
	assert_eq(_n(e, GY, 0, "Blazing Torch"), 1, "the Torch is the cost")
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38, "2 damage")
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null, "the creature stays")
	assert_true((w[1] as GameObject).tapped, "tapped for it")


func test_a_torch_someone_else_controls_cant_be_sacrificed() -> void:
	var w := _worn("Blazing Torch")
	var e: RulesEngine = w[0]
	(w[2] as GameObject).controller_id = 1
	assert_false(Play.activate(e, 0, w[1], _ab(e, w[1], "deals 2"), [TargetingManager.PLAYER_ID_BASE + 1]).ok, "not yours to sacrifice")


func test_the_boomerang_comes_back_to_hand() -> void:
	var w := _worn("Razor Boomerang")
	var e: RulesEngine = w[0]
	Play.activate(e, 0, w[1], _ab(e, w[1], "deals 1"), [TargetingManager.PLAYER_ID_BASE + 1])
	assert_eq((w[2] as GameObject).attached_to, 0, "unattached")
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39, "1 damage")
	assert_eq(_n(e, HAND, 0, "Razor Boomerang"), 1, "the Boomerang is in hand")
	assert_eq(_n(e, BF, 0, "Hill Giant"), 1, "the creature isn't")


func test_the_bola_is_unattached_and_taps() -> void:
	var w := _worn("Leonin Bola")
	var e: RulesEngine = w[0]
	var foe := Play.put(e, db, 1, BF, "Craw Wurm")
	assert_true(Play.activate(e, 0, w[1], _ab(e, w[1], "Tap target"), [foe.object_id]).ok, "activated")
	Play.resolve(e)
	assert_true(foe.tapped, "tapped")
	assert_eq((w[2] as GameObject).attached_to, 0, "unattached")
	assert_true(_ab(e, w[1], "Tap target") == null, "and the ability went with it")


func test_two_abilities_and_counters_on_the_bow() -> void:
	var w := _worn("Hankyu")
	var e: RulesEngine = w[0]
	for k in 2:
		assert_true(Play.activate(e, 0, w[1], _ab(e, w[1], "Put an aim counter"), []).ok, "aim")
		Play.resolve(e)
		(w[1] as GameObject).tapped = false
	assert_eq(int((w[2] as GameObject).counters.get("aim", 0)), 2, "the counters are on the Hankyu")
	assert_true(Play.activate(e, 0, w[1], _ab(e, w[1], "Remove all aim"), [TargetingManager.PLAYER_ID_BASE + 1]).ok, "loosed")
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38, "2 damage")
	assert_eq(int((w[2] as GameObject).counters.get("aim", 0)), 0, "none left")


func test_arrow_counters_count() -> void:
	var w := _worn("Archery Training")
	var e: RulesEngine = w[0]
	(w[2] as GameObject).counters["arrow"] = 3
	var foe := Play.put(e, db, 1, BF, "Craw Wurm")
	var cs := CombatState.new()
	cs.attacker_ids = [foe.object_id]
	cs.defending_player_id = 0
	e.state.combat = cs
	Play.activate(e, 0, w[1], _ab(e, w[1], "deals X damage"), [foe.object_id])
	Play.resolve(e)
	assert_eq(foe.damage_marked, 3, "as many as the arrow counters")


func test_you_may_sacrifice_the_torch_as_it_attacks() -> void:
	var w := _worn("Sunfire Torch")
	var e: RulesEngine = w[0]
	_attack(e, (w[1] as GameObject).object_id)
	assert_eq(_n(e, GY, 0, "Sunfire Torch"), 1, "the Torch is gone")
	assert_eq(_n(e, BF, 0, "Hill Giant"), 1, "the creature isn't")


func test_a_vampire_gets_two_counters_instead() -> void:
	for c in [["Vampire Nighthawk", 2], ["Hill Giant", 1]]:
		var w := _worn("Blade of the Bloodchief", c[0])
		var e: RulesEngine = w[0]
		var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
		e.destroy_permanent(bear)
		Play.resolve(e)
		assert_eq(int((w[1] as GameObject).counters.get("+1/+1", 0)), int(c[1]), str(c[0]))


func test_types_and_keywords_around_the_quote() -> void:
	var w := _worn("Thief's Knife")
	var e: RulesEngine = w[0]
	var snap := e.layers.snapshot(e.state, w[1])
	assert_true((snap["subtypes"] as PackedStringArray).has("Rogue"), "a Rogue")
	assert_true((snap["subtypes"] as PackedStringArray).has("Giant"), "still a Giant")
	assert_eq(int(snap["power"]), 4, "+1/+1")
	assert_true(_ab(e, w[1], "draw a card") != null, "and the ability")
	var d := _worn("Draconic Destiny")
	var ds: Dictionary = (d[0] as RulesEngine).layers.snapshot((d[0] as RulesEngine).state, d[1])
	assert_true((ds["subtypes"] as PackedStringArray).has("Dragon"), "a Dragon")
	assert_true((d[0] as RulesEngine).has_keyword(d[1], "Flying") and (d[0] as RulesEngine).has_keyword(d[1], "Haste"), "flying, haste")


func test_that_opponent_draws_who_lost_it() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 5)
	var ring := Play.put(e, db, 1, BF, "Sol Ring")
	var mine := Play.hand(e, 0)
	var theirs := Play.hand(e, 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Rules of Acquisition"), [], {"modes": [0]}).ok, "cast")
	Play.resolve(e)
	assert_eq(ring.controller_id, 0, "yours now")
	assert_eq(Play.hand(e, 1), theirs + 3, "they draw three")
	assert_eq(Play.hand(e, 0), mine, "you don't")


## "If you control a Wizard, add an amount of {C} equal to the amount of mana spent to cast that spell at the beginning of your next main
## phase.": the Wizard counts as Mana Sculpt resolves, not later.
func test_mana_sculpt_asks_about_the_wizard_now() -> void:
	for has_wizard in [true, false]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Island", 3)
		Play.lands(e, db, 1, "Mountain", 4)
		var wiz := Play.put(e, db, 0, BF, "Fugitive Wizard") if has_wizard else null
		e.state.active_player_id = 1
		e.priority.give(e.state, 1)
		assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Hill Giant"), []).ok, "their spell")
		var spell_id := int(((e.state.stack as MagicStack).entries[0] as StackEntry).stack_id)
		e.priority.give(e.state, 0)
		assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Mana Sculpt"), [spell_id]).ok, "countered")
		Play.resolve(e)
		if wiz != null:
			e.destroy_permanent(wiz)
		else:
			Play.put(e, db, 0, BF, "Fugitive Wizard")
		e.state.active_player_id = 0
		e.state.turn_number += 1
		e.state.step = EngineEnums.Step.PRECOMBAT_MAIN
		e.triggers._on_step_begin(e, EngineEnums.Step.PRECOMBAT_MAIN, 0)
		Play.resolve(e)
		assert_eq(e.mana.pool(0).total(), 4 if has_wizard else 0, "a Wizard then: %s" % has_wizard)


func test_plasm_capture_remembers_the_spells_mana_value() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 2)
	Play.lands(e, db, 0, "Forest", 2)
	Play.lands(e, db, 1, "Mountain", 4)
	e.state.active_player_id = 1
	e.priority.give(e.state, 1)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Hill Giant"), []).ok, "their spell")
	var spell_id := int(((e.state.stack as MagicStack).entries[0] as StackEntry).stack_id)
	e.priority.give(e.state, 0)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Plasm Capture"), [spell_id]).ok, "countered")
	Play.resolve(e)
	assert_eq(_n(e, GY, 1, "Hill Giant"), 1, "countered")
	e.state.active_player_id = 0
	e.state.turn_number += 1
	e.state.step = EngineEnums.Step.PRECOMBAT_MAIN
	e.triggers._on_step_begin(e, EngineEnums.Step.PRECOMBAT_MAIN, 0)
	Play.resolve(e)
	assert_eq(e.mana.pool(0).total(), 4, "four mana for a Hill Giant")
