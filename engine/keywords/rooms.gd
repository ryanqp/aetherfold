extends RefCounted
## Rooms (CR 709.5): a split card that's a permanent. Each half is a door. On the battlefield a locked door has no name, mana cost or rules
## text (CR 709.5a); casting a half enters with that door unlocked, anything else that puts a Room there leaves both locked. While they could
## cast a sorcery its controller may pay a locked door's mana cost to unlock it (a special action, CR 709.5e).
##
## What a Room is right now is a definition of its own (`shown`, one for each way its doors can be): obj.definition while it's on the
## battlefield, with the whole card in obj.front_def and the doors in marks["doors"] ([left open, right open]).
##   events: DOOR_UNLOCKED ("When you unlock this door": trigger `door` is the half it's printed on) and FULLY_UNLOCKED ("whenever you fully
##   unlock a Room"); effect DOOR {target | pick, do: UNLOCK | EITHER}; amount {"expr": "DOOR_NAMES"}.
## No class_name: preload it (Rooms).


static func is_room(d: Variant) -> bool:
	return d is CardDefinition and (d as CardDefinition).other_half != null and (d as CardDefinition).type_line.contains("Room")


## The whole card a Room on the battlefield is a view of; null for anything else.
static func whole(o: GameObject) -> CardDefinition:
	if o == null or o.zone != EngineEnums.ZoneId.BATTLEFIELD or not (o.definition is CardDefinition) or (o.definition as CardDefinition).room_of == null:
		return null
	return (o.definition as CardDefinition).room_of.get_ref() as CardDefinition


## What a copy of this permanent copies (CR 707.2, 709.5b): both halves of a Room, whatever is locked.
static func copiable(d: CardDefinition) -> CardDefinition:
	var w: Variant = d.room_of.get_ref() if d != null and d.room_of != null else null
	return w as CardDefinition if w is CardDefinition else d


static func doors(o: GameObject) -> Array:
	return o.marks.get("doors", [false, false]) if whole(o) != null else []


static func half(w: CardDefinition, i: int) -> CardDefinition:
	return w.other_half if i == 1 else w.first_half()


static func shown(w: CardDefinition, open: Array) -> CardDefinition:
	var key := "%d%d" % [int(bool(open[0])), int(bool(open[1]))]
	if w.room_views.has(key):
		return w.room_views[key]
	var v := w.first_half().copy_def()
	var names: Array = []
	var costs := ""
	var texts: Array = []
	v.colors = PackedStringArray()
	v.keywords = PackedStringArray()
	v.abilities = []
	v.cmc = 0
	for i in 2:
		var h := half(w, i)
		for a in h.abilities:
			if a is Ability and str((a as Ability).trigger.get("on", "")) == "DOOR_UNLOCKED":
				(a as Ability).trigger["door"] = i
		if not bool(open[i]):
			continue
		names.append(h.name)
		costs += h.mana_cost
		texts.append(h.oracle_text)
		v.cmc += h.cmc
		v.abilities.append_array(h.abilities)
		for c in h.colors:
			if not v.colors.has(c):
				v.colors.append(c)
		for k in h.keywords:
			if not v.keywords.has(k):
				v.keywords.append(k)
	v.name = " // ".join(PackedStringArray(names))
	v.mana_cost = costs
	v.oracle_text = "\n".join(PackedStringArray(texts))
	v.room_of = weakref(w)
	w.room_views[key] = v
	return v


## A permanent that is a Room card (just entered, or just became a copy of one) shows its doors.
static func settle(o: GameObject) -> void:
	if o == null or o.face_down or o.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var w: CardDefinition = null
	if is_room(o.definition):
		w = o.definition as CardDefinition
	elif o.marks.has("door_cast") and is_room(o.front_def):
		w = o.front_def as CardDefinition
	if w == null:
		return
	var open: Array = (o.marks.get("doors", [false, false]) as Array).duplicate()
	if o.marks.has("door_cast"):
		open[int(o.marks["door_cast"])] = true
	o.marks["doors"] = open
	o.front_def = w
	o.definition = shown(w, open)


## A copying is over, or began: the card behind the permanent goes with what it is now.
static func resettle(o: GameObject) -> void:
	settle(o)
	if o.definition is CardDefinition and (o.definition as CardDefinition).room_of != null:
		o.front_def = copiable(o.definition as CardDefinition)
	elif is_room(o.front_def):
		o.front_def = null


## A Room spell resolved: the door that was cast is unlocked as it enters (CR 709.5d).
static func landed(engine: RulesEngine, o: GameObject) -> void:
	if whole(o) == null or not o.marks.has("door_cast"):
		return
	var i := int(o.marks["door_cast"])
	o.marks.erase("door_cast")
	_tell(engine, o, i, false)


