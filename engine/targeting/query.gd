class_name Query
extends RefCounted

const FirstSets := preload("res://engine/cards/first_sets.gd")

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


static func _kinds_of(obj: GameObject, type_line: String) -> int:
	var gs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
	var eng: RulesEngine = gs.engine.get_ref() as RulesEngine if gs != null and gs.engine != null else null
	if eng != null and eng.has_keyword(obj, "Changeling"):
		return SubtypeDb.creature_types()
	return KeywordRules.Fair._subtypes(type_line.get_slice("—", 1)).filter(func(w: String) -> bool: return SubtypeDb.is_creature_type(w)).size() if type_line.contains("—") else 0


## The name of a card as printed, or with the words its name stickers add (CR 123.6a).
static func called(obj: GameObject) -> String:
	var gs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
	return KeywordRules.Fair.name_of(obj) if gs != null and gs.stickered and not obj.face_down else (obj.definition as CardDefinition).name


## Whether that's its name: the one it's called by, or one of "all names of nonlegendary creature cards". A name after "*" is the name of
## something that has all those names itself (SearchEffects._name_meant).
static func goes_by(obj: GameObject, name: String) -> bool:
	var its := called(obj).to_lower()
	var asked := name.trim_prefix("*").to_lower()
	if asked == "" or its == "":
		return false
	return asked in [its, its.get_slice(" // ", 0)] or also_named(obj, asked) or (name.begins_with("*") and is_common_name(_state_of(obj), its))


static func also_named(obj: GameObject, name: String) -> bool:
	var gs := _state_of(obj)
	return gs != null and not gs.all_names.is_empty() and gs.all_names.has(obj.object_id) and is_common_name(gs, name)


static func same_name(a: GameObject, b: GameObject) -> bool:
	var gs := _state_of(a)
	return called(a) == called(b) or also_named(a, called(b)) or also_named(b, called(a)) \
		or (gs != null and gs.all_names.has(a.object_id) and gs.all_names.has(b.object_id))


## The name of a nonlegendary creature card.
static func is_common_name(gs: GameState, name: String) -> bool:
	var engine: RulesEngine = gs.engine.get_ref() as RulesEngine if gs != null and gs.engine != null else null
	var def: CardDefinition = engine.cards.definition_for(name) if engine != null and engine.cards != null and name != "" else null
	return def != null and def.type_line.contains("Creature") and not def.type_line.contains("Legendary")


static func _state_of(obj: GameObject) -> GameState:
	return obj.game.get_ref() as GameState if obj != null and obj.game != null else null


## The names a card or permanent has (CR 201.2): both halves of a split card, otherwise the one it goes by.
static func names(def: CardDefinition) -> Array:
	if def == null or def.name == "":
		return []
	var parts := def.name.split(" // ")
	return Array(parts) if def.is_split else [parts[0]]


## "with the same name as ...": BATTLEFIELD (a permanent), GRAVEYARD (a card in your graveyard), {exiled_with: true} (a card exiled with the
## source), {self: true} (the source), or {among: query, zone} (another permanent like that, or another card like that in your graveyard).
static func _named_like(obj: GameObject, source: GameObject, what: Variant) -> bool:
	var gs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
	if gs == null or not (obj.definition is CardDefinition) or (obj.face_down and obj.zone != EngineEnums.ZoneId.EXILE):
		return false
	var mine := names(obj.definition as CardDefinition)
	if mine.is_empty():
		return false
	var others: Array = []
	var q := {}
	if what is Dictionary and bool((what as Dictionary).get("self", false)):
		## (~ has its own name too)
		return source != null and source.definition is CardDefinition and (names(source.definition as CardDefinition).any(func(n: String) -> bool: return mine.has(n)) \
			or same_name(obj, source))
	elif what is Dictionary and bool((what as Dictionary).get("exiled_with", false)):
		if source == null:
			return false
		for p in gs.players.size():
			for id in gs.zones.get_zone(EngineEnums.ZoneId.EXILE, p).object_ids:
				var x: GameObject = gs.objects.get(id)
				if x != null and (int(x.marks.get("exiled_with", 0)) == source.object_id or source.imprinted.has(id)):
					others.append(x)
	else:
		var there := str(what) if what is String else str((what as Dictionary).get("zone", "BATTLEFIELD"))
		q = {} if what is String else (what as Dictionary).get("among", {})
		var zone: Zone = gs.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) if there == "BATTLEFIELD" \
				else gs.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, source.controller_id if source != null else obj.controller_id)
		others = zone.object_ids.map(func(i: int) -> GameObject: return gs.objects.get(i))
	for raw in others:
		var o := raw as GameObject
		if o == null or o == obj or o.object_id == obj.object_id or not (o.definition is CardDefinition) or (o.face_down and o.zone == EngineEnums.ZoneId.BATTLEFIELD):
			continue
		if (names(o.definition as CardDefinition).any(func(n: String) -> bool: return mine.has(n)) or same_name(obj, o)) and (q.is_empty() or _matches(o, source if source != null else o, q)):
			return true
	return false


## Whether something has no abilities at all: nothing printed that it still has, and nothing it was given. A basic land's mana ability
## counts (CR 305.6); a face-down permanent has none (CR 708.2a).
static func has_no_abilities(obj: GameObject, def: CardDefinition, now: Dictionary) -> bool:
	if def == null and not obj.face_down:
		return true
	## (a rule about it, "can't be blocked", isn't an ability of its own)
	if Array(now.get("keywords", PackedStringArray())).any(func(kw: String) -> bool: return not OracleIr.CombatWords.is_rule(kw)) \
			or (now.get("applied", []) as Array).any(func(a: Variant) -> bool: return ((a as Array)[1] as Dictionary).has("grant_text") or ((a as Array)[1] as Dictionary).has("grant_tap_mana")):
		return false
	if obj.face_down and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
		return true
	if (now.get("losses", []) as Array).any(func(l: Variant) -> bool: return str((l as Array)[1]) == "*"):
		return true
	if def.type_line.contains("Land") and def.type_line.contains("Basic"):
		return false
	return _reminder().sub(def.oracle_text, "", true).strip_edges() == "" and def.abilities.is_empty()


## >0 while LayerManager works out what something is; `in_progress` is what it knows so far about the object it's on ({object id:
## {type_line, keywords}}).
static var layer_depth: int = 0
static var in_progress: Dictionary = {}

