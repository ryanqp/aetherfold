@tool
extends McpTestSuite

## Keyword lines whose cost, number or quality isn't the usual one (batch 73), played with real catalog cards: affinity, landwalk,
## hexproof and protection from a quality, costs that aren't mana (equip, ward, echo, kicker, buyback, flashback, morph, cycling, evoke),
## suspend X, reinforce, champion, Auras and Equipment that become illegal, and the keywords of a two-sided card's other side.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Frogmite", "Knight of Grace", "Doom Blade", "Swords to Plowshares", "River Boa", "Lord of Atlantis", "Silvergill Adept", "Bloodthorn Flail",
	"Rakdos Headliner", "Aboroth", "Braid of Fire", "Lightning Crafter", "Goblin Piker", "Delver of Secrets // Insectile Aberration",
	"Westvale Abbey // Ormendahl, Profane Prince", "Pacifism", "Baneslayer Angel", "Shivan Dragon", "Mosquito Guard", "Swell of Courage", "Constant Mists",
	"Deep Analysis", "Zombie Cutthroat", "Street Wraith", "Edge of Autumn", "Solitude", "Phyrexian Scuta", "Vicious Offering", "Roiling Horror",
	"Arcbound Wanderer", "Petrified Wood-Kin", "Sunset Saboteur", "Vein Ripper", "Grizzly Bears", "Hill Giant", "Lightning Bolt", "Ornithopter",
	"White Knight", "Black Knight", "Arcbound Worker", "Simic Initiate", "Training Grounds", "Fluctuator", "Bureau Headmaster", "Boseiju, Who Endures", "Undying Evil",
	"Bria, Riptide Rogue", "Krosan Tusker", "Capsize", "Memory Crystal", "Pteramander", "Suppression Field", "Raft Security Officer", "Lost Monarch of Ifnir", "Llanowar Elves",
	"Chronomaton", "Prodigal Sorcerer", "Oppressive Rays", "Divination", "Karumonix, the Rat King", "Typhoid Rats", "Bonesplitter", "Air Elemental", "Walking Corpse", "Isamaru, Hound of Konda", "Weakness",
	"Plains", "Island", "Swamp", "Mountain", "Forest"]

const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVE := EngineEnums.ZoneId.GRAVEYARD

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch73"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _bf(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, BF, card_name)


func _hand(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, HAND, card_name)


func _can_cast(engine: RulesEngine, obj: GameObject) -> bool:
	var pl := engine.kw.plan(obj.owner_id, obj, {})
	return bool(pl.ok) and engine.can_afford(obj.owner_id, pl.cost)


## The special actions of one kind offered for a card.
func _offers(engine: RulesEngine, obj: GameObject, special: String) -> Array:
	return engine.kw.special_actions(obj.owner_id).filter(func(a) -> bool: return a.object_id == obj.object_id and str(a.extra.get("special", "")) == special)


func _upkeep(engine: RulesEngine, pid: int) -> void:
	engine.state.active_player_id = pid
	engine.triggers._on_step_begin(engine, EngineEnums.Step.UPKEEP, pid)
	engine.kw.on_step_begin(EngineEnums.Step.UPKEEP, pid)
	Play.resolve(engine)


# --- Costs to cast -----------------------------------------------------------------------------------------------------------------

func test_affinity_for_artifacts() -> void:
	var engine := Play.new_game(db)
	for _i in 3:
		_bf(engine, 0, "Ornithopter")
	_bf(engine, 1, "Ornithopter")
	var frog := _hand(engine, 0, "Frogmite")
	assert_false(_can_cast(engine, frog), "three artifacts of yours: still {1}")
	Play.lands(engine, db, 0, "Island", 1)
	assert_true(_can_cast(engine, frog), "one land pays the rest")
	assert_true(Play.cast(engine, 0, frog).ok, "cast")


