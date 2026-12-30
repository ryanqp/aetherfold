@tool
extends McpTestSuite
## The rules of HeronWords, HeronEffects and their neighbours on real cards, first part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Beamsplitter Mage", "Frodo, Sauron's Bane", "Guardian Beast", "Icingdeath, Frost Tyrant", "Lavabrink Floodgates", "Magnanimous Magistrate", "Mirror March",
	"Mysterious Limousine", "Overseer of Vault 76", "Sarulf, Realm Eater", "Splintering Wind", "Swarmyard Massacre", "The Wedding of River Song",
	"Arna Kennerüd, Skycaptain", "Curse of Misfortunes", "Faramir, Prince of Ithilien", "Froghemoth", "In Search of Greatness", "Leori, Sparktouched Hunter",
	"Mirrorwing Dragon", "Neheb, Dreadhorde Champion", "Rejoin the Fight", "Sen Triplets", "T'Pring, Never Parted", "Turf War", "Wheel of Potential"]
const BODIES := [
	"Grizzly Bears", "Hill Giant", "Giant Growth", "Lifelink", "Rod of Ruin", "Confiscate", "Craw Wurm", "Vigilance", "Elite Vanguard", "Glorious Anthem", "Holy Strength",
	"Curse of Death's Hold", "Shock", "Divination", "Forest", "Fire Elemental", "Jace Beleren", "Island", "Mountain", "Plains", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_heron_lines"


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


func test_beamsplitter_mage() -> void:
	var e := _game()
	var mage := Play.put(e, db, 0, BF, "Beamsplitter Mage")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Giant Growth", [mage.object_id], {}, _take(["Grizzly Bears"]))
	assert_eq([_pt(e, mage), _pt(e, bears), _pt(e, giant)], [[5, 5], [5, 5], [3, 3]])


func test_frodo() -> void:
	var e := _game()
	var frodo := Play.put(e, db, 0, BF, "Frodo, Sauron's Bane")
	_quiet(e)
	_use(e, frodo, 1)
	assert_true(not e.layers.has_subtype(e.state, frodo, "Rogue"), "he isn't a Scout yet")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_use(e, frodo, 0)
	assert_eq([_pt(e, frodo), e.has_keyword(frodo, "Lifelink"), e.layers.has_subtype(e.state, frodo, "Scout")], [[2, 3], true, true])
	_use(e, frodo, 1)
	assert_eq([e.layers.has_subtype(e.state, frodo, "Rogue"), e.layers.has_subtype(e.state, frodo, "Scout")], [true, false])
	assert_eq(Play.combat(e, [frodo], {}), "")
	assert_eq([Play.life(e, 1), _me(e).ring_level, _them(e).lost], [38, 1, false], "the Ring tempts you")
	_me(e).ring_level = 4
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [frodo], {}), "")
	assert_true(_them(e).lost, "and the fourth time it's over")


func test_guardian_beast() -> void:
	var e := _game()
	var beast := Play.put(e, db, 0, BF, "Guardian Beast")
	var rod := Play.put(e, db, 0, BF, "Rod of Ruin")
	_quiet(e)
	e.destroy_permanent(rod)
	assert_eq(_have(e, 0, ["Rod of Ruin"]), [1])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var r := Play.cast(e, 1, Play.put(e, db, 1, HAND, "Confiscate"), [rod.object_id], {})
	assert_true(not r.ok or rod.controller_id == 0, "it can't be enchanted, so it can't be aimed at")
	assert_eq([_in(e, GRAVEYARD, 1, ["Confiscate"]), _have(e, 1, ["Confiscate", "Rod of Ruin"])], [[0], [0, 0]])
	beast.tapped = true
	e.destroy_permanent(rod)
	assert_eq(_have(e, 0, ["Rod of Ruin"]), [0], "a tapped Beast guards nothing")


func test_icingdeath() -> void:
	var e := _game()
	var dragon := Play.put(e, db, 0, BF, "Icingdeath, Frost Tyrant")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_dies(e, dragon)
	var tongue := _named_token(e, 0, "Icingdeath, Frost Tongue")
	assert_true(tongue != null, "the token has its own name")
	if tongue == null:
		return
	_use(e, tongue, 0, [bears.object_id])
	assert_eq(_pt(e, bears), [4, 2])
	assert_eq(Play.combat(e, [bears], {}), "")
	assert_eq([giant.tapped, Play.life(e, 1)], [true, 36])


func test_lavabrink_floodgates() -> void:
	var e := _game()
	var gates := Play.put(e, db, 0, BF, "Lavabrink Floodgates")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	gates.counters["doom"] = 2
	e.interactive_seats = [0]
	## (the bot leaves it alone in its own upkeep)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(int(gates.counters.get("doom", 0)), 2)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, _say(["Put a doom counter"]))
	assert_eq([_have(e, 0, ["Lavabrink Floodgates", "Grizzly Bears"]), _have(e, 1, ["Craw Wurm"])], [[0, 0], [0]])


