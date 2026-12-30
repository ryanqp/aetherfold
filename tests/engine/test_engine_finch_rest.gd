@tool
extends McpTestSuite
## The rules of FinchWords and FinchEffects on real cards, fourth part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Agitator Ant", "Atemsis, All-Seeing", "Boros Battleshaper", "Captivating Glance", "Chorus of the Conclave", "Corpse Dance", "Crosis, the Purger", "Decoy Gambit",
	"Feint", "Friendly Fire", "Gollum, Obsessed Stalker", "Imodane, the Pyrohammer", "Kambal, Profiteering Mayor", "Loading Zone", "Mind Grind", "Multiclass Baldric",
	"Orvar, the All-Form", "Pollen Remedy", "Rohgahh of Kher Keep", "Silhouette", "Stensian Sanguinist", "Taigam, Master Opportunist", "The Peregrine Dynamo",
	"Undercellar Sweep", "When We Were Young", "Zur, Eternal Schemer", "Arlinn, the Pack's Hope // Arlinn, the Moon's Fury",
	"Ajani, Nacatl Pariah // Ajani, Nacatl Avenger", "Ajani, Nacatl Pariah", "Atomic Microsizer", "Brood Birthing", "Catacomb Dragon", "Chrome Replicator",
	"Counterbalance", "Curse of Bounty", "Dermoplasm", "Festering Newt", "Friendly Rivalry", "Graf Rats", "Urza, Lord Protector", "Incinerator of the Guilty",
	"Kaya, Bane of the Dead", "March from Velis Vel", "Minsc & Boo, Timeless Heroes", "Nelly Borca, Impulsive Accuser", "Otharri, Suns' Glory", "Power Surge",
	"Scattering Stroke", "Sorcerer Class", "Study the Classics", "Teferi's Realm", "The Wise Mothman", "Wiitigo"]
const BODIES := [
	"Hill Giant", "Island", "Shock", "Grizzly Bears", "Serra Angel", "Colossal Dreadmaw", "Lightning Bolt", "Raise the Alarm", "Swamp", "Lifelink", "Elvish Visionary",
	"Prodigal Sorcerer", "Soul Warden", "Goblin Piker", "Giant Growth", "Pyroclasm", "Captain Sisay", "Ornithopter", "Phyrexian Arena", "Plains", "Savannah Lions",
	"Willbender", "Bogbrew Witch", "Midnight Scavengers", "Chittering Host", "The Mightstone and Weakstone", "Urza, Planeswalker", "Slippery Bogle", "Murder",
	"Simic Guildgate", "Mental Note", "Mountain", "Forest"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_finch_rest"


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


func test_agitator_ant() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Agitator Ant")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_plus(foe), 2, "the only one they could pick")
	assert_true(not foe.goaded_by.is_empty(), "and it's goaded")


func test_atemsis() -> void:
	for n in [5, 6]:
		var e := _game()
		var sphinx := Play.put(e, db, 0, BF, "Atemsis, All-Seeing")
		_quiet(e)
		## (mana values 0, 1, 2, 4, 5 and 6)
		for card in ["Island", "Shock", "Grizzly Bears", "Hill Giant", "Serra Angel", "Colossal Dreadmaw"].slice(0, n):
			Play.put(e, db, 0, HAND, card)
		assert_eq(Play.combat(e, [sphinx]), "")
		assert_eq(_them(e).lost, n == 6, "%d mana values" % n)


func test_boros_battleshaper() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Boros Battleshaper")
	var a := Play.put(e, db, 1, BF, "Hill Giant")
	var b := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	var asked := []
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT, func(d: PlayerDecision) -> Variant:
		asked.append(1)
		return a.object_id if asked.size() == 1 else b.object_id)
	assert_eq([e._can_block(b.object_id, 1), e._can_block(a.object_id, 1)], [false, true], str(asked))


func test_captivating_glance() -> void:
	for win in [true, false]:
		var e := _game()
		var foe := Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		_cast(e, "Captivating Glance", [foe.object_id])
		Play.put(e, db, 0, LIBRARY, "Colossal Dreadmaw" if win else "Island")
		Play.put(e, db, 1, LIBRARY, "Shock")
		Play.to_step(e, EngineEnums.Step.END)
		Play.resolve(e)
		assert_eq(foe.controller_id, 0 if win else 1, "won: %s" % win)


