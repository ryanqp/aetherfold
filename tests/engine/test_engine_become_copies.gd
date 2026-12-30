@tool
extends McpTestSuite

## Permanents that become copies of something, for good or for a while (CR 707.2, 707.9, 611.2b), and permanents that enter as a copy.

const Play := preload("res://tests/engine/catalog_play.gd")
const CARDS := ["Mirage Mirror", "Cytoshape", "Dimir Doppelganger", "Scion of the Ur-Dragon", "Lazav, the Multifarious", "Zygon Infiltrator",
	"The Ever-Changing 'Dane", "Deepfathom Echo", "Body Double", "Spark Double", "Protean Raider", "Loki, Lord of Misrule", "Vesuvan Drifter"]
const BODIES := ["Grizzly Bears", "Serra Angel", "Hill Giant", "Memnite", "Shivan Dragon", "Island", "Forest", "Swamp", "Mountain", "Giant Growth", "Sol Ring",
	"Isamaru, Hound of Konda"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const YARD := EngineEnums.ZoneId.GRAVEYARD

var db


func suite_name() -> String:
	return "engine_become_copies"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _name(o: GameObject) -> String:
	return (o.definition as CardDefinition).name


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(Array(db.unread_lines(db.definition_for(n))), [], n)


func test_mirage_mirror_takes_the_name_and_loses_its_ability() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 2)
	var angel = Play.put(e, db, 1, BF, "Serra Angel")
	var mirror = Play.put(e, db, 0, BF, "Mirage Mirror")
	assert_true(Play.activate(e, 0, mirror, Play.ability(mirror, "ACTIVATED", 0), [angel.object_id]).ok)
	Play.resolve(e)
	assert_eq(_name(mirror), "Serra Angel")
	assert_eq(e.power_of(mirror), 4)
	assert_false((mirror.definition as CardDefinition).abilities.any(func(a) -> bool: return (a as Ability).kind == &"ACTIVATED"), "it isn't a mirror any more")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(_name(mirror), "Mirage Mirror", "itself again after the turn")


func test_cytoshape_copies_the_chosen_creature() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 2)
	Play.lands(e, db, 0, "Forest", 1)
	Play.put(e, db, 0, BF, "Serra Angel")
	var bears = Play.put(e, db, 1, BF, "Grizzly Bears")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Cytoshape"), [bears.object_id]).ok)
	Play.resolve(e)
	assert_eq(_name(bears), "Serra Angel")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(_name(bears), "Grizzly Bears")


func test_dimir_doppelganger_keeps_its_ability() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 3)
	Play.lands(e, db, 0, "Swamp", 3)
	var angel = Play.put(e, db, 1, YARD, "Serra Angel")
	var giant = Play.put(e, db, 0, YARD, "Hill Giant")
	var dop = Play.put(e, db, 0, BF, "Dimir Doppelganger")
	assert_true(Play.activate(e, 0, dop, Play.ability(dop, "ACTIVATED", 0), [angel.object_id]).ok)
	Play.resolve(e)
	assert_eq(_name(dop), "Serra Angel")
	assert_eq(Play.count_in(e, EngineEnums.ZoneId.EXILE, 1, "Serra Angel"), 1)
	assert_true(e.has_keyword(dop, "Flying"))
	assert_true(Play.activate(e, 0, dop, Play.ability(dop, "ACTIVATED", 0), [giant.object_id]).ok, "it still has the ability")
	Play.resolve(e)
	assert_eq(_name(dop), "Hill Giant")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(_name(dop), "Hill Giant", "for good")


func test_scion_becomes_the_dragon_it_found() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 2)
	Play.put(e, db, 0, EngineEnums.ZoneId.LIBRARY, "Shivan Dragon")
	var scion = Play.put(e, db, 0, BF, "Scion of the Ur-Dragon")
	assert_true(Play.activate(e, 0, scion, Play.ability(scion, "ACTIVATED", 0)).ok)
	Play.resolve(e)
	assert_eq(_name(scion), "Shivan Dragon")
	assert_eq(Play.count_in(e, YARD, 0, "Shivan Dragon"), 1)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(_name(scion), "Scion of the Ur-Dragon")


