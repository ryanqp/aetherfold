@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, third part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Heirloom Epic", "Myr Incubator", "Geth, Lord of the Vault", "Vesuvan Duplimancy", "Boros Strike-Captain", "Jiang Yanggu, Alone", "The Capitoline Triad",
	"Bösium Strip", "Invert the Skies", "Teyo, Geometric Tactician", "Declaration in Stone", "Quakebringer", "Grand Warlord Radha", "All Will Be One", "Vengeful Pharaoh",
	"Linessa, Zephyr Mage", "Eternal Dominion", "Moratorium Stone", "Curse of Surveillance", "Malik, Grim Manipulator", "Storrev, Devkarin Lich", "Eye of Yawgmoth",
	"Reyhan, Last of the Abzan", "Unnerving Assault", "Talent of the Telepath", "B'Elanna Torres, Scrapper", "Genku, Future Shaper", "Olivia, Crimson Bride", "War Barge",
	"Monoist Circuit-Feeder", "Touch of Moonglove", "Combat Calligrapher", "Invoke Justice", "Turncoat Kunoichi", "Geth's Summons", "Regna's Sanction", "Hallowed Respite",
	"Call the Spirit Dragons"]
const BODIES := [
	"Malevolent Noble", "Grizzly Bears", "Viscerid Drone", "Hill Giant", "Swamp", "Priest of Forgotten Gods", "Soldevi Adnate", "Serra Angel", "Bullseye, Death Dealer",
	"Transmutation Font", "Mountain", "Colossal Dreadmaw", "Shock", "Giant Growth", "Lightning Bolt", "Island", "Opt", "Plains", "Shivan Dragon", "Ancestral Recall",
	"Time Warp", "Sign in Blood", "Mind Rot", "Vampire's Bite", "Tome Scour", "Forest"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_robin_rest"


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
func _meanwhile(e: RulesEngine, card: String, targets: Array = [], extra: Dictionary = {}) -> void:
	e.priority.give(e.state, 0)
	_cast(e, card, targets, extra)


func _level(e: RulesEngine, card: String, loyalty: int = 9) -> GameObject:
	var o := Play.put(e, db, 0, BF, card)
	o.counters["loyalty"] = loyalty
	return o


func _aim_at(ids: Array) -> Callable:
	return func(d: PlayerDecision) -> Variant:
		for id in ids:
			if id in d.candidates:
				return id
		return null


func test_sacrifice_costs_with_two_kinds() -> void:
	## "an artifact or another creature", "a creature and a Swamp", "three artifact tokens with different names": every part counts
	var e := _game()
	var noble := Play.put(e, db, 0, BF, "Malevolent Noble")
	_quiet(e)
	assert_false(Play.activate(e, 0, noble, Play.ability(noble, &"ACTIVATED", 0)).ok, "not itself")
	for card in ["Grizzly Bears", "Heirloom Epic"]:
		Play.put(e, db, 0, BF, card)
		_use(e, noble, 0)
		assert_eq(_have(e, 0, [card, "Malevolent Noble"]), [0, 1])
	assert_eq(_plus(noble), 2)
	var drone := Play.put(e, db, 0, BF, "Viscerid Drone")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	var swamps: int = _have(e, 0, ["Swamp"])[0]
	_use(e, drone, 0, [foe.object_id], {}, Callable())
	assert_eq([_have(e, 1, ["Hill Giant"]), _have(e, 0, ["Swamp"])], [[0], [swamps - 1]])
	var priest := Play.put(e, db, 0, BF, "Priest of Forgotten Gods")
	while e.state.zones.get_zone(BF, 0).object_ids.any(func(i: int) -> bool: return e.state.objects[i].controller_id == 0 and i != priest.object_id and e.is_creature_now(e.state.objects[i])):
		for i in e.state.zones.get_zone(BF, 0).object_ids.duplicate():
			var o: GameObject = e.state.objects.get(i)
			if o != null and o.controller_id == 0 and o != priest and e.is_creature_now(o):
				e.state.zones.move(i, GRAVEYARD, 0)
	Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_false(Play.activate(e, 0, priest, Play.ability(priest, &"ACTIVATED", 0), [FACE]).ok, "two others are needed")


func test_soldevi_adnate_and_priest() -> void:
	var e := _game()
	var cleric := Play.put(e, db, 0, BF, "Soldevi Adnate")
	cleric.entered_turn = 1
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	Play.put(e, db, 0, BF, "Myr Incubator")
	Play.put(e, db, 0, BF, "Geth, Lord of the Vault")
	var ab := Play.ability(cleric, &"MANA", 0) if Play.ability(cleric, &"MANA", 0) != null else Play.ability(cleric, &"ACTIVATED", 0)
	assert_eq(e.costs.sacrifice_candidates(cleric, "a|black or artifact creature").size(), 2, "itself and Geth: a red creature or a plain artifact won't do")
	assert_true(ab != null)
	e.state.zones.move(cleric.object_id, HAND, 0)
	e = _game()
	var priest := Play.put(e, db, 0, BF, "Priest of Forgotten Gods")
	for card in ["Grizzly Bears", "Hill Giant"]:
		Play.put(e, db, 0, BF, card)
	Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	var held := Play.hand(e, 0)
	_use(e, priest, 0, [FACE])
	assert_eq([Play.life(e, 1), _have(e, 1, ["Serra Angel"]), _have(e, 0, ["Grizzly Bears", "Hill Giant", "Priest of Forgotten Gods"]), Play.hand(e, 0)], [38, [0], [0, 0, 1], held + 1])


func test_bullseye() -> void:
	var e := _game()
	var killer := Play.put(e, db, 0, BF, "Bullseye, Death Dealer")
	_quiet(e)
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	_use(e, killer, 1, [FACE])
	assert_eq([Play.life(e, 1), Play.hand(e, 0)], [38, 0])


func test_transmutation_font() -> void:
	var e := _game()
	var font := Play.put(e, db, 0, BF, "Transmutation Font")
	_quiet(e)
	_stack(e, 0, ["Heirloom Epic"])
	e.interactive_seats = [0]
	for kind in ["Blood", "Clue"]:
		font.tapped = false
		_use(e, font, 0, [], {}, _say([kind]))
	font.tapped = false
	assert_false(Play.activate(e, 0, font, Play.ability(font, &"ACTIVATED", 1)).ok, "only two names")
	e.priority.give(e.state, 0)
	font.tapped = false
	_use(e, font, 0, [], {}, _say(["Food"]))
	assert_eq(Play.tokens(e, 0), 3)
	font.tapped = false
	_use(e, font, 1)
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Heirloom Epic"])], [0, [1]])


func test_vesuvan_duplimancy() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Mountain", 3)
	Play.put(e, db, 0, BF, "Vesuvan Duplimancy")
	var hero := Play.put(e, db, 0, BF, "Boros Strike-Captain")
	var foe := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Shock", [foe.object_id])
	assert_eq(Play.tokens(e, 0), 0)
	_cast(e, "Giant Growth", [hero.object_id])
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Boros Strike-Captain"])], [1, [2]])


func test_jiang_yanggu() -> void:
	var e := _game()
	var loner := Play.put(e, db, 0, BF, "Jiang Yanggu, Alone")
	_quiet(e)
	Play.put(e, db, 0, HAND, "Shock")
	assert_eq(Play.combat(e, [loner], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([_plus(loner), _in(e, GRAVEYARD, 0, ["Shock"]), Play.hand(e, 0)], [1, [1], 1])


func test_capitoline_triad() -> void:
	var e := _game()
	var gods := Play.put(e, db, 0, BF, "The Capitoline Triad")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	for _i in 2:
		Play.put(e, db, 0, GRAVEYARD, "The Capitoline Triad")
	Play.put(e, db, 0, GRAVEYARD, "Colossal Dreadmaw")
	assert_false(Play.activate(e, 0, gods, Play.ability(gods, &"ACTIVATED", 0)).ok, "20 in all, the Dreadmaw isn't historic")
	e.priority.give(e.state, 0)
	Play.put(e, db, 0, GRAVEYARD, "The Capitoline Triad")
	_use(e, gods, 0)
	assert_eq([_pt(e, bear), _in(e, GRAVEYARD, 0, ["The Capitoline Triad", "Colossal Dreadmaw"])], [[9, 9], [0, 1]])


func test_bosium_strip() -> void:
	var e := _game()
	var strip := Play.put(e, db, 0, BF, "Bösium Strip")
	_quiet(e)
	_use(e, strip, 0)
	var under := Play.put(e, db, 0, GRAVEYARD, "Lightning Bolt")
	var top := Play.put(e, db, 0, GRAVEYARD, "Shock")
	assert_eq([e.kw.affordable_options(0, under).is_empty(), e.kw.affordable_options(0, top).is_empty()], [true, false])
	assert_true(Play.cast(e, 0, top, [FACE], (e.kw.affordable_options(0, top)[0] as Dictionary)["extra"]).ok)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), _in(e, EXILE, 0, ["Shock"]), e.kw.affordable_options(0, under).is_empty()], [38, [1], false], "then the next one is on top")


