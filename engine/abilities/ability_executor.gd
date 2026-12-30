class_name AbilityExecutor
extends RefCounted

const Bans = preload("res://engine/priority/bans.gd")
const Events = preload("res://engine/triggers/events.gd")
const CombatRules = preload("res://engine/combat/combat_rules.gd")
const RuleWords = preload("res://engine/cards/rule_words.gd")
const LentKeywords = preload("res://engine/keywords/lent_keywords.gd")
const SeatEffects = preload("res://engine/abilities/seat_effects.gd")
const SearchEffects = preload("res://engine/abilities/search_effects.gd")
const ChooseEffects = preload("res://engine/abilities/choose_effects.gd")
const RareEffects = preload("res://engine/abilities/rare_effects.gd")
const SpareEffects = preload("res://engine/abilities/spare_effects.gd")
const ExtraEffects = preload("res://engine/abilities/extra_effects.gd")
const LateEffects = preload("res://engine/abilities/late_effects.gd")
const TailEffects = preload("res://engine/abilities/tail_effects.gd")
const FairEffects = preload("res://engine/abilities/fair_effects.gd")
const FarEffects = preload("res://engine/abilities/far_effects.gd")
const EdgeEffects = preload("res://engine/abilities/edge_effects.gd")
const RimEffects = preload("res://engine/abilities/rim_effects.gd")
const HemEffects = preload("res://engine/abilities/hem_effects.gd")
const SubtypeDb = preload("res://engine/cards/subtype_db.gd")
const NameEffects = preload("res://engine/abilities/name_effects.gd")
const PlayEffects = preload("res://engine/abilities/play_effects.gd")
const Lasting = preload("res://engine/layers/lasting.gd")
const Holding = preload("res://engine/layers/holding.gd")
const TypeChanges = preload("res://engine/layers/type_changes.gd")
const AttachEffects = preload("res://engine/abilities/attach_effects.gd")
const StackEffects = preload("res://engine/abilities/stack_effects.gd")
const MoreEffects = preload("res://engine/abilities/more_effects.gd")
const StatEffects = preload("res://engine/abilities/stat_effects.gd")
const SeekEffects = preload("res://engine/abilities/seek_effects.gd")
const PileEffects = preload("res://engine/abilities/pile_effects.gd")
const HurtEffects = preload("res://engine/abilities/hurt_effects.gd")
const SmallEffects = preload("res://engine/abilities/small_effects.gd")
const TurnRules = preload("res://engine/turn/turn_rules.gd")
const DrawRules = preload("res://engine/replacement/draw_rules.gd")
const DiceEffects = preload("res://engine/abilities/dice_effects.gd")
const TurnLog = preload("res://engine/triggers/turn_log.gd")
const ShortEffects = preload("res://engine/abilities/short_effects.gd")
const SwiftEffects = preload("res://engine/abilities/swift_effects.gd")
const DipperEffects = preload("res://engine/abilities/dipper_effects.gd")

var tokens: TokenCatalog = TokenCatalog.new()


## Returns false when a player decision paused this object. The entry stays on the stack.
func resolve(engine: RulesEngine, entry: StackEntry) -> bool:
	if entry == null:
		return true
	## (limits like "mana value X or less" are worked out for this entry, RulesEngine.amount_now)
	var outer := engine.amount_entry
	engine.amount_entry = entry
	## A copy of a spell that has left the stack (countered, or an epic one from turns ago) is still a spell with everything the original
	## had: a stand-in is its source while it resolves (CR 707.10).
	var alone := entry.kind == StackEntry.Kind.SPELL and bool(entry.ctx.get("copy", false)) and not engine.state.objects.has(entry.source_id) \
		and entry.ctx.get("copy_def") is CardDefinition
	if alone:
		var ghost := GameObject.new()
		ghost.object_id = entry.source_id
		ghost.definition = entry.ctx["copy_def"]
		ghost.zone = EngineEnums.ZoneId.STACK
		ghost.controller_id = entry.controller_id
		ghost.owner_id = entry.controller_id
		ghost.spell_copy = true
		ghost.game = weakref(engine.state)
		engine.state.objects[entry.source_id] = ghost
	## (what ~ is on as this starts, in case it leaves along with it: AttachEffects.host_of)
	var from: GameObject = engine.state.objects.get(entry.source_id)
	if from != null and from.zone == EngineEnums.ZoneId.BATTLEFIELD and from.attached_to != 0 and not entry.ctx.has("host_was"):
		entry.ctx["host_was"] = from.attached_to
	## "if this is the second time this ability has resolved this turn"
	if entry.kind != StackEntry.Kind.SPELL and not entry.ctx.has("nth_resolve") and entry.ability_id != &"":
		var nth_key := "%d:%s" % [entry.source_id, entry.ability_id]
		engine.state.resolved_this_turn[nth_key] = int(engine.state.resolved_this_turn.get(nth_key, 0)) + 1
		entry.ctx["nth_resolve"] = engine.state.resolved_this_turn[nth_key]
	if entry.kind == StackEntry.Kind.ACTIVATED:
		entry.ctx["act_key"] = str(entry.ability_id)
	engine.state.resolving += 1
	var forced: int = engine.state.forced_by
	engine.state.forced_by = entry.controller_id
	engine.state.acting.append(entry)
	if not engine.state.puppets.is_empty():
		RulesEngine.Puppets.settle(engine)
	## "You may ... Do this only once each turn.": another one of these on the stack has done it already
	var spent := entry.ctx.has("if_done") and from != null and int(from.trigger_turns.get(str(entry.ctx["if_done"]), -1)) == engine.state.turn_number
	var done := true
	if not spent:
		done = _resolve_overload(engine, entry) if bool(entry.ctx.get("overload", false)) else _resolve_once(engine, entry)
	if done and not spent and entry.ctx.has("if_done") and from != null and entry.effects.any(func(fx: AbilityEffect) -> bool:
			return fx.kind in [&"MAY", &"PAY_OPTIONAL"] and bool(entry.choices.get(str(fx.params.get("link", "")), false))):
		from.trigger_turns[str(entry.ctx["if_done"])] = engine.state.turn_number
	## ("Whenever you tap an untapped creature an opponent controls": while it's known whose doing it was)
	if done and engine.triggers != null and engine.state.acting.size() == 1:
		engine._check_tap_changes()
		engine._check_counters_lost()
	engine.state.acting.pop_back()
	if not engine.state.puppets.is_empty():
		if done:
			RulesEngine.Puppets.let_go(engine, entry.stack_id)
		RulesEngine.Puppets.settle(engine)
	engine.state.resolving -= 1
	engine.state.forced_by = forced
	if alone:
		engine.state.objects.erase(entry.source_id)
	engine.amount_entry = outer
	return done


## Overload (CR 702.96b): "target" became "each", so the spell's effects run once for every object its target
## could have been, in turn. A decision pauses on the current object and picks up there.
func _resolve_overload(engine: RulesEngine, entry: StackEntry) -> bool:
	if not entry.ctx.has("ov_ids"):
		var spec: Dictionary = entry.ctx.get("ov_spec", {})
		var ids: Array = []
		if engine.targeting != null and not spec.is_empty():
			ids = engine.targeting.legal_ids(engine, spec, entry.object_id)
		entry.ctx["ov_ids"] = ids
		entry.ctx["ov_i"] = 0
		entry.ctx["ov_effects"] = entry.effects.duplicate()
	var all: Array = entry.ctx["ov_ids"]
	while int(entry.ctx["ov_i"]) < all.size():
		entry.targets = [all[int(entry.ctx["ov_i"])]]
		if not _resolve_once(engine, entry):
			return false
		entry.ctx["ov_i"] = int(entry.ctx["ov_i"]) + 1
		entry.cursor = 0
		entry.asked_if = {}
		entry.choices = {}
		## (AS_PLAYERS and the like put more effects in the list, for that round only)
		entry.effects.assign(entry.ctx["ov_effects"])
		entry.ctx.erase("target_mvs")
		## (what this round exiled, destroyed ... has been dealt with: the next one counts its own)
		for key in entry.ctx.keys():
			if str(key).begins_with("tally_"):
				entry.ctx.erase(key)
	return true


## While targets are looked at, the object `sid` counts as controlled by the entry's controller: if it's gone, or someone else's (a copy
## of the opponent's spell), a stand-in takes its place. Returns the real object (null if it's gone) for _stand_out.
func _stand_in(engine: RulesEngine, entry: StackEntry, sid: int) -> GameObject:
	var real: GameObject = engine.state.objects.get(sid)
	if real == null or real.controller_id != entry.controller_id:
		var ghost := GameObject.new()
		ghost.object_id = sid
		## (it's in this game: a target "with mana value X or less" is worked out through it)
		ghost.game = weakref(engine.state)
		if real != null:
			ghost.definition = real.definition
			ghost.zone = real.zone
			ghost.color_override = real.colors_now()
			ghost.chosen_type = real.chosen_type
			ghost.chosen_color = real.chosen_color
		ghost.controller_id = entry.controller_id
		ghost.owner_id = entry.controller_id
		engine.state.objects[sid] = ghost
	return real


func _stand_out(engine: RulesEngine, sid: int, real: GameObject) -> void:
	if real != null:
		engine.state.objects[sid] = real
	else:
		engine.state.objects.erase(sid)


## Looks at each chosen target again as the spell or ability starts to resolve (CR 608.2b). One that isn't legal any more (it left,
## changed, gained hexproof or protection ...) becomes NO_TARGET, so nothing happens to it; false when every target it had is
## illegal: then it doesn't resolve at all. Also repeats the effects of an "any number of target ..." slot for each target.
func _check_targets(engine: RulesEngine, entry: StackEntry) -> bool:
	if bool(entry.ctx.get("targets_checked", false)):
		return not bool(entry.ctx.get("fizzled", false))
	entry.ctx["targets_checked"] = true
	if entry.target_slots.is_empty() or engine.targeting == null:
		return true
	## Who is targeting: the spell on the stack, or the ability's source; if that is gone, a stand-in with the same controller, so
	## "an opponent controls" and hexproof still know whose ability it is.
	var sid := entry.object_id if entry.kind == StackEntry.Kind.SPELL and entry.object_id != 0 else entry.source_id
	var real := _stand_in(engine, entry, sid)
	var had := 0
	var outer := engine.amount_entry
	engine.amount_entry = entry
	engine.picks_for_trigger = entry.kind == StackEntry.Kind.TRIGGERED
	var legal := 0
	for i in mini(entry.targets.size(), entry.target_slots.size()):
		var tid := int(entry.targets[i])
		if tid == TargetingManager.NO_TARGET or not (entry.target_slots[i] is Dictionary):
			continue
		had += 1
		## ("You can't choose an untapped permanent as ~'s target as you cast it": only then)
		var asks: Dictionary = entry.target_slots[i]
		if asks.has("as_cast"):
			asks = asks.duplicate()
			asks.erase("as_cast")
		## ("This ability still resolves if its target becomes illegal")
		if bool(asks.get("still", false)):
			legal += 1
		if engine.targeting.is_legal(engine, asks, tid, sid):
			legal += 1
		else:
			entry.targets[i] = TargetingManager.NO_TARGET
	engine.amount_entry = outer
	engine.picks_for_trigger = false
	_stand_out(engine, sid, real)
	MoreEffects.fill_groups(engine, entry)
	_repeat_for_targets(entry)
	if (had > 0 and legal == 0) or (had == 0 and bool(entry.ctx.get("pick_failed", false))):
		entry.ctx["fizzled"] = true
		engine.state.log.append(EngineEnums.EventType.NOTE, entry.controller_id, {text = "%s doesn't resolve: its target%s no longer legal." % [
			_name_of(engine, entry.object_id if entry.object_id != 0 else entry.source_id), " is" if had == 1 else "s are"]})
		return false
	return true


## "Any number of target creatures each get +1/+1": the effect carries each_target (the first slot of the group) and is done once
## for every target from there on.
## Effects next to each other go target by target ("Exile any number of target creatures. For each creature exiled this way, its
## controller creates a 4/4 ...": the first one and its token, then the next).
func _repeat_for_targets(entry: StackEntry) -> void:
	var out: Array = []
	var i := 0
	while i < entry.effects.size():
		var fx := entry.effects[i] as AbilityEffect
		if fx == null or not fx.params.has("each_target"):
			out.append(entry.effects[i])
			i += 1
			continue
		var first := int(fx.params["each_target"])
		var group: Array = []
		while i < entry.effects.size() and entry.effects[i] is AbilityEffect and int((entry.effects[i] as AbilityEffect).params.get("each_target", -1)) == first:
			group.append(entry.effects[i])
			i += 1
		## ("its controller may pay {2}. If they don't, ...": asked for each target)
		var links := {}
		for gfx0 in group:
			for lm in RegEx.create_from_string("\"(?:link|did_link)\":\"([^\"]+)\"").search_all(JSON.stringify((gfx0 as AbilityEffect).params)):
				links[lm.get_string(1)] = true
		for j in range(first, entry.targets.size()):
			if int(entry.targets[j]) == TargetingManager.NO_TARGET:
				continue
			for gfx in group:
				var one := AbilityEffect.new()
				one.kind = (gfx as AbilityEffect).kind
				one.params = _at_target((gfx as AbilityEffect).params, first, j)
				if str(one.kind) == "FIGHT":
					for side in ["a", "b"]:
						if int(one.params.get(side, -1)) == first:
							one.params[side] = j
				## ("Attach any number of target Equipment ... When one or more become attached this way, ...": asked about all of them together)
				var shared := str(one.params.get("did_link", ""))
				if not links.is_empty():
					one.params = _own_links(one.params, links, "_t%d" % j)
				if shared != "":
					one.params["any_link"] = shared
				(one.params as Dictionary).erase("each_target")
				## ("Exile X target creatures ... Return the exiled cards ...": each return is about the card its own target became)
				if str(one.kind) == "LATER":
					for lfx in (one.params.get("ability", {}) as Dictionary).get("effects", []):
						if str((lfx as Dictionary).get("kind", "")) == "RETURN_MOVED":
							((lfx as Dictionary)["params"] as Dictionary)["of_slot"] = j
				out.append(one)
	entry.effects = out


static func _own_links(v: Variant, links: Dictionary, tail: String) -> Variant:
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _own_links(v[k], links, tail)
		return d
	if v is Array:
		return (v as Array).map(func(x: Variant) -> Variant: return _own_links(x, links, tail))
	return v + tail if v is String and links.has(v) else v


## The params with every reference to target slot `from` moved to slot `to`: {"target": 0}, "TARGET_0", "CONTROLLER_OF_TARGET_0".
static func _at_target(v: Variant, from: int, to: int) -> Variant:
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = to if str(k) == "target" and typeof(v[k]) in [TYPE_INT, TYPE_FLOAT] and int(v[k]) == from else _at_target(v[k], from, to)
		return d
	if v is Array:
		var a: Array = []
		for x in v:
			a.append(_at_target(x, from, to))
		return a
	if v is String and (v as String).ends_with("TARGET_%d" % from):
		return (v as String).trim_suffix(str(from)) + str(to)
	return v


const Gannet := preload("res://engine/abilities/gannet_effects.gd")


## What a permanent has chosen "as ~ enters" (the reader's AS_ENTERS abilities): [AbilityEffect].
static func as_enters(obj: GameObject) -> Array:
	var out: Array = []
	if obj != null and not obj.face_down and obj.definition is CardDefinition:
		for ab in (obj.definition as CardDefinition).abilities:
			if (ab as Ability).kind == &"TRIGGERED" and str((ab as Ability).trigger.get("on", "")) == "AS_ENTERS":
				var only: Dictionary = (ab as Ability).trigger.get("condition", {})
				var st: GameState = obj.game.get_ref() as GameState if obj.game != null else null
				if only.is_empty() or (st != null and st.layers != null and st.layers.condition_met(st, obj, only)):
					out.append_array((ab as Ability).effects)
	return out


## The card an entry on the stack is about: the permanent its ability came from, or the spell itself.
func _own(engine: RulesEngine, entry: StackEntry) -> GameObject:
	var o: GameObject = engine.state.objects.get(entry.source_id)
	return o if o != null else engine.state.objects.get(entry.object_id)


func _resolve_once(engine: RulesEngine, entry: StackEntry) -> bool:
	var source: GameObject = engine.state.objects.get(entry.source_id)
	if source == null:
		source = engine.state.objects.get(entry.object_id)
	## Targets a person still has to choose (see TriggerManager._put_trigger) are asked first.
	if entry.ctx.has("pick_slots") and not bool(entry.ctx.get("picked_targets", false)):
		if not _pick_trigger_targets(engine, entry, source) or not Gannet.late(self, engine, entry, entry):
			return false
		entry.ctx["picked_targets"] = true
	if bool(entry.ctx.get("new_targets", false)):
		if not _pick_copy_targets(engine, entry) or not Gannet.late(self, engine, entry, entry):
			return false
		entry.ctx.erase("new_targets")
	## Riot (CR 702.136a): chosen as the creature enters
	if entry.kind == StackEntry.Kind.SPELL and not entry.ctx.has("riots"):
		var rebel: GameObject = engine.state.objects.get(entry.object_id)
		if rebel != null and rebel.definition is CardDefinition and (rebel.definition as CardDefinition).is_creature():
			var says: Array = []
			for i in engine.triggers.riots(engine, rebel):
				var ran := _ask_yes_no(engine, entry, entry.controller_id, "riot_%d" % i, "Riot: does %s enter with a +1/+1 counter? (No: it gains haste.)" % _name_of(engine, rebel.object_id))
				if ran.s == "paused":
					return false
				says.append(ran.s == "auto" or bool(ran.value))
			if not says.is_empty():
				rebel.marks["riot"] = says
		entry.ctx["riots"] = true
	## Clone (CR 707.2, 614.1c): a person picks what their permanent spell enters as a copy of, or none; the bot's pick is made
	## as it enters (ZoneManager._enter_as_copy).
	if entry.kind == StackEntry.Kind.SPELL and not bool(entry.ctx.get("copy_asked", false)):
		var cso: GameObject = engine.state.objects.get(entry.object_id)
		var cspec := ZoneManager.enter_copy_spec(cso.definition as CardDefinition) if cso != null and cso.definition is CardDefinition else {}
		if not cspec.is_empty():
			var copts: Array = []
			for cand in engine.state.zones.copy_candidates(engine.state, cso, cspec):
				copts.append({"value": (cand as GameObject).object_id, "label": _name_of(engine, (cand as GameObject).object_id)})
			if bool(cspec.get("pair", false)) and copts.size() < 2:
				copts = []
			var cans := _ask(engine, entry, entry.controller_id, "enter_copy", "Have %s enter as a copy of a permanent?" % _name_of(engine, cso.object_id), copts, true)
			if cans.s == "paused":
				return false
			if cans.s == "picked":
				if bool(cspec.get("pair", false)):
					var rest: Array = copts.filter(func(o: Dictionary) -> bool: return int(o["value"]) != int(cans.value))
					var second := _ask(engine, entry, entry.controller_id, "enter_copy_with", "Which other creature card? Its power gives that many +1/+1 counters.", rest, false)
					if second.s == "paused":
						return false
					cso.marks["enter_copy_with"] = int(second.value) if second.s == "picked" else 0
				cso.marks["enter_copy_of"] = int(cans.value)
			elif cans.s == "declined":
				cso.marks["enter_copy_of"] = 0
			entry.ctx["copy_asked"] = true
	## "If ~ would enter, you may discard a land card instead. If you do, ...": which one, or none (ZoneManager.move does it as it enters)
	if entry.kind == StackEntry.Kind.SPELL and not bool(entry.ctx.get("toll_asked", false)):
		var tso: GameObject = engine.state.objects.get(entry.object_id)
		var toll := ZoneManager.toll_of(tso)
		if str(toll.get("act", "")) == "EXILE_GY":
			if not _ask_yard_toll(engine, entry, tso, toll):
				return false
			entry.ctx["toll_asked"] = true
		elif not toll.is_empty():
			var can_go: Array = engine.state.zones.toll_pool(tso, toll, entry.controller_id)
			if can_go.size() >= int(toll["n"]) and (int(toll["n"]) == 1):
				var tans := _ask(engine, entry, entry.controller_id, "enter_toll", "%s: %s which one%s?" % [_name_of(engine, tso.object_id), str(toll["act"]).to_lower(),
					", or none (then it goes to the graveyard)" if bool(toll["may"]) else ""], can_go.map(func(o: GameObject) -> Dictionary: return _card_option(engine, o.object_id)), bool(toll["may"]))
				if tans.s == "paused":
					return false
				if tans.s == "picked":
					tso.marks["toll_picks"] = [int(tans.value)]
				elif tans.s == "declined":
					tso.marks["toll_picks"] = false
			entry.ctx["toll_asked"] = true
	## "As ~ enters, choose a player / an opponent" (True-Name Nemesis): a person picks as the spell resolves when there's a choice.
	if entry.kind == StackEntry.Kind.SPELL and not bool(entry.ctx.get("player_asked", false)):
		var pso: GameObject = engine.state.objects.get(entry.object_id)
		var pspec := ZoneManager.choose_player_spec(pso.definition as CardDefinition) if pso != null and pso.definition is CardDefinition else {}
		if not pspec.is_empty():
			var popts: Array = []
			for pl in engine.state.players:
				if pl.lost or (bool(pspec.get("opponent", false)) and pl.player_id == entry.controller_id):
					continue
				popts.append({"value": pl.player_id, "label": str(pl.name)})
			if popts.size() > 1:
				var pans := _ask(engine, entry, entry.controller_id, "choose_player", "Choose a player for %s." % _name_of(engine, pso.object_id), popts)
				if pans.s == "paused":
					return false
				if pans.s == "picked":
					pso.marks["chosen_player_pick"] = int(pans.value)
			entry.ctx["player_asked"] = true
	## CR 608.2b: targets that became illegal are dropped; with all of them illegal it doesn't resolve.
	if not _check_targets(engine, entry):
		return true
	## "As ~ enters, choose a color / a creature type / a card name" (CR 614.12a): chosen before it's on the battlefield.
	if entry.kind == StackEntry.Kind.SPELL and not bool(entry.ctx.get("as_asked", false)):
		var aso: GameObject = engine.state.objects.get(entry.object_id)
		var as_list := as_enters(aso)
		for i in range(int(entry.ctx.get("as_at", 0)), as_list.size()):
			var gates: Dictionary = (as_list[i] as AbilityEffect).params
			if (gates.has("if_link") and not bool(entry.choices.get(str(gates["if_link"]), false))) \
					or (gates.has("if_not_link") and bool(entry.choices.get(str(gates["if_not_link"]), false))) \
					or (gates.has("if_cond") and not _cond_in_run(engine, entry, aso, as_list[i])):
				entry.ctx["as_at"] = i + 1
				continue
			## ("As ~ enters, you may return a nonland permanent you control to its owner's hand. If you do, ...")
			if str((as_list[i] as AbilityEffect).kind) == "MAY":
				var as_link := str(gates.get("link", ""))
				if not entry.choices.has(as_link):
					if not (bool(gates.get("people_only", false)) and not engine.interactive_seats.has(entry.controller_id)):
						_pause_yes_no(engine, entry, as_list[i], as_link)
						return false
					entry.choices[as_link] = not bool(gates.get("bot_declines", false))
				entry.ctx["as_at"] = i + 1
				continue
			var as_did := str(gates.get("did_link", ""))
			if as_did != "" and not entry.ctx.has(as_did + "_from"):
				entry.ctx[as_did + "_from"] = engine.state.next_object_id
			MoreEffects.tally_from(engine, entry, as_list[i])
			_apply(engine, entry, aso, as_list[i])
			if engine.asking():
				return false
			if as_did != "":
				entry.choices[as_did] = int(entry.ctx.get("did_some", 0)) > 0 if str((as_list[i] as AbilityEffect).kind) == "DO_SOME" \
					else engine.state.next_object_id > int(entry.ctx[as_did + "_from"])
			MoreEffects.tally_up(engine, entry, as_list[i])
			entry.ctx["as_at"] = i + 1
			aso.marks["as_chosen"] = true
		entry.ctx["as_asked"] = true
	## "When ..., if <condition>, ...": the condition is looked at again as it resolves (CR 603.4). A source that has left the battlefield
	## can't be asked any more; what was true as it triggered stands.
	if entry.ctx.has("still_if") and entry.cursor == 0 and not entry.ctx.has("still_ok"):
		if source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD and not engine.layers.condition_about(engine.state, source, entry.ctx["still_if"], engine.state.objects.get(int(entry.ctx.get("object_id", 0))), entry.ctx):
			engine.state.log.append(EngineEnums.EventType.NOTE, entry.controller_id, {text = "%s: its condition isn't met any more, so nothing happens." % _name_of(engine, entry.source_id)})
			return true
		entry.ctx["still_ok"] = true
	## The targets' mana values as resolution begins, for "you gain life equal to its mana value" after it's destroyed
	## (last-known information, CR 608.2h).
	if not entry.ctx.has("target_mvs"):
		var mvs: Array = []
		for tid in entry.targets:
			var to: GameObject = engine.state.objects.get(int(tid))
			mvs.append((to.definition as CardDefinition).cmc if to != null and to.definition is CardDefinition else 0)
		entry.ctx["target_mvs"] = mvs
	while entry.cursor < entry.effects.size():
		if not AttachEffects.settle(self, engine, entry):
			return false
		var raw: Variant = entry.effects[entry.cursor]
		if not (raw is AbilityEffect):
			entry.cursor += 1
			continue
		var fx := _numbers_now(engine, entry, source, raw as AbilityEffect)
		var link := str(fx.params.get("if_link", ""))
		if link != "" and not bool(entry.choices.get(link, false)):
			entry.cursor += 1
			continue
		## "If it's an Angel, put two +1/+1 counters on it": the card just returned has the subtype.
		if fx.params.has("if_moved_subtype"):
			var mo: GameObject = engine.state.objects.get(int(entry.ctx.get("last_moved", 0)))
			if mo == null or not (mo.definition is CardDefinition) or not (mo.definition as CardDefinition).type_line.contains(str(fx.params["if_moved_subtype"])):
				entry.cursor += 1
				continue
		## "If X is 5 or more, destroy all other creatures."
		if fx.params.has("if_x_min") and int(entry.ctx.get("x", 0)) < int(fx.params["if_x_min"]):
			entry.cursor += 1
			continue
		## "... unless you pay {U}": this effect happens only when the payment was not made.
		var not_link := str(fx.params.get("if_not_link", ""))
		if not_link != "" and bool(entry.choices.get(not_link, false)):
			entry.cursor += 1
			continue
		## "If you didn't put a card into your hand this way, ...": only when the look took nothing.
		if bool(fx.params.get("if_look_none", false)) and int(entry.ctx.get("look_taken", 0)) > 0:
			entry.cursor += 1
			continue
		## (before any "if" is looked at: "Counter target spell if you control more creatures than that spell's controller.")
		_remember_targets(engine, entry)
		if str(fx.kind) == "MAY":
			var may_link := str(fx.params.get("link", ""))
			if not entry.choices.has(may_link):
				## ("If you control a Wizard, you may ...": nothing to ask when the condition isn't met)
				if not _late_gates_pass(engine, entry, source, fx):
					entry.choices[may_link] = false
					entry.cursor += 1
					continue
				## A "you may <effect>" read from text (OracleIr._wrap_may): only a person is asked; the bot takes it.
				if bool(fx.params.get("people_only", false)) and not engine.interactive_seats.has(entry.controller_id):
					entry.choices[may_link] = not bool(fx.params.get("bot_declines", false))
					entry.cursor += 1
					continue
				_pause_yes_no(engine, entry, fx, may_link)
				return false
			entry.cursor += 1
			continue
		if str(fx.kind) == "CHOOSE":
			var choose_link := str(fx.params.get("link", "choice"))
			if not entry.choices.has(choose_link):
				_pause_choice(engine, entry, fx, choose_link)
				return false
			entry.cursor += 1
			continue
		## "If it was kicked", "if you cast it", "if <condition>" ... (see _late_gates_pass)
		if not _late_gates_pass(engine, entry, source, fx):
			entry.cursor += 1
			continue
		## "Discard a card. If you do, ...": something moved if a new object was made (CR 400.7)
		var did := str(fx.params.get("did_link", ""))
		if did != "" and not entry.ctx.has(did + "_from"):
			entry.ctx[did + "_from"] = engine.state.next_object_id
		## ("Tap target untapped creature you control. If you do, ...", "convert ~. If you do, ...": those move nothing)
		var looked := _look_of(engine) if did != "" and str(fx.kind) in LOOKS_CHANGE else 0
		## ("Return target creature to its owner's hand. If it was a Soldier, ...": what it was, asked before it goes)
		for note in fx.params.get("note_target", []):
			_target_matches(engine, entry, source, note)
		var made_from := engine.state.next_object_id
		MoreEffects.tally_from(engine, entry, fx)
		engine.state.next_damage_event()
		## "The damage can't be prevented." (Combust)
		var was_sure := engine.sure_damage
		engine.sure_damage = bool(fx.params.get("unpreventable", false))
		engine.no_regeneration = bool(fx.params.get("no_regen", false))
		_apply(engine, entry, source, fx)
		engine.sure_damage = was_sure
		engine.no_regeneration = false
		_count_moved(engine, entry, fx, made_from)
		PlayEffects.remember(engine, entry, fx, made_from)
		## (every card this ability moved, as the object it became: "return those cards to the battlefield at the beginning of ...")
		for made_id in range(made_from, engine.state.next_object_id):
			if engine.state.objects.has(made_id) and not (engine.state.objects[made_id] as GameObject).is_token:
				var made: GameObject = engine.state.objects[made_id]
				(entry.ctx.get_or_add("moved_ids", []) as Array).append(made_id)
				## "Return target creature card from your graveyard to the battlefield. It gains haste. Exile it at ...": the rest of the
				## ability finds the permanent that card became (CR 400.7j).
				if made.zone == EngineEnums.ZoneId.BATTLEFIELD and made.linked_from != 0:
					for ti in entry.targets.size():
						if int(entry.targets[ti]) == made.linked_from:
							entry.targets[ti] = made_id
		## An effect that needs a player's pick leaves a decision open: wait, and run this effect again after.
		if engine.state.mode == EngineEnums.EngineMode.AWAITING_DECISION and engine.state.pending_decision is PlayerDecision \
				and (engine.state.pending_decision as PlayerDecision).stack_id == entry.stack_id:
			return false
		MoreEffects.tally_up(engine, entry, fx)
		HurtEffects.note(engine, entry, fx)
		if fx.params.has("tells"):
			_tells(engine, entry, source, str(fx.params["tells"]), _value(engine, entry, source, fx.params.get("count", 1)) if str(fx.params["tells"]) == "investigate" else 1)
		if did != "":
			## ("Exile two cards from your graveyard. If you can't, ...": both of them)
			var need := int(fx.params.get("n", 1)) if str(fx.kind) in ["SACRIFICE", "DISCARD", "TAKE_CARDS", "EXILE_FROM"] and typeof(fx.params.get("n", 1)) in [TYPE_INT, TYPE_FLOAT] \
				and not bool(fx.params.get("may", false)) and not bool(fx.params.get("all", false)) else 1
			if str(fx.kind) in ["GAIN_CONTROL", "GIVE_CONTROL", "EXCHANGE_CONTROL"]:
				entry.choices[did] = bool(entry.ctx.get("gained_control", false))
			elif str(fx.kind) == "DO_SOME":
				entry.choices[did] = int(entry.ctx.get("did_some", 0)) > 0
			elif str(fx.kind) == "SHOWN_PUT":
				entry.choices[did] = int(entry.ctx.get("shown_moved", 0)) > 0
			elif str(fx.kind) == "ATTACH":
				entry.choices[did] = int(entry.ctx.get("attached_now", 0)) > 0
			elif str(fx.kind) in LOOKS_CHANGE:
				entry.choices[did] = _look_of(engine) != looked
			## ("You may exile your hand. If you do, ...": an empty hand too)
			elif bool(fx.params.get("all", false)) and (str(fx.kind) == "DISCARD" or (str(fx.kind) == "EXILE_FROM" and not fx.params.has("filter"))):
				entry.choices[did] = true
			else:
				entry.choices[did] = int(entry.ctx.get("counters_removed", 0)) > 0 if str(fx.kind) in ["REMOVE_COUNTERS", "TAKE_COUNTERS"] \
					else engine.state.next_object_id - int(entry.ctx[did + "_from"]) >= maxi(1, need)
			if fx.params.has("any_link"):
				entry.choices[str(fx.params["any_link"])] = bool(entry.choices[did]) or bool(entry.choices.get(str(fx.params["any_link"]), false))
		entry.cursor += 1
	return AttachEffects.settle(self, engine, entry)


## ("... cards with the same name as that spell", after it was countered)
func _remember_name(engine: RulesEngine, entry: StackEntry, i: int, tid: int, o: GameObject) -> void:
	var names: Dictionary = entry.ctx.get_or_add("t_names", {})
	if names.has(i):
		return
	if o == null and engine.state.stack is MagicStack:
		for pending in (engine.state.stack as MagicStack).entries:
			if (pending as StackEntry).stack_id == tid:
				o = engine.state.objects.get((pending as StackEntry).object_id if (pending as StackEntry).object_id > 0 else (pending as StackEntry).source_id)
	if o != null and o.definition is CardDefinition:
		names[i] = ("*" if engine.state.all_names.has(o.object_id) else "") + (o.definition as CardDefinition).name


## Effects that move things a later "that many" can count (JUST_MOVED: all that one kind of effect just moved).
const MOVERS := ["RETURN_FROM_GRAVEYARD", "RETURN_ALL_GY", "EXILE_ALL", "DESTROY_ALL", "DESTROY_ALL_POWER", "MOVE_ALL", "SACRIFICE", "DISCARD", "DESTROY",
	"MOVE_ZONE", "TAKE_CARDS", "EXILE_FROM"]


func _count_moved(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect, made_from: int) -> void:
	if not str(fx.kind) in MOVERS:
		return
	if str(entry.ctx.get("just_moved_by", "")) != str(fx.kind):
		entry.ctx["just_moved_by"] = str(fx.kind)
		entry.ctx["just_moved"] = 0
	for id in range(made_from, engine.state.next_object_id):
		## (a new token isn't something that moved; one that was exiled is gone already, but it was exiled)
		var o: GameObject = engine.state.objects.get(id)
		if o == null or not o.is_token or o.zone != EngineEnums.ZoneId.BATTLEFIELD:
			entry.ctx["just_moved"] = int(entry.ctx["just_moved"]) + 1


## Each targeted permanent or spell as it was the last time it was there (CR 608.2h): who controls and owns it, its power and toughness, for
## "its controller", "that player" and "equal to its toughness" once it has left.
func _remember_targets(engine: RulesEngine, entry: StackEntry) -> void:
	if entry.targets.is_empty():
		return
	var seen: Dictionary = entry.ctx.get("t_seen", {})
	for i in entry.targets.size():
		var tid := int(entry.targets[i])
		if tid == TargetingManager.NO_TARGET or TargetingManager.decode_player(tid) >= 0:
			continue
		var o: GameObject = engine.state.objects.get(tid)
		_remember_name(engine, entry, i, tid, o)
		if o != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD:
			seen[i] = {"controller": o.controller_id, "owner": o.owner_id, "power": engine.power_of(o), "toughness": engine.toughness_of(o),
				"mv": RulesEngine.mana_value(o), "counters": o.counters.duplicate(), "colors": o.colors_now().size(),
				"first": int((seen.get(i, {}) as Dictionary).get("first", o.controller_id))}
		elif o != null and o.zone == EngineEnums.ZoneId.GRAVEYARD and not seen.has(i):
			seen[i] = {"controller": o.owner_id, "owner": o.owner_id, "mv": RulesEngine.mana_value(o), "power": engine.power_of(o), "toughness": engine.toughness_of(o)}
		elif not seen.has(i) and i < entry.target_slots.size() and entry.target_slots[i] is Dictionary and str((entry.target_slots[i] as Dictionary).get("kind", "")) in ["SPELL_ON_STACK", "ABILITY_ON_STACK"] \
				and engine.state.stack is MagicStack:
			for pending in (engine.state.stack as MagicStack).entries:
				if (pending as StackEntry).stack_id == tid:
					var so: GameObject = engine.state.objects.get((pending as StackEntry).object_id if (pending as StackEntry).object_id > 0 else (pending as StackEntry).source_id)
					seen[i] = {"controller": (pending as StackEntry).controller_id, "owner": so.owner_id if so != null else (pending as StackEntry).controller_id}
					if so != null:
						seen[i]["spent"] = so.mana_spent
						seen[i]["power"] = engine.power_of(so)
					## A spell's mana value counts the X chosen for it (CR 202.3e).
					if so != null and so.definition is CardDefinition:
						seen[i]["mv"] = (so.definition as CardDefinition).cmc + int((pending as StackEntry).ctx.get("x", 0)) * (so.definition as CardDefinition).mana_cost.count("{X}")
	entry.ctx["t_seen"] = seen


## One thing remembered about target `slot` ("controller", "owner", "power", "toughness"), or `other` if it was never there.
func _target_was(entry: StackEntry, slot: int, what: String, other: int) -> int:
	var seen: Dictionary = (entry.ctx.get("t_seen", {}) as Dictionary).get(slot, {})
	return int(seen.get(what, other))


## Every gate of an effect that needs no question: the "if you did" links, X, kicker, cast, conditions, the target's color...
## (_modal runs a chosen mode's effects through this too.)
func gate_passes(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> bool:
	var link := str(fx.params.get("if_link", ""))
	if link != "" and not bool(entry.choices.get(link, false)):
		return false
	if fx.params.has("if_moved_subtype"):
		var mo: GameObject = engine.state.objects.get(int(entry.ctx.get("last_moved", 0)))
		if mo == null or not (mo.definition is CardDefinition) or not (mo.definition as CardDefinition).type_line.contains(str(fx.params["if_moved_subtype"])):
			return false
	if fx.params.has("if_x_min") and int(entry.ctx.get("x", 0)) < int(fx.params["if_x_min"]):
		return false
	var not_link := str(fx.params.get("if_not_link", ""))
	if not_link != "" and bool(entry.choices.get(not_link, false)):
		return false
	if bool(fx.params.get("if_look_none", false)) and int(entry.ctx.get("look_taken", 0)) > 0:
		return false
	return _late_gates_pass(engine, entry, source, fx)


## The gates checked after a MAY / CHOOSE step in the resolution loop (kicker, bloodthirst, cast, gift, conditions ...).
func _late_gates_pass(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> bool:
	## "If it was kicked" / "if an opponent was dealt damage this turn" gates (kicker, bloodthirst).
	if bool(fx.params.get("if_kicked", false)) and _kicked_count(entry, source) <= 0:
		return false
	## "Choose odd or even. Destroy each creature with mana value of the chosen quality.": only what belongs to the word picked
	if fx.params.has("if_picked") and not ShortEffects.picked(entry, fx.params["if_picked"]):
		return false
	if bool(fx.params.get("if_cast", false)) and (source == null or source.cast_from < 0):
		return false
	if bool(fx.params.get("if_cast_from_hand", false)) and (source == null or source.cast_from != EngineEnums.ZoneId.HAND):
		return false
	## "If that creature was a token, ..." (the creature the trigger is about, as it left)
	if fx.params.has("if_trigger_was"):
		var tw: Dictionary = fx.params["if_trigger_was"]
		var was: GameObject = entry.ctx.get("was")
		if was == null or (str(tw) == str({"type": "creature"}) and not bool(entry.ctx.get("was_creature", false))) \
				or (str(tw) != str({"type": "creature"}) and not Query._matches(was, source if source != null else was, tw)):
			return false
	if bool(fx.params.get("if_trigger_token", false)) and not bool(entry.ctx.get("was_token", false)):
		return false
	if bool(fx.params.get("if_opp_damaged", false)) and not _opponent_damaged(engine, entry):
		return false
	if fx.params.has("if_exiled_creature") and bool(entry.ctx.get("exiled_creature", false)) != bool(fx.params["if_exiled_creature"]) \
			or fx.params.has("if_exiled_noncreature") and (not entry.ctx.has("exiled_creature") or bool(entry.ctx.get("exiled_creature", false)) == bool(fx.params["if_exiled_noncreature"])):
		return false
	if fx.params.has("if_trigger_subtype") and not _trigger_object_has_subtype(engine, entry, str(fx.params["if_trigger_subtype"])):
		return false
	## "If it's a nonland card, ..." / "Otherwise, ...": the card this ability exiled just before
	if (fx.params.has("if_exiled") or fx.params.has("if_not_exiled")) and not PlayEffects.gate(self, engine, entry, source, fx.params):
		return false
	## Gift (CR 702.174): "if the gift was promised".
	if bool(fx.params.get("if_gift", false)) and not (bool(entry.ctx.get("gift", false)) or (source != null and source.gift_promised)):
		return false
	## Dethrone (CR 702.105): the creature is attacking the player with the most life or tied for most.
	if bool(fx.params.get("if_defender_most_life", false)) and not defender_has_most_life(engine, source):
		return false
	## Generic condition (ability words, "if you control ...", "if it's your turn"): see LayerManager.condition_met.
	if fx.params.has("if_cond") and not _cond_in_run(engine, entry, source, fx):
		return false
	## "Counter target spell if it's blue." / "Destroy target permanent if it's red." (Hydroblast, Pyroblast): any spell or
	## permanent can be targeted; the effect happens only if the target matches as it resolves.
	if fx.params.get("if_target_matches") is Dictionary and not _target_matches(engine, entry, source, fx.params["if_target_matches"] as Dictionary):
		return false
	## "Reveal the top card of your library. If it's a creature card, ..." (the card REVEAL_TOP showed)
	## (decided the first time it's asked: an earlier effect may have drawn the card, which makes it a new object, CR 400.7)
	if fx.params.get("if_revealed") is Dictionary:
		var rkey := "rv_ok:" + JSON.stringify(fx.params["if_revealed"])
		if not entry.ctx.has(rkey):
			var rv: GameObject = engine.state.objects.get(int(entry.ctx.get("revealed_id", 0)))
			entry.ctx[rkey] = rv != null and Query._matches(rv, source if source != null else rv, fx.params["if_revealed"] as Dictionary)
		if not bool(entry.ctx[rkey]):
			return false
	return true


## A person says which color each "one mana of any color" is (CR 106.5): [] for the bot, null while they're asked.
func _hues(engine: RulesEngine, entry: StackEntry, pid: int, mana_text: String) -> Variant:
	var raw := ManaCost.parse(mana_text)
	if raw.choices.is_empty() or not engine.interactive_seats.has(pid):
		return []
	var out: Array = []
	for i in raw.choices.size():
		var open := engine.hues_of(raw.choices[i], pid).filter(func(h: String) -> bool: return not raw.differ or not out.has(h))
		if open.size() < 2:
			out.append(open[0] if open.size() == 1 else "")
			continue
		var ans := _ask(engine, entry, pid, "hue_%d_%d_%d" % [entry.cursor, pid, i], "Which color of mana?" if raw.choices.size() == 1 else "Which color of mana? (%d of %d)" % [i + 1, raw.choices.size()],
			open.map(func(h: String) -> Dictionary: return {"value": "WUBRGC".find(h), "label": {"W": "White", "U": "Blue", "B": "Black", "R": "Red", "G": "Green", "C": "Colorless"}[h]}))
		if ans.s == "paused":
			return null
		out.append("WUBRGC"[int(ans.value)] if ans.s == "picked" else "")
	return out


## An effect's condition as it resolves. One with a "memo" (the two halves of an "instead") is checked once and remembered.
## "If ~ has ten or more point counters on it, remove them all and that player loses the game.": the effects of one "if" follow each other with
## the same condition. It's looked at once, before the first of them changes anything.
func _cond_in_run(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> bool:
	var i := entry.cursor
	var cond: Dictionary = fx.params["if_cond"]
	if i >= entry.effects.size() or not (entry.effects[i] is AbilityEffect) or not _same_if(entry.effects[i], cond):
		return _cond_holds(engine, entry, source, cond)
	var goes_on := i > 0 and entry.effects[i - 1] is AbilityEffect and _same_if(entry.effects[i - 1], cond)
	var ok: bool = bool(entry.asked_if[i - 1]) if goes_on and entry.asked_if.has(i - 1) else _cond_holds(engine, entry, source, cond)
	entry.asked_if = {i - 1: ok, i: ok} if goes_on else {i: ok}
	return ok


static func _same_if(fx: AbilityEffect, cond: Dictionary) -> bool:
	return fx.params.get("if_cond") is Dictionary and fx.params["if_cond"] == cond


func _cond_holds(engine: RulesEngine, entry: StackEntry, source: GameObject, cond: Dictionary) -> bool:
	## (the two halves of an "instead": checked once, before the first of them, and remembered)
	if cond.get("not") is Dictionary and (cond["not"] as Dictionary).has("memo"):
		return not _cond_holds(engine, entry, source, cond["not"])
	if cond.has("memo"):
		var key := "cond:" + str(cond["memo"])
		if not entry.ctx.has(key):
			var plain := cond.duplicate()
			plain.erase("memo")
			entry.ctx[key] = _cond_holds(engine, entry, source, plain)
		return bool(entry.ctx[key])
	var inner := cond
	## ("..., A. Otherwise, B.": asked once, before either)
	if inner.has("once"):
		var kept := "cond:" + str(inner["once"])
		if not entry.ctx.has(kept):
			entry.ctx[kept] = _cond_holds(engine, entry, source, inner["is"])
		return bool(entry.ctx[kept]) == bool(inner.get("yes", true))
	## ("if a creature was sacrificed this way")
	if inner.get("as_player") is Dictionary and str((inner["as_player"] as Dictionary).get("who", "")).contains("TARGET_"):
		var seats := _players_for(engine, entry, str((inner["as_player"] as Dictionary)["who"]))
		if seats.is_empty():
			return false
		var asked: Dictionary = (inner["as_player"] as Dictionary).duplicate()
		asked["seat"] = int(seats[0])
		return engine.layers.condition_about(engine.state, source, {"as_player": asked}, engine.state.objects.get(int(entry.ctx.get("object_id", 0))), entry.ctx)
	if inner.get("not") is Dictionary and ((inner["not"] as Dictionary).has("done") or (inner["not"] as Dictionary).has("as_player") or (inner["not"] as Dictionary).has("some") or (inner["not"] as Dictionary).has("every")):
		return not _cond_holds(engine, entry, source, inner["not"])
	## (several of them: all, or at least one)
	if inner.has("every") or inner.has("some"):
		for one in inner.get("every", inner.get("some")):
			if _cond_holds(engine, entry, source, one) != inner.has("every"):
				return inner.has("some")
		return inner.has("every")
	## ("If you do or if you control a Dragon": one of them is about what this ability did, which only this entry knows)
	for join in ["any", "all"]:
		if inner.size() == 1 and inner.get(join) is Array and (inner[join] as Array).any(func(c: Variant) -> bool: return c is Dictionary and ((c as Dictionary).has("done") or (c as Dictionary).has("once"))):
			for one in inner[join]:
				if _cond_holds(engine, entry, source, one) == (join == "any"):
					return join == "any"
			return join == "all"
	if inner.has("done"):
		var much := _value(engine, entry, source, inner["done"])
		## ("if its mana value was 3 or less": a token's 0 is, too)
		return much >= _value(engine, entry, source, inner.get("min", 0 if inner.has("max") else 1)) and much <= _value(engine, entry, source, inner.get("max", 1000000))
	var about: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
	return engine.layers.condition_about(engine.state, source, cond, about, entry.ctx)


## The if_target_matches gate: {target: slot, query, spell: the slot holds a spell's stack id}.
func _target_matches(engine: RulesEngine, entry: StackEntry, source: GameObject, gate: Dictionary) -> bool:
	var ti := int(gate.get("target", 0))
	if ti < 0 or ti >= entry.targets.size():
		return false
	if bool(gate.get("was", false)) and entry.ctx.has("cond:" + str(gate["memo"])):
		return bool(entry.ctx["cond:" + str(gate["memo"])]) != bool(gate.get("negate", false))
	var obj: GameObject = null
	if bool(gate.get("spell", false)) and engine.state.stack is MagicStack:
		for pending in (engine.state.stack as MagicStack).entries:
			if (pending as StackEntry).stack_id == int(entry.targets[ti]):
				obj = engine.state.objects.get((pending as StackEntry).object_id)
	else:
		obj = engine.state.objects.get(int(entry.targets[ti]))
	if obj == null:
		## (a player isn't a creature or planeswalker: "It deals X plus 1 damage instead if that target is a creature or planeswalker")
		return bool(gate.get("negate", false)) and TargetingManager.decode_player(int(entry.targets[ti])) >= 0
	## (~ may have been sacrificed for it: what was chosen for it still counts, CR 608.2h)
	var by: GameObject = source if source != null else engine.as_it_left(entry.source_id).get("old")
	var hit := Query._matches(obj, by if by != null else obj, gate.get("query", {}) as Dictionary)
	if gate.has("memo"):
		var key := "cond:" + str(gate["memo"])
		if not entry.ctx.has(key):
			entry.ctx[key] = hit
		hit = bool(entry.ctx[key])
	## (negate: "deals 2 damage ... If that creature is white or blue, ~ deals 4 damage to it instead" - the first damage)
	return not hit if bool(gate.get("negate", false)) else hit


## True when `attacker` is attacking a player whose life total is the highest (ties count), CR 702.105a.
func defender_has_most_life(engine: RulesEngine, attacker: GameObject) -> bool:
	if attacker == null:
		return false
	var d := RulesEngine.AttackTargets.player_of(engine, attacker.object_id)
	if d < 0 or d >= engine.state.players.size():
		return false
	var life := engine.state.players[d].life
	for p in engine.state.players:
		if not p.lost and p.life > life:
			return false
	return true


## "If a Dinosaur is dealt damage this way": the creature that set the trigger off has that subtype.
func _trigger_object_has_subtype(engine: RulesEngine, entry: StackEntry, subtype: String) -> bool:
	var o: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
	if o == null or o.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return false
	return engine.layers.has_subtype(engine.state, o, subtype)


func _kicked_count(entry: StackEntry, source: GameObject) -> int:
	if entry.ctx.has("kicked"):
		return int(entry.ctx["kicked"])
	return source.kicked if source != null else 0


func _opponent_damaged(engine: RulesEngine, entry: StackEntry) -> bool:
	for p in engine.state.players:
		if p.player_id != entry.controller_id and p.damaged_this_turn:
			return true
	return false


## What is being carried out, the outermost first: one instruction moves everything it moves at the same time (GameState.move_group), what
## these do comes one after the other.
const ONE_BY_ONE := ["MODAL", "MAY", "CHOOSE", "PAY_OPTIONAL", "ROLL_DIE"]
var _doing: Array[String] = []


## Whether an effect of this kind is being carried out right now (around the one that asks).
func doing_now(kind: String) -> bool:
	return _doing.has(kind)


## Asks where each card of GameState.diverted goes; false while a question is open.
func settle_diverted(engine: RulesEngine, entry: StackEntry) -> bool:
	for row in engine.state.diverted.duplicate():
		var card: GameObject = engine.state.objects.get(int(row["id"]))
		if card != null and card.zone == EngineEnums.ZoneId.GRAVEYARD:
			var ans := _ask_yes_no(engine, entry, int(row["pid"]), "divert_%d" % card.object_id, "Put %s on top of %s library instead of into the graveyard?" % [
				_name_of(engine, card.object_id), "your" if card.owner_id == int(row["pid"]) else "its owner's"], [card.object_id])
			if ans.s == "paused":
				return false
			if ans.s == "picked" and bool(ans.value):
				engine.state.zones.on_top_instead(row)
		engine.state.diverted.erase(row)
	return true


func _apply(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if not engine.state.diverted.is_empty() and str(fx.kind) != "DIVERT" and entry.stack_id > 0 and engine.state.stack is MagicStack \
			and (engine.state.stack as MagicStack).top() == entry and not settle_diverted(engine, entry):
		return
	if not engine.state.martyrs.is_empty() and not Gannet.martyrs_ready(self, engine, entry, fx):
		return
	if _doing.all(func(k: String) -> bool: return k in ONE_BY_ONE):
		engine.state.move_group += 1
	_doing.append(str(fx.kind))
	## (Opposition Agent)
	var looks := RulesEngine.Puppets.SEARCHES.has(str(fx.kind)) and not fx.params.has("whose") and not fx.params.has("as_player") and not fx.params.has("about_player") \
		and RulesEngine.Puppets.search_begins(engine, _acting_player(entry, fx))
	if not SwiftEffects.before(self, engine, entry, source, fx):
		_carry_out(engine, entry, source, fx)
		engine.state.token_swap = {}
	if looks:
		RulesEngine.Puppets.search_ends(engine)
	_doing.pop_back()


func _carry_out(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if fx.params.has("as_player") or fx.params.has("about_player"):
		SeatEffects.one(self, engine, entry, source, fx)
		return
	fx = _numbers_now(engine, entry, source, fx)
	## "... onto the battlefield face down": whatever enters because of it is face down (CR 708.2)
	if fx.params.has("enters_down") and engine.state.entering_down.is_empty():
		engine.state.entering_down = {"type_line": "Creature", "p": 2, "t": 2} if (fx.params["enters_down"] as Dictionary).is_empty() else fx.params["enters_down"]
		_apply(engine, entry, source, fx)
		engine.state.entering_down = {}
		return
	## "... onto the battlefield attached to that creature": what it does, with that said to whatever enters
	if fx.params.has("onto") and engine.state.entering_host == 0 and engine.state.entering_among.is_empty():
		AttachEffects.say_where(self, engine, entry, source, fx.params["onto"])
		_apply(engine, entry, source, fx)
		engine.state.entering_host = 0
		engine.state.entering_among = {}
		return
	match str(fx.kind):
		## "Whenever you cast a creature spell, that creature enters with an additional +1/+1 counter on it."
		"ENTER_WITH":
			var on_its_way: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			var with_n := _value(engine, entry, source, fx.params.get("n", 1))
			if on_its_way != null and on_its_way.zone == EngineEnums.ZoneId.STACK and with_n > 0:
				(on_its_way.marks.get_or_add("enter_with", []) as Array).append({"name": str(fx.params.get("name", "+1/+1")), "n": with_n})
		## 'Whenever you cast a Dragon creature spell from your graveyard, it gains "When ~ dies, exile it."': the permanent it becomes has it
		"SPELL_RIDER":
			var riding: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			if riding != null and riding.zone == EngineEnums.ZoneId.STACK:
				(riding.marks.get_or_add("zone_riders", []) as Array).append(fx.params["rider"])
		"AS_PLAYERS":
			SeatEffects.run(self, engine, entry, source, fx)
		"SEARCH":
			SearchEffects.run(self, engine, entry, source, fx)
		"SEEK":
			SeekEffects.run(self, engine, entry, source, fx)
		"PERMIT", "CAST_EXILED", "EXILED_REST", "EXILE_UNTIL", "PICK_EXILED", "COPY_CARD", "SUSPEND_CARD", "EXILE_FROM", "LOOK_AT", "PROCESS":
			PlayEffects.run(self, engine, entry, source, fx)
		"CHOOSE_NAME", "NAME_CARD":
			NameEffects.run(self, engine, entry, source, fx)
		"SPLIT_AMONG":
			TargetingManager.TargetGroups.split(self, engine, entry, source, fx)
		## A sentence of the card the reader could not turn into an effect: the rest of the spell still happens.
		"NOTE_UNREAD":
			_note(engine, entry.controller_id, "Not coded yet: \"%s\" - apply it by hand." % str(fx.params.get("text", "")))
		"DRAW":
			var n := _value(engine, entry, source, fx.params.get("n", 1))
			for pid in _players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
				if not _draw_cards(engine, entry, int(pid), n):
					return
		"CREATE_TOKEN":
			_create_tokens(engine, entry, source, fx)
		"MOVE_ZONE":
			_move_zone(engine, entry, fx)
		"EXILE_UNTIL_LEAVES":
			_exile_until_leaves(engine, entry, source, fx)
		"COUNTER_SPELL":
			_counter_spell(engine, entry, fx)
		"ADD_MANA":
			var mana_text := str(fx.params.get("mana", ""))
			if mana_text.begins_with("{PAID_"):
				mana_text = HemEffects.NookEffects.BrimEffects.CrestEffects.DuneEffects.MireEffects.LarkEffects.paid_mana(engine, entry, mana_text)
			if mana_text.contains("CHOSEN"):
				mana_text = mana_text.replace("{CHOSEN}", "{%s}" % source.chosen_color if source != null and source.chosen_color != "" else "")
			if mana_text.contains("{OWN_"):
				mana_text = engine.own_marks(mana_text, entry.controller_id, _ref(entry, source))
			## "Add {R} for each tapped land your opponents control": one mana per match.
			if fx.params.get("per_query") is Dictionary:
				mana_text = mana_text.repeat(Query.count_objects(engine.state, source, fx.params["per_query"] as Dictionary))
			## "Add two mana of any one color.": the one color, that many times (none for X = 0).
			## "Add X mana in any combination of {B} and/or {R}": each of them any of those colors.
			if fx.params.has("times"):
				mana_text = mana_text.repeat(maxi(0, _value(engine, entry, source, fx.params["times"])))
			var same_n := _value(engine, entry, source, fx.params.get("same_times", 1))
			## "Target player adds {C}."
			if fx.params.has("who"):
				var makers := _players_for(engine, entry, str(fx.params["who"]))
				var hues_by := {}
				for asked_pid in makers:
					hues_by[asked_pid] = _hues(engine, entry, int(asked_pid), mana_text)
					if hues_by[asked_pid] == null:
						return
				for mana_pid in makers:
					engine.color_wish = hues_by[mana_pid]
					var theirs := engine.resolve_mana(int(mana_pid), ManaCost.parse(mana_text))
					engine.color_wish = []
					var their_pool: ManaPool = engine.mana.pool(int(mana_pid))
					for _tx in same_n:
						## ("Target player adds that much {C}. This mana can't be spent to cast nonartifact spells.")
						if fx.params.get("spend_only") is Dictionary and their_pool != null:
							their_pool.spend_ok = engine.pool_spend_ok
							their_pool.add_restricted(theirs, fx.params["spend_only"] as Dictionary, source.object_id if source != null else 0, engine.mana_maker(source)["kinds"])
						else:
							engine.mana.add(int(mana_pid), theirs, engine.is_snow(source), engine.mana_maker(source))
				return
			if same_n > 0 and mana_text != "":
				var hues: Variant = _hues(engine, entry, entry.controller_id, mana_text)
				if hues == null:
					return
				engine.color_wish = hues
				var produced := engine.resolve_mana(entry.controller_id, ManaCost.parse(mana_text))
				engine.color_wish = []
				## "Spend this mana only to cast Dragon spells." (CR 106.6): the mana goes into the pool marked with what it may pay for.
				if fx.params.get("spend_only") is Dictionary:
					var rpool: ManaPool = engine.mana.pool(entry.controller_id)
					if rpool != null:
						rpool.spend_ok = engine.pool_spend_ok
						for _rx in same_n:
							rpool.add_restricted(produced, fx.params["spend_only"] as Dictionary, source.object_id if source != null else 0, engine.mana_maker(source)["kinds"])
					return
				for _sx in same_n:
					engine.mana.add(entry.controller_id, produced, engine.is_snow(source), engine.mana_maker(source))
				## "Until end of combat, you don't lose this mana as steps end." (red mana: ManaManager.on_step_end)
				if bool(fx.params.get("keep_combat", false)):
					engine.state.combat_mana[entry.controller_id] = int(engine.state.combat_mana.get(entry.controller_id, 0)) + int(produced.r) * same_n
				## "Until end of turn, you don't lose this mana as steps and phases end." (Colossal Plow; ManaManager.on_step_end)
				if bool(fx.params.get("keep_turn", false)):
					var kept: Dictionary = engine.state.turn_mana.get(entry.controller_id, {})
					for ck in ["w", "u", "b", "r", "g", "colorless"]:
						var add_n := int(produced.get(ck)) * same_n + (int(produced.generic) * same_n if ck == "colorless" else 0)
						if add_n > 0:
							kept[ck] = int(kept.get(ck, 0)) + add_n
					engine.state.turn_mana[entry.controller_id] = kept
		"DEAL_DAMAGE":
			_deal_damage(engine, entry, source, fx)
		"DEAL_DAMAGE_EACH":
			_deal_damage_each(engine, entry, source, fx)
		"DAMAGE_DIVIDED":
			_damage_divided(engine, entry, source, fx)
		"LOSE_LIFE":
			_lose_life(engine, entry, fx)
		"TAP":
			_set_tapped(engine, entry, fx, true)
		"UNTAP":
			_set_tapped(engine, entry, fx, false)
		"UNTAP_EACH":
			for obj in _each(engine, entry, source, fx.params.get("query", {})):
				engine.untap(obj)
		"UNTAP_CHOICE":
			_untap_choice(engine, entry, fx)
		"REORDER_TOP":
			_reorder_top(engine, entry, source, fx)
		"COPY_ENTRY":
			StackEffects.copy_it(self, engine, entry, source, fx.params)
		"RETARGET":
			StackEffects.retarget(self, engine, entry, source, fx.params)
		"TAKE_SPELL":
			StackEffects.take(engine, entry, fx.params)
		"TAKE_OFF":
			StackEffects.take_off(self, engine, entry, fx.params)
		"COUNTERED_SOURCE":
			StackEffects.countered_source(engine, entry, fx.params, self, source)
		"SOLVE":
			## A Case becomes solved for as long as it stays on the battlefield (CR 719.3b)
			if source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD and not source.marks.has("solved"):
				source.marks["solved"] = true
				Events.did(engine, entry.controller_id, "case")
		"GOES_INSTEAD":
			if fx.params.has("rule"):
				## (whoever controlled the spell or ability, whatever becomes of its source)
				var from_it := GameObject.new()
				from_it.object_id = entry.source_id
				from_it.controller_id = entry.controller_id
				from_it.definition = source.definition if source != null else null
				engine.state.goes_instead.append({"rule": fx.params["rule"], "src": from_it, "turn": engine.state.turn_number})
			else:
				for gio in _affected(engine, entry, source, fx):
					if str(fx.params["mark"]) == "DIES":
						(gio as GameObject).marks["exile if it would die"] = true
					elif str(fx.params["mark"]) == "LEAVES_TURN":
						(gio as GameObject).marks["exile_if_leaves_turn"] = engine.state.turn_number
					else:
						(gio as GameObject).marks["exile if it would leave"] = true
		"EXILE_IF_DIES":
			var edx := int(fx.params.get("target", 0))
			if edx >= 0 and edx < entry.targets.size():
				var edo: GameObject = engine.state.objects.get(int(entry.targets[edx]))
				if edo != null and edo.zone == EngineEnums.ZoneId.BATTLEFIELD:
					edo.marks["exile_if_dies_turn"] = engine.state.turn_number
		"EXTRA_TURN":
			## "Take an extra turn after this one" (CR 500.7): the most recent extra turn is taken first.
			## ("Target player takes an extra turn after this one.": that player)
			var et_pids: Array = [entry.controller_id] if not fx.params.has("who") else _players_for(engine, entry, str(fx.params["who"]))
			for et_pid in et_pids:
				for _t in int(fx.params.get("n", 1)):
					engine.state.extra_turns.insert(0, {"pid": int(et_pid), "lose": bool(fx.params.get("lose", false)), "skip": fx.params.get("skip", []), "marks": fx.params.get("marks", [])})
		"PILES":
			## Fact or Fiction: reveal the top N; an opponent splits them into two piles (the game balances them by card value); the
			## caster takes one pile into hand and the other goes to the graveyard (or the bottom).
			var pplayer := entry.controller_id
			var plib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pplayer)
			if plib == null or plib.object_ids.is_empty():
				return
			var ptop: Array = []
			for pi in mini(int(fx.params.get("n", 5)), plib.object_ids.size()):
				ptop.append(int(plib.object_ids[pi]))
			var worth := func(oid: int) -> int:
				var po: GameObject = engine.state.objects.get(oid)
				return ((po.definition as CardDefinition).cmc + 1) if po != null and po.definition is CardDefinition else 1
			var ordered := ptop.duplicate()
			ordered.sort_custom(func(x: int, y: int) -> bool: return worth.call(x) > worth.call(y))
			var pile_a: Array = []
			var pile_b: Array = []
			var va := 0
			var vb := 0
			for pid2 in ordered:
				if va <= vb:
					pile_a.append(pid2)
					va += int(worth.call(pid2))
				else:
					pile_b.append(pid2)
					vb += int(worth.call(pid2))
			var names_a: Array = []
			for oa in pile_a:
				names_a.append(_name_of(engine, int(oa)))
			var names_b: Array = []
			for ob in pile_b:
				names_b.append(_name_of(engine, int(ob)))
			var pans := _ask(engine, entry, pplayer, "piles", "Your opponent split the cards into two piles. Which pile goes to your hand?",
				[{"value": "A", "label": "Pile A: " + (", ".join(PackedStringArray(names_a)) if not names_a.is_empty() else "(empty)")},
				 {"value": "B", "label": "Pile B: " + (", ".join(PackedStringArray(names_b)) if not names_b.is_empty() else "(empty)")}])
			if pans.s == "paused":
				return
			var take_a2 := (str(pans.value) == "A") if pans.s == "picked" else va >= vb
			var keep: Array = pile_a if take_a2 else pile_b
			var toss: Array = pile_b if take_a2 else pile_a
			for ko in keep:
				engine.state.zones.move(int(ko), EngineEnums.ZoneId.HAND, pplayer)
			for to_ in toss:
				if str(fx.params.get("rest", "GRAVEYARD")) == "BOTTOM":
					engine.put_library_bottom(int(to_), pplayer)
				else:
					engine.state.zones.move(int(to_), EngineEnums.ZoneId.GRAVEYARD, pplayer)
		"EXILE_BY_PARITY":
			## Extinction Event: choose odd or even, then exile each creature with a mana value of that kind.
			var pans := _ask(engine, entry, entry.controller_id, "parity", "Choose odd or even: exile each creature with that mana value.",
				[{"value": "odd", "label": "Odd"}, {"value": "even", "label": "Even"}])
			if pans.s == "paused":
				return
			var odd_total := 0
			var even_total := 0
			var all_creatures := _each(engine, entry, source, {"type": "creature"})
			for pc in all_creatures:
				var pcd := (pc as GameObject).definition as CardDefinition
				var sign_v := -1 if (pc as GameObject).controller_id == entry.controller_id else 1
				if pcd.cmc % 2 == 1:
					odd_total += sign_v
				else:
					even_total += sign_v
			var take_odd := (str(pans.value) == "odd") if pans.s == "picked" else odd_total >= even_total
			for pc2 in all_creatures:
				var pcd2 := (pc2 as GameObject).definition as CardDefinition
				if (pcd2.cmc % 2 == 1) == take_odd:
					engine.state.zones.move((pc2 as GameObject).object_id, EngineEnums.ZoneId.EXILE, (pc2 as GameObject).owner_id)
		"END_TURN":
			## Exile every other spell and ability on the stack, then end the turn once this resolves (CR 723.1).
			if bool(fx.params.get("combat", false)) and not engine.state.step in TurnRules.COMBAT_STEPS:
				return
			var stk := engine.state.stack as MagicStack
			for other in stk.entries.duplicate():
				var oe := other as StackEntry
				if oe == null or oe.stack_id == entry.stack_id:
					continue
				if oe.kind == StackEntry.Kind.SPELL and engine.state.objects.has(oe.object_id):
					engine.state.zones.move(oe.object_id, EngineEnums.ZoneId.EXILE, (engine.state.objects[oe.object_id] as GameObject).owner_id)
				stk.remove_by_stack_id(oe.stack_id)
			entry.ctx["exile_self"] = true
			## ("End the combat phase", CR 723.2)
			if bool(fx.params.get("combat", false)):
				engine.state.end_combat_requested = true
			else:
				engine.state.end_turn_requested = true
		"GET_ENERGY":
			## "You get {E}{E}" (CR 107.14).
			engine.get_energy(entry.controller_id, _value(engine, entry, source, fx.params.get("n", 1)))
		"BECOME_CREATURE":
			_become_creature(engine, entry, source, fx)
		"COMMANDER_TO_HAND":
			## Command Beacon: "Put your commander into your hand from the command zone."
			var cz: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.COMMAND, entry.controller_id)
			if cz != null:
				for coid in cz.object_ids.duplicate():
					engine.state.zones.move(int(coid), EngineEnums.ZoneId.HAND, entry.controller_id)
		"COMMANDERS_TO_COMMAND":
			## Leadership Vacuum: the target player's commanders go from the battlefield to the command zone.
			for cpid in _players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
				for cobj in _each(engine, entry, source, {"controller_id": int(cpid), "commander": true}):
					engine.state.zones.move((cobj as GameObject).object_id, EngineEnums.ZoneId.COMMAND, (cobj as GameObject).owner_id)
		"SELF_TO_LIBRARY":
			## "Put it into your library third from the top." (Enigma Sphinx)
			## (a spell goes there as it finishes resolving: MagicStack)
			if entry.kind == StackEntry.Kind.SPELL:
				entry.ctx["place_self"] = maxi(1, int(fx.params.get("from_top", 1)))
			if source != null and not source.is_token and (source.zone == EngineEnums.ZoneId.GRAVEYARD or source.zone == EngineEnums.ZoneId.BATTLEFIELD):
				var back: GameObject = engine.state.zones.move(source.object_id, EngineEnums.ZoneId.LIBRARY, source.owner_id)
				var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, source.owner_id)
				if back != null and lib != null and lib.object_ids.has(back.object_id):
					lib.object_ids.erase(back.object_id)
					lib.object_ids.insert(mini(maxi(0, int(fx.params.get("from_top", 1)) - 1), lib.object_ids.size()), back.object_id)
		"SELF_TO_LIBRARY_SHUFFLE":
			## "Shuffle it into its owner's library." (Dread, Worldspine Wurm-style): from the graveyard or the battlefield.
			## ("{2}{R}{G}, Discard ~: ... Shuffle ~ into your library from your graveyard": the card it became, CR 400.7j)
			if source == null or source.zone == EngineEnums.ZoneId.HAND:
				for gid in engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, entry.controller_id).object_ids:
					var gone: GameObject = engine.state.objects.get(gid)
					if gone != null and gone.linked_from == entry.source_id:
						source = gone
			if source != null:
				entry.ctx["source_owner"] = source.owner_id
			if source != null and not source.is_token and (source.zone == EngineEnums.ZoneId.GRAVEYARD or source.zone == EngineEnums.ZoneId.BATTLEFIELD):
				engine.state.zones.move(source.object_id, EngineEnums.ZoneId.LIBRARY, source.owner_id)
				engine.shuffle_library(source.owner_id)
		"REMOVE_FROM_COMBAT":
			## Reconnaissance: "Remove target attacking creature you control from combat and untap it."
			var ridx := int(fx.params.get("target", 0))
			## (Gustcloak Runner: the source itself)
			var rself := str(fx.params.get("target", "")) == "SELF"
			## ("When ~ enters, remove enchanted creature from combat.")
			var rhost: Array = _affected(engine, entry, source, fx) if bool(fx.params.get("attached", false)) else []
			## ("Whenever a creature you control becomes blocked, you may untap it and remove it from combat.")
			if bool(fx.params.get("trigger_object", false)) and engine.state.objects.has(int(entry.ctx.get("object_id", 0))):
				rhost = [engine.state.objects[int(entry.ctx["object_id"])]]
			if (rself or not rhost.is_empty() or (not fx.params.has("attached") and ridx >= 0 and ridx < entry.targets.size())) and engine.state.combat is CombatState:
				var rid := entry.source_id if rself else ((rhost[0] as GameObject).object_id if not rhost.is_empty() else int(entry.targets[ridx]))
				if Holding.leave_combat(engine, rid) and bool(fx.params.get("untap", true)):
					var robj: GameObject = engine.state.objects.get(rid)
					if robj != null:
						engine.untap(robj)
		"CHAOS_WARP":
			_chaos_warp(engine, entry, fx)
		"WHEEL_SHUFFLE":
			## "Each player shuffles their hand and graveyard into their library, then draws seven cards." (Timetwister)
			for wp in engine.state.players.size():
				if engine.state.players[wp].lost:
					continue
				for zid in [EngineEnums.ZoneId.HAND, EngineEnums.ZoneId.GRAVEYARD]:
					var wz: Zone = engine.state.zones.get_zone(zid, wp)
					if wz == null:
						continue
					for wid in wz.object_ids.duplicate():
						engine.state.zones.move(int(wid), EngineEnums.ZoneId.LIBRARY, wp)
				engine.shuffle_library(wp)
			var wn := int(fx.params.get("n", 7))
			for wp2 in engine.state.players.size():
				if not engine.state.players[wp2].lost:
					for _d in wn:
						engine.draw_card(wp2)
		"TOP_OR_BOTTOM":
			## "Target creature's owner puts it on their choice of the top or bottom of their library." (the owner chooses)
			var tbi := int(fx.params.get("target", 0))
			var tbo: GameObject = engine.state.objects.get(int(entry.targets[tbi])) if tbi >= 0 and tbi < entry.targets.size() else null
			if tbo != null and tbo.zone == EngineEnums.ZoneId.BATTLEFIELD:
				var owner := tbo.owner_id
				var tba := _ask(engine, entry, owner, "top_or_bottom", "Put %s on the top or the bottom of your library?" % _name_of(engine, tbo.object_id),
					[{"value": "TOP", "label": "Top"}, {"value": "BOTTOM", "label": "Bottom"}])
				if tba.s == "paused":
					return
				## (a bot owner sends it to the bottom, where it is furthest from its hand)
				var where := str(tba.value) if tba.s == "picked" else "BOTTOM"
				var back: GameObject = engine.state.zones.move(tbo.object_id, EngineEnums.ZoneId.LIBRARY, owner)
				if back != null and where == "BOTTOM":
					var blib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, owner)
					blib.object_ids.erase(back.object_id)
					blib.object_ids.append(back.object_id)
		"MARK_TURN":
			## A mark that lasts this turn (its value is the turn number): "can attack this turn as though it didn't have defender".
			if fx.params.get("each") is Dictionary:
				for mo in _each(engine, entry, source, fx.params["each"]):
					(mo as GameObject).marks[str(fx.params.get("mark", ""))] = engine.state.turn_number
			var mobj: GameObject = source if bool(fx.params.get("self", false)) else null
			var midx := int(fx.params.get("target", -1))
			if mobj == null and midx >= 0 and midx < entry.targets.size():
				mobj = engine.state.objects.get(int(entry.targets[midx]))
			if mobj != null and mobj.zone == EngineEnums.ZoneId.BATTLEFIELD:
				mobj.marks[str(fx.params.get("mark", ""))] = engine.state.turn_number
				mobj.marks[str(fx.params.get("mark", "")) + " by"] = entry.controller_id
		"CANT_BLOCK_SOURCE":
			## "Target creature can't block ~ this turn." (the source, as it is now)
			var cbidx := int(fx.params.get("target", 0))
			var cbobj: GameObject = engine.state.objects.get(int(entry.targets[cbidx])) if cbidx >= 0 and cbidx < entry.targets.size() else null
			if cbobj != null and source != null and cbobj.zone == EngineEnums.ZoneId.BATTLEFIELD:
				if int(cbobj.marks.get("cant_block_turn", -1)) != engine.state.turn_number:
					cbobj.marks["cant_block_ids"] = []
				cbobj.marks["cant_block_turn"] = engine.state.turn_number
				(cbobj.marks["cant_block_ids"] as Array).append(source.object_id)
		"MUST_BLOCK":
			## "Target creature blocks ~ this turn if able." / "... blocks this turn if able." (a blocking requirement, CR 509.1c)
			var mbidx := int(fx.params.get("target", 0))
			var mbobj: GameObject = engine.state.objects.get(int(entry.targets[mbidx])) if mbidx >= 0 and mbidx < entry.targets.size() else null
			if mbobj != null and mbobj.zone == EngineEnums.ZoneId.BATTLEFIELD:
				mbobj.marks["must_block_turn"] = engine.state.turn_number
				mbobj.marks["must_block_id"] = source.object_id if bool(fx.params.get("source_only", false)) and source != null else 0
				if fx.params.has("of") and int(fx.params["of"]) < entry.targets.size():
					mbobj.marks["must_block_id"] = int(entry.targets[int(fx.params["of"])])
				if bool(fx.params.get("by_event", false)):
					mbobj.marks["must_block_id"] = int(entry.ctx.get("object_id", 0))
				mbobj.marks.erase("must_block_in")
				if bool(fx.params.get("this_combat", false)) and engine.state.combat is CombatState:
					mbobj.marks["must_block_in"] = (engine.state.combat as CombatState).get_instance_id()
		"COPY_TARGET_SPELL":
			## "Copy target instant or sorcery spell." (CR 707.10): copies of the targeted spell, controlled by this ability's controller.
			var csidx := int(fx.params.get("target", 0))
			if csidx >= 0 and csidx < entry.targets.size() and engine.state.stack is MagicStack:
				for se in (engine.state.stack as MagicStack).entries:
					if (se as StackEntry).stack_id == int(entry.targets[csidx]) and (se as StackEntry).kind == StackEntry.Kind.SPELL:
						for _c in maxi(1, int(fx.params.get("n", 1))):
							PreconEffects.copy_spell(engine, se as StackEntry, entry.controller_id, bool(fx.params.get("same_targets", false)))
						break
		"DAMAGE_ITSELF":
			## "Target creature deals damage to itself equal to its power." (the creature is the source of that damage)
			var diidx := int(fx.params.get("target", 0))
			var diobj: GameObject = engine.state.objects.get(int(entry.targets[diidx])) if diidx >= 0 and diidx < entry.targets.size() else null
			if diobj != null and diobj.zone == EngineEnums.ZoneId.BATTLEFIELD:
				var di_times := 2 if fx.params.get("twice_if") is Dictionary and Query._matches(diobj, diobj, fx.params["twice_if"]) else 1
				engine.damage_object(diobj, diobj, maxi(0, engine.power_of(diobj)) * di_times)
				if engine.sba != null:
					engine.sba.check(engine)
		"MARK_COMBAT_PARTNER":
			## The creature this one blocks or is blocked by gets a mark ("destroy that creature at end of combat").
			var partners: Array = []
			if bool(fx.params.get("trigger_object", false)):
				partners.append(int(entry.ctx.get("object_id", 0)))
			elif entry.ctx.has("attacker_id"):
				partners.append(int(entry.ctx["attacker_id"]))
			for bid in entry.ctx.get("blocker_ids", []):
				partners.append(int(bid))
			for pid3 in partners:
				var po3: GameObject = engine.state.objects.get(pid3)
				if po3 != null and po3.zone == EngineEnums.ZoneId.BATTLEFIELD and (source == null or po3.object_id != source.object_id):
					po3.marks[str(fx.params.get("mark", ""))] = true
		"SWITCH_PT":
			## "Switch target creature's power and toughness until end of turn." (CR 613.4d, applied by LayerManager.snapshot)
			for sw in _affected(engine, entry, source, fx):
				var swobj: GameObject = sw
				if int(swobj.marks.get("pt_switch_turn", -1)) != engine.state.turn_number:
					swobj.marks["pt_switches"] = 0
				swobj.marks["pt_switch_turn"] = engine.state.turn_number
				swobj.marks["pt_switches"] = int(swobj.marks.get("pt_switches", 0)) + 1
			if engine.sba != null:
				engine.sba.check(engine)
		"FREEZE":
			## "It doesn't untap during its controller's next untap step": the mark is spent by that untap step (TurnManager._untap).
			## "Creatures you control don't untap during your next untap step.": each of them.
			var held_ref: Dictionary = fx.params if ["target", "trigger_object", "self", "attached", "moved", "created", "targets_from"].any(func(k) -> bool: return fx.params.has(k)) else {"target": 0}
			var held_ids: Array = _each(engine, entry, source, fx.params["each"]).map(func(fe) -> int: return (fe as GameObject).object_id) if fx.params.has("each") \
				else AttachEffects.meant(self, engine, entry, source, held_ref)
			for fid in held_ids:
				var fobj: GameObject = engine.state.objects.get(int(fid))
				if fobj == null or fobj.zone != EngineEnums.ZoneId.BATTLEFIELD:
					continue
				if bool(fx.params.get("while_source", false)):
					## "... for as long as you control ~": held by TurnManager._untap while the source stays yours.
					if source != null:
						fobj.marks["frozen_while"] = Lasting.start(engine, entry, {"while": "CONTROL_TAPPED" if bool(fx.params.get("while_tapped", false)) else "CONTROL"})
				elif fx.params.get("duration") is Dictionary:
					fobj.marks["frozen_while"] = Lasting.start(engine, entry, fx.params["duration"])
				else:
					## ("... during its controller's next two untap steps")
					fobj.marks["frozen"] = int(fx.params.get("n", 1))
		"NO_SEARCH":
			for nsp in _players_for(engine, entry, str(fx.params.get("who", "EACH_PLAYER"))):
				engine.state.players[int(nsp)].no_search_turn = engine.state.turn_number
		"ZONE_PLAY":
			KeywordRules.OwnCasts.ZoneCasts.lend(self, engine, entry, fx.params)
		"COST_NOW":
			RulesEngine.CostChanges.start(self, engine, entry, source, fx.params)
		"DRAW_RULE":
			DrawRules.make(self, engine, entry, fx.params)
		"SKIP":
			TurnRules.skip(self, engine, entry, source, fx.params)
		"ATTACK_NEXT":
			for anid in AttachEffects.meant(self, engine, entry, source, fx.params):
				if engine.state.objects.has(int(anid)):
					(engine.state.objects[int(anid)] as GameObject).marks["attack_next"] = true
		"HOLD_TAPPED":
			TurnRules.hold(self, engine, entry, fx.params)
		"UNTAP_PICK":
			TurnRules.pick(self, engine, entry, fx)
		"SELF_TO_HAND":
			## "When ~ dies, return it to its owner's hand." / "return ~ to its owner's hand": from the graveyard or the battlefield.
			if source != null and not source.is_token and (source.zone == EngineEnums.ZoneId.GRAVEYARD or source.zone == EngineEnums.ZoneId.BATTLEFIELD):
				engine.state.zones.move(source.object_id, EngineEnums.ZoneId.HAND, source.owner_id)
				if engine.sba != null:
					engine.sba.check(engine)
		"TAP_EACH":
			for obj in _each(engine, entry, source, fx.params.get("query", {})):
				if fx.params.has("tally") and not obj.tapped:
					(entry.ctx.get_or_add("tally_" + str(fx.params["tally"]), []) as Array).append(obj)
				obj.tapped = true
		"SET_CHARACTERISTICS":
			_set_characteristics(engine, entry, source, fx)
		"EXILE_TOP":
			_exile_top(engine, entry, fx)
		"PUT_COUNTER":
			_put_counter(engine, entry, source, fx)
		"GAIN_LIFE":
			_gain_life(engine, entry, source, fx)
		"DESTROY":
			_destroy(engine, entry, fx)
		"DESTROY_ALL":
			_destroy_all(engine, entry, source, fx)
		"PUMP":
			## ("~ attacks that player this combat if able", "can't be blocked by creatures that player controls": which player that is)
			if fx.params.has("seat_of"):
				var about_them := _players_for(engine, entry, str(fx.params["seat_of"]))
				if about_them.is_empty():
					return
				var named := AbilityEffect.new()
				named.kind = fx.kind
				named.params = fx.params.duplicate()
				named.params.erase("seat_of")
				named.params["keywords"] = (fx.params.get("keywords", []) as Array).map(func(k: Variant) -> String:
					return str(k).replace(" that player controls", " seat %d controls" % int(about_them[0])).replace("Must attack that player", "Must attack seat %d" % int(about_them[0])))
				fx = named
			_pump(engine, entry, source, fx)
		"SEARCH_LIBRARY":
			_search_library(engine, entry, source, fx)
		"SCRY":
			_scry(engine, entry, fx)
		"FIGHT":
			_fight(engine, entry, source, fx)
		"ATTACH", "UNATTACH", "BECOME_AURA", "RAISE_HOST":
			AttachEffects.run(self, engine, entry, source, fx)
		"CHOOSE_TYPE":
			_choose_type(engine, entry, source, fx)
		"RETURN_FROM_GRAVEYARD":
			_return_from_graveyard(engine, entry, fx)
		"DISCOVER":
			_discover(engine, entry, source, fx)
		"HIDEAWAY":
			_hideaway(engine, entry, source, fx)
		"PLAY_HIDDEN":
			_play_hidden(engine, entry, source, fx)
		"MILL":
			_mill(engine, entry, fx)
		"TAKE_CARDS":
			CardEffects.take_cards(self, engine, entry, source, fx)
		"RETURN_MOVED":
			CardEffects.return_moved(engine, entry, source, fx)
		"LATER":
			CardEffects.later(self, engine, entry, source, fx)
		"RAD":
			for rdp in _players_for(engine, entry, str(fx.params.get("who", "YOU"))):
				engine.give_player_counters(int(rdp), "rad", _value(engine, entry, source, fx.params.get("n", 1)), entry.controller_id)
		"RAD_TURN":
			## Rad counters (CR 728.1): mill that many; for each nonland card milled this way, lose 1 life and one rad counter.
			var glow := engine.state.players[entry.controller_id].rad
			var rmill := AbilityEffect.new()
			rmill.kind = &"MILL"
			rmill.params = {"n": glow, "who": "CONTROLLER"}
			_mill(engine, entry, rmill)
			var hurt := (entry.ctx.get("milled_cards", []) as Array).filter(func(mc) -> bool: return not engine._is_land(mc)).size()
			if hurt > 0:
				engine.state.players[entry.controller_id].rad = maxi(0, engine.state.players[entry.controller_id].rad - hurt)
				## "You gain life rather than lose life from radiation."
				if RulesEngine.RuleWords.standing(engine.state, "rad_heals").any(func(pair: Array) -> bool: return (pair[0] as GameObject).controller_id == entry.controller_id):
					SpareEffects._do(self, engine, entry, source, "GAIN_LIFE", {"n": hurt, "who": "CONTROLLER"})
				else:
					var burn := AbilityEffect.new()
					burn.kind = &"LOSE_LIFE"
					burn.params = {"n": hurt, "who": "CONTROLLER"}
					_lose_life(engine, entry, burn)
		"DISCARD":
			_discard(engine, entry, fx)
		"SACRIFICE":
			_sacrifice(engine, entry, source, fx)
		"PROLIFERATE":
			## ("If you would proliferate, proliferate twice instead.")
			var again := 1
			for pair in OracleIr.RuleWords.standing(engine.state, "proliferates"):
				if (pair[0] as GameObject).controller_id == entry.controller_id:
					again *= int(pair[1]["proliferates"])
			for _time in again:
				_proliferate(engine, entry)
				## "Whenever you proliferate" (CR 701.34)
				if engine.triggers != null:
					engine.triggers.fire_player_event(engine, "PROLIFERATED", entry.controller_id, {})
		"COUNTER_UNLESS_PAY":
			_counter_unless_pay(engine, entry, fx)
		"DISCARD_CHOSEN":
			_discard_chosen(engine, entry, fx)
		"REVEAL_HAND":
			_reveal_hand(engine, entry, fx)
		"LOOK_TOP":
			_look_top(engine, entry, source, fx)
		"DELAY":
			_delay(engine, entry, source, fx)
		"DISCARD_TO_HAND_SIZE":
			_discard_to_hand_size(engine, entry)
		"EXTRA_LAND":
			_extra_land(engine, entry, fx)
		"SET_LIFE":
			MoreEffects.set_life(self, engine, entry, source, fx)
		"OPP_DRAW_OR_MILL":
			_opp_draw_or_mill(engine, entry, source, fx)
		"MOVE_ALL":
			_move_all(engine, entry, source, fx)
		"EXILE_GRAVEYARD":
			_exile_graveyards(engine, entry, fx)
		"DISCARD_ALT":
			_discard_alt(engine, entry, fx)
		"PUT_FROM_HAND":
			_put_from_hand(engine, entry, source, fx)
		"UNLESS_SAC":
			_unless_sacrifice(engine, entry, source, fx)
		"SHUFFLE":
			engine.shuffle_library(entry.controller_id)
		"PUT_BACK":
			_put_back(engine, entry, fx)
		"PREVENT":
			_prevent(engine, entry, source, fx)
		"GAIN_CONTROL":
			_gain_control(engine, entry, source, fx)
		"WHEN_OVER":
			_when_over(engine, entry, source, fx)
		"LOOK_TARGET_TOP":
			## You see the top card of the target player's library (a note only you see); "You may put that card into their
			## graveyard / on the bottom of their library": you're asked (the bot mills or bottoms an opponent's card, never its own).
			for lt in _players_for(engine, entry, "TARGET_%d" % int(fx.params.get("target", 0))):
				var llib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, int(lt))
				if llib == null or llib.object_ids.is_empty():
					continue
				var ltop := int(llib.object_ids[0])
				var lname := _name_of(engine, ltop)
				if not entry.choices.has("ltt_seen"):
					engine.state.log.append(EngineEnums.EventType.NOTE, entry.controller_id, {text = "Top card of %s's library: %s." % [engine.state.players[int(lt)].name, lname], private_to = entry.controller_id})
					entry.choices["ltt_seen"] = true
				var lmove := str(fx.params.get("may_move", ""))
				if lmove == "":
					continue
				var lans := _ask_yes_no(engine, entry, entry.controller_id, "ltt_move", "Put %s %s?" % [lname, "into that player's graveyard" if lmove == "GRAVEYARD" else "on the bottom of that player's library"], [ltop])
				if lans.s == "paused":
					return
				var ldo := bool(lans.value) if lans.s == "picked" else int(lt) != entry.controller_id
				if ldo:
					if lmove == "GRAVEYARD":
						engine.state.zones.move(ltop, EngineEnums.ZoneId.GRAVEYARD, int(lt))
					else:
						engine.put_library_bottom(ltop, int(lt))
		"GRAVEYARD_INTO_LIBRARY":
			## "Target player shuffles their graveyard into their library."
			var gwho := str(fx.params.get("who", "CONTROLLER"))
			var gpids: Array = [entry.controller_id] if gwho == "CONTROLLER" else _players_for(engine, entry, gwho)
			for gp in gpids:
				var ggy: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, int(gp))
				if ggy == null:
					continue
				for gid in ggy.object_ids.duplicate():
					engine.state.zones.move(int(gid), EngineEnums.ZoneId.LIBRARY, int(gp))
				engine.shuffle_library(int(gp))
		"SAME_FOR_ATTACKING_OPPONENT":
			## "Each opponent attacking that player does the same." (Curse of Opulence): the effects before this one run again with the
			## attacking player as their controller, if that's one of your opponents.
			var atk_p := int(entry.ctx.get("attacking_player", -1))
			if atk_p >= 0 and atk_p != entry.controller_id and atk_p < engine.state.players.size() and not engine.state.players[atk_p].lost:
				var saved_ctrl := entry.controller_id
				var here := entry.cursor
				entry.controller_id = atk_p
				for k in here:
					var prior: Variant = entry.effects[k]
					if prior is AbilityEffect and (prior as AbilityEffect).kind != &"SAME_FOR_ATTACKING_OPPONENT":
						_apply(engine, entry, source, prior as AbilityEffect)
				entry.controller_id = saved_ctrl
		"NEXT_SPELL_COPY":
			## "When you next cast an instant or sorcery spell this turn, copy that spell [twice]." (TriggerManager.on_spell_cast)
			var nsc := {"pid": entry.controller_id, "turn": engine.state.turn_number, "types": fx.params.get("types", ["instant", "sorcery"]),
				"times": _value(engine, entry, source, fx.params.get("times", 1)), "source_id": entry.source_id, "same_targets": bool(fx.params.get("same_targets", false))}
			if fx.params.has("mv_max"):
				nsc["mv_max"] = int(fx.params["mv_max"])
			## ("with mana value less than or equal to Loki's power": asked as the spell is cast)
			if (fx.params.get("limits", {}) as Dictionary).has("mv_max"):
				nsc["mv_limit"] = fx.params["limits"]["mv_max"]
			engine.state.next_spell_copies.append(nsc)
		"SKIP_TURN":
			engine.state.players[entry.controller_id].turns_to_skip += 1
		"SET_COLOR":
			## "Target permanent becomes white until end of turn." (Cloudchaser Kestrel): layer 5, CR 613.1e; it's those colors only.
			var sco_obj := _object_ref(engine, entry, source, fx.params.get("target", 0))
			if sco_obj != null and sco_obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
				var set_cols: Array = fx.params.get("colors", [])
				var one_color := bool(fx.params.get("same", false))
				if one_color and entry.ctx.has("group_color"):
					set_cols = [str(entry.ctx["group_color"])]
				## "... becomes the color of your choice until end of turn": asked (the bot picks a color it isn't now).
				if set_cols.is_empty() and not bool(fx.params.get("colorless", false)):
					var copts: Array = []
					for cl in ["W", "U", "B", "R", "G"]:
						copts.append({"value": cl, "label": {"W": "White", "U": "Blue", "B": "Black", "R": "Red", "G": "Green"}[cl]})
					var cans := _ask(engine, entry, entry.controller_id, "set_color", "Choose a color for %s." % _name_of(engine, sco_obj.object_id), copts)
					if cans.s == "paused":
						return
					var picked_col := str(cans.value) if cans.s == "picked" else ""
					if picked_col == "":
						for cl2 in ["W", "U", "B", "R", "G"]:
							if not sco_obj.colors_now().has(cl2):
								picked_col = cl2
								break
					set_cols = [picked_col]
					if one_color:
						entry.ctx["group_color"] = picked_col
				var tinted := ContinuousEffect.new()
				tinted.object_ids = [sco_obj.object_id]
				tinted.source_id = entry.source_id
				tinted.controller_id = entry.controller_id
				tinted.timestamp = engine.state.next_timestamp
				engine.state.next_timestamp += 1
				tinted.until_eot = bool(fx.params.get("eot", false))
				tinted.change = {"color_set": set_cols}
				engine.state.effects.append(tinted)
		"SAC_UNLESS_DISCARD":
			_sac_unless_discard(engine, entry, source, fx)
		"SAC_UNLESS_SAC":
			_sac_unless_sac(engine, entry, source, fx)
		"SAC_UNLESS_SPENT":
			## "When ~ enters, sacrifice it unless {G} was spent to cast it." (the colors of mana paid for its spell, CR 601.2h)
			var need_color := str(fx.params.get("color", ""))
			if source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD and not source.colors_spent.has(need_color):
				source.marks["sacrificed"] = true
				engine.state.zones.move(source.object_id, EngineEnums.ZoneId.GRAVEYARD, source.owner_id)
		"EXILE_FROM_HAND":
			## "Target opponent exiles a card from their hand." (Unscrupulous Agent): that player picks it (a bot gives up its least
			## useful card: a spare land, else the cheapest).
			for ep in _players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
				var ehand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, int(ep))
				if ehand == null or ehand.object_ids.is_empty():
					continue
				var eopts: Array = []
				for eid in ehand.object_ids:
					eopts.append(_card_option(engine, int(eid)))
				var eans := _ask(engine, entry, int(ep), "exile_hand_%d" % int(ep), "Exile a card from your hand.", eopts)
				if eans.s == "paused":
					return
				var epick := -1
				if eans.s == "picked":
					epick = int(eans.value)
				else:
					var ebest := 1000000
					for eid2 in ehand.object_ids:
						var ed: CardDefinition = (engine.state.objects[eid2] as GameObject).definition as CardDefinition
						var ev := (0 if ed != null and ed.is_land() else 10) + (ed.cmc if ed != null else 0)
						if ev < ebest:
							ebest = ev
							epick = int(eid2)
				if epick >= 0:
					var eg: GameObject = engine.state.zones.move(epick, EngineEnums.ZoneId.EXILE, int(ep))
					if eg != null:
						entry.ctx["last_moved"] = eg.object_id
						eg.marks["exiled_with"] = entry.source_id
		"TOP_SHARES_TYPE":
			## Kinship: look at the top card; if it shares a creature type with the source, it may be revealed (a person is asked,
			## the bot always reveals). The link says whether it was.
			var klink := str(fx.params.get("link", ""))
			if not entry.choices.has(klink):
				var klib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, entry.controller_id)
				var ktop: GameObject = engine.state.objects.get(int(klib.object_ids[0])) if klib != null and not klib.object_ids.is_empty() else null
				var shares := ktop != null and source != null and _shares_creature_type(engine, ktop, source)
				if not shares:
					entry.choices[klink] = false
				else:
					var kans := _ask_yes_no(engine, entry, entry.controller_id, klink, "Reveal %s (it shares a creature type)?" % _name_of(engine, ktop.object_id), [ktop.object_id])
					if kans.s == "paused":
						return
					entry.choices[klink] = true if kans.s == "auto" else bool(kans.value)
					if bool(entry.choices[klink]):
						_note(engine, entry.controller_id, "Revealed %s." % _name_of(engine, ktop.object_id))
		"SEARCH_LIB_GY_NAMED":
			## "You may search your library and/or graveyard for a card named Ashiok, Sculptor of Fears, reveal it, and put it into your
			## hand. If you search your library this way, shuffle." The graveyard copy is taken first (no shuffle); otherwise the
			## library is searched and shuffled. A person is asked first when it says "you may".
			var snm := str(fx.params.get("name", ""))
			var spid := entry.controller_id
			if bool(fx.params.get("may", false)):
				var sans := _ask_yes_no(engine, entry, spid, "named_search", "Search your library and/or graveyard for %s?" % snm)
				if sans.s == "paused":
					return
				if sans.s == "picked" and not bool(sans.value):
					return
			var found_id := 0
			var from_lib := false
			for zid in [EngineEnums.ZoneId.GRAVEYARD, EngineEnums.ZoneId.LIBRARY]:
				var sz: Zone = engine.state.zones.get_zone(zid, spid)
				if sz == null or found_id != 0:
					continue
				for soid in (SearchEffects.open(engine, spid, spid) if zid == EngineEnums.ZoneId.LIBRARY else sz.object_ids):
					var so: GameObject = engine.state.objects.get(soid)
					var sdef := so.definition as CardDefinition if so != null and so.definition is CardDefinition else null
					if sdef != null and (sdef.name == snm or sdef.name.split(" // ")[0] == snm):
						found_id = int(soid)
						from_lib = zid == EngineEnums.ZoneId.LIBRARY
						break
			if found_id != 0:
				_note(engine, spid, "Revealed %s." % _name_of(engine, found_id))
				engine.state.zones.move(found_id, EngineEnums.ZoneId.HAND, spid)
			## (the library was searched when the card wasn't in the graveyard)
			if from_lib or found_id == 0:
				engine.searched(spid)
				engine.shuffle_library(spid)
		"SHUFFLE_HAND_DRAW":
			## "Shuffle the cards from your hand into your library, then draw that many cards." (Whirlpool Rider)
			var sh_hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, entry.controller_id)
			if sh_hand == null:
				return
			var sh_ids: Array = sh_hand.object_ids.duplicate()
			for sh_id in sh_ids:
				engine.state.zones.move(int(sh_id), EngineEnums.ZoneId.LIBRARY, entry.controller_id)
			engine.shuffle_library(entry.controller_id)
			if not sh_ids.is_empty():
				_draw_cards(engine, entry, entry.controller_id, sh_ids.size())
		"REVEAL_TOP":
			## "Reveal the top card of your library." (CR 701.16): everyone sees it; it stays on top. What it was (mana value, power,
			## toughness) is kept for "that card's mana value", and the card for "if it's a creature card" / "put it into your hand".
			var rlib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, entry.controller_id)
			if rlib == null or rlib.object_ids.is_empty():
				entry.ctx.erase("revealed_id")
				return
			var rtop: GameObject = engine.state.objects.get(int(rlib.object_ids[0]))
			if rtop == null:
				return
			var rdef := rtop.definition as CardDefinition if rtop.definition is CardDefinition else null
			entry.ctx["revealed_id"] = rtop.object_id
			entry.ctx["revealed_mv"] = rdef.cmc if rdef != null else 0
			entry.ctx["revealed_power"] = int(rdef.power) if rdef != null and rdef.power.is_valid_int() else 0
			entry.ctx["revealed_toughness"] = int(rdef.toughness) if rdef != null and rdef.toughness.is_valid_int() else 0
			_note(engine, entry.controller_id, "Revealed %s from the top of the library." % _name_of(engine, rtop.object_id))
		"MOVE_REVEALED":
			## "Put it into your hand." after REVEAL_TOP: only if the card is still on top of the library.
			var mlib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, entry.controller_id)
			var mid := int(entry.ctx.get("revealed_id", 0))
			if mlib == null or mid == 0 or mlib.object_ids.is_empty() or int(mlib.object_ids[0]) != mid:
				return
			match str(fx.params.get("to", "HAND")):
				"HAND":
					engine.state.zones.move(mid, EngineEnums.ZoneId.HAND, entry.controller_id)
				"GRAVEYARD":
					engine.state.zones.move(mid, EngineEnums.ZoneId.GRAVEYARD, entry.controller_id)
				"BOTTOM":
					engine.put_library_bottom(mid, entry.controller_id)
				"BATTLEFIELD":
					var mob: GameObject = engine.state.zones.move(mid, EngineEnums.ZoneId.BATTLEFIELD, entry.controller_id)
					if mob != null and bool(fx.params.get("tapped", false)):
						engine.land_tapped(mob)
		"REFLEXIVE":
			## "When you do, ..." (CR 603.12): a reflexive triggered ability triggers now; it goes on the stack and resolves after this,
			## with its targets chosen as it's put there (or, for a person, as it resolves).
			var rload := IrLoader.new()
			var rabs: Array = rload.from_dict({"abilities": [fx.params.get("ability", {})]})
			if rload.errors.is_empty() and not rabs.is_empty() and engine.triggers != null:
				var rsrc: GameObject = source
				if rsrc == null:
					rsrc = GameObject.new()
					rsrc.object_id = entry.source_id
					rsrc.controller_id = entry.controller_id
					rsrc.game = weakref(engine.state)
					if engine.state.left_defs.get(entry.source_id) is CardDefinition:
						rsrc.definition = engine.state.left_defs[entry.source_id]
				## (it keeps what the parent knew, such as the card it moved: see _put_trigger)
				engine.triggers._put_trigger(engine, rsrc, rabs[0] as Ability, entry.ctx.merged({"outer_targets": entry.targets.duplicate()}, true))
		"LEND_KW":
			LentKeywords.run(engine, entry, source, fx.params)
		"BAN":
			Bans.run(engine, entry, source, fx.params)
		"HAND_LIMIT":
			for hlp in _players_for(engine, entry, str(fx.params.get("who", "YOU"))):
				var hl: Dictionary = (fx.params["limit"] as Dictionary).duplicate()
				hl.merge({"pid": int(hlp), "until": str(fx.params.get("until", "GAME")), "by": entry.controller_id, "turns": engine.state.players[entry.controller_id].turns_taken})
				engine.state.hand_limits.append(hl)
		"MARK_TURN_CARD":
			## A mark for this turn on a targeted card in any zone ("... gains flashback until end of turn").
			var mtc := int(fx.params.get("target", 0))
			var mto: GameObject = engine.state.objects.get(int(entry.targets[mtc])) if mtc >= 0 and mtc < entry.targets.size() else null
			if mto != null:
				mto.marks[str(fx.params.get("mark", ""))] = engine.state.turn_number
		"UNCOUNTERABLE":
			## "Target spell can't be countered." / "Spells you control can't be countered this turn." / "The next creature spell you cast
			## this turn can't be countered."
			if fx.params.has("target"):
				var uct := int(fx.params["target"])
				for ue in (engine.state.stack as MagicStack).entries:
					if uct < entry.targets.size() and (ue as StackEntry).stack_id == int(entry.targets[uct]):
						var uo: GameObject = engine.state.objects.get((ue as StackEntry).object_id)
						if uo != null and uo.zone == EngineEnums.ZoneId.STACK:
							uo.marks["uncounterable"] = true
			else:
				engine.state.uncounterable.append({"pid": entry.controller_id, "turn": engine.state.turn_number, "filter": fx.params.get("filter", {}),
					"next": bool(fx.params.get("next", false)), "by": fx.params.get("by")})
		"MARK_GAME_TURN":
			engine.state.turn_marks[str(fx.params.get("mark", ""))] = engine.state.turn_number
		"PHASE_OUT":
			## CR 702.26: phased out, it's treated as though it doesn't exist; it phases in during its controller's next untap step
			## (KeywordRules.on_untap). Auras and Equipment attached to it phase out with it (CR 702.26g).
			var pbf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
			for pobj in _affected(engine, entry, source, fx):
				## ("target permanent can't phase out")
				if RulesEngine.CombatRules.has(engine, pobj, "no_phase"):
					continue
				var phasing: Array = [pobj]
				for aid2 in pbf.object_ids:
					var att: GameObject = engine.state.objects.get(aid2)
					if att != null and att.attached_to == (pobj as GameObject).object_id:
						phasing.append(att)
				for ph in phasing:
					## ("Tap that creature as it phases in this way." Holding._held_out)
					var back_tapped: bool = bool(fx.params.get("taps", false)) and ph == pobj
					(ph as GameObject).phased_out = true
					pbf.object_ids.erase((ph as GameObject).object_id)
					if str(fx.params.get("held", "")) == "YOUR_NEXT_TURN":
						engine.state.held_out.append({"oid": (ph as GameObject).object_id, "seat": entry.controller_id, "made": engine.state.turn_number})
					## (TAPPED: "for as long as ~ remains tapped"; one that's untapped by now holds nothing)
					elif fx.params.has("held") and source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD and (str(fx.params["held"]) != "TAPPED" or source.tapped):
						engine.state.held_out.append({"oid": (ph as GameObject).object_id, "src": source.object_id,
							"pid": entry.controller_id if str(fx.params["held"]) == "CONTROL" else -1, "tapped": str(fx.params["held"]) == "TAPPED", "taps": back_tapped})
				for ph2 in phasing:
					engine.triggers.fire_object_event(engine, "PHASED_OUT", ph2, engine.triggers._ctx_for(engine, ph2))
		"LOSE_GAME":
			for lp in ([entry.controller_id] if str(fx.params.get("who", "YOU")) == "YOU" else _players_for(engine, entry, str(fx.params.get("who", "")))):
				if int(lp) >= 0 and int(lp) < engine.state.players.size() and not engine.state.players[int(lp)].lost and not engine.sba._cant_lose(engine.state, engine.state.players[int(lp)]):
					engine.sba.lose(engine.state, engine.state.players[int(lp)])
			if engine.sba != null:
				engine.sba.check(engine)
		"ADDITIONAL_PHASES":
			## "After this phase, there is an additional combat phase [followed by an additional main phase]." (CR 500.8): they come
			## as the phase this resolves in ends (TurnManager._queue_additional_phases).
			var ap_end := TurnRules.after(engine.state, str(fx.params.get("when", "")))
			var ap_n := _value(engine, entry, source, fx.params.get("n", 1))
			if ap_end >= 0 and ap_n > 0:
				var ap_phases: Array = []
				for _ap in ap_n:
					ap_phases.append_array(fx.params.get("phases", ["COMBAT"]))
				var ap_made := {"end_step": ap_end, "phases": ap_phases}
				if fx.params.has("only"):
					var ap_only: Dictionary = fx.params["only"]
					ap_made["only"] = {"ids": entry.targets.duplicate()} if ap_only.has("targets") else ap_only
				if fx.params.has("begin"):
					var ap_at := CardEffects.later_note(self, engine, entry, {"step": "BEGIN_COMBAT", "ability": fx.params["begin"]})
					if not ap_at.is_empty():
						ap_at["step_index"] = -1
						ap_made["begin"] = ap_at
				engine.state.pending_phases.append(ap_made)
				_note(engine, entry.controller_id, "An additional %s after this phase." % " and ".join(PackedStringArray((fx.params.get("phases", ["COMBAT"]) as Array).map(func(p): return {"COMBAT": "combat phase", "MAIN": "main phase", "UPKEEP": "upkeep step", "BEGINNING": "beginning phase", "END": "end step"}.get(str(p), "phase")))))
		"RETURN_ALL_GY":
			## "Return all creature cards from your graveyard to the battlefield [tapped]." (all at once, under your control)
			## (or to your hand; or from all graveyards)
			var rag: Array = []
			var ragq: Dictionary = settled_query(entry, fx.params.get("query", {}))
			## ("target creature card and all other cards with the same name as that card": the name is asked before any of them moves)
			if ragq.has("same_name_as"):
				ragq = ragq.duplicate()
				ragq["name"] = SearchEffects._name_meant(engine, entry, source, str(ragq["same_name_as"]))
				ragq.erase("same_name_as")
				if str(ragq["name"]) == "":
					return
			for ragp in engine.state.players.size():
				if ragp == entry.controller_id or bool(fx.params.get("everyones", false)):
					rag.append_array(engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, ragp).object_ids)
			if str(fx.params.get("to", "")) == "HAND":
				for hgid in rag:
					var hgo: GameObject = engine.state.objects.get(hgid)
					if hgo != null and hgo.definition is CardDefinition and Query._matches(hgo, _ref(entry, source), ragq):
						engine.state.zones.move(hgo.object_id, EngineEnums.ZoneId.HAND, hgo.owner_id)
			else:
				var rag_ref := _ref(entry, source)
				for rgid in rag:
					var rgo: GameObject = engine.state.objects.get(rgid)
					if rgo == null or not (rgo.definition is CardDefinition) or not Query._matches(rgo, rag_ref, ragq):
						continue
					var rback: GameObject = engine.state.zones.move(rgo.object_id, EngineEnums.ZoneId.BATTLEFIELD, rgo.owner_id if bool(fx.params.get("owners", false)) else entry.controller_id)
					if rback != null and bool(fx.params.get("tapped", false)):
						engine.land_tapped(rback)
					if rback != null:
						for rck in fx.params.get("counters", {}):
							engine.add_counters(rback, str(rck), int((fx.params["counters"] as Dictionary)[rck]))
		"EXILE_UNTIL_NONLAND":
			## Exile from the top until a nonland card is exiled; that card is "that card" for what follows (ctx.last_moved).
			if not entry.ctx.has("eun_done"):
				entry.ctx["eun_done"] = true
				var eun_lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, entry.controller_id)
				var eun_guard := 0
				while eun_lib != null and not eun_lib.object_ids.is_empty() and eun_guard < 300:
					eun_guard += 1
					var eun: GameObject = engine.state.zones.move(int(eun_lib.object_ids[0]), EngineEnums.ZoneId.EXILE, entry.controller_id)
					if eun == null:
						break
					if eun.definition is CardDefinition and not (eun.definition as CardDefinition).is_land():
						entry.ctx["last_moved"] = eun.object_id
						if str(fx.params.get("may_play", "")) in ["END_OF_TURN", "NEXT_TURN"]:
							eun.may_play_controller = entry.controller_id
							if str(fx.params["may_play"]) == "NEXT_TURN":
								eun.marks["keep_until"] = engine.state.turn_number + engine.state.players.size() + 1
						break
		"CAST_FOUND_FREE":
			## "You may cast that card without paying its mana cost." (the card just exiled; it stays in exile if not cast)
			var cff: GameObject = engine.state.objects.get(int(entry.ctx.get("last_moved", 0)))
			if cff != null and cff.zone == EngineEnums.ZoneId.EXILE:
				var cfa := _ask_yes_no(engine, entry, entry.controller_id, "cast_found_free", "Cast %s without paying its mana cost?" % _name_of(engine, cff.object_id), [cff.object_id])
				if cfa.s == "paused":
					return
				if cfa.s == "auto" or bool(cfa.value):
					PlayEffects.cast_asking(self, engine, entry, entry.controller_id, cff.object_id)
		"EXILE_DIED":
			## The card that died or was sacrificed, from the graveyard to exile ("cards exiled with ~" remember it).
			var exd: GameObject = engine.state.objects.get(int(entry.ctx.get("new_id", 0)))
			if exd != null and exd.zone == EngineEnums.ZoneId.GRAVEYARD and not exd.is_token:
				var exm: GameObject = engine.state.zones.move(exd.object_id, EngineEnums.ZoneId.EXILE, exd.owner_id)
				if exm != null:
					exm.marks["exiled_with"] = entry.source_id
					entry.ctx["last_moved"] = exm.object_id
		"RETURN_DIED":
			## The card that died, from the graveyard it went to (only if it's still there: CR 400.7).
			var rdo: GameObject = engine.state.objects.get(int(entry.ctx.get("new_id", 0)))
			if rdo != null and rdo.zone == EngineEnums.ZoneId.GRAVEYARD and not rdo.is_token \
					and (not fx.params.get("only") is Dictionary or Query._matches(rdo, source if source != null else rdo, fx.params["only"])):
				var rd_to := str(fx.params.get("to", "HAND"))
				if fx.params.has("counter"):
					(rdo.marks.get_or_add("enter_with", []) as Array).append({"name": str(fx.params["counter"]), "n": 1})
				if rd_to == "BATTLEFIELD":
					var rd_ctrl := entry.controller_id if bool(fx.params.get("under_my_control", false)) else rdo.owner_id
					var back: GameObject = engine.state.zones.move(rdo.object_id, EngineEnums.ZoneId.BATTLEFIELD, rd_ctrl)
					if back != null:
						entry.ctx["last_moved"] = back.object_id
					if back != null and bool(fx.params.get("tapped", false)):
						engine.land_tapped(back)
				else:
					## (to its owner's hand, or into exile: "exile it if it's an instant or sorcery card. You may cast that card ...")
					var sent: GameObject = engine.state.zones.move(rdo.object_id, Query._zone_id(rd_to), rdo.owner_id)
					if sent != null:
						entry.ctx["last_moved"] = sent.object_id
						if sent.zone == EngineEnums.ZoneId.EXILE:
							_remember_exiled(engine, entry, sent)
		"GIVE_CONTROL":
			## "Target opponent gains control of ~." (Humble Defector): ~ changes controller for good (CR 800.4 aside).
			for gp in _players_for(engine, entry, str(fx.params.get("who", "TARGET_%d" % int(fx.params.get("target", 0))))):
				## ("... gains control of that creature": the one ~ is attached to)
				var given: GameObject = source if not bool(fx.params.get("attached", false)) else (engine.state.objects.get(source.attached_to) if source != null else null)
				entry.ctx["gained_control"] = Holding.give(engine, entry, given, int(gp), fx.params.get("duration", ""))
				break
		"DELAYED_ACT":
			_delayed_act(engine, entry, fx)
		"AMASS":
			_amass(engine, entry, source, fx)
		"BOLSTER":
			_bolster(engine, entry, source, fx)

		"FABRICATE":
			_fabricate(engine, entry, source, fx)
		"CASCADE":
			_cascade(engine, entry, source)
		"RETURN_SELF":
			_return_self(engine, entry, source, fx)
		"SURVEIL":
			_surveil(engine, entry, fx)
		"BECOME_MONARCH":
			for mp in _players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))).slice(0, 1):
				engine.set_monarch(int(mp))
		"DOUBLE_COUNTERS":
			## "Double the number of +1/+1 counters on ~."
			var dname := str(fx.params.get("name", "+1/+1"))
			for dobj in _affected(engine, entry, source, fx):
				for dk in (dobj.counters.keys() if bool(fx.params.get("every_kind", false)) else [dname]):
					if int(dobj.counters.get(dk, 0)) > 0:
						put_counters_on(engine, dobj, str(dk), int(dobj.counters[dk]))
		"REMOVE_COUNTERS":
			## "Remove all +1/+1 counters from ~." / "Remove a time counter from it."
			var rname := str(fx.params.get("name", "+1/+1"))
			var rgone := 0
			## ("if ~ is suspended, remove a time counter from it": a card in exile)
			if bool(fx.params.get("self", false)) and source != null and source.zone == EngineEnums.ZoneId.EXILE:
				var had_them := int(source.counters.get(rname, 0))
				rgone = mini(had_them, had_them if bool(fx.params.get("all", false)) else _value(engine, entry, source, fx.params.get("n", 1)))
				if rgone > 0 and rname == "time":
					SpareEffects.tick(self, engine, source, -rgone)
				elif rgone > 0:
					source.counters[rname] = had_them - rgone
			for robj in _affected(engine, entry, source, fx):
				## "Remove all counters from target creature.": every kind.
				if bool(fx.params.get("any_kind", false)) and bool(fx.params.get("all", false)):
					for rk in robj.counters:
						rgone += maxi(0, int(robj.counters[rk]))
					robj.counters.clear()
					continue
				## "Remove a counter from a creature you control.": the kind is your choice
				if rname == "*":
					var kinds_on: Array = robj.counters.keys().filter(func(k: Variant) -> bool: return int(robj.counters[k]) > 0)
					if kinds_on.is_empty():
						continue
					var which := _ask(engine, entry, entry.controller_id, "counter_kind_%d" % entry.cursor, "Remove which counter?",
						kinds_on.map(func(k: Variant) -> Dictionary: return {"value": str(k), "label": "%s counter" % str(k)}), false)
					if which.s == "paused":
						return
					rname = str(which.value) if which.s == "picked" else str(kinds_on[-1])
				var have := int(robj.counters.get(rname, 0))
				var take := have if bool(fx.params.get("all", false)) else mini(have, _value(engine, entry, source, fx.params.get("n", 1)))
				if take > 0:
					rgone += take
					robj.counters[rname] = have - take
					if int(robj.counters[rname]) <= 0:
						robj.counters.erase(rname)
			## ("Remove all +1/+1 counters from target creature. Draw that many cards.")
			entry.ctx["counters_removed"] = rgone
		"WIN_GAME":
			## "You win the game": every other player loses (unless something says they can't).
			if RulesEngine.RuleWords.standing(engine.state, "cant_win").any(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == entry.controller_id):
				return
			for wp in engine.state.players:
				if wp.player_id != entry.controller_id and not wp.lost and not engine.sba._cant_lose(engine.state, wp):
					wp.lost = true
					_note(engine, entry.controller_id, "%s wins the game." % str(engine.state.players[entry.controller_id].name))

		"CHOOSE_COLOR":
			_choose_color(engine, entry, source, fx)
		"SHIELD":
			RulesEngine.Shields.make(self, engine, entry, source, fx)
		_:
			if StatEffects.handles(str(fx.kind)):
				StatEffects.apply(self, engine, entry, source, fx)
			elif MoreEffects.handles(str(fx.kind)):
				MoreEffects.apply(self, engine, entry, source, fx)
			elif SmallEffects.handles(str(fx.kind)):
				SmallEffects.apply(self, engine, entry, source, fx)
			elif DiceEffects.handles(str(fx.kind)):
				DiceEffects.apply(self, engine, entry, source, fx)
			elif RulesEngine.PlayerWards.handles(str(fx.kind)):
				RulesEngine.PlayerWards.apply(self, engine, entry, source, fx)
			elif RareEffects.handles(str(fx.kind)):
				RareEffects.apply(self, engine, entry, source, fx)
			elif SpareEffects.handles(str(fx.kind)):
				SpareEffects.apply(self, engine, entry, source, fx)
			elif ExtraEffects.handles(str(fx.kind)):
				ExtraEffects.apply(self, engine, entry, source, fx)
			elif LateEffects.handles(str(fx.kind)):
				LateEffects.apply(self, engine, entry, source, fx)
			elif TailEffects.handles(str(fx.kind)):
				TailEffects.apply(self, engine, entry, source, fx)
			elif FairEffects.handles(str(fx.kind)):
				FairEffects.apply(self, engine, entry, source, fx)
			elif FarEffects.handles(str(fx.kind)):
				FarEffects.apply(self, engine, entry, source, fx)
			elif EdgeEffects.handles(str(fx.kind)):
				EdgeEffects.apply(self, engine, entry, source, fx)
			elif RimEffects.handles(str(fx.kind)):
				RimEffects.apply(self, engine, entry, source, fx)
			elif HemEffects.handles(str(fx.kind)):
				HemEffects.apply(self, engine, entry, source, fx)
			elif ChooseEffects.handles(str(fx.kind)):
				ChooseEffects.apply(self, engine, entry, source, fx)
			elif ShortEffects.handles(str(fx.kind)):
				ShortEffects.apply(self, engine, entry, source, fx)
			elif PileEffects.handles(str(fx.kind)):
				PileEffects.apply(self, engine, entry, source, fx)
			elif KeywordEffects.handles(str(fx.kind)):
				KeywordEffects.apply(self, engine, entry, source, fx)
			elif CardEffects.handles(str(fx.kind)):
				CardEffects.apply(self, engine, entry, source, fx)
			elif KeywordActions.handles(str(fx.kind)):
				KeywordActions.apply(self, engine, entry, source, fx)
			elif PreconEffects.handles(str(fx.kind)):
				PreconEffects.apply(self, engine, entry, source, fx)
			elif CatalogEffects.handles(str(fx.kind)):
				CatalogEffects.apply(self, engine, entry, source, fx)
			else:
				## (never quietly: something the reader makes that nothing here does)
				unhandled[str(fx.kind)] = int(unhandled.get(str(fx.kind), 0)) + 1
				engine.state.log.append(EngineEnums.EventType.NOTE, entry.controller_id, {text = "%s: part of this isn't coded yet (%s)." % [_name_of(engine, entry.source_id), str(fx.kind).capitalize()]})


## Effect kinds nothing here does, with how often they came up (tests look at it).
var unhandled: Dictionary = {}


## An effect whose numbers are amounts marked "now" ("mills X cards, where X is ..."), with them worked out as it begins (CR 608.2h).
## They're kept in the entry's ctx, so a question in the middle of the effect doesn't change them.
## Effects whose "n" is one plain number: a counted one ("that many permanents", "X, where X is ...") is worked out as they happen.
const ONE_NUMBER := ["SACRIFICE", "EXTRA_TURN", "PILES", "GET_ENERGY", "WHEEL_SHUFFLE", "COPY_TARGET_SPELL", "FABRICATE", "SCRY", "HIDEAWAY", "SURVEIL",
	"PUT_BACK", "DISCARD_ALT", "EXTRA_LAND", "ADAPT", "RAMPAGE", "SUPPORT", "MANIFEST", "FATESEAL", "EMPOWER", "HAND_TO_LIBRARY"]


func _numbers_now(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> AbilityEffect:
	var asked: Array = []
	for k in fx.params:
		if fx.params[k] is Dictionary and (bool((fx.params[k] as Dictionary).get("now", false)) or (k == "n" and str(fx.kind) in ONE_NUMBER)):
			asked.append(k)
	if asked.is_empty():
		return fx
	var all: Dictionary = entry.ctx.get("numbers", {})
	var key := "%d:%d" % [entry.cursor, fx.params.hash()]
	var mine: Dictionary = all.get(key, {})
	var out := AbilityEffect.new()
	out.kind = fx.kind
	out.params = fx.params.duplicate()
	for k2 in asked:
		if not mine.has(k2):
			mine[k2] = _value(engine, entry, source, fx.params[k2])
		out.params[k2] = int(mine[k2])
	all[key] = mine
	entry.ctx["numbers"] = all
	return out


# --- Values, players and object sets ----------------------------------------------------

## An int, or {"expr": ..., "mult": n, "add": n}: TRIGGER_TOUGHNESS / TRIGGER_POWER (the creature that
## set off the trigger), EVENT_AMOUNT (damage or life that set it off), SELF_POWER, LANDS, COUNT (+ query).
func _value(engine: RulesEngine, entry: StackEntry, source: GameObject, raw: Variant) -> int:
	if not (raw is Dictionary):
		return int(raw)
	var d := raw as Dictionary
	## An X several effects of one ability use ("draw X cards and lose X life, where X is the number of cards in your hand"): counted
	## once (CR 608.2h) and remembered.
	if d.has("memo") and str(d.get("expr", "")) != "PAID_BY":
		var mkey := "amt:" + str(d["memo"])
		if not entry.ctx.has(mkey):
			var plain := d.duplicate()
			for mk in ["memo", "mult", "add", "div", "up"]:
				plain.erase(mk)
			entry.ctx[mkey] = _value(engine, entry, source, plain)
		var known := int(entry.ctx[mkey])
		if d.has("div"):
			var into := maxi(1, int(d["div"]))
			known = (known + (into - 1 if bool(d.get("up", false)) else 0)) / into
		return known * int(d.get("mult", 1)) + int(d.get("add", 0))
	var base := 0
	## {"query": ...} on its own means COUNT (Krenko: "the number of Goblins you control").
	var expr := str(d.get("expr", "COUNT" if d.has("query") else ""))
	match expr:
		## (as it is now while it's still there, as it last was otherwise: CR 608.2h)
		"TRIGGER_TOUGHNESS":
			var ttob: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			base = engine.toughness_of(ttob) if ttob != null and ttob.zone == EngineEnums.ZoneId.BATTLEFIELD else int(entry.ctx.get("toughness", 0))
		"TRIGGER_POWER":
			var tpob: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			base = engine.power_of(tpob) if tpob != null and tpob.zone == EngineEnums.ZoneId.BATTLEFIELD else int(entry.ctx.get("power", 0))
		## "equal to the difference"
		"DIFF":
			base = absi(_value(engine, entry, source, d["a"]) - _value(engine, entry, source, d["b"]))
		"TRIGGER_MV":
			var tmob: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			var tm_there := tmob != null and tmob.zone in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.STACK]
			base = RulesEngine.mana_value(tmob) if tm_there else int(entry.ctx.get("mv", 0))
		## "the amount of generic mana in that spell's mana cost"
		"TRIGGER_GENERIC":
			var tgob: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			base = ManaCost.parse((tgob.definition as CardDefinition).mana_cost).generic if tgob != null and tgob.definition is CardDefinition and not tgob.face_down else 0
		"SELF_MV":
			base = RulesEngine.mana_value(source)
		## what the effect just before put onto the battlefield
		"MOVED_STAT":
			var mvd: GameObject = engine.state.objects.get(int(entry.ctx.get("last_moved", 0)))
			if mvd != null:
				match str(d.get("stat", "")):
					"power":
						base = engine.power_of(mvd)
					"toughness":
						base = engine.toughness_of(mvd)
					_:
						base = RulesEngine.mana_value(mvd)
		"EVENT_AMOUNT":
			base = int(entry.ctx.get("amount", 0))
		"JUST_MOVED":
			base = int(entry.ctx.get("just_moved", 0))
		"TALLY":
			base = MoreEffects.tally_value(self, engine, entry, source, d)
		"HURT":
			base = HurtEffects.value(engine, entry, source, d)
		"ENERGY":
			base = engine.state.players[entry.controller_id].energy
		"ENERGY_PAID":
			base = int(entry.ctx.get("energy_paid", 0))
		"FLIPS_WON":
			base = int(entry.ctx.get("flips_won", 0))
		"FLIPS_LOST":
			base = int(entry.ctx.get("flips_lost", 0))
		"PICKED_NUMBER":
			base = int(entry.ctx.get("picked_number", 0))
		"PAID_BY":
			base = int((entry.ctx.get("paid_by", {}) as Dictionary).get(entry.controller_id, 0))
		"COUNTERED":
			base = int(entry.ctx.get("countered_n", 0))
		"SHUFFLED_IN":
			base = int((entry.ctx.get("shuffled_in", {}) as Dictionary).get(entry.controller_id, 0))
		"DIE", "VOTES":
			base = DiceEffects.value(self, engine, entry, source, d)
		"FACT":
			base = int(engine.state.players[entry.controller_id].turn_facts.get(str(d["what"]), 0))
		"STICKERS":
			base = KeywordRules.Fair.amount(engine.state, source, entry.controller_id, d, str(entry.ctx.get("sticker_word", "")))
		"SEARCHED_FROM_HAND":
			base = int(entry.ctx.get("searched_from_hand", 0))
		"PICKED":
			base = SeekEffects.picked(self, engine, entry, source, d)
		## "the number of players who control (at least two) more lands than you"
		"PLAYERS_MORE":
			var my_n := Query.count_objects(engine.state, source, (d["query"] as Dictionary).merged({"controller": "SOURCE_CONTROLLER"}, true))
			for opp_p in engine.state.players:
				if opp_p.player_id != entry.controller_id and not opp_p.lost:
					var theirs := 0
					for boid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
						var bo: GameObject = engine.state.objects.get(boid)
						if bo != null and bo.controller_id == opp_p.player_id and Query._matches(bo, bo, d["query"]):
							theirs += 1
					base += 1 if theirs >= my_n + int(d.get("by", 1)) else 0
		"SELF_POWER", "SELF_TOUGHNESS":
			var stat := "power" if expr == "SELF_POWER" else "toughness"
			## ("When ~ dies, ... ~'s power": what it was as it left, CR 603.10a)
			if (source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD) and entry.ctx.has("self_" + stat):
				base = int(entry.ctx["self_" + stat])
			elif source != null and source.zone != EngineEnums.ZoneId.BATTLEFIELD and entry.ctx.has(stat) and int(entry.ctx.get("new_id", 0)) == source.object_id:
				base = int(entry.ctx[stat])
			elif source != null:
				base = engine.power_of(source) if stat == "power" else engine.toughness_of(source)
		## "the number of cards in their hand" (Black Vise, The Rack: the player the trigger is about)
		"TRIGGER_PLAYER_HAND":
			var thp := int(entry.ctx.get("player_id", -1))
			var thz: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, thp) if thp >= 0 else null
			base = thz.object_ids.size() if thz != null else 0
		## "the number of cards in that player's hand", "the number of creatures they control": counted as that player would
		"OF_SEAT":
			for hpid in _players_for(engine, entry, str(d.get("who", ""))):
				base += SeatEffects.amount(self, engine, entry, source, d.get("n", 0), int(hpid))
		## (an amount in another player's part that's told from the side of the ability's own player: SeatEffects)
		"CASTER":
			var acting := entry.controller_id
			var acts_as: Variant = entry.ctx.get("as_seat")
			entry.controller_id = int(entry.ctx.get("seat_owner", acting))
			entry.ctx.erase("as_seat")
			base = _value(engine, entry, source, d["n"])
			entry.controller_id = acting
			if acts_as != null:
				entry.ctx["as_seat"] = acts_as
		## (what has happened this turn; the greater of two amounts)
		"TURN":
			base = TurnLog.count(engine, entry, source, d)
		"MAX":
			var many: Array = (d["of"] as Array).map(func(one: Variant) -> int: return _value(engine, entry, source, one))
			base = int(many.max())
		"IS_ODD":
			base = absi(_value(engine, entry, source, d["n"])) % 2
		"SUM":
			for part in d["of"]:
				base += _value(engine, entry, source, part)
		## the first less the second, at least 0 ("the difference")
		"MINUS":
			base = maxi(0, _value(engine, entry, source, (d["of"] as Array)[0]) - _value(engine, entry, source, (d["of"] as Array)[1]))
		## "for each creature type among creatures you control" / "the greatest number of creatures you control that have a creature type in common"
		"CREATURE_TYPES", "MOST_ALIKE":
			var kin := {}
			var every := 0
			for ko in _pool(engine, entry, source, d.get("among", {})):
				if engine.layers.every_type(engine.state, ko):
					every += 1
					continue
				for kword in Query._subtype_words(engine.layers.line_now(engine.state, ko)):
					if SubtypeDb.is_creature_type(kword):
						kin[kword] = int(kin.get(kword, 0)) + 1
			if expr == "MOST_ALIKE":
				base = every + (int(kin.values().max()) if not kin.is_empty() else 0)
			else:
				base = SubtypeDb.creature_types() if every > 0 else kin.size()
		## "for each counter among players and permanents"
		"ALL_COUNTERS":
			for co2 in engine.state.objects.values():
				if (co2 as GameObject).zone == EngineEnums.ZoneId.BATTLEFIELD:
					for held in (co2 as GameObject).counters:
						base += int((co2 as GameObject).counters[held])
			for cp in engine.state.players:
				base += cp.poison + cp.rad + cp.energy + cp.experience
		"STARTING_LIFE":
			base = int(engine.state.rules.starting_life) if engine.state.rules != null else 40
		"POISON":
			base = engine.state.players[entry.controller_id].poison
		## "eight or more different names among unlocked doors of Rooms you control"
		"DOOR_NAMES":
			base = ZoneManager.Rooms.names_open(engine, entry.controller_id)
		## "for each creature in your party" (CR 700.8)
		"PARTY":
			base = engine.party_size(entry.controller_id)
		## "for each +1/+1 counter on it" (the source's own counters)
		## "for each Aura you controlled that was attached to it": as the creature left the battlefield
		"KINDS_AMONG", "EVENT_COUNTERS", "EVENT_KICKS":
			base = int(HemEffects.value(self, engine, entry, source, d))
		"AURAS_WERE":
			## (it has already left: what it wore then, TriggerManager's last known information)
			var bare: Variant = entry.ctx.get("was", engine.state.objects.get(int(entry.ctx.get("object_id", 0))))
			if bare is GameObject:
				base = (Query.situation(bare).get("auras", []) as Array).count(entry.controller_id)
		"SELF_COUNTERS":
			var sco: GameObject = source if source != null else engine.state.objects.get(entry.source_id)
			if d.has("obj"):
				sco = _giver(engine, entry, int(d["obj"]))
			var held: Dictionary = sco.counters if sco != null else {}
			## ("When a player doesn't pay ~'s cumulative upkeep, ~ deals X damage ...": it's gone by then, CR 608.2h)
			if sco == null and not entry.ctx.get("counters") is Dictionary:
				var left: Dictionary = engine.as_it_left(entry.source_id if not d.has("obj") else int(d["obj"]))
				if left.get("old") is GameObject:
					held = (left["lki"] as Dictionary).get("counters", (left["old"] as GameObject).counters)
			## "When ~ dies, draw a card for each +1/+1 counter on it": the counters it had as it left (CR 608.2h)
			if (sco == null or sco.zone != EngineEnums.ZoneId.BATTLEFIELD or bool(d.get("gone", false))) and entry.ctx.get("counters") is Dictionary:
				held = entry.ctx["counters"]
			base = int(held.get(str(d.get("name", "")), 0))
			## ("the number of counters on it": of every kind)
			if str(d.get("name", "")) == "*":
				base = 0
				for hk in held:
					base += int(held[hk])
		## Multikicker (CR 702.33c): how many times the kicker cost was paid for this permanent's spell.
		"TIMES_KICKED":
			base = _kicked_count(entry, source)
		"SPELL_TIMES_KICKED":
			var ksp: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			base = ksp.kicked if ksp != null else 0
		"SACRIFICED_TOUGHNESS":
			base = _given_up(entry, source, "sacrificed_toughness")
		## "Add an amount of {B} equal to the sacrificed creature's mana value." (Sacrifice)
		"SACRIFICED_MV":
			base = _given_up(entry, source, "sacrificed_mv")
		## "You gain life equal to the damage dealt this way." (after the prevention, CR 615)
		"DAMAGE_DEALT":
			base = int(entry.ctx.get("damage_dealt", 0))
		## "equal to the amount of mana spent to cast it" (Gyrus): the total paid for its spell.
		"MANA_SPENT":
			var ms_src: GameObject = source if source != null else engine.state.objects.get(entry.source_id)
			base = ms_src.mana_spent if ms_src != null else 0
		## "for each mana from a Treasure spent to cast it" ({kinds, of SELF | EVENT | ACT (the ability) | ENTERING}), "three colors of mana were spent to
		## activate this ability"
		"SPENT_FROM":
			var paid_obj: GameObject = source if source != null else engine.state.objects.get(entry.source_id)
			var used_mana: Variant = entry.ctx.get("spent_from")
			match str(d.get("of", "SELF")):
				"SELF":
					used_mana = paid_obj.marks.get("spent_from") if paid_obj != null else null
				"EVENT":
					var ev_obj: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
					used_mana = ev_obj.marks.get("spent_from") if ev_obj != null else null
				"ENTERING":
					var in_obj: GameObject = engine.state.objects.get(engine.state.entering_id)
					used_mana = in_obj.marks.get("spent_from") if in_obj != null else null
			base = ManaPool.came_from(used_mana, d, paid_obj.object_id if paid_obj != null else 0)
		"ACT_COLORS":
			base = int(entry.ctx.get("act_colors", 0))
		## "the amount of {S} spent to cast ~"
		"SNOW_SPENT":
			var cold_src: GameObject = source if source != null else engine.state.objects.get(entry.source_id)
			for cold_n in ((cold_src.marks.get("spent_snow", {}) as Dictionary).values() if cold_src != null else []):
				base += int(cold_n)
		## "the amount of mana spent to cast that spell" (Expressive Firedancer): the spell that set the trigger off.
		"SPELL_MANA_SPENT", "SPELL_COLORS_SPENT":
			var sms: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			if sms != null:
				base = sms.mana_spent if str(d.get("expr", "")) == "SPELL_MANA_SPENT" else sms.colors_spent.size()
		## What the spell's additional cost used: how many cards, or their total power, toughness or mana value (CastCosts).
		"COST":
			## (an activated ability's own cost: engine/costs/ability_costs.gd)
			if entry.ctx.get("cost") is Dictionary:
				base = int((entry.ctx["cost"] as Dictionary).get(str(d.get("stat", "n")), 0))
			else:
				var cob: GameObject = source if source != null else engine.state.objects.get(entry.source_id)
				base = int((cob.marks.get("cost", {}) as Dictionary).get(str(d.get("stat", "n")), 0)) if cob != null else 0
				## (what was only chosen is still there: as it is now)
				for picked_id in ((cob.marks.get("cost", {}) as Dictionary).get("chosen", []) if cob != null else []):
					var picked: GameObject = engine.state.objects.get(int(picked_id))
					if picked != null and picked.zone in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.EXILE] and str(d.get("stat", "n")) in ["power", "toughness"]:
						base = engine.power_of(picked) if str(d["stat"]) == "power" else engine.toughness_of(picked)
		## Converge: the number of colors of mana spent to cast this permanent or spell.
		"COLORS_SPENT":
			var cs_src: GameObject = source if source != null else engine.state.objects.get(entry.source_id)
			base = cs_src.colors_spent.size() if cs_src != null else 0
		## The mana value of the card(s) a LOOK_TOP just took ("you lose life equal to its mana value").
		"LOOK_TAKEN_MV":
			base = int(entry.ctx.get("look_taken_mv", 0))
		## "for each creature card milled this way", "the greatest mana value among the milled cards"
		"MILLED":
			for mlo in entry.ctx.get("milled_cards", []):
				if not Query._matches(mlo, source if source != null else mlo, d.get("query", {}) as Dictionary):
					continue
				var mlv := (mlo.definition as CardDefinition).cmc if mlo.definition is CardDefinition else 0
				base = maxi(base, mlv) if str(d.get("stat", "")) == "max" else base + (mlv if str(d.get("stat", "")) == "sum" else 1)
		## "that card's mana value": the card this ability just moved (exiled until a nonland card, ...).
		## "that card's mana value": the card this ability exiled just before.
		"EXILED_MV":
			base = PlayEffects.mana_value(entry)
		## "the exiled card's power", "for each creature card exiled this way"
		"EXILED":
			base = PlayEffects.amount(self, engine, entry, source, d)
		"LAST_MOVED_MV":
			var lmo: GameObject = engine.state.objects.get(int(entry.ctx.get("last_moved", 0)))
			base = (lmo.definition as CardDefinition).cmc if lmo != null and lmo.definition is CardDefinition else 0
		## "... for each creature blocking it" (Rabid Elephant, rampage-style): the blockers when it became blocked.
		"ATTACHED_STAT":
			var ahost: GameObject = engine.state.objects.get(AttachEffects.host_of(entry, source))
			if ahost != null and str(d.get("stat", "")) == "mv":
				base = (ahost.definition as CardDefinition).cmc if ahost.definition is CardDefinition and not ahost.face_down else 0
			elif ahost != null and str(d.get("stat", "")) == "colors":
				base = ahost.colors_now().size()
			elif ahost != null and str(d.get("stat", "")) == "counters":
				for ack in ahost.counters:
					if str(d["name"]) in ["*", str(ack)]:
						base += int(ahost.counters[ack])
			elif ahost != null:
				base = engine.power_of(ahost) if str(d.get("stat", "power")) == "power" else engine.toughness_of(ahost)
		"GREATEST_AMONG", "TOTAL_AMONG":
			for so in _pool(engine, entry, source, d.get("among", {})):
				var sv := 0
				match str(d.get("stat", "power")):
					"power":
						sv = engine.power_of(so)
					"toughness":
						sv = engine.toughness_of(so)
					_:
						sv = (so.definition as CardDefinition).cmc if so.definition is CardDefinition and not so.face_down else 0
				base = maxi(base, sv) if expr == "GREATEST_AMONG" else base + sv
		"MOST_CONTROLLED":
			var per_player := {}
			for mco in _each(engine, entry, source, d.get("among", {})):
				if not bool(d.get("opponents", false)) or mco.controller_id != entry.controller_id:
					per_player[mco.controller_id] = int(per_player.get(mco.controller_id, 0)) + 1
			for pk in per_player:
				base = maxi(base, int(per_player[pk]))
		"ENTERED_TURN":
			for ent in engine.state.entered_this_turn:
				if (int(ent.controller) == entry.controller_id) == (str(d.get("who", "YOU")) == "YOU") and ent.obj is GameObject \
						and Query._matches(ent.obj, _ref(entry, source), d.get("among", {})):
					base += 1
		"CAST_TURN":
			for ctp in engine.state.players:
				if (ctp.player_id == entry.controller_id) != (str(d.get("who", "YOU")) == "YOU"):
					continue
				for kinds_ct in ctp.spells_this_turn:
					var kl := kinds_ct as Array
					if (d.get("words", []) as Array).all(func(w) -> bool: return kl.has(str(w))) \
							and (not d.has("any_of") or (d["any_of"] as Array).any(func(w) -> bool: return kl.has(str(w)))):
						base += 1
			## ("another": this card's own spell, if it's been cast, doesn't count)
			if bool(d.get("other", false)) and base > 0 and source != null and (bool(source.marks.get("counted as cast", false)) or (source.cast_from >= 0 and source.summoned_this_turn)):
				base -= 1
		"OPP_LIFE_GAINED_TURN", "OPP_GRAVEYARD_TURN":
			for ogp in engine.state.players:
				if ogp.player_id != entry.controller_id:
					base = maxi(base, ogp.life_gained_this_turn if expr == "OPP_LIFE_GAINED_TURN" else ogp.graveyard_cards_turn)
		"HURT_BY_TURN":
			base = engine.state.players[entry.controller_id].hurt_by_turn.size()
		"HIGHEST_LIFE":
			var high_seen := false
			for hp in engine.state.players:
				if not hp.lost and (not bool(d.get("opponents", false)) or hp.player_id != entry.controller_id):
					base = (mini(base, hp.life) if bool(d.get("lowest", false)) else maxi(base, hp.life)) if high_seen else hp.life
					high_seen = true
		"MOST_HAND":
			for mh in engine.state.players:
				if mh.player_id != entry.controller_id:
					var mhz: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, mh.player_id)
					base = maxi(base, mhz.object_ids.size() if mhz != null else 0)
		"EXILED_WITH":
			for xp in engine.state.players:
				var xz: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.EXILE, xp.player_id)
				for xid in (xz.object_ids if xz != null else []):
					var xo: GameObject = engine.state.objects.get(xid)
					if xo != null and int(xo.marks.get("exiled_with", 0)) == entry.source_id and (not d.has("query") or Query._matches(xo, source, d["query"] as Dictionary)):
						base += 1
		"COUNTERS_AMONG", "COUNTER_KINDS":
			var kinds_seen := {}
			for co in _pool(engine, entry, source, d.get("among", {})):
				for ckind in (co as GameObject).counters:
					var held_n := int((co as GameObject).counters[ckind])
					if held_n > 0:
						kinds_seen[str(ckind)] = true
						if str(d.get("name", "*")) in ["*", str(ckind)]:
							base += held_n
			if expr == "COUNTER_KINDS":
				base = kinds_seen.size()
		"MANA_SYMBOLS":
			for mso in _pool(engine, entry, source, d.get("among", {})):
				if (mso as GameObject).definition is CardDefinition:
					for sym_part in ((mso as GameObject).definition as CardDefinition).mana_cost.split("}", false):
						if ("/" + str(sym_part).trim_prefix("{") + "/").contains("/%s/" % str(d.get("color", ""))):
							base += 1
		## "the amassed Army's power"
		"MADE_POWER":
			var army_now: GameObject = engine.state.objects.get(int(entry.ctx.get("last_created", 0)))
			base = maxi(0, engine.power_of(army_now)) if army_now != null else 0
		## "the damage already dealt to it this turn"
		"TARGET_HURT":
			var thi := int(d.get("target", 0))
			for hev in engine.state.log.since(engine.state.turn_seq):
				if (hev as GameEvent).type == EngineEnums.EventType.DAMAGE and thi < entry.targets.size() \
						and int((hev as GameEvent).payload.get("to_object", 0)) == int(entry.targets[thi]) and int(entry.targets[thi]) != 0:
					base += int((hev as GameEvent).payload.get("amount", 0))
		"TARGET_COUNTERS":
			var tci := int(d.get("target", 0))
			var tco: GameObject = engine.state.objects.get(int(entry.targets[tci])) if tci < entry.targets.size() else null
			## (one that has just left: what it had, CR 608.2h)
			var on_it: Dictionary = tco.counters if tco != null else ((entry.ctx.get("t_seen", {}) as Dictionary).get(tci, {}) as Dictionary).get("counters", {})
			base = int(on_it.get(str(d.get("name", "")), 0))
			if str(d.get("name", "")) == "*":
				for kind_on in on_it:
					base += int(on_it[kind_on])
		"SPEED":
			base = engine.state.players[entry.controller_id].speed
		"DRAWS_TURN":
			base = engine.state.players[entry.controller_id].draws_this_turn
		"DIED_TURN":
			base = engine.state.creatures_died_this_turn
		"OPP_LIFE_LOST_TURN", "OPP_DRAWS_TURN", "OPP_SPELLS_TURN":
			for tp in engine.state.players:
				if tp.player_id == entry.controller_id:
					continue
				base += tp.life_lost_this_turn if expr == "OPP_LIFE_LOST_TURN" else (tp.draws_this_turn if expr == "OPP_DRAWS_TURN" else tp.spells_this_turn.size())
		"ALL_SPELLS_TURN":
			for asp in engine.state.players:
				base += asp.spells_this_turn.size()
			## ("each other spell cast this turn": not this one, if it was cast)
			if bool(d.get("other", false)) and source != null and source.cast_from >= 0 and base > 0:
				base -= 1
		"OPP_DAMAGE_TURN":
			for hurt in engine.state.players:
				if hurt.player_id != entry.controller_id:
					base += hurt.damage_this_turn
		"SPELLS_KIND_TURN":
			for kinds_cast in engine.state.players[entry.controller_id].spells_this_turn:
				if (kinds_cast as Array).has("instant") or (kinds_cast as Array).has("sorcery"):
					base += 1
			## ("each other instant and sorcery spell you've cast this turn": not this one)
			if bool(d.get("other", false)) and base > 0:
				base -= 1
		"COMMANDER_CASTS":
			## ("the number of times it's been cast from the command zone": that one, when there are two)
			var of_this: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0))) if bool(d.get("this", false)) else null
			for ck in engine.state.players[entry.controller_id].commander_cast_count:
				if of_this != null and of_this.definition is CardDefinition and not str(ck) in [(of_this.definition as CardDefinition).oracle_id, (of_this.definition as CardDefinition).name]:
					continue
				base += int(engine.state.players[entry.controller_id].commander_cast_count[ck])
		"ATTACKERS_TURN":
			for atk in engine.state.attacks_this_turn:
				if not bool(d.get("yours", false)) or int(atk.controller) == entry.controller_id:
					## ("you attacked with three or more Merfolk this turn": what it is now, or was when it left)
					if d.has("among") and not (atk.get("obj") is GameObject and Query._matches(atk["obj"], _ref(entry, source), d["among"])):
						continue
					base += 1
		"OPP_ATTACKED_TURN":
			var hit_players := {}
			for atk2 in engine.state.attacks_this_turn:
				if int(atk2.controller) == entry.controller_id and str(atk2.get("kind", "PLAYER")) == "PLAYER":
					hit_players[int(atk2.defender)] = true
			base = hit_players.size()
		"ATTACKING_YOU":
			if engine.state.combat is CombatState:
				for aid in (engine.state.combat as CombatState).attacker_ids:
					if RulesEngine.AttackTargets.attacks(engine, int(aid), entry.controller_id, bool(d.get("walkers", false))):
						base += 1
		"GY_TYPES", "GY_MANA_VALUES":
			var gy_seen := {}
			var gy_ids: Array = []
			for gyp in engine.state.players:
				var whose_gy := str(d.get("owners", "YOU"))
				if whose_gy == "ALL" or (gyp.player_id == entry.controller_id) == (whose_gy == "YOU"):
					var gyz: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, gyp.player_id)
					gy_ids.append_array(gyz.object_ids if gyz != null else [])
			for gyid in gy_ids:
				var gyo: GameObject = engine.state.objects.get(gyid)
				if gyo == null or not (gyo.definition is CardDefinition):
					continue
				if expr == "GY_MANA_VALUES":
					gy_seen[(gyo.definition as CardDefinition).cmc] = true
				else:
					for gt in ["Artifact", "Battle", "Creature", "Enchantment", "Instant", "Kindred", "Land", "Planeswalker", "Sorcery"]:
						if (gyo.definition as CardDefinition).type_line.contains(gt):
							gy_seen[gt] = true
			base = gy_seen.size()
		"BLOCKER_COUNT":
			base = int(entry.ctx.get("blocker_count", 0))
		## (an ability of a permanent cast with {X}: that X, CR 107.3m)
		"X":
			base = int(entry.ctx.get("x", source.x_paid if source != null else 0))
		"TARGET_POWER", "TARGET_TOUGHNESS":
			var tidx := int(d.get("target", 0))
			var tstat := "power" if expr == "TARGET_POWER" else "toughness"
			if tidx >= 0 and tidx < entry.targets.size() and int(entry.targets[tidx]) != TargetingManager.NO_TARGET:
				var tobj: GameObject = engine.state.objects.get(int(entry.targets[tidx]))
				if tobj != null and tobj.zone == EngineEnums.ZoneId.BATTLEFIELD:
					base = engine.power_of(tobj) if tstat == "power" else engine.toughness_of(tobj)
				else:
					base = _target_was(entry, tidx, tstat, int(entry.ctx.get("target_power", 0)) if tstat == "power" else 0)
		## "for each of its colors" (of the creature it targets), "2ˣ cards", "double its power X times"
		"TARGET_COLORS":
			var hued := int(d.get("target", 0))
			var hobj: GameObject = engine.state.objects.get(int(entry.targets[hued])) if hued >= 0 and hued < entry.targets.size() else null
			base = hobj.colors_now().size() if hobj != null else _target_was(entry, hued, "colors", 0)
		## "for each of that spell's colors"
		## "damage divided evenly, rounded down, among any number of targets": as many as are still legal
		"LIVE_TARGETS":
			base = entry.targets.filter(func(t: Variant) -> bool: return int(t) != TargetingManager.NO_TARGET).size()
		## "the exiled card's mana value", "the total power of the exiled cards used to craft it"
		"EXILED_STAT":
			for xc in PlayEffects._cards(self, engine, entry, "WITH"):
				match str(d.get("stat", "mv")):
					"mv":
						base += RulesEngine.mana_value(xc)
					"toughness":
						base += engine.toughness_of(xc)
					_:
						base += engine.power_of(xc)
		## "for each time it has attacked this turn"
		"TIMES_ATTACKED":
			base = engine.state.attacks_this_turn.filter(func(at: Dictionary) -> bool: return source != null and int(at["id"]) == source.object_id).size()
		"TRIGGER_COLORS":
			var tcs: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			base = tcs.colors_now().size() if tcs != null else 0
		"DOORS":
			base = ZoneManager.Rooms.doors_open(engine, entry.controller_id)
		"TWO_TO_X":
			base = 1 << clampi(int(entry.ctx.get("x", source.x_paid if source != null else 0)), 0, 30)
		"POWER_TIMES_X":
			var grown := _value(engine, entry, source, {"expr": "TARGET_POWER", "target": int(d.get("target", 0))})
			base = grown * ((1 << clampi(int(entry.ctx.get("x", source.x_paid if source != null else 0)), 0, 20)) - 1)
		"PLAYERS_OUT":
			base = engine.state.players.filter(func(gone: PlayerState) -> bool: return gone.lost).size()
		"PLAYERS_LEFT":
			base = engine.state.players.filter(func(there: PlayerState) -> bool: return not there.lost).size()
		## "for each creature that convoked it": tapped to help pay for it (KeywordRules.pay_extras)
		"CONVOKED":
			var paid_for := [entry.object_id, entry.source_id] + ([source.object_id, source.linked_from] if source != null else [])
			for helper in engine.state.objects.values():
				if helper is GameObject and int((helper as GameObject).marks.get("convoked_for", 0)) > 0 and paid_for.has(int((helper as GameObject).marks["convoked_for"])) \
						and (helper as GameObject).zone == EngineEnums.ZoneId.BATTLEFIELD:
					base += 1
		"GREATEST_POWER":
			var gbf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
			if gbf != null:
				for gid in gbf.object_ids:
					var go: GameObject = engine.state.objects.get(gid)
					if go != null and go.controller_id == entry.controller_id and engine.is_creature_now(go):
						base = maxi(base, engine.power_of(go))
		"LANDS":
			base = Query.count_objects(engine.state, _ref(entry, source), {"controller": "SOURCE_CONTROLLER", "type": "land"})
		## Hit the Mother Lode: N minus the discovered card's mana value (0 if it was N or more).
		"DISCOVER_DIFF":
			base = maxi(0, int(d.get("n", 0)) - int(entry.ctx.get("dc_mv", int(d.get("n", 0)))))
		"EXILED_COUNT":
			base = int(entry.ctx.get("exiled_count", 0))
		"EXILED_CREATURES":
			base = int(entry.ctx.get("exiled_creatures", 0))
		"DESTROYED_COUNT":
			base = int(entry.ctx.get("destroyed", 0))
		"LIFE_DIFF":
			base = int(entry.ctx.get("life_diff", 0))
		"DISCARDED_TYPES":
			base = int(entry.ctx.get("discarded_types", 0))
		"SACRIFICED_POWER":
			base = _given_up(entry, source, "sacrificed_power")
		"SACRIFICED_COUNT":
			base = int(entry.ctx.get("sacrificed", 0))
		"DISCARDED_COUNT":
			base = int(entry.ctx.get("discarded", 0))
		## Experience counters (CR 122.1, a player's counters): "the number of experience counters you have".
		"EXPERIENCE":
			base = engine.state.players[entry.controller_id].experience
		"OPPONENTS":
			## "the number of opponents you have"
			for op in engine.state.players:
				if op.player_id != entry.controller_id and not op.lost:
					base += 1
		"LIFE_LOST_TURN":
			base = engine.state.players[entry.controller_id].life_lost_this_turn
		## About the creature counting: its colors, the mana symbols in its cost, its creature types
		"OWN_COLORS":
			base = source.colors_now().size() if source != null else 0
		"OWN_SYMBOLS":
			if source != null and source.definition is CardDefinition and not source.face_down:
				for own_sym in (source.definition as CardDefinition).mana_cost.split("}", false):
					if ("/" + str(own_sym).trim_prefix("{") + "/").contains("/%s/" % str(d.get("color", ""))):
						base += 1
		"OWN_TYPES":
			if source != null:
				var own_line := str(engine.layers.snapshot(engine.state, source, "type").get("type_line", ""))
				base = 300 if engine.layers.every_type(engine.state, source) else Array(Query._subtype_words(own_line)).filter(func(w: String) -> bool: return SubtypeDb.is_creature_type(w)).size()
				base = mini(base, int(d.get("max", base)))
		"MANA_POOL":
			var pool: ManaPool = engine.mana.pool(entry.controller_id)
			if pool != null:
				base = pool.total()
				if str(d.get("color", "")) != "":
					var channel := "colorless" if str(d["color"]) == "C" else str(d["color"]).to_lower()
					base = int(pool.get(channel))
					for rm in pool.restricted:
						base += int(rm["n"]) if str(rm["c"]) == channel else 0
		"OPP_POISON":
			for pzp in engine.state.players:
				if pzp.player_id != entry.controller_id:
					base += pzp.poison
		"LIFE_GAINED_TURN":
			base = engine.state.players[entry.controller_id].life_gained_this_turn
			## (life gained earlier in this same resolution - "You gain 2 life. Each creature gets -X/-X ..." - is in the log but not
			## tallied yet: TriggerManager counts it when the log is read)
			for lev in engine.state.log.since(engine._zone_seq):
				var lge := lev as GameEvent
				if lge != null and lge.type == EngineEnums.EventType.LIFE_CHANGE and bool(lge.payload.get("gain", false)) \
						and int(lge.payload.get("to_player", lge.player_id)) == entry.controller_id:
					base += int(lge.payload.get("amount", 0))
		## The card REVEAL_TOP showed: "that card's mana value" / "its power" (as it was revealed).
		"REVEALED_MV":
			base = int(entry.ctx.get("revealed_mv", 0))
		"REVEALED_POWER":
			base = int(entry.ctx.get("revealed_power", 0))
		"REVEALED_TOUGHNESS":
			base = int(entry.ctx.get("revealed_toughness", 0))
		"COUNT":
			var cq: Dictionary = _kin(engine, entry, source, settled_query(entry, d.get("query", {})))
			## "for each artifact they control" (the player the trigger is about) / "... target player controls": _each resolves the player.
			var cqc := str(cq.get("controller", ""))
			## ("the number of cards in all graveyards with the same name as that spell")
			if cq.has("same_name_as") and cq.has("zone"):
				cq = cq.duplicate()
				cq["name"] = SearchEffects._name_meant(engine, entry, source, str(cq["same_name_as"]))
				cq.erase("same_name_as")
				base = 0 if str(cq["name"]) == "" else Query.count_objects(engine.state, _ref(entry, source), cq)
			elif (cqc == "TRIGGER_PLAYER" or cqc.contains("TARGET_") or cq.has("on")) and not cq.has("zone"):
				base = _each(engine, entry, source, cq).size()
			## ("for each nonland card in that player's graveyard")
			elif (cqc == "TRIGGER_PLAYER" or cqc.contains("TARGET_")) and str(cq.get("zone", "")) != "BATTLEFIELD":
				var theirs := cq.duplicate()
				theirs.erase("controller")
				for whose in _players_for(engine, entry, cqc):
					theirs["owner_id"] = int(whose)
					base += Query.count_objects(engine.state, _ref(entry, source), theirs)
			elif cq.has("power_min") or cq.has("attacking"):
				## "with power 4 or greater" needs current power, and "attacking" the combat, so they are counted here (CR 208.3).
				var plain := cq.duplicate()
				plain.erase("power_min")
				for o in _each(engine, entry, source, plain):
					if not cq.has("power_min") or engine.power_of(o) >= int(cq["power_min"]):
						base += 1
			else:
				base = Query.count_objects(engine.state, _ref(entry, source), cq)
		## "the greatest mana value of a commander you own on the battlefield or in the command zone"
		"COMMANDER_MV":
			for co in engine.state.objects.values():
				var cmdr := co as GameObject
				if cmdr.is_commander and cmdr.owner_id == entry.controller_id and cmdr.zone in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.COMMAND]:
					base = maxi(base, RulesEngine.mana_value(cmdr))
		## "for each creature it devoured", "the number of Goblins it devoured" (what it was as it was sacrificed)
		"DEVOURED":
			for eaten_line in (source.marks.get("devoured", []) if source != null else []):
				if not d.has("subtype") or Query._subtype_words(str(eaten_line)).has(str(d["subtype"])):
					base += 1
		## "the number of times ~ has mutated"
		"MUTATED":
			base = source.merged.size() if source != null else 0
		## "for each different power among creatures you control"
		"DISTINCT_STAT":
			var each_stat := {}
			for so2 in _pool(engine, entry, source, d.get("among", {})):
				match str(d["stat"]):
					"power":
						each_stat[engine.power_of(so2)] = true
					"toughness":
						each_stat[engine.toughness_of(so2)] = true
					## (symbols in any order are the same cost: "{2}{B}{R}")
					"mana cost":
						var pips := Array((so2.definition as CardDefinition).mana_cost.split("}", false)) if so2.definition is CardDefinition else []
						pips.sort()
						each_stat[str(pips)] = true
					_:
						each_stat[RulesEngine.mana_value(so2)] = true
			base = each_stat.size()
		## "the number of card types among other nonland permanents you control"
		"TYPES_AMONG":
			var among_types := {}
			for to in _pool(engine, entry, source, d.get("among", {})):
				var tline := engine.layers.line_now(engine.state, to)
				for tw in ["Artifact", "Battle", "Creature", "Enchantment", "Instant", "Kindred", "Land", "Planeswalker", "Sorcery"]:
					if tline.contains(tw) and not (bool(d.get("permanents", false)) and tw in ["Instant", "Sorcery", "Kindred"]):
						among_types[tw] = true
			base = among_types.size()
		"COLORS_AMONG", "DISTINCT_NAMES":
			var seen := {}
			for ao in _pool(engine, entry, source, d.get("among", {})):
				if expr == "COLORS_AMONG":
					for ac in (ao as GameObject).colors_now():
						seen[str(ac)] = true
					## ("among permanents you control and spells you've cast this turn")
					if bool(d.get("casts", false)):
						for sc in engine.state.players[entry.controller_id].spells_cast:
							for ac2 in (sc as GameObject).colors_now():
								seen[str(ac2)] = true
				elif (ao as GameObject).definition is CardDefinition:
					seen[((ao as GameObject).definition as CardDefinition).name] = true
			base = seen.size()
		## "eight or more artifacts with the same name as one another": how many share the most common name
		"MOST_NAMED":
			var by_name := {}
			for mno in _pool(engine, entry, source, d.get("among", {})):
				if not (mno as GameObject).face_down:
					for nm1 in Query.names((mno as GameObject).definition as CardDefinition):
						by_name[nm1] = int(by_name.get(nm1, 0)) + 1
			base = int(by_name.values().max()) if not by_name.is_empty() else 0
		## Domain: the number of basic land types among lands you control.
		"DOMAIN":
			var kinds := {}
			for lo in _each(engine, entry, source, {"controller": "SOURCE_CONTROLLER", "type": "land"}):
				var ltl := engine.layers.line_now(engine.state, lo)
				for bt in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
					if ltl.contains(bt):
						kinds[bt] = true
			base = kinds.size()
		## Gray Merchant: your devotion to a color (CR 700.5): its mana symbols among permanents you control.
		"DEVOTION":
			var to_color := str(d.get("color", "B"))
			if to_color == "$chosen":
				to_color = source.chosen_color if source != null else ""
			var sym := "{%s}" % to_color
			var hyb := "/%s}" % to_color
			for po in (_permanents_of(engine, entry.controller_id) if to_color != "" else []):
				base += engine.layers.more_devotion(engine.state, po)
				var mc := (po.definition as CardDefinition).mana_cost
				base += mc.count(sym) + mc.count(hyb) + mc.count("{" + to_color + "/")
		## "You gain life equal to the life lost this way".
		"LIFE":
			base = engine.state.players[entry.controller_id].life
		"DRAWN_THIS_WAY":
			base = int(entry.ctx.get("drawn_this_way", 0))
		"GREATEST_POWER":
			## "the greatest power among creatures you control" (Monstrous Onslaught).
			var gbf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
			for goid in gbf.object_ids:
				var go: GameObject = engine.state.objects.get(goid)
				if go != null and go.controller_id == entry.controller_id and engine.is_creature_now(go):
					base = maxi(base, engine.power_of(go))
		"LIBRARY":
			var libz: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, entry.controller_id)
			base = libz.size() if libz != null else 0
		"SPELLS_THIS_TURN":
			base = engine.state.players[entry.controller_id].spells_this_turn.size()
		"OPPONENTS":
			for opp in engine.state.players:
				if opp.player_id != entry.controller_id and not opp.lost:
					base += 1
		## Wojek Investigator: opponents with more cards in hand than you.
		"OPP_MORE_HAND":
			var my_hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, entry.controller_id)
			var mine_n := my_hand.size() if my_hand != null else 0
			for opp2 in engine.state.players:
				if opp2.player_id == entry.controller_id or opp2.lost:
					continue
				var oh: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, opp2.player_id)
				if oh != null and oh.size() > mine_n:
					base += 1
		"COUNTERS_REMOVED":
			base = int(entry.ctx.get("counters_removed", 0))
		"LIFE_LOST":
			base = int(entry.ctx.get("life_lost", 0))
		## Kaervek: the mana value of the spell that was cast.
		## "Whenever you cast a spell with one or more targets, draw that many cards."
		"SPELL_TARGETS":
			for se in (engine.state.stack as MagicStack).entries:
				if (se as StackEntry).kind == StackEntry.Kind.SPELL and (se as StackEntry).object_id == int(entry.ctx.get("object_id", 0)):
					base = (se as StackEntry).targets.filter(func(t: Variant) -> bool: return int(t) != TargetingManager.NO_TARGET).size()
		## "draw a card for each of that spell's colors"
		"SPELL_COLORS":
			var hued_spell: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			base = hued_spell.colors_now().size() if hued_spell != null else 0
		"SPELL_MV":
			var spo: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			base = RulesEngine.mana_value(spo) if spo != null and spo.zone == EngineEnums.ZoneId.STACK else int(entry.ctx.get("mv", RulesEngine.mana_value(spo)))
		## "the amount of mana spent to cast that spell", the one it targeted (Mana Sculpt)
		"TARGET_SPENT":
			base = maxi(0, _target_was(entry, int(d.get("target", 0)), "spent", 0))
		"TARGET_MV":
			var mi := int(d.get("target", 0))
			if _target_was(entry, mi, "mv", -1) >= 0:
				## (a spell on the stack: its target number is the stack's, not a card's)
				base = _target_was(entry, mi, "mv", 0)
			elif mi >= 0 and mi < entry.targets.size():
				var mo: GameObject = engine.state.objects.get(int(entry.targets[mi]))
				if mo != null and mo.definition is CardDefinition:
					base = (mo.definition as CardDefinition).cmc
				elif entry.ctx.has("target_mv"):
					base = int(entry.ctx["target_mv"])
				elif mi < (entry.ctx.get("target_mvs", []) as Array).size():
					base = int((entry.ctx["target_mvs"] as Array)[mi])
		_:
			var further: Variant = HemEffects.value(self, engine, entry, source, d)
			if further == null and expr != "":
				push_error("Unknown amount: %s" % str(d))
			base = int(further) if further != null else 0
	if d.has("div"):
		base = (base + (maxi(1, int(d["div"])) - 1 if bool(d.get("up", false)) else 0)) / maxi(1, int(d["div"]))
	## ("X damage divided evenly, rounded down, among ...": how many it's divided among)
	if d.has("share"):
		base /= maxi(1, _value(engine, entry, source, d["share"]))
	return base * int(d.get("mult", 1)) + int(d.get("add", 0))


## What a permanent was just before it is sacrificed: "the sacrificed creature's power / toughness / mana value".
func note_sacrificed(engine: RulesEngine, entry: StackEntry, o: GameObject) -> void:
	entry.ctx["sacrificed_power"] = engine.power_of(o)
	entry.ctx["sacrificed_toughness"] = engine.toughness_of(o)
	entry.ctx["sacrificed_mv"] = (o.definition as CardDefinition).cmc if o.definition is CardDefinition else 0
	entry.ctx["paid_types"] = [engine.layers.type_words(engine.state, o)]
	(entry.ctx.get_or_add("sac_objs", []) as Array).append(o)


## The source as a reference for queries; a stand-in with the right controller if it is gone.
func _ref(entry: StackEntry, source: GameObject) -> GameObject:
	## (something another player does, seat_effects.gd: the same source, but "you" is that player)
	var seat := entry.ctx.has("as_seat") and source != null and source.controller_id != entry.controller_id
	## (a card name chosen for this spell or ability only, name_effects.gd)
	var named := str(entry.ctx.get("named", ""))
	if source != null and not seat and named == "":
		return source
	var ghost := GameObject.new()
	if source != null:
		for p in source.get_property_list():
			if int(p.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE and str(p.name) != "game":
				ghost.set(str(p.name), source.get(str(p.name)))
		ghost.game = source.game
	else:
		ghost.object_id = entry.source_id
		ghost.owner_id = entry.controller_id
		ghost.attached_to = AttachEffects.host_of(entry, null)
	if named != "":
		ghost.chosen_name = named
	ghost.controller_id = entry.controller_id if seat or source == null else source.controller_id
	return ghost


## "The player with the most life": MOST_LIFE, LEAST_LIFE, MOST_HAND (cards in hand) or MOST_<type or subtype> (permanents they control).
## Nobody when players are tied.
func _leader(engine: RulesEngine, who: String) -> Array:
	return LayerManager.IfRules.leader_of(engine.state, who)


func _players_for(engine: RulesEngine, entry: StackEntry, who: String) -> Array:
	var out: Array = []
	## the ones who didn't pay ("each opponent loses 3 life unless they ...", CardEffects._pay_costs); one player by seat
	if who == "UNPAID":
		return (entry.ctx.get("unpaid", []) as Array).filter(func(u) -> bool: return not engine.state.players[int(u)].lost)
	## (whoever controlled the spell this just countered)
	if who == "COUNTERED_SEAT":
		return [int(entry.ctx["countered_seat"])] if entry.ctx.has("countered_seat") else []
	if who.begins_with("PID_"):
		return [int(who.substr(4))]
	## ("each opponent who has three or more poison counters")
	if who.begins_with("SICK_"):
		for sp in engine.state.players:
			if sp.player_id != entry.controller_id and not sp.lost and sp.poison >= int(who.substr(5)):
				out.append(sp.player_id)
		return out
	## ("each of its controller's opponents": of the creature that died)
	if who == "TRIGGER_FOES":
		var about: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
		for tf in engine.state.players:
			if (about != null or entry.ctx.has("player_id")) and tf.player_id != int(entry.ctx.get("player_id", about.controller_id if about != null else -1)) and not tf.lost:
				out.append(tf.player_id)
		return out
	if who in ["AGREED", "DISAGREED", "NO_VOTES"]:
		return DiceEffects.voters(engine, entry, who)
	## ("each opponent who lost 3 or more life this turn")
	if who.begins_with("BLED_"):
		for bp in engine.state.players:
			if bp.player_id != entry.controller_id and not bp.lost and bp.life_lost_this_turn >= int(who.substr(5)):
				out.append(bp.player_id)
		return out
	if who in ["FRIENDS", "FOES"]:
		if not entry.ctx.has("friends"):
			return []
		for fp in engine.state.players:
			if not fp.lost and (entry.ctx["friends"] as Array).has(fp.player_id) == (who == "FRIENDS"):
				out.append(fp.player_id)
		return out
	if who == "EXILED_OWNER":
		return PlayEffects.owners(self, engine, entry)
	## ("the top of its owner's library": of what the trigger is about, as it was)
	if who == "EVENT_OWNER":
		var about_id := int(entry.ctx.get("object_id", 0))
		var whose: GameObject = engine.state.objects.get(about_id)
		if whose == null:
			whose = engine.as_it_left(about_id).get("old")
		return [whose.owner_id] if whose != null and not engine.state.players[whose.owner_id].lost else []
	if who == "HURT":
		return HurtEffects.players(engine, entry)
	if who.begins_with("MOST_") or who.begins_with("LEAST_"):
		return _leader(engine, who)
	if who in ["ATTACKED_BY_ME", "HOST_PLAYER", "ATTACKING_FOES", "BITTEN", "LIKE_DISCARD", "CLASHED", "DEALER_SEAT", "RANDOM_FOE"]:
		return HemEffects.NookEffects.BrimEffects.CrestEffects.DuneEffects.MireEffects.LarkEffects.WrenEffects.players(engine, entry, who)
	## "TARGET_<n>": the player chosen for target slot n ("target player draws two cards").
	## "CONTROLLER_OF_TARGET_<n>": whoever controls the permanent chosen for target slot n (Star Athlete, Enchanter's Bane).
	if who.begins_with("CONTROLLER_OF_TARGET_"):
		var cslot := int(who.substr(21))
		if cslot >= 0 and cslot < entry.targets.size():
			## ("that player or that permanent's controller": any target)
			var cpl0 := TargetingManager.decode_player(int(entry.targets[cslot]))
			if cpl0 >= 0:
				return [cpl0] if not engine.state.players[cpl0].lost else []
			var cobj: GameObject = engine.state.objects.get(int(entry.targets[cslot]))
			## ("Gain control of target nonland permanent an opponent controls. That opponent draws three cards.": who had it)
			var changed_hands := cobj != null and (entry.ctx.get("gained_ids", []) as Array).has(cobj.object_id)
			if cobj != null and not changed_hands and cobj.zone == EngineEnums.ZoneId.BATTLEFIELD and cobj.controller_id >= 0 and cobj.controller_id < engine.state.players.size() and not engine.state.players[cobj.controller_id].lost:
				out.append(cobj.controller_id)
			elif (entry.ctx.get("t_seen", {}) as Dictionary).has(cslot) or entry.ctx.has("target_controller"):
				## The target already left (destroyed, exiled): "its controller" is who controlled it then.
				var gone_ctrl := _target_was(entry, cslot, "first" if changed_hands else "controller", int(entry.ctx.get("target_controller", -1)))
				if gone_ctrl >= 0 and gone_ctrl < engine.state.players.size() and not engine.state.players[gone_ctrl].lost:
					out.append(gone_ctrl)
		return out
	## "~'s owner shuffles him into their library and draws three cards."
	## ("its owner draws that many cards and each other player loses that much life")
	if who == "NOT_OWNER":
		var own_by: Array = _players_for(engine, entry, "SOURCE_OWNER")
		for np in engine.state.players:
			if not np.lost and not own_by.has(np.player_id):
				out.append(np.player_id)
		return out
	if who == "SOURCE_OWNER":
		var mine: GameObject = engine.state.objects.get(entry.source_id)
		out.append(int(entry.ctx.get("source_owner", mine.owner_id if mine != null else entry.controller_id)))
		return out
	## "OWNER_OF_TARGET_<n>": "Return target permanent to its owner's hand. Then that player discards a card."
	if who.begins_with("OWNER_OF_TARGET_"):
		var oslot := int(who.substr(16))
		var oobj: GameObject = engine.state.objects.get(int(entry.targets[oslot])) if oslot >= 0 and oslot < entry.targets.size() else null
		var opid := oobj.owner_id if oobj != null else _target_was(entry, oslot, "owner", -1)
		if opid >= 0 and opid < engine.state.players.size() and not engine.state.players[opid].lost:
			out.append(opid)
		return out
	## "that player" after a target was chosen and affected: its controller (Suspended Sentence: "that player loses 3 life").
	## "that player" after "choose an opponent at random".
	## "the chosen player" (As ~ enters, choose a player: True-Name Nemesis, Stuffy Doll, Saskia)
	if who == "CHOSEN_PLAYER":
		var csrc: GameObject = engine.state.objects.get(entry.source_id)
		var cpl := csrc.chosen_player if csrc != null else -1
		if cpl >= 0 and cpl < engine.state.players.size() and not engine.state.players[cpl].lost:
			out.append(cpl)
		return out
	## ("An opponent chooses ...": which one is asked in a bigger game, CR 608.2d; in a duel there's one)
	if who == "OPPONENT":
		var rival := engine.next_opponent(entry.controller_id)
		return [rival] if rival >= 0 and not engine.state.players[rival].lost else []
	if who == "CHOSEN_OPPONENT":
		var cop := int(entry.ctx.get("chosen_opponent", -1))
		if cop >= 0 and cop < engine.state.players.size() and not engine.state.players[cop].lost:
			out.append(cop)
		return out
	if who == "TARGET_CONTROLLER":
		var tcp := int(entry.ctx.get("target_controller", -1))
		if tcp < 0:
			for tk in (entry.ctx.get("t_seen", {}) as Dictionary):
				tcp = _target_was(entry, int(tk), "controller", -1)
		## ("Target opponent reveals their hand. ... they lose 1 life": the player is the target)
		if tcp < 0:
			for seat in entry.targets:
				tcp = maxi(tcp, TargetingManager.decode_player(int(seat)))
		if tcp < 0 and entry.targets.is_empty() and entry.ctx.has("object_id"):
			tcp = int(entry.ctx.get("player_id", -1))
		if tcp >= 0 and tcp < engine.state.players.size() and not engine.state.players[tcp].lost:
			out.append(tcp)
		return out
	## "~'s controller loses 2 life", whoever activated the ability
	if who == "HOLDER":
		var held: GameObject = engine.state.objects.get(entry.source_id)
		var by := held.controller_id if held != null and held.controller_id >= 0 else entry.controller_id
		return [by] if not engine.state.players[by].lost else []
	## The enchanted player (a Curse, for effects that aren't about what set the trigger off)
	if who == "HOST_SEAT":
		var worn: GameObject = engine.state.objects.get(entry.source_id)
		var on := TargetingManager.decode_player(worn.attached_to) if worn != null and worn.attached_to != 0 else -1
		return [on] if on >= 0 and on < engine.state.players.size() and not engine.state.players[on].lost else []
	## "destroy enchanted land and ~ deals 2 damage to that land's controller"
	if who == "HOST_CONTROLLER":
		var hid := AttachEffects.host_of(entry, engine.state.objects.get(entry.source_id))
		var hosted: GameObject = engine.state.objects.get(hid)
		var hcp := int(entry.ctx.get("host_controller", hosted.controller_id if hosted != null else -1))
		if hcp >= 0 and hcp < engine.state.players.size() and not engine.state.players[hcp].lost:
			out.append(hcp)
		return out
	## "that source's controller": whoever controlled the source of the damage that set the trigger off.
	if who == "DAMAGE_SOURCE_CONTROLLER":
		var dsc := int(entry.ctx.get("source_controller", -1))
		if dsc >= 0 and dsc < engine.state.players.size() and not engine.state.players[dsc].lost:
			out.append(dsc)
		return out
	## "that player": the player whose event set the trigger off (a draw, a life change).
	## ("each of that player's opponents")
	if who == "TRIGGER_FOES":
		for foe in engine.state.players:
			if foe.player_id != int(entry.ctx.get("player_id", -1)) and not foe.lost:
				out.append(foe.player_id)
		return out
	if who == "TRIGGER_PLAYER":
		var tpid := int(entry.ctx.get("player_id", -1))
		if tpid >= 0 and tpid < engine.state.players.size() and not engine.state.players[tpid].lost:
			out.append(tpid)
		return out
	if who.begins_with("TARGET_"):
		var slot := int(who.substr(7))
		if slot >= 0 and slot < entry.targets.size():
			var tp := TargetingManager.decode_player(int(entry.targets[slot]))
			if tp >= 0 and tp < engine.state.players.size() and not engine.state.players[tp].lost:
				out.append(tp)
		return out
	for p in engine.state.players:
		if p.lost:
			continue
		match who:
			"ACTIVE":
				if p.player_id == engine.state.active_player_id:
					out.append(p.player_id)
			## "each player who controls a permanent named ~"
			"HOLDS_SAME_NAME":
				var namesake: GameObject = engine.state.objects.get(entry.source_id)
				if namesake != null and namesake.definition is CardDefinition and engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids.any(func(nid: Variant) -> bool:
						var no: GameObject = engine.state.objects.get(int(nid))
						return no != null and no.controller_id == p.player_id and no.definition is CardDefinition and not no.face_down \
							and Query.same_name(no, namesake)):
					out.append(p.player_id)
			"DEFENDER":
				## The player the source is attacking or dealt combat damage to (afflict, ingest, poisonous).
				var dfd := int(entry.ctx.get("defender", engine.defender_of(entry.source_id)))
				if p.player_id == dfd:
					out.append(p.player_id)
			"EACH_OPPONENT":
				if p.player_id != entry.controller_id:
					out.append(p.player_id)
			"EACH_OTHER_PLAYER":
				## "Whenever a player ..., each other player ...": everyone but the one who set it off.
				if p.player_id != int(entry.ctx.get("player_id", entry.controller_id)):
					out.append(p.player_id)
			"EACH_OTHER_OPPONENT":
				## "each other opponent": every opponent except the one whose event set the trigger off.
				var spared_opp := int(entry.ctx.get("defender", entry.ctx.get("player_id", -1)))
				if p.player_id != entry.controller_id and p.player_id != spared_opp:
					out.append(p.player_id)
			"EACH_PLAYER":
				out.append(p.player_id)
			_:
				if p.player_id == entry.controller_id:
					out.append(p.player_id)
					if not who in ["CONTROLLER", "YOU", ""]:
						push_error("Unknown player word: %s" % who)
	return out


## Battlefield objects matching a query, read from the source's side ("you control").
## "Players can't gain life" / "Your opponents can't gain life" (Rampaging Ferocidon, The Lord of Pain).
## "If you would gain life, you gain that much life plus 1 instead." (Angel of Vitality): the extra life from your replacements.
func life_gain_bonus(engine: RulesEngine, pid: int) -> int:
	var bonus := 0
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return 0
	for oid in bf.sources():
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or o.controller_id != pid or not (o.definition is CardDefinition):
			continue
		for a in (o.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and ab.speaks(o, "life_gain_plus"):
				bonus += int(ab.static_spec["life_gain_plus"])
	return bonus


## "If you would gain life, you gain twice that much life instead" (Hatsune Miku's lifegain doublers).
func life_gain_mult(engine: RulesEngine, pid: int) -> int:
	var mult := 1
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return 1
	for oid in bf.sources():
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or o.controller_id != pid or not (o.definition is CardDefinition):
			continue
		for a in (o.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and ab.speaks(o, "life_gain_mult"):
				mult *= int(ab.static_spec["life_gain_mult"])
	return mult


func life_gain_blocked(engine: RulesEngine, pid: int) -> bool:
	if int(engine.state.turn_marks.get("no_life_gain_%d" % pid, -1)) >= engine.state.turn_number or engine.player_held(pid, "life"):
		return true
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return false
	for oid in bf.sources():
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or not (o.definition is CardDefinition):
			continue
		for a in (o.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab == null or ab.kind != &"STATIC" or not ab.speaks(o, "no_life_gain"):
				continue
			var who := str(ab.static_spec["no_life_gain"])
			if who == "ALL" or (who == "OPPONENTS" and o.controller_id != pid) or (who == "ENCHANTED" and o.attached_to == TargetingManager.PLAYER_ID_BASE + pid):
				return true
	return false


## The objects of a query in whatever zone it names ("the greatest mana value among cards in your graveyard"); the battlefield else.
func _pool(engine: RulesEngine, entry: StackEntry, source: GameObject, query: Dictionary) -> Array:
	var zone_id := Query._zone_id(str(query.get("zone", "BATTLEFIELD")))
	if zone_id == EngineEnums.ZoneId.BATTLEFIELD:
		return _each(engine, entry, source, query)
	var out: Array = []
	var ref := _ref(entry, source)
	var whose := str(query.get("owners", "YOU"))
	for p in engine.state.players:
		if whose != "ALL" and (p.player_id == entry.controller_id) != (whose == "YOU"):
			continue
		var z: Zone = engine.state.zones.get_zone(zone_id, p.player_id)
		for id in (z.object_ids if z != null else []):
			var o: GameObject = engine.state.objects.get(id)
			if o != null and Query._matches(o, ref, query):
				out.append(o)
	return out


## "Target creature gets +2/+1. Each other creature you control gets +1/+1": `but_target` is the slot of the one it's other than.
static func settled_query(entry: StackEntry, query: Dictionary) -> Dictionary:
	if not query.has("but_target") and not bool(query.get("except_created", false)) and not query.has("not_event") \
			and not ["cards", "landed", "aimed", "event_group", "card_type", "like_paid", "like_event", "not_paid", "named_type", "unnamed_type", "off_color", "seat_type", "on_player"].any(func(k: String) -> bool: return query.has(k)) \
			and not (query.get("fought") is Dictionary and (query["fought"] as Dictionary).has("target")):
		return query
	var out := query.duplicate()
	## (what proliferating just put counters on)
	if str(query.get("cards", "")) == "PROLIFERATED":
		out.erase("cards")
		out["ids"] = entry.ctx.get("proliferated", [])
	## ("gain control of those permanents": what the spell the event is about targets)
	if query.has("aimed"):
		out.erase("aimed")
		## (what the trigger's spell is aimed at; in a spell's own words, what it's aimed at itself)
		out["ids"] = entry.ctx["aimed_ids"] if entry.ctx.has("aimed_ids") else entry.targets.map(func(tid: Variant) -> int: return int(tid))
	## ("They gain decayed.": the cards that were just put onto the battlefield)
	if query.has("landed"):
		out.erase("landed")
		out["ids"] = entry.ctx.get("landed_ids", [])
	## "a permanent they control that shares a card type with the sacrificed permanent"
	if query.has("like_paid"):
		out.erase("like_paid")
		var kinds: Array = []
		for used in entry.ctx.get("tally_cost", []):
			for kind in ["artifact", "battle", "creature", "enchantment", "land", "planeswalker"]:
				if used is GameObject and (used as GameObject).definition is CardDefinition and ((used as GameObject).definition as CardDefinition).type_line.to_lower().contains(kind):
					kinds.append(kind)
		out["type_any"] = kinds
	## "a permanent of their choice that shares a card type with it": the one the event is about, as it was
	## (all the objects the event is about: "tap those creatures")
	if query.has("event_group"):
		out.erase("event_group")
		out["ids"] = entry.ctx.get("object_ids", [])
	## ("card of the chosen type", chosen by CHOOSE_KIND)
	if query.has("card_type"):
		out.erase("card_type")
		out["type"] = str(entry.ctx.get("card_type", "none"))
	if query.has("like_event"):
		out.erase("like_event")
		var it: Variant = entry.ctx.get("was")
		out["type_any"] = HemEffects.NookEffects.BrimEffects.CrestEffects.kinds_of(it if it is GameObject else null).map(func(k: String) -> String: return k.to_lower())
	## "all other ... cards from your graveyard": not what was just sacrificed or paid
	if query.has("not_paid"):
		out.erase("not_paid")
		out["not_from"] = ((entry.ctx.get("tally_cost", []) as Array) + (entry.ctx.get("sac_objs", []) as Array)).filter(func(o: Variant) -> bool: return o is GameObject) \
			.map(func(o: GameObject) -> int: return o.object_id)
	## What each player named (NookEffects SEATS_NAME): creatures of none of the types, permanents that aren't only their controller's color,
	## cards of their owner's type
	var said: Dictionary = entry.ctx.get("seat_words", {})
	if query.has("unnamed_type"):
		out.erase("unnamed_type")
		out["none"] = (out.get("none", []) as Array) + [{"subtype_any": said.values()}]
	if query.has("named_type"):
		out.erase("named_type")
		out["subtype_any"] = said.values()
	if query.has("off_color"):
		out["off_color"] = said
	if query.has("seat_type"):
		out["seat_type"] = said
	## "Curses attached to that player"
	if str(query.get("on_player", "")) == "TRIGGER_PLAYER":
		out["on_player"] = int(entry.ctx.get("player_id", -1))
	## ("all creatures that were blocked by that creature this turn")
	if query.get("fought") is Dictionary and (query["fought"] as Dictionary).has("target"):
		var how: Dictionary = (query["fought"] as Dictionary).duplicate()
		var whom := int(how["target"])
		how.erase("target")
		how["id"] = int(entry.targets[whom]) if whom < entry.targets.size() else 0
		out["fought"] = how
	## ("Whenever a permanent enters, destroy all other permanents with that name.")
	if query.has("not_event"):
		out.erase("not_event")
		out["not_id"] = int(entry.ctx.get("object_id", 0))
	## ("Create a token ... Then exile all other Nightmare tokens you control.": other than what it just made)
	if bool(query.get("except_created", false)):
		out["not_ids"] = entry.ctx.get("created_ids", [])
	out.erase("but_target")
	var slot := int(query.get("but_target", -1))
	if slot >= 0 and slot < entry.targets.size():
		out["not_id"] = int(entry.targets[slot])
	return out


## "... that share a creature type with it": `kin_of` SELF / HOST / EVENT / SACRIFICED as the types meant (Query `kin`; "*" for every type).
func _kin(engine: RulesEngine, entry: StackEntry, source: GameObject, query: Dictionary) -> Dictionary:
	## "Creatures that share a color with equipped creature"
	if str(query.get("hue_of", "")) in ["HOST", "EVENT"]:
		var worn: GameObject = engine.state.objects.get(AttachEffects.host_of(entry, source))
		var hued := query.duplicate()
		## ("whenever a creature enters, destroy all other creatures that share a color with it")
		if str(query["hue_of"]) == "EVENT":
			worn = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			hued["not_id"] = int(entry.ctx.get("object_id", 0))
		hued.erase("hue_of")
		var hues: Array = Array(worn.colors_now()) if worn != null else []
		hued["any"] = hues.map(func(c: Variant) -> Dictionary: return {"color": str(c)}) if not hues.is_empty() else [{"color": "none"}]
		return hued
	if not query.has("kin_of") and not query.has("not_kin_of"):
		return query
	var out := query.duplicate()
	var never := query.has("not_kin_of")
	var line := ""
	var every := false
	var other: GameObject = null
	match str(query.get("kin_of", query.get("not_kin_of"))):
		"SELF":
			other = source
		"HOST":
			other = engine.state.objects.get(AttachEffects.host_of(entry, source))
		"EVENT":
			other = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			if other == null or other.zone != EngineEnums.ZoneId.BATTLEFIELD:
				other = entry.ctx["was"] if entry.ctx.get("was") is GameObject else other
		"EXILED":
			var out_defs: Array = entry.ctx.get("exiled_defs", [])
			if not out_defs.is_empty() and out_defs[-1] is CardDefinition:
				line = (out_defs[-1] as CardDefinition).type_line
				every = Query.prints_changeling(out_defs[-1])
		## ("a creature card that doesn't share a creature type with a creature you control")
		"YOURS":
			for own in _permanents_of(engine, entry.controller_id, ""):
				if engine.is_creature_now(own):
					line = "%s %s" % [line if line != "" else "Creature —", " ".join(PackedStringArray(Array(engine.layers.snapshot(engine.state, own).get("subtypes", PackedStringArray()))))]
					every = every or engine.layers.every_type(engine.state, own)
		"SACRIFICED":
			## (sacrificed to pay, or by this ability itself)
			var given: Array = entry.ctx.get("sac_ids", [entry.ctx.get("sac_id", 0)]) + (entry.ctx.get("sac_objs", []) as Array).map(func(o: GameObject) -> int: return o.object_id)
			for e in engine.state.log.since(engine.state.turn_seq):
				var pay: Dictionary = (e as GameEvent).payload
				if (e as GameEvent).type == EngineEnums.EventType.ZONE_CHANGE and given.has(int(pay.get("from_id", 0))) and int(pay.get("from_zone", -1)) == EngineEnums.ZoneId.BATTLEFIELD:
					var was_now: Dictionary = (pay.get("lki", {}) as Dictionary).get("now", {})
					line = str(was_now.get("type_line", (pay["definition"] as CardDefinition).type_line if pay.get("definition") is CardDefinition else ""))
					every = bool(was_now.get("every_type", false))
	if str(query.get("kin_of", "")).begins_with("TARGET_"):
		var aimed := int(str(query["kin_of"]).trim_prefix("TARGET_"))
		other = engine.state.objects.get(int(entry.targets[aimed])) if aimed < entry.targets.size() else null
	if other != null:
		line = engine.layers.line_now(engine.state, other)
		every = engine.layers.every_type(engine.state, other)
	var words: Array = ["*"] if every else Array(Query._subtype_words(line)).filter(func(w: String) -> bool: return SubtypeDb.is_creature_type(w))
	out.erase("kin_of")
	out.erase("not_kin_of")
	if never:
		out["none"] = (out.get("none", []) as Array) + [{"kin": words}]
	else:
		out["kin"] = words
	return out


func _each(engine: RulesEngine, entry: StackEntry, source: GameObject, query: Variant) -> Array:
	var out: Array = []
	if not (query is Dictionary):
		return out
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return out
	var ref := _ref(entry, source)
	query = _kin(engine, entry, source, settled_query(entry, query as Dictionary))
	## "Sacrifice ~: Enchanted creature and other creatures that share a creature type with it ...": not the one ~ was on
	if bool((query as Dictionary).get("not_host", false)) and (source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD):
		var beside: Dictionary = (query as Dictionary).duplicate()
		beside.erase("not_host")
		var was_on := AttachEffects.host_of(entry, source)
		return _each(engine, entry, source, beside).filter(func(o: GameObject) -> bool: return o.object_id != was_on)
	## "Each player chooses a creature they control. Destroy the rest.": the chosen ones, or all the others (EACH_PICKS)
	if (query as Dictionary).has("picked"):
		var others: Dictionary = (query as Dictionary).duplicate()
		var want := bool(others["picked"])
		others.erase("picked")
		var chosen: Array = entry.ctx.get("picked_ids", [])
		return _each(engine, entry, source, others).filter(func(o: GameObject) -> bool: return chosen.has(o.object_id) == want)
	## "Each creature that convoked ~": tapped to pay for it (KeywordRules.pay_extras)
	if (query as Dictionary).has("convoked_it"):
		var plain: Dictionary = (query as Dictionary).duplicate()
		plain.erase("convoked_it")
		var paid_for := [entry.object_id, entry.source_id, source.linked_from if source != null else 0]
		return _each(engine, entry, source, plain).filter(func(o: GameObject) -> bool: return paid_for.has(int(o.marks.get("convoked_for", -1))))
	## "Destroy all Equipment attached to that creature."
	if (query as Dictionary).has("on"):
		query = (query as Dictionary).duplicate()
		query["on_ids"] = AttachEffects.meant(self, engine, entry, source, query["on"])
		query.erase("on")
	## "Return all creature cards from your graveyard to the battlefield. They gain haste.": what this ability put there
	if bool((query as Dictionary).get("just_moved", false)):
		var rest: Dictionary = (query as Dictionary).duplicate()
		rest.erase("just_moved")
		for mid in entry.ctx.get("moved_ids", []):
			var mo: GameObject = engine.state.objects.get(int(mid))
			if mo != null and mo.zone == EngineEnums.ZoneId.BATTLEFIELD and not out.has(mo) and Query._matches(mo, ref, rest):
				out.append(mo)
		return out
	## "Creatures dealt damage this way can't block this turn."
	if bool((query as Dictionary).get("hurt", false)):
		var other_words: Dictionary = (query as Dictionary).duplicate()
		other_words.erase("hurt")
		return HurtEffects.objects(entry, ref, other_words, true)
	## "Whenever one or more creatures you control attack, you may exile one of them": what the trigger is about
	if bool((query as Dictionary).get("event", false)):
		for vid in MoreEffects.event_objects(engine, entry):
			out.append(engine.state.objects[vid])
		return out
	## "Gain control of all creatures target opponent controls until end of turn. Untap those creatures.": the ones just gained
	if bool((query as Dictionary).get("just_gained", false)):
		for gid in entry.ctx.get("gained_ids", []):
			var g: GameObject = engine.state.objects.get(int(gid))
			if g != null and g.zone == EngineEnums.ZoneId.BATTLEFIELD:
				out.append(g)
		return out
	## "Tap all creatures target player controls." (Dawnglare Invoker): "controller": "TARGET_n" is that targeted player.
	var qown := str((query as Dictionary).get("owner", ""))
	if qown.begins_with("TARGET_"):
		var ospot := int(qown.substr(7))
		var opid := TargetingManager.decode_player(int(entry.targets[ospot])) if ospot < entry.targets.size() else -1
		if opid < 0:
			return out
		query = (query as Dictionary).duplicate()
		query.erase("owner")
		query["owner_id"] = opid
	var qctrl := str((query as Dictionary).get("controller", ""))
	if qctrl.begins_with("TARGET_"):
		var tslot := int(qctrl.substr(7))
		var tpid := TargetingManager.decode_player(int(entry.targets[tslot])) if tslot >= 0 and tslot < entry.targets.size() else -1
		if tpid < 0:
			return out
		query = (query as Dictionary).duplicate()
		query.erase("controller")
		query["controller_id"] = tpid
	## "... to each creature that player controls" (Balefire Dragon): the player the trigger is about.
	elif qctrl in ["TRIGGER_PLAYER", "DEFENDER"] or qctrl.begins_with("CONTROLLER_OF_TARGET_") or qctrl.begins_with("OWNER_OF_TARGET_"):
		var trp: Array = _players_for(engine, entry, qctrl)
		if trp.is_empty():
			return out
		query = (query as Dictionary).duplicate()
		query.erase("controller")
		query["controller_id"] = int(trp[0])
	## "~ deals 2 damage to target creature and each other creature that shares a color with it."
	if (query as Dictionary).has("hue_of"):
		query = (query as Dictionary).duplicate()
		var hue_slot := int(query["hue_of"])
		query.erase("hue_of")
		var hued: GameObject = engine.state.objects.get(int(entry.targets[hue_slot])) if hue_slot < entry.targets.size() else null
		if hued == null:
			return out
		var hues: Array = []
		for hue in hued.colors_now():
			hues.append({"color": str(hue)})
		if hues.is_empty():
			return out
		query["all"] = (query.get("all", []) as Array) + [{"any": hues}]
	## "... target creature and all other creatures with the same name as that creature": the target, whatever it is now, and the others with
	## its name (just the target when it has none)
	var alike := str((query as Dictionary).get("same_name_as", ""))
	var the_one := 0
	if alike != "":
		var alike_slot := int(alike.substr(7))
		the_one = int(entry.targets[alike_slot]) if alike_slot < entry.targets.size() else 0
		query = (query as Dictionary).duplicate()
		query.erase("same_name_as")
		query["name"] = SearchEffects._name_meant(engine, entry, source, alike)
	for oid in bf.object_ids.duplicate():
		var obj: GameObject = engine.state.objects.get(oid)
		if alike != "" and (int(oid) == the_one or str(query["name"]) == ""):
			if int(oid) == the_one and obj != null and int((query as Dictionary).get("not_id", 0)) != the_one:
				out.append(obj)
			continue
		if obj != null and Query._matches(obj, ref, query):
			if not TargetingManager.combat_ok(engine, obj, query as Dictionary):
				continue
			out.append(obj)
	return out


func _is_attacking(engine: RulesEngine, obj: GameObject) -> bool:
	return engine.state.combat is CombatState and (engine.state.combat as CombatState).attacker_ids.has(obj.object_id)


## What an effect acts on: the source itself ("self"), every object matching "each", or its target.
func _affected(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> Array:
	if bool(fx.params.get("self", false)):
		if source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD:
			return [source]
		return []
	if fx.params.has("each"):
		return _each(engine, entry, source, fx.params["each"])
	if fx.params.has("obj"):
		var named_obj: GameObject = engine.state.objects.get(int(fx.params["obj"]))
		return [named_obj] if named_obj != null and named_obj.zone == EngineEnums.ZoneId.BATTLEFIELD else []
	## "Enchanted creature gets +1/+1 until end of turn" on an Aura or Equipment: what the source is attached to.
	if bool(fx.params.get("attached", false)):
		var host: GameObject = engine.state.objects.get(AttachEffects.host_of(entry, source))
		return [host] if host != null and host.zone == EngineEnums.ZoneId.BATTLEFIELD else []
	## The tokens an earlier effect of this ability just made ("Create a 1/1 red Goblin creature token. That token gains haste until
	## end of turn and attacks this combat if able.")
	if bool(fx.params.get("created", false)):
		var made: Array = []
		for cid in entry.ctx.get("created_ids", []):
			var co: GameObject = engine.state.objects.get(int(cid))
			if co != null and co.zone == EngineEnums.ZoneId.BATTLEFIELD:
				made.append(co)
		return made
	## The card just put onto the battlefield by an earlier effect of this ability ("If it's an Angel, put two counters on it").
	if bool(fx.params.get("moved", false)):
		var mv_obj: GameObject = engine.state.objects.get(int(entry.ctx.get("last_moved", 0)))
		return [mv_obj] if mv_obj != null and mv_obj.zone == EngineEnums.ZoneId.BATTLEFIELD else []
	## The creature that set the trigger off (exalted: the lone attacker).
	if bool(fx.params.get("trigger_object", false)):
		var trig: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
		## (a spell just cast that "gains" something keeps it as the permanent it becomes, CR 400.7a)
		if trig != null and trig.zone == EngineEnums.ZoneId.STACK and fx.kind == "PUMP" and trig.definition is CardDefinition \
				and (trig.definition as CardDefinition).is_permanent_type():
			return [trig]
		return [trig] if trig != null and trig.zone == EngineEnums.ZoneId.BATTLEFIELD else []
	var idx := int(fx.params.get("target", 0))
	if idx < 0 or idx >= entry.targets.size():
		return []
	## ("Target spell becomes colorless.")
	if bool(fx.params.get("spell_target", false)) and engine.state.stack is MagicStack:
		for on_it in (engine.state.stack as MagicStack).entries:
			if (on_it as StackEntry).stack_id == int(entry.targets[idx]):
				var its_card: GameObject = engine.state.objects.get((on_it as StackEntry).object_id)
				return [its_card] if its_card != null else []
		return []
	## ("Target spell or permanent becomes blue.")
	if bool(fx.params.get("spell_too", false)) and int(entry.targets[idx]) >= TargetingManager.STACK_ID_BASE and engine.state.stack is MagicStack:
		for se in (engine.state.stack as MagicStack).entries:
			if (se as StackEntry).stack_id == int(entry.targets[idx]) - TargetingManager.STACK_ID_BASE:
				var spell: GameObject = engine.state.objects.get((se as StackEntry).object_id)
				return [spell] if spell != null else []
		return []
	var obj: GameObject = engine.state.objects.get(int(entry.targets[idx]))
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return []
	return [obj]


## Who does the effect: its controller, or "the target's controller" for "Its controller creates / may search".
func _acting_player(entry: StackEntry, fx: AbilityEffect) -> int:
	if str(fx.params.get("for", "")) == "TARGET_CONTROLLER":
		## ("Whenever a land enters, its controller creates ...": nothing is a target, it's the land's controller)
		if not entry.ctx.has("target_controller") and entry.targets.is_empty() and entry.ctx.has("object_id"):
			return int(entry.ctx.get("player_id", entry.controller_id))
		return int(entry.ctx.get("target_controller", entry.controller_id))
	## "Target player creates two Treasure tokens": the player chosen in target slot n.
	var forp := str(fx.params.get("for", ""))
	if forp.begins_with("PID_"):
		return int(forp.substr(4))
	if forp == "TRIGGER_PLAYER" or forp.contains("OF_TARGET_"):
		var fps := _seen_player(entry, forp)
		if fps >= 0:
			return fps
	if forp.begins_with("TARGET_PLAYER_"):
		var tslot := int(forp.substr(14))
		if tslot >= 0 and tslot < entry.targets.size() and TargetingManager.decode_player(int(entry.targets[tslot])) >= 0:
			return TargetingManager.decode_player(int(entry.targets[tslot]))
	return entry.controller_id


## The one player "TRIGGER_PLAYER", "CONTROLLER_OF_TARGET_n" or "OWNER_OF_TARGET_n" stands for, from what this entry remembers; -1 for none.
func _seen_player(entry: StackEntry, who: String) -> int:
	if who == "TRIGGER_PLAYER":
		return int(entry.ctx.get("player_id", -1))
	return _target_was(entry, int(who.get_slice("_", who.get_slice_count("_") - 1)), "owner" if who.begins_with("OWNER") else "controller", -1)


## CREATE_TOKEN `of_each`: a token copy of every permanent (or, with a zone in the query, every card there) that matches, all found before the
## first is made. "For each creature token you control, create a token that's a copy of that creature." (Rhys the Redeemed)
func _copy_each(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var q: Dictionary = fx.params.get("of_each", {})
	var ones: Array = []
	if q.has("cards"):
		for c in PlayEffects._cards(self, engine, entry, str(q["cards"])):
			if not q.has("filter") or Query._matches(c, _ref(entry, source), q["filter"]):
				ones.append(c)
	elif q.has("zone"):
		var whose := str(q.get("owners", ""))
		q = q.duplicate()
		q.erase("owners")
		for p in engine.state.players:
			if (whose == "" and p.player_id != entry.controller_id) or (whose == "OPPONENTS" and p.player_id == entry.controller_id):
				continue
			var zone: Zone = engine.state.zones.get_zone(Query._zone_id(str(q["zone"])), p.player_id)
			for cid in (zone.object_ids if zone != null else []):
				var card: GameObject = engine.state.objects.get(cid)
				if card != null and Query._matches(card, _ref(entry, source), q) and not ones.has(card):
					ones.append(card)
	else:
		ones = _each(engine, entry, source, q)
	for one in ones:
		var made := AbilityEffect.new()
		made.kind = &"CREATE_TOKEN"
		made.params = {"copy_of": "ID_%d" % (one as GameObject).object_id, "count": 1}
		for k in ["except", "tapped", "attacking", "for"]:
			if fx.params.has(k):
				made.params[k] = fx.params[k]
		_create_tokens(engine, entry, source, made)


## What a copying effect copies (CR 707.2): {def, id} - `cref` as CREATE_TOKEN's `copy_of` and COPY_PERMANENT's `of` name it. Null while a question
## is waiting. What is gone is copied as it last was (CR 608.2h).
func _copy_model(engine: RulesEngine, entry: StackEntry, source: GameObject, cref: String, p: Dictionary, question: String) -> Variant:
	var def: CardDefinition = null
	var cid := 0
	if cref == "SELF":
		cid = entry.source_id
	elif cref == "HOST":
		## ("equipped creature": what the source is attached to)
		cid = AttachEffects.host_of(entry, source)
	elif cref == "TRIGGER_OBJECT":
		cid = int(entry.ctx.get("object_id", 0))
	elif cref == "PAID":
		## ("you may exile a creature card from your graveyard. If you do, create a token that's a copy of that card")
		cid = int(entry.ctx.get("paid_card", 0))
	elif cref.begins_with("ID_"):
		cid = int(cref.substr(3))
	elif cref == "SACRIFICED":
		cid = int(entry.ctx.get("sac_id", 0))
		## (sacrificed by the ability itself: "When you sacrifice an Aura this way, ... a copy of that Aura")
		var given: Array = entry.ctx.get("sac_objs", [])
		if cid == 0 and not given.is_empty():
			cid = (given[-1] as GameObject).object_id
	elif cref in ["CARD", "CARD_WITH"]:
		var gone := PlayEffects._cards(self, engine, entry, "WITH" if cref == "CARD_WITH" else "")
		cid = (gone[0] as GameObject).object_id if not gone.is_empty() else 0
	elif cref == "MOVED":
		cid = int(entry.ctx.get("last_moved", 0))
	## ("a copy of the blighted creature", also when it died of it)
	elif cref == "BLIGHTED":
		cid = int(entry.ctx.get("blighted", 0))
	elif cref == "PICKED":
		var found: Array = entry.ctx.get("picked_ids", [])
		cid = int(found[-1]) if not found.is_empty() else 0
	elif cref == "SHOWN":
		## ("Reveal the top card of your library. If it's a creature card, ~ becomes a copy of that card", wherever it is by now)
		var seen: Array = entry.ctx.get("shown", [])
		cid = int(seen[-1]) if not seen.is_empty() else 0
	elif cref == "FOUND":
		var those: Array = entry.ctx.get("shown_picked", [])
		cid = int(those[-1]) if not those.is_empty() else 0
	elif cref == "REVEALED":
		cid = int(entry.ctx.get("revealed_id", 0))
	elif cref == "CHOSEN":
		## "a token that's a copy of a nonlegendary enchantment you control": chosen now
		var could: Array = []
		for co in _each(engine, entry, source, p.get("choose", {})):
			could.append(_card_option(engine, (co as GameObject).object_id))
		if could.is_empty():
			return {"def": null, "id": 0}
		could.sort_custom(func(a, b) -> bool: return engine.targeting.auto_score(engine, int(a["value"]), entry.controller_id, false) > engine.targeting.auto_score(engine, int(b["value"]), entry.controller_id, false))
		var ans := _ask(engine, entry, entry.controller_id, "copy_%d" % entry.cursor, question, could, false) if could.size() > 1 else {"s": "auto"}
		if ans.s == "paused":
			return null
		cid = int(ans.value) if ans.s == "picked" else int((could[0] as Dictionary)["value"])
	elif cref.begins_with("TARGET_"):
		var cslot := int(cref.substr(7))
		if cslot >= 0 and cslot < entry.targets.size():
			cid = int(entry.targets[cslot])
	var csrc: GameObject = engine.state.objects.get(cid)
	if csrc != null and csrc.face_down and csrc.zone == EngineEnums.ZoneId.BATTLEFIELD:
		## (a face-down creature is a 2/2 with no name, CR 707.2, 708.2)
		def = tokens.from_spec({"p": "2", "t": "2", "colors": [], "subtypes": [], "keywords": [], "artifact": false})
	elif csrc != null and csrc.definition is CardDefinition:
		def = csrc.definition as CardDefinition
	elif engine.state.left_defs.get(cid) is CardDefinition:
		## ("Whenever a creature you control dies, create a token that's a copy of that creature": it's gone, CR 608.2h)
		def = engine.state.left_defs[cid] as CardDefinition
	elif cref.begins_with("TARGET_") and entry.ctx.get("target_definition") is CardDefinition:
		## The target was exiled earlier in this spell: its last known copiable values are used.
		def = entry.ctx["target_definition"] as CardDefinition
	return {"def": def, "id": cid}


func _create_tokens(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if fx.params.has("of_each"):
		_copy_each(engine, entry, source, fx)
		return
	var def: CardDefinition = null
	## "Create a token that's a copy of ~ / target creature / it" (CR 707.2): the token has the copiable values of the original.
	if fx.params.has("copy_of"):
		var model: Variant = _copy_model(engine, entry, source, str(fx.params["copy_of"]), fx.params, "Make a copy of which one?")
		if model == null:
			return
		def = (model as Dictionary).def as CardDefinition
		def = ZoneManager.Rooms.copiable(def)
		## "... except it's 1/1 and it has flying": the exceptions are part of what the token is (CR 707.9b)
		if def != null and fx.params.get("except") is Dictionary:
			def = def.copy_def()
			ZoneManager.apply_copy_exceptions(def, fx.params["except"])
	elif fx.params.has("spec"):
		var tspec: Dictionary = fx.params["spec"]
		## "Create a 2/2 creature token of the chosen color and type."
		if (tspec.get("colors", []) as Array).has("$chosen") or (tspec.get("subtypes", []) as Array).has("$chosen"):
			tspec = tspec.duplicate(true)
			if (tspec["colors"] as Array).has("$chosen"):
				tspec["colors"] = [source.chosen_color] if source != null and source.chosen_color != "" else []
			if (tspec["subtypes"] as Array).has("$chosen"):
				tspec["subtypes"] = [source.chosen_type] if source != null and source.chosen_type != "" else []
		## "an X/X blue Shark creature token, where X is that spell's mana value": the token's own power and toughness (CR 111.3), the
		## spell's X or a counted amount.
		if bool(fx.params.get("pt_x", false)) or fx.params.has("pt_amount"):
			var x_size := maxi(0, _value(engine, entry, source, fx.params.get("pt_amount", {"expr": "X"})))
			tspec = tspec.duplicate()
			var axis := str(fx.params.get("pt_axis", ""))
			if axis != "t":
				tspec["p"] = str(x_size)
			if axis != "p":
				tspec["t"] = str(x_size)
		## "Its power is equal to that creature's power and its toughness is equal to that creature's toughness."
		if fx.params.get("pt_each") is Array:
			tspec = tspec.duplicate()
			tspec["p"] = str(maxi(0, _value(engine, entry, source, fx.params["pt_each"][0])))
			tspec["t"] = str(maxi(0, _value(engine, entry, source, fx.params["pt_each"][1])))
		## ("... equal to the number of slime counters on Gutter Grime.": the permanent that makes it, by its number)
		var mark := "@%d" % entry.source_id
		if (tspec.get("rules", []) as Array).any(func(line: Variant) -> bool: return str(line).contains("@")):
			tspec = tspec.duplicate(true)
			tspec["rules"] = (tspec["rules"] as Array).map(func(line: Variant) -> String: return str(line).replace("@", mark))
		def = tokens.from_spec(tspec)
		if def.oracle_text.contains(mark):
			def.oracle_text = def.oracle_text.replace(mark, _name_of(engine, entry.source_id))
			for made in def.abilities:
				(made as Ability).text = (made as Ability).text.replace(mark, _name_of(engine, entry.source_id))
	else:
		def = tokens.definition_for(str(fx.params.get("token", "")))
	if def == null:
		return
	var n := _value(engine, entry, source, fx.params.get("count", 1))
	## One maker, or every player ("Each player creates a 1/1 green Plant creature token").
	var makers: Array = [_acting_player(entry, fx)]
	if str(fx.params.get("for", "")) == "EACH_PLAYER":
		makers = []
		for tp in engine.state.players:
			if not tp.lost:
				makers.append(tp.player_id)
	elif str(fx.params.get("for", "")) == "EACH_PLAYER_EXCEPT_TARGET_CONTROLLER":
		makers = []
		for tp2 in engine.state.players:
			if not tp2.lost and tp2.player_id != int(entry.ctx.get("target_controller", -1)):
				makers.append(tp2.player_id)
	## "Each opponent creates a 1/1 white Human creature token." (Slaughter Specialist)
	elif str(fx.params.get("for", "")) == "EACH_OPPONENT":
		makers = []
		for tp3 in engine.state.players:
			if not tp3.lost and tp3.player_id != entry.controller_id:
				makers.append(tp3.player_id)
	var plan: Array = []
	## ("each player creates a number of Squirrels equal to the amount of mana they paid this way": a number of their own)
	var own_n: bool = fx.params.get("count") is Dictionary and str((fx.params["count"] as Dictionary).get("expr", "")) == "PAID_BY"
	for mk in makers:
		if own_n:
			var as_was := entry.controller_id
			entry.controller_id = int(mk)
			n = _value(engine, entry, source, fx.params["count"])
			entry.controller_id = as_was
		## Replacement statics change how many: Doubling Season, Anointed Procession, Parallel Lives ... (CR 614.1a)
		for _k in engine.tokens_to_create(int(mk), def.is_creature(), n):
			plan.append(mk)
	var made_tokens := {}

	## "Create a Cursed Role token attached to it." / "For each creature your opponents control, create ... attached to that creature.":
	## one for each host, already attached as it enters; no host, no token (CR 303.4i).
	var jobs: Array = []
	if fx.params.get("attach_to") is Dictionary:
		var hfx := AbilityEffect.new()
		hfx.kind = &"CREATE_TOKEN"
		hfx.params = fx.params["attach_to"]
		## ("... Aura Curse enchantment token ... attached to target opponent": an encoded player, as with any Aura on a player)
		var seat_at := int(entry.targets[int(hfx.params["target"])]) if hfx.params.has("target") and int(hfx.params["target"]) < entry.targets.size() else 0
		if TargetingManager.decode_player(seat_at) >= 0:
			for mk6 in plan:
				jobs.append([mk6, seat_at])
		for h in _affected(engine, entry, source, hfx):
			if (h as GameObject).zone == EngineEnums.ZoneId.BATTLEFIELD and (engine.is_creature_now(h) or not def.oracle_text.to_lower().contains("enchant creature") and not def.oracle_text.to_lower().contains("equip")):
				for mk3 in plan:
					jobs.append([mk3, h])
	else:
		## "If you would create a Clue, Food, or Treasure token, instead create one of each.": each token to come may be others, or more
		var called := str(fx.params.get("token", ""))
		for mk4 in plan:
			for kind_of in (engine.token_kinds(int(mk4), called) if called in ["clue", "food", "treasure"] else [called]):
				jobs.append([mk4, null, def if str(kind_of) == called else tokens.definition_for(str(kind_of))])
	## ("... those tokens plus a Clue token are created instead": they come with the others, tapped and attacking if those are)
	if not jobs.is_empty():
		for mk5 in makers:
			if plan.has(mk5):
				for also in engine.tokens_too(int(mk5), def, n):
					jobs.append([mk5, null, also])
	for job in jobs:
		var maker: int = job[0]
		var opts := {
			definition = def if (job as Array).size() < 3 else job[2],
			is_token = true,
			controller_id = maker,
		}
		if bool(fx.params.get("tapped", false)):
			opts["tapped"] = true
		var obj: GameObject = engine.state.zones.create(maker, EngineEnums.ZoneId.BATTLEFIELD, opts)
		if obj == null:
			continue
		if job[1] is GameObject:
			obj.attached_to = (job[1] as GameObject).object_id
		elif job[1] is int:
			obj.attached_to = int(job[1])
		## "..., except it enters with an additional +1/+1 counter on it"
		if fx.params.get("except") is Dictionary and (fx.params["except"] as Dictionary).has("plus_counters"):
			engine.add_counters(obj, "+1/+1", _value(engine, entry, source, {"expr": "X"} if str(fx.params["except"]["plus_counters"]) == "X" else fx.params["except"]["plus_counters"]))
		entry.ctx["last_created"] = obj.object_id
		obj.marks["made_by"] = entry.source_id
		var made_ids: Array = entry.ctx.get("created_ids", [])
		made_ids.append(obj.object_id)  ## "destroy all other creatures" and "each of those tokens fights ..." read these
		entry.ctx["created_ids"] = made_ids
		## "Create two 1/1 red Human creature tokens that are tapped and attacking." (CR 506.3: attacking, but never declared as
		## attackers - no attack triggers): the player the source attacks, during combat only.
		if not fx.params.get("attacking", false) in [false, null]:
			if engine.state.combat is CombatState:
				(engine.state.combat as CombatState).join(obj.object_id, source.object_id if source != null else 0)
				## ("... that's attacking that opponent": the one this trigger is about)
				if str(fx.params["attacking"]) == "DEFENDER" and int(entry.ctx.get("defender", -1)) >= 0:
					(engine.state.combat as CombatState).defenders[obj.object_id] = int(entry.ctx["defender"])
					(engine.state.combat as CombatState).attacked.erase(obj.object_id)
		## Logged like any zone change so "enters" triggers and the History see tokens too.
		engine.state.log.append(EngineEnums.EventType.ZONE_CHANGE, entry.controller_id, {
			from_id = 0,
			to_id = obj.object_id,
			from_zone = -1,
			to_zone = EngineEnums.ZoneId.BATTLEFIELD,
			linked_from = 0,
		})
		made_tokens[maker] = bool(made_tokens.get(maker, false)) or def.is_creature()

	## "Whenever you create one or more creature tokens": once per effect, for the player who made them.
	for tmaker in made_tokens:
		engine.triggers.fire_player_event(engine, "TOKENS_CREATED", int(tmaker), {"creature_tokens": made_tokens[tmaker]})


func _move_zone(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var under := str(fx.params.get("to", "")) == "LIBRARY_BOTTOM"
	var dest: int = EngineEnums.ZoneId.LIBRARY if under else Query._zone_id(str(fx.params.get("to", "HAND")))
	var target_id := 0
	## "exile that creature" about the creature the trigger is about (Crystallization)
	if bool(fx.params.get("trigger_object", false)):
		target_id = int(entry.ctx.get("object_id", 0))
	else:
		var idx := int(fx.params.get("target", 0))
		if idx < 0 or idx >= entry.targets.size():
			return
		target_id = int(entry.targets[idx])
	var obj: GameObject = engine.state.objects.get(target_id)
	## "Return target nonland permanent or suspended card to its owner's hand."
	if obj != null and obj.zone == EngineEnums.ZoneId.EXILE and bool(fx.params.get("suspended_too", false)):
		engine.state.zones.move(target_id, dest, obj.owner_id)
		return
	## (a target chosen in a graveyard: "exile X target cards from target player's graveyard")
	if obj == null or (obj.zone != EngineEnums.ZoneId.BATTLEFIELD and (obj.zone != EngineEnums.ZoneId.GRAVEYARD or bool(fx.params.get("trigger_object", false)))):
		return
	entry.ctx["target_controller"] = obj.controller_id if obj.zone == EngineEnums.ZoneId.BATTLEFIELD else obj.owner_id
	entry.ctx["target_power"] = engine.power_of(obj)
	entry.ctx["target_definition"] = obj.definition  ## a token copy of it can still be made after it left (Parallax Wave-style "each other player ...")
	var moved: GameObject = engine.state.zones.move(target_id, dest, obj.owner_id)
	if under and moved != null and moved.zone == EngineEnums.ZoneId.LIBRARY:
		var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, moved.owner_id)
		lib.object_ids.erase(moved.object_id)
		lib.object_ids.append(moved.object_id)
	## The card as it is now (CR 400.7), for "Return that card to the battlefield ... at the beginning of the next end step".
	if moved != null:
		entry.ctx["last_moved"] = moved.object_id
	## Imprint: a permanent remembers the cards it exiled (Duplicant reads the last creature card).
	if moved != null and dest == EngineEnums.ZoneId.EXILE:
		_remember_exiled(engine, entry, moved)


## Linked abilities (CR 607.2a): a permanent remembers the cards its own ability exiled, both for "return the exiled card" /
## imprint (GameObject.imprinted, RETURN_EXILED) and for "cards exiled with ~" (marks.exiled_with). Call it on the exiled card.
func _remember_exiled(engine: RulesEngine, entry: StackEntry, moved: GameObject) -> void:
	if moved == null or moved.zone != EngineEnums.ZoneId.EXILE:
		return
	moved.marks["exiled_with"] = entry.source_id
	var src: GameObject = engine.state.objects.get(entry.source_id)
	if src != null and src.zone == EngineEnums.ZoneId.BATTLEFIELD and not src.imprinted.has(moved.object_id):
		src.imprinted.append(moved.object_id)


## CR 610.3: exile the target until the source leaves the battlefield. If the source is already gone
## when this resolves, nothing is exiled.
func _exile_until_leaves(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var idx := int(fx.params.get("target", 0))
	var by_event := bool(fx.params.get("trigger_object", false))
	if (idx < 0 or idx >= entry.targets.size()) and not by_event:
		return
	## ("... until target enchantment you control leaves the battlefield")
	if fx.params.has("keeper"):
		var keep := int(fx.params["keeper"])
		source = engine.state.objects.get(int(entry.targets[keep])) if keep < entry.targets.size() else null
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var obj: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)) if by_event else int(entry.targets[idx]))
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var moved: GameObject = engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.EXILE, obj.owner_id)
	if moved == null:
		return
	var linked: Array = engine.state.exile_links.get(source.object_id, [])
	linked.append(moved.object_id)
	engine.state.exile_links[source.object_id] = linked
	## ("When an exiled card enters under your control this way, put two +1/+1 counters on it.")
	if fx.params.has("back_with"):
		moved.marks["back_with"] = {"pid": entry.controller_id, "counters": fx.params["back_with"]}


func _counter_spell(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var sid := int(entry.ctx.get("spell_stack_id", 0))
	if not bool(fx.params.get("trigger_spell", false)):
		var idx := int(fx.params.get("target", 0))
		if idx < 0 or idx >= entry.targets.size():
			return
		sid = int(entry.targets[idx])
	if not (engine.state.stack is MagicStack):
		return
	if HemEffects.NookEffects.BrimEffects.counters_taken(self, engine, entry, sid):
		return
	if fx.params.has("to"):
		StackEffects.countered_to(self, engine, entry, sid, str(fx.params["to"]))
		return
	var stack := engine.state.stack as MagicStack
	for pending in stack.entries:
		## ("Its controller mills ...": also when it can't be countered)
		if (pending as StackEntry).stack_id == sid and bool(fx.params.get("seat", false)):
			entry.ctx["countered_seat"] = (pending as StackEntry).controller_id
		if (pending as StackEntry).stack_id == sid and engine.entry_cant_be_countered(pending as StackEntry):
			return
	var found: StackEntry = stack.remove_by_stack_id(sid)
	if found == null:
		return
	StackEffects._note_countered(engine, entry, found)
	if found.object_id == 0:
		return
	var obj: GameObject = engine.state.objects.get(found.object_id)
	if obj != null and obj.zone == EngineEnums.ZoneId.STACK:
		## "If that spell is countered this way, exile it instead of putting it into its owner's graveyard."
		var dest := EngineEnums.ZoneId.EXILE if bool(fx.params.get("exile", false)) or fx.params.has("suspend") else EngineEnums.ZoneId.GRAVEYARD
		## ("If a permanent spell is countered this way, exile it instead ...")
		if fx.params.has("exile_if") and Query._matches(obj, obj, fx.params["exile_if"]):
			dest = EngineEnums.ZoneId.EXILE
		## "If an artifact or creature spell is countered this way, put that card onto the battlefield under your control instead ..." (a copy isn't a card)
		if fx.params.has("mine") and not obj.spell_copy and not obj.is_token and Query._matches(obj, obj, fx.params["mine"]):
			engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.BATTLEFIELD, entry.controller_id)
			return
		var out: GameObject = engine.state.zones.move(obj.object_id, dest, obj.owner_id)
		## "exile it with three time counters on it instead ... If it doesn't have suspend, it gains suspend." (CR 702.62)
		if fx.params.has("suspend") and out != null and out.zone == EngineEnums.ZoneId.EXILE and not out.spell_copy:
			out.counters["time"] = int(out.counters.get("time", 0)) + int(fx.params["suspend"])
			out.cast_mode = "suspend"


func _lose_life(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	## "Loses half their life, rounded up." (Quietus Spike): worked out for each player who loses it.
	var half := ""
	var raw_n: Variant = fx.params.get("n", 0)
	if raw_n is Dictionary and str((raw_n as Dictionary).get("expr", "")).begins_with("HALF_LIFE"):
		half = str((raw_n as Dictionary)["expr"])
	var n := 1 if half != "" else _value(engine, entry, _own(engine, entry), raw_n)
	## Archfiend of Despair: each player loses as much as they already lost this turn.
	var as_much_as_lost := bool(fx.params.get("as_lost_this_turn", false))
	if n <= 0 and not as_much_as_lost:
		return
	var pids: Array = []
	if fx.params.has("who"):
		pids = _players_for(engine, entry, str(fx.params["who"]))
		## "Each opponent with no cards in hand loses 10 life."
		if bool(fx.params.get("empty_handed", false)):
			pids = pids.filter(func(p: Variant) -> bool: return (engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, int(p)) as Zone).object_ids.is_empty())
	elif not fx.params.has("target"):
		pids = [entry.controller_id]
	else:
		var idx := int(fx.params["target"])
		if idx < 0 or idx >= entry.targets.size():
			return
		var tid := int(entry.targets[idx])
		var tp := TargetingManager.decode_player(tid)
		if tp >= 0:
			pids = [tp]
		else:
			var obj: GameObject = engine.state.objects.get(tid)
			if obj != null:
				pids = [obj.controller_id]
	for pid in pids:
		if pid < 0 or pid >= engine.state.players.size():
			continue
		if as_much_as_lost:
			n = engine.state.players[pid].life_lost_this_turn
			if n <= 0:
				continue
		if half != "":
			var lf := maxi(0, int(engine.state.players[pid].life))
			n = (lf + 1) / 2 if half == "HALF_LIFE_UP" else lf / 2
			if n <= 0:
				continue
		if engine.player_held(int(pid), "less life"):
			continue
		var gone_n := engine.life_to_lose(int(pid), n)
		engine.state.players[pid].life -= gone_n
		entry.ctx["life_lost"] = int(entry.ctx.get("life_lost", 0)) + gone_n
		## ("the life you lost when it entered")
		var bled := _own(engine, entry)
		if bled != null and int(pid) == entry.controller_id:
			bled.marks["life_lost"] = gone_n
		engine.state.log.append(EngineEnums.EventType.LIFE_CHANGE, entry.controller_id, {
			to_player = pid,
			amount = gone_n,
		})
		## ("whenever a spell or ability you control causes you to lose exactly 1 life")
		if int(pid) == entry.controller_id:
			Events.tell(engine, "EV_STUNG", {"player": pid, "n": gone_n})
	if engine.sba != null:
		engine.sba.check(engine)


func _deal_damage(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var n := _value(engine, entry, source, fx.params.get("n", 0))
	if n <= 0:
		return
	## "Whenever ~ blocks or becomes blocked by a creature, ~ deals 2 damage to that creature." (Inferno Elemental): the creature
	## it blocks, or each creature blocking it.
	if bool(fx.params.get("combat_partner", false)):
		var partners: Array = []
		if entry.ctx.has("attacker_id"):
			partners.append(int(entry.ctx["attacker_id"]))
		for bid in entry.ctx.get("blocker_ids", []):
			partners.append(int(bid))
		for pid2 in partners:
			var po: GameObject = engine.state.objects.get(pid2)
			if po != null and po.zone == EngineEnums.ZoneId.BATTLEFIELD and (source == null or po.object_id != source.object_id):
				engine.damage_object(source if source != null else _ref(entry, null), po, n)
		if engine.sba != null:
			engine.sba.check(engine)
		return
	## Stuffy Doll: "{T}: ~ deals 1 damage to itself." (it is both the source and the creature dealt damage)
	if bool(fx.params.get("to_self", false)):
		if source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD:
			## ("@ deals X damage to ~": the one that gave it the ability deals it)
			engine.damage_object(_giver(engine, entry, int(fx.params["obj"])) if fx.params.has("obj") else source, source, n)
			if engine.sba != null:
				engine.sba.check(engine)
		return
	## "~ deals 2 damage to it" (the creature that set the trigger off), "... to enchanted creature".
	if bool(fx.params.get("trigger_object", false)) or bool(fx.params.get("attached", false)):
		var hit: GameObject = engine.state.objects.get(AttachEffects.host_of(entry, source) if bool(fx.params.get("attached", false)) else int(entry.ctx.get("object_id", 0)))
		if hit != null and hit.zone == EngineEnums.ZoneId.BATTLEFIELD:
			engine.damage_object(source if source != null else _ref(entry, null), hit, n)
			if engine.sba != null:
				engine.sba.check(engine)
		return
	## Wayta-style "deals that much damage": the damage comes from the creature that was dealt it.
	if bool(fx.params.get("from_trigger_object", false)):
		var dealer: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
		if dealer != null:
			source = dealer
	var dealt_by := source.object_id if source != null and bool(fx.params.get("from_trigger_object", false)) else 0
	if fx.params.has("obj"):
		source = _giver(engine, entry, int(fx.params["obj"]))
		dealt_by = source.object_id
	## "Target creature gets +1/+0. It deals damage equal to its power to ...": the targeted creature deals it, if it's still there.
	if fx.params.has("from_target"):
		var ft := _object_ref(engine, entry, source, fx.params["from_target"])
		if ft == null or ft.zone != EngineEnums.ZoneId.BATTLEFIELD:
			return
		source = ft
		dealt_by = ft.object_id
	## "... deals 1 damage to the player or planeswalker it's attacking"
	if str(fx.params.get("who", "")) == "ATTACKED" and str(entry.ctx.get("attacked_kind", "PLAYER")) != "PLAYER":
		var aim: GameObject = engine.state.objects.get(int(entry.ctx.get("attacked_object", 0)))
		if aim != null and aim.zone == EngineEnums.ZoneId.BATTLEFIELD:
			engine.damage_object(source if source != null else _ref(entry, null), aim, n)
			if engine.sba != null:
				engine.sba.check(engine)
		return
	if fx.params.has("who"):
		for pid in _players_for(engine, entry, "DEFENDER" if str(fx.params["who"]) == "ATTACKED" else str(fx.params["who"])):
			_damage_player(engine, entry, pid, n, dealt_by)
		return
	## "... deals 2 damage to that permanent or player": whatever the damage that set this off was dealt to
	if bool(fx.params.get("to_damaged", false)):
		if entry.ctx.has("defender"):
			_damage_player(engine, entry, int(entry.ctx["defender"]), n, dealt_by)
		else:
			var again: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			if again != null and again.zone == EngineEnums.ZoneId.BATTLEFIELD:
				entry.ctx["damage_dealt"] = int(entry.ctx.get("damage_dealt", 0)) + engine.damage_object(source if source != null else _ref(entry, null), again, n)
				if engine.sba != null:
					engine.sba.check(engine)
		return
	var idx := int(fx.params.get("target", 0))
	if idx < 0 or idx >= entry.targets.size():
		return
	var tid := int(entry.targets[idx])
	var pid2 := TargetingManager.decode_player(tid)
	if pid2 >= 0 and pid2 < engine.state.players.size():
		_damage_player(engine, entry, pid2, n, dealt_by)
		return
	var obj: GameObject = engine.state.objects.get(tid)
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var over := _spilled(engine, source, obj, n, fx)
	var dealt := engine.damage_object(source if source != null else _ref(entry, null), obj, n - over)
	## ("You gain life equal to the damage dealt this way.")
	entry.ctx["damage_dealt"] = int(entry.ctx.get("damage_dealt", 0)) + dealt
	if over > 0:
		entry.ctx["spilled"] = int(entry.ctx.get("spilled", 0)) + over
		_damage_player(engine, entry, obj.controller_id, over, dealt_by)
	## Lethal damage is a state-based action (CR 704.5g), so indestructible is respected.
	if engine.sba != null:
		engine.sba.check(engine)


## "Excess damage is dealt to that creature's controller instead" (`spill`: ALWAYS, or only if what deals it has TRAMPLE): how much of it.
func _spilled(engine: RulesEngine, source: GameObject, to: GameObject, n: int, fx: AbilityEffect) -> int:
	var how := str(fx.params.get("spill", ""))
	if how == "" or (how == "TRAMPLE" and (source == null or not engine.has_keyword(source, "Trample"))):
		return 0
	return maxi(0, n - engine.damage_room(source, to))


func _damage_player(engine: RulesEngine, entry: StackEntry, pid: int, n: int, by: int = 0) -> void:
	## (a spell's damage comes from the spell on the stack: its card in hand was another object, CR 400.7)
	var dmg_src := entry.object_id if entry.kind == StackEntry.Kind.SPELL and engine.state.objects.has(entry.object_id) else entry.source_id
	if by != 0:
		dmg_src = by
	n = engine.apply_prevention(null, pid, n, dmg_src)
	if n <= 0:
		RulesEngine.Shields.flush(engine)
		return
	var dsrc: GameObject = engine.state.objects.get(dmg_src)
	## Infect (CR 702.90b, 120.3b): any damage from its source to a player is poison counters instead of life loss, not only combat damage.
	if dsrc != null and engine.has_keyword(dsrc, "Infect"):
		engine.give_player_counters(pid, "poison", n, dsrc.controller_id)
	else:
		RuleWords.hurt(engine, pid, n)
	engine.kw.note_player_damaged(pid, dsrc, false, n)
	engine.state.log.append(EngineEnums.EventType.DAMAGE, entry.controller_id, {
		to_player = pid,
		amount = n,
		object_id = dmg_src,
		by = dsrc,
		seat = dsrc.controller_id if dsrc != null else entry.controller_id,
	})
	entry.ctx["damage_dealt"] = int(entry.ctx.get("damage_dealt", 0)) + n
	## Lifelink applies to any damage its source deals (CR 702.15b), not only combat damage.
	if dsrc != null:
		engine._apply_lifelink(dsrc, n)
	RulesEngine.Shields.flush(engine)
	if engine.sba != null:
		engine.sba.check(engine)


## "deals N damage to each other creature".
## "~ deals 3 damage divided as you choose among one, two, or three targets" (Arc Lightning, Forked Bolt, Monstrous Onslaught).
## The targets and the split are chosen together as the spell resolves (the rules ask for the targets when it is cast).
func _damage_divided(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var total := _value(engine, entry, source, fx.params.get("n", 0))
	if total <= 0:
		return
	var creatures_only := str(fx.params.get("pool", "ANY")) == "CREATURE"
	var max_targets := int(fx.params.get("max", 0))
	var pid := entry.controller_id
	var options: Array = []
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	var rivals_first: Array = []
	var mine: Array = []
	for oid in bf.object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or not (o.definition is CardDefinition) or not (engine.is_creature_now(o) or (not creatures_only and RulesEngine.AttackTargets.kind_of(engine, o) != "")):
			continue
		var opt := {"value": o.object_id, "label": (o.definition as CardDefinition).name, "lethal": maxi(0, engine.toughness_of(o) - o.damage_marked),
			"detail": "%s %d/%d" % [(o.definition as CardDefinition).type_line, engine.power_of(o), engine.toughness_of(o)]}
		(mine if o.controller_id == pid else rivals_first).append(opt)
	var players: Array = []
	if not creatures_only:
		for p in engine.state.players:
			if not p.lost:
				players.append({"value": TargetingManager.encode_player(p.player_id), "label": "You" if p.player_id == pid else str(p.name),
					"detail": "%d life" % p.life, "lethal": 0, "player": true})
	options = rivals_first + players + mine
	if options.is_empty():
		return
	## What the bot (or a declined question) does: lethal to the rival's creatures that can be killed, the rest at the rival.
	var auto := {}
	var left := total
	var used := 0
	for opt2 in rivals_first:
		if left <= 0 or (max_targets > 0 and used >= max_targets):
			break
		var need := int((opt2 as Dictionary).lethal)
		if need > 0 and need <= left:
			auto[int((opt2 as Dictionary).value)] = need
			left -= need
			used += 1
	if left > 0:
		var fallback_id := 0
		for pl in players:
			if int((pl as Dictionary).value) != TargetingManager.encode_player(pid):
				fallback_id = int((pl as Dictionary).value)
				break
		if fallback_id == 0 and not rivals_first.is_empty():
			fallback_id = int((rivals_first[0] as Dictionary).value)
		if fallback_id == 0 and not options.is_empty():
			fallback_id = int((options[0] as Dictionary).value)
		if auto.has(fallback_id) or max_targets <= 0 or used < max_targets:
			auto[fallback_id] = int(auto.get(fallback_id, 0)) + left
		elif not auto.is_empty():
			var first_key: Variant = auto.keys()[0]
			auto[first_key] = int(auto[first_key]) + left
	## ("If at least seven red mana was spent to cast ~, instead ~ deals 7 damage to each of those permanents and/or players.")
	var in_full: bool = fx.params.has("whole_if") and _cond_holds(engine, entry, source, fx.params["whole_if"])
	if in_full:
		auto = {}
		for opt3 in rivals_first + players:
			if auto.size() < max_targets and int((opt3 as Dictionary).value) != TargetingManager.encode_player(pid):
				auto[int((opt3 as Dictionary).value)] = 1
	var ans := _ask_distribution(engine, entry, pid, "divide_%d" % entry.cursor, ("Each one you give some of the damage takes all of it. " if in_full else "") + "Divide %d damage%s." % [total, " among up to %d targets" % max_targets if max_targets > 0 else ""], total, options, max_targets, auto)
	if ans.s == "paused":
		return
	var split: Dictionary = ans.value if ans.s == "picked" else auto
	## ("Each creature dealt damage this way deals damage equal to its power to ~.")
	entry.ctx["divided_on"] = split.keys().filter(func(k: Variant) -> bool: return int(split[k]) > 0)
	for k in split.keys():
		var amount := int(split[k])
		if amount <= 0:
			continue
		if in_full:
			amount = total
		var who := TargetingManager.decode_player(int(k))
		if who >= 0:
			_damage_player(engine, entry, who, amount)
			continue
		var victim: GameObject = engine.state.objects.get(int(k))
		if victim != null and victim.zone == EngineEnums.ZoneId.BATTLEFIELD:
			engine.damage_object(source if source != null else _ref(entry, null), victim, amount)
	if engine.sba != null:
		engine.sba.check(engine)


## Asks `pid` to divide `total` among `options` ({value, label, detail, lethal, player}); the answer is kept in entry.choices.
## Like _ask: {s: "picked", value: {id: amount}} / "paused" (the game waits) / "auto" (nobody to ask).
func _ask_distribution(engine: RulesEngine, entry: StackEntry, pid: int, link: String, prompt: String, total: int, options: Array, max_targets: int, default_split: Dictionary) -> Dictionary:
	if _mine(entry, link):
		return {"s": "picked", "value": entry.choices[link]}
	if options.is_empty() or not engine.interactive_seats.has(pid):
		return {"s": "auto"}
	_asked_here(entry, link)
	var dec := PlayerDecision.new()
	dec.decision_id = engine.state.next_stack_id
	dec.kind = &"DISTRIBUTE"
	dec.player_id = pid
	dec.stack_id = entry.stack_id
	dec.link = link
	dec.prompt = prompt
	dec.total = total
	dec.max_targets = max_targets
	dec.min_count = 0
	dec.max_count = total
	for o in options:
		dec.candidates.append(int(o.get("value")))
		dec.info[str(o.get("value"))] = {"label": str(o.get("label", "")), "detail": str(o.get("detail", "")), "lethal": int(o.get("lethal", 0)), "player": bool(o.get("player", false))}
	var auto_str := {}
	for k in default_split.keys():
		auto_str[str(k)] = default_split[k]
	dec.info["default"] = auto_str
	engine.state.pending_decision = dec
	engine.state.mode = EngineEnums.EngineMode.AWAITING_DECISION
	engine.state.awaiting = {player_id = pid, type = &"decision", decision_id = dec.decision_id}
	return {"s": "paused"}


func _deal_damage_each(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var n := _value(engine, entry, source, fx.params.get("n", 0))
	if n <= 0:
		return
	var src := source if source != null else _ref(entry, null)
	if fx.params.has("obj"):
		src = _giver(engine, entry, int(fx.params["obj"]))
	## "It deals damage equal to its power to each other creature": the targeted creature deals it ("other" is about it too).
	if fx.params.has("from_target"):
		src = _object_ref(engine, entry, source, fx.params["from_target"])
		if src == null or src.zone != EngineEnums.ZoneId.BATTLEFIELD:
			return
		source = src
	if bool(fx.params.get("from_trigger_object", false)) and engine.state.objects.has(int(entry.ctx.get("object_id", 0))):
		src = engine.state.objects[int(entry.ctx["object_id"])]
	for obj in _each(engine, entry, source, fx.params.get("query", {})):
		## "If a creature dealt damage this way would die this turn, exile it instead." (Anger of the Gods)
		if bool(fx.params.get("exile_if_dies", false)):
			(obj as GameObject).marks["exile_if_dies_turn"] = engine.state.turn_number
		engine.damage_object(src, obj, n)
	if engine.sba != null:
		engine.sba.check(engine)


## CR 119.3: gaining life. With no `target` the effect's controller gains it.
func _gain_life(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var n := _value(engine, entry, source, fx.params.get("n", 0))
	if n <= 0:
		return
	var pids: Array = [entry.controller_id]
	if fx.params.has("who"):
		pids = _players_for(engine, entry, str(fx.params["who"]))
	elif fx.params.has("target"):
		var idx := int(fx.params.get("target", 0))
		if idx < 0 or idx >= entry.targets.size():
			return
		var tid := int(entry.targets[idx])
		var tp := TargetingManager.decode_player(tid)
		if tp >= 0:
			pids = [tp]
		else:
			var obj: GameObject = engine.state.objects.get(tid)
			if obj == null:
				return
			pids = [obj.controller_id]
	for pid in pids:
		if pid < 0 or pid >= engine.state.players.size():
			continue
		engine.gain_life(int(pid), n)


## CR 701.7: destroy puts the permanent into its owner's graveyard unless it has indestructible (CR 702.12b).
func _destroy(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var idx := int(fx.params.get("target", 0))
	var obj: GameObject
	if bool(fx.params.get("trigger_object", false)):
		## "Whenever ~ deals combat damage to a creature, destroy that creature."
		obj = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
	elif bool(fx.params.get("self", false)):
		## "When you draw a card, destroy ~." (Fasting): the source itself.
		obj = engine.state.objects.get(entry.source_id)
	else:
		if idx < 0 or idx >= entry.targets.size():
			return
		obj = engine.state.objects.get(int(entry.targets[idx]))
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	entry.ctx["target_controller"] = obj.controller_id
	if obj.definition is CardDefinition:
		entry.ctx["target_mv"] = (obj.definition as CardDefinition).cmc
	if bool(fx.params.get("no_regen", false)):
		obj.marks["no_regen_turn"] = engine.state.turn_number
	engine.destroy_permanent(obj)


## A temporary +X/+Y (layer 7c) and keywords (layer 6) on the affected objects (CR 611.2).
## The effect follows those objects only; a new object id after a zone change is not affected (CR 400.7).
func _pump(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var objs := _affected(engine, entry, source, fx)
	if objs.is_empty() and _open_group(engine, entry, fx).is_empty():
		return
	## "Target land becomes the basic land type of your choice"
	var asked: Dictionary = fx.params["change"] if fx.params.get("change") is Dictionary else {}
	var pick_color := str((asked.get("color_set", [""]) as Array)[0]) if not (asked.get("color_set", []) as Array).is_empty() else ""
	var pick_race := (asked.get("creature_set", []) as Array).has("PICK")
	if (asked.get("land_set", asked.get("land_add", [])) as Array).has("PICK") or pick_color.begins_with("PICK") or pick_race:
		var settled := AbilityEffect.new()
		settled.kind = fx.kind
		settled.params = fx.params.duplicate(true)
		if pick_color.begins_with("PICK"):
			var cols := _pick_colors(engine, entry, pick_color == "PICK_ANY", objs[0])
			if cols.is_empty():
				return
			(settled.params["change"] as Dictionary)["color_set"] = cols
		elif pick_race:
			## "Target creature becomes the creature type of your choice", "a creature type other than Wall" (`pick_not`)
			var races := _creature_types(engine, entry.controller_id, source).filter(func(o: Dictionary) -> bool: return str(o["value"]) != str(fx.params.get("pick_not", "")))
			var race := _ask(engine, entry, entry.controller_id, "race_%d" % entry.cursor, "Choose a creature type.", races)
			if race.s == "paused":
				return
			(settled.params["change"] as Dictionary)["creature_set"] = [str(race.value) if race.s == "picked" else str((races[0] as Dictionary)["value"])]
		else:
			var basic := _pick_basic(engine, entry, "land_type")
			if basic == "":
				return
			(settled.params["change"] as Dictionary)["land_set" if asked.has("land_set") else "land_add"] = [basic]
		fx = settled
	var effect := ContinuousEffect.new()
	for o in objs:
		effect.object_ids.append((o as GameObject).object_id)
	effect.source_id = entry.source_id
	effect.controller_id = entry.controller_id
	effect.timestamp = engine.state.next_timestamp
	engine.state.next_timestamp += 1
	effect.power = _value(engine, entry, source, fx.params.get("power", 0))
	effect.toughness = _value(engine, entry, source, fx.params.get("toughness", 0))
	effect.until_combat = str(fx.params.get("duration", "")) == "END_OF_COMBAT"
	effect.until_eot = effect.until_combat or str(fx.params.get("duration", "END_OF_TURN")) == "END_OF_TURN"
	effect.ends_on_roll = int(fx.params.get("ends_on_roll", 0))
	if fx.params.get("duration") is Dictionary and not _begin_lasting(engine, entry, effect, fx.params["duration"]):
		return
	## "... until your next turn" (CR 611.2b): it lasts through the other players' turns.
	if str(fx.params.get("duration", "")) == "UNTIL_YOUR_NEXT_TURN":
		effect.until_turn_of = entry.controller_id
	## "until its controller's next untap step"
	if str(fx.params.get("duration", "")) == "UNTIL_THEIR_NEXT_TURN":
		var theirs: Array = _affected(engine, entry, source, fx)
		effect.until_turn_of = (theirs[0] as GameObject).controller_id if not theirs.is_empty() else entry.controller_id
	var kws: Variant = fx.params.get("keywords", [])
	## A rule for a whole group ("creatures can't block this turn") isn't about its characteristics, so it goes for the ones that come later
	## too; "those creatures" are only the ones there now (CR 611.2c).
	var open: Dictionary = _open_group(engine, entry, fx)
	var open_rules: Array = []
	if kws is Array:
		for kw in kws:
			## ("gains protection from the chosen color", "from each of that creature's colors": fixed as it's given)
			var now_kw := LayerManager.settled_keyword(ExtraEffects.hued(engine, entry, str(kw)), source)
			if now_kw != "":
				if not open.is_empty() and CombatRules.CombatWords.is_rule(now_kw):
					open_rules.append(now_kw)
				else:
					effect.add_keywords.append(now_kw)
	if not open_rules.is_empty():
		var for_all := ContinuousEffect.new()
		for_all.query = open
		for_all.source_id = effect.source_id
		for_all.controller_id = effect.controller_id
		for_all.timestamp = effect.timestamp
		for_all.until_combat = effect.until_combat
		for_all.until_eot = effect.until_eot
		for_all.until_turn_of = effect.until_turn_of
		for or_kw in open_rules:
			for_all.add_keywords.append(str(or_kw))
		engine.state.effects.append(for_all)
		if objs.is_empty():
			return
	## 'Until end of turn, target creature gains "When this creature dies, return it to the battlefield tapped under its owner's
	## control."' (layer 6: the quoted ability is the creature's own while the effect lasts)
	if str(fx.params.get("grant_text", "")) != "":
		for gab in LayerManager.granted_abilities(str(fx.params["grant_text"]), engine.state.objects.get(entry.source_id)):
			## ("Whenever that creature deals combat damage this turn, ...": not the creature's ability but one of the player who made it)
			if bool(fx.params.get("watch", false)):
				gab = LayerManager.copy_ability(gab, "%s@%d" % [str((gab as Ability).ability_id), engine.state.next_timestamp])
				(gab as Ability).watch = {"controller": entry.controller_id}
			effect.add_abilities.append(gab)
	## "Target creature loses flying until end of turn." (layer 6, CR 613.1f)
	var lkws: Variant = fx.params.get("lose_keywords", [])
	if lkws is Array:
		for lkw in lkws:
			effect.remove_keywords.append(str(lkw))
	for never in fx.params.get("cant_have", []):
		effect.never_keywords.append(str(never))
	## "Until end of turn, target creature loses all abilities and becomes a blue Frog with base power and toughness 1/1."
	## (layer 6 lose_all; layer 7b base_pt; layer 4 set_subtypes - it's a Frog instead of its other creature types - or
	## add_subtypes "in addition to its other types"; layer 5 set_colors)
	effect.lose_all = bool(fx.params.get("lose_all", false))
	var bpt: Variant = fx.params.get("base_pt", [])
	if bpt is Array and (bpt as Array).size() == 2:
		## (null: only the other one is set)
		if bpt[0] != null:
			effect.sets_power = true
			effect.set_power = _value(engine, entry, source, bpt[0])
			## ("~ gains "~'s base power is equal to the number of cards in your hand."": worked out again whenever it's asked)
			if bool(fx.params.get("live", false)):
				effect.live_power = bpt[0]
		if bpt[1] != null:
			effect.sets_toughness = true
			effect.set_toughness = _value(engine, entry, source, bpt[1])
			if bool(fx.params.get("live", false)):
				effect.live_toughness = bpt[1]
	for sst in fx.params.get("set_subtypes", []):
		effect.set_subtypes.append(str(sst))
	for ast0 in fx.params.get("add_subtypes", []):
		## "$chosen": the creature type just chosen ("becomes the creature type of your choice in addition to its other types")
		var ast := str(ast0)
		if ast == "$chosen":
			var teller: GameObject = engine.state.objects.get(entry.source_id)
			ast = teller.chosen_type if teller != null else ""
			if ast == "":
				continue
		effect.add_subtypes.append(str(ast))
	for nt in fx.params.get("add_types", []):
		effect.add_types.append(str(nt))
	effect.only_types = bool(fx.params.get("only_types", false))
	for ct in fx.params.get("creature_types", []):
		effect.creature_types.append(str(ct))
	effect.keep_creature_types = bool(fx.params.get("keep_creature_types", false))
	if fx.params.get("change") is Dictionary:
		effect.change = _settled_change(engine, entry, source, fx.params["change"])
		## ("It becomes a legendary creature named Vitu-Ghazi.": Fair.name_of asks for it, nobody looks for new names before there are any)
		if effect.change.has("name"):
			engine.state.stickered = true
			for o in objs:
				(o as GameObject).marks["named"] = str(effect.change["name"])
	var scols: Variant = fx.params.get("set_colors", [])
	if scols is Array and (not (scols as Array).is_empty() or bool(fx.params.get("colorless", false))):
		effect.change["color_set"] = scols
	engine.state.effects.append(effect)
	## A negative toughness can kill it (CR 704.5f).
	if engine.sba != null:
		engine.sba.check(engine)


## The group a turn-long rule is about as a query that keeps matching ({} when it's a fixed set, or lasts in a way of its own).
func _open_group(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> Dictionary:
	if not (fx.params.get("each") is Dictionary) or fx.params.get("duration") is Dictionary or bool(fx.params.get("fixed", false)) \
			or not (fx.params.get("keywords", []) as Array).any(func(k: Variant) -> bool: return CombatRules.CombatWords.is_rule(str(k))):
		return {}
	var q := settled_query(entry, fx.params["each"])
	for key in ["on", "just_moved", "just_gained", "same_name_as", "attacking", "blocking", "in_combat", "attacked_this_turn", "any", "plus"]:
		if q.has(key):
			return {}
	var who := str(q.get("controller", ""))
	q = q.duplicate()
	if who in ["SOURCE_CONTROLLER", "OPPONENT"]:
		q.erase("controller")
		q["controller_id" if who == "SOURCE_CONTROLLER" else "not_controller_id"] = entry.controller_id
	elif not who in ["", "ANY"]:
		var pids: Array = _players_for(engine, entry, who)
		var slot := int(who.substr(7)) if who.begins_with("TARGET_") and who.substr(7).is_valid_int() else -1
		if slot >= 0 and slot < entry.targets.size():
			pids = [TargetingManager.decode_player(int(entry.targets[slot]))]
		if pids.size() != 1 or int(pids[0]) < 0:
			return {}
		q.erase("controller")
		q["controller_id"] = int(pids[0])
	return q


## The color, or with `many` the colors, of the player's choice ([] while they're asked); the bot takes one that `obj` isn't.
func _pick_colors(engine: RulesEngine, entry: StackEntry, many: bool, obj: GameObject) -> Array:
	var names := {"W": "White", "U": "Blue", "B": "Black", "R": "Red", "G": "Green"}
	var got: Array = []
	for turn in (5 if many else 1):
		var options: Array = []
		if turn > 0:
			options.append({"value": "", "label": "Done", "detail": "Only %s" % ", ".join(PackedStringArray(got.map(func(c: String) -> String: return names[c].to_lower())))})
		for c in names:
			if not got.has(c):
				options.append({"value": c, "label": names[c]})
		var ans := _ask(engine, entry, entry.controller_id, "color_%d" % turn, "Choose a color." if turn == 0 else "Choose another color, or Done.", options)
		if ans.s == "paused":
			return []
		if ans.s != "picked":
			for c2 in names:
				if got.is_empty() and (obj == null or not obj.colors_now().has(c2)):
					got.append(c2)
			return got
		if str(ans.value) == "":
			return got
		got.append(str(ans.value))
	return got


## A basic land type of the player's choice ("" while they're asked); the rival takes one of its own colors.
func _pick_basic(engine: RulesEngine, entry: StackEntry, link: String) -> String:
	var options: Array = []
	for b in TypeChanges.BASICS:
		options.append({"value": b, "label": b, "detail": "{T}: Add {%s}." % {"Plains": "W", "Island": "U", "Swamp": "B", "Mountain": "R", "Forest": "G"}[b]})
	var ans := _ask(engine, entry, entry.controller_id, link, "Choose a basic land type.", options)
	if ans.s == "paused":
		return ""
	if ans.s == "picked":
		return str(ans.value)
	var mine: Array = engine.commander_identity(entry.controller_id)
	for b2 in [["Plains", "W"], ["Island", "U"], ["Swamp", "B"], ["Mountain", "R"], ["Forest", "G"]]:
		if mine.has(b2[1]):
			return str(b2[0])
	return "Island"


## Types and colors an effect gives (TypeChanges), with "the chosen type" and "the chosen color" as what was chosen by now.
func _settled_change(engine: RulesEngine, entry: StackEntry, source: GameObject, raw: Dictionary) -> Dictionary:
	var out := raw.duplicate(true)
	var src: GameObject = source if source != null else engine.state.objects.get(entry.source_id)
	for k in out:
		if out[k] is Array and (out[k] as Array).has("CHOSEN"):
			out[k] = TypeChanges._named(out[k], src, TypeChanges.COLOR_KEYS.has(k))
	return out


## An effect with a duration such as "for as long as ~ remains tapped" (Lasting) on the permanents it still applies to; false when it's
## over before it begins for all of them (CR 611.2b).
func _begin_lasting(engine: RulesEngine, entry: StackEntry, effect: ContinuousEffect, spec: Dictionary) -> bool:
	effect.lasts = Lasting.start(engine, entry, spec)
	effect.object_ids = effect.object_ids.filter(func(oid: Variant) -> bool: return not Lasting.over(engine.state, effect.lasts, int(oid)))
	return not effect.object_ids.is_empty()


## Creature lands and their kin (Restless Prairie; "target land you control becomes a 3/3 Elemental creature with haste"): a pump that
## adds the creature type with base power / toughness, colors and creature types for the duration (layers 4, 5, 6, 7b).
func _become_creature(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p := AbilityEffect.new()
	p.kind = &"PUMP"
	var pp := {"base_pt": [_value(engine, entry, source, fx.params.get("power", 0)), _value(engine, entry, source, fx.params.get("toughness", 0))],
		"keywords": fx.params.get("keywords", []), "duration": fx.params.get("duration", "END_OF_TURN"),
		"grant_text": str(fx.params.get("grant_text", "")), "add_types": ["Creature"] + (fx.params.get("add_types", []) as Array),
		"creature_types": fx.params.get("subtypes", []), "keep_creature_types": bool(fx.params.get("keep_creature_types", false)),
		"only_types": bool(fx.params.get("only_creature", false)), "set_colors": fx.params.get("colors", []), "colorless": bool(fx.params.get("colorless", false))}
	if fx.params.has("change"):
		pp["change"] = fx.params["change"]
	for who in ["target", "attached", "moved", "created", "trigger_object"]:
		if fx.params.has(who):
			pp[who] = fx.params[who]
	if not fx.params.has("target") and not fx.params.has("attached") and not fx.params.has("moved") and not fx.params.has("created") and not fx.params.has("trigger_object"):
		pp["self"] = true
	p.params = pp
	## (a Vehicle has the power and toughness printed on it; "each equal to its mana value")
	if bool(fx.params.get("own_mv", false)):
		var which := _affected(engine, entry, source, p)
		if which.is_empty():
			return
		var mv := TargetingManager._mana_value(which[0])
		pp["base_pt"] = [mv, mv]
	elif not fx.params.has("power"):
		pp.erase("base_pt")
	_pump(engine, entry, source, p)


func _set_tapped(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect, tap: bool) -> void:
	if bool(fx.params.get("self", false)):
		var me: GameObject = engine.state.objects.get(entry.source_id)
		if me != null and me.zone == EngineEnums.ZoneId.BATTLEFIELD:
			_turn_sideways(engine, me, tap)
		return
	if bool(fx.params.get("trigger_object", false)):
		var to: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
		if to != null and to.zone == EngineEnums.ZoneId.BATTLEFIELD:
			_turn_sideways(engine, to, tap)
		return
	if fx.params.has("moved") or fx.params.has("attached") or fx.params.has("created"):
		for it in _affected(engine, entry, engine.state.objects.get(entry.source_id), fx):
			_turn_sideways(engine, it, tap)
		return
	var idx := int(fx.params.get("target", 0))
	if idx < 0 or idx >= entry.targets.size():
		return
	var obj: GameObject = engine.state.objects.get(int(entry.targets[idx]))
	if obj != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
		_turn_sideways(engine, obj, tap)


func _turn_sideways(engine: RulesEngine, obj: GameObject, tap: bool) -> void:
	if tap:
		obj.tapped = true
	else:
		engine.untap(obj)


func _pause_yes_no(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect, link: String) -> void:
	var dec := PlayerDecision.new()
	dec.decision_id = engine.state.next_stack_id
	dec.kind = &"OPTIONAL_YES_NO"
	dec.player_id = entry.controller_id
	dec.stack_id = entry.stack_id
	dec.link = link
	dec.prompt = str(fx.params.get("prompt", "You may."))
	dec.optional = true
	dec.min_count = 0
	dec.max_count = 1
	engine.state.pending_decision = dec
	engine.state.mode = EngineEnums.EngineMode.AWAITING_DECISION
	engine.state.awaiting = {
		player_id = entry.controller_id,
		type = &"decision",
		decision_id = dec.decision_id,
	}


func _pause_choice(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect, link: String) -> void:
	var options: Array = []
	var raw: Variant = fx.params.get("options", [])
	if raw is Array:
		options = raw
	var dec := PlayerDecision.new()
	dec.decision_id = engine.state.next_stack_id
	dec.kind = StringName(str(fx.params.get("choice", "CHOOSE")))
	dec.player_id = entry.controller_id
	dec.stack_id = entry.stack_id
	dec.link = link
	dec.prompt = str(fx.params.get("prompt", "Choose."))
	dec.optional = bool(fx.params.get("optional", false))
	dec.min_count = 0 if dec.optional else 1
	dec.max_count = 1
	dec.candidates = options.duplicate()
	engine.state.pending_decision = dec
	engine.state.mode = EngineEnums.EngineMode.AWAITING_DECISION
	engine.state.awaiting = {
		player_id = entry.controller_id,
		type = &"decision",
		decision_id = dec.decision_id,
	}


func _set_characteristics(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	## "Target creature has base power and toughness 1/1 until end of turn": the subject is the chosen target.
	if fx.params.has("target"):
		var tidx := int(fx.params["target"])
		source = engine.state.objects.get(int(entry.targets[tidx])) if tidx >= 0 and tidx < entry.targets.size() else null
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var need := str(fx.params.get("if_subtype", ""))
	if need != "":
		if engine.layers == null or not engine.layers.has_subtype(engine.state, source, need):
			return
	var effect := ContinuousEffect.new()
	effect.object_ids = [source.object_id]
	effect.source_id = source.object_id
	effect.controller_id = entry.controller_id
	effect.timestamp = engine.state.next_timestamp
	engine.state.next_timestamp += 1
	var duration := str(fx.params.get("duration", "PERMANENT"))
	effect.until_eot = duration == "END_OF_TURN"
	if fx.params.get("duration") is Dictionary and not _begin_lasting(engine, entry, effect, fx.params["duration"]):
		return
	var subs: Variant = fx.params.get("subtypes", [])
	if subs is Array:
		for s in subs:
			## "$chosen": the creature type just chosen (Mistform Wall: "becomes the creature type of your choice").
			var sub := str(s)
			if sub == "$chosen":
				sub = source.chosen_type if source != null else ""
				if sub == "":
					continue
			effect.set_subtypes.append(sub)
	if fx.params.has("power"):
		effect.sets_power = true
		effect.set_power = int(fx.params.get("power", 0))
	if fx.params.has("toughness"):
		effect.sets_toughness = true
		effect.set_toughness = int(fx.params.get("toughness", 0))
	var kws: Variant = fx.params.get("keywords", [])
	if kws is Array:
		for kw in kws:
			effect.add_keywords.append(str(kw))
	var gains: Variant = fx.params.get("gain_abilities", [])
	if gains is Array:
		effect.gain_ability_ids = (gains as Array).duplicate()
	engine.state.effects.append(effect)


func _exile_top(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	## "Exile the top X cards of your library." (n may be an amount like X)
	var n := _value(engine, entry, _own(engine, entry), fx.params.get("n", 1))
	var pids: Array = [entry.controller_id]
	if fx.params.has("who"):
		pids = _players_for(engine, entry, str(fx.params["who"]))
	for pid in pids:
		_exile_top_of(engine, entry, fx, int(pid), n)


func _exile_top_of(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect, pid: int, n: int) -> void:
	var may_play := str(fx.params.get("may_play", ""))
	for _i in n:
		var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
		if lib == null or lib.is_empty():
			return
		var top_id := int(lib.object_ids[-1 if bool(fx.params.get("bottom", false)) else 0])
		var moved: GameObject = engine.state.zones.move(top_id, EngineEnums.ZoneId.EXILE, pid)
		if moved != null and may_play in ["END_OF_TURN", "NEXT_TURN"]:
			## "Exile the top card of target opponent's library. You may play it this turn.": you play it, not its owner.
			moved.may_play_controller = entry.controller_id
			if may_play == "NEXT_TURN":
				moved.marks["keep_until"] = engine.state.turn_number + engine.state.players.size() + 1
		## "cards exiled with ~": remembered so a later permission (Theater of Horrors) can find them.
		if moved != null and bool(fx.params.get("link", false)):
			moved.marks["exiled_with"] = entry.source_id
		## "look at the top card of that player's library, then exile it face down": only the player who may look at it sees it (CR 406.3)
		if moved != null and fx.params.has("face_down"):
			moved.face_down = true
			moved.marks["looker"] = entry.controller_id if str(fx.params["face_down"]) == "LOOK" else -1
		## "Exile the top card of each player's library with a collection counter on it."
		for held in (fx.params.get("counters", {}) if moved != null else {}):
			engine.add_counters(moved, str(held), int(fx.params["counters"][held]), entry.controller_id)


func _put_counter(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var cname := str(fx.params.get("name", "+1/+1"))
	## ("the same number and kind of counters": the kind the event was about)
	if cname == "$event":
		cname = str(entry.ctx.get("counter", ""))
		if cname == "":
			return
	var n := _value(engine, entry, source, fx.params.get("n", 1))
	if fx.params.has("any_of"):
		_put_chosen_counter(engine, entry, source, fx)
		return
	## "As ~ enters, sacrifice any number of permanents. ~ enters with that many +1/+1 counters on it.": still on the stack
	if bool(fx.params.get("self", false)) and source != null and source.zone == EngineEnums.ZoneId.STACK and entry.object_id == source.object_id:
		if n > 0:
			(source.marks.get_or_add("enter_with", []) as Array).append({"name": cname, "n": n})
		return
	## (a suspended card's own trigger: "put two time counters on this card")
	if bool(fx.params.get("self", false)) and source != null and source.zone == EngineEnums.ZoneId.EXILE:
		put_counters_on(engine, source, cname, n)
		return
	## ("Exile target card from a graveyard and put a page counter on it.": it's in exile now)
	var gone: GameObject = engine.state.objects.get(int(entry.ctx.get("last_moved", 0))) if bool(fx.params.get("moved", false)) else null
	if gone != null and gone.zone == EngineEnums.ZoneId.EXILE and n > 0:
		put_counters_on(engine, gone, cname, n)
		return
	for obj in _affected(engine, entry, source, fx):
		## ("This ability can't cause the total number of +1/+0 counters on ~ to be greater than seven.")
		var room := maxi(0, int(fx.params["max_total"]) - int((obj as GameObject).counters.get(cname, 0))) if fx.params.has("max_total") else n
		if mini(n, room) > 0 or n <= 0:
			put_counters_on(engine, obj, cname, mini(n, room))


## "Put your choice of a reach, menace, or trample counter on it" (any_of: [{name, n}]; picks 2: "two different counters"): the bot takes a
## kind it doesn't have yet.
func _put_chosen_counter(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	for obj in _affected(engine, entry, source, fx):
		var it: GameObject = obj
		var chosen: Array = []
		for k in int(fx.params.get("picks", 1)):
			var options: Array = []
			for i in (fx.params["any_of"] as Array).size():
				var kind: Dictionary = fx.params["any_of"][i]
				if not chosen.has(i):
					var many := _value(engine, entry, source, kind.n)
					options.append({"value": i, "label": "%s%s counter%s" % ["" if many == 1 else "%d " % many, kind.name, "" if many == 1 else "s"],
						"has": int(it.counters.get(str(kind.name), 0))})
			if options.is_empty():
				break
			var ans := _ask(engine, entry, entry.controller_id, "anyc_%d_%d_%d" % [entry.cursor, it.object_id, k], "Which counter goes on %s?" % _name_of(engine, it.object_id), options)
			if ans.s == "paused":
				return
			var pick := int(ans.value) if ans.s == "picked" else int(options[0].value)
			if ans.s == "auto":
				for o in options:
					if int(o.has) == 0:
						pick = int(o.value)
						break
			chosen.append(pick)
		for i in chosen:
			put_counters_on(engine, it, str(fx.params["any_of"][i].name), _value(engine, entry, source, fx.params["any_of"][i].n))


## What an effect counts as besides what it does: "investigate" (a keyword action its player did), "EVOLVED" (something that happened to ~).
func _tells(engine: RulesEngine, entry: StackEntry, source: GameObject, what: String, times: int = 1) -> void:
	if engine.triggers == null:
		return
	if what != what.to_upper():
		for _i in times:
			Events.did(engine, entry.controller_id, what)
	elif source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD:
		engine.triggers.fire_object_event(engine, what, source, engine.triggers._ctx_for(engine, source))


## `n` counters on a permanent (through replacement statics: Doubling Season, Hardened Scales ...; Darksteel Angel's "can't have ... put on
## them"), and what triggers on it.
func put_counters_on(engine: RulesEngine, obj: GameObject, cname: String, n: int) -> void:
	var put := engine.add_counters(obj, cname, n)

	## "When this Class becomes level 2, ..." (CR 716): a Class is level 1 plus its level counters.
	if cname == "level" and put > 0 and engine.triggers != null:
		engine.triggers.fire_class_level(engine, obj, 1 + int(obj.counters.get("level", 0)))


## Draws `n` cards for `pid`. A card with dredge in their graveyard may replace each draw (CR 702.52a): the player
## is asked first. Returns false while the game waits for the answer; progress is kept in entry.choices so the effect
## picks up where it stopped.
func _draw_cards(engine: RulesEngine, entry: StackEntry, pid: int, n: int) -> bool:
	var key := "drawn_%d_%d" % [entry.cursor, pid]
	var done := int(entry.choices.get(key, 0))
	var used: Array = entry.ctx.get("draw_used", [])
	engine.state.cycling_card = entry.ctx.get("cycled")
	if n > 0:
		if not entry.choices.has(key + "_n"):
			used = used.duplicate()
			entry.choices[key + "_n"] = DrawRules.whole(engine, pid, n, used)
			entry.choices[key + "_used"] = used
		n = int(entry.choices[key + "_n"])
		used = entry.choices[key + "_used"]
	while done < n:
		## What happens instead of this draw (DrawRules), with the choices in it
		if entry.ctx.get("inner") is StackEntry:
			if not resolve(engine, entry.ctx["inner"]):
				entry.choices[key] = done
				return false
			entry.ctx.erase("inner")
			done += 1
			continue
		var turned_down: Array = entry.choices.get("%s_no_%d" % [key, done], [])
		var changed := DrawRules.about(engine, pid, used + turned_down, 0)
		if DrawRules.needs_entry(changed):
			if bool((changed["rule"] as Dictionary).get("may", false)):
				var skips := bool((changed["rule"] as Dictionary).get("skip", false))
				var how := _ask_yes_no(engine, entry, pid, "draw_%s_%d_%s" % [key, done, changed["key"]],
					"Skip this draw?" if skips else "Use %s instead of drawing a card?" % _name_of(engine, int(changed["src_id"])), [int(changed["src_id"])])
				if how.s == "paused":
					entry.choices[key] = done
					return false
				if not (bool(how.value) if how.s == "picked" else not skips and DrawRules.wise(engine, changed)):
					entry.choices["%s_no_%d" % [key, done]] = turned_down + [changed["key"]]
					continue
				if skips:
					done += 1
					continue
			DrawRules.spend(engine.state, changed)
			entry.ctx["inner"] = DrawRules.entry_for(engine, entry, pid, changed, used + turned_down)
			continue
		var opts := dredge_options(engine, pid)
		if not opts.is_empty():
			var ans := _ask(engine, entry, pid, "dredge_%d_%d_%d" % [entry.cursor, pid, done], "Dredge instead of drawing? Pick a card to return (or decline to draw).", opts, true)
			if ans.s == "paused":
				entry.choices[key] = done
				return false
			if ans.s == "picked":
				engine.kw.do_dredge(pid, int(ans.value))
				done += 1
				continue
		## ("For each card drawn this way, discard a card.")
		if engine.draw_card(pid, used + turned_down) != null and pid == entry.controller_id:
			entry.ctx["drawn_this_way"] = int(entry.ctx.get("drawn_this_way", 0)) + 1
		done += 1
	entry.choices[key] = done
	return true


## Choices {value, label, detail} for dredging in place of a draw; empty when the seat isn't a person.
func dredge_options(engine: RulesEngine, pid: int) -> Array:
	var out: Array = []
	if not engine.interactive_seats.has(pid):
		return out
	for opt in engine.kw.dredge_cards(pid):
		var o := _card_option(engine, int(opt.id))
		o["label"] = "Dredge %d: %s" % [int(opt.n), str(o.get("label", "card"))]
		o["detail"] = "Mill %d cards, then return it to your hand instead of drawing.\n%s" % [int(opt.n), str(o.get("detail", ""))]
		out.append(o)
	return out


# --- Asking the player ---------------------------------------------------------------------
## Asks `pid` to pick one of `options` ({value, label, detail}). Returns {"s": status, "value": v}:
##   "picked"   the player chose `value`
##   "declined" the player passed on an optional choice
##   "paused"   the game now waits for the answer; the effect must return before changing anything
##   "auto"     nobody to ask (rival or no options): the effect decides itself
## Answers are kept in entry.choices under `link`, so running the effect again after the answer finds them.
## An answer an earlier effect of the same ability got under this name isn't this one's ("Search your library for ... . If ..., repeat this
## process once"): each question is asked by the effect that needs it.
func _mine(entry: StackEntry, link: String) -> bool:
	if not entry.choices.has(link):
		return false
	var asked: Dictionary = entry.ctx.get("asked_at", {})
	if not asked.has(link) or int(asked[link]) == entry.cursor:
		return true
	entry.choices.erase(link)
	return false


func _asked_here(entry: StackEntry, link: String) -> void:
	(entry.ctx.get_or_add("asked_at", {}) as Dictionary)[link] = entry.cursor


func _ask(engine: RulesEngine, entry: StackEntry, pid: int, link: String, prompt: String, options: Array, optional: bool = false, kind: String = "PICK") -> Dictionary:
	if _mine(entry, link):
		var got: Variant = entry.choices[link]
		if got is bool:
			return {"s": "picked" if got else "declined", "value": got}
		return {"s": "picked", "value": got}
	if options.is_empty() or not engine.interactive_seats.has(pid):
		return {"s": "auto"}
	_asked_here(entry, link)
	var dec := PlayerDecision.new()
	dec.decision_id = engine.state.next_stack_id
	dec.kind = StringName(kind)
	dec.player_id = pid
	dec.stack_id = entry.stack_id
	dec.link = link
	dec.prompt = prompt
	dec.optional = optional
	dec.min_count = 0 if optional else 1
	dec.max_count = 1
	for o in options:
		dec.candidates.append(o.get("value"))
		dec.info[str(o.get("value"))] = {"label": str(o.get("label", o.get("value"))), "detail": str(o.get("detail", ""))}
	engine.state.pending_decision = dec
	engine.state.mode = EngineEnums.EngineMode.AWAITING_DECISION
	engine.state.awaiting = {player_id = pid, type = &"decision", decision_id = dec.decision_id}
	return {"s": "paused"}


func _ask_yes_no(engine: RulesEngine, entry: StackEntry, pid: int, link: String, prompt: String, show_ids: Array = []) -> Dictionary:
	if _mine(entry, link):
		return {"s": "picked", "value": bool(entry.choices[link])}
	if not engine.interactive_seats.has(pid):
		return {"s": "auto"}
	_asked_here(entry, link)
	var dec := PlayerDecision.new()
	dec.decision_id = engine.state.next_stack_id
	dec.kind = &"OPTIONAL_YES_NO"
	dec.player_id = pid
	dec.stack_id = entry.stack_id
	dec.link = link
	dec.prompt = prompt
	dec.show_ids = show_ids.duplicate()
	dec.optional = true
	dec.min_count = 0
	dec.max_count = 1
	engine.state.pending_decision = dec
	engine.state.mode = EngineEnums.EngineMode.AWAITING_DECISION
	engine.state.awaiting = {player_id = pid, type = &"decision", decision_id = dec.decision_id}
	return {"s": "paused"}


## {value, label, detail} for choosing a card.
func _card_option(engine: RulesEngine, oid: int) -> Dictionary:
	var c: GameObject = engine.state.objects.get(oid)
	var def := c.definition as CardDefinition if c != null and c.definition is CardDefinition else null
	if def == null:
		return {"value": oid, "label": "Card", "detail": ""}
	var rules := def.oracle_text.replace("\n", " ")
	if rules.length() > 170:
		rules = rules.substr(0, 167) + "..."
	return {"value": oid, "label": def.name, "detail": ("%s  %s\n%s" % [def.mana_cost, def.type_line, rules]).strip_edges()}


func _name_of(engine: RulesEngine, oid: int) -> String:
	var c: GameObject = engine.state.objects.get(oid)
	## (a spell's entry knows the card by the id it had in the hand; the copy of one has no card at all)
	if c == null:
		for e in (engine.state.stack as MagicStack).entries:
			var on := e as StackEntry
			if on.source_id == oid:
				c = engine.state.objects.get(on.object_id)
				if c == null and on.ctx.get("copy_def") is CardDefinition:
					return (on.ctx["copy_def"] as CardDefinition).name
	if c == null or not (c.definition is CardDefinition):
		return "the card"
	## (a Room with both doors locked has no name, but History still has to call it something)
	return ZoneManager.Rooms.copiable(c.definition as CardDefinition).name if (c.definition as CardDefinition).name == "" else (c.definition as CardDefinition).name


## Kinship: the card (from its printed type line) shares a creature type with the permanent (as it is now); changeling has them all.
func _shares_creature_type(engine: RulesEngine, card: GameObject, perm: GameObject) -> bool:
	if not (card.definition is CardDefinition) or not (perm.definition is CardDefinition):
		return false
	var cdef := card.definition as CardDefinition
	if not cdef.type_line.contains("Creature") and not cdef.type_line.contains("Kindred") and not cdef.type_line.contains("Tribal"):
		return false
	var card_subs: Array = []
	if cdef.type_line.contains("—"):
		for w in cdef.type_line.split("—")[1].strip_edges().split(" ", false):
			card_subs.append(str(w))
	var card_all := Query.prints_changeling(cdef)
	var perm_all := engine.layers != null and engine.layers.every_type(engine.state, perm)
	var perm_subs: Array = []
	var snap_subs: Variant = engine.layers.snapshot(engine.state, perm).get("subtypes", PackedStringArray()) if engine.layers != null else PackedStringArray()
	for s in snap_subs:
		perm_subs.append(str(s))
	if (card_all and not perm_subs.is_empty()) or (perm_all and not card_subs.is_empty()) or (card_all and perm_all):
		return true
	for s2 in card_subs:
		if perm_subs.has(s2):
			return true
	return false


# --- Keyword actions ------------------------------------------------------------------------

## After a keyword made `n` tokens like `def` one by one: the others that come with them (Doubling Season, Chatterfang), and "whenever you create a token".
func more_tokens(engine: RulesEngine, pid: int, def: CardDefinition, n: int = 1) -> Array:
	var out: Array = []
	if n <= 0 or def == null:
		return out
	for _i in engine.tokens_to_create(pid, def.is_creature(), n) - n:
		out.append(_spawn_token(engine, pid, def))
	for also in engine.tokens_too(pid, def, n):
		out.append(_spawn_token(engine, pid, also))
	engine.triggers.fire_player_event(engine, "TOKENS_CREATED", pid, {"creature_tokens": def.is_creature()})
	return out.filter(func(o: Variant) -> bool: return o != null)


func _spawn_token(engine: RulesEngine, pid: int, def: CardDefinition) -> GameObject:
	var obj: GameObject = engine.state.zones.create(pid, EngineEnums.ZoneId.BATTLEFIELD, {definition = def, is_token = true, controller_id = pid})
	if obj != null:
		engine.state.log.append(EngineEnums.EventType.ZONE_CHANGE, pid, {
			from_id = 0, to_id = obj.object_id, from_zone = -1, to_zone = EngineEnums.ZoneId.BATTLEFIELD, linked_from = 0,
		})
	return obj


func _permanents_of(engine: RulesEngine, pid: int, kind: String = "") -> Array:
	var out: Array = []
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return out
	for oid in bf.object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or o.controller_id != pid or not (o.definition is CardDefinition):
			continue
		## (what it is now: an animated land is a creature, a face-down card nothing else)
		if kind != "" and kind != "permanent" and not engine.layers.line_now(engine.state, o).to_lower().contains(kind.to_lower()):
			continue
		out.append(o)
	return out


## Sacrifice N (CR 701.17): each affected player picks their own. The rival gives up its cheapest first.
func _sacrifice(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	## "... you may sacrifice it": the permanent the trigger is about, if you control it (CR 701.21a)
	if bool(fx.params.get("trigger_object", false)):
		var tso: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
		if tso != null and tso.zone == EngineEnums.ZoneId.BATTLEFIELD and tso.controller_id == entry.controller_id:
			note_sacrificed(engine, entry, tso)
			engine.state.zones.sacrifice(tso.object_id)
			if engine.sba != null:
				engine.sba.check(engine)
		return
	if bool(fx.params.get("created", false)) or bool(fx.params.get("attached", false)):
		for own in _affected(engine, entry, source, fx):
			if (own as GameObject).controller_id == entry.controller_id:
				note_sacrificed(engine, entry, own)
				engine.state.zones.sacrifice((own as GameObject).object_id)
		if engine.sba != null:
			engine.sba.check(engine)
		return
	if fx.params.has("obj"):
		var gvr: GameObject = engine.state.objects.get(int(fx.params["obj"]))
		if gvr != null and gvr.zone == EngineEnums.ZoneId.BATTLEFIELD and gvr.controller_id == entry.controller_id:
			note_sacrificed(engine, entry, gvr)
			engine.state.zones.sacrifice(gvr.object_id)
			if engine.sba != null:
				engine.sba.check(engine)
		return
	var n := int(fx.params.get("n", 1))
	if bool(fx.params.get("self", false)) or fx.params.has("target"):
		## "Sacrifice ~" as an effect, or "Target creature you control deals damage ... Then sacrifice it.": only its controller can (CR 701.21a).
		var gone := source
		if fx.params.has("target"):
			var gslot := int(fx.params["target"])
			gone = engine.state.objects.get(int(entry.targets[gslot])) as GameObject if gslot < entry.targets.size() else null
		if gone != null and gone.zone == EngineEnums.ZoneId.BATTLEFIELD and (not fx.params.has("target") or gone.controller_id == entry.controller_id \
				or (fx.params.has("who") and _players_for(engine, entry, str(fx.params["who"])).has(gone.controller_id))):
			note_sacrificed(engine, entry, gone)
			engine.state.zones.sacrifice(gone.object_id)
			if engine.sba != null:
				engine.sba.check(engine)
		return
	var plan := {}
	for pid in _players_for(engine, entry, str(fx.params.get("who", "EACH_OPPONENT"))):
		var mine := _permanents_of(engine, int(pid), str(fx.params.get("type", "")))
		## A full query ("another artifact or creature") narrows what can be sacrificed.
		var sq: Variant = fx.params.get("query", null)
		if sq is Dictionary:
			mine = mine.filter(func(o: GameObject) -> bool: return Query._matches(o, source, sq as Dictionary))
		if str(fx.params.get("to", "")) == "":
			mine = mine.filter(engine.can_be_sacrificed)
		var chosen: Array = []
		for i in mini(n, mine.size()):
			var options: Array = []
			for o in mine:
				if not chosen.has(o.object_id):
					options.append(_card_option(engine, o.object_id))
			var ans := _ask(engine, entry, int(pid), "sac_%d_%d" % [pid, i], "%s a permanent (%d of %d)." % [{"HAND": "Return", "EXILE": "Exile"}.get(str(fx.params.get("to", "")), "Sacrifice"), i + 1, n], options)
			if ans.s == "paused":
				return
			if ans.s == "picked":
				chosen.append(int(ans.value))
			else:
				var worst: GameObject = null
				var worst_score := 1000000
				for o2 in mine:
					if chosen.has(o2.object_id):
						continue
					var d2 := o2.definition as CardDefinition
					var sc := -1 if o2.is_token else d2.cmc * 2 + engine.power_of(o2) + (6 if d2.is_land() else 0)
					if sc < worst_score:
						worst_score = sc
						worst = o2
				if worst != null:
					chosen.append(worst.object_id)
		plan[pid] = chosen
	var gone := 0
	for pid in plan.keys():
		for oid in plan[pid]:
			var o3: GameObject = engine.state.objects.get(int(oid))
			if o3 != null and o3.zone == EngineEnums.ZoneId.BATTLEFIELD:
				gone += 1
				## ("return a permanent you control to its owner's hand" isn't a sacrifice)
				if str(fx.params.get("to", "")) == "":
					o3.marks["sacrificed"] = true
					## ("You gain life equal to that creature's toughness.")
					note_sacrificed(engine, entry, o3)
				var went: GameObject = engine.state.zones.move(o3.object_id, EngineEnums.ZoneId.HAND if str(fx.params.get("to", "")) == "HAND" else (EngineEnums.ZoneId.EXILE if str(fx.params.get("to", "")) == "EXILE" else EngineEnums.ZoneId.GRAVEYARD), o3.owner_id)
				if str(fx.params.get("to", "")) == "EXILE":
					_remember_exiled(engine, entry, went)
	entry.ctx["sacrificed"] = gone  ## "... for each creature sacrificed this way"
	if engine.sba != null:
		engine.sba.check(engine)


## What was sacrificed for this spell or ability, or else for the spell ~ was (emerge, "as an additional cost").
static func _given_up(entry: StackEntry, source: GameObject, what: String) -> int:
	if entry.ctx.has(what) or source == null:
		return int(entry.ctx.get(what, 0))
	return int((source.marks.get("sac_sizes", {}) as Dictionary).get(what, 0))


## Proliferate (CR 701.34): your good counters and your opponents' bad ones grow by one.
func _proliferate(engine: RulesEngine, entry: StackEntry) -> void:
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf != null:
		for oid in bf.object_ids:
			var o: GameObject = engine.state.objects.get(oid)
			if o == null:
				continue
			var mine := o.controller_id == entry.controller_id
			for k in o.counters.keys():
				if int(o.counters[k]) <= 0 or str(k) == "renowned":
					continue
				if mine != (str(k) in TargetingManager.UNWANTED):
					if engine.add_counters(o, str(k), 1, entry.controller_id) > 0 and not (entry.ctx.get_or_add("proliferated", []) as Array).has(o.object_id):
						(entry.ctx["proliferated"] as Array).append(o.object_id)
	for p in engine.state.players:
		if p.player_id != entry.controller_id and p.poison > 0:
			engine.give_player_counters(p.player_id, "poison", 1, entry.controller_id)
		if p.player_id != entry.controller_id and p.rad > 0:
			engine.give_player_counters(p.player_id, "rad", 1, entry.controller_id)


## "Whenever a creature you control explores" (CR 701.44d): once it's all done.
func _explored(engine: RulesEngine, who: GameObject, card: GameObject = null) -> void:
	if engine.triggers != null:
		var ctx := engine.triggers._ctx_for(engine, who)
		ctx["vs"] = card
		engine.triggers.fire_object_event(engine, "EXPLORED", who, ctx)


## Amass N (CR 701.47): +N counters on your Army, making a 0/0 Army token first if you have none.
func _amass(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var n := _value(engine, entry, source, fx.params.get("n", 1))
	var army: GameObject = null
	for o in _permanents_of(engine, entry.controller_id, "Army"):
		army = o
		break
	var kind := str(fx.params.get("subtype", "Zombie"))
	if army == null:
		army = _spawn_token(engine, entry.controller_id, tokens.from_spec({"subtypes": [kind, "Army"], "colors": ["B"], "p": "0", "t": "0"}))
		if army != null:
			more_tokens(engine, entry.controller_id, army.definition as CardDefinition)
	## "If it isn't an Orc, it becomes an Orc in addition to its other types." (CR 701.47a)
	elif not Query._matches(army, source if source != null else army, {"subtype": kind}):
		var also := ContinuousEffect.new()
		also.until_eot = false
		also.object_ids = [army.object_id]
		also.controller_id = entry.controller_id
		also.source_id = entry.source_id
		also.timestamp = engine.state.next_timestamp
		engine.state.next_timestamp += 1
		also.add_subtypes.append(kind)
		engine.state.effects.append(also)
	if army != null:
		engine.add_counters(army, "+1/+1", n)
		## ("attach ~ to the amassed Army")
		entry.ctx["created_ids"] = [army.object_id]
		entry.ctx["last_created"] = army.object_id


## Bolster N (CR 701.39): +N counters on the creature you control with the least toughness.
func _bolster(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var n := _value(engine, entry, source, fx.params.get("n", 1))
	var weakest: GameObject = null
	for o in _permanents_of(engine, entry.controller_id, "Creature"):
		if weakest == null or engine.toughness_of(o) < engine.toughness_of(weakest):
			weakest = o
	entry.ctx["bolstered"] = weakest.object_id if weakest != null else 0
	if weakest != null:
		engine.add_counters(weakest, "+1/+1", n)


## Fabricate N (CR 702.123): N +1/+1 counters on it, or N 1/1 Servo artifact creatures.
func _fabricate(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var n := int(fx.params.get("n", 1))
	var pid := entry.controller_id
	var nm := (source.definition as CardDefinition).name if source != null and source.definition is CardDefinition else "it"
	var ans := _ask_yes_no(engine, entry, pid, "fabricate", "Fabricate %d: put %d +1/+1 counter(s) on %s? (No creates %d Servo token(s).)" % [n, n, nm, n])
	if ans.s == "paused":
		return
	var counters := true if ans.s == "auto" else bool(ans.value)
	if counters and source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD:
		engine.add_counters(source, "+1/+1", n)
		return
	var servo := tokens.from_spec({"subtypes": ["Servo"], "colors": [], "p": "1", "t": "1", "artifact": true})
	for _i in n:
		_spawn_token(engine, pid, servo)
	more_tokens(engine, pid, servo, n)


## Cascade (CR 702.85): exile cards from the top until a nonland card with lesser mana value, cast it free.
func _cascade(engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	var pid := entry.controller_id
	var spell: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
	var limit := (spell.definition as CardDefinition).cmc if spell != null and spell.definition is CardDefinition else (source.definition as CardDefinition).cmc if source != null and source.definition is CardDefinition else 0
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	if lib == null:
		return
	if not entry.ctx.has("cas_done"):
		var skipped: Array = []
		var found_id := -1
		var guard := 0
		while not lib.object_ids.is_empty() and guard < 200:
			guard += 1
			var top: GameObject = engine.state.objects.get(lib.object_ids[0])
			if top == null:
				lib.object_ids.remove_at(0)
				continue
			var moved: GameObject = engine.state.zones.move(top.object_id, EngineEnums.ZoneId.EXILE, pid)
			if moved == null:
				break
			var def := moved.definition as CardDefinition if moved.definition is CardDefinition else null
			if def != null and not def.is_land() and def.cmc < limit:
				found_id = moved.object_id
				break
			skipped.append(moved.object_id)
		entry.ctx["cas_done"] = true
		entry.ctx["cas_found"] = found_id
		entry.ctx["cas_skipped"] = skipped
	## "As you cascade, you may put a land card from among the exiled cards onto the battlefield tapped." (Averna)
	if entry.ctx.has("cas_skipped"):
		var aside: Array = entry.ctx["cas_skipped"]
		if RulesEngine.RuleWords.standing(engine.state, "cascade_land").any(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == pid):
			var lands: Array = []
			for lid in aside:
				var land: GameObject = engine.state.objects.get(int(lid))
				if land != null and land.definition is CardDefinition and (land.definition as CardDefinition).is_land():
					lands.append(_card_option(engine, int(lid)))
			if not lands.is_empty():
				var pick := _ask(engine, entry, pid, "cascade_land", "Put an exiled land card onto the battlefield tapped?", lands, true)
				if pick.s == "paused":
					return
				var chosen := int(pick.value) if pick.s == "picked" else (int((lands[0] as Dictionary)["value"]) if pick.s == "auto" else 0)
				if chosen != 0:
					aside.erase(chosen)
					var down: GameObject = engine.state.zones.move(chosen, EngineEnums.ZoneId.BATTLEFIELD, pid)
					if down != null:
						engine.land_tapped(down)
		engine.state.rng.shuffle(aside)
		for oid in aside:
			engine.put_library_bottom(int(oid), pid)
		entry.ctx.erase("cas_skipped")
	var fid := int(entry.ctx.get("cas_found", -1))
	var found: GameObject = engine.state.objects.get(fid)
	if found == null or found.zone != EngineEnums.ZoneId.EXILE:
		return
	var ans := _ask_yes_no(engine, entry, pid, "cascade_cast", "Cascade: cast %s without paying its mana cost? (No puts it on the bottom of your library.)" % _name_of(engine, fid), [fid])
	if ans.s == "paused":
		return
	var cast_it := true if ans.s == "auto" else bool(ans.value)
	if cast_it and PlayEffects.cast_asking(self, engine, entry, pid, fid) != "no":
		return
	engine.put_library_bottom(fid, pid)


## Undying / persist (CR 702.93, 702.79): the creature that just died comes back with a counter.
func _return_self(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.GRAVEYARD or source.is_token:
		return
	var back: GameObject = engine.state.zones.move(source.object_id, EngineEnums.ZoneId.BATTLEFIELD, source.owner_id)
	if back != null:
		var cname := str(fx.params.get("name", "+1/+1"))
		engine.add_counters(back, cname, 1)


# --- Search, scry, fights, equipment -----------------------------------------------------

## "Search your library for a basic land card, put it onto the battlefield tapped, then shuffle."
## The game picks the card: for lands, a type you have fewer of, favouring your commander's colors.
func _search_library(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	## Several different cards ("a Forest card and a Plains card"): one search for each filter.
	if fx.params.has("filters"):
		var fi := 0
		for one_filter in fx.params["filters"]:
			var sub := AbilityEffect.new()
			sub.kind = fx.kind
			sub.params = fx.params.duplicate()
			sub.params.erase("filters")
			sub.params["filter"] = one_filter
			sub.params["n"] = 1
			sub.params["link_prefix"] = "f%d_" % fi
			sub.params["no_shuffle"] = fi < (fx.params["filters"] as Array).size() - 1
			_search_library(engine, entry, source, sub)
			if engine.state.mode == EngineEnums.EngineMode.AWAITING_DECISION:
				return
			fi += 1
		return
	var pid := _acting_player(entry, fx)
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	if lib == null:
		return
	var filt: Dictionary = fx.params.get("filter", {})
	## "... with mana value X or less" (Green Sun's Zenith-style): X as the spell was cast (or the "where X is" amount)
	if filt.has("mv_max_x"):
		filt = filt.duplicate()
		filt["mv_max"] = _value(engine, entry, source, filt["mv_max_x"])
		filt.erase("mv_max_x")
	## ("up to X cards": a counted amount)
	var want := _value(engine, entry, source, fx.params.get("n", 1))
	var dest := EngineEnums.ZoneId.BATTLEFIELD if str(fx.params.get("to", "HAND")) == "BATTLEFIELD" else EngineEnums.ZoneId.HAND
	var put_top := str(fx.params.get("to", "HAND")) == "TOP"
	var top_ids: Array = []
	var lprefix := str(fx.params.get("link_prefix", ""))
	var ref := _ref(entry, source)
	var shared_type := ""
	## A person at the table picks the card (one entry per card name; they may also decline to find one).
	if engine.interactive_seats.has(pid) and not bool(fx.params.get("same_type", false)):
		var picked: Array = []
		for i in want:
			var options: Array = []
			var seen := {}
			for oid in SearchEffects.open(engine, pid, pid):
				var cand0: GameObject = engine.state.objects.get(oid)
				if cand0 == null or picked.has(int(oid)) or not Query._matches(cand0, ref, filt):
					continue
				var nm := _name_of(engine, int(oid))
				if seen.has(nm):
					continue
				seen[nm] = true
				options.append(_card_option(engine, int(oid)))
			if options.is_empty():
				break
			var ans := _ask(engine, entry, pid, "%ssearch_%d" % [lprefix, i], "Search your library: choose a card (or decline to find nothing).", options, true)
			if ans.s == "paused":
				return
			if ans.s != "picked":
				break
			picked.append(int(ans.value))
		for pid_card in picked:
			if put_top:
				top_ids.append(int(pid_card))
				(entry.ctx.get_or_add("picked_ids", []) as Array).append(int(pid_card))
				continue
			var got: GameObject = engine.state.zones.move(int(pid_card), dest, pid)
			if got != null:
				(entry.ctx.get_or_add("picked_ids", []) as Array).append(got.object_id)
			if got != null and dest == EngineEnums.ZoneId.BATTLEFIELD:
				got.tapped = got.tapped or bool(fx.params.get("tapped", false))
				entry.ctx["last_moved"] = got.object_id
				(entry.ctx.get_or_add("landed_ids", []) as Array).append(got.object_id)
		if not bool(fx.params.get("no_shuffle", false)):
			engine.searched(pid)
			engine.shuffle_library(pid)
		_put_on_top(lib, top_ids, engine)
		return
	for _i in want:
		var best_id := -1
		var best_score := -1000000
		for oid in SearchEffects.open(engine, pid, pid):
			var cand: GameObject = engine.state.objects.get(oid)
			if cand == null or top_ids.has(int(oid)) or not Query._matches(cand, ref, filt):
				continue
			## "that share a land type": the second land must share a basic land type with the first.
			if bool(fx.params.get("same_type", false)) and shared_type != "" and not (cand.definition as CardDefinition).type_line.contains(shared_type):
				continue
			var sc := _search_score(engine, pid, cand)
			if sc > best_score:
				best_score = sc
				best_id = int(oid)
		if best_id < 0:
			break
		var found_def := (engine.state.objects[best_id] as GameObject).definition as CardDefinition
		if bool(fx.params.get("same_type", false)) and shared_type == "":
			for bt in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
				if found_def.type_line.contains(bt):
					shared_type = bt
					break
		if put_top:
			top_ids.append(best_id)
			(entry.ctx.get_or_add("picked_ids", []) as Array).append(best_id)
			continue
		var moved: GameObject = engine.state.zones.move(best_id, dest, pid)
		if moved != null:
			(entry.ctx.get_or_add("picked_ids", []) as Array).append(moved.object_id)
		if moved != null and dest == EngineEnums.ZoneId.BATTLEFIELD:
			moved.tapped = moved.tapped or bool(fx.params.get("tapped", false))
			entry.ctx["last_moved"] = moved.object_id
			(entry.ctx.get_or_add("landed_ids", []) as Array).append(moved.object_id)
	if not bool(fx.params.get("no_shuffle", false)):
		engine.searched(pid)
		engine.shuffle_library(pid)
	_put_on_top(lib, top_ids, engine)


## Cards a search found stay in the library; after the shuffle they go on top (the first found ends up topmost).
func _put_on_top(lib: Zone, ids: Array, engine: RulesEngine = null) -> void:
	if engine != null and not engine.state.found_by.is_empty():
		for id in ids:
			engine.state.zones.move(int(id), EngineEnums.ZoneId.EXILE)
		return
	for i in range(ids.size() - 1, -1, -1):
		if lib.object_ids.has(int(ids[i])):
			lib.object_ids.erase(int(ids[i]))
			lib.object_ids.insert(0, int(ids[i]))


func _search_score(engine: RulesEngine, pid: int, cand: GameObject) -> int:
	var def := cand.definition as CardDefinition if cand.definition is CardDefinition else null
	if def == null:
		return 0
	if not def.is_land():
		return def.cmc
	var identity := engine.commander_identity(pid)
	var score := 5
	for pair in [["Plains", "W"], ["Island", "U"], ["Swamp", "B"], ["Mountain", "R"], ["Forest", "G"]]:
		if def.type_line.contains(str(pair[0])):
			if identity.has(str(pair[1])):
				score += 10
			score -= 3 * _controlled_of_type(engine, pid, str(pair[0]))
	return score


func _controlled_of_type(engine: RulesEngine, pid: int, subtype: String) -> int:
	var n := 0
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return 0
	for oid in bf.object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o != null and o.controller_id == pid and o.definition is CardDefinition and (o.definition as CardDefinition).type_line.contains(subtype):
			n += 1
	return n


## Scry N (CR 701.22): see _look_at_top.
func _scry(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	## "If you would scry a number of cards, draw that many cards instead."
	for pair in RulesEngine.RuleWords.standing(engine.state, "scry_draws"):
		if (pair[0] as GameObject).controller_id == entry.controller_id:
			SpareEffects._do(self, engine, entry, engine.state.objects.get(entry.source_id), "DRAW", {"n": int(fx.params.get("n", 1))})
			return
	## "If you would scry a number of cards, scry that many cards plus one instead."
	var extra := 0
	for more in RulesEngine.RuleWords.standing(engine.state, "scry_more"):
		if (more[0] as GameObject).controller_id == entry.controller_id:
			extra += int((more[1] as Dictionary)["scry_more"])
	_look_at_top(engine, entry, int(fx.params.get("n", 1)) + (extra if int(fx.params.get("n", 1)) > 0 else 0), false)


## CR 701.14: each creature deals damage equal to its power to the other. "one_sided": only `a` deals damage.
func _fight(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var a := _object_ref(engine, entry, source, fx.params.get("a", "SELF"))
	var b := _object_ref(engine, entry, source, fx.params.get("b", 0))
	if a == null or b == null or a.object_id == b.object_id:
		return
	if a.zone != EngineEnums.ZoneId.BATTLEFIELD or b.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var pa := engine.power_of(a)
	var pb := engine.power_of(b)
	## (`quiet`: they deal damage to each other, but nothing fought)
	if engine.triggers != null and not bool(fx.params.get("one_sided", false)) and not bool(fx.params.get("quiet", false)):
		for brawler in [a, b]:
			(brawler as GameObject).marks["brawled_turn"] = engine.state.turn_number
		engine.triggers.fire_object_event(engine, "FIGHTS", a, engine.triggers._ctx_for(engine, a))
		engine.triggers.fire_object_event(engine, "FIGHTS", b, engine.triggers._ctx_for(engine, b))
	var over := _spilled(engine, a, b, pa, fx)
	var whose := b.controller_id
	engine.damage_object(a, b, pa - over)
	if over > 0:
		_damage_player(engine, entry, whose, over, a.object_id)
	if not bool(fx.params.get("one_sided", false)):
		engine.damage_object(b, a, pb)
	if engine.sba != null:
		engine.sba.check(engine)


## The permanent an ability was given by ("Sacrifice Blazing Torch: Blazing Torch deals 2 damage to any target"), as it was if it's gone.
func _giver(engine: RulesEngine, entry: StackEntry, id: int) -> GameObject:
	var o: GameObject = engine.state.objects.get(id)
	if o != null:
		return o
	var ghost := GameObject.new()
	ghost.object_id = id
	ghost.owner_id = entry.controller_id
	ghost.controller_id = entry.controller_id
	if engine.state.left_defs.get(id) is CardDefinition:
		ghost.definition = engine.state.left_defs[id]
	return ghost


func _object_ref(engine: RulesEngine, entry: StackEntry, source: GameObject, ref: Variant) -> GameObject:
	if str(ref) == "SELF":
		return source
	## "that card" / "that land": the object that set the trigger off.
	if str(ref) == "TRIGGER_OBJECT":
		return engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
	## the card an effect before put onto the battlefield
	if str(ref) == "MOVED":
		return engine.state.objects.get(int(entry.ctx.get("last_moved", 0)))
	## (a target of the ability this reflexive one came from)
	if str(ref).begins_with("OUTER_"):
		var before: Array = entry.ctx.get("outer_targets", [])
		return engine.state.objects.get(int(before[int(str(ref).substr(6))])) if int(str(ref).substr(6)) < before.size() else null
	if str(ref).begins_with("ID_"):
		return engine.state.objects.get(int(str(ref).substr(3)))
	## "enchanted creature fights ..."
	if str(ref) == "HOST":
		return engine.state.objects.get(AttachEffects.host_of(entry, source))
	var idx := int(ref)
	if idx < 0 or idx >= entry.targets.size():
		return null
	return engine.state.objects.get(int(entry.targets[idx]))


## "As ~ enters, choose a creature type": the player picks (the rival takes the type it has most of).
func _choose_type(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect = null) -> void:
	if source == null:
		return
	var pid := entry.controller_id
	if fx != null and str(fx.params.get("who", "")) == "OPPONENT":
		pid = engine.next_opponent(pid)
	if fx != null and bool(fx.params.get("land", false)):
		var land := _pick_basic(engine, entry, "chosen_type")
		if land != "":
			source.chosen_type = land
		return
	var options := _creature_types(engine, pid, source)
	## ("a creature type that hasn't been noted for ~")
	if fx != null and bool(fx.params.get("fresh", false)):
		var noted: Array = source.marks.get_or_add("noted_types", [])
		options = options.filter(func(o: Dictionary) -> bool: return not noted.has(str(o["value"])))
	var names: Array = options.map(func(o: Dictionary) -> String: return str(o["value"]))
	var ans := _ask(engine, entry, pid, "chosen_type", "Choose a creature type.", options)
	if ans.s == "paused":
		return
	if ans.s == "picked":
		source.chosen_type = str(ans.value)
	elif not names.is_empty():
		source.chosen_type = str(names[0])
	if fx != null and bool(fx.params.get("fresh", false)) and not (source.marks["noted_types"] as Array).has(source.chosen_type):
		(source.marks["noted_types"] as Array).append(source.chosen_type)


## Every creature type there is, for "choose a creature type" (CR 205.3m): first the ones your own cards have, then the ones of the cards you can
## see of the other players, then the rest. The other way round for a choice that does harm ("Creatures of the chosen type get -1/-1").
func _creature_types(engine: RulesEngine, pid: int, source: GameObject) -> Array:
	var mine := {}
	var theirs := {}
	for oid in engine.state.objects:
		var o: GameObject = engine.state.objects[oid]
		if o == null or not (o.definition is CardDefinition) or not (o.definition as CardDefinition).is_creature():
			continue
		var seen := o.zone in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.GRAVEYARD, EngineEnums.ZoneId.EXILE] and not o.face_down
		if o.owner_id != pid and not seen:
			continue
		var counts := mine if o.owner_id == pid else theirs
		for t in Query._subtype_words((o.definition as CardDefinition).type_line):
			if SubtypeDb.is_creature_type(str(t)):
				counts[str(t)] = int(counts.get(str(t), 0)) + 1
	var text := (source.definition as CardDefinition).oracle_text.to_lower() if source != null and source.definition is CardDefinition else ""
	var harm := RegEx.create_from_string("chosen type[^.]*(?: get -| can't|your opponents control)|(?:destroy|exile) (?:all|each)|-\\d+/-\\d+").search(text) != null
	var options: Array = []
	var had := {}
	for part in ([[theirs, "%d of the other cards you can see"], [mine, "%d of your cards"]] if harm else [[mine, "%d of your cards"], [theirs, "%d of the other cards you can see"]]):
		var counts2: Dictionary = part[0]
		var names: Array = counts2.keys()
		names.sort_custom(func(a, b) -> bool: return int(counts2[a]) > int(counts2[b]) or (int(counts2[a]) == int(counts2[b]) and str(a) < str(b)))
		for n in names:
			if not had.has(n):
				had[n] = true
				options.append({"value": str(n), "label": str(n), "detail": str(part[1]) % int(counts2[n])})
	var rest: Array = Array(SubtypeDb.NAMES).filter(func(n2: String) -> bool: return not had.has(n2) and SubtypeDb.is_creature_type(n2))
	rest.sort()
	for n3 in rest:
		options.append({"value": str(n3), "label": str(n3), "detail": ""})
	return options


## Discover X (CR 701.57): exile cards from the top of your library until a nonland card with mana
## value X or less. You may cast it without paying its mana cost; if you don't (or can't) it goes to
## your hand. The rest go to the bottom of the library in a random order.
func _discover(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var x := _value(engine, entry, source, fx.params.get("n", 0))
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	if lib == null:
		return
	## The exile step runs once; a pause for the cast question re-runs this effect afterwards.
	if not entry.ctx.has("dc_done"):
		Events.did(engine, pid, "discover", {"n": x})
		var skipped: Array = []
		var found_id := -1
		var guard := 0
		while not lib.object_ids.is_empty() and guard < 200:
			guard += 1
			var top: GameObject = engine.state.objects.get(lib.object_ids[0])
			if top == null:
				lib.object_ids.remove_at(0)
				continue
			var moved: GameObject = engine.state.zones.move(top.object_id, EngineEnums.ZoneId.EXILE, pid)
			if moved == null:
				break
			var def := moved.definition as CardDefinition if moved.definition is CardDefinition else null
			if def != null and not def.is_land() and def.cmc <= x:
				found_id = moved.object_id
				break
			skipped.append(moved.object_id)
		engine.state.rng.shuffle(skipped)
		for oid in skipped:
			var back: GameObject = engine.state.zones.move(int(oid), EngineEnums.ZoneId.LIBRARY, pid)
			if back != null:
				lib.object_ids.erase(back.object_id)
				lib.object_ids.append(back.object_id)
		entry.ctx["dc_done"] = true
		entry.ctx["dc_found"] = found_id
		var fd: GameObject = engine.state.objects.get(found_id)
		entry.ctx["dc_mv"] = (fd.definition as CardDefinition).cmc if fd != null and fd.definition is CardDefinition else x
	var fid := int(entry.ctx.get("dc_found", -1))
	var found: GameObject = engine.state.objects.get(fid)
	if found == null or found.zone != EngineEnums.ZoneId.EXILE:
		return
	var ans := _ask_yes_no(engine, entry, pid, "discover_cast", "Discover: cast %s without paying its mana cost? (No puts it into your hand.)" % _name_of(engine, fid), [fid])
	if ans.s == "paused":
		return
	var cast_it := true if ans.s == "auto" else bool(ans.value)
	if cast_it and PlayEffects.cast_asking(self, engine, entry, pid, fid) != "no":
		return
	engine.state.zones.move(fid, EngineEnums.ZoneId.HAND, pid)


static func _match_against(source: GameObject) -> bool:
	if not (source.definition is CardDefinition):
		return false
	return RegEx.create_from_string("(?i)protection from (?:the|that) (?:chosen )?color|(?:destroy|return|exile|damage to each|tap) [^.]*(?:chosen color|that color|color of your choice)").search(
		(source.definition as CardDefinition).oracle_text) != null


## "As ~ enters, choose a color other than green": the player picks; the rival takes the first fitting
## color of its commander's identity.
func _choose_color(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null:
		return
	var avoid := str(fx.params.get("not", ""))
	var names := {"W": "White", "U": "Blue", "B": "Black", "R": "Red", "G": "Green", "colorless": "Colorless", "artifacts": "Artifacts"}
	var order: Array = []
	## (a color to be protected from, or to be hurt: the one the rivals have most of)
	if _match_against(source):
		var tally := {}
		for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
			var o: GameObject = engine.state.objects.get(oid)
			if o != null and o.controller_id != entry.controller_id and o.definition is CardDefinition:
				for oc in o.colors_now():
					tally[str(oc)] = int(tally.get(str(oc), 0)) + 1
		order = tally.keys().filter(func(tc: String) -> bool: return tc != avoid)
		order.sort_custom(func(a: String, b: String) -> bool: return int(tally[a]) > int(tally[b]))
	for c in engine.commander_identity(entry.controller_id):
		if str(c) != avoid and not order.has(str(c)):
			order.append(str(c))
	for c2 in ["W", "U", "B", "R", "G"] + (fx.params.get("also", []) as Array):
		if c2 != avoid and not order.has(c2):
			order.append(c2)
	var options: Array = []
	for c3 in order:
		options.append({"value": c3, "label": names[c3], "detail": ""})
	var ans := _ask(engine, entry, entry.controller_id, "chosen_color", "Choose a color.", options)
	if ans.s == "paused":
		return
	source.chosen_color = str(ans.value) if ans.s == "picked" else str(order[0])


## Hideaway N (CR 702.75): look at the top N cards, exile one face down, put the rest on the bottom in a
## random order. The permanent remembers which card (hideaway_card). The player picks; the rival takes the best.
func _hideaway(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null:
		return
	var pid := entry.controller_id
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	if lib == null or lib.is_empty():
		return
	var ids: Array = []
	for i in mini(int(fx.params.get("n", 1)), lib.object_ids.size()):
		ids.append(int(lib.object_ids[i]))
	var options: Array = []
	for oid in ids:
		options.append(_card_option(engine, int(oid)))
	var ans := _ask(engine, entry, pid, "hideaway", "Hideaway: choose a card to exile face down. The rest go to the bottom.", options)
	if ans.s == "paused":
		return
	var best_id := -1
	if ans.s == "picked":
		best_id = int(ans.value)
	else:
		var best_score := -1
		for oid in ids:
			var c: GameObject = engine.state.objects.get(oid)
			if c == null or not (c.definition is CardDefinition):
				continue
			var def := c.definition as CardDefinition
			var sc := 1 if def.is_land() else 2 + def.cmc
			if sc > best_score:
				best_score = sc
				best_id = int(oid)
	if best_id < 0:
		return
	var hidden: GameObject = engine.state.zones.move(best_id, EngineEnums.ZoneId.EXILE, pid)
	if hidden != null:
		source.hideaway_card = hidden.object_id
	ids.erase(best_id)
	engine.state.rng.shuffle(ids)
	for oid in ids:
		engine.put_library_bottom(int(oid), pid)


## "You may play the exiled card without paying its mana cost [if creatures you control have total power N
## or greater]": checked as the ability resolves. Lands are played (if a land drop is left), spells are cast.
func _play_hidden(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.hideaway_card == 0:
		return
	var pid := entry.controller_id
	var need := int(fx.params.get("min_total_power", 0))
	if need > 0:
		var total := 0
		for o in _each(engine, entry, source, {"controller": "SOURCE_CONTROLLER", "type": "creature"}):
			total += engine.power_of(o)
		if total < need:
			_note(engine, pid, "%s: creatures you control have total power %d, and you need %d to play the exiled card." % [_name_of(engine, source.object_id), total, need])
			return
	var card: GameObject = engine.state.objects.get(source.hideaway_card)
	if card == null or card.zone != EngineEnums.ZoneId.EXILE or not (card.definition is CardDefinition):
		return
	var def := card.definition as CardDefinition
	var yn := _ask_yes_no(engine, entry, pid, "play_hidden", "Play %s from exile without paying its mana cost?" % def.name, [card.object_id])
	if yn.s == "paused":
		return
	if yn.s == "picked" and not bool(yn.value):
		return
	if def.is_land():
		if not engine.can_play_land_now(pid):
			_note(engine, pid, "You can't play another land this turn, so %s stays exiled." % def.name)
			return
		engine.state.zones.move(card.object_id, EngineEnums.ZoneId.BATTLEFIELD, pid)
		engine.note_land_played(pid)
		source.hideaway_card = 0
		return
	var went := PlayEffects.cast_asking(self, engine, entry, pid, card.object_id)
	if went == "paused":
		return
	if went == "cast":
		source.hideaway_card = 0
	else:
		_note(engine, pid, "%s couldn't be cast right now, so it stays exiled." % def.name)


func _mill(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	## (the milled cards are remembered for "from among them" and "milled this way", wherever they went)
	var milled: Array = entry.ctx.get_or_add("milled", [])
	var cards: Array = entry.ctx.get_or_add("milled_cards", [])
	var fresh: Array = []
	## (an amount like "that many" or X too)
	var n := _value(engine, entry, _own(engine, entry), fx.params.get("n", 1))
	for pid in _players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
		var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
		for _i in engine.cards_to_mill(int(pid), n):
			if lib == null or lib.is_empty():
				break
			var gone: GameObject = engine.state.zones.move(int(lib.object_ids[0]), EngineEnums.ZoneId.GRAVEYARD, pid)
			if gone != null:
				gone.marks["gy_milled"] = true
				milled.append(gone.object_id)
				cards.append(gone)
				fresh.append(gone)
	if engine.triggers != null and not fresh.is_empty():
		engine.triggers.on_milled(engine, fresh)


## Discard N (CR 701.8): the player picks the cards; the rival throws away its cheapest (extra lands first).
func _discard(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	## "Discard your hand" / "Each player discards their hand": no choices; the controller's count feeds "draw that many cards".
	if bool(fx.params.get("all", false)):
		for hpid in _players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
			var hz: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, int(hpid))
			var count := 0
			if hz != null:
				for hoid in hz.object_ids.duplicate():
					engine.discard_card(int(hpid), int(hoid))
					count += 1
			if int(hpid) == entry.controller_id:
				entry.ctx["discarded"] = count
		return
	var n := _value(engine, entry, _own(engine, entry), fx.params.get("n", 1))
	var plan := {}
	for pid in _players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
		var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
		var chosen: Array = []
		## "discards X cards at random": no choice, the engine's own dice.
		if bool(fx.params.get("random", false)):
			var pool: Array = hand.object_ids.duplicate() if hand != null else []
			engine.state.rng.shuffle(pool)
			plan[pid] = pool.slice(0, mini(n, pool.size()))
			if not (plan[pid] as Array).is_empty():
				RulesEngine.Events.did(engine, int(pid), "by_chance")
			continue
		for i in n:
			var left: Array = []
			if hand != null:
				for oid in hand.object_ids:
					if not chosen.has(int(oid)):
						left.append(int(oid))
			if left.is_empty():
				break
			var options: Array = []
			for oid in left:
				options.append(_card_option(engine, int(oid)))
			var ans := _ask(engine, entry, int(pid), "discard_%d_%d" % [pid, i], "Discard a card (%d of %d)." % [i + 1, n], options)
			if ans.s == "paused":
				return
			if ans.s == "picked":
				chosen.append(int(ans.value))
			else:
				chosen.append(_cheapest_in_hand(engine, int(pid), chosen))
		plan[pid] = chosen
	var kinds_seen := {}
	var binned: Array = []
	for pid in plan.keys():
		for oid in plan[pid]:
			if int(oid) >= 0 and engine.state.objects.has(int(oid)):
				var dobj: GameObject = engine.state.objects[int(oid)]
				if dobj.definition is CardDefinition:
					for tw in ["Artifact", "Battle", "Creature", "Enchantment", "Instant", "Kindred", "Land", "Planeswalker", "Sorcery"]:
						if (dobj.definition as CardDefinition).type_line.split("—")[0].contains(tw):
							kinds_seen[tw] = true
				var thrown: GameObject = engine.discard_card(int(pid), int(oid))
				if thrown != null and int(pid) == entry.controller_id:
					binned.append(thrown.object_id)
	entry.ctx["binned"] = binned  ## (PlayEffects: "you may cast the discarded card")
	entry.ctx["discarded_types"] = kinds_seen.size()  ## "for each card type among cards discarded this way"
	if plan.has(entry.controller_id):  ## "for each card discarded this way", "that many"
		entry.ctx["discarded"] = (plan[entry.controller_id] as Array).filter(func(id: Variant) -> bool: return int(id) >= 0).size()


func _cheapest_in_hand(engine: RulesEngine, pid: int, exclude: Array) -> int:
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	var lands := _controlled_of_type(engine, pid, "Land")
	var worst := -1
	var worst_score := 1000000
	if hand == null:
		return -1
	for oid in hand.object_ids:
		if exclude.has(int(oid)):
			continue
		var c: GameObject = engine.state.objects.get(oid)
		if c == null or not (c.definition is CardDefinition):
			continue
		var def := c.definition as CardDefinition
		var sc := def.cmc * 2 + (-3 if def.is_land() and lands >= 5 else (4 if def.is_land() else 0))
		if sc < worst_score:
			worst_score = sc
			worst = int(oid)
	return worst


## Surveil N (CR 701.46): for each of the top N cards the player chooses graveyard or stay on top.
## The rival puts spare lands (once it has six) into the graveyard.
## "You may look at an additional two cards each time you surveil." (looking at more is never worse: each of them may stay on top)
func _surveil_more(engine: RulesEngine, pid: int) -> int:
	var more := 0
	for pair in RulesEngine.RuleWords.standing(engine.state, "surveil_more"):
		if (pair[0] as GameObject).controller_id == pid:
			more += int((pair[1] as Dictionary)["surveil_more"])
	return more


func _surveil(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var n := int(fx.params.get("n", 1))
	_look_at_top(engine, entry, n + (_surveil_more(engine, entry.controller_id) if n > 0 else 0), true)


## Shared by surveil (to the graveyard) and scry (to the bottom).
func _look_at_top(engine: RulesEngine, entry: StackEntry, n: int, to_graveyard: bool) -> void:
	var pid := entry.controller_id
	if n > 0 and not entry.ctx.has("scry_noted_%d" % entry.cursor):
		entry.ctx["scry_noted_%d" % entry.cursor] = true
		engine.note_fact(pid, "scried")
		if to_graveyard:
			engine.note_fact(pid, "surveilled")
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	## (scry 0 or surveil 0 isn't scrying or surveilling: nothing triggers, CR 701.22c, 701.25c)
	if lib == null or n <= 0:
		return
	var lands := _controlled_of_type(engine, pid, "Land")
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	if hand != null:
		for oid in hand.object_ids:
			var h: GameObject = engine.state.objects.get(oid)
			if h != null and h.definition is CardDefinition and (h.definition as CardDefinition).is_land():
				lands += 1
	var top_ids: Array = []
	for i in mini(n, lib.object_ids.size()):
		top_ids.append(int(lib.object_ids[i]))
	var away: Array = []
	for i in top_ids.size():
		var oid := int(top_ids[i])
		var word := "graveyard" if to_graveyard else "bottom of your library"
		var ans := _ask_yes_no(engine, entry, pid, "look_%d" % i, "%s: put %s into the %s? (No keeps it on top.)" % ["Surveil" if to_graveyard else "Scry", _name_of(engine, oid), word], [oid])
		if ans.s == "paused":
			return
		if ans.s == "picked":
			if bool(ans.value):
				away.append(oid)
		else:
			var c: GameObject = engine.state.objects.get(oid)
			if c != null and c.definition is CardDefinition and (c.definition as CardDefinition).is_land() and lands >= 6:
				away.append(oid)
	## "... and the rest on top of your library in any order" (CR 701.22a, 701.25a): a person with two or more left says which comes first.
	var kept: Array = top_ids.filter(func(id: Variant) -> bool: return not away.has(id))
	var order: Array = []
	while kept.size() > 1:
		var pick := _ask(engine, entry, pid, "look_order_%d" % order.size(), "Which card goes %s? (Skip keeps the rest as they are.)" % ("on top" if order.is_empty() else "under that"),
			kept.map(func(id: Variant) -> Dictionary: return {"value": int(id), "label": _name_of(engine, int(id)), "detail": ""}), true)
		if pick.s == "paused":
			return
		if pick.s != "picked" or not kept.has(int(pick.value)):
			break
		order.append(int(pick.value))
		kept.erase(int(pick.value))
	order.append_array(kept)
	entry.ctx["binned"] = []
	entry.ctx["kept_on_top"] = top_ids.size() - away.size()
	for oid in away:
		if to_graveyard:
			var seen: GameObject = engine.state.zones.move(int(oid), EngineEnums.ZoneId.GRAVEYARD, pid)
			if seen != null:
				seen.marks["gy_surveilled"] = true
				(entry.ctx.get_or_add("binned", []) as Array).append(seen)
		else:
			engine.put_library_bottom(int(oid), pid)
	if order.size() > 1 and lib.object_ids.size() >= order.size() and lib.object_ids.slice(0, order.size()).all(func(id: int) -> bool: return order.has(id)):
		for i in order.size():
			lib.object_ids[i] = int(order[i])
	if not to_graveyard and not away.is_empty():
		Events.did(engine, pid, "scry_away", {"n": away.size(), "name": "scry_away"})
	## "Whenever you surveil" / "whenever you scry" (after every choice is made, so a paused question doesn't fire it twice).
	if engine.triggers != null:
		engine.triggers.fire_player_event(engine, "SURVEILED" if to_graveyard else "SCRIED", pid, {"amount": top_ids.size()})


func _return_from_graveyard(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var idx := int(fx.params.get("target", 0))
	if idx < 0 or idx >= entry.targets.size():
		return
	var card: GameObject = engine.state.objects.get(int(entry.targets[idx]))
	if card == null or not (card.zone == EngineEnums.ZoneId.GRAVEYARD or (bool(fx.params.get("or_exile", false)) and card.zone == EngineEnums.ZoneId.EXILE)):
		return
	var dest := EngineEnums.ZoneId.BATTLEFIELD if str(fx.params.get("to", "HAND")) == "BATTLEFIELD" else EngineEnums.ZoneId.HAND
	if card.definition is CardDefinition:
		entry.ctx["target_mv"] = (card.definition as CardDefinition).cmc
	## "Put target creature card from a graveyard onto the battlefield under your control" (Grave Upheaval): it enters under your
	## control, so its own abilities are yours too.
	var mine := bool(fx.params.get("under_my_control", false)) and dest == EngineEnums.ZoneId.BATTLEFIELD
	var under := entry.controller_id if mine else card.owner_id
	## ("... onto the battlefield under their control": the player that's a target too)
	if fx.params.has("under_of"):
		var theirs := _players_for(engine, entry, str(fx.params["under_of"]))
		if theirs.is_empty():
			return
		under = int(theirs[0])
	## "It's an Aura enchantment with enchant creature you control": it enters as one (CR 303.4g: not without something to be on)
	if fx.params.has("as_aura") and card.definition is CardDefinition:
		card.marks["enters_as"] = OracleIr.aura_def(card.definition, str(fx.params["as_aura"]))
	var back: GameObject = engine.state.zones.move(card.object_id, dest, under)
	card.marks.erase("enters_as")
	## Finality counter (CR 122.1g): if it would die, it is exiled instead (see ZoneManager).
	if back != null:
		entry.ctx["last_moved"] = back.object_id
		if bool(fx.params.get("tapped", false)) and dest == EngineEnums.ZoneId.BATTLEFIELD:
			engine.land_tapped(back)
		## "Create that many ...": how many came back
		if entry.kind != StackEntry.Kind.TRIGGERED or not entry.ctx.has("amount") or entry.ctx.has("moved_n"):
			entry.ctx["moved_n"] = int(entry.ctx.get("moved_n", 0)) + 1
			entry.ctx["amount"] = entry.ctx["moved_n"]
	if back != null and bool(fx.params.get("finality", false)) and dest == EngineEnums.ZoneId.BATTLEFIELD:
		back.counters["finality"] = 1


## CR 701.7: destroy all permanents matching the query (indestructible ones survive).
func _destroy_all(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var doomed: Array = []
	var spared: Array = entry.ctx.get("created_ids", []) if bool((fx.params.get("query", {}) as Dictionary).get("except_created", false)) else []
	for obj in _each(engine, entry, source, fx.params.get("query", {})):
		if spared.has((obj as GameObject).object_id):
			continue  ## the tokens this spell just made are not "other creatures"
		doomed.append((obj as GameObject).object_id)
		if bool(fx.params.get("no_regen", false)):
			(obj as GameObject).marks["no_regen_turn"] = engine.state.turn_number
		engine.destroy_permanent(obj)
	## "Draw a card for each creature destroyed this way": those that really left the battlefield (not indestructible ones).
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	var gone := 0
	for did in doomed:
		if bf == null or not bf.object_ids.has(did):
			gone += 1
	entry.ctx["destroyed"] = gone


func _count(engine: RulesEngine, source: GameObject, raw: Variant) -> int:
	if raw is Dictionary and (raw as Dictionary).has("query"):
		var q: Variant = (raw as Dictionary).get("query", {})
		if q is Dictionary:
			return Query.count_objects(engine.state, source, q)
	return int(raw)


## A message in the History panel (why something did nothing).
func _note(engine: RulesEngine, pid: int, text: String) -> void:
	engine.state.log.append(EngineEnums.EventType.NOTE, pid, {"text": text})


## The rules text of the ability on the stack ("Whenever ~ attacks, it deals 1 damage to any target."), with the card's name in
## place of the tilde, so a target prompt says what the pick is for.
func ability_text(source: GameObject, entry: StackEntry) -> String:
	if source == null or not (source.definition is CardDefinition):
		return ""
	var def := source.definition as CardDefinition
	var text := ""
	for a in def.abilities:
		var ab := a as Ability
		if ab != null and ab.ability_id == entry.ability_id and str(ab.text).strip_edges() != "":
			text = str(ab.text).strip_edges()
			break
	return text.replace("~", def.name)


## Asks the controller to choose each target a trigger left open. Returns false while the game waits for an answer.
## A "you may" slot can be skipped. The answers are added to entry.targets in slot order.
## "You may choose new targets for the copy." (CR 707.10c): keep what it's aimed at, or pick again target by target (the number of
## targets stays). False while a question is open.
func _pick_copy_targets(engine: RulesEngine, entry: StackEntry) -> bool:
	var old: Array = entry.ctx.get("copy_old_targets", entry.targets.duplicate())
	entry.ctx["copy_old_targets"] = old
	var names: Array = []
	for t in old:
		if int(t) != TargetingManager.NO_TARGET:
			names.append(str(_target_option(engine, int(t)).get("label", "?")))
	if names.is_empty():
		return true
	var spell_name := _name_of(engine, entry.source_id)
	var yn := _ask_yes_no(engine, entry, entry.controller_id, "copy_retarget", "Choose new targets for the copy of %s? It's aimed at %s." % [spell_name, ", ".join(PackedStringArray(names))])
	if yn.s == "paused":
		return false
	if yn.s != "picked" or not bool(yn.value):
		return true
	var sid := entry.source_id
	var real := _stand_in(engine, entry, sid)
	var picked: Array = entry.ctx.get("copy_new_targets", [])
	var open := false
	while picked.size() < old.size():
		var i := picked.size()
		if int(old[i]) == TargetingManager.NO_TARGET or not (entry.target_slots[i] is Dictionary):
			picked.append(int(old[i]))
			continue
		var options: Array = []
		for tid in engine.targeting.legal_ids(engine, entry.target_slots[i], sid):
			if not TargetingManager.taken(entry.target_slots[i], picked, int(tid)) and TargetingManager.fits_with(engine, entry.target_slots[i], picked, int(tid)):
				options.append(_target_option(engine, int(tid)))
		if options.is_empty():
			picked.append(int(old[i]))
			continue
		var ans := _ask(engine, entry, entry.controller_id, "copy_target_%d" % i, "Choose a target for the copy of %s." % spell_name, options)
		if ans.s == "paused":
			open = true
			break
		picked.append(int(ans.value) if ans.s == "picked" else int(old[i]))
	_stand_out(engine, sid, real)
	entry.ctx["copy_new_targets"] = picked
	if open:
		return false
	entry.targets = picked
	return true


func _pick_trigger_targets(engine: RulesEngine, entry: StackEntry, source: GameObject) -> bool:
	var slots: Array = entry.ctx.get("pick_slots", [])
	var pid := entry.controller_id
	var src_name := _name_of(engine, source.object_id) if source != null else "the ability"
	if source == null and engine.state.left_defs.get(entry.source_id) is CardDefinition:
		src_name = (engine.state.left_defs[entry.source_id] as CardDefinition).name
	var stopped: Variant = null
	var from_id := entry.object_id if entry.kind == StackEntry.Kind.SPELL and entry.object_id != 0 else entry.source_id
	## (asked again from the first question after every answer: what the last round put in the list is taken out first)
	if not entry.ctx.has("pick_base"):
		entry.ctx["pick_base"] = entry.targets.size()
	entry.targets.resize(int(entry.ctx["pick_base"]))
	entry.target_slots.resize(mini(entry.target_slots.size(), int(entry.ctx["pick_base"])))
	for open in slots:
		entry.targets[int((open as Dictionary)["at"])] = TargetingManager.NO_TARGET
	for i in slots.size():
		var slot: Dictionary = (slots[i] as Dictionary)["slot"]
		var at := int((slots[i] as Dictionary)["at"])
		var optional := bool(slot.get("optional", false))
		var foe: int = engine.picker_of(slot, entry.controller_id, entry.ctx)
		pid = entry.controller_id if foe < 0 else foe
		## (stopping at one of "up to three target ..." leaves the others of that group empty)
		if stopped is Dictionary and engine._same_slot_group(stopped, slot):
			continue
		## "any number of target ...": it asks again until the player stops
		var round := 0
		while round == 0 or bool(slot.get("any_number", false)):
			var options: Array = []
			engine.picks_for_trigger = entry.kind == StackEntry.Kind.TRIGGERED
			var open_to: Array = engine.targeting.legal_ids(engine, slot, from_id)
			engine.picks_for_trigger = false
			for tid in open_to:
				if not TargetingManager.taken(slot, entry.targets, int(tid)) and TargetingManager.fits_with(engine, slot, entry.targets, int(tid)):
					options.append(int(tid))
			## (a spell cast by an effect: its targets are chosen as part of casting it)
			if entry.kind == StackEntry.Kind.SPELL:
				options = engine.flag_first(pid, options, entry.targets, slots.slice(i + 1).map(func(s: Dictionary) -> Dictionary: return s["slot"]), from_id)
			options = options.map(func(tid: int) -> Dictionary: return _target_option(engine, tid))
			if options.is_empty():
				if not optional:
					entry.ctx["pick_failed"] = true
				break
			var prompt := "%s: choose a target%s." % [src_name, " (or stop here)" if optional and (i > 0 or round > 0) else (" (or skip it)" if optional else "")]
			var what := ability_text(source, entry)
			if what != "":
				prompt += "\n" + what
			var ans := _ask(engine, entry, pid, "trigger_target_%d_%d" % [i, round], prompt, options, optional)
			if ans.s == "paused":
				return false
			var pick := TargetingManager.NO_TARGET
			if ans.s == "picked":
				pick = int(ans.value)
			elif ans.s == "auto":
				pick = int((options[0] as Dictionary).value) if foe < 0 else engine.picked_by(slot, from_id, foe, entry.effects, entry.targets)
			if pick == TargetingManager.NO_TARGET:
				stopped = slot
				break
			if round == 0:
				entry.targets[at] = pick
			else:
				entry.targets.append(pick)
				entry.target_slots.append(slot)
			round += 1
	return true


## {value, label, detail} for choosing a target: a player, a card (with its rules text) or a spell on the stack.
func _target_option(engine: RulesEngine, tid: int) -> Dictionary:
	var player := TargetingManager.decode_player(tid)
	if player >= 0:
		return {"value": tid, "label": str(engine.state.players[player].name), "detail": "Player · %d life" % int(engine.state.players[player].life)}
	var obj: GameObject = engine.state.objects.get(tid)
	if obj != null and obj.definition is CardDefinition:
		var o := _card_option(engine, tid)
		var where := ""
		if obj.zone == EngineEnums.ZoneId.GRAVEYARD:
			where = "  (in %s's graveyard)" % str(engine.state.players[obj.owner_id].name)
		elif obj.zone == EngineEnums.ZoneId.EXILE:
			where = "  (in exile)"
		o["detail"] = str(o.get("detail", "")) + where
		return o
	var on_stack := StackEffects.on_stack(engine, tid if tid < TargetingManager.STACK_ID_BASE else tid - TargetingManager.STACK_ID_BASE)
	if on_stack != null:
		var made := StackEffects.object_of(engine, on_stack)
		var what := str((made.definition as CardDefinition).name) if made != null and made.definition is CardDefinition else "Spell"
		return {"value": tid, "label": what if on_stack.kind == StackEntry.Kind.SPELL else "%s's ability" % what,
			"detail": "On the stack · %s's" % str(engine.state.players[on_stack.controller_id].name)}
	return {"value": tid, "label": "Spell on the stack", "detail": ""}


## "Look at the top N cards of your library. You may put a X card from among them into your hand / onto the battlefield.
## Put the rest on the bottom (in a random order) / into your graveyard." The pick is asked of a person; the rival takes
## the best card. Nothing moves until every question is answered, so the effect can pause and run again.
func _look_top(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	if lib == null:
		return
	var n := _value(engine, entry, source, fx.params.get("n", 1))
	var top: Array = []
	for k in mini(n, lib.object_ids.size()):
		top.append(int(lib.object_ids[k]))
	var taken: Array = []
	var take: Dictionary = fx.params.get("take", {})
	## "Put all Merfolk cards revealed this way into your hand": every match, no choice.
	if bool(take.get("all", false)):
		for oid in top:
			var ac: GameObject = engine.state.objects.get(oid)
			if ac != null and Query._matches(ac, _ref(entry, source), take.get("filter", {})):
				taken.append(int(oid))
	elif not take.is_empty():
		var ref := _ref(entry, source)
		var flt: Dictionary = take.get("filter", {})
		for i in _value(engine, entry, source, take.get("count", 1)):
			var options: Array = []
			for oid in top:
				var c: GameObject = engine.state.objects.get(oid)
				if c != null and not taken.has(oid) and Query._matches(c, ref, flt):
					options.append(_card_option(engine, oid))
			if options.is_empty():
				break
			var ans := _ask(engine, entry, pid, "look_%d_%d" % [entry.cursor, i], "Choose a card from the top %d of your library." % n, options, bool(take.get("optional", true)))
			if ans.s == "paused":
				return
			if ans.s == "picked":
				taken.append(int(ans.value))
			elif ans.s == "auto":
				var best := -1
				var best_score := -1000000
				for o in options:
					var sc := _search_score(engine, pid, engine.state.objects[int(o.value)])
					if sc > best_score:
						best_score = sc
						best = int(o.value)
				if best >= 0:
					taken.append(best)
			else:
				break
	var to_name := str(take.get("to", "HAND"))
	var to := EngineEnums.ZoneId.HAND
	match to_name:
		"BATTLEFIELD":
			to = EngineEnums.ZoneId.BATTLEFIELD
		"GRAVEYARD":
			to = EngineEnums.ZoneId.GRAVEYARD
	entry.ctx["look_taken"] = taken.size()
	## "You lose life equal to its mana value." (Dark Tutelage): the mana value of what was taken, read by LOOK_TAKEN_MV.
	var taken_mv := 0
	for tid in taken:
		var tc: GameObject = engine.state.objects.get(int(tid))
		if tc != null and tc.definition is CardDefinition:
			taken_mv += int((tc.definition as CardDefinition).cmc)
	entry.ctx["look_taken_mv"] = taken_mv
	## "You may put one of those cards back on top of your library" (Sage of Days): the chosen cards stay where they are, on
	## top; only the rest move.
	if to_name != "TOP":
		for oid in taken:
			var moved: GameObject = engine.state.zones.move(int(oid), to, pid)
			if moved != null and to == EngineEnums.ZoneId.BATTLEFIELD and bool(take.get("tapped", false)):
				engine.land_tapped(moved)
	var rest: Array = []
	for oid in top:
		if not taken.has(oid):
			rest.append(oid)
	match str(fx.params.get("rest", "")):
		"GRAVEYARD":
			for oid in rest:
				engine.state.zones.move(int(oid), EngineEnums.ZoneId.GRAVEYARD, pid)
		## "If it's a creature card, put it onto the battlefield. Otherwise, put it into your hand."
		"HAND":
			for oid in rest:
				engine.state.zones.move(int(oid), EngineEnums.ZoneId.HAND, pid)
		"BOTTOM", "BOTTOM_RANDOM":
			if str(fx.params.get("rest", "")) == "BOTTOM_RANDOM":
				engine.state.rng.shuffle(rest)
			for oid in rest:
				lib.object_ids.erase(oid)
				lib.object_ids.append(oid)


## "At the beginning of the next end step, sacrifice it": remember what "it" is now (the source, a chosen target or the
## token just made) and let TriggerManager._fire_delayed ask for the action when the step comes.
func _delay(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var ref := str(fx.params.get("ref", "SELF"))
	var oid := 0
	## "Exile them at the beginning of the next end step." (Chandra, Flamecaller's Elementals): every token just made.
	if ref == "ALL_CREATED":
		for cid in entry.ctx.get("created_ids", []):
			engine.state.delayed.append({
				"step": str(fx.params.get("step", "END")), "whose": str(fx.params.get("whose", "ANY")),
				"turn": engine.state.turn_number, "step_index": int(engine.state.step), "later_turn": bool(fx.params.get("later_turn", false)),
				"controller": entry.controller_id, "object_id": int(cid), "action": str(fx.params.get("action", "SACRIFICE")),
			})
		return
	## "Attacking creatures you control get +X/+0 ... Sacrifice those creatures at the beginning of the next end step.": the ones it's about now
	if fx.params.get("each") is Dictionary:
		for one in _each(engine, entry, source, fx.params["each"]):
			engine.state.delayed.append({
				"step": str(fx.params.get("step", "END")), "whose": str(fx.params.get("whose", "ANY")),
				"turn": engine.state.turn_number, "step_index": int(engine.state.step),
				"controller": entry.controller_id, "object_id": (one as GameObject).object_id, "action": str(fx.params.get("action", "SACRIFICE")),
			})
		return
	if ref == "SELF":
		oid = entry.source_id
	elif ref == "HOST":
		oid = AttachEffects.host_of(entry, source)
	elif ref == "TRIGGER_OBJECT":
		oid = int(entry.ctx.get("object_id", 0))
	elif ref == "LAST_CREATED":
		oid = int(entry.ctx.get("last_created", 0))
	## (the card of the permanent sacrificed to pay for this)
	elif ref == "PAID":
		for was in (entry.ctx.get("tally_cost", []) as Array):
			for o in engine.state.objects.values():
				if was is GameObject and o is GameObject and (o as GameObject).linked_from == (was as GameObject).object_id:
					oid = (o as GameObject).object_id
	elif ref == "LAST_MOVED":
		oid = int(entry.ctx.get("last_moved", 0))
	elif ref == "DIED_CARD":
		## "Whenever another creature dies, return it to its owner's hand at the beginning of the next end step." (the card)
		oid = int(entry.ctx.get("new_id", 0))
	elif ref.begins_with("TARGET_"):
		var slot := int(ref.substr(7))
		if slot >= 0 and slot < entry.targets.size():
			oid = int(entry.targets[slot])
	if oid == 0:
		return
	engine.state.delayed.append({
		"step": str(fx.params.get("step", "END")), "whose": str(fx.params.get("whose", "ANY")),
		"turn": engine.state.turn_number, "step_index": int(engine.state.step), "later_turn": bool(fx.params.get("later_turn", false)),
		"controller": entry.controller_id, "object_id": oid, "action": str(fx.params.get("action", "SACRIFICE")),
	})


## "Look at the top N cards of your library, then put them back in any order" (Sensei's Divining Top, Soothsaying): the
## player picks the new top card, then the next one, and so on (the last card is forced). A bot keeps the order.
func _reorder_top(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	if lib == null:
		return
	var total := mini(_value(engine, entry, source, fx.params.get("n", 1)), lib.object_ids.size())
	if total <= 1:
		return
	var remaining: Array = []
	for i in total:
		remaining.append(int(lib.object_ids[i]))
	var order: Array = []
	while remaining.size() > 1:
		var options: Array = []
		for oid in remaining:
			options.append(_card_option(engine, int(oid)))
		var ans := _ask(engine, entry, pid, "reorder_%d" % order.size(), "Put back on top, card %d of %d (first pick is the new top card)." % [order.size() + 1, total], options)
		if ans.s == "paused":
			return
		var pick := int(ans.value) if ans.s == "picked" else int(remaining[0])
		order.append(pick)
		remaining.erase(pick)
	order.append_array(remaining)
	for i in total:
		lib.object_ids[i] = order[i]


## Chaos Warp: the owner shuffles the permanent into their library, then reveals the top card; a permanent card enters.
func _chaos_warp(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var idx := int(fx.params.get("target", 0))
	if idx < 0 or idx >= entry.targets.size():
		return
	var obj: GameObject = engine.state.objects.get(int(entry.targets[idx]))
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var owner := obj.owner_id
	engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.LIBRARY, owner)
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, owner)
	if lib == null or lib.object_ids.is_empty():
		return
	lib.object_ids.shuffle()
	var top: GameObject = engine.state.objects.get(int(lib.object_ids[0]))
	if top != null and top.definition is CardDefinition:
		var d := top.definition as CardDefinition
		if not (d.is_instant() or d.is_sorcery()):
			engine.state.zones.move(top.object_id, EngineEnums.ZoneId.BATTLEFIELD, owner)


## "You may choose not to untap ~ during your untap step": ask once; a bot (or an unanswered question) untaps it.
func _untap_choice(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var obj: GameObject = engine.state.objects.get(int(fx.params.get("object_id", 0)))
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD or not obj.tapped:
		return
	var ans := _ask_yes_no(engine, entry, entry.controller_id, "untap_%d" % obj.object_id,
		"Untap %s? (Say no to keep it tapped.)" % _name_of(engine, obj.object_id), [obj.object_id])
	if ans.s == "paused":
		return
	if ans.s != "picked" or bool(ans.value):
		engine.untap(obj)


func _delayed_act(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	## "Draw a card at the beginning of the next turn's upkeep": the player draws, whatever became of the source.
	if str(fx.params.get("action", "")) == "DRAW":
		engine.draw_card(entry.controller_id)
		return
	var obj: GameObject = engine.state.objects.get(int(fx.params.get("object_id", 0)))
	## "Return that card to the battlefield under its owner's control at the beginning of the next end step." (flicker): from exile.
	if str(fx.params.get("action", "")) == "RETURN_BATTLEFIELD":
		if obj != null and obj.zone == EngineEnums.ZoneId.EXILE:
			engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.BATTLEFIELD, obj.owner_id)
		return
	if str(fx.params.get("action", "")) == "RETURN_SACRIFICED":
		if obj != null and obj.zone == EngineEnums.ZoneId.GRAVEYARD:
			engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.BATTLEFIELD, obj.owner_id)
		return
	## "When that token leaves the battlefield, put the exiled card into your hand."
	if str(fx.params.get("action", "")) == "RETURN_HAND_FROM_EXILE":
		if obj != null and obj.zone == EngineEnums.ZoneId.EXILE:
			engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.HAND, obj.owner_id)
		return
	## "... return it to its owner's hand at the beginning of the next end step" for a card that died (still in the graveyard).
	if str(fx.params.get("action", "")) == "RETURN_HAND_FROM_GRAVEYARD":
		if obj != null and obj.zone == EngineEnums.ZoneId.GRAVEYARD:
			engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.HAND, obj.owner_id)
		return
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	match str(fx.params.get("action", "")):
		"EXILE":
			engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.EXILE, obj.owner_id)
		"RETURN_HAND":
			engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.HAND, obj.owner_id)
		## ("Return it to the command zone at the beginning of the next end step.")
		"COMMAND":
			engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.COMMAND, obj.owner_id)
		"TAP":
			obj.tapped = true
		"UNATTACH":
			obj.attached_to = 0
		## ("When you lose control of that Equipment this turn, if it's attached to a creature you control, unattach it.")
		"UNATTACH_YOURS":
			var wears: GameObject = engine.state.objects.get(obj.attached_to)
			if wears != null and wears.controller_id == entry.controller_id and engine.is_creature_now(wears):
				obj.attached_to = 0
		## ("At the beginning of the next end step, put it on the bottom of your library. When you do, draw a card.")
		"BOTTOM_DRAW":
			engine.put_library_bottom(obj.object_id, obj.owner_id)
			engine.draw_card(entry.controller_id)
		"DESTROY":
			var doomed := obj.object_id
			if engine.destroy_permanent(obj):
				engine.state.felled.append([doomed, engine.state.turn_number])
		## ("Destroy that creature. It can't be regenerated.")
		"DESTROY_FOR_GOOD":
			engine.no_regeneration = true
			engine.destroy_permanent(obj)
			engine.no_regeneration = false
		## ("Its controller sacrifices it at the beginning of the next end step.")
		"SACRIFICED_BY_CONTROLLER":
			if engine.can_be_sacrificed(obj):
				engine.state.zones.sacrifice(obj.object_id)
		_:
			## (nobody sacrifices what they don't control, CR 701.21a)
			if obj.controller_id == entry.controller_id and engine.can_be_sacrificed(obj):
				engine.state.zones.sacrifice(obj.object_id)
	if engine.sba != null:
		engine.sba.check(engine)


## Effects that change how permanents are, not where they are: "if you do" compares the battlefield before and after.
const LOOKS_CHANGE := ["TAP", "TRANSFORM", "PUT_COUNTER"]


## A number for how the permanents are right now: tapped, which face is up, their counters.
func _look_of(engine: RulesEngine) -> int:
	var said: Array = []
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects.get(int(oid))
		if o != null:
			said.append([o.object_id, o.tapped, o.face_id, (o.definition as CardDefinition).name if o.definition is CardDefinition else "", str(o.counters)])
	return hash(said)


## Gain control of target permanent (CR 108.4 / 613.1b), for good or for a while (engine/layers/holding.gd). `who`: "target opponent
## gains control of target permanent you control"; OWNER: each of them to its owner.
func _gain_control(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var who := str(fx.params.get("who", "CONTROLLER"))
	var to: Array = [entry.controller_id] if who in ["CONTROLLER", "OWNER"] else _players_for(engine, entry, who)
	if to.is_empty():
		return
	var did := false
	var ids: Array = []
	for obj in _affected(engine, entry, source, fx):
		var o := obj as GameObject
		ids.append(o.object_id)
		var pid := o.owner_id if who == "OWNER" else int(to[0])
		if who == "OWNER" and o.controller_id == pid:
			continue
		if Holding.give(engine, entry, o, pid, fx.params.get("duration", "")):
			did = true
	entry.ctx["gained_control"] = did
	entry.ctx["gained_ids"] = ids


## "When you lose control of the creature, tap it." / "Sacrifice it when you lose control of ~.": what happens to each of the affected
## permanents once `lasts` is over.
func _when_over(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	for obj in _affected(engine, entry, source, fx):
		engine.state.when_over.append({"lasts": Lasting.start(engine, entry, fx.params["lasts"]), "oid": (obj as GameObject).object_id,
			"act": str(fx.params.get("act", "SACRIFICE")), "pid": entry.controller_id, "src": entry.source_id})


## "Counter target spell unless its controller pays {1}": the spell's controller is asked (the rival pays when it can).
func _counter_unless_pay(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var idx := int(fx.params.get("target", 0))
	var what := int(entry.ctx.get("spell_stack_id", 0))
	if not bool(fx.params.get("trigger_spell", false)):
		if idx < 0 or idx >= entry.targets.size():
			return
		what = int(entry.targets[idx])
	var w := AbilityEffect.new()
	w.kind = &"WARD"
	var ucost := str(fx.params.get("cost", ""))
	if ucost.contains("{X}"):
		var ux := int(entry.ctx.get("unless_x", -1))
		if ux < 0:
			ux = maxi(0, _value(engine, entry, _own(engine, entry), fx.params.get("x", {"expr": "X"})))
			entry.ctx["unless_x"] = ux
		ucost = ucost.replace("{X}", "{%d}" % ux)
	w.params = {"cost": ucost, "life": int(fx.params.get("life", 0)), "target_stack_id": what, "by": _name_of(engine, entry.source_id)}
	if fx.params.has("to"):
		w.params["to"] = str(fx.params["to"])
	KeywordEffects._ward(self, engine, entry, w)


## "Target opponent reveals their hand" (shown in History).
func _reveal_hand(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	for pid in _players_for(engine, entry, "TARGET_%d" % int(fx.params.get("target", 0))):
		var names: Array = []
		var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, int(pid))
		if hand != null:
			for oid in hand.object_ids:
				names.append(_name_of(engine, int(oid)))
		_note(engine, entry.controller_id, "%s reveals their hand: %s." % [engine.state.players[int(pid)].name, ", ".join(PackedStringArray(names)) if not names.is_empty() else "(empty)"])


## "Target opponent reveals their hand. You choose a nonland card from it. That player discards that card." (Duress,
## Thoughtseize ...). You choose; the rival chooses its most expensive match.
func _discard_chosen(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var source := engine.state.objects.get(entry.source_id) as GameObject
	var flt: Dictionary = fx.params.get("filter", {})
	for pid in _players_for(engine, entry, "TARGET_%d" % int(fx.params.get("target", 0))):
		var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, int(pid))
		if hand == null:
			continue
		var options: Array = []
		for oid in hand.object_ids:
			var c: GameObject = engine.state.objects.get(oid)
			if c != null and Query._matches(c, _ref(entry, source), flt):
				options.append(_card_option(engine, int(oid)))
		if options.is_empty():
			continue
		var exiling := bool(fx.params.get("exile", false))
		var ans := _ask(engine, entry, entry.controller_id, "discard_chosen_%d" % int(pid), "Choose a card to exile from their hand." if exiling else "Choose a card to make them discard.", options)
		if ans.s == "paused":
			return
		var pick := -1
		if ans.s == "picked":
			pick = int(ans.value)
		else:
			var best := -1
			for o in options:
				var cd: GameObject = engine.state.objects[int(o.value)]
				var mv := (cd.definition as CardDefinition).cmc if cd.definition is CardDefinition else 0
				if mv > best:
					best = mv
					pick = int(o.value)
		if pick >= 0:
			## ("You choose a nonland card from it. Exile that card." (Castigate): exiled, not discarded - no discard triggers)
			## "... until ~ leaves the battlefield" (CR 610.3): nothing happens if ~ already left (610.3b); the card goes back to the hand.
			if exiling and bool(fx.params.get("until_leaves", false)):
				var holder: GameObject = engine.state.objects.get(entry.source_id)
				if holder != null and holder.zone == EngineEnums.ZoneId.BATTLEFIELD:
					var held: GameObject = engine.state.zones.move(pick, EngineEnums.ZoneId.EXILE, int(pid))
					if held != null:
						held.marks["return_zone"] = EngineEnums.ZoneId.HAND
						var links: Array = engine.state.exile_links.get(holder.object_id, [])
						links.append(held.object_id)
						engine.state.exile_links[holder.object_id] = links
			elif exiling:
				_remember_exiled(engine, entry, engine.state.zones.move(pick, EngineEnums.ZoneId.EXILE, int(pid)))
			else:
				engine.discard_card(int(pid), pick)


## "Prevent the next 3 damage that would be dealt to any target this turn" / "Prevent all combat damage that would be dealt
## this turn": adds a shield (see RulesEngine.apply_prevention).
func _prevent(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var to := str(fx.params.get("to", "ANY"))
	var shield := {"to": "ANY", "combat_only": bool(fx.params.get("combat_only", false)), "n": int(_value(engine, entry, source, fx.params.get("n", -1)))}
	if to == "YOU":
		shield["to"] = "PLAYER"
		shield["player_id"] = entry.controller_id
	elif to == "YOUR_STUFF":
		shield["to"] = "YOUR_STUFF"
		shield["player_id"] = entry.controller_id
	elif to == "SELF":
		shield["to"] = "OBJECT"
		shield["object_id"] = entry.source_id
	elif to.begins_with("TARGET_"):
		var slot := int(to.substr(7))
		if slot < 0 or slot >= entry.targets.size():
			return
		var tp := TargetingManager.decode_player(int(entry.targets[slot]))
		if tp >= 0:
			shield["to"] = "PLAYER"
			shield["player_id"] = tp
		else:
			shield["to"] = "OBJECT"
			shield["object_id"] = int(entry.targets[slot])
	elif to.begins_with("FROM_TARGET_"):
		## "Prevent all combat damage that would be dealt by that creature this turn." (Maze of Ith): damage from that source.
		var fslot := int(to.substr(12))
		if fslot < 0 or fslot >= entry.targets.size():
			return
		shield["to"] = "FROM_OBJECT"
		shield["object_id"] = int(entry.targets[fslot])
	elif to == "PLAYERS":
		shield["to"] = "PLAYERS"
	elif to == "YOU_AND_CREATURES":
		shield["to"] = "YOU_AND_CREATURES"
		shield["player_id"] = entry.controller_id
	elif to == "FROM_QUERY":
		var pq := _shield_query(entry, fx.params.get("query", {}) as Dictionary)
		if pq.is_empty() and not (fx.params.get("query", {}) as Dictionary).is_empty():
			return
		shield["to"] = "FROM_QUERY"
		shield["query"] = pq
	elif to == "TO_QUERY":
		## "Prevent all damage that would be dealt to creatures you control this turn."
		var tq := _shield_query(entry, fx.params.get("to_query", {}) as Dictionary)
		if tq.is_empty():
			return
		shield["to"] = "TO_QUERY"
		shield["to_q"] = tq
	## "... to you this turn by attacking creatures": the sources it covers, on top of what it protects.
	if to != "FROM_QUERY" and (fx.params.get("query", {}) as Dictionary).size() > 0:
		var fq := _shield_query(entry, fx.params["query"] as Dictionary)
		if fq.is_empty():
			return
		shield["from_q"] = fq
	engine.state.prevention.append(shield)


## A prevention shield's group with its controller fixed as the spell resolves: "creatures target opponent controls" -> that player
## (controller_id), "you control" -> you, "your opponents control" -> anyone but you (not_controller_id). {} when the target is gone.
func _shield_query(entry: StackEntry, q_in: Dictionary) -> Dictionary:
	var pq: Dictionary = q_in.duplicate(true)
	var pc := str(pq.get("controller", ""))
	pq.erase("controller")
	if pc.begins_with("TARGET_"):
		var ps := int(pc.substr(7))
		var pp := TargetingManager.decode_player(int(entry.targets[ps])) if ps >= 0 and ps < entry.targets.size() else -1
		if pp < 0:
			return {}
		pq["controller_id"] = pp
	elif pc == "SOURCE_CONTROLLER":
		pq["controller_id"] = entry.controller_id
	elif pc == "OPPONENT":
		pq["not_controller_id"] = entry.controller_id
	if pq.is_empty():
		pq["any"] = [{}]
	return pq


## "Put two cards from your hand on top of your library in any order" (Brainstorm, Ponder): you pick them; the rival puts
## back what it wants least. The last card picked ends up on top.
func _put_back(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	if hand == null:
		return
	var chosen: Array = []
	for i in int(fx.params.get("n", 1)):
		var options: Array = []
		for oid in hand.object_ids:
			if not chosen.has(int(oid)):
				options.append(_card_option(engine, int(oid)))
		if options.is_empty():
			break
		var ans := _ask(engine, entry, pid, "putback_%d_%d" % [entry.cursor, i], "Put a card from your hand on top of your library (%d of %d)." % [i + 1, int(fx.params.get("n", 1))], options)
		if ans.s == "paused":
			return
		if ans.s == "picked":
			chosen.append(int(ans.value))
		else:
			var worst := -1
			var worst_score := 1000000
			for o in options:
				var cd := (engine.state.objects[int(o.value)] as GameObject).definition as CardDefinition
				var sc := cd.cmc * 2 + (-3 if cd.is_land() else 0)
				if sc < worst_score:
					worst_score = sc
					worst = int(o.value)
			chosen.append(worst)
	for oid2 in chosen:
		engine.state.zones.move(int(oid2), EngineEnums.ZoneId.LIBRARY, pid)


## "~ deals 2 damage to that player unless they sacrifice a creature of their choice" (Mogis), "Its controller may sacrifice it.
## If they don't, ~ deals 5 damage to that player" (Star Athlete), "target enchantment deals damage equal to its mana value to
## its controller unless that player sacrifices it" (Enchanter's Bane). The player is asked; a rival pays with a token or a cheap
## permanent when the damage would hurt, otherwise takes it.
func _unless_sacrifice(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var ref := _ref(entry, source)
	for pid in _players_for(engine, entry, str(fx.params.get("who", "TRIGGER_PLAYER"))):
		var cands: Array = []
		if fx.params.has("sac_target"):
			var slot := int(fx.params["sac_target"])
			if slot >= 0 and slot < entry.targets.size():
				var tobj: GameObject = engine.state.objects.get(int(entry.targets[slot]))
				if tobj != null and tobj.zone == EngineEnums.ZoneId.BATTLEFIELD and tobj.controller_id == int(pid):
					cands.append(tobj)
		else:
			var q: Dictionary = fx.params.get("query", {})
			for o in _permanents_of(engine, int(pid)):
				if q.is_empty() or Query._matches(o, ref, q):
					cands.append(o)
		var dmg := _value(engine, entry, source, fx.params.get("n", 0))
		var gave := false
		if not cands.is_empty():
			var prompt := "Sacrifice %s to avoid %d damage?" % [_name_of(engine, (cands[0] as GameObject).object_id) if cands.size() == 1 else "a permanent", dmg]
			var ans := _ask_yes_no(engine, entry, int(pid), "unless_sac_%d" % int(pid), prompt)
			if ans.s == "paused":
				return
			var yes := false
			if ans.s == "picked":
				yes = bool(ans.value)
			else:
				## The rival gives up a token or a one-mana permanent when the damage is real.
				var cheap := false
				for c in cands:
					var cd := (c as GameObject).definition as CardDefinition
					if (c as GameObject).is_token or (cd != null and cd.cmc <= 1):
						cheap = true
				yes = cheap and dmg >= 2
			if yes:
				var victim: GameObject = cands[0]
				if cands.size() > 1:
					var options: Array = []
					for c2 in cands:
						options.append(_card_option(engine, (c2 as GameObject).object_id))
					var pick := _ask(engine, entry, int(pid), "unless_sac_pick_%d" % int(pid), "Choose what to sacrifice.", options)
					if pick.s == "paused":
						return
					if pick.s == "picked":
						victim = engine.state.objects.get(int(pick.value))
					else:
						var best_score := 1000000
						for c3 in cands:
							var cd3 := (c3 as GameObject).definition as CardDefinition
							var sc := -1 if (c3 as GameObject).is_token else (cd3.cmc if cd3 != null else 0)
							if sc < best_score:
								best_score = sc
								victim = c3
				if victim != null:
					engine.state.zones.sacrifice(victim.object_id)
					gave = true
					if engine.sba != null:
						engine.sba.check(engine)
		if not gave and dmg > 0:
			_damage_player(engine, entry, int(pid), dmg)


## "Discard two cards unless you discard an artifact card" (Thirst for Knowledge): you may give up one card of the type instead.
func _discard_alt(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	if hand == null:
		return
	var utype := str(fx.params.get("unless_type", "")).to_lower()
	var n := int(fx.params.get("n", 1))
	var matching: Array = []
	for oid in hand.object_ids:
		var c: GameObject = engine.state.objects.get(oid)
		## ("a nonland card")
		if c != null and c.definition is CardDefinition and (c.definition as CardDefinition).type_line.to_lower().contains(utype.trim_prefix("non")) != utype.begins_with("non"):
			matching.append(int(oid))
	var use_alt := false
	if not matching.is_empty():
		var ans := _ask_yes_no(engine, entry, pid, "discard_alt", "Discard one %s card instead of %d cards?" % [utype, n])
		if ans.s == "paused":
			return
		use_alt = true if ans.s == "auto" else bool(ans.value)
	if use_alt:
		var pick: int = int(matching[0])
		if matching.size() > 1:
			var options: Array = []
			for mid in matching:
				options.append(_card_option(engine, int(mid)))
			var pa := _ask(engine, entry, pid, "discard_alt_pick", "Choose the %s card to discard." % utype, options)
			if pa.s == "paused":
				return
			if pa.s == "picked":
				pick = int(pa.value)
			else:
				var cheapest := 1000000
				for mid2 in matching:
					var cd := (engine.state.objects[int(mid2)] as GameObject).definition as CardDefinition
					if cd.cmc < cheapest:
						cheapest = cd.cmc
						pick = int(mid2)
		engine.discard_card(pid, int(pick))
		return
	var plain := AbilityEffect.new()
	plain.kind = &"DISCARD"
	plain.params = {"n": n, "who": "CONTROLLER"}
	_discard(engine, entry, plain)


## "Sacrifice ~ unless you discard a card." / "... unless you discard a land card." (Molten-Tail Masticore, Cursed Monstrosity): the
## controller chooses; with no such card in hand it's sacrificed. The bot keeps the permanent, discarding its cheapest such card.
## "As ~ enters, exile X creature cards from your graveyard. ... For each creature card exiled this way, ~ enters with a +2/+0, +1/+1, or +0/+2
## counter on it." (Frankenstein's Monster): which cards, and a counter for each. False while a question is open.
func _ask_yard_toll(engine: RulesEngine, entry: StackEntry, spell: GameObject, toll: Dictionary) -> bool:
	var pool: Array = engine.state.zones.toll_pool(spell, toll, entry.controller_id)
	var n := spell.x_paid if str(toll["n"]) == "X" else int(toll["n"])
	if pool.size() < n:
		return true
	var picks: Array = []
	for i in n:
		var open := pool.filter(func(o: GameObject) -> bool: return not picks.has(o.object_id))
		var ans := _ask(engine, entry, entry.controller_id, "yard_toll_%d" % i, "Exile which card from your graveyard? (%d of %d)" % [i + 1, n], open.map(func(o: GameObject) -> Dictionary:
			return _card_option(engine, o.object_id)), false)
		if ans.s == "paused":
			return false
		picks.append(int(ans.value) if ans.s == "picked" else int((open[0] as GameObject).object_id))
	var kinds: Array = toll.get("each_with", [])
	var with: Array = []
	for i in (n if not kinds.is_empty() else 0):
		var way := _ask(engine, entry, entry.controller_id, "yard_toll_with_%d" % i, "Which counter for this card? (%d of %d)" % [i + 1, n], range(kinds.size()).map(func(k: int) -> Dictionary:
			return {"value": k, "label": str(kinds[k]), "detail": ""}), false)
		if way.s == "paused":
			return false
		with.append(str(kinds[int(way.value)]) if way.s == "picked" else str(kinds[1 % kinds.size()]))
	spell.marks["toll_picks"] = picks
	spell.marks["toll_with"] = with
	return true


func _sac_unless_discard(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var pid := entry.controller_id
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	var utype := str(fx.params.get("type", "")).to_lower()
	var matching: Array = []
	if hand != null:
		for oid in hand.object_ids:
			var c: GameObject = engine.state.objects.get(oid)
			if c != null and c.definition is CardDefinition and (utype == "" or (c.definition as CardDefinition).type_line.to_lower().contains(utype)):
				matching.append(int(oid))
	var keep := false
	if not matching.is_empty():
		var what := "a card" if utype == "" else "a %s card" % utype
		var ans := _ask_yes_no(engine, entry, pid, "sac_unless_discard", "Discard %s to keep %s?" % [what, _name_of(engine, source.object_id)], [source.object_id])
		if ans.s == "paused":
			return
		keep = true if ans.s == "auto" else bool(ans.value)
	if keep:
		var pick: int = int(matching[0])
		if matching.size() > 1:
			var options: Array = []
			for mid in matching:
				options.append(_card_option(engine, int(mid)))
			var pa := _ask(engine, entry, pid, "sac_unless_discard_pick", "Choose the card to discard.", options)
			if pa.s == "paused":
				return
			if pa.s == "picked":
				pick = int(pa.value)
			else:
				var cheapest := 1000000
				for mid2 in matching:
					var cd := (engine.state.objects[int(mid2)] as GameObject).definition as CardDefinition
					if cd.cmc < cheapest:
						cheapest = cd.cmc
						pick = int(mid2)
		var thrown := engine.discard_card(pid, pick)
		## ("When you discard a card this way, ... that card's mana value")
		if fx.params.has("link"):
			entry.choices[str(fx.params["link"])] = thrown != null
			entry.ctx["paid_discards"] = [thrown] if thrown != null else []
		return
	source.marks["sacrificed"] = true
	engine.state.zones.move(source.object_id, EngineEnums.ZoneId.GRAVEYARD, source.owner_id)


## "Sacrifice ~ unless you sacrifice a creature." (Contamination, Lord of the Pit-style upkeeps): the controller chooses; with no
## other such permanent it's sacrificed. The bot keeps it, giving up its cheapest such permanent.
func _sac_unless_sac(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var pid := entry.controller_id
	var q: Dictionary = (fx.params.get("query", {}) as Dictionary).duplicate()
	q["controller"] = "SOURCE_CONTROLLER"
	var matching: Array = []
	for o in _each(engine, entry, source, q):
		if (o as GameObject).object_id != source.object_id:
			matching.append((o as GameObject).object_id)
	var keep := false
	if not matching.is_empty():
		## ("Sacrifice ~ unless you return a land you control to its owner's hand": `return_it`, Vapor Snare)
		var verb := "Return" if bool(fx.params.get("return_it", false)) else "Sacrifice"
		var ans := _ask_yes_no(engine, entry, pid, "sac_unless_sac", "%s a %s to keep %s?" % [verb, str(fx.params.get("what", "permanent")), _name_of(engine, source.object_id)], [source.object_id])
		if ans.s == "paused":
			return
		keep = true if ans.s == "auto" else bool(ans.value)
	if keep:
		var pick: int = int(matching[0])
		if matching.size() > 1:
			var options: Array = []
			for mid in matching:
				options.append(_card_option(engine, int(mid)))
			var pa := _ask(engine, entry, pid, "sac_unless_sac_pick", "Choose what to sacrifice.", options)
			if pa.s == "paused":
				return
			if pa.s == "picked":
				pick = int(pa.value)
			else:
				var cheapest := 1000000
				for mid2 in matching:
					var cd := (engine.state.objects[int(mid2)] as GameObject).definition as CardDefinition
					if cd != null and cd.cmc < cheapest:
						cheapest = cd.cmc
						pick = int(mid2)
		var victim: GameObject = engine.state.objects.get(pick)
		if victim != null:
			if bool(fx.params.get("return_it", false)):
				engine.state.zones.move(pick, EngineEnums.ZoneId.HAND, victim.owner_id)
			else:
				victim.marks["sacrificed"] = true
				engine.state.zones.move(pick, EngineEnums.ZoneId.GRAVEYARD, victim.owner_id)
		return
	source.marks["sacrificed"] = true
	engine.state.zones.move(source.object_id, EngineEnums.ZoneId.GRAVEYARD, source.owner_id)


## "You may put an artifact card from your hand onto the battlefield" (Master Transmuter): you pick; the rival puts its best.
func _put_from_hand(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if fx.params.has("pick") or fx.params.has("self"):
		PileEffects.from_hand(self, engine, entry, source, fx)
		return
	var pid := entry.controller_id
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	if hand == null:
		return
	var ref := _ref(entry, source)
	var q: Dictionary = fx.params.get("query", {})
	var options: Array = []
	for oid in hand.object_ids:
		var c: GameObject = engine.state.objects.get(oid)
		if c != null and Query._matches(c, ref, q):
			options.append(_card_option(engine, int(oid)))
	entry.ctx.erase("last_moved")
	if options.is_empty():
		return
	var ans := _ask(engine, entry, pid, "put_from_hand_%d" % entry.cursor, "Choose a card from your hand to put onto the battlefield.", options, bool(fx.params.get("optional", true)))
	if ans.s == "paused":
		return
	var pick := -1
	if ans.s == "picked":
		pick = int(ans.value)
	elif ans.s == "auto":
		var best := -1
		for o in options:
			var cd := (engine.state.objects[int(o.value)] as GameObject).definition as CardDefinition
			if cd.cmc > best:
				best = cd.cmc
				pick = int(o.value)
	if pick < 0:
		return
	var moved: GameObject = engine.state.zones.move(pick, EngineEnums.ZoneId.BATTLEFIELD, pid)
	if moved != null:
		entry.ctx["last_moved"] = moved.object_id
	if moved != null and bool(fx.params.get("tapped", false)):
		engine.land_tapped(moved)
	## ("If that card is an enchantment card, it enters tapped and attacking.")
	if moved != null and fx.params.has("raids") and Query._matches(moved, ref, fx.params["raids"]):
		engine.land_tapped(moved)
		PileEffects.join_attack(engine, source, moved)


## "Return all attacking creatures to their owners' hands" (Aetherize), "Each player sacrifices all permanents they control that
## are one or more colors" (All Is Dust, `to` = GRAVEYARD): every permanent matching the query changes zone.
func _move_all(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var dest := Query._zone_id(str(fx.params.get("to", "HAND")))
	## ("put all land cards from your hand onto the battlefield")
	if str((fx.params.get("query", {}) as Dictionary).get("zone", "")) == "HAND":
		for id in engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, entry.controller_id).object_ids.duplicate():
			var held: GameObject = engine.state.objects.get(id)
			if held != null and Query._matches(held, source if source != null else held, settled_query(entry, fx.params["query"])):
				engine.state.zones.move(held.object_id, dest, entry.controller_id)
		return
	## ("return all other Klingon and Warrior creature cards from your graveyard to the battlefield"): your graveyard
	if str((fx.params.get("query", {}) as Dictionary).get("zone", "")) == "GRAVEYARD":
		for id in engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, entry.controller_id).object_ids.duplicate():
			var dead: GameObject = engine.state.objects.get(id)
			if dead != null and Query._matches(dead, source if source != null else dead, settled_query(entry, fx.params["query"])):
				engine.state.zones.move(dead.object_id, dest, entry.controller_id)
		return
	for obj in _each(engine, entry, source, fx.params.get("query", {})):
		var o := obj as GameObject
		if o.zone == EngineEnums.ZoneId.BATTLEFIELD:
			## ("each player sacrifices all permanents they control that are one or more colors")
			if dest == EngineEnums.ZoneId.GRAVEYARD:
				engine.state.zones.sacrifice(o.object_id)
			else:
				engine.state.zones.move(o.object_id, dest, o.owner_id)
	if engine.sba != null:
		engine.sba.check(engine)


## "Exile each opponent's graveyard" (Soul-Guide Lantern).
func _exile_graveyards(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	for pid in _players_for(engine, entry, str(fx.params.get("who", "EACH_OPPONENT"))):
		var gy: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, int(pid))
		if gy == null:
			continue
		for oid in gy.object_ids.duplicate():
			var gx: GameObject = engine.state.objects.get(int(oid))
			## (counted for "for each creature card exiled this way", Release to Memory)
			if gx != null and gx.definition is CardDefinition:
				entry.ctx["exiled_count"] = int(entry.ctx.get("exiled_count", 0)) + 1
				if (gx.definition as CardDefinition).is_creature():
					entry.ctx["exiled_creatures"] = int(entry.ctx.get("exiled_creatures", 0)) + 1
			engine.state.zones.move(int(oid), EngineEnums.ZoneId.EXILE, int(pid))


## Combustible Gearhulk: the chosen opponent decides whether you draw three cards; if not you mill three and ~ deals damage to them
## equal to the total mana value of the milled cards.
func _opp_draw_or_mill(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pids := _players_for(engine, entry, "TARGET_%d" % int(fx.params.get("target", 0)))
	if pids.is_empty():
		return
	var opp := int(pids[0])
	var me := entry.controller_id
	var ans := _ask_yes_no(engine, entry, opp, "gearhulk", "Let %s draw three cards? (If not, they mill three cards and you take damage equal to their total mana value.)" % engine.state.players[me].name)
	if ans.s == "paused":
		return
	## The rival lets you draw only when the milling could hurt more than the cards help.
	var let_draw := bool(ans.value) if ans.s == "picked" else (engine.state.players[opp].life <= 20)
	if let_draw:
		for _i in 3:
			engine.draw_card(me)
		return
	var total := 0
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, me)
	for _j in 3:
		if lib == null or lib.is_empty():
			break
		var top: GameObject = engine.state.objects.get(int(lib.object_ids[0]))
		if top != null and top.definition is CardDefinition:
			total += (top.definition as CardDefinition).cmc
		engine.state.zones.move(int(lib.object_ids[0]), EngineEnums.ZoneId.GRAVEYARD, me)
	if total > 0:
		_damage_player(engine, entry, opp, total)


## "You may play an additional land this turn": adds to this turn's extra land drops.
func _extra_land(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var prev: Dictionary = engine.state.extra_land_once.get(entry.controller_id, {})
	var have := int(prev.get("n", 0)) if int(prev.get("turn", -1)) == engine.state.turn_number else 0
	engine.state.extra_land_once[entry.controller_id] = {"turn": engine.state.turn_number, "n": have + int(fx.params.get("n", 1))}


## Cleanup step (CR 514.1): the active player discards until they have no more than their maximum hand size. A person chooses
## each card; the rival discards its cheapest (extra lands first).
func _discard_to_hand_size(engine: RulesEngine, entry: StackEntry) -> void:
	var pid := entry.controller_id
	var over := engine.hand_size(pid) - engine.max_hand_size(pid)
	if over <= 0:
		return
	var plain := AbilityEffect.new()
	plain.kind = &"DISCARD"
	plain.params = {"n": over, "who": "CONTROLLER"}
	_discard(engine, entry, plain)
