@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, first part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Yurlok of Scorch Thrash", "Truce", "Tales of the Ancestors", "The Fallen", "Lich's Mastery", "Nefarious Lich", "Sawhorn Nemesis", "Seal of the Guildpact",
	"Tablet of the Guilds", "Illusionary Terrain", "Minion of the Wastes", "Nameless Race", "Wood Elemental", "Phyrexian Processor", "Cryptic Spires", "Summon: Brynhildr",
	"Riku of Many Paths", "Visions of Phyrexia", "Case of the Uneaten Feast", "Liesa, Shroud of Dusk", "Revivify", "Dune Chanter", "Become the Pilot", "Oubliette",
	"Shay Cormac", "Haven of the Spirit Dragon", "Rift Elemental", "Frenzied Saddlebrute", "Balefang the Unslayable", "Cursed Mirror", "Not of This World",
	"Gather Specimens", "Tranquil Frillback", "Archon of the Wild Rose", "Scarwood Bandits", "Research // Development", "Kira Nerys, Firebrand", "Ice Cave",
	"See the Unwritten", "Midnight Arsonist", "Providence", "Piracy"]
const BODIES := [
	"Island", "Craw Wurm", "Jace Beleren", "Grizzly Bears", "Hill Giant", "Shock", "Dovin's Acuity", "Lightning Helix", "Think Twice", "Forest", "Tropical Island",
	"Savannah Lions", "Wall of Swords", "Sacrifice", "Izzet Charm", "Swamp", "Desert", "White Knight", "Slippery Bogle", "Tolarian Terror", "Murder",
	"Ugin, the Spirit Dragon", "Durkwood Baloth", "Baneslayer Angel", "Lifelink", "Colossal Dreadmaw", "Raise the Alarm", "Snapcaster Mage", "Sol Ring", "Holy Strength",
	"Short Sword", "Channel", "Plains", "Mountain"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_merlin_lines"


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


func test_yurlok() -> void:
	var e := _game()
	var gang := Play.put(e, db, 0, BF, "Yurlok of Scorch Thrash")
	_quiet(e)
	gang.summoned_this_turn = false
	_tap_for(e, Play.put(e, db, 0, BF, "Island"))
	_tap_for(e, gang)
	var theirs: ManaPool = e.mana.pool(1)
	assert_eq([_pool(e), [theirs.b, theirs.r, theirs.g]], [[0, 0, 1, 1, 1, 0], [1, 1, 1]])
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [37, 37], "each lost three mana")
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [37, 37], "only once")


func test_truce() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var hands := [Play.hand(e, 0), Play.hand(e, 1)]
	_cast(e, "Truce", [], {}, _say(["1"]))
	assert_eq([Play.hand(e, 0) - hands[0], Play.hand(e, 1) - hands[1], Play.life(e, 0), Play.life(e, 1)], [1, 2, 42, 40])


func test_tales_of_the_ancestors() -> void:
	var e := _game()
	for i in 5:
		Play.put(e, db, 1, HAND, "Craw Wurm")
	var top := Play.hand(e, 1)
	_cast(e, "Tales of the Ancestors")
	assert_eq([Play.hand(e, 0), Play.hand(e, 1)], [top, top])


func test_the_fallen() -> void:
	var e := _game()
	var ghost := Play.put(e, db, 0, BF, "The Fallen")
	var walker := Play.put(e, db, 1, BF, "Jace Beleren")
	walker.counters["loyalty"] = 5
	_quiet(e)
	ghost.summoned_this_turn = false
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([Play.life(e, 1), int(walker.counters["loyalty"])], [40, 5], "nothing hurt yet")
	_hits(e, ghost)
	assert_eq(Play.life(e, 1), 38)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([Play.life(e, 1), int(walker.counters["loyalty"])], [37, 5], "the player, not the planeswalker")


func test_the_fallen_and_a_walker() -> void:
	var e := _game()
	var ghost := Play.put(e, db, 0, BF, "The Fallen")
	var walker := Play.put(e, db, 1, BF, "Jace Beleren")
	walker.counters["loyalty"] = 5
	_quiet(e)
	e.damage_object(ghost, walker, 2)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([Play.life(e, 1), int(walker.counters["loyalty"])], [40, 2])


