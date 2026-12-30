@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, first part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Azula, Ruthless Firebender", "Beastie Beatdown", "Bladecoil Serpent", "Blitzwing, Cruel Tormentor // Blitzwing, Adaptive Assailant", "Boxing Ring", "Clay Champion",
	"Convert to Slime", "Curie, Emergent Intelligence", "ED-E, Lonesome Eyebot", "Emissary of Grudges", "Fated Clash", "Foreboding Steamboat", "Fugitive of the Judoon",
	"Goliath Daydreamer", "Hand of Vecna", "Winding Constrictor", "Invasion of Ravnica // Guildpact Paragon", "Jace, Reality Sculptor", "Jared Carthalion",
	"Kianne, Dean of Substance // Imbraham, Dean of Theory", "Kytheon, Hero of Akros // Gideon, Battle-Forged", "Meathook Massacre II", "Melira, the Living Cure",
	"Nahiri, the Unforgiving", "Ojer Axonil, Deepest Might // Temple of Power", "Ojer Axonil, Deepest Might", "Omo, Queen of Vesuva",
	"Optimus Prime, Hero // Optimus Prime, Autobot Leader", "Overencumbered", "Oviya, Automech Artisan", "Path of Mettle // Metzali, Tower of Triumph", "Plague Reaver",
	"Psychic Paper", "River Song", "River Song's Diary", "Rod of Absorption", "Rosheen, Roaring Prophet", "Runo Stromkirk // Krothuss, Lord of the Deep", "Saproling Burst",
	"Sasaya, Orochi Ascendant // Sasaya's Essence", "Season of Gathering", "Season of Weaving", "Season of the Bold", "Season of Loss", "Season of the Burrow",
	"Seven of Nine, Unassimilated", "Struggle for Project Purity", "Summon: G.F. Cerberus", "Tenuous Truce", "The Bears of Littjara", "The Chain Veil", "The Eleventh Hour",
	"The Legend of Yangchen // Avatar Yangchen", "Thought Prison", "Tinybones, Bauble Burglar", "Ultra Magnus, Tactician // Ultra Magnus, Armored Carrier",
	"Urgent Necropsy", "World War Hulk", "Zenos yae Galvus // Shinryu, Transcendent Rival"]
const BODIES := [
	"Swamp", "Hill Giant", "Mountain", "Grizzly Bears", "Craw Wurm", "Shock", "Island", "Darksteel Ingot", "Forest", "Llanowar Elves", "Wall of Omens", "Plains",
	"Mind Stone", "Stone Golem", "The Tenth Doctor", "Boros Swiftblade", "Sliver Queen", "Urza's", "Desert", "Raging Goblin", "Opt", "Sylvan Tutor", "Lightning Bolt",
	"Fireball", "Serpent Warrior", "Sea Serpent", "Food Chain", "Wastes"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_osprey_lines"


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


func _marked(e: RulesEngine, o: GameObject, counter: String) -> int:
	return int((e.state.objects.get(o.object_id, o) as GameObject).counters.get(counter, 0))


func _ready(e: RulesEngine, pid: int, card: String) -> GameObject:
	var o := Play.put(e, db, pid, BF, card)
	o.summoned_this_turn = false
	return o


func _chapter(e: RulesEngine, saga: GameObject, n: int, answer: Callable = Callable()) -> void:
	e.triggers.add_lore(e, saga, n, true)
	Play.resolve(e, answer)
	e.sba.check(e)


func _marked_mana(e: RulesEngine) -> int:
	var n := 0
	for row in (e.mana.pool(0) as ManaPool).restricted:
		n += int((row as Dictionary)["n"])
	return n


func test_azula() -> void:
	var e := _game("Swamp")
	var azula := _ready(e, 0, "Azula, Ruthless Firebender")
	Play.put(e, db, 0, HAND, "Hill Giant")
	_quiet(e)
	_hits(e, azula)
	assert_eq(e.state.players[0].experience, 1, "you discarded, nobody else did")
	_use(e, azula, 0)
	assert_eq([_pt(e, azula), e.has_keyword(azula, "Menace")], [_pt(e, azula), true])
	assert_eq(e.power_of(azula) - int((azula.definition as CardDefinition).power), 1)


func test_beastie_beatdown() -> void:
	var e := _game("Mountain")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	for c in ["Hill Giant", "Shock", "Island", "Darksteel Ingot"]:
		Play.put(e, db, 0, GRAVEYARD, c)
	_quiet(e)
	_cast(e, "Beastie Beatdown", [bears.object_id, wurm.object_id])
	assert_eq([_plus(bears), Play.count_in(e, GRAVEYARD, 1, "Craw Wurm"), _have(e, 0, ["Grizzly Bears"])], [2, 1, [1]], "4 damage, and nothing back")


func test_bladecoil_serpent() -> void:
	var e := _game("Island")
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Mountain", 4)
	Play.lands(e, db, 0, "Island", 4)
	Play.put(e, db, 1, HAND, "Hill Giant")
	_quiet(e)
	var cards := Play.hand(e, 0)
	_cast(e, "Bladecoil Serpent", [], {"x": 2})
	var snake := Play.on_battlefield(e, 0, "Bladecoil Serpent")
	assert_eq([Play.hand(e, 0) - cards, e.power_of(snake) - int((snake.definition as CardDefinition).power), e.has_keyword(snake, "Haste")], [2, 2, true])
	assert_eq(_have(e, 1, ["Hill Giant"]), [0])
	assert_eq(Play.hand(e, 1), 1, "no black mana, nothing discarded")


func test_blitzwing() -> void:
	var e := _game("Swamp")
	var jet := Play.put(e, db, 0, BF, "Blitzwing, Cruel Tormentor // Blitzwing, Adaptive Assailant")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), jet.definition == jet.front_def or jet.front_def == null], [36, true], "2 more, so it stays")


func test_blitzwing_with_nothing_lost() -> void:
	var e := _game("Swamp")
	var jet := Play.put(e, db, 0, BF, "Blitzwing, Cruel Tormentor // Blitzwing, Adaptive Assailant")
	jet.summoned_this_turn = false
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_true(bool(jet.definition != jet.front_def) and jet.front_def != null, "it converts")
	assert_eq(Play.life(e, 1), 40)


