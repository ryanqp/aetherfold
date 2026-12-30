@tool
extends McpTestSuite
## The rules of FinchWords and FinchEffects on real cards, first part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Abaddon the Despoiler", "Anafenza, the Foremost", "Barrin's Unmaking", "Bulwark", "Chandra, Fire of Kaladesh", "Cleansing Meditation", "Cover of Winter",
	"Curse of the Cabal", "Diaochan, Artful Beauty", "Firestorm Phoenix", "From Under the Floorboards", "Grenzo, Dungeon Warden", "Intrepid Paleontologist",
	"Kaya, Ghost Assassin", "March of the Canonized", "Minsc, Beloved Ranger", "Noetic Scales", "Pair o' Dice Lost", "Protective Sphere", "Search for Survivors",
	"Sorin, Lord of Innistrad", "Sunforger", "Tergrid, God of Fright", "Tergrid, God of Fright // Tergrid's Lantern", "Tovolar, Dire Overlord", "Veteran's Voice",
	"Winter, Misanthropic Guide", "Adipose Offspring", "Archfiend of Spite", "Become Anonymous", "Call to the Void", "Chandra, Legacy of Fire", "Cobra Trap",
	"Coveted Falcon", "Cursed Wombat", "Disciple of Caelus Nin", "Firkraag, Cunning Instigator", "Furygale Flocking", "Gruesome Menagerie", "Jaya, Fiery Negotiator",
	"Kratos, God of War", "Master Chef", "Mirko, Obsessive Theorist", "Nog, Ambitious Cadet", "Party Dude", "Pulse of the Forge"]
const BODIES := [
	"Shock", "Island", "Savannah Lions", "Grizzly Bears", "Hill Giant", "Elvish Warrior", "Wind Drake", "Prodigal Pyromancer", "Colossal Dreadmaw", "Serra Angel",
	"Phyrexian Arena", "Ornithopter", "Plains", "Swamp", "Forest", "Jace Beleren", "Lightning Bolt", "Counterspell", "Lava Axe", "Village Ironsmith", "Kruin Outlaw",
	"Disenchant", "Juggernaut", "Mountain"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_finch_lines"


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


func test_abaddon() -> void:
	for lost in [0, 2]:
		var e := _game()
		Play.put(e, db, 0, BF, "Abaddon the Despoiler")
		_quiet(e)
		if lost > 0:
			_cast(e, "Shock", [FACE])
		_stack(e, 0, ["Island", "Savannah Lions"])
		_cast(e, "Grizzly Bears", [], {}, func(_d: PlayerDecision) -> Variant: return null)
		assert_eq(_have(e, 0, ["Savannah Lions", "Grizzly Bears"]), [1 if lost > 0 else 0, 1], "they lost %d" % lost)


func test_anafenza() -> void:
	var e := _game()
	var khan := Play.put(e, db, 0, BF, "Anafenza, the Foremost")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	bear.tapped = true
	_quiet(e)
	assert_eq(Play.combat(e, [khan], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq(_plus(bear), 1)
	e.destroy_permanent(foe)
	e.discard_card(1, Play.put(e, db, 1, HAND, "Elvish Warrior").object_id)
	e.discard_card(1, Play.put(e, db, 1, HAND, "Shock").object_id)
	e.destroy_permanent(bear)
	assert_eq([_in(e, EXILE, 1, ["Hill Giant", "Elvish Warrior", "Shock"]), _in(e, GRAVEYARD, 1, ["Shock"]), _in(e, GRAVEYARD, 0, ["Grizzly Bears"])], [[1, 1, 0], [1], [1]])


func test_barrins_unmaking() -> void:
	for card in ["Hill Giant", "Wind Drake"]:
		var e := _game()
		for n in ["Prodigal Pyromancer", "Prodigal Pyromancer", "Grizzly Bears"]:
			Play.put(e, db, 0, BF, n)
		var foe := Play.put(e, db, 1, BF, card)
		_quiet(e)
		_cast(e, "Barrin's Unmaking", [foe.object_id])
		assert_eq(Play.count_in(e, HAND, 1, card), 1 if card == "Hill Giant" else 0, card)


func test_bulwark() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Bulwark")
	_quiet(e)
	for _i in 5:
		Play.put(e, db, 0, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Shock")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 40], "their upkeep")
	var more := Play.hand(e, 0) - Play.hand(e, 1) - 1
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 40 - more)
	assert_true(more > 0)


func test_chandra_fire_of_kaladesh() -> void:
	var e := _game()
	var girl := Play.put(e, db, 0, BF, "Chandra, Fire of Kaladesh")
	girl.entered_turn = 1
	_quiet(e)
	for i in 3:
		_use(e, girl, 0, [FACE])
		if i < 2:
			assert_true(girl.tapped)
			_cast(e, "Shock", [FACE])
			assert_true(not girl.tapped, "untapped by a red spell")
	assert_eq(Play.life(e, 1), 40 - 3 - 4)
	var walker := Play.on_battlefield(e, 0, "Chandra, Roaring Flame")
	assert_true(walker != null and walker.front_def is CardDefinition, "transformed")
	if walker == null:
		return
	walker.counters["loyalty"] = 7
	_use(e, walker, 2)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 27], "each opponent")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 24], "their emblem")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 24], "not in yours")


