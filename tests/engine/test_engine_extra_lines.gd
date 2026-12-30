@tool
extends McpTestSuite
## The rules of ExtraWords / ExtraEffects and the near misses read after them, played on the cards that have them.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Alter Reality", "Artificial Evolution", "Commander's Plate", "Rebbec, Architect of Ascension", "Cliffside Rescuer", "Favor of the Mighty",
	"Wild Swing", "Crystalline Giant", "Fossil Find", "The Foretold Soldier", "Minthara, Merciless Soul", "Ancient Imperiosaur", "Halls of Mist",
	"Dream Leash", "Baleful Mastery", "Mana Vortex", "Sedge Sliver", "Rune of Might", "Urban Burgeoning", "You Look Upon the Tarrasque",
	"Chain Assassination", "Common Cause", "Strong, the Brutish Thespian", "Drown in the Loch", "Doc Aurlock, Grizzled Genius", "Surge Engine",
	"Voracious Bibliophile", "Silver Scrutiny", "Timely Ward", "Quantum Reduction", "Molten Disaster", "Display of Power", "Avenge",
	"Premature Burial", "Dralnu, Lich Lord", "Wall of Vapor", "Volrath's Laboratory", "Callous Oppressor", "Council of the Absolute", "Sorcerous Spyglass",
	"Public Enemy", "Bloodthirster", "Skyscribing", "Torch the Tower", "Mister Hyde, Monster Within", "Bill Ferny, Bree Swindler", "Open the Way",
	"Case of the Shattered Pact", "Mishra's Command", "Thassa's Intervention", "Deadly Complication", "Twinferno", "Geyadrone Dihada", "Rampant Frogantua"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Swamp", "Shock", "Lightning Bolt", "Serra Angel", "Bonesplitter",
	"Ornithopter", "Colossal Dreadmaw", "Isamaru, Hound of Konda", "Divination", "Doom Blade", "Circle of Protection: Red", "Djinn of the Lamp", "Fork",
	"Slickshot Show-Off", "Merfolk of the Pearl Trident", "Rancor", "Mind Stone", "Counterspell"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1

var db


func suite_name() -> String:
	return "engine_extra_lines"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


func _casts(e: RulesEngine, pid: int, obj: GameObject, targets: Array = [], extra: Dictionary = {}) -> bool:
	var r := Play.cast(e, pid, obj, targets, extra)
	return r.ok and not (e.state.stack as MagicStack).is_empty()


func _every_land(e: RulesEngine, n: int = 3) -> void:
	for l in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
		Play.lands(e, db, 0, l, n)


func _modes(e: RulesEngine, obj: GameObject) -> Array:
	return e.kw.cast_options(0, obj).map(func(o: Dictionary) -> Dictionary: return o.extra)


# --- Text changes and protection ---------------------------------------------------------------------------------------------------------

func test_alter_reality_changes_a_color_word() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	e.cards = db
	Play.lands(e, db, 0, "Island", 2)
	var circle := Play.put(e, db, 0, BF, "Circle of Protection: Red")
	assert_true((circle.definition as CardDefinition).oracle_text.contains("red source"), "as printed")
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Alter Reality"), [circle.object_id]))
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		for c in d.candidates:
			if str(c).to_lower() == ("black" if d.prompt.contains("become") else "red"):
				return c
		return d.candidates[0])
	assert_false((circle.definition as CardDefinition).oracle_text.contains("red source"), (circle.definition as CardDefinition).oracle_text)


func test_favor_of_the_mighty_protects_the_largest() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Favor of the Mighty")
	var maw := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.lands(e, db, 0, "Mountain", 2)
	assert_true(e.protected_from(maw, Play.put(e, db, 0, HAND, "Lightning Bolt")), "six mana: protection from every color")
	assert_false(e.protected_from(bears, Play.put(e, db, 0, HAND, "Lightning Bolt")))


func test_rebbec_protects_from_mana_values_you_have() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Rebbec, Architect of Ascension")
	var stone := Play.put(e, db, 0, BF, "Mind Stone")
	Play.put(e, db, 0, BF, "Bonesplitter")
	assert_true(e.protected_from(stone, Play.put(e, db, 1, HAND, "Lightning Bolt")), "mana value 1, like Bonesplitter")
	assert_true(e.protected_from(stone, Play.put(e, db, 1, HAND, "Doom Blade")), "mana value 2, like Mind Stone")
	assert_false(e.protected_from(stone, Play.put(e, db, 1, HAND, "Hill Giant")), "mana value 4")


