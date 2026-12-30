@tool
extends McpTestSuite
## Attacking planeswalkers and battles (CR 508.1b, 310), and the wordings that tell them from the player: AttackTargets, AttackWords.

const Play := preload("res://tests/engine/catalog_play.gd")
const AiBlocks := preload("res://engine/session/ai_blocks.gd")

const CARDS := ["Jace Beleren", "Invasion of Zendikar", "Thrasta, Tempest's Roar", "Onakke Oathkeeper", "Baird, Steward of Argive", "Raid Bombardment",
	"Ninja of the Deep Hours", "Propaganda", "Kazuul, Tyrant of the Cliffs", "Mangara, the Diplomat", "Deeproot Wayfinder", "War Historian",
	"Thrashing Frontliner", "Onakke Javelineer", "Search the Premises", "Blood Reckoning", "Oath of Kaya", "Tomik, Orzhov Lawmage", "Sphere of Safety"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Swamp", "Lightning Bolt", "Colossal Dreadmaw", "Hero's Downfall",
	"Ornithopter", "Murder"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const MAIN2 := EngineEnums.Step.POSTCOMBAT_MAIN

var db


func suite_name() -> String:
	return "engine_attack_targets"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


## Their Jace with `loyalty`.
func _jace(e: RulesEngine, loyalty: int = 3, pid: int = 1) -> GameObject:
	var j := Play.put(e, db, pid, BF, "Jace Beleren")
	j.counters["loyalty"] = loyalty
	return j


func _walker(e: RulesEngine, pid: int, name: String) -> GameObject:
	return Play.put(e, db, pid, BF, name)


# --- Planeswalkers ----------------------------------------------------------------------------------------------------------------------

func test_a_planeswalker_loses_loyalty_and_the_player_no_life() -> void:
	var e := Play.new_game(db)
	var j := _jace(e, 5)
	var bear := _walker(e, 0, "Grizzly Bears")
	var giant := _walker(e, 0, "Hill Giant")
	assert_eq(Play.combat(e, [bear, giant], {}, MAIN2, Callable(), {bear: j}), "")
	assert_eq(int(j.counters["loyalty"]), 3, "2 damage to Jace")
	assert_eq(Play.life(e, 1), 37, "the Giant hit the player")


func test_a_planeswalker_can_be_attacked_to_death() -> void:
	var e := Play.new_game(db)
	var j := _jace(e, 3)
	var giant := _walker(e, 0, "Hill Giant")
	assert_eq(Play.combat(e, [giant], {}, MAIN2, Callable(), {giant: j}), "")
	assert_eq(Play.on_battlefield(e, 1, "Jace Beleren"), null)
	assert_eq(Play.life(e, 1), 40)


func test_its_controller_can_block_for_it() -> void:
	var e := Play.new_game(db)
	var j := _jace(e, 3)
	var giant := _walker(e, 0, "Hill Giant")
	var wall := _walker(e, 1, "Onakke Oathkeeper")
	Play.lands(e, db, 0, "Mountain", 1)
	assert_eq(Play.combat(e, [giant], {giant: wall}, MAIN2, Callable(), {giant: j}), "")
	assert_eq(int(j.counters["loyalty"]), 3)


func test_trample_goes_through_to_the_planeswalker() -> void:
	var e := Play.new_game(db)
	var j := _jace(e, 6)
	var maw := _walker(e, 0, "Colossal Dreadmaw")
	var bear := _walker(e, 1, "Grizzly Bears")
	assert_eq(Play.combat(e, [maw], {maw: bear}, MAIN2, Callable(), {maw: j}), "")
	assert_eq(int(j.counters["loyalty"]), 2, "6 power, 2 to the Bears")
	assert_eq(Play.life(e, 1), 40)


func test_trample_over_planeswalkers() -> void:
	var e := Play.new_game(db)
	var j := _jace(e, 3)
	var t := _walker(e, 0, "Thrasta, Tempest's Roar")
	assert_eq(Play.combat(e, [t], {}, MAIN2, Callable(), {t: j}), "")
	assert_eq(Play.on_battlefield(e, 1, "Jace Beleren"), null)
	assert_eq(Play.life(e, 1), 36, "7 power, 3 loyalty")


func test_a_planeswalker_that_left_takes_the_damage_with_it() -> void:
	var e := Play.new_game(db)
	var j := _jace(e, 3)
	var giant := _walker(e, 0, "Hill Giant")
	assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.DECLARE_BLOCKERS, Callable(), {giant: j}), "")
	e.state.zones.move(j.object_id, EngineEnums.ZoneId.GRAVEYARD, 1)
	Play.to_step(e, MAIN2)
	assert_eq(Play.life(e, 1), 40, "nothing to deal it to (CR 506.4c)")


