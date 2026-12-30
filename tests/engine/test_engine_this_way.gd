@tool
extends McpTestSuite

## Real cards about the damage they just dealt (HurtWords, HurtEffects, excess damage CR 120.10), energy (EnergyWords, CR 107.14), "−X" loyalty
## abilities, abilities given in quotation marks to a group (QuoteWords), a counter of your choice, and lands that keep an ability until the
## exiled card is cast (Lasting NOT_CAST).

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const AbilityCosts := preload("res://engine/costs/ability_costs.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE

const CARDS := ["Chandra, Flamecaller", "Sorin, Grim Nemesis", "Huatli, Warrior Poet", "Flame Spill", "Ram Through", "Orbital Plunge", "Bottle-Cap Blast",
	"Fall of Cair Andros", "Aggravate", "Redcap Melee", "Skeletonize", "Incinerate", "Harnessed Lightning", "Wrath of the Skies", "Aether Refinery",
	"Izzet Generatorium", "Empyreal Voyager", "Flycatcher Giraffid", "Rakish Revelers", "Gliding Licid", "Planeswalker's Fury", "Divergent Growth", "Showstopper",
	"Shoving Match", "Resuscitate", "Themberchaud", "Assaultron Dominator", "Commander Mustard", "The Last Agni Kai", "Contest of Claws"]
const PARTIAL := ["Sorin, Grim Nemesis"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Memnite", "Lightning Bolt", "Shock", "Craw Wurm", "Colossal Dreadmaw", "Murder", "Drudge Skeletons", "Shivan Dragon",
	"Savannah Lions", "Raise the Alarm", "Plains", "Island", "Mountain", "Forest", "Swamp"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_this_way"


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


func _there(e: RulesEngine, o: GameObject) -> bool:
	return (e.state.zones.get_zone(BF) as Zone).object_ids.has(o.object_id)


func _life(e: RulesEngine, pid: int) -> int:
	return e.state.players[pid].life


func _p(pid: int) -> int:
	return TargetingManager.encode_player(pid)


func _named(e: RulesEngine, pid: int, name: String) -> int:
	return Play.count_in(e, BF, pid, name)


func test_all_read() -> void:
	for n in CARDS:
		var def := db.definition_for(n)
		assert_true(def != null, "%s is in the catalog" % n)
		if not n in PARTIAL:
			assert_eq(db.unread_lines(def).size(), 0, "%s: %s" % [n, db.unread_lines(def)])


# --- −X loyalty abilities ---------------------------------------------------------------------------------------------

## The ability whose cost is any number of loyalty counters.
func _minus_x(o: GameObject) -> Ability:
	for a in (o.definition as CardDefinition).abilities:
		var ab := a as Ability
		if ab.restrictions.has("LOYALTY") and AbilityCosts.counts(ab):
			return ab
	return null


func test_minus_x_takes_that_many_counters() -> void:
	var e := _game()
	var chandra := _bf(e, 0, "Chandra, Flamecaller")
	chandra.counters["loyalty"] = 4
	var bears := _bf(e, 1, "Grizzly Bears")
	var giant := _bf(e, 1, "Hill Giant")
	var ab := _minus_x(chandra)
	assert_true(ab != null, "the −X ability is there")
	assert_false(Play.activate(e, 0, chandra, ab, [], {"x": 5}).ok, "no more than its loyalty (CR 606.6)")
	var done := Play.activate(e, 0, chandra, ab, [], {"x": 2})
	assert_true(done.ok, done.error)
	assert_eq(int(chandra.counters["loyalty"]), 2, "two counters paid")
	Play.resolve(e)
	assert_false(_there(e, bears), "2 damage kills a 2/2")
	assert_true(_there(e, giant), "but not a 3/3")
	assert_false(Play.activate(e, 0, chandra, ab, [], {"x": 1}).ok, "one loyalty ability each turn (CR 606.3)")


func test_minus_x_with_a_target_and_life() -> void:
	var e := _game()
	var sorin := _bf(e, 0, "Sorin, Grim Nemesis")
	sorin.counters["loyalty"] = 6
	var giant := _bf(e, 1, "Hill Giant")
	var life := _life(e, 0)
	var done := Play.activate(e, 0, sorin, _minus_x(sorin), [giant.object_id], {"x": 3})
	assert_true(done.ok, done.error)
	Play.resolve(e)
	assert_false(_there(e, giant), "3 damage")
	assert_eq(_life(e, 0), life + 3, "and 3 life")
	assert_eq(int(sorin.counters["loyalty"]), 3, "three counters gone")


func test_creatures_dealt_damage_this_way_cant_block() -> void:
	var e := _game()
	var huatli := _bf(e, 0, "Huatli, Warrior Poet")
	huatli.counters["loyalty"] = 3
	var wurm := _bf(e, 1, "Craw Wurm")
	var bears := _bf(e, 0, "Grizzly Bears")
	var done := Play.activate(e, 0, huatli, _minus_x(huatli), [], {"x": 2})
	assert_true(done.ok, done.error)
	Play.resolve(e)
	assert_eq(wurm.damage_marked, 2, "both on the only creature that isn't yours")
	assert_true(e.has_keyword(wurm, "Can't block"), "it can't block this turn")
	assert_false(e.has_keyword(bears, "Can't block"), "one that wasn't dealt damage still can")


# --- Excess damage ----------------------------------------------------------------------------------------------------

func test_excess_damage_goes_to_the_controller() -> void:
	var e := _game()
	var bears := _bf(e, 1, "Grizzly Bears")
	var life := _life(e, 1)
	_cast(e, 0, "Flame Spill", [bears.object_id])
	assert_false(_there(e, bears), "2 of the 4 damage is enough")
	assert_eq(_life(e, 1), life - 2, "the other 2 go to its controller")


func test_trample_only_spill() -> void:
	var e := _game()
	var maw := _bf(e, 0, "Colossal Dreadmaw")
	var giant := _bf(e, 0, "Hill Giant")
	var bears := _bf(e, 1, "Grizzly Bears")
	var lions := _bf(e, 1, "Savannah Lions")
	var life := _life(e, 1)
	_cast(e, 0, "Ram Through", [giant.object_id, lions.object_id])
	assert_eq(_life(e, 1), life, "no trample, nothing spills over")
	assert_false(_there(e, lions), "3 damage to a 2/1")
	_cast(e, 0, "Ram Through", [maw.object_id, bears.object_id])
	assert_eq(_life(e, 1), life - 4, "6 damage from a trampler to a 2/2")


func test_excess_damage_makes_things() -> void:
	var e := _game()
	var maw := _bf(e, 1, "Colossal Dreadmaw")
	var bears := _bf(e, 1, "Grizzly Bears")
	_cast(e, 0, "Orbital Plunge", [maw.object_id])
	assert_eq(Play.tokens(e, 0), 0, "6 damage to a 6/6 is exactly enough")
	e = _game()
	bears = _bf(e, 1, "Grizzly Bears")
	_cast(e, 0, "Orbital Plunge", [bears.object_id])
	assert_eq(Play.tokens(e, 0), 1, "a Lander for damaging a 2/2")
	bears = _bf(e, 1, "Grizzly Bears")
	_cast(e, 0, "Bottle-Cap Blast", [bears.object_id])
	assert_eq(Play.tokens(e, 0), 4, "three Treasures for 5 damage to a 2/2")
	_cast(e, 0, "Bottle-Cap Blast", [_p(1)])
	assert_eq(Play.tokens(e, 0), 4, "none for damage to a player")


func test_damage_already_there_counts() -> void:
	var e := _game()
	var giant := _bf(e, 1, "Hill Giant")
	_cast(e, 0, "Shock", [giant.object_id])
	_cast(e, 0, "Bottle-Cap Blast", [giant.object_id])
	assert_eq(Play.tokens(e, 0), 4, "1 more was lethal, so 4 of the 5 were excess (CR 120.10)")


func test_when_excess_damage_is_dealt() -> void:
	var e := _game()
	_bf(e, 0, "Fall of Cair Andros")
	var bears := _bf(e, 1, "Grizzly Bears")
	var giant := _bf(e, 1, "Hill Giant")
	_cast(e, 0, "Lightning Bolt", [giant.object_id])
	assert_eq(Play.tokens(e, 0), 0, "3 damage to a 3/3: no excess")
	_cast(e, 0, "Lightning Bolt", [bears.object_id])
	assert_eq(Play.tokens(e, 0), 1, "an Army")
	for oid in (e.state.zones.get_zone(BF) as Zone).object_ids:
		var o: GameObject = e.state.objects[oid]
		if o.is_token:
			assert_eq(int(o.counters.get("+1/+1", 0)), 1, "with one counter for 1 excess damage")


func test_fight_excess_as_mana() -> void:
	var e := _game()
	var maw := _bf(e, 0, "Colossal Dreadmaw")
	var bears := _bf(e, 1, "Grizzly Bears")
	_cast(e, 0, "The Last Agni Kai", [maw.object_id, bears.object_id])
	assert_eq(e.mana.pool(0).total(), 4, "{R} for each of the 4 excess damage")


# --- Dealt damage this way ----------------------------------------------------------------------------------------------

func test_each_of_them_must_attack() -> void:
	var e := _game()
	var wurm := _bf(e, 1, "Craw Wurm")
	var mine := _bf(e, 0, "Craw Wurm")
	_cast(e, 0, "Aggravate", [_p(1)])
	assert_eq(wurm.damage_marked, 1, "1 damage")
	assert_true(e.has_keyword(wurm, "Must attack"), "and it attacks if able")
	assert_false(e.has_keyword(mine, "Must attack"), "yours wasn't dealt damage")


func test_only_if_a_nonred_permanent() -> void:
	var e := _game()
	var giant := _bf(e, 1, "Hill Giant")
	var bears := _bf(e, 1, "Grizzly Bears")
	var lands := (e.state.zones.get_zone(BF) as Zone).object_ids.size()
	_cast(e, 0, "Redcap Melee", [giant.object_id])
	assert_eq((e.state.zones.get_zone(BF) as Zone).object_ids.size(), lands - 1, "a red creature: only it is gone")
	_cast(e, 0, "Redcap Melee", [bears.object_id])
	assert_eq((e.state.zones.get_zone(BF) as Zone).object_ids.size(), lands - 3, "a green one costs you a land too")


func test_when_it_dies_later_this_turn() -> void:
	var e := _game()
	var wurm := _bf(e, 1, "Craw Wurm")
	_cast(e, 0, "Skeletonize", [wurm.object_id])
	assert_eq(Play.tokens(e, 0), 0, "3 damage to a 6/4: not dead yet")
	_cast(e, 0, "Shock", [wurm.object_id])
	assert_eq(Play.tokens(e, 0), 1, "it died this turn: a Skeleton for you")
	assert_eq(Play.tokens(e, 1), 0, "not for its controller")


func test_cant_be_regenerated() -> void:
	var e := _game()
	var drudge := _bf(e, 1, "Drudge Skeletons")
	drudge.regen_shields = 1
	_cast(e, 0, "Incinerate", [drudge.object_id])
	assert_false(_there(e, drudge), "the shield doesn't help")


# --- Energy -------------------------------------------------------------------------------------------------------------

func test_pay_any_amount_of_energy() -> void:
	var e := _game()
	var giant := _bf(e, 1, "Hill Giant")
	e.interactive_seats = [0]
	_cast(e, 0, "Harnessed Lightning", [giant.object_id], {}, func(d: PlayerDecision) -> Variant: return 2 if d.candidates.has(2) else false)
	assert_eq(giant.damage_marked, 2, "as much damage as was paid")
	assert_eq(e.state.players[0].energy, 1, "3 gained, 2 paid")


func test_wrath_of_the_skies() -> void:
	var e := _game()
	var bears := _bf(e, 1, "Grizzly Bears")
	var giant := _bf(e, 1, "Hill Giant")
	_cast(e, 0, "Wrath of the Skies", [], {"x": 2})
	assert_eq(e.state.players[0].energy, 0, "both paid")
	assert_false(_there(e, bears), "mana value 2")
	assert_true(_there(e, giant), "mana value 4")


func test_twice_that_much_energy() -> void:
	var e := _game()
	var refinery := _bf(e, 0, "Aether Refinery")
	var done := Play.activate(e, 0, refinery, Play.ability(refinery), [])
	assert_true(done.ok, done.error)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1, "an Aetherborn")
	for oid in (e.state.zones.get_zone(BF) as Zone).object_ids:
		var o: GameObject = e.state.objects[oid]
		if o.is_token:
			assert_eq(e.power_of(o), 2, "2 energy instead of 1, all of it paid")


func test_energy_paid_this_turn() -> void:
	var e := _game()
	var gen := _bf(e, 0, "Izzet Generatorium")
	e.get_energy(0, 4)
	assert_eq(e.state.players[0].energy, 5, "that many plus one")
	assert_false(Play.activate(e, 0, gen, Play.ability(gen), []).ok, "nothing paid yet")
	e.state.players[0].spend_energy(4)
	var hand := Play.hand(e, 0)
	var done := Play.activate(e, 0, gen, Play.ability(gen), [])
	assert_true(done.ok, done.error)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), hand + 1, "a card")


