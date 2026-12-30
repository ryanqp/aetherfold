@tool
extends McpTestSuite
## The rules of HeronWords, HeronEffects and their neighbours on real cards, second part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Order of Succession", "Grenzo's Rebuttal", "Reins of Power", "Starlight Spectacular", "Memory Jar", "Thieves' Auction", "Dichotomancy", "Haunting Echoes",
	"Bounty of the Hunt", "Shambling Swarm", "False Orders", "Cyclopean Tomb", "Mudslide", "Atraxa, Grand Unifier", "Y'shtola Rhul"]
const BODIES := [
	"Grizzly Bears", "Hill Giant", "Elite Vanguard", "Rod of Ruin", "Shock", "Lightning Bolt", "Craw Wurm", "Forest", "Swamp", "Serra Angel", "Divination", "Island",
	"Glorious Anthem", "Ornithopter", "Air Elemental", "Elvish Visionary", "Mountain", "Plains"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_plover_more"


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

func test_order_of_succession() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Elite Vanguard")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Order of Succession", [], {}, _take(["Hill Giant"]))
	assert_eq([bears.controller_id, giant.controller_id], [1, 0])


func test_grenzos_rebuttal() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Rod of Ruin")
	_quiet(e)
	_cast(e, "Grenzo's Rebuttal")
	assert_eq([_have(e, 1, ["Hill Giant", "Rod of Ruin"]), _lands_of(e, 1), _lands_of(e, 0), Play.tokens(e, 0) + _have(e, 0, ["Grizzly Bears"])[0]], [[0, 0], 19, 19, 1],
		"one of the two creatures goes")


func test_reins_of_power() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	giant.tapped = true
	_cast(e, "Reins of Power", [FACE])
	assert_eq([bears.controller_id, giant.controller_id, giant.tapped, e.has_keyword(giant, "Haste")], [1, 0, false, true])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([bears.controller_id, giant.controller_id], [0, 1])


func test_starlight_spectacular() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Starlight Spectacular")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var guard := Play.put(e, db, 0, BF, "Elite Vanguard")
	_quiet(e)
	e.interactive_seats = [0]
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT, _take(["Hill Giant", "Elite Vanguard"]))
	Play.resolve(e, _take(["Hill Giant", "Elite Vanguard"]))
	assert_eq([_pt(e, giant), _pt(e, guard), _pt(e, bears)], [[3, 3], [3, 2], [4, 4]])


func test_memory_jar() -> void:
	var e := _game()
	var jar := Play.put(e, db, 0, BF, "Memory Jar")
	for _i in 2:
		Play.put(e, db, 0, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Lightning Bolt")
	_quiet(e)
	_use(e, jar, 0)
	assert_eq([Play.hand(e, 0), Play.hand(e, 1), _exiled(e, 0).size(), (_exiled(e, 1)[0] as GameObject).face_down], [7, 7, 2, true])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_in(e, HAND, 0, ["Shock"]), _in(e, HAND, 1, ["Lightning Bolt"]), Play.hand(e, 0), Play.hand(e, 1)], [[2], [1], 2, 1])


func test_thieves_auction() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_cast(e, "Thieves' Auction")
	var mine := _all_on(e, 0)
	var theirs := _all_on(e, 1)
	assert_eq([mine.size(), theirs.size(), mine.all(func(o: GameObject) -> bool: return o.tapped), _have(e, 0, ["Craw Wurm"]), _exiled(e, 0).size() + _exiled(e, 1).size()],
		[21, 21, true, [1], 0], "every card back, taken in turns")


func test_dichotomancy() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Hill Giant").tapped = true
	Play.put(e, db, 1, BF, "Rod of Ruin")
	for card in ["Hill Giant", "Rod of Ruin"]:
		Play.put(e, db, 1, LIBRARY, card)
	_quiet(e)
	_cast(e, "Dichotomancy", [FACE])
	assert_eq([_have(e, 0, ["Hill Giant", "Rod of Ruin"]), _in(e, LIBRARY, 1, ["Rod of Ruin"])], [[1, 0], [1]])