func test_only_things_you_can_attack() -> void:
	var e := Play.new_game(db)
	var mine := _jace(e, 3, 0)
	var bear := _walker(e, 0, "Grizzly Bears")
	var theirs := _walker(e, 1, "Hill Giant")
	assert_ne(Play.combat(e, [bear], {}, MAIN2, Callable(), {bear: mine}), "", "my own planeswalker")
	assert_ne(Play.combat(e, [bear], {}, MAIN2, Callable(), {bear: theirs}), "", "a creature")
	assert_eq(Play.life(e, 1), 40)


func test_ninjutsu_attacks_the_same_planeswalker() -> void:
	var e := Play.new_game(db)
	var j := _jace(e, 5)
	Play.lands(e, db, 0, "Island", 2)
	var orni := _walker(e, 0, "Ornithopter")
	Play.put(e, db, 0, HAND, "Ninja of the Deep Hours")
	assert_eq(Play.combat(e, [orni], {}, EngineEnums.Step.DECLARE_BLOCKERS, Callable(), {orni: j}), "")
	var acts: Array = e.kw.special_actions(0).filter(func(a: Variant) -> bool: return str(a.extra.get("special", "")) == "ninjutsu")
	assert_gt(acts.size(), 0, "ninjutsu offered")
	assert_true(e.submit(acts[0]).ok)
	Play.to_step(e, MAIN2)
	assert_eq(int(j.counters["loyalty"]), 3)
	assert_eq(Play.life(e, 1), 40)
	assert_ne(Play.on_battlefield(e, 0, "Ninja of the Deep Hours"), null)


# --- "You" and "you or planeswalkers you control" ---------------------------------------------------------------------------------------

func test_propaganda_only_guards_the_player() -> void:
	var e := Play.new_game(db)
	var j := _jace(e, 5)
	_walker(e, 1, "Propaganda")
	var bear := _walker(e, 0, "Grizzly Bears")
	assert_eq(Play.combat(e, [bear], {}, MAIN2, Callable(), {bear: j}), "")
	assert_eq(int(j.counters["loyalty"]), 3, "no {2} asked")


func test_baird_guards_both() -> void:
	var e := Play.new_game(db)
	var j := _jace(e, 5)
	_walker(e, 1, "Baird, Steward of Argive")
	var bear := _walker(e, 0, "Grizzly Bears")
	Play.combat(e, [bear], {}, MAIN2, Callable(), {bear: j})
	assert_eq(int(j.counters["loyalty"]), 5, "can't pay {1}: it stays home")
	assert_false(bear.tapped)
	var e2 := Play.new_game(db)
	var j2 := _jace(e2, 5)
	_walker(e2, 1, "Baird, Steward of Argive")
	Play.lands(e2, db, 0, "Forest", 1)
	var bear2 := _walker(e2, 0, "Grizzly Bears")
	assert_eq(Play.combat(e2, [bear2], {}, MAIN2, Callable(), {bear2: j2}), "")
	assert_eq(int(j2.counters["loyalty"]), 3)


func test_onakke_oathkeeper_only_guards_planeswalkers() -> void:
	var e := Play.new_game(db)
	var j := _jace(e, 5)
	_walker(e, 1, "Onakke Oathkeeper")
	var bear := _walker(e, 0, "Grizzly Bears")
	Play.combat(e, [bear], {}, MAIN2, Callable(), {bear: j})
	assert_eq(int(j.counters["loyalty"]), 5, "can't pay")
	var e2 := Play.new_game(db)
	_walker(e2, 1, "Onakke Oathkeeper")
	assert_eq(Play.combat(e2, [_walker(e2, 0, "Grizzly Bears")]), "")
	assert_eq(Play.life(e2, 1), 38, "nothing to pay for the player")


func test_tomik_lets_one_creature_attack_each_planeswalker() -> void:
	var e := Play.new_game(db)
	var j := _jace(e, 5)
	_walker(e, 1, "Tomik, Orzhov Lawmage")
	var a := _walker(e, 0, "Grizzly Bears")
	var b := _walker(e, 0, "Hill Giant")
	assert_ne(Play.combat(e, [a, b], {}, MAIN2, Callable(), {a: j, b: j}), "", "two at one planeswalker")
	assert_eq(Play.combat(e, [a, b], {}, MAIN2, Callable(), {a: j}), "")
	assert_eq(int(j.counters["loyalty"]), 3)
	assert_eq(Play.life(e, 1), 37)


