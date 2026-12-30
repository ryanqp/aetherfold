class_name GameState
extends RefCounted

const STACK_IDS_FROM := 500001

var rules: FormatRules
## The engine's LayerManager, for Query: what a permanent is right now (CR 613). null in a bare state (then the printed card counts).
var layers: LayerManager = null
var players: Array[PlayerState] = []
var objects: Dictionary = {}
var next_object_id: int = 1
## Spells and abilities on the stack are numbered well above the cards (whose numbers start at 1), so a targeted spell is never taken for
## the card with the same number.
var next_stack_id: int = STACK_IDS_FROM
var next_timestamp: int = 1
var turn_number: int = 1
## Set by "End the turn" (Time Stop): the engine jumps to the cleanup step as soon as the spell has finished resolving.
var end_turn_requested: bool = false
var end_combat_requested: bool = false
## Players controlled by others now, and from their next turn on (CR 723; engine/turn/puppets.gd).
var puppets: Array = []
var puppet_orders: Array = []
## While an opponent of Opposition Agent's controller searches their library: {who, by, source}.
var found_by: Dictionary = {}
## Shaman's Trance: player -> the turn in which every graveyard is theirs to play from (RulesEngine.yard_is).
var yards_mine: Dictionary = {}
## The stack ids below this one have been told of ("whenever a spell or ability is put onto the stack", GannetEffects.tell_stack).
var stack_told: int = 0
## The turn in which creatures block in piles, at random (Camouflage).
var camouflage: int = -1
## Who may take the damage creatures would be dealt this turn (Blood of the Martyr): [{pid, turn}], and the creatures they take it for in the
## damage being dealt now: object id -> player.
var martyrs: Array = []
var martyred: Dictionary = {}
## "Restart the game" (CR 727): {by, cards}: done as soon as what says so has resolved (GannetEffects.restart). In the new game: {by, ids}, what
## is put onto the battlefield before its first turn (GannetEffects.begin).
var restart: Dictionary = {}
var restart_put: Dictionary = {}
## The permanents that have the name of every nonlegendary creature card (GannetEffects, Query.goes_by): object id -> true.
var all_names: Dictionary = {}
## Who paid some of a spell's cost for its caster (assist): spell's object id -> player.
var helpers: Dictionary = {}
## Extra turns (CR 500.7), next one first: [{pid, lose}]; "lose" ends that player's game at the end step of that turn.
var extra_turns: Array = []
var lose_at_end_turn: int = -1
## Additional phases (CR 500.8): [{end_step, phases: ["COMBAT", "MAIN"]}] waiting for the phase that ends with `end_step` to end;
## step_queue is the steps still to come before the normal order resumes. combats_this_turn counts beginning of combat steps.
var pending_phases: Array = []
var step_queue: Array = []
## Draws that are something else this turn, made by an effect (DrawRules.make).
var draw_rules: Array = []
## The card whose cycling ability is drawing right now (DrawRules, `cycled`).
var cycling_card: GameObject = null
## What the additional combat phase going on says of itself: {only, begin} (TurnRules.steps_of); {} for any other.
var combat_note: Dictionary = {}
## Whose normal turn came last, while extra turns are taken (CR 500.7): the turns go on from there. -1 when the last turn was a normal one.
var turn_from: int = -1
## Whether this turn is an extra one ("can't attack during extra turns").
var extra_turn_now: bool = false
var combats_this_turn: int = 0
var end_steps_this_turn: int = 0
## Game-wide effects for one turn, as {name: turn_number} ("Damage can't be prevented this turn": no_prevention).
var turn_marks: Dictionary = {}
## "If a creature would die this turn, exile it instead.": [{rule, src, turn}] (InsteadRules)
var goes_instead: Array = []
## Auras that entered without being cast and still have to be put on something (attach_effects.gd), and what the effect being carried out
## says cards enter attached to: one permanent or player, or any that matches a query. entering_face_down: the next card to enter does so
## face down (manifest, cloak). resolving: a spell or ability is being carried out.
var homeless: Array = []
var entering_host: int = 0
var entering_among: Dictionary = {}
var entering_face_down: bool = false
## While an effect puts things onto the battlefield face down, what they look like there: {type_line, p, t} ("They're 2/2 Cyberman artifact
## creatures."); {} the rest of the time.
var entering_down: Dictionary = {}
var resolving: int = 0
## Who controls the spell or ability resolving now, whoever is acting in it; -1 between them ("Spells and abilities your opponents control can't
## cause you to sacrifice permanents.").
var forced_by: int = -1
## The rules engine this game runs on (for Query limits: "with mana value X or less" needs an amount worked out).
var engine: WeakRef = null
## Everything declared as an attacker this turn: [{id, controller, defender}] (Search Party Captain, Witchstalker Frenzy).
var attacks_this_turn: Array = []
## Every block declared this turn: [{attacker, blocker, combat}], the creatures themselves and which combat it was (Query `fought`:
## "that blocked or was blocked by a Zombie this turn").
var blocks_this_turn: Array = []
## Every permanent that entered this turn: {obj, controller} ("if an artifact entered the battlefield under your control this turn").
## The permanent entering right now, while what it enters with is worked out: it isn't on the battlefield yet for a count (0: none).
var entering_id: int = 0
var entered_this_turn: Array = []
## CR 724: the player who is the monarch (draws at their end step), -1 for none.
var monarch_id: int = -1
## Who was the monarch as this turn began.
var monarch_was: int = -1
## player id -> the turn they can't become the monarch ("You can't become the monarch this turn.")
var no_monarch: Dictionary = {}
var active_player_id: int = 0
var priority_player_id: int = 0
var passed_since_action: Array[int] = []
var phase: int = EngineEnums.Phase.MAIN_1
var step: int = EngineEnums.Step.PRECOMBAT_MAIN
var land_played: Dictionary = {}
## Per player {turn, n}: land drops taken, for effects that allow more than one (CR 305.2).
## Progenitor's Icon: {pid, subtype, turn} grants of "the next spell of that type has flash".
var flash_grants: Array = []
var land_drops: Dictionary = {}
var stack = null
var zones = null
var combat = null
var effects: Array = []
var waiting_triggers: Array = []
var mode: int = EngineEnums.EngineMode.GIVING_PRIORITY
var awaiting: Dictionary = {}
var rng: RngStream
var rng_seed: int = 1
var ended: bool = false
var winners: Array[int] = []
var log: GameLog
var replacement = null
var pending_decision = null
## The active player must draw for the turn before the turn can go on (manual draw seats only).
var draw_pending: bool = false
## Spells cast in the previous turn: in all, and the most by one player (the older werewolves: "if no spells were cast last
## turn" / "if a player cast two or more spells last turn").
var spells_last_turn_total: int = 0
var spells_last_turn_most: int = 0
## Permanents that exiled cards "until it leaves the battlefield": source object id -> exiled object ids.
var exile_links: Dictionary = {}
## Rebound (CR 702.88): cards exiled to be cast again at their owner's next upkeep: {owner, object_id, turn}.
var rebound_queue: Array = []
## Emblems (CR 114) players have: {player_id, text}. Their rules live in `effects` (continuous, never ending).
var emblems: Array = []
## "Whenever a creature dies this turn, ...", "Until your next turn, whenever ..." (CR 603.7): objects with that ability, kept beside the
## emblems until it ends: {object_id, eot, until_turn_of, text}.
var watches: Array = []


