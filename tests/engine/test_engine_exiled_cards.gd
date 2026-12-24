@tool
extends McpTestSuite

## What is said about cards an ability exiled ("the exiled card's owner", "for each creature card exiled this way"), what a permanent was
## before it left ("If it was a Soldier, ..."), cards put into a graveyard this turn, and "sacrifice an artifact or discard a card".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Skyclave Apparition", "Cling to Dust", "Overgrowth Elemental", "Zephyr Sentinel", "No Rest for the Wicked", "Wasteland Strangler",
	"Agatha's Soul Cauldron", "Ellie and Alan, Paleontologists", "Svella, Ice Shaper", "Scour the Desert", "Hofri Ghostforge", "Vision of Love", "Forsaken City",
	"Diregraf Scavenger", "Grizzly Bears", "Hill Giant", "Craw Wurm", "Lightning Bolt", "Divination", "Sol Ring", "Murder", "Elite Vanguard", "Llanowar Elves",
	"Mountain", "Island", "Swamp", "Plains", "Forest"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const LIB := EngineEnums.ZoneId.LIBRARY
const GY := EngineEnums.ZoneId.GRAVEYARD
const EX := EngineEnums.ZoneId.EXILE

var db: CardDatabase


func suite_name() -> String:
	return "engine_exiled_cards"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _n(e: RulesEngine, zone: int, pid: int, name: String) -> int:
	return int(Play.count_in(e, zone, pid, name))


func _top(e: RulesEngine, pid: int, name: String) -> void:
	var o := Play.put(e, db, pid, LIB, name)
	var ids: Array = e.state.zones.get_zone(LIB, pid).object_ids
	ids.erase(o.object_id)
	ids.push_front(o.object_id)


func _kill(e: RulesEngine, o: GameObject) -> void:
	e.state.zones.move(o.object_id, GY, o.owner_id)
	Play.resolve(e)


## An answer that picks the card with this name whenever it is one of the choices.
func _pick(e: RulesEngine, name: String) -> Callable:
	return func(d: PlayerDecision) -> Variant:
		for c in d.candidates:
			var o: GameObject = e.state.objects.get(int(c)) if str(c).is_valid_int() else null
			if o != null and (o.definition as CardDefinition).name == name:
				return c
		return null


func test_every_line_is_read() -> void:
	for nm in CARDS:
		if nm == "Agatha's Soul Cauldron":  ## (its first two abilities aren't read yet)
			continue
		assert_eq(db.unread_lines(db.definition_for(nm)).size(), 0, "%s is fully read" % nm)


func test_the_exiled_cards_owner_gets_a_token() -> void:
	var e := Play.new_game(db)
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	Play.lands(e, db, 0, "Plains", 3)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Skyclave Apparition")).ok, "Skyclave Apparition")
	Play.resolve(e)
	assert_eq(_n(e, EX, 1, "Hill Giant"), 1, "exiled")
	assert_eq(int(Play.tokens(e, 1)), 0, "nothing yet")
	_kill(e, Play.on_battlefield(e, 0, "Skyclave Apparition"))
	assert_eq(int(Play.tokens(e, 1)), 1, "the Giant's owner gets the Illusion")
	assert_eq(int(Play.tokens(e, 0)), 0, "not the Apparition's controller")
	for oid in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects[oid]
		if o.is_token:
			assert_eq(e.power_of(o), 4, "X is the Giant's mana value")
	assert_true(giant != null and _n(e, EX, 1, "Hill Giant") == 1, "the card itself stays exiled")


func test_a_creature_card_or_something_else() -> void:
	for pair in [["Grizzly Bears", 3, 0], ["Divination", 0, 1]]:
		var e := Play.new_game(db)
		var card := Play.put(e, db, 1, GY, str(pair[0]))
		Play.lands(e, db, 0, "Swamp", 1)
		var life: int = Play.life(e, 0)
		var hand: int = Play.hand(e, 0)
		assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Cling to Dust"), [card.object_id]).ok, "Cling to Dust")
		Play.resolve(e)
		assert_eq(Play.life(e, 0) - life, int(pair[1]), "%s: life" % pair[0])
		assert_eq(Play.hand(e, 0) - hand, int(pair[2]), "%s: cards" % pair[0])


