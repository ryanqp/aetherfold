@tool
extends McpTestSuite

## Playing cards from exile and graveyards an ability said you may, whoever owns them, and casting copies of cards:
## engine/abilities/play_effects.gd (CR 305, 406.3, 601.3, 611.2, 707.12).

const Play := preload("res://tests/engine/catalog_play.gd")
const PlayEffects := preload("res://engine/abilities/play_effects.gd")

const CARDS := ["Petty Larceny", "Light Up the Stage", "March of Reckless Joy", "Chandra, Torch of Defiance", "Torrential Gearhulk", "Memory Plunder", "Isochron Scepter",
	"Mnemonic Deluge", "Suspend", "Necropotence", "Synod Sanctum", "Idol of Endurance", "Goblin Researcher", "Ragavan, Nimble Pilferer", "Nivix, Aerie of the Firemind",
	"Rocco, Street Chef", "Nightveil Specter", "Villainous Wealth", "Etali, Primal Storm", "Lightning Bolt", "Divination", "Grizzly Bears", "Hill Giant", "Craw Wurm",
	"Mountain", "Island", "Swamp", "Plains", "Forest", "Sol Ring", "Counterspell", "Fallen Shinobi", "Swords to Plowshares", "Shiko, Paragon of the Way"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const LIB := EngineEnums.ZoneId.LIBRARY
const GY := EngineEnums.ZoneId.GRAVEYARD
const EX := EngineEnums.ZoneId.EXILE

var db: CardDatabase


func suite_name() -> String:
	return "engine_play_exiled"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _n(e: RulesEngine, zone: int, pid: int, name: String) -> int:
	return int(Play.count_in(e, zone, pid, name))


## A card on top of a library.
func _top(e: RulesEngine, pid: int, name: String) -> void:
	var o := Play.put(e, db, pid, LIB, name)
	var ids: Array = e.state.zones.get_zone(LIB, pid).object_ids
	ids.erase(o.object_id)
	ids.push_front(o.object_id)


func _in(e: RulesEngine, zone: int, pid: int, name: String) -> GameObject:
	for oid in e.state.zones.get_zone(zone, pid).object_ids:
		var o: GameObject = e.state.objects.get(oid)
		if o != null and o.definition is CardDefinition and (o.definition as CardDefinition).name == name:
			return o
	return null


## Can this player play or cast that object now?
func _may(e: RulesEngine, pid: int, o: GameObject) -> bool:
	if o == null:
		return false
	e.priority.give(e.state, pid)
	for act in e.legal_actions(pid):
		var ga := act as GameAction
		if ga != null and ga.object_id == o.object_id and ga.kind in [GameAction.Kind.CAST_SPELL, GameAction.Kind.PLAY_LAND]:
			return true
	return false


func _land(e: RulesEngine, pid: int, o: GameObject) -> bool:
	var a := GameAction.new()
	a.kind = GameAction.Kind.PLAY_LAND
	a.player_id = pid
	a.object_id = o.object_id
	return e.submit(a).ok


## To the first main phase of a later turn.
func _main_of_turn(e: RulesEngine, turn: int) -> void:
	var guard := 0
	while guard < 80 and not (e.state.turn_number == turn and e.state.step == EngineEnums.Step.PRECOMBAT_MAIN):
		guard += 1
		e.turn._finish_step_and_enter_next()
		Play.resolve(e)


func _to_step(e: RulesEngine, step: int) -> void:
	var guard := 0
	while guard < 20 and e.state.step != step:
		guard += 1
		e.turn._finish_step_and_enter_next()


func test_their_cards_with_any_mana() -> void:
	var e := Play.new_game(db)
	_top(e, 1, "Mountain")
	_top(e, 1, "Grizzly Bears")
	Play.lands(e, db, 0, "Swamp", 8)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Petty Larceny"), [TargetingManager.encode_player(1)]).ok, "Petty Larceny")
	Play.resolve(e)
	var bears := _in(e, EX, 1, "Grizzly Bears")
	var land := _in(e, EX, 1, "Mountain")
	assert_true(bears != null and land != null, "both cards are in their owner's exile")
	if bears == null or land == null:
		return
	assert_true(_may(e, 0, bears), "a green creature with Swamps")
	assert_false(_may(e, 1, bears), "not its owner")
	e.priority.give(e.state, 0)
	assert_true(_land(e, 0, land), "their land is your land drop")
	assert_true(Play.on_battlefield(e, 0, "Mountain") != null, "under your control")
	assert_true(Play.cast(e, 0, bears).ok, "cast their creature")
	Play.resolve(e)
	var mine := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(mine != null and mine.owner_id == 1, "yours to use, still their card")
	if mine != null:
		e.state.zones.move(mine.object_id, GY, mine.owner_id)
	assert_eq(_n(e, GY, 1, "Grizzly Bears"), 1, "it dies into its owner's graveyard")


func test_only_you_see_cards_exiled_face_down() -> void:
	var e := Play.new_game(db)
	_top(e, 1, "Mountain")
	_top(e, 1, "Grizzly Bears")
	Play.lands(e, db, 0, "Swamp", 4)
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Petty Larceny"), [TargetingManager.encode_player(1)])
	Play.resolve(e)
	var v := TableView.from_engine(e, null)
	var seen: Array = v.rival.exile_cards.map(func(c: Dictionary) -> String: return str(c.get("name", "?")))
	assert_true(seen.has("Grizzly Bears"), "you looked at them: %s" % str(seen))
	var theirs := v.to_plain_for_remote()
	assert_true((theirs.rival.exile_cards as Array).all(func(c: Dictionary) -> bool: return bool(c.get("hidden", false))), "the owner sees two card backs")


func test_until_the_end_of_your_next_turn() -> void:
	var e := Play.new_game(db)
	_top(e, 0, "Sol Ring")
	_top(e, 0, "Mountain")
	Play.lands(e, db, 0, "Mountain", 4)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Light Up the Stage")).ok, "Light Up the Stage")
	Play.resolve(e)
	var ring := _in(e, EX, 0, "Sol Ring")
	assert_true(_may(e, 0, ring), "this turn")
	_main_of_turn(e, 5)
	assert_eq(e.state.active_player_id, 0, "your next turn")
	assert_true(_may(e, 0, ring), "your next turn")
	_main_of_turn(e, 7)
	assert_false(_may(e, 0, ring), "not the turn after")


func test_two_of_those_cards() -> void:
	var e := Play.new_game(db)
	for c in ["Sol Ring", "Lightning Bolt", "Divination"]:
		_top(e, 0, c)
	Play.lands(e, db, 0, "Mountain", 10)
	Play.lands(e, db, 0, "Island", 3)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "March of Reckless Joy"), [], {x = 3}).ok, "March of Reckless Joy")
	Play.resolve(e)
	var ring := _in(e, EX, 0, "Sol Ring")
	var bolt := _in(e, EX, 0, "Lightning Bolt")
	var draw := _in(e, EX, 0, "Divination")
	assert_true(_may(e, 0, ring) and _may(e, 0, bolt) and _may(e, 0, draw), "any of the three")
	e.priority.give(e.state, 0)
	assert_true(Play.cast(e, 0, ring).ok, "one")
	Play.resolve(e)
	assert_true(Play.cast(e, 0, bolt, [TargetingManager.encode_player(1)]).ok, "two")
	Play.resolve(e)
	assert_false(_may(e, 0, draw), "not a third")