func test_chorus_of_the_conclave() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Chorus of the Conclave")
	_quiet(e)
	_cast(e, "Grizzly Bears", [], {"fed": 3})
	assert_eq(_pt(e, Play.on_battlefield(e, 0, "Grizzly Bears")), [5, 5])


func test_corpse_dance() -> void:
	var e := _game()
	_quiet(e)
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 0, GRAVEYARD, "Shock")
	_cast(e, "Corpse Dance")
	var back := Play.on_battlefield(e, 0, "Hill Giant")
	assert_true(back != null and e.has_keyword(back, "Haste"), "the top creature card")
	assert_eq(_have(e, 0, ["Serra Angel"]), [0])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Hill Giant"]), _in(e, EXILE, 0, ["Hill Giant"])], [[0], [1]])


func test_crosis() -> void:
	var e := _game()
	var drake := Play.put(e, db, 0, BF, "Crosis, the Purger")
	_quiet(e)
	for card in ["Shock", "Hill Giant", "Grizzly Bears"]:
		Play.put(e, db, 1, HAND, card)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [drake], {}, EngineEnums.Step.END_COMBAT, _say(["Red"])), "")
	assert_eq(_in(e, HAND, 1, ["Shock", "Hill Giant", "Grizzly Bears"]), [0, 0, 1])


func test_decoy_gambit() -> void:
	var e := _game()
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	var held := Play.hand(e, 0)
	_cast(e, "Decoy Gambit", [foe.object_id])
	var drawn := Play.hand(e, 0) - held
	assert_eq(_in(e, HAND, 1, ["Hill Giant"]), [1 - drawn], "one or the other")


func test_feint() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_true(_block(e, {bear: foe}))
	_meanwhile(e, "Feint", [bear.object_id])
	assert_true(foe.tapped)
	Play.to_step(e, EngineEnums.Step.END_COMBAT)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), foe.damage_marked, Play.life(e, 1)], [[1], 0, 40])


func test_friendly_fire() -> void:
	var e := _game()
	var foe := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	Play.put(e, db, 1, HAND, "Hill Giant")
	_cast(e, "Friendly Fire", [foe.object_id])
	assert_eq([foe.damage_marked, Play.life(e, 1), Play.hand(e, 1)], [4, 36, 1])


func test_gollum() -> void:
	var e := _game()
	var sneak := Play.put(e, db, 0, BF, "Gollum, Obsessed Stalker")
	_quiet(e)
	e.gain_life(0, 3)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 40, "never hit")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [sneak]), "")
	assert_eq(Play.life(e, 1), 39)
	e.gain_life(0, 5)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 34)


func test_imodane() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Imodane, the Pyrohammer")
	var foe := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Lightning Bolt", [foe.object_id])
	assert_eq(Play.life(e, 1), 37)
	_cast(e, "Lightning Bolt", [FACE])
	assert_eq(Play.life(e, 1), 34, "a player isn't a creature")


func test_kambal() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Kambal, Profiteering Mayor")
	_quiet(e)
	_they_cast(e, "Raise the Alarm")
	assert_eq([Play.tokens(e, 1), Play.tokens(e, 0), Play.life(e, 0), Play.life(e, 1)], [2, 2, 41, 39])
	assert_true(_token(e, 0).tapped)
	_they_cast(e, "Raise the Alarm")
	assert_eq([Play.tokens(e, 1), Play.tokens(e, 0)], [4, 2], "once each turn")


func test_loading_zone() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Loading Zone")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	e.add_counters(bear, "+1/+1", 2, 0)
	e.add_counters(foe, "+1/+1", 2, 0)
	assert_eq([_plus(bear), _plus(foe)], [4, 2])


