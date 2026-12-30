@tool
extends McpTestSuite
## The rules of IbisWords and IbisEffects on real cards, second part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Saw in Half", "Mindblaze", "Deliver Unto Evil", "Coin of Fate", "Wake to Slaughter", "Aminatou's Augury", "Archmage's Newt", "Illusionist's Gambit",
	"Desperate Gambit", "Whippoorwill", "Phantasmal Mount", "Stolen Uniform", "Triton Tactics", "Chains of Mephistopheles", "Scion of Halaster", "Soul Echo",
	"Vanish into Memory", "Gideon, Champion of Justice", "Acidic Dagger", "Judgment of Alexander", "Damping Engine", "Frankenstein's Monster", "Dominion Saboteur"]
const BODIES := [
	"Darksteel Myr", "Craw Wurm", "Grizzly Bears", "Shock", "Hill Giant", "Serra Angel", "Nicol Bolas, Planeswalker", "Island", "Plains", "Divination", "Rod of Ruin",
	"Glorious Anthem", "Forest", "Fog Bank", "Holy Day", "Bonesplitter", "Isamaru, Hound of Konda", "Lightning Bolt", "Shivan Dragon", "Jace Beleren", "Mountain", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_ibis_more"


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


func test_saw_in_half() -> void:
	for sturdy in [false, true]:
		var e := _game()
		var wurm := Play.put(e, db, 0, BF, "Darksteel Myr" if sturdy else "Craw Wurm")
		_quiet(e)
		_cast(e, "Saw in Half", [wurm.object_id])
		if sturdy:
			assert_eq([Play.tokens(e, 0), _have(e, 0, ["Darksteel Myr"])], [0, [1]])
			continue
		assert_eq([Play.tokens(e, 0), _in(e, GRAVEYARD, 0, ["Craw Wurm"]), _pt(e, _token_of(e, 0))], [2, [1], [3, 2]])


func test_mindblaze() -> void:
	var e := _game("Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Mindblaze", [FACE], {}, func(d: PlayerDecision) -> Variant:
		if d.prompt.begins_with("Choose a card name"):
			return "Grizzly Bears"
		return _library(e, 1))
	assert_eq(Play.life(e, 1), 32)


func _library(e: RulesEngine, pid: int) -> int:
	return e.state.zones.get_zone(LIBRARY, pid).object_ids.size()


func test_deliver_unto_evil() -> void:
	for bolas in [false, true]:
		var e := _game()
		var ids: Array = ["Shock", "Craw Wurm", "Hill Giant", "Serra Angel"].map(func(n: String) -> int: return Play.put(e, db, 0, GRAVEYARD, n).object_id)
		if bolas:
			_level(e, "Nicol Bolas, Planeswalker")
		_quiet(e)
		_cast(e, "Deliver Unto Evil", ids)
		assert_eq([Play.hand(e, 0), _in(e, EXILE, 0, ["Deliver Unto Evil"])], [4 if bolas else 2, [1]])


func test_coin_of_fate() -> void:
	var e := _game()
	var coin := Play.put(e, db, 0, BF, "Coin of Fate")
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	_use(e, coin, 0)
	assert_eq([_creatures(e, 0).size(), _exiled(e, 0).size(), e.state.monarch_id, _have(e, 0, ["Coin of Fate"])], [1, 0, 0, [0]])
	assert_true((_creatures(e, 0)[0] as GameObject).tapped, "tapped")


func test_wake_to_slaughter() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	var bears := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Wake to Slaughter", [wurm.object_id, bears.object_id])
	assert_eq([Play.hand(e, 0), _creatures(e, 0).size()], [1, 1])
	assert_true(e.has_keyword(_creatures(e, 0)[0], "Haste"), "haste")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_creatures(e, 0).size(), _exiled(e, 0).size()], [0, 1])


func test_wake_to_slaughter_one() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	_cast(e, "Wake to Slaughter", [wurm.object_id])
	assert_eq([_in(e, HAND, 0, ["Craw Wurm"]), _creatures(e, 0).size()], [[1], 0], "the only one is the one they choose")


func test_aminatous_augury() -> void:
	var e := _game()
	_quiet(e)
	Play.lands(e, db, 0, "Island", 4)
	_stack(e, 0, ["Plains", "Craw Wurm", "Serra Angel", "Shock", "Divination", "Rod of Ruin", "Glorious Anthem", "Forest"])
	_cast(e, "Aminatou's Augury")
	for l in _all_on(e, 0):
		(l as GameObject).tapped = false
	assert_eq(_lands_of(e, 0), 25)
	var cast := func(n: String, targets: Array = []) -> bool:
		var all := _all_of(e, EXILE, 0, n)
		if all.is_empty():
			return false
		var r := Play.cast(e, 0, all[0], targets, {"mode": "own_cast", "own_idx": "now:1"})
		if r.ok:
			Play.resolve(e)
		return r.ok
	assert_eq([cast.call("Craw Wurm"), cast.call("Serra Angel"), cast.call("Divination"), cast.call("Rod of Ruin"), cast.call("Glorious Anthem"), cast.call("Shock", [FACE])],
		[true, false, true, true, true, true], "one of each kind")
	assert_eq([_tapped(e), Play.life(e, 1)], [0, 38])


