@tool
extends McpTestSuite
## The rules of WrenWords and WrenEffects on real cards, second part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Ainok Strike Leader", "Aisha of Sparks and Smoke", "Alandra, Sky Dreamer", "Aminatou, the Fateshifter", "Arahbo, Roar of the World", "Arsenal Thresher",
	"Auntie Ool, Cursewretch", "Autumn's Veil", "Barroom Brawl", "Bazaar of Wonders", "Beorn's Hospitality", "Bomb Squad", "Braided Net", "Call the Coppercoats",
	"Campfire", "Captain America, Team Leader", "Iron Fist, Living Weapon", "Cellar Door", "Chorale of the Void", "Cloud Cover", "Cloudstone Curio", "Cryptic Pursuit",
	"Death Spark", "Delif's Cube", "Diseased Vermin", "Distant Memories", "Dracoplasm", "Duplicity", "Elvish Refueler", "Etched Slith", "Eumidian Wastewaker",
	"Eventide's Shadow", "Fangs of Kalonia", "Fertile Imagination", "Fiery Annihilation", "Finale of Glory", "Expel from Orazca", "Whirlpool Whelm"]
const BODIES := [
	"Lava Spike", "Lava Axe", "Elvish Visionary", "Shock", "Hill Giant", "Island", "Savannah Lions", "Ornithopter", "Mind Stone", "Grizzly Bears", "Counterspell",
	"Doom Blade", "Llanowar Elves", "Forest", "Staff of Nin", "Vigilance", "Lightning Bolt", "Opt", "Swamp", "Loxodon Warhammer", "Shivan Dragon", "Mountain", "Plains"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_wren_more"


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


## Everything that player has on the battlefield with that name.
func _all_of(e: RulesEngine, pid: int, card: String) -> Array:
	return e.state.zones.get_zone(BF).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool:
		return o.controller_id == pid and Query.called(o).get_slice(" // ", 0) == card)


func _yard(e: RulesEngine, pid: int) -> int:
	return e.state.zones.get_zone(GRAVEYARD, pid).object_ids.size()


