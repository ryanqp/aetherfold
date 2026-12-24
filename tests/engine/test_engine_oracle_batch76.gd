@tool
extends McpTestSuite

## Real catalog cards: abilities that happen at a later step, cards picked from a graveyard without a target, milled cards, rad counters,
## "if you can't", lists of mixed descriptions, and who controls a card put onto the battlefield.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Pact of Negation", "Rust Elemental", "Argent Sphinx", "Dragon Mask", "Goblin Kites", "Phytotitan", "The Eternal Wanderer", "Glowing One",
	"Greenbelt Rampager", "Aberrant Researcher // Perfected Form", "Purge", "Flame of Anor", "Spider-Punk", "Targ Wrangler", "Gorging Vulture", "Heed the Mists",
	"Acclaimed Contender", "Breaking // Entering", "Something Worth Saving", "Ainok Wayfarer", "Screeching Scorchbeast", "Turn to Mist", "Sparkspitter",
	"Talas Researcher", "Victual Sliver", "Winged Sliver", "Goryo's Vengeance", "Grave Upheaval", "Godo, Bandit Warlord", "Abeyance", "Stupefying Touch", "Rise from the Grave", "Prodigal Sorcerer",
	"Grizzly Bears", "Hill Giant", "Shivan Dragon", "Lightning Bolt", "Ornithopter", "Black Knight", "Walking Corpse", "Air Elemental", "Counterspell",
	"Sol Ring", "Bonesplitter", "Snapcaster Mage", "Plains", "Island", "Swamp", "Mountain", "Forest"]

const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVE := EngineEnums.ZoneId.GRAVEYARD
const LIB := EngineEnums.ZoneId.LIBRARY

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch76"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _bf(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, BF, card_name)


func _hand(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, HAND, card_name)


func _grave(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, GRAVE, card_name)


## On top of the library (the first name ends up on top).
func _top(engine: RulesEngine, pid: int, names: Array) -> void:
	var lib: Zone = engine.state.zones.get_zone(LIB, pid)
	for i in range(names.size() - 1, -1, -1):
		var c := Play.put(engine, db, pid, LIB, str(names[i]))
		lib.object_ids.erase(c.object_id)
		lib.object_ids.push_front(c.object_id)


## The step begins, `turns` turns from now.
func _step(engine: RulesEngine, step: int, pid: int = 0, turns: int = 0, answer: Callable = Callable()) -> void:
	engine.state.turn_number += turns
	engine.state.active_player_id = pid
	engine.state.step = step
	engine.triggers._on_step_begin(engine, step, pid)
	Play.resolve(engine, answer)


func _player(pid: int) -> int:
	return TargetingManager.encode_player(pid)


func _no(_dec: PlayerDecision) -> Variant:
	return false


func _cast(engine: RulesEngine, card_name: String, land: String, n: int, targets: Array = [], extra: Dictionary = {}) -> void:
	Play.lands(engine, db, 0, land, n)
	var r := Play.cast(engine, 0, _hand(engine, 0, card_name), targets, extra)
	assert_true(r.ok, "%s: %s" % [card_name, r.error])
	Play.resolve(engine)


func test_every_line_is_read() -> void:
	for n in ["Pact of Negation", "Rust Elemental", "Argent Sphinx", "Dragon Mask", "Goblin Kites", "Phytotitan", "Glowing One", "Greenbelt Rampager", "Purge",
			"Flame of Anor", "Targ Wrangler", "Gorging Vulture", "Heed the Mists", "Acclaimed Contender", "Something Worth Saving", "Ainok Wayfarer", "Turn to Mist",
			"Abeyance", "Stupefying Touch"]:
		var d := db.definition_for(n)
		assert_true(d != null, n)
		if d != null:
			assert_eq(db.unread_lines(d), [], n)


# --- Who controls it ---------------------------------------------------------------------------------------------------------------

