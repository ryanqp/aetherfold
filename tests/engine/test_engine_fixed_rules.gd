@tool
extends McpTestSuite
## The short standing rules FixedWords, RareWords and GrantWords read: who may attack, legends, revealed hands, keywords given to a group.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Mirror Gallery", "Telepathy", "Silent Arbiter", "Crawlspace", "Mossbridge Troll", "Sentinel of the Eternal Watch", "Dosan the Falling Leaf",
	"City of Solitude", "Stabilizer", "Azusa, Lost but Seeking", "Grafdigger's Cage", "Stormtide Leviathan", "Astor, Bearer of Blades",
	"Cayth, Famed Mechanist", "Ekthi, Contaminator Priest", "Umbra Mystic", "Winter, Cursed Rider", "Samut, Tyrant of Naktamun", "Hunting Velociraptor",
	"Last One Standing", "Harmonic Convergence", "Summary Dismissal", "Harness Infinity", "Avenging Arrow", "Raggadragga, Goreguts Boss",
	"Iridian Maelstrom", "Heightened Awareness", "Monstrous War-Leech", "Tesak, Judith's Hellhound", "Teferi's Curse", "Lymph Sliver", "Time Stretch",
	"Fog Patch", "Hunt Down", "Roalesk, Apex Hybrid"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Swamp", "Shock", "Lightning Bolt", "Isamaru, Hound of Konda", "Murder",
	"Bonesplitter", "Ornithopter", "Serra Angel", "Hieroglyphic Illumination", "Reanimate", "Smuggler's Copter", "Holy Strength", "Pacifism", "Llanowar Elves",
	"Counterspell", "Colossal Dreadmaw", "Twins of Discord", "Metallic Sliver", "Ember Swallower", "Mjölnir, Hammer of Thor", "Fusion Elemental",
	"Divination", "Tekuthal, Inquiry Dominus", "Ancient Adamantoise", "Worms of the Earth", "Disciple of Caelus Nin", "Alpine Watchdog"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db



func suite_name() -> String:
	return "engine_fixed_rules"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


func _count(e, pid: int, card_name: String) -> int:
	return Play.count_in(e, BF, pid, card_name)


func _cast(e, pid: int, card_name: String, targets: Array = [], extra: Dictionary = {}, land: String = "") -> bool:
	var need := int((db.definition_for(card_name) as CardDefinition).cmc)
	for l in ["Plains", "Island", "Swamp", "Mountain", "Forest"] if land == "" else [land]:
		Play.lands(e, db, pid, l, need)
	var before: int = e.state.stack.size()
	Play.cast(e, pid, Play.put(e, db, pid, HAND, card_name), targets, extra)
	return e.state.stack.size() > before


func test_two_legends_with_mirror_gallery() -> void:
	for gallery in [false, true]:
		var e = Play.new_game(db)
		if gallery:
			Play.put(e, db, 1, BF, "Mirror Gallery")
		for _i in 2:
			Play.put(e, db, 0, BF, "Isamaru, Hound of Konda")
		e.sba.check(e)
		assert_eq(str(e.state.awaiting.get("type", "")) == "legend", not gallery, "one has to go, or not")


func test_telepathy_shows_the_rivals_hand() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 1, HAND, "Murder")
	var fixed := OracleIr.FixedWords
	assert_true(not fixed.shown_hand(e, 1))
	Play.put(e, db, 0, BF, "Telepathy")
	assert_true(fixed.shown_hand(e, 1))
	assert_true(not fixed.shown_hand(e, 0), "only the opponents'")


func test_one_attacker_and_one_blocker() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 1, BF, "Silent Arbiter")
	var one = Play.put(e, db, 0, BF, "Grizzly Bears")
	var two = Play.put(e, db, 0, BF, "Hill Giant")
	assert_true(Play.combat(e, [one, two]) != "", "two can't")
	assert_eq(Play.combat(e, [two]), "")
	assert_eq(Play.life(e, 1), 37)


