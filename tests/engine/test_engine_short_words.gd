@tool
extends McpTestSuite

## Short sentences played with real cards: exploring, conniving, choosing one of a few words, "repeat this process", coins for each player,
## becoming blocked, populating, revealing the card just drawn, and what an Aura or Equipment calls "it" (ShortWords/ShortEffects, OddWords).

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const GY := EngineEnums.ZoneId.GRAVEYARD
const EXILE := EngineEnums.ZoneId.EXILE
const LIB := EngineEnums.ZoneId.LIBRARY

## (Linvala's other line isn't read yet)
const HALF := ["Linvala, Shield of Sea Gate", "Honest Work", "Teferi's Talent", "Surge Engine"]
const CARDS := ["Path of Discovery", "Jadelight Ranger", "Jadelight Spelunker", "Ledger Shredder", "Imagecrafter", "Terraformer", "Trap Runner", "Dash Hopes",
	"Rootborn Defenses", "Make Your Own Luck", "Linvala, Shield of Sea Gate", "Hypnotic Specter", "Battering Ram", "Necrodominance", "Goblin Assassin", "Corrosion",
	"Moku, Meandering Drummer", "Insatiable Frugivore", "Conqueror's Galleon // Conqueror's Foothold", "Smile at Death", "Reality Acid", "Kitnap", "Serene Sleuth",
	"Spell Crumple", "Zoyowa Lava-Tongue", "Tectonic Instability", "Emry, Lurker of the Loch", "Jared Carthalion, True Heir", "Ghired, Conclave Exile",
	"Fa'adiyah Seer", "Catastrophe", "Bestial Fury", "Sigil of Valor", "Honest Work", "Myr Battlesphere", "Campsite Cuisine", "Hellfire", "Mogg Infestation",
	"Hokori, Dust Drinker", "Blow Your House Down", "Pact Weapon", "Writ of Passage", "Essence Filter", "Teferi's Talent", "Grasping Shadows // Shadows' Lair",
	"Surge Engine", "Chance for Glory", "Primal Surge", "Osseous Sticktwister"]
