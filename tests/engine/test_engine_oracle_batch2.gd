@tool
extends McpTestSuite

## More wordings from the December 2026 coverage pass, played with real catalog cards: spell taxes ("Noncreature spells cost
## {1} more to cast", "Spells your opponents cast that target ~ cost {2} more"), "~ has first strike as long as it's attacking",
## an Aura's "When ~ enters, enchanted creature gains ... until end of turn", "put its counters on target creature you control",
## switching power and toughness (CR 613.4d) and "doesn't untap ... for as long as you control ~".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Thalia, Guardian of Thraben", "Sphere of Resistance", "Icefall Regent", "Grand Arbiter Augustin IV",
	"Kor Scythemaster", "Captain's Tutelage", "Star Pupil", "Twisted Image", "Lightning Bolt", "Grizzly Bears", "Hill Giant",
	"Llanowar Elves", "Mountain", "Island", "Plains", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch2"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


func test_every_card_here_is_read_completely() -> void:
	for n in ["Thalia, Guardian of Thraben", "Sphere of Resistance", "Icefall Regent", "Grand Arbiter Augustin IV", "Kor Scythemaster",
			"Captain's Tutelage", "Star Pupil", "Twisted Image"]:
		var def := db.definition_for(n)
		assert_true(def != null, "%s is in the catalog" % n)
		if def == null:
			continue
		for st in db.line_status(def):
			assert_true(bool(st.read), "%s: %s" % [n, str(st.line)])


func test_thalia_taxes_noncreature_spells_of_every_player() -> void:
	var engine := _engine()
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	var bears := _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	assert_eq(engine.effective_cost(0, bolt).generic, 0, "no tax yet")
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Thalia, Guardian of Thraben")
	assert_eq(engine.effective_cost(0, bolt).generic, 1, "Bolt costs {1}{R} with Thalia out")
	assert_eq(engine.effective_cost(0, bears).generic, 1, "a creature spell is not taxed (Grizzly Bears is {1}{G})")


func test_sphere_taxes_every_spell() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Sphere of Resistance")
	assert_eq(engine.effective_cost(0, _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")).generic, 2, "{1}{G} + {1}")
	assert_eq(engine.effective_cost(1, _put(engine, 1, EngineEnums.ZoneId.HAND, "Lightning Bolt")).generic, 1, "{R} + {1}")


func test_grand_arbiter_taxes_only_opponents() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grand Arbiter Augustin IV")
	assert_eq(engine.effective_cost(0, _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")).generic, 0, "its controller pays no tax")
	assert_eq(engine.effective_cost(1, _put(engine, 1, EngineEnums.ZoneId.HAND, "Lightning Bolt")).generic, 1, "the opponent pays {1} more")


func test_icefall_regent_makes_spells_aimed_at_it_cost_more() -> void:
	var engine := _engine()
	var regent := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Icefall Regent")
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Mountain", 2)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	## At the Bears: {R}, one Mountain is enough.
	assert_true(Play.cast(engine, 0, bolt, [bears.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Grizzly Bears"), 1)
	## At the Regent: {2}{R}; one untapped Mountain left can't pay it, so the Bolt doesn't resolve.
	var bolt2 := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	Play.cast(engine, 0, bolt2, [regent.object_id])
	assert_true(engine._payment != null and engine._payment.generic == 2, "it owes {2} more (owed %s)" % (engine._payment.to_text() if engine._payment != null else "-"))


func test_icefall_regent_holds_its_target_tapped() -> void:
	var engine := _engine()
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var regent_card := _put(engine, 0, EngineEnums.ZoneId.HAND, "Icefall Regent")
	var regent: GameObject = engine.state.zones.move(regent_card.object_id, EngineEnums.ZoneId.BATTLEFIELD)
	Play.resolve(engine, func(dec: PlayerDecision) -> Variant: return giant.object_id if dec.candidates.has(giant.object_id) else null)
	assert_true(giant.tapped, "tapped as the Regent entered")
	engine.state.active_player_id = 1
	engine.turn._untap(engine.state)
	assert_true(giant.tapped, "it doesn't untap while you control the Regent")
	engine.state.zones.move(regent.object_id, EngineEnums.ZoneId.GRAVEYARD)
	engine.turn._untap(engine.state)
	assert_false(giant.tapped, "the Regent is gone: it untaps")


func test_first_strike_only_while_attacking() -> void:
	var engine := _engine()
	var kor := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Kor Scythemaster")
	assert_false(engine.has_keyword(kor, "First strike"), "not attacking")
	var cs := CombatState.new()
	cs.defending_player_id = 1
	cs.attacker_ids.append(kor.object_id)
	engine.state.combat = cs
	assert_true(engine.has_keyword(kor, "First strike"), "attacking: first strike")


func test_aura_gives_a_keyword_as_it_enters() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var aura_card := _put(engine, 0, EngineEnums.ZoneId.HAND, "Captain's Tutelage")
	var on_stack: GameObject = engine.state.zones.move(aura_card.object_id, EngineEnums.ZoneId.STACK)
	on_stack.attached_to = bears.object_id
	var aura: GameObject = engine.state.zones.move(on_stack.object_id, EngineEnums.ZoneId.BATTLEFIELD)
	aura.attached_to = bears.object_id
	Play.resolve(engine)
	assert_true(engine.has_keyword(bears, "First strike"), "first strike until end of turn")
	assert_eq(engine.power_of(bears), 4, "and the Aura's +2/+0")


func test_dying_creature_passes_its_counters_on() -> void:
	var engine := _engine()
	var pupil := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Star Pupil")
	engine.process_zone_events()  ## (it enters with its +1/+1 counter, CR 614.1c; then it has three)
	pupil.counters["+1/+1"] = 3
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 1, "Mountain", 1)
	engine.state.active_player_id = 1
	engine.priority.give(engine.state, 1)
	var bolt := _put(engine, 1, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(Play.cast(engine, 1, bolt, [pupil.object_id]).ok)
	Play.resolve(engine, func(dec: PlayerDecision) -> Variant: return bears.object_id if dec.candidates.has(bears.object_id) else null)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Star Pupil"), 1, "the Pupil died")
	assert_eq(int(bears.counters.get("+1/+1", 0)), 3, "its three counters went onto the Bears")


func test_switch_power_and_toughness() -> void:
	## Kor Scythemaster is a 3/1; switched it is a 1/3 until end of turn, and a +1/+1 counter applies before the switch (CR 613.4d).
	var engine := _engine()
	var kor := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Kor Scythemaster")
	kor.counters["+1/+1"] = 1
	Play.lands(engine, db, 0, "Island", 1)
	var image := _put(engine, 0, EngineEnums.ZoneId.HAND, "Twisted Image")
	var hand_before := Play.hand(engine, 0)
	assert_true(Play.cast(engine, 0, image, [kor.object_id]).ok)
	Play.resolve(engine)
	assert_eq(engine.power_of(kor), 2, "4/2 switched: power 2")
	assert_eq(engine.toughness_of(kor), 4, "toughness 4")
	assert_eq(Play.hand(engine, 0), hand_before, "the Image left the hand and drew a card")
	engine.state.turn_number += 1
	assert_eq(engine.power_of(kor), 4, "next turn it's back to 4/2")