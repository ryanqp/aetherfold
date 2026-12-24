@tool
extends McpTestSuite

## Seventieth group of December 2026 wordings, played with real catalog cards: the caster names X (CR 601.2b); limits that are
## counted ("mana value X or less", CR 107.3); cost changes by target, turn and what has happened ("costs {2} less to cast if ...",
## CR 601.2f); "exile it instead" on the back of a disturb card; "all creatures able to block it do so" (CR 509.1c); power checks that
## count counters; lords of two tribes; X/X tokens with a real power and toughness (CR 111.3).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Repeal", "Entrancing Melody", "Pernicious Deed", "Green Sun's Zenith", "Mausoleum Secrets", "Killian, Ink Duelist", "Icefall Regent",
	"Ghalta, Primal Hunger", "Shadow in the Warp", "Red Alert!", "Count Nefaria", "Seize the Secrets", "Moonrager's Slash", "Alluring Scent", "Lure",
	"Colossal Majesty", "Beloved Beggar // Generous Soul", "Nightpack Ambusher", "Master Trinketeer", "Shark Typhoon", "Grizzly Bears", "Hill Giant",
	"Llanowar Elves", "Elvish Mystic", "Craw Wurm", "Lightning Bolt", "Murder", "Divination", "Ornithopter", "Sol Ring", "Village Rites", "Young Wolf", "Ratchet Bomb", "All Is Dust", "Mayhem Devil",
	"Plains", "Island", "Swamp", "Mountain", "Forest"]

const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVE := EngineEnums.ZoneId.GRAVEYARD
const LIB := EngineEnums.ZoneId.LIBRARY

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch70"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _bf(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, BF, card_name)


func _hand(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, HAND, card_name)


## The generic part of what `obj` costs its owner now.
func _generic(engine: RulesEngine, obj: GameObject) -> int:
	return engine.effective_cost(obj.owner_id, obj).generic


# --- X and counted limits -------------------------------------------------------------------------------------------------------

func test_a_person_is_offered_each_payable_x() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 4)
	var spell := _hand(engine, 0, "Repeal")
	var xs: Array = engine.kw.x_choices(0, spell)
	assert_eq(xs, [3, 2, 1, 0], "four Islands pay for X up to 3")
	var labels: Array = engine.kw.cast_options(0, spell).map(func(o) -> String: return str(o.get("label", "")))
	assert_true(labels.has("Cast with X = 2"), str(labels))


func test_repeal_takes_only_the_named_mana_value() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 5)
	var bears := _bf(engine, 1, "Grizzly Bears")
	var giant := _bf(engine, 1, "Hill Giant")
	var spell := _hand(engine, 0, "Repeal")
	assert_false(Play.cast(engine, 0, spell, [giant.object_id], {"x": 2}).ok, "mana value 4 isn't 2")
	engine = Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 5)
	bears = _bf(engine, 1, "Grizzly Bears")
	spell = _hand(engine, 0, "Repeal")
	assert_true(Play.cast(engine, 0, spell, [bears.object_id], {"x": 2}).ok, "mana value 2 is")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, HAND, 1, "Grizzly Bears"), 1)


func test_pernicious_deed_destroys_up_to_x() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 2)
	var deed := _bf(engine, 0, "Pernicious Deed")
	_bf(engine, 1, "Grizzly Bears")
	_bf(engine, 1, "Hill Giant")
	_bf(engine, 1, "Sol Ring")
	assert_true(Play.activate(engine, 0, deed, Play.ability(deed), [], {"x": 2}).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, GRAVE, 1, "Grizzly Bears"), 1)
	assert_eq(Play.count_in(engine, GRAVE, 1, "Sol Ring"), 1)
	assert_true(Play.on_battlefield(engine, 1, "Hill Giant") != null, "mana value 4 is more than 2")
	assert_eq(Play.count_in(engine, BF, 0, "Swamp"), 2, "lands aren't touched")


func test_green_suns_zenith_finds_only_what_x_allows() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Forest", 3)
	Play.put(engine, db, 0, LIB, "Craw Wurm")
	Play.put(engine, db, 0, LIB, "Grizzly Bears")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Green Sun's Zenith"), [], {"x": 2}).ok)
	Play.resolve(engine)
	assert_true(Play.on_battlefield(engine, 0, "Grizzly Bears") != null)
	assert_true(Play.on_battlefield(engine, 0, "Craw Wurm") == null, "mana value 6 is more than 2")