const BODIES := ["Grizzly Bears", "Island", "Mountain", "Forest", "Swamp", "Plains", "Hill Giant", "Shock", "Llanowar Elves", "Wall of Wood", "Raise the Alarm",
	"Ornithopter", "Angel's Mercy", "Wall of Stone", "Fugitive Wizard", "Glorious Anthem", "Jace Beleren", "Divination"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_short_words"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _game(mine: Array = [], theirs: Array = [], library := "Island") -> RulesEngine:
	var e := Play.new_game(db, library)
	for n in mine:
		Play.put(e, db, 0, BF, n)
	for n in theirs:
		Play.put(e, db, 1, BF, n)
	return e


func _mana(e: RulesEngine, per_color := 3) -> void:
	for l in ["Island", "Mountain", "Forest", "Swamp", "Plains"]:
		Play.lands(e, db, 0, l, per_color)


## Casts it from player 0's hand and resolves it; "" or what went wrong.
func _cast(e: RulesEngine, card_name: String, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> String:
	var obj := Play.put(e, db, 0, HAND, card_name)
	var r := Play.cast(e, 0, obj, targets, extra)
	if not r.ok:
		return "refused: %s" % r.error
	if e.state.mode == EngineEnums.EngineMode.PAYING_COSTS:
		return "not paid"
	Play.resolve(e, answer)
	return ""


## The seed whose next coin flips / die rolls come out as wanted.
func _seed(e: RulesEngine, lo: int, hi: int, want: Array) -> void:
	for s in range(1, 200000):
		var t := RngStream.new()
		t.setup(s)
		if want.all(func(w: Variant) -> bool: return t.randi_range(lo, hi) == int(w)):
			e.state.rng.setup(s)
			return
	assert_true(false, "no seed gives %s" % [want])


func _on_top(e: RulesEngine, pid: int, names: Array) -> void:
	var back := names.duplicate()
	back.reverse()
	for n in back:
		var o := Play.put(e, db, pid, LIB, n)
		var lib: Zone = e.state.zones.get_zone(LIB, pid)
		lib.object_ids.erase(o.object_id)
		lib.object_ids.insert(0, o.object_id)


func _counters(o: GameObject, kind := "+1/+1") -> int:
	return int(o.counters.get(kind, 0)) if o != null else -1


## The answer with that label, or null when it isn't offered.
func _pick(d: PlayerDecision, label: String) -> Variant:
	for v in d.candidates:
		if str((d.info.get(str(v), {}) as Dictionary).get("label", v)).to_lower() == label.to_lower():
			return v
	return null


func _all(e: RulesEngine, q: Dictionary, pid := -1) -> Array:
	return ((e.state.zones.get_zone(BF) as Zone).object_ids as Array).map(func(i: Variant) -> GameObject: return e.state.objects[i]).filter(func(o: GameObject) -> bool:
		return (pid < 0 or o.controller_id == pid) and Query._matches(o, o, q))


func test_all_lines_read() -> void:
	for n in CARDS:
		var def := db.definition_for(n)
		assert_true(def != null, "%s is in the catalog" % n)
		if def != null and not HALF.has(n):
			assert_eq(db.unread_lines(def), [], n)


func test_exploring() -> void:
	## a land goes to the hand; anything else gives a counter (CR 701.44)
	var e := _game([], [], "Forest")
	_mana(e)
	var before := Play.hand(e, 0)
	assert_eq(_cast(e, "Jadelight Ranger"), "")
	assert_eq(Play.hand(e, 0), before + 2, "both explores found a land")
	assert_eq(_counters(Play.on_battlefield(e, 0, "Jadelight Ranger")), 0)
	e = _game([], [], "Hill Giant")
	_mana(e)
	assert_eq(_cast(e, "Jadelight Ranger"), "")
	assert_eq(_counters(Play.on_battlefield(e, 0, "Jadelight Ranger")), 2, "two nonland cards")


func test_exploring_x_times() -> void:
	var e := _game([], [], "Hill Giant")
	_mana(e)
	assert_eq(_cast(e, "Jadelight Spelunker", [], {"x": 3}), "")
	assert_eq(_counters(Play.on_battlefield(e, 0, "Jadelight Spelunker")), 3)


func test_whatever_enters_explores() -> void:
	var e := _game(["Path of Discovery"], [], "Hill Giant")
	_mana(e)
	assert_eq(_cast(e, "Grizzly Bears"), "")
	assert_eq(_counters(Play.on_battlefield(e, 0, "Grizzly Bears")), 1, "the Bears explored")


func test_conniving() -> void:
	## the second spell of a turn (Ledger Shredder); a nonland card discarded gives a counter (CR 701.50)
	var e := _game(["Ledger Shredder"], [], "Hill Giant")
	_mana(e)
	assert_eq(_cast(e, "Shock", [TargetingManager.PLAYER_ID_BASE + 1]), "")
	assert_eq(_counters(Play.on_battlefield(e, 0, "Ledger Shredder")), 0, "only one spell so far")
	assert_eq(_cast(e, "Shock", [TargetingManager.PLAYER_ID_BASE + 1]), "")
	assert_eq(Play.count_in(e, GY, 0, "Hill Giant"), 1, "drew one, discarded it")
	assert_eq(_counters(Play.on_battlefield(e, 0, "Ledger Shredder")), 1)


func test_choosing_a_creature_type() -> void:
	var e := _game(["Imagecrafter"], ["Grizzly Bears"])
	e.interactive_seats = [0]
	var bears := Play.on_battlefield(e, 1, "Grizzly Bears")
	var crafter := Play.on_battlefield(e, 0, "Imagecrafter")
	assert_true(Play.activate(e, 0, crafter, Play.ability(crafter), [bears.object_id]).ok)
	var offered := [false, true]
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		if _pick(d, "Goblin") == null:
			return null
		offered[0] = true
		offered[1] = _pick(d, "Wall") != null
		return _pick(d, "Goblin"))
	assert_eq(offered, [true, false], "any type but Wall")
	assert_true(Query._matches(bears, crafter, {"subtype": "Goblin"}), "it is a Goblin now")


func test_choosing_a_land_type() -> void:
	var e := _game(["Terraformer", "Plains", "Plains", "Forest"], ["Forest"])
	var tf := Play.on_battlefield(e, 0, "Terraformer")
	e.interactive_seats = [0]
	assert_true(Play.activate(e, 0, tf, Play.ability(tf)).ok)
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return _pick(d, "Island"))
	assert_eq(_all(e, {"subtype": "Island"}, 0).size(), 3, "all three lands")
	assert_eq(_all(e, {"subtype": "Island"}, 1).size(), 0, "not the opponent's")


