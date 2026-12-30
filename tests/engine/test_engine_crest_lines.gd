@tool
extends McpTestSuite
## The rules of CrestWords and CrestEffects, played on the cards that have them.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Holistic Wisdom", "Great Train Heist", "Smuggler's Buggy", "Peer Pressure", "Turtle Tracks", "Coalition Relic", "Minion of Leshrac", "Reversal of Fortune",
	"Swashbuckler Extraordinaire", "Kozilek's Unsealing", "Dauthi Voidwalker", "Zedruu the Greathearted", "Harness the Storm", "Steel Hellkite", "Insubordination",
	"Shanna, Purifying Blade", "Countryside Crusher", "Manabond", "Tamiyo, Upriser Crowned", "Breathstealer's Crypt", "Lyzolda, the Blood Witch", "Fortified Beachhead",
	"Knowledge Exploitation", "Skophos Maze-Warden", "Dr. Joseph M'Benga", "Moonlight Hunt", "Talion, the Kindly Lord", "Coveted Jewel", "Laboratory Drudge",
	"Elspeth Conquers Death", "Neerdiv, Devious Diver", "Adrestia", "Captain America, Living Legend", "Devouring Hellion", "Ichneumon Druid", "Death or Glory",
	"Mercy Killing", "Doom's Time Platform", "Novel Nunchaku", "The Guardian of Forever", "Martyr's Bond", "The War Doctor", "Galloping Lizrog"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Swamp", "Shock", "Lightning Bolt", "Ornithopter", "Serra Angel", "Wind Drake",
	"Bonesplitter", "Sol Ring", "Pacifism", "Divination", "Giant Growth", "Darksteel Myr", "Goblin Piker", "Shivan Dragon", "Fugitive Wizard", "Mind Rot", "Counterspell",
	"Savannah Lions", "Holy Strength", "Murder", "Air Elemental", "Glorious Anthem", "Watchwolf", "Raging Goblin", "Labyrinth of Skophos", "Think Twice", "Healing Salve",
	"Royal Assassin", "Walking Corpse", "Coral Merfolk", "Air Marshal", "Honor Guard"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_crest_lines"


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


# --- What was used to pay, what was cast -------------------------------------------------------------------------------

func test_holistic_wisdom() -> void:
	for pair in [["Hill Giant", 1], ["Shock", 0]]:
		var e := _game()
		var w := Play.put(e, db, 0, BF, "Holistic Wisdom")
		var bears := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
		Play.put(e, db, 0, HAND, str(pair[0]))
		_quiet(e)
		_use(e, w, 0, [bears.object_id])
		assert_eq(Play.count_in(e, HAND, 0, "Grizzly Bears"), pair[1], str(pair[0]))
		assert_eq(Play.count_in(e, EXILE, 0, str(pair[0])), 1)


func test_lyzolda() -> void:
	var e := _game()
	var l := Play.put(e, db, 0, BF, "Lyzolda, the Blood Witch")
	Play.put(e, db, 0, BF, "Goblin Piker")
	_quiet(e)
	var hand := Play.hand(e, 0)
	_use(e, l, 0, [FACE])
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Goblin Piker"), 1)
	assert_eq(Play.life(e, 1), 38, "red: 2 damage")
	assert_eq(Play.hand(e, 0), hand, "not black: no card")
	Play.put(e, db, 0, BF, "Walking Corpse")
	_quiet(e)
	_use(e, l, 0, [FACE])
	assert_eq([Play.life(e, 1), Play.hand(e, 0)], [38, hand + 1], "black: a card, no damage")


func test_the_guardian_of_forever() -> void:
	var e := _game()
	var g := Play.put(e, db, 0, BF, "The Guardian of Forever")
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_use(e, g, 0)
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Hill Giant"), 1)
	Play.to_step(e, EngineEnums.Step.END)
	assert_eq(_have(e, 0, ["Hill Giant"]), [1], "back at the end step")


