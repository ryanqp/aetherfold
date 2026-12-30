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


## Whether `tid` can't be chosen for this slot because it was chosen already: once for each time the text says "target" (CR 601.2c). Slots
## that belong to a "target" of their own are marked `again` (OracleIr._free_targets).
static func taken(slot: Dictionary, chosen: Array, tid: int) -> bool:
	if not chosen.has(tid) or bool(slot.get("again", false)):
		return false
	## (the slots of a second half or a spliced card start at `apart`: what the other part targets doesn't matter, CR 115.3)
	return chosen.find(tid, int(slot.get("apart", 0))) >= 0


## Picks a target for a trigger or ability when no player chooses: harmful effects go at `me`'s
## opponents (their player first, then their biggest creature), helpful ones at `me`. -1 if none.
func auto_pick(engine: RulesEngine, slot: Dictionary, source_id: int, me: int, hostile: bool, exclude: Array = []) -> int:
	var best := -1
	var best_score := -1000000
	for tid in legal_ids(engine, slot, source_id):
		if taken(slot, exclude, int(tid)) or not fits_with(engine, slot, exclude, int(tid)):
			continue
		## (the same one twice only when there's nothing else)
		var sc := auto_score(engine, int(tid), me, hostile) - (100000 if exclude.has(int(tid)) and decode_player(int(tid)) < 0 else 0)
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
				## ("target artifact a player controls and target artifact card in that player's graveyard")
				var theirs: GameObject = engine.state.objects.get(int(t8))
				if theirs != null and theirs.zone == EngineEnums.ZoneId.BATTLEFIELD:
					return card.owner_id == theirs.controller_id
			return false
		## ("up to one target creature on the battlefield or creature card in a graveyard": this one or the one before, never both)
		if rel == "NONE_YET":
			return not taken.any(func(t7: Variant) -> bool: return int(t7) != NO_TARGET)
		## ("up to five target permanents that player controls": the player in an earlier slot)
		if rel == "OF_SEAT":
			var at := int(slot.get("seat_slot", 0))
			return at < taken.size() and card.controller_id == decode_player(int(taken[at]))
		## ("target attacking creatures their opponents control")
		if rel == "NOT_OF_SEAT":
			var but := int(slot.get("seat_slot", 0))
			return but < taken.size() and card.controller_id != decode_player(int(taken[but]))
		## ("target creature that target Wall blocked this turn")
		if rel == "BLOCKED_BY_TARGET":
			return not taken.is_empty() and engine.state.blocks_this_turn.any(func(b: Dictionary) -> bool: return b["attacker"] == card and b["blocker"] != null and (b["blocker"] as GameObject).object_id == int(taken[taken.size() - 1]))
		if rel == "WORN_BY_TARGET":
			return not taken.is_empty() and card.attached_to != 0 and card.attached_to == int(taken[taken.size() - 1])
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
						if (not slot.has("of_types") or (slot["of_types"] as Array).has(ty)) and Query._matches(first, null, {"type": ty}) and Query._matches(card, null, {"type": ty}):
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
	## (when it has to hit your own, or help theirs: the one that matters least)
	return (30 + power * 2) if (obj.controller_id != me) == hostile else (-30 - power - RulesEngine.mana_value(obj))


## Whether a target slot is aimed at an opponent's things. A slot that names "you control" or
## "you don't control" decides for itself; otherwise `fallback` (what the effects suggest) applies.
static func slot_hostile(slot: Dictionary, fallback: bool) -> bool:
	## (a target of the other half of a fused spell, or of a card spliced onto it)
	if slot.has("harms"):
		return bool(slot["harms"])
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
## What does good to what it's aimed at, and counters nobody wants on their own.
const KIND := [&"GAIN_LIFE", &"UNTAP", &"ATTACH", &"RETURN_FROM_GRAVEYARD", &"FLICKER", &"REGENERATE", &"BACKUP", &"DOUBLE_COUNTERS", &"DOUBLE_PT", &"EARTHBEND",
	&"CONNIVE", &"EXPLORE", &"PROTECT_COLOR_CHOICE", &"COPY_TARGET_SPELL", &"PREPARE", &"SADDLED_NOW", &"RE_ATTACK", &"LEND_KW", &"ZONE_PLAY", &"PERMIT_GRAVEYARD_CAST", &"BECOME_CREATURE"]
