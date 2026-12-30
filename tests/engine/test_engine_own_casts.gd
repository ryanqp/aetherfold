@tool
extends McpTestSuite

## Cards whose own text lets them be cast from the graveyard or from exile (CR 113.6b, 601.3b; OwnCasts), and spells with an ability that
## works in the graveyard, with real cards.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const OwnCasts := preload("res://engine/costs/own_casts.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const GY := EngineEnums.ZoneId.GRAVEYARD
const EXILE := EngineEnums.ZoneId.EXILE

const CARDS := ["Gravecrawler", "Skaab Ruinator", "Scourge of Nel Toth", "Squee, Dubious Monarch", "Haakon, Stromgald Scourge", "Eternal Scourge", "Tenacious Underdog",
	"Glimpse the Cosmos", "Worldheart Phoenix", "Hundred-Battle Veteran", "Oathsworn Vampire", "Punishing Fire", "Undead Sprinter", "Risen Executioner",
	"Demonic Embrace", "Skyclave Shade", "Ebondeath, Dracolich", "Marang River Prowler", "Raffine's Guidance", "The Indomitable", "Sproutback Trudge", "Squee, the Immortal",
	"Misthollow Griffin", "Wickerfolk Indomitable", "Helbrute", "Alien Symbiosis"]
const BODIES := ["Grizzly Bears", "Island", "Mountain", "Forest", "Swamp", "Plains", "Hill Giant", "Walking Corpse", "Shock", "Angel's Mercy", "Llanowar Elves"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_own_casts"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _game(mine: Array = [], yard: Array = []) -> RulesEngine:
	var e := Play.new_game(db)
	for n in mine:
		Play.put(e, db, 0, BF, n)
	for n in yard:
		Play.put(e, db, 0, GY, n)
	return e


## Its own way to be cast from where it is: the first one the menu lists, or {}.
func _way(e: RulesEngine, obj: GameObject) -> Dictionary:
	for o in e.kw.affordable_options(0, obj):
		if ((o as Dictionary)["extra"] as Dictionary).has("own_idx"):
			return (o as Dictionary)["extra"]
	return {}


## Casts it that way and lets it resolve; "" or what went wrong.
func _cast(e: RulesEngine, obj: GameObject, targets: Array = [], more: Dictionary = {}) -> String:
	var way := _way(e, obj)
	if way.is_empty():
		return "no way to cast it"
	way = way.duplicate()
	way.merge(more)
	var r := Play.cast(e, 0, obj, targets, way)
	if not r.ok:
		return "refused: %s" % r.error
	if e.state.mode == EngineEnums.EngineMode.PAYING_COSTS:
		return "not paid"
	Play.resolve(e)
	return ""


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


func test_as_long_as() -> void:
	var e := _game([], ["Gravecrawler"])
	Play.lands(e, db, 0, "Swamp", 1)
	var g := (e.state.zones.get_zone(GY, 0) as Zone).object_ids
	var crawler: GameObject = e.state.objects[g[0]]
	assert_eq(_way(e, crawler), {}, "no Zombie")
	assert_false(Play.cast(e, 0, crawler, [], {"mode": "own_cast", "own_idx": 0}).ok)
	assert_false(Play.cast(e, 0, crawler, [], {}).ok, "nor as a plain cast")
	Play.put(e, db, 0, BF, "Walking Corpse")
	assert_eq(_cast(e, crawler), "")
	assert_ne(Play.on_battlefield(e, 0, "Gravecrawler"), null)


func test_printed_cost_still_paid() -> void:
	var e := _game([], ["Skaab Ruinator", "Grizzly Bears", "Hill Giant"])
	Play.lands(e, db, 0, "Island", 3)
	var ruin: GameObject = e.state.objects[(e.state.zones.get_zone(GY, 0) as Zone).object_ids.filter(func(i) -> bool: return (e.state.objects[i].definition as CardDefinition).name == "Skaab Ruinator")[0]]
	assert_eq(_way(e, ruin), {}, "two other creature cards aren't three")
	Play.put(e, db, 0, GY, "Walking Corpse")
	assert_eq(_cast(e, ruin), "")
	assert_ne(Play.on_battlefield(e, 0, "Skaab Ruinator"), null)
	assert_eq((e.state.zones.get_zone(EXILE, 0) as Zone).object_ids.size(), 3)


func test_rather_than_its_mana_cost() -> void:
	var e := _game(["Grizzly Bears", "Hill Giant"])
	Play.lands(e, db, 0, "Swamp", 2)
	assert_eq(_cast(e, Play.put(e, db, 0, GY, "Scourge of Nel Toth")), "")
	assert_ne(Play.on_battlefield(e, 0, "Scourge of Nel Toth"), null)
	assert_eq(Play.count_in(e, GY, 0, "Grizzly Bears") + Play.count_in(e, GY, 0, "Hill Giant"), 2, "both sacrificed")
	var s := _game([], ["Grizzly Bears", "Hill Giant", "Shock"])
	Play.lands(s, db, 0, "Mountain", 4)
	var squee := Play.put(s, db, 0, GY, "Squee, Dubious Monarch")
	assert_eq(_way(s, squee), {}, "four other cards are needed")
	Play.put(s, db, 0, GY, "Island")
	assert_eq(_cast(s, squee), "")
	assert_eq((s.state.zones.get_zone(GY, 0) as Zone).object_ids.size(), 0)


func test_from_nowhere_else() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Swamp", 3)
	var held := Play.put(e, db, 0, HAND, "Haakon, Stromgald Scourge")
	var r := Play.cast(e, 0, held)
	assert_false(r.ok, "not from the hand")
	assert_eq(_cast(e, Play.put(e, db, 0, GY, "Haakon, Stromgald Scourge")), "")
	assert_ne(Play.on_battlefield(e, 0, "Haakon, Stromgald Scourge"), null)


func test_from_exile() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Island", 3)
	assert_eq(_cast(e, Play.put(e, db, 0, EXILE, "Eternal Scourge")), "")
	assert_ne(Play.on_battlefield(e, 0, "Eternal Scourge"), null)
	var s := _game()
	Play.lands(s, db, 0, "Mountain", 3)
	assert_eq(_cast(s, Play.put(s, db, 0, EXILE, "Squee, the Immortal")), "")
	## Someone else's card in exile isn't yours to cast.
	var o := _game()
	Play.lands(o, db, 0, "Island", 3)
	assert_eq(_way(o, Play.put(o, db, 1, EXILE, "Eternal Scourge")), {})


func test_using_its_blitz_ability() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Swamp", 4)
	var before := Play.life(e, 0)
	assert_eq(_cast(e, Play.put(e, db, 0, GY, "Tenacious Underdog")), "")
	var dog := Play.on_battlefield(e, 0, "Tenacious Underdog")
	assert_ne(dog, null)
	assert_eq(Play.life(e, 0), before - 2)
	assert_true(e.has_keyword(dog, "Haste"))
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.CLEANUP)
	assert_eq(Play.on_battlefield(e, 0, "Tenacious Underdog"), null, "sacrificed at the end step")


