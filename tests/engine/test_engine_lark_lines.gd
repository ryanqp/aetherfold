@tool
extends McpTestSuite
## The rules of LarkWords and LarkEffects on real cards, first part.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Lethal Throwdown", "Medomai's Prophecy", "Fugitive Codebreaker", "Metalworker", "Cloud's Limit Break", "Swallow Whole", "Embodiment of Agonies",
	"Biomancer's Familiar", "Artificer's Hex", "Inferno of the Star Mounts", "Foul Emissary", "Expel the Interlopers", "Sheltered Valley", "Culling Ritual", "Recall",
	"Ironclaw Curse", "Justice", "Serra Bestiary", "Contractual Safeguard", "Mister Negative", "Soul Sculptor", "March of Progress", "Godsend", "Mistform Sliver",
	"Sarpadian Empires, Vol. VII", "Thijarian Witness", "Hildibrand Manderville // Gentleman's Rise", "Mosswood Dreadknight // Dread Whispers", "The Master, Multiplied",
	"Boltbender", "Processor Assault", "Wall of Shadows", "Graxiplon", "Blue, Loyal Raptor", "Council's Deliberation", "Jason Bright, Glowing Prophet", "Comet Storm",
	"Neverwinter Hydra", "Nethergoyf", "Bronze Horse"]
const BODIES := [
	"Grizzly Bears", "Hill Giant", "Shock", "Opt", "Divination", "Sol Ring", "Bonesplitter", "Serra Angel", "Lightning Bolt", "Mountain", "Aeromunculus", "Island",
	"Elder Deep-Fiend", "Savannah Lions", "Memnite", "Shivan Dragon", "Swamp", "Raging Goblin", "Royal Assassin", "Goblin Piker", "Darksteel Myr",
	"Kiki-Jiki, Mirror Breaker", "Tunnel", "Colossal Dreadmaw", "Walking Corpse", "Forest", "Plains"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_lark_lines"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)
	for n in BODIES:
		assert_true(db.definition_for(n) != null, n)


func _game(library_card: String = "Island") -> RulesEngine:
	var e := Play.new_game(db, library_card)
	e.cards = db
	for land in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
		Play.lands(e, db, 0, land, 4)
		Play.lands(e, db, 1, land, 4)
	return e


func _quiet(e: RulesEngine) -> void:
	e.process_zone_events()
	(e.state.stack as MagicStack).entries.clear()


func _next_turn(e: RulesEngine, step: int, answer: Callable = Callable()) -> void:
	if e.state.step == EngineEnums.Step.UPKEEP:
		Play.to_step(e, EngineEnums.Step.DRAW, answer)
	Play.to_step(e, EngineEnums.Step.UPKEEP, answer)
	if step != EngineEnums.Step.UPKEEP:
		Play.to_step(e, step, answer)


func _cast(e: RulesEngine, card: String, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> void:
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, card), targets, extra)
	assert_true(r.ok, "%s: %s" % [card, r.error])
	Play.resolve(e, answer)
	e.sba.check(e)


## The rival casts something in your turn.
func _they_cast(e: RulesEngine, card: String, targets: Array = [], answer: Callable = Callable()) -> void:
	e.priority.give(e.state, 1)
	var r := Play.cast(e, 1, Play.put(e, db, 1, HAND, card), targets)
	assert_true(r.ok, "%s: %s" % [card, r.error])
	Play.resolve(e, answer)
	e.sba.check(e)
	e.priority.give(e.state, 0)


