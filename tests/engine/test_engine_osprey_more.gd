@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, second part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Gonti, Night Minister", "Haphazard Bombardment", "Quicksilver Fountain", "Tombstone Stairwell", "Arcane Artisan", "Hot Pursuit", "Sothera, the Supervoid",
	"Ultima, Origin of Oblivion", "Forsaken Monument", "Etrata, Deadly Fugitive", "The Creation of Avacyn", "The Day of the Doctor", "Tetravus",
	"Taii Wakeen, Perfect Shot", "Arvinox, the Mind Flail", "A Killer Among Us", "All Hallow's Eve", "Magnetic Web", "Booby Trap", "Call to Arms", "Deification",
	"Unbound Flourishing", "Comet, Stellar Pup", "Valki, God of Lies // Tibalt, Cosmic Impostor", "Ral, Monsoon Mage // Ral, Leyline Prodigy",
	"Terra, Magical Adept // Esper Terra", "Unstable Glyphbridge // Sandswirl Wanderglyph", "Experimental Lab // Staff Room", "Vincent's Limit Break",
	"Volo, Itinerant Scholar"]
const BODIES := [
	"Swamp", "Azula, Ruthless Firebender", "Hill Giant", "Grizzly Bears", "Memnite", "Serra Angel", "Pacifism", "Island", "Craw Wurm", "Shock", "Forest", "Wastes",
	"Juggernaut", "Plains", "Isamaru, Hound of Konda", "The Tenth Doctor", "Mountain", "Elvish Mystic", "Merfolk", "Air Elemental", "Lightning Bolt", "Savannah Lions",
	"Raging Goblin", "Chandra, Pyromaster", "Chandra", "Hangarback Walker", "Blaze", "History of Benalia"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_osprey_more"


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


func _free_of(e: RulesEngine, pid: int, o: GameObject) -> bool:
	return AbilityExecutor.PlayEffects.allowed(e, pid, o).is_empty()


func test_gonti() -> void:
	var e := _game("Swamp")
	_ready(e, 0, "Gonti, Night Minister")
	var giant := _ready(e, 0, "Hill Giant")
	_stack(e, 1, ["Grizzly Bears"])
	_tap_lands(e, 0)
	_quiet(e)
	_hits(e, giant)
	var bears: GameObject = _exiled(e, 1)[0]
	assert_eq([bears.face_down, _free_of(e, 0, bears), _free_of(e, 1, bears)], [true, false, true], "you may play it, they may not")
	Play.lands(e, db, 0, "Swamp", 2)
	var r := Play.cast(e, 0, bears)
	assert_true(r.ok and int(e.state.mode) == 0, "Swamps pay for a green card: " + r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), Play.tokens(e, 0)], [[1], 1], "theirs, so a Treasure")
	_cast(e, "Memnite")
	assert_eq(Play.tokens(e, 0), 1, "your own spell makes none")


func test_gonti_for_the_opponent_too() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Gonti, Night Minister")
	var giant := _ready(e, 1, "Hill Giant")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	assert_eq([Play.life(e, 0), _exiled(e, 0).size()], [37, 0], "you aren't an opponent of yours")


func test_haphazard_bombardment() -> void:
	var e := _game()
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	Play.put(e, db, 1, BF, "Pacifism")
	_enters(e, 0, "Haphazard Bombardment")
	var aimed := _all_on(e, 1).filter(func(o: GameObject) -> bool: return _marked(e, o, "aim") > 0)
	assert_eq([aimed.size(), aimed.has(angel), _all_on(e, 0).any(func(o: GameObject) -> bool: return _marked(e, o, "aim") > 0)], [4, true, false])
	Play.to_step(e, EngineEnums.Step.END)
	assert_eq(aimed.filter(func(o: GameObject) -> bool: return o.zone == BF and e.state.objects.get(o.object_id) == o).size(), 3, "one of the four went")
	for o in _all_on(e, 1):
		o.counters.erase("aim")
	var left := _all_on(e, 1)
	left[0].counters["aim"] = 1
	var many := left.size()
	_my_turn(e, EngineEnums.Step.END)
	assert_eq(_all_on(e, 1).size(), many, "with only one of them marked nothing happens")


func test_quicksilver_fountain() -> void:
	var e := _game()
	_enters(e, 0, "Quicksilver Fountain")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	var wet := _all_on(e, 1).filter(func(o: GameObject) -> bool: return _marked(e, o, "flood") > 0)
	assert_eq([wet.size(), _all_on(e, 0).filter(func(o: GameObject) -> bool: return _marked(e, o, "flood") > 0).size()], [1, 0])
	var one: GameObject = wet[0]
	assert_eq([_is(one, {"subtype": "Island"}), (one.definition as CardDefinition).name == "Island"], [true, false])
	Play.to_step(e, EngineEnums.Step.END)
	assert_eq(_marked(e, one, "flood"), 1, "other lands aren't Islands")
	for pid in [0, 1]:
		for o in _all_on(e, pid):
			if e._is_land(o) and not _is(o, {"subtype": "Island"}):
				e.state.zones.move(o.object_id, GRAVEYARD, pid)
	_next_turn(e, EngineEnums.Step.END)
	assert_eq([_marked(e, one, "flood"), _is(one, {"subtype": "Island"})], [0, false], "all of them were Islands")


