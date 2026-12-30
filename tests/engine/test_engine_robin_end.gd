@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, fourth part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Living End", "Aegar, the Freezing Flame", "Roar of Resistance", "Expedited Inheritance", "Demonic Junker", "Mount Velus Manticore", "Suppression Ray",
	"Rite of Renewal", "Wick, the Whorled Mind", "Helm of Kaldra", "Teferi, Temporal Pilgrim", "Brazen Bluff", "Pollen Lullaby", "Colfenor's Urn", "Mutated Cultist",
	"Whims of the Fates", "Elemental Appeal", "Lifeline", "Vengeful Villagers", "Heirloom Epic", "Hellkite Courser", "Myth Realized", "Covenant of Minds", "Out of Time",
	"Burning Curiosity", "Shape of the Wiitigo", "Goblin Flotilla", "Tandem Takedown", "Fevered Visions", "Naya Soulbeast", "Olivia, Crimson Bride", "Urge to Feed",
	"Hierophant Bio-Titan", "Scalpelexis", "Dreams of Steel and Oil", "Impact Resonance", "The Aetherspark", "Custodi Soulcaller", "Hall of Gemstone",
	"Rescue from the Underworld", "Shadow Urchin", "Witch-king of Angmar", "Ent's Fury", "Agadeem Occultist", "Stillness in Motion", "Repeated Reverberation",
	"Cultural Exchange", "Risky Move"]
const BODIES := [
	"Grizzly Bears", "Serra Angel", "Hill Giant", "Colossal Dreadmaw", "Lightning Bolt", "Shock", "Island", "Solemn Simulacrum", "Typhoid Rats", "Sword of Kaldra",
	"Shield of Kaldra", "Vigilance", "Divination", "Gisela, Blade of Goldnight", "Shivan Dragon", "Mountain", "Forest", "Opt", "Katilda, Dawnhart Prime",
	"Jaya, Fiery Negotiator", "Plains", "Swamp"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_robin_end"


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
func _meanwhile(e: RulesEngine, card: String, targets: Array = [], extra: Dictionary = {}) -> void:
	e.priority.give(e.state, 0)
	_cast(e, card, targets, extra)


func _level(e: RulesEngine, card: String, loyalty: int = 9) -> GameObject:
	var o := Play.put(e, db, 0, BF, card)
	o.counters["loyalty"] = loyalty
	return o


func _aim_at(ids: Array) -> Callable:
	return func(d: PlayerDecision) -> Variant:
		for id in ids:
			if id in d.candidates:
				return id
		return null


func _exiled(e: RulesEngine, pid: int) -> Array:
	return e.state.zones.get_zone(EXILE, pid).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id])


func test_living_end() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 1, GRAVEYARD, "Colossal Dreadmaw")
	var end := Play.put(e, db, 0, HAND, "Living End")
	assert_false(Play.cast(e, 0, end, []).ok, "no mana cost (CR 118.6)")
	assert_true(e.legal_actions(0).any(func(a: GameAction) -> bool: return a.object_id == end.object_id and a.kind == GameAction.Kind.SPECIAL), "but it can be suspended")
	e = _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 1, GRAVEYARD, "Colossal Dreadmaw")
	var spell := Play.put(e, db, 0, HAND, "Living End")
	e.put_synthetic(spell, 0, Play.ability(spell, &"SPELL", 0).effects, {})
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Hill Giant", "Grizzly Bears"]), _have(e, 1, ["Colossal Dreadmaw", "Serra Angel"])], [[1, 0], [1, 0]])


func test_aegar() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Aegar, the Freezing Flame")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Lightning Bolt", [giant.object_id])
	assert_eq(Play.hand(e, 0), 0, "exactly enough")
	_cast(e, "Lightning Bolt", [bear.object_id])
	assert_eq(Play.hand(e, 0), 1)


func test_roar_of_resistance() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Roar of Resistance")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq(Play.life(e, 1), 36)


