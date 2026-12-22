@tool
extends McpTestSuite

## Thirty-seventh group of December 2026 wordings, played with real catalog cards: "creatures target player controls get ...",
## "one or two target ...", "... until your next turn" on a power / keyword change (CR 611.2b, ContinuousEffect.until_turn_of),
## "Counter target spell if it's blue" (the if_target_matches gate), "Return all creature tokens / nontoken creatures ...",
## "Remove all counters from target permanent", "Each player gains 3 life", "you may pay {X}" (the payer picks X, CR 107.3) and a
## "When you do" reflexive ability of two sentences (CR 603.12a).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["How to Start a Riot", "Fear of Falling", "Hearts on Fire", "Pyroblast", "Perplexing Test", "Vampire Hexmage",
	"Fall to Earth", "Flameblast Dragon", "Spined Tyrranax", "Grizzly Bears", "Hill Giant", "Serra Angel", "Opt",
	"Lightning Bolt", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch37"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


func _line_unread(card_name: String, fragment: String) -> bool:
	var def := db.definition_for(card_name)
	if def == null:
		return true
	for st in db.line_status(def):
		if str(st.line).contains(fragment) and not bool(st.read):
			return true
	return false


func _attack(engine: RulesEngine, attacker: GameObject) -> void:
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_ATTACKERS
	engine.state.awaiting = {"player_id": 0}
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_ATTACKERS
	a.player_id = 0
	a.extra = {attackers = [attacker.object_id]}
	assert_true(engine.submit(a).ok, "attack")
	Play.resolve(engine)


func test_lines_are_read() -> void:
	assert_false(_line_unread("How to Start a Riot", "Creatures target player controls"), "How to Start a Riot")
	assert_false(_line_unread("Fear of Falling", "until your next turn"), "Fear of Falling")
	assert_false(_line_unread("Hearts on Fire", "One or two target"), "Hearts on Fire")
	assert_false(_line_unread("Pyroblast", "Choose one"), "Pyroblast")
	assert_false(_line_unread("Perplexing Test", "Choose one"), "Perplexing Test")
	assert_false(_line_unread("Vampire Hexmage", "Remove all counters"), "Vampire Hexmage")
	assert_false(_line_unread("Fall to Earth", "Each player gains"), "Fall to Earth")
	assert_false(_line_unread("Flameblast Dragon", "pay {X}{R}"), "Flameblast Dragon")
	assert_false(_line_unread("Spined Tyrranax", "When you do"), "Spined Tyrranax")


func test_riot_pumps_only_the_chosen_players_creatures() -> void:
	var engine := _engine()
	var mine := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var theirs := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Mountain", 3)
	var riot := _put(engine, 0, EngineEnums.ZoneId.HAND, "How to Start a Riot")
	assert_true(Play.cast(engine, 0, riot, [mine.object_id, TargetingManager.encode_player(0)]).ok, "menace on the Bears, +2/+0 for my side")
	Play.resolve(engine)
	assert_eq(engine.power_of(mine), 4, "Grizzly Bears 2 + 2")
	assert_eq(engine.power_of(theirs), 3, "the other player's Hill Giant is unchanged")
	assert_true(engine.has_keyword(mine, "Menace"), "and menace")


func test_fear_of_falling_lasts_until_your_next_turn() -> void:
	var engine := _engine()
	var fear := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Fear of Falling")
	var angel := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Serra Angel")
	_attack(engine, fear)
	assert_eq(engine.power_of(angel), 2, "Serra Angel gets -2/-0")
	assert_false(engine.has_keyword(angel, "Flying"), "and loses flying")
	engine.layers.clear_until_eot(engine.state)
	assert_eq(engine.power_of(angel), 2, "still, after this turn's cleanup")
	engine.turn._rotate_turn(engine.state)
	assert_eq(engine.state.active_player_id, 1, "the opponent's turn")
	assert_false(engine.has_keyword(angel, "Flying"), "it can't fly on its own turn either")
	engine.turn._rotate_turn(engine.state)
	assert_eq(engine.state.active_player_id, 0, "my next turn")
	assert_eq(engine.power_of(angel), 4, "the effect ended as my turn began")
	assert_true(engine.has_keyword(angel, "Flying"), "flying again")


func test_hearts_on_fire_takes_one_or_two_targets() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var giant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Mountain", 3)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Hearts on Fire")
	var spec: Array = (db.definition_for("Hearts on Fire").abilities[0] as Ability).targets
	assert_eq(spec.size(), 2, "two target slots")
	if spec.size() == 2:
		assert_false(bool((spec[0] as Dictionary).get("optional", false)), "the first must be chosen")
		assert_true(bool((spec[1] as Dictionary).get("optional", false)), "the second may be")
	assert_true(Play.cast(engine, 0, spell, [bears.object_id, giant.object_id]).ok, "both targets")
	Play.resolve(engine)
	assert_eq(engine.power_of(bears), 4, "Grizzly Bears +2")
	assert_eq(engine.power_of(giant), 5, "Hill Giant +2")


