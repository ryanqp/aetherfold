@tool
extends McpTestSuite
## The rules of IbisWords and IbisEffects on real cards, fourth part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"End-Blaze Epiphany", "Pirated Copy", "Mythos of Vadrok", "Heart of Bogardan", "Clavileño, First of the Blessed", "Vexing Arcanix", "Cait Sith, Fortune Teller",
	"Drana, the Last Bloodchief", "Argentum Masticore", "Amped Raptor", "Audacious Swap", "Dominaria's Judgment", "Duel for Dominance", "Crabomination",
	"Phelia, Exuberant Shepherd", "Ursine Monstrosity", "Amzu, Swarm's Hunger", "Echo Chamber", "The Gitrog, Ravenous Ride", "Heirloom Blade", "Hunted by The Family",
	"Shelob, Child of Ungoliant", "Oath of Lieges", "Springheart Nantuko", "Sensational Spider-Man", "Rohirrim Chargers", "An Unearthly Child", "Puca's Covenant",
	"Transforming Flourish", "Enlightened Confidant", "Flash Conscription", "Spectral Arcanist", "Nick Fury, Spymaster", "Corpse Appraiser", "Arni Metalbrow",
	"Monument to Perfection", "Fire Giant's Fury", "Calamity, Galloping Inferno", "Breeches, Brazen Plunderer", "Witness the Future"]
const BODIES := [
	"Hill Giant", "Grizzly Bears", "Craw Wurm", "Shock", "Forest", "Serra Angel", "Island", "Mountain", "Plains", "Vampire Interloper", "Bonesplitter", "Goblin Guide",
	"Goblin Piker", "Sarah Jane Smith", "Divination", "Snow-Covered Plains", "Snow-Covered Island", "Snow-Covered Swamp", "Snow-Covered Forest", "Phyrexian", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_ibis_last"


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


func test_end_blaze_epiphany() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_stack(e, 0, ["Grizzly Bears", "Craw Wurm", "Shock", "Forest"])
	_cast(e, "End-Blaze Epiphany", [giant.object_id], {"x": 4})
	assert_eq([_have(e, 1, ["Hill Giant"]), _exiled(e, 0).size()], [[0], 3], "three power, three cards")


func test_pirated_copy() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Pirated Copy")
	var both := _all_of(e, BF, 0, "Grizzly Bears")
	assert_eq([both.size(), both.filter(func(o: GameObject) -> bool: return e.layers.has_subtype(e.state, o, "Pirate")).size()], [2, 1])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var before := Play.hand(e, 0)
	_hits(e, bears)
	assert_eq(Play.hand(e, 0) - before, 1, "another creature with the same name")


func test_mythos_of_vadrok() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Serra Angel")
	wurm.counters["+1/+1"] = 3
	_quiet(e)
	_cast(e, "Mythos of Vadrok", [wurm.object_id])
	assert_eq(wurm.damage_marked, 5)
	var held := e.has_keyword(wurm, "Can't block") or not e._can_block(wurm.object_id, 1)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([held, e._legal_attacker_ids(1).has(wurm.object_id)], [bool(held), not held], "only with {W}{U} spent")


func test_mythos_of_vadrok_paid() -> void:
	var e := Play.new_game(db, "Island")
	e.cards = db
	for l in ["Mountain", "Mountain", "Plains", "Island"]:
		Play.lands(e, db, 0, l, 1)
	var wurm := Play.put(e, db, 1, BF, "Serra Angel")
	wurm.counters["+1/+1"] = 3
	_quiet(e)
	_cast(e, "Mythos of Vadrok", [wurm.object_id])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_false(e._legal_attacker_ids(1).has(wurm.object_id), "it can't attack")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(e._legal_attacker_ids(1).has(wurm.object_id), "until your next turn")


func test_heart_of_bogardan() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Heart of Bogardan")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.DRAW, _yes())
	assert_eq(int(Play.on_battlefield(e, 0, "Heart of Bogardan").counters.get("age", 0)), 1)
	e.interactive_seats = [0]
	_my_turn(e, EngineEnums.Step.DRAW, func(d: PlayerDecision) -> Variant:
		return false if d.kind == &"OPTIONAL_YES_NO" else (FACE if d.candidates.has(FACE) else null))
	assert_eq([_have(e, 0, ["Heart of Bogardan"]), Play.life(e, 1), giant.damage_marked], [[0], 38, 2], "twice two, minus two")


func test_clavileno() -> void:
	var e := _game()
	var vamp := Play.put(e, db, 0, BF, "Vampire Interloper")
	Play.put(e, db, 0, BF, "Clavileño, First of the Blessed")
	_quiet(e)
	_hits(e, vamp)
	assert_true(e.layers.has_subtype(e.state, vamp, "Demon") and e.layers.has_subtype(e.state, vamp, "Vampire"), "a Vampire Demon")
	_dies(e, vamp)
	var t := _token_of(e, 0)
	assert_true(t != null, "its Demon")
	assert_eq([Play.hand(e, 0), _pt(e, t), t.tapped, e.has_keyword(t, "Flying")], [1, [4, 3], true, true])


func test_vexing_arcanix() -> void:
	for right in [true, false]:
		var e := _game()
		var box := Play.put(e, db, 0, BF, "Vexing Arcanix")
		_quiet(e)
		_stack(e, 1, ["Craw Wurm"])
		e.interactive_seats = [1]
		_use(e, box, 0, [FACE], {}, func(_d: PlayerDecision) -> Variant: return "Craw Wurm" if right else "Forest")
		assert_eq([_in(e, HAND, 1, ["Craw Wurm"]), _in(e, GRAVEYARD, 1, ["Craw Wurm"]), Play.life(e, 1)], [[1], [0], 40] if right else [[0], [1], 38])


func test_cait_sith() -> void:
	var e := _game()
	var cait := Play.put(e, db, 0, BF, "Cait Sith, Fortune Teller")
	_quiet(e)
	_stack(e, 0, ["Craw Wurm"])
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT, func(d: PlayerDecision) -> Variant: return false if d.prompt.to_lower().contains("scry") else null)
	Play.resolve(e)
	assert_eq([_in(e, EXILE, 0, ["Craw Wurm"]), _pt(e, cait)], [[1], [9, 3]])


