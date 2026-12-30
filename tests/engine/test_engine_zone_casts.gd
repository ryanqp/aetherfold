@tool
extends McpTestSuite

## Playing cards from the graveyard and off the top of the library because something lets you (CR 601.3b, 305.1; ZoneWords reads it, ZoneCasts
## does it), with real cards.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const ZoneCasts := preload("res://engine/costs/zone_casts.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const GY := EngineEnums.ZoneId.GRAVEYARD
const LIB := EngineEnums.ZoneId.LIBRARY
const EXILE := EngineEnums.ZoneId.EXILE

const CARDS := ["Lurrus of the Dream-Den", "Bolas's Citadel", "Muldrotha, the Gravetide", "Serra Paragon", "Yawgmoth's Will", "Realmwalker", "Thundermane Dragon",
	"Falco Spara, Pactweaver", "Galea, Kindler of Hope", "Hazezon, Shaper of Sand", "Mystic Forge", "Into the Pit", "Raul, Trouble Shooter", "Kagha, Shadow Archdruid",
	"Danitha, New Benalia's Light", "Gisa and Geralf", "Magus of the Will", "Kethis, the Hidden Hand", "Abandoned Sarcophagus", "Rivaz of the Claw", "Kotis, Sibsig Champion",
	"Vengevine", "Venerable Warsinger", "Pyromancer Ascension", "Isu the Abominable", "Zenith Flare", "Vile Manifestation", "Sacred Excavation", "Fell Shepherd",
	"Squirming Emergence", "Krile Baldesion", "Renewed Faith", "Shivan Dragon", "Snow-Covered Forest"]
const BODIES := ["Grizzly Bears", "Island", "Mountain", "Forest", "Swamp", "Plains", "Hill Giant", "Walking Corpse", "Shock", "Lightning Bolt", "Sol Ring", "Leonin Scimitar",
	"Desert", "Craw Wurm", "Angel's Mercy", "Ornithopter", "Isamaru, Hound of Konda"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_zone_casts"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _game(mine: Array = [], yard: Array = []) -> RulesEngine:
	var e := Play.new_game(db)
	for n in mine:
		Play.put(e, db, 0, BF, n)
	Play.resolve(e)
	for n in yard:
		Play.put(e, db, 0, GY, n)
	return e


func _in(e: RulesEngine, zone: int, card_name: String) -> GameObject:
	for id in (e.state.zones.get_zone(zone, 0) as Zone).object_ids:
		var o: GameObject = e.state.objects[id]
		if (o.definition as CardDefinition).name == card_name:
			return o
	return null


## Puts a card on top of the library.
func _top(e: RulesEngine, card_name: String) -> GameObject:
	var o := Play.put(e, db, 0, LIB, card_name)
	var ids: Array = (e.state.zones.get_zone(LIB, 0) as Zone).object_ids
	ids.erase(o.object_id)
	ids.push_front(o.object_id)
	return o


## The way a permission gives to cast it, {} when there's none (as the table's menu lists them).
func _way(e: RulesEngine, obj: GameObject) -> Dictionary:
	for o in e.kw.affordable_options(0, obj):
		if ((o as Dictionary)["extra"] as Dictionary).get("own_idx") is String:
			return (o as Dictionary)["extra"]
	return {}


func _cast(e: RulesEngine, obj: GameObject, targets: Array = [], answer: Callable = Callable()) -> String:
	var way := _way(e, obj)
	if way.is_empty():
		return "no way to cast it"
	var r := Play.cast(e, 0, obj, targets, way.duplicate())
	if not r.ok:
		return "refused: %s" % r.error
	if e.state.mode == EngineEnums.EngineMode.PAYING_COSTS:
		return "not paid"
	Play.resolve(e, answer)
	return ""


func _land(e: RulesEngine, obj: GameObject) -> bool:
	var ok: bool = e.submit(Fixtures.play_land(0, obj.object_id)).ok
	Play.resolve(e)
	return ok


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


func test_lurrus_once_each_turn() -> void:
	var e := _game(["Lurrus of the Dream-Den"], ["Grizzly Bears", "Walking Corpse", "Hill Giant", "Shock"])
	Play.lands(e, db, 0, "Forest", 4)
	Play.lands(e, db, 0, "Swamp", 4)
	assert_true(_way(e, _in(e, GY, "Hill Giant")).is_empty(), "mana value 4 is too much")
	assert_true(_way(e, _in(e, GY, "Shock")).is_empty(), "not a permanent spell")
	assert_eq(_cast(e, _in(e, GY, "Grizzly Bears")), "")
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null)
	assert_true(_way(e, _in(e, GY, "Walking Corpse")).is_empty(), "only once a turn")


