class_name Zone
extends RefCounted

var zone_id: int = EngineEnums.ZoneId.LIBRARY
var owner_id: int = 0
var ordered: bool = false
var object_ids: Array[int] = []
## The battlefield only: the emblems (CR 114). They aren't permanents, so they're not among object_ids, but their static and triggered
## abilities work just the same.
var emblem_ids: Array[int] = []


## What to look through for static and triggered abilities.
func sources() -> Array:
	return object_ids if emblem_ids.is_empty() else object_ids + emblem_ids


func size() -> int:
	return object_ids.size()


func is_empty() -> bool:
	return object_ids.is_empty()


func has(object_id: int) -> bool:
	return object_ids.has(object_id)
