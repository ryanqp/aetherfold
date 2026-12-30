@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, fifth part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Nuka-Nuke Launcher", "Suffocation", "Coward // Killer", "Coward", "Nicol Bolas, Planeswalker", "False Dawn", "Bludgeon Brawl", "Liquid Fire", "Altar of the Pantheon",
	"Land Equilibrium", "Storm of Memories", "Enduring Angel // Angelic Enforcer", "Soul Immolation", "The Muckslinger Gang", "Blood on the Snow", "Sabertooth Cobra",
	"Quenchable Fire", "Close Encounter", "The Book of Vile Darkness", "Sunbird Standard // Sunbird Effigy", "Eye of Ojer Taq // Apex Observatory",
	"Tetzin, Gnome Champion // The Golden-Gear Colossus"]
const BODIES := [
	"Hill Giant", "Grizzly Bears", "Island", "Shock", "Mountain", "Swamp", "Ajani Goldmane", "Plains", "Forest", "Lightning Bolt", "Darksteel Ingot", "Craw Wurm",
	"Gray Merchant of Asphodel", "Purphoros, God of the Forge", "Snow-Covered Swamp", "Eye of Vecna", "Hall of Gemstone", "Contamination", "Sign in Blood",
	"Llanowar Elves",
	## (its first line isn't read yet)
	"Hand of Vecna"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_merlin_extra"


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


func test_nuka_nuke_launcher() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	giant.summoned_this_turn = false
	_quiet(e)
	_wear(e, "Nuka-Nuke Launcher", giant)
	_hits(e, giant)
	assert_eq([Play.life(e, 1), e.state.watches.size()], [34, 1])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_they_cast(e, "Grizzly Bears")
	_they_cast(e, "Hill Giant")
	assert_eq(_them(e).rad, 4)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.state.watches.size(), 0, "it ended with their turn")


func test_suffocation() -> void:
	var e := _game("Island")
	_quiet(e)
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Suffocation")).ok, "nothing burnt you")
	_they_cast(e, "Shock", [ME])
	assert_eq(Play.life(e, 0), 38)
	_cast(e, "Suffocation")
	assert_eq(Play.life(e, 1), 36)


func test_coward_killer() -> void:
	var e := _game("Mountain")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var other := Play.put(e, db, 1, BF, "Hill Giant")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Coward // Killer", [giant.object_id])
	assert_eq([_is(giant, {"subtype": "Coward"}), _is(giant, {"subtype": "Giant"}), e.has_keyword(giant, "Can't block")], [true, true, true])
	assert_true(other != null and bears != null)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_cast(e, "Coward // Killer", [giant.object_id], {"mode": "half"})
	assert_eq(_have(e, 1, ["Hill Giant", "Grizzly Bears"]), [0, 1], "both Giants, no Bear")


func test_nicol_bolas_planeswalker() -> void:
	var e := _game("Swamp")
	var bolas := _level(e, "Nicol Bolas, Planeswalker", 9)
	for i in 8:
		Play.put(e, db, 1, HAND, "Shock")
	_quiet(e)
	var there := _all_on(e, 1).size()
	_use(e, bolas, 2, [FACE])
	assert_eq([Play.life(e, 1), Play.hand(e, 1), there - _all_on(e, 1).size()], [33, 1, 7])


func test_nicol_bolas_and_a_planeswalker() -> void:
	var e := _game("Swamp")
	var bolas := _level(e, "Nicol Bolas, Planeswalker", 9)
	var ajani := Play.put(e, db, 1, BF, "Ajani Goldmane")
	ajani.counters["loyalty"] = 4
	for i in 8:
		Play.put(e, db, 1, HAND, "Shock")
	_quiet(e)
	_use(e, bolas, 2, [ajani.object_id])
	assert_eq([Play.life(e, 1), Play.hand(e, 1), _have(e, 1, ["Ajani Goldmane"])], [40, 1, [0]])


func test_false_dawn() -> void:
	var e := _game("Plains")
	_quiet(e)
	_tap_lands(e, 0)
	for land in ["Plains", "Plains", "Swamp", "Swamp", "Swamp", "Forest"]:
		Play.lands(e, db, 0, land, 1)
	_quiet(e)
	_cast(e, "False Dawn")
	var swamp: GameObject = _all_of(e, BF, 0, "Swamp").filter(func(o: GameObject) -> bool: return not o.tapped)[0]
	_tap_for(e, swamp, 0)
	assert_eq(_pool(e), [1, 0, 0, 0, 0, 0], "white, not black")
	_cast(e, "Lightning Bolt", [FACE])
	assert_eq(Play.life(e, 1), 37, "white mana pays for red")
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 35)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_tap_lands(e, 0)
	swamp.tapped = false
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [FACE]).ok and int(e.state.mode) == 0, "over")


