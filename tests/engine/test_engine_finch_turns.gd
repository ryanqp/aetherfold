@tool
extends McpTestSuite
## The rules of FinchWords and FinchEffects on real cards, third part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Aetherplasm", "Ashiok, Nightmare Weaver", "Bolg, Erebor's Reckoning", "Captain's Maneuver", "Choice of Damnations", "Coffin Queen", "Creepy Puppeteer", "Dawn Evangel",
	"Eureka", "Fractal Tender", "Goliath Hatchery", "Hollow Marauder", "Kamahl's Summons", "Living Inferno", "Merieke Ri Berit", "Ms. Marvel, Kamala Khan", "Odds // Ends",
	"Plasma Caster", "Reins of the Vinesteed", "Shuriken", "Stardew Valley", "The Lost and the Damned", "Ultimate Magic: Meteor", "Welcome to the Fold",
	"Yorion, Sky Nomad"]
const BODIES := [
	"Hill Giant", "Colossal Dreadmaw", "Grizzly Bears", "Shock", "Nightmare", "Goblin Piker", "Savannah Lions", "Lightning Bolt", "Serra Angel", "Twiddle", "Holy Strength",
	"Murder", "Lava Axe", "Island", "Runeclaw Bear", "Ninja of the Deep Hours", "Forest", "Rampant Growth", "Faithless Looting", "Ornithopter", "Phyrexian Arena",
	"Mountain", "Plains", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_finch_turns"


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

## You cast something while the rival is the one to act.
func _meanwhile(e: RulesEngine, card: String, targets: Array = [], extra: Dictionary = {}) -> void:
	e.priority.give(e.state, 0)
	_cast(e, card, targets, extra)


func _me(e: RulesEngine) -> PlayerState:
	return e.state.players[0]


func _them(e: RulesEngine) -> PlayerState:
	return e.state.players[1]


## Everything that player has on the battlefield with that name.
func _all_of(e: RulesEngine, pid: int, card: String) -> Array:
	return e.state.zones.get_zone(BF).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool:
		return o.controller_id == pid and Query.called(o).get_slice(" // ", 0) == card)


func _yard(e: RulesEngine, pid: int) -> int:
	return e.state.zones.get_zone(GRAVEYARD, pid).object_ids.size()


func _level(e: RulesEngine, card: String, loyalty: int = 9) -> GameObject:
	var o := Play.put(e, db, 0, BF, card)
	o.counters["loyalty"] = loyalty
	return o


func test_aetherplasm() -> void:
	var e := _game()
	var blob := Play.put(e, db, 0, BF, "Aetherplasm")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	Play.put(e, db, 0, HAND, "Colossal Dreadmaw")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.combat(e, [foe], {foe: blob}), "")
	assert_eq([_have(e, 0, ["Aetherplasm", "Colossal Dreadmaw"]), _in(e, HAND, 0, ["Aetherplasm"]), _have(e, 1, ["Hill Giant"]), Play.life(e, 0)], [[0, 1], [1], [0], 40],
		"the Dreadmaw blocks in its place")


func test_ashiok() -> void:
	var e := _game()
	var ash := _level(e, "Ashiok, Nightmare Weaver", 3)
	_quiet(e)
	_stack(e, 1, ["Grizzly Bears", "Hill Giant", "Shock"])
	_use(e, ash, 0, [FACE])
	assert_eq([_in(e, EXILE, 1, ["Grizzly Bears", "Hill Giant", "Shock"]), int(ash.counters["loyalty"])], [[1, 1, 1], 5])
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_use(e, ash, 1, [], {"x": 2})
	var bear := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(bear != null and _is(bear, {"subtype": "Nightmare"}) and _is(bear, {"subtype": "Bear"}))
	assert_eq([int(ash.counters["loyalty"]), _have(e, 0, ["Hill Giant"])], [3, [0]])


