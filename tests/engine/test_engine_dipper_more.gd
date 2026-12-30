@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, second part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Equinox", "Throne of Eldraine", "Uba Mask", "Dance of Many", "Soulgorger Orgg", "Jaws, Relentless Predator", "Thieving Amalgam", "Rock Jockey", "Brutal Suppression",
	"Tezzeret, Betrayer of Flesh", "Lunar Hatchling", "Once Upon a Time", "Spinning Darkness", "Sanctum Lurker", "Marooned", "Serene Remembrance", "Elemental Resonance",
	"Lumbering Laundry", "Havengul Laboratory // Havengul Mystery", "Havengul Laboratory", "Karn, Living Legacy"]
const BODIES := [
	"Forest", "Island", "Stone Rain", "Divination", "Craw Wurm", "Hill Giant", "Sol Ring", "Ornithopter", "Ramosian Sergeant", "Staff of Domination", "Doom Blade",
	"Grizzly Bears", "Mountain", "Plains", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_dipper_more"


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


## Uses an ability something else gives it.
func _lent(e: RulesEngine, o: GameObject, words: String, targets: Array = []) -> void:
	for a in e.layers.abilities_for(e.state, o):
		if (a as Ability).is_activated() and str((a as Ability).text).contains(words):
			var r := Play.activate(e, 0, o, a, targets)
			assert_true(r.ok, r.error)
			Play.resolve(e)
			e.sba.check(e)
			return
	assert_true(false, "nothing with " + words)


func test_equinox() -> void:
	var e := _game()
	var land := Play.put(e, db, 0, BF, "Forest")
	_wear(e, "Equinox", land)
	_quiet(e)
	var other := Play.put(e, db, 0, BF, "Island")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_they_start(e, "Stone Rain", [other.object_id])
	e.priority.give(e.state, 0)
	_lent(e, land, "Counter target spell", [(e.state.stack as MagicStack).entries[0].stack_id])
	assert_eq([other.zone, _in(e, GRAVEYARD, 1, ["Stone Rain"])], [BF, [1]])


func test_equinox_harmless() -> void:
	var e := _game()
	var land := Play.put(e, db, 0, BF, "Forest")
	_wear(e, "Equinox", land)
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_they_start(e, "Divination", [])
	e.priority.give(e.state, 0)
	_lent(e, land, "Counter target spell", [(e.state.stack as MagicStack).entries[0].stack_id])
	assert_eq(Play.hand(e, 1), 3, "it doesn't destroy anything")


func test_throne_of_eldraine() -> void:
	var e := _game()
	var throne := Play.put(e, db, 0, BF, "Throne of Eldraine")
	_quiet(e)
	throne.chosen_color = "G"
	var before := _tapped(e)
	_use(e, throne, 0)
	assert_eq([Play.hand(e, 0), _tapped(e) - before], [2, 4], "three lands and itself")
	var greens := _all_on(e, 0).filter(func(o: GameObject) -> bool: return o.tapped and (o.definition as CardDefinition).name == "Forest").size()
	assert_eq(greens, 3)


func test_uba_mask() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Uba Mask")
	_quiet(e)
	_stack(e, 0, ["Craw Wurm", "Hill Giant"])
	_cast(e, "Divination")
	var out: Array = _exiled(e, 0)
	assert_eq([out.size(), Play.hand(e, 0), (out[0] as GameObject).face_down], [2, 0, false])
	assert_true(e.can_play_from_exile(0, _all_of(e, EXILE, 0, "Craw Wurm")[0]))
	assert_true(Play.cast(e, 0, _all_of(e, EXILE, 0, "Craw Wurm")[0]).ok)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Craw Wurm"]), [1])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_false(e.can_play_from_exile(0, _all_of(e, EXILE, 0, "Hill Giant")[0]), "only that turn")
	assert_eq([Play.hand(e, 1), _exiled(e, 1).size()], [0, 1])
	assert_true(e.can_play_from_exile(1, _exiled(e, 1)[0]) or e._is_land(_exiled(e, 1)[0]))


func test_dance_of_many() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_cast(e, "Dance of Many", [], {}, func(d: PlayerDecision) -> Variant: return wurm.object_id if d.candidates.has(wurm.object_id) else null)
	var twin := _token_of(e, 0)
	assert_eq([Play.tokens(e, 0), _pt(e, twin)], [1, [6, 4]])
	_dies(e, twin)
	assert_eq(_have(e, 0, ["Dance of Many"]), [0], "the token left")


func test_dance_of_many_gone() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_cast(e, "Dance of Many")
	assert_eq(Play.tokens(e, 0), 1)
	_dies(e, Play.on_battlefield(e, 0, "Dance of Many"))
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0)


func test_soulgorger_orgg() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Soulgorger Orgg")
	assert_eq(Play.life(e, 0), 1)
	_dies(e, Play.on_battlefield(e, 0, "Soulgorger Orgg"))
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 40)


