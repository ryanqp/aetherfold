@tool
extends McpTestSuite

## Searching other players' zones, several zones at once, and by name: engine/abilities/search_effects.gd (CR 701.19).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Bribery", "Counterbore", "Surgical Extraction", "Eradicate", "Dragonstorm", "Jester's Cap", "Lightning Bolt", "Gigantoplasm", "Finale of Devastation",
	"Grizzly Bears", "Hill Giant", "Craw Wurm", "Shivan Dragon", "Mountain", "Island", "Forest", "Swamp", "Quash", "Tooth and Nail", "Acquire", "Sol Ring", "Lobotomy", "Buried Alive"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const LIB := EngineEnums.ZoneId.LIBRARY
const GY := EngineEnums.ZoneId.GRAVEYARD
const EX := EngineEnums.ZoneId.EXILE

var db: CardDatabase


func suite_name() -> String:
	return "engine_searches"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS + NAMED)


func _n(e: RulesEngine, zone: int, pid: int, name: String) -> int:
	return int(Play.count_in(e, zone, pid, name))


func test_bribery_takes_their_creature() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, LIB, "Grizzly Bears")
	Play.put(e, db, 1, LIB, "Craw Wurm")
	Play.put(e, db, 0, LIB, "Shivan Dragon")
	Play.lands(e, db, 0, "Island", 5)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Bribery"), [TargetingManager.encode_player(1)]).ok, "Bribery")
	Play.resolve(e)
	var got := Play.on_battlefield(e, 0, "Craw Wurm")
	assert_true(got != null, "the best creature of theirs, under your control")
	assert_eq(got.owner_id if got != null else -1, 1, "it's still their card")
	assert_eq(_n(e, LIB, 0, "Shivan Dragon"), 1, "your own library is left alone")


func test_a_person_chooses_or_finds_nothing() -> void:
	for finds in [true, false]:
		var e := Play.new_game(db)
		e.interactive_seats = [0, 1]
		var bears := Play.put(e, db, 1, LIB, "Grizzly Bears")
		Play.put(e, db, 1, LIB, "Craw Wurm")
		Play.lands(e, db, 0, "Island", 5)
		assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Bribery"), [TargetingManager.encode_player(1)]).ok, "Bribery")
		Play.resolve(e, func(d: PlayerDecision) -> Variant: return bears.object_id if finds else false)
		assert_eq(Play.on_battlefield(e, 0, "Grizzly Bears") != null, finds, "the one you picked, or none (CR 701.19b)")
		assert_true(Play.on_battlefield(e, 0, "Craw Wurm") == null, "not another")


func test_every_card_of_that_name() -> void:
	var e := Play.new_game(db)
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	for z in [LIB, LIB, HAND, GY]:
		Play.put(e, db, 1, z, "Grizzly Bears")
	Play.put(e, db, 1, HAND, "Hill Giant")
	Play.put(e, db, 0, LIB, "Grizzly Bears")
	Play.lands(e, db, 0, "Swamp", 4)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Eradicate"), [bears.object_id]).ok, "Eradicate")
	Play.resolve(e)
	assert_eq(_n(e, EX, 1, "Grizzly Bears"), 5, "the creature and all four others")
	assert_eq(_n(e, HAND, 1, "Hill Giant"), 1, "nothing else")
	assert_eq(_n(e, LIB, 0, "Grizzly Bears"), 1, "nor yours")


func test_the_name_of_a_card_in_a_graveyard() -> void:
	var e := Play.new_game(db)
	var bolt := Play.put(e, db, 1, GY, "Lightning Bolt")
	Play.put(e, db, 1, LIB, "Lightning Bolt")
	Play.lands(e, db, 0, "Swamp", 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Surgical Extraction"), [bolt.object_id]).ok, "Surgical Extraction")
	Play.resolve(e)
	assert_eq(_n(e, EX, 1, "Lightning Bolt"), 2, "both Bolts")


func test_the_name_of_a_countered_spell() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, LIB, "Lightning Bolt")
	Play.put(e, db, 0, HAND, "Lightning Bolt")
	Play.lands(e, db, 0, "Mountain", 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [TargetingManager.encode_player(1)]).ok, "Bolt")
	Play.lands(e, db, 1, "Island", 5)
	e.priority.give(e.state, 1)
	var bolt_on_stack: StackEntry = (e.state.stack as MagicStack).top()
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Counterbore"), [bolt_on_stack.stack_id]).ok, "Counterbore")
	Play.resolve(e)
	assert_eq(int(Play.life(e, 1)), 40, "countered")
	assert_eq([_n(e, LIB, 0, "Lightning Bolt"), _n(e, HAND, 0, "Lightning Bolt")], [0, 0], "the others are gone too")