func test_that_many_energy() -> void:
	var e := _game()
	var voyager := _bf(e, 0, "Empyreal Voyager")
	assert_eq(Play.combat(e, [voyager]), "", "it attacks")
	assert_eq(e.state.players[0].energy, 2, "2 combat damage")


# --- A counter of your choice ---------------------------------------------------------------------------------------------

func test_enters_with_your_choice_of_counter() -> void:
	var e := _game()
	e.interactive_seats = [0]
	_cast(e, 0, "Flycatcher Giraffid", [], {}, func(d: PlayerDecision) -> Variant:
		return d.candidates[1] if d.candidates.size() > 1 else (d.candidates[0] if not d.candidates.is_empty() else false))
	var g := Play.on_battlefield(e, 0, "Flycatcher Giraffid")
	assert_eq(int(g.counters.get("vigilance", 0)), 1, "the second kind was picked")
	assert_true(e.has_keyword(g, "Vigilance"), "and it works (CR 122.1b)")
	assert_eq(int(g.counters.get("reach", 0)), 0, "only one of them")


# --- Until it's cast from exile -------------------------------------------------------------------------------------------

func test_land_keeps_the_ability_until_the_card_is_cast() -> void:
	var e := _game()
	var forest := _bf(e, 0, "Forest")
	var elf := Play.put(e, db, 0, HAND, "Rakish Revelers")
	var ab := Play.ability(elf)
	var done := Play.activate(e, 0, elf, ab, [forest.object_id])
	assert_true(done.ok, done.error)
	Play.resolve(e)
	assert_eq(Play.count_in(e, EXILE, 0, "Rakish Revelers"), 1, "exiled from the hand")
	var has := func() -> bool: return (e.layers.snapshot(e.state, forest).get("abilities", []) as Array).any(func(a: Variant) -> bool: return str((a as Ability).text).contains("{W}"))
	assert_true(bool(has.call()) or e.state.effects.any(func(x: ContinuousEffect) -> bool: return x.object_ids.has(forest.object_id)), "the land has the new ability")
	Play.to_step(e, EngineEnums.Step.CLEANUP)
	assert_true(e.state.effects.any(func(x: ContinuousEffect) -> bool: return x.object_ids.has(forest.object_id)), "past the end of the turn")
	var card: GameObject = null
	for oid in (e.state.zones.get_zone(EXILE, 0) as Zone).object_ids:
		card = e.state.objects[oid]
	while e.state.active_player_id != 0 or e.state.step != EngineEnums.Step.PRECOMBAT_MAIN:
		Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	var cast := Play.cast(e, 0, card)
	assert_true(cast.ok, "cast from exile: %s" % cast.error)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Rakish Revelers") != null, "it's on the battlefield")
	assert_false(e.state.effects.any(func(x: ContinuousEffect) -> bool: return x.object_ids.has(forest.object_id)), "and the land is itself again")


