@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, first part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Cartographer's Hawk", "Consuming Blob", "Eshki, Temur's Roar", "Firion, Wild Rose Warrior", "Gilded Drake", "Jacob Frye", "Kraul Harpooner", "Loxodon Peacekeeper",
	"Memory Theft", "Neriv, Crackling Vanguard", "Precursor Golem", "Rottenmouth Viper", "Stitcher Geralf", "The Kingpin of Crime", "Threats Undetected",
	"Whispersteel Dagger", "Alacrian Armory", "Bloatfly Swarm", "Cherished Hatchling", "Espers to Magicite", "Legion's Initiative", "Lucy MacLean, Positively Armed",
	"Memory Vessel", "Winds of Abandon", "Deep Gnome Terramancer", "Expropriate", "Kaito, Dancing Shadow", "Lightstall Inquisitor", "Oblivious Bookworm",
	"Rashmi, Eternities Crafter", "Sinister Concierge", "The Parting of the Ways", "Tide of War", "Urabrask", "Xander's Pact", "Cloak and Dagger, Entwined",
	"Hordewing Skaab", "Kalitas, Bloodchief of Ghet", "The Beamtown Bullies", "Shadow Kin", "Spelltwine", "Tithe", "Warren Weirding", "Yannik, Scavenging Sentinel",
	"Back for Seconds", "Captain Howler, Sea Scourge", "Conduit of Worlds", "Emeria Shepherd", "Faerie Artisans", "Ink-Treader Nephilim", "Lost in Thought",
	"Cait, Cage Brawler", "Cmdr. Troi, Outgoing Empath", "Fabrication Foundry", "Long Rest", "Martyrdom", "Matoc, Lavamancer", "Meeting of the Five",
	"Mercurial Transformation", "Nazgûl Battle-Mace", "Ochre Jelly", "Petra Sphinx", "Reptilian Recruiter", "Rekindling Phoenix", "Sauron's Ransom",
	"Sea Gate Stormcaller", "Thranduil's Decree", "Titania's Song", "Veil of Summer", "Xathrid Demon", "Ratonhnhaké꞉ton", "Gargantuan Gorilla", "Boros Fury-Shield",
	"Anowon, the Ruin Thief", "Tolabow, Loch Rascal", "Balduvian Shaman", "Kang Dynasty", "Lolth, Spider Queen", "Snowfall", "Proft's Eidetic Memory", "Gaze of Pain",
	"Opportunistic Dragon", "Throne of the Grim Captain", "Wernog, Rider's Chaplain"]
const BODIES := [
	"Plains", "Forest", "Shock", "Grizzly Bears", "Hill Giant", "Air Elemental", "Colossal Dreadmaw", "Vulshok Morningstar", "Serra Angel", "Royal Assassin",
	"Bonecrusher Giant", "Lightning Bolt", "Island", "Llanowar Elves", "Swamp", "Smuggler's Copter", "Quilled Charger", "Raise the Alarm", "Rampant Growth",
	"Battering Craghorn", "Runeclaw Bear", "Wall of Air", "Walking Corpse", "Darksteel Colossus", "Divination", "Goblin Piker", "Rod of Ruin", "Tormenting Voice",
	"Giant Growth", "Volrath's Curse", "Geistlight Snare", "Intruder Alarm", "Doomed Traveler", "Drogskol Captain", "Volrath's Dungeon", "Leonin Scimitar",
	"Icy Manipulator", "Eldrazi Devastator", "Woolly Thoctar", "Shivan Dragon", "Vexing Arcanix", "Basking Rootwalla", "Mountain", "Opt", "Terror", "Counterspell",
	"Leonin Arbiter", "Circle of Protection: Red", "Merfolk of the Pearl Trident", "Rigging Runner", "Child of Night", "Ulamog's Crusher"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_plover_lines"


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


func test_cartographers_hawk() -> void:
	var e := _game()
	var hawk := Play.put(e, db, 0, BF, "Cartographer's Hawk")
	_quiet(e)
	_stack(e, 0, ["Plains"])
	assert_eq(Play.combat(e, [hawk]), "")
	assert_eq([_have(e, 0, ["Cartographer's Hawk"]), _lands_of(e, 0)], [[1], 20], "they don't have more lands")
	e = _game()
	hawk = Play.put(e, db, 0, BF, "Cartographer's Hawk")
	Play.lands(e, db, 1, "Forest", 1)
	_quiet(e)
	_stack(e, 0, ["Plains"])
	assert_eq(Play.combat(e, [hawk]), "")
	assert_eq([_have(e, 0, ["Cartographer's Hawk"]), _in(e, HAND, 0, ["Cartographer's Hawk"]), _lands_of(e, 0)], [[0], [1], 21])


func test_consuming_blob() -> void:
	var e := _game()
	var blob := Play.put(e, db, 0, BF, "Consuming Blob")
	_quiet(e)
	for card in ["Shock", "Grizzly Bears", "Forest"]:
		Play.put(e, db, 0, GRAVEYARD, card)
	assert_eq(_pt(e, blob), [3, 4])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	e.sba.check(e)
	assert_eq(Play.tokens(e, 0), 1)
	assert_eq(_pt(e, _token_of(e, 0)), [3, 4])


func test_eshki() -> void:
	var e := _game()
	var eshki := Play.put(e, db, 0, BF, "Eshki, Temur's Roar")
	_quiet(e)
	_cast(e, "Hill Giant")
	assert_eq([_plus(eshki), Play.hand(e, 0)], [1, 0])
	_cast(e, "Air Elemental")
	assert_eq([_plus(eshki), Play.hand(e, 0), Play.life(e, 1)], [2, 1, 40])
	_cast(e, "Colossal Dreadmaw")
	assert_eq([_plus(eshki), Play.hand(e, 0), Play.life(e, 1)], [3, 2, 35])


func test_firion() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Firion, Wild Rose Warrior")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Vulshok Morningstar")
	assert_eq(Play.tokens(e, 0), 1)
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		if (e.state.objects[id] as GameObject).controller_id == 0 and e._is_land(e.state.objects[id]):
			(e.state.objects[id] as GameObject).tapped = true
	var copy := _token_of(e, 0)
	_use(e, copy, 0, [bears.object_id])
	assert_eq([_pt(e, bears), e.has_keyword(bears, "Haste")], [[4, 4], true], "its equip {2} is free")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Vulshok Morningstar"])], [0, [1]])


func test_gilded_drake() -> void:
	var e := _game()
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Gilded Drake", [], {}, _take(["Serra Angel"]))
	assert_eq([angel.controller_id, _have(e, 1, ["Gilded Drake"])], [0, [1]])
	e = _game()
	_cast(e, "Gilded Drake")
	assert_eq(_in(e, GRAVEYARD, 0, ["Gilded Drake"]), [1], "nothing to exchange it for")
	## (the creature is gone before the ability resolves: it still does, and the Drake goes)
	e = _game()
	angel = Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	Play.put(e, db, 0, BF, "Gilded Drake")
	e.process_zone_events()
	assert_eq((e.state.stack as MagicStack).entries.size(), 1)
	e.destroy_permanent(angel)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq(_in(e, GRAVEYARD, 0, ["Gilded Drake"]), [1])


