@tool
extends McpTestSuite
## The rules of WrenWords and WrenEffects on real cards, first part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Angel of Destiny", "Briarbridge Patrol", "Chancellor of the Annex", "Cultist of the Absolute", "Doc Samson, Super Psychiatrist", "Enduring Renewal",
	"Faces of the Past", "Folk Hero", "Galactus, Devourer of Worlds", "Grime Gorger", "Havengul Lich", "Imminent Doom", "Jackal, Genius Geneticist", "Kraven the Hunter",
	"Mask of Intolerance", "Mystic Reflection", "O-Kagachi, Vengeful Kami", "Portent Tracker", "Rampaging Raptor", "Teferi, Temporal Archmage", "Scrambleverse",
	"Sokenzan Renegade", "Tanuki Transplanter", "The Lord of Pain", "Titan of Littjara", "Valakut Exploration", "Way of the Warlord", "Zabaz, the Glimmerwasp",
	"Agonizing Demise", "Anrakyr the Traveller", "Battle for Bretagard", "Builder's Bane", "Chimeric Mass", "Curse of the Werefox", "Don't Blink", "Escaped Shapeshifter",
	"Faithbound Judge", "Forge of Heroes", "Georgiou, Terran Emperor", "Grist, Voracious Larva", "Heaven Sent", "Ingenious Mastery", "Jeskai Infiltrator",
	"Lady Octopus, Inspired Inventor", "Master Biomancer", "Moonlight Bargain"]
const BODIES := [
	"Grizzly Bears", "Hill Giant", "Mountain", "Forest", "Shock", "Llanowar Elves", "Runeclaw Bear", "Silver Surfer, Galactus's Herald", "Island", "Prodigal Sorcerer",
	"Day of Judgment", "Plains", "Swamp", "Invasion of Zendikar", "Arcbound Worker", "Solemn Simulacrum", "Ornithopter", "Cloudshift", "White Knight", "Serra Angel",
	"Zombify", "Vampire Nighthawk", "Mind Stone", "Opt", "Blood Artist", "Pyroclasm", "Innocent Blood", "Victimize", "Skinrender", "Gilded Scuttler"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_wren_lines"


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


## Everything that player has on the battlefield with that name.
func _all_of(e: RulesEngine, pid: int, card: String) -> Array:
	return e.state.zones.get_zone(BF).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool:
		return o.controller_id == pid and Query.called(o).get_slice(" // ", 0) == card)


func _yard(e: RulesEngine, pid: int) -> int:
	return e.state.zones.get_zone(GRAVEYARD, pid).object_ids.size()


func test_angel_of_destiny() -> void:
	for life in [60, 40]:
		var e := _game()
		var angel := Play.put(e, db, 0, BF, "Angel of Destiny")
		_me(e).life = life
		_quiet(e)
		assert_eq(Play.combat(e, [angel]), "")
		assert_eq([Play.life(e, 0), Play.life(e, 1)], [life + 4, 40], "each of you gains 2, twice")
		Play.to_step(e, EngineEnums.Step.END)
		Play.resolve(e)
		assert_eq(_them(e).lost, life == 60)


func test_briarbridge_patrol() -> void:
	var e := _game()
	var patrol := Play.put(e, db, 0, BF, "Briarbridge Patrol")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 0, HAND, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [patrol], {patrol: bear}), "")
	assert_eq(Play.tokens(e, 0), 1, "a Clue")
	for _i in 2:
		_me(e).sacrificed_this_turn.append("Token Artifact — Clue")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Hill Giant"]), [0], "two Clues aren't enough")
	_me(e).sacrificed_this_turn.append("Token Artifact — Clue")
	e.priority.give(e.state, 0)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_me(e).sacrificed_this_turn.assign(["Token Artifact — Clue", "Token Artifact — Clue", "Token Artifact — Clue"])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Hill Giant"]), [1], "three this turn")


