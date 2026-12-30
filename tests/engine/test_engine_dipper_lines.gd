@tool
extends McpTestSuite
## The rules of DipperEffects on real cards, first part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Asmodeus the Archfiend", "Glamdring, Foe-hammer // Gleam of Death", "Animist's Awakening", "Dragonfire Blade", "Canal Courier", "Flash Foliage",
	"Journey to the Lost City", "Quarum Trench Gnomes", "Agent Maria Hill", "Gift of Doom", "Jötun Grunt", "Soul Strings", "Change of Plans", "Grimoire Thief",
	"Day of the Moon", "Fade Away", "Price of Betrayal", "Spoils of War", "Bumi, King of Three Trials", "Fasting", "Selfless Squire", "Verdeloth the Ancient",
	"Emblazoned Golem", "Thieving Skydiver", "Karn, Living Legacy"]
const BODIES := [
	"Think Twice", "Forest", "Divination", "Craw Wurm", "Island", "Ornithopter", "Hill Giant", "Plains", "Crossover Collaboration", "Containment Breach", "Grizzly Bears",
	"Mountain", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_dipper_lines"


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


func test_asmodeus() -> void:
	var e := _game()
	var devil := Play.put(e, db, 0, BF, "Asmodeus the Archfiend")
	_quiet(e)
	_use(e, devil, 0)
	assert_eq([_exiled(e, 0).size(), Play.hand(e, 0), (_exiled(e, 0)[0] as GameObject).face_down], [7, 0, true])
	_use(e, devil, 1)
	assert_eq([_exiled(e, 0).size(), Play.hand(e, 0), Play.life(e, 0), Play.life(e, 1)], [0, 7, 33, 40])


func test_glamdring() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Think Twice", "Forest", "Divination", "Forest", "Craw Wurm", "Forest", "Think Twice"])
	_cast(e, "Glamdring, Foe-hammer // Gleam of Death", [], {"mode": "adventure"})
	assert_eq([_in(e, HAND, 0, ["Think Twice", "Divination"]), _in(e, GRAVEYARD, 0, ["Craw Wurm", "Forest", "Think Twice"])], [[1, 1], [1, 3, 0]])


func test_glamdring_worn() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	var sword := Play.put(e, db, 0, BF, "Glamdring, Foe-hammer // Gleam of Death")
	_quiet(e)
	_use(e, sword, 0, [wurm.object_id])
	var before := _tapped(e)
	_cast(e, "Divination")
	assert_eq([sword.attached_to, _tapped(e) - before], [wurm.object_id, 1])


func test_animists_awakening() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Forest", "Craw Wurm", "Island"])
	var lands := _lands_of(e, 0)
	_cast(e, "Animist's Awakening", [], {"x": 3})
	var fresh := _all_on(e, 0).filter(func(o: GameObject) -> bool: return bool(o.marks.has("put_by")))
	assert_eq([_lands_of(e, 0) - lands, fresh.all(func(o: GameObject) -> bool: return o.tapped)], [2, true])


func test_animists_awakening_mastery() -> void:
	var e := _game()
	for n in ["Divination", "Think Twice"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	_quiet(e)
	_stack(e, 0, ["Forest", "Craw Wurm", "Island"])
	var lands := _lands_of(e, 0)
	var tapped := _tapped(e)
	_cast(e, "Animist's Awakening", [], {"x": 3})
	assert_eq([_lands_of(e, 0) - lands, _tapped(e) - tapped], [2, 4], "only the four that paid for it are tapped")


func test_dragonfire_blade() -> void:
	var e := _game()
	var blade := Play.put(e, db, 0, BF, "Dragonfire Blade")
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	var golem := Play.put(e, db, 0, BF, "Ornithopter")
	_quiet(e)
	var before := _tapped(e)
	_use(e, blade, 0, [wurm.object_id])
	assert_eq([_tapped(e) - before, _pt(e, wurm)], [3, [8, 6]])
	before = _tapped(e)
	_use(e, blade, 0, [golem.object_id])
	assert_eq([_tapped(e) - before, _pt(e, golem), _pt(e, wurm)], [4, [2, 4], [6, 4]])


func test_canal_courier() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Canal Courier")
	var man := Play.on_battlefield(e, 0, "Canal Courier")
	man.summoned_this_turn = false
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	wurm.summoned_this_turn = false
	assert_eq(e.state.monarch_id, 0)
	assert_eq(Play.combat(e, [man, wurm], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_false(e.has_keyword(man, "Unblockable"), "both attack the same player")


func test_flash_foliage() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [wurm], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	e.priority.give(e.state, 0)
	var hand := Play.hand(e, 0)
	_cast(e, "Flash Foliage", [wurm.object_id])
	var cs := e.state.combat as CombatState
	assert_eq([Play.tokens(e, 0), (cs.blockers.get(wurm.object_id, []) as Array).size(), Play.hand(e, 0) - hand], [1, 1, 1])
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([Play.life(e, 0), Play.tokens(e, 0)], [40, 0])


func _journey(low: int, high: int) -> RulesEngine:
	for n in 60:
		var e := _game()
		Play.put(e, db, 0, BF, "Journey to the Lost City")
		_quiet(e)
		_stack(e, 0, ["Craw Wurm", "Forest", "Hill Giant", "Divination"])
		e.state.rng.setup(n * 977 + 3)
		_my_turn(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		var wolf := Play.tokens(e, 0) == 1
		var left := Play.on_battlefield(e, 0, "Journey to the Lost City") != null
		var kind := 1 if left and not wolf else (15 if wolf else 20)
		if kind >= low and kind <= high:
			return e
	return null


func test_journey_land() -> void:
	var e := _journey(1, 9)
	assert_eq([_exiled(e, 0).size(), _in(e, EXILE, 0, ["Forest"]), _in(e, EXILE, 0, ["Craw Wurm", "Hill Giant", "Divination"])], [3, [0], [1, 1, 1]])


func test_journey_wolf() -> void:
	var e := _journey(10, 19)
	assert_eq([_exiled(e, 0).size(), _plus(_token_of(e, 0)), _pt(e, _token_of(e, 0))], [4, 2, [4, 4]])


func test_journey_city() -> void:
	var e := _journey(20, 20)
	assert_eq([_have(e, 0, ["Craw Wurm", "Hill Giant", "Journey to the Lost City"]), _in(e, EXILE, 0, ["Divination", "Forest"]), _in(e, GRAVEYARD, 0, ["Journey to the Lost City"])],
		[[1, 1, 0], [1, 0], [1]])


func test_quarum_trench_gnomes() -> void:
	var e := _game()
	var gnome := Play.put(e, db, 0, BF, "Quarum Trench Gnomes")
	var plains := Play.put(e, db, 1, BF, "Plains")
	_quiet(e)
	_use(e, gnome, 0, [plains.object_id])
	e.priority.give(e.state, 1)
	var act := GameAction.new()
	act.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	act.player_id = 1
	act.object_id = plains.object_id
	var r := e.submit(act)
	assert_true(r.ok, r.error)
	assert_eq([e.mana.pool(1).w, e.mana.pool(1).colorless], [0, 1])


func test_maria_hill() -> void:
	var e := _game()
	var hill := Play.put(e, db, 0, BF, "Agent Maria Hill")
	_quiet(e)
	Play.put(e, db, 0, BF, "Craw Wurm")
	var card := Play.put(e, db, 0, HAND, "Crossover Collaboration")
	var plan := e.kw.plan(0, card, {"teamwork": true})
	assert_true(bool(plan.ok), str(plan.error))
	var hand := Play.hand(e, 0)
	var tapped_her: bool = (plan.get("team_ids", []) as Array).has(hill.object_id)
	var r := Play.cast(e, 0, card, [], {"teamwork": true})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	if tapped_her:
		assert_eq([_plus(hill), hill.tapped], [1, true])
	else:
		assert_eq(_plus(hill), 0)
	assert_true(hand > 0)


func test_gift_of_doom() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	var gift := _face_down(e, "Gift of Doom", "morph")
	_act(e, gift, "turn_up")
	assert_eq([gift.face_down, gift.attached_to, _have(e, 0, ["Hill Giant", "Craw Wurm"])], [false, wurm.object_id, [0, 1]])
	assert_eq([e.has_keyword(wurm, "Indestructible"), e.has_keyword(wurm, "Deathtouch")], [true, true])


func test_gift_of_doom_alone() -> void:
	var e := _game()
	_quiet(e)
	var gift := _face_down(e, "Gift of Doom", "morph")
	assert_false(e.kw.special_actions(0).any(func(a: GameAction) -> bool: return a.object_id == gift.object_id and str(a.extra.get("special", "")) == "turn_up"), "it can't pay for itself")


func test_jotun_grunt() -> void:
	var e := _game()
	var grunt := Play.put(e, db, 0, BF, "Jötun Grunt")
	for n in ["Craw Wurm", "Hill Giant", "Divination"]:
		Play.put(e, db, 1, GRAVEYARD, n)
	_quiet(e)
	_my_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.on_battlefield(e, 0, "Jötun Grunt") != null, int(grunt.counters.get("age", 0)), e.state.zones.get_zone(GRAVEYARD, 1).object_ids.size()], [true, 1, 1])
	_my_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.on_battlefield(e, 0, "Jötun Grunt") == null, e.state.zones.get_zone(GRAVEYARD, 1).object_ids.size()], [true, 1], "two payments, one card")


func test_soul_strings() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	var b := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0, 1]
	_cast(e, "Soul Strings", [a.object_id, b.object_id], {"x": 2}, _no())
	assert_eq(_in(e, HAND, 0, ["Craw Wurm", "Hill Giant"]), [1, 1])