func test_jacob_frye() -> void:
	var e := _game()
	var jacob := Play.put(e, db, 0, BF, "Jacob Frye")
	Play.put(e, db, 0, GRAVEYARD, "Royal Assassin")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [jacob]), "")
	assert_eq([_have(e, 0, ["Royal Assassin"]), Play.tokens(e, 0), _in(e, EXILE, 0, ["Royal Assassin"]), _in(e, GRAVEYARD, 0, ["Hill Giant"])], [[1], 1, [1], [1]])


func test_kraul_harpooner() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 1, BF, "Air Elemental")
	_quiet(e)
	_cast(e, "Kraul Harpooner", [], {}, _take(["Air Elemental"]))
	assert_eq([_in(e, GRAVEYARD, 1, ["Air Elemental"]), _in(e, GRAVEYARD, 0, ["Kraul Harpooner"])], [[1], [1]], "5 damage each way enough")


func test_loxodon_peacekeeper() -> void:
	var e := _game()
	var ele := Play.put(e, db, 0, BF, "Loxodon Peacekeeper")
	_quiet(e)
	_them(e).life = 30
	_my_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(ele.controller_id, 1)
	e = _game()
	ele = Play.put(e, db, 0, BF, "Loxodon Peacekeeper")
	_quiet(e)
	e.interactive_seats = [0]
	_my_turn(e, EngineEnums.Step.UPKEEP, func(d: PlayerDecision) -> Variant: return 1 if d.link.begins_with("lowest") else null)
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return 1 if d.link.begins_with("lowest") else null)
	assert_eq(ele.controller_id, 1, "tied: your choice")


func test_memory_theft() -> void:
	var e := _game()
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, EXILE, "Bonecrusher Giant")
	_quiet(e)
	_cast(e, "Memory Theft", [FACE])
	assert_eq(_in(e, GRAVEYARD, 1, ["Shock", "Bonecrusher Giant"]), [1, 1])


func test_neriv() -> void:
	for lead in [true, false]:
		var e := _game()
		var neriv := Play.put(e, db, 0, BF, "Neriv, Crackling Vanguard")
		neriv.is_commander = lead
		Play.resolve(e)
		assert_eq(Play.tokens(e, 0), 2)
		_stack(e, 0, ["Shock", "Shock"])
		assert_eq(Play.combat(e, [neriv]), "")
		assert_eq(_exiled(e, 0).size(), 1, "two tokens, one name")
		assert_eq(e.can_play_from_exile(0, _exiled(e, 0)[0]), lead)


func test_precursor_golem() -> void:
	var e := _game()
	_cast(e, "Precursor Golem")
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Precursor Golem"])], [2, [1]])
	_they_cast(e, "Lightning Bolt", [Play.on_battlefield(e, 0, "Precursor Golem").object_id])
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Precursor Golem"])], [0, [0]], "a Bolt for every Golem")


func test_rottenmouth_viper() -> void:
	var e := _game()
	var viper := Play.put(e, db, 0, BF, "Rottenmouth Viper")
	_quiet(e)
	viper.counters["blight"] = 2
	assert_eq(Play.combat(e, [viper]), "")
	assert_eq([int(viper.counters["blight"]), Play.life(e, 1)], [3, 40 - 12 - 6])


func test_stitcher_geralf() -> void:
	var e := _game()
	var geralf := Play.put(e, db, 0, BF, "Stitcher Geralf")
	_quiet(e)
	_stack(e, 0, ["Hill Giant", "Colossal Dreadmaw", "Shock"])
	_stack(e, 1, ["Air Elemental", "Island", "Island"])
	_use(e, geralf, 0)
	assert_eq([_exiled(e, 0).size(), _exiled(e, 1).size(), _pt(e, _token_of(e, 0))], [1, 1, [10, 10]])


func test_kingpin_of_crime() -> void:
	var e := _game()
	var king := Play.put(e, db, 0, BF, "The Kingpin of Crime")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [king, bears], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _yes()), "")
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [38, 33], "five for the Kingpin, two for the Bears")


func test_threats_undetected() -> void:
	var e := _game()
	_stack(e, 0, ["Llanowar Elves", "Grizzly Bears", "Hill Giant", "Air Elemental"])
	_cast(e, "Threats Undetected")
	assert_eq([Play.hand(e, 0), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [2, 12])
	assert_eq(_in(e, HAND, 0, ["Air Elemental"]), [0], "the rival sends the best ones back")


func test_whispersteel_dagger() -> void:
	var e := Play.new_game(db, "Island")
	e.cards = db
	Play.lands(e, db, 0, "Swamp", 5)
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_wear(e, "Whispersteel Dagger", giant)
	var angel := Play.put(e, db, 1, GRAVEYARD, "Serra Angel")
	var own := Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	_quiet(e)
	assert_eq(Play.combat(e, [giant]), "")
	assert_eq(Play.life(e, 1), 35)
	assert_eq(KeywordRules.OwnCasts.ZoneCasts.open_for(e, 0, own).size(), 0, "only from theirs")
	var ways: Array = KeywordRules.OwnCasts.ZoneCasts.open_for(e, 0, angel)
	assert_eq(ways.size(), 1)
	var r := Play.cast(e, 0, angel, [], {"mode": "own_cast", "own_idx": str(ways[0]["key"])})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Serra Angel"]), [1], "paid with Swamps")


func test_alacrian_armory() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Alacrian Armory")
	var copter := Play.put(e, db, 0, BF, "Smuggler's Copter")
	_quiet(e)
	assert_false(e.is_creature_now(copter))
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_true(e.is_creature_now(copter))
	assert_eq(_pt(e, copter), [3, 4])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_false(e.is_creature_now(copter))
	e = _game()
	Play.put(e, db, 0, BF, "Alacrian Armory")
	var mount := Play.put(e, db, 0, BF, "Quilled Charger")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq(int(mount.marks.get("saddled_turn", -1)), e.state.turn_number)


func test_bloatfly_swarm() -> void:
	var e := _game()
	_cast(e, "Bloatfly Swarm")
	var fly := Play.on_battlefield(e, 0, "Bloatfly Swarm")
	assert_eq(_plus(fly), 5)
	_cast(e, "Shock", [fly.object_id])
	assert_eq([_plus(fly), fly.damage_marked, _me(e).rad, _them(e).rad], [3, 0, 2, 2])


func test_cherished_hatchling() -> void:
	var e := _game()
	var egg := Play.put(e, db, 0, BF, "Cherished Hatchling")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Shock", [egg.object_id])
	Play.to_step(e, EngineEnums.Step.END)
	e.priority.give(e.state, 0)
	e.interactive_seats = [0]
	_cast(e, "Colossal Dreadmaw", [], {}, _take(["Hill Giant"]))
	assert_eq([_have(e, 0, ["Colossal Dreadmaw"]), _in(e, GRAVEYARD, 1, ["Hill Giant"]), giant.zone], [[1], [1], BF])


func test_espers_to_magicite() -> void:
	var e := _game()
	for card in ["Air Elemental", "Shock", "Grizzly Bears"]:
		Play.put(e, db, 1, GRAVEYARD, card)
	_quiet(e)
	_cast(e, "Espers to Magicite")
	var gem := _token_of(e, 0)
	assert_eq([_exiled(e, 1).size(), gem != null], [3, true])
	assert_eq([Query.called(gem), e.is_creature_now(gem), Query._matches(gem, gem, {"type": "artifact"})], ["Air Elemental", false, true])


func test_legions_initiative() -> void:
	var e := _game()
	var plan := Play.put(e, db, 0, BF, "Legion's Initiative")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_use(e, plan, 0)
	assert_eq(_in(e, EXILE, 0, ["Grizzly Bears", "Hill Giant", "Legion's Initiative"]), [1, 1, 1])
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Grizzly Bears", "Hill Giant"]), [1, 1])
	assert_true(e.has_keyword(Play.on_battlefield(e, 0, "Hill Giant"), "Haste"))


func test_lucy_maclean() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Lucy MacLean, Positively Armed")
	_quiet(e)
	_cast(e, "Raise the Alarm")
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1), Play.hand(e, 0)], [2, 1, 1])


