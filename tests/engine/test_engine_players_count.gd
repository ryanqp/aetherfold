@tool
extends McpTestSuite

## Real cards that count another player's things, set life totals, take halves, ask "friend or foe", keep unspent mana, turn into Auras that bring a
## creature back (CR 303.4), flip (CR 710) or say "if you do" after something that may have done nothing.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const LIB := EngineEnums.ZoneId.LIBRARY

const CARDS := ["Animate Dead", "Dance of the Dead", "Necromancy", "Nezumi Graverobber", "Akki Lavarunner", "Biorhythm", "Blessed Wind", "Arbiter of Knollridge",
	"Balance of Power", "Alluring Siren", "Pir's Whim", "Khorvath's Fury", "Omnath, Locus of Mana", "Kruphix, God of Horizons", "Benevolent Offering",
	"Dreamborn Muse", "Energy Tap", "Riders of the Mark", "Thought Gorger", "Soundwave, Sonic Spy", "Palazzo Archers", "The War Games", "Wormfang Newt",
	"Kiora, Sovereign of the Deep", "Knight Rampager"]
const PARTIAL := ["Soundwave, Sonic Spy", "Knight Rampager"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Shivan Dragon", "Disenchant", "Murder", "Sol Ring", "Wind Drake", "Memnite", "Plains", "Island", "Mountain", "Forest", "Swamp"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_players_count"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _game() -> RulesEngine:
	var e := Play.new_game(db)
	for pid in 2:
		for n in ["Forest", "Plains", "Swamp", "Mountain", "Island"]:
			Play.lands(e, db, pid, n, 4)
	return e


func _bf(e: RulesEngine, pid: int, name: String) -> GameObject:
	var o := Play.put(e, db, pid, BF, name)
	assert_true(o != null, "%s isn't in the catalog" % name)
	o.summoned_this_turn = false
	return o


func _cast(e: RulesEngine, pid: int, name: String, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> void:
	var done := Play.cast(e, pid, Play.put(e, db, pid, HAND, name), targets, extra)
	assert_true(done.ok, "%s: %s" % [name, done.error])
	Play.resolve(e, answer)


func _p(pid: int) -> int:
	return TargetingManager.encode_player(pid)


func _named(e: RulesEngine, zone: int, pid: int, name: String) -> int:
	return Play.count_in(e, zone, pid, name)


func _face(o: GameObject) -> String:
	return (o.definition as CardDefinition).name.split(" // ")[0]


## Every land untaps, to pay for the next card.
func _fresh(e: RulesEngine) -> void:
	for oid in (e.state.zones.get_zone(BF) as Zone).object_ids:
		(e.state.objects[oid] as GameObject).tapped = false


func test_all_read() -> void:
	for n in CARDS:
		var def := db.definition_for(n)
		assert_true(def != null, "%s isn't in the catalog" % n)
		if def != null and not n in PARTIAL:
			assert_eq(db.unread_lines(def), [], n)


func test_animate_dead() -> void:
	var e := _game()
	var dragon := Play.put(e, db, 1, GY, "Shivan Dragon")
	_cast(e, 0, "Animate Dead", [dragon.object_id])
	var back := Play.on_battlefield(e, 0, "Shivan Dragon")
	assert_true(back != null, "the dragon is yours now")
	if back == null:
		return
	assert_eq(e.power_of(back), 4, "Enchanted creature gets -1/-0")
	var aura := Play.on_battlefield(e, 0, "Animate Dead")
	assert_true(aura != null, "the Aura stays")
	if aura == null:
		return
	assert_eq(aura.attached_to, back.object_id)
	_cast(e, 0, "Disenchant", [aura.object_id])
	assert_eq(_named(e, BF, 0, "Shivan Dragon"), 0, "sacrificed as the Aura left")
	assert_eq(_named(e, GY, 1, "Shivan Dragon"), 1, "into its owner's graveyard")


func test_dance_of_the_dead() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, GY, "Hill Giant")
	_cast(e, 0, "Dance of the Dead", [giant.object_id])
	var back := Play.on_battlefield(e, 0, "Hill Giant")
	assert_true(back != null, "back on the battlefield")
	if back == null:
		return
	assert_true(back.tapped, "tapped")
	assert_eq(e.power_of(back), 4)
	e.interactive_seats = [0]
	var no := func(d: PlayerDecision) -> Variant: return false if d.optional else (d.candidates[0] if not d.candidates.is_empty() else null)
	Play.to_step(e, EngineEnums.Step.END, no)
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN, no)
	Play.to_step(e, EngineEnums.Step.END, no)
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN, no)
	assert_eq(e.state.active_player_id, 0, "your turn again")
	assert_true(back.tapped, "it doesn't untap unless you pay {1}{B}")


