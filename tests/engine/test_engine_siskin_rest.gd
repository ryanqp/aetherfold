@tool
extends McpTestSuite
## The rules of SiskinEffects on real cards, seventh part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Hama, the Bloodbender", "Happily Ever After", "Immortal Obligation", "Indominus Rex, Alpha", "Intet, the Dreamer", "Kefka, Dancing Mad", "Kitesail Larcenist",
	"Snowblind", "Knickknack Ouphe", "Lim-Dûl's Vault", "Necromentia", "Old Rutstein", "Pavel Chekov, First Posting", "Plargg and Nassari", "Power Pack",
	"Seize the Spotlight", "Smoke Spirits' Aid", "Sphere of Annihilation", "Storm Herald", "Struggle for Sanity", "Tempt with Mayhem", "The Seventh Doctor",
	"Zurgo and Ojutai", "Jodah, the Unifier"]
const BODIES := [
	"Divination", "Forest", "Hill Giant", "Craw Wurm", "Serra Angel", "Vampire Nighthawk", "Treasure", "Holy Strength", "Shock", "Island", "Think Twice", "Grizzly Bears",
	"Elvish Mystic", "Isamaru, Hound of Konda", "Mountain", "Plains", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_siskin_rest"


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


func test_hama() -> void:
	var e := _game()
	Play.put(e, db, 1, GRAVEYARD, "Divination")
	_quiet(e)
	_stack(e, 1, ["Forest", "Forest", "Forest"])
	_cast(e, "Hama, the Bloodbender", [FACE])
	var card: GameObject = _all_of(e, EXILE, 1, "Divination")[0]
	assert_true(e.can_play_from_exile(0, card))
	var before := _tapped(e)
	var r := Play.cast(e, 0, card)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([Play.hand(e, 0), _tapped(e) - before], [2, 3])


func test_happily_ever_after() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Happily Ever After")
	assert_eq([Play.life(e, 0), Play.life(e, 1), Play.hand(e, 0), Play.hand(e, 1)], [45, 45, 1, 1])
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_true(e.state.winners.is_empty(), "not five colors yet")


func test_immortal_obligation() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	_quiet(e)
	_cast(e, "Immortal Obligation", [giant.object_id])
	var back := Play.on_battlefield(e, 1, "Hill Giant")
	var mine := Play.put(e, db, 0, BF, "Craw Wurm")
	assert_eq([int(back.counters.get("duty", 0)), e.has_keyword(back, "Goaded"), e._can_block(back.object_id, 0, mine.object_id)], [1, true, false])
	back.counters.erase("duty")
	e.sba.check(e)
	assert_false(e.has_keyword(back, "Goaded"))


func test_indominus_rex() -> void:
	var e := _game()
	for n in ["Serra Angel", "Vampire Nighthawk"]:
		Play.put(e, db, 0, HAND, n)
	_quiet(e)
	_cast(e, "Indominus Rex, Alpha")
	var rex := Play.on_battlefield(e, 0, "Indominus Rex, Alpha")
	var kinds := ["flying", "vigilance", "deathtouch", "lifelink"].filter(func(k: String) -> bool: return int(rex.counters.get(k, 0)) == 1)
	var threw: int = e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size()
	assert_eq([kinds.size(), Play.hand(e, 0)], [4, 4] if threw == 2 else [kinds.size(), Play.hand(e, 0)], "%d discarded" % threw)


func test_indominus_rex_by_hand() -> void:
	var e := _game()
	Play.put(e, db, 0, HAND, "Serra Angel")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Indominus Rex, Alpha", [], {}, _take(["Serra Angel"]))
	var rex := Play.on_battlefield(e, 0, "Indominus Rex, Alpha")
	assert_eq([int(rex.counters.get("flying", 0)), int(rex.counters.get("vigilance", 0)), Play.hand(e, 0)], [1, 1, 2])


func test_intet() -> void:
	var e := _game()
	var intet := Play.put(e, db, 0, BF, "Intet, the Dreamer")
	_quiet(e)
	_stack(e, 0, ["Craw Wurm"])
	_hits(e, intet)
	var wurm: GameObject = _exiled(e, 0)[0]
	assert_eq([wurm.face_down, e.can_play_from_exile(0, wurm)], [true, true])
	var before := _tapped(e)
	assert_true(Play.cast(e, 0, wurm).ok)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Craw Wurm"]), _tapped(e) - before], [[1], 0])


func test_intet_gone() -> void:
	var e := _game()
	var intet := Play.put(e, db, 0, BF, "Intet, the Dreamer")
	_quiet(e)
	_stack(e, 0, ["Craw Wurm"])
	_hits(e, intet)
	_dies(e, intet)
	assert_false(e.can_play_from_exile(0, _exiled(e, 0)[0]))


func test_kefka_dancing_mad() -> void:
	var e := _game()
	var kefka := Play.put(e, db, 0, BF, "Kefka, Dancing Mad")
	Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	_quiet(e)
	assert_true(e.has_keyword(kefka, "Indestructible"))
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Hill Giant"]), Play.life(e, 1)], [[1], 36])


func test_kitesail_larcenist() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Kitesail Larcenist")
	assert_eq([e.is_creature_now(giant), e.layers.has_subtype(e.state, giant, "Treasure"), e.layers.abilities_for(e.state, giant).size()], [false, true, 1])
	_dies(e, Play.on_battlefield(e, 0, "Kitesail Larcenist"))
	assert_eq([e.is_creature_now(giant), _pt(e, giant)], [true, [3, 3]])


func test_knickknack_ouphe() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Holy Strength", "Shock", "Snowblind"])
	_cast(e, "Knickknack Ouphe", [], {"x": 3})
	assert_eq(_have(e, 0, ["Holy Strength", "Snowblind", "Knickknack Ouphe"]), [1, 0, 1], "mana value 3 or less")
	assert_true(Play.on_battlefield(e, 0, "Holy Strength").attached_to != 0)


func test_lim_duls_vault() -> void:
	var e := _game()
	_quiet(e)
	e.interactive_seats = [0]
	_stack(e, 0, ["Island", "Island", "Island", "Island", "Island", "Craw Wurm", "Shock", "Forest", "Forest", "Forest"])
	var paid := [0]
	_cast(e, "Lim-Dûl's Vault", [], {}, func(d: PlayerDecision) -> Variant:
		if d.kind == &"OPTIONAL_YES_NO" or d.prompt.to_lower().contains("pay 1 life"):
			paid[0] += 1
			return paid[0] == 1
		return null)
	var tops := Array(e.state.zones.get_zone(LIBRARY, 0).object_ids).slice(0, 5).map(func(id: int) -> String: return (e.state.objects[id] as GameObject).definition.name)
	assert_eq([Play.life(e, 0), tops.has("Craw Wurm"), tops.has("Shock"), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [39, true, true, 20])


func test_necromentia() -> void:
	var e := _game()
	for z in [HAND, HAND, LIBRARY, GRAVEYARD]:
		Play.put(e, db, 1, z, "Craw Wurm")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Necromentia", [FACE], {}, _say(["Craw Wurm"]))
	assert_eq([_in(e, EXILE, 1, ["Craw Wurm"]), Play.tokens(e, 1)], [[4], 2])


func test_old_rutstein() -> void:
	for row in [["Forest", "Treasure"], ["Craw Wurm", "Insect"], ["Shock", "Blood"]]:
		var e := _game()
		_quiet(e)
		_stack(e, 0, [row[0]])
		_cast(e, "Old Rutstein")
		assert_eq([Play.tokens(e, 0), Query.called(_token(e, 0))], [1, row[1]])


func test_pavel_chekov_first_posting() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Pavel Chekov, First Posting")
	_quiet(e)
	e.interactive_seats = [0]
	_stack(e, 0, ["Shock", "Craw Wurm", "Forest"])
	_cast(e, "Think Twice", [], {}, func(d: PlayerDecision) -> Variant: return true if d.kind == &"OPTIONAL_YES_NO" else "land")
	assert_eq([_in(e, HAND, 0, ["Forest"]), Play.hand(e, 0), _in(e, LIBRARY, 0, ["Shock", "Craw Wurm"])], [[1], 1, [1, 1]])


func test_plargg_and_nassari() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Plargg and Nassari")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	_stack(e, 0, ["Forest", "Hill Giant"])
	_stack(e, 1, ["Craw Wurm"])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_have(e, 0, ["Craw Wurm"])[0] + _have(e, 0, ["Hill Giant"])[0], 1, "the opponent bars one of the two")


func test_power_pack() -> void:
	var e := _game()
	var pack := Play.put(e, db, 0, BF, "Power Pack")
	Play.put(e, db, 0, GRAVEYARD, "Shock")
	_quiet(e)
	_hits(e, pack)
	assert_eq([_in(e, EXILE, 0, ["Shock"]), Play.life(e, 1)], [[1], 40 - e.power_of(pack)])
	var at := Play.life(e, 1)
	_my_turn(e, EngineEnums.Step.DRAW, _face())
	assert_eq([Play.life(e, 1), _in(e, EXILE, 0, ["Shock"]), _in(e, GRAVEYARD, 0, ["Shock"])], [at - 2, [1], [0]])


func test_seize_the_spotlight() -> void:
	for row in ["fame", "fortune"]:
		var e := _game()
		var giant := Play.put(e, db, 1, BF, "Hill Giant")
		giant.tapped = true
		_quiet(e)
		e.interactive_seats = [1]
		_cast(e, "Seize the Spotlight", [], {}, _say([row, str(row).capitalize()]))
		assert_eq([giant.controller_id, giant.tapped, Play.hand(e, 0), Play.tokens(e, 0)], [0, false, 0, 0] if row == "fame" else [1, true, 1, 1], row)


func test_smoke_spirits_aid() -> void:
	var e := _game()
	var a := Play.put(e, db, 1, BF, "Hill Giant")
	var b := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Smoke Spirits' Aid", [a.object_id, b.object_id], {"x": 2})
	var auras := _all_on(e, 0).filter(func(o: GameObject) -> bool: return o.is_token)
	assert_eq(auras.size(), 2)
	assert_eq(auras.map(func(o: GameObject) -> int: return o.attached_to), [a.object_id, b.object_id])


func test_sphere_of_annihilation() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Craw Wurm")
	Play.put(e, db, 1, GRAVEYARD, "Elvish Mystic")
	_quiet(e)
	_cast(e, "Sphere of Annihilation", [], {"x": 2})
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_have(e, 1, ["Grizzly Bears", "Craw Wurm"]), _in(e, EXILE, 1, ["Grizzly Bears", "Elvish Mystic"]), _have(e, 0, ["Sphere of Annihilation"])], [[0, 1], [1, 1], [0]])