func test_memory_vessel() -> void:
	var e := _game()
	var jar := Play.put(e, db, 0, BF, "Memory Vessel")
	var held := Play.put(e, db, 0, HAND, "Shock")
	_quiet(e)
	_stack(e, 0, ["Grizzly Bears"])
	_use(e, jar, 0)
	assert_eq([_exiled(e, 0).size(), _exiled(e, 1).size()], [8, 7], "seven each, and the Vessel")
	assert_true(e._cast_forbidden(held))
	var bears: GameObject = _all_of(e, EXILE, 0, "Grizzly Bears")[0]
	var r := Play.cast(e, 0, bears)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [1])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_false(e._cast_forbidden(held))
	assert_false(e.can_play_from_exile(0, _all_of(e, EXILE, 0, "Island")[0]))


func test_winds_of_abandon() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Winds of Abandon", [giant.object_id])
	assert_eq([_lands_of(e, 1), _lands_of(e, 0), _exiled(e, 1).size()], [21, 20, 1])
	e = _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Winds of Abandon", [], {"mode": "overload"})
	assert_eq([_lands_of(e, 1), _have(e, 1, ["Hill Giant", "Grizzly Bears"]), _have(e, 0, ["Grizzly Bears"])], [22, [0, 0], [1]])


func test_deep_gnome_terramancer() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Deep Gnome Terramancer")
	_quiet(e)
	_stack(e, 0, ["Plains", "Plains"])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var land := Play.put(e, db, 1, HAND, "Forest")
	var r := e.submit(Fixtures.play_land(1, land.object_id))
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_lands_of(e, 1), _lands_of(e, 0)], [21, 20], "played")
	r = Play.cast(e, 1, Play.put(e, db, 1, HAND, "Rampant Growth"))
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_lands_of(e, 1), _lands_of(e, 0)], [22, 21], "put onto the battlefield")


func test_expropriate() -> void:
	var e := _game()
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	e.interactive_seats = [0, 1]
	_cast(e, "Expropriate", [], {}, func(d: PlayerDecision) -> Variant:
		return _say(["Serra Angel"] + (["Time", "time"] if d.player_id == 0 else ["Money", "money"])).call(d))
	assert_eq([e.state.extra_turns.size(), angel.controller_id, _in(e, EXILE, 0, ["Expropriate"])], [1, 0, [1]])


func test_kaito_dancing_shadow() -> void:
	var e := _game()
	var kaito := _level(e, "Kaito, Dancing Shadow", 5)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _take(["Grizzly Bears"])), "")
	assert_eq(_in(e, HAND, 0, ["Grizzly Bears"]), [1])
	_use(e, kaito, 1)
	_use(e, kaito, 1)
	assert_eq(Play.hand(e, 0), 3, "two loyalty abilities")
	assert_false(Play.activate(e, 0, kaito, Play.ability(kaito, &"ACTIVATED", 1)).ok)


func test_lightstall_inquisitor() -> void:
	var e := _game()
	Play.put(e, db, 1, HAND, "Shock")
	_quiet(e)
	_cast(e, "Lightstall Inquisitor")
	var shock: GameObject = _exiled(e, 1)[0]
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq((e.kw.plan(1, shock, {})["cost"] as ManaCost).cmc(), 2)
	e = _game()
	Play.put(e, db, 1, HAND, "Forest")
	_quiet(e)
	_cast(e, "Lightstall Inquisitor")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var r := e.submit(Fixtures.play_land(1, _exiled(e, 1)[0].object_id))
	assert_true(r.ok, r.error)
	assert_eq(_lands_of(e, 1), 21)
	var newest: GameObject = e.state.objects[e.state.zones.get_zone(BF, 0).object_ids.max()]
	assert_true(newest.tapped)


func test_oblivious_bookworm() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Oblivious Bookworm")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.hand(e, 0), e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size()], [0, 1])
	e = _game()
	Play.put(e, db, 0, BF, "Oblivious Bookworm")
	_quiet(e)
	_face_down(e, "Battering Craghorn", "morph")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.hand(e, 0), e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size()], [1, 0], "something came in face down")


func test_rashmi() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Rashmi, Eternities Crafter")
	_quiet(e)
	_stack(e, 0, ["Llanowar Elves"])
	_cast(e, "Grizzly Bears")
	assert_eq([_have(e, 0, ["Llanowar Elves"]), _tapped(e)], [[1], 2])
	_cast(e, "Hill Giant")
	assert_eq(Play.hand(e, 0), 0, "only the first spell")
	e = _game()
	Play.put(e, db, 0, BF, "Rashmi, Eternities Crafter")
	_quiet(e)
	_stack(e, 0, ["Runeclaw Bear"])
	_cast(e, "Grizzly Bears")
	assert_eq([_have(e, 0, ["Runeclaw Bear"]), _in(e, HAND, 0, ["Runeclaw Bear"])], [[0], [1]], "not lesser")


func test_sinister_concierge() -> void:
	var e := _game()
	var help := Play.put(e, db, 0, BF, "Sinister Concierge")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Shock", [help.object_id], {}, _take(["Hill Giant"]))
	assert_eq([_in(e, EXILE, 0, ["Sinister Concierge"]), _in(e, EXILE, 1, ["Hill Giant"])], [[1], [1]])
	assert_eq([int((_exiled(e, 0)[0] as GameObject).counters["time"]), int((_exiled(e, 1)[0] as GameObject).counters["time"])], [3, 3])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq([int((_exiled(e, 0)[0] as GameObject).counters["time"]), int((_exiled(e, 1)[0] as GameObject).counters["time"])], [3, 2], "their upkeep")


func test_parting_of_the_ways() -> void:
	var e := _game()
	_stack(e, 0, ["Grizzly Bears", "Hill Giant", "Shock", "Island", "Forest"])
	var saga := Play.put(e, db, 0, BF, "The Parting of the Ways")
	_quiet(e)
	saga.counters.erase("lore")
	e.triggers.add_lore(e, saga, 1)
	Play.resolve(e)
	var left := {}
	for o in _exiled(e, 0):
		left[Query.called(o)] = int((o as GameObject).counters.get("time", 0))
	assert_eq(left, {"Grizzly Bears": 2, "Hill Giant": 4, "Shock": 1, "Island": 0, "Forest": 0})
	_my_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e, _face())
	assert_eq(_in(e, EXILE, 0, ["Shock", "Grizzly Bears"]), [0, 1], "the last counter came off Shock")


