@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, third part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Merseine", "Back from the Brink", "Light Up the Night", "Bigger on the Inside", "Greymond, Avacyn's Stalwart", "Sower of Discord", "Bitter Feud", "Sanctuary Blade",
	"Paleontologist's Pick-Axe // Dinosaur Headdress", "Mystic Barrier", "Peace Talks", "Fblthp, Lost on the Range", "Ninja Teen", "Infectious Rage", "Traveling Plague",
	"Butcher Orgg", "Hollow Warrior", "Giant Slug", "Bell Borca, Spectral Sergeant", "Celestial Dawn", "Bewitching Leechcraft", "Serum Powder", "Swirl the Mists",
	"Torrent of Lava", "Library of Leng", "Pulmonic Sliver", "Volrath's Shapeshifter", "Ashiok, Nightmare Muse"]
const BODIES := [
	"Hill Giant", "Craw Wurm", "Mountain", "Jace Beleren", "Ornithopter", "Island", "Grizzly Bears", "Elite Vanguard", "Vigilance", "Lifelink", "Shock", "Swamp", "Plains",
	"Emerald Medallion", "Llanowar Elves", "White Knight", "Hypnotic Specter", "Doom Blade", "Raven's Crime", "Muscle Sliver", "Blood Artist", "Murder", "Serra Angel",
	"Forest"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_merlin_rest"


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


func test_merseine() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Merseine", [giant.object_id])
	var net := Play.on_battlefield(e, 0, "Merseine")
	assert_eq(int(net.counters.get("net", 0)), 3)
	giant.tapped = true
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(giant.tapped, "held")
	e.priority.give(e.state, 0)
	assert_false(Play.activate(e, 0, net, Play.ability(net, &"ACTIVATED", 0)).ok, "only the creature's controller")
	for i in 3:
		e.priority.give(e.state, 1)
		var was := _tapped_lands(e, 1)
		var r := Play.activate(e, 1, net, Play.ability(net, &"ACTIVATED", 0))
		assert_true(r.ok, r.error)
		Play.resolve(e)
		assert_eq(_tapped_lands(e, 1) - was, 4, "its mana cost")
	assert_eq(int(net.counters.get("net", 0)), 0)
	_my_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_false(giant.tapped)


func test_back_from_the_brink() -> void:
	var e := _game()
	var brink := Play.put(e, db, 0, BF, "Back from the Brink")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Mountain", 4)
	var r := Play.activate(e, 0, brink, Play.ability(brink, &"ACTIVATED", 0))
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Hill Giant"]), _exiled(e, 0).size(), _in(e, GRAVEYARD, 0, ["Hill Giant", "Craw Wurm"])], [1, [1], 1, [0, 1]])
	r = Play.activate(e, 0, brink, Play.ability(brink, &"ACTIVATED", 0))
	assert_false(r.ok and int(e.state.mode) == 0 and Play.tokens(e, 0) > 1, "no mana for the Wurm")


func test_light_up_the_night() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Light Up the Night", [wurm.object_id], {"x": 2})
	assert_eq(_in(e, GRAVEYARD, 1, ["Hill Giant"]), [1], "one more for a creature")
	var night := _all_of(e, GRAVEYARD, 0, "Light Up the Night")[0] as GameObject
	assert_false(e.kw.affordable_options(0, night).any(func(o: Dictionary) -> bool: return str(o["extra"].get("mode", "")) == "flashback"), "X can't be 0")
	var jace := _level(e, "Jace Beleren", 5)
	var r := Play.cast(e, 0, night, [FACE], {"mode": "flashback", "x": 3})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), int(jace.counters["loyalty"]), _exiled(e, 0).size()], [37, 2, 1])


func test_bigger_on_the_inside() -> void:
	var e := _game()
	var box := Play.put(e, db, 0, BF, "Ornithopter")
	box.summoned_this_turn = false
	_wear(e, "Bigger on the Inside", box)
	_stack(e, 0, ["Island", "Craw Wurm", "Grizzly Bears", "Hill Giant"])
	_quiet(e)
	_use_lent(e, box, "cascade", [ME])
	assert_eq(_pool(e).reduce(func(a: int, b: int) -> int: return a + b, 0), 2)
	_cast(e, "Hill Giant")
	assert_eq(_have(e, 0, ["Hill Giant", "Grizzly Bears", "Craw Wurm"]), [1, 1, 0])
	_stack(e, 0, ["Island", "Grizzly Bears"])
	_cast(e, "Hill Giant")
	assert_eq(_have(e, 0, ["Hill Giant", "Grizzly Bears"]), [2, 1], "only the next one")


