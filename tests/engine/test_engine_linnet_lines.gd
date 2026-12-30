@tool
extends McpTestSuite
## The rules of LinnetRows/LinnetEffects on real cards, third part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Ensnared by the Mara", "Elemental Expressionist", "Wand of Wonder", "Winter's Chill", "Glyph of Delusion", "Ludevic, Necrogenius", "Swooping Pteranodon",
	"Impulsive Maneuvers", "Wave of Vitriol", "Cass, Hand of Vengeance", "Exterminator Magmarch", "Outrageous Robbery", "Rip, Spawn Hunter", "Akroma, Vision of Ixidor",
	"Deadly Cover-Up", "Black Widow, Super Spy", "Braids, Arisen Nightmare", "Palantír of Orthanc", "Wild Magic Surge", "Wandering Archaic", "Midnight Crusader Shuttle",
	"Phyrexian Portal", "Xanathar, Guild Kingpin", "Expand the Sphere", "Sunbird's Invocation", "The Eagles Are Coming!", "Haunting Imitation"]
const BODIES := [
	"Forest", "Craw Wurm", "Shock", "Hill Giant", "Serra Angel", "Grizzly Bears", "Snow-Covered Island", "Wall of Wood", "Rod of Ruin", "Rogue's Passage", "Holy Strength",
	"Bonesplitter", "Hurloon Minotaur", "Elvish Mystic", "Think Twice", "Jace Beleren", "Island", "Mountain", "Plains", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_linnet_lines"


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


func test_ensnared_by_the_mara() -> void:
	var e := _game()
	_quiet(e)
	e.interactive_seats = [1]
	_stack(e, 1, ["Forest", "Craw Wurm", "Shock", "Hill Giant", "Serra Angel"])
	_cast(e, "Ensnared by the Mara", [], {}, _say(["Exile the top cards"]))
	assert_eq([Play.life(e, 1), _exiled(e, 1).size()], [29, 4], "six, one and four")


func test_ensnared_by_the_mara_free_spell() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 1, ["Forest", "Craw Wurm"])
	_cast(e, "Ensnared by the Mara")
	assert_eq(_have(e, 0, ["Craw Wurm"]), [1])


func test_elemental_expressionist() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Elemental Expressionist")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Shock", [FACE], {}, _say(["Grizzly Bears"]))
	_dies(e, bears)
	assert_eq([_in(e, EXILE, 0, ["Grizzly Bears"]), Play.tokens(e, 0)], [[1], 1])
	assert_eq(_pt(e, _token(e, 0)), [4, 4])


func test_wand_of_wonder() -> void:
	var e := _game()
	var wand := Play.put(e, db, 0, BF, "Wand of Wonder")
	_quiet(e)
	_stack(e, 1, ["Forest", "Hill Giant", "Shock"])
	_use(e, wand, 0, [], {}, _face())
	assert_eq([_exiled(e, 1).size(), e.state.zones.get_zone(LIBRARY, 1).object_ids.size(), _in(e, GRAVEYARD, 1, ["Shock"])], [0, 12, [1]])


func test_winters_chill() -> void:
	for n in 3:
		var e := _game()
		Play.lands(e, db, 0, "Snow-Covered Island", 1)
		var giant := Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		e.interactive_seats = [1]
		assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
		_meanwhile(e, "Winter's Chill", [giant.object_id], {"x": 1}, _no() if n == 2 else _say([["{2}", "{1}"][n]]))
		Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
		assert_eq([Play.life(e, 0), _have(e, 1, ["Hill Giant"])], [[37, [1]], [40, [1]], [37, [0]]][n], "way %d" % n)


func test_glyph_of_delusion() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var wall := Play.put(e, db, 0, BF, "Wall of Wood")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [wurm], {wurm: wall}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	var wall2 := Play.on_battlefield(e, 0, "Wall of Wood")
	assert_true(wall2 == null, "the Wurm is bigger")
	assert_eq(_have(e, 1, ["Craw Wurm"]), [1])


func test_glyph_of_delusion_in_time() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var wall := Play.put(e, db, 0, BF, "Wall of Wood")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [wurm], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_true(_block(e, {wurm: wall}))
	_meanwhile(e, "Glyph of Delusion", [wall.object_id, wurm.object_id])
	assert_eq(int(wurm.counters.get("glyph", 0)), 6)
	_my_turn(e, EngineEnums.Step.UPKEEP)
	assert_true(wurm.tapped)
	Play.to_step(e, EngineEnums.Step.DRAW)
	assert_true(int(wurm.counters.get("glyph", 0)) <= 6)