func test_martyrs_bond() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Martyr's Bond")
	var ring := Play.put(e, db, 0, BF, "Sol Ring")
	Play.put(e, db, 1, BF, "Bonesplitter")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	e.destroy_permanent(ring)
	Play.resolve(e)
	assert_eq(_have(e, 1, ["Bonesplitter", "Grizzly Bears"]), [0, 1], "an artifact for an artifact")


func test_devouring_hellion() -> void:
	var e := _game()
	e.interactive_seats = [0]
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Goblin Piker")
	_quiet(e)
	_cast(e, "Devouring Hellion")
	var h := Play.on_battlefield(e, 0, "Devouring Hellion")
	var gone := 2 - Play.count_in(e, BF, 0, "Grizzly Bears") - Play.count_in(e, BF, 0, "Goblin Piker")
	assert_true(h != null and gone > 0, "something was sacrificed")
	assert_eq(_plus(h), 2 * gone)


func test_galloping_lizrog() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	bears.counters["+1/+1"] = 3
	_quiet(e)
	_cast(e, "Galloping Lizrog")
	var l := Play.on_battlefield(e, 0, "Galloping Lizrog")
	var taken := 3 - _plus(bears)
	assert_true(taken > 0, "some were removed")
	assert_eq(_plus(l), 2 * taken)


# --- Groups ------------------------------------------------------------------------------------------------------------

func test_peer_pressure() -> void:
	var e := _game()
	for n in ["Goblin Piker", "Raging Goblin"]:
		Play.put(e, db, 0, BF, n)
	Play.put(e, db, 1, BF, "Goblin Piker")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Peer Pressure", [], {}, _say(["Goblin"]))
	assert_eq(_have(e, 1, ["Goblin Piker", "Grizzly Bears"]), [0, 1])
	assert_eq(Play.count_in(e, BF, 0, "Goblin Piker"), 2)


func test_moonlight_hunt() -> void:
	var e := _game()
	for n in ["Watchwolf", "Hill Giant"]:
		Play.put(e, db, 0, BF, n)
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	_cast(e, "Moonlight Hunt", [angel.object_id])
	assert_eq(angel.damage_marked, 3, "only the Wolf bites")


func test_novel_nunchaku() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Goblin Piker")
	_quiet(e)
	_cast(e, "Novel Nunchaku")
	assert_eq(Play.on_battlefield(e, 0, "Novel Nunchaku").attached_to, giant.object_id)
	assert_eq(_have(e, 1, ["Goblin Piker"]), [0], "it fought")
	assert_eq(giant.damage_marked, 2)


func test_skophos_maze_warden() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Skophos Maze-Warden")
	var maze := Play.put(e, db, 0, BF, "Labyrinth of Skophos")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	## (it aims at an attacking or blocking creature)
	e.state.active_player_id = 1
	e.priority.give(e.state, 1)
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	e.priority.give(e.state, 0)
	_use(e, maze, 0, [bears.object_id])
	assert_eq(_have(e, 1, ["Grizzly Bears"]), [0], "fought by the Warden first")


func test_tamiyo_upriser_crowned() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Tamiyo, Upriser Crowned")
	Play.resolve(e)
	assert_eq(e.state.monarch_id, 0)
	var a := Play.put(e, db, 1, BF, "Grizzly Bears")
	var b := Play.put(e, db, 1, BF, "Hill Giant")
	var c := Play.put(e, db, 1, BF, "Goblin Piker")
	_quiet(e)
	e.state.active_player_id = 1
	e.priority.give(e.state, 1)
	assert_eq(Play.combat(e, [a, b]), "")
	assert_eq([int(a.counters.get("stun", 0)), int(b.counters.get("stun", 0)), int(c.counters.get("stun", 0))], [1, 1, 0])
	assert_true(a.tapped and b.tapped and not c.tapped)


