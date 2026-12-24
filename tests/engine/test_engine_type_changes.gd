@tool
extends McpTestSuite

## What permanents and effects do to types and colors (CR 205.1, 305.7, 613.1d-e): lands that are Swamps, creatures that are black, lands and
## artifacts that are creatures, enchantments that wake up - on real cards, with what else has to follow: mana, legend rule, landwalk,
## lost abilities, what a creature was when it died.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Urborg, Tomb of Yawgmoth", "Blood Moon", "Dryad of the Ilysian Grove", "Spreading Seas", "Song of the Dryads", "Darksteel Mutation",
	"Wind Zendikon", "Ensoul Artifact", "Darkest Hour", "Maskwood Nexus", "Leyline of Singularity", "March of the Machines", "Humility", "Opal Gargoyle",
	"Deathlace", "Oko, Thief of Crowns", "Polymorphist's Jest", "Conspiracy", "Opalescence", "Painter's Servant", "Halcyon Glaze",
	"Treacherous Werewolf", "Cephalid Sage", "Possessed Nomad", "Enduring Vitality", "Nightcreep", "Amoeboid Changeling", "Blind Seer"]
const HELPERS := ["Gideon Jura", "Changeling Outcast", "Goblin King", "Lord of Atlantis", "Doom Blade", "Elvish Archdruid", "Lignify", "Blood Artist", "Nurturing Peatland", "Bog Wraith",
	"Matca Rioters", "Grizzly Bears", "Air Elemental", "Craw Wurm", "Llanowar Elves", "Serra Angel", "Sol Ring", "Goblin Piker", "Merfolk of the Pearl Trident",
	"Tundra", "Murder", "Lightning Bolt", "Mountain", "Island", "Swamp", "Plains", "Forest"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const GY := EngineEnums.ZoneId.GRAVEYARD

var db: CardDatabase


func suite_name() -> String:
	return "engine_type_changes"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS + HELPERS)


## The mana `o` can be tapped for, as letters in order: "BG".
func _makes(e: RulesEngine, o: GameObject) -> String:
	var got: Array = []
	for a in e.layers.abilities_for(e.state, o):
		if (a as Ability).kind != &"MANA":
			continue
		for fx in (a as Ability).effects:
			for ch in str((fx as AbilityEffect).params.get("mana", "")):
				if ch in ["W", "U", "B", "R", "G", "C"] and not got.has(ch):
					got.append(ch)
	got.sort()
	return "".join(PackedStringArray(got))


func _line(e: RulesEngine, o: GameObject) -> String:
	return e.layers.line_now(e.state, o)


func _aura(e: RulesEngine, name: String, on: GameObject, pid: int = 0) -> GameObject:
	var a := Play.put(e, db, pid, BF, name)
	a.attached_to = on.object_id
	return a


func _ab(e: RulesEngine, o: GameObject, words: String) -> Ability:
	for a in e.layers.abilities_for(e.state, o):
		if (a as Ability).kind != &"STATIC" and (a as Ability).text.contains(words):
			return a
	return null


func test_every_card_here_is_fully_read() -> void:
	for n in CARDS:
		assert_eq(", ".join(PackedStringArray(db.unread_lines(db.definition_for(n)))), "", "%s has nothing left unread" % n)


func test_each_land_is_a_swamp_too() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, BF, "Urborg, Tomb of Yawgmoth")
	var f := Play.put(e, db, 0, BF, "Forest")
	assert_eq(_makes(e, f), "BG", "a Forest taps for black or green")
	assert_contains(_line(e, f), "Forest Swamp")
	## and the swampwalker can't be blocked
	var w := Play.put(e, db, 0, BF, "Bog Wraith")
	var b := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Plains")
	assert_false(e.can_block_as(b.object_id, 1, w.object_id), "Bog Wraith walks past: Urborg makes the Plains a Swamp")


func test_blood_moon_beats_urborg_in_either_order() -> void:
	for moon_first in [true, false]:
		var e := Play.new_game(db)
		if moon_first:
			Play.put(e, db, 0, BF, "Blood Moon")
		var u := Play.put(e, db, 1, BF, "Urborg, Tomb of Yawgmoth")
		if not moon_first:
			Play.put(e, db, 0, BF, "Blood Moon")
		var f := Play.put(e, db, 0, BF, "Forest")
		var p := Play.put(e, db, 0, BF, "Nurturing Peatland")
		assert_eq(_makes(e, u), "R", "Urborg is just a Mountain")
		assert_eq(_makes(e, f), "G", "so the Forest isn't a Swamp")
		assert_eq(_makes(e, p), "R", "a nonbasic land only taps for red")
		assert_eq(e.layers.abilities_for(e.state, p).size(), 1, "its own abilities are gone")
		assert_contains(_line(e, u), "Legendary Land", "it's still legendary")


