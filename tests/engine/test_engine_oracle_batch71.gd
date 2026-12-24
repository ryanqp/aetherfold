@tool
extends McpTestSuite

## Seventy-first group of December 2026 wordings, played with real catalog cards: additional costs to cast a spell (CR 118.8,
## engine/costs/cast_costs.gd) - one of several kinds, a random card, X, any number, showing a card, and what was paid for; every
## "can't be countered"; "if you do" that asks whether it was really done; tokens with names and abilities of their own.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Deadly Dispute", "Costly Plunder", "Goblin Lore", "Goblin Grenade", "Bitter Triumph", "Disaster Radius", "Harvest Pyre", "Vicious Betrayal",
	"Lethal Sting", "Shared Discovery", "Champion of the Path", "Fear of Abduction", "Orator of Ojutai", "Draconic Roar", "Deprive", "Awaken the Blood Avatar",
	"Extus, Oriq Overlord // Awaken the Blood Avatar", "Final Payment", "Voltage Surge", "Toxic Deluge", "Cavern of Souls", "Gaea's Herald", "Banefire",
	"Vexing Shusher", "Insist", "Chimil, the Inner Sun", "Counterspell", "Mana Leak", "Rethink", "Spell Rupture", "Thrilling Discovery", "Foul-Tongue Shriek",
	"Runic Armasaur", "Storm Entity", "Minn, Wily Illusionist", "Back on Track", "Realm of Koh", "Plague Rats", "Squadron Hawk", "Bogbrew Witch", "Festering Newt",
	"Bubbling Cauldron", "Dreadhorde Invasion", "Orcish Bowmasters", "Grizzly Bears", "Hill Giant", "Llanowar Elves", "Goblin Piker", "Shivan Dragon", "Lightning Bolt", "Divination",
	"Ornithopter", "Sol Ring", "Air Elemental", "Mind Stone", "Smuggler's Copter", "Corpse Cobble", "Hardened Scales", "Prodigal Pyromancer",
	"Plains", "Island", "Swamp", "Mountain", "Forest",
	"Swarming of Moria", "Malakir Rebirth // Malakir Mire", "Branchloft Pathway // Boulderloft Pathway", "Esika, God of the Tree // The Prismatic Bridge", "Kazandu Mammoth // Kazandu Valley"]

const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVE := EngineEnums.ZoneId.GRAVEYARD

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch71"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _bf(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, BF, card_name)


func _hand(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, HAND, card_name)


func _player(pid: int) -> int:
	return TargetingManager.encode_player(pid)


func _labels(engine: RulesEngine, spell: GameObject) -> Array:
	return engine.kw.affordable_options(0, spell).map(func(o) -> String: return str(o.get("label", "")))


# --- Additional costs to cast a spell -------------------------------------------------------------------------------------------

func test_an_artifact_or_creature_means_either() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 2)
	var spell := _hand(engine, 0, "Deadly Dispute")
	assert_false(Play.cast(engine, 0, spell).ok, "nothing to sacrifice")
	_bf(engine, 0, "Grizzly Bears")
	assert_true(Play.cast(engine, 0, spell).ok, "a creature will do")
	assert_eq(Play.count_in(engine, GRAVE, 0, "Grizzly Bears"), 1)


func test_the_caster_picks_what_is_sacrificed() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 2)
	var spell := _hand(engine, 0, "Deadly Dispute")
	var elves := _bf(engine, 0, "Llanowar Elves")
	var giant := _bf(engine, 0, "Hill Giant")
	var pl := engine.kw.plan(0, spell, {})
	assert_eq((pl.choosing as Array).size(), 1, "one thing to choose")
	assert_eq(((pl.choosing[0] as Dictionary).candidates as Array).size(), 2)
	assert_true(Play.cast(engine, 0, spell, [], {"cost_picks": {str(pl.choosing[0].index): [giant.object_id]}}).ok)
	assert_eq(Play.count_in(engine, GRAVE, 0, "Hill Giant"), 1, "the Giant, as chosen")
	assert_true(engine.state.zones.get_zone(BF).has(elves.object_id))


