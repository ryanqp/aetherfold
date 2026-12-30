@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, first part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Mindslaver", "Sorin Markov", "Worst Fears", "Island", "Emrakul, the Promised End", "Construct a Cosmic Cube", "Grizzly Bears", "The Dominion Bracelet",
	"Secret of Bloodbending", "Cruel Entertainment", "Opposition Agent", "Worldly Tutor", "Forest", "Rampant Growth", "Lightning Bolt", "Word of Command", "Mountain",
	"Plains"]
const BODIES := [
	"Hill Giant", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_avocet_control"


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


## You cast something while the rival is the one to act.
func _meanwhile(e: RulesEngine, card: String, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> void:
	e.priority.give(e.state, 0)
	_cast(e, card, targets, extra, answer)


func _level(e: RulesEngine, card: String, loyalty: int = 9) -> GameObject:
	var o := Play.put(e, db, 0, BF, card)
	o.counters["loyalty"] = loyalty
	return o


func _exiled(e: RulesEngine, pid: int) -> Array:
	return e.state.zones.get_zone(EXILE, pid).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id])


func _yes() -> Callable:
	return func(_d: PlayerDecision) -> Variant: return true


func _no() -> Callable:
	return func(_d: PlayerDecision) -> Variant: return false

func _wear(e: RulesEngine, card: String, host: GameObject, pid: int = 0) -> GameObject:
	var o := Play.put(e, db, pid, BF, card)
	e.executor.AttachEffects.put_on(e, o, host.object_id)
	return o


func _my_turn(e: RulesEngine, step: int, answer: Callable = Callable()) -> void:
	_next_turn(e, EngineEnums.Step.UPKEEP, answer)
	_next_turn(e, step, answer)


func _creatures(e: RulesEngine, pid: int) -> Array:
	return e.state.zones.get_zone(BF, 0).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool: return e.is_creature_now(o) and o.controller_id == pid)




func _all_of(e: RulesEngine, zone: int, pid: int, card: String) -> Array:
	return Array(e.state.zones.get_zone(zone, pid).object_ids).map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool:
		return (zone != BF or o.controller_id == pid) and Query.called(o).get_slice(" // ", 0) == card)


## Targets the rival's face when that's on offer, else the first thing with one of these words in it.
func _face(words: Array = []) -> Callable:
	return func(d: PlayerDecision) -> Variant:
		for c in d.candidates:
			if c is int and int(c) == FACE:
				return FACE
		return _say(words).call(d)


func _all_abilities(o: GameObject, words: String) -> int:
	var i := 0
	for a in (o.definition as CardDefinition).abilities:
		if (a as Ability).kind == &"ACTIVATED":
			if (a as Ability).text.contains(words):
				return i
			i += 1
	return 0


## Yes to every offer, and the first choice with one of these words in it.
func _take(words: Array = []) -> Callable:
	return func(d: PlayerDecision) -> Variant:
		var v: Variant = _say(words).call(d)
		return true if v == null and d.kind == &"OPTIONAL_YES_NO" else v


func _token_of(e: RulesEngine, pid: int) -> GameObject:
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var o: GameObject = e.state.objects[id]
		if o.is_token and o.controller_id == pid:
			return o
	return null


func _lands_of(e: RulesEngine, pid: int) -> int:
	return e.state.zones.get_zone(BF, 0).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == pid and e._is_land(e.state.objects[id])).size()


## The rival casts something with these targets and the answers go to what follows.
func _dies(e: RulesEngine, o: GameObject, answer: Callable = Callable()) -> void:
	e.destroy_permanent(o)
	e.sba.check(e)
	Play.resolve(e, answer)


func _named_token(e: RulesEngine, pid: int, name: String) -> GameObject:
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var o: GameObject = e.state.objects[id]
		if o.is_token and o.controller_id == pid and Query.called(o) == name:
			return o
	return null




func _all_on(e: RulesEngine, pid: int) -> Array:
	return Array(e.state.zones.get_zone(BF, 0).object_ids).map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool: return o.controller_id == pid)
func _hits(e: RulesEngine, who: GameObject, answer: Callable = Callable()) -> void:
	assert_eq(Play.combat(e, [who], {}, EngineEnums.Step.POSTCOMBAT_MAIN, answer), "")


