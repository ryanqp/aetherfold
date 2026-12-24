class_name LayerManager
extends RefCounted

## CR 613. Printed values stay on CardDefinition. This snapshot is the current characteristics.

const TypeChanges := preload("res://engine/layers/type_changes.gd")
const CombatWords := preload("res://engine/cards/combat_words.gd")
const IfRules := preload("res://engine/layers/if_rules.gd")

## mode "full": everything. "type": the type line, subtypes and keywords from effects only (no +N/+N or keyword statics: "is it a creature?").
## "kw": keywords too, with the keyword-granting statics but without working out power and toughness. These two are what most callers
## ask, and they skip the expensive part of the lookup.
func snapshot(state: GameState, obj: GameObject, mode: String = "full") -> Dictionary:
	## (while this is being worked out, Query answers from the printed cards and Query.in_progress, so it can't go round in circles)
	## ("creatures with power 2 or less can't attack you": that needs its power)
	var late := mode != "type" and state != null and obj != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD and not (board(state)["late"] as Array).is_empty()
	Query.layer_depth += 1
	var out := _snapshot_inner(state, obj, "full" if late else mode)
	if late and not Query.in_progress.has(obj.object_id):
		Query.in_progress[obj.object_id] = out
		var more := _static_mods(state, obj, "late", int(out.lost_at))
		Query.in_progress.erase(obj.object_id)
		var kws: PackedStringArray = out.keywords
		for kw in more["keywords"]:
			kws.append(str(kw))
		out.keywords = kws
	Query.layer_depth -= 1
	return out


func _snapshot_inner(state: GameState, obj: GameObject, mode: String) -> Dictionary:
	var printed_p := 0
	var printed_t := 0
	var type_line := ""
	var keywords := PackedStringArray()
	var subtypes := PackedStringArray()
	if obj != null and obj.definition is CardDefinition:
		var def := obj.definition as CardDefinition
		printed_p = int(def.power) if def.power.is_valid_int() else 0
		printed_t = int(def.toughness) if def.toughness.is_valid_int() else 0
		type_line = def.type_line
		keywords = def.keywords.duplicate()
		subtypes = _subtypes_of(def.type_line)
		## Face-down permanents (CR 708.2): a 2/2 with no name, types beyond creature, subtypes or abilities.
		if obj.face_down:
			printed_p = 2
			printed_t = 2
			type_line = "Creature"
			keywords = PackedStringArray()
			subtypes = PackedStringArray()
			if obj.ward_extra != "":
				keywords.append("Ward")
		## Level up / station bands (CR 711.2, 721.2): the band's P/T and keywords; a Spacecraft with a P/T band
		## reached is an artifact creature.
		elif obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
			var band := KeywordLines.band_for(def, obj.counters)
			if not band.is_empty():
				if int(band.power) >= 0:
					printed_p = int(band.power)
					printed_t = int(band.toughness)
					if not type_line.contains("Creature"):
						type_line = type_line.replace("Artifact", "Artifact Creature")
				for bk in band.keywords:
					if not keywords.has(str(bk)):
						keywords.append(str(bk))
	var power := 0
	var toughness := 0
	## Reconfigure (CR 702.151b): an Equipment creature attached to a creature isn't a creature.
	if obj != null and not obj.face_down and state != null:
		if obj.attached_to != 0 and obj.definition is CardDefinition and (obj.definition as CardDefinition).kw().has("reconfigure"):
			type_line = type_line.replace("Creature ", "").replace(" Creature", "").strip_edges()
		## Living metal (CR 702.161a): during its controller's turn this Vehicle is also an artifact creature.
		if obj.zone == EngineEnums.ZoneId.BATTLEFIELD and obj.controller_id == state.active_player_id \
				and obj.definition is CardDefinition and (obj.definition as CardDefinition).kw().has("living_metal") \
				and not type_line.contains("Creature"):
			type_line = type_line.replace("Artifact", "Artifact Creature")
		## Bestowed (CR 702.103b): an Aura with enchant creature, not a creature, while attached.
		if obj.bestowed and obj.attached_to != 0:
			type_line = type_line.replace("Creature ", "").replace(" Creature", "").replace("Creature", "").strip_edges()
			if not type_line.contains("Aura"):
				type_line = type_line + (" Aura" if type_line.contains("—") else " — Aura")
		## "~ becomes an Aura enchantment with enchant creature": that and nothing else (its supertypes stay)
		if obj.marks.has("as_aura"):
			type_line = ("Legendary " if type_line.contains("Legendary") else "") + "Enchantment — Aura"
			subtypes = ["Aura"]
			printed_p = -1
			printed_t = -1
		## Impending (CR 702.176a): not a creature while it has a time counter.
		if obj.cast_mode == "impending" and int(obj.counters.get("time", 0)) > 0:
			type_line = type_line.replace("Creature ", "").replace(" Creature", "").replace("Creature", "").strip_edges()
	## What it is so far. (Query answers questions about it from here while the rest is being worked out.)
	## (Changeling is there before anything else changes the types, CR 702.73a, 613.3: Humility leaves it every type, Lignify doesn't)
	var now := {"type_line": type_line, "subtypes": subtypes, "keywords": keywords, "p": printed_p, "t": printed_t, "base_at": -1, "lost_at": -1, "land_lost": false,
		"every_type": obj != null and not obj.face_down and Query.prints_changeling(obj.definition as CardDefinition), "applied": [], "losses": [], "grants": [], "mod_p": 0, "mod_t": 0, "pt_sets": [], "subtype_sets": []}
	var was_in_progress: Variant = Query.in_progress.get(obj.object_id) if obj != null else null
	if obj != null:
		Query.in_progress[obj.object_id] = now
	if obj != null and state != null:
		_change_types(now, state, obj, mode)
	## Static abilities of permanents ("creatures you control get +1/+1", equipment). CR 613.4c, 613.1f.
	## An animated land is a creature by now (layer 4), so "creatures you control get +1/+1" counts it.
	var statics := _static_mods(state, obj, mode, int(now.lost_at))
	if obj != null:
		if was_in_progress == null:
			Query.in_progress.erase(obj.object_id)
		else:
			Query.in_progress[obj.object_id] = was_in_progress
	type_line = str(now.type_line)
	subtypes = now.subtypes
	keywords = now.keywords
	printed_p = int(now.p)
	printed_t = int(now.t)
	var mod_p := int(now.mod_p) + int(statics["power"])
	var mod_t := int(now.mod_t) + int(statics["toughness"])
	for kw in statics["keywords"]:
		keywords.append(str(kw))
	if obj != null and not obj.counters.is_empty() and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
		for held in obj.counters:
			if COUNTER_KEYWORDS.has(held) and int(obj.counters[held]) > 0:
				var gives := str(held).capitalize() if not str(held).contains(" ") else str(held).left(1).to_upper() + str(held).substr(1)
				keywords.append(gives)
				(now.grants as Array).append([int((obj.marks.get("counter_at", {}) as Dictionary).get(held, obj.timestamp)), gives])
	## "loses flying until end of turn", "Enchanted creature loses flying" (CR 613.7: a later grant of the same keyword still gives it back)
	var losses: Array = (now.losses as Array) + (statics["lose_keywords"] as Array)
	if not losses.is_empty():
		var grants: Array = (now.grants as Array) + (statics["given"] as Array)
		for loss in losses:
			var lost_kw := str(loss[1]).to_lower()
			var kept := PackedStringArray()
			for k in keywords:
				if str(k).to_lower() != lost_kw and lost_kw != "*":
					kept.append(k)
			for gr in grants:
				if (int(gr[0]) > int(loss[0]) or (lost_kw == "*" and int(gr[0]) == int(loss[0]))) and (str(gr[1]).to_lower() == lost_kw or lost_kw == "*") and not kept.has(str(gr[1])):
					kept.append(str(gr[1]))
				## ("can't block this turn" isn't an ability it has: losing all abilities doesn't end it)
				elif lost_kw == "*" and CombatWords.is_rule(str(gr[1])) and not kept.has(str(gr[1])):
					kept.append(str(gr[1]))
			keywords = kept
	if keywords.has("Changeling") and not (obj.definition is CardDefinition and Query.prints_changeling(obj.definition as CardDefinition)):
		now.every_type = true
	power = printed_p
	toughness = printed_t
	var subtype_sets: Array = now.subtype_sets
	if not subtype_sets.is_empty():
		subtypes = (subtype_sets[subtype_sets.size() - 1] as ContinuousEffect).set_subtypes.duplicate()
		type_line = _with_subtypes(type_line, subtypes)
		now.every_type = false
	## (the newest of what sets base power and toughness, CR 613.4b)
	for last in now.pt_sets:
		if int((last as ContinuousEffect).timestamp) < int(now.base_at):
			continue
		if (last as ContinuousEffect).sets_power:
			power = (last as ContinuousEffect).set_power
		if (last as ContinuousEffect).sets_toughness:
			toughness = (last as ContinuousEffect).set_toughness
	## Status effects that give a keyword: dash and suspend haste, suspect's menace.
	if obj != null:
		if obj.dashed or obj.granted_haste:
			keywords.append("Haste")
		if obj.suspected:
			keywords.append("Menace")
	var base_p := power
	var base_t := toughness
	power += mod_p
	toughness += mod_t
	if obj != null and _is_creature_line(type_line):
		var by := _counter_delta(obj)
		power += by.x
		toughness += by.y
	## "Switch target creature's power and toughness until end of turn." (CR 613.4d: after every other change; two switches
	## cancel out). SWITCH_PT marks how many switches apply this turn.
	if obj != null and state != null and int(obj.marks.get("pt_switch_turn", -1)) == state.turn_number and int(obj.marks.get("pt_switches", 0)) % 2 == 1:
		var sw := power
		power = toughness
		toughness = sw
	return {
		power = power,
		toughness = toughness,
		printed_power = printed_p,
		printed_toughness = printed_t,
		base_power = base_p,
		base_toughness = base_t,
		type_line = type_line,
		subtypes = subtypes,
		keywords = keywords,
		every_type = now.every_type,
		## (for abilities_for: the static abilities at work here, when it last lost all abilities, whether its printed text gave way to a land type)
		applied = now.applied,
		lost_at = now.lost_at,
		land_lost = now.land_lost,
	}




## Layers 4 to 7b: everything that changes what `obj` is, oldest first (CR 613.7). What only applies once something else has changed it
## ("Creatures you control are Slivers" on a land that became a creature) is looked at again afterwards (CR 613.8).
func _change_types(now: Dictionary, state: GameState, obj: GameObject, _mode: String) -> void:
	var waiting: Array = []
	if state.zones != null:
		var here := obj.zone == EngineEnums.ZoneId.BATTLEFIELD
		for oid in board(state)["chars" if here else "elsewhere"]:
			var src: GameObject = state.objects.get(oid)
			if src == null or src.face_down or src.phased_out:
				continue
			for spec in _statics_of(src.definition as CardDefinition)["char"]:
				var scope := str((spec as Dictionary).get("scope", "SELF"))
				if (scope == "SELF" and src != obj) or (scope in ["ENCHANTED", "EQUIPPED"] and src.attached_to != obj.object_id) \
						or (not here and not bool((spec as Dictionary).get("elsewhere", false))):
					continue
				## (characteristic-defining abilities come first, CR 613.3)
				waiting.append([-1 if (spec as Dictionary).has("cda_pt") else src.timestamp, waiting.size(), src, spec])
	for e in state.effects:
		if e is ContinuousEffect:
			waiting.append([(e as ContinuousEffect).timestamp, waiting.size(), null, e])
	if waiting.is_empty():
		return
	if waiting.size() > 1:
		waiting.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	for turn in 4:
		var line := str(now.type_line)
		var later: Array = []
		for w in waiting:
			var from: GameObject = w[2]
			if from == null:
				if turn == 0 and _affects(state, w[3] as ContinuousEffect, obj):
					_apply_effect(now, w[3] as ContinuousEffect)
			elif not static_applies(state, from, w[3], obj):
				later.append(w)
			elif stands(state, from, w[3]):
				_apply_spec(now, state, obj, from, w[3], _mode)
		if later.is_empty() or line == str(now.type_line):
			return
		waiting = later