func test_if_you_dont_cast_it() -> void:
	for has_mana in [true, false]:
		var e := Play.new_game(db)
		_top(e, 0, "Lightning Bolt")
		if has_mana:
			Play.lands(e, db, 0, "Mountain", 1)
		var chandra := Play.put(e, db, 0, BF, "Chandra, Torch of Defiance")
		chandra.counters["loyalty"] = 4
		assert_true(Play.activate(e, 0, chandra, Play.ability(chandra, &"ACTIVATED", 0)).ok, "+1")
		Play.resolve(e)
		assert_eq(Play.life(e, 1), 37 if has_mana else 38, "the Bolt was cast for {R}, or Chandra deals 2")


func test_a_target_card_in_your_graveyard() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0, 1]
	var bolt := Play.put(e, db, 0, GY, "Lightning Bolt")
	Play.put(e, db, 0, GY, "Divination")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.lands(e, db, 0, "Island", 6)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Torrential Gearhulk")).ok, "Torrential Gearhulk")
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		for want in [bolt.object_id, bears.object_id]:
			if d.candidates.any(func(c: Variant) -> bool: return int(c.value if c is Dictionary else c) == want):
				return want
		return null)
	assert_eq(_n(e, GY, 1, "Grizzly Bears"), 1, "you chose what the Bolt hits")
	assert_eq(_n(e, EX, 0, "Lightning Bolt"), 1, "exiled instead of going back to the graveyard")
	assert_eq(_n(e, GY, 0, "Divination"), 1, "a sorcery can't be chosen")


