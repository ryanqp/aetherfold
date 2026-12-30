@tool
extends McpTestSuite
## The rules of MireWords and MireEffects on real cards, and what DuneWords hands on to them: blinks, melds, coin duels, picks one of each kind.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Crooked Scales", "Dimensional Breach", "Cosima, God of the Voyage // The Omenkeel", "Alaundo the Seer", "Flickerform", "Thassa's Oracle", "Gather the Pack", "Reweave",
	"Realmbreaker, the Invasion Tree", "Pick the Brain", "Isperia the Inscrutable", "Tunnel Vision", "Oversimplify", "Giant Albatross", "Balduvian Warlord", "Wall of Stolen Identity",
	"Volatile Stormdrake", "Kethek, Crucible Goliath", "Massimo, the Magician", "Drain Life", "Niv-Mizzet Reborn", "Temporal Aperture", "Localized Destruction", "Siren's Ruse",
	"Channel Harm", "Lagrella, the Magpie", "Queen Kayla bin-Kroog", "Ogre Battlecaster", "Halo Forager", "Evolving Door", "Xira, the Golden Sting", "Will Riker, First in the Field",
	"Faerie Slumber Party", "Gilraen, Dúnedain Protector", "Saruman of Many Colors", "Hurkyl, Master Wizard", "Zara, Renegade Recruiter", "Wolf of Devil's Breach", "Doors of Durin",
	"Gandalf, Westward Voyager", "Dack Fayden, Helping Hand", "Synthetic Destiny", "Benthic Anomaly", "Omnath, Locus of All", "Check for Traps", "Megatron, Tyrant // Megatron, Destructive Force",
	"Mishra, Claimed by Gix", "Phyrexian Dragon Engine", "Jace, Multiverse Architect", "Chief Montgomery Scott", "Nick Fury, Agent of S.H.I.E.L.D.", "Brilliance Unleashed", "Revival Experiment",
	"Bringer of the Last Gift", "Aven Mimeomancer", "Evil's Thrall", "Uvilda, Dean of Perfection // Nassari, Dean of Expression", "Scriv, the Obligator", "Maddening Imp", "River's Grasp",
	"Loamcrafter Faun", "Nyssa of Traken", "Last Rites", "Liar's Pendulum", "Inspire Awe", "Heart-Shaped Herb", "Leonardo da Vinci", "Invert Polarity", "Six-Sided Die",
	"Lukka, Coppercoat Outcast", "Resplendent Marshal", "Ravenous Rotbelly", "Yorvo, Lord of Garenbrig", "Sift Through Sands", "U.S.S. Farragut, Bold Explorer", "Depala, Pilot Exemplar",
	"Nissa, Steward of Elements"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Swamp", "Shock", "Lightning Bolt", "Ornithopter", "Serra Angel", "Wind Drake",
	"Bonesplitter", "Sol Ring", "Pacifism", "Divination", "Giant Growth", "Darksteel Myr", "Goblin Piker", "Shivan Dragon", "Counterspell", "Savannah Lions", "Holy Strength", "Murder",
	"Air Elemental", "Watchwolf", "Raging Goblin", "Royal Assassin", "Walking Corpse", "Llanowar Elves", "Rigging Runner", "Smuggler's Copter", "Peer Through Depths",
	"Reach Through Mists", "The Unspeakable", "Demolish", "Memnite"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_mire_more"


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


# --- Spells and libraries ----------------------------------------------------------------------------------------------

func test_drain_life() -> void:
	var e := _game()
	_cast(e, "Drain Life", [FACE], {"x": 3})
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [43, 37])
	var e2 := _game()
	var bears := Play.put(e2, db, 1, BF, "Grizzly Bears")
	Play.lands(e2, db, 0, "Swamp", 4)
	_quiet(e2)
	_cast(e2, "Drain Life", [bears.object_id], {"x": 5})
	assert_eq([Play.life(e2, 0), _in(e2, GRAVEYARD, 1, ["Grizzly Bears"])], [42, [1]], "no more than its toughness")


func test_niv_mizzet_reborn() -> void:
	var e := _game()
	_stack(e, 0, ["Watchwolf", "Shock", "Serra Angel", "Invert Polarity", "Drain Life", "Reweave"])
	_cast(e, "Niv-Mizzet Reborn")
	assert_eq([Play.hand(e, 0), _in(e, HAND, 0, ["Watchwolf", "Invert Polarity"]), _in(e, LIBRARY, 0, ["Shock", "Serra Angel"])], [2, [1, 1], [1, 1]])


