@tool
extends McpTestSuite
## Attractions (CR 717) and stickers (CR 123): the Attraction deck, the roll to visit, tickets, what a sticker does and where it stays.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fair := preload("res://engine/keywords/fair.gd")

const CARDS := ["Step Right Up", "Line Cutter", "\"Lifetime\" Pass Holder", "Black Hole", "Monitor Monitor", "Myra the Magnificent", "Squirrel Squatters", "Soul Swindler",
	"The Most Dangerous Gamer", "Motion Sickness", "Dee Kay, Finder of the Lost", "Stiltstrider", "Wizards of the _____", "_____ Goblin", "_____ Balls of Fire", "_____ _____ Rocketship",
	"_____ _____ _____ Trespasser", "Wee Champion", "Goblin Airbrusher", "Clandestine Chameleon", "Pin Collection", "Big Winner", "Baaallerina", "Lineprancers", "Scampire",
	"Wolf in _____ Clothing", "Last Voyage of the _____", "Fight the _____ Fight", "Ambassador Blorpityblorpboop", "Roxi, Publicist to the Stars", "Done for the Day", "Ticket Turbotubes",
	"Park Bleater", "Make a _____ Splash"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Serra Angel", "Ornithopter", "Mountain", "Island", "Forest", "Plains", "Swamp", "Wastes", "Shock", "Lightning Bolt", "Unsummon", "Doom Blade",
	"Divination", "Swords to Plowshares", "Naturalize", "Isamaru, Hound of Konda", "Raise the Alarm", "Wall of Stone", "Goblin Tinkerer", "Llanowar Elves", "Runeclaw Bear", "Craw Wurm"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1

var db: CardDatabase


## Dice that show what the test wants, then random ones.
class Loaded extends RngStream:
	var next: Array = []

	func randi_range(from: int, to: int) -> int:
		return int(next.pop_front()) if not next.is_empty() else super.randi_range(from, to)


func suite_name() -> String:
	return "engine_fair"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES + Fair.ATTRACTIONS + Fair.SHEETS))


func _game() -> RulesEngine:
	var e := Play.new_game(db)
	e.cards = db
	var dice := Loaded.new()
	dice.setup(7)
	e.state.rng = dice
	return e


func _dice(e: RulesEngine, shows: Array) -> void:
	(e.state.rng as Loaded).next = shows.duplicate()


## Player 0's Attraction deck, the first one on top.
func _booths(e: RulesEngine, names: Array) -> void:
	e.state.players[0].attractions_ready = true
	e.state.players[0].attraction_deck = names.map(func(n: String) -> CardDefinition: return db.definition_for(n))


## An Attraction of player 0's, open.
func _ride(e: RulesEngine, card: String) -> GameObject:
	return Play.put(e, db, 0, BF, card)


func _visit(e: RulesEngine, shows: int, answer: Callable = Callable()) -> void:
	_dice(e, [shows])
	Fair.main_phase(e, 0)
	Play.resolve(e, answer)


## The three sheets player 0 uses this game.
func _sheets(e: RulesEngine, names: Array) -> void:
	e.state.players[0].sheet_names = names
	Fair.stickers(e, 0)


func _sticker(e: RulesEngine, sheet: String, kind: String, nth: int = 0) -> Dictionary:
	return Fair.stickers(e, 0).filter(func(s: Dictionary) -> bool: return str(s["sheet"]) == sheet and str(s["kind"]) == kind)[nth]


## Answers for "Put a sticker on which one?", "Which sticker goes on ...?", "Where does the word go?"
func _put_it(st: Dictionary, on: GameObject = null, at: int = 0) -> Callable:
	return func(d: PlayerDecision) -> Variant:
		if str(d.prompt).begins_with("Put a sticker on which"):
			return on.object_id
		if str(d.prompt).begins_with("Which sticker"):
			return st["id"]
		if str(d.prompt).begins_with("Where does the word"):
			return at
		return null


## Forgets the triggers that are waiting (what came in was only put there).
func _quiet(e: RulesEngine) -> void:
	e.process_zone_events()
	(e.state.stack as MagicStack).entries.clear()


func _next_turn(e: RulesEngine, step: int, answer: Callable = Callable()) -> void:
	if e.state.step == EngineEnums.Step.UPKEEP:
		Play.to_step(e, EngineEnums.Step.DRAW, answer)
	Play.to_step(e, EngineEnums.Step.UPKEEP, answer)
	if step != EngineEnums.Step.UPKEEP:
		Play.to_step(e, step, answer)


