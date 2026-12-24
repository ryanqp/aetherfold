@tool
extends McpTestSuite

## Real cards that use a creature's, a card's or a spell's own numbers ("its mana value", "equal to its power", "with lesser power"), sentences
## that go on with "Otherwise, ...", and "if it was attacking / had a counter on it" (StatWords, StatEffects, IfWords, CR 608.2h last known
## information).

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND
const LIB := EngineEnums.ZoneId.LIBRARY
const EXILE := EngineEnums.ZoneId.EXILE

const CARDS := ["Terror of the Peaks", "Artifact Mutation", "Overclocked Electromancer", "Shelinda, Yevon Acolyte", "Orcish Squatters", "Narset of the Ancient Way",
	"Razorgrass Invoker", "Infernal Reckoning", "Too Greedily, Too Deep", "Monkey Cage", "Insatiable Appetite", "Shackle Slinger", "Garna, Bloodfist of Keld",
	"Zurgo Stormrender", "Koll, the Forgemaster", "Bogardan Phoenix", "Hidetsugu and Kairi", "Dinosaur Egg", "Frenzied Fugue", "Assault Suit", "Field of the Dead",
	"Adaptive Training Post", "Blowfly Infestation", "Tribute to the World Tree", "Vial Smasher the Fierce", "Spinal Embrace", "Guildsworn Prowler", "Flubs, the Fool",
	"Augury Adept", "Angelic Destiny"]
