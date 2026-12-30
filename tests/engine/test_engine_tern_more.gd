@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, second part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Tsabo's Decree", "Sacred Boon", "Scars of the Veteran", "Lodestone Bauble", "Gate to the Aether", "God-Eternal Kefnet", "Sokrates, Athenian Teacher",
	"Sundering Stroke", "Genesis Hydra", "All-Out Assault", "Cabal Therapist", "Afterlife from the Loam", "Gideon's Triumph", "Reservoir Kraken", "The First Tyrannic War",
	"Flourishing Grapple", "Hog-Monkey Rampage", "Soul Search", "Dragon's Approach", "Disciple of Deceit", "Cry of the Carnarium", "Flayer of Loyalties",
	"Flames of the Blood Hand", "Aurelia, Exemplar of Justice", "Slicer, Hired Muscle"]
const BODIES := [
	"Grizzly Bears", "Runeclaw Bear", "Bear Cub", "Pact of the Serpent", "Bonesplitter", "Colossal Dreadmaw", "Burden of Greed", "Inscription of Abundance", "Serra Angel",
	"Air Elemental", "Chaotic Backlash", "Darksteel Citadel", "Anathemancer", "Oriss, Samite Guardian", "Hill Giant", "Shock", "Lightning Bolt", "Forest", "Swamp",
	"Shivan Dragon", "Divination", "Island", "Mountain", "Wall of Stone", "Wall of Wood", "Llanowar Elves", "Gideon Jura", "Hungering Hydra", "Wastes", "Vigilance",
	"Goblin Piker", "Kargan Dragonlord", "The Promise of Kahless", "Plains"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_tern_more"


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




## Targets the rival's face when that's on offer, else the first thing with one of these words in it.
func _face(words: Array = []) -> Callable:
	return func(d: PlayerDecision) -> Variant:
		for i in d.candidates.size():
			var c: Variant = d.candidates[i]
			if int((c as Dictionary).get("value", -1) if c is Dictionary and not (c as Dictionary).get("value") is String else c if c is int else -1) == FACE:
				return FACE
		return _say(words).call(d)


## Adds one lore counter and plays that chapter.
func _chapter(e: RulesEngine, saga: GameObject, answer: Callable = Callable()) -> void:
	e.triggers.add_lore(e, saga, 1)
	Play.resolve(e, answer)
	e.sba.check(e)


func test_pact_of_the_serpent() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Runeclaw Bear")
	Play.put(e, db, 1, BF, "Bear Cub")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Pact of the Serpent", [ME], {}, _say(["Bear"]))
	assert_eq([Play.hand(e, 0), Play.life(e, 0)], [2, 38], "your two, not their one")
	_cast(e, "Pact of the Serpent", [FACE], {}, _say(["Bear"]))
	assert_eq([Play.hand(e, 1), Play.life(e, 1)], [1, 39])


func test_what_they_control() -> void:
	var e := _game()
	for i in 2:
		Play.put(e, db, 0, BF, "Bonesplitter").tapped = true
	Play.put(e, db, 1, BF, "Bonesplitter").tapped = true
	Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var o: GameObject = e.state.objects[id]
		if Query.called(o) == "Bonesplitter":
			o.tapped = true
	_cast(e, "Burden of Greed", [ME])
	_cast(e, "Burden of Greed", [FACE])
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [38, 39])
	e = _game()
	Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Inscription of Abundance", [ME], {"modes": [1]})
	assert_eq(Play.life(e, 0), 46, "the greatest power among your creatures")
	e = _game()
	Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Inscription of Abundance", [], {"modes": [1]}, _face())
	assert_eq(Play.life(e, 1), 42)


func test_chaotic_backlash() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Serra Angel")
	Play.put(e, db, 1, BF, "Serra Angel")
	Play.put(e, db, 1, BF, "Air Elemental")
	_quiet(e)
	_cast(e, "Chaotic Backlash", [FACE])
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 36])
	_they_cast(e, "Chaotic Backlash", [ME])
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [38, 36])


func test_anathemancer() -> void:
	var e := _game()
	for i in 3:
		Play.put(e, db, 1, BF, "Darksteel Citadel")
	Play.put(e, db, 0, BF, "Darksteel Citadel")
	_quiet(e)
	_cast(e, "Anathemancer")
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 37])


func test_oriss() -> void:
	var e := _game()
	var oriss := Play.put(e, db, 0, BF, "Oriss, Samite Guardian")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, HAND, "Oriss, Samite Guardian")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	e.priority.give(e.state, 0)
	_use(e, oriss, 1, [FACE])
	assert_false(e._legal_attacker_ids(1).has(bear.object_id) and RulesEngine.CombatRules.may_attack(e, bear, 0))
	assert_true(RulesEngine.CombatRules.may_attack(e, mine, 1))


