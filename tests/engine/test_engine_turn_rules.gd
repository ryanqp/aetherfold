@tool
extends McpTestSuite

## Skipped steps, phases and turns, untap limits, extra turns and additional phases with real cards (CR 500.7-500.11, 502, 614.10).

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND

const CARDS := ["Stasis", "Eon Hub", "Stonehorn Dignitary", "False Peace", "Moment of Silence", "Fatigue", "Eater of Days", "Chronatog", "Winter Orb", "Static Orb",
	"Smoke", "Storage Matrix", "Seedborn Muse", "Drumbellower", "Exhaustion", "Sleep", "Time Warp", "Savor the Moment", "Ugin's Nexus", "Stranglehold",
	"Sphinx of the Second Sun", "Obeka, Splitter of Seconds", "Paradox Haze", "World at War", "Relentless Assault", "Full Throttle", "Bumi, Unleashed",
	"Mandate of Peace", "Merciful Mandate", "Fatespinner", "Trench Behemoth", "Rhonas's Last Stand"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Craw Wurm", "Mountain", "Island", "Plains", "Swamp", "Forest", "Sol Ring", "Mind Stone", "Dryad Arbor", "Fountain of Renewal", "Rampant Growth", "Mindlock Orb", "Aven Mindcensor", "Shadow of Doubt", "Ashiok, Dream Render", "Demonic Tutor"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_turn_rules"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _cast(e: RulesEngine, name: String, targets: Array = [], answer: Callable = Callable()) -> void:
	var r := Play.cast(e, e.state.priority_player_id, Play.put(e, db, e.state.priority_player_id, HAND, name), targets)
	assert_true(r.ok, "%s: %s" % [name, r.error])
	assert_ne(e.state.mode, EngineEnums.EngineMode.PAYING_COSTS, "%s is paid for" % name)
	Play.resolve(e, answer)


func _pass(e: RulesEngine) -> void:
	e.submit(Fixtures.pass_priority(int(e.state.awaiting.get("player_id", e.state.priority_player_id))))


## Every step from now until the turn after `turns` more turns have begun, as "0:DRAW" (who is active, the step).
func _steps(e: RulesEngine, turns: int, answer: Callable = Callable()) -> Array:
	var seen: Array = []
	var from := e.state.turn_number
	for _i in 200:
		Play.resolve(e, answer)
		if e.is_over() or e.state.turn_number >= from + turns:
			break
		var now := "%d:%s" % [e.state.active_player_id, EngineEnums.Step.find_key(e.state.step)]
		var turn := e.state.turn_number
		var at := e.state.step
		seen.append(now)
		for _j in 6:
			if e.state.step != at or e.state.turn_number != turn or e.is_over():
				break
			_pass(e)
			Play.resolve(e, answer)
	return seen


## On to the upkeep (or draw step) of the next turn.
func _next_turn(e: RulesEngine, answer: Callable = Callable()) -> void:
	_steps(e, 1, answer)


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


func test_stasis_and_eon_hub() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, BF, "Stasis")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	bear.tapped = true
	Play.lands(e, db, 1, "Island", 1)
	_next_turn(e)
	assert_eq(e.state.active_player_id, 1)
	assert_eq(Play.count_in(e, BF, 1, "Stasis"), 1, "paid")
	_next_turn(e)
	assert_eq(e.state.active_player_id, 0)
	assert_true(bear.tapped, "no untap step")
	_next_turn(e)
	assert_eq(Play.count_in(e, BF, 1, "Stasis"), 0, "the Island is still tapped")
	var h := Play.new_game(db)
	Play.put(h, db, 0, BF, "Eon Hub")
	var seen := _steps(h, 2)
	assert_false(seen.has("1:UPKEEP"), str(seen))
	assert_true(seen.has("1:DRAW"), str(seen))


func test_skipped_combat() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 5)
	_cast(e, "Stonehorn Dignitary", [1000001])
	var seen := _steps(e, 4)
	assert_eq(seen.count("1:BEGIN_COMBAT"), 1, "only the first of their two combats is skipped: %s" % str(seen))
	assert_true(seen.has("0:BEGIN_COMBAT"))
	var f := Play.new_game(db)
	Play.lands(f, db, 0, "Plains", 1)
	_cast(f, "False Peace", [1000001])
	seen = _steps(f, 2)
	assert_false(seen.has("1:BEGIN_COMBAT"), str(seen))
	assert_eq(_steps(f, 2).count("1:BEGIN_COMBAT"), 1)
	## "this turn": gone when it wasn't needed
	var m := Play.new_game(db)
	Play.lands(m, db, 0, "Plains", 1)
	_cast(m, "Moment of Silence", [1000001])
	assert_true(_steps(m, 2).has("1:BEGIN_COMBAT"))


