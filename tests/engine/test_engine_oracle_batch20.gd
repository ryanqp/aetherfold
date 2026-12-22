@tool
extends McpTestSuite

## Twentieth group of December 2026 wordings, played with real catalog cards: the dungeon lands' "If you control two or more
## other lands, ~ enters tapped", skipping your next turn (CR 500.7), "Creatures don't untap during their controllers' untap
## steps", counters equal to the mana spent, "Prevent all damage that would be dealt to ~", "~ can't block creatures with power 3
## or greater", "a card is put into an opponent's graveyard", "When ~ dies, return it to its owner's hand at the beginning of the
## next end step", "When you cycle ~ and when ~ dies", "Investigate twice" and "Prevent all combat damage that would be dealt by
## target creature".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Hall of Storm Giants", "Wormfang Manta", "Intruder Alarm", "Gyrus, Waker of Corpses", "Dawn Elemental",
	"Goblin Mutant", "Wavesifter", "Vulturous Zombie", "The Scorpion God", "Esper Sojourners", "Constable Odo", "Horn of Deafening",
	"Clone", "Phyrexian Metamorph", "Quicksilver Gargantuan", "Clever Impersonator", "Elvish Visionary", "Marketback Walker", "Stonework Packbeast", "Childhood Horror",
	"Lightning Bolt", "Grizzly Bears", "Hill Giant", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch20"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


func _line_read(card_name: String, fragment: String) -> bool:
	var def := db.definition_for(card_name)
	if def == null:
		return false
	for st in db.line_status(def):
		if str(st.line).contains(fragment):
			return bool(st.read)
	return false


## A line listed and not read (lines the engine enforces elsewhere aren't listed at all).
func _line_unread(card_name: String, fragment: String) -> bool:
	var def := db.definition_for(card_name)
	if def == null:
		return true
	for st in db.line_status(def):
		if str(st.line).contains(fragment) and not bool(st.read):
			return true
	return false


func test_lines_are_read() -> void:
	assert_false(_line_unread("Hall of Storm Giants", "enters tapped"), "Hall of Storm Giants")
	assert_true(_line_read("Wormfang Manta", "skip your next turn"), "Wormfang Manta")
	assert_false(_line_unread("Intruder Alarm", "don't untap"), "Intruder Alarm")
	assert_true(_line_read("Gyrus, Waker of Corpses", "amount of mana spent"), "Gyrus")
	assert_false(_line_unread("Dawn Elemental", "Prevent all damage"), "Dawn Elemental")
	assert_false(_line_unread("Goblin Mutant", "can't block creatures with power"), "Goblin Mutant")
	assert_true(_line_read("Vulturous Zombie", "opponent's graveyard"), "Vulturous Zombie")
	assert_true(_line_read("The Scorpion God", "return it to its owner's hand"), "The Scorpion God")
	assert_true(_line_read("Esper Sojourners", "when ~ dies"), "Esper Sojourners")
	assert_true(_line_read("Horn of Deafening", "dealt by target creature"), "Horn of Deafening")


func test_hall_of_storm_giants_enters_tapped_with_two_other_lands() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Island", 1)
	var hall := _put(engine, 0, EngineEnums.ZoneId.HAND, "Hall of Storm Giants")
	var a: GameObject = engine.state.zones.move(hall.object_id, EngineEnums.ZoneId.BATTLEFIELD, 0)
	assert_false(a.tapped, "one other land: untapped")
	var engine2 := _engine()
	Play.lands(engine2, db, 0, "Island", 2)
	var hall2 := _put(engine2, 0, EngineEnums.ZoneId.HAND, "Hall of Storm Giants")
	var b: GameObject = engine2.state.zones.move(hall2.object_id, EngineEnums.ZoneId.BATTLEFIELD, 0)
	assert_true(b.tapped, "two other lands: tapped")


