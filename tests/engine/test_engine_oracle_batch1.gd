@tool
extends McpTestSuite

## Wordings read from Oracle text in the December 2026 coverage pass, each played with the real catalog card:
## station bands in Scryfall's new "10+ | Flying" shape, blocking rules printed on the attacker (power less than its power,
## Lure, "except by three or more", "by Walls"), Arrest-style auras, "attacks while saddled", "cast or copy" (magecraft),
## enters-tapped lands that look at life totals or the opponents' lands, a discount for targeting a tapped creature, a mana
## ability that keeps its land tapped, "cast ~ only during ...", and kicker / raid "enters with" counters.

const Play := preload("res://tests/engine/catalog_play.gd")
const AiBlocks := preload("res://engine/session/ai_blocks.gd")

const CARDS := ["Rescue Skiff", "Lawmage's Binding", "Prodigal Sorcerer", "Brightfield Mustang", "Wandering Wolf", "Elvish Bard",
	"Troll of Khazad-dûm", "Bog Rats", "Wall of Wood", "Aether Figment", "Skitter of Lizards", "War-Name Aspirant",
	"Abandoned Campground", "Turbulent Fen", "Fate of the Sun-Cryst", "Mogg Hollows", "Defiant Stand", "Archmage Emeritus",
	"Lightning Bolt", "Grizzly Bears", "Hill Giant", "Llanowar Elves", "Mountain", "Forest", "Island", "Swamp", "Plains"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch1"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


## A combat where player 0 attacks player 1 with `attackers`, at declare blockers.
func _combat(engine: RulesEngine, attackers: Array) -> void:
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_BLOCKERS
	var cs := CombatState.new()
	cs.defending_player_id = 1
	for a in attackers:
		(a as GameObject).tapped = true
		cs.attacker_ids.append((a as GameObject).object_id)
	engine.state.combat = cs
	engine.priority.give(engine.state, 1)


func _block(engine: RulesEngine, blocks: Dictionary) -> SubmitResult:
	var act := GameAction.new()
	act.kind = GameAction.Kind.DECLARE_BLOCKERS
	act.player_id = 1
	act.extra = {blockers = blocks}
	return engine.submit(act)


## Moves a card from hand to the stack and onto the battlefield (as a resolving permanent spell does, kicked `kicks` times) and
## runs what triggers. Kicker is carried from the stack to the battlefield (CR 702.33).
func _arrive(engine: RulesEngine, obj: GameObject, kicks: int = 0) -> GameObject:
	var on_stack: GameObject = engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.STACK)
	on_stack.kicked = kicks
	var moved: GameObject = engine.state.zones.move(on_stack.object_id, EngineEnums.ZoneId.BATTLEFIELD)
	Play.resolve(engine)
	return moved


func test_every_card_here_is_read_completely() -> void:
	for n in ["Rescue Skiff", "Lawmage's Binding", "Brightfield Mustang", "Wandering Wolf", "Elvish Bard", "Troll of Khazad-dûm",
			"Bog Rats", "Aether Figment", "Skitter of Lizards", "War-Name Aspirant", "Abandoned Campground", "Turbulent Fen",
			"Fate of the Sun-Cryst", "Mogg Hollows", "Defiant Stand", "Archmage Emeritus"]:
		var def := db.definition_for(n)
		assert_true(def != null, "%s is in the catalog" % n)
		if def == null:
			continue
		for st in db.line_status(def):
			assert_true(bool(st.read), "%s: %s" % [n, str(st.line)])


func test_station_band_in_the_new_scryfall_shape() -> void:
	## "10+ | Flying": with 10 charge counters the Spacecraft has flying; below that it doesn't.
	var engine := _engine()
	var skiff := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Rescue Skiff")
	assert_false(engine.has_keyword(skiff, "Flying"), "no counters: no flying")
	skiff.counters["charge"] = 10
	assert_true(engine.has_keyword(skiff, "Flying"), "10 charge counters: flying")


func test_arrest_style_aura_stops_attacks_blocks_and_activations() -> void:
	var engine := _engine()
	var sorcerer := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Prodigal Sorcerer")
	var binding := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Lawmage's Binding")
	binding.attached_to = sorcerer.object_id
	assert_true(engine.activation_locked(sorcerer, false), "its {T} ability can't be activated")
	for act in engine.legal_actions(0):
		assert_false((act as GameAction).object_id == sorcerer.object_id and (act as GameAction).kind == GameAction.Kind.ACTIVATE_ABILITY,
			"no activation offered")
	assert_false(engine.legal_attacker_ids(0).has(sorcerer.object_id), "it can't attack")
	binding.attached_to = 0
	assert_false(engine.activation_locked(sorcerer, false), "without the aura it works again")


