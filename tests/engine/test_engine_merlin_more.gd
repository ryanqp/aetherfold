@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, second part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Strict Proctor", "Parnesse, the Subtle Brush", "Weeping Angel", "Toluz, Clever Conductor", "Rory Williams", "Senu, Keen-Eyed Protector", "Immortal Coil",
	"Counterlash", "Sudden Substitution", "Golgothian Sylex", "City in a Bottle", "Tresserhorn's Lord, Returned", "Immard, the Stormcleaver", "Exchange of Words",
	"Plumb the Forbidden", "Multiple Choice", "Urza's Saga", "Hellish Rebuke", "The Brothers' War", "Jaws of Stone", "Katabatic Winds", "Gigantoplasm", "Mourner's Shield",
	"Strax, Sontaran Nurse", "Professor Hojo", "North Star", "Marshland Bloodcaster"]
const BODIES := [
	"Elvish Visionary", "Grizzly Bears", "Murder", "Think Twice", "Reverberate", "Hill Giant", "Snapcaster Mage", "Island", "Faithless Looting", "Isamaru, Hound of Konda",
	"Shock", "Craw Wurm", "Ornithopter", "Triskelion", "Kird Ape", "City of Brass", "Swamp", "Mountain", "Remove", "Serra Angel", "Sol Ring", "Birds of Paradise",
	"Trusty Machete", "Cursed Totem", "Null Rod", "Forest", "Plains"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_merlin_more"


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


## Something comes onto the battlefield and what that sets off happens.
func _enters(e: RulesEngine, pid: int, card: String, answer: Callable = Callable()) -> GameObject:
	var o := Play.put(e, db, pid, BF, card)
	e.process_zone_events()
	Play.resolve(e, answer)
	e.sba.check(e)
	return o


## An ability something else gives it, by a few words of it.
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


## The way to cast it whose label has these words.
func _way(e: RulesEngine, o: GameObject, words: String) -> Dictionary:
	for opt in e.kw.affordable_options(0, o):
		if (str(opt["label"]) + " " + str(opt["detail"])).to_lower().contains(words):
			return opt["extra"]
	assert_true(false, "no way with %s in %s" % [words, str(e.kw.affordable_options(0, o).map(func(x: Dictionary) -> String: return "%s: %s" % [x["label"], x["detail"]]))])
	return {}


func test_strict_proctor() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Strict Proctor")
	_quiet(e)
	var had := Play.hand(e, 1)
	_enters(e, 1, "Elvish Visionary")
	assert_eq(Play.hand(e, 1), had + 1, "they paid {2}")
	_tap_lands(e, 1)
	_enters(e, 1, "Elvish Visionary")
	assert_eq(Play.hand(e, 1), had + 1, "countered")


func test_parnesse_guards() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Parnesse, the Subtle Brush")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_they_cast(e, "Murder", [bears.object_id])
	assert_eq([Play.life(e, 1), _have(e, 0, ["Grizzly Bears"])], [36, [0]], "they paid 4 life")
	_them(e).life = 3
	bears = Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_they_cast(e, "Murder", [bears.object_id])
	assert_eq([Play.life(e, 1), _have(e, 0, ["Grizzly Bears"])], [3, [1]], "they can't pay")


func test_parnesse_shares_copies() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Parnesse, the Subtle Brush")
	_quiet(e)
	e.interactive_seats = [0]
	var hands := [Play.hand(e, 0), Play.hand(e, 1)]
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Think Twice"))
	assert_true(r.ok, r.error)
	var id: int = ((e.state.stack as MagicStack).entries[-1] as StackEntry).stack_id
	_cast(e, "Reverberate", [id], {}, _face())
	assert_eq([Play.hand(e, 0) - hands[0], Play.hand(e, 1) - hands[1]], [2, 1])


func test_weeping_angel() -> void:
	var e := _game()
	var angel := Play.put(e, db, 0, BF, "Weeping Angel")
	_quiet(e)
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_they_cast(e, "Snapcaster Mage")
	assert_false(e.is_creature_now(angel))
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(e.is_creature_now(angel))
	var giant := Play.on_battlefield(e, 1, "Hill Giant")
	assert_eq(Play.combat(e, [angel], {angel: giant}), "")
	assert_eq([_have(e, 1, ["Hill Giant"]), _in(e, GRAVEYARD, 1, ["Hill Giant"]), _in(e, LIBRARY, 1, ["Hill Giant"]), _have(e, 0, ["Weeping Angel"])], [[0], [0], [1], [1]])


func test_toluz() -> void:
	var e := _game()
	for i in 4:
		Play.put(e, db, 0, HAND, "Grizzly Bears")
	_cast(e, "Toluz, Clever Conductor")
	assert_eq([_exiled(e, 0).size(), _in(e, GRAVEYARD, 0, ["Grizzly Bears", "Island"])], [1, [0, 0]])
	_cast(e, "Faithless Looting")
	assert_eq([_exiled(e, 0).size(), _in(e, GRAVEYARD, 0, ["Grizzly Bears", "Faithless Looting"])], [3, [0, 1]], "both of them")
	var had := Play.hand(e, 0)
	_dies(e, Play.on_battlefield(e, 0, "Toluz, Clever Conductor"))
	assert_eq([Play.hand(e, 0) - had, _exiled(e, 0).size()], [3, 0])


func test_rory_williams() -> void:
	var e := _game()
	_cast(e, "Rory Williams")
	assert_eq([_have(e, 0, ["Rory Williams"]), _exiled(e, 0).size(), Play.tokens(e, 0)], [[0], 1, 1])
	assert_eq(int((_exiled(e, 0)[0] as GameObject).counters.get("time", 0)), 3)
	for i in 3:
		_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([_have(e, 0, ["Rory Williams"]), _exiled(e, 0).size(), Play.tokens(e, 0)], [[1], 0, 1], "cast from exile, it stays")


func test_senu() -> void:
	var e := _game()
	var bird := Play.put(e, db, 0, BF, "Senu, Keen-Eyed Protector")
	var lady := Play.put(e, db, 0, BF, "Isamaru, Hound of Konda")
	_quiet(e)
	bird.summoned_this_turn = false
	_use(e, bird, 0)
	assert_eq([Play.life(e, 0), _exiled(e, 0).size()], [42, 1])
	lady.summoned_this_turn = false
	assert_eq(Play.combat(e, [lady]), "")
	assert_eq([_have(e, 0, ["Senu, Keen-Eyed Protector"]), Play.life(e, 1)], [[1], 36], "2 from each")


func test_immortal_coil() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Immortal Coil")
	for i in 3:
		Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	_they_cast(e, "Shock", [ME])
	assert_eq([Play.life(e, 0), _in(e, GRAVEYARD, 0, ["Grizzly Bears"]), _exiled(e, 0).size()], [40, [1], 2])
	assert_false(_me(e).lost)
	_they_cast(e, "Shock", [ME])
	Play.resolve(e)
	e.sba.check(e)
	assert_eq([Play.life(e, 0), _me(e).lost], [40, true], "no cards left there")


func test_counterlash() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, HAND, "Craw Wurm")
	Play.put(e, db, 0, HAND, "Shock")
	_quiet(e)
	var id := _they_start(e, "Snapcaster Mage")
	_cast(e, "Counterlash", [id])
	assert_eq([_in(e, GRAVEYARD, 1, ["Snapcaster Mage"]), _have(e, 0, ["Craw Wurm"]), giant.zone == HAND and _in(e, HAND, 0, ["Shock"]) == [1]], [[1], [1], true])


