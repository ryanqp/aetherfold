@tool
extends McpTestSuite

## Twelfth group of December 2026 wordings, played with real catalog cards: losing a keyword until end of turn (layer 6,
## CR 613.7), phasing out (CR 702.26), "It doesn't untap during its controller's next untap step", "can't be regenerated this
## turn", "whenever one or more Vampires you control attack", "whenever a creature deals combat damage to you", "your life total
## becomes 7" and "~ loses defender until end of turn".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Canopy Claws", "Serra Angel", "Blink Dog", "Slip Out the Back", "Frost Titan", "Gravebind", "Glass-Cast Heart",
	"Vampire Nighthawk", "Strixhaven Stadium", "Elderscale Wurm", "Torpid Moloch", "Grizzly Bears", "Plains", "Island", "Swamp",
	"Mountain", "Forest", "Courser of Kruphix", "Elven Chorus", "Divination", "Divine Offering", "Martyred Rusalka", "Threaten",
	"Assassin's Strike", "Nefarox, Overlord of Grixis", "Stabbing Pain", "Ohran Viper", "Wall of Junk", "Price of Knowledge", "Mind Stone",
	"Swarm Intelligence", "Lightning Bolt"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch12"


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


## A line the reader lists and couldn't read (lines enforced elsewhere aren't listed at all).
func _line_unread(card_name: String, fragment: String) -> bool:
	var def := db.definition_for(card_name)
	if def == null:
		return true
	for st in db.line_status(def):
		if str(st.line).contains(fragment) and not bool(st.read):
			return true
	return false


func test_lines_are_read() -> void:
	assert_true(_line_read("Canopy Claws", "loses flying"), "Canopy Claws")
	assert_true(_line_read("Blink Dog", "phases out"), "Blink Dog")
	assert_true(_line_read("Slip Out the Back", "phases out"), "Slip Out the Back")
	assert_true(_line_read("Frost Titan", "doesn't untap"), "Frost Titan")
	assert_true(_line_read("Gravebind", "can't be regenerated this turn"), "Gravebind")
	assert_true(_line_read("Glass-Cast Heart", "Vampires you control attack"), "Glass-Cast Heart")
	assert_true(_line_read("Strixhaven Stadium", "deals combat damage to you"), "Strixhaven Stadium")
	assert_true(_line_read("Elderscale Wurm", "your life total becomes 7"), "Elderscale Wurm")
	assert_true(_line_read("Torpid Moloch", "loses defender"), "Torpid Moloch")


func test_canopy_claws_takes_flying_away() -> void:
	var engine := _engine()
	var angel := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Serra Angel")
	assert_true(engine.has_keyword(angel, "Flying"))
	Play.lands(engine, db, 0, "Forest", 1)
	var cc := _put(engine, 0, EngineEnums.ZoneId.HAND, "Canopy Claws")
	assert_true(Play.cast(engine, 0, cc, [angel.object_id]).ok)
	Play.resolve(engine)
	assert_false(engine.has_keyword(angel, "Flying"), "no flying until end of turn")
	assert_true(engine.has_keyword(angel, "Vigilance"), "its other keywords stay")


func test_slip_out_the_back_phases_out() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Island", 1)
	var so := _put(engine, 0, EngineEnums.ZoneId.HAND, "Slip Out the Back")
	assert_true(Play.cast(engine, 0, so, [bears.object_id]).ok)
	Play.resolve(engine)
	assert_eq(int(bears.counters.get("+1/+1", 0)), 1, "a +1/+1 counter")
	assert_true(bears.phased_out, "phased out")
	assert_false(engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids.has(bears.object_id), "treated as though it doesn't exist")


func test_frost_titan_freezes_its_target() -> void:
	var engine := _engine()
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var titan := _put(engine, 0, EngineEnums.ZoneId.HAND, "Frost Titan")
	engine.state.zones.move(titan.object_id, EngineEnums.ZoneId.BATTLEFIELD, 0)
	Play.resolve(engine)
	assert_true(bears.tapped, "tapped")
	assert_true(bool(bears.marks.get("frozen", false)), "and it won't untap during its controller's next untap step")


func test_vampires_attacking_make_blood() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Glass-Cast Heart")
	var hawk := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Vampire Nighthawk")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var tokens := Play.tokens(engine, 0)
	_attack(engine, [bears.object_id])
	assert_eq(Play.tokens(engine, 0), tokens, "no Vampire attacked: no Blood")
	var engine2 := _engine()
	_put(engine2, 0, EngineEnums.ZoneId.BATTLEFIELD, "Glass-Cast Heart")
	var hawk2 := _put(engine2, 0, EngineEnums.ZoneId.BATTLEFIELD, "Vampire Nighthawk")
	_attack(engine2, [hawk2.object_id])
	assert_eq(Play.tokens(engine2, 0), 1, "a Vampire attacked: a Blood token")
	assert_true(hawk != null)


func _attack(engine: RulesEngine, ids: Array) -> void:
	for oid in ids:
		(engine.state.objects[oid] as GameObject).summoned_this_turn = false
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_ATTACKERS
	engine.state.awaiting = {"player_id": 0}
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_ATTACKERS
	a.player_id = 0
	a.extra = {attackers = ids}
	assert_true(engine.submit(a).ok, "attack declared")
	Play.resolve(engine)


