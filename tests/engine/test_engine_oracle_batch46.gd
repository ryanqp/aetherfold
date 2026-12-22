@tool
extends McpTestSuite

## Forty-sixth group of December 2026 wordings, played with real catalog cards: "if you've cast another spell / a noncreature
## spell / another blue / green spell this turn" (condition spells_kind_min {kind, n, another}: PlayerState.spells_this_turn now
## keeps each spell's colors and legendary / historic too) in a cost reduction (Focus the Mind, Traxos), an ETB (Dream Thief: the
## Thief's own spell isn't "another"), "Cast ~ only if ..." (Talara's Battalion) and "Activate only as a sorcery and only if ..."
## (Hall of Oracles).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Focus the Mind", "Traxos, Academy Guardian", "Dream Thief", "Talara's Battalion", "Hall of Oracles", "Opt",
	"Giant Growth", "Grizzly Bears", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch46"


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


## True when the spell reached the stack fully paid (a cast the mana can't pay for is cancelled).
func _cast(engine: RulesEngine, obj: GameObject, targets: Array = []) -> bool:
	var before := (engine.state.stack as MagicStack).size()
	var r := Play.cast(engine, 0, obj, targets)
	if engine.state.mode == EngineEnums.EngineMode.PAYING_COSTS:
		var c := GameAction.new()
		c.kind = GameAction.Kind.CANCEL_CAST
		c.player_id = 0
		engine.submit(c)
		return false
	return r.ok and (engine.state.stack as MagicStack).size() > before


func _cast_opt(engine: RulesEngine) -> void:
	Play.lands(engine, db, 0, "Island", 1)
	var opt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Opt")
	assert_true(_cast(engine, opt), "Opt first")
	Play.resolve(engine)


func test_lines_are_read() -> void:
	assert_false(_line_unread("Focus the Mind", "another spell this turn"), "Focus the Mind")
	assert_false(_line_unread("Traxos, Academy Guardian", "noncreature spell this turn"), "Traxos")
	assert_false(_line_unread("Dream Thief", "another blue spell"), "Dream Thief")
	assert_false(_line_unread("Talara's Battalion", "another green spell"), "Talara's Battalion")
	assert_false(_line_unread("Hall of Oracles", "only if you've cast"), "Hall of Oracles")


func test_focus_the_mind_is_cheaper_after_another_spell() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 3)
	var focus := _put(engine, 0, EngineEnums.ZoneId.HAND, "Focus the Mind")
	assert_false(_cast(engine, focus), "{4}{U} with three Islands: no")
	_cast_opt(engine)
	assert_true(_cast(engine, focus), "after Opt it costs {2}{U}")


func test_traxos_is_cheaper_after_a_noncreature_spell() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 2)
	var traxos := _put(engine, 0, EngineEnums.ZoneId.HAND, "Traxos, Academy Guardian")
	assert_false(_cast(engine, traxos), "{3}{U} with two Islands: no")
	_cast_opt(engine)
	assert_true(_cast(engine, traxos), "after Opt it costs {1}{U}")


func test_dream_thief_needs_another_blue_spell() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 3)
	var thief := _put(engine, 0, EngineEnums.ZoneId.HAND, "Dream Thief")
	var hand := Play.hand(engine, 0)
	assert_true(_cast(engine, thief), "cast Dream Thief")
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand - 1, "its own spell doesn't count: no card")


func test_dream_thief_draws_after_opt() -> void:
	var engine := Play.new_game(db)
	_cast_opt(engine)
	Play.lands(engine, db, 0, "Island", 3)
	var thief := _put(engine, 0, EngineEnums.ZoneId.HAND, "Dream Thief")
	var hand := Play.hand(engine, 0)
	assert_true(_cast(engine, thief), "cast Dream Thief")
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand - 1 + 1, "Opt was another blue spell: a card")


func test_talaras_battalion_needs_another_green_spell() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Forest", 3)
	var battalion := _put(engine, 0, EngineEnums.ZoneId.HAND, "Talara's Battalion")
	assert_true(engine._cast_forbidden(battalion), "no green spell yet: it can't be cast")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var growth := _put(engine, 0, EngineEnums.ZoneId.HAND, "Giant Growth")
	assert_true(_cast(engine, growth, [bears.object_id]), "Giant Growth")
	Play.resolve(engine)
	assert_false(engine._cast_forbidden(battalion), "now it can")


func test_hall_of_oracles_needs_an_instant_or_sorcery() -> void:
	var engine := Play.new_game(db)
	var hall := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hall of Oracles")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var ab: Ability = null
	for a in (hall.definition as CardDefinition).abilities:
		if (a as Ability).kind == &"ACTIVATED" and (a as Ability).text.contains("+1/+1"):
			ab = a
	assert_true(ab != null, "the counter ability")
	if ab == null:
		return
	assert_false(Play.activate(engine, 0, hall, ab, [bears.object_id]).ok, "no instant or sorcery cast yet")
	_cast_opt(engine)
	assert_true(Play.activate(engine, 0, hall, ab, [bears.object_id]).ok, "after Opt it can be activated")
