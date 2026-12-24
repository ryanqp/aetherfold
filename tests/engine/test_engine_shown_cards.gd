@tool
extends McpTestSuite

## Real cards about the top cards of a library (PileWords reads them, PileEffects does them): look at or reveal N of them or go on until one turns up,
## then put some here and the rest there, by you, by an opponent or by their owner; piles; "if it's a land card / otherwise"; "if you do / don't".

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const LIB := EngineEnums.ZoneId.LIBRARY

const CARDS := ["Impromptu Raid", "Karn, Scion of Urza", "Consuming Aberration", "Genesis Wave", "Conspiracy Theorist", "Erratic Explosion", "Calibrated Blast", "Polymorph",
	"Divergent Transformations", "Inscribed Tablet", "Matter Reshaper", "Quest for Ula's Temple", "Paroxysm", "Write into Being", "The Celestial Toymaker", "Telling Time",
	"Goblin Guide", "Mind Funeral", "Spellshift", "Advice from the Fae", "Michelangelo's Technique", "Dihada, Binder of Wills", "Glint Weaver", "Elspeth Resplendent",
	"Gonti, Lord of Luxury", "Unexpected Results", "Preferred Selection", "Jet, Rebel Leader", "Duskmantle Seer"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Memnite", "Lightning Bolt", "Divination", "Craw Wurm", "Isamaru, Hound of Konda", "Healing Salve", "Forest", "Plains", "Swamp", "Mountain", "Island",
	"Wastes", "Shivan Dragon"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_shown_cards"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _game(top: Array = [], pid: int = 0) -> RulesEngine:
	var e := Play.new_game(db)
	_stack(e, pid, top)
	for n in ["Forest", "Plains", "Swamp", "Mountain", "Island", "Wastes"]:
		Play.lands(e, db, 0, n, 4)
	return e


## Puts these cards on top of a library, the first one on top.
func _stack(e: RulesEngine, pid: int, names: Array) -> void:
	var lib: Zone = e.state.zones.get_zone(LIB, pid)
	for i in range(names.size() - 1, -1, -1):
		var o := Play.put(e, db, pid, LIB, str(names[i]))
		lib.object_ids.erase(o.object_id)
		lib.object_ids.push_front(o.object_id)


func _cast(e: RulesEngine, name: String, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> void:
	var done := Play.cast(e, 0, Play.put(e, db, 0, HAND, name), targets, extra)
	assert_true(done.ok, "%s: %s" % [name, done.error])
	Play.resolve(e, answer)


## The loyalty ability with that cost.
func _loyalty(o: GameObject, cost: String) -> Ability:
	for a in (o.definition as CardDefinition).abilities:
		for c in (a as Ability).costs:
			if (c as AbilityCost).kind == &"LOYALTY" and str((c as AbilityCost).mana) == cost.trim_prefix("+"):
				return a
	return null


func _named(e: RulesEngine, id: Variant) -> String:
	var o: GameObject = e.state.objects.get(int(id)) if str(id).is_valid_int() else null
	return (o.definition as CardDefinition).name if o != null and o.definition is CardDefinition else ""


## Picks the cards of these names, one after the other, then stops; says yes to every question.
func _picks(e: RulesEngine, names: Array, yes: bool = true) -> Callable:
	var left := names.duplicate()
	return func(d: PlayerDecision) -> Variant:
		if d.kind == &"OPTIONAL_YES_NO":
			return yes
		for c in d.candidates:
			if not left.is_empty() and _named(e, c) == str(left[0]):
				left.pop_front()
				return c
		return false if d.optional else null


func _top(e: RulesEngine, pid: int, n: int) -> Array:
	return Array((e.state.zones.get_zone(LIB, pid) as Zone).object_ids).slice(0, n).map(func(id: int) -> String: return _named(e, id))


func _bottom(e: RulesEngine, pid: int, n: int) -> Array:
	return Array((e.state.zones.get_zone(LIB, pid) as Zone).object_ids).slice(-n).map(func(id: int) -> String: return _named(e, id))


func test_all_read() -> void:
	for n in CARDS:
		var def := db.definition_for(n)
		assert_true(def != null, "%s is in the catalog" % n)
		## (these have another line that isn't read yet)
		if not n in ["Karn, Scion of Urza", "Conspiracy Theorist", "Elspeth Resplendent", "Quest for Ula's Temple", "The Celestial Toymaker"]:
			assert_eq(Array(db.unread_lines(def)), [], "%s is read" % n)


func test_reveal_and_otherwise() -> void:
	var e := _game(["Forest", "Hill Giant"])
	var raid := Play.put(e, db, 0, BF, "Impromptu Raid")
	assert_true(Play.activate(e, 0, raid, Play.ability(raid)).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 0, "Forest"), 1, "not a creature: into the graveyard")
	assert_true(Play.activate(e, 0, raid, Play.ability(raid)).ok)
	Play.resolve(e)
	var giant := Play.on_battlefield(e, 0, "Hill Giant")
	assert_true(giant != null, "a creature: onto the battlefield")
	assert_true(e.has_keyword(giant, "Haste"))
	Play.to_step(e, EngineEnums.Step.CLEANUP if false else EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 0, "Hill Giant"), 1, "sacrificed at the next end step")
	assert_eq(Play.count_in(e, GY, 0, "Forest"), 1)