func test_tide_of_war() -> void:
	var got := {}
	for n in 12:
		var e := _game()
		Play.put(e, db, 0, BF, "Tide of War")
		var giant := Play.put(e, db, 0, BF, "Hill Giant")
		var wall := Play.put(e, db, 1, BF, "Wall of Air")
		var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
		_quiet(e)
		e.state.rng.setup(n * 977 + 3)
		assert_eq(Play.combat(e, [giant, bears], {giant: wall}, EngineEnums.Step.END_COMBAT), "")
		var left := [_have(e, 0, ["Hill Giant"])[0], _have(e, 1, ["Wall of Air"])[0], _have(e, 0, ["Grizzly Bears"])[0]]
		assert_true(left in [[1, 0, 1], [0, 1, 1]], str(left))
		got[left] = true
	assert_eq(got.size(), 2, "both happen")


func test_urabrask() -> void:
	var e := _game()
	var praetor := Play.put(e, db, 0, BF, "Urabrask")
	_quiet(e)
	for _i in 3:
		_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 40 - 6 - 3)
	_use(e, praetor, 0)
	var work: GameObject = _all_of(e, BF, 0, "The Great Work")[0]
	assert_eq([int(work.counters["lore"]), Play.life(e, 1)], [1, 28])
	e.triggers.add_lore(e, work, 1)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 3)
	Play.put(e, db, 1, GRAVEYARD, "Lightning Bolt")
	e.triggers.add_lore(e, work, 1)
	Play.resolve(e)
	e.sba.check(e)
	assert_eq([_all_of(e, BF, 0, "The Great Work").size(), _have(e, 0, ["Urabrask"])], [0, [1]])
	var bolt: GameObject = _all_of(e, GRAVEYARD, 1, "Lightning Bolt")[0]
	assert_eq(KeywordRules.OwnCasts.ZoneCasts.open_for(e, 0, bolt).size(), 1)


func test_xanders_pact() -> void:
	var e := _game()
	_stack(e, 1, ["Hill Giant"])
	_cast(e, "Xander's Pact")
	var giant: GameObject = _exiled(e, 1)[0]
	var tapped := _tapped(e)
	var r := Play.cast(e, 0, giant)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Hill Giant"]), Play.life(e, 0), _tapped(e)], [[1], 36, tapped])


func test_cloak_and_dagger() -> void:
	var e := _game()
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Forest")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Cloak and Dagger, Entwined", [], {}, _take(["Serra Angel"]))
	assert_eq([_in(e, EXILE, 1, ["Serra Angel", "Shock"]), angel.zone], [[1, 0], BF])
	e.destroy_permanent(Play.on_battlefield(e, 0, "Cloak and Dagger, Entwined"))
	e.sba.check(e)
	Play.resolve(e)
	assert_eq(_have(e, 1, ["Serra Angel"]), [1], "back when they leave")
	e = _game()
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Forest")
	_quiet(e)
	_cast(e, "Cloak and Dagger, Entwined")
	assert_eq(_in(e, EXILE, 1, ["Shock", "Forest"]), [1, 0])


func test_hordewing_skaab() -> void:
	var e := _game()
	var skaab := Play.put(e, db, 0, BF, "Hordewing Skaab")
	var pal := Play.put(e, db, 0, BF, "Walking Corpse")
	_quiet(e)
	assert_true(e.has_keyword(pal, "Flying"))
	assert_eq(Play.combat(e, [skaab, pal]), "")
	assert_eq([Play.life(e, 1), Play.hand(e, 0), e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size()], [35, 0, 1], "one card for one opponent, then one away")


func test_kalitas_bloodchief() -> void:
	var e := _game()
	var kalitas := Play.put(e, db, 0, BF, "Kalitas, Bloodchief of Ghet")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_use(e, kalitas, 0, [angel.object_id])
	var vamp := _token_of(e, 0)
	assert_eq([_pt(e, vamp), Array(vamp.colors_now()), e.layers.has_subtype(e.state, vamp, "Vampire")], [[4, 4], ["B"], true])
	e = _game()
	kalitas = Play.put(e, db, 0, BF, "Kalitas, Bloodchief of Ghet")
	var rock := Play.put(e, db, 1, BF, "Darksteel Colossus")
	_quiet(e)
	_use(e, kalitas, 0, [rock.object_id])
	assert_eq([Play.tokens(e, 0), rock.zone], [0, BF], "indestructible")


func test_beamtown_bullies() -> void:
	var e := _game()
	var gang := Play.put(e, db, 0, BF, "The Beamtown Bullies")
	var dead := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	assert_false(Play.activate(e, 0, gang, Play.ability(gang), [FACE, dead.object_id]).ok, "not in your own turn")
	e.priority.give(e.state, 0)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.priority.give(e.state, 0)
	_use(e, gang, 0, [FACE, dead.object_id])
	var giant := Play.on_battlefield(e, 1, "Hill Giant")
	assert_eq([giant != null, e.has_keyword(giant, "Haste"), giant.goaded_by.has(0)], [true, true, true])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_in(e, EXILE, 0, ["Hill Giant"]), [1])


func test_shadow_kin() -> void:
	var e := _game()
	var kin := Play.put(e, db, 0, BF, "Shadow Kin")
	_quiet(e)
	_stack(e, 0, ["Island", "Hill Giant", "Shock"])
	_stack(e, 1, ["Island", "Air Elemental", "Shock"])
	e.interactive_seats = [0]
	_my_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e, _take(["Air Elemental"]))
	assert_eq([Query.called(kin), _pt(e, kin), _in(e, EXILE, 1, ["Air Elemental"])], ["Air Elemental", [4, 4], [1]])
	_stack(e, 0, ["Island", "Hill Giant", "Shock"])
	_my_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e, _take(["Hill Giant"]))
	assert_eq([Query.called(kin), _pt(e, kin)], ["Hill Giant", [3, 3]], "it kept the ability")


func test_spelltwine() -> void:
	var e := _game()
	var mine := Play.put(e, db, 0, GRAVEYARD, "Divination")
	var theirs := Play.put(e, db, 1, GRAVEYARD, "Lightning Bolt")
	_quiet(e)
	_cast(e, "Spelltwine", [mine.object_id, theirs.object_id], {}, _face())
	Play.resolve(e, _face())
	assert_eq([Play.hand(e, 0), Play.life(e, 1), _in(e, EXILE, 0, ["Spelltwine", "Divination"]), _in(e, EXILE, 1, ["Lightning Bolt"])], [2, 37, [1, 1], [1]])


func test_tithe() -> void:
	var e := _game()
	_stack(e, 0, ["Plains", "Plains", "Plains"])
	_cast(e, "Tithe", [FACE])
	assert_eq(Play.hand(e, 0), 1)
	Play.lands(e, db, 1, "Forest", 1)
	_cast(e, "Tithe", [FACE])
	assert_eq(Play.hand(e, 0), 3)


