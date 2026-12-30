@tool
extends McpTestSuite
## The rules of BrimWords and BrimEffects, played on the cards that have them.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")

const CARDS := ["Slaughter the Strong", "Cataclysm", "Cataclysmic Gearhulk", "Tragic Arrogance", "Mythos of Snapdax", "Celestial Judgment", "Single Combat", "Covetous Elegy",
	"Stick Together", "Consuming Tide", "Do or Die", "Fight or Flight", "Denry Klin, Editor in Chief", "Mind Bomb", "Sirocco", "Agonizing Remorse", "Polymorphous Rush",
	"Canopy Gargantuan", "Aura Barbs", "Fighting Chance", "Loxodon Smiter", "Dodecapod", "Guile", "Ashiok, Wicked Manipulator", "Historian's Boon", "Kamahl's Sledge",
	"Witch's Oven", "Faith's Shield", "Incubation Druid", "Mist of Stagnation", "Hunting Wilds", "Silver Surfer, Galactus's Herald", "Curse Artifact", "Brain Pry", "Mimic Vat",
	"Fold into Aether", "Fractured Loyalty", "Devastating Mastery", "Eternal Flame", "Cinder Cloud", "Lifestream's Blessing", "Spectral Deluge", "Wojek Apothecary",
	"Silumgar Scavenger", "Mana Echoes", "Heroic Defiance", "Glaring Spotlight", "Arboria", "Rock Hydra", "Demon of Fate's Design", "Tegwyll's Scouring", "Season of the Witch",
	"Reality Twist", "Nether Shadow", "Katara, the Fearless", "Cut Propulsion", "Mangara's Equity", "Perplexing Chimera", "Fade from History", "Gor Muldrak, Amphinologist",
	"Divine Visitation", "Draconic Visitor", "Holo-Engineer", "Flesh Duplicate", "Dismantle", "Blazing Effigy", "Wishmonger", "Lozhan, Dragons' Legacy", "Bladegriff Prototype",
	"Extract Brain", "Jurin, Leading the Charge", "Tolsimir, Midnight's Light"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Mountain", "Island", "Forest", "Plains", "Swamp", "Shock", "Lightning Bolt", "Ornithopter", "Serra Angel", "Wind Drake",
	"Bonesplitter", "Raise the Alarm", "Sol Ring", "Pacifism", "Divination", "Giant Growth", "Darksteel Myr", "Goblin Piker", "Shivan Dragon", "Fugitive Wizard",
	"Mind Rot", "Counterspell", "Savannah Lions", "Holy Strength", "Murder", "History of Benalia", "Healing Salve", "Wolfir Avenger", "Slippery Bogle", "Air Elemental", "Glorious Anthem", "Hada Freeblade"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const LIBRARY := EngineEnums.ZoneId.LIBRARY
const FACE := TargetingManager.PLAYER_ID_BASE + 1
const ME := TargetingManager.PLAYER_ID_BASE

var db


func suite_name() -> String:
	return "engine_brim_lines"


func setup() -> void:
	db = Play.load_db(PackedStringArray(CARDS + BODIES))


func test_all_lines_read() -> void:
	for n in CARDS:
		assert_eq(db.unread_lines(db.definition_for(n)), [], n)
	for n in BODIES:
		assert_true(db.definition_for(n) != null, n)


func _game(library_card: String = "Island") -> RulesEngine:
	var e := Play.new_game(db, library_card)
	e.cards = db
	for land in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
		Play.lands(e, db, 0, land, 4)
		Play.lands(e, db, 1, land, 4)
	return e


func _quiet(e: RulesEngine) -> void:
	e.process_zone_events()
	(e.state.stack as MagicStack).entries.clear()


func _next_turn(e: RulesEngine, step: int, answer: Callable = Callable()) -> void:
	if e.state.step == EngineEnums.Step.UPKEEP:
		Play.to_step(e, EngineEnums.Step.DRAW, answer)
	Play.to_step(e, EngineEnums.Step.UPKEEP, answer)
	if step != EngineEnums.Step.UPKEEP:
		Play.to_step(e, step, answer)


func _cast(e: RulesEngine, card: String, targets: Array = [], extra: Dictionary = {}, answer: Callable = Callable()) -> void:
	var r := Play.cast(e, 0, Play.put(e, db, 0, HAND, card), targets, extra)
	assert_true(r.ok, "%s: %s" % [card, r.error])
	Play.resolve(e, answer)
	e.sba.check(e)


func _plus(o: GameObject) -> int:
	return int(o.counters.get("+1/+1", 0))


func _pt(e: RulesEngine, o: GameObject) -> Array:
	return [e.power_of(o), e.toughness_of(o)]


## How many of these cards are on the battlefield for that player.
func _have(e: RulesEngine, pid: int, names: Array) -> Array:
	return names.map(func(n: String) -> int: return Play.count_in(e, BF, pid, n))


## Answers a choice with the first option that has one of these words in it (a color is its letter).
func _say(words: Array) -> Callable:
	return func(d: PlayerDecision) -> Variant:
		for w in words:
			for c in d.candidates:
				var told := str((d.info.get(str(c), {}) as Dictionary).get("label", c))
				if told.contains(str(w)):
					return (c as Dictionary).get("value", c) if c is Dictionary else c
		return null


# --- Keep some, the rest goes ------------------------------------------------------------------------------------------

func test_slaughter_the_strong() -> void:
	var e := _game()
	for n in ["Serra Angel", "Grizzly Bears"]:
		Play.put(e, db, 0, BF, n)
	for n in ["Shivan Dragon", "Hill Giant"]:
		Play.put(e, db, 1, BF, n)
	_cast(e, "Slaughter the Strong")
	assert_eq(_have(e, 0, ["Serra Angel", "Grizzly Bears"]), [1, 0])
	assert_eq(_have(e, 1, ["Shivan Dragon", "Hill Giant"]), [0, 1])


func test_cataclysm() -> void:
	var e := _game()
	for n in ["Sol Ring", "Ornithopter", "Grizzly Bears", "Divine Visitation"]:
		Play.put(e, db, 1, BF, n)
	_cast(e, "Cataclysm")
	assert_eq(_have(e, 1, ["Sol Ring", "Ornithopter", "Grizzly Bears", "Divine Visitation"]), [1, 0, 1, 1])
	for pid in 2:
		var lands := 0
		for n in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
			lands += Play.count_in(e, BF, pid, n)
		assert_eq(lands, 1, "one land each")


func test_gearhulk_and_mythos() -> void:
	var e := _game()
	for n in ["Grizzly Bears", "Hill Giant", "Sol Ring"]:
		Play.put(e, db, 1, BF, n)
	Play.put(e, db, 0, BF, "Cataclysmic Gearhulk")
	Play.resolve(e)
	assert_eq(_have(e, 1, ["Grizzly Bears", "Hill Giant", "Sol Ring"]), [0, 1, 1])
	assert_eq(Play.count_in(e, BF, 0, "Cataclysmic Gearhulk"), 1)
	assert_eq(Play.count_in(e, BF, 1, "Forest"), 4, "lands are left alone")


func test_tragic_arrogance() -> void:
	## You choose for the rival: the Myr is both the artifact and the creature.
	var e := _game()
	for n in ["Darksteel Myr", "Shivan Dragon"]:
		Play.put(e, db, 1, BF, n)
	for n in ["Grizzly Bears", "Hill Giant"]:
		Play.put(e, db, 0, BF, n)
	_cast(e, "Tragic Arrogance")
	assert_eq(_have(e, 1, ["Darksteel Myr", "Shivan Dragon"]), [1, 0])
	assert_eq(_have(e, 0, ["Grizzly Bears", "Hill Giant"]), [0, 1])


func test_celestial_judgment() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	Play.put(e, db, 1, BF, "Wind Drake")
	Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Celestial Judgment")
	assert_eq(_have(e, 1, ["Wind Drake", "Hill Giant"]) + _have(e, 0, ["Grizzly Bears"]), [0, 1, 1])


func test_single_combat() -> void:
	var e := _game()
	for n in ["Grizzly Bears", "Hill Giant"]:
		Play.put(e, db, 1, BF, n)
	_cast(e, "Single Combat")
	assert_eq(_have(e, 1, ["Grizzly Bears", "Hill Giant"]), [0, 1])
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Goblin Piker")).ok, "no creature spells")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Divination")).ok)