func test_triggers_about_you_or_your_planeswalkers() -> void:
	var e := Play.new_game(db)
	var j := _jace(e, 5)
	_walker(e, 1, "Blood Reckoning")
	_walker(e, 1, "Kazuul, Tyrant of the Cliffs")
	var bear := _walker(e, 0, "Grizzly Bears")
	assert_eq(Play.combat(e, [bear], {}, MAIN2, Callable(), {bear: j}), "")
	assert_eq(Play.life(e, 0), 39, "Blood Reckoning counts planeswalkers")
	assert_eq(Play.tokens(e, 1), 1, "you're the defending player when your planeswalker is attacked (CR 508.5)")


func test_oath_of_kaya_only_for_planeswalkers() -> void:
	for aim in [true, false]:
		var e := Play.new_game(db)
		var j := _jace(e, 5)
		_walker(e, 1, "Oath of Kaya")
		Play.resolve(e)
		var had := [Play.life(e, 0), Play.life(e, 1)]
		var bear := _walker(e, 0, "Grizzly Bears")
		assert_eq(Play.combat(e, [bear], {}, MAIN2, Callable(), {bear: j} if aim else {}), "")
		assert_eq(Play.life(e, 0) - int(had[0]), -2 if aim else 0)
		assert_eq(Play.life(e, 1) - int(had[1]), 2 if aim else -2)


func test_mangara_counts_both() -> void:
	var e := Play.new_game(db)
	var j := _jace(e, 5)
	_walker(e, 1, "Mangara, the Diplomat")
	var a := _walker(e, 0, "Grizzly Bears")
	var b := _walker(e, 0, "Hill Giant")
	var had := Play.hand(e, 1)
	assert_eq(Play.combat(e, [a, b], {}, MAIN2, Callable(), {a: j}), "")
	assert_eq(Play.hand(e, 1), had + 1, "one at you, one at Jace: two")
	var e2 := Play.new_game(db)
	_walker(e2, 1, "Mangara, the Diplomat")
	had = Play.hand(e2, 1)
	assert_eq(Play.combat(e2, [_walker(e2, 0, "Grizzly Bears")]), "")
	assert_eq(Play.hand(e2, 1), had, "only one attacker")


func test_raid_bombardment_hits_what_is_attacked() -> void:
	var e := Play.new_game(db)
	var j := _jace(e, 6)
	_walker(e, 0, "Raid Bombardment")
	var a := _walker(e, 0, "Grizzly Bears")
	var b := _walker(e, 0, "Ornithopter")
	assert_eq(Play.combat(e, [a, b], {}, MAIN2, Callable(), {a: j}), "")
	assert_eq(int(j.counters["loyalty"]), 3, "1 and 2")
	assert_eq(Play.life(e, 1), 39, "1 from the Ornithopter")


# --- Battles ----------------------------------------------------------------------------------------------------------------------------

func _siege(e: RulesEngine) -> GameObject:
	return _walker(e, 0, "Invasion of Zendikar")


func test_a_siege_enters_with_its_defense_and_its_controller_attacks_it() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 4)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Invasion of Zendikar")).ok)
	Play.resolve(e)
	var z := Play.on_battlefield(e, 0, "Invasion of Zendikar")
	assert_eq(int(z.counters.get("defense", 0)), 3)
	assert_eq(e.AttackTargets.open_to(e, 0), [z.object_id])
	assert_eq(e.AttackTargets.open_to(e, 1), [], "the one who protects it can't attack it (CR 310.8c)")
	var bear := _walker(e, 0, "Grizzly Bears")
	assert_eq(Play.combat(e, [bear], {}, MAIN2, Callable(), {bear: z}), "")
	assert_eq(int(z.counters["defense"]), 1)
	assert_eq(Play.life(e, 1), 40)


func test_a_defeated_siege_is_cast_transformed() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	var z := _siege(e)
	var giant := _walker(e, 0, "Hill Giant")
	var asked: Array = []
	assert_eq(Play.combat(e, [giant], {}, MAIN2, func(d: PlayerDecision) -> Variant:
		asked.append(d.prompt)
		return true, {giant: z}), "")
	assert_true(asked.any(func(p: String) -> bool: return p.contains("Awakened Skyclave")), str(asked))
	var sky: Array = e.state.zones.get_zone(BF).object_ids.map(func(i: int) -> GameObject: return e.state.objects[i]).filter(func(o: GameObject) -> bool:
		return (o.definition as CardDefinition).name == "Awakened Skyclave")
	assert_eq(sky.size(), 1, "its back face came down")
	assert_eq(e.power_of(sky[0]), 4)
	assert_false(sky[0].counters.has("defense"))


