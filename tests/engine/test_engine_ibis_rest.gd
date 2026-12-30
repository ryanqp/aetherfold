@tool
extends McpTestSuite
## The rules of IbisWords and IbisEffects on real cards, third part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Beseech the Mirror", "Emergent Ultimatum", "The Five Doctors", "Dargo, the Shipwrecker", "Chira, All In", "Desperate Gambit", "Firebender Ascension",
	"Kaya, Spirits' Justice", "Noble Heritage", "Mari, the Killing Quill", "Agrus Kos, Eternal Soldier", "Share the Spoils", "Taskmaster, Mercenary Mimic",
	"Niv-Mizzet, Guildpact", "Odric, Blood-Cursed", "Selenia, the Cursed Heart", "Craig Boone, Novac Guard", "Uldaros Theorix", "Kotis, the Fangkeeper", "Jailbreak",
	"Shape Anew", "Mass Polymorph", "Magus of the Mind", "Quintorius, Loremaster", "Gale, Waterdeep Prodigy", "Rona, Herald of Invasion", "Nashi, Moon Sage's Scion",
	"Rayami, First of the Fallen", "Desdemona, Freedom's Edge"]
const BODIES := [
	"Aquamorph Entity", "Bonesplitter", "Serra Angel", "Grizzly Bears", "Craw Wurm", "Divination", "Forest", "The Tenth Doctor", "The Eleventh Doctor", "Goblin Guide",
	"Ingenious Skaab", "Audacious Thief", "Hill Giant", "Isamaru, Hound of Konda", "Shock", "Elvish Herder", "Watchwolf", "Boros Recruit", "Swamp", "Rod of Ruin",
	"Vigilance", "Mountain", "Island", "Plains"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_ibis_rest"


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


func test_aquamorph_entity_by_hand() -> void:
	var e := _game()
	_quiet(e)
	var it := _face_down(e, "Aquamorph Entity", "morph")
	e.interactive_seats = [0]
	_act(e, it, "turn_up", _say(["1/5"]))
	assert_eq([it.face_down, _pt(e, it), it.zone], [false, [1, 5], BF], "a person's own choice")


func test_beseech_the_mirror() -> void:
	for bargains in [true, false]:
		var e := _game()
		Play.put(e, db, 0, BF, "Bonesplitter")
		_quiet(e)
		_stack(e, 0, ["Serra Angel", "Grizzly Bears"])
		e.interactive_seats = [0]
		_cast(e, "Beseech the Mirror", [], {"bargain": true} if bargains else {}, _take(["Grizzly Bears"]))
		assert_eq([_have(e, 0, ["Grizzly Bears", "Bonesplitter"]), _in(e, HAND, 0, ["Grizzly Bears"])], [[1, 0], [0]] if bargains else [[0, 1], [1]])


func test_beseech_too_dear() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Bonesplitter")
	_quiet(e)
	_stack(e, 0, ["Serra Angel"])
	e.interactive_seats = [0]
	_cast(e, "Beseech the Mirror", [], {"bargain": true}, _take(["Serra Angel"]))
	assert_eq([_have(e, 0, ["Serra Angel"]), _in(e, HAND, 0, ["Serra Angel"])], [[0], [1]], "five mana is too much to cast it")


func test_emergent_ultimatum() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Craw Wurm", "Serra Angel", "Divination"])
	_cast(e, "Emergent Ultimatum")
	var done: int = _have(e, 0, ["Craw Wurm", "Serra Angel"])[0] + _have(e, 0, ["Craw Wurm", "Serra Angel"])[1] + (1 if Play.hand(e, 0) > 0 else 0)
	assert_eq([done, _in(e, EXILE, 0, ["Emergent Ultimatum", "Craw Wurm", "Serra Angel", "Divination"])], [2, [1, 0, 0, 0]], "two of the three are cast")


func test_the_five_doctors() -> void:
	for kicked in [false, true]:
		var e := _game()
		Play.lands(e, db, 0, "Forest", 4)
		Play.put(e, db, 0, GRAVEYARD, "The Tenth Doctor")
		_quiet(e)
		_stack(e, 0, ["The Eleventh Doctor", "Craw Wurm"])
		_cast(e, "The Five Doctors", [], {"kicks": 1} if kicked else {})
		assert_eq([_in(e, HAND, 0, ["The Tenth Doctor", "The Eleventh Doctor"]), _have(e, 0, ["The Tenth Doctor", "The Eleventh Doctor"])], [[0, 0], [1, 1]] if kicked else [[1, 1], [0, 0]])


func test_dargo() -> void:
	var e := _game()
	var one := Play.put(e, db, 0, BF, "Bonesplitter")
	var two := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.state.zones.sacrifice(one.object_id)
	e.process_zone_events()
	var card := Play.put(e, db, 0, HAND, "Dargo, the Shipwrecker")
	var r := Play.cast(e, 0, card)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Dargo, the Shipwrecker"]), _tapped(e)], [[1], 5], "{2} less for the axe %d" % two.object_id)


func test_dargo_cost() -> void:
	var e := _game()
	var one := Play.put(e, db, 0, BF, "Bonesplitter")
	var two := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	var card := Play.put(e, db, 0, HAND, "Dargo, the Shipwrecker")
	var r := Play.cast(e, 0, card, [], {"add": true, "add_n": 2, "cost_picks": {"0": [one.object_id, two.object_id]}})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Dargo, the Shipwrecker", "Bonesplitter", "Grizzly Bears"]), _tapped(e)], [[1, 0, 0], 3], "{4} less for two")


func test_chira() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Chira, All In")
	_quiet(e)
	Play.put(e, db, 0, HAND, "Craw Wurm")
	e.state.rng.setup(3)
	_cast(e, "Desperate Gambit")
	assert_true(Play.tokens(e, 0) > 0, "a coin was flipped: a Treasure")


func test_firebender_ascension() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Firebender Ascension")
	assert_eq(Play.tokens(e, 0), 1)
	var it := Play.on_battlefield(e, 0, "Firebender Ascension")
	it.counters["quest"] = 3
	Play.put(e, db, 0, BF, "Goblin Guide")
	var scholar := Play.put(e, db, 0, BF, "Ingenious Skaab")
	var lion := Play.put(e, db, 0, BF, "Audacious Thief")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var before := Play.hand(e, 0)
	_hits(e, lion)
	assert_eq([Play.hand(e, 0) - before, int(it.counters["quest"])], [2, 4], "its attack trigger, twice %d" % scholar.object_id)


func test_kaya() -> void:
	var e := _game()
	var kaya := _level(e, "Kaya, Spirits' Justice", 5)
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_use(e, kaya, 1)
	var ghost := _token_of(e, 0)
	assert_eq(_pt(e, ghost), [1, 1])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_use(e, kaya, 2, [wurm.object_id, giant.object_id])
	assert_eq([_in(e, EXILE, 0, ["Craw Wurm"]), _in(e, EXILE, 1, ["Hill Giant"]), _pt(e, ghost), e.has_keyword(ghost, "Flying")], [[1], [1], [6, 4], true])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_pt(e, ghost), [1, 1])


