@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, fourth part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Rasputin Dreamweaver", "Phylactery Lich", "Epochrasite", "Herald of Leshrac", "Mariposa Military Base", "Avatar's Wrath", "Volcano Hellion", "Archangel of Strife",
	"Nicol Bolas, Dragon-God", "Ulamog, the Defiler", "Shapeshifter", "Dual Nature", "Mul Daya Channelers", "Stalking Leonin", "Alpine Moon", "Sutured Ghoul",
	"Airtight Alibi", "Diabolic Servitude", "Null Chamber", "Sigarda's Splendor", "No Quarter", "Personal Incarnation", "Guardian Archon", "The Millennium Calendar",
	"Crown of Convergence", "Death in Heaven", "Livio, Oathsworn Sentinel", "Timber Paladin", "Wedding Ring", "Tato Farmer"]
const BODIES := [
	"Swamp", "Darksteel Ingot", "Plains", "Hill Giant", "Grizzly Bears", "Mountain", "Craw Wurm", "Ajani Goldmane", "Island", "Ghost Quarter", "Shock", "Forest",
	"Prodigal Sorcerer", "Flight", "Vigilance", "Genesis Chamber", "Seed the Land", "Druid's Call"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_merlin_last"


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


func test_rasputin_dreamweaver() -> void:
	var e := _game()
	_cast(e, "Rasputin Dreamweaver")
	var mage := Play.on_battlefield(e, 0, "Rasputin Dreamweaver")
	assert_eq(int(mage.counters.get("dream", 0)), 7)
	e.add_counters(mage, "dream", 3, 0)
	assert_eq(int(mage.counters.get("dream", 0)), 7, "never more than seven")
	_tap_for(e, mage, 0)
	assert_eq(int(mage.counters.get("dream", 0)), 6)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(int(mage.counters.get("dream", 0)), 7, "it started the turn untapped")
	_tap_for(e, mage, 0)
	mage.tapped = true
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(int(mage.counters.get("dream", 0)), 6, "it started the turn tapped")


func test_phylactery_lich() -> void:
	var e := _game("Swamp")
	var idol := Play.put(e, db, 0, BF, "Darksteel Ingot")
	_quiet(e)
	var lich := _enters(e, 0, "Phylactery Lich")
	assert_eq([int(idol.counters.get("phylactery", 0)), _have(e, 0, ["Phylactery Lich"])], [1, [1]])
	e.state.zones.move(idol.object_id, HAND, 0)
	e.process_zone_events()
	e.sba.check(e)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Phylactery Lich"]), _in(e, GRAVEYARD, 0, ["Phylactery Lich"])], [[0], [1]])
	assert_true(lich != null)


func test_epochrasite() -> void:
	var e := _game()
	var one := _enters(e, 0, "Epochrasite")
	assert_eq(_pt(e, one), [4, 4], "not cast from the hand")
	_cast(e, "Epochrasite")
	var cast: Array = _all_of(e, BF, 0, "Epochrasite").filter(func(o: GameObject) -> bool: return o != one)
	assert_eq(_pt(e, cast[0]), [1, 1])
	_dies(e, one)
	var away: GameObject = _exiled(e, 0)[0]
	assert_eq([int(away.counters.get("time", 0)), away.cast_mode], [3, "suspend"])
	for i in 3:
		_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, _yes())
	assert_eq(_all_of(e, BF, 0, "Epochrasite").size(), 2, "back when the last counter is gone")


func test_herald_of_leshrac() -> void:
	var e := _game("Swamp")
	var herald := Play.put(e, db, 0, BF, "Herald of Leshrac")
	_quiet(e)
	var mine := _lands_of(e, 0)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, _yes())
	assert_eq([int(herald.counters.get("age", 0)), _lands_of(e, 0) - mine, _pt(e, herald)], [1, 1, [3, 5]])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, _yes())
	assert_eq([_lands_of(e, 0) - mine, _pt(e, herald)], [3, [5, 7]])
	_dies(e, herald)
	assert_eq(_lands_of(e, 0), mine, "each goes home")


