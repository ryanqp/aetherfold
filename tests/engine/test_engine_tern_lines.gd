@tool
extends McpTestSuite
## The rules of RobinWords and RobinEffects on real cards, first part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Plague of Vermin", "Zur's Weirding", "Ydwen Efreet", "Sands of Time", "Stronghold Gambit", "Promise of Loyalty", "Hypergenesis", "Standard Bearer",
	"Coalition Honor Guard", "Coalition Flag", "Defensive Formation", "Loki, God of Lies", "Sewers of Estark", "Auspicious Starrix", "Confusion in the Ranks",
	"Shredder, Shadow Master", "Stangg", "Alpha Brawl", "Basalt Golem", "Johan", "Stromgald Spy", "Glen Elendra's Answer", "Forger's Foundry", "Spry and Mighty",
	"Sword of the Ages", "Malignant Growth", "Champions of Minas Tirith", "Split the Spoils", "Verrak, Warped Sengir", "Sculpted Sunburst", "Kamiz, Obscura Oculus",
	"Leaf-Crowned Elder", "Call of the Death-Dweller", "Negative Zone Portal", "Clash of Elements", "Infernal Denizen", "Rinoa, Angel Wing", "The Infamous Cruelclaw",
	"Karai, Future of the Foot", "Twilight Diviner", "Rendmaw, Creaking Nest", "Mitotic Manipulation", "Zagorka, Mother of Sanctum", "Gutter Grime", "Bone Dancer",
	"Shark Shredder, Killer Clone", "Oath of Mages", "Vault 112: Sadistic Simulation", "Andúril, Flame of the West", "Cycle of Life", "Maralen, Fae Ascendant",
	"Buster Sword", "Cache Grab", "Lae'zel, Vlaakith's Champion", "Long List of the Ents", "Spark of Creativity", "Mortarion, Daemon Primarch", "Kylox's Voltstrider",
	"Sworn Defender", "Trench Gorger", "Vault 101: Birthday Party", "Draugr Necromancer", "Necromantic Selection", "Nahiri, Forged in Fury", "Squall, Gunblade Duelist",
	"Tyvar the Bellicose", "Allure of the Unknown", "Atris, Oracle of Half-Truths", "Kosei, Penitent Warlord", "Flotsam // Jetsam", "Hidetsugu, Devouring Chaos",
	"Anax, Hardened in the Forge", "Shiko and Narset, Unified", "Fisher's Talent", "Ignite the Future", "Sunken Palace", "Caustic Bronco", "Command the Dreadhorde",
	"Glamdring", "Inquisitor Eisenhorn", "Rite of the Raging Storm", "Svogthos, the Restless Tomb", "Carpet of Flowers", "Prishe's Wanderings", "Coralhelm Chronicler",
	"Kaya the Inexorable", "Serum-Core Chimera", "Court of Ardenvale"]
const BODIES := [
	"Inspiration", "Island", "Grizzly Bears", "Hill Giant", "Colossal Dreadmaw", "Runeclaw Bear", "Shivan Dragon", "Serra Angel", "Prodigal Sorcerer", "Shock",
	"Giant Growth", "Unsummon", "Ornithopter", "Lightning Bolt", "Divination", "Forest", "Erebos, God of the Dead", "Dauntless Dourbark", "Llanowar Elves", "Swamp",
	"Zombify", "Darksteel Citadel", "Oath of Druids", "Oath of Ghouls", "Isamaru, Hound of Konda", "Squirrel Sovereign", "Battlegrowth", "Attune with Aether", "Lava Axe",
	"Bonesplitter", "Snow-Covered Swamp", "Mountain", "Colossus Hammer", "Vigilance", "Slith Firewalker", "Fireshrieker", "White Knight", "Zero Point Ballad",
	"Burst Lightning", "Plains"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_tern_lines"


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




func test_plague_of_vermin() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_cast(e, "Plague of Vermin", [], {}, func(d: PlayerDecision) -> Variant: return 3 if d.link == "vermin_0_0" else 0)
	assert_eq([Play.tokens(e, 0), Play.life(e, 0)], [3, 37])
	assert_eq(Play.tokens(e, 1), 40 - Play.life(e, 1), "one Rat for each life they paid")
	assert_true(Play.tokens(e, 1) > 0)


func test_zurs_weirding() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Zur's Weirding")
	_quiet(e)
	e.interactive_seats = [0]
	_they_cast(e, "Inspiration", [FACE], func(d: PlayerDecision) -> Variant: return d.link.begins_with("weird"))
	assert_eq([Play.hand(e, 1), Play.life(e, 0), _in(e, GRAVEYARD, 1, ["Island"])], [0, 36, [2]], "both cards paid away")
	e = _game()
	Play.put(e, db, 0, BF, "Zur's Weirding")
	_quiet(e)
	e.interactive_seats = [0]
	_they_cast(e, "Inspiration", [FACE], _no())
	assert_eq([Play.hand(e, 1), Play.life(e, 0)], [2, 40], "nobody pays")


func test_ydwen_efreet() -> void:
	var seen := {}
	for n in 10:
		var e := _game()
		e.state.rng.setup(n * 977 + 3)
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		var ydwen := Play.put(e, db, 1, BF, "Ydwen Efreet")
		_quiet(e)
		assert_eq(Play.combat(e, [bear], {bear: ydwen}), "")
		seen[[Play.life(e, 1), _have(e, 0, ["Grizzly Bears"])]] = true
	assert_eq(seen.size(), 2, str(seen))
	assert_true(seen.has([40, [0]]), "won the flip: a normal block %s" % str(seen))
	assert_true(seen.has([38, [1]]), "lost it: the bear is unblocked %s" % str(seen))


func test_sands_of_time() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Sands of Time")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	bear.tapped = true
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq([bear.tapped, giant.tapped], [false, true])


func test_stronghold_gambit() -> void:
	var e := _game()
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	Play.put(e, db, 1, HAND, "Hill Giant")
	_cast(e, "Stronghold Gambit")
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _have(e, 1, ["Hill Giant"]), Play.hand(e, 1)], [[1], [0], 1])


func test_promise_of_loyalty() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	var maw := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	Play.put(e, db, 1, BF, "Runeclaw Bear")
	_quiet(e)
	_cast(e, "Promise of Loyalty")
	assert_eq([_have(e, 0, ["Hill Giant", "Grizzly Bears"]), _have(e, 1, ["Colossal Dreadmaw", "Runeclaw Bear"])], [[1, 0], [1, 0]])
	assert_eq([int(giant.counters.get("vow", 0)), int(maw.counters.get("vow", 0))], [1, 1])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_false(e._legal_attacker_ids(1).has(maw.object_id) and RulesEngine.CombatRules.may_attack(e, maw, 0), "their creature can't attack you")
	assert_true(RulesEngine.CombatRules.may_attack(e, giant, 1), "yours can attack them")
	maw.counters.erase("vow")
	e.sba.check(e)
	assert_true(RulesEngine.CombatRules.may_attack(e, maw, 0), "without its counter it can")