func test_mind_grind() -> void:
	var e := _game()
	_quiet(e)
	_stack(e, 1, ["Shock", "Island", "Hill Giant", "Swamp", "Grizzly Bears"])
	_cast(e, "Mind Grind", [], {"x": 2})
	assert_eq(_in(e, GRAVEYARD, 1, ["Shock", "Island", "Hill Giant", "Swamp", "Grizzly Bears"]), [1, 1, 1, 1, 0])
	e = _game()
	_quiet(e)
	assert_true(not Play.cast(e, 0, Play.put(e, db, 0, HAND, "Mind Grind"), [], {"x": 0}).ok, "X can't be 0")


func test_multiclass_baldric() -> void:
	var e := _game()
	var belt := Play.put(e, db, 0, BF, "Multiclass Baldric")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	belt.attached_to = bear.object_id
	_quiet(e)
	var worn := func() -> Array: return ["Lifelink", "Deathtouch", "Haste", "Flying"].filter(func(k: String) -> bool: return e.has_keyword(bear, k))
	assert_eq(worn.call(), [])
	Play.put(e, db, 0, BF, "Elvish Visionary")
	Play.put(e, db, 0, BF, "Prodigal Sorcerer")
	assert_eq(worn.call(), ["Flying"], "a Wizard")
	Play.put(e, db, 0, BF, "Soul Warden")
	Play.put(e, db, 0, BF, "Goblin Piker")
	assert_eq(worn.call(), ["Lifelink", "Haste", "Flying"], "a Cleric and a Warrior")
	_they_cast(e, "Shock", [bear.object_id])
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [0], "three of the party")


func test_orvar() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Orvar, the All-Form")
	var angel := Play.put(e, db, 0, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Giant Growth", [angel.object_id])
	assert_eq(_have(e, 0, ["Serra Angel"]), [2])


func test_pollen_remedy() -> void:
	for kicked in [false, true]:
		var e := _game()
		var bear := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
		_quiet(e)
		_cast(e, "Pollen Remedy", [], {"kicks": 1} if kicked else {})
		for _i in 2:
			_they_cast(e, "Lightning Bolt", [ME])
			_they_cast(e, "Lightning Bolt", [bear.object_id])
		assert_eq(40 - Play.life(e, 0) + (bear.damage_marked if bear.zone == BF else 6), 6 if kicked else 9, "kicked: %s" % kicked)


func test_rohgahh() -> void:
	for pay in [true, false]:
		var e := _game()
		var boss := Play.put(e, db, 0, BF, "Rohgahh of Kher Keep")
		_quiet(e)
		e.interactive_seats = [0]
		Play.to_step(e, EngineEnums.Step.UPKEEP)
		_next_turn(e, EngineEnums.Step.UPKEEP, func(_d: PlayerDecision) -> Variant: return true if pay else false)
		Play.resolve(e, func(_d: PlayerDecision) -> Variant: return true if pay else false)
		assert_eq([boss.controller_id, boss.tapped], [0, false] if pay else [1, true], "paid: %s" % pay)


func test_silhouette() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Silhouette", [bear.object_id])
	_they_cast(e, "Lightning Bolt", [bear.object_id])
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [1], "aimed at it")
	_cast(e, "Pyroclasm")
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [0], "not aimed at it")


func test_stensian_sanguinist() -> void:
	var e := _game()
	var vamp := Play.put(e, db, 0, BF, "Stensian Sanguinist")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	var said := func(d: PlayerDecision) -> Variant: return bear.object_id if d.candidates.has(bear.object_id) else null
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.DECLARE_ATTACKERS, said), "")
	Play.resolve(e, said)
	assert_true(e.has_keyword(bear, "Deathtouch"))
	assert_true(not bool(vamp.marks.get("prepared", false)))
	Play.to_step(e, EngineEnums.Step.END_COMBAT)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), bool(vamp.marks.get("prepared", false))], [38, true])


func test_taigam() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Taigam, Master Opportunist")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	_cast(e, "Lightning Bolt", [FACE])
	assert_eq([Play.life(e, 1), _in(e, EXILE, 0, ["Lightning Bolt"]), _in(e, GRAVEYARD, 0, ["Lightning Bolt"])], [35, [1], [0]], "only the copy hits")
	var out: GameObject = e.state.objects[e.state.zones.get_zone(EXILE, 0).object_ids[0]]
	assert_eq(int(out.counters.get("time", 0)), 4)


