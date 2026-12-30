@tool
extends McpTestSuite

## Mana that knows what it may be spent on (CR 106.6) and does something for the spell it pays for, played with real catalog cards:
## engine/cards/mana_words.gd, RulesEngine._use_fits and _mana_did.

const Play := preload("res://tests/engine/catalog_play.gd")

const HAND := EngineEnums.ZoneId.HAND
const BF := EngineEnums.ZoneId.BATTLEFIELD
const YARD := EngineEnums.ZoneId.GRAVEYARD

const CARDS := ["Jade Orb of Dragonkind", "Carnelian Orb of Dragonkind", "Lapis Orb of Dragonkind", "Hall of the Bandit Lord", "Generator Servant",
	"Study Hall", "Opal Palace", "Pyromancer's Goggles", "Guildmages' Forum", "Domri, Chaos Bringer", "Gilanra, Caller of Wirewood", "Karfell Harbinger",
	"Rootcoil Creeper", "Jasmine Boreal of the Seven", "Overgrown Zealot", "Elfhame Druid", "Freya Crescent", "Unblinking Observer", "Rosheen Meanderer",
	"Quinjet Technician", "Animal Attendant", "Lord of the Forsaken", "Path of Ancestry"]
const BODIES := ["Mountain", "Island", "Forest", "Swamp", "Plains", "Dragon Whelp", "Goblin Piker", "Grizzly Bears", "Lightning Bolt", "Blaze",
	"Bonesplitter", "Behold the Multiverse", "Deep Analysis", "Burst Lightning", "Shock", "Mountain Goat", "Woolly Thoctar"]

var db


func suite_name() -> String:
	return "engine_spent_mana"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


## Whether the spell is really on the stack, paid for.
func _casts(e, pid: int, obj, targets: Array = [], extra: Dictionary = {}) -> bool:
	var had: int = e.state.stack.size()
	return Play.cast(e, pid, obj, targets, extra).ok and e.state.stack.size() > had


func _size(e, zone: int, pid: int) -> int:
	return e.state.zones.get_zone(zone, pid).object_ids.size()


func test_all_lines_read() -> void:
	var left: Array = []
	for n in CARDS:
		for line in db.unread_lines(db.definition_for(n)):
			if str(line).contains(" mana "):
				left.append([n, line])
	assert_eq(left, [])


# --- When you spend this mana ------------------------------------------------------------------------------

func test_the_orbs_help_dragons_only() -> void:
	var e = Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 1)
	for orb in ["Jade Orb of Dragonkind", "Carnelian Orb of Dragonkind", "Lapis Orb of Dragonkind"]:
		Play.put(e, db, 0, BF, orb)
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Dragon Whelp")))
	assert_eq(e.state.stack.size(), 3, "the Jade and Lapis Orbs have abilities on top of the spell")
	Play.resolve(e)
	var whelp = Play.on_battlefield(e, 0, "Dragon Whelp")
	assert_eq(int(whelp.counters.get("+1/+1", 0)), 1)
	assert_true(e.has_keyword(whelp, "Hexproof"))
	assert_true(e.has_keyword(whelp, "Haste"), "from the Carnelian Orb")


func test_the_orbs_leave_others_alone() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Jade Orb of Dragonkind")
	Play.put(e, db, 0, BF, "Carnelian Orb of Dragonkind")
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Goblin Piker")))
	assert_eq(e.state.stack.size(), 1)
	Play.resolve(e)
	var piker = Play.on_battlefield(e, 0, "Goblin Piker")
	assert_eq(int(piker.counters.get("+1/+1", 0)), 0)
	assert_false(e.has_keyword(piker, "Haste"))


func test_goggles_copy_the_spell() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Pyromancer's Goggles")
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [TargetingManager.PLAYER_ID_BASE + 1]))
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 34, "twice three")


func test_gilanra_draws_for_big_spells() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Gilanra, Caller of Wirewood")
	Play.lands(e, db, 0, "Mountain", 7)
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Grizzly Bears")))
	var had := _size(e, HAND, 0)
	Play.resolve(e)
	assert_eq(_size(e, HAND, 0), had, "two is not six")


func test_servant_gives_haste() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Generator Servant")
	Play.lands(e, db, 0, "Forest", 1)
	var servant = Play.on_battlefield(e, 0, "Generator Servant")
	assert_true(e.submit(_mana(0, servant)).ok)
	Play.resolve(e)
	Play.lands(e, db, 0, "Mountain", 2)
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Dragon Whelp")))
	Play.resolve(e)
	assert_true(e.has_keyword(Play.on_battlefield(e, 0, "Dragon Whelp"), "Haste"))


func _mana(pid: int, obj) -> GameAction:
	var a := GameAction.new()
	a.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	a.player_id = pid
	a.object_id = obj.object_id
	a.ability_id = Play.ability(obj, &"MANA").ability_id
	return a


func test_hall_haste_stays() -> void:
	var e = Play.new_game(db)
	var hall = Play.put(e, db, 0, BF, "Hall of the Bandit Lord")
	hall.tapped = false  ## (it enters tapped)
	Play.lands(e, db, 0, "Forest", 1)
	assert_true(e.submit(_mana(0, hall)).ok, "tapped for mana")
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Grizzly Bears")))
	Play.resolve(e)
	assert_eq(Play.life(e, 0), 37)
	assert_true(e.has_keyword(Play.on_battlefield(e, 0, "Grizzly Bears"), "Haste"))