func test_chancellor_of_the_annex() -> void:
	var e := _game()
	Play.put(e, db, 0, HAND, "Chancellor of the Annex")
	assert_eq(e.executor.FarEffects.opening(e).size(), 1)
	for id in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects[id]
		o.tapped = o.controller_id == 1 and not (o.definition as CardDefinition).name in ["Mountain", "Forest"]
	for id2 in e.state.zones.get_zone(BF).object_ids:
		var o2: GameObject = e.state.objects[id2]
		if o2.controller_id == 1 and (o2.definition as CardDefinition).name == "Forest":
			o2.tapped = true
	var hills := _all_of(e, 1, "Mountain")
	for i in 3:
		(hills[i] as GameObject).tapped = true
	_they_cast(e, "Shock", [ME])
	assert_eq(Play.life(e, 0), 40, "nothing left to pay {1} with")
	(hills[0] as GameObject).tapped = false
	_they_cast(e, "Shock", [ME])
	assert_eq(Play.life(e, 0), 38, "only the first spell of the game")


func test_cultist_of_the_absolute() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Cultist of the Absolute")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	bear.is_commander = true
	Play.put(e, db, 0, BF, "Llanowar Elves")
	_quiet(e)
	assert_eq([_pt(e, bear), e.has_keyword(bear, "Flying"), e.has_keyword(bear, "Deathtouch")], [[5, 5], true, true])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Grizzly Bears", "Llanowar Elves"]).reduce(func(a: int, b: int) -> int: return a + b, 0), 1, "one creature a turn")


func test_doc_samson() -> void:
	var e := _game()
	var doc := Play.put(e, db, 0, BF, "Doc Samson, Super Psychiatrist")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.add_counters(bear, "+1/+1", 1, 0)
	assert_eq(_plus(bear), 2)
	e.add_counters(doc, "+1/+1", 1, 0)
	_tap_for(e, doc, 0, {"color": ["G"]})
	assert_eq(_pool(e)[4], 5, "as much as its power")


func test_enduring_renewal() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Enduring Renewal")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_stack(e, 0, ["Hill Giant", "Shock"])
	e.draw_card(0)
	Play.resolve(e)
	assert_eq([_in(e, GRAVEYARD, 0, ["Hill Giant"]), Play.hand(e, 0)], [[1], 0], "a creature goes to the graveyard")
	e.draw_card(0)
	Play.resolve(e)
	assert_eq(_in(e, HAND, 0, ["Shock"]), [1], "anything else is drawn")
	e.destroy_permanent(bear)
	Play.resolve(e)
	assert_eq(_in(e, HAND, 0, ["Grizzly Bears"]), [1])


func test_faces_of_the_past() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Faces of the Past")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var other := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	e.destroy_permanent(bear)
	Play.resolve(e, _say(["Tap", "tap"]))
	assert_eq([other.tapped, giant.tapped], [true, false], "only the Bears")


func test_folk_hero() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Folk Hero")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	bear.is_commander = true
	_quiet(e)
	_cast(e, "Hill Giant")
	assert_eq(Play.hand(e, 0), 0)
	_cast(e, "Runeclaw Bear")
	assert_eq(Play.hand(e, 0), 1, "a Bear like the commander")
	_cast(e, "Runeclaw Bear")
	assert_eq(Play.hand(e, 0), 1, "once each turn")


func test_galactus() -> void:
	for herald in [false, true]:
		var e := _game()
		Play.put(e, db, 0, BF, "Galactus, Devourer of Worlds")
		if herald:
			Play.put(e, db, 0, BF, "Silver Surfer, Galactus's Herald")
		_quiet(e)
		assert_eq(Play.combat(e, []), "")
		assert_eq(Play.life(e, 1), 40 if herald else 28, "he has to attack without the herald")


