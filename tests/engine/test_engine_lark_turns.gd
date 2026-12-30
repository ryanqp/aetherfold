@tool
extends McpTestSuite
## The rules of LarkWords and LarkEffects on real cards, third part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Benthic Explorers", "Gustha's Scepter", "Chromatic Armor", "Dungeon Delver", "Selfless Exorcist", "Thought Lash", "Druid of the Emerald Grove", "Wizard's Spellbook",
	"Acolyte of Bahamut", "Cunning Giant", "Lamplight Phoenix", "Mind Extraction", "Ogre Enforcer", "Camel", "Dina's Guidance", "Mercadia's Downfall", "Once and Future",
	"Alhammarret, High Arbiter", "Bone Shaman", "Retether", "Strongarm Tactics", "Typhoid Mary, Fractured", "Brothers Yamazaki", "Desperate Measures", "Twins of Discord",
	"Urianger Augurelt", "Charmed Pendant", "Unforge", "Weaver of Lies", "Balduvian Fallen", "Joyful Stormsculptor", "Storm Elemental", "Drafna's Restoration",
	"Security Rhox", "Storm, Windrider", "Tasha, the Witch Queen", "The Curse of Fenric", "Viral Spawning", "Avatar Roku, Firebender", "Displaced Dinosaurs", "Dog Umbra",
	"Embiggen"]
const BODIES := [
	"Snow-Covered Mountain", "Shock", "Shatter", "Grizzly Bears", "Veteran Dungeoneer", "Hill Giant", "Island", "Shivan Dragon", "Rampant Growth", "Llanowar Elves",
	"Lightning Bolt", "Flame Slash", "Desert", "Forest", "Opt", "Drudge Skeletons", "Rancor", "Holy Strength", "Wild Growth", "Ornithopter", "Counterspell",
	"Loxodon Warhammer", "Willbender", "Swamp", "Stoke the Flames", "Serra Angel", "Snow-Covered Island", "Strike It Rich", "Giant Growth", "Doom Blade", "Mountain",
	"Plains"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_lark_turns"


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

func test_benthic_explorers() -> void:
	var e := _game()
	var merfolk := Play.put(e, db, 0, BF, "Benthic Explorers")
	var hill := Play.put(e, db, 1, BF, "Snow-Covered Mountain")
	hill.tapped = true
	_quiet(e)
	_tap_for(e, merfolk)
	assert_eq([_pool(e), hill.tapped], [[0, 0, 0, 1, 0, 0], false], "red from their tapped Mountain")


func test_gusthas_scepter() -> void:
	var e := _game()
	var rod := Play.put(e, db, 0, BF, "Gustha's Scepter")
	Play.put(e, db, 0, HAND, "Shock")
	_quiet(e)
	_use(e, rod, 0)
	var hidden: GameObject = e.state.objects[int(e.state.zones.get_zone(EXILE, 0).object_ids[0])]
	assert_eq([Play.hand(e, 0), hidden.face_down], [0, true])
	rod.tapped = false
	_use(e, rod, 1)
	assert_eq(_in(e, HAND, 0, ["Shock"]), [1], "back again")
	rod.tapped = false
	_use(e, rod, 0)
	_they_cast(e, "Shatter", [rod.object_id])
	assert_eq([_in(e, GRAVEYARD, 0, ["Shock"]), e.state.zones.get_zone(EXILE, 0).object_ids.size()], [[1], 0], "lost with the scepter")


func test_chromatic_armor() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Chromatic Armor", [bear.object_id], {}, _say(["Red", "red"]))
	var armor := Play.on_battlefield(e, 0, "Chromatic Armor")
	assert_eq([armor.attached_to == bear.object_id, int(armor.counters.get("sleight", 0))], [true, 1])
	_they_cast(e, "Shock", [bear.object_id])
	assert_eq([_have(e, 0, ["Grizzly Bears"]), bear.damage_marked], [[1], 0], "red does nothing")
	var before := _tapped(e)
	_use(e, armor, 0, [], {}, _say(["Blue", "blue"]))
	assert_eq([_tapped(e) - before, int(armor.counters.get("sleight", 0))], [1, 2])
	_they_cast(e, "Shock", [bear.object_id])
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [0], "it's blue now")