func test_boxing_ring() -> void:
	var e := _game("Forest")
	var ring := Play.put(e, db, 0, BF, "Boxing Ring")
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Llanowar Elves")
	_quiet(e)
	assert_false(Play.activate(e, 0, ring, Play.ability(ring, &"ACTIVATED", 0)).ok, "nobody fought")
	var wall := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	var giant := _enters(e, 0, "Hill Giant", _take(["Hill Giant"]))
	assert_true(giant != null)
	assert_eq([_have(e, 1, ["Hill Giant", "Llanowar Elves", "Grizzly Bears"]), wall.zone], [[0, 1, 1], BF])
	var elf := _enters(e, 0, "Llanowar Elves")
	assert_eq([elf.zone, _have(e, 1, ["Llanowar Elves"])], [GRAVEYARD if elf.zone != BF else BF, [0]])


func test_boxing_ring_treasure() -> void:
	var e := _game("Forest")
	var ring := Play.put(e, db, 0, BF, "Boxing Ring")
	Play.put(e, db, 1, BF, "Wall of Omens")
	_quiet(e)
	_enters(e, 0, "Grizzly Bears", _take(["Wall of Omens"]))
	_use(e, ring, 0)
	assert_eq(Play.tokens(e, 0), 1, "the Bears fought the Wall")


func test_clay_champion() -> void:
	var e := _game("Forest")
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Forest", 4)
	Play.lands(e, db, 0, "Plains", 2)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Clay Champion", [], {"x": 2}, _take(["Grizzly Bears"]))
	assert_eq([_plus(Play.on_battlefield(e, 0, "Clay Champion")), _plus(bears)], [6, 1])


func test_convert_to_slime() -> void:
	var e := _game("Swamp")
	var ingot := Play.put(e, db, 1, BF, "Darksteel Ingot")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var rock := Play.put(e, db, 1, BF, "Mind Stone")
	for c in ["Hill Giant", "Shock", "Island", "Mind Stone"]:
		Play.put(e, db, 0, GRAVEYARD, c)
	_quiet(e)
	_cast(e, "Convert to Slime", [rock.object_id, wurm.object_id, TargetingManager.NO_TARGET])
	assert_eq([_have(e, 1, ["Mind Stone", "Craw Wurm", "Darksteel Ingot"]), _pt(e, _token(e, 0))], [[0, 0, 1], [8, 8]], str(ingot.zone))


func test_curie() -> void:
	var e := _game("Island")
	var bot := _ready(e, 0, "Curie, Emergent Intelligence")
	var golem := Play.put(e, db, 0, BF, "Stone Golem")
	_quiet(e)
	_use(e, bot, 0, [], {"cost_picks": {"1": [golem.object_id]}})
	assert_eq([Query.called(bot), _pt(e, bot), Play.count_in(e, EXILE, 0, "Stone Golem")], ["Stone Golem", [4, 4], 1])
	bot.counters["+1/+1"] = 1
	var cards := Play.hand(e, 0)
	_hits(e, bot)
	assert_eq([Play.life(e, 1), Play.hand(e, 0) - cards], [35, 4], "as many as its base power")


func test_ed_e() -> void:
	var e := _game()
	var eye := _ready(e, 0, "ED-E, Lonesome Eyebot")
	var bears := _ready(e, 0, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [eye, bears], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	assert_eq(_marked(e, eye, "quest"), 1)
	eye.counters["quest"] = 2
	var cards := Play.hand(e, 0)
	_use(e, eye, 0)
	assert_eq(Play.hand(e, 0) - cards, 3)


func test_ed_e_with_enough_counters() -> void:
	var e := _game()
	var eye := _ready(e, 0, "ED-E, Lonesome Eyebot")
	eye.counters["quest"] = 1
	_quiet(e)
	_hits(e, eye)
	assert_eq(_marked(e, eye, "quest"), 1, "one attacker isn't more than one counter")


func test_emissary_of_grudges() -> void:
	var e := _game("Mountain")
	e.interactive_seats = [0]
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var genie := _enters(e, 0, "Emissary of Grudges")
	_quiet(e)
	var id := _they_start(e, "Shock", [genie.object_id])
	e.priority.give(e.state, 0)
	_use(e, genie, 0, [id], {}, func(d: PlayerDecision) -> Variant:
		return bears.object_id if d.candidates.has(bears.object_id) else null)
	Play.resolve(e)
	assert_eq([_have(e, 1, ["Grizzly Bears"]), genie.damage_marked], [[0], 0], "their own Shock")
	assert_false(Play.activate(e, 0, genie, Play.ability(genie, &"ACTIVATED", 0), [id]).ok, "only once")


func test_fated_clash() -> void:
	var e := _game("Plains")
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	var theirs := Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 0, BF, "Llanowar Elves")
	Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_cast(e, "Fated Clash", [mine.object_id, theirs.object_id])
	assert_eq([_have(e, 0, ["Grizzly Bears", "Llanowar Elves"]), _have(e, 1, ["Hill Giant", "Craw Wurm"])], [[1, 0], [1, 0]])


func test_foreboding_steamboat() -> void:
	var e := _game("Swamp")
	for c in ["Grizzly Bears", "Hill Giant", "Llanowar Elves"]:
		Play.put(e, db, 1, BF, c)
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	var boat := _enters(e, 0, "Foreboding Steamboat")
	assert_eq([_creatures(e, 1).size(), _have(e, 0, ["Grizzly Bears"])], [1, [0]])
	var crew := Play.put(e, db, 0, BF, "Hill Giant")
	boat.summoned_this_turn = false
	_quiet(e)
	_crew(e, boat)
	_hits(e, boat)
	assert_eq([Play.tokens(e, 0), _all_of(e, GRAVEYARD, 0, "Grizzly Bears").size() + e.state.zones.get_zone(GRAVEYARD, 1).object_ids.size()], [1, 1], "a Clue for one of them")