func test_ainok_strike_leader() -> void:
	var e := _game()
	var dog := Play.put(e, db, 0, BF, "Ainok Strike Leader")
	_quiet(e)
	assert_eq(Play.combat(e, [dog], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq([Play.tokens(e, 0), _is(_token(e, 0), {"attacking": true}), _token(e, 0).tapped], [1, true, true])
	_use(e, dog, 0)
	assert_true(e.has_keyword(_token(e, 0), "Indestructible"))


func test_aisha() -> void:
	var e := _game()
	var monk := Play.put(e, db, 0, BF, "Aisha of Sparks and Smoke")
	Play.put(e, db, 0, HAND, "Lava Spike")
	Play.put(e, db, 0, HAND, "Lava Axe")
	_quiet(e)
	var before := _tapped(e)
	assert_eq(Play.combat(e, [monk]), "")
	assert_eq([Play.life(e, 1), _tapped(e) - before, _in(e, HAND, 0, ["Lava Axe", "Lava Spike"])], [33, 1, [1, 0]], "four damage: the Spike is free, the Axe costs too much")


func test_alandra() -> void:
	var e := _game()
	var dreamer := Play.put(e, db, 0, BF, "Alandra, Sky Dreamer")
	_quiet(e)
	for i in 5:
		e.draw_card(0)
		Play.resolve(e)
		assert_eq(Play.tokens(e, 0), 0 if i == 0 else 1)
	assert_eq([_pt(e, dreamer), _pt(e, _token(e, 0))], [[7, 9], [7, 7]], "five cards in hand")


func test_aminatou() -> void:
	var e := _game()
	var girl := Play.put(e, db, 0, BF, "Aminatou, the Fateshifter")
	girl.counters["loyalty"] = 3
	var elf := Play.put(e, db, 0, BF, "Elvish Visionary")
	Play.put(e, db, 0, HAND, "Shock")
	_quiet(e)
	_use(e, girl, 1, [elf.object_id])
	assert_eq([int(girl.counters["loyalty"]), Play.hand(e, 0), _have(e, 0, ["Elvish Visionary"])], [2, 2, [1]], "back, with a card")
	girl.counters["loyalty"] = 6
	girl.loyalty_turn = -1
	Play.put(e, db, 1, BF, "Hill Giant")
	_use(e, girl, 2)
	assert_eq([_have(e, 0, ["Hill Giant", "Elvish Visionary"]), _have(e, 1, ["Hill Giant", "Elvish Visionary"]), _have(e, 0, ["Island"])], [[1, 0], [0, 1], [4]], "nonland permanents change hands")


func test_arahbo() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Arahbo, Roar of the World")
	var cat := Play.put(e, db, 0, BF, "Savannah Lions")
	_quiet(e)
	assert_eq(Play.combat(e, [cat]), "")
	assert_eq(Play.life(e, 1), 30, "2 + 3, then doubled for three mana")


func test_arsenal_thresher() -> void:
	var e := _game()
	for n in ["Ornithopter", "Mind Stone", "Shock"]:
		Play.put(e, db, 0, HAND, n)
	_cast(e, "Arsenal Thresher")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Arsenal Thresher")), 2)


func test_auntie_ool() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Auntie Ool, Cursewretch")
	var mine := Play.put(e, db, 0, BF, "Hill Giant")
	var theirs := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.add_counters(mine, "-1/-1", 1, 0)
	Play.resolve(e)
	assert_eq([Play.hand(e, 0), Play.life(e, 1)], [1, 40])
	e.add_counters(theirs, "-1/-1", 1, 0)
	Play.resolve(e)
	assert_eq([Play.hand(e, 0), Play.life(e, 1), Play.life(e, 0)], [1, 39, 40])


func test_autumns_veil() -> void:
	for veil in [true, false]:
		var e := _game()
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		_quiet(e)
		if veil:
			_cast(e, "Autumn's Veil")
		assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Hill Giant")).ok)
		_they_cast(e, "Counterspell", [((e.state.stack as MagicStack).entries[-1] as StackEntry).stack_id])
		assert_eq(_have(e, 0, ["Hill Giant"]), [1 if veil else 0])
		e.priority.give(e.state, 1)
		assert_eq(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Doom Blade"), [bear.object_id]).ok, not veil, "black")
	var r := _game()
	var elf := Play.put(r, db, 0, BF, "Grizzly Bears")
	_quiet(r)
	_cast(r, "Autumn's Veil")
	_they_cast(r, "Shock", [elf.object_id])
	assert_eq(_have(r, 0, ["Grizzly Bears"]), [0], "red is no problem")


func test_barroom_brawl() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Barroom Brawl", [giant.object_id, bear.object_id])
	assert_eq([_have(e, 1, ["Grizzly Bears"]), giant.damage_marked], [[0], 2])


func test_bazaar_of_wonders() -> void:
	var e := _game()
	Play.put(e, db, 1, GRAVEYARD, "Shock")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_cast(e, "Bazaar of Wonders")
	assert_eq([_yard(e, 0), _yard(e, 1)], [0, 0])
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 38)
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 38, "there's a Shock in the graveyard now")
	_cast(e, "Grizzly Bears")
	_cast(e, "Grizzly Bears")
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [1])


func test_beorns_hospitality() -> void:
	var e := _game()
	var house := Play.put(e, db, 0, BF, "Beorn's Hospitality")
	var elf := Play.put(e, db, 0, BF, "Llanowar Elves")
	_quiet(e)
	var land := GameAction.new()
	land.kind = GameAction.Kind.PLAY_LAND
	land.player_id = 0
	land.object_id = Play.put(e, db, 0, HAND, "Forest").object_id
	assert_true(e.submit(land).ok)
	Play.resolve(e)
	assert_eq(_plus(elf), 1)
	_use(e, house, 0)
	assert_eq([e.is_creature_now(house), _pt(e, house), _is(house, {"subtype": "Bear"}), _is(house, {"type": "enchantment"})], [true, [21, 21], true, true])


func test_bomb_squad() -> void:
	var e := _game()
	var dwarf := Play.put(e, db, 0, BF, "Bomb Squad")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_use(e, dwarf, 0, [giant.object_id])
	assert_eq(int(giant.counters.get("fuse", 0)), 1)
	giant.counters["fuse"] = 3
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	e.sba.check(e)
	assert_eq([_have(e, 1, ["Hill Giant"]), Play.life(e, 1), Play.life(e, 0)], [[0], 36, 40])