func test_opponent_chooses() -> void:
	var e := _game(["Hill Giant", "Forest"])
	var karn := Play.put(e, db, 0, BF, "Karn, Scion of Urza")
	karn.counters["loyalty"] = 5
	var hand := Play.hand(e, 0)
	assert_true(Play.activate(e, 0, karn, _loyalty(karn, "+1")).ok)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), hand + 1)
	var gone: Array = e.state.zones.get_zone(EXILE, 0).object_ids if e.state.zones.get_zone(EXILE, 0) != null else e.state.zones.get_zone(EXILE).object_ids
	assert_eq(gone.size(), 1)
	assert_eq(int((e.state.objects[int(gone[0])] as GameObject).counters.get("silver", 0)), 1, "exiled with a silver counter")


func test_until_a_land() -> void:
	var e := _game(["Grizzly Bears", "Lightning Bolt", "Forest", "Hill Giant"], 1)
	var horror := Play.put(e, db, 0, BF, "Consuming Aberration")
	_cast(e, "Healing Salve", [_seat(0)], {"modes": [0]})
	assert_eq(e.state.zones.get_zone(GY, 1).size(), 3, "the land too")
	assert_eq(_top(e, 1, 1), ["Hill Giant"])
	assert_eq(e.power_of(horror), 3)


func test_four_lands() -> void:
	var e := _game(["Forest", "Grizzly Bears", "Forest", "Forest", "Hill Giant", "Swamp", "Memnite"], 1)
	_cast(e, "Mind Funeral", [_seat(1)])
	assert_eq(e.state.zones.get_zone(GY, 1).size(), 6)
	assert_eq(_top(e, 1, 1), ["Memnite"])


func _seat(pid: int) -> int:
	return TargetingManager.encode_player(pid)


func test_genesis_wave() -> void:
	var e := _game(["Hill Giant", "Craw Wurm", "Forest", "Lightning Bolt"])
	e.interactive_seats = [0]
	_cast(e, "Genesis Wave", [], {"x": 4}, _picks(e, ["Hill Giant"]))
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null)
	assert_eq(Play.count_in(e, GY, 0, "Craw Wurm"), 1, "too big")
	assert_eq(Play.count_in(e, GY, 0, "Lightning Bolt"), 1)
	assert_eq(Play.count_in(e, GY, 0, "Forest"), 1, "left out by choice")
	var asked := [false]
	e = _game(["Hill Giant", "Craw Wurm", "Forest", "Lightning Bolt"])
	e.interactive_seats = [0]
	_cast(e, "Genesis Wave", [], {"x": 4}, func(d: PlayerDecision) -> Variant:
		asked[0] = asked[0] or d.candidates.any(func(c: Variant) -> bool: return _named(e, c) in ["Craw Wurm", "Lightning Bolt"])
		return null)
	assert_false(asked[0], "only what fits is offered")
	assert_eq(Play.count_in(e, BF, 0, "Forest"), 5)


