@tool
extends McpTestSuite

## Ninth group of December 2026 wordings, played with real catalog cards: "When you sacrifice ~", "Whenever ~ becomes the target of
## a spell [or ability you control for the first time each turn]", "protection from red and from blue", and a single-color god's
## devotion line (CR 700.5).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Daemogoth Woe-Eater", "Veteran Guardmouse", "Sword of Fire and Ice", "Erebos, God of the Dead",
	"The Howling Abomination", "Giant Growth", "Lightning Bolt", "Grizzly Bears", "Swamp", "Forest", "Mountain", "Plains"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch9"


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
	assert_true(_line_read("Daemogoth Woe-Eater", "When you sacrifice"), "When you sacrifice ~")
	assert_true(_line_read("Veteran Guardmouse", "becomes the target"), "Valiant")
	assert_true(_line_read("Sword of Fire and Ice", "protection from red and from blue"), "two protections")
	assert_true(_line_read("Erebos, God of the Dead", "devotion to black"), "devotion")
	assert_true(_line_read("The Howling Abomination", "becomes the target of a spell"), "target of a spell")


func test_sacrificing_it_triggers_its_own_ability() -> void:
	var engine := _engine()
	var eater := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Daemogoth Woe-Eater")
	var life := Play.life(engine, 0)
	var hand := Play.hand(engine, 0)
	eater.marks["sacrificed"] = true
	engine.state.zones.move(eater.object_id, EngineEnums.ZoneId.GRAVEYARD)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), life + 2, "gained 2 life")
	assert_eq(Play.hand(engine, 0), hand + 1, "drew a card")


func test_sword_gives_two_protections() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var sword := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Sword of Fire and Ice")
	sword.attached_to = bears.object_id
	assert_true(engine.has_keyword(bears, "Protection from red"), "from red")
	assert_true(engine.has_keyword(bears, "Protection from blue"), "and from blue")
	assert_eq(engine.power_of(bears), 4, "+2/+2")


func test_god_is_not_a_creature_without_devotion() -> void:
	var engine := _engine()
	var erebos := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Erebos, God of the Dead")
	assert_false(engine.is_creature_now(erebos), "devotion to black is 1")


func test_valiant_when_you_target_it() -> void:
	var engine := _engine()
	var mouse := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Veteran Guardmouse")
	Play.lands(engine, db, 0, "Forest", 1)
	var growth := _put(engine, 0, EngineEnums.ZoneId.HAND, "Giant Growth")
	var p0 := engine.power_of(mouse)
	assert_true(Play.cast(engine, 0, growth, [mouse.object_id]).ok)
	Play.resolve(engine)
	assert_eq(engine.power_of(mouse), p0 + 3 + 1, "+3 from Giant Growth and +1 from valiant")
	assert_true(engine.has_keyword(mouse, "First strike"), "and first strike")


func test_targeted_by_a_spell_grows() -> void:
	var engine := _engine()
	var abom := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "The Howling Abomination")
	Play.lands(engine, db, 0, "Mountain", 1)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	var life := Play.life(engine, 0)
	assert_true(Play.cast(engine, 0, bolt, [abom.object_id]).ok)
	assert_eq((engine.state.stack as MagicStack).size(), 2, "the Bolt and one trigger: %s" % str((engine.state.stack as MagicStack).entries.map(func(e: StackEntry) -> String: return "%d:%d src%d ab%s" % [e.stack_id, e.kind, e.source_id, str(e.ability_id)])))
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), life - 2, "it dealt 2 damage to each of its controller's opponents (life %d -> %d, abomination %s, log: %s)" % [life, Play.life(engine, 0), str(Play.on_battlefield(engine, 1, "The Howling Abomination") != null), _notes(engine)])


func _notes(engine: RulesEngine) -> String:
	var out: PackedStringArray = []
	for ev in engine.state.log.since(0):
		var e := ev as GameEvent
		if e != null and e.type == EngineEnums.EventType.NOTE:
			out.append(str(e.payload.get("text", "")))
	return " | ".join(out)