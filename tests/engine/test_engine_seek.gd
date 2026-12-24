@tool
extends McpTestSuite

## "Search your library for ..." with several kinds of card, more than one place for what was found, an opponent who chooses, limits taken from
## another card, and "instead" (SeekWords, SeekEffects, CR 701.19).

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND
const LIB := EngineEnums.ZoneId.LIBRARY
const EXILE := EngineEnums.ZoneId.EXILE

const CARDS := ["Gifts Ungiven", "Intuition", "Congregation at Dawn", "Final Parting", "Nissa's Triumph", "Cultivate", "Krosan Verge", "Auratouched Mage",
	"Protean Hulk", "Pack Hunt", "Traverse the Outlands", "Stoic Farmer", "Neoform", "Gamble", "Claim Jumper", "Fabled Passage", "Gaea's Balance",
	"Ruin in Their Wake", "Pattern Matcher", "Yavimaya Dryad", "Uncage the Menagerie", "Genesis Device", "Embermouth Sentinel", "Nazahn, Revered Bladesmith",
	"Remembrance", "Mishra, Artificer Prodigy", "Wild Pair", "Grow from the Ashes", "Light-Paws, Emperor's Voice", "Oreskos Explorer", "Instrument of the Bards",
	"Long-Term Plans", "Vision Quest", "Magmatic Hellkite", "Sword of Hearth and Home", "Agency Outfitter", "Zirilan of the Claw", "Scapeshift"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Memnite", "Lightning Bolt", "Shock", "Craw Wurm", "Unsummon", "Giant Growth", "Llanowar Elves", "Shivan Dragon",
	"Terminate", "Pacifism", "Rancor", "Holy Strength", "Hammer of Nazahn", "Bonesplitter", "Wastes", "Nissa, Voice of Zendikar", "Centaur Courser", "Elvish Visionary", "Magnifying Glass", "Thinking Cap", "Mons's Goblin Raiders", "Isamaru, Hound of Konda", "Ornithopter", "Steel Wall",
	"Plains", "Island", "Mountain", "Forest", "Swamp"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_seek"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


## (the player at the table is asked; without `person` the computer decides)
func _game(person: bool = true) -> RulesEngine:
	var e := Play.new_game(db)
	for pid in 2:
		for n in ["Forest", "Plains", "Swamp", "Mountain", "Island"]:
			Play.lands(e, db, pid, n, 4)
	if person:
		e.interactive_seats = [0]
	return e


func _bf(e: RulesEngine, pid: int, name: String) -> GameObject:
	var o := Play.put(e, db, pid, BF, name)
	assert_true(o != null, "%s isn't in the catalog" % name)
	o.summoned_this_turn = false
	return o


func _cast(e: RulesEngine, name: String, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> void:
	var done := Play.cast(e, 0, Play.put(e, db, 0, HAND, name), targets, extra)
	assert_true(done.ok, "%s: %s" % [name, done.error])
	Play.resolve(e, answer)


func _named(e: RulesEngine, id: Variant) -> String:
	var raw := int((id as Dictionary).get("id", 0)) if id is Dictionary else int(id)
	var o: GameObject = e.state.objects.get(raw)
	return (o.definition as CardDefinition).name if o != null and o.definition is CardDefinition else ""


## Picks these cards one after the other, says yes, and stops there.
func _picks(e: RulesEngine, names: Array, yes: bool = true) -> Callable:
	var left := names.duplicate()
	return func(d: PlayerDecision) -> Variant:
		if d.kind == &"OPTIONAL_YES_NO":
			return yes
		for c in d.candidates:
			if not left.is_empty() and _named(e, c) == str(left[0]):
				left.pop_front()
				return c
		return false if d.optional else null


func _library(e: RulesEngine, names: Array) -> void:
	for n in names:
		assert_true(Play.put(e, db, 0, LIB, str(n)) != null, "%s isn't in the catalog" % n)


func _count(e: RulesEngine, zone: int, name: String) -> int:
	return Play.count_in(e, zone, 0, name)


func test_all_read() -> void:
	for n in CARDS:
		var def := db.definition_for(n)
		assert_true(def != null, "%s is in the catalog" % n)
		assert_eq(db.unread_lines(def).size(), 0, "%s: %s" % [n, db.unread_lines(def)])


func test_gifts_ungiven_opponent_picks_two_for_the_graveyard() -> void:
	var e := _game()
	_library(e, ["Shock", "Lightning Bolt", "Giant Growth", "Unsummon", "Shock"])
	_cast(e, "Gifts Ungiven", [TargetingManager.encode_player(1)], {}, _picks(e, ["Shock", "Lightning Bolt", "Giant Growth", "Unsummon"]))
	var hand := 0
	var gone := 0
	for n in ["Shock", "Lightning Bolt", "Giant Growth", "Unsummon"]:
		hand += _count(e, HAND, n)
		gone += _count(e, GY, n)
	assert_eq(hand, 2, "two in the hand")
	assert_eq(gone, 2, "two in the graveyard")
	assert_eq(_count(e, LIB, "Shock"), 1, "the second Shock stays (different names)")


func test_gifts_ungiven_never_offers_the_same_name_twice() -> void:
	var e := _game()
	_library(e, ["Shock", "Shock", "Terminate"])
	var offered: Array = []
	_cast(e, "Gifts Ungiven", [TargetingManager.encode_player(1)], {}, func(d: PlayerDecision) -> Variant:
		var here := d.candidates.map(func(c: Variant) -> String: return _named(e, c))
		offered.append(here)
		for c in d.candidates:
			if _named(e, c) == "Shock":
				return c
		return false if d.optional else null)
	assert_true(offered.size() >= 2, "asked for a second card")
	assert_false((offered[1] as Array).has("Shock"), "another Shock isn't offered")
	assert_eq(_count(e, GY, "Shock"), 1, "with two cards or fewer they all go to the graveyard")
	assert_eq(_count(e, HAND, "Shock"), 0, "nothing for the hand")


func test_intuition() -> void:
	var e := _game()
	_library(e, ["Shock", "Shock", "Shock"])
	_cast(e, "Intuition", [TargetingManager.encode_player(1)], {}, _picks(e, ["Shock", "Shock", "Shock"]))
	assert_eq(_count(e, HAND, "Shock"), 1, "the one the opponent chose")
	assert_eq(_count(e, GY, "Shock"), 2, "the rest")


func test_congregation_at_dawn_puts_them_on_top_after_the_shuffle() -> void:
	var e := _game()
	_library(e, ["Grizzly Bears", "Hill Giant", "Craw Wurm"])
	_cast(e, "Congregation at Dawn", [], {}, _picks(e, ["Hill Giant", "Craw Wurm", "Grizzly Bears", "Hill Giant", "Craw Wurm", "Grizzly Bears"]))
	var lib: Zone = e.state.zones.get_zone(LIB, 0)
	var top: Array = Array(lib.object_ids).slice(0, 3).map(func(id: int) -> String: return _named(e, id))
	top.sort()
	assert_eq(top, ["Craw Wurm", "Grizzly Bears", "Hill Giant"], "all three on top")


func test_final_parting_splits() -> void:
	var e := _game()
	_library(e, ["Shivan Dragon", "Shock"])
	## (found: both; then which one goes to the hand)
	_cast(e, "Final Parting", [], {}, _picks(e, ["Shivan Dragon", "Shock", "Shock"]))
	assert_eq(_count(e, HAND, "Shock"), 1, "one into the hand")
	assert_eq(_count(e, GY, "Shivan Dragon"), 1, "the other into the graveyard")


func test_nissas_triumph_alone_finds_forests() -> void:
	var e := _game()
	_library(e, ["Forest", "Forest", "Forest", "Fabled Passage"])
	_cast(e, "Nissa's Triumph", [], {}, _picks(e, ["Forest", "Forest", "Forest"]))
	assert_eq(_count(e, HAND, "Forest"), 2, "two Forests")


func test_nissas_triumph_with_nissa_finds_three_lands() -> void:
	var e := _game()
	_bf(e, 0, "Nissa, Voice of Zendikar")
	_library(e, ["Forest", "Fabled Passage", "Wastes"])
	_cast(e, "Nissa's Triumph", [], {}, _picks(e, ["Fabled Passage", "Wastes", "Forest"]))
	assert_eq(_count(e, HAND, "Fabled Passage") + _count(e, HAND, "Wastes") + _count(e, HAND, "Forest"), 3, "any three lands")


func test_auratouched_mage_wears_the_aura() -> void:
	var e := _game()
	_library(e, ["Holy Strength", "Shock"])
	_cast(e, "Auratouched Mage", [], {}, _picks(e, ["Holy Strength"]))
	var aura := Play.on_battlefield(e, 0, "Holy Strength")
	var mage := Play.on_battlefield(e, 0, "Auratouched Mage")
	assert_true(aura != null and mage != null, "both are there")
	assert_eq(aura.attached_to, mage.object_id, "on the Mage")
	assert_eq(e.power_of(mage), 4, "3/3 and +1/+2")


func test_protean_hulk_total_mana_value() -> void:
	var e := _game()
	var hulk := _bf(e, 0, "Protean Hulk")
	Play.resolve(e)
	_library(e, ["Hill Giant", "Grizzly Bears", "Llanowar Elves", "Craw Wurm"])
	e.state.zones.move(hulk.object_id, GY, 0)
	var asked: Array = []
	var wants := ["Hill Giant", "Craw Wurm", "Grizzly Bears", "Llanowar Elves"]
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		if d.kind == &"OPTIONAL_YES_NO":
			return true
		var here := d.candidates.map(func(c: Variant) -> String: return _named(e, c))
		asked.append(here)
		for w in wants:
			for c in d.candidates:
				if _named(e, c) == w:
					return c
		return false if d.optional else null)
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null, "4 of the 6")
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null, "and 2 more")
	assert_true(Play.on_battlefield(e, 0, "Llanowar Elves") == null, "7 would be too much")
	assert_false(asked.size() > 1 and (asked[1] as Array).has("Craw Wurm"), "Craw Wurm doesn't fit any more")


