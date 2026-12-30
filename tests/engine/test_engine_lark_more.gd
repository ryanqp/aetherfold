@tool
extends McpTestSuite
## The rules of LarkWords and LarkEffects on real cards, second part; adventures and omens too.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Fearless Swashbuckler", "Heart of Kiran", "Leonin Arbiter", "Tsabo's Web", "Jabari's Influence", "Chandra, Chill of Compliance", "Ley Line", "Starving Revenant",
	"Fblthp, the Lost", "Nightshade Assassin", "Vislor Turlough", "Radha's Firebrand", "Worldsoul's Rage", "Guiding Spirit", "Ashes of the Fallen", "Dralnu's Pet",
	"Zethi, Arcane Blademaster", "Weftwalking", "Lost in the Maze", "Brine Hag", "Serene Master", "Sengir, the Dark Baron", "Dragon Broodmother", "Rose, Cutthroat Raider",
	"Dead Ringers", "Lullmage's Domination", "Teferi, Timeless Voyager", "Market Gnome", "Chalice of the Void", "Dream Halls", "Lively Dirge", "Way of the Mind Sculptor",
	"Harsh Justice", "Ore-Rich Stalactite // Cosmium Catalyst", "Clone Shell", "Summoner's Egg", "Rage Extractor", "Danitha, Benalia's Hope", "Hedge Shredder",
	"Outmaneuver", "Bruenor Battlehammer", "Godsend"]
const BODIES := [
	"Bonecrusher Giant", "Counterspell", "Grizzly Bears", "Feral Deathgorger", "Divination", "Rampant Growth", "Island", "Mishra's Factory", "Hill Giant", "Shock",
	"Serra Angel", "Opt", "Vizier of the Menagerie", "Doom Blade", "Walking Corpse", "Zombify", "Mountain", "Forest", "Chandra, Pyromaster", "Lightning Bolt",
	"Shivan Dragon", "Savannah Lions", "Spring-Loaded Sawblades", "Path to Exile", "Memnite", "Gut Shot", "Holy Strength", "Wall of Wood", "Bonesplitter", "Plains",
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
	return "engine_lark_more"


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

func test_an_adventure_and_the_creature_after_it() -> void:
	var e := _game()
	var card := Play.put(e, db, 0, HAND, "Bonecrusher Giant")
	assert_true(Play.cast(e, 0, card, [FACE], {"mode": "adventure"}).ok)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), _in(e, EXILE, 0, ["Bonecrusher Giant"])], [38, [1]], "on an adventure")
	card = e.state.objects[int(e.state.zones.get_zone(EXILE, 0).object_ids[0])]
	assert_true(not Play.cast(e, 0, card, [FACE], {"mode": "adventure"}).ok, "not twice")
	assert_true(e.kw.face_options(0, card).size() == 1, "one way to cast it")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var r := Play.cast(e, 0, card)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Bonecrusher Giant"]), [1])


func test_an_adventure_that_was_countered() -> void:
	var e := _game()
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Bonecrusher Giant"), [FACE], {"mode": "adventure"}).ok)
	_they_cast(e, "Counterspell", [((e.state.stack as MagicStack).entries[-1] as StackEntry).stack_id])
	assert_eq([_in(e, GRAVEYARD, 0, ["Bonecrusher Giant"]), _in(e, EXILE, 0, ["Bonecrusher Giant"])], [[1], [0]], "it goes nowhere on an adventure")


func test_an_omen_goes_back_into_the_library() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	var card := Play.put(e, db, 0, HAND, "Feral Deathgorger")
	var r := Play.cast(e, 0, card, [bear.object_id], {"mode": "half"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_plus(bear), Play.hand(e, 0)], [1, 1])
	assert_eq([_in(e, GRAVEYARD, 0, ["Feral Deathgorger"]), _in(e, LIBRARY, 0, ["Feral Deathgorger"])[0] + _in(e, HAND, 0, ["Feral Deathgorger"])[0]], [[0], 1])


