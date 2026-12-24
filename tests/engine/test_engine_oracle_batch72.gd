@tool
extends McpTestSuite

## Seventy-second group of December 2026 wordings, played with real catalog cards: copies "except" something (CR 707.9), "... instead"
## sentences, conditions about the spell just cast (mana spent, mana value), "counter that spell" from a trigger, "it" in a spell means
## its target, lands whose mana depends on what else you control.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Urza's Tower", "Urza's Mine", "Urza's Power Plant", "Spell Swindle", "Deluge Virtuoso", "Thing in the Ice // Awoken Horror", "Quasiduplicate",
	"Machine God's Effigy", "Croaking Counterpart", "Orcish Bowmasters", "Lavinia, Azorius Renegade", "Heat Shimmer", "Djeru's Resolve", "Molten Duplication",
	"Grizzly Bears", "Hill Giant", "Shivan Dragon", "Air Elemental", "Lightning Bolt", "Divination", "Concentrate", "Ornithopter", "Isamaru, Hound of Konda",
	"Counterspell", "Goblin Piker", "Lava Spike", "Orthion, Hero of Lavabrink", "Relentless Dead", "Walking Corpse", "God-Pharaoh's Gift", "Emiel the Blessed", "Lonesome Unicorn",
	"Bebop, Skull & Crossbones", "Feed the Pack", "Mirrorweave", "Thespian's Stage", "Unstable Shapeshifter", "Volrath, the Shapestealer",
	"Cemetery Puca", "Identity Thief", "Nightmare Shepherd", "Follow the Bodies", "Grapeshot",
	"Captured Sunlight", "Maelstrom Wanderer", "Last Thoughts", "Blind Hunter", "Cry of Contrition", "Endless Swarm", "Spit Flame", "Sage of the Skies",
	"Combadge", "Killian's Confidence", "Court of Ambition", "Rishadan Brigand", "Tellah, Great Sage", "Wedding Ring",
	"Plains", "Island", "Swamp", "Mountain", "Forest"]

const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVE := EngineEnums.ZoneId.GRAVEYARD

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch72"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _bf(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, BF, card_name)


func _hand(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, HAND, card_name)


## The token among a player's permanents (the last one made).
func _token(engine: RulesEngine, pid: int) -> GameObject:
	var found: GameObject = null
	for oid in engine.state.zones.get_zone(BF).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.is_token and o.controller_id == pid:
			found = o
	return found


# --- Copies with exceptions (CR 707.9) ------------------------------------------------------------------------------------------

func test_a_frog_copy() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Forest", 2)
	Play.lands(engine, db, 0, "Island", 1)
	var dragon := _bf(engine, 1, "Shivan Dragon")
	assert_true(Play.cast(engine, 0, _hand(engine, 0, "Croaking Counterpart"), [dragon.object_id]).ok, "cast")
	Play.resolve(engine)
	var frog := _token(engine, 0)
	assert_true(frog != null, "a token was made")
	if frog == null:
		return
	assert_eq((frog.definition as CardDefinition).name, "Shivan Dragon", "still named like the original")
	assert_eq([engine.power_of(frog), engine.toughness_of(frog)], [1, 1], "a 1/1")
	assert_true(engine.layers.has_subtype(engine.state, frog, "Frog"), "a Frog")
	assert_false(engine.layers.has_subtype(engine.state, frog, "Dragon"), "instead of a Dragon")
	assert_eq(Array(frog.colors_now()), ["G"], "green")
	assert_true(engine.has_keyword(frog, "Flying"), "with the original's abilities")


func test_a_copy_with_a_quoted_ability() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 3)
	var giant := _bf(engine, 1, "Hill Giant")
	Play.cast(engine, 0, _hand(engine, 0, "Heat Shimmer"), [giant.object_id])
	Play.resolve(engine)
	var copy := _token(engine, 0)
	assert_true(copy != null and engine.has_keyword(copy, "Haste"), "the token has haste")
	if copy == null:
		return
	var own := Play.ability(copy, &"TRIGGERED")
	assert_true(own != null and str(own.trigger.get("step", "")) == "END", "and the end step trigger is its own")
	assert_eq((giant.definition as CardDefinition).abilities.size(), 0, "the original gained nothing")