func _init() -> void:
	rules = FormatRules.commander_4p()
	rng = RngStream.new()
	log = GameLog.new()
## Day and night (CR 726): "" before it has ever been day or night, then "day" or "night".
var day_night: String = ""
## The initiative (CR 725): the player who has it (-1 = nobody).
var initiative_id: int = -1
## Permanents put into a graveyard from the battlefield this turn (gravestorm).
var died_this_turn: int = 0
## The event log's number as this turn began: what came after it happened this turn (TurnLog).
var turn_seq: int = 0
## [turn, player]: tokens the others would create that turn come under this player's control instead (ZoneManager.create).
var token_thief: Array = []
## What entered the battlefield in the turn before this one (as entered_this_turn).
var entered_last_turn: Array = []
## Counts the times combat damage was dealt (first strike and regular damage are two, CR 510.4), so that "whenever one or more creatures
## you control deal combat damage to a player" triggers once for each.
var combat_damage_batch: int = 0
## One number for all the damage dealt at the same time: a combat damage step, or one effect ("the next time ... would deal damage").
var damage_event: int = 0
var damage_events: int = 0
## What the shields that stopped damage do about it (Shields.flush), and whether that has to wait for more of the same damage event.
var after_damage: Array = []
var holding_damage: int = 0
var shield_ids: int = 0


func next_damage_event() -> void:
	damage_events += 1
	damage_event = damage_events
