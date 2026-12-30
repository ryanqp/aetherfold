@tool
extends McpTestSuite
## More rules of RimWords and HemWords (and their effects), played on the cards that have them.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Echoes of Eternity", "Twinflame Travelers", "Wormfang Crab", "Cloud, Midgar Mercenary", "Bloodvial Purveyor", "Coastline Marauders", "Nacatl War-Pride", "Terra Ravager",
	"Yore-Tiller Nephilim", "Strata Scythe", "Mowu, Loyal Companion", "Sidar Kondo of Jamuraa", "Mad Dog", "Saffi Eriksdotter", "Noggin Whack", "Warden of the Grove",
	"Sage-Eye Avengers", "Crackling Emergence", "Erebos's Intervention", "Mausoleum Turnkey", "Scrounge", "Dredge the Mire", "Visions of Dread", "The Three Seasons",
	"Temporal Distortion", "Vortex Elemental", "Gomazoa", "Mistbind Clique", "The Great Goblin", "Unholy Indenture", "Flame-Wreathed Phoenix", "Elvish Guidance", "Soul Ransom",
	"Kav Landseeker", "Behold the Unspeakable", "Benevolent Hydra", "Vizier of Remedies", "Rescuer Sphinx", "Thief of Blood", "Dragon's Disciple", "Mindmoil", "Prohibit",
	"Mind Roots", "Cyclone Summoner", "Sarkhan the Masterless", "Tevesh Szat, Doom of Fools", "Skulking Killer", "Aether Gust", "Ephara, God of the Polis", "Command the Stage",
	"Spellpyre Phoenix", "Ghazbán Ogre", "Elite Arcanist", "Voodoo Doll", "Hope of Ghirapur", "Conjurer's Ban", "Bounty Board", "First Family", "Death Match", "Moonmist"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Swamp", "Shock", "Lightning Bolt", "Ornithopter", "Serra Angel", "Wind Drake", "Wall of Stone",
	"Bonesplitter", "Llanowar Elves", "Healing Salve", "Murder", "Raise the Alarm", "Sol Ring", "Pacifism", "Divination", "Giant Growth", "Stone Rain", "Darksteel Myr",
	"Goblin Piker", "Mulldrifter", "Shivan Dragon", "Dark Ritual", "Scryb Sprites", "Air Elemental", "Battlegrowth", "Skinrender", "Delver of Secrets", "Ashcoat Bear", "Fugitive Wizard",
	"Wind Zendikon", "Lava Coil", "Kird Ape", "Snow-Covered Forest", "Spitting Earth"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_rim_lines"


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


func _plus(o: GameObject) -> int:
	return int(o.counters.get("+1/+1", 0))


func _pt(e: RulesEngine, o: GameObject) -> Array:
	return [e.power_of(o), e.toughness_of(o)]


## Answers a choice with the first option that has one of these words in it.
func _say(words: Array) -> Callable:
	return func(d: PlayerDecision) -> Variant:
		for w in words:
			for c in d.candidates:
				var told := str((d.info.get(str(c), {}) as Dictionary).get("label", c))
				if told.contains(str(w)):
					return (c as Dictionary).get("value", c) if c is Dictionary else c
		return null