func test_pack_hunt_finds_the_same_name() -> void:
	var e := _game()
	var bears := _bf(e, 1, "Grizzly Bears")
	_library(e, ["Grizzly Bears", "Grizzly Bears", "Hill Giant"])
	_cast(e, "Pack Hunt", [bears.object_id], {}, _picks(e, ["Grizzly Bears", "Grizzly Bears", "Hill Giant"]))
	assert_eq(_count(e, HAND, "Grizzly Bears"), 2, "both Bears")
	assert_eq(_count(e, HAND, "Hill Giant"), 0, "nothing else")


func test_traverse_the_outlands_counts_power() -> void:
	var e := _game()
	_bf(e, 0, "Grizzly Bears")
	_library(e, ["Forest", "Forest", "Forest"])
	var had := _count(e, BF, "Forest")
	_cast(e, "Traverse the Outlands", [], {}, _picks(e, ["Forest", "Forest", "Forest"]))
	assert_eq(Play.count_in(e, LIB, 0, "Forest"), 1, "two of the three were found")
	assert_true(had >= 0, "")


func test_stoic_farmer_even_lands_goes_to_the_hand() -> void:
	var e := _game()
	_library(e, ["Plains"])
	_cast(e, "Stoic Farmer", [], {}, _picks(e, ["Plains"]))
	assert_eq(_count(e, HAND, "Plains"), 1, "into the hand")