func test_grime_gorger() -> void:
	var e := _game()
	var gorger := Play.put(e, db, 0, BF, "Grime Gorger")
	for n in ["Grizzly Bears", "Hill Giant", "Shock", "Island"]:
		Play.put(e, db, 1, GRAVEYARD, n)
	_quiet(e)
	assert_eq(Play.combat(e, [gorger], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq([_plus(gorger), _yard(e, 1)], [3, 1], "a creature, an instant and a land")


func test_havengul_lich() -> void:
	var e := _game()
	var lich := Play.put(e, db, 0, BF, "Havengul Lich")
	var pinger := Play.put(e, db, 1, GRAVEYARD, "Prodigal Sorcerer")
	_quiet(e)
	_use(e, lich, 0, [pinger.object_id])
	var r := Play.cast(e, 0, pinger)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Prodigal Sorcerer"]), [1], "cast from their graveyard")
	var shoots: Array = e.layers.abilities_for(e.state, lich).filter(func(a: Ability) -> bool: return a.kind == &"ACTIVATED" and a.text.contains("1 damage"))
	assert_eq(shoots.size(), 1, "and the Lich can do what it does")
	if not shoots.is_empty():
		var s := Play.activate(e, 0, lich, shoots[0], [FACE])
		assert_true(s.ok, s.error)
		Play.resolve(e)
		assert_eq([Play.life(e, 1), lich.tapped], [39, true])


func test_imminent_doom() -> void:
	var e := _game()
	var doom := Play.put(e, db, 0, BF, "Imminent Doom")
	doom.counters["doom"] = 1
	_quiet(e)
	_cast(e, "Hill Giant")
	assert_eq([int(doom.counters["doom"]), Play.life(e, 1)], [1, 40])
	_cast(e, "Llanowar Elves")
	assert_eq([int(doom.counters["doom"]), Play.life(e, 1)], [2, 39])
	_cast(e, "Grizzly Bears")
	assert_eq([int(doom.counters["doom"]), Play.life(e, 1)], [3, 37])


func test_jackal() -> void:
	var e := _game()
	var jackal := Play.put(e, db, 0, BF, "Jackal, Genius Geneticist")
	_quiet(e)
	_cast(e, "Llanowar Elves")
	assert_eq([_all_of(e, 0, "Llanowar Elves").size(), _plus(jackal)], [2, 1])
	_cast(e, "Llanowar Elves")
	assert_eq([_all_of(e, 0, "Llanowar Elves").size(), _plus(jackal)], [3, 1], "its power is 2 now")


func test_kraven_the_hunter() -> void:
	var e := _game()
	var kraven := Play.put(e, db, 0, BF, "Kraven the Hunter")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.destroy_permanent(bear)
	Play.resolve(e)
	assert_eq([_plus(kraven), Play.hand(e, 0)], [0, 0], "the Giant is bigger")
	e.destroy_permanent(giant)
	Play.resolve(e)
	assert_eq([_plus(kraven), Play.hand(e, 0)], [1, 1])
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Day of Judgment")
	assert_eq(Play.hand(e, 0), 2, "of two that die together (and him), only the biggest")


func test_mask_of_intolerance() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Mask of Intolerance")
	_quiet(e)
	for id in e.state.zones.get_zone(BF).object_ids.duplicate():
		var o: GameObject = e.state.objects[id]
		if o.controller_id == 1 and (o.definition as CardDefinition).name in ["Plains", "Swamp"]:
			e.state.zones.move(id, EXILE, 1)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 40], "they have three types")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [37, 40])


func test_mystic_reflection() -> void:
	var e := _game()
	var elf := Play.put(e, db, 1, BF, "Llanowar Elves")
	_quiet(e)
	_cast(e, "Mystic Reflection", [elf.object_id])
	_cast(e, "Hill Giant")
	assert_eq([_all_of(e, 0, "Llanowar Elves").size(), _all_of(e, 0, "Hill Giant").size()], [1, 0], "it enters as the Elves")
	_cast(e, "Hill Giant")
	assert_eq(_all_of(e, 0, "Hill Giant").size(), 1, "only the next time")


func test_o_kagachi() -> void:
	for revenge in [false, true]:
		var e := _game()
		var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
		_quiet(e)
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		if revenge:
			assert_eq(Play.combat(e, [bear]), "")
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		var dragon := Play.put(e, db, 0, BF, "O-Kagachi, Vengeful Kami")
		_quiet(e)
		assert_eq(Play.combat(e, [dragon]), "")
		assert_eq([Play.life(e, 1), _in(e, EXILE, 1, ["Grizzly Bears"])], [34, [1 if revenge else 0]])


func test_portent_tracker() -> void:
	for mine in [true, false]:
		var e := _game()
		var goat := Play.put(e, db, 0, BF, "Portent Tracker")
		var siege := Play.put(e, db, 0 if mine else 1, BF, "Invasion of Zendikar")
		siege.counters["defense"] = 3
		_quiet(e)
		_use(e, goat, 1, [siege.object_id])
		assert_eq(int(siege.counters.get("defense", 0)), 2 if mine else 4, "a battle of mine is protected by them: %s" % mine)