func test_peregrine_dynamo() -> void:
	var e := _game()
	var bot := Play.put(e, db, 0, BF, "The Peregrine Dynamo")
	var ruler := Play.put(e, db, 0, BF, "Captain Sisay")
	ruler.entered_turn = 1
	var visitor := Play.put(e, db, 0, BF, "Prodigal Sorcerer")
	visitor.entered_turn = 1
	_quiet(e)
	Play.put(e, db, 0, LIBRARY, "Crosis, the Purger")
	Play.put(e, db, 0, LIBRARY, "Atemsis, All-Seeing")
	var r := Play.activate(e, 0, ruler, Play.ability(ruler, &"ACTIVATED", 0))
	assert_true(r.ok, r.error)
	var it: StackEntry = (e.state.stack as MagicStack).entries[-1]
	_use(e, bot, 0, [it.stack_id])
	assert_eq(_in(e, HAND, 0, ["Crosis, the Purger", "Atemsis, All-Seeing"]), [1, 1], "searched twice")


func test_undercellar_sweep() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Undercellar Sweep")
	assert_eq(e.state.initiative_id, 0)
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq([Play.tokens(e, 0) >= 2, Play.life(e, 1)], [true, 36])
	e = _game()
	Play.put(e, db, 0, BF, "Undercellar Sweep")
	bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq([Play.tokens(e, 0), Play.life(e, 1)], [0, 38], "nobody has it")


func test_when_we_were_young() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "When We Were Young", [a.object_id, b.object_id])
	assert_eq([_pt(e, a), _pt(e, b), e.has_keyword(a, "Lifelink")], [[4, 4], [5, 5], false])
	Play.put(e, db, 0, BF, "Ornithopter")
	Play.put(e, db, 0, BF, "Phyrexian Arena")
	Play.lands(e, db, 0, "Plains", 4)
	_cast(e, "When We Were Young", [a.object_id, b.object_id])
	assert_eq([_pt(e, a), _pt(e, b), e.has_keyword(a, "Lifelink"), e.has_keyword(b, "Lifelink")], [[6, 6], [7, 7], true, true])


func test_zur() -> void:
	var e := _game()
	var mage := Play.put(e, db, 0, BF, "Zur, Eternal Schemer")
	var arena := Play.put(e, db, 0, BF, "Phyrexian Arena")
	_quiet(e)
	_use(e, mage, 0, [arena.object_id])
	assert_eq([_pt(e, arena), e.is_creature_now(arena), _is(arena, {"type": "enchantment"}), e.has_keyword(arena, "Lifelink"), e.has_keyword(arena, "Hexproof")], [[3, 3], true, true, true, true])
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_true(e.is_creature_now(arena), "for good")


func test_arlinn() -> void:
	var e := _game()
	var wolf := _level(e, "Arlinn, the Pack's Hope // Arlinn, the Moon's Fury", 4)
	_quiet(e)
	_use(e, wolf, 0)
	assert_eq(int(wolf.counters["loyalty"]), 5)
	_cast(e, "Grizzly Bears")
	assert_eq(_pt(e, Play.on_battlefield(e, 0, "Grizzly Bears")), [3, 3])
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	e.priority.give(e.state, 0)
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Hill Giant"))
	assert_true(r.ok, "in their turn: %s" % r.error)


func test_ajani() -> void:
	var e := _game()
	var cat := Play.put(e, db, 0, BF, "Ajani, Nacatl Pariah // Ajani, Nacatl Avenger")
	_quiet(e)
	var pal := Play.put(e, db, 0, BF, "Savannah Lions")
	e.interactive_seats = [0]
	_they_cast(e, "Shock", [pal.object_id])
	var walker := Play.on_battlefield(e, 0, "Ajani, Nacatl Avenger")
	assert_true(walker != null, "exiled and back: %s" % str(_in(e, EXILE, 0, ["Ajani, Nacatl Pariah"])))
	if walker == null:
		return
	assert_eq(int(walker.counters.get("loyalty", 0)), 3)
	Play.put(e, db, 0, BF, "Goblin Piker")
	_use(e, walker, 1, [], {}, func(d: PlayerDecision) -> Variant: return FACE if d.candidates.has(FACE) else null)
	assert_eq([Play.tokens(e, 0), Play.life(e, 1)], [1, 38], "a red permanent and two creatures")
	assert_true(cat != walker)


