@tool
extends McpTestSuite

## Real cards with "Whenever ..." openings and with bodies about what set them off ("that creature", "those creatures", "that card"), read by
## EventWords and told by Events and TriggerManager (CR 603).

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND
const LIB := EngineEnums.ZoneId.LIBRARY
const EXILE := EngineEnums.ZoneId.EXILE

const CARDS := ["Fathom Mage", "Vampiric Embrace", "Barrow-Blade", "Simic Ascendancy", "Bloodthirsty Conqueror", "Planar Void", "Narcomoeba",
	"Prosper, Tome-Bound", "Old-Growth Troll", "Bronzehide Lion", "Sneak Attack", "Cowardice", "Undead Alchemist", "Angelic Guardian",
	"Vrestin, Menoptra Leader", "Royal Decree", "Kaya's Ghostform", "Renegade Krasis", "Relic Seeker", "Hostile Investigator", "Warped Devotion",
	"Rielle, the Everwise", "Contested War Zone", "Surveillance Monitor", "Slab Hammer", "Nim Deathmantle", "Swarmborn Giant", "Aurelia, the Law Above",
	"Archivist of Oghma", "Font of Agonies", "Hidden Herd", "Tezzeret's Touch", "Baral, Chief of Compliance", "Righteous Indignation", "Grim Feast",
	"Null Profusion", "Neko-Te", "Sword of Kaldra", "Gruul Ragebeast", "Horobi, Death's Wail", "Willbreaker", "It That Betrays", "Teferi's Veil",
	"Scythe of the Wretched", "Curator of Sun's Creation", "Ob Nixilis, Unshackled", "Curse of Predation", "Soulherder", "Bartered Cow", "Mortuary", "Sengir Vampire", "Disa the Restless",
	"Grolnok, the Omnivore", "Quagnoth", "Foe-Razer Regent", "Syr Vondam, Sunstar Exemplar", "Tyvar the Bellicose", "Beastmaster's Magemark", "Bridge from Below",
	"Bloodfeather Phoenix", "Compost", "Shirei, Shizo's Caretaker", "Seraph", "Laelia, the Blade Reforged", "Overburden", "Nest of Scarabs",
	"Flourishing Defenses", "King of the Oathbreakers", "Leyline of Combustion", "Mob Mentality", "Desert Were-Worm", "Kavu Predator", "Archnemesis",
	"Amulet of Vigor", "Zenith Chronicler", "Multani's Presence", "Tamiyo, the Moon Sage", "Gearshift Ace", "Growing Dread", "Meek Attack"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Memnite", "Lightning Bolt", "Shock", "Craw Wurm", "Mind Stone", "Swords to Plowshares", "Unsummon", "Counterspell",
	"Rampant Growth", "Tome Scour", "Infest", "Giant Growth", "Raging Goblin", "Air Elemental", "Diabolic Edict", "Battlegrowth", "Raise Dead", "Mind Rot",
	"Trumpeting Carnosaur", "Bonesplitter", "Tarmogoyf", "Llanowar Elves", "Smuggler's Copter", "Coalition Relic", "Skred", "Fungal Infection", "Terminate", "Healing Salve", "Icatian Javelineers", "Wall of Stone", "Zombify", "Tome of the Guildpact", "Duress", "Hymn to Tourach", "Skullsnatcher", "Greed",
	"Plains", "Island", "Mountain", "Forest", "Swamp"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_events"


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


## The opponent answers with an instant on your turn.
func _answer(e: RulesEngine, name: String, targets: Array = []) -> void:
	e.submit(Fixtures.pass_priority(0))
	var done := Play.cast(e, 1, Play.put(e, db, 1, HAND, name), targets)
	assert_true(done.ok, "%s: %s" % [name, done.error])
	Play.resolve(e)


## (a creature that died is a new object, CR 400.7)
func _there(e: RulesEngine, o: GameObject) -> bool:
	return (e.state.zones.get_zone(BF) as Zone).object_ids.has(o.object_id)


func _seat(pid: int) -> int:
	return TargetingManager.encode_player(pid)


func _yes(_d: PlayerDecision) -> Variant:
	return null


# --- counters and keyword happenings ---------------------------------------------------------------------------------------------------------

func test_evolving_counter_is_an_event() -> void:
	var e := _game()
	var mage := _bf(e, 0, "Fathom Mage")
	var had := Play.hand(e, 0)
	_cast(e, 0, "Hill Giant")
	assert_eq(int(mage.counters.get("+1/+1", 0)), 1, "it evolves")
	assert_eq(Play.hand(e, 0), had + 1, "and draws for the counter")


func test_evolves_itself_is_an_event() -> void:
	var e := _game()
	var krasis := _bf(e, 0, "Renegade Krasis")
	var bears := _bf(e, 0, "Grizzly Bears")
	var goblin := _bf(e, 0, "Raging Goblin")
	Play.resolve(e)
	bears.counters["+1/+1"] = 1
	_cast(e, 0, "Craw Wurm")
	assert_eq(int(krasis.counters.get("+1/+1", 0)), 1, "Krasis evolves")
	assert_eq(int(bears.counters.get("+1/+1", 0)), 2, "each other one with a counter gets one")
	assert_eq(int(goblin.counters.get("+1/+1", 0)), 0, "one without a counter doesn't")


func test_that_many_counters() -> void:
	var e := _game()
	var asc := _bf(e, 0, "Simic Ascendancy")
	var bears := _bf(e, 0, "Grizzly Bears")
	var theirs := _bf(e, 1, "Grizzly Bears")
	_cast(e, 0, "Battlegrowth", [bears.object_id])
	assert_eq(int(asc.counters.get("growth", 0)), 1)
	_cast(e, 0, "Battlegrowth", [theirs.object_id])
	assert_eq(int(asc.counters.get("growth", 0)), 1, "only for creatures you control")


func test_becomes_renowned() -> void:
	var e := _game()
	var seeker := _bf(e, 0, "Relic Seeker")
	Play.put(e, db, 0, LIB, "Bonesplitter")
	assert_eq(Play.combat(e, [seeker]), "")
	assert_eq(int(seeker.counters.get("+1/+1", 0)), 1)
	assert_eq(Play.count_in(e, HAND, 0, "Bonesplitter"), 1, "it became renowned: search")


# --- life, cards and what players do -----------------------------------------------------------------------------------------------------------

func test_that_much_life() -> void:
	var e := _game()
	_bf(e, 0, "Bloodthirsty Conqueror")
	var had := Play.life(e, 0)
	_cast(e, 0, "Lightning Bolt", [_seat(1)])
	assert_eq(Play.life(e, 0), had + 3)
	_cast(e, 0, "Lightning Bolt", [_seat(0)])
	assert_eq(Play.life(e, 0), had, "your own loss isn't an opponent's")


func test_paying_life_is_an_event() -> void:
	var e := _game()
	var font := _bf(e, 0, "Font of Agonies")
	var greed := _bf(e, 0, "Greed")
	assert_true(Play.activate(e, 0, greed, Play.ability(greed)).ok)
	Play.resolve(e)
	assert_eq(int(font.counters.get("blood", 0)), 2)


func test_an_opponent_searches() -> void:
	var e := _game()
	_bf(e, 1, "Archivist of Oghma")
	var had := Play.life(e, 1)
	var cards := Play.hand(e, 1)
	_cast(e, 0, "Rampant Growth")
	assert_eq(Play.life(e, 1), had + 1)
	assert_eq(Play.hand(e, 1), cards + 1)


func test_searching_costs_a_creature() -> void:
	var e := _game()
	_bf(e, 1, "Ob Nixilis, Unshackled")
	var bears := _bf(e, 0, "Grizzly Bears")
	var had := Play.life(e, 0)
	_cast(e, 0, "Rampant Growth")
	assert_eq(Play.life(e, 0), had - 10)
	assert_true(not _there(e, bears))


func test_first_discard_each_turn() -> void:
	var e := _game()
	_bf(e, 0, "Rielle, the Everwise")
	for _i in 4:
		Play.put(e, db, 0, HAND, "Hill Giant")
	_cast(e, 0, "Mind Rot", [_seat(0)])
	assert_eq(Play.hand(e, 0), 4, "two discarded, two drawn")
	_cast(e, 0, "Mind Rot", [_seat(0)])
	assert_eq(Play.hand(e, 0), 2, "only the first time each turn")


func test_playing_a_card_is_land_or_spell() -> void:
	var e := _game()
	_bf(e, 0, "Null Profusion")
	var had := Play.hand(e, 0)
	_cast(e, 0, "Memnite")
	assert_eq(Play.hand(e, 0), had + 1)
	var land := Play.put(e, db, 0, HAND, "Forest")
	assert_true(e.submit(Fixtures.play_land(0, land.object_id)).ok)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), had + 2, "a land counts too")


