@tool
extends McpTestSuite

## Thirty-third group of December 2026 wordings, played with real catalog cards: the Scarabs ("Enchanted creature can't be blocked
## by black creatures", "gets +2/+2 as long as an opponent controls a black permanent"), Gustcloak Runner's "you may untap it and
## remove it from combat", and Phyrexian Gremlins' "It doesn't untap during its controller's untap step for as long as ~ remains
## tapped".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Black Scarab", "Gustcloak Runner", "Phyrexian Gremlins", "Sol Ring", "Vampire Nighthawk", "Grizzly Bears",
	"Hill Giant", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch33"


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


func test_lines_are_read() -> void:
	assert_false(_line_unread("Black Scarab", "can't be blocked by black creatures"), "Black Scarab's evasion")
	assert_false(_line_unread("Black Scarab", "as long as an opponent controls"), "Black Scarab's pump")
	assert_false(_line_unread("Gustcloak Runner", "remove it from combat"), "Gustcloak Runner")
	assert_false(_line_unread("Phyrexian Gremlins", "remains tapped"), "Phyrexian Gremlins")


func test_black_scarab_dodges_black_blockers_and_grows() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var scarab := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Black Scarab")
	scarab.attached_to = bears.object_id
	assert_eq(engine.power_of(bears), 2, "no black permanent across the table: no bonus")
	var hawk := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Vampire Nighthawk")
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	assert_eq(engine.power_of(bears), 4, "an opponent controls a black permanent: +2/+2")
	var cs := CombatState.new()
	cs.defending_player_id = 1
	cs.attacker_ids.append(bears.object_id)
	engine.state.combat = cs
	assert_false(engine.can_block_attacker(hawk.object_id, bears.object_id), "the black Nighthawk can't block it")
	assert_true(engine.can_block_attacker(giant.object_id, bears.object_id), "the red Giant can")


func test_gustcloak_runner_slips_out_of_combat() -> void:
	var engine := _engine()
	var runner := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Gustcloak Runner")
	runner.tapped = true
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var cs := CombatState.new()
	cs.attacker_ids.append(runner.object_id)
	engine.state.combat = cs
	engine.state.active_player_id = 0
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_BLOCKERS
	engine.priority.give(engine.state, 1)
	var act := GameAction.new()
	act.kind = GameAction.Kind.DECLARE_BLOCKERS
	act.player_id = 1
	act.extra = {blockers = {runner.object_id: [giant.object_id]}}
	assert_true(engine.submit(act).ok)
	Play.resolve(engine)
	assert_false((engine.state.combat as CombatState).attacker_ids.has(runner.object_id), "removed from combat")
	assert_false(runner.tapped, "and untapped")
	engine.apply_combat_damage()
	assert_eq(runner.damage_marked, 0, "the Giant never hits it")


func test_gremlins_hold_an_artifact_while_tapped() -> void:
	var engine := _engine()
	var grem := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Phyrexian Gremlins")
	var ring := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Sol Ring")
	var tap_ab: Ability = null
	for a in (grem.definition as CardDefinition).abilities:
		if a is Ability and (a as Ability).is_activated():
			tap_ab = a
	assert_true(Play.activate(engine, 0, grem, tap_ab, [ring.object_id]).ok)
	Play.resolve(engine)
	assert_true(ring.tapped and grem.tapped, "Sol Ring tapped, Gremlins tapped")
	engine.state.active_player_id = 1
	engine.turn._untap(engine.state)
	assert_true(ring.tapped, "it doesn't untap while the Gremlins stay tapped")
	grem.tapped = false
	engine.turn._untap(engine.state)
	assert_false(ring.tapped, "the Gremlins untapped: so does the Ring")