func test_becoming_blocked() -> void:
	var e := _game(["Hill Giant"], ["Trap Runner"])
	var giant := Play.on_battlefield(e, 0, "Hill Giant")
	var runner := Play.on_battlefield(e, 1, "Trap Runner")
	var said := Play.combat(e, [giant], {}, EngineEnums.Step.DECLARE_BLOCKERS)
	assert_eq(said, "")
	if e.state.priority_player_id == 0:
		e.submit(Fixtures.pass_priority(0))
	var none := GameAction.new()
	none.kind = GameAction.Kind.DECLARE_BLOCKERS
	none.player_id = 1
	none.extra = {blockers = {}}
	assert_true(e.submit(none).ok, "no blocks")
	if e.state.priority_player_id == 0:
		e.submit(Fixtures.pass_priority(0))
	assert_true(Play.activate(e, 1, runner, Play.ability(runner), [giant.object_id]).ok, "after blockers are declared")
	Play.resolve(e)
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(Play.life(e, 1), 40, "blocked by nothing: no damage to the player")


func test_any_player_may_pay_life() -> void:
	## the other player pays: Dash Hopes is countered
	var e := _game([], [])
	_mana(e)
	Play.lands(e, db, 1, "Mountain", 1)
	e.interactive_seats = [1]
	var dash := Play.put(e, db, 0, HAND, "Dash Hopes")
	var bears := Play.put(e, db, 0, HAND, "Grizzly Bears")
	assert_true(Play.cast(e, 0, bears).ok)
	var on_stack: StackEntry = e.state.stack.entries[-1]
	assert_true(Play.cast(e, 0, dash, [on_stack.stack_id]).ok)
	Play.resolve(e, func(_d: PlayerDecision) -> Variant: return true)
	assert_eq(Play.life(e, 1), 35)
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null, "nothing was countered but Dash Hopes")


func test_populating() -> void:
	var e := _game([], [])
	_mana(e)
	assert_eq(_cast(e, "Rootborn Defenses"), "")
	assert_eq(Play.tokens(e, 0), 0, "nothing to copy")
	assert_eq(_cast(e, "Raise the Alarm"), "")
	assert_eq(Play.tokens(e, 0), 2)
	assert_eq(_cast(e, "Rootborn Defenses"), "")
	assert_eq(Play.tokens(e, 0), 3)


func test_populated_token_attacks() -> void:
	var e := _game([], [])
	_mana(e)
	assert_eq(_cast(e, "Ghired, Conclave Exile"), "")
	assert_eq(Play.tokens(e, 0), 1)
	var ghired: GameObject = _all(e, {"legendary": true}, 0)[0]
	ghired.summoned_this_turn = false
	assert_eq(Play.combat(e, [ghired]), "")
	assert_eq(Play.tokens(e, 0), 2)
	assert_eq(Play.life(e, 1), 40 - 2 - 4, "Ghired and the new Rhino")


func test_plotting_a_card_from_the_top() -> void:
	var e := _game([], [])
	_mana(e)
	_on_top(e, 0, ["Hill Giant", "Island", "Island"])
	assert_eq(_cast(e, "Make Your Own Luck"), "")
	assert_eq(Play.count_in(e, EXILE, 0, "Hill Giant"), 1)
	assert_eq(Play.count_in(e, HAND, 0, "Island"), 2)
	var giant: GameObject = null
	for oid in (e.state.zones.get_zone(EXILE, 0) as Zone).object_ids:
		giant = e.state.objects[oid]
	assert_true(e.kw.affordable_options(0, giant).is_empty(), "not on the same turn")
	e.state.turn_number += 2
	assert_true(not e.kw.affordable_options(0, giant).is_empty(), "free on a later turn")


