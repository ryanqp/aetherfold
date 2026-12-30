@tool
extends McpTestSuite
## The rules of LarkWords and LarkEffects on real cards, fourth part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Foraging Wickermaw", "Hawkeye, Master Marksman", "Shadrix Silverquill", "Maeve, Insidious Singer", "Noxious Vapors", "Pippin, Guard of the Citadel",
	"Yosei, the Morning Star", "Captured by the Consulate", "Crypsis", "Norin, Swift Survivalist", "Oath of Lim-Dûl", "Phosphorescent Feast", "Combustion Man",
	"Conjured Currency", "Evendo Brushrazer", "SOLDIER Military Program", "Savior of Ollenbock", "Toph, Hardheaded Teacher", "Bandit's Talent", "Firesong and Sunspeaker",
	"Forge Anew", "Jin Sakai, Ghost of Tsushima", "Magmatic Galleon", "Miles Morales", "Norn's Decree", "Wolverine, Fierce Fighter", "Agency Coroner",
	"Invasion of Pyrulea", "Lavinia, Azorius Renegade", "Maximum Carnage", "Secret Arcade", "Song of Inspiration", "Exert Influence", "Grifter's Blade", "Life and Limb",
	"Ral Zarek, Guest Lecturer", "Glittering Lion", "Glowcap Lantern", "Hidetsugu Consumes All", "Initiate of Blood", "Legerdemain"]
const BODIES := [
	"Island", "Grizzly Bears", "Shock", "Lightning Bolt", "Opt", "Ornithopter", "Hill Giant", "Prodigal Sorcerer", "Rampant Growth", "Llanowar Elves", "Shivan Dragon",
	"Elite Vanguard", "Serra Angel", "Introduction to Prophecy", "Mountain", "Healing Salve", "Loxodon Warhammer", "Barbed Servitor", "Dismember", "Gut Shot", "Forest",
	"Plains", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_lark_rest"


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

func test_foraging_wickermaw() -> void:
	var e := _game()
	_stack(e, 0, ["Island", "Island"])
	_cast(e, "Foraging Wickermaw")
	var crow := Play.on_battlefield(e, 0, "Foraging Wickermaw")
	var r := _mana_from(e, crow, "R")
	assert_true(r.ok, r.error)
	assert_eq([_pool(e)[3], _is(crow, {"color": "R"}), _is(crow, {"color": "G"})], [1, true, false], "it's red now")
	assert_false(_mana_from(e, crow, "G").ok, "once a turn")


func _mana_from(e: RulesEngine, o: GameObject, color: String) -> SubmitResult:
	var a := GameAction.new()
	a.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	a.player_id = 0
	a.object_id = o.object_id
	a.ability_id = Play.ability(o, &"MANA").ability_id
	a.extra = {"color": [color], "auto_pay": true}
	return e.submit(a)


func test_hawkeye() -> void:
	var e := _game()
	var archer := Play.put(e, db, 0, BF, "Hawkeye, Master Marksman")
	_quiet(e)
	var before := _tapped(e)
	assert_eq(Play.combat(e, [archer]), "")
	assert_true(Play.life(e, 1) in [36, 38], "he hits for 2, and may shoot for 2 more: %d" % Play.life(e, 1))
	assert_true(_tapped(e) - before >= 1, "tapped, and paid for his arrows")


func test_shadrix_silverquill() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Shadrix Silverquill")
	_quiet(e)
	e.interactive_seats = [0]
	var asked: Array = []
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT, func(d: PlayerDecision) -> Variant:
		asked.append(d.prompt)
		return null)
	Play.resolve(e)
	var done := [Play.tokens(e, 0) + Play.tokens(e, 1), Play.hand(e, 0) + Play.hand(e, 1)]
	assert_true(done[0] + done[1] >= 1, "two of three modes: %s %s" % [done, asked])


func test_maeve() -> void:
	var e := _game()
	var singer := Play.put(e, db, 0, BF, "Maeve, Insidious Singer")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_use(e, singer, 0, [bear.object_id])
	assert_true(_is(bear, {"goaded": true}))