func test_temporal_aperture() -> void:
	var e := _game("Serra Angel")
	_use(e, Play.put(e, db, 0, BF, "Temporal Aperture"), 0)
	var lib: Array[int] = e.state.zones.get_zone(LIBRARY, 0).object_ids
	var top: GameObject = e.state.objects[int(lib[0])]
	var tapped := _tapped(e)
	assert_true(Play.cast(e, 0, top).ok)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Serra Angel"]), _tapped(e) - tapped], [[1], 0], "free")
	var next: GameObject = e.state.objects[int(lib[0])]
	assert_false(Play.cast(e, 0, next).ok, "only the revealed card")


func _tapped(e: RulesEngine) -> int:
	return e.state.zones.get_zone(BF, 0).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == 0 and (e.state.objects[id] as GameObject).tapped).size()


func test_thassas_oracle() -> void:
	var e := _game()
	var lib: Zone = e.state.zones.get_zone(LIBRARY, 0)
	while lib.object_ids.size() > 3:
		e.state.zones.move(int(lib.object_ids[0]), EXILE, 0)
	_quiet(e)
	_cast(e, "Thassa's Oracle")
	assert_false(e.state.players[1].lost, "devotion two, three cards")
	e.state.zones.move(int(lib.object_ids[0]), EXILE, 0)
	_cast(e, "Thassa's Oracle")
	assert_true(e.state.players[1].lost, "devotion four, two cards")


func test_gather_the_pack() -> void:
	var e := _game()
	_stack(e, 0, ["Grizzly Bears", "Hill Giant", "Shock", "Serra Angel", "Island"])
	_cast(e, "Gather the Pack")
	assert_eq([Play.hand(e, 0), e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size()], [1, 5])
	var e2 := _game()
	_stack(e2, 0, ["Grizzly Bears", "Hill Giant", "Shock", "Serra Angel", "Island"])
	Play.put(e2, db, 0, GRAVEYARD, "Shock")
	Play.put(e2, db, 0, GRAVEYARD, "Divination")
	_cast(e2, "Gather the Pack")
	assert_eq([Play.hand(e2, 0), e2.state.zones.get_zone(GRAVEYARD, 0).object_ids.size()], [2, 6])


func test_pick_the_brain() -> void:
	var e := _game()
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, GRAVEYARD, "Shock")
	_stack(e, 1, ["Shock"])
	_cast(e, "Pick the Brain", [FACE])
	assert_eq(_in(e, EXILE, 1, ["Shock"]), [1])
	for n in ["Island", "Grizzly Bears", "Shock", "Sol Ring"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	Play.put(e, db, 1, HAND, "Shock")
	_cast(e, "Pick the Brain", [FACE])
	assert_eq(_in(e, EXILE, 1, ["Shock"]), [4])


func test_tunnel_vision() -> void:
	var e := _game()
	_stack(e, 1, ["Shock", "Hill Giant", "Serra Angel"])
	e.interactive_seats = [0]
	_cast(e, "Tunnel Vision", [FACE], {}, func(d: PlayerDecision) -> Variant: return "Serra Angel" if d.prompt.begins_with("Choose a card name") else null)
	assert_eq(_in(e, GRAVEYARD, 1, ["Shock", "Hill Giant", "Serra Angel"]), [1, 1, 0])
	assert_eq(((e.state.objects[int(e.state.zones.get_zone(LIBRARY, 1).object_ids[0])] as GameObject).definition as CardDefinition).name, "Serra Angel")


func test_isperia() -> void:
	var e := _game()
	var sphinx := Play.put(e, db, 0, BF, "Isperia the Inscrutable")
	Play.put(e, db, 1, HAND, "Shock")
	_stack(e, 0, ["Hill Giant", "Serra Angel"])
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [sphinx], {}, EngineEnums.Step.POSTCOMBAT_MAIN, func(d: PlayerDecision) -> Variant: return "Shock" if d.prompt.begins_with("Choose a card name") else null), "")
	assert_eq(_in(e, HAND, 0, ["Serra Angel", "Hill Giant"]), [1, 0])
	## the wrong name: nothing
	var e2 := _game()
	var sphinx2 := Play.put(e2, db, 0, BF, "Isperia the Inscrutable")
	Play.put(e2, db, 1, HAND, "Shock")
	_stack(e2, 0, ["Hill Giant", "Serra Angel"])
	_quiet(e2)
	e2.interactive_seats = [0]
	assert_eq(Play.combat(e2, [sphinx2], {}, EngineEnums.Step.POSTCOMBAT_MAIN, func(d: PlayerDecision) -> Variant: return "Lightning Bolt" if d.prompt.begins_with("Choose a card name") else null), "")
	assert_eq(Play.hand(e2, 0), 0)