func test_drana() -> void:
	var e := _game()
	var drana := Play.put(e, db, 0, BF, "Drana, the Last Bloodchief")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	_hits(e, drana)
	var bears := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(bears != null, "they give back the weaker one")
	assert_eq([_plus(bears), e.layers.has_subtype(e.state, bears, "Vampire"), e.layers.has_subtype(e.state, bears, "Bear")], [1, true, true])


func test_argentum_masticore() -> void:
	for keeps in [true, false]:
		var e := _game()
		Play.put(e, db, 0, BF, "Argentum Masticore")
		Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		_next_turn(e, EngineEnums.Step.DRAW)
		if keeps:
			Play.put(e, db, 0, HAND, "Craw Wurm")
		_next_turn(e, EngineEnums.Step.DRAW)
		assert_eq([_have(e, 0, ["Argentum Masticore"]), _have(e, 1, ["Hill Giant"])], [[1], [0]] if keeps else [[0], [1]])


func test_amped_raptor() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Forest", "Grizzly Bears"])
	_cast(e, "Amped Raptor")
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _me(e).energy, _tapped(e)], [[1], 0, 2])


func test_audacious_swap() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.state.zones.get_zone(LIBRARY, 1).object_ids.clear()
	_cast(e, "Audacious Swap", [giant.object_id])
	assert_eq([_have(e, 1, ["Hill Giant"]), _in(e, LIBRARY, 1, ["Hill Giant"])], [[1], [0]], "the only card in that library: cast again")


func test_dominarias_judgment() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Dominaria's Judgment")
	assert_eq(["white", "blue", "black", "red", "green"].all(func(c: String) -> bool: return e.has_keyword(bears, "Protection from " + c)), true)


func test_duel_for_dominance() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Craw Wurm")
	var other := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Duel for Dominance", [giant.object_id, other.object_id])
	assert_eq([_have(e, 0, ["Hill Giant"]), _have(e, 1, ["Hill Giant"]), _plus(giant)], [[1], [0], 1], "coven")