func test_expedited_inheritance() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Expedited Inheritance")
	var mine := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	_quiet(e)
	e.interactive_seats = [0]
	_stack(e, 0, ["Shock", "Grizzly Bears", "Island"])
	_cast(e, "Lightning Bolt", [mine.object_id])
	assert_eq(_in(e, EXILE, 0, ["Shock", "Grizzly Bears", "Island"]), [1, 1, 1])
	var shock: GameObject = _exiled(e, 0).filter(func(o: GameObject) -> bool: return Query.called(o) == "Shock")[0]
	assert_true(Play.cast(e, 0, shock, [FACE]).ok)


func test_demonic_junker() -> void:
	var e := _game()
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Demonic Junker", [], {}, func(d: PlayerDecision) -> Variant:
		for i in d.candidates.size():
			if str(d.info.get(str(d.candidates[i]), {}).get("label", "")).contains("Grizzly") or str(d.info.get(str(d.candidates[i]), {}).get("label", "")).contains("Hill Giant"):
				return d.candidates[i]
		return null)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _have(e, 1, ["Hill Giant"]), _plus(Play.on_battlefield(e, 0, "Demonic Junker"))], [[0], [0], 2])
	assert_true(mine != null)


func test_mount_velus_manticore() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Mount Velus Manticore")
	_quiet(e)
	Play.put(e, db, 0, HAND, "Solemn Simulacrum")
	Play.to_step(e, EngineEnums.Step.DECLARE_ATTACKERS)
	assert_eq([Play.life(e, 1), Play.hand(e, 0)], [38, 0], "an artifact creature has two types")


func test_suppression_ray() -> void:
	var e := _game()
	var a := Play.put(e, db, 1, BF, "Hill Giant")
	var b := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_me(e).energy = 1
	_cast(e, "Suppression Ray", [FACE])
	assert_eq([a.tapped, b.tapped, int(a.counters.get("stun", 0)) + int(b.counters.get("stun", 0)), _me(e).energy], [true, true, 1, 0])


func test_rite_of_renewal() -> void:
	var e := _game()
	_quiet(e)
	var a := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	var b := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	var c := Play.put(e, db, 1, GRAVEYARD, "Serra Angel")
	_cast(e, "Rite of Renewal", [a.object_id, b.object_id, FACE, c.object_id])
	assert_eq([_in(e, HAND, 0, ["Hill Giant", "Grizzly Bears"]), _in(e, LIBRARY, 1, ["Serra Angel"]), _in(e, EXILE, 0, ["Rite of Renewal"])], [[1, 1], [1], [1]])


func test_wick() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Wick, the Whorled Mind")
	var wick := Play.on_battlefield(e, 0, "Wick, the Whorled Mind")
	assert_eq(Play.tokens(e, 0), 1)
	_cast(e, "Typhoid Rats")
	var snail := _token(e, 0)
	assert_eq([Play.tokens(e, 0), _pt(e, snail)], [1, [2, 2]])
	var held := Play.hand(e, 0)
	_use(e, wick, 0)
	assert_eq([Play.life(e, 1), Play.hand(e, 0), Play.tokens(e, 0)], [38, held + 2, 0])


func test_helm_of_kaldra() -> void:
	var e := _game()
	var helm := Play.put(e, db, 0, BF, "Helm of Kaldra")
	_quiet(e)
	_use(e, helm, 0)
	assert_eq(Play.tokens(e, 0), 0, "the other two are missing")
	for card in ["Sword of Kaldra", "Shield of Kaldra"]:
		Play.put(e, db, 0, BF, card)
	_use(e, helm, 0)
	var kaldra := _token(e, 0)
	assert_eq([Play.tokens(e, 0), _pt(e, kaldra), e.has_keyword(kaldra, "Haste"), e.has_keyword(kaldra, "Indestructible")], [1, [9, 9], true, true], "the Sword gives +5/+5")


func test_teferi_temporal_pilgrim() -> void:
	var e := _game()
	var teferi := _level(e, "Teferi, Temporal Pilgrim", 4)
	_quiet(e)
	_use(e, teferi, 0)
	assert_eq(int(teferi.counters.get("loyalty", 0)), 5, "0, and one for the card drawn")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_use(e, teferi, 1)
	var ghost := _token(e, 0)
	e.draw_card(0)
	Play.resolve(e)
	assert_eq([_pt(e, ghost), e.has_keyword(ghost, "Vigilance")], [[3, 3], true])