func test_a_copy_that_is_an_artifact_too() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 2)
	var bears := _bf(engine, 0, "Grizzly Bears")
	Play.cast(engine, 0, _hand(engine, 0, "Molten Duplication"), [bears.object_id])
	Play.resolve(engine)
	var copy := _token(engine, 0)
	assert_true(copy != null, "a token was made")
	if copy == null:
		return
	var tl := (copy.definition as CardDefinition).type_line
	assert_true(tl.contains("Artifact") and tl.contains("Creature") and tl.contains("Bear"), "an artifact creature - Bear: %s" % tl)
	assert_true(engine.has_keyword(copy, "Haste"), "it has haste")


func test_a_copy_that_is_only_an_artifact() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 4)
	_bf(engine, 1, "Hill Giant")
	Play.cast(engine, 0, _hand(engine, 0, "Machine God's Effigy"))
	Play.resolve(engine)
	var effigy := Play.on_battlefield(engine, 0, "Hill Giant")
	assert_true(effigy != null, "it entered as a copy")
	if effigy == null:
		return
	assert_false(engine.is_creature_now(effigy), "but it isn't a creature")
	assert_eq((effigy.definition as CardDefinition).type_line, "Artifact", "only an artifact")
	assert_eq((effigy.definition as CardDefinition).mana_abilities().size(), 1, "that taps for blue")


# --- "... instead" --------------------------------------------------------------------------------------------------------------

func test_instead_replaces_the_sentence_before() -> void:
	for lands in [1, 5]:
		var engine := Play.new_game(db)
		Play.lands(engine, db, 0, "Mountain", 1)
		var virtuoso := _bf(engine, 0, "Deluge Virtuoso")
		var before := engine.power_of(virtuoso)
		if lands == 1:
			Play.cast(engine, 0, _hand(engine, 0, "Lava Spike"), [TargetingManager.encode_player(1)])
			Play.resolve(engine)
			assert_eq(engine.power_of(virtuoso), before + 1, "one mana spent: +1/+1")
		else:
			Play.lands(engine, db, 0, "Island", 5)
			var bolt := Play.put(engine, db, 1, HAND, "Lightning Bolt")
			Play.lands(engine, db, 1, "Mountain", 1)
			engine.priority.give(engine.state, 1)
			Play.cast(engine, 1, bolt, [TargetingManager.encode_player(0)])
			engine.priority.give(engine.state, 0)
			Play.cast(engine, 0, _hand(engine, 0, "Spell Swindle"), [(engine.state.stack as MagicStack).top().stack_id])
			Play.resolve(engine)
			assert_eq(engine.power_of(virtuoso), before + 2, "five mana spent: +2/+2, not both")


func test_urza_lands() -> void:
	var engine := Play.new_game(db)
	var tower := _bf(engine, 0, "Urza's Tower")
	var ab := Play.ability(tower, &"MANA")
	var one := engine._produced_mana(tower.object_id, ab.ability_id)
	assert_eq(one.colorless, 1, "alone it makes one")
	_bf(engine, 0, "Urza's Mine")
	assert_eq(engine._produced_mana(tower.object_id, ab.ability_id).colorless, 1, "two of the three aren't enough")
	_bf(engine, 0, "Urza's Power Plant")
	assert_eq(engine._produced_mana(tower.object_id, ab.ability_id).colorless, 3, "all three: it's worth three")
	var pool: ManaPool = engine.mana.pool(0)
	assert_true(engine.submit(Fixtures.activate_mana(0, tower.object_id, ab.ability_id)).ok, "tapped for mana")
	assert_eq(pool.total(), 3, "and makes exactly three, not one and three")


# --- About the spell just cast --------------------------------------------------------------------------------------------------

func test_that_spells_mana_value() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 5)
	Play.lands(engine, db, 1, "Island", 4)
	var spell := Play.put(engine, db, 1, HAND, "Concentrate")
	engine.state.active_player_id = 1
	engine.priority.give(engine.state, 1)
	assert_true(Play.cast(engine, 1, spell).ok, "the rival casts a four-drop")
	engine.priority.give(engine.state, 0)
	Play.cast(engine, 0, _hand(engine, 0, "Spell Swindle"), [(engine.state.stack as MagicStack).top().stack_id])
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, GRAVE, 1, "Concentrate"), 1, "countered")
	assert_eq(Play.tokens(engine, 0), 4, "four Treasures")


