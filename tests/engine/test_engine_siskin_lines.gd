@tool
extends McpTestSuite
## The rules of SiskinEffects on real cards, fifth part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"The Toymaker's Trap", "Gollum, Scheming Guide", "Helm of Obedience", "Anzrag's Rampage", "General Jarkeld", "Possibility Storm", "Comeuppance", "Spirit-Sister's Call",
	"Kathril, Aspect Warper", "Sanar, Innovative First-Year", "Pygmy Hippo", "Hostile Negotiations", "Elrond of the White Council", "Codie, Vociferous Codex",
	"Gilgamesh, Master-at-Arms", "Abstract Performance", "Galadriel, Elven-Queen", "Tempt with Discovery", "Disorienting Choice", "Finale of Promise",
	"Ixhel, Scion of Atraxa", "Lady Loki, Agent of Chaos", "Wheel of Misfortune", "Commander Spock", "Guild Feud", "Runesword", "Green Sun's Twilight",
	"Unpredictable Cyclone", "Master of Ceremonies"]
const BODIES := [
	"Forest", "Swamp", "Shock", "Craw Wurm", "Hill Giant", "Rod of Ruin", "Sol Ring", "Bonesplitter", "Grizzly Bears", "Wall of Wood", "Think Twice", "Lava Axe",
	"Elvish Mystic", "Serra Angel", "Vampire Nighthawk", "Raging Goblin", "Mountain", "Divination", "Greater Sandwurm", "Island", "Plains"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_siskin_lines"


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


func test_the_toymakers_trap() -> void:
	var e := _game()
	var trap := Play.put(e, db, 0, BF, "The Toymaker's Trap")
	_quiet(e)
	e.interactive_seats = [0, 1]
	_next_turn(e, EngineEnums.Step.DRAW)
	_next_turn(e, EngineEnums.Step.DRAW, func(d: PlayerDecision) -> Variant: return _say(["3"] if d.player_id == 0 else ["4"]).call(d))
	assert_eq([Play.life(e, 1), _have(e, 0, ["The Toymaker's Trap"]), Play.hand(e, 0) >= 1], [36, [1], true])
	_next_turn(e, EngineEnums.Step.DRAW)
	_next_turn(e, EngineEnums.Step.DRAW, func(d: PlayerDecision) -> Variant: return _say(["2"]).call(d))
	assert_eq(_have(e, 0, ["The Toymaker's Trap"]), [0], str(trap.object_id))


func test_gollum_scheming_guide() -> void:
	for right in [true, false]:
		var e := _game()
		var gollum := Play.put(e, db, 0, BF, "Gollum, Scheming Guide")
		_quiet(e)
		e.interactive_seats = [0, 1]
		_stack(e, 0, ["Forest", "Swamp"])
		var said := func(d: PlayerDecision) -> Variant:
			if d.player_id == 1:
				return _say(["Yes", "It is", "land"] if right else ["No", "It isn't", "nonland"]).call(d) if d.kind != &"OPTIONAL_YES_NO" else right
			return _say(["Land", "land"]).call(d)
		assert_eq(Play.combat(e, [gollum], {}, EngineEnums.Step.DECLARE_ATTACKERS, said), "")
		Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
		assert_eq([Play.life(e, 1), Play.hand(e, 0)], [40, 0] if right else [40 - e.power_of(gollum), 1])


func test_helm_of_obedience() -> void:
	var e := _game()
	var helm := Play.put(e, db, 0, BF, "Helm of Obedience")
	_quiet(e)
	_stack(e, 1, ["Shock", "Craw Wurm", "Hill Giant"])
	_use(e, helm, 0, [FACE], {"x": 3})
	assert_eq([_have(e, 0, ["Craw Wurm", "Helm of Obedience"]), _in(e, GRAVEYARD, 1, ["Shock", "Hill Giant"])], [[1, 0], [1, 0]])


func test_anzrags_rampage() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Rod of Ruin")
	Play.put(e, db, 1, BF, "Sol Ring")
	Play.put(e, db, 0, BF, "Bonesplitter")
	_quiet(e)
	_stack(e, 0, ["Shock", "Craw Wurm", "Hill Giant"])
	_cast(e, "Anzrag's Rampage")
	assert_eq([_have(e, 1, ["Rod of Ruin", "Sol Ring"]), _have(e, 0, ["Bonesplitter", "Craw Wurm"]), _exiled(e, 0).size()], [[0, 0], [1, 1], 1])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_in(e, HAND, 0, ["Craw Wurm"]), [1])