func _use(e: RulesEngine, o: GameObject, index: int, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> void:
	var r := Play.activate(e, 0, o, Play.ability(o, &"ACTIVATED", index), targets, extra)
	assert_true(r.ok, r.error)
	Play.resolve(e, answer)
	e.sba.check(e)


func _crew(e: RulesEngine, o: GameObject) -> void:
	for act in e.kw.special_actions(0):
		var ga := act as GameAction
		if ga.object_id == o.object_id and str(ga.extra.get("special", "")) == "crew":
			var r := e.submit(ga)
			assert_true(r.ok, r.error)
			Play.resolve(e)
			return
	assert_true(false, "nothing to crew with")


func _plus(o: GameObject) -> int:
	return int(o.counters.get("+1/+1", 0))


func _pt(e: RulesEngine, o: GameObject) -> Array:
	return [e.power_of(o), e.toughness_of(o)]


## How many of these cards are on the battlefield for that player.
func _have(e: RulesEngine, pid: int, names: Array) -> Array:
	return names.map(func(n: String) -> int: return Play.count_in(e, BF, pid, n))


## Answers a choice with the first option that has one of these words in it.
func _say(words: Array) -> Callable:
	return func(d: PlayerDecision) -> Variant:
		for w in words:
			for i in d.candidates.size():
				var c: Variant = d.candidates[i]
				var told := str((d.info.get(str(c), {}) as Dictionary).get("label", c))
				if told.contains(str(w)):
					return (c as Dictionary).get("value", c) if c is Dictionary else c
		return null


## These cards on top of that library, the first one on the very top.
func _stack(e: RulesEngine, pid: int, names: Array) -> void:
	for i in range(names.size() - 1, -1, -1):
		var o := Play.put(e, db, pid, LIBRARY, str(names[i]))
		var ids: Array[int] = e.state.zones.get_zone(LIBRARY, pid).object_ids
		ids.erase(o.object_id)
		ids.insert(0, o.object_id)


func _in(e: RulesEngine, zone: int, pid: int, names: Array) -> Array:
	return names.map(func(n: String) -> int: return Play.count_in(e, zone, pid, n))


func _tapped(e: RulesEngine) -> int:
	return e.state.zones.get_zone(BF, 0).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == 0 and (e.state.objects[id] as GameObject).tapped).size()


func _token(e: RulesEngine, pid: int) -> GameObject:
	for id in e.state.zones.get_zone(BF, 0).object_ids:
		var o: GameObject = e.state.objects[int(id)]
		if o.is_token and o.controller_id == pid:
			return o
	return null


## Blocks as given ({attacker: blocker or blockers}); true when the engine allows it.
func _block(e: RulesEngine, blocks: Dictionary) -> bool:
	Play.to_step(e, EngineEnums.Step.DECLARE_BLOCKERS)
	if int(e.state.awaiting.get("player_id", -1)) == e.state.active_player_id:
		e.submit(Fixtures.pass_priority(e.state.active_player_id))
	var by := {}
	for k in blocks:
		var who: Array = blocks[k] if blocks[k] is Array else [blocks[k]]
		by[(k as GameObject).object_id] = who.map(func(o: GameObject) -> int: return o.object_id)
	var b := GameAction.new()
	b.kind = GameAction.Kind.DECLARE_BLOCKERS
	b.player_id = 1 - e.state.active_player_id
	b.extra = {blockers = by}
	return e.submit(b).ok


## Something a card in hand can do beside being cast (suspend ...).
func _special(e: RulesEngine, o: GameObject, what: String) -> void:
	for act in e.kw.special_actions(0):
		var ga := act as GameAction
		if ga.object_id == o.object_id and str(ga.extra.get("special", "")) == what:
			var r := e.submit(ga)
			assert_true(r.ok, r.error)
			Play.resolve(e)
			return
	assert_true(false, "no " + what)


## The spell of theirs on top of the stack, left there for you to answer.
func _they_start(e: RulesEngine, card: String, targets: Array = []) -> int:
	e.priority.give(e.state, 1)
	var r := Play.cast(e, 1, Play.put(e, db, 1, HAND, card), targets)
	assert_true(r.ok, "%s: %s" % [card, r.error])
	e.priority.give(e.state, 0)
	return ((e.state.stack as MagicStack).entries[-1] as StackEntry).stack_id


## Casts a card face down and lets it land; the permanent.
func _face_down(e: RulesEngine, card: String, mode: String = "disguise") -> GameObject:
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, card), [], {"mode": mode})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	return Play.on_battlefield(e, 0, card)


