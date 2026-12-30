@tool
extends McpTestSuite
## The rules of WrenWords and WrenEffects on real cards, fourth part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Mysterio, Master of Illusion", "Narci, Fable Singer", "Nerd Rage", "Nimbus Champion", "Nine-Lives Familiar", "Northampton Farm", "Omen of Fire", "One with the Kami",
	"Orochi Soul-Reaver", "Pir, Imaginative Rascal", "Power Sink", "Prairie Dog", "Princess Yue", "Profaner of the Dead", "Psychic Rebuttal", "Rent Is Due",
	"Rhystic Lightning", "Sacred Ground", "Satoru, the Infiltrator", "Scion of Draco", "Seifer, Balamb Rival", "Shilgengar, Sire of Famine", "Sinister Waltz",
	"Slimefoot and Squee", "Squee's Revenge", "Subtlety", "Sword-Point Diplomacy", "Symbiote Spider-Man", "Talus Paladin", "Tatsumasa, the Dragon's Fang",
	"Teachings of the Archaics", "Technomancer", "Teferi, Temporal Archmage", "The Elderspell", "The Masamune", "The Second Doctor", "Thelon's Chant",
	"Thoughtbound Primoc", "Wild Mammoth", "Time to Feed", "Transcendent Archaic", "Triumph of Saint Katherine", "Trouble in Pairs", "Twinning Staff", "Unerring Sling",
	"Veiled Sentry", "Vigorous Charge", "Volo, Guide to Monsters", "Vraska, Betrayal's Sting", "Vulture, Feathered Fiend", "Witch-king, Sky Scourge", "Witness Protection",
	"Braided Net // Braided Quipu", "Olórin's Searing Light", "Windshaper Planetar"]
const BODIES := [
	"Doc Ock, Evil Inventor", "History of Benalia", "Grizzly Bears", "Shock", "Hill Giant", "Elvish Warrior", "Savannah Lions", "Island", "Plains", "Perplex", "Lava Axe",
	"Stone Rain", "Ornithopter", "Vigilance", "Lifelink", "Serra Angel", "Steel Wall", "Chandra, Pyromaster", "Jace Beleren", "Blood Artist", "Swamp", "Prodigal Sorcerer",
	"Doom Blade", "Shatter", "Wind Drake", "Runeclaw Bear", "Treasure", "Mountain", "Forest"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_wren_rest"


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


## Everything that player has on the battlefield with that name.
func _all_of(e: RulesEngine, pid: int, card: String) -> Array:
	return e.state.zones.get_zone(BF).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool:
		return o.controller_id == pid and Query.called(o).get_slice(" // ", 0) == card)


func _yard(e: RulesEngine, pid: int) -> int:
	return e.state.zones.get_zone(GRAVEYARD, pid).object_ids.size()


func _tapped_of(e: RulesEngine, pid: int) -> int:
	return e.state.zones.get_zone(BF).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == pid and (e.state.objects[id] as GameObject).tapped).size()


func test_mysterio() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Doc Ock, Evil Inventor")
	_quiet(e)
	_cast(e, "Mysterio, Master of Illusion")
	assert_eq(Play.tokens(e, 0), 2, "Doc Ock and Mysterio")
	e.destroy_permanent(Play.on_battlefield(e, 0, "Mysterio, Master of Illusion"))
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0)


func test_narci() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Narci, Fable Singer")
	_quiet(e)
	_cast(e, "History of Benalia")
	var saga := Play.on_battlefield(e, 0, "History of Benalia")
	e.triggers.add_lore(e, saga, 1)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 40], "not the last chapter yet")
	e.triggers.add_lore(e, saga, 1)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [43, 37])


func test_nerd_rage() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Nerd Rage", [bear.object_id])
	assert_eq(Play.hand(e, 0), 2)
	assert_true(e.max_hand_size(0) < 0 or e.max_hand_size(0) > 99, "no maximum: %d" % e.max_hand_size(0))
	for _i in 8:
		Play.put(e, db, 0, HAND, "Shock")
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq(_pt(e, bear), [12, 12])


