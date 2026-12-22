@tool
extends McpTestSuite

## Thirty-ninth group of December 2026 wordings, played with real catalog cards: "Untap those creatures" / "Untap them" after a
## group pump (War Flare), "Put a stun counter on each of them" after targets (Succumb to the Cold), "put a +1/+1 counter on that
## creature" in a trigger about another creature (Good-Fortune Unicorn), "target creature or Vehicle you control" (Tales of Master
## Seshiro), "If you win, ..." after a clash (CR 701.23, the CLASH link: Nath's Elite, Research the Deep) and "Shuffle the cards
## from your hand into your library, then draw that many cards" (Whirlpool Rider).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["War Flare", "Essence of Antiquity", "Succumb to the Cold", "Good-Fortune Unicorn", "Tales of Master Seshiro",
	"Nath's Elite", "Research the Deep", "Whirlpool Rider", "Grizzly Bears", "Hill Giant", "Island",
	"Plains", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch39"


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


## Puts `card_name` on top of player `pid`'s library.
func _on_top(engine: RulesEngine, pid: int, card_name: String) -> void:
	var o := _put(engine, pid, EngineEnums.ZoneId.LIBRARY, card_name)
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	lib.object_ids.erase(o.object_id)
	lib.object_ids.insert(0, o.object_id)


func test_lines_are_read() -> void:
	assert_false(_line_unread("War Flare", "Untap those creatures"), "War Flare")
	assert_false(_line_unread("Essence of Antiquity", "Untap them"), "Essence of Antiquity")
	assert_false(_line_unread("Succumb to the Cold", "each of them"), "Succumb to the Cold")
	assert_false(_line_unread("Good-Fortune Unicorn", "that creature"), "Good-Fortune Unicorn")
	assert_false(_line_unread("Tales of Master Seshiro", "creature or Vehicle"), "Tales of Master Seshiro")
	assert_false(_line_unread("Nath's Elite", "If you win"), "Nath's Elite")
	assert_false(_line_unread("Research the Deep", "If you win"), "Research the Deep")
	assert_false(_line_unread("Whirlpool Rider", "draw that many"), "Whirlpool Rider")


func test_war_flare_pumps_and_untaps_your_creatures() -> void:
	var engine := Play.new_game(db)
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	bears.tapped = true
	var theirs := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	theirs.tapped = true
	Play.lands(engine, db, 0, "Mountain", 1)
	Play.lands(engine, db, 0, "Plains", 3)
	var flare := _put(engine, 0, EngineEnums.ZoneId.HAND, "War Flare")
	assert_true(Play.cast(engine, 0, flare).ok, "cast War Flare")
	Play.resolve(engine)
	assert_eq(engine.power_of(bears), 4, "+2/+1")
	assert_false(bears.tapped, "untapped")
	assert_true(theirs.tapped, "the opponent's creature stays tapped")


func test_succumb_to_the_cold_stuns_each_target() -> void:
	var engine := Play.new_game(db)
	var a := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var b := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.lands(engine, db, 0, "Island", 3)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Succumb to the Cold")
	assert_true(Play.cast(engine, 0, spell, [a.object_id, b.object_id]).ok, "two targets")
	Play.resolve(engine)
	assert_true(a.tapped and b.tapped, "both tapped")
	assert_eq(int(a.counters.get("stun", 0)), 1, "a stun counter on Hill Giant")
	assert_eq(int(b.counters.get("stun", 0)), 1, "and on the Bears")


func test_good_fortune_unicorn_counts_the_entering_creature() -> void:
	var engine := Play.new_game(db)
	var unicorn := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Good-Fortune Unicorn")
	Play.resolve(engine)
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.resolve(engine)
	assert_eq(int(bears.counters.get("+1/+1", 0)), 1, "the Bears get the counter")
	assert_eq(int(unicorn.counters.get("+1/+1", 0)), 0, "not the Unicorn")


func test_seshiro_chapter_can_target_a_creature() -> void:
	var def := db.definition_for("Tales of Master Seshiro")
	var found := false
	for a in def.abilities:
		for t in (a as Ability).targets:
			var q: Dictionary = (t as Dictionary).get("query", {})
			if q.get("any") is Array and (q["any"] as Array).size() == 2:
				found = true
				assert_eq(str(q.get("controller", "")), "SOURCE_CONTROLLER", "you control")
	assert_true(found, "a creature or a Vehicle")


func test_nath_s_elite_wins_a_clash_for_a_counter() -> void:
	var engine := Play.new_game(db)
	_on_top(engine, 0, "Hill Giant")
	_on_top(engine, 1, "Island")
	Play.lands(engine, db, 0, "Forest", 5)
	var elite := _put(engine, 0, EngineEnums.ZoneId.HAND, "Nath's Elite")
	assert_true(Play.cast(engine, 0, elite).ok, "cast Nath's Elite")
	Play.resolve(engine)
	var on_bf := Play.on_battlefield(engine, 0, "Nath's Elite")
	assert_true(on_bf != null, "it resolved")
	if on_bf != null:
		assert_eq(int(on_bf.counters.get("+1/+1", 0)), 1, "a 4 against a 0: won, one counter")


func test_nath_s_elite_loses_a_clash() -> void:
	var engine := Play.new_game(db)
	_on_top(engine, 0, "Island")
	_on_top(engine, 1, "Hill Giant")
	Play.lands(engine, db, 0, "Forest", 5)
	var elite := _put(engine, 0, EngineEnums.ZoneId.HAND, "Nath's Elite")
	assert_true(Play.cast(engine, 0, elite).ok, "cast Nath's Elite")
	Play.resolve(engine)
	var on_bf := Play.on_battlefield(engine, 0, "Nath's Elite")
	if on_bf != null:
		assert_eq(int(on_bf.counters.get("+1/+1", 0)), 0, "lost: no counter")


func test_research_the_deep_returns_itself_on_a_win() -> void:
	var engine := Play.new_game(db)
	## (the draw takes the top card first, so the clash reveals the card under it)
	_on_top(engine, 0, "Hill Giant")
	_on_top(engine, 0, "Island")
	_on_top(engine, 1, "Island")
	Play.lands(engine, db, 0, "Island", 3)
	var spell := _put(engine, 0, EngineEnums.ZoneId.HAND, "Research the Deep")
	assert_true(Play.cast(engine, 0, spell).ok, "cast it")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Research the Deep"), 1, "won: back in hand")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Research the Deep"), 0, "not in the graveyard")


func test_whirlpool_rider_redraws_the_hand() -> void:
	var engine := Play.new_game(db)
	for _i in 3:
		_put(engine, 0, EngineEnums.ZoneId.HAND, "Hill Giant")
	Play.lands(engine, db, 0, "Island", 5)
	var rider := _put(engine, 0, EngineEnums.ZoneId.HAND, "Whirlpool Rider")
	assert_true(Play.cast(engine, 0, rider).ok, "cast it")
	Play.resolve(engine)
	assert_eq(Play.hand(engine, 0), 3, "three cards shuffled away, three drawn")