func test_a_person_is_asked_before_the_spell_is_cast() -> void:
	var session := GameSession.new()
	session.match_start = GameSession.MatchStart.MAIN_GAME
	session.db = db
	var engine := Play.new_game(db)
	session.engine = engine
	session.you_seat = 0
	engine.interactive_seats = [0]
	Play.lands(engine, db, 0, "Swamp", 2)
	var spell := _hand(engine, 0, "Deadly Dispute")
	_bf(engine, 0, "Llanowar Elves")
	var giant := _bf(engine, 0, "Hill Giant")
	assert_true(session.cast_auto(0, spell.object_id).ok)
	assert_eq(str(session.prompt_for(0).get("kind", "")), "cost", "which creature?")
	assert_eq(spell.zone, HAND, "not cast yet")
	session.answer_prompt(0, "cost", giant.object_id)
	assert_true(session.cost_prompt.is_empty())
	assert_eq(Play.count_in(engine, GRAVE, 0, "Hill Giant"), 1)


func test_a_red_card_means_a_goblin_for_goblin_grenade() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 1)
	var spell := _hand(engine, 0, "Goblin Grenade")
	_bf(engine, 0, "Grizzly Bears")
	assert_false(Play.cast(engine, 0, spell, [_player(1)]).ok, "Bears are no Goblin")
	_bf(engine, 0, "Goblin Piker")
	assert_true(Play.cast(engine, 0, spell, [_player(1)]).ok)
	assert_eq(Play.count_in(engine, GRAVE, 0, "Goblin Piker"), 1)


func test_each_way_to_pay_is_an_option() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 2)
	var bears := _bf(engine, 1, "Grizzly Bears")
	var spell := _hand(engine, 0, "Bitter Triumph")
	_hand(engine, 0, "Island")
	var labels := _labels(engine, spell)
	assert_true(labels.any(func(l) -> bool: return str(l).contains("life")), str(labels))
	assert_true(Play.cast(engine, 0, spell, [bears.object_id], {"cost_alt": 1}).ok)
	assert_eq(Play.life(engine, 0), 37, "3 life paid")
	assert_eq(Play.count_in(engine, HAND, 0, "Island"), 1, "nothing discarded")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, GRAVE, 1, "Grizzly Bears"), 1)


func test_the_revealed_cards_mana_value() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 7)
	var spell := _hand(engine, 0, "Disaster Radius")
	assert_false(Play.cast(engine, 0, spell).ok, "no creature card to reveal")
	_hand(engine, 0, "Hill Giant")
	_bf(engine, 1, "Air Elemental")
	_bf(engine, 1, "Shivan Dragon")
	assert_true(Play.cast(engine, 0, spell).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, HAND, 0, "Hill Giant"), 1, "only shown")
	assert_eq(Play.count_in(engine, GRAVE, 1, "Air Elemental"), 1, "4 damage")
	assert_eq(Play.count_in(engine, BF, 1, "Shivan Dragon"), 1, "4 damage isn't enough for toughness 5")


func test_x_cards_from_the_graveyard() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 2)
	for _i in 4:
		Play.put(engine, db, 0, GRAVE, "Island")
	var giant := _bf(engine, 1, "Hill Giant")
	var spell := _hand(engine, 0, "Harvest Pyre")
	assert_true(_labels(engine, spell).has("Cast with X = 3"), str(_labels(engine, spell)))
	assert_false(_labels(engine, spell).has("Cast with X = 5"), "only four cards there")
	assert_true(Play.cast(engine, 0, spell, [giant.object_id], {"x": 3}).ok)
	assert_eq(Play.count_in(engine, EXILE, 0, "Island"), 3)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, GRAVE, 1, "Hill Giant"), 1)


func test_any_number_of_creatures() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 5)
	var bears := _bf(engine, 0, "Grizzly Bears")
	_bf(engine, 0, "Ornithopter")
	_bf(engine, 0, "Llanowar Elves")
	var spell := _hand(engine, 0, "Vicious Betrayal")
	assert_true(Play.cast(engine, 0, spell, [bears.object_id], {"add_n": 2}).ok)
	assert_eq(engine.state.zones.get_zone(BF).has(bears.object_id), true, "the cheapest two go, not the Bears")
	Play.resolve(engine)
	assert_eq(engine.power_of(bears), 6, "+2/+2 for each of the two")


