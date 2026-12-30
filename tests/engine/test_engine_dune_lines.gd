@tool
extends McpTestSuite
## The rules of DuneWords and DuneEffects on real cards, first half: spells and permanents that do something once.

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
	return "engine_dune_lines"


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


# --- Cards -------------------------------------------------------------------------------------------------------------

func test_wildfire_devils() -> void:
	var e := _game()
	Play.put(e, db, 0, GRAVEYARD, "Divination")
	Play.put(e, db, 1, GRAVEYARD, "Divination")
	_cast(e, "Wildfire Devils")
	assert_eq([Play.hand(e, 0), _in(e, EXILE, 0, ["Divination"])[0] + _in(e, EXILE, 1, ["Divination"])[0]], [2, 1], "you cast the copy, whoever's card it was")


func test_invasion_of_alara() -> void:
	var e := _game()
	_stack(e, 0, ["Island", "Shivan Dragon", "Grizzly Bears", "Hill Giant", "Serra Angel"])
	_cast(e, "Invasion of Alara")
	var on: int = _have(e, 0, ["Grizzly Bears", "Hill Giant"]).count(1)
	var held: int = _in(e, HAND, 0, ["Grizzly Bears", "Hill Giant"]).count(1)
	assert_eq([on, held, _in(e, EXILE, 0, ["Island", "Shivan Dragon"])], [1, 1, [0, 0]])
	assert_eq(_in(e, LIBRARY, 0, ["Shivan Dragon", "Serra Angel"]), [1, 1])


func test_djinn_of_wishes() -> void:
	var e := _game()
	var djinn := Play.put(e, db, 0, BF, "Djinn of Wishes")
	_quiet(e)
	assert_eq(int(djinn.counters.get("wish", 0)), 3)
	_stack(e, 0, ["Serra Angel", "Counterspell"])
	_use(e, djinn, 0)
	assert_eq(_have(e, 0, ["Serra Angel"]), [1])
	_use(e, djinn, 0)
	assert_eq([_in(e, EXILE, 0, ["Counterspell"]), int(djinn.counters.get("wish", 0))], [[1], 1], "nothing to counter")


func test_ashayas_enduring_bond() -> void:
	var e := _game()
	assert_true(not Play.cast(e, 0, Play.put(e, db, 0, HAND, "Ashaya's Enduring Bond")).ok, "no legendary creature")
	Play.put(e, db, 0, BF, "Isamaru, Hound of Konda")
	_quiet(e)
	_stack(e, 0, ["Shivan Dragon", "Island", "Hill Giant", "Grizzly Bears"])
	_cast(e, "Ashaya's Enduring Bond")
	assert_eq(_have(e, 0, ["Shivan Dragon", "Hill Giant", "Grizzly Bears"]), [0, 0, 1], "discover 3")


func test_protection_racket() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Protection Racket")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.DRAW)
	_stack(e, 0, ["Grizzly Bears"])
	e.interactive_seats = [1]
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq([Play.life(e, 1), _in(e, EXILE, 0, ["Grizzly Bears"])], [38, [1]], "they pay 2")
	_next_turn(e, EngineEnums.Step.DRAW)
	_stack(e, 0, ["Hill Giant"])
	_next_turn(e, EngineEnums.Step.DRAW, func(_d: PlayerDecision) -> Variant: return false)
	assert_eq([Play.life(e, 1), _in(e, HAND, 0, ["Hill Giant"])], [38, [1]], "they don't")


func test_savage_summoning() -> void:
	var e := _game()
	_cast(e, "Savage Summoning")
	Play.to_step(e, EngineEnums.Step.END)
	_cast(e, "Grizzly Bears")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Grizzly Bears")), 1)
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Hill Giant"))
	assert_true(not r.ok, "only the next one")