func test_counter_a_free_spell() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 1, "Lavinia, Azorius Renegade")
	Play.lands(engine, db, 0, "Forest", 2)
	Play.cast(engine, 0, _hand(engine, 0, "Ornithopter"))
	Play.resolve(engine)
	assert_eq(Play.on_battlefield(engine, 0, "Ornithopter"), null, "no mana was spent: countered")
	assert_eq(Play.count_in(engine, GRAVE, 0, "Ornithopter"), 1, "it's in the graveyard")
	Play.cast(engine, 0, _hand(engine, 0, "Grizzly Bears"))
	Play.resolve(engine)
	assert_true(Play.on_battlefield(engine, 0, "Grizzly Bears") != null, "a paid spell resolves")


func test_thing_in_the_ice() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 2)
	var thing := _bf(engine, 0, "Thing in the Ice // Awoken Horror")
	thing.counters["ice"] = 2
	var bears := _bf(engine, 1, "Grizzly Bears")
	Play.cast(engine, 0, _hand(engine, 0, "Lava Spike"), [TargetingManager.encode_player(1)])
	Play.resolve(engine)
	assert_eq(int(thing.counters.get("ice", 0)), 1, "one ice counter left")
	assert_eq(engine.power_of(thing), 0, "still frozen")
	Play.cast(engine, 0, _hand(engine, 0, "Lava Spike"), [TargetingManager.encode_player(1)])
	Play.resolve(engine)
	assert_eq(engine.power_of(thing), 7, "the Horror wakes")
	assert_true(bears.zone != BF or Play.on_battlefield(engine, 1, "Grizzly Bears") == null, "and sends the Bears home")


# --- "It" is the target ---------------------------------------------------------------------------------------------------------

func test_prevention_protects_the_target() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Plains", 1)
	Play.lands(engine, db, 0, "Mountain", 1)
	var bears := _bf(engine, 0, "Grizzly Bears")
	bears.tapped = true
	Play.cast(engine, 0, _hand(engine, 0, "Djeru's Resolve"), [bears.object_id])
	Play.resolve(engine)
	assert_false(bears.tapped, "untapped")
	Play.cast(engine, 0, _hand(engine, 0, "Lightning Bolt"), [bears.object_id])
	Play.resolve(engine)
	assert_true(Play.on_battlefield(engine, 0, "Grizzly Bears") != null, "the damage was prevented")


# --- Every draw but the draw step's first ---------------------------------------------------------------------------------------

func test_bowmasters_ignore_the_draw_step() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 0, "Orcish Bowmasters")
	Play.resolve(engine)
	var before := int(_token(engine, 0).counters.get("+1/+1", 0))
	assert_eq(before, 1, "an Army as it enters")
	engine.state.active_player_id = 1
	engine.state.step = EngineEnums.Step.DRAW
	engine.draw_card(1)
	Play.resolve(engine)
	assert_eq(int(_token(engine, 0).counters.get("+1/+1", 0)), 1, "the draw step's card doesn't count")
	engine.draw_card(1)
	Play.resolve(engine)
	assert_eq(int(_token(engine, 0).counters.get("+1/+1", 0)), 2, "the next one does")
	engine.draw_card(0)
	Play.resolve(engine)
	assert_eq(int(_token(engine, 0).counters.get("+1/+1", 0)), 2, "your own draws don't")


# --- What "it" and "X" are, sentence after sentence -----------------------------------------------------------------------------

func test_the_token_gets_the_haste() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 2)
	var orthion := _bf(engine, 0, "Orthion, Hero of Lavabrink")
	var giant := _bf(engine, 0, "Hill Giant")
	assert_true(Play.activate(engine, 0, orthion, Play.ability(orthion), [giant.object_id]).ok, "activated")
	Play.resolve(engine)
	var copy := _token(engine, 0)
	assert_true(copy != null and engine.has_keyword(copy, "Haste"), "the token has haste")
	assert_false(engine.has_keyword(giant, "Haste"), "the creature it copies doesn't")


