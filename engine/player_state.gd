class_name PlayerState
extends RefCounted

var player_id: int = 0
var name: String = ""
## (an effect can hold it where it is: "Your life total can't change.", PlayerWards)
var life: int = 40:
	set(v):
		if v == life or not _held("life" if v > life else "less life"):
			life = v if v > 0 or v >= life else _caught(v)
var mana = null
## The game this player is in (weak), to ask what holds their life total or keeps counters off them.
var game: WeakRef = null
var commander_ids: Array[int] = []
var commander_cast_count: Dictionary = {}
var commander_damage_from: Dictionary = {}
var lost: bool = false
## CR 704.5c: ten or more poison counters lose the game (infect, toxic).
var poison: int = 0:
	set(v):
		if v <= poison or not _held("poison"):
			poison = v
## Rad counters (CR 728): at the beginning of the player's precombat main phase they mill that many cards.
var rad: int = 0:
	set(v):
		if v <= rad or not _held("rad"):
			rad = v
## Energy counters (CR 107.14): gained by "you get {E}", paid as a cost.
var energy: int = 0:
	set(v):
		if v <= energy or not _held("energy"):
			energy = v


## "If your life total would be reduced to 0 or less, instead ..." (Enduring Angel): what it is then.
func _caught(v: int) -> int:
	var st: Variant = game.get_ref() if game != null else null
	var eng: Variant = st.engine.get_ref() if st != null and st.engine != null else null
	return int(eng.caught_at_zero(player_id, v)) if eng != null else v


func _held(what: String) -> bool:
	var st: Variant = game.get_ref() if game != null else null
	var eng: Variant = st.engine.get_ref() if st != null and st.engine != null else null
	return eng != null and bool(eng.player_held(player_id, what))


## Paying life takes having that much and being able to lose it (CR 119.4, 119.8).
func can_pay(n: int) -> bool:
	return n <= 0 or (life >= n and not _held("less life"))


## The table's own corrections, whatever the cards say.
func force(what: String, v: int) -> void:
	var was := game
	game = null
	set(what, v)
	game = was


## Energy paid (CR 107.14); "if you've paid or lost four or more {E} this turn" asks how much.
func spend_energy(n: int) -> void:
	var gone := mini(n, energy)
	energy -= gone
	turn_facts["energy_spent"] = int(turn_facts.get("energy_spent", 0)) + gone


## Experience counters (Commander 2015): "you get an experience counter", counted by the commanders that give them.
var experience: int = 0:
	set(v):
		if v <= experience or not _held("experience"):
			experience = v
var mulligan_count: int = 0
## Damage dealt to this player this turn (bloodthirst, prowl).
var damaged_this_turn: bool = false
var damage_this_turn: int = 0
## Types and subtypes of creatures this player controls that dealt combat damage to a player this turn (prowl).
var combat_damagers_types: Array = []
var draws_this_turn: int = 0
## They would have drawn from an empty library since state-based actions were last checked (CR 704.5b).
var drew_from_empty := false
## The turn they can't search libraries in (Shadow of Doubt).
var no_search_turn: int = -1
## Whether the first card of this turn's own draw step was drawn (Orcish Bowmasters).
var drew_in_draw_step := false
## Turns this player will skip ("You skip your next turn.", CR 500.7): the next ones they would take are passed over.
var turns_to_skip: int = 0
## Steps and phases this player will skip, and what doesn't untap during their next untap step (see TurnRules).
var skips: Array = []
var no_untap: Array = []
## Nonland permanents that entered the battlefield under this player's control this turn (celebration).
var nonland_entered_this_turn: int = 0
## The creatures that dealt this player damage this turn (object ids), and how many cards were put into their graveyard this turn.
var hurt_by_turn: Array = []
## The object ids of what dealt combat damage to this player this turn.
var struck_by_turn: Array = []
## The creature types of each creature that dealt combat damage to this player this turn ({object id: [types]}).
var struck_kinds: Dictionary = {}
## The names of the creatures that ever dealt combat damage to this player ({name in lower case: true}).
var bitten_by: Dictionary = {}
## How many untapped lands they controlled as this turn began, and how many extra turns they've begun this game.
var untapped_lands_at_start: int = 0
var extra_turns_begun: int = 0
## Who the contract counter on this player is owed to (Miss Highwater), -1 without one.
var contract_by: int = -1
## Everything that has ever dealt damage to them this game (object ids), and how many cards they had in hand as this turn began.
var ever_struck_by: Dictionary = {}
var hand_as_turn_began: int = 0
var graveyard_cards_turn: int = 0
## Spells this player cast this turn: one Array of lower-case types per spell ("first noncreature spell each turn").
var spells_this_turn: Array = []
## The spells themselves, as they were cast this turn (the same order): "your first instant or sorcery spell from your graveyard each turn".
var spells_cast: Array = []
## How many spells they have cast this game
var cast_this_game: int = 0
## Names in lower case -> how often this player cast / cycled a card called that this game ("if you've cast another spell named ~ this game")
var cast_names: Dictionary = {}
var cycled_names: Dictionary = {}
## Other things counted this turn, by name: "discarded" (cards), "tokens" (created under their control), "scried" (scry or surveil),
## "loyalty" (loyalty abilities activated).
var turn_facts: Dictionary = {}
## The last card this player drew: [turn, object id].
var last_drawn: Array = [0, 0]
## Attractions and stickers (engine/keywords/fair.gd). What the deck list names, then the piles made from it the first time they're needed: the face-down
## Attraction deck (CardDefinitions, the top one first), the junkyard, tickets ({TK}), and the stickers of the three sheets used this game.
var attraction_names: Array = []
## The companion waiting outside the game (CR 702.139): its object id, 0 without one or once it's in hand. It is in no zone (zone -1).
var companion: int = 0
var attraction_deck: Array = []
var attractions_ready: bool = false
var junkyard: Array = []
var tickets: int = 0
var sheet_names: Array = []
var stickers: Array = []
var stickers_ready: bool = false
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
var life_as_turn_began: int = 0
var life_lost_last_turn: int = 0
## Cards in the starting deck, the commander included.
var deck_began: int = 0
## Whether they neither cast a spell nor put a nontoken permanent onto the battlefield during their last turn (Arboria), and the last turn they
## put one there.
var idle_last_turn: bool = false
var put_permanent_turn: int = -1
## The turn this player was last dealt combat damage (-1 = never).
var combat_damaged_turn: int = -1
## The turn this player was last dealt noncombat damage (-1 = never).
var noncombat_damaged_turn: int = -1
## The city's blessing (CR 702.131): once you control ten permanents (checked by ascend) you have it for the rest of the game.
var citys_blessing: bool = false
## How many turns this player has taken ("you can't cast ~ during your first, second, or third turns").
var turns_taken: int = 0
## How many combat phases this player has had ("that ~ didn't attack during your last combat").
var combats: int = 0
## The number of the turn that was this player's last one to end (-1: none has yet).
var last_turn_ended: int = -1
## Who attacked this player, and in which turn (the last one): {player id: turn number}.
var attacked_by: Dictionary = {}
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
## "Until end of turn, you may cast creature spells from your graveyard": [{n, spec, source, used}] (ZoneCasts), gone as the turn ends
var zone_plays: Array = []
## Type lines of the permanents this player sacrificed this turn.
var sacrificed_this_turn: Array = []
## Total mana spent to cast spells this turn ("Whenever you expend 4": your fourth total mana this turn).
var mana_spent_spells_turn: int = 0
