@tool
extends McpTestSuite
## The rules of HeronWords, HeronEffects and their neighbours on real cards, second part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Omen Machine", "Wild Evocation", "Three Dog, Galaxy News DJ", "Call for Aid", "Churning Reservoir", "Sarek, Federation Ambassador", "Unlucky Cabbage Merchant",
	"Baron Helmut Zemo", "Teferi's Time Twist", "Supper for Spiders", "Turtles Forever", "Invasion of New Phyrexia", "Errant Minion", "Gyrus, Waker of Corpses",
	"Malcolm, Alluring Scoundrel", "Moritte of the Frost", "Mirage Phalanx", "The Pandorica", "Silver Surfer, Cosmic Voyager", "Soulflayer", "Dead Man's Chest",
	"Ghost Vacuum", "Summoner's Grimoire", "Eriette, the Beguiler", "Titania, Voice of Gaea", "Magma Pummeler", "Smuggler's Share", "Ultron, Artificial Malevolence"]
const BODIES := [
	"Divination", "Hill Giant", "Forest", "Grizzly Bears", "Holy Strength", "Craw Wurm", "Rod of Ruin", "Llanowar Elves", "Goblin Guide", "Serra Angel", "Island",
	"Phyrexian Obliterator", "Isamaru, Hound of Konda", "Sygg, River Cutthroat", "Kari Zev, Skyship Raider", "Vigilance", "Blaster Hulk", "Memory Vampire",
	"Territorial Aetherkite", "Snow", "Elvish Visionary", "Shock", "Swamp", "Spirit", "Eidolon of Blossoms", "Pacifism", "Argoth, Sanctum of Nature",
	"Titania, Gaea Incarnate", "Lightning Bolt", "Ornithopter", "Mountain", "Plains"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_heron_more"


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


func test_omen_machine() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Omen Machine")
	Play.put(e, db, 0, HAND, "Divination")
	_quiet(e)
	_stack(e, 1, ["Hill Giant"])
	_stack(e, 0, ["Forest"])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([_have(e, 1, ["Hill Giant"]), Play.hand(e, 1)], [[1], 0], "cast for free, and nobody draws")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([_lands_of(e, 0), Play.hand(e, 0)], [21, 1])
	Play.cast(e, 0, _all_of(e, HAND, 0, "Divination")[0], [], {})
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 0)


func test_wild_evocation() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Wild Evocation")
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	Play.put(e, db, 1, HAND, "Forest")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_lands_of(e, 1), Play.count_in(e, HAND, 1, "Forest")], [21, 0])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _tapped(e)], [[1], 0])


func test_three_dog() -> void:
	for pays in [true, false]:
		var e := _game()
		var dog := Play.put(e, db, 0, BF, "Three Dog, Galaxy News DJ")
		var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
		var giant := Play.put(e, db, 0, BF, "Hill Giant")
		_wear(e, "Holy Strength", dog)
		_quiet(e)
		e.interactive_seats = [0]
		assert_eq(Play.combat(e, [dog, bears, giant], {}, EngineEnums.Step.DECLARE_BLOCKERS, _yes() if pays else _no()), "")
		if pays:
			assert_eq([_pt(e, dog), _pt(e, bears), _pt(e, giant), Play.tokens(e, 0), _tapped(e)], [[1, 5], [3, 4], [4, 5], 2, 5], "one for each other attacker")
		else:
			assert_eq([_pt(e, dog), _pt(e, bears), Play.tokens(e, 0), _tapped(e)], [[2, 7], [2, 2], 0, 3])


