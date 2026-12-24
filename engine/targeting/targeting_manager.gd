class_name TargetingManager
extends RefCounted

const TargetGroups := preload("res://engine/targeting/target_groups.gd")
const StackEffects := preload("res://engine/abilities/stack_effects.gd")
const PLAYER_ID_BASE := 1000000
## A spell on the stack chosen by a "spell or creature" target is STACK_ID_BASE + its stack id.
const STACK_ID_BASE := 2000000
## An "up to N" slot left empty (CR 115.6): it keeps its place in the list of targets, so the slots after it stay in line.
const NO_TARGET := -1


static func encode_player(player_id: int) -> int:
	return PLAYER_ID_BASE + player_id


## Picks a target for a trigger or ability when no player chooses: harmful effects go at `me`'s
## opponents (their player first, then their biggest creature), helpful ones at `me`. -1 if none.
func auto_pick(engine: RulesEngine, slot: Dictionary, source_id: int, me: int, hostile: bool, exclude: Array = []) -> int:
	var best := -1
	var best_score := -1000000
	for tid in legal_ids(engine, slot, source_id):
		if exclude.has(int(tid)) or not fits_with(engine, slot, exclude, int(tid)):
			continue
		var sc := auto_score(engine, int(tid), me, hostile)
		if sc > best_score:
			best_score = sc
			best = int(tid)
	## An optional target is only taken when it helps: "destroy up to one target creature" isn't pointed at your own.
	if bool(slot.get("optional", false)) and best_score < 0:
		return NO_TARGET
	return best


## A slot tied to the targets chosen before it: "up to two target cards from a single graveyard" all come from the same one.
## `relation`: "two target creatures controlled by different players" (OTHER_CONTROLLER), "that share a card type" (SHARED_TYPE), "with equal
## or lesser mana value" (MV_MAX) or "with power less than or equal to that creature's power" (POWER_MAX), against the targets before it.
static func fits_with(engine: RulesEngine, slot: Dictionary, taken: Array, tid: int) -> bool:
	var card: GameObject = engine.state.objects.get(tid)
	var rel := str(slot.get("relation", ""))
	if (rel != "" or slot.has("total")) and card != null:
		var others: Array = []
		if rel == "YARD_OF_TARGET":
			for t8 in taken:
				if decode_player(int(t8)) >= 0:
					return card.owner_id == decode_player(int(t8))
			return false
		if rel == "OF_TARGET":
			if taken.is_empty():
				return false
			var held := int(taken[taken.size() - 1])
			var pw: GameObject = engine.state.objects.get(held) if held > 0 and decode_player(held) < 0 else null
			return card.controller_id == (decode_player(held) if decode_player(held) >= 0 else (pw.controller_id if pw != null else -1))
		for t9 in taken:
			var o9: GameObject = engine.state.objects.get(int(t9)) if int(t9) > 0 else null
			if o9 != null:
				others.append(o9)
		if not TargetGroups.fits(engine, slot, others, card):
			return false
	if rel != "" and card != null:
		for t0 in taken:
			var first: GameObject = engine.state.objects.get(int(t0)) if int(t0) > 0 else null
			if first == null or first.zone != EngineEnums.ZoneId.BATTLEFIELD:
				continue
			match rel:
				"OTHER_CONTROLLER":
					if first.controller_id == card.controller_id:
						return false
				"SHARED_TYPE":
					var both := false
					for ty in ["artifact", "creature", "enchantment", "land", "planeswalker", "battle"]:
						if Query._matches(first, null, {"type": ty}) and Query._matches(card, null, {"type": ty}):
							both = true
					if not both:
						return false
				"MV_MAX":
					if _mana_value(card) > _mana_value(first):
						return false
				"POWER_MAX":
					if engine.power_of(card) > engine.power_of(first):
						return false
	if not bool(slot.get("same_graveyard", false)):
		return true
	for t in taken:
		var other: GameObject = engine.state.objects.get(int(t))
		if card != null and other != null and other.zone == EngineEnums.ZoneId.GRAVEYARD and other.owner_id != card.owner_id:
			return false
	return true


static func _mana_value(o: GameObject) -> int:
	return (o.definition as CardDefinition).cmc if o.definition is CardDefinition and not o.face_down else 0


