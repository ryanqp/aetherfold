@tool
extends McpTestSuite

## Choosing and rechecking targets, with real cards: "up to N target" slots can stay empty (CR 115.6), "any number of target ..."
## repeats until the player stops, strive costs more for each target beyond the first (CR 601.2f), and a spell or ability looks at
## its targets again as it resolves: illegal ones are left alone, and with all of them illegal it doesn't resolve (CR 608.2b).

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Tidal Surge", "Annihilate", "Reckless Spite", "Aerial Formation", "Hour of Need", "Consign to Dust", "Ranger's Guile",
	"Unsummon", "Grizzly Bears", "Hill Giant", "Ornithopter", "Glorious Anthem", "Serra Angel", "Prodigal Sorcerer",
	"Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_targets"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _bf(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	var o := Play.put(engine, db, pid, EngineEnums.ZoneId.BATTLEFIELD, card_name)
	o.summoned_this_turn = false
	return o


func _hand(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, EngineEnums.ZoneId.HAND, card_name)


func _untapped(engine: RulesEngine, pid: int) -> int:
	var n := 0
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.controller_id == pid and (o.definition as CardDefinition).is_land() and not o.tapped:
			n += 1
	return n


func _doesnt_resolve_note(engine: RulesEngine) -> bool:
	for e in engine.state.log.events:
		if (e as GameEvent).type == EngineEnums.EventType.NOTE and str((e as GameEvent).payload.get("text", "")).contains("doesn't resolve"):
			return true
	return false


func test_up_to_three_with_two_creatures() -> void:
	var engine := Play.new_game(db)
	var a := _bf(engine, 1, "Grizzly Bears")
	var b := _bf(engine, 1, "Hill Giant")
	Play.lands(engine, db, 0, "Island", 2)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Tidal Surge"), [a.object_id, b.object_id]).ok, "two targets for up to three")
	assert_eq(int(engine.state.mode), int(EngineEnums.EngineMode.GIVING_PRIORITY), "the cast is finished")
	Play.resolve(engine)
	assert_true(a.tapped and b.tapped, "both tapped")


func test_up_to_three_stopping_at_one() -> void:
	var engine := Play.new_game(db)
	var a := _bf(engine, 1, "Grizzly Bears")
	var b := _bf(engine, 1, "Hill Giant")
	Play.lands(engine, db, 0, "Island", 2)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Tidal Surge"), [a.object_id]).ok, "one is enough")
	Play.resolve(engine)
	assert_true(a.tapped, "the chosen one")
	assert_false(b.tapped, "not the other")


func test_up_to_three_with_none_around() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 2)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Tidal Surge")).ok, "castable with no creature at all")
	assert_eq(int(engine.state.mode), int(EngineEnums.EngineMode.GIVING_PRIORITY), "and it doesn't wait for targets")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Tidal Surge"), 1, "resolved")


func test_a_required_target_cannot_be_skipped() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 1, "Grizzly Bears")
	Play.lands(engine, db, 0, "Swamp", 5)
	engine.submit(Fixtures.cast_spell(0, _hand(engine, 0, "Annihilate").object_id))
	assert_false(engine.submit(Fixtures.choose_targets(0, [TargetingManager.NO_TARGET])).ok, "Annihilate needs its target")


func test_fizzles_when_the_only_target_leaves() -> void:
	var engine := Play.new_game(db)
	var bears := _bf(engine, 1, "Grizzly Bears")
	Play.lands(engine, db, 0, "Swamp", 5)
	Play.lands(engine, db, 0, "Island", 1)
	var hand := Play.hand(engine, 0)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Annihilate"), [bears.object_id]).ok, "Annihilate")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Unsummon"), [bears.object_id]).ok, "Unsummon in response")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 1, "Grizzly Bears"), 1, "saved")
	assert_eq(Play.hand(engine, 0), hand, "Annihilate didn't resolve: no card drawn")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Annihilate"), 1, "it goes to the graveyard")
	assert_true(_doesnt_resolve_note(engine), "History says so")