func test_cleansing_meditation() -> void:
	for n in [0, 7]:
		var e := _game()
		Play.put(e, db, 0, BF, "Bulwark")
		Play.put(e, db, 1, BF, "Bulwark")
		for _i in n:
			Play.put(e, db, 0, GRAVEYARD, "Shock")
		_quiet(e)
		_cast(e, "Cleansing Meditation")
		assert_eq([_have(e, 0, ["Bulwark"]), _have(e, 1, ["Bulwark"])], [[1 if n == 7 else 0], [0]], "%d cards" % n)


func test_cover_of_winter() -> void:
	var e := _game()
	var cover := Play.put(e, db, 1, BF, "Cover of Winter")
	cover.counters["age"] = 3
	var wurm := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var wall := Play.put(e, db, 1, BF, "Savannah Lions")
	_quiet(e)
	assert_eq(Play.combat(e, [wurm, bear], {wurm: [wall]}, EngineEnums.Step.END_COMBAT), "")
	Play.resolve(e)
	assert_eq(Play.life(e, 1) + wall.damage_marked, 40 - 3 if wall.zone == BF else Play.life(e, 1), "three less in all from the wurm, nothing left from the bear")
	assert_true(Play.life(e, 1) >= 37, "life %d" % Play.life(e, 1))


func test_curse_of_the_cabal() -> void:
	var e := _game()
	for _i in 3:
		Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Curse of the Cabal"), [FACE])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(e.state.zones.get_zone(BF).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == 1).size(), 23 - 11, "half of 23, rounded down")
	e = _game()
	_quiet(e)
	var card := Play.put(e, db, 0, HAND, "Curse of the Cabal")
	_special(e, card, "suspend")
	var gone: GameObject = e.state.objects[e.state.zones.get_zone(EXILE, 0).object_ids[0]]
	assert_eq(int(gone.counters.get("time", 0)), 2)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(int(gone.counters.get("time", 0)), 2, "the bot doesn't pay")
	e.interactive_seats = [0]
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(int(gone.counters.get("time", 0)), 3, "one off, two on")


func test_diaochan() -> void:
	var e := _game()
	var lady := Play.put(e, db, 0, BF, "Diaochan, Artful Beauty")
	lady.entered_turn = 1
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 0, BF, "Serra Angel")
	_quiet(e)
	_use(e, lady, 0, [foe.object_id])
	assert_eq(_have(e, 1, ["Hill Giant"]), [0])
	assert_eq(_have(e, 0, ["Serra Angel", "Diaochan, Artful Beauty"]), [0, 1], "the rival takes the Angel")
	e = _game()
	lady = Play.put(e, db, 0, BF, "Diaochan, Artful Beauty")
	lady.entered_turn = 1
	foe = Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_true(not Play.activate(e, 0, lady, Play.ability(lady, &"ACTIVATED", 0), [foe.object_id]).ok, "after combat it's too late")


func test_firestorm_phoenix() -> void:
	var e := _game()
	var bird := Play.put(e, db, 0, BF, "Firestorm Phoenix")
	_quiet(e)
	e.destroy_permanent(bird)
	Play.resolve(e)
	assert_eq([_in(e, HAND, 0, ["Firestorm Phoenix"]), _in(e, GRAVEYARD, 0, ["Firestorm Phoenix"])], [[1], [0]])
	var held: GameObject = null
	for id in e.state.zones.get_zone(HAND, 0).object_ids:
		if Query.called(e.state.objects[id]) == "Firestorm Phoenix":
			held = e.state.objects[id]
	Play.put(e, db, 0, HAND, "Shock")
	var seen: Dictionary = TableView._redacted_player(TableView._player_dict(e, 0, null), 1)
	assert_eq((seen["hand"] as Array).filter(func(c: Variant) -> bool: return not bool((c as Dictionary).get("hidden", false))).map(func(c: Variant) -> String: return str((c as Dictionary).get("name", ""))),
		["Firestorm Phoenix"], "the rival sees that card and nothing else")
	assert_true(not Play.cast(e, 0, held).ok, "not this turn")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.state.active_player_id, 0)
	assert_true(Play.cast(e, 0, held).ok, "in your next turn")
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Firestorm Phoenix"]), [1])