func test_a_card_put_onto_the_battlefield_is_yours_whichever_player_you_are() -> void:
	for pid in 2:
		var engine := Play.new_game(db)
		var dead := _grave(engine, 1 - pid, "Shivan Dragon")
		engine.state.active_player_id = pid
		engine.priority.give(engine.state, pid)
		Play.lands(engine, db, pid, "Swamp", 5)
		var r := Play.cast(engine, pid, _hand(engine, pid, "Rise from the Grave"), [dead.object_id])
		assert_true(r.ok, r.error)
		Play.resolve(engine)
		var dragon := Play.on_battlefield(engine, pid, "Shivan Dragon")
		assert_true(dragon != null, "player %d controls it" % pid)
		if dragon == null:
			continue
		assert_eq(dragon.owner_id, 1 - pid, "still owned by the other player")
		engine.destroy_permanent(dragon)
		assert_eq(Play.count_in(engine, GRAVE, 1 - pid, "Shivan Dragon"), 1, "it dies into its owner's graveyard")


# --- At a later step ---------------------------------------------------------------------------------------------------------------

func test_pact_asks_for_its_mana_next_upkeep() -> void:
	for pays in [true, false]:
		var engine := Play.new_game(db)
		engine.interactive_seats = [0]
		Play.lands(engine, db, 1, "Mountain", 1)
		engine.priority.give(engine.state, 1)
		assert_true(Play.cast(engine, 1, _hand(engine, 1, "Lightning Bolt"), [_player(0)]).ok, "Bolt")
		var bolt := (engine.state.stack as MagicStack).top()
		engine.submit(Fixtures.pass_priority(1))
		assert_true(Play.cast(engine, 0, _hand(engine, 0, "Pact of Negation"), [bolt.stack_id]).ok, "free")
		Play.resolve(engine)
		assert_eq(Play.life(engine, 0), 40, "countered")
		_step(engine, EngineEnums.Step.UPKEEP, 1, 1)
		assert_false(engine.state.players[0].lost, "not in the other player's upkeep")
		Play.lands(engine, db, 0, "Island", 5)
		_step(engine, EngineEnums.Step.UPKEEP, 0, 1, Callable() if pays else _no)
		assert_eq(engine.state.players[0].lost, not pays, "paid" if pays else "not paid")
		_step(engine, EngineEnums.Step.UPKEEP, 0, 2, _no)
		assert_eq(engine.state.players[0].lost, not pays, "only once")


func test_exiled_and_back_at_the_next_end_step() -> void:
	var engine := Play.new_game(db)
	var sphinx := _bf(engine, 0, "Argent Sphinx")
	for _i in 3:
		_bf(engine, 0, "Ornithopter")
	Play.lands(engine, db, 0, "Island", 1)
	assert_true(Play.activate(engine, 0, sphinx, Play.ability(sphinx)).ok, "metalcraft")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EXILE, 0, "Argent Sphinx"), 1, "exiled")
	_step(engine, EngineEnums.Step.END)
	assert_true(Play.on_battlefield(engine, 0, "Argent Sphinx") != null, "and back")


func test_it_is_the_creature_not_the_artifact() -> void:
	var engine := Play.new_game(db)
	var mask := _bf(engine, 0, "Dragon Mask")
	var bears := _bf(engine, 0, "Grizzly Bears")
	Play.lands(engine, db, 0, "Island", 3)
	assert_true(Play.activate(engine, 0, mask, Play.ability(mask), [bears.object_id]).ok, "used")
	Play.resolve(engine)
	assert_eq(engine.power_of(bears), 4, "+2/+2")
	_step(engine, EngineEnums.Step.END)
	assert_eq(Play.count_in(engine, HAND, 0, "Grizzly Bears"), 1, "the Bears go back to hand")
	assert_true(Play.on_battlefield(engine, 0, "Dragon Mask") != null, "the Mask stays")


func test_the_coin_is_flipped_and_acted_on_later() -> void:
	var seen := {}
	for sd in 24:
		var engine := Play.new_game(db)
		engine.state.rng.setup(sd)
		var kites := _bf(engine, 0, "Goblin Kites")
		var bears := _bf(engine, 0, "Grizzly Bears")
		Play.lands(engine, db, 0, "Mountain", 1)
		assert_true(Play.activate(engine, 0, kites, Play.ability(kites), [bears.object_id]).ok, "used")
		Play.resolve(engine)
		assert_true(engine.has_keyword(bears, "Flying"), "flying")
		assert_true(Play.on_battlefield(engine, 0, "Grizzly Bears") != null, "nothing is sacrificed yet")
		_step(engine, EngineEnums.Step.END)
		seen[Play.on_battlefield(engine, 0, "Grizzly Bears") != null] = true
	assert_eq(seen.size(), 2, "sometimes it's sacrificed, sometimes not")