func test_steel_hellkite() -> void:
	var e := _game()
	var h := Play.put(e, db, 0, BF, "Steel Hellkite")
	for n in ["Grizzly Bears", "Bonesplitter", "Hill Giant"]:
		Play.put(e, db, 1, BF, n)
	Play.put(e, db, 0, BF, "Savannah Lions")
	_quiet(e)
	_use(e, h, 1, [], {"x": 1})
	assert_eq(_have(e, 1, ["Bonesplitter"]), [1], "nobody was hit yet")
	e = _game()
	h = Play.put(e, db, 0, BF, "Steel Hellkite")
	for n in ["Grizzly Bears", "Bonesplitter", "Hill Giant"]:
		Play.put(e, db, 1, BF, n)
	Play.put(e, db, 0, BF, "Savannah Lions")
	_quiet(e)
	assert_eq(Play.combat(e, [h]), "")
	_use(e, h, 1, [], {"x": 1})
	assert_eq(_have(e, 1, ["Bonesplitter", "Grizzly Bears", "Hill Giant"]), [0, 1, 1])
	assert_eq(_have(e, 0, ["Savannah Lions"]), [1], "only the player who was hit")


func test_swashbuckler_extraordinaire() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var s := Play.put(e, db, 0, BF, "Swashbuckler Extraordinaire")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1)
	assert_eq(Play.combat(e, [s], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0, "the Treasure was sacrificed")
	assert_true(e.has_keyword(s, "Double strike"))


# --- Combat ------------------------------------------------------------------------------------------------------------

func test_great_train_heist() -> void:
	var e := _game()
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Great Train Heist", [FACE], {"modes": [2]})
	assert_eq(Play.combat(e, [bears]), "")
	assert_eq(Play.tokens(e, 0), 1, "a Treasure for the hit")


func test_coveted_jewel() -> void:
	var e := _game()
	var j := Play.put(e, db, 0, BF, "Coveted Jewel")
	Play.resolve(e)
	var a := Play.put(e, db, 1, BF, "Grizzly Bears")
	var b := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	j.tapped = true
	var hand := Play.hand(e, 1)
	e.state.active_player_id = 1
	e.priority.give(e.state, 1)
	assert_eq(Play.combat(e, [a, b]), "")
	assert_eq(Play.count_in(e, BF, 1, "Coveted Jewel"), 1)
	assert_eq(Play.hand(e, 1), hand + 3, "three cards, once")
	assert_true(not Play.on_battlefield(e, 1, "Coveted Jewel").tapped)


func test_captain_america_living_legend() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Captain America, Living Legend")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_true(not bears.tapped, "untapped again")


func test_adrestia() -> void:
	for crew in [["Royal Assassin", 1], ["Grizzly Bears", 0]]:
		var e := _game()
		var a := Play.put(e, db, 0, BF, "Adrestia")
		var who := Play.put(e, db, 0, BF, str(crew[0]))
		_quiet(e)
		var hand := Play.hand(e, 0)
		_crew(e, a)
		assert_true(who.tapped)
		assert_eq(Play.combat(e, [a], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
		assert_eq(Play.hand(e, 0) - hand, int(crew[1]), str(crew[0]))
		assert_eq(Query._matches(a, a, {"subtype": "Assassin"}), int(crew[1]) == 1)


func test_the_war_doctor() -> void:
	var e := _game()
	var d := Play.put(e, db, 0, BF, "The War Doctor")
	var bears := Play.put(e, db, 1, GRAVEYARD, "Grizzly Bears")
	var other := Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	_quiet(e)
	e.state.zones.move(bears.object_id, EXILE, 1)
	Play.resolve(e)
	assert_eq(int(d.counters.get("time", 0)), 1)
	e.state.zones.move(other.object_id, EXILE, 1)
	Play.resolve(e)
	assert_eq(int(d.counters.get("time", 0)), 2)
	assert_eq(Play.combat(e, [d]), "")
	assert_eq(Play.life(e, 1) <= 35, true)


func test_insubordination() -> void:
	for attacks in [false, true]:
		var e := _game()
		var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
		_quiet(e)
		_cast(e, "Insubordination", [bears.object_id])
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		assert_eq(e.state.active_player_id, 1)
		if attacks:
			assert_eq(Play.combat(e, [bears]), "")
		Play.to_step(e, EngineEnums.Step.END)
		assert_eq(Play.life(e, 1), 40 if attacks else 38, "attacked: %s" % attacks)


# --- Turns and steps ---------------------------------------------------------------------------------------------------

func test_coalition_relic() -> void:
	var e := _game()
	var r := Play.put(e, db, 0, BF, "Coalition Relic")
	r.counters["charge"] = 2
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.state.active_player_id, 0)
	Play.resolve(e)
	assert_eq(int(r.counters.get("charge", 0)), 0)
	assert_eq(e.mana.pool(0).total(), 2)


func test_minion_of_leshrac() -> void:
	var e := _game()
	var m := Play.put(e, db, 0, BF, "Minion of Leshrac")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 35, "nothing else to sacrifice")
	assert_true(m.tapped)
	e = _game()
	m = Play.put(e, db, 0, BF, "Minion of Leshrac")
	Play.put(e, db, 0, BF, "Savannah Lions")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 40)
	assert_true(not m.tapped)
	assert_eq(_have(e, 0, ["Savannah Lions"]), [0])


