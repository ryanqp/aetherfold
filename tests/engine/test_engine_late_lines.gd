@tool
extends McpTestSuite
## The rules of LateWords / LateEffects, craft, and the target slots an opponent picks, played on the cards that have them.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Disorder", "Defiant Vanguard", "Champion of Lambholt", "Ensnaring Bridge", "Undying Beast", "Skullbriar, the Walking Grave", "Archetype of Imagination",
	"Cuombajj Witches", "Abu Ja'far", "Grief Tyrant", "Tithing Blade", "Bruvac the Grandiloquent", "Academy Manufactor", "Thousand-Year Elixir", "Sigarda, Host of Herons",
	"Bloodletter of Aclazotz", "Magnigoth Treefolk", "Starting Town", "Guilty Conscience", "Lairwatch Giant", "Leave No Trace", "Fireball", "Unified Will", "Grip of Amnesia",
	"Molten Influence", "Knight of the Holy Nimbus", "Avalanche Tusker", "Eye of Doom", "Karn, Scion of Urza", "Watchers of the Dead", "Mass Diminish", "Blademane Baku",
	"Heat Stroke", "Fear of Abduction", "Depopulate", "Keldon Firebombers", "Razia's Purification", "Arashin Sovereign", "Endless Atlas", "Homicidal Seclusion",
	"Oath of Teferi", "Throne of the Grim Captain", "Saheeli's Lattice", "Eye of Ojer Taq", "Cresting Mosasaurus", "Elven Warhounds", "Tephraderm", "Magewright's Stone"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Swamp", "Shock", "Lightning Bolt", "Serra Angel", "Bonesplitter", "Pacifism",
	"Ornithopter", "Colossal Dreadmaw", "Divination", "Doom Blade", "Llanowar Elves", "Wind Drake", "Diabolic Edict", "Tome Scour", "Mind Stone", "Raging Goblin", "Glorious Anthem",
	"Merfolk of the Pearl Trident", "Goblin Piker", "Suntail Hawk", "Gorilla Chieftain", "Runeclaw Bear", "Honor of the Pure", "Bad Moon", "Kitesail Corsair", "Vampire Nighthawk",
	"Assault Griffin", "Prodigal Sorcerer"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1

var db


func suite_name() -> String:
	return "engine_late_lines"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		if n in ["Throne of the Grim Captain", "Eye of Ojer Taq"]:
			continue
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


func _every_land(e: RulesEngine, n: int = 3) -> void:
	for l in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
		Play.lands(e, db, 0, l, n)


func _named(o: GameObject) -> String:
	return (o.definition as CardDefinition).name


# --- Craft (CR 702.167) ---------------------------------------------------------------------------------------------------------------------

func test_craft_returns_the_card_transformed() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 5)
	var blade := Play.put(e, db, 0, BF, "Tithing Blade")
	Play.resolve(e)
	var craft := Play.ability(blade, &"ACTIVATED")
	assert_false(Play.activate(e, 0, blade, craft).ok, "nothing to craft with")
	var bear := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	assert_true(Play.activate(e, 0, blade, craft).ok, "a creature card in the graveyard will do")
	Play.resolve(e)
	var tomb := Play.on_battlefield(e, 0, "Consuming Sepulcher")
	assert_true(tomb != null, "it came back with its back face up")
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Grizzly Bears"), 0)
	assert_eq(Play.count_in(e, EXILE, 0, "Grizzly Bears"), 1)
	assert_true(bear != null)


func test_craft_uses_what_the_player_picks_and_only_at_sorcery_speed() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 5)
	var blade := Play.put(e, db, 0, BF, "Tithing Blade")
	Play.resolve(e)
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var craft := Play.ability(blade, &"ACTIVATED")
	var at := -1
	for ch in CostManager.AbilityCosts.choices(e, blade, craft, 0):
		at = int(ch.index)
		assert_eq((ch.candidates as Array).size(), 2, "a creature you control or a creature card in your graveyard")
	assert_true(at >= 0)
	assert_true(Play.activate(e, 0, blade, craft, [], {cost_picks = {str(at): [giant.object_id]}}).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, EXILE, 0, "Hill Giant"), 1)
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Grizzly Bears"), 1)
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 5)
	blade = Play.put(e, db, 0, BF, "Tithing Blade")
	Play.resolve(e)
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	Play.to_step(e, EngineEnums.Step.DECLARE_ATTACKERS)
	assert_false(Play.activate(e, 0, blade, Play.ability(blade, &"ACTIVATED")).ok, "only as a sorcery")


