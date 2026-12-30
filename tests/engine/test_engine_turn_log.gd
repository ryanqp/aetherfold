@tool
extends McpTestSuite

## What happened this turn (TurnLog, TallyWords), what spells cost (CostChanges, CostWords) and creature types shared with another creature,
## with real cards.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const GY := EngineEnums.ZoneId.GRAVEYARD
const EXILE := EngineEnums.ZoneId.EXILE
const P1 := TargetingManager.PLAYER_ID_BASE + 1

const CARDS := ["Stalwart Successor", "Botanical Brawler", "Codespell Cleric", "Crown of Fury", "Fugitive Droid", "Kefnet the Mindful", "Decode Transmissions",
	"That's Rough Buddy", "Defiler of Vigor", "Edgewalker", "Kadena, Slinking Sorcerer", "Vine Gecko", "Battlefield Thaumaturge", "Time Bomb", "Animar, Soul of Elements",
	"Shadow of Mortality", "Academy Loremaster", "Bloodcrazed Goblin", "Chaos Lord", "Tithe Taker", "Essence Anchor", "Rakdos, Lord of Riots", "Charging Cinderhorn",
	"Hired Claw", "Hope Estheim", "Slime Against Humanity", "Blind-Spot Giant", "Skullmulcher", "Defenders of Humanity"]
const BODIES := ["Grizzly Bears", "Island", "Mountain", "Forest", "Swamp", "Plains", "Hill Giant", "Walking Corpse", "Shock", "Angel's Mercy", "Llanowar Elves", "Mogg Fanatic",
	"Battering Craghorn", "Burst Lightning", "Seeds of Strength", "Raging Goblin", "Goblin Piker", "Ornithopter", "Giant Growth", "Opt", "Murder", "Prodigal Sorcerer"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_turn_log"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _game(mine: Array = [], theirs: Array = []) -> RulesEngine:
	var e := Play.new_game(db)
	for n in mine:
		Play.put(e, db, 0, BF, n)
	for n in theirs:
		Play.put(e, db, 1, BF, n)
	Play.resolve(e)
	return e


## Casts a card from hand and resolves it; "" or what went wrong.
func _cast(e: RulesEngine, card: String, targets: Array = [], extra: Dictionary = {}) -> String:
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, card), targets, extra)
	if not r.ok:
		return "refused: %s" % r.error
	if e.state.mode == EngineEnums.EngineMode.PAYING_COSTS:
		return "not paid"
	Play.resolve(e)
	return ""


func _untapped(e: RulesEngine) -> int:
	return (e.state.zones.get_zone(BF) as Zone).object_ids.filter(func(i: int) -> bool:
		var o: GameObject = e.state.objects[i]
		return o.controller_id == 0 and not o.tapped and (o.definition as CardDefinition).type_line.contains("Land")).size()


func _plus(o: GameObject) -> int:
	return int(o.counters.get("+1/+1", 0))


func _power(e: RulesEngine, o: GameObject) -> int:
	return int(e.layers.snapshot(e.state, o).get("power", -99))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


func test_first_counters_this_turn() -> void:
	var e := _game(["Stalwart Successor", "Botanical Brawler", "Grizzly Bears", "Forest", "Forest", "Plains", "Plains", "Forest", "Forest"])
	var brawler := Play.on_battlefield(e, 0, "Botanical Brawler")
	var bears := Play.on_battlefield(e, 0, "Grizzly Bears")
	e.add_counters(bears, "+1/+1", 1)
	Play.resolve(e)
	assert_eq(_plus(bears), 2, "one more for the first time")
	e.add_counters(bears, "+1/+1", 1)
	Play.resolve(e)
	assert_eq(_plus(bears), 3, "not the second time")
	assert_true(_plus(brawler) >= 3, "Botanical Brawler saw the first ones")


func test_second_spell() -> void:
	var e := _game(["Grizzly Bears", "Plains", "Mountain", "Mountain"])
	var bears := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_eq(_cast(e, "Codespell Cleric", [bears.object_id]), "")
	assert_eq(_plus(bears), 0, "the first spell")
	var f := _game(["Grizzly Bears", "Plains", "Mountain", "Mountain"])
	var two := Play.on_battlefield(f, 0, "Grizzly Bears")
	assert_eq(_cast(f, "Raging Goblin"), "")
	assert_eq(_cast(f, "Codespell Cleric"), "")
	var all := (f.state.zones.get_zone(BF) as Zone).object_ids.map(func(i: int) -> int: return _plus(f.state.objects[i]))
	assert_eq(all.max(), 1, "the second spell")
	assert_true(_plus(two) <= 1)