func test_the_total_power_of_the_sacrificed_creatures() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 1)
	Play.lands(engine, db, 0, "Island", 1)
	_bf(engine, 0, "Hill Giant")
	_bf(engine, 0, "Grizzly Bears")
	var spell := _hand(engine, 0, "Corpse Cobble")
	assert_true(Play.cast(engine, 0, spell, [], {"add_n": 2}).ok)
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), 1)
	for oid in engine.state.zones.get_zone(BF).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.is_token:
			assert_eq(engine.power_of(o), 5)


func test_a_counter_as_a_cost() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 3)
	var giant := _bf(engine, 0, "Hill Giant")
	var theirs := _bf(engine, 1, "Grizzly Bears")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Lethal Sting"), [theirs.object_id]).ok)
	assert_eq(int(giant.counters.get("-1/-1", 0)), 1)


func test_tapped_for_the_cost_is_not_tapped_for_mana() -> void:
	var engine := Play.new_game(db)
	for _i in 4:
		_bf(engine, 0, "Llanowar Elves")
	Play.lands(engine, db, 0, "Forest", 1)
	var spell := _hand(engine, 0, "Shared Discovery")
	Play.cast(engine, 0, spell)
	assert_true((engine.state.stack as MagicStack).is_empty(), "no blue mana")
	var stop := GameAction.new()
	stop.kind = GameAction.Kind.CANCEL_CAST
	engine.submit(stop)
	Play.lands(engine, db, 0, "Island", 1)
	assert_true(Play.cast(engine, 0, spell).ok)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), 3)


func test_beheld_and_exiled_until_it_leaves() -> void:
	var engine := Play.new_game(db)
	var elemental := _bf(engine, 0, "Air Elemental")
	Play.lands(engine, db, 0, "Mountain", 4)
	var champion := _hand(engine, 0, "Champion of the Path")
	assert_true(Play.cast(engine, 0, champion).ok)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 0, "Air Elemental"), 1, "exiled to pay for it")
	assert_true(elemental != null)
	Play.resolve(engine)
	var on_bf := Play.on_battlefield(engine, 0, "Champion of the Path")
	assert_true(on_bf != null)
	engine.state.zones.move(on_bf.object_id, GRAVE, 0)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, HAND, 0, "Air Elemental"), 1, "back to its owner's hand")


func test_a_dragon_revealed_or_controlled() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 2)
	var bears := _bf(engine, 1, "Grizzly Bears")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Draconic Roar"), [bears.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), 40, "no Dragon")
	engine = Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 2)
	bears = _bf(engine, 1, "Grizzly Bears")
	_bf(engine, 0, "Shivan Dragon")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Draconic Roar"), [bears.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), 37, "controlled a Dragon")
	engine = Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 2)
	bears = _bf(engine, 1, "Grizzly Bears")
	_hand(engine, 0, "Shivan Dragon")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Draconic Roar"), [bears.object_id], {"add": true}).ok)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), 37, "revealed a Dragon card")


func test_paid_or_not_changes_the_damage() -> void:
	for paid in [false, true]:
		var engine := Play.new_game(db)
		Play.lands(engine, db, 0, "Mountain", 1)
		_bf(engine, 0, "Sol Ring")
		var giant := _bf(engine, 1, "Air Elemental")
		assert_true(Play.cast(engine, 0, _hand(engine, 0, "Voltage Surge"), [giant.object_id], {"add": true} if paid else {}).ok)
		Play.resolve(engine)
		assert_eq(Play.count_in(engine, GRAVE, 1, "Air Elemental"), 1 if paid else 0)
		assert_eq(Play.count_in(engine, GRAVE, 0, "Sol Ring"), 1 if paid else 0)


func test_cheaper_for_each_creature_sacrificed() -> void:
	var engine := Play.new_game(db)
	var spell := _hand(engine, 0, "Extus, Oriq Overlord // Awaken the Blood Avatar")
	for _i in 3:
		_bf(engine, 0, "Ornithopter")
	var how := {}
	for o in engine.kw.cast_options(0, spell):
		if how.is_empty() and str(o.label).contains("Awaken the Blood Avatar"):
			how = (o.extra as Dictionary).duplicate()
	assert_false(how.is_empty(), "the back face can be cast")
	var full := engine.kw.plan(0, spell, how)
	how["add"] = true
	how["add_n"] = 2
	var less := engine.kw.plan(0, spell, how)
	assert_eq((full.cost as ManaCost).generic - (less.cost as ManaCost).generic, 4, "{2} less for each of the two")