func test_call_for_aid() -> void:
	var e := _game()
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var mine := Play.put(e, db, 0, BF, "Craw Wurm")
	_quiet(e)
	giant.tapped = true
	_cast(e, "Call for Aid", [FACE])
	assert_eq([bears.controller_id, giant.controller_id, giant.tapped, e.has_keyword(giant, "Haste")], [0, 0, false, true])
	assert_true(Play.combat(e, [giant], {}, EngineEnums.Step.DECLARE_ATTACKERS) != "", "not at that player")
	assert_eq([e.can_be_sacrificed(giant), e.can_be_sacrificed(mine)], [false, true])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([bears.controller_id, giant.controller_id], [1, 1])


func test_churning_reservoir() -> void:
	var e := _game()
	var basin := Play.put(e, db, 0, BF, "Churning Reservoir")
	var rod := Play.put(e, db, 0, BF, "Rod of Ruin")
	_quiet(e)
	var r := Play.activate(e, 0, basin, Play.ability(basin, &"ACTIVATED", 0), [], {})
	assert_true(not r.ok, "no oil was lost yet")
	e.priority.give(e.state, 0)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(int(rod.counters.get("oil", 0)), 1)
	e.destroy_permanent(rod)
	e.sba.check(e)
	_use(e, basin, 0)
	assert_eq(Play.tokens(e, 0), 1)


func test_sarek() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Sarek, Federation Ambassador")
	for card in ["Llanowar Elves", "Goblin Guide", "Serra Angel"]:
		Play.put(e, db, 0, BF, card)
	_quiet(e)
	var hand := Play.hand(e, 0)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0) - hand, 1, "Vulcan, Advisor, Elf, Druid, Goblin, Scout, Angel: seven types, one card")
	assert_eq(_plus(_all_of(e, BF, 0, "Serra Angel")[0]), 0)


func test_unlucky_cabbage_merchant() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Unlucky Cabbage Merchant")
	var food := _token(e, 0)
	assert_true(food != null, "a Food")
	e.interactive_seats = [0]
	_use(e, food, 0, [], {}, _take(["Forest", "Island"]))
	assert_eq([Play.life(e, 0), _lands_of(e, 0), _have(e, 0, ["Unlucky Cabbage Merchant"]), Play.count_in(e, LIBRARY, 0, "Unlucky Cabbage Merchant")], [43, 21, [0], 1])


func test_baron_helmut_zemo() -> void:
	var e := _game()
	var baron := Play.put(e, db, 0, BF, "Baron Helmut Zemo")
	var pile: Array = []
	for _i in 3:
		pile.append(Play.put(e, db, 0, GRAVEYARD, "Phyrexian Obliterator").object_id)
	_quiet(e)
	assert_eq(Play.combat(e, [baron], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	var r := Play.activate(e, 0, baron, Play.ability(baron, &"ACTIVATED", 0), [], {"cost_picks": {"0": pile}})
	assert_true(not r.ok, "twelve symbols are too few")
	e.priority.give(e.state, 0)
	pile.append(Play.put(e, db, 0, GRAVEYARD, "Phyrexian Obliterator").object_id)
	_use(e, baron, 0, [], {"cost_picks": {"0": pile}})
	assert_eq([_have(e, 0, ["Phyrexian Obliterator"]), _exiled(e, 0).filter(func(o: GameObject) -> bool: return not o.is_token and not o.spell_copy).size()], [[3], 4])


func test_teferis_time_twist() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Teferi's Time Twist", [bears.object_id])
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [0])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _plus(Play.on_battlefield(e, 0, "Grizzly Bears"))], [[1], 1])


func test_supper_for_spiders() -> void:
	var e := _game()
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	_quiet(e)
	e.destroy_permanent(bears)
	e.sba.check(e)
	_cast(e, "Supper for Spiders")
	var meal := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(meal != null, "the one that died this turn")
	if meal == null:
		return
	assert_eq([_have(e, 0, ["Hill Giant"]), e.layers.has_subtype(e.state, meal, "Food"), e.is_creature_now(meal), _is(meal, {"type": "artifact"})], [[0], true, false, true])
	var eat: Array = e.layers.abilities_for(e.state, meal).filter(func(a: Ability) -> bool: return a.kind == &"ACTIVATED")
	assert_eq(eat.size(), 1)
	if eat.size() == 1:
		var r := Play.activate(e, 0, meal, eat[0], [], {})
		assert_true(r.ok, r.error)
		Play.resolve(e)
		assert_eq([Play.life(e, 0), _in(e, GRAVEYARD, 1, ["Grizzly Bears"])], [43, [1]])