const PT_KEYS := ["chosen_number", "pt_rel", "power_odd", "base_pt", "power_min", "power_max", "toughness_min", "toughness_max", "pt_total_max"]
const KEYWORD_KEYS := ["keyword", "not_keyword", "goaded", "no_abilities"]
const TYPE_KEYS := ["land_pair_first", "shares_type", "kin", "typed", "type", "not_type", "not_types", "type_any", "and_types", "and_subtypes", "subtype", "not_subtype", "not_subtypes", "subtype_any", "basic_land", "nonbasic",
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
	if obj.zone != EngineEnums.ZoneId.BATTLEFIELD and (gs.layers.board(gs)["elsewhere"] as Array).is_empty() and (gs.layers.board(gs)["beyond"] as Array).is_empty():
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


## Keyword abilities that are activated abilities and aren't written out as such (KeywordRules.kw_of).
const ACTED := ["cycling", "ninjutsu", "commander_ninjutsu", "transmute", "transfigure", "outlast", "level_up", "scavenge", "unearth", "embalm", "eternalize", "encore", "fortify",
	"reconfigure", "aura_swap", "crew", "saddle", "station", "reinforce", "forecast"]


## How many activated abilities a card has; `among`: those it has now (LayerManager.abilities_for), mana abilities counted too.
static func acts_on(obj: GameObject, among: Variant = null) -> int:
	if not (obj.definition is CardDefinition) or (obj.face_down and among == null):
		return 0
	var kw := (obj.definition as CardDefinition).kw() if not obj.face_down else {}
	var list: Array = among if among is Array else (obj.definition as CardDefinition).abilities
	return ACTED.filter(func(k: String) -> bool: return kw.has(k)).size() + list.filter(func(a: Variant) -> bool:
		return a is Ability and ((a as Ability).is_activated() or (among != null and (a as Ability).is_mana())) and (among != null or not (a as Ability).is_mana())).size()


## A face-down permanent has no name, mana value or text (CR 708.2a).
static var _face_down_def: CardDefinition = null


static func face_down_def() -> CardDefinition:
	if _face_down_def == null:
		_face_down_def = CardDefinition.new()
		_face_down_def.type_line = "Creature"
		_face_down_def.power = "2"
		_face_down_def.toughness = "2"
	return _face_down_def


## What a face-down permanent is while the effect that turned it says so ("They're 2/2 Horror creatures.").
static var _down_defs: Dictionary = {}


static func down_def(as_what: Dictionary) -> CardDefinition:
	var key := JSON.stringify(as_what)
	if not _down_defs.has(key):
		var d := CardDefinition.new()
		d.type_line = str(as_what.get("type_line", "Creature"))
		d.power = str(int(as_what["p"])) if as_what.has("p") else ""
		d.toughness = str(int(as_what["t"])) if as_what.has("t") else ""
		_down_defs[key] = d
	return _down_defs[key]


static func _seen_def(obj: GameObject) -> CardDefinition:
	if obj.face_down and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
		if obj.marks.has("down_as"):
			return down_def(obj.marks["down_as"])
		return face_down_def()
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
	out["tapped"] = obj.tapped
	out["suspected"] = obj.suspected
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
			(out.get_or_add("auras", []) as Array).append(on.controller_id)
			if on.controller_id == obj.controller_id:
				out.modified = true
	return out


static func _situation_ok(obj: GameObject, spec: Dictionary) -> bool:
	var asked := false
	for k in STATE_KEYS:
		if bool(spec.get(k, false)) or (k == "in_combat" and spec.has(k)):
			asked = true
			break
	if not asked:
		return true
	var s := situation(obj)
	for k2 in ["attacking", "blocking", "enchanted", "equipped", "modified", "blocked", "unblocked"]:
		if bool(spec.get(k2, false)) and not bool(s.get(k2, false)):
			return false
	if spec.has("in_combat") and bool(spec["in_combat"]) != (bool(s.attacking) or bool(s.blocking)):
		return false
	return not (bool(spec.get("nonattacking", false)) and bool(s.attacking)) and not (bool(spec.get("nonblocking", false)) and bool(s.blocking))


## "creature that's attacking you" / "... one of your opponents" (`attacks`: YOU or OPPONENT, seen from the source; `walkers`: "or a
## planeswalker you control" too). SAME: what the source attacks, ITSELF: the source.
static func _attacks_ok(obj: GameObject, source: GameObject, whom: String, walkers: bool = false) -> bool:
	var gs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
	var eng: RulesEngine = gs.engine.get_ref() if gs != null and gs.engine != null else null
	if eng == null or source == null or not (gs.combat is CombatState) or not (gs.combat as CombatState).attacker_ids.has(obj.object_id):
		return false
	var cs := gs.combat as CombatState
	if whom == "SAME":
		return cs.attacker_ids.has(source.object_id) and int(cs.attacked.get(obj.object_id, 0)) == int(cs.attacked.get(source.object_id, 0)) \
			and eng.defender_of(obj.object_id) == eng.defender_of(source.object_id)
	## ("unless it's attacking its owner or a permanent its owner controls")
	if whom == "NOT_OWNER":
		var at := RulesEngine.AttackTargets.thing(eng, obj.object_id)
		return (at.controller_id if at != null else eng.defender_of(obj.object_id)) != obj.owner_id
	if whom == "ITSELF":
		return int(cs.attacked.get(obj.object_id, 0)) == source.object_id
	if whom == "A_BATTLE":
		return RulesEngine.AttackTargets.kind_of(eng, RulesEngine.AttackTargets.thing(eng, obj.object_id)) == "BATTLE"
	var seat := source.controller_id
	if whom == "CHOSEN":
		seat = source.chosen_player
	elif whom == "ENCHANTED":
		seat = TargetingManager.decode_player(source.attached_to)
	if whom == "OPPONENT":
		return gs.players.any(func(p: PlayerState) -> bool: return p.player_id != seat and RulesEngine.AttackTargets.attacks(eng, obj.object_id, p.player_id, walkers))
	return seat >= 0 and RulesEngine.AttackTargets.attacks(eng, obj.object_id, seat, walkers)


## Whether it blocked or was blocked this turn: `by` a query for the other creature, `self` that other creature is the source; `as` BLOCKED (it was
## blocked) or BLOCKING (it blocked); `now` only in this combat.
static func _fought(obj: GameObject, source: GameObject, how: Dictionary) -> bool:
	var gs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
	if gs == null:
		return false
	for b in gs.blocks_this_turn:
		if bool(how.get("now", false)) and (gs.combat == null or int(b["combat"]) != gs.combat.get_instance_id()):
			continue
		for part in [["attacker", "blocker", "BLOCKED"], ["blocker", "attacker", "BLOCKING"]]:
			var other: GameObject = b[part[1]]
			if (b[part[0]] as GameObject).object_id != obj.object_id or not str(how.get("as", "")) in ["", str(part[2])]:
				continue
			## (the source may have left since: what died is linked to what it is now)
			if bool(how.get("self", false)) and (source == null or not other.object_id in [source.object_id, source.linked_from]):
				continue
			if how.has("id") and other.object_id != int(how["id"]):
				continue
			if not how.has("by") or _matches(other, source if source != null else other, how["by"]):
				return true
	return false


## "with mana value X or less", "with power less than or equal to ~'s power": spec.limits {mv_max / power_max ...: amount}, worked out
## now (RulesEngine.amount_now). {"never": true} when there is no game to ask.
## `later`: what depends on the thing looked at ("in its controller's graveyard", "counters on it") stays a limit, to be worked out for each one.
static func _with_limits(obj: GameObject, source: GameObject, spec: Dictionary, later: bool = false) -> Dictionary:
	var out := spec.duplicate()
	out.erase("limits")
	if later:
		var own := {}
		for k in (spec["limits"] as Dictionary):
			var by: Variant = spec["limits"][k]
			if by is Dictionary and (by as Dictionary).has("its"):
				own[k] = by
		if not own.is_empty():
			var rest: Dictionary = (spec["limits"] as Dictionary).duplicate()
			for k in own:
				rest.erase(k)
			spec = spec.duplicate()
			spec["limits"] = rest
			out["limits"] = own
	var gs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
	if gs == null and source != null and source.game != null:
		gs = source.game.get_ref() as GameState
	var eng: Variant = gs.engine.get_ref() if gs != null and gs.engine != null else null
	if eng == null:
		return {"never": true}
	for k in (spec["limits"] as Dictionary):
		var lim: Variant = spec["limits"][k]
		## ("target card with the same name as that spell")
		if str(k) == "name":
			out["name"] = eng.name_now(source)
			continue
		## ("each artifact with mana value less than or equal to the number of rust counters on it": on that artifact)
		## ("with mana value less than or equal to the number of cards in its controller's graveyard")
		if lim is Dictionary and str((lim as Dictionary).get("its", "")) == "GRAVEYARD":
			var whose := obj.controller_id if obj.controller_id >= 0 else obj.owner_id
			out[k] = gs.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, whose).object_ids.size()
			continue
		if lim is Dictionary and (lim as Dictionary).get("its") is bool and bool((lim as Dictionary)["its"]):
			out[k] = int(obj.counters.get(str((lim as Dictionary)["name"]), 0)) + int((lim as Dictionary).get("add", 0))
			continue
		## ("with mana value less than ~'s loyalty")
		if str(k) == "mv_below":
			out["mv_max"] = mini(int(out.get("mv_max", 999)), int(eng.amount_now(source, lim)) - 1)
			continue
		out[k] = int(eng.amount_now(source, lim))
	return out


