extends RefCounted
## The effects BrimWords writes, asked by NookEffects after its own:
##   KEEP_SOME {query, picks | n [up_to] | total | by_power, who, yours, yours_if, of, kin_stay, then}
##                                  each player keeps what's chosen of their own; the rest is sacrificed (then DESTROY: destroyed)
##   SPLIT_UP {who, query, then}    you put a player's permanents in two piles; the pile that player picks is sacrificed or destroyed, or
##                                  (MAY_ATTACK) is the only one that can attack this turn
##   EACH_ONE {query, do}           the effects once for every object of the query, each time about that one
##   THEY_HURT {query, to, n}       each of them deals n damage to its controller, or to the creature it's attached to
##   CARD_BY_CARD {who, query, life}  for each such card in that player's hand: they discard it unless they pay life
##   HAND_OR_YARD {who, query}      you exile a card like that from their hand, or any card from their graveyard
##   SEATS_HURT {base}              each player is dealt base minus what they just discarded
##   SPARED_LOSE {tally, query, n}  each opponent who moved nothing like that loses life
##   COUNTERS_LIKE {whom}           the counters ~ has, once more on the creature the event is about; or (SELF_EVENT) those just put there, on ~
##   COUNTER_OVER {name}            a counter moves from ~ to the permanent the event is about
##   SWAP_SPELL {}                  that spell's controller and you exchange control of it and ~
##   BLOCKER_GOES {who}             that player sacrifices one of the creatures blocking what the event is about
##   OTHERS_BACK {}                 every card exiled with ~ but the last one goes to its owner's graveyard
##   CAST_NAMESAKE {}               you may cast a spell from your hand free if one with its name was cast this turn
##   SHIELD_THEM {n, query}         the next n damage to each of them this turn is prevented
##   HAND_DOWN {who, n}             that player manifests n cards from their hand (PUT_DOWN: how many were)
##   FALLEN_BACK {key, n, query, yours, tapped}  you return that many of the cards put into graveyards (yours: your graveyard) this way to the
##                                  battlefield under your control
## No class_name: preload it (AbilityExecutor.HemEffects.NookEffects.BrimEffects).

