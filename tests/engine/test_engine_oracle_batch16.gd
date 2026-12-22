@tool
extends McpTestSuite

## Sixteenth group of December 2026 wordings, played with real catalog cards: "target land becomes a 3/3 Elemental creature with
## haste until end of turn. It's still a land." (layer 4 subtypes added), group "can't be blocked" / "can't block" /
## "don't untap", doubling power, "target player draws a card, then discards a card", "you may have it fight", "it doesn't untap"
## on its own attack, Auras that make a creature attack each combat or unable to block, and Grand Melee.

const Play := preload("res://tests/engine/catalog_play.gd")

const CARDS := ["Llanowar Loamspeaker", "Keeper of Keys", "Temur Charm", "Rhonas's Last Stand", "Mr. Orfeo, the Boulder",
	"Cephalid Looter", "Affectionate Indrik", "Lead Golem", "Lust for War", "Grand Melee", "Gnarled Scarhide", "Vivify",
	"Grizzly Bears", "Divination", "Creeping Bloodsucker", "Vampire Hounds", "Dream Prowler", "Zuko, Seeking Honor", "Vodalian Arcanist", "Soldevi Machinist", "Dalakos, Crafter of Wonders", "Omen Hawker",
	"Bleachbone Verge", "Helga, Skittish Seer", "Plains", "Island", "Swamp", "Mountain", "Forest"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_oracle_batch16"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(CARDS)


func _engine() -> RulesEngine:
	return Play.new_game(db)


func _put(engine: RulesEngine, pid: int, zone: int, card_name: String) -> GameObject:
	return Play.put(engine, db, pid, zone, card_name)


func _line_read(card_name: String, fragment: String) -> bool:
	var def := db.definition_for(card_name)
	if def == null:
		return false
	for st in db.line_status(def):
		if str(st.line).contains(fragment):
			return bool(st.read)
	return false


func test_lines_are_read() -> void:
	assert_true(_line_read("Llanowar Loamspeaker", "becomes a 3/3 Elemental creature"), "Loamspeaker")
	assert_true(_line_read("Keeper of Keys", "can't be blocked this turn"), "Keeper of Keys")
	assert_true(_line_read("Rhonas's Last Stand", "don't untap"), "Rhonas's Last Stand")
	assert_true(_line_read("Mr. Orfeo, the Boulder", "double target creature's power"), "Mr. Orfeo")
	assert_true(_line_read("Cephalid Looter", "draws a card, then discards a card"), "Cephalid Looter")
	assert_true(_line_read("Affectionate Indrik", "have it fight"), "Affectionate Indrik")
	assert_true(_line_read("Lead Golem", "doesn't untap"), "Lead Golem")
	assert_true(_line_read("Lust for War", "attacks each combat if able"), "Lust for War")
	assert_true(_line_read("Grand Melee", "All creatures attack each combat if able"), "Grand Melee")
	assert_true(_line_read("Gnarled Scarhide", "and can't block"), "Gnarled Scarhide")
	assert_true(_line_read("Vivify", "becomes a 3/3 creature"), "Vivify")


func test_loamspeaker_animates_a_land() -> void:
	var engine := _engine()
	var loam := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Loamspeaker")
	loam.summoned_this_turn = false
	Play.lands(engine, db, 0, "Forest", 1)
	var forest := Play.on_battlefield(engine, 0, "Forest")
	var anim: Ability = null
	for a in (loam.definition as CardDefinition).abilities:
		if (a as Ability).kind == &"ACTIVATED":
			anim = a
	assert_true(anim != null, "the animate ability")
	if anim == null:
		return
	assert_true(Play.activate(engine, 0, loam, anim, [forest.object_id]).ok)
	Play.resolve(engine)
	assert_true(engine.is_creature_now(forest), "a creature now")
	assert_eq(engine.power_of(forest), 3)
	assert_true(engine.has_keyword(forest, "Haste"), "with haste")
	assert_true(engine.layers.has_subtype(engine.state, forest, "Elemental"), "an Elemental")
	assert_true(engine.layers.has_subtype(engine.state, forest, "Forest"), "and still a Forest")


func test_rhonas_freezes_your_lands() -> void:
	var engine := _engine()
	Play.lands(engine, db, 0, "Forest", 2)
	var rls := _put(engine, 0, EngineEnums.ZoneId.HAND, "Rhonas's Last Stand")
	assert_true(Play.cast(engine, 0, rls).ok)
	Play.resolve(engine)
	var forest := Play.on_battlefield(engine, 0, "Forest")
	assert_true(bool(forest.marks.get("frozen", false)), "lands you control won't untap next time")


func test_cephalid_looter_loots_a_target_player() -> void:
	var engine := _engine()
	var lot := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Cephalid Looter")
	lot.summoned_this_turn = false
	_put(engine, 0, EngineEnums.ZoneId.HAND, "Divination")
	var gy: int = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, 0).size()
	assert_true(Play.activate(engine, 0, lot, Play.ability(lot), [TargetingManager.encode_player(0)]).ok)
	Play.resolve(engine)
	assert_eq(engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, 0).size(), gy + 1, "drew, then discarded")