func test_covetous_elegy_and_party() -> void:
	var e := _game()
	for n in ["Grizzly Bears", "Hill Giant", "Shivan Dragon"]:
		Play.put(e, db, 1, BF, n)
	_cast(e, "Covetous Elegy")
	assert_eq(_have(e, 1, ["Grizzly Bears", "Hill Giant", "Shivan Dragon"]), [0, 1, 1])
	assert_eq(Play.tokens(e, 0), 2, "a Treasure for each of them")
	e = _game()
	for n in ["Fugitive Wizard", "Grizzly Bears", "Hill Giant"]:
		Play.put(e, db, 1, BF, n)
	_cast(e, "Stick Together")
	assert_eq(_have(e, 1, ["Fugitive Wizard", "Grizzly Bears", "Hill Giant"]), [1, 0, 0])


func test_consuming_tide() -> void:
	var e := _game()
	for n in ["Grizzly Bears", "Hill Giant", "Sol Ring"]:
		Play.put(e, db, 1, BF, n)
	Play.put(e, db, 0, BF, "Serra Angel")
	var held := Play.hand(e, 0)
	_cast(e, "Consuming Tide")
	assert_eq(_have(e, 1, ["Grizzly Bears", "Hill Giant", "Sol Ring", "Forest"]), [0, 1, 0, 4])
	assert_eq(Play.count_in(e, HAND, 1, "Grizzly Bears"), 1)
	assert_eq(Play.count_in(e, BF, 0, "Serra Angel"), 1)
	assert_eq(Play.hand(e, 0) - held, 1 if Play.hand(e, 1) > held else 0)