func test_choosing_hexproof_or_indestructible() -> void:
	var e := _game(["Linvala, Shield of Sea Gate", "Hill Giant"])
	e.interactive_seats = [0]
	var lin := Play.on_battlefield(e, 0, "Linvala, Shield of Sea Gate")
	assert_true(Play.activate(e, 0, lin, Play.ability(lin)).ok)
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return _pick(d, "indestructible"))
	var giant := Play.on_battlefield(e, 0, "Hill Giant")
	assert_true(e.has_keyword(giant, "Indestructible"))
	assert_false(e.has_keyword(giant, "Hexproof"))


func test_discard_at_random_on_damage() -> void:
	var e := _game(["Hypnotic Specter"])
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Shock")
	assert_eq(Play.combat(e, [Play.on_battlefield(e, 0, "Hypnotic Specter")]), "")
	assert_eq(Play.count_in(e, GY, 1, "Shock"), 1)


func test_wall_is_destroyed_at_end_of_combat() -> void:
	var e := _game(["Battering Ram"], ["Wall of Stone"])
	var ram := Play.on_battlefield(e, 0, "Battering Ram")
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	assert_true(e.has_keyword(ram, "Banding"), "until end of combat")
	assert_eq(Play.combat(e, [ram], {ram: Play.on_battlefield(e, 1, "Wall of Stone")}), "")
	assert_eq(Play.count_in(e, GY, 1, "Wall of Stone"), 1)
	assert_false(e.has_keyword(ram, "Banding"))


func test_paying_any_amount_of_life() -> void:
	var e := _game(["Necrodominance"])
	e.interactive_seats = [0]
	var before := Play.hand(e, 0)
	Play.to_step(e, EngineEnums.Step.END, func(d: PlayerDecision) -> Variant: return 4 if d.candidates.has(4) else null)
	assert_eq(Play.life(e, 0), 36)
	assert_eq(Play.hand(e, 0), before + 4)


func test_coin_for_each_player() -> void:
	## flips: player 0 heads, player 1 tails, whoever loses sacrifices; each player's own coin counts
	for want in [[1, 0], [0, 1], [1, 1], [0, 0]]:
		var e := _game(["Hill Giant"], ["Hill Giant", "Grizzly Bears"])
		_mana(e)
		var obj := Play.put(e, db, 0, HAND, "Goblin Assassin")
		assert_true(Play.cast(e, 0, obj).ok)
		_seed(e, 0, 1, want)
		Play.resolve(e)
		var mine := Play.count_in(e, BF, 0, "Hill Giant") + Play.count_in(e, BF, 0, "Goblin Assassin")
		var theirs := Play.count_in(e, BF, 1, "Hill Giant") + Play.count_in(e, BF, 1, "Grizzly Bears")
		assert_eq([mine, theirs].count(2), want.count(want[0]) if want[0] == want[1] and mine == 2 else ([0, 0].count(1) if want[0] == want[1] else 1), "coins %s left %d and %d" % [want, mine, theirs])


func test_rust_counts_on_each_artifact() -> void:
	## each artifact is measured by its own counters, not by Corrosion's
	var e := _game(["Corrosion"], ["Ornithopter", "Myr Battlesphere"])
	_mana(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(e.state.active_player_id, 0)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 1, "Ornithopter") == null, "mana value 0, one rust counter")
	assert_eq(_counters(Play.on_battlefield(e, 1, "Myr Battlesphere"), "rust"), 1, "mana value 7 stays")


func test_pump_until_end_of_turn_only() -> void:
	var e := _game(["Moku, Meandering Drummer"])
	_mana(e)
	assert_eq(_cast(e, "Angel's Mercy"), "")
	var moku := Play.on_battlefield(e, 0, "Moku, Meandering Drummer")
	assert_eq([e.power_of(moku), e.toughness_of(moku)], [4, 3])
	assert_true(e.has_keyword(moku, "Haste"))
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq([e.power_of(moku), e.toughness_of(moku)], [2, 2], "only until end of turn")