func test_all_lines_read() -> void:
	for n in CARDS + Fair.ATTRACTIONS + Fair.SHEETS:
		var d := db.definition_for(str(n))
		assert_true(d != null, "in the catalog: %s" % n)
		if d != null:
			assert_eq(Array(db.unread_lines(d)), [], "every line of %s" % n)


# --- Attractions --------------------------------------------------------------------------------------------------------------------------------

func test_an_attraction_deck_is_one_of_each() -> void:
	var e := _game()
	assert_eq(Fair.deck(e, 0).size(), 22, "one of each Attraction that's legal in Commander")
	assert_eq(Array(db.definition_for("Ferris Wheel").lights), [4, 5, 6], "its lit numbers come from the catalog")
	for d in Fair.deck(e, 0):
		assert_true((d as CardDefinition).lights.has(6) and not (d as CardDefinition).lights.has(1), "%s: 6 is always lit, 1 never" % (d as CardDefinition).name)


func test_open_two_and_visit_at_the_start_of_the_main_phase() -> void:
	var e := _game()
	_booths(e, ["Information Booth", "Concession Stand", "Fortune Teller"])
	Play.lands(e, db, 0, "Swamp", 4)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Step Right Up")).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Information Booth") != null and Play.on_battlefield(e, 0, "Concession Stand") != null, "the top two are open")
	assert_eq(e.state.players[0].attraction_deck.size(), 1)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(e.state.active_player_id, 1)
	_next_turn(e, EngineEnums.Step.DRAW)
	var cards := Play.hand(e, 0)
	_dice(e, [2])
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), cards + 1, "Information Booth has 2 lit: draw a card")
	assert_eq(Play.tokens(e, 0), 1, "Concession Stand too: a Food token")


func test_a_number_that_is_not_lit_visits_nothing() -> void:
	var e := _game()
	_ride(e, "Information Booth")
	var cards := Play.hand(e, 0)
	_visit(e, 3)
	assert_eq(Play.hand(e, 0), cards)
	_visit(e, 6)
	assert_eq(Play.hand(e, 0), cards + 1)


func test_an_attraction_goes_to_the_junkyard() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Plains", 2)
	var booth := _ride(e, "Information Booth")
	e.destroy_permanent(booth)
	Play.resolve(e)
	assert_eq(Play.on_battlefield(e, 0, "Information Booth"), null)
	assert_eq(e.state.players[0].junkyard.size(), 1, "in the junkyard")
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Information Booth"), 0, "not in the graveyard")
	var stand := _ride(e, "Concession Stand")
	e.state.zones.move(stand.object_id, HAND, 0)
	assert_eq(Play.count_in(e, HAND, 0, "Concession Stand"), 0, "nor can it go to a hand")
	assert_eq(e.state.players[0].junkyard.size(), 2)
	var teller := _ride(e, "Fortune Teller")
	e.state.zones.move(teller.object_id, EXILE, 0)
	assert_eq(Play.count_in(e, EXILE, 0, "Fortune Teller"), 1, "exile is where it can go")


func test_every_visit_does_something_the_engine_knows() -> void:
	for n in Fair.ATTRACTIONS:
		var e := _game()
		Play.put(e, db, 0, BF, "Grizzly Bears")
		Play.put(e, db, 0, BF, "Hill Giant")
		Play.put(e, db, 1, BF, "Serra Angel")
		Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
		_booths(e, ["Information Booth"])
		_ride(e, str(n))
		_visit(e, 6)
		assert_eq(e.executor.unhandled, {}, "%s" % n)
		assert_eq(int(e.state.players[0].turn_facts.get("visited", 0)), 1, "%s was visited" % n)


func test_bounce_chamber_takes_the_least_tough() -> void:
	var e := _game()
	_ride(e, "Bounce Chamber")
	Play.put(e, db, 0, BF, "Ornithopter")
	Play.put(e, db, 1, BF, "Serra Angel")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	_visit(e, 2)
	assert_eq(Play.count_in(e, HAND, 1, "Grizzly Bears"), 1, "toughness 2 is the lowest among theirs")
	assert_true(Play.on_battlefield(e, 1, "Serra Angel") != null and Play.on_battlefield(e, 1, "Hill Giant") != null)