func test_one_blocker() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Silent Arbiter")
	var giant = Play.put(e, db, 0, BF, "Hill Giant")
	var a = Play.put(e, db, 1, BF, "Grizzly Bears")
	var b = Play.put(e, db, 1, BF, "Grizzly Bears")
	assert_true(Play.combat(e, [giant], {giant: [a, b]}) != "")
	var picked: Dictionary = preload("res://engine/session/ai_blocks.gd").choose(e, 1)
	var n := 0
	for k in picked:
		n += (picked[k] as Array).size() if picked[k] is Array else 1
	assert_true(n <= 1, "nor does the bot")


func test_crawlspace_counts_attacks_on_you() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 1, BF, "Crawlspace")
	var bears: Array = []
	for _i in 3:
		bears.append(Play.put(e, db, 0, BF, "Grizzly Bears"))
	assert_true(Play.combat(e, bears) != "")
	assert_eq(Play.combat(e, bears.slice(0, 2)), "")
	assert_eq(Play.life(e, 1), 36)


func test_mossbridge_troll_regenerates() -> void:
	var e = Play.new_game(db)
	var troll = Play.put(e, db, 1, BF, "Mossbridge Troll")
	assert_true(_cast(e, 0, "Murder", [troll.object_id], {}, "Swamp"))
	Play.resolve(e)
	assert_eq(_count(e, 1, "Mossbridge Troll"), 1)
	assert_true(troll.tapped)


func test_sentinel_taps_on_their_turn() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Sentinel of the Eternal Watch")
	var theirs = Play.put(e, db, 1, BF, "Hill Giant")
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	assert_true(not theirs.tapped, "not on your own turn")
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	assert_eq(e.state.active_player_id, 1)
	Play.resolve(e)
	assert_true(theirs.tapped)


func test_only_during_their_own_turn() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Dosan the Falling Leaf")
	assert_true(_cast(e, 0, "Shock", [FACE], {}, "Mountain"))
	Play.resolve(e)
	e.submit(Fixtures.pass_priority(0))
	assert_true(not _cast(e, 1, "Shock", [ME], {}, "Mountain"), "it isn't their turn")


func test_no_cycling() -> void:
	for on in [false, true]:
		var e = Play.new_game(db)
		if on:
			Play.put(e, db, 1, BF, "Stabilizer")
		Play.lands(e, db, 0, "Island", 1)
		var card = Play.put(e, db, 0, HAND, "Hieroglyphic Illumination")
		assert_eq(e.kw.special_actions(0).any(func(a): return a.object_id == card.object_id and str(a.extra.get("special", "")).begins_with("cycl")), not on)


func test_three_lands_with_azusa() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Azusa, Lost but Seeking")
	assert_eq(e.extra_land_drops(0), 2)
	assert_eq(e.extra_land_drops(1), 0)


func test_grafdiggers_cage() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 1, BF, "Grafdigger's Cage")
	var dead = Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	assert_true(_cast(e, 0, "Reanimate", [dead.object_id], {}, "Swamp"))
	Play.resolve(e)
	assert_eq(_count(e, 0, "Hill Giant"), 0)
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Hill Giant"), 1)


func test_no_lands_enter() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 1, BF, "Worms of the Earth")
	var land = Play.put(e, db, 0, HAND, "Mountain")
	e.state.zones.move(land.object_id, BF, 0)
	assert_eq(_count(e, 0, "Mountain"), 0)


func test_stormtide_leviathan_keeps_ground_creatures_home() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 1, BF, "Stormtide Leviathan")
	var bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	var angel = Play.put(e, db, 0, BF, "Serra Angel")
	assert_true(Play.combat(e, [bear]) != "")
	assert_eq(Play.combat(e, [angel]), "")


