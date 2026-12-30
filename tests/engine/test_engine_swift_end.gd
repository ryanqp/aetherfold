@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, fourth part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Thunderblade Charge", "Ugin's Binding", "Borborygmos and Fblthp", "Rogue Skycaptain", "Detection Tower", "Longstalk Brawl", "Malamet Battle Glyph",
	"Thought-Stalker Warlock", "Fevered Suspicion", "Mighty Servant of Leuk-o", "Oblivion Sower", "Pendant of Prosperity", "Powerbalance", "The Eleventh Doctor",
	"Xathrid Gorgon", "Arm the Cathars", "Delirium", "Demonic Covenant", "Flood of Tears", "Hibernation's End", "Broodcaller Scourge", "Spellweaver Helix",
	"Chevill, Bane of Monsters", "Chocobo Kick", "Bioplasm", "Alexander, Ship's Fool", "Come Back Wrong", "Edifice of Authority", "Firemind's Foresight",
	"March of Burgeoning Life", "Repulsive Mutation", "Shackles of Treachery", "Recursive Recruitment", "Phoenix Chick", "Worlds Within Worlds", "Fortune, Loyal Steed",
	"Combat Celebrant", "Balthier and Fran", "The Kami War"]
const BODIES := [
	"Grizzly Bears", "Hill Giant", "Colossal Dreadmaw", "Ulamog's Crusher", "Forest", "Mountain", "Island", "Slippery Bogle", "Shock", "Runeclaw Bear", "Lightning Bolt",
	"Last Gasp", "Llanowar Elves", "Vigilance", "Typhoid Rats", "Shivan Dragon", "Lava Axe", "Divination", "Counterspell", "Cancel", "Bonesplitter", "Serra Angel",
	"Smuggler's Copter", "Prized Amalgam", "Rise Again", "Inaction Injunction", "Octomancer", "Perch Protection", "Plains", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_swift_end"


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




func _makes_mana(e: RulesEngine, o: GameObject) -> bool:
	e.priority.give(e.state, o.controller_id)
	var a := GameAction.new()
	a.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	a.player_id = o.controller_id
	a.object_id = o.object_id
	a.ability_id = Play.ability(o, &"MANA").ability_id
	return e.submit(a).ok


func test_thunderblade_charge() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Thunderblade Charge")
	_quiet(e)
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq([Play.life(e, 1), _in(e, GRAVEYARD, 0, ["Thunderblade Charge"])], [35, [1]])


func test_ugins_binding() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	Play.put(e, db, 0, GRAVEYARD, "Ugin's Binding")
	_quiet(e)
	_cast(e, "Ulamog's Crusher")
	Play.resolve(e)
	assert_eq([_in(e, EXILE, 0, ["Ugin's Binding"]), Play.hand(e, 1), _have(e, 0, ["Colossal Dreadmaw", "Ulamog's Crusher"])], [[1], 2, [1, 1]])


func test_borborygmos_and_fblthp() -> void:
	var e := _game()
	var maw := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	Play.put(e, db, 0, HAND, "Forest")
	Play.put(e, db, 0, HAND, "Mountain")
	e.interactive_seats = [0]
	_cast(e, "Borborygmos and Fblthp", [], {}, _say(["Forest", "Mountain", "Island", "Dreadmaw"]))
	Play.resolve(e)
	assert_eq([Play.hand(e, 0), _have(e, 1, ["Colossal Dreadmaw"])], [0, [0]], "three lands, 6 damage")
	assert_true(maw != null)
	var boss := Play.on_battlefield(e, 0, "Borborygmos and Fblthp")
	_use(e, boss, 0)
	var ids: Array[int] = e.state.zones.get_zone(LIBRARY, 0).object_ids
	assert_eq(Query.called(e.state.objects[ids[2]]), "Borborygmos and Fblthp")


func test_rogue_skycaptain() -> void:
	var e := _game()
	var rogue := Play.put(e, db, 0, BF, "Rogue Skycaptain")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([int(rogue.counters.get("wage", 0)), rogue.controller_id], [1, 0], "paid")
	e.interactive_seats = [0]
	_my_turn(e, EngineEnums.Step.UPKEEP, _no())
	assert_eq([int(rogue.counters.get("wage", 0)), rogue.controller_id], [0, 1])


func test_detection_tower() -> void:
	var e := _game()
	var tower := Play.put(e, db, 0, BF, "Detection Tower")
	var bogle := Play.put(e, db, 1, BF, "Slippery Bogle")
	_quiet(e)
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [bogle.object_id]).ok)
	e.priority.give(e.state, 0)
	_use(e, tower, 0)
	_cast(e, "Shock", [bogle.object_id])
	assert_eq(_have(e, 1, ["Slippery Bogle"]), [0])


