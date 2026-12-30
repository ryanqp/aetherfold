@tool
extends McpTestSuite

## Draws that are something else instead, and draws that can't happen, with real cards (CR 121, 614.11), and losing for drawing from an empty
## library (CR 704.5b).

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const GY := EngineEnums.ZoneId.GRAVEYARD
const LIB := EngineEnums.ZoneId.LIBRARY

const CARDS := ["Laboratory Maniac", "Narset, Parter of Veils", "Notion Thief", "Underrealm Lich", "Words of Wilding", "Words of War", "Plagiarize", "Alms Collector",
	"Teferi's Ageless Insight", "Obstinate Familiar", "Quantum Riddler", "Blood Scrivener", "Spirit of the Labyrinth", "Thought Reflection", "Eruth, Tormented Prophet"]
const BODIES := ["Concentrate", "Grizzly Bears", "Island", "Mountain", "Forest", "Swamp", "Hill Giant", "Howling Mine", "Brainstorm", "Divination"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_draw_rules"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _game(theirs: Array = [], mine: Array = []) -> RulesEngine:
	var e := Play.new_game(db)
	for n in mine:
		Play.put(e, db, 0, BF, n)
	for n in theirs:
		Play.put(e, db, 1, BF, n)
	return e


func _concentrate(e: RulesEngine, answer: Callable = Callable()) -> void:
	Play.lands(e, db, 0, "Island", 4)
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Concentrate"))
	assert_true(r.ok, r.error)
	assert_ne(e.state.mode, EngineEnums.EngineMode.PAYING_COSTS)
	Play.resolve(e, answer)
	assert_eq(Play.count_in(e, GY, 0, "Concentrate"), 1, "it has resolved")


func _empty(e: RulesEngine, pid: int) -> void:
	for oid in (e.state.zones.get_zone(LIB, pid) as Zone).object_ids.duplicate():
		e.state.zones.move(int(oid), EngineEnums.ZoneId.EXILE, pid)


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


func test_empty_library() -> void:
	var e := _game()
	_empty(e, 0)
	assert_false(e.state.players[0].lost, "an empty library alone is fine")
	_concentrate(e)
	assert_true(e.state.players[0].lost, "drew from an empty library")
	var w := _game([], ["Laboratory Maniac"])
	_empty(w, 0)
	_concentrate(w)
	assert_true(w.is_over())
	assert_false(w.state.players[0].lost, "the Maniac wins instead")
	assert_true(w.state.players[1].lost)
	## The draw step
	var d := _game()
	_empty(d, 1)
	for _i in 30:
		if d.is_over():
			break
		Play.resolve(d)
		d.submit(Fixtures.pass_priority(int(d.state.awaiting.get("player_id", d.state.priority_player_id))))
	assert_true(d.state.players[1].lost)
	assert_eq(d.state.turn_number, 4)


func test_more_cards() -> void:
	var e := _game([], ["Thought Reflection"])
	_concentrate(e)
	assert_eq(Play.hand(e, 0), 6)
	assert_eq(e.state.players[0].draws_this_turn, 6)
	var two := _game([], ["Thought Reflection", "Teferi's Ageless Insight"])
	two.draw_card(0)
	assert_eq(Play.hand(two, 0), 4, "each of them once per draw (CR 614.5)")
	## The first draw of your draw step is left alone
	var t := _game(["Teferi's Ageless Insight"])
	Play.to_step(t, EngineEnums.Step.END)
	t.submit(Fixtures.pass_priority(int(t.state.awaiting.get("player_id", 0))))
	Play.to_step(t, EngineEnums.Step.DRAW)
	assert_eq(t.state.active_player_id, 1)
	assert_eq(Play.hand(t, 1), 1)
	t.draw_card(1)
	assert_eq(Play.hand(t, 1), 3)
	var s := _game([], ["Blood Scrivener"])
	s.draw_card(0)
	Play.resolve(s)
	assert_eq(Play.hand(s, 0), 2)
	assert_eq(Play.life(s, 0), 39)
	s.draw_card(0)
	assert_eq(Play.hand(s, 0), 3, "with cards in hand it's an ordinary draw")
	var q := _game([], ["Quantum Riddler"])
	Play.resolve(q)
	assert_eq(Play.hand(q, 0), 2, "its own enters trigger draws one more")
	_concentrate(q)
	assert_eq(Play.hand(q, 0), 5, "with two in hand it says nothing")
	for oid in (q.state.zones.get_zone(HAND, 0) as Zone).object_ids.duplicate():
		q.state.zones.move(int(oid), LIB, 0)
	Play.lands(q, db, 0, "Island", 3)
	assert_true(Play.cast(q, 0, Play.put(q, db, 0, HAND, "Divination")).ok)
	Play.resolve(q)
	assert_eq(Play.hand(q, 0), 3, "two plus one, looked at once")


func test_limits() -> void:
	var e := _game(["Narset, Parter of Veils"])
	_concentrate(e)
	assert_eq(Play.hand(e, 0), 1)
	e.draw_card(1)
	e.draw_card(1)
	assert_eq(Play.hand(e, 1), 2, "her controller draws as they like")
	var s := _game([], ["Spirit of the Labyrinth"])
	_concentrate(s)
	assert_eq(Play.hand(s, 0), 1)


func test_someone_else_draws() -> void:
	var e := _game(["Notion Thief"])
	_concentrate(e)
	assert_eq(Play.hand(e, 0), 0)
	assert_eq(Play.hand(e, 1), 3)
	var a := _game(["Alms Collector"])
	_concentrate(a)
	assert_eq([Play.hand(a, 0), Play.hand(a, 1)], [1, 1])
	a.draw_card(0)
	assert_eq([Play.hand(a, 0), Play.hand(a, 1)], [2, 1], "one card is left alone")
	var p := _game()
	Play.lands(p, db, 0, "Island", 4)
	assert_true(Play.cast(p, 0, Play.put(p, db, 0, HAND, "Plagiarize"), [1000001]).ok)
	Play.resolve(p)
	p.draw_card(1)
	assert_eq([Play.hand(p, 0), Play.hand(p, 1)], [1, 0])
	Play.to_step(p, EngineEnums.Step.END)
	p.submit(Fixtures.pass_priority(0))
	Play.to_step(p, EngineEnums.Step.DRAW)
	assert_eq([Play.hand(p, 0), Play.hand(p, 1)], [1, 1], "only that turn")


func test_choices_instead() -> void:
	var e := _game([], ["Underrealm Lich"])
	for i in 3:
		var card := Play.put(e, db, 0, LIB, ["Grizzly Bears", "Hill Giant", "Swamp"][i])
		var lib: Zone = e.state.zones.get_zone(LIB, 0)
		lib.object_ids.erase(card.object_id)
		lib.object_ids.push_front(card.object_id)
	e.interactive_seats = [0]
	var asked: Array = []
	_concentrate(e, func(dec: PlayerDecision) -> Variant:
		asked.append(dec.prompt)
		for c in dec.candidates:
			if e.state.objects.get(int(c)) != null and (e.state.objects[int(c)] as GameObject).definition.name == "Hill Giant":
				return c
		return null)
	assert_eq(asked.size(), 3, "asked for each card: %s" % str(asked))
	assert_eq(Play.hand(e, 0), 3)
	assert_eq(Play.count_in(e, HAND, 0, "Hill Giant"), 1)
	assert_eq((e.state.zones.get_zone(GY, 0) as Zone).size(), 7, "six cards and Concentrate")
	assert_eq(e.state.players[0].draws_this_turn, 0, "none of it was a draw")
	## "you may skip that draw instead"
	var f := _game([], ["Obstinate Familiar"])
	f.interactive_seats = [0]
	var n := [0]
	_concentrate(f, func(_dec: PlayerDecision) -> Variant:
		n[0] += 1
		return true if n[0] == 2 else false)
	assert_eq(n[0], 3)
	assert_eq(Play.hand(f, 0), 2, "one of the three skipped")
	## The bot doesn't skip
	var b := _game([], ["Obstinate Familiar"])
	_concentrate(b)
	assert_eq(Play.hand(b, 0), 3)


func test_next_draw_this_turn() -> void:
	var e := _game([], ["Words of Wilding"])
	Play.lands(e, db, 0, "Forest", 2)
	var words: GameObject = null
	for oid in e.state.zones.get_zone(BF).object_ids:
		if (e.state.objects[oid] as GameObject).definition.name == "Words of Wilding":
			words = e.state.objects[oid]
	for _i in 2:
		assert_true(Play.activate(e, 0, words, Play.ability(words)).ok)
		Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0)
	_concentrate(e)
	assert_eq(Play.tokens(e, 0), 2, "one Bear for each activation")
	assert_eq(Play.hand(e, 0), 1)
	var w := _game([], ["Words of War"])
	Play.lands(w, db, 0, "Mountain", 1)
	for oid in w.state.zones.get_zone(BF).object_ids:
		if (w.state.objects[oid] as GameObject).definition.name == "Words of War":
			words = w.state.objects[oid]
	assert_true(Play.activate(w, 0, words, Play.ability(words), [1000001]).ok)
	Play.resolve(w)
	assert_eq(Play.life(w, 1), 40, "not yet")
	_concentrate(w)
	assert_eq(Play.life(w, 1), 38)
	assert_eq(Play.hand(w, 0), 2)


func test_exiled_instead() -> void:
	var e := _game([], ["Eruth, Tormented Prophet"])
	e.draw_card(0)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 0)
	assert_eq(Play.count_in(e, EngineEnums.ZoneId.EXILE, 0, "Island"), 2)
	var card: GameObject = e.state.objects[(e.state.zones.get_zone(EngineEnums.ZoneId.EXILE, 0) as Zone).object_ids[0]]
	var a := GameAction.new()
	a.kind = GameAction.Kind.PLAY_LAND
	a.player_id = 0
	a.object_id = card.object_id
	assert_true(e.submit(a).ok, "it may be played this turn")