## One static ability's changes to what `obj` is.
func _apply_spec(now: Dictionary, state: GameState, obj: GameObject, src: GameObject, sp: Dictionary, mode: String) -> void:
	(now.applied as Array).append([src, sp])
	if bool(sp.get("lose_abilities", false)):
		now.keywords = PackedStringArray()
		now.lost_at = maxi(int(now.lost_at), src.timestamp)
		(now.losses as Array).append([src.timestamp, "*"])
	if sp.has("set_type_line"):
		now.type_line = str(sp["set_type_line"])
		now.subtypes = _subtypes_of(str(now.type_line))
		now.every_type = false
	## "As long as your devotion to black is less than five, ~ isn't a creature." (CR 613.1d: the card type is removed)
	for lt in sp.get("lose_types", []):
		var halves := str(now.type_line).split("—")
		var front := (" " + halves[0].strip_edges() + " ").replace(" " + str(lt) + " ", " ").strip_edges()
		now.type_line = front + ((" — " + halves[1].strip_edges()) if halves.size() > 1 else "")
	if TypeChanges.changes_line(sp):
		_change_line(now, sp, src)
	if sp.has("set_subtypes"):
		now.subtypes = PackedStringArray(sp["set_subtypes"])
		now.type_line = _with_subtypes(str(now.type_line), now.subtypes)
		now.every_type = false
	var more: Array = (sp.get("add_subtypes", []) as Array).duplicate()
	## "~ is the chosen type in addition to its other types" (Metallic Mimic).
	if bool(sp.get("add_chosen_subtype", false)) and src.chosen_type != "":
		more.append(src.chosen_type)
	if not more.is_empty():
		var subs: PackedStringArray = now.subtypes
		for st_name in more:
			if not subs.has(str(st_name)):
				subs.append(str(st_name))
		now.subtypes = subs
		now.type_line = _with_subtypes(str(now.type_line), subs)
	## Characteristic-defining power / toughness (CR 604.3): "~'s power and toughness are each equal to the number of lands you control".
	if sp.has("cda_pt"):
		var cda: Dictionary = sp["cda_pt"]
		var cda_eng: Variant = state.engine.get_ref() if mode == "full" and state.engine != null and (cda.has("p") or cda.has("t")) else null
		if cda_eng != null and cda.has("p"):
			now.p = int(cda_eng.amount_now(obj, cda["p"]))
		if cda_eng != null and cda.has("t"):
			now.t = int(cda_eng.amount_now(obj, cda["t"]))
		var cda_n := Query.count_objects(state, obj, cda.get("query", {}))
		if bool(cda.get("life", false)) and obj.controller_id >= 0 and obj.controller_id < state.players.size():
			cda_n = state.players[obj.controller_id].life
		if bool(cda.get("power", false)):
			now.p = cda_n
		if bool(cda.get("toughness", false)):
			now.t = cda_n
	if sp.has("base_pt"):
		var bpt: Array = sp["base_pt"]
		now.p = int(bpt[0])
		now.t = int(bpt[1])
		now.base_at = src.timestamp
	if bool(sp.get("pt_mv", false)):
		var mv := (obj.definition as CardDefinition).cmc if obj.definition is CardDefinition and not obj.face_down else 0
		now.p = mv
		now.t = mv
		now.base_at = src.timestamp
	if bool(sp.get("imprint_pt", false)):
		var card := _imprinted_creature(state, obj)
		if card != null:
			var cd := card.definition as CardDefinition
			now.p = int(cd.power) if cd.power.is_valid_int() else 0
			now.t = int(cd.toughness) if cd.toughness.is_valid_int() else 0
			var subs2 := _subtypes_of(cd.type_line)
			if not subs2.has("Shapeshifter"):
				subs2.append("Shapeshifter")
			now.subtypes = subs2
			now.type_line = _with_subtypes(str(now.type_line), subs2)
	for kw0 in sp.get("char_keywords", []):
		_give(now, src.timestamp, str(kw0))


func _give(now: Dictionary, at: int, keyword: String) -> void:
	var kws: PackedStringArray = now.keywords
	kws.append(keyword)
	now.keywords = kws
	(now.grants as Array).append([at, keyword])


## Types, supertypes and subtypes (TypeChanges). A basic land type set by an effect also takes away what's printed on the land (CR 305.7).
func _change_line(now: Dictionary, ch: Dictionary, src: GameObject) -> void:
	now.type_line = TypeChanges.apply(str(now.type_line), ch, src)
	now.subtypes = _subtypes_of(str(now.type_line))
	if str(now.type_line).contains("Land") and not TypeChanges._named(ch.get("land_set", []), src).is_empty():
		now.land_lost = true
		var left := PackedStringArray()
		for g in now.grants:
			left.append(str(g[1]))
		now.keywords = left
	if ch.has("creature_set"):
		now.every_type = false
	if bool(ch.get("every_type", false)):
		now.every_type = true


## One effect's changes to what the permanent is.
func _apply_effect(now: Dictionary, fx: ContinuousEffect) -> void:
	if not fx.change.is_empty():
		_change_line(now, fx.change, null)
	if not fx.set_subtypes.is_empty():
		(now.subtype_sets as Array).append(fx)
	if fx.sets_power or fx.sets_toughness:
		(now.pt_sets as Array).append(fx)
	now.mod_p = int(now.mod_p) + fx.power
	now.mod_t = int(now.mod_t) + fx.toughness
	for kw in fx.add_keywords:
		_give(now, fx.timestamp, str(kw))
	for rkw in fx.remove_keywords:
		(now.losses as Array).append([fx.timestamp, str(rkw)])
	if fx.lose_all:
		(now.losses as Array).append([fx.timestamp, "*"])
		now.lost_at = maxi(int(now.lost_at), fx.timestamp)
	var type_line := str(now.type_line)
	var subtypes: PackedStringArray = now.subtypes
	if fx.only_types:
		var supers := PackedStringArray()
		for sw in type_line.split("—")[0].split(" ", false):
			if sw in ["Legendary", "Basic", "Snow", "World", "Token"]:
				supers.append(sw)
		subtypes = _only_creature_types(subtypes, true)
		type_line = _with_subtypes(" ".join(supers), subtypes)
		now.every_type = false
	for t in fx.add_types:
		if not type_line.split("—")[0].contains(t):
			var lp := type_line.split("—")
			type_line = ("%s %s" % [lp[0].strip_edges(), t]).strip_edges() + ((" — " + lp[1].strip_edges()) if lp.size() > 1 else "")
	if not fx.creature_types.is_empty():
		if not fx.keep_creature_types:
			subtypes = _only_creature_types(subtypes, false)
			now.every_type = false
		for cts in fx.creature_types:
			if not subtypes.has(cts):
				subtypes.append(cts)
		type_line = _with_subtypes(type_line, subtypes)
	for ast in fx.add_subtypes:
		if not subtypes.has(ast):
			subtypes.append(ast)
			type_line = _with_subtypes(type_line, subtypes)
	now.type_line = type_line
	now.subtypes = subtypes


## The permanents out there whose static abilities change what others are: {chars, losers, colors, elsewhere}, lists of ids. Found again
## whenever a permanent comes, goes or becomes something else (GameObject.def_changes).
var _board: Dictionary = {}
var _board_of: Array = []


func board(state: GameState) -> Dictionary:
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) if state.zones != null else null
	if bf == null:
		return {"chars": [], "losers": [], "colors": [], "elsewhere": [], "late": [], "shields": []}
	var stamp: Array = [state.get_instance_id(), GameObject.def_changes, bf.object_ids.size(), bf.emblem_ids.size()]
	if stamp == _board_of:
		return _board
	_board_of = stamp
	_board = {"chars": [], "losers": [], "colors": [], "elsewhere": [], "late": [], "shields": []}
	for oid in bf.sources():
		var o: GameObject = state.objects.get(oid)
		if o == null or not (o.definition is CardDefinition):
			continue
		var specs: Array = _statics_of(o.definition as CardDefinition)["char"]
		if bool(_statics_of(o.definition as CardDefinition)["shields"]):
			(_board["shields"] as Array).append(oid)
		if not (_statics_of(o.definition as CardDefinition)["late"] as Array).is_empty():
			(_board["late"] as Array).append(oid)
		if specs.is_empty():
			continue
		(_board["chars"] as Array).append(oid)
		if specs.any(func(s: Dictionary) -> bool: return bool(s.get("lose_abilities", false)) or s.has("land_set")):
			(_board["losers"] as Array).append(oid)
		if specs.any(func(s: Dictionary) -> bool: return TypeChanges.changes_color(s)):
			(_board["colors"] as Array).append(oid)
		if specs.any(func(s: Dictionary) -> bool: return bool(s.get("elsewhere", false))):
			(_board["elsewhere"] as Array).append(oid)
	return _board


## Counters that give the permanent they're on a keyword (CR 122.1b), from when they were put on it (CR 613.7c).
const COUNTER_KEYWORDS := ["flying", "first strike", "double strike", "deathtouch", "decayed", "exalted", "haste", "hexproof", "indestructible",
	"lifelink", "menace", "reach", "shadow", "trample", "vigilance"]


## Whether something on the battlefield, or an effect, may change what `obj` is.
func _may_change(state: GameState) -> bool:
	return not (board(state)["chars"] as Array).is_empty() or state.effects.any(func(e: Variant) -> bool: return e is ContinuousEffect and not (e as ContinuousEffect).change.is_empty())


## What the static abilities of permanent `src` are worth now. 0: they work. 1: nothing is left of them (a basic land type replaced its text
## in layer 4: Blood Moon on Urborg, CR 305.7, 613.8a). 2: it lost its abilities in layer 6, so only what they do to types and colors, in the
## layers before, still happens (CR 613.6).
var _silencing: Dictionary = {}