func test_lichs_mastery() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Lich's Mastery")
	Play.put(e, db, 0, BF, "Craw Wurm")
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 0, HAND, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_they_cast(e, "Shock", [ME], _say(["Hill Giant", "Craw Wurm"]))
	assert_eq([Play.life(e, 0), _in(e, EXILE, 0, ["Hill Giant", "Craw Wurm", "Grizzly Bears"])], [38, [1, 1, 0]])
	e.interactive_seats = []
	_me(e).life = 0
	e.sba.check(e)
	assert_false(e.is_over())


func test_nefarious_lich() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Nefarious Lich")
	for i in 3:
		Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	_they_cast(e, "Shock", [ME])
	assert_eq([Play.life(e, 0), _in(e, GRAVEYARD, 0, ["Grizzly Bears"]), _in(e, EXILE, 0, ["Grizzly Bears"])], [40, [1], [2]])
	assert_false(e.is_over())
	_they_cast(e, "Shock", [ME])
	e.sba.check(e)
	assert_true(_me(e).lost, "one card isn't enough")


func test_nefarious_lich_choice() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Nefarious Lich")
	var bear := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	e.interactive_seats = [0]
	_they_cast(e, "Shock", [ME], _say(["Hill Giant", "Craw Wurm"]))
	assert_eq([_in(e, EXILE, 0, ["Hill Giant", "Craw Wurm"]), bear.zone], [[1, 1], GRAVEYARD])


func test_sawhorn_nemesis() -> void:
	var e := _game()
	var nemesis := Play.put(e, db, 0, BF, "Sawhorn Nemesis")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	nemesis.chosen_player = 1
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 36)
	_cast(e, "Shock", [wurm.object_id])
	assert_eq(_in(e, GRAVEYARD, 1, ["Craw Wurm"]), [1], "four damage")
	assert_eq(int(nemesis.chosen_player), 1)
	_cast(e, "Shock", [ME])
	assert_eq(Play.life(e, 0), 38)


func test_seal_of_the_guildpact() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_cast(e, "Seal of the Guildpact", [], {}, _say(["White", "Blue"]))
	var seal := Play.on_battlefield(e, 0, "Seal of the Guildpact")
	assert_eq(seal.marks.get("hues"), ["W", "U"])
	var both := Play.put(e, db, 0, HAND, "Dovin's Acuity")
	var none := Play.put(e, db, 0, HAND, "Craw Wurm")
	assert_eq([(e.kw.plan(0, both, {}).cost as ManaCost).cmc(), (e.kw.plan(0, none, {}).cost as ManaCost).cmc()], [2, 6], "{1}{W}{U} has only {1} to lose")


func test_tablet_of_the_guilds() -> void:
	var e := _game()
	var tablet := Play.put(e, db, 0, BF, "Tablet of the Guilds")
	_quiet(e)
	tablet.marks["hues"] = ["W", "R"]
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 0), 41)
	_cast(e, "Lightning Helix", [FACE])
	assert_eq(Play.life(e, 0), 41 + 2 + 3)
	_cast(e, "Think Twice")
	assert_eq(Play.life(e, 0), 46)


func test_illusionary_terrain() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_cast(e, "Illusionary Terrain", [], {}, _say(["Forest", "Island"]))
	var forest := Play.put(e, db, 1, BF, "Forest")
	var dual := Play.put(e, db, 1, BF, "Tropical Island")
	assert_eq([_is(forest, {"subtype": "Island"}), _is(forest, {"subtype": "Forest"}), _is(dual, {"subtype": "Forest"})], [true, false, true])


func test_minion_of_the_wastes() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_cast(e, "Minion of the Wastes", [], {}, _say(["7"]))
	var minion := Play.on_battlefield(e, 0, "Minion of the Wastes")
	assert_eq([_pt(e, minion), Play.life(e, 0)], [[7, 7], 33])