## Whether nothing it's compared with has more: {stat, among: a query, of: SAME (its controller's things) / ALL}.
static func _is_most(obj: GameObject, most: Dictionary, by: GameObject = null) -> bool:
	var gs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
	var eng: RulesEngine = gs.engine.get_ref() as RulesEngine if gs != null and gs.engine != null else null
	## ("the creature card in your graveyard with the greatest power")
	if eng != null and obj.zone == EngineEnums.ZoneId.GRAVEYARD and most.has("yard"):
		return (gs.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, obj.owner_id) as Zone).object_ids.all(func(id: Variant) -> bool:
			var c: GameObject = gs.objects.get(id)
			return c == null or not _matches(c, c, most.get("among", {})) or _stat_now(eng, c, str(most["stat"])) <= _stat_now(eng, obj, str(most["stat"])))
	if eng == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return false
	var mine := _stat_now(eng, obj, str(most["stat"]))
	for oid in (gs.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) as Zone).object_ids:
		var o: GameObject = gs.objects.get(oid)
		if o == null or o.phased_out or (str(most.get("of", "SAME")) == "SAME" and o.controller_id != obj.controller_id):
			continue
		## (`least`: "with the lowest toughness among creatures you don't control", `among` about whoever asks)
		var theirs := _stat_now(eng, o, str(most["stat"]))
		if (theirs < mine if bool(most.get("least", false)) else theirs > mine) and _matches(o, by if bool(most.get("least", false)) else o, most.get("among", {})):
			return false
	return true


static func _stat_now(eng: RulesEngine, o: GameObject, stat: String) -> int:
	match stat:
		"power":
			return eng.power_of(o)
		"toughness":
			return eng.toughness_of(o)
	return (o.definition as CardDefinition).cmc if o.definition is CardDefinition and not o.face_down else 0


## Whether a card has an activated ability (CR 602.1: "[cost]: [effect]", keywords included), or one with {T} in its cost.
static func has_activated(def: CardDefinition, by_tapping: bool, no_mana: bool = false) -> bool:
	if def == null:
		return false
	for a in def.abilities:
		var ab := a as Ability
		if ab != null and (ab.kind == &"ACTIVATED" or (ab.kind == &"MANA" and not no_mana)) and not ab.costs.is_empty() and (not by_tapping or ab.has_tap_cost()):
			return true
	if def.is_basic_land() and not no_mana:
		return true
	if by_tapping:
		return def.kw().has("outlast")
	return ["cycling", "crew", "saddle", "station", "level_up", "outlast", "ninjutsu", "unearth", "scavenge", "embalm", "eternalize", "encore", "transmute", "transfigure", "fortify",
		"reconfigure", "reinforce", "channel", "aura_swap", "typecycling"].any(func(k: String) -> bool: return def.kw().has(k))


static func _has_twin(obj: GameObject) -> bool:
	var gs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
	if gs == null or obj.face_down or not (obj.definition is CardDefinition):
		return false
	return (gs.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) as Zone).object_ids.any(func(id: Variant) -> bool:
		var o: GameObject = gs.objects.get(id)
		return o != null and o != obj and not o.face_down and o.definition is CardDefinition and same_name(o, obj))


## "each creature that entered the battlefield under your control this turn", whoever controls it now
static func _entered_under(obj: GameObject, pid: int) -> bool:
	var gs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
	return gs != null and gs.entered_this_turn.any(func(row: Dictionary) -> bool: return row["obj"] == obj and int(row["controller"]) == pid)


## {query, min / max}: how many of those the controller of `obj` controls
static func _seat_has(obj: GameObject, need: Dictionary) -> bool:
	var gs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
	if gs == null:
		return false
	var n := 0
	for oid in gs.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = gs.objects.get(oid)
		if o != null and o.controller_id == obj.controller_id and _matches(o, o, need["query"]):
			n += 1
	return n >= int(need.get("min", 0)) and n <= int(need.get("max", 100000))


