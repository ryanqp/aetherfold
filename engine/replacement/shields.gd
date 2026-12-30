extends RefCounted

## What stops, moves or replaces damage (CR 614, 615). ShieldWords (engine/cards/shield_words.gd) reads the cards.
## A shield is a static `shield` of a permanent, or one an effect made for a while (effect SHIELD, kept in GameState.prevention):
##   from   what deals the damage: DamageMods' `from`, plus oid (that object), any
##   to     what would be dealt it: DamageMods' `to`, plus pid, oid, any_of [several]
##   combat true: only combat damage, false: only noncombat damage
##   n      how much: absent all of it, a number or an amount, {"half": "up" | "down"}, {"but": 1} all but 1
##   at_most / at_least   only damage of that size
##   once   "the next time": used up by one damage event
##   move   who is dealt it instead: a `to` side, plus "source" (its controller), "owner"
##   instead   the damage isn't prevented but replaced by what `then` does
##   passes    the damage is dealt all the same, and `then` comes with it
##   then   what comes with it: [{"effects", "targets", "from": only for that source, "sure": even when nothing was prevented, "ability": a trigger}]
## Preload this file, it has no class name: const Shields := preload("res://engine/replacement/shields.gd").

const DamageMods := preload("res://engine/replacement/damage_mods.gd")

## The shields already used on the damage being worked out: each changes one event once (CR 614.5).
static var _used: Array = []


static func has_any(engine: RulesEngine) -> bool:
	return not engine.state.prevention.is_empty() or not (engine.layers.board(engine.state)["shields"] as Array).is_empty() \
			or engine.layers.handed_statics(engine.state).any(func(h: Array) -> bool: return (h[1] as Ability).static_spec.has("shield"))


## What is left of `amount` for this player or permanent once every shield that applies did what it does.
static func left(engine: RulesEngine, target: GameObject, pid: int, amount: int, source_id: int, combat: bool) -> int:
	if amount <= 0 or engine.state.zones == null or not has_any(engine):
		return amount
	var dealer: GameObject = engine.state.objects.get(source_id)
	for hit in _rules(engine):
		if amount <= 0:
			break
		var src: GameObject = hit["src"]
		var rule: Dictionary = hit["rule"]
		var key := str(hit["key"])
		if _used.has(key) or not _covers(engine, src, rule, dealer, target, pid, amount, combat):
			continue
		var moves := rule.has("move")
		if moves and (engine.stuck_damage or (target != null and int(target.marks.get("sure_hurt", -1)) == engine.state.turn_number)):
			continue
		## ("instead that source deals that much damage to you and ~ deals that much damage to that source's controller": all of it still arrives)
		if bool(rule.get("passes", false)):
			_spend(engine, rule, amount)
			_then(engine, hit, dealer, target, pid, amount)
			continue
		var stops := mini(amount, _how_much(engine, src, rule, amount))
		## ("prevent X of that damage" from a creature that deals it to several at once: X in all)
		if bool(rule.get("in_all", false)):
			var tab := "%s:%d" % [key, source_id]
			var spent := engine.state.shared_prevention
			if int((spent.get(tab, [-1, 0]) as Array)[0]) == engine.state.damage_event:
				stops = mini(amount, maxi(0, _how_much(engine, src, rule, amount) - int(spent[tab][1])))
			else:
				spent[tab] = [engine.state.damage_event, 0]
			spent[tab][1] = int(spent[tab][1]) + stops
		if stops <= 0:
			continue
		## (damage that can't be prevented is dealt, but what comes with the prevention still happens, CR 615.12)
		if not moves and not bool(rule.get("instead", false)) and engine._unpreventable(source_id, combat, target):
			_then(engine, hit, dealer, target, pid, 0)
			continue
		if moves:
			var where: Variant = _new_home(engine, src, rule, dealer)
			if not (where is Array):
				continue
			_spend(engine, rule, stops)
			amount -= stops
			_then(engine, hit, dealer, target, pid, stops)
			_used.append(key)
			_deal(engine, dealer, where, stops, combat)
			_used.erase(key)
			continue
		_spend(engine, rule, stops)
		amount -= stops
		if target == null and pid >= 0 and not bool(rule.get("instead", false)):
			engine.told_spared(pid, stops)
		_then(engine, hit, dealer, target, pid, stops)
	return maxi(0, amount)


