@tool
extends McpTestSuite
## The rules of SiskinEffects on real cards, sixth part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Mechtitan Core", "Natural Balance", "Feral Encounter", "Chaotic Transformation", "Neera, Wild Mage", "Raging River", "Transmute Artifact", "Selective Adaptation",
	"Warp World", "Glimpse of Tomorrow", "Impulsive Maneuvers", "Remove Enchantments", "Arcum's Whistle", "Kotose, the Silent Spider", "Magar of the Magic Strings",
	"Captain Rex Nebula", "Apple of Eden, Isu Relic", "Hew the Entwood", "Chaos Moon", "Itazura, Lingering Wick", "Takklemaggot", "Tawnos's Coffin",
	"Guff Rewrites History", "Zevlor, Elturel Exile", "Wandering Archaic", "Verdant Mastery", "Prisoner's Dilemma", "Aethermage's Touch", "Vesuvan Doppelganger",
	"Game of Chaos", "Goblin Lyre"]
const BODIES := [
	"Ornithopter", "Lifelink", "Forest", "Swamp", "Craw Wurm", "Hill Giant", "Shock", "Grizzly Bears", "Sol Ring", "Rod of Ruin", "Serra Angel", "Bonesplitter",
	"Raging Goblin", "Mountain", "Holy Strength", "Unholy Strength", "Island", "Think Twice", "Presence of Gond", "Plains"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_siskin_more"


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


func test_mechtitan_core() -> void:
	var e := _game()
	var core := Play.put(e, db, 0, BF, "Mechtitan Core")
	for _i in 4:
		Play.put(e, db, 0, BF, "Ornithopter")
	_quiet(e)
	_use(e, core, 0)
	var titan := _token(e, 0)
	assert_eq([_pt(e, titan), Query.called(titan), e.has_keyword(titan, "Lifelink"), _exiled(e, 0).size(), _have(e, 0, ["Ornithopter"])], [[10, 10], "Mechtitan", true, 5, [0]])
	_dies(e, titan)
	assert_eq([_have(e, 0, ["Ornithopter", "Mechtitan Core"]), Play.on_battlefield(e, 0, "Ornithopter").tapped], [[4, 0], true])


func test_natural_balance() -> void:
	var e := Play.new_game(db)
	e.cards = db
	Play.lands(e, db, 0, "Forest", 7)
	Play.lands(e, db, 1, "Swamp", 2)
	_quiet(e)
	_cast(e, "Natural Balance")
	assert_eq([_lands_of(e, 0), _lands_of(e, 1)], [5, 5])


func test_feral_encounter() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_stack(e, 0, ["Shock", "Grizzly Bears", "Forest"])
	_cast(e, "Feral Encounter")
	var bears: GameObject = _all_of(e, EXILE, 0, "Grizzly Bears")[0]
	assert_true(e.can_play_from_exile(0, bears))
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	e.sba.check(e)
	assert_eq(_have(e, 1, ["Hill Giant"]), [0], str(wurm.object_id))


func test_chaotic_transformation() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var ring := Play.put(e, db, 0, BF, "Sol Ring")
	_quiet(e)
	_stack(e, 1, ["Shock", "Craw Wurm"])
	_stack(e, 0, ["Shock", "Rod of Ruin"])
	_cast(e, "Chaotic Transformation", [ring.object_id, giant.object_id, TargetingManager.NO_TARGET, TargetingManager.NO_TARGET, TargetingManager.NO_TARGET])
	assert_eq([_have(e, 1, ["Craw Wurm", "Hill Giant"]), _have(e, 0, ["Rod of Ruin", "Sol Ring"]), _in(e, EXILE, 1, ["Hill Giant"])], [[1, 0], [1, 0], [1]])


func test_neera() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Neera, Wild Mage")
	_quiet(e)
	_stack(e, 0, ["Forest", "Craw Wurm"])
	e.interactive_seats = [0]
	_cast(e, "Shock", [FACE], {}, _yes())
	assert_eq([_have(e, 0, ["Craw Wurm"]), Play.life(e, 1), _in(e, LIBRARY, 0, ["Shock"])], [[1], 40, [1]])
	_cast(e, "Shock", [FACE], {}, _yes())
	assert_eq(Play.life(e, 1), 38, "once each turn")


func test_raging_river() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Raging River")
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	assert_eq(Play.combat(e, [wurm], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	var can := [giant, bears].map(func(o: GameObject) -> bool: return e._can_block(o.object_id, 1, wurm.object_id))
	assert_true(e._can_block(angel.object_id, 1, wurm.object_id), "flying")
	assert_true(can.has(false), str(can))


func test_transmute_artifact() -> void:
	for row in [["Bonesplitter", 0, 1], ["Rod of Ruin", 3, 1]]:
		var e := _game()
		Play.put(e, db, 0, BF, "Sol Ring")
		_quiet(e)
		_stack(e, 0, [row[0]])
		var before := _tapped(e)
		_cast(e, "Transmute Artifact")
		assert_eq([_have(e, 0, ["Sol Ring", row[0]]), _tapped(e) - before], [[0, 1], 2 + int(row[1])])


func test_selective_adaptation() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Serra Angel", "Raging Goblin", "Forest", "Craw Wurm", "Shock", "Shock", "Shock"])
	_cast(e, "Selective Adaptation")
	assert_eq([_have(e, 0, ["Serra Angel"])[0] + _have(e, 0, ["Raging Goblin"])[0], Play.hand(e, 0), _in(e, GRAVEYARD, 0, ["Craw Wurm", "Shock", "Forest"])], [1, 1, [1, 3, 1]])


func test_warp_world() -> void:
	var e := Play.new_game(db)
	e.cards = db
	Play.lands(e, db, 0, "Mountain", 8)
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Warp World")
	assert_true(_all_on(e, 0).size() == 8, "eight cards, all lands")
	assert_true(_all_on(e, 1).size() == 2)


func test_glimpse_of_tomorrow() -> void:
	var e := _game()
	var shown := Play.put(e, db, 0, EXILE, "Glimpse of Tomorrow")
	shown.cast_mode = "suspend"
	shown.counters["time"] = 1
	_quiet(e)
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_all_on(e, 0).size(), _in(e, GRAVEYARD, 0, ["Glimpse of Tomorrow"])], [20, [1]])


func test_remove_enchantments() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_wear(e, "Holy Strength", bears)
	_wear(e, "Unholy Strength", bears, 1)
	Play.put(e, db, 0, BF, "Impulsive Maneuvers")
	Play.put(e, db, 1, BF, "Impulsive Maneuvers")
	_quiet(e)
	_cast(e, "Remove Enchantments")
	assert_eq([Play.hand(e, 0), _in(e, GRAVEYARD, 1, ["Unholy Strength"]), _have(e, 1, ["Impulsive Maneuvers"])], [2, [1], [1]])


func test_arcums_whistle() -> void:
	var e := _game()
	var whistle := Play.put(e, db, 0, BF, "Arcum's Whistle")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	giant.summoned_this_turn = false
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.interactive_seats = [1]
	e.priority.give(e.state, 0)
	_use(e, whistle, 0, [giant.object_id], {}, _no())
	assert_true(e._must_attack(giant))
	giant.tapped = true
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 1, ["Hill Giant"]), [0])


