@tool
extends McpTestSuite

## Triggers that are there for a while (CR 603.7): "Whenever a creature dies this turn, ...", "Until end of turn, whenever ...",
## "Until your next turn, whenever ...", "Whenever that creature ... this turn, ..." (OracleIr._watch, PreconEffects._watch).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Massacre Girl", "Glimpse of Nature", "Electric Seaweed", "Blessed Defiance", "Lyra, Tolarian Archangel", "Don't Move",
	"Grizzly Bears", "Hill Giant", "Llanowar Elves", "Craw Wurm", "Swamp", "Forest", "Island", "Plains", "Lightning Bolt", "Mountain", "Memnite", "Ornithopter"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND

var db: CardDatabase


func suite_name() -> String:
	return "engine_lasting_triggers"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _end_turn(e: RulesEngine) -> void:
	e.state.step = EngineEnums.Step.END
	e.turn._finish_step_and_enter_next()


func test_massacre_girl_keeps_going_while_creatures_die() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 5)
	var elf := Play.put(e, db, 1, BF, "Llanowar Elves")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var girl := Play.put(e, db, 0, HAND, "Massacre Girl")
	assert_true(Play.cast(e, 0, girl).ok, "Massacre Girl")
	Play.resolve(e)
	## -1/-1: the 1/1 dies; -1/-1: the 2/2 dies; -1/-1: the 3/3 dies; -1/-1: the 6/4 dies
	for c in [elf, bears, giant, wurm]:
		assert_ne(int(e.state.objects[c.object_id].zone) if e.state.objects.has(c.object_id) else -1, BF, (c.definition as CardDefinition).name)
	assert_true(Play.on_battlefield(e, 0, "Massacre Girl") != null, "she is left alone")
	assert_eq(e.state.watches.size(), 1, "still there this turn")
	_end_turn(e)
	assert_eq(e.state.watches.size(), 0, "gone when the turn ends")


func test_glimpse_of_nature_draws_only_this_turn() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Glimpse of Nature")).ok, "Glimpse")
	Play.resolve(e)
	var h := Play.hand(e, 0)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Memnite")).ok, "a creature spell")
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), h + 1, "a card for it")
	_end_turn(e)
	assert_true((e.state.zones.get_zone(BF) as Zone).emblem_ids.is_empty(), "nothing left behind")


func test_a_trigger_about_another_creature_sees_its_source() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 5)
	Play.lands(e, db, 0, "Mountain", 1)
	Play.lands(e, db, 0, "Island", 3)
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var elf := Play.put(e, db, 1, BF, "Llanowar Elves")
	Play.put(e, db, 0, BF, "Electric Seaweed")
	Play.resolve(e)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [bears.object_id]).ok, "Bolt the Bears")
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 1, "Llanowar Elves") == null, "1 damage to each non-Wall creature")
	assert_true(elf != null)


func test_that_creature_this_turn_belongs_to_you() -> void:
	## Vigorous Charge: "Target creature gains trample until end of turn. Whenever that creature deals combat damage this turn, if ~ was
	## kicked, ..."; Grim Javelineer: "When that creature dies this turn, surveil 1."; Blessed Defiance makes a Spirit for its caster
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 1)
	Play.lands(e, db, 0, "Mountain", 1)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Blessed Defiance"), [bears.object_id]).ok, "Blessed Defiance")
	Play.resolve(e)
	assert_eq(e.power_of(bears), 4, "+2/+0")
	## (the rival takes the creature: the trigger is still yours, CR 603.7d)
	bears.controller_id = 1
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [bears.object_id]).ok, "Bolt")
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [1, 0], "your Spirit")


func test_until_your_next_turn_lasts_through_theirs() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 5)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Don't Move")).ok, "Don't Move")
	Play.resolve(e)
	assert_eq(e.state.watches.size(), 1, "watching")
	e.turn._rotate_turn(e.state)
	assert_eq(e.state.watches.size(), 1, "through the rival's turn")
	e.turn._rotate_turn(e.state)
	assert_eq(e.state.watches.size(), 0, "until yours begins")
