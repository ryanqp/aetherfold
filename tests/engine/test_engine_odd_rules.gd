@tool
extends McpTestSuite
## Spree and Tiered spells (CR 702.172, 702.183) and the one-off rules RareWords reads, on the cards that have them.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Three Steps Ahead", "Trash the Town", "Fire Magic", "Thunder Magic", "Ice Magic", "Restoration Magic", "Rush of Dread", "Phantom Interference",
	"Pestilent Spirit", "Maha, Its Feathers Night", "Vectis Gloves", "Captive Audience", "Lich", "Dark Matter Manipulator", "Dion, Bahamut's Dominant",
	"Cursed Rack", "Konda's Banner", "The Sackville-Bagginses", "Champion of Stray Souls", "Phyrexian Furnace", "Pit Spawn", "Contaminated Drink",
	"Hazardous Conditions", "Blood Curdle", "Scroll of Fate", "Ant-Man's Army", "Fatal Attraction", "Blast-Furnace Hellkite", "Oversoul of Dusk",
	"Wall of Corpses", "Retract", "Abby, Merciless Soldier", "Hurkyl's Recall", "Field of Dreams", "Ghirapur Orrery", "Exploration"]
const BODIES := ["Druid Class", "Brightling", "Radiant Scrollwielder", "Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Swamp", "Shock",
	"Lightning Bolt", "Serra Angel", "Darksteel Citadel", "Bonesplitter", "Ornithopter", "Colossal Dreadmaw", "Isamaru, Hound of Konda", "Alpine Watchdog",
	"Healing Salve", "Smuggler's Copter", "Fleecemane Lion"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1

var db


func suite_name() -> String:
	return "engine_odd_rules"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


func _untapped(e: RulesEngine, pid: int) -> int:
	return Array(e.state.zones.get_zone(BF).object_ids).filter(func(i: int) -> bool:
		var o: GameObject = e.state.objects.get(i)
		return o.controller_id == pid and (o.definition as CardDefinition).is_land() and not o.tapped).size()


# --- Spree and Tiered ----------------------------------------------------------------------------------------------------------------------

func test_spree_pays_for_each_mode() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 6)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var steps := Play.put(e, db, 0, HAND, "Three Steps Ahead")
	var before := Play.hand(e, 0)
	var r := Play.cast(e, 0, steps, [bears.object_id], {"modes": [1, 2]})
	assert_true(r.ok, r.error)
	assert_eq(_untapped(e, 0), 0, "{U} + {3} + {2}")
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Grizzly Bears"), 2, "a copy of the Bears")
	assert_eq(Play.hand(e, 0), before - 1 + 2 - 1, "drew two, discarded one")


func test_spree_one_mode() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 5)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Trash the Town"), [bears.object_id], {"modes": [1]})
	assert_true(r.ok, r.error)
	assert_eq(_untapped(e, 0), 3, "{G} + {1}")
	Play.resolve(e)
	assert_true(e.has_keyword(bears, "Trample"), "trample")
	assert_eq(int(bears.counters.get("+1/+1", 0)), 0, "no counters: that mode wasn't paid for")


func test_spree_needs_a_mode() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Forest", 1)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Trash the Town"), [bears.object_id])
	assert_eq(e.state.stack.size(), 0, "{G} alone isn't enough")


func test_tiered_takes_one_mode() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Fire Magic"), [], {"modes": [1]})
	assert_true(r.ok, r.error)
	assert_eq(_untapped(e, 0), 0, "{R} + {2}")
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") == null, "2 damage kills the Bears")
	assert_eq(giant.damage_marked, 2, "and only 2 to the Giant")


func test_tiered_cheapest_mode_by_default() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Fire Magic"))
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(giant.damage_marked, 1, "Fire — {0}")


# --- Spells with keywords ------------------------------------------------------------------------------------------------------------------

func test_spells_with_lifelink() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	Play.lands(e, db, 1, "Mountain", 1)
	Play.put(e, db, 0, BF, "Radiant Scrollwielder")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [FACE])
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 37, "the Bolt")
	assert_eq(Play.life(e, 0), 43, "lifelink")


