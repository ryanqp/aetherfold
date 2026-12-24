@tool
extends McpTestSuite

## "Whenever a source you control deals damage ...", "Whenever ~ is dealt damage, ... that much ..." (TriggerManager._on_source_damage).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Chandra's Spitfire", "War Elemental", "Blaze Commando", "Tamanoa", "Ghyrson Starn, Kelermorph", "Phyrexian Obliterator", "Phyrexian Negator",
	"Jackal Pup", "Repercussion", "Satyr Firedancer", "Talon of Pain", "Niv-Mizzet, Visionary", "Chandra's Phoenix", "Spiteful Shadows", "Souls of the Faultless",
	"Curse of Stalked Prey", "Arc Trail", "Lightning Bolt", "Prodigal Sorcerer", "Grizzly Bears", "Hill Giant", "Craw Wurm", "Mountain", "Island", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const GY := EngineEnums.ZoneId.GRAVEYARD

var db: CardDatabase


func suite_name() -> String:
	return "engine_damage_triggers"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _bolt(e: RulesEngine, target: int, name: String = "Lightning Bolt", more: Array = []) -> void:
	Play.lands(e, db, 0, "Mountain", 2)
	e.priority.give(e.state, 0)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, name), [target] + more).ok, name)
	Play.resolve(e)


## Two creatures of `attacker` hit `defender` at the same time.
func _two_hit(e: RulesEngine, attacker: int, defender: int) -> void:
	var a := Play.put(e, db, attacker, BF, "Grizzly Bears")
	var b := Play.put(e, db, attacker, BF, "Hill Giant")
	e.state.combat_damage_batch += 1
	e._combat_damage_to_player(a, defender, 2)
	e._combat_damage_to_player(b, defender, 3)
	e.process_zone_events()
	Play.resolve(e)


func _p1() -> int:
	return TargetingManager.encode_player(1)


func test_noncombat_damage_to_an_opponent() -> void:
	var e := Play.new_game(db)
	var spit := Play.put(e, db, 0, BF, "Chandra's Spitfire")
	_two_hit(e, 0, 1)
	assert_eq(e.power_of(spit), 1, "combat damage doesn't count")
	_bolt(e, TargetingManager.encode_player(0))
	assert_eq(e.power_of(spit), 1, "nor damage to you")
	_bolt(e, _p1())
	assert_eq(e.power_of(spit), 4, "+3/+0")


func test_an_opponent_is_dealt_damage_once_for_all_of_it() -> void:
	var e := Play.new_game(db)
	var war := Play.put(e, db, 0, BF, "War Elemental")
	Play.resolve(e)
	if not e.state.objects.has(war.object_id):
		war = Play.put(e, db, 0, BF, "War Elemental")
	_two_hit(e, 0, 1)
	assert_eq(int(war.counters.get("+1/+1", 0)), 5, "2 + 3 at once")


func test_a_spell_that_hits_two_things_triggers_once() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Blaze Commando")
	var giant := Play.put(e, db, 1, BF, "Craw Wurm")
	_bolt(e, giant.object_id, "Arc Trail", [_p1()])
	assert_eq(giant.damage_marked, 2, "2 to the Wurm")
	assert_eq(int(Play.tokens(e, 0)), 2, "two Soldiers, not four")


func test_a_noncreature_source() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Tamanoa")
	var before: int = Play.life(e, 0)
	_bolt(e, _p1())
	assert_eq(int(Play.life(e, 0)) - before, 3, "that much life")
	_two_hit(e, 0, 1)
	assert_eq(int(Play.life(e, 0)) - before, 3, "creatures don't count")