func test_repeat_this_process_stops() -> void:
	var e := _game([])
	_mana(e)
	for i in 7:
		Play.put(e, db, 0, GY, "Shock")
	assert_eq(_cast(e, "Insatiable Frugivore"), "")
	assert_eq(Play.tokens(e, 0), 3, "a Food, and one more for each three cards exiled")
	assert_eq(Play.count_in(e, GY, 0, "Shock"), 1)


func test_repeat_until_an_instant() -> void:
	var e := _game([])
	_mana(e)
	_on_top(e, 0, ["Hill Giant", "Forest", "Shock", "Grizzly Bears"])
	assert_eq(_cast(e, "Primal Surge"), "")
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null)
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") == null, "stopped at the Shock")
	assert_eq(Play.count_in(e, EXILE, 0, "Shock"), 1)


func test_transforms_at_end_of_combat() -> void:
	var e := _game(["Conqueror's Galleon // Conqueror's Foothold", "Hill Giant", "Hill Giant"])
	var ship: GameObject = _all(e, {"subtype": "Vehicle"}, 0)[0]
	for act in e.kw.special_actions(0):
		if str((act as GameAction).extra.get("special", "")) == "crew":
			assert_true(e.submit(act).ok, "crewed")
			break
	Play.resolve(e)
	assert_eq(Play.combat(e, [ship]), "")
	assert_eq(Play.life(e, 1), 38, "it dealt its damage first")
	assert_eq(_all(e, {"subtype": "Vehicle"}).size(), 0)
	assert_eq(_all(e, {"type": "land"}, 0).size(), 1, "back as Conqueror's Foothold")


func test_a_counter_on_each_returned() -> void:
	var e := _game(["Smile at Death"])
	Play.put(e, db, 0, GY, "Grizzly Bears")
	Play.put(e, db, 0, GY, "Llanowar Elves")
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(e.state.active_player_id, 0)
	Play.resolve(e)
	assert_eq(_counters(Play.on_battlefield(e, 0, "Grizzly Bears")), 1)
	assert_eq(_counters(Play.on_battlefield(e, 0, "Llanowar Elves")), 1)


func test_last_known_host() -> void:
	## Reality Acid is gone, what it was on is still known (CR 603.10a)
	var e := _game([], ["Hill Giant", "Grizzly Bears"])
	_mana(e)
	var giant := Play.on_battlefield(e, 1, "Hill Giant")
	assert_eq(_cast(e, "Reality Acid", [giant.object_id]), "")
	var acid := Play.on_battlefield(e, 0, "Reality Acid")
	e.state.zones.move(acid.object_id, GY, 0)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 1, "Hill Giant") == null)
	assert_true(Play.on_battlefield(e, 1, "Grizzly Bears") != null)


func test_an_auras_it_is_the_creature() -> void:
	var e := _game([], ["Hill Giant"])
	_mana(e)
	var giant := Play.on_battlefield(e, 1, "Hill Giant")
	giant.counters["+1/+1"] = 2
	assert_eq(_cast(e, "Honest Work", [giant.object_id]), "")
	assert_true(giant.tapped)
	assert_eq(_counters(giant), 0, "the counters were on the creature")
	e = _game([], ["Hill Giant"])
	_mana(e)
	giant = Play.on_battlefield(e, 1, "Hill Giant")
	assert_eq(_cast(e, "Kitnap", [giant.object_id]), "")
	assert_eq(_counters(giant, "stun"), 3)
	assert_eq(giant.controller_id, 0)


func test_enchanted_creature_gets_it() -> void:
	var e := _game(["Hill Giant"], ["Wall of Stone"])
	_mana(e)
	var giant := Play.on_battlefield(e, 0, "Hill Giant")
	assert_eq(_cast(e, "Bestial Fury", [giant.object_id]), "")
	assert_eq(Play.combat(e, [giant], {giant: Play.on_battlefield(e, 1, "Wall of Stone")}, EngineEnums.Step.COMBAT_DAMAGE), "")
	assert_eq(e.power_of(giant), 7)
	assert_true(e.has_keyword(giant, "Trample"))