func test_every_basic_land_type_counts_for_domain() -> void:
	var e := Play.new_game(db)
	var f := Play.put(e, db, 0, BF, "Tundra")
	var m := Play.put(e, db, 0, BF, "Matca Rioters")
	assert_eq(e.power_of(m), 2, "Plains and Island")
	Play.put(e, db, 0, BF, "Dryad of the Ilysian Grove")
	assert_eq(_makes(e, f), "BGRUW", "taps for any color")
	assert_eq(e.power_of(m), 5, "all five types")


func test_spreading_seas_takes_the_other_mana_away() -> void:
	var e := Play.new_game(db)
	var p := Play.put(e, db, 1, BF, "Nurturing Peatland")
	var s := _aura(e, "Spreading Seas", p)
	assert_eq(_makes(e, p), "U")
	## a merfolk gets past its controller
	Play.put(e, db, 0, BF, "Lord of Atlantis")
	var fish := Play.put(e, db, 0, BF, "Merfolk of the Pearl Trident")
	assert_false(e.can_block_as(Play.put(e, db, 1, BF, "Grizzly Bears").object_id, 1, fish.object_id), "islandwalk")
	e.state.zones.move(s.object_id, GY, 0)
	assert_eq(_makes(e, p), "BG", "back to normal")


func test_song_of_the_dryads_makes_a_lord_a_forest() -> void:
	var e := Play.new_game(db)
	var lord := Play.put(e, db, 1, BF, "Elvish Archdruid")
	var elf := Play.put(e, db, 1, BF, "Llanowar Elves")
	assert_eq(e.power_of(elf), 2)
	_aura(e, "Song of the Dryads", lord)
	assert_eq(_line(e, lord), "Land — Forest")
	assert_false(e.is_creature_now(lord))
	assert_eq(lord.colors_now().size(), 0, "colorless")
	assert_eq(_makes(e, lord), "G")
	assert_eq(e.layers.abilities_for(e.state, lord).size(), 1, "only the Forest's mana")
	assert_eq(e.power_of(elf), 1, "the other elves lose the bonus")


func test_darksteel_mutation() -> void:
	var e := Play.new_game(db)
	var king := Play.put(e, db, 1, BF, "Goblin King")
	var gob := Play.put(e, db, 1, BF, "Goblin Piker")
	assert_eq(e.power_of(gob), 3)
	_aura(e, "Darksteel Mutation", king)
	assert_eq(_line(e, king), "Artifact Creature — Insect")
	assert_eq([e.power_of(king), e.toughness_of(king)], [0, 1])
	assert_true(e.has_keyword(king, "Indestructible"), "it has what the Aura gives")
	assert_eq(e.power_of(gob), 2, "no bonus from an Insect")
	assert_true(king.colors_now().has("R"), "still red")