func _tap_lands(e: RulesEngine, pid: int, but: int = 0) -> void:
	var left := but
	for o in _all_on(e, pid):
		if e._is_land(o):
			(o as GameObject).tapped = left <= 0
			left -= 1


func _enters(e: RulesEngine, pid: int, card: String, answer: Callable = Callable()) -> GameObject:
	var o := Play.put(e, db, pid, BF, card)
	e.process_zone_events()
	Play.resolve(e, answer)
	e.sba.check(e)
	return o


func _lent_by(e: RulesEngine, o: GameObject, words: String) -> Ability:
	for a in e.layers.abilities_for(e.state, o):
		if (a as Ability).kind != &"TRIGGERED" and str((a as Ability).text).to_lower().contains(words):
			return a
	return null


func _use_lent(e: RulesEngine, o: GameObject, words: String, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> void:
	var a := _lent_by(e, o, words)
	assert_true(a != null, "nothing with " + words)
	if a == null:
		return
	var r := Play.activate(e, 0, o, a, targets, extra)
	assert_true(r.ok, r.error)
	Play.resolve(e, answer)
	e.sba.check(e)


func _way(e: RulesEngine, o: GameObject, words: String) -> Dictionary:
	for opt in e.kw.affordable_options(0, o):
		if (str(opt["label"]) + " " + str(opt["detail"])).to_lower().contains(words):
			return opt["extra"]
	assert_true(false, "no way with %s in %s" % [words, str(e.kw.affordable_options(0, o).map(func(x: Dictionary) -> String: return "%s: %s" % [x["label"], x["detail"]]))])
	return {}


func _tapped_lands(e: RulesEngine, pid: int) -> int:
	return _all_on(e, pid).filter(func(o: GameObject) -> bool: return e._is_land(o) and o.tapped).size()


func _marked(e: RulesEngine, o: GameObject, counter: String) -> int:
	return int((e.state.objects.get(o.object_id, o) as GameObject).counters.get(counter, 0))


func _ready(e: RulesEngine, pid: int, card: String) -> GameObject:
	var o := Play.put(e, db, pid, BF, card)
	o.summoned_this_turn = false
	return o


func _chapter(e: RulesEngine, saga: GameObject, n: int, answer: Callable = Callable()) -> void:
	e.triggers.add_lore(e, saga, n, true)
	Play.resolve(e, answer)
	e.sba.check(e)


func _marked_mana(e: RulesEngine) -> int:
	var n := 0
	for row in (e.mana.pool(0) as ManaPool).restricted:
		n += int((row as Dictionary)["n"])
	return n


func _chips(e: RulesEngine, pid: int) -> Array:
	return Array(e.state.zones.get_zone(BF, 0).emblem_ids).map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool: return o.controller_id == pid)


const MAIN := EngineEnums.Step.PRECOMBAT_MAIN


func _hold(e: RulesEngine, pid: int, names: Array) -> void:
	for n in names:
		Play.put(e, db, pid, HAND, str(n))


## You control the other player during their next turn, and nobody controls anybody after it.
func _rules_next_turn(e: RulesEngine) -> void:
	assert_eq(e.driver_of(1), 1, "not before their turn")
	_next_turn(e, MAIN)
	assert_eq(e.state.active_player_id, 1)
	assert_eq(e.driver_of(1), 0, "in your hands")
	assert_eq(e.driver_of(0), 0)
	assert_eq(e.interactive_seats, [0, 1], "you're asked for both")
	_next_turn(e, MAIN)
	assert_eq(e.driver_of(1), 1, "over with that turn")
	assert_eq(e.interactive_seats, [0])


func test_mindslaver() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var o := _ready(e, 0, "Mindslaver")
	_use(e, o, 0, [FACE])
	assert_true(_all_of(e, GRAVEYARD, 0, "Mindslaver").size() == 1, "sacrificed")
	_rules_next_turn(e)


func test_mindslaver_on_yourself_does_nothing() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_use(e, _ready(e, 0, "Mindslaver"), 0, [ME])
	_my_turn(e, MAIN)
	assert_eq(e.driver_of(0), 0)
	assert_eq(e.state.puppets, [])


