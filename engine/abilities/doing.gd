extends RefCounted
## What the files that carry out effects (SwiftEffects and the ones after it) all need: who and what an effect is about, asking a player to pick
## one or several cards, doing another effect as part of one. They extend this file.

const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND
const EX := EngineEnums.ZoneId.EXILE
const LIB := EngineEnums.ZoneId.LIBRARY
const CARD_TYPES := ["artifact", "battle", "creature", "enchantment", "land", "planeswalker", "instant", "sorcery", "kindred"]


static func _do(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, kind: String, params: Dictionary) -> void:
	var one := AbilityEffect.new()
	one.kind = StringName(kind)
	one.params = params
	ex._apply(engine, entry, source, one)


## Exiles the top cards of that player's library in the middle of another effect; the effects after it know them as "it" / "those cards".
static func _exile_tops(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, who: String, n: int) -> Array:
	var from := engine.state.next_object_id
	_do(ex, engine, entry, source, "EXILE_TOP", {"n": n, "who": who})
	var gone := _made_since(engine, from, EX)
	AbilityExecutor.PlayEffects._just(engine, entry, gone)
	return gone.map(func(id: int) -> GameObject: return engine.state.objects[id])


## The ids of what came to this zone since `from` was the next object id: the cards an effect run in the middle of another one moved.
## (The executor only counts them ("just_moved", "just_exiled") once the whole effect is done.)
static func _made_since(engine: RulesEngine, from: int, zone: int) -> Array:
	return range(from, engine.state.next_object_id).filter(func(id: int) -> bool:
		return engine.state.objects.has(id) and (engine.state.objects[id] as GameObject).zone == zone)


static func _options_of(ex: AbilityExecutor, engine: RulesEngine, list: Array) -> Array:
	return list.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id))


static func _target(engine: RulesEngine, entry: StackEntry, p: Dictionary, key: String = "target") -> GameObject:
	var i := int(p[key])
	return engine.state.objects.get(int(entry.targets[i])) if i >= 0 and i < entry.targets.size() else null


## The player in that target slot, -1 when there is none.
static func _seat(entry: StackEntry, p: Dictionary) -> int:
	var i := int(p["target"])
	return TargetingManager.decode_player(int(entry.targets[i])) if i >= 0 and i < entry.targets.size() else -1


static func _bf(engine: RulesEngine) -> Array:
	return _in(engine, BF, 0).filter(func(o: GameObject) -> bool: return not o.phased_out)


static func _in(engine: RulesEngine, zone: int, pid: int) -> Array:
	return Array(engine.state.zones.get_zone(zone, pid).object_ids).map(func(id: int) -> GameObject: return engine.state.objects.get(id)).filter(func(o: Variant) -> bool: return o != null)


static func _of(engine: RulesEngine, pid: int) -> Array:
	return _bf(engine).filter(func(o: GameObject) -> bool: return o.controller_id == pid)


static func _worth(engine: RulesEngine, o: GameObject) -> int:
	return int(engine.kw._value_of(o.object_id))


static func _like(o: GameObject, me: GameObject, q: Dictionary) -> bool:
	return Query._matches(o, me if me != null else o, q)


## Players in turn order from that one on.
static func _seats(engine: RulesEngine, from: int) -> Array:
	var n := engine.state.players.size()
	return range(n).map(func(i: int) -> int: return (from + i) % n).filter(func(i: int) -> bool: return not engine.state.players[i].lost)


## One of them, or null; `auto`: what a bot takes (null: the first). "paused" when the question is open.
static func _pick(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, link: String, prompt: String, list: Array, optional: bool, auto: GameObject = null) -> Variant:
	if list.is_empty():
		return null
	var ans := ex._ask(engine, entry, pid, link, prompt, _options_of(ex, engine, list), optional)
	if ans.s == "paused":
		return "paused"
	if ans.s == "picked":
		return engine.state.objects.get(int(ans.value))
	return (auto if auto != null else list[0]) if ans.s == "auto" else null


## Any number of them up to `most`, null when a question is open.
static func _pick_many(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, link: String, prompt: String, list: Array, most: int, must: bool = false) -> Variant:
	var got: Array = []
	while got.size() < most:
		var open := list.filter(func(o: GameObject) -> bool: return not got.has(o))
		if open.is_empty():
			break
		var one: Variant = _pick(ex, engine, entry, pid, "%s_%d" % [link, got.size()], "%s (%d chosen)" % [prompt, got.size()], open, not must)
		if one is String:
			return null
		if one == null:
			break
		got.append(one)
	return got


static func _best(engine: RulesEngine, list: Array, most: bool = true) -> GameObject:
	var out: GameObject = null
	for o in list:
		if out == null or (_worth(engine, o) > _worth(engine, out)) == most and _worth(engine, o) != _worth(engine, out):
			out = o
	return out