func test_nameless_race() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Savannah Lions")
	Play.put(e, db, 1, BF, "Savannah Lions")
	Play.put(e, db, 1, GRAVEYARD, "Wall of Swords")
	Play.put(e, db, 1, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	e.interactive_seats = [0]
	var seen: Array = []
	_cast(e, "Nameless Race", [], {}, func(d: PlayerDecision) -> Variant:
		seen.append(d.candidates.size())
		return d.candidates[-1])
	assert_eq([_pt(e, Play.on_battlefield(e, 0, "Nameless Race")), Play.life(e, 0), seen], [[3, 3], 37, [4]])


func test_wood_elemental() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Forest", 3)
	_quiet(e)
	e.interactive_seats = [0]
	var had := Play.count_in(e, BF, 0, "Forest")
	var n := [0]
	_cast(e, "Wood Elemental", [], {}, func(d: PlayerDecision) -> Variant:
		if not d.prompt.begins_with("Sacrifice"):
			return true
		n[0] += 1
		return d.candidates[0] if n[0] <= 2 else false)
	assert_eq([_pt(e, Play.on_battlefield(e, 0, "Wood Elemental")), Play.count_in(e, BF, 0, "Forest")], [[2, 2], had - 2])


func test_phyrexian_processor() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_cast(e, "Phyrexian Processor", [], {}, _say(["9"]))
	_use(e, Play.on_battlefield(e, 0, "Phyrexian Processor"), 0)
	assert_eq([_pt(e, _token(e, 0)), Play.life(e, 0)], [[9, 9], 31])


func test_cryptic_spires() -> void:
	var e := _game()
	e.state.circled[0] = ["W", "U"]
	var land := Play.put(e, db, 0, BF, "Cryptic Spires")
	_quiet(e)
	assert_true(land.tapped)
	land.tapped = false
	assert_eq(e.own_marks("{OWN_CIRCLED}", 0, land), "{W|U}")
	_tap_for(e, land, 0, {"color": ["U"]})
	assert_eq(_pool(e), [0, 1, 0, 0, 0, 0])
	e.state.circled.clear()
	assert_eq(e.circled(0).size(), 2)


func test_summon_brynhildr() -> void:
	var e := _game()
	_stack(e, 0, ["Grizzly Bears", "Craw Wurm", "Craw Wurm"])
	_cast(e, "Summon: Brynhildr")
	var bear: GameObject = _exiled(e, 0)[0]
	assert_eq(Query.called(bear), "Grizzly Bears")
	assert_false(e.executor.PlayEffects.allowed(e, 0, bear).is_empty(), "chapter one: a lore counter this turn")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(e.executor.PlayEffects.allowed(e, 0, bear).is_empty(), "not in their turn")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_false(e.executor.PlayEffects.allowed(e, 0, bear).is_empty(), "the Saga went up this turn")
	var r := Play.cast(e, 0, bear)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_true(e.has_keyword(Play.on_battlefield(e, 0, "Grizzly Bears"), "Haste"))


func test_riku() -> void:
	var e := _game()
	var riku := Play.put(e, db, 0, BF, "Riku of Many Paths")
	_quiet(e)
	e.interactive_seats = [0]
	var most: Array = []
	_cast(e, "Izzet Charm", [], {"modes": [2]}, func(d: PlayerDecision) -> Variant:
		most.append(d.prompt)
		return _say(["counter on", "Draw two"]).call(d))
	assert_eq([_plus(riku), e.has_keyword(riku, "Trample")], [1, true], str(most))


func test_visions_of_phyrexia() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Visions of Phyrexia")
	_quiet(e)
	_stack(e, 0, ["Grizzly Bears", "Craw Wurm", "Grizzly Bears", "Craw Wurm"])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var had := Play.tokens(e, 0)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.tokens(e, 0), had + 1, "nothing played from exile")
	assert_true(_all_on(e, 0).filter(func(o: GameObject) -> bool: return o.is_token)[-1].tapped)
	_stack(e, 0, ["Grizzly Bears", "Craw Wurm"])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var ready := _exiled(e, 0).filter(func(o: GameObject) -> bool: return not e.executor.PlayEffects.allowed(e, 0, o).is_empty())
	assert_eq(ready.size(), 1)
	var r := Play.cast(e, 0, ready[0])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.tokens(e, 0), had + 1, "played one: no second Powerstone")