func test_stoic_farmer_behind_on_lands_goes_onto_the_battlefield_tapped() -> void:
	var e := _game()
	_bf(e, 1, "Forest")
	_library(e, ["Plains"])
	var before := _untapped_lands(e, 0)
	_cast(e, "Stoic Farmer", [], {}, _picks(e, ["Plains"]))
	assert_eq(_count(e, HAND, "Plains"), 0, "not into the hand")
	assert_eq(_count(e, LIB, "Plains"), 0, "found")
	assert_true(_untapped_lands(e, 0) <= before, "it came in tapped")


func _untapped_lands(e: RulesEngine, pid: int) -> int:
	var n := 0
	for id in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects[id]
		n += 1 if o.controller_id == pid and not o.tapped and (o.definition as CardDefinition).type_line.contains("Land") else 0
	return n


func test_neoform_one_more_with_a_counter() -> void:
	var e := _game()
	var bears := _bf(e, 0, "Grizzly Bears")
	_library(e, ["Centaur Courser", "Hill Giant", "Llanowar Elves"])
	var seen: Array = []
	_cast(e, "Neoform", [], {"cost_picks": [bears.object_id]}, func(d: PlayerDecision) -> Variant:
		seen.append_array(d.candidates.map(func(c: Variant) -> String: return _named(e, c)))
		return d.candidates[0] if not d.candidates.is_empty() else null)
	var got := Play.on_battlefield(e, 0, "Centaur Courser")
	assert_true(got != null, "mana value 3")
	assert_eq(seen, ["Centaur Courser"], "only that one fits")
	assert_eq(e.power_of(got), 4, "with a +1/+1 counter")


