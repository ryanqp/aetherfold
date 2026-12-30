@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, second part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Esix, Fractal Bloom", "Mirrormind Crown", "Stridehangar Automaton", "Dawnhand Dissident", "Keranos, God of Storms", "Eye for an Eye", "Superior Spider-Man",
	"The Skullspore Nexus", "Petals of Insight", "Puppet Master", "Necrotic Plague", "Gift of Immortality", "Approach of the Second Sun", "Settle the Wreckage",
	"Talara's Bane", "Mana Clash", "Druid Class", "Kaima, the Fractured Calm", "Lord of the Void", "Worldpurge", "Angry Mob", "Animal Friend", "Augusta, Order Returned",
	"Avacyn's Judgment", "Aurelia's Fury", "Hedron Alignment", "Sanctuary Warden", "Sigardian Zealot", "Gimli, Mournful Avenger", "Lesser Werewolf", "Musician",
	"Notorious Throng", "Seraphic Greatsword", "Vulpine Harvester", "Wall of Caltrops"]
const BODIES := [
	"Hill Giant", "Raise the Alarm", "Grizzly Bears", "Strike It Rich", "Colossal Dreadmaw", "Shock", "Lightning Bolt", "Day of Judgment", "Plains", "Island",
	"Serra Angel", "Forest", "Pacifism", "Bonesplitter", "Vigilance", "Solemn Simulacrum", "Wall of Stone", "Mountain", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_swift_more"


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


func test_esix() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Esix, Fractal Bloom")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Raise the Alarm", [], {}, _say(["Hill Giant"]))
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Hill Giant"])], [2, [2]])
	_cast(e, "Raise the Alarm", [], {}, _say(["Hill Giant"]))
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Hill Giant"])], [4, [2]], "only the first tokens of the turn")


func test_mirrormind_crown() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_wear(e, "Mirrormind Crown", bear)
	_quiet(e)
	_cast(e, "Raise the Alarm")
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Grizzly Bears"])], [2, [3]])
	_cast(e, "Raise the Alarm")
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Grizzly Bears"])], [4, [3]])


func test_stridehangar_automaton() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Stridehangar Automaton")
	_quiet(e)
	_cast(e, "Strike It Rich")
	assert_eq(Play.tokens(e, 0), 2, "the Treasure and a Thopter")
	_cast(e, "Raise the Alarm")
	assert_eq(Play.tokens(e, 0), 4, "Soldiers aren't artifacts")


func test_dawnhand_dissident() -> void:
	var e := _game()
	var elf := Play.put(e, db, 0, BF, "Dawnhand Dissident")
	var maw := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	var bear := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	maw.counters["+1/+1"] = 3
	e.interactive_seats = [0]
	_use(e, elf, 1, [bear.object_id], {}, _say(["Colossal Dreadmaw"]))
	assert_eq(_in(e, EXILE, 0, ["Grizzly Bears"]), [1])
	var before := 0
	for n in maw.counters.values():
		before += int(n)
	var card: GameObject = _exiled(e, 0)[0]
	var ways: Array = e.kw.affordable_options(0, card)
	assert_eq(ways.size(), 1, str(ways))
	if ways.is_empty():
		return
	e.interactive_seats = []
	var r := Play.cast(e, 0, card, [], (ways[0] as Dictionary).get("extra", {}))
	assert_true(r.ok, r.error)
	Play.resolve(e)
	var after := 0
	for o in [elf, maw]:
		for n in (o as GameObject).counters.values():
			after += int(n)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), before - after], [[1], 3])


func test_keranos() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Keranos, God of Storms")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([Play.hand(e, 0), Play.life(e, 0)], [0, 40], "not on their turn")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([Play.hand(e, 0), Play.life(e, 1)], [2, 40], "a land draws")
	_stack(e, 0, ["Shock"])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([Play.hand(e, 0), Play.life(e, 1)], [3, 37])


func test_eye_for_an_eye() -> void:
	var e := _game()
	_quiet(e)
	_they_start(e, "Lightning Bolt", [ME])
	e.interactive_seats = [0]
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Eye for an Eye"))
	assert_true(r.ok, r.error)
	Play.resolve(e, _say(["Lightning Bolt"]))
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [37, 37])


