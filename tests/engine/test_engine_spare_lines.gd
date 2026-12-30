@tool
extends McpTestSuite
## The one-off lines of ZoneWords' prices, SpareWords and ExtraWords, played on the cards that have them.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Omniscience", "Fist of Suns", "As Foretold", "Conspiracy Unraveler", "Yuriko, the Tiger's Shadow", "Teferi, Time Raveler",
	"Leonin Shikari", "Hooded Hydra", "Earnest Fellowship", "Abyssal Persecutor", "Giant Ox", "Tundra Kavu", "Fell the Mighty", "Mathemagics",
	"Venser's Diffusion", "Containment Priest", "Rally the Monastery", "River of Tears", "Skinshifter", "Crashing Tide", "Aetheric Amplifier",
	"Progenitor Exarch", "Axebane Ferox", "Fear of Sleep Paralysis", "Waterbender's Restoration", "Guardian of New Benalia", "Savage Beating",
	"Thermal Flux", "Wormfang Drake"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Swamp", "Shock", "Lightning Bolt", "Serra Angel",
	"Bonesplitter", "Ornithopter", "Colossal Dreadmaw", "Isamaru, Hound of Konda", "Smuggler's Copter", "Divination", "Merfolk of the Pearl Trident",
	"Reanimate", "Terror", "Raise the Alarm", "Rift Bolt"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const COMMAND := EngineEnums.ZoneId.COMMAND
const FACE := TargetingManager.PLAYER_ID_BASE + 1

var db


func suite_name() -> String:
	return "engine_spare_lines"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


func _untapped(e: RulesEngine, pid: int) -> int:
	return Array(e.state.zones.get_zone(BF).object_ids).filter(func(i: int) -> bool:
		var o: GameObject = e.state.objects.get(i)
		return o.controller_id == pid and (o.definition as CardDefinition).is_land() and not o.tapped).size()


## Cast, with everything paid? (submit can say yes and still wait for mana)
func _casts(e: RulesEngine, pid: int, obj: GameObject, targets: Array = [], extra: Dictionary = {}) -> bool:
	var r := Play.cast(e, pid, obj, targets, extra)
	return r.ok and not (e.state.stack as MagicStack).is_empty()


## The ways the menu offers to cast this card with a price lent by another permanent.
func _priced(e: RulesEngine, obj: GameObject) -> Array:
	return e.kw.cast_options(0, obj).map(func(o: Dictionary) -> Dictionary: return o.extra).filter(func(x: Dictionary) -> bool: return str(x.get("mode", "")) == "own_cast")


func _special(e: RulesEngine, obj: GameObject, special: String, more: Dictionary = {}) -> SubmitResult:
	for act in e.kw.special_actions(0):
		var ga := act as GameAction
		if ga.object_id == obj.object_id and str(ga.extra.get("special", "")) == special:
			ga.extra.merge(more, true)
			return e.submit(ga)
	var bad := SubmitResult.new()
	bad.ok = false
	bad.error = "no such special action"
	return bad


# --- Prices lent by another permanent (CR 118.9) -----------------------------------------------------------------------------------------

func test_omniscience_casts_from_hand_for_free() -> void:
	var e := Play.new_game(db)
	var angel := Play.put(e, db, 0, HAND, "Serra Angel")
	assert_true(_priced(e, angel).is_empty(), "nothing lends a price yet")
	Play.put(e, db, 0, BF, "Omniscience")
	var ways := _priced(e, angel)
	assert_eq(ways.size(), 1)
	var r := Play.cast(e, 0, angel, [], ways[0] as Dictionary)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Serra Angel"), 1)


func test_omniscience_is_not_for_the_graveyard_or_the_rival() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, BF, "Omniscience")
	assert_true(_priced(e, Play.put(e, db, 0, HAND, "Serra Angel")).is_empty(), "the rival's Omniscience")


func test_fist_of_suns_asks_all_five_colors() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Fist of Suns")
	var omni := Play.put(e, db, 0, HAND, "Omniscience")
	Play.lands(e, db, 0, "Island", 5)
	var ways := _priced(e, omni)
	assert_eq(ways.size(), 1)
	assert_false(e.can_afford(0, ManaCost.parse("{W}{U}{B}{R}{G}")), "blue mana only")
	for land in ["Plains", "Swamp", "Mountain", "Forest"]:
		Play.lands(e, db, 0, land, 1)
	assert_true(_casts(e, 0, omni, [], ways[0] as Dictionary), "{W}{U}{B}{R}{G}")
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Omniscience"), 1)
	assert_eq(_untapped(e, 0), 4, "five lands tapped")