func test_drop_tower_until_somebody_rolls_a_one() -> void:
	var e := _game()
	_ride(e, "Drop Tower")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_visit(e, 3)
	assert_true(e.has_keyword(bears, "Flying"))
	_visit(e, 5)
	assert_true(e.has_keyword(bears, "Flying"), "a 5 changes nothing")
	_visit(e, 1)
	assert_false(e.has_keyword(bears, "Flying"), "a 1 brings it down")


func test_ferris_wheel_keeps_it_until_a_low_roll() -> void:
	var e := _game()
	_ride(e, "Ferris Wheel")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_visit(e, 4)
	assert_true(angel.phased_out)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_true(angel.phased_out, "its controller's untap step doesn't bring it back")
	_visit(e, 5)
	assert_true(angel.phased_out)
	_visit(e, 3)
	assert_false(angel.phased_out, "a 3 does")
	assert_true(Play.on_battlefield(e, 1, "Serra Angel") != null)
	_visit(e, 4)
	assert_false(angel.phased_out, "it has been on that wheel already")


func test_pick_a_beeble() -> void:
	var e := _game()
	_booths(e, ["Information Booth"])
	var game := _ride(e, "Pick-a-Beeble")
	_dice(e, [2, 4])
	Fair.main_phase(e, 0)
	Play.resolve(e)
	assert_eq(int(game.counters.get("luck", 0)), 4)
	assert_eq(Play.tokens(e, 0), 1)
	_dice(e, [3, 2])
	Fair.main_phase(e, 0)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 4, "a second Treasure, and two for the prize")
	assert_eq(Play.on_battlefield(e, 0, "Pick-a-Beeble"), null, "sacrificed")
	assert_true(Play.on_battlefield(e, 0, "Information Booth") != null, "and the next one is open")


func test_swinging_ship_second_combat() -> void:
	var e := _game()
	_ride(e, "Swinging Ship")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	bears.summoned_this_turn = false
	_visit(e, 2)
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.END_COMBAT), "")
	assert_eq(Play.life(e, 1), 38)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_false(bears.tapped, "untapped for the second one")
	assert_eq(Play.combat(e, [bears]), "")
	assert_eq(Play.life(e, 1), 36)


func test_tunnel_of_love() -> void:
	for love in [true, false]:
		var e := _game()
		_ride(e, "Tunnel of Love")
		Play.put(e, db, 0, BF, "Hill Giant")
		Play.put(e, db, 1, BF, "Grizzly Bears")
		e.interactive_seats = [0]
		_visit(e, 6, func(d: PlayerDecision) -> Variant: return love if d.kind == &"OPTIONAL_YES_NO" else null)
		if love:
			assert_eq(Play.count_in(e, EXILE, 0, "Hill Giant") + Play.count_in(e, EXILE, 1, "Grizzly Bears"), 2)
			Play.to_step(e, EngineEnums.Step.END)
			Play.resolve(e)
			assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null and Play.on_battlefield(e, 1, "Grizzly Bears") != null, "both are back, each with its owner")
		else:
			assert_eq(Play.count_in(e, GRAVEYARD, 1, "Grizzly Bears"), 1, "they fought")
			assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null)


func test_what_cares_about_the_fair() -> void:
	var e := _game()
	_booths(e, ["Information Booth", "Concession Stand", "Clown Extruder", "Trash Bin"])
	Play.put(e, db, 0, GRAVEYARD, "\"Lifetime\" Pass Holder")
	var soul := Play.put(e, db, 0, BF, "Soul Swindler")
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Information Booth") != null, "Soul Swindler opens one")
	assert_false(e.has_keyword(soul, "Indestructible"))
	var gamer := Play.put(e, db, 0, BF, "The Most Dangerous Gamer")
	Play.resolve(e)
	assert_eq(int(gamer.counters.get("+1/+1", 0)), 1, "one opened, one counter")
	_visit(e, 6)
	assert_true(e.has_keyword(soul, "Indestructible"), "visited this turn")
	assert_true(Play.on_battlefield(e, 0, "\"Lifetime\" Pass Holder") != null, "a 6 brings the pass holder back")


