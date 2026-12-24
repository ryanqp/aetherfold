@tool
extends McpTestSuite

## Real cards that prevent damage, prevent part of it, move it to something else or change how much it is (CR 615, 614.9), read by ShieldWords and
## done by Shields and DamageMods.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND

const CARDS := ["Phantom Centaur", "Protean Hydra", "Swans of Bryn Argoll", "Deflecting Palm", "Pariah", "Palisade Giant", "Harm's Way", "Nomads en-Kor",
	"Guardian Seraph", "Daunting Defender", "Temple Altisaur", "Dawn Elemental", "Vigor", "Inkshield", "Soul-Scar Mage", "Szadek, Lord of Secrets", "Remedy",
	"Treacherous Link", "Benevolent Unicorn", "Divine Presence", "Ghosts of the Innocent", "Urza's Armor", "Circle of Protection: Red", "Samite Ministration",
	"Phyrexian Hydra", "Test of Faith", "Veteran Bodyguard", "Combust", "Excruciator", "Awe Strike"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Memnite", "Lightning Bolt", "Shock", "Lava Axe", "Pyroclasm", "Raptor Hatchling", "White Knight", "Craw Wurm",
	"Holy Day", "Plains", "Island", "Mountain", "Forest", "Swamp", "Furnace of Rath"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_shields"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _game() -> RulesEngine:
	var e := Play.new_game(db)
	for pid in 2:
		for n in ["Forest", "Plains", "Swamp", "Mountain", "Island"]:
			Play.lands(e, db, pid, n, 4)
	return e


func _seat(pid: int) -> int:
	return TargetingManager.encode_player(pid)


func _cast(e: RulesEngine, pid: int, name: String, targets: Array = [], extra: Dictionary = {}) -> void:
	var done := Play.cast(e, pid, Play.put(e, db, pid, HAND, name), targets, extra)
	assert_true(done.ok, "%s: %s" % [name, done.error])
	Play.resolve(e)


## The opponent answers with an instant on your turn.
func _answer(e: RulesEngine, name: String, targets: Array = []) -> void:
	e.submit(Fixtures.pass_priority(0))
	var done := Play.cast(e, 1, Play.put(e, db, 1, HAND, name), targets)
	assert_true(done.ok, "%s: %s" % [name, done.error])
	Play.resolve(e)


## (a creature that died is a new object, CR 400.7)
func _there(e: RulesEngine, o: GameObject) -> bool:
	return (e.state.zones.get_zone(BF) as Zone).object_ids.has(o.object_id)


func _size(e: RulesEngine, o: GameObject) -> String:
	var ch := e.layers.snapshot(e.state, o)
	return "%d/%d" % [ch.power, ch.toughness]


func test_all_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


## "Prevent that damage. Remove a +1/+1 counter": one counter each time, however much it was; two sources at once are still one time.
func test_phantom_counters() -> void:
	var e := _game()
	var p := Play.put(e, db, 1, BF, "Phantom Centaur")
	Play.resolve(e)
	assert_eq(_size(e, p), "5/3")
	_cast(e, 0, "Lightning Bolt", [p.object_id])
	assert_eq(_size(e, p), "4/2", "one counter for three damage")
	assert_eq(p.damage_marked, 0)
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	e.state.active_player_id = 0
	assert_eq(Play.combat(e, [a, b], {a: p}), "")
	assert_eq(int(p.counters.get("+1/+1", 0)), 1, "one more in combat")
	assert_eq(Play.life(e, 1), 37)


func test_as_many_counters() -> void:
	var e := _game()
	var h := Play.put(e, db, 1, BF, "Protean Hydra")
	h.counters["+1/+1"] = 5
	_cast(e, 0, "Lightning Bolt", [h.object_id])
	assert_eq(int(h.counters.get("+1/+1", 0)), 2, "three damage, three counters")
	var x := Play.put(e, db, 1, BF, "Phyrexian Hydra")
	_cast(e, 0, "Lightning Bolt", [x.object_id])
	assert_eq(int(x.counters.get("-1/-1", 0)), 3)
	assert_eq(_size(e, x), "4/4")


func test_source_controller_draws() -> void:
	var e := _game()
	var s := Play.put(e, db, 1, BF, "Swans of Bryn Argoll")
	var had := Play.hand(e, 0)
	_cast(e, 0, "Lightning Bolt", [s.object_id])
	assert_eq(Play.hand(e, 0), had + 3, "whoever cast the Bolt draws three")
	assert_true(_there(e, s))


func test_palm_sends_it_back() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Craw Wurm")
	_answer_in_combat(e, a, "Deflecting Palm")
	assert_eq(Play.life(e, 1), 40, "none of it reached them")
	assert_eq(Play.life(e, 0), 34, "all six came back")


func _answer_in_combat(e: RulesEngine, a: GameObject, name: String, targets: Array = []) -> void:
	assert_eq(Play.combat(e, [a], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	_answer(e, name, targets)
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)


func test_moved_to_a_creature() -> void:
	var e := _game()
	var b := Play.put(e, db, 0, BF, "Craw Wurm")
	_cast(e, 0, "Pariah", [b.object_id])
	_cast(e, 0, "Lightning Bolt", [_seat(0)])
	assert_eq(Play.life(e, 0), 40)
	assert_eq(b.damage_marked, 3, "the creature took it")
	var e2 := _game()
	var g := Play.put(e2, db, 1, BF, "Palisade Giant")
	var bear := Play.put(e2, db, 1, BF, "Grizzly Bears")
	_cast(e2, 0, "Shock", [bear.object_id])
	_cast(e2, 0, "Lightning Bolt", [_seat(1)])
	assert_true(_there(e2, bear))
	assert_eq(Play.life(e2, 1), 40)
	assert_eq(g.damage_marked, 5, "both went to the Giant")


## "to enchanted creature is dealt to its controller instead": the enchanted creature's controller, whoever dealt it.
func test_moved_to_its_controller() -> void:
	var e := _game()
	var b := Play.put(e, db, 1, BF, "Grizzly Bears")
	_cast(e, 0, "Treacherous Link", [b.object_id])
	_cast(e, 0, "Lightning Bolt", [b.object_id])
	assert_true(_there(e, b))
	assert_eq(Play.life(e, 1), 37)
	assert_eq(Play.life(e, 0), 40)


func test_harms_way() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Craw Wurm")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_answer_in_combat(e, a, "Harm's Way", [bear.object_id])
	assert_eq(Play.life(e, 1), 36, "two of six were moved")
	assert_false(_there(e, bear), "the Bears died of it")


func test_en_kor() -> void:
	var e := _game()
	var n := Play.put(e, db, 0, BF, "Nomads en-Kor")
	var w := Play.put(e, db, 0, BF, "Craw Wurm")
	for i in 3:
		assert_true(Play.activate(e, 0, n, Play.ability(n), [w.object_id]).ok)
		Play.resolve(e)
	_cast(e, 0, "Lightning Bolt", [n.object_id])
	assert_true(_there(e, n))
	assert_eq(w.damage_marked, 3, "one point each time it was used")


## "Prevent 1 of that damage" / "all but 1"
func test_part_of_it() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Guardian Seraph")
	Play.put(e, db, 1, BF, "Urza's Armor")
	_cast(e, 0, "Lightning Bolt", [_seat(1)])
	assert_eq(Play.life(e, 1), 39, "one less from each")
	var c := Play.put(e, db, 1, BF, "Daunting Defender")
	_cast(e, 0, "Lightning Bolt", [c.object_id])
	assert_eq(c.damage_marked, 2)
	Play.put(e, db, 1, BF, "Temple Altisaur")
	var d := Play.put(e, db, 1, BF, "Raptor Hatchling")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	d.counters["+1/+1"] = 1
	_cast(e, 0, "Lightning Bolt", [d.object_id])
	assert_eq(d.damage_marked, 1, "all but one")


func test_vigor() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Vigor")
	var b := Play.put(e, db, 1, BF, "Grizzly Bears")
	_cast(e, 0, "Lightning Bolt", [b.object_id])
	assert_eq(_size(e, b), "5/5")
	assert_eq(b.damage_marked, 0)


func test_inkshield() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Craw Wurm")
	_answer_in_combat(e, a, "Inkshield")
	assert_eq(Play.life(e, 1), 40)
	assert_eq(Play.tokens(e, 1), 6)


func test_counters_instead_of_damage() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Soul-Scar Mage")
	var w := Play.put(e, db, 1, BF, "Craw Wurm")
	_cast(e, 0, "Lightning Bolt", [w.object_id])
	assert_eq(w.damage_marked, 0)
	assert_eq(_size(e, w), "3/1")
	_cast(e, 0, "Lightning Bolt", [_seat(1)])
	assert_eq(Play.life(e, 1), 37, "players still take damage")


func test_szadek() -> void:
	var e := _game()
	var s := Play.put(e, db, 0, BF, "Szadek, Lord of Secrets")
	var lib: int = e.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, 1).object_ids.size()
	assert_eq(Play.combat(e, [s]), "")
	assert_eq(Play.life(e, 1), 40)
	assert_eq(_size(e, s), "10/10")
	assert_eq(e.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, 1).object_ids.size(), lib - 5)


