@tool
extends McpTestSuite

## Sixty-sixth group of December 2026 wordings, played with real catalog cards: "As long as <condition>, ~ can attack as though it
## didn't have defender." (CR 702.3b; static attack_despite_defender_self, RulesEngine._defender_ignored) - Pillar of War
## ("is enchanted"), Novice Knight ("is enchanted or equipped"), Demon Wall ("has a counter on it": any kind) and Skyclave Sentinel
## ("has a +1/+1 counter on it").

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Pillar of War", "Novice Knight", "Demon Wall", "Skyclave Sentinel", "Holy Strength", "Bonesplitter", "Plains",
	"Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch66"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _line_unread(card_name: String, fragment: String) -> bool:
	var def := db.definition_for(card_name)
	if def == null:
		return true
	for st in db.line_status(def):
		if str(st.line).contains(fragment) and not bool(st.read):
			return true
	return false


## The creature on the battlefield since before this turn, so only defender can keep it home.
func _ready_creature(engine: RulesEngine, card_name: String) -> GameObject:
	var o := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, card_name)
	o.summoned_this_turn = false
	return o


func _can_attack(engine: RulesEngine, o: GameObject) -> bool:
	return engine.legal_attacker_ids(0).has(o.object_id)


func _attach(engine: RulesEngine, card_name: String, to: GameObject) -> GameObject:
	var a := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, card_name)
	a.attached_to = to.object_id
	return a


func test_lines_are_read() -> void:
	for n in ["Pillar of War", "Novice Knight", "Demon Wall", "Skyclave Sentinel"]:
		assert_false(_line_unread(n, "didn't have defender"), n)


func test_pillar_of_war_needs_an_aura() -> void:
	var engine := Play.new_game(db)
	var pillar := _ready_creature(engine, "Pillar of War")
	assert_false(_can_attack(engine, pillar), "defender")
	_attach(engine, "Bonesplitter", pillar)
	assert_false(_can_attack(engine, pillar), "an Equipment doesn't enchant it")
	_attach(engine, "Holy Strength", pillar)
	assert_true(_can_attack(engine, pillar), "enchanted: it can attack")
	assert_true(engine.has_keyword(pillar, "Defender"), "it still has defender")


func test_novice_knight_takes_either() -> void:
	var engine := Play.new_game(db)
	var knight := _ready_creature(engine, "Novice Knight")
	assert_false(_can_attack(engine, knight), "defender")
	var axe := _attach(engine, "Bonesplitter", knight)
	assert_true(_can_attack(engine, knight), "equipped")
	axe.attached_to = 0
	assert_false(_can_attack(engine, knight), "unattached again")
	_attach(engine, "Holy Strength", knight)
	assert_true(_can_attack(engine, knight), "enchanted")


func test_demon_wall_any_counter() -> void:
	var engine := Play.new_game(db)
	var wall := _ready_creature(engine, "Demon Wall")
	assert_false(_can_attack(engine, wall), "no counters")
	wall.counters["charge"] = 1
	assert_true(_can_attack(engine, wall), "a counter of any kind")
	wall.counters["charge"] = 0
	assert_false(_can_attack(engine, wall), "the last one removed")


func test_skyclave_sentinel_plus_one_counter_only() -> void:
	var engine := Play.new_game(db)
	var sentinel := _ready_creature(engine, "Skyclave Sentinel")
	sentinel.counters["charge"] = 1
	assert_false(_can_attack(engine, sentinel), "another kind of counter doesn't count")
	sentinel.counters["+1/+1"] = 1
	assert_true(_can_attack(engine, sentinel), "a +1/+1 counter does")