func test_phytotitan_comes_back_tapped() -> void:
	var engine := Play.new_game(db)
	engine.destroy_permanent(_bf(engine, 0, "Phytotitan"))
	Play.resolve(engine)
	_step(engine, EngineEnums.Step.UPKEEP, 1, 1)
	assert_true(Play.on_battlefield(engine, 0, "Phytotitan") == null, "not in the opponent's upkeep")
	_step(engine, EngineEnums.Step.UPKEEP, 0, 1)
	var back := Play.on_battlefield(engine, 0, "Phytotitan")
	assert_true(back != null, "in its owner's")
	assert_true(back != null and back.tapped, "tapped")


func test_returned_at_its_owners_end_step() -> void:
	var engine := Play.new_game(db)
	var walker := _bf(engine, 0, "The Eternal Wanderer")
	walker.counters["loyalty"] = 5
	var giant := _bf(engine, 1, "Hill Giant")
	assert_true(Play.activate(engine, 0, walker, Play.ability(walker), [giant.object_id]).ok, "+1")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EXILE, 1, "Hill Giant"), 1, "exiled")
	_step(engine, EngineEnums.Step.END, 0)
	assert_true(Play.on_battlefield(engine, 1, "Hill Giant") == null, "not at your end step")
	_step(engine, EngineEnums.Step.END, 1, 1)
	assert_true(Play.on_battlefield(engine, 1, "Hill Giant") != null, "at theirs")


# --- If you can't ------------------------------------------------------------------------------------------------------------------

func test_if_you_cant_covers_the_whole_sentence() -> void:
	var engine := Play.new_game(db)
	var rust := _bf(engine, 0, "Rust Elemental")
	_bf(engine, 0, "Ornithopter")
	_step(engine, EngineEnums.Step.UPKEEP)
	assert_eq([Play.count_in(engine, GRAVE, 0, "Ornithopter"), rust.tapped, Play.life(engine, 0)], [1, false, 40], "an artifact was sacrificed: nothing else happens")
	_step(engine, EngineEnums.Step.UPKEEP, 0, 2)
	assert_eq([rust.tapped, Play.life(engine, 0)], [true, 36], "nothing to sacrifice: tapped, and 4 life")


func test_greenbelt_rampager() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Forest", 1)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Greenbelt Rampager")).ok, "cast")
	Play.resolve(engine)
	assert_eq([Play.count_in(engine, HAND, 0, "Greenbelt Rampager"), engine.state.players[0].energy], [1, 1], "no energy: back to hand, and one energy")
	engine.state.players[0].energy = 2
	Play.lands(engine, db, 0, "Forest", 1)
	assert_true(Play.cast(engine, 0, engine.state.objects[engine.state.zones.get_zone(HAND, 0).object_ids[0]]).ok, "again")
	Play.resolve(engine)
	assert_true(Play.on_battlefield(engine, 0, "Greenbelt Rampager") != null, "paid: it stays")
	assert_eq(engine.state.players[0].energy, 0, "and no energy back")


# --- Milled cards ------------------------------------------------------------------------------------------------------------------

func test_life_for_each_creature_milled() -> void:
	var engine := Play.new_game(db)
	_top(engine, 0, ["Grizzly Bears", "Lightning Bolt", "Hill Giant", "Island"])
	_cast(engine, "Gorging Vulture", "Swamp", 3)
	assert_eq(Play.life(engine, 0), 42, "two creatures")


func test_draw_the_milled_cards_mana_value() -> void:
	var engine := Play.new_game(db)
	_top(engine, 0, ["Hill Giant"])
	_cast(engine, "Heed the Mists", "Island", 5)
	assert_eq(Play.hand(engine, 0), 4, "Hill Giant costs four")