func test_kotose() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, GRAVEYARD, "Craw Wurm")
	Play.put(e, db, 1, HAND, "Craw Wurm")
	Play.put(e, db, 1, LIBRARY, "Craw Wurm")
	_quiet(e)
	_cast(e, "Kotose, the Silent Spider")
	assert_eq(_in(e, EXILE, 1, ["Craw Wurm"]), [3], str(wurm.object_id))
	var out := _all_of(e, EXILE, 1, "Craw Wurm")
	assert_true(e.can_play_from_exile(0, out[0]))
	assert_true(Play.cast(e, 0, out[0]).ok)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Craw Wurm"]), [1])
	assert_false(e.can_play_from_exile(0, _all_of(e, EXILE, 1, "Craw Wurm")[0]), "only one of them")


func test_magar() -> void:
	var e := _game()
	var magar := Play.put(e, db, 0, BF, "Magar of the Magic Strings")
	var shock := Play.put(e, db, 0, GRAVEYARD, "Shock")
	_quiet(e)
	_use(e, magar, 0, [shock.object_id])
	var card: GameObject = _all_on(e, 0).filter(func(o: GameObject) -> bool: return o.face_down)[0]
	assert_eq([_pt(e, card), e.is_creature_now(card)], [[3, 3], true])
	card.summoned_this_turn = false
	_hits(e, card, _face())
	assert_eq(Play.life(e, 1), 35, "three and Shock's two")
	_dies(e, card)
	assert_eq(_in(e, EXILE, 0, ["Shock"]), [1])


