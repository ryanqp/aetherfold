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
	return "engine_mire_lines"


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


# --- Coins, dice and guesses -------------------------------------------------------------------------------------------

func test_crooked_scales() -> void:
	## Declining to pay: one of the two dies, by the coin.
	var seen := {}
	for n in 12:
		var e := _game()
		var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
		var foe := Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		e.state.rng.setup(n * 977 + 3)
		e.interactive_seats = [0]
		_use(e, Play.put(e, db, 0, BF, "Crooked Scales"), 0, [foe.object_id, mine.object_id], {}, func(_d: PlayerDecision) -> Variant: return false)
		seen[[Play.count_in(e, BF, 0, "Grizzly Bears"), Play.count_in(e, BF, 1, "Hill Giant")]] = true
	assert_eq(seen.keys().size(), 2, str(seen.keys()))
	assert_true(seen.has([1, 0]) and seen.has([0, 1]))


func test_crooked_scales_paying_on() -> void:
	## (20 lands: {4} for the ability, then up to five more flips)
	var again := 0
	for n in 10:
		var e := _game()
		var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
		var foe := Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		e.state.rng.setup(n * 31 + 7)
		e.interactive_seats = [0]
		var asked := [0]
		_use(e, Play.put(e, db, 0, BF, "Crooked Scales"), 0, [foe.object_id, mine.object_id], {}, func(_d: PlayerDecision) -> Variant:
			asked[0] += 1
			return null)
		again += int(asked[0])
		assert_eq(Play.count_in(e, BF, 0, "Grizzly Bears") + Play.count_in(e, BF, 1, "Hill Giant"), 1)
		if int(asked[0]) < 5:
			assert_eq(Play.count_in(e, BF, 1, "Hill Giant"), 0, "paid until the coin was won")
	assert_true(again > 0)


func test_invert_polarity() -> void:
	var seen := {}
	for n in 12:
		var e := _game()
		e.state.rng.setup(n * 101 + 1)
		e.priority.give(e.state, 1)
		assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Lightning Bolt"), [ME]).ok)
		e.priority.give(e.state, 0)
		var bolt := (e.state.stack as MagicStack).entries[-1] as StackEntry
		_cast(e, "Invert Polarity", [bolt.stack_id])
		seen[[Play.life(e, 0), Play.life(e, 1)]] = true
	## countered, or mine now (and aimed at the rival)
	assert_true(seen.has([40, 40]) and seen.has([40, 37]), str(seen.keys()))


func test_six_sided_die() -> void:
	var seen := {}
	for n in 40:
		var e := _game()
		var foe := Play.put(e, db, 1, BF, "Shivan Dragon")
		_quiet(e)
		e.state.rng.setup(n * 13 + 5)
		_cast(e, "Six-Sided Die", [foe.object_id])
		if Play.count_in(e, EXILE, 1, "Shivan Dragon") == 1:
			seen["exiled"] = true
		elif Play.count_in(e, GRAVEYARD, 1, "Shivan Dragon") == 1:
			seen["dead"] = true
		else:
			seen[[_pt(e, foe), foe.damage_marked, Play.life(e, 0)]] = true
	assert_eq(seen.size(), 6, str(seen.keys()))
	for want in ["exiled", "dead", [[5, 1], 0, 40], [[3, 3], 0, 40], [[5, 5], 3, 43], [[1, 1], 0, 40]]:
		assert_true(seen.has(want), "%s in %s" % [want, seen.keys()])


func test_liars_pendulum() -> void:
	var drawn := {}
	for n in 12:
		var e := _game()
		Play.put(e, db, 0, HAND, "Shock")
		e.state.rng.setup(n * 7 + 1)
		_use(e, Play.put(e, db, 0, BF, "Liar's Pendulum"), 0, [FACE])
		drawn[Play.hand(e, 0)] = true
	assert_true(drawn.has(1) and drawn.size() <= 2, str(drawn.keys()))


# --- Away and back -----------------------------------------------------------------------------------------------------

func test_dimensional_breach() -> void:
	var e := _game()
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Dimensional Breach")
	assert_eq([e.state.zones.get_zone(BF, 0).object_ids.size(), Play.count_in(e, BF, 1, "Hill Giant")], [0, 0])
	_next_turn(e, EngineEnums.Step.DRAW)
	var owners := func() -> Array:
		var n := [0, 0]
		for id in e.state.zones.get_zone(BF, 0).object_ids:
			n[(e.state.objects[int(id)] as GameObject).owner_id] += 1
		return n
	assert_eq(owners.call(), [0, 1], "the rival's upkeep: one of theirs")
	assert_eq(Play.count_in(e, BF, 1, "Hill Giant"), 1)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(owners.call(), [1, 1])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(owners.call(), [1, 2])