func test_rampaging_raptor() -> void:
	var e := _game()
	var raptor := Play.put(e, db, 0, BF, "Rampaging Raptor")
	var karn := Play.put(e, db, 1, BF, "Teferi, Temporal Archmage")
	karn.counters["loyalty"] = 5
	_quiet(e)
	assert_eq(Play.combat(e, [raptor]), "")
	assert_eq([Play.life(e, 1), int(karn.counters.get("loyalty", 0))], [36, 1])


func test_scrambleverse() -> void:
	var seen := {}
	for n in 6:
		var e := _game()
		e.state.rng.setup(n * 977 + 3)
		for card in ["Grizzly Bears", "Hill Giant", "Llanowar Elves"]:
			Play.put(e, db, 1, BF, card).tapped = true
		_quiet(e)
		_cast(e, "Scrambleverse")
		var here := _have(e, 0, ["Grizzly Bears", "Hill Giant", "Llanowar Elves"])
		var there := _have(e, 1, ["Grizzly Bears", "Hill Giant", "Llanowar Elves"])
		for i in 3:
			assert_eq(int(here[i]) + int(there[i]), 1)
		assert_false((_all_of(e, 0, "Grizzly Bears") + _all_of(e, 1, "Grizzly Bears"))[0].tapped)
		seen[str(here)] = true
	assert_true(seen.size() > 1, "at random")


func test_sokenzan_renegade() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Sokenzan Renegade")
	Play.put(e, db, 1, HAND, "Shock")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(_have(e, 0, ["Sokenzan Renegade"]), [1], "only in your own upkeep")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(_have(e, 1, ["Sokenzan Renegade"]), [1], "they hold more cards")


func test_tanuki_transplanter() -> void:
	var e := _game()
	var dog := Play.put(e, db, 0, BF, "Tanuki Transplanter")
	_quiet(e)
	assert_eq(Play.combat(e, [dog]), "")
	assert_eq(_pool(e)[4], 2, "it stays until the end of the turn")


func test_the_lord_of_pain() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "The Lord of Pain")
	_quiet(e)
	_cast(e, "Hill Giant")
	assert_eq(Play.life(e, 1), 36, "4 for the first spell")
	_cast(e, "Hill Giant")
	assert_eq(Play.life(e, 1), 36, "nothing for the second")
	e.gain_life(1, 5)
	assert_eq(Play.life(e, 1), 36)


func test_titan_of_littjara() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Runeclaw Bear")
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Titan of Littjara", [], {}, func(d: PlayerDecision) -> Variant: return "Bear" if d.candidates.has("Bear") else null)
	assert_eq([Play.hand(e, 0), _yard(e, 0)], [1, 1], "two Bears: draw two, discard one")


func test_valakut_exploration() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Valakut Exploration")
	_quiet(e)
	_stack(e, 0, ["Hill Giant", "Shock"])
	var land := GameAction.new()
	land.kind = GameAction.Kind.PLAY_LAND
	land.player_id = 0
	land.object_id = Play.put(e, db, 0, HAND, "Mountain").object_id
	assert_true(e.submit(land).ok)
	Play.resolve(e)
	assert_eq(_in(e, EXILE, 0, ["Hill Giant"]), [1])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_in(e, GRAVEYARD, 0, ["Hill Giant"]), Play.life(e, 1), Play.life(e, 0)], [[1], 39, 40])


func test_way_of_the_warlord() -> void:
	var e := _game()
	var teferi := Play.put(e, db, 0, BF, "Teferi, Temporal Archmage")
	teferi.counters["loyalty"] = 5
	Play.put(e, db, 0, BF, "Way of the Warlord")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	var lent: Array = e.layers.abilities_for(e.state, teferi).filter(func(a: Ability) -> bool: return a.kind == &"ACTIVATED" and a.text.contains("2 damage"))
	assert_eq(lent.size(), 1)
	if not lent.is_empty():
		var r := Play.activate(e, 0, teferi, lent[0], [bear.object_id, FACE])
		assert_true(r.ok, r.error)
		Play.resolve(e)
		e.sba.check(e)
		assert_eq([_have(e, 1, ["Grizzly Bears"]), Play.life(e, 1), int(teferi.counters.get("loyalty", 0))], [[0], 38, 1])