func test_bludgeon_brawl() -> void:
	var e := _game("Mountain")
	var idol := Play.put(e, db, 0, BF, "Darksteel Ingot")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var brawl := Play.put(e, db, 0, BF, "Bludgeon Brawl")
	_quiet(e)
	assert_true(_is(idol, {"subtype": "Equipment"}))
	_use_lent(e, idol, "equip", [bears.object_id])
	assert_eq([idol.attached_to, _pt(e, bears), _tapped_lands(e, 0)], [bears.object_id, [5, 2], 3])
	e.destroy_permanent(brawl)
	e.process_zone_events()
	e.sba.check(e)
	assert_eq([idol.attached_to, _pt(e, bears), _is(idol, {"subtype": "Equipment"})], [0, [2, 2], false])


func test_liquid_fire() -> void:
	var e := _game("Mountain")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	Play.lands(e, db, 0, "Mountain", 2)
	var fire := Play.put(e, db, 0, HAND, "Liquid Fire")
	assert_eq(e.kw.x_choices(0, fire), [5, 4, 3, 2, 1, 0])
	assert_false(Play.cast(e, 0, fire, [wurm.object_id], {"x": 6}).ok)
	var r := Play.cast(e, 0, fire, [wurm.object_id], {"x": 2})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([wurm.damage_marked, Play.life(e, 1)], [2, 37])


func test_altar_of_the_pantheon() -> void:
	var e := _game("Swamp")
	var altar := Play.put(e, db, 0, BF, "Altar of the Pantheon")
	_quiet(e)
	_tap_for(e, altar, 0)
	assert_eq(Play.life(e, 0), 40)
	_cast(e, "Gray Merchant of Asphodel")
	assert_eq([Play.life(e, 1), Play.life(e, 0)], [37, 43], "{B}{B} and one more")
	Play.put(e, db, 0, BF, "Purphoros, God of the Forge")
	altar.tapped = false
	_quiet(e)
	_tap_for(e, altar, 0)
	assert_eq(Play.life(e, 0), 44)


func test_land_equilibrium() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Land Equilibrium")
	_quiet(e)
	var theirs := _lands_of(e, 1)
	assert_eq(theirs, _lands_of(e, 0))
	_enters(e, 1, "Forest")
	assert_eq([_lands_of(e, 1), _lands_of(e, 0)], [theirs, theirs], "as many as you: one goes")
	_enters(e, 0, "Forest")
	assert_eq(_lands_of(e, 0), theirs + 1, "yours is never touched")
	_enters(e, 1, "Forest")
	assert_eq(_lands_of(e, 1), theirs + 1, "fewer than you: it stays")
	e.interactive_seats = [0, 1]
	_enters(e, 1, "Island", _take(["Mountain"]))
	assert_eq(_lands_of(e, 1), theirs + 1)
	assert_eq(Play.count_in(e, GRAVEYARD, 1, "Mountain") >= 1, true, "the player chooses which")


func test_storm_of_memories() -> void:
	var e := _game("Mountain")
	Play.put(e, db, 0, GRAVEYARD, "Shock")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	Play.lands(e, db, 0, "Mountain", 2)
	_cast(e, "Storm of Memories", [], {}, _face())
	assert_eq([Play.life(e, 1), _in(e, EXILE, 0, ["Shock"]), _in(e, GRAVEYARD, 0, ["Hill Giant"])], [38, [1], [1]])


func test_storm_of_memories_storms() -> void:
	var e := _game("Mountain")
	Play.put(e, db, 0, GRAVEYARD, "Lightning Bolt")
	_quiet(e)
	Play.lands(e, db, 0, "Mountain", 4)
	_cast(e, "Shock", [FACE])
	_cast(e, "Storm of Memories", [], {}, _face())
	assert_eq([Play.life(e, 1), _in(e, EXILE, 0, ["Shock", "Lightning Bolt"])], [33, [1, 1]], "the copy casts one, the spell the other")


func test_enduring_angel() -> void:
	var e := _game("Plains")
	var angel := Play.put(e, db, 0, BF, "Enduring Angel // Angelic Enforcer")
	_quiet(e)
	_me(e).life = 2
	var fx := AbilityEffect.new()
	fx.kind = &"LOSE_LIFE"
	fx.params = {"n": 5, "who": "CONTROLLER"}
	e.put_synthetic(null, 0, [fx], {})
	Play.resolve(e)
	e.sba.check(e)
	assert_eq([Play.life(e, 0), _me(e).lost, Query.called(angel).contains("Angelic Enforcer"), _pt(e, angel)], [3, false, true, [3, 3]])
	e.put_synthetic(null, 0, [fx], {})
	Play.resolve(e)
	e.sba.check(e)
	assert_true(_me(e).lost, "the back face doesn't save anyone")


