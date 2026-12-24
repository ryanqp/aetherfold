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
## Extra turns (CR 500.7), next one first: [{pid, lose}]; "lose" ends that player's game at the end step of that turn.
var extra_turns: Array = []
var lose_at_end_turn: int = -1
## Additional phases (CR 500.8): [{end_step, phases: ["COMBAT", "MAIN"]}] waiting for the phase that ends with `end_step` to end;
## step_queue is the steps still to come before the normal order resumes. combats_this_turn counts beginning of combat steps.
var pending_phases: Array = []
var step_queue: Array = []
var combats_this_turn: int = 0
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
var resolving: int = 0
## The rules engine this game runs on (for Query limits: "with mana value X or less" needs an amount worked out).
var engine: WeakRef = null
## Everything declared as an attacker this turn: [{id, controller, defender}] (Search Party Captain, Witchstalker Frenzy).
var attacks_this_turn: Array = []
## Every permanent that entered this turn: {obj, controller} ("if an artifact entered the battlefield under your control this turn").
## The permanent entering right now, while what it enters with is worked out: it isn't on the battlefield yet for a count (0: none).
var entering_id: int = 0
var entered_this_turn: Array = []
## CR 724: the player who is the monarch (draws at their end step), -1 for none.
var monarch_id: int = -1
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

## Cards cast from exile, by the object id they had there: "until ~ is cast from exile" (Lasting).
var cast_from_exile: Dictionary = {}
## Delayed effects ("sacrifice it at the beginning of the next end step"): {step, whose, turn, step_index, controller, object_id, action}.
var delayed: Array = []
## Damage prevention shields ("prevent the next 3 damage that would be dealt to any target this turn"): {to, player_id, object_id, combat_only, n (-1 = all)}.
var prevention: Array = []
## "You may play an additional land this turn": {turn, n} per player.
var extra_land_once: Dictionary = {}
## Creatures put into a graveyard from the battlefield this turn (morbid).
var creatures_died_this_turn: int = 0
## What was put into a graveyard from the battlefield this turn: {obj (as it was), controller}.
var deaths_this_turn: Array = []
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
## "Target player can't cast spells this turn", "Until your next turn, ...": bans that effects set (Bans).
var bans: Array = []
## "You have no maximum hand size for the rest of the game." (Sea Gate Restoration), "Your maximum hand size is reduced by three for the
## rest of the game.": {pid, set or add, until, turns}.
var hand_limits: Array = []
## "The next spell you cast this turn has cascade": {pid, turn, spell, texts} waiting for that spell (LentKeywords).
var next_spell_kw: Array = []
## "Spells you control can't be countered this turn" / "The next creature spell you cast this turn can't be countered": {pid, turn,
## filter, next} (RulesEngine.cant_be_countered).
var uncounterable: Array = []
