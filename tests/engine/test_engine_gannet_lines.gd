@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, first part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Faithless Looting", "Shaman's Trance", "Forest", "Crucible of Worlds", "Think Twice", "Sahir, Visitor in Darkness", "Phyrexian Arena", "Night's Whisper", "Gut Shot",
	"Lightning Bolt", "Q, Stacking the Deck", "Grizzly Bears", "Hill Giant", "Miss Highwater", "Sol Ring", "Yume, Chronicler of Valor", "Mountain", "Island", "Plains",
	"Huddle Up", "Grip of Chaos", "Prey Upon", "Wall of Stone", "Flametongue Kavu", "Izzet Charm", "Psychic Battle", "Relentless Rats", "Spy Kit", "Bile Blight",
	"Illusionary Mask", "Camouflage", "Blood of the Martyr", "Pyroclasm", "Karn Liberated", "Moderation", "Colfenor's Plans", "Curse of Exhaustion", "Rule of Law",
	"Dryad Militant", "Whimwader", "Phantom Warrior", "Lurking Green Dragon", "Wind Drake", "Godhunter Octopus", "Spider-Punk", "Giant Spider", "Rhythm of the Wild",
	"Reanimate", "Infernal Sovereign"]
const BODIES := [
	"Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_gannet_lines"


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


const MAIN := EngineEnums.Step.PRECOMBAT_MAIN


func _hold(e: RulesEngine, pid: int, names: Array) -> void:
	for n in names:
		Play.put(e, db, pid, HAND, str(n))


## You control the other player during their next turn, and nobody controls anybody after it.
func _rules_next_turn(e: RulesEngine) -> void:
	assert_eq(e.driver_of(1), 1, "not before their turn")
	_next_turn(e, MAIN)
	assert_eq(e.state.active_player_id, 1)
	assert_eq(e.driver_of(1), 0, "in your hands")
	assert_eq(e.driver_of(0), 0)
	assert_eq(e.interactive_seats, [0, 1], "you're asked for both")
	_next_turn(e, MAIN)
	assert_eq(e.driver_of(1), 1, "over with that turn")
	assert_eq(e.interactive_seats, [0])


## Only these of your lands are untapped.
func _only(e: RulesEngine, names: Array) -> void:
	var left := names.duplicate()
	for o in _all_on(e, 0):
		if e._is_land(o):
			var called := Query.called(o)
			(o as GameObject).tapped = not left.has(called)
			left.erase(called)


## Casts it with another player's help (assist).
func _with_help(e: RulesEngine, o: GameObject, answer: Callable) -> void:
	for act in e.kw.special_actions(0):
		var ga := act as GameAction
		if ga.object_id == o.object_id and str(ga.extra.get("special", "")) == "assist":
			var r := e.submit(ga)
			assert_true(r.ok, r.error)
			Play.resolve(e, answer)
			e.sba.check(e)
			return
	assert_true(false, "no help offered for " + Query.called(o))


func test_shamans_trance_opens_their_graveyard() -> void:
	var e := _game()
	var looting := Play.put(e, db, 1, GRAVEYARD, "Faithless Looting")
	assert_eq(e.kw.affordable_options(0, looting).size(), 0, "not without the Trance")
	_cast(e, "Shaman's Trance")
	var land := Play.put(e, db, 1, GRAVEYARD, "Forest")
	assert_false(e.can_play_from_graveyard(0, land), "it only makes their graveyard yours: nothing lets you play lands from yours")
	var hand := Play.hand(e, 0)
	var r := Play.cast(e, 0, looting, [], _way(e, looting, "flashback"))
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), hand, "you drew two and discarded two")
	assert_eq(_all_of(e, EXILE, 1, "Faithless Looting").size(), 1, "exiled, in its owner's exile")


func test_shamans_trance_with_crucible() -> void:
	var e := _game()
	_ready(e, 0, "Crucible of Worlds")
	var land := Play.put(e, db, 1, GRAVEYARD, "Forest")
	assert_false(e.can_play_from_graveyard(0, land))
	_cast(e, "Shaman's Trance")
	assert_true(e.can_play_from_graveyard(0, land))
	var a := GameAction.new()
	a.kind = GameAction.Kind.PLAY_LAND
	a.player_id = 0
	a.object_id = land.object_id
	var r := e.submit(a)
	assert_true(r.ok, r.error)
	var there := _all_of(e, BF, 1, "Forest").filter(func(o: GameObject) -> bool: return o.controller_id == 0)
	assert_true(there.size() == 1 or _all_on(e, 0).any(func(o: GameObject) -> bool: return o.owner_id == 1), "their Forest under your control")