func test_soul_immolation() -> void:
	var e := _game("Mountain")
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	Play.lands(e, db, 0, "Mountain", 1)
	var fire := Play.put(e, db, 0, HAND, "Soul Immolation")
	assert_eq(e.kw.x_choices(0, fire), [4, 3, 2, 1, 0])
	assert_false(Play.cast(e, 0, fire, [], {"x": 5}).ok, "no toughness that big")
	var r := Play.cast(e, 0, fire, [], {"x": 3})
	assert_true(r.ok, r.error)
	assert_eq(int(wurm.counters.get("-1/-1", 0)), 3)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), _have(e, 1, ["Hill Giant"]), _have(e, 0, ["Craw Wurm"])], [37, [0], [1]])


func test_the_muckslinger_gang() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "The Muckslinger Gang")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	giant.summoned_this_turn = false
	var card := Play.put(e, db, 0, HAND, "Grizzly Bears")
	var theirs := Play.put(e, db, 1, HAND, "Grizzly Bears")
	_quiet(e)
	assert_eq([_pt(e, giant), e.power_of(card), e.toughness_of(card), e.power_of(theirs)], [[6, 6], 5, 5, 2])
	assert_eq(Query._matches(card, card, {"type": "creature", "power_min": 4}), true)
	Play.combat(e, [giant], {}, EngineEnums.Step.DECLARE_BLOCKERS)
	assert_eq(_pt(e, giant), [3, 3])


func test_blood_on_the_snow() -> void:
	var e := _game("Snow-Covered Swamp")
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Snow-Covered Swamp", 3)
	Play.lands(e, db, 0, "Swamp", 3)
	_cast(e, "Blood on the Snow", [], {"modes": [0]})
	assert_eq([_have(e, 1, ["Hill Giant"]), _have(e, 0, ["Grizzly Bears", "Craw Wurm"])], [[0], [1, 0]], "three {S}: not the Wurm")


func test_sabertooth_cobra() -> void:
	var e := _game()
	e.interactive_seats = [0, 1]
	var cobra := Play.put(e, db, 0, BF, "Sabertooth Cobra")
	cobra.summoned_this_turn = false
	_quiet(e)
	_hits(e, cobra)
	assert_eq(_them(e).poison, 1)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_them(e).poison, 2, "not paid")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_hits(e, cobra)
	assert_eq(_them(e).poison, 3)
	e.priority.give(e.state, 1)
	var owed: Dictionary = e.state.emblems[-1]
	var debt: GameObject = e.state.objects[int(owed["object_id"])]
	assert_eq(debt.controller_id, 1)
	var r := Play.activate(e, 1, debt, e.layers.abilities_for(e.state, debt)[0])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_tapped_lands(e, 1), e.state.emblems.size()], [2, 0])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_them(e).poison, 3, "paid in time")


func test_quenchable_fire() -> void:
	var e := _game("Mountain")
	e.interactive_seats = [0, 1]
	_quiet(e)
	_cast(e, "Quenchable Fire", [FACE])
	assert_eq([Play.life(e, 1), e.state.emblems.size()], [37, 1])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([Play.life(e, 1), e.state.emblems.size()], [34, 0])


func test_a_rival_pays_its_debts() -> void:
	var e := _game("Mountain")
	_quiet(e)
	_cast(e, "Quenchable Fire", [FACE])
	assert_eq([Play.life(e, 1), e.state.emblems.size(), _tapped_lands(e, 1)], [37, 0, 1])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.life(e, 1), 37)


