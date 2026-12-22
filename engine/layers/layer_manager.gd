class_name LayerManager
extends RefCounted

## CR 613. Printed values stay on CardDefinition. This snapshot is the current characteristics.

## mode "full": everything. "type": the type line, subtypes and keywords from effects only (no +N/+N or keyword statics: "is it a creature?").
## "kw": keywords too, with the keyword-granting statics but without working out power and toughness. These two are what most callers
## ask, and they skip the expensive part of the lookup.
func snapshot(state: GameState, obj: GameObject, mode: String = "full") -> Dictionary:
	return _snapshot_inner(state, obj, mode)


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
	## Characteristic-changing statics (CR 613.1d-f, 613.4b): Auras such as "enchanted creature loses all abilities and
	## is a green Elk creature with base power and toughness 3/3", imprint copies, celebration, impending.
	if obj != null and not obj.face_down and state != null:
		for spec in _char_specs(state, obj):
			var sp: Dictionary = spec
			if bool(sp.get("lose_abilities", false)):
				keywords = PackedStringArray()
			if sp.has("set_type_line"):
				type_line = str(sp["set_type_line"])
				subtypes = _subtypes_of(type_line)
			## "As long as your devotion to black is less than five, ~ isn't a creature." (CR 613.1d: the card type is removed)
			for lt in sp.get("lose_types", []):
				var halves := type_line.split("—")
				var front := (" " + halves[0].strip_edges() + " ").replace(" " + str(lt) + " ", " ").strip_edges()
				type_line = front + ((" — " + halves[1].strip_edges()) if halves.size() > 1 else "")
			if sp.has("set_subtypes"):
				subtypes = PackedStringArray(sp["set_subtypes"])
				type_line = _with_subtypes(type_line, subtypes)
			if sp.has("add_subtypes"):
				for st_name in sp["add_subtypes"]:
					if not subtypes.has(str(st_name)):
						subtypes.append(str(st_name))
				type_line = _with_subtypes(type_line, subtypes)
			## "~ is the chosen type in addition to its other types" (Metallic Mimic).
			if bool(sp.get("add_chosen_subtype", false)) and obj.chosen_type != "" and not subtypes.has(obj.chosen_type):
				subtypes.append(obj.chosen_type)
				type_line = _with_subtypes(type_line, subtypes)
			## Characteristic-defining power / toughness (CR 604.3): "~'s power and toughness are each equal to the number of lands you control".
			if sp.has("cda_pt"):
				var cda: Dictionary = sp["cda_pt"]
				var cda_n := Query.count_objects(state, obj, cda.get("query", {}))
				if bool(cda.get("life", false)) and obj.controller_id >= 0 and obj.controller_id < state.players.size():
					cda_n = state.players[obj.controller_id].life
				if bool(cda.get("power", false)):
					printed_p = cda_n
				if bool(cda.get("toughness", false)):
					printed_t = cda_n
			if sp.has("base_pt"):
				printed_p = int((sp["base_pt"] as Array)[0])
				printed_t = int((sp["base_pt"] as Array)[1])
			if bool(sp.get("imprint_pt", false)):
				var card := _imprinted_creature(state, obj)
				if card != null:
					var cd := card.definition as CardDefinition
					printed_p = int(cd.power) if cd.power.is_valid_int() else 0
					printed_t = int(cd.toughness) if cd.toughness.is_valid_int() else 0
					var subs := _subtypes_of(cd.type_line)
					if not subs.has("Shapeshifter"):
						subs.append("Shapeshifter")
					subtypes = subs
					type_line = _with_subtypes(type_line, subtypes)
			for kw0 in sp.get("char_keywords", []):
				keywords.append(str(kw0))
		## Reconfigure (CR 702.151b): an Equipment creature attached to a creature isn't a creature.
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
		## Impending (CR 702.176a): not a creature while it has a time counter.
		if obj.cast_mode == "impending" and int(obj.counters.get("time", 0)) > 0:
			type_line = type_line.replace("Creature ", "").replace(" Creature", "").replace("Creature", "").strip_edges()
	var power := printed_p
	var toughness := printed_t
	var subtype_sets: Array = []
	var pt_sets: Array = []
	var mod_p := 0
	var mod_t := 0
	## keyword losses, and the grants that came after them ([timestamp, keyword]), applied once the statics are in
	var kw_losses: Array = []
	var kw_grants: Array = []
	if state != null:
		for e in state.effects:
			if not (e is ContinuousEffect):
				continue
			var fx := e as ContinuousEffect
			if not _affects(state, fx, obj):
				continue
			if not fx.set_subtypes.is_empty():
				subtype_sets.append(fx)
			if fx.sets_power or fx.sets_toughness:
				pt_sets.append(fx)
			mod_p += fx.power
			mod_t += fx.toughness
			for kw in fx.add_keywords:
				keywords.append(kw)
				kw_grants.append([fx.timestamp, str(kw)])
			for rkw in fx.remove_keywords:
				kw_losses.append([fx.timestamp, str(rkw)])
			if fx.lose_all:
				kw_losses.append([fx.timestamp, "*"])
			for t in fx.add_types:
				if not type_line.split("—")[0].contains(t):
					var lp := type_line.split("—")
					type_line = ("%s %s" % [lp[0].strip_edges(), t]).strip_edges() + ((" — " + lp[1].strip_edges()) if lp.size() > 1 else "")
			for ast in fx.add_subtypes:
				if not subtypes.has(ast):
					subtypes.append(ast)
					type_line = _with_subtypes(type_line, subtypes)
	## Static abilities of permanents ("creatures you control get +1/+1", equipment). CR 613.4c, 613.1f.
	var statics := _static_mods(state, obj, mode)
	mod_p += int(statics["power"])
	mod_t += int(statics["toughness"])
	for kw in statics["keywords"]:
		keywords.append(str(kw))
	## A static's "loses flying" counts as the oldest loss: a later "gains flying until end of turn" still gives it back (CR 613.7).
	for slk in statics.get("lose_keywords", []):
		kw_losses.append([0, str(slk)])
	## "loses flying until end of turn" (CR 613.7: a later grant of the same keyword still gives it back)
	for loss in kw_losses:
		var lost_kw := str(loss[1]).to_lower()
		var kept := PackedStringArray()
		for k in keywords:
			if str(k).to_lower() != lost_kw and lost_kw != "*":
				kept.append(k)
		keywords = kept
		for gr in kw_grants:
			if (int(gr[0]) > int(loss[0]) or (lost_kw == "*" and int(gr[0]) == int(loss[0]))) and (str(gr[1]).to_lower() == lost_kw or lost_kw == "*") and not keywords.has(str(gr[1])):
				keywords.append(str(gr[1]))
	if not subtype_sets.is_empty():
		subtype_sets.sort_custom(func(a, b) -> bool:
			return (a as ContinuousEffect).timestamp < (b as ContinuousEffect).timestamp
		)
		subtypes = (subtype_sets[subtype_sets.size() - 1] as ContinuousEffect).set_subtypes.duplicate()
		type_line = _with_subtypes(type_line, subtypes)
	if not pt_sets.is_empty():
		pt_sets.sort_custom(func(a, b) -> bool:
			return (a as ContinuousEffect).timestamp < (b as ContinuousEffect).timestamp
		)
		var last := pt_sets[pt_sets.size() - 1] as ContinuousEffect
		if last.sets_power:
			power = last.set_power
		if last.sets_toughness:
			toughness = last.set_toughness
	## Status effects that give a keyword: dash and suspend haste, suspect's menace.
	if obj != null:
		if obj.dashed or obj.granted_haste:
			keywords.append("Haste")
		if obj.suspected:
			keywords.append("Menace")
	power += mod_p
	toughness += mod_t
	if obj != null and _is_creature_line(type_line):
		power += _counter_delta(obj)
		toughness += _counter_delta(obj)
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
		type_line = type_line,
		subtypes = subtypes,
		keywords = keywords,
	}