func test_black_hole_and_the_squatters_count_visits() -> void:
	var e := _game()
	_booths(e, ["Clown Extruder", "Trash Bin"])
	for n in ["Information Booth", "Fortune Teller"]:
		_ride(e, n)
	Play.lands(e, db, 0, "Swamp", 4)
	var hunter := Play.put(e, db, 0, BF, "Squirrel Squatters")
	hunter.summoned_this_turn = false
	Play.resolve(e)
	_visit(e, 2)
	assert_eq(int(e.state.players[0].turn_facts.get("visited", 0)), 3, "all three have 2 lit")
	var made := Play.tokens(e, 0)
	var foes := ["Grizzly Bears", "Hill Giant", "Serra Angel", "Craw Wurm"].map(func(n: String) -> GameObject: return Play.put(e, db, 1, BF, n))
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Black Hole"), foes.map(func(o: GameObject) -> int: return o.object_id)).ok)
	Play.resolve(e)
	assert_eq((e.state.zones.get_zone(GRAVEYARD, 1) as Zone).size(), 4, "one, and three more for the three visits")
	assert_eq(Play.combat(e, [hunter], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq(Play.tokens(e, 0), made + 3, "three Squirrels")


func test_monitor_monitor_rerolls_once() -> void:
	var e := _game()
	_booths(e, ["Fortune Teller"])
	Play.lands(e, db, 0, "Wastes", 3)
	_ride(e, "Information Booth")
	Play.put(e, db, 0, BF, "Monitor Monitor")
	Play.resolve(e)
	e.interactive_seats = [0]
	var cards := Play.hand(e, 0)
	_dice(e, [1, 2])
	Fair.main_phase(e, 0)
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return 0 if str(d.prompt).contains("reroll") else null)
	assert_eq(Play.hand(e, 0), cards + 1, "the 1 became a 2")
	var asked := [0]
	_dice(e, [1])
	Fair.main_phase(e, 0)
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		asked[0] += 1 if str(d.prompt).contains("reroll") else 0
		return null)
	assert_eq(asked[0], 0, "once each turn")


func test_myra_and_her_side_show() -> void:
	var e := _game()
	_booths(e, ["Information Booth"])
	Play.lands(e, db, 0, "Mountain", 4)
	var myra := Play.put(e, db, 0, BF, "Myra the Magnificent")
	myra.summoned_this_turn = false
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [FACE]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 37)
	var booth := Play.on_battlefield(e, 0, "Information Booth")
	assert_true(booth != null, "a spell from hand opens an Attraction")
	var bolt: GameObject = e.state.objects[e.state.zones.get_zone(GRAVEYARD, 0).object_ids[0]]
	assert_true(Play.activate(e, 0, myra, Play.ability(myra), [bolt.object_id], {"x": 1}).ok)
	Play.resolve(e)
	assert_eq(int(booth.counters.get("midway", 0)), 1)
	assert_eq(Play.count_in(e, EXILE, 0, "Lightning Bolt"), 1)
	_visit(e, 2)
	assert_eq(Play.life(e, 1), 34, "the visit copies the Bolt, cast for nothing")
	_visit(e, 2)
	assert_eq(Play.life(e, 1), 31, "every visit")


# --- Stickers -----------------------------------------------------------------------------------------------------------------------------------

func test_three_sheets_of_ten() -> void:
	var e := _game()
	assert_eq(Fair.stickers(e, 0).size(), 30)
	for kind in {"NAME": 9, "ART": 9, "ABILITY": 6, "PT": 6}:
		assert_eq(Fair.stickers(e, 0).filter(func(s: Dictionary) -> bool: return str(s["kind"]) == kind).size(), {"NAME": 9, "ART": 9, "ABILITY": 6, "PT": 6}[kind], kind)
	assert_eq(Fair.SHEETS.size(), 48)