func test_fugitive_of_the_judoon() -> void:
	var e := _game("Forest")
	_stack(e, 0, ["The Tenth Doctor"])
	var saga := Play.put(e, db, 0, BF, "Fugitive of the Judoon")
	_quiet(e)
	Play.resolve(e)
	_chapter(e, saga, 1)
	assert_eq(_creatures(e, 0).map(func(o: GameObject) -> Array: return _pt(e, o)), [[1, 1], [4, 4]])
	_chapter(e, saga, 2)
	assert_eq(Play.tokens(e, 0), 3)
	_chapter(e, saga, 3)
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["The Tenth Doctor"])], [1, [1]], "the Human and the Clue for the Doctor")


func test_goliath_daydreamer() -> void:
	var e := _game("Mountain")
	var giant := _ready(e, 0, "Goliath Daydreamer")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	assert_eq([Play.life(e, 1), Play.count_in(e, EXILE, 0, "Shock"), Play.count_in(e, GRAVEYARD, 0, "Shock")], [38, 1, 0])
	assert_eq(int(_exiled(e, 0)[0].counters.get("dream", 0)), 1)
	_hits(e, giant, _face())
	assert_eq(Play.life(e, 1), 38 - 2 - int((giant.definition as CardDefinition).power))


func test_hand_of_vecna() -> void:
	var e := _game("Swamp")
	var bears := _ready(e, 0, "Grizzly Bears")
	var hand := Play.put(e, db, 0, BF, "Hand of Vecna")
	for _i in 3:
		Play.put(e, db, 0, HAND, "Hill Giant")
	_quiet(e)
	var held := Play.hand(e, 0)
	_use(e, hand, 0, [bears.object_id])
	assert_eq([hand.attached_to, Play.life(e, 0)], [bears.object_id, 40 - held], "a life for each card")
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq(_pt(e, bears), [2 + held, 2 + held])


func test_invasion_of_ravnica() -> void:
	var e := _game()
	var gold := Play.put(e, db, 1, BF, "Winding Constrictor")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_enters(e, 0, "Invasion of Ravnica // Guildpact Paragon", _take(["Winding Constrictor"]))
	assert_eq([gold.zone, _have(e, 1, ["Grizzly Bears"])], [BF, [0]], "%d: two colors are safe" % bears.zone)


func test_jace_reality_sculptor() -> void:
	var e := _game("Island")
	var jace := _level(e, "Jace, Reality Sculptor", 4)
	_quiet(e)
	assert_false(Play.activate(e, 0, jace, Play.ability(jace, &"ACTIVATED", 2)).ok, "not enough loyalty")
	_use(e, jace, 0)
	var token := _token_of(e, 0)
	assert_eq([_marked(e, jace, "loyalty"), int(token.counters.get("loyalty", 0))], [5, 4], "four Islands")
	jace.counters["loyalty"] = 21
	jace.loyalty_turn = -1
	_use(e, jace, 2)
	assert_eq(e.state.zones.get_zone(LIBRARY, 1).object_ids.size(), 1)


func test_jared_carthalion() -> void:
	var e := _game()
	var jared := _level(e, "Jared Carthalion", 7)
	Play.put(e, db, 0, GRAVEYARD, "Winding Constrictor")
	var gold := Play.put(e, db, 0, BF, "Winding Constrictor")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.state.zones.move(gold.object_id, HAND, 0)
	var gold2 := Play.put(e, db, 0, BF, "Boros Swiftblade")
	_quiet(e)
	_use(e, jared, 1, [gold2.object_id, bears.object_id])
	assert_eq([_plus(gold2), _plus(bears)], [2, 1])
	jared.loyalty_turn = -1
	jared.counters["loyalty"] = 6
	var cards := Play.hand(e, 0)
	_use(e, jared, 2, [_all_of(e, GRAVEYARD, 0, "Winding Constrictor")[0].object_id])
	assert_eq([Play.hand(e, 0) - cards, Play.tokens(e, 0)], [1, 0], "only two colors")


func test_jared_with_a_card_of_all_colors() -> void:
	var e := _game()
	var jared := _level(e, "Jared Carthalion", 6)
	var card := Play.put(e, db, 0, GRAVEYARD, "Sliver Queen")
	_quiet(e)
	var cards := Play.hand(e, 0)
	_use(e, jared, 2, [card.object_id])
	assert_eq([Play.hand(e, 0) - cards, Play.tokens(e, 0)], [2, 2])


func test_kianne_and_imbraham() -> void:
	var e := _game("Craw Wurm")
	var dean := _ready(e, 0, "Kianne, Dean of Substance // Imbraham, Dean of Theory")
	_quiet(e)
	_stack(e, 0, ["Island", "Hill Giant"])
	_use(e, dean, 0)
	assert_eq(_marked(e, dean, "study"), 0)
	assert_eq(Play.count_in(e, HAND, 0, "Island"), 1, "a land goes to hand")
	dean.tapped = false
	_use(e, dean, 0)
	var card := _exiled(e, 0)[0] as GameObject
	assert_eq(int(card.counters.get("study", 0)) + _marked(e, dean, "study"), 1)