func test_captain_rex_nebula() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Captain Rex Nebula")
	var rod := Play.put(e, db, 0, BF, "Rod of Ruin")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT, _say(["Rod of Ruin"]))
	Play.resolve(e, _say(["Rod of Ruin"]))
	assert_eq([e.layers.has_subtype(e.state, rod, "Vehicle"), e.is_creature_now(rod)], [true, false])
	_crew(e, rod)
	assert_eq([_pt(e, rod), e.is_creature_now(rod)], [[4, 4], true])


func test_apple_of_eden() -> void:
	var e := _game()
	var apple := Play.put(e, db, 0, BF, "Apple of Eden, Isu Relic")
	Play.put(e, db, 1, HAND, "Craw Wurm")
	Play.put(e, db, 1, HAND, "Shock")
	_quiet(e)
	_use(e, apple, 0, [FACE])
	assert_eq([_exiled(e, 1).size(), Play.life(e, 0)], [2, 36])
	assert_true(Play.cast(e, 0, _exiled(e, 1).filter(func(o: GameObject) -> bool: return o.definition.name == "Craw Wurm")[0]).ok)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Craw Wurm"]), Play.hand(e, 1)], [[1], 1], "its owner draws")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_in(e, HAND, 1, ["Shock"]), _exiled(e, 1).size()], [[1], 0])


func test_hew_the_entwood() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Rod of Ruin", "Shock", "Forest"])
	e.interactive_seats = [0]
	var gave := [0]
	_cast(e, "Hew the Entwood", [], {}, func(d: PlayerDecision) -> Variant:
		if d.prompt.to_lower().contains("sacrifice"):
			gave[0] += 1
			return _say(["Forest", "Island"]).call(d) if gave[0] <= 3 else false
		return null)
	assert_eq([_have(e, 0, ["Rod of Ruin"]), _lands_of(e, 0)], [[1], 18])


func test_chaos_moon() -> void:
	for odd in [true, false]:
		var e := _game()
		Play.put(e, db, 0, BF, "Chaos Moon")
		var giant := Play.put(e, db, 0, BF, "Hill Giant")
		if odd:
			Play.put(e, db, 0, BF, "Sol Ring")
		_quiet(e)
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		assert_eq([_all_on(e, 0).size() + _all_on(e, 1).size(), _pt(e, giant)], [43, [4, 4]] if odd else [42, [2, 2]])
		var hill: GameObject = _all_of(e, BF, 0, "Mountain")[0]
		e.priority.give(e.state, 0)
		_tap_for(e, hill)
		assert_eq(_pool(e), [0, 0, 0, 2, 0, 0] if odd else [0, 0, 0, 0, 0, 1])


func test_itazura() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Itazura, Lingering Wick")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	_stack(e, 0, ["Craw Wurm", "Shock", "Forest"])
	e.interactive_seats = [1]
	_next_turn(e, EngineEnums.Step.UPKEEP, func(d: PlayerDecision) -> Variant:
		return 4 if d.candidates.has(4) and not d.candidates.has(5000) and d.prompt.to_lower().contains("number") else _say(["Craw Wurm"]).call(d))
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return 4 if d.prompt.to_lower().contains("number") else _say(["Craw Wurm"]).call(d))
	assert_eq([Play.life(e, 1), _have(e, 1, ["Craw Wurm"]), Play.hand(e, 0), _exiled(e, 0).size()], [36, [1], 1, 1])


func test_takklemaggot() -> void:
	var e := _game()
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_wear(e, "Takklemaggot", bears)
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_pt(e, bears), [2, 1])
	_dies(e, bears)
	assert_eq(Play.on_battlefield(e, 0, "Takklemaggot").attached_to, giant.object_id)
	_dies(e, giant)
	var alone := Play.on_battlefield(e, 0, "Takklemaggot")
	assert_true(alone != null)
	assert_eq([alone.attached_to, e.layers.has_subtype(e.state, alone, "Aura")], [0, false])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(Play.life(e, 1), 39)


func test_tawnos_coffin() -> void:
	var e := _game()
	var box := Play.put(e, db, 0, BF, "Tawnos's Coffin")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	giant.counters["+1/+1"] = 2
	_wear(e, "Holy Strength", giant, 1)
	_quiet(e)
	_use(e, box, 0, [giant.object_id])
	assert_eq([_in(e, EXILE, 1, ["Hill Giant", "Holy Strength"]), _have(e, 1, ["Hill Giant"])], [[1, 1], [0]])
	_dies(e, box)
	var back := Play.on_battlefield(e, 1, "Hill Giant")
	assert_true(back != null)
	assert_eq([_pt(e, back), back.tapped], [[6, 7], true])


