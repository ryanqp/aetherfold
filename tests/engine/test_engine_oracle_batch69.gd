@tool
extends McpTestSuite

## Sixty-ninth group of December 2026 wordings, played with real catalog cards: prepared creatures (CR 722) - the copy of the spell
## waiting in exile, who may cast it, when it goes away; matching by a permanent's current characteristics (an animated land is a
## creature for "target creature", counters count for "power 4 or greater"); "you may" on every kind of effect; new targets for a
## copied spell; "Exile two cards from your graveyard:" as a cost; the payment in front of a modal "when you do".

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Adventurous Eater", "Goblin Glasswright", "Landscape Painter", "Emeritus of Conflict", "Emeritus of Woe", "Leech Collector", "Clone",
	"Control Magic", "Mutavault", "Treetop Village", "Murder", "Big Game Hunter", "Glorious Anthem", "Grizzly Bears", "Hill Giant", "Lightning Bolt", "Anarchist",
	"Divination", "Reiterate", "Twincast", "Grim Lavamancer", "Caesar, Legion's Emperor", "Ambrosia Whiteheart", "Omen", "Soulherder", "Counterspell",
	"Smother", "Forced Adaptation", "Plains", "Island", "Swamp", "Mountain", "Forest"]

const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVE := EngineEnums.ZoneId.GRAVEYARD

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch69"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _bf(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, BF, card_name)


## The prepared creature's copy in exile, or null.
func _copy(engine: RulesEngine, creature: GameObject) -> GameObject:
	var c: GameObject = engine.state.objects.get(int(creature.marks.get("prepared_copy", 0)))
	return c if c != null and c.zone == EXILE else null


func _ability_with(o: GameObject, text: String) -> Ability:
	for a in (o.definition as CardDefinition).abilities:
		if (a as Ability).text.contains(text):
			return a
	return null


