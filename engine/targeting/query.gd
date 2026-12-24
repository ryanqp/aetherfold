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
	## (counted for a player who isn't the source's controller, seat_effects.gd)
	if spec.has("owner_id") and not ZoneManager.is_shared(zone_id):
		owner_id = int(spec["owner_id"])
	## "the number of cards in the chosen player's hand"
	if str(spec.get("owners", "")) == "CHOSEN" and not ZoneManager.is_shared(zone_id):
		if source == null or source.chosen_player < 0:
			return 0
		owner_id = source.chosen_player
	## "the number of creature cards in its controller's graveyard" (Death's Approach): of the player who controls what ~ is on
	if str(spec.get("owners", "")) == "HOST" and not ZoneManager.is_shared(zone_id):
		var host: GameObject = state.objects.get(source.attached_to) if source != null else null
		if host == null:
			return 0
		owner_id = host.controller_id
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
		if obj != null and (state.entering_id == 0 or state.entering_id != int(oid)) and _matches(obj, source, spec):
			n += 1
	return n


## >0 while LayerManager works out what something is; `in_progress` is what it knows so far about the object it's on ({object id:
## {type_line, keywords}}).
static var layer_depth: int = 0
static var in_progress: Dictionary = {}

const PT_KEYS := ["pt_rel", "base_pt", "power_min", "power_max", "toughness_min", "toughness_max", "pt_total_max"]
const KEYWORD_KEYS := ["keyword", "not_keyword", "goaded"]
const TYPE_KEYS := ["shares_type", "type", "not_type", "not_types", "type_any", "and_types", "and_subtypes", "subtype", "not_subtype", "not_subtypes", "subtype_any", "basic_land", "nonbasic",
	"historic", "legendary", "nonlegendary", "snow", "permanent"]


## What a permanent is now (CR 613): {type_line, keywords, power, toughness} from LayerManager, as much of it as `spec` asks about. {}
## for a card anywhere else and while characteristics are being worked out: then the printed card counts.
static func _now(obj: GameObject, spec: Dictionary) -> Dictionary:
	## (a permanent that left: what it was then)
	if obj.marks.has("lki_now"):
		return obj.marks["lki_now"]
	if in_progress.has(obj.object_id):
		return in_progress[obj.object_id]
	if layer_depth > 0 or obj.game == null:
		return {}
	var gs: GameState = obj.game.get_ref() as GameState
	if gs == null or gs.layers == null:
		return {}
	## (cards elsewhere and spells are what's printed, unless something says otherwise: Maskwood Nexus, Conspiracy)
	if obj.zone != EngineEnums.ZoneId.BATTLEFIELD and (gs.layers.board(gs)["elsewhere"] as Array).is_empty():
		return {}
	for k in PT_KEYS:
		if spec.has(k):
			return gs.layers.snapshot(gs, obj)
	for k2 in KEYWORD_KEYS:
		if spec.has(k2):
			return gs.layers.snapshot(gs, obj, "kw")
	for k3 in TYPE_KEYS:
		if spec.has(k3):
			return gs.layers.snapshot(gs, obj, "type")
	return {}


## A face-down permanent has no name, mana value or text (CR 708.2a).
static var _face_down_def: CardDefinition = null


static func _seen_def(obj: GameObject) -> CardDefinition:
	if obj.face_down and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
		if _face_down_def == null:
			_face_down_def = CardDefinition.new()
			_face_down_def.type_line = "Creature"
			_face_down_def.power = "2"
			_face_down_def.toughness = "2"
		return _face_down_def
	return obj.definition as CardDefinition if obj.definition is CardDefinition else null


static func _keyword_now(def: CardDefinition, kw: String, now: Dictionary) -> bool:
	if not now.has("keywords"):
		return _has_printed_keyword(def, kw)
	var want := kw.to_lower()
	for k in now["keywords"]:
		if str(k).to_lower() == want:
			return true
	## (one with a cost or number is only in the card's own keyword lines; one it has printed but not now was lost)
	if def != null:
		for p in def.keywords:
			if str(p).to_lower() == want:
				return false
	return _has_printed_keyword(def, kw)


## Checks that need the game around the object, not just the object.
const STATE_KEYS := ["attacking", "blocking", "in_combat", "nonattacking", "nonblocking", "blocked", "unblocked", "enchanted", "equipped", "modified"]


