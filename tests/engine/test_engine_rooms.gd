@tool
extends McpTestSuite

## Rooms (CR 709.5) with real cards: split cards that are permanents, each half a door. Casting a half enters with that door unlocked; a locked
## door has no name, cost or text; unlocking one is a special action for its mana cost, at sorcery speed.

const Play := preload("res://tests/engine/catalog_play.gd")
const Fixtures := preload("res://tests/engine/fixtures.gd")
const Rooms := preload("res://engine/keywords/rooms.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND

const CARDS := ["Glassworks // Shattered Yard", "Smoky Lounge // Misty Salon", "Central Elevator // Promising Stairs", "Bottomless Pool // Locker Room",
	"Unholy Annex // Ritual Chamber", "Spiked Corridor // Torture Pit", "Meat Locker // Drowned Diner", "Keys to the House", "Ghostly Keybearer",
	"Inquisitive Glimmer", "Erratic Apparition", "Mirrormade", "Fire // Ice", "Demystify", "Vindicate"]
const BODIES := ["Grizzly Bears", "Hill Giant", "Craw Wurm", "Lightning Bolt", "Mountain", "Island", "Swamp", "Shock"]

var db: CardDatabase


func suite_name() -> String:
	return "engine_rooms"


func setup() -> void:
	if db == null:
		db = Play.load_db(PackedStringArray(CARDS + BODIES))


func _room(e: RulesEngine, name: String, other: bool = false, targets: Array = []) -> GameObject:
	var card := Play.put(e, db, 0, HAND, name)
	var done := Play.cast(e, 0, card, targets, {"mode": "half"} if other else {})
	assert_true(done.ok, "%s: %s" % [name, done.error])
	assert_ne(e.state.mode, EngineEnums.EngineMode.PAYING_COSTS, "paid for")
	Play.resolve(e)
	for oid in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects.get(oid)
		if Rooms.whole(o) != null and Rooms.whole(o).name == db.definition_for(name).name:
			return o
	assert_true(false, "%s is on the battlefield" % name)
	return null


func _unlock(e: RulesEngine, room: GameObject, door: int) -> SubmitResult:
	var a := GameAction.new()
	a.kind = GameAction.Kind.SPECIAL
	a.player_id = 0
	a.object_id = room.object_id
	a.extra = {"special": "unlock", "door": door}
	var r := e.submit(a)
	Play.resolve(e)
	return r


func test_the_left_half_opens_its_own_door() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	var wurm := Play.put(e, db, 1, BF, "Hill Giant")
	var room := _room(e, "Glassworks // Shattered Yard")
	assert_eq(Rooms.doors(room), [true, false], "only the door that was cast is open")
	assert_eq((room.definition as CardDefinition).name, "Glassworks", "a locked door has no name")
	assert_eq(int((room.definition as CardDefinition).cmc), 3, "and no mana cost")
	assert_eq(Play.on_battlefield(e, 1, "Hill Giant"), null, "unlocking it dealt 4 damage to the Giant")
	assert_ne(wurm.object_id, 0, "")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 40, "Shattered Yard is still locked")


func test_the_right_half_can_be_cast_too() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 5)
	Play.put(e, db, 1, BF, "Hill Giant")
	var room := _room(e, "Glassworks // Shattered Yard", true)
	assert_eq(Rooms.doors(room), [false, true], "the right door is open")
	assert_eq((room.definition as CardDefinition).name, "Shattered Yard", "")
	assert_ne(Play.on_battlefield(e, 1, "Hill Giant"), null, "Glassworks wasn't unlocked")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39, "Shattered Yard works at the end step")


func test_a_locked_door_is_unlocked_for_its_cost() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	var room := _room(e, "Glassworks // Shattered Yard")
	assert_false(_unlock(e, room, 1).ok, "no mana left for it")
	Play.lands(e, db, 0, "Mountain", 5)
	assert_false(_unlock(e, room, 0).ok, "this door is open already")
	assert_true(_unlock(e, room, 1).ok, "{4}{R} opens the other door")
	assert_eq(Rooms.doors(room), [true, true], "")
	assert_eq((room.definition as CardDefinition).name, "Glassworks // Shattered Yard", "both names now")
	assert_eq(int((room.definition as CardDefinition).cmc), 8, "and both costs (CR 709.5c)")
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 39, "")


func test_doors_open_only_at_sorcery_speed() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	var room := _room(e, "Glassworks // Shattered Yard")
	Play.lands(e, db, 0, "Mountain", 5)
	Play.to_step(e, EngineEnums.Step.BEGIN_COMBAT)
	assert_false(_unlock(e, room, 1).ok, "not during combat")