func test_brazen_bluff() -> void:
	var e := _game()
	_quiet(e)
	var id := _they_start(e, "Shock", [ME])
	Play.put(e, db, 0, HAND, "Divination")
	e.priority.give(e.state, 0)
	_cast(e, "Brazen Bluff", [id], {}, func(d: PlayerDecision) -> Variant: return null)
	var gone: int = _in(e, EXILE, 1, ["Shock"])[0]
	assert_eq([gone, Play.life(e, 0), Play.hand(e, 0)], [1, 40, 1] if gone == 1 else [0, 38, 2], "either they exile it or you cast Divination for free")


func test_gisela() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Gisela, Blade of Goldnight")
	_quiet(e)
	_cast(e, "Lightning Bolt", [FACE])
	_they_cast(e, "Lightning Bolt", [ME])
	assert_eq([Play.life(e, 1), Play.life(e, 0)], [34, 39], "double, and half of 3 rounded up prevented")


func test_pollen_lullaby() -> void:
	var e := _game()
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	foe.tapped = true
	_quiet(e)
	_stack(e, 0, ["Colossal Dreadmaw"])
	_stack(e, 1, ["Shock"])
	_cast(e, "Pollen Lullaby")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(foe.tapped, "they don't untap")


func test_colfenors_urn() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Colfenor's Urn")
	var big := [Play.put(e, db, 0, BF, "Colossal Dreadmaw"), Play.put(e, db, 0, BF, "Serra Angel"), Play.put(e, db, 0, BF, "Shivan Dragon")]
	var small := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	for o in big + [small]:
		e.destroy_permanent(o)
		e.sba.check(e)
		Play.resolve(e)
	assert_eq([_exiled(e, 0).size(), _in(e, GRAVEYARD, 0, ["Grizzly Bears"])], [3, [1]])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(_have(e, 0, ["Colossal Dreadmaw", "Serra Angel", "Shivan Dragon", "Colfenor's Urn"]), [1, 1, 1, 0])


func test_mutated_cultist() -> void:
	var e := _game()
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	foe.counters["+1/+1"] = 3
	e.interactive_seats = [0]
	_cast(e, "Mutated Cultist", [], {}, _aim_at([foe.object_id]))
	assert_eq(_plus(foe), 0)
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var o: GameObject = e.state.objects[int(id)]
		if o.controller_id == 0 and (o.definition as CardDefinition).is_land() and Query.called(o) != "Mountain":
			o.tapped = true
	var before := _tapped(e)
	_cast(e, "Hill Giant")
	assert_eq(_tapped(e) - before, 1, "{3}{R} for three less")


func test_whims_of_the_fates() -> void:
	var e := _game()
	for card in ["Hill Giant", "Grizzly Bears", "Serra Angel"]:
		Play.put(e, db, 1, BF, card)
	_quiet(e)
	var before := [e.state.zones.get_zone(BF, 0).object_ids.filter(func(i: int) -> bool: return e.state.objects[i].controller_id == 0).size()]
	_cast(e, "Whims of the Fates")
	var after: int = e.state.zones.get_zone(BF, 0).object_ids.filter(func(i: int) -> bool: return e.state.objects[i].controller_id == 0).size()
	assert_true(after > 0 and after <= int(before[0]), "%d of %d left" % [after, before[0]])


func test_elemental_appeal() -> void:
	for kicked in [false, true]:
		var e := _game()
		Play.lands(e, db, 0, "Mountain", 6)
		_quiet(e)
		_cast(e, "Elemental Appeal", [], {"kicked": true, "kicks": 1} if kicked else {})
		var o := _token(e, 0)
		assert_eq([_pt(e, o), e.has_keyword(o, "Trample")], [[14, 1] if kicked else [7, 1], true])
		_next_turn(e, EngineEnums.Step.UPKEEP)
		assert_eq(Play.tokens(e, 0), 0)