func test_pay_and_discard() -> void:
	var e := _game(["Craw Wurm"])
	var human := Play.put(e, db, 0, BF, "Conspiracy Theorist")
	Play.put(e, db, 0, HAND, "Forest")
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [human], {}, EngineEnums.Step.DECLARE_BLOCKERS, func(_d: PlayerDecision) -> Variant: return false), "")
	assert_eq(Play.count_in(e, HAND, 0, "Forest"), 1, "not discarded")
	assert_eq(Play.count_in(e, HAND, 0, "Craw Wurm"), 0, "so nothing drawn")
	assert_eq(_untapped(e), 24, "and nothing paid")
	e = _game(["Craw Wurm"])
	human = Play.put(e, db, 0, BF, "Conspiracy Theorist")
	Play.put(e, db, 0, HAND, "Forest")
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [human], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq(Play.count_in(e, GY, 0, "Forest"), 1)
	assert_eq(Play.count_in(e, HAND, 0, "Craw Wurm"), 1)
	assert_eq(_untapped(e), 23)


func _untapped(e: RulesEngine) -> int:
	var n := 0
	for id in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects[id]
		n += 1 if o.controller_id == 0 and not o.tapped and (o.definition as CardDefinition).type_line.contains("Land") else 0
	return n


func test_damage_by_mana_value() -> void:
	var e := _game(["Forest", "Craw Wurm", "Hill Giant"])
	_cast(e, "Erratic Explosion", [_seat(1)])
	assert_eq(Play.life(e, 1), 34)
	assert_eq(_top(e, 0, 1), ["Hill Giant"])
	assert_eq(_bottom(e, 0, 2).has("Craw Wurm"), true)
	_cast(e, "Calibrated Blast")
	assert_eq(Play.life(e, 1) + Play.life(e, 0), 74 - 4, "4 damage to someone")


func test_polymorph() -> void:
	var e := _game(["Forest", "Lightning Bolt", "Hill Giant", "Craw Wurm"], 1)
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_cast(e, "Polymorph", [bear.object_id])
	assert_true(Play.on_battlefield(e, 1, "Hill Giant") != null)
	assert_true(Play.on_battlefield(e, 1, "Grizzly Bears") == null)
	assert_eq(e.state.zones.get_zone(LIB, 1).size(), 13)


func test_polymorph_two() -> void:
	var e := _game(["Forest", "Hill Giant"], 1)
	_stack(e, 0, ["Craw Wurm"])
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var mem := Play.put(e, db, 0, BF, "Memnite")
	_cast(e, "Divergent Transformations", [bear.object_id, mem.object_id])
	assert_true(Play.on_battlefield(e, 1, "Hill Giant") != null)
	assert_true(Play.on_battlefield(e, 0, "Craw Wurm") != null)
	assert_eq(e.state.zones.get_zone(LIB, 1).size(), 11)


func test_no_land_found() -> void:
	for lucky in [true, false]:
		var e := _game(["Hill Giant", "Forest" if lucky else "Craw Wurm", "Lightning Bolt", "Memnite", "Divination", "Shivan Dragon"])
		var slab := Play.put(e, db, 0, BF, "Inscribed Tablet")
		assert_true(Play.activate(e, 0, slab, Play.ability(slab)).ok)
		Play.resolve(e)
		assert_eq(Play.count_in(e, HAND, 0, "Forest"), 1 if lucky else 0)
		assert_eq(Play.count_in(e, HAND, 0, "Shivan Dragon"), 0 if lucky else 1, "no land: draw a card")