func test_mariposa_military_base() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var base := _enters(e, 0, "Mariposa Military Base", _yes())
	assert_eq([base.tapped, _me(e).rad], [true, 2])
	base.tapped = false
	var was := _tapped_lands(e, 0)
	_use(e, base, 0)
	assert_eq(_tapped_lands(e, 0) - was, 4, "{3}, and the base itself")
	var other := _enters(e, 0, "Mariposa Military Base", _no())
	assert_eq([other.tapped, _me(e).rad], [false, 2])


func test_avatars_wrath() -> void:
	var e := _game("Plains")
	var saved := Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Avatar's Wrath", [saved.object_id])
	assert_eq([_have(e, 0, ["Hill Giant"]), _have(e, 1, ["Grizzly Bears"]), _exiled(e, 1).size(), _in(e, EXILE, 0, ["Avatar's Wrath"])], [[1], [0], 1, [1]])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.priority.give(e.state, 1)
	var bears: GameObject = _exiled(e, 1)[0]
	assert_false(Play.cast(e, 1, bears, [], {"mode": "airbent"}).ok, "not from exile")
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Grizzly Bears")).ok, "from hand")
	Play.resolve(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.priority.give(e.state, 1)
	assert_true(Play.cast(e, 1, bears, [], {"mode": "airbent"}).ok, "airbent: {2} from exile")


func test_volcano_hellion() -> void:
	var e := _game("Mountain")
	e.interactive_seats = [0]
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_cast(e, "Volcano Hellion", [], {}, func(d: PlayerDecision) -> Variant: return 4 if d.prompt.contains("How much") else null)
	assert_eq([_have(e, 1, ["Craw Wurm"]), Play.life(e, 0)], [[0], 36])
	assert_true(wurm != null)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_have(e, 0, ["Volcano Hellion"]), [0], "nobody pays {36}")


func test_archangel_of_strife() -> void:
	var e := _game("Plains")
	e.interactive_seats = [0]
	var mine := Play.put(e, db, 0, BF, "Hill Giant")
	var theirs := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	var angel := _enters(e, 0, "Archangel of Strife", _say(["Peace"]))
	assert_eq([_pt(e, mine), _pt(e, angel), _pt(e, theirs)], [[3, 6], [6, 9], [6, 3]], "peace for you, war for them")


func test_nicol_bolas_dragon_god() -> void:
	var e := _game()
	var ajani := _level(e, "Ajani Goldmane", 4)
	var god := _level(e, "Nicol Bolas, Dragon-God", 4)
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_true(_lent_by(e, god, "you gain 2 life") != null, "Ajani's +1")
	assert_true(_lent_by(e, ajani, "you draw a card") == null)
	var there := _all_on(e, 1).size()
	_use(e, god, 0)
	assert_eq([Play.hand(e, 0), int(god.counters["loyalty"]), _exiled(e, 1).size(), _all_on(e, 1).size() + Play.hand(e, 1)], [1, 5, 1, there - 1])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_use_lent(e, god, "you gain 2 life")
	assert_eq([Play.life(e, 0), int(god.counters["loyalty"])], [42, 6])


func test_ulamog_the_defiler() -> void:
	var e := _game()
	Play.put(e, db, 1, EXILE, "Craw Wurm")
	_quiet(e)
	var eldrazi := _enters(e, 0, "Ulamog, the Defiler")
	assert_eq(int(eldrazi.counters.get("+1/+1", 0)), 6)
	eldrazi.summoned_this_turn = false
	var had := _all_on(e, 1).size()
	_hits(e, eldrazi)
	assert_eq(had - _all_on(e, 1).size(), 6, "annihilator 6")


func test_shapeshifter() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var o := _enters(e, 0, "Shapeshifter", _say(["5"]))
	assert_eq(_pt(e, o), [5, 2])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, _say(["2"]))
	assert_eq(_pt(e, o), [2, 5])


func test_dual_nature() -> void:
	var e := _game()
	var nature := Play.put(e, db, 0, BF, "Dual Nature")
	_quiet(e)
	var giant := _enters(e, 1, "Hill Giant")
	_enters(e, 0, "Grizzly Bears")
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [1, 1])
	_dies(e, giant)
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [1, 0], "only the Giant's")
	e.destroy_permanent(nature)
	e.process_zone_events()
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0)