func test_turtles_forever() -> void:
	var e := _game()
	for card in ["Isamaru, Hound of Konda", "Sygg, River Cutthroat", "Kari Zev, Skyship Raider", "Sarek, Federation Ambassador", "Grizzly Bears"]:
		Play.put(e, db, 0, LIBRARY, card)
	_quiet(e)
	var hand := Play.hand(e, 0)
	_cast(e, "Turtles Forever")
	assert_eq([Play.hand(e, 0) - hand, _in(e, HAND, 0, ["Grizzly Bears"])], [2, [0]])


func test_teferi_akosa() -> void:
	var e := _game()
	_quiet(e)
	e.priority.give(e.state, 0)
	_cast(e, "Invasion of New Phyrexia", [], {"x": 2})
	assert_eq([Play.tokens(e, 0), _pt(e, _token(e, 0)), e.has_keyword(_token(e, 0), "Vigilance")], [2, [2, 2], true])


func test_blaster_hulk() -> void:
	for energy in [6, 5]:
		var e := _game()
		var hulk := Play.put(e, db, 0, BF, "Blaster Hulk")
		var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
		_quiet(e)
		_me(e).energy = energy
		assert_eq(Play.combat(e, [hulk], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
		if energy == 6:
			assert_eq([_me(e).energy, Play.life(e, 1) < 40 or _have(e, 1, ["Grizzly Bears"]) == [0]], [0, true])
		else:
			assert_eq([_me(e).energy, Play.life(e, 1), bears.damage_marked], [7, 40, 0], "nothing paid, nothing dealt")


func test_memory_vampire() -> void:
	var e := _game()
	var bat := Play.put(e, db, 0, BF, "Memory Vampire")
	Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_hits(e, bat, _no())
	assert_eq(_have(e, 0, ["Hill Giant"]), [0], "no evidence was collected")


func test_territorial_aetherkite() -> void:
	for pays in [true, false]:
		var e := _game()
		Play.put(e, db, 1, BF, "Grizzly Bears")
		var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
		_quiet(e)
		e.interactive_seats = [0]
		_cast(e, "Territorial Aetherkite", [], {}, func(d: PlayerDecision) -> Variant:
			if not pays:
				return false
			return 2 if d.candidates.has(2) else true)
		assert_eq([_me(e).energy, _have(e, 1, ["Grizzly Bears"]), wurm.damage_marked], [0, [0], 2] if pays else [2, [1], 0])


func test_errant_minion() -> void:
	var e := _game()
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	_wear(e, "Errant Minion", bears)
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_true(Play.life(e, 1) in [38, 39, 40], "life %d" % Play.life(e, 1))
	var paid := _all_on(e, 1).filter(func(o: GameObject) -> bool: return o.tapped).size()
	assert_eq(Play.life(e, 1), 38 + mini(paid, 2), "two damage less what they paid")


func test_gyrus() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	_cast(e, "Gyrus, Waker of Corpses", [], {"x": 2})
	var hydra := Play.on_battlefield(e, 0, "Gyrus, Waker of Corpses")
	assert_eq(_pt(e, hydra), [5, 5])
	hydra.summoned_this_turn = false
	assert_eq(Play.combat(e, [hydra], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq([Play.tokens(e, 0), _in(e, EXILE, 0, ["Hill Giant", "Craw Wurm"])], [1, [1, 0]], "only a smaller one")
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([Play.life(e, 1), Play.tokens(e, 0)], [32, 0])


func test_malcolm() -> void:
	var e := _game()
	var singer := Play.put(e, db, 0, BF, "Malcolm, Alluring Scoundrel")
	_quiet(e)
	_stack(e, 0, ["Hill Giant"])
	singer.counters["chorus"] = 3
	e.interactive_seats = [0]
	_hits(e, singer, _take(["Hill Giant"]))
	assert_eq([int(singer.counters["chorus"]), _have(e, 0, ["Hill Giant"]), _tapped(e)], [4, [1], 1], "the discarded card, free")


func test_moritte() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Moritte of the Frost", [], {}, _take(["Grizzly Bears"]))
	var twin: Array = _creatures(e, 0).filter(func(o: GameObject) -> bool: return o != bears)
	assert_eq(twin.size(), 1)
	if twin.size() == 1:
		var it: GameObject = twin[0]
		assert_eq([Query.called(it), _pt(e, it), _is(it, {"legendary": true}), str(e.layers.line_now(e.state, it)).contains("Snow"), e.layers.has_subtype(e.state, it, "Goblin")], ["Grizzly Bears", [4, 4], true, true, true])


func test_mirage_phalanx() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Mirage Phalanx", [], {}, _take(["Grizzly Bears"]))
	assert_true(bears.paired_with != 0, "paired")
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	var twins := _creatures(e, 0).filter(func(o: GameObject) -> bool: return o.is_token)
	assert_eq([twins.size(), twins.all(func(o: GameObject) -> bool: return e.has_keyword(o, "Haste") and not e.has_keyword(o, "Soulbond"))], [2, true])
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(Play.tokens(e, 0), 0)


func test_the_pandorica() -> void:
	var e := _game()
	var box := Play.put(e, db, 0, BF, "The Pandorica")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	wurm.tapped = true
	_use(e, box, 0, [wurm.object_id])
	assert_eq([wurm.phased_out, wurm.tapped, box.tapped], [true, false, true])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(wurm.phased_out, true, "it stays away while the box is tapped")
	e.destroy_permanent(box)
	e.sba.check(e)
	e.process_zone_events()
	assert_eq(wurm.phased_out, false)


func test_silver_surfer() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Elvish Visionary")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Silver Surfer, Cosmic Voyager", [], {}, _take(["Elvish Visionary"]))
	assert_eq(_have(e, 0, ["Elvish Visionary"]), [0])
	var hand := Play.hand(e, 0)
	Play.to_step(e, EngineEnums.Step.END, _no())
	Play.resolve(e, _no())
	assert_eq([_have(e, 0, ["Elvish Visionary"]), Play.hand(e, 0) - hand], [[1], 1])


func test_soulflayer() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	Play.put(e, db, 0, GRAVEYARD, "Shock")
	for land in _all_on(e, 0):
		(land as GameObject).tapped = Query.called(land) != "Swamp"
	_quiet(e)
	_cast(e, "Soulflayer")
	var demon := Play.on_battlefield(e, 0, "Soulflayer")
	assert_eq([Play.count_in(e, EXILE, 0, "Serra Angel"), e.has_keyword(demon, "Flying"), e.has_keyword(demon, "Vigilance"), e.has_keyword(demon, "Trample")], [1, true, true, false])


func test_dead_mans_chest() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_wear(e, "Dead Man's Chest", giant)
	_quiet(e)
	_stack(e, 1, ["Grizzly Bears", "Forest", "Shock", "Craw Wurm"])
	_dies(e, giant)
	assert_eq(_in(e, EXILE, 1, ["Grizzly Bears", "Forest", "Shock", "Craw Wurm"]), [1, 1, 1, 0])
	var r := Play.cast(e, 0, _all_of(e, EXILE, 1, "Grizzly Bears")[0], [], {})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), e.can_play_from_exile(0, _all_of(e, EXILE, 1, "Forest")[0])], [[1], false], "spells only")


