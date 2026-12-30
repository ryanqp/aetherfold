extends RefCounted
## Effects NookWords writes:
##   MOVE_SELF {to}, MOVE_CARD {target, to}     ~ from the graveyard / a targeted card, wherever it is, to that zone
##   FLIP_EACH {query, lose}                    a coin for each such permanent; `lose` DESTROY: the ones that come up tails
##   SEATS_NAME {what: TYPE or COLOR, yard}     every player names one, in turn order (AbilityExecutor.settled_query reads them back)
##   FREE_COMMANDER {}                          cast your commander from the command zone without paying its mana cost
##   HURRY {n}                                  n time counters off a suspended card you own
##   FOE_SPLITS {who}                           they exile one of the top two cards of your graveyard, the other goes to your hand
##   BACK_EITHER_WAY {}                         ~ from your graveyard to the battlefield, face up or face down
##   ONE_FROM_EVENT {to, may, link}                one of the cards the event is about, onto the battlefield or into exile
##   WALKS {target}                             landwalk for every land type of the land the cost used
##   RE_ATTACK {target}                         what that attacking creature attacks is chosen anew
##   JOIN_BLOCK {partner | target}              what was just created is blocking that attacker (CR 509.4)
##   FOES_IN_BLOCK {n}                          the creature of the event deals n damage to each creature that was blocking it
##   MATE_TOO {target, power, toughness}        the creature that target is paired with (soulbond) gets that too
##   OPEN_TO {target}                           until end of turn that player may target ~ in spite of its shroud
##   GIVER_GONE {obj, draw}                     the Aura that gave this ability is sacrificed by its controller, who draws
##   GIVER_HOPS {obj, query}                    that Aura moves to another such permanent of the ability's controller
##   DUST {}, INCITE {}, MANIFEST_YARD {target, query}, SET_BASE {stat, n}, GROW_SPELL {name, n}
## No class_name: preload it (HemEffects.NookEffects).

const KINDS := ["MOVE_SELF", "MOVE_CARD", "FLIP_EACH", "SEATS_NAME", "FREE_COMMANDER", "HURRY", "FOE_SPLITS", "BACK_EITHER_WAY", "ONE_FROM_EVENT", "WALKS",
	"MATE_TOO", "OPEN_TO", "GIVER_GONE", "GIVER_HOPS", "RE_ATTACK", "JOIN_BLOCK", "FOES_IN_BLOCK", "DUST", "INCITE", "MANIFEST_YARD", "SET_BASE", "GROW_SPELL"]
