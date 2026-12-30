@tool
extends McpTestSuite
## The rules of EdgeWords, RimWords and HemWords (and their effects), played on the cards that have them.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Pandemonium", "Fatal Push", "Demonic Hordes", "Harmonic Prodigy", "Crafty Cutpurse", "Forgotten Ancient", "Shah of Naar Isle", "Baki's Curse",
	"Roaming Throne", "Stunning Reversal", "Whirling Dervish", "Sheltering Prayers", "Aluren", "Exquisite Archangel", "Aetherspouts", "Global Ruin", "Roiling Horror",
	"Roiling Terrain", "Diligent Farmhand", "Trinisphere", "Spreading Plague", "Undiscovered Paradise", "Swat Away", "Debt of Loyalty", "Skull Raid", "Lim-Dûl's Hex",
	"Dream Cache", "Firemane Angel", "Joust", "Skeleton Scavengers", "Garbage Fire", "Caravan Vigil", "Parallel Evolution", "Tomik, Distinguished Advokist", "Arrow Storm",
	"Hateful Eidolon", "Crashing Boars", "Quarry Hauler", "Wheel and Deal", "Blood Tyrant", "Deadly Tempest", "Hour of Devastation", "Stitch Together", "Kaya's Wrath",
	"Endurance", "Rain of Gore", "Ivory Tower", "Primal Clay", "Culling Scales", "Bestial Menace", "Curse of the Pierced Heart", "Seeds of Innocence"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Swamp", "Shock", "Lightning Bolt", "Ornithopter", "Serra Angel", "Wind Drake", "Wall of Stone",
	"Bonesplitter", "Llanowar Elves", "Healing Salve", "Murder", "Raise the Alarm", "Sol Ring", "Pacifism", "Divination", "Giant Growth", "Stone Rain", "Darksteel Myr",
	"Doomed Traveler", "Savannah Lions", "White Knight", "Drudge Skeletons", "Soul Warden", "Holy Strength", "Regrowth", "Goblin Piker", "Dark Ritual", "Young Pyromancer"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_edge_lines"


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


func test_a_shield_wears_off() -> void:
	var e := _game()
	var bones := Play.put(e, db, 0, BF, "Drudge Skeletons")
	assert_true(Play.activate(e, 0, bones, Play.ability(bones)).ok)
	Play.resolve(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.destroy_permanent(bones)
	assert_eq(Play.count_in(e, BF, 0, "Drudge Skeletons"), 0, "the shield was for last turn (CR 701.15a)")


func test_regenerates_this_way() -> void:
	var e := _game()
	var bones := Play.put(e, db, 0, BF, "Skeleton Scavengers")
	_quiet(e)
	if int(bones.counters.get("+1/+1", 0)) == 0:
		bones.counters["+1/+1"] = 1
	assert_true(Play.activate(e, 0, bones, Play.ability(bones)).ok)
	Play.resolve(e)
	e.destroy_permanent(bones)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Skeleton Scavengers"), 1)
	assert_eq(int(bones.counters.get("+1/+1", 0)), 2)
	## Debt of Loyalty: control only once it regenerates
	e = _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Debt of Loyalty", [giant.object_id])
	assert_eq(giant.controller_id, 1)
	_cast(e, "Murder", [giant.object_id])
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Hill Giant"), 1)


func test_instead_of_losing() -> void:
	var e := _game()
	var before := 0
	_cast(e, "Stunning Reversal")
	assert_eq(Play.count_in(e, EXILE, 0, "Stunning Reversal"), 1)
	before = Play.hand(e, 0)
	e.state.players[0].life = 0
	e.sba.check(e)
	assert_false(e.state.players[0].lost)
	assert_eq([Play.life(e, 0), Play.hand(e, 0) - before], [1, 7])
	e = _game()
	Play.put(e, db, 0, BF, "Exquisite Archangel")
	e.state.players[0].life = -3
	e.sba.check(e)
	assert_false(e.state.players[0].lost)
	assert_eq(Play.life(e, 0), 40)
	assert_eq(Play.count_in(e, EXILE, 0, "Exquisite Archangel"), 1)


func test_aetherspouts() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Hill Giant")
	var b := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Serra Angel")
	assert_eq(Play.combat(e, [a, b], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	_cast(e, "Aetherspouts")
	assert_eq(Play.count_in(e, LIBRARY, 0, "Hill Giant") + Play.count_in(e, LIBRARY, 0, "Grizzly Bears"), 2)
	assert_eq(Play.count_in(e, BF, 0, "Serra Angel"), 1)


func test_copies_of_tokens() -> void:
	var e := _game()
	_cast(e, "Raise the Alarm")
	assert_eq(Play.tokens(e, 0), 2)
	_cast(e, "Parallel Evolution")
	assert_eq(Play.tokens(e, 0), 4)


func test_global_ruin() -> void:
	var e := _game()
	_cast(e, "Global Ruin")
	for pid in 2:
		for land in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
			assert_eq(Play.count_in(e, BF, pid, land), 1, "%d %s" % [pid, land])


func test_ancient_counters() -> void:
	var e := _game()
	var old := Play.put(e, db, 0, BF, "Forgotten Ancient")
	_cast(e, "Shock", [FACE])
	_cast(e, "Shock", [FACE])
	assert_eq(int(old.counters.get("+1/+1", 0)), 2)


func test_lowest_mana_value() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 0, BF, "Culling Scales")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.count_in(e, BF, 1, "Hill Giant"), Play.count_in(e, BF, 1, "Grizzly Bears"), Play.count_in(e, BF, 0, "Culling Scales")], [1, 0, 1])