func test_skipped_draw_and_turns() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 2)
	_cast(e, "Fatigue", [1000001])
	var seen := _steps(e, 4)
	assert_eq(seen.count("1:DRAW"), 1, str(seen))
	assert_eq(Play.count_in(e, HAND, 1, "Island"), 1)
	var t := Play.new_game(db)
	Play.lands(t, db, 0, "Mountain", 4)
	_cast(t, "Eater of Days")
	seen = _steps(t, 3)
	assert_eq(t.state.active_player_id, 1, "a fourth turn in a row for the opponent: %s" % str(seen))
	_next_turn(t)
	assert_eq(t.state.active_player_id, 0)
	## Chronatog: only once each turn, and it's the next turn that goes
	var c := Play.new_game(db)
	var atog := Play.put(c, db, 0, BF, "Chronatog")
	assert_true(Play.activate(c, 0, atog, Play.ability(atog)).ok)
	Play.resolve(c)
	assert_eq(c.layers.snapshot(c.state, atog)["power"], 4)
	assert_false(Play.activate(c, 0, atog, Play.ability(atog)).ok, "once each turn")
	_next_turn(c)
	_next_turn(c)
	assert_eq(c.state.active_player_id, 1)
	_next_turn(c)
	assert_eq(c.state.active_player_id, 0)


func _tapped(objs: Array) -> int:
	return objs.filter(func(o: GameObject) -> bool: return o.tapped).size()


func _put_tapped(e: RulesEngine, pid: int, names: Array) -> Array:
	var out: Array = []
	for n in names:
		var o := Play.put(e, db, pid, BF, n)
		o.tapped = true
		out.append(o)
	return out


func test_untap_limits() -> void:
	var e := Play.new_game(db)
	var orb := Play.put(e, db, 0, BF, "Winter Orb")
	var theirs := _put_tapped(e, 1, ["Island", "Island", "Island", "Grizzly Bears"])
	_next_turn(e)
	assert_eq(_tapped(theirs), 2, "one land and the creature")
	assert_false((theirs[3] as GameObject).tapped)
	_next_turn(e)
	_next_turn(e)
	assert_eq(_tapped(theirs), 1)
	orb.tapped = true
	for o in theirs:
		(o as GameObject).tapped = true
	_next_turn(e)
	_next_turn(e)
	assert_eq(_tapped(theirs), 2, "Winter Orb untapped in its controller's untap step again")
	## A person picks which ones
	var p := Play.new_game(db)
	Play.put(p, db, 1, BF, "Static Orb")
	var mine := _put_tapped(p, 0, ["Grizzly Bears", "Hill Giant", "Island", "Craw Wurm"])
	_next_turn(p)
	p.interactive_seats = [0]
	var want := [mine[1], mine[3]]
	var answer := func(dec: PlayerDecision) -> Variant:
		for o in want:
			if dec.candidates.has((o as GameObject).object_id) and (o as GameObject).tapped:
				return (o as GameObject).object_id
		return null
	_next_turn(p, answer)
	assert_eq(p.state.active_player_id, 0)
	Play.resolve(p, answer)
	assert_eq(mine.map(func(o: GameObject) -> bool: return o.tapped), [true, false, true, false])


func test_storage_matrix() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, BF, "Storage Matrix")
	var mine := _put_tapped(e, 0, ["Grizzly Bears", "Hill Giant", "Island", "Sol Ring"])
	_next_turn(e)
	e.interactive_seats = [0]
	var kinds: Array = []
	var answer := func(dec: PlayerDecision) -> Variant:
		kinds.append(dec.candidates)
		return dec.candidates.filter(func(c: Variant) -> bool: return str(c).to_lower() == "creature")[0]
	_next_turn(e, answer)
	Play.resolve(e, answer)
	assert_eq(kinds.size(), 1, str(kinds))
	assert_eq(mine.map(func(o: GameObject) -> bool: return o.tapped), [false, false, true, true])


func test_untap_on_their_turn() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Seedborn Muse")
	var mine := _put_tapped(e, 0, ["Grizzly Bears", "Island"])
	_next_turn(e)
	assert_eq(_tapped(mine), 0)
	var d := Play.new_game(db)
	Play.put(d, db, 0, BF, "Drumbellower")
	mine = _put_tapped(d, 0, ["Grizzly Bears", "Island"])
	_next_turn(d)
	assert_eq(mine.map(func(o: GameObject) -> bool: return o.tapped), [false, true])