func test_mausoleum_secrets_counts_the_graveyard() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 2)
	Play.put(engine, db, 0, GRAVE, "Grizzly Bears")
	Play.put(engine, db, 0, LIB, "Murder")
	Play.put(engine, db, 0, LIB, "Village Rites")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Mausoleum Secrets")).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, HAND, 0, "Village Rites"), 1, "one creature card: mana value 1 or less")
	assert_eq(Play.count_in(engine, HAND, 0, "Murder"), 0)


# --- What a spell costs ---------------------------------------------------------------------------------------------------------

func test_ghalta_costs_less_for_power_on_the_battlefield() -> void:
	var engine := Play.new_game(db)
	var ghalta := _hand(engine, 0, "Ghalta, Primal Hunger")
	assert_eq(_generic(engine, ghalta), 10)
	var wurm := _bf(engine, 0, "Craw Wurm")
	assert_eq(_generic(engine, ghalta), 4)
	wurm.counters["+1/+1"] = 1
	assert_eq(_generic(engine, ghalta), 3, "power as it is now")


func test_first_creature_spell_each_turn() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 0, "Shadow in the Warp")
	Play.lands(engine, db, 0, "Forest", 6)
	var first := _hand(engine, 0, "Craw Wurm")
	var second := _hand(engine, 0, "Craw Wurm")
	assert_eq(_generic(engine, first), 2)
	assert_true(Play.cast(engine, 0, first).ok)
	Play.resolve(engine)
	assert_eq(_generic(engine, second), 4, "only the first one")


func test_costs_less_after_a_sacrifice_or_a_crime() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 1)
	Play.lands(engine, db, 0, "Mountain", 1)
	var wolf := _bf(engine, 0, "Grizzly Bears")
	var count := _hand(engine, 0, "Count Nefaria")
	var secrets := _hand(engine, 0, "Seize the Secrets")
	var before := _generic(engine, count)
	var before2 := _generic(engine, secrets)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Village Rites"), [], {"cost_picks": [wolf.object_id]}).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, GRAVE, 0, "Grizzly Bears"), 1, "sacrificed")
	assert_eq(_generic(engine, count), before - 3)
	assert_eq(_generic(engine, secrets), before2, "a sacrifice is no crime")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Lightning Bolt"), [TargetingManager.encode_player(1)]).ok)
	Play.resolve(engine)
	assert_eq(_generic(engine, secrets), before2 - 1, "targeting an opponent is")


func test_costs_less_when_it_targets_a_creature() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 0, "Killian, Ink Duelist")
	Play.lands(engine, db, 0, "Swamp", 2)
	var bears := _bf(engine, 1, "Grizzly Bears")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Murder"), [bears.object_id]).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, GRAVE, 1, "Grizzly Bears"), 1, "{1}{B}{B} for {B}{B}")


func test_costs_more_for_the_opponent_who_targets_it() -> void:
	var engine := Play.new_game(db)
	var regent := _bf(engine, 1, "Icefall Regent")
	Play.resolve(engine)
	Play.lands(engine, db, 0, "Mountain", 2)
	var bolt := _hand(engine, 0, "Lightning Bolt")
	Play.cast(engine, 0, bolt, [regent.object_id])
	assert_true((engine.state.stack as MagicStack).is_empty(), "two Mountains don't pay {R} and {2} more")
	engine = Play.new_game(db)
	regent = _bf(engine, 1, "Icefall Regent")
	Play.resolve(engine)
	Play.lands(engine, db, 0, "Mountain", 3)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Lightning Bolt"), [regent.object_id]).ok)
	assert_false((engine.state.stack as MagicStack).is_empty(), "three do")


# --- Replacement, blocking, conditions --------------------------------------------------------------------------------------------

func test_disturbed_back_is_exiled_instead() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Plains", 6)
	var beggar := Play.put(engine, db, 0, GRAVE, "Beloved Beggar // Generous Soul")
	assert_true(Play.cast(engine, 0, beggar, [], {"mode": "disturb"}).ok)
	Play.resolve(engine)
	var soul := Play.on_battlefield(engine, 0, "Generous Soul")
	assert_true(soul != null, "it entered transformed")
	if soul == null:
		return
	engine.state.zones.move(soul.object_id, GRAVE, 0)
	var ex: Zone = engine.state.zones.get_zone(EXILE, 0)
	var gy: Zone = engine.state.zones.get_zone(GRAVE, 0)
	assert_eq(ex.object_ids.size() if ex != null else 0, 1)
	assert_eq(gy.object_ids.size(), 0)


