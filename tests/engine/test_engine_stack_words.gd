@tool
extends McpTestSuite

## Real cards that copy, steal, re-aim or take away spells and abilities on the stack (StackWords / StackEffects), Cases that are solved, and
## Power-up abilities.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const LIB := EngineEnums.ZoneId.LIBRARY

const CARDS := ["Volcanic Villain", "Hercules, Prince of Power", "Case of the Crimson Pulse", "Case of the Filched Falcon", "Lithoform Engine", "Swerve", "Imp's Mischief", "Commandeer",
	"Turn Aside", "Chain Lightning", "Chain of Vapor", "Zada, Hedron Grinder", "Frontline Heroism", "Narset's Reversal", "Remand", "Memory Lapse", "Faerie Trickery", "Reject",
	"Trickbind", "Spell Queller", "Krark, the Thumbless", "Raff, Weatherlight Stalwart", "Mai, Jaded Edge", "Nev, the Practical Dean", "Narset, Enlightened Exile",
	"Crackdown Construct", "Adrenaline Jockey", "Venser, Shaper Savant", "Cerulean Drake", "Weaver of Harmony", "Sevinne, the Chronoclasm"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Memnite", "Prodigal Sorcerer", "Murder", "Lightning Bolt", "Divination", "Giant Growth", "Fireball", "Rod of Ruin", "Lava Spike",
	"Think Twice", "Forest", "Plains", "Swamp", "Mountain", "Island"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_stack_words"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _top(e: RulesEngine) -> int:
	var es: Array = (e.state.stack as MagicStack).entries
	return (es[-1] as StackEntry).stack_id if not es.is_empty() else 0


func _pass(e: RulesEngine, pid: int) -> void:
	e.submit(Fixtures.pass_priority(pid))


func _cast(e: RulesEngine, pid: int, name: String, targets: Array = [], extra: Dictionary = {}) -> void:
	var done := Play.cast(e, pid, Play.put(e, db, pid, HAND, name), targets, extra)
	assert_true(done.ok, "%s: %s" % [name, done.error])


func _seat(pid: int) -> int:
	return TargetingManager.encode_player(pid)


## Player 0's spell waits on the stack and player 1 answers it with `answer_with`, aimed at it.
func _answered(e: RulesEngine, name: String, targets: Array, answer_with: String, land: String, extra_lands: String = "") -> void:
	Play.lands(e, db, 1, land, 5)
	if extra_lands != "":
		Play.lands(e, db, 1, extra_lands, 3)
	_cast(e, 0, name, targets)
	var spell := _top(e)
	_pass(e, 0)
	_cast(e, 1, answer_with, [spell])


func test_all_read() -> void:
	for n in CARDS:
		var def := db.definition_for(n)
		assert_true(def != null, n)
		assert_eq(db.unread_lines(def), [], n)


# --- Power-up and Cases ---------------------------------------------------------------------------------------

func test_power_up_is_cheaper_on_the_turn_it_enters_and_works_once() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 9)
	_cast(e, 0, "Volcanic Villain")
	Play.resolve(e)
	var villain := Play.on_battlefield(e, 0, "Volcanic Villain")
	var done := Play.activate(e, 0, villain, Play.ability(villain))
	assert_true(done.ok, "{5}{R} less {2}{R}: " + done.error)
	Play.resolve(e)
	assert_eq(int(villain.counters.get("+1/+1", 0)), 2)
	Play.lands(e, db, 0, "Mountain", 9)
	assert_false(Play.activate(e, 0, villain, Play.ability(villain)).ok, "only once")


func test_power_up_costs_everything_later() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 4)
	var hercules := Play.put(e, db, 0, BF, "Hercules, Prince of Power")
	hercules.entered_turn = e.state.turn_number - 2
	assert_false(Play.activate(e, 0, hercules, Play.ability(hercules)).ok)
	Play.lands(e, db, 0, "Forest", 1)
	assert_true(Play.activate(e, 0, hercules, Play.ability(hercules)).ok)
	Play.resolve(e)
	assert_true(e.has_keyword(hercules, "Indestructible") and e.has_keyword(hercules, "Vigilance"), "he gains it")


func _empty_hand(e: RulesEngine, pid: int) -> void:
	for oid in (e.state.zones.get_zone(HAND, pid) as Zone).object_ids.duplicate():
		e.state.zones.move(int(oid), LIB, pid)