func test_citadel_pays_life() -> void:
	var e := _game(["Bolas's Citadel"])
	var giant := _top(e, "Hill Giant")
	var life := Play.life(e, 0)
	assert_eq(_cast(e, giant), "")
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null)
	assert_eq(Play.life(e, 0), life - 4, "its mana value in life, no mana")
	var under := _in(e, LIB, "Island")
	assert_true(_land(e, under), "a land from the top")
	assert_eq(Play.life(e, 0), life - 4)


func test_citadel_only_the_top_card() -> void:
	var e := _game(["Bolas's Citadel"])
	var bears := _top(e, "Grizzly Bears")
	_top(e, "Hill Giant")
	assert_true(_way(e, bears).is_empty())


func test_muldrotha_one_of_each_type() -> void:
	var e := _game(["Muldrotha, the Gravetide"], ["Ornithopter", "Sol Ring", "Leonin Scimitar", "Grizzly Bears", "Walking Corpse", "Forest", "Island"])
	Play.lands(e, db, 0, "Forest", 6)
	Play.lands(e, db, 0, "Swamp", 4)
	assert_true(_land(e, _in(e, GY, "Forest")))
	assert_eq(_cast(e, _in(e, GY, "Ornithopter")), "")
	assert_eq(_cast(e, _in(e, GY, "Grizzly Bears")), "", "one was the artifact, the other is the creature")
	assert_true(_way(e, _in(e, GY, "Walking Corpse")).is_empty(), "a second creature spell")
	assert_true(_way(e, _in(e, GY, "Sol Ring")).is_empty(), "a second artifact spell")


func test_serra_paragon_gives_the_card_an_ability() -> void:
	var e := _game(["Serra Paragon"], ["Grizzly Bears", "Plains"])
	Play.lands(e, db, 0, "Forest", 3)
	assert_eq(_cast(e, _in(e, GY, "Grizzly Bears")), "")
	assert_false(_land(e, _in(e, GY, "Plains")), "a land or a spell, once")
	var life := Play.life(e, 0)
	e.state.zones.sacrifice(Play.on_battlefield(e, 0, "Grizzly Bears").object_id)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), life + 2)
	assert_eq(Play.count_in(e, EXILE, 0, "Grizzly Bears"), 1)


func test_serra_paragon_land() -> void:
	var e := _game(["Serra Paragon"], ["Plains"])
	assert_true(_land(e, _in(e, GY, "Plains")))
	var life := Play.life(e, 0)
	e.state.zones.sacrifice(Play.on_battlefield(e, 0, "Plains").object_id)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), life + 2)
	assert_eq(Play.count_in(e, EXILE, 0, "Plains"), 1)


func test_yawgmoths_will_for_a_turn() -> void:
	var e := _game([], ["Lightning Bolt", "Grizzly Bears", "Mountain"])
	Play.lands(e, db, 0, "Swamp", 3)
	Play.lands(e, db, 0, "Mountain", 1)
	Play.lands(e, db, 0, "Forest", 2)
	assert_true(_way(e, _in(e, GY, "Lightning Bolt")).is_empty())
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Yawgmoth's Will")).ok)
	Play.resolve(e)
	assert_true(_land(e, _in(e, GY, "Mountain")))
	var life := Play.life(e, 1)
	assert_eq(_cast(e, _in(e, GY, "Lightning Bolt"), [TargetingManager.PLAYER_ID_BASE + 1]), "")
	assert_eq(Play.life(e, 1), life - 3)
	assert_eq(Play.count_in(e, EXILE, 0, "Lightning Bolt"), 1, "exiled instead of the graveyard")
	assert_eq(Play.count_in(e, EXILE, 0, "Yawgmoth's Will"), 1, "the Will too")
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_true(_in(e, GY, "Grizzly Bears") != null)
	assert_true(ZoneCasts.all(e, 0).is_empty(), "until end of turn")


func test_realmwalker_chosen_type() -> void:
	var e := _game(["Realmwalker"])
	Play.on_battlefield(e, 0, "Realmwalker").chosen_type = "Bear"
	Play.lands(e, db, 0, "Forest", 8)
	var wurm := _top(e, "Craw Wurm")
	assert_true(_way(e, wurm).is_empty())
	assert_eq(_cast(e, _top(e, "Grizzly Bears")), "")


func test_thundermane_gives_haste() -> void:
	var e := _game(["Thundermane Dragon"])
	Play.lands(e, db, 0, "Forest", 6)
	assert_true(_way(e, _top(e, "Grizzly Bears")).is_empty(), "power 2")
	assert_eq(_cast(e, _top(e, "Craw Wurm")), "")
	assert_true(e.has_keyword(Play.on_battlefield(e, 0, "Craw Wurm"), "Haste"))