func test_a_spell_from_their_graveyard() -> void:
	var e := Play.new_game(db)
	var draw := Play.put(e, db, 1, GY, "Divination")
	Play.lands(e, db, 0, "Island", 2)
	Play.lands(e, db, 0, "Swamp", 2)
	var had: int = Play.hand(e, 0)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Memory Plunder"), [draw.object_id]).ok, "Memory Plunder")
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), had + 2, "you draw the cards")
	assert_eq(_n(e, GY, 1, "Divination"), 1, "it goes back to its owner's graveyard")


func test_isochron_scepter_casts_a_copy_each_time() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, HAND, "Lightning Bolt")
	Play.lands(e, db, 0, "Mountain", 6)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Isochron Scepter")).ok, "Isochron Scepter")
	Play.resolve(e)
	assert_eq(_n(e, EX, 0, "Lightning Bolt"), 1, "imprinted")
	var scepter := Play.on_battlefield(e, 0, "Isochron Scepter")
	for i in 2:
		scepter.tapped = false
		assert_true(Play.activate(e, 0, scepter, Play.ability(scepter)).ok, "activation %d" % (i + 1))
		Play.resolve(e)
		assert_eq(Play.life(e, 1), 37 - 3 * i, "3 damage from the copy")
	assert_eq(_n(e, EX, 0, "Lightning Bolt"), 1, "the card stays exiled and no copy is left behind")
	assert_eq(_n(e, GY, 0, "Lightning Bolt"), 0, "a copy doesn't go to the graveyard")


func test_three_copies_at_once() -> void:
	var e := Play.new_game(db)
	var draw := Play.put(e, db, 1, GY, "Divination")
	Play.lands(e, db, 0, "Island", 9)
	var had: int = Play.hand(e, 0)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Mnemonic Deluge"), [draw.object_id]).ok, "Mnemonic Deluge")
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), had + 6, "three times two cards")
	assert_eq(_n(e, EX, 1, "Divination"), 1, "the card itself stays exiled")
	assert_eq(_n(e, EX, 0, "Divination"), 0, "the copies are gone")
	assert_eq(_n(e, EX, 0, "Mnemonic Deluge"), 1, "and so is Mnemonic Deluge")


func test_a_copy_of_a_permanent_card_is_a_token() -> void:
	var e := Play.new_game(db)
	var bears := Play.put(e, db, 0, GY, "Grizzly Bears")
	Play.lands(e, db, 0, "Island", 2)
	Play.lands(e, db, 0, "Mountain", 2)
	Play.lands(e, db, 0, "Plains", 2)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shiko, Paragon of the Way")).ok, "Shiko")
	Play.resolve(e)
	assert_true(bears != null and _n(e, GY, 0, "Grizzly Bears") == 0, "the card left the graveyard")
	assert_eq(_n(e, EX, 0, "Grizzly Bears"), 1, "it stays exiled")
	var copy := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(copy != null and copy.is_token, "the copy is a token on the battlefield (CR 707.10f)")


func test_suspend_a_creature() -> void:
	var e := Play.new_game(db)
	var wurm := Play.put(e, db, 1, BF, "Craw Wurm")
	Play.lands(e, db, 0, "Island", 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Suspend"), [wurm.object_id]).ok, "Suspend")
	Play.resolve(e)
	var gone := _in(e, EX, 1, "Craw Wurm")
	assert_eq(int(gone.counters.get("time", 0)) if gone != null else 0, 2, "two time counters")
	_main_of_turn(e, 4)
	assert_eq(_n(e, EX, 1, "Craw Wurm"), 1, "one counter left")
	_main_of_turn(e, 6)
	var back := Play.on_battlefield(e, 1, "Craw Wurm")
	assert_true(back != null, "its owner cast it for free")
	assert_true(back != null and e.has_keyword(back, "Haste"), "and it has haste (CR 702.62a)")


func test_necropotence_card_comes_at_the_end_step() -> void:
	var e := Play.new_game(db)
	_top(e, 0, "Sol Ring")
	var necro := Play.put(e, db, 0, BF, "Necropotence")
	assert_true(Play.activate(e, 0, necro, Play.ability(necro)).ok, "pay 1 life")
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 39, "1 life")
	assert_eq(_n(e, HAND, 0, "Sol Ring"), 0, "not yet in hand")
	var view := TableView.from_engine(e, null)
	assert_true(bool((view.you.exile_cards[0] as Dictionary).get("hidden", false)), "not even you may look at it")
	_to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(_n(e, HAND, 0, "Sol Ring"), 1, "in your hand at your end step")


