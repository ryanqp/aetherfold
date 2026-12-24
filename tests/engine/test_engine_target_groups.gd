@tool
extends McpTestSuite

## Several targets at once (engine/targeting/target_groups.gd): "X target creatures", "one or two target ...", "any number of target ...
## with total mana value 8 or less", counters and damage divided among them, and what the rest of the text says about each of them.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Curse of the Swine", "Forked Bolt", "Arc Lightning", "Rolling Thunder", "Blessings of Nature", "March from the Tomb", "Band Together",
	"Allies at Last", "Candelabra of Tawnos", "Memory's Journey", "Disrupt Decorum", "Clever Concealment", "Verdurous Gearhulk",
	"Disorder in the Court", "Twinflame", "Run Away Together", "Darksteel Ingot", "Grizzly Bears", "Hill Giant", "Craw Wurm", "Sol Ring", "Kazandu Blademaster",
	"Ondu Cleric", "Harabaz Druid", "Tuktuk Scrapper", "Lightning Bolt", "Divination", "Mountain", "Island", "Swamp", "Plains", "Forest"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const LIB := EngineEnums.ZoneId.LIBRARY
const GY := EngineEnums.ZoneId.GRAVEYARD
const EX := EngineEnums.ZoneId.EXILE

var db: CardDatabase


func suite_name() -> String:
	return "engine_target_groups"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _n(e: RulesEngine, zone: int, pid: int, name: String) -> int:
	return int(Play.count_in(e, zone, pid, name))


## Picks the next target; the spell is paid for as soon as nothing more can be chosen.
func _pick(e: RulesEngine, id: int) -> bool:
	var a := Play.Fixtures.choose_targets(0, [id])
	a.extra = {auto_pay = true}
	return e.submit(a).ok


func _plus(o: GameObject) -> int:
	return int(o.counters.get("+1/+1", 0))


func _tokens(e: RulesEngine, pid: int, sub: String) -> int:
	var n := 0
	for oid in e.state.zones.get_zone(BF, pid).object_ids:
		var o: GameObject = e.state.objects[oid]
		if o.is_token and o.controller_id == pid and (o.definition as CardDefinition).type_line.contains(sub):
			n += 1
	return n


func test_every_line_is_read() -> void:
	for nm in CARDS:
		## (an Ally for the graveyard, its own trigger isn't under test)
		if nm == "Tuktuk Scrapper":
			continue
		assert_eq(db.unread_lines(db.definition_for(nm)).size(), 0, "%s is fully read" % nm)


func test_x_targets_each_get_the_rest() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 5)
	var a := Play.put(e, db, 1, BF, "Grizzly Bears")
	var b := Play.put(e, db, 1, BF, "Hill Giant")
	var c := Play.put(e, db, 1, BF, "Craw Wurm")
	var mine := Play.put(e, db, 0, BF, "Hill Giant")
	var swine := Play.put(e, db, 0, HAND, "Curse of the Swine")
	var r := Play.cast(e, 0, swine, [a.object_id, b.object_id, mine.object_id], {"x": 3})
	assert_true(r.ok, "cast with X = 3: %s" % r.error)
	Play.resolve(e)
	assert_eq(_n(e, EX, 1, "Grizzly Bears") + _n(e, EX, 1, "Hill Giant") + _n(e, EX, 0, "Hill Giant"), 3, "all three are exiled")
	assert_eq(c.zone, BF, "the fourth isn't")
	assert_eq(_tokens(e, 1, "Boar"), 2, "their controller gets a Boar for each of theirs")
	assert_eq(_tokens(e, 0, "Boar"), 1, "and you for yours")


func test_x_is_capped_by_what_can_be_targeted() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 9)
	Play.put(e, db, 1, BF, "Grizzly Bears")
	var swine := Play.put(e, db, 0, HAND, "Curse of the Swine")
	var most := 0
	for opt in e.kw.cast_options(0, swine):
		most = maxi(most, int(((opt as Dictionary).get("extra", {}) as Dictionary).get("x", 0)))
	assert_true(most <= 1, "no more X than creatures to target (offered up to %d)" % most)


func test_x_zero_has_no_targets() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 2)
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var swine := Play.put(e, db, 0, HAND, "Curse of the Swine")
	var r := Play.cast(e, 0, swine, [], {"x": 0})
	assert_true(r.ok, "cast with X = 0: %s" % r.error)
	Play.resolve(e)
	assert_eq(bear.zone, BF, "nothing happens")