func test_guff_rewrites_history() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var ring := Play.put(e, db, 0, BF, "Sol Ring")
	_quiet(e)
	_stack(e, 0, ["Forest", "Craw Wurm"])
	_stack(e, 1, ["Forest", "Serra Angel"])
	_cast(e, "Guff Rewrites History", [ring.object_id, giant.object_id])
	assert_true(ring.zone != BF or Play.on_battlefield(e, 0, "Sol Ring") != ring)
	assert_true(Play.on_battlefield(e, 1, "Hill Giant") != giant)
	assert_eq(_exiled(e, 0).size() + _exiled(e, 1).size(), 0, "each cast the one card they found")


func test_zevlor_with_two_players() -> void:
	var e := _game()
	var zevlor := Play.put(e, db, 0, BF, "Zevlor, Elturel Exile")
	_quiet(e)
	_use(e, zevlor, 0)
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 38, "there's no other opponent")


func test_wandering_archaic() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Wandering Archaic")
	_quiet(e)
	e.interactive_seats = [0, 1]
	_they_cast(e, "Think Twice", [], func(d: PlayerDecision) -> Variant: return d.player_id == 0)
	assert_eq([Play.hand(e, 0), Play.hand(e, 1)], [1, 1])
	_they_cast(e, "Think Twice", [], _yes())
	assert_eq([Play.hand(e, 0), Play.hand(e, 1)], [1, 2], "they paid")


func test_verdant_mastery() -> void:
	for cheap in [true, false]:
		var e := _game()
		_quiet(e)
		_cast(e, "Verdant Mastery", [], {"mode": "alt_cost", "alt_idx": 0} if cheap else {})
		assert_eq([_lands_of(e, 0), _lands_of(e, 1), Play.hand(e, 0)], [22, 21, 1] if cheap else [22, 20, 2])


func test_prisoners_dilemma() -> void:
	for row in [["ilence", 36], ["nitch", 32]]:
		var e := _game()
		_quiet(e)
		e.interactive_seats = [1]
		_cast(e, "Prisoner's Dilemma", [], {}, _say([row[0]]))
		assert_eq(Play.life(e, 1), row[1])


func test_aethermages_touch() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Shock", "Craw Wurm", "Forest", "Forest"])
	_cast(e, "Aethermage's Touch")
	assert_eq(_have(e, 0, ["Craw Wurm"]), [1])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_in(e, HAND, 0, ["Craw Wurm"]), [1])


func test_vesuvan_doppelganger() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_cast(e, "Vesuvan Doppelganger", [], {}, _say(["Craw Wurm"]))
	var shape := Play.on_battlefield(e, 0, "Craw Wurm")
	assert_true(shape != null)
	assert_eq([_pt(e, shape), Array(shape.colors_now())], [[6, 4], ["U"]])
	Play.put(e, db, 1, BF, "Serra Angel")
	e.interactive_seats = [0]
	_my_turn(e, EngineEnums.Step.DRAW, _take(["Serra Angel"]))
	assert_eq([Query.called(shape), Array(shape.colors_now())], ["Serra Angel", ["U"]])


func test_game_of_chaos() -> void:
	var e := _game()
	_quiet(e)
	e.state.rng.setup(980)
	_cast(e, "Game of Chaos", [FACE])
	assert_eq(Play.life(e, 0) + Play.life(e, 1), 80)
	assert_true(Play.life(e, 0) != 40)


func test_goblin_lyre() -> void:
	var seen := {}
	for n in 6:
		var e := _game()
		var lyre := Play.put(e, db, 0, BF, "Goblin Lyre")
		Play.put(e, db, 0, BF, "Grizzly Bears")
		for _i in 3:
			Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		e.state.rng.setup(n * 977 + 3)
		_use(e, lyre, 0, [FACE])
		seen[[Play.life(e, 0), Play.life(e, 1)]] = true
	assert_true(seen.has([40, 39]) and seen.has([37, 40]) and seen.size() == 2, str(seen))


func test_a_face_down_creature_keeps_what_it_is_given() -> void:
	var e := _game()
	var down := Play.put(e, db, 0, BF, "Craw Wurm")
	down.face_down = true
	down.summoned_this_turn = false
	_wear(e, "Presence of Gond", down)
	_quiet(e)
	assert_eq([_pt(e, down), e.layers.abilities_for(e.state, down).size()], [[2, 2], 1])
	var r := Play.activate(e, 0, down, e.layers.abilities_for(e.state, down)[0])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1)