func test_invert_the_skies() -> void:
	var e := _game()
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	var foe := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Invert the Skies")
	var got := [e.has_keyword(mine, "Flying"), e.has_keyword(foe, "Flying")]
	assert_true(got[0] or not got[1], "at least one of the colors was spent: %s" % [got])


func test_teyo_two_seats() -> void:
	var e := _game()
	var teyo := _level(e, "Teyo, Geometric Tactician", 5)
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_use(e, teyo, 1)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [foe]), "", "with two players the nearest opponent is always the other one")
	assert_eq(Play.life(e, 0), 37)


func test_declaration_in_stone() -> void:
	var e := _game()
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	for card in ["Hill Giant", "Grizzly Bears"]:
		Play.put(e, db, 1, BF, card)
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Declaration in Stone", [foe.object_id])
	assert_eq([_have(e, 1, ["Hill Giant", "Grizzly Bears"]), _have(e, 0, ["Hill Giant"]), Play.tokens(e, 1)], [[0, 1], [1], 2])


func test_quakebringer() -> void:
	var e := _game()
	var quake := Play.put(e, db, 0, BF, "Quakebringer")
	_quiet(e)
	e.gain_life(1, 5)
	assert_eq(Play.life(e, 1), 40)
	e.destroy_permanent(quake)
	e.sba.check(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.life(e, 1), 40, "no Giant")
	Play.put(e, db, 0, BF, "Hill Giant")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.life(e, 1), 38, "from the graveyard, with a Giant")