func test_wormfang_manta_skips_your_next_turn() -> void:
	var engine := _engine()
	var manta := _put(engine, 0, EngineEnums.ZoneId.HAND, "Wormfang Manta")
	engine.state.zones.move(manta.object_id, EngineEnums.ZoneId.BATTLEFIELD, 0)
	Play.resolve(engine)
	assert_eq(engine.state.players[0].turns_to_skip, 1, "your next turn will be skipped")
	engine.state.active_player_id = 1
	engine.state.step = EngineEnums.Step.CLEANUP
	engine.turn._finish_step_and_enter_next()
	assert_eq(engine.state.active_player_id, 1, "the opponent goes again: your turn was skipped")


func test_intruder_alarm_keeps_creatures_tapped() -> void:
	var engine := _engine()
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Intruder Alarm")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	bears.tapped = true
	Play.lands(engine, db, 0, "Forest", 1)
	var forest := Play.on_battlefield(engine, 0, "Forest")
	forest.tapped = true
	engine.state.active_player_id = 0
	engine.state.step = EngineEnums.Step.UNTAP
	engine.turn._untap(engine.state)
	assert_true(bears.tapped, "creatures don't untap")
	assert_false(forest.tapped, "lands still do")


func test_gyrus_counts_the_mana_spent() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Swamp", 2)
	Play.lands(engine, db, 0, "Mountain", 1)
	Play.lands(engine, db, 0, "Forest", 1)
	var gyrus := _put(engine, 0, EngineEnums.ZoneId.HAND, "Gyrus, Waker of Corpses")
	assert_true(Play.cast(engine, 0, gyrus, [], {"x": 1}).ok)
	Play.resolve(engine)
	var g := Play.on_battlefield(engine, 0, "Gyrus, Waker of Corpses")
	assert_true(g != null, "Gyrus resolved")
	if g == null:
		return
	assert_eq(int(g.counters.get("+1/+1", 0)), 4, "four mana spent: four +1/+1 counters")


func test_dawn_elemental_takes_no_damage() -> void:
	var engine := _engine()
	var dawn := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Dawn Elemental")
	Play.lands(engine, db, 0, "Mountain", 1)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(Play.cast(engine, 0, bolt, [dawn.object_id]).ok)
	Play.resolve(engine)
	assert_eq(dawn.damage_marked, 0, "all damage to it is prevented")


func test_goblin_mutant_cant_block_big_creatures() -> void:
	var engine := _engine()
	var mutant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Goblin Mutant")
	var giant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var cs := CombatState.new()
	cs.defending_player_id = 1
	cs.attacker_ids.append(giant.object_id)
	cs.attacker_ids.append(bears.object_id)
	engine.state.combat = cs
	engine.state.active_player_id = 0
	assert_false(engine.can_block_attacker(mutant.object_id, giant.object_id), "power 3: can't block it")
	assert_true(engine.can_block_attacker(mutant.object_id, bears.object_id), "power 2: can")


func test_vulturous_zombie_grows_on_opposing_graveyard_cards() -> void:
	var engine := _engine()
	var vz := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Vulturous Zombie")
	var theirs := _put(engine, 1, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	engine.state.zones.move(theirs.object_id, EngineEnums.ZoneId.GRAVEYARD, 1)
	Play.resolve(engine)
	assert_eq(int(vz.counters.get("+1/+1", 0)), 1, "a card went to an opponent's graveyard")
	var mine := _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	engine.state.zones.move(mine.object_id, EngineEnums.ZoneId.GRAVEYARD, 0)
	Play.resolve(engine)
	assert_eq(int(vz.counters.get("+1/+1", 0)), 1, "not for your own graveyard")


func test_scorpion_god_comes_back_to_hand() -> void:
	var engine := _engine()
	var god := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "The Scorpion God")
	engine.destroy_permanent(god)
	engine.sba.check(engine)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "The Scorpion God"), 1, "in the graveyard until the end step")
	engine.state.step = EngineEnums.Step.POSTCOMBAT_MAIN
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "The Scorpion God"), 1, "back in its owner's hand")


func test_wavesifter_investigates_twice() -> void:
	var engine := _engine()
	var ws := _put(engine, 0, EngineEnums.ZoneId.HAND, "Wavesifter")
	engine.state.zones.move(ws.object_id, EngineEnums.ZoneId.BATTLEFIELD, 0)
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), 2, "two Clues")