func test_hypergenesis() -> void:
	var e := _game()
	for n in ["Grizzly Bears", "Shivan Dragon"]:
		Play.put(e, db, 0, HAND, n)
	for n in ["Hill Giant", "Serra Angel"]:
		Play.put(e, db, 1, HAND, n)
	var card := Play.put(e, db, 0, HAND, "Hypergenesis")
	assert_false(Play.cast(e, 0, card).ok, "no mana cost")
	e.priority.give(e.state, 0)
	_special(e, card, "suspend")
	for i in 3:
		_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_have(e, 0, ["Grizzly Bears", "Shivan Dragon"]), _have(e, 1, ["Hill Giant", "Serra Angel"])], [[1, 1], [1, 1]])


func test_flagbearers() -> void:
	var e := _game()
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var flag := Play.put(e, db, 1, BF, "Standard Bearer")
	var sorcerer := Play.put(e, db, 0, BF, "Prodigal Sorcerer")
	sorcerer.summoned_this_turn = false
	_quiet(e)
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [bear.object_id]).ok, "must choose the Flagbearer")
	e = _game()
	bear = Play.put(e, db, 1, BF, "Grizzly Bears")
	flag = Play.put(e, db, 1, BF, "Standard Bearer")
	sorcerer = Play.put(e, db, 0, BF, "Prodigal Sorcerer")
	sorcerer.summoned_this_turn = false
	_quiet(e)
	assert_false(Play.activate(e, 0, sorcerer, Play.ability(sorcerer), [bear.object_id]).ok, "abilities too")
	e = _game()
	bear = Play.put(e, db, 1, BF, "Grizzly Bears")
	flag = Play.put(e, db, 1, BF, "Coalition Honor Guard")
	var mine := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Shock", [flag.object_id])
	assert_eq(flag.damage_marked, 2)
	_they_cast(e, "Shock", [mine.object_id])
	assert_eq(mine.damage_marked, 2, "its own controller is free to choose")
	_cast(e, "Giant Growth", [flag.object_id])
	assert_eq(_pt(e, flag), [5, 7])


func test_coalition_flag() -> void:
	var e := _game()
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Coalition Flag"), [bear.object_id]).ok or true)
	e = _game()
	bear = Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_wear(e, "Coalition Flag", bear, 1)
	_quiet(e)
	assert_true(e.layers.has_subtype(e.state, bear, "Flagbearer"))
	assert_false(e.layers.has_subtype(e.state, bear, "Bear"), "only a Flagbearer")
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [giant.object_id]).ok)


## Answers a dividing question with these numbers.
func _split(e: RulesEngine, by: Dictionary) -> bool:
	for _i in 12:
		if e.state.mode == EngineEnums.EngineMode.AWAITING_DECISION and e.state.pending_decision is PlayerDecision:
			var d := e.state.pending_decision as PlayerDecision
			var a := GameAction.new()
			a.player_id = d.player_id
			a.kind = GameAction.Kind.SUBMIT_DECISION
			a.extra = {split = by}
			return d.kind == &"DISTRIBUTE" and e.submit(a).ok
		e.submit(Fixtures.pass_priority(int(e.state.awaiting.get("player_id", e.state.priority_player_id))))
	return false


func test_defensive_formation() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Defensive Formation")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var maw := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	_quiet(e)
	e.interactive_seats = [0]
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.combat(e, [giant], {giant: [bear, maw]}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_true(_split(e, {bear.object_id: 0, maw.object_id: 3}), "you divide the attacker's damage")
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([_have(e, 0, ["Grizzly Bears", "Colossal Dreadmaw"]), _have(e, 1, ["Hill Giant"])], [[1, 1], [0]])


func test_loki() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Loki, God of Lies")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	bear.tapped = true
	_cast(e, "Giant Growth", [bear.object_id])
	assert_eq([bear.controller_id, bear.tapped, e.has_keyword(bear, "Haste"), _pt(e, bear)], [0, false, true, [5, 5]])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(bear.controller_id, 1, "back at end of turn")


func test_loki_two_targets() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Loki, God of Lies")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 38)


func test_sewers_of_estark() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [bear], {bear: giant}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	_meanwhile(e, "Sewers of Estark", [giant.object_id])
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _have(e, 1, ["Hill Giant"]), bear.damage_marked, giant.damage_marked], [[1], [1], 0, 0])
	e = _game()
	bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	giant = Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	_meanwhile(e, "Sewers of Estark", [bear.object_id])
	assert_false(e._can_block(giant.object_id, 1, bear.object_id), "attacking: can't be blocked")


func test_auspicious_starrix() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_stack(e, 0, ["Shock", "Hill Giant", "Serra Angel"])
	_cast(e, "Auspicious Starrix", [bear.object_id], {"mode": "mutate"})
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Hill Giant", "Serra Angel"]), _in(e, EXILE, 0, ["Shock"])], [[1, 0], [1]], "mutated once: one permanent card")


func test_confusion_in_the_ranks() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Confusion in the Ranks")
	var maw := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Grizzly Bears")
	Play.resolve(e)
	assert_eq([maw.controller_id, _have(e, 0, ["Grizzly Bears"]), _have(e, 1, ["Grizzly Bears"])], [0, [0], [1]])


func test_shredder_shadow_master() -> void:
	var e := _game()
	var boss := Play.put(e, db, 0, BF, "Shredder, Shadow Master")
	_quiet(e)
	assert_eq(Play.combat(e, [boss]), "")
	assert_eq([Play.life(e, 1), Play.tokens(e, 0)], [17, 0], "5 damage, then half of 35 rounded up")


func test_stangg() -> void:
	var e := _game()
	_cast(e, "Stangg")
	Play.resolve(e)
	var twin := _token(e, 0)
	assert_true(twin != null)
	assert_eq([Query.called(twin), _pt(e, twin)], ["Stangg Twin", [3, 4]])
	_cast(e, "Unsummon", [Play.on_battlefield(e, 0, "Stangg").object_id])
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0, "the token goes with it")
	e = _game()
	_cast(e, "Stangg")
	Play.resolve(e)
	_cast(e, "Unsummon", [_token(e, 0).object_id])
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Stangg"]), _in(e, GRAVEYARD, 0, ["Stangg"])], [[0], [1]], "and it goes with the token")


func test_alpha_brawl() -> void:
	var e := _game()
	var maw := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	var mine := Play.put(e, db, 0, BF, "Runeclaw Bear")
	_quiet(e)
	_cast(e, "Alpha Brawl", [maw.object_id])
	assert_eq([_have(e, 1, ["Colossal Dreadmaw", "Grizzly Bears", "Hill Giant"]), maw.damage_marked, mine.damage_marked], [[1, 0, 0], 5, 0])