func test_fearless_swashbuckler() -> void:
	var e := _game()
	var fish := Play.put(e, db, 0, BF, "Fearless Swashbuckler")
	var copter := Play.put(e, db, 0, BF, "Heart of Kiran")
	for n in ["Divination", "Divination", "Divination"]:
		Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_crew(e, copter)
	fish.tapped = false
	assert_true(e.has_keyword(copter, "Haste"))
	assert_eq(Play.combat(e, [fish, copter]), "")
	assert_eq([Play.hand(e, 0), e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size()], [1, 2], "three drawn, two gone")


func test_leonin_arbiter() -> void:
	var e := _game()
	var cat := Play.put(e, db, 1, BF, "Leonin Arbiter")
	_quiet(e)
	_cast(e, "Rampant Growth")
	assert_eq(_have(e, 0, ["Island"]), [4], "no searching")
	var before := _tapped(e)
	_use(e, cat, 0)
	assert_eq(_tapped(e) - before, 2)
	_cast(e, "Rampant Growth")
	assert_eq(_have(e, 0, ["Island"]), [5], "paid for")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_cast(e, "Rampant Growth")
	assert_eq(_have(e, 0, ["Island"]), [5], "for that turn only")


func test_tsabos_web() -> void:
	var e := _game()
	var works := Play.put(e, db, 1, BF, "Mishra's Factory")
	var plain := Play.put(e, db, 1, BF, "Island")
	works.tapped = true
	plain.tapped = true
	_quiet(e)
	_cast(e, "Tsabo's Web")
	assert_eq(Play.hand(e, 0), 1)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([works.tapped, plain.tapped], [true, false])


func test_jabaris_influence() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [giant]), "")
	e.priority.give(e.state, 0)
	assert_true(not Play.cast(e, 0, Play.put(e, db, 0, HAND, "Jabari's Influence"), [bear.object_id]).ok, "it didn't attack you")
	var f := _game()
	giant = Play.put(f, db, 1, BF, "Hill Giant")
	_quiet(f)
	_next_turn(f, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(f, [giant]), "")
	f.priority.give(f.state, 0)
	_cast(f, "Jabari's Influence", [giant.object_id])
	assert_eq([giant.controller_id, _pt(f, giant)], [0, [2, 3]])


func test_chandra_chill_of_compliance() -> void:
	var e := _game()
	var walker := Play.put(e, db, 0, BF, "Chandra, Chill of Compliance")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_stack(e, 0, ["Shock", "Grizzly Bears"])
	_use(e, walker, 0, [], {}, func(_d: PlayerDecision) -> Variant: return true)
	assert_eq([_in(e, HAND, 0, ["Shock"]), int(walker.counters.get("loyalty", 0))], [[1], 4])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_use(e, walker, 2, [giant.object_id], {"x": 2})
	assert_eq([giant.tapped, int(giant.counters.get("stun", 0)), int(walker.counters.get("loyalty", 0))], [true, 2, 2])


func test_ley_line() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Ley Line")
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	var theirs := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_plus(mine), _plus(theirs)], [0, 1], "their upkeep, their choice")
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_plus(mine), _plus(theirs)], [1, 1])


func test_starving_revenant() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_stack(e, 0, ["Serra Angel", "Shock"])
	var kept := [false, true]
	_cast(e, "Starving Revenant", [], {}, func(d: PlayerDecision) -> Variant: return kept.pop_front() if str(d.prompt).begins_with("Surveil") else null)
	assert_eq([Play.hand(e, 0), Play.life(e, 0), _in(e, GRAVEYARD, 0, ["Shock"])], [1, 37, [1]], "one kept: one card, 3 life")
	for _i in 7:
		Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_cast(e, "Opt")
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [37, 40], "seven permanent cards")
	Play.put(e, db, 0, GRAVEYARD, "Island")
	_cast(e, "Opt")
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [38, 39])