func silence(state: GameState, src: GameObject) -> int:
	if src == null or src.zone != EngineEnums.ZoneId.BATTLEFIELD or _silencing.has(src.object_id):
		return 0
	var out := 2 if _has_timed_losses(state) and timed_loss(state, src) >= 0 else 0
	var losers: Array = board(state)["losers"]
	var texts := state.effects.filter(func(e: Variant) -> bool: return e is ContinuousEffect and (e as ContinuousEffect).change.has("land_set"))
	if losers.is_empty() and texts.is_empty():
		return out
	_silencing[src.object_id] = true
	Query.layer_depth += 1
	for t in texts:
		if _affects(state, t as ContinuousEffect, src):
			out = 1
	for id in losers:
		var by: GameObject = state.objects.get(id)
		if out == 1 or by == null or by == src or by.face_down:
			continue
		for spec in _statics_of(by.definition as CardDefinition)["char"]:
			var level := 1 if (spec as Dictionary).has("land_set") else (2 if bool((spec as Dictionary).get("lose_abilities", false)) else 0)
			if level == 0 or (out != 0 and level >= out) or not static_applies(state, by, spec, src):
				continue
			## (a basic land type means nothing to something that isn't a land)
			if level == 1 and not (src.definition as CardDefinition).type_line.contains("Land") and not ((spec as Dictionary).get("card_set", []) as Array).has("Land") \
					and not ((spec as Dictionary).get("card_add", []) as Array).has("Land"):
				continue
			if stands(state, by, spec):
				out = level
	Query.layer_depth -= 1
	_silencing.erase(src.object_id)
	return out


## Whether this static ability of `src` still works (silence).
func stands(state: GameState, src: GameObject, spec: Dictionary) -> bool:
	match silence(state, src):
		0:
			return true
		1:
			return false
	return TypeChanges.changes_line(spec) or TypeChanges.changes_color(spec) or ["set_type_line", "set_subtypes", "add_subtypes", "add_chosen_subtype", "lose_types"].any(
		func(k: String) -> bool: return spec.has(k))


## Layer 5: the colors of `obj`, which has `own` to begin with.
func colors(state: GameState, obj: GameObject, own: PackedStringArray) -> PackedStringArray:
	var here := obj.zone == EngineEnums.ZoneId.BATTLEFIELD
	var ids: Array = board(state)["colors"]
	var steps: Array = []
	for oid in ids:
		var src: GameObject = state.objects.get(oid)
		if src == null or src.face_down or src.phased_out:
			continue
		for spec in _statics_of(src.definition as CardDefinition)["char"]:
			if TypeChanges.changes_color(spec) and (here or bool((spec as Dictionary).get("elsewhere", false))) and static_applies(state, src, spec, obj) and stands(state, src, spec):
				steps.append([src.timestamp, spec, src])
	for e in state.effects:
		if e is ContinuousEffect and TypeChanges.changes_color((e as ContinuousEffect).change) and _affects(state, e as ContinuousEffect, obj):
			steps.append([(e as ContinuousEffect).timestamp, (e as ContinuousEffect).change, null])
	if steps.is_empty():
		return own
	steps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out := own
	for s in steps:
		out = TypeChanges.apply_color(out, s[1], s[2])
	return out


## Whether colors may differ from what's printed.
func colors_may_change(state: GameState) -> bool:
	return not (board(state)["colors"] as Array).is_empty() or state.effects.any(func(e: Variant) -> bool: return e is ContinuousEffect and TypeChanges.changes_color((e as ContinuousEffect).change))


## The type line of `obj` now.
func line_now(state: GameState, obj: GameObject) -> String:
	if obj == null or not (obj.definition is CardDefinition):
		return ""
	if not obj.face_down and state.effects.is_empty() and not _own_line(obj) and not _may_change(state):
		return (obj.definition as CardDefinition).type_line
	return str(snapshot(state, obj, "type")["type_line"])


## Whether this permanent's type line isn't the printed one because of something about itself: bestowed, a Licid that is an Aura, impending,
## reconfigure, living metal, or a level / station band.
func _own_line(obj: GameObject) -> bool:
	if obj.bestowed or obj.marks.has("as_aura") or obj.cast_mode == "impending":
		return true
	var kws: Dictionary = (obj.definition as CardDefinition).kw()
	return kws.has("reconfigure") or kws.has("living_metal") or (kws.has("bands") and not KeywordLines.band_for(obj.definition as CardDefinition, obj.counters).is_empty())


func is_land(state: GameState, obj: GameObject) -> bool:
	return line_now(state, obj).split("—")[0].contains("Land")


func power(state: GameState, obj: GameObject) -> int:
	return int(snapshot(state, obj).get("power", 0))


func has_subtype(state: GameState, obj: GameObject, subtype_name: String) -> bool:
	var snap := snapshot(state, obj)
	return (snap["subtypes"] as PackedStringArray).has(subtype_name) or (bool(snap["every_type"]) \
		and Query.has_creature_types(str(snap["type_line"])) and SubtypeDb.is_creature_type(subtype_name))


## Whether `obj` is every creature type (changeling, "is every creature type").
func every_type(state: GameState, obj: GameObject) -> bool:
	var snap := snapshot(state, obj, "type")
	return bool(snap["every_type"]) and Query.has_creature_types(str(snap["type_line"]))


func has_keyword(state: GameState, obj: GameObject, keyword: String) -> bool:
	var kws: Variant = snapshot(state, obj, "kw").get("keywords", PackedStringArray())
	if not (kws is PackedStringArray):
		return false
	var want := keyword.to_lower()
	for kw in kws:
		if str(kw).to_lower() == want:
			return true
	return false


func abilities_for(state: GameState, obj: GameObject) -> Array:
	var out: Array = []
	if obj == null or not (obj.definition is CardDefinition) or obj.face_down:
		return out
	## "Loses all abilities" (CR 613.1f): nothing printed is left, only what was given at the same time or later ("{T}: Add {C}.", CR 613.7).
	## A land whose type is now a basic one lost what's printed on it but nothing else (CR 305.7).
	var lost_at := -1
	var printed_gone := false
	if state != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
		if _may_change(state):
			var snap := snapshot(state, obj, "type")
			lost_at = int(snap["lost_at"])
			printed_gone = bool(snap["land_lost"])
			for ap in snap["applied"]:
				if str((ap[1] as Dictionary).get("grant_mana", "")) != "" and (ap[0] as GameObject).timestamp >= lost_at:
					out.append(_tap_for_mana(str((ap[1] as Dictionary)["grant_mana"])))
			if lost_at < 0 and str(snap["type_line"]).split("—")[0].contains("Land"):
				for sub in snap["subtypes"]:
					var basic := CardDatabase.basic_mana(str(sub))
					if basic != null and (printed_gone or (obj.definition as CardDefinition).find_ability(basic.ability_id) == null):
						out.append(basic)
		else:
			lost_at = timed_loss(state, obj)
		printed_gone = printed_gone or lost_at >= 0
	var gained := {}
	if state != null:
		for e in state.effects:
			if not (e is ContinuousEffect):
				continue
			var fx := e as ContinuousEffect
			if fx.timestamp < lost_at or not _affects(state, fx, obj):
				continue
			for id in fx.gain_ability_ids:
				gained[str(id)] = true
			for extra_ab in fx.add_abilities:
				_add_once_more(out, extra_ab)
			## ("gains persist until end of turn": the keyword's trigger, once for each effect that gives it, CR 113.2c)
			for gkw in fx.add_keywords:
				out.append_array(keyword_abilities(str(gkw)))
		## Granted by the card's own conditional static ("as long as ..., ~ has '{R}: ...'", celebration).
		for a0 in (obj.definition as CardDefinition).abilities:
			var sab := a0 as Ability
			if sab == null or sab.kind != &"STATIC" or not sab.static_spec.has("grant_ability_ids"):
				continue
			if obj.zone == EngineEnums.ZoneId.BATTLEFIELD and static_applies(state, obj, sab.static_spec, obj):
				for gid in sab.static_spec["grant_ability_ids"]:
					gained[str(gid)] = true
	for a in (obj.definition as CardDefinition).abilities:
		if not (a is Ability):
			continue
		var ab := a as Ability
		if ab.unparsed:
			continue
		if ab.granted:
			if gained.has(str(ab.ability_id)):
				out.append(ab)
		elif not printed_gone:
			out.append(ab)
	## "Lands you control have '{T}: Add one mana of any color.'" (Chromatic Lantern, Cryptolith Rite): another permanent's static.
	if state != null and state.zones != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
		var gbf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
		if gbf != null:
			for goid in static_sources(state):
				var gsrc: GameObject = state.objects.get(goid)
				if gsrc == null or gsrc.face_down or not (gsrc.definition is CardDefinition) or gsrc.timestamp < lost_at:
					continue
				if gsrc.zone == EngineEnums.ZoneId.GRAVEYARD:
					for yard_spec in _statics_of(gsrc.definition as CardDefinition).get("grant_ab", []):
						if bool((yard_spec as Dictionary).get("from_graveyard", false)) and static_applies(state, gsrc, yard_spec, obj):
							for yab in granted_abilities(str((yard_spec as Dictionary)["grant_text"]), gsrc):
								_add_once_more(out, yab)
					continue
				for kw_spec in _statics_of(gsrc.definition as CardDefinition)["grant_kw"]:
					if static_applies(state, gsrc, kw_spec, obj) and stands(state, gsrc, kw_spec):
						for skw in (kw_spec as Dictionary)["keywords"]:
							out.append_array(keyword_abilities(str(skw)))
				for gspec in _statics_of(gsrc.definition as CardDefinition)["grant"]:
					if static_applies(state, gsrc, gspec, obj) and stands(state, gsrc, gspec):
						var tap_ab := _tap_for_mana(str(gspec["grant_tap_mana"]))
						if not out.has(tap_ab):
							out.append(tap_ab)
				## 'Enchanted creature has "{T}: ~ deals 1 damage to any target."' (an Aura, Equipment or anthem granting a quoted ability)
				for gab_spec in _statics_of(gsrc.definition as CardDefinition).get("grant_ab", []):
					if static_applies(state, gsrc, gab_spec, obj) and stands(state, gsrc, gab_spec):
						for gab in granted_abilities(str((gab_spec as Dictionary)["grant_text"]), gsrc):
							_add_once_more(out, gab)
	return out


## Two sources giving the same ability give it twice (CR 113.2c): both copies trigger, and each has its own "once each turn". The second
## copy has an id of its own. A plain activated ability is listed once: a second copy would change nothing.
static func _add_once_more(out: Array, ab: Ability) -> void:
	if not out.has(ab):
		out.append(ab)
		return
	if ab.kind != &"TRIGGERED" and not (ab.kind == &"ACTIVATED" and LIMITS.any(func(l: String) -> bool: return ab.restrictions.has(l))):
		return
	var n := 2
	while true:
		var t := _twin(ab, n)
		if not out.has(t):
			out.append(t)
			return
		n += 1


const LIMITS := ["ONCE_EACH_TURN", "TWICE_EACH_TURN", "EXHAUST", "POWER_UP"]
static var _twins: Dictionary = {}


static func _twin(ab: Ability, n: int) -> Ability:
	var key := "%s#%d" % [str(ab.ability_id), n]
	if not _twins.has(key) or (_twins[key] as Ability).text != ab.text:
		_twins[key] = copy_ability(ab, key)
	return _twins[key]


static func copy_ability(ab: Ability, id: String) -> Ability:
	var t := Ability.new()
	for f in ["kind", "costs", "targets", "effects", "trigger", "replacement", "restrictions", "text", "unparsed", "granted", "static_spec", "watch"]:
		t.set(f, ab.get(f))
	t.ability_id = StringName(id)
	return t


## The card's static abilities sorted by what they change, worked out once and kept on the definition (CardDefinition.layer_cache):
## "char" characteristic-changing, "mod" +N/+N or keyword granting, "grant" tap-for-mana grants, "gy" works from a graveyard.
## "creatures with power 2 or less", "with power or toughness 1 or less": rules about those are looked at once everything else is (CR 613.11).
static func _asks_size(q: Dictionary) -> bool:
	for k in ["power_min", "power_max", "toughness_min", "toughness_max"]:
		if q.has(k):
			return true
	return q.get("any") is Array and (q["any"] as Array).any(func(sub: Variant) -> bool: return sub is Dictionary and _asks_size(sub))