func test_jaws() -> void:
	var e := _game()
	var jaws := Play.put(e, db, 0, BF, "Jaws, Relentless Predator")
	var rock := Play.put(e, db, 1, BF, "Sol Ring")
	var thopter := Play.put(e, db, 1, BF, "Ornithopter")
	_quiet(e)
	_dies(e, rock)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39)
	_dies(e, thopter)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39, "a creature")
	_hits(e, jaws)
	assert_eq([Play.life(e, 1), Play.tokens(e, 0)], [34, 5])


func test_thieving_amalgam() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Thieving Amalgam")
	_quiet(e)
	_stack(e, 1, ["Craw Wurm"])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	var stolen: Array = _creatures(e, 0).filter(func(o: GameObject) -> bool: return o.face_down)
	assert_eq([stolen.size(), (stolen[0] as GameObject).owner_id], [1, 1])
	_dies(e, stolen[0])
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [42, 38])


func test_rock_jockey() -> void:
	var e := _game()
	_quiet(e)
	var jockey := Play.put(e, db, 0, HAND, "Rock Jockey")
	var land := Play.put(e, db, 0, HAND, "Forest")
	assert_false(e._cast_forbidden(jockey))
	assert_true(Play.cast(e, 0, jockey).ok)
	Play.resolve(e)
	var play := GameAction.new()
	play.kind = GameAction.Kind.PLAY_LAND
	play.player_id = 0
	play.object_id = land.object_id
	assert_false(e.submit(play).ok, "cast this turn")


func test_rock_jockey_after_a_land() -> void:
	var e := _game()
	_quiet(e)
	var land := Play.put(e, db, 0, HAND, "Forest")
	var jockey := Play.put(e, db, 0, HAND, "Rock Jockey")
	var play := GameAction.new()
	play.kind = GameAction.Kind.PLAY_LAND
	play.player_id = 0
	play.object_id = land.object_id
	assert_true(e.submit(play).ok)
	assert_true(e._cast_forbidden(jockey))


func test_brutal_suppression() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Brutal Suppression")
	var rebel := Play.put(e, db, 0, BF, "Ramosian Sergeant")
	_quiet(e)
	rebel.summoned_this_turn = false
	var lands := _lands_of(e, 0)
	_use(e, rebel, 0)
	assert_eq(lands - _lands_of(e, 0), 1)


func test_tezzeret_first() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Tezzeret, Betrayer of Flesh")
	var rod := Play.put(e, db, 0, BF, "Staff of Domination")
	var other := Play.put(e, db, 0, BF, "Staff of Domination")
	_quiet(e)
	var before := _tapped(e)
	_use(e, rod, 4)
	assert_eq(_tapped(e) - before, 4, "three lands and the staff")
	before = _tapped(e)
	_use(e, other, 4)
	assert_eq(_tapped(e) - before, 6, "five lands and the staff")


func test_tezzeret_minus() -> void:
	var e := _game()
	var tez := _level(e, "Tezzeret, Betrayer of Flesh")
	var ring := Play.put(e, db, 0, BF, "Sol Ring")
	_quiet(e)
	_use(e, tez, 1, [ring.object_id])
	assert_eq([e.is_creature_now(ring), _pt(e, ring)], [true, [4, 4]])


func test_tezzeret_emblem() -> void:
	var e := _game()
	var tez := _level(e, "Tezzeret, Betrayer of Flesh")
	var ring := Play.put(e, db, 0, BF, "Sol Ring")
	_quiet(e)
	_use(e, tez, 2)
	_tap_for(e, ring)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 1)