func test_fblthp_the_lost() -> void:
	var e := _game()
	_cast(e, "Fblthp, the Lost")
	assert_eq(Play.hand(e, 0), 1)
	var fb := Play.on_battlefield(e, 0, "Fblthp, the Lost")
	_they_cast(e, "Shock", [fb.object_id])
	assert_eq([_have(e, 0, ["Fblthp, the Lost"]), _in(e, LIBRARY, 0, ["Fblthp, the Lost"])], [[0], [1]])
	var f := _game()
	Play.put(f, db, 0, BF, "Vizier of the Menagerie")
	_quiet(f)
	_stack(f, 0, ["Fblthp, the Lost"])
	var r := Play.cast(f, 0, f.state.objects[int(f.state.zones.get_zone(LIBRARY, 0).object_ids[0])])
	assert_true(r.ok, r.error)
	Play.resolve(f)
	assert_eq(Play.hand(f, 0), 2, "cast from the library")


func test_nightshade_assassin() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	for n in ["Doom Blade", "Walking Corpse", "Zombify", "Shock"]:
		Play.put(e, db, 0, HAND, n)
	_cast(e, "Nightshade Assassin", [], {}, func(d: PlayerDecision) -> Variant: return giant.object_id if d.candidates.has(giant.object_id) else null)
	assert_eq([_have(e, 1, ["Hill Giant"]), Play.hand(e, 0)], [[0], 4], "three black cards shown")


func test_vislor_turlough() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_cast(e, "Vislor Turlough", [], {}, func(_d: PlayerDecision) -> Variant: return true)
	var rogue := Play.on_battlefield(e, 1, "Vislor Turlough")
	assert_true(rogue != null, "they have it")
	assert_true(_is(rogue, {"goaded": true}))
	Play.put(e, db, 1, HAND, "Shock")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.life(e, 1), 40 - Play.hand(e, 1), "their end step, their cards")


func test_radhas_firebrand() -> void:
	var e := _game()
	var brand := Play.put(e, db, 0, BF, "Radha's Firebrand")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	var before := _tapped(e)
	_use(e, brand, 0)
	assert_eq([_pt(e, brand), _tapped(e) - before], [[5, 3], 1], "five basic land types: {R}")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [brand], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([e.has_keyword(bear, "Can't block"), e.has_keyword(giant, "Can't block")], [true, false], "power below 3")


func test_worldsouls_rage() -> void:
	var e := _game()
	Play.put(e, db, 0, HAND, "Mountain")
	Play.put(e, db, 0, GRAVEYARD, "Forest")
	Play.put(e, db, 0, GRAVEYARD, "Shock")
	_cast(e, "Worldsoul's Rage", [FACE], {"x": 3})
	assert_eq([Play.life(e, 1), _have(e, 0, ["Mountain", "Forest"]), _in(e, GRAVEYARD, 0, ["Forest"])], [37, [5, 5], [0]])


func test_guiding_spirit() -> void:
	var e := _game()
	var spirit := Play.put(e, db, 0, BF, "Guiding Spirit")
	Play.put(e, db, 0, GRAVEYARD, "Shock")
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	_quiet(e)
	_use(e, spirit, 0, [ME])
	assert_eq(((e.state.objects[int(e.state.zones.get_zone(LIBRARY, 0).object_ids[0])] as GameObject).definition as CardDefinition).name, "Serra Angel")
	spirit.tapped = false
	_use(e, spirit, 0, [ME])
	assert_eq(_in(e, GRAVEYARD, 0, ["Shock"]), [1], "not a creature card")


func test_heart_of_kiran() -> void:
	var e := _game()
	var ship := Play.put(e, db, 0, BF, "Heart of Kiran")
	var walker := Play.put(e, db, 0, BF, "Chandra, Pyromaster")
	_quiet(e)
	var had := int(walker.counters.get("loyalty", 0))
	_use(e, ship, 0)
	assert_eq([int(walker.counters.get("loyalty", 0)), e.is_creature_now(ship)], [had - 1, true])
	assert_eq(Play.combat(e, [ship]), "")
	assert_eq(Play.life(e, 1), 36)