func _statics_of(def: CardDefinition) -> Dictionary:
	if not def.layer_cache.is_empty() and int(def.layer_cache.get("n", -1)) == def.abilities.size():
		return def.layer_cache
	var chars: Array = []
	var mods: Array = []
	var trig_ons := {}
	var grants: Array = []
	var grant_abs: Array = []
	var grant_kws: Array = []
	var lends: Array = []
	var bans: Array = []
	var tapmana: Array = []
	var dmgmods: Array = []
	var late: Array = []
	var shields := false
	var gy_trig := false
	for a in def.abilities:
		var ab := a as Ability
		if ab != null and ab.kind == &"TRIGGERED" and not ab.unparsed:
			gy_trig = gy_trig or str(ab.trigger.get("zone", "")) == "GRAVEYARD"
			trig_ons[str(ab.trigger.get("on", ""))] = true
			for also in ab.trigger.get("also_on", []):
				trig_ons[str(also)] = true
		if ab == null or ab.kind != &"STATIC" or ab.unparsed or ab.static_spec.is_empty():
			continue
		var spec: Dictionary = ab.static_spec
		for k in CHAR_KEYS:
			if spec.has(k):
				chars.append(spec)
				break
		if spec.has("keywords") and spec.get("query") is Dictionary and _asks_size(spec["query"]) \
				and (spec["keywords"] as Array).all(func(k) -> bool: return CombatWords.is_rule(str(k))):
			late.append(spec)
		elif spec.has("power") or spec.has("toughness") or spec.has("keywords") or spec.has("lose_keywords"):
			mods.append(spec)
		if (spec.get("keywords", []) as Array).any(func(k) -> bool: return not keyword_abilities(str(k)).is_empty()):
			grant_kws.append(spec)
		if spec.has("grant_tap_mana"):
			grants.append(spec)
		if spec.has("lend_kw") and not bool((spec["lend_kw"].get("cards", {}) as Dictionary).get("self", false)):
			lends.append(spec["lend_kw"])
		if spec.has("ban"):
			bans.append(spec)
		if spec.has("tap_mana"):
			tapmana.append(spec["tap_mana"])
		shields = shields or spec.has("shield")
		if spec.has("damage_mod"):
			dmgmods.append(spec["damage_mod"])
		if spec.has("grant_text"):
			grant_abs.append(spec)
	def.layer_cache = {"n": def.abilities.size(), "late": late, "shields": shields, "dmgmods": dmgmods, "tapmana": tapmana, "char": chars, "mod": mods, "grant": grants, "grant_ab": grant_abs, "grant_kw": grant_kws, "lend": lends, "ban": bans, "trig_ons": trig_ons, "gy_trig": gy_trig, "gy": def.oracle_text.to_lower().contains("is in your graveyard")}
	return def.layer_cache


## What a permanent gives spells and cards outside the battlefield (LentKeywords).
static func lends_of(def: CardDefinition) -> Array:
	return _cached(def, "lend")


## What a permanent keeps players from doing (Bans).
static func bans_of(def: CardDefinition) -> Array:
	return _cached(def, "ban")


## What a permanent does to mana made by tapping something (TapMana).
static func tap_mana_of(def: CardDefinition) -> Array:
	return _cached(def, "tapmana")


## How a permanent changes damage (DamageMods).
static func damage_mods_of(def: CardDefinition) -> Array:
	return _cached(def, "dmgmods")


static func _cached(def: CardDefinition, key: String) -> Array:
	if def.layer_cache.is_empty() or int(def.layer_cache.get("n", -1)) != def.abilities.size():
		return LayerManager.new()._statics_of(def)[key]
	return def.layer_cache[key]


## Abilities read from a granted quote ('Enchanted creature has "{T}: ~ deals 1 damage to any target."'), once per text: "~" in
## them is the permanent that has them.
static var _granted_cache: Dictionary = {}
static var _kw_cache: Dictionary = {}


## The abilities a given keyword stands for ("Other creatures you control have prowess", "gains annihilator 2 until end of turn"): its
## triggers. [] for keywords the rules look up by name (flying, trample, wither).
static func keyword_abilities(keyword: String) -> Array:
	var low := keyword.to_lower()
	if not _kw_cache.has(low):
		var out: Array = []
		if OracleIr.gives_trigger(low):
			var r := OracleIr.new()
			var read: Array = r._keyword_one(low)
			if read.is_empty():
				read = [r._keyword_trigger(low)]
			var loader := IrLoader.new()
			for i in read.size():
				var d: Dictionary = (read[i] as Dictionary).duplicate(true)
				if d.is_empty() or bool((d.get("trigger", {}) as Dictionary).get("enters_with", false)):
					continue
				d["ability_id"] = "given_%s_%d" % [low.replace(" ", "_"), i]
				d["text"] = low.capitalize() if not low.contains(" ") else low.substr(0, 1).to_upper() + low.substr(1)
				var ab: Ability = loader._ability_from(d)
				if ab != null:
					out.append(ab)
		_kw_cache[low] = out
	return _kw_cache[low]


static func granted_abilities(text: String, giver: GameObject = null) -> Array:
	## (an ability that names the card giving it: "Sacrifice Blazing Torch: ...", OracleIr._name_giver)
	if text.contains("@") and giver != null:
		text = RegEx.create_from_string("@\\d*").sub(text, "@%d" % giver.object_id, true)
	if _granted_cache.has(text):
		return _granted_cache[text]
	var d := CardDefinition.new()
	d.name = "~"
	d.type_line = "Creature"
	d.oracle_text = text
	var found: Array = []
	var i := 0
	for a in OracleIr.translate_permanent(d):
		var ab := a as Ability
		if ab == null or ab.unparsed:
			continue
		ab.ability_id = StringName("granted_%d_%d" % [absi(text.hash()), i])
		i += 1
		if text.contains("@") and giver != null and giver.definition is CardDefinition:
			_say_giver(ab, "@%d" % giver.object_id, (giver.definition as CardDefinition).name)
		found.append(ab)
	_granted_cache[text] = found
	return found


## What people read of such an ability has the giver's name.
static func _say_giver(ab: Ability, mark: String, card: String) -> void:
	ab.text = ab.text.replace(mark, card)
	for c in ab.costs:
		if c is AbilityCost and (c as AbilityCost).part.has("text"):
			(c as AbilityCost).part["text"] = str((c as AbilityCost).part["text"]).replace(mark, card)
	for fx in ab.effects:
		if fx is AbilityEffect and (fx as AbilityEffect).params.has("prompt"):
			(fx as AbilityEffect).params["prompt"] = str((fx as AbilityEffect).params["prompt"]).replace(mark, card)


## Some permanent on the battlefield grants abilities to others (so a card without printed triggers may still have one). Worked
## out once per log position: trigger lookups ask it for every permanent and event.
var _grants_seq: int = -1
var _grants_val: bool = false


## (an emblem arrived: look again at who gives abilities)
func forget_grants() -> void:
	_grants_seq = -1


func any_ability_grants(state: GameState) -> bool:
	if state == null or state.zones == null:
		return false
	if state.log != null and state.log.seq() == _grants_seq:
		return _grants_val
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	var val := false
	if bf != null:
		for oid in bf.sources():
			var o: GameObject = state.objects.get(oid)
			if o != null and o.definition is CardDefinition and not ((_statics_of(o.definition as CardDefinition).get("grant_ab", []) as Array).is_empty() \
					and (_statics_of(o.definition as CardDefinition).get("grant_kw", []) as Array).is_empty()):
				val = true
				break
	_grants_seq = state.log.seq() if state.log != null else -1
	_grants_val = val
	return val


## Statics on the battlefield with key `key` that apply to `obj` (Auras on it: doesn't untap, can't attack or block).
func attached_specs(state: GameState, obj: GameObject, key: String) -> Array:
	var out: Array = []
	if state == null or obj == null or state.zones == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return out
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return out
	for oid in bf.sources():
		var src: GameObject = state.objects.get(oid)
		if src == null or src.face_down or not (src.definition is CardDefinition) or (_has_timed_losses(state) and timed_loss(state, src) >= 0):
			continue
		for a in (src.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and not ab.unparsed and ab.static_spec.has(key) and static_applies(state, src, ab.static_spec, obj):
				out.append(ab.static_spec)
	return out


## Total +P/+T and granted keywords from static abilities on the battlefield that apply to `obj`.
## `lost_at`: when `obj` last lost all its abilities (keywords given before that are gone, CR 613.7).
func _static_mods(state: GameState, obj: GameObject, mode: String = "full", lost_at: int = -1) -> Dictionary:
	var mods := {"power": 0, "toughness": 0, "keywords": [], "given": [], "lose_keywords": []}
	if mode == "type":
		return mods
	if state == null or obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD or state.zones == null:
		return mods
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return mods
	for oid in static_sources(state):
		var src: GameObject = state.objects.get(oid)
		if src == null or src.face_down or not (src.definition is CardDefinition):
			continue
		var in_gy := src.zone == EngineEnums.ZoneId.GRAVEYARD
		for spec in _statics_of(src.definition as CardDefinition)["late" if mode == "late" else "mod"]:
			if in_gy != bool(spec.get("from_graveyard", false)):
				continue
			if mode == "kw" and not spec.has("keywords") and not spec.has("lose_keywords"):
				continue
			if not static_applies(state, src, spec, obj) or not stands(state, src, spec):
				continue
			var mult := 1
			## "+1/+1 for each artifact you control", "+X/+X where X is the greatest mana value among your commanders".
			if spec.has("per_counter"):
				mult = int(src.counters.get(str(spec["per_counter"]), 0))
			elif spec.has("per"):
				## ("Each creature you control gets +2/+0 for each Equipment attached to it": counted for each of them)
				mult = Query.count_objects(state, obj if bool(spec.get("per_own", false)) else src, spec["per"])
			elif bool(spec.get("x_commander_mv", false)):
				mult = _commander_max_mv(state, src.controller_id)
			mods["power"] = int(mods["power"]) + int(spec.get("power", 0)) * mult
			mods["toughness"] = int(mods["toughness"]) + int(spec.get("toughness", 0)) * mult
			## "Equipped creature gets +X/+0, where X is the greatest mana value among artifacts you control" (BonusWords)
			for side in ["power", "toughness"]:
				if mode == "full" and spec.has("x_" + side):
					mods[side] = int(mods[side]) + _counted_bonus(state, src, obj if bool(spec.get("x_own", false)) else src, spec["x_" + side])
			var kws: Variant = spec.get("keywords", [])
			if kws is Array and src.timestamp >= lost_at:
				for kw in kws:
					var now_kw := settled_keyword(str(kw), src)
					if now_kw == "":
						continue
					(mods["keywords"] as Array).append(now_kw)
					(mods["given"] as Array).append([src.timestamp, now_kw])
			## "Enchanted creature gets -2/-0 and loses flying." (layer 6)
			for lk in spec.get("lose_keywords", []):
				(mods["lose_keywords"] as Array).append([src.timestamp, str(lk)])
	return mods


## Bonuses being worked out now: two that count each other's creatures would never end.
var _counting_bonus: Dictionary = {}


## How much `src` gives when what it says counts something, seen from `from` (itself, or the creature getting it). `amount`: see
## AbilityExecutor._value.
func _counted_bonus(state: GameState, src: GameObject, from: GameObject, amount: Dictionary) -> int:
	var eng: Variant = state.engine.get_ref() if state.engine != null else null
	var key := "%d:%d" % [src.object_id, from.object_id]
	if eng == null or _counting_bonus.has(key):
		return 0
	_counting_bonus[key] = true
	var n := int(eng.amount_now(from, amount))
	_counting_bonus.erase(key)
	return n


## Everything whose static abilities count: permanents, emblems, and the cards that work from a graveyard ("as long as ~ is in your
## graveyard", Anger). A static says which it is with `from_graveyard`.
func static_sources(state: GameState) -> Array:
	var out: Array = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).sources().duplicate()
	for pid in state.players.size():
		var gy: Zone = state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, pid)
		if gy != null:
			for gid in gy.object_ids:
				var gobj: GameObject = state.objects.get(gid)
				if gobj != null and gobj.definition is CardDefinition and bool(_statics_of(gobj.definition as CardDefinition).get("gy", false)):
					out.append(gid)
	return out


