@tool
extends McpTestSuite
## The rules of CrestWords and CrestEffects, second half: tricks, Vehicles, Curses and everything with a number to count.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Caduceus, Staff of Hermes", "Shizuko, Caller of Autumn", "Xenagos, the Reveler", "Hall of Echoes", "Rose Tyler", "Sandman's Quicksand", "Bond of Passion",
	"Faerie Fencing", "Kang the Conqueror", "Sporogenesis", "Biophagus", "Danitha, Sword of Hope", "Bribe Taker", "Starfall Invocation", "Vengeful Strangler",
	"Silent-Blade Oni", "Zurzoth, Chaos Rider", "Strength of Night", "Silvan Reveler", "Captain America, First Avenger", "Mimeoplasm, Revered One", "Song of Blood", "Wargling",
	"Dragon's Smile", "Mornsong Aria", "The Fifth Doctor", "Delaying Shield", "Lizard, Connors's Curse", "Akiri, Fearless Voyager", "Flame Discharge", "Orcish Librarian",
	"Surrak, Elusive Hunter", "Alchemist's Gambit", "Chlorophant", "Devouring Rage", "Kardur, Doomscourge", "The Abyss", "Steer Clear", "Druid of Purification",
	"Patriarch's Bidding", "The Promise of Kahless", "Winter Soldier, Icy Assassin", "Imposter Mech", "Mindclaw Shaman", "Spiny Starfish", "Yuna, Grand Summoner", "Firespout",
	"Stargaze", "Time Reaper", "Dragonspark Reactor", "Not Forgotten", "Blaze of Glory", "Ivory Gargoyle", "Tangle Wire", "Coram, the Undertaker", "Filigree Vector",
	"Widespread Panic", "Drain Power", "Curse of Inertia", "The Temporal Anchor", "Temple of the Dragon Queen", "Kai Winn, Faithless Leader", "Baird, Argivian Recruiter",
	"Corruption of Towashi", "Radiant Lotus", "Moment of Glory", "Armed and Armored", "Ashen Ghoul", "Pyxis of Pandemonium", "Volcanic Eruption", "Overblaze", "Gallia, Tragic Host",
	"Rise and Shine", "Awakening of Vitu-Ghazi", "Ink-Eyes, Servant of Oni", "Draco", "Jenson Carthalion, Druid Exile", "Pure Intentions", "Rofellos's Gift", "Another Round", "Blood Oath",
	"Suspend Aggression", "Cautery Sliver", "Old Man Willow", "Wild Shape", "Szarekh, the Silent King", "Shared Animosity", "Superior Numbers", "Qasali Ambusher", "Namor the Sub-Mariner",
	"Nissa's Pilgrimage", "Fires of Mount Doom", "Quarantine Field", "Kaervek, the Punisher", "Xenic Poltergeist", "Bloodbond March", "Summoning Trap", "Jace's Machinations",
	"Entangling Trap", "Maralen of the Mornsong", "The Irencrag", "The Curse of Fenric", "Tenth District Hero", "Progenitor Exarch", "Terrasymbiosis"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Swamp", "Shock", "Lightning Bolt", "Ornithopter", "Serra Angel", "Wind Drake",
	"Bonesplitter", "Sol Ring", "Pacifism", "Divination", "Giant Growth", "Darksteel Myr", "Goblin Piker", "Shivan Dragon", "Fugitive Wizard", "Mind Rot", "Counterspell",
	"Savannah Lions", "Holy Strength", "Murder", "Air Elemental", "Glorious Anthem", "Watchwolf", "Raging Goblin", "Labyrinth of Skophos", "Think Twice", "Healing Salve",
	"Royal Assassin", "Walking Corpse", "Coral Merfolk", "Air Marshal", "Honor Guard", "Zombie Goliath", "Spectral Sailor", "Rampant Growth", "Llanowar Elves", "Kor Skyfisher", "Smuggler's Copter", "Mind Rot", "Fusion Elemental", "Elvish Visionary", "Lash Out", "Counsel of the Soratami", "Divination"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_crest_more"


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


# --- Spells ------------------------------------------------------------------------------------------------------------

func test_starfall_invocation() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Serra Angel")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	var hand := Play.hand(e, 1)
	_cast(e, "Starfall Invocation", [], {"gift": true})
	assert_eq(Play.hand(e, 1) - hand, 1, "the gift")
	assert_eq(_have(e, 0, ["Serra Angel", "Hill Giant"]).reduce(func(a: int, b: int) -> int: return a + b, 0), 1, "one comes back under your control")
	assert_eq(_have(e, 1, ["Hill Giant"]), [0])


func test_bond_of_passion() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	giant.tapped = true
	_quiet(e)
	_cast(e, "Bond of Passion", [giant.object_id, FACE])
	assert_eq([giant.controller_id, giant.tapped, e.has_keyword(giant, "Haste"), Play.life(e, 1)], [0, false, true, 38])


func test_faerie_fencing_and_steer_clear() -> void:
	for with in ["Spectral Sailor", "Grizzly Bears"]:
		var e := _game()
		var sailor := Play.put(e, db, 0, BF, "Goblin Piker")
		sailor = Play.put(e, db, 0, BF, with)
		var angel := Play.put(e, db, 1, BF, "Serra Angel")
		_quiet(e)
		if with == "Spectral Sailor":
			sailor.definition = (sailor.definition as CardDefinition).copy_def()
			(sailor.definition as CardDefinition).type_line = "Creature — Faerie Pirate"
		_cast(e, "Faerie Fencing", [angel.object_id], {"x": 1})
		assert_eq(Play.count_in(e, BF, 1, "Serra Angel"), 0 if with == "Spectral Sailor" else 1, with)


func test_flame_discharge() -> void:
	for boosted in [false, true]:
		var e := _game()
		var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
		if boosted:
			bears.counters["+1/+1"] = 1
		var angel := Play.put(e, db, 1, BF, "Serra Angel")
		_quiet(e)
		_cast(e, "Flame Discharge", [angel.object_id], {"x": 1})
		assert_eq(angel.damage_marked, 3 if boosted else 1)


func test_devouring_rage() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Kor Skyfisher")
	for _i in 2:
		var s := Play.put(e, db, 0, BF, "Honor Guard")
		s.definition = (s.definition as CardDefinition).copy_def()
		(s.definition as CardDefinition).type_line = "Creature — Spirit"
	_quiet(e)
	var c := Play.put(e, db, 0, HAND, "Devouring Rage")
	var spirits: Array = []
	for id in e.state.zones.get_zone(BF).object_ids:
		if ((e.state.objects[id] as GameObject).definition as CardDefinition).name == "Honor Guard":
			spirits.append(id)
	var r := Play.cast(e, 0, c, [bears.object_id], {"cost_picks": {"0": spirits, 0: spirits}})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	var gone := 2 - Play.count_in(e, BF, 0, "Honor Guard")
	assert_eq(e.power_of(bears), 5 + 3 * gone, "sacrificed %d" % gone)


func test_strength_of_night() -> void:
	var e := _game()
	var z := Play.put(e, db, 0, BF, "Walking Corpse")
	var b := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Strength of Night", [], {"kicks": 1})
	assert_eq([_pt(e, z), _pt(e, b)], [[5, 5], [3, 3]])