func test_warren_weirding() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Goblin Piker")
	_quiet(e)
	_cast(e, "Warren Weirding", [FACE])
	assert_eq([Play.tokens(e, 1), Play.tokens(e, 0), e.has_keyword(_token_of(e, 1), "Haste")], [2, 0, true])
	e = _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Warren Weirding", [FACE])
	assert_eq([Play.tokens(e, 1), _have(e, 1, ["Hill Giant"])], [0, [0]])


func test_yannik() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Hill Giant")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Yannik, Scavenging Sentinel"))
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		if d.link.contains("target") or d.link.contains("t_") or d.link.contains("split"):
			return _say(["Grizzly Bears"]).call(d)
		return _say(["Hill Giant"]).call(d))
	assert_eq([_in(e, EXILE, 0, ["Hill Giant"]), _plus(bears) + _plus(Play.on_battlefield(e, 0, "Yannik, Scavenging Sentinel"))], [[1], 3])


func test_back_for_seconds() -> void:
	var e := _game()
	var one := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	var two := Play.put(e, db, 0, GRAVEYARD, "Colossal Dreadmaw")
	_cast(e, "Back for Seconds", [one.object_id, two.object_id])
	assert_eq([_in(e, HAND, 0, ["Hill Giant", "Colossal Dreadmaw"]), _have(e, 0, ["Hill Giant"])], [[1, 1], [0]])
	e = _game()
	one = Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	two = Play.put(e, db, 0, GRAVEYARD, "Colossal Dreadmaw")
	Play.put(e, db, 0, BF, "Rod of Ruin")
	_quiet(e)
	_cast(e, "Back for Seconds", [one.object_id, two.object_id], {"bargain": true})
	assert_eq([_in(e, HAND, 0, ["Hill Giant", "Colossal Dreadmaw"]), _have(e, 0, ["Hill Giant"])], [[0, 1], [1]])


func test_captain_howler() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Captain Howler, Sea Scourge")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	Play.put(e, db, 0, HAND, "Shock")
	Play.put(e, db, 0, HAND, "Shock")
	_cast(e, "Tormenting Voice", [], {}, _take(["Grizzly Bears"]))
	assert_eq(_pt(e, bears), [4, 2])
	var had := Play.hand(e, 0)
	assert_eq(Play.combat(e, [bears]), "")
	assert_eq([Play.life(e, 1), Play.hand(e, 0)], [36, had + 1])


func test_conduit_of_worlds() -> void:
	var e := _game()
	var gate := Play.put(e, db, 0, BF, "Conduit of Worlds")
	var bears := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	var land := Play.put(e, db, 0, GRAVEYARD, "Forest")
	_quiet(e)
	_use(e, gate, 0, [bears.object_id])
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _tapped(e)], [[1], 3], "paid for")
	assert_true(e._cast_forbidden(Play.put(e, db, 0, HAND, "Shock")))
	var r := e.submit(Fixtures.play_land(0, land.object_id))
	assert_true(r.ok, r.error)
	e = _game()
	gate = Play.put(e, db, 0, BF, "Conduit of Worlds")
	bears = Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	_use(e, gate, 0, [bears.object_id])
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [0], "you cast a spell before")


func test_emeria_shepherd() -> void:
	for land in ["Forest", "Plains"]:
		var e := _game()
		Play.put(e, db, 0, BF, "Emeria Shepherd")
		Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
		_quiet(e)
		var r := e.submit(Fixtures.play_land(0, Play.put(e, db, 0, HAND, land).object_id))
		assert_true(r.ok, r.error)
		Play.resolve(e, _yes())
		assert_eq([_have(e, 0, ["Hill Giant"])[0], _in(e, HAND, 0, ["Hill Giant"])[0]], [1, 0] if land == "Plains" else [0, 1], land)


func test_faerie_artisans() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Faerie Artisans")
	_quiet(e)
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.resolve(e)
	var copy := _token_of(e, 0)
	assert_eq([Query.called(copy), Query._matches(copy, copy, {"type": "artifact"})], ["Hill Giant", true])
	Play.put(e, db, 1, BF, "Air Elemental")
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), Query.called(_token_of(e, 0))], [1, "Air Elemental"], "the other one is gone")


func test_ink_treader() -> void:
	var e := _game()
	var ink := Play.put(e, db, 0, BF, "Ink-Treader Nephilim")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Giant Growth", [ink.object_id])
	assert_eq([_pt(e, ink), _pt(e, bears), _pt(e, giant)], [[6, 6], [5, 5], [6, 6]])


func test_ignored_curses() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var web := _wear(e, "Lost in Thought", giant, 1)
	for _i in 3:
		Play.put(e, db, 0, GRAVEYARD, "Shock")
	_quiet(e)
	assert_true(e.layers.combat_restricted(e.state, giant, true))
	var r := Play.activate(e, 0, web, Play.ability(web))
	assert_true(r.ok, r.error)
	assert_eq([(e.state.stack as MagicStack).entries.size(), _exiled(e, 0).size()], [0, 3], "doesn't use the stack")
	assert_false(e.layers.combat_restricted(e.state, giant, true))
	assert_eq(Play.combat(e, [giant]), "")
	assert_eq(Play.life(e, 1), 37)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(e.layers.combat_restricted(e.state, giant, true), "only that turn")
	e = _game()
	giant = Play.put(e, db, 1, BF, "Hill Giant")
	web = _wear(e, "Volrath's Curse", giant, 0)
	assert_eq(db.unread_lines(db.definition_for("Volrath's Curse")), [])
	_quiet(e)
	assert_false(Play.activate(e, 0, web, Play.ability(web)).ok, "that's for the creature's controller")


func test_geistlight_snare() -> void:
	var e := _game()
	var snare := Play.put(e, db, 0, HAND, "Geistlight Snare")
	assert_eq((e.kw.plan(0, snare, {})["cost"] as ManaCost).cmc(), 3)
	Play.put(e, db, 0, BF, "Intruder Alarm")
	assert_eq((e.kw.plan(0, snare, {})["cost"] as ManaCost).cmc(), 2)
	Play.put(e, db, 0, BF, "Doomed Traveler").marks["x"] = 1
	Play.put(e, db, 0, BF, "Drogskol Captain")
	assert_eq((e.kw.plan(0, snare, {})["cost"] as ManaCost).cmc(), 1)
	var sid := _they_start(e, "Lightning Bolt", [ME])
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		(e.state.objects[id] as GameObject).tapped = (e.state.objects[id] as GameObject).controller_id == 1
	e.priority.give(e.state, 0)
	var r := Play.cast(e, 0, snare, [sid])
	assert_true(r.ok, r.error)
	Play.resolve(e, _no())
	assert_eq(Play.life(e, 0), 40, "countered")


func test_any_player_pays() -> void:
	## "Discard a card: ... Any player may activate this ability.": whoever does discards their own
	var e := _game()
	var tomb := Play.put(e, db, 1, BF, "Volrath's Dungeon")
	Play.put(e, db, 0, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Shock")
	_quiet(e)
	assert_eq(db.unread_lines(db.definition_for("Volrath's Dungeon")), [])
	var i := _all_abilities(tomb, "Pay 5 life")
	var r := Play.activate(e, 0, tomb, Play.ability(tomb, &"ACTIVATED", i))
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1), _have(e, 1, ["Volrath's Dungeon"])], [35, 40, [0]])