func test_sudden_substitution() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	var hands := [Play.hand(e, 0), Play.hand(e, 1)]
	var id := _they_start(e, "Think Twice")
	_cast(e, "Sudden Substitution", [id, bears.object_id])
	Play.resolve(e)
	assert_eq([Play.hand(e, 0) - hands[0], Play.hand(e, 1) - hands[1], bears.controller_id], [1, 0, 1])


func test_golgothian_sylex() -> void:
	var e := _game()
	var sylex := Play.put(e, db, 0, BF, "Golgothian Sylex")
	Play.put(e, db, 1, BF, "Ornithopter")
	Play.put(e, db, 0, BF, "Triskelion")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_use(e, sylex, 0)
	assert_eq([_in(e, GRAVEYARD, 1, ["Ornithopter", "Hill Giant"]), _in(e, GRAVEYARD, 0, ["Triskelion"])], [[1, 0], [1]])


func test_city_in_a_bottle() -> void:
	var e := _game()
	_enters(e, 0, "City in a Bottle")
	_enters(e, 1, "Kird Ape")
	Play.put(e, db, 1, BF, "Hill Giant")
	_enters(e, 0, "City of Brass")
	assert_eq([_in(e, GRAVEYARD, 1, ["Kird Ape", "Hill Giant"]), _in(e, GRAVEYARD, 0, ["City of Brass", "City in a Bottle"])], [[1, 0], [1, 0]])
	var ape := Play.put(e, db, 0, HAND, "Kird Ape")
	_quiet(e)
	assert_false(Play.cast(e, 0, ape).ok)
	_cast(e, "Hill Giant")
	assert_eq(_have(e, 0, ["Hill Giant"]), [1])