const PARTIAL := ["Narset of the Ancient Way", "Assault Suit", "Dinosaur Egg", "Overclocked Electromancer", "Hidetsugu and Kairi", "Terror of the Peaks"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Memnite", "Lightning Bolt", "Shock", "Craw Wurm", "Unsummon", "Giant Growth", "Llanowar Elves", "Shivan Dragon",
	"Mind Stone", "Bonesplitter", "Air Elemental", "Zodiac Goat", "Centaur Courser", "Murder", "Opt", "Wastes", "Raise the Alarm", "Gilded Goose", "Fugitive Wizard",
	"Plains", "Island", "Mountain", "Forest", "Swamp"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_stat_words"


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


func _hand(e: RulesEngine, pid: int) -> int:
	return (e.state.zones.get_zone(HAND, pid) as Zone).object_ids.size()


func test_all_read() -> void:
	for n in CARDS:
		var def := db.definition_for(n)
		assert_true(def != null, "%s is in the catalog" % n)
		if not n in PARTIAL:
			assert_eq(db.unread_lines(def).size(), 0, "%s: %s" % [n, db.unread_lines(def)])


func test_terror_of_the_peaks_deals_the_newcomers_power() -> void:
	var e := _game()
	_bf(e, 0, "Terror of the Peaks")
	Play.resolve(e)
	var before := _life(e, 1)
	_cast(e, 0, "Craw Wurm", [], {}, func(d: PlayerDecision) -> Variant: return TargetingManager.encode_player(1))
	assert_eq(_life(e, 1), before - 6, "six from the Wurm")


func test_artifact_mutation_counts_mana_value() -> void:
	var e := _game()
	var stone := _bf(e, 1, "Mind Stone")
	_cast(e, 0, "Artifact Mutation", [stone.object_id])
	assert_false(_there(e, stone), "destroyed")
	assert_eq(Play.tokens(e, 0), 2, "two Saprolings")


func test_monkey_cage_counts_the_creature_that_entered() -> void:
	var e := _game()
	var cage := _bf(e, 0, "Monkey Cage")
	Play.resolve(e)
	_cast(e, 1, "Memnite") if e.state.active_player_id == 1 else _cast(e, 0, "Hill Giant")
	assert_false(_there(e, cage), "sacrificed")
	assert_eq(Play.tokens(e, 0), 4, "Hill Giant's mana value, not the Cage's")


func test_infernal_reckoning_gains_the_exiled_power() -> void:
	var e := _game()
	var body := _bf(e, 1, "Memnite")
	e.add_counters(body, "+1/+1", 3, 1)
	var before := _life(e, 0)
	_cast(e, 0, "Infernal Reckoning", [body.object_id])
	assert_false(_there(e, body), "exiled")
	assert_eq(_life(e, 0), before + 4, "its power as it left")


func test_too_greedily_too_deep_uses_the_returned_creature() -> void:
	var e := _game()
	var giant := _bf(e, 1, "Hill Giant")
	var dragon := _bf(e, 1, "Shivan Dragon")
	var buried := Play.put(e, db, 1, GY, "Centaur Courser")
	_cast(e, 0, "Too Greedily, Too Deep", [buried.object_id])
	assert_true(Play.on_battlefield(e, 0, "Centaur Courser") != null, "under your control")
	assert_false(_there(e, giant), "three damage")
	assert_true(_there(e, dragon), "the Dragon survives three")


func test_razorgrass_invoker_both_get_bigger() -> void:
	var e := _game()
	var invoker := _bf(e, 0, "Razorgrass Invoker")
	var bears := _bf(e, 0, "Grizzly Bears")
	var done := Play.activate(e, 0, invoker, Play.ability(invoker), [bears.object_id])
	assert_true(done.ok, done.error)
	Play.resolve(e)
	assert_eq(e.power_of(invoker), 7, "itself")
	assert_eq(e.power_of(bears), 5, "and the Bears")


func test_narset_deals_the_discarded_cards_mana_value() -> void:
	var e := _game()
	e.interactive_seats = [0]
	var narset := _bf(e, 0, "Narset of the Ancient Way")
	narset.counters["loyalty"] = 4
	var giant := _bf(e, 1, "Hill Giant")
	Play.put(e, db, 0, HAND, "Centaur Courser")
	var minus: Ability = null
	for a in (narset.definition as CardDefinition).abilities:
		if (a as Ability).kind == &"ACTIVATED" and (a as Ability).text.contains("discard a card"):
			minus = a
	var done := Play.activate(e, 0, narset, minus)
	assert_true(done.ok, done.error)
	Play.resolve(e, func(d: PlayerDecision) -> Variant:
		if d.kind == &"OPTIONAL_YES_NO":
			return true
		for c in d.candidates:
			var id := int((c as Dictionary).get("id", 0)) if c is Dictionary else int(c)
			var o: GameObject = e.state.objects.get(id)
			if o != null and (o == giant or (o.definition as CardDefinition).name == "Centaur Courser"):
				return c
		return d.candidates[0])
	assert_false(_there(e, giant), "three damage")


func test_orcish_squatters_takes_a_land_and_deals_nothing() -> void:
	var e := _game()
	var orc := _bf(e, 0, "Orcish Squatters")
	var land := _bf(e, 1, "Wastes")
	Play.resolve(e)
	var before := _life(e, 1)
	var error := Play.combat(e, [orc], {}, EngineEnums.Step.POSTCOMBAT_MAIN, func(d: PlayerDecision) -> Variant:
		if d.kind == &"OPTIONAL_YES_NO":
			return true
		return land.object_id if d.candidates.has(land.object_id) else (d.candidates[0] if not d.candidates.is_empty() else null))
	assert_eq(error, "", "the attack")
	var stolen := 0
	for id in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects[id]
		stolen += 1 if o.owner_id == 1 and o.controller_id == 0 else 0
	assert_eq(stolen, 1, "one of their lands")
	assert_eq(_life(e, 1), before, "no combat damage")


func test_electromancer_doubles_its_power() -> void:
	var e := _game()
	var wiz := _bf(e, 0, "Overclocked Electromancer")
	e.add_counters(wiz, "+1/+1", 1, 0)
	Play.resolve(e)
	var before := _life(e, 1)
	assert_eq(Play.combat(e, [wiz]), "", "the attack")
	assert_eq(_life(e, 1), before - 6, "3 doubled")


func test_vial_smasher_first_spell_only() -> void:
	var e := _game()
	_bf(e, 0, "Vial Smasher the Fierce")
	Play.resolve(e)
	var before := _life(e, 1)
	_cast(e, 0, "Hill Giant")
	assert_eq(_life(e, 1), before - 4, "mana value 4")
	_cast(e, 0, "Craw Wurm")
	assert_eq(_life(e, 1), before - 4, "only the first spell")


func test_spinal_embrace_gains_its_toughness() -> void:
	var e := _game()
	var elemental := _bf(e, 1, "Air Elemental")
	elemental.tapped = true
	var attacker := _bf(e, 0, "Grizzly Bears")
	Play.resolve(e)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	var done := Play.cast(e, 0, Play.put(e, db, 0, HAND, "Spinal Embrace"), [elemental.object_id])
	assert_true(done.ok, done.error)
	Play.resolve(e)
	assert_eq(elemental.controller_id, 0, "yours for now")
	assert_true(e.has_keyword(elemental, "Haste") and not elemental.tapped, "ready")
	var before := _life(e, 0)
	Play.to_step(e, EngineEnums.Step.CLEANUP)
	assert_false(_there(e, elemental), "sacrificed")
	assert_eq(_life(e, 0), before + 4, "its toughness")
	assert_true(_there(e, attacker), "")


func test_augury_adept_uses_the_revealed_card() -> void:
	var e := _game()
	var adept := _bf(e, 0, "Augury Adept")
	Play.resolve(e)
	Play.put(e, db, 0, LIB, "Shivan Dragon")
	var lib: Zone = e.state.zones.get_zone(LIB, 0)
	var dragon := int(lib.object_ids.filter(func(id: int) -> bool: return (e.state.objects[id].definition as CardDefinition).name == "Shivan Dragon")[0])
	lib.object_ids.erase(dragon)
	lib.object_ids.insert(0, dragon)
	var before := _life(e, 0)
	assert_eq(Play.combat(e, [adept]), "", "the attack")
	assert_eq(Play.count_in(e, HAND, 0, "Shivan Dragon"), 1, "into the hand")
	assert_eq(_life(e, 0), before + 6, "the Dragon's mana value")


func test_hidetsugu_and_kairi_dying() -> void:
	var e := _game()
	var hk := _bf(e, 0, "Hidetsugu and Kairi")
	Play.resolve(e)
	Play.put(e, db, 0, LIB, "Hill Giant")
	var lib: Zone = e.state.zones.get_zone(LIB, 0)
	var giant := int(lib.object_ids.filter(func(id: int) -> bool: return (e.state.objects[id].definition as CardDefinition).name == "Hill Giant")[0])
	lib.object_ids.erase(giant)
	lib.object_ids.insert(0, giant)
	var before := _life(e, 1)
	e.state.zones.move(hk.object_id, GY, 0)
	Play.resolve(e)
	assert_eq(_life(e, 1), before - 4, "Hill Giant's mana value")
	assert_eq(Play.count_in(e, EXILE, 0, "Hill Giant"), 1, "exiled")


func test_every_combat_rule_word_means_something() -> void:
	var words := RulesEngine.CombatRules.CombatWords
	for row in words.PLAIN:
		for kw in row[1]:
			assert_true(words.is_rule(str(kw)), "%s is taken for an ordinary keyword" % kw)
			assert_false(words.parse(words.settle(str(kw), 0)).is_empty(), "%s does nothing" % kw)


# --- Otherwise ---------------------------------------------------------------------------------------------------------------------------------

func test_shelinda_smaller_or_not() -> void:
	var e := _game()
	var shelinda := _bf(e, 0, "Shelinda, Yevon Acolyte")
	Play.resolve(e)
	_cast(e, 0, "Llanowar Elves")
	assert_eq(e.power_of(Play.on_battlefield(e, 0, "Llanowar Elves")), 2, "smaller: the counter goes on it")
	assert_eq(e.power_of(shelinda), 2, "not on Shelinda")
	_cast(e, 0, "Hill Giant")
	assert_eq(e.power_of(Play.on_battlefield(e, 0, "Hill Giant")), 3, "bigger: none")
	assert_eq(e.power_of(shelinda), 3, "on Shelinda instead")


func test_tribute_to_the_world_tree() -> void:
	var e := _game()
	_bf(e, 0, "Tribute to the World Tree")
	Play.resolve(e)
	_cast(e, 0, "Grizzly Bears")
	assert_eq(e.power_of(Play.on_battlefield(e, 0, "Grizzly Bears")), 4, "two counters and still no card (it was small as the ability resolved)")
	assert_eq(_hand(e, 0), 0, "no card")
	_cast(e, 0, "Hill Giant")
	assert_eq(_hand(e, 0), 1, "a card")
	assert_eq(e.power_of(Play.on_battlefield(e, 0, "Hill Giant")), 3, "no counters")


func test_insatiable_appetite_with_and_without_food() -> void:
	var e := _game()
	var bears := _bf(e, 0, "Grizzly Bears")
	_cast(e, 0, "Insatiable Appetite", [bears.object_id])
	assert_eq(e.power_of(bears), 5, "no Food")
	var f := _game()
	var other := _bf(f, 0, "Grizzly Bears")
	_cast(f, 0, "Gilded Goose")
	assert_eq(Play.tokens(f, 0), 1, "a Food")
	_cast(f, 0, "Insatiable Appetite", [other.object_id])
	assert_eq(f.power_of(other), 7, "with the Food")
	assert_eq(Play.tokens(f, 0), 0, "eaten")


func test_shackle_slinger_taps_or_stuns() -> void:
	for tapped in [false, true]:
		var e := _game()
		_bf(e, 0, "Shackle Slinger")
		var giant := _bf(e, 1, "Hill Giant")
		giant.tapped = tapped
		Play.resolve(e)
		_cast(e, 0, "Memnite")
		_cast(e, 0, "Llanowar Elves")
		assert_true(giant.tapped, "tapped now")
		assert_eq(int(giant.counters.get("stun", 0)), 1 if tapped else 0, "a stun counter only if it was tapped already")


func test_flubs_hand_or_no_hand() -> void:
	var e := _game()
	_bf(e, 0, "Flubs, the Fool")
	Play.resolve(e)
	_cast(e, 0, "Memnite")
	assert_eq(_hand(e, 0), 1, "an empty hand: a card")
	Play.put(e, db, 0, HAND, "Craw Wurm")
	_cast(e, 0, "Memnite")
	assert_eq(_hand(e, 0), 1, "otherwise one is discarded")


# --- As it left --------------------------------------------------------------------------------------------------------------------------------

func test_garna_attacking_or_not() -> void:
	var e := _game()
	_bf(e, 0, "Garna, Bloodfist of Keld")
	var bears := _bf(e, 0, "Grizzly Bears")
	var goat := _bf(e, 0, "Memnite")
	var wall := _bf(e, 1, "Hill Giant")
	Play.resolve(e)
	var life := _life(e, 1)
	e.state.zones.move(goat.object_id, GY, 0)
	Play.resolve(e)
	assert_eq(_life(e, 1), life - 1, "it wasn't attacking: one damage")
	assert_eq(_hand(e, 0), 0, "no card")
	assert_eq(Play.combat(e, [bears], {bears: wall}), "", "the attack")
	assert_false(_there(e, bears), "it died attacking")
	assert_eq(_hand(e, 0), 1, "a card")
	assert_eq(_life(e, 1), life - 1, "no damage")


func test_koll_brings_back_what_was_equipped() -> void:
	var e := _game()
	_bf(e, 0, "Koll, the Forgemaster")
	var bears := _bf(e, 0, "Grizzly Bears")
	var plain := _bf(e, 0, "Memnite")
	_bf(e, 0, "Bonesplitter").attached_to = bears.object_id
	Play.resolve(e)
	_cast(e, 0, "Murder", [plain.object_id])
	assert_eq(Play.count_in(e, GY, 0, "Memnite"), 1, "nothing on it: it stays dead")
	_cast(e, 0, "Murder", [bears.object_id])
	assert_eq(Play.count_in(e, HAND, 0, "Grizzly Bears"), 1, "it was equipped")


func test_bogardan_phoenix_comes_back_once() -> void:
	var e := _game()
	var bird := _bf(e, 0, "Bogardan Phoenix")
	Play.resolve(e)
	_cast(e, 0, "Murder", [bird.object_id])
	var again := Play.on_battlefield(e, 0, "Bogardan Phoenix")
	assert_true(again != null, "back")
	assert_eq(int(again.counters.get("death", 0)), 1, "with a death counter")
	_cast(e, 0, "Murder", [again.object_id])
	assert_true(Play.on_battlefield(e, 0, "Bogardan Phoenix") == null, "not a second time")
	assert_eq(Play.count_in(e, EXILE, 0, "Bogardan Phoenix"), 1, "exiled")


func test_blowfly_infestation_needs_the_counter() -> void:
	var e := _game()
	_bf(e, 0, "Blowfly Infestation")
	var sick := _bf(e, 1, "Memnite")
	var well := _bf(e, 1, "Llanowar Elves")
	var big := _bf(e, 1, "Craw Wurm")
	Play.resolve(e)
	e.state.zones.move(well.object_id, GY, 1)
	Play.resolve(e, func(_d: PlayerDecision) -> Variant: return big.object_id)
	assert_eq(int(big.counters.get("-1/-1", 0)), 0, "no counter, nothing happens")
	e.add_counters(sick, "-1/-1", 1, 0)
	e.sba.check(e)
	Play.resolve(e, func(_d: PlayerDecision) -> Variant: return big.object_id)
	assert_eq(int(big.counters.get("-1/-1", 0)), 1, "it passes on")


func test_guildsworn_prowler_blocking_or_not() -> void:
	var e := _game()
	var prowler := _bf(e, 0, "Guildsworn Prowler")
	Play.resolve(e)
	_cast(e, 0, "Murder", [prowler.object_id])
	assert_eq(_hand(e, 0), 1, "it wasn't blocking")


func test_dinosaur_egg_toughness_as_it_died() -> void:
	var e := _game()
	var egg := _bf(e, 0, "Dinosaur Egg")
	Play.resolve(e)
	for n in ["Centaur Courser", "Hill Giant"]:
		Play.put(e, db, 0, LIB, n)
	var lib: Zone = e.state.zones.get_zone(LIB, 0)
	for n2 in ["Centaur Courser", "Hill Giant"]:
		var id := int(lib.object_ids.filter(func(o: int) -> bool: return (e.state.objects[o].definition as CardDefinition).name == n2)[0])
		lib.object_ids.erase(id)
		lib.object_ids.insert(0, id)
	_cast(e, 0, "Murder", [egg.object_id])
	assert_true(Play.on_battlefield(e, 0, "Centaur Courser") != null or Play.count_in(e, HAND, 0, "Centaur Courser") == 1, "discover 3 passes Hill Giant and finds the Courser")


# --- What it's on ------------------------------------------------------------------------------------------------------------------------------

func test_frenzied_fugue_borrows_it_each_turn() -> void:
	var e := _game()
	var giant := _bf(e, 1, "Hill Giant")
	giant.tapped = true
	_cast(e, 0, "Frenzied Fugue", [giant.object_id])
	assert_eq(giant.controller_id, 0, "yours")
	assert_false(giant.tapped, "untapped")
	assert_true(e.has_keyword(giant, "Haste"), "with haste")


func test_angelic_destiny_returns_in_a_real_game() -> void:
	var e := _game()
	var bears := _bf(e, 0, "Grizzly Bears")
	_cast(e, 0, "Angelic Destiny", [bears.object_id])
	assert_eq(e.power_of(bears), 6, "+4/+4")
	_cast(e, 0, "Murder", [bears.object_id])
	assert_false(_there(e, bears), "dead")
	assert_eq(Play.count_in(e, HAND, 0, "Angelic Destiny"), 1, "back in the hand")


# --- Counting ----------------------------------------------------------------------------------------------------------------------------------

func test_field_of_the_dead_needs_seven_names() -> void:
	var e := _game()
	_bf(e, 0, "Field of the Dead")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0, "six names")
	_bf(e, 0, "Island")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 0, "still six")
	_bf(e, 0, "Wastes")
	Play.resolve(e)
	assert_eq(Play.tokens(e, 0), 1, "seven different names")


func test_adaptive_training_post_stops_at_three() -> void:
	var e := _game()
	var post := _bf(e, 0, "Adaptive Training Post")
	post.counters["charge"] = 2
	Play.resolve(e)
	_cast(e, 0, "Opt")
	assert_eq(int(post.counters.get("charge", 0)), 3, "a third")
	_cast(e, 0, "Opt")
	assert_eq(int(post.counters.get("charge", 0)), 3, "never a fourth")