func test_fully_unlocking_is_seen_by_eerie() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	var ghost := Play.put(e, db, 0, BF, "Erratic Apparition")
	var room := _room(e, "Glassworks // Shattered Yard")
	assert_eq(e.power_of(ghost), 2, "+1/+1 for the enchantment entering")
	Play.lands(e, db, 0, "Mountain", 5)
	_unlock(e, room, 1)
	assert_eq(e.power_of(ghost), 3, "+1/+1 for fully unlocking the Room")


func test_unlocking_the_second_door_does_what_it_says() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 9)
	var room := _room(e, "Unholy Annex // Ritual Chamber")
	assert_eq(Play.tokens(e, 0), 0, "")
	_unlock(e, room, 1)
	assert_eq(Play.tokens(e, 0), 1, "a Demon")
	var cards := Play.hand(e, 0)
	Play.to_step(e, EngineEnums.Step.END)
	Play.resolve(e)
	assert_eq(Play.hand(e, 0), cards + 1, "Unholy Annex draws")
	assert_eq(Play.life(e, 1), 38, "with a Demon the opponent loses 2")
	assert_eq(Play.life(e, 0), 42, "and you gain 2")


func test_the_devils_and_the_extra_damage() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 9)
	var room := _room(e, "Spiked Corridor // Torture Pit")
	assert_eq(Play.tokens(e, 0), 3, "three Devils")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Shock"), [1000001])
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38, "Torture Pit is still locked")
	_unlock(e, room, 1)
	Play.lands(e, db, 0, "Mountain", 1)
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Lightning Bolt"), [1000001])
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 33, "3 damage plus 2")


func test_the_keys_lock_and_unlock() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 3)
	var room := _room(e, "Unholy Annex // Ritual Chamber")
	Play.lands(e, db, 0, "Swamp", 6)
	var keys := Play.put(e, db, 0, BF, "Keys to the House")
	Play.activate(e, 0, keys, Play.ability(keys, &"ACTIVATED", 1), [room.object_id])
	Play.resolve(e, func(d) -> Variant: return "%d:1" % room.object_id)
	assert_eq(Rooms.doors(room), [true, true], "unlocked without its cost")
	assert_eq(Play.tokens(e, 0), 1, "which is unlocking it all the same")
	var more := Play.put(e, db, 0, BF, "Keys to the House")
	Play.activate(e, 0, more, Play.ability(more, &"ACTIVATED", 1), [room.object_id])
	Play.resolve(e)
	assert_eq(Rooms.doors(room).count(true), 1, "with nothing locked, a door is locked")


func test_the_keybearer_opens_a_door() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Swamp", 3)
	var room := _room(e, "Unholy Annex // Ritual Chamber")
	var ghost := Play.put(e, db, 0, BF, "Ghostly Keybearer")
	ghost.summoned_this_turn = false
	assert_eq(Play.combat(e, [ghost]), "", "")
	assert_eq(Rooms.doors(room), [true, true], "")
	assert_eq(Play.tokens(e, 0), 1, "")


func test_unlocking_costs_less() -> void:
	var e := Play.new_game(db)
	Play.put(e, db, 0, BF, "Inquisitive Glimmer")
	Play.lands(e, db, 0, "Mountain", 2)
	var room := _room(e, "Glassworks // Shattered Yard")
	Play.lands(e, db, 0, "Mountain", 4)
	assert_eq(Rooms.price(e, room, 1).to_text(), "{3}{R}", "")
	assert_true(_unlock(e, room, 1).ok, "")


func test_the_lounge_pays_for_doors() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	var room := _room(e, "Smoky Lounge // Misty Salon")
	var other := Play.put(e, db, 0, BF, "Glassworks // Shattered Yard")
	assert_eq(Rooms.doors(other), [false, false], "put onto the battlefield: both doors locked (CR 709.5d)")
	Play.to_step(e, EngineEnums.Step.UNTAP)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	while e.state.active_player_id != 0:
		Play.to_step(e, EngineEnums.Step.END)
		Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.to_step(e, EngineEnums.Step.PRECOMBAT_MAIN)
	Play.resolve(e)
	for oid in e.state.zones.get_zone(BF).object_ids.duplicate():
		var land: GameObject = e.state.objects.get(oid)
		if (land.definition as CardDefinition).name == "Mountain":
			land.tapped = true
	var one := false
	for oid2 in e.state.zones.get_zone(BF).object_ids:
		var l2: GameObject = e.state.objects.get(oid2)
		if not one and (l2.definition as CardDefinition).name == "Mountain":
			l2.tapped = false
			one = true
	assert_false(Play.cast(e, 0, Play.put(e, db, 0, HAND, "Hill Giant")).ok and e.state.mode != EngineEnums.EngineMode.PAYING_COSTS, "the mana isn't for creatures")
	if e.state.mode == EngineEnums.EngineMode.PAYING_COSTS:
		var back := GameAction.new()
		back.kind = GameAction.Kind.CANCEL_CAST
		back.player_id = 0
		e.submit(back)
	Play.put(e, db, 1, BF, "Grizzly Bears")
	assert_true(_unlock(e, other, 0).ok, "{R}{R} from the Lounge and one Mountain")
	assert_eq(Rooms.doors(other), [true, false], "")
	assert_eq(Play.on_battlefield(e, 1, "Grizzly Bears"), null, "")
	assert_eq(Rooms.doors(room), [true, false], "")