func test_a_case_is_solved_in_your_end_step() -> void:
	var e := Play.new_game(db)
	var case := Play.put(e, db, 0, BF, "Case of the Crimson Pulse")
	Play.resolve(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_false(bool(case.marks.get("solved", false)), "two cards in hand")
	_empty_hand(e, 0)
	for turn in 2:
		Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
		_empty_hand(e, 0)
		Play.to_step(e, EngineEnums.Step.END)
		Play.resolve(e)
		assert_eq(bool(case.marks.get("solved", false)), turn == 1, "only in its controller's end step")
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.to_step(e, EngineEnums.Step.END)
	assert_eq(Play.hand(e, 0), 0)
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([e.state.active_player_id, Play.hand(e, 0)], [0, 3], "two from the Case and the turn's draw")


func test_an_unsolved_case_does_nothing_more() -> void:
	var e := Play.new_game(db)
	var case := Play.put(e, db, 0, BF, "Case of the Filched Falcon")
	Play.lands(e, db, 0, "Island", 5)
	var rod := Play.put(e, db, 0, BF, "Rod of Ruin")
	var solved: Ability = null
	for ab in (case.definition as CardDefinition).abilities:
		if (ab as Ability).kind == &"ACTIVATED":
			solved = ab
	assert_true(solved != null)
	assert_false(Play.activate(e, 0, case, solved, [rod.object_id]).ok, "not solved yet")
	case.marks["solved"] = true
	var done := Play.activate(e, 0, case, solved, [rod.object_id])
	assert_true(done.ok, done.error)
	Play.resolve(e)
	assert_eq(int(rod.counters.get("+1/+1", 0)), 4)
	assert_true(e.has_keyword(rod, "Flying"))


# --- Copies ---------------------------------------------------------------------------------------------------

func test_an_ability_is_copied() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 4)
	var pinger := Play.put(e, db, 0, BF, "Prodigal Sorcerer")
	var engine_card := Play.put(e, db, 0, BF, "Lithoform Engine")
	assert_true(Play.activate(e, 0, pinger, Play.ability(pinger), [_seat(1)]).ok)
	var done := Play.activate(e, 0, engine_card, Play.ability(engine_card), [_top(e)])
	assert_true(done.ok, done.error)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38, "both of them")


func test_an_artifacts_ability_isnt_an_enchantments() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 4)
	var pinger := Play.put(e, db, 0, BF, "Prodigal Sorcerer")
	var weaver := Play.put(e, db, 0, BF, "Weaver of Harmony")
	assert_true(Play.activate(e, 0, pinger, Play.ability(pinger), [_seat(1)]).ok)
	assert_false(Play.activate(e, 0, weaver, Play.ability(weaver), [_top(e)]).ok)


func test_zada_copies_for_each_other_creature() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 2)
	var zada := Play.put(e, db, 0, BF, "Zada, Hedron Grinder")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var memnite := Play.put(e, db, 0, BF, "Memnite")
	var theirs := Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, 0, "Giant Growth", [zada.object_id])
	Play.resolve(e)
	assert_eq([e.layers.snapshot(e.state, zada).power, e.layers.snapshot(e.state, bears).power, e.layers.snapshot(e.state, memnite).power, e.layers.snapshot(e.state, theirs).power], [6, 5, 4, 3])


func test_zada_only_for_a_spell_aimed_at_zada() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 2)
	var zada := Play.put(e, db, 0, BF, "Zada, Hedron Grinder")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_cast(e, 0, "Giant Growth", [bears.object_id])
	Play.resolve(e)
	assert_eq([e.layers.snapshot(e.state, zada).power, e.layers.snapshot(e.state, bears).power], [3, 5])


func test_the_copy_targets_the_new_soldier() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 2)
	Play.put(e, db, 0, BF, "Frontline Heroism")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_cast(e, 0, "Giant Growth", [bears.object_id])
	Play.resolve(e)
	var soldier := 0
	for oid in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects[oid]
		if o.is_token:
			soldier = maxi(soldier, e.layers.snapshot(e.state, o).power)
	assert_eq([soldier, e.layers.snapshot(e.state, bears).power], [4, 5])


func test_a_chain_goes_back() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	Play.lands(e, db, 1, "Mountain", 2)
	_cast(e, 0, "Chain Lightning", [_seat(1)])
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [37, 37], "they paid {R}{R} and sent it back")


func test_a_chain_stops_when_nothing_is_paid() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	_cast(e, 0, "Chain Lightning", [_seat(1)])
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [40, 37])


func test_krark_copies_or_returns() -> void:
	var seen := {}
	for s in 12:
		var e := Play.new_game(db)
		e.state.rng.setup(s + 1)
		Play.lands(e, db, 0, "Island", 3)
		Play.put(e, db, 0, BF, "Krark, the Thumbless")
		_cast(e, 0, "Divination")
		Play.resolve(e)
		var back := Play.count_in(e, HAND, 0, "Divination") == 1
		seen[back] = true
		assert_eq(Play.hand(e, 0), 1 if back else 4, "returned, or two cards twice")
	assert_eq(seen.size(), 2, "both sides of the coin came up")