## Does the static ability `spec` of permanent `src` apply to `obj`?
func static_applies(state: GameState, src: GameObject, spec: Dictionary, obj: GameObject) -> bool:
	var cond: Variant = spec.get("condition", {})
	if cond is Dictionary and not condition_met(state, src, cond):
		return false
	var scope := str(spec.get("scope", "SELF"))
	match scope:
		"SELF":
			return src.object_id == obj.object_id
		## (Equipment only stays on a creature, CR 704.5n: also one that's a creature for now, a crewed Vehicle)
		"EQUIPPED", "ENCHANTED":
			return src.attached_to == obj.object_id and obj.zone == EngineEnums.ZoneId.BATTLEFIELD
		## Soulbond (CR 702.95): "As long as ~ is paired with another creature, both creatures have flying." - it and its partner.
		"PAIRED":
			if src.paired_with == 0:
				return false
			var partner: GameObject = state.objects.get(src.paired_with)
			if partner == null or partner.zone != EngineEnums.ZoneId.BATTLEFIELD or partner.paired_with != src.object_id:
				return false
			return obj.object_id == src.object_id or obj.object_id == partner.object_id
		"OTHERS":
			if src.object_id == obj.object_id:
				return false
		"ALL":
			pass
		_:
			return false
	var q: Variant = spec.get("query", {})
	if q is Dictionary and not (q as Dictionary).is_empty():
		return Query._matches(obj, src, q)
	return true


## "This creature can't attack or block unless you control seven or more lands."
func combat_restricted(state: GameState, obj: GameObject, attacking: bool = false) -> bool:
	if obj == null or not (obj.definition is CardDefinition):
		return false
	## "Enchanted creature can't attack or block." (also "can't attack" only, "can't block" only) from an Aura on it.
	for spec in attached_specs(state, obj, "cant_attack_block"):
		return true
	for spec in attached_specs(state, obj, "cant_attack" if attacking else "cant_block"):
		return true
	for a in (obj.definition as CardDefinition).abilities:
		var ab := a as Ability
		if ab == null or ab.kind != &"STATIC" or not ab.static_spec.has("cant_attack_block_unless"):
			continue
		var need: Dictionary = ab.static_spec["cant_attack_block_unless"]
		if need.has("lands"):
			var lands := Query.count_objects(state, obj, {"controller": "SOURCE_CONTROLLER", "type": "land"})
			if lands < int(need["lands"]):
				return true
		if need.has("other_power_min"):
			var bigger := false
			var cbf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
			if cbf != null:
				for coid in cbf.object_ids:
					var co: GameObject = state.objects.get(coid)
					if co != null and co.object_id != obj.object_id and co.controller_id == obj.controller_id and _is_creature_line(str(snapshot(state, co).get("type_line", ""))) \
							and int(snapshot(state, co).get("power", 0)) >= int(need["other_power_min"]):
						bigger = true
						break
			if not bigger:
				return true
		if need.has("permanents"):
			## "Unless you have the city's blessing": ten permanents, and once gained it stays (CR 702.131c).
			if need.get("permanents") == 10:
				if not citys_blessing(state, obj.controller_id):
					return true
			elif Query.count_objects(state, obj, {"controller": "SOURCE_CONTROLLER"}) < int(need["permanents"]):
				return true
	return false


## Does `pid` have the city's blessing? Ten or more permanents earns it, and it is never lost again.
static func citys_blessing(state: GameState, pid: int) -> bool:
	if pid < 0 or pid >= state.players.size():
		return false
	var p: PlayerState = state.players[pid]
	if p.citys_blessing:
		return true
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	var n := 0
	if bf != null:
		for oid in bf.object_ids:
			var o: GameObject = state.objects.get(oid)
			if o != null and o.controller_id == pid:
				n += 1
	if n >= 10:
		p.citys_blessing = true
	return p.citys_blessing


func _type_line_of(obj: GameObject) -> String:
	return (obj.definition as CardDefinition).type_line if obj.definition is CardDefinition else ""


## A copying with an end is over: the permanent is what it was before.
static func end_copy(o: GameObject) -> void:
	## (a Clone stays the copy it entered as: only its own printed card ends the copying)
	if o.printed_def == o.marks["copy_revert"]:
		o.printed_def = null
	o.definition = o.marks["copy_revert"]
	o.marks.erase("copy_revert")
	o.marks.erase("copy_until")


## Triggers that last "this turn" (eot) or "until your next turn" (`turn_of` begins their turn) are over.
func end_watches(state: GameState, eot: bool, turn_of: int = -1) -> void:
	if state.watches.is_empty():
		return
	var still: Array = []
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	for w in state.watches:
		if (eot and bool(w.eot)) or (turn_of >= 0 and int(w.until_turn_of) == turn_of):
			bf.emblem_ids.erase(int(w.object_id))
		else:
			still.append(w)
	state.watches = still
	forget_grants()


## "This combat" is over.
func clear_until_combat(state: GameState) -> void:
	state.effects = state.effects.filter(func(e: Variant) -> bool: return not (e is ContinuousEffect and (e as ContinuousEffect).until_combat))


func clear_until_eot(state: GameState) -> void:
	end_watches(state, true)
	## "~ becomes a copy of target creature until end of turn" ends: the permanent is itself again.
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf != null:
		for oid in bf.object_ids:
			var o: GameObject = state.objects.get(oid)
			if o != null and o.marks.has("copy_revert") and not o.marks.has("copy_until"):
				end_copy(o)

	var kept: Array = []
	for e in state.effects:
		if e is ContinuousEffect and (e as ContinuousEffect).until_eot:
			continue
		kept.append(e)
	state.effects = kept


func _affects(state: GameState, fx: ContinuousEffect, obj: GameObject) -> bool:
	if obj == null:
		return false
	if fx.object_ids.is_empty() and fx.query.is_empty():
		return true
	if fx.object_ids.has(obj.object_id):
		return true
	if not fx.query.is_empty():
		var source: GameObject = state.objects.get(fx.source_id) as GameObject
		return Query._matches(obj, source, fx.query)
	return false


## "Protection from the chosen color", "Protection from creatures of the chosen type": the keyword with what `src` chose in its place.
## "" while nothing is chosen.
static func settled_keyword(kw: String, src: GameObject) -> String:
	if not kw.contains(" the chosen "):
		## ("can't attack you": the player who controls what says so)
		return kw if src == null or not CombatWords.is_rule(kw) else CombatWords.settle(kw, src.controller_id, src)
	if kw.contains("the chosen color"):
		if src == null or src.chosen_color == "":
			return ""
		const WORDS := {"W": "white", "U": "blue", "B": "black", "R": "red", "G": "green"}
		var hue := str(WORDS.get(src.chosen_color, src.chosen_color))
		## ("can't be blocked by creatures of the chosen color")
		return kw.replace("creatures of the chosen color", hue + " creatures").replace("the chosen color", hue)
	if kw.contains("creatures of the chosen type"):
		return "" if src == null or src.chosen_type == "" else kw.replace("creatures of the chosen type", src.chosen_type + " creatures")
	return ""


## Every counter that changes power and toughness (CR 122.1a, 613.4c): +1/+1, -1/-1, and the odd ones (+1/+0, -0/-1, +2/+2).
static func _counter_delta(obj: GameObject) -> Vector2i:
	var by := Vector2i.ZERO
	for k in obj.counters:
		var nm := str(k)
		if (nm.begins_with("+") or nm.begins_with("-")) and nm.contains("/"):
			var n := int(obj.counters[k])
			by += Vector2i(int(nm.get_slice("/", 0)) * n, int(nm.get_slice("/", 1)) * n)
	return by


func _is_creature_line(type_line: String) -> bool:
	return type_line.contains("Creature")


func _subtypes_of(type_line: String) -> PackedStringArray:
	var parts := type_line.split("—")
	if parts.size() < 2:
		return PackedStringArray()
	var right := parts[parts.size() - 1].strip_edges()
	if right == "":
		return PackedStringArray()
	return PackedStringArray(right.split(" ", false))


## The creature types among some subtypes (`keep`), or everything but them.
func _only_creature_types(subtypes: PackedStringArray, keep: bool) -> PackedStringArray:
	var out := PackedStringArray()
	for s in subtypes:
		if SubtypeDb.is_creature_type(s) == keep:
			out.append(s)
	return out


func _with_subtypes(type_line: String, subtypes: PackedStringArray) -> String:
	var parts := type_line.split("—")
	var left := parts[0].strip_edges() if not parts.is_empty() else type_line
	if subtypes.is_empty():
		return left
	return "%s — %s" % [left, " ".join(subtypes)]



## Conditions a static ability can have (CR 611.3a "as long as ..."):
##   controls {query}, min n          you control at least n matching permanents
##   celebration n                    n or more nonland permanents entered under your control this turn
##   opp_poison_min n                 an opponent has n or more poison counters (corrupted)
##   monarch true / false             you are (are not) the monarch
var _measuring: bool = false


## What the event of the trigger being checked is about ("if five or more mana was spent to cast that spell"): set by condition_about.
var event_object: GameObject = null


## condition_met for a triggered ability or its effect: `about` is the object the event is about (ctx.object_id).
func condition_about(state: GameState, src: GameObject, cond: Dictionary, about: GameObject, ctx: Dictionary = {}) -> bool:
	var was := event_object
	var was_ctx := event_ctx
	event_object = about
	event_ctx = ctx
	var ok := condition_met(state, src, cond)
	event_object = was
	event_ctx = was_ctx
	return ok


## What the ability resolving now has done so far (StackEntry.ctx), for conditions about it ("if a land card was milled this way").
var event_ctx: Dictionary = {}