func test_spells_with_deathtouch() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	Play.put(e, db, 0, BF, "Pestilent Spirit")
	var maw := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [maw.object_id])
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 1, "Colossal Dreadmaw") == null, "2 deathtouch damage")


# --- Statics -------------------------------------------------------------------------------------------------------------------------------

func test_base_toughness_only() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Maha, Its Feathers Night")
	var mine := Play.put(e, db, 0, BF, "Hill Giant")
	var theirs := Play.put(e, db, 1, BF, "Hill Giant")
	assert_eq([e.power_of(theirs), e._toughness_of(theirs)], [3, 1], "base toughness 1, power as printed")
	assert_eq([e.power_of(mine), e._toughness_of(mine)], [3, 3], "yours are left alone")


func test_artifact_landwalk() -> void:
	var e := Play.new_game(db)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	var gloves := Play.put(e, db, 0, BF, "Vectis Gloves")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	gloves.attached_to = bears.object_id
	assert_eq(e.power_of(bears), 4, "+2/+0")
	assert_true(Play.combat(e, [bears], {bears: giant}, EngineEnums.Step.COMBAT_DAMAGE) == "", "no artifact land: it can be blocked")
	var e2 := Play.new_game(db)
	var b2 := Play.put(e2, db, 0, BF, "Grizzly Bears")
	Play.put(e2, db, 0, BF, "Vectis Gloves").attached_to = b2.object_id
	var g2 := Play.put(e2, db, 1, BF, "Hill Giant")
	Play.put(e2, db, 1, BF, "Darksteel Citadel")
	assert_true(Play.combat(e2, [b2], {b2: g2}, EngineEnums.Step.COMBAT_DAMAGE) != "", "an artifact land: it can't")


func test_for_every_seven_cards() -> void:
	var e := Play.new_game(db)
	var human := Play.put(e, db, 0, BF, "Dark Matter Manipulator")
	Play.resolve(e)
	var have: int = e.state.zones.get_zone(GRAVEYARD, 0).object_ids.size()
	assert_eq([have, e.power_of(human)], [3, 1], "three cards: nothing yet")
	for i in 11:
		Play.put(e, db, 0, GRAVEYARD, "Island")
	assert_eq(e.power_of(human), 5, "fourteen cards: +4/+0")


func test_itself_and_the_others() -> void:
	var e := Play.new_game(db)
	var dion := Play.put(e, db, 0, BF, "Dion, Bahamut's Dominant")
	Play.resolve(e)
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_true(e.has_keyword(dion, "Flying"), "Dion")
	assert_false(e.has_keyword(bears, "Flying"), "not a Knight")
	var knight: GameObject = null
	for i in e.state.zones.get_zone(BF).object_ids:
		if (e.state.objects.get(i) as GameObject).is_token:
			knight = e.state.objects.get(i)
	assert_true(knight != null and e.has_keyword(knight, "Flying"), "the Knight token")
	e.state.active_player_id = 1
	assert_false(e.has_keyword(dion, "Flying"), "only during your turn")


func test_extra_land_waits_for_its_level() -> void:
	var e := Play.new_game(db)
	var cls := Play.put(e, db, 0, BF, "Druid Class")
	assert_eq(e.extra_land_drops(0), 0, "level 1")
	cls.counters["level"] = 1
	assert_eq(e.extra_land_drops(0), 1, "level 2")
	assert_eq(e.extra_land_drops(1), 0, "not the opponent")
	Play.put(e, db, 0, BF, "Exploration")
	assert_eq(e.extra_land_drops(0), 2, "they add up")
	Play.put(e, db, 1, BF, "Ghirapur Orrery")
	assert_eq([e.extra_land_drops(0), e.extra_land_drops(1)], [3, 1], "each player")


func test_the_chosen_players_hand_size() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Cursed Rack")
	Play.resolve(e)
	assert_eq([e.max_hand_size(0), e.max_hand_size(1)], [7, 4], "the opponent it chose")