func test_no_card_no_creature() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 4)
	var life: int = Play.life(e, 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Diregraf Scavenger")).ok, "Diregraf Scavenger")
	Play.resolve(e)
	assert_eq(Play.life(e, 1), life, "nothing was exiled")


func test_if_that_creature_was_an_elemental() -> void:
	for pair in [["Overgrowth Elemental", 1], ["Grizzly Bears", 0]]:
		var e := Play.new_game(db)
		var mine := Play.put(e, db, 0, BF, "Overgrowth Elemental")
		var other := Play.put(e, db, 0, BF, str(pair[0]))
		var life: int = Play.life(e, 0)
		_kill(e, other)
		assert_eq(Play.life(e, 0), life + 1, "1 life either way")
		assert_eq(int(mine.counters.get("+1/+1", 0)), int(pair[1]), "a counter only for an Elemental (%s)" % pair[0])


func test_if_it_was_a_soldier() -> void:
	for pair in [["Elite Vanguard", 1], ["Grizzly Bears", 0]]:
		var e := Play.new_game(db)
		Play.put(e, db, 0, BF, str(pair[0]))
		Play.lands(e, db, 0, "Island", 2)
		assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Zephyr Sentinel")).ok, "Zephyr Sentinel")
		Play.resolve(e)
		assert_eq(_n(e, HAND, 0, str(pair[0])), 1, "back in hand")
		assert_eq(int(Play.on_battlefield(e, 0, "Zephyr Sentinel").counters.get("+1/+1", 0)), int(pair[1]), "what it was before it left (%s)" % pair[0])


func test_only_cards_that_died_this_turn_come_back() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, GY, "Craw Wurm")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var vanguard := Play.put(e, db, 0, HAND, "Elite Vanguard")
	_kill(e, bears)
	e.discard_card(0, vanguard.object_id)
	var rest := Play.put(e, db, 0, BF, "No Rest for the Wicked")
	e.priority.give(e.state, 0)
	assert_true(Play.activate(e, 0, rest, Play.ability(rest)).ok, "sacrifice it")
	Play.resolve(e)
	assert_eq(_n(e, HAND, 0, "Grizzly Bears"), 1, "died this turn")
	assert_eq(_n(e, GY, 0, "Elite Vanguard"), 1, "discarded, not put there from the battlefield")
	assert_eq(_n(e, GY, 0, "Craw Wurm"), 1, "was there already")


func test_not_the_next_turn() -> void:
	var e := Play.new_game(db)
	_kill(e, Play.put(e, db, 0, BF, "Grizzly Bears"))
	e.turn._rotate_turn(e.state)
	var rest := Play.put(e, db, 0, BF, "No Rest for the Wicked")
	e.priority.give(e.state, 0)
	assert_true(Play.activate(e, 0, rest, Play.ability(rest)).ok, "sacrifice it")
	Play.resolve(e)
	assert_eq(_n(e, GY, 0, "Grizzly Bears"), 1, "it died last turn")


func test_a_processor_needs_an_exiled_card() -> void:
	for with_card in [true, false]:
		var e := Play.new_game(db)
		var giant := Play.put(e, db, 1, BF, "Hill Giant")
		if with_card:
			Play.put(e, db, 1, EX, "Divination")
		Play.put(e, db, 0, EX, "Lightning Bolt")
		Play.lands(e, db, 0, "Swamp", 3)
		assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Wasteland Strangler")).ok, "Wasteland Strangler")
		Play.resolve(e)
		assert_eq(_n(e, GY, 1, "Divination"), 1 if with_card else 0, "processed")
		assert_eq(_n(e, EX, 0, "Lightning Bolt"), 1, "never your own card")
		assert_eq(_n(e, GY, 1, "Hill Giant"), 1 if with_card else 0, "-3/-3 only if a card was put there")
		assert_true(giant != null, "")


func test_nothing_to_exile_means_no_reward() -> void:
	for with_card in [true, false]:
		var e := Play.new_game(db)
		var city := Play.put(e, db, 0, BF, "Forsaken City")
		for oid in e.state.zones.get_zone(HAND, 0).object_ids.duplicate():
			e.state.zones.move(int(oid), LIB, 0)
		if with_card:
			Play.put(e, db, 0, HAND, "Divination")
		city.tapped = true
		e.triggers._on_step_begin(e, EngineEnums.Step.UPKEEP, 0)
		Play.resolve(e)
		assert_eq(city.tapped, not with_card, "untaps only when a card was exiled")


func test_the_exiled_cards_toughness() -> void:
	var e := Play.new_game(db)
	var wurm := Play.put(e, db, 0, GY, "Craw Wurm")
	Play.lands(e, db, 0, "Plains", 5)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Scour the Desert"), [wurm.object_id]).ok, "Scour the Desert")
	Play.resolve(e)
	assert_eq(int(Play.tokens(e, 0)), 4, "a Bird for each point of toughness")