func power(state: GameState, obj: GameObject) -> int:
	return int(snapshot(state, obj).get("power", 0))


func has_subtype(state: GameState, obj: GameObject, subtype_name: String) -> bool:
	var subs: Variant = snapshot(state, obj).get("subtypes", PackedStringArray())
	if subs is PackedStringArray:
		return (subs as PackedStringArray).has(subtype_name)
	return false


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
	## "Loses all abilities" (CR 613.1f): nothing printed is left; a granted "{T}: Add {C}." may be.
	if state != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
		var lost := false
		for spec in _char_specs(state, obj):
			if bool((spec as Dictionary).get("lose_abilities", false)):
				lost = true
				if str((spec as Dictionary).get("grant_mana", "")) != "":
					out.append(_tap_for_mana(str((spec as Dictionary)["grant_mana"])))
		if lost:
			return out
		## "Target creature loses all abilities until end of turn": only what later effects gave it (CR 613.7).
		var tl := timed_loss(state, obj)
		if tl >= 0:
			for e0 in state.effects:
				if e0 is ContinuousEffect and (e0 as ContinuousEffect).timestamp >= tl and _affects(state, e0 as ContinuousEffect, obj):
					for extra0 in (e0 as ContinuousEffect).add_abilities:
						if not out.has(extra0):
							out.append(extra0)
			return out
	var gained := {}
	if state != null:
		for e in state.effects:
			if not (e is ContinuousEffect):
				continue
			var fx := e as ContinuousEffect
			if not _affects(state, fx, obj):
				continue
			for id in fx.gain_ability_ids:
				gained[str(id)] = true
			for extra_ab in fx.add_abilities:
				if not out.has(extra_ab):
					out.append(extra_ab)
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
		else:
			out.append(ab)
	## "Lands you control have '{T}: Add one mana of any color.'" (Chromatic Lantern, Cryptolith Rite): another permanent's static.
	if state != null and state.zones != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
		var gbf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
		if gbf != null:
			for goid in gbf.object_ids:
				var gsrc: GameObject = state.objects.get(goid)
				if gsrc == null or gsrc.face_down or not (gsrc.definition is CardDefinition) or (_has_timed_losses(state) and timed_loss(state, gsrc) >= 0):
					continue
				for gspec in _statics_of(gsrc.definition as CardDefinition)["grant"]:
					if static_applies(state, gsrc, gspec, obj):
						var tap_ab := _tap_for_mana(str(gspec["grant_tap_mana"]))
						if not out.has(tap_ab):
							out.append(tap_ab)
				## 'Enchanted creature has "{T}: ~ deals 1 damage to any target."' (an Aura, Equipment or anthem granting a quoted ability)
				for gab_spec in _statics_of(gsrc.definition as CardDefinition).get("grant_ab", []):
					if static_applies(state, gsrc, gab_spec, obj):
						for gab in granted_abilities(str((gab_spec as Dictionary)["grant_text"])):
							if not out.has(gab):
								out.append(gab)
	return out