func test_pay_the_mana_value_of_the_card_returned() -> void:
	for lands in [1, 2]:
		var engine := Play.new_game(db)
		Play.lands(engine, db, 0, "Swamp", lands)
		engine.interactive_seats = [0]
		var dead := _bf(engine, 0, "Relentless Dead")
		Play.put(engine, db, 0, GRAVE, "Walking Corpse")
		Play.lands(engine, db, 1, "Mountain", 1)
		engine.priority.give(engine.state, 1)
		Play.cast(engine, 1, _hand(engine, 1, "Lightning Bolt"), [dead.object_id])
		## (the first ability, {B} to return it to hand, is declined)
		Play.resolve(engine, func(dec: PlayerDecision) -> Variant: return false if dec.prompt.contains("{B}") else null)
		assert_eq(Play.on_battlefield(engine, 0, "Walking Corpse") != null, lands == 2, "a two-drop comes back for {2}, with %d lands" % lands)


func test_a_copy_of_the_card_exiled_to_pay() -> void:
	var engine := Play.new_game(db)
	var gift := _bf(engine, 0, "God-Pharaoh's Gift")
	Play.put(engine, db, 0, GRAVE, "Air Elemental")
	engine.triggers._put_trigger(engine, gift, Play.ability(gift, &"TRIGGERED"), {})
	Play.resolve(engine)
	var zombie := _token(engine, 0)
	assert_true(zombie != null, "a token was made")
	if zombie == null:
		return
	assert_eq((zombie.definition as CardDefinition).name, "Air Elemental", "a copy of the exiled card, not of the Gift")
	assert_eq([engine.power_of(zombie), engine.toughness_of(zombie)], [4, 4], "a 4/4")
	assert_true(engine.layers.has_subtype(engine.state, zombie, "Zombie") and engine.has_keyword(zombie, "Flying"), "a flying Zombie")
	assert_true(engine.has_keyword(zombie, "Haste"), "with haste")
	assert_eq(Play.count_in(engine, EXILE, 0, "Air Elemental"), 1, "the card is in exile")


func test_two_counters_on_a_unicorn() -> void:
	for pick in [["Lonesome Unicorn", 2], ["Grizzly Bears", 1]]:
		var engine := Play.new_game(db)
		Play.lands(engine, db, 0, "Plains", 6)
		Play.lands(engine, db, 0, "Forest", 2)
		_bf(engine, 0, "Emiel the Blessed")
		Play.cast(engine, 0, _hand(engine, 0, str(pick[0])))
		Play.resolve(engine)
		var got := Play.on_battlefield(engine, 0, str(pick[0]))
		assert_eq(int(got.counters.get("+1/+1", 0)) if got != null else -1, int(pick[1]), "%s" % pick[0])
		## (Emiel is a Unicorn too: it's the creature that entered that counts)


func test_not_paying_emiel() -> void:
	var engine := Play.new_game(db)
	engine.interactive_seats = [0]
	Play.lands(engine, db, 0, "Plains", 6)
	_bf(engine, 0, "Emiel the Blessed")
	Play.cast(engine, 0, _hand(engine, 0, "Lonesome Unicorn"))
	Play.resolve(engine, func(dec: PlayerDecision) -> Variant: return false if dec.prompt.begins_with("Pay") else null)
	var got := Play.on_battlefield(engine, 0, "Lonesome Unicorn")
	assert_eq(int(got.counters.get("+1/+1", 0)) if got != null else -1, 0, "nothing paid, no counters")


func test_x_stays_what_it_was() -> void:
	var engine := Play.new_game(db)
	var bebop := _bf(engine, 0, "Bebop, Skull & Crossbones")
	bebop.counters["+1/+1"] = 2
	bebop.counters["oil"] = 1
	var ab: Ability = null
	for a in (bebop.definition as CardDefinition).abilities:
		if (a as Ability).text.contains("combat damage"):
			ab = a
	engine.triggers._put_trigger(engine, bebop, ab, {"player_id": 1, "amount": 2})
	var life := Play.life(engine, 0)
	var held := Play.hand(engine, 0)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), held + 3, "three counters: three cards")
	assert_eq(Play.life(engine, 0), life - 3, "and three life")