# --- Piles ----------------------------------------------------------------------------------------------------------------

func test_do_or_die() -> void:
	var e := _game()
	for n in ["Grizzly Bears", "Hill Giant", "Shivan Dragon"]:
		Play.put(e, db, 1, BF, n)
	_cast(e, "Do or Die", [FACE])
	var left := 0
	for n in _have(e, 1, ["Grizzly Bears", "Hill Giant", "Shivan Dragon"]):
		left += int(n)
	assert_true(left in [1, 2], "one of the two piles is gone (%d left)" % left)


func test_fight_or_flight() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Fight or Flight")
	for n in ["Grizzly Bears", "Hill Giant", "Goblin Piker"]:
		Play.put(e, db, 1, BF, n)
	_next_turn(e, EngineEnums.Step.BEGIN_COMBAT)
	assert_eq(e.state.active_player_id, 1)
	Play.resolve(e)
	var can: int = e.legal_attacker_ids(1).size()
	assert_true(can in [1, 2], "only one pile can attack (%d)" % can)


# --- Hands ------------------------------------------------------------------------------------------------------------------

func test_mind_bomb() -> void:
	var e := _game()
	var was := [Play.life(e, 0), Play.life(e, 1)]
	var held := [Play.hand(e, 0), Play.hand(e, 1)]
	_cast(e, "Mind Bomb")
	for pid in 2:
		var gone: int = int(held[pid]) - Play.hand(e, pid)
		assert_eq(int(was[pid]) - Play.life(e, pid), 3 - gone, "seat %d discarded %d" % [pid, gone])


func test_sirocco_and_remorse() -> void:
	var e := _game()
	Play.put(e, db, 1, HAND, "Counterspell")
	var life := Play.life(e, 1)
	_cast(e, "Sirocco", [FACE])
	assert_eq(Play.count_in(e, GRAVEYARD, 1, "Counterspell") + (life - Play.life(e, 1)) / 4, 1, "discarded or paid for")
	e = _game()
	Play.put(e, db, 1, HAND, "Hill Giant")
	_cast(e, "Agonizing Remorse", [FACE])
	assert_eq(Play.count_in(e, EXILE, 1, "Hill Giant"), 1)
	assert_eq(Play.life(e, 0), 39)


func test_brain_pry() -> void:
	var e := _game()
	Play.put(e, db, 1, HAND, "Hill Giant")
	var held := Play.hand(e, 0)
	e.interactive_seats = [0]
	_cast(e, "Brain Pry", [FACE], {}, func(d: PlayerDecision) -> Variant: return "Hill Giant" if d.any_name else null)
	assert_eq(Play.count_in(e, GRAVEYARD, 1, "Hill Giant"), 1)
	assert_eq(Play.hand(e, 0), held)
	_cast(e, "Brain Pry", [FACE], {}, func(d: PlayerDecision) -> Variant: return "Shivan Dragon" if d.any_name else null)
	assert_eq(Play.hand(e, 0), held + 1, "nothing to discard: a card")


func test_extract_brain() -> void:
	var e := _game()
	for id in (e.state.zones.get_zone(HAND, 1).object_ids as Array).duplicate():
		e.state.zones.move(int(id), LIBRARY, 1)
	Play.put(e, db, 1, HAND, "Hill Giant")
	_cast(e, "Extract Brain", [FACE], {"x": 1})
	assert_eq(Play.count_in(e, BF, 0, "Hill Giant"), 1, "cast by you")
	assert_eq(Play.count_in(e, HAND, 1, "Hill Giant"), 0)


func test_discarded_onto_the_battlefield() -> void:
	var e := _game()
	for id in (e.state.zones.get_zone(HAND, 1).object_ids as Array).duplicate():
		e.state.zones.move(int(id), LIBRARY, 1)
	Play.put(e, db, 1, HAND, "Loxodon Smiter")
	Play.put(e, db, 1, HAND, "Dodecapod")
	_cast(e, "Mind Rot", [FACE])
	assert_eq(_have(e, 1, ["Loxodon Smiter", "Dodecapod"]), [1, 1])
	assert_eq(_plus(Play.on_battlefield(e, 1, "Dodecapod")), 2)
	## your own spell: the graveyard
	for id in (e.state.zones.get_zone(HAND, 0).object_ids as Array).duplicate():
		e.state.zones.move(int(id), LIBRARY, 0)
	Play.put(e, db, 0, HAND, "Loxodon Smiter")
	_cast(e, "Mind Rot", [ME])
	assert_eq(Play.count_in(e, GRAVEYARD, 0, "Loxodon Smiter"), 1)


# --- Counters, damage -----------------------------------------------------------------------------------------------------------

func test_denry_klin() -> void:
	var e := _game()
	var cat := Play.put(e, db, 0, BF, "Denry Klin, Editor in Chief")
	Play.resolve(e)
	cat.counters = {"+1/+1": 2, "vigilance": 1}
	_cast(e, "Grizzly Bears")
	var bear := Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_eq([_plus(bear), int(bear.counters.get("vigilance", 0))], [2, 1])