func test_take_a_permanent_card_that_was_milled() -> void:
	var engine := Play.new_game(db)
	_grave(engine, 0, "Shivan Dragon")
	_top(engine, 0, ["Lightning Bolt", "Hill Giant", "Lightning Bolt", "Lightning Bolt"])
	_cast(engine, "Something Worth Saving", "Forest", 2)
	assert_eq(Play.count_in(engine, HAND, 0, "Hill Giant"), 1, "the only permanent card milled")
	assert_eq(Play.count_in(engine, GRAVE, 0, "Shivan Dragon"), 1, "a card that was there before isn't one of them")
	assert_eq(Play.life(engine, 0), 41, "1 life")


func test_a_land_or_a_counter() -> void:
	for land in [true, false]:
		var engine := Play.new_game(db)
		_top(engine, 0, ["Lightning Bolt", "Forest" if land else "Lightning Bolt", "Lightning Bolt"])
		_cast(engine, "Ainok Wayfarer", "Forest", 2)
		var dog := Play.on_battlefield(engine, 0, "Ainok Wayfarer")
		assert_eq([Play.hand(engine, 0), int(dog.counters.get("+1/+1", 0))], [1, 0] if land else [0, 1], "a land card" if land else "no land card")


# --- Rad counters (CR 728) ---------------------------------------------------------------------------------------------------------

func test_rad_counters_mill_and_hurt() -> void:
	var engine := Play.new_game(db)
	engine.state.players[1].rad = 3
	_top(engine, 1, ["Lightning Bolt", "Island", "Hill Giant"])
	_step(engine, EngineEnums.Step.PRECOMBAT_MAIN, 0)
	assert_eq(engine.state.players[1].rad, 3, "not in the other player's main phase")
	_step(engine, EngineEnums.Step.PRECOMBAT_MAIN, 1, 1)
	assert_eq(engine.state.zones.get_zone(GRAVE, 1).object_ids.size(), 3, "three cards milled")
	assert_eq([Play.life(engine, 1), engine.state.players[1].rad], [38, 1], "two nonland cards: 2 life and two rad counters")


func test_whenever_a_nonland_card_is_milled() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 0, "Glowing One")
	engine.state.players[1].rad = 3
	_top(engine, 1, ["Lightning Bolt", "Island", "Hill Giant"])
	_step(engine, EngineEnums.Step.PRECOMBAT_MAIN, 1, 1)
	assert_eq(Play.life(engine, 0), 42, "1 life for each nonland card")


# --- Lists -------------------------------------------------------------------------------------------------------------------------

func test_artifact_creature_or_black_creature() -> void:
	var engine := Play.new_game(db)
	var q: Dictionary = (Play.ability(_hand(engine, 0, "Purge"), &"SPELL").targets[0] as Dictionary)["query"]
	for row in [["Ornithopter", true], ["Black Knight", true], ["Grizzly Bears", false], ["Sol Ring", false]]:
		var o := _bf(engine, 1, str(row[0]))
		assert_eq(Query._matches(o, o, q), row[1], str(row[0]))


func test_legendary_goes_with_its_own_word_only() -> void:
	var engine := Play.new_game(db)
	var con := _bf(engine, 0, "Acclaimed Contender")
	var look: AbilityEffect = Play.ability(con, &"TRIGGERED").effects[0]
	var f: Dictionary = (look.params["take"] as Dictionary)["filter"]
	for row in [["Black Knight", true], ["Bonesplitter", true], ["Stupefying Touch", true], ["Sol Ring", false], ["Grizzly Bears", false]]:
		var o := _hand(engine, 0, str(row[0]))
		assert_eq(Query._matches(o, con, f), row[1], str(row[0]))


func test_token_features_are_given_once() -> void:
	var engine := Play.new_game(db)
	var sp := _bf(engine, 0, "Sparkspitter")
	_hand(engine, 0, "Island")
	Play.lands(engine, db, 0, "Mountain", 1)
	assert_true(Play.activate(engine, 0, sp, Play.ability(sp)).ok, "used")
	Play.resolve(engine)
	var spark := Play.on_battlefield(engine, 0, "Spark Elemental")
	assert_true(spark != null, "Spark Elemental")
	if spark != null:
		assert_eq((spark.definition as CardDefinition).abilities.filter(func(a) -> bool: return (a as Ability).kind == &"TRIGGERED").size(), 1, "one trigger, not two")
		_step(engine, EngineEnums.Step.END)
		assert_true(Play.on_battlefield(engine, 0, "Spark Elemental") == null, "sacrificed")