func test_wolves_for_the_sacrificed_toughness() -> void:
	var engine := Play.new_game(db)
	var pack := _bf(engine, 0, "Feed the Pack")
	_bf(engine, 0, "Hill Giant")
	engine.triggers._put_trigger(engine, pack, Play.ability(pack, &"TRIGGERED"), {})
	Play.resolve(engine)
	assert_eq(Play.on_battlefield(engine, 0, "Hill Giant"), null, "the Giant was sacrificed")
	assert_eq(Play.tokens(engine, 0), 3, "three toughness, three Wolves")


# --- Permanents that become copies (CR 707.2) -----------------------------------------------------------------------------------

func test_mirrorweave() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 4)
	var bears := _bf(engine, 0, "Grizzly Bears")
	var giant := _bf(engine, 1, "Hill Giant")
	var dragon := _bf(engine, 1, "Shivan Dragon")
	Play.cast(engine, 0, _hand(engine, 0, "Mirrorweave"), [dragon.object_id])
	Play.resolve(engine)
	for o in [bears, giant, dragon]:
		assert_eq([engine.power_of(o), engine.has_keyword(o, "Flying")], [5, true], "everything is a Dragon")
	engine.layers.clear_until_eot(engine.state)
	assert_eq([engine.power_of(bears), engine.power_of(giant), engine.power_of(dragon)], [2, 3, 5], "until end of turn")
	assert_eq((bears.definition as CardDefinition).name, "Grizzly Bears", "the Bears are Bears again")


func test_stage_copies_a_land() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Forest", 4)
	var stage := _bf(engine, 0, "Thespian's Stage")
	var tower := _bf(engine, 1, "Urza's Tower")
	assert_true(Play.activate(engine, 0, stage, Play.ability(stage), [tower.object_id]).ok, "activated")
	Play.resolve(engine)
	assert_eq((stage.definition as CardDefinition).name, "Urza's Tower", "now a Tower")
	engine.layers.clear_until_eot(engine.state)
	assert_eq((stage.definition as CardDefinition).name, "Urza's Tower", "for good")
	var again := Play.ability(stage)
	assert_true(again != null and again.text.contains("becomes a copy"), "that can still copy")
	stage.tapped = false
	var swamp := _bf(engine, 1, "Swamp")
	assert_true(Play.activate(engine, 0, stage, again, [swamp.object_id]).ok, "and does")
	Play.resolve(engine)
	assert_eq((stage.definition as CardDefinition).name, "Swamp", "a Swamp")


func test_shapeshifter_follows_what_enters() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Forest", 2)
	Play.lands(engine, db, 0, "Mountain", 4)
	var shifter := _bf(engine, 0, "Unstable Shapeshifter")
	Play.cast(engine, 0, _hand(engine, 0, "Grizzly Bears"))
	Play.resolve(engine)
	assert_eq((shifter.definition as CardDefinition).name, "Grizzly Bears", "a copy of the Bears")
	Play.cast(engine, 0, _hand(engine, 0, "Hill Giant"))
	Play.resolve(engine)
	assert_eq((shifter.definition as CardDefinition).name, "Hill Giant", "it kept the ability: now a Giant")


func test_volrath_until_your_next_turn() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 1)
	var volrath := _bf(engine, 0, "Volrath, the Shapestealer")
	var air := _bf(engine, 1, "Air Elemental")
	air.counters["-1/-1"] = 1
	assert_true(Play.activate(engine, 0, volrath, Play.ability(volrath), [air.object_id]).ok, "activated")
	Play.resolve(engine)
	assert_eq([engine.power_of(volrath), engine.toughness_of(volrath)], [7, 5], "a 7/5")
	assert_true(engine.has_keyword(volrath, "Flying"), "that flies")
	engine.layers.clear_until_eot(engine.state)
	assert_true(engine.has_keyword(volrath, "Flying"), "through the rival's turn")
	LayerManager.end_copy(volrath)
	assert_eq((volrath.definition as CardDefinition).name, "Volrath, the Shapestealer", "and then it's Volrath")


func test_a_copy_of_the_creature_that_died() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 2)
	var puca := _bf(engine, 0, "Cemetery Puca")
	var bears := _bf(engine, 1, "Grizzly Bears")
	Play.cast(engine, 0, _hand(engine, 0, "Lightning Bolt"), [bears.object_id])
	Play.resolve(engine)
	assert_eq((puca.definition as CardDefinition).name, "Grizzly Bears", "a copy of what died")
	assert_eq(engine.power_of(puca), 2, "2/2")
	assert_true(Play.ability(puca, &"TRIGGERED") != null, "that still has the ability")


