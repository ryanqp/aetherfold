@tool
extends McpTestSuite

## Every word of a group or target phrase has to mean something: a word the reader doesn't know leaves the line unread instead of
## becoming a subtype nothing has (SubtypeDb, OracleIr.words_known), and qualifiers that depend on the game around a permanent
## (attacking, enchanted, modified) are answered by Query itself. Each test plays a real card whose line used to count as read
## while it did the wrong thing.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Icy Manipulator", "Ruination", "Diligent Excavator", "Eidolon of Blossoms", "Hour of Reckoning",
	"Ondu Knotmaster // Throw a Line", "Victim of Night", "Crypt Angel", "Woodland Changeling", "Raise the Alarm", "Glorious Anthem",
	"Orcish Oriflamme", "Grizzly Bears", "Hill Giant", "Ornithopter", "Bonesplitter", "Maze of Ith", "Anarchist", "Lightning Bolt",
	"Merfolk of the Pearl Trident", "Darksteel Forge", "Rope", "Burning Vengeance", "Reprieve", "Shinestriker", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_query_words"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _bf(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, EngineEnums.ZoneId.BATTLEFIELD, card_name)


func _q(phrase: String) -> Dictionary:
	return OracleIr.new()._general_query("target " + phrase)


func test_canonical_subtypes() -> void:
	for pair in [["allies", "Ally"], ["Plains", "Plains"], ["heroes", "Hero"], ["mice", "Mouse"], ["elves", "Elf"], ["zombies", "Zombie"],
			["armies", "Army"], ["Equipment", "Equipment"], ["servos", "Servo"], ["assembly-worker", "Assembly-Worker"]]:
		assert_eq(SubtypeDb.canonical(pair[0]), pair[1], pair[0])
	for word in ["historic", "without", "basic", "token", "artifact,", "enchantment", "colorless", "named", "time", "will", ""]:
		assert_eq(SubtypeDb.canonical(word), "", "'%s' is no subtype" % word)


func test_phrases() -> void:
	assert_eq(_q("artifact, creature, or land").get("type_any"), ["artifact", "creature", "land"])
	assert_eq(_q("nonbasic land"), {"nonbasic": true, "type": "land"})
	assert_eq(_q("creature without flying"), {"not_keyword": "Flying", "type": "creature"})
	assert_eq(_q("non-vampire, non-werewolf, non-zombie creature"), {"not_subtypes": ["Vampire", "Werewolf", "Zombie"], "type": "creature"})
	assert_eq(_q("nonwhite, nonblack creature"), {"not_colors": ["W", "B"], "type": "creature"})
	assert_eq(_q("blue or red creature"), {"any": [{"color": "U"}, {"color": "R"}], "type": "creature"})
	assert_eq(_q("creature or vehicle"), {"any": [{"type": "creature"}, {"subtype": "Vehicle"}]})
	assert_eq(_q("elf or warrior creature"), {"subtype_any": ["Elf", "Warrior"], "type": "creature"})
	assert_eq(_q("artifact, enchantment, or creature with flying"),
		{"any": [{"type": "artifact"}, {"type": "enchantment"}, {"keyword": "Flying", "type": "creature"}]}, "only the creature needs flying")
	assert_eq(_q("creature or planeswalker with mana value 3 or less"), {"mv_max": 3, "type_any": ["creature", "planeswalker"]}, "both")
	for unknown in ["differently named land", "stickered permanent", "kicked spell", "creature with frobnication"]:
		assert_true(_q(unknown).is_empty(), "'%s' isn't understood" % unknown)


func test_words_known_guard() -> void:
	assert_false(OracleIr.words_known([{"params": {"each": {"subtype": "Historic"}}}]), "a made-up subtype")
	assert_false(OracleIr.words_known({"subtype_any": ["Goblin", "Artifact,"]}), "one bad word among good ones")
	assert_true(OracleIr.words_known({"subtype": "$chosen"}), "a chosen type")
	var d := {"query": {"subtype": "allies"}}
	assert_true(OracleIr.words_known(d), "a plural")
	assert_eq((d.query as Dictionary).subtype, "Ally", "put in the spelling of a type line")


