class_name AbilityCost
extends Resource

## One cost on an ability. `{T}` is TAP; mana strings live on MANA / ADDITIONAL_MANA.

var kind: StringName = &"MANA"
var mana: String = ""
var from: StringName = &""
## A PART cost (engine/costs/ability_costs.gd): {"kind": "sacrifice", "n": "X", "query": {...}, "text": "sacrifice x lands"}.
var part: Dictionary = {}
