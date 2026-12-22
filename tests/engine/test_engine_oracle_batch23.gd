@tool
extends McpTestSuite

## Twenty-third group of December 2026 wordings, played with real catalog cards: Vein Drinker's two-way damage, "exile them at the
## beginning of the next end step" for every token made, "discard your hand, then draw that many cards plus one", "Activated
## abilities of artifacts can't be activated", "if you didn't cast a spell this turn", "each creature you control with a +1/+1
## counter on it", "tap all creatures target player controls", "add eight {C}", "costs {X} less, where X is the greatest power /
## toughness among creatures you control", "tap another target creature" and "exile up to one other target creature you control,
## then return that card to the battlefield".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Vein Drinker", "Chandra, Flamecaller", "Collector Ouphe", "Edgar, Moonlit Sovereign", "Dawnglare Invoker",
	"Su-Chi Cave Guard", "The Great Henge", "Ghalta the Immovable", "Thassa, Deep-Dwelling", "Sol Ring", "Wall of Stone",
	"Grizzly Bears", "Hill Giant", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch23"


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


func _activated(obj: GameObject, index: int = 0) -> Ability:
	var n := 0
	for a in (obj.definition as CardDefinition).abilities:
		if a is Ability and (a as Ability).is_activated():
			if n == index:
				return a
			n += 1
	return null


func test_lines_are_read() -> void:
	assert_true(_line_read("Vein Drinker", "That creature deals damage equal to its power to ~"), "Vein Drinker")
	assert_true(_line_read("Chandra, Flamecaller", "Exile them at the beginning"), "Chandra +1")
	assert_true(_line_read("Chandra, Flamecaller", "plus one"), "Chandra 0")
	assert_true(_line_read("Collector Ouphe", "can't be activated"), "Collector Ouphe")
	assert_true(_line_read("Edgar, Moonlit Sovereign", "didn't cast a spell"), "Edgar's end step")
	assert_true(_line_read("Edgar, Moonlit Sovereign", "with a +1/+1 counter on it"), "Edgar's ability")
	assert_true(_line_read("Dawnglare Invoker", "target player controls"), "Dawnglare Invoker")
	assert_true(_line_read("Su-Chi Cave Guard", "add eight {C}"), "Su-Chi Cave Guard")
	assert_true(_line_read("The Great Henge", "greatest power"), "The Great Henge")
	assert_true(_line_read("Ghalta the Immovable", "greatest toughness"), "Ghalta's cost")
	assert_true(_line_read("Thassa, Deep-Dwelling", "Tap another target creature"), "Thassa's tap")
	assert_true(_line_read("Thassa, Deep-Dwelling", "then return that card"), "Thassa's flicker")


func test_vein_drinker_and_its_target_hit_each_other() -> void:
	var engine := _engine()
	var drinker := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Vein Drinker")
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Mountain", 1)
	assert_true(Play.activate(engine, 0, drinker, _activated(drinker), [giant.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Hill Giant"), 1, "4 damage kills the 3/3")
	var d := Play.on_battlefield(engine, 0, "Vein Drinker")
	assert_true(d != null, "the 4/4 Drinker survives")
	if d == null:
		return
	assert_eq(d.damage_marked, 3, "the Giant hit back for 3")
	assert_eq(int(d.counters.get("+1/+1", 0)), 1, "and the Drinker grew when it died")


func test_chandra_elementals_are_exiled_at_end_step() -> void:
	var engine := _engine()
	var chandra := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Chandra, Flamecaller")
	assert_true(Play.activate(engine, 0, chandra, _activated(chandra, 0)).ok, "+1")
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), 2, "two Elementals")
	engine.state.step = EngineEnums.Step.POSTCOMBAT_MAIN
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), 0, "both exiled at the end step")


func test_chandra_zero_draws_one_more() -> void:
	var engine := _engine()
	var chandra := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Chandra, Flamecaller")
	_put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	_put(engine, 0, EngineEnums.ZoneId.HAND, "Hill Giant")
	var before := Play.hand(engine, 0)
	assert_true(Play.activate(engine, 0, chandra, _activated(chandra, 1)).ok, "0")
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), before + 1, "discard two, draw three")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Grizzly Bears"), 1, "the hand was discarded")


func test_collector_ouphe_stops_artifact_abilities() -> void:
	var engine := _engine()
	var ring := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Sol Ring")
	assert_false(engine.activation_locked(ring, true), "no Ouphe: Sol Ring works")
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Collector Ouphe")
	assert_true(engine.activation_locked(ring, true), "Ouphe: not even its mana ability")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	assert_false(engine.activation_locked(bears, false), "only artifacts")


func test_edgar_grows_on_a_quiet_turn_and_spreads_counters() -> void:
	var engine := _engine()
	var edgar := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Edgar, Moonlit Sovereign")
	engine.state.step = EngineEnums.Step.POSTCOMBAT_MAIN
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	assert_eq(int(edgar.counters.get("+1/+1", 0)), 2, "no spell cast this turn: two counters")
	var engine2 := _engine()
	var edgar2 := _put(engine2, 0, EngineEnums.ZoneId.BATTLEFIELD, "Edgar, Moonlit Sovereign")
	var bears := _put(engine2, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var giant := _put(engine2, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	bears.counters["+1/+1"] = 1
	Play.lands(engine2, db, 0, "Forest", 5)
	assert_true(Play.activate(engine2, 0, edgar2, _activated(edgar2)).ok)
	Play.resolve(engine2)
	assert_eq(int(bears.counters.get("+1/+1", 0)), 2, "the Bears had a counter: another")
	assert_eq(int(giant.counters.get("+1/+1", 0)), 0, "the Giant had none")


func test_dawnglare_taps_a_players_creatures() -> void:
	var engine := _engine()
	var inv := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Dawnglare Invoker")
	var b1 := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var b2 := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var mine := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Plains", 8)
	assert_true(Play.activate(engine, 0, inv, _activated(inv), [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_true(b1.tapped and b2.tapped, "their creatures are tapped")
	assert_false(mine.tapped, "not yours")


func test_su_chi_mana_lasts_the_turn() -> void:
	var engine := _engine()
	var guard := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Su-Chi Cave Guard")
	engine.destroy_permanent(guard)
	Play.resolve(engine)
	assert_eq((engine.state.players[0].mana as ManaPool).colorless, 8, "eight {C}")
	engine.mana.on_step_end()
	assert_eq((engine.state.players[0].mana as ManaPool).colorless, 8, "kept as the step ends")


func test_henge_and_ghalta_cost_less() -> void:
	var engine := _engine()
	var henge := _put(engine, 0, EngineEnums.ZoneId.HAND, "The Great Henge")
	var ghalta := _put(engine, 0, EngineEnums.ZoneId.HAND, "Ghalta the Immovable")
	assert_eq(engine.effective_cost(0, henge).generic, 7, "nothing out: {7}{G}{G}")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Wall of Stone")
	assert_eq(engine.effective_cost(0, henge).generic, 4, "greatest power 3: {4}{G}{G}")
	assert_eq(engine.effective_cost(0, ghalta).generic, 0, "greatest toughness 8: {8} off Ghalta's {8}{W}")


func test_thassa_taps_another_creature() -> void:
	var engine := _engine()
	var thassa := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Thassa, Deep-Dwelling")
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Island", 4)
	assert_true(Play.activate(engine, 0, thassa, _activated(thassa), [giant.object_id]).ok)
	Play.resolve(engine)
	assert_true(giant.tapped, "tapped")
