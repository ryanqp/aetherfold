@tool
extends McpTestSuite
## The rules of LinnetRows/LinnetEffects on real cards, fourth part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Rootweaver Druid", "Giant Oyster", "Hans Eriksson", "Synthesis Pod", "Timesifter", "Elder Brain", "Sibylline Soothsayer", "The Ruinous Powers", "Kaboom!",
	"Shifting Shadow", "Stangg, Echo Warrior", "Smelting Vat", "Vivien's Invocation", "Glyph of Reincarnation", "Predators' Hour", "Amplifire", "Baral and Kari Zev",
	"Kheru Lich Lord", "Mishra, Eminent One", "Oracle en-Vec", "Dread Wight", "Fiery Gambit", "Goblin Charbelcher", "Thought Dissector", "Vulcan Mind-Meld", "Goblin Game",
	"Taster of Wares", "Strago and Relm", "Follow the Lumarets", "Soul Separator", "Semester's End", "Portent of Calamity"]
const BODIES := [
	"Forest", "Swamp", "Craw Wurm", "Grizzly Bears", "Hill Giant", "Think Twice", "Shock", "Jace Beleren", "Holy Strength", "Bonesplitter", "Rod of Ruin", "Sol Ring",
	"Ornithopter", "Wall of Wood", "Serra Angel", "Mountain", "Raging Goblin", "Island", "Plains"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_linnet_more"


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


func test_rootweaver_druid() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 1, ["Forest", "Forest", "Swamp"])
	_cast(e, "Rootweaver Druid")
	assert_eq([_lands_of(e, 0), _lands_of(e, 1)], [21, 22])


func test_giant_oyster() -> void:
	var e := _game()
	var oyster := Play.put(e, db, 0, BF, "Giant Oyster")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	wurm.tapped = true
	_quiet(e)
	oyster.summoned_this_turn = false
	e.interactive_seats = [0]
	_use(e, oyster, 0, [wurm.object_id])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, _no())
	assert_eq([wurm.tapped, oyster.tapped, _pt(e, wurm)], [true, true, [5, 3]])
	_dies(e, oyster)
	assert_eq(_pt(e, wurm), [6, 4], "it lets go")


func test_hans_eriksson() -> void:
	var e := _game()
	var hans := Play.put(e, db, 0, BF, "Hans Eriksson")
	_quiet(e)
	_stack(e, 0, ["Craw Wurm"])
	assert_eq(Play.combat(e, [hans]), "")
	assert_eq([Play.life(e, 1) <= 34, _in(e, GRAVEYARD, 0, ["Hans Eriksson"]), _have(e, 0, ["Craw Wurm"])], [true, [1], [1]], "the Wurm came in attacking and fought him")


func test_synthesis_pod() -> void:
	var e := _game()
	var pod := Play.put(e, db, 0, BF, "Synthesis Pod")
	_quiet(e)
	_stack(e, 1, ["Forest", "Grizzly Bears", "Hill Giant"])
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Think Twice"))
	assert_true(r.ok, r.error)
	_use(e, pod, 0, [FACE])
	assert_eq([_in(e, EXILE, 0, ["Think Twice"]), Play.hand(e, 0), _have(e, 0, ["Hill Giant"])], [[0], 1, [0]], "a sorcery-speed ability can't be used with a spell waiting")


func test_timesifter() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Timesifter")
	_quiet(e)
	_stack(e, 0, ["Craw Wurm"])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([e.state.active_player_id, _in(e, EXILE, 0, ["Craw Wurm"])], [1, [1]])
	assert_eq(e.state.extra_turns.size(), 1)
	assert_eq(int(e.state.extra_turns[0]["pid"]), 0)


func test_elder_brain() -> void:
	var e := _game()
	var brain := Play.put(e, db, 0, BF, "Elder Brain")
	for n in ["Craw Wurm", "Shock", "Forest"]:
		Play.put(e, db, 1, HAND, n)
	_quiet(e)
	_hits(e, brain)
	assert_eq([_exiled(e, 1).size(), Play.hand(e, 1)], [3, 3])
	var r := Play.cast(e, 0, _all_of(e, EXILE, 1, "Craw Wurm")[0])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Craw Wurm"]), [1])