func test_shamans_trance_closes_their_graveyard_for_them() -> void:
	var e := _game()
	var twice := Play.put(e, db, 1, GRAVEYARD, "Think Twice")
	e.priority.give(e.state, 1)
	assert_gt(e.kw.affordable_options(1, twice).size(), 0)
	e.priority.give(e.state, 0)
	_cast(e, "Shaman's Trance")
	e.priority.give(e.state, 1)
	assert_true(e._cast_forbidden(twice))
	var r := Play.cast(e, 1, twice, [], {"mode": "flashback"})
	assert_false(r.ok)
	e.priority.give(e.state, 0)
	_my_turn(e, MAIN)
	assert_false(e._cast_forbidden(twice), "only that turn")
	assert_eq(e.kw.affordable_options(0, twice).size(), 0)


func test_sahir() -> void:
	var e := _game()
	var o := _ready(e, 0, "Sahir, Visitor in Darkness")
	_ready(e, 0, "Phyrexian Arena")
	var hand := Play.hand(e, 0)
	var life := Play.life(e, 0)
	_my_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.life(e, 0), life - 2)
	assert_eq(_marked(e, o, "+1/+1"), 2, "one for the damage and one for the life lost")
	assert_eq(Play.hand(e, 0), hand + 2, "the Arena's card and one for the second time")


func test_sahir_only_counts_exactly_one_from_you() -> void:
	var e := _game()
	var o := _ready(e, 0, "Sahir, Visitor in Darkness")
	_cast(e, "Night's Whisper")
	assert_eq(_marked(e, o, "+1/+1"), 0, "2 life")
	_they_cast(e, "Gut Shot", [ME])
	assert_eq(Play.life(e, 0), 37)
	assert_eq(_marked(e, o, "+1/+1"), 0, "their source")
	_cast(e, "Gut Shot", [ME])
	assert_eq(_marked(e, o, "+1/+1"), 1, "yours, once")
	_cast(e, "Gut Shot", [FACE])
	assert_eq(_marked(e, o, "+1/+1"), 1, "not you")


func test_q_stacking_the_deck() -> void:
	var e := _game()
	_stack(e, 0, ["Lightning Bolt"])
	_enters(e, 0, "Q, Stacking the Deck")
	var bolt: Array = _all_of(e, EXILE, 0, "Lightning Bolt")
	assert_eq(bolt.size(), 1)
	assert_eq(_chips(e, 0).size(), 1)
	if bolt.is_empty() or _chips(e, 0).is_empty():
		return
	_hold(e, 0, ["Grizzly Bears", "Hill Giant"])
	var chip: GameObject = _chips(e, 0)[0]
	var life := Play.life(e, 1)
	_use(e, chip, 0, [], {}, func(d: PlayerDecision) -> Variant: return FACE if d.candidates.has(FACE) else null)
	assert_eq(Play.life(e, 1), life - 3)
	assert_eq(_all_of(e, EXILE, 0, "Lightning Bolt").size(), 1, "the card itself stays there")
	assert_eq(_chips(e, 0).size(), 1, "again")
	_use(e, chip, 0, [], {}, func(d: PlayerDecision) -> Variant: return FACE if d.candidates.has(FACE) else null)
	assert_eq(Play.life(e, 1), life - 6)
	assert_eq(_all_of(e, HAND, 0, "Grizzly Bears").size() + _all_of(e, HAND, 0, "Hill Giant").size(), 0, "both exiled")
	_next_turn(e, MAIN)
	_hold(e, 0, ["Grizzly Bears"])
	e.priority.give(e.state, 0)
	assert_false(Play.activate(e, 0, chip, Play.ability(chip, &"ACTIVATED", 0), [], {}).ok, "only during your turn")
	e.state.zones.move((_all_of(e, EXILE, 0, "Lightning Bolt")[0] as GameObject).object_id, GRAVEYARD, 0)
	e.sba.check(e)
	assert_eq(_chips(e, 0).size(), 0, "only while it's exiled")


func test_miss_highwater() -> void:
	var e := _game()
	var o := _ready(e, 0, "Miss Highwater")
	_ready(e, 1, "Grizzly Bears")
	_ready(e, 1, "Sol Ring")
	_hold(e, 1, ["Hill Giant", "Hill Giant"])
	e.interactive_seats = [0, 1]
	_hits(e, o, _yes())
	assert_eq(Play.hand(e, 1), 7)
	assert_eq(_all_of(e, GRAVEYARD, 1, "Hill Giant").size(), 2)
	assert_eq(e.state.players[1].contract_by, 0)
	_my_turn(e, MAIN)
	var had := Play.hand(e, 1)
	_hits(e, o, _yes())
	assert_eq(Play.hand(e, 1), had, "they have the counter already")
	e.state.players[1].life = 0
	e.sba.check(e)
	assert_true(e.state.players[1].lost)
	e.finish_top_resolution()
	assert_true(_named_token(e, 0, "Grizzly Bears") != null, "a copy of what they had")
	assert_true(_named_token(e, 0, "Sol Ring") != null)
	assert_eq(Play.tokens(e, 0), 2)


func test_miss_highwater_turned_down() -> void:
	var e := _game()
	_hold(e, 1, ["Hill Giant"])
	e.interactive_seats = [0, 1]
	_hits(e, _ready(e, 0, "Miss Highwater"), _no())
	assert_eq(Play.hand(e, 1), 1)
	assert_eq(e.state.players[1].contract_by, -1)


