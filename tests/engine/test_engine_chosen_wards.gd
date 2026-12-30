@tool
extends McpTestSuite
## What a permanent chooses as it enters (ChosenWords / ChooseEffects), and what a player has or can't have happen (PlayerWards).

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Frontier Siege", "Outpost Siege", "Dauntless Bodyguard", "Lavabrink Venturer", "Haktos the Unscarred", "Traveler's Cloak",
	"Archon of Valor's Reach", "Creative Outburst", "Whiteout", "Reflector Mage", "Ivory Mask", "The One Ring", "Platinum Emperion", "Solemnity",
	"Seht's Tiger", "Runed Halo"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Swamp", "Snow-Covered Forest", "Shock", "Lightning Bolt", "Murder",
	"Serra Angel", "Air Elemental", "Divination", "Tyrannical Pitlord", "Holy Strength", "Angel's Grace", "Healing Salve", "Dark Ritual", "Elvish Mystic",
	"Attune with Aether", "Reprieve", "Vampire Nighthawk", "Night's Whisper", "Goblin Piker", "Gift of Paradise", "Blightning"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_chosen_wards"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


func _count(e, pid: int, card_name: String) -> int:
	return Play.count_in(e, BF, pid, card_name)


func _cast(e, pid: int, card_name: String, targets: Array = [], extra: Dictionary = {}) -> bool:
	var need := int((db.definition_for(card_name) as CardDefinition).cmc)
	for l in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
		Play.lands(e, db, pid, l, need)
	var before: int = e.state.stack.size()
	Play.cast(e, pid, Play.put(e, db, pid, HAND, card_name), targets, extra)
	return e.state.stack.size() > before


func test_siege_asks_and_only_that_word_works() -> void:
	for word in ["Khans", "Dragons"]:
		var e = Play.new_game(db)
		e.interactive_seats = [0]
		var asked: Array = []
		assert_true(_cast(e, 0, "Frontier Siege"))
		Play.resolve(e, func(d):
			asked.append(Array(d.candidates))
			return word)
		assert_eq(asked.size(), 1)
		assert_eq(asked[0], ["Khans", "Dragons"])
		var siege = Play.on_battlefield(e, 0, "Frontier Siege")
		assert_eq(siege.marks.get("chosen_word"), word)
		e.interactive_seats = []
		var pool: int = e.state.players[0].mana.total()
		Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
		Play.resolve(e)
		assert_eq(e.state.players[0].mana.total() - pool >= 2, word == "Khans", word)
		var theirs = Play.put(e, db, 1, BF, "Grizzly Bears")
		Play.put(e, db, 0, BF, "Air Elemental")
		Play.resolve(e)
		assert_eq(_count(e, 1, "Grizzly Bears"), 0 if word == "Dragons" else 1, "%s: %d" % [word, theirs.object_id])


func test_the_bot_picks_a_word() -> void:
	var e = Play.new_game(db)
	assert_true(_cast(e, 0, "Outpost Siege"))
	Play.resolve(e)
	assert_true(str(Play.on_battlefield(e, 0, "Outpost Siege").marks.get("chosen_word")) in ["Khans", "Dragons"])


func test_bodyguard_protects_the_one_it_chose() -> void:
	var e = Play.new_game(db)
	var bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant = Play.put(e, db, 0, BF, "Hill Giant")
	e.interactive_seats = [0]
	assert_true(_cast(e, 0, "Dauntless Bodyguard"))
	Play.resolve(e, func(_d): return bear.object_id)
	e.interactive_seats = []
	var guard = Play.on_battlefield(e, 0, "Dauntless Bodyguard")
	assert_eq(int(guard.marks.get("chosen_object", 0)), bear.object_id)
	assert_true(Play.activate(e, 0, guard, Play.ability(guard)).ok)
	Play.resolve(e)
	assert_eq(_count(e, 0, "Dauntless Bodyguard"), 0)
	assert_true(e.has_keyword(bear, "Indestructible"))
	assert_true(not e.has_keyword(giant, "Indestructible"))


func test_pitlord_lifts_the_chosen_creature() -> void:
	var e = Play.new_game(db)
	var bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_true(_cast(e, 0, "Tyrannical Pitlord"))
	Play.resolve(e)
	assert_eq(e.power_of(bear), 5)
	assert_true(e.has_keyword(bear, "Flying"))


func test_protection_from_odd_or_even() -> void:
	var e = Play.new_game(db)
	e.interactive_seats = [0]
	assert_true(_cast(e, 0, "Lavabrink Venturer"))
	Play.resolve(e, func(_d): return "odd")
	e.interactive_seats = []
	var man = Play.on_battlefield(e, 0, "Lavabrink Venturer")
	assert_true(e.protected_from(man, Play.put(e, db, 1, HAND, "Shock")), "1 is odd")
	assert_true(not e.protected_from(man, Play.put(e, db, 1, HAND, "Night's Whisper")), "2 is even")


func test_haktos_number_at_random() -> void:
	var e = Play.new_game(db)
	assert_true(_cast(e, 0, "Haktos the Unscarred"))
	Play.resolve(e)
	var man = Play.on_battlefield(e, 0, "Haktos the Unscarred")
	var n := int(man.marks.get("chosen_number", -1))
	assert_true(n in [2, 3, 4])
	assert_true(e.protected_from(man, Play.put(e, db, 1, HAND, "Shock")))
	man.marks["chosen_number"] = 1
	assert_true(not e.protected_from(man, Play.put(e, db, 1, HAND, "Shock")))