func test_a_size_sticker_costs_tickets_and_stays_in_public_zones() -> void:
	var e := _game()
	_sheets(e, ["Playable Delusionary Hydra", "Carnival Elephant Meteor", "Night Brushwagg Ringmaster"])
	e.interactive_seats = [0]
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var size := _sticker(e, "Playable Delusionary Hydra", "PT")
	Play.put(e, db, 0, BF, "Stiltstrider")
	Play.resolve(e, _put_it(size, bears))
	assert_eq([e.power_of(bears), e.toughness_of(bears)], [1, 5], "{TK}{TK} — 1/5")
	assert_eq(e.state.players[0].tickets, 0, "both tickets are spent")
	e.add_counters(bears, "+1/+1", 1, 0)
	assert_eq([e.power_of(bears), e.toughness_of(bears)], [2, 6], "it's the base size: a counter still counts")
	e.destroy_permanent(bears)
	Play.resolve(e)
	var dead: GameObject = e.state.objects[int(size["on"])]
	assert_eq(dead.zone, GRAVEYARD, "it stays on the card in the graveyard")
	var back: GameObject = e.state.zones.move(dead.object_id, BF, 0)
	assert_eq([e.power_of(back), e.toughness_of(back)], [1, 5], "and works again")
	var held: GameObject = e.state.zones.move(back.object_id, HAND, 0)
	assert_eq(int(size["on"]), 0, "a hand is hidden: back on its sheet")
	var again: GameObject = e.state.zones.move(held.object_id, BF, 0)
	assert_eq([e.power_of(again), e.toughness_of(again)], [2, 2])


func test_a_sticker_you_cannot_pay_for_is_not_offered() -> void:
	var e := _game()
	_sheets(e, ["Night Brushwagg Ringmaster", "Sassy Gremlin Blood", "Notorious Sliver War"])
	e.interactive_seats = [0]
	Play.put(e, db, 0, BF, "Stiltstrider")
	var offered := []
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		if str(d.prompt).begins_with("Which sticker"):
			offered.append_array(d.candidates)
		return null)
	assert_false(offered.has(_sticker(e, "Night Brushwagg Ringmaster", "PT", 1)["id"]), "10/10 costs six tickets")
	assert_true(offered.has(_sticker(e, "Night Brushwagg Ringmaster", "ABILITY")["id"]), "menace costs two")