const UNWANTED := ["-1/-1", "-1/-0", "-0/-1", "-0/-2", "-2/-1", "-2/-2", "stun", "flood", "bounty", "corruption", "slime", "fuse", "odor", "magnet", "egg", "decayed", "mire", "infection",
	"bribery", "petrification", "prey", "blight", "blaze", "rope", "mine", "trap", "cell", "takeover", "paralyzation", "doom"]


## What a target player is glad to do, or to have done.
const SEAT_KIND := [&"DRAW", &"GAIN_LIFE", &"EXTRA_TURN", &"GRAVEYARD_INTO_LIBRARY", &"YARD_SHUFFLED", &"YARD_TOP_UP", &"ADD_MANA", &"COLOR_MANA", &"DOUBLE_LIFE", &"CREATE_TOKEN"]


static func effects_hostile(effects: Array) -> bool:
	var aimed: Array = []
	for fx0 in effects:
		var f0 := fx0 as AbilityEffect
		if f0 != null and f0.params.has("target"):
			aimed.append(f0)
	## "Target player draws three cards", "Target player mills four cards and you gain 2 life": what that player does comes first
	if aimed.is_empty():
		for fx1 in effects:
			var f1 := fx1 as AbilityEffect
			var whom := str(f1.params.get("who", f1.params.get("whose", f1.params.get("for", "")))) if f1 != null else ""
			if not whom.begins_with("TARGET_") or whom == "TARGET_CONTROLLER":
				continue
			if f1.kind == &"AS_PLAYERS":
				return not Array(f1.params.get("do", [])).all(func(d: Variant) -> bool: return StringName(str((d as Dictionary).get("kind", ""))) in SEAT_KIND)
			return not f1.kind in SEAT_KIND
	for fx in (aimed if not aimed.is_empty() else effects):
		var f := fx as AbilityEffect
		if f == null:
			continue
		## ("Gain control of target creature. Untap it.": it's taken from somebody, whatever is done to it after that)
		if bool(f.params.get("lose_all", false)) or f.kind == &"GAIN_CONTROL":
			return true
		if f.kind == &"PUT_COUNTER" or f.kind == &"MOVE_COUNTERS" or (f.kind == &"SPLIT_AMONG" and f.params.has("name")):
			return str(f.params.get("name", "")) in UNWANTED
		if f.kind in KIND:
			return false
		if f.kind == &"PUMP" and _plain_int(f.params.get("power", 0)) >= 0 and _plain_int(f.params.get("toughness", 0)) >= 0:
			return false
		if f.kind == &"AURA_ATTACH" and bool(f.params.get("helpful", false)):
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
	## (what the ability came from is gone, sacrificed as part of it: "target opponent", "target creature you don't control" are still seen from
	## the ability's controller, CR 113.7a, 608.2h)
	if source_id > 0 and engine != null and engine.amount_entry != null and engine.amount_entry.source_id == source_id and not engine.state.objects.has(source_id):
		var ghost := GameObject.new()
		ghost.object_id = source_id
		ghost.game = weakref(engine.state)
		if engine.state.left_defs.get(source_id) is CardDefinition:
			ghost.definition = engine.state.left_defs[source_id]
		ghost.controller_id = engine.amount_entry.controller_id
		ghost.owner_id = ghost.controller_id
		engine.state.objects[source_id] = ghost
		out = legal_ids(engine, query, source_id)
		engine.state.objects.erase(source_id)
		return out
	## ("target creatures from the battlefield and/or creature cards from graveyards": whatever either of them allows)
	if query.has("either"):
		for way in query["either"]:
			var one: Dictionary = (way as Dictionary).duplicate(true)
			one["id"] = int(query.get("id", 0))
			for tid in legal_ids(engine, one, source_id):
				if not out.has(tid):
					out.append(tid)
		return out
	## "You can't choose an untapped permanent as ~'s target as you cast it."
	if query.has("as_cast"):
		var rest := query.duplicate()
		rest.erase("as_cast")
		return legal_ids(engine, rest, source_id).filter(func(tid: int) -> bool:
			return engine.state.objects.has(tid) and Query._matches(engine.state.objects[tid], engine.state.objects.get(source_id), query["as_cast"]))
	var src := source_id
	if src <= 0 and engine != null:
		src = engine._cast_source
	## Counted limits ("mana value X or less") are worked out once for the whole search, not again for every object.
	var lq: Variant = query.get("query")
	if lq is Dictionary and (lq as Dictionary).has("limits") and engine != null:
		var lsrc: GameObject = engine.state.objects.get(src) if src > 0 else null
		if lsrc != null:
			query = query.duplicate()
			query["query"] = Query._with_limits(lsrc, lsrc, lq, true)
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
			## "target player who lost life this turn", "target player dealt damage by ~ this turn"
			if pq is Dictionary and bool((pq as Dictionary).get("lost_life_turn", false)) and engine.state.players[i].life_lost_this_turn <= 0:
				continue
			if pq is Dictionary and bool((pq as Dictionary).get("hurt_by_source", false)) and not engine.state.players[i].hurt_by_turn.has(src):
				continue
			if pq is Dictionary and bool((pq as Dictionary).get("hit_by_self", false)) and not engine.state.players[i].struck_by_turn.has(src) \
					and not (src_obj0 != null and engine.state.players[i].struck_by_turn.has(src_obj0.linked_from)):
				continue
			## "target player who attacked this turn", "target player other than ~'s owner", "any target that was dealt damage this turn"
			if pq is Dictionary and bool((pq as Dictionary).get("attacked_turn", false)) and not engine.state.players[i].attacked_this_turn:
				continue
			## "another target player" (than the one the trigger is about), "previously dealt damage by it"
			if kind == "PLAYER" and pq is Dictionary and bool((pq as Dictionary).get("not_event", false)) and engine.amount_entry != null and int(engine.amount_entry.ctx.get("player_id", -1)) == i:
				continue
			## "target opponent whose turn it is"
			if pq is Dictionary and bool((pq as Dictionary).get("active", false)) and i != engine.state.active_player_id:
				continue
			if pq is Dictionary and bool((pq as Dictionary).get("hit_before", false)) and not engine.state.players[i].ever_struck_by.has(src):
				continue
			if pq is Dictionary and bool((pq as Dictionary).get("not_source_owner", false)) and src_obj0 != null and src_obj0.owner_id == i:
				continue
			if pq is Dictionary and bool((pq as Dictionary).get("hurt_only", false)) and engine.state.players[i].damage_this_turn <= 0:
				continue
			## "that player chooses target player who has more life than they do and is their opponent" (whose upkeep it is; true as it resolves too)
			if pq is Dictionary and (pq as Dictionary).has("rival"):
				var turn_of := engine.state.active_player_id
				var over := AbilityExecutor.EdgeEffects.ahead(engine, i, turn_of, str(pq["rival"]["of"]))
				var need := int(pq["rival"]["by"])
				if i == turn_of or (need > 0 and over < need) or (need < 0 and over > need):
					continue
			## "target opponent who has more life than you do as you activate this ability" (it isn't looked at again as it resolves)
			if pq is Dictionary and (pq as Dictionary).has("ahead") and engine.state.resolving == 0 and src_ctrl >= 0:
				var by := int(pq["ahead"]["by"])
				var gap := AbilityExecutor.EdgeEffects.ahead(engine, i, src_ctrl, str(pq["ahead"]["of"]))
				if (by > 0 and gap < by) or (by < 0 and gap > by):
					continue
			## "You ... have hexproof" (a player's own static): opponents' spells and abilities can't pick them.
			if engine.hushed() and not (query is Dictionary and bool((query as Dictionary).get("chosen", false))):
				continue
			if (i != src_ctrl and _player_hexproof(engine, i) and not _through_to(engine, i, src_ctrl)) or RulesEngine.PlayerWards.untargetable(engine, i, src_obj0, src_ctrl):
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
			if obj != null and not _is_event(engine, obj, q) and Query._matches(obj, src_obj, q) and combat_ok(engine, obj, q) and not _cant_be_targeted(engine, obj, src) and not _kind_aim_off(engine, obj, q):
				out.append(obj.object_id)
		## "target permanent or suspended card" (CR 702.62b)
		if q.has("suspended_too"):
			for waiting in AbilityExecutor.SpareEffects.all_suspended(engine):
				if str(q["suspended_too"]) == "ANY" or src_obj == null or (waiting as GameObject).owner_id == src_obj.controller_id:
					out.append((waiting as GameObject).object_id)
	elif kind == "CARD_IN_ZONE":
		## A card in a graveyard (or other non-shared zone), e.g. "target creature card from your graveyard".
		var cq: Dictionary = query.get("query", {})
		if not (cq is Dictionary):
			cq = {}
		var zid := Query._zone_id(str(cq.get("zone", "GRAVEYARD")))
		var src_card: GameObject = engine.state.objects.get(src) if src > 0 else null
		## "Cards in graveyards can't be the targets of spells or abilities."
		if zid == EngineEnums.ZoneId.GRAVEYARD and not RulesEngine.RuleWords.standing(engine.state, "no_grave_targets").is_empty():
			return out
		for pid in engine.state.players.size():
			var zone: Zone = engine.state.zones.get_zone(zid, pid)
			if zone == null:
				continue
			for coid in zone.object_ids:
				var card: GameObject = engine.state.objects.get(coid)
				if card != null and zid == EngineEnums.ZoneId.GRAVEYARD and _foes_barred(engine, card, src_card):
					continue
				## ("Whenever a creature you control ... dies, ... return another target permanent card": not the one that died)
				if card != null and bool(cq.get("other", false)) and engine.amount_entry != null and card.linked_from != 0 \
						and card.linked_from == int(engine.amount_entry.ctx.get("object_id", 0)):
					continue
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
				## (CR 115.4: a creature, player, planeswalker or battle)
				if not engine.is_creature_now(creature) and not engine.is_planeswalker_now(creature) and not RulesEngine.AttackTargets.is_battle_now(engine, creature) \
						and not (any_q is Dictionary and bool((any_q as Dictionary).get("permanents", false))):
					continue
				## ("target artifact, creature, planeswalker, or opponent")
				if any_q is Dictionary and (any_q as Dictionary).has("perm_is") and not Query._matches(creature, creature, (any_q as Dictionary)["perm_is"]):
					continue
				if any_q is Dictionary and _is_event(engine, creature, any_q):
					continue
				if any_q is Dictionary and bool((any_q as Dictionary).get("pw_only", false)) and not engine.is_planeswalker_now(creature):
					continue
				## ("target player, planeswalker, or Sliver creature")
				if any_q is Dictionary and (any_q as Dictionary).has("creature_is") and not engine.is_planeswalker_now(creature) \
						and not (engine.is_creature_now(creature) and Query._matches(creature, creature, (any_q as Dictionary)["creature_is"])):
					continue
				if any_q is Dictionary and bool((any_q as Dictionary).get("battle_only", false)) and not RulesEngine.AttackTargets.is_battle_now(engine, creature):
					continue
				## ("target creature or player")
				if any_q is Dictionary and bool((any_q as Dictionary).get("living", false)) and not engine.is_creature_now(creature):
					continue
				## "target creature token, player, or planeswalker", "any target that was dealt damage this turn"
				if any_q is Dictionary and bool((any_q as Dictionary).get("tokens_only", false)) and not engine.is_planeswalker_now(creature) and not (engine.is_creature_now(creature) and creature.is_token):
					continue
				if any_q is Dictionary and bool((any_q as Dictionary).get("hurt_only", false)) and not Query._matches(creature, creature, {"hurt_turn": true}):
					continue
				## "creature an opponent controls, or planeswalker an opponent controls"
				if any_q is Dictionary and bool((any_q as Dictionary).get("theirs", false)) and engine.state.objects.has(src) \
						and creature.controller_id == (engine.state.objects[src] as GameObject).controller_id:
					continue
				if any_q is Dictionary and bool((any_q as Dictionary).get("no_battle", false)) and not engine.is_creature_now(creature) and not engine.is_planeswalker_now(creature):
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