func test_sandmans_quicksand() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	var q := Play.put(e, db, 0, HAND, "Sandman's Quicksand")
	_quiet(e)
	e.discard_card(0, q.object_id)
	var there: GameObject = null
	for id in e.state.zones.get_zone(GRAVEYARD, 0).object_ids:
		there = e.state.objects[id]
	var r := Play.cast(e, 0, there, [], {"mode": "mayhem"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([Play.count_in(e, BF, 0, "Grizzly Bears"), Play.count_in(e, BF, 1, "Grizzly Bears")], [1, 0], "only theirs")


func test_firespout() -> void:
	## (the lands that pay are picked by the game: {R} and/or {G} must match what happened)
	var e := Play.new_game(db)
	e.cards = db
	Play.lands(e, db, 0, "Mountain", 3)
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Wind Drake")
	_quiet(e)
	_cast(e, "Firespout")
	assert_eq(_have(e, 1, ["Hill Giant", "Wind Drake"]), [0, 1], "only {R}")
	e = Play.new_game(db)
	e.cards = db
	Play.lands(e, db, 0, "Forest", 3)
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Wind Drake")
	_quiet(e)
	_cast(e, "Firespout")
	assert_eq(_have(e, 1, ["Hill Giant", "Wind Drake"]), [1, 0], "only {G}")


func test_stargaze() -> void:
	var e := _game()
	_quiet(e)
	var hand := Play.hand(e, 0)
	_cast(e, "Stargaze", [], {"x": 3})
	assert_eq([Play.hand(e, 0) - hand, Play.life(e, 0), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [3, 37, 4])
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Island"), 3)


func test_song_of_blood() -> void:
	var e := _game("Hill Giant")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Song of Blood")
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq(_pt(e, bears), [6, 2], "four creature cards")


func test_not_forgotten() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var angel := Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	_quiet(e)
	_cast(e, "Not Forgotten", [angel.object_id], {}, _say(["bottom", "Bottom"]))
	var lib: Array = e.state.zones.get_zone(LIBRARY, 0).object_ids
	assert_eq(((e.state.objects[int(lib[-1])] as GameObject).definition as CardDefinition).name, "Serra Angel")
	assert_eq(Play.tokens(e, 0), 1)


func test_blaze_of_glory() -> void:
	var e := _game()
	var att: Array = []
	for _i in 3:
		att.append(Play.put(e, db, 0, BF, "Savannah Lions"))
	var wall := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	assert_eq(Play.combat(e, att, {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	_cast(e, "Blaze of Glory", [wall.object_id])
	Play.to_step(e, EngineEnums.Step.DECLARE_BLOCKERS)
	if int(e.state.awaiting.get("player_id", -1)) == 0:
		e.submit(Fixtures.pass_priority(0))
	var b := GameAction.new()
	b.kind = GameAction.Kind.DECLARE_BLOCKERS
	b.player_id = 1
	b.extra = {blockers = {(att[0] as GameObject).object_id: [wall.object_id]}}
	assert_true(not e.submit(b).ok, "it has to block all three")
	var all := {}
	for a in att:
		all[(a as GameObject).object_id] = [wall.object_id]
	b.extra = {blockers = all}
	var r := e.submit(b)
	assert_true(r.ok, r.error)
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(Play.life(e, 1), 40)


func test_drain_power() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Drain Power", [FACE])
	assert_eq(e.mana.pool(0).total(), 20, "their twenty lands")
	assert_eq(e.mana.pool(1).total(), 0)


func test_patriarchs_bidding() -> void:
	var e := _game()
	for n in ["Goblin Piker", "Raging Goblin", "Serra Angel"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 1, GRAVEYARD, "Goblin Piker")
	e.interactive_seats = [0]
	_cast(e, "Patriarch's Bidding", [], {}, _say(["Goblin"]))
	assert_eq(_have(e, 0, ["Goblin Piker", "Raging Goblin", "Serra Angel"]), [1, 1, 0])
	assert_eq(_have(e, 1, ["Goblin Piker"]), [1], "of a type anyone chose")


func test_the_promise_of_kahless() -> void:
	var e := _game()
	e.interactive_seats = [0]
	Play.put(e, db, 0, BF, "Goblin Piker")
	Play.put(e, db, 0, GRAVEYARD, "Raging Goblin")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_quiet(e)
	_cast(e, "The Promise of Kahless")
	assert_eq(_have(e, 0, ["Goblin Piker", "Raging Goblin", "Hill Giant"]), [0, 0, 0], "a Goblin Warrior is worth it, but nothing else fits")


func test_alchemists_gambit() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Alchemist's Gambit")
	assert_eq(Play.count_in(e, EXILE, 0, "Alchemist's Gambit"), 1)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.state.active_player_id, 0, "your extra turn")
	assert_eq(int(e.state.turn_marks.get("no_prevention", -1)), e.state.turn_number)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_true(e.state.players[0].lost, "without cleave you lose")


# --- Creatures and their triggers --------------------------------------------------------------------------------------

func test_shizuko() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Shizuko, Caller of Autumn")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(e.mana.pool(1).total(), 3)
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.mana.pool(1).total(), 3, "it stays through the steps")


func test_xenagos() -> void:
	var e := _game("Grizzly Bears")
	var x := Play.put(e, db, 0, BF, "Xenagos, the Reveler")
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	x.counters["loyalty"] = 7
	e.interactive_seats = [0]
	_use(e, x, 2)
	assert_true(Play.count_in(e, BF, 0, "Grizzly Bears") >= 1, "creatures from the seven")
	assert_eq(e.state.zones.get_zone(LIBRARY, 0).object_ids.size(), 3)


func test_hall_of_echoes() -> void:
	var e := _game()
	var h := Play.put(e, db, 0, BF, "Hall of Echoes")
	var k := Play.put(e, db, 0, BF, "Kang the Conqueror")
	_quiet(e)
	_use(e, h, 0, [k.object_id])
	assert_eq(Play.count_in(e, BF, 0, "Kang the Conqueror"), 2, "two legends, one name, both stay")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.count_in(e, BF, 0, "Kang the Conqueror"), 1)
	assert_eq(Play.count_in(e, BF, 0, "Hall of Echoes"), 1)


func test_rose_tyler() -> void:
	var e := _game()
	var r := Play.put(e, db, 0, BF, "Rose Tyler")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	bears.counters["time"] = 1
	_quiet(e)
	assert_eq(Play.combat(e, [r], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([int(r.counters.get("time", 0)), e.power_of(r)], [1, 3])


func test_kang() -> void:
	var e := _game()
	var k := Play.put(e, db, 0, BF, "Kang the Conqueror")
	_quiet(e)
	_use(e, k, 0)
	assert_eq(_plus(k), 1)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.state.active_player_id, 0)
	assert_eq(int(e.state.turn_marks.get("no_power_up", -1)), e.state.turn_number)


func test_sporogenesis() -> void:
	var e := _game()
	var s := Play.put(e, db, 0, BF, "Sporogenesis")
	var a := Play.put(e, db, 1, BF, "Grizzly Bears")
	var b := Play.put(e, db, 1, BF, "Hill Giant")
	a.counters["fungus"] = 2
	b.counters["fungus"] = 1
	_quiet(e)
	e.destroy_permanent(a)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 2)
	e.destroy_permanent(s)
	Play.resolve(e)
	assert_eq(int(b.counters.get("fungus", 0)), 0)


func test_biophagus() -> void:
	var e := Play.new_game(db)
	e.cards = db
	Play.put(e, db, 0, BF, "Biophagus")
	Play.lands(e, db, 0, "Forest", 1)
	_quiet(e)
	_cast(e, "Grizzly Bears")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Grizzly Bears")), 1)


func test_danitha() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Danitha, Sword of Hope")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	var hand := Play.hand(e, 0)
	_cast(e, "Giant Growth", [bears.object_id])
	assert_eq(Play.hand(e, 0) - hand, 1)
	_cast(e, "Bonesplitter")
	assert_eq(Play.hand(e, 0) - hand, 1, "once each turn, whichever it was")


func test_bribe_taker() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	a.counters["+1/+1"] = 1
	a.counters["charge"] = 1
	_quiet(e)
	_cast(e, "Bribe Taker")
	var b := Play.on_battlefield(e, 0, "Bribe Taker")
	var total := 0
	for k in b.counters:
		total += int(b.counters[k])
	assert_eq(total, 2, "one for each kind")


func test_silent_blade_oni_and_mindclaw() -> void:
	var e := _game()
	var o := Play.put(e, db, 0, BF, "Silent-Blade Oni")
	Play.put(e, db, 1, HAND, "Serra Angel")
	_quiet(e)
	assert_eq(Play.combat(e, [o]), "")
	assert_eq(_have(e, 0, ["Serra Angel"]), [1], "cast from their hand")
	e = _game()
	Play.put(e, db, 1, HAND, "Divination")
	Play.put(e, db, 1, HAND, "Serra Angel")
	_quiet(e)
	var hand := Play.hand(e, 0)
	_cast(e, "Mindclaw Shaman")
	assert_eq(Play.hand(e, 0) - hand, 2, "their Divination draws for you")
	assert_eq(Play.count_in(e, HAND, 1, "Serra Angel"), 1)


func test_zurzoth() -> void:
	var e := _game()
	var z := Play.put(e, db, 0, BF, "Zurzoth, Chaos Rider")
	_quiet(e)
	e.draw_card(1)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1, "their first card, on your turn")
	e.draw_card(1)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1)
	var yards := [e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size(), e.state.zones.get_zone(GRAVEYARD, 1).object_ids.size()]
	assert_eq(Play.combat(e, [z], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size() - yards[0], e.state.zones.get_zone(GRAVEYARD, 1).object_ids.size() - yards[1]], [1, 1])


func test_silvan_reveler() -> void:
	var e := _game("Forest")
	_quiet(e)
	_cast(e, "Silvan Reveler")
	assert_eq(Play.count_in(e, BF, 0, "Forest"), 5, "the land discarded comes back tapped")
	var r := Play.on_battlefield(e, 0, "Silvan Reveler")
	e.destroy_permanent(r)
	Play.resolve(e)
	Play.put(e, db, 0, BF, "Forest")
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Silvan Reveler"), 1)


func test_captain_america_first_avenger() -> void:
	var e := _game()
	var c := Play.put(e, db, 0, BF, "Captain America, First Avenger")
	var b := Play.put(e, db, 0, BF, "Bonesplitter")
	_quiet(e)
	var ab := Play.ability(c, &"ACTIVATED", 0)
	assert_true(not Play.activate(e, 0, c, ab).ok, "no Equipment on him")
	b.attached_to = c.object_id
	_use(e, c, 0)
	assert_eq(b.attached_to, 0)
	assert_eq(Play.life(e, 1), 39, "Bonesplitter costs 1")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq(b.attached_to, c.object_id, "caught again")


func test_mimeoplasm_revered_one() -> void:
	var e := _game()
	for n in ["Serra Angel", "Hill Giant", "Grizzly Bears"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Mimeoplasm, Revered One", [], {"x": 2})
	var m := Play.on_battlefield(e, 0, "Mimeoplasm, Revered One")
	assert_true(m != null, "it lives")
	assert_eq(_plus(m), 6)
	assert_eq(e.state.zones.get_zone(EXILE, 0).object_ids.size(), 2)


func test_wargling() -> void:
	for big in [false, true]:
		var e := _game()
		var w := Play.put(e, db, 0, BF, "Wargling")
		var other := Play.put(e, db, 0, BF, "Serra Angel" if big else "Grizzly Bears")
		_quiet(e)
		assert_eq(Play.combat(e, [w], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
		assert_eq([e.power_of(w), e.has_keyword(other, "Trample")], [3 if big else 2, big])


func test_dragons_smile() -> void:
	var e := _game()
	var d := Play.put(e, db, 0, BF, "Dragon's Smile")
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	for id in e.state.zones.get_zone(LIBRARY, 1).object_ids.slice(0, 2):
		(e.state.objects[id] as GameObject).definition = db.definition_for("Shivan Dragon")
	_crew(e, d)
	assert_eq(Play.combat(e, [d]), "")
	assert_eq(e.state.zones.get_zone(EXILE, 1).object_ids.size(), 4)
	var dragon: GameObject = e.state.objects[int(e.state.zones.get_zone(EXILE, 1).object_ids[0])]
	for o in e.state.objects.values():
		if o is GameObject and (o as GameObject).zone == BF and (o as GameObject).controller_id == 0:
			(o as GameObject).tapped = true
	var way := ""
	var idx: Variant = null
	for act in e.legal_actions(0):
		var ga := act as GameAction
		if ga.object_id == dragon.object_id and str(ga.extra.get("mode", "")) == "own_cast":
			way = "own_cast"
			idx = ga.extra["own_idx"]
	assert_eq(way, "own_cast", "for {0}")
	if idx != null:
		var r := Play.cast(e, 0, dragon, [], {"mode": "own_cast", "own_idx": idx})
		assert_true(r.ok, r.error)
		Play.resolve(e)
		assert_eq(_have(e, 0, ["Shivan Dragon"]), [1])


func test_mornsong_aria() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Mornsong Aria")
	_quiet(e)
	var hand := Play.hand(e, 1)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([Play.life(e, 1), Play.hand(e, 1) - hand], [37, 1], "searched for, not drawn")


func test_the_fifth_doctor() -> void:
	var e := _game()
	var d := Play.put(e, db, 0, BF, "The Fifth Doctor")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var fresh := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	for o in [d, bears]:
		(o as GameObject).entered_turn = e.state.turn_number - 1
	fresh.entered_turn = e.state.turn_number
	d.tapped = true
	assert_eq(Play.combat(e, [bears]), "")
	Play.to_step(e, EngineEnums.Step.END)
	assert_eq([_plus(d), _plus(bears), _plus(fresh)], [1, 0, 0])
	assert_true(not d.tapped and bears.tapped)


func test_lizard() -> void:
	var e := _game()
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Lizard, Connors's Curse", [], {})
	assert_eq([_pt(e, angel), e.has_keyword(angel, "Flying")], [[4, 4], false])
	assert_true(Query._matches(angel, angel, {"subtype": "Lizard", "color": "G"}) and not Query._matches(angel, angel, {"subtype": "Angel"}))
	assert_eq(_pt(e, Play.on_battlefield(e, 0, "Lizard, Connors's Curse")), [5, 5])


func test_akiri() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var a := Play.put(e, db, 0, BF, "Akiri, Fearless Voyager")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Bonesplitter")
	b.attached_to = bears.object_id
	_quiet(e)
	_use(e, a, 0)
	assert_eq(b.attached_to, 0)
	assert_true(bears.tapped and e.has_keyword(bears, "Indestructible"))
	assert_true(not e.has_keyword(a, "Indestructible"))


func test_surrak() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Surrak, Elusive Hunter")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	var hand := Play.hand(e, 0)
	_they_cast(e, "Shock", [bears.object_id])
	assert_eq(Play.hand(e, 0) - hand, 1)
	var giant := Play.put(e, db, 0, HAND, "Hill Giant")
	assert_true(Play.cast(e, 0, giant).ok)
	var spell := (e.state.stack as MagicStack).entries.back() as StackEntry
	hand = Play.hand(e, 0)
	e.priority.give(e.state, 1)
	var r := Play.cast(e, 1, Play.put(e, db, 1, HAND, "Counterspell"), [spell.stack_id])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0) - hand, 1, "a creature spell, too")


func test_chlorophant() -> void:
	var e := _game()
	var c := Play.put(e, db, 0, BF, "Chlorophant")
	for _i in 7:
		Play.put(e, db, 0, GRAVEYARD, "Island")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(_plus(c), 2)


func test_kardur() -> void:
	var e := _game()
	var a := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Kardur, Doomscourge")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.to_step(e, EngineEnums.Step.DECLARE_ATTACKERS)
	var none := GameAction.new()
	none.kind = GameAction.Kind.DECLARE_ATTACKERS
	none.player_id = 1
	none.extra = {attackers = []}
	e.submit(none)
	assert_true(e.state.combat is CombatState and (e.state.combat as CombatState).attacker_ids.has(a.object_id), "it has to attack")
	e.destroy_permanent(a)
	Play.resolve(e)
	assert_eq([Play.life(e, 1), Play.life(e, 0)], [39, 41])


func test_the_abyss() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "The Abyss")
	Play.put(e, db, 0, BF, "Serra Angel")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Ornithopter")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Serra Angel"]), _have(e, 1, ["Grizzly Bears", "Ornithopter"])], [[1], [0, 1]], "their upkeep: theirs")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Serra Angel"]), [0], "yours: yours")