func test_ashes_of_the_fallen() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var bear := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	var spell := Play.put(e, db, 0, GRAVEYARD, "Shock")
	_cast(e, "Ashes of the Fallen", [], {}, _say(["Zombie"]))
	assert_eq([_is(bear, {"subtype": "Zombie"}), _is(bear, {"subtype": "Bear"}), _is(spell, {"subtype": "Zombie"})], [true, true, false])


func test_dralnus_pet() -> void:
	var e := _game()
	Play.put(e, db, 0, HAND, "Serra Angel")
	_cast(e, "Dralnu's Pet", [], {"kicks": 1})
	var pet := Play.on_battlefield(e, 0, "Dralnu's Pet")
	assert_eq([_plus(pet), e.has_keyword(pet, "Flying"), _in(e, GRAVEYARD, 0, ["Serra Angel"])], [5, true, [1]])
	_cast(e, "Dralnu's Pet")
	assert_eq(Play.count_in(e, BF, 0, "Dralnu's Pet"), 2)


func test_zethi() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Lightning Bolt")
	Play.put(e, db, 0, GRAVEYARD, "Opt")
	_cast(e, "Zethi, Arcane Blademaster", [], {"kicks": 2})
	assert_eq(_in(e, EXILE, 0, ["Lightning Bolt", "Opt"]), [1, 1])
	var monk := Play.on_battlefield(e, 0, "Zethi, Arcane Blademaster")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var had := Play.hand(e, 0)
	assert_eq(Play.combat(e, [monk]), "")
	assert_eq([Play.life(e, 1), Play.hand(e, 0), _in(e, EXILE, 0, ["Lightning Bolt", "Opt"])], [34, had + 1, [1, 1]], "3 from the Bolt's copy, 3 from Zethi")


func test_weftwalking() -> void:
	var e := _game()
	Play.put(e, db, 0, HAND, "Shock")
	Play.put(e, db, 0, GRAVEYARD, "Divination")
	_cast(e, "Weftwalking")
	assert_eq([Play.hand(e, 0), _in(e, GRAVEYARD, 0, ["Divination"])], [7, [0]])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var before := _tapped(e)
	var angel := Play.put(e, db, 0, HAND, "Serra Angel")
	var free := e.kw.face_options(0, angel).filter(func(o: Dictionary) -> bool: return str(o["label"]).to_lower().contains("without paying"))
	assert_eq(free.size(), 1, "the first spell each of your turns")
	assert_true(Play.cast(e, 0, angel, [], free[0]["extra"]).ok)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Serra Angel"]), _tapped(e) - before], [[1], 0])
	assert_eq(e.kw.face_options(0, Play.put(e, db, 0, HAND, "Hill Giant")).filter(func(o: Dictionary) -> bool: return str(o["label"]).to_lower().contains("without paying")).size(), 0)


func test_lost_in_the_maze() -> void:
	var e := _game()
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	var theirs := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Lost in the Maze", [], {"x": 2}, func(d: PlayerDecision) -> Variant:
		for o in [mine, theirs]:
			if d.candidates.has(o.object_id):
				return o.object_id
		return null)
	assert_eq([mine.tapped, theirs.tapped, int(mine.counters.get("stun", 0)), int(theirs.counters.get("stun", 0))], [true, true, 0, 1])
	assert_eq([e.has_keyword(mine, "Hexproof"), e.has_keyword(theirs, "Hexproof")], [true, false])


