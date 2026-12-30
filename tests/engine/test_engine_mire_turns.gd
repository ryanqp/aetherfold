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
	"Mishra, Claimed by Gix", "Phyrexian Dragon Engine", "Mishra, Lost to Phyrexia", "Jace, Multiverse Architect", "Chief Montgomery Scott", "Nick Fury, Agent of S.H.I.E.L.D.", "Brilliance Unleashed", "Revival Experiment",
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
	return "engine_mire_turns"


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


func _tapped(e: RulesEngine) -> int:
	return e.state.zones.get_zone(BF, 0).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == 0 and (e.state.objects[id] as GameObject).tapped).size()


func _token(e: RulesEngine, pid: int) -> GameObject:
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var o: GameObject = e.state.objects[int(id)]
		if o.is_token and o.controller_id == pid:
			return o
	return null


# --- Attacks, triggers and turns ---------------------------------------------------------------------------------------

func test_channel_harm() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Channel Harm", [giant.object_id])
	_they_cast(e, "Lightning Bolt", [ME])
	assert_eq([Play.life(e, 0), _in(e, GRAVEYARD, 1, ["Hill Giant"])], [40, [1]])


func test_giant_albatross() -> void:
	for low in [false, true]:
		var e := _game()
		var bird := Play.put(e, db, 0, BF, "Giant Albatross")
		var drake := Play.put(e, db, 1, BF, "Wind Drake")
		Play.put(e, db, 1, BF, "Serra Angel")
		_quiet(e)
		if low:
			e.state.players[1].life = 3
		assert_eq(Play.combat(e, [bird], {bird: drake}), "")
		assert_eq([_have(e, 1, ["Wind Drake", "Serra Angel"]), Play.life(e, 1)], [[0 if low else 1, 1], 3 if low else 38])


func test_balduvian_warlord() -> void:
	var e := _game()
	var lord := Play.put(e, db, 0, BF, "Balduvian Warlord")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var lions := Play.put(e, db, 1, BF, "Savannah Lions")
	_quiet(e)
	assert_eq(Play.combat(e, [giant, bears], {giant: lions}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	e.interactive_seats = [0]
	e.priority.give(e.state, 0)
	_use(e, lord, 0, [lions.object_id], {}, func(_d: PlayerDecision) -> Variant: return bears.object_id)
	e.interactive_seats = []
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([Play.life(e, 1), _in(e, GRAVEYARD, 1, ["Savannah Lions"]), giant.damage_marked], [37, [1], 0])


func test_massimo() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Massimo, the Magician")
	Play.put(e, db, 0, GRAVEYARD, "Lightning Bolt")
	_quiet(e)
	_cast(e, "Grizzly Bears")
	assert_eq(_in(e, EXILE, 0, ["Lightning Bolt"]), [1])
	var bears := Play.on_battlefield(e, 0, "Grizzly Bears")
	bears.summoned_this_turn = false
	assert_eq(Play.combat(e, [bears]), "")
	assert_eq([Play.life(e, 1), _in(e, EXILE, 0, ["Lightning Bolt"])], [35, [1]], "two and the copy's three")


func test_ogre_battlecaster() -> void:
	var e := _game()
	var ogre := Play.put(e, db, 0, BF, "Ogre Battlecaster")
	Play.put(e, db, 0, GRAVEYARD, "Divination")
	_quiet(e)
	assert_eq(Play.combat(e, [ogre]), "")
	assert_eq([Play.life(e, 1), Play.hand(e, 0), _in(e, EXILE, 0, ["Divination"]), _tapped(e)], [34, 2, [1], 6], "3 + 3; {2}{U} and {R}{R}, and the Ogre")


func test_halo_forager() -> void:
	var e := _game()
	Play.put(e, db, 1, GRAVEYARD, "Divination")
	e.interactive_seats = [0]
	_cast(e, "Halo Forager", [], {}, _say(["3"]))
	assert_eq([Play.hand(e, 0), _in(e, EXILE, 1, ["Divination"]), _tapped(e)], [2, [1], 6])


func test_xira() -> void:
	var e := _game()
	var xira := Play.put(e, db, 0, BF, "Xira, the Golden Sting")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [xira]), "")
	assert_eq(int(giant.counters.get("egg", 0)), 1)
	_cast(e, "Murder", [giant.object_id])
	assert_eq([Play.hand(e, 0), Play.tokens(e, 0)], [1, 1])


func test_will_riker() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Will Riker, First in the Field")
	_stack(e, 0, ["Shock", "Forest", "Grizzly Bears", "Plains", "Hill Giant"])
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Forest", "Plains"]), [5, 5])
	assert_eq(_in(e, LIBRARY, 0, ["Shock", "Grizzly Bears"]), [1, 1])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Forest", "Plains"]), _in(e, GRAVEYARD, 0, ["Forest", "Plains"])], [[4, 4], [1, 1]])


