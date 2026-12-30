extends RefCounted

## Bands (CR 702.22). As attackers are declared, creatures with banding and up to one without it may attack together as a band; so may creatures
## of a quality when one of them has "bands with other [quality]". They attack the same player, planeswalker or battle, a creature that
## blocks one of them blocks them all, and they stay a band for the whole combat, whatever happens to their abilities (702.22f).
## The bands of a combat are CombatState.bands: lists of object ids. A person says which creatures attack as a band right after declaring
## them (effect FORM_BANDS), or with the attack (`extra.bands`); a bot's creatures with banding all go together.
## No class_name: preload it.

const WITH := "bands with other "
## What takes away every "bands with other" ability until end of turn (Shelkin Brownie, Tolaria); losing banding does too (702.22b).
const NONE_WITH := "No bands with other"


## The bands that are still attacking.
static func of(engine: RulesEngine, cs: CombatState) -> Array:
	var out: Array = []
	for band in cs.bands:
		var there := (band as Array).filter(func(i: int) -> bool:
			var o: GameObject = engine.state.objects.get(i)
			return cs.attacker_ids.has(i) and o != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD)
		if there.size() >= 2:
			out.append(there)
	return out


## The ids that creature is in a band with, itself left out.
static func mates(engine: RulesEngine, id: int) -> Array:
	if not (engine.state.combat is CombatState):
		return []
	for band in of(engine, engine.state.combat as CombatState):
		if (band as Array).has(id):
			return (band as Array).filter(func(i: int) -> bool: return i != id)
	return []


## The qualities of its "bands with other [quality]" abilities, as queries.
static func others(engine: RulesEngine, o: GameObject) -> Array:
	var out: Array = []
	var words: Array = Array(engine.layers.snapshot(engine.state, o, "kw").get("keywords", PackedStringArray()))
	if words.has(NONE_WITH):
		return out
	for w in words:
		var q := quality(str(w))
		if not q.is_empty():
			out.append(q)
	return out


## "Bands with other legendary creatures" -> a query; {} for any other keyword, or a quality that isn't understood.
static func quality(word: String) -> Dictionary:
	if not word.to_lower().begins_with(WITH):
		return {}
	var of_what := word.substr(WITH.length()).trim_suffix(".")
	var named := RegEx.create_from_string("(?i)^creatures named (.+)$").search(of_what)
	if named != null:
		return {"type": "creature", "name": named.get_string(1).to_lower()}
	## ("bands with other Dinosaurs")
	var kin := SubtypeDb.canonical(of_what.trim_suffix("s"))
	if kin != "":
		return {"type": "creature", "subtype": kin}
	var q := OracleIr.new()._group_query(of_what)
	return q if not q.is_empty() and OracleIr.words_known(q) else {}


## Whether these creatures could be one band.
static func fits(engine: RulesEngine, ids: Array) -> bool:
	if ids.size() < 2:
		return false
	var all := ids.map(func(i: int) -> GameObject: return engine.state.objects.get(i))
	var without := all.filter(func(o: GameObject) -> bool: return not engine.has_keyword(o, "Banding"))
	if without.size() <= 1:
		return true
	for o in all:
		for q in others(engine, o):
			if all.all(func(m: GameObject) -> bool: return Query._matches(m, o, q)):
				return true
	return false


## The attackers sorted by what they attack: only creatures in the same list can be a band (702.22c).
static func _sides(cs: CombatState) -> Array:
	var by := {}
	for aid in cs.attacker_ids:
		(by.get_or_add([int(cs.defenders.get(aid, cs.defending_player_id)), int(cs.attacked.get(aid, 0))], []) as Array).append(int(aid))
	return by.values()


## The attackers that could still join a band with another one that isn't in one yet.
static func unbanded(engine: RulesEngine, cs: CombatState) -> Array:
	var taken: Array = []
	for band in cs.bands:
		taken.append_array(band)
	var out: Array = []
	for side in _sides(cs):
		var left := (side as Array).filter(func(i: int) -> bool: return not taken.has(i))
		for i in left:
			if left.any(func(j: int) -> bool: return i != j and fits(engine, [i, j])):
				out.append(i)
	return out


## Attackers have just been declared. False while the attacking player still has to say what the bands are.
static func declared(engine: RulesEngine, pid: int, extra: Dictionary) -> bool:
	var cs := engine.state.combat as CombatState
	cs.bands.clear()
	if extra.get("bands") is Array:
		for band in extra["bands"]:
			add(engine, cs, (band as Array).map(func(i: Variant) -> int: return int(i)))
		return true
	if engine.interactive_seats.has(pid):
		return unbanded(engine, cs).is_empty()
	for side in _sides(cs):
		add(engine, cs, (side as Array).filter(func(i: int) -> bool: return engine.has_keyword(engine.state.objects.get(i), "Banding")))
	return true


## Makes that band if it's one that may be: attackers of the same player or permanent, in no other band. Whether it did.
static func add(engine: RulesEngine, cs: CombatState, ids: Array) -> bool:
	if not fits(engine, ids) or not _sides(cs).any(func(side: Array) -> bool: return ids.all(func(i: int) -> bool: return side.has(i))) \
			or cs.bands.any(func(b: Array) -> bool: return ids.any(func(i: int) -> bool: return b.has(i))):
		return false
	cs.bands.append(ids.duplicate())
	return true


## A creature that blocks one of a band blocks all of them (702.22h).
static func share_blocks(engine: RulesEngine, cs: CombatState, blocks: Dictionary) -> void:
	for band in of(engine, cs):
		var on: Array = []
		for i in band:
			for b in blocks.get(i, []):
				if not on.has(int(b)):
					on.append(int(b))
		if not on.is_empty():
			for i in band:
				blocks[i] = on.duplicate()


## Whether the player whose creatures these are, and not the one who controls the creature they fight, says how its damage is divided among
## them: one has banding, or "bands with other [quality]" next to another one of that quality (702.22j, 702.22k).
static func divides(engine: RulesEngine, them: Array) -> bool:
	for o in them:
		if engine.has_keyword(o, "Banding"):
			return true
		for q in others(engine, o):
			if Query._matches(o, o, q) and them.any(func(m: GameObject) -> bool: return m != o and Query._matches(m, o, q)):
				return true
	return false
