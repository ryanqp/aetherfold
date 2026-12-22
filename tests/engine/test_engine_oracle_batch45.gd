@tool
extends McpTestSuite

## Forty-fifth group of December 2026 wordings, played with real catalog cards: tokens made "tapped and attacking" / "attacking"
## (CREATE_TOKEN attacking: Hanweir Garrison, Brimaz, CR 506.3 - in combat but never declared as attackers) and "That token gains
## haste until end of turn and attacks this combat if able" (Legion Warboss: PUMP `created`, the "Must attack" pseudo-keyword).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Legion Warboss", "Hanweir Garrison", "Brimaz, King of Oreskos", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch45"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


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


func _attack(engine: RulesEngine, attacker: GameObject) -> void:
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_ATTACKERS
	engine.state.awaiting = {"player_id": 0}
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_ATTACKERS
	a.player_id = 0
	a.extra = {attackers = [attacker.object_id]}
	assert_true(engine.submit(a).ok, "attack")
	Play.resolve(engine)


func _tokens(engine: RulesEngine) -> Array:
	var out: Array = []
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.is_token and o.controller_id == 0:
			out.append(o)
	return out


func test_lines_are_read() -> void:
	assert_false(_line_unread("Legion Warboss", "attacks this combat if able"), "Legion Warboss")
	assert_false(_line_unread("Hanweir Garrison", "tapped and attacking"), "Hanweir Garrison")
	assert_false(_line_unread("Brimaz, King of Oreskos", "that's attacking"), "Brimaz's attack trigger")


func test_hanweir_garrison_makes_attacking_tokens() -> void:
	var engine := Play.new_game(db)
	var garrison := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hanweir Garrison")
	_attack(engine, garrison)
	var toks := _tokens(engine)
	assert_eq(toks.size(), 2, "two Humans")
	var cs := engine.state.combat as CombatState
	for t in toks:
		assert_true((t as GameObject).tapped, "tapped")
		assert_true(cs.attacker_ids.has((t as GameObject).object_id), "and attacking")
		assert_eq(int(cs.defenders.get((t as GameObject).object_id, -1)), 1, "the player the Garrison attacks")


func test_brimaz_token_attacks_untapped() -> void:
	var engine := Play.new_game(db)
	var brimaz := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Brimaz, King of Oreskos")
	_attack(engine, brimaz)
	var toks := _tokens(engine)
	assert_eq(toks.size(), 1, "one Cat Soldier")
	if toks.size() == 1:
		var t: GameObject = toks[0]
		assert_false(t.tapped, "vigilance: it's attacking untapped")
		assert_true((engine.state.combat as CombatState).attacker_ids.has(t.object_id), "attacking")


func test_legion_warboss_token_must_attack() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Legion Warboss")
	engine.state.phase = EngineEnums.Phase.MAIN_1
	engine.state.step = EngineEnums.Step.PRECOMBAT_MAIN
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	var toks := _tokens(engine)
	assert_eq(toks.size(), 1, "a Goblin at the beginning of combat")
	if toks.size() == 1:
		var t: GameObject = toks[0]
		assert_true(engine.has_keyword(t, "Haste"), "with haste")
		assert_true(engine._must_attack(t), "and it attacks this combat if able")
