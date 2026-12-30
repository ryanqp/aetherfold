@tool
extends McpTestSuite
## The two halves of a card, each cast as itself (CR 709.3, 715.3): targets, timing, X and costs; fuse, splice and disturb.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Hill Giant", "Fire // Ice", "Bonecrusher Giant", "Warrant // Warden", "Dead // Gone", "Grizzly Bears", "Crime // Punishment", "Expansion // Explosion",
	"Start // Finish", "Start", "Claim // Fame", "Turn // Burn", "Ornithopter", "Dream Halls", "Wear // Tear", "Protect // Serve", "Glacial Ray", "Kodama's Might",
	"Drogskol Infantry", "Drogskol Armaments", "Hypnotic Sprite", "Giant Killer", "Serra Angel"]
const BODIES := [
	"Fact or Fiction", "Shock", "Mountain", "Island", "Forest", "Plains", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_halves"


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

func _ways(e: RulesEngine, o: GameObject) -> Array:
	return e.legal_actions(0).filter(func(a: GameAction) -> bool: return a.object_id == o.object_id and a.kind == GameAction.Kind.CAST_SPELL) \
		.map(func(a: GameAction) -> String: return str(a.extra.get("mode", "")))


func _half(e: RulesEngine, card: String, targets: Array = [], extra: Dictionary = {}, zone: int = HAND) -> void:
	var r := Play.cast(e, 0, Play.put(e, db, 0, zone, card), targets, {"mode": "aftermath" if zone == GRAVEYARD else "half"}.merged(extra, true))
	assert_true(r.ok, "%s: %s" % [card, r.error])
	assert_ne(e.state.mode, EngineEnums.EngineMode.PAYING_COSTS, "paid for")
	Play.resolve(e)


func test_the_right_half_has_its_own_target() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	var before := _tapped(e)
	_half(e, "Fire // Ice", [giant.object_id])
	assert_eq([giant.tapped, Play.hand(e, 0), _tapped(e) - before], [true, 1, 2])
	_cast(e, "Fire // Ice", [giant.object_id, FACE])
	assert_true(giant.damage_marked + 40 - Play.life(e, 1) == 2, "Fire's two damage")


func test_an_adventure_at_instant_speed() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.priority.give(e.state, 0)
	var card := Play.put(e, db, 0, HAND, "Bonecrusher Giant")
	assert_eq(_ways(e, card), ["adventure"], "on their turn only the instant")
	assert_true(not Play.cast(e, 0, card).ok, "the creature isn't one")
	var r := Play.cast(e, 0, card, [giant.object_id], {"mode": "adventure"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(giant.damage_marked, 2)


func test_a_sorcery_half_waits_for_your_main_phase() -> void:
	var e := _game()
	var card := Play.put(e, db, 0, HAND, "Warrant // Warden")
	assert_eq(_ways(e, card), ["half"], "nothing attacks, so nothing for Warrant")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.priority.give(e.state, 0)
	assert_eq(_ways(e, card), [], "Warden is a sorcery")


func test_each_half_needs_its_own_target() -> void:
	var e := _game()
	var card := Play.put(e, db, 0, HAND, "Dead // Gone")
	assert_eq(_ways(e, card), [], "no creatures")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(_ways(e, card), [""], "Gone wants a creature you don't control")
	assert_true(not Play.cast(e, 0, card, [bear.object_id], {"mode": "half"}).ok)
	e.submit(_cancel())
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_eq(_ways(e, card), ["", "half"])


func _cancel() -> GameAction:
	var a := GameAction.new()
	a.kind = GameAction.Kind.CANCEL_CAST
	a.player_id = 0
	return a


func test_x_of_the_right_half() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_half(e, "Crime // Punishment", [], {"x": 4})
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _have(e, 1, ["Hill Giant"])], [[1], [0]], "mana value 4")
	_half(e, "Expansion // Explosion", [FACE, ME], {"x": 3})
	assert_eq([Play.life(e, 1), Play.hand(e, 0)], [37, 3])


func test_aftermath_from_the_graveyard() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_half(e, "Start // Finish", [giant.object_id], {}, GRAVEYARD)
	assert_eq([_have(e, 1, ["Hill Giant"]), _have(e, 0, ["Grizzly Bears"]), _in(e, EXILE, 0, ["Start"])], [[0], [0], [1]], "a creature is the price")
	assert_eq(bear.zone == BF and e.state.objects.has(bear.object_id), false)
	var knight := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_half(e, "Claim // Fame", [knight.object_id], {}, GRAVEYARD)
	assert_eq([_pt(e, knight), e.has_keyword(knight, "Haste")], [[4, 2], true])


func test_the_cost_of_a_half_can_be_chosen() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	var card := Play.put(e, db, 0, GRAVEYARD, "Start // Finish")
	assert_true(not bool(e.kw.plan(0, card, {"mode": "aftermath"}).ok), "nothing to sacrifice")


func test_fusing_both_halves() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	var before := _tapped(e)
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Turn // Burn"), [giant.object_id, giant.object_id], {"mode": "fuse"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 1, ["Hill Giant"]), _tapped(e) - before], [[0], 5], "a 0/1 with 2 damage")
	var art := Play.put(e, db, 1, BF, "Ornithopter")
	var aura := Play.put(e, db, 1, BF, "Dream Halls")
	_quiet(e)
	r = Play.cast(e, 0, Play.put(e, db, 0, HAND, "Wear // Tear"), [art.object_id, aura.object_id], {"mode": "fuse"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 1, ["Ornithopter", "Dream Halls"]), [0, 0])


func test_the_bot_aims_each_fused_half() -> void:
	var e := _game()
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	var theirs := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	var card := Play.put(e, db, 0, HAND, "Protect // Serve")
	assert_true(e.kw.cast_now(0, card.object_id, {"mode": "fuse"}))
	Play.resolve(e)
	assert_eq([_pt(e, mine), _pt(e, theirs)], [[4, 6], [-3, 3]])


func test_splicing_a_card_with_a_target() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	var ray := Play.put(e, db, 0, HAND, "Glacial Ray")
	var before := _tapped(e)
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Kodama's Might"), [bear.object_id, FACE], {"splice": [ray.object_id]})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_pt(e, bear), Play.life(e, 1), _in(e, HAND, 0, ["Glacial Ray"]), _tapped(e) - before], [[4, 4], 38, [1], 3])


func test_a_disturbed_aura_enchants_something() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	var r := Play.cast(e, 0, Play.put(e, db, 0, GRAVEYARD, "Drogskol Infantry"), [bear.object_id], {"mode": "disturb"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	var aura := Play.on_battlefield(e, 0, "Drogskol Armaments")
	assert_true(aura != null and aura.attached_to == bear.object_id)
	assert_eq(_pt(e, bear), [4, 4])
	e.destroy_permanent(bear)
	e.sba.check(e)
	assert_eq([_in(e, EXILE, 0, ["Drogskol Infantry"]), _in(e, GRAVEYARD, 0, ["Drogskol Infantry"])], [[1], [0]])


func test_countering_with_an_adventure() -> void:
	var e := _game()
	var card := Play.put(e, db, 0, HAND, "Hypnotic Sprite")
	assert_eq(_ways(e, card), [""], "no spell to counter")
	var id := _they_start(e, "Fact or Fiction", [ME])
	assert_eq(_ways(e, card), [], "mana value 4")
	e = _game()
	card = Play.put(e, db, 0, HAND, "Hypnotic Sprite")
	id = _they_start(e, "Shock", [ME])
	assert_eq(_ways(e, card), ["adventure"])
	var r := Play.cast(e, 0, card, [id], {"mode": "adventure"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 40, "countered")


func test_the_table_lists_both_halves() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	var session := GameSession.new()
	session.match_start = GameSession.MatchStart.MAIN_GAME
	session.engine = e
	session.db = db
	session.you_seat = 0
	e.interactive_seats = [0]
	session.rebuild_view()
	var card := Play.put(e, db, 0, HAND, "Giant Killer")
	var labels: Array = session.card_menu(card.object_id).filter(func(m: Dictionary) -> bool: return m["kind"] == "cast").map(func(m: Dictionary) -> String: return str(m["label"]))
	assert_eq(labels, ["Cast"], "nothing with power 4 to chop down")
	Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	labels = session.card_menu(card.object_id).filter(func(m: Dictionary) -> bool: return m["kind"] == "cast").map(func(m: Dictionary) -> String: return str(m["label"]))
	assert_eq(labels, ["Cast", "Adventure: Chop Down {2}{W}"])
	var fused := Play.put(e, db, 0, HAND, "Turn // Burn")
	labels = session.card_menu(fused.object_id).filter(func(m: Dictionary) -> bool: return m["kind"] == "cast").map(func(m: Dictionary) -> String: return str(m["label"]))
	assert_eq(labels, ["Cast: Turn", "Cast: Burn {1}{R}", "Fuse (cast both halves)"])


func test_a_free_half() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	var card := Play.put(e, db, 0, EXILE, "Fire // Ice")
	(card.marks.get_or_add("permits", []) as Array).append({"pid": 0, "until": "TURN", "turn": e.state.turn_number, "source": 0, "holder": 0, "free": true})
	var before := _tapped(e)
	var r := Play.cast(e, 0, card, [giant.object_id], {"mode": "half"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([giant.tapped, _tapped(e) - before], [true, 0])