func test_tsabos_decree() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 0, BF, "Runeclaw Bear")
	Play.put(e, db, 1, HAND, "Bear Cub")
	Play.put(e, db, 1, HAND, "Shock")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Tsabo's Decree", [FACE], {}, _say(["Bear"]))
	assert_eq([_have(e, 1, ["Grizzly Bears", "Hill Giant"]), _have(e, 0, ["Runeclaw Bear"]), _in(e, HAND, 1, ["Bear Cub", "Shock"])], [[0, 1], [1], [0, 1]])


func test_sacred_boon() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Sacred Boon", [bear.object_id])
	_they_cast(e, "Shock", [bear.object_id])
	assert_eq([_have(e, 0, ["Grizzly Bears"]), bear.damage_marked], [[1], 0])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_pt(e, bear), [2, 4])


func test_scars_of_the_veteran() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Scars of the Veteran", [bear.object_id])
	_they_cast(e, "Lightning Bolt", [bear.object_id])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_pt(e, bear), [2, 5])
	e = _game()
	_cast(e, "Scars of the Veteran", [ME])
	_they_cast(e, "Lightning Bolt", [ME])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 40)


func test_lodestone_bauble() -> void:
	var e := _game("Shock")
	var bauble := Play.put(e, db, 0, BF, "Lodestone Bauble")
	var lands: Array = ["Forest", "Swamp"].map(func(n: String) -> int: return Play.put(e, db, 1, GRAVEYARD, n).object_id)
	_quiet(e)
	_use(e, bauble, 0, lands)
	var ids: Array[int] = e.state.zones.get_zone(LIBRARY, 1).object_ids
	var top := [Query.called(e.state.objects[ids[0]]), Query.called(e.state.objects[ids[1]])]
	top.sort()
	assert_eq(top, ["Forest", "Swamp"])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.hand(e, 1), Play.hand(e, 0)], [1, 0], "they draw at the next upkeep")


func test_gate_to_the_aether() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Gate to the Aether")
	_quiet(e)
	_stack(e, 1, ["Shivan Dragon"])
	_stack(e, 0, ["Shock"])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_have(e, 1, ["Shivan Dragon"]), [1])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(_in(e, LIBRARY, 0, ["Shock"]), [1], "stays on top")


func test_god_eternal_kefnet() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "God-Eternal Kefnet")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_stack(e, 0, ["Divination", "Island", "Island"])
	e.interactive_seats = [0]
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN, _yes())
	assert_eq([Play.hand(e, 0), _in(e, HAND, 0, ["Divination"]), _tapped(e)], [3, [1], 1], "the copy costs {2} less")


func test_sokrates() -> void:
	var e := _game()
	var sage := Play.put(e, db, 0, BF, "Sokrates, Athenian Teacher")
	sage.summoned_this_turn = false
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_true(e.has_keyword(sage, "Hexproof"))
	_use(e, sage, 0, [bear.object_id])
	assert_false(e.has_keyword(sage, "Hexproof"))
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq([Play.life(e, 1), Play.hand(e, 0), Play.hand(e, 1)], [40, 1, 1])


func test_sundering_stroke() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	Play.lands(e, db, 0, "Mountain", 3)
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var land: GameObject = e.state.objects[id]
		if land.controller_id == 0 and Query.called(land) != "Mountain":
			land.tapped = true
	_cast(e, "Sundering Stroke")
	assert_eq([_have(e, 1, ["Hill Giant"]), Play.life(e, 1)], [[0], 33], "seven red mana: 7 to each")
	assert_true(giant != null)
	e = _game()
	_cast(e, "Sundering Stroke")
	assert_eq(Play.life(e, 1), 33)


func test_genesis_hydra() -> void:
	var e := _game()
	_stack(e, 0, ["Island", "Grizzly Bears", "Hill Giant"])
	_cast(e, "Genesis Hydra", [], {"x": 3})
	Play.resolve(e)
	var hydra := Play.on_battlefield(e, 0, "Genesis Hydra")
	assert_eq([_have(e, 0, ["Grizzly Bears", "Hill Giant"]), _pt(e, hydra)], [[1, 0], [3, 3]], "mana value 4 is too much")


func test_all_out_assault() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "All-Out Assault")
	Play.resolve(e)
	assert_eq([_pt(e, bear), e.has_keyword(bear, "Deathtouch")], [[3, 3], true])
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.END_COMBAT), "")
	assert_false(bear.tapped, "untapped by the first attack")
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.END_COMBAT), "")
	assert_eq([Play.life(e, 1), bear.tapped], [34, true], "only once")