func condition_met(state: GameState, src: GameObject, cond: Dictionary) -> bool:
	if cond.is_empty():
		return true
	## Two conditions, both needed ("if you control an Urza's Mine and an Urza's Tower")
	for part in cond.get("all", []):
		if not condition_met(state, src, part as Dictionary):
			return false
	## One of several is enough ("if you control a Desert or there is a Desert card in your graveyard")
	if cond.get("any") is Array and not (cond["any"] as Array).any(func(part: Variant) -> bool: return condition_met(state, src, part as Dictionary)):
		return false
	## About the spell or permanent the trigger is about, not the source.
	if cond.has("of_trigger") and (event_object == null or not condition_met(state, event_object, cond["of_trigger"] as Dictionary)):
		return false
	## ("if it was attacking": the permanent that left, as it last was)
	if cond.has("left_was"):
		var gone: Variant = event_ctx.get("was")
		if not (gone is GameObject) or not Query._matches(gone, src if src != null else gone, cond["left_was"] as Dictionary):
			return false
	if cond.has("milled"):
		var hits := 0
		for mlo in event_ctx.get("milled_taken" if bool(cond.get("taken", false)) else "milled_cards", []):
			if Query._matches(mlo, src if src != null else mlo, cond["milled"] as Dictionary):
				hits += 1
		if hits < int(cond.get("n_min", 1)):
			return false
	## "if ~ entered this turn" / "as long as ~ is attacking": the permanent itself matches a query
	if cond.has("self_is") and (src == null or not Query._matches(src, src, cond["self_is"] as Dictionary)):
		return false
	## "if ~ attacked or blocked this combat" / "... this turn"
	if cond.has("fought"):
		var fought := src != null and (int(src.marks.get("fought_turn", -1)) == state.turn_number if str(cond["fought"]) == "TURN" \
			else state.combat is CombatState and int(src.marks.get("fought_in", 0)) == (state.combat as CombatState).get_instance_id())
		if not fought:
			return false
	if cond.has("attacked_itself") and (src != null and src.attacked_turn == state.turn_number) != bool(cond["attacked_itself"]):
		return false
	## "if ~ was cast using teamwork": a choice made as it was cast (KeywordRules marks)
	if cond.has("mark") and (src == null or not src.marks.has(str(cond["mark"]))):
		return false
	## "if at least four mana was spent to cast it" / "if {W}{W} was spent to cast it" (GameObject.mana_spent, marks.spent_amounts)
	if cond.has("spent_total_min") and (src == null or src.mana_spent < int(cond["spent_total_min"])):
		return false
	if cond.has("spent_each"):
		var paid_with: Dictionary = src.marks.get("spent_amounts", {}) if src != null else {}
		for sc0 in cond["spent_each"]:
			if int(paid_with.get(str(sc0), 0)) < int((cond["spent_each"] as Dictionary)[sc0]):
				return false
	## "if that spell's mana value is 5 or greater" / "if that spell was kicked"
	if cond.has("is") and (src == null or not Query._matches(src, src, cond["is"] as Dictionary)):
		return false
	if cond.has("was_kicked") and (src == null or src.kicked <= 0):
		return false
	## "When an opponent has 10 or less life, ..." (Lurking Jackals)
	if cond.has("opp_life"):
		var ol: Dictionary = cond["opp_life"]
		if not state.players.any(func(op: PlayerState) -> bool:
				return src != null and op.player_id != src.controller_id and not op.lost and op.life <= int(ol.get("max", 1 << 30)) and op.life >= int(ol.get("min", -(1 << 30)))):
			return false
	## "if it was kicked with its {2}{U} kicker" (Sunscape Battlemage) / "if it was kicked twice"
	if cond.has("kicked_with") and (src == null or not (src.marks.get("kick_paid", []) as Array).has(str(cond["kicked_with"]))):
		return false
	if cond.has("kicked_min") and (src == null or src.kicked < int(cond["kicked_min"])):
		return false
	## "if two or more colors of mana were spent to cast it"
	if cond.has("spent_colors_min") and (src == null or src.colors_spent.size() < int(cond["spent_colors_min"])):
		return false
	## "When you cast this spell from your hand, ..."
	if cond.has("cast_zone") and (src == null or src.cast_from != int(EngineEnums.ZoneId.get(str(cond["cast_zone"]), -2))):
		return false
	## "if it wasn't cast" (CR 601: a permanent that came from a spell knows where it was cast from)
	if cond.has("was_cast") and (src == null or src.cast_from < 0):
		return false
	var pid := src.controller_id if src != null else -1
	if cond.has("controls"):
		var need := int(cond.get("min", 1))
		if Query.count_objects(state, src, cond["controls"]) < need:
			return false
		## ("with different names")
		if cond.has("unlike"):
			var names := {}
			for uid in state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
				var uo: GameObject = state.objects.get(uid)
				if uo != null and uo.definition is CardDefinition and Query._matches(uo, src if src != null else uo, cond["controls"]):
					names[(uo.definition as CardDefinition).name] = true
			if names.size() < need:
				return false
	if cond.has("celebration"):
		if pid < 0 or pid >= state.players.size() or state.players[pid].nonland_entered_this_turn < int(cond["celebration"]):
			return false
	if cond.has("opp_poison_min"):
		var hit := false
		for p in state.players:
			if p.player_id != pid and not p.lost and p.poison >= int(cond["opp_poison_min"]):
				hit = true
		if not hit:
			return false
	if cond.has("monarch") and (state.monarch_id == pid) != bool(cond["monarch"]):
		return false
	## Class (CR 716): a Class is level 1 until it gains level counters; "class_level N" = at level N or higher,
	## "class_level_is N" = exactly at level N (the level-up ability).
	if src != null and cond.has("class_level") and 1 + int(src.counters.get("level", 0)) < int(cond["class_level"]):
		return false
	## "~ gets +2/+2 as long as it's attacking."
	if src != null and cond.has("attacking") and (not (state.combat is CombatState) or not (state.combat as CombatState).attacker_ids.has(src.object_id)):
		return false
	## "~ has first strike as long as it's blocking." (a blocker in this combat)
	if src != null and cond.has("blocking"):
		var blocking := false
		if state.combat is CombatState:
			for grp in (state.combat as CombatState).blockers.values():
				if grp is Array and (grp as Array).has(src.object_id):
					blocking = true
		if not blocking:
			return false
	## Level up / station bands (CR 711, 721): the permanent's level or charge counters are within [min, max] (max -1 = no top).
	if src != null and cond.has("counter_band"):
		var cb: Dictionary = cond["counter_band"]
		var cn := int(src.counters.get(str(cb.get("name", "level")), 0))
		if cn < int(cb.get("min", 0)) or (int(cb.get("max", -1)) >= 0 and cn > int(cb["max"])):
			return false
	## "~ has hexproof as long as it's untapped."
	if src != null and cond.has("untapped") and src.tapped == bool(cond["untapped"]):
		return false
	## "Whenever ~ attacks while saddled" (CR 702.171b: saddled until end of turn).
	if src != null and cond.has("saddled") and (int(src.marks.get("saddled_turn", -1)) == state.turn_number) != bool(cond["saddled"]):
		return false
	## Timing ("Cast ~ only during combat", OracleIr.cast_timing): the current step within [step_min, step_max].
	if cond.has("step_min") and int(state.step) < int(cond["step_min"]):
		return false
	if cond.has("step_max") and int(state.step) > int(cond["step_max"]):
		return false
	## "... only if you've been attacked this step": a creature is attacking you.
	if cond.has("attacked_me"):
		var hit := false
		if state.combat is CombatState:
			var cs := state.combat as CombatState
			for aid in cs.attacker_ids:
				if int(cs.defenders.get(aid, cs.defending_player_id)) == pid:
					hit = true
		if hit != bool(cond["attacked_me"]):
			return false
	## "~ has defender as long as it's a Wall." (types only: no static effects, so a static can't ask about itself)
	if src != null and cond.has("self_subtype"):
		var subs_now: Variant = snapshot(state, src, "type").get("subtypes", PackedStringArray())
		if not (subs_now is PackedStringArray) or not (subs_now as PackedStringArray).has(str(cond["self_subtype"])):
			return false
	## "As long as your devotion to black [and red] is less than five" (CR 700.5): the mana symbols of those colors in the mana costs
	## of permanents you control (a hybrid symbol counts once).
	if cond.has("devotion_lt") and pid >= 0:
		var dv: Dictionary = cond["devotion_lt"]
		var colors: Array = dv.get("colors", [])
		var devotion := 0
		var bfd: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
		if bfd != null:
			for doid in bfd.object_ids:
				var dob: GameObject = state.objects.get(doid)
				if dob == null or dob.controller_id != pid or not (dob.definition is CardDefinition) or dob.face_down:
					continue
				for sym in RegEx.create_from_string("\\{([^}]+)\\}").search_all((dob.definition as CardDefinition).mana_cost):
					var parts := (sym as RegExMatch).get_string(1).split("/")
					for c in colors:
						if parts.has(str(c)):
							devotion += 1
							break
		if devotion >= int(dv.get("n", 0)):
			return false
	## "If ~ was kicked, ..." (CR 702.33): the kicker cost was paid for this permanent's spell.
	## "If X is 5 or more, ..." on the spell itself (Banefire)
	## "there are thirty or more counters among artifacts and creatures you control", "you attacked with a Hero this turn"
	if cond.has("amount"):
		var amt_eng: Variant = state.engine.get_ref() if state.engine != null else null
		var amt_n := int(amt_eng.amount_now(src, cond["amount"])) if amt_eng != null and src != null else 0
		if amt_n < int(cond.get("n_min", 0)) or (cond.has("n_max") and amt_n > int(cond["n_max"])):
			return false
	if cond.has("x_min") and (src == null or src.x_paid < int(cond["x_min"])):
		return false
	if src != null and cond.has("kicked") and (src.kicked > 0) != bool(cond["kicked"]):
		return false
	## "Cast ~ only if you've cast another spell this turn."
	if cond.has("spells_cast_min") and (pid < 0 or pid >= state.players.size() or state.players[pid].spells_this_turn.size() < int(cond["spells_cast_min"])):
		return false
	## "if you've cast a noncreature / an instant or sorcery spell this turn": {kind, n}
	if cond.get("spells_kind_min") is Dictionary:
		if pid < 0 or pid >= state.players.size():
			return false
		var sk: Dictionary = cond["spells_kind_min"]
		var kind := str(sk.get("kind", ""))
		var sn := 0
		var last_hit := false
		for types in state.players[pid].spells_this_turn:
			var ts: Array = types if types is Array else []
			var hit := ts.has(kind) if kind != "instant or sorcery" else (ts.has("instant") or ts.has("sorcery"))
			if kind == "noncreature":
				hit = not ts.has("creature")
			elif kind == "spell":
				hit = true
			if hit:
				sn += 1
			last_hit = hit
		## "another": a permanent that was cast this turn and is on the battlefield is one of those spells itself (its ETB, Dream
		## Thief); a spell still being cast (a cost reduction) isn't counted yet. (Its own spell is the last one of its kind.)
		if bool(sk.get("another", false)) and src != null and last_hit \
				and ((src.zone == EngineEnums.ZoneId.BATTLEFIELD and src.cast_from >= 0 and src.summoned_this_turn) \
				or (src.zone == EngineEnums.ZoneId.STACK and bool(src.marks.get("counted as cast", false)))):
			sn -= 1
		if sn < int(sk.get("n", 1)):
			return false
	if src != null and cond.has("class_level_is") and 1 + int(src.counters.get("level", 0)) != int(cond["class_level_is"]):
		return false
	return _more_conditions(state, src, pid, cond)