func test_minus_half_and_set() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Benevolent Unicorn")
	_cast(e, 0, "Lightning Bolt", [_seat(1)])
	assert_eq(Play.life(e, 1), 38, "one less")
	Play.put(e, db, 1, BF, "Ghosts of the Innocent")
	_cast(e, 0, "Lightning Bolt", [_seat(1)])
	assert_eq(Play.life(e, 1), 38, "half of three, rounded down, less one is none (whoever is dealt it chooses the order)")
	var e2 := _game()
	Play.put(e2, db, 1, BF, "Divine Presence")
	_cast(e2, 0, "Lava Axe", [_seat(1)])
	assert_eq(Play.life(e2, 1), 37, "five becomes three")
	_cast(e2, 0, "Shock", [_seat(1)])
	assert_eq(Play.life(e2, 1), 35, "two stays two")


## A source of your choice: a person is asked, and only that source is stopped.
func test_a_source_of_your_choice() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	var asked := [0]
	var done := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Samite Ministration"))
	assert_true(done.ok, done.error)
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		asked[0] += 1
		for c in d.candidates:
			if int(c) == wurm.object_id:
				return c
		return false)
	assert_eq(asked[0], 1)
	assert_eq(e.apply_prevention(null, 0, 6, wurm.object_id), 0)
	assert_eq(e.apply_prevention(null, 0, 2, bear.object_id), 2, "the other creature isn't stopped")