func _prepared(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	var o := _bf(engine, pid, card_name)
	Play.resolve(engine)
	return o


func test_enters_prepared_with_a_copy_in_exile() -> void:
	var engine := Play.new_game(db)
	var eater := _prepared(engine, 0, "Adventurous Eater")
	assert_true(bool(eater.marks.get("prepared", false)), "it enters prepared")
	var copy := _copy(engine, eater)
	assert_true(copy != null, "a copy of its spell is in exile")
	assert_eq((copy.definition as CardDefinition).name, "Have a Bite")
	assert_true(engine.can_play_from_exile(0, copy), "its controller may cast it")
	assert_true(not engine.can_play_from_exile(1, copy), "the opponent may not")


func test_casting_the_copy_unprepares_the_creature() -> void:
	var engine := Play.new_game(db)
	var eater := _prepared(engine, 0, "Adventurous Eater")
	Play.lands(engine, db, 0, "Swamp", 1)
	var copy := _copy(engine, eater)
	var r := Play.cast(engine, 0, copy, [eater.object_id])
	assert_true(r.ok, r.error)
	assert_true(not bool(eater.marks.get("prepared", false)), "unprepared as it's cast")
	Play.resolve(engine)
	assert_eq(int(eater.counters.get("+1/+1", 0)), 1, "Have a Bite resolved")
	assert_eq(Play.life(engine, 0), 41)
	for z in [EXILE, GRAVE, HAND]:
		assert_eq(Play.count_in(engine, z, 0, "Have a Bite"), 0, "the copy ceased to exist")


func test_the_copy_costs_mana_and_keeps_sorcery_timing() -> void:
	var engine := Play.new_game(db)
	var eater := _prepared(engine, 0, "Adventurous Eater")
	var broke := Play.cast(engine, 0, _copy(engine, eater), [eater.object_id])
	assert_true(not broke.ok or (engine.state.stack as MagicStack).is_empty(), "no mana, no spell")
	assert_true(bool(eater.marks.get("prepared", false)), "and it stays prepared")
	var engine2 := Play.new_game(db)
	var eater2 := _prepared(engine2, 0, "Adventurous Eater")
	Play.lands(engine2, db, 0, "Swamp", 1)
	engine2.state.active_player_id = 1
	assert_true(not engine2.kw.timing_ok(0, _copy(engine2, eater2), ""), "a sorcery isn't cast on the opponent's turn")


func test_the_copy_goes_when_the_creature_leaves() -> void:
	var engine := Play.new_game(db)
	var eater := _prepared(engine, 0, "Adventurous Eater")
	var copy_id := _copy(engine, eater).object_id
	engine.state.zones.move(eater.object_id, GRAVE, 0)
	engine.sba.check(engine)
	var left: GameObject = engine.state.objects.get(copy_id)
	assert_true(left == null or left.zone != EXILE, "no creature, no copy")


func test_a_new_controller_gets_the_spell() -> void:
	var engine := Play.new_game(db)
	var eater := _prepared(engine, 0, "Adventurous Eater")
	Play.lands(engine, db, 1, "Island", 4)
	engine.state.active_player_id = 1
	engine.priority.give(engine.state, 1)
	var magic := Play.put(engine, db, 1, HAND, "Control Magic")
	var r := Play.cast(engine, 1, magic, [eater.object_id])
	assert_true(r.ok, r.error)
	Play.resolve(engine)
	engine.sba.check(engine)
	assert_eq(eater.controller_id, 1, "stolen")
	var copy := _copy(engine, eater)
	assert_true(copy != null, "still prepared")
	assert_true(engine.can_play_from_exile(1, copy), "the new controller may cast it")
	assert_true(not engine.can_play_from_exile(0, copy), "the old one may not")


func test_already_prepared_makes_no_second_copy() -> void:
	var engine := Play.new_game(db)
	var eater := _prepared(engine, 0, "Adventurous Eater")
	engine.state.zones.prepare(eater)
	engine.state.zones.prepare(eater)
	assert_eq(Play.count_in(engine, EXILE, 0, "Have a Bite"), 1)


func test_a_clone_is_not_prepared() -> void:
	var engine := Play.new_game(db)
	_prepared(engine, 0, "Emeritus of Conflict")
	var emeritus := _bf(engine, 1, "Emeritus of Conflict")
	assert_true(not bool(emeritus.marks.get("prepared", false)), "it doesn't enter prepared")
	engine.state.zones.prepare(emeritus)
	assert_true(_copy(engine, emeritus) != null)
	Play.lands(engine, db, 0, "Island", 4)
	var clone := Play.put(engine, db, 0, HAND, "Clone")
	engine.interactive_seats = [0]
	var r := Play.cast(engine, 0, clone)
	assert_true(r.ok, r.error)
	Play.resolve(engine, func(dec: PlayerDecision) -> Variant:
		return emeritus.object_id if dec.candidates.has(emeritus.object_id) else null)
	var copies := 0
	for oid in engine.state.zones.get_zone(BF).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.controller_id == 0 and (o.definition as CardDefinition).name.begins_with("Emeritus of Conflict"):
			copies += 1
			assert_true(not bool(o.marks.get("prepared", false)), "being prepared isn't copied (CR 722.3e)")
	assert_eq(copies, 2, "the Clone is there")


func test_leech_collector_becomes_prepared_and_its_spell_works() -> void:
	var engine := Play.new_game(db)
	var leech := _bf(engine, 0, "Leech Collector")
	Play.lands(engine, db, 0, "Swamp", 2)
	var eater := _prepared(engine, 0, "Adventurous Eater")
	Play.cast(engine, 0, _copy(engine, eater), [eater.object_id])
	Play.resolve(engine)
	assert_true(bool(leech.marks.get("prepared", false)), "gaining life for the first time each turn prepares it")
	var r := Play.cast(engine, 0, _copy(engine, leech))
	assert_true(r.ok, r.error)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), 38, "Bloodletting")


func test_the_creatures_menu_offers_the_spell() -> void:
	var engine := Play.new_game(db)
	var eater := _prepared(engine, 0, "Adventurous Eater")
	var session := GameSession.new()
	session.engine = engine
	session.you_seat = 0
	session.match_start = GameSession.MatchStart.MAIN_GAME
	var greyed: Array = session.card_menu(eater.object_id).filter(func(e) -> bool: return str(e.get("label", "")).contains("Have a Bite"))
	assert_eq(greyed.size(), 1, "listed")
	assert_true(bool(greyed[0].get("disabled", false)), "greyed out without mana")
	Play.lands(engine, db, 0, "Swamp", 1)
	var ready: Array = session.card_menu(eater.object_id).filter(func(e) -> bool: return str(e.get("label", "")).contains("Have a Bite"))
	assert_eq(ready.size(), 1)
	assert_true(not bool(ready[0].get("disabled", false)), "castable with a Swamp")
	assert_eq(int(ready[0].get("object_id", 0)), _copy(engine, eater).object_id, "the entry casts the copy")
	assert_true(session.active_ability_ids().has(str(eater.object_id)), "the creature is marked")