func test_buyback_by_sacrificing_a_land() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Forest", 3)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Constant Mists"), [], {"buyback": true}).ok, "cast with buyback")
	assert_eq(Play.count_in(engine, BF, 0, "Forest"), 2, "a land was sacrificed")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, HAND, 0, "Constant Mists"), 1, "back in hand")


func test_flashback_with_life() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 2)
	var card := Play.put(engine, db, 0, GRAVE, "Deep Analysis")
	assert_true(Play.cast(engine, 0, card, [TargetingManager.encode_player(0)], {"mode": "flashback"}).ok, "cast from the graveyard")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), 37, "3 life was paid")
	assert_eq(Play.hand(engine, 0), 2, "two cards")


func test_kicker_with_life() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 4)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Phyrexian Scuta"), [], {"kicks": 1, "kick_idx": 0}).ok, "cast kicked")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), 37, "3 life was paid")
	var scuta := Play.on_battlefield(engine, 0, "Phyrexian Scuta")
	assert_eq(int(scuta.counters.get("+1/+1", 0)) if scuta != null else -1, 2, "kicked: two counters")


func test_kicker_by_sacrificing_the_creature_you_pick() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 2)
	_bf(engine, 0, "Shivan Dragon")
	var bears := _bf(engine, 0, "Grizzly Bears")
	var giant := _bf(engine, 1, "Air Elemental")
	var r := Play.cast(engine, 0, _hand(engine, 0, "Vicious Offering"), [giant.object_id], {"kicks": 1, "kick_idx": 0, "cost_picks": {"kicker0_0": [bears.object_id]}})
	assert_true(r.ok, "cast kicked: %s" % r.error)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, GRAVE, 0, "Grizzly Bears"), 1, "the Bears were sacrificed")
	assert_eq(Play.count_in(engine, BF, 0, "Shivan Dragon"), 1, "not the Dragon")
	assert_eq(Play.count_in(engine, GRAVE, 1, "Air Elemental"), 1, "-5/-5 instead of -2/-2")


func test_evoke_by_exiling_a_card() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 1, "Hill Giant")
	var solitude := _hand(engine, 0, "Solitude")
	assert_false(Play.cast(engine, 0, solitude, [], {"mode": "evoke"}).ok, "no white card to exile")
	_hand(engine, 0, "Isamaru, Hound of Konda")
	assert_true(Play.cast(engine, 0, solitude, [], {"mode": "evoke"}).ok, "evoked for free")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EXILE, 0, "Isamaru, Hound of Konda"), 1, "the white card is exiled")
	assert_eq(Play.count_in(engine, GRAVE, 0, "Solitude"), 1, "evoked: sacrificed")
	assert_eq(Play.count_in(engine, BF, 1, "Hill Giant"), 0, "the Giant was exiled")
	assert_eq(Play.life(engine, 1), 43, "its controller gained 3 life")


# --- Special actions ---------------------------------------------------------------------------------------------------------------

func test_cycling_for_life() -> void:
	var engine := Play.new_game(db)
	var wraith := _hand(engine, 0, "Street Wraith")
	var acts := _offers(engine, wraith, "cycle")
	assert_eq(acts.size(), 1, "cycling is offered without any mana")
	if acts.is_empty():
		return
	assert_true(engine.kw.submit_special(acts[0]).ok, "cycled")
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), 38, "2 life was paid")
	assert_eq(Play.hand(engine, 0), 1, "a card was drawn")


func test_cycling_by_sacrificing_a_land() -> void:
	var engine := Play.new_game(db)
	var edge := _hand(engine, 0, "Edge of Autumn")
	assert_eq(_offers(engine, edge, "cycle").size(), 0, "no land to sacrifice")
	Play.lands(engine, db, 0, "Forest", 1)
	Play.lands(engine, db, 0, "Island", 1)
	var acts := _offers(engine, edge, "cycle")
	assert_eq(acts.size(), 2, "one way for each land")
	if acts.is_empty():
		return
	assert_true(engine.kw.submit_special(acts[1]).ok, "cycled")
	assert_eq([Play.count_in(engine, BF, 0, "Forest"), Play.count_in(engine, BF, 0, "Island")], [1, 0], "the land picked is gone")