func test_canopy_gargantuan() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Canopy Gargantuan")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_eq([_plus(giant), _plus(bear)], [3, 2])


func test_aura_barbs() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	Play.put(e, db, 1, BF, "Glorious Anthem")
	_cast(e, "Pacifism", [giant.object_id])
	_cast(e, "Aura Barbs")
	assert_eq([Play.life(e, 0), Play.life(e, 1)], [38, 38])
	assert_eq(giant.damage_marked, 2)


func test_kamahls_sledge() -> void:
	var e := _game()
	var giant := Play.put(e, db, 1, BF, "Shivan Dragon")
	_cast(e, "Kamahl's Sledge", [giant.object_id])
	assert_eq([giant.damage_marked, Play.life(e, 1)], [4, 40])
	e = _game()
	giant = Play.put(e, db, 1, BF, "Shivan Dragon")
	for _i in 7:
		Play.put(e, db, 0, GRAVEYARD, "Island")
	_cast(e, "Kamahl's Sledge", [giant.object_id])
	assert_eq([giant.damage_marked, Play.life(e, 1)], [4, 36])


func test_eternal_flame_and_cinder_cloud() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Mountain", 1)
	_cast(e, "Eternal Flame", [FACE])
	assert_eq([Play.life(e, 1), Play.life(e, 0)], [35, 37], "five Mountains: 5, and 3 to you")
	e = _game()
	var angel := Play.put(e, db, 1, BF, "Serra Angel")
	_cast(e, "Cinder Cloud", [angel.object_id])
	assert_eq([Play.count_in(e, BF, 1, "Serra Angel"), Play.life(e, 1)], [0, 36])
	var giant := Play.put(e, db, 1, BF, "Grizzly Bears")
	e = _game()
	giant = Play.put(e, db, 1, BF, "Hill Giant")
	_cast(e, "Cinder Cloud", [giant.object_id])
	assert_eq([Play.count_in(e, BF, 1, "Hill Giant"), Play.life(e, 1)], [0, 40], "not a white one")


func test_cut_propulsion() -> void:
	for row in [["Hill Giant", 3], ["Wind Drake", 4]]:
		var e := _game()
		var it := Play.put(e, db, 1, BF, str(row[0]))
		it.counters = {"+1/+1": 4}
		_cast(e, "Cut Propulsion", [it.object_id])
		assert_eq(it.damage_marked, (int(row[1]) + 4) if str(row[0]) == "Hill Giant" else 12, str(row[0]))


func test_blazing_effigy() -> void:
	var e := _game()
	var effigy := Play.put(e, db, 0, BF, "Blazing Effigy")
	var dragon := Play.put(e, db, 1, BF, "Shivan Dragon")
	_quiet(e)
	_cast(e, "Lightning Bolt", [effigy.object_id])
	assert_eq(dragon.damage_marked, 3, "the Bolt isn't a Blazing Effigy")


func test_mangaras_equity() -> void:
	var e := _game()
	var eq := Play.put(e, db, 0, BF, "Mangara's Equity")
	_quiet(e)
	eq.chosen_color = "R"
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [giant]), "")
	assert_eq(Play.life(e, 0), 37)
	assert_eq(Play.count_in(e, BF, 1, "Hill Giant"), 0, "dealt its 3 damage back")


func test_wojek_apothecary() -> void:
	var e := _game()
	var doc := Play.put(e, db, 0, BF, "Wojek Apothecary")
	var angel := Play.put(e, db, 0, BF, "Serra Angel")
	var lions := Play.put(e, db, 0, BF, "Savannah Lions")
	assert_true(Play.activate(e, 0, doc, Play.ability(doc), [angel.object_id]).ok)
	Play.resolve(e)
	_cast(e, "Shock", [lions.object_id])
	assert_eq(lions.damage_marked, 1)
	assert_eq(Play.count_in(e, BF, 0, "Savannah Lions"), 0)


func test_lozhan() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Lozhan, Dragons' Legacy")
	_quiet(e)
	_cast(e, "Shivan Dragon", [], {}, _say(["Player 2", "Rival", "Opponent"]))
	assert_eq(Play.life(e, 1), 34)


# --- Tokens, copies ------------------------------------------------------------------------------------------------------------

func _token_names(e: RulesEngine, pid: int) -> Array:
	var out: Array = []
	for id in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects[id]
		if o.is_token and o.controller_id == pid:
			out.append([(o.definition as CardDefinition).type_line.get_slice("—", 1).strip_edges(), e.power_of(o), e.toughness_of(o)])
	return out


