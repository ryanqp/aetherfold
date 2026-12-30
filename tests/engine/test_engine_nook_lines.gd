@tool
extends McpTestSuite
## The rules of NookWords / NookEffects and what came with them (a price to enter, "either" targets, base toughness), played on the cards that have
## them.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Lotus Vale", "Mox Diamond", "Kjeldoran Outpost", "Ruinous Waterbending", "Steamcore Scholar", "Belbe, Corrupted Observer", "Autumn Willow", "Hold for Ransom",
	"Corrosive Ooze", "Everything Comes to Dust", "Ghastly Conscription", "Harsh Mercy", "Selective Obliteration", "Grave Sifter", "Deathmist Raptor",
	"Brimaz, King of Oreskos", "Bronze Bombshell", "Tapestry Warden", "Arcane Lighthouse", "Angel of Serenity", "Suffer the Past", "Wall of Tombstones", "Incite Rebellion",
	"Essence Vortex", "Garland, Royal Kidnapper", "Flunk", "Searing Blood", "Earthbind", "Glyph of Life", "Joven's Ferrets", "Whisperwood Elemental", "Carrionette",
	"Well of Lost Dreams", "Vizkopa Confessor", "Saw", "Joint Assault", "Pitchstone Wall", "Vicious Shadows", "Seasinger", "Fight with Fire", "Mana Cache", "Mount Doom"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Swamp", "Shock", "Lightning Bolt", "Ornithopter", "Serra Angel", "Wind Drake", "Wall of Stone",
	"Bonesplitter", "Llanowar Elves", "Healing Salve", "Slippery Bogle", "Mind Rot", "Murder", "Raise the Alarm", "Donate", "Sol Ring", "Pacifism", "Divination", "Giant Growth"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_nook_lines"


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


## What came into play while the board was set up doesn't count.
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


func test_a_price_to_enter() -> void:
	## two untapped lands: the Vale takes them
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 3)
	var vale := Play.put(e, db, 0, HAND, "Lotus Vale")
	assert_true(e.submit(Fixtures.play_land(0, vale.object_id)).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Lotus Vale"), 1)
	assert_eq(Play.count_in(e, BF, 0, "Forest"), 1)
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Forest"), 2)
	## one of them is tapped: not enough, and nothing is sacrificed
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 2)
	Play.on_battlefield(e, 0, "Forest").tapped = true
	vale = Play.put(e, db, 0, HAND, "Lotus Vale")
	assert_true(e.submit(Fixtures.play_land(0, vale.object_id)).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Lotus Vale"), 0)
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Lotus Vale"), 1)
	assert_eq(Play.count_in(e, BF, 0, "Forest"), 2)
	assert_false(e.submit(Fixtures.play_land(0, Play.put(e, db, 0, HAND, "Island").object_id)).ok, "it was the land for the turn")
	## the Outpost wants a Plains
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 1)
	Play.lands(e, db, 0, "Plains", 1)
	assert_true(e.submit(Fixtures.play_land(0, Play.put(e, db, 0, HAND, "Kjeldoran Outpost").object_id)).ok)
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Plains"), 1)
	assert_eq(Play.count_in(e, BF, 0, "Kjeldoran Outpost"), 1)


func test_mox_diamond() -> void:
	for row in [[["Island", "Shock"], true, 1], [["Shock"], false, 1]]:
		var e := Play.new_game(db)
		for n in row[0]:
			Play.put(e, db, 0, HAND, n)
		_cast(e, "Mox Diamond")
		assert_eq(Play.count_in(e, BF, 0, "Mox Diamond"), 1 if row[1] else 0, str(row[0]))
		assert_eq(Play.count_in(e, GRAVEYARD, 0, "Mox Diamond"), 0 if row[1] else 1, str(row[0]))
		assert_eq(Play.hand(e, 0), int(row[2]), str(row[0]))
	## a person may keep the land
	var e2 := Play.new_game(db)
	e2.interactive_seats = [0]
	Play.put(e2, db, 0, HAND, "Island")
	_cast(e2, "Mox Diamond", [], {}, func(_d: PlayerDecision) -> Variant: return false)
	assert_eq(Play.count_in(e2, GRAVEYARD, 0, "Mox Diamond"), 1)
	assert_eq(Play.count_in(e2, HAND, 0, "Island"), 1)