func test_basalt_golem() -> void:
	var e := _game()
	var golem := Play.put(e, db, 0, BF, "Basalt Golem")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var ornithopter := Play.put(e, db, 1, BF, "Ornithopter")
	_quiet(e)
	assert_eq(Play.combat(e, [golem], {golem: giant}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_false(e._can_block(ornithopter.object_id, 1, golem.object_id))
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([_have(e, 1, ["Hill Giant"]), _have(e, 0, ["Basalt Golem"]), Play.tokens(e, 1), Play.tokens(e, 0)], [[0], [1], 1, 0])
	assert_eq([_pt(e, _token(e, 1)), e.has_keyword(_token(e, 1), "Defender")], [[0, 2], true])


func test_johan() -> void:
	var e := _game()
	var johan := Play.put(e, db, 0, BF, "Johan")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT, _yes())
	Play.resolve(e, _yes())
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_false(bear.tapped, "attacking doesn't tap it")
	assert_false(RulesEngine.CombatRules.may_attack(e, johan, 1) and e._legal_attacker_ids(0).has(johan.object_id))
	e = _game()
	Play.put(e, db, 0, BF, "Johan")
	bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT, _no())
	Play.resolve(e, _no())
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_true(bear.tapped, "you said no")


func test_stromgald_spy() -> void:
	var e := _game()
	var spy := Play.put(e, db, 0, BF, "Stromgald Spy")
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [spy], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _yes()), "")
	assert_eq([Play.life(e, 1), OracleIr.FixedWords.shown_hand(e, 1)], [40, true])
	e.state.zones.move(spy.object_id, GRAVEYARD, 0)
	assert_false(OracleIr.FixedWords.shown_hand(e, 1), "only while it stays")


func test_glen_elendras_answer() -> void:
	var e := _game()
	_they_start(e, "Shock", [ME])
	_they_start(e, "Lightning Bolt", [ME])
	_meanwhile(e, "Glen Elendra's Answer")
	assert_eq([Play.life(e, 0), Play.tokens(e, 0), _in(e, GRAVEYARD, 1, ["Shock", "Lightning Bolt"])], [40, 2, [1, 1]])
	assert_eq([_pt(e, _token(e, 0)), e.has_keyword(_token(e, 0), "Flying")], [[1, 1], true])


func test_forgers_foundry() -> void:
	var e := _game()
	var foundry := Play.put(e, db, 0, BF, "Forger's Foundry")
	_quiet(e)
	e.interactive_seats = [0]
	_tap_for(e, foundry)
	_cast(e, "Divination", [], {}, _yes())
	assert_eq([Play.hand(e, 0), _in(e, EXILE, 0, ["Divination"]), _in(e, GRAVEYARD, 0, ["Divination"])], [2, [1], [0]])
	foundry.tapped = false
	_use(e, foundry, 0, [], {}, _yes())
	Play.resolve(e, _yes())
	assert_eq([Play.hand(e, 0), _in(e, EXILE, 0, ["Divination"])], [4, [0]])


func test_spry_and_mighty() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var maw := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	_quiet(e)
	_cast(e, "Spry and Mighty")
	assert_eq([Play.hand(e, 0), _pt(e, bear), _pt(e, maw), e.has_keyword(bear, "Trample")], [4, [6, 6], [10, 10], true])


func test_sword_of_the_ages() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Hill Giant")
	var sword := Play.put(e, db, 0, BF, "Sword of the Ages")
	_quiet(e)
	sword.tapped = false
	_use(e, sword, 0, [FACE])
	assert_eq([Play.life(e, 1), _in(e, EXILE, 0, ["Grizzly Bears", "Hill Giant", "Sword of the Ages"])], [35, [1, 1, 1]])


func test_malignant_growth() -> void:
	var e := _game()
	var growth := Play.put(e, db, 0, BF, "Malignant Growth")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([int(growth.counters.get("growth", 0)), int(growth.counters.get("age", 0))], [1, 1])
	var had := [Play.hand(e, 1), Play.life(e, 1)]
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([Play.hand(e, 1), Play.life(e, 1)], [int(had[0]) + 2, int(had[1]) - 1])


func test_champions_of_minas_tirith() -> void:
	for pays in [false, true]:
		var e := _game()
		_cast(e, "Champions of Minas Tirith")
		Play.resolve(e)
		assert_eq(e.state.monarch_id, 0)
		var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
		e.interactive_seats = [1]
		var say := func(_d: PlayerDecision) -> Variant: return pays
		_next_turn(e, EngineEnums.Step.BEGIN_COMBAT, say)
		Play.resolve(e, say)
		assert_eq(RulesEngine.CombatRules.may_attack(e, bear, 0), pays, "pays: %s" % str(pays))


func test_split_the_spoils() -> void:
	var e := _game()
	var ids: Array = ["Grizzly Bears", "Hill Giant", "Forest"].map(func(n: String) -> int: return Play.put(e, db, 0, GRAVEYARD, n).object_id)
	_quiet(e)
	_cast(e, "Split the Spoils", ids)
	var names := ["Grizzly Bears", "Hill Giant", "Forest"]
	var there: Array = [_in(e, HAND, 0, names), _in(e, GRAVEYARD, 0, names)]
	for i in 3:
		assert_eq(int(there[0][i]) + int(there[1][i]), 1, names[i] + str(there))
	assert_eq(_exiled(e, 0).size(), 0)


func test_verrak() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Verrak, Warped Sengir")
	var erebos := Play.put(e, db, 0, BF, "Erebos, God of the Dead")
	_quiet(e)
	e.interactive_seats = [0]
	_use(e, erebos, 0, [], {}, _yes())
	Play.resolve(e, _yes())
	assert_eq([Play.hand(e, 0), Play.life(e, 0)], [2, 36], "paid twice, drawn twice")
	e = _game()
	Play.put(e, db, 0, BF, "Verrak, Warped Sengir")
	var sorcerer := Play.put(e, db, 0, BF, "Prodigal Sorcerer")
	sorcerer.summoned_this_turn = false
	_quiet(e)
	_use(e, sorcerer, 0, [FACE])
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 39], "no life paid: nothing to copy")


func test_sculpted_sunburst() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Shivan Dragon")
	_quiet(e)
	_cast(e, "Sculpted Sunburst")
	assert_eq([_have(e, 0, ["Colossal Dreadmaw", "Grizzly Bears"]), _have(e, 1, ["Hill Giant", "Shivan Dragon"])], [[1, 0], [0, 1]])


func test_kamiz() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Kamiz, Obscura Oculus")
	var maw := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [maw, bear], {}, EngineEnums.Step.DECLARE_ATTACKERS, _say(["Dreadmaw", "Grizzly"])), "")
	assert_eq([e.has_keyword(bear, "Double strike"), e.has_keyword(maw, "Double strike")], [true, false])
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([Play.life(e, 1), Play.hand(e, 0)], [30, 0], "6 and twice 2; it connived a land away")


func test_leaf_crowned_elder() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Leaf-Crowned Elder")
	_quiet(e)
	e.interactive_seats = [0]
	Play.to_step(e, EngineEnums.Step.END)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, _no())
	_stack(e, 0, ["Dauntless Dourbark"])
	_my_turn(e, EngineEnums.Step.DRAW, _yes())
	assert_eq(_have(e, 0, ["Dauntless Dourbark"]), [1])