## What the object is doing and wearing: attacking, blocking, enchanted, equipped, modified (CR 700.9: it has a counter, is equipped,
## or is enchanted by an Aura its controller controls). A permanent that left the battlefield answers from marks.lki_situation (last
## known information, CR 603.10a).
static func situation(obj: GameObject) -> Dictionary:
	if obj.marks.has("lki_situation"):
		return obj.marks["lki_situation"]
	var out := {"attacking": false, "blocking": false, "enchanted": false, "equipped": false, "modified": false, "blocked": false, "unblocked": false}
	var gs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
	if gs == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return out
	if gs.combat is CombatState:
		var cs := gs.combat as CombatState
		out.attacking = cs.attacker_ids.has(obj.object_id)
		## (it stays blocked when what blocked it is gone, CR 509.1h; before blocks there are neither)
		if out.attacking and (cs.blocks_declared or gs.step in [EngineEnums.Step.COMBAT_DAMAGE, EngineEnums.Step.END_COMBAT]):
			var by: Variant = cs.blockers.get(obj.object_id, [])
			out.blocked = by is Array and not (by as Array).is_empty()
			out.unblocked = not bool(out.blocked)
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
	for k2 in ["attacking", "blocking", "enchanted", "equipped", "modified", "blocked", "unblocked"]:
		if bool(spec.get(k2, false)) and not bool(s.get(k2, false)):
			return false
	if bool(spec.get("in_combat", false)) and not (bool(s.attacking) or bool(s.blocking)):
		return false
	return not (bool(spec.get("nonattacking", false)) and bool(s.attacking)) and not (bool(spec.get("nonblocking", false)) and bool(s.blocking))


## "with mana value X or less", "with power less than or equal to ~'s power": spec.limits {mv_max / power_max ...: amount}, worked out
## now (RulesEngine.amount_now). {"never": true} when there is no game to ask.
static func _with_limits(obj: GameObject, source: GameObject, spec: Dictionary) -> Dictionary:
	var out := spec.duplicate()
	out.erase("limits")
	var gs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
	if gs == null and source != null and source.game != null:
		gs = source.game.get_ref() as GameState
	var eng: Variant = gs.engine.get_ref() if gs != null and gs.engine != null else null
	if eng == null:
		return {"never": true}
	for k in (spec["limits"] as Dictionary):
		out[k] = int(eng.amount_now(source, spec["limits"][k]))
	return out


## Whether nothing it's compared with has more: {stat, among: a query, of: SAME (its controller's things) / ALL}.
static func _is_most(obj: GameObject, most: Dictionary) -> bool:
	var gs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
	var eng: RulesEngine = gs.engine.get_ref() as RulesEngine if gs != null and gs.engine != null else null
	if eng == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return false
	var mine := _stat_now(eng, obj, str(most["stat"]))
	for oid in (gs.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) as Zone).object_ids:
		var o: GameObject = gs.objects.get(oid)
		if o == null or o.phased_out or (str(most.get("of", "SAME")) == "SAME" and o.controller_id != obj.controller_id):
			continue
		if _stat_now(eng, o, str(most["stat"])) > mine and _matches(o, o, most.get("among", {})):
			return false
	return true


static func _stat_now(eng: RulesEngine, o: GameObject, stat: String) -> int:
	match stat:
		"power":
			return eng.power_of(o)
		"toughness":
			return eng.toughness_of(o)
	return (o.definition as CardDefinition).cmc if o.definition is CardDefinition and not o.face_down else 0


