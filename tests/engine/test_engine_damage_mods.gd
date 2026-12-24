@tool
extends McpTestSuite

## "... deals double that damage instead", "... that much damage plus 2 instead" (engine/replacement/damage_mods.gd, CR 614.1a).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Torbran, Thane of Red Fell", "Furnace of Rath", "Fiery Emancipation", "Fire Servant", "Gratuitous Violence", "Insult // Injury",
	"Goldnight Castigator", "Curse of Bloodletting", "Solphim, Mayhem Dominus", "Inquisitor's Flail", "Obosh, the Preypiercer",
	"Lightning Bolt", "Prodigal Sorcerer", "Grizzly Bears", "Hill Giant", "Craw Wurm", "Mountain", "Island"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND

var db: CardDatabase


func suite_name() -> String:
	return "engine_damage_mods"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


## What a Lightning Bolt from `caster` at player 1 takes with these permanents out (`mine` are player 0's).
func _bolt(mine: Array, theirs: Array = [], caster: int = 0) -> int:
	var e := Play.new_game(db)
	for c in mine:
		Play.put(e, db, 0, BF, c)
	for c2 in theirs:
		Play.put(e, db, 1, BF, c2)
	Play.lands(e, db, caster, "Mountain", 1)
	e.priority.give(e.state, caster)
	var before: int = Play.life(e, 1)
	assert_true(Play.cast(e, caster, Play.put(e, db, caster, HAND, "Lightning Bolt"), [TargetingManager.encode_player(1)]).ok, "Bolt")
	Play.resolve(e)
	return before - int(Play.life(e, 1))


func test_spells_deal_more() -> void:
	assert_eq(_bolt([]), 3, "a plain Bolt")
	assert_eq(_bolt(["Torbran, Thane of Red Fell"]), 5, "plus 2")
	assert_eq(_bolt(["Furnace of Rath"]), 6, "double")
	assert_eq(_bolt(["Fiery Emancipation"]), 9, "triple")
	assert_eq(_bolt(["Fire Servant"]), 6, "a red instant you control")
	assert_eq(_bolt(["Solphim, Mayhem Dominus"]), 6, "noncombat damage")
	assert_eq(_bolt(["Gratuitous Violence"]), 3, "a Bolt isn't a creature")
	assert_eq(_bolt(["Obosh, the Preypiercer"]), 6, "mana value 1 is odd")


func test_the_one_hit_puts_them_in_order() -> void:
	assert_eq(_bolt(["Torbran, Thane of Red Fell", "Furnace of Rath"]), 8, "3 x 2 + 2, not (3 + 2) x 2 (CR 616.1)")
	assert_eq(_bolt(["Furnace of Rath", "Furnace of Rath"]), 12, "doubled twice")


func test_whose_source_and_who_is_hit() -> void:
	assert_eq(_bolt([], ["Torbran, Thane of Red Fell"]), 3, "their Torbran doesn't help your Bolt")
	assert_eq(_bolt([], ["Torbran, Thane of Red Fell"], 1), 3, "nor theirs at themselves")
	assert_eq(_bolt([], ["Goldnight Castigator"]), 6, "double to its controller")
	assert_eq(_bolt([], ["Furnace of Rath"], 1), 6, "the Furnace burns everyone")


func test_combat_damage() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Gratuitous Violence")
	Play.put(e, db, 0, BF, "Solphim, Mayhem Dominus")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var before: int = Play.life(e, 1)
	e._combat_damage_to_player(bears, 1, 2)
	assert_eq(before - int(Play.life(e, 1)), 4, "a creature, doubled once: Solphim is about noncombat damage")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	e._combat_damage_to_object(bears, wurm, 2)
	assert_eq(wurm.damage_marked, 4, "to a creature too")


func test_equipped_creature_and_only_in_combat() -> void:
	var e := Play.new_game(db)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var flail := Play.put(e, db, 0, BF, "Inquisitor's Flail")
	flail.attached_to = bears.object_id
	var giant := Play.put(e, db, 1, BF, "Craw Wurm")
	e._combat_damage_to_object(bears, giant, 2)
	assert_eq(giant.damage_marked, 4, "double from the equipped creature")
	e.damage_object(bears, giant, 1)
	assert_eq(giant.damage_marked, 5, "a fight isn't combat damage")


func test_enchanted_player() -> void:
	var e := Play.new_game(db)
	var curse := Play.put(e, db, 0, BF, "Curse of Bloodletting")
	curse.attached_to = TargetingManager.encode_player(1)
	assert_eq(e.apply_prevention(null, 1, 3, 0), 6, "the cursed player")
	assert_eq(e.apply_prevention(null, 0, 3, 0), 3, "nobody else")


func test_insult_lasts_one_turn() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 4)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Insult // Injury")).ok, "Insult")
	Play.resolve(e)
	var before: int = Play.life(e, 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [TargetingManager.encode_player(1)]).ok, "Bolt")
	Play.resolve(e)
	assert_eq(before - int(Play.life(e, 1)), 6, "double this turn")
	e.state.step = EngineEnums.Step.END
	e.turn._finish_step_and_enter_next()
	assert_eq(e.apply_prevention(null, 1, 3, 0), 3, "back to normal")