func test_crabomination() -> void:
	var e := _game()
	Play.put(e, db, 1, GRAVEYARD, "Shock")
	Play.put(e, db, 1, HAND, "Grizzly Bears")
	_quiet(e)
	_stack(e, 1, ["Craw Wurm"])
	_cast(e, "Crabomination")
	assert_eq([_have(e, 0, ["Craw Wurm"])[0] + _have(e, 0, ["Grizzly Bears"])[0] + (40 - Play.life(e, 1)) / 2, _exiled(e, 1).size(), Play.hand(e, 1)], [1, 2, 0])


func test_phelia() -> void:
	for whose in [0, 1]:
		var e := _game()
		var phelia := Play.put(e, db, 0, BF, "Phelia, Exuberant Shepherd")
		var axe := Play.put(e, db, whose, BF, "Bonesplitter")
		_quiet(e)
		e.interactive_seats = [0]
		_hits(e, phelia, _say(["Bonesplitter"]))
		assert_eq(_in(e, EXILE, whose, ["Bonesplitter"]), [1])
		Play.to_step(e, EngineEnums.Step.END)
		Play.resolve(e)
		assert_eq([_have(e, whose, ["Bonesplitter"]), _plus(phelia)], [[1], 1 if whose == 0 else 0], str(axe.object_id > 0))


func test_ursine_monstrosity() -> void:
	var e := _game("Grizzly Bears")
	var bear := Play.put(e, db, 0, BF, "Ursine Monstrosity")
	Play.put(e, db, 0, GRAVEYARD, "Shock")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq([_pt(e, bear), e.has_keyword(bear, "Indestructible"), e._must_attack(bear)], [[5, 5], true, true])


func test_amzu() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Amzu, Swarm's Hunger")
	var wurm := Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	e.state.zones.move(wurm.object_id, EXILE, 0)
	e.process_zone_events()
	Play.resolve(e)
	var t := _token_of(e, 0)
	assert_eq([_pt(e, t), e.has_keyword(t, "Menace")], [[7, 7], true])


func test_echo_chamber() -> void:
	var e := _game()
	var box := Play.put(e, db, 0, BF, "Echo Chamber")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_use(e, box, 0)
	var t := _token_of(e, 0)
	assert_eq([Query.called(t), e.has_keyword(t, "Haste")], ["Hill Giant", true])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0)


func test_the_gitrog() -> void:
	var e := _game()
	var frog := Play.put(e, db, 0, BF, "The Gitrog, Ravenous Ride")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	for _i in 2:
		Play.put(e, db, 0, HAND, "Forest")
	_quiet(e)
	_special(e, frog, "saddle")
	_hits(e, frog)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _lands_of(e, 0), Play.hand(e, 0)], [[0], 22, 2], "two cards, two lands %d" % bears.object_id)


func test_heirloom_blade() -> void:
	var e := _game()
	var guide := Play.put(e, db, 0, BF, "Goblin Guide")
	_wear(e, "Heirloom Blade", guide)
	_quiet(e)
	assert_eq(_pt(e, guide), [5, 3])
	_stack(e, 0, ["Craw Wurm", "Shock", "Goblin Piker"])
	_dies(e, guide)
	assert_eq([_in(e, HAND, 0, ["Goblin Piker"]), _in(e, LIBRARY, 0, ["Craw Wurm", "Shock"])], [[1], [1, 1]])


func test_hunted_by_the_family() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Hunted by The Family", [wurm.object_id])
	assert_true((_pt(e, wurm) == [1, 1] and not e.has_keyword(wurm, "Flying") and Play.tokens(e, 0) == 0) or (_pt(e, wurm) == [4, 4] and Query.called(_token_of(e, 0)) == "Serra Angel"), "one or the other")


func test_shelob() -> void:
	var e := _game()
	var shelob := Play.put(e, db, 0, BF, "Shelob, Child of Ungoliant")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [shelob], {shelob: giant}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	var food := _token_of(e, 0)
	assert_true(food != null, "a Food")
	assert_eq([Query.called(food), e.is_creature_now(food), e.layers.has_subtype(e.state, food, "Food")], ["Hill Giant", false, true])
	Play.lands(e, db, 0, "Forest", 1)
	_use(e, food, 0)
	assert_eq(Play.life(e, 0), 43)


