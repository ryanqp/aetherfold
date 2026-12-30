@tool
extends McpTestSuite
## The rules of FinchWords and FinchEffects on real cards, Counters put by keywords, tokens that leave, and suspected creatures part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Goliath Hatchery", "Minsc & Boo, Timeless Heroes"]
const BODIES := [
	"Benthic Biomancer", "Doubling Season", "Sharktocrab", "Hill Giant", "Grizzly Bears", "Saddleback Lagac", "Student of Warfare", "Rescue Skiff", "Mystic Remora",
	"Exemplar of Light", "Colossal Dreadmaw", "Contagion Clasp", "Crawling Chorus", "Shock", "Person of Interest", "Blood Artist", "Cackling Counterpart", "Damnation",
	"Raise the Alarm", "Mountain", "Island", "Forest", "Plains", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_counter_rules"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)
	for n in BODIES:
		assert_true(db.definition_for(n) != null, n)


func _game(library_card: String = "Island") -> RulesEngine:
	var e := Play.new_game(db, library_card)
	e.cards = db
	for land in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
		Play.lands(e, db, 0, land, 4)
		Play.lands(e, db, 1, land, 4)
	return e


func _quiet(e: RulesEngine) -> void:
	e.process_zone_events()
	(e.state.stack as MagicStack).entries.clear()


func _next_turn(e: RulesEngine, step: int, answer: Callable = Callable()) -> void:
	if e.state.step == EngineEnums.Step.UPKEEP:
		Play.to_step(e, EngineEnums.Step.DRAW, answer)
	Play.to_step(e, EngineEnums.Step.UPKEEP, answer)
	if step != EngineEnums.Step.UPKEEP:
		Play.to_step(e, step, answer)


func _cast(e: RulesEngine, card: String, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> void:
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, card), targets, extra)
	assert_true(r.ok, "%s: %s" % [card, r.error])
	Play.resolve(e, answer)
	e.sba.check(e)


## The rival casts something in your turn.
func _they_cast(e: RulesEngine, card: String, targets: Array = [], answer: Callable = Callable()) -> void:
	e.priority.give(e.state, 1)
	var r := Play.cast(e, 1, Play.put(e, db, 1, HAND, card), targets)
	assert_true(r.ok, "%s: %s" % [card, r.error])
	Play.resolve(e, answer)
	e.sba.check(e)
	e.priority.give(e.state, 0)


func _use(e: RulesEngine, o: GameObject, index: int, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> void:
	var r := Play.activate(e, 0, o, Play.ability(o, &"ACTIVATED", index), targets, extra)
	assert_true(r.ok, r.error)
	Play.resolve(e, answer)
	e.sba.check(e)


func _crew(e: RulesEngine, o: GameObject) -> void:
	for act in e.kw.special_actions(0):
		var ga := act as GameAction
		if ga.object_id == o.object_id and str(ga.extra.get("special", "")) == "crew":
			var r := e.submit(ga)
			assert_true(r.ok, r.error)
			Play.resolve(e)
			return
	assert_true(false, "nothing to crew with")


func _plus(o: GameObject) -> int:
	return int(o.counters.get("+1/+1", 0))


func _pt(e: RulesEngine, o: GameObject) -> Array:
	return [e.power_of(o), e.toughness_of(o)]


## How many of these cards are on the battlefield for that player.
func _have(e: RulesEngine, pid: int, names: Array) -> Array:
	return names.map(func(n: String) -> int: return Play.count_in(e, BF, pid, n))


## Answers a choice with the first option that has one of these words in it.
func _say(words: Array) -> Callable:
	return func(d: PlayerDecision) -> Variant:
		for w in words:
			for i in d.candidates.size():
				var c: Variant = d.candidates[i]
				var told := str((d.info.get(str(c), {}) as Dictionary).get("label", c))
				if told.contains(str(w)):
					return (c as Dictionary).get("value", c) if c is Dictionary else c
		return null


## These cards on top of that library, the first one on the very top.
func _stack(e: RulesEngine, pid: int, names: Array) -> void:
	for i in range(names.size() - 1, -1, -1):
		var o := Play.put(e, db, pid, LIBRARY, str(names[i]))
		var ids: Array[int] = e.state.zones.get_zone(LIBRARY, pid).object_ids
		ids.erase(o.object_id)
		ids.insert(0, o.object_id)


func _in(e: RulesEngine, zone: int, pid: int, names: Array) -> Array:
	return names.map(func(n: String) -> int: return Play.count_in(e, zone, pid, n))


func _tapped(e: RulesEngine) -> int:
	return e.state.zones.get_zone(BF, 0).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == 0 and (e.state.objects[id] as GameObject).tapped).size()