func test_longstalk_brawl() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Longstalk Brawl", [bear.object_id, giant.object_id], {"gift": true})
	assert_eq([_have(e, 1, ["Hill Giant"]), Play.tokens(e, 1), _in(e, GRAVEYARD, 0, ["Grizzly Bears"])], [[0], 1, [1]], "a 3/3 bear and a Fish")
	assert_true(_token(e, 1).tapped)


func test_malamet_battle_glyph() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Grizzly Bears")
	_cast(e, "Malamet Battle Glyph", [Play.on_battlefield(e, 0, "Grizzly Bears").object_id, giant.object_id])
	assert_eq(_have(e, 1, ["Hill Giant"]), [0])
	e = _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	bear.entered_turn = 1
	giant = Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Malamet Battle Glyph", [bear.object_id, giant.object_id])
	assert_eq([_have(e, 1, ["Hill Giant"]), _have(e, 0, ["Grizzly Bears"])], [[1], [0]], "it was there already")


func test_thought_stalker_warlock() -> void:
	var e := _game()
	_quiet(e)
	Play.put(e, db, 1, HAND, "Hill Giant")
	Play.put(e, db, 1, HAND, "Island")
	_cast(e, "Shock", [FACE])
	_cast(e, "Thought-Stalker Warlock")
	assert_eq([_in(e, GRAVEYARD, 1, ["Hill Giant"]), Play.hand(e, 1)], [[1], 1])


func test_fevered_suspicion() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 1, ["Island", "Hill Giant"])
	_cast(e, "Fevered Suspicion")
	assert_eq([_have(e, 0, ["Hill Giant"]), _exiled(e, 1).size(), _in(e, EXILE, 0, ["Fevered Suspicion"])], [[1], 1, [1]])
	_stack(e, 1, ["Grizzly Bears"])
	_my_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([_have(e, 0, ["Hill Giant"]), _in(e, GRAVEYARD, 0, ["Fevered Suspicion"])], [[1], [1]], "rebound")


func test_mighty_servant() -> void:
	var e := _game()
	var servant := Play.put(e, db, 0, BF, "Mighty Servant of Leuk-o")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_crew(e, servant)
	Play.resolve(e)
	assert_eq(Play.combat(e, [servant]), "")
	assert_eq([Play.life(e, 1), Play.hand(e, 0)], [34, 2])
	e = _game()
	servant = Play.put(e, db, 0, BF, "Mighty Servant of Leuk-o")
	Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	_quiet(e)
	_crew(e, servant)
	assert_eq(Play.combat(e, [servant]), "")
	assert_eq([Play.life(e, 1), Play.hand(e, 0)], [34, 0], "one creature crewed it")


func test_oblivion_sower() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Oblivion Sower")
	assert_eq([_have(e, 0, ["Island", "Oblivion Sower"]), _exiled(e, 1).size()], [[8, 1], 0])


func test_pendant_of_prosperity() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Pendant of Prosperity")
	var pendant := Play.on_battlefield(e, 1, "Pendant of Prosperity")
	assert_true(pendant != null, "under an opponent's control")
	if pendant == null:
		return
	e.priority.give(e.state, 1)
	var r := Play.activate(e, 1, pendant, Play.ability(pendant))
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Island"]), _have(e, 1, ["Island"]), Play.hand(e, 0), Play.hand(e, 1)], [[5], [5], 0, 0], "both draw and put a land")


func test_powerbalance() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Powerbalance")
	_quiet(e)
	_stack(e, 0, ["Runeclaw Bear", "Hill Giant"])
	_they_cast(e, "Lightning Bolt", [ME])
	assert_eq([_have(e, 0, ["Runeclaw Bear"]), _in(e, LIBRARY, 0, ["Runeclaw Bear"])], [[0], [1]], "one and two")
	_they_cast(e, "Last Gasp", [Play.put(e, db, 0, BF, "Colossal Dreadmaw").object_id])
	assert_eq(_have(e, 0, ["Runeclaw Bear"]), [1], "the same mana value")


func test_the_eleventh_doctor() -> void:
	var e := _game()
	var doctor := Play.put(e, db, 0, BF, "The Eleventh Doctor")
	_quiet(e)
	Play.put(e, db, 0, HAND, "Hill Giant")
	assert_eq(Play.combat(e, [doctor]), "")
	assert_eq(_exiled(e, 0).size(), 1)
	assert_eq(int((_exiled(e, 0)[0] as GameObject).counters.get("time", 0)), 4)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(int((_exiled(e, 0)[0] as GameObject).counters.get("time", 0)), 3, "suspended")
	for _i in 3:
		_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_have(e, 0, ["Hill Giant"]), [1])


