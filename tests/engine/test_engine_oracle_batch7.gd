@tool
extends McpTestSuite

## Seventh group of December 2026 wordings, played with real catalog cards: plural "~ enter" (two-character cards), "They can't be
## regenerated" (CR 701.19c), "shuffle it into its owner's library", "Add three mana of any one color", "Whenever you commit a
## crime" (CR 700.13), "Those creatures don't untap during their controller's next untap step" and "+N/+N and can't be blocked".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["David and Carol Marcus, Creators", "Wrath of God", "Dread", "Gilded Lotus", "Hardbristle Bandit", "Snow Day",
	"Nimrodel Watcher", "Rathi Assassin", "Hired Claw", "Lightning Bolt", "Grizzly Bears", "Hill Giant", "Plains", "Island", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch7"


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


func test_lines_are_read() -> void:
	assert_false(OracleIr.new()._header("~ enter").is_empty(), "plural \"~ enter\" reads as \"~ enters\"")
	assert_true(_line_read("Wrath of God", "can't be regenerated"), "Wrath of God")
	assert_true(_line_read("Dread", "shuffle it into its owner's library"), "Dread")
	assert_true(_line_read("Gilded Lotus", "three mana of any one color"), "Gilded Lotus")
	assert_true(_line_read("Hardbristle Bandit", "commit a crime"), "Hardbristle Bandit")
	assert_true(_line_read("Snow Day", "don't untap"), "Snow Day")
	assert_true(_line_read("Nimrodel Watcher", "can't be blocked this turn"), "Nimrodel Watcher")


func test_wrath_ignores_regeneration() -> void:
	var engine := _engine()
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	bears.regen_shields = 1
	Play.lands(engine, db, 0, "Plains", 4)
	var wrath := _put(engine, 0, EngineEnums.ZoneId.HAND, "Wrath of God")
	assert_true(Play.cast(engine, 0, wrath).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Grizzly Bears"), 1, "a regeneration shield doesn't save it")


func test_three_mana_of_one_color() -> void:
	var engine := _engine()
	var lotus := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Gilded Lotus")
	var ab: Ability = null
	for a in (lotus.definition as CardDefinition).abilities:
		if (a as Ability).is_mana():
			ab = a
	assert_true(ab != null, "a mana ability")
	if ab == null:
		return
	var act := GameAction.new()
	act.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	act.player_id = 0
	act.object_id = lotus.object_id
	act.ability_id = ab.ability_id
	assert_true(engine.submit(act).ok)
	var pool: ManaPool = engine.mana.pool(0)
	var best := maxi(maxi(maxi(pool.w, pool.u), maxi(pool.b, pool.r)), pool.g)
	assert_eq(best, 3, "three of one color (w%d u%d b%d r%d g%d)" % [pool.w, pool.u, pool.b, pool.r, pool.g])


func test_committing_a_crime_untaps_the_bandit() -> void:
	var engine := _engine()
	var bandit := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hardbristle Bandit")
	bandit.tapped = true
	Play.lands(engine, db, 0, "Mountain", 1)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(Play.cast(engine, 0, bolt, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_false(bandit.tapped, "targeting an opponent is a crime: the Bandit untapped")


func test_targeting_your_own_creature_is_no_crime() -> void:
	var engine := _engine()
	var bandit := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hardbristle Bandit")
	bandit.tapped = true
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Mountain", 1)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(Play.cast(engine, 0, bolt, [bears.object_id]).ok)
	Play.resolve(engine)
	assert_true(bandit.tapped, "no crime")


func test_tapped_creatures_stay_tapped() -> void:
	var engine := _engine()
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Island", 6)  ## Snow Day costs {4}{U}{U}
	var snow := _put(engine, 0, EngineEnums.ZoneId.HAND, "Snow Day")
	assert_true(Play.cast(engine, 0, snow, [bears.object_id, giant.object_id]).ok)
	Play.resolve(engine)
	assert_true(bears.tapped and giant.tapped, "both tapped")
	engine.state.active_player_id = 1
	engine.turn._untap(engine.state)
	assert_true(bears.tapped and giant.tapped, "and they didn't untap in their controller's next untap step")


func test_search_for_a_mercenary_permanent_with_low_mana_value() -> void:
	## Rathi Assassin: "{3}, {T}: Search your library for a Mercenary permanent card with mana value 3 or less, put it onto the battlefield, then shuffle."
	var engine := _engine()
	var assassin := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Rathi Assassin")
	_put(engine, 0, EngineEnums.ZoneId.LIBRARY, "Hired Claw")
	Play.lands(engine, db, 0, "Mountain", 3)
	var search: Ability = null
	for a in (assassin.definition as CardDefinition).abilities:
		if (a as Ability).kind == &"ACTIVATED" and (a as Ability).text.contains("Search"):
			search = a
	assert_true(search != null, "the search is read")
	if search == null:
		return
	assert_true(Play.activate(engine, 0, assassin, search).ok)
	Play.resolve(engine)
	assert_true(Play.on_battlefield(engine, 0, "Hired Claw") != null, "the Mercenary was put onto the battlefield")