## Another card with its name in the same hand.
static func _twin_held(obj: GameObject) -> bool:
	var gs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
	if gs == null or obj.zone != EngineEnums.ZoneId.HAND or not (obj.definition is CardDefinition):
		return false
	return gs.zones.get_zone(EngineEnums.ZoneId.HAND, obj.owner_id).object_ids.any(func(id: int) -> bool:
		var o: GameObject = gs.objects.get(id)
		return o != null and o != obj and o.definition is CardDefinition and (o.definition as CardDefinition).name == (obj.definition as CardDefinition).name)


## "Its power is greater than each other creature's power."
static func _strongest(obj: GameObject) -> bool:
	var gs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
	var eng: RulesEngine = gs.engine.get_ref() if gs != null and gs.engine != null else null
	if eng == null or not eng.is_creature_now(obj):
		return false
	var its := eng.power_of(obj)
	return not gs.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids.any(func(id: int) -> bool:
		var o: GameObject = gs.objects.get(id)
		return o != null and o != obj and not o.phased_out and eng.is_creature_now(o) and eng.power_of(o) >= its)


static func _laid_turn(obj: GameObject, source: GameObject, counter: String) -> bool:
	var gs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
	return gs != null and source != null and gs.counters_this_turn.any(func(laid: Dictionary) -> bool:
		return int(laid["obj"]) == obj.object_id and counter in ["*", str(laid["name"])] and int(laid.get("by", -1)) == source.controller_id)