func test_atomic_microsizer() -> void:
	var e := _game()
	var ray := Play.put(e, db, 0, BF, "Atomic Microsizer")
	var bear := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	ray.attached_to = bear.object_id
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(_pt(e, bear), [7, 6])
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.DECLARE_ATTACKERS, func(d: PlayerDecision) -> Variant: return bear.object_id if d.candidates.has(bear.object_id) else null), "")
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return bear.object_id if d.candidates.has(bear.object_id) else null)
	assert_eq(_pt(e, bear), [2, 1])


func test_brood_birthing() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Brood Birthing")
	assert_eq(Play.tokens(e, 0), 1)
	_cast(e, "Brood Birthing")
	assert_eq(Play.tokens(e, 0), 4)
	_tap_for(e, _token(e, 0))
	assert_eq([Play.tokens(e, 0), _pool(e)[5]], [3, 1])


func test_catacomb_dragon() -> void:
	var e := _game()
	var drake := Play.put(e, db, 0, BF, "Catacomb Dragon")
	var foe := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	assert_eq(Play.combat(e, [drake], {drake: foe}), "")
	assert_eq([drake.damage_marked, _have(e, 1, ["Serra Angel"])], [2, [0]], "4/4 against 2/4")


func test_chrome_replicator() -> void:
	for same in [true, false]:
		var e := _game()
		Play.put(e, db, 0, BF, "Grizzly Bears")
		Play.put(e, db, 0, BF, "Grizzly Bears" if same else "Hill Giant")
		_quiet(e)
		_cast(e, "Chrome Replicator")
		assert_eq(Play.tokens(e, 0), 1 if same else 0)


func test_counterbalance() -> void:
	for top in ["Island", "Savannah Lions"]:
		var e := _game()
		Play.put(e, db, 0, BF, "Counterbalance")
		_quiet(e)
		Play.put(e, db, 0, LIBRARY, top)
		_they_cast(e, "Lightning Bolt", [ME])
		assert_eq(Play.life(e, 0), 40 if top == "Savannah Lions" else 37, top)


func test_curse_of_bounty() -> void:
	var e := _game()
	var jinx := Play.put(e, db, 0, BF, "Curse of Bounty")
	jinx.attached_to = FACE
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var idle := Play.put(e, db, 0, BF, "Hill Giant")
	idle.tapped = true
	var theirs := Play.put(e, db, 1, BF, "Hill Giant")
	theirs.tapped = true
	_quiet(e)
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq([idle.tapped, bear.tapped, theirs.tapped], [false, false, true])


func test_dermoplasm() -> void:
	var e := _game()
	_quiet(e)
	Play.put(e, db, 0, HAND, "Willbender")
	Play.put(e, db, 0, HAND, "Serra Angel")
	var blob := _face_down(e, "Dermoplasm", "morph")
	_act(e, blob, "turn_up")
	assert_eq([_have(e, 0, ["Willbender", "Dermoplasm", "Serra Angel"]), _in(e, HAND, 0, ["Dermoplasm", "Serra Angel"])], [[1, 0, 0], [1, 1]])


func test_festering_newt() -> void:
	for witch in [false, true]:
		var e := _game()
		var newt := Play.put(e, db, 0, BF, "Festering Newt")
		var foe := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
		if witch:
			Play.put(e, db, 0, BF, "Bogbrew Witch")
		_quiet(e)
		_they_cast(e, "Shock", [newt.object_id])
		assert_eq(_pt(e, foe), [2, 2] if witch else [5, 5])


func test_friendly_rivalry() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var hero := Play.put(e, db, 0, BF, "Imodane, the Pyrohammer")
	var foe := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Friendly Rivalry", [bear.object_id, hero.object_id, foe.object_id])
	assert_eq(_have(e, 1, ["Colossal Dreadmaw"]), [0], "two and four")