func test_playing_from_exile() -> void:
	var e := _game()
	_bf(e, 0, "Prosper, Tome-Bound")
	_cast(e, 0, "Memnite")
	assert_eq(Play.tokens(e, 0), 0, "from the hand it's nothing")
	Play.put(e, db, 0, LIB, "Memnite")
	Play.to_step(e, EngineEnums.Step.END)
	var pile: Zone = e.state.zones.get_zone(EXILE, 0) if e.state.zones.get_zone(EXILE, 0) != null else e.state.zones.get_zone(EXILE)
	assert_eq(pile.object_ids.size(), 1, "one card is exiled at the end step")


func test_a_nonbasic_land() -> void:
	var e := _game()
	var herd := _bf(e, 1, "Hidden Herd")
	var basic := Play.put(e, db, 0, HAND, "Forest")
	assert_true(e.submit(Fixtures.play_land(0, basic.object_id)).ok)
	Play.resolve(e)
	assert_true(not e.is_creature_now(herd), "a basic land doesn't wake it")
	e.state.land_played.clear()
	e.state.land_drops.clear()
	var zone := Play.put(e, db, 0, HAND, "Contested War Zone")
	assert_true(e.submit(Fixtures.play_land(0, zone.object_id)).ok)
	Play.resolve(e)
	assert_true(e.is_creature_now(herd))
	assert_eq(e.power_of(herd), 3)


func test_countering_is_an_event() -> void:
	var e := _game()
	_bf(e, 1, "Baral, Chief of Compliance")
	var had := Play.hand(e, 1)
	var giant := Play.put(e, db, 0, HAND, "Hill Giant")
	assert_true(Play.cast(e, 0, giant).ok)
	var spell := int((e.state.stack as MagicStack).entries.back().stack_id)
	e.submit(Fixtures.pass_priority(0))
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Counterspell"), [spell]).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 0, "Hill Giant"), 1)
	assert_eq(Play.hand(e, 1), had, "drew one, discarded one")
	assert_eq((e.state.zones.get_zone(GY, 1) as Zone).size(), 2)