func test_noxious_vapors() -> void:
	var e := _game()
	for n in ["Shock", "Lightning Bolt", "Opt", "Island"]:
		Play.put(e, db, 1, HAND, n)
	for n in ["Grizzly Bears", "Ornithopter"]:
		Play.put(e, db, 0, HAND, n)
	_cast(e, "Noxious Vapors")
	assert_eq([Play.hand(e, 1), _in(e, HAND, 1, ["Opt", "Island"])], [3, [1, 1]], "one red, one blue, the land")
	assert_eq(_in(e, HAND, 0, ["Grizzly Bears", "Ornithopter"]), [1, 0], "a colorless card isn't kept")


func test_pippin() -> void:
	var e := _game()
	var pippin := Play.put(e, db, 0, BF, "Pippin, Guard of the Citadel")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	_use(e, pippin, 0, [bear.object_id], {}, _say(["nstant"]))
	e.priority.give(e.state, 1)
	assert_false(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Shock"), [bear.object_id]).ok, "protection from instants")


func test_yosei() -> void:
	var e := _game()
	var dragon := Play.put(e, db, 0, BF, "Yosei, the Morning Star")
	_quiet(e)
	e.destroy_permanent(dragon)
	Play.resolve(e)
	var tapped := func() -> int: return e.state.zones.get_zone(BF, 0).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == 1 and (e.state.objects[id] as GameObject).tapped).size()
	assert_eq(tapped.call(), 5)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([e.state.active_player_id, tapped.call()], [1, 5], "no untap step")


func test_captured_by_the_consulate() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Captured by the Consulate", [giant.object_id])
	_they_cast(e, "Shock", [bear.object_id])
	assert_eq([bear.damage_marked, giant.damage_marked, _have(e, 0, ["Grizzly Bears"])], [0, 2, [1]])
	assert_true(e.layers.combat_restricted(e.state, giant, true), "it can't attack")


func test_crypsis() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var pinger := Play.put(e, db, 1, BF, "Prodigal Sorcerer")
	bear.tapped = true
	_quiet(e)
	_cast(e, "Crypsis", [bear.object_id])
	assert_false(bear.tapped)
	e.priority.give(e.state, 1)
	assert_false(Play.activate(e, 1, pinger, Play.ability(pinger, &"ACTIVATED", 0), [bear.object_id]).ok, "from creatures")


func test_norin() -> void:
	var e := _game()
	var norin := Play.put(e, db, 0, BF, "Norin, Swift Survivalist")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	assert_false(e._can_block(norin.object_id, 0), "it can't block")
	assert_eq(Play.combat(e, [bear], {bear: giant}), "")
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _in(e, EXILE, 0, ["Grizzly Bears"])], [[0], [1]])
	var gone: GameObject = e.state.objects[int(e.state.zones.get_zone(EXILE, 0).object_ids[0])]
	assert_true(Play.cast(e, 0, gone).ok)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [1])


func test_oath_of_lim_dul() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Oath of Lim-Dûl")
	_quiet(e)
	var mine := func() -> int: return e.state.zones.get_zone(BF, 0).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == 0).size()
	var before: int = mine.call()
	_they_cast(e, "Shock", [ME])
	assert_eq([before - int(mine.call()), _have(e, 0, ["Oath of Lim-Dûl"])], [2, [1]], "one for each life")


func test_phosphorescent_feast() -> void:
	var e := _game()
	for n in ["Rampant Growth", "Llanowar Elves", "Shock"]:
		Play.put(e, db, 0, HAND, n)
	_cast(e, "Phosphorescent Feast")
	assert_eq(Play.life(e, 0), 44, "two green symbols")


func test_combustion_man() -> void:
	var e := _game()
	var man := Play.put(e, db, 0, BF, "Combustion Man")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [man], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	var hit := Play.life(e, 1) == 36
	assert_true(hit or Play.life(e, 1) == 40)
	var theirs: int = e.state.zones.get_zone(BF, 0).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == 1).size()
	assert_eq(theirs, 21 if hit else 20, "one or the other")
	assert_true(giant != null)


func test_conjured_currency() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Conjured Currency")
	Play.put(e, db, 1, BF, "Shivan Dragon")
	_quiet(e)
	e.interactive_seats = [0]
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP, _say(["Shivan Dragon", "Yes"]))
	assert_eq([_have(e, 0, ["Shivan Dragon", "Conjured Currency"]), _have(e, 1, ["Shivan Dragon", "Conjured Currency"])], [[1, 0], [0, 1]])