static func auto_score(engine: RulesEngine, tid: int, me: int, hostile: bool) -> int:
	if tid >= STACK_ID_BASE and engine.state.stack is MagicStack:
		for e1 in (engine.state.stack as MagicStack).entries:
			if (e1 as StackEntry).stack_id == tid - STACK_ID_BASE:
				return 60 if ((e1 as StackEntry).controller_id != me) == hostile else -60
		return -1000
	var pid := decode_player(tid)
	if pid >= 0:
		return 50 if (pid != me) == hostile else -50
	if engine.state.stack is MagicStack:
		for e in (engine.state.stack as MagicStack).entries:
			var entry := e as StackEntry
			if entry != null and entry.stack_id == tid:
				return 60 if (entry.controller_id != me) == hostile else -60
	var obj: GameObject = engine.state.objects.get(tid)
	if obj == null:
		return -1000
	if obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		## A card in a graveyard: the most expensive one is the best to get back.
		return 10 + (obj.definition as CardDefinition).cmc if obj.definition is CardDefinition else 10
	var power := engine.power_of(obj)
	return (30 + power * 2) if (obj.controller_id != me) == hostile else (-30 + power)


## Whether a target slot is aimed at an opponent's things. A slot that names "you control" or
## "you don't control" decides for itself; otherwise `fallback` (what the effects suggest) applies.
static func slot_hostile(slot: Dictionary, fallback: bool) -> bool:
	var q: Variant = slot.get("query", {})
	if q is Dictionary:
		var ctrl := str((q as Dictionary).get("controller", ""))
		if ctrl == "OPPONENT":
			return true
		if ctrl == "SOURCE_CONTROLLER":
			return false
	return fallback


## False when any effect is clearly helpful to its target (gain life, a pump that doesn't shrink). Only the effects that act
## on a target count when some do: in "target player loses 1 life and you gain 1 life" (Blood Artist) the gain is yours and
## the target is the one who loses.
static func effects_hostile(effects: Array) -> bool:
	var aimed: Array = []
	for fx0 in effects:
		var f0 := fx0 as AbilityEffect
		if f0 != null and f0.params.has("target"):
			aimed.append(f0)
	for fx in (aimed if not aimed.is_empty() else effects):
		var f := fx as AbilityEffect
		if f == null:
			continue
		if f.kind == &"GAIN_LIFE" or f.kind == &"UNTAP" or f.kind == &"PUT_COUNTER" or f.kind == &"ATTACH" or f.kind == &"RETURN_FROM_GRAVEYARD":
			return false
		if f.kind == &"PUMP" and _plain_int(f.params.get("power", 0)) >= 0 and _plain_int(f.params.get("toughness", 0)) >= 0:
			return false
		if f.kind == &"AURA_ATTACH" and bool(f.params.get("helpful", false)):
			return false
		if f.kind == &"FLICKER":
			return false
	return true


static func decode_player(target_id: int) -> int:
	if target_id < PLAYER_ID_BASE or target_id >= STACK_ID_BASE:
		return -1
	return target_id - PLAYER_ID_BASE


