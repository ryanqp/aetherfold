@tool
extends McpTestSuite

## Sixty-third group of December 2026 wordings, played with real catalog cards, at the beginning of combat on your turn: "target
## Elf you control gains trample and gets +X/+X until end of turn, where X is the number of Forests you control" (Mirkwood
## Channeler: gains before gets), "you may have target Vampire get +2/+0 until end of turn" (Anointed Deacon: a MAY), "put X +1/+1
## counters on target creature you control, where X is one plus the amount of life you gained this turn" (Sickbay: "N plus") and
## "up to one target creature gains first strike and vigilance until end of turn" (Wild Pack Squad).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Mirkwood Channeler", "Anointed Deacon", "Sickbay", "Wild Pack Squad", "Grizzly Bears", "Plains", "Island",
	"Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch63"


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


func _to_combat(engine: RulesEngine) -> void:
	engine.state.phase = EngineEnums.Phase.MAIN_1
	engine.state.step = EngineEnums.Step.PRECOMBAT_MAIN
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)


func test_lines_are_read() -> void:
	assert_false(_line_unread("Mirkwood Channeler", "gains trample and gets"), "Mirkwood Channeler")
	assert_false(_line_unread("Anointed Deacon", "you may have target Vampire"), "Anointed Deacon")
	assert_false(_line_unread("Sickbay", "one plus the amount"), "Sickbay")
	assert_false(_line_unread("Wild Pack Squad", "up to one target creature"), "Wild Pack Squad")


func test_mirkwood_channeler_counts_forests() -> void:
	var engine := Play.new_game(db)
	var elf := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Mirkwood Channeler")
	Play.lands(engine, db, 0, "Forest", 3)
	_to_combat(engine)
	var snap: Dictionary = engine.layers.snapshot(engine.state, elf)
	assert_eq(int(snap.power), 6, "3 + three Forests")
	assert_true(engine.has_keyword(elf, "Trample"), "trample")


func test_anointed_deacon_pumps_a_vampire() -> void:
	var engine := Play.new_game(db)
	var deacon := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Anointed Deacon")
	_to_combat(engine)
	assert_eq(int(engine.layers.snapshot(engine.state, deacon).power), 5, "3 + 2 (itself, the only Vampire)")


func test_sickbay_one_plus_life_gained() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Sickbay")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.resolve(engine)
	## (the Bears entering: Sickbay's "you gain 1 life")
	_to_combat(engine)
	var now: GameObject = engine.state.objects.get(bears.object_id)
	assert_eq(int(now.counters.get("+1/+1", 0)), 2, "one plus the 1 life gained this turn")


func test_wild_pack_squad() -> void:
	var engine := Play.new_game(db)
	var squad := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Wild Pack Squad")
	_to_combat(engine)
	assert_true(engine.has_keyword(squad, "First strike"), "first strike")
	assert_true(engine.has_keyword(squad, "Vigilance"), "vigilance")