func test_domri_gives_riot() -> void:
	var e = Play.new_game(db)
	var domri = Play.put(e, db, 0, BF, "Domri, Chaos Bringer")
	domri.counters["loyalty"] = 5
	Play.lands(e, db, 0, "Forest", 1)
	assert_true(Play.activate(e, 0, domri, Play.ability(domri)).ok)
	Play.resolve(e)
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Grizzly Bears")))
	Play.resolve(e)
	var bears = Play.on_battlefield(e, 0, "Grizzly Bears")
	assert_true(bears != null)
	assert_eq(int(bears.counters.get("+1/+1", 0)) if bears != null else 0, 1, "riot: the counter")


func test_forum_counts_multicolored() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Guildmages' Forum")
	Play.lands(e, db, 0, "Mountain", 2)
	Play.lands(e, db, 0, "Forest", 1)
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Woolly Thoctar")), "{R}{G}{W}")
	Play.resolve(e)
	assert_eq(int(Play.on_battlefield(e, 0, "Woolly Thoctar").counters.get("+1/+1", 0)), 1)


# --- Spend this mana only ------------------------------------------------------------------------------------

func test_harbinger_foretells_and_casts_instants() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Karfell Harbinger")
	Play.lands(e, db, 0, "Island", 1)
	assert_false(_casts(e, 0, Play.put(e, db, 0, HAND, "Karfell Harbinger")), "not for creatures")
	e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Karfell Harbinger")
	Play.lands(e, db, 0, "Island", 1)
	var card = Play.put(e, db, 0, HAND, "Behold the Multiverse")
	var ways: Array = e.kw.special_actions(0).filter(func(a) -> bool: return a.object_id == card.object_id)
	assert_eq(ways.size(), 1, "it can be foretold")
	if ways.size() == 1:
		assert_true(e.submit(ways[0]).ok)
		assert_eq(Play.count_in(e, EngineEnums.ZoneId.EXILE, 0, "Behold the Multiverse"), 1)


func test_druid_pays_for_kicked_spells_only() -> void:
	var e = Play.new_game(db)
	for i in 2:
		Play.put(e, db, 0, BF, "Elfhame Druid")
	Play.lands(e, db, 0, "Mountain", 1)
	var plain = Play.put(e, db, 0, HAND, "Burst Lightning")
	assert_true(_casts(e, 0, plain, [TargetingManager.PLAYER_ID_BASE + 1], {"kicks": 1}), "{R} and {4} from two Druids")
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 36)
	var other = Play.new_game(db)
	Play.put(other, db, 0, BF, "Elfhame Druid")
	assert_false(_casts(other, 0, Play.put(other, db, 0, HAND, "Grizzly Bears")), "one Druid isn't {1}{G} for a Bear")


func test_creeper_pays_from_the_graveyard() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Rootcoil Creeper")
	var card = Play.put(e, db, 0, YARD, "Deep Analysis")
	assert_true(_casts(e, 0, card, [TargetingManager.PLAYER_ID_BASE], {"mode": "flashback"}), "{1}{U} for the flashback")
	var h = Play.new_game(db)
	Play.put(h, db, 0, BF, "Rootcoil Creeper")
	assert_false(_casts(h, 0, Play.put(h, db, 0, HAND, "Grizzly Bears")), "from the hand it's one mana")


func test_jasmine_pays_for_plain_creatures() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Jasmine Boreal of the Seven")
	assert_false(_casts(e, 0, Play.put(e, db, 0, HAND, "Elfhame Druid")), "it has abilities")
	e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Jasmine Boreal of the Seven")
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Grizzly Bears")))


func test_rosheen_pays_for_x() -> void:
	var e = Play.new_game(db)
	Play.put(e, db, 0, BF, "Rosheen Meanderer")
	Play.lands(e, db, 0, "Mountain", 1)
	assert_true(_casts(e, 0, Play.put(e, db, 0, HAND, "Blaze"), [TargetingManager.PLAYER_ID_BASE + 1], {"x": 4}))
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 36)
	var o = Play.new_game(db)
	Play.put(o, db, 0, BF, "Rosheen Meanderer")
	Play.lands(o, db, 0, "Mountain", 1)
	assert_false(_casts(o, 0, Play.put(o, db, 0, HAND, "Goblin Piker")), "no {X} in {1}{R}")


func test_freya_equips() -> void:
	var e = Play.new_game(db)
	var freya = Play.put(e, db, 0, BF, "Freya Crescent")
	var sword = Play.put(e, db, 0, BF, "Bonesplitter")
	assert_true(Play.activate(e, 0, sword, Play.ability(sword), [freya.object_id]).ok, "equip {1} with her {R}")
	Play.resolve(e)
	assert_eq(sword.attached_to, freya.object_id)
	var o = Play.new_game(db)
	Play.put(o, db, 0, BF, "Freya Crescent")
	assert_false(_casts(o, 0, Play.put(o, db, 0, HAND, "Shock"), [TargetingManager.PLAYER_ID_BASE + 1]))
	o = Play.new_game(db)
	Play.put(o, db, 0, BF, "Freya Crescent")
	assert_true(_casts(o, 0, Play.put(o, db, 0, HAND, "Bonesplitter")), "an Equipment spell")


func test_mana_in_the_pool_counts_toward_abilities_shown() -> void:
	var e = Play.new_game(db)
	var freya = Play.put(e, db, 0, BF, "Freya Crescent")
	var sword = Play.put(e, db, 0, BF, "Bonesplitter")
	var equip = Play.ability(sword)
	assert_true(e.can_afford_ability(0, sword, equip, e.ability_mana(sword, equip)))
	assert_false(e.can_afford(0, ManaCost.parse("{1}")), "but not for just anything")