func test_joust() -> void:
	for row in [["White Knight", 1], ["Goblin Piker", 0]]:
		var e := _game()
		var mine := Play.put(e, db, 0, BF, str(row[0]))
		var theirs := Play.put(e, db, 1, BF, "Hill Giant")
		_cast(e, "Joust", [mine.object_id, theirs.object_id])
		assert_eq(Play.count_in(e, BF, 1, "Hill Giant"), 0 if int(row[1]) == 1 else 1, str(row[0]))
		assert_eq(Play.count_in(e, BF, 0, str(row[0])), 0)


func test_garbage_fire_does_nothing() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Garbage Fire", [giant.object_id])
	assert_eq(giant.damage_marked, 0, "nothing was noted: there was no draft")


func test_firemane_angel() -> void:
	for zone in [BF, GRAVEYARD]:
		var e := _game()
		Play.put(e, db, 0, zone, "Firemane Angel")
		_next_turn(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		assert_eq(Play.life(e, 0), 40)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		assert_eq(Play.life(e, 0), 41, str(zone))
	var e2 := _game()
	Play.lands(e2, db, 0, "Plains", 1)
	var dead := Play.put(e2, db, 0, GRAVEYARD, "Firemane Angel")
	assert_false(Play.activate(e2, 0, dead, Play.ability(dead)).ok, "only during your upkeep")


func test_groups_and_life() -> void:
	## Seeds of Innocence
	var e := _game()
	Play.put(e, db, 1, BF, "Bonesplitter")
	Play.put(e, db, 0, BF, "Roaming Throne")
	_quiet(e)
	_cast(e, "Seeds of Innocence")
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [44, 41])
	## Deadly Tempest
	e = _game()
	for n in ["Grizzly Bears", "Hill Giant", "Serra Angel"]:
		Play.put(e, db, 1, BF, n)
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Darksteel Myr")
	_cast(e, "Deadly Tempest")
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [39, 37])
	## Kaya's Wrath
	e = _game()
	for n in ["Grizzly Bears", "Hill Giant"]:
		Play.put(e, db, 0, BF, n)
	Play.put(e, db, 1, BF, "Serra Angel")
	_cast(e, "Kaya's Wrath")
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [42, 40])


func test_hand_differences() -> void:
	for row in [[0, 2], [1, 1], [3, 0]]:
		var e := _game()
		for _i in int(row[0]):
			Play.put(e, db, 1, HAND, "Shock")
		_cast(e, "Skull Raid", [FACE])
		assert_eq(Play.hand(e, 0), int(row[1]), str(row))
	var e2 := _game()
	Play.put(e2, db, 0, BF, "Ivory Tower")
	for _i in 6:
		Play.put(e2, db, 0, HAND, "Shock")
	_next_turn(e2, EngineEnums.Step.UPKEEP)
	Play.resolve(e2)
	assert_eq(Play.life(e2, 0), 40)
	_next_turn(e2, EngineEnums.Step.UPKEEP)
	Play.resolve(e2)
	assert_eq(Play.life(e2, 0), 42, "six cards minus four")