func test_dungeon_delver() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Dungeon Delver")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	bear.is_commander = true
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Veteran Dungeoneer", [], {}, _say(["Mad Mage"]))
	assert_eq(Play.life(e, 0), 42, "Yawning Portal twice")


func test_selfless_exorcist() -> void:
	var e := _game()
	var priest := Play.put(e, db, 0, BF, "Selfless Exorcist")
	var giant := Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	_quiet(e)
	_use(e, priest, 0, [giant.object_id])
	assert_eq([priest.damage_marked, _in(e, EXILE, 1, ["Hill Giant"])], [3, [1]])


func test_thought_lash() -> void:
	var e := _game()
	var lash := Play.put(e, db, 0, BF, "Thought Lash")
	_quiet(e)
	var before: int = e.state.zones.get_zone(LIBRARY, 0).object_ids.size()
	_use(e, lash, 0)
	_they_cast(e, "Shock", [ME])
	assert_eq([Play.life(e, 0), before - e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [39, 1])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	e.interactive_seats = [0]
	_next_turn(e, EngineEnums.Step.UPKEEP, func(_d: PlayerDecision) -> Variant: return false)
	Play.resolve(e, func(_d: PlayerDecision) -> Variant: return false)
	assert_eq([_have(e, 0, ["Thought Lash"]), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [[0], 0], "not paid: the whole library")


func test_druid_of_the_emerald_grove() -> void:
	var seen := {}
	for n in 40:
		var e := _game()
		e.state.rng.setup(n * 977 + 3)
		_cast(e, "Druid of the Emerald Grove")
		seen[[Play.hand(e, 0), _have(e, 0, ["Island"])[0] - 4]] = true
	for k in seen:
		assert_true(k in [[2, 0], [1, 1], [0, 2]], str(k))
	assert_true(seen.has([2, 0]) and seen.has([1, 1]), str(seen))


func test_wizards_spellbook() -> void:
	for n in 5:
		var e := _game()
		e.state.rng.setup(n * 977 + 3)
		var book := Play.put(e, db, 0, BF, "Wizard's Spellbook")
		var bolt := Play.put(e, db, 1, GRAVEYARD, "Shock")
		_quiet(e)
		_use(e, book, 0, [bolt.object_id])
		assert_eq([Play.life(e, 1), _in(e, EXILE, 1, ["Shock"])], [38, [1]], "roll %d" % n)


func test_acolyte_of_bahamut() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Acolyte of Bahamut")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	bear.is_commander = true
	_quiet(e)
	_cast(e, "Shivan Dragon")
	assert_eq(_tapped(e), 4, "two less")
	_cast(e, "Shivan Dragon")
	assert_eq(_tapped(e), 10, "only the first")


func test_cunning_giant() -> void:
	var e := _game()
	var cunning := Play.put(e, db, 0, BF, "Cunning Giant")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [cunning], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _say(["Hill Giant", "Yes"])), "")
	assert_eq([Play.life(e, 1), _have(e, 1, ["Hill Giant"])], [40, [0]])


func test_lamplight_phoenix() -> void:
	var e := _game()
	var bird := Play.put(e, db, 0, BF, "Lamplight Phoenix")
	Play.put(e, db, 0, GRAVEYARD, "Shivan Dragon")
	_quiet(e)
	e.destroy_permanent(bird)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Lamplight Phoenix"]), _in(e, EXILE, 0, ["Shivan Dragon"])], [[1], [1]])
	bird = Play.on_battlefield(e, 0, "Lamplight Phoenix")
	assert_true(bird != null and bird.tapped)
	e.destroy_permanent(bird)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Lamplight Phoenix"]), [0], "no evidence left")


func test_mind_extraction() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	for n in ["Rampant Growth", "Llanowar Elves", "Shock"]:
		Play.put(e, db, 1, HAND, n)
	_quiet(e)
	_cast(e, "Mind Extraction", [FACE])
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _in(e, HAND, 1, ["Rampant Growth", "Llanowar Elves", "Shock"])], [[0], [0, 0, 1]], "all the green ones")