func test_a_land_that_is_a_creature_is_still_a_land() -> void:
	var e := Play.new_game(db)
	var i := Play.put(e, db, 0, BF, "Island")
	_aura(e, "Wind Zendikon", i)
	assert_true(e.is_creature_now(i))
	assert_true(e.layers.is_land(e.state, i))
	assert_true(e.has_keyword(i, "Flying"))
	assert_true(i.colors_now().has("U"))
	assert_eq(_makes(e, i), "U")
	## it was a creature when it died
	Play.put(e, db, 0, BF, "Blood Artist")
	var s := Play.put(e, db, 1, HAND, "Murder")
	Play.lands(e, db, 1, "Swamp", 3)
	e.priority.give(e.state, 1)
	assert_true(Play.cast(e, 1, s, [i.object_id]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 41, "Blood Artist saw a creature die")
	assert_eq(Play.count_in(e, HAND, 0, "Island"), 1, "and the land came back to hand")


func test_artifacts_as_creatures() -> void:
	var e := Play.new_game(db)
	var r := Play.put(e, db, 0, BF, "Sol Ring")
	assert_false(e.is_creature_now(r))
	Play.put(e, db, 0, BF, "March of the Machines")
	assert_eq([e.power_of(r), e.toughness_of(r)], [1, 1], "its mana value")
	_aura(e, "Ensoul Artifact", r)
	assert_eq([e.power_of(r), e.toughness_of(r)], [5, 5], "the newer one sets it (CR 613.7)")
	assert_eq(_makes(e, r), "C", "it still makes mana")


func test_all_creatures_are_black() -> void:
	var e := Play.new_game(db)
	var b := Play.put(e, db, 1, BF, "Grizzly Bears")
	var s := Play.put(e, db, 0, HAND, "Doom Blade")
	Play.lands(e, db, 0, "Swamp", 2)
	Play.put(e, db, 0, BF, "Darkest Hour")
	assert_eq(b.colors_now(), PackedStringArray(["B"]))
	assert_false(Play.cast(e, 0, s, [b.object_id]).ok, "no nonblack creature to destroy")


func test_every_creature_type() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Goblin King")
	var b := Play.put(e, db, 0, BF, "Grizzly Bears")
	var h := Play.put(e, db, 0, HAND, "Craw Wurm")
	var theirs := Play.put(e, db, 1, BF, "Craw Wurm")
	assert_eq(e.power_of(b), 2)
	Play.put(e, db, 0, BF, "Maskwood Nexus")
	assert_eq(e.power_of(b), 3, "the bear is a Goblin too")
	assert_eq(e.power_of(theirs), 6, "not the opponent's")
	assert_true(Query._matches(h, null, {"subtype": "Elf"}), "and so is the card in hand")


func test_the_chosen_type() -> void:
	var e := Play.new_game(db)
	var c := Play.put(e, db, 0, BF, "Conspiracy")
	c.chosen_type = "Goblin"
	Play.put(e, db, 0, BF, "Goblin King")
	var b := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_eq(_line(e, b), "Creature — Goblin", "a Goblin and no longer a Bear")
	assert_eq(e.power_of(b), 3)


func test_nonland_permanents_are_legendary() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Island")
	Play.put(e, db, 0, BF, "Island")
	Play.put(e, db, 1, BF, "Leyline of Singularity")
	e.sba.check(e)
	assert_eq(str(e.state.awaiting.get("type", "")), "legend", "two legendary Bears: one has to go")
	assert_eq((e.state.awaiting["object_ids"] as Array).size(), 2)
	assert_eq(Play.count_in(e, BF, 0, "Island"), 2, "lands aren't legendary")


func test_humility_and_a_lord() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Goblin King")
	var g := Play.put(e, db, 0, BF, "Goblin Piker")
	var a := Play.put(e, db, 1, BF, "Serra Angel")
	Play.put(e, db, 1, BF, "Humility")
	assert_eq([e.power_of(g), e.toughness_of(g)], [1, 1], "no bonus")
	assert_eq([e.power_of(a), e.toughness_of(a)], [1, 1])
	assert_false(e.has_keyword(a, "Flying"))
	a.counters["+1/+1"] = 2
	assert_eq(e.power_of(a), 3, "counters still count (CR 613.4c)")


func test_an_enchantment_wakes_up() -> void:
	var e := Play.new_game(db)
	var o := Play.put(e, db, 1, BF, "Opal Gargoyle")
	var b := Play.put(e, db, 0, HAND, "Grizzly Bears")
	Play.lands(e, db, 0, "Forest", 2)
	assert_true(Play.cast(e, 0, b).ok)
	Play.resolve(e)
	assert_true(e.is_creature_now(o))
	assert_false(_line(e, o).contains("Enchantment"), "no longer an enchantment")
	assert_eq([e.power_of(o), e.toughness_of(o)], [2, 2])
	assert_true(e.has_keyword(o, "Flying"))


func test_a_spell_that_was_made_black_stays_black() -> void:
	var e := Play.new_game(db)
	var b := Play.put(e, db, 0, HAND, "Grizzly Bears")
	var l := Play.put(e, db, 0, HAND, "Deathlace")
	Play.lands(e, db, 0, "Forest", 2)
	Play.lands(e, db, 0, "Swamp", 1)
	assert_true(Play.cast(e, 0, b).ok)
	var sid: int = (e.state.stack as MagicStack).entries[0].stack_id
	assert_true(Play.cast(e, 0, l, [TargetingManager.STACK_ID_BASE + sid]).ok)
	Play.resolve(e)
	var bear := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_ne(bear, null)
	assert_eq(bear.colors_now(), PackedStringArray(["B"]), "the permanent the spell became (CR 400.7a)")


func test_oko_makes_an_elk() -> void:
	var e := Play.new_game(db)
	var o := Play.put(e, db, 0, BF, "Oko, Thief of Crowns")
	o.counters["loyalty"] = 4
	var a := Play.put(e, db, 1, BF, "Serra Angel")
	assert_true(Play.activate(e, 0, o, _ab(e, o, "green Elk"), [a.object_id]).ok)
	Play.resolve(e)
	assert_eq(_line(e, a), "Creature — Elk")
	assert_eq([e.power_of(a), e.toughness_of(a)], [3, 3])
	assert_eq(a.colors_now(), PackedStringArray(["G"]))
	assert_false(e.has_keyword(a, "Flying"))


func test_gideon_is_a_creature_and_a_planeswalker() -> void:
	var e := Play.new_game(db)
	var g := Play.put(e, db, 0, BF, "Gideon Jura")
	g.counters["loyalty"] = 6
	assert_true(Play.activate(e, 0, g, _ab(e, g, "6/6"), []).ok)
	Play.resolve(e)
	assert_true(e.is_creature_now(g))
	assert_true(e.is_planeswalker_now(g))
	assert_eq(e.power_of(g), 6)
	var bolt := Play.put(e, db, 1, HAND, "Lightning Bolt")
	Play.lands(e, db, 1, "Mountain", 1)
	e.priority.give(e.state, 1)
	assert_true(Play.cast(e, 1, bolt, [g.object_id]).ok)
	Play.resolve(e)
	assert_eq(int(g.counters.get("loyalty", 0)), 6, "all damage to him is prevented")
	assert_eq(g.damage_marked, 0)


func test_polymorphists_jest() -> void:
	var e := Play.new_game(db)
	var k := Play.put(e, db, 1, BF, "Goblin King")
	var g := Play.put(e, db, 1, BF, "Goblin Piker")
	var mine := Play.put(e, db, 0, BF, "Serra Angel")
	var s := Play.put(e, db, 0, HAND, "Polymorphist's Jest")
	Play.lands(e, db, 0, "Island", 3)
	assert_true(Play.cast(e, 0, s, [TargetingManager.encode_player(1)]).ok)
	Play.resolve(e)
	for o in [k, g]:
		assert_eq([e.power_of(o), e.toughness_of(o)], [1, 1])
		assert_eq(_line(e, o), "Creature — Frog")
		assert_eq((o as GameObject).colors_now(), PackedStringArray(["U"]))
	assert_eq(e.power_of(mine), 4)


func test_opalescence_and_humility_dont_loop() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Opalescence")
	var h := Play.put(e, db, 0, BF, "Humility")
	var b := Play.put(e, db, 0, BF, "Craw Wurm")
	assert_true(e.is_creature_now(h), "Humility is a creature")
	assert_eq([e.power_of(h), e.toughness_of(h)], [1, 1], "newer than Opalescence, so its own 1/1 counts last")
	assert_eq([e.power_of(b), e.toughness_of(b)], [1, 1])


func test_the_chosen_color_everywhere() -> void:
	var e := Play.new_game(db)
	var p := Play.put(e, db, 0, BF, "Painter's Servant")
	p.chosen_color = "U"
	var b := Play.put(e, db, 1, BF, "Grizzly Bears")
	var h := Play.put(e, db, 1, HAND, "Mountain")
	assert_true(b.colors_now().has("U") and b.colors_now().has("G"), "blue in addition to green")
	assert_true(h.colors_now().has("U"), "cards in hand too")


func test_wakes_up_for_a_turn() -> void:
	var e := Play.new_game(db)
	var g := Play.put(e, db, 0, BF, "Halcyon Glaze")
	var b := Play.put(e, db, 0, HAND, "Grizzly Bears")
	Play.lands(e, db, 0, "Forest", 2)
	assert_true(Play.cast(e, 0, b).ok)
	Play.resolve(e)
	assert_true(e.is_creature_now(g))
	assert_contains(_line(e, g), "Enchantment")
	e.layers.clear_until_eot(e.state)
	assert_false(e.is_creature_now(g))


func test_threshold_abilities() -> void:
	var e := Play.new_game(db)
	var w := Play.put(e, db, 0, BF, "Treacherous Werewolf")
	var n := Play.put(e, db, 0, BF, "Possessed Nomad")
	assert_eq(e.power_of(w), 2)
	assert_eq(_ab(e, n, "Destroy target white"), null)
	for i in 7:
		Play.put(e, db, 0, GY, "Island")
	assert_eq(e.power_of(w), 4)
	assert_eq(n.colors_now(), PackedStringArray(["B"]))
	assert_ne(_ab(e, n, "Destroy target white"), null)
	## (it had the ability as it died, CR 603.10a)
	e.state.zones.move(w.object_id, GY, 0)
	e.process_zone_events()
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 36)
	var s := Play.put(e, db, 0, HAND, "Cephalid Sage")
	Play.lands(e, db, 0, "Island", 4)
	var had := Play.hand(e, 0)
	assert_true(Play.cast(e, 0, s).ok)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), had, "the Sage is cast, three drawn, two discarded")