func test_noble_heritage() -> void:
	var e := _game()
	var chief := Play.put(e, db, 0, BF, "Isamaru, Hound of Konda")
	chief.is_commander = true
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 0, BF, "Noble Heritage")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([_plus(chief), _plus(giant)], [2, 2])
	e.priority.give(e.state, 1)
	var r := Play.cast(e, 1, Play.put(e, db, 1, HAND, "Shock"), [ME])
	assert_false(r.ok and e.state.mode != EngineEnums.EngineMode.CASTING and not (e.state.stack as MagicStack).entries.is_empty(), "protected from that player")


func test_mari() -> void:
	var e := _game()
	var mari := Play.put(e, db, 0, BF, "Mari, the Killing Quill")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_dies(e, bears)
	assert_eq(int((_exiled(e, 1)[0] as GameObject).counters.get("hit", 0)), 1)
	assert_true(e.has_keyword(mari, "Deathtouch"), "an Assassin")
	_hits(e, mari)
	assert_eq([int((_exiled(e, 1)[0] as GameObject).counters.get("hit", 0)), Play.hand(e, 0), Play.tokens(e, 0)], [0, 1, 2])


func test_agrus_kos() -> void:
	var e := _game()
	var agrus := Play.put(e, db, 0, BF, "Agrus Kos, Eternal Soldier")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var thief := Play.put(e, db, 0, BF, "Elvish Herder")
	_quiet(e)
	_use(e, thief, 0, [agrus.object_id])
	assert_eq([agrus, bears, thief].map(func(o: GameObject) -> bool: return e.has_keyword(o, "Trample")), [true, true, true])


func test_share_the_spoils() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Grizzly Bears", "Shock"])
	_stack(e, 1, ["Hill Giant"])
	_cast(e, "Share the Spoils")
	assert_eq([_exiled(e, 0).size(), _exiled(e, 1).size()], [1, 1])
	var r := Play.cast(e, 0, _all_of(e, EXILE, 1, "Hill Giant")[0])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Hill Giant"]), _in(e, EXILE, 0, ["Grizzly Bears", "Shock"])], [[1], [1, 1]], "and the next card is exiled")
	assert_false(Play.cast(e, 0, _all_of(e, EXILE, 0, "Grizzly Bears")[0]).ok, "one a turn")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.priority.give(e.state, 1)
	r = Play.cast(e, 1, _all_of(e, EXILE, 0, "Grizzly Bears")[0])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 1, ["Grizzly Bears"]), _exiled(e, 1).size()], [[1], 1], "their turn, their card on top")