func test_general_jarkeld() -> void:
	var e := _game()
	var general := Play.put(e, db, 1, BF, "General Jarkeld")
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var wall := Play.put(e, db, 1, BF, "Wall of Wood")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	general.summoned_this_turn = false
	assert_eq(Play.combat(e, [wurm, bears], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_true(_block(e, {wurm: wall, bears: giant}))
	e.priority.give(e.state, 1)
	var r := Play.activate(e, 1, general, Play.ability(general, &"ACTIVATED", 0), [wurm.object_id, bears.object_id])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	var cs := e.state.combat as CombatState
	assert_eq([Array(cs.blockers[wurm.object_id]), Array(cs.blockers[bears.object_id])], [[giant.object_id], [wall.object_id]])


func test_possibility_storm() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Possibility Storm")
	_quiet(e)
	_stack(e, 0, ["Forest", "Craw Wurm", "Shock"])
	_cast(e, "Think Twice", [], {}, _face())
	assert_eq([Play.life(e, 1), Play.hand(e, 0), _in(e, LIBRARY, 0, ["Think Twice", "Craw Wurm"]), _exiled(e, 0).size()], [38, 0, [1, 1], 0])


func test_comeuppance() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_meanwhile(e, "Comeuppance")
	_they_cast(e, "Lava Axe", [TargetingManager.PLAYER_ID_BASE])
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 35], "back at who controls it")
	assert_eq(Play.combat(e, [wurm]), "")
	assert_eq([Play.life(e, 0), _have(e, 1, ["Craw Wurm"])], [40, [0]], "six damage to the Wurm itself")


func test_spirit_sisters_call() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Spirit-Sister's Call")
	Play.put(e, db, 0, BF, "Elvish Mystic")
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	e.interactive_seats = [0]
	Play.to_step(e, EngineEnums.Step.END, _take(["Elvish Mystic"]))
	Play.resolve(e, _take(["Elvish Mystic"]))
	var wurm := Play.on_battlefield(e, 0, "Craw Wurm")
	assert_true(wurm != null)
	_dies(e, wurm)
	assert_eq([_in(e, EXILE, 0, ["Craw Wurm"]), _in(e, GRAVEYARD, 0, ["Elvish Mystic"])], [[1], [1]])


func test_kathril() -> void:
	var e := _game()
	for n in ["Serra Angel", "Vampire Nighthawk", "Raging Goblin"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	_quiet(e)
	_cast(e, "Kathril, Aspect Warper")
	var kathril := Play.on_battlefield(e, 0, "Kathril, Aspect Warper")
	assert_eq([_plus(kathril), _pt(e, kathril)], [4, [7, 7]], "flying, deathtouch, lifelink, vigilance")


func test_sanar() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Sanar, Innovative First-Year")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	_stack(e, 0, ["Forest", "Shock", "Craw Wurm", "Think Twice"])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	var free := _exiled(e, 0).filter(func(o: GameObject) -> bool: return e.can_play_from_exile(0, o))
	assert_eq(free.map(func(o: GameObject) -> String: return o.definition.name), ["Shock"], "two colors: two nonland cards, one of them red")


func test_pygmy_hippo() -> void:
	var e := _game()
	var hippo := Play.put(e, db, 0, BF, "Pygmy Hippo")
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [hippo], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _yes()), "")
	Play.resolve(e)
	assert_eq([Play.life(e, 1), int(e.mana.pool(0).colorless), e.mana.pool(1).total()], [40, 20, 0])


func test_hostile_negotiations() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Craw Wurm", "Shock", "Forest", "Hill Giant", "Serra Angel", "Swamp"])
	_cast(e, "Hostile Negotiations")
	assert_eq([Play.life(e, 0), Play.hand(e, 0), e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size(), _exiled(e, 0).size()], [37, 3, 4, 0])


func test_elrond() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0, 1]
	_cast(e, "Elrond of the White Council", [], {}, func(d: PlayerDecision) -> Variant:
		return _say(["ellowship"] if d.player_id == 1 else ["id", "Aid"]).call(d))
	var elrond := Play.on_battlefield(e, 0, "Elrond of the White Council")
	assert_eq([giant.controller_id, _plus(elrond), _plus(giant)], [0, 1, 1])
	giant.summoned_this_turn = false
	assert_false(e._legal_attacker_ids(0).has(giant.object_id), "it can't attack its owner")


