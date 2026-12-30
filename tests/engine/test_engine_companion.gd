@tool
extends McpTestSuite
## Companions (CR 702.139): what a deck must look like, how one is imported, and putting it into your hand.

const Play := preload("res://tests/engine/catalog_play.gd")

const FRIENDS := ["Gyruda, Doom of Depths", "Jegantha, the Wellspring", "Kaheera, the Orphanguard", "Keruga, the Macrosage", "Lurrus of the Dream-Den", "Lutri, the Spellchaser",
	"Obosh, the Preypiercer", "Umori, the Collector", "Yorion, Sky Nomad", "Zirda, the Dawnwaker"]
const CARDS := ["Grizzly Bears", "Hill Giant", "Llanowar Elves", "Sol Ring", "Lightning Bolt", "Counterspell", "Forest", "Mountain", "Island", "Plains", "Strip Mine",
	"Serra Avenger", "Bonesplitter", "Tarmogoyf", "Savannah Lions", "Woodland Changeling", "Regal Caracal", "Fire // Ice", "Krenko, Mob Boss", "Ghostly Prison",
	"Glorious Anthem", "Wall of Stone", "Kenrith, the Returned King", "Runeclaw Bear", "Shivan Dragon"]
const HAND := EngineEnums.ZoneId.HAND
const BF := EngineEnums.ZoneId.BATTLEFIELD

var db: CardDatabase


func suite_name() -> String:
	return "engine_companion"


func setup() -> void:
	db = Play.load_db(PackedStringArray(FRIENDS + CARDS))


func _row(card: String) -> Dictionary:
	return DemoSetup._row_of(db.definition_for(card))


func _fault(friend: String, cards: Array) -> String:
	return CommanderValidator.new().companion_fault(_row(friend), cards.map(func(n: String) -> Dictionary: return _row(n)), PackedStringArray(["W", "U", "B", "R", "G"]))


## These cards fit, and each of those breaks it.
func _fits(friend: String, good: Array, bad: Array) -> void:
	assert_eq(_fault(friend, good), "", friend)
	for n in bad:
		assert_true(_fault(friend, good + [n]).begins_with(str(db.definition_for(n).name)), "%s and %s: %s" % [friend, n, _fault(friend, good + [n])])


func test_the_conditions() -> void:
	_fits("Gyruda, Doom of Depths", ["Grizzly Bears", "Hill Giant", "Forest", "Counterspell"], ["Sol Ring", "Ghostly Prison"])
	_fits("Obosh, the Preypiercer", ["Sol Ring", "Forest", "Ghostly Prison", "Lightning Bolt"], ["Grizzly Bears", "Hill Giant"])
	_fits("Keruga, the Macrosage", ["Hill Giant", "Forest", "Ghostly Prison"], ["Lightning Bolt", "Grizzly Bears"])
	_fits("Lurrus of the Dream-Den", ["Sol Ring", "Forest", "Grizzly Bears", "Fire // Ice"], ["Ghostly Prison", "Hill Giant"])
	_fits("Kaheera, the Orphanguard", ["Savannah Lions", "Woodland Changeling", "Regal Caracal", "Lightning Bolt", "Forest"], ["Grizzly Bears", "Llanowar Elves"])
	## (what asks about a split card's mana symbols sees those of both halves: {1} twice, CR 709.4b)
	_fits("Jegantha, the Wellspring", ["Grizzly Bears", "Hill Giant", "Sol Ring", "Forest"], ["Counterspell", "Krenko, Mob Boss", "Fire // Ice"])
	_fits("Umori, the Collector", ["Grizzly Bears", "Hill Giant", "Forest"], ["Lightning Bolt", "Sol Ring"])
	_fits("Zirda, the Dawnwaker", ["Llanowar Elves", "Sol Ring", "Forest", "Strip Mine", "Bonesplitter", "Lightning Bolt", "Krenko, Mob Boss"], ["Grizzly Bears", "Ghostly Prison"])