func test_evendo_brushrazer() -> void:
	var e := _game()
	var bug := Play.put(e, db, 0, BF, "Evendo Brushrazer")
	_stack(e, 0, ["Shock"])
	_quiet(e)
	_tap_for(e, bug)
	assert_eq([_pool(e)[3], _in(e, EXILE, 0, ["Shock"])], [2, [1]])
	var shock: GameObject = e.state.objects[int(e.state.zones.get_zone(EXILE, 0).object_ids[0])]
	assert_true(Play.cast(e, 0, shock, [FACE]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38)


func test_soldier_military_program() -> void:
	for boss in [false, true]:
		var e := _game()
		Play.put(e, db, 0, BF, "SOLDIER Military Program")
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		bear.is_commander = boss
		var veteran := Play.put(e, db, 0, BF, "Elite Vanguard")
		_quiet(e)
		Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
		Play.resolve(e)
		var got := [Play.tokens(e, 0), _plus(veteran)]
		assert_true(got == [1, 1] if boss else got in [[1, 0], [0, 1]], "%s %s" % [boss, got])


func test_savior_of_ollenbock() -> void:
	var e := _game()
	var savior := Play.put(e, db, 0, BF, "Savior of Ollenbock")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	assert_eq(Play.combat(e, [savior, giant]), "")
	assert_eq([_plus(savior), _have(e, 1, ["Serra Angel"])], [1, [0]], "trained")
	e.destroy_permanent(savior)
	Play.resolve(e)
	assert_eq(_have(e, 1, ["Serra Angel"]), [1], "back under its owner's control")


func test_toph() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Toph, Hardheaded Teacher")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	_cast(e, "Introduction to Prophecy")
	var grown: Array = []
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var o: GameObject = e.state.objects[int(id)]
		if _plus(o) > 0:
			grown.append(_plus(o))
	var total: int = grown.reduce(func(a: int, b: int) -> int: return a + b, 0)
	assert_eq(total, 3, "one, and two for the Lesson: %s" % [grown])


func test_bandits_talent() -> void:
	var e := _game()
	Play.put(e, db, 1, HAND, "Island")
	Play.put(e, db, 1, HAND, "Island")
	Play.put(e, db, 1, HAND, "Mountain")
	_cast(e, "Bandit's Talent")
	assert_eq(Play.hand(e, 1), 1, "no nonland card to discard")
	var e2 := _game()
	Play.put(e2, db, 1, HAND, "Island")
	Play.put(e2, db, 1, HAND, "Shock")
	Play.put(e2, db, 1, HAND, "Mountain")
	_cast(e2, "Bandit's Talent")
	assert_eq([Play.hand(e2, 1), _in(e2, GRAVEYARD, 1, ["Shock"])], [2, [1]], "one nonland card is enough")


func test_firesong_and_sunspeaker() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Firesong and Sunspeaker")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [42, 38], "lifelink")
	_cast(e, "Healing Salve", [], {"modes": [0]})
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [45, 35], "a white spell")


func test_forge_anew() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Loxodon Warhammer")
	_quiet(e)
	_cast(e, "Forge Anew")
	var hammer := Play.on_battlefield(e, 0, "Loxodon Warhammer")
	assert_true(hammer != null)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	var before := _tapped(e)
	_equip(e, hammer, bear)
	assert_eq([hammer.attached_to == bear.object_id, _tapped(e) - before], [true, 0], "in combat, for nothing")
	var elf := Play.put(e, db, 0, BF, "Llanowar Elves")
	_equip(e, hammer, elf)
	assert_eq([hammer.attached_to == elf.object_id, _tapped(e) - before], [true, 3], "only the first")


func _equip(e: RulesEngine, gear: GameObject, to: GameObject) -> void:
	for ab in e.state.layers.abilities_for(e.state, gear):
		if (ab as Ability).kind == &"ACTIVATED":
			var r := Play.activate(e, 0, gear, ab, [to.object_id])
			assert_true(r.ok, r.error)
			Play.resolve(e)
			return


