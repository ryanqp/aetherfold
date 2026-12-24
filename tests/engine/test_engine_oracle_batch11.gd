@tool
extends McpTestSuite

## Eleventh group of December 2026 wordings, played with real catalog cards: an Aura that goads (CR 701.15), "target opponent
## gains control of ~", "when enchanted creature dies, return that card to its owner's hand", "target creature blocks ~ this
## turn if able" (CR 509.1c), "you may attach this Equipment to it", "target creature you control can't be blocked this turn"
## and "it can't be regenerated" after "destroy that creature".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Psychic Impetus", "Humble Defector", "Demonic Vigor", "Phage the Untouchable", "Jefferies Tube",
	"Sisters of Stone Death", "Stormrider Rig", "Grizzly Bears", "Hill Giant", "Plains", "Island", "Swamp", "Mountain", "Forest",
	"Wild Growth", "Utopia Sprawl", "Territorial Bruntar", "Undying Flames", "Stormchaser's Talent", "Bark-Knuckle Boxer", "Divination",
	"Lightning Bolt", "Seize the Day", "Relentless Assault", "Aurelia, the Warleader", "Kavu Lair", "Splendid Reclamation", "Shrewd Hatchling",
	"Stroke of Genius", "Duskworker", "Ogre Recluse"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch11"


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


func test_lines_are_read() -> void:
	assert_true(_line_read("Psychic Impetus", "is goaded"), "goaded Aura")
	assert_true(_line_read("Humble Defector", "gains control"), "Humble Defector")
	assert_true(_line_read("Demonic Vigor", "return that card"), "Demonic Vigor")
	assert_true(_line_read("Phage the Untouchable", "can't be regenerated"), "Phage")
	assert_true(_line_read("Jefferies Tube", "can't be blocked this turn"), "Jefferies Tube")
	assert_true(_line_read("Sisters of Stone Death", "blocks ~ this turn if able"), "Sisters")
	assert_true(_line_read("Stormrider Rig", "attach ~ to it"), "Stormrider Rig")


func test_goaded_by_the_aura() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	assert_false(engine.kw.with_goaded(0, [], [bears.object_id]).has(bears.object_id), "not goaded yet")
	var aura := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Psychic Impetus")
	aura.attached_to = bears.object_id
	assert_true(engine.kw.with_goaded(0, [], [bears.object_id]).has(bears.object_id), "goaded: it attacks if able")
	assert_eq(engine.power_of(bears), 4, "and it gets +2/+2")


func test_humble_defector_changes_hands() -> void:
	var engine := _engine()
	var hd := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Humble Defector")
	hd.summoned_this_turn = false
	var hand := Play.hand(engine, 0)
	assert_true(Play.activate(engine, 0, hd, Play.ability(hd), [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand + 2, "drew two")
	assert_eq(hd.controller_id, 1, "the opponent controls it now")


func test_demonic_vigor_returns_the_card() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var aura := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Demonic Vigor")
	aura.attached_to = bears.object_id
	var hand := Play.hand(engine, 0)
	engine.destroy_permanent(bears)
	engine.sba.check(engine)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand + 1, "the Bears came back to their owner's hand")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Grizzly Bears"), 0, "not left in the graveyard")


func test_sisters_force_a_block() -> void:
	var engine := _engine()
	var sisters := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Sisters of Stone Death")
	sisters.summoned_this_turn = false
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Forest", 1)
	assert_true(Play.activate(engine, 0, sisters, Play.ability(sisters), [bears.object_id]).ok)
	Play.resolve(engine)
	assert_eq(engine.forced_block(bears), sisters.object_id, "the Bears must block the Sisters this turn")
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_BLOCKERS
	var cs := CombatState.new()
	cs.defending_player_id = 1
	cs.attacker_ids.append(sisters.object_id)
	sisters.tapped = true
	engine.state.combat = cs
	engine.priority.give(engine.state, 1)
	var none := GameAction.new()
	none.kind = GameAction.Kind.DECLARE_BLOCKERS
	none.player_id = 1
	none.extra = {blockers = {}}
	assert_false(engine.submit(none).ok, "not blocking breaks the requirement")
	var b := GameAction.new()
	b.kind = GameAction.Kind.DECLARE_BLOCKERS
	b.player_id = 1
	b.extra = {blockers = {sisters.object_id: [bears.object_id]}}
	assert_true(engine.submit(b).ok, "blocking the Sisters obeys it")


func test_stormrider_rig_attaches() -> void:
	var engine := _engine()
	var rig := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Stormrider Rig")
	var bears := _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	var arrived: GameObject = engine.state.zones.move(bears.object_id, EngineEnums.ZoneId.BATTLEFIELD, 0)
	Play.resolve(engine)
	assert_eq(rig.attached_to, arrived.object_id, "the Rig is on the creature that entered")
	assert_eq(engine.power_of(arrived), 3, "equipped creature gets +1/+1")


func test_more_lines_are_read() -> void:
	assert_true(_line_read("Wild Growth", "adds an additional"), "Wild Growth")
	assert_true(_line_read("Utopia Sprawl", "adds an additional"), "Utopia Sprawl")
	assert_true(_line_read("Territorial Bruntar", "until you exile a nonland card"), "Bruntar")
	assert_true(_line_read("Undying Flames", "until you exile a nonland card"), "Undying Flames")
	assert_true(_line_read("Stormchaser's Talent", "becomes level 2"), "Class level trigger")
	assert_true(_line_read("Bark-Knuckle Boxer", "expend 4"), "expend")


func test_wild_growth_adds_a_mana() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Forest", 1)
	var forest := Play.on_battlefield(engine, 0, "Forest")
	var wg := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Wild Growth")
	wg.attached_to = forest.object_id
	var bears := _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	assert_true(Play.cast(engine, 0, bears).ok, "one Forest with Wild Growth pays {1}{G}")
	Play.resolve(engine)
	assert_true(Play.on_battlefield(engine, 0, "Grizzly Bears") != null, "the Bears resolved")


func test_bruntar_exiles_a_castable_card() -> void:
	var engine := Play.new_game(db, "Lightning Bolt")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Territorial Bruntar")
	var land := _put(engine, 0, EngineEnums.ZoneId.HAND, "Mountain")
	engine.state.zones.move(land.object_id, EngineEnums.ZoneId.BATTLEFIELD, 0)
	Play.resolve(engine)
	var found := false
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.EXILE, 0).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.may_play_controller == 0 or not AbilityExecutor.PlayEffects.allowed(engine, 0, o).is_empty():
			found = true
	assert_true(found, "the exiled nonland card may be cast this turn")