func test_tresserhorns_lord() -> void:
	var e := _game()
	_cast(e, "Tresserhorn's Lord, Returned")
	assert_eq(_have(e, 0, ["Tresserhorn's Lord, Returned"]), [0], "nothing to sacrifice")
	for i in 3:
		Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	Play.lands(e, db, 0, "Island", 7)
	Play.lands(e, db, 0, "Swamp", 1)
	Play.lands(e, db, 0, "Mountain", 1)
	e.interactive_seats = [0]
	var hands := [Play.hand(e, 0), Play.hand(e, 1)]
	_cast(e, "Tresserhorn's Lord, Returned", [], {}, _take([]))
	assert_eq([_have(e, 0, ["Tresserhorn's Lord, Returned", "Grizzly Bears"]), Play.life(e, 0), Play.hand(e, 1) - hands[1], Play.hand(e, 0) - hands[0]], [[1, 0], 37, 3, 3])


func test_immard() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_cast(e, "Immard, the Stormcleaver", [], {}, _take(["Put a charge", "put a charge", "Put"]))
	var man := Play.on_battlefield(e, 0, "Immard, the Stormcleaver")
	assert_eq(int(man.counters.get("charge", 0)), 1)
	man.summoned_this_turn = false
	_hits(e, man, func(d: PlayerDecision) -> Variant:
		if FACE in d.candidates:
			return FACE
		return _take(["Remove", "remove", "4 damage"]).call(d))
	assert_eq([int(man.counters.get("charge", 0)), Play.life(e, 1)], [0, 32])


func test_exchange_of_words() -> void:
	var e := _game()
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Exchange of Words", [], {}, _take(["Serra Angel", "Grizzly Bears"]))
	assert_eq([e.has_keyword(bears, "Flying"), e.has_keyword(angel, "Flying"), _pt(e, bears), _pt(e, angel), Query.called(bears)], [true, false, [2, 2], [4, 4], "Grizzly Bears"])
	e.destroy_permanent(Play.on_battlefield(e, 0, "Exchange of Words"))
	e.sba.check(e)
	assert_eq([e.has_keyword(bears, "Flying"), e.has_keyword(angel, "Flying")], [false, true])


func test_plumb_the_forbidden() -> void:
	var e := _game()
	for i in 2:
		Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	var had := Play.hand(e, 0)
	_cast(e, "Plumb the Forbidden", [], {"add": true, "add_n": 2})
	Play.resolve(e)
	assert_eq([Play.hand(e, 0) - had, Play.life(e, 0), _have(e, 0, ["Grizzly Bears"])], [3, 37, [0]])