# --- Licids, exert, random cards, abilities in quotation marks --------------------------------------------------------------

## An effect the reader makes but nothing carries out would do nothing in a game (it happened to "becomes an Aura").
func test_every_kind_of_effect_is_done_somewhere() -> void:
	var done := {}
	var code := FileAccess.get_file_as_string("res://engine/abilities/ability_executor.gd")
	assert_true(code != "", "the executor's source")
	var word := RegEx.create_from_string("\"([A-Z][A-Z_0-9]+)\"")
	for arm in RegEx.create_from_string("(?m)^\\t{1,3}((?:\"[A-Z_0-9]+\"(?:,\\s*)?)+):\\s*$").search_all(code):
		for w in word.search_all(arm.get_string(1)):
			done[w.get_string(1)] = true
	for ln in RegEx.create_from_string("(?m)^.*\\bkind\\b.*(?:==| in ).*$").search_all(code):
		for w in word.search_all(ln.get_string()):
			done[w.get_string(1)] = true
	var files := Array(DirAccess.get_files_at("res://engine/abilities")).map(func(f: String) -> String: return "res://engine/abilities/" + f)
	files.append("res://engine/keywords/player_wards.gd")
	for f in files:
		if str(f).ends_with(".gd"):
			for list in RegEx.create_from_string("(?s)const \\w*KINDS\\w* :?= \\[(.*?)\\]").search_all(FileAccess.get_file_as_string(str(f))):
				if str(f).get_file() != "attach_effects.gd":
					for w in word.search_all(list.get_string(1)):
						done[w.get_string(1)] = true
	var missing := IrLoader.EFFECT_PARAM_KEYS.keys().filter(func(k: Variant) -> bool: return not done.has(str(k)))
	assert_true(missing.is_empty(), "nothing does these effects: %s" % [missing])