func test_sorin_markov() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_use(e, _level(e, "Sorin Markov"), 2, [FACE])
	_rules_next_turn(e)


func test_worst_fears() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_cast(e, "Worst Fears", [FACE])
	assert_eq(_all_of(e, EXILE, 0, "Worst Fears").size(), 1)
	_rules_next_turn(e)


func test_the_newest_control_is_the_one_that_works() -> void:
	var e := _game()
	RulesEngine.Puppets.order(e, 1, 1, "TURN")
	RulesEngine.Puppets.order(e, 1, 0, "TURN")
	_next_turn(e, MAIN)
	assert_eq(e.driver_of(1), 0)


func test_a_skipped_turn_is_not_the_next_turn() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_cast(e, "Worst Fears", [FACE])
	e.state.players[1].turns_to_skip = 1
	_next_turn(e, MAIN)
	assert_eq(e.state.active_player_id, 0)
	assert_eq(e.driver_of(1), 1)
	_next_turn(e, MAIN)
	assert_eq(e.state.active_player_id, 1)
	assert_eq(e.driver_of(1), 0, "the control waited for a turn they really have (CR 723.1b)")


func test_emrakul() -> void:
	var e := _game()
	e.interactive_seats = [0]
	Play.lands(e, db, 0, "Island", 8)
	var o := Play.put(e, db, 0, HAND, "Emrakul, the Promised End")
	assert_true(Play.cast(e, 0, o, []).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Emrakul, the Promised End") != null)
	_next_turn(e, MAIN)
	assert_eq(e.state.active_player_id, 1)
	assert_eq(e.driver_of(1), 0)
	_next_turn(e, MAIN)
	assert_eq(e.state.active_player_id, 1, "their extra turn")
	assert_eq(e.driver_of(1), 1, "is theirs")
	_next_turn(e, MAIN)
	assert_eq(e.state.active_player_id, 0)


func test_construct_a_cosmic_cube() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var o := _ready(e, 0, "Construct a Cosmic Cube")
	e.add_counters(o, "plan", 6, 0)
	e.process_zone_events()
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Construct a Cosmic Cube") != null, "six aren't enough")
	e.draw_card(0)
	e.draw_card(0)
	e.process_zone_events()
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1, "a Villain for the second card")
	assert_false(Play.on_battlefield(e, 0, "Construct a Cosmic Cube") != null, "the seventh counter")
	_rules_next_turn(e)


func test_the_dominion_bracelet() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var bear := _ready(e, 0, "Grizzly Bears")
	var b := _ready(e, 0, "The Dominion Bracelet")
	_use(e, b, 0, [bear.object_id])
	assert_eq(_pt(e, bear), [3, 3])
	var before := _tapped_lands(e, 0)
	_use_lent(e, bear, "exile", [FACE], {"auto_pay": true})
	assert_eq(_tapped_lands(e, 0) - before, 12, "{15} less its power")
	assert_eq(_all_of(e, EXILE, 0, "The Dominion Bracelet").size(), 1)
	_rules_next_turn(e)


func test_secret_of_bloodbending_for_a_combat() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_cast(e, "Secret of Bloodbending", [FACE])
	assert_eq(_all_of(e, EXILE, 0, "Secret of Bloodbending").size(), 1)
	_next_turn(e, MAIN)
	assert_eq(e.driver_of(1), 1, "their main phase is their own")
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	assert_eq(e.driver_of(1), 0, "their combat is yours")
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(e.driver_of(1), 1)
	assert_eq(e.interactive_seats, [0])


func test_secret_of_bloodbending_for_a_turn() -> void:
	var e := _game()
	e.interactive_seats = [0]
	Play.lands(e, db, 0, "Island", 6)
	_cast(e, "Secret of Bloodbending", [FACE], {"waterbend": true})
	_rules_next_turn(e)


func test_cruel_entertainment() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_cast(e, "Cruel Entertainment", [ME, FACE])
	_next_turn(e, MAIN)
	assert_eq(e.driver_of(1), 0)
	_next_turn(e, MAIN)
	assert_eq(e.state.active_player_id, 0)
	assert_eq(e.driver_of(0), 1, "and they play yours")
	assert_eq(e.interactive_seats, [], "a bot isn't asked on screen")
	_next_turn(e, MAIN)
	assert_eq(e.interactive_seats, [0])


