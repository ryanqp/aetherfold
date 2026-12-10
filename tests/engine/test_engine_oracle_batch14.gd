@tool
extends McpTestSuite

## Fourteenth group of December 2026 wordings, played with real catalog cards: "Exile ~. Return it to the battlefield ... at the
## beginning of the next end step." on a permanent's own ability (it used to stay put), "return it to its owner's hand at the
## beginning of the next end step" for a creature that died, tokens with prowess (CR 702.108), "Target player shuffles their
## graveyard into their library", the Myojin's divinity counter and "It gains haste" after a return on a self-trigger.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Stenn, Paranoid Partisan", "Rienne, Angel of Rebirth", "Stormchaser's Talent", "Clear the Mind",
	"Myojin of Night's Reach", "Greasefang, Okiba Boss", "Lightning Bolt", "Grizzly Bears", "Boros Guildmage", "Eye Spy", "Mishra's Bauble", "Scrounging Skyray", "Faithless Looting", "Magmakin Artillerist", "Sun Droplet", "Belltower Sphinx", "Crucible of Worlds", "Order of Whiteclay", "Kinetic Augur", "Inkling Mascot", "Kaslem's Stonetree // Kaslem's Strider", "Genesis Ultimatum", "Prowling Geistcatcher", "Snapcaster Mage", "Plains", "Island",
	"Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch14"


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


func _to_end_step(engine: RulesEngine) -> void:
	engine.state.step = EngineEnums.Step.POSTCOMBAT_MAIN
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)


func test_lines_are_read() -> void:
	assert_true(_line_read("Stenn, Paranoid Partisan", "Return it to the battlefield"), "Stenn")
	assert_true(_line_read("Rienne, Angel of Rebirth", "return it to its owner's hand"), "Rienne")
	assert_true(_line_read("Stormchaser's Talent", "Otter creature token with prowess"), "Otter token with prowess")
	assert_true(_line_read("Clear the Mind", "shuffles their graveyard"), "Clear the Mind")
	assert_true(_line_read("Myojin of Night's Reach", "if you cast it from your hand"), "Myojin enters")
	assert_true(_line_read("Myojin of Night's Reach", "as long as it has a divinity counter"), "Myojin indestructible")
	assert_true(_line_read("Greasefang, Okiba Boss", "It gains haste"), "Greasefang")


func test_stenn_blinks_itself() -> void:
	var engine := _engine()
	var stenn := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Stenn, Paranoid Partisan")
	Play.lands(engine, db, 0, "Plains", 2)
	Play.lands(engine, db, 0, "Island", 1)
	var ab: Ability = null
	for a in (stenn.definition as CardDefinition).abilities:
		if (a as Ability).kind == &"ACTIVATED" and str((a as Ability).text).contains("Exile"):
			ab = a
	assert_true(ab != null, "the exile ability")
	if ab == null:
		return
	assert_true(Play.activate(engine, 0, stenn, ab).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 0, "Stenn, Paranoid Partisan"), 1, "exiled now")
	_to_end_step(engine)
	assert_true(Play.on_battlefield(engine, 0, "Stenn, Paranoid Partisan") != null, "back at the beginning of the end step")