func test_icy_manipulator_has_all_its_targets() -> void:
	var engine := Play.new_game(db)
	var icy := _bf(engine, 0, "Icy Manipulator")
	Play.lands(engine, db, 0, "Island", 1)
	var bears := _bf(engine, 1, "Grizzly Bears")
	var land := _bf(engine, 1, "Forest")
	var anthem := _bf(engine, 1, "Glorious Anthem")
	var ab := Play.ability(icy)
	var legal: Array = engine.targeting.legal_ids(engine, (ab.targets[0] as Dictionary) if ab.targets[0] is Dictionary else ab.targets[0].query, icy.object_id)
	assert_true(legal.has(icy.object_id), "an artifact")
	assert_false(legal.has(anthem.object_id), "not an enchantment")
	assert_true(Play.activate(engine, 0, icy, ab, [land.object_id]).ok, "a land")
	Play.resolve(engine)
	assert_true(land.tapped, "tapped")
	icy.tapped = false
	Play.lands(engine, db, 0, "Island", 1)
	assert_true(Play.activate(engine, 0, icy, ab, [bears.object_id]).ok, "a creature")
	Play.resolve(engine)
	assert_true(bears.tapped, "tapped")


func test_ruination_spares_basics() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 1, "Forest")
	_bf(engine, 1, "Maze of Ith")
	Play.lands(engine, db, 0, "Mountain", 4)
	assert_true(Play.cast(engine, 0, Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Ruination")).ok, "cast")
	Play.resolve(engine)
	assert_true(Play.on_battlefield(engine, 1, "Forest") != null, "a basic stays")
	assert_true(Play.on_battlefield(engine, 1, "Maze of Ith") == null, "a nonbasic is destroyed")
	assert_true(Play.on_battlefield(engine, 0, "Mountain") != null, "mine too stay")


func test_excavator_sees_historic_spells_only() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 0, "Diligent Excavator")
	Play.lands(engine, db, 0, "Forest", 2)
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, 1)
	var before := lib.object_ids.size()
	var at_opp := func(dec: PlayerDecision) -> Variant:
		return TargetingManager.encode_player(1) if dec.candidates.has(TargetingManager.encode_player(1)) else null
	assert_true(Play.cast(engine, 0, Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")).ok, "Bears")
	Play.resolve(engine, at_opp)
	assert_eq(lib.object_ids.size(), before, "Grizzly Bears isn't historic")
	assert_true(Play.cast(engine, 0, Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Ornithopter")).ok, "Ornithopter")
	Play.resolve(engine, at_opp)
	assert_eq(lib.object_ids.size(), before - 2, "an artifact is: two cards milled")


func test_constellation_counts_any_enchantment() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 0, "Eidolon of Blossoms")
	Play.resolve(engine)
	var hand := Play.hand(engine, 0)
	_bf(engine, 0, "Glorious Anthem")
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand + 1, "an enchantment that isn't a creature")
	_bf(engine, 0, "Grizzly Bears")
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand + 1, "not a plain creature")


func test_hour_of_reckoning_spares_tokens() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Plains", 9)
	assert_true(Play.cast(engine, 0, Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Raise the Alarm")).ok, "two Soldiers")
	Play.resolve(engine)
	_bf(engine, 1, "Hill Giant")
	assert_true(Play.cast(engine, 0, Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Hour of Reckoning")).ok, "cast")
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), 2, "the tokens stay")
	assert_true(Play.on_battlefield(engine, 1, "Hill Giant") == null, "the Giant doesn't")


func test_victim_of_night_and_a_changeling() -> void:
	var engine := Play.new_game(db)
	var changeling := _bf(engine, 1, "Woodland Changeling")
	var bears := _bf(engine, 1, "Grizzly Bears")
	var q := {"not_subtypes": ["Vampire", "Werewolf", "Zombie"], "type": "creature"}
	assert_true(Query._matches(bears, bears, q), "Grizzly Bears can be the victim")
	assert_false(Query._matches(changeling, changeling, q), "a changeling is a Vampire (CR 702.73a)")
	assert_false(Query._matches(changeling, changeling, {"subtype": "Equipment"}), "but no Equipment")


func test_graveyard_cards_by_color_and_kind() -> void:
	var engine := Play.new_game(db)
	Play.put(engine, db, 0, EngineEnums.ZoneId.GRAVEYARD, "Grizzly Bears")
	_bf(engine, 0, "Crypt Angel")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Grizzly Bears"), 0, "green: not a target")
	Play.put(engine, db, 0, EngineEnums.ZoneId.GRAVEYARD, "Merfolk of the Pearl Trident")
	_bf(engine, 0, "Crypt Angel")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Merfolk of the Pearl Trident"), 1, "blue: returned")
	Play.put(engine, db, 0, EngineEnums.ZoneId.GRAVEYARD, "Lightning Bolt")
	Play.put(engine, db, 0, EngineEnums.ZoneId.GRAVEYARD, "Ruination")
	_bf(engine, 0, "Anarchist")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Ruination"), 1, "a sorcery card")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Lightning Bolt"), 0, "not the instant")


func test_oriflamme_only_while_attacking() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 0, "Orcish Oriflamme")
	var bears := _bf(engine, 0, "Grizzly Bears")
	assert_eq(int(engine.layers.snapshot(engine.state, bears).power), 2, "at home: 2/2")
	var cs := CombatState.new()
	cs.attacker_ids.append(bears.object_id)
	engine.state.combat = cs
	assert_eq(int(engine.layers.snapshot(engine.state, bears).power), 3, "attacking: 3/2")
	engine.state.combat = CombatState.new()
	assert_eq(int(engine.layers.snapshot(engine.state, bears).power), 2, "after combat")