func test_zabaz() -> void:
	var e := _game()
	_cast(e, "Zabaz, the Glimmerwasp")
	var wasp := Play.on_battlefield(e, 0, "Zabaz, the Glimmerwasp")
	assert_eq(_plus(wasp), 1)
	_cast(e, "Arcbound Worker")
	var worker := Play.on_battlefield(e, 0, "Arcbound Worker")
	assert_eq(_plus(worker), 1, "entering isn't the triggered ability")
	e.destroy_permanent(worker)
	Play.resolve(e)
	assert_eq(_plus(wasp), 3, "one more than the Worker had")


func test_agonizing_demise() -> void:
	for kicked in [false, true]:
		var e := _game()
		var giant := Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		_cast(e, "Agonizing Demise", [giant.object_id], {"kicks": 1} if kicked else {})
		assert_eq([_have(e, 1, ["Hill Giant"]), Play.life(e, 1)], [[0], 37 if kicked else 40])


func test_anrakyr() -> void:
	var e := _game()
	var king := Play.put(e, db, 0, BF, "Anrakyr the Traveller")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 0, GRAVEYARD, "Solemn Simulacrum")
	_quiet(e)
	e.interactive_seats = [0]
	var before := _tapped(e)
	assert_eq(Play.combat(e, [king], {}, EngineEnums.Step.DECLARE_BLOCKERS, _say(["Solemn", "Yes"])), "")
	assert_eq([_have(e, 0, ["Solemn Simulacrum"]), Play.life(e, 0)], [[1], 36], "4 life, no mana")
	assert_true(_tapped(e) - before <= 2, "only the attacker and Solemn's land are tapped")


func test_battle_for_bretagard() -> void:
	var e := _game()
	_cast(e, "Battle for Bretagard")
	assert_eq(Play.tokens(e, 0), 1)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 2)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 4, "one more of each")


func test_builders_bane() -> void:
	var e := _game()
	var rocks := [Play.put(e, db, 1, BF, "Ornithopter"), Play.put(e, db, 1, BF, "Solemn Simulacrum")]
	_quiet(e)
	var before := _tapped(e)
	_cast(e, "Builder's Bane", rocks.map(func(o: GameObject) -> int: return o.object_id), {"x": 2})
	assert_eq([_have(e, 1, ["Ornithopter", "Solemn Simulacrum"]), Play.life(e, 1), _tapped(e) - before], [[0, 0], 38, 5])


func test_chimeric_mass() -> void:
	var e := _game()
	_cast(e, "Chimeric Mass", [], {"x": 3})
	var mass := Play.on_battlefield(e, 0, "Chimeric Mass")
	assert_false(e.is_creature_now(mass))
	_use(e, mass, 0)
	assert_eq([e.is_creature_now(mass), _pt(e, mass), _is(mass, {"subtype": "Construct"})], [true, [3, 3], true])
	e.add_counters(mass, "charge", 1, 0)
	assert_eq(_pt(e, mass), [4, 4], "it grows with its counters")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_false(e.is_creature_now(mass))


func test_curse_of_the_werefox() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var foe := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Curse of the Werefox", [bear.object_id])
	assert_eq([_pt(e, bear), e.has_keyword(bear, "Trample")], [[3, 3], true], "a Monster")
	assert_eq([_have(e, 1, ["Grizzly Bears"]), bear.damage_marked, foe.zone == BF], [[0], 2, true], "and it won the fight")


func test_dont_blink() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Don't Blink")
	_cast(e, "Cloudshift", [bear.object_id])
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _in(e, LIBRARY, 0, ["Grizzly Bears"]), _in(e, EXILE, 0, ["Grizzly Bears"])], [[0], [1], [0]], "shuffled away")
	_cast(e, "Hill Giant")
	assert_eq(_have(e, 0, ["Hill Giant"]), [1], "from the hand is fine")


func test_escaped_shapeshifter() -> void:
	var e := _game()
	var shape := Play.put(e, db, 0, BF, "Escaped Shapeshifter")
	_quiet(e)
	assert_false(e.has_keyword(shape, "First strike"))
	var knight := Play.put(e, db, 1, BF, "White Knight")
	assert_eq([e.has_keyword(shape, "First strike"), e.has_keyword(shape, "Flying"), e.has_keyword(shape, "Trample")], [true, false, false])
	assert_true(str(e.protections(shape)).contains("\"B\"") and not str(e.protections(shape)).contains("\"R\""), str(e.protections(shape)))
	e.destroy_permanent(knight)
	assert_false(e.has_keyword(shape, "First strike"))
	Play.put(e, db, 1, BF, "Escaped Shapeshifter")
	Play.put(e, db, 1, BF, "Serra Angel")
	assert_true(e.has_keyword(shape, "Flying"))


