@tool
extends McpTestSuite

## Rules a permanent carries out from its printed text (CardDatabase._handled_elsewhere), each wording played with a real card: who may block it and
## who may not (CR 509.1b), what it may block, when it can attack (CR 508.1c-d), what can target it (CR 115), and the odd ones out.

const Play := preload("res://tests/engine/catalog_play.gd")

const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD

## [who attacks, who may block it, who may not]
const BLOCKS := [
	["Amrou Seekers", ["Savannah Lions", "Ornithopter"], ["Grizzly Bears"]],
	["Ant-Man, Elusive Avenger", ["Ornithopter"], ["Grizzly Bears", "Hill Giant"]],
	["April O'Neil, Kunoichi Trainee", ["Grizzly Bears"], ["Hill Giant"]],
	["Argothian Sprite", ["Grizzly Bears"], ["Ornithopter"]],
	["Changeling Outcast", [], ["Grizzly Bears", "Ornithopter"]],
	["Dauthi Horror", ["Dauthi Horror"], ["Grizzly Bears", "Savannah Lions"]],
	["Deathcult Rogue", ["Deathcult Rogue"], ["Grizzly Bears"]],
	["Departed Deckhand", ["Stone Spirit"], ["Grizzly Bears"]],
	["Elven Riders", ["Wall of Stone", "Wind Drake"], ["Grizzly Bears", "Giant Spider"]],
	["Evil Eye of Orms-by-Gore", ["Wall of Stone"], ["Grizzly Bears"]],
	["Feasting Hobbit", ["Grizzly Bears", "Hill Giant"], ["Ornithopter"]],
	["Flow of Maggots", ["Wall of Stone"], ["Grizzly Bears"]],
	["Gate Colossus", ["Hill Giant"], ["Grizzly Bears"]],
	["Ghost of Ramirez DePietro", ["Grizzly Bears"], ["Hill Giant"]],
	["Manta Ray", ["Wind Drake"], ["Grizzly Bears"]],
	["Metathran Transport", ["Shivan Dragon"], ["Wind Drake"]],
	["Nick Valentine, Private Eye", ["Ornithopter"], ["Grizzly Bears"]],
	["Noggle Bandit", ["Wall of Stone"], ["Grizzly Bears"]],
	["Ox Drover", ["Grizzly Bears"], ["Yoked Ox"]],
	["Plague Mare", ["Grizzly Bears"], ["Savannah Lions"]],
	["Rampart Crawler", ["Grizzly Bears"], ["Wall of Stone"]],
	["Rampart Smasher", ["Grizzly Bears"], ["Wall of Stone", "White Knight"]],
	["Raven's Run Dragoon", ["Grizzly Bears"], ["Walking Corpse"]],
	["River Darter", ["Grizzly Bears"], ["Colossal Dreadmaw"]],
	["Sacred Knight", ["Grizzly Bears"], ["Walking Corpse", "Hill Giant"]],
	["Shield Mare", ["Grizzly Bears"], ["Hill Giant"]],
	["Signal Pest", ["Wind Drake", "Giant Spider"], ["Grizzly Bears"]],
	["Silhana Ledgewalker", ["Wind Drake"], ["Giant Spider", "Grizzly Bears"]],
	["Skirk Shaman", ["Hill Giant", "Ornithopter"], ["Grizzly Bears"]],
	["Species 8472", ["Grizzly Bears"], ["Ornithopter"]],
	["Stone Spirit", ["Giant Spider"], ["Wind Drake"]],
	["Stromkirk Noble", ["Grizzly Bears"], ["Elite Vanguard"]],
	["Surge Mare", ["Hill Giant"], ["Grizzly Bears"]],
	["Taoist Mystic", ["Grizzly Bears"], ["Wei Strike Force"]],
	["Temple Thief", ["Grizzly Bears"], ["Courser of Kruphix"]],
	["The Balrog, Durin's Bane", ["Isamaru, Hound of Konda"], ["Grizzly Bears"]],
	["Wei Strike Force", ["Wei Strike Force"], ["Grizzly Bears"]],
	["Zulaport Enforcer", [], ["Grizzly Bears"]],
	["Vedalken Infiltrator", [], ["Grizzly Bears"]],
	## (behind a label: "Wraith Form — ~ can't be blocked.")
	["Canoptek Wraith", [], ["Grizzly Bears"]],
	["Ghost, Spectral Saboteur", [], ["Grizzly Bears"]],
	["Wraith, Vicious Vigilante", [], ["Grizzly Bears"]],
	["Hierophant Bio-Titan", ["Hill Giant"], ["Grizzly Bears"]],
	["Hexmark Destroyer", [], ["Grizzly Bears"]],
]

