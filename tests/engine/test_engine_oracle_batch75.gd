@tool
extends McpTestSuite

## Other ways to pay for a spell, keywords that cards give to spells and cards in other zones, planeswalker emblems, "can't cast / can't
## activate" and maximum hand size (batch 75), played with real catalog cards.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Daze", "Gush", "Fireblast", "Snuff Out", "Foil", "Invigorate", "Submerge", "Massacre", "Nourishing Shoal", "Whiplash Trap", "Boon Reflection",
	"Snapcaster Mage", "Past in Flames", "Lier, Disciple of the Drowned", "Underworld Breach", "Sedris, the Traitor King", "Maelstrom Nexus",
	"Zhulodok, Void Gorger", "Prismari, the Inspiration", "Cast Through Time", "Dream Devourer", "Archway of Innovation", "Narset Transcendent",
	"Taigam, Ojutai Master", "Yidris, Maelstrom Wielder", "Saheeli, the Gifted", "Frogmite", "Ornithopter",
	"Chandra, Torch of Defiance", "Domri Rade", "Koth of the Hammer", "Wrenn and Six", "Ob Nixilis Reignited", "Mordenkainen",
	"Rule of Law", "Grid Monitor", "Drannith Magistrate", "Dragonlord Dromoka", "Myrel, Shield of Argive", "Territorial Dispute", "Orim's Chant", "Abeyance", "Overwhelming Splendor",
	"Stupefying Touch", "Marisi, Breaker of the Coil", "Gnat Miser", "Cecily, Haunted Mage", "Praetor's Counsel", "Ghost-Lit Redeemer", "Bloodbraid Elf",
	"Vampire Nighthawk", "Baneslayer Angel", "Prodigal Sorcerer", "Llanowar Elves", "Grizzly Bears", "Hill Giant", "Air Elemental", "Shivan Dragon", "Lightning Bolt",
	"Divination", "Shock", "Counterspell", "Walking Corpse", "Black Knight", "Pacifism", "Ulamog's Crusher", "Millstone",
	"Plains", "Island", "Swamp", "Mountain", "Forest"]

const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVE := EngineEnums.ZoneId.GRAVEYARD
const ALT := {"mode": "alt_cost"}

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch75"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _bf(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, BF, card_name)


func _hand(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, HAND, card_name)


func _grave(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, GRAVE, card_name)


func _can(engine: RulesEngine, obj: GameObject, extra: Dictionary = {}) -> bool:
	var pl := engine.kw.plan(obj.owner_id, obj, extra)
	return bool(pl.ok) and engine.can_afford(obj.owner_id, pl.cost)


func _offers(engine: RulesEngine, obj: GameObject, special: String) -> Array:
	return engine.kw.special_actions(obj.owner_id).filter(func(a) -> bool: return a.object_id == obj.object_id and str(a.extra.get("special", "")) == special)


func _player(pid: int) -> int:
	return TargetingManager.encode_player(pid)


## The other player gets the turn's priority with nothing on the stack.
func _give(engine: RulesEngine, pid: int) -> void:
	engine.priority.give(engine.state, pid)


func _walker(engine: RulesEngine, pid: int, card_name: String, loyalty: int) -> GameObject:
	var w := _bf(engine, pid, card_name)
	w.counters["loyalty"] = loyalty
	return w


func _attack(engine: RulesEngine, ids: Array) -> void:
	for oid in ids:
		(engine.state.objects[oid] as GameObject).summoned_this_turn = false
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_ATTACKERS
	engine.state.awaiting = {"player_id": 0}
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_ATTACKERS
	a.player_id = 0
	a.extra = {attackers = ids}
	assert_true(engine.submit(a).ok, "attack declared")
	Play.resolve(engine)


# --- Other ways to pay -------------------------------------------------------------------------------------------------------------

func test_return_lands_instead_of_mana() -> void:
	var engine := Play.new_game(db)
	var gush := _hand(engine, 0, "Gush")
	_bf(engine, 0, "Island")
	assert_false(_can(engine, gush, ALT), "one Island isn't enough")
	_bf(engine, 0, "Island")
	_bf(engine, 0, "Forest")
	assert_true(Play.cast(engine, 0, gush, [], ALT).ok, "cast by returning two Islands")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, BF, 0, "Island"), 0, "both are gone")
	assert_eq(Play.count_in(engine, BF, 0, "Forest"), 1, "the Forest stays")
	assert_eq(Play.hand(engine, 0), 4, "two Islands and two cards")