## What each object that changed zones this turn was as it left: old object id -> CardDefinition (last known information, CR 603.10a and
## 608.2h). A copy of "that creature" is still a copy of it when it's gone.
var left_defs: Dictionary = {}
## The spells cast this turn: stack id -> StackEntry. "Copy that spell" (and storm) still copies one that was countered meanwhile
## (last known information, CR 707.10 / 608.2h).
var cast_entries: Dictionary = {}
## Who gained control of what (engine/layers/holding.gd): the effects still running, {oid, to, ts, eot, lasts}, and for each permanent
## they're about the player who controls it without them.
var control: Array = []
var home: Dictionary = {}
## "Sacrifice it when you lose control of ~.": {lasts, oid, act, pid, src}, waiting for that duration to be over.
var when_over: Array = []
## Left or right (Teyo): {way: 1 | -1, by, turns}, who can be attacked until `by`'s next turn. {turn, hue}: the only color lands make this turn.
## [{pid, turn, query}]: the next such spell cast from that hand goes back there (RobinEffects).
var one_way: Dictionary = {}
## The permanents that were untapped as this turn began (Rasputin Dreamweaver).
var began_untapped: Array = []
## "This turn and next turn, creatures can't attack, and players and permanents can't be the targets of spells or activated abilities." (Peace
## Talks): the turn it was said in, -9 = never.
var hush: int = -9
## Cards just put into a graveyard that a person may put on top of the library instead (Pulmonic Sliver, Library of Leng): [{id, pid, ev (the
## event that told it), old, creature, descended}]. Nobody is told where they went until it's settled (RulesEngine._choosing_where).
var diverted: Array = []
## Permanents that take their text from the top card of a graveyard (Volrath's Shapeshifter), and objects whose color words were changed (Swirl
## the Mists): ids, kept by MerlinEffects.shapes.
var shifters: Array = []
var swirled: Dictionary = {}
## The mana values of the cards put into exile this turn: [{turn, id (of the exiled card), mv}], for "note the mana value of each card".
var exiled_mvs: Array = []
var plain_hue: Dictionary = {}
var rebuys: Array = []
## Who takes the creatures that would enter under somebody else's control this turn: {pid, turn} (MerlinEffects)
var takers: Array = []
## Who may tap lands they don't control for mana this turn: {pid, turn} (Piracy; RulesEngine.taps_foreign)
var pirates: Array = []
## player -> the two colors circled on their Cryptic Spires (RulesEngine.circled)
var circled: Dictionary = {}
## Phased-out permanents that can't phase in while `src` is on the battlefield (and `pid` controls it, unless -1): {oid, src, pid} (Holding)
var held_out: Array = []
## Cards exiled until an opponent of `pid` becomes the monarch: {card, pid} (FarEffects)
var till_monarch: Array = []