static func _matches(obj: GameObject, source: GameObject, spec: Dictionary) -> bool:
	if spec.has("limits"):
		spec = _with_limits(obj, source, spec)
	if spec.has("never"):
		return false
	## "with the greatest power among creatures they control" (ties count)
	if spec.has("most"):
		var rest := spec.duplicate()
		rest.erase("most")
		return _matches(obj, source, rest) and _is_most(obj, spec["most"])
	## The copy of a prepared creature's spell in exile isn't a card (CR 707.12): nothing that looks for cards in exile finds it.
	if obj.spell_copy and obj.zone == EngineEnums.ZoneId.EXILE:
		return false
	## "cards in your graveyard that were put there from the battlefield this turn"
	if spec.has("put_there"):
		var pt_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if pt_game == null or int(obj.marks.get("gy_turn", -1)) != pt_game.turn_number:
			return false
		var pt_from := int(obj.marks.get("gy_from", -1))
		match str(spec["put_there"]):
			"BATTLEFIELD":
				if pt_from != EngineEnums.ZoneId.BATTLEFIELD:
					return false
			"LIBRARY":
				if pt_from != EngineEnums.ZoneId.LIBRARY:
					return false
			"NOT_BATTLEFIELD":
				if pt_from == EngineEnums.ZoneId.BATTLEFIELD:
					return false
	## "target creature card exiled with ~" (CR 607.2a)
	if bool(spec.get("exiled_with_self", false)) and (source == null or int(obj.marks.get("exiled_with", 0)) != source.object_id):
		return false
	if bool(spec.get("prepared_spell", false)) and not bool(obj.marks.get("prepared spell", false)):
		return false
	## "creatures that entered this turn"
	## "that was dealt damage this turn" (however much of it is still marked)
	if bool(spec.get("hurt_turn", false)):
		var hurt_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if hurt_game == null or int(obj.marks.get("damaged_by_turn", -1)) != hurt_game.turn_number:
			return false
	## "that entered from a graveyard or was cast from a graveyard" (with `owner`: your graveyard)
	if bool(spec.get("fought_turn", false)):
		var bout: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if bout == null or int(obj.marks.get("fought_turn", -1)) != bout.turn_number:
			return false
	if spec.has("entered_from") and int(obj.marks.get("entered_from", -1)) != int(EngineEnums.ZoneId.get(str(spec["entered_from"]), -2)):
		return false
	## "if it attacked during your last turn": its controller's, the turn before this one of theirs (or the latest, on another player's turn)
	if bool(spec.get("attacked_last_turn", false)):
		var past: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if past == null or obj.controller_id < 0 or int(obj.marks.get("attacked_in", -5)) != past.players[obj.controller_id].turns_taken \
				- (1 if past.active_player_id == obj.controller_id else 0):
			return false
	if bool(spec.get("entered_this_turn", false)):
		var ent_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if ent_game == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD or obj.entered_turn != ent_game.turn_number:
			return false
	## "target creature blocking it" / "target creature it's blocking" / "... blocking or blocked by ~"
	## "an artifact other than Dire Blunderbuss", in an ability it gave (OracleIr._name_giver)
	if spec.has("not_obj") and obj.object_id == int(spec["not_obj"]):
		return false
	if spec.has("in_combat_with_self"):
		var cb_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		var cs: CombatState = cb_game.combat as CombatState if cb_game != null and cb_game.combat is CombatState else null
		if cs == null or source == null:
			return false
		var blocks_it: bool = (cs.blockers.get(source.object_id, []) as Array).has(obj.object_id)
		var blocked_by_it: bool = (cs.blockers.get(obj.object_id, []) as Array).has(source.object_id)
		var how := str(spec["in_combat_with_self"])
		if not ((blocks_it and how != "BLOCKED") or (blocked_by_it and how != "BLOCKING")):
			return false
	## "creatures blocking enchanted creature": the one the source is on, or was on as it was sacrificed
	if spec.has("in_combat_with_host"):
		var hc_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		var hcs: CombatState = hc_game.combat as CombatState if hc_game != null and hc_game.combat is CombatState else null
		if hcs == null or source == null or source.attached_to == 0:
			return false
		if not (hcs.blockers.get(source.attached_to, []) as Array).has(obj.object_id) \
				and not (str(spec["in_combat_with_host"]) == "EITHER" and (hcs.blockers.get(obj.object_id, []) as Array).has(source.attached_to)):
			return false
	## "a spell with {X} in its mana cost", "a kicked spell", "a spell that's both white and black"
	if bool(spec.get("has_x", false)) and not (obj.definition is CardDefinition and (obj.definition as CardDefinition).mana_cost.contains("{X}")):
		return false
	if spec.has("not_cast_from") and obj.cast_from == int(EngineEnums.ZoneId.get(str(spec["not_cast_from"]), -2)):
		return false
	if bool(spec.get("kicked", false)) and obj.kicked <= 0:
		return false
	if spec.has("colors_all"):
		var have := obj.colors_now()
		if not (spec["colors_all"] as Array).all(func(c) -> bool: return have.has(str(c))):
			return false
	## "creatures that attacked this turn"
	if bool(spec.get("attacked_this_turn", false)):
		var atk_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if atk_game == null or obj.attacked_turn != atk_game.turn_number:
			return false
	if not _situation_ok(obj, spec):
		return false
	var ctrl := str(spec.get("controller", "ANY"))
	if ctrl == "SOURCE_CONTROLLER" and source != null and obj.controller_id != source.controller_id:
		return false
	if ctrl == "OPPONENT" and source != null and obj.controller_id == source.controller_id:
		return false
	if ctrl == "SOURCE_OWNER" and source != null and obj.owner_id != source.owner_id:
		return false
	if ctrl == "CHOSEN_PLAYER" and (source == null or obj.controller_id != source.chosen_player):
		return false
	if ctrl == "ENCHANTED_PLAYER" and (source == null or obj.controller_id != TargetingManager.decode_player(source.attached_to)):
		return false
	if spec.has("saddled") or spec.has("turned_up_this_turn"):
		var turn_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		for mk in {"saddled": "saddled_turn", "turned_up_this_turn": "turned_up_turn"}:
			if spec.has(mk) and (turn_game == null or int(obj.marks.get({"saddled": "saddled_turn", "turned_up_this_turn": "turned_up_turn"}[mk], -1)) != turn_game.turn_number):
				return false
	if bool(spec.get("suspected", false)) and not obj.suspected:
		return false
	if bool(spec.get("face_up", false)) and obj.face_down:
		return false
	if bool(spec.get("face_down", false)) and not obj.face_down:
		return false

	if spec.has("controller_id") and obj.controller_id != int(spec["controller_id"]):
		return false
	if spec.has("not_controller_id") and obj.controller_id == int(spec["not_controller_id"]):
		return false
	if spec.has("not_id") and obj.object_id == int(spec["not_id"]):
		return false
	if spec.has("not_ids") and (spec["not_ids"] as Array).has(obj.object_id):
		return false
	## "Commander creatures you own" (owned by the source's controller, whoever controls them now)
	if str(spec.get("owner", "")) == "SOURCE_CONTROLLER" and source != null and obj.owner_id != source.controller_id:
		return false
	if bool(spec.get("commander", false)) and not obj.is_commander:
		return false
	## "creatures you control with a +1/+1 counter on them"
	if spec.has("has_counter") and int(obj.counters.get(str(spec["has_counter"]), 0)) <= 0:
		return false
	## "with three or more level counters on it"
	if spec.has("no_counter"):
		for held in obj.counters:
			if int(obj.counters[held]) > 0 and str(spec["no_counter"]) in ["*", str(held)]:
				return false
	if spec.has("counters_min") and int(obj.counters.get(str(spec["counters_min"]["name"]), 0)) < int(spec["counters_min"]["n"]):
		return false
	## "not named ~"
	if bool(spec.get("not_same_name", false)) and source != null and obj.definition is CardDefinition and source.definition is CardDefinition \
			and (obj.definition as CardDefinition).name == (source.definition as CardDefinition).name:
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
	## "for each Aura attached to enchanted creature", "for each Aura attached to it" on an Aura: on the same thing as the source
	if bool(spec.get("attached_to_host", false)) and (source == null or source.attached_to == 0 or obj.attached_to != source.attached_to):
		return false
	## "target creature other than enchanted creature"
	if bool(spec.get("not_host", false)) and source != null and source.attached_to == obj.object_id:
		return false
	## "Curses attached to you"
	if bool(spec.get("attached_to_you", false)) and (source == null or obj.attached_to == 0 \
			or TargetingManager.decode_player(obj.attached_to) != source.controller_id):
		return false
	## "Equipment attached to that creature": an effect's own words, worked out by AbilityExecutor._each. (What it was on is still known when
	## that one has left: attached_to isn't cleared by it leaving.)
	if spec.has("on_ids") and (obj.attached_to == 0 or not (spec["on_ids"] as Array).has(obj.attached_to)):
		return false
	## "target Aura attached to a creature", "creature with a legendary Equipment attached to it"
	if spec.has("attached_to") or spec.has("has_attached"):
		var on_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if on_game == null:
			return false
		if spec.has("attached_to"):
			var on_it: GameObject = on_game.objects.get(obj.attached_to) if obj.attached_to != 0 else null
			if on_it == null or on_it.zone != EngineEnums.ZoneId.BATTLEFIELD or not _matches(on_it, source, spec["attached_to"]):
				return false
		if spec.has("has_attached"):
			var wears := false
			for wid in on_game.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
				var worn: GameObject = on_game.objects.get(wid)
				if worn != null and worn.attached_to == obj.object_id and _matches(worn, source, spec["has_attached"]):
					wears = true
					break
			if not wears:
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
	## Several specs that all have to hold ("nonland card that's a Cleric or Rogue").
	if spec.get("all") is Array and not (spec["all"] as Array).all(func(sub) -> bool: return _matches(obj, source, sub)):
		return false
	## "each creature except for tokens you control", "each creature that didn't enter this turn"
	if spec.get("none") is Array and (spec["none"] as Array).any(func(sub) -> bool: return _matches(obj, source, sub)):
		return false
	var def := _seen_def(obj)
	var now := _now(obj, spec)
	var type_line := str(now["type_line"]) if now.has("type_line") else (def.type_line if def else "")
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
		if sub.to_lower() in ["artifact", "creature", "enchantment", "instant", "sorcery", "land", "planeswalker", "battle", "kindred"]:
			if not type_line.contains(sub.capitalize()):
				return false
			sub = ""
	if sub != "" and not _has_subtype(def, type_line, sub, now):
		return false
	var not_sub := str(spec.get("not_subtype", "")).strip_edges()
	## "creatures that aren't of the chosen type"
	if not_sub == "$chosen":
		not_sub = source.chosen_type if source != null else ""
		if not_sub == "":
			return false
	if not_sub != "" and _has_subtype(def, type_line, not_sub, now):
		return false
	## "non-Vampire, non-Werewolf, non-Zombie creature" (Victim of Night): none of them
	for nsub in spec.get("not_subtypes", []):
		if _has_subtype(def, type_line, str(nsub), now):
			return false
	## All of several types ("artifact creature", "enchantment creature", "Goblin Shaman")
	for at in spec.get("and_types", []):
		if not type_line.to_lower().contains(str(at).to_lower()):
			return false
	for ast in spec.get("and_subtypes", []):
		if not _has_subtype(def, type_line, str(ast), now):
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
			if _has_subtype(def, type_line, str(t2), now):
				hit2 = true
				break
		if not hit2:
			return false
	## ("Basic Snow Land" is basic too)
	if bool(spec.get("basic_land", false)) and not (type_line.begins_with("Basic ") and type_line.contains("Land")):
		return false
	if bool(spec.get("not_basic_land", false)) and type_line.begins_with("Basic ") and type_line.contains("Land"):
		return false
	if bool(spec.get("nonbasic", false)) and type_line.begins_with("Basic "):
		return false
	## Historic (CR 700.6): an artifact, a legendary or a Saga.
	if bool(spec.get("historic", false)) and not (type_line.contains("Artifact") or type_line.contains("Legendary") or type_line.contains("Saga")):
		return false
	## "one or more colors" (All Is Dust): not colorless.
	if bool(spec.get("colored", false)) and (def == null or obj.colors_now().is_empty()):
		return false
	if spec.has("color_count") and (def == null or obj.colors_now().size() != int(spec["color_count"])):
		return false
	if bool(spec.get("multicolored", false)) and (def == null or obj.colors_now().size() < 2):
		return false
	if bool(spec.get("monocolored", false)) and (def == null or obj.colors_now().size() != 1):
		return false
	if bool(spec.get("colorless", false)) and (def == null or not obj.colors_now().is_empty()):
		return false
	if bool(spec.get("nontoken", false)) and obj.is_token:
		return false
	## "you own but don't control", "a spell you don't own"
	if spec.has("own") and source != null and (obj.owner_id == source.controller_id) != bool(spec["own"]):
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
	if kw_need != "" and not _keyword_now(def, kw_need, now):
		return false
	## Goaded by an effect, by a rule it has, or by an Aura on it (Psychic Impetus)
	if bool(spec.get("goaded", false)) and obj.goaded_by.is_empty() and (obj.marks.get("goaded_while", []) as Array).is_empty() \
			and not Array(now.get("keywords", [])).has("Goaded"):
		var ggs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if ggs == null or ggs.layers == null or layer_depth > 0 or ggs.layers.attached_specs(ggs, obj, "goaded").is_empty():
			return false
	var pw := int(now["power"]) if now.has("power") else (int(def.power) if def != null and str(def.power).is_valid_int() else 0)
	var tg := int(now["toughness"]) if now.has("toughness") else (int(def.toughness) if def != null and str(def.toughness).is_valid_int() else 0)
	if spec.has("power_min") and pw < int(spec["power_min"]):
		return false
	if spec.has("power_max") and pw > int(spec["power_max"]):
		return false
	if spec.has("toughness_min") and tg < int(spec["toughness_min"]):
		return false
	if spec.has("toughness_max") and tg > int(spec["toughness_max"]):
		return false
	## "with total power and toughness 5 or less"
	if spec.has("pt_total_max") and pw + tg > int(spec["pt_total_max"]):
		return false
	## "with power equal to its toughness", "with toughness greater than its power", "with power greater than its base power"
	match str(spec.get("pt_rel", "")):
		"EQUAL":
			if pw != tg:
				return false
		"TOUGHER":
			if tg <= pw:
				return false
		"GROWN":
			if pw <= int(now.get("base_power", pw)):
				return false
	if spec.has("adventure") and (def == null or not _has_adventure(def)):
		return false
	if spec.has("modal") and (def == null or not _is_modal(def)):
		return false
	if bool(spec.get("no_abilities", false)) and (def == null or _reminder().sub(def.oracle_text, "", true).strip_edges() != ""):
		return false
	## "an Aura card with enchant creature"
	if spec.has("enchant") and (def == null or not ("\n" + def.oracle_text.to_lower() + "\n").contains("\nenchant %s\n" % str(spec["enchant"]))):
		return false
	if spec.has("cost_any") and (def == null or not (spec["cost_any"] as Array).has(def.mana_cost)):
		return false
	if spec.has("base_pt") and not _base_pt_ok(spec["base_pt"], int(now.get("base_power", pw)), int(now.get("base_toughness", tg))):
		return false
	## CR 701.27g: a transforming double-faced permanent with its back face up
	if bool(spec.get("transformed", false)) and (obj.zone != EngineEnums.ZoneId.BATTLEFIELD or not (obj.front_def is CardDefinition) \
			or (obj.front_def as CardDefinition).modal_dfc or (obj.front_def as CardDefinition).flips or (obj.front_def as CardDefinition).back_face == null or obj.face_down):
		return false
	if bool(spec.get("damaged", false)) and obj.damage_marked <= 0:
		return false
	var not_kw := str(spec.get("not_keyword", "")).strip_edges()
	if not_kw != "" and _keyword_now(def, not_kw, now):
		return false
	if spec.has("mv_min") and (def == null or def.cmc < int(spec["mv_min"])):
		return false
	if spec.has("mv_odd") and (def == null or (def.cmc % 2 == 1) != bool(spec["mv_odd"])):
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
	## "that shares a creature type with it" (Coat of Arms: with the creature counting; Alpha Status: with the one ~ is on)
	if spec.has("shares_type") and not _shares_type(obj, source, str(spec["shares_type"]) == "HOST", def, type_line, now):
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
	elif spec.has("name") and (def == null or not str(spec["name"]).to_lower() in [def.name.to_lower(), def.name.split(" // ")[0].to_lower()]):
		return false
	## "target permanent not named ~"
	if spec.has("not_name") and def != null and str(spec["not_name"]).to_lower() in [def.name.to_lower(), def.name.split(" // ")[0].to_lower()]:
		return false
	var not_color := str(spec.get("not_color", "")).strip_edges()
	if not_color == "$chosen":
		not_color = source.chosen_color if source != null else ""
		if not_color == "":
			return false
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
	if not def.oracle_text.containsn(want.get_slice(" from ", 0)):
		return false
	## Only its keyword lines ("Flying, trample", "Cycling {2}", "Ward—Pay 3 life."): a sentence that names the keyword doesn't give it.
	var quality := want.get_slice(" from ", 1) if want.contains(" from ") else ""
	for raw in def.oracle_text.to_lower().split("\n"):
		var line := str(raw)
		if line.contains("("):
			line = _reminder().sub(line, "", true)
		line = line.strip_edges()
		if line.contains("."):
			if line.begins_with(want + "—") or line.begins_with(want + " —"):
				return true
			continue
		if line == want or line.begins_with(want + " ") or line.begins_with(want + "—") or line.begins_with(want + ",") or line.contains(", " + want):
			return true
		## ("Protection from black and from red")
		if quality != "" and line.contains(want.get_slice(" from ", 0) + " from ") and (line.contains("from %s," % quality) or line.ends_with("from " + quality)):
			return true
	return false


