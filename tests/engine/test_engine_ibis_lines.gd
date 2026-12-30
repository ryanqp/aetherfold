@tool
extends McpTestSuite
## The rules of IbisWords and IbisEffects on real cards, first part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Celestial Convergence", "Equipoise", "Winter, Cynical Opportunist", "Keen Duelist", "Parker Luck", "Triple Triad", "Elkin Lair", "Fraying Line", "The Weaver King",
	"Krenko's Buzzcrusher", "Nihiloor", "Spikeshell Harrier", "Scholarship Sponsor", "Feather, the Redeemed", "Swindler's Scheme", "Search the City", "Expert-Level Safe",
	"Gauntlets of Chaos", "Sorrow's Path", "Vesuvan Shapeshifter", "Shifty Doppelganger", "Master of the Wild Hunt", "Thorin, Mountain-king", "Rite of Ruin", "Pox",
	"Over the Top", "Bend or Break", "Boneyard Parley", "Manifold Insights", "Rally the Horde", "Pain's Reward", "Illicit Auction", "Mages' Contest"]
const BODIES := [
	"Forest", "Craw Wurm", "Grizzly Bears", "Hill Giant", "Shock", "Divination", "Rod of Ruin", "Serra Angel", "Temple Garden", "Island", "Giant Growth", "Think Twice",
	"Holy Strength", "Bonesplitter", "Artifacts", "Swamp", "Mountain", "Plains"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_ibis_lines"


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


func _damage_from(e: RulesEngine, source: GameObject, to: GameObject, n: int) -> void:
	e.damage_object(source, to, n)
	e.sba.check(e)


func test_celestial_convergence() -> void:
	for lives in [[40, 30], [20, 30], [30, 30]]:
		var e := _game()
		var sky := Play.put(e, db, 0, BF, "Celestial Convergence")
		_quiet(e)
		assert_eq(int(sky.counters.get("omen", 0)), 7)
		sky.counters["omen"] = 2
		_my_turn(e, EngineEnums.Step.DRAW)
		assert_eq([int(sky.counters["omen"]), Array(e.state.winners), _me(e).lost], [1, [], false], "one counter left")
		_me(e).life = int(lives[0])
		_them(e).life = int(lives[1])
		_my_turn(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		assert_eq([_me(e).lost, _them(e).lost], [[false, true], [true, false], [true, true]][[[40, 30], [20, 30], [30, 30]].find(lives)], str(lives))


func test_equipoise() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Equipoise")
	Play.lands(e, db, 1, "Forest", 2)
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.DRAW)
	var out := e.state.objects.values().filter(func(o: GameObject) -> bool: return o.phased_out and o.controller_id == 1)
	assert_eq([out.filter(func(o: GameObject) -> bool: return e._is_land(o)).size(), wurm.phased_out, bears.phased_out], [2, true, false], "two lands and the better creature")


func test_winter() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Winter, Cynical Opportunist")
	for n in ["Craw Wurm", "Shock", "Divination", "Rod of Ruin", "Grizzly Bears"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	var back := Play.on_battlefield(e, 0, "Craw Wurm")
	assert_true(back != null, "the best permanent card came back")
	assert_eq([int(back.counters.get("finality", 0)) if back != null else -1, _exiled(e, 0).size(), _in(e, GRAVEYARD, 0, ["Grizzly Bears"])], [1, 3, [1]])


func test_winter_by_hand() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Winter, Cynical Opportunist")
	for n in ["Craw Wurm", "Shock", "Divination"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_exiled(e, 0).size(), _have(e, 0, ["Craw Wurm"])], [0, [0]], "three card types aren't four")


func test_keen_duelist() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Keen Duelist")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	_stack(e, 0, ["Craw Wurm"])
	_stack(e, 1, ["Grizzly Bears"])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1), _in(e, HAND, 0, ["Craw Wurm"]), _in(e, HAND, 1, ["Grizzly Bears"])], [38, 34, [1], [1]])


