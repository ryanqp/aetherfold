class_name Ability
extends Resource

var ability_id: StringName = &""
var kind: StringName = &"SPELL"
var costs: Array = []
var targets: Array = []
var effects: Array = []
var trigger: Dictionary = {}
var replacement: Dictionary = {}
var restrictions: Array = []
var text: String = ""
var unparsed: bool = false
## Printed on the card but not active until a continuous effect grants it (CR 113.3d / 611.2c).
var granted: bool = false
## STATIC abilities: what they change while the permanent is on the battlefield (see LayerManager).
var static_spec: Dictionary = {}
## A triggered ability that lasts for a while and watches one permanent ("Whenever that creature deals combat damage this turn, ..."):
## {controller}: whose it is, whoever controls the permanent (CR 603.7d).
var watch: Dictionary = {}


## A static ability that says `key`, while what it depends on ("as long as you control an artifact") holds for `src`.
func speaks(src: GameObject, key: String) -> bool:
	return static_spec.has(key) and stands(src)


func stands(src: GameObject) -> bool:
	var cond: Variant = static_spec.get("condition")
	if src == null or src.game == null or not (cond is Dictionary) or (cond as Dictionary).is_empty():
		return true
	var gs: GameState = src.game.get_ref() as GameState
	return gs == null or gs.layers == null or gs.layers.condition_met(gs, src, cond)


func is_mana() -> bool:
	return kind == &"MANA" and not unparsed


func is_activated() -> bool:
	return kind == &"ACTIVATED" and not unparsed


func has_sacrifice_cost() -> bool:
	return _has_cost(&"SACRIFICE_SELF")


func has_tap_cost() -> bool:
	return _has_cost(&"TAP")


func has_untap_cost() -> bool:
	return _has_cost(&"UNTAP")


## CR 302.6: summoning sickness stops {T} and {Q} in the activation cost, not the ability as a whole.
func uses_tap_symbol_cost() -> bool:
	return has_tap_cost() or has_untap_cost()


func _has_cost(kind: StringName) -> bool:
	for c in costs:
		if c is AbilityCost and (c as AbilityCost).kind == kind:
			return true
	return false