# --- What a permanent is now --------------------------------------------------------------------------

func test_an_animated_land_is_a_target_creature() -> void:
	var engine := Play.new_game(db)
	var vault := _bf(engine, 1, "Mutavault")
	Play.lands(engine, db, 0, "Swamp", 6)
	var murder := Play.put(engine, db, 0, HAND, "Murder")
	assert_true(not engine.targeting.legal_ids(engine, (murder.definition as CardDefinition).spell_ability().targets[0], murder.object_id).has(vault.object_id), "just a land")
	Play.lands(engine, db, 1, "Island", 1)
	engine.priority.give(engine.state, 1)
	var r := Play.activate(engine, 1, vault, _ability_with(vault, "becomes a 2/2"))
	assert_true(r.ok, r.error)
	Play.resolve(engine)
	assert_true(engine.is_creature_now(vault), "animated")
	assert_true(engine.targeting.legal_ids(engine, (murder.definition as CardDefinition).spell_ability().targets[0], murder.object_id).has(vault.object_id), "now a creature")
	engine.priority.give(engine.state, 0)
	var r2 := Play.cast(engine, 0, murder, [vault.object_id])
	assert_true(r2.ok, r2.error)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, GRAVE, 1, "Mutavault"), 1, "destroyed")


func test_counters_and_anthems_count_for_power() -> void:
	var engine := Play.new_game(db)
	var bears := _bf(engine, 1, "Grizzly Bears")
	var slot := {"kind": "PERMANENT", "count": 1, "query": {"type": "creature", "power_min": 4}}
	var src := _bf(engine, 0, "Hill Giant")
	assert_true(not Query._matches(bears, src, slot.query), "2 power")
	bears.counters["+1/+1"] = 1
	assert_true(not Query._matches(bears, src, slot.query), "3 power")
	_bf(engine, 1, "Glorious Anthem")
	assert_true(Query._matches(bears, src, slot.query), "2 + 1 + 1 is 4")


func test_a_creature_land_is_everything_its_text_says() -> void:
	var engine := Play.new_game(db)
	var village := _bf(engine, 0, "Treetop Village")
	village.tapped = false
	Play.lands(engine, db, 0, "Forest", 2)
	assert_true(Play.activate(engine, 0, village, _ability_with(village, "becomes a 3/3")).ok)
	Play.resolve(engine)
	var snap: Dictionary = engine.layers.snapshot(engine.state, village)
	assert_eq(str(snap.type_line), "Land Creature — Ape", "still a land, now an Ape")
	assert_eq(Array(village.colors_now()), ["G"], "green")
	assert_eq([int(snap.power), int(snap.toughness)], [3, 3])
	assert_true(engine.has_keyword(village, "Trample"))
	engine.layers.clear_until_eot(engine.state)
	assert_eq(str(engine.layers.snapshot(engine.state, village).type_line), "Land", "and just a land again")
	assert_eq(Array(village.colors_now()), [], "colorless again")


func test_mutavault_is_every_creature_type() -> void:
	var engine := Play.new_game(db)
	var vault := _bf(engine, 0, "Mutavault")
	Play.lands(engine, db, 0, "Forest", 1)
	var src := _bf(engine, 0, "Hill Giant")
	assert_true(not Query._matches(vault, src, {"subtype": "Goblin"}))
	assert_true(Play.activate(engine, 0, vault, _ability_with(vault, "becomes a 2/2")).ok)
	Play.resolve(engine)
	assert_true(Query._matches(vault, src, {"subtype": "Goblin"}), "a Goblin")
	assert_true(Query._matches(vault, src, {"subtype": "Sliver"}), "and a Sliver")
	assert_true(not Query._matches(vault, src, {"subtype": "Forest"}), "but no Forest")


# --- "You may" ------------------------------------------------------------------------------------------

func test_you_may_return_a_card_is_asked() -> void:
	for yes in [true, false]:
		var engine := Play.new_game(db)
		engine.interactive_seats = [0]
		Play.put(engine, db, 0, GRAVE, "Divination")
		var asked: Array = []
		_bf(engine, 0, "Anarchist")
		Play.resolve(engine, func(dec: PlayerDecision) -> Variant:
			asked.append(str(dec.kind))
			return null if yes or dec.kind != &"OPTIONAL_YES_NO" else false)
		assert_true(asked.has("OPTIONAL_YES_NO"), "the player is asked")
		assert_eq(Play.count_in(engine, HAND, 0, "Divination"), 1 if yes else 0)