func test_lazav_keeps_his_name() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 5)
	var angel = Play.put(e, db, 0, YARD, "Serra Angel")
	var lazav = Play.put(e, db, 0, BF, "Lazav, the Multifarious")
	Play.resolve(e)
	assert_true(Play.activate(e, 0, lazav, Play.ability(lazav, "ACTIVATED", 0), [angel.object_id], {"x": 5}).ok)
	Play.resolve(e)
	assert_eq(_name(lazav), "Lazav, the Multifarious")
	assert_eq(e.power_of(lazav), 4)
	assert_contains((lazav.definition as CardDefinition).type_line, "Legendary")
	assert_true((lazav.definition as CardDefinition).abilities.any(func(a) -> bool: return (a as Ability).kind == &"ACTIVATED"), "he can do it again")


func test_zygon_is_a_copy_while_the_other_is_tapped() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 3)
	var angel = Play.put(e, db, 1, BF, "Serra Angel")
	var zygon = Play.put(e, db, 0, BF, "Zygon Infiltrator")
	assert_true(Play.activate(e, 0, zygon, Play.ability(zygon, "ACTIVATED", 0), [angel.object_id]).ok)
	Play.resolve(e)
	assert_true(angel.tapped)
	assert_eq(_name(zygon), "Serra Angel")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(_name(zygon), "Serra Angel", "the angel is still tapped")
	e.untap(angel)
	e.sba.check(e)
	assert_false(angel.tapped)
	assert_eq(_name(zygon), "Zygon Infiltrator")


func test_the_dane_copies_what_was_sacrificed() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 1)
	var dane = Play.put(e, db, 0, BF, "The Ever-Changing 'Dane")
	Play.put(e, db, 0, BF, "Hill Giant")
	assert_true(Play.activate(e, 0, dane, Play.ability(dane, "ACTIVATED", 0)).ok)
	Play.resolve(e)
	assert_eq(_name(dane), "Hill Giant")
	assert_eq(Play.count_in(e, YARD, 0, "Hill Giant"), 1)


func test_body_double_copies_a_card_in_a_graveyard() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 5)
	Play.put(e, db, 1, YARD, "Serra Angel")
	Play.put(e, db, 0, YARD, "Giant Growth")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Body Double")).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Serra Angel") != null)


func test_spark_double_gets_its_counter() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 4)
	Play.put(e, db, 0, BF, "Isamaru, Hound of Konda")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Spark Double")).ok)
	Play.resolve(e)
	var two: Array = []
	for o in e.state.objects.values():
		if (o as GameObject).zone == BF and (o as GameObject).definition is CardDefinition and _name(o) == "Isamaru, Hound of Konda":
			two.append(o)
	assert_eq(two.size(), 2, "the copy isn't legendary")
	assert_eq(two.map(func(o) -> int: return int((o as GameObject).counters.get("+1/+1", 0))).max(), 1)


func test_protean_raider_needs_an_attack() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 2)
	Play.lands(e, db, 0, "Mountain", 1)
	Play.put(e, db, 1, BF, "Serra Angel")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Protean Raider")).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Protean Raider") != null, "no attack, no copy")


func test_loki_turns_the_others() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 1)
	var loki = Play.put(e, db, 0, BF, "Loki, Lord of Misrule")
	loki.summoned_this_turn = false
	var angel = Play.put(e, db, 0, BF, "Serra Angel")
	var bears = Play.put(e, db, 0, BF, "Grizzly Bears")
	var theirs = Play.put(e, db, 1, BF, "Hill Giant")
	assert_true(Play.activate(e, 0, loki, Play.ability(loki, "ACTIVATED", 0), [angel.object_id]).ok)
	Play.resolve(e)
	assert_eq(_name(bears), "Serra Angel")
	assert_eq(_name(loki), "Serra Angel")
	assert_eq(_name(theirs), "Hill Giant")