func test_ogre_enforcer() -> void:
	var e := _game()
	var ogre := Play.put(e, db, 1, BF, "Ogre Enforcer")
	_quiet(e)
	_cast(e, "Shock", [ogre.object_id])
	_cast(e, "Lightning Bolt", [ogre.object_id])
	assert_eq([_have(e, 1, ["Ogre Enforcer"]), ogre.damage_marked], [[1], 5], "two and three")
	_cast(e, "Flame Slash", [ogre.object_id])
	assert_eq(_have(e, 1, ["Ogre Enforcer"]), [0], "four at once")


func test_camel() -> void:
	var e := _game()
	var camel := Play.put(e, db, 0, BF, "Camel")
	var elf := Play.put(e, db, 0, BF, "Llanowar Elves")
	var dunes := [Play.put(e, db, 1, BF, "Desert"), Play.put(e, db, 1, BF, "Desert")]
	_quiet(e)
	assert_eq(Play.combat(e, [camel, elf], {}, EngineEnums.Step.END_COMBAT), "")
	for i in 2:
		e.priority.give(e.state, 1)
		var r := Play.activate(e, 1, dunes[i], Play.ability(dunes[i], &"ACTIVATED", 0), [[camel, elf][i].object_id])
		assert_true(r.ok, r.error)
		Play.resolve(e)
		e.sba.check(e)
	assert_eq(_have(e, 0, ["Camel", "Llanowar Elves"]), [1, 0], "the elf isn't in its band")


func test_dinas_guidance() -> void:
	var e := _game()
	_stack(e, 0, ["Island", "Grizzly Bears"])
	e.interactive_seats = [0]
	_cast(e, "Dina's Guidance", [], {}, _say(["raveyard", "Grizzly"]))
	assert_eq(_in(e, GRAVEYARD, 0, ["Grizzly Bears"]), [1])
	_stack(e, 0, ["Island", "Hill Giant"])
	_cast(e, "Dina's Guidance", [], {}, _say(["Hill Giant", "and"]))
	assert_eq(_in(e, HAND, 0, ["Hill Giant"]), [1])


func test_mercadias_downfall() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Desert")
	Play.put(e, db, 1, BF, "Desert")
	_quiet(e)
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	_cast(e, "Mercadia's Downfall")
	assert_eq(_pt(e, bear), [4, 2])


func test_once_and_future() -> void:
	for green in [true, false]:
		var e := _game()
		var bear := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
		var giant := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
		_quiet(e)
		var left := 1
		for id in e.state.zones.get_zone(BF, 0).object_ids:
			var o: GameObject = e.state.objects[int(id)]
			if o.controller_id == 0:
				var forest := Query.called(o) == "Forest"
				o.tapped = not forest if green else (forest and left <= 0)
				left -= 1 if forest else 0
		_cast(e, "Once and Future", [bear.object_id, giant.object_id])
		assert_eq([_in(e, HAND, 0, ["Grizzly Bears", "Hill Giant"]), _in(e, LIBRARY, 0, ["Hill Giant"]), _in(e, EXILE, 0, ["Once and Future"])],
			[[1, 1], [0], [1]] if green else [[1, 0], [1], [1]], "adamant %s" % green)


func test_alhammarret() -> void:
	var e := _game()
	var shock := Play.put(e, db, 1, HAND, "Shock")
	var opt := Play.put(e, db, 1, HAND, "Opt")
	e.interactive_seats = [0]
	_cast(e, "Alhammarret, High Arbiter", [], {}, _say(["Shock"]))
	e.priority.give(e.state, 1)
	assert_false(Play.cast(e, 1, shock, [ME]).ok)
	e.priority.give(e.state, 1)
	assert_true(Play.cast(e, 1, opt).ok)


func test_bone_shaman() -> void:
	for used in [false, true]:
		var e := _game()
		var giant := Play.put(e, db, 0, BF, "Bone Shaman")
		var bones := Play.put(e, db, 1, BF, "Drudge Skeletons")
		_quiet(e)
		if used:
			_use(e, giant, 0)
		e.priority.give(e.state, 1)
		assert_true(Play.activate(e, 1, bones, Play.ability(bones, &"ACTIVATED", 0)).ok)
		Play.resolve(e)
		e.priority.give(e.state, 0)
		assert_eq(Play.combat(e, [giant], {giant: bones}), "")
		assert_eq(_have(e, 1, ["Drudge Skeletons"]), [0 if used else 1], "used %s" % used)