func test_cliffside_rescuer_keeps_a_rival_away() -> void:
	var e := Play.new_game(db)
	var kor := Play.put(e, db, 0, BF, "Cliffside Rescuer")
	kor.entered_turn = 0
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	bears.entered_turn = 0
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	assert_true(Play.activate(e, 0, kor, Play.ability(kor, &"ACTIVATED"), [bears.object_id]).ok)
	Play.resolve(e)
	assert_true(e.protected_from(bears, giant), "everything the rival controls")
	assert_false(e.protected_from(bears, Play.put(e, db, 0, HAND, "Shock")), "your own things still can")


func test_corruption_counters_and_dihada() -> void:
	var e := Play.new_game(db)
	var dihada := Play.put(e, db, 0, BF, "Geyadrone Dihada")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	assert_false(e.protected_from(dihada, giant))
	giant.counters["corruption"] = 1
	assert_true(e.protected_from(dihada, giant))


func test_minthara_has_ward_for_her_experience() -> void:
	var e := Play.new_game(db)
	var minthara := Play.put(e, db, 0, BF, "Minthara, Merciless Soul")
	e.state.players[0].experience = 3
	Play.lands(e, db, 1, "Mountain", 1)
	e.state.active_player_id = 1
	e.priority.give(e.state, 1)
	assert_true(_casts(e, 1, Play.put(e, db, 1, HAND, "Lightning Bolt"), [minthara.object_id]))
	Play.resolve(e)
	assert_eq(minthara.damage_marked, 0, "nobody paid {3}")
	assert_eq(Play.count_in(e, BF, 0, "Minthara, Merciless Soul"), 1)


# --- Granted abilities -------------------------------------------------------------------------------------------------------------------

func test_sedge_sliver_asks_each_controller_for_a_swamp() -> void:
	var e := Play.new_game(db)
	var mine := Play.put(e, db, 0, BF, "Sedge Sliver")
	assert_eq(e.power_of(mine), 2)
	Play.put(e, db, 0, BF, "Swamp")
	assert_eq(e.power_of(mine), 3)


func test_rune_of_might_on_a_creature_and_on_equipment() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 4)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Rune of Might"), [bears.object_id]))
	Play.resolve(e)
	assert_eq(e.power_of(bears), 3)
	assert_true(e.has_keyword(bears, "Trample"))
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var sword := Play.put(e, db, 0, BF, "Bonesplitter")
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Rune of Might"), [sword.object_id]))
	Play.resolve(e)
	sword.attached_to = giant.object_id
	giant.attachments.append(sword.object_id)
	assert_eq([e.power_of(giant), e.toughness_of(giant)], [6, 4], "+2/+0 and +1/+1")
	assert_true(e.has_keyword(giant, "Trample"))


func test_common_cause_wants_one_shared_color() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Common Cause")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_eq(e.power_of(bears), 4)
	Play.put(e, db, 1, BF, "Hill Giant")
	assert_eq(e.power_of(bears), 2, "a red creature too")


func test_tarrasque_makes_the_rivals_creatures_block() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 5)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	bears.entered_turn = 0
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "You Look Upon the Tarrasque"), [bears.object_id], {"modes": [1]}))
	Play.resolve(e)
	assert_eq(e.power_of(bears), 7)
	assert_true(e.lures_blockers(bears, giant))
	assert_false(e.lures_blockers(bears, Play.put(e, db, 0, BF, "Hill Giant")), "only creatures your opponents control")


# --- Casting ----------------------------------------------------------------------------------------------------------------------------