func test_x_targets_of_an_ability() -> void:
	var e := Play.new_game(db)
	var candle := Play.put(e, db, 0, BF, "Candelabra of Tawnos")
	Play.lands(e, db, 0, "Island", 3)
	var forest := Play.put(e, db, 0, BF, "Forest")
	var plains := Play.put(e, db, 0, BF, "Plains")
	forest.tapped = true
	plains.tapped = true
	var r := Play.activate(e, 0, candle, Play.ability(candle, &"ACTIVATED"), [forest.object_id, plains.object_id], {"x": 2})
	assert_true(r.ok, "activated with X = 2: %s" % r.error)
	Play.resolve(e)
	assert_true(not forest.tapped and not plains.tapped, "both lands untap")
	assert_true(candle.tapped, "and the {T} was paid")


## (these choose their targets and the split together as they resolve)
func test_rolling_thunder_deals_x_in_all() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 5)
	var a := Play.put(e, db, 1, BF, "Craw Wurm")
	var life := int(Play.life(e, 1))
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Rolling Thunder"), [], {"x": 3}).ok, "cast for 3")
	Play.resolve(e)
	assert_eq(a.damage_marked + life - int(Play.life(e, 1)), 3, "3 damage in all")


func test_counters_split_by_the_bot() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 5)
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Blessings of Nature"), [a.object_id, b.object_id])
	assert_true(r.ok, "%s" % r.error)
	Play.resolve(e)
	assert_eq(_plus(a) + _plus(b), 4, "four counters in all")
	assert_true(_plus(a) >= 1 and _plus(b) >= 1, "each target gets at least one")


func test_counters_split_by_a_person() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0, 1]
	Play.lands(e, db, 0, "Forest", 5)
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Blessings of Nature"), [a.object_id, b.object_id])
	var asked := [0]
	var guard := 0
	while guard < 20:
		guard += 1
		if e.state.pending_decision is PlayerDecision and e.state.mode == EngineEnums.EngineMode.AWAITING_DECISION:
			var d := e.state.pending_decision as PlayerDecision
			if d.kind != &"DISTRIBUTE":
				break
			asked[0] += 1
			var act := GameAction.new()
			act.kind = GameAction.Kind.SUBMIT_DECISION
			act.player_id = 0
			act.extra = {split = {a.object_id: 0, b.object_id: 2}}
			var sr := e.submit(act)
			assert_true(sr.ok, "the split is taken: %s" % sr.error)
			continue
		if (e.state.stack as MagicStack).is_empty():
			break
		e.submit(Play.Fixtures.pass_priority(int(e.state.awaiting.get("player_id", e.state.priority_player_id))))
	assert_eq(asked[0], 1, "the person divides them once")
	assert_eq(_plus(b), 3, "one each, then the other two where they say")
	assert_eq(_plus(a), 1, "the other keeps its one")


func test_enters_and_divides_among_yours() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 5)
	Play.put(e, db, 1, BF, "Hill Giant")
	var hulk := Play.put(e, db, 0, HAND, "Verdurous Gearhulk")
	assert_true(Play.cast(e, 0, hulk).ok, "cast")
	Play.resolve(e)
	var total := 0
	for oid in e.state.zones.get_zone(BF, 0).object_ids:
		total += _plus(e.state.objects[oid])
	assert_eq(total, 4, "all four counters land on your creatures")


func test_total_mana_value() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 3)
	Play.lands(e, db, 0, "Swamp", 2)
	var c1 := Play.put(e, db, 0, GY, "Tuktuk Scrapper")
	var c2 := Play.put(e, db, 0, GY, "Ondu Cleric")
	var c3 := Play.put(e, db, 0, GY, "Kazandu Blademaster")
	var bear := Play.put(e, db, 0, GY, "Grizzly Bears")
	var spell := Play.put(e, db, 0, HAND, "March from the Tomb")
	var a := Play.Fixtures.cast_spell(0, spell.object_id)
	a.extra = {auto_pay = true}
	assert_true(e.submit(a).ok, "cast")
	assert_true(not _pick(e, bear.object_id), "a Bear isn't an Ally")
	assert_true(_pick(e, c1.object_id), "4 of 8")
	assert_true(_pick(e, c2.object_id), "6 of 8")
	assert_true(_pick(e, c3.object_id), "8 of 8")
	Play.resolve(e)
	assert_eq(_n(e, BF, 0, "Tuktuk Scrapper") + _n(e, BF, 0, "Ondu Cleric") + _n(e, BF, 0, "Kazandu Blademaster"), 3, "all three come back")