func test_tombstone_stairwell() -> void:
	var e := _game()
	for c in ["Hill Giant", "Craw Wurm", "Shock"]:
		Play.put(e, db, 0, GRAVEYARD, c)
	Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	var stairs := _enters(e, 0, "Tombstone Stairwell")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [2, 1])
	var one := _named_token(e, 0, "Tombspawn")
	assert_eq([_pt(e, one), e.has_keyword(one, "Haste"), _is(one, {"subtype": "Zombie", "color": "B"})], [[2, 2], true, true])
	Play.to_step(e, EngineEnums.Step.END)
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1), stairs.zone], [0, 0, BF])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.tokens(e, 0) + Play.tokens(e, 1), 3)
	_dies(e, Play.on_battlefield(e, 0, "Tombstone Stairwell"))
	assert_eq(Play.tokens(e, 0) + Play.tokens(e, 1), 0, "they go with it")


func test_arcane_artisan() -> void:
	var e := _game("Island")
	var artisan := _ready(e, 0, "Arcane Artisan")
	Play.put(e, db, 0, HAND, "Craw Wurm")
	_quiet(e)
	e.interactive_seats = [0]
	_use(e, artisan, 0, [ME], {}, _say(["Craw Wurm"]))
	e.interactive_seats = []
	var copy := _named_token(e, 0, "Craw Wurm")
	assert_eq([Play.count_in(e, EXILE, 0, "Craw Wurm"), _pt(e, copy), Play.hand(e, 0)], [1, [6, 4], 1])
	_dies(e, artisan)
	assert_eq(Play.tokens(e, 0), 1, "not yet")
	Play.to_step(e, EngineEnums.Step.END)
	assert_eq(Play.tokens(e, 0), 0)


func test_arcane_artisan_no_creature() -> void:
	var e := _game("Island")
	var artisan := _ready(e, 0, "Arcane Artisan")
	Play.put(e, db, 1, HAND, "Shock")
	_quiet(e)
	e.interactive_seats = [1]
	_use(e, artisan, 0, [FACE], {}, _say(["Shock"]))
	e.interactive_seats = []
	assert_eq([Play.count_in(e, EXILE, 1, "Shock"), Play.tokens(e, 0), Play.tokens(e, 1)], [1, 0, 0])


func test_hot_pursuit() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	bears.tapped = true
	e.interactive_seats = [0]
	var chase := _enters(e, 0, "Hot Pursuit", _say(["Hill Giant"]))
	e.interactive_seats = []
	assert_eq([giant.suspected, KeywordRules.is_goaded(e.state, giant), KeywordRules.is_goaded(e.state, bears)], [true, true, false])
	assert_false(e.layers.condition_met(e.state, chase, {"players_out": 2}))
	_quiet(e)
	e.put_synthetic(chase, 0, Play.ability(chase, &"TRIGGERED", 1).effects, {}, chase.object_id)
	Play.resolve(e)
	assert_eq([giant.controller_id, e.has_keyword(giant, "Haste"), bears.controller_id, bears.tapped], [0, true, 1, true])
	_dies(e, chase)
	assert_eq([giant.suspected, KeywordRules.is_goaded(e.state, giant)], [true, false], "goaded only while it's there")


func test_sothera() -> void:
	var e := _game("Swamp")
	var hole := _enters(e, 0, "Sothera, the Supervoid")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	_dies(e, bears)
	assert_eq([_have(e, 1, ["Craw Wurm"]), Play.count_in(e, EXILE, 1, "Craw Wurm")], [[0], 1])
	Play.to_step(e, EngineEnums.Step.END)
	var wurm := Play.on_battlefield(e, 0, "Craw Wurm")
	assert_eq([hole.object_id == 0 or Play.count_in(e, GRAVEYARD, 0, "Sothera, the Supervoid") == 1, wurm != null and _plus(wurm) == 2], [true, true])


func test_sothera_waits() -> void:
	var e := _game("Swamp")
	_enters(e, 0, "Sothera, the Supervoid")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Craw Wurm")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	assert_eq(_have(e, 0, ["Sothera, the Supervoid"]), [1], "everyone has a creature")