func test_xathrid_gorgon() -> void:
	var e := _game()
	var gorgon := Play.put(e, db, 0, BF, "Xathrid Gorgon")
	var elf := Play.put(e, db, 1, BF, "Llanowar Elves")
	_quiet(e)
	_use(e, gorgon, 0, [elf.object_id])
	assert_eq([int(elf.counters.get("petrification", 0)), e.has_keyword(elf, "Defender"), _is(elf, {"type": "artifact"}), _is(elf, {"type": "creature"}), Array(elf.colors_now())], [1, true, true, true, []])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_false(_makes_mana(e, elf))


func test_arm_the_cathars() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	var c := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Arm the Cathars", [a.object_id, b.object_id, c.object_id])
	assert_eq([_pt(e, a), _pt(e, b), _pt(e, c), e.has_keyword(a, "Vigilance"), e.has_keyword(c, "Vigilance")], [[5, 5], [5, 5], [7, 7], true, true])


func test_delirium() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Delirium"), [giant.object_id]).ok, "in your own turn")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_meanwhile(e, "Delirium", [giant.object_id])
	assert_eq([giant.tapped, Play.life(e, 1), giant.damage_marked], [true, 37, 0])


func test_demonic_covenant() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Demonic Covenant")
	_quiet(e)
	_stack(e, 0, ["Shock", "Island"])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Demonic Covenant"]), _in(e, GRAVEYARD, 0, ["Shock", "Island"])], [1, [1], [1, 1]])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var life := Play.life(e, 0)
	assert_eq(Play.combat(e, [_token(e, 0)]), "")
	assert_eq([Play.life(e, 1), life - Play.life(e, 0)], [35, 1])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Demonic Covenant"])], [2, [0]], "two Islands")


func test_flood_of_tears() -> void:
	var e := _game()
	for _i in 4:
		Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Flood of Tears")
	assert_eq([_have(e, 0, ["Grizzly Bears"]), Play.hand(e, 0), Play.hand(e, 1)], [[1], 3, 1])
	e = _game()
	for _i in 3:
		Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Flood of Tears")
	assert_eq([_have(e, 0, ["Grizzly Bears"]), Play.hand(e, 0)], [[0], 3], "only three")


func test_hibernations_end() -> void:
	var e := _game()
	var end := Play.put(e, db, 0, BF, "Hibernation's End")
	Play.put(e, db, 0, LIBRARY, "Typhoid Rats")
	Play.put(e, db, 0, LIBRARY, "Grizzly Bears")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([int(end.counters.get("age", 0)), _have(e, 0, ["Typhoid Rats", "Grizzly Bears"])], [1, [1, 0]])
	_my_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([int(end.counters.get("age", 0)), _have(e, 0, ["Typhoid Rats", "Grizzly Bears"])], [2, [1, 1]])


func test_broodcaller_scourge() -> void:
	var e := _game()
	var scourge := Play.put(e, db, 0, BF, "Broodcaller Scourge")
	var shivan := Play.put(e, db, 0, BF, "Shivan Dragon")
	_quiet(e)
	Play.put(e, db, 0, HAND, "Colossal Dreadmaw")
	assert_eq(Play.combat(e, [scourge]), "")
	assert_eq([Play.life(e, 1), _have(e, 0, ["Colossal Dreadmaw"])], [35, [0]], "5 damage, mana value 6")
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [scourge, shivan]), "")
	assert_eq([Play.life(e, 1), _have(e, 0, ["Colossal Dreadmaw"])], [25, [1]], "10 damage together")


func test_spellweaver_helix() -> void:
	var e := _game()
	_quiet(e)
	var axe := Play.put(e, db, 0, GRAVEYARD, "Lava Axe")
	var div := Play.put(e, db, 0, GRAVEYARD, "Divination")
	e.interactive_seats = [0]
	_cast(e, "Spellweaver Helix", [], {}, func(d: PlayerDecision) -> Variant:
		for id in [axe.object_id, div.object_id]:
			if id in d.candidates:
				return id
		return null)
	assert_eq(_exiled(e, 0).size(), 2)
	_cast(e, "Lava Axe", [FACE])
	assert_eq([Play.life(e, 1), Play.hand(e, 0), _exiled(e, 0).size()], [35, 2, 2], "a copy of Divination")


func test_chevill() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Chevill, Bane of Monsters")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(int(giant.counters.get("bounty", 0)), 1)
	var hand := Play.hand(e, 0)
	_cast(e, "Lightning Bolt", [giant.object_id])
	assert_eq([Play.life(e, 0), Play.hand(e, 0) - hand], [43, 1])