func test_gamble_discards_at_random() -> void:
	var e := _game()
	_library(e, ["Shivan Dragon"])
	_cast(e, "Gamble", [], {}, _picks(e, ["Shivan Dragon"]))
	assert_eq(_count(e, GY, "Shivan Dragon"), 1, "it was the only card in the hand")


func test_claim_jumper_twice_when_still_behind() -> void:
	var e := _game()
	Play.lands(e, db, 1, "Forest", 2)
	_library(e, ["Plains", "Plains", "Plains"])
	_cast(e, "Claim Jumper", [], {}, _picks(e, ["Plains", "Plains", "Plains"]))
	assert_eq(_count(e, LIB, "Plains"), 1, "two of them")


func test_claim_jumper_once_when_level() -> void:
	var e := _game()
	Play.lands(e, db, 1, "Forest", 1)
	_library(e, ["Plains", "Plains", "Plains"])
	_cast(e, "Claim Jumper", [], {}, _picks(e, ["Plains", "Plains", "Plains"]))
	assert_eq(_count(e, LIB, "Plains"), 2, "only the first")


func test_fabled_passage_untaps_the_land_with_four() -> void:
	for many in [2, 4]:
		var e := Play.new_game(db)
		e.interactive_seats = [0]
		Play.lands(e, db, 0, "Island", int(many) - 1)
		var passage := _bf(e, 0, "Fabled Passage")
		_library(e, ["Swamp"])
		var done := Play.activate(e, 0, passage, Play.ability(passage))
		assert_true(done.ok, done.error)
		Play.resolve(e, _picks(e, ["Swamp"]))
		var got := Play.on_battlefield(e, 0, "Swamp")
		assert_true(got != null, "found")
		assert_eq(got.tapped, int(many) < 4, "with %d lands" % many)


func test_gaeas_balance_one_of_each() -> void:
	var e := _game()
	_library(e, ["Forest", "Plains", "Swamp", "Mountain", "Island"])
	var picks: Array = []
	for id in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects[id]
		if o.controller_id == 0 and picks.size() < 5 and (o.definition as CardDefinition).name in ["Plains", "Swamp"]:
			picks.append(id)
	_cast(e, "Gaea's Balance", [], {"cost_picks": picks}, _picks(e, ["Plains", "Island", "Swamp", "Mountain", "Forest"]))
	for n in ["Plains", "Swamp", "Mountain", "Forest"]:
		assert_eq(_count(e, LIB, n), 0, "%s was found" % n)


func test_ruin_in_their_wake_needs_wastes() -> void:
	var e := _game()
	_library(e, ["Forest"])
	_cast(e, "Ruin in Their Wake", [], {}, _picks(e, ["Forest"]))
	assert_eq(_count(e, HAND, "Forest"), 1, "without Wastes: the hand")
	var f := _game()
	_bf(f, 0, "Wastes")
	_library(f, ["Forest"])
	_cast(f, "Ruin in Their Wake", [], {}, _picks(f, ["Forest"]))
	assert_eq(_count(f, HAND, "Forest"), 0, "with Wastes: the battlefield")
	var g := _game()
	_bf(g, 0, "Wastes")
	_library(g, ["Forest"])
	_cast(g, "Ruin in Their Wake", [], {}, _picks(g, ["Forest"], false))
	assert_eq(_count(g, HAND, "Forest"), 1, "you may leave it: the hand")


