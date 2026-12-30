@tool
extends McpTestSuite
## The rules of HeronWords, HeronEffects and their neighbours on real cards, third part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Mogg Assassin", "Farrel's Mantle", "Fight for the Throne", "The Madcap Jester", "Unexpected Request", "Concerted Effort", "Kuroki, Thief of Talents",
	"Lily Bowen, Raging Grandma", "Mr. Foxglove", "Master of Predicaments", "Priority Boarding", "Perch Protection", "Relive the Past", "Tajuru Paragon",
	"Hazoret's Undying Fury", "Sanity Grinding", "Invoke Calamity", "Epic Experiment", "Dawnbreak Reclaimer", "Ghouls' Night Out", "Haunting Voyage",
	"Bruna, Light of Alabaster", "Lightning Coils", "Lara Croft, Tomb Raider", "Ultron, Artificial Malevolence", "Azure Beastbinder", "Thunderkin Awakener", "Wurmquake",
	"Summoner's Sending", "Tolarian Contempt", "Overgrown Pest", "Reckoner Bankbuster", "Frenetic Sliver", "Rukarumel, Biologist"]
const BODIES := [
	"Craw Wurm", "Hill Giant", "Grizzly Bears", "Isamaru, Hound of Konda", "Bonesplitter", "Serra Angel", "Vigilance", "Forest", "Shock", "Goblin Guide",
	"Valiant Endeavor", "Rod of Ruin", "Glorious Anthem", "Llanowar Elves", "Air Elemental", "Divination", "Holy Strength", "Ultron", "Ball Lightning", "Convenient Target",
	"Mountain", "Island", "Plains", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_heron_rest"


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


func test_mogg_assassin() -> void:
	for seed in [3, 980, 1957, 2934]:
		var e := _game()
		var killer := Play.put(e, db, 0, BF, "Mogg Assassin")
		var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
		Play.put(e, db, 0, BF, "Hill Giant")
		_quiet(e)
		killer.summoned_this_turn = false
		e.state.rng.setup(seed)
		_use(e, killer, 0, [wurm.object_id])
		var dead: int = 3 - _have(e, 0, ["Mogg Assassin", "Hill Giant"]).reduce(func(a: int, b: int) -> int: return a + b, 0) - _have(e, 1, ["Craw Wurm"])[0]
		assert_eq(dead, 1, "one of the two chosen dies")


func test_farrels_mantle() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_wear(e, "Farrel's Mantle", bears)
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _take(["Hill Giant"])), "")
	assert_eq([_have(e, 1, ["Hill Giant"]), Play.life(e, 1)], [[0], 40], str(giant.object_id))


func test_fight_for_the_throne() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var foe := Play.put(e, db, 1, BF, "Grizzly Bears")
	var chief := Play.put(e, db, 0, BF, "Isamaru, Hound of Konda")
	chief.is_commander = true
	_quiet(e)
	_cast(e, "Fight for the Throne", [bears.object_id, foe.object_id])
	assert_eq([_plus(bears), bears.damage_marked, _have(e, 1, ["Grizzly Bears"]), e.state.monarch_id], [1, 2, [0], 0])


func test_madcap_jester() -> void:
	var e := _game()
	var clown := Play.put(e, db, 0, BF, "The Madcap Jester")
	_quiet(e)
	_stack(e, 1, ["Hill Giant"])
	assert_eq(Play.combat(e, [clown], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	var giant: GameObject = _all_of(e, EXILE, 1, "Hill Giant")[0]
	var r := Play.cast(e, 0, giant, [], {})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Hill Giant"]), _tapped(e)], [[1], 5])


func test_unexpected_request() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var axe := Play.put(e, db, 0, BF, "Bonesplitter")
	_quiet(e)
	giant.tapped = true
	_cast(e, "Unexpected Request", [giant.object_id], {}, _yes())
	assert_eq([giant.controller_id, giant.tapped, axe.attached_to == giant.object_id, _pt(e, giant)], [0, false, true, [5, 3]])
	_hits(e, giant)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), axe.attached_to], [35, 0])


func test_concerted_effort() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Concerted Effort")
	Play.put(e, db, 0, BF, "Serra Angel")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq([e.has_keyword(bears, "Flying"), e.has_keyword(bears, "Vigilance"), e.has_keyword(bears, "Trample")], [true, true, false])