## The rest of the condition vocabulary (the ability-word family: threshold, delirium, metalcraft, hellbent, raid, morbid,
## revolt, formidable, ferocious, coven, descend, spell mastery ...). Every key present must hold.
##   max n (with controls)            at most n matching (0 = "you don't control any ...")
##   my_turn bool                     it is (is not) your turn
##   life_min / life_max n            your life total
##   hand_min / hand_max n            cards in your hand (hellbent: hand_max 0)
##   graveyard_types_min n            card types among cards in your graveyard (delirium)
##   attacked bool                    you attacked with a creature this turn (raid)
##   creature_died bool               a creature died this turn (morbid)
##   permanent_left bool              a permanent you controlled left the battlefield this turn (revolt)
##   gained_life bool                 you gained life this turn
##   power_total_min n                creatures you control have total power n or more (formidable)
##   power_any_min n                  you control a creature with power n or greater (ferocious)
##   distinct_powers_min n            creatures you control with different powers (coven)
##   paid_has / paid_lacks "Land"      the card discarded or sacrificed as an additional cost was (wasn't) of that type
##   not {cond}                       the nested condition does not hold
func _more_conditions(state: GameState, src: GameObject, pid: int, cond: Dictionary) -> bool:
	if cond.has("day_night") and state.day_night != str(cond["day_night"]):
		return false
	if cond.has("draws_min") and (pid < 0 or state.players[pid].draws_this_turn < int(cond["draws_min"])):
		return false
	if cond.has("crime") and (pid < 0 or (state.players[pid].crime_turn == state.turn_number) != bool(cond["crime"])):
		return false
	if cond.has("graveyard_left") and (pid < 0 or state.players[pid].graveyard_left_turn != state.turn_number):
		return false
	## "if you've sacrificed an artifact this turn": the type lines of what the player sacrificed
	if cond.has("sacrificed"):
		var swant := str(cond["sacrificed"])
		if pid < 0 or not state.players[pid].sacrificed_this_turn.any(func(tl) -> bool: return swant == "permanent" or str(tl).to_lower().contains(swant)):
			return false
	if cond.has("opp_graveyard_min") or cond.has("opp_spells_min"):
		var some_opp := false
		for sop in state.players:
			if sop.player_id == pid or sop.lost:
				continue
			var ogz: Zone = state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, sop.player_id)
			if (ogz.object_ids.size() if ogz != null else 0) >= int(cond.get("opp_graveyard_min", 0)) and sop.spells_this_turn.size() >= int(cond.get("opp_spells_min", 0)):
				some_opp = true
		if not some_opp:
			return false
	if cond.has("spells_last_turn_max") and state.spells_last_turn_total > int(cond["spells_last_turn_max"]):
		return false
	if cond.has("player_spells_last_turn_min") and state.spells_last_turn_most < int(cond["player_spells_last_turn_min"]):
		return false
	if cond.has("controls") and cond.has("max") and Query.count_objects(state, src, cond["controls"]) > int(cond["max"]):
		return false
	if cond.has("my_turn") and (state.active_player_id == pid) != bool(cond["my_turn"]):
		return false
	## "as long as ~ is equipped / enchanted / untapped / tapped"
	## "as long as ~'s power is 4 or greater": its power now. While that is being worked out the static asking doesn't count itself
	## in, so the question can't go round in circles.
	if cond.has("self_pt"):
		if src == null or _measuring:
			return false
		var want: Dictionary = cond["self_pt"]
		_measuring = true
		var now := int(snapshot(state, src).get(str(want.get("stat", "power")), 0))
		_measuring = false
		if (want.has("min") and now < int(want["min"])) or (want.has("max") and now > int(want["max"])):
			return false
	## "as long as ~ is monstrous" (CR 701.37b: a designation, GameObject.marks)
	if cond.has("self_mark") and (src == null or not bool(src.marks.get(str(cond["self_mark"]), false))):
		return false
	## "as long as ~ is paired with another creature" (soulbond, CR 702.95)
	if cond.has("self_paired"):
		var spo: GameObject = state.objects.get(src.paired_with) if src != null and src.paired_with != 0 else null
		if (spo != null and spo.zone == EngineEnums.ZoneId.BATTLEFIELD) != bool(cond["self_paired"]):
			return false
	if cond.has("self_state"):
		if src == null:
			return false
		match str(cond["self_state"]):
			"untapped":
				if src.tapped:
					return false
			"tapped":
				if not src.tapped:
					return false
			"equipped", "enchanted", "enchanted_or_equipped":
				var sst := str(cond["self_state"])
				var has_one := false
				var sbf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) if state.zones != null else null
				if sbf != null:
					for aid in sbf.object_ids:
						var att: GameObject = state.objects.get(aid)
						if att == null or att.attached_to != src.object_id or not (att.definition is CardDefinition):
							continue
						var atl := (att.definition as CardDefinition).type_line
						if (sst != "enchanted" and atl.contains("Equipment")) or (sst != "equipped" and atl.contains("Aura")):
							has_one = true
							break
				if not has_one:
					return false
	## "as long as ~ has a counter on it" (any kind)
	if cond.has("self_any_counter"):
		var anyc := false
		if src != null:
			for ck in src.counters.keys():
				if int(src.counters[ck]) > 0:
					anyc = true
					break
		if anyc != bool(cond["self_any_counter"]):
			return false
	## "as long as it's attacking alone" (Dream Prowler): the only attacker.
	if cond.has("attacking_alone"):
		var acs: CombatState = state.combat as CombatState if state.combat is CombatState else null
		if src == null or acs == null or acs.attacker_ids.size() != 1 or int(acs.attacker_ids[0]) != src.object_id:
			return false
	## "as long as it has a divinity counter on it" (the Myojin)
	if cond.has("self_counter") and (src == null or int(src.counters.get(str(cond["self_counter"]), 0)) <= 0):
		return false
	## "if it's the first combat phase of the turn" (CR 500.8: an additional combat phase is not the first one)
	if cond.has("first_combat") and state.combats_this_turn > 1:
		return false
	var me: PlayerState = state.players[pid] if pid >= 0 and pid < state.players.size() else null
	if me != null:
		if cond.has("life_min") and me.life < int(cond["life_min"]):
			return false
		if cond.has("life_max") and me.life > int(cond["life_max"]):
			return false
		if cond.has("life_exact") and me.life != int(cond["life_exact"]):
			return false
		if cond.has("attacked") and me.attacked_this_turn != bool(cond["attacked"]):
			return false
		## "during any turn you attacked with a Rogue" / "... with ~"
		if cond.has("attacked_with") and not state.attacks_this_turn.any(func(a: Dictionary) -> bool:
				return int(a["controller"]) == me.player_id and ((src != null and int(a["id"]) == src.object_id) if str(cond["attacked_with"]) == "SELF" \
					else cond["attacked_with"] is Dictionary and Query._matches(a["obj"], src, cond["attacked_with"]))):
			return false
		if cond.has("descended") and me.descended_this_turn != bool(cond["descended"]):
			return false
		if cond.has("permanent_left") and (me.permanents_left_this_turn > 0) != bool(cond["permanent_left"]):
			return false
		if cond.has("gained_life") and (me.life_gained_this_turn > 0) != bool(cond["gained_life"]):
			return false
	## "if ~'s additional cost was paid" / "if you revealed a Dragon card or controlled a Dragon as you cast ~" (KeywordRules.mark_cast)
	if cond.has("cost_paid") and (src != null and src.marks.has("cost")) != bool(cond["cost_paid"]):
		return false
	if cond.has("cost_shown") and (src != null and (src.marks.has("cost") or src.marks.has("cost_had"))) != bool(cond["cost_shown"]):
		return false
	if cond.has("paid_has") or cond.has("paid_lacks"):
		var paid: Array = src.marks.get("paid_types", []) if src != null else []
		var hit := false
		for tl in paid:
			if str(tl).contains(str(cond.get("paid_has", cond.get("paid_lacks", "")))):
				hit = true
		if cond.has("paid_has") and not hit:
			return false
		if cond.has("paid_lacks") and (hit or paid.is_empty()):
			return false
	## "An opponent has more life than you" / "controls more creatures (lands) than you".
	if me != null and (cond.has("opp_more_life") or cond.has("opp_more_creatures") or cond.has("opp_more_lands")):
		var bf2: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
		var mine_c := 0
		var mine_l := 0
		var opp_c := {}
		var opp_l := {}
		if bf2 != null:
			for boid in bf2.object_ids:
				var bo: GameObject = state.objects.get(boid)
				if bo == null or not (bo.definition is CardDefinition):
					continue
				if Query._matches(bo, bo, {"type": "creature"}):
					if bo.controller_id == pid:
						mine_c += 1
					else:
						opp_c[bo.controller_id] = int(opp_c.get(bo.controller_id, 0)) + 1
				if Query._matches(bo, bo, {"type": "land"}):
					if bo.controller_id == pid:
						mine_l += 1
					else:
						opp_l[bo.controller_id] = int(opp_l.get(bo.controller_id, 0)) + 1
		var more_life := false
		var more_c := false
		var more_l := false
		for op2 in state.players:
			if op2.player_id == pid or op2.lost:
				continue
			more_life = more_life or op2.life > me.life
			more_c = more_c or int(opp_c.get(op2.player_id, 0)) > mine_c
			more_l = more_l or int(opp_l.get(op2.player_id, 0)) > mine_l
		if cond.has("opp_more_life") and more_life != bool(cond["opp_more_life"]):
			return false
		if cond.has("opp_more_creatures") and more_c != bool(cond["opp_more_creatures"]):
			return false
		if cond.has("opp_more_lands") and more_l != bool(cond["opp_more_lands"]):
			return false
	## "You control your commander" (lieutenant, Angelic Field Marshal), "7 life more than your starting life total", turn count.
	if cond.has("controls_commander") and me != null:
		var has_cmd := false
		for cid in me.commander_ids:
			var cobj: GameObject = state.objects.get(int(cid))
			if cobj != null and cobj.zone == EngineEnums.ZoneId.BATTLEFIELD and cobj.controller_id == pid:
				has_cmd = true
		if has_cmd != bool(cond["controls_commander"]):
			return false
	## "your life total is less than or equal to half your starting life total" (Myrkul, the Lost Caverns' "Ashen" cards)
	if me != null and cond.has("life_half_or_less") and me.life * 2 > (state.rules.starting_life if state.rules != null else 40):
		return false
	if me != null and cond.has("life_over_start") and me.life < (state.rules.starting_life if state.rules != null else 40) + int(cond["life_over_start"]):
		return false
	if me != null and cond.has("own_turns_min") and me.turns_taken < int(cond["own_turns_min"]):
		return false
	## "If none of those creatures attacked you" (Firemane Commando).
	if cond.has("no_attacker_at_me") and state.combat is CombatState:
		var cs := state.combat as CombatState
		var at_me := false
		for aid in cs.attacker_ids:
			if int(cs.defenders.get(aid, cs.defending_player_id)) == pid:
				at_me = true
		if at_me == bool(cond["no_attacker_at_me"]):
			return false
	## Padeem: "you control the artifact with the greatest mana value or tied for the greatest".
	if cond.has("greatest_artifact") and me != null:
		var best_mine := -1
		var best_all := -1
		var bfa: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
		if bfa != null:
			for aoid in bfa.object_ids:
				var ao: GameObject = state.objects.get(aoid)
				if ao == null or not (ao.definition is CardDefinition) or not (ao.definition as CardDefinition).type_line.contains("Artifact"):
					continue
				var amv := (ao.definition as CardDefinition).cmc
				best_all = maxi(best_all, amv)
				if ao.controller_id == pid:
					best_mine = maxi(best_mine, amv)
		if (best_mine >= 0 and best_mine >= best_all) != bool(cond["greatest_artifact"]):
			return false
	## Thickest in the Thicket: "you control the creature with the greatest power or tied for the greatest power".
	if cond.has("greatest_power") and me != null:
		var power_mine := -9999
		var power_all := -9999
		var bfg: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
		if bfg != null:
			for goid in bfg.object_ids:
				var go: GameObject = state.objects.get(goid)
				if go == null or not (go.definition is CardDefinition) or not (go.definition as CardDefinition).is_creature():
					continue
				var gp := int(snapshot(state, go).get("power", 0))
				power_all = maxi(power_all, gp)
				if go.controller_id == pid:
					power_mine = maxi(power_mine, gp)
		if (power_mine > -9999 and power_mine >= power_all) != bool(cond["greatest_power"]):
			return false
	## Adamant: "if at least three blue mana was spent to cast this spell" / "... three mana of the same color" (the spell, or the
	## permanent it became: marks.spent_amounts by color letter)
	if cond.has("spent_min") and src != null:
		var sm: Dictionary = cond["spent_min"]
		var amounts: Dictionary = src.marks.get("spent_amounts", {})
		var need_n := int(sm.get("n", 3))
		if bool(sm.get("same", false)):
			var best := 0
			for ck in ["W", "U", "B", "R", "G"]:
				best = maxi(best, int(amounts.get(ck, 0)))
			if best < need_n:
				return false
		elif int(amounts.get(str(sm.get("color", "")), 0)) < need_n:
			return false
	## "Then if it has three or more +1/+1 counters on it" (the Ordeals): counters on the creature the source is attached to.
	if cond.has("of_moved"):
		var moved_o: GameObject = state.objects.get(int(event_ctx.get("last_moved", 0)))
		if moved_o == null or not condition_met(state, moved_o, cond["of_moved"] as Dictionary):
			return false
	if cond.has("host_is") and src != null:
		var on: GameObject = state.objects.get(src.attached_to) if src.attached_to != 0 else null
		if on == null or not Query._matches(on, src, cond["host_is"]):
			return false
	if cond.has("attached_counters") and src != null:
		var ac: Dictionary = cond["attached_counters"]
		var host: GameObject = state.objects.get(src.attached_to) if src.attached_to != 0 else null
		if host == null or int(host.counters.get(str(ac.get("name", "+1/+1")), 0)) < int(ac.get("min", 1)):
			return false
	## "As long as ~ has four or more +1/+1 counters on it": counters on the source itself.
	if cond.has("self_counters") and src != null:
		var sc: Dictionary = cond["self_counters"]
		if str(sc.get("name", "")) == "*":
			var all_counters := 0
			for cname in src.counters:
				all_counters += int(src.counters[cname])
			if all_counters < int(sc.get("min", 1)):
				return false
		elif int(src.counters.get(str(sc.get("name", "+1/+1")), 0)) < int(sc.get("min", 1)):
			return false
	if me != null and cond.has("gained_life_min") and me.life_gained_this_turn < int(cond["gained_life_min"]):
		return false
	if cond.has("opp_lost_life"):
		var lost := false
		for op in state.players:
			if op.player_id != pid and op.life_lost_this_turn > 0:
				lost = true
		if lost != bool(cond["opp_lost_life"]):
			return false
	if cond.has("creature_died") and (state.creatures_died_this_turn > 0) != bool(cond["creature_died"]):
		return false
	if cond.has("creatures_died_min") and state.creatures_died_this_turn < int(cond["creatures_died_min"]):
		return false
	if cond.has("opp_noncombat_damaged"):
		var burned := false
		for bp in state.players:
			if bp.player_id != pid and bp.noncombat_damaged_turn == state.turn_number:
				burned = true
		if burned != bool(cond["opp_noncombat_damaged"]):
			return false
	if cond.has("more_life_than_opp") and me != null:
		var ahead := false
		for lp in state.players:
			if lp.player_id != pid and not lp.lost and lp.life < me.life:
				ahead = true
		if ahead != bool(cond["more_life_than_opp"]):
			return false
	if cond.has("opp_more_hand") or cond.has("player_hand"):
		var hands := {}
		for hp in state.players:
			if not hp.lost:
				var hz: Zone = state.zones.get_zone(EngineEnums.ZoneId.HAND, hp.player_id)
				hands[hp.player_id] = hz.object_ids.size() if hz != null else 0
		if cond.has("opp_more_hand"):
			var bigger := false
			for hk in hands:
				if int(hk) != pid and int(hands[hk]) > int(hands.get(pid, 0)):
					bigger = true
			if bigger != bool(cond["opp_more_hand"]):
				return false
		if cond.has("player_hand"):
			var hspec: Dictionary = cond["player_hand"]
			var who := str(hspec.get("who", "ANY"))
			var asked := 0
			var fit := 0
			for hk2 in hands:
				if who.contains("OPPONENT") and int(hk2) == pid:
					continue
				asked += 1
				if int(hands[hk2]) >= int(hspec.get("min", 0)) and int(hands[hk2]) <= int(hspec.get("max", 1 << 30)):
					fit += 1
			if fit == 0 or (who.begins_with("EACH") and fit < asked):
				return false
	if cond.has("hand_min") or cond.has("hand_max"):
		var hand := Query.count_objects(state, src, {"zone": "HAND"})
		if cond.has("hand_min") and hand < int(cond["hand_min"]):
			return false
		if cond.has("hand_max") and hand > int(cond["hand_max"]):
			return false
	if cond.has("graveyard_types_min"):
		var kinds := {}
		var gy: Zone = state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, pid)
		if gy != null:
			for oid in gy.object_ids:
				var g: GameObject = state.objects.get(oid)
				if g != null and g.definition is CardDefinition:
					for t in ["Artifact", "Battle", "Creature", "Enchantment", "Instant", "Kindred", "Land", "Planeswalker", "Sorcery"]:
						if (g.definition as CardDefinition).type_line.contains(t):
							kinds[t] = true
		if kinds.size() < int(cond["graveyard_types_min"]):
			return false
	if cond.has("power_total_min") or cond.has("power_any_min") or cond.has("distinct_powers_min"):
		var total := 0
		var best := 0
		var seen := {}
		var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
		if bf != null:
			for oid2 in bf.object_ids:
				var c: GameObject = state.objects.get(oid2)
				if c == null or c.controller_id != pid or not (c.definition is CardDefinition) or not Query._matches(c, null, {"type": "creature"}):
					continue
				## (its power now, counters and all; while characteristics are being worked out only the printed one is known)
				var pw := power(state, c) if Query.layer_depth == 0 else (int((c.definition as CardDefinition).power) if str((c.definition as CardDefinition).power).is_valid_int() else 0)
				total += pw
				best = maxi(best, pw)
				seen[pw] = true
		if cond.has("power_total_min") and total < int(cond["power_total_min"]):
			return false
		if cond.has("power_any_min") and best < int(cond["power_any_min"]):
			return false
		if cond.has("distinct_powers_min") and seen.size() < int(cond["distinct_powers_min"]):
			return false
	if cond.has("not") and cond["not"] is Dictionary and condition_met(state, src, cond["not"]):
		return false
	return IfRules.holds(self, state, src, pid, cond)