func test_ultima() -> void:
	var e := _game("Swamp")
	var ultima := _ready(e, 0, "Ultima, Origin of Oblivion")
	_tap_lands(e, 0)
	var wood := Play.put(e, db, 0, BF, "Forest")
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [ultima], {}, EngineEnums.Step.POSTCOMBAT_MAIN, func(d: PlayerDecision) -> Variant: return wood.object_id if d.candidates.has(wood.object_id) else null), "")
	e.interactive_seats = []
	assert_eq([_marked(e, wood, "blight"), _is(wood, {"subtype": "Forest"}), _is(wood, {"type": "land"})], [1, false, true])
	var makes := e.layers.abilities_for(e.state, wood).filter(func(a: Ability) -> bool: return IrLoader.is_mana_ability(a))
	assert_eq(makes.size(), 1)
	var tap := GameAction.new()
	tap.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	tap.player_id = 0
	tap.object_id = wood.object_id
	tap.ability_id = (makes[0] as Ability).ability_id
	e.priority.give(e.state, 0)
	assert_true(e.submit(tap).ok, "taps for mana")
	Play.resolve(e)
	assert_eq(_pool(e), [0, 0, 0, 0, 0, 2], "one and an additional one")
	wood.counters.erase("blight")
	e.layers.settle_watches(e.state)
	e.sba.check(e)
	assert_true(_is(wood, {"subtype": "Forest"}), "a Forest again")


func test_ultima_only_colorless() -> void:
	var e := _game("Swamp")
	_ready(e, 0, "Ultima, Origin of Oblivion")
	_tap_lands(e, 0)
	var wood := Play.put(e, db, 0, BF, "Forest")
	var waste := Play.put(e, db, 0, BF, "Wastes")
	_quiet(e)
	_tap_for(e, wood)
	_tap_for(e, waste)
	assert_eq(_pool(e), [0, 0, 0, 0, 1, 2])


func test_forsaken_monument() -> void:
	var e := _game("Swamp")
	Play.put(e, db, 0, BF, "Forsaken Monument")
	_tap_lands(e, 0)
	var waste := Play.put(e, db, 0, BF, "Wastes")
	var walker := Play.put(e, db, 0, BF, "Memnite")
	_quiet(e)
	assert_eq(_pt(e, walker), [3, 3])
	_cast(e, "Memnite")
	assert_eq(Play.life(e, 0), 42, "colorless")
	var myr := Play.put(e, db, 0, HAND, "Juggernaut")
	Play.lands(e, db, 0, "Wastes", 1)
	_quiet(e)
	assert_true(e.kw.affordable_options(0, myr).size() > 0, "two Wastes pay for four")
	_tap_for(e, waste)
	assert_eq(_pool(e), [0, 0, 0, 0, 0, 2])


func test_etrata() -> void:
	var e := _game("Island")
	var etrata := _ready(e, 0, "Etrata, Deadly Fugitive")
	_stack(e, 1, ["Craw Wurm"])
	_quiet(e)
	_hits(e, etrata)
	var hidden: GameObject = _creatures(e, 0).filter(func(o: GameObject) -> bool: return o.face_down)[0]
	assert_eq([_pt(e, hidden), hidden.owner_id, hidden.controller_id], [[2, 2], 1, 0], "their top card, cloaked under your control")
	_use_lent(e, hidden, "turn ~ face up")
	assert_eq([hidden.face_down, _pt(e, hidden)], [false, [6, 4]])


func test_etrata_a_spell_underneath() -> void:
	var e := _game("Island")
	var etrata := _ready(e, 0, "Etrata, Deadly Fugitive")
	_stack(e, 1, ["Shock"])
	_quiet(e)
	_hits(e, etrata)
	var hidden: GameObject = _creatures(e, 0).filter(func(o: GameObject) -> bool: return o.face_down)[0]
	var life := Play.life(e, 1)
	e.interactive_seats = [0]
	_use_lent(e, hidden, "turn ~ face up", [], {}, _face())
	e.interactive_seats = []
	assert_eq([Play.life(e, 1), Play.count_in(e, GRAVEYARD, 1, "Shock")], [life - 2, 1], "exiled, then cast for nothing")


func test_the_creation_of_avacyn() -> void:
	var e := _game("Swamp")
	_stack(e, 0, ["Craw Wurm"])
	var saga := Play.put(e, db, 0, BF, "The Creation of Avacyn")
	_quiet(e)
	e.interactive_seats = [0]
	_chapter(e, saga, 1, _say(["Craw Wurm"]))
	var kept: GameObject = _exiled(e, 0)[0]
	assert_eq([kept.face_down, Play.count_in(e, EXILE, 0, "Craw Wurm")], [true, 1])
	_chapter(e, saga, 2)
	assert_eq([kept.face_down, Play.life(e, 0)], [false, 34], "a creature card of mana value 6")
	_chapter(e, saga, 3, _yes())
	e.interactive_seats = []
	assert_eq(_have(e, 0, ["Craw Wurm", "The Creation of Avacyn"]), [1, 0])


func test_the_creation_of_avacyn_to_hand() -> void:
	var e := _game("Swamp")
	_stack(e, 0, ["Shock"])
	var saga := Play.put(e, db, 0, BF, "The Creation of Avacyn")
	_quiet(e)
	e.interactive_seats = [0]
	_chapter(e, saga, 1, _say(["Shock"]))
	_chapter(e, saga, 2)
	assert_eq(Play.life(e, 0), 40, "not a creature card")
	_chapter(e, saga, 3)
	e.interactive_seats = []
	assert_eq([Play.count_in(e, HAND, 0, "Shock"), _have(e, 0, ["The Creation of Avacyn"])], [1, [0]])


