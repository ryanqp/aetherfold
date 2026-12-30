@tool
extends McpTestSuite

## Thirty-fourth group of December 2026 wordings, played with real catalog cards: adamant ("If at least three blue mana was spent to
## cast ~, ~ enters with a +1/+1 counter on it": `ManaPool.spent_amounts`, condition `spent_min`), a kicked "instead" (Stomped by
## the Foot) and a mana ability's "Spend this mana only to cast artifact spells or activate abilities of artifacts" with an amount
## from its sacrifice cost (Slobad).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Vantress Paladin", "Stomped by the Foot", "Slobad, Iron Goblin", "Sol Ring", "Hill Giant", "Grizzly Bears", "Shock",
	"Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch34"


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
	assert_true(_line_read("Vantress Paladin", "three blue mana was spent"), "Vantress Paladin")
	assert_true(_line_read("Stomped by the Foot", "instead"), "Stomped by the Foot")
	assert_true(_line_read("Slobad, Iron Goblin", "Spend this mana only"), "Slobad")


func test_vantress_paladin_with_three_blue() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Island", 4)
	var pal := _put(engine, 0, EngineEnums.ZoneId.HAND, "Vantress Paladin")
	assert_true(Play.cast(engine, 0, pal).ok)
	Play.resolve(engine)
	var p := Play.on_battlefield(engine, 0, "Vantress Paladin")
	assert_true(p != null and int(p.counters.get("+1/+1", 0)) == 1, "four blue spent: a +1/+1 counter")


func test_vantress_paladin_without_three_blue() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Island", 1)
	Play.lands(engine, db, 0, "Mountain", 3)
	var pal := _put(engine, 0, EngineEnums.ZoneId.HAND, "Vantress Paladin")
	assert_true(Play.cast(engine, 0, pal).ok)
	Play.resolve(engine)
	var p := Play.on_battlefield(engine, 0, "Vantress Paladin")
	assert_true(p != null and int(p.counters.get("+1/+1", 0)) == 0, "one blue spent: no counter")


func test_stomped_by_the_foot_unkicked_and_kicked() -> void:
	var engine := _engine()
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Swamp", 2)
	var stomp := _put(engine, 0, EngineEnums.ZoneId.HAND, "Stomped by the Foot")
	assert_true(Play.cast(engine, 0, stomp, [giant.object_id]).ok)
	Play.resolve(engine)
	assert_eq(engine.power_of(giant), 1, "not kicked: -2/-2 only")
	var pumps: Array = []
	for a in db.definition_for("Stomped by the Foot").abilities:
		if a is Ability:
			for e in (a as Ability).effects:
				if (e as AbilityEffect).kind == &"PUMP":
					pumps.append(e)
	assert_eq(pumps.size(), 2, "two pumps")
	if pumps.size() == 2:
		assert_eq(int((pumps[1] as AbilityEffect).params.get("power", 0)), -5, "the kicked one is -5/-5")
		assert_true(bool((pumps[1] as AbilityEffect).params.get("if_kicked", false)), "only when kicked")


func test_slobad_is_a_restricted_mana_ability() -> void:
	var engine := _engine()
	var slobad := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Slobad, Iron Goblin")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Sol Ring")
	var ab: Ability = null
	for a in (slobad.definition as CardDefinition).abilities:
		if a is Ability and (a as Ability).is_mana():
			ab = a
	assert_true(ab != null, "a mana ability (no stack, CR 605.1a)")
	if ab == null:
		return
	var has_spend := false
	for rr in ab.restrictions:
		if rr is Dictionary and (rr as Dictionary).has("spend_only"):
			has_spend = true
	assert_true(has_spend, "its mana is restricted")
	var act := GameAction.new()
	act.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	act.player_id = 0
	act.object_id = slobad.object_id
	act.ability_id = ab.ability_id
	## (made by hand before the spell it's for: it waits in the pool and pays for artifacts only)
	assert_true(engine.submit(act).ok)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Sol Ring"), 1, "sacrificed")
	var shock := _put(engine, 0, EngineEnums.ZoneId.HAND, "Shock")
	Play.cast(engine, 0, shock, [TargetingManager.encode_player(1)])
	assert_eq(engine.state.mode, EngineEnums.EngineMode.PAYING_COSTS, "not an artifact spell: it still waits for mana")
	var undo := GameAction.new()
	undo.kind = GameAction.Kind.CANCEL_CAST
	undo.player_id = 0
	assert_true(engine.submit(undo).ok)
	assert_true(Play.cast(engine, 0, _put(engine, 0, EngineEnums.ZoneId.HAND, "Sol Ring")).ok)
	assert_eq(engine.state.mode, EngineEnums.EngineMode.GIVING_PRIORITY, "one that is")