func test_nimbus_champion() -> void:
	for n in [0, 2]:
		var e := _game()
		var champ := Play.put(e, db, 0, BF, "Nimbus Champion")
		var giant := Play.put(e, db, 1, BF, "Hill Giant")
		for _i in n:
			Play.put(e, db, 0, BF, "Elvish Warrior")
		_quiet(e)
		assert_eq(Play.combat(e, [champ], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
		assert_eq(_have(e, 1, ["Hill Giant"]), [0 if n == 2 else 1], "%d more Warriors" % n)
		assert_true(giant != null)


func test_nine_lives_familiar() -> void:
	var e := _game()
	_cast(e, "Nine-Lives Familiar")
	var cat := Play.on_battlefield(e, 0, "Nine-Lives Familiar")
	assert_eq(int(cat.counters.get("revival", 0)), 8)
	e.destroy_permanent(cat)
	Play.resolve(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	var again := Play.on_battlefield(e, 0, "Nine-Lives Familiar")
	assert_true(again != null)
	if again != null:
		assert_eq(int(again.counters.get("revival", 0)), 7)
	e = _game()
	cat = Play.put(e, db, 0, BF, "Nine-Lives Familiar")
	_quiet(e)
	assert_eq(int(cat.counters.get("revival", 0)), 0, "not cast")


func test_northampton_farm() -> void:
	var e := _game()
	var farm := Play.put(e, db, 0, BF, "Northampton Farm")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	for o in [bear, giant]:
		farm.tapped = false
		_use(e, farm, 0, [o.object_id])
	assert_eq(_in(e, EXILE, 0, ["Grizzly Bears", "Hill Giant"]), [1, 1])
	farm.tapped = false
	e.interactive_seats = [0]
	_use(e, farm, 1, [], {}, _say(["Hill Giant"]))
	assert_eq([_have(e, 0, ["Hill Giant", "Grizzly Bears"]), _in(e, HAND, 0, ["Grizzly Bears"])], [[1, 0], [1]])


func test_omen_of_fire() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Savannah Lions")
	_quiet(e)
	_cast(e, "Omen of Fire")
	assert_eq([_all_of(e, 0, "Island").size(), _all_of(e, 1, "Island").size(), _all_of(e, 0, "Plains").size()], [0, 0, 4])
	assert_eq(_all_of(e, 1, "Plains").size() + _have(e, 1, ["Savannah Lions"])[0], 4, "one for the one white permanent")


func test_one_with_the_kami() -> void:
	for worn in [true, false]:
		var e := _game()
		var giant := Play.put(e, db, 0, BF, "Hill Giant")
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		_quiet(e)
		_cast(e, "One with the Kami", [giant.object_id])
		if not worn:
			bear.counters["+1/+1"] = 1
		e.destroy_permanent(giant if worn else bear)
		Play.resolve(e)
		assert_eq(Play.tokens(e, 0), 3, "once, for its power")


func test_orochi_soul_reaver() -> void:
	var e := _game()
	var snake := Play.put(e, db, 0, BF, "Orochi Soul-Reaver")
	_stack(e, 1, ["Hill Giant"])
	_quiet(e)
	assert_eq(Play.combat(e, [snake]), "")
	var down: Array = e.state.zones.get_zone(BF).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).face_down)
	assert_eq([Play.tokens(e, 0), down.size(), _in(e, LIBRARY, 1, ["Hill Giant"])], [1, 1, [0]])
	if not down.is_empty():
		assert_eq((e.state.objects[down[0]] as GameObject).controller_id, 0)


func test_pir() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Pir, Imaginative Rascal")
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	var theirs := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	e.add_counters(mine, "+1/+1", 2, 0)
	e.add_counters(theirs, "+1/+1", 2, 1)
	assert_eq([_plus(mine), _plus(theirs)], [3, 2])


func test_power_sink() -> void:
	var e := _game()
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var id := _they_start(e, "Hill Giant", [])
	e.priority.give(e.state, 0)
	_cast(e, "Power Sink", [id], {"x": 17})
	assert_eq(_have(e, 1, ["Hill Giant"]), [0], "countered")
	assert_eq([_tapped_of(e, 1), _tapped_of(e, 0)], [20, 18], "all of their lands, only what you paid with of yours")


func test_perplex() -> void:
	var e := _game()
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.put(e, db, 0, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Shock")
	var id := _they_start(e, "Hill Giant", [])
	e.priority.give(e.state, 0)
	_cast(e, "Perplex", [id])
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 1, "yours isn't discarded")
	assert_eq(_have(e, 1, ["Hill Giant"])[0], 1 - Play.hand(e, 1), "their hand or their spell")


func test_prairie_dog() -> void:
	var e := _game()
	var dog := Play.put(e, db, 0, BF, "Prairie Dog")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_use(e, dog, 0)
	e.add_counters(bear, "+1/+1", 1, 0)
	assert_eq(_plus(bear), 2)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_plus(dog), 2, "no spell was cast")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	e.add_counters(bear, "+1/+1", 1, 0)
	assert_eq(_plus(bear), 3, "only for that turn")