func test_necromancy() -> void:
	var e := _game()
	var dragon := Play.put(e, db, 1, GY, "Shivan Dragon")
	_cast(e, 0, "Necromancy", [dragon.object_id])
	var back := Play.on_battlefield(e, 0, "Shivan Dragon")
	assert_true(back != null, "the dragon is yours now")
	var aura := Play.on_battlefield(e, 0, "Necromancy")
	assert_true(aura != null and back != null and aura.attached_to == back.object_id, "Necromancy is on it")
	if aura == null:
		return
	_cast(e, 0, "Disenchant", [aura.object_id])
	assert_eq(_named(e, GY, 1, "Shivan Dragon"), 1, "sacrificed as Necromancy left")


func test_flip_cards() -> void:
	var e := _game()
	var rat := _bf(e, 0, "Nezumi Graverobber")
	var bear := Play.put(e, db, 1, GY, "Grizzly Bears")
	var giant := Play.put(e, db, 1, GY, "Hill Giant")
	assert_true(Play.activate(e, 0, rat, Play.ability(rat), [bear.object_id]).ok)
	Play.resolve(e)
	assert_eq(_face(rat), "Nezumi Graverobber", "a card is still there")
	assert_true(Play.activate(e, 0, rat, Play.ability(rat), [giant.object_id]).ok)
	Play.resolve(e)
	assert_eq(_face(rat), "Nighteyes the Desecrator", "that graveyard is empty now (CR 710)")
	var akki := _bf(e, 0, "Akki Lavarunner")
	assert_eq(Play.combat(e, [akki]), "")
	assert_eq(_face(akki), "Tok-Tok, Volcano Born")


func test_life_totals_become() -> void:
	var e := _game()
	_bf(e, 0, "Grizzly Bears")
	_bf(e, 0, "Hill Giant")
	_bf(e, 1, "Grizzly Bears")
	_cast(e, 0, "Biorhythm")
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [2, 1], "the number of creatures each controls")
	_fresh(e)
	_cast(e, 0, "Blessed Wind", [_p(1)])
	assert_eq(Play.life(e, 1), 20)
	_fresh(e)
	_cast(e, 0, "Arbiter of Knollridge")
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [20, 20], "the highest among all players")


func test_balance_of_power() -> void:
	var e := _game()
	for _i in 5:
		Play.put(e, db, 1, HAND, "Hill Giant")
	Play.put(e, db, 0, HAND, "Hill Giant")
	_cast(e, 0, "Balance of Power", [_p(1)])
	assert_eq(Play.hand(e, 0), 5, "1 in hand, 4 fewer than they have")
	_cast(e, 0, "Balance of Power", [_p(1)])
	assert_eq(Play.hand(e, 0), 5, "they don't have more cards now")


func test_siren_makes_it_attack_you() -> void:
	var e := _game()
	var siren := _bf(e, 0, "Alluring Siren")
	var bear := _bf(e, 1, "Grizzly Bears")
	assert_true(Play.activate(e, 0, siren, Play.ability(siren), [bear.object_id]).ok)
	Play.resolve(e)
	assert_true(e.has_keyword(bear, "Must attack seat 0"), "it attacks you")


func test_friend_or_foe() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_bf(e, 1, "Sol Ring")
	Play.put(e, db, 0, LIB, "Forest")
	var asked: Array = []
	var answer := func(d: PlayerDecision) -> Variant:
		asked.append(d.prompt)
		return d.candidates[0]
	var lands := _named(e, BF, 0, "Forest") + _named(e, BF, 0, "Island")
	_cast(e, 0, "Pir's Whim", [], {}, answer)
	assert_true(asked.size() >= 2, "friend or foe is asked for each player: %s" % str(asked))
	assert_eq(_named(e, BF, 1, "Sol Ring"), 0, "the foe sacrificed an artifact")
	assert_eq(_named(e, BF, 0, "Forest") + _named(e, BF, 0, "Island"), lands + 1, "the friend found a land")