func test_ability_stickers() -> void:
	var e := _game()
	_sheets(e, ["Night Brushwagg Ringmaster", "Demonic Tourist Laser", "Playable Delusionary Hydra"])
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	Fair.place(e, 0, _sticker(e, "Night Brushwagg Ringmaster", "ABILITY"), bears, true)
	assert_true(e.has_keyword(bears, "Menace"))
	Fair.place(e, 0, _sticker(e, "Night Brushwagg Ringmaster", "ABILITY", 1), bears, true)
	e.destroy_permanent(bears)
	Play.resolve(e)
	var back := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(back != null, "persist brings it back")
	assert_eq(e.power_of(back), 1, "with a -1/-1 counter")
	assert_true(e.has_keyword(back, "Menace"), "and its stickers")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	giant.summoned_this_turn = false
	Fair.place(e, 0, _sticker(e, "Playable Delusionary Hydra", "ABILITY", 1), giant, true)
	var cards := Play.hand(e, 0)
	assert_eq(Play.combat(e, [giant], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq([Play.hand(e, 0), Play.life(e, 0)], [cards + 1, 43], "Whenever ~ attacks, you gain 3 life and draw a card")


func test_an_outlast_sticker() -> void:
	var e := _game()
	_sheets(e, ["Demonic Tourist Laser", "Goblin Coward Parade", "Slimy Burrito Illusion"])
	Play.lands(e, db, 0, "Wastes", 1)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	bears.summoned_this_turn = false
	Fair.place(e, 0, _sticker(e, "Demonic Tourist Laser", "ABILITY"), bears, true)
	var ways := e.kw.special_actions(0).filter(func(a: GameAction) -> bool: return a.object_id == bears.object_id)
	assert_eq(ways.size(), 1, "outlast {1} can be used")
	assert_true(e.submit(ways[0]).ok)
	Play.resolve(e)
	assert_eq(int(bears.counters.get("+1/+1", 0)), 1)


func test_every_ability_sticker_gives_something() -> void:
	var e := _game()
	for n in Fair.SHEETS:
		for st in Fair.on_sheet(db.definition_for(n)):
			if str(st["kind"]) != "ABILITY":
				continue
			var what := Fair.gives(str(st["text"]))
			assert_true(not (what.get("keywords", []) as Array).is_empty() or what.has("grant") or not LayerManager.granted_abilities(str(what.get("text", ""))).is_empty(), "%s: %s" % [n, st["text"]])
	assert_true(e != null)


func test_name_stickers_change_the_name() -> void:
	var e := _game()
	_sheets(e, ["Ancestral Hot Dog Minotaur", "Eternal Acrobat Toast", "Yawgmoth Merfolk Soul"])
	var goblin := Play.put(e, db, 0, BF, "_____ Goblin")
	_quiet(e)
	Fair.place(e, 0, _sticker(e, "Eternal Acrobat Toast", "NAME", 2), goblin, true, 0)
	assert_eq(Fair.name_of(goblin), "Toast Goblin", "the word goes over the blank")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	Fair.place(e, 0, _sticker(e, "Ancestral Hot Dog Minotaur", "NAME", 1), bears, true, 1)
	assert_eq(Fair.name_of(bears), "Grizzly Hot Dog Bears")
	## (CR 704.5j: two legendary permanents with different names now)
	var one := Play.put(e, db, 0, BF, "Isamaru, Hound of Konda")
	Fair.place(e, 0, _sticker(e, "Yawgmoth Merfolk Soul", "NAME", 1), one, true, 0)
	Play.put(e, db, 0, BF, "Isamaru, Hound of Konda")
	e.sba.check(e)
	assert_eq(Play.count_in(e, BF, 0, "Isamaru, Hound of Konda"), 2, "no legend rule for them")
	assert_false(e.state.mode == EngineEnums.EngineMode.CHOOSING_SBA)


func test_vowels_on_the_sticker() -> void:
	assert_eq([Fair.unique_vowels("Eternal"), Fair.unique_vowels("Mystic"), Fair.unique_vowels("Hot")], [2, 2, 1])
	var e := _game()
	_sheets(e, ["Eternal Acrobat Toast", "Ancestral Hot Dog Minotaur", "Yawgmoth Merfolk Soul"])
	e.interactive_seats = [0]
	Play.put(e, db, 0, BF, "_____ Goblin")
	Play.resolve(e, _put_it(_sticker(e, "Eternal Acrobat Toast", "NAME", 1)))
	assert_eq(e.mana.pool(0).r, 2, "Acrobat: a and o")
	Play.put(e, db, 0, LIBRARY, "Divination")
	var cards := Play.hand(e, 0)
	Play.put(e, db, 0, BF, "Wizards of the _____")
	Play.resolve(e, _put_it(_sticker(e, "Eternal Acrobat Toast", "NAME", 0)))
	assert_eq(Play.hand(e, 0), cards + 1, "one of the top two")


func test_wolf_and_its_reflexive_trigger() -> void:
	var e := _game()
	_sheets(e, ["Eternal Acrobat Toast", "Ancestral Hot Dog Minotaur", "Yawgmoth Merfolk Soul"])
	e.interactive_seats = [0]
	Play.put(e, db, 1, BF, "Llanowar Elves")
	Play.put(e, db, 1, BF, "Llanowar Elves")
	Play.put(e, db, 0, BF, "Wolf in _____ Clothing")
	Play.resolve(e, _put_it(_sticker(e, "Ancestral Hot Dog Minotaur", "NAME", 3 - 1)))
	assert_eq((e.state.zones.get_zone(GRAVEYARD, 1) as Zone).size(), 2, "Minotaur has four different vowels: both get -1/-1")


func test_letters_in_name_stickers() -> void:
	var e := _game()
	_sheets(e, ["Contortionist Otter Storm", "Ancestral Hot Dog Minotaur", "Yawgmoth Merfolk Soul"])
	var fire := Play.put(e, db, 0, BF, "_____ Balls of Fire")
	_quiet(e)
	Fair.place(e, 0, _sticker(e, "Contortionist Otter Storm", "NAME"), fire, true, 0)
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return FACE if d.candidates.has(FACE) else null)
	assert_eq(Play.life(e, 1) + Play.life(e, 0), 80 - 3, "Contortionist: three o's")
	var rocket := Play.put(e, db, 0, BF, "_____ _____ Rocketship")
	_quiet(e)
	rocket.summoned_this_turn = false
	Fair.place(e, 0, _sticker(e, "Ancestral Hot Dog Minotaur", "NAME", 3 - 1), rocket, true, 0)
	Fair.place(e, 0, _sticker(e, "Yawgmoth Merfolk Soul", "NAME", 1), rocket, true, 1)
	assert_eq(Fair.name_of(rocket), "Minotaur Merfolk Rocketship")


func test_wee_champion_and_the_airbrusher() -> void:
	var e := _game()
	_sheets(e, ["Contortionist Otter Storm", "Ancestral Hot Dog Minotaur", "Yawgmoth Merfolk Soul"])
	var champ := Play.put(e, db, 0, BF, "Wee Champion")
	Play.put(e, db, 0, BF, "Goblin Airbrusher")
	Fair.place(e, 0, _sticker(e, "Contortionist Otter Storm", "NAME"), champ, true, 0)
	Play.resolve(e)
	assert_eq([e.power_of(champ), int(champ.counters.get("+1/+1", 0)), Play.tokens(e, 0)], [1, 0, 1])
	Fair.place(e, 0, _sticker(e, "Contortionist Otter Storm", "ART"), champ, true, 0)
	Play.resolve(e)
	assert_eq([e.power_of(champ), int(champ.counters.get("+1/+1", 0)), Play.tokens(e, 0)], [2, 1, 3], "an art sticker: a counter, and two Treasures")


func test_stickers_somebody_else_has_the_abilities_of() -> void:
	var e := _game()
	_sheets(e, ["Night Brushwagg Ringmaster", "Trendy Circus Pirate", "Playable Delusionary Hydra"])
	Play.lands(e, db, 0, "Plains", 6)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var lizard := Play.put(e, db, 0, BF, "Clandestine Chameleon")
	_quiet(e)
	Fair.place(e, 0, _sticker(e, "Night Brushwagg Ringmaster", "ABILITY"), bears, true)
	e.sba.check(e)
	assert_true(e.has_keyword(lizard, "Menace"), "the sticker is on Grizzly Bears")
	e.destroy_permanent(bears)
	e.sba.check(e)
	assert_true(e.has_keyword(lizard, "Menace"), "or on a card in the graveyard")
	e.state.zones.move(int(_sticker(e, "Night Brushwagg Ringmaster", "ABILITY")["on"]), HAND, 0)
	e.sba.check(e)
	assert_false(e.has_keyword(lizard, "Menace"))
	e.interactive_seats = [0]
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Pin Collection"), [], {"x": 2}).ok)
	Play.resolve(e, _put_it(_sticker(e, "Trendy Circus Pirate", "ABILITY")))
	var pins := Play.on_battlefield(e, 0, "Pin Collection")
	assert_eq(int(_sticker(e, "Trendy Circus Pirate", "ABILITY")["on"]), pins.object_id, "deathtouch, for no tickets")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	assert_true(Play.activate(e, 0, pins, Play.ability(pins), [giant.object_id]).ok)
	Play.resolve(e)
	e.sba.check(e)
	assert_true(e.has_keyword(giant, "Deathtouch"))
	assert_eq(e.power_of(giant), 4)


func test_a_sticker_that_lets_you_cast_it_from_the_graveyard() -> void:
	var e := _game()
	_sheets(e, ["Eldrazi Guacamole Tightrope", "Trendy Circus Pirate", "Playable Delusionary Hydra"])
	Play.lands(e, db, 0, "Forest", 2)
	var bears := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	Fair.place(e, 0, _sticker(e, "Eldrazi Guacamole Tightrope", "ABILITY", 1), bears, true)
	var ways := e.kw.cast_options(0, bears) if e.kw.has_method("cast_options") else []
	assert_true(Play.cast(e, 0, bears, [], {"mode": "own_cast", "own_idx": 0}).ok, "%s" % [ways])
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null)
	assert_eq(Play.life(e, 0), 38, "2 life in addition")