func test_parker_luck() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Parker Luck")
	_quiet(e)
	_stack(e, 0, ["Craw Wurm"])
	_stack(e, 1, ["Grizzly Bears"])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1), _in(e, HAND, 0, ["Craw Wurm"]), _in(e, HAND, 1, ["Grizzly Bears"])], [38, 34, [1], [1]])


func test_triple_triad() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Triple Triad")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	_stack(e, 0, ["Craw Wurm"])
	_stack(e, 1, ["Grizzly Bears"])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	for n in ["Craw Wurm", "Grizzly Bears"]:
		var r := Play.cast(e, 0, _all_of(e, EXILE, 0 if n == "Craw Wurm" else 1, n)[0], [], {})
		assert_true(r.ok, n + r.error)
		Play.resolve(e)
	assert_eq([_have(e, 0, ["Craw Wurm", "Grizzly Bears"]), _tapped(e)], [[1, 1], 0])


func test_triple_triad_dearer() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Triple Triad")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	_stack(e, 0, ["Grizzly Bears"])
	_stack(e, 1, ["Craw Wurm"])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_false(Play.cast(e, 0, _all_of(e, EXILE, 1, "Craw Wurm")[0], [], {}).ok, "theirs costs more than yours")


func test_elkin_lair() -> void:
	for plays in [true, false]:
		var e := _game()
		Play.put(e, db, 0, BF, "Elkin Lair")
		_quiet(e)
		_next_turn(e, EngineEnums.Step.DRAW)
		Play.put(e, db, 0, HAND, "Grizzly Bears")
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		assert_eq(_in(e, EXILE, 0, ["Grizzly Bears"]), [1])
		if plays:
			var r := Play.cast(e, 0, _all_of(e, EXILE, 0, "Grizzly Bears")[0], [], {})
			assert_true(r.ok, r.error)
			Play.resolve(e)
		Play.to_step(e, EngineEnums.Step.END)
		Play.resolve(e)
		assert_eq([_have(e, 0, ["Grizzly Bears"]), _in(e, GRAVEYARD, 0, ["Grizzly Bears"])], [[1], [0]] if plays else [[0], [1]])


func test_fraying_line() -> void:
	for pays in [true, false]:
		var e := _game()
		var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
		Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		_cast(e, "Fraying Line")
		assert_eq(int(bears.counters.get("rope", 0)), 1)
		e.interactive_seats = [0, 1]
		_next_turn(e, EngineEnums.Step.DRAW, func(d: PlayerDecision) -> Variant: return pays if d.kind == &"OPTIONAL_YES_NO" else null)
		if pays:
			assert_eq([_have(e, 1, ["Hill Giant"]), _have(e, 0, ["Fraying Line"]), int(Play.on_battlefield(e, 1, "Hill Giant").counters.get("rope", 0))], [[1], [1], 1])
		else:
			assert_eq([_have(e, 1, ["Hill Giant"]), _have(e, 0, ["Fraying Line", "Grizzly Bears"]), int(bears.counters.get("rope", 0)), _in(e, EXILE, 1, ["Hill Giant"])], [[0], [0, 1], 0, [1]])


func test_the_weaver_king() -> void:
	var e := _game()
	var king := Play.put(e, db, 0, BF, "The Weaver King")
	Play.put(e, db, 1, GRAVEYARD, "Serra Angel")
	_quiet(e)
	_stack(e, 1, ["Shock", "Craw Wurm", "Forest"])
	_hits(e, king)
	assert_eq([_have(e, 0, ["Craw Wurm", "Serra Angel"]), _in(e, GRAVEYARD, 1, ["Shock", "Serra Angel"])], [[1, 0], [1, 1]], "only what was milled this turn")


func test_krenkos_buzzcrusher() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Temple Garden")
	_quiet(e)
	var before := _lands_of(e, 1)
	_cast(e, "Krenko's Buzzcrusher")
	assert_eq([_have(e, 1, ["Temple Garden"]), _lands_of(e, 1) - before, _all_of(e, BF, 1, "Island").filter(func(o: GameObject) -> bool: return o.tapped).size()], [[0], 0, 1])