func test_retether() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Rancor")
	Play.put(e, db, 0, GRAVEYARD, "Holy Strength")
	Play.put(e, db, 0, GRAVEYARD, "Wild Growth")
	_quiet(e)
	_cast(e, "Retether")
	assert_eq(_have(e, 0, ["Rancor", "Holy Strength"]), [1, 1])
	assert_eq([_pt(e, bear), _in(e, GRAVEYARD, 0, ["Wild Growth"])], [[5, 4], [1]], "Wild Growth can't be on a creature")


func test_strongarm_tactics() -> void:
	var e := _game()
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	Play.put(e, db, 1, HAND, "Shock")
	_cast(e, "Strongarm Tactics")
	assert_eq([Play.life(e, 0), Play.life(e, 1), Play.hand(e, 0), Play.hand(e, 1)], [40, 36, 0, 0])


func test_typhoid_mary() -> void:
	var e := _game()
	var mary := Play.put(e, db, 0, BF, "Typhoid Mary, Fractured")
	e.discard_card(0, Play.put(e, db, 0, HAND, "Shock").object_id)
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [mary], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _say(["Bloody Mary"])), "")
	assert_eq([Play.life(e, 0), Play.life(e, 1), Play.tokens(e, 0), Play.hand(e, 0)], [42, 35, 0, 0], "chosen")
	var got := {}
	for n in 12:
		e = _game()
		e.state.rng.setup(n * 977 + 3)
		mary = Play.put(e, db, 0, BF, "Typhoid Mary, Fractured")
		_quiet(e)
		assert_eq(Play.combat(e, [mary]), "")
		got[[Play.life(e, 0) - 40, Play.tokens(e, 0), Play.hand(e, 0)]] = true
	assert_eq(got.size(), 3, str(got))


func test_brothers_yamazaki() -> void:
	var e := _game()
	var one := Play.put(e, db, 0, BF, "Brothers Yamazaki")
	var two := Play.put(e, db, 0, BF, "Brothers Yamazaki")
	_quiet(e)
	e.sba.check(e)
	assert_eq([_have(e, 0, ["Brothers Yamazaki"]), _pt(e, one), _pt(e, two), e.has_keyword(one, "Haste")], [[2], [4, 3], [4, 3], true])
	_cast(e, "Brothers Yamazaki")
	assert_eq(e.state.mode, EngineEnums.EngineMode.CHOOSING_SBA, "three are too many: keep one")


func test_desperate_measures() -> void:
	var e := _game()
	var elf := Play.put(e, db, 0, BF, "Llanowar Elves")
	var theirs := Play.put(e, db, 1, BF, "Llanowar Elves")
	_quiet(e)
	_cast(e, "Desperate Measures", [theirs.object_id])
	assert_eq([_have(e, 1, ["Llanowar Elves"]), Play.hand(e, 0)], [[0], 0], "it died under their control")
	_cast(e, "Desperate Measures", [elf.object_id])
	assert_eq([_have(e, 0, ["Llanowar Elves"]), Play.hand(e, 0)], [[0], 2])


func test_twins_of_discord() -> void:
	for word in ["Even", "Odd"]:
		var e := _game()
		var twins := Play.put(e, db, 0, BF, "Twins of Discord")
		var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
		_quiet(e)
		e.interactive_seats = [0]
		_cast(e, "Shock", [FACE])
		_cast(e, "Ornithopter")
		assert_eq(_plus(Play.on_battlefield(e, 0, "Ornithopter")), 2, "bloodthirst")
		var fine := Play.combat(e, [twins], {twins: bear}, EngineEnums.Step.POSTCOMBAT_MAIN, _say([word, word.to_lower()])) == ""
		assert_eq(fine, word == "Odd", word)


func test_urianger() -> void:
	var e := _game()
	var elf := Play.put(e, db, 0, BF, "Urianger Augurelt")
	_stack(e, 0, ["Hill Giant"])
	_quiet(e)
	e.interactive_seats = [0]
	_use(e, elf, 0)
	var card: GameObject = e.state.objects[int(e.state.zones.get_zone(EXILE, 0).object_ids[0])]
	assert_true(card.face_down)
	assert_false(Play.cast(e, 0, card).ok, "not yet")
	elf.tapped = false
	_use(e, elf, 1)
	var before := _tapped(e)
	assert_true(Play.cast(e, 0, card).ok)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Hill Giant"]), _tapped(e) - before, Play.life(e, 0)], [[1], 2, 42])