func test_things_that_look_for_stickers() -> void:
	var e := _game()
	_sheets(e, ["Trendy Circus Pirate", "Ancestral Hot Dog Minotaur", "Playable Delusionary Hydra"])
	Play.lands(e, db, 0, "Island", 3)
	var winner := Play.put(e, db, 0, BF, "Big Winner")
	var sheep := Play.put(e, db, 0, BF, "Baaallerina")
	_quiet(e)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_false(e.has_keyword(winner, "Trample"))
	Fair.place(e, 0, _sticker(e, "Trendy Circus Pirate", "NAME"), bears, true, 0)
	assert_true(e.has_keyword(winner, "Trample"), "a stickered permanent")
	assert_true(Play.activate(e, 0, sheep, Play.ability(sheep), [bears.object_id]).ok)
	Play.resolve(e)
	assert_true(e.has_keyword(bears, "Flying"))
	Play.lands(e, db, 0, "Island", 3)
	var plain := Play.put(e, db, 0, BF, "Hill Giant")
	assert_false(Play.activate(e, 0, sheep, Play.ability(sheep), [plain.object_id]).ok, "no name sticker on that one")


func test_totals_and_counts() -> void:
	var e := _game()
	_sheets(e, ["Trendy Circus Pirate", "Ancestral Hot Dog Minotaur", "Playable Delusionary Hydra"])
	var roxi := Play.put(e, db, 0, BF, "Roxi, Publicist to the Stars")
	_quiet(e)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_eq(e.power_of(roxi), 0)
	Fair.place(e, 0, _sticker(e, "Trendy Circus Pirate", "ART"), bears, true)
	Fair.place(e, 0, _sticker(e, "Trendy Circus Pirate", "ART", 1), Play.put(e, db, 0, GRAVEYARD, "Hill Giant"), true)
	assert_eq(e.power_of(roxi), 2, "a permanent and a card in the graveyard")
	Fair.place(e, 0, _sticker(e, "Trendy Circus Pirate", "PT"), bears, true)
	Fair.place(e, 0, _sticker(e, "Playable Delusionary Hydra", "PT", 1), roxi, true)
	var frog := Play.put(e, db, 0, BF, "Ambassador Blorpityblorpboop")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq([e.power_of(frog), e.toughness_of(frog)], [9, 5], "5/1 and 4/4")