func test_commanders_strike_archmages_newt() -> void:
	var e := _game()
	var newt := Play.put(e, db, 0, BF, "Archmage's Newt")
	var shock := Play.put(e, db, 0, GRAVEYARD, "Shock")
	_quiet(e)
	_hits(e, newt, _say(["Shock"]))
	var r := Play.cast(e, 0, shock, [FACE], {"mode": "flashback"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), _in(e, EXILE, 0, ["Shock"])], [36, [1]])


func test_illusionists_gambit() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	_meanwhile(e, "Illusionist's Gambit")
	assert_eq([giant.tapped, (e.state.combat as CombatState).attacker_ids.size() if e.state.combat != null else 0], [false, 0])
	Play.to_step(e, EngineEnums.Step.END)
	assert_eq(Play.life(e, 0), 40)


func test_desperate_gambit() -> void:
	var seen := {}
	for i in 12:
		var e := _game()
		var giant := Play.put(e, db, 0, BF, "Hill Giant")
		_quiet(e)
		e.state.rng.setup(i * 977 + 3)
		e.interactive_seats = [0]
		_cast(e, "Desperate Gambit", [], {}, _take(["Hill Giant"]))
		_hits(e, giant)
		seen[Play.life(e, 1)] = true
		if seen.size() == 2:
			break
	var got := seen.keys()
	got.sort()
	assert_eq(got, [34, 40], "doubled or prevented")


func test_whippoorwill() -> void:
	var e := _game()
	var bird := Play.put(e, db, 0, BF, "Whippoorwill")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Fog Bank")
	_quiet(e)
	_use(e, bird, 0, [bears.object_id])
	_they_cast(e, "Holy Day")
	e.state.prevention.append({"to": "OBJECT", "object_id": bears.object_id, "n": -1, "once": false, "source_id": 0, "combat_only": false})
	e.priority.give(e.state, 0)
	_cast(e, "Shock", [bears.object_id])
	assert_eq([_have(e, 1, ["Grizzly Bears"]), _in(e, EXILE, 1, ["Grizzly Bears"])], [[0], [1]])


func test_phantasmal_mount() -> void:
	for first in ["mount", "bears"]:
		var e := _game()
		var mount := Play.put(e, db, 0, BF, "Phantasmal Mount")
		var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
		_quiet(e)
		_use(e, mount, 0, [bears.object_id])
		assert_eq([_pt(e, bears), e.has_keyword(bears, "Flying")], [[3, 3], true])
		_dies(e, mount if first == "mount" else bears)
		assert_eq(_have(e, 0, ["Phantasmal Mount", "Grizzly Bears"]), [0, 0], first)


func test_stolen_uniform() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var axe := Play.put(e, db, 1, BF, "Bonesplitter")
	_quiet(e)
	_cast(e, "Stolen Uniform", [bears.object_id, axe.object_id])
	assert_eq([axe.controller_id, axe.attached_to == bears.object_id, _pt(e, bears)], [0, true, [4, 2]])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq([axe.controller_id, axe.attached_to], [1, 0])


func test_triton_tactics() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [giant], {giant: bears}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	_meanwhile(e, "Triton Tactics", [bears.object_id])
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([giant.tapped, _pt(e, bears)], [true, [2, 5]])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(giant.tapped, "it stays tapped once")


func test_chains_of_mephistopheles() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Chains of Mephistopheles")
	Play.put(e, db, 0, HAND, "Shock")
	_quiet(e)
	_cast(e, "Divination")
	assert_eq([Play.hand(e, 0), e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size()], [1, 3], "each draw: discard, then draw")
	e.discard_card(0, (e.state.zones.get_zone(HAND, 0).object_ids[0]))
	var before := _library(e, 0)
	_cast(e, "Divination")
	assert_eq([Play.hand(e, 0), before - _library(e, 0), e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size()], [0, 2, 7], "nothing to discard: two milled")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.hand(e, 1), 1, "the first draw of a draw step is safe")


func test_scion_of_halaster() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Scion of Halaster")
	var chief := Play.put(e, db, 0, BF, "Isamaru, Hound of Konda")
	chief.is_commander = true
	_quiet(e)
	_stack(e, 0, ["Shock", "Craw Wurm", "Forest"])
	e.interactive_seats = [0]
	_cast(e, "Divination", [], {}, _say(["Shock"]))
	assert_eq([_in(e, GRAVEYARD, 0, ["Shock"]), _in(e, HAND, 0, ["Craw Wurm", "Forest"])], [[1], [1, 1]])