const KINDS := ["HAND_DOWN", "FALLEN_BACK", "BLOCKER_GOES", "OTHERS_BACK", "CAST_NAMESAKE", "SHIELD_THEM", "KEEP_SOME", "SPLIT_UP", "EACH_ONE", "THEY_HURT", "CARD_BY_CARD", "HAND_OR_YARD", "SEATS_HURT", "SPARED_LOSE", "COUNTERS_LIKE", "COUNTER_OVER", "SWAP_SPELL"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const GY := EngineEnums.ZoneId.GRAVEYARD
const EX := EngineEnums.ZoneId.EXILE


const CrestEffects = preload("res://engine/abilities/crest_effects.gd")


static func handles(kind: String) -> bool:
	return kind in KINDS or CrestEffects.handles(kind)


static func _does(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, kind: String, params: Dictionary) -> void:
	var fx := AbilityEffect.new()
	fx.kind = StringName(kind)
	fx.params = params
	ex._apply(engine, entry, source, fx)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var st := engine.state
	if CrestEffects.handles(str(fx.kind)):
		CrestEffects.apply(ex, engine, entry, source, fx)
		return
	match str(fx.kind):
		"KEEP_SOME":
			_keep_some(ex, engine, entry, source, fx)
		"HAND_DOWN":
			for p in ex._players_for(engine, entry, str(fx.params["who"])):
				var held: Array = st.zones.get_zone(HAND, int(p)).object_ids.duplicate()
				var down: Array = []
				while down.size() < mini(int(fx.params["n"]), held.size()):
					var left := held.filter(func(i: int) -> bool: return not down.has(i))
					var one := _pick(ex, engine, entry, int(p), "down_%d_%d" % [int(p), down.size()], "Put which card onto the battlefield face down?", left.map(func(i: int) -> GameObject: return st.objects[i]), false, true)
					if one == -2:
						return
					down.append(one if one > 0 else int(left[0]))
				for i in down:
					st.entering_face_down = true
					var laid: GameObject = st.zones.move(int(i), BF, int(p))
					st.entering_face_down = false
					if laid != null:
						laid.face_down = true
						laid.cast_mode = "manifest"
						entry.ctx["put_down"] = int(entry.ctx.get("put_down", 0)) + 1
		"FALLEN_BACK":
			var fallen: Array = []
			var were: Array = (entry.ctx.get("tally_" + str(fx.params["key"]), []) as Array).map(func(o: GameObject) -> int: return o.object_id)
			for p in st.players:
				if bool(fx.params.get("yours", false)) and p.player_id != pid:
					continue
				for oid in st.zones.get_zone(GY, p.player_id).object_ids:
					var card: GameObject = st.objects.get(oid)
					## (what was destroyed is remembered as the permanent it was, what was discarded as the card it is now)
					if card != null and (were.has(card.linked_from) or were.has(card.object_id)) and Query._matches(card, card, fx.params["query"]):
						fallen.append(card)
			var backs: Array = []
			while backs.size() < mini(int(fx.params["n"]), fallen.size()):
				var from := fallen.filter(func(o: GameObject) -> bool: return not backs.has(o.object_id))
				var got := _pick(ex, engine, entry, pid, "back_%d_%d" % [entry.cursor, backs.size()], "Return which creature card to the battlefield under your control?", from, int(fx.params["n"]) > 1, true)
				if got == -2:
					return
				if got < 0:
					break
				backs.append(got)
			for i in backs:
				var again: GameObject = st.zones.move(int(i), BF, pid)
				if again == null:
					continue
				## ("It's a black Zombie in addition to its other colors and types.")
				entry.ctx["last_moved"] = again.object_id
				if bool(fx.params.get("tapped", false)):
					again.tapped = true
		"BLOCKER_GOES":
			var by := int(entry.ctx.get("object_id", 0))
			var stand: Array = []
			if st.combat is CombatState:
				stand = ((st.combat as CombatState).blockers.get(by, []) as Array).filter(func(b: Variant) -> bool: return st.objects.has(int(b)) and (st.objects[int(b)] as GameObject).zone == BF)
			_does(ex, engine, entry, source, "SACRIFICE", {"n": 1, "who": str(fx.params["who"]), "query": {"type": "creature", "ids": stand}})
		"OTHERS_BACK":
			if source == null:
				return
			for id in st.objects.keys():
				var o: GameObject = st.objects.get(id)
				if o != null and o.zone == EX and int(o.marks.get("exiled_with", 0)) == source.object_id and o.object_id != int(entry.ctx.get("last_moved", 0)):
					st.zones.move(o.object_id, GY, o.owner_id)
		"CAST_NAMESAKE":
			var names: Array = []
			for p in st.players:
				for o in p.spells_cast:
					if (o as GameObject).definition is CardDefinition:
						names.append(Query.called(o).to_lower())
			if not names.is_empty():
				_does(ex, engine, entry, source, "CAST_EXILED", {"cards": "HANDS:CONTROLLER", "n": 1, "filter": {"names": names}})
		"SHIELD_THEM":
			for o in ex._each(engine, entry, source, fx.params["query"]):
				st.prevention.append({"to": "OBJECT", "object_id": (o as GameObject).object_id, "combat_only": false, "n": int(fx.params["n"])})
		"SPLIT_UP":
			_split_up(ex, engine, entry, source, fx)
		"EACH_ONE":
			var kept := [entry.ctx.get("object_id"), entry.ctx.get("player_id")]
			for o in ex._each(engine, entry, source, fx.params["query"]):
				entry.ctx["object_id"] = (o as GameObject).object_id
				entry.ctx["player_id"] = (o as GameObject).controller_id
				if bool(fx.params.get("aimed_at", false)):
					entry.ctx["player_id"] = engine.defender_of((o as GameObject).object_id)
				for one in fx.params["do"]:
					_does(ex, engine, entry, source, str(one["kind"]), one["params"])
			for i in 2:
				var key: String = ["object_id", "player_id"][i]
				if kept[i] == null:
					entry.ctx.erase(key)
				else:
					entry.ctx[key] = kept[i]
			engine.sba.check(engine)
		"THEY_HURT":
			for o in ex._each(engine, entry, source, fx.params["query"]):
				var it := o as GameObject
				var n := ex._value(engine, entry, source, fx.params["n"])
				if str(fx.params["to"]) == "CONTROLLER":
					ex._damage_player(engine, entry, it.controller_id, n, it.object_id)
				else:
					var on: GameObject = st.objects.get(it.attached_to)
					if on != null and on.zone == BF and engine.is_creature_now(on):
						engine.damage_object(it, on, n)
			engine.sba.check(engine)
		"CARD_BY_CARD":
			_card_by_card(ex, engine, entry, source, fx)
		"HAND_OR_YARD":
			_hand_or_yard(ex, engine, entry, source, fx)
		"SEATS_HURT":
			var did: Dictionary = entry.ctx.get("seat_did", {})
			for p in ex._players_for(engine, entry, "EACH_PLAYER"):
				var much := maxi(0, int(fx.params["base"]) - int(did.get(int(p), 0)))
				if much > 0:
					ex._damage_player(engine, entry, int(p), much)
			engine.sba.check(engine)
		"SPARED_LOSE":
			var gone: Array = entry.ctx.get("tally_" + str(fx.params["tally"]), [])
			for p in ex._players_for(engine, entry, str(fx.params.get("who", "EACH_OPPONENT"))):
				if not gone.any(func(o: Variant) -> bool: return (o as GameObject).owner_id == int(p) and Query._matches(o, o, fx.params["query"])):
					_does(ex, engine, entry, source, "LOSE_LIFE", {"n": int(fx.params["n"]), "who": "PID_%d" % int(p)})
		"COUNTERS_LIKE":
			var that: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			if str(fx.params["whom"]) == "SELF_EVENT":
				if source != null and source.zone == BF:
					engine.add_counters(source, str(entry.ctx.get("counter", "+1/+1")), int(entry.ctx.get("amount", 0)), pid)
			elif that != null and that.zone == BF:
				var has: Dictionary = source.counters if source != null and source.zone == BF else entry.ctx.get("counters", {})
				for name in has.keys():
					engine.add_counters(that, str(name), int(has[name]), pid)
		"COUNTER_OVER":
			var to: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			var what := str(fx.params["name"])
			if to != null and to.zone == BF and source != null and source.zone == BF and int(source.counters.get(what, 0)) > 0:
				KeywordEffects._counters(source, what, -1)
				engine.add_counters(to, what, 1, pid)
		"SWAP_SPELL":
			var spell := AbilityExecutor.StackEffects.entry_of(engine, entry, "TRIGGER")
			if spell == null or source == null or source.zone != BF or source.controller_id != pid or spell.controller_id == pid:
				return
			var them := spell.controller_id
			spell.controller_id = pid
			var card: GameObject = st.objects.get(spell.object_id)
			if card != null:
				card.controller_id = pid
			_does(ex, engine, entry, source, "GIVE_CONTROL", {"who": "PID_%d" % them, "duration": ""})



## "If a spell or ability you control would counter a spell, instead exile that spell and you may play that card without paying its mana cost.":
## true when that happened (or is being asked about) instead of countering the spell with that id.
static func counters_taken(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, sid: int) -> bool:
	var pid := entry.controller_id
	var key := "taken_%d" % entry.cursor
	if not entry.ctx.has(key):
		if not RulesEngine.RuleWords.standing(engine.state, "counters_taken").any(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == pid):
			return false
		var stack := engine.state.stack as MagicStack
		var spell: StackEntry = null
		for e in stack.entries:
			if (e as StackEntry).stack_id == sid:
				spell = e
		if spell == null or spell.kind != StackEntry.Kind.SPELL or engine.entry_cant_be_countered(spell):
			return false
		stack.remove_by_stack_id(sid)
		var obj: GameObject = engine.state.objects.get(spell.object_id)
		var put: GameObject = engine.state.zones.move(obj.object_id, EX, obj.owner_id) if obj != null and obj.zone == EngineEnums.ZoneId.STACK else null
		## (a copy of a spell is just gone)
		entry.ctx[key] = put.object_id if put != null else 0
	var id := int(entry.ctx[key])
	var card: GameObject = engine.state.objects.get(id)
	if card == null or card.zone != EX or not (card.definition is CardDefinition):
		return true
	var ans := ex._ask_yes_no(engine, entry, pid, "take_%d" % entry.cursor, "Play %s without paying its mana cost?" % (card.definition as CardDefinition).name, [id])
	if ans.s == "paused" or (ans.s == "picked" and not bool(ans.value)):
		return true
	AbilityExecutor.PlayEffects.cast_asking(ex, engine, entry, pid, id)
	return true


## Amounts BrimWords writes (null for others): TALLY_COLORS {key} (how many colors what an effect before it moved had between them), HALF {of,
## up}, AT_CAST {of} (as it was when the spell was cast), PAID_SYMBOLS {color} (mana symbols of what the cost used), HURT_BY_NAMESAKES (damage
## dealt to ~ this turn by others with its name), EVENT_TYPES (card types among the cards of the event), KIN_OF_EVENT (your creatures that
## share a creature type with the one of the event), EXPLOITED_IT (1 when ~ exploited that creature).
static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	match str(d.get("expr", "")):
		"TALLY_COLORS":
			var seen := {}
			for o in entry.ctx.get("tally_" + str(d["key"]), []):
				for c in ["W", "U", "B", "R", "G"]:
					if Query._matches(o, o, {"color": c}):
						seen[c] = true
			return seen.size()
		"PUT_DOWN":
			return int(entry.ctx.get("put_down", 0))
		"HALF":
			var whole := maxi(0, ex._value(engine, entry, source, d["of"]))
			return (whole + (1 if bool(d.get("up", false)) else 0)) / 2
		"AT_CAST":
			return int((entry.ctx.get("at_cast", {}) as Dictionary).get(str(d["of"]), 0))
		"PAID_SYMBOLS":
			var n := 0
			for o in entry.ctx.get("tally_cost", []):
				if o is GameObject and (o as GameObject).definition is CardDefinition:
					for part in ((o as GameObject).definition as CardDefinition).mana_cost.split("}", false):
						if ("/" + str(part).trim_prefix("{") + "/").contains("/%s/" % str(d["color"])):
							n += 1
			return n
		"HURT_BY_NAMESAKES":
			var me := int(entry.ctx.get("object_id", entry.source_id))
			var called := Query.called(source) if source != null else ""
			var hurt := 0
			for raw in engine.state.log.since(engine.state.turn_seq):
				var ev := raw as GameEvent
				if ev.type != EngineEnums.EventType.DAMAGE or int(ev.payload.get("to_object", 0)) != me:
					continue
				var by: GameObject = engine.state.objects.get(int(ev.payload.get("object_id", 0)))
				if by != null and by.object_id != me and (Query.called(by) == called or Query.also_named(by, called)):
					hurt += int(ev.payload.get("amount", 0))
			return hurt
		"EVENT_TYPES":
			var kinds := {}
			for id in entry.ctx.get("object_ids", [entry.ctx.get("object_id", 0)]):
				var o: GameObject = engine.state.objects.get(int(id))
				if o != null and o.definition is CardDefinition:
					for t in ["Artifact", "Battle", "Creature", "Enchantment", "Instant", "Kindred", "Land", "Planeswalker", "Sorcery"]:
						if (o.definition as CardDefinition).type_line.contains(t):
							kinds[t] = true
			return kinds.size()
		"KIN_OF_EVENT":
			var it: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			if it == null:
				return 0
			var kin: Array = ex._permanents_of(engine, entry.controller_id, "creature").filter(func(o: GameObject) -> bool: return ex._shares_creature_type(engine, it, o))
			return kin.size()
		"EXPLOITED_IT":
			return 1 if source != null and int(source.marks.get("exploited", 0)) != 0 and int(source.marks["exploited"]) in [int(entry.ctx.get("object_id", 0)), int(entry.ctx.get("old_id", 0))] else 0
	return CrestEffects.value(ex, engine, entry, source, d)


# --- Choose some, the rest goes ----------------------------------------------------------------------------------------

## How much a player would like to keep it.
static func _worth(engine: RulesEngine, o: GameObject) -> int:
	var n := RulesEngine.mana_value(o) * 3 + (1 if not o.is_token else 0) + (6 if o.is_commander else 0)
	if engine.is_creature_now(o):
		n += engine.power_of(o) + engine.toughness_of(o)
	return n


static func _keep_some(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p := fx.params
	var yours := bool(p.get("yours", false)) or (p.has("yours_if") and ex._cond_holds(engine, entry, source, p["yours_if"]))
	var by_power := bool(p.get("by_power", false))
	var plan := {}
	for raw in ([entry.controller_id] if by_power else ex._players_for(engine, entry, str(p.get("who", "EACH_PLAYER")))):
		var pid := int(raw)
		var asked := entry.controller_id if yours or by_power else pid
		var pool: Array = ex._each(engine, entry, source, p["query"])
		if not by_power:
			pool = pool.filter(func(o: GameObject) -> bool: return o.controller_id == pid)
		var kept: Array = []
		## (one of the strongest is chosen; that one goes)
		if bool(p.get("greatest", false)):
			var top: int = pool.map(func(o: GameObject) -> int: return engine.power_of(o)).max() if not pool.is_empty() else 0
			var one := _pick(ex, engine, entry, asked, "keep_top_%d" % pid, "Choose the creature to destroy: one with the greatest power (%d)." % top,
				pool.filter(func(o: GameObject) -> bool: return engine.power_of(o) == top), false, true)
			if one == -2:
				return
			plan[pid] = [one] if one >= 0 else []
			continue
		if by_power:
			var levels := {}
			for o in pool:
				(levels.get_or_add(engine.power_of(o), []) as Array).append(o)
			for level in levels:
				var own: Array = (levels[level] as Array).filter(func(o: GameObject) -> bool: return o.controller_id == asked)
				var got := _pick(ex, engine, entry, asked, "keep_p%d" % int(level), "Choose a creature with power %d to keep." % int(level),
					levels[level] if own.is_empty() or engine.interactive_seats.has(asked) else own, false, true)
				if got == -2:
					return
				kept.append(got)
		elif p.has("total"):
			var room := int(p["total"])
			if engine.interactive_seats.has(asked):
				while true:
					var left := room
					for id in kept:
						left -= engine.power_of(engine.state.objects[int(id)])
					var fits: Array = pool.filter(func(o: GameObject) -> bool: return not kept.has(o.object_id) and engine.power_of(o) <= left)
					if fits.is_empty():
						break
					var one := _pick(ex, engine, entry, asked, "keep_%d_%d" % [pid, kept.size()], "Choose a creature to keep (power left: %d), or stop here. The rest are sacrificed." % left, fits, true, true)
					if one == -2:
						return
					if one < 0:
						break
					kept.append(one)
			else:
				kept = _best_under(engine, pool, room)
		else:
			var rounds: Array = p.get("picks", [])
			if rounds.is_empty():
				for _i in int(p.get("n", 1)):
					rounds.append(p.get("of", {}))
			for i in rounds.size():
				var fit: Array = pool.filter(func(o: GameObject) -> bool: return Query._matches(o, source if source != null else o, rounds[i]))
				## (something kept already may be this one too: an artifact creature can be both the artifact and the creature)
				var fresh := fit.filter(func(o: GameObject) -> bool: return not kept.has(o.object_id))
				var both := p.has("picks") and not bool(p.get("up_to", false)) and fresh.size() < fit.size()
				if fresh.is_empty() or (both and not engine.interactive_seats.has(asked) and pid != asked):
					continue
				fit = fresh + fit.filter(func(o: GameObject) -> bool: return kept.has(o.object_id)) if both else fresh
				if not engine.interactive_seats.has(asked):
					fit = fresh
				var word := "Choose %s to keep. The rest %s." % [_said(rounds[i]), {"SACRIFICE": "are sacrificed", "PHASE_OUT": "phase out"}.get(str(p.get("then", "SACRIFICE")), "are destroyed")]
				var one := _pick(ex, engine, entry, asked, "keep_%d_%d" % [pid, i], word, fit, bool(p.get("up_to", false)), pid == asked)
				if one == -2:
					return
				if one >= 0:
					kept.append(one)
		if bool(p.get("kin_stay", false)) and not kept.is_empty():
			var model: GameObject = engine.state.objects[int(kept[0])]
			for o in pool:
				if not kept.has((o as GameObject).object_id) and ex._shares_creature_type(engine, model, o):
					kept.append((o as GameObject).object_id)
		plan[pid] = pool.filter(func(o: GameObject) -> bool: return not kept.has(o.object_id)).map(func(o: GameObject) -> int: return o.object_id)
	if str(p.get("then", "")) == "PHASE_OUT":
		var off := AbilityEffect.new()
		off.kind = &"PHASE_OUT"
		off.params = {"each": {"ids": plan.values().reduce(func(all: Array, some: Array) -> Array: return all + some, [])}}
		ex._apply(engine, entry, source, off)
		return
	for pid in plan:
		for id in plan[pid]:
			var it: GameObject = engine.state.objects.get(int(id))
			if it == null or it.zone != BF:
				continue
			if str(p.get("then", "SACRIFICE")) == "DESTROY":
				engine.destroy_permanent(it)
			elif engine.can_be_sacrificed(it):
				engine.state.zones.sacrifice(it.object_id)
	engine.sba.check(engine)


static func _said(q: Dictionary) -> String:
	var w := str(q.get("type", q.get("subtype", "permanent")))
	return ("an " if w.left(1).to_lower() in ["a", "e", "i", "o", "u"] else "a ") + w


## One of them: its id, -1 for none (or a declined "up to"), -2 while the player is still asked. A seat nobody plays keeps its best (or, when
## it chooses for a rival, their worst).
static func _pick(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, link: String, prompt: String, from: Array, optional: bool, best: bool) -> int:
	if from.is_empty():
		return -1
	var ans := ex._ask(engine, entry, pid, "%s_%d" % [link, entry.cursor], prompt, from.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)), optional)
	if ans.s == "paused":
		return -2
	if ans.s == "picked":
		return int(ans.value)
	if ans.s == "declined":
		return -1
	var sorted := from.duplicate()
	sorted.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) > _worth(engine, b))
	return (sorted[0 if best else sorted.size() - 1] as GameObject).object_id


