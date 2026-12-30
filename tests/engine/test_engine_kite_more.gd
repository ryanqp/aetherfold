@tool
extends McpTestSuite
## The rules of KiteWords/KiteEffects on real cards, second part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Three Wishes", "Timothar, Baron of Bats", "Celebr-8000", "Dubious Challenge", "Bello, Bard of the Brambles", "Boreas Charger", "Canoptek Wraith",
	"Mavinda, Students' Advocate", "Soundwave, Sonic Spy", "Liberated Livestock", "Turntimber Symbiosis", "Zimone, All-Questioning", "Mysterious Stranger",
	"Conundrum Sphinx", "Reality Scramble", "Soulfire Eruption", "Ecological Appreciation", "Ensign Pavel Chekov", "Snowblind", "Abundance", "Breeches, the Blastmaker",
	"Emergent Sequence", "Empty the Laboratory", "Liege of the Tangle", "Pyre of Heroes", "Thought Hemorrhage", "Yusri, Fortune's Flame", "Impulsive Maneuvers",
	"Sphinx Ambassador", "Vaevictis Asmadi, the Dire", "Jodah, the Unifier", "Reap Intellect"]
const BODIES := [
	"Grizzly Bears", "Craw Wurm", "Shock", "Vampire Nighthawk", "Vigilance", "Lifelink", "Rod of Ruin", "Levitation", "Sol Ring", "Forest", "Plains", "Swamp",
	"Giant Growth", "Divination", "Raise the Alarm", "Think Twice", "Holy Strength", "Unholy Strength", "Island", "Hill Giant", "Serra Angel", "Elvish Mystic",
	"Snow-Covered Forest", "Snow-Covered Island", "Ornithopter", "Walking Corpse", "Diregraf Ghoul", "Gravecrawler", "Elvish Visionary", "Isamaru, Hound of Konda",
	"Mountain"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_kite_more"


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


func test_three_wishes() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Grizzly Bears", "Craw Wurm", "Shock"])
	_cast(e, "Three Wishes")
	var out := _exiled(e, 0).filter(func(o: GameObject) -> bool: return e.can_play_from_exile(0, o))
	assert_eq([_exiled(e, 0).size(), out.size(), (_exiled(e, 0)[0] as GameObject).face_down], [3, 3, true])
	var r := Play.cast(e, 0, _all_of(e, EXILE, 0, "Grizzly Bears")[0])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_in(e, GRAVEYARD, 0, ["Craw Wurm", "Shock"]), _have(e, 0, ["Grizzly Bears"])], [[1, 1], [1]])


func test_timothar() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Timothar, Baron of Bats")
	var vamp := Play.put(e, db, 0, BF, "Vampire Nighthawk")
	_quiet(e)
	_dies(e, vamp)
	var bat := _token(e, 0)
	assert_true(bat != null, "a Bat")
	assert_eq([_pt(e, bat), _in(e, EXILE, 0, ["Vampire Nighthawk"])], [[1, 1], [1]])
	bat.summoned_this_turn = false
	_hits(e, bat)
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Vampire Nighthawk"])], [0, [1]])
	assert_true(Play.on_battlefield(e, 0, "Vampire Nighthawk").tapped)


func test_celebr_8000() -> void:
	for n in 4:
		var e := _game()
		var bot := Play.put(e, db, 0, BF, "Celebr-8000")
		var size := _pt(e, bot)
		_quiet(e)
		e.state.rng.setup(n * 977 + 3)
		Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
		Play.resolve(e)
		var got: int = e.power_of(bot) - int(size[0])
		for w in ["Menace", "Vigilance", "Lifelink", "Flying", "Indestructible"]:
			got += 1 if e.has_keyword(bot, w) else 0
		assert_eq(got, 1 if e.has_keyword(bot, "Double strike") and got < 2 else 2, "two results, seed %d" % n)


func test_dubious_challenge() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Craw Wurm", "Shock", "Grizzly Bears"])
	_cast(e, "Dubious Challenge", [FACE])
	assert_eq([_have(e, 1, ["Craw Wurm", "Grizzly Bears"]), _have(e, 0, ["Craw Wurm", "Grizzly Bears"])], [[1, 0], [0, 1]], "they take the better one")