func test_multiple_choice() -> void:
	var e := _game()
	var had := Play.hand(e, 0)
	_cast(e, "Multiple Choice", [], {"x": 1})
	assert_eq([Play.hand(e, 0) - had, Play.tokens(e, 0)], [1, 0])
	_cast(e, "Multiple Choice", [], {"x": 3})
	assert_eq([Play.hand(e, 0) - had, Play.tokens(e, 0), _pt(e, _token_of(e, 0))], [1, 1, [4, 4]])
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	had = Play.hand(e, 0)
	e.interactive_seats = [0]
	_cast(e, "Multiple Choice", [], {"x": 4}, func(d: PlayerDecision) -> Variant:
		return 1 if 1 in d.candidates else (FACE if FACE in d.candidates else _take(["Player 2", "Rival"]).call(d)))
	assert_eq([Play.hand(e, 0) - had, Play.tokens(e, 0), _in(e, HAND, 1, ["Hill Giant"])], [1, 2, [1]])


func test_urzas_saga() -> void:
	var e := _game()
	_stack(e, 0, ["Island", "Island", "Island", "Sol Ring"])
	var saga := _enters(e, 0, "Urza's Saga")
	saga.summoned_this_turn = false
	assert_eq([int(saga.counters.get("lore", 0)), _lent_by(e, saga, "add {c}") != null, _lent_by(e, saga, "construct") != null], [1, true, false])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([int(saga.counters.get("lore", 0)), _lent_by(e, saga, "add {c}") != null, _lent_by(e, saga, "construct") != null], [2, true, true])
	_use_lent(e, saga, "construct")
	var made := _token_of(e, 0)
	assert_eq(_pt(e, made), [1, 1])
	Play.put(e, db, 0, BF, "Ornithopter")
	assert_eq(_pt(e, made), [2, 2])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([_have(e, 0, ["Urza's Saga", "Sol Ring"]), _pt(e, made)], [[0, 1], [3, 3]])


func test_hellish_rebuke() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	giant.summoned_this_turn = false
	_meanwhile(e, "Hellish Rebuke")
	e.priority.give(e.state, 1)
	assert_eq(Play.combat(e, [giant]), "")
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1), _have(e, 1, ["Hill Giant"]), _in(e, GRAVEYARD, 1, ["Hill Giant"])], [37, 38, [0], [1]])


func test_the_brothers_war() -> void:
	var e := _game()
	var war := _enters(e, 0, "The Brothers' War")
	var stones := _all_on(e, 0).filter(func(o: GameObject) -> bool: return o.is_token)
	assert_eq([stones.size(), stones.all(func(o: GameObject) -> bool: return o.tapped)], [2, true])
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	var theirs := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(int(war.counters.get("lore", 0)), 2)
	assert_true(e._must_attack(mine))
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(e._must_attack(theirs))
	e.interactive_seats = [0]
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, _face(["Hill Giant"]))
	assert_eq([_have(e, 0, ["The Brothers' War"]), Play.life(e, 1)], [[0], 38], "two Powerstones")


func test_jaws_of_stone() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Mountain", 2)
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Jaws of Stone", [giant.object_id])
	assert_eq([_in(e, GRAVEYARD, 1, ["Hill Giant"]), Play.life(e, 1)], [[1], 37], "3 each")


func test_katabatic_winds() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Katabatic Winds")
	var bird := Play.put(e, db, 0, BF, "Birds of Paradise")
	var angel := Play.put(e, db, 0, BF, "Serra Angel")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	for o in [bird, angel, bears]:
		(o as GameObject).summoned_this_turn = false
	var ok: Array = e._legal_attacker_ids(0)
	assert_eq([ok.has(angel.object_id), ok.has(bears.object_id), e.activation_locked(bird, true, Play.ability(bird, &"MANA", 0))], [false, true, true])
	_tap_lands(e, 0)
	assert_false(e.can_afford(0, ManaCost.parse("{G}")))


func test_gigantoplasm() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Gigantoplasm")
	var blob := Play.on_battlefield(e, 0, "Hill Giant")
	assert_true(blob != null)
	assert_eq(_pt(e, blob), [3, 3])
	_use(e, blob, 0, [], {"x": 5})
	assert_eq(_pt(e, blob), [5, 5])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(_pt(e, blob), [5, 5], "it lasts")