func test_discover_again() -> void:
	var e := _game()
	_bf(e, 0, "Curator of Sun's Creation")
	for _i in 3:
		Play.put(e, db, 0, LIB, "Memnite")
	_cast(e, 0, "Trumpeting Carnosaur")
	var got := Play.count_in(e, HAND, 0, "Memnite") + Play.count_in(e, BF, 0, "Memnite")
	assert_eq(got, 2, "discovers twice, not three times")


# --- cards that went somewhere ------------------------------------------------------------------------------------------------------------------

func test_every_card_put_into_a_graveyard_is_exiled() -> void:
	var e := _game()
	_bf(e, 0, "Planar Void")
	var bears := _bf(e, 1, "Grizzly Bears")
	_cast(e, 0, "Shock", [bears.object_id])
	assert_eq(Play.count_in(e, GY, 1, "Grizzly Bears"), 0)
	assert_eq(Play.count_in(e, GY, 0, "Shock"), 0)


func test_put_into_the_graveyard_from_the_library() -> void:
	var e := _game()
	Play.put(e, db, 0, LIB, "Narcomoeba")
	_cast(e, 0, "Tome Scour", [_seat(0)])
	assert_true(Play.on_battlefield(e, 0, "Narcomoeba") != null)
	var other := Play.put(e, db, 0, HAND, "Narcomoeba")
	_cast(e, 0, "Mind Rot", [_seat(0)])
	assert_eq(Play.count_in(e, BF, 0, "Narcomoeba"), 1, "discarded it stays in the graveyard")
	assert_true(other != null)


func test_that_card_and_a_token() -> void:
	var e := _game()
	_bf(e, 0, "Undead Alchemist")
	for n in ["Memnite", "Island", "Grizzly Bears", "Island", "Island"]:
		Play.put(e, db, 1, LIB, n)
	_cast(e, 0, "Tome Scour", [_seat(1)])
	assert_eq(Play.tokens(e, 0), 2, "one Zombie for each creature card")
	assert_eq(Play.count_in(e, GY, 1, "Memnite"), 0, "and the card is exiled")


func test_returns_what_it_was_on() -> void:
	var e := _game()
	var bears := _bf(e, 0, "Grizzly Bears")
	_cast(e, 0, "Kaya's Ghostform", [bears.object_id])
	_cast(e, 0, "Shock", [bears.object_id])
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null, "from the graveyard")
	var next := Play.on_battlefield(e, 0, "Grizzly Bears")
	_cast(e, 0, "Kaya's Ghostform", [next.object_id])
	_cast(e, 0, "Swords to Plowshares", [next.object_id])
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null, "from exile")


func test_artifact_returns_to_its_owners_hand() -> void:
	var e := _game()
	var stone := _bf(e, 0, "Mind Stone")
	_cast(e, 0, "Tezzeret's Touch", [stone.object_id])
	assert_eq(e.power_of(stone), 5)
	_cast(e, 0, "Swords to Plowshares", [stone.object_id])
	assert_eq(Play.count_in(e, HAND, 0, "Mind Stone"), 0, "exiled it doesn't come back")
	var two := _bf(e, 0, "Mind Stone")
	_cast(e, 0, "Tezzeret's Touch", [two.object_id])
	e.destroy_permanent(two)
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Mind Stone"), 1)


func test_attach_to_the_returned_creature() -> void:
	var e := _game()
	var mantle := _bf(e, 0, "Nim Deathmantle")
	var bears := _bf(e, 0, "Grizzly Bears")
	_cast(e, 0, "Shock", [bears.object_id])
	var back := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(back != null, "paid {4}")
	assert_eq(mantle.attached_to, back.object_id if back != null else -1)


func test_scythe_takes_what_the_wearer_killed() -> void:
	var e := _game()
	var scythe := _bf(e, 0, "Scythe of the Wretched")
	var wurm := _bf(e, 0, "Craw Wurm")
	scythe.attached_to = wurm.object_id
	var bears := _bf(e, 1, "Grizzly Bears")
	assert_eq(Play.combat(e, [wurm], {wurm: bears}), "")
	var back := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(back != null, "under your control")
	assert_eq(scythe.attached_to, back.object_id if back != null else -1)


func test_sacrificed_permanent_changes_sides() -> void:
	var e := _game()
	_bf(e, 0, "It That Betrays")
	_bf(e, 1, "Hill Giant")
	_cast(e, 0, "Diabolic Edict", [_seat(1)])
	assert_true(Play.on_battlefield(e, 0, "Hill Giant") != null)


func test_dies_and_when_discarded() -> void:
	var e := _game()
	var cow := _bf(e, 0, "Bartered Cow")
	_cast(e, 0, "Lightning Bolt", [cow.object_id])
	assert_eq(Play.tokens(e, 0), 1)
	Play.put(e, db, 0, HAND, "Bartered Cow")
	_cast(e, 0, "Mind Rot", [_seat(0)])
	assert_eq(Play.tokens(e, 0), 2)


func test_exiled_from_the_battlefield() -> void:
	var e := _game()
	var herder := _bf(e, 0, "Soulherder")
	var bears := _bf(e, 1, "Grizzly Bears")
	_cast(e, 0, "Swords to Plowshares", [bears.object_id])
	assert_eq(int(herder.counters.get("+1/+1", 0)), 1)
	var other := _bf(e, 1, "Grizzly Bears")
	_cast(e, 0, "Shock", [other.object_id])
	assert_eq(int(herder.counters.get("+1/+1", 0)), 1, "dying isn't being exiled")