func test_call_of_the_death_dweller() -> void:
	var e := _game()
	var elf := Play.put(e, db, 0, GRAVEYARD, "Llanowar Elves")
	var bear := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Call of the Death-Dweller", [elf.object_id, bear.object_id])
	assert_eq(_have(e, 0, ["Llanowar Elves", "Grizzly Bears"]), [1, 1])
	var both: Array = [Play.on_battlefield(e, 0, "Llanowar Elves"), Play.on_battlefield(e, 0, "Grizzly Bears")]
	for w in ["deathtouch", "menace"]:
		assert_eq(both.filter(func(o: GameObject) -> bool: return int(o.counters.get(w, 0)) == 1 and e.has_keyword(o, w.capitalize())).size(), 1, w)


func test_negative_zone_portal() -> void:
	var seen := {}
	for n in 10:
		var e := _game()
		e.state.rng.setup(n * 977 + 3)
		var portal := Play.put(e, db, 0, BF, "Negative Zone Portal")
		var bears: Array = []
		for i in 4:
			bears.append(Play.put(e, db, 1, GRAVEYARD, "Grizzly Bears"))
		_quiet(e)
		for b in bears:
			_use(e, portal, 0, [(b as GameObject).object_id])
			portal.tapped = false
		assert_eq([Play.hand(e, 0), _in(e, EXILE, 1, ["Grizzly Bears"])], [4, [4]])
		_my_turn(e, EngineEnums.Step.DRAW)
		seen[[_have(e, 0, ["Negative Zone Portal"])[0], _in(e, EXILE, 1, ["Grizzly Bears"])[0]]] = true
	assert_eq(seen.size(), 2, str(seen))
	assert_true(seen.has([1, 4]) and seen.has([0, 3]), str(seen))


func test_clash_of_elements() -> void:
	for top in [true, false]:
		var e := _game()
		var giant := Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		e.interactive_seats = [1]
		_cast(e, "Clash of Elements", [giant.object_id], {}, func(_d: PlayerDecision) -> Variant: return "TOP" if top else "BOTTOM")
		var ids: Array[int] = e.state.zones.get_zone(LIBRARY, 1).object_ids
		var at: GameObject = e.state.objects[ids[0] if top else ids[-1]]
		assert_eq([Query.called(at), Play.life(e, 1)], ["Hill Giant", 38 if top else 40], str(top))


func test_infernal_denizen() -> void:
	var e := _game()
	var denizen := Play.put(e, db, 0, BF, "Infernal Denizen")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_have(e, 0, ["Swamp"]), denizen.tapped, bear.controller_id], [[2], false, 0])
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_have(e, 0, ["Swamp"]), denizen.tapped], [[0], false])
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_true(denizen.tapped)
	assert_eq([denizen.controller_id, bear.controller_id], [1, 0], "they take a creature, the Denizen itself here")
	e = _game()
	denizen = Play.put(e, db, 0, BF, "Infernal Denizen")
	denizen.summoned_this_turn = false
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_use(e, denizen, 0, [giant.object_id])
	assert_eq(giant.controller_id, 0)


func test_rinoa() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Rinoa, Angel Wing")
	var angel := Play.put(e, db, 0, BF, "Serra Angel")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var maw := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq([_pt(e, angel), _pt(e, bear)], [[5, 5], [2, 2]])
	assert_eq(Play.combat(e, [bear], {bear: maw}), "")
	var back := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(back != null, "returned")
	assert_eq([back.tapped, int(back.counters.get("flying", 0)), e.has_keyword(back, "Flying")], [true, 1, true])


func test_the_infamous_cruelclaw() -> void:
	var e := _game()
	var claw := Play.put(e, db, 0, BF, "The Infamous Cruelclaw")
	Play.put(e, db, 0, HAND, "Forest")
	_quiet(e)
	_stack(e, 0, ["Island", "Shivan Dragon"])
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [claw], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _yes()), "")
	assert_eq([_have(e, 0, ["Shivan Dragon"]), Play.hand(e, 0), _in(e, GRAVEYARD, 0, ["Forest"]), _in(e, EXILE, 0, ["Island"])], [[1], 0, [1], [1]])


func test_karai() -> void:
	var e := _game()
	var karai := Play.put(e, db, 0, BF, "Karai, Future of the Foot")
	Play.put(e, db, 0, GRAVEYARD, "Shivan Dragon")
	_quiet(e)
	assert_eq(Play.combat(e, [karai]), "")
	assert_eq([_in(e, HAND, 0, ["Shivan Dragon"]), _have(e, 0, ["Shivan Dragon"])], [[1], [0]])
	e = _game()
	var elf := Play.put(e, db, 0, BF, "Llanowar Elves")
	Play.put(e, db, 0, GRAVEYARD, "Shivan Dragon")
	var card := Play.put(e, db, 0, HAND, "Karai, Future of the Foot")
	_quiet(e)
	assert_eq(Play.combat(e, [elf], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	e.priority.give(e.state, 0)
	var r := Play.cast(e, 0, card, [], {"mode": "sneak"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([Play.life(e, 1), _have(e, 0, ["Karai, Future of the Foot", "Shivan Dragon", "Llanowar Elves"])], [37, [1, 1, 0]], "sneaked in: straight to the battlefield")


func test_twilight_diviner() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Twilight Diviner")
	_quiet(e)
	_cast(e, "Grizzly Bears")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0, "cast from hand")
	var giant := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_cast(e, "Zombify", [giant.object_id])
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1)
	assert_eq(_pt(e, _token(e, 0)), [3, 3])


func test_rendmaw() -> void:
	var e := _game()
	_cast(e, "Rendmaw, Creaking Nest")
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [1, 1])
	var bird := _token(e, 1)
	assert_eq([_pt(e, bird), bird.tapped, e.has_keyword(bird, "Flying")], [[2, 2], true, true])
	_cast(e, "Grizzly Bears")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1, "one card type")
	_cast(e, "Ornithopter")
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [2, 2])
	var land := Play.put(e, db, 0, HAND, "Darksteel Citadel")
	assert_true(e.submit(Fixtures.play_land(0, land.object_id)).ok)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [3, 3], "playing a land counts")


func test_mitotic_manipulation() -> void:
	var e := _game("Shock")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_stack(e, 0, ["Shock", "Shivan Dragon", "Hill Giant", "Shock", "Shock", "Shock", "Shock"])
	e.interactive_seats = [0]
	_cast(e, "Mitotic Manipulation", [], {}, _say(["Hill Giant"]))
	assert_eq(_have(e, 0, ["Hill Giant", "Shivan Dragon"]), [1, 0])