## The card's static abilities sorted by what they change, worked out once and kept on the definition (CardDefinition.layer_cache):
## "char" characteristic-changing, "mod" +N/+N or keyword granting, "grant" tap-for-mana grants, "gy" works from a graveyard.
func _statics_of(def: CardDefinition) -> Dictionary:
	if not def.layer_cache.is_empty() and int(def.layer_cache.get("n", -1)) == def.abilities.size():
		return def.layer_cache
	var chars: Array = []
	var mods: Array = []
	var trig_ons := {}
	var grants: Array = []
	var grant_abs: Array = []
	for a in def.abilities:
		var ab := a as Ability
		if ab != null and ab.kind == &"TRIGGERED" and not ab.unparsed:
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
		if spec.has("power") or spec.has("toughness") or spec.has("keywords") or spec.has("lose_keywords"):
			mods.append(spec)
		if spec.has("grant_tap_mana"):
			grants.append(spec)
		if spec.has("grant_text"):
			grant_abs.append(spec)
	def.layer_cache = {"n": def.abilities.size(), "char": chars, "mod": mods, "grant": grants, "grant_ab": grant_abs, "trig_ons": trig_ons, "gy": def.oracle_text.to_lower().contains("is in your graveyard")}
	return def.layer_cache


## Abilities read from a granted quote ('Enchanted creature has "{T}: ~ deals 1 damage to any target."'), once per text: "~" in
## them is the permanent that has them.
static var _granted_cache: Dictionary = {}


static func granted_abilities(text: String) -> Array:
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
		found.append(ab)
	_granted_cache[text] = found
	return found


## Some permanent on the battlefield grants abilities to others (so a card without printed triggers may still have one). Worked
## out once per log position: trigger lookups ask it for every permanent and event.
var _grants_seq: int = -1
var _grants_val: bool = false