## The creatures worth most together with no more than `room` power in all.
static func _best_under(engine: RulesEngine, pool: Array, room: int) -> Array:
	var best := {0: [0, []]}
	for o in pool:
		var it := o as GameObject
		var cost := maxi(0, engine.power_of(it))
		var next := best.duplicate()
		for used in best:
			var sum := int(used) + cost
			if sum > room:
				continue
			var worth := int(best[used][0]) + _worth(engine, it)
			if not next.has(sum) or int(next[sum][0]) < worth:
				next[sum] = [worth, (best[used][1] as Array) + [it.object_id]]
		best = next
	var out: Array = []
	var top := -1
	for used in best:
		if int(best[used][0]) > top:
			top = int(best[used][0])
			out = best[used][1]
	return out


# --- Two piles -----------------------------------------------------------------------------------------------------------

static func _split_up(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	for who in ex._players_for(engine, entry, str(fx.params["who"])):
		_split_one(ex, engine, entry, source, fx, int(who))
		if engine.asking():
			return


static func _split_one(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect, them: int) -> void:
	var pool: Array = ex._each(engine, entry, source, fx.params["query"]).filter(func(o: GameObject) -> bool: return o.controller_id == them)
	if pool.is_empty():
		return
	var first: Array = []
	if engine.interactive_seats.has(entry.controller_id):
		while first.size() < pool.size():
			var left := pool.filter(func(o: GameObject) -> bool: return not first.has(o.object_id))
			var one := _pick(ex, engine, entry, entry.controller_id, "pile_%d_%d" % [them, first.size()], "Put which into the first pile? Stop when it's done; the rest is the second pile (%d so far)." % first.size(), left, true, true)
			if one == -2:
				return
			if one < 0:
				break
			first.append(one)
	else:
		## (two piles worth about the same)
		var sorted := pool.duplicate()
		sorted.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) > _worth(engine, b))
		var sums := [0, 0]
		for o in sorted:
			var at := 0 if int(sums[0]) <= int(sums[1]) else 1
			sums[at] = int(sums[at]) + _worth(engine, o)
			if at == 0:
				first.append((o as GameObject).object_id)
	var piles := [first, pool.map(func(o: GameObject) -> int: return o.object_id).filter(func(id: Variant) -> bool: return not first.has(id))]
	var then := str(fx.params["then"])
	var lost := then in ["SACRIFICE", "DESTROY"]
	var worth: Array = piles.map(func(ids: Variant) -> int:
		var n := 0
		for id in ids:
			n += _worth(engine, engine.state.objects[int(id)])
		return n)
	var options: Array = []
	for i in 2:
		options.append({"value": i, "label": "Pile %d: %s" % [i + 1, ", ".join(PackedStringArray((piles[i] as Array).map(func(id: Variant) -> String: return ex._name_of(engine, int(id))))) if not (piles[i] as Array).is_empty() else "nothing"]})
	var ans := ex._ask(engine, entry, them, "pile_which_%d_%d" % [entry.cursor, them], "Which pile %s?" % ("goes" if lost else ("can block" if then == "MAY_BLOCK" else "can attack")), options)
	if ans.s == "paused":
		return
	var pick: int = int(ans.value) if ans.s == "picked" else (0 if (int(worth[0]) < int(worth[1])) == lost else 1)
	for id in (piles[pick] if lost else piles[1 - pick]):
		var it: GameObject = engine.state.objects.get(int(id))
		if it == null or it.zone != BF:
			continue
		match then:
			"SACRIFICE":
				if engine.can_be_sacrificed(it):
					engine.state.zones.sacrifice(it.object_id)
			"DESTROY":
				engine.destroy_permanent(it)
			"MAY_ATTACK":
				_does(ex, engine, entry, source, "PUMP", {"each": {"ids": [it.object_id]}, "power": 0, "toughness": 0, "keywords": ["Can't attack"], "duration": "END_OF_TURN"})
			"MAY_BLOCK":
				_does(ex, engine, entry, source, "PUMP", {"each": {"ids": [it.object_id]}, "power": 0, "toughness": 0, "keywords": ["Can't block"], "duration": "END_OF_TURN"})
	engine.sba.check(engine)