func test_druid_of_purification() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Glorious Anthem")
	Play.put(e, db, 1, BF, "Sol Ring")
	_quiet(e)
	_cast(e, "Druid of Purification")
	assert_eq(_have(e, 1, ["Sol Ring"]), [0], "both choose something you don't control")
	assert_eq(_have(e, 0, ["Glorious Anthem"]), [1])


func test_winter_soldier() -> void:
	var e := _game()
	var w := Play.put(e, db, 0, GRAVEYARD, "Winter Soldier, Icy Assassin")
	Play.put(e, db, 0, BF, "Bonesplitter")
	_quiet(e)
	_use(e, w, 0)
	var back := Play.on_battlefield(e, 0, "Winter Soldier, Icy Assassin")
	assert_eq(int(back.counters.get("finality", 0)), 1)
	assert_eq(e.power_of(back), 6, "2 + 2 for the Equipment + 2 from it")


func test_imposter_mech() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Imposter Mech")
	var m: GameObject = Play.on_battlefield(e, 0, "Serra Angel")
	assert_true(m != null, "a copy")
	assert_eq((m.definition as CardDefinition).type_line, "Artifact — Vehicle")
	assert_true(not e.is_creature_now(m))
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_crew(e, m)
	assert_true(e.is_creature_now(m) and e.has_keyword(m, "Flying"))