## Something a permanent can do besides its abilities (turn face up, unlock ...); the answers go to what that triggers.
func _act(e: RulesEngine, o: GameObject, what: String, answer: Callable = Callable()) -> void:
	for act in e.kw.special_actions(0):
		var ga := act as GameAction
		if ga.object_id == o.object_id and str(ga.extra.get("special", "")) == what:
			var r := e.submit(ga)
			assert_true(r.ok, r.error)
			Play.resolve(e, answer)
			e.sba.check(e)
			return
	assert_true(false, "no " + what)


func _tap_for(e: RulesEngine, o: GameObject, index: int = 0, extra: Dictionary = {}) -> void:
	var a := GameAction.new()
	a.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	a.player_id = 0
	a.object_id = o.object_id
	a.ability_id = Play.ability(o, &"MANA", index).ability_id
	a.extra = extra
	var r := e.submit(a)
	assert_true(r.ok, r.error)
	Play.resolve(e)


func _pool(e: RulesEngine) -> Array:
	var p: Variant = e.mana.pool(0)
	return [p.w, p.u, p.b, p.r, p.g, p.colorless]


func _is(o: GameObject, q: Dictionary) -> bool:
	return Query._matches(o, o, q)


## (a named check that fails says what it got, too)
func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> void:
	super(actual, expected, msg if msg == "" else "%s: expected %s, got %s" % [msg, str(expected), str(actual)])


# --- Cards -------------------------------------------------------------------------------------------------------------

func test_lethal_throwdown() -> void:
	for plain in [true, false]:
		var e := _game()
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		var giant := Play.put(e, db, 1, BF, "Hill Giant")
		_quiet(e)
		if not plain:
			e.add_counters(bear, "+1/+1", 1)
		_cast(e, "Lethal Throwdown", [giant.object_id])
		assert_eq([_have(e, 1, ["Hill Giant"]), _have(e, 0, ["Grizzly Bears"]), Play.hand(e, 0)], [[0], [0], 0 if plain else 1], "a modified creature draws a card")


func test_medomais_prophecy() -> void:
	var e := _game()
	_cast(e, "Medomai's Prophecy")
	var saga := Play.on_battlefield(e, 0, "Medomai's Prophecy")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(int(saga.counters.get("lore", 0)), 2)
	assert_true(saga.chosen_name != "", "a name was chosen")
	saga.chosen_name = "Shock"
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var had := Play.hand(e, 0)
	_cast(e, "Opt")
	assert_eq(Play.hand(e, 0), had + 1, "another name")
	_cast(e, "Shock", [FACE])
	assert_eq(Play.hand(e, 0), had + 3, "the first one with that name")
	_cast(e, "Shock", [FACE])
	assert_eq(Play.hand(e, 0), had + 3, "not the second")


func test_fugitive_codebreaker() -> void:
	var e := _game()
	var goblin := _face_down(e, "Fugitive Codebreaker")
	assert_true(goblin.face_down)
	for n in ["Shock", "Shock", "Opt"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	Play.put(e, db, 0, HAND, "Divination")
	var before := _tapped(e)
	_act(e, goblin, "turn_up")
	assert_eq([goblin.face_down, _tapped(e) - before], [false, 3], "{5}{R} less {3}")
	assert_eq([_in(e, GRAVEYARD, 0, ["Divination"]), Play.hand(e, 0)], [[1], 3])


func test_metalworker() -> void:
	var e := _game()
	var worker := Play.put(e, db, 0, BF, "Metalworker")
	for n in ["Sol Ring", "Bonesplitter", "Shock"]:
		Play.put(e, db, 0, HAND, n)
	_quiet(e)
	_tap_for(e, worker, 0, {"x": 2})
	assert_eq([_pool(e)[5], Play.hand(e, 0)], [4, 3], "{C}{C} for each artifact card shown")


func test_clouds_limit_break() -> void:
	var e := _game()
	var a := Play.put(e, db, 1, BF, "Hill Giant")
	var b := Play.put(e, db, 0, BF, "Grizzly Bears")
	var c := Play.put(e, db, 1, BF, "Serra Angel")
	a.tapped = true
	b.tapped = true
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Cloud's Limit Break", [], {"modes": [1]}, func(d: PlayerDecision) -> Variant:
		for id in [a.object_id, b.object_id, c.object_id]:
			if d.candidates.has(id):
				return id
		return false)
	e.interactive_seats = []
	assert_eq([_have(e, 1, ["Hill Giant", "Serra Angel"]), _have(e, 0, ["Grizzly Bears"])], [[0, 1], [0]])
	var f := _game()
	Play.put(f, db, 1, BF, "Serra Angel").tapped = true
	Play.put(f, db, 1, BF, "Hill Giant")
	_quiet(f)
	_cast(f, "Cloud's Limit Break", [], {"modes": [2]})
	assert_eq(_have(f, 1, ["Serra Angel", "Hill Giant"]), [0, 1])