func test_kin() -> void:
	var e := _game(["Raging Goblin", "Goblin Piker", "Grizzly Bears", "Mountain", "Mountain"], ["Mogg Fanatic"])
	var raging := Play.on_battlefield(e, 0, "Raging Goblin")
	assert_eq(_cast(e, "Crown of Fury", [raging.object_id]), "")
	assert_eq(_power(e, raging), 2)
	var crown := Play.on_battlefield(e, 0, "Crown of Fury")
	assert_true(Play.activate(e, 0, crown, Play.ability(crown)).ok)
	Play.resolve(e)
	assert_eq(_power(e, raging), 2, "+1/+0 once for the enchanted creature, and the Aura is gone")
	assert_eq(_power(e, Play.on_battlefield(e, 0, "Goblin Piker")), 3, "a Goblin")
	assert_true(e.has_keyword(Play.on_battlefield(e, 0, "Goblin Piker"), "First strike"))
	assert_eq(_power(e, Play.on_battlefield(e, 1, "Mogg Fanatic")), 2, "a Goblin of the other player")
	assert_eq(_power(e, Play.on_battlefield(e, 0, "Grizzly Bears")), 2, "no Goblin")


func test_unblockable_if() -> void:
	var e := _game(["Fugitive Droid"], ["Grizzly Bears"])
	var droid := Play.on_battlefield(e, 0, "Fugitive Droid")
	droid.entered_turn = 0
	for rec in e.state.entered_this_turn.duplicate():
		e.state.entered_this_turn.erase(rec)
	assert_false(e.has_keyword(droid, "Unblockable"), "no artifact entered this turn")
	Play.put(e, db, 0, HAND, "Ornithopter")
	assert_eq(_cast(e, "Ornithopter"), "")
	assert_true(e.has_keyword(droid, "Unblockable"))


func test_cant_attack_unless() -> void:
	var e := _game(["Kefnet the Mindful", "Blind-Spot Giant", "Bloodcrazed Goblin", "Mountain"])
	var kefnet := Play.on_battlefield(e, 0, "Kefnet the Mindful")
	var giant := Play.on_battlefield(e, 0, "Blind-Spot Giant")
	var goblin := Play.on_battlefield(e, 0, "Bloodcrazed Goblin")
	assert_true(e.has_keyword(kefnet, "Can't attack"))
	assert_true(e.has_keyword(giant, "Can't block"))
	assert_true(e.has_keyword(goblin, "Can't attack"))
	while Play.hand(e, 0) < 7:
		Play.put(e, db, 0, HAND, "Island")
	Play.put(e, db, 0, BF, "Hill Giant")
	assert_false(e.has_keyword(kefnet, "Can't attack"), "seven cards")
	assert_false(e.has_keyword(giant, "Can't block"), "another Giant")
	assert_eq(_cast(e, "Shock", [P1]), "")
	assert_false(e.has_keyword(goblin, "Can't attack"), "the rival was dealt damage")
	assert_eq(Play.combat(e, [goblin], {}), "")
	assert_eq(Play.life(e, 1), 36)


func test_as_though_it_had_haste() -> void:
	var e := _game(["Chaos Lord"])
	var lord := Play.on_battlefield(e, 0, "Chaos Lord")
	lord.summoned_this_turn = true
	assert_false(e.has_keyword(lord, "Can attack as though it had haste"), "it entered this turn")
	lord.entered_turn = e.state.turn_number - 1
	for rec in e.state.entered_this_turn.duplicate():
		e.state.entered_this_turn.erase(rec)
	assert_true(e.has_keyword(lord, "Can attack as though it had haste"), "it only changed hands this turn")
	assert_eq(Play.combat(e, [lord], {}), "")
	assert_eq(Play.life(e, 1), 33)


func test_void() -> void:
	var e := _game(["Swamp", "Swamp", "Swamp", "Swamp", "Swamp", "Swamp"], ["Grizzly Bears"])
	assert_eq(_cast(e, "Decode Transmissions"), "")
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [38, 40], "nothing has left")
	var f := _game(["Swamp", "Swamp", "Swamp", "Swamp", "Swamp", "Swamp"], ["Grizzly Bears"])
	assert_eq(_cast(f, "Murder", [Play.on_battlefield(f, 1, "Grizzly Bears").object_id]), "")
	assert_eq(_cast(f, "Decode Transmissions"), "")
	assert_eq([Play.life(f, 0), Play.life(f, 1)], [40, 38], "a creature died")
	assert_eq(Play.hand(f, 0), 2)


func test_left_under_your_control() -> void:
	for died in [false, true]:
		var e := _game(["Hill Giant", "Mogg Fanatic", "Plains", "Plains"], ["Grizzly Bears"])
		var fan := Play.on_battlefield(e, 0, "Mogg Fanatic")
		if died:
			assert_true(Play.activate(e, 0, fan, Play.ability(fan), [P1]).ok)
			Play.resolve(e)
		var giant := Play.on_battlefield(e, 0, "Hill Giant")
		assert_eq(_cast(e, "That's Rough Buddy", [giant.object_id]), "")
		assert_eq(_plus(giant), 2 if died else 1)