func test_spiny_starfish() -> void:
	var e := _game()
	var s := Play.put(e, db, 0, BF, "Spiny Starfish")
	_quiet(e)
	_use(e, s, 0)
	_use(e, s, 0)
	e.destroy_permanent(s)
	e.destroy_permanent(s)
	Play.to_step(e, EngineEnums.Step.END)
	assert_eq(Play.tokens(e, 0), 2)


func test_yuna() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Yuna, Grand Summoner")
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	a.counters["+1/+1"] = 3
	_quiet(e)
	e.destroy_permanent(a)
	Play.resolve(e)
	var most := 0
	for id in e.state.zones.get_zone(BF).object_ids:
		most = maxi(most, _plus(e.state.objects[id]))
	assert_eq(most, 3)


func test_time_reaper() -> void:
	var e := _game()
	var t := Play.put(e, db, 0, BF, "Time Reaper")
	Play.put(e, db, 1, EXILE, "Serra Angel")
	_quiet(e)
	assert_eq(Play.combat(e, [t]), "")
	assert_eq([Play.count_in(e, EXILE, 1, "Serra Angel"), Play.count_in(e, LIBRARY, 1, "Serra Angel"), Play.life(e, 0)], [0, 1, 43])
	e = _game()
	t = Play.put(e, db, 0, BF, "Time Reaper")
	_quiet(e)
	assert_eq(Play.combat(e, [t]), "")
	assert_eq(Play.life(e, 0), 40, "nothing there, no life")


func test_ivory_gargoyle() -> void:
	var e := _game()
	var g := Play.put(e, db, 0, BF, "Ivory Gargoyle")
	_quiet(e)
	e.destroy_permanent(g)
	Play.resolve(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Ivory Gargoyle"]), [1])
	var hand := Play.hand(e, 0)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([e.state.active_player_id, Play.hand(e, 0)], [0, hand], "no draw step")


func test_coram() -> void:
	var e := _game("Shock")
	var c := Play.put(e, db, 0, BF, "Coram, the Undertaker")
	Play.put(e, db, 1, GRAVEYARD, "Serra Angel")
	_quiet(e)
	assert_eq(e.power_of(c), 4)
	assert_eq(Play.combat(e, [c]), "")
	var theirs: GameObject = null
	for id in e.state.zones.get_zone(GRAVEYARD, 1).object_ids:
		if ((e.state.objects[id] as GameObject).definition as CardDefinition).name == "Shock":
			theirs = e.state.objects[id]
	assert_true(theirs != null, "milled")
	var idx: Variant = null
	for act in e.legal_actions(0):
		var ga := act as GameAction
		if ga.object_id == theirs.object_id and ga.extra.has("own_idx"):
			idx = ga.extra["own_idx"]
	assert_true(idx != null, "castable from their graveyard")
	if idx != null:
		var life := Play.life(e, 1)
		var r := Play.cast(e, 0, theirs, [FACE], {"mode": "own_cast", "own_idx": idx})
		assert_true(r.ok, r.error)
		Play.resolve(e)
		assert_eq(Play.life(e, 1), life - 2)


func test_coram_lands() -> void:
	var e := _game()
	var c := Play.put(e, db, 0, BF, "Coram, the Undertaker")
	_quiet(e)
	assert_eq(Play.combat(e, [c]), "")
	var theirs := int(e.state.zones.get_zone(GRAVEYARD, 1).object_ids[0])
	assert_true(e.legal_actions(0).any(func(a: GameAction) -> bool: return a.kind == GameAction.Kind.PLAY_LAND and a.object_id == theirs), "their milled Island")
	var r := e.submit(Fixtures.play_land(0, theirs))
	assert_true(r.ok, r.error)
	assert_eq(_have(e, 0, ["Island"]), [5])
	assert_true(not e.submit(Fixtures.play_land(0, int(e.state.zones.get_zone(GRAVEYARD, 0).object_ids[0]))).ok, "only one")


func test_vengeful_strangler_back() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var v := Play.put(e, db, 0, BF, "Vengeful Strangler")
	_quiet(e)
	e.destroy_permanent(v)
	Play.resolve(e)
	var grasp: GameObject = null
	for id in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects[id]
		if o.attached_to == giant.object_id:
			grasp = o
	assert_true(grasp != null, "back, enchanting it")
	Play.put(e, db, 1, BF, "Bonesplitter")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39)
	assert_eq(_have(e, 1, ["Bonesplitter"]), [0])