func test_defending_players_things() -> void:
	for row in [["Terra Ravager", 20], ["Coastline Marauders", 20]]:
		var e := _game()
		var mon := Play.put(e, db, 0, BF, str(row[0]))
		assert_eq(Play.combat(e, [mon], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
		Play.resolve(e)
		assert_eq(e.power_of(mon), int(row[1]), str(row[0]))
	var e2 := _game()
	var cat := Play.put(e2, db, 0, BF, "Nacatl War-Pride")
	for _i in 3:
		Play.put(e2, db, 1, BF, "Grizzly Bears")
	assert_eq(Play.combat(e2, [cat], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	Play.resolve(e2)
	assert_eq(Play.count_in(e2, BF, 0, "Nacatl War-Pride"), 4)
	assert_eq((e2.state.combat as CombatState).attacker_ids.size(), 4)
	Play.to_step(e2, EngineEnums.Step.CLEANUP)
	assert_eq(Play.count_in(e2, BF, 0, "Nacatl War-Pride"), 1)


func test_yore_tiller() -> void:
	var e := _game()
	var mon := Play.put(e, db, 0, BF, "Yore-Tiller Nephilim")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	assert_eq(Play.combat(e, [mon], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	Play.resolve(e)
	var giant := Play.on_battlefield(e, 0, "Hill Giant")
	assert_true(giant != null and giant.tapped and (e.state.combat as CombatState).attacker_ids.has(giant.object_id))


func test_strata_scythe() -> void:
	var e := _game("Forest")
	_cast(e, "Strata Scythe")
	Play.resolve(e)
	var tool := Play.on_battlefield(e, 0, "Strata Scythe")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_true(Play.activate(e, 0, tool, Play.ability(tool), [bears.object_id]).ok)
	Play.resolve(e)
	assert_eq(_pt(e, bears), [10, 10], "eight Forests, four a side")


func test_counters_changed() -> void:
	var e := _game()
	var dog := Play.put(e, db, 0, BF, "Mowu, Loyal Companion")
	_cast(e, "Battlegrowth", [dog.object_id])
	assert_eq(_plus(dog), 2)
	var hydra := Play.put(e, db, 0, BF, "Benevolent Hydra")
	hydra.counters["+1/+1"] = 2
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_cast(e, "Battlegrowth", [bears.object_id])
	assert_eq(_plus(bears), 2)
	assert_true(Play.activate(e, 0, hydra, Play.ability(hydra), [bears.object_id]).ok)
	Play.resolve(e)
	assert_eq([_plus(bears), _plus(hydra)], [4, 1])
	_cast(e, "Battlegrowth", [hydra.object_id])
	assert_eq(_plus(hydra), 2, "another creature, not itself")
	e = _game()
	Play.put(e, db, 1, BF, "Vizier of Remedies")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_cast(e, "Skinrender", [], {}, func(_d: PlayerDecision) -> Variant: return angel.object_id)
	Play.resolve(e)
	assert_true(int(angel.counters.get("-1/-1", 0)) in [0, 2], str(angel.counters))


func test_sidar_kondo() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Sidar Kondo of Jamuraa")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var foe := Play.put(e, db, 1, BF, "Goblin Piker")
	assert_true(Play.combat(e, [bears, giant], {bears: foe}, EngineEnums.Step.DECLARE_BLOCKERS) != "")
	e = _game()
	Play.put(e, db, 0, BF, "Sidar Kondo of Jamuraa")
	giant = Play.put(e, db, 0, BF, "Hill Giant")
	foe = Play.put(e, db, 1, BF, "Goblin Piker")
	assert_eq(Play.combat(e, [giant], {giant: foe}, EngineEnums.Step.DECLARE_BLOCKERS), "")


func test_mad_dog() -> void:
	for attacks in [true, false]:
		var e := _game()
		var dog := Play.put(e, db, 0, BF, "Mad Dog")
		dog.entered_turn = -1
		if attacks:
			assert_eq(Play.combat(e, [dog]), "")
		_next_turn(e, EngineEnums.Step.UPKEEP)
		assert_eq(Play.count_in(e, BF, 0, "Mad Dog"), 1 if attacks else 0, str(attacks))


func test_saffi() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var saffi := Play.put(e, db, 0, BF, "Saffi Eriksdotter")
	assert_true(Play.activate(e, 0, saffi, Play.ability(saffi), [giant.object_id]).ok)
	Play.resolve(e)
	_cast(e, "Murder", [giant.object_id])
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Hill Giant"), 1)


func test_hands_seen() -> void:
	var e := _game()
	for n in ["Shock", "Hill Giant", "Murder", "Divination"]:
		Play.put(e, db, 1, HAND, n)
	_cast(e, "Noggin Whack", [FACE])
	assert_eq(Play.hand(e, 1), 2)
	e = _game()
	Play.put(e, db, 1, HAND, "Forest")
	Play.put(e, db, 1, HAND, "Shock")
	_cast(e, "Mind Roots", [FACE])
	var wood := e.state.objects.values().filter(func(o: GameObject) -> bool: return o != null and o.zone == BF and o.controller_id == 0 and o.owner_id == 1)
	assert_eq(wood.size(), 1)
	assert_true(not wood.is_empty() and (wood[0] as GameObject).tapped)


func test_endures() -> void:
	var e := _game()
	var grove := Play.put(e, db, 0, BF, "Warden of the Grove")
	grove.counters["+1/+1"] = 2
	_cast(e, "Grizzly Bears")
	Play.resolve(e)
	var bears := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(_plus(bears) == 2 or Play.tokens(e, 0) == 1, str(bears.counters))


func test_sage_eye() -> void:
	var e := _game()
	var monk := Play.put(e, db, 0, BF, "Sage-Eye Avengers")
	var big := Play.put(e, db, 1, BF, "Serra Angel")
	var small := Play.put(e, db, 1, BF, "Hill Giant")
	assert_true(big != null and small != null)
	e.interactive_seats = [0]
	var at_giant := func(d: PlayerDecision) -> Variant: return small.object_id if str(d.candidates).contains(str(small.object_id)) else null
	assert_eq(Play.combat(e, [monk], {}, EngineEnums.Step.DECLARE_ATTACKERS, at_giant), "")
	Play.resolve(e, at_giant)
	assert_eq([Play.count_in(e, BF, 1, "Hill Giant") + Play.count_in(e, BF, 1, "Serra Angel")], [1])
	assert_eq(Play.count_in(e, BF, 1, "Serra Angel"), 1, "power 4 isn't less than 4")


func test_crackling_emergence() -> void:
	var e := _game()
	var hill := Play.on_battlefield(e, 0, "Mountain")
	_cast(e, "Crackling Emergence", [hill.object_id])
	assert_eq(_pt(e, hill), [3, 3])
	_cast(e, "Stone Rain", [hill.object_id])
	assert_eq([Play.count_in(e, BF, 0, "Mountain"), Play.count_in(e, BF, 0, "Crackling Emergence")], [4, 0])


func test_erebos() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Erebos's Intervention", [giant.object_id], {"x": 3, "modes": [0]})
	assert_eq([Play.count_in(e, BF, 1, "Hill Giant"), Play.life(e, 0)], [0, 43])


func test_others_choose_from_graveyards() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	_cast(e, "Mausoleum Turnkey")
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Hill Giant"), 1)
	for row in [["Scrounge", "Sol Ring", [FACE]], ["Dredge the Mire", "Hill Giant", []], ["Visions of Dread", "Hill Giant", [FACE]]]:
		e = _game()
		Play.put(e, db, 1, GRAVEYARD, "Shock")
		Play.put(e, db, 1, GRAVEYARD, str(row[1]))
		_cast(e, str(row[0]), row[2])
		assert_true(Play.on_battlefield(e, 0, str(row[1])) != null, str(row[0]))


func test_visions_flashback() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 10)
	Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	var spell := Play.put(e, db, 0, GRAVEYARD, "Visions of Dread")
	assert_true(Play.cast(e, 0, spell, [FACE], {"mode": "flashback"}).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null)


func test_three_seasons() -> void:
	var e := _game()
	_cast(e, "The Three Seasons")
	Play.resolve(e)
	assert_eq(e.state.zones.get_zone(GRAVEYARD, 0).size(), 3)
	Play.put(e, db, 0, GRAVEYARD, "Snow-Covered Forest")
	var before := Play.count_in(e, HAND, 0, "Snow-Covered Forest")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Snow-Covered Forest") - before, 1)
	for _i in 5:
		Play.put(e, db, 1, GRAVEYARD, "Shock")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	assert_eq(Play.count_in(e, GRAVEYARD, 1, "Shock"), 2)


func test_temporal_distortion() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Temporal Distortion")
	var wood := Play.on_battlefield(e, 1, "Forest")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(e.submit(Fixtures.activate_mana(1, wood.object_id, Play.ability(wood, &"MANA").ability_id)).ok)
	Play.resolve(e)
	assert_eq(int(wood.counters.get("hourglass", 0)), 1)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_true(wood.tapped, "it stays tapped in the untap step")
	Play.resolve(e)
	assert_eq(int(wood.counters.get("hourglass", 0)), 0)


func test_on_top_and_shuffled() -> void:
	var e := _game()
	var fish := Play.put(e, db, 0, BF, "Vortex Elemental")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	assert_eq(Play.combat(e, [fish], {fish: bears}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	e.priority.give(e.state, 0)
	assert_true(Play.activate(e, 0, fish, Play.ability(fish)).ok)
	Play.resolve(e)
	assert_eq([Play.count_in(e, LIBRARY, 0, "Vortex Elemental"), Play.count_in(e, LIBRARY, 1, "Grizzly Bears")], [1, 1])


func test_mistbind_clique() -> void:
	var e := _game()
	var sprite := Play.put(e, db, 0, BF, "Scryb Sprites")
	assert_true(sprite != null)
	_cast(e, "Mistbind Clique")
	Play.resolve(e)
	assert_eq([Play.count_in(e, BF, 0, "Scryb Sprites"), Play.count_in(e, BF, 0, "Mistbind Clique")], [0, 1])
	assert_true(Play.on_battlefield(e, 1, "Forest").tapped)


func test_great_goblin() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "The Great Goblin")
	var piker := Play.put(e, db, 0, BF, "Goblin Piker")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_cast(e, "Battlegrowth", [bears.object_id])
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 40)
	_cast(e, "Battlegrowth", [piker.object_id])
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38)
	_cast(e, "Murder", [piker.object_id])
	Play.resolve(e)
	assert_eq(Play.count_in(e, EXILE, 0, "Island"), 1)


func test_unholy_indenture() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Unholy Indenture", [giant.object_id])
	_cast(e, "Murder", [giant.object_id])
	Play.resolve(e)
	var back := Play.on_battlefield(e, 0, "Hill Giant")
	assert_true(back != null and _plus(back) == 1)


func test_flame_wreathed_phoenix() -> void:
	var e := _game()
	_cast(e, "Flame-Wreathed Phoenix")
	Play.resolve(e)
	var bird := Play.on_battlefield(e, 0, "Flame-Wreathed Phoenix")
	var paid := _plus(bird) == 2
	assert_eq(e.has_keyword(bird, "Haste"), not paid)
	_cast(e, "Murder", [bird.object_id])
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Flame-Wreathed Phoenix"), 0 if paid else 1)


func test_elvish_guidance() -> void:
	var e := _game()
	var wood := Play.on_battlefield(e, 0, "Forest")
	Play.put(e, db, 0, BF, "Llanowar Elves")
	Play.put(e, db, 1, BF, "Llanowar Elves")
	_cast(e, "Elvish Guidance", [wood.object_id])
	wood = Play.on_battlefield(e, 0, "Forest")
	wood = e.state.objects[Play.on_battlefield(e, 0, "Elvish Guidance").attached_to]
	if wood.tapped:
		wood.tapped = false
	e.state.players[0].mana.empty()
	assert_true(e.submit(Fixtures.activate_mana(0, wood.object_id, Play.ability(wood, &"MANA").ability_id)).ok)
	assert_eq(e.state.players[0].mana.total(), 3)


func test_soul_ransom() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Soul Ransom", [giant.object_id])
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null)
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Shock")
	var aura := Play.on_battlefield(e, 0, "Soul Ransom")
	assert_false(Play.activate(e, 0, aura, Play.ability(aura)).ok)
	var before := Play.hand(e, 0)
	e.priority.give(e.state, 1)
	assert_true(Play.activate(e, 1, aura, Play.ability(aura)).ok)
	Play.resolve(e)
	assert_eq([Play.hand(e, 0) - before, Play.hand(e, 1)], [2, 0], "the Aura's controller draws")
	assert_true(Play.on_battlefield(e, 1, "Hill Giant") != null)


func test_kav_landseeker() -> void:
	var e := _game()
	_cast(e, "Kav Landseeker")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.tokens(e, 0), 1, "not this turn")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.tokens(e, 0), 1)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.tokens(e, 0), 0)