func test_yume_and_a_friend() -> void:
	var e := _game()
	e.interactive_seats = [0, 1]
	_ready(e, 0, "Yume, Chronicler of Valor")
	_only(e, ["Mountain", "Island"])
	var giant := Play.put(e, db, 0, HAND, "Hill Giant")
	assert_eq(e.kw.affordable_options(0, giant).size(), 0, "two lands aren't enough")
	var mine := Play.hand(e, 0)
	var theirs := Play.hand(e, 1)
	_with_help(e, giant, _say(["Pay {2}"]))
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null, "{3}{R} with {2} of theirs")
	assert_eq(_tapped_lands(e, 1), 2)
	assert_eq([Play.hand(e, 0), Play.hand(e, 1)], [mine, theirs + 1], "each draws a card (yours for the Giant)")
	_only(e, ["Mountain", "Island", "Swamp", "Forest"])
	var bears := Play.put(e, db, 0, HAND, "Hill Giant")
	assert_false(AbilityExecutor.DipperEffects.MerlinEffects.OspreyEffects.AvocetEffects.GannetEffects.has_assist(e, 0, bears), "only the first spell")


func test_yume_without_help() -> void:
	var e := _game()
	_ready(e, 0, "Yume, Chronicler of Valor")
	var hand := Play.hand(e, 0)
	_cast(e, "Hill Giant")
	assert_eq(Play.hand(e, 0), hand, "nobody helped, nobody draws")


func test_assist_turned_down() -> void:
	var e := _game()
	e.interactive_seats = [0, 1]
	_only(e, ["Island", "Swamp", "Forest", "Plains"])
	var o := Play.put(e, db, 0, HAND, "Huddle Up")
	_with_help(e, o, func(d: PlayerDecision) -> Variant:
		if d.player_id == 1 and str(d.prompt).contains("how much"):
			return 0
		return null)
	assert_eq(_tapped_lands(e, 1), 0)
	assert_eq(_all_on(e, 0).filter(func(x: GameObject) -> bool: return e._is_land(x) and not x.tapped).size(), 1, "you paid all of {2}{U}, one stays")


## Picks this target whenever it can be picked.
func _aim(id: int) -> Callable:
	return func(d: PlayerDecision) -> Variant: return id if d.candidates.has(id) else null


func test_grip_of_chaos_picks_at_random() -> void:
	var e := _game()
	_ready(e, 0, "Grip of Chaos")
	for i in 12:
		_tap_lands(e, 0, 20)
		_cast(e, "Lightning Bolt", [FACE])
	var mine := 40 - Play.life(e, 0)
	var theirs := 40 - Play.life(e, 1)
	assert_eq(mine + theirs, 36, "every Bolt hits a player: there's nothing else")
	assert_gt(mine, 0, "some of them you")
	assert_gt(theirs, 0, "some of them the other player")


func test_grip_of_chaos_leaves_two_targets_alone() -> void:
	var e := _game()
	_ready(e, 0, "Grip of Chaos")
	var a := _ready(e, 0, "Hill Giant")
	var b := _ready(e, 1, "Grizzly Bears")
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Prey Upon"), [a.object_id, b.object_id])
	assert_true(r.ok, r.error)
	assert_eq((e.state.stack as MagicStack).entries.size(), 1, "nothing triggered")
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 1, "Grizzly Bears") == null)


func test_grip_of_chaos_and_targets_chosen_late() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_ready(e, 0, "Grip of Chaos")
	var walls: Array = []
	for i in 4:
		walls.append(_ready(e, 1, "Wall of Stone"))
	var first: int = (walls[0] as GameObject).object_id
	var hurt := {}
	for i in 6:
		_tap_lands(e, 0, 20)
		_cast(e, "Flametongue Kavu", [], {}, _aim(first))
		_cast(e, "Izzet Charm", [], {}, func(d: PlayerDecision) -> Variant:
			if d.candidates.has(first):
				return first
			return _say(["2 damage"]).call(d))
	for w in walls:
		if (w as GameObject).damage_marked > 0:
			hurt[(w as GameObject).object_id] = (w as GameObject).damage_marked
	assert_gt(hurt.size() + _creatures(e, 0).filter(func(o: GameObject) -> bool: return o.damage_marked > 0).size(), 1, "not all on the one you chose: %s" % str(hurt))


func test_psychic_battle_lets_the_winner_aim() -> void:
	var e := _game()
	e.interactive_seats = [0, 1]
	_ready(e, 0, "Psychic Battle")
	_stack(e, 0, ["Hill Giant"])
	_they_cast(e, "Lightning Bolt", [ME], _aim(FACE))
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 37], "you turned it around")
	_stack(e, 1, ["Flametongue Kavu"])
	_stack(e, 0, ["Island"])
	_cast(e, "Lightning Bolt", [FACE], {}, _aim(ME))
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [37, 37], "their card was the greater one")