func test_ghost_vacuum() -> void:
	var e := _game()
	var hoover := Play.put(e, db, 0, BF, "Ghost Vacuum")
	var wurm := Play.put(e, db, 1, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	_use(e, hoover, 0, [wurm.object_id])
	hoover.tapped = false
	_use(e, hoover, 1)
	var ghost := Play.on_battlefield(e, 0, "Craw Wurm")
	assert_true(ghost != null, "it's back")
	if ghost != null:
		assert_eq([_pt(e, ghost), e.layers.has_subtype(e.state, ghost, "Spirit"), e.layers.has_subtype(e.state, ghost, "Wurm"), e.has_keyword(ghost, "Flying")], [[1, 1], true, true, true])


func test_summoners_grimoire() -> void:
	var e := _game()
	_quiet(e)
	Play.put(e, db, 0, HAND, "Eidolon of Blossoms")
	_cast(e, "Summoner's Grimoire")
	var hero := _token(e, 0)
	assert_eq([_pt(e, hero), e.layers.has_subtype(e.state, hero, "Shaman")], [[1, 1], true])
	hero.summoned_this_turn = false
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [hero], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _take(["Eidolon of Blossoms"])), "")
	assert_eq([_have(e, 0, ["Eidolon of Blossoms"]), Play.life(e, 1)], [[1], 37], "an enchantment creature joins the attack")


