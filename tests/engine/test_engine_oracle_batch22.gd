@tool
extends McpTestSuite

## Twenty-second group of December 2026 wordings, played with real catalog cards: color-changing effects (layer 5, CR 613.1e),
## mana kept "as steps and phases end" until end of turn, party size (CR 700.8), "is dealt combat damage", "untap ~ during each
## other player's untap step", "destroy target creature and target land", "That creature can't block this turn", "exile target
## opponent's graveyard", "exile up to two target cards from graveyards", Darksteel Colossus's shuffle replacement (CR 614.1a) and
## Ghalta the Immovable's "toughness greater than its power" damage.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Cloudchaser Kestrel", "Sakura-Tribe Springcaller", "Shatterskull Minotaur", "Stonework Packbeast", "Wall of Essence",
	"Bender's Waterskin", "Spiteful Blow", "Mugging", "Release to Memory", "Rooftop Percher", "Darksteel Colossus",
	"Ghalta the Immovable", "Vampire Nighthawk", "Wall of Stone", "Lightning Bolt", "Grizzly Bears", "Hill Giant",
	"Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch22"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


func _line_read(card_name: String, fragment: String) -> bool:
	var def := db.definition_for(card_name)
	if def == null:
		return false
	for st in db.line_status(def):
		if str(st.line).contains(fragment):
			return bool(st.read)
	return false


## A line listed and not read (lines the engine enforces elsewhere aren't listed at all).
func _line_unread(card_name: String, fragment: String) -> bool:
	var def := db.definition_for(card_name)
	if def == null:
		return true
	for st in db.line_status(def):
		if str(st.line).contains(fragment) and not bool(st.read):
			return true
	return false


func test_lines_are_read() -> void:
	assert_true(_line_read("Cloudchaser Kestrel", "becomes white"), "Cloudchaser Kestrel")
	assert_true(_line_read("Sakura-Tribe Springcaller", "don't lose this mana"), "Sakura-Tribe Springcaller")
	assert_true(_line_read("Shatterskull Minotaur", "in your party"), "Shatterskull Minotaur")
	assert_true(_line_read("Wall of Essence", "dealt combat damage"), "Wall of Essence")
	assert_false(_line_unread("Bender's Waterskin", "other player's untap step"), "Bender's Waterskin")
	assert_true(_line_read("Spiteful Blow", "target creature and target land"), "Spiteful Blow")
	assert_true(_line_read("Mugging", "can't block this turn"), "Mugging")
	assert_true(_line_read("Release to Memory", "exiled this way"), "Release to Memory")
	assert_true(_line_read("Rooftop Percher", "from graveyards"), "Rooftop Percher")
	assert_false(_line_unread("Darksteel Colossus", "shuffle it into its owner's library"), "Darksteel Colossus")
	assert_true(_line_read("Ghalta the Immovable", "toughness greater than its power"), "Ghalta the Immovable")