func test_a_creature_without_abilities_dies_quietly() -> void:
	var e := Play.new_game(db)
	var a := Play.put(e, db, 0, BF, "Blood Artist")
	_aura(e, "Lignify", a, 1)
	e.state.zones.move(a.object_id, GY, 0)
	e.process_zone_events()
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 40, "it had lost its ability (CR 603.10a)")


func test_enduring_vitality_comes_back_once() -> void:
	var e := Play.new_game(db)
	var v := Play.put(e, db, 0, BF, "Enduring Vitality")
	e.state.zones.move(v.object_id, GY, 0)
	e.process_zone_events()
	Play.resolve(e)
	var back := Play.on_battlefield(e, 0, "Enduring Vitality")
	assert_ne(back, null)
	assert_false(e.is_creature_now(back), "an enchantment now")
	e.state.zones.move(back.object_id, GY, 0)
	e.process_zone_events()
	Play.resolve(e)
	assert_eq(Play.on_battlefield(e, 0, "Enduring Vitality"), null, "it wasn't a creature this time")


func test_nightcreep() -> void:
	var e := Play.new_game(db)
	var b := Play.put(e, db, 1, BF, "Grizzly Bears")
	var t := Play.put(e, db, 1, BF, "Tundra")
	var s := Play.put(e, db, 0, HAND, "Nightcreep")
	Play.lands(e, db, 0, "Swamp", 2)
	assert_true(Play.cast(e, 0, s).ok)
	Play.resolve(e)
	assert_eq(b.colors_now(), PackedStringArray(["B"]))
	assert_eq(_makes(e, t), "B")
	e.layers.clear_until_eot(e.state)
	assert_eq(_makes(e, t), "UW", "both halves end with the turn")
	assert_eq(b.colors_now(), PackedStringArray(["G"]))