## The shields there are now: [{src, rule, key}]. Those that cost nothing come first: whoever would be dealt the damage picks (CR 616.1).
static func _rules(engine: RulesEngine) -> Array:
	var free: Array = []
	var others: Array = []
	for oid in engine.layers.board(engine.state)["shields"]:
		var src: GameObject = engine.state.objects.get(oid)
		if src == null or src.face_down or src.phased_out or not (src.definition is CardDefinition) or engine.layers.loses_abilities(engine.state, src):
			continue
		## ("Until end of turn, ~ loses "Prevent all damage that would be dealt to ~."")
		if int(src.marks.get("shield_off", -1)) == engine.state.turn_number:
			continue
		var i := 0
		for a in (src.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab == null or ab.kind != &"STATIC" or not ab.static_spec.has("shield") or not ab.speaks(src, "shield"):
				continue
			for rule in ab.static_spec["shield"] if ab.static_spec["shield"] is Array else [ab.static_spec["shield"]]:
				i += 1
				(others if (rule as Dictionary).has("then") or (rule as Dictionary).has("move") else free).append({"src": src, "rule": rule, "key": "%d:%d" % [src.object_id, i]})
	## (Until end of turn, target creature gains "If ~ would deal combat damage to a player, prevent that damage. ...")
	for handed in engine.layers.handed_statics(engine.state):
		var lent := handed[1] as Ability
		if not lent.static_spec.has("shield"):
			continue
		for rule2 in lent.static_spec["shield"] if lent.static_spec["shield"] is Array else [lent.static_spec["shield"]]:
			others.append({"src": handed[0], "rule": rule2, "key": "h%d:%d" % [(handed[0] as GameObject).object_id, others.size()]})
	for s in engine.state.prevention:
		if (s as Dictionary).has("shield"):
			others.append({"src": s["src"], "rule": s["shield"], "key": "s%d" % int(s["id"]), "made": s})
	return free + others


static func _covers(engine: RulesEngine, src: GameObject, rule: Dictionary, dealer: GameObject, target: GameObject, pid: int, amount: int, combat: bool) -> bool:
	if rule.has("combat") and bool(rule["combat"]) != combat:
		return false
	## ("you may have that damage dealt to you instead": the creatures they said)
	if rule.has("asks") and (target == null or int(engine.state.martyred.get(target.object_id, -1)) != int(rule["asks"])):
		return false
	if rule.has("at_most") and amount > int(rule["at_most"]) or rule.has("at_least") and amount < int(rule["at_least"]):
		return false
	if rule.has("spent") and int(rule["spent"]) != engine.state.damage_event:
		return false
	if rule.has("cond") and not engine.layers.condition_met(engine.state, src, rule["cond"]):
		return false
	## ("if a spell or ability that targets that creature would cause a source to deal damage to that creature")
	if bool(rule.get("aimed", false)) and (target == null or engine.state.acting.is_empty() or not (engine.state.acting.back() as StackEntry).targets.has(target.object_id)):
		return false
	## ("... by another creature if they share a color")
	if bool((rule["from"] as Dictionary).get("share_color", false)) and (dealer == null or target == null or dealer == target \
			or not Array(dealer.colors_now()).any(func(c: Variant) -> bool: return Array(target.colors_now()).has(c))):
		return false
	return DamageMods._to_ok(engine, src, rule["to"], target, pid) and DamageMods._from_ok(engine, src, rule["from"], dealer)


static func _how_much(engine: RulesEngine, src: GameObject, rule: Dictionary, amount: int) -> int:
	var n: Variant = rule.get("n")
	if n == null:
		return amount
	if n is Dictionary and (n as Dictionary).has("half"):
		return int(ceilf(amount / 2.0)) if str(n["half"]) == "up" else amount / 2
	if n is Dictionary and (n as Dictionary).has("but"):
		return amount - int(n["but"])
	return engine.amount_now(src, n) if n is Dictionary else int(n)


## A shield for "the next 3 damage" gets smaller, one for "the next time" is over after this damage event.
static func _spend(engine: RulesEngine, rule: Dictionary, stops: int) -> void:
	if bool(rule.get("once", false)):
		rule["spent"] = engine.state.damage_event
	elif rule.has("left"):
		rule["left"] = int(rule["left"]) - stops
		rule["n"] = rule["left"]


## Who is dealt it instead: [object, player], or null when that one is gone or can't be dealt damage (CR 614.9).
static func _new_home(engine: RulesEngine, src: GameObject, rule: Dictionary, dealer: GameObject) -> Variant:
	var to: Dictionary = rule["move"]
	if to.has("pid") or str(to.get("player", "")) == "YOU" or to.has("source") or to.has("owner"):
		var p := int(to.get("pid", src.controller_id))
		if to.has("source"):
			p = dealer.controller_id if dealer != null else -1
		if to.has("owner"):
			p = src.owner_id
		return [null, p] if p >= 0 and p < engine.state.players.size() and not engine.state.players[p].lost else null
	var oid := int(to.get("oid", 0))
	if bool(to.get("self", false)):
		oid = src.object_id
	elif bool(to.get("host", false)):
		oid = src.attached_to
	elif bool(to.get("dealer", false)):
		oid = dealer.object_id if dealer != null else 0
	var o: GameObject = engine.state.objects.get(oid)
	if o == null or o.zone != EngineEnums.ZoneId.BATTLEFIELD or o.phased_out or not (engine.is_creature_now(o) or engine.is_planeswalker_now(o)):
		return null
	if bool(to.get("host_controller", false)):
		return [null, o.controller_id]
	return [o, -1]


static func _deal(engine: RulesEngine, dealer: GameObject, where: Array, amount: int, combat: bool) -> void:
	if dealer == null:
		return
	if where[0] != null:
		if combat:
			engine._combat_damage_to_object(dealer, where[0], amount)
		else:
			engine.damage_object(dealer, where[0], amount)
	elif combat:
		engine._combat_damage_to_player(dealer, int(where[1]), amount)
	else:
		var by := StackEntry.new()
		by.stack_id = -1
		by.kind = StackEntry.Kind.TRIGGERED
		by.source_id = dealer.object_id
		by.controller_id = dealer.controller_id
		engine.executor._damage_player(engine, by, int(where[1]), amount)


# --- What comes with it ----------------------------------------------------------------------------------

static func _then(engine: RulesEngine, hit: Dictionary, dealer: GameObject, target: GameObject, pid: int, amount: int) -> void:
	var i := 0
	for t in (hit["rule"] as Dictionary).get("then", []):
		i += 1
		if amount <= 0 and not bool((t as Dictionary).get("sure", false)):
			continue
		if (t as Dictionary).has("from") and not DamageMods._from_ok(engine, hit["src"], t["from"], dealer):
			continue
		## (all the damage dealt at the same time counts together: it's one event)
		var key := "%s:%d:%d:%d" % [hit["key"], i, target.object_id if target != null else -1 - pid,
			(dealer.controller_id if dealer != null else -1) if JSON.stringify(t).contains("DAMAGE_SOURCE_CONTROLLER") else -9]
		var waiting: Array = engine.state.after_damage
		var same := waiting.filter(func(w: Dictionary) -> bool: return str(w["key"]) == key)
		if not same.is_empty():
			same[0]["ctx"]["amount"] = int(same[0]["ctx"]["amount"]) + amount
			continue
		waiting.append({"key": key, "src": hit["src"], "made": hit.get("made", {}), "then": t, "ctx": {"amount": amount,
			"source_controller": dealer.controller_id if dealer != null else -1, "damage_source": dealer.object_id if dealer != null else 0,
			"object_id": target.object_id if target != null else 0, "player_id": pid, "defender": pid}})


## Right after the damage was dealt (or would have been): what the shields that stopped it do.
static func flush(engine: RulesEngine) -> void:
	var st := engine.state
	if st.after_damage.is_empty() or st.holding_damage > 0:
		return
	var now := st.after_damage
	st.after_damage = []
	var event := st.damage_event
	for w in now:
		var src: GameObject = w["src"]
		var then: Dictionary = w["then"]
		var made: Dictionary = w["made"]
		if then.has("ability"):
			var loader := IrLoader.new()
			var abs_made: Array = loader.from_dict({"abilities": [then["ability"]]})
			if loader.errors.is_empty() and not abs_made.is_empty() and engine.triggers != null:
				engine.triggers._put_trigger(engine, src, abs_made[0] as Ability, w["ctx"])
			continue
		var entry := StackEntry.new()
		entry.stack_id = -1
		entry.kind = StackEntry.Kind.TRIGGERED
		entry.source_id = src.object_id
		entry.controller_id = int(made.get("controller", src.controller_id))
		entry.ctx = (w["ctx"] as Dictionary).duplicate()
		entry.targets = (made.get("targets", []) as Array).duplicate()
		entry.ctx["targets_checked"] = true
		## (a spell's shield outlives the spell: a stand-in is the source of what it does, as for copies)
		if made.get("def") is CardDefinition and not st.objects.has(src.object_id):
			entry.kind = StackEntry.Kind.SPELL
			entry.object_id = src.object_id
			entry.ctx["copy"] = true
			entry.ctx["copy_def"] = made["def"]
		for fx in then["effects"]:
			var one := AbilityEffect.new()
			one.kind = StringName(str(fx["kind"]))
			one.params = (fx.get("params", {}) as Dictionary).duplicate(true)
			entry.effects.append(one)
		engine.executor.resolve(engine, entry)
	## (the damage this came with may not all be dealt yet: "the next time" still covers the rest of it)
	st.damage_event = event


## "until end of turn" shields end, the longer ones stay for as long as they say.
static func new_turn(engine: RulesEngine) -> void:
	engine.state.prevention = engine.state.prevention.filter(func(s: Dictionary) -> bool:
		if not s.has("shield") or str(s.get("until", "TURN")) == "TURN" or str(s.get("until", "")) == "COMBAT":
			return false
		return str(s["until"]) != "YOUR_NEXT_TURN" or int(s["controller"]) != engine.state.active_player_id)


static func combat_over(engine: RulesEngine) -> void:
	engine.state.prevention = engine.state.prevention.filter(func(s: Dictionary) -> bool: return str(s.get("until", "")) != "COMBAT")


## Drops what is used up, and what lasted only while something stayed on the battlefield.
static func tidy(engine: RulesEngine) -> void:
	if engine.state.prevention.is_empty():
		return
	engine.state.prevention = engine.state.prevention.filter(func(s: Dictionary) -> bool:
		if not s.has("shield"):
			return true
		var rule: Dictionary = s["shield"]
		if rule.has("spent") and int(rule["spent"]) != engine.state.damage_event or rule.has("left") and int(rule["left"]) <= 0:
			return false
		if s.has("while"):
			var o: GameObject = engine.state.objects.get(int(s["while"]))
			return o != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD
		return true)


# --- Effect SHIELD ----------------------------------------------------------------------------------------

## Makes shields: {from, to, combat, n, once, move, instead, then, until: COMBAT | YOUR_NEXT_TURN | WHILE_SELF, each: one for each of `to`,
## divide: n divided as you choose}. Sides may name a target slot (`target`), "a source of your choice" (from.pick with a query `q`), "sources of
## the color of your choice" (from.color_pick), "that creature" (`it`).
static func make(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	tidy(engine)
	var p: Dictionary = fx.params
	var rule := {"from": {}, "to": {}}
	for k in ["combat", "instead", "once", "at_most", "at_least", "aimed", "passes"]:
		if p.has(k):
			rule[k] = p[k]
	if p.has("then"):
		rule["then"] = (p["then"] as Array).duplicate(true)
	var n := -1
	if p.has("n"):
		if p["n"] is Dictionary and ((p["n"] as Dictionary).has("half") or (p["n"] as Dictionary).has("but")):
			rule["n"] = p["n"]
		else:
			n = ex._value(engine, entry, source, p["n"])
			if n <= 0:
				return
	var from: Variant = _side(ex, engine, entry, source, p.get("from", {}), true)
	if from is String:
		return
	if from == null:
		return
	rule["from"] = from
	if p.has("move"):
		var home: Variant = _side(ex, engine, entry, source, p["move"], false)
		if not (home is Dictionary):
			return
		rule["move"] = home
	if bool(p.get("divide", false)):
		var parts: Variant = _divided(ex, engine, entry, n)
		if parts is Dictionary:
			for id in parts:
				_add(engine, entry, source, p, rule, _one(int(id)), int(parts[id]))
		return
	var to: Variant = _side(ex, engine, entry, source, p.get("to", {}), false)
	if not (to is Dictionary):
		return
	if not bool(p.get("each", false)):
		_add(engine, entry, source, p, rule, to, n)
		return
	var ref: GameObject = source if source != null else ex._ref(entry, source)
	for pl in engine.state.players:
		if not pl.lost and DamageMods._to_ok(engine, ref, to, null, pl.player_id):
			_add(engine, entry, source, p, rule, {"pid": pl.player_id}, n)
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		if DamageMods._to_ok(engine, ref, to, engine.state.objects.get(oid), -1):
			_add(engine, entry, source, p, rule, {"oid": int(oid)}, n)


static func _one(id: int) -> Dictionary:
	var who := TargetingManager.decode_player(id)
	return {"pid": who} if who >= 0 else {"oid": id}


static func _add(engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, rule: Dictionary, to: Dictionary, n: int) -> void:
	var one := rule.duplicate(true)
	one["to"] = to
	if n > 0:
		one["n"] = n
		one["left"] = n
	var src := source
	if src == null:
		src = GameObject.new()
		src.object_id = entry.source_id
		src.game = weakref(engine.state)
	## (its queries look from whoever made it, whatever happens to the card)
	var from_here := GameObject.new()
	for sp in src.get_property_list():
		if int(sp.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE and str(sp.name) != "game":
			from_here.set(str(sp.name), src.get(str(sp.name)))
	from_here.controller_id = entry.controller_id
	from_here.game = weakref(engine.state)
	engine.state.shield_ids += 1
	var made := {"id": engine.state.shield_ids, "shield": one, "src": from_here, "controller": entry.controller_id, "targets": entry.targets.duplicate(),
		"def": src.definition, "until": str(p.get("until", "TURN"))}
	if made["until"] == "WHILE_SELF":
		if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
			return
		made["while"] = source.object_id
	engine.state.prevention.append(made)


## A side with everything only this resolution knows filled in. Null: nothing to protect (the target is gone); "wait": a question is open.
static func _side(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, side: Dictionary, dealing: bool) -> Variant:
	if side.has("any_of") or side.has("any"):
		var key := "any_of" if side.has("any_of") else "any"
		var parts: Array = []
		for s in side[key]:
			var one: Variant = _side(ex, engine, entry, source, s, dealing)
			if one is String:
				return one
			if one != null:
				parts.append(one)
		return {key: parts} if not parts.is_empty() else null
	if side.has("target"):
		var slot := int(side["target"])
		if slot < 0 or slot >= entry.targets.size() or int(entry.targets[slot]) == TargetingManager.NO_TARGET:
			return null
		var got := _one(int(entry.targets[slot]))
		## "... is dealt to its controller instead", "that spell's controller"
		if bool(side.get("controller", false)):
			var o: GameObject = engine.state.objects.get(int(entry.targets[slot]))
			return {"pid": o.controller_id} if o != null else null
		if bool(side.get("not", false)):
			return {"q": _fixed(ex, entry, {"type": "creature"}), "not_oid": int(got.get("oid", 0))}
		return got
	if side.has("it"):
		var it := int(entry.ctx.get("object_id", 0))
		return {"oid": it} if it != 0 else null
	if bool(side.get("self", false)):
		return {"oid": entry.source_id}
	if bool(side.get("host", false)):
		return {"oid": source.attached_to} if source != null and source.attached_to != 0 else null
	if str(side.get("player", "")) == "YOU":
		return {"pid": entry.controller_id}
	if bool(side.get("owner", false)):
		return {"pid": source.owner_id} if source != null else null
	if bool(side.get("pick", false)):
		return _picked_source(ex, engine, entry, source, side)
	if bool(side.get("color_pick", false)):
		return _picked_color(ex, engine, entry, side)
	var out := side.duplicate(true)
	for q in ["q", "object"]:
		if out.get(q) is Dictionary:
			var fixed: Dictionary = _fixed(ex, entry, out[q])
			if fixed.is_empty() and not (out[q] as Dictionary).is_empty():
				return null
			out[q] = fixed
	return out


static func _fixed(ex: AbilityExecutor, entry: StackEntry, q: Dictionary) -> Dictionary:
	return ex._shield_query(entry, q) if q.has("controller") else q


## "A source of your choice" (CR 609.7): a permanent, a spell, or the source of an ability on the stack.
static func _picked_source(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, side: Dictionary) -> Variant:
	var pid := entry.controller_id
	var ref: GameObject = source if source != null else ex._ref(entry, source)
	var ids: Array = []
	for se in (engine.state.stack as MagicStack).entries:
		if (se as StackEntry).stack_id != entry.stack_id:
			ids.append((se as StackEntry).object_id if (se as StackEntry).kind == StackEntry.Kind.SPELL else (se as StackEntry).source_id)
	ids.reverse()
	ids.append_array((engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) as Zone).object_ids)
	var options: Array = []
	var seen: Array = []
	var best := 0
	var worst := -1
	for raw in ids:
		var oid := int(raw)
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or seen.has(oid) or not (o.definition is CardDefinition):
			continue
		if side.get("q") is Dictionary and not engine._combat_q(o, ref, side["q"].duplicate() if not (side["q"] as Dictionary).has("paid_hue") else {}):
			continue
		## ("a source of your choice that shares a color with the mana spent on this activation cost")
		if side.get("q") is Dictionary and (side["q"] as Dictionary).has("paid_hue") and not Array(o.colors_now()).any(func(c: Variant) -> bool: return (entry.ctx.get("act_hues", []) as Array).has(str(c))):
			continue
		seen.append(oid)
		options.append(ex._card_option(engine, oid))
		var danger := 0
		if (o.controller_id == pid) != bool(side.get("mine", false)):
			danger = -1
		elif o.zone == EngineEnums.ZoneId.STACK:
			danger = 50
		elif engine.is_creature_now(o):
			var attacks := state_attacks(engine, oid)
			danger = engine.power_of(o) + (20 if attacks else 0)
		if danger > worst:
			worst = danger
			best = oid
	if options.is_empty():
		return null
	var ans := ex._ask(engine, entry, pid, "shield_source_%d" % entry.cursor, "Choose a source of damage: a permanent or a spell.", options)
	if ans.s == "paused":
		return "wait"
	return {"oid": int(ans.value) if ans.s == "picked" else best}


static func state_attacks(engine: RulesEngine, oid: int) -> bool:
	return engine.state.combat is CombatState and (engine.state.combat as CombatState).attacker_ids.has(oid)


static func _picked_color(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, side: Dictionary) -> Variant:
	var options: Array = []
	var count := {}
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o != null and o.controller_id != entry.controller_id:
			for c in o.colors_now():
				count[c] = int(count.get(c, 0)) + (3 if state_attacks(engine, int(oid)) else 1)
	var best := "R"
	for c2 in ["W", "U", "B", "R", "G"]:
		options.append({"value": c2, "label": {"W": "White", "U": "Blue", "B": "Black", "R": "Red", "G": "Green"}[c2]})
		if int(count.get(c2, 0)) > int(count.get(best, 0)):
			best = c2
	var ans := ex._ask(engine, entry, entry.controller_id, "shield_color_%d" % entry.cursor, "Choose a color: damage from sources of that color is prevented.", options)
	if ans.s == "paused":
		return "wait"
	var q: Dictionary = _fixed(ex, entry, (side.get("q", {}) as Dictionary).duplicate(true))
	q["color"] = str(ans.value) if ans.s == "picked" else best
	return {"q": q}


## "divided as you choose": {player or permanent: how much}. A bot looks after itself first.
static func _divided(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, n: int) -> Variant:
	var pid := entry.controller_id
	var mine: Array = []
	var theirs: Array = []
	var open := engine.targeting.legal_ids(engine, {"kind": "ANY_TARGET"}, entry.object_id if entry.kind == StackEntry.Kind.SPELL else entry.source_id)
	for pl in engine.state.players:
		if not pl.lost and open.has(TargetingManager.encode_player(pl.player_id)):
			(mine if pl.player_id == pid else theirs).append({"value": TargetingManager.encode_player(pl.player_id), "label": "You" if pl.player_id == pid else str(pl.name),
				"detail": "%d life" % pl.life, "lethal": 0, "player": true})
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or not (engine.is_creature_now(o) or engine.is_planeswalker_now(o)) or not open.has(int(oid)):
			continue
		(mine if o.controller_id == pid else theirs).append({"value": int(oid), "label": ex._name_of(engine, int(oid)), "lethal": 0,
			"detail": "%d/%d" % [engine.power_of(o), engine.toughness_of(o)]})
	if mine.is_empty() and theirs.is_empty():
		return null
	var auto := {int((mine + theirs)[0]["value"]): n}
	var ans := ex._ask_distribution(engine, entry, pid, "shield_%d" % entry.cursor, "Divide the prevention of %d damage." % n, n, mine + theirs, 0, auto)
	if ans.s == "paused":
		return null
	return ans.value if ans.s == "picked" else auto
