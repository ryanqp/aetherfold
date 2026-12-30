@tool
extends McpTestSuite
## The rules of DuneWords and DuneEffects on real cards, second half: attacks, turns and answers to the other player's spells.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := [
	"Wildfire Devils", "Invasion of Alara // Awaken the Maelstrom", "Djinn of Wishes", "Ashaya's Enduring Bond", "Protection Racket", "Savage Summoning",
	"Greater Gargadon", "Arcane Bombardment", "Whirlwind Technique", "The Fourteenth Doctor", "Yenna, Redtooth Regent", "Elspeth Conquers Death", "Blaze of Glory",
	"Chef's Kiss", "Requiem Monolith", "Avatar Roku, Firebender", "Invoke Despair", "Spelunking", "Raiding Party", "Hall of Echoes", "Shizuko, Caller of Autumn",
	"Brilliant Ultimatum", "Countryside Crusher", "Peace in Our Time", "Strongarm Tactics", "Jace, Mirror Mage", "SOLDIER Military Program", "Angel's Trumpet", "Unforge",
	"Rona's Vortex", "Steer Clear", "Grim Reminder", "Teferi, Who Slows the Sunset", "Convergence of Dominion", "Taranika, Akroan Veteran", "Portcullis", "The Ur-Sphinx",
	"Zaffai, Thunder Conductor", "Brainstealer Dragon", "Love on the Battlefield", "Haunt the Network", "Sengir Nosferatu", "Elenda, Saint of Dusk", "Blim, Comedic Genius",
	"Orim's Touch", "Exotic Pets", "Phyresis Outbreak", "Monk Class", "Peer Pressure", "Tainted Pact", "Delay", "Song of Blood", "Scythe Specter", "Moorland Rescuer",
	"Visions of Ruin", "Motivated Pony", "Borderland Explorer", "The Motherlode, Excavator", "Bre of Clan Stoutarm", "Kirtar's Wrath", "Vendilion Clique", "Cavernous Maw",
	"Desertion", "Muse Vortex", "Grub, Storied Matriarch // Grub, Notorious Auntie", "The Rise of Sozin // Fire Lord Sozin", "Tibalt's Trickery", "Tishana's Tidebinder",
	"Consuming Ferocity", "Paradox Surveyor", "Conjurer's Mantle", "Ziatora's Envoy", "Radagast the Brown", "Call to the Kindred", "The Biblioplex", "Invasive Surgery",
	"Descendants' Fury"]
const BODIES := [
	"Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Swamp", "Shock", "Lightning Bolt", "Serra Angel", "Bonesplitter", "Sol Ring", "Divination",
	"Goblin Piker", "Shivan Dragon", "Counterspell", "Savannah Lions", "Holy Strength", "Murder", "Raging Goblin", "Royal Assassin", "Ironclaw Orcs", "The Eleventh Doctor",
	"Fierce Witchstalker", "Trained Arynx", "Pacifism", "Darksteel Myr", "Isamaru, Hound of Konda", "Memnite"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_dune_more"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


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


# --- Cards -------------------------------------------------------------------------------------------------------------

func test_avatar_roku() -> void:
	var e := _game()
	var roku := Play.put(e, db, 0, BF, "Avatar Roku, Firebender")
	_quiet(e)
	assert_eq(Play.combat(e, [roku], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	_use(e, roku, 0, [roku.object_id])
	_use(e, roku, 0, [roku.object_id])
	assert_eq([_pt(e, roku), _tapped(e)], [[12, 6], 1], "with the six {R} of the attack")


func test_shizuko() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Shizuko, Caller of Autumn")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([e.mana.pool(1).g, e.mana.pool(0).g], [3, 0], "it's still there in the main phase")


func test_brilliant_ultimatum() -> void:
	var e := _game()
	_stack(e, 0, ["Serra Angel", "Grizzly Bears", "Hill Giant", "Goblin Piker", "Savannah Lions"])
	_cast(e, "Brilliant Ultimatum")
	var on := 0
	for n in ["Serra Angel", "Grizzly Bears", "Hill Giant", "Goblin Piker", "Savannah Lions"]:
		on += _have(e, 0, [n])[0]
	assert_true(on >= 1 and on < 5, "one of the piles: %d" % on)


func test_countryside_crusher() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Countryside Crusher")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	_stack(e, 0, ["Mountain", "Forest", "Grizzly Bears"])
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_plus(giant), _in(e, GRAVEYARD, 0, ["Mountain", "Forest"]), _in(e, HAND, 0, ["Grizzly Bears"])], [2, [1, 1], [1]])


func test_peace_in_our_time() -> void:
	var e := _game()
	var peace := Play.put(e, db, 0, BF, "Peace in Our Time")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq([Play.hand(e, 0), int(peace.counters.get("peace", 0))], [1, 1])
	assert_true(Play.combat(e, [giant]) != "", "can't attack")
	peace.counters["peace"] = 12
	_next_turn(e, EngineEnums.Step.DRAW)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_true(e.state.players[1].lost)


func test_soldier_military_program() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "SOLDIER Military Program")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1)


