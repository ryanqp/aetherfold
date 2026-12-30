class_name StackEntry
extends RefCounted

enum Kind { SPELL, ACTIVATED, TRIGGERED }

var stack_id: int = 0
var kind: int = Kind.SPELL
var object_id: int = 0
var source_id: int = 0
var controller_id: int = 0
var ability_id: StringName = &""
var targets: Array = []
## What each of them had to be (the slot dictionaries, in the same order), to check them again as this resolves (CR 608.2b).
## Empty for entries whose targets are chosen as they resolve.
var target_slots: Array = []
var effects: Array = []
var cursor: int = 0
## What an "if" several effects in a row share came out as, by effect index: it's asked once (AbilityExecutor._cond_in_run).
var asked_if: Dictionary = {}
var choices: Dictionary = {}
## What set a trigger off: {object_id, amount, power, toughness, player_id}. Read by value expressions.
var ctx: Dictionary = {}
