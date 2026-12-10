@tool
extends McpTestSuite

## Fifth group of December 2026 wordings, played with real catalog cards: flicker with a delayed return (CR 603.7), "Activate
## only during your upkeep" and other timing on activated abilities, "Any player may activate this ability" (CR 602.2), "destroy
## it" in a trigger, "if that spell is countered this way, exile it instead", copying a spell (CR 707.10), "whenever you cast a
## spell with mana value 5 or greater", "can attack this turn as though it didn't have defender" and "up to one other target".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Mistmeadow Witch", "Chief Kyle, Transporter Tech", "Eternal Dragon", "Flailing Manticore", "Blight",
	"Deny the Divine", "Twincast", "Skybeast Tracker", "Skyclave Squid", "Lightning Bolt", "Grizzly Bears", "Hill Giant",
	"Serra Angel", "Plains", "Island", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch5"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


func _activated(obj: GameObject, index: int = 0) -> Ability:
	var n := 0
	for a in (obj.definition as CardDefinition).abilities:
		if (a as Ability).kind == &"ACTIVATED":
			if n == index:
				return a
			n += 1
	return null


func test_every_card_here_is_read_completely() -> void:
	for n in ["Mistmeadow Witch", "Chief Kyle, Transporter Tech", "Eternal Dragon", "Flailing Manticore", "Blight", "Deny the Divine",
			"Twincast", "Skybeast Tracker", "Skyclave Squid"]:
		var def := db.definition_for(n)
		assert_true(def != null, "%s is in the catalog" % n)
		if def == null:
			continue
		for st in db.line_status(def):
			assert_true(bool(st.read), "%s: %s" % [n, str(st.line)])


func test_flicker_returns_at_the_next_end_step() -> void:
	var engine := _engine()
	var witch := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Mistmeadow Witch")
	Play.lands(engine, db, 0, "Plains", 2)
	Play.lands(engine, db, 0, "Island", 2)
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	assert_true(Play.activate(engine, 0, witch, _activated(witch), [giant.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 1, "Hill Giant"), 1, "exiled for now")
	## The end step: the delayed trigger fires and the Giant comes back under its owner's control.
	engine.state.step = EngineEnums.Step.END
	engine.triggers._fire_delayed(engine, "END", engine.state.active_player_id)
	Play.resolve(engine)
	assert_true(Play.on_battlefield(engine, 1, "Hill Giant") != null, "back on the battlefield")


func test_activate_only_during_your_upkeep_from_the_graveyard() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Plains", 5)
	var dragon := _put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Eternal Dragon")
	var ab := _activated(dragon)
	assert_true(ab != null)
	assert_false(Play.activate(engine, 0, dragon, ab).ok, "not in the main phase")
	engine.state.phase = EngineEnums.Phase.UPKEEP
	engine.state.step = EngineEnums.Step.UPKEEP
	var before := Play.hand(engine, 0)
	assert_true(Play.activate(engine, 0, dragon, ab).ok, "during your upkeep")
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), before + 1, "back in hand")


func test_any_player_may_activate() -> void:
	var engine := _engine()
	var mant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Flailing Manticore")
	Play.lands(engine, db, 0, "Mountain", 1)
	var shrink := _activated(mant, 1)
	assert_true(shrink != null and shrink.restrictions.has("ANY_PLAYER"))
	var p0 := engine.power_of(mant)
	var r := Play.activate(engine, 0, mant, shrink)
	assert_true(r.ok, "the opponent of its controller activates it: %s" % r.error)
	Play.resolve(engine)
	assert_eq(engine.power_of(mant), p0 - 1, "-1/-1 until end of turn")


func test_destroy_the_land_that_became_tapped() -> void:
	var engine := _engine()
	var land := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Forest")
	var blight := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Blight")
	blight.attached_to = land.object_id
	land.tapped = true
	engine.triggers.fire_tap_change(engine, land, true)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Forest"), 1, "the enchanted land was destroyed")


func test_countered_spell_is_exiled() -> void:
	var engine := _engine()
	Play.lands(engine, db, 1, "Island", 3)  ## Deny the Divine costs {2}{U}
	var bears := _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	Play.lands(engine, db, 0, "Forest", 2)
	assert_true(Play.cast(engine, 0, bears).ok)
	var bears_entry: StackEntry = (engine.state.stack as MagicStack).top()
	engine.priority.give(engine.state, 1)
	var deny := _put(engine, 1, EngineEnums.ZoneId.HAND, "Deny the Divine")
	assert_true(Play.cast(engine, 1, deny, [bears_entry.stack_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 0, "Grizzly Bears"), 1, "exiled, not put into the graveyard")


func test_copy_a_spell() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Mountain", 1)
	Play.lands(engine, db, 0, "Island", 2)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	var cast := _put(engine, 0, EngineEnums.ZoneId.HAND, "Twincast")
	var life := Play.life(engine, 1)
	assert_true(Play.cast(engine, 0, bolt, [TargetingManager.encode_player(1)]).ok)
	var bolt_entry: StackEntry = (engine.state.stack as MagicStack).top()
	assert_true(Play.cast(engine, 0, cast, [bolt_entry.stack_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 6, "the Bolt and its copy")


func test_cast_trigger_with_a_mana_value_floor() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Skybeast Tracker")
	Play.lands(engine, db, 0, "Mountain", 1)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	var tokens := Play.tokens(engine, 0)
	assert_true(Play.cast(engine, 0, bolt, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), tokens, "mana value 1: no Food")
	Play.lands(engine, db, 0, "Plains", 5)
	var angel := _put(engine, 0, EngineEnums.ZoneId.HAND, "Serra Angel")
	assert_true(Play.cast(engine, 0, angel).ok)
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), tokens + 1, "mana value 5: a Food")


func test_attack_as_though_it_didnt_have_defender() -> void:
	var engine := _engine()
	var squid := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Skyclave Squid")
	assert_false(engine.legal_attacker_ids(0).has(squid.object_id), "defender")
	var land := _put(engine, 0, EngineEnums.ZoneId.HAND, "Island")
	engine.state.zones.move(land.object_id, EngineEnums.ZoneId.BATTLEFIELD)
	Play.resolve(engine)
	assert_true(engine.legal_attacker_ids(0).has(squid.object_id), "landfall: it can attack this turn")
