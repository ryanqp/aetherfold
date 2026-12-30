@tool
extends McpTestSuite
## The rules of FinchWords and FinchEffects on real cards, second part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Searing Blaze", "Spinerock Tyrant", "Suppress", "The Archimandrite", "Twist Allegiance", "Võx, Child of the Collective", "H.M.S. Bounty, Unlikely Timeship",
	"Worms of the Earth", "Admiral Beckett Brass", "Blood Lust", "Capricious Efreet", "Chiss-Goria, Forge Tyrant", "Cocoon", "Creeping Dread", "Dark Suspicions",
	"Doomsday", "Fistful of Force", "Garnet, Princess of Alexandria", "Jetfire, Ingenious Scientist", "Leshrac's Sigil", "Meandering Towershell", "Mission Briefing",
	"Fractal Tender", "Nowhere to Run", "Phyrexian Splicer", "Reflecting Mirror", "Shallow Grave", "Spiteful Repossession", "Suppressor Skyguard", "The Dragon-Kami Reborn",
	"Tyrant of Discord", "Wasp, Shrinking Savior", "Yarus, Roar of the Old Gods"]
const BODIES := [
	"Colossal Dreadmaw", "Hill Giant", "Mountain", "Shock", "Grizzly Bears", "Monastery Swiftspear", "Vigilance", "Island", "Juggernaut", "Forest", "Rampant Growth",
	"Kitesail Freebooter", "Arlinn, Voice of the Pack", "Serra Angel", "Ornithopter", "History of Benalia", "Great Whale", "Lava Axe", "Lightning Bolt", "Slippery Bogle",
	"Savannah Lions", "Battering Craghorn", "Plains", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_finch_more"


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


## Everything that player has on the battlefield with that name.
func _all_of(e: RulesEngine, pid: int, card: String) -> Array:
	return e.state.zones.get_zone(BF).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool:
		return o.controller_id == pid and Query.called(o).get_slice(" // ", 0) == card)


func _yard(e: RulesEngine, pid: int) -> int:
	return e.state.zones.get_zone(GRAVEYARD, pid).object_ids.size()


func _level(e: RulesEngine, card: String, loyalty: int = 9) -> GameObject:
	var o := Play.put(e, db, 0, BF, card)
	o.counters["loyalty"] = loyalty
	return o


func _exiled(e: RulesEngine, pid: int) -> Array:
	return e.state.zones.get_zone(EXILE, pid).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id])


func test_searing_blaze() -> void:
	var e := _game()
	var foe := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	var mine := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	assert_true(not Play.cast(e, 0, Play.put(e, db, 0, HAND, "Searing Blaze"), [FACE, mine.object_id]).ok, "a creature of that player")
	e = _game()
	foe = Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_cast(e, "Searing Blaze", [FACE, foe.object_id])
	assert_eq([Play.life(e, 1), foe.damage_marked], [39, 1])
	Play.put(e, db, 0, BF, "Mountain")
	_quiet(e)
	_cast(e, "Searing Blaze", [FACE, foe.object_id])
	assert_eq([Play.life(e, 1), foe.damage_marked], [36, 4], "with a land this turn")


func test_spinerock_tyrant() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Spinerock Tyrant")
	var foe := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Shock", [foe.object_id])
	assert_eq([int(foe.counters.get("-1/-1", 0)) + 40 - Play.life(e, 1), foe.damage_marked, int(foe.counters.get("-1/-1", 0)) >= 2], [4, 0, true], "both have wither")


func test_suppress() -> void:
	var e := _game()
	for n in ["Shock", "Grizzly Bears"]:
		Play.put(e, db, 1, HAND, n)
	_quiet(e)
	_cast(e, "Suppress", [FACE])
	assert_eq([Play.hand(e, 1), _exiled(e, 1).size(), _exiled(e, 1).all(func(o: GameObject) -> bool: return o.face_down)], [0, 2, true])
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(_have(e, 1, ["Grizzly Bears"]), [0])
	assert_eq(_exiled(e, 1).size(), 2)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_exiled(e, 1).size(), 0, "back at their end step")
	assert_eq(_in(e, HAND, 1, ["Shock"]), [1])


