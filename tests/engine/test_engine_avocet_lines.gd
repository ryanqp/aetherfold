@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, first part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Grist, the Hunger Tide", "Vedalken Squirrel-Whacker", "Centaur of Attention", "Mangara's Tome", "Parallel Thoughts", "Jeweled Amulet", "Ice Cauldron",
	"Dynaheir, Invoker Adept", "Drought", "Primitive Justice", "Guardian Angel", "Lightning Storm", "Spellweaver Volute", "Scheming Fence", "Shared Fate", "Space Beleren",
	"Tazri, Stalwart Survivor", "Ertai's Meddling", "Celestial Reunion"]
const BODIES := [
	"Scute Mob", "Woodland Changeling", "Grizzly Bears", "Raise Dead", "Essence Scatter", "Serra Angel", "Shivan Dragon", "Hill Giant", "Lightning Bolt",
	"Reach Through Mists", "Divination", "Island", "Mountain", "Goblin Piker", "Swamp", "Jayemdae Tome", "Rod of Ruin", "Prodigal Sorcerer", "Hypnotic Specter",
	"Nantuko Shade", "City of Brass", "Undead Gladiator", "Sol Ring", "Mind Stone", "Memnite", "Azure Mage", "Llanowar Elves", "Hangarback Walker", "Elvish Visionary",
	"Elvish Mystic", "Forest", "Plains"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_avocet_lines"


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


func _tap_lands(e: RulesEngine, pid: int, but: int = 0) -> void:
	var left := but
	for o in _all_on(e, pid):
		if e._is_land(o):
			(o as GameObject).tapped = left <= 0
			left -= 1


func _enters(e: RulesEngine, pid: int, card: String, answer: Callable = Callable()) -> GameObject:
	var o := Play.put(e, db, pid, BF, card)
	e.process_zone_events()
	Play.resolve(e, answer)
	e.sba.check(e)
	return o


func _lent_by(e: RulesEngine, o: GameObject, words: String) -> Ability:
	for a in e.layers.abilities_for(e.state, o):
		if (a as Ability).kind != &"TRIGGERED" and str((a as Ability).text).to_lower().contains(words):
			return a
	return null


func _use_lent(e: RulesEngine, o: GameObject, words: String, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> void:
	var a := _lent_by(e, o, words)
	assert_true(a != null, "nothing with " + words)
	if a == null:
		return
	var r := Play.activate(e, 0, o, a, targets, extra)
	assert_true(r.ok, r.error)
	Play.resolve(e, answer)
	e.sba.check(e)


func _way(e: RulesEngine, o: GameObject, words: String) -> Dictionary:
	for opt in e.kw.affordable_options(0, o):
		if (str(opt["label"]) + " " + str(opt["detail"])).to_lower().contains(words):
			return opt["extra"]
	assert_true(false, "no way with %s in %s" % [words, str(e.kw.affordable_options(0, o).map(func(x: Dictionary) -> String: return "%s: %s" % [x["label"], x["detail"]]))])
	return {}


func _tapped_lands(e: RulesEngine, pid: int) -> int:
	return _all_on(e, pid).filter(func(o: GameObject) -> bool: return e._is_land(o) and o.tapped).size()


func _marked(e: RulesEngine, o: GameObject, counter: String) -> int:
	return int((e.state.objects.get(o.object_id, o) as GameObject).counters.get(counter, 0))


func _ready(e: RulesEngine, pid: int, card: String) -> GameObject:
	var o := Play.put(e, db, pid, BF, card)
	o.summoned_this_turn = false
	return o


func _chapter(e: RulesEngine, saga: GameObject, n: int, answer: Callable = Callable()) -> void:
	e.triggers.add_lore(e, saga, n, true)
	Play.resolve(e, answer)
	e.sba.check(e)


func _marked_mana(e: RulesEngine) -> int:
	var n := 0
	for row in (e.mana.pool(0) as ManaPool).restricted:
		n += int((row as Dictionary)["n"])
	return n


func _chips(e: RulesEngine, pid: int) -> Array:
	return Array(e.state.zones.get_zone(BF, 0).emblem_ids).map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool: return o.controller_id == pid)


func test_grist() -> void:
	var e := _game()
	var grist := _level(e, "Grist, the Hunger Tide", 3)
	_stack(e, 0, ["Scute Mob", "Woodland Changeling", "Grizzly Bears"])
	_use(e, grist, 0)
	assert_eq([Play.tokens(e, 0), _marked(e, grist, "loyalty")], [3, 6], "two Insects were milled")
	assert_eq(_in(e, GRAVEYARD, 0, ["Scute Mob", "Woodland Changeling", "Grizzly Bears"]), [1, 1, 1])
	assert_eq([e.is_creature_now(grist), (grist.definition as CardDefinition).type_line], [false, "Legendary Planeswalker — Grist"])


func test_grist_off_the_battlefield() -> void:
	var e := _game()
	var def: CardDefinition = db.definition_for("Grist, the Hunger Tide")
	assert_eq([def.type_line, def.power, def.is_creature()], ["Legendary Planeswalker Creature — Grist Insect", "1", true])
	var grist := _level(e, "Grist, the Hunger Tide", 3)
	e.destroy_permanent(grist)
	e.process_zone_events()
	var dead: GameObject = _all_of(e, GRAVEYARD, 0, "Grist, the Hunger Tide")[0]
	assert_true((dead.definition as CardDefinition).is_creature(), "a creature card in the graveyard")
	_cast(e, "Raise Dead", [dead.object_id])
	assert_eq(Play.count_in(e, HAND, 0, "Grist, the Hunger Tide"), 1)
	_cast(e, "Grist, the Hunger Tide")
	var back := Play.on_battlefield(e, 0, "Grist, the Hunger Tide")
	assert_eq([_marked(e, back, "loyalty"), e.is_creature_now(back), e.is_planeswalker_now(back)], [3, false, true])


func test_grist_the_spell_is_a_creature_spell() -> void:
	var e := _game()
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Grist, the Hunger Tide"))
	assert_true(r.ok, r.error)
	e.priority.give(e.state, 1)
	r = Play.cast(e, 1, Play.put(e, db, 1, HAND, "Essence Scatter"), [(e.state.stack as MagicStack).top().stack_id])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Grist, the Hunger Tide"]), Play.count_in(e, GRAVEYARD, 0, "Grist, the Hunger Tide")], [[0], 1])


func test_grist_as_a_commander() -> void:
	assert_true(CommanderValidator.new()._can_be_commander({"type_line": "Legendary Planeswalker — Grist", "oracle_text": (db.definition_for("Grist, the Hunger Tide") as CardDefinition).oracle_text}))


func test_squirrel_whacker() -> void:
	var e := _game()
	_cast(e, "Vedalken Squirrel-Whacker")
	var it := Play.on_battlefield(e, 0, "Vedalken Squirrel-Whacker")
	assert_true(it != null, "each die shows at least a 1")
	var base: Array = it.marks["rolled_pt"]
	assert_eq([base.size(), _pt(e, it)], [2, base])
	assert_true(base.all(func(n: int) -> bool: return n >= 1 and n <= 6), str(base))


func test_squirrel_whacker_swaps_a_result() -> void:
	var e := _game()
	var it := Play.put(e, db, 0, BF, "Vedalken Squirrel-Whacker")
	e.process_zone_events()
	Play.resolve(e)
	it.marks["rolled_pt"] = [2, 9]
	e.interactive_seats = [0]
	var said := []
	_cast(e, "Centaur of Attention", [], {}, func(d: PlayerDecision) -> Variant:
		if not d.prompt.contains("Exchange"):
			return false
		said.append(str((d.info[str(d.candidates[1])] as Dictionary)["label"]))
		return d.candidates[1])
	var centaur := Play.on_battlefield(e, 0, "Centaur of Attention")
	assert_eq([said.size(), int((centaur.marks["stored"] as Array)[0])], [1, 9], "the 9 went to the roll")
	assert_eq(_pt(e, it), [2, int(str(said[0]).get_slice(" ", 1))], "and the roll to its toughness: " + str(said))


func test_mangaras_tome() -> void:
	var e := _game()
	_stack(e, 0, ["Serra Angel", "Shivan Dragon", "Hill Giant", "Grizzly Bears", "Lightning Bolt"])
	var tome := _enters(e, 0, "Mangara's Tome")
	var pile := _exiled(e, 0)
	assert_eq([pile.size(), pile.all(func(o: GameObject) -> bool: return o.face_down), (tome.marks["pile"] as Array).size()], [5, true, 5])
	var deck: int = e.state.zones.get_zone(LIBRARY, 0).object_ids.size()
	_use(e, tome, 0)
	_cast(e, "Reach Through Mists")
	assert_eq([_exiled(e, 0).size(), Play.hand(e, 0), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [4, 1, deck], "the pile's top card instead")
	assert_false(e.state.objects[int(e.state.zones.get_zone(HAND, 0).object_ids[0])].face_down)
	_cast(e, "Reach Through Mists")
	assert_eq([_exiled(e, 0).size(), Play.hand(e, 0), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [4, 2, deck - 1], "only the next one")


func test_parallel_thoughts() -> void:
	var e := _game()
	_enters(e, 0, "Parallel Thoughts")
	assert_eq(_exiled(e, 0).size(), 7)
	var deck: int = e.state.zones.get_zone(LIBRARY, 0).object_ids.size()
	_cast(e, "Divination")
	assert_eq([_exiled(e, 0).size(), Play.hand(e, 0), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [5, 2, deck])
	e.interactive_seats = [0]
	_cast(e, "Divination", [], {}, _no())
	assert_eq([_exiled(e, 0).size(), Play.hand(e, 0), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [5, 4, deck - 2], "you may")
	var at := [0]
	_cast(e, "Divination", [], {}, func(d: PlayerDecision) -> Variant:
		at[0] += 1
		return true if at[0] == 1 else false)
	assert_eq([_exiled(e, 0).size(), Play.hand(e, 0)], [4, 6], "once yes, once no")


func test_parallel_thoughts_with_an_empty_pile() -> void:
	var e := _game()
	var thoughts := _enters(e, 0, "Parallel Thoughts")
	(thoughts.marks["pile"] as Array).clear()
	_cast(e, "Divination")
	assert_eq([Play.hand(e, 0), _exiled(e, 0).size()], [2, 7], "a bot draws from the library then")


func test_jeweled_amulet() -> void:
	var e := _game()
	var gem := _ready(e, 0, "Jeweled Amulet")
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Island", 1)
	_use(e, gem, 0)
	assert_eq([_marked(e, gem, "charge"), str(gem.marks["noted_mana"]), gem.tapped], [1, "{U}", true])
	gem.tapped = false
	assert_false(Play.activate(e, 0, gem, Play.ability(gem, &"ACTIVATED", 0)).ok, "it has a counter")
	_tap_for(e, gem, 0, {"auto_pay": true})
	assert_eq([_pool(e), _marked(e, gem, "charge")], [[0, 1, 0, 0, 0, 0], 0])


func test_ice_cauldron() -> void:
	var e := _game()
	var pot := _ready(e, 0, "Ice Cauldron")
	Play.put(e, db, 0, HAND, "Hill Giant")
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Island", 2)
	Play.lands(e, db, 0, "Mountain", 1)
	_use(e, pot, 0, [], {"x": 3})
	assert_eq([_marked(e, pot, "charge"), str(pot.marks["noted_mana"]), _exiled(e, 0).size()], [1, "{U}{U}{R}", 1])
	var giant: GameObject = _exiled(e, 0)[0]
	pot.tapped = false
	assert_eq(e.kw.affordable_options(0, Play.put(e, db, 0, HAND, "Goblin Piker")).size(), 0, "only for the exiled card")
	Play.lands(e, db, 0, "Swamp", 1)
	var r := Play.cast(e, 0, giant)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Hill Giant"]), pot.tapped, _marked(e, pot, "charge")], [[1], true, 0])


func test_dynaheir() -> void:
	var e := _game()
	var her := _ready(e, 0, "Dynaheir, Invoker Adept")
	var tome := _ready(e, 0, "Jayemdae Tome")
	var rod := _ready(e, 0, "Rod of Ruin")
	_use(e, her, 0)
	_use(e, rod, 0, [FACE])
	assert_eq(Play.life(e, 1), 39, "three mana isn't four")
	_use(e, tome, 0)
	assert_eq(Play.hand(e, 0), 2, "copied")
	tome.tapped = false
	_use(e, tome, 0)
	assert_eq(Play.hand(e, 0), 3, "only the next one")


func test_dynaheir_lends_haste_for_abilities() -> void:
	var e := _game()
	var tim := Play.put(e, db, 0, BF, "Prodigal Sorcerer")
	tim.summoned_this_turn = true
	assert_false(Play.activate(e, 0, tim, Play.ability(tim, &"ACTIVATED", 0), [FACE]).ok)
	Play.put(e, db, 0, BF, "Dynaheir, Invoker Adept")
	_use(e, tim, 0, [FACE])
	assert_eq(Play.life(e, 1), 39)


func test_drought() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Drought")
	_cast(e, "Hypnotic Specter")
	assert_eq(Play.count_in(e, BF, 0, "Swamp"), 2, "two black mana symbols, two Swamps")
	_cast(e, "Grizzly Bears")
	assert_eq(Play.count_in(e, BF, 0, "Swamp"), 2)
	Play.lands(e, db, 0, "Swamp", 1)
	var shade := _ready(e, 0, "Nantuko Shade")
	_use(e, shade, 0)
	assert_eq([_pt(e, shade), Play.count_in(e, BF, 0, "Swamp")], [[3, 2], 2], "abilities too")


func test_drought_without_enough_swamps() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Drought")
	for o in _all_on(e, 0).filter(func(c: GameObject) -> bool: return Query.called(c) == "Swamp").slice(0, 3):
		e.state.zones.move((o as GameObject).object_id, GRAVEYARD, 0)
	Play.lands(e, db, 0, "City of Brass", 3)
	assert_eq(e.kw.affordable_options(0, Play.put(e, db, 0, HAND, "Hypnotic Specter")).size(), 0, "one Swamp only")
	var man := Play.put(e, db, 0, HAND, "Undead Gladiator")
	_special(e, man, "cycle")
	assert_eq([Play.count_in(e, BF, 0, "Swamp"), Play.hand(e, 0)], [0, 2], "cycling {1}{B} takes the last one")


func test_primitive_justice() -> void:
	var e := _game()
	var things := ["Sol Ring", "Mind Stone", "Rod of Ruin", "Jayemdae Tome"].map(func(n: String) -> GameObject: return Play.put(e, db, 1, BF, n))
	var card := Play.put(e, db, 0, HAND, "Primitive Justice")
	var how := _way(e, card, "{1}{r} once and {1}{g} once")
	assert_eq(how.get("add_ns"), [1, 1])
	var r := Play.cast(e, 0, card, things.slice(0, 3).map(func(o: GameObject) -> int: return o.object_id), how)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 1, ["Sol Ring", "Mind Stone", "Rod of Ruin", "Jayemdae Tome"]), Play.life(e, 0)], [[0, 0, 0, 1], 41])
	assert_eq(_tapped_lands(e, 0), 6)
	_cast(e, "Primitive Justice", [(things[3] as GameObject).object_id])
	assert_eq([_have(e, 1, ["Jayemdae Tome"]), Play.life(e, 0)], [[0], 41], "nothing more paid")


func test_guardian_angel() -> void:
	var e := _game()
	var giant := _ready(e, 0, "Hill Giant")
	_cast(e, "Guardian Angel", [giant.object_id], {"x": 1})
	assert_eq(_chips(e, 0).size(), 1)
	var chip: GameObject = _chips(e, 0)[0]
	assert_true(e.legal_actions(0).any(func(a: Variant) -> bool: return a is GameAction and (a as GameAction).object_id == chip.object_id), "offered")
	var r := Play.activate(e, 0, chip, Play.ability(chip, &"ACTIVATED", 0))
	assert_true(r.ok and (e.state.stack as MagicStack).is_empty(), "doesn't use the stack: " + r.error)
	_they_cast(e, "Lightning Bolt", [giant.object_id])
	assert_eq([_have(e, 0, ["Hill Giant"]), giant.damage_marked], [[1], 1], "1 and 1 more prevented")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(_chips(e, 0).size(), 0, "until end of turn")


func test_lightning_storm() -> void:
	var e := _game()
	var giant := _ready(e, 1, "Hill Giant")
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Storm"), [giant.object_id])
	assert_true(r.ok, r.error)
	assert_eq([_chips(e, 0).size(), _chips(e, 1).size()], [1, 1], "any player")
	var chip: GameObject = _chips(e, 0)[0]
	assert_false(Play.activate(e, 0, chip, Play.ability(chip, &"ACTIVATED", 0)).ok, "nothing to discard")
	Play.put(e, db, 0, HAND, "Island")
	r = Play.activate(e, 0, chip, Play.ability(chip, &"ACTIVATED", 0))
	assert_true(r.ok, r.error)
	e.interactive_seats = [0]
	Play.resolve(e, _face())
	assert_eq([Play.life(e, 1), _have(e, 1, ["Hill Giant"]), Play.count_in(e, GRAVEYARD, 0, "Island")], [35, [1], 1], "3 and 2 more, at the player now")
	e.sba.check(e)
	assert_eq(_chips(e, 0).size() + _chips(e, 1).size(), 0)


func test_lightning_storm_alone_and_answered() -> void:
	var e := _game()
	_cast(e, "Lightning Storm", [FACE])
	assert_eq(Play.life(e, 1), 37)
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Storm"), [FACE])
	assert_true(r.ok, r.error)
	Play.put(e, db, 1, HAND, "Island")
	var chip: GameObject = _chips(e, 1)[0]
	e.priority.give(e.state, 1)
	r = Play.activate(e, 1, chip, Play.ability(chip, &"ACTIVATED", 0))
	assert_true(r.ok, r.error)
	e.interactive_seats = [1]
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return ME if d.candidates.has(ME) else null)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [35, 37], "the rival sent it back")