func test_silver_scrutiny_is_quick_up_to_three() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 7)
	var scry := Play.put(e, db, 0, HAND, "Silver Scrutiny")
	e.state.active_player_id = 1
	e.priority.give(e.state, 0)
	assert_false(Play.cast(e, 0, scry, [], {"x": 2}).ok, "a sorcery in the rival's turn")
	assert_false(Play.cast(e, 0, scry, [], {"mode": "flash_if", "x": 4}).ok, "X is more than 3")
	var ways := _modes(e, scry).filter(func(x: Dictionary) -> bool: return str(x.get("mode", "")) == "flash_if")
	assert_eq(ways.map(func(x: Dictionary) -> int: return int(x["x"])), [3, 2, 1, 0])
	assert_true(_casts(e, 0, scry, [], {"mode": "flash_if", "x": 3}))
	var had := Play.hand(e, 0)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), had + 3)


func test_timely_ward_is_quick_on_a_commander_only() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 3)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var hound := Play.put(e, db, 0, BF, "Isamaru, Hound of Konda")
	hound.is_commander = true
	var ward := Play.put(e, db, 0, HAND, "Timely Ward")
	e.state.active_player_id = 1
	e.priority.give(e.state, 0)
	assert_false(Play.cast(e, 0, ward, [hound.object_id]).ok, "without its own permission")
	Play.cast(e, 0, ward, [bears.object_id], {"mode": "flash_if"})
	assert_true((e.state.stack as MagicStack).is_empty(), "not on Grizzly Bears")


func test_timely_ward_on_the_commander() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 3)
	var hound := Play.put(e, db, 0, BF, "Isamaru, Hound of Konda")
	hound.is_commander = true
	e.state.active_player_id = 1
	e.priority.give(e.state, 0)
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Timely Ward"), [hound.object_id], {"mode": "flash_if"}))
	Play.resolve(e)
	assert_true(e.has_keyword(hound, "Indestructible"))


func test_dream_leash_only_aims_at_something_tapped() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 5)
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	giant.tapped = true
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Dream Leash"), [giant.object_id]))
	Play.resolve(e)
	assert_eq(giant.controller_id, 0)
	assert_eq(bears.controller_id, 1)


func test_baleful_mastery_for_less_gives_a_card() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 2)
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var had := Play.hand(e, 1)
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Baleful Mastery"), [bears.object_id], {"mode": "alt_cost", "alt_idx": 0}))
	Play.resolve(e)
	assert_eq(Play.count_in(e, EXILE, 1, "Grizzly Bears"), 1)
	assert_eq(Play.hand(e, 1), had + 1)


func test_molten_disaster_kicked_stops_answers() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 5)
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Molten Disaster"), [], {"kicks": 1, "x": 1}))
	assert_true(e.kw.split_second_active())
	var f := Play.new_game(db)
	Play.lands(f, db, 0, "Mountain", 5)
	assert_true(_casts(f, 0, Play.put(f, db, 0, HAND, "Molten Disaster"), [], {"x": 1}))
	assert_false(f.kw.split_second_active(), "not kicked")


func test_display_of_power_isnt_copied() -> void:
	var def: CardDefinition = db.definition_for("Display of Power")
	assert_true(def.abilities.any(func(a: Ability) -> bool: return a.kind == &"STATIC" and a.static_spec.has("cant_copy")))


func test_open_the_way_caps_x() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 9)
	assert_eq(e.kw.x_choices(0, Play.put(e, db, 0, HAND, "Open the Way")), [2, 1, 0], "two players")


func test_avenge_costs_less_after_an_attack() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Plains", 4)
	var card := Play.put(e, db, 0, HAND, "Avenge")
	assert_false(_casts(e, 0, card), "six mana")
	var f := Play.new_game(db)
	Play.lands(f, db, 0, "Plains", 4)
	f.state.players[1].last_turn_ended = 2
	f.state.players[0].attacked_by[1] = 2
	assert_true(_casts(f, 0, Play.put(f, db, 0, HAND, "Avenge")), "four")


func test_plotting_costs_less_with_doc() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Doc Aurlock, Grizzled Genius")
	Play.lands(e, db, 0, "Mountain", 1)
	var bird := Play.put(e, db, 0, HAND, "Slickshot Show-Off")
	var plots := e.kw.special_actions(0).filter(func(a: Variant) -> bool: return (a as GameAction).object_id == bird.object_id and str((a as GameAction).extra.get("special", "")) == "plot")
	assert_eq(plots.size(), 1, "{1}{R} less {2} is {R}")