func test_swallow_whole() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	giant.tapped = true
	_quiet(e)
	_cast(e, "Swallow Whole", [giant.object_id])
	assert_eq([_in(e, EXILE, 1, ["Hill Giant"]), bear.tapped, _plus(bear)], [[1], true, 1])


func test_embodiment_of_agonies() -> void:
	var e := _game()
	for n in ["Shock", "Lightning Bolt", "Divination", "Mountain", "Hill Giant"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	_cast(e, "Embodiment of Agonies")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Embodiment of Agonies")), 3, "{R}, {2}{U}, {3}{R}")


func test_biomancers_familiar() -> void:
	var e := _game()
	var fam := Play.put(e, db, 0, BF, "Biomancer's Familiar")
	var bug := Play.put(e, db, 0, BF, "Aeromunculus")
	_quiet(e)
	var before := _tapped(e)
	_use(e, bug, 0)
	assert_eq([_plus(bug), _tapped(e) - before], [1, 2], "{G}{U}")
	_use(e, bug, 0)
	assert_eq(_plus(bug), 1, "it has a counter already")
	_use(e, fam, 0, [bug.object_id])
	_use(e, bug, 0)
	assert_eq(_plus(bug), 2)


func test_artificers_hex() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var axe := Play.put(e, db, 1, BF, "Bonesplitter")
	_quiet(e)
	_cast(e, "Artificer's Hex", [axe.object_id])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_have(e, 1, ["Hill Giant"]), [1], "nobody wears it")
	axe.attached_to = giant.object_id
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_have(e, 1, ["Hill Giant", "Bonesplitter"]), [0, 1])


func test_inferno_of_the_star_mounts() -> void:
	var e := _game()
	var dragon := Play.put(e, db, 0, BF, "Inferno of the Star Mounts")
	_quiet(e)
	e.add_counters(dragon, "+1/+1", 12)
	_use(e, dragon, 0)
	assert_eq([e.power_of(dragon), Play.life(e, 1)], [19, 40])
	_use(e, dragon, 0, [], {}, func(d: PlayerDecision) -> Variant: return FACE if d.candidates.has(FACE) else null)
	assert_eq([e.power_of(dragon), Play.life(e, 1)], [20, 20])
	_use(e, dragon, 0)
	assert_eq(Play.life(e, 1), 20, "21 isn't 20")


func test_foul_emissary() -> void:
	var e := _game()
	_stack(e, 0, ["Shock", "Serra Angel", "Island", "Island"])
	_cast(e, "Foul Emissary")
	assert_eq(_in(e, HAND, 0, ["Serra Angel"]), [1])
	var emissary := Play.on_battlefield(e, 0, "Foul Emissary")
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Elder Deep-Fiend"), [], {"mode": "emerge", "sac_id": emissary.object_id})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Elder Deep-Fiend", "Foul Emissary"]), Play.tokens(e, 0)], [[1, 0], 1], "a 3/2 for being the one sacrificed")
	var other := _game()
	var late := Play.put(other, db, 0, BF, "Foul Emissary")
	_quiet(other)
	other.state.zones.sacrifice(late.object_id)
	Play.resolve(other)
	assert_eq(Play.tokens(other, 0), 0, "sacrificed for something else")