func test_the_first_spell_from_the_graveyard_is_copied() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 9)
	Play.put(e, db, 0, BF, "Sevinne, the Chronoclasm")
	for i in 2:
		var card := Play.put(e, db, 0, GY, "Think Twice")
		var done := Play.cast(e, 0, card, [], {"mode": "flashback"})
		assert_true(done.ok, done.error)
		Play.resolve(e)
		assert_eq(Play.hand(e, 0), 2 + i, "the first one twice, the second once")


func test_narset_copies_a_card_from_a_graveyard() -> void:
	var e := Play.new_game(db)
	var narset := Play.put(e, db, 0, BF, "Narset, Enlightened Exile")
	Play.put(e, db, 1, GY, "Divination")
	Play.put(e, db, 1, GY, "Think Twice")
	assert_eq(Play.combat(e, [narset], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq(Play.hand(e, 0), 1, "the copy was cast for nothing")
	assert_eq([Play.count_in(e, EXILE, 1, "Think Twice"), Play.count_in(e, EXILE, 1, "Divination")], [1, 0], "less than Narset's power")


# --- New targets, other hands ---------------------------------------------------------------------------------

func test_swerve_sends_a_spell_elsewhere() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	_answered(e, "Lightning Bolt", [_seat(1)], "Swerve", "Island", "Mountain")
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [37, 40])


func test_imps_mischief_costs_life() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 3)
	var mine := Play.put(e, db, 1, BF, "Hill Giant")
	var theirs := Play.put(e, db, 0, BF, "Grizzly Bears")
	_answered(e, "Murder", [mine.object_id], "Imp's Mischief", "Swamp")
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 37, "Murder's mana value")
	assert_eq([mine.zone, Play.count_in(e, GY, 0, "Grizzly Bears")], [BF, 1])
	assert_true(theirs != null)


func test_commandeer_takes_the_spell() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 3)
	_answered(e, "Divination", [], "Commandeer", "Island", "Island")
	Play.resolve(e)
	assert_eq([Play.hand(e, 0), Play.hand(e, 1)], [0, 2])
	assert_eq(Play.count_in(e, GY, 0, "Divination"), 1, "still its owner's card")


func test_turn_aside_only_for_your_permanents() -> void:
	for at_player in [true, false]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Mountain", 1)
		Play.lands(e, db, 1, "Island", 5)
		var mine := Play.put(e, db, 1, BF, "Hill Giant")
		_cast(e, 0, "Lightning Bolt", [_seat(1) if at_player else mine.object_id])
		var spell := _top(e)
		_pass(e, 0)
		var aside := Play.put(e, db, 1, HAND, "Turn Aside")
		assert_eq(Play.cast(e, 1, aside, [spell]).ok, not at_player)
		if not at_player:
			Play.resolve(e)
			assert_eq(mine.zone, BF)


func test_a_drake_answers_what_targets_you() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	var drake := Play.put(e, db, 1, BF, "Cerulean Drake")
	_cast(e, 0, "Lava Spike", [_seat(1)])
	var spell := _top(e)
	_pass(e, 0)
	assert_true(Play.activate(e, 1, drake, Play.ability(drake), [spell]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 40)


# --- Off the stack --------------------------------------------------------------------------------------------

func test_where_a_countered_spell_goes() -> void:
	for row in [["Remand", HAND, 1], ["Memory Lapse", LIB, 0], ["Faerie Trickery", EXILE, 0]]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Island", 3)
		_answered(e, "Divination", [], str(row[0]), "Island")
		Play.resolve(e)
		assert_eq(Play.count_in(e, int(row[1]), 0, "Divination"), 1, str(row[0]))
		assert_eq([Play.count_in(e, GY, 0, "Divination"), Play.hand(e, 1)], [0, int(row[2])], str(row[0]))
		if int(row[1]) == LIB:
			var first: GameObject = e.state.objects[int(e.state.zones.get_zone(LIB, 0).object_ids[0])]
			assert_eq((first.definition as CardDefinition).name, "Divination", "on top")


func test_reject_exiles_only_what_wasnt_paid_for() -> void:
	for spare in [0, 3]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Forest", 2 + spare)
		_answered(e, "Grizzly Bears", [], "Reject", "Island")
		Play.resolve(e)
		assert_eq([Play.count_in(e, BF, 0, "Grizzly Bears"), Play.count_in(e, EXILE, 0, "Grizzly Bears")], [1, 0] if spare == 3 else [0, 1])


func test_narsets_reversal_returns_the_spell() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 3)
	_answered(e, "Divination", [], "Narset's Reversal", "Island")
	Play.resolve(e)
	assert_eq([Play.hand(e, 1), Play.count_in(e, HAND, 0, "Divination"), Play.hand(e, 0)], [2, 1, 1])
	assert_eq(Play.count_in(e, GY, 1, "Narset's Reversal"), 1)