func test_the_day_of_the_doctor() -> void:
	var e := _game("Plains")
	_stack(e, 0, ["Hill Giant", "Isamaru, Hound of Konda", "Shock"])
	var saga := Play.put(e, db, 0, BF, "The Day of the Doctor")
	_quiet(e)
	_chapter(e, saga, 1)
	var dog: GameObject = _exiled(e, 0)[0]
	assert_eq([_exiled(e, 0).size(), (dog.definition as CardDefinition).name, _free_of(e, 0, dog)], [1, "Isamaru, Hound of Konda", false])
	var lib: Array = e.state.zones.get_zone(LIBRARY, 0).object_ids
	assert_eq(((e.state.objects[lib[-1]] as GameObject).definition as CardDefinition).name, "Hill Giant", "on the bottom")
	_dies(e, saga)
	assert_true(_free_of(e, 0, dog), "only while the Saga is there")


func test_the_day_of_the_doctor_ends() -> void:
	var e := _game("Plains")
	var ten := Play.put(e, db, 0, BF, "The Tenth Doctor")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var saga := Play.put(e, db, 0, BF, "The Day of the Doctor")
	_quiet(e)
	e.interactive_seats = [0]
	_chapter(e, saga, 4, func(d: PlayerDecision) -> Variant:
		if d.kind == &"OPTIONAL_YES_NO":
			return true
		return ten.object_id if d.candidates.has(ten.object_id) else false)
	e.interactive_seats = []
	assert_eq([_have(e, 0, ["The Tenth Doctor", "Grizzly Bears"]), _have(e, 1, ["Craw Wurm"]), Play.life(e, 0)], [[1, 0], [0], 27])
	assert_eq([bears.object_id > 0, wurm.object_id > 0, Play.count_in(e, EXILE, 1, "Craw Wurm")], [true, true, 1])


func test_tetravus() -> void:
	var e := _game()
	var big := _enters(e, 0, "Tetravus")
	assert_eq(_marked(e, big, "+1/+1"), 3)
	e.interactive_seats = [0]
	var many := func(d: PlayerDecision) -> Variant:
		if d.kind == &"OPTIONAL_YES_NO":
			return d.prompt.contains("counters")
		return 2 if d.candidates.has(2) else false
	_my_turn(e, EngineEnums.Step.UPKEEP, many)
	assert_eq([_marked(e, big, "+1/+1"), Play.tokens(e, 0)], [1, 2])
	var small := _token_of(e, 0)
	assert_eq([_pt(e, small), e.has_keyword(small, "Flying"), _is(small, {"type": "artifact", "subtype": "Tetravite"})], [[1, 1], true, true])
	assert_false(e.attachment_ok(Play.put(e, db, 0, HAND, "Pacifism"), small), "can't be enchanted")
	e.put_synthetic(big, 0, Play.ability(big, &"TRIGGERED", 2).effects, {}, big.object_id)
	Play.resolve(e, _yes())
	e.interactive_seats = []
	assert_true(Play.tokens(e, 0) < 2 and _marked(e, big, "+1/+1") == 1 + 2 - Play.tokens(e, 0), "back into it")


func test_taii_wakeen() -> void:
	var e := _game("Mountain")
	var taii := _ready(e, 0, "Taii Wakeen, Perfect Shot")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	var cards := Play.hand(e, 0)
	_cast(e, "Shock", [giant.object_id])
	assert_eq(Play.hand(e, 0), cards, "2 damage, toughness 3")
	_cast(e, "Shock", [bears.object_id])
	assert_eq(Play.hand(e, 0), cards + 1, "exactly its toughness")
	_use(e, taii, 0, [], {"x": 2})
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 36)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 34, "only that turn")


func test_arvinox() -> void:
	var e := _game("Swamp")
	var flail := Play.put(e, db, 0, BF, "Arvinox, the Mind Flail")
	_quiet(e)
	assert_false(e.is_creature_now(flail))
	for c in ["Hill Giant", "Memnite", "Grizzly Bears"]:
		var theirs := Play.put(e, db, 1, BF, c)
		theirs.controller_id = 0
	assert_true(e.is_creature_now(flail), "three permanents you don't own")
	var low: GameObject = e.state.objects[e.state.zones.get_zone(LIBRARY, 1).object_ids[-1]]
	low.definition = db.definition_for("Elvish Mystic")
	Play.to_step(e, EngineEnums.Step.END)
	var card: GameObject = _exiled(e, 1)[0]
	assert_eq([(card.definition as CardDefinition).name, card.face_down, _free_of(e, 0, card)], ["Elvish Mystic", true, false])
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Swamp", 1)
	assert_true(Play.cast(e, 0, card).ok)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Elvish Mystic"]), [1], "a Swamp paid for it")