func test_bolg() -> void:
	var e := _game()
	var boss := Play.put(e, db, 0, BF, "Bolg, Erebor's Reckoning")
	var gob := Play.put(e, db, 0, BF, "Goblin Piker")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Savannah Lions")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq([_pt(e, boss), _pt(e, gob), _pt(e, bear), _pt(e, foe), _have(e, 1, ["Savannah Lions"])], [[6, 6], [4, 3], [2, 2], [2, 2], [0]])


func test_captains_maneuver() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Captain's Maneuver", [ME, FACE], {"x": 4})
	_they_cast(e, "Lightning Bolt", [ME])
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 37])
	_they_cast(e, "Lightning Bolt", [ME])
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [38, 36], "one was left")


func test_choice_of_damnations() -> void:
	for lose in [true, false]:
		var e := _game()
		_quiet(e)
		e.interactive_seats = [0]
		_cast(e, "Choice of Damnations", [FACE], {}, func(_d: PlayerDecision) -> Variant: return null if lose else false)
		var left: int = e.state.zones.get_zone(BF).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == 1).size()
		if lose:
			assert_eq(left, 20)
			assert_true(Play.life(e, 1) < 40, "they lose the number")
		else:
			assert_eq(Play.life(e, 1), 40)
			assert_true(left < 20, "they keep the number: %d" % left)


func test_coffin_queen() -> void:
	var e := _game()
	var queen := Play.put(e, db, 0, BF, "Coffin Queen")
	queen.entered_turn = 1
	var dead := Play.put(e, db, 1, GRAVEYARD, "Serra Angel")
	_quiet(e)
	_use(e, queen, 0, [dead.object_id])
	assert_eq([_have(e, 0, ["Serra Angel"]), queen.tapped], [[1], true])
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(_have(e, 0, ["Serra Angel"]), [1])
	_meanwhile(e, "Twiddle", [queen.object_id])
	assert_eq([queen.tapped, _have(e, 0, ["Serra Angel"]), _in(e, EXILE, 1, ["Serra Angel"])], [false, [0], [1]])


func test_creepy_puppeteer() -> void:
	for n in [1, 2]:
		var e := _game()
		var doll := Play.put(e, db, 0, BF, "Creepy Puppeteer")
		var pals := []
		for _i in n:
			pals.append(Play.put(e, db, 0, BF, "Savannah Lions"))
		_quiet(e)
		assert_eq(Play.combat(e, [doll] + pals), "")
		assert_eq(Play.life(e, 1), 32 if n == 1 else 32, "%d others" % n)
		assert_eq(_pt(e, pals[0]), [4, 3] if n == 1 else [2, 1])


func test_dawn_evangel() -> void:
	for mine in [true, false]:
		var e := _game()
		Play.put(e, db, 0, BF, "Dawn Evangel")
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		var aura := Play.put(e, db, 0 if mine else 1, BF, "Holy Strength")
		aura.attached_to = bear.object_id
		_quiet(e)
		Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
		Play.put(e, db, 0, GRAVEYARD, "Savannah Lions")
		_they_cast(e, "Murder", [bear.object_id])
		assert_eq([_in(e, HAND, 0, ["Hill Giant"])[0], int(_in(e, HAND, 0, ["Savannah Lions"])[0]) + int(_in(e, HAND, 0, ["Grizzly Bears"])[0])], [0, 1 if mine else 0], "your Aura: %s" % mine)


func test_eureka() -> void:
	var e := _game()
	_quiet(e)
	for row in [[0, "Grizzly Bears"], [0, "Serra Angel"], [0, "Shock"], [1, "Hill Giant"], [1, "Lava Axe"]]:
		Play.put(e, db, int(row[0]), HAND, str(row[1]))
	_cast(e, "Eureka")
	assert_eq([_have(e, 0, ["Grizzly Bears", "Serra Angel"]), _have(e, 1, ["Hill Giant"]), _in(e, HAND, 0, ["Shock"]), _in(e, HAND, 1, ["Lava Axe"])], [[1, 1], [1], [1], [1]])