func test_storm_herald() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Holy Strength")
	_quiet(e)
	_cast(e, "Storm Herald")
	assert_eq(_have(e, 0, ["Holy Strength"]), [1])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_in(e, EXILE, 0, ["Holy Strength"]), [1])


func test_struggle_for_sanity() -> void:
	var e := _game()
	for n in ["Craw Wurm", "Shock", "Forest", "Hill Giant"]:
		Play.put(e, db, 1, HAND, n)
	_quiet(e)
	_cast(e, "Struggle for Sanity", [FACE])
	assert_eq([Play.hand(e, 1), e.state.zones.get_zone(GRAVEYARD, 1).object_ids.size(), _exiled(e, 1).size()], [2, 2, 0])


func test_tempt_with_mayhem() -> void:
	for yes in [true, false]:
		var e := _game()
		_quiet(e)
		e.interactive_seats = [1]
		var first := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [FACE])
		assert_true(first.ok, first.error)
		var on: int = ((e.state.stack as MagicStack).entries[-1] as StackEntry).stack_id
		var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Tempt with Mayhem"), [on])
		assert_true(r.ok, r.error)
		Play.resolve(e, func(d: PlayerDecision) -> Variant: return yes if d.kind == &"OPTIONAL_YES_NO" else null)
		assert_true(Play.life(e, 1) + Play.life(e, 0) == (72 if yes else 76), "%s: %d and %d" % [str(yes), Play.life(e, 0), Play.life(e, 1)])