func test_a_killer_among_us() -> void:
	var e := _game("Forest")
	e.interactive_seats = [0]
	var clue := _enters(e, 0, "A Killer Among Us", _say(["Merfolk"]))
	assert_eq([Play.tokens(e, 0), clue.chosen_type], [3, "Merfolk"])
	assert_false(e.state.log.events.any(func(ev: GameEvent) -> bool: return str(ev.payload.get("text", "")).contains("Killer") and str(ev.payload.get("text", "")).contains("Merfolk")), "secret")
	var fish: GameObject = _all_on(e, 0).filter(func(o: GameObject) -> bool: return o.is_token and _is(o, {"subtype": "Merfolk"}))[0]
	fish.summoned_this_turn = false
	e.interactive_seats = []
	assert_eq(Play.combat(e, [fish], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	e.priority.give(e.state, 0)
	_use(e, clue, 0, [fish.object_id])
	assert_eq([_pt(e, fish), e.has_keyword(fish, "Deathtouch")], [[4, 4], true])


func test_a_killer_among_us_wrong_one() -> void:
	var e := _game("Forest")
	e.interactive_seats = [0]
	var clue := _enters(e, 0, "A Killer Among Us", _say(["Goblin"]))
	e.interactive_seats = []
	var fish: GameObject = _all_on(e, 0).filter(func(o: GameObject) -> bool: return o.is_token and _is(o, {"subtype": "Merfolk"}))[0]
	fish.summoned_this_turn = false
	assert_eq(Play.combat(e, [fish], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	e.priority.give(e.state, 0)
	_use(e, clue, 0, [fish.object_id])
	assert_eq([_pt(e, fish), e.has_keyword(fish, "Deathtouch"), _have(e, 0, ["A Killer Among Us"])], [[1, 1], false, [0]])


func test_all_hallows_eve() -> void:
	var e := _game("Swamp")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 1, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	_cast(e, "All Hallow's Eve")
	var card: GameObject = _exiled(e, 0)[0]
	assert_eq(_marked(e, card, "scream"), 2)
	_my_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([_marked(e, card, "scream"), _have(e, 0, ["Hill Giant"])], [1, [0]])
	_my_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([_have(e, 0, ["Hill Giant"]), _have(e, 1, ["Craw Wurm"]), Play.count_in(e, GRAVEYARD, 0, "All Hallow's Eve")], [[1], [1], 1])


func test_magnetic_web() -> void:
	var e := _game()
	var web := _ready(e, 0, "Magnetic Web")
	var a := _ready(e, 0, "Hill Giant")
	var b := _ready(e, 0, "Craw Wurm")
	var c := _ready(e, 0, "Grizzly Bears")
	var foe := _ready(e, 1, "Air Elemental")
	var other := _ready(e, 1, "Serra Angel")
	_quiet(e)
	_use(e, web, 0, [a.object_id])
	assert_eq(_marked(e, a, "magnet"), 1)
	for o in [b, foe]:
		o.counters["magnet"] = 1
	var go := _attack_two(e, [a])
	assert_true(go.ok, go.error)
	var cs: CombatState = e.state.combat
	assert_eq([cs.attacker_ids.has(a.object_id), cs.attacker_ids.has(b.object_id), cs.attacker_ids.has(c.object_id)], [true, true, false], "the marked ones come along")
	Play.resolve(e)
	assert_true(e.lures_blockers(a, foe), "has to block it")
	assert_false(e.lures_blockers(a, other))


func _attack_two(e: RulesEngine, who: Array) -> SubmitResult:
	Play.to_step(e, EngineEnums.Step.DECLARE_ATTACKERS)
	var g := GameAction.new()
	g.kind = GameAction.Kind.DECLARE_ATTACKERS
	g.player_id = 0
	g.extra = {"attackers": who.map(func(o: GameObject) -> int: return o.object_id), "defender": 1}
	return e.submit(g)


func test_booby_trap() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_cast(e, "Booby Trap", [], {}, func(d: PlayerDecision) -> Variant: return "Lightning Bolt" if d.prompt.contains("card name") else null)
	e.interactive_seats = []
	var trap := Play.on_battlefield(e, 0, "Booby Trap")
	assert_eq([trap.chosen_name, trap.chosen_player], ["Lightning Bolt", 1])
	_stack(e, 1, ["Hill Giant", "Lightning Bolt"])
	e.draw_card(1)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 40)
	assert_true(e.state.log.events.any(func(ev: GameEvent) -> bool: return str(ev.payload.get("text", "")).contains("reveals Hill Giant")), "everyone sees what they draw")
	e.draw_card(1)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), _have(e, 0, ["Booby Trap"])], [30, [0]])


func test_call_to_arms() -> void:
	var e := _game("Plains")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Craw Wurm")
	Play.put(e, db, 1, BF, "Hill Giant")
	var lions := Play.put(e, db, 0, BF, "Savannah Lions")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Call to Arms", [], {}, _say(["Green"]))
	e.interactive_seats = []
	var call := Play.on_battlefield(e, 0, "Call to Arms")
	assert_eq([call.chosen_color, call.chosen_player, _pt(e, lions)], ["G", 1, [3, 2]])
	Play.put(e, db, 1, BF, "Raging Goblin")
	e.sba.check(e)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Call to Arms"]), _pt(e, lions), bears.zone], [[0], [2, 1], BF], "two and two is a tie")