func test_behold_ii() -> void:
	for n in [0, 3]:
		var e := _game()
		_cast(e, "Behold the Unspeakable")
		Play.resolve(e)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		for card in (e.state.zones.get_zone(HAND, 0).object_ids as Array).duplicate():
			e.state.zones.move(int(card), GRAVEYARD, 0)
		for _i in n:
			Play.put(e, db, 0, HAND, "Shock")
		Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
		Play.resolve(e)
		assert_eq(Play.hand(e, 0), 5 if n == 0 else 6, str(n))


func test_as_they_enter() -> void:
	var e := _game()
	_cast(e, "Dragon's Disciple")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Dragon's Disciple")), 0)
	e = _game()
	Play.put(e, db, 0, BF, "Shivan Dragon")
	_cast(e, "Dragon's Disciple")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Dragon's Disciple")), 1)
	e = _game()
	Play.put(e, db, 0, HAND, "Shivan Dragon")
	_cast(e, "Dragon's Disciple")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Dragon's Disciple")), 1)
	e = _game()
	Play.put(e, db, 0, BF, "Grizzly Bears").counters["+1/+1"] = 2
	Play.put(e, db, 1, BF, "Hill Giant").counters["-1/-1"] = 1
	_cast(e, "Thief of Blood")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Thief of Blood")), 3)
	assert_eq(_plus(Play.on_battlefield(e, 0, "Grizzly Bears")), 0)
	e = _game()
	e.interactive_seats = [0]
	Play.put(e, db, 0, BF, "Bonesplitter")
	_cast(e, "Rescuer Sphinx")
	Play.resolve(e)
	assert_eq([_plus(Play.on_battlefield(e, 0, "Rescuer Sphinx")), Play.count_in(e, HAND, 0, "Bonesplitter")], [1, 1])