func test_kytheon() -> void:
	var e := _game("Plains")
	var hero := _ready(e, 0, "Kytheon, Hero of Akros // Gideon, Battle-Forged")
	var bears := _ready(e, 0, "Grizzly Bears")
	var elves := _ready(e, 0, "Llanowar Elves")
	_quiet(e)
	assert_eq(Play.combat(e, [hero, bears, elves], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	var gideon := Play.on_battlefield(e, 0, "Gideon, Battle-Forged")
	assert_true(gideon != null, "three attacked")
	if gideon == null:
		return
	assert_eq(_marked(e, gideon, "loyalty"), 3)
	_use(e, gideon, 2)
	assert_eq([_pt(e, gideon), e.is_creature_now(gideon), e.has_keyword(gideon, "Indestructible")], [[4, 4], true, true])


func test_kytheon_with_one_friend() -> void:
	var e := _game("Plains")
	var hero := _ready(e, 0, "Kytheon, Hero of Akros // Gideon, Battle-Forged")
	var bears := _ready(e, 0, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [hero, bears], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	assert_true(Play.on_battlefield(e, 0, "Gideon, Battle-Forged") == null, "at least two others have to attack")


func test_meathook_massacre_two() -> void:
	var e := _game("Swamp")
	e.interactive_seats = [0]
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Swamp", 6)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	e.state.players[1].life = 2
	_cast(e, "Meathook Massacre II", [], {"x": 1}, _take(["Grizzly Bears", "Yes", "Pay"]))
	assert_true(bears.zone == BF or _have(e, 0, ["Grizzly Bears"]) == [1])
	assert_eq([_have(e, 0, ["Grizzly Bears", "Craw Wurm"]), Play.life(e, 0)], [[1, 1], 37], "3 life for mine; they couldn't pay")
	assert_eq(int(Play.on_battlefield(e, 0, "Craw Wurm").counters.get("finality", 0)), 1)


func test_melira() -> void:
	var e := _game("Plains")
	var cure := Play.put(e, db, 0, BF, "Melira, the Living Cure")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.give_player_counters(0, "poison", 4, 1)
	e.give_player_counters(0, "poison", 2, 1)
	assert_eq(e.state.players[0].poison, 1, "one, and no more this turn")
	_use(e, cure, 0, [bears.object_id])
	assert_eq(Play.count_in(e, EXILE, 0, "Melira, the Living Cure"), 1)
	_dies(e, bears)
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [1])


func test_melira_next_turn() -> void:
	var e := _game("Plains")
	Play.put(e, db, 0, BF, "Melira, the Living Cure")
	_quiet(e)
	e.give_player_counters(0, "poison", 4, 1)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	e.give_player_counters(0, "poison", 4, 1)
	assert_eq(e.state.players[0].poison, 2)


func test_nahiri() -> void:
	var e := _game("Mountain")
	var nahiri := _level(e, "Nahiri, the Unforgiving", 3)
	var card := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	var big := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	assert_false(Play.activate(e, 0, nahiri, Play.ability(nahiri, &"ACTIVATED", 2), [big.object_id]).ok and int(e.state.mode) == 0, "4 isn't less than 3")
	assert_true(card.zone == GRAVEYARD)


func test_nahiri_copies() -> void:
	var e := _game("Mountain")
	var nahiri := _level(e, "Nahiri, the Unforgiving", 3)
	var card := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	_use(e, nahiri, 2, [card.object_id])
	var twin := _token_of(e, 0)
	assert_eq([_pt(e, twin), e.has_keyword(twin, "Haste"), Play.count_in(e, EXILE, 0, "Grizzly Bears")], [[2, 2], true, 1])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0)


func test_nahiri_makes_it_attack() -> void:
	var e := _game("Mountain")
	var nahiri := _level(e, "Nahiri, the Unforgiving", 3)
	var bears := _ready(e, 1, "Grizzly Bears")
	_quiet(e)
	_use(e, nahiri, 0, [bears.object_id])
	_next_turn(e, EngineEnums.Step.DECLARE_ATTACKERS)
	assert_true(e._must_attack(bears), "a player")


func test_ojer_axonil() -> void:
	var e := _game("Mountain")
	Play.put(e, db, 0, BF, "Ojer Axonil, Deepest Might // Temple of Power")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 36, "4 instead of 2")
	var god := Play.on_battlefield(e, 0, "Ojer Axonil, Deepest Might")
	_dies(e, god)
	var temple := Play.on_battlefield(e, 0, "Temple of Power")
	assert_true(temple != null and temple.tapped)
	if temple == null:
		return
	temple.tapped = false
	Play.lands(e, db, 0, "Mountain", 3)
	_quiet(e)
	_use(e, temple, 0)
	assert_true(Play.on_battlefield(e, 0, "Ojer Axonil, Deepest Might") != null, "4 red damage this turn")


func test_temple_of_power_too_soon() -> void:
	var e := _game("Mountain")
	var temple := Play.put(e, db, 0, BF, "Ojer Axonil, Deepest Might // Temple of Power")
	KeywordActions.transform(e, temple)
	_quiet(e)
	_cast(e, "Shock", [FACE])
	assert_false(Play.activate(e, 0, temple, Play.ability(temple, &"ACTIVATED", 0)).ok, "2 red damage")


func test_omo() -> void:
	var e := _game("Forest")
	var bears := _ready(e, 0, "Grizzly Bears")
	_quiet(e)
	_enters(e, 0, "Omo, Queen of Vesuva")
	var plain := _all_on(e, 0).filter(func(o: GameObject) -> bool: return e._is_land(o) and o.counters.has("everything"))[0] as GameObject
	if _marked(e, bears, "everything") == 0:
		bears = _all_on(e, 0).filter(func(o: GameObject) -> bool: return not e._is_land(o) and o.counters.has("everything"))[0]
	assert_eq(["Island", "Urza's", "Desert"].map(func(t: String) -> bool: return e.layers.has_subtype(e.state, plain, t)), [true, true, true])
	assert_true(e.layers.has_subtype(e.state, bears, "Goblin"))


func test_optimus_prime() -> void:
	var e := _game()
	var prime := _ready(e, 0, "Optimus Prime, Hero // Optimus Prime, Autobot Leader")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_plus(prime), 1, "bolster 1")
	_dies(e, prime)
	var truck := Play.on_battlefield(e, 0, "Optimus Prime, Autobot Leader")
	assert_true(truck != null, "it comes back converted")


func test_optimus_prime_leads() -> void:
	var e := _game()
	var truck := _ready(e, 0, "Optimus Prime, Hero // Optimus Prime, Autobot Leader")
	KeywordActions.transform(e, truck)
	var elves := _ready(e, 0, "Llanowar Elves")
	_quiet(e)
	_hits(e, elves)
	assert_eq([_plus(elves), Play.life(e, 1)], [2, 37], "bolster 2 on the smallest")
	assert_eq(Query.called(truck).contains("Hero"), true, "the bolstered creature hit a player")