func test_greymond() -> void:
	var e := _game()
	var man := Play.put(e, db, 0, BF, "Elite Vanguard")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Greymond, Avacyn's Stalwart", [], {}, _say(["Vigilance", "Lifelink"]))
	assert_eq([e.has_keyword(man, "First strike"), e.has_keyword(man, "Vigilance"), e.has_keyword(man, "Lifelink"), _pt(e, man)], [false, true, true, [2, 1]])
	for i in 2:
		Play.put(e, db, 0, BF, "Elite Vanguard")
	_quiet(e)
	assert_eq(_pt(e, man), [4, 3])


func test_sower_of_discord() -> void:
	var e := _game()
	_cast(e, "Sower of Discord")
	_cast(e, "Shock", [FACE])
	assert_eq([Play.life(e, 1), Play.life(e, 0)], [38, 38])
	_they_cast(e, "Shock", [ME])
	assert_eq([Play.life(e, 1), Play.life(e, 0)], [36, 36])


func test_bitter_feud() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Mountain", 4)
	_cast(e, "Bitter Feud")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var mine := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	_cast(e, "Shock", [ME])
	_cast(e, "Shock", [mine.object_id])
	assert_eq([Play.life(e, 1), Play.life(e, 0), mine.damage_marked], [36, 38, 2])
	_cast(e, "Shock", [wurm.object_id])
	assert_eq(_in(e, GRAVEYARD, 1, ["Craw Wurm"]), [1])


func test_sanctuary_blade() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var blade := Play.put(e, db, 0, BF, "Sanctuary Blade")
	_quiet(e)
	e.interactive_seats = [0]
	_use(e, blade, 0, [bears.object_id], {}, _say(["Red", "R"]))
	assert_eq([_pt(e, bears), blade.chosen_color], [[4, 2], "R"])
	var shock := Play.put(e, db, 1, HAND, "Shock")
	e.priority.give(e.state, 1)
	var r := Play.cast(e, 1, shock, [bears.object_id])
	assert_true(not r.ok or int(e.state.mode) != 0, "protection from red")


## Which of its craft costs is the cards.
func _craft_part(o: GameObject) -> int:
	var ab := Play.ability(o, &"ACTIVATED", 1)
	for i in ab.costs.size():
		if (ab.costs[i] as AbilityCost).kind == &"PART" and str((ab.costs[i] as AbilityCost).part.get("kind", "")) != "exile":
			return i
	return ab.costs.size() - 1


func test_dinosaur_headdress() -> void:
	var e := _game()
	var axe := Play.put(e, db, 0, BF, "Paleontologist's Pick-Axe // Dinosaur Headdress")
	var wurm := Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	bears.summoned_this_turn = false
	e.interactive_seats = [0]
	_use(e, axe, 1, [], {"x": 1, "cost_picks": {str(_craft_part(axe)): [wurm.object_id]}}, func(d: PlayerDecision) -> Variant:
		return bears.object_id if d.candidates.has(bears.object_id) else _say(["Craw Wurm"]).call(d))
	var hat: GameObject = null
	for o in _all_on(e, 0):
		if Query.called(o).contains("Dinosaur Headdress"):
			hat = o
	assert_true(hat != null, "crafted")
	if hat == null:
		return
	assert_eq([hat.attached_to, _pt(e, bears), Query.called(bears)], [bears.object_id, [6, 4], "Craw Wurm"])
	hat.attached_to = 0
	e.sba.check(e)
	assert_eq([_pt(e, bears), Query.called(bears)], [[2, 2], "Grizzly Bears"])


func test_mystic_barrier() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_cast(e, "Mystic Barrier", [], {}, _say(["Left"]))
	var wall := Play.on_battlefield(e, 0, "Mystic Barrier")
	assert_true(wall.marks.has("way"))
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	bears.summoned_this_turn = false
	_hits(e, bears)
	assert_eq(Play.life(e, 1), 38, "with two players the rival is the nearest either way")


func test_peace_talks() -> void:
	var e := _game()
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	var theirs := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	mine.summoned_this_turn = false
	_cast(e, "Peace Talks")
	assert_true(e._legal_attacker_ids(0).is_empty())
	var bolt := Play.put(e, db, 0, HAND, "Shock")
	assert_false(e.legal_actions(0).any(func(a: Variant) -> bool: return a is GameAction and (a as GameAction).object_id == bolt.object_id))
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	theirs.summoned_this_turn = false
	assert_true(e._legal_attacker_ids(1).is_empty())
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(e._legal_attacker_ids(0).has(mine.object_id))
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 38)