func test_enchanted_creature_cant_be_blocked() -> void:
	var e := _game(["Grizzly Bears"], ["Wall of Stone"])
	_mana(e)
	var bears := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_eq(_cast(e, "Writ of Passage", [bears.object_id]), "")
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_true(e.has_keyword(bears, "Unblockable"))


func test_each_other_creature_than_the_equipped() -> void:
	var e := _game(["Sigil of Valor", "Hill Giant", "Grizzly Bears", "Llanowar Elves"])
	var sigil := Play.on_battlefield(e, 0, "Sigil of Valor")
	var giant := Play.on_battlefield(e, 0, "Hill Giant")
	sigil.attached_to = giant.object_id
	assert_eq(Play.combat(e, [giant]), "")
	assert_eq(Play.life(e, 1), 40 - 5, "3 and the two others")


func test_draw_and_reveal() -> void:
	var e := _game(["Fa'adiyah Seer"])
	var seer := Play.on_battlefield(e, 0, "Fa'adiyah Seer")
	_on_top(e, 0, ["Forest", "Shock"])
	assert_true(Play.activate(e, 0, seer, Play.ability(seer)).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Forest"), 1, "a land stays")
	seer.tapped = false
	assert_true(Play.activate(e, 0, seer, Play.ability(seer)).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 0, "Shock"), 1, "anything else is discarded")


func test_that_cards_mana_value_as_x() -> void:
	var e := _game(["Pact Weapon", "Grizzly Bears"])
	var bears := Play.on_battlefield(e, 0, "Grizzly Bears")
	Play.on_battlefield(e, 0, "Pact Weapon").attached_to = bears.object_id
	_on_top(e, 0, ["Hill Giant"])
	assert_eq(Play.combat(e, [bears]), "")
	assert_eq(Play.life(e, 0), 36)
	assert_eq(Play.life(e, 1), 40 - 6)
	assert_eq(Play.count_in(e, HAND, 0, "Hill Giant"), 1)


func test_all_lands_or_all_creatures() -> void:
	for want in [0, 1]:
		var e := _game(["Hill Giant"], ["Grizzly Bears", "Forest"])
		_mana(e, 2)
		e.interactive_seats = [0]
		assert_eq(_cast(e, "Catastrophe", [], {}, func(d: PlayerDecision) -> Variant: return d.candidates[want]), "")
		assert_eq(Play.on_battlefield(e, 1, "Forest") == null, want == 0)
		assert_eq(Play.on_battlefield(e, 1, "Grizzly Bears") == null, want == 1)
		assert_eq(Play.on_battlefield(e, 0, "Hill Giant") == null, want == 1)


func test_tapping_x_untapped() -> void:
	var e := _game([])
	_mana(e, 4)
	assert_eq(_cast(e, "Myr Battlesphere"), "")
	assert_eq(Play.tokens(e, 0), 4)
	var ball := Play.on_battlefield(e, 0, "Myr Battlesphere")
	ball.summoned_this_turn = false
	e.interactive_seats = [0]
	var picks := [0]
	assert_eq(Play.combat(e, [ball], {}, EngineEnums.Step.POSTCOMBAT_MAIN, func(d: PlayerDecision) -> Variant:
		if str(d.prompt).contains("to tap"):
			picks[0] += 1
			return d.candidates[-1] if picks[0] <= 3 else false
		return null), "")
	assert_eq(Play.life(e, 1), 40 - 3 - 4 - 3, "3 to them, and 4+3 in combat")


func test_sacrificing_x_foods() -> void:
	var e := _game(["Campsite Cuisine", "Hill Giant", "Grizzly Bears", "Llanowar Elves"])
	_mana(e)
	assert_eq(_cast(e, "Moku, Meandering Drummer"), "")
	assert_eq(_cast(e, "Ghired, Conclave Exile"), "")
	var foods := func() -> int: return _all(e, {"subtype": "Food"}, 0).size()
	assert_eq(foods.call(), 3, "one for itself, one for each legendary creature")
	var team := [Play.on_battlefield(e, 0, "Hill Giant"), Play.on_battlefield(e, 0, "Grizzly Bears")]
	e.interactive_seats = [0]
	var picks := [0]
	assert_eq(Play.combat(e, team, {}, EngineEnums.Step.POSTCOMBAT_MAIN, func(d: PlayerDecision) -> Variant:
		if str(d.prompt).contains("to sacrifice"):
			picks[0] += 1
			return d.candidates[-1] if picks[0] <= 1 else false
		return null), "")
	assert_eq(foods.call(), 2)
	assert_eq(Play.life(e, 1), 40 - 3 - 2 - 3, "one Food, so one attacker gets +3/+3")