func test_as_foretold_counts_its_counters_and_works_once() -> void:
	var e := Play.new_game(db)
	var foretold := Play.put(e, db, 0, BF, "As Foretold")
	foretold.counters["time"] = 2
	var bears := Play.put(e, db, 0, HAND, "Grizzly Bears")
	var giant := Play.put(e, db, 0, HAND, "Hill Giant")
	assert_true(_priced(e, giant).is_empty(), "mana value 4 with two counters")
	assert_true(_casts(e, 0, bears, [], _priced(e, bears)[0] as Dictionary))
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Grizzly Bears"), 1)
	assert_true(_priced(e, Play.put(e, db, 0, HAND, "Shock")).is_empty(), "once each turn")


func test_conspiracy_unraveler_takes_evidence() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Conspiracy Unraveler")
	var angel := Play.put(e, db, 0, HAND, "Serra Angel")
	Play.put(e, db, 0, GRAVEYARD, "Colossal Dreadmaw")
	assert_true(_priced(e, angel).is_empty() or not Play.cast(e, 0, angel, [], _priced(e, angel)[0] as Dictionary).ok, "six isn't ten")
	Play.put(e, db, 0, GRAVEYARD, "Colossal Dreadmaw")
	var r := Play.cast(e, 0, angel, [], _priced(e, angel)[0] as Dictionary)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Serra Angel"), 1)
	assert_eq(Play.count_in(e, EXILE, 0, "Colossal Dreadmaw"), 2, "the evidence")


# --- Commander ninjutsu (CR 702.49d) ----------------------------------------------------------------------------------------------------

func test_commander_ninjutsu_from_the_command_zone() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 1)
	Play.lands(e, db, 0, "Swamp", 1)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	bears.summoned_this_turn = false
	var yuriko := Play.put(e, db, 0, COMMAND, "Yuriko, the Tiger's Shadow")
	yuriko.is_commander = true
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	var r := _special(e, yuriko, "ninjutsu", {"attacker_id": bears.object_id})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	var ninja := Play.on_battlefield(e, 0, "Yuriko, the Tiger's Shadow")
	assert_true(ninja != null and ninja.tapped and e.state.combat.attacker_ids.has(ninja.object_id), "tapped and attacking")
	assert_eq(Play.count_in(e, HAND, 0, "Grizzly Bears"), 1)


# --- When things may be done ------------------------------------------------------------------------------------------------------------

func test_teferi_keeps_the_rival_to_sorcery_times() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 1, "Mountain", 1)
	var bolt := Play.put(e, db, 1, HAND, "Lightning Bolt")
	Play.put(e, db, 0, BF, "Teferi, Time Raveler")
	assert_false(_casts(e, 1, bolt, [TargetingManager.PLAYER_ID_BASE]), "not their own main phase")


func test_leonin_shikari_equips_during_combat() -> void:
	for shikari in [false, true]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Mountain", 1)
		var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
		bears.summoned_this_turn = false
		var axe := Play.put(e, db, 0, BF, "Bonesplitter")
		if shikari:
			Play.put(e, db, 0, BF, "Leonin Shikari")
		assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
		var r := Play.activate(e, 0, axe, Play.ability(axe), [bears.object_id])
		assert_eq(r.ok, shikari, r.error)


func test_crashing_tide_has_flash_with_a_merfolk() -> void:
	for merfolk in [false, true]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Island", 3)
		if merfolk:
			Play.put(e, db, 0, BF, "Merfolk of the Pearl Trident")
		var giant := Play.put(e, db, 1, BF, "Hill Giant")
		Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
		var tide := Play.put(e, db, 0, HAND, "Crashing Tide")
		assert_eq(_casts(e, 0, tide, [giant.object_id]), merfolk)


# --- What a permanent is or does --------------------------------------------------------------------------------------------------------

func test_hooded_hydra_turned_up_gets_five_counters() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 8)
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Hooded Hydra"), [], {"mode": "morph"}))
	Play.resolve(e)
	var down: GameObject = null
	for oid in e.state.zones.get_zone(BF).object_ids:
		if (e.state.objects[oid] as GameObject).face_down:
			down = e.state.objects[oid]
	assert_true(down != null, "a face-down 2/2")
	assert_true(_special(e, down, "turn_up").ok)
	assert_eq(int(down.counters.get("+1/+1", 0)), 5)
	assert_eq(e.power_of(down), 5)


func test_earnest_fellowship_protects_from_its_own_colors() -> void:
	for row in [["Hill Giant", false], ["Grizzly Bears", true]]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Mountain", 1)
		Play.put(e, db, 0, BF, "Earnest Fellowship")
		var body := Play.put(e, db, 1, BF, row[0])
		assert_eq(_casts(e, 0, Play.put(e, db, 0, HAND, "Shock"), [body.object_id]), row[1], "a red spell on " + str(row[0]))