func test_haunting_echoes() -> void:
	var e := _game()
	for card in ["Shock", "Forest"]:
		Play.put(e, db, 1, GRAVEYARD, card)
		Play.put(e, db, 1, LIBRARY, card)
	Play.put(e, db, 1, LIBRARY, "Shock")
	_quiet(e)
	_cast(e, "Haunting Echoes", [FACE])
	assert_eq([_in(e, EXILE, 1, ["Shock", "Forest"]), _in(e, GRAVEYARD, 1, ["Forest"]), _in(e, LIBRARY, 1, ["Shock"])], [[3, 0], [1], [0]])


func test_bounty_of_the_hunt() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Bounty of the Hunt", [bears.object_id])
	assert_eq(_plus(bears), 3)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(_plus(bears), 0)


func test_shambling_swarm() -> void:
	var e := _game()
	var swarm := Play.put(e, db, 0, BF, "Shambling Swarm")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	e.destroy_permanent(swarm)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq(int(wurm.counters.get("-1/-1", 0)), 3)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(int(wurm.counters.get("-1/-1", 0)), 0)


func test_false_orders() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var wall := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [bears], {bears: wall}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	e.priority.give(e.state, 0)
	_cast(e, "False Orders", [wall.object_id])
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([Play.life(e, 1), _have(e, 0, ["Grizzly Bears"])], [38, [1]], "it isn't blocked any more")


func test_cyclopean_tomb() -> void:
	var e := _game()
	var tomb := Play.put(e, db, 0, BF, "Cyclopean Tomb")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.UPKEEP)
	var land: GameObject = _all_of(e, BF, 1, "Forest")[0]
	_use(e, tomb, 0, [land.object_id])
	assert_eq([int(land.counters.get("mire", 0)), e.layers.has_subtype(e.state, land, "Swamp"), e.layers.has_subtype(e.state, land, "Forest")], [1, true, false])
	e.destroy_permanent(tomb)
	e.sba.check(e)
	Play.resolve(e)
	_my_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([int(land.counters.get("mire", 0)), e.layers.has_subtype(e.state, land, "Forest")], [0, true])


func test_mudslide() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Mudslide")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var angel := Play.put(e, db, 0, BF, "Serra Angel")
	_quiet(e)
	bears.tapped = true
	angel.tapped = true
	e.interactive_seats = [0]
	_my_turn(e, EngineEnums.Step.DRAW, _no())
	assert_eq([bears.tapped, angel.tapped], [true, false])
	_my_turn(e, EngineEnums.Step.DRAW, _yes())
	assert_eq([bears.tapped, _tapped(e)], [false, 2])


func test_atraxa() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Grizzly Bears", "Hill Giant", "Shock", "Divination", "Rod of Ruin", "Forest", "Island", "Glorious Anthem", "Ornithopter", "Craw Wurm", "Air Elemental"])
	_cast(e, "Atraxa, Grand Unifier")
	assert_eq([Play.hand(e, 0), _in(e, HAND, 0, ["Air Elemental"]), Play.count_in(e, LIBRARY, 0, "Air Elemental")], [6, [0], 1], "one of each: creature, instant, sorcery, enchantment, artifact, land")


func test_yshtola_rhul() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Y'shtola Rhul")
	Play.put(e, db, 0, BF, "Elvish Visionary")
	_quiet(e)
	e.interactive_seats = [0]
	var hand := Play.hand(e, 0)
	Play.to_step(e, EngineEnums.Step.END, _take(["Elvish Visionary"]))
	Play.resolve(e, _take(["Elvish Visionary"]))
	assert_eq([Play.hand(e, 0) - hand, e.state.end_steps_this_turn], [1, 1])
	_next_turn(e, EngineEnums.Step.UPKEEP, _take(["Elvish Visionary"]))
	assert_eq(Play.hand(e, 0) - hand, 2, "twice, not for ever")


func _all_on(e: RulesEngine, pid: int) -> Array:
	return Array(e.state.zones.get_zone(BF, 0).object_ids).map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool: return o.controller_id == pid)
