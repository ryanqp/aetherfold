@tool
extends McpTestSuite

## "That player may ...", "Each opponent may ... If they don't, ...", "Each player creates ...": engine/abilities/seat_effects.gd.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Kynaios and Tiro of Meletis", "Field of Ruin", "Veteran Explorer", "Edric, Spymaster of Trest", "Pillar Tombs of Aku", "Dreamborn Muse",
	"Descent into Avernus", "Desecration Demon", "Kwain, Itinerant Meddler", "Hunted Wumpus", "Shakedown Heavy", "Tempting Contract", "Screaming Swarm",
	"Mister Fantastic, Reed Richards", "Woodland Champion", "Raise the Alarm", "Day of the Dragons", "Vengeful Regrowth", "Desert Warfare", "Desert",
	"Gix, Yawgmoth Praetor", "Allied Strategies", "Tempt with Reflections", "Liliana, Waker of the Dead", "Lightning Bolt", "Grizzly Bears", "Hill Giant", "Craw Wurm", "Mountain", "Island", "Forest", "Plains", "Wasteland"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const LIB := EngineEnums.ZoneId.LIBRARY
const GY := EngineEnums.ZoneId.GRAVEYARD

var db: CardDatabase


func suite_name() -> String:
	return "engine_other_players"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _on(e: RulesEngine, pid: int, name: String) -> int:
	return (e.state.zones.get_zone(BF) as Zone).object_ids.filter(func(i: int) -> bool:
		return e.state.objects[i].controller_id == pid and (e.state.objects[i].definition as CardDefinition).name == name).size()


## A yes / no answer for each player; anything else takes the first option.
func _says(by: Dictionary) -> Callable:
	return func(d: PlayerDecision) -> Variant:
		return bool(by.get(d.player_id, true)) if d.kind == &"OPTIONAL_YES_NO" else null


func _upkeep(e: RulesEngine, active: int) -> void:
	e.state.active_player_id = active
	e.state.phase = EngineEnums.Phase.UNTAP
	e.state.step = EngineEnums.Step.UNTAP
	e.turn._finish_step_and_enter_next()


func test_each_player_may_put_a_land_then_opponents_who_didnt_draw() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0, 1]
	Play.put(e, db, 0, BF, "Kynaios and Tiro of Meletis")
	Play.put(e, db, 0, HAND, "Mountain")
	Play.put(e, db, 1, HAND, "Mountain")
	e.state.step = EngineEnums.Step.END_COMBAT
	e.state.phase = EngineEnums.Phase.MAIN_2
	e.state.step = EngineEnums.Step.POSTCOMBAT_MAIN
	e.turn._finish_step_and_enter_next()
	Play.resolve(e, _says({0: false, 1: false}))
	assert_eq(int(Play.hand(e, 0)), 2, "your card drawn, the land kept; you never draw for not doing it")
	assert_eq(int(Play.hand(e, 1)), 2, "the opponent who didn't draws one")


func test_field_of_ruin_and_each_player_searches() -> void:
	var e := Play.new_game(db, "Forest")
	var field := Play.put(e, db, 0, BF, "Field of Ruin")
	Play.lands(e, db, 0, "Mountain", 2)
	var waste := Play.put(e, db, 1, BF, "Wasteland")
	assert_true(Play.activate(e, 0, field, Play.ability(field, &"ACTIVATED", 0), [waste.object_id]).ok, "Field of Ruin")
	Play.resolve(e)
	assert_eq(_on(e, 1, "Wasteland"), 0, "destroyed")
	assert_eq([_on(e, 0, "Forest"), _on(e, 1, "Forest")], [1, 1], "a basic for each player, under their own control")


func test_its_controller_may_draw() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, BF, "Edric, Spymaster of Trest")
	var mine := Play.put(e, db, 1, BF, "Grizzly Bears")
	var before: Array = [int(Play.hand(e, 0)), int(Play.hand(e, 1))]
	e.state.combat_damage_batch += 1
	e._combat_damage_to_player(mine, 0, 2)
	e.process_zone_events()
	Play.resolve(e)
	assert_eq([int(Play.hand(e, 0)), int(Play.hand(e, 1))], [before[0], before[1] + 1], "the creature's controller draws")