func test_clone_lines_are_read() -> void:
	assert_true(_line_read("Clone", "enter as a copy"), "Clone")
	assert_true(_line_read("Phyrexian Metamorph", "enter as a copy"), "Phyrexian Metamorph")
	assert_true(_line_read("Quicksilver Gargantuan", "enter as a copy"), "Quicksilver Gargantuan")
	assert_true(_line_read("Clever Impersonator", "enter as a copy"), "Clever Impersonator")


func test_clone_enters_as_a_copy() -> void:
	var engine := _engine()
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Island", 4)
	var clone := _put(engine, 0, EngineEnums.ZoneId.HAND, "Clone")
	assert_true(Play.cast(engine, 0, clone).ok)
	Play.resolve(engine)
	var copy := Play.on_battlefield(engine, 0, "Hill Giant")
	assert_true(copy != null, "Clone is a Hill Giant")
	if copy == null:
		return
	assert_eq(engine.power_of(copy), 3, "3/3")
	assert_eq(engine.toughness_of(copy), 3, "3/3")
	## It's Clone again once it leaves the battlefield (CR 400.7).
	engine.destroy_permanent(copy)
	engine.sba.check(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Clone"), 1, "Clone in the graveyard")


func test_clone_copies_enter_triggers() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Elvish Visionary")
	Play.resolve(engine)  ## (its own enter trigger first)
	Play.lands(engine, db, 0, "Island", 4)
	var clone := _put(engine, 0, EngineEnums.ZoneId.HAND, "Clone")
	assert_true(Play.cast(engine, 0, clone).ok)
	var before := Play.hand(engine, 0)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), before + 1, "the copied Elvish Visionary's enter trigger draws a card")


func test_metamorph_and_gargantuan_exceptions() -> void:
	var engine := _engine()
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var mm := _put(engine, 0, EngineEnums.ZoneId.HAND, "Phyrexian Metamorph")
	var moved: GameObject = engine.state.zones.move(mm.object_id, EngineEnums.ZoneId.BATTLEFIELD, 0)
	assert_eq((moved.definition as CardDefinition).name, "Grizzly Bears", "a copy of the Bears")
	assert_true((moved.definition as CardDefinition).type_line.contains("Artifact"), "except it's an artifact")
	var qg := _put(engine, 0, EngineEnums.ZoneId.HAND, "Quicksilver Gargantuan")
	var g: GameObject = engine.state.zones.move(qg.object_id, EngineEnums.ZoneId.BATTLEFIELD, 0)
	assert_eq(engine.power_of(g), 7, "except it's 7/7")


func test_clone_with_nothing_to_copy_dies() -> void:
	var engine := _engine()
	var clone := _put(engine, 0, EngineEnums.ZoneId.HAND, "Clone")
	engine.state.zones.move(clone.object_id, EngineEnums.ZoneId.BATTLEFIELD, 0)
	engine.sba.check(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Clone"), 1, "a 0/0 Clone dies (CR 704.5f)")


func test_packbeast_horror_and_walker() -> void:
	assert_true(_line_read("Stonework Packbeast", "is also a Cleric"), "Stonework Packbeast")
	assert_true(_line_read("Childhood Horror", "can't block"), "Childhood Horror")
	assert_true(_line_read("Marketback Walker", "for each +1/+1 counter"), "Marketback Walker")
	var engine := _engine()
	var pb := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Stonework Packbeast")
	var snap: Dictionary = engine.layers.snapshot(engine.state, pb)
	assert_true(str(snap.get("type_line", "")).contains("Wizard"), "a Wizard too")
	var horror := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Childhood Horror")
	assert_eq(engine.power_of(horror), 2, "no threshold yet")
	for i in 7:
		_put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Grizzly Bears")
	assert_eq(engine.power_of(horror), 4, "threshold: +2/+2")
	assert_true(engine.has_keyword(horror, "Can't block"), "and can't block")
	var walker := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Marketback Walker")
	walker.counters["+1/+1"] = 3
	var before := Play.hand(engine, 0)
	engine.destroy_permanent(walker)
	engine.sba.check(engine)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), before + 3, "three counters: three cards")
