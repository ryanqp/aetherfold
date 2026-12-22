@tool
extends McpTestSuite

## Thirty-eighth group of December 2026 wordings, played with real catalog cards: "[Scry N, then] reveal the top card of your
## library" followed by sentences about that card (REVEAL_TOP: "if it's a creature or land card, draw a card", "draw cards equal to
## its power and gain life equal to its toughness", "~ gets -X/-X ..., where X is that card's mana value"); "... until end of turn
## and can't be blocked this turn" (the evasion folded into the pump); "It can't block this turn" / "Those creatures can't block
## this turn" after targets; "the amount of life you gained this turn" (Essence Pulse, Hope Estheim).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Track Down", "Nissa's Revelation", "Putrid Cyclops", "Apocalypse Runner", "Essence Pulse", "Hope Estheim",
	"Duel Tactics", "Wrap in Flames", "Distortion Strike", "Grizzly Bears", "Hill Giant", "Lightning Bolt",
	"Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch38"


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


func _lib_size(engine: RulesEngine, pid: int) -> int:
	return (engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid) as Zone).size()


func test_lines_are_read() -> void:
	assert_false(_line_unread("Track Down", "reveal the top card"), "Track Down")
	assert_false(_line_unread("Nissa's Revelation", "reveal the top card"), "Nissa's Revelation")
	assert_false(_line_unread("Putrid Cyclops", "that card's mana value"), "Putrid Cyclops")
	assert_false(_line_unread("Apocalypse Runner", "can't be blocked this turn"), "Apocalypse Runner")
	assert_false(_line_unread("Essence Pulse", "life you gained this turn"), "Essence Pulse")
	assert_false(_line_unread("Hope Estheim", "life you gained this turn"), "Hope Estheim")
	assert_false(_line_unread("Duel Tactics", "It can't block"), "Duel Tactics")
	assert_false(_line_unread("Wrap in Flames", "Those creatures can't block"), "Wrap in Flames")
	assert_false(_line_unread("Distortion Strike", "can't be blocked this turn"), "Distortion Strike")


func test_track_down_draws_for_a_creature_on_top() -> void:
	var engine := Play.new_game(db, "Grizzly Bears")
	Play.lands(engine, db, 0, "Forest", 2)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Track Down")
	var hand := Play.hand(engine, 0)
	assert_true(Play.cast(engine, 0, spell).ok, "cast Track Down")
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand, "the spell left the hand; a creature was revealed, so a card was drawn")


func test_track_down_draws_nothing_for_an_instant() -> void:
	var engine := Play.new_game(db, "Lightning Bolt")
	Play.lands(engine, db, 0, "Forest", 2)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Track Down")
	var hand := Play.hand(engine, 0)
	assert_true(Play.cast(engine, 0, spell).ok, "cast Track Down")
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand - 1, "an instant on top: no card")


func test_nissas_revelation_uses_the_revealed_creature() -> void:
	var engine := Play.new_game(db, "Hill Giant")
	Play.lands(engine, db, 0, "Forest", 7)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Nissa's Revelation")
	var hand := Play.hand(engine, 0)
	var life := Play.life(engine, 0)
	assert_true(Play.cast(engine, 0, spell).ok, "cast it")
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand - 1 + 3, "Hill Giant's power: three cards")
	assert_eq(Play.life(engine, 0), life + 3, "and its toughness in life")


func test_putrid_cyclops_shrinks_by_the_revealed_mana_value() -> void:
	var engine := Play.new_game(db, "Hill Giant")
	Play.lands(engine, db, 0, "Swamp", 3)
	var cyclops := _put(engine, 0, EngineEnums.ZoneId.HAND, "Putrid Cyclops")
	assert_true(Play.cast(engine, 0, cyclops).ok, "cast it")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Putrid Cyclops"), 1, "a 4 on top: -4/-4 kills the 3/3")


func test_putrid_cyclops_survives_a_land_on_top() -> void:
	var engine := Play.new_game(db, "Island")
	Play.lands(engine, db, 0, "Swamp", 3)
	var cyclops := _put(engine, 0, EngineEnums.ZoneId.HAND, "Putrid Cyclops")
	assert_true(Play.cast(engine, 0, cyclops).ok, "cast it")
	Play.resolve(engine)
	var on_bf := Play.on_battlefield(engine, 0, "Putrid Cyclops")
	assert_true(on_bf != null, "a land has mana value 0")
	if on_bf != null:
		assert_eq(engine.power_of(on_bf), 3, "still 3/3")


func test_essence_pulse_counts_the_life_just_gained() -> void:
	var engine := Play.new_game(db)
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Swamp", 4)
	var pulse := _put(engine, 0, EngineEnums.ZoneId.HAND, "Essence Pulse")
	assert_true(Play.cast(engine, 0, pulse).ok, "cast it")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Grizzly Bears"), 1, "2 life gained: -2/-2 kills the Bears")
	assert_eq(engine.power_of(giant), 1, "Hill Giant is 1/1")
	assert_true(bears != null, "(the Bears were there)")


func test_hope_estheim_mills_the_life_gained() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hope Estheim")
	engine.state.players[0].life_gained_this_turn = 3
	var lib := _lib_size(engine, 1)
	engine.state.phase = EngineEnums.Phase.MAIN_2
	engine.state.step = EngineEnums.Step.POSTCOMBAT_MAIN
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	assert_eq(_lib_size(engine, 1), lib - 3, "the opponent mills three")


func test_duel_tactics_damages_and_stops_a_blocker() -> void:
	var engine := Play.new_game(db)
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Mountain", 1)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Duel Tactics")
	assert_true(Play.cast(engine, 0, spell, [giant.object_id]).ok, "target Hill Giant")
	Play.resolve(engine)
	assert_eq(giant.damage_marked, 1, "1 damage")
	assert_true(engine.has_keyword(giant, "Can't block"), "and it can't block this turn")


func test_wrap_in_flames_stops_every_target_blocking() -> void:
	var engine := Play.new_game(db)
	var a := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var b := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var c := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Mountain", 4)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Wrap in Flames")
	assert_true(Play.cast(engine, 0, spell, [a.object_id, b.object_id, c.object_id]).ok, "three targets")
	Play.resolve(engine)
	assert_true(engine.has_keyword(a, "Can't block"), "Hill Giant can't block")
	assert_true(engine.has_keyword(b, "Can't block"), "nor the Bears")
	assert_eq(a.damage_marked, 1, "each was dealt 1 damage")


func test_distortion_strike_pumps_and_makes_unblockable() -> void:
	var engine := Play.new_game(db)
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Island", 1)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Distortion Strike")
	assert_true(Play.cast(engine, 0, spell, [bears.object_id]).ok, "target the Bears")
	Play.resolve(engine)
	assert_eq(engine.power_of(bears), 3, "+1/+0")
	assert_true(engine.has_keyword(bears, "Unblockable"), "and can't be blocked this turn")


func test_apocalypse_runner_gives_lifelink_and_evasion() -> void:
	var engine := Play.new_game(db)
	var runner := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Apocalypse Runner")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	assert_true(Play.activate(engine, 0, runner, Play.ability(runner), [bears.object_id]).ok, "{T}: target the Bears (power 2)")
	Play.resolve(engine)
	assert_true(engine.has_keyword(bears, "Lifelink"), "lifelink")
	assert_true(engine.has_keyword(bears, "Unblockable"), "and can't be blocked")