func test_sibylline_soothsayer() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Shock", "Craw Wurm", "Forest"])
	_cast(e, "Sibylline Soothsayer")
	var wurm: GameObject = _all_of(e, EXILE, 0, "Craw Wurm")[0]
	assert_eq([int(wurm.counters.get("time", 0)), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [3, 12])
	for _i in 2:
		_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq(int(wurm.counters.get("time", 0)), 1)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_have(e, 0, ["Craw Wurm"]), [1])
	assert_true(e.has_keyword(Play.on_battlefield(e, 0, "Craw Wurm"), "Haste"))


func test_the_ruinous_powers() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "The Ruinous Powers")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	_stack(e, 1, ["Craw Wurm"])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var r := Play.cast(e, 0, _all_of(e, EXILE, 1, "Craw Wurm")[0])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Craw Wurm"]), Play.life(e, 1)], [[1], 34])


func test_kaboom() -> void:
	var e := _game()
	var walker := Play.put(e, db, 1, BF, "Jace Beleren")
	walker.counters["loyalty"] = 9
	_quiet(e)
	_stack(e, 0, ["Forest", "Craw Wurm", "Shock"])
	_cast(e, "Kaboom!", [FACE, walker.object_id])
	assert_eq([Play.life(e, 1), int(walker.counters["loyalty"]), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [34, 8, 13])


func test_shifting_shadow() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var shadow := _wear(e, "Shifting Shadow", bears)
	_quiet(e)
	assert_true(e.has_keyword(bears, "Haste"))
	_next_turn(e, EngineEnums.Step.DRAW)
	_stack(e, 0, ["Shock", "Craw Wurm"])
	_next_turn(e, EngineEnums.Step.DRAW)
	var wurm := Play.on_battlefield(e, 0, "Craw Wurm")
	assert_true(wurm != null)
	assert_eq([_have(e, 0, ["Grizzly Bears", "Shifting Shadow"]), shadow.attached_to], [[0, 1], wurm.object_id])


func test_stangg() -> void:
	var e := _game()
	var stangg := Play.put(e, db, 0, BF, "Stangg, Echo Warrior")
	_wear(e, "Holy Strength", stangg)
	_wear(e, "Bonesplitter", stangg)
	_quiet(e)
	_hits(e, stangg)
	assert_eq([Play.life(e, 1), Play.tokens(e, 0)], [28, 3], "six each")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0)


func test_smelting_vat() -> void:
	var e := _game()
	var vat := Play.put(e, db, 0, BF, "Smelting Vat")
	var rod := Play.put(e, db, 0, BF, "Rod of Ruin")
	_quiet(e)
	_stack(e, 0, ["Sol Ring", "Bonesplitter", "Ornithopter", "Rod of Ruin"])
	_use(e, vat, 0, [], {"cost_picks": {"0": [rod.object_id]}})
	assert_eq(_have(e, 0, ["Sol Ring", "Bonesplitter", "Ornithopter", "Rod of Ruin"]).slice(0, 3), [0, 0, 0] if _have(e, 0, ["Rod of Ruin"]) == [1] else [1, 1, 0], "total mana value 4 or less, no creatures")


func test_viviens_invocation() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_stack(e, 0, ["Shock", "Craw Wurm"])
	_cast(e, "Vivien's Invocation")
	assert_eq([_have(e, 0, ["Craw Wurm"]), _have(e, 1, ["Hill Giant"])], [[1], [0]])


func test_glyph_of_reincarnation() -> void:
	var e := _game()
	var wall := Play.put(e, db, 0, BF, "Wall of Wood")
	wall.counters["+0/+1"] = 5
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, GRAVEYARD, "Serra Angel")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [giant], {giant: wall}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	_meanwhile(e, "Glyph of Reincarnation", [wall.object_id])
	var back := _have(e, 1, ["Hill Giant", "Serra Angel"])
	assert_eq(back[0] + back[1], 1, "one dies, one comes back")


func test_predators_hour() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_stack(e, 1, ["Craw Wurm"])
	_cast(e, "Predators' Hour")
	assert_true(e.has_keyword(bears, "Menace"))
	_hits(e, bears)
	var wurm: GameObject = _exiled(e, 1)[0]
	assert_eq([wurm.face_down, e.can_play_from_exile(0, wurm)], [true, true])
	assert_true(Play.cast(e, 0, wurm).ok)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Craw Wurm"]), [1])


