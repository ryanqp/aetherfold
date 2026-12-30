@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, third part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Hulking Metamorph", "Mockingbird", "The Mimeoplasm", "Magnetic Mountain", "Sylvan Library", "Scroll Rack", "Forgotten Lore", "Tariff", "Menacing Ogre",
	"Jester's Mask", "Ulalek, Fused Atrocity", "Glava, Five-Advents Mage", "Garth One-Eye", "Gluntch, the Bestower", "Clarion Ultimatum", "Signal the Clans",
	"Eladamri, Korvecdal", "Territorial Hellkite", "Eye of the Storm", "Cosmic Intervention", "Kodama of the East Tree", "Aradesh, the Founder", "Ashnod the Uncaring",
	"Oath of Scholars"]
const BODIES := [
	"Blitz Automaton", "Shock", "Island", "Serra Angel", "Grizzly Bears", "Colossal Dreadmaw", "Air Elemental", "Wall of Air", "Hill Giant", "Lightning Bolt",
	"Llanowar Elves", "Wastes", "Eldrazi Devastator", "Hungering Hydra", "Terror", "Runeclaw Bear", "Benalish Faithbonder", "Bloodrage Brawler", "Goblin Bombardment",
	"Viscera Seer", "Mogg Fanatic", "Rod of Ruin", "Back to Basics", "Command Tower", "Forest", "Arena of the Ancients", "Shipbreaker Kraken", "Intruder Alarm", "Choke",
	"Ancient Silver Dragon", "Abaddon the Despoiler", "Curiosity Crafter", "Vona's Hunger", "Golden Demise", "Tendershoot Dryad", "Mountain", "Plains", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_tern_rest"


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


func test_prototype() -> void:
	var e := _game()
	_cast(e, "Blitz Automaton", [], {"mode": "prototype"})
	var small := Play.on_battlefield(e, 0, "Blitz Automaton")
	assert_eq([_pt(e, small), Array(small.colors_now()), RulesEngine.mana_value(small), e.has_keyword(small, "Haste"), _tapped(e)], [[3, 2], ["R"], 3, true, 3])
	_cast(e, "Shock", [small.object_id])
	var card: GameObject = _all_of(e, GRAVEYARD, 0, "Blitz Automaton")[0]
	assert_eq([(card.definition as CardDefinition).power, RulesEngine.mana_value(card), Array(card.colors_now())], ["6", 7, []], "the whole card again")
	e = _game()
	_cast(e, "Blitz Automaton")
	assert_eq(_pt(e, Play.on_battlefield(e, 0, "Blitz Automaton")), [6, 4])


func test_hulking_metamorph() -> void:
	for small in [true, false]:
		var e := _game()
		Play.lands(e, db, 0, "Island", 4)
		Play.put(e, db, 0, BF, "Serra Angel")
		_quiet(e)
		_cast(e, "Hulking Metamorph", [], {"mode": "prototype"} if small else {})
		var both := _all_of(e, BF, 0, "Serra Angel")
		assert_eq(both.size(), 2)
		var it: GameObject = both.filter(func(o: GameObject) -> bool: return o.printed_def != null)[0]
		assert_eq([_pt(e, it), e.has_keyword(it, "Flying"), _is(it, {"type": "artifact"})], [[3, 3] if small else [7, 7], true, true], str(small))
		e.destroy_permanent(it)
		e.sba.check(e)
		assert_eq([(_all_of(e, GRAVEYARD, 0, "Hulking Metamorph")[0] as GameObject).definition.power], ["7"])


func test_mockingbird() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Mockingbird", [], {"x": 2})
	var bird := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(bird != null, "three mana: not the Angel")
	assert_eq([_pt(e, bird), e.has_keyword(bird, "Flying"), _is(bird, {"subtype": "Bird"}), _is(bird, {"subtype": "Bear"})], [[2, 2], true, true, true])


func test_the_mimeoplasm() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	Play.put(e, db, 1, GRAVEYARD, "Colossal Dreadmaw")
	e.interactive_seats = [0]
	_cast(e, "The Mimeoplasm", [], {}, _say(["Serra", "Colossal"]))
	var ooze := Play.on_battlefield(e, 0, "Serra Angel")
	assert_true(ooze != null)
	assert_eq([_pt(e, ooze), e.has_keyword(ooze, "Flying"), _in(e, EXILE, 0, ["Serra Angel"]), _in(e, EXILE, 1, ["Colossal Dreadmaw"])], [[10, 10], true, [1], [1]])
	e = _game()
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	_cast(e, "The Mimeoplasm")
	assert_eq([_in(e, GRAVEYARD, 0, ["The Mimeoplasm", "Serra Angel"])], [[1, 1]], "one card isn't enough")


func test_magnetic_mountain() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Magnetic Mountain")
	var a := Play.put(e, db, 0, BF, "Air Elemental")
	var b := Play.put(e, db, 0, BF, "Wall of Air")
	var c := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	for o in [a, b, c]:
		(o as GameObject).tapped = true
	e.interactive_seats = [0]
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.DRAW, _yes())
	assert_eq([a.tapped, b.tapped, c.tapped, _tapped(e)], [false, false, false, 8])