func test_braided_net() -> void:
	var e := _game()
	_cast(e, "Braided Net")
	var net := Play.on_battlefield(e, 0, "Braided Net")
	var stone := Play.put(e, db, 1, BF, "Staff of Nin")
	_quiet(e)
	assert_eq(int(net.counters.get("net", 0)), 3)
	_use(e, net, 0, [stone.object_id])
	assert_eq([stone.tapped, int(net.counters["net"])], [true, 2])


func test_call_the_coppercoats() -> void:
	var e := _game()
	for n in ["Grizzly Bears", "Hill Giant", "Llanowar Elves"]:
		Play.put(e, db, 1, BF, n)
	_quiet(e)
	_cast(e, "Call the Coppercoats", [FACE])
	assert_eq(Play.tokens(e, 0), 3)


func test_campfire() -> void:
	var e := _game()
	var fire := Play.put(e, db, 0, BF, "Campfire")
	var boss := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	boss.is_commander = true
	Play.put(e, db, 0, GRAVEYARD, "Shock")
	_quiet(e)
	_use(e, fire, 1)
	assert_eq([_in(e, HAND, 0, ["Hill Giant"]), _in(e, LIBRARY, 0, ["Shock"]), _yard(e, 0), _in(e, EXILE, 0, ["Campfire"])], [[1], [1], 0, [1]])


func test_captain_america() -> void:
	var e := _game()
	var cap := Play.put(e, db, 0, BF, "Captain America, Team Leader")
	_quiet(e)
	_cast(e, "Iron Fist, Living Weapon")
	var fist := Play.on_battlefield(e, 0, "Iron Fist, Living Weapon")
	assert_eq([_plus(cap), _plus(fist), e.has_keyword(fist, "Haste"), e.has_keyword(fist, "Vigilance")], [1, 1, true, true])
	_cast(e, "Grizzly Bears")
	assert_eq(_plus(cap), 1, "a Bear is no Hero")


func test_cellar_door() -> void:
	var e := _game()
	var door := Play.put(e, db, 0, BF, "Cellar Door")
	var low := Play.put(e, db, 1, LIBRARY, "Hill Giant")
	var pile: Array[int] = e.state.zones.get_zone(LIBRARY, 1).object_ids
	pile.erase(low.object_id)
	pile.append(low.object_id)
	_quiet(e)
	_use(e, door, 0, [FACE])
	assert_eq([_in(e, GRAVEYARD, 1, ["Hill Giant"]), Play.tokens(e, 0)], [[1], 1], "the bottom card")
	door.tapped = false
	_use(e, door, 0, [FACE])
	assert_eq([_yard(e, 1), Play.tokens(e, 0)], [2, 1], "an Island")


func test_chorale_of_the_void() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	_quiet(e)
	_cast(e, "Chorale of the Void", [bear.object_id])
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq([Play.life(e, 1), _have(e, 0, ["Hill Giant"])], [35, [1]], "it joins the attack")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Chorale of the Void"]), [0], "nothing left the battlefield")


func test_cloud_cover() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Cloud Cover")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	_they_cast(e, "Shock", [bear.object_id])
	assert_eq(_in(e, HAND, 0, ["Grizzly Bears"]), [1])


func test_cloudstone_curio() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Cloudstone Curio")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Hill Giant", [], {}, _say(["Grizzly", "Yes"]))
	assert_eq([_in(e, HAND, 0, ["Grizzly Bears"]), _have(e, 0, ["Hill Giant"])], [[1], [1]])


func test_cryptic_pursuit() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Cryptic Pursuit")
	_quiet(e)
	_stack(e, 0, ["Lightning Bolt"])
	_cast(e, "Shock", [FACE])
	var hidden: Array = e.state.zones.get_zone(BF).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).face_down)
	assert_eq(hidden.size(), 1)
	e.destroy_permanent(e.state.objects[hidden[0]])
	Play.resolve(e)
	var bolt: Array = e.state.zones.get_zone(EXILE, 0).object_ids
	assert_eq(bolt.size(), 1, "an instant: exiled")
	var r := Play.cast(e, 0, e.state.objects[int(bolt[0])], [FACE])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 35)