func test_roiling_terrain() -> void:
	var e := _game()
	Play.put(e, db, 1, GRAVEYARD, "Forest")
	Play.put(e, db, 1, GRAVEYARD, "Forest")
	_cast(e, "Roiling Terrain", [Play.on_battlefield(e, 1, "Island").object_id])
	assert_eq(Play.count_in(e, GRAVEYARD, 1, "Island"), 1)
	assert_eq(Play.life(e, 1), 37, "the destroyed land counts")


func test_hour_of_devastation() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Darksteel Myr")
	_cast(e, "Hour of Devastation")
	assert_eq(Play.count_in(e, BF, 1, "Darksteel Myr"), 0)


func test_crafty_cutpurse() -> void:
	var e := _game()
	_cast(e, "Crafty Cutpurse")
	e.priority.give(e.state, 1)
	var alarm := Play.put(e, db, 1, HAND, "Raise the Alarm")
	assert_true(Play.cast(e, 1, alarm).ok)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [2, 0])


func test_endurance() -> void:
	var e := _game()
	for n in ["Shock", "Hill Giant", "Forest"]:
		Play.put(e, db, 1, GRAVEYARD, n)
	_cast(e, "Endurance", [], {}, Callable())
	var left: int = e.state.zones.get_zone(GRAVEYARD, 1).size() + e.state.zones.get_zone(GRAVEYARD, 0).size()
	assert_eq(left, 0)
	assert_eq(Play.count_in(e, LIBRARY, 1, "Hill Giant"), 1)


func test_primal_clay() -> void:
	var e := _game()
	_cast(e, "Primal Clay")
	var clay := Play.on_battlefield(e, 0, "Primal Clay")
	assert_true([[3, 3], [2, 2], [1, 6]].has([e.power_of(clay), e.toughness_of(clay)]), str([e.power_of(clay), e.toughness_of(clay)]))
	e = _game()
	e.interactive_seats = [0]
	_cast(e, "Primal Clay", [], {}, func(d: PlayerDecision) -> Variant:
		for c in d.candidates:
			if str(c).contains("1/6"):
				return c["value"] if c is Dictionary and (c as Dictionary).has("value") else c
		return null)
	clay = Play.on_battlefield(e, 0, "Primal Clay")
	assert_eq([e.power_of(clay), e.toughness_of(clay), e.has_keyword(clay, "Defender")], [1, 6, true])


func test_fatal_push() -> void:
	for revolt in [false, true]:
		var e := _game()
		var giant := Play.put(e, db, 1, BF, "Hill Giant")
		if revolt:
			e.destroy_permanent(Play.put(e, db, 0, BF, "Grizzly Bears"))
			e.process_zone_events()
		_cast(e, "Fatal Push", [giant.object_id])
		assert_eq(Play.count_in(e, BF, 1, "Hill Giant"), 0 if revolt else 1, str(revolt))


func test_trinisphere() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 2)
	var ball := Play.put(e, db, 1, BF, "Trinisphere")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [FACE])
	assert_eq(e.state.mode, EngineEnums.EngineMode.PAYING_COSTS, "one mana short")
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	Play.put(e, db, 1, BF, "Trinisphere")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [FACE]).ok)
	assert_eq(e.state.objects.values().filter(func(o: GameObject) -> bool: return o != null and o.zone == BF and o.controller_id == 0 and o.tapped).size(), 3)
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	ball = Play.put(e, db, 1, BF, "Trinisphere")
	ball.tapped = true
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [FACE]).ok, "tapped, it does nothing")


func test_rain_of_gore() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Rain of Gore")
	_cast(e, "Healing Salve", [ME])
	assert_eq(Play.life(e, 0), 37)


func test_demonic_hordes() -> void:
	## it can be paid: nothing is lost
	var e := _game()
	var hordes := Play.put(e, db, 1, BF, "Demonic Hordes")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	var lands: int = e.state.zones.get_zone(BF).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == 1).size() - 1
	assert_true((lands == 20 and not hordes.tapped) or (lands == 19 and hordes.tapped), "%d %s" % [lands, hordes.tapped])


func test_blood_tyrant() -> void:
	var e := _game()
	var vamp := Play.put(e, db, 1, BF, "Blood Tyrant")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1), int(vamp.counters.get("+1/+1", 0))], [39, 39, 2])


