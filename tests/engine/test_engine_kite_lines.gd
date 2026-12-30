@tool
extends McpTestSuite
## The rules of KiteWords/KiteEffects on real cards, first part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Truth or Tale", "Durnan of the Yawning Portal", "Breach the Multiverse", "Dance with Calamity", "Demonlord Belzenlok", "Grell Philosopher", "Sandstalker Moloch",
	"Legion's End", "Tahngarth, First Mate", "Helmut Zemo, Mastermind", "Next of Kin", "Robber of the Rich", "Sudden Salvation", "Curse of Hospitality", "Dewdrop Cure",
	"Juxtapose", "Memories Returning", "Alania, Divergent Storm", "Etrata, the Silencer", "Gandalf of the Secret Fire", "Systems Override", "Feather, Radiant Arbiter",
	"Goblin Welder", "Neyam Shai Murad", "Echoing Assault", "Gogo, Mysterious Mime", "Iroh, Tea Master", "Mirror-Mad Phantasm", "Soul Burn", "Vraska, the Silencer",
	"Super-Adaptoid", "Satya, Aetherflux Genius", "Wand of Ith", "Gift of Perfection", "Infinite Authority"]
const BODIES := [
	"Craw Wurm", "Shock", "Grizzly Bears", "Hill Giant", "Forest", "Island", "Serra Angel", "Phyrexian", "Prodigal Sorcerer", "Rod of Ruin", "Think Twice", "Elvish Mystic",
	"Giant Growth", "Darksteel Colossus", "Ornithopter", "Treasure", "Wall of Wood", "Mountain", "Plains", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_kite_lines"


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


func test_truth_or_tale() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Craw Wurm", "Shock", "Grizzly Bears", "Hill Giant", "Forest"])
	_cast(e, "Truth or Tale")
	assert_eq([Play.hand(e, 0), e.state.zones.get_zone(LIBRARY, 0).object_ids.size(), _in(e, GRAVEYARD, 0, ["Truth or Tale"])], [1, 14, [1]], "one card kept, four on the bottom")


func test_durnan() -> void:
	var e := _game()
	var durnan := Play.put(e, db, 0, BF, "Durnan of the Yawning Portal")
	_quiet(e)
	_stack(e, 0, ["Shock", "Craw Wurm", "Forest", "Island"])
	_hits(e, durnan)
	var wurm: GameObject = _all_of(e, EXILE, 0, "Craw Wurm")[0]
	var before := _tapped(e)
	var r := Play.cast(e, 0, wurm)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Craw Wurm"]), _tapped(e) - before], [[1], 5], "undaunted: one less with one opponent")


func test_breach_the_multiverse() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Serra Angel", "Shock"])
	_stack(e, 1, ["Hill Giant", "Craw Wurm"])
	_cast(e, "Breach the Multiverse")
	assert_eq([_have(e, 0, ["Serra Angel", "Craw Wurm"]), e.state.zones.get_zone(GRAVEYARD, 1).object_ids.size()], [[1, 1], 9])
	assert_true(e.layers.has_subtype(e.state, Play.on_battlefield(e, 0, "Craw Wurm"), "Phyrexian"))


func test_dance_with_calamity() -> void:
	for row in [[2, 2, 0], [3, 0, 3]]:
		var e := _game("Serra Angel")
		e.interactive_seats = [0]
		_quiet(e)
		var asked := [0]
		_cast(e, "Dance with Calamity", [], {}, func(d: PlayerDecision) -> Variant:
			if d.prompt.begins_with("Exile the top card"):
				asked[0] += 1
				return asked[0] <= row[0]
			return null)
		assert_eq([_have(e, 0, ["Serra Angel"]), _exiled(e, 0).size()], [[row[1]], row[2]], "%d cards of mana value 5" % row[0])


func test_demonlord_belzenlok() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Forest", "Craw Wurm", "Island", "Serra Angel", "Shock", "Craw Wurm"])
	_cast(e, "Demonlord Belzenlok")
	assert_eq([_in(e, HAND, 0, ["Craw Wurm", "Serra Angel", "Shock"]), Play.life(e, 0), _exiled(e, 0).size()], [[1, 1, 1], 37, 2])


func test_grell_philosopher() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Prodigal Sorcerer")
	var rod := Play.put(e, db, 1, BF, "Rod of Ruin")
	_quiet(e)
	_cast(e, "Grell Philosopher", [], {}, _say(["Rod of Ruin"]))
	var grell := Play.on_battlefield(e, 0, "Grell Philosopher")
	assert_true(rod != null and grell != null)
	grell.summoned_this_turn = false
	var acts: Array = e.layers.abilities_for(e.state, grell).filter(func(a: Variant) -> bool: return (a as Ability).kind == &"ACTIVATED")
	assert_eq(acts.size(), 1, "the Rod's ability")
	var r := Play.activate(e, 0, grell, acts[0], [FACE])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39)