func test_charmed_pendant() -> void:
	var e := _game()
	var gem := Play.put(e, db, 0, BF, "Charmed Pendant")
	_stack(e, 0, ["Counterspell"])
	_quiet(e)
	assert_true(Play.activate(e, 0, gem, Play.ability(gem)).ok, "not a mana ability: it moves a card from the library (CR 605.1a)")
	Play.resolve(e)
	assert_eq([_pool(e), _in(e, GRAVEYARD, 0, ["Counterspell"])], [[0, 2, 0, 0, 0, 0], [1]])


func test_unforge() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var hammer := Play.put(e, db, 1, BF, "Loxodon Warhammer")
	hammer.attached_to = giant.object_id
	_quiet(e)
	e.sba.check(e)
	_cast(e, "Unforge", [hammer.object_id])
	assert_eq([_have(e, 1, ["Loxodon Warhammer"]), giant.damage_marked], [[0], 2])


func test_weaver_of_lies() -> void:
	var e := _game()
	var willow := Play.put(e, db, 0, BF, "Willbender")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	var weaver := _face_down(e, "Weaver of Lies", "morph")
	if weaver == null:
		for id in e.state.zones.get_zone(BF, 0).object_ids:
			if (e.state.objects[int(id)] as GameObject).face_down:
				weaver = e.state.objects[int(id)]
	e.interactive_seats = [0]
	_act(e, weaver, "turn_up", _say(["Willbender"]))
	assert_eq([weaver.face_down, willow.face_down, bear.face_down], [false, true, false])


func test_balduvian_fallen() -> void:
	var e := Play.new_game(db, "Island")
	e.cards = db
	Play.lands(e, db, 0, "Swamp", 4)
	var ghoul := Play.put(e, db, 0, BF, "Balduvian Fallen")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([int(ghoul.counters.get("age", 0)), _pt(e, ghoul)], [1, [4, 5]], "one black mana")


func test_joyful_stormsculptor() -> void:
	var e := _game()
	_cast(e, "Joyful Stormsculptor")
	assert_eq(Play.tokens(e, 0), 2)
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 38, "no convoke")
	_cast(e, "Stoke the Flames", [FACE])
	assert_eq(Play.life(e, 1), 33, "1 and 4")


func test_storm_elemental() -> void:
	var e := _game()
	var storm := Play.put(e, db, 0, BF, "Storm Elemental")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_stack(e, 0, ["Island", "Snow-Covered Island", "Island"])
	_quiet(e)
	_use(e, storm, 0, [angel.object_id])
	assert_true(angel.tapped)
	_use(e, storm, 1)
	assert_eq(_pt(e, storm), [4, 5], "a snow land")
	_use(e, storm, 1)
	assert_eq([_pt(e, storm), e.state.zones.get_zone(EXILE, 0).object_ids.size()], [[4, 5], 3], "no snow land")


func test_drafnas_restoration() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, GRAVEYARD, "Ornithopter")
	var b := Play.put(e, db, 0, GRAVEYARD, "Loxodon Warhammer")
	_quiet(e)
	_cast(e, "Drafna's Restoration", [ME, a.object_id, b.object_id])
	var top: Array = e.state.zones.get_zone(LIBRARY, 0).object_ids.slice(0, 2).map(func(id: int) -> String: return Query.called(e.state.objects[id]))
	top.sort()
	assert_eq(top, ["Loxodon Warhammer", "Ornithopter"])


func test_security_rhox() -> void:
	var e := _game()
	var card := Play.put(e, db, 0, HAND, "Security Rhox")
	assert_eq(e.kw.affordable_options(0, card).size(), 1, "no Treasure")
	_cast(e, "Strike It Rich")
	_cast(e, "Strike It Rich")
	var before := _tapped(e)
	var ways := e.kw.affordable_options(0, card)
	assert_eq(ways.size(), 2, str(ways))
	assert_true(Play.cast(e, 0, card, [], ways[1]["extra"]).ok)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Security Rhox"]), Play.tokens(e, 0), _tapped(e) - before], [[1], 0, 0])