func test_hateful_eidolon() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Hateful Eidolon")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	_cast(e, "Pacifism", [bears.object_id])
	_cast(e, "Holy Strength", [bears.object_id])
	var before := Play.hand(e, 0)
	_cast(e, "Murder", [bears.object_id])
	Play.resolve(e)
	assert_eq(Play.hand(e, 0) - before, 2)


func test_pierced_heart() -> void:
	var e := _game()
	_cast(e, "Curse of the Pierced Heart", [FACE])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39)


func test_whirling_dervish() -> void:
	var e := _game()
	var monk := Play.put(e, db, 0, BF, "Whirling Dervish")
	assert_eq(Play.combat(e, [monk]), "")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(int(monk.counters.get("+1/+1", 0)), 1)
	_next_turn(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(int(monk.counters.get("+1/+1", 0)), 1)


func test_bestial_menace() -> void:
	var e := _game()
	_cast(e, "Bestial Menace")
	var sizes := e.state.objects.values().filter(func(o: GameObject) -> bool: return o != null and o.zone == BF and o.is_token).map(func(o: GameObject) -> int: return e.power_of(o))
	sizes.sort()
	assert_eq(sizes, [1, 2, 3])


func test_plague_and_curse() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Spreading Plague")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Llanowar Elves")
	Play.resolve(e)
	assert_eq([Play.count_in(e, BF, 1, "Grizzly Bears"), Play.count_in(e, BF, 1, "Hill Giant"), Play.count_in(e, BF, 0, "Llanowar Elves")], [0, 1, 1])
	e = _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var wall := Play.put(e, db, 1, BF, "Wall of Stone")
	_cast(e, "Pacifism", [wall.object_id])
	_cast(e, "Holy Strength", [wall.object_id])
	_cast(e, "Baki's Curse")
	assert_eq([giant.damage_marked, wall.damage_marked], [0, 4])


func test_arrow_storm() -> void:
	var e := _game()
	_cast(e, "Arrow Storm", [FACE])
	assert_eq(Play.life(e, 1), 36)
	e = _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_eq(Play.combat(e, [bears]), "")
	_cast(e, "Arrow Storm", [FACE])
	assert_eq(Play.life(e, 1), 38 - 5)


func test_wheel_and_deal() -> void:
	var e := _game()
	for _i in 3:
		Play.put(e, db, 1, HAND, "Shock")
	_cast(e, "Wheel and Deal", [FACE])
	assert_eq([Play.hand(e, 0), Play.hand(e, 1), Play.count_in(e, GRAVEYARD, 1, "Shock")], [1, 7, 3])


func test_shah_and_farmhand() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Shah of Naar Isle")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 1, "Shah of Naar Isle"), 1, "its echo costs nothing")
	e = _game("Forest")
	var hand := Play.put(e, db, 0, BF, "Diligent Farmhand")
	assert_true(Play.activate(e, 0, hand, Play.ability(hand)).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Forest"), 5)


func test_prayers() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 1, "Forest", 3)
	Play.lands(e, db, 0, "Mountain", 6)
	Play.put(e, db, 0, BF, "Sheltering Prayers")
	var wood := Play.on_battlefield(e, 1, "Forest")
	assert_true(e.has_keyword(wood, "Shroud"))
	assert_false(e.has_keyword(Play.on_battlefield(e, 0, "Mountain"), "Shroud"))
	Play.lands(e, db, 1, "Forest", 1)
	assert_false(e.has_keyword(wood, "Shroud"))


func test_aluren_for_both() -> void:
	for pid in 2:
		var e := Play.new_game(db)
		var law := Play.put(e, db, 0, BF, "Aluren")
		e.priority.give(e.state, pid)
		var bears := Play.put(e, db, pid, HAND, "Grizzly Bears")
		var r := Play.cast(e, pid, bears, [], {"mode": "own_cast", "own_idx": "%d:0" % law.object_id})
		assert_true(r.ok, "seat %d: %s" % [pid, r.error])
		Play.resolve(e)
		assert_eq(Play.count_in(e, BF, pid, "Grizzly Bears"), 1)
	var e2 := Play.new_game(db)
	Play.put(e2, db, 0, BF, "Aluren")
	var law2 := Play.on_battlefield(e2, 0, "Aluren")
	assert_false(Play.cast(e2, 0, Play.put(e2, db, 0, HAND, "Hill Giant"), [], {"mode": "own_cast", "own_idx": "%d:0" % law2.object_id}).ok, "mana value 4")