func test_taskmaster() -> void:
	for where in ["there", "grave"]:
		var e := _game()
		var it := Play.put(e, db, 0, BF, "Taskmaster, Mercenary Mimic")
		Play.put(e, db, 1, BF if where == "there" else GRAVEYARD, "Serra Angel")
		_quiet(e)
		e.interactive_seats = [0]
		_my_turn(e, EngineEnums.Step.BEGIN_COMBAT, func(d: PlayerDecision) -> Variant:
			var v: Variant = _say(["Serra Angel"]).call(d)
			return false if v == null else v)
		assert_eq([_pt(e, it), Query.called(it), e.has_keyword(it, "Flying"), e.layers.has_subtype(e.state, it, "Mercenary"), e.layers.has_subtype(e.state, it, "Angel")],
			[[4, 4], "Taskmaster, Mercenary Mimic", true, true, false], where)
		_my_turn(e, EngineEnums.Step.UPKEEP, _no())
		assert_eq(_pt(e, it), [3, 5])


func test_niv_mizzet() -> void:
	var e := _game()
	var niv := Play.put(e, db, 0, BF, "Niv-Mizzet, Guildpact")
	for n in ["Watchwolf", "Watchwolf", "Boros Recruit", "Goblin Guide"]:
		Play.put(e, db, 0, BF, n)
	_quiet(e)
	_hits(e, niv, func(d: PlayerDecision) -> Variant: return FACE if d.candidates.has(FACE) else null)
	assert_eq([Play.life(e, 0), 34 - Play.life(e, 1) + Play.hand(e, 0) + Play.hand(e, 1)], [42, 4], "two color pairs")


func test_odric() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Serra Angel")
	Play.put(e, db, 0, BF, "Goblin Guide")
	_quiet(e)
	_cast(e, "Odric, Blood-Cursed")
	assert_eq(Play.tokens(e, 0), 3, "flying, vigilance and haste")


func test_selenia() -> void:
	var e := _game()
	var selenia := Play.put(e, db, 0, BF, "Selenia, the Cursed Heart")
	_quiet(e)
	e.gain_life(0, 3)
	assert_eq(Play.life(e, 0), 46)
	_dies(e, selenia)
	var curse := _named_token(e, 0, "Selenia's Curse")
	assert_true(curse != null, "the Curse")
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 36)


func test_craig_boone() -> void:
	for spares in [true, false]:
		var e := _game()
		var boone := Play.put(e, db, 0, BF, "Craig Boone, Novac Guard")
		var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
		Play.put(e, db, 1, BF, "Hill Giant").damage_marked = 1
		_quiet(e)
		e.interactive_seats = [1]
		assert_eq(Play.combat(e, [boone, bears], {}, EngineEnums.Step.DECLARE_BLOCKERS, func(d: PlayerDecision) -> Variant: return spares if d.kind == &"OPTIONAL_YES_NO" else null), "")
		assert_eq([int(boone.counters.get("quest", 0)), Play.life(e, 1), _have(e, 1, ["Hill Giant"])], [2, 38, [1]] if spares else [2, 40, [0]])