func test_brine_hag() -> void:
	var e := _game()
	var hag := Play.put(e, db, 1, BF, "Brine Hag")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [giant, bear], {giant: hag}), "")
	assert_eq([_have(e, 0, ["Hill Giant"]), _pt(e, bear)], [[0], [2, 2]], "a 0/2 with 2 damage on it")
	var f := _game()
	hag = Play.put(f, db, 1, BF, "Brine Hag")
	giant = Play.put(f, db, 0, BF, "Shivan Dragon")
	_quiet(f)
	f.add_counters(giant, "+1/+1", 1)
	_block_with(f, giant, hag)
	assert_eq(_pt(f, giant), [1, 3], "base 0/2 and its counter")


func _block_with(e: RulesEngine, a: GameObject, b: GameObject) -> void:
	if e.has_keyword(a, "Flying"):
		e.damage_object_by(a, b, e.power_of(a)) if e.has_method("damage_object_by") else e._damage_object(a, b, e.power_of(a))
		e.sba.check(e)
		Play.resolve(e)
		return
	assert_eq(Play.combat(e, [a], {a: b}), "")


func test_serene_master() -> void:
	var e := _game()
	var monk := Play.put(e, db, 1, BF, "Serene Master")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [giant], {giant: monk}), "")
	assert_eq([_have(e, 0, ["Hill Giant"]), _have(e, 1, ["Serene Master"]), _pt(e, monk)], [[0], [1], [0, 2]])


func test_sengir_the_dark_baron() -> void:
	var e := _game()
	var baron := Play.put(e, db, 0, BF, "Sengir, the Dark Baron")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	e.destroy_permanent(bear)
	Play.resolve(e)
	assert_eq(_plus(baron), 2)


func test_dragon_broodmother() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Dragon Broodmother")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(Play.tokens(e, 0), 1, "each upkeep")
	var t := _token(e, 0)
	assert_eq([_pt(e, t), e.has_keyword(t, "Flying")], [[1, 1], true])
	e.interactive_seats = [0]
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	var fed := [true]
	_next_turn(e, EngineEnums.Step.DRAW, func(d: PlayerDecision) -> Variant:
		var bear := Play.on_battlefield(e, 0, "Grizzly Bears")
		return bear.object_id if bear != null and d.candidates.has(bear.object_id) else (null if fed.is_empty() else false))
	var sizes: Array = []
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		if (e.state.objects[int(id)] as GameObject).is_token:
			sizes.append(e.power_of(e.state.objects[int(id)]))
	sizes.sort()
	assert_eq([sizes, _have(e, 0, ["Grizzly Bears"])], [[1, 3], [0]], "devour 2")


func test_rose_cutthroat_raider() -> void:
	var e := _game()
	var rose := Play.put(e, db, 0, BF, "Rose, Cutthroat Raider")
	_quiet(e)
	assert_eq(Play.combat(e, [rose]), "")
	assert_eq(Play.tokens(e, 0), 1, "a Junk")
	e.state.zones.sacrifice(_token(e, 0).object_id)
	Play.resolve(e)
	assert_eq(_pool(e)[3], 1)


func test_dead_ringers() -> void:
	var e := _game()
	var a := Play.put(e, db, 1, BF, "Serra Angel")
	var b := Play.put(e, db, 1, BF, "Savannah Lions")
	var c := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Dead Ringers", [a.object_id, c.object_id])
	assert_eq(_have(e, 1, ["Serra Angel", "Hill Giant"]), [1, 1], "white and red")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_cast(e, "Dead Ringers", [a.object_id, b.object_id])
	assert_eq(_have(e, 1, ["Serra Angel", "Savannah Lions"]), [0, 0], "both white")


func test_lullmages_domination() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	for _i in 8:
		Play.put(e, db, 1, GRAVEYARD, "Island")
	var before := _tapped(e)
	_cast(e, "Lullmage's Domination", [giant.object_id], {"x": 4})
	assert_eq([giant.controller_id, _tapped(e) - before], [0, 4], "{4}{U}{U}{U} less {3}")