func test_free_spells_still_pay_additional_costs() -> void:
	var engine := Play.new_game(db)
	var bears := _bf(engine, 1, "Grizzly Bears")
	var spell := _hand(engine, 0, "Deadly Dispute")
	assert_false(engine.cast_free(0, spell.object_id), "nothing to sacrifice (CR 118.9d)")
	_bf(engine, 0, "Sol Ring")
	assert_true(engine.cast_free(0, spell.object_id))
	assert_eq(Play.count_in(engine, GRAVE, 0, "Sol Ring"), 1)
	assert_eq(Play.count_in(engine, BF, 1, "Grizzly Bears"), 1, str(bears.object_id))


# --- Can't be countered ---------------------------------------------------------------------------------------------------------

## Player 0 casts `spell_name` (with `extra`), player 1 answers with Counterspell; true when the spell was countered.
func _countered(engine: RulesEngine, spell: GameObject, targets: Array = [], extra: Dictionary = {}) -> bool:
	var counter := _hand(engine, 1, "Counterspell")
	Play.lands(engine, db, 1, "Island", 2)
	var r := Play.cast(engine, 0, spell, targets, extra)
	assert_true(r.ok, r.error)
	var sid := (engine.state.stack as MagicStack).top().stack_id
	engine.submit(Fixtures.pass_priority(0))
	var r2 := Play.cast(engine, 1, counter, [sid])
	assert_true(r2.ok, "Counterspell: " + r2.error)
	engine.submit(Fixtures.pass_priority(1))
	engine.submit(Fixtures.pass_priority(0))
	for e in (engine.state.stack as MagicStack).entries:
		if (e as StackEntry).stack_id == sid:
			return false
	return true


func test_statics_that_stop_counterspells() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Forest", 2)
	assert_true(_countered(engine, _hand(engine, 0, "Grizzly Bears")), "nothing stops it")
	engine = Play.new_game(db)
	Play.lands(engine, db, 0, "Forest", 2)
	_bf(engine, 1, "Gaea's Herald")
	assert_false(_countered(engine, _hand(engine, 0, "Grizzly Bears")), "creature spells can't be countered, whoever controls the Herald")
	engine = Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 3)
	_bf(engine, 0, "Gaea's Herald")
	assert_true(_countered(engine, _hand(engine, 0, "Divination")), "Divination is no creature")
	engine = Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 3)
	_bf(engine, 0, "Chimil, the Inner Sun")
	assert_false(_countered(engine, _hand(engine, 0, "Divination")))


func test_banefire_needs_five() -> void:
	for x in [4, 5]:
		var engine := Play.new_game(db)
		Play.lands(engine, db, 0, "Mountain", 6)
		assert_eq(_countered(engine, _hand(engine, 0, "Banefire"), [_player(1)], {"x": x}), x < 5, "X = %d" % x)


func test_mana_that_makes_a_spell_uncounterable() -> void:
	var engine := Play.new_game(db)
	var cavern := _bf(engine, 0, "Cavern of Souls")
	Play.resolve(engine)
	cavern.chosen_type = "Bear"
	Play.lands(engine, db, 0, "Forest", 1)
	assert_false(_countered(engine, _hand(engine, 0, "Grizzly Bears")), "paid with the Cavern's colored mana")


func test_the_next_creature_spell_only() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Forest", 5)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Insist")).ok)
	Play.resolve(engine)
	assert_false(_countered(engine, _hand(engine, 0, "Grizzly Bears")))
	Play.resolve(engine)
	assert_true(_countered(engine, _hand(engine, 0, "Grizzly Bears")), "only the next one")


func test_counter_unless_they_pay_x() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 5)
	Play.lands(engine, db, 1, "Island", 3)
	var rethink := _hand(engine, 1, "Rethink")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Hill Giant")).ok)
	var sid := (engine.state.stack as MagicStack).top().stack_id
	engine.submit(Fixtures.pass_priority(0))
	assert_true(Play.cast(engine, 1, rethink, [sid]).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, GRAVE, 0, "Hill Giant"), 1, "one land left can't pay {4}")