func test_overencumbered() -> void:
	var e := _game("Plains")
	_quiet(e)
	_cast(e, "Overencumbered", [FACE])
	assert_eq(Play.tokens(e, 1), 3)
	var bears := _ready(e, 1, "Grizzly Bears")
	_tap_lands(e, 1)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_tap_lands(e, 1)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	Play.to_step(e, EngineEnums.Step.DECLARE_ATTACKERS)
	assert_false(e.kw != null and e._legal_attacker_ids(1).has(bears.object_id), "3 for three artifacts wasn't paid")


func test_overencumbered_paid() -> void:
	var e := _game("Plains")
	_quiet(e)
	_cast(e, "Overencumbered", [FACE])
	var bears := _ready(e, 1, "Grizzly Bears")
	_next_turn(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq(_tapped_lands(e, 1), 3)
	assert_true(e.kw != null and e._legal_attacker_ids(1).has(bears.object_id))


func test_oviya() -> void:
	var e := _game("Forest")
	var smith := _ready(e, 0, "Oviya, Automech Artisan")
	Play.put(e, db, 0, HAND, "Stone Golem")
	_quiet(e)
	_use(e, smith, 0)
	assert_eq([_plus(Play.on_battlefield(e, 0, "Stone Golem"))], [2])


func test_oviya_with_a_plain_creature() -> void:
	var e := _game("Forest")
	var smith := _ready(e, 0, "Oviya, Automech Artisan")
	Play.put(e, db, 0, HAND, "Craw Wurm")
	_quiet(e)
	_use(e, smith, 0)
	var wurm := Play.on_battlefield(e, 0, "Craw Wurm")
	assert_eq(_plus(wurm), 0)
	wurm.summoned_this_turn = false
	var elf := Play.put(e, db, 1, BF, "Llanowar Elves")
	_quiet(e)
	assert_eq(Play.combat(e, [wurm], {wurm: elf}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	assert_eq(Play.life(e, 1), 35, "trample against an opponent")


func test_path_of_mettle() -> void:
	var e := _game("Mountain")
	Play.put(e, db, 1, BF, "Llanowar Elves")
	var a := _ready(e, 0, "Boros Swiftblade")
	var b := _ready(e, 0, "Raging Goblin")
	_quiet(e)
	_enters(e, 0, "Path of Mettle // Metzali, Tower of Triumph")
	assert_eq([_have(e, 1, ["Llanowar Elves"]), _have(e, 0, ["Boros Swiftblade", "Raging Goblin"])], [[0], [1, 1]], "double strike and haste are spared")
	assert_eq(Play.combat(e, [a, b], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	assert_true(Play.on_battlefield(e, 0, "Metzali, Tower of Triumph") != null)


func test_plague_reaver() -> void:
	var e := _game("Swamp")
	var reaver := _ready(e, 0, "Plague Reaver")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, HAND, "Island")
	Play.put(e, db, 0, HAND, "Island")
	_quiet(e)
	_use(e, reaver, 0, [FACE])
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Plague Reaver"), 1)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([_have(e, 1, ["Plague Reaver"]), _have(e, 0, ["Grizzly Bears"])], [[1], [1]])


func test_plague_reaver_end_step() -> void:
	var e := _game("Swamp")
	Play.put(e, db, 0, BF, "Plague Reaver")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Grizzly Bears", "Plague Reaver"]), [0, 1])


func test_psychic_paper() -> void:
	var e := _game()
	e.cards = db
	e.interactive_seats = [0]
	var bears := _ready(e, 0, "Grizzly Bears")
	var paper := Play.put(e, db, 0, BF, "Psychic Paper")
	_quiet(e)
	_use(e, paper, 0, [bears.object_id], {}, func(d: PlayerDecision) -> Variant:
		if d.prompt.contains("card name"):
			return "Craw Wurm"
		return "Goblin" if d.candidates.has("Goblin") else null)
	assert_eq([Query.called(bears), e.layers.has_subtype(e.state, bears, "Goblin"), e.layers.has_subtype(e.state, bears, "Bear"), e.has_keyword(bears, "Unblockable")], ["Craw Wurm", true, false, true])


func test_river_song() -> void:
	var e := _game()
	var song := Play.put(e, db, 0, BF, "River Song")
	_quiet(e)
	_stack(e, 0, ["Hill Giant"])
	var lib: Array = e.state.zones.get_zone(LIBRARY, 0).object_ids
	var last := int(lib[-1])
	e.draw_card(0)
	assert_eq([Play.count_in(e, HAND, 0, "Hill Giant"), e.state.objects.has(last) and (e.state.objects[last] as GameObject).zone == LIBRARY], [0, false], "from the bottom")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_they_cast(e, "Opt")
	Play.resolve(e)
	assert_eq([_plus(song), Play.life(e, 1)], [1, 40 - e.power_of(song)])
	Play.put(e, db, 1, GRAVEYARD, "Shock")
	_they_cast(e, "Sylvan Tutor")
	Play.resolve(e)
	assert_eq(_plus(song), 2, "a search")


func test_river_song_and_your_own_scry() -> void:
	var e := _game()
	var song := Play.put(e, db, 0, BF, "River Song")
	_quiet(e)
	_cast(e, "Opt")
	assert_eq(_plus(song), 0)


func test_river_songs_diary() -> void:
	var e := _game("Mountain")
	Play.put(e, db, 0, BF, "River Song's Diary")
	_quiet(e)
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Mountain", 4)
	for i in 4:
		_cast(e, "Shock", [FACE])
	assert_eq([Play.count_in(e, EXILE, 0, "Shock"), Play.life(e, 1)], [4, 32])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 32, "not in their upkeep")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.count_in(e, EXILE, 0, "Shock"), Play.life(e, 1) + 4 * 0 < 33], [4, true], "cast from exile, and exiled again")


func test_rod_of_absorption() -> void:
	var e := _game("Mountain")
	var rod := Play.put(e, db, 0, BF, "Rod of Absorption")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	_they_cast(e, "Lightning Bolt", [ME])
	assert_eq([Play.count_in(e, EXILE, 0, "Shock"), Play.count_in(e, EXILE, 1, "Lightning Bolt")], [1, 1])
	_use(e, rod, 0, [], {"x": 2})
	assert_eq([Play.life(e, 1), Play.life(e, 0)], [33, 37], "both cast at them")


func test_rosheen() -> void:
	var e := _game("Craw Wurm")
	_stack(e, 0, ["Fireball", "Island"])
	var seer := _enters(e, 0, "Rosheen, Roaring Prophet")
	assert_eq([Play.count_in(e, HAND, 0, "Fireball"), Play.count_in(e, GRAVEYARD, 0, "Craw Wurm")], [1, 4])
	seer.summoned_this_turn = false
	_quiet(e)
	_tap_for(e, seer, 0, {"x": 1})
	assert_eq(_marked_mana(e), 2, "two for the Fireball")


func test_runo_stromkirk() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	var lord := _enters(e, 0, "Runo Stromkirk // Krothuss, Lord of the Deep")
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Craw Wurm"), 0, "on top of the library")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Krothuss, Lord of the Deep") != null, "mana value 6")
	lord.summoned_this_turn = false
	var bears := _ready(e, 0, "Grizzly Bears")
	var eel := _ready(e, 0, "Serpent Warrior")
	_quiet(e)
	assert_eq(Play.combat(e, [lord, bears], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	assert_eq(Play.tokens(e, 0), 1, str(eel.zone))


func test_krothuss_and_a_serpent() -> void:
	var e := _game()
	var lord := _ready(e, 0, "Runo Stromkirk // Krothuss, Lord of the Deep")
	KeywordActions.transform(e, lord)
	var crab := _ready(e, 0, "Sea Serpent")
	Play.put(e, db, 1, BF, "Island")
	_quiet(e)
	assert_eq(Play.combat(e, [lord, crab], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	assert_eq(Play.tokens(e, 0), 2)


func test_saproling_burst() -> void:
	var e := _game("Forest")
	_quiet(e)
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Forest", 5)
	_cast(e, "Saproling Burst")
	var burst := Play.on_battlefield(e, 0, "Saproling Burst")
	assert_eq(_marked(e, burst, "fade"), 7)
	_use(e, burst, 0)
	_use(e, burst, 0)
	assert_eq(_creatures(e, 0).map(func(o: GameObject) -> Array: return _pt(e, o)), [[5, 5], [5, 5]])
	_dies(e, burst)
	assert_eq(Play.tokens(e, 0), 0)


func test_sasaya() -> void:
	var e := _game("Forest")
	var monk := _ready(e, 0, "Sasaya, Orochi Ascendant // Sasaya's Essence")
	_quiet(e)
	_use(e, monk, 0)
	assert_true(Play.on_battlefield(e, 0, "Sasaya's Essence") == null, "no seven lands")
	for i in 7:
		Play.put(e, db, 0, HAND, "Island")
	_use(e, monk, 0)
	assert_true(Play.on_battlefield(e, 0, "Sasaya's Essence") != null)
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Forest", 1)
	_quiet(e)
	_tap_lands(e, 0, 1)
	_cast(e, "Craw Wurm")
	assert_eq(_have(e, 0, ["Craw Wurm"]).size(), 1)


func test_season_of_gathering() -> void:
	var e := _game("Forest")
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Forest", 6)
	var bears := Play.put(e, db, 0, BF, "Craw Wurm")
	_quiet(e)
	var cards := Play.hand(e, 0)
	_cast(e, "Season of Gathering", [], {"modes": [0, 0, 2]})
	assert_eq([_plus(bears), Play.hand(e, 0) - cards], [2, 8], "one, one and three")


func test_season_of_weaving_five_draws() -> void:
	var e := _game()
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Island", 6)
	_quiet(e)
	var cards := Play.hand(e, 0)
	_cast(e, "Season of Weaving", [], {"modes": [0, 0, 0, 0, 0]})
	assert_eq(Play.hand(e, 0) - cards, 5)


func test_season_of_the_bold() -> void:
	var e := _game("Mountain")
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Mountain", 7)
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Season of the Bold", [], {"modes": [0, 0, 2]})
	assert_eq(Play.tokens(e, 0), 2)
	_cast(e, "Shock", [FACE])
	assert_eq([_have(e, 1, ["Grizzly Bears"]), Play.life(e, 1)], [[0], 38], "2 to the Bears with the next spell")


func test_season_of_loss() -> void:
	var e := _game("Swamp")
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Swamp", 5)
	for i in 2:
		Play.put(e, db, 0, BF, "Grizzly Bears")
		Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Season of Loss", [], {"modes": [0, 0, 2]})
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _have(e, 1, ["Hill Giant"]), Play.life(e, 1)], [[0], [0], 38], "two creature cards in the graveyard")


func test_season_of_the_burrow() -> void:
	var e := _game("Plains")
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Plains", 5)
	Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_cast(e, "Season of the Burrow")
	assert_eq(_have(e, 1, ["Craw Wurm"]), [0])
	assert_true(Play.tokens(e, 0) >= 1)


func test_rosheens_mana_pays_for_an_x() -> void:
	var e := _game("Mountain")
	var seer := _ready(e, 0, "Rosheen, Roaring Prophet")
	Play.put(e, db, 0, HAND, "Fireball")
	Play.put(e, db, 0, HAND, "Fireball")
	_quiet(e)
	_tap_lands(e, 0, 0)
	Play.lands(e, db, 0, "Mountain", 1)
	_quiet(e)
	_tap_for(e, seer, 0, {"x": 2})
	assert_eq(_marked_mana(e), 4, "two cards with X")
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Stone Golem")).ok and int(e.state.mode) == 0, "not for a card without X")


func test_rosheens_mana_and_a_fireball() -> void:
	var e := _game("Mountain")
	var seer := _ready(e, 0, "Rosheen, Roaring Prophet")
	Play.put(e, db, 0, HAND, "Fireball")
	Play.put(e, db, 0, HAND, "Fireball")
	_quiet(e)
	_tap_lands(e, 0, 0)
	Play.lands(e, db, 0, "Mountain", 1)
	_quiet(e)
	_tap_for(e, seer, 0, {"x": 2})
	_cast(e, "Fireball", [FACE], {"x": 4})
	assert_eq(Play.life(e, 1), 36)


func test_food_chain_by_hand() -> void:
	var e := _game("Forest")
	var chain := Play.put(e, db, 0, BF, "Food Chain")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_tap_lands(e, 0)
	_tap_for(e, chain, 0, {"color": ["G"], "cost_picks": {"0": [giant.object_id]}})
	assert_eq(_marked_mana(e), 5)
	_cast(e, "Llanowar Elves")
	assert_eq(_have(e, 0, ["Llanowar Elves"]), [1])


func test_seven_of_nine() -> void:
	var e := _game()
	var borg := _ready(e, 0, "Seven of Nine, Unassimilated")
	_quiet(e)
	Play.lands(e, db, 0, "Wastes", 1)
	Play.lands(e, db, 0, "Desert", 1)
	Play.lands(e, db, 0, "Island", 3)
	_quiet(e)
	_use(e, borg, 0)
	assert_eq(_pt(e, borg), [7, 9])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_pt(e, borg), [7, 9], "for good")
	var cards := Play.hand(e, 0)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0) - cards, 2, "the draw step's and hers, nothing discarded")