func test_radha() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Grand Warlord Radha")
	var b := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [a, b]), "")
	assert_eq(_pool(e)[3] + _pool(e)[4], 2, "it lasts until the end of the turn")


func test_all_will_be_one() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "All Will Be One")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.add_counters(bear, "+1/+1", 3, 0)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 37)
	e.give_player_counters(1, "poison", 2, 0)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), _them(e).poison], [35, 2], "counters on a player too")
	e.add_counters(bear, "+1/+1", 1, 1)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 35, "the rival put that one")


func test_vengeful_pharaoh() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Vengeful Pharaoh")
	var a := Play.put(e, db, 1, BF, "Hill Giant")
	var b := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [a, b]), "")
	var top: int = e.state.zones.get_zone(LIBRARY, 0).object_ids[0]
	assert_eq([Play.life(e, 0), _have(e, 1, ["Hill Giant", "Grizzly Bears"]), Query.called(e.state.objects[top])], [35, [0, 1], "Vengeful Pharaoh"], "one of them, once")


func test_linessa() -> void:
	var e := _game()
	var mage := Play.put(e, db, 0, BF, "Linessa, Zephyr Mage")
	for card in ["Hill Giant", "Heirloom Epic"]:
		Play.put(e, db, 1, BF, card)
	_quiet(e)
	Play.put(e, db, 0, HAND, "Linessa, Zephyr Mage")
	_use(e, mage, 1, [FACE])
	assert_eq([_have(e, 1, ["Hill Giant", "Heirloom Epic"]), Play.hand(e, 1)], [[0, 0], 3], "a creature, an artifact, no enchantment, a land")


func test_eternal_dominion() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Island", 6)
	_quiet(e)
	_stack(e, 1, ["Serra Angel", "Shock"])
	_cast(e, "Eternal Dominion", [FACE])
	assert_true(_have(e, 0, ["Serra Angel"])[0] == 1)
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [FACE]).ok, "epic")


func test_myr_incubator() -> void:
	var e := _game()
	var box := Play.put(e, db, 0, BF, "Myr Incubator")
	_quiet(e)
	_stack(e, 0, ["Heirloom Epic", "Shock", "Moratorium Stone"])
	_use(e, box, 0)
	assert_eq([Play.tokens(e, 0), _in(e, EXILE, 0, ["Heirloom Epic", "Moratorium Stone", "Shock"])], [2, [1, 1, 0]])


func test_curse_of_surveillance() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Curse of Surveillance", [FACE])
	var held := [Play.hand(e, 0), Play.hand(e, 1)]
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.hand(e, 0), Play.hand(e, 1)], [held[0] + 1, held[1]])


func test_malik() -> void:
	var e := _game()
	for card in ["Hill Giant", "Grizzly Bears", "Serra Angel"]:
		Play.put(e, db, 1, BF, card)
	_quiet(e)
	e.interactive_seats = [0, 1]
	_cast(e, "Malik, Grim Manipulator", [], {}, func(d: PlayerDecision) -> Variant: return _say(["Serra Angel"] if d.player_id == 0 else ["Grizzly Bears"]).call(d))
	assert_eq([_have(e, 1, ["Hill Giant", "Grizzly Bears", "Serra Angel"]), Play.tokens(e, 0)], [[1, 0, 0], 2])


