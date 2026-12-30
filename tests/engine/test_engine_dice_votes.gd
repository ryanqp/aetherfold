@tool
extends McpTestSuite

## Rolling dice (CR 706), votes (CR 701.38), villainous choices (CR 701.55) and dungeons, with real cards.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const GY := EngineEnums.ZoneId.GRAVEYARD
const EXILE := EngineEnums.ZoneId.EXILE
const FOE := TargetingManager.PLAYER_ID_BASE + 1

const CARDS := ["Contact Other Plane", "Swarming Goblins", "Delina, Wild Mage", "Brazen Dwarf", "Feywild Trickster", "Clay Golem", "Critical Hit", "Coercive Portal",
	"Council's Judgment", "Capital Punishment", "Tivit, Seller of Secrets", "Grudge Keeper", "Lieutenants of the Guard", "Magister of Worth", "Ballot Broker",
	"The Dalek Emperor", "Myrkul's Edict", "Power of Persuasion", "Thunderwave", "Night Shift of the Living Dead", "Diviner's Portent",
	"Ancient Bronze Dragon", "Strength-Testing Hammer", "Bite of the Black Rose", "Davros, Dalek Creator", "Damocles Base, Sword of Kang", "Read the Runes",
	"Surtland Flinger"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Island", "Swamp", "Mountain", "Plains", "Forest", "Sol Ring", "Shock", "Air Elemental"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_dice_votes"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _game(mine: Array = [], theirs: Array = []) -> RulesEngine:
	var e := Play.new_game(db)
	e.interactive_seats = [0, 1]
	for n in mine:
		Play.put(e, db, 0, BF, n)
	for n in theirs:
		Play.put(e, db, 1, BF, n)
	return e


## The next dice of a game show these (a seed that gives them).
func _dice(e: RulesEngine, sides: int, want: Array) -> void:
	for s in range(1, 200000):
		var t := RngStream.new()
		t.setup(s)
		if want.all(func(w: Variant) -> bool: return t.randi_range(1, sides) == int(w)):
			e.state.rng.setup(s)
			return
	assert_true(false, "no seed gives %s" % [want])


func _cast(e: RulesEngine, card: String, land: String, n: int, targets: Array = [], answer: Callable = Callable(), dice: Array = [], extra: Dictionary = {}) -> void:
	Play.lands(e, db, 0, land, n)
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, card), targets, extra)
	assert_true(r.ok, r.error)
	assert_ne(e.state.mode, EngineEnums.EngineMode.PAYING_COSTS, "%s is paid for" % card)
	if not dice.is_empty():
		_dice(e, int(dice[0]), dice.slice(1))
	Play.resolve(e, answer)


## Answers votes with `mine` and `theirs` (one word, or one for each vote), everything else with yes / the first one.
func _votes(mine: Variant, theirs: Variant) -> Callable:
	var left := {0: (mine as Array).duplicate() if mine is Array else [mine], 1: (theirs as Array).duplicate() if theirs is Array else [theirs]}
	return func(d: PlayerDecision) -> Variant:
		if not str(d.prompt).begins_with("Vote"):
			return null
		var own: Array = left[d.player_id]
		return own.pop_front() if own.size() > 1 else own[0]


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


# --- Dice --------------------------------------------------------------------------------------------------------------------------------

func test_result_rows() -> void:
	for row in [[4, 2], [12, 2], [20, 3]]:
		var e := _game()
		_cast(e, "Contact Other Plane", "Island", 4, [], Callable(), [20, row[0]])
		assert_eq(Play.hand(e, 0), row[1], "rolled %d" % row[0])


func test_of_those_tokens() -> void:
	for row in [[3, 1], [15, 2], [20, 3]]:
		var e := _game()
		_cast(e, "Swarming Goblins", "Mountain", 5, [], Callable(), [20, row[0]])
		assert_eq(Play.tokens(e, 0), row[1], "rolled %d" % row[0])


func test_added_to_the_result() -> void:
	## 12 and three cards in hand: 15, so it scries as well; X is 2.
	var e := _game()
	for _i in 3:
		Play.put(e, db, 0, HAND, "Shock")
	var asked: Array = []
	_cast(e, "Diviner's Portent", "Island", 5, [], func(d: PlayerDecision) -> Variant:
		asked.append(str(d.prompt))
		return null, [20, 12], {"x": 2})
	assert_eq(Play.hand(e, 0), 5)
	assert_false(asked.is_empty(), "it scried")