func test_manabond() -> void:
	var e := _game()
	e.interactive_seats = [0]
	Play.put(e, db, 0, BF, "Manabond")
	for n in ["Forest", "Forest", "Shock", "Hill Giant"]:
		Play.put(e, db, 0, HAND, n)
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	assert_eq(Play.count_in(e, BF, 0, "Forest"), 6)
	assert_eq(Play.hand(e, 0), 0, "the rest is discarded")
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Hill Giant"), 1)


func test_countryside_crusher() -> void:
	var e := _game("Forest")
	var c := Play.put(e, db, 0, BF, "Countryside Crusher")
	var lib: Array = e.state.zones.get_zone(LIBRARY, 0).object_ids
	var giant := Play.put(e, db, 0, LIBRARY, "Hill Giant")
	lib.erase(giant.object_id)
	lib.insert(2, giant.object_id)
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(_plus(c), 2, "two lands went by")
	assert_eq(int(e.state.zones.get_zone(LIBRARY, 0).object_ids[0]), giant.object_id, "the Giant stays on top")


func test_laboratory_drudge() -> void:
	for cast in [false, true]:
		var e := _game()
		Play.put(e, db, 0, BF, "Laboratory Drudge")
		var t := Play.put(e, db, 0, GRAVEYARD, "Think Twice")
		_quiet(e)
		if cast:
			assert_true(Play.cast(e, 0, t, [], {"mode": "flashback"}).ok)
			Play.resolve(e)
		var hand := Play.hand(e, 0)
		Play.to_step(e, EngineEnums.Step.END)
		assert_eq(Play.hand(e, 0) - hand, 1 if cast else 0, "cast: %s" % cast)


func test_shanna_purifying_blade() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Shanna, Purifying Blade")
	_quiet(e)
	_cast(e, "Healing Salve", [ME], {"modes": [0]})
	assert_eq(Play.life(e, 0), 43)
	var hand := Play.hand(e, 0)
	Play.to_step(e, EngineEnums.Step.END)
	assert_eq(Play.hand(e, 0) - hand, 3, "no more than the life gained")


func test_zedruu() -> void:
	var e := _game()
	var z := Play.put(e, db, 0, BF, "Zedruu the Greathearted")
	var ring := Play.put(e, db, 0, BF, "Sol Ring")
	_quiet(e)
	_use(e, z, 0, [FACE, ring.object_id])
	assert_eq(_have(e, 1, ["Sol Ring"]), [1])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	var hand := Play.hand(e, 0)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.hand(e, 0) - hand], [41, 1])


# --- Casting -----------------------------------------------------------------------------------------------------------