func test_soul_echo() -> void:
	for says in [true, false]:
		var e := _game()
		_quiet(e)
		_cast(e, "Soul Echo", [], {"x": 4})
		var echo := Play.on_battlefield(e, 0, "Soul Echo")
		assert_eq(int(echo.counters.get("echo", 0)), 4)
		e.interactive_seats = [0, 1]
		_my_turn(e, EngineEnums.Step.DRAW, func(d: PlayerDecision) -> Variant: return says if d.kind == &"OPTIONAL_YES_NO" else null)
		_they_cast(e, "Lightning Bolt", [ME])
		assert_eq([Play.life(e, 0), int(echo.counters.get("echo", 0))], [40, 1] if says else [37, 4])
		_me(e).life = -2
		e.sba.check(e)
		assert_false(_me(e).lost, "no loss for being at 0")
		echo.counters.erase("echo")
		_my_turn(e, EngineEnums.Step.DRAW)
		assert_eq([_have(e, 0, ["Soul Echo"]), _me(e).lost], [[0], true])


func test_vanish_into_memory() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_cast(e, "Vanish into Memory", [wurm.object_id])
	assert_eq([Play.hand(e, 0), _in(e, EXILE, 1, ["Craw Wurm"])], [6, [1]])
	_my_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.hand(e, 0), _have(e, 1, ["Craw Wurm"])], [2, [1]])


func test_gideon_champion() -> void:
	var e := _game()
	var gideon := _level(e, "Gideon, Champion of Justice", 5)
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_use(e, gideon, 1)
	assert_eq([_pt(e, gideon), e.is_creature_now(gideon), e.has_keyword(gideon, "Indestructible")], [[5, 5], true, true])
	gideon.counters["loyalty"] = 3
	assert_eq(_pt(e, gideon), [5, 5], "set as the ability resolved")
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_use(e, gideon, 0, [FACE])
	assert_eq(int(gideon.counters["loyalty"]), 5, "one, and one more for their creature")
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	gideon.counters["loyalty"] = 16
	_use(e, gideon, 2)
	assert_eq([_all_on(e, 0).size(), _all_on(e, 1).size()], [1, 0], "all other permanents")


func test_acidic_dagger() -> void:
	var e := _game()
	var dagger := Play.put(e, db, 0, BF, "Acidic Dagger")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_use(e, dagger, 0, [bears.object_id])
	assert_eq(Play.combat(e, [bears], {bears: wurm}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	assert_eq([_have(e, 1, ["Craw Wurm"]), _have(e, 0, ["Grizzly Bears", "Acidic Dagger"])], [[0], [0, 0]])


func test_judgment_of_alexander() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var chief := Play.put(e, db, 0, BF, "Shivan Dragon")
	chief.is_commander = true
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [wurm], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	_meanwhile(e, "Judgment of Alexander")
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([Play.life(e, 0), _have(e, 1, ["Craw Wurm"])], [40, [0]])


func test_damping_engine() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Damping Engine")
	Play.lands(e, db, 0, "Forest", 3)
	_quiet(e)
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Grizzly Bears")).ok, "you control the most permanents")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [FACE]).ok, "an instant is fine")
	Play.resolve(e)
	var engine := Play.on_battlefield(e, 1, "Damping Engine")
	for i in 3:
		var ab := Play.ability(engine, &"ACTIVATED", i)
		if ab != null:
			var r := Play.activate(e, 0, engine, ab, [], {})
			assert_true(r.ok, r.error)
			Play.resolve(e)
			break
	assert_eq(_lands_of(e, 0) + _have(e, 1, ["Damping Engine"])[0], 23, "a permanent of yours paid for it")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Grizzly Bears")).ok, "ignored until end of turn")


func test_frankensteins_monster() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	_cast(e, "Frankenstein's Monster", [], {"x": 2})
	var it := Play.on_battlefield(e, 0, "Frankenstein's Monster")
	assert_true(it != null, "it stands")
	assert_eq([_exiled(e, 0).size(), _pt(e, it)[0] + _pt(e, it)[1]], [2, 5])
	_cast(e, "Frankenstein's Monster", [], {"x": 1})
	assert_eq([_have(e, 0, ["Frankenstein's Monster"]), _in(e, GRAVEYARD, 0, ["Frankenstein's Monster"])], [[1], [1]], "no creature card left to exile")


func test_dominion_saboteur() -> void:
	var e := _game()
	var walker := _level(e, "Jace Beleren", 5)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	bears.counters["+1/+1"] = 3
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Dominion Saboteur", [], {}, _take(["Grizzly Bears"]))
	var both := _all_of(e, BF, 0, "Grizzly Bears")
	assert_eq([both.size(), both.all(func(o: GameObject) -> bool: return _plus(o) == 3)], [2, true], str(walker.object_id > 0))
