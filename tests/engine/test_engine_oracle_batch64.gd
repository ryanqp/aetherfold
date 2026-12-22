@tool
extends McpTestSuite

## Sixty-fourth group of December 2026 wordings, played with real catalog cards: "you may <pay something>. If you do / When you do,
## ..." where the payment is a sacrifice, a discard or exiling cards from your graveyard (PAY_OPTIONAL opt_cost: what follows
## happens only if it was paid) - Heart-Piercer Manticore ("sacrifice another creature. When you do, ~ deals damage equal to that
## creature's power to any target": the sacrificed creature's power), Pack Guardian ("discard a land card. If you do, create a 2/2
## green Wolf creature token") and Masked Vandal ("exile a creature card from your graveyard. If you do, exile target artifact or
## enchantment an opponent controls").

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Heart-Piercer Manticore", "Pack Guardian", "Masked Vandal", "Skywarp Skaab", "Hill Giant", "Grizzly Bears", "Ornithopter",
	"Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch64"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


func _line_unread(card_name: String, fragment: String) -> bool:
	var def := db.definition_for(card_name)
	if def == null:
		return true
	for st in db.line_status(def):
		if str(st.line).contains(fragment) and not bool(st.read):
			return true
	return false


## Picks the opponent when they're a choice; otherwise the default (the first candidate, "yes").
func _at_opponent(dec: PlayerDecision) -> Variant:
	var opp := TargetingManager.encode_player(1)
	if dec.candidates.has(opp):
		return opp
	return null


func test_lines_are_read() -> void:
	assert_false(_line_unread("Heart-Piercer Manticore", "sacrifice another creature"), "Heart-Piercer Manticore")
	assert_false(_line_unread("Pack Guardian", "discard a land card"), "Pack Guardian")
	assert_false(_line_unread("Masked Vandal", "exile a creature card from your graveyard"), "Masked Vandal")


func test_heart_piercer_flings_the_sacrificed_power() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var life := Play.life(engine, 1)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Heart-Piercer Manticore")
	Play.resolve(engine, _at_opponent)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Hill Giant"), 1, "Hill Giant sacrificed")
	assert_eq(Play.life(engine, 1), life - 3, "3 damage: Hill Giant's power")
	assert_true(Play.on_battlefield(engine, 0, "Heart-Piercer Manticore") != null, "not itself")


func test_heart_piercer_with_nothing_to_sacrifice() -> void:
	var engine := Play.new_game(db)
	var life := Play.life(engine, 1)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Heart-Piercer Manticore")
	Play.resolve(engine, _at_opponent)
	assert_eq(Play.life(engine, 1), life, "no other creature: no damage")
	assert_true(Play.on_battlefield(engine, 0, "Heart-Piercer Manticore") != null, "it stays")


func test_pack_guardian_discards_a_land() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.HAND, "Forest")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Pack Guardian")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Forest"), 1, "the Forest was discarded")
	assert_eq(Play.tokens(engine, 0), 1, "a Wolf")


func test_pack_guardian_without_a_land_makes_no_wolf() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Pack Guardian")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Grizzly Bears"), 1, "a nonland card can't pay")
	assert_eq(Play.tokens(engine, 0), 0, "no Wolf")


func test_masked_vandal() -> void:
	var engine := Play.new_game(db)
	var thopter := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Ornithopter")
	_put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Grizzly Bears")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Masked Vandal")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 0, "Grizzly Bears"), 1, "the Bears card was exiled from my graveyard")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.EXILE, 1, "Ornithopter"), 1, "their Ornithopter exiled")
	assert_true(engine.state.objects.get(thopter.object_id) == null or (engine.state.objects[thopter.object_id] as GameObject).zone != EngineEnums.ZoneId.BATTLEFIELD, "gone")


func test_the_payment_can_be_declined() -> void:
	var engine := Play.new_game(db)
	engine.interactive_seats = [0]
	_put(engine, 0, EngineEnums.ZoneId.HAND, "Forest")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Pack Guardian")
	var asked := [0]
	Play.resolve(engine, func(_dec: PlayerDecision) -> Variant:
		asked[0] += 1
		return false)
	assert_true(asked[0] > 0, "the player was asked")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Forest"), 1, "nothing discarded")
	assert_eq(Play.tokens(engine, 0), 0, "and no Wolf")


## A person paying with two cards picks them one after the other (each question pauses the resolution and resumes it).
func test_a_person_picks_both_cards() -> void:
	var engine := Play.new_game(db)
	engine.interactive_seats = [0]
	for n in ["Hill Giant", "Grizzly Bears", "Ornithopter"]:
		_put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, n)
	_put(engine, 0, EngineEnums.ZoneId.GRAVEYARD, "Forest")
	var hand := Play.hand(engine, 0)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Skywarp Skaab")
	Play.resolve(engine)
	assert_eq(engine.state.zones.get_zone(EngineEnums.ZoneId.EXILE, 0).object_ids.size(), 2, "two different creature cards exiled")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Forest"), 1, "never the land")
	assert_eq(Play.hand(engine, 0), hand + 1, "one card drawn")