func test_daze_counters_unless_they_pay() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 1)
	_bf(engine, 1, "Island")
	var daze := _hand(engine, 1, "Daze")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Lightning Bolt"), [_player(1)]).ok, "Bolt")
	var bolt := (engine.state.stack as MagicStack).top()
	_give(engine, 1)
	var r := Play.cast(engine, 1, daze, [bolt.stack_id], ALT)
	assert_true(r.ok, "Daze for an Island: %s" % r.error)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), 40, "countered: nothing left to pay {1}")
	assert_eq(Play.count_in(engine, HAND, 1, "Island"), 1, "the Island is back in hand")


func test_sacrifice_instead_of_mana() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 2)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Fireblast"), [_player(1)], ALT).ok, "two Mountains")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), 36, "4 damage")
	assert_eq(Play.count_in(engine, GRAVE, 0, "Mountain"), 2, "sacrificed")


func test_life_instead_of_mana_needs_its_condition() -> void:
	var engine := Play.new_game(db)
	var giant := _bf(engine, 1, "Hill Giant")
	var snuff := _hand(engine, 0, "Snuff Out")
	assert_false(_can(engine, snuff, ALT), "no Swamp")
	_bf(engine, 0, "Swamp")
	assert_true(Play.cast(engine, 0, snuff, [giant.object_id], ALT).ok, "with a Swamp")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), 36, "4 life paid")
	assert_eq(Play.count_in(engine, GRAVE, 1, "Hill Giant"), 1, "destroyed")


func test_discard_two_cards_instead_of_mana() -> void:
	var engine := Play.new_game(db)
	var foil := _hand(engine, 1, "Foil")
	Play.lands(engine, db, 0, "Mountain", 1)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Lightning Bolt"), [_player(1)]).ok, "Bolt")
	_give(engine, 1)
	_hand(engine, 1, "Island")
	assert_false(_can(engine, foil, ALT), "an Island card and no other card")
	_hand(engine, 1, "Grizzly Bears")
	var bolt := (engine.state.stack as MagicStack).top()
	assert_true(Play.cast(engine, 1, foil, [bolt.stack_id], ALT).ok, "an Island and another card")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), 40, "countered")
	assert_eq(Play.hand(engine, 1), 0, "both discarded")


func test_an_opponent_gains_life_instead_of_mana() -> void:
	var engine := Play.new_game(db)
	var bears := _bf(engine, 0, "Grizzly Bears")
	_bf(engine, 0, "Forest")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Invigorate"), [bears.object_id], ALT).ok, "cast")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), 43, "they gained 3")
	assert_eq(engine.power_of(bears), 6, "+4/+4")


func test_free_when_the_opponent_has_the_land() -> void:
	var engine := Play.new_game(db)
	var giant := _bf(engine, 1, "Hill Giant")
	var sub := _hand(engine, 0, "Submerge")
	_bf(engine, 0, "Island")
	assert_false(_can(engine, sub, ALT), "no Forest over there")
	_bf(engine, 1, "Forest")
	assert_true(Play.cast(engine, 0, sub, [giant.object_id], ALT).ok, "free")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, BF, 1, "Hill Giant"), 0, "on top of the library")
	assert_eq([_can(engine, _hand(engine, 0, "Massacre"), ALT)], [false], "Massacre looks for a Plains and a Swamp")


func test_shoal_x_is_the_exiled_card() -> void:
	var engine := Play.new_game(db)
	var shoal := _hand(engine, 0, "Nourishing Shoal")
	assert_false(_can(engine, shoal, ALT), "no other green card")
	_hand(engine, 0, "Grizzly Bears")
	assert_true(Play.cast(engine, 0, shoal, [], ALT).ok, "exile the Bears")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), 42, "X is the Bears' mana value")
	assert_eq(Play.count_in(engine, EXILE, 0, "Grizzly Bears"), 1, "exiled")


func test_trap_condition() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 1)
	var trap := _hand(engine, 0, "Whiplash Trap")
	assert_false(_can(engine, trap, ALT), "nothing entered")
	for _i in 2:
		var c := _hand(engine, 1, "Grizzly Bears")
		engine.state.zones.move(c.object_id, BF)
		engine.process_zone_events()
	assert_true(_can(engine, trap, ALT), "two creatures entered under their control this turn: {U}")