func test_exiled_afterwards() -> void:
	var e := _game(["Hill Giant"])
	Play.lands(e, db, 0, "Island", 1)
	assert_eq(_cast(e, Play.put(e, db, 0, GY, "Glimpse the Cosmos")), "")
	assert_eq(Play.count_in(e, EXILE, 0, "Glimpse the Cosmos"), 1)
	var h := _game(["Hill Giant"])
	Play.lands(h, db, 0, "Island", 2)
	assert_true(Play.cast(h, 0, Play.put(h, db, 0, HAND, "Glimpse the Cosmos")).ok)
	Play.resolve(h)
	assert_eq(Play.count_in(h, GY, 0, "Glimpse the Cosmos"), 1, "cast from the hand it goes to the graveyard")


func test_enters_with_counters() -> void:
	var e := _game()
	for l in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
		Play.lands(e, db, 0, l, 1)
	assert_eq(_cast(e, Play.put(e, db, 0, GY, "Worldheart Phoenix")), "")
	assert_eq(int(Play.on_battlefield(e, 0, "Worldheart Phoenix").counters.get("+1/+1", 0)), 2)
	var v := _game()
	Play.lands(v, db, 0, "Swamp", 4)
	assert_eq(_cast(v, Play.put(v, db, 0, GY, "Hundred-Battle Veteran")), "")
	var vet := Play.on_battlefield(v, 0, "Hundred-Battle Veteran")
	assert_eq(int(vet.counters.get("finality", 0)), 1)