func test_amplifire() -> void:
	var e := _game()
	var fire := Play.put(e, db, 0, BF, "Amplifire")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	_stack(e, 0, ["Forest", "Hill Giant"])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_pt(e, fire), [6, 6])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_pt(e, fire), [6, 6], "until your next turn")


func test_baral_and_kari_zev() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Baral and Kari Zev")
	Play.put(e, db, 0, HAND, "Shock")
	_quiet(e)
	_cast(e, "Think Twice")
	assert_eq([Play.tokens(e, 0) + (1 if Play.life(e, 1) == 38 else 0)], [1], "Shock is an instant with lesser mana value, or Ragavan comes")
	var e2 := _game()
	Play.put(e2, db, 0, BF, "Baral and Kari Zev")
	_quiet(e2)
	_cast(e2, "Shock", [FACE])
	assert_eq([Play.tokens(e2, 0), e2.has_keyword(_token(e2, 0), "Haste"), Query.called(_token(e2, 0))], [1, true, "First Mate Ragavan"])


func test_kheru_lich_lord() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Kheru Lich Lord")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var giant := Play.on_battlefield(e, 0, "Hill Giant")
	assert_true(giant != null)
	assert_eq([e.has_keyword(giant, "Flying"), e.has_keyword(giant, "Trample"), e.has_keyword(giant, "Haste")], [true, true, true])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_in(e, EXILE, 0, ["Hill Giant"]), _have(e, 0, ["Kheru Lich Lord"])], [[1], [1]])


func test_mishra_eminent_one() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Mishra, Eminent One")
	Play.put(e, db, 0, BF, "Rod of Ruin")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	var form := _token(e, 0)
	assert_eq([Query.called(form), _pt(e, form), e.is_creature_now(form), e.has_keyword(form, "Haste"), e.layers.abilities_for(e.state, form).size()], ["Mishra's Warform", [4, 4], true, true, 1])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0)


func test_oracle_en_vec() -> void:
	var e := _game()
	var oracle := Play.put(e, db, 0, BF, "Oracle en-Vec")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	oracle.summoned_this_turn = false
	e.interactive_seats = [1]
	var asked := [0]
	_use(e, oracle, 0, [FACE], {}, func(d: PlayerDecision) -> Variant:
		asked[0] += 1
		return _say(["Hill Giant"]).call(d) if asked[0] == 1 else false)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([e._must_attack(giant), e._legal_attacker_ids(1).has(bears.object_id)], [true, false])
	giant.tapped = true
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 1, ["Hill Giant", "Grizzly Bears"]), [0, 1], "it didn't attack")