func test_chocobo_kick() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var maw := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Chocobo Kick", [bear.object_id, maw.object_id])
	assert_eq(maw.damage_marked, 2)
	maw.damage_marked = 0
	_cast(e, "Chocobo Kick", [bear.object_id, maw.object_id], {"kicks": 1})
	assert_eq([maw.damage_marked, Play.hand(e, 0)], [4, 1])


func test_bioplasm() -> void:
	var e := _game()
	var ooze := Play.put(e, db, 0, BF, "Bioplasm")
	_quiet(e)
	_stack(e, 0, ["Hill Giant"])
	assert_eq(Play.combat(e, [ooze]), "")
	assert_eq([Play.life(e, 1), _exiled(e, 0).size()], [33, 1])


func test_alexander() -> void:
	var e := _game()
	var fool := Play.put(e, db, 0, BF, "Alexander, Ship's Fool")
	_quiet(e)
	_stack(e, 0, ["Hill Giant"])
	_use(e, fool, 0)
	assert_eq([Play.life(e, 1), Play.hand(e, 0), Play.hand(e, 1)], [36, 1, 1])


func test_come_back_wrong() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Come Back Wrong", [giant.object_id])
	assert_eq(_have(e, 0, ["Hill Giant"]), [1])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Hill Giant"]), _in(e, GRAVEYARD, 1, ["Hill Giant"])], [[0], [1]])


func test_edifice_of_authority() -> void:
	var e := _game()
	var edifice := Play.put(e, db, 0, BF, "Edifice of Authority")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	assert_false(Play.activate(e, 0, edifice, Play.ability(edifice, &"ACTIVATED", 1), [bear.object_id]).ok, "no bricks")
	e.priority.give(e.state, 0)
	edifice.counters["brick"] = 2
	_use(e, edifice, 0, [bear.object_id])
	assert_eq(int(edifice.counters["brick"]), 3)
	edifice.tapped = false
	_use(e, edifice, 1, [bear.object_id])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_false(e._legal_attacker_ids(1).has(bear.object_id))
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(e._legal_attacker_ids(1).has(bear.object_id), "only until your next turn")


func test_fireminds_foresight() -> void:
	var e := _game()
	for n in ["Lightning Bolt", "Counterspell", "Cancel", "Shock"]:
		Play.put(e, db, 0, LIBRARY, n)
	_quiet(e)
	_cast(e, "Firemind's Foresight")
	assert_eq([_in(e, HAND, 0, ["Counterspell", "Cancel"]), Play.hand(e, 0)], [[1, 1], 3])


func test_march_of_burgeoning_life() -> void:
	var e := _game()
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 0, LIBRARY, "Grizzly Bears")
	_quiet(e)
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "March of Burgeoning Life"), [bear.object_id], {"x": 2}).ok, "mana value less than X")
	e.priority.give(e.state, 0)
	_cast(e, "March of Burgeoning Life", [bear.object_id], {"x": 3})
	var found := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(found != null and found.tapped)


func test_repulsive_mutation() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	var bolt := _they_start(e, "Lightning Bolt", [ME])
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var o: GameObject = e.state.objects[int(id)]
		if o.controller_id == 1:
			o.tapped = true
	_cast(e, "Repulsive Mutation", [bear.object_id, bolt], {"x": 2})
	assert_eq([_plus(bear), Play.life(e, 0)], [2, 40], "countered")


func test_shackles_of_treachery() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_wear(e, "Bonesplitter", giant, 1)
	giant.tapped = true
	_quiet(e)
	_cast(e, "Shackles of Treachery", [giant.object_id])
	assert_eq([giant.controller_id, giant.tapped, e.has_keyword(giant, "Haste")], [0, false, true])
	assert_eq(Play.combat(e, [giant]), "")
	assert_eq([Play.life(e, 1), _in(e, GRAVEYARD, 1, ["Bonesplitter"])], [35, [1]])


func test_recursive_recruitment() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Recursive Recruitment")
	assert_eq([Play.tokens(e, 0), _plus(_token(e, 0))], [2, 0])
	e = _game()
	for n in ["Shock", "Shock", "Shock", "Shock", "Shock", "Shock"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	_quiet(e)
	var card := Play.put(e, db, 0, GRAVEYARD, "Recursive Recruitment")
	var r := Play.cast(e, 0, card, [], {"mode": "flashback"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), _plus(_token(e, 0))], [2, 2], "six cards")