func test_abyssal_persecutor_keeps_the_rival_in_the_game() -> void:
	var e := Play.new_game(db)
	var demon := Play.put(e, db, 0, BF, "Abyssal Persecutor")
	e.state.players[1].life = -3
	e.sba.check(e)
	assert_false(e.state.players[1].lost, "can't lose while the Demon is here")
	e.state.zones.move(demon.object_id, GRAVEYARD, 0)
	e.sba.check(e)
	assert_true(e.state.players[1].lost)


func test_giant_ox_crews_with_its_toughness() -> void:
	var e := Play.new_game(db)
	var copter := Play.put(e, db, 0, BF, "Smuggler's Copter")
	assert_false(_special(e, copter, "crew").ok, "nobody to crew it")
	Play.put(e, db, 0, BF, "Giant Ox")
	assert_true(_special(e, copter, "crew").ok, "toughness 6")
	assert_true(e.is_creature_now(copter))


func test_tundra_kavu_makes_a_plains_or_an_island() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	var kavu := Play.put(e, db, 0, BF, "Tundra Kavu")
	kavu.summoned_this_turn = false
	Play.lands(e, db, 0, "Mountain", 1)
	var land := Play.on_battlefield(e, 0, "Mountain")
	assert_true(Play.activate(e, 0, kavu, Play.ability(kavu), [land.object_id]).ok)
	Play.resolve(e, func(d: Variant) -> Variant: return d.candidates.back() if not d.candidates.is_empty() else false)
	var line := str(e.layers.line_now(e.state, land))
	assert_true(line.contains("Island") and not line.contains("Mountain"), line)


func test_fell_the_mighty_leaves_the_measure() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 5)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Fell the Mighty"), [bears.object_id]))
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Grizzly Bears"), 1, "not greater than its own power")
	assert_eq(Play.count_in(e, GRAVEYARD, 1, "Hill Giant") + Play.count_in(e, GRAVEYARD, 1, "Colossal Dreadmaw"), 2)


func test_mathemagics_draws_two_to_the_x() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 6)
	var card := Play.put(e, db, 0, HAND, "Mathemagics")
	var before := Play.hand(e, 0)
	assert_true(_casts(e, 0, card, [TargetingManager.PLAYER_ID_BASE], {"x": 2}))
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), before - 1 + 4)


func test_containment_priest_exiles_what_was_not_cast() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 1)
	Play.lands(e, db, 0, "Forest", 2)
	Play.lands(e, db, 0, "Plains", 2)
	Play.put(e, db, 0, BF, "Containment Priest")
	var angel := Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Reanimate"), [angel.object_id]))
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Serra Angel"), 0)
	assert_eq(Play.count_in(e, EXILE, 0, "Serra Angel"), 1)
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Grizzly Bears")))
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Grizzly Bears"), 1, "it was cast")
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Raise the Alarm")))
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 2, "tokens aren't stopped")


func test_rally_the_monastery_costs_less_after_a_spell() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	Play.lands(e, db, 0, "Plains", 2)
	var rally := Play.put(e, db, 0, HAND, "Rally the Monastery")
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Shock"), [FACE]))
	Play.resolve(e)
	assert_true(_casts(e, 0, rally, [], {"modes": [0]}), "{1}{W} now")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 2)


func test_rally_the_monastery_costs_four_first() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 3)
	assert_false(_casts(e, 0, Play.put(e, db, 0, HAND, "Rally the Monastery"), [], {"modes": [0]}), "three lands for {3}{W}")


func test_river_of_tears_changes_after_a_land() -> void:
	var e := Play.new_game(db)
	var river := Play.put(e, db, 0, BF, "River of Tears")
	assert_eq(_colors(e, river), ["U"])
	var land := Play.put(e, db, 0, HAND, "Forest")
	var a := GameAction.new()
	a.kind = GameAction.Kind.PLAY_LAND
	a.player_id = 0
	a.object_id = land.object_id
	assert_true(e.submit(a).ok)
	assert_eq(_colors(e, river), ["B"])


func _colors(e: RulesEngine, land: GameObject) -> Array:
	var out: Array = []
	var a := GameAction.new()
	a.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	a.player_id = 0
	a.object_id = land.object_id
	a.ability_id = Play.ability(land, &"MANA").ability_id
	assert_true(e.submit(a).ok)
	var pool: ManaPool = e.state.players[0].mana
	for c in ["w", "u", "b", "r", "g"]:
		if pool.usable(c) > 0:
			out.append(c.to_upper())
	pool.empty()
	e.untap(land)
	return out


