@tool
extends McpTestSuite

## The green button and clicking a card too early (GameSession.pass_to_next_part, settle_for, plain_error): a player stuck in their
## draw step under Spiteful Visions, with an instant in hand, had to press "Main 1" once per trigger and nothing on screen said so.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Spiteful Visions", "Valgavoth, Harrower of Souls", "Chaos Warp", "Hill Giant", "Mountain", "Island", "Lightning Bolt", "Divination",
	"Grizzly Bears", "Prodigal Sorcerer"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND

var db: CardDatabase


func suite_name() -> String:
	return "engine_right_moment"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


## Your turn, at the start of the draw step, with the card for the turn still on the deck.
func _at_draw(visions: int = 0) -> GameSession:
	var session := GameSession.new()
	session.match_start = GameSession.MatchStart.MAIN_GAME
	session.engine = Play.new_game(db)
	session.db = db
	session.you_seat = 0
	session.manual_draw = true
	var e := session.engine
	e.manual_draw_seats = [0]
	for _i in 5:
		Play.put(e, db, 0, BF, "Mountain")
	Play.put(e, db, visions, BF, "Spiteful Visions")
	Play.put(e, db, 0, HAND, "Chaos Warp")
	session.end_you_turn()
	session.pass_until_active(0)
	return session


func _named(session: GameSession, zone: int, card_name: String) -> GameObject:
	var z: Zone = session.engine.state.zones.get_zone(zone, 0) if zone != BF else session.engine.state.zones.get_zone(BF)
	for oid in z.object_ids:
		var o: GameObject = session.engine.state.objects[oid]
		if (o.definition as CardDefinition).name == card_name:
			return o
	return null


func test_drawing_under_spiteful_visions_ends_in_main_one() -> void:
	for owner in 2:
		var session := _at_draw(owner)
		assert_true(session.draw_waiting(), "waiting for the draw")
		var life := int(session.engine.state.players[0].life)
		session.ack_draw()
		assert_eq(session.view.turn_track, "main1", "one click on the deck")
		assert_true((session.engine.state.stack as MagicStack).is_empty(), "nothing left waiting")
		assert_eq(int(session.engine.state.players[0].life), life - 2, "both draws still cost 1 life each")


func test_clicking_a_creature_in_the_draw_step_plays_it() -> void:
	var session := _at_draw()
	var giant := Play.put(session.engine, db, 0, HAND, "Hill Giant")
	session.engine.take_turn_draw(0)
	session.rebuild_view()
	assert_eq(session.view.turn_track, "draw", "still the draw step, with triggers waiting")
	assert_false((session.engine.state.stack as MagicStack).is_empty(), "waiting")
	assert_eq(session.cast_auto(0, giant.object_id).error, "illegal timing", "too early on its own")
	session.settle_for(giant.object_id)
	assert_eq(session.view.turn_track, "main1", "the click goes to the main phase first")
	assert_true(session.cast_auto(0, giant.object_id).ok, "and then it's cast")
	assert_true(_named(session, BF, "Hill Giant") != null, "on the battlefield")


func test_clicking_a_land_in_the_draw_step_plays_it() -> void:
	var session := _at_draw()
	var land := Play.put(session.engine, db, 0, HAND, "Mountain")
	session.engine.take_turn_draw(0)
	session.settle_for(land.object_id)
	assert_true(session.play_land(land.object_id).ok, "played")


func test_an_instant_can_still_be_cast_in_the_draw_step() -> void:
	var session := _at_draw()
	session.engine.take_turn_draw(0)
	session.settle_for(_named(session, HAND, "Chaos Warp").object_id)
	assert_eq(TableView._track_of(session.engine.state.phase), "draw", "an instant doesn't move the turn on")


func test_nothing_is_skipped_before_you_draw() -> void:
	var session := _at_draw()
	var giant := Play.put(session.engine, db, 0, HAND, "Hill Giant")
	session.settle_for(giant.object_id)
	session.pass_to_next_part()
	assert_true(session.draw_waiting(), "the draw is still yours to take")
	assert_true(session.plain_error("illegal timing", giant.object_id).contains("click your deck"), "and it says so")


func test_the_button_does_not_skip_a_main_phase() -> void:
	var session := _at_draw()
	session.ack_draw()
	var e := session.engine
	var fx := AbilityEffect.new()
	fx.kind = &"GAIN_LIFE"
	fx.params = {"n": 3}
	for _i in 2:
		e.put_synthetic(null, 0, [fx], {})
	e.priority.give(e.state, 0)
	var life := int(e.state.players[0].life)
	session.pass_to_next_part()
	assert_eq(int(e.state.players[0].life), life + 6, "both waiting triggers happened")
	assert_eq(session.view.turn_track, "main1", "and it's still Main 1")
	session.pass_to_next_part()
	assert_eq(session.view.turn_track, "combat", "now it moves on")


func test_it_stops_for_what_the_rival_cast() -> void:
	var session := _at_draw()
	var e := session.engine
	e.take_turn_draw(0)
	Play.put(e, db, 1, BF, "Mountain")
	var bolt := Play.put(e, db, 1, HAND, "Lightning Bolt")
	e.priority.give(e.state, 1)
	assert_true(Play.cast(e, 1, bolt, [TargetingManager.encode_player(0)]).ok, "the rival's Bolt")
	e.priority.give(e.state, 0)
	assert_true(session.rival_waiting(), "something to answer")
	var giant := Play.put(e, db, 0, HAND, "Hill Giant")
	session.settle_for(giant.object_id)
	assert_true(session.rival_waiting(), "clicking a creature doesn't let the Bolt through")
	var said := session.plain_error("illegal timing", giant.object_id)
	assert_true(said.contains("Lightning Bolt"), "it names what is waiting: " + said)


func test_refusals_are_in_plain_words() -> void:
	var session := _at_draw()
	session.ack_draw()
	var e := session.engine
	var dragon := Play.put(e, db, 0, HAND, "Divination")
	var r := session.cast_auto(0, dragon.object_id)
	assert_false(r.ok, "no blue mana")
	assert_true(session.plain_error(r.error, dragon.object_id).begins_with("Not enough mana for Divination"), r.error)
	var one := Play.put(e, db, 0, HAND, "Mountain")
	var two := Play.put(e, db, 0, HAND, "Mountain")
	assert_true(session.play_land(one.object_id).ok, "first land")
	var again := session.play_land(two.object_id)
	assert_false(again.ok, "second land")
	assert_true(session.plain_error(again.error, two.object_id).contains("already played a land"), session.plain_error(again.error, two.object_id))
	e.state.phase = EngineEnums.Phase.COMBAT
	assert_true(session.plain_error("illegal timing", dragon.object_id).contains("Main 2"), "during combat")
	for bad in ["illegal timing", "cannot pay", "not your priority", "can't cast it now"]:
		assert_ne(session.plain_error(bad, dragon.object_id), bad, bad)
