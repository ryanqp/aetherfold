@tool
extends McpTestSuite

## Seventeenth group of December 2026 wordings, played with real catalog cards: Auras and Equipment that grant a quoted ability
## ('Enchanted creature gets +2/+2 and has "{T}: ~ deals 1 damage to any target."'), where "~" is the creature that has it
## (LayerManager.granted_abilities), including granted triggers.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Arcane Teachings", "Dragon Mantle", "Ephara's Radiance", "Sunbond", "Consuming Fervor", "Soul Bleed", "Grizzly Bears",
	"Healing Salve", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch17"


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


func _granted(engine: RulesEngine, obj: GameObject, fragment: String) -> Ability:
	for a in engine.layers.abilities_for(engine.state, obj):
		if str((a as Ability).ability_id).begins_with("granted_") and str((a as Ability).text).contains(fragment):
			return a
	for a2 in engine.layers.abilities_for(engine.state, obj):
		if str((a2 as Ability).ability_id).begins_with("granted_"):
			return a2
	return null


func test_lines_are_read() -> void:
	assert_true(_line_read("Arcane Teachings", "has \""), "Arcane Teachings")
	assert_true(_line_read("Dragon Mantle", "has \""), "Dragon Mantle")
	assert_true(_line_read("Ephara's Radiance", "has \""), "Ephara's Radiance")
	assert_true(_line_read("Sunbond", "has \""), "Sunbond")
	assert_true(_line_read("Consuming Fervor", "has \""), "Consuming Fervor")


func test_arcane_teachings_pings() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	bears.summoned_this_turn = false
	assert_true(_granted(engine, bears, "damage") == null, "nothing granted before the Aura")
	var aura := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Arcane Teachings")
	aura.attached_to = bears.object_id
	assert_eq(engine.power_of(bears), 4, "+2/+2")
	var ping := _granted(engine, bears, "damage")
	assert_true(ping != null, "the creature has the quoted ability")
	if ping == null:
		return
	var life := Play.life(engine, 1)
	assert_true(Play.activate(engine, 0, bears, ping, [TargetingManager.encode_player(1)]).ok, "activated from the creature")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 1, "1 damage, dealt by the creature")
	assert_true(bears.tapped, "the creature tapped for it")


func test_sunbond_granted_trigger() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var aura := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Sunbond")
	aura.attached_to = bears.object_id
	Play.lands(engine, db, 0, "Plains", 1)
	var salve := _put(engine, 0, EngineEnums.ZoneId.HAND, "Healing Salve")
	assert_true(Play.cast(engine, 0, salve, [TargetingManager.encode_player(0)], {"modes": [0]}).ok)
	Play.resolve(engine)
	assert_eq(int(bears.counters.get("+1/+1", 0)), 3, "you gained 3 life: three +1/+1 counters on the enchanted creature")


func test_upkeep_of_enchanted_creatures_controller() -> void:
	assert_true(_line_read("Soul Bleed", "upkeep of enchanted creature's controller"), "Soul Bleed")
	var engine := _engine()
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var aura := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Soul Bleed")
	aura.attached_to = bears.object_id
	var life := Play.life(engine, 1)
	engine.state.active_player_id = 0
	engine.state.step = EngineEnums.Step.UNTAP
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life, "not on the Aura's controller's upkeep")
	engine.state.active_player_id = 1
	engine.state.step = EngineEnums.Step.UNTAP
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 1, "on the enchanted creature's controller's upkeep: they lose 1 life")