func test_that_player_may_sacrifice_or_else() -> void:
	for gives in [true, false]:
		var e := Play.new_game(db)
		e.interactive_seats = [0, 1]
		Play.put(e, db, 0, BF, "Pillar Tombs of Aku")
		Play.put(e, db, 1, BF, "Grizzly Bears")
		Play.put(e, db, 0, BF, "Hill Giant")
		_upkeep(e, 1)
		Play.resolve(e, _says({1: gives}))
		assert_eq(_on(e, 1, "Grizzly Bears"), 0 if gives else 1, "their own creature")
		assert_eq(_on(e, 0, "Hill Giant"), 1, "never yours")
		assert_eq(int(Play.life(e, 1)), 40 if gives else 35, "5 life if they don't")
		assert_eq(_on(e, 0, "Pillar Tombs of Aku"), 1 if gives else 0, "and the Tombs go")


func test_with_nothing_to_sacrifice_nobody_is_asked() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0, 1]
	Play.put(e, db, 0, BF, "Pillar Tombs of Aku")
	_upkeep(e, 1)
	Play.resolve(e, _says({1: true}))
	assert_eq(int(Play.life(e, 1)), 35, "no creature: 5 life")


func test_x_is_counted_for_that_player() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Dreamborn Muse")
	for _i in 3:
		Play.put(e, db, 1, HAND, "Mountain")
	Play.put(e, db, 0, HAND, "Mountain")
	_upkeep(e, 1)
	Play.resolve(e)
	assert_eq((e.state.zones.get_zone(GY, 1) as Zone).object_ids.size(), 3, "their hand, not yours")
	assert_eq((e.state.zones.get_zone(GY, 0) as Zone).object_ids.size(), 0, "only them")


func test_each_player_makes_treasures_and_one_deal_of_damage() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Descent into Avernus")
	_upkeep(e, 0)
	Play.resolve(e)
	assert_eq([int(Play.tokens(e, 0)), int(Play.tokens(e, 1))], [2, 2], "two Treasures each")
	assert_eq([int(Play.life(e, 0)), int(Play.life(e, 1))], [38, 38], "2 damage to each player, once")


func test_any_opponent_may() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0, 1]
	var demon := Play.put(e, db, 0, BF, "Desecration Demon")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	e.turn._finish_step_and_enter_next()
	Play.resolve(e, _says({1: true}))
	assert_eq(_on(e, 1, "Grizzly Bears"), 0, "they paid with their Bears")
	assert_true(demon.tapped, "tapped")
	assert_eq(int(demon.counters.get("+1/+1", 0)), 1, "and one counter")


func test_each_who_drew_gains_life() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0, 1]
	var kwain := Play.put(e, db, 0, BF, "Kwain, Itinerant Meddler")
	assert_true(Play.activate(e, 0, kwain, Play.ability(kwain)).ok, "Kwain")
	Play.resolve(e, _says({0: true, 1: false}))
	assert_eq([int(Play.life(e, 0)), int(Play.life(e, 1))], [41, 40], "only the one who drew")
	assert_eq([int(Play.hand(e, 0)), int(Play.hand(e, 1))], [1, 0], "one card")


func test_for_each_opponent_who_does_you_get_one() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Tempting Contract")
	_upkeep(e, 0)
	Play.resolve(e)
	assert_eq([int(Play.tokens(e, 0)), int(Play.tokens(e, 1))], [1, 1], "a Treasure each")


func test_put_a_creature_from_their_hand() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, HAND, "Craw Wurm")
	Play.put(e, db, 0, HAND, "Hill Giant")
	Play.lands(e, db, 0, "Forest", 4)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Hunted Wumpus")).ok, "Wumpus")
	Play.resolve(e)
	assert_eq(_on(e, 1, "Craw Wurm"), 1, "theirs comes in under their control")
	assert_eq(_on(e, 0, "Hill Giant"), 0, "each OTHER player")