static func _matches(obj: GameObject, source: GameObject, spec: Dictionary) -> bool:
	if spec.has("limits"):
		spec = _with_limits(obj, source, spec)
	if spec.has("never"):
		return false
	## the source itself: "~ or an Equipment attached to it", "another Wizard" (as {none: [{self}]})
	if bool(spec.get("self", false)) and (source == null or not (obj == source or obj.object_id in [source.object_id, source.linked_from] or obj.linked_from == source.object_id)):
		return false
	## "other than enchanted creature"
	if bool(spec.get("is_host", false)) and (source == null or source.attached_to != obj.object_id):
		return false
	if bool(spec.get("paired_with_source", false)) and (source == null or source.paired_with != obj.object_id):
		return false
	## "that's attacking alone"
	if bool(spec.get("alone", false)):
		var fight: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if fight == null or not fight.combat is CombatState or (fight.combat as CombatState).attacker_ids != [obj.object_id]:
			return false
	## "basic lands each player controls ... as long as that player controls three or fewer lands"
	if spec.get("seat_has") is Dictionary and not _seat_has(obj, spec["seat_has"]):
		return false
	## "with the greatest power among creatures they control" (ties count)
	if spec.has("most"):
		var rest := spec.duplicate()
		rest.erase("most")
		return _matches(obj, source, rest) and _is_most(obj, spec["most"], source)
	## "with a name sticker on it", "stickered" (CR 123); "that hasn't been phased out with ~"
	if spec.has("stickered") and not KeywordRules.Fair.has(obj, str(spec["stickered"])):
		return false
	if bool(spec.get("rode_with_self", false)) and (source == null or not (source.marks.get("rode", []) as Array).has(obj.object_id)):
		return false
	## The copy of a prepared creature's spell in exile isn't a card (CR 707.12): nothing that looks for cards in exile finds it.
	if obj.spell_copy and obj.zone == EngineEnums.ZoneId.EXILE:
		return false
	## "that was milled this turn", "that wasn't put there this combat", "creatures attacking your opponents and/or planeswalkers they control"
	if spec.has("milled_now") or spec.has("dead_before_combat") or spec.has("raids_foes"):
		var its_game := obj.game.get_ref() as GameState if obj.game != null else null
		if its_game == null or (spec.has("milled_now") and (not bool(obj.marks.get("gy_milled", false)) or int(obj.marks.get("gy_turn", -1)) != its_game.turn_number)):
			return false
		if spec.has("dead_before_combat") and its_game.combat is CombatState and int(obj.marks.get("gy_combat", 0)) == (its_game.combat as CombatState).get_instance_id():
			return false
		if spec.has("raids_foes"):
			var eng := its_game.engine.get_ref() as RulesEngine
			var hit := RulesEngine.AttackTargets.thing(eng, obj.object_id)
			if source == null or (hit != null and not eng.is_planeswalker_now(hit)) or eng.defender_of(obj.object_id) in [-1, source.controller_id]:
				return false
	## "that dealt combat damage to you this turn" (you: whose effect it is)
	if spec.has("struck_you"):
		var fought := obj.game.get_ref() as GameState if obj.game != null else null
		if fought == null or source == null or source.controller_id < 0 or not fought.players[source.controller_id].struck_by_turn.has(obj.object_id):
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
			"MILLED":
				if not bool(obj.marks.get("gy_milled", false)):
					return false
			"NOT_BATTLEFIELD":
				if pt_from == EngineEnums.ZoneId.BATTLEFIELD:
					return false
	## "target creature card exiled with ~" (CR 607.2a)
	## "a card exiled with ~" that has just been cast or played
	if bool(spec.get("was_exiled_with_self", false)) and (source == null or int(obj.marks.get("was_exiled_with", 0)) != source.object_id):
		return false
	## "land that could produce {C}" (CR 106.7: what its mana abilities could make)
	if spec.has("could_make"):
		var land_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		var its_engine: RulesEngine = land_game.engine.get_ref() as RulesEngine if land_game != null and land_game.engine != null else null
		if its_engine == null or not its_engine.could_make(obj).has(str(spec["could_make"])):
			return false
	## "planeswalker that was activated this turn"
	if bool(spec.get("loyalty_used", false)):
		var used_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if used_game == null or obj.loyalty_turn != used_game.turn_number:
			return false
	## "cards in your graveyard that you cycled or discarded this turn"
	if bool(spec.get("discarded_turn", false)):
		var tossed_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if tossed_game == null or obj.discarded_turn != tossed_game.turn_number:
			return false
	if bool(spec.get("exiled_with_self", false)) and (source == null or int(obj.marks.get("exiled_with", 0)) != source.object_id):
		return false
	## ("the last card exiled with ~")
	if bool(spec.get("noted_card", false)) and (source == null or str(source.marks.get("last_out", "")) != obj.instance_uuid):
		return false
	## ("creature cards with activated abilities that aren't mana abilities")
	if spec.has("has_act") and (acts_on(obj) > 0) != bool(spec["has_act"]):
		return false
	## "spells that share a card type with the exiled card" (imprint)
	if bool(spec.get("type_of_exiled", false)):
		var gst: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		var alike := false
		for gone in (gst.objects.values() if gst != null and source != null and not obj.face_down and obj.definition is CardDefinition else []):
			if (gone as GameObject).zone == EngineEnums.ZoneId.EXILE and int((gone as GameObject).marks.get("exiled_with", 0)) == source.object_id \
					and not (gone as GameObject).face_down and (gone as GameObject).definition is CardDefinition:
				for cw in ["Artifact", "Battle", "Creature", "Enchantment", "Instant", "Kindred", "Land", "Planeswalker", "Sorcery"]:
					alike = alike or ((obj.definition as CardDefinition).type_line.contains(cw) and ((gone as GameObject).definition as CardDefinition).type_line.contains(cw))
		if not alike:
			return false
	## ("shares a color with the exiled card")
	if bool(spec.get("hue_of_exiled", false)):
		var hue_state: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if hue_state == null or source == null or not hue_state.objects.values().any(func(gone: GameObject) -> bool:
			return gone.zone == EngineEnums.ZoneId.EXILE and int(gone.marks.get("exiled_with", 0)) == source.object_id and not gone.face_down and gone.definition is CardDefinition \
				and Array(gone.colors_now()).any(func(c: Variant) -> bool: return obj.colors_now().has(str(c)))):
			return false
	## "that share a color with that card": the top card of its controller's library
	if bool(spec.get("hue_of_top", false)):
		var top_state: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		var deck: Zone = top_state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, source.controller_id) if top_state != null and source != null else null
		var topmost: GameObject = top_state.objects.get(int(deck.object_ids[0])) if deck != null and not deck.object_ids.is_empty() else null
		if topmost == null or not Array(topmost.colors_now()).any(func(c: Variant) -> bool: return obj.colors_now().has(str(c))):
			return false
	## "controlled by players who chose war"
	if spec.has("said") and (source == null or str((source.marks.get("said", {}) as Dictionary).get(obj.controller_id, "")) != str(spec["said"])):
		return false
	## The permanent chosen for the source (CHOOSE_AS PERMANENT), or (false) anything but that
	if spec.has("the_chosen") and (source != null and int(source.marks.get("chosen_object", 0)) == obj.object_id) != bool(spec["the_chosen"]):
		return false
	## "a creature that fought this turn"
	if bool(spec.get("has_fought", false)) and (obj.game == null or int(obj.marks.get("brawled_turn", -1)) != (obj.game.get_ref() as GameState).turn_number):
		return false
	## "that shares a mana value with the exiled card"
	if bool(spec.get("mv_of_exiled", false)):
		var mv_state: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if mv_state == null or source == null or not mv_state.objects.values().any(func(gone: GameObject) -> bool:
			return gone.zone == EngineEnums.ZoneId.EXILE and int(gone.marks.get("exiled_with", 0)) == source.object_id and not gone.face_down and gone.definition is CardDefinition \
				and RulesEngine.mana_value(gone) == RulesEngine.mana_value(obj)):
			return false
	## "with the chosen names" (Null Chamber)
	if bool(spec.get("named_here", false)) and (source == null or not (source.marks.get("names", []) as Array).has(called(obj))):
		return false
	## "with a name originally printed in the Antiquities expansion" (CR 206.3)
	if spec.has("first_in") and (obj.face_down or not (obj.definition is CardDefinition) or not FirstSets.has(str(spec["first_in"]), called(obj))):
		return false
	if bool(spec.get("prepared_spell", false)) and not bool(obj.marks.get("prepared spell", false)):
		return false
	## "target creature that dealt damage to you this turn"
	if bool(spec.get("hurt_you_turn", false)):
		var hit_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		var hit_pid := source.controller_id if source != null else -1
		if hit_game == null or hit_pid < 0 or not hit_game.players[hit_pid].hurt_by_turn.has(obj.object_id):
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
	## "a spell with {H} in its mana cost" ({W/P} and the like)
	if bool(spec.get("phyrexian_cost", false)) and not (obj.definition is CardDefinition and (obj.definition as CardDefinition).mana_cost.to_upper().contains("/P}")):
		return false
	## "a land or double-faced card" (CR 712.1: transforming and modal ones)
	if bool(spec.get("two_faced", false)) and not (obj.definition is CardDefinition and (obj.definition as CardDefinition).back_face != null):
		return false
	## "whose controller has eight or more cards in their graveyard", "that attacked you this turn", "each battle they protect"
	if spec.has("seat_yard_min") or spec.has("attacked_seat") or spec.has("guarded"):
		var now_game := obj.game.get_ref() as GameState if obj.game != null else null
		if now_game == null:
			return false
		if spec.has("seat_yard_min") and now_game.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, obj.controller_id).object_ids.size() < int(spec["seat_yard_min"]):
			return false
		if spec.has("attacked_seat") and (source == null or int(obj.marks.get("attacked_seats_turn", -1)) != now_game.turn_number or not (obj.marks.get("attacked_seats", []) as Array).has(source.controller_id)):
			return false
		if spec.has("guarded") and (source == null or RulesEngine.AttackTargets.protector(now_game.engine.get_ref() as RulesEngine, obj) == source.controller_id):
			return false

	if spec.has("entered_from") and int(obj.marks.get("entered_from", -1)) != int(EngineEnums.ZoneId.get(str(spec["entered_from"]), -2)):
		return false
	## "if it attacked during your last turn": its controller's, the turn before this one of theirs (or the latest, on another player's turn)
	if bool(spec.get("foretold", false)) and (obj.zone != EngineEnums.ZoneId.EXILE or obj.exile_cast != "foretell"):
		return false
	## "that entered since your last turn ended"
	if bool(spec.get("entered_since_yours", false)):
		var since: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if since == null or source == null or source.controller_id < 0 or obj.entered_turn <= since.players[source.controller_id].last_turn_ended:
			return false
	if bool(spec.get("attacked_last_turn", false)):
		var past: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if past == null or obj.controller_id < 0 or int(obj.marks.get("attacked_in", -5)) != past.players[obj.controller_id].turns_taken \
				- (1 if past.active_player_id == obj.controller_id else 0):
			return false
	## ("a creature that they controlled since the beginning of the turn")
	if spec.has("settled") and obj.summoned_this_turn == bool(spec["settled"]):
		return false
	## ("a Vehicle crewed by ~ this turn", "a creature that saddled it this turn")
	if spec.has("driven_by_self"):
		var way := str(spec["driven_by_self"])
		var drive_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if drive_game == null or source == null or int(obj.marks.get(way + "_turn", -1)) != drive_game.turn_number or not (obj.marks.get(way + "_by", []) as Array).has(source.object_id):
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
	## "that blocked or was blocked by a Zombie this turn", "all creatures it blocked this turn", "each creature it was fighting as it died"
	if spec.has("fought") and not _fought(obj, source, spec["fought"]):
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
	## "target creature you cast this turn": the permanent that spell became
	if bool(spec.get("cast_by_you", false)):
		var table: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if table == null or source == null or obj.linked_from == 0 or source.controller_id < 0 \
				or not (table.players[source.controller_id] as PlayerState).spells_cast.any(func(o: GameObject) -> bool: return o.object_id == obj.linked_from):
			return false
	if spec.has("cast_from") and obj.cast_from != int(EngineEnums.ZoneId.get(str(spec["cast_from"]), -2)):
		return false
	## "that dealt damage this turn", "that blocked this turn": the turn is noted on the permanent as it happens
	if spec.has("marked_turn"):
		var in_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if in_game == null or int(obj.marks.get(str(spec["marked_turn"]), -1)) != in_game.turn_number:
			return false
	## "Whenever you cast a spell using teamwork"
	if spec.has("cast_mark") and not obj.marks.has(str(spec["cast_mark"])):
		return false
	## "with a mana ability", "with a morph ability"
	if bool(spec.get("mana_ability", false)) or bool(spec.get("morphs", false)):
		var its_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if its_game == null or its_game.layers == null or (obj.face_down and not bool(spec.get("morphs", false))) or its_game.layers.loses_abilities(its_game, obj):
			return false
		if bool(spec.get("mana_ability", false)) and not its_game.layers.abilities_for(its_game, obj).any(func(a: Variant) -> bool: return (a as Ability).kind == &"MANA"):
			return false
		if bool(spec.get("morphs", false)):
			var own_kw: Dictionary = (obj.definition as CardDefinition).kw() if obj.definition is CardDefinition else {}
			if not (own_kw.has("morph") or own_kw.has("megamorph")):
				return false
	if spec.has("not_cast_from") and obj.cast_from == int(EngineEnums.ZoneId.get(str(spec["not_cast_from"]), -2)):
		return false
	## ("creatures banded with ~")
	if bool(spec.get("banded", false)) and (source == null or on_game_of(obj) == null or not (on_game_of(obj).engine.get_ref().band_mates(source.object_id) as Array).has(obj.object_id)):
		return false
	## ("tapped this turn to pay for its abilities")
	if bool(spec.get("tapped_for_self", false)):
		var used_for: Array = obj.marks.get("tapped_for", [])
		if source == null or on_game_of(obj) == null or not used_for.any(func(t: Array) -> bool: return int(t[0]) == on_game_of(obj).turn_number and int(t[1]) in [source.object_id, source.linked_from]):
			return false
	if int(spec.get("controller_poison_min", 0)) > 0 and (on_game_of(obj) == null or on_game_of(obj).players[obj.controller_id].poison < int(spec["controller_poison_min"])):
		return false
	## ("the token" ~ created, "the creature put onto the battlefield with ~")
	if spec.has("made_by_self") and (source == null or not int(obj.marks.get("made_by", -1)) in [source.object_id, source.linked_from]):
		return false
	## (a land whose white mana comes out colorless: Quarum Trench Gnomes)
	if spec.has("pale") and not obj.marks.has("pale"):
		return false
	if spec.has("put_by_self") and (source == null or not int(obj.marks.get("put_by", -1)) in [source.object_id, source.linked_from]):
		return false
	if bool(spec.get("last_drawn", false)):
		var drawer: GameState = on_game_of(obj)
		if drawer == null or drawer.players[obj.owner_id].last_drawn != [drawer.turn_number, obj.object_id]:
			return false
	if bool(spec.get("kicked", false)) and obj.kicked <= 0 and not bool(obj.marks.get("sticker kicked", false)):
		return false
	if spec.has("colors_all"):
		var have := obj.colors_now()
		if not (spec["colors_all"] as Array).all(func(c) -> bool: return have.has(str(c))):
			return false
	## "creature the active player controls", "... has controlled continuously since the beginning of the turn" (what it did or was given to do
	## before its controller's latest turn began doesn't matter: CR 302.6 asks the same)
	if bool(spec.get("active_player", false)):
		var act_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if act_game == null or obj.controller_id != act_game.active_player_id:
			return false
	if bool(spec.get("settled", false)) and obj.summoned_this_turn:
		return false
	## "creatures that attacked this turn"
	## ("creatures that player controls that didn't attack this turn")
	if bool(spec.get("stayed_home", false)):
		var home_game: GameState = obj.game.get_ref() if obj.game != null else null
		if home_game == null or obj.attacked_turn == home_game.turn_number:
			return false
	if bool(spec.get("attacked_this_turn", false)):
		var atk_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if atk_game == null or obj.attacked_turn != atk_game.turn_number:
			return false
	if not _situation_ok(obj, spec):
		return false
	if spec.has("attacks") and not _attacks_ok(obj, source, str(spec["attacks"]), bool(spec.get("walkers", false))):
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
	## "target creature that crewed it this turn", "... that saddled it this turn"
	if spec.has("rode"):
		var how := str(spec["rode"])
		var rode_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if source == null or rode_game == null or int(source.marks.get(how + "_turn", -1)) != rode_game.turn_number or not (source.marks.get(how + "_by", []) as Array).has(obj.object_id):
			return false
	if bool(spec.get("suspected", false)) and not obj.suspected:
		return false
	if bool(spec.get("face_up", false)) and obj.face_down:
		return false
	if bool(spec.get("face_down", false)) and not (obj.face_down or bool(obj.marks.get("lki_down", false))):
		return false

	if spec.has("controller_id") and obj.controller_id != int(spec["controller_id"]):
		return false
	if spec.has("not_controller_id") and obj.controller_id == int(spec["not_controller_id"]):
		return false
	if spec.has("owner_id") and obj.owner_id != int(spec["owner_id"]):
		return false
	if spec.has("not_id") and obj.object_id == int(spec["not_id"]):
		return false
	if spec.has("ids") and not (spec["ids"] as Array).has(obj.object_id):
		return false
	if spec.has("on_player") and TargetingManager.decode_player(obj.attached_to) != int(spec["on_player"]):
		return false
	## What the players named (AbilityExecutor.settled_query): not only its controller's color, or of its owner's type
	if spec.get("off_color") is Dictionary and (obj.colors_now().is_empty() or Array(obj.colors_now()) == [str((spec["off_color"] as Dictionary).get(obj.controller_id, ""))]):
		return false
	if spec.get("seat_type") is Dictionary and not _matches(obj, source, {"subtype": str((spec["seat_type"] as Dictionary).get(obj.owner_id, "-"))}):
		return false
	if bool(spec.get("twin_held", false)) and not _twin_held(obj):
		return false
	if bool(spec.get("strongest", false)) and not _strongest(obj):
		return false
	## "whose controller was dealt combat damage by ~ this turn"
	if spec.has("seat_struck"):
		var in_game: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if in_game == null or source == null or obj.controller_id < 0 or not in_game.players[obj.controller_id].struck_by_turn.has(source.object_id):
			return false
	## (a card that was one of these before it changed zones)
	if spec.has("not_from") and (spec["not_from"] as Array).has(obj.linked_from):
		return false
	## "a noncreature spell with one or more blue mana symbols in its mana cost"
	if spec.has("pip") and AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.pips(obj, str(spec["pip"])) == 0:
		return false
	if spec.has("not_ids") and (spec["not_ids"] as Array).has(obj.object_id):
		return false
	## "Commander creatures you own" (owned by the source's controller, whoever controls them now)
	if bool(spec.get("of_monarch", false)):
		var crown: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if crown == null or crown.monarch_id != obj.controller_id:
			return false
	if str(spec.get("owner", "")) == "OTHER" and source != null and obj.owner_id == source.controller_id:
		return false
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
			and same_name(obj, source):
		return false
	## "that has the same name as a card in your graveyard" / "... as a permanent"
	if spec.has("named_like") and not _named_like(obj, source, spec["named_like"]):
		return false
	if spec.has("not_named_like") and _named_like(obj, source, spec["not_named_like"]):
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
	## "controlled by a player who was dealt combat damage by three or more Pirates this turn"
	if spec.has("raided_by"):
		var raid: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if raid == null or obj.controller_id < 0 or raid.players[obj.controller_id].struck_kinds.values().filter(func(k: Variant) -> bool:
				return (k as Array).has(str(spec["raided_by"]["subtype"])) or (k as Array).has("*")).size() < int(spec["raided_by"]["n"]):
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
	## "~ is every nonbasic land type." (Planar Nexus, in every zone, CR 604.3), "land cards in your library are basic" (Rootpath Purifier)
	if obj.zone != EngineEnums.ZoneId.BATTLEFIELD and def != null and type_line.contains("Land"):
		if def.oracle_text.contains("every nonbasic land type"):
			type_line += " — " + " ".join(PackedStringArray(LAND_SORTS))
		if obj.zone == EngineEnums.ZoneId.LIBRARY and not type_line.begins_with("Basic ") and on_game_of(obj) != null \
				and RulesEngine.RuleWords.standing(on_game_of(obj), "basic_library").any(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == obj.owner_id):
			type_line = "Basic " + type_line
	var type_need := str(spec.get("type", "")).strip_edges()
	if type_need != "" and type_line.to_lower().find(type_need.to_lower()) == -1:
		return false
	## ("each non-Equipment artifact is an Equipment": what is printed on it)
	if spec.has("not_printed") and def != null and def.type_line.contains(str(spec["not_printed"])):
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
	## ("if it's at least one of the chosen colors")
	if spec.has("chosen_hues") and (AbilityExecutor.DipperEffects.MerlinEffects.hues_shared(obj, source) > 0) != bool(spec["chosen_hues"]):
		return false
	## ("artifacts without mana abilities")
	if spec.has("mana_maker"):
		var there: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		var eng_now: RulesEngine = there.engine.get_ref() if there != null and there.engine != null else null
		var has_mana := eng_now != null and eng_now.layers.abilities_for(there, obj).any(func(a: Variant) -> bool: return a is Ability and (a as Ability).kind == &"MANA")
		if has_mana != bool(spec["mana_maker"]):
			return false
	## ("Basic lands of the first chosen type", Illusionary Terrain)
	if bool(spec.get("land_pair_first", false)) and (source == null or not _matches(obj, source, {"subtype": str(source.marks.get("land_first", "none chosen"))})):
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
	## "a card with two or more card types"
	if spec.has("types_min") and (def == null or ["Artifact", "Battle", "Creature", "Enchantment", "Instant", "Kindred", "Land", "Planeswalker", "Sorcery"].filter(func(k: String) -> bool:
			return type_line.contains(k)).size() < int(spec["types_min"])):
		return false
	if spec.has("color_count") and (def == null or obj.colors_now().size() != int(spec["color_count"])):
		return false
	if bool(spec.get("all_colors", false)) and (def == null or obj.colors_now().size() < 5):
		return false
	if bool(spec.get("multicolored", false)) and (def == null or obj.colors_now().size() < 2):
		return false
	if bool(spec.get("monocolored", false)) and (def == null or obj.colors_now().size() != 1):
		return false
	if bool(spec.get("colorless", false)) and (def == null or not obj.colors_now().is_empty()):
		return false
	if bool(spec.get("nontoken", false)) and (obj.is_token or obj.spell_copy):  ## (a copy of a card isn't a card, CR 707.10)
		return false
	## "you own but don't control", "a spell you don't own"
	if spec.has("own") and source != null and (obj.owner_id == source.controller_id) != bool(spec["own"]):
		return false
	## ("a spell they don't own": whoever controls it)
	if bool(spec.get("not_owners", false)) and obj.owner_id == obj.controller_id:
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
	if kw_need == "Cycling" and _any_cycling(def):
		kw_need = ""
	if kw_need != "" and not _keyword_now(def, kw_need, now):
		return false
	## Goaded by an effect, by a rule it has, or by an Aura on it (Psychic Impetus)
	if bool(spec.get("goaded", false)) and obj.goaded_by.is_empty() \
			and not (obj.marks.get("goaded_while", []) as Array).any(func(l: Dictionary) -> bool: return not l.has("under") or int(l["under"]) == obj.controller_id) \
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
		"UNEQUAL":
			if pw == tg:
				return false
		"GROWN":
			if pw <= int(now.get("base_power", pw)):
				return false
	if spec.has("adventure") and (def == null or not _has_adventure(def)):
		return false
	if spec.has("modal") and (def == null or not _is_modal(def)):
		return false
	if spec.has("has_activated") and not has_activated(def, str(spec["has_activated"]) == "TAP", str(spec["has_activated"]) == "NOT_MANA"):
		return false
	if spec.has("no_abilities") and has_no_abilities(obj, def, now) != bool(spec["no_abilities"]):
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
	if spec.has("power_odd") and (posmod(pw, 2) == 1) != bool(spec["power_odd"]):
		return false
	if spec.has("mv_odd") and (def == null or (def.cmc % 2 == 1) != bool(spec["mv_odd"])):
		return false
	if spec.has("mv_max") and (def == null or def.cmc > int(spec["mv_max"])):
		return false
	if spec.has("mv") and (def == null or def.cmc != int(spec["mv"])):
		return false
	## "creatures with two or more creature types"
	## "your Ring-bearer's power": the one that player chose, while they control it (CR 701.54e)
	if spec.has("ring_bearer"):
		var rgs: GameState = obj.game.get_ref() as GameState if obj.game != null else null
		if rgs == null or obj.controller_id < 0 or (rgs.players[obj.controller_id].ring_bearer == obj.object_id) != bool(spec["ring_bearer"]):
			return false
	## "if another permanent with the same name is on the battlefield"
	if spec.has("twin") and not _has_twin(obj):
		return false
	## "each creature you control that you've put one or more +1/+1 counters on this turn"
	## "a land with the same name as the exiled card", "~ didn't come under your control this turn"
	if bool(spec.get("named_as_exiled", false)) and not AbilityExecutor.EdgeEffects.named_as_exiled(obj, source):
		return false
	if bool(spec.get("entered_yours", false)) and (source == null or not _entered_under(obj, source.controller_id)):
		return false
	if spec.has("new_here") and obj.summoned_this_turn != bool(spec["new_here"]):
		return false
	if spec.has("laid_turn") and not _laid_turn(obj, source, str(spec["laid_turn"])):
		return false
	## ("each spell you cast" that mana from an artifact was spent to cast)
	if spec.has("spent_from") and ManaPool.came_from(obj.marks.get("spent_from"), spec["spent_from"], source.object_id if source != null else 0) < int((spec["spent_from"] as Dictionary).get("min", 1)):
		return false
	if spec.has("kinds_min") and _kinds_of(obj, type_line) < int(spec["kinds_min"]):
		return false
	## Void Winnower: "creatures with even mana values".
	if spec.has("mv_parity"):
		var parity := str(spec["mv_parity"])
		## ("with mana value of the chosen quality": as ~ entered)
		if parity.begins_with("$"):
			var said := str(source.marks.get("chosen_word", "")) if source != null else ""
			if said == "":
				return false
			parity = said if parity == "$chosen" else ("odd" if said == "even" else "even")
		if def == null or (RulesEngine.mana_value(obj) % 2 == 0) != (parity == "even"):
			return false
	## "with mana value, power, or toughness equal to the chosen number"
	if spec.has("chosen_number"):
		if source == null or def == null or not source.marks.has("chosen_number"):
			return false
		var num := int(source.marks["chosen_number"])
		var sized := def.is_creature() or now.has("power")
		if not ((spec["chosen_number"] as Array).has("mv") and RulesEngine.mana_value(obj) == num) \
				and not (sized and (((spec["chosen_number"] as Array).has("power") and pw == num) or ((spec["chosen_number"] as Array).has("toughness") and tg == num))):
			return false
	if bool(spec.get("legendary", false)) and not type_line.contains("Legendary"):
		return false
	## "that shares a creature type with it" (Coat of Arms: with the creature counting; Alpha Status: with the one ~ is on)
	## "target creature of the creature type of your choice": it has at least one
	if bool(spec.get("typed", false)) and not Array(_subtype_words(type_line)).any(func(w: String) -> bool: return SubtypeDb.is_creature_type(w)) and not _has_subtype(def, type_line, "Elf", now):
		return false
	if spec.has("kin"):
		var kindred := false
		for kw2 in spec["kin"]:
			kindred = kindred or (has_creature_types(type_line) and (type_line.contains("—") or prints_changeling(def)) if str(kw2) == "*" else _has_subtype(def, type_line, str(kw2), now))
		if not kindred:
			return false
	if spec.has("shares_type") and not _shares_type(obj, source, str(spec["shares_type"]) == "HOST", def, type_line, now):
		return false
	if bool(spec.get("nonlegendary", false)) and type_line.contains("Legendary"):
		return false
	if bool(spec.get("snow", false)) and not type_line.contains("Snow"):
		return false
	if bool(spec.get("permanent", false)) and (type_line.contains("Instant") or type_line.contains("Sorcery")):
		return false
	## "each creature you control named ~" (Gruff Triplets): the same name as the source.
	if bool(spec.get("same_name_as_source", false)) and (def == null or source == null or not (source.definition is CardDefinition) or not same_name(source, obj)) \
			and (source == null or not source.definition is CardDefinition or not AbilityExecutor.RimEffects.counts_as(obj, source, (source.definition as CardDefinition).name)):
		return false
	## "with the chosen name" (Pithing Needle, Meddling Mage): the name the source named as it entered.
	if spec.has("name") and str(spec["name"]) == "$chosen":
		if def == null or source == null or source.chosen_name == "" or (called(obj) != source.chosen_name and not also_named(obj, source.chosen_name)):
			return false
	elif spec.has("name") and (def == null or not goes_by(obj, str(spec["name"]))) \
			and not AbilityExecutor.RimEffects.counts_as(obj, source, str(spec["name"])):
		return false
	## "attacking a player": not a planeswalker or a battle
	if bool(spec.get("at_player", false)):
		var fight_game: GameState = obj.game.get_ref() if obj.game != null else null
		if fight_game == null or not (fight_game.combat is CombatState) or (fight_game.combat as CombatState).attacked.has(obj.object_id):
			return false
	if spec.has("names") and (def == null or not (spec["names"] as Array).any(func(n1: Variant) -> bool: return called(obj).to_lower() == str(n1) or also_named(obj, str(n1)))):
		return false
	## "target permanent not named ~"
	if spec.has("not_name") and def != null and goes_by(obj, str(spec["not_name"])):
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


## Typecycling abilities are cycling abilities (CR 702.29f): "a card with cycling" is one with plainscycling too.
static func _any_cycling(def: CardDefinition) -> bool:
	return def != null and Array(def.keywords).any(func(k: Variant) -> bool: return str(k).to_lower().ends_with("cycling"))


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
const LAND_SORTS := ["Cave", "Desert", "Gate", "Lair", "Locus", "Mine", "Planet", "Power-Plant", "Sphere", "Tower", "Town", "Urza's"]


static func on_game_of(obj: GameObject) -> GameState:
	return obj.game.get_ref() as GameState if obj != null and obj.game != null else null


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