func test_opposition_agent() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_ready(e, 0, "Opposition Agent")
	_next_turn(e, MAIN)
	_stack(e, 1, ["Island", "Grizzly Bears"])
	var asked := []
	_they_cast(e, "Worldly Tutor", [], func(d: PlayerDecision) -> Variant:
		asked.append(d.player_id)
		assert_eq(e.driver_of(d.player_id), 0, "you choose for them")
		return null)
	assert_eq(asked.size(), 1, "one question")
	assert_eq(e.driver_of(1), 1, "only while they search")
	var bears := _all_of(e, EXILE, 1, "Grizzly Bears")
	assert_eq(bears.size(), 1, "exiled, not on top")
	_next_turn(e, MAIN)
	for o in _all_on(e, 0):
		if e._is_land(o) and Query.called(o) == "Forest":
			o.tapped = true
	assert_true(Play.cast(e, 0, bears[0], []).ok, "with mana of any color")
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null)


func test_opposition_agent_and_a_fetch_land() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_ready(e, 0, "Opposition Agent")
	_next_turn(e, MAIN)
	_stack(e, 1, ["Forest"])
	var n := _all_on(e, 1).size()
	_they_cast(e, "Rampant Growth")
	assert_eq(_all_on(e, 1).size(), n, "no land for them")
	var there := _exiled(e, 1).filter(func(o: GameObject) -> bool: return e._is_land(o))
	assert_eq(there.size(), 1)
	_next_turn(e, MAIN)
	var a := GameAction.new()
	a.kind = GameAction.Kind.PLAY_LAND
	a.player_id = 0
	a.object_id = (there[0] as GameObject).object_id
	var r := e.submit(a)
	assert_true(r.ok, r.error)


func test_your_own_search_under_your_agent() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_ready(e, 0, "Opposition Agent")
	var n := _all_on(e, 0).size()
	_cast(e, "Rampant Growth")
	assert_eq(_all_on(e, 0).size(), n + 1)


func test_word_of_command_casts_their_creature() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_hold(e, 1, ["Grizzly Bears", "Lightning Bolt"])
	var asked := []
	_cast(e, "Word of Command", [FACE], {}, func(d: PlayerDecision) -> Variant:
		asked.append(d.prompt)
		return _all_of(e, HAND, 1, "Grizzly Bears")[0].object_id if d.prompt.contains("which card") else null)
	assert_true(Play.on_battlefield(e, 1, "Grizzly Bears") != null, str(asked))
	assert_eq(_tapped_lands(e, 1), 2, "with their own lands")
	assert_eq(e.driver_of(1), 1)
	assert_eq(e.interactive_seats, [0])


func test_word_of_command_aims_their_spell() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_hold(e, 1, ["Lightning Bolt"])
	var theirs := _ready(e, 1, "Grizzly Bears")
	_cast(e, "Word of Command", [FACE], {}, func(d: PlayerDecision) -> Variant:
		if d.prompt.contains("which card"):
			return _all_of(e, HAND, 1, "Lightning Bolt")[0].object_id
		return theirs.object_id)
	assert_false(Play.on_battlefield(e, 1, "Grizzly Bears") != null, "at their own creature")
	assert_eq(_all_of(e, GRAVEYARD, 1, "Lightning Bolt").size(), 1)


func test_word_of_command_and_a_card_they_cant_play() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_hold(e, 1, ["Emrakul, the Promised End", "Forest"])
	_tap_lands(e, 1, 1)
	_cast(e, "Word of Command", [FACE], {}, func(d: PlayerDecision) -> Variant:
		return _all_of(e, HAND, 1, "Emrakul, the Promised End")[0].object_id if d.prompt.contains("which card") else null)
	assert_eq(_all_of(e, HAND, 1, "Emrakul, the Promised End").size(), 1, "too expensive: it stays")
	_cast(e, "Word of Command", [FACE], {}, func(d: PlayerDecision) -> Variant:
		return _all_of(e, HAND, 1, "Forest")[0].object_id if d.prompt.contains("which card") else null)
	assert_eq(_all_of(e, HAND, 1, "Forest").size(), 1, "a land only in their own turn")
	assert_eq(e.driver_of(1), 1)