func test_nihiloor() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Nihiloor")
	assert_eq([wurm.tapped, giant.controller_id], [true, 0])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_hits(e, giant)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [42, 35], "an attack with their own creature")
	_dies(e, Play.on_battlefield(e, 0, "Nihiloor"))
	assert_eq(giant.controller_id, 1)


func test_spikeshell_harrier() -> void:
	for mine in [1, 3]:
		var e := _game()
		var giant := Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		_them(e).speed = 3
		_me(e).speed = mine
		_cast(e, "Spikeshell Harrier")
		assert_eq([_in(e, HAND, 1, ["Hill Giant"]), _them(e).speed], [[1], 2 if mine == 1 else 3], str(giant.object_id > 0))


func test_scholarship_sponsor() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Forest", 3)
	_quiet(e)
	_cast(e, "Scholarship Sponsor")
	assert_eq([_lands_of(e, 0), _lands_of(e, 1), _all_of(e, BF, 1, "Island").filter(func(o: GameObject) -> bool: return o.tapped).size()], [23, 23, 3])


func test_feather() -> void:
	var e := _game()
	var angel := Play.put(e, db, 0, BF, "Feather, the Redeemed")
	_quiet(e)
	_cast(e, "Giant Growth", [angel.object_id])
	assert_eq([_pt(e, angel), _in(e, EXILE, 0, ["Giant Growth"])], [[6, 7], [1]])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_in(e, HAND, 0, ["Giant Growth"]), [1])


func test_swindlers_scheme() -> void:
	for top in ["Think Twice", "Grizzly Bears"]:
		var e := _game()
		Play.put(e, db, 0, BF, "Swindler's Scheme")
		_quiet(e)
		_stack(e, 0, [top])
		_they_cast(e, "Think Twice")
		if top == "Think Twice":
			assert_eq([Play.hand(e, 1), _in(e, GRAVEYARD, 1, ["Think Twice"]), _in(e, GRAVEYARD, 0, ["Think Twice"])], [1, [1], [1]], "theirs is countered, yours is cast")
		else:
			assert_eq([Play.hand(e, 1), _in(e, LIBRARY, 0, ["Grizzly Bears"])], [1, [1]], "no type in common")


func test_search_the_city() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Shock", "Grizzly Bears", "Grizzly Bears", "Grizzly Bears", "Grizzly Bears"])
	_cast(e, "Search the City")
	assert_eq(_in(e, EXILE, 0, ["Shock", "Grizzly Bears"]), [1, 4])
	_cast(e, "Shock", [FACE])
	assert_eq([_in(e, HAND, 0, ["Shock"]), _have(e, 0, ["Search the City"])], [[1], [1]])
	for _i in 4:
		_me(e).draws_this_turn = 0
		for l in _all_on(e, 0):
			(l as GameObject).tapped = false
		_cast(e, "Grizzly Bears")
	assert_eq([_in(e, HAND, 0, ["Grizzly Bears"]), _have(e, 0, ["Search the City"]), e.state.extra_turns.size()], [[4], [0], 1])


func test_expert_level_safe() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Grizzly Bears", "Hill Giant", "Craw Wurm"])
	_cast(e, "Expert-Level Safe")
	var safe := Play.on_battlefield(e, 0, "Expert-Level Safe")
	assert_eq(_exiled(e, 0).size(), 2)
	e.interactive_seats = [0, 1]
	_use(e, safe, 0, [FACE], {}, func(d: PlayerDecision) -> Variant: return 1 if d.player_id == 0 else 3)
	assert_eq([_exiled(e, 0).size(), _have(e, 0, ["Expert-Level Safe"])], [3, [1]])
	safe.tapped = false
	_use(e, safe, 0, [FACE], {}, func(_d: PlayerDecision) -> Variant: return 2)
	assert_eq([_exiled(e, 0).size(), _have(e, 0, ["Expert-Level Safe"]), _in(e, HAND, 0, ["Grizzly Bears", "Hill Giant", "Craw Wurm"])], [0, [0], [1, 1, 1]])