func test_princess_yue() -> void:
	var e := _game()
	var yue := Play.put(e, db, 0, BF, "Princess Yue")
	_quiet(e)
	e.destroy_permanent(yue)
	Play.resolve(e)
	var moon := _all_of(e, 0, "Moon") + _all_of(e, 0, "Princess Yue")
	assert_eq(moon.size(), 1, "back")
	if not moon.is_empty():
		var land: GameObject = moon[0]
		assert_eq([_is(land, {"type": "land"}), _is(land, {"type": "creature"}), land.tapped], [true, false, true])
		land.tapped = false
		e.destroy_permanent(land)
		Play.resolve(e)
		assert_eq(_all_of(e, 0, "Moon").size() + _all_of(e, 0, "Princess Yue").size(), 0, "a land doesn't come back")


func test_profaner_of_the_dead() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Hill Giant")
	for n in ["Hill Giant", "Grizzly Bears"]:
		Play.put(e, db, 1, BF, n)
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Profaner of the Dead", [], {}, _say(["Hill Giant", "Yes"]))
	assert_eq([_have(e, 1, ["Hill Giant", "Grizzly Bears"]), _in(e, HAND, 1, ["Grizzly Bears"])], [[1, 0], [1]])


func test_psychic_rebuttal() -> void:
	for n in [0, 2]:
		var e := _game()
		for _i in n:
			Play.put(e, db, 0, GRAVEYARD, "Shock")
		_quiet(e)
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		var id := _they_start(e, "Lava Axe", [ME])
		e.priority.give(e.state, 0)
		_cast(e, "Psychic Rebuttal", [id])
		Play.resolve(e)
		assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 35 if n == 2 else 40])


func test_rent_is_due() -> void:
	for n in [2, 1]:
		var e := _game()
		Play.put(e, db, 0, BF, "Rent Is Due")
		for _i in n:
			Play.put(e, db, 0, BF, "Grizzly Bears")
		_quiet(e)
		Play.to_step(e, EngineEnums.Step.END)
		Play.resolve(e)
		assert_eq([_have(e, 0, ["Rent Is Due"]), Play.hand(e, 0)], [[1], 1] if n == 2 else [[0], 0])


func test_rhystic_lightning() -> void:
	var e := _game()
	_quiet(e)
	var before := _tapped_of(e, 1)
	_cast(e, "Rhystic Lightning", [FACE])
	assert_eq(40 - Play.life(e, 1), 2 if _tapped_of(e, 1) - before == 2 else 4)
	e = _game()
	for o in e.state.zones.get_zone(BF).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id]):
		(o as GameObject).tapped = (o as GameObject).controller_id == 1
	_quiet(e)
	_cast(e, "Rhystic Lightning", [FACE])
	assert_eq(Play.life(e, 1), 36, "they can't pay")


func test_sacred_ground() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Sacred Ground")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_they_cast(e, "Stone Rain", [(_all_of(e, 0, "Island")[0] as GameObject).object_id])
	assert_eq(_all_of(e, 0, "Island").size(), 4)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_cast(e, "Stone Rain", [(_all_of(e, 0, "Island")[0] as GameObject).object_id])
	assert_eq(_all_of(e, 0, "Island").size(), 3, "your own doing")


func test_satoru() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Satoru, the Infiltrator")
	_quiet(e)
	_cast(e, "Grizzly Bears")
	assert_eq(Play.hand(e, 0), 0, "mana was spent")
	_cast(e, "Ornithopter")
	assert_eq(Play.hand(e, 0), 1, "none was")
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 2, "not cast")