func test_a_defeated_siege_can_stay_in_exile() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	var z := _siege(e)
	var giant := _walker(e, 0, "Hill Giant")
	assert_eq(Play.combat(e, [giant], {}, MAIN2, func(_d: PlayerDecision) -> Variant: return false, {giant: z}), "")
	assert_eq(Play.count_in(e, EngineEnums.ZoneId.EXILE, 0, "Invasion of Zendikar"), 1)


func test_any_target_takes_a_battle() -> void:
	var e := Play.new_game(db)
	var z := _siege(e)
	Play.lands(e, db, 0, "Mountain", 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [z.object_id]).ok)
	Play.resolve(e)
	assert_eq(Play.on_battlefield(e, 0, "Invasion of Zendikar"), null, "3 damage defeats it (CR 115.4)")


func test_player_or_battle() -> void:
	var e := Play.new_game(db)
	var z := _siege(e)
	var bear := _walker(e, 1, "Grizzly Bears")
	var jav := _walker(e, 0, "Onakke Javelineer")
	var can: Array = e.targeting.legal_ids(e, Play.ability(jav).targets[0], jav.object_id)
	assert_true(can.has(z.object_id))
	assert_true(can.has(TargetingManager.PLAYER_ID_BASE + 1))
	assert_false(can.has(bear.object_id), "not a creature")
	assert_true(Play.activate(e, 0, jav, Play.ability(jav), [z.object_id]).ok)
	Play.resolve(e)
	assert_eq(int(z.counters["defense"]), 1)


func test_combat_damage_to_a_player_or_battle() -> void:
	var e := Play.new_game(db)
	var z := _siege(e)
	var way := _walker(e, 0, "Deeproot Wayfinder")
	var gy := Play.count_in(e, EngineEnums.ZoneId.GRAVEYARD, 0, "Island")
	var had := Play.count_in(e, BF, 0, "Island")
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [way], {}, MAIN2, func(d: PlayerDecision) -> Variant: return d.candidates[0] if not d.candidates.is_empty() else true, {way: z}), "")
	assert_eq(int(z.counters["defense"]), 1)
	assert_gt(Play.count_in(e, EngineEnums.ZoneId.GRAVEYARD, 0, "Island") + Play.count_in(e, BF, 0, "Island"), gy + had - 1)


func test_creatures_that_like_battles() -> void:
	var e := Play.new_game(db)
	var z := _siege(e)
	z.counters["defense"] = 9
	var h := _walker(e, 0, "War Historian")
	var t := _walker(e, 0, "Thrashing Frontliner")
	assert_false(e.has_keyword(h, "Indestructible"))
	assert_eq(Play.combat(e, [h, t], {}, MAIN2, Callable(), {h: z, t: z}), "")
	assert_true(e.has_keyword(h, "Indestructible"))
	assert_eq(e.power_of(t), 3)
	var e2 := Play.new_game(db)
	var t2 := _walker(e2, 0, "Thrashing Frontliner")
	assert_eq(Play.combat(e2, [t2]), "")
	assert_eq(e2.power_of(t2), 2, "the player isn't a battle")


# --- The bot, the session and the view --------------------------------------------------------------------------------------------------

func test_the_bot_goes_for_planeswalkers() -> void:
	var e := Play.new_game(db)
	var j := _jace(e, 3)
	var bear := _walker(e, 0, "Grizzly Bears")
	var giant := _walker(e, 0, "Hill Giant")
	assert_eq(AiBlocks.choose_aims(e, 0, 1, [bear.object_id, giant.object_id]), {giant.object_id: j.object_id})
	e.state.players[1].life = 5
	assert_eq(AiBlocks.choose_aims(e, 0, 1, [bear.object_id, giant.object_id]), {}, "all at the player for the win")


func test_the_bot_doesnt_chump_for_a_planeswalker() -> void:
	var e := Play.new_game(db)
	var j := _jace(e, 6)
	e.state.players[1].life = 2
	var maw := _walker(e, 0, "Colossal Dreadmaw")
	_walker(e, 1, "Ornithopter")
	assert_eq(Play.combat(e, [maw], {}, EngineEnums.Step.DECLARE_BLOCKERS, Callable(), {maw: j}), "")
	assert_eq(AiBlocks.choose(e, 1), {}, "it doesn't hit the player")


func test_the_view_says_what_can_be_attacked() -> void:
	var e := Play.new_game(db)
	var j := _jace(e, 3)
	var z := _siege(e)
	var v := TableView.from_engine(e, null)
	assert_eq(v.attackable, [str(j.object_id), str(z.object_id)])
	var again := TableView.from_plain(v.to_plain())
	assert_eq(again.attackable, v.attackable)