## [who blocks, what it can block, what it can't]
const BLOCKERS := [
	["Aetherflame Wall", ["Dauthi Horror", "Grizzly Bears"], []],
	["Heartwood Dryad", ["Dauthi Horror", "Grizzly Bears"], []],
	["Cyclops Tyrant", ["Hill Giant"], ["Grizzly Bears"]],
	["Dragon Hunter", ["Shivan Dragon", "Grizzly Bears"], ["Wind Drake"]],
	["Etherium Pteramander", ["Wind Drake"], ["Grizzly Bears"]],
	["Gibbering Hyenas", ["Grizzly Bears"], ["Walking Corpse"]],
	["Goblin Mutant", ["Grizzly Bears"], ["Hill Giant"]],
	["Hinterland Drake", ["Grizzly Bears"], ["Ornithopter"]],
	["Hunted Ghoul", ["Grizzly Bears"], ["Elite Vanguard"]],
	["Orcish Veteran", ["Grizzly Bears", "Yoked Ox"], ["Savannah Lions"]],
	["Spitfire Handler", ["Yoked Ox"], ["Hill Giant"]],
	["Villainous Ogre", [], ["Grizzly Bears"]],
	["Changeling Outcast", [], ["Grizzly Bears"]],
	["Grakk the Pacifist", [], ["Grizzly Bears"]],
]

## [who, a spell that can target it, one that can't]: both cast by an opponent
const AIMS := [
	["Bartel Runeaxe", "Lightning Bolt", "Pacifism"],
	["Fiendslayer Paladin", "Unsummon", "Lightning Bolt"],
	["Gaea's Revenge", "Giant Growth", "Lightning Bolt"],
	["Karplusan Strider", "Lightning Bolt", "Unsummon"],
	["Mercenary Informer", "Lightning Bolt", "Doom Blade"],
	["Rebel Informer", "Lightning Bolt", "Swords to Plowshares"],
	["Suq'Ata Firewalker", "Unsummon", "Lightning Bolt"],
	["Shanna, Sisay's Legacy", "Lightning Bolt", ""],
	["Thrun, Breaker of Silence", "Giant Growth", "Lightning Bolt"],
	["Species 8472", "Lightning Bolt", ""],
]

