class_name PlayerState
extends RefCounted

var player_id: int = 0
var name: String = ""
var life: int = 40
var mana = null
var commander_ids: Array[int] = []
var commander_cast_count: Dictionary = {}
var commander_damage_from: Dictionary = {}
var lost: bool = false
## CR 704.5c: ten or more poison counters lose the game (infect, toxic).
var poison: int = 0
## Rad counters (CR 728): at the beginning of the player's precombat main phase they mill that many cards.
var rad: int = 0
## Energy counters (CR 107.14): gained by "you get {E}", paid as a cost.
var energy: int = 0


## Energy paid (CR 107.14); "if you've paid or lost four or more {E} this turn" asks how much.
func spend_energy(n: int) -> void:
	var gone := mini(n, energy)
	energy -= gone
	turn_facts["energy_spent"] = int(turn_facts.get("energy_spent", 0)) + gone


## Experience counters (Commander 2015): "you get an experience counter", counted by the commanders that give them.
var experience: int = 0
var mulligan_count: int = 0
## Damage dealt to this player this turn (bloodthirst, prowl).
var damaged_this_turn: bool = false
var damage_this_turn: int = 0
## Types and subtypes of creatures this player controls that dealt combat damage to a player this turn (prowl).
var combat_damagers_types: Array = []
var draws_this_turn: int = 0
## Whether the first card of this turn's own draw step was drawn (Orcish Bowmasters).
var drew_in_draw_step := false
## Turns this player will skip ("You skip your next turn.", CR 500.7): the next ones they would take are passed over.
var turns_to_skip: int = 0
## Nonland permanents that entered the battlefield under this player's control this turn (celebration).
var nonland_entered_this_turn: int = 0
## The creatures that dealt this player damage this turn (object ids), and how many cards were put into their graveyard this turn.
var hurt_by_turn: Array = []
var graveyard_cards_turn: int = 0
## Spells this player cast this turn: one Array of lower-case types per spell ("first noncreature spell each turn").
var spells_this_turn: Array = []
## The spells themselves, as they were cast this turn (the same order): "your first instant or sorcery spell from your graveyard each turn".
var spells_cast: Array = []
## Other things counted this turn, by name: "discarded" (cards), "tokens" (created under their control), "scried" (scry or surveil),
## "loyalty" (loyalty abilities activated).
var turn_facts: Dictionary = {}
## Start your engines! (CR 702.179): speed 0 means no speed yet; the turn it last went up.
var speed: int = 0
var speed_turn: int = -1
## Dungeons (CR 309): the dungeon being explored ("" = none), the room the venture marker is in, completed dungeons.
var dungeon: String = ""
var dungeon_room: String = ""
var dungeons_completed: Array = []
var loss_told: bool = false
## The Ring tempts you (CR 701.54): how many times, and the current Ring-bearer's object id.
var ring_level: int = 0
var ring_bearer: int = 0
## Epic (CR 702.50): this player can't cast spells for the rest of the game.
var epic_locked: bool = false
## The spells with epic they've resolved (StackEntry), copied at each of their upkeeps.
var epic_spells: Array = []
## Life gained / lost this turn (spectacle, "if you gained life this turn").
var life_gained_this_turn: int = 0
var life_lost_this_turn: int = 0
## The turn this player was last dealt noncombat damage (-1 = never).
var noncombat_damaged_turn: int = -1
## The city's blessing (CR 702.131): once you control ten permanents (checked by ascend) you have it for the rest of the game.
var citys_blessing: bool = false
## How many turns this player has taken ("you can't cast ~ during your first, second, or third turns").
var turns_taken: int = 0
## Storied (CR 702.195): enduring story.
var enduring_story: bool = false
## Freerunning (CR 702.173): your commander dealt combat damage to a player this turn.
var commander_hit_this_turn: bool = false
## This player attacked with a creature this turn (raid), and how many permanents left the battlefield under their control (revolt).
var attacked_this_turn: bool = false
var permanents_left_this_turn: int = 0
## Descend (CR 701.58): a permanent card was put into this player's graveyard this turn ("if you descended this turn").
var descended_this_turn: bool = false
## The turn this player last committed a crime (CR 700.13), and last had a card leave their graveyard.
var crime_turn: int = -1
var graveyard_left_turn: int = -1
## Type lines of the permanents this player sacrificed this turn.
var sacrificed_this_turn: Array = []
## Total mana spent to cast spells this turn ("Whenever you expend 4": your fourth total mana this turn).
var mana_spent_spells_turn: int = 0