func test_falco_spara_takes_a_counter() -> void:
	var e := _game(["Falco Spara, Pactweaver"])
	Play.lands(e, db, 0, "Forest", 4)
	var falco := Play.on_battlefield(e, 0, "Falco Spara, Pactweaver")
	e.add_counters(falco, "shield", 1 - int(falco.counters.get("shield", 0)))
	assert_eq(_cast(e, _top(e, "Grizzly Bears")), "")
	assert_eq(int(falco.counters.get("shield", 0)), 0)
	assert_true(_way(e, _top(e, "Grizzly Bears")).is_empty(), "no counter left to take")


func test_galea_attaches_equipment() -> void:
	var e := _game(["Galea, Kindler of Hope"])
	Play.lands(e, db, 0, "Island", 2)
	assert_true(_way(e, _top(e, "Grizzly Bears")).is_empty())
	assert_eq(_cast(e, _top(e, "Leonin Scimitar")), "")
	assert_eq(Play.on_battlefield(e, 0, "Leonin Scimitar").attached_to, Play.on_battlefield(e, 0, "Galea, Kindler of Hope").object_id)


func test_hazezon_desert_lands() -> void:
	var e := _game(["Hazezon, Shaper of Sand"], ["Desert", "Forest"])
	assert_false(_land(e, _in(e, GY, "Forest")))
	assert_true(_land(e, _in(e, GY, "Desert")))
	assert_eq(Play.tokens(e, 0), 2)


func test_mystic_forge_colorless() -> void:
	var e := _game(["Mystic Forge"])
	Play.lands(e, db, 0, "Forest", 4)
	assert_true(_way(e, _top(e, "Grizzly Bears")).is_empty())
	assert_eq(_cast(e, _top(e, "Sol Ring")), "")


func test_into_the_pit_sacrifices() -> void:
	var e := _game(["Into the Pit", "Walking Corpse"])
	Play.lands(e, db, 0, "Forest", 2)
	var way := _way(e, _top(e, "Grizzly Bears"))
	assert_false(way.is_empty())
	way = way.duplicate()
	way["cost_picks"] = {"add0": [Play.on_battlefield(e, 0, "Walking Corpse").object_id]}
	assert_true(Play.cast(e, 0, _in(e, LIB, "Grizzly Bears"), [], way).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 0, "Walking Corpse"), 1)
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null)


func test_raul_only_milled_cards() -> void:
	var e := _game(["Raul, Trouble Shooter"], ["Walking Corpse"])
	Play.lands(e, db, 0, "Forest", 2)
	Play.lands(e, db, 0, "Swamp", 2)
	assert_true(_way(e, _in(e, GY, "Walking Corpse")).is_empty(), "it wasn't milled")
	_top(e, "Grizzly Bears")
	var raul := Play.on_battlefield(e, 0, "Raul, Trouble Shooter")
	raul.summoned_this_turn = false
	assert_true(Play.activate(e, 0, raul, Play.ability(raul)).ok)
	Play.resolve(e)
	assert_eq(_cast(e, _in(e, GY, "Grizzly Bears")), "")


func test_sarcophagus_cycling_cards() -> void:
	var e := _game(["Abandoned Sarcophagus"], ["Renewed Faith", "Shock"])
	Play.lands(e, db, 0, "Plains", 7)
	var life := Play.life(e, 0)
	assert_true(_way(e, _in(e, GY, "Shock")).is_empty())
	assert_eq(_cast(e, _in(e, GY, "Renewed Faith")), "")
	assert_eq(Play.life(e, 0), life + 6)
	assert_eq(Play.count_in(e, EXILE, 0, "Renewed Faith"), 1, "it wasn't cycled, so it's exiled")
	var held := Play.put(e, db, 0, HAND, "Renewed Faith")
	var cycle: Array = e.kw.special_actions(0).filter(func(a: GameAction) -> bool: return a.object_id == held.object_id and str(a.extra.get("special", "")) == "cycle")
	assert_eq(cycle.size(), 1)
	assert_true(e.submit(cycle[0]).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 0, "Renewed Faith"), 1, "cycled: it stays in the graveyard")


func test_rivaz_dragon_is_exiled_when_it_dies() -> void:
	var e := _game(["Rivaz of the Claw"], ["Shivan Dragon", "Grizzly Bears"])
	Play.lands(e, db, 0, "Mountain", 6)
	assert_true(_way(e, _in(e, GY, "Grizzly Bears")).is_empty())
	assert_eq(_cast(e, _in(e, GY, "Shivan Dragon")), "")
	e.state.zones.move(Play.on_battlefield(e, 0, "Shivan Dragon").object_id, GY)
	Play.resolve(e)
	assert_eq(Play.count_in(e, EXILE, 0, "Shivan Dragon"), 1)