func test_reshaper() -> void:
	for yes in [true, false]:
		var e := _game(["Grizzly Bears"])
		var it := Play.put(e, db, 0, BF, "Matter Reshaper")
		e.interactive_seats = [0]
		_cast(e, "Lightning Bolt", [it.object_id], {}, _picks(e, [], yes))
		assert_eq(Play.on_battlefield(e, 0, "Grizzly Bears") != null, yes)
		assert_eq(Play.count_in(e, HAND, 0, "Grizzly Bears"), 0 if yes else 1, "otherwise into your hand")


func test_quest() -> void:
	for yes in [true, false]:
		var e := _game()
		var quest := Play.put(e, db, 0, BF, "Quest for Ula's Temple")
		e.interactive_seats = [0]
		Play.to_step(e, EngineEnums.Step.END)
		_stack(e, 0, ["Grizzly Bears"])
		e.state.active_player_id = 1
		var reveal := func(d: PlayerDecision) -> Variant: return true if yes or not d.prompt.to_lower().contains("reveal") else false
		Play.to_step(e, EngineEnums.Step.UPKEEP, reveal)
		Play.resolve(e, reveal)
		assert_eq(e.state.active_player_id, 0)
		assert_eq(int(quest.counters.get("quest", 0)), 1 if yes else 0, "a counter only when it was revealed")
		assert_eq(_top(e, 0, 1), ["Grizzly Bears"])