func test_cabal_therapist() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Cabal Therapist")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Lightning Bolt")
	_quiet(e)
	e.interactive_seats = [0]
	_my_turn(e, EngineEnums.Step.UPKEEP)
	var say := func(d: PlayerDecision) -> Variant: return "Shock" if d.link == "chosen_name" else _face(["Grizzly"]).call(d)
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN, say)
	Play.resolve(e, say)
	assert_eq([_have(e, 0, ["Grizzly Bears", "Cabal Therapist"]), _in(e, HAND, 1, ["Shock", "Lightning Bolt"])], [[0, 1], [0, 1]])


func test_afterlife_from_the_loam() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	var b := Play.put(e, db, 1, GRAVEYARD, "Shivan Dragon")
	_quiet(e)
	_cast(e, "Afterlife from the Loam", [a.object_id, b.object_id])
	assert_eq(_have(e, 0, ["Grizzly Bears", "Shivan Dragon"]), [1, 1])
	for n in ["Grizzly Bears", "Shivan Dragon"]:
		assert_true(_is(Play.on_battlefield(e, 0, n), {"subtype": "Zombie"}), n)


func test_gideons_triumph() -> void:
	for with_gideon in [false, true]:
		var e := _game()
		var bear := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
		var giant := Play.put(e, db, 1, BF, "Wall of Stone")
		var elf := Play.put(e, db, 1, BF, "Wall of Wood")
		Play.put(e, db, 1, BF, "Llanowar Elves")
		if with_gideon:
			_level(e, "Gideon Jura", 6)
		_quiet(e)
		assert_eq(Play.combat(e, [bear], {bear: [giant, elf]}, EngineEnums.Step.DECLARE_BLOCKERS), "")
		_meanwhile(e, "Gideon's Triumph", [FACE])
		var left: Array = _have(e, 1, ["Wall of Stone", "Wall of Wood", "Llanowar Elves"])
		assert_eq([int(left[0]) + int(left[1]), left[2]], [0 if with_gideon else 1, 1], str(with_gideon))


func test_reservoir_kraken() -> void:
	var e := _game()
	var kraken := Play.put(e, db, 0, BF, "Reservoir Kraken")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq([kraken.tapped, bear.tapped, Play.tokens(e, 0)], [true, true, 1])
	assert_false(e._can_block(bear.object_id, 1, _token(e, 0).object_id))
	e = _game()
	kraken = Play.put(e, db, 0, BF, "Reservoir Kraken")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq([kraken.tapped, Play.tokens(e, 0)], [false, 0], "nothing to tap")


func test_first_tyrannic_war() -> void:
	var e := _game()
	var saga := Play.put(e, db, 0, BF, "The First Tyrannic War")
	Play.put(e, db, 0, HAND, "Hungering Hydra")
	_quiet(e)
	saga.counters.erase("lore")
	_chapter(e, saga)
	var hydra := Play.on_battlefield(e, 0, "Hungering Hydra")
	assert_true(hydra != null)
	assert_eq(_plus(hydra), 20)
	_chapter(e, saga)
	assert_eq(_plus(hydra), 40)
	e = _game()
	saga = Play.put(e, db, 0, BF, "The First Tyrannic War")
	Play.put(e, db, 0, HAND, "Hill Giant")
	_quiet(e)
	saga.counters.erase("lore")
	_chapter(e, saga)
	assert_eq(_plus(Play.on_battlefield(e, 0, "Hill Giant")), 0, "no {X}")


func test_flourishing_grapple() -> void:
	var e := _game()
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	var maw := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Flourishing Grapple", [angel.object_id, maw.object_id])
	assert_eq([_have(e, 1, ["Serra Angel"]), maw.damage_marked], [[0], 0])


func test_hog_monkey_rampage() -> void:
	var e := _game()
	var maw := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Hog-Monkey Rampage", [maw.object_id, foe.object_id])
	assert_eq([_plus(maw), _have(e, 1, ["Hill Giant"]), maw.damage_marked], [1, [0], 3])
	e = _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	foe = Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Hog-Monkey Rampage", [bear.object_id, foe.object_id])
	assert_eq([_plus(foe), foe.damage_marked, _have(e, 0, ["Grizzly Bears"])], [0, 2, [0]])


func test_soul_search() -> void:
	for card in ["Shock", "Shivan Dragon", "Island"]:
		var e := _game()
		Play.put(e, db, 1, HAND, card)
		_cast(e, "Soul Search", [FACE])
		assert_eq([Play.tokens(e, 0), _in(e, EXILE, 1, [card])], [1 if card == "Shock" else 0, [0 if card == "Island" else 1]], card)