func test_phoenix_chick() -> void:
	var e := _game()
	var team: Array = []
	for _i in 3:
		team.append(Play.put(e, db, 0, BF, "Grizzly Bears"))
	Play.put(e, db, 0, GRAVEYARD, "Phoenix Chick")
	_quiet(e)
	assert_eq(Play.combat(e, team), "")
	assert_eq([_have(e, 0, ["Phoenix Chick"]), Play.life(e, 1)], [[1], 32])


func test_worlds_within_worlds() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	Play.put(e, db, 0, HAND, "Colossal Dreadmaw")
	Play.put(e, db, 1, HAND, "Serra Angel")
	_cast(e, "Worlds Within Worlds")
	assert_eq([_have(e, 0, ["Colossal Dreadmaw", "Grizzly Bears"]), _have(e, 1, ["Serra Angel", "Hill Giant"])], [[1, 0], [1, 0]])
	assert_eq([_in(e, HAND, 0, ["Grizzly Bears"]), _in(e, HAND, 1, ["Hill Giant"]), _in(e, EXILE, 0, ["Worlds Within Worlds"])], [[1], [1], [1]])


func test_fortune_loyal_steed() -> void:
	var e := _game()
	var steed := Play.put(e, db, 0, BF, "Fortune, Loyal Steed")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_act(e, steed, "saddle")
	assert_eq(Play.combat(e, [steed]), "")
	var back := Play.on_battlefield(e, 0, "Fortune, Loyal Steed")
	var pal := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(back != null and pal != null)
	if back != null and pal != null:
		assert_eq([back.object_id != steed.object_id, pal.object_id != bear.object_id], [true, true], "both went and came back")


func test_combat_celebrant() -> void:
	var e := _game()
	var hero := Play.put(e, db, 0, BF, "Combat Celebrant")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [hero, bear], {}, EngineEnums.Step.END_COMBAT), "")
	assert_eq([hero.tapped, bear.tapped], [true, false])
	assert_eq(Play.life(e, 1), 34)
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq([Play.life(e, 1), e.state.active_player_id], [32, 0], "again in the same turn")


func test_balthier_and_fran() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Balthier and Fran")
	var copter := Play.put(e, db, 0, BF, "Smuggler's Copter")
	_quiet(e)
	assert_eq([_pt(e, copter), e.has_keyword(copter, "Vigilance")], [[4, 4], true])
	_crew(e, copter)
	assert_eq(Play.combat(e, [copter], {}, EngineEnums.Step.END_COMBAT), "")
	assert_eq(Play.life(e, 1), 36)
	assert_eq(Play.combat(e, [copter]), "")
	assert_eq([Play.life(e, 1), e.state.active_player_id], [32, 0])


func test_the_kami_war() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Shock")
	_cast(e, "The Kami War")
	assert_eq(_in(e, EXILE, 1, ["Hill Giant"]), [1])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.state.zones.get_zone(GRAVEYARD, 1).object_ids.size(), 1, "a discard")
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	var god := Play.on_battlefield(e, 0, "O-Kagachi Made Manifest")
	assert_true(god != null)
	var bear := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [god]), "")
	assert_eq([Play.life(e, 1), e.state.objects.has(bear.object_id)], [32, false], "6/6 and 2 more for the Bears")


func test_prized_amalgam() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Prized Amalgam")
	var theirs := Play.put(e, db, 1, GRAVEYARD, "Grizzly Bears")
	var mine := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	e.state.zones.move(theirs.object_id, BF, 1)
	e.sba.check(e)
	Play.resolve(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Prized Amalgam"]), [0], "from another player's graveyard")
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_cast(e, "Rise Again", [mine.object_id])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Prized Amalgam"]), Play.on_battlefield(e, 0, "Prized Amalgam").tapped], [[1], true])


func test_detained() -> void:
	var e := _game()
	var elf := Play.put(e, db, 1, BF, "Llanowar Elves")
	_quiet(e)
	_cast(e, "Inaction Injunction", [elf.object_id])
	assert_eq([Play.hand(e, 0), e._can_block(elf.object_id, 1)], [1, false])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_false(_makes_mana(e, elf))
	assert_false(e._legal_attacker_ids(1).has(elf.object_id))
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(_makes_mana(e, elf), "until your next turn")


func test_gifts_of_tokens_and_turns() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Octomancer", [], {"gift": true})
	assert_eq(Play.tokens(e, 1), 1)
	assert_eq(_pt(e, _token(e, 1)), [8, 8])
	e = _game()
	_quiet(e)
	_cast(e, "Perch Protection", [], {"gift": true})
	assert_eq([e.state.extra_turns.size(), int(e.state.extra_turns[0].pid)], [1, 1])