func test_sandstalker_moloch() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Shock", "Craw Wurm", "Island"])
	_cast(e, "Sandstalker Moloch")
	assert_eq(_in(e, HAND, 0, ["Craw Wurm"]), [0], "nobody cast anything blue or black")
	_they_cast(e, "Think Twice")
	_cast(e, "Sandstalker Moloch")
	assert_eq(_in(e, HAND, 0, ["Craw Wurm"]), [1])


func test_legions_end() -> void:
	var e := _game()
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, HAND, "Grizzly Bears")
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Legion's End", [bears.object_id])
	assert_eq([_exiled(e, 1).size(), _have(e, 1, ["Grizzly Bears"]), _have(e, 0, ["Grizzly Bears"]), Play.hand(e, 1)], [4, [0], [1], 1])


func test_tahngarth_first_mate() -> void:
	var e := _game()
	var mate := Play.put(e, db, 0, BF, "Tahngarth, First Mate")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	mate.tapped = true
	e.interactive_seats = [0]
	Play.to_step(e, EngineEnums.Step.END)
	mate.tapped = true
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.DECLARE_BLOCKERS, _no()), "")
	assert_eq(mate.controller_id, 0, "only if you want to")


func test_helmut_zemo() -> void:
	var e := _game()
	var zemo := Play.put(e, db, 0, BF, "Helmut Zemo, Mastermind")
	var shock := Play.put(e, db, 0, GRAVEYARD, "Shock")
	_quiet(e)
	assert_eq(Play.combat(e, [zemo], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _face(["Shock"])), "")
	assert_eq([_plus(zemo), _in(e, EXILE, 0, ["Shock"])], [1, [1]], str(shock.object_id))


func test_next_of_kin() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	_wear(e, "Next of Kin", wurm)
	Play.put(e, db, 0, HAND, "Serra Angel")
	_quiet(e)
	_dies(e, wurm)
	assert_eq(_have(e, 0, ["Serra Angel", "Next of Kin"]), [1, 0])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	var kin := Play.on_battlefield(e, 0, "Next of Kin")
	assert_true(kin != null, "back at the end step")
	assert_eq(kin.attached_to, Play.on_battlefield(e, 0, "Serra Angel").object_id)


func test_robber_of_the_rich() -> void:
	var e := _game()
	var robber := Play.put(e, db, 0, BF, "Robber of the Rich")
	for _i in 3:
		Play.put(e, db, 1, HAND, "Island")
	_quiet(e)
	_stack(e, 1, ["Hill Giant"])
	_hits(e, robber)
	var giant: GameObject = _all_of(e, EXILE, 1, "Hill Giant")[0]
	assert_true(e.can_play_from_exile(0, giant), "you attacked with a Rogue this turn")
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_false(e.can_play_from_exile(0, giant), "not before you attack with one again")


func test_sudden_salvation() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	e.destroy_permanent(giant)
	e.destroy_permanent(bears)
	e.sba.check(e)
	var ids := [_all_of(e, GRAVEYARD, 1, "Hill Giant")[0].object_id, _all_of(e, GRAVEYARD, 0, "Grizzly Bears")[0].object_id]
	var before := Play.hand(e, 0)
	_cast(e, "Sudden Salvation", ids)
	assert_eq([_have(e, 1, ["Hill Giant"]), _have(e, 0, ["Grizzly Bears"]), Play.hand(e, 0) - before], [[1], [1], 1], "a card for the one opponent")
	assert_true(Play.on_battlefield(e, 1, "Hill Giant").tapped)


func test_curse_of_hospitality() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_stack(e, 1, ["Craw Wurm"])
	_cast(e, "Curse of Hospitality", [FACE])
	_hits(e, giant)
	var wurm: GameObject = _all_of(e, EXILE, 1, "Craw Wurm")[0]
	assert_true(e.can_play_from_exile(0, wurm))
	var r := Play.cast(e, 0, wurm)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Craw Wurm"]), [1], "any color of mana will do")