# --- Artifacts and enchantments ----------------------------------------------------------------------------------------

func test_caduceus() -> void:
	var e := _game()
	var c := Play.put(e, db, 0, BF, "Caduceus, Staff of Hermes")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	c.attached_to = bears.object_id
	_quiet(e)
	assert_eq(_pt(e, bears), [7, 7])
	e.damage_object(Play.put(e, db, 1, BF, "Hill Giant"), bears, 3)
	assert_eq(bears.damage_marked, 0, "prevented")
	e.state.players[0].life = 29
	assert_eq(_pt(e, bears), [2, 2])


func test_delaying_shield() -> void:
	var e := _game()
	var d := Play.put(e, db, 0, BF, "Delaying Shield")
	_quiet(e)
	_they_cast(e, "Lightning Bolt", [ME])
	assert_eq([Play.life(e, 0), int(d.counters.get("delay", 0))], [40, 3])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	for id in e.state.zones.get_zone(BF).object_ids:
		(e.state.objects[id] as GameObject).marks["frozen"] = true
		if (e.state.objects[id] as GameObject).controller_id == 0:
			(e.state.objects[id] as GameObject).tapped = true
	Play.to_step(e, EngineEnums.Step.END)
	for id in e.state.zones.get_zone(BF).object_ids:
		if (e.state.objects[id] as GameObject).controller_id == 0:
			(e.state.objects[id] as GameObject).tapped = true
			(e.state.objects[id] as GameObject).marks["frozen"] = true
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(int(d.counters.get("delay", 0)), 0)
	assert_true(Play.life(e, 0) in [37, 40], "3 life or {1}{W} each: %d" % Play.life(e, 0))


func test_orcish_librarian() -> void:
	var e := _game()
	var o := Play.put(e, db, 0, BF, "Orcish Librarian")
	_quiet(e)
	_use(e, o, 0)
	assert_eq([e.state.zones.get_zone(EXILE, 0).object_ids.size(), e.state.zones.get_zone(LIBRARY, 0).object_ids.size()], [4, 6])


func test_dragonspark_reactor() -> void:
	var e := _game()
	var r := Play.put(e, db, 0, BF, "Dragonspark Reactor")
	_quiet(e)
	r.counters["charge"] = 3
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_use(e, r, 0, [FACE, giant.object_id])
	assert_eq([Play.life(e, 1), Play.count_in(e, BF, 1, "Hill Giant")], [37, 0])


func test_tangle_wire() -> void:
	var e := Play.new_game(db)
	e.cards = db
	Play.lands(e, db, 1, "Forest", 6)
	Play.lands(e, db, 0, "Forest", 6)
	Play.put(e, db, 0, BF, "Tangle Wire")
	Play.resolve(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	var tapped := 0
	for id in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects[id]
		if o.controller_id == 1 and o.tapped:
			tapped += 1
	assert_eq(tapped, 4)


func test_filigree_vector() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var ring := Play.put(e, db, 0, BF, "Sol Ring")
	_quiet(e)
	_cast(e, "Filigree Vector")
	assert_eq([_plus(bears), int(ring.counters.get("charge", 0))], [1, 1])


func test_widespread_panic() -> void:
	var e := _game("Forest")
	Play.put(e, db, 0, BF, "Widespread Panic")
	Play.put(e, db, 0, HAND, "Serra Angel")
	_quiet(e)
	_cast(e, "Rampant Growth")
	assert_eq(Play.count_in(e, HAND, 0, "Serra Angel"), 0)
	assert_eq(((e.state.objects[int(e.state.zones.get_zone(LIBRARY, 0).object_ids[0])] as GameObject).definition as CardDefinition).name, "Serra Angel")


# --- The last part of the batch ----------------------------------------------------------------------------------------

func test_curse_of_inertia() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var c := Play.put(e, db, 0, BF, "Curse of Inertia")
	c.attached_to = FACE
	_quiet(e)
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	var changed := bears.tapped == false or giant.tapped
	for id in e.state.zones.get_zone(BF).object_ids:
		changed = changed or (e.state.objects[id] as GameObject).tapped
	assert_true(changed, "something was tapped or untapped")


func test_temporal_anchor() -> void:
	var e := _game("Forest")
	e.interactive_seats = [0]
	var t := Play.put(e, db, 0, BF, "The Temporal Anchor")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return d.candidates.duplicate() if d.max_count > 1 else ("bottom" if "bottom" in d.candidates else null))
	var gone: int = e.state.zones.get_zone(EXILE, 0).object_ids.size()
	assert_true(gone in [0, 2], "all that went to the bottom: %d" % gone)
	if gone > 0:
		Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
		assert_true(e.can_play_from_exile(0, e.state.objects[int(e.state.zones.get_zone(EXILE, 0).object_ids[0])]))
	assert_true(t.zone == BF)


func test_temple_of_the_dragon_queen() -> void:
	for with in ["", "hand", "board"]:
		var e := _game()
		if with != "":
			Play.put(e, db, 0, HAND if with == "hand" else BF, "Shivan Dragon")
		_quiet(e)
		var land := Play.put(e, db, 0, HAND, "Temple of the Dragon Queen")
		assert_true(e.submit(Fixtures.play_land(0, land.object_id)).ok)
		Play.resolve(e)
		var there := Play.on_battlefield(e, 0, "Temple of the Dragon Queen")
		assert_eq(there.tapped, with == "", with)
		assert_true(there.chosen_color != "", "a color")


func test_kai_winn() -> void:
	var e := _game()
	var k := Play.put(e, db, 0, BF, "Kai Winn, Faithless Leader")
	_quiet(e)
	k.chosen_name = "Shock"
	var life := Play.life(e, 1)
	_they_cast(e, "Shock", [ME])
	assert_eq(Play.life(e, 1), life - 3)
	_they_cast(e, "Lightning Bolt", [ME])
	assert_eq(Play.life(e, 1), life - 3)


func test_baird() -> void:
	for grown in [false, true]:
		var e := _game()
		Play.put(e, db, 0, BF, "Baird, Argivian Recruiter")
		if grown:
			Play.put(e, db, 0, BF, "Grizzly Bears").counters["+1/+1"] = 1
		_quiet(e)
		Play.to_step(e, EngineEnums.Step.END)
		Play.resolve(e)
		assert_eq(Play.tokens(e, 0), 1 if grown else 0)


func test_corruption_of_towashi() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Corruption of Towashi")
	assert_eq(Play.tokens(e, 0), 1)
	var inc: GameObject = null
	for id in e.state.zones.get_zone(BF).object_ids:
		if (e.state.objects[id] as GameObject).is_token:
			inc = e.state.objects[id]
	var hand := Play.hand(e, 0)
	_use(e, inc, 0)
	assert_eq([_pt(e, inc), Play.hand(e, 0) - hand], [[4, 4], 1])


func test_radiant_lotus() -> void:
	var e := _game()
	var l := Play.put(e, db, 0, BF, "Radiant Lotus")
	Play.put(e, db, 0, BF, "Sol Ring")
	Play.put(e, db, 0, BF, "Bonesplitter")
	_quiet(e)
	var before: int = e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size()
	_use(e, l, 0, [ME])
	var gone: int = e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size() - before
	assert_true(gone >= 1, "at least one artifact")
	assert_eq(e.mana.pool(0).total(), 3 * gone)


func test_moment_of_glory() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Moment of Glory", [a.object_id])
	assert_eq([_plus(a), _plus(b)], [1, 0])
	var there := _in_yard(e, "Moment of Glory")
	var r := Play.cast(e, 0, there, [a.object_id], {"mode": "flashback"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_plus(a), _plus(b)], [2, 1])