func test_circle_only_stops_its_color_once() -> void:
	var e := _game()
	var cop := Play.put(e, db, 1, BF, "Circle of Protection: Red")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [_seat(1)]).ok)
	e.submit(Fixtures.pass_priority(0))
	assert_true(Play.activate(e, 1, cop, Play.ability(cop)).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 40)
	_cast(e, 0, "Lightning Bolt", [_seat(1)])
	assert_eq(Play.life(e, 1), 37, "the next one gets through")


func test_faith_and_awe() -> void:
	var e := _game()
	var b := Play.put(e, db, 0, BF, "Grizzly Bears")
	_cast(e, 0, "Test of Faith", [b.object_id])
	_cast(e, 0, "Shock", [b.object_id])
	assert_eq(_size(e, b), "4/4", "two prevented, two counters")
	_cast(e, 0, "Lightning Bolt", [b.object_id])
	assert_eq(_size(e, b), "5/5", "one more, two get through")
	assert_eq(b.damage_marked, 2)
	var a := Play.put(e, db, 0, BF, "Craw Wurm")
	_answer_in_combat(e, a, "Awe Strike", [a.object_id])
	assert_eq(Play.life(e, 1), 46)


func test_bodyguard() -> void:
	var e := _game()
	var g := Play.put(e, db, 1, BF, "Veteran Bodyguard")
	var a := Play.put(e, db, 0, BF, "Hill Giant")
	assert_eq(Play.combat(e, [a]), "")
	assert_eq(Play.life(e, 1), 40)
	assert_eq(g.damage_marked, 3)


func test_cant_be_prevented() -> void:
	var e := _game()
	var k := Play.put(e, db, 1, BF, "White Knight")
	Play.put(e, db, 1, BF, "Palisade Giant")
	_cast(e, 0, "Combust", [k.object_id])
	assert_true(_there(e, k), "moving damage isn't preventing it")
	var x := Play.put(e, db, 0, BF, "Excruciator")
	_cast(e, 0, "Holy Day")
	assert_eq(Play.combat(e, [x], {x: k}), "")
	assert_eq(k.damage_marked, 0, "the Giant takes it")
	var e2 := _game()
	var x2 := Play.put(e2, db, 0, BF, "Excruciator")
	_cast(e2, 0, "Holy Day")
	assert_eq(Play.combat(e2, [x2]), "")
	assert_eq(Play.life(e2, 1), 33, "Holy Day doesn't stop Excruciator")
	var e3 := _game()
	var d := Play.put(e3, db, 1, BF, "Dawn Elemental")
	_cast(e3, 0, "Lightning Bolt", [d.object_id])
	assert_true(_there(e3, d))
	_cast(e3, 0, "Combust", [d.object_id])
	assert_false(_there(e3, d), "Combust can't be prevented")


## "Whenever a +1/+1 counter is removed": once for each, however it went; the counters come at the next end step.
func test_hydra_grows_back() -> void:
	var e := _game()
	var h := Play.put(e, db, 1, BF, "Protean Hydra")
	h.counters["+1/+1"] = 5
	Play.resolve(e)
	_cast(e, 0, "Lightning Bolt", [h.object_id])
	assert_eq(int(h.counters.get("+1/+1", 0)), 2)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(int(h.counters.get("+1/+1", 0)), 8, "two for each of the three")