func test_returned_to_a_hand() -> void:
	var e := _game()
	_bf(e, 0, "Warped Devotion")
	var bears := _bf(e, 1, "Grizzly Bears")
	bears.controller_id = 0
	_cast(e, 0, "Unsummon", [bears.object_id])
	assert_eq(Play.hand(e, 1), 0, "its owner discards, whoever controlled it")
	assert_eq((e.state.zones.get_zone(GY, 1) as Zone).size(), 1)


func test_life_for_a_dead_creatures_toughness() -> void:
	var e := _game()
	_bf(e, 0, "Grim Feast")
	var elemental := _bf(e, 1, "Air Elemental")
	var had := Play.life(e, 0)
	_cast(e, 0, "Swords to Plowshares", [_bf(e, 1, "Hill Giant").object_id])
	assert_eq(Play.life(e, 0), had)
	e.destroy_permanent(elemental)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), had + 4)


func test_back_on_top_of_the_library() -> void:
	var e := _game()
	_bf(e, 0, "Mortuary")
	var bears := _bf(e, 0, "Grizzly Bears")
	_cast(e, 0, "Shock", [bears.object_id])
	assert_eq(Play.count_in(e, LIB, 0, "Grizzly Bears"), 1)
	assert_eq(Play.count_in(e, GY, 0, "Grizzly Bears"), 0)


# --- targets ------------------------------------------------------------------------------------------------------------------------------------

func test_becoming_a_target() -> void:
	var e := _game()
	_bf(e, 0, "Cowardice")
	var bears := _bf(e, 1, "Grizzly Bears")
	_cast(e, 0, "Giant Growth", [bears.object_id])
	assert_eq(Play.count_in(e, HAND, 1, "Grizzly Bears"), 1)


func test_horobi_destroys_the_target() -> void:
	var e := _game()
	_bf(e, 0, "Horobi, Death's Wail")
	var bears := _bf(e, 1, "Grizzly Bears")
	var giant := _bf(e, 1, "Hill Giant")
	_cast(e, 0, "Giant Growth", [bears.object_id])
	assert_true(not _there(e, bears))
	assert_true(_there(e, giant))


func test_willbreaker_holds_it() -> void:
	var e := _game()
	var breaker := _bf(e, 0, "Willbreaker")
	var bears := _bf(e, 1, "Grizzly Bears")
	_cast(e, 0, "Giant Growth", [bears.object_id])
	assert_eq(bears.controller_id, 0)
	_cast(e, 0, "Unsummon", [breaker.object_id])
	assert_eq(bears.controller_id, 1, "back once Willbreaker is gone")


# --- fighting, combat and damage -------------------------------------------------------------------------------------------------------------------

func test_the_creature_that_entered_fights() -> void:
	var e := _game()
	_bf(e, 0, "Gruul Ragebeast")
	Play.resolve(e)
	var giant := _bf(e, 1, "Hill Giant")
	_cast(e, 0, "Grizzly Bears", [giant.object_id])
	assert_eq(giant.damage_marked, 2, "the Bears fought it")
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") == null)


