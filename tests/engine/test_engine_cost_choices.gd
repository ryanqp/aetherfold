@tool
extends McpTestSuite

## Costs that choose ("Sacrifice a creature", "Discard a card"): the player picks what pays them. The engine takes the picks
## from the action (extra "cost_picks"), checks each one, and falls back to its automatic choice for an illegal pick; the
## session asks a person on the pick screen before activating. Real catalog text.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Goblin Bombardment", "Grizzly Bears", "Llanowar Elves", "Hill Giant", "Rummaging Goblin", "Ashnod's Altar",
	"Prodigal Pyromancer", "Skullclamp", "Mountain", "Island", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_cost_choices"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	var obj := Play.put(engine, db, pid, zone, card_name)
	assert_true(obj != null, "%s is in the catalog" % card_name)
	return obj


func _sac_index(engine: RulesEngine, obj: GameObject, ab: Ability) -> String:
	var cc: Array = engine.cost_choices(obj.object_id, ab.ability_id)
	return str((cc[0] as Dictionary).get("index", -1)) if not cc.is_empty() else "-1"


func test_only_a_real_choice_is_listed() -> void:
	var engine := Play.new_game(db)
	var bomb := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Goblin Bombardment")
	var ab := Play.ability(bomb)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	assert_eq(engine.cost_choices(bomb.object_id, ab.ability_id), [], "one creature: nothing to choose")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	var cc: Array = engine.cost_choices(bomb.object_id, ab.ability_id)
	assert_eq(cc.size(), 1)
	assert_eq(int((cc[0] as Dictionary).need), 1)
	assert_eq(((cc[0] as Dictionary).candidates as Array).size(), 2)
	assert_eq(str((cc[0] as Dictionary).verb), "sacrifice")


func test_the_chosen_creature_is_the_one_sacrificed() -> void:
	var engine := Play.new_game(db)
	var bomb := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Goblin Bombardment")
	var ab := Play.ability(bomb)
	var elves := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	var giant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var r := Play.activate(engine, 0, bomb, ab, [TargetingManager.encode_player(1)], {"cost_picks": {_sac_index(engine, bomb, ab): [giant.object_id]}})
	assert_true(r.ok, r.error)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Hill Giant"), 1, "the Giant, as chosen (left alone, the cheapest would go)")
	assert_true(engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).has(elves.object_id), "the Elves stay")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), 39)


func test_an_illegal_pick_falls_back_to_the_automatic_choice() -> void:
	var engine := Play.new_game(db)
	var bomb := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Goblin Bombardment")
	var ab := Play.ability(bomb)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var theirs := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var r := Play.activate(engine, 0, bomb, ab, [TargetingManager.encode_player(1)], {"cost_picks": {_sac_index(engine, bomb, ab): [theirs.object_id]}})
	assert_true(r.ok, r.error)
	assert_true(engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).has(theirs.object_id), "you can't sacrifice their creature")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Llanowar Elves"), 1, "the automatic pick (cheapest) was used")


func test_the_chosen_card_is_the_one_discarded() -> void:
	var engine := Play.new_game(db)
	var goblin := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Rummaging Goblin")
	var ab := Play.ability(goblin)
	_put(engine, 0, EngineEnums.ZoneId.HAND, "Mountain")
	var giant := _put(engine, 0, EngineEnums.ZoneId.HAND, "Hill Giant")
	var cc: Array = engine.cost_choices(goblin.object_id, ab.ability_id)
	assert_eq(cc.size(), 1, "discard a card: which one")
	var r := Play.activate(engine, 0, goblin, ab, [], {"cost_picks": {str((cc[0] as Dictionary).index): [giant.object_id]}})
	assert_true(r.ok, r.error)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Hill Giant"), 1, "the Giant was discarded (left alone, the extra land would go)")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Mountain"), 1)


func test_a_mana_ability_sacrifices_the_chosen_creature() -> void:
	var engine := Play.new_game(db)
	var altar := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Ashnod's Altar")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	var giant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var ab := Play.ability(altar, &"MANA")
	assert_true(ab != null, "Ashnod's Altar has a mana ability")
	if ab == null:
		return
	var a := GameAction.new()
	a.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	a.player_id = 0
	a.object_id = altar.object_id
	a.ability_id = ab.ability_id
	a.extra = {"cost_picks": {_sac_index(engine, altar, ab): [giant.object_id]}}
	var r := engine.submit(a)
	assert_true(r.ok, r.error)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Hill Giant"), 1)
	assert_eq((engine.state.players[0].mana as ManaPool).total(), 2)


func _session() -> GameSession:
	var session := GameSession.new()
	session.match_start = GameSession.MatchStart.MAIN_GAME
	session.engine = Play.new_game(db)
	session.db = db
	session.you_seat = 0
	session.engine.interactive_seats = [0]
	return session


func test_a_sacrifice_outlet_for_mana_is_a_mana_ability() -> void:
	## CR 605.1a: it adds mana, has no target: no stack.
	var def := db.definition_for("Ashnod's Altar")
	var kinds: Array = []
	for a in def.abilities:
		kinds.append(str((a as Ability).kind))
	assert_eq(kinds, ["MANA"])