func test_deification() -> void:
	var e := _game("Plains")
	var chandra := _level(e, "Chandra, Pyromaster", 2)
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Deification", [], {}, _say(["Chandra"]))
	e.interactive_seats = []
	assert_eq([Play.on_battlefield(e, 0, "Deification").chosen_type, e.has_keyword(chandra, "Hexproof")], ["Chandra", true])
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var axe := Play.put(e, db, 1, BF, "Hill Giant")
	e.damage_object(axe, chandra, 5)
	e.sba.check(e)
	assert_eq([_have(e, 0, ["Chandra, Pyromaster"]), _marked(e, chandra, "loyalty")], [[1], 1], "all but one")
	e.damage_object(axe, chandra, 5)
	assert_eq(_marked(e, chandra, "loyalty"), 1)
	_dies(e, bears)
	e.damage_object(axe, chandra, 1)
	e.sba.check(e)
	assert_eq(_have(e, 0, ["Chandra, Pyromaster"]), [0], "no creature, no help")


func test_unbound_flourishing() -> void:
	var e := _game("Forest")
	Play.put(e, db, 0, BF, "Unbound Flourishing")
	_quiet(e)
	_cast(e, "Hangarback Walker", [], {"x": 2})
	assert_eq(_marked(e, Play.on_battlefield(e, 0, "Hangarback Walker"), "+1/+1"), 4)
	Play.lands(e, db, 0, "Mountain", 4)
	_cast(e, "Blaze", [FACE], {"x": 3})
	assert_eq(Play.life(e, 1), 34, "copied")


func test_unbound_flourishing_ability() -> void:
	var e := _game("Forest")
	Play.put(e, db, 0, BF, "Unbound Flourishing")
	var taii := _ready(e, 0, "Taii Wakeen, Perfect Shot")
	_quiet(e)
	_use(e, taii, 0, [], {"x": 1})
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 36, "twice one more")


func test_comet() -> void:
	var e := _game("Mountain")
	var comet := _level(e, "Comet, Stellar Pup", 5)
	Play.put(e, db, 0, GRAVEYARD, "Shock")
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	_quiet(e)
	var seen := {}
	for n in 60:
		if seen.size() == 4:
			break
		comet.counters["loyalty"] = 5
		e.state.players[1].life = 40
		comet.loyalty_turn = -1
		comet.marks.erase("loyalty_acts")
		comet.marks.erase("loyalty_more")
		e.state.rng.setup(n * 977 + 3)
		var tokens := Play.tokens(e, 0)
		var life := Play.life(e, 1)
		var shocks := Play.count_in(e, HAND, 0, "Shock")
		_use(e, comet, 0)
		var now := _marked(e, comet, "loyalty")
		seen[now] = true
		if now == 7:
			assert_eq(Play.tokens(e, 0), tokens + 2)
			assert_true(e.has_keyword(_token_of(e, 0), "Haste"))
		elif now == 4 and not seen.has("yard"):
			assert_eq([Play.count_in(e, HAND, 0, "Shock"), Play.count_in(e, GRAVEYARD, 0, "Craw Wurm")], [shocks + 1, 1])
			seen["yard"] = true
			seen.erase("yard")
			Play.put(e, db, 0, GRAVEYARD, "Shock")
		elif now == 3:
			assert_eq(Play.life(e, 1), life - 5)
		elif now == 6:
			var ab := Play.ability(comet, &"ACTIVATED", 0)
			assert_true(Play.activate(e, 0, comet, ab).ok, "a second time")
			Play.resolve(e)
			comet.counters["loyalty"] = 9
			assert_true(Play.activate(e, 0, comet, ab).ok, "and a third")
			Play.resolve(e)
	assert_eq(seen.size(), 4, "every result came up: %s" % str(seen.keys()))


func test_valki() -> void:
	var e := _game("Swamp")
	Play.put(e, db, 1, HAND, "Hill Giant")
	Play.put(e, db, 1, HAND, "Shock")
	var valki := _enters(e, 0, "Valki, God of Lies // Tibalt, Cosmic Impostor")
	assert_eq([Play.count_in(e, EXILE, 1, "Hill Giant"), Play.hand(e, 1)], [1, 1])
	_use(e, valki, 0, [], {"x": 4})
	assert_eq([_pt(e, valki), Query.called(valki)], [[3, 3], "Hill Giant"])
	_dies(e, valki)
	assert_eq(Play.count_in(e, HAND, 1, "Hill Giant"), 1, "back to their hand")


func test_valki_wrong_number() -> void:
	var e := _game("Swamp")
	Play.put(e, db, 1, HAND, "Hill Giant")
	var valki := _enters(e, 0, "Valki, God of Lies // Tibalt, Cosmic Impostor")
	_use(e, valki, 0, [], {"x": 3})
	assert_eq(_pt(e, valki), [2, 1], "nothing with mana value 3")