func test_undying_flames_damage() -> void:
	var engine := Play.new_game(db, "Lightning Bolt")
	Play.lands(engine, db, 0, "Mountain", 6)
	var uf := _put(engine, 0, EngineEnums.ZoneId.HAND, "Undying Flames")
	var life := Play.life(engine, 1)
	assert_true(Play.cast(engine, 0, uf, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 1, "a Lightning Bolt was exiled: 1 damage (its mana value)")


func test_class_level_two_trigger() -> void:
	var engine := _engine()
	var talent := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Stormchaser's Talent")
	var div := _put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Divination")
	Play.lands(engine, db, 0, "Island", 4)
	assert_true(Play.activate(engine, 0, talent, Play.ability(talent)).ok, "Level 2")
	Play.resolve(engine)
	assert_eq(int(talent.counters.get("level", 0)), 1, "level 2")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Divination"), 1, "the level-2 trigger returned Divination")
	assert_true(div != null)


func test_expend_four() -> void:
	var engine := _engine()
	var boxer := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Bark-Knuckle Boxer")
	Play.lands(engine, db, 0, "Island", 3)
	Play.lands(engine, db, 0, "Mountain", 1)
	var div := _put(engine, 0, EngineEnums.ZoneId.HAND, "Divination")
	assert_true(Play.cast(engine, 0, div).ok)
	Play.resolve(engine)
	assert_false(engine.has_keyword(boxer, "Indestructible"), "3 mana spent: not yet")
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(Play.cast(engine, 0, bolt, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_true(engine.has_keyword(boxer, "Indestructible"), "the fourth mana: expend 4")


func test_extra_combat_lines_are_read() -> void:
	assert_true(_line_read("Seize the Day", "additional combat phase"), "Seize the Day")
	assert_true(_line_read("Relentless Assault", "additional combat phase"), "Relentless Assault")
	assert_true(_line_read("Aurelia, the Warleader", "additional combat phase"), "Aurelia")
	assert_true(_line_read("Kavu Lair", "its controller draws a card"), "Kavu Lair")
	assert_true(_line_read("Splendid Reclamation", "Return all land cards"), "Splendid Reclamation")
	assert_true(_line_read("Shrewd Hatchling", "can't block ~ this turn"), "Shrewd Hatchling")
	assert_true(_line_read("Stroke of Genius", "draws X cards"), "Stroke of Genius")
	assert_true(_line_read("Duskworker", "regenerate it"), "Duskworker")
	assert_true(_line_read("Ogre Recluse", "tap ~"), "Ogre Recluse")


func test_seize_the_day_adds_a_combat_and_a_main_phase() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	bears.tapped = true
	Play.lands(engine, db, 0, "Mountain", 4)
	var std := _put(engine, 0, EngineEnums.ZoneId.HAND, "Seize the Day")
	assert_true(Play.cast(engine, 0, std, [bears.object_id]).ok)
	Play.resolve(engine)
	assert_false(bears.tapped, "untapped")
	assert_eq(engine.state.pending_phases.size(), 1, "an additional combat and main phase are waiting")
	engine.state.step = EngineEnums.Step.PRECOMBAT_MAIN
	engine.turn._finish_step_and_enter_next()
	assert_eq(engine.state.step, EngineEnums.Step.BEGIN_COMBAT, "the additional combat comes after this main phase")
	assert_eq(engine.state.step_queue, [EngineEnums.Step.DECLARE_ATTACKERS, EngineEnums.Step.DECLARE_BLOCKERS, EngineEnums.Step.COMBAT_DAMAGE,
		EngineEnums.Step.END_COMBAT, EngineEnums.Step.POSTCOMBAT_MAIN, EngineEnums.Step.BEGIN_COMBAT],
		"then the additional main phase, then the turn's own combat")


func test_splendid_reclamation() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Plains")
	_put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Island")
	_put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Forest", 4)
	var sr := _put(engine, 0, EngineEnums.ZoneId.HAND, "Splendid Reclamation")
	assert_true(Play.cast(engine, 0, sr).ok)
	Play.resolve(engine)
	var back := Play.on_battlefield(engine, 0, "Plains")
	assert_true(back != null and back.tapped, "the Plains came back tapped")
	assert_true(Play.on_battlefield(engine, 0, "Island") != null, "and the Island")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Grizzly Bears"), 1, "not the creature card")