func test_eriette() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Eriette, the Beguiler")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_cast(e, "Pacifism", [bears.object_id])
	_cast(e, "Pacifism", [wurm.object_id])
	assert_eq([bears.controller_id, wurm.controller_id], [0, 1])
	e.destroy_permanent(Play.on_battlefield(e, 0, "Pacifism"))
	e.sba.check(e)
	assert_eq(bears.controller_id, 1)


func test_titania_meld() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Titania, Voice of Gaea")
	Play.put(e, db, 0, BF, "Argoth, Sanctum of Nature")
	for _i in 3:
		Play.put(e, db, 0, GRAVEYARD, "Forest")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_have(e, 0, ["Titania, Voice of Gaea"]), [1], "three lands aren't enough")
	Play.put(e, db, 0, GRAVEYARD, "Forest")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_have(e, 0, ["Titania, Voice of Gaea", "Argoth, Sanctum of Nature"]), [0, 0])
	assert_true(_creatures(e, 0).any(func(o: GameObject) -> bool: return Query.called(o) == "Titania, Gaea Incarnate"), "melded")


func test_magma_pummeler() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Magma Pummeler", [], {"x": 4})
	var rock := Play.on_battlefield(e, 0, "Magma Pummeler")
	e.interactive_seats = [0]
	_cast(e, "Lightning Bolt", [rock.object_id], {}, _face())
	assert_eq([_plus(rock), rock.damage_marked, Play.life(e, 1)], [1, 0, 37])


func test_smugglers_share() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Smuggler's Share")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.draw_card(1)
	Play.put(e, db, 1, HAND, "Forest")
	var hand := Play.hand(e, 0)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.hand(e, 0) - hand, Play.tokens(e, 0)], [1, 0])


func test_ultron() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Ultron, Artificial Malevolence")
	_quiet(e)
	_cast(e, "Rod of Ruin")
	var copy := _token(e, 0)
	assert_true(copy != null, "a copy for {2}")
	if copy != null:
		assert_eq([Query.called(copy), _pt(e, copy), e.is_creature_now(copy), e.layers.has_subtype(e.state, copy, "Robot"), _is(copy, {"type": "artifact"}), _tapped(e)], ["Rod of Ruin", [2, 2], true, true, true, 6])
	_cast(e, "Ornithopter")
	assert_eq([_pt(e, _named_token(e, 0, "Ornithopter")), e.layers.has_subtype(e.state, _named_token(e, 0, "Ornithopter"), "Robot")], [[0, 2], false], "a creature stays what it is")