func test_lifeline() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Lifeline")
	var a := Play.put(e, db, 0, BF, "Hill Giant")
	var b := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	e.destroy_permanent(a)
	e.sba.check(e)
	Play.resolve(e)
	e.destroy_permanent(b)
	e.sba.check(e)
	Play.resolve(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([_have(e, 0, ["Hill Giant"]), _have(e, 1, ["Grizzly Bears"])], [[1], [0]], "nothing else was there when the second one died")


func test_vengeful_villagers() -> void:
	var e := _game()
	var mob := Play.put(e, db, 0, BF, "Vengeful Villagers")
	Play.put(e, db, 0, BF, "Heirloom Epic")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [mob]), "")
	assert_eq([foe.tapped, int(foe.counters.get("stun", 0))], [true, 1])


func test_hellkite_courser() -> void:
	var e := _game()
	_quiet(e)
	var chief := Play.put(e, db, 0, EngineEnums.ZoneId.COMMAND, "Aegar, the Freezing Flame")
	chief.is_commander = true
	_cast(e, "Hellkite Courser")
	var out := Play.on_battlefield(e, 0, "Aegar, the Freezing Flame")
	assert_true(out != null and e.has_keyword(out, "Haste"))
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq([_have(e, 0, ["Aegar, the Freezing Flame"]), _in(e, EngineEnums.ZoneId.COMMAND, 0, ["Aegar, the Freezing Flame"])], [[0], [1]])


func test_myth_realized() -> void:
	var e := _game()
	var myth := Play.put(e, db, 0, BF, "Myth Realized")
	myth.entered_turn = 1
	_quiet(e)
	_cast(e, "Shock", [FACE])
	_use(e, myth, 0)
	_use(e, myth, 1)
	assert_eq([int(myth.counters.get("lore", 0)), _pt(e, myth), e.is_creature_now(myth)], [2, [2, 2], true])


func test_covenant_of_minds() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 0, ["Shock", "Hill Giant", "Grizzly Bears"])
	_cast(e, "Covenant of Minds", [FACE])
	var got := Play.hand(e, 0)
	assert_true(got == 3 and _in(e, HAND, 0, ["Shock"]) == [1] or got == 5 and _in(e, GRAVEYARD, 0, ["Shock"]) == [1], "%d cards" % got)


func test_out_of_time() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Hill Giant")
	var b := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Out of Time")
	var clock := Play.on_battlefield(e, 0, "Out of Time")
	assert_eq([a.phased_out, b.phased_out, int(clock.counters.get("time", 0))], [true, true, 2])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(b.phased_out, "not back at their untap step")
	e.destroy_permanent(clock)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq([a.phased_out, b.phased_out], [false, false])


func test_burning_curiosity() -> void:
	for paid in [false, true]:
		var e := _game()
		var bear := Play.put(e, db, 0, BF, "Hill Giant")
		_quiet(e)
		_cast(e, "Burning Curiosity", [], {"add": true} if paid else {})
		assert_eq([_exiled(e, 0).size(), int(bear.counters.get("-1/-1", 0))], [3, 1] if paid else [2, 0])


func test_shape_of_the_wiitigo() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Forest", 4)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Shape of the Wiitigo", [bear.object_id])
	assert_eq(_plus(bear), 6)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_plus(bear), 5, "it stayed home")
	assert_eq(Play.combat(e, [bear]), "")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_plus(bear), 6, "it attacked")


func test_goblin_flotilla() -> void:
	for pays in [false, true]:
		var e := _game()
		var boat := Play.put(e, db, 0, BF, "Goblin Flotilla")
		var foe := Play.put(e, db, 1, BF, "Grizzly Bears")
		_quiet(e)
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		e.interactive_seats = [0]
		assert_eq(Play.combat(e, [foe], {foe: boat}, EngineEnums.Step.POSTCOMBAT_MAIN, func(_d: PlayerDecision) -> Variant: return pays), "")
		assert_eq([_have(e, 0, ["Goblin Flotilla"]), _have(e, 1, ["Grizzly Bears"])], [[0], [0]] if pays else [[0], [1]], "pays %s: otherwise the Bears strike first" % pays)