func test_jin_sakai() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Jin Sakai, Ghost of Tsushima")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _say(["Standoff"])), "")
	assert_eq([Play.life(e, 1), Play.hand(e, 0)], [36, 0], "double strike")


func test_magmatic_galleon() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Magmatic Galleon")
	assert_eq([_have(e, 1, ["Grizzly Bears"]), Play.tokens(e, 0)], [[0], 1], "three too many: a Treasure")


func test_miles_morales() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Miles Morales")
	assert_eq(_plus(bear) + _plus(giant) + _plus(Play.on_battlefield(e, 0, "Miles Morales")), 2)
	_use(e, Play.on_battlefield(e, 0, "Miles Morales"), 0)
	var hero := Play.on_battlefield(e, 0, "Ultimate Spider-Man")
	assert_true(hero != null and e.has_keyword(hero, "First strike"))


func test_norns_decree() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Norn's Decree")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [bear, giant]), "")
	assert_eq([e.state.players[1].poison, Play.life(e, 0)], [1, 35], "one counter for the two of them")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var before := Play.hand(e, 0)
	assert_eq(Play.combat(e, [mine]), "")
	assert_eq(Play.hand(e, 0) - before, 1, "a poisoned player attacked")


func test_wolverine() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Wolverine, Fierce Fighter")
	var logan := Play.on_battlefield(e, 0, "Wolverine, Fierce Fighter")
	assert_eq([_have(e, 1, ["Hill Giant"]), logan.damage_marked], [[0], 3])
	_they_cast(e, "Shock", [logan.object_id])
	assert_eq([_have(e, 0, ["Wolverine, Fierce Fighter"]), logan.damage_marked], [[1], 2], "the older damage healed")
	assert_true(giant != null)


func test_agency_coroner() -> void:
	var e := _game()
	var ogre := Play.put(e, db, 0, BF, "Agency Coroner")
	_quiet(e)
	_cast(e, "Barbed Servitor")
	_use(e, ogre, 0)
	assert_eq([Play.hand(e, 0), _have(e, 0, ["Barbed Servitor"])], [2, [0]], "suspected")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_use(e, ogre, 0)
	assert_eq(Play.hand(e, 0), 3)


func test_invasion_of_pyrulea() -> void:
	var e := _game()
	_cast(e, "Invasion of Pyrulea")
	assert_eq([Play.hand(e, 0), _have(e, 0, ["Invasion of Pyrulea"])], [1, [1]], "an Island on top")


func test_lavinia() -> void:
	var e := Play.new_game(db, "Island")
	e.cards = db
	Play.put(e, db, 0, BF, "Lavinia, Azorius Renegade")
	Play.lands(e, db, 1, "Mountain", 1)
	_quiet(e)
	e.priority.give(e.state, 1)
	assert_false(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Dismember"), [Play.on_battlefield(e, 0, "Lavinia, Azorius Renegade").object_id]).ok, "mana value 3, one land")
	e = Play.new_game(db, "Island")
	e.cards = db
	Play.put(e, db, 0, BF, "Lavinia, Azorius Renegade")
	Play.lands(e, db, 1, "Mountain", 1)
	Play.on_battlefield(e, 1, "Mountain").tapped = true
	_quiet(e)
	_they_cast(e, "Gut Shot", [ME])
	assert_eq([Play.life(e, 0), Play.life(e, 1), _in(e, GRAVEYARD, 1, ["Gut Shot"])], [40, 38, [1]], "paid with life: countered")


func test_maximum_carnage() -> void:
	var e := _game()
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Maximum Carnage")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.state.active_player_id, 1)
	assert_true(bear != null)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_pool(e)[3], 3)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([Play.life(e, 1), _have(e, 0, ["Maximum Carnage"])], [35, [0]])


func test_secret_arcade() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Secret Arcade")
	assert_eq([_is(bear, {"type": "enchantment"}), _is(bear, {"type": "creature"}), _is(Play.on_battlefield(e, 0, "Island"), {"type": "enchantment"})], [true, true, false])