func test_morph_for_life() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 3)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Zombie Cutthroat"), [], {"mode": "morph"}).ok, "cast face down")
	Play.resolve(engine)
	var down: GameObject = null
	for oid in engine.state.zones.get_zone(BF).object_ids:
		if (engine.state.objects[oid] as GameObject).face_down:
			down = engine.state.objects[oid]
	assert_true(down != null, "a face-down creature")
	if down == null:
		return
	var acts := _offers(engine, down, "turn_up")
	assert_eq(acts.size(), 1, "it can be turned up")
	if acts.is_empty():
		return
	assert_true(engine.kw.submit_special(acts[0]).ok, "turned up")
	assert_false(down.face_down, "face up")
	assert_eq(Play.life(engine, 0), 35, "5 life was paid")


func test_reinforce() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Plains", 2)
	var bears := _bf(engine, 0, "Grizzly Bears")
	_bf(engine, 1, "Hill Giant")
	var guard := _hand(engine, 0, "Mosquito Guard")
	var acts := _offers(engine, guard, "reinforce").filter(func(a) -> bool: return int(a.extra.target_id) == bears.object_id)
	assert_eq(acts.size(), 1, "reinforce the Bears")
	if acts.is_empty():
		return
	assert_true(engine.kw.submit_special(acts[0]).ok, "reinforced")
	assert_eq(Play.count_in(engine, GRAVE, 0, "Mosquito Guard"), 1, "discarded as a cost")
	Play.resolve(engine)
	assert_eq(int(bears.counters.get("+1/+1", 0)), 1, "one counter")


func test_reinforce_x() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Plains", 5)
	var bears := _bf(engine, 0, "Grizzly Bears")
	var acts := _offers(engine, _hand(engine, 0, "Swell of Courage"), "reinforce")
	assert_eq(acts.size(), 1, "one creature, for the most X the mana allows")
	if acts.is_empty():
		return
	assert_true(engine.kw.submit_special(acts[0]).ok, "reinforced")
	Play.resolve(engine)
	assert_eq(int(bears.counters.get("+1/+1", 0)), 3, "X was 3")


func test_suspend_x() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 5)
	var horror := _hand(engine, 0, "Roiling Horror")
	var acts := _offers(engine, horror, "suspend")
	assert_eq(acts.size(), 2, "X can be 1 or 2, not 0")
	if acts.size() < 2:
		return
	assert_true(engine.kw.submit_special(acts[1]).ok, "suspended")
	var away: GameObject = null
	for oid in engine.state.zones.get_zone(EXILE, 0).object_ids:
		away = engine.state.objects[oid]
	assert_eq(int(away.counters.get("time", 0)) if away != null else -1, 2, "two time counters")


# --- Permanents --------------------------------------------------------------------------------------------------------------------

func test_landwalk() -> void:
	var engine := Play.new_game(db)
	var boa := _bf(engine, 0, "River Boa")
	var bears := _bf(engine, 1, "Grizzly Bears")
	_bf(engine, 0, "Island")
	assert_true(engine._can_block(bears.object_id, 1, boa.object_id), "no Island on their side")
	_bf(engine, 1, "Island")
	assert_false(engine._can_block(bears.object_id, 1, boa.object_id), "islandwalk")


func test_given_landwalk() -> void:
	var engine := Play.new_game(db)
	var adept := _bf(engine, 0, "Silvergill Adept")
	var bears := _bf(engine, 1, "Grizzly Bears")
	_bf(engine, 1, "Island")
	assert_true(engine._can_block(bears.object_id, 1, adept.object_id), "nothing special yet")
	_bf(engine, 0, "Lord of Atlantis")
	assert_false(engine._can_block(bears.object_id, 1, adept.object_id), "Lord of Atlantis gives it islandwalk")