func test_fizzles_when_the_target_gains_hexproof() -> void:
	var engine := Play.new_game(db)
	var bears := _bf(engine, 1, "Grizzly Bears")
	Play.lands(engine, db, 0, "Swamp", 5)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Annihilate"), [bears.object_id]).ok, "Annihilate")
	var guard := ContinuousEffect.new()
	guard.object_ids = [bears.object_id]
	guard.add_keywords = PackedStringArray(["Hexproof"])
	guard.timestamp = 999
	engine.state.effects.append(guard)
	Play.resolve(engine)
	assert_eq(bears.zone, EngineEnums.ZoneId.BATTLEFIELD, "hexproof from the opponent's spell")


func test_one_of_two_targets_gone() -> void:
	var engine := Play.new_game(db)
	var bears := _bf(engine, 1, "Grizzly Bears")
	var giant := _bf(engine, 1, "Hill Giant")
	Play.lands(engine, db, 0, "Swamp", 3)
	Play.lands(engine, db, 0, "Island", 1)
	var life := Play.life(engine, 0)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Reckless Spite"), [bears.object_id, giant.object_id]).ok, "two targets")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Unsummon"), [bears.object_id]).ok, "one leaves")
	Play.resolve(engine)
	assert_true(Play.on_battlefield(engine, 1, "Hill Giant") == null, "the other is still destroyed")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 1, "Grizzly Bears"), 1, "the first is left alone")
	assert_eq(Play.life(engine, 0), life - 5, "the rest of the spell happens")


func test_an_ability_whose_source_is_gone_still_resolves() -> void:
	var engine := Play.new_game(db)
	var tim := _bf(engine, 0, "Prodigal Sorcerer")
	var life := Play.life(engine, 1)
	assert_true(Play.activate(engine, 0, tim, Play.ability(tim), [TargetingManager.encode_player(1)]).ok, "ping")
	engine.state.zones.move(tim.object_id, EngineEnums.ZoneId.GRAVEYARD)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 1, "an ability on the stack doesn't need its source (CR 113.7a)")


func test_strive_costs_more_for_each_extra_target() -> void:
	var engine := Play.new_game(db)
	var a := _bf(engine, 0, "Grizzly Bears")
	var b := _bf(engine, 0, "Hill Giant")
	Play.lands(engine, db, 0, "Island", 6)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Aerial Formation"), [a.object_id]).ok, "one target")
	assert_eq(_untapped(engine, 0), 5, "{U}")
	Play.resolve(engine)
	assert_true(engine.has_keyword(a, "Flying") and not engine.has_keyword(b, "Flying"), "only the target")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Aerial Formation"), [a.object_id, b.object_id]).ok, "two targets")
	assert_eq(_untapped(engine, 0), 1, "{U} + {2}{U}")
	Play.resolve(engine)
	assert_eq(int(engine.layers.snapshot(engine.state, a).power), 4, "2 + 1 + 1")
	assert_eq(int(engine.layers.snapshot(engine.state, b).power), 4, "3 + 1")


func test_strive_stops_at_what_can_be_paid() -> void:
	var engine := Play.new_game(db)
	var a := _bf(engine, 0, "Grizzly Bears")
	_bf(engine, 0, "Hill Giant")
	Play.lands(engine, db, 0, "Island", 2)
	engine.submit(Fixtures.cast_spell(0, _hand(engine, 0, "Aerial Formation").object_id))
	var t := Fixtures.choose_targets(0, [a.object_id])
	t.extra = {auto_pay = true}
	assert_true(engine.submit(t).ok, "the first target")
	assert_eq(int(engine.state.mode), int(EngineEnums.EngineMode.GIVING_PRIORITY), "no second one is offered: it couldn't be paid for")


func test_hour_of_need_gives_each_controller_a_sphinx() -> void:
	var engine := Play.new_game(db)
	var mine := _bf(engine, 0, "Grizzly Bears")
	var theirs := _bf(engine, 1, "Hill Giant")
	Play.lands(engine, db, 0, "Island", 5)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Hour of Need"), [mine.object_id, theirs.object_id]).ok, "two targets")
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), 1, "one Sphinx for mine")
	assert_eq(Play.tokens(engine, 1), 1, "one for theirs")


func test_consign_to_dust_mixed_types() -> void:
	var engine := Play.new_game(db)
	var relic := _bf(engine, 1, "Ornithopter")
	var anthem := _bf(engine, 1, "Glorious Anthem")
	Play.lands(engine, db, 0, "Forest", 6)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Consign to Dust"), [relic.object_id, anthem.object_id]).ok, "an artifact and an enchantment")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Ornithopter") + Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Glorious Anthem"), 2, "both destroyed")