func test_never_a_companion_in_commander() -> void:
	assert_true(_fault("Lutri, the Spellchaser", ["Forest"]).contains("banned"))
	assert_true(_fault("Yorion, Sky Nomad", ["Forest"]).contains("100 cards"))
	assert_true(_fault("Grizzly Bears", ["Forest"]).contains("no companion ability"))
	var red := CommanderValidator.new().companion_fault(_row("Lurrus of the Dream-Den"), [_row("Mountain")], PackedStringArray(["R"]))
	assert_true(red.contains("outside your commander's color identity"), red)


func test_imports_find_the_companion() -> void:
	var text := "Commander\n1 Kenrith, the Returned King\n\nCompanion\n1 Lurrus of the Dream-Den (IKO) 226\n\nDeck\n1 Sol Ring\n98 Plains\n\nSideboard\n1 Lurrus of the Dream-Den (IKO) 226\n"
	var deck := TextDeckParser.new().parse(text)
	assert_eq([str(deck.companion.get("name", "")), deck.total_cards()], ["Lurrus of the Dream-Den", 100])
	assert_eq((deck.companion["printing"] as Dictionary).get("collector_number"), "226")
	assert_true(deck.unique_names().has("Lurrus of the Dream-Den"))
	var again := NormalizedDeck.from_dict(JSON.parse_string(JSON.stringify(deck.to_dict())))
	assert_eq(str(again.companion.get("name", "")), "Lurrus of the Dream-Den")
	assert_eq(RemoteDeckCheck.problem(deck.to_dict()), "")
	assert_ne(RemoteDeckCheck.problem({"companion": "x"}), "")
	assert_eq(str(TextDeckParser.new().parse(DeckStore.export_text(deck.to_dict())).companion.get("name", "")), "Lurrus of the Dream-Den", "written out and read back")
	var mox := MoxfieldImporter.parse({"name": "Cats", "boards": {
		"commanders": {"count": 1, "cards": {"a": {"quantity": 1, "card": {"name": "Kenrith, the Returned King"}}}},
		"mainboard": {"count": 1, "cards": {"b": {"quantity": 99, "card": {"name": "Plains"}}}},
		"companions": {"count": 1, "cards": {"c": {"quantity": 1, "card": {"name": "Kaheera, the Orphanguard", "set": "iko", "cn": "224"}}}}}})
	assert_eq([str(mox.companion.get("name", "")), mox.total_cards()], ["Kaheera, the Orphanguard", 100])
	var arch := ArchidektImporter.parse({"name": "X", "cards": [
		{"quantity": 1, "categories": ["Commander"], "card": {"oracleCard": {"name": "Kenrith, the Returned King"}}},
		{"quantity": 1, "categories": ["Ramp"], "companion": true, "card": {"oracleCard": {"name": "Lurrus of the Dream-Den"}}}]})
	assert_eq([str(arch.companion.get("name", "")), arch.total_cards()], ["Lurrus of the Dream-Den", 1])


func test_the_deck_check_warns() -> void:
	var deck := NormalizedDeck.new()
	deck.add_commander("Kenrith, the Returned King")
	deck.add_main("Plains", 99)
	deck.set_companion("Lurrus of the Dream-Den")
	var rows := {}
	for n in deck.unique_names():
		rows[n] = _row(n).merged({"commander_legal": true, "faces": []})
	var v := CommanderValidator.new().validate(deck, rows)
	assert_eq(Array(v["errors"]), [])
	assert_true("\n".join(v["warnings"]).contains("Kenrith, the Returned King breaks its condition"), str(v["warnings"]))


func _demo(commander: String, friend: String, card: String) -> DemoSetup:
	var d := DemoSetup.new()
	d.db = db
	for i in 2:
		var list := DeckList.new()
		list.library.append({"name": card if i == 0 else "Island", "count": 99})
		if i == 0:
			list.companion = {"name": friend}
			d.krenko_list = list
		else:
			d.talrand_list = list
	d.human_commanders = PackedStringArray([commander])
	d.rival_commanders = PackedStringArray(["Kenrith, the Returned King"])
	return d