func test_graf_rats() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Graf Rats")
	Play.put(e, db, 0, BF, "Midnight Scavengers")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Graf Rats", "Midnight Scavengers", "Chittering Host"]), [0, 0, 1])


func test_urza_lord_protector() -> void:
	var e := _game()
	var lord := Play.put(e, db, 0, BF, "Urza, Lord Protector")
	Play.put(e, db, 0, BF, "The Mightstone and Weakstone")
	_quiet(e)
	_use(e, lord, 0)
	assert_eq(_have(e, 0, ["Urza, Lord Protector", "The Mightstone and Weakstone", "Urza, Planeswalker"]), [0, 0, 1])


func test_incinerator_of_the_guilty() -> void:
	var e := _game()
	var drake := Play.put(e, db, 0, BF, "Incinerator of the Guilty")
	Play.put(e, db, 1, BF, "Hill Giant")
	var big := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	big.tapped = true
	var own := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [drake], {}, EngineEnums.Step.END_COMBAT, _say(["Serra Angel"])), "")
	assert_eq([Play.life(e, 1), _in(e, EXILE, 0, ["Serra Angel"]), _have(e, 1, ["Hill Giant"]), big.damage_marked, own.damage_marked], [34, [1], [0], 5, 0])


func test_kaya() -> void:
	var e := _game()
	var kaya := _level(e, "Kaya, Bane of the Dead", 7)
	var foe := Play.put(e, db, 1, BF, "Slippery Bogle")
	_quiet(e)
	_cast(e, "Murder", [foe.object_id])
	assert_eq(_have(e, 1, ["Slippery Bogle"]), [0], "hexproof doesn't help")
	foe = Play.put(e, db, 1, BF, "Slippery Bogle")
	_use(e, kaya, 0, [foe.object_id])
	assert_eq([_in(e, EXILE, 1, ["Slippery Bogle"]), int(kaya.counters["loyalty"])], [[1], 4])


func test_march_from_velis_vel() -> void:
	var e := _game()
	var angel := Play.put(e, db, 0, BF, "Serra Angel")
	for _i in 2:
		Play.put(e, db, 0, BF, "Simic Guildgate")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "March from Velis Vel", [angel.object_id], {}, _say(["Gate"]))
	assert_eq(_have(e, 0, ["Serra Angel", "Simic Guildgate"]), [3, 0])
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(_have(e, 0, ["Serra Angel", "Simic Guildgate"]), [1, 2])


func test_minsc_and_boo() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Minsc & Boo, Timeless Heroes")
	var boo := _token(e, 0)
	assert_eq([Play.tokens(e, 0), _pt(e, boo), e.has_keyword(boo, "Haste")], [1, [1, 1], true])
	var pair := Play.on_battlefield(e, 0, "Minsc & Boo, Timeless Heroes")
	_use(e, pair, 0, [boo.object_id])
	assert_eq([_pt(e, boo), int(pair.counters["loyalty"])], [[4, 4], 4])
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	e.interactive_seats = [0]
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, func(_d: PlayerDecision) -> Variant: return false)
	assert_eq(Play.tokens(e, 0), 1, "no second Boo wanted")
	var held := Play.hand(e, 0)
	var hits := 4
	_use(e, pair, 1, [], {}, func(d: PlayerDecision) -> Variant: return FACE if d.candidates.has(FACE) else null)
	assert_eq([Play.life(e, 1), Play.hand(e, 0) - held], [40 - hits, hits], "a Hamster")


func test_nelly_borca() -> void:
	var e := _game()
	var spy := Play.put(e, db, 0, BF, "Nelly Borca, Impulsive Accuser")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [spy]), "")
	assert_eq([foe.suspected, not foe.goaded_by.is_empty(), e._can_block(foe.object_id, 1)], [true, true, false])


func test_otharri() -> void:
	var e := _game()
	var sun := Play.put(e, db, 0, BF, "Otharri, Suns' Glory")
	_me(e).experience = 1
	_quiet(e)
	assert_eq(Play.combat(e, [sun]), "")
	assert_eq([Play.tokens(e, 0), Play.life(e, 1), Play.life(e, 0), _me(e).experience], [2, 33, 43, 2])
	_they_cast(e, "Murder", [sun.object_id])
	_token(e, 0).tapped = false
	var card: GameObject = e.state.objects[e.state.zones.get_zone(GRAVEYARD, 0).object_ids[0]]
	_use(e, card, 0)
	var back := Play.on_battlefield(e, 0, "Otharri, Suns' Glory")
	assert_true(back != null and back.tapped)