# --- At the table -------------------------------------------------------------------------------------------------------------------------------

func _table(online: bool = false) -> GameSession:
	var s := GameSession.new()
	s.skip_ai = online
	s.start_table_demo(1)
	s.keep_hand(0)
	if online:
		s.as_seat(1, func() -> void: s.keep_hand(1))
	## (few enough cards that nobody has to discard at the end of a turn)
	for pid in 2:
		var hand: Zone = s.engine.state.zones.get_zone(HAND, pid)
		for id in hand.object_ids.duplicate().slice(0, 4):
			s.engine.state.zones.move(int(id), LIBRARY, pid)
	return s


func test_you_play_the_bots_turn() -> void:
	var s := _table()
	var e := s.engine
	var turn := e.state.turn_number
	RulesEngine.Puppets.order(e, 1, 0, "TURN")
	s.end_you_turn()
	s.follow()
	assert_eq(e.state.active_player_id, 1, "their turn waits for you")
	assert_eq(e.state.turn_number, turn + 1)
	assert_eq(e.state.phase, EngineEnums.Phase.MAIN_1)
	assert_eq(s.you_seat, 1, "seen from their side")
	assert_eq(s.home(), 0)
	assert_true(s.can_play())
	assert_true(s.view.active_is_you)
	assert_true(str(s.view.you.get("status", "")).contains("Played by"), str(s.view.you.get("status", "")))
	var land := Play.put(e, e.cards, 1, HAND, "Mountain")
	assert_true(s.play_land(land.object_id).ok, s.last_error)
	assert_eq(e.state.objects.values().filter(func(o: GameObject) -> bool: return o.zone == BF and o.controller_id == 1 and Query.called(o) == "Mountain").size() > 0, true)
	s.end_you_turn()
	s.follow()
	assert_eq(e.state.active_player_id, 0, "and then it's your own turn")
	assert_eq(s.you_seat, 0)
	assert_true(s.can_play())
	assert_eq(e.state.puppets, [])


func test_the_bot_plays_your_turn() -> void:
	var s := _table()
	var e := s.engine
	var turn := e.state.turn_number
	RulesEngine.Puppets.order(e, 0, 1, "TURN")
	s.end_you_turn()
	s.follow()
	assert_eq(e.state.active_player_id, 0)
	assert_eq(e.state.turn_number, turn + 4, "your next turn went by in the bot's hands")
	assert_eq(s.you_seat, 0)
	assert_true(s.can_play())


func test_the_host_plays_the_guests_turn() -> void:
	var s := _table(true)
	var e := s.engine
	RulesEngine.Puppets.order(e, 1, 0, "TURN")
	s.end_you_turn()
	s.follow()
	assert_eq(e.state.active_player_id, 1)
	assert_eq(s.you_seat, 1, "the host's table turns to the guest's side")
	assert_true(s.can_play())
	assert_eq(e.driver_of(s.seat_for(1)), 0, "the guest only watches")
	var theirs := s.view_for_guest()
	assert_eq(int(theirs.rival["seat"]), 1, "still from their own side")
	assert_false(theirs.you_prompt.size() > 0)
	s.end_you_turn()
	s.follow()
	assert_eq(e.state.active_player_id, 0)
	assert_eq(s.you_seat, 0)


func test_the_guest_plays_the_hosts_turn() -> void:
	var s := _table(true)
	var e := s.engine
	RulesEngine.Puppets.order(e, 0, 1, "TURN")
	s.end_you_turn()
	s.as_seat(1, func() -> void: s.end_you_turn())
	s.follow()
	assert_eq(e.state.active_player_id, 0)
	assert_eq(s.you_seat, 0)
	assert_false(s.can_play(), "the host watches")
	assert_true(s.why_not().contains("controls you"), s.why_not())
	assert_eq(s.seat_for(1), 0, "the guest plays the host's side")
	assert_eq(int(s.view_for_guest().rival["seat"]), 0)
	var land := Play.put(e, e.cards, 0, HAND, "Mountain")
	s.as_seat(0, func() -> void: assert_true(s.play_land(land.object_id).ok, s.last_error))
	s.as_seat(0, func() -> void: s.end_you_turn())
	s.follow()
	assert_eq(e.state.active_player_id, 1)
	assert_eq(s.seat_for(1), 1)
	assert_true(s.can_play() or s.seat_for(0) == 0)