func test_automatic_payment_never_sacrifices_for_mana() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Ashnod's Altar")
	var giant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Forest")
	var bears := _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	var r := Play.cast(engine, 0, bears)
	assert_false(r.ok and (engine.state.stack as MagicStack).size() > 0, "one Forest can't pay {1}{G} without the Altar")
	assert_true(engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).has(giant.object_id), "the Giant was not sacrificed for mana")


func test_the_card_menu_offers_the_altar_and_asks_which_creature() -> void:
	var session := _session()
	var engine := session.engine
	var altar := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Ashnod's Altar")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	var giant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	session.rebuild_view()
	var menu: Array = session.card_menu(altar.object_id)
	var entry := {}
	for e in menu:
		if str((e as Dictionary).get("kind", "")) == "mana":
			entry = e
	assert_false(entry.is_empty(), "the menu has the mana ability: %s" % str(menu))
	assert_true(session.run_card_entry(altar.object_id, entry).ok)
	assert_eq(str(session.prompt_for(0).get("kind", "")), "cost", "which creature?")
	session.answer_prompt(0, "cost", giant.object_id)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Hill Giant"), 1)
	assert_eq((engine.state.players[0].mana as ManaPool).total(), 2, "{C}{C} in the pool")
	assert_eq((engine.state.stack as MagicStack).size(), 0, "a mana ability doesn't use the stack")


func _menu_entry(session: GameSession, obj: GameObject) -> Dictionary:
	var menu: Array = session.card_menu(obj.object_id)
	return menu[0] if menu.size() == 1 else {"menu": menu}


func test_the_menu_greys_out_an_ability_and_says_why() -> void:
	var session := _session()
	var engine := session.engine
	var pyro := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Prodigal Pyromancer")
	pyro.summoned_this_turn = true
	var bomb := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Goblin Bombardment")
	var clamp := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Skullclamp")
	session.rebuild_view()
	var p := _menu_entry(session, pyro)
	assert_true(bool(p.get("disabled", false)), "summoning sick: %s" % str(p))
	assert_true(str(p.get("detail", "")).to_lower().contains("summoning sick"), str(p.get("detail", "")))
	var b := _menu_entry(session, clamp)
	assert_true(bool(b.get("disabled", false)), "no mana for equip: %s" % str(b))
	assert_true(str(b.get("detail", "")).contains("Not enough mana"), str(b.get("detail", "")))
	## Goblin Bombardment: the Pyromancer can be sacrificed, so it's usable, and the menu says it asks which.
	var g := _menu_entry(session, bomb)
	assert_false(bool(g.get("disabled", false)), str(g))
	assert_true(str(g.get("detail", "")).contains("uses the stack"), str(g.get("detail", "")))
	assert_true(str(g.get("detail", "")).contains("choose 1 target"), str(g.get("detail", "")))
	assert_false(session.can_use(pyro.object_id), "the Pyromancer has nothing usable")
	assert_true(session.can_use(bomb.object_id))
	assert_false(session.run_card_entry(pyro.object_id, p).ok, "a greyed-out entry can't be run")


func test_the_table_asks_which_creature_to_sacrifice() -> void:
	var session := GameSession.new()
	session.match_start = GameSession.MatchStart.MAIN_GAME
	session.engine = Play.new_game(db)
	session.db = db
	session.you_seat = 0
	session.engine.interactive_seats = [0]
	var engine := session.engine
	var bomb := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Goblin Bombardment")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	var giant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	session.rebuild_view()
	var r := session.activate_ability(bomb.object_id, Play.ability(bomb).ability_id)
	assert_true(r.ok, r.error)
	var p: Dictionary = session.prompt_for(0)
	assert_eq(str(p.get("kind", "")), "cost", "the pick screen asks for the cost first")
	assert_eq((p.get("options", []) as Array).size(), 2, "both creatures are offered")
	assert_eq((engine.state.stack as MagicStack).size(), 0, "nothing is paid or put on the stack yet")
	session.answer_prompt(0, "cost", giant.object_id)
	## Then the target (any target: a real choice too).
	var p2: Dictionary = session.prompt_for(0)
	assert_eq(str(p2.get("kind", "")), "target", "then the target")
	session.answer_prompt(0, "target", TargetingManager.encode_player(1))
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Hill Giant"), 1, "the Giant paid the cost")
	assert_eq(Play.life(engine, 1), 39)


func test_cancelling_the_cost_changes_nothing() -> void:
	var session := GameSession.new()
	session.match_start = GameSession.MatchStart.MAIN_GAME
	session.engine = Play.new_game(db)
	session.db = db
	session.you_seat = 0
	var engine := session.engine
	var bomb := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Goblin Bombardment")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	session.rebuild_view()
	session.activate_ability(bomb.object_id, Play.ability(bomb).ability_id)
	session.answer_prompt(0, "cost", null)
	assert_eq(session.prompt_for(0), {}, "no question left")
	assert_eq((engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, 0) as Zone).size(), 0, "nothing sacrificed")
	assert_eq(engine.state.mode, EngineEnums.EngineMode.GIVING_PRIORITY)
