@tool
extends McpTestSuite

## Twenty-ninth group of December 2026 wordings: Curses (Enchant player, CR 303.4). The Aura targets a player and enters attached
## to them (`attached_to` holds the encoded player id); it stays while they're in the game; "At the beginning of enchanted player's
## upkeep" triggers on their turn; "Whenever enchanted player is attacked" once per combat; "Each opponent attacking that player
## does the same".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Curse of Opulence", "Curse of Verbosity", "Curse of the Bloody Tome", "Curse of Vitality", "Grizzly Bears",
	"Hill Giant", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch29"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


func _attack(engine: RulesEngine, pid: int, attackers: Array) -> void:
	engine.state.active_player_id = pid
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_ATTACKERS
	engine.state.awaiting = {"player_id": pid}
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_ATTACKERS
	a.player_id = pid
	var ids: Array = []
	for o in attackers:
		ids.append((o as GameObject).object_id)
	a.extra = {attackers = ids}
	assert_true(engine.submit(a).ok, "attack declared")


func test_curse_enters_attached_to_a_player_and_stays() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Mountain", 1)
	var curse := _put(engine, 0, EngineEnums.ZoneId.HAND, "Curse of Opulence")
	assert_true(Play.cast(engine, 0, curse, [TargetingManager.encode_player(1)]).ok, "cast on the opponent")
	Play.resolve(engine)
	var c := Play.on_battlefield(engine, 0, "Curse of Opulence")
	assert_true(c != null, "it stays on the battlefield (state-based actions keep a Curse on a player)")
	if c != null:
		assert_eq(TargetingManager.decode_player(c.attached_to), 1, "attached to the opponent")


func test_opulence_makes_gold_when_they_are_attacked() -> void:
	var engine := _engine()
	var curse := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Curse of Opulence")
	curse.attached_to = TargetingManager.encode_player(1)
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var giant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	_attack(engine, 0, [bears, giant])
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), 1, "one Gold token, however many creatures attack")


func test_verbosity_draws_and_the_attacker_does_the_same() -> void:
	## Cursing yourself: the opponent attacking you "does the same" (they're your opponent, attacking that player).
	var engine := _engine()
	var curse := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Curse of Verbosity")
	curse.attached_to = TargetingManager.encode_player(0)
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var mine := Play.hand(engine, 0)
	var theirs := Play.hand(engine, 1)
	_attack(engine, 1, [bears])
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), mine + 1, "you draw")
	assert_eq(Play.hand(engine, 1), theirs + 1, "and so does the opponent attacking that player")


func test_vitality_only_you_when_you_attack() -> void:
	var engine := _engine()
	var curse := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Curse of Vitality")
	curse.attached_to = TargetingManager.encode_player(1)
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var mine := Play.life(engine, 0)
	var theirs := Play.life(engine, 1)
	_attack(engine, 0, [bears])
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), mine + 2, "you gain 2")
	assert_eq(Play.life(engine, 1), theirs, "the cursed player gains nothing")


func test_bloody_tome_mills_on_their_upkeep() -> void:
	var engine := _engine()
	var curse := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Curse of the Bloody Tome")
	curse.attached_to = TargetingManager.encode_player(1)
	engine.state.active_player_id = 0
	engine.state.step = EngineEnums.Step.UNTAP
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	assert_eq(engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, 1).object_ids.size(), 0, "not on your upkeep")
	engine.state.active_player_id = 1
	engine.state.step = EngineEnums.Step.UNTAP
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	assert_eq(engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, 1).object_ids.size(), 2, "they mill two on their upkeep")
