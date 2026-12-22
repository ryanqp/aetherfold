class_name ContinuousEffect
extends RefCounted

## Layer 7c modifiers. Empty object_ids and empty query means "every object" (older pumps).
var power: int = 0
var toughness: int = 0
var until_eot: bool = true
## "Until your next turn" (CR 611.2b): the player whose next turn ends it, as that turn begins (until_eot is false); -1 for none.
var until_turn_of: int = -1
var query: Dictionary = {}
var controller_id: int = 0
var source_id: int = 0
var object_ids: Array = []
var timestamp: int = 0
## Layer 4: replace creature subtypes. Empty means "do not touch types".
var set_subtypes: PackedStringArray = PackedStringArray()
## Layer 7b. Flags distinguish "set to 0" from "do not set".
var sets_power: bool = false
var set_power: int = 0
var sets_toughness: bool = false
var set_toughness: int = 0
## Layer 6.
var add_keywords: PackedStringArray = PackedStringArray()
## Layer 6: keywords lost ("Target creature loses flying until end of turn"), in timestamp order with the grants (CR 613.7).
var remove_keywords: PackedStringArray = PackedStringArray()
var gain_ability_ids: Array = []

## Layer 4: card types added (a crewed Vehicle becomes an artifact creature).
var add_types: PackedStringArray = PackedStringArray()
## Layer 4: subtypes added to the ones it has ("becomes a 3/3 Elemental creature ... It's still a land.").
var add_subtypes: PackedStringArray = PackedStringArray()
## Abilities (Ability objects) the affected permanents gain (backup, "gains '...'").
var add_abilities: Array = []
## Layer 6: "Target creature loses all abilities until end of turn." (CR 613.1f): printed and earlier-granted abilities are
## gone; abilities and keywords granted by later effects (a later timestamp) still apply (CR 613.7).
var lose_all: bool = false