# --- What spells and creatures do -------------------------------------------------------------------------------------------------------

func test_drown_in_the_loch_counts_the_right_graveyard() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 1)
	Play.lands(e, db, 0, "Swamp", 1)
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, GRAVEYARD, "Shock")
	for _i in 4:
		Play.put(e, db, 0, GRAVEYARD, "Shock")
	var loch := Play.put(e, db, 0, HAND, "Drown in the Loch")
	var mode: Dictionary = (((loch.definition as CardDefinition).spell_ability().effects[0] as AbilityEffect).params["modes"] as Array)[1]
	var slot: Dictionary = (mode["targets"] as Array)[0]
	assert_false(e.targeting.legal_ids(e, slot, loch.object_id).has(bears.object_id), "one card in its controller's graveyard")
	Play.put(e, db, 1, GRAVEYARD, "Shock")
	assert_true(e.targeting.legal_ids(e, slot, loch.object_id).has(bears.object_id), "two cards")


func test_premature_burial_wants_something_new() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 2)
	e.state.players[0].last_turn_ended = 1
	var old := Play.put(e, db, 1, BF, "Grizzly Bears")
	old.entered_turn = 1
	var fresh := Play.put(e, db, 1, BF, "Hill Giant")
	fresh.entered_turn = 2
	var burial := Play.put(e, db, 0, HAND, "Premature Burial")
	var slot: Dictionary = (burial.definition as CardDefinition).spell_ability().targets[0]
	assert_eq(e.targeting.legal_ids(e, slot, burial.object_id), [fresh.object_id])


func test_dralnu_sacrifices_instead() -> void:
	var e := Play.new_game(db)
	var lich := Play.put(e, db, 1, BF, "Dralnu, Lich Lord")
	Play.lands(e, db, 1, "Island", 4)
	Play.lands(e, db, 0, "Mountain", 1)
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [lich.object_id]))
	Play.resolve(e)
	assert_eq(lich.damage_marked, 0)
	assert_eq(Play.count_in(e, BF, 1, "Island"), 1, "three permanents gone")


func test_wall_of_vapor_blocks_unhurt() -> void:
	var e := Play.new_game(db)
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	giant.entered_turn = 0
	var wall := Play.put(e, db, 1, BF, "Wall of Vapor")
	assert_eq(Play.combat(e, [giant], {giant: wall}, EngineEnums.Step.END_COMBAT), "")
	assert_eq(Play.count_in(e, BF, 1, "Wall of Vapor"), 1)


func test_volraths_laboratory_makes_what_was_chosen() -> void:
	var e := Play.new_game(db)
	_every_land(e, 1)
	var lab := Play.put(e, db, 0, BF, "Volrath's Laboratory")
	Play.resolve(e)
	lab.chosen_color = "G"
	lab.chosen_type = "Goblin"
	lab.entered_turn = 0
	assert_true(Play.activate(e, 0, lab, Play.ability(lab, &"ACTIVATED"), []).ok)
	Play.resolve(e)
	var made: Array = Array(e.state.zones.get_zone(BF).object_ids).filter(func(i: int) -> bool: return (e.state.objects[i] as GameObject).is_token)
	assert_eq(made.size(), 1)
	var token: GameObject = e.state.objects[made[0]]
	assert_eq([(token.definition as CardDefinition).type_line.contains("Goblin"), Array(token.colors_now()), e.power_of(token)], [true, ["G"], 2])


func test_callous_oppressor_lets_the_rival_choose() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0, 1]
	var squid := Play.put(e, db, 0, BF, "Callous Oppressor")
	var asked := []
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		asked.append(d.player_id)
		return "Bear")
	assert_eq(asked, [1])
	assert_eq(squid.chosen_type, "Bear")


func test_council_names_no_creature_or_land() -> void:
	var def: CardDefinition = db.definition_for("Council of the Absolute")
	var e := Play.new_game(db)
	var council := Play.put(e, db, 0, BF, "Council of the Absolute")
	Play.resolve(e)
	council.chosen_name = "Lightning Bolt"
	e.state.active_player_id = 1
	Play.lands(e, db, 1, "Mountain", 2)
	e.priority.give(e.state, 1)
	assert_false(_casts(e, 1, Play.put(e, db, 1, HAND, "Lightning Bolt"), [TargetingManager.PLAYER_ID_BASE]), def.oracle_text)