func test_lunar_hatchling() -> void:
	var e := _game()
	var hatch := Play.put(e, db, 0, GRAVEYARD, "Lunar Hatchling")
	for i in 5:
		Play.put(e, db, 0, GRAVEYARD, "Divination")
	_quiet(e)
	var lands := _lands_of(e, 0)
	var r := Play.cast(e, 0, hatch, [], {"mode": "escape"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Lunar Hatchling"]), lands - _lands_of(e, 0), _in(e, EXILE, 0, ["Divination"])], [[1], 1, [5]])


func test_once_upon_a_time() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Divination", "Craw Wurm", "Divination", "Divination", "Divination"])
	var card := Play.put(e, db, 0, HAND, "Once Upon a Time")
	var free: Array = e.kw.affordable_options(0, card).filter(func(o: Dictionary) -> bool: return str((o.extra as Dictionary).get("mode", "")) != "")
	assert_eq(free.size(), 1)
	var before := _tapped(e)
	assert_true(Play.cast(e, 0, card, [], (free[0] as Dictionary).extra).ok)
	Play.resolve(e)
	assert_eq([_tapped(e) - before, _in(e, HAND, 0, ["Craw Wurm"])], [0, [1]])
	var again := Play.put(e, db, 0, HAND, "Once Upon a Time")
	assert_eq(e.kw.affordable_options(0, again).filter(func(o: Dictionary) -> bool: return str((o.extra as Dictionary).get("mode", "")) != "").size(), 0)


func test_spinning_darkness() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Hill Giant")
	for n in ["Doom Blade", "Divination", "Doom Blade", "Doom Blade", "Doom Blade"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	_quiet(e)
	var top: Array = e.state.zones.get_zone(GRAVEYARD, 0).object_ids.duplicate()
	var card := Play.put(e, db, 0, HAND, "Spinning Darkness")
	var free: Array = e.kw.affordable_options(0, card).filter(func(o: Dictionary) -> bool: return str((o.extra as Dictionary).get("mode", "")) != "")
	assert_eq(free.size(), 1)
	var before := _tapped(e)
	assert_true(Play.cast(e, 0, card, [wurm.object_id], (free[0] as Dictionary).extra).ok)
	Play.resolve(e)
	var left: Array = e.state.zones.get_zone(GRAVEYARD, 0).object_ids
	assert_eq([_tapped(e) - before, Play.life(e, 0), _in(e, EXILE, 0, ["Doom Blade"]), _in(e, GRAVEYARD, 0, ["Doom Blade", "Divination"]), left.has(top[4])], [0, 43, [3], [1, 1], true])


func test_sanctum_lurker() -> void:
	var e := _game()
	var tez := _level(e, "Tezzeret, Betrayer of Flesh", 6)
	Play.put(e, db, 0, BF, "Sanctum Lurker")
	_quiet(e)
	tez.counters["loyalty"] = 0
	e.sba.check(e)
	assert_eq(tez.zone, BF)
	_lent(e, tez, "deals 1 damage to each opponent")
	assert_eq([int(tez.counters.get("loyalty", 0)), Play.life(e, 0), Play.life(e, 1)], [2, 41, 39])


func test_marooned() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_cast(e, "Marooned", [wurm.object_id])
	assert_true(wurm.tapped)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(wurm.tapped, "it stays tapped")


func test_serene_remembrance() -> void:
	var e := _game()
	var ids: Array = ["Craw Wurm", "Hill Giant"].map(func(n: String) -> int: return Play.put(e, db, 1, GRAVEYARD, n).object_id)
	_quiet(e)
	_cast(e, "Serene Remembrance", ids)
	assert_eq([_in(e, GRAVEYARD, 1, ["Craw Wurm", "Hill Giant"]), _in(e, LIBRARY, 1, ["Craw Wurm", "Hill Giant"]), _in(e, LIBRARY, 0, ["Serene Remembrance"])], [[0, 0], [1, 1], [1]])


func test_elemental_resonance() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	_wear(e, "Elemental Resonance", wurm)
	_quiet(e)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	assert_eq(_pool(e), [0, 0, 0, 0, 2, 4])


func test_lumbering_laundry() -> void:
	var e := _game()
	var golem := Play.put(e, db, 0, BF, "Lumbering Laundry")
	_quiet(e)
	_stack(e, 1, ["Craw Wurm"])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.priority.give(e.state, 0)
	_use(e, golem, 0)
	assert_eq(RulesEngine.RuleWords.standing(e.state, "peek").size(), 1)


func test_havengul() -> void:
	var e := _game()
	var lab := Play.put(e, db, 0, BF, "Havengul Laboratory // Havengul Mystery")
	var dead := Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	KeywordActions.transform(e, lab)
	e.process_zone_events()
	Play.resolve(e, _take(["Craw Wurm"]))
	assert_eq([_have(e, 0, ["Craw Wurm"]), dead.zone], [[1], GRAVEYARD], "back from the graveyard")
	assert_true(lab.definition.name.contains("Mystery"))
	_dies(e, Play.on_battlefield(e, 0, "Craw Wurm"))
	Play.resolve(e)
	assert_true(lab.definition.name.begins_with("Havengul Laboratory"))


func test_karn_emblem_on_the_table() -> void:
	var e := _game()
	var karn := _level(e, "Karn, Living Legacy")
	Play.put(e, db, 0, BF, "Ornithopter")
	_quiet(e)
	_use(e, karn, 2)
	var session := GameSession.new()
	session.match_start = GameSession.MatchStart.MAIN_GAME
	session.engine = e
	session.db = db
	session.you_seat = 0
	e.interactive_seats = [0]
	session.rebuild_view()
	var chips: Array = session.view.you["command"]
	assert_eq([chips.size(), chips[0].get("emblem"), chips[0].get("playable"), str(chips[0].get("name")).begins_with("Emblem")], [1, true, true, true])
	var menu: Array = session.card_menu(int(str(chips[0]["id"])))
	assert_eq([menu.size(), bool((menu[0] as Dictionary).get("disabled", false))], [1, false])
	session.run_card_entry(int(str(chips[0]["id"])), menu[0])
	for i in 4:
		var ask: Dictionary = session.target_prompt
		if ask.is_empty():
			break
		session.choose_target(FACE)
	assert_eq(Play.life(e, 1), 39)
	assert_eq((session.view.rival["command"] as Array).size(), 0)