func test_saruman() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Saruman of Many Colors")
	Play.put(e, db, 1, GRAVEYARD, "Lightning Bolt")
	_quiet(e)
	_cast(e, "Sol Ring")
	assert_eq(_in(e, EXILE, 1, ["Lightning Bolt"]), [0])
	_cast(e, "Divination")
	assert_eq([_in(e, EXILE, 1, ["Lightning Bolt"]), Play.life(e, 1), e.state.zones.get_zone(GRAVEYARD, 1).object_ids.size()], [[1], 37, 2])


func test_hurkyl() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Hurkyl, Master Wizard")
	_stack(e, 0, ["Shock", "Grizzly Bears", "Divination", "Sol Ring", "Bonesplitter"])
	_quiet(e)
	_cast(e, "Divination")
	var hand := Play.hand(e, 0)
	_stack(e, 0, ["Shock", "Grizzly Bears", "Divination", "Sol Ring", "Bonesplitter"])
	_cast(e, "Bonesplitter")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0) - hand, 2, "a sorcery and an artifact")


func test_zara() -> void:
	var e := _game()
	var zara := Play.put(e, db, 0, BF, "Zara, Renegade Recruiter")
	Play.put(e, db, 1, HAND, "Shivan Dragon")
	_quiet(e)
	assert_eq(Play.combat(e, [zara]), "")
	assert_eq([Play.life(e, 1), _have(e, 0, ["Shivan Dragon"])], [31, [1]])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_in(e, HAND, 1, ["Shivan Dragon"]), [1])


func test_wolf_of_devils_breach() -> void:
	var e := _game()
	var wolf := Play.put(e, db, 0, BF, "Wolf of Devil's Breach")
	Play.put(e, db, 1, BF, "Shivan Dragon")
	Play.put(e, db, 0, HAND, "Serra Angel")
	_quiet(e)
	assert_eq(Play.combat(e, [wolf]), "")
	assert_eq([_in(e, GRAVEYARD, 0, ["Serra Angel"]), _in(e, GRAVEYARD, 1, ["Shivan Dragon"])], [[1], [1]])


func test_doors_of_durin() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Doors of Durin")
	Play.put(e, db, 0, BF, "Llanowar Elves")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_stack(e, 0, ["Serra Angel", "Shivan Dragon", "Hill Giant"])
	_quiet(e)
	assert_eq(Play.combat(e, [bears]), "")
	var came := _have(e, 0, ["Serra Angel", "Shivan Dragon", "Hill Giant"])
	assert_eq(came.reduce(func(a: int, b: int) -> int: return a + b, 0), 1)
	var beast: GameObject = null
	for n in ["Serra Angel", "Shivan Dragon", "Hill Giant"]:
		beast = Play.on_battlefield(e, 0, n) if beast == null else beast
	assert_eq([e.has_keyword(beast, "Hexproof"), e.has_keyword(beast, "Trample"), Play.life(e, 1)], [true, false, 38 - e.power_of(beast)])


func test_gandalf_westward() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Gandalf, Westward Voyager")
	_stack(e, 1, ["Grizzly Bears"])
	_quiet(e)
	_cast(e, "Air Elemental")
	assert_eq([_have(e, 0, ["Air Elemental"]), Play.hand(e, 1), Play.hand(e, 0)], [[2], 1, 0])
	_cast(e, "Air Elemental")
	assert_eq([_have(e, 0, ["Air Elemental"]), Play.hand(e, 1), Play.hand(e, 0)], [[3], 1, 1], "an Island on top")


func test_dack_helping_hand() -> void:
	var e := _game()
	_stack(e, 0, ["Shock", "Hill Giant", "Serra Angel"])
	_cast(e, "Dack Fayden, Helping Hand")
	var giant := Play.on_battlefield(e, 1, "Hill Giant")
	assert_true(giant != null, "the opponent has it")
	assert_eq([_have(e, 0, ["Serra Angel"]), _in(e, LIBRARY, 0, ["Shock", "Serra Angel"])], [[0], [1, 1]])
	assert_true(str(giant.marks).contains("goad"))


func test_benthic_anomaly() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Benthic Anomaly")
	var copy := _token(e, 0)
	assert_true(copy != null)
	assert_eq([_pt(e, copy), e.has_keyword(copy, "Flying"), Query._matches(copy, copy, {"subtype": "Eldrazi"}), copy.colors_now().size()], [[4, 4], true, true, 0])


func test_omnath_locus_of_all() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Omnath, Locus of All")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	_next_turn(e, EngineEnums.Step.DRAW)
	_stack(e, 0, ["Invert Polarity"])
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	assert_eq([_in(e, HAND, 0, ["Invert Polarity"]), e.mana.pool(0).total()], [[1], 3])