func test_a_copy_of_the_creature_exiled() -> void:
	var engine := Play.new_game(db)
	var thief := _bf(engine, 0, "Identity Thief")
	var dragon := _bf(engine, 1, "Shivan Dragon")
	engine.triggers._put_trigger(engine, thief, Play.ability(thief, &"TRIGGERED"), {})
	Play.resolve(engine)
	assert_eq(Play.on_battlefield(engine, 1, "Shivan Dragon"), null, "the Dragon is gone")
	assert_eq((thief.definition as CardDefinition).name, "Shivan Dragon", "the Thief took its identity")
	engine.layers.clear_until_eot(engine.state)
	assert_eq((thief.definition as CardDefinition).name, "Identity Thief", "until end of turn")
	assert_true(dragon != null, "")


# --- Prices and what they buy ---------------------------------------------------------------------------------------------------

func test_court_of_ambition() -> void:
	for crown in [false, true]:
		for cards in [0, 2]:
			var engine := Play.new_game(db)
			var court := _bf(engine, 0, "Court of Ambition")
			Play.resolve(engine)
			engine.state.monarch_id = 0 if crown else 1
			for oid in (engine.state.zones.get_zone(HAND, 1) as Zone).object_ids.duplicate():
				engine.state.zones.move(int(oid), GRAVE, 1)
			for _i in cards:
				_hand(engine, 1, "Goblin Piker")
			var upkeep: Ability = null
			for a in (court.definition as CardDefinition).abilities:
				if str((a as Ability).trigger.get("step", "")) == "UPKEEP":
					upkeep = a
			assert_true(upkeep != null, "it has an upkeep trigger")
			var life := Play.life(engine, 1)
			engine.triggers._put_trigger(engine, court, upkeep, {"player_id": 0})
			Play.resolve(engine)
			var case := "monarch %s, %d cards" % [crown, cards]
			if cards == 0:
				assert_eq(Play.life(engine, 1), life - (6 if crown else 3), "nothing to discard: %s" % case)
			else:
				assert_eq(Play.life(engine, 1), life, "discarded instead: %s" % case)
				assert_eq(Play.hand(engine, 1), 0 if crown else 1, "the number asked for: %s" % case)


func test_brigand_asks_the_opponent() -> void:
	for lands in [0, 3]:
		var engine := Play.new_game(db)
		Play.lands(engine, db, 0, "Island", 5)
		Play.lands(engine, db, 1, "Forest", lands)
		_bf(engine, 1, "Hill Giant")
		Play.cast(engine, 0, _hand(engine, 0, "Rishadan Brigand"))
		Play.resolve(engine)
		assert_eq(Play.on_battlefield(engine, 1, "Hill Giant") != null, lands == 3, "the opponent paid with %d lands" % lands)
		assert_true(Play.on_battlefield(engine, 0, "Rishadan Brigand") != null, "you sacrificed nothing")


func test_that_much_mana() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 4)
	Play.lands(engine, db, 0, "Mountain", 4)
	_bf(engine, 0, "Tellah, Great Sage")
	var life := Play.life(engine, 1)
	Play.cast(engine, 0, _hand(engine, 0, "Concentrate"))
	Play.resolve(engine)
	assert_eq([Play.tokens(engine, 0), Play.life(engine, 1)], [1, life], "four mana: a Hero and cards, no damage")
	assert_true(Play.on_battlefield(engine, 0, "Tellah, Great Sage") != null, "Tellah stays")


func test_the_opponent_gets_a_ring() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Plains", 4)
	Play.cast(engine, 0, _hand(engine, 0, "Wedding Ring"))
	Play.resolve(engine)
	assert_true(Play.on_battlefield(engine, 1, "Wedding Ring") != null, "the opponent has one too")
	assert_true(Play.on_battlefield(engine, 0, "Wedding Ring") != null, "and you keep yours")