func test_kuroki() -> void:
	for takes in [true, false]:
		var e := _game()
		var thief := Play.put(e, db, 0, BF, "Kuroki, Thief of Talents")
		_quiet(e)
		_stack(e, 1, ["Hill Giant", "Craw Wurm", "Forest", "Forest"])
		e.interactive_seats = [0, 1]
		Play.to_step(e, EngineEnums.Step.END, func(d: PlayerDecision) -> Variant:
			return takes if d.kind == &"OPTIONAL_YES_NO" else _say(["Craw Wurm"]).call(d))
		Play.resolve(e, func(d: PlayerDecision) -> Variant:
			return takes if d.kind == &"OPTIONAL_YES_NO" else _say(["Craw Wurm"]).call(d))
		if takes:
			assert_eq([_have(e, 0, ["Craw Wurm"]), Play.hand(e, 1), _plus(thief), _tapped(e)], [[1], 3, 0, 0])
		else:
			assert_eq([Play.hand(e, 1), _plus(thief)], [0, 2])


func test_lily_bowen() -> void:
	var e := _game()
	var lily := Play.put(e, db, 0, BF, "Lily Bowen, Raging Grandma")
	_quiet(e)
	assert_eq(_plus(lily), 2)
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_plus(lily), 4)
	lily.counters["+1/+1"] = 17
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_plus(lily), Play.life(e, 0)], [1, 56])


func test_mr_foxglove() -> void:
	var e := _game()
	var fox := Play.put(e, db, 0, BF, "Mr. Foxglove")
	for _i in 3:
		Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 0, HAND, "Craw Wurm")
	_quiet(e)
	assert_eq(Play.combat(e, [fox], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq([Play.hand(e, 0), _have(e, 0, ["Craw Wurm"])], [3, [0]], "two cards")
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [fox], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq(_have(e, 0, ["Craw Wurm"]), [1 if Play.hand(e, 0) + 1 >= Play.hand(e, 1) else 0], "no more cards than they have: a creature instead")


func test_master_of_predicaments() -> void:
	var e := _game()
	var sphinx := Play.put(e, db, 0, BF, "Master of Predicaments")
	Play.put(e, db, 0, HAND, "Craw Wurm")
	_quiet(e)
	e.interactive_seats = [0, 1]
	assert_eq(Play.combat(e, [sphinx], {}, EngineEnums.Step.POSTCOMBAT_MAIN, func(d: PlayerDecision) -> Variant:
		if d.player_id == 1:
			return false if d.kind == &"OPTIONAL_YES_NO" else _say(["4 or less", "No", "not"]).call(d)
		return true if d.kind == &"OPTIONAL_YES_NO" else _say(["Craw Wurm"]).call(d)), "")
	assert_eq([_have(e, 0, ["Craw Wurm"]), _tapped(e)], [[1], 1], "they guessed 4 or less: wrong")


func test_priority_boarding() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Priority Boarding")
	_quiet(e)
	var most := 0
	for i in 8:
		e.state.rng.setup(i * 977 + 3)
		_stack(e, 0, ["Goblin Guide"])
		(e.state.turn_marks as Dictionary).clear()
		_cast(e, "Valiant Endeavor", [])
		most = maxi(most, Play.count_in(e, EXILE, 0, "Goblin Guide"))
		if most > 0:
			break
		_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(most, 1, "a one-drop is less than most rolls")
	var r := Play.cast(e, 0, _all_of(e, EXILE, 0, "Goblin Guide")[0], [], {})
	assert_true(r.ok, r.error)


func test_perch_protection() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Perch Protection", [], {"gift": true})
	assert_eq([bears.phased_out, Play.tokens(e, 0) + _tapped(e), Play.count_in(e, EXILE, 0, "Perch Protection")], [true, 0, 1], "the Birds and the lands phase out too")
	e.gain_life(0, 5)
	assert_eq(Play.life(e, 0), 40, "your life total can't change")
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(e.state.active_player_id, 1)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(e.state.active_player_id, 1, "their gift: another turn")


func test_relive_the_past() -> void:
	var e := _game()
	var rod := Play.put(e, db, 0, GRAVEYARD, "Rod of Ruin")
	var land := Play.put(e, db, 0, GRAVEYARD, "Forest")
	var anthem := Play.put(e, db, 0, GRAVEYARD, "Glorious Anthem")
	_quiet(e)
	_cast(e, "Relive the Past", [rod.object_id, land.object_id, anthem.object_id])
	var risen := _creatures(e, 0)
	assert_eq([risen.size(), risen.all(func(o: GameObject) -> bool: return _pt(e, o) == [6, 6] and e.layers.has_subtype(e.state, o, "Elemental"))], [3, true], "5/5s under their own Anthem")


func test_tajuru_paragon() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Forest", "Craw Wurm", "Goblin Guide", "Isamaru, Hound of Konda", "Llanowar Elves", "Shock"])
	_cast(e, "Tajuru Paragon", [], {"kicks": 1})
	var it := Play.on_battlefield(e, 0, "Tajuru Paragon")
	assert_eq([Play.hand(e, 0), _in(e, HAND, 0, ["Llanowar Elves"]), e.layers.has_subtype(e.state, it, "Wizard")], [1, [1], true])


func test_hazorets_undying_fury() -> void:
	var e := _game("Grizzly Bears")
	_quiet(e)
	_cast(e, "Hazoret's Undying Fury")
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [4])
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_tapped(e), 6, "your lands stay tapped once")
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_tapped(e), 0)