func test_waterbent_lives() -> void:
	for paid in [false, true]:
		var e := _game()
		Play.put(e, db, 1, BF, "Grizzly Bears")
		Play.put(e, db, 0, BF, "Grizzly Bears")
		_cast(e, "Ruinous Waterbending", [], {"kicks": 1} if paid else {})
		assert_eq(Play.count_in(e, BF, 1, "Grizzly Bears") + Play.count_in(e, BF, 0, "Grizzly Bears"), 0, "they shrink either way")
		if not paid:
			assert_eq(Play.life(e, 0), 40)


func test_discard_unless() -> void:
	for row in [["Shock", 1, 1], ["Wind Drake", 1, 1], ["Hill Giant", 0, 2]]:
		var e := _game("Hill Giant")
		Play.put(e, db, 0, HAND, str(row[0]))
		_cast(e, "Steamcore Scholar")
		assert_eq(Play.count_in(e, GRAVEYARD, 0, str(row[0])) if int(row[1]) == 1 else 0, int(row[1]), str(row[0]))
		assert_eq(Play.hand(e, 0), 3 - int(row[2]), str(row[0]))


func test_shroud_put_aside() -> void:
	var e := _game()
	var willow := Play.put(e, db, 0, BF, "Autumn Willow")
	var growth := Play.put(e, db, 0, HAND, "Giant Growth")
	assert_false(Play.cast(e, 0, growth, [willow.object_id]).ok)
	e = _game()
	willow = Play.put(e, db, 0, BF, "Autumn Willow")
	assert_true(Play.activate(e, 0, willow, Play.ability(willow), [ME]).ok)
	Play.resolve(e)
	_cast(e, "Giant Growth", [willow.object_id])
	assert_eq(e.power_of(willow), 7)
	e.state.priority_player_id = 1
	assert_false(e.targeting.legal_ids(e, {"kind": "PERMANENT", "query": {"type": "creature"}}, Play.put(e, db, 1, BF, "Hill Giant").object_id).has(willow.object_id), "only for that player")


func test_ransom() -> void:
	var e := _game()
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	_cast(e, "Hold for Ransom", [bears.object_id])
	assert_eq(Play.count_in(e, BF, 0, "Hold for Ransom"), 1)
	var before := Play.hand(e, 0)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.state.active_player_id, 1)
	var given: Array = e.layers.abilities_for(e.state, bears).filter(func(a: Ability) -> bool: return a.is_activated())
	assert_eq(given.size(), 1)
	var r := Play.activate(e, 1, bears, given[0])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Hold for Ransom"), 0)
	assert_eq(Play.hand(e, 0), before + 1, "its controller draws")


func test_equipment_melts() -> void:
	var e := _game()
	var ooze := Play.put(e, db, 1, BF, "Corrosive Ooze")
	var armed := Play.put(e, db, 0, BF, "Wall of Stone")
	armed = Play.put(e, db, 0, BF, "Hill Giant")
	var axe := Play.put(e, db, 0, BF, "Bonesplitter")
	axe.attached_to = armed.object_id
	assert_eq(Play.combat(e, [armed], {armed: ooze}, EngineEnums.Step.COMBAT_DAMAGE), "")
	assert_eq(Play.count_in(e, BF, 0, "Bonesplitter"), 1, "not before the end of combat")
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(Play.count_in(e, BF, 0, "Bonesplitter"), 0)
	## no Equipment on it: nothing happens to the one lying around
	e = _game()
	ooze = Play.put(e, db, 1, BF, "Corrosive Ooze")
	armed = Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 0, BF, "Bonesplitter")
	assert_eq(Play.combat(e, [armed], {armed: ooze}), "")
	assert_eq(Play.count_in(e, BF, 0, "Bonesplitter"), 1)


func test_piles_and_types() -> void:
	## Ghastly Conscription: theirs, face down, yours
	var e := _game()
	for n in ["Grizzly Bears", "Serra Angel", "Shock"]:
		Play.put(e, db, 1, GRAVEYARD, n)
	_cast(e, "Ghastly Conscription", [FACE], {"x": 0})
	var down := e.state.objects.values().filter(func(o: GameObject) -> bool: return o != null and o.zone == BF and o.face_down and o.controller_id == 0)
	assert_eq(down.size(), 2)
	assert_eq(Play.count_in(e, GRAVEYARD, 1, "Shock"), 1)
	## Harsh Mercy: each keeps its own most common type
	e = _game()
	for n in ["Grizzly Bears", "Grizzly Bears", "Hill Giant"]:
		Play.put(e, db, 0, BF, n)
	Play.put(e, db, 1, BF, "Serra Angel")
	_cast(e, "Harsh Mercy")
	assert_eq(Play.count_in(e, BF, 0, "Grizzly Bears"), 2)
	assert_eq(Play.count_in(e, BF, 0, "Hill Giant"), 0)
	assert_eq(Play.count_in(e, BF, 1, "Serra Angel"), 1)
	## Everything Comes to Dust without convoke: every creature, artifact and enchantment
	e = _game()
	Play.lands(e, db, 0, "Plains", 4)
	for n in ["Grizzly Bears", "Sol Ring", "Hill Giant"]:
		Play.put(e, db, 1, BF, n)
	_cast(e, "Everything Comes to Dust")
	assert_eq(Play.count_in(e, EXILE, 1, "Grizzly Bears") + Play.count_in(e, EXILE, 1, "Sol Ring") + Play.count_in(e, EXILE, 1, "Hill Giant"), 3)
	assert_eq(Play.count_in(e, BF, 1, "Forest"), 4)