func test_armed_and_armored() -> void:
	var e := _game()
	var copter := Play.put(e, db, 0, BF, "Smuggler's Copter")
	var dwarf := Play.put(e, db, 0, BF, "Kor Skyfisher")
	dwarf.definition = (dwarf.definition as CardDefinition).copy_def()
	(dwarf.definition as CardDefinition).type_line = "Creature — Dwarf"
	var a := Play.put(e, db, 0, BF, "Bonesplitter")
	_quiet(e)
	_cast(e, "Armed and Armored")
	assert_true(e.is_creature_now(copter))
	assert_eq(a.attached_to, dwarf.object_id)


func test_ashen_ghoul() -> void:
	var e := _game()
	for _i in 3:
		Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	var g := Play.put(e, db, 0, GRAVEYARD, "Ashen Ghoul")
	_quiet(e)
	assert_true(not Play.activate(e, 0, g, Play.ability(g, &"ACTIVATED", 0)).ok, "not in the main phase")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	var yard: Array = e.state.zones.get_zone(GRAVEYARD, 0).object_ids
	yard.erase(g.object_id)
	yard.push_back(g.object_id)
	_use(e, g, 0)
	assert_eq(_have(e, 0, ["Ashen Ghoul"]), [1])


func test_pyxis() -> void:
	var e := _game("Grizzly Bears")
	var p := Play.put(e, db, 0, BF, "Pyxis of Pandemonium")
	_quiet(e)
	_use(e, p, 0)
	assert_eq([e.state.zones.get_zone(EXILE, 0).object_ids.size(), e.state.zones.get_zone(EXILE, 1).object_ids.size()], [1, 1])
	assert_true((e.state.objects[int(e.state.zones.get_zone(EXILE, 0).object_ids[0])] as GameObject).face_down)
	p.tapped = false
	_use(e, p, 1)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _have(e, 1, ["Grizzly Bears"])], [[1], [1]])


func test_volcanic_eruption() -> void:
	var e := _game()
	var mountains: Array = []
	for id in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects[id]
		if o.controller_id == 1 and (o.definition as CardDefinition).name == "Mountain" and mountains.size() < 2:
			mountains.append(id)
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Volcanic Eruption", mountains, {"x": 2})
	assert_eq(_have(e, 1, ["Mountain", "Grizzly Bears", "Hill Giant"]), [2, 0, 1])
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [38, 38])


func test_overblaze() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Overblaze", [bears.object_id])
	assert_eq(Play.combat(e, [bears]), "")
	assert_eq(Play.life(e, 1), 36)


func test_gallia() -> void:
	var e := _game()
	var g := Play.put(e, db, 0, GRAVEYARD, "Gallia, Tragic Host")
	_quiet(e)
	assert_true(not Play.activate(e, 0, g, Play.ability(g, &"ACTIVATED", 0)).ok, "needs another creature card")
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_use(e, g, 0)
	var back := Play.on_battlefield(e, 0, "Gallia, Tragic Host")
	assert_eq([_plus(back), back.tapped, Play.count_in(e, EXILE, 0, "Grizzly Bears")], [1, true, 1])


func test_rise_and_shine() -> void:
	var e := _game()
	var ring := Play.put(e, db, 0, BF, "Sol Ring")
	var axe := Play.put(e, db, 0, BF, "Bonesplitter")
	_quiet(e)
	_cast(e, "Rise and Shine", [ring.object_id])
	assert_eq([_pt(e, ring), e.is_creature_now(axe)], [[4, 4], false])
	e = _game()
	ring = Play.put(e, db, 0, BF, "Sol Ring")
	axe = Play.put(e, db, 0, BF, "Bonesplitter")
	_quiet(e)
	_cast(e, "Rise and Shine", [], {"mode": "overload"})
	assert_eq([_pt(e, ring), _pt(e, axe)], [[4, 4], [4, 4]])


func test_awakening_of_vitu_ghazi() -> void:
	var e := _game()
	var land := Play.on_battlefield(e, 0, "Forest")
	_quiet(e)
	_cast(e, "Awakening of Vitu-Ghazi", [land.object_id])
	assert_eq([_pt(e, land), e.has_keyword(land, "Haste"), Query.called(land)], [[9, 9], true, "Vitu-Ghazi"])
	assert_true(Query._matches(land, land, {"type": "land"}) and Query._matches(land, land, {"supertype": "legendary"}))


func test_ink_eyes() -> void:
	var e := _game()
	var i := Play.put(e, db, 0, BF, "Ink-Eyes, Servant of Oni")
	Play.put(e, db, 1, GRAVEYARD, "Serra Angel")
	_quiet(e)
	assert_eq(Play.combat(e, [i]), "")
	assert_eq(_have(e, 0, ["Serra Angel"]), [1])


func test_draco() -> void:
	for basics in [1, 5]:
		var e := Play.new_game(db)
		e.cards = db
		for land in ["Plains", "Island", "Swamp", "Mountain", "Forest"].slice(0, basics):
			Play.lands(e, db, 0, land, 1)
		Play.put(e, db, 0, BF, "Draco")
		_quiet(e)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		assert_eq(_have(e, 0, ["Draco"]), [1 if basics == 5 else 0], "{10} less {2} for each of %d" % basics)


func test_jenson() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Jenson Carthalion, Druid Exile")
	_quiet(e)
	_cast(e, "Baird, Argivian Recruiter")
	assert_eq(Play.tokens(e, 0), 0, "two colors")
	_cast(e, "Fusion Elemental")
	assert_eq(Play.tokens(e, 0), 1)


func test_pure_intentions() -> void:
	var e := _game()
	Play.put(e, db, 0, HAND, "Serra Angel")
	Play.put(e, db, 0, HAND, "Hill Giant")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.priority.give(e.state, 0)
	_cast(e, "Pure Intentions")
	_they_cast(e, "Mind Rot", [ME])
	assert_eq(_held(e, ["Serra Angel", "Hill Giant"]), [1, 1], "both back")
	e = _game()
	Play.put(e, db, 0, HAND, "Pure Intentions")
	Play.put(e, db, 0, HAND, "Hill Giant")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_they_cast(e, "Mind Rot", [ME])
	assert_eq(_held(e, ["Pure Intentions"]), [0])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_held(e, ["Pure Intentions", "Hill Giant"]), [1, 0])