# --- Limits and shared abilities ---------------------------------------------------------------------------------------------------

func test_only_before_attackers_are_declared() -> void:
	var engine := Play.new_game(db)
	var res := _bf(engine, 0, "Talas Researcher")
	var ab := Play.ability(res)
	engine.state.phase = EngineEnums.Phase.MAIN_2
	engine.state.step = EngineEnums.Step.POSTCOMBAT_MAIN
	assert_false(Play.activate(engine, 0, res, ab).ok, "too late after combat")
	engine.state.phase = EngineEnums.Phase.MAIN_1
	engine.state.step = EngineEnums.Step.PRECOMBAT_MAIN
	assert_true(Play.activate(engine, 0, res, ab).ok, "fine before it")
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), 1, "a card")


func test_all_slivers_means_everyones() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 0, "Victual Sliver")
	var theirs := _bf(engine, 1, "Winged Sliver")
	var bears := _bf(engine, 1, "Grizzly Bears")
	var count := func(o: GameObject) -> int: return engine._active_abilities(o).filter(func(a) -> bool: return (a as Ability).is_activated()).size()
	assert_eq([count.call(theirs), count.call(bears)], [1, 0], "the other player's Sliver has it, the Bears don't")


# --- Entering ----------------------------------------------------------------------------------------------------------------------

func test_the_rest_of_the_spell_finds_the_returned_creature() -> void:
	var engine := Play.new_game(db)
	var godo := _grave(engine, 0, "Godo, Bandit Warlord")
	_cast(engine, "Goryo's Vengeance", "Swamp", 2, [godo.object_id])
	var back := Play.on_battlefield(engine, 0, "Godo, Bandit Warlord")
	assert_true(back != null, "back")
	assert_true(back != null and engine.has_keyword(back, "Haste"), "with haste")
	_step(engine, EngineEnums.Step.END)
	assert_eq(Play.count_in(engine, EXILE, 0, "Godo, Bandit Warlord"), 1, "exiled at the end step")


func test_haste_with_no_duration_lasts() -> void:
	var engine := Play.new_game(db)
	var dragon := _grave(engine, 1, "Shivan Dragon")
	Play.lands(engine, db, 0, "Swamp", 5)
	_cast(engine, "Grave Upheaval", "Mountain", 1, [dragon.object_id])
	var back := Play.on_battlefield(engine, 0, "Shivan Dragon")
	assert_true(back != null and engine.has_keyword(back, "Haste"), "haste")
	var bears := _bf(engine, 0, "Grizzly Bears")
	var pump := AbilityEffect.new()
	pump.kind = &"PUMP"
	pump.params = {"target": 0, "keywords": ["Haste"], "duration": "END_OF_TURN"}
	engine.put_synthetic(null, 0, [pump], {}).targets = [bears.object_id]
	Play.resolve(engine)
	assert_true(engine.has_keyword(bears, "Haste"), "the Bears have it until end of turn")
	engine.state.step = EngineEnums.Step.END
	engine.turn._finish_step_and_enter_next()
	assert_false(engine.has_keyword(bears, "Haste"), "the turn is over")
	assert_true(back != null and engine.has_keyword(back, "Haste"), "but the Dragon keeps it")


func test_the_card_put_onto_the_battlefield_gains_haste() -> void:
	var d := db.definition_for("Breaking // Entering")
	var face: CardDefinition = null
	for f in d.all_faces():
		if (f as CardDefinition).name == "Entering":
			face = f
	assert_true(face != null, "the other half")
	if face == null:
		return
	var engine := Play.new_game(db)
	_grave(engine, 1, "Shivan Dragon")
	var fx: Array = []
	for a in face.abilities:
		if (a as Ability).kind == &"SPELL":
			fx = (a as Ability).effects
	engine.put_synthetic(null, 0, fx, {})
	Play.resolve(engine)
	var dragon := Play.on_battlefield(engine, 0, "Shivan Dragon")
	assert_true(dragon != null, "yours, from the opponent's graveyard")
	assert_true(dragon != null and engine.has_keyword(dragon, "Haste"), "with haste")