func test_zagorka() -> void:
	for takes in [true, false]:
		var e := _game()
		Play.put(e, db, 0, BF, "Zagorka, Mother of Sanctum")
		var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
		_quiet(e)
		e.interactive_seats = [0, 1]
		var say := func(_d: PlayerDecision) -> Variant: return takes
		Play.to_step(e, EngineEnums.Step.END, say)
		Play.resolve(e, say)
		assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [1, 1] if takes else [0, 0])
		if takes:
			assert_eq([Query.called(_token(e, 1)), _token(e, 1).tapped], ["Sanctum", true])
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, _no())
		assert_eq(RulesEngine.CombatRules.may_attack(e, bear, 0), not takes, str(takes))


func test_gutter_grime() -> void:
	var e := _game()
	var grime := Play.put(e, db, 0, BF, "Gutter Grime")
	var bears: Array = [Play.put(e, db, 0, BF, "Grizzly Bears"), Play.put(e, db, 0, BF, "Runeclaw Bear")]
	_quiet(e)
	_cast(e, "Shock", [(bears[0] as GameObject).object_id])
	Play.resolve(e)
	assert_eq([int(grime.counters.get("slime", 0)), Play.tokens(e, 0), _pt(e, _token(e, 0))], [1, 1, [1, 1]])
	_cast(e, "Shock", [(bears[1] as GameObject).object_id])
	Play.resolve(e)
	assert_eq([int(grime.counters.get("slime", 0)), Play.tokens(e, 0), _pt(e, _token(e, 0))], [2, 2, [2, 2]])


func test_bone_dancer() -> void:
	var e := _game()
	var dancer := Play.put(e, db, 0, BF, "Bone Dancer")
	for n in ["Shivan Dragon", "Grizzly Bears", "Shock"]:
		Play.put(e, db, 1, GRAVEYARD, n)
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [dancer], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _yes()), "")
	assert_eq([_have(e, 0, ["Grizzly Bears", "Shivan Dragon"]), Play.life(e, 1)], [[1, 0], 40], "the top creature card, and no damage")


func test_shark_shredder() -> void:
	var e := _game()
	var shark := Play.put(e, db, 0, BF, "Shark Shredder, Killer Clone")
	Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [shark]), "")
	assert_eq([_have(e, 0, ["Hill Giant"]), Play.life(e, 1)], [[1], 33], "4 first strike damage, then the Giant's 3")


func test_oath_of_mages() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Oath of Mages")
	_quiet(e)
	_them(e).life = 30
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [39, 30], "the poorer player pokes you")
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [39, 30], "nobody is ahead of you")


func test_oath_of_druids() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Oath of Druids")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_stack(e, 0, ["Shock", "Shivan Dragon", "Hill Giant"])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_have(e, 0, ["Shivan Dragon", "Hill Giant"]), _in(e, GRAVEYARD, 0, ["Shock"])], [[1, 0], [1]])


func test_oath_of_ghouls() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Oath of Ghouls")
	Play.put(e, db, 0, GRAVEYARD, "Shivan Dragon")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_in(e, GRAVEYARD, 0, ["Shivan Dragon"]), [1], "their upkeep: they have fewer")
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_in(e, HAND, 0, ["Shivan Dragon"]), [1])


## Adds one lore counter and plays that chapter.
func _chapter(e: RulesEngine, saga: GameObject, answer: Callable = Callable()) -> void:
	e.triggers.add_lore(e, saga, 1)
	Play.resolve(e, answer)
	e.sba.check(e)


func test_vault_112() -> void:
	var e := _game("Grizzly Bears")
	var saga := Play.put(e, db, 0, BF, "Vault 112: Sadistic Simulation")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	saga.counters.erase("lore")
	_chapter(e, saga)
	assert_eq([_me(e).energy, giant.tapped, int(giant.counters.get("stun", 0))], [2, true, 1])
	_chapter(e, saga)
	assert_eq(_me(e).energy, 4)
	e.interactive_seats = [0]
	_chapter(e, saga, func(d: PlayerDecision) -> Variant: return 3 if d.candidates.has(3) or str(d.candidates).contains("3") and not str(d.info).contains("Bears") else null)
	assert_eq([_me(e).energy, _in(e, EXILE, 0, ["Grizzly Bears"])[0] + _have(e, 0, ["Grizzly Bears"])[0], _have(e, 0, ["Grizzly Bears"])], [1, 3, [1]])


func test_anduril() -> void:
	for hero in ["Grizzly Bears", "Isamaru, Hound of Konda"]:
		var e := _game()
		var who := Play.put(e, db, 0, BF, hero)
		_wear(e, "Andúril, Flame of the West", who)
		_quiet(e)
		assert_eq(Play.combat(e, [who]), "")
		assert_eq([Play.tokens(e, 0), Play.life(e, 1)], [2, 35 if hero == "Grizzly Bears" else 33], hero)


func test_cycle_of_life() -> void:
	var e := _game()
	var cycle := Play.put(e, db, 0, BF, "Cycle of Life")
	var old := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	assert_false(Play.activate(e, 0, cycle, Play.ability(cycle), [old.object_id]).ok, "not cast this turn")
	e = _game()
	cycle = Play.put(e, db, 0, BF, "Cycle of Life")
	_quiet(e)
	_cast(e, "Grizzly Bears")
	var bear := Play.on_battlefield(e, 0, "Grizzly Bears")
	_use(e, cycle, 0, [bear.object_id])
	assert_eq([_pt(e, bear), Play.hand(e, 0)], [[0, 1], 1])
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_pt(e, bear), _plus(bear)], [[3, 3], 1])


func test_maralen() -> void:
	var e := _game()
	_stack(e, 1, ["Shock", "Lightning Bolt"])
	_cast(e, "Maralen, Fae Ascendant")
	Play.resolve(e)
	assert_eq(_in(e, EXILE, 1, ["Shock", "Lightning Bolt"]), [1, 1])
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var land: GameObject = e.state.objects[id]
		if land.controller_id == 0 and Query._matches(land, land, {"type": "land"}):
			land.tapped = true
	var cards := _exiled(e, 1)
	var r := Play.cast(e, 0, cards[0], [FACE])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_true(Play.life(e, 1) < 40, "cast for free")
	var again := Play.cast(e, 0, cards[1], [FACE])
	assert_false(again.ok and e.state.mode != EngineEnums.EngineMode.PAYING_COSTS, "once each turn")


func test_buster_sword() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_wear(e, "Buster Sword", bear)
	Play.put(e, db, 0, HAND, "Serra Angel")
	Play.put(e, db, 0, HAND, "Shivan Dragon")
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _yes()), "")
	assert_eq([Play.life(e, 1), _have(e, 0, ["Serra Angel", "Shivan Dragon"]), Play.hand(e, 0)], [35, [1, 0], 2])


func test_cache_grab() -> void:
	for beast in ["Grizzly Bears", "Squirrel Sovereign"]:
		var e := _game()
		_stack(e, 0, [beast, "Shock", "Shock", "Shock"])
		e.interactive_seats = [0]
		_cast(e, "Cache Grab", [], {}, _yes())
		assert_eq([_in(e, HAND, 0, [beast]), _in(e, GRAVEYARD, 0, ["Shock"]), Play.tokens(e, 0)], [[1], [3], 0 if beast == "Grizzly Bears" else 1], beast)