func test_angels_trumpet() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Angel's Trumpet")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [bears]), "")
	assert_true(not bears.tapped, "vigilance")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([giant.tapped, bears.tapped, Play.life(e, 0)], [true, false, 39])


func test_taranika() -> void:
	var e := _game()
	var taranika := Play.put(e, db, 0, BF, "Taranika, Akroan Veteran")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	bears.tapped = true
	_quiet(e)
	assert_eq(Play.combat(e, [taranika], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([bears.tapped, _pt(e, bears), e.has_keyword(bears, "Indestructible")], [false, [4, 4], true])


func test_portcullis() -> void:
	var e := _game()
	var gate := Play.put(e, db, 0, BF, "Portcullis")
	Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Grizzly Bears")
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [1], "only one other creature")
	_cast(e, "Goblin Piker")
	assert_eq(_in(e, EXILE, 0, ["Goblin Piker"]), [1])
	e.destroy_permanent(gate)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Goblin Piker"]), [1])


func test_ur_sphinx() -> void:
	var e := _game()
	var sphinx := Play.put(e, db, 0, BF, "The Ur-Sphinx")
	_quiet(e)
	_stack(e, 0, ["Serra Angel"])
	_stack(e, 1, ["Grizzly Bears"])
	assert_eq(Play.combat(e, [sphinx], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq(_have(e, 0, ["Serra Angel", "Grizzly Bears"]), [1, 1], "one from each player")


func test_zaffai() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Zaffai, Thunder Conductor")
	_quiet(e)
	_cast(e, "Divination")
	assert_eq(Play.tokens(e, 0), 0)
	_cast(e, "Whirlwind Technique", [ME])
	assert_eq([Play.tokens(e, 0), _pt(e, _token(e, 0)), Play.life(e, 1)], [1, [4, 4], 40])


func test_brainstealer_dragon() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Brainstealer Dragon")
	_quiet(e)
	_stack(e, 1, ["Hill Giant"])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_in(e, EXILE, 1, ["Hill Giant"]), [1])
	_next_turn(e, EngineEnums.Step.DRAW)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	for id in e.state.zones.get_zone(EXILE, 1).object_ids.duplicate():
		if Query.called(e.state.objects[int(id)]) == "Hill Giant":
			assert_true(Play.cast(e, 0, e.state.objects[int(id)]).ok)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Hill Giant"]), Play.life(e, 1)], [[1], 36])


func test_love_on_the_battlefield() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Love on the Battlefield")
	var a := Play.put(e, db, 0, BF, "Hill Giant")
	var b := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [a, b], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([Play.hand(e, 0), e.has_keyword(a, "First Strike"), e.has_keyword(b, "First Strike")], [1, true, true])
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq([_plus(a), _plus(b), Play.life(e, 1)], [1, 1, 35])


func test_elenda() -> void:
	var e := _game()
	var elenda := Play.put(e, db, 0, BF, "Elenda, Saint of Dusk")
	_quiet(e)
	assert_eq([_pt(e, elenda), e.has_keyword(elenda, "Menace")], [[4, 4], false])
	e.gain_life(0, 1)
	assert_eq([_pt(e, elenda), e.has_keyword(elenda, "Menace")], [[5, 5], true])
	e.gain_life(0, 9)
	assert_eq(_pt(e, elenda), [10, 10])
	e.priority.give(e.state, 1)
	assert_true(not Play.cast(e, 1, Play.put(e, db, 1, HAND, "Lightning Bolt"), [elenda.object_id]).ok, "hexproof from instants")


func test_blim() -> void:
	var e := _game()
	var blim := Play.put(e, db, 0, BF, "Blim, Comedic Genius")
	var piker := Play.put(e, db, 0, BF, "Goblin Piker")
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Shock")
	_quiet(e)
	assert_eq(Play.combat(e, [blim], {}, EngineEnums.Step.POSTCOMBAT_MAIN, func(d: PlayerDecision) -> Variant: return piker.object_id if d.candidates.has(piker.object_id) else null), "")
	if piker.controller_id == 1:
		assert_eq([Play.life(e, 1), Play.life(e, 0), Play.hand(e, 1)], [35, 40, 1])
	else:
		assert_eq([Play.life(e, 0), Play.life(e, 1), Play.hand(e, 1)], [40, 35, 1])


func test_monk_class() -> void:
	var e := _game()
	var cls := Play.put(e, db, 0, BF, "Monk Class")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	var before := _tapped(e)
	_cast(e, "Divination")
	assert_eq(_tapped(e) - before, 2, "the second spell costs {1} less")
	cls.counters["level"] = 2
	_next_turn(e, EngineEnums.Step.DRAW)
	_stack(e, 0, ["Grizzly Bears"])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var card: GameObject = null
	for id in e.state.zones.get_zone(EXILE, 0).object_ids:
		card = e.state.objects[int(id)]
	assert_true(card != null and not Play.cast(e, 0, card).ok, "not before another spell")
	_cast(e, "Shock", [FACE])
	assert_true(Play.cast(e, 0, card).ok)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [1])


func test_song_of_blood() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_stack(e, 0, ["Grizzly Bears", "Serra Angel", "Shock", "Island"])
	_cast(e, "Song of Blood")
	assert_eq(_pt(e, giant), [3, 3])
	assert_eq(Play.combat(e, [giant]), "")
	assert_eq(Play.life(e, 1), 35)


func test_scythe_specter() -> void:
	var e := _game()
	var specter := Play.put(e, db, 0, BF, "Scythe Specter")
	Play.put(e, db, 1, HAND, "Shivan Dragon")
	_quiet(e)
	assert_eq(Play.combat(e, [specter]), "")
	assert_eq([Play.life(e, 1), Play.hand(e, 1)], [30, 0])


func test_moorland_rescuer() -> void:
	var e := _game()
	var knight := Play.put(e, db, 0, BF, "Moorland Rescuer")
	for n in ["Grizzly Bears", "Goblin Piker", "Hill Giant", "Shivan Dragon"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	_quiet(e)
	e.destroy_permanent(knight)
	Play.resolve(e)
	var back := _have(e, 0, ["Grizzly Bears", "Goblin Piker", "Hill Giant", "Shivan Dragon"])
	var power: int = back[0] * 2 + back[1] * 2 + back[2] * 3 + back[3] * 5
	assert_true(power > 0 and power <= 4, str(back))
	assert_eq(_in(e, EXILE, 0, ["Moorland Rescuer"]), [1])


func test_motivated_pony() -> void:
	var e := _game()
	var pony := Play.put(e, db, 0, BF, "Motivated Pony")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [pony, bears], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([_pt(e, pony), _pt(e, bears), bears.tapped], [[4, 4], [3, 3], true])
	e = _game()
	pony = Play.put(e, db, 0, BF, "Motivated Pony")
	bears = Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Fierce Witchstalker")
	assert_eq(Play.combat(e, [pony, bears], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([_pt(e, pony), _pt(e, bears), bears.tapped], [[6, 6], [5, 5], false], "a Food came in")


func test_motherlode() -> void:
	var e := _game()
	for _i in 5:
		Play.put(e, db, 1, BF, "Cavernous Maw")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "The Motherlode, Excavator", [], {}, func(d: PlayerDecision) -> Variant: return FACE if d.candidates.has(FACE) else null)
	assert_eq(e.state.players[0].energy, 5)
	var digger := Play.on_battlefield(e, 0, "The Motherlode, Excavator")
	digger.summoned_this_turn = false
	var giant := Play.on_battlefield(e, 1, "Hill Giant")
	assert_eq(Play.combat(e, [digger], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([e.state.players[0].energy, _have(e, 1, ["Cavernous Maw"]), e.can_block_as(giant.object_id, 1, digger.object_id)], [1, [4], false])


func test_bre() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Bre of Clan Stoutarm")
	_quiet(e)
	e.gain_life(0, 3)
	_stack(e, 0, ["Island", "Grizzly Bears", "Shivan Dragon"])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_have(e, 0, ["Grizzly Bears"]), [1])
	_next_turn(e, EngineEnums.Step.DRAW)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	e.gain_life(0, 3)
	_stack(e, 0, ["Shivan Dragon"])
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_in(e, HAND, 0, ["Shivan Dragon"]), [2], "one drawn, one that costs more than 3")


func test_kirtars_wrath() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Kirtar's Wrath")
	assert_eq([_have(e, 1, ["Hill Giant"]), Play.tokens(e, 0)], [[0], 0])
	e = _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	for _i in 7:
		Play.put(e, db, 0, GRAVEYARD, "Island")
	_quiet(e)
	_cast(e, "Kirtar's Wrath")
	assert_eq([_have(e, 1, ["Hill Giant"]), Play.tokens(e, 0)], [[0], 2], "threshold")


func test_vendilion_clique() -> void:
	var e := _game()
	Play.put(e, db, 1, HAND, "Grizzly Bears")
	Play.put(e, db, 1, HAND, "Plains")
	_cast(e, "Vendilion Clique", [], {}, func(d: PlayerDecision) -> Variant: return FACE if d.candidates.has(FACE) else null)
	assert_eq([_in(e, HAND, 1, ["Grizzly Bears", "Plains", "Island"]), _in(e, LIBRARY, 1, ["Grizzly Bears"])], [[0, 1, 1], [1]])


func test_cavernous_maw() -> void:
	var e := _game()
	var maw := Play.put(e, db, 0, BF, "Cavernous Maw")
	Play.put(e, db, 0, BF, "Cavernous Maw")
	Play.put(e, db, 0, GRAVEYARD, "Cavernous Maw")
	_quiet(e)
	assert_true(not Play.activate(e, 0, maw, Play.ability(maw, &"ACTIVATED", 0)).ok, "two others")
	Play.put(e, db, 0, GRAVEYARD, "Cavernous Maw")
	_quiet(e)
	_use(e, maw, 0)
	assert_eq([_pt(e, maw), e.is_creature_now(maw)], [[3, 3], true])


func test_desertion() -> void:
	var e := _game()
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var spell := _they_start(e, "Hill Giant")
	_cast(e, "Desertion", [spell])
	assert_eq([_have(e, 0, ["Hill Giant"]), _have(e, 1, ["Hill Giant"])], [[1], [0]])


func test_muse_vortex() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Island", 2)
	_stack(e, 0, ["Divination", "Counterspell", "Grizzly Bears"])
	_cast(e, "Muse Vortex", [], {"x": 3})
	assert_eq([Play.hand(e, 0), _in(e, HAND, 0, ["Counterspell"]), _in(e, LIBRARY, 0, ["Grizzly Bears"])], [3, [1], [1]])


func test_grub() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Goblin Piker")
	_cast(e, "Grub, Storied Matriarch")
	assert_eq(_in(e, HAND, 0, ["Goblin Piker"]), [1])
	_next_turn(e, EngineEnums.Step.DRAW)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	var grub := Play.on_battlefield(e, 0, "Grub, Notorious Auntie")
	assert_true(grub != null and grub.front_def is CardDefinition, "transformed")


func test_rise_of_sozin() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, GRAVEYARD, "Shock")
	_stack(e, 1, ["Island", "Shock", "Island"])
	_quiet(e)
	_cast(e, "The Rise of Sozin")
	assert_eq(_have(e, 1, ["Hill Giant"]), [0])
	e.interactive_seats = [0]
	var names := func(d: PlayerDecision) -> Variant: return "Shock" if d.prompt.to_lower().contains("card name") else null
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, names)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, names)
	Play.resolve(e, names)
	assert_eq(_in(e, EXILE, 1, ["Shock"]), [3])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, names)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN, names)
	Play.resolve(e, names)
	var lord := Play.on_battlefield(e, 0, "Fire Lord Sozin")
	assert_true(lord != null and lord.front_def is CardDefinition and e.is_creature_now(lord))