func test_tandem_takedown() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	var foe := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Tandem Takedown", [foe.object_id, a.object_id, b.object_id])
	assert_eq([_have(e, 1, ["Colossal Dreadmaw"]), _pt(e, a)], [[0], [3, 2]], "3 and 4")


func test_fevered_visions() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Fevered Visions")
	_quiet(e)
	for _i in 4:
		Play.put(e, db, 0, HAND, "Shock")
		Play.put(e, db, 1, HAND, "Shock")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([Play.life(e, 0), Play.hand(e, 0)], [40, 5], "you're not your opponent")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.life(e, 1), 38)


func test_naya_soulbeast() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Forest", 4)
	_quiet(e)
	_stack(e, 0, ["Colossal Dreadmaw"])
	_stack(e, 1, ["Hill Giant"])
	_cast(e, "Naya Soulbeast")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Naya Soulbeast")), 10)


func test_urge_to_feed() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Olivia, Crimson Bride")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Urge to Feed", [foe.object_id], {}, func(d: PlayerDecision) -> Variant: return true if d.candidates.is_empty() else d.candidates[0])
	assert_eq(_have(e, 1, ["Hill Giant"]), [0])
	assert_eq([a.tapped, _plus(a)], [true, 1])


func test_hierophant_bio_titan() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	bear.counters["+1/+1"] = 5
	_cast(e, "Hierophant Bio-Titan", [], {"add": true, "add_n": 5})
	assert_eq([_plus(bear), _have(e, 0, ["Hierophant Bio-Titan"])], [0, [1]])


func test_scalpelexis() -> void:
	var e := _game()
	var beast := Play.put(e, db, 0, BF, "Scalpelexis")
	_quiet(e)
	_stack(e, 1, ["Shock", "Shock", "Hill Giant", "Grizzly Bears", "Serra Angel", "Lightning Bolt", "Divination", "Colossal Dreadmaw", "Opt"])
	assert_eq(Play.combat(e, [beast]), "")
	assert_eq(_exiled(e, 1).size(), 8, "two Shocks, so four more")


func test_dreams_of_steel_and_oil() -> void:
	var e := _game()
	_quiet(e)
	for card in ["Hill Giant", "Shock"]:
		Play.put(e, db, 1, HAND, card)
	Play.put(e, db, 1, GRAVEYARD, "Heirloom Epic")
	_cast(e, "Dreams of Steel and Oil", [FACE])
	assert_eq([_in(e, EXILE, 1, ["Hill Giant", "Heirloom Epic", "Shock"]), Play.hand(e, 1)], [[1, 1, 0], 1])


func test_impact_resonance() -> void:
	var e := _game()
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Lightning Bolt", [FACE])
	_cast(e, "Shock", [FACE])
	_cast(e, "Impact Resonance", [foe.object_id])
	assert_eq([_have(e, 1, ["Hill Giant"]), Play.life(e, 1)], [[0], 35])


func test_the_aetherspark() -> void:
	var e := _game()
	var spark := _level(e, "The Aetherspark", 4)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_use(e, spark, 0, [bear.object_id])
	assert_eq([spark.attached_to, _plus(bear), int(spark.counters.get("loyalty", 0))], [bear.object_id, 1, 5])
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq(int(spark.counters.get("loyalty", 0)), 8)


func test_custodi_soulcaller() -> void:
	var e := _game()
	var cleric := Play.put(e, db, 0, BF, "Custodi Soulcaller")
	_quiet(e)
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 0, GRAVEYARD, "Typhoid Rats")
	assert_eq(Play.combat(e, [cleric]), "")
	assert_eq([_have(e, 0, ["Typhoid Rats", "Hill Giant"]), Play.life(e, 1)], [[1, 0], 38])


func test_hall_of_gemstone() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Hall of Gemstone")
	_quiet(e)
	e.interactive_seats = [0]
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.UPKEEP, _say(["Red"]))
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN, _say(["Red"]))
	var island := Play.on_battlefield(e, 0, "Island")
	_tap_for(e, island)
	assert_eq(_pool(e)[3], 1)


