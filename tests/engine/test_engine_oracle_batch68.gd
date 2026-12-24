@tool
extends McpTestSuite

## Sixty-eighth group of December 2026 wordings, played with real catalog cards: Role tokens (CR 111.10, 303.7) - "create a Cursed
## Role token attached to it" (Cursed Courtier), "... attached to target creature" (Spiteful Hexmage), "Target creature gets +2/+0
## until end of turn. Create a Monster Role token attached to it." (Monstrous Rage). The Role is an Aura token whose rules are read
## from its own text (TokenCatalog.TEXT_TOKENS); a player keeps only their newest Role on a permanent (CR 704.5y).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Cursed Courtier", "Spiteful Hexmage", "Monstrous Rage", "Cut In", "Witch's Mark", "Miraculous Recovery", "Lightning Bolt", "Hill Giant", "Grizzly Bears",
	"Glorious Anthem", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch68"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _bf(engine: RulesEngine, pid: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, EngineEnums.ZoneId.BATTLEFIELD, card_name)


func _roles(engine: RulesEngine, on: GameObject) -> Array:
	var out: Array = []
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.attached_to == on.object_id:
			out.append((o.definition as CardDefinition).name)
	return out


func _role(engine: RulesEngine, id: String, on: GameObject, pid: int) -> GameObject:
	var def := TokenCatalog.new().definition_for(id)
	var o: GameObject = engine.state.zones.create(pid, EngineEnums.ZoneId.BATTLEFIELD, {definition = def, is_token = true, controller_id = pid})
	o.attached_to = on.object_id
	return o


func test_every_role_reads_completely() -> void:
	for id in ["cursed_role", "monster_role", "royal_role", "sorcerer_role", "virtuous_role", "wicked_role", "young_hero_role"]:
		var def := TokenCatalog.new().definition_for(id)
		assert_true(def != null and def.type_line == "Token Enchantment — Aura Role", id)
		assert_eq(CardDatabase.new().unread_lines(def).size(), 0, "%s: every line is read" % id)


func test_cursed_courtier_curses_itself() -> void:
	var engine := Play.new_game(db)
	var courtier := _bf(engine, 0, "Cursed Courtier")
	Play.resolve(engine)
	assert_eq(_roles(engine, courtier), ["Cursed Role"], "the Role is on it")
	var snap: Dictionary = engine.layers.snapshot(engine.state, courtier)
	assert_eq([int(snap.power), int(snap.toughness)], [1, 1], "base 1/1")
	assert_true(engine.has_keyword(courtier, "Lifelink"), "it keeps its abilities")


func test_monstrous_rage() -> void:
	var engine := Play.new_game(db)
	var giant := _bf(engine, 0, "Hill Giant")
	Play.lands(engine, db, 0, "Mountain", 1)
	assert_true(Play.cast(engine, 0, Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Monstrous Rage"), [giant.object_id]).ok, "cast")
	Play.resolve(engine)
	assert_eq(int(engine.layers.snapshot(engine.state, giant).power), 6, "3 + 2 + 1")
	assert_true(engine.has_keyword(giant, "Trample"), "trample from the Role")
	engine.layers.clear_until_eot(engine.state)
	assert_eq(int(engine.layers.snapshot(engine.state, giant).power), 4, "the Role stays")


func test_only_the_newest_role_of_a_player_stays() -> void:
	var engine := Play.new_game(db)
	var giant := _bf(engine, 0, "Hill Giant")
	_role(engine, "royal_role", giant, 0)
	_role(engine, "cursed_role", giant, 1)
	engine.sba.check(engine)
	assert_eq(_roles(engine, giant).size(), 2, "one each from two players")
	_role(engine, "monster_role", giant, 0)
	engine.sba.check(engine)
	var left := _roles(engine, giant)
	assert_true(left.has("Monster Role") and left.has("Cursed Role") and not left.has("Royal Role"), "my older Role is gone: %s" % str(left))


func test_wicked_role_drains_as_it_leaves() -> void:
	var engine := Play.new_game(db)
	var giant := _bf(engine, 0, "Hill Giant")
	_role(engine, "wicked_role", giant, 0)
	var life := Play.life(engine, 1)
	_role(engine, "royal_role", giant, 0)
	engine.sba.check(engine)
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), life - 1, "replaced: each opponent loses 1 life")


func test_virtuous_role_counts_enchantments() -> void:
	var engine := Play.new_game(db)
	var bears := _bf(engine, 0, "Grizzly Bears")
	_role(engine, "virtuous_role", bears, 0)
	assert_eq(int(engine.layers.snapshot(engine.state, bears).power), 3, "the Role itself is an enchantment")
	_bf(engine, 1, "Glorious Anthem")
	assert_eq(int(engine.layers.snapshot(engine.state, bears).power), 3, "not the opponent's")


func test_no_target_no_role() -> void:
	var engine := Play.new_game(db)
	Play.lands(engine, db, 0, "Mountain", 2)
	assert_true(Play.cast(engine, 0, Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Witch's Mark")).ok, "cast without a creature")
	Play.resolve(engine)
	assert_eq(Play.tokens(engine, 0), 0, "a Role needs something to be attached to")


func test_it_is_the_card_just_returned() -> void:
	var engine := Play.new_game(db)
	var card := Play.put(engine, db, 0, EngineEnums.ZoneId.GRAVEYARD, "Hill Giant")
	Play.lands(engine, db, 0, "Plains", 5)
	assert_true(Play.cast(engine, 0, Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Miraculous Recovery"), [card.object_id]).ok, "cast")
	Play.resolve(engine)
	var back := Play.on_battlefield(engine, 0, "Hill Giant")
	assert_true(back != null and int(back.counters.get("+1/+1", 0)) == 1, "the counter goes on the returned creature")


func test_granted_ward_triggers() -> void:
	var engine := Play.new_game(db)
	var bears := _bf(engine, 1, "Grizzly Bears")
	assert_eq(engine.kw.wards_of(bears).size(), 0, "no ward of its own")
	_role(engine, "royal_role", bears, 1)
	assert_eq(engine.kw.wards_of(bears), [{"cost": "{1}", "life": 0}], "ward {1} from the Role")
	Play.lands(engine, db, 0, "Mountain", 1)
	assert_true(Play.cast(engine, 0, Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt"), [bears.object_id]).ok, "Bolt it with no mana left over")
	Play.resolve(engine)
	assert_true(Play.on_battlefield(engine, 1, "Grizzly Bears") != null, "countered by ward")
