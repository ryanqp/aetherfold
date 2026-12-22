class_name Query
extends RefCounted

static func count_objects(state: GameState, source: GameObject, spec: Dictionary) -> int:
	if spec.is_empty():
		return 0
	## "the number of Zombies on the battlefield plus the number of Zombie cards in all graveyards": two counts added.
	if spec.has("plus"):
		var base := spec.duplicate()
		base.erase("plus")
		return count_objects(state, source, base) + count_objects(state, source, spec["plus"] as Dictionary)
	var zone_id := _zone_id(str(spec.get("zone", "BATTLEFIELD")))
	var owner_id := EngineIds.NONE
	if not ZoneManager.is_shared(zone_id) and source != null:
		owner_id = source.controller_id
	## "Zombie cards in all graveyards": the same zone of every player.
	if str(spec.get("owners", "")) == "ALL" and not ZoneManager.is_shared(zone_id):
		var all_total := 0
		var all_plain := spec.duplicate()
		all_plain.erase("owners")
		for ap in state.players:
			var az: Zone = state.zones.get_zone(zone_id, ap.player_id)
			if az == null:
				continue
			for aid in az.object_ids:
				var ao: GameObject = state.objects.get(aid)
				if ao != null and _matches(ao, source, all_plain):
					all_total += 1
		return all_total
	## "creature cards in your opponents' graveyards": the same zone of every other player, added up.
	if str(spec.get("owners", "")) == "OPPONENTS" and source != null and not ZoneManager.is_shared(zone_id):
		var total := 0
		var plain := spec.duplicate()
		plain.erase("owners")
		for p in state.players:
			if p.player_id == source.controller_id:
				continue
			var oz: Zone = state.zones.get_zone(zone_id, p.player_id)
			if oz == null:
				continue
			for oid2 in oz.object_ids:
				var o2: GameObject = state.objects.get(oid2)
				if o2 != null and _matches(o2, source, plain):
					total += 1
		return total
	var zone: Zone = state.zones.get_zone(zone_id, owner_id)
	if zone == null:
		return 0
	var n := 0
	for oid in zone.object_ids:
		var obj: GameObject = state.objects.get(oid)
		if obj != null and _matches(obj, source, spec):
			n += 1
	return n


## Checks that need the game around the object, not just the object.
const STATE_KEYS := ["attacking", "blocking", "in_combat", "nonattacking", "nonblocking", "enchanted", "equipped", "modified"]


## What the object is doing and wearing: attacking, blocking, enchanted, equipped, modified (CR 700.9: it has a counter, is equipped,
## or is enchanted by an Aura its controller controls). A permanent that left the battlefield answers from marks.lki_situation (last
## known information, CR 603.10a).
static func situation(obj: GameObject) -> Dictionary:
	if obj.marks.has("lki_situation"):
		return obj.marks["lki_situation"]
	var out := {"attacking": false, "blocking": false, "enchanted": false, "equipped": false, "modified": false}
	var gs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
	if gs == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return out
	if gs.combat is CombatState:
		var cs := gs.combat as CombatState
		out.attacking = cs.attacker_ids.has(obj.object_id)
		for raw in cs.blockers.values():
			if raw is Array and (raw as Array).has(obj.object_id):
				out.blocking = true
	for c in obj.counters:
		if int(obj.counters[c]) > 0:
			out.modified = true
	for oid in gs.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var on: GameObject = gs.objects.get(oid)
		if on == null or on.attached_to != obj.object_id or not (on.definition is CardDefinition):
			continue
		var tl := (on.definition as CardDefinition).type_line
		if tl.contains("Equipment"):
			out.equipped = true
			out.modified = true
		if tl.contains("Aura"):
			out.enchanted = true
			if on.controller_id == obj.controller_id:
				out.modified = true
	return out


static func _situation_ok(obj: GameObject, spec: Dictionary) -> bool:
	var asked := false
	for k in STATE_KEYS:
		if bool(spec.get(k, false)):
			asked = true
			break
	if not asked:
		return true
	var s := situation(obj)
	for k2 in ["attacking", "blocking", "enchanted", "equipped", "modified"]:
		if bool(spec.get(k2, false)) and not bool(s[k2]):
			return false
	if bool(spec.get("in_combat", false)) and not (bool(s.attacking) or bool(s.blocking)):
		return false
	return not (bool(spec.get("nonattacking", false)) and bool(s.attacking)) and not (bool(spec.get("nonblocking", false)) and bool(s.blocking))