func _answer(s: GameSession, choice: Variant) -> void:
	var a := GameAction.new()
	a.kind = GameAction.Kind.SUBMIT_DECISION
	a.player_id = s.you_seat
	a.extra = {choice = choice}
	var r := s.submit(a)
	assert_true(r.ok, r.error)
	s.resolve_stack_then_yield()
	s.follow()


func test_you_attack_yourself_and_block() -> void:
	var s := _table()
	var e := s.engine
	var bear := _ready(e, 1, "Grizzly Bears")
	var mine := _ready(e, 0, "Grizzly Bears")
	RulesEngine.Puppets.order(e, 1, 0, "TURN")
	s.end_you_turn()
	s.follow()
	assert_eq(s.you_seat, 1)
	s._advance_to_attackers()
	assert_eq(e.state.step, EngineEnums.Step.DECLARE_ATTACKERS)
	var r := s.attack_with([bear.object_id])
	assert_true(r.ok, r.error)
	s.follow()
	assert_true(s.awaiting_blocks, "you decide your own blocks too")
	assert_eq(s.you_seat, 0, "from your own side")
	var b := s.declare_blocks({bear.object_id: [mine.object_id]})
	assert_true(b.ok, b.error)
	s.follow()
	assert_eq(e.state.active_player_id, 1)
	assert_eq(s.you_seat, 1, "and on with their turn")
	assert_eq(e.state.phase, EngineEnums.Phase.MAIN_2)
	assert_eq(_all_of(e, GRAVEYARD, 0, "Grizzly Bears").size(), 1, "both bears died")
	assert_eq(_all_of(e, GRAVEYARD, 1, "Grizzly Bears").size(), 1)


func test_only_their_combat_is_yours_at_the_table() -> void:
	var s := _table()
	var e := s.engine
	var bear := _ready(e, 1, "Grizzly Bears")
	var turn := e.state.turn_number
	RulesEngine.Puppets.order(e, 1, 0, "COMBAT")
	s.end_you_turn()
	s.follow()
	assert_eq(e.state.turn_number, turn + 1)
	assert_eq(e.state.step, EngineEnums.Step.BEGIN_COMBAT)
	assert_eq(s.you_seat, 1)
	assert_true(s.can_play())
	assert_false(bear.tapped)
	s.end_you_turn()
	s.follow()
	assert_eq(e.state.active_player_id, 0, "their bear stayed home, the bot ended its turn")
	assert_eq(e.state.turn_number, turn + 2)
	assert_eq(e.state.players[0].life, 40)
	assert_eq(s.you_seat, 0)


func test_your_agent_and_the_bots_search_at_the_table() -> void:
	var s := _table()
	var e := s.engine
	_ready(e, 0, "Opposition Agent")
	for c in ["Forest", "Forest"]:
		_ready(e, 1, c)
	for z in [HAND, LIBRARY]:
		for id in e.state.zones.get_zone(z, 1).object_ids.duplicate():
			e.state.zones.move(int(id), GRAVEYARD, 1)
	for c in ["Island", "Forest", "Plains"]:
		Play.put(e, db, 1, LIBRARY, c)
	Play.put(e, db, 1, HAND, "Rampant Growth")
	var turn := e.state.turn_number
	s.end_you_turn()
	s.follow()
	assert_eq(e.state.turn_number, turn + 1)
	assert_eq(e.state.mode, EngineEnums.EngineMode.AWAITING_DECISION, "the bot cast its spell")
	assert_eq(s.you_seat, 1, "you look through their library")
	assert_true(s.view.active_is_you)
	_answer(s, (e.state.pending_decision as PlayerDecision).candidates[0])
	assert_eq(_exiled(e, 1).filter(func(o: GameObject) -> bool: return e._is_land(o)).size(), 1)
	assert_eq(e.state.active_player_id, 0, "the bot finished its turn")
	assert_eq(s.you_seat, 0)