func test_the_archimandrite() -> void:
	var e := _game()
	var sage := Play.put(e, db, 0, BF, "The Archimandrite")
	var monk := Play.put(e, db, 0, BF, "Monastery Swiftspear")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	for _i in 7:
		Play.put(e, db, 0, HAND, "Shock")
	var over := Play.hand(e, 0) - 4
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), _pt(e, sage), _pt(e, monk), _pt(e, bear)], [40 + over, [over, 5], [1 + over, 2], [2, 2]])
	assert_true(e.has_keyword(monk, "Vigilance") and not e.has_keyword(bear, "Vigilance"))
	var two := Play.put(e, db, 0, BF, "Monastery Swiftspear")
	_quiet(e)
	var held := Play.hand(e, 0)
	_use(e, sage, 0)
	assert_eq([Play.hand(e, 0) - held, sage.tapped, monk.tapped, two.tapped, bear.tapped], [1, true, true, true, false])


func test_twist_allegiance() -> void:
	var e := _game()
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	var theirs := Play.put(e, db, 1, BF, "Hill Giant")
	theirs.tapped = true
	_quiet(e)
	_cast(e, "Twist Allegiance", [FACE])
	assert_eq([mine.controller_id, theirs.controller_id, theirs.tapped, e.has_keyword(theirs, "Haste"), e.has_keyword(mine, "Haste")], [1, 0, false, true, true])
	assert_eq(Play.combat(e, [theirs]), "")
	assert_eq(Play.life(e, 1), 37)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq([mine.controller_id, theirs.controller_id], [0, 1])


func test_vox() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Island", 4)
	_quiet(e)
	_cast(e, "Võx, Child of the Collective")
	for want in [3, 4]:
		var before := _tapped(e)
		_cast(e, "Juggernaut")
		assert_eq(_tapped(e) - before, want, "only the next one")
	var was := _tapped(e)
	_cast(e, "H.M.S. Bounty, Unlikely Timeship")
	assert_eq(_tapped(e) - was, 4, "and the next Spacecraft")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	was = _tapped(e)
	_cast(e, "Juggernaut")
	assert_eq(_tapped(e) - was, 3, "again in your first main phase")


func test_worms_of_the_earth() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Worms of the Earth")
	_quiet(e)
	var act := GameAction.new()
	act.kind = GameAction.Kind.PLAY_LAND
	act.player_id = 0
	act.object_id = Play.put(e, db, 0, HAND, "Forest").object_id
	assert_true(not e.submit(act).ok, "no land plays")
	Play.put(e, db, 0, LIBRARY, "Forest")
	_cast(e, "Rampant Growth")
	assert_eq(e.state.zones.get_zone(BF).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == 0).size(), 21, "nor any other way")
	assert_eq(_have(e, 0, ["Worms of the Earth"]), [1])
	e.interactive_seats = [0]
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	var lands: int = e.state.zones.get_zone(BF).object_ids.size()
	assert_eq(_have(e, 0, ["Worms of the Earth"]), [0])
	assert_eq([Play.life(e, 1), Play.life(e, 0), lands], [35, 40, 40], "the rival pays first, in their own upkeep")


func test_admiral_beckett_brass() -> void:
	for n in [2, 3]:
		var e := _game()
		var crew := [Play.put(e, db, 0, BF, "Admiral Beckett Brass")]
		for _i in n - 1:
			crew.append(Play.put(e, db, 0, BF, "Kitesail Freebooter"))
		Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		assert_eq(_pt(e, crew[1]), [2, 3])
		assert_eq(Play.combat(e, crew), "")
		Play.to_step(e, EngineEnums.Step.END)
		Play.resolve(e)
		assert_eq(_have(e, 0, ["Hill Giant"]), [1 if n == 3 else 0], "%d Pirates" % n)


func test_arlinn() -> void:
	var e := _game()
	var a := _level(e, "Arlinn, Voice of the Pack", 7)
	_quiet(e)
	_use(e, a, 0)
	assert_eq(_pt(e, _token(e, 0)), [3, 3])
	_cast(e, "Grizzly Bears")
	assert_eq(_pt(e, Play.on_battlefield(e, 0, "Grizzly Bears")), [2, 2])


func test_blood_lust() -> void:
	for row in [["Colossal Dreadmaw", [10, 2]], ["Grizzly Bears", [6, 1]], ["Serra Angel", [8, 1]], ["Ornithopter", [4, 1]]]:
		var e := _game()
		var o := Play.put(e, db, 0, BF, str(row[0]))
		_quiet(e)
		_cast(e, "Blood Lust", [o.object_id])
		assert_eq(_pt(e, o), row[1], str(row[0]))