func test_superior_spider_man() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Superior Spider-Man")
	var man := Play.on_battlefield(e, 0, "Superior Spider-Man")
	if man == null:
		man = Play.on_battlefield(e, 0, "Colossal Dreadmaw")
	assert_true(man != null)
	assert_eq([Query.called(man), _pt(e, man), e.has_keyword(man, "Trample"), _is(man, {"subtype": "Hero"}), _in(e, EXILE, 0, ["Colossal Dreadmaw"])], ["Superior Spider-Man", [4, 4], true, true, [1]])


func test_the_skullspore_nexus() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "The Skullspore Nexus")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Day of Judgment")
	assert_eq(Play.tokens(e, 0), 1)
	assert_eq(_pt(e, _token(e, 0)), [5, 5])


func test_petals_of_insight() -> void:
	var e := _game()
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Petals of Insight", [], {}, _no())
	assert_eq([Play.hand(e, 0), _in(e, GRAVEYARD, 0, ["Petals of Insight"])], [3, [1]])
	_cast(e, "Petals of Insight")
	assert_eq([Play.hand(e, 0), _in(e, HAND, 0, ["Petals of Insight"])], [4, [1]])


func test_puppet_master() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_wear(e, "Puppet Master", bear)
	_quiet(e)
	_cast(e, "Lightning Bolt", [bear.object_id])
	assert_eq(_in(e, HAND, 0, ["Grizzly Bears", "Puppet Master"]), [1, 1])


func test_necrotic_plague() -> void:
	var e := _game()
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Necrotic Plague", [bear.object_id])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	var plague := Play.on_battlefield(e, 0, "Necrotic Plague")
	assert_eq([_in(e, GRAVEYARD, 1, ["Grizzly Bears"]), plague != null], [[1], true])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(_in(e, GRAVEYARD, 0, ["Hill Giant"]), [1], "it moved on")


func test_gift_of_immortality() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_wear(e, "Gift of Immortality", bear)
	_quiet(e)
	_cast(e, "Lightning Bolt", [bear.object_id])
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _in(e, GRAVEYARD, 0, ["Gift of Immortality"])], [[1], [1]])
	Play.to_step(e, EngineEnums.Step.END)
	var gift := Play.on_battlefield(e, 0, "Gift of Immortality")
	assert_true(gift != null)
	assert_eq(gift.attached_to, Play.on_battlefield(e, 0, "Grizzly Bears").object_id)


func test_approach_of_the_second_sun() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Approach of the Second Sun")
	assert_eq(Play.life(e, 0), 47)
	var ids: Array[int] = e.state.zones.get_zone(LIBRARY, 0).object_ids
	assert_eq(Query.called(e.state.objects[ids[6]]), "Approach of the Second Sun")
	Play.lands(e, db, 0, "Plains", 2)
	_cast(e, "Approach of the Second Sun")
	assert_true(_them(e).lost, "the second one wins")


func test_settle_the_wreckage() -> void:
	var e := _game()
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [bear, giant], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	_meanwhile(e, "Settle the Wreckage", [FACE])
	assert_eq([_exiled(e, 1).size(), _have(e, 1, ["Island", "Grizzly Bears", "Hill Giant"])], [2, [6, 0, 0]])


func test_talaras_bane() -> void:
	var e := _game()
	_quiet(e)
	Play.put(e, db, 1, HAND, "Hill Giant")
	Play.put(e, db, 1, HAND, "Serra Angel")
	_cast(e, "Talara's Bane", [FACE])
	assert_eq([Play.life(e, 0), _in(e, GRAVEYARD, 1, ["Serra Angel", "Hill Giant"])], [44, [1, 0]])


func test_mana_clash() -> void:
	var hurt := 0
	for n in 6:
		var e := _game()
		_quiet(e)
		e.state.rng.setup(n * 977 + 3)
		_cast(e, "Mana Clash", [FACE])
		assert_true((e.state.stack as MagicStack).is_empty(), "it ends")
		hurt += 80 - Play.life(e, 0) - Play.life(e, 1)
	assert_true(hurt > 0)