func test_expel_the_interlopers() -> void:
	var e := _game()
	e.interactive_seats = [0]
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Savannah Lions")
	_quiet(e)
	_cast(e, "Expel the Interlopers", [], {}, func(_d: PlayerDecision) -> Variant: return 3)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _have(e, 1, ["Hill Giant", "Savannah Lions"])], [[1], [0, 1]])


func test_sheltered_valley() -> void:
	var e := Play.new_game(db)
	e.cards = db
	Play.put(e, db, 0, BF, "Sheltered Valley")
	_quiet(e)
	var land := GameAction.new()
	land.kind = GameAction.Kind.PLAY_LAND
	land.player_id = 0
	land.object_id = Play.put(e, db, 0, HAND, "Sheltered Valley").object_id
	assert_true(e.submit(land).ok)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Sheltered Valley"]), _in(e, GRAVEYARD, 0, ["Sheltered Valley"])], [[1], [1]])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(Play.life(e, 0), 41)


func test_culling_ritual() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Memnite")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Culling Ritual")
	assert_eq([_have(e, 0, ["Memnite"]), _have(e, 1, ["Grizzly Bears", "Hill Giant"]), _pool(e)[2] + _pool(e)[4]], [[0], [0, 1], 2])


func test_recall() -> void:
	var e := _game()
	for n in ["Shivan Dragon", "Serra Angel", "Shock"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	for n in ["Island", "Island", "Swamp"]:
		Play.put(e, db, 0, HAND, n)
	_cast(e, "Recall", [], {"x": 2})
	assert_eq([Play.hand(e, 0), _in(e, EXILE, 0, ["Recall"]), _in(e, HAND, 0, ["Shivan Dragon", "Serra Angel"])], [3, [1], [1, 1]], "two gone, two back")


func test_ironclaw_curse() -> void:
	var e := _game()
	var bear := Play.put(e, db, 1, BF, "Hill Giant")
	var lion := Play.put(e, db, 0, BF, "Savannah Lions")
	var tiny := Play.put(e, db, 0, BF, "Raging Goblin")
	_quiet(e)
	_cast(e, "Ironclaw Curse", [bear.object_id])
	assert_eq(_pt(e, bear), [3, 2])
	assert_eq(Play.combat(e, [lion, tiny], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_true(not _block(e, {lion: bear}), "power 2 is as much as its toughness")
	assert_true(_block(e, {tiny: bear}), "power 1 isn't")


func test_justice() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Justice")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_they_cast(e, "Shock", [bear.object_id])
	assert_eq([Play.life(e, 1), Play.life(e, 0)], [38, 40], "a red spell")
	var pinger := Play.put(e, db, 0, BF, "Raging Goblin")
	var dull := Play.put(e, db, 0, BF, "Savannah Lions")
	_quiet(e)
	assert_eq(Play.combat(e, [pinger, dull]), "")
	assert_eq([Play.life(e, 1), Play.life(e, 0)], [35, 39], "a red creature, its own controller")


func test_serra_bestiary() -> void:
	var e := _game()
	var assassin := Play.put(e, db, 0, BF, "Royal Assassin")
	var prey := Play.put(e, db, 1, BF, "Hill Giant")
	prey.tapped = true
	_quiet(e)
	_cast(e, "Serra Bestiary", [assassin.object_id])
	assert_true(not Play.activate(e, 0, assassin, Play.ability(assassin), [prey.object_id]).ok, "no {T} abilities")
	var had := _tapped(e)
	assert_true(had >= 2)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(_have(e, 0, ["Serra Bestiary"]), [1], "paid for")


func test_contractual_safeguard() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var theirs := Play.put(e, db, 1, BF, "Goblin Piker")
	_quiet(e)
	e.add_counters(bear, "+1/+1", 2)
	e.interactive_seats = [0]
	_cast(e, "Contractual Safeguard", [], {}, _say(["+1/+1 counter on Grizzly", "Grizzly"]))
	assert_eq([_plus(bear), _plus(giant), _plus(theirs), int(bear.counters.get("shield", 0))], [2, 1, 0, 1])


func test_mister_negative() -> void:
	var e := _game()
	e.state.players[1].life = 37
	_cast(e, "Mister Negative", [], {}, func(_d: PlayerDecision) -> Variant: return null)
	assert_eq([Play.life(e, 0), Play.life(e, 1), Play.hand(e, 0)], [37, 40, 3], "lost 3, drew 3")


func test_soul_sculptor() -> void:
	var e := _game()
	var artist := Play.put(e, db, 0, BF, "Soul Sculptor")
	var dragon := Play.put(e, db, 1, BF, "Shivan Dragon")
	_quiet(e)
	_use(e, artist, 0, [dragon.object_id])
	assert_eq([_is(dragon, {"type": "creature"}), _is(dragon, {"type": "enchantment"}), e.has_keyword(dragon, "Flying")], [false, true, false])
	_cast(e, "Shock", [FACE])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(not _is(dragon, {"type": "creature"}), "for as long as nobody casts a creature")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_cast(e, "Grizzly Bears")
	assert_eq([_is(dragon, {"type": "creature"}), _pt(e, dragon), e.has_keyword(dragon, "Flying")], [true, [5, 5], true])


func test_march_of_progress() -> void:
	var e := _game()
	var one := Play.put(e, db, 0, BF, "Memnite")
	Play.put(e, db, 0, BF, "Darksteel Myr")
	_quiet(e)
	_cast(e, "March of Progress", [one.object_id])
	assert_eq(_have(e, 0, ["Memnite", "Darksteel Myr"]), [2, 1])
	_cast(e, "March of Progress", [], {"mode": "overload"})
	assert_eq(_have(e, 0, ["Memnite", "Darksteel Myr"]), [4, 2])


func test_godsend() -> void:
	var e := _game()
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var sword := Play.put(e, db, 0, BF, "Godsend")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_use(e, sword, 0, [bear.object_id])
	assert_eq(_pt(e, bear), [5, 5])
	assert_eq(Play.combat(e, [bear], {bear: giant}), "")
	assert_eq([_in(e, EXILE, 1, ["Hill Giant"]), Play.life(e, 1)], [[1], 40])
	e.priority.give(e.state, 1)
	e.state.active_player_id = 1
	e.state.step = EngineEnums.Step.PRECOMBAT_MAIN
	assert_true(not Play.cast(e, 1, Play.put(e, db, 1, HAND, "Hill Giant")).ok, "a card with that name was exiled with Godsend")
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Grizzly Bears")).ok)


func test_mistform_sliver() -> void:
	var e := _game()
	var sliver := Play.put(e, db, 0, BF, "Mistform Sliver")
	_quiet(e)
	e.interactive_seats = [0]
	var ab: Ability = null
	for a in e.layers.abilities_for(e.state, sliver):
		if (a as Ability).kind == &"ACTIVATED":
			ab = a
	assert_true(ab != null, "the ability it gives every Sliver")
	var r := Play.activate(e, 0, sliver, ab)
	assert_true(r.ok, r.error)
	Play.resolve(e, _say(["Goblin"]))
	assert_eq([_is(sliver, {"subtype": "Goblin"}), _is(sliver, {"subtype": "Sliver"})], [true, true])


func test_sarpadian_empires() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_cast(e, "Sarpadian Empires, Vol. VII", [], {}, _say(["Thrull"]))
	_use(e, Play.on_battlefield(e, 0, "Sarpadian Empires, Vol. VII"), 0)
	var t := _token(e, 0)
	assert_eq([_is(t, {"subtype": "Thrull", "color": "B"}), _pt(e, t)], [true, [1, 1]])


func test_thijarian_witness() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Thijarian Witness")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	assert_eq(Play.combat(e, [bear], {bear: giant}), "")
	assert_eq([_in(e, EXILE, 0, ["Grizzly Bears"]), Play.tokens(e, 0)], [[1], 1], "a Clue")
	var pack := _game()
	Play.put(pack, db, 0, BF, "Thijarian Witness")
	var one := Play.put(pack, db, 0, BF, "Grizzly Bears")
	var two := Play.put(pack, db, 0, BF, "Grizzly Bears")
	var wall := Play.put(pack, db, 1, BF, "Hill Giant")
	_quiet(pack)
	assert_eq(Play.combat(pack, [one, two], {one: wall}), "")
	assert_eq([_in(pack, EXILE, 0, ["Grizzly Bears"]), _in(pack, GRAVEYARD, 0, ["Grizzly Bears"])], [[0], [1]], "it wasn't alone")


func test_hildibrand_manderville() -> void:
	var e := _game()
	var sleuth := Play.put(e, db, 0, BF, "Hildibrand Manderville")
	_quiet(e)
	e.destroy_permanent(sleuth)
	Play.resolve(e)
	var card: GameObject = e.state.objects[int(e.state.zones.get_zone(GRAVEYARD, 0).object_ids[0])]
	assert_true(not Play.cast(e, 0, card).ok, "not as a creature")
	var r := Play.cast(e, 0, card, [], {"mode": "adventure"})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), _in(e, EXILE, 0, ["Hildibrand Manderville"])], [1, [1]])
	card = e.state.objects[int(e.state.zones.get_zone(EXILE, 0).object_ids[0])]
	assert_true(Play.cast(e, 0, card).ok, "and from its adventure")
	Play.resolve(e)
	assert_eq(_pt(e, _token(e, 0)), [3, 3], "creature tokens get +1/+1")


