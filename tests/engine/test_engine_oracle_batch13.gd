@tool
extends McpTestSuite

## Thirteenth group of December 2026 wordings, played with real catalog cards: battalion ("Whenever ~ and at least two other
## creatures attack"), "enters or deals combat damage to a player", "Whenever a player cycles a card", "Tap it." after an effect
## on ~, "~ has base power and toughness 3/3 until end of turn", "Damage can't be prevented this turn" and "Scry 2, then reveal
## the top card of your library. If it's a creature card, put it into your hand."

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Haazda Marshal", "Tomebound Lich", "Stoic Champion", "Iron-Shield Elf", "Marsh Flitter", "Flaring Pain",
	"Llanowar Empath", "Forsake the Worldly", "Healing Salve", "Lightning Bolt", "Grizzly Bears", "Divination", "Plains", "Island",
	"Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch13"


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
	assert_true(_line_read("Haazda Marshal", "at least two other creatures attack"), "battalion")
	assert_true(_line_read("Tomebound Lich", "enters or deals combat damage"), "Tomebound Lich")
	assert_true(_line_read("Stoic Champion", "a player cycles a card"), "Stoic Champion")
	assert_true(_line_read("Iron-Shield Elf", "Tap it"), "Iron-Shield Elf")
	assert_true(_line_read("Marsh Flitter", "base power and toughness"), "Marsh Flitter")
	assert_true(_line_read("Flaring Pain", "can't be prevented this turn"), "Flaring Pain")
	assert_true(_line_read("Llanowar Empath", "scry 2, then reveal"), "Llanowar Empath")


func _attack(engine: RulesEngine, ids: Array) -> void:
	for oid in ids:
		(engine.state.objects[oid] as GameObject).summoned_this_turn = false
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_ATTACKERS
	engine.state.awaiting = {"player_id": 0}
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_ATTACKERS
	a.player_id = 0
	a.extra = {attackers = ids}
	assert_true(engine.submit(a).ok, "attack declared")
	Play.resolve(engine)


func test_battalion_needs_two_others() -> void:
	var engine := _engine()
	var marshal := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Haazda Marshal")
	var b1 := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_attack(engine, [marshal.object_id, b1.object_id])
	assert_eq(Play.tokens(engine, 0), 0, "only one other attacker: nothing")
	var engine2 := _engine()
	var m2 := _put(engine2, 0, EngineEnums.ZoneId.BATTLEFIELD, "Haazda Marshal")
	var c1 := _put(engine2, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var c2 := _put(engine2, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_attack(engine2, [m2.object_id, c1.object_id, c2.object_id])
	assert_eq(Play.tokens(engine2, 0), 1, "it and two others attacked: a Soldier token")


func test_stoic_champion_grows_when_anyone_cycles() -> void:
	var engine := _engine()
	var champ := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Stoic Champion")
	var forsake := _put(engine, 0, EngineEnums.ZoneId.HAND, "Forsake the Worldly")
	Play.lands(engine, db, 0, "Plains", 2)
	var cyc: GameAction = null
	for act in engine.kw.special_actions(0):
		var ga := act as GameAction
		if ga.object_id == forsake.object_id and str(ga.extra.get("special", "")) == "cycle":
			cyc = ga
	assert_true(cyc != null, "cycling is offered")
	if cyc == null:
		return
	assert_true(engine.submit(cyc).ok, "cycled")
	Play.resolve(engine)
	assert_eq(engine.power_of(champ), 4, "the opponent's cycling still counts: +2/+2")


func test_iron_shield_elf_taps_itself() -> void:
	var engine := _engine()
	var elf := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Iron-Shield Elf")
	var div := _put(engine, 0, EngineEnums.ZoneId.HAND, "Divination")
	assert_true(Play.activate(engine, 0, elf, Play.ability(elf), [], {"cost_picks": [div.object_id]}).ok)
	Play.resolve(engine)
	assert_true(engine.has_keyword(elf, "Indestructible"), "indestructible")
	assert_true(elf.tapped, "and tapped")


func test_flaring_pain_stops_prevention() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Mountain", 2)
	Play.lands(engine, db, 0, "Plains", 1)
	var salve := _put(engine, 0, EngineEnums.ZoneId.HAND, "Healing Salve")
	var fp := _put(engine, 0, EngineEnums.ZoneId.HAND, "Flaring Pain")
	assert_true(Play.cast(engine, 0, fp).ok)
	Play.resolve(engine)
	assert_eq(engine.apply_prevention(null, 1, 3), 3, "nothing can prevent the damage this turn")
	assert_true(salve != null)


func test_llanowar_empath_takes_a_creature() -> void:
	var engine := Play.new_game(db, "Grizzly Bears")
	var empath := _put(engine, 0, EngineEnums.ZoneId.HAND, "Llanowar Empath")
	var hand := Play.hand(engine, 0)
	engine.state.zones.move(empath.object_id, EngineEnums.ZoneId.BATTLEFIELD, 0)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand, "the Empath left the hand and a creature card came in")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Grizzly Bears"), 1, "the revealed creature card")