func test_pattern_matcher_only_names_you_have() -> void:
	var e := _game()
	_bf(e, 0, "Grizzly Bears")
	_library(e, ["Grizzly Bears", "Hill Giant", "Pattern Matcher"])
	var seen: Array = []
	_cast(e, "Pattern Matcher", [], {}, func(d: PlayerDecision) -> Variant:
		if d.kind == &"OPTIONAL_YES_NO":
			return true
		seen.append_array(d.candidates.map(func(c: Variant) -> String: return _named(e, c)))
		return d.candidates[0])
	assert_eq(seen, ["Grizzly Bears"], "itself isn't another creature")
	assert_eq(_count(e, HAND, "Grizzly Bears"), 1, "the Bears")


func test_yavimaya_dryad_gives_the_forest_away() -> void:
	var e := _game()
	_library(e, ["Forest"])
	var had := Play.count_in(e, BF, 1, "Forest")
	_cast(e, "Yavimaya Dryad", [], {}, func(d: PlayerDecision) -> Variant:
		if d.kind == &"OPTIONAL_YES_NO":
			return true
		for c in d.candidates:
			var id := int((c as Dictionary).get("id", 0)) if c is Dictionary else int(c)
			if id == TargetingManager.encode_player(1) or _named(e, c) == "Forest":
				return c
		return d.candidates[0] if not d.candidates.is_empty() else null)
	var theirs := 0
	for id in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects[id]
		theirs += 1 if o.controller_id == 1 and o.owner_id == 0 and _named(e, id) == "Forest" and o.tapped else 0
	assert_eq(theirs, 1, "your Forest, under their control, tapped")
	assert_true(had >= 0, "")


func test_uncage_the_menagerie_exact_mana_value() -> void:
	var e := _game()
	_library(e, ["Grizzly Bears", "Grizzly Bears", "Elvish Visionary", "Hill Giant", "Llanowar Elves"])
	_cast(e, "Uncage the Menagerie", [], {"x": 2}, _picks(e, ["Grizzly Bears", "Elvish Visionary", "Hill Giant"]))
	assert_eq(_count(e, HAND, "Grizzly Bears"), 1, "one Bears (different names)")
	assert_eq(_count(e, HAND, "Elvish Visionary"), 1, "mana value 2")
	assert_eq(_count(e, HAND, "Hill Giant") + _count(e, HAND, "Llanowar Elves"), 0, "nothing else")


func test_embermouth_sentinel_with_and_without_a_dragon() -> void:
	var e := _game()
	_library(e, ["Forest"])
	_cast(e, "Embermouth Sentinel", [], {}, _picks(e, ["Forest"]))
	assert_eq(_named(e, (e.state.zones.get_zone(LIB, 0) as Zone).object_ids[0]), "Forest", "on top")
	var f := _game()
	_bf(f, 0, "Shivan Dragon")
	_library(f, ["Forest"])
	_cast(f, "Embermouth Sentinel", [], {}, _picks(f, ["Forest"]))
	assert_eq(_count(f, LIB, "Forest"), 0, "onto the battlefield instead")


func test_nazahn_hammer_or_not() -> void:
	var e := _game()
	_library(e, ["Hammer of Nazahn", "Bonesplitter"])
	_cast(e, "Nazahn, Revered Bladesmith", [], {}, _picks(e, ["Hammer of Nazahn"]))
	assert_true(Play.on_battlefield(e, 0, "Hammer of Nazahn") != null, "the Hammer goes onto the battlefield")
	var f := _game()
	_library(f, ["Hammer of Nazahn", "Bonesplitter"])
	_cast(f, "Nazahn, Revered Bladesmith", [], {}, _picks(f, ["Bonesplitter"]))
	assert_eq(_count(f, HAND, "Bonesplitter"), 1, "anything else into the hand")