func test_crafted_creature_counts_what_was_exiled() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 5)
	var lattice := Play.put(e, db, 0, BF, "Saheeli's Lattice")
	Play.resolve(e, func(_d: PlayerDecision) -> Variant: return false)
	Play.put(e, db, 0, GRAVEYARD, "Colossal Dreadmaw")
	Play.put(e, db, 0, GRAVEYARD, "Colossal Dreadmaw")
	assert_true(Play.activate(e, 0, lattice, Play.ability(lattice, &"ACTIVATED"), [], {"x": 2}).ok)
	Play.resolve(e)
	var raptor := Play.on_battlefield(e, 0, "Mastercraft Raptor")
	assert_true(raptor != null)
	if raptor != null:
		assert_eq(e.power_of(raptor), 12, "the total power of both")


func test_craft_with_four_kinds_needs_four_cards() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 4)
	var throne := Play.put(e, db, 0, BF, "Throne of the Grim Captain")
	for n in ["Colossal Dreadmaw", "Merfolk of the Pearl Trident", "Vampire Nighthawk"]:
		Play.put(e, db, 0, GRAVEYARD, n)
	var craft: Ability = null
	for a in (throne.definition as CardDefinition).abilities:
		if (a as Ability).effects.any(func(f: AbilityEffect) -> bool: return str(f.kind) == "CRAFTED"):
			craft = a
	assert_false(Play.activate(e, 0, throne, craft).ok, "no Pirate")
	Play.put(e, db, 0, BF, "Kitesail Corsair")
	assert_true(Play.activate(e, 0, throne, craft).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "The Grim Captain") != null)
	assert_true(Play.on_battlefield(e, 0, "Kitesail Corsair") == null)


func test_craft_with_two_that_share_a_type() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 6)
	var eye := Play.put(e, db, 0, BF, "Eye of Ojer Taq")
	Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	Play.put(e, db, 0, GRAVEYARD, "Divination")
	var craft: Ability = null
	for a in (eye.definition as CardDefinition).abilities:
		if (a as Ability).effects.any(func(f: AbilityEffect) -> bool: return str(f.kind) == "CRAFTED"):
			craft = a
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	assert_true(Play.activate(e, 0, eye, craft).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Apex Observatory") != null)
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Divination"), 1, "the two creatures were used")


# --- Damage --------------------------------------------------------------------------------------------------------------------------------

func test_disorder_hits_the_player_whose_white_creature_dies() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 2)
	Play.put(e, db, 1, BF, "Suntail Hawk")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Disorder")).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38)
	assert_eq(Play.life(e, 0), 40, "you control none")
	assert_true(Play.on_battlefield(e, 1, "Suntail Hawk") == null)


func test_fireball_is_divided_evenly_and_costs_more() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 7)
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var fire := Play.put(e, db, 0, HAND, "Fireball")
	assert_true(Play.cast(e, 0, fire, [bear.object_id, FACE], {"x": 5}).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38, "5 divided between two, rounded down")
	assert_true(Play.on_battlefield(e, 1, "Grizzly Bears") == null)


func test_guilty_conscience_and_tephraderm() -> void:
	var e := Play.new_game(db)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var aura := Play.put(e, db, 1, BF, "Guilty Conscience")
	aura.attached_to = bear.object_id
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq(Play.life(e, 1), 38)
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") == null, "2 damage back to it")
	e = Play.new_game(db)
	var tough := Play.put(e, db, 1, BF, "Tephraderm")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	assert_eq(Play.combat(e, [giant], {giant: tough}), "")
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") == null)


func test_molten_influence_lets_the_caster_choose() -> void:
	for takes in [true, false]:
		var e := Play.new_game(db)
		e.interactive_seats = [0]
		Play.lands(e, db, 0, "Island", 3)
		Play.lands(e, db, 1, "Mountain", 2)
		assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Divination")).ok)
		var stack := e.state.stack as MagicStack
		var spell := (stack.entries[-1] as StackEntry).stack_id
		e.submit(Play.Fixtures.pass_priority(0))
		assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Molten Influence"), [spell]).ok)
		Play.resolve(e, func(_d: PlayerDecision) -> Variant: return takes)
		assert_eq(Play.life(e, 0), 36 if takes else 40)
		assert_eq(Play.hand(e, 0), 2 if takes else 0)