func test_defiler_pays_life() -> void:
	var e := _game(["Defiler of Vigor", "Mountain"])
	assert_eq(_cast(e, "Grizzly Bears"), "", "{1} and 2 life")
	assert_eq(Play.life(e, 0), 38)
	assert_eq(_plus(Play.on_battlefield(e, 0, "Defiler of Vigor")), 1)
	var f := _game(["Defiler of Vigor", "Mountain", "Mountain"])
	assert_ne(_cast(f, "Giant Growth", [Play.on_battlefield(f, 0, "Defiler of Vigor").object_id]), "", "not a permanent spell")


func test_colored_part() -> void:
	var e := _game(["Edgewalker", "Mountain"])
	var cost := e.effective_cost(0, Play.put(e, db, 0, HAND, "Codespell Cleric"))
	assert_eq(cost.to_text(), "", "{W} is gone")
	assert_eq(e.effective_cost(0, Play.put(e, db, 0, HAND, "Hill Giant")).to_text(), "{3}{R}", "no Cleric")


func test_first_face_down() -> void:
	var e := _game(["Kadena, Slinking Sorcerer", "Mountain", "Mountain", "Mountain"])
	assert_eq(_cast(e, "Battering Craghorn", [], {"mode": "morph"}), "")
	assert_eq(_untapped(e), 3, "the first is free")
	assert_eq(_cast(e, "Battering Craghorn", [], {"mode": "morph"}), "")
	assert_eq(_untapped(e), 0, "the second costs {3}")


func test_first_kicked() -> void:
	var e := _game(["Vine Gecko", "Mountain", "Mountain", "Mountain", "Mountain"])
	assert_eq(_cast(e, "Burst Lightning", [P1], {"kicks": 1}), "")
	assert_eq(Play.life(e, 1), 36, "four mana for {R} and {4}")
	assert_eq(_untapped(e), 0)


func test_per_target() -> void:
	var e := _game(["Battlefield Thaumaturge", "Grizzly Bears", "Hill Giant", "Forest", "Plains"])
	var bears := Play.on_battlefield(e, 0, "Grizzly Bears").object_id
	var giant := Play.on_battlefield(e, 0, "Hill Giant").object_id
	assert_eq(_cast(e, "Seeds of Strength", [bears, giant, giant]), "")
	assert_eq(_untapped(e), 0, "{G}{W} has nothing generic to cut")
	assert_eq(_power(e, Play.on_battlefield(e, 0, "Hill Giant")), 5)


func test_time_bomb() -> void:
	var e := _game(["Time Bomb", "Mountain", "Grizzly Bears"], ["Hill Giant"])
	var bomb := Play.on_battlefield(e, 0, "Time Bomb")
	e.add_counters(bomb, "time", 3)
	assert_true(Play.activate(e, 0, bomb, Play.ability(bomb)).ok)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [37, 37])
	assert_eq(Play.on_battlefield(e, 1, "Hill Giant"), null)


func test_animar() -> void:
	var e := _game(["Animar, Soul of Elements", "Mountain"])
	e.add_counters(Play.on_battlefield(e, 0, "Animar, Soul of Elements"), "+1/+1", 3)
	assert_eq(_cast(e, "Hill Giant"), "", "{3}{R} for {R}")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Animar, Soul of Elements")), 4)


func test_the_difference() -> void:
	var e := _game(["Swamp", "Swamp", "Swamp"])
	var shadow := Play.put(e, db, 0, HAND, "Shadow of Mortality")
	assert_eq(e.effective_cost(0, shadow).to_text(), "{13}{B}{B}")
	e.state.players[0].life = 28
	assert_eq(e.effective_cost(0, shadow).to_text(), "{1}{B}{B}")
	assert_true(Play.cast(e, 0, shadow).ok)
	Play.resolve(e)
	assert_ne(Play.on_battlefield(e, 0, "Shadow of Mortality"), null)


func test_next_turns_spells_cost_more() -> void:
	var e := _game(["Academy Loremaster", "Mountain", "Mountain", "Mountain"])
	var shock := Play.put(e, db, 0, HAND, "Shock")
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN, func(_d) -> Variant: return true)
	while e.state.active_player_id != 0 or e.state.turn_number == 3:
		Play.to_step(e, EngineEnums.Step.END, func(_d) -> Variant: return true)
		Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN, func(_d) -> Variant: return true)
	assert_eq(e.effective_cost(0, shock).to_text(), "{2}{R}", "drew the extra card")


