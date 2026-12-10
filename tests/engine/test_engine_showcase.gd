@tool
extends McpTestSuite

## Well-known Commander cards played end to end with their real Oracle text from the shipped catalog: each test goes
## through RulesEngine.submit (cast or activate, choose targets, pay from lands, pass priority, resolve) and then checks
## the game state. The card names are only test data; the engine has no special case for any of them.

const Fixtures := preload("res://tests/engine/fixtures.gd")
const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Lightning Bolt", "Sol Ring", "Swords to Plowshares", "Counterspell", "Llanowar Elves", "Goblin Bombardment",
	"Rhystic Study", "Blood Artist", "Doubling Season", "Panharmonicon", "Craterhoof Behemoth", "Skullclamp", "Cyclonic Rift",
	"Grave Pact", "Grizzly Bears", "Elvish Visionary", "Unsummon", "Raise the Alarm", "Battlegrowth", "Hill Giant",
	"Forest", "Island", "Mountain", "Plains", "Swamp"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_showcase"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


# Helpers (see catalog_play.gd) ---------------------------------------------------------------------------------------

func _engine() -> RulesEngine:
	return Play.new_game(db)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	var obj := Play.put(engine, db, pid, zone, card_name)
	assert_true(obj != null, "%s is in the catalog" % card_name)
	return obj


func _lands(engine: RulesEngine, pid: int, land: String, n: int) -> void:
	Play.lands(engine, db, pid, land, n)


func _gives(engine: RulesEngine, pid: int) -> void:
	engine.priority.give(engine.state, pid)


func _cast(engine: RulesEngine, pid: int, obj: GameObject, targets: Array = [], extra: Dictionary = {}) -> SubmitResult:
	return Play.cast(engine, pid, obj, targets, extra)


func _ability(obj: GameObject, kind: StringName = &"ACTIVATED", index: int = 0) -> Ability:
	return Play.ability(obj, kind, index)


func _activate(engine: RulesEngine, pid: int, obj: GameObject, ab: Ability, targets: Array = [], extra: Dictionary = {}) -> SubmitResult:
	assert_true(ab != null, "the ability exists")
	return Play.activate(engine, pid, obj, ab, targets, extra)


func _resolve(engine: RulesEngine, answer: Callable = Callable()) -> void:
	Play.resolve(engine, answer)


func _in(engine: RulesEngine, zone: int, pid: int, card_name: String) -> int:
	return Play.count_in(engine, zone, pid, card_name)