func test_cait() -> void:
	for mine in ["Colossal Dreadmaw", "Forest"]:
		var e := _game()
		var cait := Play.put(e, db, 0, BF, "Cait, Cage Brawler")
		_quiet(e)
		_stack(e, 0, [mine])
		_stack(e, 1, ["Hill Giant"])
		assert_eq(Play.combat(e, [cait], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
		assert_eq([_plus(cait), _in(e, GRAVEYARD, 0, [mine]), _in(e, GRAVEYARD, 1, ["Hill Giant"])], [2 if mine != "Forest" else 0, [1], [1]], mine)


func test_cmdr_troi() -> void:
	var e := _game()
	var troi := Play.put(e, db, 0, BF, "Cmdr. Troi, Outgoing Empath")
	Play.put(e, db, 1, HAND, "Divination")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var had := [Play.hand(e, 0), Play.hand(e, 1)]
	e.priority.give(e.state, 0)
	_use(e, troi, 0, [FACE])
	assert_eq([Play.hand(e, 0), Play.hand(e, 1)], [had[0] + 2, had[1] + 1], "they cast it, you copy it")
	e = _game()
	troi = Play.put(e, db, 0, BF, "Cmdr. Troi, Outgoing Empath")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.priority.give(e.state, 0)
	_use(e, troi, 0, [FACE], {}, _no())
	assert_eq(Play.hand(e, 0), 1, "a card for you instead")


func test_fabrication_foundry() -> void:
	var e := _game()
	var works := Play.put(e, db, 0, BF, "Fabrication Foundry")
	Play.put(e, db, 0, BF, "Rod of Ruin")
	Play.put(e, db, 0, BF, "Leonin Scimitar")
	var big := Play.put(e, db, 0, GRAVEYARD, "Darksteel Colossus")
	var small := Play.put(e, db, 0, GRAVEYARD, "Icy Manipulator")
	_quiet(e)
	var i := _all_abilities(works, "Exile one or more")
	assert_false(Play.activate(e, 0, works, Play.ability(works, &"ACTIVATED", i), [big.object_id], {"x": 4}).ok, "it costs 11")
	e.priority.give(e.state, 0)
	_use(e, works, i, [small.object_id], {"x": 4})
	assert_eq([_have(e, 0, ["Icy Manipulator"]), _in(e, EXILE, 0, ["Rod of Ruin", "Leonin Scimitar"])], [[1], [1, 0]])


func test_long_rest() -> void:
	var e := _game()
	var back: Array = ["Shock", "Grizzly Bears", "Hill Giant"].map(func(n: String) -> int: return Play.put(e, db, 0, GRAVEYARD, n).object_id)
	_me(e).life = 5
	_cast(e, "Long Rest", back, {"x": 3})
	assert_eq([Play.hand(e, 0), Play.life(e, 0), _in(e, EXILE, 0, ["Long Rest"])], [3, 5, [1]])
	e = _game()
	Play.lands(e, db, 0, "Forest", 4)
	back = ["Forest", "Shock", "Grizzly Bears", "Rod of Ruin", "Leonin Scimitar", "Air Elemental", "Colossal Dreadmaw", "Eldrazi Devastator", "Darksteel Colossus", "Hill Giant"].map(func(n: String) -> int: return Play.put(e, db, 0, GRAVEYARD, n).object_id)
	_me(e).life = 5
	var some: Array = [back[0], back[1], back[2], back[3], back[5], back[6], back[7], back[8]]
	_cast(e, "Long Rest", some, {"x": 8})
	assert_eq([Play.hand(e, 0), Play.life(e, 0)], [8, 40])


func test_martyrdom() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Darksteel Colossus")
	_quiet(e)
	_cast(e, "Martyrdom", [giant.object_id])
	var given: Array = e.layers.abilities_for(e.state, giant).filter(func(a: Ability) -> bool: return a.kind == &"ACTIVATED")
	assert_eq(given.size(), 1)
	for _i in 3:
		var r := Play.activate(e, 0, giant, given[0], [ME])
		assert_true(r.ok, r.error)
		Play.resolve(e)
	assert_false(Play.activate(e, 1, giant, given[0], [ME]).ok, "only you")
	_they_cast(e, "Lightning Bolt", [ME])
	assert_eq([Play.life(e, 0), giant.damage_marked], [40, 3])


func test_matoc() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Matoc, Lavamancer")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	assert_eq(_exiled(e, 0).size(), 1)
	_cast(e, "Lightning Bolt", [FACE])
	assert_eq(_exiled(e, 0).size(), 1, "three isn't two")
	assert_true(e.can_play_from_exile(0, _exiled(e, 0)[0]))


func test_meeting_of_the_five() -> void:
	var e := _game()
	_stack(e, 0, ["Woolly Thoctar", "Shivan Dragon", "Shock"])
	_cast(e, "Meeting of the Five")
	assert_eq(_exiled(e, 0).size(), 10)
	var cat: GameObject = _all_of(e, EXILE, 0, "Woolly Thoctar")[0]
	assert_true(e.can_play_from_exile(0, cat))
	assert_false(e.can_play_from_exile(0, _all_of(e, EXILE, 0, "Shivan Dragon")[0]))
	var tapped := _tapped(e)
	var r := Play.cast(e, 0, cat)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Woolly Thoctar"]), _tapped(e)], [[1], tapped])


func test_mercurial_transformation() -> void:
	var e := _game()
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Mercurial Transformation", [angel.object_id], {}, _say(["Octopus"]))
	assert_eq([_pt(e, angel), e.has_keyword(angel, "Flying"), Query._matches(angel, angel, {"color": "U"})], [[4, 4], false, true])
	e = _game()
	var rod := Play.put(e, db, 1, BF, "Rod of Ruin")
	_quiet(e)
	_cast(e, "Mercurial Transformation", [rod.object_id])
	assert_eq([_pt(e, rod), e.is_creature_now(rod), Query._matches(rod, rod, {"type": "artifact"})], [[1, 1], true, false])


func test_nazgul_battle_mace() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_wear(e, "Nazgûl Battle-Mace", giant)
	for id in e.state.zones.get_zone(BF, 0).object_ids.duplicate():
		if (e.state.objects[id] as GameObject).controller_id == 1:
			e.state.zones.move(id, EXILE, 1)
	_them(e).life = 2
	Play.put(e, db, 1, BF, "Air Elemental")
	_quiet(e)
	assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([_have(e, 0, ["Air Elemental"]), Play.life(e, 1)], [[1], 2], "annihilator 1, and it comes to you")


func test_ochre_jelly() -> void:
	var e := _game()
	_cast(e, "Ochre Jelly", [], {"x": 5})
	var jelly := Play.on_battlefield(e, 0, "Ochre Jelly")
	assert_eq(_plus(jelly), 5)
	e.destroy_permanent(jelly)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), _plus(_token_of(e, 0)), _pt(e, _token_of(e, 0))], [1, 2, [2, 2]])