func test_storrev() -> void:
	var e := _game()
	var lich := Play.put(e, db, 0, BF, "Storrev, Devkarin Lich")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var wall := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	assert_eq(Play.combat(e, [lich, bear], {bear: wall}), "")
	assert_eq([_in(e, HAND, 0, ["Hill Giant", "Grizzly Bears"]), _in(e, GRAVEYARD, 0, ["Grizzly Bears"])], [[1, 0], [1]])


func test_eye_of_yawgmoth() -> void:
	var e := _game()
	var eye := Play.put(e, db, 0, BF, "Eye of Yawgmoth")
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_stack(e, 0, ["Island", "Serra Angel", "Shock", "Lightning Bolt"])
	e.interactive_seats = [0]
	_use(e, eye, 0, [], {}, _say(["Serra Angel"]))
	assert_eq([_in(e, HAND, 0, ["Serra Angel"]), _in(e, EXILE, 0, ["Shock", "Lightning Bolt"])], [[1], [1, 0]], "the top three")


func test_reyhan() -> void:
	var e := _game()
	var last := Play.put(e, db, 0, BF, "Reyhan, Last of the Abzan")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	bear.counters["+1/+1"] = 2
	_quiet(e)
	var before := _plus(last)
	e.destroy_permanent(bear)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq([before, _plus(last)], [3, 5])


func test_unnerving_assault() -> void:
	var e := _game()
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Unnerving Assault")
	var got := [_pt(e, mine), _pt(e, foe)]
	assert_true(got[0] == [3, 2] or got[1] == [2, 3], str(got))


func test_heirloom_epic() -> void:
	var e := _game()
	var book := Play.put(e, db, 0, BF, "Heirloom Epic")
	var crew := []
	for _i in 4:
		crew.append(Play.put(e, db, 0, BF, "Grizzly Bears"))
	_quiet(e)
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var o: GameObject = e.state.objects[int(id)]
		if o.controller_id == 0 and (o.definition as CardDefinition).is_land():
			o.tapped = true
	var held := Play.hand(e, 0)
	_use(e, book, 0)
	assert_eq([Play.hand(e, 0), crew.all(func(o: GameObject) -> bool: return o.tapped)], [held + 1, true], "paid by four Bears")


func test_talent_of_the_telepath() -> void:
	for mastery in [false, true]:
		var e := _game()
		_quiet(e)
		if mastery:
			for card in ["Giant Growth", "Opt"]:
				Play.put(e, db, 0, GRAVEYARD, card)
		_stack(e, 1, ["Shock", "Lightning Bolt", "Hill Giant"])
		_cast(e, "Talent of the Telepath", [FACE], {}, _aim_at([FACE]))
		var dealt := 40 - Play.life(e, 1)
		assert_true(dealt == 5 if mastery else dealt in [2, 3], "mastery %s: %d" % [mastery, dealt])
		assert_eq(_in(e, GRAVEYARD, 1, ["Hill Giant"]), [1])


func test_belanna_torres() -> void:
	for card in ["Heirloom Epic", "Shock"]:
		var e := _game("Hill Giant")
		var chief := Play.put(e, db, 0, BF, "B'Elanna Torres, Scrapper")
		_quiet(e)
		_stack(e, 0, [card, card, card])
		var held := Play.hand(e, 0)
		_use(e, chief, 0)
		assert_eq([Play.hand(e, 0) - held, _plus(chief)], [1, 0] if card == "Heirloom Epic" else [0, 2], card)


func test_genku() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Genku, Future Shaper")
	var a := []
	for _i in 4:
		a.append(Play.put(e, db, 0, BF, "Grizzly Bears"))
	_quiet(e)
	var made := []
	for o in a:
		e.destroy_permanent(o)
		e.sba.check(e)
		Play.resolve(e)
		made.append(Play.tokens(e, 0))
	assert_eq(made, [1, 2, 3, 3], "each of them once a turn")


func test_olivia() -> void:
	var e := _game()
	var bride := Play.put(e, db, 0, BF, "Olivia, Crimson Bride")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [bride], {}, EngineEnums.Step.END_COMBAT), "")
	assert_eq([Play.life(e, 1), _have(e, 0, ["Hill Giant"])], [34, [1]])
	e.destroy_permanent(bride)
	e.sba.check(e)
	Play.resolve(e)
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([_have(e, 0, ["Hill Giant"]), _in(e, EXILE, 0, ["Hill Giant"])], [[0], [1]])