func test_tibalts_trickery() -> void:
	var e := _game()
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_stack(e, 1, ["Island", "Island", "Island", "Island", "Hill Giant", "Grizzly Bears", "Shock"])
	var spell := _they_start(e, "Hill Giant")
	_cast(e, "Tibalt's Trickery", [spell])
	assert_eq([_in(e, GRAVEYARD, 1, ["Hill Giant"]), _have(e, 1, ["Hill Giant", "Grizzly Bears"]), _in(e, EXILE, 1, ["Hill Giant", "Island"])], [[1], [0, 1], [0, 0]])
	var milled := Play.count_in(e, GRAVEYARD, 1, "Island")
	assert_true(milled >= 1 and milled <= 3, str(milled))


func test_tidebinder() -> void:
	var e := _game()
	var killer := Play.put(e, db, 1, BF, "Royal Assassin")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	giant.tapped = true
	_quiet(e)
	e.priority.give(e.state, 1)
	assert_true(Play.activate(e, 1, killer, Play.ability(killer, &"ACTIVATED", 0), [giant.object_id]).ok)
	e.priority.give(e.state, 0)
	_cast(e, "Tishana's Tidebinder")
	assert_eq(_have(e, 0, ["Hill Giant"]), [1], "countered")
	killer.tapped = false
	e.priority.give(e.state, 1)
	assert_true(not Play.activate(e, 1, killer, Play.ability(killer, &"ACTIVATED", 0), [giant.object_id]).ok, "it lost its abilities")