func test_attacks_while_saddled_untaps_and_grows() -> void:
	var session := GameSession.new()
	session.match_start = GameSession.MatchStart.MAIN_GAME
	session.engine = _engine()
	session.db = db
	session.you_seat = 0
	var engine := session.engine
	var horse := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Brightfield Mustang")
	horse.marks["saddled_turn"] = engine.state.turn_number
	assert_true(session.attack_with([horse.object_id]).ok)
	var now := Play.on_battlefield(engine, 0, "Brightfield Mustang")
	assert_eq(int(now.counters.get("+1/+1", 0)), 1, "a +1/+1 counter")
	assert_false(now.tapped, "untapped")


func test_attacks_without_saddle_does_nothing_extra() -> void:
	var session := GameSession.new()
	session.match_start = GameSession.MatchStart.MAIN_GAME
	session.engine = _engine()
	session.db = db
	session.you_seat = 0
	var engine := session.engine
	var horse := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Brightfield Mustang")
	assert_true(session.attack_with([horse.object_id]).ok)
	var now := Play.on_battlefield(engine, 0, "Brightfield Mustang")
	assert_eq(int(now.counters.get("+1/+1", 0)), 0, "not saddled: no counter")
	assert_true(now.tapped, "and it stays tapped from attacking")


func test_creatures_with_less_power_cant_block_wandering_wolf() -> void:
	var engine := _engine()
	var wolf := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Wandering Wolf")
	var elves := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_combat(engine, [wolf])
	assert_false(engine.can_block_attacker(elves.object_id, wolf.object_id), "power 1 < 2")
	assert_true(engine.can_block_attacker(bears.object_id, wolf.object_id), "power 2 is not less")


func test_lure_every_able_creature_must_block_it() -> void:
	var engine := _engine()
	var bard := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Elvish Bard")
	var elves := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_combat(engine, [bard])
	assert_false(_block(engine, {bard.object_id: [bears.object_id]}).ok, "the Elves are able to block it, so they must")
	var bot := AiBlocks.choose(engine, 1)
	assert_eq((bot.get(bard.object_id, []) as Array).size(), 2, "the bot blocks it with both: %s" % str(bot))
	assert_true(_block(engine, bot).ok, "and that declaration is legal")


func test_troll_needs_three_blockers() -> void:
	var engine := _engine()
	var troll := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Troll of Khazad-dûm")
	assert_true(troll != null, "Troll is in the catalog")
	if troll == null:
		return
	var b1 := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var b2 := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var b3 := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_combat(engine, [troll])
	assert_eq(engine.min_blockers(troll), 3)
	assert_false(_block(engine, {troll.object_id: [b1.object_id, b2.object_id]}).ok, "two are not enough")
	assert_true(_block(engine, {troll.object_id: [b1.object_id, b2.object_id, b3.object_id]}).ok, "three are")


func test_cant_be_blocked_by_walls() -> void:
	var engine := _engine()
	var rats := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Bog Rats")
	var wall := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Wall of Wood")
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	_combat(engine, [rats])
	assert_false(engine.can_block_attacker(wall.object_id, rats.object_id), "a Wall can't")
	assert_true(engine.can_block_attacker(bears.object_id, rats.object_id), "a Bear can")


func test_kicked_creature_enters_with_counters() -> void:
	var engine := _engine()
	var a := _arrive(engine, _put(engine, 0, EngineEnums.ZoneId.HAND, "Aether Figment"), 1)
	assert_eq(int(a.counters.get("+1/+1", 0)), 2, "kicked: two counters")
	var plain := _arrive(engine, _put(engine, 0, EngineEnums.ZoneId.HAND, "Aether Figment"))
	assert_eq(int(plain.counters.get("+1/+1", 0)), 0, "not kicked: none")


func test_multikicker_counts_each_kick() -> void:
	var engine := _engine()
	var l := _arrive(engine, _put(engine, 0, EngineEnums.ZoneId.HAND, "Skitter of Lizards"), 3)
	assert_eq(int(l.counters.get("+1/+1", 0)), 3, "kicked three times: three counters")


func test_raid_enters_with_a_counter_only_after_attacking() -> void:
	var engine := _engine()
	var calm := _arrive(engine, _put(engine, 0, EngineEnums.ZoneId.HAND, "War-Name Aspirant"))
	assert_eq(int(calm.counters.get("+1/+1", 0)), 0, "no attack this turn")
	engine.state.players[0].attacked_this_turn = true
	var raid := _arrive(engine, _put(engine, 0, EngineEnums.ZoneId.HAND, "War-Name Aspirant"))
	assert_eq(int(raid.counters.get("+1/+1", 0)), 1, "attacked this turn: a counter")


func test_bond_land_enters_tapped_unless_a_player_is_low() -> void:
	var engine := _engine()
	var t: GameObject = engine.state.zones.move(_put(engine, 0, EngineEnums.ZoneId.HAND, "Abandoned Campground").object_id, EngineEnums.ZoneId.BATTLEFIELD)
	assert_true(t.tapped, "everyone above 13 life: tapped")
	engine.state.players[1].life = 13
	var u: GameObject = engine.state.zones.move(_put(engine, 0, EngineEnums.ZoneId.HAND, "Abandoned Campground").object_id, EngineEnums.ZoneId.BATTLEFIELD)
	assert_false(u.tapped, "a player at 13: untapped")