func test_dewdrop_cure() -> void:
	var e := _game()
	var ids := []
	for _i in 3:
		ids.append(Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears").object_id)
	_quiet(e)
	_cast(e, "Dewdrop Cure", ids, {"gift": true})
	assert_eq([_have(e, 0, ["Grizzly Bears"]), Play.hand(e, 1)], [[3], 1])
	var more := []
	for _i in 2:
		more.append(Play.put(e, db, 0, GRAVEYARD, "Elvish Mystic").object_id)
	_cast(e, "Dewdrop Cure", more)
	assert_eq([_have(e, 0, ["Elvish Mystic"]), Play.hand(e, 1)], [[2], 1])


func test_juxtapose() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Craw Wurm")
	Play.put(e, db, 1, BF, "Elvish Mystic")
	Play.put(e, db, 1, BF, "Rod of Ruin")
	_quiet(e)
	_cast(e, "Juxtapose", [FACE])
	assert_eq([_have(e, 0, ["Craw Wurm", "Grizzly Bears", "Hill Giant", "Rod of Ruin"]), _have(e, 1, ["Hill Giant", "Elvish Mystic", "Rod of Ruin"])], [[1, 1, 0, 0], [1, 1, 1]], "no artifact of yours: nothing to trade there")


func test_memories_returning() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Craw Wurm", "Shock", "Serra Angel", "Hill Giant", "Forest"])
	_cast(e, "Memories Returning")
	assert_eq([Play.hand(e, 0), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [3, 12])


func test_alania() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Alania, Divergent Storm")
	_quiet(e)
	_cast(e, "Shock", [FACE], {}, _take())
	assert_eq([Play.life(e, 1), Play.hand(e, 1)], [36, 1], "the first instant: copied")
	_cast(e, "Shock", [FACE], {}, _take())
	assert_eq([Play.life(e, 1), Play.hand(e, 1)], [34, 1], "not the second")


func test_etrata() -> void:
	var e := _game()
	var etrata := Play.put(e, db, 0, BF, "Etrata, the Silencer")
	Play.put(e, db, 1, BF, "Craw Wurm")
	for n in ["Hill Giant", "Grizzly Bears"]:
		Play.put(e, db, 1, EXILE, n).counters["hit"] = 1
	_quiet(e)
	_hits(e, etrata)
	assert_eq([_in(e, LIBRARY, 0, ["Etrata, the Silencer"]), Array(e.state.winners)], [[1], [0]], "the third one")


func test_gandalf_of_the_secret_fire() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Gandalf of the Secret Fire")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_meanwhile(e, "Shock", [FACE])
	var shock: GameObject = _all_of(e, EXILE, 0, "Shock")[0]
	assert_eq([Play.life(e, 1), int(shock.counters.get("time", 0))], [38, 3])
	for _i in 3:
		_next_turn(e, EngineEnums.Step.DRAW)
		_next_turn(e, EngineEnums.Step.UPKEEP, _face())
	assert_true(int(shock.counters.get("time", 0)) < 3 or Play.life(e, 1) < 38, "it's suspended")


func test_systems_override() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	giant.tapped = true
	_quiet(e)
	_cast(e, "Systems Override", [giant.object_id])
	assert_eq([giant.controller_id, giant.tapped, e.has_keyword(giant, "Haste"), giant.counters.get("charge", 0)], [0, false, true, 0])


func test_feather() -> void:
	var e := _game()
	var feather := Play.put(e, db, 0, BF, "Feather, Radiant Arbiter")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Giant Growth", [feather.object_id], {}, func(d: PlayerDecision) -> Variant:
		return true if d.kind == &"OPTIONAL_YES_NO" else null)
	assert_eq([_pt(e, feather), _pt(e, bears), _pt(e, giant)], [[7, 6], [5, 5], [6, 6]])


func test_goblin_welder() -> void:
	var e := _game()
	var welder := Play.put(e, db, 0, BF, "Goblin Welder")
	var rod := Play.put(e, db, 1, BF, "Rod of Ruin")
	var big := Play.put(e, db, 1, GRAVEYARD, "Darksteel Colossus")
	var mine := Play.put(e, db, 0, GRAVEYARD, "Ornithopter")
	_quiet(e)
	welder.entered_turn = -1
	var bad := Play.activate(e, 0, welder, Play.ability(welder, &"ACTIVATED", 0), [rod.object_id, mine.object_id])
	assert_false(bad.ok and (e.state.stack as MagicStack).entries.size() > 0, "not a card in another graveyard")
	e.state.stack.entries.clear()
	e.priority.give(e.state, 0)
	welder.tapped = false
	_use(e, welder, 0, [rod.object_id, big.object_id])
	assert_eq([_have(e, 1, ["Rod of Ruin", "Darksteel Colossus"]), _in(e, GRAVEYARD, 1, ["Rod of Ruin"])], [[0, 1], [1]])


func test_neyam_shai_murad() -> void:
	var e := _game()
	var trader := Play.put(e, db, 0, BF, "Neyam Shai Murad")
	Play.put(e, db, 1, GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	_hits(e, trader)
	assert_eq([_in(e, HAND, 1, ["Grizzly Bears"]), _have(e, 0, ["Craw Wurm"])], [[1], [1]])


func test_echoing_assault() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Echoing Assault")
	var angel := Play.put(e, db, 0, BF, "Serra Angel")
	_quiet(e)
	_hits(e, angel)
	var copy := _token(e, 0)
	assert_eq([Play.life(e, 1), Play.tokens(e, 0), _pt(e, copy), e.has_keyword(copy, "Menace")], [35, 1, [1, 1], true])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0)


func test_gogo_mysterious_mime() -> void:
	var e := _game()
	var gogo := Play.put(e, db, 0, BF, "Gogo, Mysterious Mime")
	var angel := Play.put(e, db, 0, BF, "Serra Angel")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq([_pt(e, gogo), _pt(e, angel), e.has_keyword(gogo, "Flying"), Query.called(gogo)], [[6, 4], [6, 4], true, "Gogo, Mysterious Mime"])


func test_iroh() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Iroh, Tea Master")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT, func(d: PlayerDecision) -> Variant:
		return _say(["Grizzly Bears"]).call(d) if d.kind != &"OPTIONAL_YES_NO" else true)
	Play.resolve(e, _take(["Grizzly Bears"]))
	assert_eq([_have(e, 1, ["Grizzly Bears"]), Play.tokens(e, 0)], [[1], 1])
	assert_eq(_pt(e, _token(e, 0)), [2, 2], "one permanent of yours is theirs")