func test_tithe() -> void:
	var e := _game(["Tithe Taker"], ["Prodigal Sorcerer"])
	var shock := Play.put(e, db, 1, HAND, "Shock")
	assert_eq(e.effective_cost(1, shock).to_text(), "{1}{R}")
	var pinger := Play.on_battlefield(e, 1, "Prodigal Sorcerer")
	assert_eq(e.ability_mana(pinger, Play.ability(pinger)).to_text(), "{1}")
	e.state.active_player_id = 1
	assert_eq(e.effective_cost(1, shock).to_text(), "{R}")


func test_left_your_graveyard() -> void:
	var e := _game(["Essence Anchor"])
	var anchor := Play.on_battlefield(e, 0, "Essence Anchor")
	assert_false(Play.activate(e, 0, anchor, Play.ability(anchor)).ok)
	var card := Play.put(e, db, 0, GY, "Grizzly Bears")
	e.state.zones.move(card.object_id, HAND)
	Play.resolve(e)
	assert_true(Play.activate(e, 0, anchor, Play.ability(anchor)).ok, "a card left it")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1)


func test_life_lost_cuts_costs() -> void:
	var e := _game(["Mountain", "Mountain", "Swamp", "Swamp", "Mountain"])
	assert_ne(_cast(e, "Rakdos, Lord of Riots"), "", "nobody has lost life")
	assert_eq(_cast(e, "Shock", [P1]), "")
	assert_eq(_cast(e, "Rakdos, Lord of Riots"), "")
	var giant := Play.put(e, db, 0, HAND, "Hill Giant")
	assert_eq(e.effective_cost(0, giant).to_text(), "{1}{R}", "two life lost")


func test_no_attack_this_turn() -> void:
	for attack in [false, true]:
		var e := _game(["Charging Cinderhorn"])
		if attack:
			assert_eq(Play.combat(e, [Play.on_battlefield(e, 0, "Charging Cinderhorn")], {}), "")
		Play.to_step(e, EngineEnums.Step.END)
		Play.resolve(e)
		assert_eq(Play.life(e, 0), 40 if attack else 39)


func test_only_if_and_once() -> void:
	var e := _game(["Hired Claw", "Mountain", "Mountain", "Mountain", "Mountain", "Mountain"])
	var claw := Play.on_battlefield(e, 0, "Hired Claw")
	assert_false(Play.activate(e, 0, claw, Play.ability(claw)).ok, "nobody lost life")
	assert_eq(_cast(e, "Shock", [P1]), "")
	assert_true(Play.activate(e, 0, claw, Play.ability(claw)).ok)
	Play.resolve(e)
	assert_false(Play.activate(e, 0, claw, Play.ability(claw)).ok, "once each turn")
	assert_eq(_plus(claw), 1)


func test_life_gained_this_turn() -> void:
	var e := _game(["Hope Estheim", "Plains", "Plains", "Plains", "Plains"])
	assert_eq(_cast(e, "Angel's Mercy"), "")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq((e.state.zones.get_zone(GY, 1) as Zone).object_ids.size(), 7)


func test_slime() -> void:
	var e := _game(["Forest", "Forest", "Forest"])
	Play.put(e, db, 0, GY, "Slime Against Humanity")
	Play.put(e, db, 0, EXILE, "Slime Against Humanity")
	Play.put(e, db, 0, GY, "Grizzly Bears")
	assert_eq(_cast(e, "Slime Against Humanity"), "")
	var ooze: Array = (e.state.zones.get_zone(BF) as Zone).object_ids.map(func(i: int) -> GameObject: return e.state.objects[i]).filter(func(o: GameObject) -> bool: return o.is_token)
	assert_eq(ooze.map(func(o: GameObject) -> int: return _plus(o)), [4], "two, one in the graveyard and one in exile")


func test_devoured_draws() -> void:
	var e := _game(["Grizzly Bears", "Hill Giant", "Forest", "Forest", "Forest", "Forest", "Forest"])
	e.interactive_seats = [0]
	var eat := func(d: PlayerDecision) -> Variant: return d.candidates[-1] if d.candidates.size() > 0 else null
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Skullmulcher"))
	assert_true(r.ok, str(r.error))
	Play.resolve(e, eat)
	var gone := 2 - (e.state.zones.get_zone(BF) as Zone).object_ids.filter(func(i: int) -> bool: return (e.state.objects[i].definition as CardDefinition).name in ["Grizzly Bears", "Hill Giant"]).size()
	assert_eq(Play.hand(e, 0), gone, "a card for each creature devoured (%d)" % gone)


func test_no_creatures_and_your_turn() -> void:
	var e := _game(["Defenders of Humanity", "Plains", "Plains", "Plains", "Plains", "Plains"])
	var def_h := Play.on_battlefield(e, 0, "Defenders of Humanity")
	assert_true(Play.activate(e, 0, def_h, Play.ability(def_h), [], {"x": 2}).ok, "no creatures, own turn")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 2)