func test_land_enters_untapped_when_opponents_have_eight_lands() -> void:
	var engine := _engine()
	var t: GameObject = engine.state.zones.move(_put(engine, 0, EngineEnums.ZoneId.HAND, "Turbulent Fen").object_id, EngineEnums.ZoneId.BATTLEFIELD)
	assert_true(t.tapped, "the opponent has no lands: tapped")
	Play.lands(engine, db, 1, "Island", 8)
	var u: GameObject = engine.state.zones.move(_put(engine, 0, EngineEnums.ZoneId.HAND, "Turbulent Fen").object_id, EngineEnums.ZoneId.BATTLEFIELD)
	assert_false(u.tapped, "eight opposing lands: untapped")


func test_discount_for_targeting_a_tapped_creature() -> void:
	## Fate of the Sun-Cryst costs {4}{W}, {2} less aimed at a tapped creature: three Plains are enough then.
	var engine := _engine()
	Play.lands(engine, db, 0, "Plains", 3)
	var giant := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	giant.tapped = true
	var fate := _put(engine, 0, EngineEnums.ZoneId.HAND, "Fate of the Sun-Cryst")
	assert_eq(engine.effective_cost(0, fate).generic, 2, "the discount is counted before targets are chosen")
	var r := Play.cast(engine, 0, fate, [giant.object_id])
	assert_true(r.ok, r.error)
	assert_eq((engine.state.stack as MagicStack).size(), 1, "on the stack (mode %d, owed %s, targets %s, lands untapped %d)" % [engine.state.mode,
		engine._payment.to_text() if engine._payment != null else "-", str(engine._cast_targets), 3 - _tapped_lands(engine)])
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Hill Giant"), 1, "destroyed")


func _tapped_lands(engine: RulesEngine) -> int:
	var n := 0
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects[oid]
		if o.controller_id == 0 and o.tapped and (o.definition as CardDefinition).is_land():
			n += 1
	return n


func test_mana_land_that_stays_tapped_next_untap() -> void:
	var engine := _engine()
	var hollows := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Mogg Hollows")
	var colored: Ability = null
	for a in (hollows.definition as CardDefinition).abilities:
		if (a as Ability).is_mana() and (a as Ability).text.contains("doesn't untap"):
			colored = a
	assert_true(colored != null, "the {R} or {G} ability is a mana ability (CR 605.1a)")
	if colored == null:
		return
	var act := GameAction.new()
	act.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	act.player_id = 0
	act.object_id = hollows.object_id
	act.ability_id = colored.ability_id
	act.extra = {color = "R"}
	var r := engine.submit(act)
	assert_true(r.ok, r.error)
	Play.resolve(engine)
	assert_true(hollows.tapped, "tapped for mana")
	assert_true(bool(hollows.marks.get("frozen", false)), "and it won't untap during the next untap step")


func test_cast_only_when_attacked_during_declare_attackers() -> void:
	var engine := _engine()
	var stand := _put(engine, 0, EngineEnums.ZoneId.HAND, "Defiant Stand")
	assert_true(engine._cast_forbidden(stand), "not in a main phase")
	engine.state.active_player_id = 1
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_ATTACKERS
	var cs := CombatState.new()
	cs.defending_player_id = 0
	engine.state.combat = cs
	assert_true(engine._cast_forbidden(stand), "declare attackers, but nobody attacks you")
	var bears := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	cs.attacker_ids.append(bears.object_id)
	assert_false(engine._cast_forbidden(stand), "attacked this step: it can be cast")


func test_magecraft_triggers_on_cast_and_on_copy() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Archmage Emeritus")
	Play.lands(engine, db, 0, "Mountain", 1)
	var bolt := _put(engine, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	var before := Play.hand(engine, 0)
	var life_before := Play.life(engine, 1)
	var r := Play.cast(engine, 0, bolt, [TargetingManager.encode_player(1)])
	assert_true(r.ok, r.error)
	var spell: StackEntry = null
	for e in (engine.state.stack as MagicStack).entries:
		if (e as StackEntry).kind == StackEntry.Kind.SPELL:
			spell = e
	assert_true(spell != null, "the Bolt is on the stack")
	if spell != null:
		PreconEffects.copy_spell(engine, spell, 0)
	Play.resolve(engine)
	## The Bolt left the hand (-1); casting it drew one (+1) and copying it drew another (+1).
	assert_eq(Play.hand(engine, 0), before + 1, "two magecraft draws")
	assert_eq(Play.life(engine, 1), life_before - 6, "the Bolt and its copy each dealt 3")