static func _matches(obj: GameObject, source: GameObject, spec: Dictionary) -> bool:
	if not _situation_ok(obj, spec):
		return false
	var ctrl := str(spec.get("controller", "ANY"))
	if ctrl == "SOURCE_CONTROLLER" and source != null and obj.controller_id != source.controller_id:
		return false
	if ctrl == "OPPONENT" and source != null and obj.controller_id == source.controller_id:
		return false
	if ctrl == "SOURCE_OWNER" and source != null and obj.owner_id != source.owner_id:
		return false
	if spec.has("controller_id") and obj.controller_id != int(spec["controller_id"]):
		return false
	## "Commander creatures you own" (owned by the source's controller, whoever controls them now)
	if str(spec.get("owner", "")) == "SOURCE_CONTROLLER" and source != null and obj.owner_id != source.controller_id:
		return false
	if bool(spec.get("commander", false)) and not obj.is_commander:
		return false
	## "creatures you control with a +1/+1 counter on them"
	if spec.has("has_counter") and int(obj.counters.get(str(spec["has_counter"]), 0)) <= 0:
		return false
	## "with a counter on it": counters of any kind (loyalty and the like are not on creatures).
	if bool(spec.get("has_any_counter", false)):
		var any_counter := false
		for ck in obj.counters.keys():
			if int(obj.counters[ck]) > 0:
				any_counter = true
				break
		if not any_counter:
			return false
	## "for each Aura attached to it" (Kor Spiritdancer): attached to the source of the ability.
	if bool(spec.get("attached_to_source", false)) and (source == null or obj.attached_to != source.object_id):
		return false
	## Any one of several specs ("creature or Vehicle").
	var any_specs: Variant = spec.get("any", [])
	if any_specs is Array and not (any_specs as Array).is_empty():
		var hit_any := false
		for sub_spec in any_specs:
			if sub_spec is Dictionary and _matches(obj, source, sub_spec):
				hit_any = true
				break
		if not hit_any:
			return false
	var def: CardDefinition = obj.definition as CardDefinition if obj.definition is CardDefinition else null
	var type_line := def.type_line if def else ""
	var type_need := str(spec.get("type", "")).strip_edges()
	if type_need != "" and type_line.to_lower().find(type_need.to_lower()) == -1:
		return false
	for nt in spec.get("not_types", []):
		if type_line.to_lower().find(str(nt).to_lower()) >= 0:
			return false
	var not_type := str(spec.get("not_type", "")).strip_edges()
	if not_type != "" and type_line.to_lower().find(not_type.to_lower()) >= 0:
		return false
	var sub := str(spec.get("subtype", "")).strip_edges()
	if sub == "$chosen":
		sub = source.chosen_type if source != null else ""
		if sub == "":
			return false
	if sub != "" and not _has_subtype(def, type_line, sub):
		return false
	var not_sub := str(spec.get("not_subtype", "")).strip_edges()
	if not_sub != "" and _has_subtype(def, type_line, not_sub):
		return false
	## "non-Vampire, non-Werewolf, non-Zombie creature" (Victim of Night): none of them
	for nsub in spec.get("not_subtypes", []):
		if _has_subtype(def, type_line, str(nsub)):
			return false
	## Any of several types ("artifact or enchantment").
	var any_types: Variant = spec.get("type_any", [])
	if any_types is Array and not (any_types as Array).is_empty():
		var hit := false
		for t in any_types:
			if type_line.to_lower().find(str(t).to_lower()) >= 0:
				hit = true
				break
		if not hit:
			return false
	## Any of several subtypes ("Plains, Island, Swamp or Mountain").
	var any_subs: Variant = spec.get("subtype_any", [])
	if any_subs is Array and not (any_subs as Array).is_empty():
		var hit2 := false
		for t2 in any_subs:
			if _has_subtype(def, type_line, str(t2)):
				hit2 = true
				break
		if not hit2:
			return false
	## ("Basic Snow Land" is basic too)
	if bool(spec.get("basic_land", false)) and not (type_line.begins_with("Basic ") and type_line.contains("Land")):
		return false
	if bool(spec.get("nonbasic", false)) and type_line.begins_with("Basic "):
		return false
	## Historic (CR 700.6): an artifact, a legendary or a Saga.
	if bool(spec.get("historic", false)) and not (type_line.contains("Artifact") or type_line.contains("Legendary") or type_line.contains("Saga")):
		return false
	## "one or more colors" (All Is Dust): not colorless.
	if bool(spec.get("colored", false)) and (def == null or obj.colors_now().is_empty()):
		return false
	if bool(spec.get("multicolored", false)) and (def == null or obj.colors_now().size() < 2):
		return false
	if bool(spec.get("monocolored", false)) and (def == null or obj.colors_now().size() != 1):
		return false
	if bool(spec.get("colorless", false)) and (def == null or not obj.colors_now().is_empty()):
		return false
	if bool(spec.get("nontoken", false)) and obj.is_token:
		return false
	if bool(spec.get("token", false)) and not obj.is_token:
		return false
	if bool(spec.get("other", false)) and source != null and obj.object_id == source.object_id:
		return false
	if bool(spec.get("tapped", false)) and not obj.tapped:
		return false
	if bool(spec.get("untapped", false)) and obj.tapped:
		return false
	## A keyword the card has ("creatures you control with toxic", "with flying"), printed or as a keyword line.
	var kw_need := str(spec.get("keyword", "")).strip_edges()
	if kw_need != "" and not _has_printed_keyword(def, kw_need):
		return false
	var pw := int(def.power) if def != null and str(def.power).is_valid_int() else 0
	var tg := int(def.toughness) if def != null and str(def.toughness).is_valid_int() else 0
	if spec.has("power_min") and pw < int(spec["power_min"]):
		return false
	if spec.has("power_max") and pw > int(spec["power_max"]):
		return false
	if spec.has("toughness_min") and tg < int(spec["toughness_min"]):
		return false
	if spec.has("toughness_max") and tg > int(spec["toughness_max"]):
		return false
	if bool(spec.get("damaged", false)) and obj.damage_marked <= 0:
		return false
	var not_kw := str(spec.get("not_keyword", "")).strip_edges()
	if not_kw != "" and _has_printed_keyword(def, not_kw):
		return false
	if spec.has("mv_min") and (def == null or def.cmc < int(spec["mv_min"])):
		return false
	if spec.has("mv_max") and (def == null or def.cmc > int(spec["mv_max"])):
		return false
	if spec.has("mv") and (def == null or def.cmc != int(spec["mv"])):
		return false
	## Void Winnower: "creatures with even mana values".
	if spec.has("mv_parity") and (def == null or (int(def.cmc) % 2 == 0) != (str(spec["mv_parity"]) == "even")):
		return false
	if bool(spec.get("legendary", false)) and not type_line.contains("Legendary"):
		return false
	if bool(spec.get("nonlegendary", false)) and type_line.contains("Legendary"):
		return false
	if bool(spec.get("snow", false)) and not type_line.contains("Snow"):
		return false
	if bool(spec.get("permanent", false)) and (type_line.contains("Instant") or type_line.contains("Sorcery")):
		return false
	## "each creature you control named ~" (Gruff Triplets): the same name as the source.
	if bool(spec.get("same_name_as_source", false)) and (def == null or source == null or not (source.definition is CardDefinition) or (source.definition as CardDefinition).name != def.name):
		return false
	## "with the chosen name" (Pithing Needle, Meddling Mage): the name the source named as it entered.
	if spec.has("name") and str(spec["name"]) == "$chosen":
		if def == null or source == null or source.chosen_name == "" or def.name != source.chosen_name:
			return false
	elif spec.has("name") and (def == null or def.name != str(spec["name"])):
		return false
	var not_color := str(spec.get("not_color", "")).strip_edges()
	if not_color != "" and def != null and obj.colors_now().has(not_color):
		return false
	for ncol in spec.get("not_colors", []):
		if def != null and obj.colors_now().has(str(ncol)):
			return false
	var color_need := str(spec.get("color", "")).strip_edges()
	if color_need == "$chosen":
		color_need = source.chosen_color if source != null else ""
		if color_need == "":
			return false
	if color_need != "" and (def == null or not obj.colors_now().has(color_need)):
		return false
	return true