func test_given_equip_and_crew() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Colossal Dreadmaw")
	var car = Play.put(e, db, 0, BF, "Smuggler's Copter")
	var axe = Play.put(e, db, 0, BF, "Bonesplitter")
	Play.put(e, db, 0, BF, "Astor, Bearer of Blades")
	Play.resolve(e)
	assert_eq(int(e.kw.kw_of(car).get("crew", 0)), 1)
	var equips: Array = e.state.layers.abilities_for(e.state, axe).filter(func(a): return a.kind == &"ACTIVATED")
	assert_eq(equips.size(), 2, "its own equip and the one it was given")


func test_fabricate_for_the_others() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Cayth, Famed Mechanist")
	Play.resolve(e)
	var had: int = Play.tokens(e, 0)
	var bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.resolve(e)
	assert_eq(int(bear.counters.get("+1/+1", 0)) + Play.tokens(e, 0) - had, 1)
	var theirs = Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.resolve(e)
	assert_eq(int(theirs.counters.get("+1/+1", 0)) + Play.tokens(e, 1), 0)


func test_bloodthirst_for_the_others() -> void:
	for hurt in [false, true]:
		var e = Play.new_game(db)
		Play.put(e, db, 0, BF, "Twins of Discord")
		Play.resolve(e)
		if hurt:
			assert_true(_cast(e, 0, "Shock", [FACE], {}, "Mountain"))
			Play.resolve(e)
		assert_true(_cast(e, 0, "Ornithopter"))
		Play.resolve(e)
		assert_eq(int(Play.on_battlefield(e, 0, "Ornithopter").counters.get("+1/+1", 0)), 2 if hurt else 0)


func test_unleash_for_the_other_dogs() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Tesak, Judith's Hellhound")
	Play.resolve(e)
	assert_true(_cast(e, 0, "Alpine Watchdog", [], {}, "Plains"))
	Play.resolve(e)
	var dog = Play.on_battlefield(e, 0, "Alpine Watchdog")
	assert_eq(int(dog.counters.get("+1/+1", 0)), 1)
	assert_true(e.has_keyword(dog, "Haste"), "it has a counter on it")


func test_living_weapon_for_equipment() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Ekthi, Contaminator Priest")
	Play.resolve(e)
	assert_true(_cast(e, 0, "Bonesplitter", [], {}, "Mountain"))
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1, "a Germ, 0/0 and +1/+1 from Ekthi")
	var axe = Play.on_battlefield(e, 0, "Bonesplitter")
	assert_true(axe.attached_to > 0)


func test_auras_with_umbra_armor() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Umbra Mystic")
	var bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	var aura = Play.put(e, db, 0, BF, "Holy Strength")
	aura.attached_to = bear.object_id
	e.destroy_permanent(bear)
	assert_eq(_count(e, 0, "Grizzly Bears"), 1)
	assert_eq(_count(e, 0, "Holy Strength"), 0)
	e.destroy_permanent(bear)
	assert_eq(_count(e, 0, "Grizzly Bears"), 0)


func test_artifacts_with_ward() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 1, BF, "Winter, Cursed Rider")
	var thopter = Play.put(e, db, 1, BF, "Ornithopter")
	var life: int = Play.life(e, 0)
	assert_true(_cast(e, 0, "Shock", [thopter.object_id], {}, "Mountain"))
	Play.resolve(e)
	assert_true(Play.life(e, 0) == life - 2 or _count(e, 1, "Ornithopter") == 1, "2 life, or it's countered")


func test_split_second_from_samut() -> void:
	for on in [false, true]:
		var e = Play.new_game(db)
		if on:
			Play.put(e, db, 0, BF, "Samut, Tyrant of Naktamun")
		assert_true(_cast(e, 0, "Shock", [FACE], {}, "Mountain"))
		var shock: int = e.state.stack.entries.back().stack_id
		e.submit(Fixtures.pass_priority(0))
		assert_eq(_cast(e, 1, "Counterspell", [shock], {}, "Island"), not on)


func test_keep_one_at_random() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Serra Angel")
	assert_true(_cast(e, 0, "Last One Standing"))
	Play.resolve(e)
	assert_eq(_count(e, 0, "Grizzly Bears") + _count(e, 1, "Hill Giant") + _count(e, 1, "Serra Angel"), 1)