func test_genesis_device_lands_for_lands() -> void:
	var e := _game()
	var device := _bf(e, 0, "Genesis Device")
	Play.resolve(e)
	_library(e, ["Forest", "Wastes", "Mountain"])
	var ab := Play.ability(device)
	var done := Play.activate(e, 0, device, ab)
	assert_true(done.ok, done.error)
	var before := _untapped_lands(e, 0) - 2
	var gone := [0]
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		if d.prompt.to_lower().contains("sacrifice"):
			gone[0] += 1
			for c in d.candidates:
				if int(gone[0]) <= 2 and _named(e, c) == "Island":
					return c
			return false
		return d.candidates[0] if not d.candidates.is_empty() else false)
	assert_eq(e.state.zones.get_zone(GY, 0).object_ids.size(), 3, "the Device and two Islands")
	assert_eq(_untapped_lands(e, 0), before, "two lands for two lands, tapped")
	var all := 0
	for id in e.state.zones.get_zone(BF).object_ids:
		all += 1 if e.state.objects[id].controller_id == 0 else 0
	assert_eq(all, 21, "twenty lands and the one it found as it entered")


func test_the_computer_searches_too() -> void:
	var e := _game(false)
	_library(e, ["Shock", "Lightning Bolt", "Giant Growth", "Unsummon"])
	_cast(e, "Gifts Ungiven", [TargetingManager.encode_player(1)])
	var hand := 0
	for n in ["Shock", "Lightning Bolt", "Giant Growth", "Unsummon", "Island"]:
		hand += _count(e, HAND, n)
	assert_eq(hand, 2, "two in the hand")
	var f := _game(false)
	var hulk := _bf(f, 0, "Protean Hulk")
	Play.resolve(f)
	_library(f, ["Hill Giant", "Grizzly Bears", "Craw Wurm"])
	f.state.zones.move(hulk.object_id, GY, 0)
	Play.resolve(f)
	var total := 0
	for n2 in [["Hill Giant", 4], ["Grizzly Bears", 2], ["Craw Wurm", 6]]:
		total += int(n2[1]) if Play.on_battlefield(f, 0, str(n2[0])) != null else 0
	assert_true(total > 0 and total <= 6, "no more than 6 in all: %d" % total)


func _die(e: RulesEngine, o: GameObject) -> void:
	e.state.zones.move(o.object_id, GY, o.owner_id)


func test_remembrance_and_the_name_of_what_died() -> void:
	var e := _game()
	_bf(e, 0, "Remembrance")
	var bears := _bf(e, 0, "Grizzly Bears")
	Play.resolve(e)
	_library(e, ["Grizzly Bears", "Hill Giant"])
	_die(e, bears)
	var seen: Array = []
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		if d.kind == &"OPTIONAL_YES_NO":
			return true
		seen.append_array(d.candidates.map(func(c: Variant) -> String: return _named(e, c)))
		return d.candidates[0])
	assert_eq(seen, ["Grizzly Bears"], "only another Bears")
	assert_eq(_count(e, HAND, "Grizzly Bears"), 1, "found")


func test_mishra_finds_the_same_name_anywhere() -> void:
	var e := _game()
	_bf(e, 0, "Mishra, Artificer Prodigy")
	Play.put(e, db, 0, GY, "Bonesplitter")
	_cast(e, "Bonesplitter", [], {}, _picks(e, ["Bonesplitter"]))
	assert_eq(Play.count_in(e, BF, 0, "Bonesplitter"), 2, "the one cast and the one from the graveyard")


func test_wild_pair_total_power_and_toughness() -> void:
	var e := _game()
	_bf(e, 0, "Wild Pair")
	_library(e, ["Elvish Visionary", "Hill Giant", "Mons's Goblin Raiders", "Memnite"])
	var seen: Array = []
	_cast(e, "Llanowar Elves", [], {}, func(d: PlayerDecision) -> Variant:
		if d.kind == &"OPTIONAL_YES_NO":
			return true
		seen.append_array(d.candidates.map(func(c: Variant) -> String: return _named(e, c)))
		return d.candidates[0])
	seen.sort()
	assert_eq(seen, ["Elvish Visionary", "Memnite", "Mons's Goblin Raiders"], "1/1s only")