func test_roll_again() -> void:
	var e := _game(["Delina, Wild Mage", "Grizzly Bears"])
	var bear := Play.on_battlefield(e, 0, "Grizzly Bears")
	var rolled := [false]
	var err := Play.combat(e, [Play.on_battlefield(e, 0, "Delina, Wild Mage")], {}, EngineEnums.Step.DECLARE_BLOCKERS, func(d: PlayerDecision) -> Variant:
		if d.candidates.has(bear.object_id) and not rolled[0]:
			rolled[0] = true
			_dice(e, 20, [18, 3])
			return bear.object_id
		return null)
	assert_eq(err, "")
	assert_eq(Play.tokens(e, 0), 2, "18, then 3")
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(Play.tokens(e, 0), 0, "exiled at end of combat")


func test_when_you_roll() -> void:
	var e := _game(["Brazen Dwarf", "Feywild Trickster", "Night Shift of the Living Dead"])
	## The Night Shift makes the 5 a 6 for 1 life.
	_cast(e, "Contact Other Plane", "Island", 4, [], func(d: PlayerDecision) -> Variant:
		return 1 if str(d.prompt).begins_with("You rolled") else null, [20, 5])
	assert_eq(Play.life(e, 1), 39)
	assert_eq(Play.life(e, 0), 39)
	assert_eq(Play.tokens(e, 0), 2, "a Faerie Dragon, and a Zombie for the 6")
	## Only once each turn
	_cast(e, "Contact Other Plane", "Island", 4, [], func(d: PlayerDecision) -> Variant:
		return 1 if str(d.prompt).begins_with("You rolled") else null, [20, 5])
	assert_eq(Play.life(e, 0), 39)
	assert_eq(Play.tokens(e, 0), 3)


func test_natural_twenty() -> void:
	var e := _game([])
	Play.put(e, db, 0, GY, "Critical Hit")
	_cast(e, "Contact Other Plane", "Island", 4, [], Callable(), [20, 19])
	assert_eq(Play.count_in(e, GY, 0, "Critical Hit"), 1)
	_cast(e, "Contact Other Plane", "Island", 4, [], Callable(), [20, 20])
	assert_eq(Play.count_in(e, HAND, 0, "Critical Hit"), 1)


func test_roll_as_a_cost() -> void:
	var e := _game(["Clay Golem"], ["Hill Giant"])
	Play.lands(e, db, 0, "Island", 6)
	var golem := Play.on_battlefield(e, 0, "Clay Golem")
	_dice(e, 8, [5])
	var r := Play.activate(e, 0, golem, Play.ability(golem))
	assert_true(r.ok, r.error)
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		var giant := Play.on_battlefield(e, 1, "Hill Giant")
		return giant.object_id if giant != null and d.candidates.has(giant.object_id) else null)
	assert_eq(int(golem.counters.get("+1/+1", 0)), 5)
	assert_eq(Play.on_battlefield(e, 1, "Hill Giant"), null)


func test_rows_about_the_chosen_creature() -> void:
	var e := _game([], ["Hill Giant"])
	var giant := Play.on_battlefield(e, 1, "Hill Giant")
	_cast(e, "Power of Persuasion", "Island", 3, [giant.object_id], Callable(), [20, 7])
	assert_eq(Play.count_in(e, HAND, 1, "Hill Giant"), 1)
	var g := _game([], ["Hill Giant"])
	giant = Play.on_battlefield(g, 1, "Hill Giant")
	_cast(g, "Power of Persuasion", "Island", 3, [giant.object_id], Callable(), [20, 20])
	assert_eq(giant.controller_id, 0)