func test_faithbound_judge() -> void:
	var e := _game()
	var judge := Play.put(e, db, 0, BF, "Faithbound Judge")
	judge.counters["judgment"] = 2
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(int(judge.counters["judgment"]), 3)
	assert_eq(Play.combat(e, [judge]), "", "three counters: it may attack")
	assert_eq(Play.life(e, 1), 36)


func test_sinners_judgment() -> void:
	var e := _game()
	var r := Play.cast(e, 0, Play.put(e, db, 0, GRAVEYARD, "Faithbound Judge"), [FACE], {"mode": "disturb"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	var curse := Play.on_battlefield(e, 0, "Sinner's Judgment")
	if curse == null:
		curse = Play.on_battlefield(e, 0, "Faithbound Judge")
	assert_true(curse != null and curse.attached_to == FACE, "on the rival")
	curse.counters["judgment"] = 1
	for want in [false, true]:
		_next_turn(e, EngineEnums.Step.UPKEEP)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		e.sba.check(e)
		assert_eq(_them(e).lost, want)


func test_forge_of_heroes() -> void:
	var e := _game()
	var forge := Play.put(e, db, 0, BF, "Forge of Heroes")
	_quiet(e)
	_cast(e, "Grizzly Bears")
	var bear := Play.on_battlefield(e, 0, "Grizzly Bears")
	bear.is_commander = true
	_use(e, forge, 0, [bear.object_id])
	assert_eq([_plus(bear), int(bear.counters.get("loyalty", 0))], [1, 0])


func test_georgiou() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Georgiou, Terran Emperor")
	_me(e).life = 5
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.tokens(e, 0), Play.hand(e, 0)], [2, 0, 1])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.END)
	Play.resolve(e)
	e.sba.check(e)
	assert_eq([Play.life(e, 0), Play.tokens(e, 0), _me(e).lost], [-1, 10, false])


func test_grist() -> void:
	var e := _game()
	var grub := Play.put(e, db, 0, BF, "Grist, Voracious Larva")
	var bear := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Hill Giant")
	assert_false(grub.zone != BF or _all_of(e, 0, "Grist, Voracious Larva").is_empty(), "the Giant came from the hand")
	_cast(e, "Zombify", [bear.object_id])
	var plague := _all_of(e, 0, "Grist, the Plague Swarm")
	assert_eq(plague.size(), 1, "turned into a planeswalker")
	if not plague.is_empty():
		_stack(e, 0, ["Swamp", "Vampire Nighthawk"])
		_use(e, plague[0], 0)
		var insect := _token(e, 0)
		assert_true(insect != null and int(insect.counters.get("deathtouch", 0)) == 1, "a black card was milled")


func test_heaven_sent() -> void:
	for life in [40, 1]:
		var e := _game()
		_cast(e, "Heaven Sent")
		assert_eq(Play.tokens(e, 0), 1, "a Clue")
		var saga := Play.on_battlefield(e, 0, "Heaven Sent")
		saga.counters["lore"] = 2
		_them(e).life = life
		_next_turn(e, EngineEnums.Step.UPKEEP)
		_next_turn(e, EngineEnums.Step.DRAW)
		var had := Play.hand(e, 0)
		Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
		Play.resolve(e)
		e.sba.check(e)
		assert_eq(Play.hand(e, 0) - had, 7 if life == 1 else 0)
		if life == 40:
			assert_eq([Play.life(e, 1), _in(e, EXILE, 0, ["Heaven Sent"])], [39, [1]])
			var again: GameObject = e.state.objects[int(e.state.zones.get_zone(EXILE, 0).object_ids[0])]
			var r := Play.cast(e, 0, again)
			assert_true(r.ok, r.error)
			Play.resolve(e)
			assert_eq(_have(e, 0, ["Heaven Sent"]), [1], "once more")


func test_ingenious_mastery() -> void:
	for cheap in [true, false]:
		var e := _game()
		var before := _tapped(e)
		_cast(e, "Ingenious Mastery", [], {"mode": "alt_cost"} if cheap else {"x": 2})
		assert_eq([Play.hand(e, 0), Play.tokens(e, 1), _tapped(e) - before], [3, 2, 3] if cheap else [2, 0, 5])