## Cards cast from exile, by the object id they had there: "until ~ is cast from exile" (Lasting).
var cast_from_exile: Dictionary = {}
## Delayed effects ("sacrifice it at the beginning of the next end step"): {step, whose, turn, step_index, controller, object_id, action}.
var delayed: Array = []
## Damage prevention shields ("prevent the next 3 damage that would be dealt to any target this turn"): {to, player_id, object_id, combat_only, n (-1 = all)}.
var prevention: Array = []
## What a shield that prevents X in all has already used for one source: {"key:source id": [damage_event, how much]}.
var shared_prevention: Dictionary = {}
## "You may play an additional land this turn": {turn, n} per player.
var extra_land_once: Dictionary = {}
## Creatures put into a graveyard from the battlefield this turn (morbid).
var creatures_died_this_turn: int = 0
## What was put into a graveyard from the battlefield this turn: {obj (as it was), controller}.
var deaths_this_turn: Array = []
## A land is being played right now ("... enters without being played").
var playing_land: bool = false
## What has happened this turn, by event name (engine/triggers/events.gd), and the spells and abilities being carried out now, the innermost
## last.
var told: Dictionary = {}
var acting: Array = []
## How many times each ability resolved this turn: "source id:ability id" -> count.
var resolved_this_turn: Dictionary = {}
## Delayed "return it when it dies or is exiled" for earthbent lands: object ids.
var earthbent: Array = []
## Firebending mana a player keeps until end of combat: player id -> amount of {R}.
var combat_mana: Dictionary = {}
## Mana a player keeps until end of turn ("you don't lose this mana as steps and phases end"): player id -> {w, u, b, r, g, colorless}.
var turn_mana: Dictionary = {}
## "When you next cast an instant or sorcery spell this turn, copy that spell." (Chandra, the Firebrand): {pid, turn, types, times,
## mv_max} waiting for that spell (TriggerManager.on_spell_cast).
var next_spell_copies: Array = []
## "Spells you cast this turn cost {1} less to cast": {spec, by, pids, source, once, until} (CostChanges)
var turn_costs: Array = []
## the number of the last ZoneCasts permission an effect gave
var zone_play_n: int = 0
## Counters put on permanents this turn: {obj, name, n, controller} (TurnLog)
var counters_this_turn: Array = []
## "Target player can't cast spells this turn", "Until your next turn, ...": bans that effects set (Bans).
var bans: Array = []
## "During target player's next turn, creatures that player controls attack you if able." (TailEffects ORDER): {who, turns, rule, ids?}.
var orders: Array = []
## "for as long as that creature's power remains less than or equal to ~'s power": "source:creature" -> false once it was greater (Lasting LEASH)
var leashes: Dictionary = {}
## Damage to these players and their permanents is doubled: [{pid, by, turns}] until the next turn of `by` (DamageMods)
var hurt_more: Array = []
## What was destroyed "at end of combat": [object id, turn]
var felled: Array = []
## Players only some creatures can attack until their next turn: pid -> the turn count it holds for (SwiftEffects SANCTUARY)
var sanctuaries: Dictionary = {}
## Who chooses how creatures block (CR 509.1, "you choose which creatures block this turn and how"): {pid, turn, combat (0 the whole turn)}, the
## last one counts.
var block_bosses: Array = []
## Whether some land has been told to make colorless mana instead of white (its mark "pale", for as long as it's that land; Quarum Trench Gnomes)
var pale_lands: bool = false
## The source of damage that counts as colorless while it's being dealt (RulesEngine._as_pale), 0 when there's none.
var pale_source: int = 0
## 1, or -1 once the game's turn order has been reversed (Aeon Engine).
var turn_way: int = 1
## The spells and abilities that made somebody guess or sort things into piles: stack id -> the turn (SwiftEffects)
var pile_makers: Dictionary = {}
## While an effect makes tokens: the seat whose tokens are something else instead -> what they are (SwiftEffects.swap_tokens)
var token_swap: Dictionary = {}
## What happens once a certain permanent leaves: [{gone, dies, by, source, ids, to}] ("Exile those tokens when ~ leaves the battlefield.", WrenEffects.left)
var ties: Array = []
## "The next time one or more creatures or planeswalkers enter this turn, they enter as copies of ...": {model, turn, batch} (WrenEffects.mirrored)
var mirror_next: Dictionary = {}
## Which effect copied which spell last (Twinning Staff adds one copy for each such effect, PreconEffects._one_more_copy)
var copied_by: String = ""
## The turn in which creatures that would enter from exile are shuffled into libraries instead (ZoneManager.move)
var no_blink_turn: int = -1
## A permanent is being destroyed by an effect right now (its zone change says so)
var destroying: bool = false
## One number for everything that changes zones at the same time: an instruction of a spell or ability, one look at the state-based actions.
var move_group: int = 0
## The spell most recently cast, and in which turn.
## How many creature spells were cast in this game ("until a player casts a creature spell", Lasting).
var creature_casts: int = 0
## Spells cast this game by anybody; a spell's mark "cast_no" is its number ("spells cast before that spell this turn")
var casts_ever: int = 0
var last_cast: GameObject = null
var last_cast_turn: int = -1
## The turn in which a creature that wasn't cast is exiled instead of entering ("Until end of turn, if a creature would enter ...").
var uncast_exiled_turn: int = -1
var uncast_cards_turn: int = -1
## "The next time you would lose the game this turn, instead ...": {pid, turn, draw, life} (EdgeEffects.reprieved)
var reprieves: Array = []
## A sticker was put on something this game (engine/keywords/fair.gd); `sticker_loans`: which ability stickers are lent to which permanents now.
var stickered: bool = false
var sticker_loans: String = ""
## "The next time target player would roll one or more dice this turn, instead they roll that many dice plus one, then you choose one of those rolls
## to ignore." (DiceEffects SPARE_DIE): the player -> who chooses, each time it was said.
var spare_dice: Dictionary = {}
## "You gain hexproof until your next turn", "Until your next turn, your life total can't change" (PlayerWards).
var player_wards: Array = []
## "You have no maximum hand size for the rest of the game." (Sea Gate Restoration), "Your maximum hand size is reduced by three for the
## rest of the game.": {pid, set or add, until, turns}.
var hand_limits: Array = []
## "The next spell you cast this turn has cascade": {pid, turn, spell, texts} waiting for that spell (LentKeywords).
var next_spell_kw: Array = []
## "Spells you control can't be countered this turn" / "The next creature spell you cast this turn can't be countered": {pid, turn,
## filter, next} (RulesEngine.cant_be_countered).
var uncounterable: Array = []