func test_mosswood_dreadknight() -> void:
	var e := _game()
	var knight := Play.put(e, db, 0, BF, "Mosswood Dreadknight")
	_quiet(e)
	e.destroy_permanent(knight)
	Play.resolve(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var card: GameObject = e.state.objects[int(e.state.zones.get_zone(GRAVEYARD, 0).object_ids[0])]
	var had := Play.hand(e, 0)
	var r := Play.cast(e, 0, card, [], {"mode": "adventure"})
	assert_true(r.ok, "until the end of your next turn: %s" % r.error)
	Play.resolve(e)
	assert_eq([Play.hand(e, 0), Play.life(e, 0), _in(e, EXILE, 0, ["Mosswood Dreadknight"])], [had + 1, 39, [1]])


func test_the_master_multiplied() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "The Master, Multiplied")
	var kiki := Play.put(e, db, 0, BF, "Kiki-Jiki, Mirror Breaker")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_use(e, kiki, 0, [bear.object_id])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [2], "the copy isn't sacrificed")


func test_boltbender() -> void:
	var e := _game()
	var goblin := _face_down(e, "Boltbender")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_they_start(e, "Lightning Bolt", [bear.object_id])
	_act(e, goblin, "turn_up", func(d: PlayerDecision) -> Variant:
		return giant.object_id if d.candidates.has(giant.object_id) else null)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _have(e, 1, ["Hill Giant"])], [[1], [0]])