func test_mindmoil() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Mindmoil")
	for _i in 3:
		Play.put(e, db, 0, HAND, "Hill Giant")
	_cast(e, "Shock", [FACE])
	assert_eq([Play.count_in(e, HAND, 0, "Hill Giant"), Play.hand(e, 0)], [0, 3])


func test_prohibit() -> void:
	for row in [["Grizzly Bears", 0, 0], ["Hill Giant", 0, 1], ["Hill Giant", 1, 0], ["Serra Angel", 1, 1]]:
		var e := _game()
		var spell := Play.put(e, db, 0, HAND, str(row[0]))
		assert_true(Play.cast(e, 0, spell).ok)
		e.priority.give(e.state, 1)
		var top := (e.state.stack as MagicStack).entries[-1] as StackEntry
		assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Prohibit"), [top.stack_id], {"kicks": int(row[1])}).ok, str(row))
		Play.resolve(e)
		assert_eq(Play.count_in(e, BF, 0, str(row[0])), int(row[2]), str(row))


func test_cyclone_summoner() -> void:
	var e := _game()
	for n in ["Grizzly Bears", "Hill Giant", "Fugitive Wizard"]:
		Play.put(e, db, 1, BF, n)
	_cast(e, "Cyclone Summoner")
	Play.resolve(e)
	assert_eq([Play.count_in(e, BF, 1, "Grizzly Bears"), Play.count_in(e, BF, 1, "Hill Giant"), Play.count_in(e, BF, 1, "Fugitive Wizard"), Play.count_in(e, BF, 0, "Cyclone Summoner"),
		Play.count_in(e, BF, 1, "Forest")], [0, 1, 1, 1, 4])