func test_kestrel_turns_a_permanent_white_until_end_of_turn() -> void:
	var engine := _engine()
	var kestrel := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Cloudchaser Kestrel")
	var hawk := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Vampire Nighthawk")
	assert_false(Query._matches(hawk, kestrel, {"not_color": "B"}), "a black creature")
	Play.lands(engine, db, 0, "Plains", 1)
	var ab: Ability = null
	for a in (kestrel.definition as CardDefinition).abilities:
		if a is Ability and (a as Ability).is_activated():
			ab = a
	assert_true(Play.activate(engine, 0, kestrel, ab, [hawk.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Array(hawk.colors_now()), ["W"], "white now")
	assert_true(Query._matches(hawk, kestrel, {"not_color": "B"}), "no longer black: Doom Blade could target it")
	engine.layers.clear_until_eot(engine.state)
	assert_eq(Array(hawk.colors_now()), ["B"], "black again after the turn")


func test_springcaller_mana_stays_until_end_of_turn() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Sakura-Tribe Springcaller")
	engine.state.step = EngineEnums.Step.UNTAP
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	assert_eq((engine.state.players[0].mana as ManaPool).g, 1, "{G} added in the upkeep")
	engine.mana.on_step_end()
	assert_eq((engine.state.players[0].mana as ManaPool).g, 1, "still there after the step ends")
	(engine.state.players[0].mana as ManaPool).g = 0
	engine.mana.on_step_end()
	assert_eq((engine.state.players[0].mana as ManaPool).g, 0, "spent mana isn't given back")


func test_shatterskull_minotaur_costs_less_with_a_party() -> void:
	var engine := _engine()
	var mino := _put(engine, 0, EngineEnums.ZoneId.HAND, "Shatterskull Minotaur")
	assert_eq(engine.effective_cost(0, mino).generic, 4, "no party: {4}{R}{R}")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Stonework Packbeast")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Stonework Packbeast")
	assert_eq(engine.party_size(0), 2, "two creatures, each any party role: a party of two")
	assert_eq(engine.effective_cost(0, mino).generic, 2, "{2}{R}{R}")


func test_wall_of_essence_gains_on_combat_damage_only() -> void:
	var engine := _engine()
	var wall := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Wall of Essence")
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var life := Play.life(engine, 0)
	engine._combat_damage_to_object(giant, wall, 3)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), life + 3, "combat damage: gain that much")
	Play.lands(engine, db, 1, "Mountain", 1)
	engine.state.active_player_id = 1
	engine.priority.give(engine.state, 1)
	var bolt := _put(engine, 1, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(Play.cast(engine, 1, bolt, [wall.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), life + 3, "a Bolt isn't combat damage")


func test_benders_waterskin_untaps_on_other_turns() -> void:
	var engine := _engine()
	var skin := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Bender's Waterskin")
	skin.tapped = true
	engine.state.active_player_id = 1
	engine.turn._untap(engine.state)
	assert_false(skin.tapped, "untapped during the opponent's untap step")


func test_spiteful_blow_and_mugging() -> void:
	var engine := _engine()
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var land := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Forest")
	Play.lands(engine, db, 0, "Swamp", 6)
	var blow := _put(engine, 0, EngineEnums.ZoneId.HAND, "Spiteful Blow")
	assert_true(Play.cast(engine, 0, blow, [bears.object_id, land.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Grizzly Bears"), 1, "the creature is destroyed")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Forest"), 1, "and the land")
	var engine2 := _engine()
	var wall := _put(engine2, 1, EngineEnums.ZoneId.BATTLEFIELD, "Wall of Stone")
	Play.lands(engine2, db, 0, "Mountain", 1)
	var mug := _put(engine2, 0, EngineEnums.ZoneId.HAND, "Mugging")
	assert_true(Play.cast(engine2, 0, mug, [wall.object_id]).ok)
	Play.resolve(engine2)
	assert_eq(wall.damage_marked, 2, "2 damage")
	assert_true(engine2.has_keyword(wall, "Can't block"), "and it can't block this turn")


func test_release_to_memory_and_rooftop_percher_exile_graveyards() -> void:
	var engine := _engine()
	for i in 3:
		_put(engine, 1, EngineEnums.ZoneId.GRAVEYARD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Plains", 4)
	var rel := _put(engine, 0, EngineEnums.ZoneId.HAND, "Release to Memory")
	assert_true(Play.cast(engine, 0, rel, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Grizzly Bears"), 0, "the opponent's graveyard is exiled")
	assert_eq(Play.tokens(engine, 0), 3, "a Spirit for each creature card exiled")
	var engine2 := _engine()
	_put(engine2, 1, EngineEnums.ZoneId.GRAVEYARD, "Grizzly Bears")
	_put(engine2, 0, EngineEnums.ZoneId.GRAVEYARD, "Hill Giant")
	var perch := _put(engine2, 0, EngineEnums.ZoneId.HAND, "Rooftop Percher")
	engine2.state.zones.move(perch.object_id, EngineEnums.ZoneId.BATTLEFIELD, 0)
	Play.resolve(engine2)
	var left := Play.count_in(engine2, EngineEnums.ZoneId.GRAVEYARD, 1, "Grizzly Bears") + Play.count_in(engine2, EngineEnums.ZoneId.GRAVEYARD, 0, "Hill Giant")
	assert_true(left < 2, "cards exiled from graveyards")


func test_darksteel_colossus_shuffles_back_into_the_library() -> void:
	var engine := _engine()
	var colossus := _put(engine, 0, EngineEnums.ZoneId.HAND, "Darksteel Colossus")
	var lib_before: int = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, 0).object_ids.size()
	engine.discard_card(0, colossus.object_id)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Darksteel Colossus"), 0, "never reaches the graveyard")
	assert_eq(engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, 0).object_ids.size(), lib_before + 1, "shuffled into the library")


func test_ghalta_hits_by_toughness_only_when_toughness_is_greater() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Ghalta the Immovable")
	var wall := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Wall of Stone")
	var giant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	assert_eq(engine._combat_amount(wall), 8, "0/8: deals 8")
	assert_eq(engine._combat_amount(giant), 3, "3/3: its power")
	assert_true(engine.legal_attacker_ids(0).has(wall.object_id), "and the Wall can attack")