func test_hexproof_from_a_colour() -> void:
	var engine := Play.new_game(db)
	var knight := _bf(engine, 0, "Knight of Grace")
	assert_false(engine.has_keyword(knight, "Hexproof"), "not hexproof from everything")
	Play.lands(engine, db, 1, "Swamp", 2)
	Play.lands(engine, db, 1, "Plains", 1)
	var blade := _hand(engine, 1, "Doom Blade")
	var swords := _hand(engine, 1, "Swords to Plowshares")
	assert_true(engine.targeting._cant_be_targeted(engine, knight, blade.object_id), "a black spell can't target it")
	assert_false(engine.targeting._cant_be_targeted(engine, knight, swords.object_id), "a white one can")
	knight.controller_id = 1
	assert_false(engine.targeting._cant_be_targeted(engine, knight, blade.object_id), "neither does it stop your own")


func test_protection_from_a_creature_type() -> void:
	var engine := Play.new_game(db)
	var angel := _bf(engine, 0, "Baneslayer Angel")
	var dragon := _bf(engine, 1, "Shivan Dragon")
	var air := _bf(engine, 1, "Air Elemental")
	assert_true(engine.protected_from(angel, dragon), "protection from Dragons")
	assert_false(engine.protected_from(angel, air), "but not from Elementals")
	assert_eq(engine.damage_object(dragon, angel, 5), 0, "a Dragon's damage is prevented")
	assert_eq(engine.damage_object(air, angel, 4), 4, "an Elemental's isn't")


func test_auras_and_equipment_fall_off() -> void:
	var engine := Play.new_game(db)
	var white_knight := _bf(engine, 0, "White Knight")
	var bears := _bf(engine, 0, "Grizzly Bears")
	var land := _bf(engine, 0, "Forest")
	var weak := _bf(engine, 1, "Weakness")
	weak.attached_to = white_knight.object_id
	var weak2 := _bf(engine, 1, "Weakness")
	weak2.attached_to = bears.object_id
	var weak3 := _bf(engine, 1, "Weakness")
	weak3.attached_to = land.object_id
	var axe := _bf(engine, 0, "Bonesplitter")
	axe.attached_to = land.object_id
	engine.sba.check(engine)
	assert_eq(Play.count_in(engine, GRAVE, 1, "Weakness"), 2, "not on what has protection from black, not on a land")
	assert_eq(Play.count_in(engine, BF, 1, "Weakness"), 1, "the one on the Bears stays")
	assert_eq([axe.zone, axe.attached_to], [BF, 0], "the Equipment comes off and stays")


func test_equip_with_a_choice_of_costs() -> void:
	var engine := Play.new_game(db)
	var flail := _bf(engine, 0, "Bloodthorn Flail")
	var bears := _bf(engine, 0, "Grizzly Bears")
	var by_mana := Play.ability(flail, &"ACTIVATED", 0)
	var by_card := Play.ability(flail, &"ACTIVATED", 1)
	assert_false(Play.activate(engine, 0, flail, by_mana, [bears.object_id]).ok, "no mana")
	assert_false(Play.activate(engine, 0, flail, by_card, [bears.object_id]).ok, "no card")
	_hand(engine, 0, "Island")
	assert_true(Play.activate(engine, 0, flail, by_card, [bears.object_id]).ok, "discard a card")
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), 0, "discarded")
	assert_eq([engine.power_of(bears), engine.toughness_of(bears)], [4, 3], "equipped")