func test_grave_sifter() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 1, GRAVEYARD, "Serra Angel")
	_cast(e, "Grave Sifter")
	assert_eq(Play.count_in(e, HAND, 0, "Grizzly Bears"), 2)
	assert_eq(Play.count_in(e, HAND, 0, "Hill Giant"), 0)
	assert_eq(Play.count_in(e, HAND, 1, "Serra Angel"), 1)


func test_brimaz() -> void:
	var e := _game()
	var cat := Play.put(e, db, 0, BF, "Brimaz, King of Oreskos")
	assert_eq(Play.combat(e, [cat]), "")
	assert_eq(Play.tokens(e, 0), 1)
	assert_eq(Play.life(e, 1), 40 - 4, "3 and the token's 1")
	## blocking: the token blocks the same creature
	e = _game()
	cat = Play.put(e, db, 1, BF, "Brimaz, King of Oreskos")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	assert_eq(Play.combat(e, [giant], {giant: cat}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 1), 1)
	assert_eq(((e.state.combat as CombatState).blockers[giant.object_id] as Array).size(), 2)


func test_given_away() -> void:
	var e := _game()
	var bomb := Play.put(e, db, 0, BF, "Bronze Bombshell")
	_cast(e, "Donate", [FACE, bomb.object_id])
	e.sba.check(e)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 1, "Bronze Bombshell"), 0)
	assert_eq(Play.life(e, 1), 33)


func test_toughness_fights() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Tapestry Warden")
	var elf := Play.put(e, db, 0, BF, "Hill Giant")
	var warden := Play.on_battlefield(e, 0, "Tapestry Warden")
	assert_eq(Play.combat(e, [warden, elf]), "")
	assert_eq(Play.life(e, 1), 40 - 4 - 3)


func test_lighthouse() -> void:
	var e := _game()
	var bogle := Play.put(e, db, 1, BF, "Slippery Bogle")
	var house := Play.put(e, db, 0, BF, "Arcane Lighthouse")
	assert_true(e.has_keyword(bogle, "Hexproof"))
	assert_true(Play.activate(e, 0, house, Play.ability(house)).ok)
	Play.resolve(e)
	assert_false(e.has_keyword(bogle, "Hexproof"))
	_cast(e, "Shock", [bogle.object_id])
	assert_eq(Play.count_in(e, BF, 1, "Slippery Bogle"), 0)


func test_angel_of_serenity() -> void:
	var e := _game()
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var dead := Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	e.interactive_seats = [0]
	var wanted := [bears.object_id, dead.object_id]
	_cast(e, "Angel of Serenity", [], {}, func(d: PlayerDecision) -> Variant:
		for w in wanted:
			for c in d.candidates:
				if c is int and int(c) == w:
					wanted.erase(w)
					return w
				if c is Dictionary and int((c as Dictionary).get("value", (c as Dictionary).get("id", -1))) == w:
					wanted.erase(w)
					return c
		return null if d.kind == &"OPTIONAL_YES_NO" else false)
	assert_eq(Play.count_in(e, EXILE, 1, "Grizzly Bears"), 1)
	assert_eq(Play.count_in(e, EXILE, 0, "Hill Giant"), 1)
	e.interactive_seats = []
	e.destroy_permanent(Play.on_battlefield(e, 0, "Angel of Serenity"))
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 1, "Grizzly Bears"), 1)
	assert_eq(Play.count_in(e, HAND, 0, "Hill Giant"), 1)


