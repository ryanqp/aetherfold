@tool
extends McpTestSuite

## Replacement statics that change how many tokens and counters there are (CR 614.1a, 616.1), statics that make abilities
## trigger an additional time or not at all (CR 603.2d), and "you may" effects asking people. Real catalog text, played
## through RulesEngine.submit.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Anointed Procession", "Parallel Lives", "Primal Vigor", "Hardened Scales", "Corpsejack Menace", "Teysa Karlov",
	"Torpor Orb", "Hushbringer", "Elesh Norn, Mother of Machines", "Yarok, the Desecrated", "Primordial Sage", "Strike It Rich",
	"Zulaport Cutthroat", "Ojer Taq, Deepest Foundation", "Doubling Season", "Jace Beleren", "Blood Artist", "Lightning Bolt",
	"Raise the Alarm", "Battlegrowth", "Grizzly Bears", "Elvish Visionary", "Forest", "Island", "Mountain", "Plains"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_replacements"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	var obj := Play.put(engine, db, pid, zone, card_name)
	assert_true(obj != null, "%s is in the catalog" % card_name)
	return obj


func _cast_resolved(engine: RulesEngine, pid: int, card_name: String, land: String, n_lands: int, targets: Array = []) -> void:
	Play.lands(engine, db, pid, land, n_lands)
	var card := _put(engine, pid, EngineEnums.ZoneId.HAND, card_name)
	## (their main phase, so a creature or sorcery can be cast)
	engine.state.active_player_id = pid
	engine.priority.give(engine.state, pid)
	var r := Play.cast(engine, pid, card, targets)
	assert_true(r.ok, "%s: %s" % [card_name, r.error])
	Play.resolve(engine)


func _plus_counters(engine: RulesEngine, obj: GameObject) -> int:
	return int((engine.state.objects[obj.object_id] as GameObject).counters.get("+1/+1", 0))


func test_every_line_reads() -> void:
	for n in ["Anointed Procession", "Parallel Lives", "Primal Vigor", "Hardened Scales", "Corpsejack Menace", "Teysa Karlov",
			"Torpor Orb", "Hushbringer", "Elesh Norn, Mother of Machines", "Yarok, the Desecrated", "Primordial Sage"]:
		assert_eq(db.unread_lines(db.definition_for(n)), [], "%s reads completely" % n)


# Tokens ---------------------------------------------------------------------------------------------------------------

func test_anointed_procession_doubles_noncreature_tokens_too() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Anointed Procession")
	_cast_resolved(engine, 0, "Strike It Rich", "Mountain", 1)
	assert_eq(Play.tokens(engine, 0), 2, "two Treasures")


func test_two_doublers_multiply() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Anointed Procession")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Parallel Lives")
	_cast_resolved(engine, 0, "Raise the Alarm", "Plains", 2)
	assert_eq(Play.tokens(engine, 0), 8, "2 x 2 x 2")


func test_ojer_taq_triples_creature_tokens_only() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Ojer Taq, Deepest Foundation")
	_cast_resolved(engine, 0, "Raise the Alarm", "Plains", 2)
	assert_eq(Play.tokens(engine, 0), 6, "two Soldiers x 3")
	_cast_resolved(engine, 0, "Strike It Rich", "Mountain", 1)
	assert_eq(Play.tokens(engine, 0), 7, "a Treasure is not a creature token: just one")


func test_the_doublers_only_help_their_controller_but_primal_vigor_helps_everyone() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Anointed Procession")
	_cast_resolved(engine, 1, "Raise the Alarm", "Plains", 2)
	assert_eq(Play.tokens(engine, 1), 2, "the opponent's tokens are not doubled by your Procession")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Primal Vigor")
	_cast_resolved(engine, 1, "Raise the Alarm", "Plains", 2)
	assert_eq(Play.tokens(engine, 1), 6, "Primal Vigor doubles anyone's")


# Counters -------------------------------------------------------------------------------------------------------------

func test_hardened_scales_adds_one_counter() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hardened Scales")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_cast_resolved(engine, 0, "Battlegrowth", "Forest", 1, [bears.object_id])
	assert_eq(_plus_counters(engine, bears), 2)