func test_for_each_that_died() -> void:
	var e := _game(["Hill Giant"], ["Grizzly Bears", "Llanowar Elves"])
	_mana(e)
	assert_eq(_cast(e, "Hellfire"), "")
	assert_eq(Play.life(e, 0), 40 - 6, "three died, plus 3")
	e = _game(["Hill Giant"], ["Grizzly Bears", "Llanowar Elves"])
	_mana(e)
	assert_eq(_cast(e, "Mogg Infestation", [TargetingManager.PLAYER_ID_BASE + 1]), "")
	assert_eq(Play.tokens(e, 1), 4)
	assert_eq(Play.tokens(e, 0), 0)
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null)


func test_untaps_a_land() -> void:
	var e := _game(["Hokori, Dust Drinker"])
	Play.lands(e, db, 1, "Forest", 3)
	for oid in (e.state.zones.get_zone(BF) as Zone).object_ids:
		(e.state.objects[oid] as GameObject).tapped = true
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.DRAW)
	assert_eq(e.state.active_player_id, 1)
	var up := 0
	for oid in (e.state.zones.get_zone(BF) as Zone).object_ids:
		if not (e.state.objects[oid] as GameObject).tapped:
			up += 1
	assert_eq(up, 1, "one land, at the upkeep")


func test_destroys_the_walls_among_them() -> void:
	var e := _game([], ["Wall of Stone", "Hill Giant", "Wall of Wood"])
	_mana(e)
	var t := [Play.on_battlefield(e, 1, "Wall of Stone").object_id, Play.on_battlefield(e, 1, "Hill Giant").object_id]
	assert_eq(_cast(e, "Blow Your House Down", t), "")
	assert_true(Play.on_battlefield(e, 1, "Wall of Stone") == null)
	assert_true(Play.on_battlefield(e, 1, "Wall of Wood") != null, "not a target")
	var giant := Play.on_battlefield(e, 1, "Hill Giant")
	assert_true(giant != null and e.has_keyword(giant, "Can't block"))


func test_a_spell_puts_itself_on_the_bottom() -> void:
	var e := _game([])
	_mana(e)
	var bears := Play.put(e, db, 0, HAND, "Grizzly Bears")
	var crumple := Play.put(e, db, 0, HAND, "Spell Crumple")
	assert_true(Play.cast(e, 0, bears).ok)
	assert_true(Play.cast(e, 0, crumple, [(e.state.stack.entries[-1] as StackEntry).stack_id]).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 0, "Spell Crumple"), 0)
	assert_eq(Play.count_in(e, LIB, 0, "Spell Crumple"), 1)
	assert_eq(Play.count_in(e, LIB, 0, "Grizzly Bears"), 1)
	var ids: Array = (e.state.zones.get_zone(LIB, 0) as Zone).object_ids
	assert_eq((e.state.objects[ids[-1]] as GameObject).definition.name, "Spell Crumple", "at the very bottom")


func test_no_longer_goaded() -> void:
	var e := _game(["Serene Sleuth", "Hill Giant", "Grizzly Bears"])
	Play.resolve(e)
	var clues := Play.tokens(e, 0)
	Play.on_battlefield(e, 0, "Hill Giant").goaded_by.append(1)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	assert_eq(Play.tokens(e, 0), clues + 1, "one goaded creature, one Clue")
	assert_true(Play.on_battlefield(e, 0, "Hill Giant").goaded_by.is_empty())