func test_from_under_the_floorboards() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "From Under the Floorboards")
	assert_eq([Play.tokens(e, 0), Play.life(e, 0), _token(e, 0).tapped], [3, 43, true])
	e = _game()
	_quiet(e)
	e.interactive_seats = [0]
	e.discard_card(0, Play.put(e, db, 0, HAND, "From Under the Floorboards").object_id)
	Play.resolve(e)
	var paid := Play.tokens(e, 0)
	assert_eq(Play.life(e, 0), 40 + paid, "as much life as Zombies")


func test_grenzo() -> void:
	for card in ["Grizzly Bears", "Hill Giant", "Shock"]:
		var e := _game()
		var boss := Play.put(e, db, 0, BF, "Grenzo, Dungeon Warden")
		_quiet(e)
		var low := Play.put(e, db, 0, LIBRARY, card)
		e.put_library_bottom(low.object_id, 0)
		_use(e, boss, 0)
		assert_eq([_have(e, 0, [card]), _in(e, GRAVEYARD, 0, [card])], [[1], [0]] if card == "Grizzly Bears" else [[0], [1]], card)


func test_intrepid_paleontologist() -> void:
	var e := _game()
	var digger := Play.put(e, db, 0, BF, "Intrepid Paleontologist")
	var dino := Play.put(e, db, 0, GRAVEYARD, "Colossal Dreadmaw")
	var bear := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	_use(e, digger, 0, [dino.object_id])
	_use(e, digger, 0, [bear.object_id])
	var gone: Array = e.state.zones.get_zone(EXILE, 0).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id])
	assert_eq(gone.size(), 2)
	for o in gone:
		assert_eq(e.can_play_from_exile(0, o), Query.called(o) == "Colossal Dreadmaw", Query.called(o))
		if Query.called(o) == "Colossal Dreadmaw":
			e.mana.pool(0).g += 6
			var r := Play.cast(e, 0, o)
			assert_true(r.ok, r.error)
			Play.resolve(e)
	var back := Play.on_battlefield(e, 0, "Colossal Dreadmaw")
	assert_true(back != null)
	if back != null:
		assert_eq(int(back.counters.get("finality", 0)), 1)
		e.destroy_permanent(back)
		Play.resolve(e)
		assert_eq(_in(e, EXILE, 0, ["Colossal Dreadmaw"]), [1])


func test_kaya_ghost_assassin() -> void:
	var e := _game()
	var kaya := _level(e, "Kaya, Ghost Assassin", 5)
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_use(e, kaya, 0, [foe.object_id], {}, _say(["Hill Giant"]))
	assert_eq([_have(e, 1, ["Hill Giant"]), _have(e, 0, ["Kaya, Ghost Assassin"]), Play.life(e, 0)], [[0], [1], 38])
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(_have(e, 1, ["Hill Giant"]), [0], "not in their upkeep")
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_have(e, 1, ["Hill Giant"]), [1])
	e = _game()
	kaya = _level(e, "Kaya, Ghost Assassin", 5)
	_quiet(e)
	_use(e, kaya, 0)
	assert_eq([_have(e, 0, ["Kaya, Ghost Assassin"]), Play.life(e, 0)], [[0], 38], "herself")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_have(e, 0, ["Kaya, Ghost Assassin"]), [1])
	assert_eq(int(Play.on_battlefield(e, 0, "Kaya, Ghost Assassin").counters.get("loyalty", 0)), 5)
	kaya = Play.on_battlefield(e, 0, "Kaya, Ghost Assassin")
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var held := [Play.hand(e, 0), Play.hand(e, 1)]
	Play.put(e, db, 1, HAND, "Shock")
	_use(e, kaya, 2)
	assert_eq([Play.hand(e, 0), Play.hand(e, 1)], [held[0] + 1, held[1]])