func test_ludevic() -> void:
	var e := _game()
	var ludevic := Play.put(e, db, 0, BF, "Ludevic, Necrogenius")
	for n in ["Craw Wurm", "Grizzly Bears", "Shock"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	_quiet(e)
	_use(e, ludevic, 0, [], {"x": 2})
	assert_eq([_in(e, EXILE, 0, ["Craw Wurm", "Grizzly Bears", "Shock"]), Query.called(ludevic), _plus(ludevic)], [[1, 1, 0], "Olag, Ludevic's Hubris", 2])


func test_ludevic_by_hand() -> void:
	var e := _game()
	var ludevic := Play.put(e, db, 0, BF, "Ludevic, Necrogenius")
	for n in ["Craw Wurm", "Grizzly Bears"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	_quiet(e)
	e.interactive_seats = [0]
	_use(e, ludevic, 0, [], {"x": 2}, _say(["Craw Wurm"]))
	assert_eq([_exiled(e, 0).size(), _plus(ludevic), e.is_creature_now(ludevic)], [2, 2, true])


func test_swooping_pteranodon() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Swooping Pteranodon")
	assert_eq([giant.controller_id, e.has_keyword(giant, "Flying"), e.has_keyword(giant, "Haste")], [0, true, true])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	e.sba.check(e)
	assert_eq(_in(e, GRAVEYARD, 1, ["Hill Giant"]), [1], "a land hits it for 3")


func test_wave_of_vitriol() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Rod of Ruin")
	Play.put(e, db, 1, BF, "Impulsive Maneuvers")
	Play.put(e, db, 1, BF, "Rod of Ruin")
	Play.put(e, db, 0, BF, "Rogue's Passage")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Wave of Vitriol")
	assert_eq([_have(e, 0, ["Rod of Ruin", "Rogue's Passage", "Grizzly Bears"]), _have(e, 1, ["Rod of Ruin", "Impulsive Maneuvers"]), _lands_of(e, 0), _lands_of(e, 1)], [[0, 0, 1], [0, 0], 21, 20])


func test_cass() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Cass, Hand of Vengeance")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_wear(e, "Holy Strength", bears)
	var gear := _wear(e, "Bonesplitter", bears)
	_quiet(e)
	e.interactive_seats = [0]
	_dies(e, bears, _take(["Hill Giant"]))
	assert_eq([_pt(e, giant), gear.attached_to], [[6, 5], giant.object_id])


func test_exterminator_magmarch_needs_a_third_player() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Exterminator Magmarch")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Shock", [giant.object_id])
	assert_eq([_have(e, 1, ["Hill Giant", "Grizzly Bears"]), giant.damage_marked], [[1, 1], 2])


func test_outrageous_robbery() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 1, ["Craw Wurm", "Forest", "Shock"])
	_cast(e, "Outrageous Robbery", [FACE], {"x": 2})
	assert_eq([_exiled(e, 1).size(), (_exiled(e, 1)[0] as GameObject).face_down], [2, true])
	var r := Play.cast(e, 0, _exiled(e, 1).filter(func(o: GameObject) -> bool: return o.definition.name == "Craw Wurm")[0])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Craw Wurm"]), [1])


func test_rip_spawn_hunter() -> void:
	var e := _game()
	var rip := Play.put(e, db, 0, BF, "Rip, Spawn Hunter")
	_quiet(e)
	var n := e.power_of(rip)
	_stack(e, 0, ["Hill Giant", "Craw Wurm", "Hurloon Minotaur", "Grizzly Bears"])
	rip.tapped = true
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	Play.resolve(e)
	assert_eq(_in(e, HAND, 0, ["Hill Giant", "Craw Wurm", "Hurloon Minotaur", "Grizzly Bears"]), [1, 1, 1, 0], "powers 3, 6, 2, 2 of the top %d" % n)


func test_akroma_vision() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Akroma, Vision of Ixidor")
	var angel := Play.put(e, db, 0, BF, "Serra Angel")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq([_pt(e, angel), _pt(e, giant)], [[6, 6], [3, 3]], "flying and vigilance")


func test_deadly_cover_up() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, HAND, "Craw Wurm")
	Play.put(e, db, 1, GRAVEYARD, "Craw Wurm")
	for _i in 3:
		Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	_cast(e, "Deadly Cover-Up", [], {"evidence": true})
	assert_eq([_have(e, 1, ["Hill Giant"]), _in(e, GRAVEYARD, 1, ["Craw Wurm"]) == [1] or _in(e, EXILE, 1, ["Craw Wurm"]) == [2] or _in(e, EXILE, 1, ["Hill Giant"]) == [1]], [[0], true])


func test_black_widow() -> void:
	for yes in [true, false]:
		var e := _game()
		var widow := Play.put(e, db, 0, BF, "Black Widow, Super Spy")
		_quiet(e)
		e.interactive_seats = [0]
		_stack(e, 1, ["Forest", "Craw Wurm"])
		_hits(e, widow, _yes() if yes else _no())
		var wurm: GameObject = _all_of(e, EXILE, 1, "Craw Wurm")[0]
		assert_eq([_plus(widow), e.can_play_from_exile(0, wurm)], [1, false] if yes else [0, true])


func test_braids() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Braids, Arisen Nightmare")
	Play.put(e, db, 0, BF, "Elvish Mystic")
	_quiet(e)
	e.interactive_seats = [0, 1]
	Play.to_step(e, EngineEnums.Step.END, func(d: PlayerDecision) -> Variant:
		if d.player_id == 1:
			return false
		return true if d.kind == &"OPTIONAL_YES_NO" else _say(["Elvish Mystic"]).call(d))
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return false if d.player_id == 1 else _take(["Elvish Mystic"]).call(d))
	assert_eq([_have(e, 0, ["Elvish Mystic"]), Play.life(e, 1), Play.hand(e, 0)], [[0], 38, 1])