func test_held_tapped() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 3)
	var theirs := _put_tapped(e, 1, ["Grizzly Bears", "Island", "Sol Ring"])
	_cast(e, "Exhaustion", [1000001])
	## (one that comes later is held as well: it's about the step, not about the permanents there were)
	theirs.append_array(_put_tapped(e, 1, ["Hill Giant"]))
	_next_turn(e)
	assert_eq(theirs.map(func(o: GameObject) -> bool: return o.tapped), [true, true, false, true])
	_next_turn(e)
	_next_turn(e)
	assert_eq(_tapped(theirs), 0)
	var s := Play.new_game(db)
	Play.lands(s, db, 0, "Island", 4)
	var bear := Play.put(s, db, 1, BF, "Grizzly Bears")
	_cast(s, "Sleep", [1000001])
	assert_true(bear.tapped)
	_next_turn(s)
	assert_true(bear.tapped)
	_next_turn(s)
	_next_turn(s)
	assert_false(bear.tapped)
	var r := Play.new_game(db)
	Play.lands(r, db, 0, "Forest", 2)
	_cast(r, "Rhonas's Last Stand")
	_next_turn(r)
	_next_turn(r)
	assert_eq(r.state.active_player_id, 0)
	var tapped := 0
	for oid in r.state.zones.get_zone(BF).object_ids:
		tapped += 1 if (r.state.objects[oid] as GameObject).tapped else 0
	assert_eq(tapped, 2)


func test_extra_turns() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 5)
	_cast(e, "Time Warp", [1000001])
	_next_turn(e)
	assert_eq(e.state.active_player_id, 1, "their extra turn")
	_next_turn(e)
	assert_eq(e.state.active_player_id, 1, "their own turn comes after mine as usual (CR 500.7)")
	_next_turn(e)
	assert_eq(e.state.active_player_id, 0)
	var s := Play.new_game(db)
	var islands: Array = []
	for _i in 3:
		islands.append(Play.put(s, db, 0, BF, "Island"))
	_cast(s, "Savor the Moment")
	_next_turn(s)
	assert_eq(s.state.active_player_id, 0)
	assert_eq(_tapped(islands), 3, "no untap step on that turn")
	_next_turn(s)
	assert_eq(s.state.active_player_id, 1)
	var n := Play.new_game(db)
	Play.lands(n, db, 0, "Island", 5)
	Play.put(n, db, 1, BF, "Stranglehold")
	_cast(n, "Time Warp", [1000000])
	_next_turn(n)
	assert_eq(n.state.active_player_id, 1, "the extra turn is skipped")


func test_more_beginnings() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Sphinx of the Second Sun")
	var bear := _put_tapped(e, 0, ["Grizzly Bears"])[0] as GameObject
	var hand := Play.hand(e, 0)
	var seen := _steps(e, 1)
	assert_eq(seen.slice(seen.find("0:POSTCOMBAT_MAIN")), ["0:POSTCOMBAT_MAIN", "0:UPKEEP", "0:DRAW", "0:END"], str(seen))
	assert_eq(Play.hand(e, 0), hand + 1)
	assert_false(bear.tapped)
	var o := Play.new_game(db)
	Play.put(o, db, 0, BF, "Fountain of Renewal")
	var obeka := Play.put(o, db, 0, BF, "Obeka, Splitter of Seconds")
	assert_eq(Play.combat(o, [obeka], {}, EngineEnums.Step.UPKEEP), "")
	seen = _steps(o, 1)
	assert_eq(Play.life(o, 0), 42, "two upkeeps: %s" % str(seen))
	assert_true(seen.has("0:POSTCOMBAT_MAIN"))
	var h := Play.new_game(db)
	Play.lands(h, db, 0, "Island", 3)
	Play.put(h, db, 0, BF, "Fountain of Renewal")
	_cast(h, "Paradox Haze", [1000000])
	seen = _steps(h, 3)
	assert_eq(Play.life(h, 0), 42, "two upkeeps: %s" % str(seen))
	assert_eq(seen.count("1:UPKEEP"), 1, str(seen))