func test_lifelink_sees_life_doublers() -> void:
	var engine := Play.new_game(db)
	var hawk := _bf(engine, 0, "Vampire Nighthawk")
	_bf(engine, 0, "Boon Reflection")
	_attack(engine, [hawk.object_id])
	engine.apply_combat_damage()
	assert_eq([Play.life(engine, 0), Play.life(engine, 1)], [44, 38], "2 damage, twice that much life")


# --- Keywords given to spells and cards --------------------------------------------------------------------------------------------

func test_snapcaster_flashback_wears_off() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 2)
	Play.lands(engine, db, 0, "Mountain", 1)
	var bolt := _grave(engine, 0, "Lightning Bolt")
	assert_false(_can(engine, bolt, {"mode": "flashback"}), "not yet")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Snapcaster Mage")).ok, "Snapcaster")
	Play.resolve(engine)
	assert_true(_can(engine, bolt, {"mode": "flashback"}), "for its mana cost")
	engine.state.turn_number += 1
	assert_false(engine.kw.kw_of(bolt).has("flashback"), "only this turn")


func test_past_in_flames_and_lier() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 5)
	var bolt := _grave(engine, 0, "Lightning Bolt")
	var bears := _grave(engine, 0, "Grizzly Bears")
	var lier := _bf(engine, 0, "Lier, Disciple of the Drowned")
	assert_true(engine.kw.kw_of(bolt).has("flashback"), "Lier gives it")
	assert_false(engine.kw.kw_of(bears).has("flashback"), "not to a creature card")
	engine.state.zones.move(lier.object_id, EXILE)
	engine.process_zone_events()
	assert_false(engine.kw.kw_of(bolt).has("flashback"), "Lier is gone")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Past in Flames")).ok, "cast")
	Play.resolve(engine)
	assert_true(engine.kw.kw_of(bolt).has("flashback"), "Past in Flames gives it too")
	var late := _grave(engine, 0, "Shock")
	assert_false(engine.kw.kw_of(late).has("flashback"), "not to a card that got there later")
	assert_true(Play.cast(engine, 0, bolt, [_player(1)], {"mode": "flashback"}).ok, "cast from the graveyard")
	Play.resolve(engine)
	assert_eq([Play.life(engine, 1), Play.count_in(engine, EXILE, 0, "Lightning Bolt")], [37, 1], "then exiled")


func test_underworld_breach_escape() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 1)
	_bf(engine, 0, "Underworld Breach")
	var bolt := _grave(engine, 0, "Lightning Bolt")
	_grave(engine, 0, "Shock")
	_grave(engine, 0, "Grizzly Bears")
	assert_false(_can(engine, bolt, {"mode": "escape"}), "only two other cards")
	_grave(engine, 0, "Hill Giant")
	assert_true(Play.cast(engine, 0, bolt, [_player(1)], {"mode": "escape"}).ok, "three other cards")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), 37, "3 damage")
	assert_eq(engine.state.zones.get_zone(EXILE, 0).size(), 3, "the three cards were exiled")


func test_sedris_gives_unearth() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 3)
	var giant := _grave(engine, 0, "Hill Giant")
	assert_eq(_offers(engine, giant, "unearth").size(), 0, "nothing without Sedris")
	_bf(engine, 0, "Sedris, the Traitor King")
	var acts := _offers(engine, giant, "unearth")
	assert_eq(acts.size(), 1, "unearth {2}{B}")
	if acts.is_empty():
		return
	assert_true(engine.kw.submit_special(acts[0]).ok, "unearthed")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, BF, 0, "Hill Giant"), 1, "back")


func test_first_spell_each_turn_has_cascade() -> void:
	var engine := Play.new_game(db, "Shock")
	Play.lands(engine, db, 0, "Forest", 4)
	_bf(engine, 0, "Maelstrom Nexus")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Grizzly Bears")).ok, "the first spell")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, GRAVE, 0, "Shock"), 1, "a Shock was cascaded into")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Grizzly Bears")).ok, "the second")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, GRAVE, 0, "Shock"), 1, "no cascade")