func test_processor_assault() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Processor Assault"), [giant.object_id])
	Play.resolve(e)
	assert_eq(_have(e, 1, ["Hill Giant"]), [1], "nothing of theirs in exile")
	var again := _game()
	var foe := Play.put(again, db, 1, BF, "Hill Giant")
	Play.put(again, db, 1, EXILE, "Divination")
	_quiet(again)
	_cast(again, "Processor Assault", [foe.object_id])
	assert_eq([_have(again, 1, ["Hill Giant"]), _in(again, GRAVEYARD, 1, ["Divination"])], [[0], [1]])


func test_wall_of_shadows() -> void:
	var e := _game()
	var wall := Play.put(e, db, 1, BF, "Wall of Shadows")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	assert_true(not Play.cast(e, 0, Play.put(e, db, 0, HAND, "Tunnel"), [wall.object_id]).ok, "a spell that can target only Walls")
	var f := _game()
	wall = Play.put(f, db, 1, BF, "Wall of Shadows")
	giant = Play.put(f, db, 0, BF, "Hill Giant")
	_quiet(f)
	assert_eq(Play.combat(f, [giant], {giant: wall}), "")
	assert_eq(_have(f, 1, ["Wall of Shadows"]), [1], "nothing from what it blocks")
	_cast(f, "Shock", [wall.object_id])
	assert_eq(_have(f, 1, ["Wall of Shadows"]), [0])