func test_druid_class() -> void:
	var e := _game()
	var druid := Play.put(e, db, 0, BF, "Druid Class")
	_quiet(e)
	_use(e, druid, 0)
	_use(e, druid, 1)
	var big: Array = e.state.zones.get_zone(BF, 0).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool: return e.is_creature_now(o))
	assert_eq(big.size(), 1)
	if big.size() == 1:
		assert_eq([_pt(e, big[0]), e.has_keyword(big[0], "Haste"), _is(big[0], {"type": "land"})], [[20, 20], true, true])
		var more := Play.put(e, db, 0, HAND, "Forest")
		var r := e.submit(Fixtures.play_land(0, more.object_id))
		assert_true(r.ok, r.error)
		Play.resolve(e)
		assert_eq([_pt(e, big[0]), Play.life(e, 0)], [[21, 21], 41])


func test_kaima() -> void:
	var e := _game()
	var kaima := Play.put(e, db, 0, BF, "Kaima, the Fractured Calm")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_wear(e, "Pacifism", bear)
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	assert_eq([_plus(kaima), bear.goaded_by.is_empty(), giant.goaded_by.is_empty()], [1, false, true])


func test_lord_of_the_void() -> void:
	var e := _game()
	var lord := Play.put(e, db, 0, BF, "Lord of the Void")
	_quiet(e)
	_stack(e, 1, ["Island", "Hill Giant"])
	assert_eq(Play.combat(e, [lord]), "")
	assert_eq([Play.life(e, 1), _have(e, 0, ["Hill Giant"]), _exiled(e, 1).size()], [33, [1], 6])


func test_worldpurge() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Worldpurge")
	assert_eq([e.state.zones.get_zone(BF, 0).object_ids.size(), Play.hand(e, 0), Play.hand(e, 1)], [0, 7, 7])


func test_angry_mob() -> void:
	var e := _game()
	var mob := Play.put(e, db, 0, BF, "Angry Mob")
	_quiet(e)
	assert_eq(_pt(e, mob), [6, 6])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_pt(e, mob), [2, 2])


func test_animal_friend() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_wear(e, "Animal Friend", bear)
	_wear(e, "Bonesplitter", bear)
	_quiet(e)
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq([Play.tokens(e, 0), _plus(_token(e, 0))], [1, 1], "the sword counts, Animal Friend doesn't")


func test_augusta() -> void:
	var e := _game()
	var augusta := Play.put(e, db, 0, BF, "Augusta, Order Returned")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 1, GRAVEYARD, "Shock")
	_quiet(e)
	assert_eq(Play.combat(e, [augusta]), "")
	assert_eq([_plus(augusta), _exiled(e, 0).size(), _exiled(e, 1).size()], [2, 1, 1])


func test_avacyns_judgment() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Avacyn's Judgment", [FACE])
	assert_eq(Play.life(e, 1), 38)
	e.interactive_seats = [0]
	e.discard_card(0, Play.put(e, db, 0, HAND, "Avacyn's Judgment").object_id)
	var total := [0]
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		if d.kind == &"DISTRIBUTE":
			total[0] = d.total
			return false
		return 3 if d.link.begins_with("x_") else null)
	assert_eq([total[0], Play.life(e, 1)], [3, 35], "X is 3")


func test_aurelias_fury() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Aurelia's Fury", [FACE], {"x": 3})
	assert_eq([Play.life(e, 1), giant.tapped], [37, false])
	e.priority.give(e.state, 1)
	assert_false(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Shock"), [ME]).ok, "no noncreature spells")
	e = _game()
	giant = Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	e.interactive_seats = [0]
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Aurelia's Fury"), [], {"x": 3}).ok)
	while e.state.mode != EngineEnums.EngineMode.AWAITING_DECISION and not (e.state.stack as MagicStack).is_empty():
		e.submit(Fixtures.pass_priority(int(e.state.awaiting.get("player_id", e.state.priority_player_id))))
	var act := GameAction.new()
	act.kind = GameAction.Kind.SUBMIT_DECISION
	act.player_id = 0
	act.extra = {split = {giant.object_id: 3}}
	assert_true(e.submit(act).ok)
	Play.resolve(e)
	assert_eq([giant.tapped, giant.damage_marked], [true, 3])


func test_hedron_alignment() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Hedron Alignment")
	_quiet(e)
	Play.put(e, db, 0, EXILE, "Hedron Alignment")
	Play.put(e, db, 0, GRAVEYARD, "Hedron Alignment")
	_my_turn(e, EngineEnums.Step.UPKEEP)
	assert_false(_them(e).lost, "none in hand")
	Play.put(e, db, 0, HAND, "Hedron Alignment")
	_my_turn(e, EngineEnums.Step.UPKEEP)
	assert_true(_them(e).lost)


func test_sanctuary_warden() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Sanctuary Warden")
	var warden := Play.on_battlefield(e, 0, "Sanctuary Warden")
	assert_eq([int(warden.counters.get("shield", 0)), Play.hand(e, 0), Play.tokens(e, 0)], [1, 1, 1])


func test_sigardian_zealot() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Sigardian Zealot")
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	var grown: Array = _creatures(e, 0).filter(func(o: GameObject) -> bool: return e.has_keyword(o, "Vigilance")).map(func(o: GameObject) -> int: return e.power_of(o))
	grown.sort()
	assert_eq(grown, [5, 6], "one with power 2 and one with power 3")


func _creatures(e: RulesEngine, pid: int) -> Array:
	return e.state.zones.get_zone(BF, 0).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool: return e.is_creature_now(o) and o.controller_id == pid)