## True when an effect makes `obj` lose all its abilities (Kenrith's Transformation, Imprisoned in the Moon).
func loses_abilities(state: GameState, obj: GameObject) -> bool:
	if state == null or obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return false
	return silence(state, obj) != 0 or _statics_of(obj.definition as CardDefinition)["char"].any(func(s: Dictionary) -> bool:
		return bool(s.get("lose_abilities", false)) and str(s.get("scope", "SELF")) == "SELF" and static_applies(state, obj, s, obj))


## True when some "loses all abilities until end of turn" effect exists (most of the time none: the source loops skip the check).
func _has_timed_losses(state: GameState) -> bool:
	if state == null:
		return false
	for e in state.effects:
		if e is ContinuousEffect and (e as ContinuousEffect).lose_all:
			return true
	return false


## The newest "loses all abilities [until end of turn]" effect on `obj` (its timestamp), -1 when there is none.
func timed_loss(state: GameState, obj: GameObject) -> int:
	var best := -1
	if state == null or obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return best
	for e in state.effects:
		if e is ContinuousEffect and (e as ContinuousEffect).lose_all and _affects(state, e as ContinuousEffect, obj):
			best = maxi(best, (e as ContinuousEffect).timestamp)
	return best


## Statics on the battlefield that change `obj`'s characteristics (not just +N/+N or keywords).
const CHAR_KEYS := ["add_chosen_subtype", "cda_pt", "lose_abilities", "set_type_line", "set_subtypes", "add_subtypes", "base_pt", "imprint_pt", "char_keywords", "lose_types",
	"pt_mv", "land_set", "land_add", "card_set", "card_add", "super_add", "creature_set", "creature_add", "every_type", "subtype_add", "subtype_set", "color_set", "color_add"]


## The newest creature card exiled with an imprint ability of `obj` (Duplicant), or null.
func _imprinted_creature(state: GameState, obj: GameObject) -> GameObject:
	for i in range(obj.imprinted.size() - 1, -1, -1):
		var c: GameObject = state.objects.get(int(obj.imprinted[i]))
		if c != null and c.zone == EngineEnums.ZoneId.EXILE and c.definition is CardDefinition and (c.definition as CardDefinition).is_creature():
			return c
	return null


## The greatest mana value among `pid`'s commanders, wherever they are (Tangleweave Armor).
func _commander_max_mv(state: GameState, pid: int) -> int:
	var best := 0
	for oid in state.objects.keys():
		var o: GameObject = state.objects[oid]
		if o != null and o.is_commander and o.owner_id == pid and o.definition is CardDefinition:
			best = maxi(best, (o.definition as CardDefinition).cmc)
	return best


var _mana_abilities: Dictionary = {}


## A "{T}: Add {C}." mana ability given by an effect (Imprisoned in the Moon).
func _tap_for_mana(mana: String) -> Ability:
	if _mana_abilities.has(mana):
		return _mana_abilities[mana]
	var ab := Ability.new()
	ab.ability_id = StringName("granted_tap_%s" % mana.to_lower().replace("{", "").replace("}", ""))
	ab.kind = &"MANA"
	ab.text = "{T}: Add %s." % mana
	var tap := AbilityCost.new()
	tap.kind = &"TAP"
	ab.costs.append(tap)
	var fx := AbilityEffect.new()
	fx.kind = &"ADD_MANA"
	fx.params = {"mana": mana}
	ab.effects.append(fx)
	_mana_abilities[mana] = ab
	return ab


## The trigger events ("ENTERS_BATTLEFIELD", "DIES" ...) the card has abilities for, as {on: true}: lets the trigger manager skip cards
## that can't possibly care about an event without building their full ability list.
## A triggered ability of this card works while it's in the graveyard ("... return ~ from your graveyard to your hand", CR 113.6k).
func graveyard_trigger(def: CardDefinition) -> bool:
	return bool(_statics_of(def)["gy_trig"])


func trigger_ons(def: CardDefinition) -> Dictionary:
	return _statics_of(def)["trig_ons"]