func test_petra_sphinx() -> void:
	for name_said in ["Shock", "Island"]:
		var e := _game()
		var cat := Play.put(e, db, 0, BF, "Petra Sphinx")
		_quiet(e)
		_stack(e, 0, ["Shock"])
		e.interactive_seats = [0]
		_use(e, cat, 0, [ME], {}, func(d: PlayerDecision) -> Variant: return name_said if d.link == "chosen_name" or d.kind == &"CARD_NAME" else null)
		assert_eq([_in(e, HAND, 0, ["Shock"]), _in(e, GRAVEYARD, 0, ["Shock"])], [[1], [0]] if name_said == "Shock" else [[0], [1]], name_said)
	var e2 := _game()
	var box := Play.put(e2, db, 0, BF, "Vexing Arcanix")
	_quiet(e2)
	_stack(e2, 0, ["Shock"])
	e2.interactive_seats = [0]
	_use(e2, box, 0, [ME], {}, func(d: PlayerDecision) -> Variant: return "Forest" if d.link == "chosen_name" or d.kind == &"CARD_NAME" else null)
	assert_eq([Play.life(e2, 0), _in(e2, GRAVEYARD, 0, ["Shock"])], [38, [1]])


func test_reptilian_recruiter() -> void:
	for body in ["Grizzly Bears", "Hill Giant"]:
		for pal in [false, true]:
			var e := _game()
			var them := Play.put(e, db, 1, BF, body)
			if pal:
				Play.put(e, db, 0, BF, "Basking Rootwalla")
			them.tapped = true
			_quiet(e)
			_cast(e, "Reptilian Recruiter", [], {}, _take([body]))
			var got: bool = body == "Grizzly Bears" or pal
			assert_eq([them.controller_id, them.tapped, e.has_keyword(them, "Haste")], [0, false, true] if got else [1, true, false], "%s %s" % [body, pal])


func test_rekindling_phoenix() -> void:
	var e := _game()
	var bird := Play.put(e, db, 0, BF, "Rekindling Phoenix")
	_quiet(e)
	e.destroy_permanent(bird)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), _in(e, GRAVEYARD, 0, ["Rekindling Phoenix"])], [1, [1]])
	_my_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Rekindling Phoenix"]), e.has_keyword(Play.on_battlefield(e, 0, "Rekindling Phoenix"), "Haste")], [0, [1], true])


func test_saurons_ransom() -> void:
	var e := _game()
	_stack(e, 0, ["Shock", "Forest", "Hill Giant", "Mountain"])
	_cast(e, "Sauron's Ransom")
	assert_eq([Play.hand(e, 0) + e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size(), _me(e).ring_level], [5, 1], "four cards and the spell")


func test_sea_gate_stormcaller() -> void:
	for kicked in [false, true]:
		var e := _game()
		Play.lands(e, db, 0, "Island", 4)
		_cast(e, "Sea Gate Stormcaller", [], {"kicked": true, "kicks": 1} if kicked else {})
		_cast(e, "Lightning Bolt", [FACE], {}, _face())
		assert_eq(Play.life(e, 1), 31 if kicked else 34)
		_cast(e, "Lightning Bolt", [FACE], {}, _face())
		assert_eq(Play.life(e, 1), 28 if kicked else 31, "only the next one")


func test_thranduils_decree() -> void:
	var e := _game()
	var sid := _they_start(e, "Lightning Bolt", [ME])
	_meanwhile(e, "Thranduil's Decree", [sid])
	assert_eq([Play.life(e, 0), _in(e, GRAVEYARD, 1, ["Lightning Bolt"])], [40, [1]], "not a permanent spell")
	e = _game()
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	sid = _they_start(e, "Hill Giant")
	_meanwhile(e, "Thranduil's Decree", [sid])
	var giant: GameObject = _exiled(e, 1)[0]
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var tapped := _tapped(e)
	var r := Play.cast(e, 0, giant)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Hill Giant"]), _tapped(e)], [[1], tapped])


func test_titanias_song() -> void:
	var e := _game()
	var song := Play.put(e, db, 0, BF, "Titania's Song")
	var rod := Play.put(e, db, 0, BF, "Rod of Ruin")
	_quiet(e)
	assert_eq([_pt(e, rod), e.layers.abilities_for(e.state, rod).size(), e.is_creature_now(rod)], [[4, 4], 0, true])
	e.state.zones.move(song.object_id, HAND, 0)
	e.process_zone_events()
	Play.resolve(e)
	assert_eq([_pt(e, rod), e.is_creature_now(rod)], [[4, 4], true], "still this turn")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([e.is_creature_now(rod), e.layers.abilities_for(e.state, rod).size() > 0], [false, true])


func test_veil_of_summer() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Veil of Summer")
	assert_eq(Play.hand(e, 0), 0)
	e = _game()
	bears = Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_they_cast(e, "Opt")
	_cast(e, "Veil of Summer")
	assert_eq(Play.hand(e, 0), 1, "they cast a blue spell")
	e.priority.give(e.state, 1)
	assert_false(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Terror"), [bears.object_id]).ok, "hexproof from black")
	e = _game()
	_cast(e, "Veil of Summer")
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Hill Giant"))
	assert_true(r.ok, r.error)
	_they_cast(e, "Counterspell", [(e.state.stack as MagicStack).top().stack_id])
	assert_eq(_have(e, 0, ["Hill Giant"]), [1], "can't be countered")


func test_xathrid_demon() -> void:
	var e := _game()
	var demon := Play.put(e, db, 0, BF, "Xathrid Demon")
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Hill Giant", "Xathrid Demon"]), Play.life(e, 1), Play.life(e, 0), demon.tapped], [[0, 1], 37, 40, false])
	_my_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1), demon.tapped], [33, 37, true])


func test_ratonhnhaketon() -> void:
	var e := _game()
	var who := Play.put(e, db, 0, BF, "Ratonhnhaké꞉ton")
	var wall := Play.put(e, db, 1, BF, "Wall of Air")
	Play.put(e, db, 0, GRAVEYARD, "Leonin Scimitar")
	_quiet(e)
	assert_eq([e.has_keyword(who, "Hexproof"), e._can_block(wall.object_id, 1, who.object_id)], [true, false])
	assert_eq(Play.combat(e, [who]), "")
	var knife := Play.on_battlefield(e, 0, "Leonin Scimitar")
	assert_eq([Play.tokens(e, 0), knife != null and knife.attached_to == _token_of(e, 0).object_id, e.has_keyword(who, "Hexproof")], [1, true, false])


func test_gargantuan_gorilla() -> void:
	var e := _game()
	var ape := Play.put(e, db, 0, BF, "Gargantuan Gorilla")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_use(e, ape, 0, [giant.object_id])
	assert_eq([_in(e, GRAVEYARD, 1, ["Hill Giant"]), ape.damage_marked], [[1], 3])
	_my_turn(e, EngineEnums.Step.UPKEEP, _yes())
	Play.resolve(e, _yes())
	assert_eq([_lands_of(e, 0), _have(e, 0, ["Gargantuan Gorilla"]), e.has_keyword(ape, "Trample")], [19, [1], false])
	e.interactive_seats = [0]
	_my_turn(e, EngineEnums.Step.UPKEEP, _no())
	Play.resolve(e, _no())
	e.sba.check(e)
	assert_eq([_lands_of(e, 0), _have(e, 0, ["Gargantuan Gorilla"]), Play.life(e, 0)], [19, [0], 33])