func test_gimli() -> void:
	var e := _game()
	var gimli := Play.put(e, db, 0, BF, "Gimli, Mournful Avenger")
	var bears := [Play.put(e, db, 0, BF, "Grizzly Bears"), Play.put(e, db, 0, BF, "Grizzly Bears"), Play.put(e, db, 0, BF, "Grizzly Bears")]
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Lightning Bolt", [bears[0].object_id])
	assert_false(e.has_keyword(gimli, "Indestructible"))
	_cast(e, "Lightning Bolt", [bears[1].object_id])
	assert_eq([_plus(gimli), e.has_keyword(gimli, "Indestructible"), _have(e, 1, ["Hill Giant"])], [2, true, [1]])
	_cast(e, "Lightning Bolt", [bears[2].object_id])
	assert_eq([_plus(gimli), _have(e, 1, ["Hill Giant"])], [3, [0]], "the third time it fights")


func test_lesser_werewolf() -> void:
	var e := _game()
	var wolf := Play.put(e, db, 0, BF, "Lesser Werewolf")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [wolf], {wolf: giant}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	e.priority.give(e.state, 0)
	_use(e, wolf, 0, [giant.object_id])
	assert_eq([_pt(e, wolf), _pt(e, giant)], [[1, 4], [3, 2]])


func test_musician() -> void:
	var e := _game()
	var musician := Play.put(e, db, 0, BF, "Musician")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_use(e, musician, 0, [bear.object_id])
	musician.tapped = false
	_use(e, musician, 0, [bear.object_id])
	assert_eq([int(bear.counters.get("music", 0)), e.layers.abilities_for(e.state, bear).size()], [2, 1])
	e.interactive_seats = [0]
	_my_turn(e, EngineEnums.Step.UPKEEP, _no())
	assert_eq(_in(e, GRAVEYARD, 0, ["Grizzly Bears"]), [1])


func test_notorious_throng() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Shock", [FACE])
	_cast(e, "Notorious Throng")
	assert_eq(Play.tokens(e, 0), 2)


func test_seraphic_greatsword() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_wear(e, "Seraphic Greatsword", bear)
	_quiet(e)
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq([Play.tokens(e, 0), Play.life(e, 1)], [1, 32])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq([Play.tokens(e, 0), Play.life(e, 1)], [1, 28], "they no longer have the most life")


func test_vulpine_harvester() -> void:
	var e := _game()
	var fox := Play.put(e, db, 0, BF, "Vulpine Harvester")
	Play.put(e, db, 0, GRAVEYARD, "Bonesplitter")
	_quiet(e)
	assert_eq(Play.combat(e, [fox]), "")
	assert_eq(_have(e, 0, ["Bonesplitter"]), [1])
	e = _game()
	fox = Play.put(e, db, 0, BF, "Vulpine Harvester")
	Play.put(e, db, 0, GRAVEYARD, "Solemn Simulacrum")
	_quiet(e)
	assert_eq(Play.combat(e, [fox]), "")
	assert_eq(_have(e, 0, ["Solemn Simulacrum"]), [0], "mana value 4, power 3")


func test_wall_of_caltrops() -> void:
	var e := _game()
	var wall := Play.put(e, db, 0, BF, "Wall of Caltrops")
	var stone := Play.put(e, db, 0, BF, "Wall of Stone")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [giant], {giant: [wall, stone]}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	Play.resolve(e)
	assert_true(e.has_keyword(wall, "Banding"))