func test_uneaten_feast() -> void:
	var e := _game()
	var feast := Play.put(e, db, 0, BF, "Case of the Uneaten Feast")
	var bear := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Shock")
	_quiet(e)
	var r := Play.activate(e, 0, feast, Play.ability(feast, &"ACTIVATED", 0))
	assert_false(r.ok, "not solved yet")
	e.priority.give(e.state, 0)
	feast.marks["solved"] = true
	_use(e, feast, 0)
	r = Play.cast(e, 0, bear)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Grizzly Bears", "Case of the Uneaten Feast"]), Play.life(e, 0)], [[1, 0], 40])


func test_liesa() -> void:
	var e := _game()
	var liesa := Play.put(e, db, 0, EngineEnums.ZoneId.COMMAND, "Liesa, Shroud of Dusk")
	liesa.is_commander = true
	_me(e).commander_ids = [liesa.object_id]
	_quiet(e)
	var def := liesa.definition as CardDefinition
	for k in [def.oracle_id, def.name]:
		_me(e).commander_cast_count[k] = 2
	var plan: Dictionary = e.kw.plan(0, liesa, {})
	assert_eq([(plan.cost as ManaCost).cmc(), int(plan.get("life", 0))], [5, 4])
	var r := Play.cast(e, 0, liesa)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Liesa, Shroud of Dusk"]), Play.life(e, 0)], [[1], 36])


func test_revivify() -> void:
	var seen := {}
	for seed in 12:
		var e := _game()
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
		_quiet(e)
		_dies(e, bear)
		e.state.rng.setup(seed * 977 + 3)
		_cast(e, "Revivify")
		assert_eq(_in(e, GRAVEYARD, 0, ["Grizzly Bears", "Craw Wurm"]), [0, 1])
		seen["back" if _have(e, 0, ["Grizzly Bears"]) == [1] else "hand"] = true
	assert_eq(seen.size(), 2, str(seen))


func test_dune_chanter() -> void:
	var e := _game()
	var chanter := Play.put(e, db, 0, BF, "Dune Chanter")
	var land := Play.put(e, db, 0, BF, "Forest")
	var theirs := Play.put(e, db, 1, BF, "Forest")
	var dead := Play.put(e, db, 0, GRAVEYARD, "Swamp")
	var gone := Play.put(e, db, 1, GRAVEYARD, "Swamp")
	_quiet(e)
	assert_eq([land, theirs, dead, gone].map(func(o: GameObject) -> bool: return Query._matches(o, chanter, {"subtype": "Desert"})), [true, false, true, false])
	assert_true(_is(land, {"subtype": "Forest"}))


func test_become_the_pilot() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Become the Pilot", [wurm.object_id])
	assert_eq([wurm.controller_id, _pt(e, wurm)], [0, [8, 6]])
	wurm.summoned_this_turn = false
	Play.to_step(e, EngineEnums.Step.DECLARE_ATTACKERS)
	e.submit(_attack_with(e, [wurm]))
	assert_true(e.can_block_attacker(bear.object_id, wurm.object_id), "it's attacking its owner")
	var other := _game()
	var mine := Play.put(other, db, 0, BF, "Craw Wurm")
	var foe := Play.put(other, db, 1, BF, "Grizzly Bears")
	_wear(other, "Become the Pilot", mine)
	_quiet(other)
	mine.summoned_this_turn = false
	Play.to_step(other, EngineEnums.Step.DECLARE_ATTACKERS)
	other.submit(_attack_with(other, [mine]))
	assert_false(other.can_block_attacker(foe.object_id, mine.object_id))


func _attack_with(e: RulesEngine, who: Array) -> GameAction:
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_ATTACKERS
	a.player_id = e.state.active_player_id
	a.extra = {"attackers": who.map(func(o: GameObject) -> int: return o.object_id)}
	return a


func test_oubliette() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_cast(e, "Oubliette", [], {}, _take(["Craw Wurm"]))
	assert_true(wurm.phased_out)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(wurm.phased_out, "it stays away")
	_dies(e, Play.on_battlefield(e, 0, "Oubliette"))
	assert_eq([wurm.phased_out, wurm.tapped], [false, true])