func test_march_of_the_canonized() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "March of the Canonized", [], {"x": 3})
	assert_eq(Play.tokens(e, 0), 3)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 3, "a devotion of two")
	for _i in 2:
		Play.put(e, db, 0, BF, "Cover of Winter")
	Play.put(e, db, 0, BF, "Phyrexian Arena")
	Play.put(e, db, 0, BF, "Serra Angel")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.DRAW)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_true(Play.tokens(e, 0) >= 3)


func test_march_of_the_canonized_devotion() -> void:
	for n in [1, 2, 3]:
		var e := _game()
		Play.put(e, db, 0, BF, "March of the Canonized")
		for _i in n:
			Play.put(e, db, 0, BF, "Phyrexian Arena")
		Play.put(e, db, 0, BF, "Savannah Lions" if n == 2 else "Ornithopter")
		_quiet(e)
		Play.to_step(e, EngineEnums.Step.UPKEEP)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		assert_eq(Play.tokens(e, 0), 0 if n == 1 else 1, "%d Arenas" % n)
		if n == 3:
			assert_eq(_pt(e, _token(e, 0)), [4, 3])


func test_minsc_beloved_ranger() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Minsc, Beloved Ranger")
	var boo := _token(e, 0)
	assert_true(boo != null and e.has_keyword(boo, "Trample") and e.has_keyword(boo, "Haste"))
	var minsc := Play.on_battlefield(e, 0, "Minsc, Beloved Ranger")
	_use(e, minsc, 0, [boo.object_id], {"x": 6})
	assert_eq([_pt(e, boo), _is(boo, {"subtype": "Giant"}), _is(boo, {"subtype": "Hamster"})], [[6, 6], true, true])
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq([_pt(e, boo), _is(boo, {"subtype": "Giant"})], [[1, 1], false])


func test_noetic_scales() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Noetic Scales")
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Savannah Lions")
	Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	_quiet(e)
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Shock")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([_have(e, 1, ["Hill Giant", "Savannah Lions"]), _have(e, 0, ["Colossal Dreadmaw"])], [[0, 1], [1]], "two cards in their hand")


func test_pair_o_dice_lost() -> void:
	var e := _game()
	_quiet(e)
	for n in ["Shock", "Savannah Lions", "Grizzly Bears", "Colossal Dreadmaw"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	e.state.rng.setup(5)
	_cast(e, "Pair o' Dice Lost")
	var mv := 0
	for id in e.state.zones.get_zone(HAND, 0).object_ids:
		mv += RulesEngine.mana_value(e.state.objects[id])
	assert_true(mv >= 1 and mv <= 12, "total %d" % mv)
	assert_eq(_in(e, EXILE, 0, ["Pair o' Dice Lost"]), [1])


func test_protective_sphere() -> void:
	var e := _game()
	var sphere := Play.put(e, db, 1, BF, "Protective Sphere")
	var red := Play.put(e, db, 0, BF, "Hill Giant")
	var green := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [red, green], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	for id in e.state.zones.get_zone(BF).object_ids.duplicate():
		var o: GameObject = e.state.objects[id]
		if o.controller_id == 1 and Query.called(o) in ["Plains", "Island", "Swamp", "Forest"]:
			o.tapped = true
	e.priority.give(e.state, 1)
	var r := Play.activate(e, 1, sphere, Play.ability(sphere, &"ACTIVATED", 0))
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39)
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(Play.life(e, 1), 37, "red mana stops the red creature, not the green one")


func test_search_for_survivors() -> void:
	var e := _game()
	_quiet(e)
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_cast(e, "Search for Survivors")
	assert_eq(_have(e, 0, ["Hill Giant"]), [1])
	e = _game()
	_quiet(e)
	Play.put(e, db, 0, GRAVEYARD, "Shock")
	_cast(e, "Search for Survivors")
	assert_eq(_in(e, EXILE, 0, ["Shock"]), [1])


func test_sorin_lord_of_innistrad() -> void:
	var e := _game()
	var sorin := _level(e, "Sorin, Lord of Innistrad", 9)
	var foes := [Play.put(e, db, 1, BF, "Hill Giant"), Play.put(e, db, 1, BF, "Serra Angel")]
	var other := Play.put(e, db, 1, BF, "Jace Beleren")
	other.counters["loyalty"] = 3
	_quiet(e)
	_use(e, sorin, 2, [foes[0].object_id, foes[1].object_id, other.object_id])
	assert_eq([_have(e, 0, ["Hill Giant", "Serra Angel", "Jace Beleren"]), _have(e, 1, ["Hill Giant", "Serra Angel", "Jace Beleren"])], [[1, 1, 1], [0, 0, 0]])
	assert_eq(int(sorin.counters["loyalty"]), 3)