func test_fractal_tender() -> void:
	var e := _game()
	var elf := Play.put(e, db, 0, BF, "Fractal Tender")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0, "no counter this turn")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_cast(e, "Hill Giant")
	assert_eq(_plus(elf), 1, "four mana")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), _pt(e, _token(e, 0))], [1, [3, 3]])


func test_goliath_hatchery() -> void:
	for sick in [2, 3]:
		var e := _game()
		_quiet(e)
		_cast(e, "Goliath Hatchery")
		assert_eq([Play.tokens(e, 0), _pt(e, _token(e, 0))], [2, [3, 3]])
		_them(e).poison = sick
		Play.to_step(e, EngineEnums.Step.UPKEEP)
		var held := Play.hand(e, 0)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		assert_eq(Play.hand(e, 0) - held, 1 if sick == 3 else 0, "%d poison" % sick)


func test_hollow_marauder() -> void:
	for card in ["Shock", "Colossal Dreadmaw"]:
		var e := _game()
		for _i in 3:
			Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
		_quiet(e)
		Play.put(e, db, 1, HAND, card)
		var before := _tapped(e)
		var held := Play.hand(e, 0)
		_cast(e, "Hollow Marauder")
		assert_eq([_tapped(e) - before, _in(e, GRAVEYARD, 1, [card]), Play.hand(e, 0) - held], [4, [1], 1 if card == "Shock" else 0], card)


func test_kamahls_summons() -> void:
	var e := _game()
	_quiet(e)
	for row in [[0, "Grizzly Bears"], [0, "Serra Angel"], [0, "Shock"], [1, "Hill Giant"], [1, "Lava Axe"]]:
		Play.put(e, db, int(row[0]), HAND, str(row[1]))
	_cast(e, "Kamahl's Summons")
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1), Play.hand(e, 0), Play.hand(e, 1)], [2, 1, 3, 2])


func test_living_inferno() -> void:
	var e := _game()
	var big := Play.put(e, db, 0, BF, "Living Inferno")
	big.entered_turn = 1
	var foes := [Play.put(e, db, 1, BF, "Grizzly Bears"), Play.put(e, db, 1, BF, "Savannah Lions")]
	_quiet(e)
	_use(e, big, 0, [foes[0].object_id, foes[1].object_id])
	assert_eq([_have(e, 1, ["Grizzly Bears", "Savannah Lions"]), big.damage_marked], [[0, 0], 4], "each hits back")


func test_merieke_ri_berit() -> void:
	for how in ["untap", "gone"]:
		var e := _game()
		var lady := Play.put(e, db, 0, BF, "Merieke Ri Berit")
		lady.entered_turn = 1
		var foe := Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		_use(e, lady, 0, [foe.object_id])
		assert_eq(foe.controller_id, 0)
		Play.to_step(e, EngineEnums.Step.UPKEEP)
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		assert_eq([lady.tapped, foe.controller_id], [true, 0], "she stays tapped")
		if how == "untap":
			_cast(e, "Twiddle", [lady.object_id])
		else:
			e.destroy_permanent(lady)
			e.sba.check(e)
			Play.resolve(e)
		assert_eq(_in(e, GRAVEYARD, 1, ["Hill Giant"]), [1], how)


func test_ms_marvel() -> void:
	var e := _game()
	var fist := Play.put(e, db, 0, BF, "Ms. Marvel, Kamala Khan")
	var bear := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	_quiet(e)
	for _i in 9:
		Play.put(e, db, 0, HAND, "Island")
	assert_eq(e.max_hand_size(0) > 100, true)
	_cast(e, "Shock", [bear.object_id])
	assert_eq([Play.hand(e, 0), _pt(e, fist)], [10, [10, 4]])
	Play.put(e, db, 0, HAND, "Island")
	assert_eq(_pt(e, fist), [11, 4], "it goes on being counted")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(_pt(e, fist), [1, 4])