func _on_battlefield(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.on_battlefield(engine, pid, card_name)


func _tokens(engine: RulesEngine, pid: int) -> int:
	return Play.tokens(engine, pid)


func _hand(engine: RulesEngine, pid: int) -> int:
	return Play.hand(engine, pid)


func _life(engine: RulesEngine, pid: int) -> int:
	return Play.life(engine, pid)


# Reading --------------------------------------------------------------------------------------------------------

func test_every_card_is_read_completely() -> void:
	for n in ["Lightning Bolt", "Sol Ring", "Swords to Plowshares", "Counterspell", "Llanowar Elves", "Goblin Bombardment",
			"Rhystic Study", "Blood Artist", "Doubling Season", "Panharmonicon", "Craterhoof Behemoth", "Skullclamp",
			"Cyclonic Rift", "Grave Pact"]:
		var def := db.definition_for(n)
		assert_true(def != null, "%s is in the catalog" % n)
		if def != null:
			assert_eq(db.unread_lines(def), [], "%s: every line is understood" % n)


# The cards ---------------------------------------------------------------------------------------------------------

func test_lightning_bolt_kills_a_creature_or_hits_a_player() -> void:
	var engine := _engine()
	_lands(engine, 0, "Mountain", 2)
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	var r := _cast(engine, 0, bolt, [bears.object_id])
	assert_true(r.ok, "cast: %s" % r.error)
	assert_eq((engine.state.stack as MagicStack).size(), 1, "it waits on the stack until both players pass")
	_resolve(engine)
	assert_eq(_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Grizzly Bears"), 1, "3 damage killed the 2/2 (state-based action)")
	assert_eq(_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Lightning Bolt"), 1, "the spell went to its owner's graveyard")
	var bolt2 := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	r = _cast(engine, 0, bolt2, [TargetingManager.encode_player(1)])
	assert_true(r.ok, "cast at a player: %s" % r.error)
	_resolve(engine)
	assert_eq(_life(engine, 1), 37)


func test_sol_ring_taps_for_two_colorless() -> void:
	var engine := _engine()
	_lands(engine, 0, "Mountain", 1)
	var ring := _put(engine, 0, EngineEnums.ZoneId.HAND, "Sol Ring")
	assert_true(_cast(engine, 0, ring).ok)
	_resolve(engine)
	var on := _on_battlefield(engine, 0, "Sol Ring")
	assert_true(on != null, "Sol Ring resolved onto the battlefield")
	var r := engine.submit(Fixtures.activate_mana(0, on.object_id))
	assert_true(r.ok, "an artifact can tap the turn it arrives: %s" % r.error)
	assert_eq((engine.state.players[0].mana as ManaPool).total(), 2, "{C}{C}")
	assert_true(on.tapped)


func test_swords_to_plowshares_exiles_and_gives_life_equal_to_power() -> void:
	var engine := _engine()
	_lands(engine, 0, "Plains", 1)
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var swords := _put(engine, 0, EngineEnums.ZoneId.HAND, "Swords to Plowshares")
	assert_true(_cast(engine, 0, swords, [giant.object_id]).ok)
	_resolve(engine)
	assert_eq(_in(engine, EngineEnums.ZoneId.EXILE, 1, "Hill Giant"), 1, "exiled, not destroyed")
	assert_eq(_life(engine, 1), 43, "its controller gains 3")


func test_counterspell_counters_a_spell_cast_in_response() -> void:
	var engine := _engine()
	_lands(engine, 0, "Forest", 2)
	_lands(engine, 1, "Island", 2)
	var bears := _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	var counter := _put(engine, 1, EngineEnums.ZoneId.HAND, "Counterspell")
	assert_true(_cast(engine, 0, bears).ok)
	var sid: int = (engine.state.stack as MagicStack).top().stack_id
	## Player 0 passes; player 1 gets priority and answers.
	assert_true(engine.submit(Fixtures.pass_priority(0)).ok)
	assert_eq(int(engine.state.awaiting.get("player_id", -1)), 1, "the opponent has priority")
	var r := _cast(engine, 1, counter, [sid])
	assert_true(r.ok, "counter: %s" % r.error)
	_resolve(engine)
	assert_eq(_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Grizzly Bears"), 1, "countered into the graveyard")
	assert_true(_on_battlefield(engine, 0, "Grizzly Bears") == null)


func test_llanowar_elves_needs_a_turn_before_it_taps_for_mana() -> void:
	var engine := _engine()
	_lands(engine, 0, "Forest", 1)
	var elves := _put(engine, 0, EngineEnums.ZoneId.HAND, "Llanowar Elves")
	assert_true(_cast(engine, 0, elves).ok)
	_resolve(engine)
	var on := _on_battlefield(engine, 0, "Llanowar Elves")
	assert_true(on != null)
	assert_false(engine.submit(Fixtures.activate_mana(0, on.object_id)).ok, "summoning sick: {T} can't be paid")
	on.summoned_this_turn = false
	assert_true(engine.submit(Fixtures.activate_mana(0, on.object_id)).ok)
	assert_eq((engine.state.players[0].mana as ManaPool).total(), 1)


func test_goblin_bombardment_sacrifices_a_creature_to_deal_one_damage() -> void:
	var engine := _engine()
	var bomb := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Goblin Bombardment")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var r := _activate(engine, 0, bomb, _ability(bomb), [TargetingManager.encode_player(1)])
	assert_true(r.ok, "activate: %s" % r.error)
	assert_eq(_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Grizzly Bears"), 1, "the creature was sacrificed as the cost, before the ability resolves")
	_resolve(engine)
	assert_eq(_life(engine, 1), 39)


func test_goblin_bombardment_cannot_be_activated_without_a_creature() -> void:
	var engine := _engine()
	var bomb := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Goblin Bombardment")
	var r := _activate(engine, 0, bomb, _ability(bomb), [TargetingManager.encode_player(1)])
	assert_false(r.ok, "nothing to sacrifice")
	assert_eq(_life(engine, 1), 40)


func test_blood_artist_drains_when_a_creature_dies() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Blood Artist")
	_lands(engine, 0, "Mountain", 1)
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(_cast(engine, 0, bolt, [bears.object_id]).ok)
	_resolve(engine)
	assert_eq(_life(engine, 1), 39, "the opponent loses 1")
	assert_eq(_life(engine, 0), 41, "you gain 1")


func test_grave_pact_makes_each_other_player_sacrifice() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grave Pact")
	_lands(engine, 0, "Mountain", 1)
	var mine := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(_cast(engine, 0, bolt, [mine.object_id]).ok)
	_resolve(engine)
	assert_eq(_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Hill Giant"), 1, "the opponent sacrificed their creature")


func test_blood_artist_and_grave_pact_trigger_together() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grave Pact")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Blood Artist")
	_lands(engine, 0, "Mountain", 1)
	var mine := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(_cast(engine, 0, bolt, [mine.object_id]).ok)
	_resolve(engine)
	assert_eq(_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Hill Giant"), 1, "Grave Pact made them sacrifice")
	assert_eq(_life(engine, 1), 38, "two deaths, two Blood Artist triggers")
	assert_eq(_life(engine, 0), 42)


func test_skullclamp_kills_a_one_toughness_creature_and_draws_two() -> void:
	var engine := _engine()
	_lands(engine, 0, "Forest", 1)
	var clamp := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Skullclamp")
	var elves := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	var before := _hand(engine, 0)
	var r := _activate(engine, 0, clamp, _ability(clamp), [elves.object_id])
	assert_true(r.ok, "equip: %s" % r.error)
	_resolve(engine)
	assert_eq(_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Llanowar Elves"), 1, "1/1 with +1/-1 dies")
	assert_eq(_hand(engine, 0), before + 2, "draw two")


func test_craterhoof_pumps_every_creature_you_control() -> void:
	var engine := _engine()
	_lands(engine, 0, "Forest", 8)
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	var hoof := _put(engine, 0, EngineEnums.ZoneId.HAND, "Craterhoof Behemoth")
	var r := _cast(engine, 0, hoof)
	assert_true(r.ok, "cast: %s" % r.error)
	_resolve(engine)
	assert_true(_on_battlefield(engine, 0, "Craterhoof Behemoth") != null)
	var b := engine.state.objects.get(bears.object_id) as GameObject
	assert_eq(engine.power_of(b), 5, "2 + three creatures")
	assert_eq(engine.toughness_of(b), 5)
	assert_true(engine.has_keyword(b, "Trample"), "gains trample")


func test_cyclonic_rift_bounces_one_or_overloaded_all() -> void:
	var engine := _engine()
	_lands(engine, 0, "Island", 9)  ## {1}{U} once, then {6}{U} overloaded
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Sol Ring")
	var mine := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	var rift := _put(engine, 0, EngineEnums.ZoneId.HAND, "Cyclonic Rift")
	assert_true(_cast(engine, 0, rift, [bears.object_id]).ok)
	_resolve(engine)
	assert_eq(_in(engine, EngineEnums.ZoneId.HAND, 1, "Grizzly Bears"), 1, "one bounced")
	## Overloaded: no target, every nonland permanent you don't control.
	var rift2 := _put(engine, 0, EngineEnums.ZoneId.HAND, "Cyclonic Rift")
	var over := {}
	for o in engine.kw.affordable_options(0, rift2):
		if str((o as Dictionary).get("label", "")).to_lower().contains("overload"):
			over = (o as Dictionary).get("extra", {})
	assert_false(over.is_empty(), "overload is offered when {6}{U} is affordable")
	var r := _cast(engine, 0, rift2, [], over)
	assert_true(r.ok, "overload: %s" % r.error)
	_resolve(engine)
	assert_eq(_in(engine, EngineEnums.ZoneId.HAND, 1, "Hill Giant"), 1)
	assert_eq(_in(engine, EngineEnums.ZoneId.HAND, 1, "Sol Ring"), 1)
	assert_true(engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).has(mine.object_id), "your own permanents stay")


func test_panharmonicon_doubles_an_enters_trigger() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Panharmonicon")
	_lands(engine, 0, "Forest", 2)
	var vis := _put(engine, 0, EngineEnums.ZoneId.HAND, "Elvish Visionary")
	var before := _hand(engine, 0) - 1
	assert_true(_cast(engine, 0, vis).ok)
	_resolve(engine)
	assert_eq(_hand(engine, 0), before + 2, "the draw trigger happened twice")


func test_rhystic_study_draws_unless_the_caster_pays() -> void:
	## The caster declines to pay {1}: Rhystic Study's controller may draw.
	var engine := _engine()
	engine.interactive_seats = [0, 1]
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Rhystic Study")
	_lands(engine, 1, "Mountain", 2)
	var bolt := _put(engine, 1, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	_gives(engine, 1)
	var before := _hand(engine, 0)
	assert_true(_cast(engine, 1, bolt, [TargetingManager.encode_player(0)]).ok)
	_resolve(engine, func(dec: PlayerDecision) -> Variant: return false if dec.player_id == 1 else true)
	assert_eq(_hand(engine, 0), before + 1, "they didn't pay, so you drew")
	## This time they pay: no card.
	var engine2 := _engine()
	engine2.interactive_seats = [0, 1]
	_put(engine2, 0, EngineEnums.ZoneId.BATTLEFIELD, "Rhystic Study")
	_lands(engine2, 1, "Mountain", 2)
	var bolt2 := _put(engine2, 1, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	_gives(engine2, 1)
	var before2 := _hand(engine2, 0)
	assert_true(_cast(engine2, 1, bolt2, [TargetingManager.encode_player(0)]).ok)
	_resolve(engine2, func(_dec: PlayerDecision) -> Variant: return true)
	assert_eq(_hand(engine2, 0), before2, "they paid {1}")
	var tapped := 0
	for oid in engine2.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine2.state.objects[oid]
		if o.controller_id == 1 and o.tapped:
			tapped += 1
	assert_eq(tapped, 2, "one Mountain for the Bolt, one for the tax")


func test_rhystic_study_draw_is_optional() -> void:
	var engine := _engine()
	engine.interactive_seats = [0, 1]
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Rhystic Study")
	_lands(engine, 1, "Mountain", 1)
	var bolt := _put(engine, 1, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	_gives(engine, 1)
	var before := _hand(engine, 0)
	assert_true(_cast(engine, 1, bolt, [TargetingManager.encode_player(0)]).ok)
	## They can't pay (no mana left); you decline the optional draw.
	_resolve(engine, func(_dec: PlayerDecision) -> Variant: return false)
	assert_eq(_hand(engine, 0), before, "declined the draw")


func test_doubling_season_doubles_tokens_and_counters() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Doubling Season")
	_lands(engine, 0, "Plains", 2)
	_lands(engine, 0, "Forest", 1)
	var alarm := _put(engine, 0, EngineEnums.ZoneId.HAND, "Raise the Alarm")
	assert_true(_cast(engine, 0, alarm).ok)
	_resolve(engine)
	assert_eq(_tokens(engine, 0), 4, "two Soldiers become four")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var growth := _put(engine, 0, EngineEnums.ZoneId.HAND, "Battlegrowth")
	assert_true(_cast(engine, 0, growth, [bears.object_id]).ok)
	_resolve(engine)
	assert_eq(int((engine.state.objects[bears.object_id] as GameObject).counters.get("+1/+1", 0)), 2, "one counter becomes two")
	## Only your permanents: the opponent's creature gets the normal one.
	var theirs := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var growth2 := _put(engine, 0, EngineEnums.ZoneId.HAND, "Battlegrowth")
	_lands(engine, 0, "Forest", 1)
	assert_true(_cast(engine, 0, growth2, [theirs.object_id]).ok)
	_resolve(engine)
	assert_eq(int((engine.state.objects[theirs.object_id] as GameObject).counters.get("+1/+1", 0)), 1)


# Edge cases -----------------------------------------------------------------------------------------------------

func test_a_spell_whose_only_target_is_gone_does_nothing() -> void:
	## CR 608.2b: Bolt at the Bears; in response the Bears are returned to hand, so Bolt is removed from the stack without effect.
	var engine := _engine()
	_lands(engine, 0, "Mountain", 1)
	_lands(engine, 1, "Island", 1)
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	var uns := _put(engine, 1, EngineEnums.ZoneId.HAND, "Unsummon")
	assert_true(_cast(engine, 0, bolt, [bears.object_id]).ok)
	assert_true(engine.submit(Fixtures.pass_priority(0)).ok)
	assert_true(_cast(engine, 1, uns, [bears.object_id]).ok, "Unsummon in response")
	_resolve(engine)
	assert_eq(_in(engine, EngineEnums.ZoneId.HAND, 1, "Grizzly Bears"), 1, "the Bears are safe in hand")
	assert_eq(_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Lightning Bolt"), 1, "Bolt still goes to the graveyard")
	assert_eq(_life(engine, 1), 40, "no damage went anywhere else")


func test_an_ability_resolves_after_its_source_is_gone() -> void:
	## CR 113.7a: once activated, the ability exists on the stack independently of its source.
	var engine := _engine()
	var bomb := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Goblin Bombardment")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	assert_true(_activate(engine, 0, bomb, _ability(bomb), [TargetingManager.encode_player(1)]).ok)
	engine.state.zones.move(bomb.object_id, EngineEnums.ZoneId.GRAVEYARD, 0)
	_resolve(engine)
	assert_eq(_life(engine, 1), 39, "1 damage from the Bombardment that left")


func test_no_legal_target_means_the_spell_cannot_be_cast() -> void:
	## CR 601.2c: Swords needs a creature to target; with none, the cast does not get past choosing targets.
	var engine := _engine()
	_lands(engine, 0, "Plains", 1)
	var swords := _put(engine, 0, EngineEnums.ZoneId.HAND, "Swords to Plowshares")
	var castable := false
	for act in engine.legal_actions(0):
		var ga := act as GameAction
		if ga.kind == GameAction.Kind.CAST_SPELL and ga.object_id == swords.object_id:
			castable = true
	assert_false(castable, "not offered as a legal action")
	assert_eq(_in(engine, EngineEnums.ZoneId.HAND, 0, "Swords to Plowshares"), 1)


func test_an_equip_cost_that_cannot_be_paid_is_refused() -> void:
	## No mana source at all (a Llanowar Elves would pay the {1} itself, legally).
	var engine := _engine()
	var clamp := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Skullclamp")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var r := _activate(engine, 0, clamp, _ability(clamp), [bears.object_id])
	assert_false(r.ok and (engine.state.stack as MagicStack).size() > 0, "no mana for equip {1}")
	assert_eq(clamp.attached_to, 0, "not attached")
	assert_eq(engine.state.mode, EngineEnums.EngineMode.GIVING_PRIORITY, "back to priority, nothing half-paid")