func test_rienne_returns_a_multicolored_creature() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Rienne, Angel of Rebirth")
	var mage := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Boros Guildmage")
	engine.destroy_permanent(mage)
	engine.sba.check(engine)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Boros Guildmage"), 1, "in the graveyard until the end step")
	_to_end_step(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Boros Guildmage"), 1, "then back to its owner's hand")


func test_otter_tokens_have_prowess() -> void:
	var engine := _engine()
	var talent := _put(engine, 0, EngineEnums.ZoneId.HAND, "Stormchaser's Talent")
	engine.state.zones.move(talent.object_id, EngineEnums.ZoneId.BATTLEFIELD, 0)
	Play.resolve(engine)
	var otter: GameObject = null
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.is_token:
			otter = o
	assert_true(otter != null, "an Otter token")
	if otter == null:
		return
	Play.lands(engine, db, 0, "Mountain", 1)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(Play.cast(engine, 0, bolt, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_eq(engine.power_of(otter), 2, "prowess: +1/+1 for the noncreature spell")


func test_clear_the_mind() -> void:
	var engine := _engine()
	_put(engine, 1, EngineEnums.ZoneId.GRAVEYARD, "Grizzly Bears")
	_put(engine, 1, EngineEnums.ZoneId.GRAVEYARD, "Lightning Bolt")
	var lib := engine.library_size(1)
	Play.lands(engine, db, 0, "Island", 3)
	var ctm := _put(engine, 0, EngineEnums.ZoneId.HAND, "Clear the Mind")
	assert_true(Play.cast(engine, 0, ctm, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_eq(engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, 1).size(), 0, "their graveyard is empty")
	assert_eq(engine.library_size(1), lib + 2, "shuffled into their library")


func test_myojin_counter_only_from_the_hand() -> void:
	var engine := _engine()
	var myo := _put(engine, 0, EngineEnums.ZoneId.HAND, "Myojin of Night's Reach")
	Play.lands(engine, db, 0, "Swamp", 8)
	assert_true(Play.cast(engine, 0, myo).ok)
	Play.resolve(engine)
	var on_bf := Play.on_battlefield(engine, 0, "Myojin of Night's Reach")
	assert_true(on_bf != null, "on the battlefield")
	if on_bf == null:
		return
	assert_eq(int(on_bf.counters.get("divinity", 0)), 1, "a divinity counter: it was cast from the hand")
	assert_true(engine.has_keyword(on_bf, "Indestructible"), "indestructible while it has one")
	on_bf.counters.erase("divinity")
	assert_false(engine.has_keyword(on_bf, "Indestructible"), "not without it")


func test_eye_spy_mills_the_top_card() -> void:
	assert_true(_line_read("Eye Spy", "You may put that card into their graveyard"), "Eye Spy")
	assert_true(_line_read("Mishra's Bauble", "Look at the top card of target player's library"), "Mishra's Bauble")
	var engine := _engine()
	Play.lands(engine, db, 0, "Island", 1)
	var spy := _put(engine, 0, EngineEnums.ZoneId.HAND, "Eye Spy")
	var gy: int = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, 1).size()
	assert_true(Play.cast(engine, 0, spy, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_eq(engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, 1).size(), gy + 1, "the opponent's top card went to their graveyard")
	var seen_privately := false
	for e in engine.state.log.events:
		if e.payload.has("private_to") and str(e.payload.get("text", "")).begins_with("Top card of"):
			seen_privately = int(e.payload["private_to"]) == 0
	assert_true(seen_privately, "only the caster was shown the card")

func test_discarding_two_cards_is_one_trigger_for_two() -> void:
	assert_true(_line_read("Scrounging Skyray", "discard one or more cards"), "Skyray")
	assert_true(_line_read("Magmakin Artillerist", "deals that much damage"), "Magmakin Artillerist")
	var engine := _engine()
	var sky := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Scrounging Skyray")
	_put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	_put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	Play.lands(engine, db, 0, "Mountain", 1)
	var fl := _put(engine, 0, EngineEnums.ZoneId.HAND, "Faithless Looting")
	assert_true(Play.cast(engine, 0, fl).ok)
	Play.resolve(engine)
	assert_eq(int(sky.counters.get("+1/+1", 0)), 2, "two cards discarded together: two counters from one trigger")

func test_damage_triggers_with_that_many() -> void:
	assert_true(_line_read("Sun Droplet", "you're dealt damage"), "Sun Droplet")
	assert_true(_line_read("Belltower Sphinx", "that source's controller mills"), "Belltower Sphinx")
	var engine := _engine()
	var drop := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Sun Droplet")
	var sphinx := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Belltower Sphinx")
	Play.lands(engine, db, 0, "Mountain", 2)
	var b1 := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(Play.cast(engine, 0, b1, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_eq(int(drop.counters.get("charge", 0)), 3, "3 damage to its controller: three charge counters")
	var lib := engine.library_size(0)
	var b2 := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(Play.cast(engine, 0, b2, [sphinx.object_id]).ok)
	Play.resolve(engine)
	assert_eq(engine.library_size(0), lib - 3, "the Bolt's controller milled three")

func test_crucible_plays_a_land_from_the_graveyard() -> void:
	assert_true(_line_read("Crucible of Worlds", "from your graveyard"), "Crucible of Worlds")
	var engine := _engine()
	var forest := _put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Forest")
	assert_false(engine.can_play_from_graveyard(0, forest), "not without the permission")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Crucible of Worlds")
	assert_true(engine.can_play_from_graveyard(0, forest), "with Crucible of Worlds")
	var a := GameAction.new()
	a.kind = GameAction.Kind.PLAY_LAND
	a.player_id = 0
	a.object_id = forest.object_id
	assert_true(engine.submit(a).ok, "played from the graveyard")
	assert_true(Play.on_battlefield(engine, 0, "Forest") != null)

func test_more_lines_are_read() -> void:
	assert_true(_line_read("Order of Whiteclay", "{Q}"), "the untap symbol cost")
	assert_true(_line_read("Kinetic Augur", "discard up to two cards"), "Kinetic Augur")
	assert_true(_line_read("Inkling Mascot", "that targets a creature"), "Inkling Mascot")
	assert_true(_line_read("Kaslem's Stonetree // Kaslem's Strider", "on the bottom in a random order"), "Kaslem's Stonetree")
	assert_true(_line_read("Genesis Ultimatum", "the rest into your hand"), "Genesis Ultimatum")
	assert_true(_line_read("Prowling Geistcatcher", "exile it"), "Prowling Geistcatcher")


func test_geistcatcher_exiles_the_sacrificed_card() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Prowling Geistcatcher")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	bears.marks["sacrificed"] = true
	engine.state.zones.move(bears.object_id, EngineEnums.ZoneId.GRAVEYARD, 0)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 0, "Grizzly Bears"), 1, "the sacrificed card was exiled")

func test_snapcaster_gives_flashback() -> void:
	assert_true(_line_read("Snapcaster Mage", "gains flashback until end of turn"), "Snapcaster Mage")
	var engine := _engine()
	var bolt := _put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Lightning Bolt")
	var snap := _put(engine, 0, EngineEnums.ZoneId.HAND, "Snapcaster Mage")
	engine.state.zones.move(snap.object_id, EngineEnums.ZoneId.BATTLEFIELD, 0)
	Play.resolve(engine)
	var gy_bolt: GameObject = null
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, 0).object_ids:
		if (engine.state.objects[oid] as GameObject).definition == bolt.definition:
			gy_bolt = engine.state.objects[oid]
	assert_true(gy_bolt != null)
	if gy_bolt == null:
		return
	Play.lands(engine, db, 0, "Mountain", 1)
	var life := Play.life(engine, 1)
	assert_eq(int(gy_bolt.marks.get("flashback_turn", -1)), engine.state.turn_number, "given flashback this turn")
	var fr := Play.cast(engine, 0, gy_bolt, [TargetingManager.encode_player(1)], {"mode": "flashback"})
	assert_true(fr.ok, "cast with flashback for its mana cost: %s" % fr.error)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 3)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 0, "Lightning Bolt"), 1, "exiled afterwards")