func test_soul_strings_paid() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	var b := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0, 1]
	var before := _tapped(e)
	_cast(e, "Soul Strings", [a.object_id, b.object_id], {"x": 2}, _yes())
	assert_eq([_in(e, HAND, 0, ["Craw Wurm", "Hill Giant"]), _tapped(e) - before], [[0, 0], 5], "three for the spell and two to stop it")


func test_change_of_plans() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_stack(e, 0, ["Divination", "Think Twice"])
	e.interactive_seats = [0]
	var once := {"done": false}
	var wurm_only := func(d: PlayerDecision) -> Variant:
		if not d.candidates.has(wurm.object_id):
			return false if once["done"] else null
		once["done"] = true
		return wurm.object_id
	_cast(e, "Change of Plans", [wurm.object_id, giant.object_id], {"x": 2}, wurm_only)
	assert_eq([_plus(wurm) + _plus(giant), wurm.phased_out, giant.phased_out], [2, true, false])


func test_grimoire_thief() -> void:
	var e := _game()
	var thief := Play.put(e, db, 0, BF, "Grimoire Thief")
	_quiet(e)
	_stack(e, 1, ["Think Twice", "Forest", "Craw Wurm"])
	thief.summoned_this_turn = false
	_hits(e, thief)
	assert_eq([_exiled(e, 1).size(), _exiled(e, 1).all(func(o: GameObject) -> bool: return o.face_down)], [3, true])
	var id := _they_start(e, "Think Twice", [])
	e.priority.give(e.state, 0)
	_use(e, thief, 0)
	assert_eq([_in(e, GRAVEYARD, 1, ["Think Twice"]), Play.hand(e, 1), _exiled(e, 1).any(func(o: GameObject) -> bool: return o.face_down), id > 0], [[1], 0, false, true])