func test_a_token_copy_of_the_creature_that_died() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 1)
	_bf(engine, 0, "Nightmare Shepherd")
	var dragon := _bf(engine, 0, "Shivan Dragon")
	dragon.damage_marked = 3
	Play.cast(engine, 0, _hand(engine, 0, "Lightning Bolt"), [dragon.object_id])
	Play.resolve(engine)
	var nightmare := _token(engine, 0)
	assert_true(nightmare != null, "a token was made")
	if nightmare == null:
		return
	assert_eq((nightmare.definition as CardDefinition).name, "Shivan Dragon", "a copy of the Dragon")
	assert_eq([engine.power_of(nightmare), engine.toughness_of(nightmare)], [1, 1], "but 1/1")
	assert_true(engine.layers.has_subtype(engine.state, nightmare, "Nightmare"), "and a Nightmare too")
	assert_eq(Play.count_in(engine, EXILE, 0, "Shivan Dragon"), 1, "the card was exiled")


func test_gravestorm_counts_this_turn_only() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 6)
	for _i in 2:
		engine.state.zones.move(_bf(engine, 1, "Grizzly Bears").object_id, GRAVE, 1)
	Play.resolve(engine)
	assert_eq(engine.state.died_this_turn, 2, "two went this turn")
	Play.cast(engine, 0, _hand(engine, 0, "Follow the Bodies"))
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), 3, "the spell and two copies")
	engine.kw.on_new_turn()
	assert_eq(engine.state.died_this_turn, 0, "a new turn starts from nothing")


# --- Keywords on instants and sorceries -----------------------------------------------------------------------------------------

func test_storm() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 6)
	for _i in 2:
		Play.cast(engine, 0, _hand(engine, 0, "Lava Spike"), [TargetingManager.encode_player(1)])
		Play.resolve(engine)
	var life := Play.life(engine, 1)
	Play.cast(engine, 0, _hand(engine, 0, "Grapeshot"), [TargetingManager.encode_player(1)])
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 3, "two spells before it: two copies and the spell")


func test_storm_copies_survive_a_counterspell() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 3)
	Play.lands(engine, db, 1, "Island", 2)
	Play.cast(engine, 0, _hand(engine, 0, "Lava Spike"), [TargetingManager.encode_player(1)])
	Play.resolve(engine)
	var life := Play.life(engine, 1)
	Play.cast(engine, 0, _hand(engine, 0, "Grapeshot"), [TargetingManager.encode_player(1)])
	var stack := engine.state.stack as MagicStack
	var spell_id := int((stack.entries[0] as StackEntry).stack_id)
	engine.priority.give(engine.state, 1)
	Play.cast(engine, 1, _hand(engine, 1, "Counterspell"), [spell_id])
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 1, "the copy deals its damage, the countered spell doesn't; the Counterspell isn't counted")


func test_cascade_on_a_sorcery() -> void:
	var engine := Play.new_game(db, "Lava Spike")
	Play.lands(engine, db, 0, "Forest", 2)
	Play.lands(engine, db, 0, "Plains", 2)
	var life := [Play.life(engine, 0), Play.life(engine, 1)]
	Play.cast(engine, 0, _hand(engine, 0, "Captured Sunlight"))
	Play.resolve(engine)
	assert_eq(Play.life(engine, 0), int(life[0]) + 4, "it gained life")
	assert_eq(Play.life(engine, 1), int(life[1]) - 3, "and cascaded into a Lava Spike")


func test_cascade_twice() -> void:
	var engine := Play.new_game(db, "Lava Spike")
	for basic in ["Island", "Mountain", "Forest"]:
		Play.lands(engine, db, 0, basic, 3)
	var life := Play.life(engine, 1)
	Play.cast(engine, 0, _hand(engine, 0, "Maelstrom Wanderer"))
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 6, "cascade, cascade")


func test_cipher() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Island", 4)
	var bears := _bf(engine, 0, "Grizzly Bears")
	Play.cast(engine, 0, _hand(engine, 0, "Last Thoughts"))
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EXILE, 0, "Last Thoughts"), 1, "exiled")
	assert_eq(bears.encoded.size(), 1, "encoded on the Bears")
	var held := Play.hand(engine, 0)
	engine.triggers.on_combat_damage_to_player(engine, bears, 1, 2)
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), held + 1, "a copy was cast: a card")
	assert_eq(Play.count_in(engine, EXILE, 0, "Last Thoughts"), 1, "the card stays encoded")
	assert_eq(bears.encoded.size(), 1, "the copy itself can't be encoded")