func test_tokens_become_something_else() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Divine Visitation")
	_cast(e, "Raise the Alarm")
	assert_eq(_token_names(e, 0), [["Angel", 4, 4], ["Angel", 4, 4]])
	_cast(e, "Fade from History")
	assert_eq(_token_names(e, 0).size(), 3, "the Bear too, then the enchantment is destroyed")
	e = _game()
	Play.put(e, db, 0, BF, "Draconic Visitor")
	var oven := Play.put(e, db, 0, BF, "Witch's Oven")
	Play.put(e, db, 0, BF, "Hill Giant")
	assert_true(Play.activate(e, 0, oven, Play.ability(oven), [], {"cost_picks": [[Play.on_battlefield(e, 0, "Hill Giant").object_id]]}).ok)
	Play.resolve(e)
	assert_eq(_token_names(e, 0), [["Dragon", 5, 5]], "the Food is a Dragon")
	e = _game()
	Play.put(e, db, 0, BF, "Holo-Engineer")
	Play.resolve(e)
	_cast(e, "Raise the Alarm")
	assert_eq(_token_names(e, 0), [["Illusion", 3, 3], ["Illusion", 3, 3], ["Illusion", 3, 3]])


func test_witchs_oven() -> void:
	for row in [["Hill Giant", 1], ["Serra Angel", 2]]:
		var e := _game()
		var oven := Play.put(e, db, 0, BF, "Witch's Oven")
		var one := Play.put(e, db, 0, BF, str(row[0]))
		assert_true(Play.activate(e, 0, oven, Play.ability(oven), [], {"cost_picks": [[one.object_id]]}).ok)
		Play.resolve(e)
		assert_eq(Play.tokens(e, 0), int(row[1]), str(row[0]))


func test_fade_from_history_and_gor_muldrak() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Sol Ring")
	_cast(e, "Fade from History")
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1), Play.count_in(e, BF, 1, "Sol Ring")], [0, 1, 0])
	e = _game()
	Play.put(e, db, 0, BF, "Gor Muldrak, Amphinologist")
	_quiet(e)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.tokens(e, 0), Play.tokens(e, 1)], [0, 1], "the rival has the fewest")


func test_historians_boon() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Historian's Boon")
	_quiet(e)
	_cast(e, "History of Benalia")
	assert_eq(Play.tokens(e, 0), 2, "a Soldier for the Saga, a Knight for chapter I")
	for _i in 4:
		_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	assert_true(_token_names(e, 0).any(func(t: Array) -> bool: return str(t[0]) == "Angel"), "the final chapter: an Angel")


func test_mimic_vat() -> void:
	var e := _game()
	var vat := Play.put(e, db, 0, BF, "Mimic Vat")
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	_cast(e, "Murder", [bear.object_id], {}, func(d: PlayerDecision) -> Variant: return true if d.kind == &"OPTIONAL_YES_NO" else null)
	assert_eq(Play.count_in(e, EXILE, 1, "Grizzly Bears"), 1)
	_cast(e, "Murder", [giant.object_id], {}, func(d: PlayerDecision) -> Variant: return true if d.kind == &"OPTIONAL_YES_NO" else null)
	assert_eq([Play.count_in(e, EXILE, 1, "Hill Giant"), Play.count_in(e, GRAVEYARD, 1, "Grizzly Bears")], [1, 1])
	assert_true(Play.activate(e, 0, vat, Play.ability(vat)).ok)
	Play.resolve(e)
	assert_eq(Play.count_in(e, BF, 0, "Hill Giant"), 1)


func test_flesh_duplicate() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Serra Angel")
	_cast(e, "Flesh Duplicate")
	var twin := Play.on_battlefield(e, 0, "Serra Angel")
	assert_true(twin != null)
	assert_eq(int(twin.counters.get("time", 0)), 3)
	assert_true(e.has_keyword(twin, "Vanishing"))


func test_polymorphous_rush() -> void:
	var e := _game()
	Play.put(e, db, 1, BF, "Shivan Dragon")
	var a := Play.put(e, db, 0, BF, "Grizzly Bears")
	var b := Play.put(e, db, 0, BF, "Goblin Piker")
	_cast(e, "Polymorphous Rush", [a.object_id, b.object_id], {}, _say(["Shivan Dragon"]))
	assert_eq([_pt(e, a), _pt(e, b)], [[5, 5], [5, 5]])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	assert_eq(_pt(e, a), [2, 2])


# --- Statics, triggers, casting ------------------------------------------------------------------------------------------------

func test_guile() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Guile")
	_quiet(e)
	e.priority.give(e.state, 1)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Lightning Bolt"), [ME]).ok)
	e.priority.give(e.state, 0)
	var top := (e.state.stack as MagicStack).entries[-1] as StackEntry
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Counterspell"), [top.stack_id]).ok)
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 40, "their Bolt never hits you")
	assert_eq(Play.life(e, 1), 37, "yours now")
	e.destroy_permanent(Play.on_battlefield(e, 0, "Guile"))
	Play.resolve(e)
	assert_eq([Play.count_in(e, GRAVEYARD, 0, "Guile"), Play.count_in(e, LIBRARY, 0, "Guile")], [0, 1])


