@tool
extends McpTestSuite

## Third group of December 2026 wordings, played with real catalog cards: "for each Aura attached to it", a mana ability that
## adds mana equal to its power, "whenever ~ blocks a creature with flying", "deals N damage to that creature" in a block
## trigger, "for each creature blocking it", "becomes the creature type of your choice" + "as long as it's a Wall", and
## "sacrifice it at end of combat" (also decayed, which set a mark nothing acted on before).

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Kor Spiritdancer", "Cradle Clearcutter", "High-Rise Sawjack", "Inferno Elemental", "Craw Giant", "Mistform Wall",
	"Mardu Blazebringer", "Rot-Curse Rakshasa", "Pacifism", "Captain's Tutelage", "Serra Angel", "Grizzly Bears", "Hill Giant",
	"Forest", "Plains", "Island"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch3"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


## Player 0 attacks with `attackers` through the session (the bot has no blockers) and combat plays out.
func _fight(engine: RulesEngine, attackers: Array, _blocks: Dictionary) -> SubmitResult:
	var session := GameSession.new()
	session.match_start = GameSession.MatchStart.MAIN_GAME
	session.engine = engine
	session.db = db
	session.you_seat = 0
	var ids: Array = []
	for o in attackers:
		ids.append((o as GameObject).object_id)
	return session.attack_with(ids)

func test_every_card_here_is_read_completely() -> void:
	for n in ["Kor Spiritdancer", "Cradle Clearcutter", "High-Rise Sawjack", "Inferno Elemental", "Craw Giant", "Mistform Wall",
			"Mardu Blazebringer"]:
		var def := db.definition_for(n)
		assert_true(def != null, "%s is in the catalog" % n)
		if def == null:
			continue
		for st in db.line_status(def):
			assert_true(bool(st.read), "%s: %s" % [n, str(st.line)])


func test_grows_for_each_aura_attached() -> void:
	var engine := _engine()
	var kor := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Kor Spiritdancer")
	var base := engine.power_of(kor)
	var aura := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Captain's Tutelage")
	aura.attached_to = kor.object_id
	## Captain's Tutelage gives +2/+0 and Kor Spiritdancer +2/+2 per Aura.
	assert_eq(engine.power_of(kor), base + 4, "+2 from the Aura, +2 for the Aura attached")


func test_mana_equal_to_its_power() -> void:
	var engine := _engine()
	var cutter := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Cradle Clearcutter")
	var ab: Ability = null
	for a in (cutter.definition as CardDefinition).abilities:
		if (a as Ability).is_mana():
			ab = a
	assert_true(ab != null, "a mana ability")
	if ab == null:
		return
	var act := GameAction.new()
	act.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	act.player_id = 0
	act.object_id = cutter.object_id
	act.ability_id = ab.ability_id
	assert_true(engine.submit(act).ok)
	var pool: ManaPool = engine.mana.pool(0)
	assert_eq(pool.g, engine.power_of(cutter), "as much {G} as its power")


func test_blocking_a_flyer_triggers() -> void:
	var engine := _engine()
	var angel := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Serra Angel")
	var saw := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "High-Rise Sawjack")
	var base := engine.power_of(saw)
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_BLOCKERS
	var cs := CombatState.new()
	cs.defending_player_id = 1
	cs.attacker_ids.append(angel.object_id)
	angel.tapped = true
	engine.state.combat = cs
	engine.priority.give(engine.state, 1)
	var b := GameAction.new()
	b.kind = GameAction.Kind.DECLARE_BLOCKERS
	b.player_id = 1
	b.extra = {blockers = {angel.object_id: [saw.object_id]}}
	assert_true(engine.submit(b).ok)
	Play.resolve(engine)
	assert_true(engine.power_of(saw) > base, "it got bigger for blocking a flyer")


func test_block_trigger_damages_the_other_creature() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var inferno := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Inferno Elemental")
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_BLOCKERS
	var cs := CombatState.new()
	cs.defending_player_id = 1
	cs.attacker_ids.append(bears.object_id)
	bears.tapped = true
	engine.state.combat = cs
	engine.priority.give(engine.state, 1)
	var b := GameAction.new()
	b.kind = GameAction.Kind.DECLARE_BLOCKERS
	b.player_id = 1
	b.extra = {blockers = {bears.object_id: [inferno.object_id]}}
	assert_true(engine.submit(b).ok)
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Grizzly Bears"), 1, "the Bears took the damage and died")
	assert_true(Play.on_battlefield(engine, 1, "Inferno Elemental") != null, "not the Elemental itself")


func test_grows_for_each_creature_blocking_it() -> void:
	var engine := _engine()
	var giant := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Craw Giant")
	var b1 := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var b2 := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var base := engine.power_of(giant)
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_BLOCKERS
	var cs := CombatState.new()
	cs.defending_player_id = 1
	cs.attacker_ids.append(giant.object_id)
	giant.tapped = true
	engine.state.combat = cs
	engine.priority.give(engine.state, 1)
	var b := GameAction.new()
	b.kind = GameAction.Kind.DECLARE_BLOCKERS
	b.player_id = 1
	b.extra = {blockers = {giant.object_id: [b1.object_id, b2.object_id]}}
	assert_true(engine.submit(b).ok)
	Play.resolve(engine)
	assert_true(engine.power_of(giant) > base, "rampage-style growth for two blockers (%d -> %d)" % [base, engine.power_of(giant)])


func test_mistform_wall_loses_defender_when_it_stops_being_a_wall() -> void:
	var engine := _engine()
	engine.interactive_seats = [0]
	var wall := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Mistform Wall")
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	assert_true(engine.has_keyword(wall, "Defender"), "a Wall: defender")
	var ab: Ability = null
	for a in (wall.definition as CardDefinition).abilities:
		if (a as Ability).kind == &"ACTIVATED":
			ab = a
	Play.lands(engine, db, 0, "Island", 1)
	assert_true(Play.activate(engine, 0, wall, ab).ok)
	Play.resolve(engine, func(dec: PlayerDecision) -> Variant: return "Bear")
	assert_true(engine.layers.has_subtype(engine.state, wall, "Bear"), "it's a Bear until end of turn")
	assert_false(engine.layers.has_subtype(engine.state, wall, "Wall"), "and no longer a Wall")
	assert_false(engine.has_keyword(wall, "Defender"), "so no defender")

func test_sacrifice_at_end_of_combat_after_attacking() -> void:
	var engine := _engine()
	var ogre := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Mardu Blazebringer")
	var r := _fight(engine, [ogre], {})
	assert_true(r.ok, r.error)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Mardu Blazebringer"), 1, "sacrificed at end of combat")


func test_decayed_is_sacrificed_at_end_of_combat() -> void:
	var engine := _engine()
	var rak := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Rot-Curse Rakshasa")
	assert_true(rak != null, "Rot-Curse Rakshasa has decayed")
	if rak == null:
		return
	var r := _fight(engine, [rak], {})
	assert_true(r.ok, r.error)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Rot-Curse Rakshasa"), 1, "decayed: sacrificed at end of combat")