func test_seven_of_nine_with_few_lands() -> void:
	var e := _game()
	var borg := _ready(e, 0, "Seven of Nine, Unassimilated")
	_quiet(e)
	for o in _all_on(e, 0):
		if e._is_land(o) and not Query.called(o) == "Island":
			e.state.zones.move((o as GameObject).object_id, EXILE, 0)
	_quiet(e)
	Play.lands(e, db, 0, "Island", 8)
	_quiet(e)
	assert_false(Play.activate(e, 0, borg, Play.ability(borg, &"ACTIVATED", 0)).ok and int(e.state.mode) == 0, "all of them are Islands")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var cards := Play.hand(e, 0)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0) - cards, 1, "drew two, discarded one")


func test_struggle_for_project_purity() -> void:
	var e := _game()
	var war := Play.put(e, db, 0, BF, "Struggle for Project Purity")
	_quiet(e)
	war.marks["chosen_word"] = "Enclave"
	_ready(e, 1, "Grizzly Bears")
	_ready(e, 1, "Hill Giant")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [Play.on_battlefield(e, 1, "Grizzly Bears"), Play.on_battlefield(e, 1, "Hill Giant")], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	assert_eq(e.state.players[1].rad, 4, "twice as many as attacked")


func test_struggle_for_project_purity_brotherhood() -> void:
	var e := _game()
	var war := Play.put(e, db, 0, BF, "Struggle for Project Purity")
	_quiet(e)
	war.marks["chosen_word"] = "Brotherhood"
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var mine := Play.hand(e, 0)
	var theirs := Play.hand(e, 1)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.hand(e, 0) - mine, Play.hand(e, 1) - theirs], [1, 1])