static func unlock(engine: RulesEngine, o: GameObject, i: int) -> bool:
	var open: Array = doors(o).duplicate()
	if open.is_empty() or bool(open[i]):
		return false
	var other := bool(open[1 - i])
	open[i] = true
	_turn(engine, o, open, "%s unlocks %s." % [str(engine.state.players[o.controller_id].name), half(whole(o), i).name])
	_tell(engine, o, i, other)
	return true


static func lock(engine: RulesEngine, o: GameObject, i: int) -> bool:
	var open: Array = doors(o).duplicate()
	if open.is_empty() or not bool(open[i]):
		return false
	open[i] = false
	_turn(engine, o, open, "%s locks %s." % [str(engine.state.players[o.controller_id].name), half(whole(o), i).name])
	return true


static func _turn(engine: RulesEngine, o: GameObject, open: Array, what: String) -> void:
	var w := whole(o)
	o.marks["doors"] = open
	o.definition = shown(w, open)
	engine.state.log.append(EngineEnums.EventType.NOTE, o.controller_id, {"text": what})


static func _tell(engine: RulesEngine, o: GameObject, i: int, fully: bool) -> void:
	if engine.triggers == null:
		return
	var ctx := engine.triggers._ctx_for(engine, o)
	ctx["door"] = i
	engine.triggers._fire(engine, "DOOR_UNLOCKED", o, o, ctx)
	if fully:
		engine.triggers.on_you(engine, "FULLY_UNLOCKED", o.controller_id, o)


## What unlocking a door costs its controller now (CR 709.5e, "Unlock costs you pay cost {1} less.").
static func price(engine: RulesEngine, o: GameObject, i: int) -> ManaCost:
	return engine.changed_ability_cost(o.controller_id, o, "unlock", ManaCost.parse(half(whole(o), i).mana_cost))


## How many different names there are among the unlocked doors of Rooms this player controls.
## "two or more unlocked doors among Rooms you control"
static func doors_open(engine: RulesEngine, pid: int) -> int:
	var n := 0
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o != null and o.controller_id == pid and not o.phased_out:
			n += doors(o).count(true)
	return n


static func names_open(engine: RulesEngine, pid: int) -> int:
	var seen := {}
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or o.controller_id != pid or o.phased_out:
			continue
		var open := doors(o)
		for i in open.size():
			if bool(open[i]):
				seen[half(whole(o), i).name] = true
	return seen.size()


## The whole card's text with each door's state, for the table: a locked door says what it costs.
static func text_of(engine: RulesEngine, o: GameObject) -> String:
	var open := doors(o)
	var out: Array = []
	for i in open.size():
		var h := half(whole(o), i)
		out.append("%s — %s\n%s" % [h.name, "unlocked" if bool(open[i]) else "locked, %s to unlock" % price(engine, o, i).to_text(), h.oracle_text.get_slice("\n(You may cast either half", 0)])
	return "\n".join(PackedStringArray(out))


## DOOR: "unlock a locked door of up to one target Room you control", "lock or unlock a door of target Room you control".
static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var rooms: Array = []
	if fx.params.has("target"):
		var slot := int(fx.params["target"])
		var t: GameObject = engine.state.objects.get(int(entry.targets[slot])) if slot < entry.targets.size() else null
		if whole(t) != null:
			rooms.append(t)
	else:
		for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
			var o: GameObject = engine.state.objects.get(oid)
			if whole(o) != null and Query._matches(o, source, fx.params.get("pick", {}) as Dictionary):
				rooms.append(o)
	var either := str(fx.params.get("do", "UNLOCK")) == "EITHER"
	var options: Array = []
	for o in rooms:
		var open := doors(o)
		for i in 2:
			if not bool(open[i]):
				options.append({"value": "%d:%d" % [(o as GameObject).object_id, i], "label": "Unlock %s" % half(whole(o), i).name, "detail": half(whole(o), i).oracle_text.get_slice("\n", 0)})
		for i in 2:
			if either and bool(open[i]):
				options.append({"value": "%d:%d" % [(o as GameObject).object_id, i], "label": "Lock %s" % half(whole(o), i).name, "detail": half(whole(o), i).oracle_text.get_slice("\n", 0)})
	if options.is_empty():
		return
	var pick := str((options[0] as Dictionary)["value"])
	if options.size() > 1:
		var ans := ex._ask(engine, entry, entry.controller_id, "door", "Choose a door.", options)
		if ans.s == "paused":
			return
		if ans.s == "picked":
			pick = str(ans.value)
	var room: GameObject = engine.state.objects.get(int(pick.get_slice(":", 0)))
	var at := int(pick.get_slice(":", 1))
	if room != null and not unlock(engine, room, at):
		lock(engine, room, at)