func test_oath_of_lieges() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Oath of Lieges")
	Play.lands(e, db, 1, "Forest", 1)
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_lands_of(e, 1), 21, "they have more")
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_lands_of(e, 0), 21)


func test_springheart_nantuko() -> void:
	for pays in [true, false]:
		var e := _game()
		var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
		_quiet(e)
		var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Springheart Nantuko"), [bears.object_id], {"mode": "bestow"})
		assert_true(r.ok, r.error)
		Play.resolve(e)
		assert_eq(_pt(e, bears), [3, 3])
		e.interactive_seats = [0]
		var land := Play.put(e, db, 0, HAND, "Forest")
		e.submit(Fixtures.play_land(0, land.object_id))
		Play.resolve(e, func(_d: PlayerDecision) -> Variant: return pays)
		var t := _token_of(e, 0)
		assert_eq([Query.called(t), _pt(e, t)], ["Grizzly Bears", [2, 2]] if pays else ["Insect", [1, 1]])


func test_sensational_spider_man() -> void:
	var e := _game()
	var spidey := Play.put(e, db, 0, BF, "Sensational Spider-Man")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	giant.counters["stun"] = 2
	_quiet(e)
	_hits(e, spidey)
	assert_eq([giant.tapped, int(giant.counters.get("stun", 0)) + Play.hand(e, 0)], [true, 3])


func test_rohirrim_chargers() -> void:
	var e := _game()
	var rider := Play.put(e, db, 0, BF, "Rohirrim Chargers")
	_quiet(e)
	_stack(e, 0, ["Shock", "Bonesplitter"])
	_hits(e, rider)
	assert_eq([_have(e, 0, ["Bonesplitter"]), _pt(e, rider), Play.life(e, 1)], [[1], [6, 4], 34])


func test_an_unearthly_child() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Shock", "Sarah Jane Smith", "Craw Wurm"])
	_cast(e, "An Unearthly Child")
	assert_eq([_in(e, HAND, 0, ["Sarah Jane Smith"]), _in(e, LIBRARY, 0, ["Shock"])], [[1], [1]])


func test_pucas_covenant() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Puca's Covenant")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	bears.counters["+1/+1"] = 2
	Play.put(e, db, 0, GRAVEYARD, "Bonesplitter")
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	_dies(e, bears)
	assert_eq([_in(e, HAND, 0, ["Bonesplitter", "Craw Wurm", "Grizzly Bears"])], [[1, 0, 0]])


func test_transforming_flourish() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_stack(e, 1, ["Forest", "Craw Wurm"])
	_cast(e, "Transforming Flourish", [giant.object_id])
	assert_eq([_have(e, 1, ["Hill Giant", "Craw Wurm"]), _in(e, EXILE, 1, ["Forest"])], [[0, 1], [1]])


func test_enlightened_confidant() -> void:
	for dear in [false, true]:
		var e := _game()
		Play.put(e, db, 0, BF, "Enlightened Confidant")
		_quiet(e)
		e.gain_life(0, 3)
		_stack(e, 0, ["Craw Wurm" if dear else "Grizzly Bears"])
		e.interactive_seats = [0]
		Play.to_step(e, EngineEnums.Step.END, _yes())
		Play.resolve(e, func(d: PlayerDecision) -> Variant: return true if d.kind == &"OPTIONAL_YES_NO" else _say(["raveyard", "Grizzly", "Craw"]).call(d))
		assert_eq([_in(e, HAND, 0, ["Grizzly Bears", "Craw Wurm"]), _in(e, GRAVEYARD, 0, ["Craw Wurm"])], [[0, 0], [1]] if dear else [[1, 0], [0]])


func test_flash_conscription() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	giant.tapped = true
	_quiet(e)
	_cast(e, "Flash Conscription", [giant.object_id])
	assert_eq([giant.controller_id, giant.tapped, e.has_keyword(giant, "Haste")], [0, false, true])
	_hits(e, giant)
	assert_true(Play.life(e, 0) in [40, 43], "the life only with {W} spent")
	assert_eq(Play.life(e, 1), 37)