func test_greater_gargadon() -> void:
	var e := _game()
	var beast := Play.put(e, db, 0, HAND, "Greater Gargadon")
	_special(e, beast, "suspend")
	for id in e.state.zones.get_zone(EXILE, 0).object_ids:
		beast = e.state.objects[int(id)]
	assert_eq(int(beast.counters.get("time", 0)), 10)
	beast.counters["time"] = 2
	_use(e, beast, 0)
	assert_eq([int(beast.counters.get("time", 0)), _have(e, 0, ["Greater Gargadon"])], [1, [0]])
	_use(e, beast, 0)
	assert_eq(_have(e, 0, ["Greater Gargadon"]), [1], "cast free once the last counter is gone")


func test_arcane_bombardment() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Arcane Bombardment")
	Play.put(e, db, 0, GRAVEYARD, "Divination")
	_quiet(e)
	_cast(e, "Shock", [FACE])
	assert_eq([Play.hand(e, 0), _in(e, EXILE, 0, ["Divination"]), Play.life(e, 1)], [2, [1], 38])
	_cast(e, "Shock", [FACE])
	assert_eq(Play.hand(e, 0), 2, "the first one each turn")


func test_whirlwind_technique() -> void:
	var e := _game()
	var mine := Play.put(e, db, 0, BF, "Grizzly Bears")
	var theirs := Play.put(e, db, 1, BF, "Shivan Dragon")
	_quiet(e)
	_cast(e, "Whirlwind Technique", [ME, mine.object_id, theirs.object_id])
	assert_eq([Play.hand(e, 0), _in(e, EXILE, 0, ["Grizzly Bears"]), _in(e, EXILE, 1, ["Shivan Dragon"])], [1, [1], [1]])
	var before := _tapped(e)
	var bear: GameObject = e.state.objects[int(e.state.zones.get_zone(EXILE, 0).object_ids[0])]
	var dragon: GameObject = e.state.objects[int(e.state.zones.get_zone(EXILE, 1).object_ids[0])]
	assert_false(Play.cast(e, 0, dragon, [], {"mode": "airbent"}).ok, "only its owner may cast it")
	assert_true(Play.cast(e, 0, bear, [], {"mode": "airbent"}).ok)
	Play.resolve(e)
	assert_eq([_have(e, 0, ["Grizzly Bears"]), _tapped(e) - before], [[1], 2])


func test_fourteenth_doctor() -> void:
	var e := _game()
	_stack(e, 0, ["Island", "The Eleventh Doctor", "Shock"])
	_cast(e, "The Fourteenth Doctor")
	var copy: GameObject = null
	for o in e.state.objects.values():
		if (o as GameObject).zone == BF and Query.called(o) == "The Eleventh Doctor":
			copy = o
	assert_true(copy != null and e.has_keyword(copy, "Haste"))
	assert_eq([_in(e, GRAVEYARD, 0, ["The Eleventh Doctor", "Shock"]), _in(e, LIBRARY, 0, ["Shock"])], [[1, 0], [1]])


func test_yenna() -> void:
	var e := _game()
	var yenna := Play.put(e, db, 0, BF, "Yenna, Redtooth Regent")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Holy Strength", [giant.object_id])
	assert_eq(_pt(e, giant), [4, 5])
	_use(e, yenna, 0, [Play.on_battlefield(e, 0, "Holy Strength").object_id])
	assert_eq([Play.tokens(e, 0), yenna.tapped], [1, false], "an Aura: she untaps")


func test_elspeth_conquers_death() -> void:
	var e := _game()
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Elspeth Conquers Death", [], {}, func(d: PlayerDecision) -> Variant: return angel.object_id if d.candidates.has(angel.object_id) else null)
	assert_eq(_in(e, EXILE, 1, ["Serra Angel"]), [1])
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var paid := 0
	for o in e.state.objects.values():
		paid -= 1 if (o as GameObject).zone == BF and (o as GameObject).controller_id == 1 and (o as GameObject).tapped else 0
	_they_cast(e, "Divination")
	for o in e.state.objects.values():
		paid += 1 if (o as GameObject).zone == BF and (o as GameObject).controller_id == 1 and (o as GameObject).tapped else 0
	assert_eq(paid, 5, "{2} more")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	assert_eq(_plus(Play.on_battlefield(e, 0, "Grizzly Bears")), 1)