func _friend_card(s: GameSession, side: Dictionary) -> Dictionary:
	for c in side.get("command", []):
		if bool((c as Dictionary).get("companion", false)):
			return c
	return {}


func test_the_companion_at_the_table() -> void:
	var s := GameSession.new()
	s.start_with_demo(_demo("Krenko, Mob Boss", "Obosh, the Preypiercer", "Mountain"), 5)
	assert_eq(_friend_card(s, s.view.you), {}, "Krenko costs four, and Obosh is black too")
	assert_true(s.history.lines.any(func(l: Variant) -> bool: return str(l).contains("Krenko's companion: Black is outside") or str(l).contains("companion: Black is outside")), str(s.history.lines))
	s = GameSession.new()
	s.start_with_demo(_demo("Kenrith, the Returned King", "Obosh, the Preypiercer", "Mountain"), 5)
	var e := s.engine
	assert_true(s.history.lines.any(func(l: Variant) -> bool: return str(l).contains("companion is Obosh")), str(s.history.lines))
	s.keep_hand(0)
	var card := _friend_card(s, s.view.you)
	assert_eq(str(card.get("name", "")), "Obosh, the Preypiercer")
	assert_false(bool(card.get("playable", true)), "no mana yet")
	assert_eq(e.legal_actions(0).filter(func(a: GameAction) -> bool: return a.object_id == int(str(card["id"]))), [])
	for i in 3:
		Play.put(e, db, 0, BF, "Mountain")
	s.rebuild_view()
	card = _friend_card(s, s.view.you)
	assert_true(bool(card.get("playable", false)))
	var menu := s.card_menu(int(str(card["id"])))
	assert_eq(menu.size(), 1, str(menu))
	var had := e.hand_size(0)
	assert_true(s.submit(menu[0]["action"]).ok, s.last_error)
	assert_eq([e.hand_size(0), Play.count_in(e, HAND, 0, "Obosh, the Preypiercer")], [had + 1, 1])
	assert_eq(_friend_card(s, s.view.you), {}, "once")
	assert_eq(e.state.players[0].companion, 0)
	assert_eq(e.state.objects.values().filter(func(o: GameObject) -> bool: return o.zone == BF and o.tapped).size(), 3, "{3} was paid")


func test_it_waits_for_a_restart() -> void:
	var s := GameSession.new()
	s.start_with_demo(_demo("Kenrith, the Returned King", "Obosh, the Preypiercer", "Mountain"), 5)
	s.keep_hand(0)
	var e := s.engine
	e.state.restart = {"by": 0, "cards": []}
	AbilityExecutor.Gannet.restart(e)
	assert_eq(str(_friend_card(s, s.view.you).get("name", "")), "Obosh, the Preypiercer")
	assert_eq(e.library_size(0) + e.hand_size(0), 99)


func test_only_in_your_main_phase() -> void:
	var s := GameSession.new()
	s.skip_ai = true
	s.start_with_demo(_demo("Kenrith, the Returned King", "Obosh, the Preypiercer", "Mountain"), 5)
	s.keep_hand(0)
	s.as_seat(1, func() -> void: s.keep_hand(1))
	var e := s.engine
	for i in 3:
		Play.put(e, db, 0, BF, "Mountain")
	assert_eq(str(_friend_card(s, s.view.you).get("name", "")), "Obosh, the Preypiercer")
	var a := GameAction.new()
	a.kind = GameAction.Kind.SPECIAL
	a.player_id = 0
	a.object_id = e.state.players[0].companion
	a.extra = {"special": "companion"}
	e.state.active_player_id = 1
	assert_false(e.submit(a).ok, "not in their turn")
	e.state.active_player_id = 0
	assert_true(e.submit(a).ok)
	assert_false(e.submit(a).ok, "and only once")