func test_paroxysm() -> void:
	for land in [true, false]:
		var e := _game()
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		_cast(e, "Paroxysm", [bear.object_id])
		Play.to_step(e, EngineEnums.Step.END)
		_stack(e, 0, ["Forest" if land else "Craw Wurm"])
		e.state.active_player_id = 1
		Play.to_step(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		assert_eq(Play.on_battlefield(e, 0, "Grizzly Bears") == null, land)
		if not land:
			assert_eq(e.power_of(bear), 5, "the creature grows, not the Aura")


func test_manifest_one() -> void:
	var e := _game(["Hill Giant", "Lightning Bolt", "Memnite"])
	e.interactive_seats = [0]
	_cast(e, "Write into Being", [], {}, func(d: PlayerDecision) -> Variant:
		for c in d.candidates:
			if _named(e, c) == "Hill Giant":
				return c
		return 2 if d.candidates.has(2) else null)
	var down := 0
	for id in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects[id]
		if o.face_down:
			down += 1
			assert_eq(e.power_of(o), 2)
	assert_eq(down, 1)
	assert_eq(_top(e, 0, 1), ["Memnite"])
	assert_eq(_bottom(e, 0, 1), ["Lightning Bolt"], "on the bottom, as chosen")


func test_exiled_piles() -> void:
	var e := _game(["Hill Giant", "Lightning Bolt", "Memnite"])
	var maker := Play.put(e, db, 0, BF, "The Celestial Toymaker")
	assert_eq(Play.combat(e, [maker], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	var got := 0
	var kept := 0
	for n in ["Hill Giant", "Lightning Bolt", "Memnite"]:
		got += Play.count_in(e, HAND, 0, n)
		kept += Play.count_in(e, EXILE, 0, n)
	assert_eq(got + kept, 3, "one pile in hand, the other stays in exile")
	assert_eq(e.state.zones.get_zone(LIB, 0).size(), 10)


func test_telling_time() -> void:
	var e := _game(["Hill Giant", "Lightning Bolt", "Memnite"])
	e.interactive_seats = [0]
	_cast(e, "Telling Time", [], {}, _picks(e, ["Lightning Bolt", "Memnite", "Hill Giant"]))
	assert_eq(Play.count_in(e, HAND, 0, "Lightning Bolt"), 1)
	assert_eq(_top(e, 0, 1), ["Memnite"])
	assert_eq(_bottom(e, 0, 1), ["Hill Giant"])


func test_goblin_guide() -> void:
	for land in [true, false]:
		var e := _game(["Forest" if land else "Craw Wurm"], 1)
		var gob := Play.put(e, db, 0, BF, "Goblin Guide")
		assert_eq(Play.combat(e, [gob], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
		assert_eq(Play.count_in(e, HAND, 1, "Forest"), 1 if land else 0)
		assert_eq(_top(e, 1, 1), ["Island" if land else "Craw Wurm"], "a nonland card stays on top")


func test_spellshift() -> void:
	var e := _game(["Forest", "Divination", "Hill Giant"], 1)
	Play.lands(e, db, 1, "Mountain", 2)
	assert_true(e.submit(Fixtures.pass_priority(0)).ok)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Lightning Bolt"), [_seat(0)]).ok)
	assert_true(e.submit(Fixtures.pass_priority(1)).ok)
	var bolt: StackEntry = (e.state.stack as MagicStack).entries.back()
	var hand := Play.hand(e, 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Spellshift"), [bolt.stack_id if "stack_id" in bolt else bolt.source_id]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 40, "the bolt is countered")
	assert_eq(Play.hand(e, 1), hand + 2, "its owner cast Divination for free")
	assert_eq(Play.count_in(e, GY, 1, "Divination"), 1)


func test_more_creatures() -> void:
	for ahead in [true, false]:
		var e := _game(["Hill Giant", "Lightning Bolt", "Memnite", "Craw Wurm", "Divination"])
		Play.put(e, db, 0, BF, "Grizzly Bears")
		if not ahead:
			Play.put(e, db, 1, BF, "Grizzly Bears")
		var hand := Play.hand(e, 0)
		_cast(e, "Advice from the Fae")
		assert_eq(Play.hand(e, 0), hand + (2 if ahead else 1))
		assert_eq(e.state.zones.get_zone(LIB, 0).size(), 10 + (3 if ahead else 4))


func test_total_mana_value() -> void:
	var e := _game(["Hill Giant", "Grizzly Bears", "Craw Wurm", "Forest"])
	e.interactive_seats = [0]
	var over := [false]
	_cast(e, "Michelangelo's Technique", [], {}, func(d: PlayerDecision) -> Variant:
		for c in d.candidates:
			if _named(e, c) == "Hill Giant":
				return c
		over[0] = over[0] or d.candidates.any(func(c: Variant) -> bool: return _named(e, c) == "Craw Wurm")
		return null)
	assert_false(over[0], "4 + 6 is more than 6")
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null)
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null)
	assert_true(Play.on_battlefield(e, 0, "Craw Wurm") == null)


func test_treasure_for_each() -> void:
	var e := _game(["Hill Giant", "Isamaru, Hound of Konda", "Forest", "Lightning Bolt"])
	var dihada := Play.put(e, db, 0, BF, "Dihada, Binder of Wills")
	dihada.counters["loyalty"] = 5
	assert_true(Play.activate(e, 0, dihada, _loyalty(dihada, "-3")).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Isamaru, Hound of Konda"), 1)
	assert_eq(Play.tokens(e, 0), 3, "a Treasure for each card put into the graveyard")


func test_glint_weaver_gains_once() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Memnite")
	_cast(e, "Glint Weaver")
	var most := 0
	for o in [a, b, Play.on_battlefield(e, 0, "Glint Weaver")]:
		most = maxi(most, e.toughness_of(o))
	assert_eq(Play.life(e, 0), 40 + most)


func test_shielded_arrival() -> void:
	var e := _game(["Craw Wurm", "Grizzly Bears", "Forest"])
	var els := Play.put(e, db, 0, BF, "Elspeth Resplendent")
	els.counters["loyalty"] = 5
	e.interactive_seats = [0]
	assert_true(Play.activate(e, 0, els, _loyalty(els, "-3")).ok)
	Play.resolve(e, _picks(e, ["Grizzly Bears"]))
	var bear := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(bear != null)
	assert_eq(int(bear.counters.get("shield", 0)), 1)


func test_gonti() -> void:
	var e := _game(["Hill Giant", "Forest", "Memnite", "Lightning Bolt"], 1)
	e.interactive_seats = [0]
	_cast(e, "Gonti, Lord of Luxury", [], {}, func(d: PlayerDecision) -> Variant:
		for c in d.candidates:
			if _named(e, c) == "Hill Giant" or str(c) == str(_seat(1)):
				return c
		return null)
	assert_eq(Play.count_in(e, EXILE, 1, "Hill Giant"), 1)
	assert_eq(e.state.zones.get_zone(LIB, 1).size(), 13)
	var giant: GameObject = null
	for id in e.state.objects:
		var o: GameObject = e.state.objects[id]
		if o.zone == EXILE and _named(e, id) == "Hill Giant":
			giant = o
	assert_true(giant.face_down)
	for n in ["Forest", "Plains", "Swamp", "Mountain"]:
		Play.lands(e, db, 0, n, 1)
	var done := Play.cast(e, 0, giant)
	assert_true(done.ok, done.error)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null, "cast from exile")


func test_unexpected_results() -> void:
	for yes in [true, false]:
		var e := Play.new_game(db, "Forest")
		for n in ["Forest", "Island"]:
			Play.lands(e, db, 0, n, 3)
		e.interactive_seats = [0]
		_cast(e, "Unexpected Results", [], {}, func(_d: PlayerDecision) -> Variant: return yes)
		assert_eq(Play.count_in(e, BF, 0, "Forest"), 4 if yes else 3)
		assert_eq(Play.count_in(e, HAND, 0, "Unexpected Results"), 1 if yes else 0, "it comes back only when the land went onto the battlefield")
		assert_eq(Play.count_in(e, GY, 0, "Unexpected Results"), 0 if yes else 1)


func test_preferred_selection() -> void:
	for yes in [true, false]:
		var e := _game()
		Play.put(e, db, 0, BF, "Preferred Selection")
		e.interactive_seats = [0]
		Play.to_step(e, EngineEnums.Step.END)
		_stack(e, 0, ["Hill Giant", "Craw Wurm"])
		e.state.active_player_id = 1
		var pick := func(d: PlayerDecision) -> Variant:
			for c in d.candidates:
				if _named(e, c) == "Craw Wurm":
					return c
			return yes
		Play.to_step(e, EngineEnums.Step.UPKEEP, pick)
		Play.resolve(e, pick)
		assert_eq(Play.count_in(e, HAND, 0, "Craw Wurm"), 1 if yes else 0)
		assert_eq(Play.on_battlefield(e, 0, "Preferred Selection") == null, yes)
		assert_eq(_bottom(e, 0, 1), ["Island"] if yes else ["Craw Wurm"])


func test_attacking_arrival() -> void:
	var e := _game(["Craw Wurm", "Grizzly Bears", "Forest", "Lightning Bolt", "Hill Giant"])
	var jet := Play.put(e, db, 0, BF, "Jet, Rebel Leader")
	assert_eq(Play.combat(e, [jet]), "")
	var bear := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(bear != null, "the only one small enough")
	assert_true(bear.tapped)
	assert_eq(Play.life(e, 1), 40 - 3 - 2, "it attacked too")


func test_each_player_reveals() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Duskmantle Seer")
	Play.to_step(e, EngineEnums.Step.END)
	_stack(e, 0, ["Hill Giant"])
	_stack(e, 1, ["Craw Wurm"])
	e.state.active_player_id = 1
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 36)
	assert_eq(Play.life(e, 1), 34)
	assert_eq(Play.count_in(e, HAND, 0, "Hill Giant"), 1)
	assert_eq(Play.count_in(e, HAND, 1, "Craw Wurm"), 1)