func test_dragons_approach() -> void:
	var e := _game()
	for i in 4:
		Play.put(e, db, 0, GRAVEYARD, "Dragon's Approach")
	_stack(e, 0, ["Island", "Shivan Dragon"])
	e.interactive_seats = [0]
	_cast(e, "Dragon's Approach", [], {}, _yes())
	assert_eq([Play.life(e, 1), _have(e, 0, ["Shivan Dragon"]), _in(e, EXILE, 0, ["Dragon's Approach"])], [37, [1], [5]])


func test_disciple_of_deceit() -> void:
	var e := _game()
	var rogue := Play.put(e, db, 0, BF, "Disciple of Deceit")
	_quiet(e)
	Play.put(e, db, 0, HAND, "Shock")
	_stack(e, 0, ["Island", "Island", "Lightning Bolt"])
	rogue.tapped = true
	_next_turn(e, EngineEnums.Step.DRAW)
	e.interactive_seats = [0]
	_next_turn(e, EngineEnums.Step.DRAW, _yes())
	assert_eq([_in(e, HAND, 0, ["Shock", "Lightning Bolt"]), _in(e, GRAVEYARD, 0, ["Shock"])], [[0, 1], [1]])


func test_cry_of_the_carnarium() -> void:
	var e := _game()
	var elf := Play.put(e, db, 1, BF, "Llanowar Elves")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	_quiet(e)
	_cast(e, "Shock", [elf.object_id])
	assert_eq(_in(e, GRAVEYARD, 1, ["Llanowar Elves"]), [1])
	_cast(e, "Cry of the Carnarium")
	assert_eq([_in(e, EXILE, 1, ["Llanowar Elves", "Grizzly Bears", "Hill Giant"])], [[1, 1, 0]])


func test_flayer_of_loyalties() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Wastes", 2)
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	bear.tapped = true
	_cast(e, "Flayer of Loyalties")
	Play.resolve(e)
	assert_eq([bear.controller_id, bear.tapped, _pt(e, bear), e.has_keyword(bear, "Trample"), e.has_keyword(bear, "Haste")], [0, false, [10, 10], true, true])


func test_flames_of_the_blood_hand() -> void:
	var e := _game()
	_cast(e, "Flames of the Blood Hand", [FACE])
	e.gain_life(1, 3)
	assert_eq(Play.life(e, 1), 36)
	_next_turn(e, EngineEnums.Step.DRAW)
	e.gain_life(1, 3)
	assert_eq(Play.life(e, 1), 39, "only this turn")


func test_aurelia() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Aurelia, Exemplar of Justice")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	var it := Play.on_battlefield(e, 0, "Aurelia, Exemplar of Justice")
	assert_eq([_pt(e, it), e.has_keyword(it, "Trample"), e.has_keyword(it, "Vigilance")], [[4, 5], true, true])


func test_slicer() -> void:
	var e := _game()
	var robot := Play.put(e, db, 0, BF, "Slicer, Hired Muscle")
	_quiet(e)
	e.interactive_seats = [0]
	_next_turn(e, EngineEnums.Step.DRAW, _yes())
	assert_eq([robot.controller_id, e.can_be_sacrificed(robot), robot.goaded_by.is_empty()], [1, false, false])
	_next_turn(e, EngineEnums.Step.DRAW, _yes())
	assert_eq(robot.controller_id, 0, "back at end of turn")
	_next_turn(e, EngineEnums.Step.DRAW, _no())
	assert_eq([robot.controller_id, Query.called(robot)], [0, "Slicer, High-Speed Antagonist"], "converted instead")


func test_the_promise_of_kahless() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Goblin Piker")
	Play.put(e, db, 0, GRAVEYARD, "Kargan Dragonlord")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 1, GRAVEYARD, "Kargan Dragonlord")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "The Promise of Kahless", [], {}, _yes())
	assert_eq([_have(e, 0, ["Goblin Piker", "Kargan Dragonlord", "Hill Giant"]), _in(e, GRAVEYARD, 1, ["Kargan Dragonlord"])], [[0, 1, 0], [1]])


func test_anathemancer_on_yourself() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Darksteel Citadel")
	for i in 3:
		Play.put(e, db, 0, BF, "Darksteel Citadel")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Anathemancer", [], {}, func(d: PlayerDecision) -> Variant: return ME if d.candidates.has(ME) else null)
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return ME if d.candidates.has(ME) else null)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [37, 40])