# --- "If you do" and "that much" ------------------------------------------------------------------------------------------------

func test_if_you_do_after_you_may() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 1)
	Play.lands(engine, db, 0, "Plains", 1)
	var spell := _hand(engine, 0, "Thrilling Discovery")
	_hand(engine, 0, "Island")
	_hand(engine, 0, "Island")
	assert_true(Play.cast(engine, 0, spell).ok)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), 42)
	assert_eq(Play.hand(engine, 0), 3, "two discarded, three drawn")


func test_that_much_life_is_what_was_lost() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 1)
	var a := _bf(engine, 0, "Grizzly Bears")
	var b := _bf(engine, 0, "Hill Giant")
	var cs := CombatState.new()
	cs.attacker_ids = [a.object_id, b.object_id]
	engine.state.combat = cs
	engine.state.step = EngineEnums.Step.DECLARE_ATTACKERS
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Foul-Tongue Shriek"), [_player(1)]).ok)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), 38)
	assert_eq(Play.life(engine, 0), 42)


func test_other_spells_cast_this_turn() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 3)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Lightning Bolt"), [_player(1)]).ok)
	Play.resolve(engine)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Storm Entity")).ok)
	Play.resolve(engine)
	assert_eq(engine.power_of(Play.on_battlefield(engine, 0, "Storm Entity")), 2, "one other spell, not two")


func test_counter_doublers_see_amass_and_the_like() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 0, "Hardened Scales")
	Play.lands(engine, db, 0, "Mountain", 3)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Swarming of Moria")).ok)
	Play.resolve(engine)
	var army: GameObject = null
	for oid in engine.state.zones.get_zone(BF).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.is_token and engine.is_creature_now(o):
			army = o
	assert_true(army != null, "amass makes an Army")
	if army != null:
		assert_true((army.definition as CardDefinition).type_line.contains("Orc"), (army.definition as CardDefinition).type_line)
		assert_eq(engine.power_of(army), 3, "two counters, one more from Hardened Scales")


# --- Tokens and names -----------------------------------------------------------------------------------------------------------

func test_a_token_with_its_own_ability() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 4)
	var realm := _bf(engine, 0, "Realm of Koh")
	assert_true(Play.activate(engine, 0, realm, Play.ability(realm)).ok)
	Play.resolve(engine)
	var spirit: GameObject = null
	for oid in engine.state.zones.get_zone(BF).object_ids:
		if (engine.state.objects[oid] as GameObject).is_token:
			spirit = engine.state.objects[oid]
	assert_true(spirit != null)
	var bears := _bf(engine, 1, "Grizzly Bears")
	spirit.summoned_this_turn = false
	if spirit != null:
		assert_false(engine._can_block(bears.object_id, 1, spirit.object_id), "only Spirits block it")
		assert_false(engine._can_block(spirit.object_id, 0, bears.object_id), "and it blocks only Spirits")


func test_creatures_named() -> void:
	var engine := Play.new_game(db)
	var rat := _bf(engine, 0, "Plague Rats")
	assert_eq(engine.power_of(rat), 1)
	_bf(engine, 1, "Plague Rats")
	assert_eq(engine.power_of(rat), 2, "on the battlefield, anyone's")


func test_a_card_named_one_or_the_other() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 2)
	var witch := _bf(engine, 0, "Bogbrew Witch")
	witch.summoned_this_turn = false
	Play.put(engine, db, 0, EngineEnums.ZoneId.LIBRARY, "Bubbling Cauldron")
	assert_true(Play.activate(engine, 0, witch, Play.ability(witch)).ok)
	Play.resolve(engine)
	var pot := Play.on_battlefield(engine, 0, "Bubbling Cauldron")
	assert_true(pot != null, "found by the second name")
	if pot != null:
		assert_true(pot.tapped)


# --- Cards with two faces to play (CR 712.11b) ----------------------------------------------------------------------------------