func test_spellweaver_volute() -> void:
	var e := _game()
	var bolt := Play.put(e, db, 1, GRAVEYARD, "Lightning Bolt")
	var recall := Play.put(e, db, 0, GRAVEYARD, "Reach Through Mists")
	Play.lands(e, db, 0, "Island", 6)
	_cast(e, "Spellweaver Volute", [bolt.object_id])
	var aura := Play.on_battlefield(e, 0, "Spellweaver Volute")
	assert_eq(aura.attached_to, bolt.object_id)
	_cast(e, "Divination", [], {}, _face())
	assert_eq([Play.life(e, 1), Play.count_in(e, EXILE, 1, "Lightning Bolt"), aura.attached_to], [37, 1, recall.object_id])
	_cast(e, "Divination")
	assert_eq([Play.hand(e, 0), _have(e, 0, ["Spellweaver Volute"]), Play.count_in(e, EXILE, 0, "Reach Through Mists")], [5, [0], 1], "no other instant card is left")


func test_scheming_fence() -> void:
	var e := _game()
	var tim := _ready(e, 1, "Prodigal Sorcerer")
	e.interactive_seats = [0]
	_cast(e, "Scheming Fence", [], {}, func(d: PlayerDecision) -> Variant: return tim.object_id if d.candidates.has(tim.object_id) else null)
	e.interactive_seats = []
	var fence := Play.on_battlefield(e, 0, "Scheming Fence")
	fence.summoned_this_turn = false
	assert_eq(int(fence.marks.get("chosen_object", 0)), tim.object_id)
	e.priority.give(e.state, 1)
	assert_false(Play.activate(e, 1, tim, Play.ability(tim, &"ACTIVATED", 0), [ME]).ok, "theirs can't be used")
	e.priority.give(e.state, 0)
	_use_lent(e, fence, "damage", [FACE])
	assert_eq(Play.life(e, 1), 39)
	_dies(e, tim)
	assert_true(_lent_by(e, fence, "damage") == null, "gone with it")


