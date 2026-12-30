@tool
extends McpTestSuite

## Twenty-first group of December 2026 wordings, played with real catalog cards: "Each creature assigns combat damage equal to its
## toughness rather than its power" (CR 510.1a), "can attack as though they didn't have defender" (CR 702.3b), "You don't lose the
## game for having 0 or less life", colored taxes ("cost {B} more"), "sacrifice ~ unless you discard a card", "destroy ~", "that
## creature" on an enchanted-controller upkeep trigger, "exile two target permanents", "defending player exiles the top twenty
## cards", "can't attack if defending player controls an untapped creature with power 3 or greater", "a creature with a -1/-1
## counter on it dies", "you take an extra turn" on leaving, and "enters with" counters applied as the permanent enters (CR 614.1c).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["The Scorpion God", "Wormfang Manta", "Goblin Mutant", "Doran, the Siege Tower", "Felothar the Steadfast",
	"Georgiou, Terran Emperor", "Andradite Leech", "Molten-Tail Masticore", "Cursed Monstrosity", "Fasting", "Unstable Mutation",
	"Ulamog, the Ceaseless Hunger", "Hickory Woodlot", "Wall of Stone", "Spike Feeder", "Doom Blade", "Grizzly Bears", "Hill Giant",
	"Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch21"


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
	assert_true(_line_read("The Scorpion God", "-1/-1 counter on it dies"), "The Scorpion God")
	assert_true(_line_read("Wormfang Manta", "extra turn"), "Wormfang Manta")
	assert_false(_line_unread("Goblin Mutant", "can't attack if"), "Goblin Mutant")
	assert_true(_line_read("Doran, the Siege Tower", "toughness rather than its power"), "Doran")
	assert_true(_line_read("Felothar the Steadfast", "didn't have defender"), "Felothar")
	assert_true(_line_read("Georgiou, Terran Emperor", "0 or less life"), "Georgiou")
	assert_true(_line_read("Andradite Leech", "more to cast"), "Andradite Leech")
	assert_true(_line_read("Molten-Tail Masticore", "unless you discard"), "Molten-Tail Masticore")
	assert_true(_line_read("Cursed Monstrosity", "unless you discard a land card"), "Cursed Monstrosity")
	assert_true(_line_read("Fasting", "When you draw a card"), "Fasting")
	assert_true(_line_read("Fasting", "five or more hunger counters"), "Fasting's upkeep")
	assert_true(_line_read("Unstable Mutation", "on that creature"), "Unstable Mutation")
	assert_true(_line_read("Ulamog, the Ceaseless Hunger", "exile two target permanents"), "Ulamog's cast trigger")
	assert_true(_line_read("Ulamog, the Ceaseless Hunger", "top twenty cards"), "Ulamog's attack trigger")
	assert_true(_line_read("Hickory Woodlot", "no depletion counters"), "Hickory Woodlot")


func test_doran_deals_damage_by_toughness() -> void:
	var engine := _engine()
	var giant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var wall := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Wall of Stone")
	assert_eq(engine._combat_amount(wall), 0, "no Doran: power")
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Doran, the Siege Tower")
	assert_eq(engine._combat_amount(wall), 8, "Doran: the Wall deals its toughness")
	assert_eq(engine._combat_amount(giant), 3, "every creature, not only Doran's controller's")


func test_felothar_lets_defenders_attack_and_hit_by_toughness() -> void:
	var engine := _engine()
	var wall := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Wall of Stone")
	assert_false(engine.legal_attacker_ids(0).has(wall.object_id), "defender: can't attack")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Felothar the Steadfast")
	assert_true(engine.legal_attacker_ids(0).has(wall.object_id), "Felothar: it can")
	assert_eq(engine._combat_amount(wall), 8, "and it deals 8")
	var theirs := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Wall of Stone")
	assert_eq(engine._combat_amount(theirs), 0, "only creatures you control")


func test_georgiou_survives_at_zero_life() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Georgiou, Terran Emperor")
	engine.state.players[0].life = 0
	engine.sba.check(engine)
	assert_false(engine.state.players[0].lost, "0 life: still in the game")
	engine.state.players[0].poison = 10
	engine.sba.check(engine)
	assert_true(engine.state.players[0].lost, "ten poison counters still lose")


func test_andradite_leech_taxes_black_spells_with_black_mana() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Andradite Leech")
	var blade := _put(engine, 0, EngineEnums.ZoneId.HAND, "Doom Blade")
	var cost := engine.effective_cost(0, blade)
	assert_eq(cost.b, 2, "{1}{B} becomes {1}{B}{B}")
	assert_eq(cost.generic, 1, "the generic part is unchanged")
	var bears := _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	assert_eq(engine.effective_cost(0, bears).b, 0, "a green spell isn't taxed")