func test_that_player_may_pay() -> void:
	for pays in [true, false]:
		var e := Play.new_game(db)
		e.interactive_seats = [0, 1]
		Play.put(e, db, 0, BF, "Gix, Yawgmoth Praetor")
		var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
		e.state.combat_damage_batch += 1
		e._combat_damage_to_player(bears, 1, 2)
		e.process_zone_events()
		Play.resolve(e, _says({0: pays}))
		assert_eq(int(Play.life(e, 0)), 39 if pays else 40, "1 life")
		assert_eq(int(Play.hand(e, 0)), 1 if pays else 0, "for a card")


func test_counts_what_that_player_has() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 5)
	for l in ["Mountain", "Forest", "Plains"]:
		Play.lands(e, db, 1, l, 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Allied Strategies"), [TargetingManager.encode_player(1)]).ok, "Allied Strategies")
	Play.resolve(e)
	assert_eq(int(Play.hand(e, 1)), 3, "their three basic land types, not your one")


func test_the_target_is_still_that_creature() -> void:
	var e := Play.new_game(db)
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	Play.lands(e, db, 0, "Island", 4)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Tempt with Reflections"), [wurm.object_id]).ok, "Tempt with Reflections")
	Play.resolve(e)
	assert_eq([_on(e, 0, "Craw Wurm"), _on(e, 1, "Craw Wurm")], [3, 1], "a copy for you, one for them, and one more for you")


func test_who_cant_loses_life() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, HAND, "Mountain")
	var lili := Play.put(e, db, 0, BF, "Liliana, Waker of the Dead")
	lili.counters["loyalty"] = 4
	var plus := Play.ability(lili)
	assert_true(Play.activate(e, 0, lili, plus).ok, "+1")
	Play.resolve(e)
	assert_eq([int(Play.life(e, 0)), int(Play.life(e, 1))], [40, 40], "they discarded, and you aren't an opponent")
	lili.loyalty_turn = -1
	assert_true(Play.activate(e, 0, lili, plus).ok, "+1 again")
	Play.resolve(e)
	assert_eq([int(Play.life(e, 0)), int(Play.life(e, 1))], [40, 37], "nothing to discard: 3 life")


# --- "That many" always counts something ------------------------------------------------

func test_attack_triggers_know_how_many() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Screaming Swarm")
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	e.triggers._on_attack(e, _attack_event([a.object_id, b.object_id]))
	assert_eq(int((e.state.stack as MagicStack).top().ctx.get("amount", 0)), 2, "two attackers")


func _attack_event(ids: Array) -> GameEvent:
	var ev := GameEvent.new()
	ev.player_id = 0
	ev.payload = {"attackers": ids}
	return ev


func test_one_or_more_tokens_entering_is_one_trigger() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Mister Fantastic, Reed Richards")
	var champ := Play.put(e, db, 0, BF, "Woodland Champion")
	Play.lands(e, db, 0, "Plains", 2)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Raise the Alarm")).ok, "two Soldiers")
	Play.resolve(e)
	assert_eq(int(Play.tokens(e, 0)), 2, "two tokens")
	assert_eq(int(Play.hand(e, 0)), 1, "one card, not two")
	assert_eq(int(champ.counters.get("+1/+1", 0)), 2, "that many: two counters")


func test_exile_all_then_that_many() -> void:
	var e := Play.new_game(db)
	for _i in 3:
		Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.lands(e, db, 0, "Mountain", 7)
	Play.lands(e, db, 0, "Island", 3)
	var day := Play.put(e, db, 0, HAND, "Day of the Dragons")
	Play.cast(e, 0, day)
	Play.resolve(e)
	assert_eq(int(Play.tokens(e, 0)), 3, "three Dragons for three Bears")
	assert_eq(_on(e, 1, "Hill Giant"), 1, "only yours are exiled")


func test_that_many_of_a_condition() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Desert Warfare")
	Play.lands(e, db, 0, "Desert", 6)
	e.turn._finish_step_and_enter_next()
	Play.resolve(e)
	assert_eq(int(Play.tokens(e, 0)), 6, "one for each of the six Deserts")