func test_mul_daya_channelers() -> void:
	var e := _game()
	var elf := Play.put(e, db, 0, BF, "Mul Daya Channelers")
	Play.put(e, db, 0, LIBRARY, "Hill Giant")
	_quiet(e)
	assert_eq([_pt(e, elf), _two_mana(e, elf)], [[5, 5], 0])
	Play.put(e, db, 0, LIBRARY, "Island")
	assert_eq([_pt(e, elf), _two_mana(e, elf)], [[2, 2], 1])


func test_stalking_leonin() -> void:
	var e := _game("Plains")
	var cat := _enters(e, 0, "Stalking Leonin")
	assert_eq(cat.chosen_player, 1)
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	giant.summoned_this_turn = false
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DECLARE_ATTACKERS)
	assert_true(e.submit(_attack_with(e, [giant])).ok)
	e.priority.give(e.state, 0)
	_use(e, cat, 0, [giant.object_id])
	assert_eq([_exiled(e, 1).size(), Play.life(e, 0)], [1, 40])
	assert_true(Play.ability(cat, &"ACTIVATED", 0) == null or not Play.activate(e, 0, cat, Play.ability(cat, &"ACTIVATED", 0), [giant.object_id]).ok, "only once")


func test_alpine_moon() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var tower := Play.put(e, db, 1, BF, "Ghost Quarter")
	var mine := Play.put(e, db, 0, BF, "Ghost Quarter")
	_quiet(e)
	_enters(e, 0, "Alpine Moon", _take(["Ghost Quarter"]))
	assert_eq([e.layers.abilities_for(e.state, tower).size(), e.layers.abilities_for(e.state, mine).size()], [1, 2])
	assert_true(_lent_by(e, tower, "one mana of any color") != null)


func test_sutured_ghoul() -> void:
	var e := _game("Swamp")
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 0, GRAVEYARD, "Shock")
	_quiet(e)
	Play.lands(e, db, 0, "Swamp", 3)
	_cast(e, "Sutured Ghoul")
	var ghoul := Play.on_battlefield(e, 0, "Sutured Ghoul")
	assert_eq([_pt(e, ghoul), _in(e, GRAVEYARD, 0, ["Craw Wurm", "Hill Giant", "Shock"])], [[9, 7], [0, 0, 1]])


func test_airtight_alibi() -> void:
	var e := _game("Forest")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	bear.suspected = true
	bear.tapped = true
	_quiet(e)
	_cast(e, "Airtight Alibi", [bear.object_id])
	assert_eq([bear.suspected, bear.tapped, _pt(e, bear), e.has_keyword(bear, "Hexproof")], [false, false, [4, 4], true])
	var fx := AbilityEffect.new()
	fx.kind = &"SUSPECT"
	fx.params = {"obj": bear.object_id, "target": 0}
	var entry := StackEntry.new()
	entry.targets = [bear.object_id]
	e.executor._apply(e, entry, null, fx)
	assert_false(bear.suspected, "can't become suspected")


func test_diabolic_servitude() -> void:
	var e := _game("Swamp")
	var body := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	_cast(e, "Diabolic Servitude", [], {}, func(_d: PlayerDecision) -> Variant: return null)
	var giant := Play.on_battlefield(e, 0, "Hill Giant")
	assert_true(giant != null and body != null)
	_dies(e, giant)
	assert_eq([_in(e, EXILE, 0, ["Hill Giant"]), _in(e, HAND, 0, ["Diabolic Servitude"])], [[1], [1]])
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_cast(e, "Diabolic Servitude")
	assert_eq(_have(e, 0, ["Craw Wurm", "Diabolic Servitude"]), [1, 1])
	e.destroy_permanent(Play.on_battlefield(e, 0, "Diabolic Servitude"))
	e.process_zone_events()
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Craw Wurm"]), _in(e, EXILE, 0, ["Craw Wurm"])], [[0], [1]])


func test_null_chamber() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	e.interactive_seats = [0]
	_quiet(e)
	var room := _enters(e, 0, "Null Chamber", _take(["Hill Giant"]))
	assert_eq((room.marks["names"] as Array).size(), 2)
	assert_true((room.marks["names"] as Array).has("Hill Giant"))
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Hill Giant")).ok)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Grizzly Bears")).ok)