func test_cards_exiled_with_a_permanent_come_back() -> void:
	var e := Play.new_game(db)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.lands(e, db, 0, "Plains", 4)
	var other := Play.put(e, db, 0, EX, "Hill Giant")
	var box := Play.put(e, db, 0, BF, "Synod Sanctum")
	assert_true(Play.activate(e, 0, box, Play.ability(box, &"ACTIVATED", 0), [bears.object_id]).ok, "exile the Bears")
	Play.resolve(e)
	assert_eq(_n(e, EX, 0, "Grizzly Bears"), 1, "exiled")
	box = Play.on_battlefield(e, 0, "Synod Sanctum")
	assert_true(Play.activate(e, 0, box, Play.ability(box, &"ACTIVATED", 1)).ok, "sacrifice it")
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null, "back on the battlefield")
	assert_eq(other.zone, EX, "a card something else exiled stays")


func test_one_creature_spell_each_activation() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, GY, "Grizzly Bears")
	Play.put(e, db, 0, GY, "Ragavan, Nimble Pilferer")
	Play.put(e, db, 0, GY, "Craw Wurm")
	Play.lands(e, db, 0, "Plains", 5)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Idol of Endurance")).ok, "Idol of Endurance")
	Play.resolve(e)
	assert_eq(_n(e, GY, 0, "Craw Wurm"), 1, "too big for the Idol")
	var idol := Play.on_battlefield(e, 0, "Idol of Endurance")
	assert_false(_may(e, 0, _in(e, EX, 0, "Grizzly Bears")), "not before the ability")
	e.priority.give(e.state, 0)
	assert_true(Play.activate(e, 0, idol, Play.ability(idol)).ok, "{1}{W}, {T}")
	Play.resolve(e)
	var first := _in(e, EX, 0, "Grizzly Bears")
	assert_true(_may(e, 0, first) and _may(e, 0, _in(e, EX, 0, "Ragavan, Nimble Pilferer")), "either of them, free")
	e.priority.give(e.state, 0)
	assert_true(Play.cast(e, 0, first).ok, "cast the Bears")
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null, "without paying")
	assert_false(_may(e, 0, _in(e, EX, 0, "Ragavan, Nimble Pilferer")), "only one")


func test_a_turn_you_attacked_with_it() -> void:
	var e := Play.new_game(db)
	_top(e, 0, "Sol Ring")
	Play.lands(e, db, 0, "Mountain", 5)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Goblin Researcher")).ok, "Goblin Researcher")
	Play.resolve(e)
	var ring := _in(e, EX, 0, "Sol Ring")
	assert_true(ring != null, "exiled")
	assert_false(_may(e, 0, ring), "it hasn't attacked")
	var goblin := Play.on_battlefield(e, 0, "Goblin Researcher")
	e.state.attacks_this_turn.append({"id": goblin.object_id, "obj": goblin, "controller": 0, "defender": 1})
	assert_true(_may(e, 0, ring), "it attacked this turn")


func test_cast_is_not_play() -> void:
	for card in ["Mountain", "Sol Ring"]:
		var e := Play.new_game(db)
		_top(e, 1, card)
		Play.lands(e, db, 0, "Mountain", 1)
		var monkey := Play.put(e, db, 0, BF, "Ragavan, Nimble Pilferer")
		e.triggers.on_combat_damage_to_player(e, monkey, 1, 2)
		Play.resolve(e)
		assert_eq(_may(e, 0, _in(e, EX, 1, card)), card == "Sol Ring", "you may cast it: a land can't be cast (%s)" % card)


func test_only_instants_and_sorceries() -> void:
	for card in ["Grizzly Bears", "Lightning Bolt"]:
		var e := Play.new_game(db)
		_top(e, 0, card)
		Play.lands(e, db, 0, "Mountain", 4)
		Play.lands(e, db, 0, "Forest", 4)
		Play.lands(e, db, 0, "Island", 2)
		var nivix := Play.put(e, db, 0, BF, "Nivix, Aerie of the Firemind")
		assert_true(Play.activate(e, 0, nivix, Play.ability(nivix)).ok, "Nivix")
		Play.resolve(e)
		assert_eq(_may(e, 0, _in(e, EX, 0, card)), card == "Lightning Bolt", card)