func test_capricious_efreet() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Capricious Efreet")
	var foes := [Play.put(e, db, 1, BF, "Hill Giant"), Play.put(e, db, 1, BF, "Serra Angel")]
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	var left: Array = _have(e, 0, ["Capricious Efreet"]) + _have(e, 1, ["Hill Giant", "Serra Angel"])
	assert_eq(int(left[0]) + int(left[1]) + int(left[2]), 2, "one of the three")
	assert_eq(foes.size(), 2)


func test_chiss_goria() -> void:
	var e := _game()
	var king := Play.put(e, db, 0, BF, "Chiss-Goria, Forge Tyrant")
	for _i in 2:
		Play.put(e, db, 0, BF, "Ornithopter")
	_quiet(e)
	_stack(e, 0, ["Juggernaut", "Juggernaut", "Shock", "Grizzly Bears", "Island"])
	assert_eq(Play.combat(e, [king]), "")
	var cards := _exiled(e, 0)
	assert_eq(cards.size(), 5)
	var open := cards.filter(func(o: GameObject) -> bool: return e.can_play_from_exile(0, o))
	assert_eq(open.map(func(o: GameObject) -> String: return Query.called(o)), ["Juggernaut", "Juggernaut"], "artifacts only")
	if open.is_empty():
		return
	var before := _tapped(e)
	var r := Play.cast(e, 0, open[0])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Juggernaut"]), _tapped(e) - before], [[1], 2], "affinity for the two Thopters")
	assert_true(not e.can_play_from_exile(0, open[1]), "an artifact spell")


func test_cocoon() -> void:
	var e := _game()
	var host := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Cocoon", [host.object_id])
	var bag := Play.on_battlefield(e, 0, "Cocoon")
	assert_eq([host.tapped, int(bag.counters.get("pupa", 0))], [true, 3])
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	for left in [2, 1, 0]:
		_next_turn(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		assert_eq([host.tapped, int(bag.counters.get("pupa", 0)), _plus(host)], [true, left, 0])
		_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Cocoon"]), _plus(host), e.has_keyword(host, "Flying"), host.tapped], [[0], 1, true, false])
	Play.to_step(e, EngineEnums.Step.DRAW)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_true(e.has_keyword(host, "Flying"), "for good")


func test_creeping_dread() -> void:
	for mine in ["Shock", "Grizzly Bears"]:
		var e := _game("Shock")
		Play.put(e, db, 0, BF, "Creeping Dread")
		_quiet(e)
		Play.put(e, db, 0, HAND, mine)
		Play.to_step(e, EngineEnums.Step.UPKEEP)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		assert_eq([Play.hand(e, 0), Play.life(e, 0), Play.life(e, 1)], [0, 40, 37 if mine == "Shock" else 40], mine)


func test_dark_suspicions() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Dark Suspicions")
	_quiet(e)
	for _i in 4:
		Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 0, HAND, "Shock")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 37])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 37], "their upkeep only")


func test_doomsday() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	_quiet(e)
	_me(e).life = 31
	_cast(e, "Doomsday")
	assert_eq([e.state.zones.get_zone(LIBRARY, 0).object_ids.size(), Play.life(e, 0), _in(e, GRAVEYARD, 0, ["Serra Angel"])], [5, 15, [0]])


func test_fistful_of_force() -> void:
	for card in ["Colossal Dreadmaw", "Island"]:
		var e := _game()
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		_quiet(e)
		_stack(e, 0, [card])
		_cast(e, "Fistful of Force", [bear.object_id])
		assert_eq([_pt(e, bear), e.has_keyword(bear, "Trample")], [[6, 6], true] if card != "Island" else [[4, 4], false], card)