func test_death_spark() -> void:
	for above in [true, false]:
		var e := _game()
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		Play.put(e, db, 0, GRAVEYARD, "Death Spark")
		_quiet(e)
		if above:
			e.destroy_permanent(bear)
			Play.resolve(e)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		assert_eq(_in(e, HAND, 0, ["Death Spark"]), [1 if above else 0])


func test_delifs_cube() -> void:
	var e := _game()
	var cube := Play.put(e, db, 0, BF, "Delif's Cube")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_use(e, cube, 0, [giant.object_id])
	assert_eq(Play.combat(e, [giant]), "")
	assert_eq([Play.life(e, 1), int(cube.counters.get("cube", 0))], [40, 1])
	_use(e, cube, 1, [giant.object_id])
	_cast(e, "Lightning Bolt", [giant.object_id])
	assert_eq([_have(e, 0, ["Hill Giant"]), int(cube.counters.get("cube", 0))], [[1], 0], "regenerated")


func test_diseased_vermin() -> void:
	var e := _game()
	var rat := Play.put(e, db, 0, BF, "Diseased Vermin")
	_quiet(e)
	assert_eq(Play.combat(e, [rat]), "")
	assert_eq([Play.life(e, 1), int(rat.counters.get("infection", 0))], [39, 1])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38)


func test_distant_memories() -> void:
	var e := _game()
	_stack(e, 0, ["Hill Giant"])
	_cast(e, "Distant Memories")
	var found: bool = _in(e, HAND, 0, ["Hill Giant"])[0] == 1
	assert_eq([Play.hand(e, 0), e.state.zones.get_zone(EXILE, 0).object_ids.size()], [1, 0] if found else [3, 1])


func test_dracoplasm() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Dracoplasm")
	var left: Array = _have(e, 0, ["Grizzly Bears", "Hill Giant"])
	var goo := Play.on_battlefield(e, 0, "Dracoplasm")
	assert_true(goo != null, "it ate something")
	if goo != null:
		var size := 5 - 2 * int(left[0]) - 3 * int(left[1])
		assert_eq(_pt(e, goo), [size, size])
		_use(e, goo, 0)
		assert_eq(_pt(e, goo), [size + 1, size])


func test_duplicity() -> void:
	var e := _game()
	_stack(e, 0, ["Hill Giant", "Shock", "Opt", "Island", "Swamp"])
	_cast(e, "Duplicity")
	var box := Play.on_battlefield(e, 0, "Duplicity")
	assert_eq(e.state.zones.get_zone(EXILE, 0).object_ids.size(), 5)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(e.state.zones.get_zone(EXILE, 0).object_ids.size(), 5, "not in the rival's upkeep")
	Play.put(e, db, 0, HAND, "Lightning Bolt")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([_in(e, HAND, 0, ["Hill Giant", "Shock", "Lightning Bolt"]), e.state.zones.get_zone(EXILE, 0).object_ids.size()], [[1, 1, 0], 1], "swapped")
	e.destroy_permanent(box)
	Play.resolve(e)
	assert_eq(_in(e, GRAVEYARD, 0, ["Lightning Bolt", "Duplicity"]), [1, 1])


func test_elvish_refueler() -> void:
	var e := _game()
	var elf := Play.put(e, db, 0, BF, "Elvish Refueler")
	_quiet(e)
	_use(e, elf, 0)
	assert_false(Play.activate(e, 0, elf, Play.ability(elf)).ok, "one a turn")
	e.priority.give(e.state, 0)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_use(e, elf, 0)
	assert_eq(_plus(elf), 2, "again in the next turn")


func test_etched_slith() -> void:
	var e := _game()
	var slith := Play.put(e, db, 0, BF, "Etched Slith")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	bear.counters["+1/+1"] = 1
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [slith], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _say(["Grizzly", "Yes"])), "")
	assert_eq([_plus(slith), _plus(bear)], [1, 0])


