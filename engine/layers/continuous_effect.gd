class_name ContinuousEffect
extends RefCounted

## Layer 7c modifiers. Empty object_ids and empty query means "every object" (older pumps).
var power: int = 0
var toughness: int = 0
var until_eot: bool = true
## "This combat": it ends as the combat phase does (until_eot is true too, for a turn that ends early).
var until_combat: bool = false
## "Until your next turn" (CR 611.2b): the player whose next turn ends it, as that turn begins (until_eot is false); -1 for none.
var until_turn_of: int = -1
## Any other duration, begun (engine/layers/lasting.gd: "for as long as ~ remains tapped"); until_eot is false then. Empty for none.
var lasts: Dictionary = {}
## "... until end of turn, or until any player rolls a 1, whichever comes first": that number; 0 for none.
var ends_on_roll: int = 0
## An ability of an ability sticker that another permanent has all the abilities of (Fair.relend).
var on_loan: bool = false
## Layers 4 and 5: other changes to types and colors (keys: engine/layers/type_changes.gd): "Target land becomes an Island until end of turn".
var change: Dictionary = {}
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
## An amount that goes on being counted while the effect lasts (null: `set_power` is all).
var live_power: Variant = null
var live_toughness: Variant = null
var sets_toughness: bool = false
var set_toughness: int = 0
## Layer 6.
var add_keywords: PackedStringArray = PackedStringArray()
## ("and can't have hexproof or shroud": gone for good while this lasts, whatever gives it later)
var never_keywords: PackedStringArray = PackedStringArray()
## Layer 6: keywords lost ("Target creature loses flying until end of turn"), in timestamp order with the grants (CR 613.7).
var remove_keywords: PackedStringArray = PackedStringArray()
var gain_ability_ids: Array = []

## Layer 4: card types added (a crewed Vehicle becomes an artifact creature).
var add_types: PackedStringArray = PackedStringArray()
## Layer 4: subtypes added to the ones it has ("becomes a 3/3 Elemental creature ... It's still a land.").
var add_subtypes: PackedStringArray = PackedStringArray()
## Layer 4: "becomes a 3/3 green Ape creature": these creature types instead of the ones it had, or next to them ("in addition to its
## other types"); only_types: add_types are its only card types ("It's still a land." isn't there, CR 205.1a).
var creature_types: PackedStringArray = PackedStringArray()
var keep_creature_types: bool = false
var only_types: bool = false
## Abilities (Ability objects) the affected permanents gain (backup, "gains '...'").
var add_abilities: Array = []
## Layer 6: "Target creature loses all abilities until end of turn." (CR 613.1f): printed and earlier-granted abilities are
## gone; abilities and keywords granted by later effects (a later timestamp) still apply (CR 613.7).
var lose_all: bool = false