func test_ward_discard_a_card() -> void:
	var engine := Play.new_game(db)
	var rogue := _bf(engine, 1, "Sunset Saboteur")
	Play.lands(engine, db, 0, "Mountain", 2)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Lightning Bolt"), [rogue.object_id]).ok, "cast without another card")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, BF, 1, "Sunset Saboteur"), 1, "nothing to discard: countered")
	var bolt := _hand(engine, 0, "Lightning Bolt")
	_hand(engine, 0, "Island")
	assert_true(Play.cast(engine, 0, bolt, [rogue.object_id]).ok, "cast with a card to spare")
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), 0, "a card was discarded")
	assert_eq(Play.count_in(engine, GRAVE, 1, "Sunset Saboteur"), 1, "and the Bolt resolved")


func test_echo_discard_a_card() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 1)
	Play.lands(engine, db, 0, "Mountain", 1)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Rakdos Headliner")).ok, "cast")
	Play.resolve(engine)
	_hand(engine, 0, "Island")
	_upkeep(engine, 0)
	assert_eq(Play.hand(engine, 0), 0, "a card was discarded")
	assert_eq(Play.count_in(engine, BF, 0, "Rakdos Headliner"), 1, "it stays")
	_upkeep(engine, 0)
	assert_eq(Play.count_in(engine, BF, 0, "Rakdos Headliner"), 1, "echo is paid once")


func test_echo_not_paid() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 1)
	Play.lands(engine, db, 0, "Mountain", 1)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Rakdos Headliner")).ok, "cast")
	Play.resolve(engine)
	_upkeep(engine, 0)
	assert_eq(Play.count_in(engine, BF, 0, "Rakdos Headliner"), 0, "no card to discard: sacrificed")


func test_cumulative_upkeep_with_something_to_do() -> void:
	var engine := Play.new_game(db)
	var aboroth := _bf(engine, 0, "Aboroth")
	_upkeep(engine, 0)
	assert_eq(int(aboroth.counters.get("-1/-1", 0)), 1, "one age counter: one -1/-1 counter")
	_upkeep(engine, 0)
	assert_eq(int(aboroth.counters.get("-1/-1", 0)), 3, "two more the next turn")


func test_braid_of_fire() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 0, "Braid of Fire")
	engine.triggers._on_step_begin(engine, EngineEnums.Step.UPKEEP, 0)
	engine.kw.on_step_begin(EngineEnums.Step.UPKEEP, 0)
	Play.resolve(engine)
	assert_eq(engine.mana.pool(0).total(), 1, "{R} was added")


func test_champion_one_type_or_the_other() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 4)
	_bf(engine, 0, "Grizzly Bears")
	_bf(engine, 0, "Goblin Piker")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Lightning Crafter")).ok, "cast")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EXILE, 0, "Goblin Piker"), 1, "the Goblin is championed")
	assert_eq(Play.count_in(engine, BF, 0, "Lightning Crafter"), 1, "and the Shaman stays")
	assert_eq(Play.count_in(engine, BF, 0, "Grizzly Bears"), 1, "a Bear isn't one")


func test_bloodthirst_x() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Forest", 7)
	engine._combat_damage_to_player(_bf(engine, 0, "Hill Giant"), 1, 3)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Petrified Wood-Kin")).ok, "cast")
	Play.resolve(engine)
	var kin := Play.on_battlefield(engine, 0, "Petrified Wood-Kin")
	assert_eq(int(kin.counters.get("+1/+1", 0)) if kin != null else -1, 3, "3 damage: three counters")
	var bolt := _hand(engine, 1, "Lightning Bolt")
	assert_true(kin != null and engine.targeting._cant_be_targeted(engine, kin, bolt.object_id), "protection from instants")


func test_modular_sunburst() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Forest", 2)
	Play.lands(engine, db, 0, "Island", 2)
	Play.lands(engine, db, 0, "Swamp", 2)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Arcbound Wanderer")).ok, "cast")
	Play.resolve(engine)
	var golem := Play.on_battlefield(engine, 0, "Arcbound Wanderer")
	assert_eq(int(golem.counters.get("+1/+1", 0)) if golem != null else -1, 3, "three colors: three counters")


