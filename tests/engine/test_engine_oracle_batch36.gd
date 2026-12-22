@tool
extends McpTestSuite

## Thirty-sixth group of December 2026 wordings, played with real catalog cards: restricted mana in the pool (CR 106.6). "Spend
## this mana only to ..." on a trigger (Abstract Paintmage), a loyalty ability (Sarkhan, Fireblood) and a spell (Desolation of
## Smaug) puts the mana in the pool marked with what it may pay for (ManaPool.restricted); a mana ability's restricted mana
## (Castle Garenbrig) stays marked too, so what is left after paying can't buy anything else. Also: a line read sentence by
## sentence where one sentence isn't understood counts as unread, and carries a "Not coded yet" note.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Abstract Paintmage", "Sarkhan, Fireblood", "Desolation of Smaug", "Castle Garenbrig", "Grizzly Bears",
	"Lightning Bolt", "Opt", "Giant Growth", "Shivan Dragon", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch36"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


func _line_unread(card_name: String, fragment: String) -> bool:
	var def := db.definition_for(card_name)
	if def == null:
		return true
	for st in db.line_status(def):
		if str(st.line).contains(fragment) and not bool(st.read):
			return true
	return false


func _pool(engine: RulesEngine, pid: int) -> ManaPool:
	return engine.mana.pool(pid)


## Casts with automatic payment; true only when the spell made it onto the stack fully paid. (A cast the mana can't pay for
## waits in PAYING_COSTS: it is cancelled here.)
func _cast(engine: RulesEngine, obj: GameObject, targets: Array = []) -> bool:
	var before := (engine.state.stack as MagicStack).size()
	var r := Play.cast(engine, 0, obj, targets)
	if engine.state.mode == EngineEnums.EngineMode.PAYING_COSTS:
		engine.submit(_act(GameAction.Kind.CANCEL_CAST))
		return false
	return r.ok and (engine.state.stack as MagicStack).size() > before


func test_lines_are_read() -> void:
	assert_false(_line_unread("Abstract Paintmage", "Spend this mana only"), "Abstract Paintmage's trigger")
	assert_false(_line_unread("Sarkhan, Fireblood", "Spend this mana only"), "Sarkhan's +1")
	assert_false(_line_unread("Desolation of Smaug", "Spend this mana only"), "Desolation of Smaug")
	assert_false(_line_unread("Castle Garenbrig", "Spend this mana only"), "Castle Garenbrig")


func test_paintmage_mana_pays_only_for_instants_and_sorceries() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Abstract Paintmage")
	engine.state.phase = EngineEnums.Phase.DRAW
	engine.state.step = EngineEnums.Step.DRAW
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	var pool := _pool(engine, 0)
	assert_eq(pool.restricted_total(), 2, "{U}{R} in the pool, marked")
	assert_eq(pool.u + pool.r, 0, "none of it is unrestricted")
	var bears := _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	assert_false(_cast(engine, bears), "not for a creature spell")
	var opt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Opt")
	assert_true(_cast(engine, opt), "an instant: yes")
	Play.resolve(engine)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	var life := Play.life(engine, 1)
	assert_true(_cast(engine, bolt, [TargetingManager.encode_player(1)]), "and the {R} for Lightning Bolt")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 3, "it resolved")
	assert_eq(_pool(engine, 0).total(), 0, "all of it spent")


func test_sarkhan_mana_is_for_dragons() -> void:
	var engine := _engine()
	var sarkhan := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Sarkhan, Fireblood")
	var plus := Play.ability(sarkhan, &"ACTIVATED", 1)
	assert_true(plus != null and plus.text.contains("Dragon spells"), "the mana ability is the second +1")
	if plus == null:
		return
	assert_true(Play.activate(engine, 0, sarkhan, plus).ok, "+1: two mana")
	Play.resolve(engine)
	assert_eq(_pool(engine, 0).restricted_total(), 2, "two mana, marked")
	var bears := _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	assert_false(_cast(engine, bears), "Grizzly Bears isn't a Dragon")
	Play.lands(engine, db, 0, "Mountain", 4)
	var dragon := _put(engine, 0, EngineEnums.ZoneId.HAND, "Shivan Dragon")
	assert_true(_cast(engine, dragon), "four Mountains and the two for Shivan Dragon")
	Play.resolve(engine)
	assert_true(Play.on_battlefield(engine, 0, "Shivan Dragon") != null, "the Dragon resolved")
	assert_eq(_pool(engine, 0).total(), 0, "the marked mana paid for it")