func any_ability_grants(state: GameState) -> bool:
	if state == null or state.zones == null:
		return false
	if state.log != null and state.log.seq() == _grants_seq:
		return _grants_val
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	var val := false
	if bf != null:
		for oid in bf.object_ids:
			var o: GameObject = state.objects.get(oid)
			if o != null and o.definition is CardDefinition and not (_statics_of(o.definition as CardDefinition).get("grant_ab", []) as Array).is_empty():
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
	for oid in bf.object_ids:
		var src: GameObject = state.objects.get(oid)
		if src == null or src.face_down or not (src.definition is CardDefinition) or (_has_timed_losses(state) and timed_loss(state, src) >= 0):
			continue
		for a in (src.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and not ab.unparsed and ab.static_spec.has(key) and static_applies(state, src, ab.static_spec, obj):
				out.append(ab.static_spec)
	return out


## Total +P/+T and granted keywords from static abilities on the battlefield that apply to `obj`.
func _static_mods(state: GameState, obj: GameObject, mode: String = "full") -> Dictionary:
	var mods := {"power": 0, "toughness": 0, "keywords": []}
	if mode == "type":
		return mods
	if state == null or obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD or state.zones == null:
		return mods
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return mods
	var sources: Array = bf.object_ids.duplicate()
	## Statics that work from a graveyard ("as long as ~ is in your graveyard", Anger).
	for pid in state.players.size():
		var gy: Zone = state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, pid)
		if gy != null:
			for gid in gy.object_ids:
				var gobj: GameObject = state.objects.get(gid)
				if gobj != null and gobj.definition is CardDefinition and bool(_statics_of(gobj.definition as CardDefinition).get("gy", false)):
					sources.append(gid)
	for oid in sources:
		var src: GameObject = state.objects.get(oid)
		if src == null or src.face_down or not (src.definition is CardDefinition) or (_has_timed_losses(state) and timed_loss(state, src) >= 0):
			continue
		var in_gy := src.zone == EngineEnums.ZoneId.GRAVEYARD
		for spec in _statics_of(src.definition as CardDefinition)["mod"]:
			if in_gy != bool(spec.get("from_graveyard", false)):
				continue
			if mode == "kw" and not spec.has("keywords") and not spec.has("lose_keywords"):
				continue
			if not static_applies(state, src, spec, obj):
				continue
			var mult := 1
			## "+1/+1 for each artifact you control", "+X/+X where X is the greatest mana value among your commanders".
			if spec.has("per_counter"):
				mult = int(src.counters.get(str(spec["per_counter"]), 0))
			elif spec.has("per"):
				mult = Query.count_objects(state, src, spec["per"])
			elif bool(spec.get("x_commander_mv", false)):
				mult = _commander_max_mv(state, src.controller_id)
			mods["power"] = int(mods["power"]) + int(spec.get("power", 0)) * mult
			mods["toughness"] = int(mods["toughness"]) + int(spec.get("toughness", 0)) * mult
			var kws: Variant = spec.get("keywords", [])
			if kws is Array:
				for kw in kws:
					(mods["keywords"] as Array).append(str(kw))
			## "Enchanted creature gets -2/-0 and loses flying." (layer 6)
			var lks: Variant = spec.get("lose_keywords", [])
			if lks is Array and not (lks as Array).is_empty():
				var have_l: Array = mods.get("lose_keywords", [])
				for lk in lks:
					have_l.append(str(lk))
				mods["lose_keywords"] = have_l
	return mods


## Does the static ability `spec` of permanent `src` apply to `obj`?
func static_applies(state: GameState, src: GameObject, spec: Dictionary, obj: GameObject) -> bool:
	var cond: Variant = spec.get("condition", {})
	if cond is Dictionary and not condition_met(state, src, cond):
		return false
	var scope := str(spec.get("scope", "SELF"))
	match scope:
		"SELF":
			return src.object_id == obj.object_id
		"EQUIPPED":
			if src.attached_to != obj.object_id:
				return false
			return obj.zone == EngineEnums.ZoneId.BATTLEFIELD and _is_creature_line(_type_line_of(obj))
		"ENCHANTED":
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


func clear_until_eot(state: GameState) -> void:
	## "~ becomes a copy of target creature until end of turn" ends: the permanent is itself again.
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf != null:
		for oid in bf.object_ids:
			var o: GameObject = state.objects.get(oid)
			if o != null and o.marks.has("copy_revert"):
				o.definition = o.marks["copy_revert"]
				o.marks.erase("copy_revert")
				o.printed_def = null
			## "becomes white until end of turn" ends (CR 514.2)
			if o != null and o.marks.has("color_eot"):
				o.color_override = null
				o.marks.erase("color_eot")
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