static func _has_printed_keyword(def: CardDefinition, kw: String) -> bool:
	if def == null:
		return false
	var want := kw.to_lower()
	for k in def.keywords:
		if str(k).to_lower() == want:
			return true
	for raw in def.oracle_text.to_lower().split("\n"):
		var line := str(raw).strip_edges()
		if line == want or line.begins_with(want + " ") or line.begins_with(want + ",") or line.contains(", " + want):
			return true
	return false


## Changeling (CR 702.73): a creature with it is every creature type.
static func _is_changeling(def: CardDefinition, type_line: String) -> bool:
	if def == null or not type_line.contains("Creature"):
		return false
	return def.keywords.has("Changeling") or def.oracle_text.to_lower().begins_with("changeling")


## Whether the type line has the subtype; a changeling has every creature type (CR 702.73a) but isn't an Equipment or a Forest.
static func _has_subtype(def: CardDefinition, type_line: String, sub: String) -> bool:
	if _subtype_words(type_line).has(sub) or (sub.contains(" ") and type_line.contains(sub)):
		return true
	return SubtypeDb.is_creature_type(sub) and _is_changeling(def, type_line)


static func _subtype_words(type_line: String) -> PackedStringArray:
	var parts := type_line.split("—")
	if parts.size() < 2:
		return PackedStringArray()
	return PackedStringArray(parts[parts.size() - 1].strip_edges().split(" ", false))


static func _zone_id(name: String) -> int:
	match name.to_upper():
		"LIBRARY":
			return EngineEnums.ZoneId.LIBRARY
		"HAND":
			return EngineEnums.ZoneId.HAND
		"GRAVEYARD":
			return EngineEnums.ZoneId.GRAVEYARD
		"EXILE":
			return EngineEnums.ZoneId.EXILE
		"STACK":
			return EngineEnums.ZoneId.STACK
		"COMMAND":
			return EngineEnums.ZoneId.COMMAND
		_:
			return EngineEnums.ZoneId.BATTLEFIELD