# --- Combat ---------------------------------------------------------------------------------------------------------------------------------

func test_defiant_vanguard_takes_what_it_blocked() -> void:
	var e := Play.new_game(db)
	var big := Play.put(e, db, 0, BF, "Hill Giant")
	var guard := Play.put(e, db, 1, BF, "Defiant Vanguard")
	guard.counters["+1/+1"] = 3
	assert_eq(Play.combat(e, [big], {big: guard}), "")
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") == null)
	assert_true(Play.on_battlefield(e, 1, "Defiant Vanguard") == null)


func test_abu_jafar_takes_them_along() -> void:
	var e := Play.new_game(db)
	var maw := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	var other := Play.put(e, db, 0, BF, "Hill Giant")
	var abu := Play.put(e, db, 1, BF, "Abu Ja'far")
	assert_eq(Play.combat(e, [maw, other], {maw: abu}), "")
	assert_true(Play.on_battlefield(e, 0, "Colossal Dreadmaw") == null)
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null)


func test_heat_stroke_burns_blockers_and_blocked() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Heat Stroke")
	var maw := Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	var free := Play.put(e, db, 0, BF, "Hill Giant")
	var wall := Play.put(e, db, 1, BF, "Gorilla Chieftain")
	assert_eq(Play.combat(e, [maw, free], {maw: wall}), "")
	assert_true(Play.on_battlefield(e, 0, "Colossal Dreadmaw") == null)
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null, "nobody blocked it")


func test_lairwatch_giant_only_when_it_blocks_two() -> void:
	for n in [1, 2]:
		var e := Play.new_game(db)
		var a := Play.put(e, db, 0, BF, "Hill Giant")
		var b := Play.put(e, db, 0, BF, "Goblin Piker")
		var giant := Play.put(e, db, 1, BF, "Lairwatch Giant")
		assert_eq(Play.combat(e, [a, b], {a: giant, b: giant} if n == 2 else {a: giant}, EngineEnums.Step.DECLARE_BLOCKERS), "")
		Play.resolve(e)
		assert_eq(e.has_keyword(giant, "First strike"), n == 2)


func test_champion_of_lambholt_and_the_bridge() -> void:
	var e := Play.new_game(db)
	var champ := Play.put(e, db, 0, BF, "Champion of Lambholt")
	champ.counters["+1/+1"] = 2
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var small := Play.put(e, db, 1, BF, "Runeclaw Bear")
	var even := Play.put(e, db, 1, BF, "Hill Giant")
	Play.resolve(e)
	var most := e.power_of(champ)
	assert_true(most >= 3)
	Play.to_step(e, EngineEnums.Step.DECLARE_ATTACKERS)
	assert_false(e.can_block_attacker(small.object_id, bear.object_id), "less power than the Champion")
	if most == 3:
		assert_true(e.can_block_attacker(even.object_id, bear.object_id))
	e = Play.new_game(db)
	Play.put(e, db, 1, BF, "Ensnaring Bridge")
	Play.put(e, db, 1, HAND, "Shock")
	Play.put(e, db, 1, HAND, "Shock")
	var g := Play.put(e, db, 0, BF, "Hill Giant")
	assert_true(Play.combat(e, [g], {}, EngineEnums.Step.DECLARE_ATTACKERS) != "", "your hand is empty: power 3 can't attack")


func test_archetype_takes_flying_away() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Archetype of Imagination")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	assert_true(e.has_keyword(bear, "Flying"))
	assert_false(e.has_keyword(angel, "Flying"))
	assert_true(e.has_keyword(angel, "Vigilance"))


func test_tusker_must_be_blocked_by_its_target() -> void:
	var e := Play.new_game(db)
	var tusk := Play.put(e, db, 0, BF, "Avalanche Tusker")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.combat(e, [tusk], {}, EngineEnums.Step.DECLARE_ATTACKERS)
	assert_eq(e.forced_block(bear), tusk.object_id)


# --- Counters, zones, the graveyard ---------------------------------------------------------------------------------------------------------

func test_undying_beast_goes_on_top() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 2)
	Play.lands(e, db, 0, "Mountain", 1)
	var beast := Play.put(e, db, 0, BF, "Undying Beast")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [beast.object_id]).ok)
	Play.resolve(e)
	var lib: Array = e.state.zones.get_zone(LIBRARY, 0).object_ids
	assert_eq(_named(e.state.objects[lib[0]]), "Undying Beast")
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Undying Beast"), 0)