func test_cascade_cascade() -> void:
	var engine := Play.new_game(db, "Ornithopter")
	Play.lands(engine, db, 0, "Forest", 8)
	_bf(engine, 0, "Zhulodok, Void Gorger")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Ulamog's Crusher")).ok, "an 8-drop colorless spell")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, BF, 0, "Ornithopter"), 2, "cascaded twice")


func test_storm_from_prismari() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 3)
	_bf(engine, 0, "Prismari, the Inspiration")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Shock"), [_player(1)]).ok, "first")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), 38, "no copies")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Shock"), [_player(1)]).ok, "second")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), 34, "one copy")


func test_rebound_only_from_hand() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 3)
	_bf(engine, 0, "Cast Through Time")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Shock"), [_player(1)]).ok, "from hand")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EXILE, 0, "Shock"), 1, "exiled, to be cast again")
	_bf(engine, 0, "Lier, Disciple of the Drowned")
	assert_eq(Play.count_in(engine, GRAVE, 0, "Shock"), 0, "not in the graveyard")


func test_spell_you_cast_gains_rebound() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 3)
	var tai := _bf(engine, 0, "Taigam, Ojutai Master")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Shock"), [_player(1)]).ok, "Taigam hasn't attacked")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, GRAVE, 0, "Shock"), 1, "graveyard as usual")
	tai.attacked_turn = engine.state.turn_number
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Shock"), [_player(1)]).ok, "now it has")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EXILE, 0, "Shock"), 1, "rebound")


func test_given_foretell() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 2)
	_bf(engine, 0, "Dream Devourer")
	var corpse := _hand(engine, 0, "Walking Corpse")
	var acts := _offers(engine, corpse, "foretell")
	assert_eq(acts.size(), 1, "every card in hand has foretell")
	if acts.is_empty():
		return
	assert_true(engine.kw.submit_special(acts[0]).ok, "foretold")
	assert_eq(Play.count_in(engine, EXILE, 0, "Walking Corpse"), 1, "exiled face down")
	engine.state.turn_number += 2
	var away: GameObject = engine.state.objects[engine.state.zones.get_zone(EXILE, 0).object_ids[0]]
	var pl := engine.kw.plan(0, away, {"mode": "foretold"})
	assert_true(bool(pl.ok), "castable later")
	assert_eq((pl.cost as ManaCost).cmc() if pl.ok else -1, 1, "{1}{B} less {2} leaves {B}: only generic mana comes off")


func test_next_spell_has_affinity() -> void:
	var engine := Play.new_game(db)
	var sah := _walker(engine, 0, "Saheeli, the Gifted", 4)
	for _i in 3:
		_bf(engine, 0, "Ornithopter")
	var a := _hand(engine, 0, "Millstone")
	var b := _hand(engine, 0, "Millstone")
	assert_false(_can(engine, a), "costs {2}")
	assert_true(Play.activate(engine, 0, sah, Play.ability(sah, &"ACTIVATED", 1)).ok, "+1")
	Play.resolve(engine)
	assert_true(Play.cast(engine, 0, a).ok, "free with three artifacts")
	Play.resolve(engine)
	assert_false(_can(engine, b), "only the next spell")


func test_yidris_gives_cascade_for_the_turn() -> void:
	var engine := Play.new_game(db, "Shock")
	Play.lands(engine, db, 0, "Forest", 2)
	var yid := _bf(engine, 0, "Yidris, Maelstrom Wielder")
	engine.triggers.fire_object_event(engine, "COMBAT_DAMAGE_TO_PLAYER", yid, {"defender": 1, "amount": 5})
	Play.resolve(engine)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Grizzly Bears")).ok, "cast")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, GRAVE, 0, "Shock"), 1, "cascade")


# --- Emblems -----------------------------------------------------------------------------------------------------------------------

func _emblem(engine: RulesEngine, pid: int, card_name: String, targets: Array = []) -> void:
	var w := _walker(engine, pid, card_name, 12)
	var last: Ability = null
	for a in (w.definition as CardDefinition).abilities:
		for fx in (a as Ability).effects:
			if (fx as AbilityEffect).kind == &"EMBLEM":
				last = a
	assert_true(last != null, card_name + " has an emblem ability")
	assert_true(Play.activate(engine, pid, w, last, targets).ok, card_name + " activated")
	Play.resolve(engine)
	if Play.count_in(engine, BF, pid, card_name) > 0:
		engine.state.zones.move(Play.on_battlefield(engine, pid, card_name).object_id, GRAVE)
		engine.process_zone_events()