func test_sunforger() -> void:
	var e := _game()
	var hammer := Play.put(e, db, 0, BF, "Sunforger")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	hammer.attached_to = bear.object_id
	_quiet(e)
	assert_eq(_pt(e, bear), [6, 2])
	var foe := Play.put(e, db, 1, BF, "Savannah Lions")
	_quiet(e)
	for n in ["Lightning Bolt", "Counterspell", "Lava Axe"]:
		Play.put(e, db, 0, LIBRARY, n)
	_use(e, hammer, 0)
	assert_eq([hammer.attached_to, _in(e, GRAVEYARD, 0, ["Lightning Bolt"])], [0, [1]], "the only instant that fits is cast")
	assert_true(Play.life(e, 1) == 37 or foe.zone != BF)
	assert_eq(_in(e, LIBRARY, 0, ["Counterspell", "Lava Axe"]), [1, 1])


func test_tergrid() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Tergrid, God of Fright")
	_quiet(e)
	Play.put(e, db, 1, BF, "Hill Giant")
	e.process_zone_events()
	for id in e.state.zones.get_zone(BF).object_ids.duplicate():
		var o: GameObject = e.state.objects[id]
		if o.controller_id == 1 and Query.called(o) == "Hill Giant":
			e.state.zones.sacrifice(id)
	e.process_zone_events()
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Hill Giant"]), [1])
	for n in ["Serra Angel", "Shock"]:
		e.discard_card(1, Play.put(e, db, 1, HAND, n).object_id)
	e.process_zone_events()
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Serra Angel"]), _in(e, GRAVEYARD, 1, ["Shock"])], [[1], [1]], "a permanent card only")


func test_tergrids_lantern() -> void:
	var e := _game()
	var lamp := Play.put(e, db, 0, HAND, "Tergrid, God of Fright // Tergrid's Lantern")
	_quiet(e)
	var r := Play.cast(e, 0, lamp, [], {"face": "back"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	var there := Play.on_battlefield(e, 0, "Tergrid's Lantern")
	assert_true(there != null)
	if there == null:
		return
	_use(e, there, 0, [FACE])
	assert_eq(Play.life(e, 1), 37, "nothing to give up")
	_use(e, there, 1)
	assert_true(not there.tapped)


func test_tovolar() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Tovolar, Dire Overlord")
	var village := Play.put(e, db, 0, BF, "Village Ironsmith")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(str(e.state.day_night), "day")
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_they_cast(e, "Shock", [ME])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_true(e.state.day_night != "night", "only two")
	Play.put(e, db, 0, BF, "Kruin Outlaw")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_they_cast(e, "Shock", [ME])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(e.state.day_night, "night")
	assert_true(Play.on_battlefield(e, 0, "Tovolar, the Midnight Scourge") != null, "Tovolar is a night creature now")
	assert_true(village.front_def is CardDefinition, "the Human Werewolves transform")


func test_veterans_voice() -> void:
	var e := _game()
	var host := Play.put(e, db, 0, BF, "Grizzly Bears")
	var pal := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Veteran's Voice", [host.object_id])
	var voice := Play.on_battlefield(e, 0, "Veteran's Voice")
	_use(e, voice, 0, [pal.object_id])
	assert_eq([_pt(e, pal), host.tapped], [[5, 4], true])
	assert_true(not Play.activate(e, 0, voice, Play.ability(voice, &"ACTIVATED", 0), [pal.object_id]).ok, "already tapped")


func test_winter() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Winter, Misanthropic Guide")
	_quiet(e)
	assert_eq(e.max_hand_size(1), 7)
	for n in ["Shock", "Lava Axe", "Grizzly Bears", "Island"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	assert_eq([e.max_hand_size(1), e.max_hand_size(0)], [3, 7])
	Play.put(e, db, 0, GRAVEYARD, "Ornithopter")
	assert_eq(e.max_hand_size(1), 2)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	var held := [Play.hand(e, 0), Play.hand(e, 1)]
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), int(held[0]) + 2)


func test_adipose_offspring() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Adipose Offspring")
	assert_eq(Play.tokens(e, 0), 1)
	e = _game()
	var fat := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Adipose Offspring", [], {"mode": "emerge", "sac_id": fat.object_id})
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Colossal Dreadmaw"])], [6, [0]])


func test_archfiend_of_spite() -> void:
	var e := _game()
	var fiend := Play.put(e, db, 0, BF, "Archfiend of Spite")
	_quiet(e)
	_they_cast(e, "Shock", [fiend.object_id])
	Play.resolve(e)
	var lands: int = e.state.zones.get_zone(BF).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == 1).size()
	assert_true((Play.life(e, 1) == 38 and lands == 20) or (Play.life(e, 1) == 40 and lands == 18), "%d life, %d lands" % [Play.life(e, 1), lands])
	_cast(e, "Shock", [fiend.object_id])
	assert_eq(Play.life(e, 0), 40, "your own source")