func test_each_player_gets_their_own_card() -> void:
	var e := Play.new_game(db)
	_top(e, 0, "Sol Ring")
	_top(e, 1, "Sol Ring")
	Play.lands(e, db, 0, "Mountain", 2)
	Play.lands(e, db, 1, "Mountain", 2)
	Play.put(e, db, 0, BF, "Rocco, Street Chef")
	_to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	var mine := _in(e, EX, 0, "Sol Ring")
	var theirs := _in(e, EX, 1, "Sol Ring")
	assert_true(mine != null and theirs != null, "each player's top card")
	_main_of_turn(e, 4)
	assert_true(_may(e, 1, theirs), "the other player on their turn")
	assert_false(_may(e, 1, mine), "only their own")
	_main_of_turn(e, 5)
	assert_true(_may(e, 0, mine), "you on your next turn")
	_to_step(e, EngineEnums.Step.END)
	assert_eq(PlayEffects.allowed(e, 0, mine), {}, "until your next end step")
	assert_eq(PlayEffects.allowed(e, 1, theirs), {}, "for them too: your end step, not theirs")


func test_a_standing_permission_ends_with_its_permanent() -> void:
	var e := Play.new_game(db)
	_top(e, 1, "Mountain")
	var specter := Play.put(e, db, 0, BF, "Nightveil Specter")
	e.triggers.on_combat_damage_to_player(e, specter, 1, 2)
	Play.resolve(e)
	var land := _in(e, EX, 1, "Mountain")
	assert_true(_may(e, 0, land), "their land, while you control Nightveil Specter")
	e.state.zones.move(specter.object_id, GY, 0)
	assert_false(_may(e, 0, land), "not without it")


func test_any_number_of_spells_up_to_x() -> void:
	var e := Play.new_game(db)
	for c in ["Mountain", "Craw Wurm", "Divination", "Sol Ring"]:
		_top(e, 1, c)
	Play.lands(e, db, 0, "Swamp", 3)
	Play.lands(e, db, 0, "Forest", 2)
	Play.lands(e, db, 0, "Island", 2)
	var had: int = Play.hand(e, 0)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Villainous Wealth"), [TargetingManager.encode_player(1)], {x = 4}).ok, "Villainous Wealth, X = 4")
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Sol Ring") != null, "Sol Ring, free")
	assert_eq(Play.hand(e, 0), had + 2, "Divination, free")
	assert_eq(_n(e, EX, 1, "Craw Wurm"), 1, "mana value 6 is more than X")
	assert_eq(_n(e, EX, 1, "Mountain"), 1, "a land isn't cast")


func test_a_cast_that_fails_leaves_the_card_with_its_owner() -> void:
	var e := Play.new_game(db)
	_top(e, 1, "Craw Wurm")
	_top(e, 1, "Grizzly Bears")
	Play.lands(e, db, 0, "Swamp", 4)
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Petty Larceny"), [TargetingManager.encode_player(1)])
	Play.resolve(e)
	var wurm := _in(e, EX, 1, "Craw Wurm")
	Play.cast(e, 0, wurm)
	assert_eq(e.state.mode, EngineEnums.EngineMode.PAYING_COSTS, "too expensive: still waiting for mana")
	var stop := GameAction.new()
	stop.kind = GameAction.Kind.CANCEL_CAST
	stop.player_id = 0
	assert_true(e.submit(stop).ok, "called off")
	assert_eq(wurm.controller_id, 1, "nothing changed hands")
	assert_true(wurm.zone == EX, "still exiled")


func test_the_table_offers_their_card() -> void:
	var session := GameSession.new()
	session.match_start = GameSession.MatchStart.MAIN_GAME
	session.engine = Play.new_game(db)
	session.db = db
	session.you_seat = 0
	var e := session.engine
	_top(e, 1, "Mountain")
	_top(e, 1, "Sol Ring")
	Play.lands(e, db, 0, "Swamp", 5)
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Petty Larceny"), [TargetingManager.encode_player(1)])
	Play.resolve(e)
	var ring := _in(e, EX, 1, "Sol Ring")
	var land := _in(e, EX, 1, "Mountain")
	assert_true(session.card_menu(ring.object_id).any(func(m: Dictionary) -> bool: return str(m.kind) == "cast"), "the card's menu casts it")
	assert_true(session.card_menu(land.object_id).any(func(m: Dictionary) -> bool: return str(m.kind) == "land"), "or plays the land")
	assert_eq(session.zone_menu(EX).size(), 2, "and the exile pile lists both")
	session.rebuild_view()
	var glows: Array = session.view.rival.exile_cards.filter(func(c: Dictionary) -> bool: return bool(c.get("playable", false)))
	assert_eq(glows.size(), 2, "both glow in the rival's pile")