func test_teferi_timeless_voyager() -> void:
	var e := _game()
	var walker := Play.put(e, db, 0, BF, "Teferi, Timeless Voyager")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	walker.counters["loyalty"] = 8
	_use(e, walker, 2, [FACE])
	assert_true(giant.phased_out)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(giant.phased_out, "their untap step doesn't bring it back")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(giant.phased_out, "until the end of your next turn")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(not giant.phased_out)


func test_market_gnome() -> void:
	var e := _game()
	var gnome := Play.put(e, db, 0, BF, "Market Gnome")
	_quiet(e)
	e.destroy_permanent(gnome)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.hand(e, 0)], [41, 1])
	e = _game()
	Play.put(e, db, 0, BF, "Market Gnome")
	var blades := Play.put(e, db, 0, BF, "Spring-Loaded Sawblades")
	_quiet(e)
	_use(e, blades, 0)
	assert_eq([_in(e, EXILE, 0, ["Market Gnome"]), Play.life(e, 0), Play.hand(e, 0)], [[1], 41, 1], "crafted away")
	Play.put(e, db, 0, BF, "Market Gnome")
	_quiet(e)
	_cast(e, "Path to Exile", [Play.on_battlefield(e, 0, "Market Gnome").object_id])
	assert_eq(Play.life(e, 0), 41, "exiled by something else")


func test_chalice_of_the_void() -> void:
	var e := _game()
	_cast(e, "Chalice of the Void", [], {"x": 1})
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 40, "mana value 1")
	_they_cast(e, "Grizzly Bears") if false else _cast(e, "Grizzly Bears")
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [1])


func test_dream_halls() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Dream Halls")
	_quiet(e)
	Play.put(e, db, 0, HAND, "Shock")
	var dragon := Play.put(e, db, 0, HAND, "Shivan Dragon")
	var before := _tapped(e)
	var ways := e.kw.face_options(0, dragon).filter(func(o: Dictionary) -> bool: return str(o["label"]).to_lower().contains("discard"))
	assert_eq(ways.size(), 1)
	assert_true(Play.cast(e, 0, dragon, [], ways[0]["extra"]).ok)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Shivan Dragon"]), _in(e, GRAVEYARD, 0, ["Shock"]), _tapped(e) - before], [[1], [1], 0])
	Play.put(e, db, 0, HAND, "Opt")
	assert_eq(e.kw.face_options(0, Play.put(e, db, 0, HAND, "Hill Giant")).filter(func(o: Dictionary) -> bool: return str(o["label"]).to_lower().contains("discard")).size(), 0, "blue doesn't pay for red")


func test_lively_dirge() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Memnite")
	Play.put(e, db, 0, GRAVEYARD, "Shivan Dragon")
	_stack(e, 0, ["Serra Angel"])
	_cast(e, "Lively Dirge", [], {"modes": [0, 1]})
	assert_eq([_have(e, 0, ["Grizzly Bears", "Memnite", "Shivan Dragon"]), _in(e, GRAVEYARD, 0, ["Serra Angel"])], [[1, 1, 0], [1]])


func test_way_of_the_mind_sculptor() -> void:
	var e := _game()
	_cast(e, "Way of the Mind Sculptor")
	var jace := _token(e, 0)
	assert_true(jace != null, "a Jace")
	assert_eq(int(jace.counters.get("loyalty", 0)), 5)
	var walker := Play.put(e, db, 0, BF, "Teferi, Timeless Voyager")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_use(e, walker, 1, [giant.object_id])
	assert_eq(Play.hand(e, 0), 1, "three counters removed")


func test_harsh_justice() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_true(not Play.cast(e, 0, Play.put(e, db, 0, HAND, "Harsh Justice")).ok, "only when you're attacked")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	e.priority.give(e.state, 0)
	_cast(e, "Harsh Justice")
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [37, 37])