func test_fblthp() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Fblthp, Lost on the Range")
	_stack(e, 0, ["Hill Giant", "Craw Wurm"])
	_quiet(e)
	var top := _all_of(e, LIBRARY, 0, "Hill Giant")[0] as GameObject
	var was := _tapped_lands(e, 0)
	_act(e, top, "plot")
	assert_eq([_tapped_lands(e, 0) - was, _exiled(e, 0).size(), _in(e, LIBRARY, 0, ["Hill Giant"])], [4, 1, [0]])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var giant := _exiled(e, 0)[0] as GameObject
	_tap_lands(e, 0)
	var r := Play.cast(e, 0, giant, [], _way(e, giant, "plot"))
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Hill Giant"]), [1])


func test_ninja_teen() -> void:
	var e := _game()
	var teen := Play.put(e, db, 0, BF, "Ninja Teen")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	bears.summoned_this_turn = false
	teen.counters["level"] = 2
	assert_eq([_pt(e, bears), e.has_keyword(bears, "Menace")], [[3, 2], true])
	Play.to_step(e, EngineEnums.Step.DECLARE_ATTACKERS)
	e.submit(_attack_with(e, [bears]))
	Play.to_step(e, EngineEnums.Step.DECLARE_BLOCKERS)
	e.priority.give(e.state, 0)
	var r := Play.cast(e, 0, giant, [], _way(e, giant, "sneak"))
	assert_true(r.ok, r.error)
	Play.resolve(e)
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([_have(e, 0, ["Hill Giant", "Grizzly Bears"]), Play.life(e, 1)], [[1, 0], 35], "1 for the creature that left, 4 from the Giant")


func test_infectious_rage() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_cast(e, "Infectious Rage", [bears.object_id])
	assert_eq(_pt(e, bears), [4, 1])
	_dies(e, bears)
	assert_eq([_pt(e, wurm), _have(e, 0, ["Infectious Rage"])], [[8, 3], [1]])


func test_traveling_plague() -> void:
	var e := _game()
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	_quiet(e)
	_cast(e, "Traveling Plague", [bears.object_id])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_pt(e, bears), [1, 1])
	_next_turn(e, EngineEnums.Step.DRAW)
	var plague := Play.on_battlefield(e, 1, "Traveling Plague")
	assert_eq([_have(e, 1, ["Grizzly Bears"]), plague != null and plague.attached_to == wurm.object_id], [[0], true], "the rival put it on your Wurm")


func _attack_with(e: RulesEngine, who: Array) -> GameAction:
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_ATTACKERS
	a.player_id = e.state.active_player_id
	a.extra = {"attackers": who.map(func(o: GameObject) -> int: return o.object_id)}
	return a


func test_butcher_orgg() -> void:
	var e := _game()
	var orgg := Play.put(e, db, 0, BF, "Butcher Orgg")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var wall := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	orgg.summoned_this_turn = false
	e.interactive_seats = [0]
	var asked := [0]
	assert_eq(Play.combat(e, [orgg], {orgg: wall}, EngineEnums.Step.POSTCOMBAT_MAIN, func(d: PlayerDecision) -> Variant:
		if d.kind != &"DISTRIBUTE":
			return true
		asked[0] += 1
		var a := GameAction.new()
		a.kind = GameAction.Kind.SUBMIT_DECISION
		a.player_id = 0
		a.extra = {"split": {str(bears.object_id): 2, str(FACE): 4}}
		assert_true(e.submit(a).ok)
		return false), "")
	assert_eq([asked[0], Play.life(e, 1), _in(e, GRAVEYARD, 1, ["Grizzly Bears"]), wall.damage_marked], [1, 36, [1], 0])


func test_hollow_warrior() -> void:
	var e := _game()
	var husk := Play.put(e, db, 0, BF, "Hollow Warrior")
	_quiet(e)
	husk.summoned_this_turn = false
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.DECLARE_ATTACKERS)
	var r := e.submit(_attack_with(e, [husk]))
	assert_true(r.ok, r.error)
	assert_true(bears.tapped)
	e = _game()
	husk = Play.put(e, db, 0, BF, "Hollow Warrior")
	_quiet(e)
	husk.summoned_this_turn = false
	Play.to_step(e, EngineEnums.Step.DECLARE_ATTACKERS)
	e.submit(_attack_with(e, [husk]))
	assert_true(e.state.combat == null or (e.state.combat as CombatState).attacker_ids.is_empty(), "nothing to tap")