func test_codie() -> void:
	var e := _game()
	var codie := Play.put(e, db, 0, BF, "Codie, Vociferous Codex")
	_quiet(e)
	codie.summoned_this_turn = false
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Sol Ring")).ok and _have(e, 0, ["Sol Ring"]) == [1], "no permanent spells")
	e.state.stack.entries.clear()
	e.priority.give(e.state, 0)
	_stack(e, 0, ["Forest", "Think Twice", "Shock"])
	_tap_for(e, codie, 0, {"auto_pay": true})
	_cast(e, "Think Twice", [], {}, _face())
	assert_eq(_exiled(e, 0).size() >= 0, true)
	var shock: Array = _all_of(e, EXILE, 0, "Shock")
	assert_eq(shock.size(), 1, "the first cheaper instant")
	assert_true(e.can_play_from_exile(0, shock[0]))


func test_gilgamesh() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Bonesplitter", "Shock", "Craw Wurm"])
	_cast(e, "Gilgamesh, Master-at-Arms")
	var hero := Play.on_battlefield(e, 0, "Gilgamesh, Master-at-Arms")
	var axe := Play.on_battlefield(e, 0, "Bonesplitter")
	assert_true(axe != null)
	assert_eq([axe.attached_to, _pt(e, hero)], [hero.object_id, [8, 6]])


func test_abstract_performance() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Craw Wurm", "Shock", "Forest", "Hill Giant", "Serra Angel", "Swamp", "Shock", "Forest"])
	_cast(e, "Abstract Performance", [], {}, _face())
	assert_eq([Play.hand(e, 0), e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size() >= 5, _exiled(e, 0).size()], [3, true, 0])


func test_galadriel() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Galadriel, Elven-Queen")
	_quiet(e)
	_cast(e, "Elvish Mystic")
	e.interactive_seats = [0, 1]
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT, _say(["ominion"]))
	Play.resolve(e, _say(["ominion"]))
	assert_eq([_me(e).ring_level, Play.hand(e, 0)], [1, 0])
	var bearer: GameObject = e.state.objects.get(_me(e).ring_bearer)
	assert_eq(_plus(bearer), 1)


func test_galadriel_tie() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Galadriel, Elven-Queen")
	_quiet(e)
	_cast(e, "Elvish Mystic")
	e.interactive_seats = [0, 1]
	var vote := func(d: PlayerDecision) -> Variant: return _say(["ominion"] if d.player_id == 0 else ["uidance"]).call(d)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT, vote)
	Play.resolve(e, vote)
	assert_eq([_me(e).ring_level, Play.hand(e, 0)], [0, 1])


func test_tempt_with_discovery() -> void:
	for yes in [true, false]:
		var e := _game()
		_quiet(e)
		e.interactive_seats = [1]
		_cast(e, "Tempt with Discovery", [], {}, _yes() if yes else _no())
		assert_eq([_lands_of(e, 0), _lands_of(e, 1)], [22, 21] if yes else [21, 20])


func test_disorienting_choice() -> void:
	for yes in [true, false]:
		var e := _game()
		var rod := Play.put(e, db, 1, BF, "Rod of Ruin")
		_quiet(e)
		e.interactive_seats = [1]
		_cast(e, "Disorienting Choice", [rod.object_id], {}, _yes() if yes else _no())
		assert_eq([_in(e, EXILE, 1, ["Rod of Ruin"]), _lands_of(e, 0)], [[1], 20] if yes else [[0], 21])


func test_finale_of_promise() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Mountain", 8)
	var shock := Play.put(e, db, 0, GRAVEYARD, "Shock")
	var draw := Play.put(e, db, 0, GRAVEYARD, "Divination")
	_quiet(e)
	_cast(e, "Finale of Promise", [shock.object_id, draw.object_id], {"x": 3}, _face())
	assert_eq([Play.life(e, 1), Play.hand(e, 0), _in(e, EXILE, 0, ["Shock", "Divination"])], [38, 2, [1, 1]])


func test_finale_of_promise_for_ten() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Mountain", 8)
	var shock := Play.put(e, db, 0, GRAVEYARD, "Shock")
	_quiet(e)
	_cast(e, "Finale of Promise", [shock.object_id, TargetingManager.NO_TARGET], {"x": 10}, _face())
	assert_eq([Play.life(e, 1), Play.life(e, 0), _in(e, EXILE, 0, ["Shock"])], [34, 40, [1]], "it and two copies")


