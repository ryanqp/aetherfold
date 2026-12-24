@tool
extends McpTestSuite

## Real cards read by MoreWords and done by MoreEffects: doing something to any number of your things, what was done "this way", things chosen without
## being targeted, counters of any kind taken off, whole hands and graveyards exiled, and options of a "Choose one —" that ask something halfway.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const LIB := EngineEnums.ZoneId.LIBRARY

const CARDS := ["Izzet Charm", "Renounce", "Pitiless Carnage", "Into the Night", "Overwhelming Forces", "Rise of the Witch-king", "Scent of Jasmine", "Fiery Encore", "Atarka's Command",
	"Heartless Act", "Tolsimir Wolfblood", "March of Souls", "Siege Striker", "Tetsuko Umezawa, Fugitive", "Damning Verdict", "Frantic Search", "Necromancer's Covenant",
	"Noxious Gearhulk", "Luminate Primordial", "Cleric Class", "Craw Wurm", "Glissa Sunslayer", "Ixidor, Reality Sculptor", "Nev, the Practical Dean"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Memnite", "Lightning Bolt", "Divination", "Healing Salve", "Darksteel Myr", "Forest", "Plains", "Swamp", "Mountain", "Island"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_more_words"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _cast(e: RulesEngine, name: String, targets: Array = [], extra: Dictionary = {}) -> void:
	var done := Play.cast(e, 0, Play.put(e, db, 0, HAND, name), targets, extra)
	assert_true(done.ok, "%s: %s" % [name, done.error])


func _seat(pid: int) -> int:
	return TargetingManager.encode_player(pid)


func _all_lands(e: RulesEngine) -> void:
	for n in ["Forest", "Plains", "Swamp", "Mountain", "Island"]:
		Play.lands(e, db, 0, n, 4)


## Picks the cards of these names, one after the other, then stops.
func _picks(e: RulesEngine, names: Array) -> Callable:
	var left := names.duplicate()
	return func(d: PlayerDecision) -> Variant:
		if d.kind == &"OPTIONAL_YES_NO":
			return true
		for c in d.candidates:
			var o: GameObject = e.state.objects.get(int(c)) if str(c).is_valid_int() else null
			if o != null and not left.is_empty() and (o.definition as CardDefinition).name == str(left[0]):
				left.pop_front()
				return c
		return false


func test_all_read() -> void:
	for n in CARDS:
		var def := db.definition_for(n)
		assert_true(def != null, n)
		assert_eq(db.unread_lines(def), [], n)


# --- Options that ask something halfway -------------------------------------------------------------------------

func test_izzet_charm_draws_two_once_and_then_asks_what_to_discard() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	_all_lands(e)
	Play.put(e, db, 0, HAND, "Hill Giant")
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	var lib: Zone = e.state.zones.get_zone(LIB, 0)
	var had := lib.object_ids.size()
	_cast(e, "Izzet Charm", [], {"modes": [2]})
	Play.resolve(e, _picks(e, ["Hill Giant", "Grizzly Bears"]))
	assert_eq(had - lib.object_ids.size(), 2, "two cards drawn, not more")
	assert_eq([Play.count_in(e, GY, 0, "Hill Giant"), Play.count_in(e, GY, 0, "Grizzly Bears")], [1, 1], "the two chosen are discarded")


# --- Any number of things ---------------------------------------------------------------------------------------

func test_pitiless_carnage_draws_a_card_for_each_permanent_you_pick() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	_all_lands(e)
	for n in ["Grizzly Bears", "Hill Giant", "Memnite"]:
		Play.put(e, db, 0, BF, n)
	Play.put(e, db, 1, BF, "Grizzly Bears")
	var before := Play.hand(e, 0)
	_cast(e, "Pitiless Carnage")
	Play.resolve(e, _picks(e, ["Grizzly Bears", "Memnite"]))
	assert_eq(Play.hand(e, 0) - before, 2, "one card for each")
	assert_eq([Play.count_in(e, BF, 0, "Hill Giant"), Play.count_in(e, GY, 0, "Memnite"), Play.count_in(e, BF, 1, "Grizzly Bears")], [1, 1, 1])


func test_the_bot_doesnt_throw_its_things_away() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_cast(e, "Renounce")
	Play.resolve(e)
	assert_eq(bears.zone, BF)
	assert_eq(Play.life(e, 0), 40)


func test_renounce_gains_two_life_for_each() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	_all_lands(e)
	for n in ["Grizzly Bears", "Hill Giant", "Memnite"]:
		Play.put(e, db, 0, BF, n)
	_cast(e, "Renounce")
	Play.resolve(e, _picks(e, ["Grizzly Bears", "Hill Giant", "Memnite"]))
	assert_eq(Play.life(e, 0), 46)


func test_into_the_night_draws_that_many_plus_one() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	_all_lands(e)
	Play.put(e, db, 0, HAND, "Hill Giant")
	Play.put(e, db, 0, HAND, "Memnite")
	var before := Play.hand(e, 0)
	_cast(e, "Into the Night")
	Play.resolve(e, _picks(e, ["Hill Giant"]))
	assert_eq(Play.hand(e, 0) - before, 1, "one away, two drawn")
	assert_eq([Play.count_in(e, GY, 0, "Hill Giant"), Play.count_in(e, HAND, 0, "Memnite")], [1, 1])


func test_scent_of_jasmine_counts_only_the_white_cards_you_show() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	_all_lands(e)
	for n in ["Healing Salve", "Healing Salve", "Hill Giant"]:
		Play.put(e, db, 0, HAND, n)
	_cast(e, "Scent of Jasmine")
	var offered: Array = []
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		for c in d.candidates:
			var o: GameObject = e.state.objects.get(int(c)) if str(c).is_valid_int() else null
			if o != null:
				offered.append((o.definition as CardDefinition).name)
		return d.candidates[0] if offered.size() < 5 else false)
	assert_false(offered.any(func(t: String) -> bool: return t.contains("Hill Giant")), "a red card can't be shown")
	assert_eq(Play.life(e, 0), 44)
	assert_eq(Play.count_in(e, HAND, 0, "Healing Salve"), 2, "shown cards stay in hand")