func test_sylvan_library() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Sylvan Library")
	Play.put(e, db, 0, HAND, "Hill Giant")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	_stack(e, 0, ["Shock", "Grizzly Bears", "Serra Angel"])
	e.interactive_seats = [0]
	var say := func(d: PlayerDecision) -> Variant:
		if d.link.begins_with("sylvan_"):
			for v in d.candidates:
				if v is int and e.state.objects.has(int(v)) and Query.called(e.state.objects[int(v)]) in ["Shock", "Grizzly Bears"]:
					return v
			return d.prompt.contains("Shock")
		return true
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, say)
	assert_eq([_in(e, HAND, 0, ["Hill Giant", "Shock", "Grizzly Bears", "Serra Angel"]), Play.life(e, 0)], [[1, 1, 0, 1], 36], "Shock was paid for, the Bears went back")


func test_scroll_rack() -> void:
	var e := _game()
	var rack := Play.put(e, db, 0, BF, "Scroll Rack")
	Play.put(e, db, 0, HAND, "Hill Giant")
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	Play.put(e, db, 0, HAND, "Shock")
	_quiet(e)
	_stack(e, 0, ["Serra Angel", "Lightning Bolt"])
	e.interactive_seats = [0]
	_use(e, rack, 0, [], {}, func(d: PlayerDecision) -> Variant: return _say(["Hill Giant", "Grizzly Bears"]).call(d) if d.link.begins_with("reorder") else (_say(["Hill Giant", "Grizzly Bears"]).call(d) if d.info.values().any(func(i: Variant) -> bool: return str(i).contains("Hill") or str(i).contains("Grizzly")) else false))
	assert_eq(_in(e, HAND, 0, ["Hill Giant", "Grizzly Bears", "Shock", "Serra Angel", "Lightning Bolt"]), [0, 0, 1, 1, 1])
	var ids: Array[int] = e.state.zones.get_zone(LIBRARY, 0).object_ids
	assert_eq([Query.called(e.state.objects[ids[0]]), Query.called(e.state.objects[ids[1]])], ["Hill Giant", "Grizzly Bears"])


func test_forgotten_lore() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Shock")
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Forgotten Lore", [FACE], {}, _yes())
	assert_eq([_in(e, HAND, 0, ["Shock", "Serra Angel"]), _tapped(e)], [[0, 1], 2], "Shock was chosen first, then paid for another one")


func test_tariff() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Llanowar Elves")
	Play.put(e, db, 1, BF, "Serra Angel")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0, 1]
	_cast(e, "Tariff", [], {}, func(d: PlayerDecision) -> Variant: return d.player_id == 0)
	assert_eq([_have(e, 0, ["Grizzly Bears", "Llanowar Elves"]), _have(e, 1, ["Serra Angel", "Hill Giant"])], [[1, 1], [0, 1]])


func test_menacing_ogre() -> void:
	var e := _game()
	e.interactive_seats = [0, 1]
	_cast(e, "Menacing Ogre", [], {}, func(d: PlayerDecision) -> Variant: return 7 if d.player_id == 0 else 4)
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return 7 if d.player_id == 0 else 4)
	assert_eq([Play.life(e, 0), Play.life(e, 1), _plus(Play.on_battlefield(e, 0, "Menacing Ogre"))], [33, 40, 2])