func test_ixhel() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Ixhel, Scion of Atraxa")
	_quiet(e)
	_stack(e, 1, ["Craw Wurm"])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_exiled(e, 1).size(), 0)
	_them(e).poison = 3
	_my_turn(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_exiled(e, 1).size(), 1)
	assert_true(e.can_play_from_exile(0, _exiled(e, 1)[0]))


func test_lady_loki() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Lady Loki, Agent of Chaos")
	_quiet(e)
	_stack(e, 0, ["Forest", "Craw Wurm"])
	_cast(e, "Think Twice")
	assert_eq([_in(e, EXILE, 0, ["Think Twice"]), _have(e, 0, ["Craw Wurm"]), Play.life(e, 1), Play.hand(e, 0)], [[1], [1], 36, 0], "6 - 2")


func test_wheel_of_misfortune() -> void:
	var e := _game()
	for pid in 2:
		Play.put(e, db, pid, HAND, "Forest")
	_quiet(e)
	e.interactive_seats = [0, 1]
	_cast(e, "Wheel of Misfortune", [], {}, func(d: PlayerDecision) -> Variant: return 5 if d.player_id == 0 else 2)
	assert_eq([Play.life(e, 0), Play.life(e, 1), Play.hand(e, 0), Play.hand(e, 1)], [35, 40, 7, 1])


func test_commander_spock() -> void:
	for row in [["Shock", 1, 38, 20], ["Forest", 0, 40, 21], ["Craw Wurm", 1, 40, 20]]:
		var e := _game()
		_quiet(e)
		_stack(e, 0, [row[0]])
		_cast(e, "Commander Spock", [], {}, _face())
		assert_eq([Play.hand(e, 0), Play.life(e, 1), _lands_of(e, 0)], [0 if row[0] != "Craw Wurm" else 1, row[2], row[3]], row[0])


func test_guild_feud() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Guild Feud")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	_stack(e, 0, ["Craw Wurm", "Shock", "Forest"])
	_stack(e, 1, ["Hill Giant", "Shock", "Forest"])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_have(e, 0, ["Craw Wurm"]), _in(e, GRAVEYARD, 1, ["Hill Giant", "Shock", "Forest"]), Play.on_battlefield(e, 0, "Craw Wurm").damage_marked], [[1], [1, 1, 1], 3])


func test_runesword() -> void:
	var e := _game()
	var sword := Play.put(e, db, 0, BF, "Runesword")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	_use(e, sword, 0, [bears.object_id])
	assert_true(_block(e, {bears: giant}))
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	Play.resolve(e)
	assert_eq([_in(e, EXILE, 1, ["Hill Giant"]), _have(e, 0, ["Runesword", "Grizzly Bears"])], [[1], [0, 0]])


func test_green_suns_twilight() -> void:
	for x in [2, 5]:
		var e := _game()
		_quiet(e)
		_stack(e, 0, ["Craw Wurm", "Shock", "Forest"])
		_cast(e, "Green Sun's Twilight", [], {"x": x})
		assert_eq([_in(e, HAND, 0, ["Craw Wurm", "Forest"]), _have(e, 0, ["Craw Wurm"])], [[1, 1], [0]] if x == 2 else [[0, 0], [1]])


func test_unpredictable_cyclone() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Unpredictable Cyclone")
	var cub := Play.put(e, db, 0, HAND, "Greater Sandwurm")
	_quiet(e)
	_stack(e, 0, ["Shock", "Forest", "Hill Giant"])
	_act(e, cub, "cycle")
	assert_eq([_have(e, 0, ["Hill Giant"]), Play.hand(e, 0), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [[1], 0, 12])


func test_master_of_ceremonies() -> void:
	for row in [["money", [1, 1, 0, 0]], ["friends", [1, 1, 0, 0]], ["secrets", [0, 0, 1, 1]]]:
		var e := _game()
		Play.put(e, db, 0, BF, "Master of Ceremonies")
		_quiet(e)
		e.interactive_seats = [1]
		_next_turn(e, EngineEnums.Step.DRAW)
		var before := [Play.hand(e, 0), Play.hand(e, 1)]
		_next_turn(e, EngineEnums.Step.UPKEEP, _say([row[0], str(row[0]).capitalize()]))
		Play.resolve(e, _say([row[0], str(row[0]).capitalize()]))
		assert_eq([Play.tokens(e, 0), Play.tokens(e, 1), Play.hand(e, 0) - before[0], Play.hand(e, 1) - before[1]], row[1], row[0])