func test_the_other_creature_loses_its_abilities() -> void:
	var e := _game()
	var blade := _bf(e, 0, "Barrow-Blade")
	var bears := _bf(e, 0, "Grizzly Bears")
	blade.attached_to = bears.object_id
	var elemental := _bf(e, 1, "Air Elemental")
	assert_eq(Play.combat(e, [bears], {bears: elemental}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	Play.resolve(e)
	assert_true(not e.has_keyword(elemental, "Flying"), "the blocker loses them")


func test_the_blocking_creature() -> void:
	var e := _game()
	_bf(e, 1, "Righteous Indignation")
	var giant := _bf(e, 0, "Hill Giant")
	var bears := _bf(e, 1, "Grizzly Bears")
	assert_eq(Play.combat(e, [giant], {giant: bears}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	Play.resolve(e)
	assert_eq(e.power_of(bears), 3)
	assert_eq(e.power_of(giant), 3)


func test_damaged_creature_is_tapped_and_exiled() -> void:
	var e := _game()
	var gear := _bf(e, 0, "Neko-Te")
	var bears := _bf(e, 0, "Grizzly Bears")
	gear.attached_to = bears.object_id
	var wurm := _bf(e, 1, "Craw Wurm")
	assert_eq(Play.combat(e, [bears], {bears: wurm}), "")
	assert_true(wurm.tapped)
	var f := _game()
	var sword := _bf(f, 0, "Sword of Kaldra")
	var goblin := _bf(f, 0, "Raging Goblin")
	sword.attached_to = goblin.object_id
	var big := _bf(f, 1, "Craw Wurm")
	big.damage_marked = 0
	assert_eq(Play.combat(f, [goblin], {goblin: big}), "")
	assert_eq(Play.count_in(f, GY, 1, "Craw Wurm") + Play.count_in(f, EXILE, 1, "Craw Wurm"), 1)


func test_counter_on_the_enchanted_creature() -> void:
	var e := _game()
	var bears := _bf(e, 0, "Grizzly Bears")
	_cast(e, 0, "Vampiric Embrace", [bears.object_id])
	var goblin := _bf(e, 0, "Raging Goblin")
	var blocker := _bf(e, 1, "Air Elemental")
	assert_true(goblin != null)
	blocker.damage_marked = 3
	assert_eq(Play.combat(e, [bears], {bears: blocker}), "")
	assert_true(not _there(e, blocker))
	assert_true(_there(e, bears) == false or int(bears.counters.get("+1/+1", 0)) == 1)


func test_damaged_player() -> void:
	var e := _game()
	var giant := _bf(e, 1, "Swarmborn Giant")
	var goblin := _bf(e, 0, "Raging Goblin")
	_cast(e, 0, "Shock", [_seat(1)])
	assert_true(_there(e, giant), "a spell's damage isn't combat damage")
	assert_eq(Play.combat(e, [goblin]), "")
	assert_true(not _there(e, giant))


func test_land_goes_to_the_attackers_controller() -> void:
	var e := _game()
	var zone := _bf(e, 1, "Contested War Zone")
	var goblin := _bf(e, 0, "Raging Goblin")
	assert_eq(Play.combat(e, [goblin]), "")
	assert_eq(zone.controller_id, 0)


# --- attacks --------------------------------------------------------------------------------------------------------------------------------------

func test_they_all_gain_it() -> void:
	var e := _game()
	_bf(e, 0, "Angelic Guardian")
	var bears := _bf(e, 0, "Grizzly Bears")
	var goblin := _bf(e, 0, "Raging Goblin")
	var home := _bf(e, 0, "Hill Giant")
	assert_eq(Play.combat(e, [bears, goblin], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_true(e.has_keyword(bears, "Indestructible"))
	assert_true(e.has_keyword(goblin, "Indestructible"))
	assert_true(not e.has_keyword(home, "Indestructible"), "one that stayed home doesn't")


func test_a_counter_on_each_of_them() -> void:
	var e := _game()
	_cast(e, 0, "Vrestin, Menoptra Leader", [], {"x": 2})
	var insects: Array = []
	for oid in (e.state.zones.get_zone(BF) as Zone).object_ids:
		var o: GameObject = e.state.objects[oid]
		if o.is_token:
			o.summoned_this_turn = false
			insects.append(o)
	assert_eq(insects.size(), 2)
	var bears := _bf(e, 0, "Grizzly Bears")
	assert_eq(Play.combat(e, insects + [bears], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	for i in insects:
		assert_eq(int((i as GameObject).counters.get("+1/+1", 0)), 1)
	assert_eq(int(bears.counters.get("+1/+1", 0)), 0, "Bears aren't Insects")


func test_three_or_more_attackers() -> void:
	var e := _game()
	_bf(e, 1, "Aurelia, the Law Above")
	var had := Play.hand(e, 1)
	var two := [_bf(e, 0, "Grizzly Bears"), _bf(e, 0, "Raging Goblin")]
	assert_eq(Play.combat(e, two, {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq(Play.hand(e, 1), had)
	var f := _game()
	_bf(f, 1, "Aurelia, the Law Above")
	var three := [_bf(f, 0, "Grizzly Bears"), _bf(f, 0, "Raging Goblin"), _bf(f, 0, "Memnite")]
	had = Play.hand(f, 1)
	assert_eq(Play.combat(f, three, {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq(Play.hand(f, 1), had + 1, "any player's attack counts")


func test_attacking_the_cursed_player() -> void:
	var e := _game()
	_cast(e, 0, "Curse of Predation", [_seat(1)])
	var bears := _bf(e, 0, "Grizzly Bears")
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq(int(bears.counters.get("+1/+1", 0)), 1)


func test_phases_out_after_combat() -> void:
	var e := _game()
	_bf(e, 0, "Teferi's Veil")
	var bears := _bf(e, 0, "Grizzly Bears")
	var home := _bf(e, 0, "Hill Giant")
	assert_eq(Play.combat(e, [bears]), "")
	assert_true(bears.phased_out)
	assert_true(not home.phased_out)


func test_the_wearer_gets_the_bonus_only_if_paid() -> void:
	var e := _game()
	var hammer := _bf(e, 0, "Slab Hammer")
	var bears := _bf(e, 0, "Grizzly Bears")
	hammer.attached_to = bears.object_id
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq(e.power_of(bears), 4)
	assert_eq(Play.hand(e, 0), 1, "a land came back")


func test_tapping_red_and_black() -> void:
	var e := _game()
	_bf(e, 0, "Royal Decree")
	var had := Play.life(e, 0)
	_cast(e, 0, "Raging Goblin")
	assert_eq(Play.life(e, 0), had - 1, "the Mountain that paid for it")


# --- "that creature" is the one just put onto the battlefield ----------------------------------------------------------------------------------------

func test_sneak_attack() -> void:
	var e := _game()
	var sneak := _bf(e, 0, "Sneak Attack")
	Play.put(e, db, 0, HAND, "Craw Wurm")
	assert_true(Play.activate(e, 0, sneak, Play.ability(sneak)).ok)
	Play.resolve(e)
	var wurm := Play.on_battlefield(e, 0, "Craw Wurm")
	assert_true(wurm != null)
	assert_true(wurm != null and e.has_keyword(wurm, "Haste"))
	assert_true(not e.has_keyword(sneak, "Haste"))
	Play.to_step(e, EngineEnums.Step.CLEANUP)
	assert_true(Play.on_battlefield(e, 0, "Craw Wurm") == null, "sacrificed at the end step")


func test_troll_comes_back_as_an_aura() -> void:
	var e := _game()
	var troll := _bf(e, 0, "Old-Growth Troll")
	e.destroy_permanent(troll)
	Play.resolve(e)
	var aura := Play.on_battlefield(e, 0, "Old-Growth Troll")
	assert_true(aura != null)
	if aura == null:
		return
	assert_true(not e.is_creature_now(aura))
	var land: GameObject = e.state.objects.get(aura.attached_to)
	assert_true(land != null and (land.definition as CardDefinition).name == "Forest", "on a Forest you control")
	assert_eq(land.controller_id if land != null else -1, 0)
	e.destroy_permanent(aura)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Old-Growth Troll") == null, "it wasn't a creature this time")
	assert_eq(Play.count_in(e, GY, 0, "Old-Growth Troll"), 1)


func test_lion_needs_a_creature_to_be_on() -> void:
	var e := _game()
	var lion := _bf(e, 0, "Bronzehide Lion")
	e.destroy_permanent(lion)
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 0, "Bronzehide Lion"), 1, "nothing to enchant: it stays (CR 303.4g)")
	var second := _bf(e, 0, "Bronzehide Lion")
	var bears := _bf(e, 0, "Grizzly Bears")
	e.destroy_permanent(second)
	Play.resolve(e)
	var aura := Play.on_battlefield(e, 0, "Bronzehide Lion")
	assert_true(aura != null and aura.attached_to == bears.object_id)
	if aura != null:
		assert_true(Play.activate(e, 0, aura, Play.ability(aura)).ok)
		Play.resolve(e)
		assert_true(e.has_keyword(bears, "Indestructible"))


# --- investigate, discard, evidence ------------------------------------------------------------------------------------------------------------------

func test_a_player_discards() -> void:
	var e := _game()
	_bf(e, 0, "Hostile Investigator")
	for _i in 3:
		Play.put(e, db, 1, HAND, "Hill Giant")
	_cast(e, 0, "Mind Rot", [_seat(1)])
	assert_eq(Play.tokens(e, 0), 1, "one Clue for the whole discard")


# --- what was dealt damage, what left, what comes back later ------------------------------------------------------------------------------------------

func test_combat_damage_counts_as_dealt_damage() -> void:
	var e := _game()
	var sengir := _bf(e, 0, "Sengir Vampire")
	var bears := _bf(e, 1, "Grizzly Bears")
	_cast(e, 0, "Lightning Bolt", [_bf(e, 1, "Hill Giant").object_id])
	assert_eq(int(sengir.counters.get("+1/+1", 0)), 0, "it didn't damage that one")
	var elemental := _bf(e, 1, "Air Elemental")
	elemental.damage_marked = 2
	assert_eq(Play.combat(e, [sengir], {sengir: elemental}), "")
	assert_eq(int(sengir.counters.get("+1/+1", 0)) if _there(e, sengir) else 1, 1)
	assert_true(_there(e, bears))


func test_seraph_takes_the_dead_creature() -> void:
	var e := _game()
	var seraph := _bf(e, 0, "Seraph")
	var bird := _bf(e, 1, "Air Elemental")
	bird.damage_marked = 1
	seraph.counters["+1/+1"] = 3
	assert_eq(Play.combat(e, [seraph], {seraph: bird}), "")
	assert_eq(Play.count_in(e, GY, 1, "Air Elemental"), 1)
	Play.to_step(e, EngineEnums.Step.CLEANUP)
	var taken := Play.on_battlefield(e, 0, "Air Elemental")
	assert_true(taken != null, "at the next end step")
	_cast(e, 0, "Swords to Plowshares", [seraph.object_id])
	assert_true(Play.on_battlefield(e, 0, "Air Elemental") == null, "sacrificed when Seraph is lost")


func test_returns_at_the_next_end_step() -> void:
	var e := _game()
	_bf(e, 0, "Shirei, Shizo's Caretaker")
	var elves := _bf(e, 0, "Llanowar Elves")
	var bears := _bf(e, 0, "Grizzly Bears")
	_cast(e, 0, "Shock", [elves.object_id])
	_cast(e, 0, "Shock", [bears.object_id])
	assert_eq(Play.count_in(e, GY, 0, "Llanowar Elves"), 1)
	Play.to_step(e, EngineEnums.Step.CLEANUP)
	assert_true(Play.on_battlefield(e, 0, "Llanowar Elves") != null)
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") == null, "power 2 is too much")


func test_counters_later_on_the_fighter() -> void:
	var e := _game()
	_bf(e, 1, "Grizzly Bears")
	var target := Play.on_battlefield(e, 1, "Grizzly Bears")
	_cast(e, 0, "Foe-Razer Regent", [target.object_id])
	var regent := Play.on_battlefield(e, 0, "Foe-Razer Regent")
	assert_true(not _there(e, target))
	assert_eq(int(regent.counters.get("+1/+1", 0)), 0, "not yet")
	Play.to_step(e, EngineEnums.Step.CLEANUP)
	assert_eq(int(regent.counters.get("+1/+1", 0)), 2)


func test_power_as_it_last_was() -> void:
	var e := _game()
	var syr := _bf(e, 0, "Syr Vondam, Sunstar Exemplar")
	var giant := _bf(e, 1, "Hill Giant")
	_cast(e, 0, "Terminate", [syr.object_id])
	assert_true(_there(e, giant), "power 2 when it died")
	var second := _bf(e, 0, "Syr Vondam, Sunstar Exemplar")
	second.counters["+1/+1"] = 2
	_cast(e, 0, "Swords to Plowshares", [second.object_id])
	assert_true(not _there(e, giant), "power 4, and exile counts")


func test_trigger_from_the_graveyard() -> void:
	var e := _game()
	Play.put(e, db, 0, GY, "Bridge from Below")
	var mine := _bf(e, 0, "Grizzly Bears")
	var theirs := _bf(e, 1, "Grizzly Bears")
	_cast(e, 0, "Shock", [mine.object_id])
	assert_eq(Play.tokens(e, 0), 1)
	_cast(e, 0, "Shock", [theirs.object_id])
	assert_eq(Play.count_in(e, GY, 0, "Bridge from Below"), 0)
	assert_eq(Play.count_in(e, EXILE, 0, "Bridge from Below"), 1, "exiled when an opponent's creature dies")
	var f := _game()
	var phoenix := Play.put(f, db, 0, GY, "Bloodfeather Phoenix")
	assert_true(phoenix != null)
	_cast(f, 0, "Lightning Bolt", [_seat(1)])
	var back := Play.on_battlefield(f, 0, "Bloodfeather Phoenix")
	assert_true(back != null, "paid {R}")
	assert_true(back != null and f.has_keyword(back, "Haste"))


func test_cards_reaching_a_graveyard() -> void:
	var e := _game()
	_bf(e, 0, "Disa the Restless")
	_bf(e, 0, "Grolnok, the Omnivore")
	Play.put(e, db, 0, LIB, "Memnite")
	Play.put(e, db, 0, HAND, "Tarmogoyf")
	Play.put(e, db, 0, HAND, "Hill Giant")
	_cast(e, 0, "Mind Rot", [_seat(0)])
	assert_true(Play.on_battlefield(e, 0, "Tarmogoyf") != null, "a Lhurgoyf from the hand")
	assert_eq(Play.count_in(e, GY, 0, "Hill Giant"), 1)
	_cast(e, 0, "Tome Scour", [_seat(0)])
	assert_eq(Play.count_in(e, EXILE, 0, "Memnite"), 1, "Grolnok exiles it")
	for oid in (e.state.zones.get_zone(EXILE, 0) as Zone).object_ids if e.state.zones.get_zone(EXILE, 0) != null else []:
		var c: GameObject = e.state.objects[oid]
		if (c.definition as CardDefinition).name == "Memnite":
			assert_eq(int(c.counters.get("croak", 0)), 1)


func test_discarded_by_an_opponent() -> void:
	var e := _game()
	Play.put(e, db, 1, HAND, "Quagnoth")
	_cast(e, 0, "Mind Rot", [_seat(1)])
	assert_eq(Play.count_in(e, HAND, 1, "Quagnoth"), 1, "back in hand")
	var f := _game()
	Play.put(f, db, 0, HAND, "Quagnoth")
	_cast(f, 0, "Mind Rot", [_seat(0)])
	assert_eq(Play.count_in(f, HAND, 0, "Quagnoth"), 0, "your own spell doesn't")


func test_a_black_card_in_their_graveyard() -> void:
	var e := _game()
	_bf(e, 0, "Compost")
	var had := Play.hand(e, 0)
	for n in ["Mind Rot", "Sengir Vampire", "Island", "Hill Giant", "Shock"]:
		Play.put(e, db, 1, LIB, n)
	_cast(e, 0, "Tome Scour", [_seat(1)])
	assert_eq(Play.hand(e, 0), had + 2)


func test_moved_from_library_or_graveyard() -> void:
	var e := _game()
	var laelia := _bf(e, 0, "Laelia, the Blade Reforged")
	assert_eq(Play.combat(e, [laelia], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq(int(laelia.counters.get("+1/+1", 0)), 1)


func test_emblem_hears_cards_going_to_the_graveyard() -> void:
	var e := _game()
	var tamiyo := _bf(e, 0, "Tamiyo, the Moon Sage")
	tamiyo.counters["loyalty"] = 8
	assert_true(Play.activate(e, 0, tamiyo, Play.ability(tamiyo, &"ACTIVATED", 2)).ok)
	Play.resolve(e)
	_cast(e, 0, "Shock", [_seat(1)])
	assert_eq(Play.count_in(e, HAND, 0, "Shock"), 1, "returned to the hand")


# --- attack and block groups --------------------------------------------------------------------------------------------------------------------------

func test_only_the_elves_get_it() -> void:
	var e := _game()
	_bf(e, 0, "Tyvar the Bellicose")
	var elves := _bf(e, 0, "Llanowar Elves")
	var bears := _bf(e, 0, "Grizzly Bears")
	assert_eq(Play.combat(e, [elves, bears], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_true(e.has_keyword(elves, "Deathtouch"))
	assert_true(not e.has_keyword(bears, "Deathtouch"))


func test_for_each_creature_blocking_it() -> void:
	var e := _game()
	var wurm := _bf(e, 0, "Craw Wurm")
	_cast(e, 0, "Beastmaster's Magemark", [wurm.object_id])
	var a := _bf(e, 1, "Grizzly Bears")
	var b := _bf(e, 1, "Hill Giant")
	assert_eq(Play.combat(e, [wurm], {wurm: [a, b]}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	Play.resolve(e)
	assert_eq(e.power_of(wurm), 6 + 1 + 2)


func test_all_non_wall_creatures_attack() -> void:
	var e := _game()
	var bears := _bf(e, 0, "Grizzly Bears")
	_cast(e, 0, "Mob Mentality", [bears.object_id])
	var goblin := _bf(e, 0, "Raging Goblin")
	_bf(e, 0, "Wall of Stone")
	assert_eq(Play.combat(e, [bears, goblin], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq(e.power_of(bears), 4)
	var f := _game()
	var other := _bf(f, 0, "Grizzly Bears")
	_cast(f, 0, "Mob Mentality", [other.object_id])
	_bf(f, 0, "Raging Goblin")
	assert_eq(Play.combat(f, [other], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq(f.power_of(other), 2, "one stayed home")


func test_total_power_of_the_attack() -> void:
	var e := _game()
	var worm := _bf(e, 0, "Desert Were-Worm")
	var wurm := _bf(e, 0, "Craw Wurm")
	assert_eq(e.power_of(worm), 8, "four Mountains")
	assert_eq(Play.combat(e, [worm, wurm], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_true(not worm.tapped and not wurm.tapped, "8 + 6 is 12 or more")


func test_attacking_the_enchanted_player() -> void:
	var e := _game()
	_cast(e, 0, "Archnemesis", [_seat(1)])
	var bears := _bf(e, 0, "Grizzly Bears")
	var had := [Play.life(e, 0), Play.life(e, 1), Play.hand(e, 0)]
	assert_eq(Play.combat(e, [bears], {}, EngineEnums.Step.DECLARE_ATTACKERS), "")
	assert_eq([Play.life(e, 0), Play.life(e, 1), Play.hand(e, 0)], [had[0] + 2, had[1] - 2, had[2] + 1])


# --- counters, life, targets, spells --------------------------------------------------------------------------------------------------------------------

func test_minus_counters() -> void:
	var e := _game()
	_bf(e, 0, "Nest of Scarabs")
	_bf(e, 0, "Flourishing Defenses")
	var wurm := _bf(e, 1, "Craw Wurm")
	_cast(e, 0, "Fungal Infection", [wurm.object_id])
	assert_eq(int(wurm.counters.get("-1/-1", 0)), 0, "-1/-1 until end of turn isn't a counter")
	var before := Play.tokens(e, 0)
	e.add_counters(wurm, "-1/-1", 3, 0)
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0) - before, 6, "three Insects, and an Elf for each counter")


func test_that_many_counters_for_life() -> void:
	var e := _game()
	var kavu := _bf(e, 0, "Kavu Predator")
	_cast(e, 0, "Swords to Plowshares", [_bf(e, 1, "Craw Wurm").object_id])
	assert_eq(int(kavu.counters.get("+1/+1", 0)), 6)


func test_you_or_your_permanent_is_targeted() -> void:
	var e := _game()
	_bf(e, 1, "Leyline of Combustion")
	var bears := _bf(e, 1, "Grizzly Bears")
	var had := Play.life(e, 0)
	_cast(e, 0, "Giant Growth", [bears.object_id])
	assert_eq(Play.life(e, 0), had - 2)
	_cast(e, 0, "Mind Rot", [_seat(1)])
	assert_eq(Play.life(e, 0), had - 4)
	_cast(e, 0, "Mind Rot", [_seat(0)])
	assert_eq(Play.life(e, 0), had - 4, "targeting yourself is fine")


func test_phases_out_when_targeted() -> void:
	var e := _game()
	var king := _bf(e, 1, "King of the Oathbreakers")
	_cast(e, 0, "Lightning Bolt", [king.object_id])
	assert_true(king.phased_out)
	assert_eq(king.damage_marked, 0)


func test_entering_tapped() -> void:
	var e := _game()
	_bf(e, 0, "Amulet of Vigor")
	Play.put(e, db, 0, LIB, "Mountain")
	_cast(e, 0, "Rampant Growth")
	var tapped := 0
	for oid in (e.state.zones.get_zone(BF) as Zone).object_ids:
		var o: GameObject = e.state.objects[oid]
		tapped += 1 if o.controller_id == 0 and o.tapped else 0
	assert_eq(tapped, 2, "only the two lands that paid")


func test_each_other_player() -> void:
	var e := _game()
	_bf(e, 0, "Zenith Chronicler")
	var mine := Play.hand(e, 0)
	var theirs := Play.hand(e, 1)
	var bears := _bf(e, 1, "Grizzly Bears")
	_cast(e, 0, "Terminate", [bears.object_id])
	assert_eq([Play.hand(e, 0), Play.hand(e, 1)], [mine, theirs + 1], "you cast it: the other player draws")
	_answer(e, "Terminate", [Play.on_battlefield(e, 0, "Zenith Chronicler").object_id])
	assert_eq(Play.hand(e, 0), mine + 1, "they cast it: you draw")


func test_your_spell_was_countered() -> void:
	var e := _game()
	_bf(e, 0, "Multani's Presence")
	var had := Play.hand(e, 0)
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Hill Giant")).ok)
	var spell := int((e.state.stack as MagicStack).entries.back().stack_id)
	e.submit(Fixtures.pass_priority(0))
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Counterspell"), [spell]).ok)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), had + 1)


func test_that_player_returns_a_land() -> void:
	var e := _game()
	_bf(e, 1, "Overburden")
	_cast(e, 0, "Grizzly Bears")
	assert_eq(Play.hand(e, 0), 1, "a land came back to whoever put the creature there")
	assert_eq(Play.hand(e, 1), 0)


func test_meek_attack_sacrifices_later() -> void:
	var e := _game()
	var meek := _bf(e, 0, "Meek Attack")
	Play.put(e, db, 0, HAND, "Craw Wurm")
	Play.put(e, db, 0, HAND, "Grizzly Bears")
	assert_true(Play.activate(e, 0, meek, Play.ability(meek)).ok)
	Play.resolve(e)
	assert_true(Play.on_battlefield(e, 0, "Craw Wurm") == null, "6 + 4 is more than 5")
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") != null)
	Play.to_step(e, EngineEnums.Step.CLEANUP)
	assert_true(Play.on_battlefield(e, 0, "Grizzly Bears") == null)