func test_licid_can_go_back() -> void:
	var e := _game()
	var licid := _bf(e, 0, "Gliding Licid")
	var bears := _bf(e, 0, "Grizzly Bears")
	var done := Play.activate(e, 0, licid, Play.ability(licid), [bears.object_id])
	assert_true(done.ok, done.error)
	Play.resolve(e)
	assert_true(e.has_keyword(bears, "Flying"), "it's an Aura on the Bears")
	assert_false(e.is_creature_now(licid), "and no creature")


func test_exert_as_he_attacks() -> void:
	var e := _game()
	var dragon := _bf(e, 0, "Themberchaud")
	var err := Play.combat(e, [dragon], {}, EngineEnums.Step.DECLARE_BLOCKERS)
	assert_eq(err, "", "it attacks")
	assert_true(e.has_keyword(dragon, "Flying"), "exerted, so he flies")


func test_random_card_from_hand() -> void:
	var e := _game()
	var fury := _bf(e, 0, "Planeswalker's Fury")
	for oid in (e.state.zones.get_zone(HAND, 1) as Zone).object_ids.duplicate():
		e.state.zones.move(oid, GY, 1)
	Play.put(e, db, 1, HAND, "Craw Wurm")
	var life := _life(e, 1)
	var done := Play.activate(e, 0, fury, Play.ability(fury), [_p(1)])
	assert_true(done.ok, done.error)
	Play.resolve(e)
	assert_eq(_life(e, 1), life - 6, "its mana value")
	assert_eq(Play.hand(e, 1), 1, "it's only revealed")



func test_group_gains_a_quoted_ability() -> void:
	var e := _game()
	var bears := _bf(e, 0, "Grizzly Bears")
	var giant := _bf(e, 1, "Hill Giant")
	_cast(e, 0, "Showstopper")
	var late := _bf(e, 0, "Memnite")
	_cast(e, 0, "Shock", [late.object_id])
	assert_true(_there(e, giant), "a creature that came later doesn't have it (CR 611.2c)")
	_cast(e, 0, "Murder", [bears.object_id])
	assert_eq(giant.damage_marked, 2, "the Bears did")