func test_jeskai_infiltrator() -> void:
	var e := _game()
	var monk := Play.put(e, db, 0, BF, "Jeskai Infiltrator")
	_quiet(e)
	_stack(e, 0, ["Hill Giant"])
	assert_eq(Play.combat(e, [monk]), "")
	var down: Array = e.state.zones.get_zone(BF).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).face_down)
	assert_eq([down.size(), Play.life(e, 1)], [2, 38])


func test_lady_octopus() -> void:
	var e := _game()
	var octo := Play.put(e, db, 0, BF, "Lady Octopus, Inspired Inventor")
	_quiet(e)
	for _i in 3:
		e.draw_card(0)
		Play.resolve(e)
	assert_eq(int(octo.counters.get("ingenuity", 0)), 2, "the first two cards")
	Play.put(e, db, 0, HAND, "Solemn Simulacrum")
	Play.put(e, db, 0, HAND, "Mind Stone")
	e.interactive_seats = [0]
	var before := _tapped(e)
	_use(e, octo, 0, [], {}, _say(["Mind Stone", "Yes"]))
	assert_eq([_have(e, 0, ["Mind Stone", "Solemn Simulacrum"]), _tapped(e) - before], [[1, 0], 1])


func test_master_biomancer() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Master Biomancer")
	_quiet(e)
	_cast(e, "Grizzly Bears")
	var bear := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_eq([_pt(e, bear), _is(bear, {"subtype": "Mutant"}), _is(bear, {"subtype": "Bear"})], [[4, 4], true, true])


func test_moonlight_bargain() -> void:
	for pay in [true, false]:
		var e := _game()
		_stack(e, 0, ["Hill Giant", "Shock", "Grizzly Bears", "Opt", "Swamp"])
		e.interactive_seats = [0]
		_cast(e, "Moonlight Bargain", [], {}, func(_d: PlayerDecision) -> Variant: return null if pay else false)
		assert_eq([Play.hand(e, 0), Play.life(e, 0), _yard(e, 0)], [5, 30, 1] if pay else [0, 40, 6])


## What leaves the battlefield at the same time sees the others leave (CR 603.10a).
func test_things_that_die_together_see_each_other() -> void:
	for first in [true, false]:
		var e := _game()
		if first:
			Play.put(e, db, 0, BF, "Blood Artist")
		Play.put(e, db, 0, BF, "Grizzly Bears")
		Play.put(e, db, 1, BF, "Grizzly Bears")
		if not first:
			Play.put(e, db, 0, BF, "Blood Artist")
		_quiet(e)
		_cast(e, "Day of Judgment")
		assert_eq([Play.life(e, 0), Play.life(e, 1)], [43, 37], "itself and two more, first: %s" % first)
	var p := _game()
	Play.put(p, db, 0, BF, "Blood Artist")
	Play.put(p, db, 1, BF, "Grizzly Bears")
	_quiet(p)
	_cast(p, "Pyroclasm")
	assert_eq([Play.life(p, 0), Play.life(p, 1)], [42, 38], "killed by the same damage")
	var s := _game()
	Play.put(s, db, 0, BF, "Blood Artist")
	Play.put(s, db, 1, BF, "Grizzly Bears")
	_quiet(s)
	_cast(s, "Innocent Blood")
	assert_eq([Play.life(s, 0), Play.life(s, 1)], [42, 38], "sacrificed together")


func test_what_comes_later_did_not_see_it() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var artist := Play.put(e, db, 0, GRAVEYARD, "Blood Artist")
	_quiet(e)
	_cast(e, "Victimize", [artist.object_id, Play.put(e, db, 0, GRAVEYARD, "Hill Giant").object_id])
	assert_eq([_have(e, 0, ["Blood Artist", "Hill Giant", "Grizzly Bears"]), Play.life(e, 0), bear.zone], [[1, 1, 0], 40, BF], "it wasn't there yet")


## The bot keeps -1/-1 and stun counters off its own creatures, and helps those.
func test_counters_on_the_right_side() -> void:
	for card in ["Skinrender", "Gilded Scuttler"]:
		var e := _game()
		var mine := Play.put(e, db, 0, BF, "Hill Giant")
		var theirs := Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		_cast(e, card)
		assert_eq([mine.counters.size(), theirs.counters.size()], [0, 1], card)