func test_cosima_sails() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Cosima, God of the Voyage // The Omenkeel")
	_quiet(e)
	e.interactive_seats = [0]
	_next_turn(e, EngineEnums.Step.DRAW)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_in(e, EXILE, 0, ["Cosima, God of the Voyage"]), [1])
	var hand := Play.hand(e, 0)
	for _i in 2:
		Play.put(e, db, 0, BF, "Island")
		Play.resolve(e)
	assert_eq([_in(e, EXILE, 0, ["Cosima, God of the Voyage"]), Play.hand(e, 0)], [[1], hand])
	Play.put(e, db, 0, BF, "Island")
	Play.resolve(e, func(_d: PlayerDecision) -> Variant: return false)
	var back := Play.on_battlefield(e, 0, "Cosima, God of the Voyage")
	assert_true(back != null)
	assert_eq([_plus(back), Play.hand(e, 0) - hand], [2, 2])


func test_alaundo() -> void:
	var e := _game()
	var seer := Play.put(e, db, 0, BF, "Alaundo the Seer")
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	_quiet(e)
	_use(e, seer, 0)
	var held := (e.state.zones.get_zone(EXILE, 0).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id]) as Array)
	assert_eq([held.size(), int((held[0] as GameObject).counters.get("time", 0)), Play.hand(e, 0)], [1, 2, 1])
	## (nothing comes off at upkeep)
	_next_turn(e, EngineEnums.Step.DRAW)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(int((held[0] as GameObject).counters.get("time", 0)), 2)
	_use(e, seer, 0)
	assert_eq(int((held[0] as GameObject).counters.get("time", 0)), 1)
	seer.tapped = false
	_use(e, seer, 0)
	var bears := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(bears != null)
	assert_true(e.has_keyword(bears, "Haste"))


func test_uvilda() -> void:
	var e := _game()
	var dean := Play.put(e, db, 0, BF, "Uvilda, Dean of Perfection // Nassari, Dean of Expression")
	Play.put(e, db, 0, HAND, "Divination")
	_quiet(e)
	_use(e, dean, 0)
	assert_eq(_in(e, EXILE, 0, ["Divination"]), [1])
	for _i in 4:
		_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_in(e, EXILE, 0, ["Divination"]), [1], "two upkeeps")
	_next_turn(e, EngineEnums.Step.DRAW)
	var hand := Play.hand(e, 0)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([_in(e, GRAVEYARD, 0, ["Divination"]), Play.hand(e, 0) - hand], [[1], 2])
	## ({2}{U} costs {U} this way)
	assert_eq(e.state.zones.get_zone(BF, 0).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == 0 and (e.state.objects[id] as GameObject).tapped).size(), 1)


func test_flickerform() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Plains", 6)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Flickerform", [bears.object_id])
	_cast(e, "Holy Strength", [bears.object_id])
	_use(e, Play.on_battlefield(e, 0, "Flickerform"), 0)
	assert_eq(_in(e, EXILE, 0, ["Grizzly Bears", "Flickerform", "Holy Strength"]), [1, 1, 1])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	var back := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(back != null)
	assert_eq([_pt(e, back), _have(e, 0, ["Flickerform", "Holy Strength"])], [[3, 4], [1, 1]])


func test_lagrella() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Lagrella, the Magpie")
	assert_eq([_in(e, EXILE, 0, ["Grizzly Bears"]), _in(e, EXILE, 1, ["Hill Giant"])], [[1], [1]])
	_cast(e, "Murder", [Play.on_battlefield(e, 0, "Lagrella, the Magpie").object_id])
	assert_eq([_plus(Play.on_battlefield(e, 0, "Grizzly Bears")), _plus(Play.on_battlefield(e, 1, "Hill Giant"))], [2, 0])


func test_gilraen() -> void:
	var e := _game()
	var gil := Play.put(e, db, 0, BF, "Gilraen, Dúnedain Protector")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	_use(e, gil, 0, [bears.object_id])
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [1])
	gil.tapped = false
	_use(e, gil, 0, [Play.on_battlefield(e, 0, "Grizzly Bears").object_id], {}, func(_d: PlayerDecision) -> Variant: return false)
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [0])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	var back := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(back != null)
	assert_true(e.has_keyword(back, "Vigilance") and e.has_keyword(back, "Lifelink"))