func test_gauntlets_of_chaos() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_wear(e, "Holy Strength", bears)
	_wear(e, "Holy Strength", wurm, 1)
	var gloves := Play.put(e, db, 0, BF, "Gauntlets of Chaos")
	_quiet(e)
	_use(e, gloves, 0, [bears.object_id, wurm.object_id])
	assert_eq([bears.controller_id, wurm.controller_id, _in(e, GRAVEYARD, 0, ["Holy Strength"]), _in(e, GRAVEYARD, 1, ["Holy Strength"])], [1, 0, [1], [1]])


func test_sorrows_path() -> void:
	var e := _game()
	var path := Play.put(e, db, 0, BF, "Sorrow's Path")
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var one := Play.put(e, db, 1, BF, "Grizzly Bears")
	var two := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	assert_eq(Play.combat(e, [wurm, giant], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_true(_block(e, {wurm: one, giant: two}), "blocks")
	e.priority.give(e.state, 0)
	_use(e, path, 0, [one.object_id, two.object_id])
	var cs := e.state.combat as CombatState
	assert_eq([Array(cs.blockers[wurm.object_id]), Array(cs.blockers[giant.object_id])], [[two.object_id], [one.object_id]])
	assert_eq([Play.life(e, 0), wurm.damage_marked, giant.damage_marked], [38, 2, 2])


func test_vesuvan_shapeshifter() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Vesuvan Shapeshifter", [], {}, _take(["Craw Wurm"]))
	var it: GameObject = _creatures(e, 0)[0]
	assert_eq([_pt(e, it), Query.called(it)], [[6, 4], "Craw Wurm"])
	Play.put(e, db, 1, BF, "Serra Angel")
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, _take())
	assert_eq([it.face_down, _pt(e, it)], [true, [2, 2]])
	printerr("SEE ", e.state.mode, " ", e.state.step, " ", e.state.awaiting, " ", it.marks, " ", it.definition.name, " ", (e.state.stack as MagicStack).entries.size(), " ", e.kw.can_turn_up(it), " tapped ", _tapped(e))
	_act(e, it, "turn_up", _take(["Serra Angel"]))
	assert_eq([it.face_down, _pt(e, it), e.has_keyword(it, "Flying")], [false, [4, 4], true])


func test_shifty_doppelganger() -> void:
	var e := _game()
	var it := Play.put(e, db, 0, BF, "Shifty Doppelganger")
	Play.put(e, db, 0, HAND, "Craw Wurm")
	_quiet(e)
	_use(e, it, 0)
	var wurm := Play.on_battlefield(e, 0, "Craw Wurm")
	assert_eq([wurm != null and e.has_keyword(wurm, "Haste"), _in(e, EXILE, 0, ["Shifty Doppelganger"])], [true, [1]])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Craw Wurm", "Shifty Doppelganger"]), _in(e, GRAVEYARD, 0, ["Craw Wurm"])], [[0, 1], [1]])


func test_master_of_the_wild_hunt() -> void:
	var e := _game()
	var master := Play.put(e, db, 0, BF, "Master of the Wild Hunt")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.tokens(e, 0), 2)
	_use(e, master, 0, [giant.object_id])
	assert_eq([_have(e, 1, ["Hill Giant"]), Play.tokens(e, 0)], [[0], 1], "four damage to the Giant, three back")


func test_thorin() -> void:
	var e := _game()
	var axe := Play.put(e, db, 0, BF, "Bonesplitter")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Thorin, Mountain-king", [], {}, _take(["Bonesplitter", "Hill Giant", "Grizzly Bears"]))
	assert_eq([axe.attached_to == bears.object_id, _have(e, 1, ["Hill Giant"])], [true, [0]])


func test_rite_of_ruin() -> void:
	var e := _game()
	for n in ["Bonesplitter", "Grizzly Bears", "Hill Giant", "Craw Wurm"]:
		Play.put(e, db, 0, BF, n)
	Play.put(e, db, 1, BF, "Rod of Ruin")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Rite of Ruin", [], {}, func(d: PlayerDecision) -> Variant:
		return _say(["Creatures", "Artifacts", "Bonesplitter", "Grizzly Bears", "Forest", "Island", "Swamp"]).call(d))
	assert_eq([_have(e, 0, ["Bonesplitter", "Grizzly Bears", "Hill Giant", "Craw Wurm"]), _lands_of(e, 0), _lands_of(e, 1), _have(e, 1, ["Rod of Ruin"])], [[0, 0, 1, 1], 17, 17, [0]], "one creature, two artifacts, three lands")