func test_spectral_arcanist() -> void:
	var e := _game()
	Play.put(e, db, 1, GRAVEYARD, "Shock")
	Play.put(e, db, 0, GRAVEYARD, "Divination")
	_quiet(e)
	_cast(e, "Spectral Arcanist")
	assert_eq([_in(e, EXILE, 1, ["Shock"]), _in(e, GRAVEYARD, 0, ["Divination"])], [[1], [1]], "one Spirit: mana value 1")


func test_nick_fury() -> void:
	var e := _game()
	var fury := Play.put(e, db, 0, BF, "Nick Fury, Spymaster")
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	Play.put(e, db, 0, HAND, "Craw Wurm")
	_quiet(e)
	_hits(e, fury)
	var bears := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(bears != null, "the cheap one")
	assert_eq([Play.life(e, 1), bears.tapped, e.has_keyword(bears, "Indestructible"), Play.hand(e, 0)], [34, true, true, 2])


func test_corpse_appraiser() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	_cast(e, "Corpse Appraiser")
	assert_eq([_in(e, EXILE, 1, ["Craw Wurm"]), Play.hand(e, 0), e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size()], [[1], 1, 2], str(wurm.object_id))


func test_arni_metalbrow() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	Play.put(e, db, 0, BF, "Arni Metalbrow")
	Play.put(e, db, 0, HAND, "Serra Angel")
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	_quiet(e)
	_hits(e, wurm)
	assert_eq([_have(e, 0, ["Serra Angel", "Grizzly Bears"]), Play.life(e, 1), _tapped(e)], [[1, 1], 28, 9], "each one that enters attacking brings a cheaper one")


func test_monument_to_perfection() -> void:
	var e := _game()
	var rock := Play.put(e, db, 0, BF, "Monument to Perfection")
	_quiet(e)
	_use(e, rock, 0)
	assert_eq(_in(e, HAND, 0, ["Island"]), [1])
	assert_false(Play.activate(e, 0, rock, Play.ability(rock, &"ACTIVATED", 1)).ok, "only five names")
	for n in ["Snow-Covered Plains", "Snow-Covered Island", "Snow-Covered Swamp", "Snow-Covered Forest"]:
		Play.put(e, db, 0, BF, n)
	_use(e, rock, 1)
	assert_eq([_pt(e, rock), e.is_creature_now(rock), e.has_keyword(rock, "Indestructible"), e.layers.has_subtype(e.state, rock, "Phyrexian")], [[9, 9], true, true, true])


func test_fire_giants_fury() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Fire Giant's Fury", [giant.object_id])
	_hits(e, giant)
	assert_eq([Play.life(e, 1), _exiled(e, 0).size()], [35, 5])


func test_calamity() -> void:
	var e := _game()
	var horse := Play.put(e, db, 0, BF, "Calamity, Galloping Inferno")
	Play.put(e, db, 0, BF, "Serra Angel")
	_quiet(e)
	_special(e, horse, "saddle")
	_hits(e, horse)
	assert_eq([Play.life(e, 1), Play.tokens(e, 0)], [28, 2])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0)


func test_breeches() -> void:
	var e := _game()
	var breeches := Play.put(e, db, 0, BF, "Breeches, Brazen Plunderer")
	_quiet(e)
	_stack(e, 1, ["Hill Giant"])
	_hits(e, breeches)
	var r := Play.cast(e, 0, _all_of(e, EXILE, 1, "Hill Giant")[0])
	assert_true(r.ok, r.error)


func test_witness_the_future() -> void:
	var e := _game()
	var ids: Array = ["Shock", "Craw Wurm"].map(func(n: String) -> int: return Play.put(e, db, 1, GRAVEYARD, n).object_id)
	_quiet(e)
	_cast(e, "Witness the Future", [FACE] + ids)
	assert_eq([_in(e, LIBRARY, 1, ["Shock", "Craw Wurm"]), Play.hand(e, 0)], [[1, 1], 1])