func test_sarkhan() -> void:
	var e := _game()
	var sark := Play.put(e, db, 0, BF, "Sarkhan the Masterless")
	_quiet(e)
	assert_true(Play.activate(e, 0, sark, Play.ability(sark)).ok)
	Play.resolve(e)
	assert_eq([_pt(e, sark), e.has_keyword(sark, "Flying"), e.is_creature_now(sark)], [[4, 4], true, true])
	e = _game()
	sark = Play.put(e, db, 1, BF, "Sarkhan the Masterless")
	Play.put(e, db, 1, BF, "Shivan Dragon")
	var bears := Play.put(e, db, 0, BF, "Hill Giant")
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	Play.resolve(e)
	assert_eq(bears.damage_marked, 1)


func test_skulking_killer() -> void:
	for alone in [true, false]:
		var e := _game()
		var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
		if not alone:
			Play.put(e, db, 1, BF, "Wall of Stone")
		_cast(e, "Skulking Killer", [], {}, func(_d: PlayerDecision) -> Variant: return bears.object_id)
		Play.resolve(e)
		assert_eq(Play.count_in(e, BF, 1, "Grizzly Bears"), 0 if alone else 1, str(alone))


func test_aether_gust() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Aether Gust", [giant.object_id])
	assert_eq(Play.count_in(e, LIBRARY, 1, "Hill Giant"), 1)
	e = _game()
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Aether Gust"), [angel.object_id]).ok, "neither red nor green")