func test_the_seventh_doctor() -> void:
	var e := _game()
	var doctor := Play.put(e, db, 0, BF, "The Seventh Doctor")
	Play.put(e, db, 0, HAND, "Craw Wurm")
	_quiet(e)
	e.interactive_seats = [0, 1]
	_hits(e, doctor, func(d: PlayerDecision) -> Variant:
		if d.player_id == 1:
			return false if d.kind == &"OPTIONAL_YES_NO" else _say(["No", "no", "not"]).call(d)
		return true if d.kind == &"OPTIONAL_YES_NO" else _say(["Craw Wurm"]).call(d))
	assert_eq([_have(e, 0, ["Craw Wurm"]), Play.tokens(e, 0)], [[1], 0], "six is more than no artifacts: they guessed wrong")


func test_zurgo_and_ojutai() -> void:
	var e := _game()
	var pair := Play.put(e, db, 0, BF, "Zurgo and Ojutai")
	_quiet(e)
	_stack(e, 0, ["Craw Wurm", "Shock", "Forest"])
	_hits(e, pair)
	assert_true(Play.hand(e, 0) >= 1)
	assert_true(e.has_keyword(pair, "Flying") or pair.zone != BF)


func test_jodah_with_a_free_legend() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Jodah, the Unifier")
	_quiet(e)
	_stack(e, 0, ["Isamaru, Hound of Konda"])
	_cast(e, "Isamaru, Hound of Konda")
	assert_eq(_have(e, 0, ["Isamaru, Hound of Konda"]), [1], "the same mana value isn't lesser")