func test_uldaros() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Swamp", 2)
	var ids: Array = [Play.put(e, db, 0, GRAVEYARD, "Bonesplitter").object_id, Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears").object_id, Play.put(e, db, 0, GRAVEYARD, "Divination").object_id]
	_quiet(e)
	_cast(e, "Uldaros Theorix")
	assert_eq([_exiled(e, 0).size(), _have(e, 0, ["Bonesplitter", "Grizzly Bears"]), Play.hand(e, 0)], [3, [1, 1], 2], str(ids.size()))


func test_kotis() -> void:
	var e := _game()
	var kotis := Play.put(e, db, 0, BF, "Kotis, the Fangkeeper")
	_quiet(e)
	_stack(e, 1, ["Grizzly Bears", "Craw Wurm"])
	_hits(e, kotis)
	assert_eq([_have(e, 0, ["Grizzly Bears", "Craw Wurm"]), _in(e, EXILE, 1, ["Craw Wurm"])], [[1, 0], [1]])


func test_jailbreak() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Jailbreak", [giant.object_id])
	assert_eq([_have(e, 1, ["Hill Giant"]), _have(e, 0, ["Grizzly Bears", "Craw Wurm"])], [[1], [1, 0]])


func test_shape_anew() -> void:
	var e := _game()
	var axe := Play.put(e, db, 0, BF, "Bonesplitter")
	_quiet(e)
	_stack(e, 0, ["Shock", "Rod of Ruin"])
	_cast(e, "Shape Anew", [axe.object_id])
	assert_eq([_have(e, 0, ["Rod of Ruin", "Bonesplitter"]), _in(e, LIBRARY, 0, ["Shock"])], [[1, 0], [1]])


func test_mass_polymorph() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Goblin Guide")
	_quiet(e)
	_stack(e, 0, ["Shock", "Craw Wurm", "Shock", "Serra Angel", "Hill Giant"])
	_cast(e, "Mass Polymorph")
	assert_eq([_have(e, 0, ["Craw Wurm", "Serra Angel", "Hill Giant", "Grizzly Bears"]), _exiled(e, 0).size()], [[1, 1, 0, 0], 2])


func test_magus_of_the_mind() -> void:
	var e := _game("Grizzly Bears")
	var magus := Play.put(e, db, 0, BF, "Magus of the Mind")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	_use(e, magus, 0)
	assert_eq(_exiled(e, 0).size(), 2)
	var before := _tapped(e)
	for _i in 2:
		var r := Play.cast(e, 0, _exiled(e, 0)[0])
		assert_true(r.ok, r.error)
		Play.resolve(e)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _tapped(e)], [[2], before])


func test_quintorius() -> void:
	var e := _game()
	var quint := Play.put(e, db, 0, BF, "Quintorius, Loremaster")
	Play.put(e, db, 0, GRAVEYARD, "Divination")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_in(e, EXILE, 0, ["Divination"]), Play.tokens(e, 0)], [[1], 1])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_use(e, quint, 0, [_all_of(e, EXILE, 0, "Divination")[0].object_id])
	var hand := Play.hand(e, 0)
	var r := Play.cast(e, 0, _all_of(e, EXILE, 0, "Divination")[0])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([Play.hand(e, 0) - hand, _in(e, LIBRARY, 0, ["Divination"]), Play.tokens(e, 0)], [2, [1], 0])


func test_gale() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Gale, Waterdeep Prodigy")
	Play.put(e, db, 0, GRAVEYARD, "Divination")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	assert_eq([_in(e, EXILE, 0, ["Divination"]), Play.hand(e, 0), _tapped(e), _in(e, GRAVEYARD, 0, ["Shock"])], [[1], 2, 4, [1]])


func test_rona_back() -> void:
	var e := _game()
	var rona := Play.put(e, db, 0, BF, "Rona, Herald of Invasion")
	_quiet(e)
	Play.lands(e, db, 0, "Swamp", 2)
	_use(e, rona, 1)
	assert_eq(_pt(e, rona), [5, 5])
	Play.put(e, db, 1, HAND, "Craw Wurm")
	e.damage_object(Play.put(e, db, 1, BF, "Hill Giant"), rona, 1)
	e.process_zone_events()
	Play.resolve(e)
	assert_eq([Play.hand(e, 1), _have(e, 0, ["Craw Wurm"])], [0, [1]])


func test_nashi() -> void:
	var e := _game()
	var nashi := Play.put(e, db, 0, BF, "Nashi, Moon Sage's Scion")
	_quiet(e)
	_stack(e, 0, ["Grizzly Bears"])
	_stack(e, 1, ["Hill Giant"])
	_hits(e, nashi)
	var r := Play.cast(e, 0, _all_of(e, EXILE, 1, "Hill Giant")[0])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Hill Giant"]), Play.life(e, 0), _tapped(e)], [[1], 36, 1])
	assert_false(Play.cast(e, 0, _all_of(e, EXILE, 0, "Grizzly Bears")[0]).ok, "only one of them")


func test_rayami() -> void:
	var e := _game()
	var rayami := Play.put(e, db, 0, BF, "Rayami, First of the Fallen")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	assert_false(e.has_keyword(rayami, "Flying"))
	_dies(e, angel)
	assert_eq([_in(e, EXILE, 1, ["Serra Angel"]), e.has_keyword(rayami, "Flying"), e.has_keyword(rayami, "Vigilance"), e.has_keyword(rayami, "Trample")], [[1], true, true, false])


func test_desdemona() -> void:
	var e := _game()
	var des := Play.put(e, db, 0, BF, "Desdemona, Freedom's Edge")
	for n in ["Grizzly Bears", "Shock", "Divination"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	_quiet(e)
	_hits(e, des)
	var r := Play.cast(e, 0, _all_of(e, GRAVEYARD, 0, "Grizzly Bears")[0], [], {"mode": "escape"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _exiled(e, 0).size()], [[1], 2])