func test_skinshifter_takes_one_shape_each_turn() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 2)
	var shifter := Play.put(e, db, 0, BF, "Skinshifter")
	assert_true(Play.activate(e, 0, shifter, Play.ability(shifter), [], {"modes": [0]}).ok)
	Play.resolve(e)
	assert_eq([e.power_of(shifter), e.toughness_of(shifter)], [4, 4])
	assert_true(e.has_keyword(shifter, "Trample"))
	assert_false(Play.activate(e, 0, shifter, Play.ability(shifter), [], {"modes": [1]}).ok, "only once each turn")


func test_aetheric_amplifier_doubles_your_own_counters() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 4)
	var amp := Play.put(e, db, 0, BF, "Aetheric Amplifier")
	e.state.players[0].energy = 3
	e.interactive_seats = [0]
	assert_true(Play.activate(e, 0, amp, Play.ability(amp), []).ok)
	Play.resolve(e, func(d: Variant) -> Variant: return 1 if d.candidates.size() > 1 else null)
	assert_eq(e.state.players[0].energy, 6)


func test_progenitor_exarch_incubates_x_times() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 5)
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Progenitor Exarch"), [], {"x": 2}))
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 2)
	for oid in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects[oid]
		if o.is_token:
			assert_eq(int(o.counters.get("+1/+1", 0)), 3)


func test_axebane_ferox_ward_wants_evidence() -> void:
	for has_evidence in [false, true]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Swamp", 2)
		var ferox := Play.put(e, db, 1, BF, "Axebane Ferox")
		if has_evidence:
			Play.put(e, db, 0, GRAVEYARD, "Colossal Dreadmaw")
		assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Terror"), [ferox.object_id]))
		Play.resolve(e)
		assert_eq(Play.count_in(e, BF, 1, "Axebane Ferox"), 0 if has_evidence else 1)
		assert_eq(Play.count_in(e, EXILE, 0, "Colossal Dreadmaw"), 1 if has_evidence else 0, "the evidence")


func test_wormfang_drake_gives_back_what_it_took() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 3)
	Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Wormfang Drake")))
	Play.resolve(e)
	var drake := Play.on_battlefield(e, 0, "Wormfang Drake")
	assert_eq([drake != null, Play.count_in(e, EXILE, 0, "Grizzly Bears")], [true, 1])
	e.state.zones.move(drake.object_id, GRAVEYARD, 0)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Grizzly Bears"), 1)


func test_stun_counters_stay_with_fear_of_sleep_paralysis() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Fear of Sleep Paralysis")
	Play.resolve(e)
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	giant.tapped = true
	giant.counters["stun"] = 1
	Play.to_step(e, EngineEnums.Step.END)
	while e.state.active_player_id == 0:
		Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(giant.tapped, "still tapped")
	assert_eq(int(giant.counters.get("stun", 0)), 1, "the counter can't be removed")


func test_waterbenders_restoration_pays_x_with_bodies() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 2)
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Hill Giant")
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Waterbender's Restoration"), [a.object_id, b.object_id], {"x": 2})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(Play.count_in(e, EXILE, 0, "Grizzly Bears") + Play.count_in(e, EXILE, 0, "Hill Giant"), 2)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Grizzly Bears") + Play.count_in(e, BF, 0, "Hill Giant"), 2)


func test_guardian_of_new_benalia_scries_as_it_enlists() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	var guardian := Play.put(e, db, 0, BF, "Guardian of New Benalia")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	for o in [guardian, bears]:
		(o as GameObject).summoned_this_turn = false
	var asked: Array = []
	Play.combat(e, [guardian], {}, EngineEnums.Step.DECLARE_BLOCKERS, func(d: Variant) -> Variant:
		asked.append(str(d.prompt).to_lower())
		return d.candidates[0] if not d.candidates.is_empty() else false)
	assert_true(bears.tapped, "enlisted")
	assert_true(asked.any(func(p: String) -> bool: return p.contains("scry")), str(asked))


func test_savage_beating_adds_a_combat() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 5)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	bears.summoned_this_turn = false
	var beating := Play.put(e, db, 0, HAND, "Savage Beating")
	assert_false(_casts(e, 0, beating, [], {"modes": [1]}), "not during combat")
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_true(_casts(e, 0, beating, [], {"modes": [1]}))
	Play.resolve(e)
	assert_false(bears.tapped, "untapped")
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	assert_eq(e.state.active_player_id, 0, "another combat this turn")


func test_thermal_flux_draws_on_the_next_upkeep() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 1)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var flux := Play.put(e, db, 0, HAND, "Thermal Flux")
	var before := Play.hand(e, 0)
	assert_true(_casts(e, 0, flux, [bears.object_id], {"modes": [0]}))
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), before - 1)
	assert_true(str(e.layers.line_now(e.state, bears)).contains("Snow"))
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), before, "drew at the next upkeep")