func test_oversimplify() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Oversimplify")
	assert_eq([_pt(e, _token(e, 0)), _pt(e, _token(e, 1)), _in(e, EXILE, 1, ["Serra Angel"])], [[5, 5], [4, 4], [1]])


func _token(e: RulesEngine, pid: int) -> GameObject:
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var o: GameObject = e.state.objects[int(id)]
		if o.is_token and o.controller_id == pid:
			return o
	return null


func test_evolving_door() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_stack(e, 0, ["Hill Giant", "Watchwolf"])
	_quiet(e)
	_use(e, Play.put(e, db, 0, BF, "Evolving Door"), 0)
	assert_eq([_have(e, 0, ["Watchwolf", "Hill Giant"]), _in(e, GRAVEYARD, 0, ["Grizzly Bears"])], [[1, 0], [1]])


func test_brilliance_unleashed() -> void:
	var e := _game()
	var ring := Play.put(e, db, 0, GRAVEYARD, "Sol Ring")
	_cast(e, "Brilliance Unleashed", [ring.object_id], {"modes": [1]})
	var robot := Play.on_battlefield(e, 0, "Sol Ring")
	assert_true(robot != null)
	assert_eq([_pt(e, robot), e.is_creature_now(robot), e.has_keyword(robot, "Flying")], [[3, 3], true, true])
	var ship := Play.put(e, db, 0, GRAVEYARD, "Memnite")
	_cast(e, "Brilliance Unleashed", [ship.object_id], {"modes": [1]})
	assert_eq(_pt(e, Play.on_battlefield(e, 0, "Memnite")), [1, 1])


func test_revival_experiment() -> void:
	var e := _game()
	for n in ["Grizzly Bears", "Hill Giant", "Sol Ring", "Pacifism", "Shock", "Island"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	_cast(e, "Revival Experiment")
	assert_eq([_in(e, GRAVEYARD, 0, ["Shock", "Sol Ring", "Island"]), _in(e, EXILE, 0, ["Revival Experiment"])], [[1, 0, 0], [1]])
	assert_eq(_have(e, 0, ["Grizzly Bears"])[0] + _have(e, 0, ["Hill Giant"])[0], 1)
	assert_true(Play.life(e, 0) in [28, 31], str(Play.life(e, 0)))


func test_bringer_of_the_last_gift() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Goblin Piker")
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, GRAVEYARD, "Air Elemental")
	_quiet(e)
	_cast(e, "Bringer of the Last Gift")
	assert_eq([_have(e, 0, ["Goblin Piker", "Serra Angel", "Bringer of the Last Gift"]), _have(e, 1, ["Hill Giant", "Air Elemental"])], [[0, 1, 1], [0, 1]])


func test_queen_kayla() -> void:
	var e := _game()
	var queen := Play.put(e, db, 0, BF, "Queen Kayla bin-Kroog")
	for n in ["Sol Ring", "Bonesplitter", "Grizzly Bears", "Hill Giant", "Shock"]:
		Play.put(e, db, 0, HAND, n)
	_quiet(e)
	_use(e, queen, 0)
	assert_eq([Play.hand(e, 0), _have(e, 0, ["Grizzly Bears", "Hill Giant"]), _have(e, 0, ["Sol Ring"])[0] + _have(e, 0, ["Bonesplitter"])[0]], [5, [1, 0], 1])


func test_rivers_grasp() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Island")
	_quiet(e)
	var before := Play.hand(e, 1)
	_cast(e, "River's Grasp", [giant.object_id, FACE])
	## (hybrid {U/B}: one of the two happened)
	var back: bool = _in(e, HAND, 1, ["Hill Giant"]) == [1]
	assert_true(back != (_in(e, GRAVEYARD, 1, ["Shock"]) == [1]), "one of them")
	assert_eq(Play.hand(e, 1), before + (1 if back else -1))