func test_siege_striker_grows_for_each_creature_tapped() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	var striker := Play.put(e, db, 0, BF, "Siege Striker")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	assert_eq(Play.combat(e, [striker], {}, EngineEnums.Step.DECLARE_ATTACKERS, _picks(e, ["Grizzly Bears", "Hill Giant"])), "")
	assert_eq([bears.tapped, giant.tapped, e.power_of(striker), e.toughness_of(striker)], [true, true, 3, 3])


func test_frantic_search_untaps_up_to_three_lands() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	Play.lands(e, db, 0, "Island", 3)
	_cast(e, "Frantic Search")
	var islands: Array = e.state.objects.values().filter(func(o: GameObject) -> bool: return o.zone == BF)
	assert_true(islands.all(func(o: GameObject) -> bool: return o.tapped), "paid with all three")
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		return d.candidates[0])
	assert_true(islands.all(func(o: GameObject) -> bool: return not o.tapped), "and all three are untapped again")


# --- What was done this way ---------------------------------------------------------------------------------------

func test_overwhelming_forces_draws_only_for_what_was_destroyed() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	var myr := Play.put(e, db, 1, BF, "Darksteel Myr")
	var mine := Play.put(e, db, 0, BF, "Memnite")
	var before := Play.hand(e, 0)
	_cast(e, "Overwhelming Forces", [_seat(1)])
	Play.resolve(e)
	assert_eq(Play.hand(e, 0) - before, 2, "the indestructible one wasn't destroyed")
	assert_eq([myr.zone, mine.zone], [BF, BF])


func test_march_of_souls_gives_each_player_a_spirit_for_each_of_theirs() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	Play.put(e, db, 0, BF, "Memnite")
	for n in ["Grizzly Bears", "Hill Giant", "Memnite"]:
		Play.put(e, db, 1, BF, n)
	_cast(e, "March of Souls")
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [1, 3])


func test_rise_of_the_witch_king_needs_a_creature_of_yours() -> void:
	for mine in [true, false]:
		var e := Play.new_game(db)
		_all_lands(e)
		if mine:
			Play.put(e, db, 0, BF, "Memnite")
		Play.put(e, db, 1, BF, "Grizzly Bears")
		Play.put(e, db, 0, GY, "Hill Giant")
		_cast(e, "Rise of the Witch-king")
		Play.resolve(e)
		assert_eq(Play.count_in(e, BF, 0, "Hill Giant"), 1 if mine else 0, "you sacrificed one: %s" % mine)


func test_fiery_encore_hits_for_the_mana_value_of_the_discarded_card() -> void:
	for discard in ["Hill Giant", "Forest"]:
		var e := Play.new_game(db)
		e.interactive_seats = [0]
		_all_lands(e)
		Play.put(e, db, 0, HAND, discard)
		Play.put(e, db, 1, BF, "Hill Giant")
		_cast(e, "Fiery Encore")
		Play.resolve(e, func(d: PlayerDecision) -> Variant:
			return d.candidates[0] if not d.candidates.is_empty() else true)
		assert_eq(Play.count_in(e, BF, 1, "Hill Giant"), 0 if discard == "Hill Giant" else 1, "discarding %s" % discard)