func test_masticore_discards_or_is_sacrificed() -> void:
	var engine := _engine()
	var mast := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Molten-Tail Masticore")
	_put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	engine.state.step = EngineEnums.Step.UNTAP
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Grizzly Bears"), 1, "a card discarded")
	assert_eq(mast.zone, EngineEnums.ZoneId.BATTLEFIELD, "the Masticore stays")
	## Next upkeep with an empty hand: sacrificed.
	var engine2 := _engine()
	_put(engine2, 0, EngineEnums.ZoneId.BATTLEFIELD, "Molten-Tail Masticore")
	engine2.state.step = EngineEnums.Step.UNTAP
	engine2.turn._finish_step_and_enter_next()
	Play.resolve(engine2)
	assert_eq(Play.count_in(engine2, EngineEnums.ZoneId.GRAVEYARD, 0, "Molten-Tail Masticore"), 1, "nothing to discard: sacrificed")


func test_fasting_is_destroyed_when_you_draw() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Fasting")
	engine.draw_card(0)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Fasting"), 1, "destroyed")


func test_unstable_mutation_withers_the_enchanted_creature() -> void:
	var engine := _engine()
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var mut := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Unstable Mutation")
	mut.attached_to = bears.object_id
	assert_eq(engine.power_of(bears), 5, "+3/+3")
	engine.state.active_player_id = 1
	engine.state.step = EngineEnums.Step.UNTAP
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	assert_eq(int(bears.counters.get("-1/-1", 0)), 1, "a -1/-1 counter on the enchanted creature at its controller's upkeep")


func test_ulamog_cast_trigger_exiles_two_permanents() -> void:
	var engine := _engine()
	var ab: Ability = null
	for a in db.definition_for("Ulamog, the Ceaseless Hunger").abilities:
		if a is Ability and str((a as Ability).trigger.get("on", "")) == "SPELL_CAST":
			ab = a
	assert_true(ab != null, "a cast trigger")
	if ab == null:
		return
	assert_eq(ab.targets.size(), 2, "two target slots")
	var exiles := 0
	for e in ab.effects:
		if (e as AbilityEffect).kind == &"EXILE" or (e as AbilityEffect).kind == &"MOVE_ZONE":
			exiles += 1
	assert_eq(exiles, 2, "an exile for each")


func test_scorpion_god_draws_when_a_withered_creature_dies() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "The Scorpion God")
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var before := Play.hand(engine, 0)
	engine.destroy_permanent(giant)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), before, "no -1/-1 counter: no card")
	bears.counters["-1/-1"] = 1
	engine.destroy_permanent(bears)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), before + 1, "a creature with a -1/-1 counter died: draw")


func test_wormfang_manta_leaving_gives_an_extra_turn() -> void:
	var engine := _engine()
	var manta := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Wormfang Manta")
	engine.destroy_permanent(manta)
	Play.resolve(engine)
	assert_eq(engine.state.extra_turns.size(), 1, "an extra turn after this one")


func test_goblin_mutant_attack_restriction() -> void:
	var engine := _engine()
	var mutant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Goblin Mutant")
	assert_true(engine.legal_attacker_ids(0).has(mutant.object_id), "no big blocker: it can attack")
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	assert_false(engine.legal_attacker_ids(0).has(mutant.object_id), "an untapped 3-power creature: it can't")
	giant.tapped = true
	assert_true(engine.legal_attacker_ids(0).has(mutant.object_id), "tapped: it can again")


func test_hickory_woodlot_is_sacrificed_when_empty() -> void:
	var engine := _engine()
	var lot := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hickory Woodlot")
	assert_eq(int(lot.counters.get("depletion", 0)), 2, "it enters with two depletion counters")
	lot.counters["depletion"] = 1
	lot.tapped = false
	var tap := GameAction.new()
	tap.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	tap.player_id = 0
	tap.object_id = lot.object_id
	tap.ability_id = Play.ability(lot, &"MANA").ability_id
	assert_true(engine.submit(tap).ok, "tapped for {G}{G}")
	assert_eq(engine.state.stack.entries.size(), 0, "a mana ability, whatever else it does (CR 605.1a)")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Hickory Woodlot"), 1, "no depletion counters left: sacrificed")


func test_spike_feeder_enters_with_its_counters() -> void:
	## A 0/0 that "enters with two +1/+1 counters" survives: the counters are there as it enters (CR 614.1c), not a trigger later.
	var engine := _engine()
	Play.lands(engine, db, 0, "Forest", 3)
	var feeder := _put(engine, 0, EngineEnums.ZoneId.HAND, "Spike Feeder")
	assert_true(Play.cast(engine, 0, feeder).ok)
	Play.resolve(engine)
	var f := Play.on_battlefield(engine, 0, "Spike Feeder")
	assert_true(f != null, "it survives")
	if f != null:
		assert_eq(int(f.counters.get("+1/+1", 0)), 2, "with two counters")
