@tool
extends McpTestSuite

## Fourth group of December 2026 wordings, played with real catalog cards: abilities that work from the graveyard (CR 113.6k:
## "Exile ~ from your graveyard: ...", "Return ~ from your graveyard to your hand"), countering abilities on the stack (Stifle),
## more "look at the top N cards" chains (one to the graveyard, one back on top, up to two onto the battlefield, the revealed
## cards), "whenever you cycle or discard a card", hybrid mana in "you may pay", named modes, and mode bullets.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Firewing Phoenix", "Cobbled Lancer", "Stifle", "Prodigal Sorcerer", "Codecracker Hound", "Sage of Days",
	"Jace, the Living Guildpact", "Collected Company", "Forging the Anchor", "Ruthless Sniper", "Aphelia, Viper Whisperer",
	"Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Swamp"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch4"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


func _activated(obj: GameObject) -> Ability:
	for a in (obj.definition as CardDefinition).abilities:
		if (a as Ability).kind == &"ACTIVATED":
			return a
	return null


func test_every_card_here_is_read_completely() -> void:
	for n in ["Firewing Phoenix", "Cobbled Lancer", "Stifle", "Codecracker Hound", "Sage of Days", "Collected Company",
			"Forging the Anchor", "Ruthless Sniper"]:
		var def := db.definition_for(n)
		assert_true(def != null, "%s is in the catalog" % n)
		if def == null:
			continue
		for st in db.line_status(def):
			assert_true(bool(st.read), "%s: %s" % [n, str(st.line)])


func test_hybrid_mana_in_may_pay_is_read() -> void:
	var def := db.definition_for("Aphelia, Viper Whisperer")
	var hit := false
	for st in db.line_status(def):
		if str(st.line).contains("you may pay {1}{B/G}"):
			hit = true
			assert_true(bool(st.read), str(st.line))
	assert_true(hit, "Aphelia's attack line is there")


func test_return_itself_from_the_graveyard_to_hand() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Mountain", 4)
	var phoenix := _put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Firewing Phoenix")
	var ab := _activated(phoenix)
	assert_true(ab != null and ab.restrictions.has("FROM_GRAVEYARD"), "the ability works from the graveyard")
	var before := Play.hand(engine, 0)
	var r := Play.activate(engine, 0, phoenix, ab)
	assert_true(r.ok, r.error)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), before + 1, "back in hand")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Firewing Phoenix"), 0)


func test_graveyard_ability_cant_be_used_from_the_battlefield() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Mountain", 4)
	var phoenix := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Firewing Phoenix")
	assert_false(Play.activate(engine, 0, phoenix, _activated(phoenix)).ok, "not while it's on the battlefield")


func test_exile_from_graveyard_as_a_cost() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Island", 4)
	var lancer := _put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Cobbled Lancer")
	var before := Play.hand(engine, 0)
	var r := Play.activate(engine, 0, lancer, _activated(lancer))
	assert_true(r.ok, r.error)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 0, "Cobbled Lancer"), 1, "exiled to pay the cost")
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), before + 1, "drew a card")


func test_graveyard_pile_menu_lists_the_ability() -> void:
	var session := GameSession.new()
	session.match_start = GameSession.MatchStart.MAIN_GAME
	session.engine = _engine()
	session.db = db
	session.you_seat = 0
	Play.lands(session.engine, db, 0, "Island", 4)
	_put(session.engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Cobbled Lancer")
	var entries := session.zone_menu(EngineEnums.ZoneId.GRAVEYARD)
	var found := false
	for e in entries:
		if str((e as Dictionary).get("label", "")).contains("Exile") and str((e as Dictionary).get("kind", "")) == "ability":
			found = true
	assert_true(found, "the graveyard menu offers it: %s" % str(entries))


func test_stifle_counters_an_activated_ability() -> void:
	var engine := _engine()
	var sorcerer := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Prodigal Sorcerer")
	Play.lands(engine, db, 0, "Island", 1)
	var stifle := _put(engine, 0, EngineEnums.ZoneId.HAND, "Stifle")
	var life := Play.life(engine, 1)
	assert_true(Play.activate(engine, 0, sorcerer, _activated(sorcerer), [TargetingManager.encode_player(1)]).ok)
	var ping: StackEntry = (engine.state.stack as MagicStack).top()
	assert_true(ping != null and ping.kind == StackEntry.Kind.ACTIVATED, "the ping is on the stack")
	var r := Play.cast(engine, 0, stifle, [ping.stack_id])
	assert_true(r.ok, r.error)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life, "countered: no damage")


func test_look_one_to_graveyard_other_stays_on_top() -> void:
	## Jace, the Living Guildpact +1: "Look at the top two cards of your library. Put one of them into your graveyard."
	var engine := _engine()
	var jace := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Jace, the Living Guildpact")
	assert_true(jace != null)
	if jace == null:
		return
	jace.counters["loyalty"] = 5
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, 0)
	var top_two := [int(lib.object_ids[0]), int(lib.object_ids[1])]
	var plus: Ability = null
	for a in (jace.definition as CardDefinition).abilities:
		if (a as Ability).kind == &"ACTIVATED" and (a as Ability).text.begins_with("+1"):
			plus = a
	assert_true(plus != null, "the +1 is read")
	if plus == null:
		return
	var size_before := lib.object_ids.size()
	assert_true(Play.activate(engine, 0, jace, plus).ok)
	Play.resolve(engine)
	assert_eq(lib.object_ids.size(), size_before - 1, "one card left the library")
	assert_true(top_two.has(int(lib.object_ids[0])), "the other is still on top")
	assert_eq((engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, 0) as Zone).size(), 1, "one went to the graveyard")


func test_one_back_on_top_rest_to_graveyard() -> void:
	## Sage of Days: "look at the top three cards of your library. You may put one of those cards back on top of your library. Put the rest into your graveyard."
	var engine := _engine()
	engine.interactive_seats = [0]
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, 0)
	var keep := int(lib.object_ids[1])
	var sage := _put(engine, 0, EngineEnums.ZoneId.HAND, "Sage of Days")
	engine.state.zones.move(engine.state.zones.move(sage.object_id, EngineEnums.ZoneId.STACK).object_id, EngineEnums.ZoneId.BATTLEFIELD)
	Play.resolve(engine, func(_d: PlayerDecision) -> Variant: return keep)
	assert_eq(int(lib.object_ids[0]), keep, "the chosen card is back on top")
	assert_eq((engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, 0) as Zone).size(), 2, "the other two are in the graveyard")