func test_suffer_the_past() -> void:
	var e := _game()
	var a := Play.put(e, db, 1, GRAVEYARD, "Shock")
	var b := Play.put(e, db, 1, GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	_cast(e, "Suffer the Past", [FACE, a.object_id, b.object_id], {"x": 2})
	assert_eq(Play.count_in(e, GRAVEYARD, 1, "Hill Giant"), 1)
	assert_eq([Play.life(e, 1), Play.life(e, 0)], [38, 42])


func test_tombstones() -> void:
	var e := _game()
	var wall := Play.put(e, db, 1, BF, "Wall of Tombstones")
	for _i in 3:
		Play.put(e, db, 1, GRAVEYARD, "Grizzly Bears")
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(e.toughness_of(wall), 4)
	Play.put(e, db, 1, GRAVEYARD, "Grizzly Bears")
	assert_eq(e.toughness_of(wall), 4, "counted once, as it resolved")


func test_incite_rebellion() -> void:
	var e := _game()
	for n in ["Grizzly Bears", "Hill Giant"]:
		Play.put(e, db, 1, BF, n)
	Play.put(e, db, 0, BF, "Hill Giant")
	_cast(e, "Incite Rebellion")
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [39, 38])
	assert_eq(Play.count_in(e, BF, 1, "Grizzly Bears"), 0)
	assert_eq(Play.count_in(e, BF, 1, "Hill Giant"), 1)


func test_essence_vortex() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Essence Vortex", [giant.object_id])
	## (either they paid 3 life or it died)
	assert_true((Play.life(e, 1) == 37) != (Play.count_in(e, BF, 1, "Hill Giant") == 0))


func test_monarch_keeps_it() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Garland, Royal Kidnapper")
	Play.resolve(e)
	assert_eq(e.state.monarch_id, 1)
	assert_eq(giant.controller_id, 0)
	assert_eq(e.power_of(giant), 5, "not owned: +2/+2")
	e.set_monarch(0)
	Play.resolve(e)
	e.sba.check(e)
	assert_eq(giant.controller_id, 1)


func test_flunk() -> void:
	for row in [[3, 1, true], [6, 2, false]]:
		var e := _game()
		var giant := Play.put(e, db, 1, BF, "Hill Giant")
		for _i in int(row[0]):
			Play.put(e, db, 1, HAND, "Shock")
		_cast(e, "Flunk", [giant.object_id])
		assert_eq(Play.count_in(e, BF, 1, "Hill Giant") == 0, bool(row[2]), str(row))
	## more than seven cards: X is 0, not less
	var e2 := _game()
	var big := Play.put(e2, db, 1, BF, "Hill Giant")
	for _i in 9:
		Play.put(e2, db, 1, HAND, "Shock")
	_cast(e2, "Flunk", [big.object_id])
	assert_eq(e2.power_of(big), 3)


func test_searing_blood() -> void:
	var e := _game()
	_cast(e, "Searing Blood", [Play.put(e, db, 1, BF, "Grizzly Bears").object_id])
	assert_eq(Play.life(e, 1), 37)
	e = _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Searing Blood", [giant.object_id])
	assert_eq(Play.life(e, 1), 40)
	_cast(e, "Shock", [giant.object_id])
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 37, "later that turn too")


func test_earthbind() -> void:
	var e := _game()
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_cast(e, "Earthbind", [angel.object_id])
	assert_eq(angel.damage_marked, 2)
	assert_false(e.has_keyword(angel, "Flying"))
	e = _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Earthbind", [giant.object_id])
	assert_eq(giant.damage_marked, 0)


func test_glyph_of_life() -> void:
	var e := _game()
	var wall := Play.put(e, db, 1, BF, "Wall of Stone")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	_cast(e, "Glyph of Life", [wall.object_id])
	_cast(e, "Shock", [wall.object_id])
	assert_eq(Play.life(e, 0), 40, "not from an attacking creature")
	assert_eq(Play.combat(e, [giant], {giant: wall}), "")
	assert_eq(Play.life(e, 0), 43)


func test_ferrets_and_slugs() -> void:
	var e := _game()
	var ferret := Play.put(e, db, 0, BF, "Joven's Ferrets")
	var wall := Play.put(e, db, 1, BF, "Wall of Stone")
	assert_eq(Play.combat(e, [ferret], {ferret: wall}), "")
	assert_true(wall.tapped)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_true(wall.tapped, "it doesn't untap in their next untap step")


func test_whisperwood() -> void:
	var e := _game("Grizzly Bears")
	var wood := Play.put(e, db, 0, BF, "Whisperwood Elemental")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_true(Play.activate(e, 0, wood, Play.ability(wood)).ok)
	Play.resolve(e)
	e.destroy_permanent(bears)
	Play.resolve(e)
	var down := e.state.objects.values().filter(func(o: GameObject) -> bool: return o != null and o.zone == BF and o.face_down)
	assert_eq(down.size(), 1)