func test_jesters_mask() -> void:
	var e := _game()
	var mask := Play.put(e, db, 0, BF, "Jester's Mask")
	mask.tapped = false
	Play.put(e, db, 1, HAND, "Serra Angel")
	Play.put(e, db, 1, HAND, "Shock")
	_quiet(e)
	_stack(e, 1, ["Grizzly Bears", "Hill Giant"])
	e.interactive_seats = [0]
	_use(e, mask, 0, [FACE], {}, _say(["Grizzly Bears", "Hill Giant"]))
	assert_eq([_in(e, HAND, 1, ["Serra Angel", "Shock", "Grizzly Bears", "Hill Giant"]), _in(e, LIBRARY, 1, ["Serra Angel", "Shock"])], [[0, 0, 1, 1], [1, 1]])


func test_ulalek() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Ulalek, Fused Atrocity")
	Play.lands(e, db, 0, "Wastes", 4)
	Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Eldrazi Devastator")
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Eldrazi Devastator"]), [2])


func test_glava() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Glava, Five-Advents Mage")
	_quiet(e)
	_cast(e, "Hungering Hydra", [], {"x": 1})
	Play.resolve(e)
	assert_eq(_plus(Play.on_battlefield(e, 0, "Hungering Hydra")), 5)
	_cast(e, "Hungering Hydra", [], {"x": 1})
	Play.resolve(e)
	assert_eq(_all_of(e, BF, 0, "Hungering Hydra").map(func(o: GameObject) -> int: return _plus(o)).min(), 1, "only once each turn")


func test_garth_one_eye() -> void:
	var e := _game()
	e.cards = db
	var garth := Play.put(e, db, 0, BF, "Garth One-Eye")
	garth.summoned_this_turn = false
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	var say := func(d: PlayerDecision) -> Variant: return "Terror" if d.link == "garth" else (bear.object_id if d.candidates.has(bear.object_id) else null)
	_use(e, garth, 0, [], {}, say)
	Play.resolve(e, say)
	assert_eq([_have(e, 1, ["Grizzly Bears"]), garth.marks.get("garth")], [[0], ["Terror"]])


func test_gluntch() -> void:
	var e := _game()
	var jelly := Play.put(e, db, 0, BF, "Gluntch, the Bestower")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_plus(jelly), Play.hand(e, 0), Play.hand(e, 1), Play.tokens(e, 0) + Play.tokens(e, 1)], [0, 1, 0, 0], "their side is empty: they get nothing, you draw")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	_next_turn(e, EngineEnums.Step.DRAW)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_plus(jelly), 2)


func test_clarion_ultimatum() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Serra Angel")
	_quiet(e)
	_stack(e, 0, ["Grizzly Bears", "Hill Giant", "Serra Angel"])
	_cast(e, "Clarion Ultimatum")
	assert_eq([_have(e, 0, ["Grizzly Bears", "Serra Angel", "Hill Giant"])], [[2, 2, 0]])


func test_signal_the_clans() -> void:
	var e := _game()
	_stack(e, 0, ["Grizzly Bears", "Hill Giant", "Serra Angel"])
	_cast(e, "Signal the Clans")
	var got: Array = _in(e, HAND, 0, ["Grizzly Bears", "Hill Giant", "Serra Angel"])
	assert_eq(int(got[0]) + int(got[1]) + int(got[2]), 1)


func test_eladamri() -> void:
	var e := _game()
	var elf := Play.put(e, db, 0, BF, "Eladamri, Korvecdal")
	elf.summoned_this_turn = false
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Llanowar Elves")
	Play.put(e, db, 0, HAND, "Colossal Dreadmaw")
	_quiet(e)
	_use(e, elf, _all_abilities(elf, "Reveal a card"))
	assert_eq(_have(e, 0, ["Colossal Dreadmaw"]), [1])


## The number of the activated ability with those words.
func _all_abilities(o: GameObject, words: String) -> int:
	var i := 0
	for a in (o.definition as CardDefinition).abilities:
		if (a as Ability).kind == &"ACTIVATED":
			if (a as Ability).text.contains(words):
				return i
			i += 1
	return 0


func test_territorial_hellkite() -> void:
	var e := _game()
	var kite := Play.put(e, db, 0, BF, "Territorial Hellkite")
	_quiet(e)
	kite.summoned_this_turn = false
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_true(e._must_attack(kite))
	assert_eq(Play.combat(e, [kite], {}, EngineEnums.Step.END_COMBAT), "")
	assert_eq(Play.life(e, 1), 34)
	_next_turn(e, EngineEnums.Step.DRAW)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_false(kite.tapped)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_true(kite.tapped, "nobody else to attack")