func test_graxiplon() -> void:
	var e := _game()
	var beast := Play.put(e, db, 0, BF, "Graxiplon")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	assert_true(e.has_keyword(beast, "Unblockable"))
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	assert_true(not e.has_keyword(beast, "Unblockable"), "three Bears")
	assert_eq(Play.combat(e, [beast], {beast: bear}), "")


func test_blue_loyal_raptor() -> void:
	var e := _game()
	var blue := Play.put(e, db, 0, BF, "Blue, Loyal Raptor")
	_quiet(e)
	e.add_counters(blue, "+1/+1", 3)
	e.add_counters(blue, "flying", 1)
	_cast(e, "Colossal Dreadmaw")
	var maw := Play.on_battlefield(e, 0, "Colossal Dreadmaw")
	assert_eq([_plus(maw), int(maw.counters.get("flying", 0)), e.has_keyword(maw, "Flying")], [1, 1, true], "one of each kind")
	_cast(e, "Grizzly Bears")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Grizzly Bears")), 0)


func test_councils_deliberation() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Council's Deliberation")
	_cast(e, "Opt")
	assert_eq([Play.hand(e, 0), _in(e, EXILE, 0, ["Council's Deliberation"])], [2, [1]])
	Play.put(e, db, 0, GRAVEYARD, "Council's Deliberation")
	e.interactive_seats = [0]
	_cast(e, "Opt", [], {}, func(d: PlayerDecision) -> Variant: return false if d.kind == &"OPTIONAL_YES_NO" else null)
	assert_eq([Play.hand(e, 0), _in(e, GRAVEYARD, 0, ["Council's Deliberation"])], [3, [1]], "you may")


func test_jason_bright() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Jason Bright, Glowing Prophet")
	var plain := Play.put(e, db, 0, BF, "Walking Corpse")
	var grown := Play.put(e, db, 0, BF, "Walking Corpse")
	_quiet(e)
	e.add_counters(grown, "+1/+1", 1)
	e.destroy_permanent(plain)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 0, "power 2, base power 2")
	e.destroy_permanent(grown)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 1)


func test_comet_storm() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Comet Storm", [giant.object_id, FACE], {"x": 3, "kicks": 1})
	assert_eq([_have(e, 1, ["Hill Giant"]), Play.life(e, 1)], [[0], 37])


func test_neverwinter_hydra() -> void:
	var e := _game()
	_cast(e, "Neverwinter Hydra", [], {"x": 3})
	var n := _plus(Play.on_battlefield(e, 0, "Neverwinter Hydra"))
	assert_true(n >= 3 and n <= 18, "three dice: %d" % n)


func test_nethergoyf() -> void:
	var e := _game()
	var goyf := Play.put(e, db, 0, GRAVEYARD, "Nethergoyf")
	for n in ["Shock", "Divination", "Memnite"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	assert_true(Play.cast(e, 0, goyf, [], {"mode": "escape"}).ok, "instant, sorcery, artifact, creature")
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Nethergoyf"]), _in(e, EXILE, 0, ["Shock", "Divination", "Memnite"])], [[1], [1, 1, 1]])
	Play.put(e, db, 0, GRAVEYARD, "Island")
	assert_eq(_pt(e, Play.on_battlefield(e, 0, "Nethergoyf")), [1, 2])
	var few := _game()
	var other := Play.put(few, db, 0, GRAVEYARD, "Nethergoyf")
	Play.put(few, db, 0, GRAVEYARD, "Shock")
	Play.put(few, db, 0, GRAVEYARD, "Memnite")
	assert_true(not Play.cast(few, 0, other, [], {"mode": "escape"}).ok, "three types")


func test_bronze_horse() -> void:
	var e := _game()
	var horse := Play.put(e, db, 0, BF, "Bronze Horse")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_they_cast(e, "Lightning Bolt", [horse.object_id])
	assert_eq(horse.damage_marked, 0)
	e.destroy_permanent(bear)
	_they_cast(e, "Lightning Bolt", [horse.object_id])
	assert_eq(horse.damage_marked, 3, "alone")