func test_cloak_gives_landwalk() -> void:
	for land in ["Island", "Swamp"]:
		var e = Play.new_game(db)
		var giant = Play.put(e, db, 0, BF, "Hill Giant")
		var wall = Play.put(e, db, 1, BF, "Grizzly Bears")
		Play.lands(e, db, 1, "Island", 1)
		e.interactive_seats = [0]
		assert_true(_cast(e, 0, "Traveler's Cloak", [giant.object_id]))
		Play.resolve(e, func(_d): return land)
		e.interactive_seats = []
		assert_eq(Play.combat(e, [giant], {giant: wall}) != "", land == "Island", land)


func test_archon_stops_a_card_type() -> void:
	var e = Play.new_game(db)
	e.interactive_seats = [0]
	assert_true(_cast(e, 0, "Archon of Valor's Reach"))
	Play.resolve(e, func(_d): return "instant")
	e.interactive_seats = []
	assert_true(not _cast(e, 0, "Shock", [FACE]))
	assert_true(_cast(e, 0, "Divination"))


func test_a_spell_with_an_ability_in_hand() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 2)
	var card = Play.put(e, db, 0, HAND, "Creative Outburst")
	assert_true(Play.activate(e, 0, card, Play.ability(card)).ok)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1, "a Treasure")
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Creative Outburst"), 1)


func test_a_spell_with_an_ability_in_the_graveyard() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Snow-Covered Forest", 1)
	var card = Play.put(e, db, 0, GRAVEYARD, "Whiteout")
	assert_true(Play.activate(e, 0, card, Play.ability(card)).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Whiteout"), 1)
	assert_eq(_count(e, 0, "Snow-Covered Forest"), 0)


func test_reflector_mage_keeps_it_in_hand() -> void:
	var e = Play.new_game(db)
	var bear = Play.put(e, db, 1, BF, "Grizzly Bears")
	assert_true(bear != null)
	assert_true(_cast(e, 0, "Reflector Mage"))
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 1, "Grizzly Bears"), 1)
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(not _cast(e, 1, "Grizzly Bears"))
	e = Play.new_game(db)
	Play.put(e, db, 1, BF, "Grizzly Bears")
	assert_true(_cast(e, 0, "Reflector Mage"))
	Play.resolve(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(_cast(e, 1, "Hill Giant"), "another name is fine")


func test_shroud_for_a_player() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 1, BF, "Ivory Mask")
	assert_true(not _cast(e, 0, "Shock", [FACE]))
	e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Ivory Mask")
	assert_true(not _cast(e, 0, "Shock", [ME]), "not even your own")
	e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Ivory Mask")
	assert_true(_cast(e, 0, "Shock", [FACE]))


func test_the_one_ring_for_a_turn_cycle() -> void:
	var e = Play.new_game(db)
	assert_true(_cast(e, 0, "The One Ring"))
	Play.resolve(e)
	var giant = Play.put(e, db, 1, BF, "Hill Giant")
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(Play.combat(e, [giant]), "")
	assert_eq(Play.life(e, 0), 40, "its damage is prevented")
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(e.state.active_player_id, 0)
	assert_eq(RulesEngine.PlayerWards.has(e, 0, "protection from everything"), false, "your turn: over")
	e = Play.new_game(db)
	Play.put(e, db, 0, BF, "The One Ring")
	Play.resolve(e)
	assert_true(not RulesEngine.PlayerWards.has(e, 0, "protection from everything"), "only if you cast it")


func test_life_total_cant_change() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 1, BF, "Platinum Emperion")
	assert_true(_cast(e, 0, "Lightning Bolt", [FACE]))
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 40)
	e.gain_life(1, 5)
	assert_eq(Play.life(e, 1), 40)
	e.pay_life(1, 2)
	assert_eq(Play.life(e, 1), 40)
	assert_true(not e.state.players[1].can_pay(1), "nor can life be paid")


func test_solemnity_stops_counters() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Solemnity")
	var bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	e.add_counters(bear, "+1/+1", 2, 0)
	assert_eq(int(bear.counters.get("+1/+1", 0)), 0)
	e.state.players[0].poison += 1
	assert_eq(e.state.players[0].poison, 0)


func test_angels_grace_this_turn() -> void:
	var e = Play.new_game(db)
	e.state.players[0].life = 3
	assert_true(_cast(e, 0, "Angel's Grace"))
	Play.resolve(e)

	assert_true(_cast(e, 0, "Lightning Bolt", [ME]))
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 1, "down to 1")
	assert_true(not e.state.players[0].lost)


func test_protection_from_a_chosen_color() -> void:
	var e = Play.new_game(db)
	e.interactive_seats = [0]
	assert_true(_cast(e, 0, "Seht's Tiger"))
	Play.resolve(e, func(_d): return "R")
	e.interactive_seats = []
	assert_true(not _cast(e, 0, "Shock", [ME]))


func test_runed_halo_against_a_name() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Runed Halo")
	Play.resolve(e)
	Play.on_battlefield(e, 0, "Runed Halo").chosen_name = "Lightning Bolt"
	assert_true(not _cast(e, 0, "Lightning Bolt", [ME]))
	e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Runed Halo")
	Play.resolve(e)
	Play.on_battlefield(e, 0, "Runed Halo").chosen_name = "Lightning Bolt"
	assert_true(_cast(e, 0, "Shock", [ME]))