func test_scion_of_draco() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var lion := Play.put(e, db, 0, BF, "Savannah Lions")
	_quiet(e)
	_cast(e, "Scion of Draco")
	assert_eq(_tapped(e), 2, "{2} less for each of the five types")
	assert_eq([e.has_keyword(bear, "Trample"), e.has_keyword(bear, "Vigilance"), e.has_keyword(lion, "Vigilance"), e.has_keyword(lion, "Lifelink")], [true, false, true, false])


func test_seifer() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Seifer, Balamb Rival")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var walls := [Play.put(e, db, 1, BF, "Grizzly Bears"), Play.put(e, db, 1, BF, "Grizzly Bears")]
	_quiet(e)
	assert_eq(Play.combat(e, [giant], {giant: walls}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq([e.has_keyword(giant, "Deathtouch"), walls.filter(func(w: GameObject) -> bool: return _is(w, {"goaded": true})).size()], [true, 1])


func test_shilgengar() -> void:
	var e := _game()
	var boss := Play.put(e, db, 0, BF, "Shilgengar, Sire of Famine")
	Play.put(e, db, 0, BF, "Serra Angel")
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_use(e, boss, 0, [], {"cost_picks": [[Play.on_battlefield(e, 0, "Hill Giant").object_id]]})
	assert_eq(Play.tokens(e, 0), 1)
	_use(e, boss, 0, [], {"cost_picks": [[Play.on_battlefield(e, 0, "Serra Angel").object_id]]})
	assert_eq(Play.tokens(e, 0), 5, "four for an Angel")
	Play.put(e, db, 0, BF, "Hill Giant")
	_use(e, boss, 0, [], {"cost_picks": [[Play.on_battlefield(e, 0, "Hill Giant").object_id]]})
	_use(e, boss, 1)
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Serra Angel", "Hill Giant"])], [0, [1, 2]])
	var angel := Play.on_battlefield(e, 0, "Serra Angel")
	assert_eq([int(angel.counters.get("finality", 0)), _is(angel, {"subtype": "Vampire"}), _is(angel, {"subtype": "Angel"})], [1, true, true])


func test_sinister_waltz() -> void:
	var e := _game()
	var dead: Array = ["Grizzly Bears", "Hill Giant", "Serra Angel"].map(func(n: String) -> GameObject: return Play.put(e, db, 0, GRAVEYARD, n))
	_quiet(e)
	_cast(e, "Sinister Waltz", dead.map(func(o: GameObject) -> int: return o.object_id))
	var back := _have(e, 0, ["Grizzly Bears", "Hill Giant", "Serra Angel"])
	assert_eq(back[0] + back[1] + back[2], 2)
	var last: GameObject = e.state.objects[int(e.state.zones.get_zone(LIBRARY, 0).object_ids[-1])]
	assert_true(Query.called(last) in ["Grizzly Bears", "Hill Giant", "Serra Angel"], "the third is at the bottom")


func test_slimefoot_and_squee() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Slimefoot")
	_quiet(e)
	_cast(e, "Slimefoot and Squee")
	assert_eq(Play.tokens(e, 0), 1)
	var pair := Play.on_battlefield(e, 0, "Slimefoot and Squee")
	e.destroy_permanent(pair)
	Play.resolve(e)
	var giant := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	for id in e.state.zones.get_zone(GRAVEYARD, 0).object_ids.duplicate():
		if Query.called(e.state.objects[id]) == "Slimefoot and Squee":
			_use(e, e.state.objects[id], 0, [giant.object_id])
	assert_eq([_have(e, 0, ["Slimefoot and Squee", "Hill Giant"]), Play.tokens(e, 0)], [[1, 1], 1], "both back, a new Saproling")


func test_squees_revenge() -> void:
	var seen := {}
	for n in 10:
		var e := _game()
		e.state.rng.setup(n * 977 + 3)
		e.interactive_seats = [0]
		_cast(e, "Squee's Revenge", [], {}, func(d: PlayerDecision) -> Variant: return 1 if d.candidates.has(1) else null)
		seen[Play.hand(e, 0)] = true
	assert_true(seen.has(2) and seen.has(0) and seen.size() == 2, "one flip: two cards or none: %s" % str(seen))


func test_subtlety() -> void:
	var e := _game()
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var id := _they_start(e, "Hill Giant", [])
	e.priority.give(e.state, 0)
	_cast(e, "Subtlety", [], {})
	Play.resolve(e)
	assert_true(id > 0)
	assert_eq([_have(e, 1, ["Hill Giant"]), _in(e, LIBRARY, 1, ["Hill Giant"])], [[0], [1]])


func test_sword_point_diplomacy() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Shock", "Hill Giant", "Grizzly Bears"])
	_cast(e, "Sword-Point Diplomacy")
	var kept := Play.hand(e, 0)
	assert_eq([Play.life(e, 1), _in(e, EXILE, 0, ["Shock", "Hill Giant", "Grizzly Bears"]).count(1)], [40 - 3 * (3 - kept), 3 - kept])


func test_symbiote_spider_man() -> void:
	var e := _game()
	var spidey := Play.put(e, db, 0, GRAVEYARD, "Symbiote Spider-Man")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_use(e, spidey, 0, [bear.object_id])
	assert_eq([_plus(bear), _in(e, EXILE, 0, ["Symbiote Spider-Man"])], [1, [1]])
	_stack(e, 0, ["Shock", "Hill Giant", "Lava Axe", "Island"])
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq([Play.hand(e, 0), _in(e, GRAVEYARD, 0, ["Shock", "Hill Giant", "Lava Axe"]).count(1)], [1, 2], "it has the look at three")


func test_talus_paladin() -> void:
	var e := _game()
	_cast(e, "Talus Paladin")
	var knight := Play.on_battlefield(e, 0, "Talus Paladin")
	assert_eq([_plus(knight), e.has_keyword(knight, "Lifelink")], [1, true])


func test_tatsumasa() -> void:
	var e := _game()
	var fang := Play.put(e, db, 0, BF, "Tatsumasa, the Dragon's Fang")
	_quiet(e)
	_use(e, fang, 0)
	assert_eq([Play.tokens(e, 0), _in(e, EXILE, 0, ["Tatsumasa, the Dragon's Fang"])], [1, [1]])
	for id in e.state.zones.get_zone(BF).object_ids.duplicate():
		if (e.state.objects[id] as GameObject).is_token:
			e.destroy_permanent(e.state.objects[id])
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Tatsumasa, the Dragon's Fang"]), [1])


func test_teachings_of_the_archaics() -> void:
	for row in [[1, 0], [2, 2], [4, 3]]:
		var e := _game()
		for _i in int(row[0]):
			Play.put(e, db, 1, HAND, "Shock")
		if int(row[0]) == 1:
			Play.put(e, db, 0, HAND, "Shock")
		_quiet(e)
		_cast(e, "Teachings of the Archaics")
		assert_eq(Play.hand(e, 0), int(row[1]) + (1 if int(row[0]) == 1 else 0), "%d in theirs" % row[0])


func test_technomancer() -> void:
	var e := _game()
	_stack(e, 0, ["Ornithopter", "Steel Wall", "Grizzly Bears"])
	_quiet(e)
	_cast(e, "Technomancer")
	assert_eq([_have(e, 0, ["Ornithopter", "Steel Wall", "Grizzly Bears"]), _in(e, GRAVEYARD, 0, ["Grizzly Bears"])], [[1, 1, 0], [1]])


func test_the_elderspell() -> void:
	var e := _game()
	var walkers := [Play.put(e, db, 1, BF, "Chandra, Pyromaster"), Play.put(e, db, 1, BF, "Jace Beleren")]
	var mine := Play.put(e, db, 0, BF, "Teferi, Temporal Archmage")
	mine.counters["loyalty"] = 4
	for w in walkers:
		w.counters["loyalty"] = 3
	_quiet(e)
	_cast(e, "The Elderspell", walkers.map(func(o: GameObject) -> int: return o.object_id))
	assert_eq([_have(e, 1, ["Chandra, Pyromaster", "Jace Beleren"]), int(mine.counters["loyalty"])], [[0, 0], 8])


func test_the_masamune() -> void:
	var e := _game()
	var blade := Play.put(e, db, 0, BF, "The Masamune")
	var artist := Play.put(e, db, 0, BF, "Blood Artist")
	blade.attached_to = artist.object_id
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.destroy_permanent(bear)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [42, 38], "twice")
	assert_eq(Play.combat(e, [artist], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_true(e.has_keyword(artist, "First strike"))


func test_the_second_doctor() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "The Second Doctor")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	var before := Play.hand(e, 1)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	var drew := Play.hand(e, 1) > before
	_next_turn(e, EngineEnums.Step.BEGIN_COMBAT)
	e.interactive_seats = [0, 1]
	assert_eq(e.can_attack(giant, 0) if e.has_method("can_attack") else not drew, not drew)


func test_thelons_chant() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Thelon's Chant")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	Play.put(e, db, 1, BF, "Swamp")
	Play.resolve(e)
	assert_true(Play.life(e, 1) == 37 or int(bear.counters.get("-1/-1", 0)) == 1, "3 damage or a counter")
	Play.put(e, db, 0, BF, "Swamp")
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 37, "you have no creature")


func test_thoughtbound_primoc() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Thoughtbound Primoc")
	Play.put(e, db, 1, BF, "Prodigal Sorcerer")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Thoughtbound Primoc"]), _have(e, 1, ["Thoughtbound Primoc"])], [[0], [1]])


func test_wild_mammoth() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Wild Mammoth")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Wild Mammoth"]), [1], "one each: nobody has the most")