func _token(e: RulesEngine, pid: int) -> GameObject:
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var o: GameObject = e.state.objects[int(id)]
		if o.is_token and o.controller_id == pid:
			return o
	return null


## Blocks as given ({attacker: blocker or blockers}); true when the engine allows it.
func _block(e: RulesEngine, blocks: Dictionary) -> bool:
	Play.to_step(e, EngineEnums.Step.DECLARE_BLOCKERS)
	if int(e.state.awaiting.get("player_id", -1)) == e.state.active_player_id:
		e.submit(Fixtures.pass_priority(e.state.active_player_id))
	var by := {}
	for k in blocks:
		var who: Array = blocks[k] if blocks[k] is Array else [blocks[k]]
		by[(k as GameObject).object_id] = who.map(func(o: GameObject) -> int: return o.object_id)
	var b := GameAction.new()
	b.kind = GameAction.Kind.DECLARE_BLOCKERS
	b.player_id = 1 - e.state.active_player_id
	b.extra = {blockers = by}
	return e.submit(b).ok


## Something a card in hand can do beside being cast (suspend ...).
func _special(e: RulesEngine, o: GameObject, what: String) -> void:
	for act in e.kw.special_actions(0):
		var ga := act as GameAction
		if ga.object_id == o.object_id and str(ga.extra.get("special", "")) == what:
			var r := e.submit(ga)
			assert_true(r.ok, r.error)
			Play.resolve(e)
			return
	assert_true(false, "no " + what)


## The spell of theirs on top of the stack, left there for you to answer.
func _they_start(e: RulesEngine, card: String, targets: Array = []) -> int:
	e.priority.give(e.state, 1)
	var r := Play.cast(e, 1, Play.put(e, db, 1, HAND, card), targets)
	assert_true(r.ok, "%s: %s" % [card, r.error])
	e.priority.give(e.state, 0)
	return ((e.state.stack as MagicStack).entries[-1] as StackEntry).stack_id


## Casts a card face down and lets it land; the permanent.
func _face_down(e: RulesEngine, card: String, mode: String = "disguise") -> GameObject:
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, card), [], {"mode": mode})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	return Play.on_battlefield(e, 0, card)


## Something a permanent can do besides its abilities (turn face up, unlock ...); the answers go to what that triggers.
func _act(e: RulesEngine, o: GameObject, what: String, answer: Callable = Callable()) -> void:
	for act in e.kw.special_actions(0):
		var ga := act as GameAction
		if ga.object_id == o.object_id and str(ga.extra.get("special", "")) == what:
			var r := e.submit(ga)
			assert_true(r.ok, r.error)
			Play.resolve(e, answer)
			e.sba.check(e)
			return
	assert_true(false, "no " + what)


func _tap_for(e: RulesEngine, o: GameObject, index: int = 0, extra: Dictionary = {}) -> void:
	var a := GameAction.new()
	a.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	a.player_id = 0
	a.object_id = o.object_id
	a.ability_id = Play.ability(o, &"MANA", index).ability_id
	a.extra = extra
	var r := e.submit(a)
	assert_true(r.ok, r.error)
	Play.resolve(e)


func _pool(e: RulesEngine) -> Array:
	var p: Variant = e.mana.pool(0)
	return [p.w, p.u, p.b, p.r, p.g, p.colorless]


func _is(o: GameObject, q: Dictionary) -> bool:
	return Query._matches(o, o, q)


## (a named check that fails says what it got, too)
func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> void:
	super(actual, expected, msg if msg == "" else "%s: expected %s, got %s" % [msg, str(expected), str(actual)])


# --- Cards -------------------------------------------------------------------------------------------------------------

func _me(e: RulesEngine) -> PlayerState:
	return e.state.players[0]


func _them(e: RulesEngine) -> PlayerState:
	return e.state.players[1]


func test_adapt_tells_and_doubles() -> void:
	var e := _game()
	var wiz := Play.put(e, db, 0, BF, "Benthic Biomancer")
	_quiet(e)
	var held := Play.hand(e, 0)
	_use(e, wiz, 0)
	assert_eq([_plus(wiz), Play.hand(e, 0) - held, (e.state.zones.get_zone(GRAVEYARD, 0) as Zone).object_ids.size()], [1, 0, 1], "drew and discarded")
	_use(e, wiz, 0)
	assert_eq(_plus(wiz), 1, "only without counters")
	e = _game()
	Play.put(e, db, 0, BF, "Doubling Season")
	var crab := Play.put(e, db, 0, BF, "Sharktocrab")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_use(e, crab, 0)
	assert_eq([_plus(crab), foe.tapped], [2, true])