func test_sharing_a_color() -> void:
	var e := Play.new_game(db)
	var dog := Play.put(e, db, 0, BF, "Isamaru, Hound of Konda")
	var angel := Play.put(e, db, 0, BF, "Serra Angel")
	var watch := Play.put(e, db, 0, BF, "Alpine Watchdog")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 0, BF, "Konda's Banner").attached_to = dog.object_id
	assert_eq(e.power_of(angel), 5, "white")
	assert_eq(e.power_of(watch), 4, "white, and a Dog too")
	assert_eq(e.power_of(bears), 2, "green Bear")
	assert_eq(e.power_of(dog), 4, "it shares both with itself")


func test_attackers_of_your_opponents() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Blast-Furnace Hellkite")
	var bears := Play.put(e, db, 0, BF, "Grizzly Bears")
	assert_false(e.has_keyword(bears, "Double strike"), "not attacking")
	assert_eq(Play.combat(e, [bears]), "")
	assert_eq(Play.life(e, 1), 36, "2 damage twice")


func test_everyones_top_card() -> void:
	var e := Play.new_game(db)
	assert_true(TableView._revealed_top(e, 1, null).is_empty(), "hidden")
	Play.put(e, db, 0, BF, "Field of Dreams")
	assert_false(TableView._revealed_top(e, 1, null).is_empty(), "the rival's top card shows")
	assert_true(TableView._top_is_public(e, 0), "and yours")


func test_protection_from_three_colors() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	var soul := Play.put(e, db, 1, BF, "Oversoul of Dusk")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [soul.object_id])
	assert_eq(e.state.stack.size(), 0, "red can't target it")


# --- Entering, leaving, life ---------------------------------------------------------------------------------------------------------------

func test_enters_under_an_opponent() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 6)
	Play.lands(e, db, 0, "Mountain", 1)
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Captive Audience"))
	Play.resolve(e)
	var cage := Play.on_battlefield(e, 1, "Captive Audience")
	assert_true(cage != null, "the opponent controls it")
	assert_eq(cage.owner_id if cage != null else -1, 0, "you still own it")


func test_abby_leaves_you_the_tokens() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 2)
	Play.lands(e, db, 0, "Forest", 1)
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Abby, Merciless Soldier"))
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 3, "three mana, three tokens")
	assert_true(Play.on_battlefield(e, 1, "Abby, Merciless Soldier") != null, "Abby goes to the opponent")


func test_lich_draws_instead() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 4)
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lich"))
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 0, "all of it")
	assert_false(e.state.players[0].lost, "and you don't lose")
	var before := Play.hand(e, 0)
	e.gain_life(0, 3)
	assert_eq([Play.life(e, 0), Play.hand(e, 0)], [0, before + 3], "three cards, no life")


func test_owners_get_their_artifacts() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 3)
	Play.put(e, db, 1, BF, "Bonesplitter")
	Play.put(e, db, 0, BF, "Ornithopter")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Hurkyl's Recall"), [FACE])
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 1, "Bonesplitter"), 1, "the target's")
	assert_true(Play.on_battlefield(e, 0, "Ornithopter") != null, "yours stay")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Retract"))
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Ornithopter"), 1, "Retract")


func test_sacrificing_a_token() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "The Sackville-Bagginses")
	Play.resolve(e, func(_d: Variant) -> Variant: return false)
	Play.put(e, db, 0, BF, "Ant-Man's Army")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1, "a Food or a Treasure")
	for i in Array(e.state.zones.get_zone(BF).object_ids):
		if (e.state.objects.get(i) as GameObject).is_token:
			e.state.zones.sacrifice(i)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39, "1 life for the token")
	e.state.zones.sacrifice(Play.on_battlefield(e, 0, "Ant-Man's Army").object_id)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39, "nothing for a card")


func test_from_graveyard_to_the_top() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 7)
	var champ := Play.put(e, db, 0, GRAVEYARD, "Champion of Stray Souls")
	var ab := Play.ability(champ, &"ACTIVATED", 1)
	var r := Play.activate(e, 0, champ, ab)
	assert_true(r.ok, r.error)
	Play.resolve(e)
	var top: GameObject = e.state.objects.get(e.state.zones.get_zone(LIBRARY, 0).object_ids[0])
	assert_eq((top.definition as CardDefinition).name, "Champion of Stray Souls", "on top")