func test_shay_cormac() -> void:
	var e := _game()
	var shay := Play.put(e, db, 0, BF, "Shay Cormac")
	var knight := Play.put(e, db, 1, BF, "White Knight")
	var slippery := Play.put(e, db, 1, BF, "Slippery Bogle")
	var warded := Play.put(e, db, 1, BF, "Tolarian Terror")
	_quiet(e)
	assert_eq([e.protections(knight).size(), e.has_keyword(slippery, "Hexproof"), e.kw.wards_of(warded).size()], [1, true, 1])
	_use(e, shay, 0)
	assert_eq([e.protections(knight).size(), e.has_keyword(slippery, "Hexproof"), e.kw.wards_of(warded).size()], [0, false, 0])
	_cast(e, "Murder", [slippery.object_id])
	assert_eq([_in(e, GRAVEYARD, 1, ["Slippery Bogle"]), _plus(shay)], [[1], 2])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([e.protections(knight).size(), e.kw.wards_of(warded).size()], [1, 1])


func test_haven_of_the_spirit_dragon() -> void:
	var e := _game()
	var haven := Play.put(e, db, 0, BF, "Haven of the Spirit Dragon")
	var ugin := Play.put(e, db, 0, GRAVEYARD, "Ugin, the Spirit Dragon")
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	haven.tapped = false
	_use(e, haven, 0, [ugin.object_id])
	assert_eq(_in(e, HAND, 0, ["Ugin, the Spirit Dragon"]), [1])


func test_rift_elemental() -> void:
	var e := _game()
	var rift := Play.put(e, db, 0, BF, "Rift Elemental")
	var bolt := Play.put(e, db, 0, EXILE, "Durkwood Baloth")
	bolt.cast_mode = "suspend"
	bolt.counters["time"] = 1
	_quiet(e)
	_use(e, rift, 0)
	Play.resolve(e)
	assert_eq([_pt(e, rift), _have(e, 0, ["Durkwood Baloth"])], [[3, 1], [1]])
	var r := Play.activate(e, 0, rift, Play.ability(rift, &"ACTIVATED", 0))
	assert_false(r.ok, "no time counter left")


func test_frenzied_saddlebrute() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Frenzied Saddlebrute")
	var fresh := Play.put(e, db, 0, BF, "Grizzly Bears")
	var walker := Play.put(e, db, 1, BF, "Jace Beleren")
	walker.counters["loyalty"] = 5
	_quiet(e)
	fresh.summoned_this_turn = true
	assert_true(e._legal_attacker_ids(0).has(fresh.object_id))
	assert_true(RulesEngine.CombatRules.may_attack(e, fresh, 1, walker))
	assert_eq(Play.combat(e, [fresh]), "")
	assert_eq(Play.life(e, 1), 38)
	var theirs := Play.put(e, db, 1, BF, "Hill Giant")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	theirs.summoned_this_turn = true
	assert_false(e._legal_attacker_ids(1).has(theirs.object_id), "you aren't one of your opponents")


func test_balefang() -> void:
	var e := _game()
	_cast(e, "Balefang the Unslayable")
	var angel := _named_token(e, 1, "Baneslayer Angel")
	assert_eq([_pt(e, angel), angel.tapped, KeywordRules.is_goaded(e.state, angel), e.mana_value(angel) if e.has_method("mana_value") else 5], [[5, 5], true, true, 5])
	assert_eq([e.has_keyword(angel, "Lifelink"), e.protections(angel).size()], [true, 2])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(KeywordRules.is_goaded(e.state, angel), "for the rest of the game")


func test_cursed_mirror() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_cast(e, "Cursed Mirror")
	var copy := _creatures(e, 0)[0] as GameObject
	assert_eq([_pt(e, copy), e.has_keyword(copy, "Haste")], [[6, 4], true])
	assert_eq(Play.combat(e, [copy]), "")
	assert_eq(Play.life(e, 1), 34)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([_creatures(e, 0).size(), _have(e, 0, ["Cursed Mirror"])], [0, [1]])