func test_ashiok_pays_with_the_library() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Ashiok, Wicked Manipulator")
	_quiet(e)
	var deck: int = e.state.zones.get_zone(LIBRARY, 0).size()
	e.pay_life(0, 3)
	assert_eq([Play.life(e, 0), deck - e.state.zones.get_zone(LIBRARY, 0).size(), e.state.zones.get_zone(EXILE, 0).size()], [40, 3, 3])
	e.pay_life(1, 3)
	assert_eq(Play.life(e, 1), 37, "only yours")


func test_faiths_shield() -> void:
	for low in [false, true]:
		var e := _game()
		var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
		var giant := Play.put(e, db, 0, BF, "Hill Giant")
		if low:
			e.state.players[0].life = 5
		e.interactive_seats = [0]
		_cast(e, "Faith's Shield", [bear.object_id], {}, _say(["R"]))
		e.priority.give(e.state, 1)
		var bolt := Play.put(e, db, 1, HAND, "Lightning Bolt")
		assert_eq(Play.cast(e, 1, bolt, [giant.object_id]).ok, not low, "fateful hour: all of yours (%s)" % low)


func test_incubation_druid() -> void:
	var e := _game()
	var druid := Play.put(e, db, 0, BF, "Incubation Druid")
	druid.summoned_this_turn = false
	druid.counters = {"+1/+1": 3}
	var before: int = e.mana.pool(0).total()
	assert_true(e.submit(Fixtures.activate_mana(0, druid.object_id, str(Play.ability(druid, &"MANA").ability_id))).ok)
	Play.resolve(e)
	assert_eq(e.mana.pool(0).total() - before, 3)


func test_hunting_wilds() -> void:
	var e := _game()
	Play.lands(e, db, 0, "Forest", 4)
	for _i in 2:
		Play.put(e, db, 0, LIBRARY, "Forest")
	_cast(e, "Hunting Wilds", [], {"kicks": 1})
	assert_eq(Play.count_in(e, BF, 0, "Forest"), 10)
	var big := 0
	for id in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects[id]
		if o.controller_id == 0 and e.is_creature_now(o):
			big += 1
			assert_eq([_pt(e, o), o.tapped, e.has_keyword(o, "Haste")], [[3, 3], false, true])
	assert_eq(big, 2, "only the two it found")


func test_silver_surfer() -> void:
	var e := _game()
	var surfer := Play.put(e, db, 0, BF, "Silver Surfer, Galactus's Herald")
	surfer.summoned_this_turn = false
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	assert_eq(Play.combat(e, [surfer], {}, EngineEnums.Step.POSTCOMBAT_MAIN, func(d: PlayerDecision) -> Variant: return giant.object_id if d.candidates.has(giant.object_id) else null), "")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.state.active_player_id, 0)
	assert_eq(Play.combat(e, []), "")
	assert_eq(Play.life(e, 1), 40 - 4 - 3, "the Giant has to attack")
	assert_true(giant.tapped)