func test_each_side_has_its_own_keywords() -> void:
	var engine := Play.new_game(db)
	var delver := _bf(engine, 0, "Delver of Secrets // Insectile Aberration")
	assert_false(engine.has_keyword(delver, "Flying"), "the front side doesn't fly")
	KeywordActions.transform(engine, delver)
	assert_true(engine.has_keyword(delver, "Flying"), "the back side does")
	var abbey := _bf(engine, 0, "Westvale Abbey // Ormendahl, Profane Prince")
	assert_false(engine.has_keyword(abbey, "Indestructible"), "the land isn't indestructible")


func test_enters_with_counters_before_a_0_0_would_die() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Forest", 2)
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Arcbound Worker")).ok, "a 0/0 with modular 1")
	Play.resolve(engine)
	var worker := Play.on_battlefield(engine, 0, "Arcbound Worker")
	assert_eq(engine.power_of(worker) if worker != null else -1, 1, "modular: it lives as a 1/1")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Simic Initiate")).ok, "a 0/0 with graft 1")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, BF, 0, "Simic Initiate"), 1, "graft: so does this one")


# --- Keywords given by something else ----------------------------------------------------------------------------------------------

func test_given_prowess() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 1)
	_bf(engine, 0, "Bria, Riptide Rogue")
	var bears := _bf(engine, 0, "Grizzly Bears")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Lightning Bolt"), [TargetingManager.encode_player(1)]).ok, "cast")
	Play.resolve(engine)
	assert_eq(engine.power_of(bears), 3, "Bria gives the Bears prowess")


func test_given_undying() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 1)
	var bears := _bf(engine, 0, "Grizzly Bears")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Undying Evil"), [bears.object_id]).ok, "cast")
	Play.resolve(engine)
	engine.damage_object(_bf(engine, 1, "Shivan Dragon"), bears, 5)
	engine.sba.check(engine)
	Play.resolve(engine)
	var back := Play.on_battlefield(engine, 0, "Grizzly Bears")
	assert_eq(int(back.counters.get("+1/+1", 0)) if back != null else -1, 1, "it came back with a counter")


func test_given_afflict() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 0, "Lost Monarch of Ifnir")
	var corpse := _bf(engine, 0, "Walking Corpse")
	var given := engine.layers.abilities_for(engine.state, corpse)
	assert_eq(given.size(), 1, "one trigger")
	assert_eq(str((given[0] as Ability).trigger.get("on", "")) if given.size() > 0 else "", "BECOMES_BLOCKED", "afflict")


func test_given_toxic() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 0, "Karumonix, the Rat King")
	var rats := _bf(engine, 0, "Typhoid Rats")
	engine._combat_damage_to_player(rats, 1, 1)
	assert_eq(int(engine.state.players[1].poison), 1, "toxic 1 from Karumonix")


# --- What abilities cost -----------------------------------------------------------------------------------------------------------

func test_training_grounds() -> void:
	var engine := Play.new_game(db)
	var golem := _bf(engine, 0, "Chronomaton")
	var ptera := _bf(engine, 0, "Pteramander")
	assert_eq(engine.ability_mana(golem, Play.ability(golem)).cmc(), 1, "{1}")
	assert_eq(engine.ability_mana(ptera, Play.ability(ptera)).cmc(), 8, "{7}{U}")
	_bf(engine, 0, "Training Grounds")
	assert_eq(engine.ability_mana(golem, Play.ability(golem)).cmc(), 1, "never less than one mana")
	assert_eq(engine.ability_mana(ptera, Play.ability(ptera)).cmc(), 6, "{2} less")
	Play.put(engine, db, 0, GRAVE, "Lightning Bolt")
	Play.put(engine, db, 0, GRAVE, "Divination")
	assert_eq(engine.ability_mana(ptera, Play.ability(ptera)).cmc(), 4, "and {1} less for each instant and sorcery card")
	_bf(engine, 1, "Suppression Field")
	assert_eq(engine.ability_mana(ptera, Play.ability(ptera)).cmc(), 6, "Suppression Field: {2} more")


