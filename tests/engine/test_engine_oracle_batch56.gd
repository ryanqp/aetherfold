@tool
extends McpTestSuite

## Fifty-sixth group of December 2026 wordings, played with real catalog cards: 'Until end of turn, target creature [gets +2/+0
## and] gains "<ability>"' (PUMP grant_text: the quoted ability is the creature's own for the turn, LayerManager.granted_abilities)
## - Supernatural Stamina's "When this creature dies, return it to the battlefield tapped under its owner's control." and Retraction
## Helix's "{T}: Return target nonland permanent to its owner's hand."

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Supernatural Stamina", "Retraction Helix", "Grizzly Bears", "Hill Giant", "Lightning Bolt", "Plains", "Island",
	"Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch56"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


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


func test_lines_are_read() -> void:
	assert_false(_line_unread("Supernatural Stamina", "Until end of turn"), "Supernatural Stamina")
	assert_false(_line_unread("Retraction Helix", "Until end of turn"), "Retraction Helix")


func test_supernatural_stamina_brings_the_creature_back() -> void:
	var engine := Play.new_game(db)
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Swamp", 1)
	Play.lands(engine, db, 0, "Mountain", 1)
	var stamina := _put(engine, 0, EngineEnums.ZoneId.HAND, "Supernatural Stamina")
	assert_true(Play.cast(engine, 0, stamina, [bears.object_id]).ok, "target the Bears")
	Play.resolve(engine)
	assert_eq(engine.power_of(bears), 4, "+2/+0")
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	assert_true(Play.cast(engine, 0, bolt, [bears.object_id]).ok, "Lightning Bolt the Bears")
	Play.resolve(engine)
	var back := Play.on_battlefield(engine, 0, "Grizzly Bears")
	assert_true(back != null, "it died and came back")
	if back != null:
		assert_true(back.tapped, "tapped")
		assert_eq(engine.power_of(back), 2, "a new object: the +2/+0 is gone")


func test_retraction_helix_grants_a_bounce_ability() -> void:
	var engine := Play.new_game(db)
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	Play.lands(engine, db, 0, "Island", 1)
	var helix := _put(engine, 0, EngineEnums.ZoneId.HAND, "Retraction Helix")
	assert_true(Play.cast(engine, 0, helix, [bears.object_id]).ok, "target the Bears")
	Play.resolve(engine)
	var granted: Ability = null
	for a in engine.layers.abilities_of(engine.state, bears) if engine.layers.has_method("abilities_of") else []:
		if (a as Ability).kind == &"ACTIVATED" and (a as Ability).text.to_lower().contains("return target nonland permanent"):
			granted = a
	if granted == null:
		for a2 in engine._active_abilities(bears):
			if (a2 as Ability).kind == &"ACTIVATED" and (a2 as Ability).text.to_lower().contains("return target nonland permanent"):
				granted = a2
	assert_true(granted != null, "the Bears have the {T} ability this turn")
	if granted == null:
		return
	assert_true(Play.activate(engine, 0, bears, granted, [giant.object_id]).ok, "{T}: bounce Hill Giant")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 1, "Hill Giant"), 1, "Hill Giant is back in its owner's hand")