func test_loamcrafter_faun() -> void:
	var e := _game()
	for n in ["Island", "Forest", "Shock"]:
		Play.put(e, db, 0, HAND, n)
	for n in ["Grizzly Bears", "Sol Ring", "Hill Giant", "Divination"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	e.interactive_seats = [0]
	_cast(e, "Loamcrafter Faun")
	var lands: int = _in(e, GRAVEYARD, 0, ["Island"])[0] + _in(e, GRAVEYARD, 0, ["Forest"])[0]
	var got := 3 - int(_in(e, GRAVEYARD, 0, ["Grizzly Bears"])[0]) - int(_in(e, GRAVEYARD, 0, ["Sol Ring"])[0]) - int(_in(e, GRAVEYARD, 0, ["Hill Giant"])[0])
	assert_true(lands > 0)
	assert_eq([got, _in(e, GRAVEYARD, 0, ["Divination"])], [lands, [1]])


func test_last_rites() -> void:
	var e := _game()
	for n in ["Island", "Forest"]:
		Play.put(e, db, 0, HAND, n)
	for n in ["Shock", "Hill Giant", "Island", "Divination"]:
		Play.put(e, db, 1, HAND, n)
	e.interactive_seats = [0]
	_cast(e, "Last Rites", [FACE])
	var gone := 2 - Play.hand(e, 0)
	assert_eq([4 - Play.hand(e, 1), _in(e, HAND, 1, ["Island"])], [gone, [1]])
	assert_true(gone > 0)


func test_check_for_traps() -> void:
	var e := _game()
	Play.put(e, db, 1, HAND, "Shock")
	_cast(e, "Check for Traps", [FACE])
	assert_eq([Play.life(e, 0), Play.life(e, 1), _in(e, EXILE, 1, ["Shock"])], [40, 39, [1]])
	Play.put(e, db, 1, HAND, "Divination")
	_cast(e, "Check for Traps", [FACE])
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [39, 39])


func test_localized_destruction() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 0, BF, "Goblin Piker")
	Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	e.state.players[0].energy = 2
	e.interactive_seats = [0]
	_cast(e, "Localized Destruction", [], {}, _say(["3"]))
	assert_eq([_have(e, 0, ["Hill Giant", "Goblin Piker"]), _have(e, 1, ["Serra Angel"]), e.state.players[0].energy], [[1, 0], [0], 0])


func test_faerie_slumber_party() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Faerie Slumber Party")
	assert_eq([Play.tokens(e, 0), Play.hand(e, 0)], [0, 1], "no opponent had one")
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Faerie Slumber Party")
	assert_eq([Play.tokens(e, 0), Play.hand(e, 1)], [2, 2])


func test_yorvo() -> void:
	var e := _game()
	var lord := Play.put(e, db, 0, BF, "Yorvo, Lord of Garenbrig")
	_quiet(e)
	assert_eq(_plus(lord), 4)
	lord.counters["+1/+1"] = 1
	_cast(e, "Grizzly Bears")
	assert_eq(_plus(lord), 2, "2 power isn't more than 2")
	_cast(e, "Watchwolf")
	assert_eq(_plus(lord), 3, "3 isn't more than 3")
	lord.counters["+1/+1"] = 1
	_cast(e, "Watchwolf")
	assert_eq(_plus(lord), 3)


func test_resplendent_marshal() -> void:
	var e := _game()
	var piker := Play.put(e, db, 0, BF, "Goblin Piker")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Raging Goblin")
	_quiet(e)
	_cast(e, "Resplendent Marshal")
	assert_eq([_plus(piker), _plus(bears), _plus(Play.on_battlefield(e, 0, "Resplendent Marshal")), _in(e, EXILE, 0, ["Raging Goblin"])], [1, 0, 0, [1]])


func test_ravenous_rotbelly() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Walking Corpse")
	Play.put(e, db, 0, BF, "Walking Corpse")
	for n in ["Hill Giant", "Serra Angel", "Grizzly Bears"]:
		Play.put(e, db, 1, BF, n)
	_quiet(e)
	_cast(e, "Ravenous Rotbelly")
	var gone := 2 - int(_have(e, 0, ["Walking Corpse"])[0]) + (1 if Play.on_battlefield(e, 0, "Ravenous Rotbelly") == null else 0)
	var left: int = _have(e, 1, ["Hill Giant", "Serra Angel", "Grizzly Bears"]).reduce(func(a: int, b: int) -> int: return a + b, 0)
	assert_eq(3 - left, gone)