func test_what_happened_this_turn() -> void:
	var e := _game([], ["Oathsworn Vampire"])
	Play.lands(e, db, 0, "Swamp", 2)
	var vamp: GameObject = e.state.objects[(e.state.zones.get_zone(GY, 0) as Zone).object_ids[0]]
	assert_eq(_way(e, vamp), {})
	e.gain_life(0, 1)
	Play.resolve(e)
	assert_eq(_cast(e, vamp), "")
	assert_true(Play.on_battlefield(e, 0, "Oathsworn Vampire").tapped)
	## A non-Zombie creature died this turn
	var s := _game(["Walking Corpse", "Grizzly Bears"], ["Undead Sprinter"])
	Play.lands(s, db, 0, "Swamp", 1)
	Play.lands(s, db, 0, "Mountain", 1)
	var sprint: GameObject = s.state.objects[(s.state.zones.get_zone(GY, 0) as Zone).object_ids[0]]
	s.state.zones.sacrifice(Play.on_battlefield(s, 0, "Walking Corpse").object_id)
	Play.resolve(s)
	assert_eq(_way(s, sprint), {}, "a Zombie died")
	s.state.zones.sacrifice(Play.on_battlefield(s, 0, "Grizzly Bears").object_id)
	Play.resolve(s)
	assert_eq(_cast(s, sprint), "")
	assert_eq(int(Play.on_battlefield(s, 0, "Undead Sprinter").counters.get("+1/+1", 0)), 1)


func test_costs_more_for_each_other_card() -> void:
	var e := _game([], ["Risen Executioner", "Grizzly Bears", "Hill Giant", "Shock"])
	Play.lands(e, db, 0, "Swamp", 5)
	var ex: GameObject = e.state.objects[(e.state.zones.get_zone(GY, 0) as Zone).object_ids.filter(func(i) -> bool: return (e.state.objects[i].definition as CardDefinition).name == "Risen Executioner")[0]]
	assert_eq(_way(e, ex), {}, "six mana with two other creature cards")
	Play.lands(e, db, 0, "Swamp", 1)
	assert_eq(_cast(e, ex), "")
	assert_ne(Play.on_battlefield(e, 0, "Risen Executioner"), null)


func test_aura_with_more_costs() -> void:
	var e := _game(["Grizzly Bears"])
	Play.lands(e, db, 0, "Swamp", 3)
	var bear := Play.on_battlefield(e, 0, "Grizzly Bears")
	var embrace := Play.put(e, db, 0, GY, "Demonic Embrace")
	assert_eq(_way(e, embrace), {}, "no card to discard")
	Play.put(e, db, 0, HAND, "Shock")
	assert_eq(_cast(e, embrace, [bear.object_id]), "")
	assert_eq(Play.life(e, 0), 37)
	assert_eq(Play.count_in(e, GY, 0, "Shock"), 1)
	assert_eq(e.power_of(bear), 5)


func test_when_a_land_enters() -> void:
	var e := _game([], ["Skyclave Shade"])
	Play.lands(e, db, 0, "Swamp", 2)
	var shade: GameObject = e.state.objects[(e.state.zones.get_zone(GY, 0) as Zone).object_ids[0]]
	assert_eq(e.kw.affordable_options(0, shade), [])
	e.submit(Fixtures.play_land(0, Play.put(e, db, 0, HAND, "Swamp").object_id))
	Play.resolve(e)
	assert_false(e.kw.affordable_options(0, shade).is_empty(), "it may be cast this turn")
	assert_true(Play.cast(e, 0, shade).ok)
	Play.resolve(e)
	assert_ne(Play.on_battlefield(e, 0, "Skyclave Shade"), null)


func test_cast_as_the_trigger_resolves() -> void:
	var e := _game([], ["Sproutback Trudge"])
	Play.lands(e, db, 0, "Forest", 2)
	e.gain_life(0, 7)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_ne(Play.on_battlefield(e, 0, "Sproutback Trudge"), null, "for {G}{G} after gaining 7 life")
	var n := _game([], ["Sproutback Trudge"])
	Play.lands(n, db, 0, "Forest", 9)
	Play.to_step(n, EngineEnums.Step.END)
	Play.resolve(n)
	assert_eq(Play.on_battlefield(n, 0, "Sproutback Trudge"), null, "no life gained")


func test_punishing_fire_comes_back() -> void:
	var e := _game([], ["Punishing Fire"])
	Play.lands(e, db, 0, "Mountain", 1)
	e.gain_life(0, 1)
	Play.resolve(e)
	assert_eq(Play.count_in(e, GY, 0, "Punishing Fire"), 1, "only when an opponent gains life")
	e.gain_life(1, 1)
	Play.resolve(e)
	assert_eq(Play.count_in(e, HAND, 0, "Punishing Fire"), 1)
	## On the battlefield or in a hand the ability does nothing; cast, it only deals its damage.
	Play.lands(e, db, 0, "Mountain", 2)
	assert_true(Play.cast(e, 0, e.state.objects[(e.state.zones.get_zone(HAND, 0) as Zone).object_ids[0]], [TargetingManager.PLAYER_ID_BASE + 1]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39)