func test_storm_windrider() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Storm, Windrider")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Giant Growth", [bear.object_id])
	assert_eq([_pt(e, bear), e.has_keyword(bear, "Flying")], [[5, 5], true])
	assert_true(Play.combat(e, [bear], {bear: angel}) != "", "a flyer can't block")


func test_tasha() -> void:
	var e := _game()
	var witch := Play.put(e, db, 0, BF, "Tasha, the Witch Queen")
	var shock := Play.put(e, db, 1, GRAVEYARD, "Shock")
	_quiet(e)
	_use(e, witch, 0, [shock.object_id])
	assert_eq([Play.hand(e, 0), _in(e, EXILE, 1, ["Shock"]), int(witch.counters.get("loyalty", 0))], [1, [1], 5])
	var paged: GameObject = e.state.objects[int(e.state.zones.get_zone(EXILE, 1).object_ids[0])]
	assert_eq(int(paged.counters.get("page", 0)), 1)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var before := _tapped(e)
	_use(e, witch, 1)
	assert_eq([Play.life(e, 1), Play.tokens(e, 0), _tapped(e) - before, int(witch.counters.get("loyalty", 0))], [38, 1, 0, 2])


func test_the_curse_of_fenric() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "The Curse of Fenric")
	assert_eq([_have(e, 1, ["Serra Angel"]), Play.tokens(e, 1)], [[0], 1], "a Mutant instead")
	var elf := Play.put(e, db, 0, BF, "Llanowar Elves")
	var mutant := _token(e, 1)
	assert_eq([_pt(e, mutant), e.has_keyword(mutant, "Deathtouch")], [[3, 3], true])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([_pt(e, elf), _is(elf, {"name": "Fenric"}), _is(elf, {"subtype": "Horror"})], [[6, 6], true, true])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([Play.tokens(e, 1), e.state.objects.has(elf.object_id)], [0, false], "they fought")


func test_viral_spawning() -> void:
	var e := _game()
	var card := Play.put(e, db, 0, GRAVEYARD, "Viral Spawning")
	assert_false(Play.cast(e, 0, card, [], {"mode": "flashback"}).ok)
	e = _game()
	card = Play.put(e, db, 0, GRAVEYARD, "Viral Spawning")
	e.state.players[1].poison = 3
	assert_true(Play.cast(e, 0, card, [], {"mode": "flashback"}).ok)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), _in(e, EXILE, 0, ["Viral Spawning"])], [1, [1]])


func test_avatar_roku() -> void:
	var e := _game()
	var roku := Play.put(e, db, 0, BF, "Avatar Roku, Firebender")
	_quiet(e)
	assert_eq(Play.combat(e, [roku], {}, EngineEnums.Step.END_COMBAT), "")
	assert_eq(_pool(e)[3], 6, "still there")
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(_pool(e)[3], 0)


func test_displaced_dinosaurs() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Displaced Dinosaurs")
	_quiet(e)
	_cast(e, "Ornithopter")
	_cast(e, "Grizzly Bears")
	var bird := Play.on_battlefield(e, 0, "Ornithopter")
	assert_eq([_pt(e, bird), _is(bird, {"subtype": "Dinosaur"}), _is(bird, {"type": "artifact"})], [[7, 7], true, true])
	assert_eq(_pt(e, Play.on_battlefield(e, 0, "Grizzly Bears")), [2, 2], "not historic")


func test_dog_umbra() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Dog Umbra", [bear.object_id])
	_they_cast(e, "Doom Blade", [bear.object_id])
	assert_eq(_have(e, 0, ["Grizzly Bears", "Dog Umbra"]), [1, 0], "umbra armor")
	_cast(e, "Dog Umbra", [giant.object_id])
	assert_true(e.has_keyword(giant, "Can't block") and e.has_keyword(giant, "Can't attack"))
	_cast(e, "Doom Blade", [giant.object_id])
	assert_eq(_have(e, 1, ["Hill Giant"]), [0], "no armor for them")


func test_embiggen() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var bird := Play.put(e, db, 0, BF, "Ornithopter")
	_quiet(e)
	_cast(e, "Embiggen", [bear.object_id])
	_cast(e, "Embiggen", [bird.object_id])
	assert_eq([_pt(e, bear), _pt(e, bird)], [[4, 4], [3, 5]], "Creature Bear; Artifact Creature Thopter")