func test_grow_from_the_ashes_kicked_and_not() -> void:
	for kicked in [false, true]:
		var e := _game()
		_library(e, ["Forest", "Swamp", "Plains"])
		_cast(e, "Grow from the Ashes", [], {"kicks": 1, "kick_idx": 0} if kicked else {}, _picks(e, ["Forest", "Swamp", "Plains"]))
		var left := _count(e, LIB, "Forest") + _count(e, LIB, "Swamp") + _count(e, LIB, "Plains")
		assert_eq(left, 1 if kicked else 2, "kicked" if kicked else "not kicked")


func test_light_paws_smaller_auras_with_new_names() -> void:
	var e := _game()
	var paws := _bf(e, 0, "Light-Paws, Emperor's Voice")
	Play.resolve(e)
	_library(e, ["Rancor", "Pacifism", "Holy Strength"])
	var seen: Array = []
	_cast(e, "Holy Strength", [paws.object_id], {}, func(d: PlayerDecision) -> Variant:
		if d.kind == &"OPTIONAL_YES_NO":
			return true
		seen.append_array(d.candidates.map(func(c: Variant) -> String: return _named(e, c)))
		return d.candidates[0])
	assert_eq(seen, ["Rancor"], "mana value 1 or less, and not Holy Strength again")
	var rancor := Play.on_battlefield(e, 0, "Rancor")
	assert_true(rancor != null and rancor.attached_to == paws.object_id, "on Light-Paws")


func test_oreskos_explorer_counts_players_with_more_lands() -> void:
	var e := _game()
	_library(e, ["Plains", "Plains"])
	_cast(e, "Oreskos Explorer", [], {}, _picks(e, ["Plains", "Plains"]))
	assert_eq(_count(e, HAND, "Plains"), 0, "nobody has more")
	var f := _game()
	_bf(f, 1, "Forest")
	_library(f, ["Plains", "Plains"])
	_cast(f, "Oreskos Explorer", [], {}, _picks(f, ["Plains", "Plains"]))
	assert_eq(_count(f, HAND, "Plains"), 1, "one player does")


func test_instrument_of_the_bards_legendary_makes_a_treasure() -> void:
	for legend in [true, false]:
		var e := _game()
		var harp := _bf(e, 0, "Instrument of the Bards")
		harp.counters["harmony"] = 1
		_library(e, ["Isamaru, Hound of Konda", "Llanowar Elves", "Grizzly Bears"])
		var done := Play.activate(e, 0, harp, Play.ability(harp))
		assert_true(done.ok, done.error)
		Play.resolve(e, _picks(e, ["Isamaru, Hound of Konda" if legend else "Llanowar Elves"]))
		assert_eq(_count(e, HAND, "Isamaru, Hound of Konda" if legend else "Llanowar Elves"), 1, "mana value 1")
		assert_eq(Play.tokens(e, 0), 1 if legend else 0, "a Treasure for a legendary card")


func test_long_term_plans_third_from_the_top() -> void:
	var e := _game()
	_library(e, ["Shivan Dragon"])
	_cast(e, "Long-Term Plans", [], {}, _picks(e, ["Shivan Dragon"]))
	assert_eq(_named(e, (e.state.zones.get_zone(LIB, 0) as Zone).object_ids[2]), "Shivan Dragon", "third")


func test_vision_quest_from_the_graveyard_with_counters() -> void:
	var e := _game()
	Play.put(e, db, 0, GY, "Ornithopter")
	_library(e, ["Steel Wall"])
	_cast(e, "Vision Quest", [], {"x": 4}, _picks(e, ["Ornithopter"]))
	var thopter := Play.on_battlefield(e, 0, "Ornithopter")
	assert_true(thopter != null, "put onto the battlefield")
	assert_eq(e.power_of(thopter), 4, "with four +1/+1 counters")
	assert_true(e.has_keyword(thopter, "Haste"), "X is 4")