static func _ids(list: Array) -> Array:
	return list.map(func(o: GameObject) -> int: return o.object_id)


static func _creatures(engine: RulesEngine, pid: int) -> Array:
	return _of(engine, pid).filter(func(o: GameObject) -> bool: return engine.is_creature_now(o))


static func _tell(engine: RulesEngine, pid: int, text: String) -> void:
	engine.state.log.append(EngineEnums.EventType.NOTE, pid, {"text": text})


static func _named(ex: AbilityExecutor, engine: RulesEngine, list: Array) -> String:
	return ", ".join(PackedStringArray(list.map(func(o: GameObject) -> String: return ex._name_of(engine, o.object_id)))) if not list.is_empty() else "nothing"


## These happen right after this effect, each with its own questions.
static func _then(entry: StackEntry, list: Array) -> void:
	var add: Array = []
	for row in list:
		var fx := AbilityEffect.new()
		fx.kind = StringName(str(row["kind"]))
		fx.params = (row["params"] as Dictionary).duplicate(true)
		add.append(fx)
	entry.effects = entry.effects.slice(0, entry.cursor + 1) + add + entry.effects.slice(entry.cursor + 1)


static func _next_time(effects: Array) -> Dictionary:
	return {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "effects": effects, "restrictions": []}


## The cards the effect before this exiled, or all that were exiled by this spell or ability.
static func _exiled(engine: RulesEngine, entry: StackEntry, all: bool = false) -> Array:
	return (entry.ctx.get("all_exiled" if all else "just_exiled", []) as Array).map(func(id: Variant) -> GameObject: return engine.state.objects.get(int(id))) \
		.filter(func(o: Variant) -> bool: return o != null and (o as GameObject).zone == EX)


static func _by_worth(engine: RulesEngine, list: Array, best_first: bool) -> Array:
	var out := list.duplicate()
	out.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) > _worth(engine, b) if best_first else _worth(engine, a) < _worth(engine, b))
	return out


## A number of things from each player's list, chosen in turn order; null while a question is open. `plan`: {pid: [list, how many]}.
static func _each_picks(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, key: String, plan: Dictionary, prompt: String) -> Variant:
	var out: Array = []
	for i in plan:
		var list: Array = _by_worth(engine, plan[i][0], false)
		var n := mini(int(plan[i][1]), list.size())
		if n == list.size():
			out.append_array(list)
			continue
		var got: Variant = _pick_many(ex, engine, entry, int(i), "%s_%d" % [key, int(i)], prompt % n, list, n, true)
		if got == null:
			return null
		out.append_array(got)
	return out


## Splits the cards into two piles; null while a question is open. A bot deals them out evenly by worth.
static func _two_piles(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, link: String, list: Array) -> Variant:
	var by := _by_worth(engine, list, true)
	if not engine.interactive_seats.has(pid):
		return [range(0, by.size(), 2).map(func(i: int) -> GameObject: return by[i]), range(1, by.size(), 2).map(func(i: int) -> GameObject: return by[i])]
	var one: Variant = _pick_many(ex, engine, entry, pid, link, "Which cards go into the first pile? The others are the second pile.", list, list.size())
	if one == null:
		return null
	return [one, list.filter(func(o: GameObject) -> bool: return not (one as Array).has(o))]


static func _is_kind(o: GameObject, kind: String) -> bool:
	return Query._matches(o, o, {"type": kind})


static func _types_now(o: GameObject) -> Array:
	return CARD_TYPES.filter(func(k: String) -> bool: return _is_kind(o, k))


## Reveals the cards off the top of that player's library until one fits: [that card or null, the ones before it].
static func _dig(ex: AbilityExecutor, engine: RulesEngine, pid: int, fits: Callable) -> Array:
	var before: Array = []
	var found: GameObject = null
	for o in _in(engine, LIB, pid):
		if fits.call(o):
			found = o
			break
		before.append(o)
	_tell(engine, pid, "%s reveals %s." % [engine.state.players[pid].name, _named(ex, engine, before + ([found] if found != null else []))])
	return [found, before]


## These cards of that library go to its bottom.
static func _bottom(engine: RulesEngine, pid: int, list: Array, random: bool) -> void:
	var ids := _ids(list.filter(func(o: GameObject) -> bool: return o.zone == LIB))
	if random:
		engine.state.rng.shuffle(ids)
	var lib: Zone = engine.state.zones.get_zone(LIB, pid)
	for id in ids:
		lib.object_ids.erase(int(id))
	lib.object_ids.append_array(ids)


static func _numbers(from: int, to: int) -> Array:
	return range(from, to + 1).map(func(i: int) -> Dictionary: return {"value": i, "label": str(i), "detail": ""})


## (more than one has is allowed too, for whoever can't lose by it)
static func _limit(engine: RulesEngine, pid: int, high: int) -> int:
	return maxi(engine.state.players[pid].life, high) + 5