func test_greatest_power_and_not_chosen() -> void:
	var e := _game([], ["Hill Giant", "Grizzly Bears", "Air Elemental"])
	_cast(e, "Myrkul's Edict", "Swamp", 2, [], Callable(), [20, 20])
	assert_eq(Play.on_battlefield(e, 1, "Air Elemental"), null)
	assert_ne(Play.on_battlefield(e, 1, "Hill Giant"), null)
	var t := _game(["Grizzly Bears"], ["Hill Giant"])
	var bear := Play.on_battlefield(t, 0, "Grizzly Bears")
	_cast(t, "Thunderwave", "Mountain", 4, [], func(d: PlayerDecision) -> Variant: return bear.object_id if d.candidates.has(bear.object_id) else null, [20, 11])
	assert_ne(Play.on_battlefield(t, 0, "Grizzly Bears"), null, "the one chosen is spared")
	assert_eq(Play.on_battlefield(t, 1, "Hill Giant"), null)


func test_when_you_do_the_result() -> void:
	var e := _game(["Ancient Bronze Dragon", "Grizzly Bears"])
	var bear := Play.on_battlefield(e, 0, "Grizzly Bears")
	var set_up := [false]
	var err := Play.combat(e, [Play.on_battlefield(e, 0, "Ancient Bronze Dragon")], {}, EngineEnums.Step.POSTCOMBAT_MAIN, func(d: PlayerDecision) -> Variant:
		set_up[0] = set_up[0] or d.candidates.has(bear.object_id)
		return bear.object_id if d.candidates.has(bear.object_id) else null)
	assert_eq(err, "")
	assert_true(int(bear.counters.get("+1/+1", 0)) >= 1, "X is what was rolled")
	assert_true(int(bear.counters.get("+1/+1", 0)) <= 20)


# --- Votes ------------------------------------------------------------------------------------------------------------------------------

func test_more_votes_or_tied() -> void:
	var e := _game(["Coercive Portal", "Sol Ring"], ["Hill Giant"])
	Play.to_step(e, EngineEnums.Step.END)
	var before := Play.hand(e, 0)
	## One each: homage wins ties.
	for _i in 2:
		Play.to_step(e, EngineEnums.Step.UPKEEP, _votes("carnage", "homage"))
		if e.state.active_player_id == 0:
			break
		Play.to_step(e, EngineEnums.Step.END)
	assert_eq(e.state.active_player_id, 0)
	assert_eq(Play.hand(e, 0), before + 1)
	assert_ne(Play.on_battlefield(e, 0, "Coercive Portal"), null)


func test_council_exiles_each_with_the_most() -> void:
	var e := _game(["Sol Ring"], ["Hill Giant", "Grizzly Bears"])
	var giant := Play.on_battlefield(e, 1, "Hill Giant").object_id
	var bear := Play.on_battlefield(e, 1, "Grizzly Bears").object_id
	_cast(e, "Council's Judgment", "Plains", 3, [], func(d: PlayerDecision) -> Variant:
		assert_false(d.candidates.has(Play.on_battlefield(e, 0, "Sol Ring").object_id), "not your own")
		return giant if d.player_id == 0 else bear)
	assert_eq(Play.count_in(e, EXILE, 1, "Hill Giant") + Play.count_in(e, EXILE, 1, "Grizzly Bears"), 2, "tied: both")


func test_for_each_vote() -> void:
	var e := _game([], ["Hill Giant", "Grizzly Bears"])
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Shock")
	_cast(e, "Capital Punishment", "Swamp", 6, [], _votes("death", "taxes"))
	assert_eq(Play.count_in(e, BF, 1, "Hill Giant") + Play.count_in(e, BF, 1, "Grizzly Bears"), 1)
	assert_eq(Play.hand(e, 1), 1)
	var g := _game()
	_cast(g, "Lieutenants of the Guard", "Plains", 5, [], _votes("strength", "numbers"))
	assert_eq(int(Play.on_battlefield(g, 0, "Lieutenants of the Guard").counters.get("+1/+1", 0)), 1)
	assert_eq(Play.tokens(g, 0), 1)


func test_an_additional_vote() -> void:
	var e := _game(["Ballot Broker"])
	_cast(e, "Lieutenants of the Guard", "Plains", 5, [], _votes(["strength", "numbers"], "numbers"))
	assert_eq(int(Play.on_battlefield(e, 0, "Lieutenants of the Guard").counters.get("+1/+1", 0)), 1)
	assert_eq(Play.tokens(e, 0), 2)