func test_sanity_grinding() -> void:
	var e := _game("Shock")
	_stack(e, 0, ["Air Elemental", "Air Elemental", "Divination"])
	_quiet(e)
	var before: int = e.state.zones.get_zone(LIBRARY, 0).object_ids.size()
	_cast(e, "Sanity Grinding", [FACE])
	assert_eq([e.state.zones.get_zone(GRAVEYARD, 1).object_ids.size(), before - e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [5, 0], "two with {U}{U} and one with {U}")


func test_invoke_calamity() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Divination")
	Play.put(e, db, 0, HAND, "Divination")
	Play.put(e, db, 0, HAND, "Shock")
	_quiet(e)
	_cast(e, "Invoke Calamity")
	assert_eq([_in(e, EXILE, 0, ["Divination", "Invoke Calamity"]), _in(e, HAND, 0, ["Shock"]), Play.hand(e, 0)], [[2, 1], [1], 5], "two spells, six mana value at most")


func test_epic_experiment() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Divination", "Grizzly Bears", "Divination", "Craw Wurm"])
	_cast(e, "Epic Experiment", [], {"x": 3})
	assert_eq([Play.hand(e, 0), _in(e, GRAVEYARD, 0, ["Grizzly Bears", "Divination"]), _exiled(e, 0).size()], [4, [1, 2], 0])


func test_dawnbreak_reclaimer() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Dawnbreak Reclaimer")
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	Play.put(e, db, 1, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	Play.to_step(e, EngineEnums.Step.END, _take(["Grizzly Bears"]))
	Play.resolve(e, _take(["Grizzly Bears"]))
	assert_eq([_have(e, 0, ["Craw Wurm"]), _have(e, 1, ["Grizzly Bears"])], [[1], [1]])


func test_ghouls_night_out() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	_quiet(e)
	_cast(e, "Ghouls' Night Out")
	assert_eq(_have(e, 0, ["Craw Wurm", "Hill Giant"]), [1, 1])
	var wurm := Play.on_battlefield(e, 0, "Craw Wurm")
	assert_eq([e.layers.has_subtype(e.state, wurm, "Zombie"), e.layers.has_subtype(e.state, wurm, "Wurm"), wurm.colors_now().has("B"), wurm.colors_now().has("G"), e.has_keyword(wurm, "Decayed")], [true, true, true, true, true])


func test_haunting_voyage() -> void:
	var e := _game()
	for card in ["Hill Giant", "Hill Giant", "Hill Giant", "Craw Wurm"]:
		Play.put(e, db, 0, GRAVEYARD, card)
	_quiet(e)
	_cast(e, "Haunting Voyage")
	assert_eq(_have(e, 0, ["Hill Giant", "Craw Wurm"]), [2, 0])


func test_bruna() -> void:
	var e := _game()
	var bruna := Play.put(e, db, 0, BF, "Bruna, Light of Alabaster")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_wear(e, "Holy Strength", bears)
	Play.put(e, db, 0, GRAVEYARD, "Holy Strength")
	Play.put(e, db, 0, HAND, "Holy Strength")
	_quiet(e)
	assert_eq(Play.combat(e, [bruna], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq([_pt(e, bruna), _pt(e, bears), _in(e, HAND, 0, ["Holy Strength"]), _in(e, GRAVEYARD, 0, ["Holy Strength"])], [[8, 11], [2, 2], [0], [0]])


func test_lightning_coils() -> void:
	var e := _game()
	var coils := Play.put(e, db, 0, BF, "Lightning Coils")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	coils.counters["charge"] = 4
	_dies(e, bears)
	assert_eq(int(coils.counters["charge"]), 5)
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq([Play.tokens(e, 0), int(coils.counters.get("charge", 0)), _pt(e, _token(e, 0))], [5, 0, [3, 1]])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0)


func test_lara_croft() -> void:
	var e := _game()
	var lara := Play.put(e, db, 0, BF, "Lara Croft, Tomb Raider")
	Play.put(e, db, 0, GRAVEYARD, "Ultron, Artificial Malevolence")
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [lara], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _take(["Ultron"])), "")
	var found := _all_of(e, EXILE, 0, "Ultron, Artificial Malevolence")
	assert_eq([found.size(), Play.tokens(e, 0)], [1, 1])
	if found.size() == 1:
		assert_eq(int((found[0] as GameObject).counters.get("discovery", 0)), 1)
		var r := Play.cast(e, 0, found[0], [], {})
		assert_true(r.ok, r.error)


func test_azure_beastbinder() -> void:
	var e := _game()
	var rat := Play.put(e, db, 0, BF, "Azure Beastbinder")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [rat], {}, EngineEnums.Step.DECLARE_BLOCKERS, _take(["Serra Angel"])), "")
	assert_eq([_pt(e, angel), e.has_keyword(angel, "Flying"), e._can_block(angel.object_id, 1, rat.object_id)], [[2, 2], false, false])
	_my_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([_pt(e, angel), e.has_keyword(angel, "Flying")], [[4, 4], true])