func test_sirens_ruse() -> void:
	var e := _game()
	var pirate := Play.put(e, db, 0, BF, "Rigging Runner")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Siren's Ruse", [bears.object_id])
	assert_eq([_have(e, 0, ["Grizzly Bears"]), Play.hand(e, 0)], [[1], 0])
	_cast(e, "Siren's Ruse", [pirate.object_id])
	assert_eq([_have(e, 0, ["Rigging Runner"]), Play.hand(e, 0)], [[1], 1])


func test_synthetic_destiny() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Goblin Piker")
	_stack(e, 0, ["Shock", "Serra Angel", "Island", "Air Elemental", "Shivan Dragon"])
	_quiet(e)
	_cast(e, "Synthetic Destiny")
	assert_eq(_in(e, EXILE, 0, ["Grizzly Bears", "Goblin Piker"]), [1, 1])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Serra Angel", "Air Elemental", "Shivan Dragon"]), [1, 1, 0])
	assert_eq(_in(e, LIBRARY, 0, ["Shock", "Shivan Dragon"]), [1, 1])


func test_heart_shaped_herb() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_use(e, Play.put(e, db, 0, BF, "Heart-Shaped Herb"), 0)
	assert_eq([_plus(Play.on_battlefield(e, 0, "Grizzly Bears")), e.state.monarch_id], [3, 0])


func test_kethek() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Kethek, Crucible Goliath")
	Play.put(e, db, 0, BF, "Air Elemental")
	_stack(e, 0, ["Shivan Dragon", "Shock", "Hill Giant", "Grizzly Bears"])
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_in(e, GRAVEYARD, 0, ["Air Elemental"]), _have(e, 0, ["Shivan Dragon", "Hill Giant", "Grizzly Bears"])], [[1], [0, 1, 0]])


func test_reweave() -> void:
	var e := _game()
	var foe := Play.put(e, db, 1, BF, "Hill Giant")
	_stack(e, 1, ["Shock", "Island", "Serra Angel", "Shivan Dragon"])
	_quiet(e)
	_cast(e, "Reweave", [foe.object_id])
	assert_eq([_in(e, GRAVEYARD, 1, ["Hill Giant"]), _have(e, 1, ["Serra Angel", "Shivan Dragon"]), _in(e, LIBRARY, 1, ["Shock", "Shivan Dragon"])], [[1], [1, 0], [1, 1]])


func test_wall_of_stolen_identity() -> void:
	var e := _game()
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Wall of Stolen Identity")
	var wall := Play.on_battlefield(e, 0, "Serra Angel")
	assert_true(wall != null)
	assert_eq([_pt(e, wall), e.has_keyword(wall, "Defender"), Query._matches(wall, wall, {"subtype": "Wall"}), angel.tapped], [[4, 4], true, true, true])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_true(angel.tapped, "it doesn't untap")
	e.destroy_permanent(wall)
	_next_turn(e, EngineEnums.Step.DRAW)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_false(angel.tapped, "the Wall is gone")


func test_volatile_stormdrake() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Volatile Stormdrake")
	assert_eq([giant.controller_id, Play.on_battlefield(e, 1, "Volatile Stormdrake") != null, e.state.players[0].energy], [0, true, 0], "four energy for the Giant")
	var e2 := _game()
	var dragon := Play.put(e2, db, 1, BF, "Shivan Dragon")
	_quiet(e2)
	_cast(e2, "Volatile Stormdrake")
	assert_eq([_have(e2, 1, ["Shivan Dragon"]) == [1], _in(e2, GRAVEYARD, 1, ["Shivan Dragon"]), e2.state.players[0].energy], [false, [1], 4])
	## hexproof from abilities, not from spells
	var e3 := _game()
	var drake := Play.put(e3, db, 1, BF, "Volatile Stormdrake")
	var killer := Play.put(e3, db, 0, BF, "Royal Assassin")
	drake.tapped = true
	_quiet(e3)
	assert_false(e3.targeting.legal_ids(e3, Play.ability(killer).targets[0], killer.object_id).has(drake.object_id))
	_cast(e3, "Shock", [drake.object_id])
	assert_eq(_in(e3, GRAVEYARD, 1, ["Volatile Stormdrake"]), [1])