func test_consuming_ferocity() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Consuming Ferocity", [giant.object_id])
	assert_eq(_pt(e, giant), [4, 3])
	giant.counters["+1/+0"] = 2
	_next_turn(e, EngineEnums.Step.DRAW)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq([_in(e, GRAVEYARD, 1, ["Hill Giant"]), Play.life(e, 1)], [[1], 33], "3 + 1 + 3 damage")


func test_paradox_surveyor() -> void:
	var e := _game()
	_stack(e, 0, ["Grizzly Bears", "Muse Vortex", "Shock", "Hill Giant", "Serra Angel"])
	_cast(e, "Paradox Surveyor")
	assert_eq([Play.hand(e, 0), _in(e, HAND, 0, ["Muse Vortex"])], [1, [1]], "it has {X} in its cost")


func test_conjurers_mantle() -> void:
	var e := _game()
	var piker := Play.put(e, db, 0, BF, "Goblin Piker")
	var cloak := Play.put(e, db, 0, BF, "Conjurer's Mantle")
	cloak.attached_to = piker.object_id
	_quiet(e)
	_stack(e, 0, ["Hill Giant", "Shock", "Raging Goblin", "Serra Angel"])
	assert_eq(Play.combat(e, [piker], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([_in(e, HAND, 0, ["Raging Goblin", "Hill Giant"]), Play.hand(e, 0)], [[1, 0], 1])


func test_ziatoras_envoy() -> void:
	var e := _game()
	var envoy := Play.put(e, db, 0, BF, "Ziatora's Envoy")
	_quiet(e)
	_stack(e, 0, ["Serra Angel"])
	assert_eq(Play.combat(e, [envoy]), "")
	assert_eq(_have(e, 0, ["Serra Angel"]), [1])
	e = _game()
	envoy = Play.put(e, db, 0, BF, "Ziatora's Envoy")
	_quiet(e)
	_stack(e, 0, ["Shivan Dragon"])
	assert_eq(Play.combat(e, [envoy]), "")
	assert_eq([_have(e, 0, ["Shivan Dragon"]), _in(e, HAND, 0, ["Shivan Dragon"])], [[0], [1]], "6 is more than 5")


func test_radagast() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Radagast the Brown")
	Play.put(e, db, 0, BF, "Raging Goblin")
	_quiet(e)
	_stack(e, 0, ["Goblin Piker", "Hill Giant", "Serra Angel"])
	_cast(e, "Grizzly Bears")
	assert_eq([_in(e, HAND, 0, ["Goblin Piker", "Hill Giant", "Serra Angel"])], [[0, 1, 0]], "the Piker is a Goblin too, the Angel is third")


func test_call_to_the_kindred() -> void:
	var e := _game()
	var piker := Play.put(e, db, 0, BF, "Goblin Piker")
	_quiet(e)
	_cast(e, "Call to the Kindred", [piker.object_id])
	_next_turn(e, EngineEnums.Step.DRAW)
	_stack(e, 0, ["Hill Giant", "Raging Goblin", "Shock", "Shock", "Island"])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Raging Goblin", "Hill Giant"]), _in(e, LIBRARY, 0, ["Hill Giant", "Shock"])], [[1, 0], [1, 2]])


func test_biblioplex() -> void:
	var e := _game()
	var hall := Play.put(e, db, 0, BF, "The Biblioplex")
	_quiet(e)
	_stack(e, 0, ["Shock"])
	_use(e, hall, 0)
	assert_eq(_in(e, HAND, 0, ["Shock"]), [1])
	hall.tapped = false
	assert_true(not Play.activate(e, 0, hall, Play.ability(hall, &"ACTIVATED", 0)).ok, "one card in hand")


func test_invasive_surgery() -> void:
	var e := _game()
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	for n in ["Shock", "Grizzly Bears", "Island", "Sol Ring"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	Play.put(e, db, 1, HAND, "Divination")
	_stack(e, 1, ["Island", "Divination"])
	var spell := _they_start(e, "Divination")
	_cast(e, "Invasive Surgery", [spell])
	assert_eq([_in(e, EXILE, 1, ["Divination"]), _in(e, HAND, 1, ["Divination"]), _in(e, LIBRARY, 1, ["Divination"])], [[3], [0], [0]])


func test_descendants_fury() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Descendants' Fury")
	var piker := Play.put(e, db, 0, BF, "Goblin Piker")
	_quiet(e)
	_stack(e, 0, ["Hill Giant", "Shock", "Raging Goblin"])
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [piker]), "")
	assert_eq([_in(e, GRAVEYARD, 0, ["Goblin Piker"]), _have(e, 0, ["Raging Goblin", "Hill Giant"]), _in(e, LIBRARY, 0, ["Hill Giant", "Shock"])], [[1], [1, 0], [1, 1]])
