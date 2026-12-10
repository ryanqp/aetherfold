@tool
extends McpTestSuite

## Eighth group of December 2026 wordings, played with real catalog cards: searching for cards named ~ (Squadron Hawk), "look at
## target player's hand", Timetwister's wheel, "loses half their life, rounded up", "puts it on their choice of the top or bottom of
## their library", "target creature defending player controls", "until end of turn, you may play that card".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Squadron Hawk", "Gitaxian Probe", "Timetwister", "Quietus Spike", "Misleading Motes", "Fiend Binder",
	"Abbot of Keral Keep", "Magma Spray", "Anger of the Gods", "Eldrazi Skyspawner", "Grizzly Bears", "Hill Giant", "Island", "Plains", "Mountain"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch8"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


func test_cards_are_read() -> void:
	for n in ["Squadron Hawk", "Gitaxian Probe", "Timetwister", "Quietus Spike", "Misleading Motes", "Fiend Binder", "Abbot of Keral Keep"]:
		var def := db.definition_for(n)
		assert_true(def != null, n)
		if def == null:
			continue
		for st in db.line_status(def):
			assert_true(bool(st.read), "%s: %s" % [n, str(st.line)])


func test_squadron_hawk_finds_its_namesakes() -> void:
	var engine := _engine()
	for _i in 3:
		_put(engine, 0, EngineEnums.ZoneId.LIBRARY, "Squadron Hawk")
	var hawk := _put(engine, 0, EngineEnums.ZoneId.HAND, "Squadron Hawk")
	var hand := Play.hand(engine, 0)
	engine.state.zones.move(engine.state.zones.move(hawk.object_id, EngineEnums.ZoneId.STACK).object_id, EngineEnums.ZoneId.BATTLEFIELD)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand - 1 + 3, "up to three Squadron Hawks to hand")


func test_timetwister_wheels_everyone() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Island", 3)
	_put(engine, 1, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	_put(engine, 1, EngineEnums.ZoneId.GRAVEYARD, "Hill Giant")
	var tt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Timetwister")
	assert_true(Play.cast(engine, 0, tt).ok)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), 7, "seven new cards")
	assert_eq(Play.hand(engine, 1), 7, "for each player")
	assert_eq((engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, 1) as Zone).size(), 0, "graveyards shuffled in")


func test_misleading_motes_owner_chooses_top_or_bottom() -> void:
	var engine := _engine()
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Island", 4)
	var motes := _put(engine, 0, EngineEnums.ZoneId.HAND, "Misleading Motes")
	assert_true(Play.cast(engine, 0, motes, [giant.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.LIBRARY, 1, "Hill Giant"), 1, "the Giant went into its owner's library")


func test_half_life_rounded_up() -> void:
	var engine := _engine()
	var spike := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Quietus Spike")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	spike.attached_to = bears.object_id
	engine.state.players[1].life = 21
	var session := GameSession.new()
	session.match_start = GameSession.MatchStart.MAIN_GAME
	session.engine = engine
	session.db = db
	session.you_seat = 0
	assert_true(session.attack_with([bears.object_id]).ok)
	## 21 - 2 combat damage (Bears with no pump from the Spike? the Spike gives deathtouch only) = 19, then half of 19 rounded up = 10.
	assert_eq(Play.life(engine, 1), 19 - 10, "lost half their life, rounded up")


func test_exile_instead_of_dying_from_the_damage() -> void:
	## Magma Spray: 2 damage to target creature; "If that creature would die this turn, exile it instead." (set before the damage)
	var engine := _engine()
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Mountain", 1)
	var spray := _put(engine, 0, EngineEnums.ZoneId.HAND, "Magma Spray")
	assert_true(Play.cast(engine, 0, spray, [bears.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 1, "Grizzly Bears"), 1, "exiled, not put into the graveyard")


func test_each_creature_dealt_damage_this_way_is_exiled() -> void:
	var engine := _engine()
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Mountain", 3)
	var anger := _put(engine, 0, EngineEnums.ZoneId.HAND, "Anger of the Gods")
	assert_true(Play.cast(engine, 0, anger).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 1, "Grizzly Bears") + Play.count_in(engine, EngineEnums.ZoneId.EXILE, 0, "Grizzly Bears"), 2, "both exiled")


func test_eldrazi_scion_token_can_be_sacrificed_for_mana() -> void:
	var engine := _engine()
	var spawner := _put(engine, 0, EngineEnums.ZoneId.HAND, "Eldrazi Skyspawner")
	engine.state.zones.move(engine.state.zones.move(spawner.object_id, EngineEnums.ZoneId.STACK).object_id, EngineEnums.ZoneId.BATTLEFIELD)
	Play.resolve(engine)
	var scion: GameObject = null
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.is_token and o.controller_id == 0:
			scion = o
	assert_true(scion != null, "a Scion token")
	if scion == null:
		return
	var mana_ab: Ability = null
	for a in (scion.definition as CardDefinition).abilities:
		if (a as Ability).is_mana():
			mana_ab = a
	assert_true(mana_ab != null, "with \"Sacrifice this creature: Add {C}.\"")