func test_losing_creature_types() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 1, BF, "Goblin King")
	var g := Play.put(e, db, 1, BF, "Goblin Piker")
	var c := Play.put(e, db, 0, BF, "Amoeboid Changeling")
	c.summoned_this_turn = false
	assert_eq(e.power_of(g), 3)
	assert_true(Play.activate(e, 0, c, _ab(e, c, "loses all creature types"), [g.object_id]).ok)
	Play.resolve(e)
	assert_eq(e.power_of(g), 2, "not a Goblin")
	assert_eq(_line(e, g), "Creature")


func test_the_color_of_your_choice() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	var b := Play.put(e, db, 1, BF, "Grizzly Bears")
	var s := Play.put(e, db, 0, BF, "Blind Seer")
	Play.lands(e, db, 0, "Island", 2)
	assert_true(Play.activate(e, 0, s, _ab(e, s, "color of your choice"), [b.object_id]).ok)
	Play.resolve(e, func(_d: Variant) -> Variant: return "R")
	assert_eq(b.colors_now(), PackedStringArray(["R"]))


func test_a_changeling_keeps_or_loses_its_types() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Goblin King")
	var c := Play.put(e, db, 0, BF, "Changeling Outcast")
	assert_eq(e.power_of(c), 2, "a Goblin among others")
	var l := _aura(e, "Lignify", c)
	assert_eq([e.power_of(c), e.toughness_of(c)], [0, 4], "only a Treefolk now")
	e.state.zones.move(l.object_id, GY, 0)
	Play.put(e, db, 1, BF, "Humility")
	assert_true(Query._matches(c, null, {"subtype": "Goblin"}), "without abilities it's still every type (CR 613.6)")