func test_emblem_with_a_trigger() -> void:
	var engine := Play.new_game(db)
	_emblem(engine, 0, "Chandra, Torch of Defiance")
	Play.lands(engine, db, 0, "Forest", 2)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Grizzly Bears")).ok, "cast")
	var before := Play.life(engine, 1)
	Play.resolve(engine, func(dec) -> Variant: return _player(1) if dec.candidates.has(_player(1)) else null)
	assert_eq(Play.life(engine, 1), before - 5, "the emblem deals 5, with Chandra long gone")


func test_emblem_with_a_static() -> void:
	var engine := Play.new_game(db)
	var bears := _bf(engine, 0, "Grizzly Bears")
	_emblem(engine, 0, "Domri Rade")
	for k in ["Double strike", "Trample", "Hexproof", "Haste"]:
		assert_true(engine.has_keyword(bears, k), k)
	assert_false(engine.has_keyword(_bf(engine, 1, "Hill Giant"), "Trample"), "not theirs")


func test_emblem_gives_lands_an_ability() -> void:
	var engine := Play.new_game(db)
	var mount := _bf(engine, 0, "Mountain")
	_emblem(engine, 0, "Koth of the Hammer")
	var given := engine._active_abilities(mount)
	var hit: Ability = null
	for a in given:
		for fx in (a as Ability).effects:
			if (fx as AbilityEffect).kind == &"DEAL_DAMAGE":
				hit = a
	assert_true(hit != null, "the Mountain has \"{T}: 1 damage\"")
	if hit != null:
		assert_true(Play.activate(engine, 0, mount, hit, [_player(1)]).ok, "used")
		Play.resolve(engine)
		assert_eq(Play.life(engine, 1), 39, "1 damage")


func test_emblem_for_an_opponent() -> void:
	var engine := Play.new_game(db)
	_emblem(engine, 0, "Ob Nixilis Reignited", [_player(1)])
	Play.lands(engine, db, 0, "Island", 3)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Divination")).ok, "draw two")
	Play.resolve(engine)
	assert_eq([Play.life(engine, 0), Play.life(engine, 1)], [40, 36], "the opponent's emblem costs them 2 a card")


func test_emblem_retrace() -> void:
	var engine := Play.new_game(db)
	_emblem(engine, 0, "Wrenn and Six")
	Play.lands(engine, db, 0, "Mountain", 1)
	var bolt := _grave(engine, 0, "Lightning Bolt")
	assert_false(_can(engine, bolt, {"mode": "retrace"}), "no land card to discard")
	_hand(engine, 0, "Forest")
	assert_true(Play.cast(engine, 0, bolt, [_player(1)], {"mode": "retrace"}).ok, "retrace")
	Play.resolve(engine)
	assert_eq([Play.life(engine, 1), Play.hand(engine, 0)], [37, 0], "3 damage for a land card")


# --- Can't -------------------------------------------------------------------------------------------------------------------------

func test_one_spell_a_turn() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 2)
	_bf(engine, 1, "Rule of Law")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Shock"), [_player(1)]).ok, "the first")
	Play.resolve(engine)
	assert_false(Play.cast(engine, 0, _hand(engine, 0, "Shock"), [_player(1)]).ok, "not a second")


func test_cant_cast_creature_spells() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Forest", 2)
	Play.lands(engine, db, 0, "Mountain", 1)
	_bf(engine, 0, "Grid Monitor")
	assert_false(Play.cast(engine, 0, _hand(engine, 0, "Grizzly Bears")).ok, "no creature spells")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Shock"), [_player(1)]).ok, "others are fine")


func test_only_from_hand() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 2)
	_bf(engine, 1, "Drannith Magistrate")
	_bf(engine, 0, "Lier, Disciple of the Drowned")
	assert_false(Play.cast(engine, 0, _grave(engine, 0, "Shock"), [_player(1)], {"mode": "flashback"}).ok, "not from the graveyard")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Shock"), [_player(1)]).ok, "from hand")