func test_curse_artifact() -> void:
	var e := _game()
	var ring := Play.put(e, db, 1, BF, "Sol Ring")
	_cast(e, "Curse Artifact", [ring.object_id])
	_next_turn(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_true(Play.life(e, 1) == 38 or Play.count_in(e, BF, 1, "Sol Ring") == 0)
	assert_eq(Play.life(e, 0), 40)


func test_fold_into_aether() -> void:
	var e := _game()
	Play.put(e, db, 1, HAND, "Hill Giant")
	e.priority.give(e.state, 1)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Lightning Bolt"), [ME]).ok)
	e.priority.give(e.state, 0)
	var top := (e.state.stack as MagicStack).entries[-1] as StackEntry
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Fold into Aether"), [top.stack_id]).ok)
	Play.resolve(e)
	assert_eq([Play.life(e, 0), Play.count_in(e, BF, 1, "Hill Giant")], [40, 1])


func test_fractured_loyalty() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_cast(e, "Fractured Loyalty", [giant.object_id])
	e.priority.give(e.state, 1)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Giant Growth"), [giant.object_id]).ok)
	Play.resolve(e)
	assert_eq(giant.controller_id, 1)


func test_devastating_mastery() -> void:
	var e := _game()
	for n in ["Hill Giant", "Serra Angel", "Sol Ring"]:
		Play.put(e, db, 1, BF, n)
	_cast(e, "Devastating Mastery", [], {"mode": "alt_cost"})
	var back := Play.count_in(e, HAND, 1, "Hill Giant") + Play.count_in(e, HAND, 1, "Serra Angel") + Play.count_in(e, HAND, 1, "Sol Ring")
	assert_eq([back, Play.count_in(e, GRAVEYARD, 1, "Hill Giant") + Play.count_in(e, GRAVEYARD, 1, "Serra Angel") + Play.count_in(e, GRAVEYARD, 1, "Sol Ring")], [2, 1])


func test_lifestreams_blessing_and_deluge() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Serra Angel")
	var held := Play.hand(e, 0)
	_cast(e, "Lifestream's Blessing")
	assert_eq([Play.hand(e, 0) - held, Play.life(e, 0)], [4, 40])
	e = _game()
	for n in ["Hill Giant", "Shivan Dragon"]:
		Play.put(e, db, 1, BF, n)
	Play.put(e, db, 0, BF, "Grizzly Bears")
	_cast(e, "Spectral Deluge")
	assert_eq(_have(e, 1, ["Hill Giant", "Shivan Dragon"]) + _have(e, 0, ["Grizzly Bears"]), [0, 1, 1], "four Islands")


func test_silumgar_scavenger() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Grizzly Bears")
	var bird := Play.put(e, db, 0, BF, "Silumgar Scavenger")
	e.interactive_seats = [0]
	Play.resolve(e, func(d: PlayerDecision) -> Variant: return true if d.kind == &"OPTIONAL_YES_NO" else _say(["Grizzly Bears"]).call(d))
	assert_eq([_plus(bird), e.has_keyword(bird, "Haste")], [1, true])
	e = _game()
	bird = Play.put(e, db, 0, BF, "Silumgar Scavenger")
	_quiet(e)
	var bear := Play.put(e, db, 0, BF, "Grizzly Bears")
	_cast(e, "Murder", [bear.object_id])
	assert_eq([_plus(bird), e.has_keyword(bird, "Haste")], [1, false])


func test_mana_echoes() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Mana Echoes")
	for _i in 2:
		Play.put(e, db, 0, BF, "Goblin Piker")
	_quiet(e)
	Play.put(e, db, 0, BF, "Goblin Piker")
	Play.resolve(e)
	assert_eq(int(e.mana.pool(0).colorless), 3)


func test_heroic_defiance() -> void:
	var e := _game()
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_cast(e, "Heroic Defiance", [giant.object_id])
	## one red and one white permanent: both are tied for most common
	assert_eq(_pt(e, giant), [3, 3])
	Play.put(e, db, 1, BF, "Serra Angel")
	assert_eq(_pt(e, giant), [6, 6], "white is the most common now")


func test_glaring_spotlight() -> void:
	var e := _game()
	var slug := Play.put(e, db, 1, BF, "Slippery Bogle")
	var bolt := Play.put(e, db, 0, HAND, "Lightning Bolt")
	assert_false(Play.cast(e, 0, bolt, [slug.object_id]).ok)
	e = _game()
	Play.put(e, db, 0, BF, "Glaring Spotlight")
	slug = Play.put(e, db, 1, BF, "Slippery Bogle")
	assert_true(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [slug.object_id]).ok)


func test_arboria() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Arboria")
	var giant := Play.put(e, db, 1, BF, "Hill Giant")
	_quiet(e)
	_cast(e, "Healing Salve", [ME], {"modes": [0]})
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(Play.combat(e, [giant]), "", "you cast a spell on your last turn")
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq(e.state.active_player_id, 1)
	assert_true(Play.combat(e, [giant]) != "", "you did nothing on your last turn")


func test_rock_hydra() -> void:
	var e := _game()
	_cast(e, "Rock Hydra", [], {"x": 4})
	var hydra := Play.on_battlefield(e, 0, "Rock Hydra")
	assert_eq(_plus(hydra), 4)
	_cast(e, "Lightning Bolt", [hydra.object_id])
	assert_eq([_plus(hydra), hydra.damage_marked], [1, 0])


func test_demon_of_fates_design() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Demon of Fate's Design")
	_quiet(e)
	var act: Variant = null
	var card := Play.put(e, db, 0, HAND, "Glorious Anthem")
	for a in e.legal_actions(0):
		if (a as GameAction).object_id == card.object_id and str((a as GameAction).extra).contains("own_cast"):
			act = a
	var life := Play.life(e, 0)
	assert_true(Play.cast(e, 0, card, [], (act as GameAction).extra if act != null else {"mode": "zone_play"}).ok)
	Play.resolve(e)
	assert_eq([Play.count_in(e, BF, 0, "Glorious Anthem"), life - Play.life(e, 0)], [1, 3])


func test_season_of_the_witch() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Season of the Witch")
	var a := Play.put(e, db, 0, BF, "Hill Giant")
	a.summoned_this_turn = false
	var b := Play.put(e, db, 0, BF, "Serra Angel")
	b.summoned_this_turn = false
	Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [b]), "")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq([Play.count_in(e, BF, 0, "Hill Giant"), Play.count_in(e, BF, 0, "Serra Angel"), Play.count_in(e, BF, 1, "Grizzly Bears")], [0, 1, 1],
		"the Giant stayed home; the rival's Bears couldn't attack")


func test_nether_shadow() -> void:
	for n in [2, 3]:
		var e := _game()
		Play.put(e, db, 0, GRAVEYARD, "Nether Shadow")
		var pile: Zone = e.state.zones.get_zone(GRAVEYARD, 0)
		for _i in n:
			var c := Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
			pile.object_ids.erase(c.object_id)
			pile.object_ids.insert(0, c.object_id)
		_quiet(e)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		_next_turn(e, EngineEnums.Step.UPKEEP)
		Play.resolve(e)
		assert_eq(Play.count_in(e, BF, 0, "Nether Shadow"), 1 if n == 3 else 0, "%d above it" % n)


