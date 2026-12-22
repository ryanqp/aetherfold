@tool
extends McpTestSuite

## Fifty-third group of December 2026 wordings, played with real catalog cards: "When ~ enters, create a 1/1 ... token, then attach
## ~ to it" (ATTACH created: Ancestral Blade, Headsplitter) and "create a number of ... tokens equal to your devotion to white / the
## number of opponents you have" (Evangel of Heliod, Company Commander: the OPPONENTS amount).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Ancestral Blade", "Headsplitter", "Evangel of Heliod", "Company Commander", "Plains", "Island", "Swamp",
	"Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch53"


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


func _tokens(engine: RulesEngine) -> Array:
	var out: Array = []
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.is_token and o.controller_id == 0:
			out.append(o)
	return out


func test_lines_are_read() -> void:
	assert_false(_line_unread("Ancestral Blade", "attach ~ to it"), "Ancestral Blade")
	assert_false(_line_unread("Headsplitter", "attach ~ to it"), "Headsplitter")
	assert_false(_line_unread("Evangel of Heliod", "devotion to white"), "Evangel of Heliod")
	assert_false(_line_unread("Company Commander", "opponents you have"), "Company Commander")


func test_ancestral_blade_equips_its_soldier() -> void:
	var engine := Play.new_game(db)
	var blade := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Ancestral Blade")
	Play.resolve(engine)
	var toks := _tokens(engine)
	assert_eq(toks.size(), 1, "a Soldier")
	if toks.size() == 1:
		var soldier: GameObject = toks[0]
		assert_eq(blade.attached_to, soldier.object_id, "the Blade is attached to it")
		assert_eq(engine.power_of(soldier), 2, "1/1 + Equipped creature gets +1/+1")


func test_headsplitter_equips_its_assassin() -> void:
	var engine := Play.new_game(db)
	var axe := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Headsplitter")
	Play.resolve(engine)
	var toks := _tokens(engine)
	assert_eq(toks.size(), 1, "an Assassin")
	if toks.size() == 1:
		assert_eq(axe.attached_to, (toks[0] as GameObject).object_id, "attached")


func test_evangel_counts_devotion() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Evangel of Heliod")
	Play.resolve(engine)
	assert_eq(_tokens(engine).size(), 2, "{4}{W}{W}: devotion to white 2, two Soldiers")


func test_company_commander_counts_opponents() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Company Commander")
	Play.resolve(engine)
	assert_eq(_tokens(engine).size(), 1, "one opponent: one Soldier")