func legal_ids(engine: RulesEngine, query: Dictionary, source_id: int = -1) -> Array:
	var kind := str(query.get("kind", ""))
	var out: Array = []
	if query.has("chosen"):
		return out
	var src := source_id
	if src <= 0 and engine != null:
		src = engine._cast_source
	## Counted limits ("mana value X or less") are worked out once for the whole search, not again for every object.
	var lq: Variant = query.get("query")
	if lq is Dictionary and (lq as Dictionary).has("limits") and engine != null:
		var lsrc: GameObject = engine.state.objects.get(src) if src > 0 else null
		if lsrc != null:
			query = query.duplicate()
			query["query"] = Query._with_limits(lsrc, lsrc, lq)
	if kind == "PLAYER" or kind == "ANY_TARGET":
		## "target opponent": the source's controller is not a legal choice.
		var opponents_only := false
		var pq: Variant = query.get("query", {})
		if pq is Dictionary:
			opponents_only = bool((pq as Dictionary).get("opponent", false))
		var src_ctrl := -1
		var src_obj0: GameObject = engine.state.objects.get(src) if src > 0 else null
		if src_obj0 != null:
			src_ctrl = src_obj0.controller_id
		for i in engine.state.players.size():
			if opponents_only and i == src_ctrl:
				continue
			## "You ... have hexproof" (a player's own static): opponents' spells and abilities can't pick them.
			if i != src_ctrl and _player_hexproof(engine, i):
				continue
			out.append(encode_player(i))
		if kind == "PLAYER":
			return out
	## "Target spell or creature" (Fatehold Charm): stack entries are encoded above STACK_ID_BASE.
	if kind == "SPELL_OR_PERMANENT":
		if engine.state.stack is MagicStack:
			for e0 in (engine.state.stack as MagicStack).entries:
				var se := e0 as StackEntry
				if se != null and se.kind == StackEntry.Kind.SPELL and se.object_id != 0 \
						and StackEffects.fits(engine, se, engine.state.objects.get(src) if src > 0 else null, query.get("spells", {})):
					out.append(STACK_ID_BASE + se.stack_id)
		var bf0: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
		var src_o: GameObject = engine.state.objects.get(src) if src > 0 else null
		var q0: Variant = query.get("query", {})
		if bf0 != null:
			for oid0 in bf0.object_ids:
				var o0: GameObject = engine.state.objects.get(oid0)
				if o0 != null and (engine.is_creature_now(o0) or not (q0 is Dictionary) or str((q0 as Dictionary).get("type", "")) != "creature") and (not (q0 is Dictionary) or Query._matches(o0, src_o, q0)) and not _cant_be_targeted(engine, o0, src):
					out.append(o0.object_id)
		return out
	## "Counter target activated or triggered ability" (Stifle, CR 701.6b): an ability on the stack. query: activated / triggered
	## (which kinds), opponents (only abilities an opponent controls). Mana abilities never use the stack (CR 605.3a).
	if kind == "ABILITY_ON_STACK":
		var aq: Variant = query.get("query", {})
		var want_act := true
		var want_trig := true
		var opp_only := false
		if aq is Dictionary:
			want_act = bool((aq as Dictionary).get("activated", true))
			want_trig = bool((aq as Dictionary).get("triggered", true))
			opp_only = bool((aq as Dictionary).get("opponents", false))
		var src_ab: GameObject = engine.state.objects.get(src) if src > 0 else null
		if engine.state.stack is MagicStack:
			for ea in (engine.state.stack as MagicStack).entries:
				var ae := ea as StackEntry
				if ae == null or ae.source_id == 0:
					continue
				## ("target spell or ability", "target activated ability, triggered ability, or legendary spell": `spells` says which)
				var also: bool = ae.kind == StackEntry.Kind.SPELL and aq is Dictionary and (aq as Dictionary).has("spells")
				if also or (ae.kind == StackEntry.Kind.ACTIVATED and want_act) or (ae.kind == StackEntry.Kind.TRIGGERED and want_trig):
					if opp_only and src_ab != null and ae.controller_id == src_ab.controller_id:
						continue
					if aq is Dictionary and not StackEffects.fits(engine, ae, src_ab, aq):
						continue
					if also and not StackEffects.fits(engine, ae, src_ab, aq["spells"]):
						continue
					out.append(ae.stack_id)
		return out
	if kind == "SPELL_ON_STACK":
		var spec: Dictionary = {}
		var qv: Variant = query.get("query", {})
		if qv is Dictionary:
			spec = (qv as Dictionary).duplicate()
		var src_sp: GameObject = engine.state.objects.get(src) if src > 0 else null
		if engine.state.stack is MagicStack:
			for e in (engine.state.stack as MagicStack).entries:
				var entry := e as StackEntry
				if entry == null or entry.kind != StackEntry.Kind.SPELL:
					continue
				if spec.is_empty() or StackEffects.fits(engine, entry, src_sp, spec):
					out.append(entry.stack_id)
	elif kind == "PERMANENT":
		var src_obj: GameObject = engine.state.objects.get(src) if src > 0 else null
		var q: Dictionary = query.get("query", {})
		if not (q is Dictionary):
			q = {}
		var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
		if bf == null:
			return out
		for oid in bf.object_ids:
			var obj: GameObject = engine.state.objects.get(oid)
			if obj != null and Query._matches(obj, src_obj, q) and combat_ok(engine, obj, q) and not _cant_be_targeted(engine, obj, src):
				out.append(obj.object_id)
	elif kind == "CARD_IN_ZONE":
		## A card in a graveyard (or other non-shared zone), e.g. "target creature card from your graveyard".
		var cq: Dictionary = query.get("query", {})
		if not (cq is Dictionary):
			cq = {}
		var zid := Query._zone_id(str(cq.get("zone", "GRAVEYARD")))
		var src_card: GameObject = engine.state.objects.get(src) if src > 0 else null
		for pid in engine.state.players.size():
			var zone: Zone = engine.state.zones.get_zone(zid, pid)
			if zone == null:
				continue
			for coid in zone.object_ids:
				var card: GameObject = engine.state.objects.get(coid)
				if card != null and Query._matches(card, src_card, cq):
					out.append(card.object_id)
	elif kind == "ANY_TARGET":
		var bf2: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
		if bf2 != null:
			for oid2 in bf2.object_ids:
				var creature: GameObject = engine.state.objects.get(oid2)
				if creature == null or not (creature.definition is CardDefinition):
					continue
				## "target opponent or planeswalker": players and planeswalkers, not creatures.
				var any_q: Variant = query.get("query", {})
				## ("target permanent or player": any permanent)
				if not engine.is_creature_now(creature) and not engine.is_planeswalker_now(creature) \
						and not (any_q is Dictionary and bool((any_q as Dictionary).get("permanents", false))):
					continue
				if any_q is Dictionary and bool((any_q as Dictionary).get("pw_only", false)) and not engine.is_planeswalker_now(creature):
					continue
				## "any other target": anything but the source
				if any_q is Dictionary and bool((any_q as Dictionary).get("other", false)) and creature.object_id == src:
					continue
				if _cant_be_targeted(engine, creature, src):
					continue
				out.append(creature.object_id)
	return out