func test_katara() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Katara, the Fearless")
	_quiet(e)
	_cast(e, "Hada Freeblade")
	assert_eq(_plus(Play.on_battlefield(e, 0, "Hada Freeblade")), 2, "an Ally's trigger, twice")


func test_perplexing_chimera() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Perplexing Chimera")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Shivan Dragon")).ok)
	Play.resolve(e)
	assert_eq([Play.count_in(e, BF, 0, "Shivan Dragon"), Play.count_in(e, BF, 1, "Perplexing Chimera")], [1, 1])


func test_dismantle() -> void:
	var e := _game()
	var theirs := Play.put(e, db, 1, BF, "Ornithopter")
	theirs.counters = {"+1/+1": 2, "charge": 1}
	var ring := Play.put(e, db, 0, BF, "Sol Ring")
	_cast(e, "Dismantle", [theirs.object_id])
	assert_eq(_plus(ring) + int(ring.counters.get("charge", 0)), 3)
	e = _game()
	theirs = Play.put(e, db, 1, BF, "Ornithopter")
	ring = Play.put(e, db, 0, BF, "Sol Ring")
	_cast(e, "Dismantle", [theirs.object_id])
	assert_eq(ring.counters.size(), 0)


func test_wishmonger() -> void:
	var e := _game()
	var horse := Play.put(e, db, 0, BF, "Wishmonger")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	_quiet(e)
	e.interactive_seats = [0]
	assert_true(Play.activate(e, 0, horse, Play.ability(horse), [giant.object_id]).ok)
	Play.resolve(e, _say(["R"]))
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [giant.object_id]).ok)


func test_bladegriff() -> void:
	var e := _game()
	var griff := Play.put(e, db, 0, BF, "Bladegriff Prototype")
	griff.summoned_this_turn = false
	Play.put(e, db, 1, BF, "Sol Ring")
	Play.put(e, db, 1, BF, "Shivan Dragon")
	_quiet(e)
	assert_eq(Play.combat(e, [griff]), "")
	assert_eq(_have(e, 1, ["Sol Ring", "Shivan Dragon"]), [0, 1], "they pick: the lesser one")


func test_jurin() -> void:
	var e := _game()
	var jurin := Play.put(e, db, 0, BF, "Jurin, Leading the Charge")
	var giant := Play.put(e, db, 0, BF, "Hill Giant")
	giant.summoned_this_turn = false
	for _i in 2:
		Play.put(e, db, 1, BF, "Grizzly Bears").tapped = true
	_quiet(e)
	assert_eq(Play.combat(e, [jurin, giant]), "")
	assert_eq(Play.life(e, 1), 40 - 6 - 5)


func test_tolsimir() -> void:
	var e := _game()
	var elf := Play.put(e, db, 0, BF, "Tolsimir, Midnight's Light")
	Play.resolve(e)
	elf.summoned_this_turn = false
	var wolf := Play.on_battlefield(e, 0, "Voja Fenstalker")
	assert_eq(_pt(e, wolf), [5, 5])
	wolf.summoned_this_turn = false
	var bear := Play.put(e, db, 1, BF, "Grizzly Bears")
	_quiet(e)
	assert_eq(Play.combat(e, [elf, wolf], {}, EngineEnums.Step.DECLARE_BLOCKERS), "")
	assert_eq(e.forced_block(bear), wolf.object_id)


func test_tegwylls_scouring() -> void:
	var e := _game()
	for _i in 3:
		Play.put(e, db, 0, BF, "Wind Drake")
	Play.put(e, db, 1, BF, "Hill Giant")
	_next_turn(e, EngineEnums.Step.UPKEEP)
	e.priority.give(e.state, 0)
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Tegwyll's Scouring")).ok, "a sorcery")
	var card := Play.put(e, db, 0, HAND, "Tegwyll's Scouring")
	assert_true(e.legal_actions(0).any(func(a: GameAction) -> bool: return a.object_id == card.object_id), "offered")
	assert_true(Play.cast(e, 0, card, [], {"mode": "own_cast", "own_idx": 0}).ok)
	Play.resolve(e)
	assert_eq([Play.count_in(e, BF, 1, "Hill Giant"), Play.tokens(e, 0)], [0, 3])


func test_mist_of_stagnation() -> void:
	var e := _game()
	Play.put(e, db, 0, BF, "Mist of Stagnation")
	var a := Play.put(e, db, 1, BF, "Hill Giant")
	var b := Play.put(e, db, 1, BF, "Shivan Dragon")
	a.tapped = true
	b.tapped = true
	Play.put(e, db, 1, GRAVEYARD, "Island")
	_quiet(e)
	_next_turn(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([a.tapped, b.tapped].count(false), 1, "one card in their graveyard: one permanent")