func test_mirror_mad_phantasm() -> void:
	var e := _game()
	var ghost := Play.put(e, db, 0, BF, "Mirror-Mad Phantasm")
	_quiet(e)
	_use(e, ghost, 0)
	assert_eq(_have(e, 0, ["Mirror-Mad Phantasm"]), [1])
	assert_true(Play.on_battlefield(e, 0, "Mirror-Mad Phantasm") != ghost, "another object")
	assert_eq(e.state.zones.get_zone(LIBRARY, 0).object_ids.size() + e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size(), 10)


func test_soul_burn() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Soul Burn", [FACE], {"x": 4})
	assert_eq(Play.life(e, 1), 36)
	assert_eq([Play.life(e, 0), _tapped(e)], [43, 7], "four Swamps: one for {B}, three for X")


func test_vraska_the_silencer() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Vraska, the Silencer")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_dies(e, giant)
	var loot := Play.on_battlefield(e, 0, "Hill Giant")
	assert_true(loot != null, "it's yours now")
	assert_eq([loot.tapped, e.is_creature_now(loot), e.layers.has_subtype(e.state, loot, "Treasure"), _is(loot, {"type": "artifact"})], [true, false, true, true])
	loot.tapped = false
	assert_eq(e.layers.abilities_for(e.state, loot).size(), 1)


func test_super_adaptoid() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Serra Angel")
	Play.put(e, db, 0, BF, "Etrata, the Silencer")
	_quiet(e)
	_cast(e, "Super-Adaptoid", [], {}, _say(["Serra Angel"]))
	var bot := Play.on_battlefield(e, 0, "Super-Adaptoid")
	assert_eq([e.power_of(bot), bot.counters.get("flying", 0), bot.counters.get("vigilance", 0), bot.counters.get("haste", 0)], [2, 1, 1, 0])


func test_satya() -> void:
	var e := _game()
	var satya := Play.put(e, db, 0, BF, "Satya, Aetherflux Genius")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_hits(e, satya)
	assert_eq([Play.tokens(e, 0), _me(e).energy], [1, 2])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), _me(e).energy], [1, 0], "two energy for the Bears")


func test_wand_of_ith() -> void:
	var e := _game()
	var wand := Play.put(e, db, 0, BF, "Wand of Ith")
	Play.put(e, db, 1, HAND, "Craw Wurm")
	_quiet(e)
	_use(e, wand, 0, [FACE])
	assert_eq(Play.life(e, 1) == 34, Play.hand(e, 1) == 1, "six life or the card")


func test_gift_of_perfection() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 1, ["Island", "Craw Wurm"])
	_cast(e, "Gift of Perfection")
	var borg := Play.on_battlefield(e, 0, "Craw Wurm")
	assert_true(borg != null)
	assert_eq([_pt(e, borg), e.layers.has_subtype(e.state, borg, "Borg"), e.layers.has_subtype(e.state, borg, "Wurm"), _is(borg, {"type": "artifact"})], [[7, 5], true, false, true])


func test_infinite_authority() -> void:
	var e := _game()
	var wurm := Play.put(e, db, 0, BF, "Craw Wurm")
	_wear(e, "Infinite Authority", wurm)
	var wall := Play.put(e, db, 1, BF, "Wall of Wood")
	_quiet(e)
	assert_eq(Play.combat(e, [wurm], {wurm: wall}), "")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 1, ["Wall of Wood"]), [0])