func test_megatron() -> void:
	var e := _game()
	var bot := Play.put(e, db, 0, BF, "Megatron, Tyrant // Megatron, Destructive Force")
	_quiet(e)
	assert_eq(Play.combat(e, [bot]), "")
	Play.resolve(e)
	assert_eq([Play.life(e, 1), e.mana.pool(0).total(), (bot.front_def is CardDefinition)], [33, 7, true])


func test_mishra_melds() -> void:
	var e := _game()
	var mishra := Play.put(e, db, 0, BF, "Mishra, Claimed by Gix")
	var engine := Play.put(e, db, 0, BF, "Phyrexian Dragon Engine")
	_quiet(e)
	assert_eq(Play.combat(e, [mishra], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_true(mishra.zone == BF, "alone: nothing")
	var e2 := _game()
	var m2 := Play.put(e2, db, 0, BF, "Mishra, Claimed by Gix")
	engine = Play.put(e2, db, 0, BF, "Phyrexian Dragon Engine")
	_quiet(e2)
	assert_eq(Play.combat(e2, [m2, engine], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	var lost := Play.on_battlefield(e2, 0, "Mishra, Lost to Phyrexia")
	assert_true(lost != null)
	assert_true(lost.tapped and (e2.state.combat as CombatState).attacker_ids.has(lost.object_id))
	assert_eq(Play.life(e2, 1), 38)


func test_jace_multiverse_architect() -> void:
	var e := _game()
	var jace := Play.put(e, db, 0, BF, "Jace, Multiverse Architect")
	jace.counters["loyalty"] = 5
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	for land in e.state.zones.get_zone(BF, 0).object_ids:
		if (e.state.objects[land] as GameObject).controller_id == 1 and land != giant.object_id:
			(e.state.objects[land] as GameObject).marks["no_untap"] = true
	e.interactive_seats = [1]
	Play.to_step(e, EngineEnums.Step.END)
	var refuse := func(_d: PlayerDecision) -> Variant: return false
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT, refuse)
	Play.resolve(e, refuse)
	assert_true(Play.combat(e, [giant], {}, EngineEnums.Step.DECLARE_ATTACKERS, refuse, {giant: jace}) != "")
	assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.DECLARE_ATTACKERS, refuse), "", "you may still be attacked")


func test_scotty_and_nick() -> void:
	var e := _game()
	var scotty := Play.put(e, db, 0, BF, "Chief Montgomery Scott")
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	_quiet(e)
	_use(e, scotty, 0)
	assert_eq(_plus(Play.on_battlefield(e, 0, "Grizzly Bears")), 5, "five differently named lands")


func test_aven_mimeomancer() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Aven Mimeomancer")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	var giant := Play.put(e, db, 0, BF, "Shivan Dragon")
	_next_turn(e, EngineEnums.Step.DRAW)
	var all := [giant, Play.on_battlefield(e, 0, "Aven Mimeomancer")].filter(func(o: GameObject) -> bool: return int(o.counters.get("feather", 0)) == 1)
	assert_eq(all.size(), 1)
	assert_eq([_pt(e, all[0]), e.has_keyword(all[0], "Flying")], [[3, 1], true])
	(all[0] as GameObject).counters.erase("feather")
	e.state.log.append(EngineEnums.EventType.NOTE, 0, {})
	e.sba.check(e)
	assert_eq(_pt(e, giant), [5, 5])


func test_scriv() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Scriv, the Obligator", [giant.object_id])
	assert_eq(Play.tokens(e, 0), 1)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [giant]), "")
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [37, 38], "it attacks me: the rival loses 2")


func test_maddening_imp() -> void:
	var e := _game()
	var imp := Play.put(e, db, 0, BF, "Maddening Imp")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var sick := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	assert_false(Play.activate(e, 0, imp, Play.ability(imp)).ok, "not in my turn")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	sick.summoned_this_turn = true
	e.priority.give(e.state, 0)
	_use(e, imp, 0)
	assert_eq(Play.combat(e, [giant]), "")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 1, ["Hill Giant", "Grizzly Bears"]), [1, 0])


func test_nyssa() -> void:
	var e := _game()
	var nyssa := Play.put(e, db, 0, BF, "Nyssa of Traken")
	Play.put(e, db, 0, BF, "Memnite")
	Play.put(e, db, 0, BF, "Ornithopter")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	assert_eq(Play.combat(e, [nyssa]), "")
	var gone := 2 - int(_have(e, 0, ["Memnite"])[0]) - int(_have(e, 0, ["Ornithopter"])[0])
	assert_eq([Play.hand(e, 0), int(giant.tapped) + int(angel.tapped)], [gone, gone])