func test_eight_names_win_the_game() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 3)
	_room(e, "Central Elevator // Promising Stairs", true)
	for n in ["Glassworks // Shattered Yard", "Smoky Lounge // Misty Salon", "Bottomless Pool // Locker Room"]:
		var r := Play.put(e, db, 0, BF, n)
		Rooms.unlock(e, r, 0)
		Rooms.unlock(e, r, 1)
	Play.resolve(e)
	assert_eq(Rooms.names_open(e, 0), 7, "")
	var last := Play.put(e, db, 0, BF, "Meat Locker // Drowned Diner")
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	assert_eq(e.state.active_player_id, 1, "")
	Play.to_step(e, EngineEnums.Step.END)
	Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_false(e.state.players[1].lost, "seven names aren't enough")
	Rooms.unlock(e, last, 0)
	Play.resolve(e)
	assert_eq(Rooms.names_open(e, 0), 8, "")
	for _i in 2:
		Play.to_step(e, EngineEnums.Step.END)
		Play.to_step(e, EngineEnums.Step.UPKEEP)
	Play.resolve(e)
	assert_true(e.state.players[1].lost, "eight different names win")


func test_a_copy_of_a_room_enters_locked() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Island", 6)
	Play.lands(e, db, 0, "Mountain", 3)
	var room := _room(e, "Glassworks // Shattered Yard")
	Play.cast(e, 0, Play.put(e, db, 0, HAND, "Mirrormade"))
	Play.resolve(e)
	var copy: GameObject = null
	for oid in e.state.zones.get_zone(BF).object_ids:
		var o: GameObject = e.state.objects.get(oid)
		if o != room and Rooms.whole(o) != null:
			copy = o
	assert_ne(copy, null, "the copy is a Room")
	if copy == null:
		return
	assert_eq(Rooms.doors(copy), [false, false], "nothing was cast as a door (CR 709.5d)")
	Play.lands(e, db, 0, "Mountain", 5)
	assert_true(_unlock(e, copy, 1).ok, "and it can be unlocked")
	assert_eq((copy.definition as CardDefinition).name, "Shattered Yard", "")


func test_away_from_the_battlefield_it_is_whole() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 3)
	var room := _room(e, "Glassworks // Shattered Yard")
	e.destroy_permanent(room)
	assert_eq(Play.count_in(e, GY, 0, "Glassworks"), 1, "the whole card is in the graveyard")
	var gone: GameObject = e.state.objects.get(int(e.state.zones.get_zone(GY, 0).object_ids[0]))
	assert_eq(int((gone.definition as CardDefinition).cmc), 8, "with both halves' mana value (CR 709.4b)")


func test_one_half_of_a_split_card_on_the_stack() -> void:
	var e := Play.new_game(db)
	Play.lands(e, db, 0, "Mountain", 2)
	var fire := Play.put(e, db, 0, HAND, "Fire // Ice")
	assert_eq(int((fire.definition as CardDefinition).cmc), 4, "both halves in the hand")
	Play.cast(e, 0, fire, [1000001])
	var spell: GameObject = null
	for en in (e.state.stack as MagicStack).entries:
		spell = e.state.objects.get((en as StackEntry).object_id)
	assert_ne(spell, null, "")
	if spell != null:
		assert_eq(int((spell.definition as CardDefinition).cmc), 2, "only Fire on the stack (CR 709.3b)")
		assert_eq((spell.definition as CardDefinition).name, "Fire", "")
	Play.resolve(e)
	assert_eq(Play.life(e, 1), 38, "")
	assert_eq(Play.count_in(e, GY, 0, "Fire"), 1, "whole again afterwards")