func test_magnanimous_magistrate() -> void:
	var e := _game()
	var judge := Play.put(e, db, 0, BF, "Magnanimous Magistrate")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	assert_eq(int(judge.counters.get("reprieve", 0)), 5)
	_dies(e, giant)
	assert_eq([_have(e, 0, ["Hill Giant"]), int(judge.counters.get("reprieve", 0))], [[1], 1])
	_dies(e, Play.on_battlefield(e, 0, "Hill Giant"))
	assert_eq([_have(e, 0, ["Hill Giant"]), int(judge.counters.get("reprieve", 0))], [[0], 1], "one is too few for a Giant")


func test_mirror_march() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Mirror March")
	_quiet(e)
	var most := 0
	for i in 12:
		e.state.rng.setup(i * 977 + 3)
		Play.put(e, db, 0, BF, "Grizzly Bears")
		e.process_zone_events()
		Play.resolve(e)
		most = maxi(most, Play.tokens(e, 0))
	assert_true(most >= 2, "some flips are won: %d" % most)
	assert_true(e.has_keyword(_token(e, 0), "Haste"), "they have haste")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0)


func test_mysterious_limousine() -> void:
	var e := _game()
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Mysterious Limousine", [], {}, _take(["Grizzly Bears"]))
	assert_eq(_have(e, 1, ["Grizzly Bears", "Hill Giant"]), [0, 1], str(bears.object_id))
	var car := Play.on_battlefield(e, 0, "Mysterious Limousine")
	Play.put(e, db, 0, BF, "Craw Wurm")
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_crew(e, car)
	assert_eq(Play.combat(e, [car], {}, EngineEnums.Step.DECLARE_BLOCKERS, _take(["Hill Giant"])), "")
	assert_eq(_have(e, 1, ["Grizzly Bears", "Hill Giant"]), [1, 0], "the first one is let out")
	_dies(e, car)
	assert_eq(_have(e, 1, ["Grizzly Bears", "Hill Giant"]), [1, 1], str(giant.object_id))


func test_overseer_of_vault_76() -> void:
	var e := _game()
	var seer := Play.put(e, db, 0, BF, "Overseer of Vault 76")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	seer.counters["quest"] = 2
	bears.counters["quest"] = 1
	e.interactive_seats = [0]
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT, _no())
	Play.resolve(e, _no())
	assert_eq([_plus(bears), int(seer.counters["quest"])], [0, 2])
	_my_turn(e, EngineEnums.Step.BEGIN_COMBAT, _yes())
	Play.resolve(e, _yes())
	assert_eq([_plus(bears), _plus(seer), e.has_keyword(bears, "Vigilance"), seer.counters.has("quest"), bears.counters.has("quest")], [1, 1, true, false, false])


func test_sarulf() -> void:
	var e := _game()
	var wolf := Play.put(e, db, 0, BF, "Sarulf, Realm Eater")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Rod of Ruin")
	var prey := Play.put(e, db, 1, BF, "Elite Vanguard")
	Play.put(e, db, 1, BF, "Glorious Anthem")
	_quiet(e)
	_dies(e, prey)
	assert_eq(_plus(wolf), 1)
	wolf.counters["+1/+1"] = 3
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_plus(wolf), _have(e, 0, ["Sarulf, Realm Eater", "Grizzly Bears", "Hill Giant"]), _have(e, 1, ["Rod of Ruin", "Glorious Anthem"]), _lands_of(e, 1)],
		[0, [1, 0, 1], [1, 0], 20])


func test_splintering_wind() -> void:
	var e := _game()
	var wind := Play.put(e, db, 0, BF, "Splintering Wind")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_use(e, wind, 0, [giant.object_id])
	var bit := _token(e, 0)
	assert_eq([giant.damage_marked, _pt(e, bit), e.has_keyword(bit, "Flying")], [1, [1, 1], true])
	_dies(e, bit)
	assert_eq([Play.life(e, 0), giant.damage_marked], [39, 2])
	_use(e, wind, 0, [giant.object_id])
	e.interactive_seats = [0]
	_my_turn(e, EngineEnums.Step.DRAW, _no())
	assert_eq([Play.tokens(e, 0), Play.life(e, 0)], [0, 38], "not paying the cumulative upkeep")


func test_swarmyard_massacre() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_cast(e, "Swarmyard Massacre")
	assert_eq([Play.tokens(e, 0), _pt(e, _token(e, 0)), _pt(e, wurm), _have(e, 1, ["Grizzly Bears"]), _pt(e, Play.on_battlefield(e, 0, "Hill Giant"))],
		[2, [1, 1], [4, 2], [0], [1, 1]])