func test_eye_of_the_storm() -> void:
	var e := _game()
	var eye := Play.put(e, db, 0, BF, "Eye of the Storm")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Lightning Bolt", [FACE], {}, _face())
	Play.resolve(e, _face())
	assert_eq([Play.life(e, 1), _exiled(e, 0).size()], [37, 1], "the card is exiled, a copy is cast")
	_cast(e, "Shock", [FACE], {}, _face())
	Play.resolve(e, _face())
	assert_eq([Play.life(e, 1), eye != null], [32, true], "copies of both")


func test_cosmic_intervention() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Cosmic Intervention")
	_cast(e, "Shock", [bear.object_id])
	assert_eq([_in(e, EXILE, 0, ["Grizzly Bears"]), _in(e, GRAVEYARD, 0, ["Grizzly Bears"])], [[1], [0]])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [1])


func test_kodama() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Kodama of the East Tree")
	_quiet(e)
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	Play.put(e, db, 0, HAND, "Llanowar Elves")
	Play.put(e, db, 0, HAND, "Colossal Dreadmaw")
	_cast(e, "Runeclaw Bear")
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Runeclaw Bear", "Grizzly Bears", "Colossal Dreadmaw", "Llanowar Elves"])], [[1, 1, 0, 0]], "what it puts there doesn't set it off again")


func test_aradesh() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Aradesh, the Founder")
	var vet := Play.put(e, db, 0, BF, "Benalish Faithbonder")
	var bear := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	_quiet(e)
	for o in [vet, bear]:
		(o as GameObject).summoned_this_turn = false
	assert_eq(Play.combat(e, [vet], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq([e.has_keyword(vet, "Double strike"), Play.hand(e, 0), bear.tapped], [true, 1, true])


func test_ashnod() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Ashnod the Uncaring")
	var altar := Play.put(e, db, 0, BF, "Bloodrage Brawler")
	Play.put(e, db, 0, BF, "Goblin Bombardment")
	var seer := Play.put(e, db, 0, BF, "Viscera Seer")
	Play.put(e, db, 0, BF, "Mogg Fanatic")
	_quiet(e)
	assert_true(altar != null and seer != null)
	_use(e, Play.on_battlefield(e, 0, "Mogg Fanatic"), 0, [FACE])
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38, "copied")
	_use(e, Play.put(e, db, 0, BF, "Rod of Ruin"), 0, [FACE])
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 37, "nothing was sacrificed for this one")


func test_oath_of_scholars() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Oath of Scholars")
	Play.put(e, db, 0, HAND, "Shock")
	for i in 5:
		Play.put(e, db, 1, HAND, "Island")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	e.interactive_seats = [0]
	_next_turn(e, EngineEnums.Step.UPKEEP, _yes())
	Play.resolve(e, _yes())
	assert_eq([Play.hand(e, 0), _in(e, GRAVEYARD, 0, ["Shock"])], [3, [1]])


## "Nonbasic lands don't untap" holds nonbasic lands only, "Those creatures don't untap" only those.
func test_only_those_stay_tapped() -> void:
	for row in [["Back to Basics", "Command Tower", "Forest"], ["Arena of the Ancients", "Aradesh, the Founder", "Grizzly Bears"], ["Shipbreaker Kraken", "", "Grizzly Bears"],
			["Intruder Alarm", "Grizzly Bears", "Forest"], ["Choke", "Island", "Forest"]]:
		var e := _game()
		Play.put(e, db, 0, BF, str(row[0]))
		var held: GameObject = Play.put(e, db, 0, BF, str(row[1])) if str(row[1]) != "" else null
		var free := Play.put(e, db, 0, BF, str(row[2]))
		_quiet(e)
		if held != null:
			held.tapped = true
		free.tapped = true
		_next_turn(e, EngineEnums.Step.UPKEEP)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		assert_eq([held == null or held.tapped, free.tapped], [true, false], str(row[0]))


func test_hand_size_and_blessing() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Ancient Silver Dragon")
	Play.put(e, db, 0, BF, "Abaddon the Despoiler")
	_quiet(e)
	e.sba.check(e)
	assert_eq([e.max_hand_size(0), _me(e).citys_blessing], [7, false])
	Play.put(e, db, 0, BF, "Curiosity Crafter")
	assert_eq(e.max_hand_size(0), 1000000)
	Play.put(e, db, 0, BF, "Vona's Hunger")
	Play.put(e, db, 0, BF, "Golden Demise")
	Play.put(e, db, 0, BF, "Tendershoot Dryad")
	e.sba.check(e)
	assert_true(_me(e).citys_blessing)