# --- Hands ----------------------------------------------------------------------------------------------------------------

static func _card_by_card(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	for raw in ex._players_for(engine, entry, str(fx.params["who"])):
		var pid := int(raw)
		var life := int(fx.params["life"])
		var cards: Array = engine.state.zones.get_zone(HAND, pid).object_ids.filter(func(id: Variant) -> bool:
			return Query._matches(engine.state.objects[int(id)], source if source != null else engine.state.objects[int(id)], fx.params["query"]))
		var lost: Array = []
		var owed := 0
		for id in cards:
			var can := engine.state.players[pid].can_pay(owed + life) and not engine.cant_pay_with("life")
			var pays := false
			if can:
				var ans := ex._ask_yes_no(engine, entry, pid, "card_%d_%d" % [entry.cursor, int(id)], "Pay %d life to keep %s?" % [life, ex._name_of(engine, int(id))])
				if ans.s == "paused":
					return
				pays = bool(ans.value) if ans.s == "picked" else engine.state.players[pid].life > owed + life + 10
			if pays:
				owed += life
			else:
				lost.append(int(id))
		if owed > 0:
			engine.pay_life(pid, owed)
		for id in lost:
			engine.discard_card(pid, int(id))


static func _hand_or_yard(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	for raw in ex._players_for(engine, entry, str(fx.params["who"])):
		var pid := int(raw)
		var from: Array = []
		for id in engine.state.zones.get_zone(HAND, pid).object_ids:
			var c: GameObject = engine.state.objects[int(id)]
			if Query._matches(c, source if source != null else c, fx.params["query"]):
				from.append(c)
		for id in engine.state.zones.get_zone(GY, pid).object_ids:
			from.append(engine.state.objects[int(id)])
		var one := _pick(ex, engine, entry, entry.controller_id, "from_either", "Choose a card from their hand or graveyard to exile.", from, false, true)
		if one == -2:
			return
		if one >= 0:
			engine.state.zones.move(one, EX, pid)