func test_leonardo() -> void:
	var e := _game()
	var leo := Play.put(e, db, 0, BF, "Leonardo da Vinci")
	Play.put(e, db, 0, HAND, "Sol Ring")
	_quiet(e)
	_stack(e, 0, ["Sol Ring"])
	_use(e, leo, 1)
	var thopter := _token(e, 0)
	assert_true(thopter != null)
	assert_eq([_pt(e, thopter), e.has_keyword(thopter, "Flying")], [[0, 2], true])
	_use(e, leo, 0)
	assert_eq(_pt(e, thopter), [1, 1])


func test_lukka() -> void:
	var e := _game()
	var lukka := Play.put(e, db, 0, BF, "Lukka, Coppercoat Outcast")
	lukka.counters["loyalty"] = 5
	_stack(e, 0, ["Grizzly Bears", "Shock", "Hill Giant"])
	_quiet(e)
	_use(e, lukka, 0)
	var held := {}
	for id in e.state.zones.get_zone(EXILE, 0).object_ids:
		held[((e.state.objects[id] as GameObject).definition as CardDefinition).name] = e.state.objects[id]
	assert_false(Play.cast(e, 0, held["Shock"], [FACE]).ok, "no creature")
	assert_true(Play.cast(e, 0, held["Grizzly Bears"]).ok)
	Play.resolve(e)
	e.state.zones.move(lukka.object_id, GRAVEYARD, 0)
	assert_false(Play.cast(e, 0, held["Hill Giant"]).ok, "no Lukka")


func test_realmbreaker() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Realmbreaker, the Invasion Tree")
	_quiet(e)
	_use(e, Play.on_battlefield(e, 0, "Realmbreaker, the Invasion Tree"), 0, [FACE])
	var mine: Array = e.state.zones.get_zone(BF, 0).object_ids.map(func(id: int) -> GameObject: return e.state.objects[id]).filter(func(o: GameObject) -> bool: return o.owner_id == 1 and o.controller_id == 0)
	assert_eq([mine.size(), (mine[0] as GameObject).tapped], [1, true])
	_cast(e, "Demolish", [(mine[0] as GameObject).object_id])
	assert_eq([_in(e, EXILE, 1, ["Island"]), _in(e, GRAVEYARD, 1, ["Island"])], [[1], [2]])


func test_sift_through_sands() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Island", 6)
	_cast(e, "Peer Through Depths")
	Play.put(e, db, 0, LIBRARY, "The Unspeakable")
	_stack(e, 0, ["Island", "Island", "Island", "Island", "Island", "Island", "Island", "Island", "Island", "Island"])
	_cast(e, "Sift Through Sands")
	assert_eq(_have(e, 0, ["The Unspeakable"]), [0])
	_cast(e, "Reach Through Mists")
	_cast(e, "Sift Through Sands")
	assert_eq(_have(e, 0, ["The Unspeakable"]), [1])


func test_farragut() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "U.S.S. Farragut, Bold Explorer")
	Play.put(e, db, 0, HAND, "Hill Giant")
	_quiet(e)
	Play.put(e, db, 0, BF, "Island")
	Play.resolve(e)
	var giant := Play.on_battlefield(e, 0, "Hill Giant")
	assert_true(giant != null and e.has_keyword(giant, "Haste"))
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([_in(e, LIBRARY, 0, ["Hill Giant"]), Play.hand(e, 0)], [[1], 1])


func test_depala() -> void:
	var e := _game()
	var pilot := Play.put(e, db, 0, BF, "Depala, Pilot Exemplar")
	_stack(e, 0, ["Smuggler's Copter", "Grizzly Bears", "Depala, Pilot Exemplar", "Shock"])
	_quiet(e)
	assert_eq(Play.combat(e, [pilot]), "")
	assert_true(_in(e, HAND, 0, ["Smuggler's Copter", "Depala, Pilot Exemplar"])[0] == 1)
	assert_eq(_in(e, HAND, 0, ["Grizzly Bears", "Shock"]), [0, 0])


func test_nissa_steward() -> void:
	var e := _game()
	var nissa := Play.put(e, db, 0, BF, "Nissa, Steward of Elements")
	nissa.counters["loyalty"] = 3
	_stack(e, 0, ["Grizzly Bears", "Hill Giant"])
	_quiet(e)
	_use(e, nissa, 1)
	assert_eq(_have(e, 0, ["Grizzly Bears", "Hill Giant"]), [1, 0])
	_next_turn(e, EngineEnums.Step.DRAW)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_stack(e, 0, ["Hill Giant"])
	_use(e, nissa, 1)
	assert_eq(_have(e, 0, ["Hill Giant"]), [0], "mana value four, three loyalty")