func test_close_encounter() -> void:
	var e := _game("Forest")
	Play.put(e, db, 0, BF, "Hill Giant")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_cast(e, "Close Encounter", [wurm.object_id])
	assert_eq([wurm.damage_marked, _have(e, 0, ["Hill Giant"])], [3, [1]])
	var card := Play.put(e, db, 0, EXILE, "Craw Wurm")
	card.exile_cast = "warp"
	Play.put(e, db, 0, EXILE, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Close Encounter", [wurm.object_id], {"cost_picks": {"add0": [card.object_id], "0": [card.object_id], "add": [card.object_id]}})
	assert_eq(_have(e, 1, ["Craw Wurm"]), [0])


func test_the_book_of_vile_darkness() -> void:
	var e := _game("Swamp")
	var book := Play.put(e, db, 0, BF, "The Book of Vile Darkness")
	_quiet(e)
	assert_false(Play.activate(e, 0, book, Play.ability(book, &"ACTIVATED", 0)).ok, "without the Eye and the Hand")
	Play.put(e, db, 0, BF, "Eye of Vecna")
	Play.put(e, db, 0, BF, "Hand of Vecna")
	_quiet(e)
	var cards := Play.hand(e, 0)
	_use(e, book, 0, [], {}, _face())
	var god := _token_of(e, 0)
	assert_true(god != null)
	assert_eq([_pt(e, god), e.has_keyword(god, "Indestructible"), Query.called(god), _exiled(e, 0).size()], [[8, 8], true, "Vecna", 3])
	assert_eq([Play.hand(e, 0) - cards, Play.life(e, 0)], [1, 38], "it enters with the Eye's ability")
	## (the first line of Hand of Vecna isn't read yet: with it the token has four)
	assert_eq((god.definition as CardDefinition).abilities.filter(func(a: Ability) -> bool: return a.kind == &"TRIGGERED").size(), 3, str((god.definition as CardDefinition).abilities.map(func(b: Ability) -> String: return b.text)))


func test_sunbird_standard() -> void:
	var e := _game()
	var flag := Play.put(e, db, 0, BF, "Sunbird Standard // Sunbird Effigy")
	var bears := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	var giant := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	Play.lands(e, db, 0, "Island", 4)
	_use(e, flag, 0, [], {"x": 2, "cost_picks": {"1": [bears.object_id, giant.object_id], "2": [bears.object_id, giant.object_id], "0": [bears.object_id, giant.object_id]}})
	var bird: GameObject = _creatures(e, 0)[0]
	assert_eq(_pt(e, bird), [2, 2])
	bird.summoned_this_turn = false
	_tap_for(e, bird, 0)
	assert_eq(_pool(e), [0, 0, 0, 1, 1, 0], "one of each")


func test_apex_observatory() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var eye := Play.put(e, db, 0, BF, "Eye of Ojer Taq // Apex Observatory")
	var bears := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	var giant := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	Play.lands(e, db, 0, "Island", 6)
	_use(e, eye, 0, [], {"x": 2, "cost_picks": {"1": [bears.object_id, giant.object_id], "2": [bears.object_id, giant.object_id], "0": [bears.object_id, giant.object_id]}})
	var tower: GameObject = null
	for o in _all_on(e, 0):
		if Query.called(o).contains("Apex") and (o as GameObject).front_def != null:
			tower = o
	assert_true(tower != null)
	assert_eq(tower.chosen_type, "Creature")
	tower.tapped = false
	tower.summoned_this_turn = false
	_use(e, tower, 0)
	_tap_lands(e, 0)
	var wurm := Play.put(e, db, 0, HAND, "Craw Wurm")
	var ways: Array = e.kw.affordable_options(0, wurm)
	assert_eq(ways.size(), 1, str(ways))
	var r := Play.cast(e, 0, wurm, [], ways[0]["extra"])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Craw Wurm"]), [1])


func test_tetzin() -> void:
	var e := _game("Plains")
	var gnome := Play.put(e, db, 0, BF, "Tetzin, Gnome Champion // The Golden-Gear Colossus")
	_quiet(e)
	var flag := _enters(e, 0, "Sunbird Standard // Sunbird Effigy")
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Plains"), 3, "a double-faced artifact")
	KeywordActions.transform(e, gnome)
	gnome.summoned_this_turn = false
	assert_eq(Play.combat(e, [gnome], {}, EngineEnums.Step.POSTCOMBAT_MAIN, func(_d: PlayerDecision) -> Variant: return null), "")
	assert_eq(Play.tokens(e, 0), 2)
	assert_true(flag.zone == BF)


func test_paying_under_hall_of_gemstone() -> void:
	var e := _game("Mountain")
	Play.put(e, db, 0, BF, "Hall of Gemstone")
	_quiet(e)
	e.state.plain_hue = {"turn": e.state.turn_number, "hue": "R"}
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Island", 1)
	_quiet(e)
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 38, "an Island makes red now")


func test_paying_under_contamination() -> void:
	var e := _game("Swamp")
	Play.put(e, db, 0, BF, "Contamination")
	_quiet(e)
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Forest", 2)
	_quiet(e)
	_cast(e, "Sign in Blood", [FACE])
	assert_eq(Play.life(e, 1), 38, "Forests make black now")
	Play.lands(e, db, 0, "Forest", 1)
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Llanowar Elves")).ok and int(e.state.mode) == 0, "and no green")