func test_support_aims() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	var picks := [b.object_id, foe.object_id]
	_cast(e, "Saddleback Lagac", [], {}, func(d: PlayerDecision) -> Variant:
		for id in picks.duplicate():
			if d.candidates.has(id):
				picks.erase(id)
				return id
		return null)
	var lizard := Play.on_battlefield(e, 0, "Saddleback Lagac")
	assert_eq([_plus(a), _plus(b), _plus(foe), _plus(lizard)], [0, 1, 1, 0], "the two you chose")


func test_level_up_station_and_age_double() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Doubling Season")
	var knight := Play.put(e, db, 0, BF, "Student of Warfare")
	var ship := Play.put(e, db, 0, BF, "Rescue Skiff")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_act(e, knight, "level_up")
	assert_eq([int(knight.counters.get("level", 0)), _pt(e, knight)], [2, [3, 3]])
	_act(e, ship, "station")
	assert_true(int(ship.counters.get("charge", 0)) in [4, 6], "twice the power: %d" % int(ship.counters.get("charge", 0)))
	assert_true(bear.tapped or knight.tapped)
	e = _game()
	Play.put(e, db, 0, BF, "Doubling Season")
	var fish := Play.put(e, db, 0, BF, "Mystic Remora")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	var before := 0
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([int(fish.counters.get("age", 0)), _tapped(e) - before], [2, 2], "two counters, so {2}")


func test_counters_put_by_you() -> void:
	var e := _game()
	var angel := Play.put(e, db, 0, BF, "Exemplar of Light")
	_quiet(e)
	var held := Play.hand(e, 0)
	e.add_counters(angel, "+1/+1", 1, 1)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0) - held, 0, "the rival did that")
	e.gain_life(0, 1)
	Play.resolve(e)
	assert_eq([_plus(angel), Play.hand(e, 0) - held], [2, 1])


func test_proliferate_leaves_your_own_troubles() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Doubling Season")
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	mine.counters["+1/+1"] = 1
	var stuck := Play.put(e, db, 0, BF, "Hill Giant")
	stuck.counters["stun"] = 1
	var foe := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	foe.counters["-1/-1"] = 1
	var clasp := Play.put(e, db, 0, BF, "Contagion Clasp")
	_quiet(e)
	_use(e, clasp, 0)
	assert_eq([_plus(mine), int(stuck.counters["stun"]), int(foe.counters["-1/-1"])], [3, 1, 2])


func test_toxic_tokens_count_once() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Goliath Hatchery")
	var beast := _token(e, 0)
	beast.summoned_this_turn = false
	assert_eq(Play.combat(e, [beast]), "")
	assert_eq([_them(e).poison, Play.life(e, 1)], [1, 37])
	e = _game()
	var choir := Play.put(e, db, 0, BF, "Crawling Chorus")
	_quiet(e)
	_they_cast(e, "Shock", [choir.object_id])
	var mite := _token(e, 0)
	mite.summoned_this_turn = false
	assert_eq([e.keyword_n(mite, "toxic"), e._can_block(mite.object_id, 0)], [1, false])


func test_suspected_creatures_cant_block() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Person of Interest")
	var rogue := Play.on_battlefield(e, 0, "Person of Interest")
	assert_eq([rogue.suspected, e.has_keyword(rogue, "Menace"), e._can_block(rogue.object_id, 0)], [true, true, false])
	rogue.suspected = false
	assert_eq([e.has_keyword(rogue, "Menace"), e._can_block(rogue.object_id, 0)], [false, true])


func test_tokens_die_together_too() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Blood Artist")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Cackling Counterpart", [Play.on_battlefield(e, 0, "Blood Artist").object_id])
	assert_eq(Play.tokens(e, 0), 1)
	_cast(e, "Damnation")
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [46, 34], "two Artists, three creatures")


## "Sacrifice ... . When you do": a token counts as well.
func test_a_sacrificed_token_counts() -> void:
	var e := _game()
	var walker := Play.put(e, db, 0, BF, "Minsc & Boo, Timeless Heroes")
	_quiet(e)
	_cast(e, "Raise the Alarm")
	walker.counters["loyalty"] = 5
	_use(e, walker, 1, [], {}, func(d: PlayerDecision) -> Variant: return FACE if d.candidates.has(FACE) else null)
	assert_eq([Play.tokens(e, 0), Play.life(e, 1)], [1, 39], "a Soldier's power")