func test_desolation_of_smaug_mana_is_marked() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Mountain", 4)
	var smaug := _put(engine, 0, EngineEnums.ZoneId.HAND, "Desolation of Smaug")
	assert_true(_cast(engine, smaug), "cast it ({2}{R}{R}: every Mountain)")
	Play.resolve(engine)
	assert_eq(_pool(engine, 0).restricted_total(), 4, "four mana for Dragon spells")
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_false(_cast(engine, bolt, [TargetingManager.encode_player(1)]), "it can't pay for Lightning Bolt")


func test_castle_garenbrig_leftover_mana_stays_for_creatures() -> void:
	var engine := _engine()
	var forests: Array = []
	for _i in 4:
		forests.append(_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Forest"))
	## (after the Forests: "This land enters tapped unless you control a Forest.")
	var castle := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Castle Garenbrig")
	assert_false(castle.tapped, "untapped, with Forests")
	var bears := _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	var r := engine.submit(_cast_action(bears))
	assert_true(r.ok, r.error)
	assert_eq(engine.state.mode, EngineEnums.EngineMode.PAYING_COSTS, "paying for Grizzly Bears")
	for f in forests:
		var fab := Play.ability(f as GameObject, &"MANA")
		assert_true(engine.submit(_tap_for_mana(f as GameObject, fab)).ok, "a Forest for {G}")
	var six := Play.ability(castle, &"MANA", 1)
	assert_true(six != null and six.text.contains("six"), "the castle's six-{G} ability")
	var r6 := engine.submit(_tap_for_mana(castle, six))
	assert_true(r6.ok, "six {G}, for creature spells: " + r6.error)
	assert_eq(_pool(engine, 0).restricted_total(), 6, "marked mana")
	assert_true(engine.submit(_act(GameAction.Kind.PAY_MANA)).ok, "pay {1}{G}")
	assert_true(engine.submit(_act(GameAction.Kind.CONFIRM_PAY)).ok, "and confirm")
	Play.resolve(engine)
	assert_true(Play.on_battlefield(engine, 0, "Grizzly Bears") != null, "Grizzly Bears resolved")
	assert_eq(_pool(engine, 0).restricted_total(), 4, "four marked {G} left")
	var growth := _put(engine, 0, EngineEnums.ZoneId.HAND, "Giant Growth")
	var bear_obj := Play.on_battlefield(engine, 0, "Grizzly Bears")
	assert_false(_cast(engine, growth, [bear_obj.object_id]), "the leftover can't pay for Giant Growth")
	var bears2 := _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	assert_true(_cast(engine, bears2), "but it pays for another creature")


func test_a_line_half_read_is_unread() -> void:
	var m := CatalogSource.Memory.new()
	m.add({
		name = "Half Read Tester", oracle_id = "half_read_tester", mana_cost = "{1}{G}", cmc = 2, type_line = "Creature â€” Test",
		oracle_text = "At the beginning of your upkeep, you gain 1 life. Florp the glorps of the zarg.",
		power = "1", toughness = "1", keywords = [], color_identity = ["G"], colors = ["G"], commander_legal = true,
	})
	var hdb := CardDatabase.new()
	hdb.setup(m)
	var def := hdb.definition_for("Half Read Tester")
	assert_true(def != null, "the test row")
	if def == null:
		return
	var rows: Array = hdb.line_status(def)
	assert_eq(rows.size(), 1, "one line")
	assert_false(bool((rows[0] as Dictionary).read), "one sentence isn't understood: the line is unread")
	var noted := false
	for a in def.abilities:
		for fx in (a as Ability).effects:
			if str((fx as AbilityEffect).kind) == "NOTE_UNREAD" and str((fx as AbilityEffect).params.get("text", "")).contains("Florp"):
				noted = true
	assert_true(noted, "the upkeep trigger still works, with a note for the rest")


func _cast_action(obj: GameObject) -> GameAction:
	var a := GameAction.new()
	a.kind = GameAction.Kind.CAST_SPELL
	a.player_id = 0
	a.object_id = obj.object_id
	return a


func _tap_for_mana(obj: GameObject, ab: Ability) -> GameAction:
	var a := GameAction.new()
	a.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	a.player_id = 0
	a.object_id = obj.object_id
	a.ability_id = ab.ability_id if ab != null else &""
	return a


func _act(kind: int) -> GameAction:
	var a := GameAction.new()
	a.kind = kind
	a.player_id = 0
	return a