func test_auras_that_change_combat() -> void:
	var engine := _engine()
	var bears := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var other := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var lust := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Lust for War")
	lust.attached_to = bears.object_id
	assert_true(engine._must_attack(bears), "the enchanted creature attacks each combat if able")
	assert_false(engine._must_attack(other), "only the enchanted one")
	var scar := _put(engine, 1, EngineEnums.ZoneId.BATTLEFIELD, "Gnarled Scarhide")
	scar.attached_to = other.object_id
	assert_true(engine.layers.combat_restricted(engine.state, other, false), "enchanted by Scarhide: it can't block")


func test_lead_golem_stays_tapped() -> void:
	var engine := _engine()
	var golem := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Lead Golem")
	golem.summoned_this_turn = false
	engine.state.phase = EngineEnums.Phase.COMBAT
	engine.state.step = EngineEnums.Step.DECLARE_ATTACKERS
	engine.state.awaiting = {"player_id": 0}
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_ATTACKERS
	a.player_id = 0
	a.extra = {attackers = [golem.object_id]}
	assert_true(engine.submit(a).ok)
	Play.resolve(engine)
	assert_true(bool(golem.marks.get("frozen", false)), "it won't untap during its controller's next untap step")


func test_more_lines_are_read() -> void:
	assert_true(_line_read("Creeping Bloodsucker", "damage dealt this way"), "Creeping Bloodsucker")
	assert_true(_line_read("Vampire Hounds", "Discard a creature card"), "Vampire Hounds")
	assert_true(_line_read("Dream Prowler", "attacking alone"), "Dream Prowler")
	assert_true(_line_read("Zuko, Seeking Honor", "counter on him"), "Zuko")


func test_vampire_hounds_discard_only_a_creature() -> void:
	var engine := _engine()
	var hounds := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Vampire Hounds")
	_put(engine, 0, EngineEnums.ZoneId.HAND, "Divination")
	assert_false(engine.costs.can_pay(hounds, Play.ability(hounds)), "no creature card in hand: can't pay")
	var bears := _put(engine, 0, EngineEnums.ZoneId.HAND, "Grizzly Bears")
	assert_true(engine.costs.can_pay(hounds, Play.ability(hounds)), "a creature card to discard")
	assert_true(Play.activate(engine, 0, hounds, Play.ability(hounds), [], {"cost_picks": {"0": [bears.object_id]}}).ok)
	Play.resolve(engine)
	assert_eq(engine.power_of(hounds), 4, "+2/+2")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.HAND, 0, "Divination"), 1, "the sorcery stayed in hand")


func test_bloodsucker_drains() -> void:
	var engine := _engine()
	_put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Creeping Bloodsucker")
	var mine := Play.life(engine, 0)
	var theirs := Play.life(engine, 1)
	engine.state.step = EngineEnums.Step.DRAW
	engine.state.step = EngineEnums.Step.UNTAP
	engine.turn._finish_step_and_enter_next()
	Play.resolve(engine)
	assert_eq(Play.life(engine, 1), theirs - 1, "1 damage to the opponent at your upkeep")
	assert_eq(Play.life(engine, 0), mine + 1, "and you gained what was dealt")

func test_mana_restrictions_are_read() -> void:
	assert_true(_line_read("Vodalian Arcanist", "Spend this mana only"), "Vodalian Arcanist")
	assert_true(_line_read("Soldevi Machinist", "Spend this mana only"), "Soldevi Machinist")
	assert_true(_line_read("Dalakos, Crafter of Wonders", "Spend this mana only"), "Dalakos")
	assert_true(_line_read("Omen Hawker", "Spend this mana only"), "Omen Hawker")
	assert_true(_line_read("Bleachbone Verge", "Activate only if you control a Plains or a Swamp"), "Bleachbone Verge")


func test_verge_needs_a_plains_or_a_swamp() -> void:
	var engine := _engine()
	var verge := _put(engine, 0, EngineEnums.ZoneId.BATTLEFIELD, "Bleachbone Verge")
	var conditional: Ability = null
	for a in (verge.definition as CardDefinition).abilities:
		for r in (a as Ability).restrictions:
			if r is Dictionary and (r as Dictionary).has("cond"):
				conditional = a
	assert_true(conditional != null, "the conditional mana ability")
	if conditional == null:
		return
	assert_false(engine._mana_restriction_ok(verge, conditional), "no Plains or Swamp: {W} can't be made")
	Play.lands(engine, db, 0, "Swamp", 1)
	assert_true(engine._mana_restriction_ok(verge, conditional), "with a Swamp it can")