func test_wedding_of_river_song() -> void:
	var e := _game()
	Play.put(e, db, 0, HAND, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	## (its own Time travel then takes a counter off, or puts one on: it's asked)
	_cast(e, "The Wedding of River Song", [FACE], {}, _take(["Hill Giant"]))
	var gone := _exiled(e, 0).filter(func(o: GameObject) -> bool: return Query.called(o) == "Hill Giant")
	assert_eq([gone.size(), Play.hand(e, 0), Play.hand(e, 1)], [1, 2, 2])
	if not gone.is_empty():
		var n := int((gone[0] as GameObject).counters.get("time", 0))
		assert_true(n in [3, 4, 5], "time counters: %d" % n)
		_my_turn(e, EngineEnums.Step.DRAW, _no())
		assert_eq(int((gone[0] as GameObject).counters.get("time", 0)), n - 1, "it's suspended: one comes off in your upkeep")
	assert_eq(e.can_play_from_exile(0, gone[0]) if not gone.is_empty() else false, false)


func test_arna_kennerud() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Arna Kennerüd, Skycaptain")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_wear(e, "Holy Strength", bears)
	_quiet(e)
	bears.counters["+1/+1"] = 2
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq([_plus(bears), Play.tokens(e, 0), _pt(e, bears)], [4, 1, [8, 10]], "a second Holy Strength")


func test_curse_of_misfortunes() -> void:
	var e := _game()
	var curse := Play.put(e, db, 0, BF, "Curse of Misfortunes")
	curse.attached_to = FACE
	for card in ["Curse of Misfortunes", "Curse of Death's Hold"]:
		Play.put(e, db, 0, LIBRARY, card)
	_quiet(e)
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_have(e, 0, ["Curse of Misfortunes", "Curse of Death's Hold"]), Play.on_battlefield(e, 0, "Curse of Death's Hold").attached_to if _have(e, 0, ["Curse of Death's Hold"]) == [1] else 0],
		[[1, 1], FACE], "not one that's there already")


func test_faramir() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Faramir, Prince of Ithilien")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	var hand := Play.hand(e, 0)
	_next_turn(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.hand(e, 0) - hand, Play.tokens(e, 0)], [1, 0], "left alone: a card")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	hand = Play.hand(e, 0)
	bears.summoned_this_turn = false
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.POSTCOMBAT_MAIN, Callable(), {}), "")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.hand(e, 0) - hand, Play.tokens(e, 0)], [0, 3], "attacked: three Soldiers")


func test_froghemoth() -> void:
	var e := _game()
	var frog := Play.put(e, db, 0, BF, "Froghemoth")
	for card in ["Grizzly Bears", "Hill Giant", "Shock", "Divination", "Forest", "Craw Wurm"]:
		Play.put(e, db, 1, GRAVEYARD, card)
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [frog], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _take(["Grizzly Bears", "Hill Giant", "Shock", "Divination"])), "")
	var out := _exiled(e, 1).size()
	var beasts := _exiled(e, 1).filter(func(o: GameObject) -> bool: return (o.definition as CardDefinition).is_creature()).size()
	assert_eq([out, _plus(frog), Play.life(e, 0)], [4, beasts, 40 + 4 - beasts])


func test_in_search_of_greatness() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "In Search of Greatness")
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 0, HAND, "Fire Elemental")
	Play.put(e, db, 0, HAND, "Craw Wurm")
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.DRAW, _yes())
	assert_eq([_have(e, 0, ["Fire Elemental", "Craw Wurm", "Grizzly Bears"]), _tapped(e)], [[1, 0, 0], 0], "exactly five")


func test_leori() -> void:
	var e := _game()
	var leori := Play.put(e, db, 0, BF, "Leori, Sparktouched Hunter")
	var jace := _level(e, "Jace Beleren", 5)
	_quiet(e)
	assert_eq(Play.combat(e, [leori], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	var hand := Play.hand(e, 0)
	_use(e, jace, 0)
	assert_eq([Play.hand(e, 0) - hand, int(jace.counters["loyalty"])], [2, 7], "copied once")


func test_mirrorwing_dragon() -> void:
	var e := _game()
	var dragon := Play.put(e, db, 0, BF, "Mirrorwing Dragon")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_they_cast(e, "Giant Growth", [dragon.object_id])
	assert_eq([_pt(e, dragon), _pt(e, bears), _pt(e, giant)], [[7, 8], [2, 2], [6, 6]], "the caster's own creatures get the copies")
	_cast(e, "Giant Growth", [dragon.object_id])
	assert_eq([_pt(e, dragon), _pt(e, bears), _pt(e, giant)], [[10, 11], [5, 5], [6, 6]])


func test_neheb() -> void:
	var e := _game()
	var neheb := Play.put(e, db, 0, BF, "Neheb, Dreadhorde Champion")
	for card in ["Shock", "Forest", "Hill Giant"]:
		Play.put(e, db, 0, HAND, card)
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [neheb], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _take(["Forest"])), "")
	var bin := Play.count_in(e, GRAVEYARD, 0, "Forest") + Play.count_in(e, GRAVEYARD, 0, "Shock") + Play.count_in(e, GRAVEYARD, 0, "Hill Giant")
	assert_eq([bin >= 1, Play.hand(e, 0), _pool(e)[3]], [true, 3, bin], "the red mana stays")