func test_soulherder_asks_before_it_flickers() -> void:
	for a in (db.definition_for("Soulherder") as CardDefinition).abilities:
		if (a as Ability).text.contains("you may exile another target creature"):
			assert_eq(str(((a as Ability).effects[0] as AbilityEffect).kind), "MAY")


func test_returning_another_permanent_returns_one() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Plains", 1)
	_bf(engine, 0, "Ambrosia Whiteheart")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, HAND, 0, "Plains"), 1, "\"another permanent\" is one permanent")


func test_omen_may_shuffle() -> void:
	var engine := Play.new_game(db)
	engine.interactive_seats = [0]
	Play.lands(engine, db, 0, "Island", 2)
	var omen := Play.put(engine, db, 0, HAND, "Omen")
	Play.cast(engine, 0, omen)
	var prompts: Array = []
	Play.resolve(engine, func(dec: PlayerDecision) -> Variant:
		prompts.append(dec.prompt.to_lower())
		return null)
	assert_true(prompts.any(func(p) -> bool: return str(p).contains("shuffle")), "\"You may shuffle\" is a question")


# --- Copies and their targets ---------------------------------------------------------------------------

func test_a_person_aims_the_copy() -> void:
	for keep in [true, false]:
		var engine := Play.new_game(db)
		engine.interactive_seats = [0]
		var bears := _bf(engine, 1, "Grizzly Bears")
		var giant := _bf(engine, 1, "Hill Giant")
		Play.lands(engine, db, 0, "Mountain", 1)
		Play.lands(engine, db, 0, "Island", 2)
		var bolt := Play.put(engine, db, 0, HAND, "Lightning Bolt")
		var twin := Play.put(engine, db, 0, HAND, "Twincast")
		assert_true(Play.cast(engine, 0, bolt, [bears.object_id]).ok)
		var spell: StackEntry = (engine.state.stack as MagicStack).top()
		var r := Play.cast(engine, 0, twin, [spell.stack_id])
		assert_true(r.ok, r.error)
		Play.resolve(engine, func(dec: PlayerDecision) -> Variant:
			if dec.kind == &"OPTIONAL_YES_NO":
				return null if not keep else false
			return giant.object_id if dec.candidates.has(giant.object_id) else null)
		assert_eq(Play.count_in(engine, GRAVE, 1, "Grizzly Bears"), 1, "the bolt or its copy")
		assert_eq(Play.count_in(engine, GRAVE, 1, "Hill Giant"), 0 if keep else 1, "the copy goes where it's pointed")


# --- Costs and payments -----------------------------------------------------------------------------------

func test_grim_lavamancer_exiles_two_cards() -> void:
	var engine := Play.new_game(db)
	var mage := _bf(engine, 0, "Grim Lavamancer")
	Play.lands(engine, db, 0, "Mountain", 1)
	Play.put(engine, db, 0, GRAVE, "Divination")
	var ab := Play.ability(mage)
	assert_true(not Play.activate(engine, 0, mage, ab, [TargetingManager.encode_player(1)]).ok, "one card isn't enough")
	var engine2 := Play.new_game(db)
	var mage2 := _bf(engine2, 0, "Grim Lavamancer")
	Play.lands(engine2, db, 0, "Mountain", 1)
	Play.put(engine2, db, 0, GRAVE, "Divination")
	Play.put(engine2, db, 0, GRAVE, "Murder")
	Play.put(engine2, db, 0, GRAVE, "Omen")
	var r := Play.activate(engine2, 0, mage2, Play.ability(mage2), [TargetingManager.encode_player(1)])
	assert_true(r.ok, r.error)
	Play.resolve(engine2)
	assert_eq(Play.life(engine2, 1), 38)
	assert_eq(engine2.state.zones.get_zone(GRAVE, 0).object_ids.size(), 1, "two of the three are gone")
	assert_eq(engine2.state.zones.get_zone(EXILE, 0).object_ids.size(), 2)


func test_caesar_needs_a_sacrifice_for_his_modes() -> void:
	var def := db.definition_for("Caesar, Legion's Emperor")
	var kinds: Array = ((def.abilities[0] as Ability).effects as Array).map(func(e) -> String: return str((e as AbilityEffect).kind))
	assert_eq(kinds, ["PAY_OPTIONAL", "REFLEXIVE"], "the sacrifice comes first, the modes only when it was made")
