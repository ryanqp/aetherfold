@tool
extends McpTestSuite

## Fifty-second group of December 2026 wordings, played with real catalog cards: "Whenever ~ attacks, you may tap another untapped
## <X> you control. If you do, ..." (PAY_OPTIONAL tap_own: the payoff only when one was tapped - Civil Servant, Gravelgill
## Scoundrel) and "you may have it deal 1 damage to each creature [without flying] defending player controls" (Ronin Cliffrider).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Civil Servant", "Gravelgill Scoundrel", "Ronin Cliffrider", "Daily Bugle Reporters", "Grizzly Bears",
	"Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch52"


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


func test_lines_are_read() -> void:
	assert_false(_line_unread("Civil Servant", "tap another untapped Citizen"), "Civil Servant")
	assert_false(_line_unread("Gravelgill Scoundrel", "tap another untapped creature"), "Gravelgill Scoundrel")
	assert_false(_line_unread("Ronin Cliffrider", "defending player controls"), "Ronin Cliffrider")


func test_civil_servant_taps_a_citizen_for_the_bonus() -> void:
	var engine := Play.new_game(db)
	var servant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Civil Servant")
	var citizen := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Daily Bugle Reporters")
	## (the Reporters' own "When this creature enters" counters resolve first)
	Play.resolve(engine)
	var before := engine.power_of(servant)
	_attack(engine, servant)
	assert_true(citizen.tapped, "the other Citizen was tapped")
	assert_eq(engine.power_of(servant), before + 1, "+1/+0")
	assert_true(engine.has_keyword(servant, "Lifelink"), "and lifelink")


func test_civil_servant_without_a_citizen_gets_nothing() -> void:
	var engine := Play.new_game(db)
	var servant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Civil Servant")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_attack(engine, servant)
	assert_false(bears.tapped, "the Bears aren't a Citizen")
	assert_eq(engine.power_of(servant), 2, "no tap, no bonus")


func test_gravelgill_scoundrel_taps_a_friend_to_go_unblocked() -> void:
	var engine := Play.new_game(db)
	var scoundrel := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Gravelgill Scoundrel")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_attack(engine, scoundrel)
	assert_true(bears.tapped, "another creature tapped")
	assert_true(engine.has_keyword(scoundrel, "Unblockable"), "it can't be blocked this turn")


func test_ronin_cliffrider_pings_the_defenders_creatures() -> void:
	var engine := Play.new_game(db)
	var ronin := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Ronin Cliffrider")
	var theirs := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var mine := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_attack(engine, ronin)
	assert_eq(theirs.damage_marked, 1, "1 damage to the defender's creature")
	assert_eq(mine.damage_marked, 0, "none to mine")