func test_odds() -> void:
	var seen := {}
	for n in 12:
		var e := _game()
		_quiet(e)
		e.state.rng.setup(n * 977 + 3)
		var bolt := _they_start(e, "Lightning Bolt", [ME])
		_cast(e, "Odds // Ends", [bolt])
		var now := [Play.life(e, 0), Play.life(e, 1)]
		assert_true(now in [[40, 40], [37, 37], [34, 40]], str(now))
		seen[now == [40, 40]] = true
		if seen.size() == 2:
			break
	assert_eq(seen.size(), 2, "countered or copied")


func test_ends() -> void:
	var e := _game()
	var foes := [Play.put(e, db, 1, BF, "Hill Giant"), Play.put(e, db, 1, BF, "Grizzly Bears"), Play.put(e, db, 1, BF, "Savannah Lions")]
	Play.put(e, db, 1, BF, "Serra Angel").tapped = true
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.combat(e, foes, {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	_meanwhile(e, "Odds // Ends", [FACE], {"mode": "half"})
	var left: Array = _have(e, 1, ["Hill Giant", "Grizzly Bears", "Savannah Lions", "Serra Angel"])
	assert_eq([int(left[0]) + int(left[1]) + int(left[2]), left[3]], [1, 1], "two attackers")


func test_plasma_caster() -> void:
	var seen := {}
	for n in 12:
		var e := _game()
		var gun := Play.put(e, db, 0, BF, "Plasma Caster")
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		gun.attached_to = bear.object_id
		var foe := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
		_quiet(e)
		assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
		assert_eq(_me(e).energy, 2)
		assert_true(not Play.activate(e, 0, gun, Play.ability(gun, &"ACTIVATED", 0), [foe.object_id]).ok, "it isn't blocking")
		e = _game()
		gun = Play.put(e, db, 0, BF, "Plasma Caster")
		bear = Play.put(e, db, 0, BF, "Grizzly Bears")
		gun.attached_to = bear.object_id
		foe = Play.put(e, db, 1, BF, "Colossal Dreadmaw")
		_quiet(e)
		e.state.rng.setup(n * 977 + 3)
		assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
		assert_true(_block(e, {bear: foe}))
		e.priority.give(e.state, 0)
		_use(e, gun, 0, [foe.object_id])
		var out: bool = _in(e, EXILE, 1, ["Colossal Dreadmaw"]) == [1]
		assert_true(out or foe.damage_marked == 1, "exiled or 1 damage")
		seen[out] = true
		if seen.size() == 2:
			break
	assert_eq(seen.size(), 2, "both sides of the coin")


func test_reins_of_the_vinesteed() -> void:
	for pal in ["Runeclaw Bear", "Hill Giant"]:
		var e := _game()
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		var other := Play.put(e, db, 0, BF, pal)
		_quiet(e)
		_cast(e, "Reins of the Vinesteed", [bear.object_id])
		assert_eq(_pt(e, bear), [4, 4])
		_they_cast(e, "Murder", [bear.object_id])
		var back := Play.on_battlefield(e, 0, "Reins of the Vinesteed")
		assert_eq(back != null, pal == "Runeclaw Bear", pal)
		if back != null:
			assert_eq([back.attached_to, _pt(e, other)], [other.object_id, [4, 4]])


func test_shuriken() -> void:
	for who in ["Grizzly Bears", "Ninja of the Deep Hours"]:
		var e := _game()
		var star := Play.put(e, db, 0, BF, "Shuriken")
		var host := Play.put(e, db, 0, BF, who)
		host.entered_turn = 1
		var foe := Play.put(e, db, 1, BF, "Savannah Lions")
		star.attached_to = host.object_id
		_quiet(e)
		var throw: Array = e.layers.abilities_for(e.state, host).filter(func(a: Ability) -> bool: return a.kind == &"ACTIVATED" and a.text.contains("damage"))
		assert_eq(throw.size(), 1, who)
		if throw.is_empty():
			continue
		var r := Play.activate(e, 0, host, throw[0], [foe.object_id])
		assert_true(r.ok, r.error)
		Play.resolve(e)
		e.sba.check(e)
		assert_eq([_have(e, 1, ["Savannah Lions"]), star.attached_to, star.controller_id], [[0], 0, 0 if who != "Grizzly Bears" else 1], who)


func test_stardew_valley() -> void:
	var e := _game()
	var farm := Play.put(e, db, 0, BF, "Stardew Valley")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_use(e, farm, 0)
	assert_eq([Play.tokens(e, 0), bear.tapped, farm.tapped], [1, true, true])
	farm.tapped = false
	var held := Play.hand(e, 0)
	_use(e, farm, 1, [bear.object_id])
	assert_eq(Play.hand(e, 0) - held, 1)
	assert_true(bear.controller_id in [0, 1])
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	farm.tapped = false
	assert_true(not Play.activate(e, 0, farm, Play.ability(farm, &"ACTIVATED", 1), [farm.object_id]).ok, "only as a sorcery")


func test_the_lost_and_the_damned() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "The Lost and the Damned")
	_quiet(e)
	Play.put(e, db, 0, LIBRARY, "Forest")
	_cast(e, "Rampant Growth")
	assert_eq(Play.tokens(e, 0), 1, "a land from the library, a spell from the hand")
	var act := GameAction.new()
	act.kind = GameAction.Kind.PLAY_LAND
	act.player_id = 0
	act.object_id = Play.put(e, db, 0, HAND, "Forest").object_id
	assert_true(e.submit(act).ok)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1, "a land from the hand")
	var r := Play.cast(e, 0, Play.put(e, db, 0, GRAVEYARD, "Faithless Looting"), [], {"mode": "flashback"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), _pt(e, _token(e, 0))], [2, [3, 3]])