func test_tomik() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Tomik, Distinguished Advokist")
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Stone Rain"), [Play.on_battlefield(e, 1, "Forest").object_id]).ok)
	e = _game()
	Play.put(e, db, 0, BF, "Tomik, Distinguished Advokist")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Stone Rain"), [Play.on_battlefield(e, 1, "Forest").object_id]).ok)


func test_undiscovered_paradise() -> void:
	var e := _game()
	var land := Play.put(e, db, 0, BF, "Undiscovered Paradise")
	var a := Play.ability(land, &"MANA")
	assert_true(a != null)
	assert_true(e.submit(Fixtures.activate_mana(0, land.object_id, a.ability_id)).ok)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(Play.count_in(e, BF, 0, "Undiscovered Paradise"), 1)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.count_in(e, HAND, 0, "Undiscovered Paradise"), 1)


func test_pandemonium() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Pandemonium")
	_cast(e, "Hill Giant")
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 37], "its controller aims it")


func test_limduls_hex() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Lim-Dûl's Hex")
	Play.lands(e, db, 1, "Swamp", 1)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 39, "nothing to pay with")


func test_stitch_and_vigil() -> void:
	for n in [2, 7]:
		var e := _game()
		var dead := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
		for _i in n:
			Play.put(e, db, 0, GRAVEYARD, "Shock")
		_cast(e, "Stitch Together", [dead.object_id])
		assert_eq([Play.count_in(e, HAND, 0, "Hill Giant"), Play.count_in(e, BF, 0, "Hill Giant")], [1, 0] if n == 2 else [0, 1], str(n))
	for died in [false, true]:
		var e2 := _game("Forest")
		if died:
			e2.destroy_permanent(Play.put(e2, db, 1, BF, "Grizzly Bears"))
			e2.process_zone_events()
		_cast(e2, "Caravan Vigil")
		assert_eq([Play.count_in(e2, HAND, 0, "Forest"), Play.count_in(e2, BF, 0, "Forest")], [0, 5] if died else [1, 4], str(died))


func test_triggers_twice() -> void:
	var e := _game()
	var throne := Play.put(e, db, 0, BF, "Roaming Throne")
	Play.put(e, db, 0, BF, "Soul Warden")
	_quiet(e)
	throne.chosen_type = "Human"
	_cast(e, "Grizzly Bears")
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 42, "Soul Warden is a Human")
	e = _game()
	throne = Play.put(e, db, 0, BF, "Roaming Throne")
	Play.put(e, db, 0, BF, "Soul Warden")
	_quiet(e)
	throne.chosen_type = "Elf"
	_cast(e, "Grizzly Bears")
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 41)
	## Harmonic Prodigy: another Wizard or a Shaman, not itself
	e = _game()
	var kid := Play.put(e, db, 0, BF, "Harmonic Prodigy")
	Play.put(e, db, 0, BF, "Young Pyromancer")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	Play.resolve(e)
	assert_eq(e.power_of(kid), 2, "its own prowess triggers once")
	assert_eq(Play.tokens(e, 0), 2, "a Shaman's ability twice")


func test_crashing_boars() -> void:
	var e := _game()
	var pigs := Play.put(e, db, 0, BF, "Crashing Boars")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	assert_eq(Play.combat(e, [pigs], {pigs: bears}), "")
	assert_eq(Play.count_in(e, BF, 1, "Grizzly Bears"), 0)


func test_quarry_hauler() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	bears.counters["+1/+1"] = 2
	e.interactive_seats = [0]
	_cast(e, "Quarry Hauler", [], {}, func(d: PlayerDecision) -> Variant:
		for c in d.candidates:
			if (c is Dictionary and int((c as Dictionary).get("value", -1)) == bears.object_id) or (c is int and int(c) == bears.object_id):
				return bears.object_id
		return null)
	assert_true(int(bears.counters.get("+1/+1", 0)) in [1, 3], str(bears.counters))


func test_swat_and_cache() -> void:
	var e := _game()
	_cast(e, "Swat Away", [Play.put(e, db, 1, BF, "Hill Giant").object_id])
	assert_eq(Play.count_in(e, LIBRARY, 1, "Hill Giant"), 1)
	e = _game()
	Play.put(e, db, 0, HAND, "Shock")
	Play.put(e, db, 0, HAND, "Hill Giant")
	_cast(e, "Dream Cache")
	assert_eq(Play.hand(e, 0), 3)