func test_tibalt() -> void:
	var e := _game("Swamp")
	_stack(e, 0, ["Memnite"])
	_stack(e, 1, ["Elvish Mystic"])
	_quiet(e)
	Play.lands(e, db, 0, "Mountain", 4)
	_cast(e, "Valki, God of Lies // Tibalt, Cosmic Impostor", [], {"face": "back"})
	var tibalt: GameObject = _all_on(e, 0).filter(func(o: GameObject) -> bool: return e.is_planeswalker_now(o))[0]
	assert_eq([_marked(e, tibalt, "loyalty"), e.state.emblems.size()], [5, 1])
	_use(e, tibalt, 0)
	var elf: GameObject = _exiled(e, 1)[0]
	var toy: GameObject = _exiled(e, 0)[0]
	assert_eq([_free_of(e, 0, elf), _free_of(e, 0, toy), _free_of(e, 1, elf)], [false, false, true])
	_tap_lands(e, 0)
	Play.lands(e, db, 0, "Swamp", 1)
	assert_true(Play.cast(e, 0, elf).ok)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Elvish Mystic"]), [1], "black mana for a green card")
	_dies(e, tibalt)
	assert_false(_free_of(e, 0, toy), "the emblem stays when he's gone")


func test_ral() -> void:
	var e := _game("Mountain")
	var ral := Play.put(e, db, 0, BF, "Ral, Monsoon Mage // Ral, Leyline Prodigy")
	_quiet(e)
	e.interactive_seats = [0]
	for n in 20:
		e.state.rng.setup(n * 977 + 3)
		if e.is_planeswalker_now(ral):
			break
		_tap_lands(e, 0)
		Play.lands(e, db, 0, "Mountain", 1)
		_cast(e, "Lightning Bolt", [FACE], {}, _yes())
		for o in _all_on(e, 0):
			if Query.called(o).begins_with("Ral"):
				ral = o
	e.interactive_seats = []
	assert_true(e.is_planeswalker_now(ral), "a flip was won")
	assert_eq(_marked(e, ral, "loyalty"), 2 + (40 - Play.life(e, 1)) / 3 + (0 if (40 - Play.life(e, 1)) % 3 == 0 else 1), "one more for each instant cast this turn")


func test_ral_the_last_ability() -> void:
	var e := _game("Mountain")
	var ral := Play.put(e, db, 0, BF, "Ral, Monsoon Mage // Ral, Leyline Prodigy")
	_quiet(e)
	KeywordActions.transform(e, ral)
	ral.counters["loyalty"] = 9
	_stack(e, 0, ["Lightning Bolt", "Hill Giant"])
	_tap_lands(e, 0)
	_use(e, ral, 2)
	assert_eq(_exiled(e, 0).size(), 8)
	var bolt: GameObject = _exiled(e, 0).filter(func(o: GameObject) -> bool: return (o.definition as CardDefinition).name == "Lightning Bolt")[0]
	var giant: GameObject = _exiled(e, 0).filter(func(o: GameObject) -> bool: return (o.definition as CardDefinition).name == "Hill Giant")[0]
	assert_eq([_free_of(e, 0, bolt), _free_of(e, 0, giant)], [false, true])
	assert_true(Play.cast(e, 0, bolt, [FACE]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 37, "for nothing")


func test_terra() -> void:
	var e := _game("Forest")
	var anthem := Play.put(e, db, 0, BF, "History of Benalia")
	anthem.counters["lore"] = 1
	var terra := Play.put(e, db, 0, BF, "Terra, Magical Adept // Esper Terra")
	_quiet(e)
	KeywordActions.transform(e, terra)
	_quiet(e)
	e.interactive_seats = [0]
	_chapter(e, terra, 1, func(d: PlayerDecision) -> Variant: return 1 if d.prompt.contains("how many") else anthem.object_id)
	e.interactive_seats = []
	var copy := _named_token(e, 0, "History of Benalia")
	assert_eq([copy != null, _marked(e, copy, "lore"), e.has_keyword(copy, "Haste")], [true, 2, true])
	assert_true(_creatures(e, 0).filter(func(o: GameObject) -> bool: return o.is_token).size() >= 2, "both chapters of the copy")
	_my_turn(e, EngineEnums.Step.END)
	assert_eq(_named_token(e, 0, "History of Benalia"), null, "sacrificed at your next end step")


func test_esper_terra_goes_home() -> void:
	var e := _game("Forest")
	var terra := Play.put(e, db, 0, BF, "Terra, Magical Adept // Esper Terra")
	_quiet(e)
	KeywordActions.transform(e, terra)
	_quiet(e)
	_tap_lands(e, 0)
	e.triggers.add_lore(e, terra, 4, true)
	Play.resolve(e)
	assert_eq(_pool(e), [2, 2, 2, 2, 2, 0])
	e.sba.check(e)
	var back: Array = _creatures(e, 0).filter(func(o: GameObject) -> bool: return Query.called(o).begins_with("Terra"))
	assert_eq(back.size(), 1, "back with her front face up")


func test_glyphbridge() -> void:
	var e := _game("Plains")
	for c in ["Grizzly Bears", "Craw Wurm", "Savannah Lions"]:
		Play.put(e, db, 0, BF, c)
	for c in ["Memnite", "Hill Giant"]:
		Play.put(e, db, 1, BF, c)
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Unstable Glyphbridge // Sandswirl Wanderglyph", [], {}, _say(["Savannah Lions", "Memnite"]))
	e.interactive_seats = []
	assert_eq([_have(e, 0, ["Grizzly Bears", "Craw Wurm", "Savannah Lions"]), _have(e, 1, ["Memnite", "Hill Giant"])], [[0, 0, 1], [1, 0]])


func test_wanderglyph() -> void:
	var e := _game("Plains")
	var glyph := Play.put(e, db, 0, BF, "Unstable Glyphbridge // Sandswirl Wanderglyph")
	_quiet(e)
	KeywordActions.transform(e, glyph)
	var giant := _ready(e, 1, "Hill Giant")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(RulesEngine.CombatRules.may_attack(e, giant, 0))
	_they_cast(e, "Shock", [FACE])
	assert_false(RulesEngine.CombatRules.may_attack(e, giant, 0), "a spell in their own turn")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(RulesEngine.CombatRules.may_attack(e, giant, 0), "only that turn")
	assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.POSTCOMBAT_MAIN), "")
	var r := Play.cast(e, 1, Play.put(e, db, 1, HAND, "Shock"), [ME])
	assert_false(r.ok, "attacked you: no spells")