func test_enchantments_go_on_top() -> void:
	var e = Play.new_game(db)
	var bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	var aura = Play.put(e, db, 1, BF, "Pacifism")
	aura.attached_to = bear.object_id
	Play.put(e, db, 0, BF, "Telepathy")
	assert_true(_cast(e, 0, "Harmonic Convergence", [], {}, "Forest"))
	Play.resolve(e)
	for pid in 2:
		var top = e.state.objects[e.state.zones.get_zone(LIBRARY, pid).object_ids[0]]
		assert_eq(top.definition.name, "Telepathy" if pid == 0 else "Pacifism")


func test_summary_dismissal() -> void:
	var e = Play.new_game(db)
	assert_true(_cast(e, 0, "Divination"))
	assert_true(_cast(e, 0, "Shock", [FACE]))
	assert_true(_cast(e, 0, "Summary Dismissal"))
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 40)
	assert_eq(e.state.zones.get_zone(EXILE).object_ids.size(), 2)


func test_hand_and_graveyard_change_places() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 0, GRAVEYARD, "Serra Angel")
	var card = Play.put(e, db, 0, HAND, "Grizzly Bears")
	assert_true(card != null)
	var others: int = Play.hand(e, 0)
	assert_true(_cast(e, 0, "Harness Infinity"))
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 2)
	assert_eq(e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size(), others)
	assert_eq(Play.count_in(e, EXILE, 0, "Harness Infinity"), 1)


func test_arrow_at_what_dealt_damage() -> void:
	var e = Play.new_game(db)
	var bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	var idle = Play.put(e, db, 0, BF, "Hill Giant")
	assert_eq(Play.combat(e, [bear]), "")
	assert_true(not _cast(e, 0, "Avenging Arrow", [idle.object_id], {}, "Plains"))
	e = Play.new_game(db)
	bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_eq(Play.combat(e, [bear]), "")
	assert_true(_cast(e, 0, "Avenging Arrow", [bear.object_id], {}, "Plains"))


func test_creatures_with_mana_abilities() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Raggadragga, Goreguts Boss")
	assert_eq(e.power_of(Play.put(e, db, 0, BF, "Llanowar Elves")), 3)
	assert_eq(e.power_of(Play.put(e, db, 0, BF, "Grizzly Bears")), 2)


func test_maelstrom_spares_five_colors() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Fusion Elemental")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Ornithopter")
	assert_true(_cast(e, 0, "Iridian Maelstrom"))
	Play.resolve(e)
	assert_eq([_count(e, 0, "Fusion Elemental"), _count(e, 0, "Grizzly Bears"), _count(e, 1, "Ornithopter")], [1, 0, 0])


func test_done_as_it_enters() -> void:
	var e = Play.new_game(db)
	assert_true(_cast(e, 0, "Heightened Awareness"))
	assert_true(Play.hand(e, 0) >= 0)
	Play.put(e, db, 0, HAND, "Hill Giant")
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), 0)


func test_war_leech_mills_only_when_kicked() -> void:
	for kicks in [0, 1]:
		var e = Play.new_game(db)
		Play.put(e, db, 0, GRAVEYARD, "Hill Giant")
		var cards: int = e.state.zones.get_zone(LIBRARY, 0).object_ids.size()
		assert_true(_cast(e, 0, "Monstrous War-Leech", [], {"kicks": kicks}))
		Play.resolve(e)
		assert_eq(e.state.zones.get_zone(LIBRARY, 0).object_ids.size(), cards - 4 * kicks)
		assert_eq(e.power_of(Play.on_battlefield(e, 0, "Monstrous War-Leech")), 4)