func test_scheming_fence_pays_with_any_color() -> void:
	var e := _game()
	var dragon := _ready(e, 1, "Shivan Dragon")
	_cast(e, "Scheming Fence", [], {})
	var fence := Play.on_battlefield(e, 0, "Scheming Fence")
	fence.marks["chosen_object"] = dragon.object_id
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Island", 1)
	_use_lent(e, fence, "+1/+0")
	assert_eq(_pt(e, fence), [3, 3])


func test_shared_fate() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Shared Fate")
	_stack(e, 1, ["Hill Giant", "Mountain"])
	_cast(e, "Divination")
	assert_eq([Play.hand(e, 0), _exiled(e, 1).size()], [0, 2])
	var giant: GameObject = _all_of(e, EXILE, 1, "Hill Giant")[0]
	assert_eq([giant.face_down, _free_of(e, 0, giant), _free_of(e, 1, giant)], [true, false, true], "yours to play")
	var r := Play.cast(e, 0, giant)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Hill Giant"]), [1])
	var mine: int = e.state.zones.get_zone(LIBRARY, 0).object_ids.size()
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([_exiled(e, 0).size(), e.state.zones.get_zone(LIBRARY, 0).object_ids.size(), Play.hand(e, 1)], [1, mine - 1, 0], "their draw takes one of yours")