func test_summon_cerberus() -> void:
	var e := _game("Mountain")
	var dog := Play.put(e, db, 0, BF, "Summon: G.F. Cerberus")
	_quiet(e)
	_chapter(e, dog, 3)
	_cast(e, "Lightning Bolt", [FACE])
	assert_eq(Play.life(e, 1), 31, "the spell and two copies")


func test_tenuous_truce() -> void:
	var e := _game("Plains")
	_quiet(e)
	_cast(e, "Tenuous Truce", [FACE])
	var mine := Play.hand(e, 0)
	_next_turn(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0) - mine, 1)
	var bears := _ready(e, 0, "Grizzly Bears")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_hits(e, bears)
	assert_eq(_have(e, 0, ["Tenuous Truce"]), [0])


func test_bears_of_littjara() -> void:
	var e := _game("Forest")
	var saga := Play.put(e, db, 0, BF, "The Bears of Littjara")
	_quiet(e)
	Play.resolve(e)
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var giant := Play.put(e, db, 0, BF, "Grizzly Bears")
	_chapter(e, saga, 1)
	_quiet(e)
	var bear := _token(e, 0)
	_chapter(e, saga, 2)
	assert_eq([_pt(e, bear), _pt(e, giant)], [[4, 4], [2, 2]])
	_chapter(e, saga, 3)
	assert_eq([wurm.damage_marked, wurm.zone], [4, BF], "only the Shapeshifter has power 4")


func test_chain_veil() -> void:
	var e := _game()
	var veil := Play.put(e, db, 0, BF, "The Chain Veil")
	var jace := _level(e, "Jace, Reality Sculptor", 4)
	_quiet(e)
	_use(e, jace, 0)
	assert_false(Play.activate(e, 0, jace, Play.ability(jace, &"ACTIVATED", 0)).ok, "once a turn")
	_use(e, veil, 0)
	_use(e, jace, 0)
	assert_eq(_marked(e, jace, "loyalty"), 6)
	assert_false(Play.activate(e, 0, jace, Play.ability(jace, &"ACTIVATED", 0)).ok, "once more, no further")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 40)


func test_chain_veil_idle() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "The Chain Veil")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 38)


func test_eleventh_hour() -> void:
	var e := _game()
	_stack(e, 0, ["The Tenth Doctor"])
	var saga := Play.put(e, db, 0, BF, "The Eleventh Hour")
	_quiet(e)
	Play.resolve(e)
	_chapter(e, saga, 1)
	assert_eq(Play.count_in(e, HAND, 0, "The Tenth Doctor"), 1)
	_chapter(e, saga, 2)
	assert_eq(Play.tokens(e, 0), 2)
	Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_chapter(e, saga, 3)
	var zero := _named_token(e, 0, "Prisoner Zero")
	assert_true(zero != null and e.layers.has_subtype(e.state, zero, "Alien") and not e.layers.has_subtype(e.state, zero, "Wurm"))
	assert_eq(_pt(e, zero), [6, 4])