func test_war_barge() -> void:
	var e := _game()
	var barge := Play.put(e, db, 0, BF, "War Barge")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_use(e, barge, 0, [foe.object_id])
	assert_true(e.has_keyword(foe, "Islandwalk"))
	e.destroy_permanent(barge)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq(_have(e, 1, ["Hill Giant"]), [0])


func test_monoist_and_moonglove() -> void:
	var e := _game()
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	var foe := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	Play.put(e, db, 0, BF, "Heirloom Epic")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Monoist Circuit-Feeder", [], {}, _aim_at([mine.object_id, foe.object_id]))
	var n: int = e.power_of(mine) - 2
	assert_true(n in [1, 2] and _pt(e, foe) == [6, 6 - n], str([_pt(e, mine), _pt(e, foe)]))
	e = _game()
	mine = Play.put(e, db, 0, BF, "Grizzly Bears")
	foe = Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Touch of Moonglove", [mine.object_id])
	assert_eq(Play.combat(e, [mine], {mine: foe}), "")
	assert_eq([_have(e, 1, ["Colossal Dreadmaw"]), Play.life(e, 1)], [[0], 38])


func test_combat_calligrapher() -> void:
	var e := _game()
	var bird := Play.put(e, db, 0, BF, "Combat Calligrapher")
	_quiet(e)
	assert_eq(Play.combat(e, [bird], {}, EngineEnums.Step.END_COMBAT), "")
	assert_eq([Play.life(e, 1), Play.tokens(e, 0)], [35, 1], "you attacked your opponent, so the Inkling is yours")


func test_invoke_justice() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Plains", 4)
	_quiet(e)
	var card := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_cast(e, "Invoke Justice", [card.object_id, ME])
	assert_eq(_plus(Play.on_battlefield(e, 0, "Hill Giant")), 4)


func test_turncoat_kunoichi() -> void:
	var e := _game()
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Turncoat Kunoichi")
	assert_eq(_in(e, EXILE, 1, ["Hill Giant"]), [1])
	e.destroy_permanent(Play.on_battlefield(e, 0, "Turncoat Kunoichi"))
	e.sba.check(e)
	Play.resolve(e)
	assert_eq(_have(e, 1, ["Hill Giant"]), [1])
	assert_true(foe != null)


func test_geths_summons() -> void:
	for poison in [2, 3]:
		var e := _game()
		_quiet(e)
		_them(e).poison = poison
		var mine := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
		var theirs := Play.put(e, db, 1, GRAVEYARD, "Serra Angel")
		_cast(e, "Geth's Summons", [mine.object_id, theirs.object_id] if poison == 3 else [mine.object_id])
		assert_eq(_have(e, 0, ["Hill Giant", "Serra Angel"]), [1, 1 if poison == 3 else 0], "%d poison counters" % poison)


func test_regnas_sanction() -> void:
	var e := _game()
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	var a := Play.put(e, db, 1, BF, "Hill Giant")
	var b := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Regna's Sanction")
	assert_eq([_plus(mine), mine.tapped, _plus(a), a.tapped != b.tapped], [1, false, 0, true], "you're the friend, they keep one untapped")


func test_hallowed_respite() -> void:
	var e := _game()
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Hallowed Respite", [mine.object_id])
	assert_eq(_plus(Play.on_battlefield(e, 0, "Grizzly Bears")), 1)
	_cast(e, "Hallowed Respite", [foe.object_id])
	var back := Play.on_battlefield(e, 1, "Hill Giant")
	assert_eq([_plus(back), back.tapped], [0, true])


func test_call_the_spirit_dragons() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Call the Spirit Dragons")
	var red := Play.put(e, db, 0, BF, "Shivan Dragon")
	_quiet(e)
	assert_true(e.has_keyword(red, "Indestructible"))
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([_plus(red), _them(e).lost], [1, false])


func test_the_bot_helps_itself() -> void:
	## "Target player draws", "takes an extra turn": the side that casts it. "Target player mills ... you gain life": the other one
	for row in [["Ancestral Recall", false], ["Time Warp", false], ["Sign in Blood", false], ["Mind Rot", true], ["Vampire's Bite", false], ["Tome Scour", true]]:
		var o := Play.put(_game(), db, 0, HAND, row[0])
		var ab := Play.ability(o, &"SPELL", 0)
		assert_eq(TargetingManager.effects_hostile(ab.effects), row[1], row[0])