const BrimEffects = preload("res://engine/abilities/brim_effects.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const EX := EngineEnums.ZoneId.EXILE


static func handles(kind: String) -> bool:
	return kind in KINDS or BrimEffects.handles(kind)


static func _aim(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> GameObject:
	var slot := int(fx.params.get("target", 0))
	return engine.state.objects.get(int(entry.targets[slot])) if slot < entry.targets.size() else null


static func _does(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, kind: String, params: Dictionary) -> void:
	var fx := AbilityEffect.new()
	fx.kind = StringName(kind)
	fx.params = params
	ex._apply(engine, entry, source, fx)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if BrimEffects.handles(str(fx.kind)):
		BrimEffects.apply(ex, engine, entry, source, fx)
		return
	var pid := entry.controller_id
	var st := engine.state
	match str(fx.kind):
		"MOVE_SELF":
			if source != null and source.zone == GY:
				st.zones.move(source.object_id, Query._zone_id(str(fx.params["to"])), source.owner_id)
		"MOVE_CARD":
			var card: GameObject = _aim(engine, entry, fx) if not bool(fx.params.get("trigger_object", false)) else st.objects.get(int(entry.ctx.get("object_id", 0)))
			if card != null and card.zone in [GY, EX]:
				st.zones.move(card.object_id, Query._zone_id(str(fx.params["to"])), card.owner_id)
		"FLIP_EACH":
			for o in ex._each(engine, entry, source, fx.params["query"]):
				var heads := engine.flip_coin(pid)
				RulesEngine.Events.tell(engine, "EV_COIN", {"player": pid, "is": {"won": heads}})
				ex._note(engine, pid, "%s: %s." % [ex._name_of(engine, (o as GameObject).object_id), "heads" if heads else "tails"])
				if not heads and str(fx.params.get("lose", "")) == "DESTROY":
					engine.destroy_permanent(o, false)
				if heads and str(fx.params.get("win", "")) == "NO_COMBAT_DAMAGE":
					_does(ex, engine, entry, source, "PREVENT", {"to": "FROM_QUERY", "query": {"ids": [(o as GameObject).object_id]}, "combat_only": true})
			engine.sba.check(engine)
		"SEATS_NAME":
			_seats_name(ex, engine, entry, source, fx)
		"FREE_COMMANDER":
			var own: Array = []
			for id in st.zones.get_zone(EngineEnums.ZoneId.COMMAND, pid).object_ids:
				var c: GameObject = st.objects.get(int(id))
				if c != null and c.is_commander and c.owner_id == pid:
					own.append(c)
			if own.is_empty():
				return
			var which := ex._ask(engine, entry, pid, "free_cmd_%d" % entry.cursor, "Cast your commander without paying its mana cost?",
				own.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)), true)
			if which.s == "paused" or which.s == "declined":
				return
			## (what it costs more for earlier casts is still paid: CR 903.8, 118.9d)
			engine.kw.cast_now(pid, int(which.value) if which.s == "picked" else (own[0] as GameObject).object_id, {"free": true, "auto_pay": true}, true)
		"HURRY":
			var waiting: Array = []
			for id in st.zones.get_zone(EX, pid).object_ids:
				var w: GameObject = st.objects.get(int(id))
				if w != null and w.cast_mode == "suspend" and int(w.counters.get("time", 0)) > 0:
					waiting.append(w)
			var n := ex._value(engine, entry, source, fx.params["n"])
			if waiting.is_empty() or n <= 0:
				return
			var hurried := ex._ask(engine, entry, pid, "hurry_%d" % entry.cursor, "Remove %d time counter%s from which suspended card?" % [n, "" if n == 1 else "s"],
				waiting.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)))
			if hurried.s == "paused":
				return
			waiting.sort_custom(func(a: GameObject, b: GameObject) -> bool: return int(a.counters["time"]) < int(b.counters["time"]))
			AbilityExecutor.SpareEffects.tick(ex, engine, st.objects.get(int(hurried.value)) if hurried.s == "picked" else waiting[0], -n)
		"FOE_SPLITS":
			_foe_splits(ex, engine, entry, fx)
		"BACK_EITHER_WAY":
			if source == null or source.zone != GY:
				return
			var how := ex._ask(engine, entry, pid, "either_way_%d" % entry.cursor, "Return %s face up or face down?" % ex._name_of(engine, source.object_id),
				[{"value": "UP", "label": "Face up"}, {"value": "DOWN", "label": "Face down (a 2/2)"}])
			if how.s == "paused":
				return
			if how.s == "picked" and str(how.value) == "DOWN":
				_face_down(engine, source.object_id, pid, "morph")
			else:
				st.zones.move(source.object_id, BF, pid)
			engine.sba.check(engine)
		"ONE_FROM_EVENT":
			_one_of_them(ex, engine, entry, source, fx)
		"WALKS":
			var on := _aim(engine, entry, fx)
			if on == null or on.zone != BF:
				return
			var words := " ".join(PackedStringArray((entry.ctx.get("paid_types", source.marks.get("paid_types", []) if source != null else []) as Array).map(func(t: Variant) -> String: return str(t))))
			var walks: Array = []
			for kind in ["Plains", "Island", "Swamp", "Mountain", "Forest"] + OracleIr.HemWords.NookWords.ODD_LANDS:
				if words.contains(kind):
					walks.append(kind + "walk")
			if not walks.is_empty():
				_does(ex, engine, entry, source, "PUMP", {"target": int(fx.params["target"]), "power": 0, "toughness": 0, "keywords": walks, "duration": "END_OF_TURN"})
		"RE_ATTACK":
			_re_attack(ex, engine, entry, fx)
		"MATE_TOO":
			var pair := _aim(engine, entry, fx)
			var mate: GameObject = st.objects.get(pair.paired_with) if pair != null and pair.zone == BF and pair.paired_with != 0 else null
			if mate != null and mate.zone == BF:
				_does(ex, engine, entry, source, "PUMP", {"obj": mate.object_id, "power": int(fx.params["power"]), "toughness": int(fx.params["toughness"]), "keywords": [], "duration": "END_OF_TURN"})
		"OPEN_TO":
			if source != null and source.zone == BF:
				source.marks["open_to"] = [st.turn_number, TargetingManager.decode_player(int(entry.targets[int(fx.params["target"])]))]
		"GIVER_GONE":
			var giver: GameObject = st.objects.get(int(fx.params["obj"]))
			if giver != null and giver.zone == BF:
				var its := giver.controller_id
				if st.zones.gave_up(giver.object_id):
					for _i in int(fx.params["draw"]):
						engine.draw_card(its)
		"GIVER_HOPS":
			var aura: GameObject = st.objects.get(int(fx.params["obj"]))
			if aura == null or aura.zone != BF:
				return
			var hosts: Array = ex._each(engine, entry, source, fx.params["query"]).filter(func(o: GameObject) -> bool: return o != aura and engine.attachment_ok(aura, o))
			if hosts.is_empty():
				return
			var hop := ex._ask(engine, entry, pid, "hop_%d" % entry.cursor, "Attach %s to which permanent?" % ex._name_of(engine, aura.object_id),
				hosts.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)))
			if hop.s == "paused":
				return
			hosts.sort_custom(func(a: GameObject, b: GameObject) -> bool: return RulesEngine.mana_value(a) < RulesEngine.mana_value(b))
			AbilityExecutor.AttachEffects.put_on(engine, aura, int(hop.value) if hop.s == "picked" else (hosts[0] as GameObject).object_id)
		"JOIN_BLOCK":
			var foe := int(entry.ctx.get("attacker_id", 0)) if bool(fx.params.get("partner", false)) else int(entry.targets[int(fx.params["target"])])
			var cs := st.combat as CombatState
			if cs == null or not cs.attacker_ids.has(foe):
				return
			for id in entry.ctx.get("created_ids", []):
				var joins: GameObject = st.objects.get(int(id))
				if joins == null or joins.zone != BF or not engine.is_creature_now(joins):
					continue
				var by: Array = cs.blockers.get_or_add(foe, [])
				by.erase(0)
				by.append(joins.object_id)
				st.blocks_this_turn.append({"attacker": st.objects[foe], "blocker": joins, "combat": cs.get_instance_id()})
		"FOES_IN_BLOCK":
			var struck := int(entry.ctx.get("object_id", 0))
			var hits: Array = st.blocks_this_turn.filter(func(b: Dictionary) -> bool: return (b["attacker"] as GameObject).object_id == struck)
			for b in hits:
				var foe_now: GameObject = st.objects.get((b["blocker"] as GameObject).object_id)
				if foe_now != null and foe_now.zone == BF:
					engine.damage_object(b["attacker"], foe_now, int(fx.params["n"]))
			engine.sba.check(engine)
		"DUST":
			var types := {}
			var paid_for := [entry.object_id, entry.source_id]
			for h in st.objects.values():
				if h is GameObject and paid_for.has(int((h as GameObject).marks.get("convoked_for", -1))) and (h as GameObject).zone == BF:
					for t in Query._subtype_words(engine.layers.type_words(st, h)):
						types[str(t)] = true
			var goes: Array = []
			for id in st.zones.get_zone(BF).object_ids:
				var o2: GameObject = st.objects.get(int(id))
				if o2 == null or o2.phased_out:
					continue
				var line := str(engine.layers.snapshot(st, o2).get("type_line", ""))
				var shares := types.keys().any(func(t: Variant) -> bool: return SubtypeDb.is_creature_type(str(t)) and engine.layers.has_subtype(st, o2, str(t)))
				if line.contains("Artifact") or line.contains("Enchantment") or (line.contains("Creature") and not shares):
					goes.append(o2)
			for g in goes:
				st.zones.move((g as GameObject).object_id, EX, (g as GameObject).owner_id)
		"INCITE":
			var plan: Array = []
			for p in st.players:
				if not p.lost:
					plan.append([p.player_id, ex._permanents_of(engine, p.player_id, "").filter(func(o: GameObject) -> bool: return engine.is_creature_now(o))])
			for row in plan:
				var many := (row[1] as Array).size()
				if many > 0:
					ex._damage_player(engine, entry, int(row[0]), many)
					for c2 in row[1]:
						engine.damage_object(source, c2, many)
			engine.sba.check(engine)
		"MANIFEST_YARD":
			var who := TargetingManager.decode_player(int(entry.targets[int(fx.params["target"])]))
			if who < 0:
				return
			var ids: Array = []
			for id in st.zones.get_zone(GY, who).object_ids.duplicate():
				var dead: GameObject = st.objects.get(int(id))
				if dead != null and Query._matches(dead, source if source != null else dead, fx.params["query"]):
					var piled: GameObject = st.zones.move(dead.object_id, EX, who)
					if piled != null:
						piled.face_down = true
						ids.append(piled.object_id)
			st.rng.shuffle(ids)
			for id in ids:
				(st.objects[int(id)] as GameObject).face_down = false
				_face_down(engine, int(id), pid, "manifest")
			engine.sba.check(engine)
		"SET_BASE":
			if source == null or source.zone != BF:
				return
			var to := ex._value(engine, entry, source, fx.params["n"])
			var snap := engine.layers.snapshot(st, source)
			var base := [int(snap.get("base_power", (source.definition as CardDefinition).power)), int(snap.get("base_toughness", (source.definition as CardDefinition).toughness))]
			base[0 if str(fx.params["stat"]) == "power" else 1] = to
			_does(ex, engine, entry, source, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": [], "base_pt": base, "duration": "PERMANENT"})
		"GROW_SPELL":
			var spell: GameObject = st.objects.get(int(entry.ctx.get("object_id", entry.source_id)))
			var grow := ex._value(engine, entry, source, fx.params["n"])
			if spell != null and spell.zone == EngineEnums.ZoneId.STACK and grow > 0:
				(spell.marks.get_or_add("enter_with", []) as Array).append({"name": str(fx.params["name"]), "n": grow})


static func value(_ex: AbilityExecutor, _engine: RulesEngine, _entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	if str(d.get("expr", "")) == "RETURNED_MV":
		return int(source.marks.get("returned_mv", 0)) if source != null else 0
	return BrimEffects.value(_ex, _engine, _entry, source, d)


static func _face_down(engine: RulesEngine, id: int, pid: int, mode: String) -> GameObject:
	engine.state.entering_face_down = true
	var moved: GameObject = engine.state.zones.move(id, BF, pid)
	engine.state.entering_face_down = false
	if moved != null:
		moved.face_down = true
		moved.cast_mode = mode
	return moved


static func _seats_name(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var said := {}
	var st := engine.state
	for k in st.players.size():
		var pid: int = (st.active_player_id + k) % st.players.size()
		if st.players[pid].lost:
			continue
		var options: Array = []
		var color := str(fx.params["what"]) == "COLOR"
		if color:
			options = [["W", "White"], ["U", "Blue"], ["B", "Black"], ["R", "Red"], ["G", "Green"]].map(func(c: Array) -> Dictionary: return {"value": c[0], "label": c[1]})
		else:
			options = ex._creature_types(engine, pid, source)
		var ans := ex._ask(engine, entry, pid, "seat_name_%d_%d" % [entry.cursor, pid], "Choose a %s." % ("color" if color else "creature type"), options)
		if ans.s == "paused":
			return
		said[pid] = str(ans.value) if ans.s == "picked" else (_best_color(engine, pid) if color else _best_type(engine, pid, bool(fx.params.get("yard", false)), options))
	entry.ctx["seat_words"] = said
	for p in said:
		ex._note(engine, int(p), "%s chooses %s." % [st.players[int(p)].name, {"W": "white", "U": "blue", "B": "black", "R": "red", "G": "green"}.get(said[p], said[p])])


## (left to itself: the type or color most of its own cards have)
static func _best_type(engine: RulesEngine, pid: int, yard: bool, options: Array) -> String:
	var n := {}
	for id in engine.state.zones.get_zone(GY if yard else BF, pid if yard else -1).object_ids:
		var o: GameObject = engine.state.objects.get(int(id))
		if o == null or (not yard and o.controller_id != pid):
			continue
		for t in Query._subtype_words(engine.layers.type_words(engine.state, o) if not yard else (o.definition as CardDefinition).type_line):
			if SubtypeDb.is_creature_type(str(t)):
				n[str(t)] = int(n.get(str(t), 0)) + 1
	var best := str(options[0]["value"]) if not options.is_empty() else "Human"
	for t in n:
		if int(n[t]) > int(n.get(best, 0)):
			best = str(t)
	return best


static func _best_color(engine: RulesEngine, pid: int) -> String:
	var n := {}
	for id in engine.state.zones.get_zone(BF).object_ids:
		var o: GameObject = engine.state.objects.get(int(id))
		if o != null and o.controller_id == pid and o.colors_now().size() == 1:
			var c := str(o.colors_now()[0])
			n[c] = int(n.get(c, 0)) + 1
	var best := "W"
	for c in n:
		if int(n[c]) > int(n.get(best, 0)):
			best = str(c)
	return best


static func _foe_splits(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var top: Array = engine.state.zones.get_zone(GY, pid).object_ids.slice(0, 2)
	var who: Array = ex._players_for(engine, entry, str(fx.params["who"]))
	if top.is_empty() or who.is_empty():
		return
	var ans := ex._ask(engine, entry, int(who[0]), "split_%d" % entry.cursor, "Which card is exiled? The other one goes to its owner's hand.",
		top.map(func(id: Variant) -> Dictionary: return ex._card_option(engine, int(id))))
	if ans.s == "paused":
		return
	var gone := int(ans.value) if ans.s == "picked" else int(top[0])
	if ans.s != "picked" and top.size() == 2 and RulesEngine.mana_value(engine.state.objects[int(top[1])]) > RulesEngine.mana_value(engine.state.objects[int(top[0])]):
		gone = int(top[1])
	engine.state.zones.move(gone, EX, pid)
	for id in top:
		if int(id) != gone:
			engine.state.zones.move(int(id), EngineEnums.ZoneId.HAND, pid)


static func _one_of_them(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var there: Array = []
	for id in entry.ctx.get("object_ids", [entry.ctx.get("object_id", 0)]):
		var o: GameObject = engine.state.objects.get(int(id))
		if o != null and o.zone == GY and not there.has(o):
			there.append(o)
	var link := str(fx.params["link"])
	entry.choices[link] = false
	entry.ctx["moved_one"] = 0
	if there.is_empty():
		return
	var ans := ex._ask(engine, entry, entry.controller_id, "one_of_%d" % entry.cursor, "Choose one of these cards%s." % (", or none" if bool(fx.params["may"]) else ""),
		there.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id)), bool(fx.params["may"]))
	if ans.s == "paused" or ans.s == "declined":
		return
	there.sort_custom(func(a: GameObject, b: GameObject) -> bool: return RulesEngine.mana_value(a) > RulesEngine.mana_value(b))
	var to := Query._zone_id(str(fx.params["to"]))
	var picked: GameObject = engine.state.objects.get(int(ans.value)) if ans.s == "picked" else there[0]
	var moved: GameObject = engine.state.zones.move(picked.object_id, to, entry.controller_id if to == BF else picked.owner_id)
	if moved != null:
		entry.choices[link] = true
		entry.ctx["moved_one"] = moved.object_id
	if source != null and to == BF:
		engine.sba.check(engine)


static func _re_attack(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var a := _aim(engine, entry, fx) if not bool(fx.params.get("self", false)) else engine.state.objects.get(entry.source_id) as GameObject
	var cs := engine.state.combat as CombatState
	if a == null or cs == null or not cs.attacker_ids.has(a.object_id):
		return
	var options: Array = []
	for p in engine.state.players:
		if engine._is_legal_defender(a.controller_id, p.player_id):
			options.append({"value": TargetingManager.encode_player(p.player_id), "label": p.name})
	## ("which player ~ is attacking")
	for id in RulesEngine.AttackTargets.open_to(engine, a.controller_id) if not bool(fx.params.get("seats", false)) else []:
		options.append(ex._card_option(engine, int(id)))
	if options.size() < 2:
		return
	var ans := ex._ask(engine, entry, entry.controller_id, "re_attack_%d" % entry.cursor, "%s attacks who or what?" % ex._name_of(engine, a.object_id), options, true)
	if ans.s != "picked":
		return
	var to := int(ans.value)
	var at := TargetingManager.decode_player(to)
	cs.attacked.erase(a.object_id)
	if at < 0:
		cs.attacked[a.object_id] = to
		at = RulesEngine.AttackTargets.defended_by(engine, engine.state.objects[to])
	cs.defenders[a.object_id] = at


## `pid` airbends, earthbends, firebends or waterbends (`way`: AIRBENDS ...).
static func bent(engine: RulesEngine, pid: int, way: String) -> void:
	if pid < 0 or pid >= engine.state.players.size():
		return
	engine.state.players[pid].turn_facts["did " + way] = 1
	if engine.triggers != null:
		engine.triggers.fire_player_event(engine, way, pid)


## "If a permanent with a wind counter on it would untap during its controller's untap step, remove all wind counters from it instead." True when
## it stays tapped.
static func untap_fee(st: GameState, o: GameObject) -> bool:
	for pair in OracleIr.RuleWords.standing(st, "untap_fee"):
		var fee: Dictionary = pair[1]["untap_fee"]
		var left := int(o.counters.get(str(fee["counter"]), 0))
		if not Query._matches(o, pair[0], fee["query"]):
			continue
		## (an ability the enchanted creature was given: gone with its others)
		if (fee["query"] as Dictionary).has("is_host") and st.layers.loses_abilities(st, o):
			continue
		if bool(fee.get("then", false)):
			if left <= 0:
				return true
			KeywordEffects._counters(o, str(fee["counter"]), -1)
		elif left > 0:
			KeywordEffects._counters(o, str(fee["counter"]), -left)
			return true
	return false