## "target creature you control other than that creature": the one the trigger is about can't be chosen
func _is_event(engine: RulesEngine, obj: GameObject, q: Dictionary) -> bool:
	## ("target creature one of their opponents controls": not one of the player the trigger is about)
	## ("target permanent another player controls that shares a card type with it": with what the trigger is about)
	if bool(q.get("kind_of_event", false)) and engine.amount_entry != null:
		var about: GameObject = engine.state.objects.get(int(engine.amount_entry.ctx.get("object_id", 0)))
		var kinds: Array = AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.kinds_of(about)
		if about == null or not kinds.any(func(k: String) -> bool: return Query._matches(obj, obj, {"type": k.to_lower()})):
			return false
	if bool(q.get("foe_of_event", false)) and engine.amount_entry != null and int(engine.amount_entry.ctx.get("player_id", -1)) == obj.controller_id:
		return true
	return bool(q.get("not_event", false)) and engine.amount_entry != null and int(engine.amount_entry.ctx.get("object_id", -1)) == obj.object_id


func is_legal(engine: RulesEngine, query: Dictionary, target_id: int, source_id: int = -1) -> bool:
	return legal_ids(engine, query, source_id).has(target_id)


## "Lands on the battlefield and land cards in graveyards can't be the targets of spells or abilities your opponents control."
func _foes_barred(engine: RulesEngine, obj: GameObject, src: GameObject) -> bool:
	return src != null and RulesEngine.RuleWords.standing(engine.state, "foes_cant_target").any(func(p: Array) -> bool:
		return (p[0] as GameObject).controller_id != src.controller_id and Query._matches(obj, p[0], (p[1] as Dictionary)["foes_cant_target"]))


