@tool
extends McpTestSuite

## Auras, Equipment and what they are on (CR 301.5, 303.4, 701.3), on real cards.

const Play := preload("res://tests/engine/catalog_play.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND
const LIB := EngineEnums.ZoneId.LIBRARY
const EXILE := EngineEnums.ZoneId.EXILE

const CARDS := ["Briar Shield", "Phantom Wings", "Thrull Retainer", "Wings of Hubris", "Coils of the Medusa", "Manacles of Decay",
	"Riders of the Mark", "Nadier, Agent of the Duskenel", "Termagant Swarm"]
const BODIES := ["Myriad Construct", "Grizzly Bears", "Serra Angel", "Raging Goblin", "Wall of Wood", "Forest", "Plains", "Swamp", "Mountain", "Island", "Lightning Bolt"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_attach"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _on(e: RulesEngine, pid: int, name: String, host: GameObject) -> GameObject:
	var o := Play.put(e, db, pid, BF, name)
	o.attached_to = host.object_id
	return o


func _use(e: RulesEngine, pid: int, obj: GameObject, targets: Array = [], which: int = 0) -> void:
	var done := Play.activate(e, pid, obj, Play.ability(obj, &"ACTIVATED", which), targets)
	assert_true(done.ok, done.error)
	Play.resolve(e)


func test_all_read() -> void:
	for n in CARDS:
		var def := db.definition_for(n)
		assert_true(def != null, n)
		assert_eq(db.unread_lines(def), [], n)


func test_sacrificing_it_still_reaches_the_creature_it_was_on() -> void:
	var e := Play.new_game(db)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_use(e, 0, _on(e, 0, "Briar Shield", bear))
	assert_eq(e.power_of(bear), 5, "Briar Shield")
	_use(e, 0, _on(e, 0, "Thrull Retainer", bear))
	assert_eq(bear.regen_shields, 1, "Thrull Retainer")
	Play.lands(e, db, 0, "Island", 1)
	_use(e, 0, _on(e, 0, "Phantom Wings", bear))
	assert_eq(Play.count_in(e, HAND, 0, "Grizzly Bears"), 1, "Phantom Wings")


func test_wings_of_hubris_costs_the_creature() -> void:
	var e := Play.new_game(db)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var other := Play.put(e, db, 0, BF, "Raging Goblin")
	_on(e, 0, "Briar Shield", other)
	_use(e, 0, _on(e, 0, "Wings of Hubris", bear))
	assert_true(e.has_keyword(bear, "Unblockable"))
	assert_false(e.has_keyword(other, "Unblockable"))
	e.state.step = EngineEnums.Step.END
	e.triggers._on_step_begin(e, EngineEnums.Step.END, 0)
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 0, "Grizzly Bears"), 1, "it is the creature that is sacrificed")


func test_enchanted_creature_is_the_one_it_is_on() -> void:
	var e := Play.new_game(db)
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var other := Play.put(e, db, 1, BF, "Serra Angel")
	_on(e, 1, "Briar Shield", other)
	Play.lands(e, db, 0, "Mountain", 1)
	_use(e, 0, _on(e, 0, "Manacles of Decay", bear), [], 1)
	assert_true(e.has_keyword(bear, "Can't block"))
	assert_false(e.has_keyword(other, "Can't block"), "enchanted by something else")


func test_power_counts_as_it_was_when_the_creature_left() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 1, "Mountain", 3)
	var swarm := Play.put(e, db, 0, BF, "Termagant Swarm")
	e.add_counters(swarm, "+1/+1", 3)
	e.destroy_permanent(swarm)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 3, "Termagant Swarm: dies with power 3")
	var nadier := Play.put(e, db, 0, BF, "Nadier, Agent of the Duskenel")
	e.add_counters(nadier, "+1/+1", 1)
	e.state.zones.move(nadier.object_id, HAND, 0)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 7, "Nadier leaves with power 4")
	var myriad := Play.put(e, db, 0, BF, "Myriad Construct")
	e.add_counters(myriad, "+1/+1", 1)
	e.priority.give(e.state, 1)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Lightning Bolt"), [myriad.object_id]).ok)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 12, "Myriad Construct is sacrificed with power 5")


func test_riders_of_the_mark_brings_soldiers_for_its_toughness() -> void:
	var e := Play.new_game(db)
	var riders := Play.put(e, db, 0, BF, "Riders of the Mark")
	e.add_counters(riders, "+1/+1", 1)
	riders.attacked_turn = e.state.turn_number
	e.state.step = EngineEnums.Step.END
	e.triggers._on_step_begin(e, EngineEnums.Step.END, 0)
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Riders of the Mark"), 1)
	assert_eq(Play.tokens(e, 0), 5, "toughness 5 as it left")