func test_space_beleren_sectors() -> void:
	var e := _game()
	var mine := [_ready(e, 0, "Hill Giant"), _ready(e, 0, "Grizzly Bears")]
	var theirs := [_ready(e, 1, "Serra Angel"), _ready(e, 1, "Goblin Piker")]
	e.interactive_seats = [0, 1]
	var order := []
	_cast(e, "Space Beleren", [], {}, func(d: PlayerDecision) -> Variant:
		order.append(d.player_id)
		return "beta" if d.prompt.contains("Hill Giant") or d.prompt.contains("Serra") else "alpha")
	assert_eq([order, (mine + theirs).map(func(o: GameObject) -> String: return o.sector)], [[1, 1, 0, 0], ["beta", "alpha", "beta", "alpha"]], "opponents first")
	assert_true(e.designations(mine[0]).has("beta sector"))
	var jace := Play.on_battlefield(e, 0, "Space Beleren")
	_use(e, jace, 1, [], {}, func(_d: PlayerDecision) -> Variant: return "alpha")
	assert_eq([_plus(mine[0]), _plus(mine[1]), _plus(theirs[0]), _plus(theirs[1])], [0, 1, 0, 1])
	_cast(e, "Memnite", [], {}, func(_d: PlayerDecision) -> Variant: return "gamma")
	assert_eq(Play.on_battlefield(e, 0, "Memnite").sector, "gamma", "a new one is asked for")
	e.state.zones.move(jace.object_id, GRAVEYARD, 0)
	e.sba.check(e)
	assert_eq(str(mine[0].sector), "", "no space sculptor, no sectors")