func test_last_turn() -> void:
	for mine in [true, false]:
		var e := _game()
		Play.put(e, db, 0, BF, "Ephara, God of the Polis")
		_quiet(e)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
		if mine:
			_cast(e, "Grizzly Bears")
		var before := Play.hand(e, 0)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		assert_eq(Play.hand(e, 0) - before, 1 if mine else 0, str(mine))
	var e2 := _game()
	Play.put(e2, db, 0, GRAVEYARD, "Command the Stage")
	_cast(e2, "Shock", [FACE])
	_next_turn(e2, EngineEnums.Step.UPKEEP)
	Play.resolve(e2)
	assert_eq(Play.count_in(e2, HAND, 0, "Command the Stage"), 1)


func test_ghazban_ogre() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Ghazbán Ogre")
	e.state.players[1].life = 44
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 1, "Ghazbán Ogre") != null)


func test_x_is_told() -> void:
	var e := _game()
	var doll := Play.put(e, db, 0, BF, "Voodoo Doll")
	doll.counters["pin"] = 2
	assert_true(Play.activate(e, 0, doll, Play.ability(doll), [FACE], {"x": 2}).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38)
	assert_eq(e.state.objects.values().filter(func(o: GameObject) -> bool: return o != null and o.zone == BF and o.controller_id == 0 and o.tapped).size(), 5, "{X}{X} with X = 2, and itself")
	e = _game()
	Play.put(e, db, 0, HAND, "Lightning Bolt")
	_cast(e, "Elite Arcanist")
	Play.resolve(e)
	var mage := Play.on_battlefield(e, 0, "Elite Arcanist")
	mage.summoned_this_turn = false
	assert_eq(Play.count_in(e, EXILE, 0, "Lightning Bolt"), 1)
	assert_true(Play.activate(e, 0, mage, Play.ability(mage), [], {"x": 1}).ok)
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return FACE if str(d.candidates).contains(str(FACE)) else null)
	assert_eq(Play.life(e, 0) + Play.life(e, 1), 77)