func test_blaze_of_glory() -> void:
	var e := _game()
	var a := Play.put(e, db, 0, BF, "Hill Giant")
	var b := Play.put(e, db, 0, BF, "Grizzly Bears")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_quiet(e)
	assert_true(not Play.cast(e, 0, Play.put(e, db, 0, HAND, "Blaze of Glory"), [angel.object_id]).ok, "only during combat")
	assert_eq(Play.combat(e, [a, b], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	_cast(e, "Blaze of Glory", [angel.object_id])
	assert_true(not _block(e, {a: angel}), "it blocks each of them")
	assert_true(_block(e, {a: angel, b: angel}))


func test_chefs_kiss() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	var bolt := _they_start(e, "Lightning Bolt", [ME])
	_cast(e, "Chef's Kiss", [bolt])
	var hurt: int = 40 - Play.life(e, 1) + 3 * _in(e, GRAVEYARD, 1, ["Hill Giant"])[0]
	assert_true(hurt in [3, 6], str(hurt))
	assert_eq(Play.life(e, 0), 40, "never at you")


func test_requiem_monolith() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var stone := Play.put(e, db, 0, BF, "Requiem Monolith")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_use(e, stone, 0, [giant.object_id])
	assert_eq([giant.damage_marked, Play.hand(e, 0), Play.life(e, 0)], [1, 1, 39])
	_cast(e, "Shock", [giant.object_id])
	assert_eq([Play.hand(e, 0), Play.life(e, 0)], [3, 37])


func test_invoke_despair() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	_cast(e, "Invoke Despair", [FACE])
	assert_eq([_have(e, 1, ["Grizzly Bears"]), Play.life(e, 1), Play.hand(e, 0)], [[0], 36, 2], "no enchantment, no planeswalker")


func test_spelunking() -> void:
	var e := _game()
	Play.put(e, db, 0, HAND, "Cavernous Maw")
	_cast(e, "Spelunking", [], {}, _say(["Cavernous Maw"]))
	assert_eq([_have(e, 0, ["Cavernous Maw"]), Play.life(e, 0), Play.hand(e, 0)], [[1], 44, 1])


func test_raiding_party() -> void:
	var e := _game()
	var party := Play.put(e, db, 0, BF, "Raiding Party")
	Play.put(e, db, 0, BF, "Ironclaw Orcs")
	Play.put(e, db, 1, BF, "Savannah Lions")
	_quiet(e)
	_use(e, party, 0)
	assert_eq([_have(e, 0, ["Plains", "Ironclaw Orcs"]), _have(e, 1, ["Plains"])], [[0, 0], [2]], "one white creature saves two")


func test_hall_of_echoes() -> void:
	var e := _game()
	var hall := Play.put(e, db, 0, BF, "Hall of Echoes")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	_use(e, hall, 0, [giant.object_id])
	assert_eq([Query.called(hall), _pt(e, hall)], ["Hill Giant", [3, 3]])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(Query.called(hall), "Hall of Echoes")


func test_strongarm_tactics() -> void:
	var e := _game()
	Play.put(e, db, 0, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Grizzly Bears")
	_cast(e, "Strongarm Tactics")
	assert_eq([Play.life(e, 0), Play.life(e, 1), Play.hand(e, 0), Play.hand(e, 1)], [36, 40, 0, 0])


func test_jace_mirror_mage() -> void:
	var e := _game()
	_cast(e, "Jace, Mirror Mage", [], {"kicks": 1})
	var copy := _token(e, 0)
	assert_true(copy != null)
	assert_eq(int(copy.counters.get("loyalty", 0)), 1)
	var jace := Play.on_battlefield(e, 0, "Jace, Mirror Mage")
	if jace == copy:
		for o in e.state.objects.values():
			if (o as GameObject).zone == BF and Query.called(o) == "Jace, Mirror Mage" and o != copy:
				jace = o
	_stack(e, 0, ["Grizzly Bears"])
	_use(e, jace, 1)
	assert_eq([int(jace.counters.get("loyalty", 0)), Play.hand(e, 0)], [2, 1])


func test_unforge() -> void:
	var e := _game()
	var piker := Play.put(e, db, 1, BF, "Goblin Piker")
	var sword := Play.put(e, db, 1, BF, "Bonesplitter")
	sword.attached_to = piker.object_id
	_quiet(e)
	_cast(e, "Unforge", [sword.object_id])
	assert_eq(_in(e, GRAVEYARD, 1, ["Bonesplitter", "Goblin Piker"]), [1, 1])


func test_ronas_vortex() -> void:
	var e := _game()
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Rona's Vortex", [bears.object_id])
	_cast(e, "Rona's Vortex", [giant.object_id], {"kicks": 1})
	assert_eq([_in(e, HAND, 1, ["Grizzly Bears", "Hill Giant"]), _in(e, LIBRARY, 1, ["Hill Giant"])], [[1, 0], [1]])


func test_steer_clear() -> void:
	var e := _game()
	var angel := Play.put(e, db, 0, BF, "Serra Angel")
	_quiet(e)
	assert_eq(Play.combat(e, [angel], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	_cast(e, "Steer Clear", [angel.object_id])
	assert_eq(angel.damage_marked, 2)
	Play.put(e, db, 0, BF, "Trained Arynx")
	_quiet(e)
	_cast(e, "Steer Clear", [angel.object_id])
	assert_eq(_in(e, GRAVEYARD, 0, ["Serra Angel"]), [1], "4 with a Mount")


func test_grim_reminder() -> void:
	var e := _game()
	_they_cast(e, "Shock", [ME])
	_stack(e, 0, ["Grizzly Bears", "Shock"])
	e.interactive_seats = [0]
	_cast(e, "Grim Reminder", [], {}, _say(["Shock"]))
	assert_eq([Play.life(e, 1), _in(e, LIBRARY, 0, ["Shock"])], [34, [1]])


func test_teferi_who_slows() -> void:
	var e := _game()
	var teferi := Play.put(e, db, 0, BF, "Teferi, Who Slows the Sunset")
	var ring := Play.put(e, db, 0, BF, "Sol Ring")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	ring.tapped = true
	_quiet(e)
	teferi.counters["loyalty"] = 4
	_use(e, teferi, 0, [ring.object_id, giant.object_id])
	assert_eq([ring.tapped, giant.tapped, Play.life(e, 0)], [false, true, 42])


func test_convergence_of_dominion() -> void:
	var e := _game()
	var node := Play.put(e, db, 0, BF, "Convergence of Dominion")
	var chief := Play.put(e, db, 0, BF, "Isamaru, Hound of Konda")
	chief.is_commander = true
	_quiet(e)
	_use(e, node, 0)
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Island"), 3)


func test_haunt_the_network() -> void:
	var e := _game()
	_cast(e, "Haunt the Network", [FACE])
	assert_eq([Play.tokens(e, 0), Play.life(e, 1), Play.life(e, 0)], [2, 38, 42])


func test_sengir_nosferatu() -> void:
	var e := _game()
	var vampire := Play.put(e, db, 0, BF, "Sengir Nosferatu")
	_quiet(e)
	_use(e, vampire, 0)
	assert_eq([Play.tokens(e, 0), _in(e, EXILE, 0, ["Sengir Nosferatu"])], [1, [1]])
	_use(e, _token(e, 0), 0)
	assert_eq([Play.tokens(e, 0), _have(e, 0, ["Sengir Nosferatu"])], [0, [1]])


func test_orims_touch() -> void:
	var e := _game()
	_cast(e, "Orim's Touch", [ME])
	_they_cast(e, "Lightning Bolt", [ME])
	assert_eq(Play.life(e, 0), 39)
	_cast(e, "Orim's Touch", [ME], {"kicks": 1})
	_they_cast(e, "Lightning Bolt", [ME])
	assert_eq(Play.life(e, 0), 39)
	_they_cast(e, "Lightning Bolt", [ME])
	assert_eq(Play.life(e, 0), 37, "one of the 4 was left")


func test_exotic_pets() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	giant.counters["+1/+1"] = 2
	giant.counters["flying"] = 1
	_quiet(e)
	_cast(e, "Exotic Pets")
	var kinds := {}
	for o in e.state.objects.values():
		if (o as GameObject).zone == BF and (o as GameObject).is_token:
			for k in (o as GameObject).counters:
				kinds[k] = int(kinds.get(k, 0)) + int((o as GameObject).counters[k])
	assert_eq([Play.tokens(e, 0), int(kinds.get("+1/+1", 0)), int(kinds.get("flying", 0))], [2, 1, 1])


func test_phyresis_outbreak() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Savannah Lions")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Phyresis Outbreak")
	assert_eq([e.state.players[1].poison, _in(e, GRAVEYARD, 1, ["Savannah Lions"]), _pt(e, giant)], [1, [1], [2, 2]])


func test_peer_pressure() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Goblin Piker")
	Play.put(e, db, 0, BF, "Raging Goblin")
	Play.put(e, db, 1, BF, "Goblin Piker")
	Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Peer Pressure", [], {}, _say(["Goblin"]))
	assert_eq([_have(e, 0, ["Goblin Piker", "Hill Giant"]), _have(e, 1, ["Goblin Piker"])], [[2, 0], [0]])


func test_tainted_pact() -> void:
	var e := _game()
	_stack(e, 0, ["Grizzly Bears", "Hill Giant", "Hill Giant", "Shock"])
	e.interactive_seats = [0]
	_cast(e, "Tainted Pact", [], {}, func(_d: PlayerDecision) -> Variant: return false)
	assert_eq([Play.hand(e, 0), _in(e, EXILE, 0, ["Grizzly Bears", "Hill Giant", "Shock"])], [0, [1, 2, 0]])
	_cast(e, "Tainted Pact")
	assert_eq([_in(e, HAND, 0, ["Shock"]), _in(e, EXILE, 0, ["Shock"])], [[1], [0]])


func test_delay() -> void:
	var e := _game()
	var spell := _they_start(e, "Lightning Bolt", [ME])
	_cast(e, "Delay", [spell])
	assert_eq([Play.life(e, 0), _in(e, EXILE, 1, ["Lightning Bolt"])], [40, [1]])
	var card: GameObject = null
	for id in e.state.zones.get_zone(EXILE, 1).object_ids:
		card = e.state.objects[int(id)]
	assert_eq(int(card.counters.get("time", 0)), 3)
	_next_turn(e, EngineEnums.Step.DRAW)
	assert_eq(int(card.counters.get("time", 0)), 2, "it has suspend now")


func test_visions_of_ruin() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Sol Ring")
	_quiet(e)
	_cast(e, "Visions of Ruin")
	assert_eq([_in(e, GRAVEYARD, 1, ["Sol Ring"]), Play.tokens(e, 0)], [[1], 1])


func test_borderland_explorer() -> void:
	var e := _game()
	Play.put(e, db, 0, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Shock")
	e.interactive_seats = [0, 1]
	_cast(e, "Borderland Explorer", [], {}, func(d: PlayerDecision) -> Variant: return false if d.player_id == 1 else null)
	assert_eq([_in(e, HAND, 0, ["Shock", "Island"]), _in(e, HAND, 1, ["Shock", "Island"])], [[0, 1], [1, 0]])