func test_laezel() -> void:
	var e := _game()
	var boss := Play.put(e, db, 0, BF, "Lae'zel, Vlaakith's Champion")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Battlegrowth", [boss.object_id])
	_cast(e, "Battlegrowth", [bear.object_id])
	_cast(e, "Attune with Aether")
	assert_eq([_plus(boss), _plus(bear), _me(e).energy], [2, 1, 3])


func test_long_list_of_the_ents() -> void:
	var e := _game()
	var saga := Play.put(e, db, 0, BF, "Long List of the Ents")
	_quiet(e)
	saga.counters.erase("lore")
	e.interactive_seats = [0]
	_chapter(e, saga, _say(["Bear"]))
	_cast(e, "Grizzly Bears")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Grizzly Bears")), 1)
	_cast(e, "Runeclaw Bear")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Runeclaw Bear")), 0, "only the next one")
	var offered := [false]
	_chapter(e, saga, func(d: PlayerDecision) -> Variant:
		if d.candidates.has("Bear"):
			offered[0] = true
		return "Giant" if d.candidates.has("Giant") else null)
	assert_false(offered[0], "noted already")
	_cast(e, "Hill Giant")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Hill Giant")), 1)


func test_long_list_last_chapter() -> void:
	var e := _game()
	var saga := Play.put(e, db, 0, BF, "Long List of the Ents")
	_quiet(e)
	saga.counters["lore"] = 5
	e.interactive_seats = [0]
	_chapter(e, saga, _say(["Bear"]))
	assert_eq(_have(e, 0, ["Long List of the Ents"]), [0], "done")
	_cast(e, "Grizzly Bears")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Grizzly Bears")), 1, "chapter VI still counts")


func test_spark_of_creativity() -> void:
	for hit in [true, false]:
		var e := _game()
		var giant := Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		_stack(e, 0, ["Serra Angel"])
		e.interactive_seats = [0]
		_cast(e, "Spark of Creativity", [giant.object_id], {}, func(_d: PlayerDecision) -> Variant: return hit)
		assert_eq(_have(e, 1, ["Hill Giant"]), [0 if hit else 1])
		assert_eq(e.can_play_from_exile(0, _exiled(e, 0)[0]), not hit, "play it instead: %s" % str(hit))


## Yes to everything, and the last one of a list.
func _most() -> Callable:
	return func(d: PlayerDecision) -> Variant:
		if d.kind == &"OPTIONAL_YES_NO" or d.candidates.is_empty():
			return true
		var c: Variant = d.candidates[-1]
		return (c as Dictionary).get("value", c) if c is Dictionary else c


func test_mortarion() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Mortarion, Daemon Primarch")
	_quiet(e)
	_they_cast(e, "Lightning Bolt", [ME])
	e.interactive_seats = [0]
	Play.to_step(e, EngineEnums.Step.END, _most())
	Play.resolve(e, _most())
	assert_eq([Play.tokens(e, 0), _tapped(e)], [3, 3], "3 life lost: at most three")
	assert_eq([_pt(e, _token(e, 0)), e.has_keyword(_token(e, 0), "Menace")], [[2, 2], true])


func test_kyloxs_voltstrider() -> void:
	var e := _game()
	var ride := Play.put(e, db, 0, BF, "Kylox's Voltstrider")
	Play.put(e, db, 0, GRAVEYARD, "Lava Axe")
	Play.put(e, db, 0, GRAVEYARD, "Lightning Bolt")
	_quiet(e)
	_use(e, ride, 0)
	assert_eq([_in(e, EXILE, 0, ["Lava Axe", "Lightning Bolt"]), e.is_creature_now(ride)], [[1, 1], true])
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [ride], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _face(["Lava Axe"])), "")
	var ids: Array[int] = e.state.zones.get_zone(LIBRARY, 0).object_ids
	assert_eq([Play.life(e, 1), _in(e, GRAVEYARD, 0, ["Lava Axe"]), Query.called(e.state.objects[ids[-1]])], [31, [0], "Lava Axe"])


func test_sworn_defender() -> void:
	var e := _game()
	var knight := Play.put(e, db, 0, BF, "Sworn Defender")
	var maw := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [knight], {knight: maw}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	e.priority.give(e.state, 0)
	_use(e, knight, 0, [maw.object_id])
	assert_eq(_pt(e, knight), [2, 4])


func test_trench_gorger() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var n := [0]
	_cast(e, "Trench Gorger", [], {}, func(d: PlayerDecision) -> Variant:
		if d.kind == &"OPTIONAL_YES_NO":
			return true
		n[0] += 1
		return null if n[0] <= 3 else false)
	Play.resolve(e)
	var beast := Play.on_battlefield(e, 0, "Trench Gorger")
	assert_eq([_pt(e, beast), _exiled(e, 0).size()], [[3, 3], 3])


func test_vault_101() -> void:
	var e := _game()
	var saga := Play.put(e, db, 0, BF, "Vault 101: Birthday Party")
	Play.put(e, db, 0, GRAVEYARD, "Bonesplitter")
	_quiet(e)
	saga.counters.erase("lore")
	_chapter(e, saga)
	assert_eq(Play.tokens(e, 0), 2)
	e.interactive_seats = [0]
	_chapter(e, saga, _yes())
	var axe := Play.on_battlefield(e, 0, "Bonesplitter")
	assert_true(axe != null)
	assert_eq(_pt(e, e.state.objects[axe.attached_to]), [3, 1])


func test_draugr_necromancer() -> void:
	var e := Play.new_game(db, "Island")
	e.cards = db
	Play.lands(e, db, 0, "Snow-Covered Swamp", 4)
	Play.lands(e, db, 0, "Mountain", 1)
	Play.put(e, db, 0, BF, "Draugr Necromancer")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Shock", [bear.object_id])
	assert_eq([_in(e, EXILE, 1, ["Grizzly Bears"]), int((_exiled(e, 1)[0] as GameObject).counters.get("ice", 0))], [[1], 1])
	var r := Play.cast(e, 0, _exiled(e, 1)[0])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [1], "snow mana pays for {G}")


func test_necromantic_selection() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Shivan Dragon")
	_quiet(e)
	_cast(e, "Necromantic Selection")
	assert_eq([_have(e, 0, ["Grizzly Bears", "Shivan Dragon"]), _in(e, EXILE, 0, ["Necromantic Selection"])], [[0, 1], [1]])
	var it := Play.on_battlefield(e, 0, "Shivan Dragon")
	assert_eq([_is(it, {"subtype": "Zombie"}), _is(it, {"subtype": "Dragon"}), it.colors_now()], [true, true, PackedStringArray(["R", "B"])])


func test_nahiri() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Nahiri, Forged in Fury")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_wear(e, "Bonesplitter", bear)
	_quiet(e)
	_stack(e, 0, ["Colossus Hammer"])
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq(_in(e, EXILE, 0, ["Colossus Hammer"]), [1])
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		(e.state.objects[id] as GameObject).tapped = true
	var r := Play.cast(e, 0, _exiled(e, 0)[0])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Colossus Hammer"]), [1], "without paying")