func test_pyroblast_counters_only_a_blue_spell() -> void:
	var engine := _engine()
	Play.lands(engine, db, 1, "Island", 1)
	Play.lands(engine, db, 0, "Mountain", 1)
	engine.state.active_player_id = 1
	engine.priority.give(engine.state, 1)
	var opt := _put(engine, 1, EngineEnums.ZoneId.HAND, "Opt")
	assert_true(Play.cast(engine, 1, opt).ok, "the opponent casts Opt")
	engine.submit(_pass(1))
	var pyro := _put(engine, 0, EngineEnums.ZoneId.HAND, "Pyroblast")
	var hand := Play.hand(engine, 1)
	assert_true(Play.cast(engine, 0, pyro, [], {"modes": [0]}).ok, "Pyroblast: counter target spell if it's blue")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Opt"), 1, "Opt is countered")
	assert_eq(Play.hand(engine, 1), hand, "so no card was drawn")


func test_pyroblast_does_nothing_to_a_red_spell() -> void:
	var engine := _engine()
	Play.lands(engine, db, 1, "Mountain", 1)
	Play.lands(engine, db, 0, "Mountain", 1)
	engine.state.active_player_id = 1
	engine.priority.give(engine.state, 1)
	var bolt := _put(engine, 1, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	var life := Play.life(engine, 0)
	assert_true(Play.cast(engine, 1, bolt, [TargetingManager.encode_player(0)]).ok, "the opponent bolts me")
	engine.submit(_pass(1))
	var pyro := _put(engine, 0, EngineEnums.ZoneId.HAND, "Pyroblast")
	assert_true(Play.cast(engine, 0, pyro, [], {"modes": [0]}).ok, "Pyroblast can target any spell")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), life - 3, "Lightning Bolt isn't blue: it still resolves")


func test_perplexing_test_returns_only_tokens_or_only_nontokens() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	engine.state.zones.create(1, EngineEnums.ZoneId.BATTLEFIELD, {definition = db.definition_for("Hill Giant"), is_token = true, controller_id = 1})
	Play.lands(engine, db, 0, "Island", 5)
	var test_spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Perplexing Test")
	assert_true(Play.cast(engine, 0, test_spell, [], {"modes": [0]}).ok, "mode one: creature tokens")
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 1), 0, "the token is gone (CR 704.5d)")
	assert_true(Play.on_battlefield(engine, 0, "Grizzly Bears") != null, "the Bears stay")


func test_vampire_hexmage_removes_every_counter() -> void:
	var engine := _engine()
	var hexmage := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Vampire Hexmage")
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	giant.counters["+1/+1"] = 2
	giant.counters["stun"] = 1
	assert_true(Play.activate(engine, 0, hexmage, Play.ability(hexmage), [giant.object_id]).ok, "sacrifice it")
	Play.resolve(engine)
	assert_true(giant.counters.is_empty(), "both kinds of counters are gone")


func test_fall_to_earth_gives_each_player_life() -> void:
	var engine := _engine()
	var angel := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Serra Angel")
	Play.lands(engine, db, 0, "Plains", 5)
	var fall := _put(engine, 0, EngineEnums.ZoneId.HAND, "Fall to Earth")
	var mine := Play.life(engine, 0)
	var theirs := Play.life(engine, 1)
	assert_true(Play.cast(engine, 0, fall, [angel.object_id]).ok, "exile the flyer")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), mine + 3, "I gain 3")
	assert_eq(Play.life(engine, 1), theirs + 3, "and so do they")


func test_flameblast_dragon_pays_x_for_x_damage() -> void:
	var engine := _engine()
	var dragon := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Flameblast Dragon")
	Play.lands(engine, db, 0, "Mountain", 4)
	var life := Play.life(engine, 1)
	_attack(engine, dragon)
	## (the bot pays the most it can: {X}{R} with four Mountains is X = 3; its target is the opponent)
	assert_eq(Play.life(engine, 1), life - 3, "X = 3: 3 damage")


func test_spined_tyrranax_reflexive_ability_has_both_sentences() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Spined Tyrranax")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Forest", 3)
	engine.state.phase = EngineEnums.Phase.MAIN_1
	engine.state.step = EngineEnums.Step.PRECOMBAT_MAIN
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	var pumped: GameObject = null
	for o in [bears, Play.on_battlefield(engine, 0, "Spined Tyrranax")]:
		if int((o as GameObject).counters.get("+1/+1", 0)) == 1:
			pumped = o
	assert_true(pumped != null, "a +1/+1 counter on the chosen creature")
	if pumped != null:
		assert_true(engine.has_keyword(pumped, "Trample"), "and that same creature gains trample")


func _pass(pid: int) -> GameAction:
	var a := GameAction.new()
	a.kind = GameAction.Kind.PASS_PRIORITY
	a.player_id = pid
	return a