func test_eumidian_wastewaker() -> void:
	var e := _game()
	var bug := Play.put(e, db, 0, BF, "Eumidian Wastewaker")
	Play.put(e, db, 0, HAND, "Island")
	Play.put(e, db, 1, HAND, "Island")
	_quiet(e)
	assert_eq(Play.combat(e, [bug], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq([_yard(e, 0), _yard(e, 1)], [1, 1])
	var lands := 0
	for pid in 2:
		for id in e.state.zones.get_zone(GRAVEYARD, pid).object_ids:
			lands += 1 if ((e.state.objects[id] as GameObject).definition as CardDefinition).type_line.contains("Land") else 0
	assert_eq(Play.hand(e, 0) - (1 if _in(e, GRAVEYARD, 0, ["Island"])[0] == 0 else 0), lands, "a card for each land")


func test_eventides_shadow() -> void:
	var e := _game()
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	bear.counters["+1/+1"] = 3
	_quiet(e)
	_cast(e, "Eventide's Shadow")
	var gone := 3 - _plus(bear)
	assert_eq([Play.hand(e, 0), Play.life(e, 0), gone], [gone, 40 - gone, 3])


func test_fangs_of_kalonia() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	bear.counters["+1/+1"] = 1
	var elf := Play.put(e, db, 0, BF, "Llanowar Elves")
	_quiet(e)
	_cast(e, "Fangs of Kalonia", [bear.object_id])
	assert_eq([_plus(bear), _plus(elf)], [4, 0])
	_cast(e, "Fangs of Kalonia", [], {"mode": "overload"})
	assert_eq([_plus(bear), _plus(elf)], [10, 2])


func test_fertile_imagination() -> void:
	var e := _game()
	for n in ["Hill Giant", "Grizzly Bears", "Shock"]:
		Play.put(e, db, 1, HAND, n)
	e.interactive_seats = [0]
	_cast(e, "Fertile Imagination", [FACE], {}, _say(["Creature", "creature"]))
	assert_eq(Play.tokens(e, 0), 4)


func test_fiery_annihilation() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var hammer := Play.put(e, db, 1, BF, "Loxodon Warhammer")
	hammer.attached_to = giant.object_id
	_quiet(e)
	_cast(e, "Fiery Annihilation", [bear.object_id])
	assert_eq(_in(e, EXILE, 1, ["Grizzly Bears", "Loxodon Warhammer"]), [1, 0], "the Hammer isn't on the Bears")
	e = _game()
	giant = Play.put(e, db, 1, BF, "Hill Giant")
	hammer = Play.put(e, db, 1, BF, "Loxodon Warhammer")
	hammer.attached_to = giant.object_id
	_quiet(e)
	_cast(e, "Fiery Annihilation", [giant.object_id, hammer.object_id])
	assert_eq(_in(e, EXILE, 1, ["Hill Giant", "Loxodon Warhammer"]), [1, 1])


func test_finale_of_glory() -> void:
	var e := _game()
	_cast(e, "Finale of Glory", [], {"x": 2})
	assert_eq([Play.tokens(e, 0), _pt(e, _token(e, 0))], [2, [2, 2]])
	e = _game()
	_cast(e, "Finale of Glory", [], {"x": 10})
	assert_eq(Play.tokens(e, 0), 20)


func test_expel_from_orazca() -> void:
	for blessed in [false, true]:
		var e := _game() if blessed else Play.new_game(db, "Island")
		if not blessed:
			Play.lands(e, db, 0, "Island", 2)
		var giant := Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		e.sba.check(e)
		e.interactive_seats = [0]
		_cast(e, "Expel from Orazca", [giant.object_id])
		assert_eq([_in(e, HAND, 1, ["Hill Giant"]), _in(e, LIBRARY, 1, ["Hill Giant"])], [[0], [1]] if blessed else [[1], [0]], "ten permanents: %s" % blessed)


func test_whirlpool_whelm() -> void:
	for win in [true, false]:
		var e := _game()
		var giant := Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		_stack(e, 0 if win else 1, ["Shivan Dragon"])
		e.interactive_seats = [0]
		_cast(e, "Whirlpool Whelm", [giant.object_id])
		assert_eq([_in(e, HAND, 1, ["Hill Giant"]), _in(e, LIBRARY, 1, ["Hill Giant"])], [[0], [1]] if win else [[1], [0]], "won: %s" % win)