func test_sigardas_splendor() -> void:
	var e := _game("Plains")
	var hope := _enters(e, 0, "Sigarda's Splendor")
	assert_eq(int(hope.marks["life_in"]), 40)
	_my_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 1, "as much as before: a card")
	_me(e).life = 30
	_my_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.hand(e, 0), int(hope.marks["life_in"])], [2, 30], "only the turn's own draw")


func test_no_quarter() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "No Quarter")
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var other := Play.put(e, db, 1, BF, "Craw Wurm")
	for o in [wurm, giant]:
		(o as GameObject).summoned_this_turn = false
	_quiet(e)
	assert_eq(Play.combat(e, [wurm, giant], {wurm: bears, giant: other}, EngineEnums.Step.COMBAT_DAMAGE), "")
	assert_eq([_have(e, 0, ["Craw Wurm", "Hill Giant"]), _have(e, 1, ["Craw Wurm", "Grizzly Bears"])], [[1, 0], [1, 0]])


func test_personal_incarnation() -> void:
	var e := _game("Plains")
	var avatar := Play.put(e, db, 0, BF, "Personal Incarnation")
	_quiet(e)
	avatar.controller_id = 1
	_use(e, avatar, 0)
	_use(e, avatar, 0)
	e.damage_object(avatar, avatar, 3)
	assert_eq([Play.life(e, 0), avatar.damage_marked], [38, 1], "two of the three go to the owner")
	avatar.controller_id = 0
	e.priority.give(e.state, 1)
	assert_false(Play.activate(e, 1, avatar, Play.ability(avatar, &"ACTIVATED", 0)).ok, "not its owner")
	_dies(e, avatar)
	assert_eq(Play.life(e, 0), 19)


func test_guardian_archon() -> void:
	var e := _game("Plains")
	var archon := _enters(e, 0, "Guardian Archon")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	assert_eq(archon.chosen_player, 1)
	_use(e, archon, 0, [giant.object_id])
	e.priority.give(e.state, 1)
	assert_false(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Shock"), [giant.object_id]).ok, "protection from that player")
	e.damage_object(Play.put(e, db, 1, BF, "Prodigal Sorcerer"), giant, 2)
	assert_eq(giant.damage_marked, 0)


func test_the_millennium_calendar() -> void:
	var e := _game()
	var days := Play.put(e, db, 0, BF, "The Millennium Calendar")
	_quiet(e)
	for o in _all_on(e, 0).slice(0, 5):
		(o as GameObject).tapped = true
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(int(days.counters.get("time", 0)), 5)
	_use(e, days, 0)
	assert_eq(int(days.counters.get("time", 0)), 10)
	days.counters["time"] = 1000
	e.process_zone_events()
	e.sba.check(e)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["The Millennium Calendar"]), Play.life(e, 1), _them(e).lost], [[0], -960, true])


func test_crown_of_convergence() -> void:
	var e := _game()
	var crown := Play.put(e, db, 0, BF, "Crown of Convergence")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 0, LIBRARY, "Craw Wurm")
	_quiet(e)
	assert_eq([_pt(e, bears), _pt(e, giant)], [[3, 3], [3, 3]], "green with a green creature on top")
	_use(e, crown, 0)
	assert_eq([_pt(e, bears), Play.count_in(e, LIBRARY, 0, "Craw Wurm")], [[2, 2], 1])


func test_death_in_heaven() -> void:
	var e := _game("Swamp")
	Play.put(e, db, 1, GRAVEYARD, "Craw Wurm")
	Play.put(e, db, 1, GRAVEYARD, "Shock")
	_quiet(e)
	_cast(e, "Death in Heaven", [], {}, _face())
	assert_eq(_in(e, GRAVEYARD, 1, ["Craw Wurm", "Shock", "Swamp"]), [0, 0, 0])
	assert_eq(_exiled(e, 1).size(), 4, "with the two that were milled")
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, _face())
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, _face())
	var men := _creatures(e, 0)
	assert_eq(men.size(), 1)
	assert_eq([_pt(e, men[0]), (men[0] as GameObject).face_down, _is(men[0], {"subtype": "Cyberman", "type": "artifact"})], [[2, 2], true, true])