func test_become_anonymous() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Become Anonymous", [bear.object_id])
	var masked: Array = e.state.zones.get_zone(BF).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool: return o.face_down)
	assert_eq(masked.size(), 3)
	for o in masked:
		assert_eq([o.tapped, _pt(e, o)], [true, [2, 2]])
	assert_true(masked.any(func(o: GameObject) -> bool: return (o.definition as CardDefinition).name == "Serra Angel"))


func test_call_to_the_void() -> void:
	var e := _game()
	for pid in 2:
		Play.put(e, db, pid, BF, "Serra Angel")
		Play.put(e, db, pid, BF, "Savannah Lions")
	_quiet(e)
	_cast(e, "Call to the Void")
	assert_eq([_have(e, 0, ["Serra Angel", "Savannah Lions"]), _have(e, 1, ["Serra Angel", "Savannah Lions"])], [[0, 0], [0, 0]], "the rival's best and your own worst, both ways")


func test_chandra_legacy_of_fire() -> void:
	var e := _game()
	var girl := _level(e, "Chandra, Legacy of Fire", 5)
	var jace := _level(e, "Jace Beleren", 3)
	_quiet(e)
	_use(e, girl, 0)
	assert_eq(_pool(e)[3], 2)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 38])
	e = _game()
	girl = _level(e, "Chandra, Legacy of Fire", 5)
	jace = _level(e, "Jace Beleren", 3)
	_quiet(e)
	_stack(e, 0, ["Shock", "Grizzly Bears", "Hill Giant"])
	_use(e, girl, 1)
	var gone: int = e.state.zones.get_zone(EXILE, 0).object_ids.size()
	assert_eq(int(girl.counters["loyalty"]) + int(jace.counters["loyalty"]) + gone, 8, "a card for each counter")
	for id in e.state.zones.get_zone(EXILE, 0).object_ids:
		assert_true(e.can_play_from_exile(0, e.state.objects[id]))


func test_cobra_trap() -> void:
	for how in ["none", "theirs"]:
		var e := _game()
		var orb := Play.put(e, db, 0, BF, "Bulwark")
		_quiet(e)
		if how == "theirs":
			_they_cast(e, "Disenchant", [orb.object_id])
			assert_eq(_have(e, 0, ["Bulwark"]), [0])
		var trap := Play.put(e, db, 0, HAND, "Cobra Trap")
		var cheap := e.kw.affordable_options(0, trap).any(func(o: Dictionary) -> bool: return str((o["extra"] as Dictionary).get("mode", "")) == "alt_cost")
		assert_eq(cheap, how == "theirs", how)
		var before := _tapped(e)
		var r := Play.cast(e, 0, trap, [], {"mode": "alt_cost"} if cheap else {})
		assert_true(r.ok, r.error)
		Play.resolve(e)
		assert_eq([Play.tokens(e, 0), _tapped(e) - before], [4, 1 if cheap else 6], how)