func test_experimental_lab() -> void:
	var e := _game("Forest")
	_stack(e, 0, ["Craw Wurm", "Shock"])
	_quiet(e)
	Play.lands(e, db, 0, "Forest", 4)
	e.interactive_seats = [0]
	_cast(e, "Experimental Lab // Staff Room", [], {}, _say(["Craw Wurm"]))
	e.interactive_seats = []
	var dread: GameObject = _creatures(e, 0)[0]
	assert_eq([dread.face_down, _marked(e, dread, "+1/+1"), _marked(e, dread, "trample"), e.has_keyword(dread, "Trample"), _pt(e, dread)], [true, 2, 1, true, [4, 4]])


func _open_door(e: RulesEngine, room: GameObject, door: int) -> void:
	var a := GameAction.new()
	a.kind = GameAction.Kind.SPECIAL
	a.player_id = 0
	a.object_id = room.object_id
	a.extra = {"special": "unlock", "door": door}
	var r := e.submit(a)
	assert_true(r.ok, r.error)
	Play.resolve(e)


func test_staff_room() -> void:
	var e := _game("Forest")
	_stack(e, 0, ["Craw Wurm", "Shock"])
	_quiet(e)
	Play.lands(e, db, 0, "Forest", 4)
	e.interactive_seats = [0]
	_cast(e, "Experimental Lab // Staff Room", [], {}, _say(["Craw Wurm"]))
	var dread: GameObject = _creatures(e, 0)[0]
	var bears := _ready(e, 0, "Grizzly Bears")
	dread.summoned_this_turn = false
	var room: GameObject = _all_on(e, 0).filter(func(o: GameObject) -> bool: return _is(o, {"subtype": "Room"}))[0]
	_open_door(e, room, 1)
	assert_eq(Play.combat(e, [bears, dread], {}, EngineEnums.Step.POSTCOMBAT_MAIN, func(d: PlayerDecision) -> Variant: return 0 if d.candidates.has(0) else null), "")
	e.interactive_seats = []
	assert_eq([dread.face_down, _pt(e, dread), _marked(e, bears, "+1/+1")], [false, [8, 6], 1])


func test_vincents_limit_break() -> void:
	var e := _game("Swamp")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Vincent's Limit Break", [], {"modes": [2]})
	assert_eq(_pt(e, bears), [7, 2])
	_dies(e, bears)
	var back := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_eq([back != null and back.tapped, _pt(e, back)], [true, [2, 2]])


func test_volo() -> void:
	var e := _game("Island")
	var volo := _enters(e, 0, "Volo, Itinerant Scholar")
	volo.summoned_this_turn = false
	var book := _named_token(e, 0, "Volo's Journal")
	assert_eq([book != null, e.has_keyword(book, "Hexproof"), _is(book, {"type": "artifact", "subtype": "Book", "legendary": true}), e.is_creature_now(book)], [true, true, true, false])
	_cast(e, "Raging Goblin")
	_cast(e, "Raging Goblin")
	_cast(e, "Memnite")
	_cast(e, "Memnite")
	assert_eq((book.marks["kinds_noted"] as Array).size(), 3, "Goblin, Berserker, Construct")
	var cards := Play.hand(e, 0)
	_use(e, volo, 0, [book.object_id])
	assert_eq(Play.hand(e, 0), cards + 3)