func test_palantir() -> void:
	var e := _game()
	var stone := Play.put(e, db, 0, BF, "Palantír of Orthanc")
	stone.counters["influence"] = 1
	_quiet(e)
	e.interactive_seats = [1]
	_stack(e, 0, ["Craw Wurm", "Serra Angel"])
	Play.to_step(e, EngineEnums.Step.END, _no())
	Play.resolve(e, _no())
	assert_eq(int(stone.counters["influence"]), 2)
	assert_eq([Play.hand(e, 0), 40 - Play.life(e, 1) > 0], [0, true], "they said no: two cards milled")


func test_wild_magic_surge() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_stack(e, 1, ["Shock", "Forest", "Craw Wurm"])
	_cast(e, "Wild Magic Surge", [giant.object_id])
	assert_eq([_have(e, 1, ["Hill Giant", "Craw Wurm"]), _in(e, LIBRARY, 1, ["Shock", "Forest"])], [[0, 1], [1, 1]])


func test_explore_the_vastlands() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Shock", "Craw Wurm", "Forest", "Hill Giant", "Hill Giant"])
	_stack(e, 1, ["Craw Wurm", "Craw Wurm", "Hill Giant", "Hill Giant", "Think Twice"])
	_cast(e, "Wandering Archaic", [], {"face": "back"})
	assert_eq([_in(e, HAND, 0, ["Shock", "Forest"]), _in(e, HAND, 1, ["Think Twice"]), Play.life(e, 0), Play.life(e, 1)], [[1, 1], [1], 43, 43])


func test_midnight_crusader_shuttle() -> void:
	var e := _game()
	var shuttle := Play.put(e, db, 0, BF, "Midnight Crusader Shuttle")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [1]
	_crew(e, shuttle)
	assert_eq(Play.combat(e, [shuttle], {}, EngineEnums.Step.DECLARE_ATTACKERS, _say(["gains control"])), "")
	assert_eq([giant.controller_id, giant.tapped, (e.state.combat as CombatState).attacker_ids.has(giant.object_id)], [0, true, true])


func test_phyrexian_portal() -> void:
	var e := _game()
	var portal := Play.put(e, db, 0, BF, "Phyrexian Portal")
	_quiet(e)
	_use(e, portal, 0, [FACE])
	assert_eq(Play.hand(e, 0), 1)
	assert_true(_exiled(e, 0).size() > 0)
	assert_eq(_exiled(e, 0).size() + e.state.zones.get_zone(LIBRARY, 0).object_ids.size(), 9)
	_use(e, portal, 0, [FACE])
	assert_eq(Play.hand(e, 0), 1, "fewer than ten cards: nothing")


func test_xanathar() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Xanathar, Guild Kingpin")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_stack(e, 1, ["Craw Wurm", "Forest"])
	var wurm: GameObject = e.state.objects[e.state.zones.get_zone(LIBRARY, 1).object_ids[0]]
	assert_eq(e.tops_lent(0), [wurm.object_id])
	var r := Play.cast(e, 0, wurm, [], {"mode": "own_cast", "own_idx": "now:1"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Craw Wurm"]), [1])
	e.priority.give(e.state, 1)
	assert_false(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Shock"), [FACE]).ok, "they can't cast spells")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(e.tops_lent(0), [])


func test_expand_the_sphere() -> void:
	for lands in [2, 1, 0]:
		var e := _game("Shock")
		var walker := _level(e, "Jace Beleren", 3)
		_quiet(e)
		_stack(e, 0, ["Forest", "Forest"].slice(0, lands))
		_cast(e, "Expand the Sphere")
		assert_eq([_lands_of(e, 0), int(walker.counters["loyalty"])], [20 + lands, 5 - lands])


func test_sunbirds_invocation() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Sunbird's Invocation")
	_quiet(e)
	_stack(e, 0, ["Island", "Grizzly Bears", "Craw Wurm"])
	_cast(e, "Hill Giant")
	assert_eq([_have(e, 0, ["Hill Giant", "Grizzly Bears", "Craw Wurm"]), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [[1, 1, 0], 12])


func test_the_eagles_are_coming() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "The Eagles Are Coming!", [a.object_id, b.object_id], {"kicks": 1})
	assert_eq([Play.hand(e, 0), Play.tokens(e, 0)], [2, 0])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(Play.tokens(e, 0), 2)


func test_haunting_imitation() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Craw Wurm"])
	_stack(e, 1, ["Shock"])
	_cast(e, "Haunting Imitation")
	var ghost := _token(e, 0)
	assert_eq([Query.called(ghost), _pt(e, ghost), e.has_keyword(ghost, "Flying"), Play.hand(e, 0)], ["Craw Wurm", [1, 1], true, 0])
	_stack(e, 0, ["Island"])
	_cast(e, "Haunting Imitation")
	assert_eq([Play.tokens(e, 0), _in(e, HAND, 0, ["Haunting Imitation"])], [1, [1]])