func test_coveted_falcon() -> void:
	var e := _game()
	var falcon := _face_down(e, "Coveted Falcon")
	var gifts := [Play.put(e, db, 0, BF, "Ornithopter"), Play.put(e, db, 0, BF, "Savannah Lions")]
	_quiet(e)
	var held := Play.hand(e, 0)
	e.interactive_seats = [0]
	var names := ["Ornithopter", "Savannah Lions"]
	_act(e, falcon, "turn_up", func(d: PlayerDecision) -> Variant:
		for c in d.candidates:
			var told := str((d.info.get(str(c), {}) as Dictionary).get("label", c))
			for n in names:
				if told.contains(str(n)):
					names.erase(n)
					return (c as Dictionary).get("value", c) if c is Dictionary else c
		return false)
	var given: Array = _have(e, 1, ["Ornithopter", "Savannah Lions"])
	assert_eq(Play.hand(e, 0) - held, int(given[0]) + int(given[1]), "a card for each: %s" % str(given))
	assert_true(int(given[0]) + int(given[1]) >= 1)
	e.interactive_seats = []
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	falcon = Play.on_battlefield(e, 0, "Coveted Falcon")
	assert_eq(Play.combat(e, [falcon], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	var now: Array = _have(e, 0, ["Ornithopter", "Savannah Lions"])
	assert_eq(int(now[0]) + int(now[1]), 2 - int(given[0]) - int(given[1]) + 1, "one comes back")
	assert_true(gifts.size() == 2)


func test_cursed_wombat() -> void:
	var e := _game()
	var beast := Play.put(e, db, 0, BF, "Cursed Wombat")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_use(e, beast, 0)
	assert_eq(_plus(beast), 3, "two and one more")
	e.add_counters(bear, "+1/+1", 1, 0)
	e.process_zone_events()
	Play.resolve(e)
	assert_eq(_plus(bear), 2)
	e.add_counters(bear, "+1/+1", 1, 0)
	e.process_zone_events()
	Play.resolve(e)
	assert_eq(_plus(bear), 3, "only once each turn")


func test_disciple_of_caelus_nin() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Disciple of Caelus Nin")
	var here: Array = e.state.zones.get_zone(BF).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool: return not o.phased_out)
	assert_eq([here.filter(func(o: GameObject) -> bool: return o.controller_id == 0).size(), here.filter(func(o: GameObject) -> bool: return o.controller_id == 1).size()], [6, 5])
	assert_true(here.any(func(o: GameObject) -> bool: return Query.called(o) == "Serra Angel"), "they keep their best")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(e.state.zones.get_zone(BF).object_ids.filter(func(id: int) -> bool: return not (e.state.objects[id] as GameObject).phased_out).size(), 11, "nothing phases in")
	e.destroy_permanent(Play.on_battlefield(e, 0, "Disciple of Caelus Nin"))
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_true(e.state.zones.get_zone(BF).object_ids.all(func(id: int) -> bool: return not (e.state.objects[id] as GameObject).phased_out), "all back")


func test_firkraag() -> void:
	var e := _game()
	var drake := Play.put(e, db, 0, BF, "Firkraag, Cunning Instigator")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	var mine := Play.put(e, db, 0, BF, "Juggernaut")
	_quiet(e)
	var held := Play.hand(e, 0)
	assert_eq(Play.combat(e, [drake], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	assert_true(not foe.goaded_by.is_empty(), "goaded")
	assert_eq([Play.life(e, 1), _plus(drake), Play.hand(e, 0) - held], [40 - 8, 1, 1], "Juggernaut had to attack, Firkraag didn't")
	assert_true(mine != null)


func test_furygale_flocking() -> void:
	var e := _game()
	for _i in 6:
		Play.put(e, db, 0, GRAVEYARD, "Shock")
	_quiet(e)
	var before := _tapped(e)
	_cast(e, "Furygale Flocking")
	assert_eq([Play.tokens(e, 0), _tapped(e) - before], [2, 4])
	var tok := _token(e, 0)
	assert_eq([_pt(e, tok), e.has_keyword(tok, "Haste"), e.has_keyword(tok, "Flying"), e._must_attack(tok)], [[3, 3], true, true, true])
	assert_eq(Play.combat(e, []), "")
	assert_eq(Play.life(e, 1), 34, "both have to attack")


func test_gruesome_menagerie() -> void:
	var e := _game()
	for n in ["Savannah Lions", "Grizzly Bears", "Wind Drake", "Hill Giant", "Shock"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	_quiet(e)
	_cast(e, "Gruesome Menagerie")
	assert_eq([_have(e, 0, ["Savannah Lions", "Grizzly Bears", "Wind Drake", "Hill Giant"]), _in(e, GRAVEYARD, 0, ["Shock"])], [[1, 1, 1, 0], [1]])


func test_jaya() -> void:
	var e := _game()
	var jaya := _level(e, "Jaya, Fiery Negotiator", 5)
	var foe := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Savannah Lions")
	_quiet(e)
	_use(e, jaya, 2, [foe.object_id])
	assert_eq(int(jaya.counters["loyalty"]), 3)
	assert_eq(Play.combat(e, [a, b], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq(foe.damage_marked, 2)
	e = _game()
	jaya = _level(e, "Jaya, Fiery Negotiator", 5)
	_quiet(e)
	_stack(e, 0, ["Shock", "Grizzly Bears"])
	_use(e, jaya, 1)
	assert_eq(e.state.zones.get_zone(EXILE, 0).object_ids.filter(func(id: int) -> bool: return e.can_play_from_exile(0, e.state.objects[id])).size(), 1, "one of the two")


func test_kratos() -> void:
	var e := _game()
	var god := Play.put(e, db, 0, BF, "Kratos, God of War")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_true(e.has_keyword(foe, "Haste"))
	assert_eq(Play.combat(e, [god]), "")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [39, 36], "the bears stayed home")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_true(Play.life(e, 1) in [35, 36], "their own end step")


func test_master_chef() -> void:
	var e := _game()
	var chef := Play.put(e, db, 0, HAND, "Hill Giant")
	chef.is_commander = true
	Play.put(e, db, 0, BF, "Master Chef")
	_quiet(e)
	var r := Play.cast(e, 0, chef)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_plus(Play.on_battlefield(e, 0, "Hill Giant")), 1, "itself")
	_cast(e, "Grizzly Bears")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Grizzly Bears")), 1, "another creature")
	e = _game()
	Play.put(e, db, 0, BF, "Master Chef")
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Grizzly Bears")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Grizzly Bears")), 0, "no commander")


func test_mirko() -> void:
	var e := _game()
	var fan := Play.put(e, db, 0, BF, "Mirko, Obsessive Theorist")
	for n in ["Savannah Lions", "Grizzly Bears"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	fan.counters["+1/+1"] = 1
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Savannah Lions", "Grizzly Bears"]), [0, 0], "power two, and both have two")
	fan.counters["+1/+1"] = 2
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.END)
	Play.resolve(e)
	var got: Array = _have(e, 0, ["Savannah Lions", "Grizzly Bears"])
	assert_eq(int(got[0]) + int(got[1]), 1)


func test_nog() -> void:
	var e := _game()
	var kid := Play.put(e, db, 0, BF, "Nog, Ambitious Cadet")
	_quiet(e)
	_use(e, kid, 1)
	assert_true(_is(kid, {"subtype": "Rogue"}), "not a Scout yet")
	assert_eq(1 + e.extra_land_drops(0), 1)
	_use(e, kid, 0)
	assert_eq([_is(kid, {"subtype": "Scout"}), _is(kid, {"subtype": "Rogue"}), _pt(e, kid)], [true, false, [3, 4]])
	var hill := Play.put(e, db, 0, GRAVEYARD, "Mountain")
	assert_true(not e.can_play_from_graveyard(0, hill))
	_use(e, kid, 1)
	assert_eq([_is(kid, {"subtype": "Officer"}), _is(kid, {"subtype": "Scout"}), _pt(e, kid), 1 + e.extra_land_drops(0)], [true, false, [3, 4], 2])
	assert_true(e.can_play_from_graveyard(0, hill))
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(1 + e.extra_land_drops(0), 2, "for good")
	e.destroy_permanent(kid)
	Play.resolve(e)
	e.sba.check(e)
	assert_eq([1 + e.extra_land_drops(0), e.can_play_from_graveyard(0, hill)], [1, false], "gone with him")


func test_party_dude() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Party Dude")
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [1, 1])
	var dude := Play.on_battlefield(e, 0, "Party Dude")
	_use(e, dude, 0)
	var held := Play.hand(e, 0)
	e.destroy_permanent(_token(e, 1))
	e.destroy_permanent(_token(e, 0))
	e.process_zone_events()
	Play.resolve(e)
	assert_eq(Play.hand(e, 0) - held, 1, "their artifact only")
	_use(e, dude, 1)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	for _i in 2:
		Play.put(e, db, 0, HAND, "Shock")
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq(_pt(e, bear), [2 + Play.hand(e, 0), 2 + Play.hand(e, 0)])


func test_pulse_of_the_forge() -> void:
	for theirs in [40, 44, 45]:
		var e := _game()
		_quiet(e)
		_them(e).life = theirs
		_cast(e, "Pulse of the Forge", [FACE])
		assert_eq([Play.life(e, 1), _in(e, HAND, 0, ["Pulse of the Forge"])], [theirs - 4, [1 if theirs == 45 else 0]], "from %d" % theirs)
	var e2 := _game()
	var jace := Play.put(e2, db, 1, BF, "Jace Beleren")
	jace.counters["loyalty"] = 9
	_them(e2).life = 50
	_quiet(e2)
	_cast(e2, "Pulse of the Forge", [jace.object_id])
	assert_eq([int(jace.counters["loyalty"]), _in(e2, HAND, 0, ["Pulse of the Forge"])], [5, [1]], "that planeswalker's controller")