func test_kozileks_unsealing() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Kozilek's Unsealing")
	_quiet(e)
	_cast(e, "Grizzly Bears")
	assert_eq(Play.tokens(e, 0), 0, "two mana is too little")
	_cast(e, "Hill Giant")
	assert_eq(Play.tokens(e, 0), 2)


func test_talion() -> void:
	var e := _game()
	var t := Play.put(e, db, 0, BF, "Talion, the Kindly Lord")
	_quiet(e)
	t.marks["chosen_number"] = 3
	var hand := Play.hand(e, 0)
	e.state.active_player_id = 1
	_they_cast(e, "Hill Giant")
	assert_eq([Play.life(e, 1), Play.hand(e, 0) - hand], [38, 1], "power 3")
	_they_cast(e, "Grizzly Bears")
	assert_eq([Play.life(e, 1), Play.hand(e, 0) - hand], [38, 1], "nothing on it is 3")


func test_ichneumon_druid() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Ichneumon Druid")
	_quiet(e)
	_they_cast(e, "Shock", [ME])
	assert_eq(Play.life(e, 1), 40, "the first is free")
	_they_cast(e, "Shock", [ME])
	assert_eq(Play.life(e, 1), 36)
	_they_cast(e, "Shock", [ME])
	assert_eq(Play.life(e, 1), 32)


func test_harness_the_storm() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Harness the Storm")
	Play.put(e, db, 0, GRAVEYARD, "Shock")
	Play.put(e, db, 0, GRAVEYARD, "Lightning Bolt")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	assert_eq(Play.life(e, 1), 36, "both Shocks, not the Bolt")
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Lightning Bolt"), 1)


func test_reversal_of_fortune() -> void:
	var e := _game()
	e.interactive_seats = [0]
	Play.put(e, db, 1, HAND, "Lightning Bolt")
	Play.put(e, db, 1, HAND, "Hill Giant")
	_quiet(e)
	_cast(e, "Reversal of Fortune", [FACE], {}, func(d: PlayerDecision) -> Variant:
		return FACE if d.candidates.has(FACE) else null)
	assert_eq(Play.life(e, 1), 37, "their Bolt, copied")
	assert_eq(Play.count_in(e, HAND, 1, "Lightning Bolt"), 1, "the card stays in their hand")


func test_knowledge_exploitation() -> void:
	var e := _game()
	Play.put(e, db, 1, LIBRARY, "Divination")
	_quiet(e)
	var hand := Play.hand(e, 0)
	_cast(e, "Knowledge Exploitation", [FACE])
	assert_eq(Play.hand(e, 0) - hand, 2, "you cast it")
	assert_eq(Play.count_in(e, GRAVEYARD, 1, "Divination"), 1, "it's still their card")


func test_dauthi_voidwalker() -> void:
	var e := _game()
	var d := Play.put(e, db, 0, BF, "Dauthi Voidwalker")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	e.destroy_permanent(angel)
	Play.resolve(e)
	assert_eq(Play.count_in(e, EXILE, 1, "Serra Angel"), 1)
	_use(e, d, 0)
	var there: GameObject = null
	for id in e.state.zones.get_zone(EXILE, 1).object_ids:
		there = e.state.objects[id]
	assert_eq(int(there.counters.get("void", 0)), 1)
	for o in e.state.objects.values():
		if o is GameObject and (o as GameObject).zone == BF and (o as GameObject).controller_id == 0:
			(o as GameObject).tapped = true
	var r := Play.cast(e, 0, there)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Serra Angel"]), [1], "cast for free, under your control")


func test_smugglers_buggy() -> void:
	var e := _game("Hill Giant")
	var b := Play.put(e, db, 0, BF, "Smuggler's Buggy")
	Play.resolve(e)
	var who := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.count_in(e, EXILE, 0, "Hill Giant"), 1)
	_crew(e, b)
	assert_true(who.tapped)
	assert_eq(Play.combat(e, [b]), "")
	assert_eq(_have(e, 0, ["Hill Giant", "Smuggler's Buggy"]), [1, 0], "cast, and the Buggy goes back")
	assert_eq(Play.count_in(e, HAND, 0, "Smuggler's Buggy"), 1)