func test_thunderkin_awakener() -> void:
	var e := _game()
	var shaman := Play.put(e, db, 0, BF, "Thunderkin Awakener")
	Play.put(e, db, 0, GRAVEYARD, "Ball Lightning")
	Play.put(e, db, 0, GRAVEYARD, "Air Elemental")
	_quiet(e)
	assert_eq(Play.combat(e, [shaman], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	assert_eq([Play.life(e, 1), _have(e, 0, ["Ball Lightning", "Air Elemental"])], [33, [1, 0]], "toughness 1 is less than 2")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Ball Lightning"]), [0])


func test_wurmquake() -> void:
	for poison in [0, 3]:
		var e := _game()
		_quiet(e)
		_them(e).poison = poison
		_cast(e, "Wurmquake")
		assert_eq([Play.tokens(e, 0), _pt(e, _token(e, 0)), e.has_keyword(_token(e, 0), "Trample")], [2 if poison == 3 else 1, [6, 6], true])


func test_summoners_sending() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Summoner's Sending")
	Play.put(e, db, 1, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), _pt(e, _token(e, 0)), Play.count_in(e, EXILE, 1, "Craw Wurm")], [1, [2, 2], 1])


func test_tolarian_contempt() -> void:
	var e := _game()
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Tolarian Contempt")
	assert_eq(int(bears.counters.get("rejection", 0)), 1)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_have(e, 1, ["Grizzly Bears"]), Play.count_in(e, LIBRARY, 1, "Grizzly Bears")], [[0], 1])


func test_overgrown_pest() -> void:
	var e := _game("Shock")
	_quiet(e)
	_stack(e, 0, ["Shock", "Craw Wurm", "Forest", "Shock"])
	_cast(e, "Overgrown Pest")
	assert_eq(_in(e, HAND, 0, ["Forest", "Shock", "Craw Wurm"]), [1, 0, 0])


func test_reckoner_bankbuster() -> void:
	var e := _game()
	var car := Play.put(e, db, 0, BF, "Reckoner Bankbuster")
	_quiet(e)
	assert_eq(int(car.counters.get("charge", 0)), 3)
	car.counters["charge"] = 1
	_use(e, car, 0)
	assert_eq([Play.hand(e, 0), Play.tokens(e, 0)], [1, 2])


func test_frenetic_sliver() -> void:
	for seed in [3, 980, 1957, 2934]:
		var e := _game()
		var it := Play.put(e, db, 0, BF, "Frenetic Sliver")
		_quiet(e)
		e.state.rng.setup(seed)
		var abs: Array = e.layers.abilities_for(e.state, it).filter(func(a: Ability) -> bool: return a.kind == &"ACTIVATED")
		assert_eq(abs.size(), 1)
		var r := Play.activate(e, 0, it, abs[0], [], {})
		assert_true(r.ok, r.error)
		Play.resolve(e)
		var out := Play.count_in(e, EXILE, 0, "Frenetic Sliver")
		assert_eq([_have(e, 0, ["Frenetic Sliver"]), out + Play.count_in(e, GRAVEYARD, 0, "Frenetic Sliver")], [[0], 1])
		Play.to_step(e, EngineEnums.Step.END)
		Play.resolve(e)
		assert_eq(_have(e, 0, ["Frenetic Sliver"]), [out])


func test_rukarumel() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Rukarumel, Biologist", [], {}, _say(["Goblin"]))
	var boss := Play.on_battlefield(e, 0, "Rukarumel, Biologist")
	assert_eq([e.layers.has_subtype(e.state, bears, "Goblin"), e.layers.has_subtype(e.state, bears, "Bear")], [true, true])
	boss.summoned_this_turn = false
	_use(e, boss, 0)
	assert_eq([e.layers.has_subtype(e.state, _token(e, 0), "Goblin"), e.layers.has_subtype(e.state, _token(e, 0), "Sliver")], [true, true])


func test_convenient_target() -> void:
	var e := _game()
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Convenient Target", [bears.object_id])
	assert_eq([bears.suspected, _pt(e, bears), e.has_keyword(bears, "Menace")], [true, [3, 3], true])