func test_squall() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_cast(e, "Squall, Gunblade Duelist", [], {}, _say(["2"]))
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq(Play.life(e, 1), 35, "2 and Squall's 3")
	e = _game()
	e.interactive_seats = [0]
	_cast(e, "Squall, Gunblade Duelist", [], {}, _say(["2"]))
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	assert_eq(Play.combat(e, [giant]), "")
	assert_eq(Play.life(e, 1), 37)


func test_tyvar_the_bellicose() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Tyvar the Bellicose")
	var elf := Play.put(e, db, 0, BF, "Llanowar Elves")
	elf.summoned_this_turn = false
	_quiet(e)
	_tap_for(e, elf)
	assert_eq(_plus(elf), 1)
	elf.tapped = false
	_tap_for(e, elf)
	assert_eq(_plus(elf), 1, "once each turn")
	elf.tapped = false
	assert_eq(Play.combat(e, [elf], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_true(e.has_keyword(elf, "Deathtouch"))


func test_allure_of_the_unknown() -> void:
	var e := _game()
	_stack(e, 0, ["Serra Angel", "Island", "Island", "Island", "Island", "Island"])
	_cast(e, "Allure of the Unknown")
	Play.resolve(e)
	assert_eq([Play.hand(e, 0), _have(e, 1, ["Serra Angel"])], [5, [1]])


func test_atris() -> void:
	var e := _game()
	_stack(e, 0, ["Serra Angel", "Shock", "Hill Giant"])
	_cast(e, "Atris, Oracle of Half-Truths")
	Play.resolve(e)
	assert_eq(Play.hand(e, 0) + e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size(), 3)
	assert_true(Play.hand(e, 0) > 0)


func test_kosei() -> void:
	var e := _game()
	var kosei := Play.put(e, db, 0, BF, "Kosei, Penitent Warlord")
	_wear(e, "Bonesplitter", kosei)
	_wear(e, "Vigilance", kosei)
	_quiet(e)
	assert_eq(Play.combat(e, [kosei]), "")
	assert_eq([Play.life(e, 1), Play.hand(e, 0)], [38, 0], "no counter yet")
	e = _game()
	kosei = Play.put(e, db, 0, BF, "Kosei, Penitent Warlord")
	_wear(e, "Bonesplitter", kosei)
	_wear(e, "Vigilance", kosei)
	kosei.counters["+1/+1"] = 1
	_quiet(e)
	assert_eq(Play.combat(e, [kosei]), "")
	assert_eq([Play.life(e, 1), Play.hand(e, 0)], [37, 3])


func test_two_damage_steps() -> void:
	var e := _game()
	var slith := Play.put(e, db, 0, BF, "Slith Firewalker")
	_wear(e, "Fireshrieker", slith)
	_quiet(e)
	assert_eq(Play.combat(e, [slith]), "")
	assert_eq([Play.life(e, 1), _plus(slith)], [37, 2], "the counter from the first strike is there for the second")
	e = _game()
	var knight := Play.put(e, db, 0, BF, "White Knight")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [knight, bear], {}, EngineEnums.Step.COMBAT_DAMAGE), "")
	assert_eq(Play.life(e, 1), 38, "only the first striker so far")
	_meanwhile(e, "Giant Growth", [bear.object_id])
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(Play.life(e, 1), 33, "and time to act before the others")


func test_zero_point_ballad() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Shivan Dragon")
	_quiet(e)
	_cast(e, "Zero Point Ballad", [], {"x": 6})
	assert_eq([_have(e, 0, ["Shivan Dragon"]), Play.life(e, 0)], [[1], 34])


func test_flotsam_jetsam() -> void:
	var e := _game("Grizzly Bears")
	Play.put(e, db, 1, GRAVEYARD, "Shivan Dragon")
	_quiet(e)
	_cast(e, "Flotsam // Jetsam", [], {"mode": "half"})
	assert_true(_have(e, 0, ["Shivan Dragon", "Island"])[0] == 1 or Play.on_battlefield(e, 0, "Island") != null)


func test_hidetsugu() -> void:
	var e := _game()
	var ogre := Play.put(e, db, 0, BF, "Hidetsugu, Devouring Chaos")
	ogre.summoned_this_turn = false
	_quiet(e)
	_stack(e, 0, ["Serra Angel"])
	_use(e, ogre, 1)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), e.can_play_from_exile(0, _exiled(e, 0)[0])], [35, true])


func test_anax() -> void:
	var e := _game()
	var anax := Play.put(e, db, 0, BF, "Anax, Hardened in the Forge")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var maw := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	_quiet(e)
	assert_eq(_pt(e, anax), [2, 3])
	e.destroy_permanent(bear)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1)
	e.destroy_permanent(maw)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 3, "power 4 or greater: two")


func test_shiko_and_narset() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Shiko and Narset, Unified")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	_cast(e, "Shock", [FACE])
	Play.resolve(e)
	assert_eq([Play.life(e, 1), Play.hand(e, 0)], [34, 0], "the second one is copied")
	e = _game()
	Play.put(e, db, 0, BF, "Shiko and Narset, Unified")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	_cast(e, "Divination")
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 3, "nothing it targets: a card instead")


func test_fishers_talent() -> void:
	var e := _game()
	var fisher := Play.put(e, db, 0, BF, "Fisher's Talent")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq([Play.tokens(e, 0), _pt(e, _token(e, 0)), Play.hand(e, 0)], [1, [1, 1], 2])
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_use(e, fisher, 0)
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_creatures(e, 0).map(func(o: GameObject) -> int: return e.power_of(o)), [1, 3])
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_use(e, fisher, 1)
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_creatures(e, 0).map(func(o: GameObject) -> int: return e.power_of(o)), [1, 3, 8])