static var _reminder_re: RegEx = null


static func _reminder() -> RegEx:
	if _reminder_re == null:
		_reminder_re = RegEx.create_from_string("\\([^)]*\\)")
	return _reminder_re


## Changeling (CR 702.73): a creature with it is every creature type.
static func _is_changeling(def: CardDefinition, type_line: String) -> bool:
	return has_creature_types(type_line) and prints_changeling(def)


## (creatures and Kindred cards have creature types, CR 205.3m)
static func has_creature_types(type_line: String) -> bool:
	return type_line.contains("Creature") or type_line.contains("Kindred") or type_line.contains("Tribal")


static func prints_changeling(def: CardDefinition) -> bool:
	return def != null and (def.keywords.has("Changeling") or def.oracle_text.to_lower().begins_with("changeling"))


## Whether the type line has the subtype; a changeling has every creature type (CR 702.73a) but isn't an Equipment or a Forest.
static func _has_subtype(def: CardDefinition, type_line: String, sub: String, now: Dictionary = {}) -> bool:
	if _subtype_words(type_line).has(sub) or (sub.contains(" ") and type_line.contains(sub)):
		return true
	if not SubtypeDb.is_creature_type(sub):
		return false
	return has_creature_types(type_line) and bool(now["every_type"]) if now.has("every_type") else _is_changeling(def, type_line)