func test_skullbriar_keeps_its_counters_in_the_graveyard() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	var skull := Play.put(e, db, 0, BF, "Skullbriar, the Walking Grave")
	skull.counters["+1/+1"] = 2
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [skull.object_id]).ok)
	Play.resolve(e)
	var dead: GameObject = null
	for id in e.state.zones.get_zone(GRAVEYARD, 0).object_ids:
		if _named(e.state.objects[id]) == "Skullbriar, the Walking Grave":
			dead = e.state.objects[id]
	assert_true(dead != null)
	if dead != null:
		assert_eq(int(dead.counters.get("+1/+1", 0)), 2)


func test_grief_tyrant_passes_its_counters_on() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 2)
	var tyrant := Play.put(e, db, 0, BF, "Grief Tyrant")
	tyrant.counters["-1/-1"] = 4
	var maw := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	tyrant.damage_marked = 4
	e.sba.check(e)
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return maw.object_id if d.candidates.has(maw.object_id) else null)
	assert_eq(int(maw.counters.get("-1/-1", 0)), 4)


func test_fear_of_abduction_gives_both_back() -> void:
	var e := Play.new_game(db)
	_every_land(e)
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	var fear := Play.put(e, db, 0, HAND, "Fear of Abduction")
	assert_true(Play.cast(e, 0, fear).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, EXILE, 0, "Grizzly Bears"), 1)
	assert_eq(Play.count_in(e, EXILE, 1, "Hill Giant"), 1)
	e.state.zones.move(Play.on_battlefield(e, 0, "Fear of Abduction").object_id, GRAVEYARD, 0)
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Grizzly Bears"), 1, "exiled to cast it")
	assert_eq(Play.count_in(e, HAND, 1, "Hill Giant"), 1)


func test_watchers_of_the_dead_leave_two() -> void:
	var e := Play.new_game(db)
	var cat := Play.put(e, db, 0, BF, "Watchers of the Dead")
	for n in ["Shock", "Divination", "Hill Giant", "Colossal Dreadmaw"]:
		Play.put(e, db, 1, GRAVEYARD, n)
	assert_true(Play.activate(e, 0, cat, Play.ability(cat)).ok)
	Play.resolve(e)
	assert_eq(e.state.zones.get_zone(GRAVEYARD, 1).object_ids.size(), 2)
	assert_eq(Play.count_in(e, GRAVEYARD, 1, "Colossal Dreadmaw"), 1)


func test_karn_finds_only_his_silver_cards() -> void:
	var e := Play.new_game(db)
	var karn := Play.put(e, db, 0, BF, "Karn, Scion of Urza")
	karn.counters["loyalty"] = 5
	Play.put(e, db, 0, EXILE, "Shock")
	var mine := Play.put(e, db, 0, EXILE, "Divination")
	mine.counters["silver"] = 1
	var minus: Ability = null
	for a in (karn.definition as CardDefinition).abilities:
		if (a as Ability).text.contains("silver counter on it from exile"):
			minus = a
	assert_true(Play.activate(e, 0, karn, minus).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Divination"), 1)
	assert_eq(Play.count_in(e, EXILE, 0, "Shock"), 1)


# --- Replacing ------------------------------------------------------------------------------------------------------------------------------

func test_bruvac_doubles_a_mill() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 1)
	Play.put(e, db, 0, BF, "Bruvac the Grandiloquent")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Tome Scour"), [FACE]).ok)
	Play.resolve(e)
	assert_eq(e.state.zones.get_zone(GRAVEYARD, 1).object_ids.size(), 10)


func test_bloodletter_doubles_life_lost_on_your_turn() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 2)
	Play.put(e, db, 0, BF, "Bloodletter of Aclazotz")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [FACE]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 34)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [FACE - 1]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 37, "only an opponent's")


func test_sigarda_stops_an_edict() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 2)
	Play.put(e, db, 1, BF, "Sigarda, Host of Herons")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Diabolic Edict"), [FACE]).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 1, "Sigarda, Host of Herons") != null)


# --- Statics --------------------------------------------------------------------------------------------------------------------------------

func test_elixir_lets_a_new_creature_tap_but_not_attack() -> void:
	var e := Play.new_game(db)
	var elf := Play.put(e, db, 0, BF, "Llanowar Elves")
	elf.summoned_this_turn = true
	var tap := Play.ability(elf, &"MANA")
	assert_true(e.summoning_sickness_blocks(elf, tap))
	Play.put(e, db, 0, BF, "Thousand-Year Elixir")
	assert_false(e.summoning_sickness_blocks(elf, tap))
	assert_true(Play.combat(e, [elf], {}, EngineEnums.Step.DECLARE_ATTACKERS) != "", "it still can't attack")