func test_hardened_scales_and_corpsejack_menace_give_the_most_counters() -> void:
	## CR 616.1: the creature's controller orders the replacements; (1 + 1) x 2 is applied.
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hardened Scales")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Corpsejack Menace")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_cast_resolved(engine, 0, "Battlegrowth", "Forest", 1, [bears.object_id])
	assert_eq(_plus_counters(engine, bears), 4)


func test_doubling_season_doubles_a_planeswalkers_starting_loyalty() -> void:
	## CR 122.6: a permanent entering with counters is having counters put on it.
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Doubling Season")
	var jace := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Jace Beleren")
	assert_eq(int(jace.counters.get("loyalty", 0)), 6, "3 doubled")


# How often things trigger ----------------------------------------------------------------------------------------------

func test_teysa_karlov_makes_death_triggers_happen_twice() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Teysa Karlov")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Zulaport Cutthroat")
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_cast_resolved(engine, 0, "Lightning Bolt", "Mountain", 1, [bears.object_id])
	assert_eq(Play.life(engine, 1), 38, "drained twice")
	assert_eq(Play.life(engine, 0), 42)


func test_yarok_makes_enters_triggers_happen_twice() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Yarok, the Desecrated")
	var before := Play.hand(engine, 0)
	_cast_resolved(engine, 0, "Elvish Visionary", "Forest", 2)
	assert_eq(Play.hand(engine, 0), before + 2)


func test_torpor_orb_stops_enters_triggers() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Torpor Orb")
	var before := Play.hand(engine, 0)
	_cast_resolved(engine, 0, "Elvish Visionary", "Forest", 2)
	assert_eq(Play.hand(engine, 0), before, "no draw")


func test_hushbringer_stops_death_triggers() -> void:
	var engine := Play.new_game(db)
	_put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hushbringer")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Blood Artist")
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_cast_resolved(engine, 0, "Lightning Bolt", "Mountain", 1, [bears.object_id])
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Grizzly Bears"), 1, "it died")
	assert_eq(Play.life(engine, 1), 40, "but Blood Artist did not trigger")


func test_elesh_norn_doubles_yours_and_stops_the_opponents() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Elesh Norn, Mother of Machines")
	var mine_before := Play.hand(engine, 0)
	_cast_resolved(engine, 0, "Elvish Visionary", "Forest", 2)
	assert_eq(Play.hand(engine, 0), mine_before + 2, "your enters trigger, twice")
	var theirs_before := Play.hand(engine, 1)
	_cast_resolved(engine, 1, "Elvish Visionary", "Forest", 2)
	assert_eq(Play.hand(engine, 1), theirs_before, "theirs doesn't trigger")


# "You may" -------------------------------------------------------------------------------------------------------------

func test_a_person_is_asked_before_a_may_draw() -> void:
	var engine := Play.new_game(db)
	engine.interactive_seats = [0]
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Primordial Sage")
	Play.lands(engine, db, 0, "Forest", 4)
	var before := Play.hand(engine, 0)
	var bears := _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	assert_true(Play.cast(engine, 0, bears).ok)
	var asked: Array = []
	Play.resolve(engine, func(dec: PlayerDecision) -> Variant:
		asked.append(dec.prompt)
		return false)
	assert_eq(asked.size(), 1, "one question: %s" % str(asked))
	assert_eq(Play.hand(engine, 0), before, "declined: no card")
	var bears2 := _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	assert_true(Play.cast(engine, 0, bears2).ok)
	Play.resolve(engine, func(_dec: PlayerDecision) -> Variant: return true)
	assert_eq(Play.hand(engine, 0), before + 1, "accepted: drew one")


func test_the_bot_takes_a_may_without_a_question() -> void:
	var engine := Play.new_game(db)
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Primordial Sage")
	Play.lands(engine, db, 0, "Forest", 2)
	var before := Play.hand(engine, 0)
	var bears := _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	assert_true(Play.cast(engine, 0, bears).ok)
	var asked := 0
	Play.resolve(engine, func(_dec: PlayerDecision) -> Variant:
		asked += 1
		return true)
	assert_eq(asked, 0, "not a person: no question")
	assert_eq(Play.hand(engine, 0), before + 1, "drew one")