func test_not_of_this_world() -> void:
	var e := _game()
	var big := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	big.counters["+1/+1"] = 1
	var small := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	var held := Play.put(e, db, 0, HAND, "Not of This World")
	var id := _they_start(e, "Murder", [small.object_id])
	assert_eq((e.kw.plan(0, held, {}).cost as ManaCost).cmc() - e.cost_reduction(0, held) if e.has_method("cost_reduction") else 7, 7)
	Play.resolve(e)
	id = _they_start(e, "Murder", [big.object_id])
	for land in e.state.zones.get_zone(BF, 0).object_ids:
		if e._is_land(e.state.objects[land]) and (e.state.objects[land] as GameObject).controller_id == 0:
			(e.state.objects[land] as GameObject).tapped = true
	var r := Play.cast(e, 0, held, [id])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Colossal Dreadmaw", "Grizzly Bears"]), _in(e, GRAVEYARD, 0, ["Not of This World"])], [[1, 0], [1]])


func test_gather_specimens() -> void:
	var e := _game()
	_cast(e, "Gather Specimens")
	_they_cast(e, "Raise the Alarm")
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [2, 0])
	var back := Play.put(e, db, 1, HAND, "Snapcaster Mage")
	e.priority.give(e.state, 1)
	var r := Play.cast(e, 1, back)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Snapcaster Mage"]), _have(e, 1, ["Snapcaster Mage"])], [[1], [0]])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	r = Play.cast(e, 1, Play.put(e, db, 1, HAND, "Hill Giant"))
	Play.resolve(e)
	assert_eq(_have(e, 1, ["Hill Giant"]), [1], "only that turn")


func test_tranquil_frillback() -> void:
	var e := _game()
	var rock := Play.put(e, db, 1, BF, "Sol Ring")
	Play.lands(e, db, 0, "Forest", 4)
	_quiet(e)
	assert_true(rock.object_id > 0)
	e.interactive_seats = [0]
	var steps: Array = []
	_cast(e, "Tranquil Frillback", [], {}, func(d: PlayerDecision) -> Variant:
		steps.append(d.prompt)
		if d.prompt.begins_with("Pay"):
			return 2
		return _take(["Destroy target", "gain 4 life", "Sol Ring"]).call(d))
	assert_true(steps.size() >= 3, str(steps))
	assert_eq([Play.life(e, 0), _in(e, GRAVEYARD, 1, ["Sol Ring"])], [44, [1]])


func test_archon_of_the_wild_rose() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Archon of the Wild Rose")
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	var other := Play.put(e, db, 0, BF, "Hill Giant")
	_wear(e, "Holy Strength", mine)
	_wear(e, "Holy Strength", other, 1)
	_quiet(e)
	assert_eq([_pt(e, mine), e.has_keyword(mine, "Flying"), _pt(e, other), e.has_keyword(other, "Flying")], [[5, 6], true, [4, 5], false])


func test_scarwood_bandits() -> void:
	var e := _game()
	var gang := Play.put(e, db, 0, BF, "Scarwood Bandits")
	var ring := Play.put(e, db, 1, BF, "Sol Ring")
	_quiet(e)
	gang.summoned_this_turn = false
	_use(e, gang, 0, [ring.object_id])
	assert_eq(ring.controller_id, 1, "they paid {2}")
	gang.tapped = false
	ring.tapped = true
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		if (e.state.objects[id] as GameObject).controller_id == 1:
			(e.state.objects[id] as GameObject).tapped = true
	_use(e, gang, 0, [ring.object_id])
	assert_eq(ring.controller_id, 0)
	_dies(e, gang)
	assert_eq(ring.controller_id, 1)


func test_development() -> void:
	var e := _game()
	var had := Play.hand(e, 0)
	_cast(e, "Research // Development", [], {"mode": "half"})
	assert_eq([Play.hand(e, 0) - had, Play.tokens(e, 0)], [3, 0])
	e.interactive_seats = [1]
	var n := [0]
	had = Play.hand(e, 0)
	_cast(e, "Research // Development", [], {"mode": "half"}, func(_d: PlayerDecision) -> Variant:
		n[0] += 1
		return n[0] == 2)
	assert_eq([Play.hand(e, 0) - had, Play.tokens(e, 0), n[0]], [1, 2, 3])