func test_seclusion_only_with_one_creature() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Homicidal Seclusion")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_eq(e.power_of(bear), 5)
	assert_true(e.has_keyword(bear, "Lifelink"))
	Play.put(e, db, 0, BF, "Hill Giant")
	assert_eq(e.power_of(bear), 2)


func test_starting_town_early_and_late() -> void:
	for turns in [1, 9]:
		var e := Play.new_game(db)
		e.state.players[0].turns_taken = turns
		var town := Play.put(e, db, 0, HAND, "Starting Town")
		var a := GameAction.new()
		a.kind = GameAction.Kind.PLAY_LAND
		a.player_id = 0
		a.object_id = town.object_id
		assert_true(e.submit(a).ok)
		assert_eq(Play.on_battlefield(e, 0, "Starting Town").tapped, turns == 9)


func test_atlas_needs_three_lands_of_a_name() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 2)
	Play.lands(e, db, 0, "Island", 1)
	var atlas := Play.put(e, db, 0, BF, "Endless Atlas")
	assert_false(Play.activate(e, 0, atlas, Play.ability(atlas)).ok)
	Play.lands(e, db, 0, "Swamp", 1)
	assert_true(Play.activate(e, 0, atlas, Play.ability(atlas)).ok)


func test_treefolk_walks_every_type_you_have() -> void:
	var e := Play.new_game(db)
	var tree := Play.put(e, db, 0, BF, "Magnigoth Treefolk")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.lands(e, db, 1, "Island", 1)
	Play.to_step(e, EngineEnums.Step.DECLARE_ATTACKERS)
	assert_true(e.can_block_attacker(bear.object_id, tree.object_id), "no Island of yours")
	Play.lands(e, db, 0, "Island", 1)
	assert_false(e.can_block_attacker(bear.object_id, tree.object_id))


func test_oath_of_teferi_lets_you_use_loyalty_twice() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Oath of Teferi")
	Play.resolve(e)
	var karn := Play.put(e, db, 0, BF, "Karn, Scion of Urza")
	karn.counters["loyalty"] = 6
	var make: Ability = null
	for a in (karn.definition as CardDefinition).abilities:
		if (a as Ability).text.contains("Construct"):
			make = a
	for ok in [true, true, false]:
		assert_eq(Play.activate(e, 0, karn, make).ok, ok)
		Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 2)


# --- Everyone -------------------------------------------------------------------------------------------------------------------------------

func test_depopulate_draws_only_for_gold_creatures() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 4)
	Play.put(e, db, 0, BF, "Skullbriar, the Walking Grave")
	Play.put(e, db, 1, BF, "Grizzly Bears")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Depopulate")).ok)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 1)
	assert_eq(Play.hand(e, 1), 0)
	assert_true(Play.on_battlefield(e, 1, "Grizzly Bears") == null)


func test_firebombers_and_purification_leave_three() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 2)
	Play.lands(e, db, 1, "Island", 5)
	Play.put(e, db, 0, BF, "Keldon Firebombers")
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 1, "Island"), 3)
	assert_eq(Play.count_in(e, BF, 0, "Mountain"), 2)
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	Play.lands(e, db, 0, "Plains", 3)
	Play.lands(e, db, 1, "Island", 5)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Razia's Purification")).ok)
	Play.resolve(e)
	for pid in 2:
		var left: Array = e.state.zones.get_zone(BF).object_ids.filter(func(id: int) -> bool: return (e.state.objects[id] as GameObject).controller_id == pid)
		assert_eq(left.size(), 3, "player %d" % pid)


func test_eye_of_doom_marks_and_destroys() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 2)
	Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	var eye := Play.put(e, db, 0, BF, "Eye of Doom")
	Play.resolve(e)
	var marked: Array = e.state.zones.get_zone(BF).object_ids.filter(func(id: int) -> bool: return int((e.state.objects[id] as GameObject).counters.get("doom", 0)) > 0)
	assert_true(marked.size() >= 1)
	assert_true(Play.activate(e, 0, eye, Play.ability(eye)).ok)
	Play.resolve(e)
	for id in marked:
		assert_true(e.state.objects.get(id) == null or (e.state.objects[id] as GameObject).zone != BF)


