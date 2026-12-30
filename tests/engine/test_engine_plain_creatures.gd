@tool
extends McpTestSuite
## Creatures with no abilities, and what a cost used up ("if a Saproling was sacrificed this way").

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Muraganda Petroglyphs", "Ruxa, Patient Professor", "Jasmine Boreal of the Seven", "Siege Behemoth", "Proud Wildbonder", "Thallid Omnivore",
	"Boneyard Desecrator", "Keldon Battlewagon", "Impelled Giant", "Arid Archway"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Serra Angel", "Craw Wurm", "Saproling Migration", "Jump", "Forest", "Island", "Plains", "Swamp", "Goblin Piker", "Colossal Dreadmaw", "Darksteel Ingot", "Desert"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND

var db


func suite_name() -> String:
	return "engine_plain_creatures"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


func test_petroglyphs_grow_plain_creatures_only() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Muraganda Petroglyphs")
	var bears = Play.put(e, db, 0, BF, "Grizzly Bears")
	var angel = Play.put(e, db, 1, BF, "Serra Angel")
	Play.resolve(e)
	assert_eq(e.power_of(bears), 4)
	assert_eq(e.power_of(angel), 4, "it has flying")
	## (given flying, it has an ability)
	Play.lands(e, db, 0, "Island", 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Jump"), [bears.object_id]).ok)
	Play.resolve(e)
	assert_true(e.has_keyword(bears, "Flying"))
	assert_eq(e.power_of(bears), 2, "no longer plain")


func test_ruxa_plain_creatures_hit_past_blockers() -> void:
	var e = Play.new_game(db)
	e.interactive_seats = [0]
	Play.put(e, db, 0, BF, "Ruxa, Patient Professor")
	var bears = Play.put(e, db, 0, BF, "Grizzly Bears")
	var wall = Play.put(e, db, 1, BF, "Hill Giant")
	Play.resolve(e, func(_d): return false)
	assert_eq(e.power_of(bears), 3, "+1/+1, and the rule about its damage isn't an ability")
	var life: int = e.state.players[1].life
	assert_eq(Play.combat(e, [bears], {bears: wall}, EngineEnums.Step.END_COMBAT, func(_d): return true), "")
	assert_eq(e.state.players[1].life, life - 3)


func test_jasmine_only_plain_blockers() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Jasmine Boreal of the Seven")
	var bears = Play.put(e, db, 0, BF, "Grizzly Bears")
	var angel = Play.put(e, db, 1, BF, "Serra Angel")
	var giant = Play.put(e, db, 1, BF, "Hill Giant")
	Play.resolve(e)
	assert_false(e.can_block_attacker(angel.object_id, bears.object_id), "it has abilities")
	assert_true(e.can_block_attacker(giant.object_id, bears.object_id))


func test_omnivore_likes_saprolings() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 4)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Saproling Migration")).ok)
	Play.resolve(e)
	var beast = Play.put(e, db, 0, BF, "Thallid Omnivore")
	var bears = Play.put(e, db, 0, BF, "Grizzly Bears")
	var life: int = e.state.players[0].life
	var sap := 0
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		if e.state.objects[id].is_token:
			sap = id
	assert_true(Play.activate(e, 0, beast, Play.ability(beast, &"ACTIVATED"), [], {"cost_picks": {"1": [bears.object_id]}}).ok)
	Play.resolve(e)
	assert_eq(e.power_of(beast), 5)
	assert_eq(e.state.players[0].life, life, "a Bear is no Saproling")
	assert_true(Play.activate(e, 0, beast, Play.ability(beast, &"ACTIVATED"), [], {"cost_picks": {"1": [sap]}}).ok)
	Play.resolve(e)
	assert_eq(e.state.players[0].life, life + 2)


func test_battlewagon_grows_by_the_tapped_creature() -> void:
	var e = Play.new_game(db)
	var wagon = Play.put(e, db, 0, BF, "Keldon Battlewagon")
	Play.put(e, db, 0, BF, "Craw Wurm")
	var bears = Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_true(Play.activate(e, 0, wagon, Play.ability(wagon, &"ACTIVATED"), [], {"cost_picks": {"0": [bears.object_id]}}).ok)
	assert_true(bears.tapped)
	Play.resolve(e)
	assert_eq(e.power_of(wagon), 2, "the Bear's power")


func test_behemoth_lets_everyone_past_while_it_attacks() -> void:
	var e = Play.new_game(db)
	e.interactive_seats = [0]
	var beast = Play.put(e, db, 0, BF, "Siege Behemoth")
	var bears = Play.put(e, db, 0, BF, "Grizzly Bears")
	var wall = Play.put(e, db, 1, BF, "Hill Giant")
	var life: int = e.state.players[1].life
	assert_eq(Play.combat(e, [beast, bears], {bears: wall}, EngineEnums.Step.END_COMBAT, func(_d): return true), "")
	assert_eq(e.state.players[1].life, life - 9, "7 and 2")


func test_archway_counts_another_desert_only() -> void:
	var e = Play.new_game(db)
	var arch = Play.put(e, db, 0, BF, "Arid Archway")
	Play.resolve(e)
	assert_eq(Play.on_battlefield(e, 0, "Arid Archway"), null, "the only land returns itself")
	assert_eq(e.state.pending_decision, null, "no surveil")
	assert_eq(Play.count_in(e, HAND, 0, "Arid Archway"), 1)
	assert_true(arch != null)
	e.interactive_seats = [0]
	Play.put(e, db, 0, BF, "Desert")
	Play.put(e, db, 0, BF, "Arid Archway")
	var asked := []
	Play.resolve(e, func(d):
		asked.append(d.prompt)
		for c in d.candidates:
			if e.state.objects.has(int(c)) and e.state.objects[int(c)].definition.name == "Desert":
				return c
		return true)
	assert_eq(Play.count_in(e, HAND, 0, "Desert"), 1)
	assert_true(asked.any(func(p): return str(p).to_lower().contains("surveil") or str(p).to_lower().contains("graveyard")), str(asked))