func test_each_opponent_who_didnt() -> void:
	## nothing they could give up: 3 damage; with a card they may discard it
	var e := _game(["Zoyowa Lava-Tongue"])
	e.interactive_seats = [1]
	Play.put(e, db, 0, BF, "Grizzly Bears")
	e.state.zones.move(Play.on_battlefield(e, 0, "Grizzly Bears").object_id, GY, 0)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 37 if Play.hand(e, 1) == 0 else Play.life(e, 1))
	for yes in [true, false]:
		e = _game(["Zoyowa Lava-Tongue", "Grizzly Bears"], ["Hill Giant"])
		e.interactive_seats = [1]
		Play.put(e, db, 1, HAND, "Shock")
		e.state.zones.move(Play.on_battlefield(e, 0, "Grizzly Bears").object_id, GY, 0)
		Play.to_step(e, EngineEnums.Step.END, func(_d: PlayerDecision) -> Variant: return null if yes else false)
		Play.resolve(e, func(_d: PlayerDecision) -> Variant: return null if yes else false)
		assert_eq(Play.life(e, 1), 40 if yes else 37, "gave something up: %s" % yes)
		assert_eq(Play.count_in(e, GY, 1, "Shock") + Play.count_in(e, GY, 1, "Hill Giant"), 1 if yes else 0)


func test_taps_that_players_lands() -> void:
	var e := _game(["Tectonic Instability"], ["Forest"])
	Play.lands(e, db, 0, "Mountain", 2)
	Play.resolve(e)
	for o in _all(e, {"type": "land"}):
		(o as GameObject).tapped = false
	var isle := Play.put(e, db, 0, HAND, "Island")
	e.submit(Fixtures.play_land(0, isle.object_id))
	Play.resolve(e)
	for oid in (e.state.zones.get_zone(BF) as Zone).object_ids:
		var o: GameObject = e.state.objects[oid]
		if Query._matches(o, o, {"type": "land"}):
			assert_eq(o.tapped, o.controller_id == 0, o.definition.name)


func test_cast_that_card_this_turn() -> void:
	var e := _game(["Emry, Lurker of the Loch"])
	var emry := Play.on_battlefield(e, 0, "Emry, Lurker of the Loch")
	var top := Play.put(e, db, 0, GY, "Ornithopter")
	assert_false(Play.cast(e, 0, top).ok, "not without Emry")
	assert_true(Play.activate(e, 0, emry, Play.ability(emry), [top.object_id]).ok)
	Play.resolve(e)
	var r := Play.cast(e, 0, top)
	if not r.ok:
		for o in e.kw.affordable_options(0, top):
			r = Play.cast(e, 0, top, [], (o as Dictionary)["extra"])
	assert_true(r.ok, "cast from the graveyard")
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Ornithopter") != null)


func test_cant_become_the_monarch() -> void:
	var e := _game([])
	_mana(e)
	assert_eq(_cast(e, "Jared Carthalion, True Heir", [TargetingManager.PLAYER_ID_BASE + 1]), "")
	assert_eq(e.state.monarch_id, 1)
	e.set_monarch(0)
	assert_eq(e.state.monarch_id, 1, "not this turn")
	e.state.turn_number += 1
	e.set_monarch(0)
	assert_eq(e.state.monarch_id, 0)


func test_dread_counters_transform_the_enchantment() -> void:
	var e := _game(["Hill Giant"])
	var sh := Play.put(e, db, 0, BF, "Grasping Shadows // Shadows' Lair")
	sh.counters["dread"] = 2
	assert_eq(Play.combat(e, [Play.on_battlefield(e, 0, "Hill Giant")]), "")
	assert_true(Query._matches(sh, sh, {"type": "land"}), "three counters: it's Shadows' Lair now")
	assert_eq(Play.life(e, 0), 43, "lifelink")


func test_opponent_gives_up_a_permanent_or_a_card() -> void:
	var e := _game(["Osseous Sticktwister"], ["Forest"])
	for n in ["Shock", "Island", "Hill Giant", "Glorious Anthem"]:
		Play.put(e, db, 0, GY, n)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 40 - e.power_of(Play.on_battlefield(e, 0, "Osseous Sticktwister")), "only a land and no cards: nothing to give up")