func test_mourners_shield() -> void:
	var e := _game()
	var ape := Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Mourner's Shield", [], {}, _take(["Hill Giant"]))
	assert_eq([_exiled(e, 1).size(), ape.zone >= 0], [1, true])
	var shield := Play.on_battlefield(e, 0, "Mourner's Shield")
	var id := _they_start(e, "Shock", [ME])
	assert_true(id > 0)
	_use(e, shield, 0, [], {}, _say(["Shock"]))
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 40)


func test_strax() -> void:
	var e := _game()
	var strax := Play.put(e, db, 0, BF, "Strax, Sontaran Nurse")
	Play.put(e, db, 1, BF, "Hill Giant")
	for i in 8:
		Play.put(e, db, 0, BF, "Ornithopter")
	_quiet(e)
	Play.lands(e, db, 0, "Island", 20)
	for i in 8:
		if _have(e, 1, ["Hill Giant"]) == [0]:
			break
		e.state.rng.setup(i * 977 + 3)
		strax.summoned_this_turn = false
		strax.tapped = false
		strax.damage_marked = 0
		_use(e, strax, 0)
	assert_eq(_in(e, GRAVEYARD, 1, ["Hill Giant"]), [1])
	assert_true(_plus(strax) >= 1)


func test_professor_hojo() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Professor Hojo")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var sword := Play.put(e, db, 0, BF, "Trusty Machete")
	_quiet(e)
	var had := Play.hand(e, 0)
	_tap_lands(e, 0)
	_use(e, sword, 0, [bears.object_id])
	assert_eq([Play.hand(e, 0) - had, sword.attached_to], [1, bears.object_id], "equip {2} for nothing")
	sword.attached_to = 0
	var r := Play.activate(e, 0, sword, Play.ability(sword, &"ACTIVATED", 0), [bears.object_id])
	assert_true(not r.ok or int(e.state.mode) != 0, "only the first one")


func test_north_star() -> void:
	var e := _game()
	var star := Play.put(e, db, 0, BF, "North Star")
	_quiet(e)
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Island", 8)
	var giant := Play.put(e, db, 0, HAND, "Hill Giant")
	assert_false(e.can_afford(0, ManaCost.parse("{3}{R}")))
	_use(e, star, 0)
	var r := Play.cast(e, 0, giant, [], _way(e, giant, "any type"))
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Hill Giant"]), [1])


func test_marshland_bloodcaster() -> void:
	var e := _game()
	var bat := Play.put(e, db, 0, BF, "Marshland Bloodcaster")
	_quiet(e)
	bat.summoned_this_turn = false
	_use(e, bat, 0)
	_tap_lands(e, 0)
	var wurm := Play.put(e, db, 0, HAND, "Craw Wurm")
	var r := Play.cast(e, 0, wurm, [], _way(e, wurm, "life"))
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Craw Wurm"]), Play.life(e, 0)], [[1], 34])
	var next := Play.put(e, db, 0, HAND, "Hill Giant")
	assert_true(e.kw.affordable_options(0, next).is_empty(), "only the next spell")


func test_locked_mana() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Sol Ring")
	var bird := Play.put(e, db, 0, BF, "Birds of Paradise")
	_quiet(e)
	bird.summoned_this_turn = false
	_tap_lands(e, 0)
	assert_true(e.can_afford(0, ManaCost.parse("{2}{G}")))
	var totem := Play.put(e, db, 1, BF, "Cursed Totem")
	assert_eq([e.can_afford(0, ManaCost.parse("{G}")), e.can_afford(0, ManaCost.parse("{2}"))], [false, true])
	e.destroy_permanent(totem)
	Play.put(e, db, 1, BF, "Null Rod")
	assert_eq([e.can_afford(0, ManaCost.parse("{G}")), e.can_afford(0, ManaCost.parse("{2}"))], [true, false])