func test_ore_rich_stalactite() -> void:
	var e := _game()
	var rock := Play.put(e, db, 0, BF, "Ore-Rich Stalactite")
	_quiet(e)
	for _i in 4:
		Play.put(e, db, 0, GRAVEYARD, "Lightning Bolt")
	_use(e, rock, 0)
	var back := Play.on_battlefield(e, 0, "Cosmium Catalyst")
	assert_true(back != null and _in(e, EXILE, 0, ["Lightning Bolt"]) == [4])
	_use(e, back, 0)
	assert_eq([_in(e, EXILE, 0, ["Lightning Bolt"]), Play.life(e, 1)], [[3], 37])


func test_clone_shell() -> void:
	var e := _game()
	_stack(e, 0, ["Island", "Serra Angel", "Shock", "Island"])
	e.interactive_seats = [0]
	_cast(e, "Clone Shell", [], {}, _say(["Serra Angel"]))
	e.interactive_seats = []
	assert_eq(_in(e, EXILE, 0, ["Serra Angel"]), [1])
	assert_true((e.state.objects[int(e.state.zones.get_zone(EXILE, 0).object_ids[0])] as GameObject).face_down)
	e.destroy_permanent(Play.on_battlefield(e, 0, "Clone Shell"))
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Serra Angel"]), [1])


func test_summoners_egg() -> void:
	var e := _game()
	Play.put(e, db, 0, HAND, "Shivan Dragon")
	_cast(e, "Summoner's Egg")
	assert_eq(_in(e, EXILE, 0, ["Shivan Dragon"]), [1])
	e.destroy_permanent(Play.on_battlefield(e, 0, "Summoner's Egg"))
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Shivan Dragon"]), [1])
	Play.put(e, db, 0, HAND, "Shock")
	_cast(e, "Summoner's Egg")
	e.destroy_permanent(Play.on_battlefield(e, 0, "Summoner's Egg"))
	Play.resolve(e)
	assert_eq(e.state.zones.get_zone(EXILE, 0).object_ids.map(func(id: Variant) -> bool: return (e.state.objects[int(id)] as GameObject).face_down), [false], "turned up, not a creature")


func test_rage_extractor() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Rage Extractor")
	_quiet(e)
	_cast(e, "Gut Shot", [FACE], {}, func(d: PlayerDecision) -> Variant: return FACE if d.candidates.has(FACE) else null)
	assert_eq(Play.life(e, 1), 38, "1 and 1")
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 36, "no {R/P} in it")


func test_danitha() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Holy Strength")
	_cast(e, "Danitha, Benalia's Hope")
	var knight := Play.on_battlefield(e, 0, "Danitha, Benalia's Hope")
	assert_eq([_pt(e, knight), Play.on_battlefield(e, 0, "Holy Strength").attached_to], [[5, 6], knight.object_id])


func test_hedge_shredder() -> void:
	var e := _game()
	var car := Play.put(e, db, 0, BF, "Hedge Shredder")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_stack(e, 0, ["Island", "Mountain"])
	_crew(e, car)
	assert_eq(Play.combat(e, [car]), "")
	assert_eq([_have(e, 0, ["Island", "Mountain"]), e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size()], [[5, 5], 0])


func test_outmaneuver() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var wall := Play.put(e, db, 1, BF, "Wall of Wood")
	_quiet(e)
	assert_eq(Play.combat(e, [giant], {giant: wall}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	e.priority.give(e.state, 0)
	_cast(e, "Outmaneuver", [giant.object_id], {"x": 1})
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([Play.life(e, 1), wall.damage_marked], [37, 0])


func test_bruenor_battlehammer() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Bruenor Battlehammer")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var axe := Play.put(e, db, 0, BF, "Bonesplitter")
	var blade := Play.put(e, db, 0, BF, "Godsend")
	_quiet(e)
	var before := _tapped(e)
	_use(e, blade, 0, [bear.object_id])
	assert_eq(_tapped(e) - before, 0, "the first equip is free")
	_use(e, axe, 0, [bear.object_id])
	assert_eq([_tapped(e) - before, _pt(e, bear)], [1, [2 + 3 + 2 + 4, 5]], "+2/+0 for each Equipment")