func test_necromancers_covenant_makes_a_zombie_for_each_card_exiled() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	for n in ["Grizzly Bears", "Hill Giant", "Divination"]:
		Play.put(e, db, 1, GY, n)
	_cast(e, "Necromancer's Covenant")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 2)
	assert_eq([Play.count_in(e, EXILE, 1, "Grizzly Bears"), Play.count_in(e, GY, 1, "Divination")], [1, 1], "only the creature cards")


# --- Counters, names, faces ------------------------------------------------------------------------------------------

func test_heartless_act_takes_off_counters_or_destroys_one_without() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	bears.counters["+1/+1"] = 5
	_cast(e, "Heartless Act", [bears.object_id], {"modes": [1]})
	Play.resolve(e)
	assert_eq(int(bears.counters.get("+1/+1", 0)), 2)
	var h := Play.new_game(db)
	_all_lands(h)
	var with := Play.put(h, db, 1, BF, "Grizzly Bears")
	with.counters["+1/+1"] = 1
	_cast(h, "Heartless Act", [], {"modes": [0]})
	Play.resolve(h)
	assert_eq(with.zone, BF, "it has a counter")


func test_damning_verdict_spares_creatures_with_counters() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	var bare := Play.put(e, db, 1, BF, "Hill Giant")
	var grown := Play.put(e, db, 0, BF, "Grizzly Bears")
	grown.counters["+1/+1"] = 1
	_cast(e, "Damning Verdict")
	Play.resolve(e)
	assert_eq([Play.count_in(e, BF, 1, "Hill Giant"), grown.zone], [0, BF])
	assert_true(bare != null)


func test_voja_is_a_legendary_token_with_its_name() -> void:
	var e := Play.new_game(db)
	var tol := Play.put(e, db, 0, BF, "Tolsimir Wolfblood")
	assert_true(Play.activate(e, 0, tol, Play.ability(tol)).ok)
	Play.resolve(e)
	var voja := Play.on_battlefield(e, 0, "Voja")
	assert_true(voja != null, "named Voja")
	assert_true((voja.definition as CardDefinition).type_line.contains("Legendary"))
	assert_eq([e.power_of(voja), e.toughness_of(voja)], [4, 4], "a 2/2 that is green and white: +1/+1 for each")


func test_atarkas_command_stops_life_gain_for_the_turn() -> void:
	var e := Play.new_game(db)
	_all_lands(e)
	Play.lands(e, db, 1, "Plains", 2)
	_cast(e, "Atarka's Command", [], {"modes": [0, 1]})
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 37)
	e.submit(Fixtures.pass_priority(0))
	Play.cast(e, 1, Play.put(e, db, 1, HAND, "Healing Salve"), [_seat(1)], {"modes": [0]})
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 37, "no life gained")


func test_tetsukos_small_creatures_cant_be_blocked() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Tetsuko Umezawa, Fugitive")
	var shrunk := Play.put(e, db, 0, BF, "Grizzly Bears")
	shrunk.counters["-1/-1"] = 1
	var small := Play.put(e, db, 0, BF, "Memnite")
	var big := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_eq([e.has_keyword(small, "Unblockable"), e.has_keyword(big, "Unblockable"), e.has_keyword(shrunk, "Unblockable")], [true, false, true])


## "If a creature is destroyed this way, you gain life equal to its toughness": the destroyed creature's, not that of the one that entered.
func test_size_of_the_creature_that_went() -> void:
	for n in ["Noxious Gearhulk", "Luminate Primordial", "Cleric Class"]:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)
	var e := Play.new_game(db)
	_all_lands(e)
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var hulk := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Noxious Gearhulk"), [])
	assert_true(hulk.ok, hulk.error)
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 1, "Craw Wurm"), 1, "the Wurm is destroyed")
	assert_eq(Play.life(e, 0), 44, "four toughness: %d" % wurm.object_id)
	var e2 := Play.new_game(db)
	_all_lands(e2)
	Play.put(e2, db, 1, BF, "Craw Wurm")
	var prim := Play.cast(e2, 0, Play.put(e2, db, 0, HAND, "Luminate Primordial"), [])
	assert_true(prim.ok, prim.error)
	Play.resolve(e2)
	assert_eq(Play.count_in(e2, EXILE, 1, "Craw Wurm"), 1)
	assert_eq(Play.life(e2, 1), 46, "the power of what was exiled, not of the Primordial")