func _counter_delta(obj: GameObject) -> int:
	return int(obj.counters.get("+1/+1", 0)) - int(obj.counters.get("-1/-1", 0))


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
func condition_met(state: GameState, src: GameObject, cond: Dictionary) -> bool:
	if cond.is_empty():
		return true
	var pid := src.controller_id if src != null else -1
	if cond.has("controls"):
		var need := int(cond.get("min", 1))
		if Query.count_objects(state, src, cond["controls"]) < need:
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
		if bool(sk.get("another", false)) and src != null and src.zone == EngineEnums.ZoneId.BATTLEFIELD and src.cast_from >= 0 \
				and src.summoned_this_turn and last_hit:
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
	if cond.has("spells_last_turn_max") and state.spells_last_turn_total > int(cond["spells_last_turn_max"]):
		return false
	if cond.has("player_spells_last_turn_min") and state.spells_last_turn_most < int(cond["player_spells_last_turn_min"]):
		return false
	if cond.has("controls") and cond.has("max") and Query.count_objects(state, src, cond["controls"]) > int(cond["max"]):
		return false
	if cond.has("my_turn") and (state.active_player_id == pid) != bool(cond["my_turn"]):
		return false
	## "as long as ~ is equipped / enchanted / untapped / tapped"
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
		if cond.has("descended") and me.descended_this_turn != bool(cond["descended"]):
			return false
		if cond.has("permanent_left") and (me.permanents_left_this_turn > 0) != bool(cond["permanent_left"]):
			return false
		if cond.has("gained_life") and (me.life_gained_this_turn > 0) != bool(cond["gained_life"]):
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
				var btl := (bo.definition as CardDefinition).type_line
				if btl.contains("Creature"):
					if bo.controller_id == pid:
						mine_c += 1
					else:
						opp_c[bo.controller_id] = int(opp_c.get(bo.controller_id, 0)) + 1
				if btl.contains("Land"):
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
	if cond.has("attached_counters") and src != null:
		var ac: Dictionary = cond["attached_counters"]
		var host: GameObject = state.objects.get(src.attached_to) if src.attached_to != 0 else null
		if host == null or int(host.counters.get(str(ac.get("name", "+1/+1")), 0)) < int(ac.get("min", 1)):
			return false
	## "As long as ~ has four or more +1/+1 counters on it": counters on the source itself.
	if cond.has("self_counters") and src != null:
		var sc: Dictionary = cond["self_counters"]
		if int(src.counters.get(str(sc.get("name", "+1/+1")), 0)) < int(sc.get("min", 1)):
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
				if c == null or c.controller_id != pid or not (c.definition is CardDefinition) or not (c.definition as CardDefinition).is_creature():
					continue
				var pw := int((c.definition as CardDefinition).power) if str((c.definition as CardDefinition).power).is_valid_int() else 0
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
	return true


## True when an effect makes `obj` lose all its abilities (Kenrith's Transformation, Imprisoned in the Moon).
func loses_abilities(state: GameState, obj: GameObject) -> bool:
	for spec in _char_specs(state, obj):
		if bool((spec as Dictionary).get("lose_abilities", false)):
			return true
	return timed_loss(state, obj) >= 0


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
const CHAR_KEYS := ["add_chosen_subtype", "cda_pt", "lose_abilities", "set_type_line", "set_subtypes", "add_subtypes", "base_pt", "imprint_pt", "char_keywords", "lose_types"]


func _char_specs(state: GameState, obj: GameObject) -> Array:
	var out: Array = []
	if state == null or obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD or state.zones == null:
		return out
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return out
	for oid in bf.object_ids:
		var src: GameObject = state.objects.get(oid)
		if src == null or src.face_down or not (src.definition is CardDefinition) or (_has_timed_losses(state) and timed_loss(state, src) >= 0):
			continue
		for spec in _statics_of(src.definition as CardDefinition)["char"]:
			if static_applies(state, src, spec, obj):
				out.append(spec)
	return out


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
func trigger_ons(def: CardDefinition) -> Dictionary:
	return _statics_of(def)["trig_ons"]