func test_alluring_scent_lures_until_end_of_turn() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Forest", 3)
	var bears := _bf(engine, 0, "Grizzly Bears")
	assert_false(engine.lures_blockers(bears))
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Alluring Scent"), [bears.object_id]).ok)
	Play.resolve(engine)
	assert_true(engine.lures_blockers(bears))
	engine.state.turn_number += 1
	assert_false(engine.lures_blockers(bears), "this turn only")


func test_lure_works_from_the_aura() -> void:
	var engine := Play.new_game(db)
	var bears := _bf(engine, 0, "Grizzly Bears")
	var lure := _bf(engine, 0, "Lure")
	lure.attached_to = bears.object_id
	assert_true(engine.lures_blockers(bears))


func test_power_four_or_greater_counts_counters() -> void:
	var engine := Play.new_game(db)
	var bears := _bf(engine, 0, "Grizzly Bears")
	var cond := {"power_any_min": 4}
	assert_false(engine.state.layers._more_conditions(engine.state, bears, 0, cond))
	bears.counters["+1/+1"] = 2
	assert_true(engine.state.layers._more_conditions(engine.state, bears, 0, cond), "a 2/2 with two +1/+1 counters has power 4")


func test_lord_of_two_tribes() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 0, "Nightpack Ambusher")
	var wolf := _bf(engine, 0, "Young Wolf")
	var bears := _bf(engine, 0, "Grizzly Bears")
	assert_eq(engine.power_of(wolf), 2)
	assert_eq(engine.power_of(bears), 2, "not a Wolf or a Werewolf")


func test_x_x_token_has_its_own_size() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 0, "Shark Typhoon")
	Play.lands(engine, db, 0, "Island", 3)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Divination")).ok)
	Play.resolve(engine)
	var shark := Play.on_battlefield(engine, 0, "Shark")
	assert_true(shark != null, "a Shark")
	if shark == null:
		return
	assert_eq(engine.power_of(shark), 3)
	assert_eq(int(shark.counters.get("+1/+1", 0)), 0, "3/3 by itself, not a 0/0 with counters")


func test_ratchet_bomb_counts_the_counters_it_left_with() -> void:
	var engine := Play.new_game(db)
	var bomb := _bf(engine, 0, "Ratchet Bomb")
	bomb.counters["charge"] = 2
	_bf(engine, 1, "Grizzly Bears")
	_bf(engine, 1, "Sol Ring")
	var blow := _ability_with(bomb, "Destroy each")
	assert_true(blow != null)
	assert_true(Play.activate(engine, 0, bomb, blow).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, GRAVE, 1, "Grizzly Bears"), 1, "two counters: mana value 2")
	assert_true(Play.on_battlefield(engine, 1, "Sol Ring") != null, "mana value 1 isn't")


func _ability_with(o: GameObject, text: String) -> Ability:
	for a in (o.definition as CardDefinition).abilities:
		if (a as Ability).text.contains(text):
			return a
	return null


## A creature sacrificed to pay for a spell is a sacrifice (CR 701.21), and so is one lost to "each player sacrifices".
func test_every_sacrifice_is_seen() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 0, "Mayhem Devil")
	_bf(engine, 0, "Grizzly Bears")
	Play.lands(engine, db, 0, "Swamp", 1)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Village Rites")).ok)
	engine.process_zone_events()
	assert_eq(engine.state.players[0].sacrificed_this_turn.size(), 1)
	var before := Play.life(engine, 1)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), before - 1, "Mayhem Devil saw it")


func test_all_is_dust_sacrifices() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 1, "Grizzly Bears")
	_bf(engine, 1, "Ornithopter")
	Play.lands(engine, db, 0, "Island", 7)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "All Is Dust")).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, GRAVE, 1, "Grizzly Bears"), 1)
	assert_true(Play.on_battlefield(engine, 1, "Ornithopter") != null, "colorless")
	assert_eq(engine.state.players[1].sacrificed_this_turn.size(), 1)