func test_pox() -> void:
	var e := _game()
	for n in ["Grizzly Bears", "Hill Giant", "Craw Wurm", "Serra Angel"]:
		Play.put(e, db, 0, BF, n)
	for _i in 4:
		Play.put(e, db, 0, HAND, "Shock")
	_quiet(e)
	_cast(e, "Pox")
	assert_eq([Play.life(e, 0), Play.life(e, 1), Play.hand(e, 0), _creatures(e, 0).size(), _lands_of(e, 0), _lands_of(e, 1)], [26, 26, 2, 2, 13, 13])


func test_over_the_top() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Rod of Ruin")
	_quiet(e)
	_stack(e, 0, ["Craw Wurm", "Shock", "Serra Angel"])
	_cast(e, "Over the Top")
	assert_eq([_have(e, 0, ["Craw Wurm", "Serra Angel"]), _in(e, GRAVEYARD, 0, ["Shock"])], [[1, 0], [1]])


func test_bend_or_break() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Bend or Break")
	assert_eq([_lands_of(e, 0), _tapped(e), _lands_of(e, 1), _all_on(e, 1).filter(func(o: GameObject) -> bool: return o.tapped).size()], [10, 10, 10, 10])


func test_boneyard_parley() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	var angel := Play.put(e, db, 1, GRAVEYARD, "Serra Angel")
	var bears := Play.put(e, db, 1, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Boneyard Parley", [wurm.object_id, angel.object_id, bears.object_id])
	assert_eq([_creatures(e, 0).size(), _in(e, GRAVEYARD, 0, ["Craw Wurm"])[0] + _in(e, GRAVEYARD, 1, ["Serra Angel", "Grizzly Bears"])[0], _exiled(e, 0).size() + _exiled(e, 1).size()], [2, 1, 0])


func test_manifold_insights() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Craw Wurm", "Shock", "Serra Angel"])
	_cast(e, "Manifold Insights")
	assert_eq([Play.hand(e, 0), _in(e, HAND, 0, ["Shock"]), _in(e, LIBRARY, 0, ["Craw Wurm", "Serra Angel"])], [1, [1], [1, 1]], "they give you the worst one")


func test_rally_the_horde() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Forest", "Shock", "Shock", "Shock", "Shock", "Forest", "Shock"])
	_cast(e, "Rally the Horde")
	assert_eq([Play.tokens(e, 0), _in(e, EXILE, 0, ["Shock", "Forest"])], [4, [4, 2]])


func test_pains_reward() -> void:
	var e := _game()
	_quiet(e)
	e.interactive_seats = [0, 1]
	_cast(e, "Pain's Reward", [], {}, func(d: PlayerDecision) -> Variant:
		if d.player_id == 1:
			return 5
		return 3 if d.candidates.has(3) or str(d.candidates).contains("3") and not str(d.candidates).contains("-1") else -1)
	assert_eq([Play.life(e, 0), Play.life(e, 1), Play.hand(e, 0), Play.hand(e, 1)], [40, 35, 0, 4])


func test_illicit_auction() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Illicit Auction", [giant.object_id])
	assert_eq([giant.controller_id, Play.life(e, 0), Play.life(e, 1)], [0, 34, 40], "both go as far as 6")


func test_mages_contest() -> void:
	for life in [5, 40]:
		var e := _game()
		_quiet(e)
		_them(e).life = life
		var id := _they_start(e, "Think Twice")
		_cast(e, "Mages' Contest", [id])
		if life == 5:
			assert_eq([Play.life(e, 0), Play.life(e, 1), Play.hand(e, 1)], [39, 5, 0])
		else:
			assert_eq([Play.life(e, 0), Play.life(e, 1), Play.hand(e, 1)], [40, 34, 1])