func test_livio() -> void:
	var e := _game("Plains")
	e.interactive_seats = [0]
	var guard := Play.put(e, db, 0, BF, "Livio, Oathsworn Sentinel")
	guard.summoned_this_turn = false
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_use(e, guard, 0, [bears.object_id], {}, _yes())
	assert_eq([_have(e, 0, ["Grizzly Bears"]), int((_exiled(e, 0)[0] as GameObject).counters.get("aegis", 0))], [[0], 1])
	_use(e, guard, 0, [giant.object_id])
	assert_eq(_have(e, 1, ["Hill Giant"]), [1], "a rival keeps its creature")
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_use(e, guard, 1)
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [1])


func test_timber_paladin() -> void:
	var e := _game("Forest")
	var knight := Play.put(e, db, 0, BF, "Timber Paladin")
	_quiet(e)
	var base := _pt(e, knight)
	var sizes: Array = []
	for i in 3:
		_wear(e, "Flight", knight)
		sizes.append(_pt(e, knight))
	assert_eq([base, sizes], [[1, 1], [[3, 3], [5, 5], [10, 10]]])
	assert_eq([e.has_keyword(knight, "Vigilance"), e.has_keyword(knight, "Trample")], [true, true])


func test_wedding_ring() -> void:
	var e := _game("Plains")
	_cast(e, "Wedding Ring", [], {}, _face())
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [0, 1])
	var cards := Play.hand(e, 0)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.hand(e, 0) - cards, 1, "their draw step")
	e.priority.give(e.state, 1)
	_them(e)
	var fx := AbilityEffect.new()
	fx.kind = &"GAIN_LIFE"
	fx.params = {"n": 3}
	e.put_synthetic(null, 1, [fx], {})
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [43, 43])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.hand(e, 0) - cards, 2, "your own draw gives you nothing more")


func test_tato_farmer() -> void:
	var e := _game("Forest")
	e.interactive_seats = [0]
	var farmer := Play.put(e, db, 0, BF, "Tato Farmer")
	farmer.summoned_this_turn = false
	_quiet(e)
	var old := Play.put(e, db, 1, GRAVEYARD, "Island")
	_enters(e, 0, "Forest", _yes())
	assert_eq(_me(e).rad, 2)
	assert_eq(e.targeting.legal_ids(e, (Play.ability(farmer, &"ACTIVATED", 0) as Ability).targets[0], farmer.object_id), [], "not milled")
	assert_true(old != null)
	_mill(e, 1, 1)
	var fresh: Array = e.targeting.legal_ids(e, (Play.ability(farmer, &"ACTIVATED", 0) as Ability).targets[0], farmer.object_id)
	assert_eq(fresh.size(), 1)
	var had := _lands_of(e, 0)
	_use(e, farmer, 0, [int(fresh[0])], {}, _no())
	assert_eq(_lands_of(e, 0) - had, 1)


func _mill(e: RulesEngine, pid: int, n: int) -> void:
	var fx := AbilityEffect.new()
	fx.kind = &"MILL"
	fx.params = {"n": n, "who": "CONTROLLER"}
	e.put_synthetic(null, pid, [fx], {})
	Play.resolve(e)


func _attack_with(e: RulesEngine, who: Array) -> GameAction:
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_ATTACKERS
	a.player_id = e.state.active_player_id
	a.extra = {"attackers": who.map(func(o: GameObject) -> int: return o.object_id)}
	return a


func _two_mana(e: RulesEngine, o: GameObject) -> int:
	return e.layers.abilities_for(e.state, o).filter(func(a: Ability) -> bool: return a.kind == &"MANA").size()


func test_whose_token_it_is() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Genesis Chamber")
	Play.put(e, db, 0, BF, "Seed the Land")
	_quiet(e)
	_enters(e, 1, "Hill Giant")
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [0, 1], "a Myr for its controller")
	_enters(e, 1, "Forest")
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [0, 2], "and a Snake")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_wear(e, "Druid's Call", bears)
	e.damage_object(bears, bears, 1)
	e.process_zone_events()
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [0, 3], "a Squirrel")