func test_elderscale_wurm_sets_life() -> void:
	var engine := _engine()
	engine.state.players[0].life = 3
	var wurm := _put(engine, 0, EngineEnums.ZoneId.HAND, "Elderscale Wurm")
	engine.state.zones.move(wurm.object_id, EngineEnums.ZoneId.BATTLEFIELD, 0)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), 7, "your life total becomes 7")


func test_play_from_top_lines_are_read() -> void:
	assert_true(_line_read("Courser of Kruphix", "from the top of your library"), "Courser")
	assert_true(_line_read("Elven Chorus", "from the top of your library"), "Elven Chorus")


func test_courser_plays_the_top_land() -> void:
	var engine := Play.new_game(db, "Forest")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Courser of Kruphix")
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, 0)
	var top: GameObject = engine.state.objects[lib.object_ids[0]]
	var second: GameObject = engine.state.objects[lib.object_ids[1]]
	assert_true(engine.can_play_from_top(0, top), "the top land may be played")
	assert_false(engine.can_play_from_top(0, second), "only the top card")
	var a := GameAction.new()
	a.kind = GameAction.Kind.PLAY_LAND
	a.player_id = 0
	a.object_id = top.object_id
	assert_true(engine.submit(a).ok, "played from the library")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.BATTLEFIELD, 0, "Forest"), 1, "the Forest is on the battlefield")


func test_elven_chorus_casts_only_creatures() -> void:
	var engine := Play.new_game(db, "Grizzly Bears")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Elven Chorus")
	Play.lands(engine, db, 0, "Forest", 2)
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, 0)
	var top: GameObject = engine.state.objects[lib.object_ids[0]]
	assert_true(Play.cast(engine, 0, top).ok, "a creature spell cast from the top of the library")
	Play.resolve(engine)
	assert_true(Play.on_battlefield(engine, 0, "Grizzly Bears") != null, "the Bears resolved")
	var engine2 := Play.new_game(db, "Divination")
	_put(engine2, 0, EngineEnums.ZoneId.BATTLEFIELD, "Elven Chorus")
	var lib2: Zone = engine2.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, 0)
	assert_false(engine2.can_play_from_top(0, engine2.state.objects[lib2.object_ids[0]]), "not a sorcery")

func test_more_lines_are_read() -> void:
	assert_true(_line_read("Divine Offering", "equal to its mana value"), "Divine Offering")
	assert_true(_line_read("Martyred Rusalka", "can't attack this turn"), "Martyred Rusalka")
	assert_true(_line_read("Threaten", "gain control of it until end of turn"), "Threaten")
	assert_true(_line_read("Assassin's Strike", "Its controller discards"), "Assassin's Strike")
	assert_true(_line_read("Nefarox, Overlord of Grixis", "defending player sacrifices"), "Nefarox")
	assert_true(_line_read("Stabbing Pain", "Tap that creature"), "Stabbing Pain")
	assert_true(_line_read("Ohran Viper", "destroy that creature at end of combat"), "Ohran Viper")
	assert_true(_line_read("Wall of Junk", "at end of combat"), "Wall of Junk")
	assert_false(_line_unread("Price of Knowledge", "no maximum hand size"), "Price of Knowledge: handled by RulesEngine.max_hand_size")


func test_divine_offering_gains_the_mana_value() -> void:
	var engine := _engine()
	var stone := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Mind Stone")
	Play.lands(engine, db, 0, "Plains", 2)
	var d := _put(engine, 0, EngineEnums.ZoneId.HAND, "Divine Offering")
	var life := Play.life(engine, 0)
	assert_true(Play.cast(engine, 0, d, [stone.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Mind Stone"), 1, "destroyed")
	assert_eq(Play.life(engine, 0), life + 2, "gained its mana value after it was gone")


func test_assassins_strike_makes_its_controller_discard() -> void:
	var engine := _engine()
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_put(engine, 1, EngineEnums.ZoneId.HAND, "Divination")
	Play.lands(engine, db, 0, "Swamp", 6)
	var a := _put(engine, 0, EngineEnums.ZoneId.HAND, "Assassin's Strike")
	var their_hand := Play.hand(engine, 1)
	assert_true(Play.cast(engine, 0, a, [bears.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 1), their_hand - 1, "the creature's controller discarded")


func test_threaten_takes_the_creature_for_the_turn() -> void:
	var engine := _engine()
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	bears.tapped = true
	Play.lands(engine, db, 0, "Mountain", 3)
	var th := _put(engine, 0, EngineEnums.ZoneId.HAND, "Threaten")
	assert_true(Play.cast(engine, 0, th, [bears.object_id]).ok)
	Play.resolve(engine)
	assert_eq(bears.controller_id, 0, "yours until end of turn")
	assert_false(bears.tapped, "untapped")
	assert_true(engine.has_keyword(bears, "Haste"), "with haste")


func test_price_of_knowledge_lifts_every_hand_limit() -> void:
	var engine := _engine()
	assert_eq(engine.max_hand_size(1), 7)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Price of Knowledge")
	assert_true(engine.max_hand_size(1) > 100, "the opponent has no maximum hand size either")

func test_swarm_intelligence_copies_the_spell() -> void:
	assert_true(_line_read("Swarm Intelligence", "copy that spell"), "Swarm Intelligence")
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Swarm Intelligence")
	Play.lands(engine, db, 0, "Mountain", 1)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	var life := Play.life(engine, 1)
	assert_true(Play.cast(engine, 0, bolt, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 6, "the Bolt and its copy")