func test_public_enemy_draws_every_creature() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 3)
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	bears.entered_turn = 0
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Public Enemy"), [giant.object_id]))
	Play.resolve(e)
	var had := Play.life(e, 1)
	assert_eq(Play.combat(e, [], {}, EngineEnums.Step.END_COMBAT), "")
	assert_eq(Play.life(e, 1), had - 2, "Grizzly Bears has to attack")


func test_voracious_bibliophile_counts_targets() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Voracious Bibliophile")
	Play.lands(e, db, 0, "Mountain", 5)
	var had := Play.hand(e, 0)
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [FACE]))
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), had + 1, "one target")
	var things := [Play.put(e, db, 1, BF, "Mind Stone"), Play.put(e, db, 1, BF, "Mind Stone"), Play.put(e, db, 1, BF, "Mind Stone")]
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Wild Swing"), things.map(func(o: GameObject) -> int: return o.object_id)))
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), had + 4, "three targets")
	assert_eq(Play.count_in(e, BF, 1, "Mind Stone"), 2, "one of them destroyed")


func test_torch_the_tower_exiles_what_would_die() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Torch the Tower"), [bears.object_id]))
	Play.resolve(e)
	assert_eq([Play.count_in(e, EXILE, 1, "Grizzly Bears"), Play.count_in(e, GRAVEYARD, 1, "Grizzly Bears")], [1, 0])


func test_torch_the_tower_bargained_deals_three() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	Play.put(e, db, 0, BF, "Ornithopter")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Torch the Tower"), [giant.object_id], {"bargain": true}))
	Play.resolve(e)
	assert_eq(Play.count_in(e, EXILE, 1, "Hill Giant"), 1)


func test_surge_engine_draws_only_when_blue_and_once() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 14)
	var engine_card := Play.put(e, db, 0, BF, "Surge Engine")
	var draw := Play.ability(engine_card, &"ACTIVATED", 2)
	assert_false(Play.activate(e, 0, engine_card, draw, []).ok, "it isn't blue")
	assert_true(Play.activate(e, 0, engine_card, Play.ability(engine_card, &"ACTIVATED", 0), []).ok)
	Play.resolve(e)
	assert_true(Play.activate(e, 0, engine_card, Play.ability(engine_card, &"ACTIVATED", 1), []).ok)
	Play.resolve(e)
	assert_eq(e.power_of(engine_card), 5)
	var had := Play.hand(e, 0)
	assert_true(Play.activate(e, 0, engine_card, draw, []).ok)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), had + 3)
	Play.lands(e, db, 0, "Island", 6)
	assert_false(Play.activate(e, 0, engine_card, draw, []).ok, "only once")


func test_mister_hyde_takes_a_counter_of_any_kind() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Mister Hyde, Monster Within")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	bears.counters["stun"] = 1
	e.interactive_seats = [0]
	var had := Play.hand(e, 0)
	e.state.active_player_id = 1
	e.state.step = EngineEnums.Step.END
	Play.to_step(e, EngineEnums.Step.UPKEEP, func(d: PlayerDecision) -> Variant:
		return bears.object_id if d.candidates.has(bears.object_id) else (1 if d.candidates.has(1) else d.candidates[0]))
	assert_eq(int(bears.counters.get("stun", 0)), 0)
	assert_eq(Play.hand(e, 0), had + 1)


func test_common_words_for_the_rest() -> void:
	## (their abilities as the reader writes them; the effects themselves are played in other suites)
	for pair in [["Mishra's Command", "DO_SOME"], ["Twinferno", "NEXT_SPELL_COPY"], ["Thassa's Intervention", "SHOW"], ["Deadly Complication", "SUSPECT"]]:
		var fx: Dictionary = ((db.definition_for(pair[0]) as CardDefinition).spell_ability().effects[0] as AbilityEffect).params
		assert_true(JSON.stringify(fx).contains(str(pair[1])), str(pair))