func test_day_of_the_moon() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Day of the Moon", [], {}, func(d: PlayerDecision) -> Variant: return "Craw Wurm" if str(d.prompt).begins_with("Choose a card name") else null)
	assert_eq([wurm.goaded_by, giant.goaded_by], [[0], []])


func test_fade_away() -> void:
	var e := _game()
	for i in 3:
		Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	for l in _all_on(e, 1).filter(func(o: GameObject) -> bool: return e._is_land(o)):
		l.tapped = true
	var before := _all_on(e, 1).size()
	_cast(e, "Fade Away")
	assert_eq(before - _all_on(e, 1).size(), 3)


func test_fade_away_paid() -> void:
	var e := _game()
	for i in 3:
		Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [1]
	var before := _all_on(e, 1).size()
	var two := func(d: PlayerDecision) -> Variant: return 2 if str(d.prompt).begins_with("Pay {1}") else null
	_cast(e, "Fade Away", [], {}, two)
	assert_eq(before - _all_on(e, 1).size(), 1)


func test_price_of_betrayal() -> void:
	var e := _game()
	var walker := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	walker.counters["+1/+1"] = 4
	walker.counters["stun"] = 1
	_cast(e, "Price of Betrayal", [walker.object_id])
	assert_eq([_plus(walker), int(walker.counters.get("stun", 0))], [0, 1])
	e.state.players[1].energy = 7
	_cast(e, "Price of Betrayal", [FACE])
	assert_eq(e.state.players[1].energy, 2)