func test_the_bottom_of_a_graveyard() -> void:
	var e := Play.new_game(db)
	var oven := Play.put(e, db, 0, BF, "Phyrexian Furnace")
	Play.put(e, db, 1, GRAVEYARD, "Hill Giant")
	Play.put(e, db, 1, GRAVEYARD, "Shock")
	assert_true(Play.activate(e, 0, oven, Play.ability(oven), [FACE]).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, EXILE, 1, "Hill Giant"), 1, "the first one that went there")
	assert_eq(Play.count_in(e, GRAVEYARD, 1, "Shock"), 1, "the newer one stays")


func test_exiles_what_it_damages() -> void:
	var e := Play.new_game(db)
	var spawn := Play.put(e, db, 0, BF, "Pit Spawn")
	var maw := Play.put(e, db, 1, BF, "Colossal Dreadmaw")
	maw.counters["+1/+1"] = 3
	assert_eq(Play.combat(e, [spawn], {spawn: maw}), "")
	assert_eq(Play.count_in(e, EXILE, 1, "Colossal Dreadmaw"), 1, "a 9/9 that lived through 6 damage")


func test_half_x_rounded_up() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 3)
	Play.lands(e, db, 0, "Swamp", 2)
	var before := Play.hand(e, 0)
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Contaminated Drink"), [], {"x": 3})
	assert_true(r.ok, r.error)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), before + 3, "three cards")
	assert_eq(e.state.players[0].rad, 2, "half of 3, rounded up")


func test_creatures_without_counters() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 3)
	Play.lands(e, db, 0, "Forest", 1)
	Play.put(e, db, 0, BF, "Hill Giant").counters["+1/+1"] = 1
	Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Hazardous Conditions"))
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 1, "Grizzly Bears") == null, "-2/-2")
	assert_eq(e.power_of(Play.on_battlefield(e, 0, "Hill Giant")), 4, "it has a counter on it")


func test_a_keyword_counter_on_your_creature() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 4)
	var mine := Play.put(e, db, 0, BF, "Hill Giant")
	var theirs := Play.put(e, db, 1, BF, "Grizzly Bears")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Blood Curdle"), [theirs.object_id])
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 1, "Grizzly Bears") == null, "destroyed")
	assert_true(e.has_keyword(mine, "Menace"), "a menace counter")


func test_manifesting_from_the_hand() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	var scroll := Play.put(e, db, 0, BF, "Scroll of Fate")
	var angel := Play.put(e, db, 0, HAND, "Serra Angel")
	assert_true(Play.activate(e, 0, scroll, Play.ability(scroll)).ok)
	Play.resolve(e, func(_d: Variant) -> Variant: return angel.object_id)
	assert_eq(Play.count_in(e, HAND, 0, "Serra Angel"), 0, "it left the hand")
	var down: Array = Array(e.state.zones.get_zone(BF).object_ids).filter(func(i: int) -> bool: return (e.state.objects.get(i) as GameObject).face_down)
	assert_eq(down.size(), 1, "face down")
	assert_eq(e.power_of(e.state.objects.get(down[0])), 2, "a 2/2")


func test_aura_burns_its_host() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Fatal Attraction"), [giant.object_id])
	Play.resolve(e)
	assert_eq(giant.damage_marked, 2, "2 damage as it enters")


func test_one_or_the_other() -> void:
	var e := Play.new_game(db)
	e.interactive_seats = [0]
	Play.lands(e, db, 0, "Plains", 1)
	var bright := Play.put(e, db, 0, BF, "Brightling")
	var ab: Ability = null
	for a in e.layers.abilities_for(e.state, bright):
		if a is Ability and str((a as Ability).text).contains("+1/-1"):
			ab = a
	if ab == null:
		ab = Play.ability(bright, &"ACTIVATED", 3)
	assert_true(Play.activate(e, 0, bright, ab).ok)
	Play.resolve(e, func(_d: Variant) -> Variant: return 1)
	assert_eq([e.power_of(bright), e._toughness_of(bright)], [2, 4], "-1/+1 was picked")