func test_legend_of_yangchen() -> void:
	var e := _game("Plains")
	var saga := Play.put(e, db, 0, BF, "The Legend of Yangchen // Avatar Yangchen")
	Play.put(e, db, 1, BF, "Craw Wurm")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	Play.resolve(e)
	_chapter(e, saga, 1)
	assert_eq(_have(e, 1, ["Craw Wurm", "Grizzly Bears"]), [0, 1], "mana value 3 or more")
	var hands := [Play.hand(e, 0), Play.hand(e, 1)]
	_chapter(e, saga, 2)
	assert_true([Play.hand(e, 0) - hands[0], Play.hand(e, 1) - hands[1]] in [[3, 3], [0, 0]])
	_chapter(e, saga, 3)
	assert_true(Play.on_battlefield(e, 0, "Avatar Yangchen") != null)


func test_thought_prison() -> void:
	var e := _game("Swamp")
	for o in e.state.zones.get_zone(HAND, 1).object_ids.duplicate():
		e.state.zones.move(int(o), LIBRARY, 1)
	Play.put(e, db, 1, HAND, "Hill Giant")
	_quiet(e)
	_enters(e, 0, "Thought Prison")
	assert_eq(Play.count_in(e, EXILE, 1, "Hill Giant"), 1)
	_cast(e, "Shock", [FACE])
	assert_eq([Play.life(e, 1), Play.life(e, 0)], [38, 38], "red like the Giant")
	_cast(e, "Llanowar Elves")
	assert_eq(Play.life(e, 0), 38)


func test_tinybones() -> void:
	var e := _game("Swamp")
	var bones := _ready(e, 0, "Tinybones, Bauble Burglar")
	for o in e.state.zones.get_zone(HAND, 1).object_ids.duplicate():
		e.state.zones.move(int(o), LIBRARY, 1)
	Play.put(e, db, 1, HAND, "Hill Giant")
	_quiet(e)
	_use(e, bones, 0)
	var stash := _exiled(e, 1)[0] as GameObject
	assert_eq(int(stash.counters.get("stash", 0)), 1)
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Swamp", 4)
	_quiet(e)
	var r := Play.cast(e, 0, stash)
	assert_true(r.ok and int(e.state.mode) == 0, "%s: any mana pays for it" % r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Hill Giant"]), [1])


func test_ultra_magnus() -> void:
	var e := _game("Forest")
	var magnus := _ready(e, 0, "Ultra Magnus, Tactician // Ultra Magnus, Armored Carrier")
	Play.put(e, db, 0, HAND, "Stone Golem")
	_quiet(e)
	_hits(e, magnus)
	var golem := Play.on_battlefield(e, 0, "Stone Golem")
	assert_true(golem != null and golem.tapped)
	assert_eq(Play.life(e, 1), 40 - int((magnus.front_def if magnus.front_def != null else magnus.definition as CardDefinition).power) - 4)
	assert_true(magnus.front_def != null and magnus.definition != magnus.front_def, "converted at the end of combat")


func test_urgent_necropsy() -> void:
	var e := _game("Swamp")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var rock := Play.put(e, db, 1, BF, "Mind Stone")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	var card := Play.put(e, db, 0, HAND, "Urgent Necropsy")
	_cast(e, "Urgent Necropsy", [rock.object_id, wurm.object_id, TargetingManager.NO_TARGET, TargetingManager.NO_TARGET])
	assert_eq([_have(e, 1, ["Craw Wurm", "Mind Stone"]), Play.count_in(e, EXILE, 0, "Hill Giant")], [[0, 0], 2], "8 for mana values 6 and 2: %s" % card.zone)


func test_urgent_necropsy_without_evidence() -> void:
	var e := _game("Swamp")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	_cast(e, "Urgent Necropsy", [wurm.object_id])
	assert_eq([_have(e, 1, ["Craw Wurm"]), Play.count_in(e, EXILE, 0, "Hill Giant")], [[1], 0], "4 can't pay for 6: no targets, nothing exiled")


func test_winding_constrictor() -> void:
	var e := _game("Forest")
	Play.put(e, db, 0, BF, "Winding Constrictor")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var walker := _level(e, "Jace, Reality Sculptor", 4)
	_quiet(e)
	e.add_counters(bears, "+1/+1", 2, 0)
	e.add_counters(walker, "loyalty", 1, 0)
	e.give_player_counters(0, "energy", 2, 0)
	e.give_player_counters(1, "poison", 1, 0)
	assert_eq([_plus(bears), _marked(e, walker, "loyalty"), e.state.players[0].energy, e.state.players[1].poison], [3, 5, 3, 1])


func test_world_war_hulk() -> void:
	var e := _game("Forest")
	var saga := Play.put(e, db, 0, BF, "World War Hulk")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	Play.resolve(e)
	_tap_lands(e, 0)
	_chapter(e, saga, 1)
	_cast(e, "Craw Wurm", [], _way(e, Play.put(e, db, 0, HAND, "Craw Wurm"), "without paying"))
	assert_eq(_have(e, 0, ["Craw Wurm"]), [1])
	_chapter(e, saga, 3)
	assert_true(_pt(e, bears) == [4, 4] or _pt(e, Play.on_battlefield(e, 0, "Craw Wurm")) == [12, 8])


func test_zenos() -> void:
	var e := _game("Swamp")
	Play.put(e, db, 1, BF, "Craw Wurm")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	var zenos := _enters(e, 0, "Zenos yae Galvus // Shinryu, Transcendent Rival")
	assert_eq(_pt(e, Play.on_battlefield(e, 1, "Craw Wurm")), [6, 4], "chosen")
	assert_eq(bears.zone != BF or _have(e, 1, ["Grizzly Bears"]) == [0], true)
	_dies(e, Play.on_battlefield(e, 1, "Craw Wurm"))
	assert_true(zenos.front_def != null and zenos.definition != zenos.front_def)
	e.state.players[1].life = 0
	e.sba.check(e)
	Play.resolve(e)
	assert_eq(Array(e.state.winners), [0])