func test_kotis_entered_from_a_graveyard() -> void:
	var e := _game(["Kotis, Sibsig Champion"], ["Grizzly Bears", "Shock", "Shock", "Shock"])
	Play.lands(e, db, 0, "Forest", 4)
	var kotis := Play.on_battlefield(e, 0, "Kotis, Sibsig Champion")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Grizzly Bears")).ok)
	Play.resolve(e)
	assert_eq(int(kotis.counters.get("+1/+1", 0)), 0, "cast from the hand")
	assert_eq(_cast(e, _in(e, GY, "Grizzly Bears")), "")
	assert_eq(int(kotis.counters.get("+1/+1", 0)), 2)
	assert_eq(Play.count_in(e, EXILE, 0, "Shock"), 3)


func test_vengevine_second_creature_spell() -> void:
	var e := _game([], ["Vengevine"])
	Play.lands(e, db, 0, "Forest", 4)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Ornithopter")).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Vengevine") == null)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Grizzly Bears")).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Vengevine") != null)


func test_warsinger_returns_by_the_damage() -> void:
	var e := _game(["Venerable Warsinger"], ["Grizzly Bears", "Craw Wurm"])
	var singer := Play.on_battlefield(e, 0, "Venerable Warsinger")
	singer.summoned_this_turn = false
	assert_eq(Play.combat(e, [singer]), "")
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null)
	assert_true(Play.on_battlefield(e, 0, "Craw Wurm") == null, "mana value 6, damage 3")


func test_pyromancer_ascension_same_name() -> void:
	var e := _game(["Pyromancer Ascension"])
	Play.lands(e, db, 0, "Mountain", 3)
	var asc := Play.on_battlefield(e, 0, "Pyromancer Ascension")
	var foe := [TargetingManager.PLAYER_ID_BASE + 1]
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), foe).ok)
	Play.resolve(e)
	assert_eq(int(asc.counters.get("quest", 0)), 0)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), foe).ok)
	Play.resolve(e)
	assert_eq(int(asc.counters.get("quest", 0)), 0, "another name")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), foe).ok)
	Play.resolve(e)
	assert_eq(int(asc.counters.get("quest", 0)), 1)


func test_isu_pays_one_of_three() -> void:
	var e := _game(["Isu the Abominable"])
	Play.lands(e, db, 0, "Forest", 1)
	var isu := Play.on_battlefield(e, 0, "Isu the Abominable")
	Play.put(e, db, 0, BF, "Snow-Covered Forest").tapped = true
	Play.resolve(e)
	assert_eq(int(isu.counters.get("+1/+1", 0)), 1, "paid {G}")


func test_zenith_flare_counts_cycling() -> void:
	var e := _game([], ["Renewed Faith", "Renewed Faith", "Shock"])
	Play.lands(e, db, 0, "Mountain", 3)
	Play.lands(e, db, 0, "Plains", 1)
	var life := Play.life(e, 1)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Zenith Flare"), [TargetingManager.PLAYER_ID_BASE + 1]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), life - 2)


func test_fell_shepherd_this_turns_dead() -> void:
	var e := _game(["Fell Shepherd", "Grizzly Bears"], ["Hill Giant"])
	e.state.zones.sacrifice(Play.on_battlefield(e, 0, "Grizzly Bears").object_id)
	Play.resolve(e)
	var shepherd := Play.on_battlefield(e, 0, "Fell Shepherd")
	shepherd.summoned_this_turn = false
	assert_eq(Play.combat(e, [shepherd]), "")
	assert_eq(Play.count_in(e, HAND, 0, "Grizzly Bears"), 1)
	assert_eq(Play.count_in(e, GY, 0, "Hill Giant"), 1)


func test_kethis_the_ones_there_now() -> void:
	var e := _game(["Kethis, the Hidden Hand"], ["Isamaru, Hound of Konda", "Serra Paragon", "Realmwalker", "Gisa and Geralf", "Danitha, New Benalia's Light"])
	Play.lands(e, db, 0, "Plains", 2)
	var kethis := Play.on_battlefield(e, 0, "Kethis, the Hidden Hand")
	var gone := [_in(e, GY, "Gisa and Geralf").object_id, _in(e, GY, "Danitha, New Benalia's Light").object_id]
	assert_true(Play.activate(e, 0, kethis, Play.ability(kethis), [], {"cost_picks": {"0": gone}}).ok)
	Play.resolve(e)
	assert_true(_way(e, _in(e, GY, "Realmwalker")).is_empty(), "not legendary")
	assert_eq(_cast(e, _in(e, GY, "Isamaru, Hound of Konda")), "")