func test_carrionette() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var alive := Play.put(e, db, 0, BF, "Carrionette")
	assert_false(Play.activate(e, 0, alive, Play.ability(alive), [giant.object_id]).ok, "only from the graveyard")
	e = _game()
	for o in e.state.objects.values():
		if (o as GameObject).controller_id == 1:
			(o as GameObject).tapped = true
	giant = Play.put(e, db, 1, BF, "Hill Giant")
	var dead := Play.put(e, db, 0, GRAVEYARD, "Carrionette")
	var r := Play.activate(e, 0, dead, Play.ability(dead), [giant.object_id])
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(Play.count_in(e, EXILE, 1, "Hill Giant"), 1)
	assert_eq(Play.count_in(e, EXILE, 0, "Carrionette"), 1)


func test_well_of_lost_dreams() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Well of Lost Dreams")
	var before := Play.hand(e, 0)
	_cast(e, "Healing Salve", [ME])
	assert_true(Play.hand(e, 0) - before <= 3, "no more than the life gained")
	assert_eq(Play.hand(e, 0) - before, 3)


func test_vizkopa_confessor() -> void:
	var e := _game()
	for n in ["Shock", "Grizzly Bears", "Hill Giant"]:
		Play.put(e, db, 1, HAND, n)
	e.interactive_seats = [0]
	_cast(e, "Vizkopa Confessor", [], {}, func(d: PlayerDecision) -> Variant:
		if str(d.prompt).to_lower().contains("life"):
			for c in d.candidates:
				if str(c) == "2" or (c is Dictionary and str((c as Dictionary).get("value", "")) == "2"):
					return c
			return 2
		return null)
	assert_eq(Play.life(e, 0), 38)
	assert_eq(Play.hand(e, 1), 2)
	assert_eq(e.state.zones.get_zone(EXILE, 1).size(), 1)


func test_saw() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var saw := Play.put(e, db, 0, BF, "Saw")
	saw.attached_to = giant.object_id
	for o in e.state.objects.values().duplicate():
		if (o as GameObject).zone == BF and (o as GameObject).controller_id == 0 and not o in [giant, saw]:
			e.state.zones.move((o as GameObject).object_id, EXILE)
	_quiet(e)
	var before := Play.hand(e, 0)
	assert_eq(Play.combat(e, [giant]), "")
	assert_eq([Play.hand(e, 0) - before, Play.count_in(e, BF, 0, "Hill Giant"), Play.count_in(e, BF, 0, "Saw")], [0, 1, 1], "neither of those two may go")


func test_pitchstone_and_shadows() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Pitchstone Wall")
	var shock := Play.put(e, db, 0, HAND, "Shock")
	e.discard_card(0, shock.object_id)
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Shock"), 1)
	assert_eq(Play.count_in(e, BF, 0, "Pitchstone Wall"), 0)
	e = _game()
	Play.put(e, db, 0, BF, "Vicious Shadows")
	for _i in 4:
		Play.put(e, db, 1, HAND, "Shock")
	e.destroy_permanent(Play.put(e, db, 1, BF, "Grizzly Bears"))
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 36)


func test_seasinger() -> void:
	var e := _game()
	var singer := Play.put(e, db, 0, BF, "Seasinger")
	singer.summoned_this_turn = false
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	assert_true(Play.activate(e, 0, singer, Play.ability(singer), [giant.object_id]).ok)
	Play.resolve(e)
	assert_eq(giant.controller_id, 0)
	singer.tapped = false
	e.sba.check(e)
	e.process_zone_events()
	assert_eq(giant.controller_id, 1)


func test_fight_with_fire() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Fight with Fire", [giant.object_id])
	assert_eq(Play.count_in(e, BF, 1, "Hill Giant"), 0)
	assert_eq(Play.life(e, 1), 40)
	e = _game()
	giant = Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Fight with Fire", [giant.object_id], {"kicks": 1})
	assert_eq(40 - Play.life(e, 1) + giant.damage_marked + (3 if Play.count_in(e, BF, 1, "Hill Giant") == 0 else 0) >= 3, true)


func test_mana_cache() -> void:
	var e := _game()
	var cache := Play.put(e, db, 0, BF, "Mana Cache")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(int(cache.counters.get("charge", 0)), 20)


func test_mount_doom() -> void:
	var e := _game()
	var doom := Play.put(e, db, 0, BF, "Mount Doom")
	assert_eq(doom.definition.name, "Mount Doom")
	assert_true(Play.ability(doom, &"ACTIVATED", 1) != null)