func test_more_combats() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 5)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_cast(e, "World at War")
	assert_eq(Play.combat(e, [bear]), "")
	assert_true(bear.tapped)
	assert_eq(Play.life(e, 1), 38)
	_pass(e)
	assert_eq(Play.combat(e, [bear]), "", "untapped at the beginning of the second combat")
	assert_eq(Play.life(e, 1), 36)
	assert_eq(_steps(e, 1), ["0:POSTCOMBAT_MAIN", "0:END"])
	var f := Play.new_game(db)
	Play.lands(f, db, 0, "Mountain", 6)
	bear = Play.put(f, db, 0, BF, "Grizzly Bears")
	_cast(f, "Full Throttle")
	assert_eq(Play.combat(f, [bear], {}, EngineEnums.Step.END_COMBAT), "")
	_pass(f)
	_pass(f)
	assert_eq(Play.combat(f, [bear], {}, EngineEnums.Step.END_COMBAT), "")
	assert_eq(Play.life(f, 1), 36)
	assert_eq(_steps(f, 1).count("0:BEGIN_COMBAT"), 1, "the turn's own combat comes last")


func test_only_land_creatures() -> void:
	var e := Play.new_game(db)
	var bumi := Play.put(e, db, 0, BF, "Bumi, Unleashed")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var arbor := Play.put(e, db, 0, BF, "Dryad Arbor")
	assert_eq(Play.combat(e, [bumi], {}, EngineEnums.Step.END_COMBAT), "")
	assert_eq(Play.life(e, 1), 35)
	_pass(e)
	_pass(e)
	Play.to_step(e, EngineEnums.Step.DECLARE_ATTACKERS)
	assert_eq(e._legal_attacker_ids(0), [arbor.object_id], "the Bears aren't a land")
	assert_false(bear.tapped)


func test_end_the_combat() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 1, "Plains", 2)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	_pass(e)
	assert_eq(e.state.priority_player_id, 1)
	_cast(e, "Mandate of Peace")
	assert_eq(e.state.step, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(Play.life(e, 1), 40)
	assert_eq(Play.count_in(e, EngineEnums.ZoneId.EXILE, 1, "Mandate of Peace"), 1, "the spell itself is exiled")
	## (outside combat the other one only untaps)
	var m := Play.new_game(db)
	Play.lands(m, db, 0, "Plains", 2)
	_cast(m, "Merciful Mandate")
	assert_eq(m.state.step, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.count_in(m, EngineEnums.ZoneId.GRAVEYARD, 0, "Merciful Mandate"), 1)


func test_fatespinner() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Fatespinner")
	var seen := _steps(e, 2)
	var gone: Array = ["1:DRAW", "1:PRECOMBAT_MAIN", "1:BEGIN_COMBAT"].filter(func(s: String) -> bool: return not seen.has(s))
	assert_eq(gone.size(), 1, str(seen))
	assert_true(seen.has("0:BEGIN_COMBAT"))


func test_attack_next() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Trench Behemoth")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var land := Play.put(e, db, 0, HAND, "Island")
	var a := GameAction.new()
	a.kind = GameAction.Kind.PLAY_LAND
	a.player_id = 0
	a.object_id = land.object_id
	assert_true(e.submit(a).ok)
	Play.resolve(e)
	_next_turn(e)
	Play.to_step(e, EngineEnums.Step.DECLARE_ATTACKERS)
	assert_true(e._must_attack(bear), "it has to attack")


## "Players can't search libraries", "that player searches the top four cards of that library instead" (CR 701.23)
func test_search_rules() -> void:
	for n in ["Mindlock Orb", "Aven Mindcensor", "Shadow of Doubt", "Ashiok, Dream Render"]:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)
	for rule in ["Mindlock Orb", "Stranglehold", "Ashiok, Dream Render", "Aven Mindcensor", ""]:
		var e := Play.new_game(db)
		if rule != "":
			Play.put(e, db, 1, BF, rule)
		Play.lands(e, db, 0, "Swamp", 2)
		var deep := Play.put(e, db, 0, EngineEnums.ZoneId.LIBRARY, "Craw Wurm")
		var lib: Zone = e.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, 0)
		lib.object_ids.erase(deep.object_id)
		lib.object_ids.append(deep.object_id)
		e.interactive_seats = [0]
		var offered: Array = []
		_cast(e, "Demonic Tutor", [], func(dec: PlayerDecision) -> Variant:
			offered.append_array(dec.candidates)
			return dec.candidates.back())
		assert_eq(offered.size(), 2 if rule == "" else (1 if rule == "Aven Mindcensor" else 0), rule + str(offered))
		assert_eq(Play.hand(e, 0), 1 if rule in ["", "Aven Mindcensor"] else 0, rule + " hand")