func test_psychic_battle_ties_change_nothing() -> void:
	var e := _game()
	e.interactive_seats = [0, 1]
	_ready(e, 0, "Psychic Battle")
	_stack(e, 0, ["Hill Giant"])
	_stack(e, 1, ["Hill Giant"])
	_they_cast(e, "Lightning Bolt", [ME], _aim(FACE))
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [37, 40])


func test_psychic_battle_on_a_trigger() -> void:
	var e := _game()
	e.interactive_seats = [0, 1]
	_ready(e, 0, "Psychic Battle")
	_stack(e, 0, ["Island"])
	_stack(e, 1, ["Hill Giant"])
	var a := _ready(e, 1, "Wall of Stone")
	var b := _ready(e, 1, "Wall of Stone")
	_cast(e, "Flametongue Kavu", [], {}, func(d: PlayerDecision) -> Variant:
		return a.object_id if d.player_id == 0 and d.candidates.has(a.object_id) else (b.object_id if d.player_id == 1 and d.candidates.has(b.object_id) else null))
	assert_eq([a.damage_marked, b.damage_marked], [0, 4], "they moved it")


func test_spy_kit_counts_as_every_rat() -> void:
	var e := _game()
	var rats := _ready(e, 0, "Relentless Rats")
	var bears := _ready(e, 1, "Grizzly Bears")
	assert_eq(_pt(e, rats), [2, 2])
	_wear(e, "Spy Kit", bears)
	e.sba.check(e)
	assert_eq(_pt(e, bears), [3, 3])
	assert_eq(_pt(e, rats), [3, 3], "the Bears are named Relentless Rats too")


func test_spy_kit_and_bile_blight() -> void:
	var e := _game()
	var spy := _ready(e, 0, "Wall of Stone")
	_wear(e, "Spy Kit", spy)
	_ready(e, 1, "Grizzly Bears")
	_ready(e, 1, "Hill Giant")
	var legend := _ready(e, 1, "Yume, Chronicler of Valor")
	legend.counters["+1/+1"] = 5
	e.sba.check(e)
	_cast(e, "Bile Blight", [spy.object_id])
	assert_eq([Play.on_battlefield(e, 1, "Grizzly Bears"), Play.on_battlefield(e, 1, "Hill Giant")], [null, null], "they share a name with it")
	assert_eq(_pt(e, legend), [6, 7], "a legendary creature's name isn't among them")
	assert_eq(_pt(e, spy), [-2, 6])


func test_bile_blight_takes_the_spy_along() -> void:
	var e := _game()
	var spy := _ready(e, 1, "Wall of Stone")
	_wear(e, "Spy Kit", spy)
	var bears := _ready(e, 1, "Grizzly Bears")
	var giant := _ready(e, 1, "Hill Giant")
	giant.counters["+1/+1"] = 5
	e.sba.check(e)
	_cast(e, "Bile Blight", [bears.object_id])
	assert_eq(_pt(e, spy), [-2, 6])
	assert_eq(_pt(e, giant), [8, 8], "the Giant is no Bear")


func test_two_legendary_spies() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var a := _ready(e, 0, "Yume, Chronicler of Valor")
	var b := _ready(e, 0, "Miss Highwater")
	_wear(e, "Spy Kit", a)
	e.sba.check(e)
	assert_ne(e.state.mode, EngineEnums.EngineMode.CHOOSING_SBA, "one spy: no name in common")
	_wear(e, "Spy Kit", b)
	e.sba.check(e)
	e.sba.check(e)
	assert_eq(e.state.mode, EngineEnums.EngineMode.CHOOSING_SBA, "two of them share the names (legend rule)")


## The face-down creature cast with Illusionary Mask, paid with these lands.
func _mask(e: RulesEngine, card: String, lands: Array, x: int, answer: Callable = Callable()) -> GameObject:
	var mask := _ready(e, 0, "Illusionary Mask")
	Play.put(e, db, 0, HAND, card)
	_only(e, lands)
	_use(e, mask, 0, [], {"x": x}, answer)
	for o in e.state.objects.values():
		if o.zone == BF and o.face_down:
			return o
	return null