func test_space_beleren_blocks() -> void:
	var e := _game()
	var giant := _ready(e, 0, "Hill Giant")
	var angel := _ready(e, 1, "Serra Angel")
	var piker := _ready(e, 1, "Goblin Piker")
	var jace := _level(e, "Space Beleren", 4)
	e.sba.check(e)
	giant.sector = "alpha"
	angel.sector = "beta"
	piker.sector = "alpha"
	_use(e, jace, 0)
	assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_false(_block(e, {giant: angel}), "another sector")
	assert_true(_block(e, {giant: piker}))


func test_space_beleren_destroys() -> void:
	var e := _game()
	var giant := _ready(e, 0, "Hill Giant")
	var angel := _ready(e, 1, "Serra Angel")
	var piker := _ready(e, 1, "Goblin Piker")
	var jace := _level(e, "Space Beleren", 6)
	e.sba.check(e)
	assert_true(giant.sector != "" and angel.sector != "" and piker.sector != "")
	giant.sector = "alpha"
	angel.sector = "beta"
	piker.sector = "beta"
	_use(e, jace, 2)
	assert_eq([_have(e, 0, ["Hill Giant"]), _have(e, 1, ["Serra Angel", "Goblin Piker"])], [[1], [0, 0]], "the bot picks the sector that hurts the rival")