func test_a_person_chooses_until_they_stop() -> void:
	var engine := Play.new_game(db)
	var rip := _bf(engine, 0, "Grizzly Bears")
	var giant := _bf(engine, 0, "Hill Giant")
	Play.lands(engine, db, 0, "Island", 6)
	engine.submit(Fixtures.cast_spell(0, _hand(engine, 0, "Aerial Formation").object_id))
	assert_true(engine.submit(Fixtures.choose_targets(0, [rip.object_id])).ok, "the first")
	var offered: Array = []
	for a in engine.legal_actions(0):
		if (a as GameAction).kind == GameAction.Kind.CHOOSE_TARGETS:
			offered.append(int((a as GameAction).targets[0]))
	assert_true(offered.has(giant.object_id) and offered.has(TargetingManager.NO_TARGET), "another, or stop: %s" % str(offered))
	assert_false(offered.has(rip.object_id), "not the same one twice")
	var stop := Fixtures.choose_targets(0, [TargetingManager.NO_TARGET])
	stop.extra = {auto_pay = true}
	assert_true(engine.submit(stop).ok, "stop")
	assert_eq(int(engine.state.mode), int(EngineEnums.EngineMode.GIVING_PRIORITY), "cast with one target")


## The table: a person is offered "No target" for an optional slot, and the bot doesn't aim a harmful one at its own side.
func test_auto_pick_leaves_a_harmful_optional_slot_empty() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 0, "Grizzly Bears")
	var slot := {"kind": "PERMANENT", "count": 1, "optional": true, "query": {"type": "creature"}}
	assert_eq(engine.targeting.auto_pick(engine, slot, -1, 0, true), TargetingManager.NO_TARGET, "only its own creature: leave it")
	var theirs := _bf(engine, 1, "Hill Giant")
	assert_eq(engine.targeting.auto_pick(engine, slot, -1, 0, true), theirs.object_id, "the rival's")
	slot.erase("optional")


func _table_session(all_bots: bool = false) -> GameSession:
	var session := GameSession.new()
	session.match_start = GameSession.MatchStart.MAIN_GAME
	session.engine = Play.new_game(db)
	session.db = db
	session.you_seat = 0
	session.skip_ai = true
	session.all_bots = all_bots
	session.engine.state.turn_number = 2
	return session


## The table offers "No target" on an optional slot, "No more targets" after the first, and goes on with what was picked.
func test_the_table_lets_you_stop() -> void:
	var session := _table_session()
	var engine := session.engine
	var a := _bf(engine, 1, "Grizzly Bears")
	var b := _bf(engine, 1, "Hill Giant")
	Play.lands(engine, db, 0, "Island", 2)
	session.rebuild_view()
	var r := session.cast_auto(0, _hand(engine, 0, "Tidal Surge").object_id)
	assert_true(r.ok and session.target_pending, "it waits for a pick: %s" % r.error)
	var opts: Array = session.target_prompt.options
	assert_eq(opts.size(), 3, "two creatures and stopping")
	assert_eq([int(opts[2].id), str(opts[2].label)], [TargetingManager.NO_TARGET, "No target"], "none at all is allowed")
	assert_true(session.choose_target(a.object_id).ok, "the first pick")
	assert_true(session.target_pending, "asks for the next")
	opts = session.target_prompt.options
	assert_eq(str(opts[opts.size() - 1].label), "No more targets", "or stop at one")
	var done := session.choose_target(TargetingManager.NO_TARGET)
	assert_true(done.ok, "stopped: %s" % done.error)
	assert_false(session.target_pending, "nothing more to ask")
	Play.resolve(engine)
	assert_true(a.tapped and not b.tapped, "only the picked creature is tapped")


func test_the_bot_leaves_its_own_creatures_alone() -> void:
	var session := _table_session(true)
	var engine := session.engine
	var mine := _bf(engine, 0, "Grizzly Bears")
	var theirs := _bf(engine, 1, "Hill Giant")
	Play.lands(engine, db, 0, "Island", 2)
	assert_true(session.cast_auto(0, _hand(engine, 0, "Tidal Surge").object_id).ok, "the bot casts it")
	Play.resolve(engine)
	assert_true(theirs.tapped, "the rival's creature")
	assert_false(mine.tapped, "not its own, just because there was a slot left")