func test_ultimate_magic_meteor() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	Play.put(e, db, 1, BF, "Ornithopter")
	_quiet(e)
	_cast(e, "Ultimate Magic: Meteor")
	var count := func(en: RulesEngine) -> int: return en.state.zones.get_zone(BF).object_ids.filter(func(id: int) -> bool: return (en.state.objects[id] as GameObject).controller_id == 1).size()
	assert_eq([_have(e, 1, ["Colossal Dreadmaw", "Ornithopter"]), count.call(e)], [[0, 0], 20])
	e = _game()
	_quiet(e)
	var card := Play.put(e, db, 0, HAND, "Ultimate Magic: Meteor")
	_special(e, card, "foretell")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var gone: GameObject = e.state.objects[e.state.zones.get_zone(EXILE, 0).object_ids[0]]
	var r := Play.cast(e, 0, gone, [], {"mode": "foretold"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(count.call(e), 19, "an artifact or land of theirs")


func test_welcome_to_the_fold() -> void:
	var e := _game()
	var small := Play.put(e, db, 1, BF, "Savannah Lions")
	var big := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Welcome to the Fold", [small.object_id])
	assert_eq(small.controller_id, 0)
	e = _game()
	big = Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Welcome to the Fold", [big.object_id])
	assert_eq(big.controller_id, 1, "toughness three")
	for x in [2, 3]:
		e = _game()
		big = Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		e.interactive_seats = [0]
		e.discard_card(0, Play.put(e, db, 0, HAND, "Welcome to the Fold").object_id)
		Play.resolve(e, func(d: PlayerDecision) -> Variant: return x if d.link.begins_with("x_") else null)
		assert_eq(big.controller_id, 0 if x == 3 else 1, "X is %d" % x)


func test_yorion() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Phyrexian Arena")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Yorion, Sky Nomad", [], {}, _say(["Grizzly Bears", "Phyrexian Arena"]))
	var out: Array = _in(e, EXILE, 0, ["Grizzly Bears", "Phyrexian Arena"])
	assert_eq(out, [1, 1])
	assert_eq(_have(e, 1, ["Hill Giant"]), [1])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Grizzly Bears", "Phyrexian Arena", "Yorion, Sky Nomad"]), [1, 1, 1])