func test_tazri() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Tazri, Stalwart Survivor")
	var tim := _ready(e, 0, "Prodigal Sorcerer")
	var bears := _ready(e, 0, "Grizzly Bears")
	assert_true(_lent_by(e, tim, "add one mana") != null)
	assert_eq([Query._matches(tim, tim, {}), e.layers.condition_met(e.state, tim, {"other_act": true}), e.layers.condition_met(e.state, bears, {"other_act": true})], [true, true, false])
	var mage := _ready(e, 0, "Azure Mage")
	_tap_lands(e, 0)
	assert_false(e.can_afford(0, ManaCost.parse("{U}")), "not for a spell")
	assert_false(Play.activate(e, 0, mage, Play.ability(mage, &"ACTIVATED", 0)).ok, "the two blue creatures, Tazri, and nothing from the Bears")
	Play.lands(e, db, 0, "Island", 1)
	_use(e, mage, 0)
	assert_eq([Play.hand(e, 0), tim.tapped, mage.tapped, bears.tapped], [1, true, true, false])


func test_tazri_mills() -> void:
	var e := _game()
	var tazri := _ready(e, 0, "Tazri, Stalwart Survivor")
	_stack(e, 0, ["Prodigal Sorcerer", "Llanowar Elves", "Grizzly Bears", "Undead Gladiator", "Rod of Ruin"])
	_use(e, tazri, 0)
	assert_eq([_in(e, HAND, 0, ["Prodigal Sorcerer", "Undead Gladiator"]), _in(e, GRAVEYARD, 0, ["Llanowar Elves", "Grizzly Bears", "Rod of Ruin"])], [[1, 1], [1, 1, 1]],
		"not the ones with only a mana ability, and cycling counts")