func test_rejoin_the_fight() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Rejoin the Fight")
	assert_eq([_have(e, 0, ["Grizzly Bears", "Craw Wurm"]), Play.count_in(e, GRAVEYARD, 0, "Island")], [[1, 0], 3], "the rival gives you the worse one")


func test_sen_triplets() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Sen Triplets")
	for card in ["Grizzly Bears", "Forest", "Shock"]:
		Play.put(e, db, 1, HAND, card)
	_quiet(e)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(OracleIr.FixedWords.shown_hand(e, 1), "their hand lies open")
	var bears: GameObject = _all_of(e, HAND, 1, "Grizzly Bears")[0]
	var forest: GameObject = _all_of(e, HAND, 1, "Forest")[0]
	var shock: GameObject = _all_of(e, HAND, 1, "Shock")[0]
	var legal := e.legal_actions(0).filter(func(a: GameAction) -> bool: return a.object_id in [bears.object_id, forest.object_id, shock.object_id]).size()
	assert_true(legal >= 3, "all three are offered: %d" % legal)
	var r := e.submit(Fixtures.play_land(0, forest.object_id))
	assert_true(r.ok, r.error)
	r = Play.cast(e, 0, bears, [], {})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	r = Play.cast(e, 0, shock, [FACE], {})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _lands_of(e, 0), Play.life(e, 1), _in(e, GRAVEYARD, 1, ["Shock"]), Play.hand(e, 1)], [[1], 21, 38, [1], 1], "Shock ends in its owner's graveyard")
	Play.put(e, db, 1, HAND, "Shock")
	e.priority.give(e.state, 1)
	r = Play.cast(e, 1, _all_of(e, HAND, 1, "Shock")[0], [TargetingManager.PLAYER_ID_BASE], {})
	assert_true(not r.ok, "they can't cast anything")


func test_tpring() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	var hand := Play.hand(e, 0)
	_cast(e, "T'Pring, Never Parted", [], {}, _take(["Craw Wurm", "Hill Giant"]))
	assert_eq([wurm.damage_marked, _have(e, 1, ["Hill Giant"]), Play.hand(e, 0) - hand], [3, [0], 1], str(giant.object_id))


func test_turf_war() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Turf War")
	var marked := _all_on(e, 1).filter(func(o: GameObject) -> bool: return int(o.counters.get("contested", 0)) > 0)
	assert_eq([marked.size(), _all_on(e, 0).filter(func(o: GameObject) -> bool: return int(o.counters.get("contested", 0)) > 0).size()], [1, 1])
	(marked[0] as GameObject).tapped = true
	assert_eq(Play.combat(e, [bears], {}), "")
	assert_eq([(marked[0] as GameObject).controller_id, (marked[0] as GameObject).tapped, _lands_of(e, 1)], [0, false, 19])


func test_wheel_of_potential() -> void:
	var e := _game()
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	Play.put(e, db, 1, HAND, "Hill Giant")
	_quiet(e)
	_me(e).energy = 6
	e.interactive_seats = [0]
	_cast(e, "Wheel of Potential", [], {}, func(d: PlayerDecision) -> Variant:
		if d.kind == &"OPTIONAL_YES_NO":
			return true
		return 7 if d.candidates.has(7) or d.candidates.any(func(c: Variant) -> bool: return c is Dictionary and int((c as Dictionary).get("value", -1)) == 7) else null)
	assert_eq([Play.hand(e, 0), Play.hand(e, 1), _me(e).energy, _in(e, EXILE, 0, ["Grizzly Bears"])], [7, 7, 2, [1]])
	var bears: GameObject = _all_of(e, EXILE, 0, "Grizzly Bears")[0]
	assert_true(e.can_play_from_exile(0, bears), "seven paid: yours may be played")
	assert_true(not e.can_play_from_exile(0, _all_of(e, EXILE, 1, "Hill Giant")[0]), "not theirs")


func _all_on(e: RulesEngine, pid: int) -> Array:
	return Array(e.state.zones.get_zone(BF, 0).object_ids).map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool: return o.controller_id == pid)