func test_finish_voting() -> void:
	var e := _game(["Grudge Keeper"])
	_cast(e, "Lieutenants of the Guard", "Plains", 5, [], _votes("strength", "numbers"))
	assert_eq(Play.life(e, 1), 38, "voted for what you didn't vote for")
	var s := _game(["Grudge Keeper"])
	_cast(s, "Lieutenants of the Guard", "Plains", 5, [], _votes("strength", "strength"))
	assert_eq(Play.life(s, 1), 40)


func test_the_bot_votes_too() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_cast(e, "Lieutenants of the Guard", "Plains", 5, [], _votes("strength", "strength"))
	assert_eq(int(Play.on_battlefield(e, 0, "Lieutenants of the Guard").counters.get("+1/+1", 0)) + Play.tokens(e, 0), 2)


func test_vote_that_changes_creatures() -> void:
	var e := _game([], ["Grizzly Bears", "Hill Giant"])
	_cast(e, "Bite of the Black Rose", "Swamp", 4, [], _votes("sickness", "sickness"))
	assert_eq(Play.on_battlefield(e, 1, "Grizzly Bears"), null)
	assert_ne(Play.on_battlefield(e, 1, "Hill Giant"), null)


func test_asked_for_each_card() -> void:
	## "For each card drawn this way, discard a card unless you sacrifice a permanent.": two sacrificed, one discarded
	var e := _game(["Sol Ring", "Grizzly Bears", "Hill Giant"])
	var asked := [0]
	_cast(e, "Read the Runes", "Island", 4, [], func(d: PlayerDecision) -> Variant:
		if str(d.prompt).begins_with("Read the Runes: pay"):
			asked[0] += 1
			return null if asked[0] <= 2 else false
		return null, [], {"x": 3})
	assert_eq(asked[0], 3)
	assert_eq(Play.hand(e, 0), 2)
	assert_eq((e.state.zones.get_zone(GY, 0) as Zone).object_ids.size(), 4, "the spell, two permanents and a card")


func test_the_sacrificed_creature_was_a_giant() -> void:
	for row in [["Hill Giant", 6], ["Air Elemental", 4]]:
		var e := _game(["Surtland Flinger", row[0]])
		var err := Play.combat(e, [Play.on_battlefield(e, 0, "Surtland Flinger")], {}, EngineEnums.Step.DECLARE_BLOCKERS, func(d: PlayerDecision) -> Variant:
			return FOE if d.candidates.has(FOE) else null)
		assert_eq(err, "")
		assert_eq(Play.life(e, 1), 40 - int(row[1]), row[0])


# --- Villainous choices -----------------------------------------------------------------------------------------------------------------

func test_a_choice_with_two_parts() -> void:
	for pick in [0, 1]:
		var e := _game(["Damocles Base, Sword of Kang", "Hill Giant", "Air Elemental", "Grizzly Bears"], ["Hill Giant"])
		var base := Play.on_battlefield(e, 0, "Damocles Base, Sword of Kang")
		e.triggers._put_trigger(e, base, (base.definition as CardDefinition).abilities.filter(func(a: Ability) -> bool: return a.kind == &"TRIGGERED")[0], {"player_id": 1, "defender": 1, "amount": 1})
		var before := Play.hand(e, 0)
		Play.resolve(e, func(d: PlayerDecision) -> Variant: return d.candidates[pick] if d.player_id == 1 and d.candidates.size() == 2 else null)
		assert_eq(Play.hand(e, 0), before + (2 if pick == 1 else 0))
		assert_eq(Play.life(e, 1), 38 if pick == 1 else 40)
		assert_eq(Play.count_in(e, BF, 1, "Hill Giant"), pick)


func test_villainous_choice() -> void:
	for pick in [0, 1]:
		var e := _game(["The Dalek Emperor"], ["Hill Giant"])
		var chooser := [-1]
		Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT, func(d: PlayerDecision) -> Variant:
			if d.candidates.size() == 2 and chooser[0] < 0:
				chooser[0] = d.player_id
				return d.candidates[pick]
			return null)
		assert_eq(chooser[0], 1, "the opponent chooses")
		assert_eq(Play.count_in(e, BF, 1, "Hill Giant"), 0 if pick == 0 else 1)
		assert_eq(Play.tokens(e, 0), 0 if pick == 0 else 1)