func test_ertais_meddling() -> void:
	var e := _game()
	e.priority.give(e.state, 1)
	var r := Play.cast(e, 1, Play.put(e, db, 1, HAND, "Lightning Bolt"), [ME])
	assert_true(r.ok, r.error)
	e.priority.give(e.state, 0)
	r = Play.cast(e, 0, Play.put(e, db, 0, HAND, "Ertai's Meddling"), [(e.state.stack as MagicStack).top().stack_id], {"x": 2})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	var bolt: GameObject = _exiled(e, 1)[0]
	assert_eq([Play.life(e, 0), _marked(e, bolt, "delay")], [40, 2])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq([Play.life(e, 0), _marked(e, bolt, "delay")], [40, 1])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_marked(e, bolt, "delay"), 1, "only in that player's upkeeps")
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq([Play.life(e, 0), Play.count_in(e, GRAVEYARD, 1, "Lightning Bolt")], [37, 1], "back on the stack, same target")


func test_ertais_meddling_with_x_and_a_permanent() -> void:
	var e := _game()
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var r := Play.cast(e, 1, Play.put(e, db, 1, HAND, "Hangarback Walker"), [], {"x": 2})
	assert_true(r.ok, r.error)
	e.priority.give(e.state, 0)
	var card := Play.put(e, db, 0, HAND, "Ertai's Meddling")
	r = Play.cast(e, 0, card, [(e.state.stack as MagicStack).top().stack_id], {"x": 1})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	_my_turn(e, EngineEnums.Step.DRAW)
	var walker := Play.on_battlefield(e, 1, "Hangarback Walker")
	assert_true(walker != null)
	assert_eq(_plus(walker), 2, "X is still 2")


func test_celestial_reunion() -> void:
	var e := _game()
	_ready(e, 0, "Llanowar Elves")
	Play.put(e, db, 0, HAND, "Elvish Visionary")
	_stack(e, 0, ["Elvish Mystic"])
	var card := Play.put(e, db, 0, HAND, "Celestial Reunion")
	var how := _way(e, card, "type elf").merged({"x": 1})
	assert_eq(how.get("cost_type"), "Elf")
	var r := Play.cast(e, 0, card, [], how)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Elvish Mystic"]), Play.count_in(e, HAND, 0, "Elvish Visionary")], [[1], 1], "straight onto the battlefield")
	_stack(e, 0, ["Goblin Piker"])
	_cast(e, "Celestial Reunion", [], {"x": 2})
	assert_eq([_have(e, 0, ["Goblin Piker"]), Play.count_in(e, HAND, 0, "Goblin Piker")], [[0], 1], "without the cost it's for the hand")


func test_celestial_reunion_of_another_type() -> void:
	var e := _game()
	_ready(e, 0, "Llanowar Elves")
	_ready(e, 0, "Elvish Visionary")
	_stack(e, 0, ["Goblin Piker"])
	var card := Play.put(e, db, 0, HAND, "Celestial Reunion")
	var r := Play.cast(e, 0, card, [], _way(e, card, "type elf").merged({"x": 2}))
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Goblin Piker"]), Play.count_in(e, HAND, 0, "Goblin Piker")], [[0], 1], "not an Elf")


func test_centaur_of_attention() -> void:
	var e := _game()
	_cast(e, "Centaur of Attention")
	var it := Play.on_battlefield(e, 0, "Centaur of Attention")
	assert_eq((it.marks["stored"] as Array).size(), 5)
	var base := int((it.definition as CardDefinition).power)
	it.marks["stored"] = [4, 4, 1, 2, 4]
	assert_eq(_pt(e, it), [base + 3, int((it.definition as CardDefinition).toughness) + 3])
	_my_turn(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_true(((it.marks["stored"] as Array).count(4)) >= 3, "the fours are kept")
	e.interactive_seats = [0]
	it.marks["stored"] = [6, 6, 6, 6, 1]
	_my_turn(e, EngineEnums.Step.BEGIN_COMBAT, func(d: PlayerDecision) -> Variant: return false if d.prompt.contains("Reroll one more") or not d.prompt.contains("Stored") else 4)
	Play.resolve(e, _no())
	assert_eq((it.marks["stored"] as Array).slice(0, 4), [6, 6, 6, 6])


func _free_of(e: RulesEngine, pid: int, o: GameObject) -> bool:
	return AbilityExecutor.PlayEffects.allowed(e, pid, o).is_empty()