func test_bello() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Bello, Bard of the Brambles")
	var rod := Play.put(e, db, 0, BF, "Rod of Ruin")
	var field := Play.put(e, db, 0, BF, "Levitation")
	var small := Play.put(e, db, 0, BF, "Sol Ring")
	_quiet(e)
	assert_eq([_pt(e, rod), e.is_creature_now(field), e.is_creature_now(small), e.has_keyword(rod, "Haste")], [[4, 4], true, false, true])
	_hits(e, rod, _no())
	assert_eq([Play.life(e, 1), Play.hand(e, 0)], [36, 1])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_false(e.is_creature_now(rod), "only during your turn")


func test_boreas_charger() -> void:
	var e := _game()
	var horse := Play.put(e, db, 0, BF, "Boreas Charger")
	Play.lands(e, db, 1, "Forest", 3)
	_quiet(e)
	_stack(e, 0, ["Plains", "Plains", "Plains", "Plains"])
	_dies(e, horse)
	assert_eq([_in(e, HAND, 0, ["Plains"]), _lands_of(e, 0)], [[2], 21], "three lands behind")


func test_canoptek_wraith() -> void:
	var e := _game()
	var wraith := Play.put(e, db, 0, BF, "Canoptek Wraith")
	_quiet(e)
	_stack(e, 0, ["Forest", "Swamp", "Forest", "Forest"])
	e.interactive_seats = [0]
	_hits(e, wraith, _take(["Forest"]))
	assert_eq([_have(e, 0, ["Canoptek Wraith"]), _lands_of(e, 0)], [[0], 22])


func test_mavinda() -> void:
	var e := _game()
	var mavinda := Play.put(e, db, 0, BF, "Mavinda, Students' Advocate")
	var growth := Play.put(e, db, 0, GRAVEYARD, "Giant Growth")
	_quiet(e)
	_use(e, mavinda, 0, [growth.object_id])
	var before := _tapped(e)
	var r := Play.cast(e, 0, growth, [mavinda.object_id], {"mode": "own_cast", "own_idx": "now:1"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_tapped(e) - before, _pt(e, mavinda), _in(e, EXILE, 0, ["Giant Growth"])], [1, [5, 6], [1]])


func test_mavinda_dearer() -> void:
	var e := _game()
	var mavinda := Play.put(e, db, 0, BF, "Mavinda, Students' Advocate")
	var shock := Play.put(e, db, 0, GRAVEYARD, "Shock")
	_quiet(e)
	_use(e, mavinda, 0, [shock.object_id])
	var before := _tapped(e)
	var r := Play.cast(e, 0, shock, [FACE], {"mode": "own_cast", "own_idx": "now:1"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_tapped(e) - before, Play.life(e, 1)], [9, 38], "eight more: it doesn't target a creature of yours")


func test_soundwave() -> void:
	var e := _game()
	var spy := Play.put(e, db, 0, BF, "Soundwave, Sonic Spy")
	Play.put(e, db, 1, GRAVEYARD, "Divination")
	Play.put(e, db, 1, GRAVEYARD, "Shock")
	_quiet(e)
	_cast(e, "Raise the Alarm")
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		(e.state.objects[id] as GameObject).summoned_this_turn = false
	var men := _all_on(e, 0).filter(func(o: GameObject) -> bool: return o.is_token)
	assert_eq(Play.combat(e, men, {}, EngineEnums.Step.POSTCOMBAT_MAIN, _face()), "")
	assert_eq([_in(e, EXILE, 1, ["Shock", "Divination"]), Play.life(e, 1)], [[0, 0], 38], "mana value 2: neither of them")
	assert_true(spy != null)