## "target attacking creature", "target blocking creature", "target attacking or blocking creature": the combat in progress.
static func combat_ok(engine: RulesEngine, obj: GameObject, q: Dictionary) -> bool:
	var want_atk := bool(q.get("attacking", false))
	var want_blk := bool(q.get("blocking", false))
	var want_any := bool(q.get("in_combat", false))
	## "creatures that attacked this turn" (Relentless Assault): declared as an attacker in any combat this turn.
	if bool(q.get("attacked_this_turn", false)) and obj.attacked_turn != engine.state.turn_number:
		return false
	if not (want_atk or want_blk or want_any):
		return true
	var cs: CombatState = engine.state.combat as CombatState if engine.state.combat is CombatState else null
	if cs == null:
		return false
	var attacking := cs.attacker_ids.has(obj.object_id)
	var blocking := false
	for raw in cs.blockers.values():
		if raw is Array and (raw as Array).has(obj.object_id):
			blocking = true
	if want_any:
		return attacking or blocking
	if want_atk and not attacking:
		return false
	if want_blk and not blocking:
		return false
	return true


func is_legal(engine: RulesEngine, query: Dictionary, target_id: int, source_id: int = -1) -> bool:
	return legal_ids(engine, query, source_id).has(target_id)


## Hexproof stops opponents. Shroud stops everyone. Ward is a triggered ability, not an illegal target.
## Protection here covers "protection from {color}" against the source's colors (CR 702.16).
func _cant_be_targeted(engine: RulesEngine, obj: GameObject, source_id: int) -> bool:
	if obj == null or engine == null or engine.layers == null:
		return false
	var kws: Variant = engine.layers.snapshot(engine.state, obj).get("keywords", PackedStringArray())
	if not (kws is PackedStringArray):
		return false
	var src: GameObject = engine.state.objects.get(source_id) if source_id > 0 else null
	for kw in kws:
		var low := str(kw).to_lower()
		if low == "shroud":
			return true
		if low == "hexproof":
			if src != null and src.controller_id != obj.controller_id:
				return true
		elif low.begins_with("hexproof from ") and src != null and src.controller_id != obj.controller_id and engine.has_quality(src, KeywordDb.qualities(low)):
			return true
	## Protection from a color (CR 702.16b), from the card's own keyword line or a granted keyword.
	if src != null and engine.protected_from(obj, src):
		return true
	## "~ can't be the target of white spells or abilities from white sources." (CR 115.5)
	if engine.CombatRules.untargetable(engine, obj, src):
		return true
	return false





func _player_hexproof(engine: RulesEngine, pid: int) -> bool:
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return false
	for oid in bf.sources():
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or o.controller_id != pid or not (o.definition is CardDefinition):
			continue
		for a in (o.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and ab.speaks(o, "player_hexproof"):
				return true
	return false


## A PUMP's power / toughness is a number, or a computed amount (a dictionary, e.g. "+X/+X where X is ..."): a computed amount counts as 0.
static func _plain_int(v: Variant) -> int:
	return int(v) if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT else 0