func test_ancestral_name_on_an_aura() -> void:
	var e := _game()
	_sheets(e, ["Contortionist Otter Storm", "Ancestral Hot Dog Minotaur", "Playable Delusionary Hydra"])
	e.interactive_seats = [0]
	Play.lands(e, db, 0, "Forest", 2)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Ornithopter")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Fight the _____ Fight"), [bears.object_id]).ok)
	Play.resolve(e, _put_it(_sticker(e, "Contortionist Otter Storm", "NAME")))
	assert_eq(e.toughness_of(bears), 4, "Contortionist has more than eight letters: +0/+2")
	assert_eq(Play.on_battlefield(e, 0, "Fight the _____ Fight").attached_to, bears.object_id)
	assert_eq(Play.on_battlefield(e, 1, "Ornithopter"), null, "and they fought")


func test_last_voyage() -> void:
	var e := _game()
	_sheets(e, ["Contortionist Otter Storm", "Ancestral Hot Dog Minotaur", "Playable Delusionary Hydra"])
	e.interactive_seats = [0]
	Play.lands(e, db, 0, "Swamp", 4)
	Play.put(e, db, 0, GRAVEYARD, "Craw Wurm")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Last Voyage of the _____")).ok)
	Play.resolve(e, _put_it(_sticker(e, "Contortionist Otter Storm", "NAME", 2)))
	var wurm := Play.on_battlefield(e, 0, "Craw Wurm")
	assert_true(wurm != null, "back from the graveyard")
	assert_eq(Play.on_battlefield(e, 0, "Last Voyage of the _____").attached_to, wurm.object_id)
	assert_eq(e.power_of(wurm), 8, "Storm has fewer than eight letters: +2/+0")


# --- Decks --------------------------------------------------------------------------------------------------------------------------------------

func test_a_deck_list_with_attractions_and_sheets() -> void:
	var text := "1 Myra the Magnificent\n99 Mountain\n\nAttractions\n" + "\n".join(PackedStringArray(Fair.ATTRACTIONS.slice(0, 10).map(func(n: String) -> String: return "1 " + n))) \
		+ "\nStickers\n" + "\n".join(PackedStringArray(Fair.SHEETS.slice(0, 4).map(func(n: String) -> String: return "1 " + n)))
	var deck := TextDeckParser.new().parse(text)
	assert_eq(deck.total_cards(), 114)
	var rows := {}
	for n in deck.unique_names():
		var d := db.definition_for(n)
		rows[n] = {"name": n, "type_line": d.type_line, "commander_legal": true, "color_identity": Array(d.color_identity)}
	var checked := CommanderValidator.new().validate(deck, rows)
	assert_eq(int(checked["total"]), 100, "Attractions and sticker sheets aren't part of the hundred")
	assert_eq(Array(checked["warnings"]).filter(func(w: String) -> bool: return w.contains("sticker sheets")).size(), 1, "four sheets are too few")
	assert_eq(Array(checked["warnings"]).filter(func(w: String) -> bool: return w.contains("Attractions")).size(), 0)