func test_boros_fury_shield() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.BEGIN_COMBAT)
	giant.summoned_this_turn = false
	assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	e.priority.give(e.state, 0)
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var o: GameObject = e.state.objects[id]
		if o.controller_id == 0:
			o.tapped = not Query.called(o) in ["Mountain", "Plains"]
	_cast(e, "Boros Fury-Shield", [giant.object_id], {"auto_pay": true, "colors": ["R"]})
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(Play.life(e, 0), 40)
	assert_true(Play.life(e, 1) in [37, 40])


func test_anowon() -> void:
	var e := _game()
	var ruin := Play.put(e, db, 0, BF, "Anowon, the Ruin Thief")
	_quiet(e)
	_stack(e, 1, ["Hill Giant", "Shock", "Island"])
	assert_eq(Play.combat(e, [ruin]), "")
	assert_eq([_in(e, GRAVEYARD, 1, ["Hill Giant", "Shock"]), Play.hand(e, 0)], [[1, 1], 1])


func test_tolabow_deck() -> void:
	var boss: CardDefinition = db.definition_for("Tolabow, Loch Rascal")
	assert_eq(boss.color_identity.size(), 2 if boss.color_identity.has("R") else 1)
	assert_eq(CommanderValidator.deck_rule("Rulebreaker — If Tolabow, Loch Rascal is your commander, the color identity of instant and sorcery cards in your deck can include one color of your choice not in your commander's color identity, and your deck can have any basic land cards.").get("one_color", []), ["instant", "sorcery"])


func test_leonin_arbiter() -> void:
	var e := _game()
	var cat := Play.put(e, db, 1, BF, "Leonin Arbiter")
	_quiet(e)
	_stack(e, 0, ["Plains"])
	_cast(e, "Rampant Growth")
	assert_eq(_lands_of(e, 0), 20, "no searching")
	var r := Play.activate(e, 0, cat, Play.ability(cat))
	assert_true(r.ok, r.error)
	assert_eq((e.state.stack as MagicStack).entries.size(), 0, "a special action")
	_cast(e, "Rampant Growth")
	assert_eq(_lands_of(e, 0), 21)


func test_balduvian_shaman() -> void:
	var e := _game()
	var elf := Play.put(e, db, 0, BF, "Balduvian Shaman")
	var knight := Play.put(e, db, 0, BF, "Circle of Protection: Red")
	_quiet(e)
	e.interactive_seats = [0]
	_use(e, elf, 0, [knight.object_id], {}, _take(["Red", "red"]))
	_my_turn(e, EngineEnums.Step.UPKEEP, _yes())
	Play.resolve(e, _yes())
	assert_eq([int(knight.counters.get("age", 0)), _tapped(e) >= 1], [1, true], "cumulative upkeep")


func test_kang_dynasty() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var saga := Play.put(e, db, 0, BF, "Kang Dynasty")
	_quiet(e)
	saga.counters.erase("lore")
	e.triggers.add_lore(e, saga, 1)
	Play.resolve(e)
	assert_eq([giant.tapped, giant.goaded_by.has(0)], [true, true])
	e.triggers.add_lore(e, saga, 1)
	Play.resolve(e)
	for _i in 3:
		Play.put(e, db, 0, HAND, "Shock")
	e.triggers.add_lore(e, saga, 1)
	Play.resolve(e)
	assert_eq([_pt(e, bears), e.has_keyword(bears, "Unblockable")], [[5, 5], true])


func test_lolth_emblem() -> void:
	var e := _game()
	var queen := _level(e, "Lolth, Spider Queen", 9)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_use(e, queen, 2)
	assert_eq(Play.combat(e, [bears]), "")
	assert_eq(Play.life(e, 1), 32, "eight in all")


func test_snowfall() -> void:
	var e := _game()
	var snow := Play.put(e, db, 0, BF, "Snowfall")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Snowfall"]), int(snow.counters.get("age", 0)), _tapped(e)], [[1], 1, 1])
	_my_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([int(snow.counters.get("age", 0)), _tapped(e)], [2, 1], "one Island makes both")


func test_profts_eidetic_memory() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Proft's Eidetic Memory")
	_cast(e, "Divination")
	assert_eq([Play.hand(e, 0), e.max_hand_size(0) > 100 or e.max_hand_size(0) < 0], [3, true])
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq(_plus(bears), 2)


func test_gaze_of_pain() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Serra Angel").tapped = true
	Play.put(e, db, 1, BF, "Grizzly Bears").tapped = true
	_quiet(e)
	_cast(e, "Gaze of Pain")
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _take(["Grizzly Bears"])), "")
	assert_eq([_in(e, GRAVEYARD, 1, ["Grizzly Bears"]), Play.life(e, 1)], [[1], 40])


func test_opportunistic_dragon() -> void:
	var e := _game()
	var rod := Play.put(e, db, 1, BF, "Rod of Ruin")
	_quiet(e)
	_cast(e, "Opportunistic Dragon")
	assert_eq([rod.controller_id, e.layers.abilities_for(e.state, rod).size()], [0, 0])
	e.destroy_permanent(Play.on_battlefield(e, 0, "Opportunistic Dragon"))
	e.sba.check(e)
	Play.resolve(e)
	assert_eq([rod.controller_id, e.layers.abilities_for(e.state, rod).size()], [1, 1])


func test_grim_captain() -> void:
	var e := _game()
	var seat := Play.put(e, db, 0, BF, "Throne of the Grim Captain")
	for body in ["Colossal Dreadmaw", "Merfolk of the Pearl Trident", "Rigging Runner", "Child of Night"]:
		Play.put(e, db, 0, GRAVEYARD, body)
	Play.put(e, db, 1, BF, "Air Elemental")
	_quiet(e)
	_use(e, seat, _all_abilities(seat, "Craft"))
	var boss: GameObject = _all_of(e, BF, 0, "The Grim Captain")[0]
	boss.summoned_this_turn = false
	assert_eq(_exiled(e, 0).size(), 4)
	assert_eq(Play.combat(e, [boss], {}, EngineEnums.Step.DECLARE_ATTACKERS, _take(["Colossal Dreadmaw"])), "")
	var maw := Play.on_battlefield(e, 0, "Colossal Dreadmaw")
	assert_eq([_have(e, 1, ["Air Elemental"]), maw != null and maw.tapped and e.state.combat.attacker_ids.has(maw.object_id)], [[0], true])


func test_wernog() -> void:
	var e := _game()
	_cast(e, "Wernog, Rider's Chaplain")
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1), Play.life(e, 1)], [2, 1, 40], "the rival did, so two for you")
	e = _game()
	e.interactive_seats = [1]
	_cast(e, "Wernog, Rider's Chaplain", [], {}, _no())
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1), Play.life(e, 1)], [1, 0, 39])


func test_annihilator() -> void:
	var e := _game()
	var big := Play.put(e, db, 0, BF, "Ulamog's Crusher")
	_quiet(e)
	assert_eq(Play.combat(e, [big], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([_lands_of(e, 1), _lands_of(e, 0)], [18, 20])