## Hexproof stops opponents. Shroud stops everyone. Ward is a triggered ability, not an illegal target.
## Protection here covers "protection from {color}" against the source's colors (CR 702.16).
## "~ can't be the target of spells that can target only Walls or of abilities that can target only Walls."
func _kind_aim_off(engine: RulesEngine, obj: GameObject, q: Dictionary) -> bool:
	return q.has("subtype") and RulesEngine.RuleWords.standing(engine.state, "no_kind_aim").any(func(p: Array) -> bool:
		return p[0] == obj and str(p[1]["no_kind_aim"]) == str(q["subtype"]))


func _cant_be_targeted(engine: RulesEngine, obj: GameObject, source_id: int) -> bool:
	if obj == null or engine == null or engine.layers == null:
		return false
	if engine.hushed() and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
		return true
	var kws: Variant = engine.layers.snapshot(engine.state, obj).get("keywords", PackedStringArray())
	if not (kws is PackedStringArray):
		return false
	var src: GameObject = engine.state.objects.get(source_id) if source_id > 0 else null
	if _foes_barred(engine, obj, src):
		return true
	## "Creatures your opponents control with hexproof can be the targets of spells and abilities you control as though they didn't have hexproof."
	## (`through_all`: "... can be the targets of spells and abilities ...", anybody's)
	var through := src != null and src.controller_id != obj.controller_id and RulesEngine.RuleWords.standing(engine.state, "through_hexproof").any(func(p: Array) -> bool:
		return ((p[0] as GameObject).controller_id == src.controller_id or bool((p[1] as Dictionary).get("through_all", false))) and Query._matches(obj, p[0], (p[1] as Dictionary)["through_hexproof"]))
	## (Detection Tower: this turn)
	if src != null and src.controller_id >= 0 and src.controller_id != obj.controller_id and engine.state.players[src.controller_id].turn_facts.has("sees_through") and engine.is_creature_now(obj):
		through = true
	for kw in kws:
		var low := str(kw).to_lower()
		if low == "shroud":
			## (Autumn Willow: that player may target it this turn as though it didn't have shroud)
			var open: Array = obj.marks.get("open_to", [-1, -1])
			if src == null or int(open[0]) != engine.state.turn_number or int(open[1]) != src.controller_id:
				return true
		if through and low.begins_with("hexproof"):
			continue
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





## "Your opponents ... with hexproof can be the targets of spells and abilities you control as though they didn't have hexproof."
func _through_to(engine: RulesEngine, pid: int, by: int) -> bool:
	if pid != by and by >= 0 and by < engine.state.players.size() and engine.state.players[by].turn_facts.has("sees_through"):
		return true
	return pid != by and RulesEngine.RuleWords.standing(engine.state, "through_seats").any(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == by)


func _player_hexproof(engine: RulesEngine, pid: int) -> bool:
	if AbilityExecutor.SmallEffects.shielded(engine.state, pid):
		return true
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
	## ("gets -X/-X": below nothing, however much it comes to)
	if v is Dictionary:
		return -1 if int((v as Dictionary).get("mult", 1)) < 0 else 0
	return int(v) if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT else 0