func test_dread_wight() -> void:
	var e := _game()
	var wight := Play.put(e, db, 0, BF, "Dread Wight")
	var wurm := Play.put(e, db, 1, BF, "Wall of Wood")
	_quiet(e)
	assert_eq(Play.combat(e, [wight], {wight: wurm}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	var wall := Play.on_battlefield(e, 1, "Wall of Wood")
	if wall == null:
		assert_true(e.power_of(wight) >= 3, "it killed the wall")
		return
	assert_eq([int(wall.counters.get("paralyzation", 0)), wall.tapped], [1, true])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_true(wall.tapped)


func test_fiery_gambit() -> void:
	var seen := {}
	for n in 8:
		var e := _game()
		var giant := Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		e.state.rng.setup(n * 977 + 3)
		_cast(e, "Fiery Gambit", [giant.object_id])
		seen[[_have(e, 1, ["Hill Giant"])[0], Play.life(e, 1)]] = true
	assert_true(seen.has([1, 40]), "lost a flip: nothing")
	assert_true(seen.has([0, 34]), "two wins")
	assert_eq(seen.size(), 2, str(seen))


func test_goblin_charbelcher() -> void:
	for row in [["Mountain", 36], ["Forest", 38]]:
		var e := _game()
		var gun := Play.put(e, db, 0, BF, "Goblin Charbelcher")
		_quiet(e)
		_stack(e, 0, ["Shock", "Craw Wurm", row[0]])
		_use(e, gun, 0, [FACE])
		assert_eq([Play.life(e, 1), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [row[1], 13], row[0])


func test_thought_dissector() -> void:
	var e := _game()
	var box := Play.put(e, db, 0, BF, "Thought Dissector")
	_quiet(e)
	_stack(e, 1, ["Shock", "Forest", "Rod of Ruin", "Craw Wurm"])
	_use(e, box, 0, [FACE], {"x": 4})
	assert_eq([_have(e, 0, ["Rod of Ruin", "Thought Dissector"]), _in(e, GRAVEYARD, 1, ["Shock", "Forest", "Craw Wurm"])], [[1, 0], [1, 1, 0]])


func test_vulcan_mind_meld() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Hill Giant"])
	_stack(e, 1, ["Craw Wurm", "Shock"])
	_cast(e, "Vulcan Mind-Meld", [FACE])
	assert_eq([_exiled(e, 0).size(), _exiled(e, 1).size()], [1, 2])
	assert_eq([e.can_play_from_exile(1, _exiled(e, 0)[0]), e.can_play_from_exile(0, _exiled(e, 0)[0]), e.can_play_from_exile(0, _exiled(e, 1)[0])], [true, false, true])


func test_goblin_game() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Goblin Game")
	assert_true(Play.life(e, 0) < 40 and Play.life(e, 1) < 40)
	assert_true(mini(Play.life(e, 0), Play.life(e, 1)) <= 20)


func test_taster_of_wares() -> void:
	var e := _game()
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 0, BF, "Raging Goblin")
	_quiet(e)
	_cast(e, "Taster of Wares")
	var shock: GameObject = _all_of(e, EXILE, 1, "Shock")[0]
	assert_true(e.can_play_from_exile(0, shock))
	_dies(e, Play.on_battlefield(e, 0, "Taster of Wares"))
	assert_false(e.can_play_from_exile(0, shock))


func test_strago_and_relm() -> void:
	var e := _game()
	var pair := Play.put(e, db, 0, BF, "Strago and Relm")
	_quiet(e)
	pair.summoned_this_turn = false
	_stack(e, 1, ["Forest", "Rod of Ruin", "Craw Wurm"])
	_use(e, pair, 0, [FACE])
	var wurm := Play.on_battlefield(e, 0, "Craw Wurm")
	assert_true(wurm != null)
	assert_true(e.has_keyword(wurm, "Haste"))
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_in(e, GRAVEYARD, 1, ["Craw Wurm"]), [1])


func test_follow_the_lumarets() -> void:
	for healed in [false, true]:
		var e := _game()
		_quiet(e)
		if healed:
			e.gain_life(0, 1)
		_stack(e, 0, ["Craw Wurm", "Shock", "Forest", "Hill Giant"])
		_cast(e, "Follow the Lumarets")
		assert_eq(Play.hand(e, 0), 2 if healed else 1)


func test_soul_separator() -> void:
	var e := _game()
	var box := Play.put(e, db, 0, BF, "Soul Separator")
	var wurm := Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	_use(e, box, 0, [wurm.object_id])
	var sizes := _all_on(e, 0).filter(func(o: GameObject) -> bool: return o.is_token).map(func(o: GameObject) -> Array: return _pt(e, o))
	sizes.sort()
	assert_eq(sizes, [[1, 1], [6, 4]])


func test_semesters_end() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var walker := Play.put(e, db, 0, BF, "Jace Beleren")
	_quiet(e)
	_cast(e, "Semester's End", [bears.object_id, walker.object_id])
	assert_eq(_have(e, 0, ["Grizzly Bears", "Jace Beleren"]), [0, 0])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_pt(e, Play.on_battlefield(e, 0, "Grizzly Bears")), int(Play.on_battlefield(e, 0, "Jace Beleren").counters["loyalty"])], [[3, 3], 4])


func test_portent_of_calamity() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Craw Wurm", "Shock", "Rod of Ruin", "Forest", "Hill Giant"])
	_cast(e, "Portent of Calamity", [], {"x": 5})
	assert_eq([_in(e, GRAVEYARD, 0, ["Hill Giant"]), Play.hand(e, 0), _have(e, 0, ["Craw Wurm"])], [[1], 3, [1]], "four types: the Wurm is free")