func test_bans() -> void:
	var e := _game()
	var bird := Play.put(e, db, 0, BF, "Hope of Ghirapur")
	assert_eq(Play.combat(e, [bird]), "")
	assert_true(Play.activate(e, 0, bird, Play.ability(bird), [FACE]).ok)
	Play.resolve(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_false(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Shock"), [ME]).ok)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Grizzly Bears")).ok)
	e = _game()
	e.interactive_seats = [0]
	_cast(e, "Conjurer's Ban", [], {}, func(d: PlayerDecision) -> Variant: return "Shock" if d.candidates.has("Shock") or str(d.prompt).to_lower().contains("name") else null)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_false(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Shock"), [ME]).ok)


func test_bounty_board() -> void:
	var e := _game()
	var board := Play.put(e, db, 0, BF, "Bounty Board")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	assert_true(Play.activate(e, 0, board, Play.ability(board), [giant.object_id]).ok)
	Play.resolve(e)
	assert_eq(int(giant.counters.get("bounty", 0)), 1)
	var before := Play.hand(e, 0)
	_cast(e, "Murder", [giant.object_id])
	Play.resolve(e)
	assert_eq([Play.hand(e, 0) - before, Play.life(e, 0), Play.life(e, 1)], [1, 42, 40])


func test_first_family() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Serra Angel")
	_cast(e, "Shock", [FACE])
	_cast(e, "First Family")
	assert_eq([Play.hand(e, 0), Play.life(e, 0)], [4, 44], "white, red, green and blue")


func test_death_match() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Death Match")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Serra Angel", [], {}, func(d: PlayerDecision) -> Variant: return giant.object_id if str(d.candidates).contains(str(giant.object_id)) else null)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 1, "Hill Giant") + Play.count_in(e, BF, 0, "Serra Angel"), 1)


func test_moonmist() -> void:
	var e := _game()
	var bug := Play.put(e, db, 0, BF, "Delver of Secrets")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_cast(e, "Moonmist")
	assert_eq(e.power_of(bug), 3)
	assert_eq(Play.combat(e, [giant]), "")
	assert_eq(Play.life(e, 1), 40)


func test_echoes_and_twins() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Twinflame Travelers")
	_quiet(e)
	var before := Play.hand(e, 0)
	_cast(e, "Mulldrifter")
	Play.resolve(e)
	assert_eq(Play.hand(e, 0) - before, 4, "Mulldrifter is an Elemental")
	e = _game()
	Play.put(e, db, 0, BF, "Echoes of Eternity")
	_cast(e, "Ornithopter")
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Ornithopter"), 2, "Echoes' own ability isn't another permanent's")


func test_cloud() -> void:
	var e := _game()
	var hero := Play.put(e, db, 0, BF, "Cloud, Midgar Mercenary")
	_quiet(e)
	assert_true(hero != null)
	Play.put(e, db, 0, LIBRARY, "Bonesplitter")
	_cast(e, "Raise the Alarm")
	assert_eq(Play.tokens(e, 0), 2)


func test_wormfang_crab() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Hill Giant")
	for id in (e.state.zones.get_zone(BF).object_ids as Array).duplicate():
		var o: GameObject = e.state.objects[id]
		if o.controller_id == 0 and (o.definition as CardDefinition).name in ["Plains", "Swamp", "Mountain", "Forest"]:
			e.state.zones.move(int(id), GRAVEYARD, 0)
	Play.put(e, db, 0, BF, "Wormfang Crab")
	Play.resolve(e)
	var out: int = e.state.zones.get_zone(EXILE, 0).size()
	assert_eq(out, 1)
	e.destroy_permanent(Play.on_battlefield(e, 0, "Wormfang Crab"))
	Play.resolve(e)
	assert_eq(e.state.zones.get_zone(EXILE, 0).size(), 0)