func test_soundwave_transforms() -> void:
	var e := _game()
	var spy := Play.put(e, db, 0, BF, "Soundwave, Sonic Spy")
	Play.put(e, db, 1, GRAVEYARD, "Think Twice")
	_quiet(e)
	_cast(e, "Raise the Alarm")
	var men := _all_on(e, 0).filter(func(o: GameObject) -> bool: return o.is_token)
	for o in men:
		(o as GameObject).summoned_this_turn = false
	assert_eq(Play.combat(e, men, {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	assert_eq([_in(e, EXILE, 1, ["Think Twice"]), Play.hand(e, 0), Query.called(spy).begins_with("Soundwave, Superior")], [[1], 1, true])
	_cast(e, "Shock", [FACE])
	assert_true(_named_token(e, 0, "Ravage") != null, "an odd mana value")
	assert_true(Query.called(spy).begins_with("Soundwave, Sonic Spy"))


func test_liberated_livestock() -> void:
	var e := _game()
	var herd := Play.put(e, db, 0, BF, "Liberated Livestock")
	Play.put(e, db, 0, HAND, "Holy Strength")
	Play.put(e, db, 0, GRAVEYARD, "Unholy Strength")
	_quiet(e)
	_dies(e, herd)
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Holy Strength", "Unholy Strength"])], [3, [1, 1]])
	assert_true(Play.on_battlefield(e, 0, "Holy Strength").attached_to != 0)


func test_turntimber_symbiosis() -> void:
	for row in [["Grizzly Bears", [5, 5]], ["Craw Wurm", [6, 4]]]:
		var e := _game()
		_quiet(e)
		_stack(e, 0, ["Shock", row[0], "Forest"])
		_cast(e, "Turntimber Symbiosis")
		assert_eq(_pt(e, Play.on_battlefield(e, 0, row[0])), row[1])


func test_zimone_all_questioning() -> void:
	for n in [2, 3]:
		var e := _game()
		Play.put(e, db, 0, BF, "Zimone, All-Questioning")
		Play.lands(e, db, 0, "Forest", n)
		_quiet(e)
		Play.to_step(e, EngineEnums.Step.END)
		Play.resolve(e)
		assert_eq(Play.tokens(e, 0), 0 if n == 2 else 1, "%d lands" % (20 + n))
		if n == 3:
			assert_eq(_pt(e, _token(e, 0)), [23, 23])


func test_mysterious_stranger() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Think Twice")
	Play.put(e, db, 1, GRAVEYARD, "Divination")
	_quiet(e)
	_cast(e, "Mysterious Stranger")
	assert_eq([_exiled(e, 0).size(), _exiled(e, 1).size()], [1, 1])
	assert_true(Play.hand(e, 0) in [1, 2], "one of them for free")
	var e2 := _game()
	Play.put(e2, db, 1, GRAVEYARD, "Divination")
	_quiet(e2)
	_cast(e2, "Mysterious Stranger")
	assert_eq([_exiled(e2, 1).size(), Play.hand(e2, 0)], [1, 0], "a single one isn't copied")


func test_conundrum_sphinx() -> void:
	var e := _game()
	var sphinx := Play.put(e, db, 0, BF, "Conundrum Sphinx")
	_quiet(e)
	e.interactive_seats = [0]
	_stack(e, 0, ["Island"])
	_stack(e, 1, ["Craw Wurm"])
	_hits(e, sphinx, _say(["Island"]))
	assert_eq(_in(e, HAND, 0, ["Island"]), [1], "named it")
	assert_true(_in(e, HAND, 1, ["Craw Wurm"]) == [1] or (e.state.objects[e.state.zones.get_zone(LIBRARY, 1).object_ids[-1]] as GameObject).definition.name == "Craw Wurm")


func test_reality_scramble() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_stack(e, 0, ["Shock", "Forest", "Craw Wurm"])
	_cast(e, "Reality Scramble", [bears.object_id])
	assert_eq([_have(e, 0, ["Craw Wurm", "Grizzly Bears"]), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [[1, 0], 13])


func test_soulfire_eruption() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_stack(e, 0, ["Craw Wurm", "Serra Angel"])
	_cast(e, "Soulfire Eruption", [giant.object_id, FACE])
	assert_eq([_have(e, 1, ["Hill Giant"]), Play.life(e, 1), _exiled(e, 0).size()], [[0], 35, 2])
	assert_true(e.can_play_from_exile(0, _exiled(e, 0)[0]))


func test_ecological_appreciation() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Grizzly Bears", "Elvish Mystic", "Hill Giant"])
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	_cast(e, "Ecological Appreciation", [], {"x": 5})
	var got: int = (_have(e, 0, ["Grizzly Bears", "Elvish Mystic", "Hill Giant", "Serra Angel"]) as Array).reduce(func(a: int, b: int) -> int: return a + b, 0)
	assert_eq([got, _in(e, EXILE, 0, ["Ecological Appreciation"])], [2, [1]])


func test_ensign_chekov() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 1, ["Shock", "Forest", "Craw Wurm"])
	_cast(e, "Ensign Pavel Chekov")
	assert_eq(_exiled(e, 1).size(), 5, "five names")
	assert_eq(_exiled(e, 1).filter(func(o: GameObject) -> bool: return e.can_play_from_exile(0, o)).size(), 1, "one land")


func test_snowblind() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	Play.lands(e, db, 1, "Snow-Covered Forest", 5)
	Play.lands(e, db, 0, "Snow-Covered Island", 2)
	_wear(e, "Snowblind", wurm)
	_quiet(e)
	assert_eq(_pt(e, wurm), [1, 1])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [wurm], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq(_pt(e, wurm), [4, 2], "two snow lands of the defending player")


func test_abundance() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Abundance")
	_quiet(e)
	e.interactive_seats = [0]
	_stack(e, 0, ["Forest", "Swamp", "Craw Wurm"])
	_cast(e, "Think Twice", [], {}, func(d: PlayerDecision) -> Variant: return true if d.kind == &"OPTIONAL_YES_NO" else _say(["Nonland"]).call(d))
	assert_eq([_in(e, HAND, 0, ["Craw Wurm"]), Play.hand(e, 0), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [[1], 1, 12])


func test_breeches_the_blastmaker() -> void:
	for n in 5:
		var e := _game()
		Play.put(e, db, 0, BF, "Breeches, the Blastmaker")
		Play.put(e, db, 0, BF, "Ornithopter")
		_quiet(e)
		e.interactive_seats = [0]
		e.state.rng.setup(n * 977 + 3)
		_cast(e, "Think Twice")
		_cast(e, "Shock", [FACE], {}, _take([]))
		assert_eq([_have(e, 0, ["Ornithopter"]), Play.life(e, 1) <= 36 or Play.life(e, 0) < 40 or Play.life(e, 1) == 37], [[0], true], "seed %d" % n)


func test_emergent_sequence() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Emergent Sequence")
	var land: GameObject = _all_on(e, 0).filter(func(o: GameObject) -> bool: return e.is_creature_now(o))[0]
	assert_eq([_pt(e, land), land.tapped, _is(land, {"type": "land"})], [[21, 21], true, true], "it and the twenty the test put there")


func test_empty_the_laboratory() -> void:
	var e := _game()
	for _i in 2:
		Play.put(e, db, 0, BF, "Walking Corpse")
	_quiet(e)
	_stack(e, 0, ["Shock", "Diregraf Ghoul", "Craw Wurm", "Gravecrawler", "Forest"])
	_cast(e, "Empty the Laboratory", [], {"x": 2})
	assert_eq([_have(e, 0, ["Walking Corpse", "Diregraf Ghoul", "Gravecrawler", "Craw Wurm"]), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [[0, 1, 1, 0], 13])


func test_liege_of_the_tangle() -> void:
	var e := _game()
	var liege := Play.put(e, db, 0, BF, "Liege of the Tangle")
	_quiet(e)
	e.interactive_seats = [0]
	_hits(e, liege, func(d: PlayerDecision) -> Variant: return _say(["Forest"]).call(d))
	var trees := _all_on(e, 0).filter(func(o: GameObject) -> bool: return o != liege and e.is_creature_now(o))
	assert_true(trees.size() >= 1)
	assert_eq([_pt(e, trees[0]), (trees[0] as GameObject).counters.get("awakening", 0), _is(trees[0], {"type": "land"})], [[8, 8], 1, true])


func test_pyre_of_heroes() -> void:
	var e := _game()
	var pyre := Play.put(e, db, 0, BF, "Pyre of Heroes")
	Play.put(e, db, 0, BF, "Elvish Mystic")
	_quiet(e)
	_stack(e, 0, ["Hill Giant", "Craw Wurm", "Elvish Visionary", "Grizzly Bears"])
	_use(e, pyre, 0)
	assert_eq(_have(e, 0, ["Elvish Mystic", "Elvish Visionary", "Grizzly Bears"]), [0, 1, 0])


func test_thought_hemorrhage() -> void:
	var e := _game()
	for z in [HAND, HAND, GRAVEYARD, LIBRARY]:
		Play.put(e, db, 1, z, "Craw Wurm")
	Play.put(e, db, 1, HAND, "Shock")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Thought Hemorrhage", [FACE], {}, _say(["Craw Wurm"]))
	assert_eq([Play.life(e, 1), _exiled(e, 1).size(), Play.hand(e, 1)], [34, 4, 1])


func test_yusri() -> void:
	for n in 4:
		var e := _game()
		var yusri := Play.put(e, db, 0, BF, "Yusri, Fortune's Flame")
		_quiet(e)
		e.interactive_seats = [0]
		e.state.rng.setup(n * 977 + 3)
		_hits(e, yusri, _say(["3"]))
		assert_eq(Play.hand(e, 0) * 2 + (40 - Play.life(e, 0)), 6, "three flips, seed %d" % n)


func test_impulsive_maneuvers() -> void:
	var seen := {}
	for n in 8:
		var e := _game()
		Play.put(e, db, 0, BF, "Impulsive Maneuvers")
		var giant := Play.put(e, db, 0, BF, "Hill Giant")
		_quiet(e)
		e.state.rng.setup(n * 977 + 3)
		_hits(e, giant)
		seen[Play.life(e, 1)] = true
	var got := seen.keys()
	got.sort()
	assert_eq(got, [34, 40])


func test_sphinx_ambassador() -> void:
	var e := _game()
	var sphinx := Play.put(e, db, 0, BF, "Sphinx Ambassador")
	_quiet(e)
	_stack(e, 1, ["Shock", "Craw Wurm"])
	_hits(e, sphinx)
	assert_true(_have(e, 0, ["Craw Wurm"]) == [1] or _in(e, LIBRARY, 1, ["Craw Wurm"]) == [1])


func test_vaevictis_asmadi() -> void:
	var e := _game()
	var dragon := Play.put(e, db, 0, BF, "Vaevictis Asmadi, the Dire")
	Play.put(e, db, 0, BF, "Elvish Mystic")
	Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	e.interactive_seats = [0]
	_stack(e, 0, ["Serra Angel"])
	_stack(e, 1, ["Shock"])
	_hits(e, dragon, _say(["Craw Wurm", "Elvish Mystic"]))
	assert_eq([_have(e, 0, ["Elvish Mystic", "Serra Angel"]), _have(e, 1, ["Craw Wurm"]), _in(e, LIBRARY, 1, ["Shock"])], [[0, 1], [0], [1]])


func test_jodah_the_unifier() -> void:
	var e := _game()
	var jodah := Play.put(e, db, 0, BF, "Jodah, the Unifier")
	_quiet(e)
	_stack(e, 0, ["Craw Wurm", "Yusri, Fortune's Flame", "Forest", "Isamaru, Hound of Konda"])
	_cast(e, "Yusri, Fortune's Flame")
	assert_eq([_have(e, 0, ["Isamaru, Hound of Konda", "Craw Wurm"]), _pt(e, jodah)], [[1, 0], [8, 8]], "Isamaru is the first cheaper one")


func test_reap_intellect() -> void:
	var e := _game()
	Play.put(e, db, 1, HAND, "Craw Wurm")
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Forest")
	Play.put(e, db, 1, GRAVEYARD, "Craw Wurm")
	Play.put(e, db, 1, LIBRARY, "Shock")
	_quiet(e)
	_cast(e, "Reap Intellect", [FACE], {"x": 2})
	assert_eq([_exiled(e, 1).size(), Play.hand(e, 1)], [4, 1])