func test_your_library_and_or_graveyard() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, GY, "Hill Giant")
	Play.put(e, db, 0, LIB, "Craw Wurm")
	Play.lands(e, db, 0, "Forest", 6)
	var fin := Play.put(e, db, 0, HAND, "Finale of Devastation")
	assert_true(Play.cast(e, 0, fin, [], {"x": 4}).ok, "X = 4")
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null, "the Giant from the graveyard (mana value 4)")
	assert_true(Play.on_battlefield(e, 0, "Craw Wurm") == null, "the Wurm costs more than X")


func test_exile_three_cards_from_their_library() -> void:
	var e := Play.new_game(db)
	var cap := Play.put(e, db, 0, BF, "Jester's Cap")
	Play.lands(e, db, 0, "Island", 2)
	assert_true(Play.activate(e, 0, cap, Play.ability(cap), [TargetingManager.encode_player(1)]).ok, "Jester's Cap")
	Play.resolve(e)
	assert_eq((e.state.zones.get_zone(EX, 1) as Zone).object_ids.size() + (e.state.zones.get_zone(EX, 0) as Zone).object_ids.size(), 3, "three cards exiled")
	assert_eq((e.state.zones.get_zone(LIB, 1) as Zone).object_ids.size(), 7, "from their ten")


## --- Naming a card, and picking from a shown hand ------------------------------------------------------------------------

const NAMED := ["Cranial Extraction", "Cabal Therapy", "Treacherous Urge", "Inquisition of Kozilek", "Painful Memories", "Nightsnare", "Lobotomy", "Vendilion Clique",
	"Memoricide", "Deep-Cavern Bat", "Terminate"]


func test_naming_any_card_in_the_game() -> void:
	var e := Play.new_game(db)
	e.cards = db
	e.interactive_seats = [0, 1]
	Play.put(e, db, 1, LIB, "Craw Wurm")
	Play.put(e, db, 1, HAND, "Craw Wurm")
	Play.put(e, db, 1, HAND, "Hill Giant")
	Play.lands(e, db, 0, "Swamp", 4)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Cranial Extraction"), [TargetingManager.encode_player(1)]).ok, "Cranial Extraction")
	var asked := [0]
	Play.resolve(e, func(dec: PlayerDecision) -> Variant:
		if dec.any_name:
			asked[0] += 1
			## a land can't be named here, and neither can something that isn't a card
			for bad in ["Island", "No Such Card"]:
				var a := GameAction.new()
				a.kind = GameAction.Kind.SUBMIT_DECISION
				a.player_id = 0
				a.extra = {"choice": bad}
				assert_false(e.submit(a).ok, "%s can't be named" % bad)
			return "craw wurm"
		return null)
	assert_eq(asked[0], 1, "asked for a name once")
	assert_eq([_n(e, LIB, 1, "Craw Wurm"), _n(e, HAND, 1, "Craw Wurm"), _n(e, HAND, 1, "Hill Giant")], [0, 0, 1], "every Craw Wurm, nothing else")


