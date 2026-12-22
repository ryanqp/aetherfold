@tool
extends McpTestSuite

## Twenty-eighth group of December 2026 wordings, played with real catalog cards: the Ordeals ("Whenever enchanted creature attacks,
## put a +1/+1 counter on it. Then if it has three or more +1/+1 counters on it, sacrifice ~": "it" is the enchanted creature),
## "Add an amount of {B} equal to the sacrificed creature's mana value", "Untap up to two target lands" and "The second spell you
## cast each turn costs {2} less to cast".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Ordeal of Thassa", "Sacrifice", "Garruk, Curse Breaker", "Alisaie Leveilleur", "Lightning Bolt", "Grizzly Bears",
	"Hill Giant", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch28"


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
	assert_true(_line_read("Ordeal of Thassa", "three or more +1/+1 counters"), "Ordeal of Thassa")
	assert_true(_line_read("Sacrifice", "sacrificed creature's mana value"), "Sacrifice")
	assert_true(_line_read("Garruk, Curse Breaker", "Untap up to two target lands"), "Garruk, Curse Breaker")
	assert_true(_line_read("Alisaie Leveilleur", "second spell you cast each turn"), "Alisaie Leveilleur")


func test_ordeal_counts_on_the_enchanted_creature() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var ordeal := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Ordeal of Thassa")
	ordeal.attached_to = bears.object_id
	bears.counters["+1/+1"] = 1
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_ATTACKERS
	engine.state.awaiting = {"player_id": 0}
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_ATTACKERS
	a.player_id = 0
	a.extra = {attackers = [bears.object_id]}
	assert_true(engine.submit(a).ok)
	Play.resolve(engine)
	assert_eq(int(bears.counters.get("+1/+1", 0)), 2, "the counter goes on the Bears, not the Aura")
	assert_eq(int(ordeal.counters.get("+1/+1", 0)), 0, "none on the Aura")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.BATTLEFIELD, 0, "Ordeal of Thassa"), 1, "two counters: the Ordeal stays")


func test_ordeal_is_sacrificed_at_three_and_draws() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var ordeal := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Ordeal of Thassa")
	ordeal.attached_to = bears.object_id
	bears.counters["+1/+1"] = 2
	var hand := Play.hand(engine, 0)
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_ATTACKERS
	engine.state.awaiting = {"player_id": 0}
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_ATTACKERS
	a.player_id = 0
	a.extra = {attackers = [bears.object_id]}
	assert_true(engine.submit(a).ok)
	Play.resolve(engine)
	assert_eq(int(bears.counters.get("+1/+1", 0)), 3, "the third counter")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Ordeal of Thassa"), 1, "the Ordeal is sacrificed")
	assert_eq(Play.hand(engine, 0), hand + 2, "and you draw two")


func test_sacrifice_adds_black_mana_for_the_mana_value() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Swamp", 1)
	var sac := _put(engine, 0, EngineEnums.ZoneId.HAND, "Sacrifice")
	assert_true(Play.cast(engine, 0, sac).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Hill Giant"), 1, "the Giant was sacrificed")
	assert_eq((engine.state.players[0].mana as ManaPool).b, 4, "four {B} for a mana value 4 creature")


func test_garruk_untaps_two_lands() -> void:
	var engine := _engine()
	var garruk := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Garruk, Curse Breaker")
	Play.lands(engine, db, 0, "Forest", 2)
	var lands: Array = []
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if (o.definition as CardDefinition).name == "Forest":
			o.tapped = true
			lands.append(o)
	var plus_two: Ability = null
	for ab in (garruk.definition as CardDefinition).abilities:
		if ab is Ability and (ab as Ability).is_activated() and plus_two == null:
			plus_two = ab
	assert_true(Play.activate(engine, 0, garruk, plus_two, [(lands[0] as GameObject).object_id, (lands[1] as GameObject).object_id]).ok)
	Play.resolve(engine)
	assert_false((lands[0] as GameObject).tapped or (lands[1] as GameObject).tapped, "both lands untapped")


func test_alisaie_discounts_the_second_spell() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Alisaie Leveilleur")
	var giant := _put(engine, 0, EngineEnums.ZoneId.HAND, "Hill Giant")
	assert_eq(engine.effective_cost(0, giant).generic, 3, "first spell this turn: full price")
	engine.state.players[0].spells_this_turn.append(["instant"])
	assert_eq(engine.effective_cost(0, giant).generic, 1, "second spell: {2} less")
	engine.state.players[0].spells_this_turn.append(["sorcery"])
	assert_eq(engine.effective_cost(0, giant).generic, 3, "third: full price again")