func test_haunt_on_a_creature() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 3)
	Play.lands(engine, db, 0, "Plains", 1)
	var life := Play.life(engine, 1)
	Play.cast(engine, 0, _hand(engine, 0, "Blind Hunter"))
	Play.resolve(engine)
	Play.lands(engine, db, 0, "Mountain", 2)
	assert_eq(Play.life(engine, 1), life - 2, "as it enters")
	var giant := _bf(engine, 1, "Hill Giant")
	Play.cast(engine, 0, _hand(engine, 0, "Lightning Bolt"), [Play.on_battlefield(engine, 0, "Blind Hunter").object_id])
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EXILE, 0, "Blind Hunter"), 1, "exiled haunting the Giant")
	assert_eq(Play.life(engine, 1), life - 2, "nothing yet")
	Play.cast(engine, 0, _hand(engine, 0, "Lightning Bolt"), [giant.object_id])
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 4, "and as the Giant dies")


func test_haunt_on_a_sorcery() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Swamp", 1)
	Play.lands(engine, db, 0, "Mountain", 1)
	var giant := _bf(engine, 1, "Hill Giant")
	for _i in 2:
		_hand(engine, 1, "Goblin Piker")
	var held := Play.hand(engine, 1)
	Play.cast(engine, 0, _hand(engine, 0, "Cry of Contrition"), [TargetingManager.encode_player(1)])
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 1), held - 1, "one card")
	assert_eq(Play.count_in(engine, EXILE, 0, "Cry of Contrition"), 1, "exiled haunting the Giant")
	Play.cast(engine, 0, _hand(engine, 0, "Lightning Bolt"), [giant.object_id])
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 1), held - 2, "another as the Giant dies")


func test_epic() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Forest", 9)
	for oid in (engine.state.zones.get_zone(HAND, 0) as Zone).object_ids.duplicate():
		engine.state.zones.move(int(oid), GRAVE, 0)
	var swarm := _hand(engine, 0, "Endless Swarm")
	for _i in 2:
		_hand(engine, 0, "Grizzly Bears")
	Play.cast(engine, 0, swarm)
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), 2, "a Snake for each card in hand")
	assert_true(engine.state.players[0].epic_locked, "no more spells")
	engine.kw.on_step_begin(EngineEnums.Step.UPKEEP, 0)
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), 4, "copied at the upkeep")
	engine.kw.on_step_begin(EngineEnums.Step.UPKEEP, 0)
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), 6, "each of them")


func test_a_spell_that_comes_back() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 7)
	Play.put(engine, db, 0, GRAVE, "Spit Flame")
	Play.cast(engine, 0, _hand(engine, 0, "Shivan Dragon"))
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, HAND, 0, "Spit Flame"), 1, "a Dragon entered and {R} was paid: back in hand")


func test_a_copy_of_a_creature_spell_is_a_token() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Plains", 9)
	Play.cast(engine, 0, _hand(engine, 0, "Sage of the Skies"))
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), 0, "the first spell this turn: no copy")
	Play.cast(engine, 0, _hand(engine, 0, "Combadge"))
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), 1, "a copy of an artifact spell becomes a token")
	assert_eq(Play.count_in(engine, BF, 0, "Combadge"), 2, "and the card itself is there")
	Play.cast(engine, 0, _hand(engine, 0, "Sage of the Skies"))
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, BF, 0, "Sage of the Skies"), 3, "the second Sage copies itself")
	var copy := _token(engine, 0)
	assert_true(copy != null and engine.is_creature_now(copy) and engine.has_keyword(copy, "Lifelink"), "a creature token")


func test_group_combat_damage_counts_each_combat() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Plains", 2)
	Play.put(engine, db, 0, GRAVE, "Killian's Confidence")
	var a := _bf(engine, 0, "Grizzly Bears")
	var b := _bf(engine, 0, "Hill Giant")
	engine.state.combat_damage_batch += 1
	engine.triggers.on_combat_damage_to_player(engine, a, 1, 2)
	engine.triggers.on_combat_damage_to_player(engine, b, 1, 3)
	assert_eq((engine.state.stack as MagicStack).entries.size(), 1, "two creatures at the same time: one trigger")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, HAND, 0, "Killian's Confidence"), 1, "it came back")