## "with base power 1" (CR 208.4b: before counters and what adds to it): `need` {of, p, t, cmp}.
static func _base_pt_ok(need: Dictionary, p: int, t: int) -> bool:
	var fits := func(n: int, want: int) -> bool:
		return n <= want if need["cmp"] == "or less" else (n >= want if need["cmp"] == "or greater" else n == want)
	match str(need["of"]):
		"power":
			return fits.call(p, int(need["p"]))
		"toughness":
			return fits.call(t, int(need["t"]))
		"power or toughness":
			return fits.call(p, int(need["p"])) or fits.call(t, int(need["t"]))
	return fits.call(p, int(need["p"])) and fits.call(t, int(need["t"]))


## Whether `obj` has a creature type in common with `source` (or with what `source` is on), as both are now.
static func _shares_type(obj: GameObject, source: GameObject, on_host: bool, def: CardDefinition, type_line: String, now: Dictionary) -> bool:
	var other := source
	if on_host and source != null:
		var game: GameState = source.game.get_ref() as GameState if source.game != null else null
		other = game.objects.get(source.attached_to) if game != null else null
	if other == null:
		return false
	var odef := _seen_def(other)
	var onow := _now(other, {"subtype": "Elf"})
	var oline := str(onow["type_line"]) if onow.has("type_line") else (odef.type_line if odef else "")
	for w in _subtype_words(oline):
		if SubtypeDb.is_creature_type(w) and _has_subtype(def, type_line, w, now):
			return true
	for w2 in _subtype_words(type_line):
		if SubtypeDb.is_creature_type(w2) and _has_subtype(odef, oline, w2, onow):
			return true
	return _has_subtype(def, type_line, "Elf", now) and _has_subtype(odef, oline, "Elf", onow)


static func _subtype_words(type_line: String) -> PackedStringArray:
	var parts := type_line.split("—")
	if parts.size() < 2:
		return PackedStringArray()
	return PackedStringArray(parts[parts.size() - 1].strip_edges().split(" ", false))


## An adventurer card (CR 715): its other half is an Adventure.
static func _has_adventure(def: CardDefinition) -> bool:
	return def.other_half != null and def.other_half.type_line.contains("Adventure")


## A modal spell (CR 700.2): "Choose one —", "choose up to two —".
static func _is_modal(def: CardDefinition) -> bool:
	return RegEx.create_from_string("(?im)^(?:.* )?choose (?:one|two|three|four|five|any number|up to|one or)[^\\n]* ?—|^spree|^tiered|^escalate").search(def.oracle_text) != null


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