func test_rescue_from_the_underworld() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	var card := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_cast(e, "Rescue from the Underworld", [card.object_id])
	assert_eq([_have(e, 0, ["Hill Giant", "Grizzly Bears"]), _in(e, EXILE, 0, ["Rescue from the Underworld"])], [[0, 0], [1]])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_have(e, 0, ["Hill Giant", "Grizzly Bears"]), [1, 1])
	assert_true(bear != null)


func test_shadow_urchin() -> void:
	var e := _game()
	var imp := Play.put(e, db, 0, BF, "Shadow Urchin")
	var bear := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	bear.counters["+1/+1"] = 2
	_stack(e, 0, ["Shock", "Opt"])
	e.destroy_permanent(bear)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq(_in(e, EXILE, 0, ["Shock", "Opt"]), [1, 1])
	assert_eq(Play.combat(e, [imp]), "")
	assert_eq(int(imp.counters.get("-1/-1", 0)), 1)


func test_witch_king() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Witch-king of Angmar")
	var a := Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [a]), "")
	assert_eq(_have(e, 1, ["Hill Giant", "Grizzly Bears"]), [0, 1], "only one that hit you")


func test_ents_fury() -> void:
	var e := _game()
	var mine := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	var foe := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Ent's Fury", [mine.object_id, foe.object_id])
	assert_eq([_plus(mine), _pt(e, mine), _have(e, 1, ["Serra Angel"])], [1, [8, 8], [0]])


func test_agadeem_occultist() -> void:
	var e := _game()
	var shaman := Play.put(e, db, 0, BF, "Agadeem Occultist")
	_quiet(e)
	var big := Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	var small := Play.put(e, db, 1, GRAVEYARD, "Typhoid Rats")
	_use(e, shaman, 0, [big.object_id])
	assert_eq(_have(e, 0, ["Hill Giant"]), [0], "one Ally")
	shaman.tapped = false
	_use(e, shaman, 0, [small.object_id])
	assert_eq(_have(e, 0, ["Typhoid Rats"]), [1])


func test_katilda() -> void:
	var e := _game()
	var chief := Play.put(e, db, 0, BF, "Katilda, Dawnhart Prime")
	chief.entered_turn = 1
	_quiet(e)
	var lent: Array = e.layers.abilities_for(e.state, chief).filter(func(a: Ability) -> bool: return IrLoader.is_mana_ability(a))
	assert_eq(lent.size(), 1)
	var act := GameAction.new()
	act.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	act.player_id = 0
	act.object_id = chief.object_id
	act.ability_id = (lent[0] as Ability).ability_id
	assert_true(e.submit(act).ok)
	assert_eq(_pool(e)[0] + _pool(e)[4], 1)


func test_stillness_in_motion() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Stillness in Motion")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	while e.state.zones.get_zone(LIBRARY, 0).object_ids.size() > 3:
		e.state.zones.move(e.state.zones.get_zone(LIBRARY, 0).object_ids[0], GRAVEYARD, 0)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([_in(e, EXILE, 0, ["Stillness in Motion"]), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [[1], 4], "five put back, one drawn")


func test_repeated_reverberation() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Repeated Reverberation")
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 34)
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 32, "only the next one")


func test_jaya() -> void:
	var e := _game()
	var jaya := _level(e, "Jaya, Fiery Negotiator", 4)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var foe := Play.put(e, db, 1, BF, "Typhoid Rats")
	_quiet(e)
	_use(e, jaya, 2, [foe.object_id])
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.END_COMBAT), "")
	assert_eq(_have(e, 1, ["Typhoid Rats"]), [0])


func test_cultural_exchange() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Cultural Exchange", [ME, FACE])
	assert_true([_have(e, 0, ["Grizzly Bears", "Hill Giant"]), _have(e, 1, ["Grizzly Bears", "Hill Giant"])] in [[[0, 1], [1, 0]], [[1, 0], [0, 1]]])


func test_call_of_risky_move() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Risky Move")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([_have(e, 0, ["Risky Move"]), _have(e, 1, ["Risky Move"])], [[0], [1]])