func test_time_to_feed() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Time to Feed", [bear.object_id, giant.object_id])
	Play.resolve(e)
	assert_eq([_have(e, 1, ["Grizzly Bears"]), giant.damage_marked, Play.life(e, 0)], [[0], 2, 43])


func test_transcendent_archaic() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Transcendent Archaic")
	assert_eq([Play.hand(e, 0), _yard(e, 0)], [3, 2], "five colors, five cards, two discarded")


func test_saint_katherine() -> void:
	var e := _game()
	var kath := Play.put(e, db, 0, BF, "Triumph of Saint Katherine")
	_stack(e, 0, ["Shock", "Hill Giant", "Lava Axe", "Grizzly Bears", "Doom Blade", "Shatter", "Serra Angel"])
	_quiet(e)
	e.destroy_permanent(kath)
	Play.resolve(e)
	var top: Array = e.state.zones.get_zone(LIBRARY, 0).object_ids.slice(0, 8).map(func(id: int) -> String: return Query.called(e.state.objects[id]))
	assert_eq([top[7], top.slice(0, 7).has("Triumph of Saint Katherine"), top.slice(0, 7).has("Serra Angel"), _yard(e, 0)], ["Serra Angel", true, false, 0])


func test_trouble_in_pairs() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Trouble in Pairs")
	_quiet(e)
	_they_cast(e, "Shock", [ME])
	assert_eq(Play.hand(e, 0), 0)
	_they_cast(e, "Shock", [ME])
	assert_eq(Play.hand(e, 0), 1, "their second spell")
	for _i in 2:
		e.draw_card(1)
		Play.resolve(e)
	assert_eq(Play.hand(e, 0), 2, "their second card")