func test_song_of_inspiration() -> void:
	var gains := {}
	for n in 25:
		var e := _game()
		e.state.rng.setup(n * 977 + 3)
		var a := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
		var b := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
		_cast(e, "Song of Inspiration", [a.object_id, b.object_id])
		assert_eq(_in(e, HAND, 0, ["Hill Giant", "Grizzly Bears"]), [1, 1])
		gains[Play.life(e, 0) - 40] = true
	var got: Array = gains.keys()
	got.sort()
	assert_eq(got, [0, 6], "their mana values on 15 or more")


func test_exert_influence() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Exert Influence", [giant.object_id])
	assert_eq(_have(e, 0, ["Hill Giant"]), [1], "three colors or more")
	e = Play.new_game(db, "Island")
	e.cards = db
	Play.lands(e, db, 0, "Island", 5)
	giant = Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Exert Influence", [giant.object_id])
	assert_eq(_have(e, 1, ["Hill Giant"]), [1], "one color")


func test_grifters_blade() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Grifter's Blade")
	assert_eq(_pt(e, bear), [3, 3])


func test_life_and_limb() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Life and Limb")
	_quiet(e)
	e.sba.check(e)
	var tree := Play.on_battlefield(e, 0, "Forest")
	assert_eq([_pt(e, tree), _is(tree, {"type": "creature"}), _is(tree, {"type": "land"}), _is(tree, {"subtype": "Saproling"}), _is(tree, {"color": "G"})], [[1, 1], true, true, true, true])
	assert_eq(_have(e, 0, ["Forest"]), [4])


func test_ral_zarek() -> void:
	var e := _game()
	var ral := Play.put(e, db, 0, BF, "Ral Zarek, Guest Lecturer")
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 0, HAND, "Opt")
	_quiet(e)
	_use(e, ral, 1, [FACE])
	assert_eq([Play.hand(e, 0), Play.hand(e, 1)], [1, 0])


func test_glittering_lion() -> void:
	var e := _game()
	var lion := Play.put(e, db, 1, BF, "Glittering Lion")
	_quiet(e)
	_cast(e, "Shock", [lion.object_id])
	assert_eq([_have(e, 1, ["Glittering Lion"]), lion.damage_marked], [[1], 0])
	var before := _tapped(e)
	_use(e, lion, 0)
	assert_eq(_tapped(e) - before, 3, "any player may")
	_cast(e, "Shock", [lion.object_id])
	assert_eq(_have(e, 1, ["Glittering Lion"]), [0])


func test_glowcap_lantern() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var lamp := Play.put(e, db, 0, BF, "Glowcap Lantern")
	lamp.attached_to = bear.object_id
	_quiet(e)
	e.sba.check(e)
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq([Play.hand(e, 0), _plus(bear)], [1, 0], "explored an Island")


func test_hidetsugu_consumes_all() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Llanowar Elves")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Hidetsugu Consumes All")
	assert_eq(_have(e, 1, ["Llanowar Elves", "Grizzly Bears", "Island"]), [0, 1, 4])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.state.zones.get_zone(GRAVEYARD, 1).object_ids.size(), 0)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var ogre := Play.on_battlefield(e, 0, "Vessel of the All-Consuming")
	assert_true(ogre != null and e.is_creature_now(ogre))


func test_initiate_of_blood() -> void:
	var e := _game()
	var ogre := Play.put(e, db, 0, BF, "Initiate of Blood")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_false(Play.activate(e, 0, ogre, Play.ability(ogre), [giant.object_id]).ok, "not hurt yet")
	e = _game()
	ogre = Play.put(e, db, 0, BF, "Initiate of Blood")
	giant = Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Shock", [giant.object_id])
	_use(e, ogre, 0, [giant.object_id])
	assert_eq([_have(e, 1, ["Hill Giant"]), Play.on_battlefield(e, 0, "Goka the Unjust") != null, _pt(e, ogre)], [[0], true, [4, 4]])


func test_legerdemain() -> void:
	var e := _game()
	var bird := Play.put(e, db, 0, BF, "Ornithopter")
	var hammer := Play.put(e, db, 1, BF, "Loxodon Warhammer")
	_quiet(e)
	_cast(e, "Legerdemain", [bird.object_id, hammer.object_id])
	assert_eq([bird.controller_id, hammer.controller_id], [1, 0])