func test_spoils_of_war() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	for n in ["Hill Giant", "Ornithopter", "Divination"]:
		Play.put(e, db, 1, GRAVEYARD, n)
	_quiet(e)
	var card := Play.put(e, db, 0, HAND, "Spoils of War")
	assert_eq(e.kw.x_choices(0, card), [2])
	var before := _tapped(e)
	var r := Play.cast(e, 0, card, [wurm.object_id], {"x": 5})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_plus(wurm), _tapped(e) - before], [2, 3])


func test_bumi() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Bumi, King of Three Trials")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Bumi, King of Three Trials")), 0, "no Lesson, no mode")
	Play.put(e, db, 0, GRAVEYARD, "Containment Breach")
	_dies(e, Play.on_battlefield(e, 0, "Bumi, King of Three Trials"))
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_cast(e, "Bumi, King of Three Trials")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Bumi, King of Three Trials")), 3)


func test_fasting() -> void:
	var e := _game()
	var fast := Play.put(e, db, 0, BF, "Fasting")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([Play.life(e, 0), Play.hand(e, 0), int(fast.counters.get("hunger", 0)), Play.on_battlefield(e, 0, "Fasting") != null], [42, 0, 1, true])


func test_fasting_no() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Fasting")
	_quiet(e)
	e.interactive_seats = [0]
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, _no())
	assert_eq([Play.life(e, 0), Play.hand(e, 0), Play.on_battlefield(e, 0, "Fasting") == null], [40, 1, true])


func test_selfless_squire() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.priority.give(e.state, 0)
	_cast(e, "Selfless Squire")
	var squire := Play.on_battlefield(e, 0, "Selfless Squire")
	e.priority.give(e.state, 1)
	_hits(e, wurm)
	assert_eq([Play.life(e, 0), _plus(squire)], [40, 6])


func test_kicker_x() -> void:
	var e := _game()
	_quiet(e)
	var card := Play.put(e, db, 0, HAND, "Verdeloth the Ancient")
	assert_eq(e.kw.x_choices(0, card, {"kicks": 1})[0], 14)
	var before := _tapped(e)
	assert_true(Play.cast(e, 0, card, [], {"kicks": 1, "x": 3}).ok)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), _tapped(e) - before, _pt(e, _token_of(e, 0))], [3, 9, [2, 2]])


func test_kicker_x_colors() -> void:
	var e := _game()
	_quiet(e)
	var card := Play.put(e, db, 0, HAND, "Emblazoned Golem")
	assert_eq(e.kw.x_choices(0, card, {"kicks": 1}), [5, 4, 3, 2, 1, 0])
	assert_true(Play.cast(e, 0, card, [], {"kicks": 1, "x": 5}).ok)
	Play.resolve(e)
	assert_eq(_plus(Play.on_battlefield(e, 0, "Emblazoned Golem")), 5)
	var thief := Play.put(e, db, 0, HAND, "Thieving Skydiver")
	assert_false(e.kw.x_choices(0, thief, {"kicks": 1}).has(0))
	assert_false(bool(e.kw.plan(0, thief, {"kicks": 1, "x": 0}).ok))


func test_karn_emblem() -> void:
	var e := _game()
	var karn := _level(e, "Karn, Living Legacy")
	var ring := Play.put(e, db, 0, BF, "Ornithopter")
	_quiet(e)
	_use(e, karn, 2)
	var emblem: GameObject = e.state.objects[e.state.zones.get_zone(BF).emblem_ids[0]]
	_use(e, emblem, 0, [FACE])
	assert_eq([Play.life(e, 1), ring.tapped], [39, true])
	assert_eq(e._activation_reason(emblem, Play.ability(emblem, "ACTIVATED", 0)) == "LEGAL", false, "no untapped artifact left")