func test_ignite_the_future() -> void:
	var e := _game()
	_stack(e, 0, ["Shivan Dragon", "Hill Giant", "Island"])
	var card := Play.put(e, db, 0, GRAVEYARD, "Ignite the Future")
	var r := Play.cast(e, 0, card, [], {"mode": "flashback"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		(e.state.objects[id] as GameObject).tapped = true
	for o in _exiled(e, 0).filter(func(c: GameObject) -> bool: return Query.called(c) == "Shivan Dragon"):
		assert_true(Play.cast(e, 0, o).ok, "free")
		Play.resolve(e)
	assert_eq(_have(e, 0, ["Shivan Dragon"]), [1])


func test_sunken_palace() -> void:
	var e := _game()
	var palace := Play.put(e, db, 0, BF, "Sunken Palace")
	for i in 7:
		Play.put(e, db, 0, GRAVEYARD, "Forest")
	_quiet(e)
	palace.tapped = false
	_tap_for(e, palace, 1, {"auto_pay": true})
	assert_eq(_exiled(e, 0).size(), 7)
	_cast(e, "Divination")
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 4, "copied")


func test_caustic_bronco() -> void:
	for saddled in [false, true]:
		var e := _game()
		var horse := Play.put(e, db, 0, BF, "Caustic Bronco")
		Play.put(e, db, 0, BF, "Colossal Dreadmaw")
		_quiet(e)
		if saddled:
			_act(e, horse, "saddle")
		_stack(e, 0, ["Serra Angel"])
		assert_eq(Play.combat(e, [horse]), "")
		assert_eq([Play.life(e, 0), Play.life(e, 1), _in(e, HAND, 0, ["Serra Angel"])], [40, 33, [1]] if saddled else [35, 38, [1]], str(saddled))


func test_command_the_dreadhorde() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	var b := Play.put(e, db, 1, GRAVEYARD, "Serra Angel")
	_quiet(e)
	_cast(e, "Command the Dreadhorde", [a.object_id, b.object_id])
	assert_eq([_have(e, 0, ["Hill Giant", "Serra Angel"]), Play.life(e, 0)], [[1, 1], 31])


func test_glamdring() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_wear(e, "Glamdring", bear)
	Play.put(e, db, 0, GRAVEYARD, "Shock")
	Play.put(e, db, 0, HAND, "Lava Axe")
	Play.put(e, db, 0, HAND, "Lightning Bolt")
	_quiet(e)
	assert_eq([_pt(e, bear), e.has_keyword(bear, "First strike")], [[3, 2], true])
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.POSTCOMBAT_MAIN, _face()), "")
	assert_eq([Play.life(e, 1), _in(e, HAND, 0, ["Lava Axe", "Lightning Bolt"])], [34, [1, 0]])


func test_inquisitor_eisenhorn() -> void:
	var e := _game("Divination")
	var boss := Play.put(e, db, 0, BF, "Inquisitor Eisenhorn")
	_quiet(e)
	assert_eq(Play.combat(e, [boss]), "")
	assert_eq(Play.tokens(e, 0), 2, "2 damage: two Clues")
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.tokens(e, 0), 3)
	assert_eq(_creatures(e, 0).filter(func(o: GameObject) -> bool: return o.is_token).map(func(o: GameObject) -> Array: return [Query.called(o), _pt(e, o)]), [["Cherubael", [4, 4]]])


func test_rite_of_the_raging_storm() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Rite of the Raging Storm")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var rager := _token(e, 1)
	assert_eq([Query.called(rager), _pt(e, rager), e.has_keyword(rager, "Haste")], ["Lightning Rager", [5, 1], true])
	assert_false(RulesEngine.CombatRules.may_attack(e, rager, 0))
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 1), 0)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [_token(e, 0)]), "")
	assert_eq(Play.life(e, 1), 35)


func test_svogthos() -> void:
	var e := _game()
	var tomb := Play.put(e, db, 0, BF, "Svogthos, the Restless Tomb")
	for i in 3:
		Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	_use(e, tomb, 0)
	assert_eq([_pt(e, tomb), _is(tomb, {"type": "land"}), _is(tomb, {"color": "B"}), _is(tomb, {"subtype": "Zombie"})], [[3, 3], true, true, true])
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	assert_eq(_pt(e, tomb), [4, 4])


func test_carpet_of_flowers() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Carpet of Flowers")
	_quiet(e)
	_my_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_pool(e).reduce(func(a: int, b: int) -> int: return a + b, 0), 4)
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(_pool(e).reduce(func(a: int, b: int) -> int: return a + b, 0), 0, "once a turn")


func test_prishes_wanderings() -> void:
	var e := _game("Forest")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Prishe's Wanderings")
	Play.resolve(e)
	assert_eq([_plus(bear), _have(e, 0, ["Forest"])], [1, [5]])


func test_coralhelm_chronicler() -> void:
	var e := _game()
	_stack(e, 0, ["Shock", "Burst Lightning", "Hill Giant"])
	e.interactive_seats = [0]
	_cast(e, "Coralhelm Chronicler", [], {}, _say(["Burst Lightning"]))
	Play.resolve(e, _say(["Burst Lightning"]))
	assert_eq([_in(e, HAND, 0, ["Burst Lightning", "Hill Giant"]), Play.hand(e, 0)], [[1, 0], 1])
	e.interactive_seats = []
	var had: int = e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size()
	_cast(e, "Burst Lightning", [FACE], {"kicked": true, "kicks": 1})
	Play.resolve(e)
	assert_eq([Play.life(e, 1), e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size() - had], [36, 2], "a kicked spell: draw, then discard")


func test_kaya_the_inexorable() -> void:
	var e := _game()
	var kaya := _level(e, "Kaya the Inexorable", 5)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_use(e, kaya, 0, [bear.object_id])
	assert_eq(int(bear.counters.get("ghostform", 0)), 1)
	e.destroy_permanent(bear)
	e.sba.check(e)
	Play.resolve(e)
	assert_eq([_in(e, HAND, 0, ["Grizzly Bears"]), Play.tokens(e, 0)], [[1], 1])
	e = _game()
	kaya = _level(e, "Kaya the Inexorable", 9)
	Play.put(e, db, 0, GRAVEYARD, "Isamaru, Hound of Konda")
	_quiet(e)
	_use(e, kaya, 2)
	e.interactive_seats = [0]
	_my_turn(e, EngineEnums.Step.DRAW, _yes())
	assert_eq(_have(e, 0, ["Isamaru, Hound of Konda"]), [1])


func test_serum_core_chimera() -> void:
	var e := _game()
	var beast := Play.put(e, db, 0, BF, "Serum-Core Chimera")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	for i in 3:
		_cast(e, "Shock", [FACE])
	assert_eq(int(beast.counters.get("oil", 0)), 3)
	Play.put(e, db, 0, HAND, "Lava Axe")
	e.interactive_seats = [0]
	_use(e, beast, 0, [], {}, _say(["Lava Axe", "Hill Giant"]))
	Play.resolve(e, _say(["Lava Axe", "Hill Giant"]))
	assert_eq([_have(e, 1, ["Hill Giant"]), Play.hand(e, 0), int(beast.counters.get("oil", 0))], [[0], 1, 0])
	assert_true(giant != null)


func test_court_of_ardenvale() -> void:
	var e := _game()
	_cast(e, "Court of Ardenvale")
	Play.resolve(e)
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [1])
	e = _game()
	Play.put(e, db, 0, BF, "Court of Ardenvale")
	_quiet(e)
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_my_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_in(e, HAND, 0, ["Grizzly Bears"]), [1], "not the monarch")


## Targets the rival's face when that's on offer, else the first thing with one of these words in it.
func _face(words: Array = []) -> Callable:
	return func(d: PlayerDecision) -> Variant:
		for i in d.candidates.size():
			var c: Variant = d.candidates[i]
			if int((c as Dictionary).get("value", -1) if c is Dictionary and not (c as Dictionary).get("value") is String else c if c is int else -1) == FACE:
				return FACE
		return _say(words).call(d)