func test_khorvaths_fury() -> void:
	var e := _game()
	for _i in 2:
		Play.put(e, db, 0, HAND, "Hill Giant")
	for _i in 3:
		Play.put(e, db, 1, HAND, "Hill Giant")
	var before := Play.life(e, 1)
	_cast(e, 0, "Khorvath's Fury")
	assert_eq(Play.hand(e, 0), 3, "you're the friend: two discarded, that many plus one drawn")
	assert_eq(before - Play.life(e, 1), 3, "damage to the foe for each card in their hand")


func test_kept_mana() -> void:
	var e := _game()
	var omnath := _bf(e, 0, "Omnath, Locus of Mana")
	e.mana.pool(0).g = 3
	e.mana.pool(0).r = 2
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	assert_eq([e.mana.pool(0).g, e.mana.pool(0).r], [3, 0], "only green mana stays")
	assert_eq(e.power_of(omnath), 4, "+1/+1 for each unspent green mana")


func test_kruphix() -> void:
	var e := _game()
	_bf(e, 0, "Kruphix, God of Horizons")
	e.mana.pool(0).r = 2
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	assert_eq([e.mana.pool(0).r, e.mana.pool(0).colorless], [0, 2], "it becomes colorless instead")


func test_benevolent_offering() -> void:
	var e := _game()
	var before := [Play.life(e, 0), Play.life(e, 1)]
	_cast(e, 0, "Benevolent Offering")
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [3, 3], "three Spirits each")
	assert_eq([Play.life(e, 0) - int(before[0]), Play.life(e, 1) - int(before[1])], [6, 6], "2 life for each creature")


func test_dreamborn_muse() -> void:
	var e := _game()
	_bf(e, 0, "Dreamborn Muse")
	for _i in 4:
		Play.put(e, db, 1, HAND, "Hill Giant")
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.DRAW)
	assert_eq(e.state.active_player_id, 1)
	assert_eq((e.state.zones.get_zone(GY, 1) as Zone).size(), 4, "their own hand is what's counted")


func test_if_you_do_after_tapping() -> void:
	var e := _game()
	var giant := _bf(e, 0, "Hill Giant")
	_cast(e, 0, "Energy Tap", [giant.object_id])
	assert_true(giant.tapped)
	assert_eq(e.mana.pool(0).colorless, 4, "{C} for each of its mana value")


func test_riders_of_the_mark() -> void:
	var e := _game()
	var riders := _bf(e, 0, "Riders of the Mark")
	var tough := e.toughness_of(riders)
	assert_eq(Play.combat(e, [riders]), "")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_named(e, HAND, 0, "Riders of the Mark"), 1, "back in hand")
	assert_eq(Play.tokens(e, 0), tough, "a Human Soldier for each point of its toughness")


func test_thought_gorger() -> void:
	var e := _game()
	for _i in 3:
		Play.put(e, db, 0, HAND, "Hill Giant")
	_cast(e, 0, "Thought Gorger")
	var g := Play.on_battlefield(e, 0, "Thought Gorger")
	assert_true(g != null)
	if g != null:
		assert_eq(int(g.counters.get("+1/+1", 0)), 3)
	assert_eq(Play.hand(e, 0), 0, "your hand went")


func test_wormfang_newt_gives_the_land_back() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 4)
	_cast(e, 0, "Wormfang Newt")
	assert_eq(_named(e, EXILE, 0, "Island"), 1, "a land is exiled")
	var newt := Play.on_battlefield(e, 0, "Wormfang Newt")
	Play.lands(e, db, 0, "Swamp", 3)
	assert_true(newt != null)
	if newt == null:
		return
	for o in e.state.zones.get_zone(BF).object_ids:
		(e.state.objects[o] as GameObject).tapped = false
	_cast(e, 0, "Murder", [newt.object_id])
	assert_eq(_named(e, EXILE, 0, "Island"), 0)
	assert_eq(_named(e, BF, 0, "Island"), 4, "it comes back when the Newt leaves")


func test_palazzo_archers_use_their_own_power() -> void:
	var e := _game()
	_bf(e, 1, "Palazzo Archers")
	var drake := _bf(e, 0, "Wind Drake")
	assert_eq(Play.combat(e, [drake]), "")
	assert_eq(_named(e, GY, 0, "Wind Drake"), 1, "2 damage, not the Drake's own power")