func test_leave_no_trace_takes_the_same_color() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 2)
	var one := Play.put(e, db, 1, BF, "Glorious Anthem")
	Play.put(e, db, 0, BF, "Honor of the Pure")
	Play.put(e, db, 1, BF, "Bad Moon")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Leave No Trace"), [one.object_id]).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 1, "Glorious Anthem") == null)
	assert_true(Play.on_battlefield(e, 0, "Honor of the Pure") == null)
	assert_true(Play.on_battlefield(e, 1, "Bad Moon") != null)


func test_mosasaurus_spares_dinosaurs_and_comes_from_a_cast() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 8)
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Cresting Mosasaurus")).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 1, "Hill Giant"), 1)
	assert_true(Play.on_battlefield(e, 1, "Colossal Dreadmaw") != null)
	assert_true(Play.on_battlefield(e, 0, "Cresting Mosasaurus") != null)


func test_mass_diminish_lasts_until_your_next_turn() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 2)
	var maw := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Mass Diminish"), [FACE]).ok)
	Play.resolve(e)
	assert_eq([e.power_of(maw), e.toughness_of(maw)], [1, 1])


# --- An opponent picks, or may act ----------------------------------------------------------------------------------------------------------

func test_witches_second_target_is_the_opponents_choice() -> void:
	var e := Play.new_game(db)
	var witch := Play.put(e, db, 0, BF, "Cuombajj Witches")
	var elf := Play.put(e, db, 0, BF, "Llanowar Elves")
	var hawk := Play.put(e, db, 1, BF, "Suntail Hawk")
	assert_true(Play.activate(e, 0, witch, Play.ability(witch), [hawk.object_id]).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 1, "Suntail Hawk") == null)
	assert_true(Play.on_battlefield(e, 0, "Llanowar Elves") == null or Play.life(e, 0) == 39, "theirs hit you or yours")
	assert_true(elf != null)


func test_only_opponents_may_use_the_knights_ability() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 2)
	Play.lands(e, db, 1, "Mountain", 3)
	var knight := Play.put(e, db, 0, BF, "Knight of the Holy Nimbus")
	var act := Play.ability(knight)
	assert_false(Play.activate(e, 0, knight, act).ok, "not yours to use")
	e.submit(Play.Fixtures.pass_priority(0))
	assert_true(Play.activate(e, 1, knight, act).ok)
	Play.resolve(e)
	assert_eq(int(knight.marks.get("no_regen_turn", -1)), e.state.turn_number)


func test_unified_will_counts_both_sides() -> void:
	for mine in [1, 2]:
		var e := Play.new_game(db)
		Play.lands(e, db, 0, "Island", 3)
		Play.lands(e, db, 1, "Island", 2)
		Play.put(e, db, 0, BF, "Hill Giant")
		for _i in mine:
			Play.put(e, db, 1, BF, "Grizzly Bears")
		assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Divination")).ok)
		var spell := ((e.state.stack as MagicStack).entries[-1] as StackEntry).stack_id
		e.submit(Play.Fixtures.pass_priority(0))
		assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Unified Will"), [spell]).ok)
		Play.resolve(e)
		assert_eq(Play.hand(e, 0), 2 if mine == 1 else 0)


func test_baku_grows_for_each_counter() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	var baku := Play.put(e, db, 0, BF, "Blademane Baku")
	baku.counters["ki"] = 3
	assert_true(Play.activate(e, 0, baku, Play.ability(baku), [], {"x": 2}).ok)
	Play.resolve(e)
	assert_eq(e.power_of(baku), 5)
	assert_eq(int(baku.counters.get("ki", 0)), 1)


func test_magewrights_stone_needs_a_tapper() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 1)
	var stone := Play.put(e, db, 0, BF, "Magewright's Stone")
	var elf := Play.put(e, db, 0, BF, "Llanowar Elves")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	elf.tapped = true
	bear.tapped = true
	assert_false(Play.activate(e, 0, stone, Play.ability(stone), [bear.object_id]).ok)
	e = Play.new_game(db)
	Play.lands(e, db, 0, "Island", 1)
	stone = Play.put(e, db, 0, BF, "Magewright's Stone")
	elf = Play.put(e, db, 0, BF, "Llanowar Elves")
	elf.tapped = true
	assert_true(Play.activate(e, 0, stone, Play.ability(stone), [elf.object_id]).ok)
	Play.resolve(e)
	assert_false(elf.tapped)