func test_garnet() -> void:
	var e := _game()
	var girl := Play.put(e, db, 0, BF, "Garnet, Princess of Alexandria")
	var a := Play.put(e, db, 0, BF, "History of Benalia")
	var b := Play.put(e, db, 0, BF, "History of Benalia")
	_quiet(e)
	a.counters["lore"] = 2
	b.counters["lore"] = 1
	assert_eq(Play.combat(e, [girl], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq(_plus(girl) + int(a.counters.get("lore", 0)) + int(b.counters.get("lore", 0)), 3, "a counter for each")
	assert_true(_plus(girl) >= 1)


func test_hms_bounty() -> void:
	var e := _game()
	var ship := Play.put(e, db, 0, BF, "H.M.S. Bounty, Unlikely Timeship")
	Play.put(e, db, 0, BF, "Great Whale")
	_quiet(e)
	ship.counters["charge"] = 8
	assert_true(e.has_keyword(ship, "Flying") and e.is_creature_now(ship))
	var held := Play.hand(e, 0)
	assert_eq(Play.combat(e, [ship]), "")
	assert_eq([Play.life(e, 1), Play.hand(e, 0) - held], [37, 1])
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(e.state.active_player_id, 0, "an extra turn")
	assert_eq(Play.combat(e, [ship]), "")
	assert_eq(Play.life(e, 1), 34)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(e.state.active_player_id, 1, "just the one")


func test_jetfire() -> void:
	var e := _game()
	var bot := Play.put(e, db, 0, BF, "Jetfire, Ingenious Scientist")
	var jug := Play.put(e, db, 0, BF, "Juggernaut")
	jug.counters["+1/+1"] = 3
	_quiet(e)
	_use(e, bot, 0, [ME], {"x": 3})
	assert_eq(_plus(jug), 0)
	var before := _tapped(e)
	_cast(e, "Juggernaut")
	assert_eq(_tapped(e) - before, 1, "three of its four mana")
	assert_true(bot.front_def is CardDefinition, "converted")


func test_leshracs_sigil() -> void:
	for card in ["Grizzly Bears", "Hill Giant"]:
		var e := _game()
		var sigil := Play.put(e, db, 0, BF, "Leshrac's Sigil")
		_quiet(e)
		Play.to_step(e, EngineEnums.Step.UPKEEP)
		Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
		for id in e.state.zones.get_zone(HAND, 1).object_ids.duplicate():
			e.state.zones.move(id, LIBRARY, 1)
		Play.put(e, db, 1, HAND, "Lava Axe")
		_they_cast(e, card)
		assert_eq(_in(e, GRAVEYARD, 1, ["Lava Axe"]), [1 if card == "Grizzly Bears" else 0], card)
		if card == "Hill Giant":
			_use(e, sigil, 0)
			assert_eq(_in(e, HAND, 0, ["Leshrac's Sigil"]), [1])


func test_meandering_towershell() -> void:
	var e := _game()
	var shell := Play.put(e, db, 0, BF, "Meandering Towershell")
	_quiet(e)
	assert_eq(Play.combat(e, [shell]), "")
	assert_eq([Play.life(e, 1), _in(e, EXILE, 0, ["Meandering Towershell"])], [40, [1]])
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(_in(e, EXILE, 0, ["Meandering Towershell"]), [1], "not in their turn")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.combat(e, []), "")
	var back := Play.on_battlefield(e, 0, "Meandering Towershell")
	assert_true(back != null and back.tapped)
	assert_eq(Play.life(e, 1), 35, "it was attacking, and its ability didn't trigger again")


func test_mission_briefing() -> void:
	var e := _game()
	var bolt := Play.put(e, db, 0, GRAVEYARD, "Lightning Bolt")
	var bear := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Mission Briefing")
	assert_eq([e.kw.affordable_options(0, bolt).size(), e.kw.affordable_options(0, bear).size()], [1, 0])
	var r := Play.cast(e, 0, bolt, [FACE], (e.kw.affordable_options(0, bolt)[0]["extra"] as Dictionary).duplicate())
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), _in(e, EXILE, 0, ["Lightning Bolt"])], [37, [1]])


func test_nowhere_to_run() -> void:
	var e := _game()
	var bogle := Play.put(e, db, 1, BF, "Slippery Bogle")
	var elf := Play.put(e, db, 1, BF, "Fractal Tender")
	_quiet(e)
	assert_true(not Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [bogle.object_id]).ok, "hexproof")
	e = _game()
	bogle = Play.put(e, db, 1, BF, "Slippery Bogle")
	elf = Play.put(e, db, 1, BF, "Fractal Tender")
	_quiet(e)
	_cast(e, "Nowhere to Run")
	assert_eq(_have(e, 1, ["Slippery Bogle", "Fractal Tender"]).count(0), 1, "-3/-3 on one of them")
	var mine := _game()
	bogle = Play.put(mine, db, 1, BF, "Slippery Bogle")
	elf = Play.put(mine, db, 1, BF, "Fractal Tender")
	Play.put(mine, db, 0, BF, "Nowhere to Run")
	_quiet(mine)
	_cast(mine, "Shock", [bogle.object_id])
	assert_eq(_have(mine, 1, ["Slippery Bogle"]), [0])
	var before := _tapped(mine)
	_cast(mine, "Lightning Bolt", [elf.object_id])
	assert_eq([_have(mine, 1, ["Fractal Tender"]), _tapped(mine) - before], [[0], 1], "no ward")