func test_rofellos_gift() -> void:
	var e := _game()
	for n in ["Grizzly Bears", "Llanowar Elves"]:
		Play.put(e, db, 0, HAND, n)
	for n in ["Glorious Anthem", "Sporogenesis", "The Abyss"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	_quiet(e)
	_cast(e, "Rofellos's Gift")
	assert_eq(_held(e, ["Glorious Anthem", "Sporogenesis", "The Abyss"]).reduce(func(a: int, b: int) -> int: return a + b, 0), 2)


func test_another_round() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Bribe Taker")
	Play.put(e, db, 0, BF, "Elvish Visionary")
	_quiet(e)
	var hand := Play.hand(e, 0)
	e.interactive_seats = [0]
	_cast(e, "Another Round", [], {"x": 2}, func(d: PlayerDecision) -> Variant: return d.candidates.duplicate() if d.max_count > 1 else d.candidates[0])
	assert_eq(Play.hand(e, 0) - hand, 3, "once and two more times")


func test_blood_oath() -> void:
	var e := _game()
	for n in ["Shock", "Lightning Bolt", "Serra Angel"]:
		Play.put(e, db, 1, HAND, n)
	e.interactive_seats = [0]
	_quiet(e)
	_cast(e, "Blood Oath", [FACE], {}, _say(["Instant", "instant"]))
	assert_eq(Play.life(e, 1), 34)


func test_suspend_aggression() -> void:
	var e := _game("Shock")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Suspend Aggression", [giant.object_id])
	var mine: GameObject = e.state.objects[int(e.state.zones.get_zone(EXILE, 0).object_ids[0])]
	var theirs: GameObject = e.state.objects[int(e.state.zones.get_zone(EXILE, 1).object_ids[0])]
	assert_eq([e.can_play_from_exile(0, mine), e.can_play_from_exile(1, theirs), e.can_play_from_exile(0, theirs)], [true, true, false], "each owner their own")


func test_cautery_sliver() -> void:
	var e := _game()
	var s := Play.put(e, db, 0, BF, "Cautery Sliver")
	_quiet(e)
	var given := e._active_abilities(s).filter(func(a: Ability) -> bool: return a.kind == &"ACTIVATED")
	assert_eq(given.size(), 2, "it has both, as all Slivers do")
	assert_true(Play.activate(e, 0, s, given[0], [FACE]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39)
	assert_eq(_have(e, 0, ["Cautery Sliver"]), [0])


func test_old_man_willow() -> void:
	var e := _game()
	var o := Play.put(e, db, 0, BF, "Old Man Willow")
	Play.put(e, db, 0, BF, "Ornithopter")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(_pt(e, o), [20, 20])
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [o], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([_have(e, 0, ["Ornithopter"]), _have(e, 1, ["Grizzly Bears"])], [[0], [0]])


func test_wild_shape() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Wild Shape", [bears.object_id], {"modes": [1]})
	assert_eq([_pt(e, bears), e.has_keyword(bears, "Reach")], [[1, 5], true])
	assert_true(Query._matches(bears, bears, {"subtype": "Spider"}) and not Query._matches(bears, bears, {"subtype": "Giant"}))


func test_szarekh() -> void:
	var e := _game("Ornithopter")
	var s := Play.put(e, db, 0, BF, "Szarekh, the Silent King")
	_quiet(e)
	assert_eq(Play.combat(e, [s], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([_held(e, ["Ornithopter"]), Play.count_in(e, GRAVEYARD, 0, "Ornithopter")], [[1], 2])


func test_shared_animosity() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Shared Animosity")
	var gang: Array = []
	for n in ["Goblin Piker", "Raging Goblin", "Hill Giant"]:
		gang.append(Play.put(e, db, 0, BF, n))
	_quiet(e)
	assert_eq(Play.combat(e, gang, {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq(gang.map(func(o: GameObject) -> int: return e.power_of(o)), [3, 2, 3])


func test_superior_numbers() -> void:
	var e := _game()
	for _i in 4:
		Play.put(e, db, 0, BF, "Grizzly Bears")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Superior Numbers", [angel.object_id, FACE])
	assert_eq(angel.damage_marked, 3)


func test_qasali_ambusher() -> void:
	var e := _game()
	var a := Play.put(e, db, 1, BF, "Grizzly Bears")
	var q := Play.put(e, db, 0, HAND, "Qasali Ambusher")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.priority.give(e.state, 0)
	assert_true(not Play.cast(e, 0, q, [], {"mode": "own_cast", "own_idx": 0}).ok, "nothing attacks yet")
	e.priority.give(e.state, 1)
	assert_eq(Play.combat(e, [a], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	for id in e.state.zones.get_zone(BF).object_ids:
		if (e.state.objects[id] as GameObject).controller_id == 0:
			(e.state.objects[id] as GameObject).tapped = true
	e.priority.give(e.state, 0)
	var r := Play.cast(e, 0, q, [], {"mode": "own_cast", "own_idx": 0})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Qasali Ambusher"]), [1])


func test_namor() -> void:
	var e := _game()
	var n := Play.put(e, db, 0, BF, "Namor the Sub-Mariner")
	_quiet(e)
	assert_eq(e.power_of(n), 1)
	_they_cast(e, "Shock", [FACE])
	_cast(e, "Counsel of the Soratami")
	assert_eq([Play.tokens(e, 0), e.power_of(n)], [1, 2], "{2}{U}: one symbol")


func test_nissas_pilgrimage() -> void:
	for mastery in [false, true]:
		var e := _game("Forest")
		if mastery:
			Play.put(e, db, 0, GRAVEYARD, "Shock")
			Play.put(e, db, 0, GRAVEYARD, "Lightning Bolt")
		_quiet(e)
		_cast(e, "Nissa's Pilgrimage")
		assert_eq([_have(e, 0, ["Forest"]), _held(e, ["Forest"])], [[5], [2 if mastery else 1]])


func test_fires_of_mount_doom() -> void:
	var e := _game("Shock")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var axe := Play.put(e, db, 1, BF, "Bonesplitter")
	axe.attached_to = giant.object_id
	_quiet(e)
	_cast(e, "Fires of Mount Doom", [], {})
	assert_eq([giant.damage_marked, _have(e, 1, ["Bonesplitter"])], [2, [0]])
	_use(e, Play.on_battlefield(e, 0, "Fires of Mount Doom"), 0)
	var c: GameObject = e.state.objects[int(e.state.zones.get_zone(EXILE, 0).object_ids[0])]
	var r := Play.cast(e, 0, c, [FACE])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [38, 36])


func test_quarantine_field() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Serra Angel")
	Play.put(e, db, 1, BF, "Sol Ring")
	_quiet(e)
	_cast(e, "Quarantine Field", [], {"x": 2})
	assert_eq(e.state.zones.get_zone(EXILE, 1).object_ids.size(), 2)
	e.destroy_permanent(Play.on_battlefield(e, 0, "Quarantine Field"))
	Play.resolve(e)
	assert_eq(_have(e, 1, ["Hill Giant", "Serra Angel", "Sol Ring"]), [1, 1, 1])


func test_kaervek() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Kaervek, the Punisher")
	Play.put(e, db, 0, GRAVEYARD, "Mind Rot")
	Play.put(e, db, 1, HAND, "Hill Giant")
	Play.put(e, db, 1, HAND, "Shock")
	_quiet(e)
	_cast(e, "Lightning Bolt", [FACE])
	assert_eq([Play.count_in(e, EXILE, 0, "Mind Rot"), Play.life(e, 0), Play.hand(e, 1)], [1, 38, 0])


func test_xenic_poltergeist() -> void:
	var e := _game()
	var x := Play.put(e, db, 0, BF, "Xenic Poltergeist")
	var h := Play.put(e, db, 0, BF, "Radiant Lotus")
	_quiet(e)
	_use(e, x, 0, [h.object_id])
	assert_eq(_pt(e, h), [6, 6])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(e.is_creature_now(h), "the rival's turn too")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_true(not e.is_creature_now(h))


func test_bloodbond_march() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Bloodbond March")
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 1, GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	_quiet(e)
	_cast(e, "Grizzly Bears")
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _have(e, 1, ["Grizzly Bears", "Hill Giant"])], [[2], [1, 0]])


func test_summoning_trap() -> void:
	var e := _game("Serra Angel")
	var trap := Play.put(e, db, 0, HAND, "Summoning Trap")
	_quiet(e)
	var giant := Play.put(e, db, 0, HAND, "Hill Giant")
	assert_true(Play.cast(e, 0, giant).ok)
	var spell := (e.state.stack as MagicStack).entries.back() as StackEntry
	e.priority.give(e.state, 1)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Counterspell"), [spell.stack_id]).ok)
	Play.resolve(e)
	for id in e.state.zones.get_zone(BF).object_ids:
		(e.state.objects[id] as GameObject).tapped = true
	var r := Play.cast(e, 0, trap, [], {"mode": "alt_cost"})
	assert_true(r.ok and e.state.mode != EngineEnums.EngineMode.PAYING_COSTS, "for {0}: " + r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Serra Angel"]), [1])


func test_jaces_machinations() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Jace's Machinations")
	var jace: GameObject = null
	for id in e.state.zones.get_zone(BF).object_ids:
		if (e.state.objects[id] as GameObject).is_token:
			jace = e.state.objects[id]
	assert_true(jace != null and int(jace.counters.get("loyalty", 0)) == 8)
	Play.to_step(e, EngineEnums.Step.END)
	var hand := Play.hand(e, 0)
	_use(e, jace, 1)
	assert_eq(Play.hand(e, 0) - hand, 1, "in the end step")


func test_entangling_trap() -> void:
	var e := _game("Serra Angel")
	Play.put(e, db, 0, BF, "Entangling Trap")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	for id in e.state.zones.get_zone(LIBRARY, 1).object_ids:
		(e.state.objects[id] as GameObject).definition = db.definition_for("Forest")
	_cast(e, "Lash Out", [Play.put(e, db, 1, BF, "Grizzly Bears").object_id])
	assert_true(giant.tapped)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(giant.tapped, "you won: it stays tapped")


func test_maralen() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Maralen of the Mornsong")
	_quiet(e)
	var hand := Play.hand(e, 1)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([Play.life(e, 1), Play.hand(e, 1) - hand], [37, 1])


func _held(e: RulesEngine, cards: Array) -> Array:
	return cards.map(func(n: String) -> int: return Play.count_in(e, HAND, 0, n))


func _in_yard(e: RulesEngine, card: String) -> GameObject:
	for id in e.state.zones.get_zone(GRAVEYARD, 0).object_ids:
		if ((e.state.objects[id] as GameObject).definition as CardDefinition).name == card:
			return e.state.objects[id]
	return null


# --- New names ---------------------------------------------------------------------------------------------------------

func test_the_irencrag() -> void:
	var e := _game()
	var i := Play.put(e, db, 0, BF, "The Irencrag")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Baird, Argivian Recruiter")
	assert_eq(Query.called(i), "Everflame, Heroes' Legacy")
	assert_true(Query._matches(i, i, {"subtype": "Equipment"}))
	var ways := e._active_abilities(i)
	assert_eq(ways.filter(func(a: Ability) -> bool: return a.kind == &"MANA").size(), 0, "no mana any more")
	assert_eq(ways.filter(func(a: Ability) -> bool: return a.kind == &"TRIGGERED").size(), 0)
	i.attached_to = bears.object_id
	e.state.log.append(EngineEnums.EventType.NOTE, 0, {})
	assert_eq(_pt(e, bears), [5, 5])


func test_the_curse_of_fenric() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	var c := Play.put(e, db, 0, BF, "The Curse of Fenric")
	_quiet(e)
	c.counters["lore"] = 1
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	var fenric: GameObject = null
	for id in e.state.zones.get_zone(BF).object_ids:
		if Query.called(e.state.objects[id]) == "Fenric":
			fenric = e.state.objects[id]
	assert_true(fenric != null, "somebody became Fenric")
	assert_eq([_pt(e, fenric), e.has_keyword(fenric, "Flying")], [[6, 6], false])
	assert_true(Query._matches(fenric, fenric, {"name": "fenric", "subtype": "Horror"}) and angel.zone == BF)


func test_tenth_district_hero() -> void:
	var e := _game()
	var h := Play.put(e, db, 0, BF, "Tenth District Hero")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	for _i in 4:
		Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	_quiet(e)
	_use(e, h, 0)
	assert_eq([_pt(e, h), e.has_keyword(h, "Vigilance")], [[4, 4], true])
	_use(e, h, 1)
	assert_eq([_pt(e, h), Query.called(h), e.has_keyword(bears, "Indestructible"), e.has_keyword(h, "Indestructible")], [[5, 5], "Mileva, the Stalwart", true, false])
	assert_true(Query._matches(h, h, {"legendary": true, "subtype": "Detective"}))


func test_transforming_an_incubator_from_outside() -> void:
	var e := _game()
	_quiet(e)
	_cast(e, "Progenitor Exarch", [], {"x": 1})
	var inc: GameObject = null
	for id in e.state.zones.get_zone(BF).object_ids:
		if (e.state.objects[id] as GameObject).is_token:
			inc = e.state.objects[id]
	assert_true(inc != null and not e.is_creature_now(inc))
	var x := Play.on_battlefield(e, 0, "Progenitor Exarch")
	x.summoned_this_turn = false
	_use(e, x, 0, [inc.object_id])
	assert_eq([e.is_creature_now(inc), _pt(e, inc)], [true, [3, 3]])


## A spell that is still asking keeps its place: what it made trigger waits below it (CR 603.3), so the answer still counts.
func test_a_question_after_something_entered() -> void:
	var e := _game("Forest")
	e.interactive_seats = [0]
	Play.put(e, db, 0, BF, "Elvish Visionary")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Another Round"), [], {"x": 1}).ok)
	e.submit(Fixtures.pass_priority(0))
	e.submit(Fixtures.pass_priority(1))
	for i in 2:
		assert_true(e.asking(), "question %d" % i)
		var a := GameAction.new()
		a.player_id = 0
		a.kind = GameAction.Kind.SUBMIT_DECISION
		a.extra = {choice = (e.state.pending_decision as PlayerDecision).candidates[0]}
		var r := e.submit(a)
		assert_true(r.ok, r.error)
	assert_true(not e.asking())
	assert_eq((e.state.stack as MagicStack).entries.size(), 2, "both triggers wait for the spell to be done")


## "You may draw that many cards. Do this only once each turn.": saying no leaves it open, doing it closes it.
func test_do_this_only_once() -> void:
	var e := _game()
	e.interactive_seats = [0]
	Play.put(e, db, 0, BF, "Terrasymbiosis")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	var asked := [0]
	var hand := Play.hand(e, 0)
	for say in [false, true, true]:
		e.add_counters(bears, "+1/+1", 2, 0)
		Play.resolve(e, func(_d: PlayerDecision) -> Variant:
			asked[0] += 1
			return say)
	assert_eq([asked[0], Play.hand(e, 0) - hand], [2, 2])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	hand = Play.hand(e, 0)
	e.add_counters(bears, "+1/+1", 1, 0)
	Play.resolve(e, func(_d: PlayerDecision) -> Variant: return true)
	assert_eq(Play.hand(e, 0) - hand, 1, "a new turn")


## Corruption of Towashi has two events in one line: once each turn for both of them together.
func test_once_for_the_whole_line() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Corruption of Towashi")
	_quiet(e)
	_cast(e, "Progenitor Exarch", [], {"x": 2})
	var hand := Play.hand(e, 0)
	for id in e.state.zones.get_zone(BF).object_ids.duplicate():
		var o: GameObject = e.state.objects[id]
		if o.is_token:
			_use(e, o, 0)
	assert_eq(Play.hand(e, 0) - hand, 1)