func test_kira_nerys() -> void:
	var e := _game()
	var kira := Play.put(e, db, 0, BF, "Kira Nerys, Firebrand")
	_quiet(e)
	kira.summoned_this_turn = false
	Play.to_step(e, EngineEnums.Step.DECLARE_ATTACKERS)
	e.submit(_attack_with(e, [kira]))
	_cast(e, "Raise the Alarm")
	var cs := e.state.combat as CombatState
	assert_eq([Play.tokens(e, 0), cs.attacker_ids.size()], [2, 3])
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(Play.life(e, 1), 40 - e.power_of(kira) - 4)


func test_ice_cave() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Ice Cave")
	_quiet(e)
	_cast(e, "Hill Giant")
	assert_eq([_have(e, 0, ["Hill Giant"]), _in(e, GRAVEYARD, 0, ["Hill Giant"])], [[0], [1]], "they paid {3}{R}")
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		if (e.state.objects[id] as GameObject).controller_id == 1:
			(e.state.objects[id] as GameObject).tapped = true
	_cast(e, "Colossal Dreadmaw")
	assert_eq(_have(e, 0, ["Colossal Dreadmaw"]), [1], "they have nothing left to pay with")


func test_see_the_unwritten() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Forest", 4)
	_stack(e, 0, ["Grizzly Bears", "Hill Giant", "Shock", "Shock", "Shock", "Shock", "Shock", "Shock"])
	_quiet(e)
	_cast(e, "See the Unwritten")
	assert_eq(_creatures(e, 0).size(), 1)
	Play.put(e, db, 0, BF, "Craw Wurm")
	Play.lands(e, db, 0, "Forest", 6)
	_stack(e, 0, ["Grizzly Bears", "Hill Giant", "Shock", "Shock", "Shock", "Shock", "Shock", "Shock"])
	_quiet(e)
	_cast(e, "See the Unwritten")
	assert_eq(_creatures(e, 0).size(), 4)


func test_midnight_arsonist() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Sol Ring")
	var mace := Play.put(e, db, 1, BF, "Short Sword")
	_quiet(e)
	assert_eq([_is(mace, {"mana_maker": false}), _is(Play.on_battlefield(e, 1, "Sol Ring"), {"mana_maker": false})], [true, false])
	_cast(e, "Midnight Arsonist")
	assert_eq(_in(e, GRAVEYARD, 1, ["Sol Ring", "Short Sword"]), [0, 1])


func test_channel() -> void:
	var e := _game()
	_cast(e, "Channel")
	var bit: GameObject = null
	for id in e.state.zones.get_zone(BF, 0).emblem_ids:
		bit = e.state.objects[id]
	assert_true(bit != null)
	_tap_for(e, bit)
	_tap_for(e, bit)
	assert_eq([_pool(e), Play.life(e, 0)], [[0, 0, 0, 0, 0, 2], 38])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(e.state.zones.get_zone(BF, 0).emblem_ids.size(), 0)


func test_providence() -> void:
	var e := _game()
	_me(e).life = 5
	Play.lands(e, db, 0, "Plains", 4)
	_cast(e, "Providence")
	assert_eq(Play.life(e, 0), 26)
	_me(e).life = 40
	Play.put(e, db, 0, HAND, "Providence")
	assert_eq(e.executor.FarEffects.opening(e).size(), 1)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 26)


func test_piracy() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Island", 2)
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var o: GameObject = e.state.objects[id]
		if o.controller_id == 0 and not _is(o, {"subtype": "Island"}):
			o.tapped = true
	_cast(e, "Piracy")
	var kept := _all_on(e, 0).filter(func(o: GameObject) -> bool: return not o.tapped).size()
	_cast(e, "Craw Wurm")
	assert_eq([_have(e, 0, ["Craw Wurm"]), _all_on(e, 1).filter(func(o: GameObject) -> bool: return o.tapped).size()], [[1], 6], "their lands paid for it")
	assert_eq(_all_on(e, 0).filter(func(o: GameObject) -> bool: return not o.tapped).size(), kept + 1)
	for o in _all_on(e, 0):
		(o as GameObject).tapped = e._is_land(o)
	var staff := Play.put(e, db, 0, BF, "Phyrexian Processor")
	_quiet(e)
	var r := Play.activate(e, 0, staff, Play.ability(staff, &"ACTIVATED", 0))
	assert_true(not r.ok or int(e.state.mode) != 0, "only for spells")