func test_phyrexian_splicer() -> void:
	var e := _game()
	var tool := Play.put(e, db, 0, BF, "Phyrexian Splicer")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_use(e, tool, 0, [angel.object_id, bear.object_id])
	assert_eq([e.has_keyword(angel, "Flying"), e.has_keyword(bear, "Flying")], [false, true])
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq([e.has_keyword(angel, "Flying"), e.has_keyword(bear, "Flying")], [true, false])


func test_reflecting_mirror() -> void:
	var e := _game()
	var glass := Play.put(e, db, 0, BF, "Reflecting Mirror")
	_quiet(e)
	var bolt := _they_start(e, "Lightning Bolt", [ME])
	assert_true(not Play.activate(e, 0, glass, Play.ability(glass, &"ACTIVATED", 0), [bolt], {"x": 3}).ok, "X has to be twice its mana value")
	e = _game()
	glass = Play.put(e, db, 0, BF, "Reflecting Mirror")
	_quiet(e)
	bolt = _they_start(e, "Lightning Bolt", [ME])
	_use(e, glass, 0, [bolt], {"x": 2})
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 37])


func test_shallow_grave() -> void:
	var e := _game()
	_quiet(e)
	for n in ["Hill Giant", "Savannah Lions", "Lava Axe"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	_cast(e, "Shallow Grave")
	assert_eq(_have(e, 0, ["Hill Giant", "Savannah Lions"]), [0, 1], "the top creature card")
	var cat := Play.on_battlefield(e, 0, "Savannah Lions")
	assert_true(cat != null and e.has_keyword(cat, "Haste"))
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_in(e, EXILE, 0, ["Savannah Lions"]), [1])


func test_spiteful_repossession() -> void:
	var e := _game()
	Play.lands(e, db, 1, "Forest", 3)
	_quiet(e)
	_cast(e, "Spiteful Repossession")
	assert_eq([Play.life(e, 1), Play.tokens(e, 0)], [37, 3])
	_cast(e, "Spiteful Repossession")
	assert_eq([Play.life(e, 1), Play.tokens(e, 0)], [34, 6], "the Treasures aren't lands")


func test_suppressor_skyguard() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Suppressor Skyguard").tapped = true
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.combat(e, [foe]), "")
	assert_eq(Play.life(e, 0), 37, "with two players there is no other opponent")


func test_the_dragon_kami_reborn() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Serra Angel", "Serra Angel", "Serra Angel", "Island", "Serra Angel", "Serra Angel", "Serra Angel"])
	_cast(e, "The Dragon-Kami Reborn")
	var hidden := _exiled(e, 0)
	assert_eq([Play.life(e, 0), hidden.size()], [42, 1])
	if hidden.is_empty():
		return
	assert_eq([(hidden[0] as GameObject).face_down, int((hidden[0] as GameObject).counters.get("hatching", 0))], [true, 1])
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(_exiled(e, 0).size(), 2)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	var egg := Play.on_battlefield(e, 0, "Dragon-Kami's Egg")
	assert_true(egg != null, "transformed")
	if egg == null:
		return
	e.destroy_permanent(egg)
	e.process_zone_events()
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Serra Angel"]), _exiled(e, 0).size()], [[1], 1], "a creature card hatches")


func test_tyrant_of_discord() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Tyrant of Discord")
	assert_eq(e.state.zones.get_zone(BF).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == 1 \
		and Query._matches(e.state.objects[id], e.state.objects[id], {"type": "land"})).size(), 19, "until a land goes")


func test_wasp() -> void:
	var e := _game()
	var bug := Play.put(e, db, 0, BF, "Wasp, Shrinking Savior")
	var foe := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	var held := Play.hand(e, 0)
	assert_eq(Play.combat(e, [bug], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq([_pt(e, foe), Play.hand(e, 0) - held], [[-1, 2], 1])
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(_pt(e, foe), [-1, 2], "until your next turn")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(_pt(e, foe), [2, 2])


func test_yarus() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Yarus, Roar of the Old Gods")
	_quiet(e)
	var hog := _face_down(e, "Battering Craghorn", "morph")
	assert_true(e.has_keyword(hog, "Haste"))
	var held := Play.hand(e, 0)
	assert_eq(Play.combat(e, [hog]), "")
	assert_eq([Play.life(e, 1), Play.hand(e, 0) - held], [38, 1])
	e.destroy_permanent(hog)
	e.process_zone_events()
	Play.resolve(e)
	var back := Play.on_battlefield(e, 0, "Battering Craghorn")
	assert_true(back != null and not back.face_down, "back, and face up")