func test_power_surge() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Power Surge")
	_quiet(e)
	var idle: int = e.state.zones.get_zone(BF).object_ids.filter(func(id: int) -> bool:
		var o: GameObject = e.state.objects[id]
		return o.controller_id == 1 and not o.tapped and _is(o, {"type": "land"})).size()
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 40 - idle)


func test_scattering_stroke() -> void:
	var e := _game()
	_quiet(e)
	Play.put(e, db, 0, LIBRARY, "Colossal Dreadmaw")
	Play.put(e, db, 1, LIBRARY, "Shock")
	var spell := _they_start(e, "Hill Giant") if false else 0
	assert_eq(spell, 0)
	var bolt := _they_start(e, "Lightning Bolt", [ME])
	_cast(e, "Scattering Stroke", [bolt])
	assert_eq([Play.life(e, 0), _in(e, GRAVEYARD, 1, ["Lightning Bolt"])], [40, [1]])
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	Play.resolve(e)
	assert_eq(_pool(e)[5], 1, "a Bolt's mana value")


func test_sorcerer_class() -> void:
	var e := _game()
	_quiet(e)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	bear.entered_turn = 1
	var held := Play.hand(e, 0)
	_cast(e, "Sorcerer Class")
	assert_eq(Play.hand(e, 0) - held, 0, "two in, two out")
	var book := Play.on_battlefield(e, 0, "Sorcerer Class")
	_use(e, book, 0)
	assert_eq(int(book.counters.get("level", 0)), 1)
	assert_eq(e.layers.abilities_for(e.state, bear).filter(func(a: Ability) -> bool: return a.kind == &"MANA").size(), 1)
	_use(e, book, 1)
	_cast(e, "Shock", [FACE])
	var after := Play.life(e, 1)
	_cast(e, "Shock", [FACE])
	assert_eq([after, Play.life(e, 1)], [37, 33], "one, then two more")


func test_study_the_classics() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	bear.counters["+1/+1"] = 2
	_quiet(e)
	_cast(e, "Study the Classics", [bear.object_id])
	assert_eq([_plus(bear), Play.life(e, 0)], [6, 46])


func test_teferis_realm() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Teferi's Realm")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP, _say(["Creature", "creature"]))
	Play.resolve(e, _say(["Creature", "creature"]))
	assert_true(foe.phased_out, "every creature")
	assert_true(bear.phased_out)


func test_wise_mothman() -> void:
	var e := _game()
	var moth := Play.put(e, db, 0, BF, "The Wise Mothman")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_stack(e, 0, ["Shock", "Island", "Hill Giant"])
	e.interactive_seats = [0]
	var seen := []
	_cast(e, "Mental Note", [], {}, func(d: PlayerDecision) -> Variant:
		for id in [moth.object_id, bear.object_id]:
			if d.candidates.has(id) and not seen.has(id):
				seen.append(id)
				return id
		return null)
	assert_eq([_plus(moth), _plus(bear)], [1, 0] if seen.size() < 2 else [1, 1], "as many targets as nonland cards")
	assert_eq(seen.size(), 1, "Shock and an Island")


func test_wiitigo() -> void:
	for fight in [true, false]:
		var e := _game()
		_quiet(e)
		_cast(e, "Wiitigo")
		var yeti := Play.on_battlefield(e, 0, "Wiitigo")
		assert_eq(_pt(e, yeti), [6, 6])
		var foe := Play.put(e, db, 1, BF, "Savannah Lions")
		foe.entered_turn = 1
		Play.to_step(e, EngineEnums.Step.UPKEEP)
		if fight:
			assert_eq(Play.combat(e, [foe], {foe: yeti}), "")
		_next_turn(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		assert_eq(_plus(yeti), 7 if fight else 5, "blocked: %s" % fight)