const MORE := ["Island", "Mountain", "Forest", "Plains", "Swamp", "Prodigal Sorcerer", "Rod of Ruin", "Bonesplitter", "Exalted Dragon", "Leviathan", "Okk", "Orcish Conscripts",
	"Scarred Puma", "Mogg Flunkies", "Master of Cruelties", "Phyrexian Marauder", "Myr Prototype", "Qal Sisma Behemoth", "Port Razer", "Hipparion", "Tromokratis",
	"Gorm the Great", "Nacatl War-Pride", "Bristling Boar", "Khârn the Betrayer", "Goblin Brawler", "Tatterkite", "Hithlain Rope", "Village Rites", "Diabolic Edict", "Altar's Reap",
	"Streetwise Negotiator", "Thousand Moons Infantry", "Regal Behemoth", "True-Name Nemesis", "Chainweb Aracnir", "Indomitable Might", "Wolverine, Claws Out", "Trusty Companion",
	"Craven Hulk", "Hexmark Destroyer", "Pompous Gadabout", "Holy Strength", "Hunger of the Howlpack", "Azure Fleet Admiral", "Duskwatch Hunter", "Raise the Alarm",
	"Rhonas the Indomitable", "Colossal Dreadmaw", "Razorgrass Screen", "Relentless X-ATM092", "Palace Guard", "Watcher in the Web", "Ghostfire", "White Knight",
	"Dwarven Patrol", "Aboleth Spawn", "Elvish Visionary", "Travel Preparations", "Shock", "Curiosity Crafter", "Symbiotic Deployment", "Master of Etherium", "Bard's Bow", "Sage's Nouliths", "Reaver Titan"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_printed_lines"


func suite_setup(_ctx: Dictionary) -> void:
	var names := {}
	for table in [BLOCKS, BLOCKERS]:
		for row in table:
			for n in [row[0]] + (row[1] as Array) + (row[2] as Array):
				names[n] = true
	for row in AIMS:
		for n in row:
			if n != "":
				names[n] = true
	for n in MORE:
		names[n] = true
	db = Play.load_db(names.keys())


func _game() -> RulesEngine:
	return Play.new_game(db)


func _put(e: RulesEngine, pid: int, card: String) -> GameObject:
	var o := Play.put(e, db, pid, BF, card)
	assert_true(o != null, "%s isn't in the catalog" % card)
	return o


func _attack(e: RulesEngine, who: Array, blocks: Dictionary = {}, until: int = EngineEnums.Step.POSTCOMBAT_MAIN, answer: Callable = Callable()) -> String:
	return Play.combat(e, who, blocks, until, answer)


## "" when `blocker` can block `attacker`, else what the game says.
func _block(attacker: String, blocker: String) -> String:
	var e := _game()
	var a := _put(e, 0, attacker)
	var b := _put(e, 1, blocker)
	if a == null or b == null:
		return "?"
	if attacker == "Manta Ray":
		_put(e, 0, "Island")
		_put(e, 1, "Island")
	return _attack(e, [a], {a: b}, EngineEnums.Step.COMBAT_DAMAGE)


func test_who_may_block_it() -> void:
	var wrong := []
	for row in BLOCKS:
		for b in row[1]:
			var said := _block(str(row[0]), str(b))
			if said != "":
				wrong.append("%s should block %s: %s" % [b, row[0], said])
		for b in row[2]:
			if _block(str(row[0]), str(b)) == "":
				wrong.append("%s blocked %s" % [b, row[0]])
	assert_eq(wrong, [])


func test_what_it_may_block() -> void:
	var wrong := []
	for row in BLOCKERS:
		for a in row[1]:
			var said := _block(str(a), str(row[0]))
			if said != "":
				wrong.append("%s should block %s: %s" % [row[0], a, said])
		for a in row[2]:
			if _block(str(a), str(row[0])) == "":
				wrong.append("%s blocked %s" % [row[0], a])
	assert_eq(wrong, [])


func _aim(card: String, spell: String) -> bool:
	var e := _game()
	var o := _put(e, 1, card)
	Play.lands(e, db, 0, "Mountain", 3)
	for land in ["Island", "Forest", "Plains", "Swamp"]:
		Play.lands(e, db, 0, land, 3)
	return Play.cast(e, 0, Play.put(e, db, 0, HAND, spell), [o.object_id]).ok


func test_what_can_target_it() -> void:
	for row in AIMS:
		assert_true(_aim(str(row[0]), str(row[1])), "%s at %s" % [row[1], row[0]])
		if str(row[2]) != "":
			assert_false(_aim(str(row[0]), str(row[2])), "%s at %s" % [row[2], row[0]])


func test_abilities_of_opponents_that_cant_target_it() -> void:
	for row in [["Shanna, Sisay's Legacy", "Prodigal Sorcerer", false], ["Species 8472", "Rod of Ruin", false], ["Species 8472", "Prodigal Sorcerer", true]]:
		var e := _game()
		var o := _put(e, 1, str(row[0]))
		var tim := _put(e, 0, str(row[1]))
		Play.lands(e, db, 0, "Island", 3)
		assert_eq(Play.activate(e, 0, tim, Play.ability(tim, &"ACTIVATED"), [o.object_id]).ok, bool(row[2]), "%s at %s" % [row[1], row[0]])


# --- Attacking and blocking together, or at a price ---------------------------------------------------------------------------------------------

func test_attacks_only_with_others() -> void:
	for row in [["Okk", ["Colossal Dreadmaw"], ["Hill Giant"]], ["Orcish Conscripts", ["Grizzly Bears", "Hill Giant"], ["Grizzly Bears"]],
			["Scarred Puma", ["Grizzly Bears"], ["Hill Giant"]], ["Mogg Flunkies", ["Hill Giant"], []], ["Trusty Companion", ["Hill Giant"], []],
			["Master of Cruelties", [], ["Hill Giant"]]]:
		for fine in [true, false]:
			var e := _game()
			var who := [_put(e, 0, str(row[0]))]
			for n in (row[1] if fine else row[2]):
				who.append(_put(e, 0, str(n)))
			assert_eq(_attack(e, who, {}, EngineEnums.Step.DECLARE_ATTACKERS) == "", fine, "%s with %s" % [row[0], row[1] if fine else row[2]])


func test_blocks_only_with_others() -> void:
	for row in [["Okk", "Colossal Dreadmaw", "Hill Giant"], ["Craven Hulk", "Grizzly Bears", ""], ["Mogg Flunkies", "Grizzly Bears", ""]]:
		for fine in [true, false]:
			var e := _game()
			var a := _put(e, 0, "Hill Giant")
			var b := _put(e, 0, "Hill Giant")
			var o := _put(e, 1, str(row[0]))
			var by := {a: o}
			var pal := str(row[1] if fine else row[2])
			if pal != "":
				by[b] = _put(e, 1, pal)
			assert_eq(_attack(e, [a, b], by, EngineEnums.Step.COMBAT_DAMAGE) == "", fine, "%s with %s" % [row[0], pal])


## Whether that creature is attacking, once the attackers it asked for are declared (one that can't pay stays home, one that has to comes along).
func _goes(e: RulesEngine, o: GameObject, who: Array) -> bool:
	var said := _attack(e, who, {}, EngineEnums.Step.DECLARE_ATTACKERS)
	return said == "" and e.state.combat is CombatState and (e.state.combat as CombatState).attacker_ids.has(o.object_id)


func _tapped(e: RulesEngine, pid: int) -> int:
	return e.state.objects.values().filter(func(o: GameObject) -> bool: return o.zone == BF and o.controller_id == pid and o.tapped and e._is_land(o)).size()


func test_attacks_at_a_price() -> void:
	for row in [["Phyrexian Marauder", 2], ["Myr Prototype", 2], ["Qal Sisma Behemoth", 2]]:
		var e := _game()
		var o := _put(e, 0, str(row[0]))
		o.counters["+1/+1"] = 2
		assert_false(_goes(e, o, [o]), "%s: no mana" % row[0])
		e = _game()
		o = _put(e, 0, str(row[0]))
		o.counters["+1/+1"] = 2
		Play.lands(e, db, 0, "Mountain", 3)
		assert_true(_goes(e, o, [o]), str(row[0]))
		assert_eq(_tapped(e, 0), int(row[1]), "%s: {2}" % row[0])


func test_attacks_for_lands() -> void:
	for row in [["Exalted Dragon", 1, "Plains"], ["Leviathan", 2, "Island"]]:
		var e := _game()
		var o := _put(e, 0, str(row[0]))
		assert_false(_goes(e, o, [o]), "%s: no lands" % row[0])
		e = _game()
		o = _put(e, 0, str(row[0]))
		o.tapped = false
		Play.lands(e, db, 0, str(row[2]), 3)
		assert_true(_goes(e, o, [o]), str(row[0]))
		assert_eq(Play.count_in(e, GRAVEYARD, 0, str(row[2])), int(row[1]), str(row[0]))


func test_hipparion_pays_to_block_the_big() -> void:
	for lands in [0, 1]:
		var e := _game()
		var a := _put(e, 0, "Hill Giant")
		var b := _put(e, 1, "Hipparion")
		Play.lands(e, db, 1, "Plains", lands)
		var said := _attack(e, [a], {a: b}, EngineEnums.Step.COMBAT_DAMAGE)
		assert_eq(e.state.players[0].life + e.state.players[1].life, 80 if lands == 1 else 77, "%d lands: %s" % [lands, said])
	assert_eq(_block("Grizzly Bears", "Hipparion"), "", "small ones for free")


func test_how_many_block_it() -> void:
	for row in [["Bristling Boar", [1], [2]], ["Gorm the Great", [2, 3], [1]], ["Relentless X-ATM092", [3], [1, 2]], ["Tromokratis", [3], [1, 2]]]:
		for n in (row[1] as Array) + (row[2] as Array):
			var e := _game()
			var a := _put(e, 0, str(row[0]))
			var three := [_put(e, 1, "Grizzly Bears"), _put(e, 1, "Grizzly Bears"), _put(e, 1, "Grizzly Bears")]
			assert_eq(_attack(e, [a], {a: three.slice(0, n)}, EngineEnums.Step.COMBAT_DAMAGE) == "", (row[1] as Array).has(n), "%d block %s" % [n, row[0]])


func test_how_many_it_blocks() -> void:
	for row in [["Palace Guard", 4, true], ["Watcher in the Web", 4, true], ["Grizzly Bears", 2, false]]:
		var e := _game()
		var o := _put(e, 1, str(row[0]))
		var who := []
		var by := {}
		for i in int(row[1]):
			who.append(_put(e, 0, "Grizzly Bears"))
			by[who[-1]] = o
		assert_eq(_attack(e, who, by, EngineEnums.Step.COMBAT_DAMAGE) == "", bool(row[2]), str(row[0]))


func test_must_attack_or_block() -> void:
	var e := _game()
	var kharn := _put(e, 0, "Khârn the Betrayer")
	var bears := _put(e, 0, "Grizzly Bears")
	assert_true(_goes(e, kharn, [bears]), "Khârn attacks each combat if able")
	e = _game()
	bears = _put(e, 0, "Grizzly Bears")
	_put(e, 1, "Razorgrass Screen")
	var other := _put(e, 1, "Grizzly Bears")
	assert_ne(_attack(e, [bears], {bears: other}, EngineEnums.Step.COMBAT_DAMAGE), "", "the Screen blocks each combat if able")


func test_rhonas_wants_somebody_strong() -> void:
	for pal in ["Hill Giant", "Colossal Dreadmaw"]:
		var e := _game()
		var o := _put(e, 0, "Rhonas the Indomitable")
		_put(e, 0, pal)
		assert_eq(_attack(e, [o], {}, EngineEnums.Step.DECLARE_ATTACKERS) == "", pal != "Hill Giant", pal)


func test_port_razer_attacks_a_player_once() -> void:
	var e := _game()
	var o := _put(e, 0, "Port Razer")
	assert_eq(_attack(e, [o], {}, EngineEnums.Step.COMBAT_DAMAGE), "")
	Play.resolve(e)
	Play.to_step(e, EngineEnums.Step.DECLARE_ATTACKERS)
	assert_false(o.tapped, "untapped by its own trigger")
	assert_ne(_attack(e, [o], {}, EngineEnums.Step.DECLARE_ATTACKERS), "", "already attacked them this turn")


func test_creatures_without_a_name_and_the_monarchs() -> void:
	var e := _game()
	var a := _put(e, 0, "Pompous Gadabout")
	var b := _put(e, 1, "Hill Giant")
	b.face_down = true
	assert_ne(_attack(e, [a], {a: b}, EngineEnums.Step.COMBAT_DAMAGE), "", "a face-down creature has no name")
	assert_eq(_block("Pompous Gadabout", "Hill Giant"), "")
	for boss in 2:
		e = _game()
		a = _put(e, 0, "Azure Fleet Admiral")
		b = _put(e, 1, "Grizzly Bears")
		Play.resolve(e)
		e.state.monarch_id = boss
		assert_eq(_attack(e, [a], {a: b}, EngineEnums.Step.COMBAT_DAMAGE) == "", boss == 0, "player %d is the monarch" % boss)


func test_enchanted_creatures_and_tokens() -> void:
	var e := _game()
	var a := _put(e, 0, "Temple Thief")
	var b := _put(e, 1, "Grizzly Bears")
	var aura := _put(e, 1, "Holy Strength")
	aura.attached_to = b.object_id
	b.attachments.append(aura.object_id)
	assert_ne(_attack(e, [a], {a: b}, EngineEnums.Step.COMBAT_DAMAGE), "", "enchanted")
	e = _game()
	a = _put(e, 0, "Duskwatch Hunter")
	b = _put(e, 1, "Grizzly Bears")
	b.is_token = true
	assert_ne(_attack(e, [a], {a: b}, EngineEnums.Step.COMBAT_DAMAGE), "", "a token")
	assert_eq(_block("Duskwatch Hunter", "Grizzly Bears"), "")


# --- The odd ones out ----------------------------------------------------------------------------------------------------------------------------

func test_goblin_brawler_cant_be_equipped() -> void:
	var e := _game()
	var o := _put(e, 0, "Goblin Brawler")
	var bears := _put(e, 0, "Grizzly Bears")
	var axe := _put(e, 0, "Bonesplitter")
	Play.lands(e, db, 0, "Mountain", 3)
	for who in [bears, o]:
		Play.activate(e, 0, axe, Play.ability(axe, &"ACTIVATED"), [who.object_id])
		Play.resolve(e)
		assert_eq(axe.attached_to, bears.object_id, "stays on the Bears")


func test_what_stands_behind_a_label() -> void:
	var e := _game()
	var titan := _put(e, 0, "Reaver Titan")
	assert_true(e.protected_from(titan, _put(e, 1, "Grizzly Bears")), "Void Shields: mana value 3 or less")
	assert_false(e.protected_from(titan, _put(e, 1, "Colossal Dreadmaw")))
	e = _game()
	var bears := _put(e, 0, "Grizzly Bears")
	Play.lands(e, db, 0, "Plains", 7)
	Play.lands(e, db, 0, "Forest", 1)
	for card in ["Bard's Bow", "Sage's Nouliths"]:
		var o := _put(e, 0, card)
		for l in e.state.objects.values().filter(func(x: GameObject) -> bool: return x.zone == BF and e._is_land(x)):
			l.tapped = false
		e.process_zone_events()
		Play.resolve(e)
		assert_true(Play.activate(e, 0, o, Play.ability(o, &"ACTIVATED"), [bears.object_id]).ok, "%s: equip" % card)
		Play.resolve(e)
		assert_eq(o.attached_to, bears.object_id, card)


func test_tatterkite_takes_no_counters() -> void:
	var e := _game()
	var kite := _put(e, 0, "Tatterkite")
	var bears := _put(e, 0, "Grizzly Bears")
	for o in [kite, bears]:
		e.add_counters(o, "+1/+1", 1)
	assert_eq([int(kite.counters.get("+1/+1", 0)), int(bears.counters.get("+1/+1", 0))], [0, 1])


func test_damage_by_toughness_and_past_blockers() -> void:
	var e := _game()
	var o := _put(e, 0, "Streetwise Negotiator")
	e.process_zone_events()
	Play.resolve(e)
	o.counters.clear()
	assert_eq(_attack(e, [o]), "")
	assert_eq(e.state.players[1].life, 38, "0/2 deals 2")
	e = _game()
	o = _put(e, 0, "Wolverine, Claws Out")
	var b := _put(e, 1, "Wall of Stone")
	var power := e.power_of(o)
	assert_eq(_attack(e, [o], {o: b}), "")
	assert_eq(e.state.players[1].life, 40 - 2 * power, "doubled as it attacks, as though it weren't blocked")


func test_thousand_moons_infantry_untaps_with_others() -> void:
	var e := _game()
	var o := _put(e, 0, "Thousand Moons Infantry")
	var bears := _put(e, 0, "Grizzly Bears")
	o.tapped = true
	bears.tapped = true
	var turn := e.state.turn_number
	for _i in 40:
		if e.state.turn_number > turn:
			break
		Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq([e.state.active_player_id, o.tapped, bears.tapped], [1, false, true])


func test_regal_behemoth_for_the_monarch_only() -> void:
	for boss in 2:
		var e := _game()
		_put(e, 0, "Regal Behemoth")
		Play.resolve(e)
		e.state.monarch_id = boss
		var land := _put(e, 0, "Forest")
		var act := GameAction.new()
		act.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
		act.player_id = 0
		act.object_id = land.object_id
		assert_true(e.submit(act).ok)
		Play.resolve(e)
		var pool: ManaPool = e.mana.pool(0)
		assert_eq(pool.w + pool.u + pool.b + pool.r + pool.g + pool.colorless, 2 if boss == 0 else 1, "player %d is the monarch" % boss)


func test_chainweb_aracnir_escapes_with_counters() -> void:
	var e := _game()
	var o := Play.put(e, db, 0, GRAVEYARD, "Chainweb Aracnir")
	for i in 4:
		Play.put(e, db, 0, GRAVEYARD, "Grizzly Bears")
	Play.lands(e, db, 0, "Forest", 5)
	assert_true(Play.cast(e, 0, o, [], {"mode": "escape"}).ok)
	Play.resolve(e)
	var spider := Play.on_battlefield(e, 0, "Chainweb Aracnir")
	assert_true(spider != null and int(spider.counters.get("+1/+1", 0)) == 3)


func test_true_name_nemesis_chooses_a_player() -> void:
	var e := _game()
	var o := Play.put(e, db, 0, HAND, "True-Name Nemesis")
	Play.lands(e, db, 0, "Island", 3)
	assert_true(Play.cast(e, 0, o).ok)
	Play.resolve(e)
	var nemesis := Play.on_battlefield(e, 0, "True-Name Nemesis")
	nemesis.summoned_this_turn = false
	assert_eq(int(nemesis.chosen_player), 1, "the bot's pick: its opponent")
	Play.lands(e, db, 1, "Mountain", 1)
	e.priority.give(e.state, 1)
	assert_false(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Lightning Bolt"), [nemesis.object_id]).ok, "protection from everything of theirs")


func test_aboleth_spawn_copies_their_enters_trigger() -> void:
	var e := _game()
	_put(e, 0, "Aboleth Spawn")
	e.state.active_player_id = 1
	e.priority.give(e.state, 1)
	Play.lands(e, db, 1, "Forest", 2)
	var had := [e.hand_size(0), e.hand_size(1)]
	assert_true(Play.cast(e, 1, Play.put(e, db, 1, HAND, "Elvish Visionary")).ok)
	Play.resolve(e)
	assert_eq([e.hand_size(0) - int(had[0]), e.hand_size(1) - int(had[1])], [1, 1], "they draw one, and so do you")


func test_no_draw_step_and_no_hand_size() -> void:
	var e := _game()
	_put(e, 0, "Symbiotic Deployment")
	_put(e, 0, "Curiosity Crafter")
	assert_true(e.max_hand_size(0) > 50, "no maximum hand size")
	assert_eq(e.max_hand_size(1), 7)
	var had := e.hand_size(0)
	var turn := e.state.turn_number
	for _i in 2:
		Play.to_step(e, EngineEnums.Step.END)
		Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	assert_eq([e.state.turn_number - turn, e.state.active_player_id, e.hand_size(0)], [2, 0, had], "no draw step")


func test_hithlain_rope_cant_be_sacrificed() -> void:
	var e := _game()
	var o := _put(e, 0, "Hithlain Rope")
	assert_false(e.state.zones.sacrifice(o.object_id) != null and o.zone != BF, "can't be sacrificed")