func test_they_discard_all_cards_of_that_name() -> void:
	var e := Play.new_game(db)
	e.cards = db
	e.interactive_seats = [0]
	for n in ["Grizzly Bears", "Grizzly Bears", "Hill Giant"]:
		Play.put(e, db, 1, HAND, n)
	Play.lands(e, db, 0, "Swamp", 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Cabal Therapy"), [TargetingManager.encode_player(1)]).ok, "Cabal Therapy")
	Play.resolve(e, func(dec: PlayerDecision) -> Variant: return "Grizzly Bears" if dec.any_name else null)
	assert_eq([_n(e, GY, 1, "Grizzly Bears"), _n(e, HAND, 1, "Hill Giant")], [2, 1], "both Bears discarded")


func test_a_creature_out_of_their_hand() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, HAND, "Craw Wurm")
	Play.put(e, db, 1, HAND, "Lightning Bolt")
	Play.lands(e, db, 0, "Swamp", 5)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Treacherous Urge"), [TargetingManager.encode_player(1)]).ok, "Treacherous Urge")
	Play.resolve(e)
	var wurm := Play.on_battlefield(e, 0, "Craw Wurm")
	assert_true(wurm != null, "on your side")
	assert_true(wurm != null and e.has_keyword(wurm, "Haste"), "it gains haste")
	while e.state.step != EngineEnums.Step.END:
		e.turn._finish_step_and_enter_next()
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Craw Wurm") == null, "sacrificed at the next end step")
	assert_eq(_n(e, GY, 1, "Craw Wurm"), 1, "into its owner's graveyard")


func test_only_cards_that_fit_and_you_have_to_take_one() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	Play.put(e, db, 1, HAND, "Craw Wurm")
	var bolt := Play.put(e, db, 1, HAND, "Lightning Bolt")
	Play.put(e, db, 1, HAND, "Island")
	Play.lands(e, db, 0, "Swamp", 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Inquisition of Kozilek"), [TargetingManager.encode_player(1)]).ok, "Inquisition")
	Play.resolve(e, func(dec: PlayerDecision) -> Variant:
		assert_eq(dec.candidates, [bolt.object_id], "only the Bolt costs 3 or less and isn't a land")
		assert_false(dec.optional, "a card has to be chosen")
		return null)
	assert_eq(_n(e, GY, 1, "Lightning Bolt"), 1, "discarded")


func test_put_back_on_top_of_their_library() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, HAND, "Craw Wurm")
	Play.lands(e, db, 0, "Swamp", 2)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Painful Memories"), [TargetingManager.encode_player(1)]).ok, "Painful Memories")
	Play.resolve(e)
	var lib: Zone = e.state.zones.get_zone(LIB, 1)
	assert_eq(((e.state.objects[int(lib.object_ids[0])] as GameObject).definition as CardDefinition).name, "Craw Wurm", "their next draw")


func test_if_you_dont_choose_one() -> void:
	for takes in [true, false]:
		var e := Play.new_game(db)
		e.interactive_seats = [0]
		for n in ["Craw Wurm", "Hill Giant", "Grizzly Bears"]:
			Play.put(e, db, 1, HAND, n)
		Play.lands(e, db, 0, "Swamp", 4)
		assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Nightsnare"), [TargetingManager.encode_player(1)]).ok, "Nightsnare")
		Play.resolve(e, func(_dec: PlayerDecision) -> Variant: return null if takes else false)
		assert_eq(int(Play.hand(e, 1)), 2 if takes else 1, "one card of your choice, or two of theirs")


func test_every_copy_of_the_card_you_chose() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, HAND, "Craw Wurm")
	Play.put(e, db, 1, LIB, "Craw Wurm")
	Play.put(e, db, 1, GY, "Craw Wurm")
	Play.lands(e, db, 0, "Island", 2)
	Play.lands(e, db, 0, "Swamp", 2)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lobotomy"), [TargetingManager.encode_player(1)]).ok, "Lobotomy")
	Play.resolve(e)
	assert_eq(_n(e, EX, 1, "Craw Wurm"), 3, "from hand, library and graveyard")


func test_the_card_comes_back_when_the_bat_leaves() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, HAND, "Craw Wurm")
	Play.lands(e, db, 0, "Swamp", 4)
	Play.lands(e, db, 0, "Mountain", 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Deep-Cavern Bat")).ok, "Deep-Cavern Bat")
	Play.resolve(e)
	assert_eq(_n(e, EX, 1, "Craw Wurm"), 1, "exiled")
	var bat := Play.on_battlefield(e, 0, "Deep-Cavern Bat")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Terminate"), [bat.object_id]).ok, "Terminate")
	Play.resolve(e)
	assert_eq(_n(e, HAND, 1, "Craw Wurm"), 1, "back in their hand (CR 610.3)")