func test_different_controllers() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 3)
	var a := Play.put(e, db, 0, BF, "Hill Giant")
	var b := Play.put(e, db, 0, BF, "Grizzly Bears")
	var c := Play.put(e, db, 1, BF, "Craw Wurm")
	var spell := Play.put(e, db, 0, HAND, "Run Away Together")
	var act := Play.Fixtures.cast_spell(0, spell.object_id)
	act.extra = {auto_pay = true}
	assert_true(e.submit(act).ok, "cast")
	assert_true(e.submit(Play.Fixtures.choose_targets(0, [a.object_id])).ok, "one of yours")
	assert_true(not e.submit(Play.Fixtures.choose_targets(0, [b.object_id])).ok, "not a second of yours")
	var last := Play.Fixtures.choose_targets(0, [c.object_id])
	last.extra = {auto_pay = true}
	assert_true(e.submit(last).ok, "one of theirs")
	Play.resolve(e)
	assert_eq(_n(e, HAND, 0, "Hill Giant"), 1, "yours goes home")
	assert_eq(_n(e, HAND, 1, "Craw Wurm"), 1, "and theirs")


func test_two_bite_one() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 3)
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Allies at Last"), [wurm.object_id, a.object_id, b.object_id])
	assert_true(r.ok, "%s" % r.error)
	Play.resolve(e)
	assert_eq(_n(e, GY, 1, "Craw Wurm"), 1, "2 + 3 damage kills the 6/4")
	assert_eq(a.damage_marked + b.damage_marked, 0, "it doesn't hit back")



func test_exiled_cards_all_come_back() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 2)
	Play.lands(e, db, 0, "Plains", 2)
	var a := Play.put(e, db, 1, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Disorder in the Court"), [a.object_id, b.object_id], {"x": 2})
	assert_true(r.ok, "%s" % r.error)
	Play.resolve(e)
	assert_eq(_n(e, EX, 1, "Grizzly Bears") + _n(e, EX, 0, "Hill Giant"), 2, "both are gone")
	assert_eq(_tokens(e, 0, "Clue"), 2, "two Clues")
	e.state.step = EngineEnums.Step.END
	e.triggers._on_step_begin(e, EngineEnums.Step.END, 0)
	Play.resolve(e)
	assert_eq(_n(e, BF, 1, "Grizzly Bears"), 1, "theirs comes back to them")
	assert_eq(_n(e, BF, 0, "Hill Giant"), 1, "and yours to you")


func test_a_copy_of_each() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 5)
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Twinflame"), [a.object_id, b.object_id])
	assert_true(r.ok, "%s" % r.error)
	Play.resolve(e)
	assert_eq(_n(e, BF, 0, "Grizzly Bears"), 2, "a copy of the Bears")
	assert_eq(_n(e, BF, 0, "Hill Giant"), 2, "a copy of the Giant")
	e.state.step = EngineEnums.Step.END
	e.triggers._on_step_begin(e, EngineEnums.Step.END, 0)
	Play.resolve(e)
	assert_eq(_n(e, BF, 0, "Grizzly Bears") + _n(e, BF, 0, "Hill Giant"), 2, "both copies are exiled at the end step")


func test_cards_from_that_players_graveyard() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 2)
	var theirs := Play.put(e, db, 1, GY, "Lightning Bolt")
	var mine := Play.put(e, db, 0, GY, "Divination")
	var spell := Play.put(e, db, 0, HAND, "Memory's Journey")
	var act := Play.Fixtures.cast_spell(0, spell.object_id)
	act.extra = {auto_pay = true}
	assert_true(e.submit(act).ok, "cast")
	assert_true(e.submit(Play.Fixtures.choose_targets(0, [TargetingManager.encode_player(1)])).ok, "the opponent")
	assert_true(not _pick(e, mine.object_id), "not a card from your graveyard")
	assert_true(_pick(e, theirs.object_id), "a card from theirs")
	Play.resolve(e)
	assert_eq(_n(e, GY, 1, "Lightning Bolt"), 0, "it leaves the graveyard")
	assert_eq(_n(e, LIB, 1, "Lightning Bolt"), 1, "for its owner's library")


func test_any_number_phase_out() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 4)
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	var c := Play.put(e, db, 0, BF, "Craw Wurm")
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Clever Concealment"), [a.object_id, b.object_id])
	assert_true(r.ok, "%s" % r.error)
	Play.resolve(e)
	assert_true(a.phased_out and b.phased_out, "the two chosen ones")
	assert_true(not c.phased_out, "not the other")


func test_goad_all() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 4)
	var theirs := Play.put(e, db, 1, BF, "Grizzly Bears")
	var mine := Play.put(e, db, 0, BF, "Hill Giant")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Disrupt Decorum")).ok, "cast")
	Play.resolve(e)
	assert_true(KeywordRules.is_goaded(e.state, theirs), "theirs is goaded")
	assert_true(not KeywordRules.is_goaded(e.state, mine), "yours isn't")