func test_equip_and_cycling_cost_less() -> void:
	var engine := Play.new_game(db)
	var axe := _bf(engine, 0, "Bonesplitter")
	_bf(engine, 0, "Bureau Headmaster")
	assert_eq(engine.ability_mana(axe, Play.ability(axe)).cmc(), 0, "equip {1} for {0}")
	var tusker := _hand(engine, 0, "Krosan Tusker")
	Play.lands(engine, db, 0, "Forest", 1)
	assert_eq(_offers(engine, tusker, "cycle").size(), 0, "{2}{G} is too much")
	_bf(engine, 0, "Fluctuator")
	assert_eq(_offers(engine, tusker, "cycle").size(), 1, "{G} isn't")


func test_buyback_costs_less() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 4)
	var capsize := _hand(engine, 0, "Capsize")
	var land := _bf(engine, 1, "Forest")
	assert_false(bool(engine.kw.plan(0, capsize, {"buyback": true}).get("ok", false)) and engine.can_afford(0, engine.kw.plan(0, capsize, {"buyback": true}).cost), "six mana needed")
	_bf(engine, 0, "Memory Crystal")
	assert_true(Play.cast(engine, 0, capsize, [land.object_id], {"buyback": true}).ok, "four with Memory Crystal")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, HAND, 0, "Capsize"), 1, "bought back")


func test_channel_costs_less_for_each_legend() -> void:
	var engine := Play.new_game(db)
	var land := _hand(engine, 0, "Boseiju, Who Endures")
	Play.lands(engine, db, 0, "Forest", 1)
	_bf(engine, 1, "Bonesplitter")
	var channel := Play.ability(land, &"ACTIVATED")
	assert_true(channel != null and channel.restrictions.has("FROM_HAND"), "channel works from the hand")
	assert_false(engine.can_afford(0, engine.ability_mana(land, channel)), "{1}{G} with one Forest: no")
	var isamaru := _bf(engine, 0, "Isamaru, Hound of Konda")
	assert_true(engine.can_afford(0, engine.ability_mana(land, channel)), "a legendary creature makes it {G}")
	assert_true(isamaru != null)
	var axe: GameObject = null
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD, 1).object_ids:
		if (engine.state.objects[oid].definition as CardDefinition).name == "Bonesplitter":
			axe = engine.state.objects[oid]
	assert_true(Play.activate(engine, 0, land, channel, [axe.object_id]).ok, "and it's paid")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Bonesplitter"), 1, "the artifact is destroyed")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Boseiju, Who Endures"), 1, "and Boseiju was discarded")


func test_costs_less_when_it_targets() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Plains", 1)
	var officer := _bf(engine, 0, "Raft Security Officer")
	var bears := _bf(engine, 1, "Grizzly Bears")
	var dragon := _bf(engine, 1, "Shivan Dragon")
	assert_eq(engine.ability_mana(officer, Play.ability(officer), [dragon.object_id]).cmc(), 2, "power 5: full price")
	assert_eq(engine.ability_mana(officer, Play.ability(officer), [bears.object_id]).cmc(), 1, "power 2: {1} less")
	assert_true(Play.activate(engine, 0, officer, Play.ability(officer), [bears.object_id]).ok, "one land is enough for the Bears")


func test_a_taxed_mana_ability() -> void:
	var engine := Play.new_game(db)
	var elf := _bf(engine, 0, "Llanowar Elves")
	var ab := Play.ability(elf, &"MANA")
	var rays := _bf(engine, 1, "Oppressive Rays")
	rays.attached_to = elf.object_id
	assert_false(engine.submit(Fixtures.activate_mana(0, elf.object_id, ab.ability_id)).ok, "tapping it for mana costs {3} now")
	assert_eq(elf.tapped, false, "it isn't tapped")