func test_not_during_your_turn() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 1, "Mountain", 2)
	var elves := _bf(engine, 1, "Prodigal Sorcerer")
	_bf(engine, 0, "Dragonlord Dromoka")
	_give(engine, 1)
	assert_false(Play.cast(engine, 1, _hand(engine, 1, "Shock"), [_player(0)]).ok, "your turn: they can't")
	assert_true(Play.activate(engine, 1, elves, Play.ability(elves), [_player(0)]).ok, "abilities are fine")
	Play.resolve(engine)
	engine.state.active_player_id = 1
	_give(engine, 1)
	assert_true(Play.cast(engine, 1, _hand(engine, 1, "Shock"), [_player(0)]).ok, "their own turn")


func test_not_even_abilities() -> void:
	var engine := Play.new_game(db)
	var tim := _bf(engine, 1, "Prodigal Sorcerer")
	_bf(engine, 0, "Myrel, Shield of Argive")
	_give(engine, 1)
	assert_false(Play.activate(engine, 1, tim, Play.ability(tim), [_player(0)]).ok, "no creature abilities in your turn")


func test_cant_play_lands() -> void:
	var engine := Play.new_game(db)
	var land := _hand(engine, 0, "Forest")
	_bf(engine, 1, "Territorial Dispute")
	assert_false(engine.legal_actions(0).any(func(a) -> bool: return a.kind == GameAction.Kind.PLAY_LAND), "not offered")
	var act := GameAction.new()
	act.kind = GameAction.Kind.PLAY_LAND
	act.player_id = 0
	act.object_id = land.object_id
	assert_false(engine.submit(act).ok, "refused")


func test_silence_for_a_turn() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Plains", 1)
	Play.lands(engine, db, 1, "Mountain", 2)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Orim's Chant"), [_player(1)]).ok, "Chant")
	Play.resolve(engine)
	_give(engine, 1)
	var shock := _hand(engine, 1, "Shock")
	assert_false(Play.cast(engine, 1, shock, [_player(0)]).ok, "silenced")
	engine.state.turn_number += 1
	assert_true(Play.cast(engine, 1, shock, [_player(0)]).ok, "only that turn")


func test_abeyance() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Plains", 2)
	Play.lands(engine, db, 1, "Mountain", 1)
	var tim := _bf(engine, 1, "Prodigal Sorcerer")
	var elves := _bf(engine, 1, "Llanowar Elves")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Abeyance"), [_player(1)]).ok, "cast")
	Play.resolve(engine)
	_give(engine, 1)
	assert_false(Play.cast(engine, 1, _hand(engine, 1, "Shock"), [_player(0)]).ok, "no instants")
	assert_false(Play.activate(engine, 1, tim, Play.ability(tim), [_player(0)]).ok, "no abilities")
	assert_false(engine.activation_locked(elves, true, Play.ability(elves, &"MANA")), "mana abilities still work")


func test_enchanted_creatures_abilities() -> void:
	var engine := Play.new_game(db)
	var tim := _bf(engine, 1, "Prodigal Sorcerer")
	var touch := _bf(engine, 0, "Stupefying Touch")
	touch.attached_to = tim.object_id
	_give(engine, 1)
	assert_false(Play.activate(engine, 1, tim, Play.ability(tim), [_player(0)]).ok, "can't be activated")


func test_not_during_combat() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 1, "Mountain", 1)
	_bf(engine, 0, "Marisi, Breaker of the Coil")
	var shock := _hand(engine, 1, "Shock")
	assert_false(engine._cast_forbidden(shock), "main phase")
	engine.state.step = EngineEnums.Step.DECLARE_ATTACKERS
	assert_true(engine._cast_forbidden(shock), "combat")


# --- Maximum hand size -------------------------------------------------------------------------------------------------------------

func test_hand_size() -> void:
	var engine := Play.new_game(db)
	assert_eq([engine.max_hand_size(0), engine.max_hand_size(1)], [7, 7], "seven")
	_bf(engine, 0, "Gnat Miser")
	assert_eq([engine.max_hand_size(0), engine.max_hand_size(1)], [7, 6], "one less for the opponent")
	_bf(engine, 1, "Cecily, Haunted Mage")
	assert_eq(engine.max_hand_size(1), 10, "eleven, then one less")
	Play.lands(engine, db, 0, "Forest", 8)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Praetor's Counsel")).ok, "cast")
	Play.resolve(engine)
	assert_true(engine.max_hand_size(0) > 1000, "no maximum for the rest of the game")