func test_giant_slug() -> void:
	var e := _game()
	var slug := Play.put(e, db, 0, BF, "Giant Slug")
	_quiet(e)
	e.interactive_seats = [0]
	_use(e, slug, 0)
	assert_false(e.has_keyword(slug, "Landwalk of the chosen type"))
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, _say(["Swamp"]))
	var wall := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.DECLARE_ATTACKERS)
	e.submit(_attack_with(e, [slug]))
	assert_false(e.can_block_attacker(wall.object_id, slug.object_id), "they have a Swamp")


func test_bell_borca() -> void:
	var e := _game()
	var ghost := Play.put(e, db, 0, BF, "Bell Borca, Spectral Sergeant")
	_quiet(e)
	assert_eq(_pt(e, ghost), [0, 5])
	_stack(e, 0, ["Craw Wurm"])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_stack(e, 0, ["Craw Wurm"])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([_pt(e, ghost), _exiled(e, 0).size()], [[6, 5], 1])
	assert_true(e.legal_actions(0).any(func(a: Variant) -> bool: return a is GameAction and (a as GameAction).object_id == (_exiled(e, 0)[0] as GameObject).object_id))
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_pt(e, ghost), [0, 5])


func test_celestial_dawn() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_cast(e, "Celestial Dawn")
	assert_eq(Array(bears.colors_now()), ["W"])
	assert_true(_all_on(e, 0).filter(func(o: GameObject) -> bool: return e._is_land(o)).all(func(o: GameObject) -> bool: return _is(o, {"subtype": "Plains"})))
	_cast(e, "Craw Wurm")
	assert_eq(_have(e, 0, ["Craw Wurm"]), [1], "white mana as any color")
	var stone := Play.put(e, db, 0, BF, "Emerald Medallion")
	assert_true(stone.object_id > 0)
	_tap_lands(e, 0)
	var elf := Play.put(e, db, 0, BF, "Llanowar Elves")
	elf.summoned_this_turn = false
	assert_eq([e.can_afford(0, ManaCost.parse("{G}")), e.can_afford(0, ManaCost.parse("{1}"))], [false, true], "other mana only as colorless")


func test_bewitching_leechcraft() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_cast(e, "Bewitching Leechcraft", [wurm.object_id])
	assert_true(wurm.tapped)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_true(wurm.tapped)
	wurm.counters["+1/+1"] = 1
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([wurm.tapped, _plus(wurm)], [false, 0])


func test_serum_powder() -> void:
	var s := GameSession.new()
	s.start_table_demo(1)
	assert_false(s.use_powder(0), "none in hand")
	var hand: Zone = s.engine.state.zones.get_zone(HAND, 0)
	var one: GameObject = s.engine.state.objects[int(hand.object_ids[0])]
	one.definition = db.definition_for("Serum Powder")
	s.rebuild_view()
	assert_true((s.view.you["hand"] as Array).any(func(c: Dictionary) -> bool: return bool(c.get("powder", false))))
	assert_true(s.use_powder(0))
	assert_eq([s.engine.hand_size(0), s.engine.state.zones.get_zone(EXILE, 0).object_ids.size(), s.engine.state.players[0].mulligan_count, s.engine.library_size(0)], [7, 7, 0, 85])
	s.keep_hand(0)
	assert_eq([s.match_start, s.engine.hand_size(0)], [GameSession.MatchStart.MAIN_GAME, 7], "no card goes to the bottom for it")


func test_swirl_the_mists() -> void:
	var e := _game()
	var knight := Play.put(e, db, 0, BF, "White Knight")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var hawk := Play.put(e, db, 1, BF, "Hypnotic Specter")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Swirl the Mists", [], {}, _say(["Green"]))
	assert_true(e.protected_from(knight, bear), "protection from green now")
	assert_false(e.protected_from(knight, hawk))
	_cast(e, "Doom Blade", [hawk.object_id])
	assert_eq(_in(e, GRAVEYARD, 1, ["Hypnotic Specter"]), [1], "destroy target nongreen creature")
	var blade := Play.put(e, db, 0, HAND, "Doom Blade")
	var r := Play.cast(e, 0, blade, [bear.object_id])
	assert_true(not r.ok or int(e.state.mode) != 0)
	e = _game()
	knight = Play.put(e, db, 0, BF, "White Knight")
	hawk = Play.put(e, db, 1, BF, "Hypnotic Specter")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Swirl the Mists", [], {}, _say(["Green"]))
	assert_false(e.protected_from(knight, hawk))
	e.destroy_permanent(Play.on_battlefield(e, 0, "Swirl the Mists"))
	e.sba.check(e)
	assert_true(e.protected_from(knight, hawk), "as printed again")