func test_exactly_one_damage() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Ghyrson Starn, Kelermorph")
	var tim := Play.put(e, db, 0, BF, "Prodigal Sorcerer")
	tim.summoned_this_turn = false
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	assert_true(Play.activate(e, 0, tim, Play.ability(tim), [wurm.object_id]).ok, "ping the Wurm")
	Play.resolve(e)
	assert_eq(wurm.damage_marked, 3, "1, then 2 more")
	var before: int = Play.life(e, 1)
	_bolt(e, _p1())
	assert_eq(before - int(Play.life(e, 1)), 3, "3 isn't exactly 1")


func test_the_sources_controller_sacrifices() -> void:
	var e := Play.new_game(db)
	var ob := Play.put(e, db, 1, BF, "Phyrexian Obliterator")
	for _i in 4:
		Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_bolt(e, ob.object_id)
	var left := (e.state.zones.get_zone(BF) as Zone).object_ids.filter(func(i) -> bool: return e.state.objects[i].controller_id == 0).size()
	assert_eq(left, 3, "2 Mountains and 4 Bears less 3")
	assert_true(Play.on_battlefield(e, 1, "Hill Giant") != null, "the Obliterator's side keeps everything")


func test_that_much_to_its_controller() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Repercussion")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var before: int = Play.life(e, 1)
	_bolt(e, wurm.object_id)
	assert_eq(before - int(Play.life(e, 1)), 3, "the Wurm's controller")
	var pup := Play.put(e, db, 0, BF, "Jackal Pup")
	var mine: int = Play.life(e, 0)
	_bolt(e, pup.object_id)
	assert_eq(mine - int(Play.life(e, 0)), 6, "3 from the Pup and 3 from Repercussion, though it died")


func test_blocked_by_two_is_dealt_damage_once() -> void:
	var e := Play.new_game(db)
	var negator := Play.put(e, db, 0, BF, "Phyrexian Negator")
	for _i in 6:
		Play.put(e, db, 0, BF, "Mountain")
	var a := Play.put(e, db, 1, BF, "Grizzly Bears")
	var b := Play.put(e, db, 1, BF, "Grizzly Bears")
	e.state.combat_damage_batch += 1
	e._combat_damage_to_object(a, negator, 2)
	e._combat_damage_to_object(b, negator, 2)
	e.process_zone_events()
	assert_eq((e.state.stack as MagicStack).size(), 1, "one trigger")
	assert_eq(int((e.state.stack as MagicStack).top().ctx.get("amount", 0)), 4, "for all 4")


func test_that_player_controls() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Satyr Firedancer")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Hill Giant")
	_bolt(e, _p1())
	assert_false(e.state.objects.has(bears.object_id) and e.state.objects[bears.object_id].zone == BF, "3 damage to their Bears")
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null, "never yours")


func test_a_source_other_than_itself() -> void:
	var e := Play.new_game(db)
	var talon := Play.put(e, db, 0, BF, "Talon of Pain")
	_bolt(e, _p1())
	assert_eq(int(talon.counters.get("charge", 0)), 1, "the Bolt")


func test_draw_that_many() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Niv-Mizzet, Visionary")
	var cards: int = Play.hand(e, 0)
	_bolt(e, _p1())
	assert_eq(int(Play.hand(e, 0)) - cards, 3, "three cards")


func test_from_the_graveyard() -> void:
	var e := Play.new_game(db)
	var ph := Play.put(e, db, 0, GY, "Chandra's Phoenix")
	_bolt(e, _p1())
	assert_false(e.state.objects.has(ph.object_id), "it left the graveyard")
	assert_eq(int(Play.hand(e, 0)), 1, "for your hand")


func test_enchanted_creature_and_player() -> void:
	var e := Play.new_game(db)
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var aura := Play.put(e, db, 0, BF, "Spiteful Shadows")
	if not e.state.objects.has(aura.object_id) or aura.zone != BF:
		return
	aura.attached_to = wurm.object_id
	var before: int = Play.life(e, 1)
	_bolt(e, wurm.object_id)
	assert_eq(before - int(Play.life(e, 1)), 3, "the enchanted creature deals it to its controller")