func test_curse_of_phasing() -> void:
	var e = Play.new_game(db)
	var giant = Play.put(e, db, 1, BF, "Hill Giant")
	assert_true(_cast(e, 0, "Teferi's Curse", [giant.object_id], {}, "Island"))
	Play.resolve(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_true(giant.phased_out)


func test_nothing_phases_in() -> void:
	var e = Play.new_game(db)
	var giant = Play.put(e, db, 1, BF, "Hill Giant")
	giant.phased_out = true
	Play.put(e, db, 0, BF, "Disciple of Caelus Nin")
	Play.to_step(e, EngineEnums.Step.END, func(_d): return false)
	Play.to_step(e, EngineEnums.Step.UPKEEP, func(_d): return false)
	assert_true(giant.phased_out)


func test_absorb_for_slivers() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 1, BF, "Lymph Sliver")
	Play.put(e, db, 1, BF, "Lymph Sliver")
	var one = Play.put(e, db, 1, BF, "Metallic Sliver")
	assert_eq(int(e.kw.kw_of(one).get("absorb", 0)), 2)
	assert_true(_cast(e, 0, "Shock", [one.object_id], {}, "Mountain"))
	Play.resolve(e)
	assert_eq(_count(e, 1, "Metallic Sliver"), 1)


func test_two_extra_turns() -> void:
	var e = Play.new_game(db)
	assert_true(_cast(e, 0, "Time Stretch", [ME]))
	Play.resolve(e)
	for _i in 2:
		Play.to_step(e, EngineEnums.Step.END)
		Play.to_step(e, EngineEnums.Step.UPKEEP)
		assert_eq(e.state.active_player_id, 0)
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(e.state.active_player_id, 1)


func test_proliferate_twice() -> void:
	for on in [false, true]:
		var e = Play.new_game(db)
		if on:
			Play.put(e, db, 0, BF, "Tekuthal, Inquiry Dominus")
		var bear = Play.put(e, db, 0, BF, "Grizzly Bears")
		bear.counters["+1/+1"] = 1
		var hybrid = Play.put(e, db, 0, BF, "Roalesk, Apex Hybrid")
		Play.resolve(e, func(_d): return false)
		var had := int(bear.counters["+1/+1"])
		e.destroy_permanent(hybrid)
		Play.resolve(e)
		assert_eq(int(bear.counters["+1/+1"]) - had, 4 if on else 2)


func test_damage_stays_on_adamantoise() -> void:
	var e = Play.new_game(db)
	var big = Play.put(e, db, 0, BF, "Ancient Adamantoise")
	var giant = Play.put(e, db, 1, BF, "Hill Giant")
	big.damage_marked = 3
	giant.damage_marked = 1
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq([big.damage_marked, giant.damage_marked], [3, 0])


func test_doubled_damage() -> void:
	var e = Play.new_game(db)
	var bear = Play.put(e, db, 0, BF, "Hill Giant")
	Play.put(e, db, 0, BF, "Mjölnir, Hammer of Thor").attached_to = bear.object_id
	Play.resolve(e, func(_d): return false)
	assert_eq(Play.combat(e, [bear]), "")
	assert_eq(Play.life(e, 1), 34)


func test_fog_patch_blocks() -> void:
	var e = Play.new_game(db)
	var bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_eq(Play.combat(e, [bear], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_true(_cast(e, int(e.state.awaiting.get("player_id", 0)), "Fog Patch", [], {}, "Forest"))
	Play.to_step(e, EngineEnums.Step.POSTCOMBAT_MAIN)
	assert_eq(Play.life(e, 1), 40)


func test_hunt_down() -> void:
	var e = Play.new_game(db)
	var giant = Play.put(e, db, 0, BF, "Hill Giant")
	var bear = Play.put(e, db, 0, BF, "Grizzly Bears")
	var theirs = Play.put(e, db, 1, BF, "Grizzly Bears")
	assert_true(_cast(e, 0, "Hunt Down", [theirs.object_id, giant.object_id], {}, "Forest"))
	Play.resolve(e)
	assert_true(Play.combat(e, [giant, bear], {bear: theirs}) != "", "it has to block the Giant")
