@tool
extends McpTestSuite

## Sixth group of December 2026 wordings, played with real catalog cards: "reveal the top card of your library and put that card
## into your hand. You lose life equal to its mana value." (not a draw), "whenever one or more cards leave your graveyard" (once
## per batch, CR 603.2c) and "whenever a creature dealt damage by ~ this turn dies" (last known damage sources).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Dark Tutelage", "Fang, Fearless l'Cie", "Blood Cultist", "Llanowar Elves", "Hill Giant", "Grizzly Bears", "Swamp",
	"Island", "Mountain"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch6"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


func test_every_card_here_is_read_completely() -> void:
	for n in ["Dark Tutelage", "Fang, Fearless l'Cie", "Blood Cultist"]:
		var def := db.definition_for(n)
		assert_true(def != null, "%s is in the catalog" % n)
		if def == null:
			continue
		for st in db.line_status(def):
			assert_true(bool(st.read), "%s: %s" % [n, str(st.line)])


func test_reveal_the_top_card_and_lose_its_mana_value() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Dark Tutelage")
	var giant := _put(engine, 0, EngineEnums.ZoneId.LIBRARY, "Hill Giant")
	assert_eq(int((engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, 0) as Zone).object_ids[0]), giant.object_id, "the Giant is on top")
	var hand := Play.hand(engine, 0)
	var life := Play.life(engine, 0)
	engine.state.phase = EngineEnums.Phase.UPKEEP
	engine.state.step = EngineEnums.Step.UPKEEP
	engine.triggers._on_step_begin(engine, EngineEnums.Step.UPKEEP, 0)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand + 1, "the revealed card went to hand")
	assert_eq(Play.life(engine, 0), life - 4, "Hill Giant's mana value is 4")


func test_one_or_more_cards_leave_the_graveyard_triggers_once() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Fang, Fearless l'Cie")
	var a := _put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Grizzly Bears")
	var b := _put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Hill Giant")
	Play.resolve(engine)
	var hand := Play.hand(engine, 0)
	engine.state.zones.move(a.object_id, EngineEnums.ZoneId.EXILE)
	engine.state.zones.move(b.object_id, EngineEnums.ZoneId.EXILE)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand + 1, "two cards left together: one draw")


func test_creature_damaged_by_it_dies() -> void:
	var engine := _engine()
	var cultist := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Blood Cultist")
	var elves := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	var ping: Ability = null
	for ab in (cultist.definition as CardDefinition).abilities:
		if (ab as Ability).kind == &"ACTIVATED":
			ping = ab
	assert_true(Play.activate(engine, 0, cultist, ping, [elves.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Llanowar Elves"), 1, "the Elves died")
	assert_eq(int(cultist.counters.get("+1/+1", 0)), 1, "a +1/+1 counter for the creature it damaged")


func test_a_creature_it_didnt_damage_doesnt_count() -> void:
	var engine := _engine()
	var cultist := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Blood Cultist")
	var elves := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	engine.state.zones.move(elves.object_id, EngineEnums.ZoneId.GRAVEYARD)
	Play.resolve(engine)
	assert_eq(int(cultist.counters.get("+1/+1", 0)), 0, "no counter")