func test_modified_creature_dies() -> void:
	var engine := Play.new_game(db)
	var knot := _bf(engine, 0, "Ondu Knotmaster // Throw a Line")
	var plain := _bf(engine, 0, "Hill Giant")
	engine.state.zones.move(plain.object_id, EngineEnums.ZoneId.GRAVEYARD)
	Play.resolve(engine)
	assert_eq(int(knot.counters.get("+1/+1", 0)), 0, "an unmodified creature")
	var bears := _bf(engine, 0, "Grizzly Bears")
	_bf(engine, 0, "Bonesplitter").attached_to = bears.object_id
	engine.state.zones.move(bears.object_id, EngineEnums.ZoneId.GRAVEYARD)
	Play.resolve(engine)
	assert_eq(int(knot.counters.get("+1/+1", 0)), 2, "equipped as it died: modified (CR 603.10a, 700.9)")


func test_group_statics_for_any_kind_of_permanent() -> void:
	var engine := Play.new_game(db)
	var relic := _bf(engine, 0, "Ornithopter")
	var stone := _bf(engine, 0, "Bonesplitter")
	var bears := _bf(engine, 0, "Grizzly Bears")
	_bf(engine, 0, "Darksteel Forge")
	assert_true(engine.has_keyword(relic, "Indestructible") and engine.has_keyword(stone, "Indestructible"), "every artifact I control")
	assert_false(engine.has_keyword(bears, "Indestructible"), "not a creature that isn't one")


func test_one_blocker_from_an_equipment() -> void:
	var engine := Play.new_game(db)
	var bears := _bf(engine, 0, "Grizzly Bears")
	assert_false(engine.single_blocker_only(bears), "on its own")
	_bf(engine, 0, "Rope").attached_to = bears.object_id
	assert_true(engine.single_blocker_only(bears), "with Rope attached")


func test_spells_cast_from_the_graveyard() -> void:
	var tm := TriggerManager.new()
	var def := db.definition_for("Burning Vengeance")
	var trig: Dictionary = {}
	for a in def.abilities:
		if (a as Ability).kind == &"TRIGGERED":
			trig = (a as Ability).trigger
	assert_eq(str((trig.get("filter", {}) as Dictionary).get("from_zone", "")), "GRAVEYARD", "only spells cast from there")
	assert_true(tm != null)


func test_reprieve_takes_a_spell_back() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Plains", 4)
	Play.lands(engine, db, 0, "Forest", 2)
	assert_true(Play.cast(engine, 0, Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")).ok, "Bears on the stack")
	var sid := int(((engine.state.stack as MagicStack).top() as StackEntry).stack_id)
	assert_true(Play.cast(engine, 0, Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Reprieve"), [sid]).ok, "Reprieve on it")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Grizzly Bears"), 1, "back in hand")
	assert_true(Play.on_battlefield(engine, 0, "Grizzly Bears") == null, "it never resolved")


func test_colors_among_permanents() -> void:
	var engine := Play.new_game(db)
	_bf(engine, 0, "Grizzly Bears")
	_bf(engine, 0, "Hill Giant")
	_bf(engine, 1, "Glorious Anthem")
	var hand := Play.hand(engine, 0)
	_bf(engine, 0, "Shinestriker")
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), hand + 3, "green, red and its own blue; not the opponent's white")