func test_torrent_of_lava() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	var theirs := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	wurm.summoned_this_turn = false
	assert_true(_lent_by(e, wurm, "less damage") == null)
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Torrent of Lava"), [], {"x": 4})
	assert_true(r.ok, r.error)
	e.priority.give(e.state, 0)
	assert_true(_lent_by(e, theirs, "less damage") != null)
	var a := _lent_by(e, wurm, "less damage")
	assert_true(a != null)
	r = Play.activate(e, 0, wurm, a)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	e.sba.check(e)
	assert_eq([_have(e, 0, ["Craw Wurm"]), wurm.damage_marked, _have(e, 1, ["Craw Wurm"])], [[1], 3, [0]])


func test_library_of_leng() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Library of Leng")
	Play.put(e, db, 0, HAND, "Craw Wurm")
	_quiet(e)
	e.interactive_seats = [0]
	var asked := [0]
	var pick := func(d: PlayerDecision) -> Variant:
		if d.prompt.contains("on top of"):
			asked[0] += 1
			return true
		return _say(["Craw Wurm"]).call(d)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_they_cast(e, "Raven's Crime", [ME], pick)
	assert_eq([asked[0], _in(e, GRAVEYARD, 0, ["Craw Wurm"]), Query.called(e.state.objects[int(e.state.zones.get_zone(LIBRARY, 0).object_ids[0])])], [1, [0], "Craw Wurm"])
	assert_eq(int(_me(e).turn_facts.get("discarded", 0)), 1, "it was discarded")
	Play.put(e, db, 0, HAND, "Hill Giant")
	_they_cast(e, "Raven's Crime", [ME], func(d: PlayerDecision) -> Variant:
		return false if d.prompt.contains("on top of") else _say(["Hill Giant"]).call(d))
	assert_eq(_in(e, GRAVEYARD, 0, ["Hill Giant"]), [1])


func test_pulmonic_sliver() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Pulmonic Sliver")
	var small := Play.put(e, db, 0, BF, "Muscle Sliver")
	Play.put(e, db, 0, BF, "Blood Artist")
	_quiet(e)
	e.interactive_seats = [0]
	assert_true(e.has_keyword(small, "Flying"))
	_they_cast(e, "Murder", [small.object_id], _take([]))
	assert_eq([_in(e, GRAVEYARD, 0, ["Muscle Sliver"]), Query.called(e.state.objects[int(e.state.zones.get_zone(LIBRARY, 0).object_ids[0])]), Play.life(e, 1)], [[0], "Muscle Sliver", 40], "it didn't die")
	var lung := Play.on_battlefield(e, 0, "Pulmonic Sliver")
	_they_cast(e, "Murder", [lung.object_id], func(d: PlayerDecision) -> Variant: return false if d.prompt.contains("on top of") else (FACE if FACE in d.candidates else null))
	assert_eq([_in(e, GRAVEYARD, 0, ["Pulmonic Sliver"]), Play.life(e, 1)], [[1], 39])


func test_volraths_shapeshifter() -> void:
	var e := _game()
	var it := Play.put(e, db, 0, BF, "Volrath's Shapeshifter")
	Play.put(e, db, 0, HAND, "Serra Angel")
	_quiet(e)
	assert_eq(_pt(e, it), [0, 1])
	e.interactive_seats = [0]
	_use(e, it, 0, [], {}, _say(["Serra Angel"]))
	assert_eq([_pt(e, it), e.has_keyword(it, "Flying"), Query.called(it)], [[4, 4], true, "Serra Angel"])
	Play.put(e, db, 0, HAND, "Shock")
	_use(e, it, _all_abilities(it, "Discard"), [], {}, _say(["Shock"]))
	assert_eq([_pt(e, it), e.has_keyword(it, "Flying"), Query.called(it)], [[0, 1], false, "Volrath's Shapeshifter"])


func test_ashiok() -> void:
	var e := _game()
	var walker := _level(e, "Ashiok, Nightmare Muse", 9)
	for card in ["Craw Wurm", "Hill Giant", "Island"]:
		Play.put(e, db, 1, EXILE, card)
	_quiet(e)
	_use(e, walker, 2)
	assert_eq([_have(e, 0, ["Craw Wurm", "Hill Giant"]), int(walker.counters.get("loyalty", 0))], [[1, 1], 2])