func test_trickbind_locks_the_permanent() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 6)
	Play.lands(e, db, 1, "Island", 2)
	var rod := Play.put(e, db, 0, BF, "Rod of Ruin")
	assert_true(Play.activate(e, 0, rod, Play.ability(rod), [_seat(1)]).ok)
	var ability := _top(e)
	_pass(e, 0)
	_cast(e, 1, "Trickbind", [ability])
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 40)
	rod.tapped = false
	assert_false(Play.activate(e, 0, rod, Play.ability(rod), [_seat(1)]).ok, "not this turn")
	e.state.turn_number += 1
	assert_true(Play.activate(e, 0, rod, Play.ability(rod), [_seat(1)]).ok)


func test_spell_queller_holds_the_spell() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 3)
	Play.lands(e, db, 1, "Plains", 2)
	Play.lands(e, db, 1, "Island", 2)
	Play.lands(e, db, 1, "Swamp", 3)
	_cast(e, 0, "Divination")
	_pass(e, 0)
	_cast(e, 1, "Spell Queller")
	Play.resolve(e)
	assert_eq([Play.count_in(e, EXILE, 0, "Divination"), Play.hand(e, 0)], [1, 0])
	var queller := Play.on_battlefield(e, 1, "Spell Queller")
	assert_true(queller != null)
	e.state.zones.move(queller.object_id, GY, 1)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 2, "its owner cast it for nothing")


func test_venser_returns_a_spell_or_a_permanent() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 2)
	Play.lands(e, db, 1, "Island", 4)
	_cast(e, 0, "Grizzly Bears")
	_pass(e, 0)
	_cast(e, 1, "Venser, Shaper Savant")
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		for c in d.candidates:
			var v: Variant = (c as Dictionary).get("value") if c is Dictionary else c
			if int(v) >= TargetingManager.STACK_ID_BASE:
				return v
		return null)
	assert_eq(Play.on_battlefield(e, 0, "Grizzly Bears") == null, Play.count_in(e, HAND, 0, "Grizzly Bears") == 1)


# --- Triggers on abilities and casts --------------------------------------------------------------------------

func test_what_counts_as_activating() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 6)
	var construct := Play.put(e, db, 0, BF, "Crackdown Construct")
	var jockey := Play.put(e, db, 0, BF, "Adrenaline Jockey")
	var mai := Play.put(e, db, 0, BF, "Mai, Jaded Edge")
	var pinger := Play.put(e, db, 0, BF, "Prodigal Sorcerer")
	assert_true(Play.activate(e, 0, pinger, Play.ability(pinger), [_seat(1)]).ok)
	Play.resolve(e)
	assert_eq([e.layers.snapshot(e.state, construct).power, int(jockey.counters.get("+1/+1", 0))], [3, 0])
	assert_true(Play.activate(e, 0, mai, Play.ability(mai)).ok)
	Play.resolve(e)
	assert_eq([e.layers.snapshot(e.state, construct).power, int(jockey.counters.get("+1/+1", 0))], [4, 1], "an exhaust ability")
	assert_true(e.has_keyword(mai, "Double strike"), "the counter gives it")


func test_raff_taps_two_for_a_card() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 2)
	var raff := Play.put(e, db, 0, BF, "Raff, Weatherlight Stalwart")
	_cast(e, 0, "Lightning Bolt", [_seat(1)])
	Play.resolve(e)
	assert_eq([Play.hand(e, 0), raff.tapped], [0, false], "one creature isn't two")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_cast(e, 0, "Lightning Bolt", [_seat(1)])
	Play.resolve(e)
	assert_eq([Play.hand(e, 0), raff.tapped, bears.tapped], [1, true, true])


func test_nev_counts_x_once_a_turn() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 7)
	var nev := Play.put(e, db, 0, BF, "Nev, the Practical Dean")
	_cast(e, 0, "Fireball", [_seat(1)], {"x": 3})
	Play.resolve(e)
	assert_eq(int(nev.counters.get("+1/+1", 0)), 3)
	_cast(e, 0, "Fireball", [_seat(1)], {"x": 2})
	Play.resolve(e)
	assert_eq(int(nev.counters.get("+1/+1", 0)), 3, "only the first")