func _play_back(engine: RulesEngine, pid: int, obj: GameObject) -> SubmitResult:
	var a := GameAction.new()
	a.kind = GameAction.Kind.PLAY_LAND
	a.player_id = pid
	a.object_id = obj.object_id
	a.extra = {"face": "back"}
	return engine.submit(a)


func test_back_face_played_as_a_land() -> void:
	var engine := Play.new_game(db)
	var card := _hand(engine, 0, "Kazandu Mammoth // Kazandu Valley")
	var offered := false
	for a in engine.legal_actions(0):
		var ga := a as GameAction
		if ga.kind == GameAction.Kind.PLAY_LAND and ga.object_id == card.object_id and str(ga.extra.get("face", "")) == "back":
			offered = true
	assert_true(offered, "the land side is offered")
	assert_eq((card.definition as CardDefinition).name.begins_with("Kazandu Mammoth"), true, "looking doesn't turn the card")
	assert_true(_play_back(engine, 0, card).ok)
	var land := Play.on_battlefield(engine, 0, "Kazandu Valley")
	assert_true(land != null, "on the battlefield as the land")
	if land == null:
		return
	assert_true(land.tapped, "it enters tapped")
	assert_false(_play_back(engine, 0, _hand(engine, 0, "Kazandu Mammoth // Kazandu Valley")).ok, "one land a turn")
	## Anywhere else it is its front face again (CR 712.8a).
	engine.state.zones.move(land.object_id, HAND, 0)
	assert_eq(Play.count_in(engine, HAND, 0, "Kazandu Valley"), 0)


func test_both_faces_lands() -> void:
	var engine := Play.new_game(db)
	var path := _hand(engine, 0, "Branchloft Pathway // Boulderloft Pathway")
	assert_true(_play_back(engine, 0, path).ok)
	var land := Play.on_battlefield(engine, 0, "Boulderloft Pathway")
	assert_true(land != null)
	if land != null:
		assert_eq(engine._produced_mana(land.object_id, (land.definition as CardDefinition).mana_abilities()[0].ability_id).w, 1, "the back makes white")


func test_back_face_cast_and_called_off() -> void:
	var engine := Play.new_game(db)
	for land in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
		Play.lands(engine, db, 0, land, 1)
	var esika := _hand(engine, 0, "Esika, God of the Tree // The Prismatic Bridge")
	assert_true(Play.cast(engine, 0, esika, [], {"face": "back"}).ok, "the back costs {W}{U}{B}{R}{G}")
	assert_true((engine.state.stack as MagicStack).entries.size() == 1)
	Play.resolve(engine)
	var bridge := Play.on_battlefield(engine, 0, "The Prismatic Bridge")
	assert_true(bridge != null, "it resolves as its back face")
	if bridge != null:
		assert_false(engine.is_creature_now(bridge), "an enchantment")
	engine = Play.new_game(db)
	Play.lands(engine, db, 0, "Forest", 1)
	esika = _hand(engine, 0, "Esika, God of the Tree // The Prismatic Bridge")
	Play.cast(engine, 0, esika, [], {"face": "back"})
	var stop := GameAction.new()
	stop.kind = GameAction.Kind.CANCEL_CAST
	engine.submit(stop)
	assert_true((esika.definition as CardDefinition).name.begins_with("Esika"), "not paid for: its front again")


func test_the_table_asks_which_face() -> void:
	var s := GameSession.new()
	s.match_start = GameSession.MatchStart.MAIN_GAME
	s.db = db
	var engine := Play.new_game(db)
	s.engine = engine
	s.you_seat = 0
	engine.interactive_seats = [0]
	Play.lands(engine, db, 0, "Forest", 3)
	var card := _hand(engine, 0, "Kazandu Mammoth // Kazandu Valley")
	var labels: Array = []
	var land_entry := {}
	for e in s.card_menu(card.object_id):
		labels.append(str(e.label))
		if str(e.kind) == "land":
			land_entry = e
	assert_true(labels.has("Cast"), str(labels))
	assert_false(land_entry.is_empty(), "and the land: %s" % str(labels))
	if not land_entry.is_empty():
		assert_true(s.run_card_entry(card.object_id, land_entry).ok)
		assert_true(Play.on_battlefield(engine, 0, "Kazandu Valley") != null)