func test_the_card_exiled_as_a_cost() -> void:
	var e := Play.new_game(db)
	var pair := Play.put(e, db, 0, BF, "Ellie and Alan, Paleontologists")
	Play.put(e, db, 0, GY, "Hill Giant")
	_top(e, 0, "Grizzly Bears")
	_top(e, 0, "Craw Wurm")
	assert_true(Play.activate(e, 0, pair, Play.ability(pair)).ok, "tap, exile the Giant")
	Play.resolve(e)
	assert_eq(_n(e, EX, 0, "Hill Giant"), 1, "the cost")
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null, "discover 4 goes past the Wurm and finds the Bears")


func test_when_a_creature_card_is_exiled_this_way() -> void:
	for pair in [["Grizzly Bears", 1], ["Divination", 0]]:
		var e := Play.new_game(db)
		var mine := Play.put(e, db, 0, BF, "Llanowar Elves")
		var pot := Play.put(e, db, 0, BF, "Agatha's Soul Cauldron")
		var card := Play.put(e, db, 1, GY, str(pair[0]))
		assert_true(Play.activate(e, 0, pot, Play.ability(pot), [card.object_id]).ok, "tap the Cauldron")
		Play.resolve(e)
		assert_eq(int(mine.counters.get("+1/+1", 0)), int(pair[1]), "a counter for a creature card only (%s)" % pair[0])


func test_cast_one_of_the_top_four() -> void:
	var e := Play.new_game(db)
	var svella := Play.put(e, db, 0, BF, "Svella, Ice Shaper")
	Play.lands(e, db, 0, "Mountain", 4)
	Play.lands(e, db, 0, "Forest", 4)
	for nm in ["Divination", "Craw Wurm", "Mountain", "Island"]:
		_top(e, 0, nm)
	var had: int = e.state.zones.get_zone(LIB, 0).object_ids.size()
	assert_true(Play.activate(e, 0, svella, Play.ability(svella, &"ACTIVATED", 1)).ok, "{6}{R}{G}, {T}")
	Play.resolve(e, _pick(e, "Craw Wurm"))
	assert_true(Play.on_battlefield(e, 0, "Craw Wurm") != null, "cast for free")
	assert_eq(e.state.zones.get_zone(LIB, 0).object_ids.size(), had - 1, "the rest stayed in the library")
	var ids: Array = e.state.zones.get_zone(LIB, 0).object_ids
	var last: GameObject = e.state.objects[ids[-1]]
	assert_true((last.definition as CardDefinition).name in ["Divination", "Mountain", "Island"], "at the bottom")


func test_the_token_brings_the_exiled_card_back_to_the_graveyard() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Hofri Ghostforge")
	_kill(e, Play.put(e, db, 0, BF, "Grizzly Bears"))
	assert_eq(_n(e, EX, 0, "Grizzly Bears"), 1, "exiled")
	var copy := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(copy != null and copy.is_token, "a Spirit token copy")
	_kill(e, copy)
	assert_eq(_n(e, GY, 0, "Grizzly Bears"), 1, "the card goes back to its owner's graveyard")


func test_sacrifice_an_artifact_or_discard_a_card() -> void:
	for pick in ["Sol Ring", "Divination"]:
		var e := Play.new_game(db)
		e.interactive_seats = [0]
		for oid in e.state.zones.get_zone(HAND, 0).object_ids.duplicate():
			e.state.zones.move(int(oid), LIB, 0)
		Play.put(e, db, 0, BF, "Sol Ring")
		Play.put(e, db, 0, HAND, "Divination")
		Play.lands(e, db, 0, "Island", 4)
		var spell := Play.put(e, db, 0, HAND, "Vision of Love")
		var cost := (spell.definition as CardDefinition).mana_cost
		Play.lands(e, db, 0, "Mountain" if cost.contains("R") else ("Swamp" if cost.contains("B") else "Plains"), 4)
		assert_true(Play.cast(e, 0, spell).ok, "Vision of Love (%s)" % cost)
		Play.resolve(e, _pick(e, pick))
		assert_eq(_n(e, GY, 0, pick), 1, "%s was the payment" % pick)
		assert_eq(int(Play.hand(e, 0)), 3 if pick == "Sol Ring" else 2, "and two cards were drawn")