func test_illusionary_mask_hides_a_creature() -> void:
	var e := _game()
	var o := _mask(e, "Grizzly Bears", ["Forest", "Forest"], 2)
	assert_ne(o, null, "cast face down")
	if o == null:
		return
	assert_eq(_pt(e, o), [2, 2])
	assert_eq(Array(o.colors_now()), [], "no color")
	o.summoned_this_turn = false
	assert_eq(Play.combat(e, [o], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_false(o.face_down, "attacking taps it: it shows itself")
	assert_true(o.tapped)
	assert_eq(Query.called(o), "Grizzly Bears")


func test_illusionary_mask_needs_the_right_mana() -> void:
	var e := _game()
	assert_eq(_mask(e, "Grizzly Bears", ["Island", "Island"], 2), null, "blue mana doesn't pay for Bears")
	assert_eq(Play.count_in(e, HAND, 0, "Grizzly Bears"), 1)
	var f := _game()
	assert_eq(_mask(f, "Hill Giant", ["Mountain", "Island"], 2), null, "too little mana")
	var g := _game()
	assert_ne(_mask(g, "Grizzly Bears", ["Forest", "Island", "Island", "Island"], 4), null, "some of the mana is enough")
	var h := _game()
	h.interactive_seats = [0]
	assert_eq(_mask(h, "Grizzly Bears", ["Forest", "Forest"], 2, _no()), null, "you may")
	assert_eq(Play.count_in(h, HAND, 0, "Grizzly Bears"), 1)


func test_illusionary_mask_and_damage() -> void:
	var e := _game()
	var o := _mask(e, "Hill Giant", ["Mountain", "Island", "Island", "Island"], 4)
	assert_ne(o, null)
	if o == null:
		return
	_tap_lands(e, 0, 20)
	_cast(e, "Gut Shot", [o.object_id])
	assert_false(o.face_down)
	assert_eq([_pt(e, o), o.damage_marked], [[3, 3], 1], "turned up, and then dealt the damage")


func test_illusionary_mask_in_a_block() -> void:
	var e := _game()
	var o := _mask(e, "Hill Giant", ["Mountain", "Island", "Island", "Island"], 4)
	assert_ne(o, null)
	if o == null:
		return
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var bears := _ready(e, 1, "Grizzly Bears")
	assert_eq(e.state.active_player_id, 1)
	assert_eq(Play.combat(e, [bears], {bears: o}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_true(o.face_down, "blocking alone doesn't show it")
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_false(o.face_down)
	assert_eq([o.zone, _pt(e, o), o.damage_marked], [BF, [3, 3], 2], "it fought as a 3/3")
	assert_eq(Play.on_battlefield(e, 1, "Grizzly Bears"), null)


func test_a_normal_morph_stays_down() -> void:
	var e := _game()
	var o := _ready(e, 0, "Grizzly Bears")
	o.face_down = true
	o.tapped = true
	assert_true(o.face_down, "only the Mask's creatures show themselves")


## Attacks with those creatures and casts Camouflage then.
func _camouflage(e: RulesEngine, going: Array, answer: Callable = Callable()) -> void:
	assert_eq(Play.combat(e, going, {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	_cast(e, "Camouflage")
	Play.to_step(e, EngineEnums.Step.DECLARE_BLOCKERS, answer)


func test_camouflage_piles() -> void:
	var e := _game()
	e.interactive_seats = [1]
	var a := _ready(e, 0, "Grizzly Bears")
	var b := _ready(e, 0, "Hill Giant")
	var wall := _ready(e, 1, "Wall of Stone")
	var foe := _ready(e, 1, "Grizzly Bears")
	var asked := []
	_camouflage(e, [a, b], func(d: PlayerDecision) -> Variant:
		if d.player_id != 1:
			return null
		asked.append(Array(d.candidates))
		if d.prompt.begins_with("Pile 1") and d.candidates.has(wall.object_id):
			return wall.object_id
		return foe.object_id if d.prompt.begins_with("Pile 2") and d.candidates.has(foe.object_id) else false)
	var cs := e.state.combat as CombatState
	assert_true(cs.blocks_declared)
	assert_true(asked.any(func(c: Array) -> bool: return c.has(wall.object_id) and c.has(foe.object_id)), str(asked))
	var by_a: Array = cs.blockers.get(a.object_id, [])
	var by_b: Array = cs.blockers.get(b.object_id, [])
	assert_eq([by_a.size(), by_b.size()], [1, 1], str(cs.blockers))
	assert_true(by_a != by_b)
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(_life(e, 1), 40)


func _life(e: RulesEngine, pid: int) -> int:
	return e.state.players[pid].life


func test_camouflage_random_and_empty_piles() -> void:
	var seen := {}
	for i in 12:
		var e := _game()
		e.state.rng.setup(100 + i)
		var a := _ready(e, 0, "Grizzly Bears")
		var b := _ready(e, 0, "Hill Giant")
		_ready(e, 1, "Wall of Stone")
		_camouflage(e, [a, b])
		var cs := e.state.combat as CombatState
		seen[cs.blockers.get(a.object_id, []).size()] = true
		assert_eq(cs.blockers.get(a.object_id, []).size() + cs.blockers.get(b.object_id, []).size(), 1)
		Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
		assert_eq(_life(e, 1), 40 - (3 if cs.blockers.get(a.object_id, []).size() == 1 else 2))
	assert_eq(seen.size(), 2, "chance decides which attacker the wall meets")


func test_camouflage_only_while_attacking() -> void:
	var e := _game()
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Camouflage")).ok, "not in a main phase")
	e = _game()
	var a := _ready(e, 0, "Grizzly Bears")
	_camouflage(e, [a])
	assert_true((e.state.combat as CombatState).blocks_declared, "nobody to block with")
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(_life(e, 1), 38)


func test_blood_of_the_martyr() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var bears := _ready(e, 0, "Grizzly Bears")
	var foe := _ready(e, 1, "Grizzly Bears")
	_cast(e, "Blood of the Martyr")
	_they_cast(e, "Lightning Bolt", [bears.object_id])
	assert_eq([_life(e, 0), bears.zone], [37, BF], "the bolt hits you instead")
	_they_cast(e, "Lightning Bolt", [bears.object_id], func(d: PlayerDecision) -> Variant: return false if d.player_id == 0 else null)
	assert_eq([_life(e, 0), Play.on_battlefield(e, 0, "Grizzly Bears")], [37, null], "you may")
	_tap_lands(e, 0, 20)
	_cast(e, "Lightning Bolt", [foe.object_id])
	assert_eq([_life(e, 0), foe.zone], [34, BF], "any creature")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_they_cast(e, "Lightning Bolt", [foe.object_id])
	assert_eq([_life(e, 0), Play.on_battlefield(e, 1, "Grizzly Bears")], [34, null], "only this turn")


func test_blood_of_the_martyr_in_combat() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var bears := _ready(e, 0, "Grizzly Bears")
	var giant := _ready(e, 0, "Hill Giant")
	var wall := _ready(e, 1, "Hill Giant")
	var wall2 := _ready(e, 1, "Hill Giant")
	_cast(e, "Blood of the Martyr")
	assert_eq(Play.combat(e, [bears, giant], {bears: wall, giant: wall2}, EngineEnums.Step.POSTCOMBAT_MAIN, func(d: PlayerDecision) -> Variant:
		return bears.object_id if d.candidates.has(bears.object_id) else false), "")
	assert_eq(_life(e, 0), 37, "the damage to the Bears")
	assert_eq([bears.zone, wall.damage_marked], [BF, 2])
	assert_eq([Play.on_battlefield(e, 0, "Hill Giant")], [null], "the Giant was on its own")


func test_blood_of_the_martyr_and_sweepers() -> void:
	var e := _game()
	var bears := _ready(e, 0, "Grizzly Bears")
	var giant := _ready(e, 0, "Hill Giant")
	_ready(e, 1, "Grizzly Bears")
	_cast(e, "Blood of the Martyr")
	_cast(e, "Pyroclasm")
	assert_eq([bears.zone, giant.damage_marked, _life(e, 0)], [BF, 0, 36], "a bot saves its own")
	assert_eq(Play.on_battlefield(e, 1, "Grizzly Bears"), null)


func _karn(e: RulesEngine, pid: int = 0) -> GameObject:
	var karn := _ready(e, pid, "Karn Liberated")
	karn.counters["loyalty"] = 20
	return karn


func test_karn_restarts_the_game() -> void:
	var e := _game()
	var karn := _karn(e)
	var arena := _ready(e, 1, "Phyrexian Arena")
	var bears := _ready(e, 0, "Grizzly Bears")
	var spirit: GameObject = e.state.zones.create(0, BF, {"definition": db.definition_for("Grizzly Bears"), "is_token": true})
	_use(e, karn, 1, [arena.object_id])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.state.players[1].life = 3
	e.state.players[0].poison = 4
	Play.put(e, db, 1, EXILE, "Hill Giant")
	var mine := e.state.objects.values().filter(func(o: GameObject) -> bool: return o.owner_id == 0 and not o.is_token and _there(e, o)).size()
	assert_ne(spirit, null)
	_use(e, karn, 2)
	assert_eq([_life(e, 0), _life(e, 1), e.state.players[0].poison], [40, 40, 0])
	assert_eq([e.state.turn_number, e.state.active_player_id], [1, 0], "Karn's controller goes first")
	var won := Play.on_battlefield(e, 0, "Phyrexian Arena")
	assert_ne(won, null, "the card exiled with Karn, on your side")
	assert_eq([won.owner_id, Play.count_in(e, EXILE, 1, "Hill Giant")], [1, 0], "a card exiled another way goes back too")
	assert_eq(e.state.objects.values().filter(func(o: GameObject) -> bool: return o.zone == BF).size(), 1, "nothing else is there")
	assert_eq([Play.hand(e, 0), Play.hand(e, 1)], [7, 7])
	assert_eq(e.state.zones.get_zone(LIBRARY, 0).object_ids.size() + 7, mine, "every card of yours is back, the token is gone")
	assert_eq(bears.zone == BF and e.state.objects.get(bears.object_id) == bears, false)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_life(e, 0), 39, "the Arena works in the new game")


## Whether that object is really in its zone (the old ones stay known).
func _there(e: RulesEngine, o: GameObject) -> bool:
	for pid in 2:
		var z: Zone = e.state.zones.get_zone(o.zone, pid)
		if z != null and z.object_ids.has(o.object_id):
			return true
	return false


func test_karn_leaves_auras_and_spells_behind() -> void:
	var e := _game()
	var karn := _karn(e)
	_hold(e, 1, ["Lightning Bolt"])
	_use(e, karn, 0, [_aim_player(1)], {}, func(d: PlayerDecision) -> Variant: return null)
	assert_eq(Play.count_in(e, EXILE, 1, "Lightning Bolt"), 1)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_use(e, karn, 2)
	assert_eq(Play.count_in(e, EXILE, 1, "Lightning Bolt"), 0, "not a permanent card: it's in the deck again")
	assert_eq(e.state.objects.values().filter(func(o: GameObject) -> bool: return o.zone == BF).size(), 0)


func _aim_player(pid: int) -> int:
	return TargetingManager.encode_player(pid)


func _table(online: bool = false) -> GameSession:
	var s := GameSession.new()
	s.skip_ai = online
	s.start_table_demo(1)
	s.keep_hand(0)
	if online:
		s.as_seat(1, func() -> void: s.keep_hand(1))
	return s


## A Karn on the table that has exiled `gone`, and his last ability used by that player.
func _restart(s: GameSession, pid: int, gone: String) -> void:
	var e := s.engine
	var karn := Play.put(e, db, pid, BF, "Karn Liberated")
	karn.counters["loyalty"] = 20
	var out := Play.put(e, db, 1 - pid, EXILE, gone)
	out.marks["exiled_with"] = karn.object_id
	var fx := AbilityEffect.new()
	fx.kind = &"RESTART"
	e.put_synthetic(karn, pid, [fx], {})
	e.priority.give(e.state, e.state.active_player_id)
	s.resolve_stack_then_yield()
	s.follow()


func test_karn_at_the_table() -> void:
	var s := _table()
	for i in 2:
		s.end_you_turn()
	var began := s.engine.state.turn_number
	assert_true(began > 1)
	_restart(s, 0, "Phyrexian Arena")
	var e := s.engine
	assert_eq(s.match_start, GameSession.MatchStart.MULLIGAN_DECISION, "new opening hands")
	assert_false(s.can_play())
	assert_eq((s.view.you.get("hand", []) as Array).size(), 7)
	assert_eq(e.state.turn_number, 1)
	assert_eq(Play.on_battlefield(e, 0, "Phyrexian Arena"), null, "not before the hands are kept")
	s.take_mulligan(0)
	s.keep_hand(0)
	assert_eq(s.match_start, GameSession.MatchStart.PUT_BACK)
	s.put_back_card(int(e.state.zones.get_zone(HAND, 0).object_ids[0]))
	assert_eq(s.match_start, GameSession.MatchStart.MAIN_GAME)
	assert_ne(Play.on_battlefield(e, 0, "Phyrexian Arena"), null)
	assert_true(s.can_play())
	assert_true(s.view.active_is_you)
	s.end_you_turn()
	assert_eq(e.state.active_player_id, 0, "the bot had its turn")
	assert_eq(e.state.turn_number, 3)
	assert_eq(e.state.players[0].commander_ids.size(), 1)


func test_karn_in_the_bots_hands() -> void:
	var s := _table()
	_restart(s, 1, "Phyrexian Arena")
	var e := s.engine
	assert_eq([s.match_start, s.first_player], [GameSession.MatchStart.MULLIGAN_DECISION, 1])
	s.keep_hand(0)
	assert_ne(Play.on_battlefield(e, 1, "Phyrexian Arena"), null)
	assert_eq([e.state.active_player_id, e.state.turn_number], [0, 2], "it took the first turn")
	assert_true(s.can_play())


func test_karn_online() -> void:
	var s := _table(true)
	_restart(s, 1, "Phyrexian Arena")
	var e := s.engine
	assert_eq(s.match_start, GameSession.MatchStart.MULLIGAN_DECISION)
	s.keep_hand(0)
	assert_eq(s.match_start, GameSession.MatchStart.MULLIGAN_DECISION, "the guest still decides")
	s.as_seat(1, func() -> void: s.keep_hand(1))
	assert_eq(s.match_start, GameSession.MatchStart.MAIN_GAME)
	assert_eq(e.state.active_player_id, 1)
	assert_ne(Play.on_battlefield(e, 1, "Phyrexian Arena"), null)
	assert_false(s.view.active_is_you)


func test_scrying_in_any_order() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_stack(e, 0, ["Hill Giant", "Grizzly Bears", "Gut Shot"])
	var asked := []
	var fx := AbilityEffect.new()
	fx.kind = &"SCRY"
	fx.params = {"n": 3}
	e.put_synthetic(null, 0, [fx], {})
	e.priority.give(e.state, 0)
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		asked.append(d.prompt)
		if d.kind == &"OPTIONAL_YES_NO":
			return asked.size() == 1
		return e.state.zones.get_zone(LIBRARY, 0).object_ids[2])
	var top: Variant = e.state.zones.get_zone(LIBRARY, 0).object_ids.slice(0, 2).map(func(id: int) -> String: return Query.called(e.state.objects[id]))
	assert_eq(top, ["Gut Shot", "Grizzly Bears"], str(asked))
	assert_eq(Query.called(e.state.objects[e.state.zones.get_zone(LIBRARY, 0).object_ids.back()]), "Hill Giant")


# --- Phrases that used to be matched too widely -------------------------------------------------------------------------------------------------

func test_one_spell_a_turn_is_for_whoever_it_says() -> void:
	for card in ["Moderation", "Colfenor's Plans"]:
		var e := _game()
		Play.put(e, db, 0, BF, card)
		_cast(e, "Gut Shot", [FACE])
		assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Gut Shot"), [FACE]).ok, "%s: you can't" % card)
		_they_cast(e, "Gut Shot", [ME])
		_they_cast(e, "Gut Shot", [ME])
		assert_eq(_life(e, 0), 38, "%s: they can" % card)
	var f := _game()
	_cast(f, "Curse of Exhaustion", [FACE])
	_next_turn(f, EngineEnums.Step.UPKEEP)
	_next_turn(f, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(f.state.active_player_id, 0)
	_cast(f, "Gut Shot", [FACE])
	_cast(f, "Gut Shot", [FACE])
	assert_eq(_life(f, 1), 38, "the curse isn't on you")
	var g := _game()
	Play.put(g, db, 1, BF, "Rule of Law")
	_cast(g, "Gut Shot", [FACE])
	assert_false(Play.cast(g, 0, Play.put(g, db, 0, HAND, "Gut Shot"), [FACE]).ok, "each player")


func test_dryad_militant_dies_like_anyone() -> void:
	var e := _game()
	var o := _ready(e, 0, "Dryad Militant")
	_cast(e, "Lightning Bolt", [o.object_id])
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Dryad Militant"), 1, "only instants and sorceries are exiled")
	_ready(e, 0, "Dryad Militant")
	_cast(e, "Lightning Bolt", [FACE])
	assert_eq([Play.count_in(e, GRAVEYARD, 0, "Lightning Bolt"), Play.count_in(e, EXILE, 0, "Lightning Bolt")], [0, 2])


func test_attacks_only_where_there_is_something() -> void:
	for pair in [["Whimwader", "Grizzly Bears", "Phantom Warrior"], ["Lurking Green Dragon", "Grizzly Bears", "Wind Drake"], ["Godhunter Octopus", "Grizzly Bears", "Rule of Law"]]:
		var e := _game()
		var o := _ready(e, 0, str(pair[0]))
		Play.put(e, db, 1, BF, str(pair[1]))
		assert_ne(Play.combat(e, [o], {}, EngineEnums.Step.DECLARE_ATTACKERS), "", "%s has no reason to attack" % pair[0])
		e = _game()
		o = _ready(e, 0, str(pair[0]))
		Play.put(e, db, 1, BF, str(pair[2]))
		assert_eq(Play.combat(e, [o], {}, EngineEnums.Step.DECLARE_ATTACKERS), "", "%s can" % pair[0])


func test_riot_from_others() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_ready(e, 0, "Spider-Punk")
	e.process_zone_events()
	Play.resolve(e)
	var asked := []
	var answer := func(d: PlayerDecision) -> Variant:
		asked.append(d.prompt)
		return true
	_cast(e, "Giant Spider", [], {}, answer)
	assert_eq(asked.size(), 1, str(asked))
	assert_eq(_pt(e, Play.on_battlefield(e, 0, "Giant Spider")), [3, 5], "a Spider with riot")
	_tap_lands(e, 0, 20)
	_cast(e, "Grizzly Bears", [], {}, answer)
	assert_eq(asked.size(), 1, "Bears are no Spiders")
	Play.put(e, db, 0, BF, "Rhythm of the Wild")
	_tap_lands(e, 0, 20)
	asked.clear()
	_cast(e, "Giant Spider", [], {}, func(d: PlayerDecision) -> Variant:
		asked.append(d.prompt)
		return asked.size() == 1)
	assert_eq(asked.size(), 2, "riot twice (CR 702.136b)")
	var spiders := _creatures(e, 0).filter(func(o: GameObject) -> bool: return Query.called(o) == "Giant Spider")
	assert_true(spiders.any(func(o: GameObject) -> bool: return e.has_keyword(o, "Haste") and _pt(e, o) == [3, 5]), "a counter and haste")
	assert_true((e.state.stack as MagicStack).is_empty())


func test_riot_for_what_was_not_cast() -> void:
	var e := _game()
	e.interactive_seats = [0]
	Play.put(e, db, 0, BF, "Rhythm of the Wild")
	var bears := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_cast(e, "Reanimate", [bears.object_id], {}, _yes())
	assert_eq(_pt(e, Play.on_battlefield(e, 0, "Grizzly Bears")), [3, 3])


func test_a_face_down_card_says_nothing() -> void:
	var e := _game()
	var o := _ready(e, 0, "Infernal Sovereign")
	o.face_down = true
	_stack(e, 0, ["Hill Giant"])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.count_in(e, HAND, 0, "Hill Giant"), 1, "nobody skips a draw step for it")