func test_dooms_time_platform() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Doom's Time Platform")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	_quiet(e)
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq(Play.count_in(e, EXILE, 0, "Serra Angel"), 1)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(_have(e, 0, ["Serra Angel"]), [1], "cast when the last counter goes")


func test_neerdiv() -> void:
	var e := _game()
	var n := Play.put(e, db, 0, BF, "Neerdiv, Devious Diver")
	var t := Play.put(e, db, 0, GRAVEYARD, "Think Twice")
	_quiet(e)
	assert_true(Play.cast(e, 0, t, [], {"mode": "flashback"}).ok)
	Play.resolve(e)
	assert_eq(_plus(n), 1)


# --- Cards that go somewhere -------------------------------------------------------------------------------------------

func test_turtle_tracks() -> void:
	var e := _game("Forest")
	_cast(e, "Turtle Tracks", [ME, FACE])
	assert_eq([Play.count_in(e, BF, 0, "Forest"), Play.count_in(e, BF, 1, "Forest")], [5, 5])


func test_death_or_glory() -> void:
	var e := _game()
	for n in ["Serra Angel", "Grizzly Bears", "Hill Giant"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	_cast(e, "Death or Glory")
	var back := 0
	var gone := 0
	for n in ["Serra Angel", "Grizzly Bears", "Hill Giant"]:
		back += Play.count_in(e, BF, 0, n)
		gone += Play.count_in(e, EXILE, 0, n)
	assert_eq(back + gone, 3)
	assert_true(back > 0 and gone > 0, "back %d, exiled %d" % [back, gone])


func test_mercy_killing() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Mercy Killing", [giant.object_id])
	assert_eq([Play.count_in(e, GRAVEYARD, 1, "Hill Giant"), Play.tokens(e, 1), Play.tokens(e, 0)], [1, 3, 0])


func test_breathstealers_crypt() -> void:
	var e := _game("Hill Giant")
	Play.put(e, db, 0, BF, "Breathstealer's Crypt")
	_quiet(e)
	e.state.players[1].life = 2
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.count_in(e, GRAVEYARD, 1, "Hill Giant"), 1, "2 life can't pay 3")
	e.state.players[1].life = 40
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([Play.life(e, 0), Play.count_in(e, HAND, 0, "Hill Giant")], [37, 1], "you kept yours")


func test_dr_mbenga() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Dr. Joseph M'Benga")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_true(not e.has_keyword(bears, "Hexproof"))
	e.add_counters(bears, "+1/+1", 1, 0)
	assert_eq(_plus(bears), 2)
	e.add_counters(bears, "charge", 1, 1)
	assert_eq(int(bears.counters.get("charge", 0)), 1, "not when an opponent puts them")
	assert_true(e.has_keyword(bears, "Hexproof"))


func test_fortified_beachhead() -> void:
	for pair in [["Honor Guard", false], ["Grizzly Bears", true]]:
		var e := _game()
		Play.put(e, db, 0, HAND, str(pair[0]))
		var land := Play.put(e, db, 0, HAND, "Fortified Beachhead")
		_quiet(e)
		assert_true(e.submit(Fixtures.play_land(0, land.object_id)).ok)
		Play.resolve(e)
		assert_eq(Play.on_battlefield(e, 0, "Fortified Beachhead").tapped, pair[1], str(pair[0]))


func test_elspeth_conquers_death() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	_quiet(e)
	_cast(e, "Elspeth Conquers Death")
	assert_true(not e.state.objects.has(giant.object_id) or giant.zone != BF)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	assert_eq(_plus(Play.on_battlefield(e, 0, "Serra Angel")), 1, "back with a counter")