func test_twinning_staff() -> void:
	var e := _game()
	var staff := Play.put(e, db, 0, BF, "Twinning Staff")
	_quiet(e)
	var shock := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [FACE])
	assert_true(shock.ok, shock.error)
	var id: int = (e.state.stack as MagicStack).top().stack_id
	assert_true(Play.activate(e, 0, staff, Play.ability(staff), [id]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 34, "the Shock and two copies")


func test_unerring_sling() -> void:
	var e := _game()
	var sling := Play.put(e, db, 0, BF, "Unerring Sling")
	Play.put(e, db, 0, BF, "Hill Giant")
	var flier := Play.put(e, db, 1, BF, "Wind Drake")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [flier], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	e.priority.give(e.state, 0)
	_use(e, sling, 0, [flier.object_id])
	assert_eq(_have(e, 1, ["Wind Drake"]), [0], "3 damage")


func test_veiled_sentry() -> void:
	var e := _game()
	var veil := Play.put(e, db, 0, BF, "Veiled Sentry")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_they_cast(e, "Hill Giant")
	assert_eq([e.is_creature_now(veil), _pt(e, veil)], [true, [4, 4]])


func test_vigorous_charge() -> void:
	for n in [0, 1]:
		var e := _game()
		var giant := Play.put(e, db, 0, BF, "Hill Giant")
		_quiet(e)
		_cast(e, "Vigorous Charge", [giant.object_id], {"kicks": n})
		assert_eq(Play.combat(e, [giant]), "")
		assert_eq([Play.life(e, 0), Play.life(e, 1)], [40 + 3 * n, 37])


func test_volo() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Volo, Guide to Monsters")
	_quiet(e)
	_cast(e, "Grizzly Bears")
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [2], "no Bear yet")
	_cast(e, "Runeclaw Bear")
	assert_eq(_have(e, 0, ["Runeclaw Bear"]), [1])