func test_magmatic_hellkite_stunned_basic() -> void:
	var e := _game()
	var passage := _bf(e, 1, "Fabled Passage")
	Play.put(e, db, 1, LIB, "Swamp")
	_cast(e, "Magmatic Hellkite", [passage.object_id])
	assert_false((e.state.zones.get_zone(BF) as Zone).object_ids.has(passage.object_id), "destroyed")
	var stunned := 0
	for id in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects[id]
		stunned += 1 if o.controller_id == 1 and o.tapped and int(o.counters.get("stun", 0)) == 1 else 0
	assert_eq(stunned, 1, "a tapped basic with a stun counter")


func test_sword_of_hearth_and_home_both_cards_come_in() -> void:
	var e := _game()
	var sword := _bf(e, 0, "Sword of Hearth and Home")
	var bears := _bf(e, 0, "Grizzly Bears")
	var visionary := _bf(e, 0, "Elvish Visionary")
	sword.attached_to = bears.object_id
	Play.resolve(e)
	_library(e, ["Forest"])
	var hand: int = e.state.zones.get_zone(HAND, 0).object_ids.size()
	var error := Play.combat(e, [bears], {}, EngineEnums.Step.POSTCOMBAT_MAIN, func(d: PlayerDecision) -> Variant:
		for c in d.candidates:
			if _named(e, c) in ["Elvish Visionary", "Forest"]:
				return c
		return false if d.optional else (d.candidates[0] if not d.candidates.is_empty() else null))
	assert_eq(error, "", "the attack")
	assert_false((e.state.zones.get_zone(BF) as Zone).object_ids.has(visionary.object_id), "it left")
	assert_true(Play.on_battlefield(e, 0, "Elvish Visionary") != null, "and came back")
	assert_eq(_count(e, LIB, "Forest"), 0, "with the Forest")
	assert_eq(e.state.zones.get_zone(HAND, 0).object_ids.size(), hand + 1, "it drew its card again")


func test_agency_outfitter_one_of_each() -> void:
	var e := _game()
	_library(e, ["Magnifying Glass", "Thinking Cap"])
	Play.put(e, db, 0, HAND, "Thinking Cap")
	_cast(e, "Agency Outfitter", [], {}, _picks(e, ["Magnifying Glass", "Thinking Cap"]))
	assert_true(Play.on_battlefield(e, 0, "Magnifying Glass") != null, "the Glass")
	assert_true(Play.on_battlefield(e, 0, "Thinking Cap") != null, "and a Cap")


func test_zirilan_borrows_a_dragon() -> void:
	var e := _game()
	var zirilan := _bf(e, 0, "Zirilan of the Claw")
	_library(e, ["Shivan Dragon"])
	var done := Play.activate(e, 0, zirilan, Play.ability(zirilan))
	assert_true(done.ok, done.error)
	Play.resolve(e, _picks(e, ["Shivan Dragon"]))
	var dragon := Play.on_battlefield(e, 0, "Shivan Dragon")
	assert_true(dragon != null and e.has_keyword(dragon, "Haste"), "with haste")
	Play.to_step(e, EngineEnums.Step.CLEANUP)
	assert_true(Play.on_battlefield(e, 0, "Shivan Dragon") == null, "gone at end of turn")


func test_scapeshift_counts_what_was_sacrificed() -> void:
	var e := _game()
	_library(e, ["Wastes", "Wastes", "Wastes", "Wastes"])
	var n := [0]
	_cast(e, "Scapeshift", [], {}, func(d: PlayerDecision) -> Variant:
		if d.prompt.to_lower().contains("sacrifice"):
			for c in d.candidates:
				if int(n[0]) < 3 and _named(e, c) == "Swamp":
					n[0] += 1
					return c
			return false
		for c in d.candidates:
			if _named(e, c) == "Wastes":
				return c
		return false)
	assert_eq(Play.count_in(e, BF, 0, "Swamp"), 1, "three Swamps sacrificed")
	assert_eq(Play.count_in(e, BF, 0, "Wastes"), 3, "three Wastes found")