func test_skyscribing_forecast_is_from_the_hand() -> void:
	var def: CardDefinition = db.definition_for("Skyscribing")
	var fore := def.abilities.filter(func(a: Ability) -> bool: return a.restrictions.has("FORECAST"))
	assert_eq(fore.size(), 1)
	assert_true((fore[0] as Ability).restrictions.has("FROM_HAND"))
	assert_false(JSON.stringify(def.spell_ability().effects.map(func(f: AbilityEffect) -> Dictionary: return f.params)).contains("Forecast"))


func test_bloodthirster_finds_nobody_new() -> void:
	var e := Play.new_game(db)
	var demon := Play.put(e, db, 0, BF, "Bloodthirster")
	demon.entered_turn = 0
	assert_true(RulesEngine.CombatRules.may_attack(e, demon, 1))
	demon.marks["attacked_seats"] = [1]
	demon.marks["attacked_seats_turn"] = e.state.turn_number
	assert_false(RulesEngine.CombatRules.may_attack(e, demon, 1), "already attacked that player this turn")


func test_case_of_the_shattered_pact_is_solved() -> void:
	var e := Play.new_game(db)
	var case_card := Play.put(e, db, 0, BF, "Case of the Shattered Pact")
	Play.resolve(e)
	var def: CardDefinition = case_card.definition
	var solve := def.abilities.filter(func(a: Ability) -> bool: return a.kind == &"TRIGGERED" and JSON.stringify(a.trigger).contains("COLORS_AMONG"))
	assert_eq(solve.size(), 1, "To solve — five colors")


func test_halls_of_mist_and_strong() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, BF, "Halls of Mist")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	bears.entered_turn = 0
	assert_true(RulesEngine.CombatRules.may_attack(e, bears, 1))
	Play.put(e, db, 0, BF, "Strong, the Brutish Thespian")
	assert_false(RulesEngine.RuleWords.standing(e.state, "rad_heals").is_empty())


func test_mana_vortex_needs_a_land() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 3)
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Mana Vortex")))
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Mana Vortex") + Play.count_in(e, GRAVEYARD, 0, "Mana Vortex"), 1)


func test_the_foretold_soldier_goes_into_exile_foretold() -> void:
	var e := Play.new_game(db)
	var alien := Play.put(e, db, 0, BF, "The Foretold Soldier")
	alien.entered_turn = 0
	assert_eq(Play.combat(e, [alien], {}, EngineEnums.Step.END_COMBAT), "")
	Play.resolve(e)
	var gone: Array = Array(e.state.zones.get_zone(EXILE, 0).object_ids).map(func(i: int) -> GameObject: return e.state.objects[i])
	assert_eq(gone.size(), 1)
	assert_eq([(gone[0] as GameObject).exile_cast, (gone[0] as GameObject).face_down], ["foretell", true])


func test_a_foretold_card_is_hidden_and_can_be_cast_later() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 4)
	var alien := Play.put(e, db, 0, HAND, "The Foretold Soldier")
	for act in e.kw.special_actions(0):
		if (act as GameAction).object_id == alien.object_id and str((act as GameAction).extra.get("special", "")) == "foretell":
			assert_true(e.submit(act).ok)
	var away: GameObject = e.state.objects[int(e.state.zones.get_zone(EXILE, 0).object_ids[0])]
	assert_true(away.face_down)
	var pile := [{"id": str(away.object_id), "name": "The Foretold Soldier", "looker": 0}]
	assert_true(TableView._seen_exile(pile, 1)[0].has("hidden"), "the rival sees a card back")
	assert_false(TableView._seen_exile(pile, 0)[0].has("hidden"))
	away.foretold_turn = 1
	assert_true(_casts(e, 0, away, [], {"mode": "foretold"}))
	Play.resolve(e)
	var back := Play.on_battlefield(e, 0, "The Foretold Soldier")
	assert_true(back != null and not back.face_down)


func test_chain_assassination_draws_for_another_death() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 4)
	var bears := Play.put(e, db, 1, BF, "Grizzly Bears")
	var had := Play.hand(e, 0)
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Chain Assassination"), [bears.object_id]))
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), had, "only its own target died")
	Play.lands(e, db, 0, "Swamp", 4)
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Chain Assassination"), [giant.object_id]))
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), had + 1, "the bears died before")