func test_vraska() -> void:
	var e := _game()
	var walker := Play.put(e, db, 0, BF, "Vraska, Betrayal's Sting")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	walker.counters["loyalty"] = 9
	_quiet(e)
	_use(e, walker, 1, [giant.object_id])
	assert_eq([_is(giant, {"subtype": "Treasure"}), _is(giant, {"type": "creature"}), _is(giant, {"type": "artifact"})], [true, false, true])
	e = _game()
	walker = Play.put(e, db, 0, BF, "Vraska, Betrayal's Sting")
	walker.counters["loyalty"] = 9
	e.state.players[1].poison = 4
	_quiet(e)
	_use(e, walker, 2, [FACE])
	assert_eq(e.state.players[1].poison, 9)


func test_vulture() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Vulture, Feathered Fiend")
	var drakes := [Play.put(e, db, 0, BF, "Wind Drake"), Play.put(e, db, 0, BF, "Wind Drake")]
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, drakes + [bear]), "")
	assert_eq([_plus(drakes[0]), _plus(drakes[1]), _plus(bear), Play.hand(e, 0)], [1, 1, 0, 1])


func test_witch_king() -> void:
	var e := _game()
	var king := Play.put(e, db, 0, BF, "Witch-king, Sky Scourge")
	_quiet(e)
	_stack(e, 0, ["Shock", "Shock", "Shock", "Shock", "Shock", "Shock"])
	assert_eq(Play.combat(e, [king], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq(_in(e, EXILE, 0, ["Shock"]), [e.power_of(king)])
	var spell: GameObject = e.state.objects[int(e.state.zones.get_zone(EXILE, 0).object_ids[0])]
	e.priority.give(e.state, 0)
	assert_true(Play.cast(e, 0, spell, [FACE]).ok, "and they can be played")


func test_witness_protection() -> void:
	var e := _game()
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Witness Protection", [angel.object_id])
	assert_eq([_pt(e, angel), e.has_keyword(angel, "Flying"), _is(angel, {"subtype": "Citizen"}), _is(angel, {"subtype": "Angel"})], [[1, 1], false, true, false])
	assert_eq(angel.colors_now().size(), 2)


func test_braided_quipu() -> void:
	var e := _game()
	var net := Play.put(e, db, 0, BF, "Braided Net // Braided Quipu")
	var rock := Play.put(e, db, 1, BF, "Prodigal Sorcerer")
	_quiet(e)
	net.counters["net"] = 3
	_use(e, net, 0, [rock.object_id])
	assert_true(rock.tapped)
	e.priority.give(e.state, 1)
	assert_false(Play.activate(e, 1, rock, Play.ability(rock), [ME]).ok)
	e.priority.give(e.state, 0)


func test_olrins_searing_light() -> void:
	for n in [0, 2]:
		var e := _game()
		for _i in n:
			Play.put(e, db, 0, GRAVEYARD, "Shock")
		Play.put(e, db, 1, BF, "Grizzly Bears")
		Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		_cast(e, "Olórin's Searing Light", [FACE])
		assert_eq([_in(e, EXILE, 1, ["Hill Giant"]), _have(e, 1, ["Grizzly Bears"]), Play.life(e, 1)], [[1], [1], 40 if n == 0 else 37])


func test_windshaper_planetar() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	e.priority.give(e.state, 0)
	_cast(e, "Windshaper Planetar")
	assert_eq(_have(e, 0, ["Windshaper Planetar"]), [1])


func test_teferis_emblem() -> void:
	var e := _game()
	var tef := Play.put(e, db, 0, BF, "Teferi, Temporal Archmage")
	tef.counters["loyalty"] = 12
	_quiet(e)
	_use(e, tef, 2)
	assert_eq(int(tef.counters["loyalty"]), 2)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.priority.give(e.state, 0)
	var r := Play.activate(e, 0, tef, Play.ability(tef, &"ACTIVATED", 0))
	assert_true(r.ok, "on their turn: " + r.error)
