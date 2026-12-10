@tool
extends McpTestSuite

## "As ~ enters, choose a [nonland] card name" and the locks that read the chosen name (Pithing Needle, Phyrexian Revoker,
## Meddling Mage). Real catalog text, played through RulesEngine.submit.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Pithing Needle", "Phyrexian Revoker", "Meddling Mage", "Goblin Bombardment", "Sol Ring", "Lightning Bolt",
	"Grizzly Bears", "Mountain", "Island", "Plains"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_chosen_name"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	var obj := Play.put(engine, db, pid, zone, card_name)
	assert_true(obj != null, "%s is in the catalog" % card_name)
	return obj


## Casts `card_name` for player 0 from hand and resolves it (answers with `answer`); returns it on the battlefield.
func _cast_in(engine: RulesEngine, card_name: String, lands: String, n: int, answer: Callable = Callable()) -> GameObject:
	Play.lands(engine, db, 0, lands, n)
	var card := _put(engine, 0, EngineEnums.ZoneId.HAND, card_name)
	var r := Play.cast(engine, 0, card)
	assert_true(r.ok, "%s: %s" % [card_name, r.error])
	Play.resolve(engine, answer)
	return Play.on_battlefield(engine, 0, card_name)


func test_the_cards_read_completely() -> void:
	for n in ["Pithing Needle", "Phyrexian Revoker", "Meddling Mage"]:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)


func test_pithing_needle_names_an_opponents_activated_ability_and_locks_it() -> void:
	var engine := Play.new_game(db)
	var bomb := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Goblin Bombardment")
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var needle := _cast_in(engine, "Pithing Needle", "Mountain", 1)
	assert_true(needle != null)
	assert_eq(needle.chosen_name, "Goblin Bombardment", "the bot names the permanent with an activated ability")
	assert_true(engine.activation_locked(bomb, false), "its ability can't be activated")
	engine.priority.give(engine.state, 1)
	assert_eq(engine._activation_reason(bomb, Play.ability(bomb)), "CANT_BE_ACTIVATED")


func test_pithing_needle_leaves_mana_abilities_alone_but_phyrexian_revoker_does_not() -> void:
	var engine := Play.new_game(db)
	var ring := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Sol Ring")
	var needle := _cast_in(engine, "Pithing Needle", "Mountain", 1, func(_d: PlayerDecision) -> Variant: return "Sol Ring")
	needle.chosen_name = "Sol Ring"
	assert_false(engine.activation_locked(ring, true), "Pithing Needle: unless they're mana abilities")
	var engine2 := Play.new_game(db)
	var ring2 := _put(engine2, 1, EngineEnums.ZoneId.BATTLEFIELD, "Sol Ring")
	var revoker := _put(engine2, 0, EngineEnums.ZoneId.BATTLEFIELD, "Phyrexian Revoker")
	revoker.chosen_name = "Sol Ring"
	assert_true(engine2.activation_locked(ring2, true), "Phyrexian Revoker stops mana abilities too")


func test_a_person_picks_the_name_from_the_cards_everyone_can_see() -> void:
	var engine := Play.new_game(db)
	engine.interactive_seats = [0]
	_put(engine, 1, EngineEnums.ZoneId.GRAVEYARD, "Lightning Bolt")
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var offered: Array = []
	Play.lands(engine, db, 0, "Island", 1)  ## Meddling Mage costs {W}{U}
	var mage := _cast_in(engine, "Meddling Mage", "Plains", 1, func(dec: PlayerDecision) -> Variant:
		for c in dec.candidates:
			offered.append(str(c))
		return "Lightning Bolt")
	assert_true(mage != null, "Meddling Mage resolved")
	if mage == null:
		return
	assert_true(offered.has("Lightning Bolt") and offered.has("Grizzly Bears"), "public cards are offered: %s" % str(offered))
	assert_eq(mage.chosen_name, "Lightning Bolt")
	## The opponent can't cast a Lightning Bolt now.
	var bolt := _put(engine, 1, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	Play.lands(engine, db, 1, "Mountain", 1)
	engine.priority.give(engine.state, 1)
	var castable := false
	for act in engine.legal_actions(1):
		if (act as GameAction).kind == GameAction.Kind.CAST_SPELL and (act as GameAction).object_id == bolt.object_id:
			castable = true
	assert_false(castable, "Meddling Mage: spells with the chosen name can't be cast")
	assert_false(Play.cast(engine, 1, bolt, [TargetingManager.encode_player(0)]).ok)
