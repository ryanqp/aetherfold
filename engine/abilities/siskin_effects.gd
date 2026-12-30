extends "res://engine/abilities/doing.gd"
## Carries out what LinnetRows (engine/cards/) says about the battlefield and combat. Effect kinds:
##   OUTFIT {query}          one of the Equipment that just came may go onto a creature of yours like that
##   BOUT {note}             notes the creature that just came, or lets the two noted ones fight each other
##   ECHO_TWIN {spec}        that token, tapped and attacking, with token copies of what is attached to ~ attached to it
##   UNPACKED {back}         when the token just made leaves the battlefield, what ~'s cost exiled returns tapped, but not ~
##   EAGLES {spec}           the targets return to their owners' hands, for as many tokens at the beginning of the next upkeep
##   FAN_OUT {query, seats, most}   copies of the spell the trigger is about for things of other opponents it could target
##   CHILL                   each target's controller pays {2}, pays {1} (no combat damage to or from it), or has it destroyed at end of combat
##   REBIRTH {target}        what that Wall blocked this turn is destroyed, a creature card coming from the graveyard of whoever attacked with it
##   LAND_HITS {by, to, n}   damage of target `by` to the target `to` of the ability this came from
##   VITRIOL                 artifacts, enchantments and nonbasic lands are sacrificed, basic lands found for the lands
##   HEIRLOOMS {target}      the Auras and Equipment of the creature that died go onto that one
##   ASPECTS {words}         each other creature of yours is +1/+1 bigger for each of those keywords it has;  KEYSTONES {words}: counters of those in your graveyard
##   SHARED_LOSS {life}      each opponent sacrifices something of a card type of what you sacrificed, or loses life for a card of yours
##   SEEING {target, name}   that player lets you draw, or you mill and they lose life
##   CHAOS {how, rest}       the targets go, and the next card of a card type of theirs comes off their controllers' libraries
##   PINCH {target, hurt, free}   ~ holds that creature down for as long as it stays tapped
##   COFFIN {target, open}   that creature and its Auras are away for as long as ~ stays tapped
##   NEXT_WEARER {giver}     ~ is destroyed, the next creature of your library wears that Aura
##   PARALYZE {name}         what fought ~ is tapped with that counter on it, and stays so for as long as it has it
##   SISTER {target}         a permanent of the same card type is sacrificed for that card
##   PRESS_GANG              you take a creature of the player it's about into your attack
##   HIPPO                   the defending player's lands are drained for {C} in your next main phase
##   FELLOWSHIP {of}         each vote for that gives you a creature of the voter's
##   LEAVE_IT {target}       its controller exiles that, or you find a land
##   RUNE {target}           what that creature damages this turn can't be regenerated and goes to exile, ~ is sacrificed when it leaves
##   CEREMONY                each opponent chooses what both of you get
##   EVEN_OUT {n}            everybody has that many lands in the end, or finds them
##   RIVER                   a left and a right bank for blockers
##   TRANSMUTE               an artifact for another one of your library
##   WHISTLE {target}        that creature attacks or is destroyed, unless its mana value is paid
##   LEND_CREW {target, n}   it has crew n this turn
##   MOON                    odd or even: red creatures and Mountains
##   MAGGOT                  ~ comes back on a creature its host's controller chooses, or as an enchantment that hurts them
##   CROSS_BLOCKS {a, b}     two attackers trade what is blocking them
##   ORACLE {target, left}   that player chooses who attacks in their next turn
##   HUBRIS                  ~ becomes a copy of a creature card exiled with it, with a +1/+1 counter for each
##   BACK_AT                 damage just prevented is dealt back to the creature it came from, or to its source's controller
## `spells_of` and `exile_spell`: what the cost "Exile a spell you control" (ability_costs.gd) is paid with.
## No class_name: preload it (LinnetEffects.SiskinEffects).

const DipperEffects := preload("res://engine/abilities/dipper_effects.gd")
const STACK := EngineEnums.ZoneId.STACK
const Banks := "banks"

const KINDS := ["OUTFIT", "BOUT", "ECHO_TWIN", "UNPACKED", "EAGLES", "FAN_OUT", "CHILL", "REBIRTH", "LAND_HITS", "VITRIOL", "HEIRLOOMS", "ASPECTS", "KEYSTONES", "SHARED_LOSS", "SEEING", "CHAOS",
	"PINCH", "COFFIN", "NEXT_WEARER", "PARALYZE", "SISTER", "PRESS_GANG", "HIPPO", "FELLOWSHIP", "LEAVE_IT", "RUNE", "CEREMONY", "EVEN_OUT", "RIVER", "TRANSMUTE", "WHISTLE", "LEND_CREW",
	"MOON", "MAGGOT", "CROSS_BLOCKS", "ORACLE", "HUBRIS", "BACK_AT"]


static func handles(kind: String) -> bool:
	return kind in KINDS or DipperEffects.handles(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if DipperEffects.handles(str(fx.kind)):
		DipperEffects.apply(ex, engine, entry, source, fx)
		return
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	var key := "%s_%d" % [str(fx.kind).to_lower(), entry.cursor]
	match str(fx.kind):
		"OUTFIT":
			var gear := (entry.ctx.get("landed_ids", []) as Array).map(func(i: Variant) -> GameObject: return st.objects.get(int(i))).filter(
				func(o: Variant) -> bool: return o != null and (o as GameObject).zone == BF and _like(o, source, {"subtype": "Equipment"}))
			var wearers := _by_worth(engine, _of(engine, pid).filter(func(o: GameObject) -> bool: return engine.is_creature_now(o) and _like(o, source, p["query"])), true)
			if gear.is_empty() or wearers.is_empty():
				return
			var item: Variant = _pick(ex, engine, entry, pid, key, "Attach which Equipment to one of your creatures?", _by_worth(engine, gear, true), true)
			if not (item is GameObject):
				return
			var on: Variant = _pick(ex, engine, entry, pid, key + "_on", "Attach it to which creature?", wearers, false)
			if on is GameObject:
				AbilityExecutor.AttachEffects.put_on(engine, item, (on as GameObject).object_id)
		"BOUT":
			var two: Array = entry.ctx.get_or_add("bout", [])
			if p.has("note"):
				two.append(int(entry.ctx.get("last_moved", 0)))
			elif two.size() == 2:
				_do(ex, engine, entry, source, "FIGHT", {"a": "ID_%d" % int(two[0]), "b": "ID_%d" % int(two[1])})
		"ECHO_TWIN":
			var spec: Dictionary = (p["spec"] as Dictionary).duplicate(true)
			spec["name"] = "%s Twin" % (source.definition as CardDefinition).name.get_slice(",", 0) if source != null and source.definition is CardDefinition else "Twin"
			var worn := _bf(engine).filter(func(o: GameObject) -> bool: return source != null and source.zone == BF and o.attached_to == source.object_id and _like(o, o, {"any": [{"subtype": "Aura"}, {"subtype": "Equipment"}]}))
			_do(ex, engine, entry, source, "CREATE_TOKEN", {"count": 1, "tapped": true, "attacking": true, "spec": spec})
			var twin: GameObject = st.objects.get(int(entry.ctx.get("last_created", 0)))
			for o in worn:
				if twin != null and twin.zone == BF:
					_do(ex, engine, entry, source, "CREATE_TOKEN", {"count": 1, "tapped": false, "copy_of": "ID_%d" % (o as GameObject).object_id, "attach_to": {"obj": twin.object_id}})
		"UNPACKED":
			if p.has("back"):
				for id in p["back"]:
					var card: GameObject = st.objects.get(int(id))
					if card != null and card.zone == EX:
						var here: GameObject = st.zones.move(card.object_id, BF, card.owner_id)
						if here != null and here.zone == BF:
							here.tapped = true
				return
			var parts := _exiled(engine, entry, true).filter(func(o: GameObject) -> bool: return o.linked_from != entry.source_id)
			for tid in entry.ctx.get("created_ids", []):
				_when_gone(engine, entry, "GONE", int(tid), [["UNPACKED", {"back": _ids(parts)}]])
		"EAGLES":
			var home := 0
			for t in entry.targets:
				var bird: GameObject = st.objects.get(int(t))
				if bird == null or bird.zone != BF:
					continue
				st.zones.move(bird.object_id, HAND, bird.owner_id)
				if not _here(engine, bird.object_id):
					home += 1
			if home > 0:
				_do(ex, engine, entry, source, "LATER", {"step": "UPKEEP", "whose": "ANY", "ability": _next_time([{"kind": "CREATE_TOKEN", "params": {"count": home, "tapped": false, "spec": p["spec"]}}])})
		"FAN_OUT":
			_fan_out(ex, engine, entry, source, p, key)
		"CHILL":
			_chill(ex, engine, entry, source, key)
		"REBIRTH":
			_rebirth(ex, engine, entry, p, key)
		"LAND_HITS":
			var outer: Array = entry.ctx.get("outer_targets", [])
			var land := _target(engine, entry, p, "by")
			var struck: GameObject = st.objects.get(int(outer[int(p["to"])])) if int(p["to"]) < outer.size() else null
			if land != null and struck != null and struck.zone == BF:
				engine.damage_object(land, struck, int(p["n"]))
		"VITRIOL":
			var finds: Array = []
			var gone: Array = []
			for seat in _seats(engine, st.active_player_id):
				var theirs := _of(engine, int(seat)).filter(func(o: GameObject) -> bool: return engine.can_be_sacrificed(o) and _like(o, source, {"any": [{"type": "artifact"}, {"type": "enchantment"}, {"type": "land", "nonbasic": true}]}))
				gone.append_array(theirs)
				var lands: int = theirs.filter(func(o: GameObject) -> bool: return _is_kind(o, "land")).size()
				if lands > 0:
					finds.append({"kind": "SEARCH_LIBRARY", "params": {"filter": {"basic_land": true}, "n": lands, "tapped": true, "to": "BATTLEFIELD", "for": "PID_%d" % int(seat)}})
			for o in gone:
				st.zones.sacrifice((o as GameObject).object_id)
			_then(entry, finds)
		"HEIRLOOMS":
			_heirlooms(ex, engine, entry, _target(engine, entry, p), key)
		"ASPECTS":
			for o in _creatures(engine, pid):
				var n: int = (p["words"] as Array).filter(func(w: Variant) -> bool: return _has_word(engine, o, str(w))).size()
				if o != source and n > 0:
					_do(ex, engine, entry, source, "PUMP", {"each": {"ids": [(o as GameObject).object_id]}, "power": n, "toughness": n, "keywords": [], "duration": "END_OF_TURN"})
		"KEYSTONES":
			_keystones(ex, engine, entry, source, p["words"], key)
		"SHARED_LOSS":
			_shared_loss(ex, engine, entry, source, int(p["life"]), key)
		"SEEING":
			var seat1 := _seat(entry, p)
			if seat1 < 0:
				return
			var count := ex._value(engine, entry, source, {"expr": "SELF_COUNTERS", "name": str(p["name"])})
			var lets := ex._ask_yes_no(engine, entry, seat1, key, "Let your opponent draw a card? Otherwise they mill %d cards and you lose life equal to the total mana value of those." % count)
			if lets.s == "paused":
				return
			if bool(lets.value) if lets.s == "picked" else (count >= 2 or st.players[seat1].life <= 10):
				_do(ex, engine, entry, source, "DRAW", {"n": 1})
				return
			_do(ex, engine, entry, source, "MILL", {"n": count, "who": "CONTROLLER"})
			var sum := 0
			for c in entry.ctx.get("milled_cards", []):
				var fell: GameObject = c if c is GameObject else st.objects.get(int(c))
				sum += RulesEngine.mana_value(fell) if fell != null else 0
			_do(ex, engine, entry, source, "LOSE_LIFE", {"n": sum, "who": "PID_%d" % seat1})
		"CHAOS":
			_chaos(ex, engine, entry, p)
		"PINCH":
			_pinch(ex, engine, entry, source, p)
		"COFFIN":
			_coffin(engine, entry, source, p)
		"NEXT_WEARER":
			var aura: GameObject = st.objects.get(int(p["giver"]))
			if source != null and source.zone == BF:
				engine.destroy_permanent(source)
			var dug := _dig(ex, engine, pid, func(o: GameObject) -> bool: return _is_kind(o, "creature"))
			var next: GameObject = st.zones.move((dug[0] as GameObject).object_id, BF, pid) if dug[0] != null else null
			if next != null and aura != null:
				AbilityExecutor.AttachEffects.put_on(engine, aura, next.object_id)
			_bottom(engine, pid, dug[1], true)
		"PARALYZE":
			var name := str(p["name"])
			var foes := _bf(engine).filter(func(o: GameObject) -> bool: return source != null and Query._matches(o, source, {"type": "creature", "in_combat_with_self": "EITHER"}))
			if foes.is_empty():
				return
			var those := {"ids": _ids(foes)}
			_do(ex, engine, entry, source, "PUT_COUNTER", {"name": name, "n": 1, "each": those})
			for o in foes:
				(o as GameObject).tapped = true
			_do(ex, engine, entry, source, "FREEZE", {"each": those, "duration": {"while": "COUNTER", "name": name}})
			_do(ex, engine, entry, source, "PUMP", {"each": those, "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT", "grant_text": "{4}: Remove a %s counter from ~." % name})
		"SISTER":
			var back := _target(engine, entry, p)
			if back == null or back.zone != GY:
				return
			var kinds := _types_now(back)
			var fit := _by_worth(engine, _of(engine, pid).filter(func(o: GameObject) -> bool: return engine.can_be_sacrificed(o) and kinds.any(func(k: String) -> bool: return _is_kind(o, k))), false)
			## (a bot only trades up)
			if not engine.interactive_seats.has(pid):
				fit = fit.filter(func(o: GameObject) -> bool: return _worth(engine, o) < _worth(engine, back))
			var paid: Variant = _pick(ex, engine, entry, pid, key, "Sacrifice a permanent to return %s to the battlefield?" % ex._name_of(engine, back.object_id), fit, true)
			if not (paid is GameObject):
				return
			st.zones.sacrifice((paid as GameObject).object_id)
			var again: GameObject = st.zones.move(back.object_id, BF, pid)
			if again != null and again.zone == BF:
				again.marks["exile if it would leave"] = true
		"PRESS_GANG":
			var victim := int(entry.ctx.get("player_id", -1))
			var taken: Variant = _pick(ex, engine, entry, pid, key, "Gain control of which creature for this attack?", _by_worth(engine, _creatures(engine, victim), true) if victim >= 0 else [], false)
			if not (taken is GameObject):
				return
			if AbilityExecutor.Holding.give(engine, entry, taken, pid, "END_OF_TURN"):
				(taken as GameObject).tapped = true
				if st.combat is CombatState:
					AbilityExecutor.PileEffects.join_attack(engine, null, taken)
					(st.combat as CombatState).defenders[(taken as GameObject).object_id] = victim
		"HIPPO":
			_hippo(ex, engine, entry, source, key)
		"FELLOWSHIP":
			_fellowship(ex, engine, entry, source, str(p["of"]), key)
		"LEAVE_IT":
			var stands := 0
			for i in entry.targets.size():
				var thing := _target(engine, entry, {"target": i})
				if thing == null or thing.zone != BF:
					continue
				var says := ex._ask_yes_no(engine, entry, thing.controller_id, "%s_%d" % [key, i], "Exile %s? Otherwise your opponent finds a land." % ex._name_of(engine, thing.object_id), [thing.object_id])
				if says.s == "paused":
					return
				entry.ctx["%s_%d" % [key, i]] = bool(says.value) if says.s == "picked" else RulesEngine.mana_value(thing) <= 2
			for i in entry.targets.size():
				var it := _target(engine, entry, {"target": i})
				if it != null and it.zone == BF and bool(entry.ctx.get("%s_%d" % [key, i], false)):
					st.zones.move(it.object_id, EX, it.owner_id)
				stands += 1 if it != null and _here(engine, it.object_id) else 0
			if stands > 0:
				_then(entry, [{"kind": "SEARCH_LIBRARY", "params": {"filter": {"type": "land"}, "n": stands, "tapped": true, "to": "BATTLEFIELD"}}])
		"RUNE":
			var armed := _target(engine, entry, p)
			if armed != null and armed.zone == BF:
				armed.marks["rune_turn"] = st.turn_number
				_do(ex, engine, entry, source, "TETHER", {"target": int(p["target"]), "gone": "IT", "act": "SACRIFICE"})
		"CEREMONY":
			_ceremony(ex, engine, entry, source, key)
		"EVEN_OUT":
			_even_out(ex, engine, entry, int(p["n"]), key)
		"RIVER":
			_river(ex, engine, entry, key)
		"TRANSMUTE":
			_transmute(ex, engine, entry, key)
		"WHISTLE":
			var piped := _target(engine, entry, p)
			if piped == null or piped.zone != BF:
				return
			var price := ManaCost.parse("{%d}" % RulesEngine.mana_value(piped))
			var who := st.active_player_id
			var pays := ex._ask_yes_no(engine, entry, who, key, "Pay {%d}? Otherwise %s attacks this turn or is destroyed at the next end step." % [RulesEngine.mana_value(piped), ex._name_of(engine, piped.object_id)]) \
				if engine.can_afford(who, price) else {"s": "picked", "value": false}
			if pays.s == "paused":
				return
			## (a bot pays for a creature that can't attack)
			var willing: bool = bool(pays.value) if pays.s == "picked" else (piped.tapped or engine.has_keyword(piped, "Defender"))
			if willing and engine.pay_now(who, price):
				return
			var at := int(p["target"])
			_do(ex, engine, entry, source, "PUMP", {"target": at, "power": 0, "toughness": 0, "keywords": ["Must attack"], "duration": "END_OF_TURN"})
			_do(ex, engine, entry, source, "LATER", {"step": "END", "whose": "ANY", "ability": _next_time([{"kind": "DESTROY", "params": {"target": at,
				"if_target_matches": {"target": at, "negate": true, "query": {"attacked_this_turn": true}}}}])})
		"LEND_CREW":
			var ride := _target(engine, entry, p)
			if ride != null and ride.zone == BF:
				ride.marks["lent_crew"] = [st.turn_number, int(p["n"])]
		"MOON":
			var odd := _bf(engine).size() % 2 == 1
			_do(ex, engine, entry, source, "PUMP", {"each": {"type": "creature", "color": "R"}, "power": 1 if odd else -1, "toughness": 1 if odd else -1, "keywords": [], "duration": "END_OF_TURN"})
			_do(ex, engine, entry, source, "WATCH", {"until": "END_OF_TURN", "text": "Whenever a player taps a Mountain for mana, that player adds an additional {R}." if odd
				else "If a player taps a Mountain for mana, it produces colorless mana instead of any other type."})
		"MAGGOT":
			_maggot(ex, engine, entry, source, key)
		"BACK_AT":
			var hitter: GameObject = st.objects.get(int(entry.ctx.get("damage_source", 0)))
			var much := int(entry.ctx.get("amount", 0))
			if hitter != null and hitter.zone == BF and engine.is_creature_now(hitter):
				engine.damage_object(source, hitter, much)
			elif hitter == null or not _is_kind(hitter, "creature"):
				_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": much, "who": "DAMAGE_SOURCE_CONTROLLER"})
		"CROSS_BLOCKS":
			_cross_blocks(engine, _target(engine, entry, p, "a"), _target(engine, entry, p, "b"))
		"ORACLE":
			_oracle(ex, engine, entry, source, p, key)
		"HUBRIS":
			var cards := _in_exile_with(engine, entry.source_id).filter(func(o: GameObject) -> bool: return _is_kind(o, "creature"))
			if source == null or cards.is_empty():
				return
			var model: Variant = _pick(ex, engine, entry, pid, key, "Become a copy of which creature card exiled with it?", _by_worth(engine, cards, true), false)
			if not (model is GameObject):
				return
			_do(ex, engine, entry, source, "COPY_PERMANENT", {"self": true, "of": "ID_%d" % (model as GameObject).object_id, "except": {"name": "~", "legendary": true, "base_pt": [4, 4],
				"add_colors": ["U", "B"], "add_subtypes": ["Zombie"], "add_types": []}})
			engine.add_counters(source, "+1/+1", cards.size())


static func _here(engine: RulesEngine, id: int) -> bool:
	var o: GameObject = engine.state.objects.get(id)
	return o != null and o.zone == BF


## These effects ([kind, params] each) happen once what is watched (`id`: the source of the duration `k`, Lasting.over) is over.
static func _when_gone(engine: RulesEngine, entry: StackEntry, k: String, id: int, effects: Array) -> void:
	var list: Array = effects.map(func(row: Array) -> AbilityEffect:
		var one := AbilityEffect.new()
		one.kind = StringName(str(row[0]))
		one.params = row[1]
		return one)
	engine.state.when_over.append({"lasts": {"k": k, "pid": entry.controller_id, "src": id, "this_turn": false, "casts": 0, "turn": engine.state.turn_number, "name": "", "late": false},
		"oid": id, "act": "", "pid": entry.controller_id, "src": entry.source_id, "effects": list})


static func _in_exile_with(engine: RulesEngine, id: int) -> Array:
	var out: Array = []
	for i in engine.state.players.size():
		out.append_array(_in(engine, EX, i).filter(func(o: GameObject) -> bool: return not o.spell_copy and int(o.marks.get("exiled_with", 0)) == id))
	return out


# --- Spells ---------------------------------------------------------------------------------------------------------------------------------------

## The spells on the stack `pid` controls (their cards): what "Exile a spell you control" can be paid with.
static func spells_of(engine: RulesEngine, pid: int) -> Array:
	var out: Array = []
	if engine.state.stack is MagicStack:
		for e in (engine.state.stack as MagicStack).entries:
			if (e as StackEntry).kind == StackEntry.Kind.SPELL and (e as StackEntry).controller_id == pid and engine.state.objects.has((e as StackEntry).object_id):
				out.append((e as StackEntry).object_id)
	return out


static func exile_spell(engine: RulesEngine, oid: int) -> GameObject:
	for e in (engine.state.stack as MagicStack).entries.duplicate():
		if (e as StackEntry).kind == StackEntry.Kind.SPELL and (e as StackEntry).object_id == oid:
			(engine.state.stack as MagicStack).remove_by_stack_id((e as StackEntry).stack_id)
			return engine.state.zones.move(oid, EX, (engine.state.objects[oid] as GameObject).owner_id)
	return null


static func _fan_out(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, key: String) -> void:
	var pid := entry.controller_id
	var spell: StackEntry = AbilityExecutor.StackEffects.entry_of(engine, entry, "TRIGGER")
	if spell == null:
		return
	var aimed := -1
	for t in spell.targets:
		if int(t) == TargetingManager.NO_TARGET:
			continue
		var seat := TargetingManager.decode_player(int(t))
		var thing: GameObject = engine.state.objects.get(int(t))
		aimed = seat if seat >= 0 else (thing.controller_id if thing != null else -1)
	var picks: Array = []
	for foe in _seats(engine, pid):
		if int(foe) == pid or int(foe) == aimed or picks.size() >= int(p.get("most", 99)):
			continue
		var fits := _of(engine, int(foe)).filter(func(o: GameObject) -> bool: return Query._matches(o, source, p["query"]) and AbilityExecutor.StackEffects.could_target(engine, spell, o.object_id))
		var options: Array = _options_of(ex, engine, _by_worth(engine, fits, true))
		var face: int = TargetingManager.PLAYER_ID_BASE + int(foe)
		if bool(p.get("seats", false)) and AbilityExecutor.StackEffects.could_target(engine, spell, face):
			options.append({"value": face, "label": str(engine.state.players[int(foe)].name), "detail": ""})
		if options.is_empty():
			continue
		var ans := ex._ask(engine, entry, pid, "%s_%d" % [key, int(foe)], "A copy of %s for what of %s's?" % [ex._name_of(engine, spell.object_id), engine.state.players[int(foe)].name], options, false)
		if ans.s == "paused":
			return
		picks.append(int(ans.value) if ans.s == "picked" else int((options[0] as Dictionary)["value"]))
	for id in picks:
		AbilityExecutor.StackEffects.copy_entry(engine, spell, pid, true, {}, int(id))


# --- Combat ---------------------------------------------------------------------------------------------------------------------------------------

static func _chill(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, key: String) -> void:
	var run: Dictionary = entry.ctx.get_or_add(key, {"at": 0})
	while int(run["at"]) < entry.targets.size():
		var i := int(run["at"])
		var o := _target(engine, entry, {"target": i})
		if o == null or o.zone != BF:
			run["at"] = i + 1
			continue
		var who := o.controller_id
		var can: Array = [2, 1].filter(func(n: int) -> bool: return engine.can_afford(who, ManaCost.parse("{%d}" % n)))
		var paid := 0
		if not can.is_empty():
			var ans := ex._ask(engine, entry, who, "%s_%d" % [key, i], "%s is destroyed at end of combat. Pay for it?" % ex._name_of(engine, o.object_id),
				can.map(func(n: int) -> Dictionary: return {"value": n, "label": "Pay {%d}" % n, "detail": "It stays as it is" if n == 2 else "All combat damage to it and from it is prevented this combat"}), true)
			if ans.s == "paused":
				return
			paid = int(ans.value) if ans.s == "picked" else (int(can[0]) if ans.s == "auto" else 0)
		run["at"] = i + 1
		if paid > 0 and not engine.pay_now(who, ManaCost.parse("{%d}" % paid)):
			paid = 0
		if paid == 1:
			_do(ex, engine, entry, source, "SHIELD", {"from": {}, "to": {"target": i}, "combat": true, "until": "COMBAT"})
			_do(ex, engine, entry, source, "SHIELD", {"from": {"target": i}, "to": {"object": {}, "player": "ANY"}, "combat": true, "until": "COMBAT"})
		elif paid == 0:
			_do(ex, engine, entry, source, "DELAY", {"step": "END_COMBAT", "whose": "ANY", "action": "DESTROY", "ref": "TARGET_%d" % i})


static func _rebirth(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary, key: String) -> void:
	var st := engine.state
	if not entry.ctx.has(key):
		var wall := _target(engine, entry, p)
		var whose := {}
		for b in st.blocks_this_turn:
			var a: GameObject = b["attacker"]
			if wall != null and b["blocker"] == wall and a != null and _here(engine, a.object_id):
				whose[a.object_id] = a.controller_id
				for row in st.attacks_this_turn:
					if int(row["id"]) == a.object_id:
						whose[a.object_id] = int(row["controller"])
		engine.no_regeneration = true
		for id in whose:
			engine.destroy_permanent(st.objects.get(int(id)))
		engine.no_regeneration = false
		var owed: Array = []
		for id in whose:
			if st.deaths_this_turn.any(func(row: Dictionary) -> bool: return (row["obj"] as GameObject).object_id == int(id)):
				owed.append(int(whose[id]))
		entry.ctx[key] = owed
	var got: Array = []
	for i in (entry.ctx[key] as Array).size():
		var seat := int((entry.ctx[key] as Array)[i])
		var yard := _by_worth(engine, _in(engine, GY, seat).filter(func(o: GameObject) -> bool: return _is_kind(o, "creature") and not got.has(o)), seat == entry.controller_id)
		var one: Variant = _pick(ex, engine, entry, entry.controller_id, "%s_%d" % [key, i], "Which creature card of %s's graveyard goes onto the battlefield?" % st.players[seat].name, yard, false)
		if one is String:
			return
		if one is GameObject:
			got.append(one)
	for o in got:
		st.zones.move((o as GameObject).object_id, BF, (o as GameObject).owner_id)


static func _cross_blocks(engine: RulesEngine, one: GameObject, two: GameObject) -> void:
	var cs := engine.state.combat as CombatState
	if cs == null or one == null or two == null or one == two or not cs.blockers.has(one.object_id) or not cs.blockers.has(two.object_id):
		return
	var of_one: Array = (cs.blockers[one.object_id] as Array).duplicate()
	var of_two: Array = (cs.blockers[two.object_id] as Array).duplicate()
	var could := func(ids: Array, foe: GameObject) -> bool: return ids.all(func(id: Variant) -> bool:
		var b: GameObject = engine.state.objects.get(int(id))
		return b != null and engine.can_block_as(b.object_id, b.controller_id, foe.object_id))
	if not could.call(of_one, two) or not could.call(of_two, one):
		return
	for row in [[of_one, of_two, one, two], [of_two, of_one, two, one]]:
		for id in row[0]:
			if (row[1] as Array).has(id):
				continue
			(cs.blockers[(row[2] as GameObject).object_id] as Array).erase(id)
			(cs.blockers[(row[3] as GameObject).object_id] as Array).append(id)
			var b2: GameObject = engine.state.objects.get(int(id))
			engine.state.blocks_this_turn.append({"attacker": row[3], "blocker": b2, "combat": cs.get_instance_id()})
			engine.state.log.append(EngineEnums.EventType.BLOCK, b2.controller_id, {"blocker_id": int(id), "attacker_id": (row[3] as GameObject).object_id})


## (Raging River: what keeps a creature from blocking is asked in RulesEngine._can_block, `across`)
static func _river(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, key: String) -> void:
	var st := engine.state
	var cs := st.combat as CombatState
	if cs == null:
		return
	var pid := entry.controller_id
	var mine := _creatures(engine, pid).filter(func(o: GameObject) -> bool: return cs.attacker_ids.has(o.object_id))
	var foes: Array = []
	for o in mine:
		var foe := engine.defender_of((o as GameObject).object_id)
		if foe >= 0 and not foes.has(foe):
			foes.append(foe)
	var left: Array = []
	var right: Array = []
	for foe in foes:
		var herd := _by_worth(engine, _creatures(engine, int(foe)).filter(func(o: GameObject) -> bool: return not engine.has_keyword(o, "Flying")), true)
		var some: Variant = range(0, herd.size(), 2).map(func(i: int) -> GameObject: return herd[i])
		if engine.interactive_seats.has(int(foe)):
			some = _pick_many(ex, engine, entry, int(foe), "%s_%d" % [key, int(foe)], "Which of your creatures go to the left bank? The others go to the right one.", herd, herd.size())
			if some == null:
				return
		left.append_array(some)
		right.append_array(herd.filter(func(o: GameObject) -> bool: return not (some as Array).has(o)))
	var sides := {}
	for o in mine:
		var ans := ex._ask(engine, entry, pid, "%s_at_%d" % [key, (o as GameObject).object_id], "Left or right for %s? Left: %s. Right: %s." % [ex._name_of(engine, (o as GameObject).object_id), _named(ex, engine, left), _named(ex, engine, right)],
			[{"value": "left", "label": "Left", "detail": ""}, {"value": "right", "label": "Right", "detail": ""}], false)
		if ans.s == "paused":
			return
		sides[o] = str(ans.value) if ans.s == "picked" else ("left" if left.size() <= right.size() else "right")
	for o in left:
		sides[o] = "left"
	for o in right:
		sides[o] = "right"
	for o in sides:
		var now := [st.turn_number, st.combats_this_turn]
		var at: Dictionary = (o as GameObject).marks.get(Banks, {})
		if at.get("when", []) != now:
			at = {"when": now, "of": {}}
		(at["of"] as Dictionary)[entry.source_id] = sides[o]
		(o as GameObject).marks[Banks] = at


## Whether that blocker is on another bank than the attacker ("can't be blocked this combat except by creatures with flying and creatures in a pile
## with the chosen label").
static func across(engine: RulesEngine, attacker: GameObject, blocker: GameObject) -> bool:
	var at: Dictionary = attacker.marks.get(Banks, {})
	var now := [engine.state.turn_number, engine.state.combats_this_turn]
	if at.get("when", []) != now or engine.has_keyword(blocker, "Flying"):
		return false
	var its: Dictionary = blocker.marks.get(Banks, {})
	var of: Dictionary = its.get("of", {}) if its.get("when", []) == now else {}
	return (at["of"] as Dictionary).keys().any(func(id: Variant) -> bool: return str(of.get(id, "")) != str(at["of"][id]))


static func _oracle(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, key: String) -> void:
	var st := engine.state
	if p.has("left"):
		for id in p["left"]:
			var o: GameObject = st.objects.get(int(id))
			if o != null and o.zone == BF and o.attacked_turn != st.turn_number:
				engine.destroy_permanent(o)
		return
	var them := _seat(entry, p)
	if them < 0:
		return
	var herd := _by_worth(engine, _creatures(engine, them), true)
	var some: Variant = herd.filter(func(o: GameObject) -> bool: return not engine.has_keyword(o, "Defender") and engine.power_of(o) >= 3)
	if engine.interactive_seats.has(them):
		some = _pick_many(ex, engine, entry, them, key, "Which of your creatures will attack on your next turn? No others can, and those that don't are destroyed", herd, herd.size())
		if some == null:
			return
	var turns: int = st.players[them].turns_taken
	st.orders.append({"who": them, "turns": turns, "ids": _ids(some), "rule": {"must": "attack"}})
	st.orders.append({"who": them, "turns": turns, "but": _ids(some), "rule": {"no_attack": true}})
	if not (some as Array).is_empty():
		_do(ex, engine, entry, source, "LATER", {"step": "END", "who": "PID_%d" % them, "later_turn": true, "ability": _next_time([{"kind": "ORACLE", "params": {"left": _ids(some)}}])})


static func _hippo(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, key: String) -> void:
	var pid := entry.controller_id
	var them := int(entry.ctx.get("defender", engine.next_opponent(pid)))
	var lands := _of(engine, them).filter(func(o: GameObject) -> bool: return _is_kind(o, "land") and not o.tapped)
	var ans := ex._ask_yes_no(engine, entry, pid, key, "Drain the %d untapped lands of %s instead of dealing combat damage? You get as much {C} in your next main phase." % [lands.size(), engine.state.players[them].name])
	if ans.s == "paused" or not (bool(ans.value) if ans.s == "picked" else lands.size() >= 4):
		return
	var mine: ManaPool = engine.mana.pool(pid)
	var before := mine.total()
	AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects._drain(engine, entry, them)
	var lost := mine.total() - before
	## (Drain Power's helper hands the mana over: here it's only counted)
	mine.empty()
	_do(ex, engine, entry, source, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": ["Assigns no combat damage"], "duration": "END_OF_TURN"})
	if lost > 0:
		_do(ex, engine, entry, source, "LATER", {"step": "MAIN", "whose": "YOURS", "this_turn": true, "ability": _next_time([{"kind": "ADD_MANA", "params": {"mana": "{C}", "times": lost}}])})


# --- What comes and goes ---------------------------------------------------------------------------------------------------------------------------

static func _chaos(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	var st := engine.state
	var rows: Array = []
	for t in entry.targets:
		var o: GameObject = st.objects.get(int(t))
		if o == null or o.zone != BF:
			continue
		var row := [_types_now(o), o.controller_id]
		if str(p["how"]) == "DESTROY":
			engine.destroy_permanent(o)
		else:
			st.zones.move(o.object_id, EX, o.owner_id)
			if _here(engine, o.object_id):
				continue
		rows.append(row)
	for row in rows:
		var seat := int(row[1])
		var must_stay := str(p["how"]) == "DESTROY"
		var dug := _dig(ex, engine, seat, func(c: GameObject) -> bool: return (not must_stay or (c.definition as CardDefinition).is_permanent_type()) and (row[0] as Array).any(func(k: Variant) -> bool: return _is_kind(c, str(k))))
		if dug[0] != null and ((dug[0] as GameObject).definition as CardDefinition).is_permanent_type():
			st.zones.move((dug[0] as GameObject).object_id, BF, seat)
		if str(p["rest"]) == "SHUFFLE":
			engine.shuffle_library(seat)
		else:
			_bottom(engine, seat, dug[1], true)


static func _heirlooms(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, host: GameObject, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	if host == null or host.zone != BF:
		return
	var left: Dictionary = engine.as_it_left(int(entry.ctx.get("object_id", 0)))
	var wore: Array = (left.get("lki", {}) as Dictionary).get("wore", [])
	var auras := _in(engine, GY, pid).filter(func(o: GameObject) -> bool: return wore.has(o.linked_from) and _like(o, o, {"subtype": "Aura"}) and AbilityExecutor.AttachEffects.may_be_on(engine, o, host.object_id, pid))
	var gear := _bf(engine).filter(func(o: GameObject) -> bool: return wore.has(o.object_id) and _like(o, o, {"subtype": "Equipment"}) and AbilityExecutor.AttachEffects.may_be_on(engine, o, host.object_id))
	var put: Variant = auras
	var worn: Variant = gear
	if engine.interactive_seats.has(pid):
		put = _pick_many(ex, engine, entry, pid, key, "Return which Auras attached to %s?" % ex._name_of(engine, host.object_id), auras, auras.size())
		if put == null:
			return
		worn = _pick_many(ex, engine, entry, pid, key + "_gear", "Attach which Equipment to %s?" % ex._name_of(engine, host.object_id), gear, gear.size())
		if worn == null:
			return
	for o in put:
		st.entering_host = host.object_id
		st.zones.move((o as GameObject).object_id, BF, pid)
		st.entering_host = 0
	for o in worn:
		AbilityExecutor.AttachEffects.put_on(engine, o, host.object_id)


## (Giant Oyster; `hurt`: at each of your draw steps, `free`: once ~ is untapped or gone)
static func _pinch(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	if p.has("hurt") or p.has("free"):
		var held: GameObject = st.objects.get(int(p.get("hurt", p.get("free", 0))))
		if held == null or held.zone != BF:
			return
		if p.has("free"):
			held.counters.erase("-1/-1")
			return
		if source == null or source.zone != BF or not source.tapped:
			return
		engine.add_counters(held, "-1/-1", 1)
		_do(ex, engine, entry, source, "LATER", {"step": "DRAW", "whose": "YOURS", "later_turn": true, "ability": _next_time([{"kind": "PINCH", "params": {"hurt": held.object_id}}])})
		return
	var it := _target(engine, entry, p)
	if it == null or it.zone != BF or source == null or source.zone != BF or not source.tapped:
		return
	_do(ex, engine, entry, source, "FREEZE", {"target": int(p["target"]), "duration": {"while": "TAPPED"}})
	_do(ex, engine, entry, source, "LATER", {"step": "DRAW", "whose": "YOURS", "ability": _next_time([{"kind": "PINCH", "params": {"hurt": it.object_id}}])})
	_when_gone(engine, entry, "TAPPED", source.object_id, [["PINCH", {"free": it.object_id}]])


static func _coffin(engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	if p.has("open"):
		var was: Dictionary = p["open"]
		var card: GameObject = st.objects.get(int(was["id"]))
		if card == null or card.zone != EX:
			return
		var back: GameObject = st.zones.move(card.object_id, BF, card.owner_id)
		if back == null or back.zone != BF:
			return
		back.tapped = true
		for name in was["counters"]:
			engine.add_counters(back, str(name), int(was["counters"][name]))
		for id in was["auras"]:
			var aura: GameObject = st.objects.get(int(id))
			if aura != null and aura.zone == EX and AbilityExecutor.AttachEffects.may_be_on(engine, aura, back.object_id, aura.owner_id):
				st.entering_host = back.object_id
				st.zones.move(aura.object_id, BF, aura.owner_id)
				st.entering_host = 0
		return
	var it := _target(engine, entry, p)
	if it == null or it.zone != BF:
		return
	var had := it.counters.duplicate()
	var worn := _bf(engine).filter(func(o: GameObject) -> bool: return o.attached_to == it.object_id and _like(o, o, {"subtype": "Aura"}))
	var gone: GameObject = st.zones.move(it.object_id, EX, it.owner_id)
	var veils: Array = []
	for o in worn:
		var off: GameObject = st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
		if off != null and off.zone == EX:
			veils.append(off.object_id)
	## (~ is gone or untapped already: that will never happen any more, and it stays exiled)
	if gone != null and gone.zone == EX and source != null and source.zone == BF and source.tapped:
		_when_gone(engine, entry, "TAPPED", source.object_id, [["COFFIN", {"open": {"id": gone.object_id, "counters": had, "auras": veils}}]])


static func _maggot(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, _source: GameObject, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var aura: GameObject = null
	for i in st.players.size():
		for o in _in(engine, GY, i):
			if (o as GameObject).object_id == entry.source_id or (o as GameObject).linked_from == entry.source_id:
				aura = o
	if aura == null:
		return
	var them := int(entry.ctx.get("player_id", pid))
	var fits := _by_worth(engine, _bf(engine).filter(func(o: GameObject) -> bool: return engine.is_creature_now(o) and AbilityExecutor.AttachEffects.may_be_on(engine, aura, o.object_id, pid)), true)
	## (a bot hands it to somebody else's best creature)
	fits.sort_custom(func(a: GameObject, b: GameObject) -> bool: return a.controller_id != them and b.controller_id == them)
	var host: Variant = _pick(ex, engine, entry, them, key, "%s returns on which creature?" % ex._name_of(engine, aura.object_id), fits, false)
	if host is String:
		return
	if host is GameObject:
		st.entering_host = (host as GameObject).object_id
		st.zones.move(aura.object_id, BF, pid)
		st.entering_host = 0
		return
	var real := aura.definition as CardDefinition
	var plain := real.copy_def()
	ZoneManager.apply_copy_exceptions(plain, {"only_types": ["Enchantment"], "only_subtypes": [], "rules": ["At the beginning of the chosen player's upkeep, ~ deals 1 damage to that player."]})
	aura.marks["enters_as"] = plain
	var here: GameObject = st.zones.move(aura.object_id, BF, pid)
	if here == null or here.zone != BF:
		return
	if here.printed_def == null:
		here.printed_def = real
	here.definition = plain
	here.chosen_player = them


# --- Bargains -------------------------------------------------------------------------------------------------------------------------------------

static func _has_word(engine: RulesEngine, o: GameObject, word: String) -> bool:
	if word == "Protection":
		return not engine.protections(o).is_empty()
	if word == "Partner":
		return o.definition is CardDefinition and Array((o.definition as CardDefinition).keywords).any(func(k: Variant) -> bool: return str(k).begins_with("Partner") or str(k) in ["Friends forever", "Doctor's companion"])
	if word == "Hexproof" and engine.layers.snapshot(engine.state, o).get("keywords", PackedStringArray()).has("Hexproof"):
		return true
	return engine.has_keyword(o, word)


static func _keystones(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, words: Array, key: String) -> void:
	var pid := entry.controller_id
	var herd := _by_worth(engine, _creatures(engine, pid), true)
	if herd.is_empty():
		return
	var plan: Array = []
	for w in words:
		if not _in(engine, GY, pid).any(func(o: GameObject) -> bool: return _is_kind(o, "creature") and _like(o, o, {"keyword": str(w)})):
			continue
		## (a bot gives it to the best creature that hasn't got it)
		var fresh := herd.filter(func(o: GameObject) -> bool: return not engine.has_keyword(o, str(w)))
		var one: Variant = _pick(ex, engine, entry, pid, "%s_%s" % [key, str(w)], "Put a %s counter on which creature?" % str(w).to_lower(), herd, false, fresh[0] if not fresh.is_empty() else null)
		if one is String:
			return
		if one is GameObject:
			plan.append([one, str(w).to_lower()])
	var n := 0
	for row in plan:
		n += engine.add_counters(row[0], str(row[1]), 1)
	if n > 0 and source != null and source.zone == BF:
		engine.add_counters(source, "+1/+1", n)


static func _shared_loss(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, life: int, key: String) -> void:
	var pid := entry.controller_id
	var given: Array = entry.ctx.get("sac_objs", [])
	var kinds: Array = _types_now(given[-1]) if not given.is_empty() else []
	var offers := {}
	for foe in _seats(engine, engine.state.active_player_id):
		if int(foe) == pid:
			continue
		var fit := _by_worth(engine, _of(engine, int(foe)).filter(func(o: GameObject) -> bool: return engine.can_be_sacrificed(o) and kinds.any(func(k: Variant) -> bool: return _is_kind(o, str(k)))), false)
		## (a bot gives up only something small)
		if not engine.interactive_seats.has(int(foe)):
			fit = fit.filter(func(o: GameObject) -> bool: return o.is_token or RulesEngine.mana_value(o) <= 1 and not _is_kind(o, "land"))
		var one: Variant = _pick(ex, engine, entry, int(foe), "%s_%d" % [key, int(foe)], "Sacrifice a permanent? Otherwise you lose %d life and your opponent draws a card." % life, fit, true)
		if one is String:
			return
		offers[int(foe)] = one
	for foe in offers:
		if offers[foe] is GameObject:
			engine.state.zones.sacrifice((offers[foe] as GameObject).object_id)
	for foe in offers:
		if not (offers[foe] is GameObject):
			_do(ex, engine, entry, source, "LOSE_LIFE", {"n": life, "who": "PID_%d" % int(foe)})
			_do(ex, engine, entry, source, "DRAW", {"n": 1})


static func _fellowship(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, word: String, key: String) -> void:
	var pid := entry.controller_id
	var voted: Dictionary = entry.ctx.get("voted", {})
	var got: Array = []
	for seat in _seats(engine, engine.state.active_player_id):
		var times: int = (voted.get(seat, []) as Array).filter(func(v: Variant) -> bool: return str(v).to_lower() == word).size()
		var herd := _by_worth(engine, _creatures(engine, int(seat)), false)
		var some: Variant = _pick_many(ex, engine, entry, int(seat), "%s_%d" % [key, int(seat)], "Choose a creature you control for your vote; its controller becomes %s" % engine.state.players[pid].name, herd, times, true)
		if some == null:
			return
		got.append_array(some)
	if got.is_empty():
		return
	var those := {"ids": _ids(got)}
	_do(ex, engine, entry, source, "GAIN_CONTROL", {"each": those})
	_do(ex, engine, entry, source, "PUMP", {"each": those, "power": 0, "toughness": 0, "keywords": ["Can't attack its owner"], "duration": "PERMANENT"})


static func _ceremony(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, key: String) -> void:
	var pid := entry.controller_id
	var said := {}
	for foe in _seats(engine, engine.state.active_player_id):
		if int(foe) == pid:
			continue
		var ans := ex._ask(engine, entry, int(foe), "%s_%d" % [key, int(foe)], "Money, friends, or secrets? You and your opponent both get it.", [{"value": "money", "label": "Money", "detail": "Each a Treasure token"},
			{"value": "friends", "label": "Friends", "detail": "Each a 1/1 green and white Citizen creature token"}, {"value": "secrets", "label": "Secrets", "detail": "Each a card"}], false)
		if ans.s == "paused":
			return
		said[int(foe)] = str(ans.value) if ans.s == "picked" else (["friends", "money", "secrets"][(engine.state.turn_number + int(foe)) % 3])
	var citizen := {"p": "1", "t": "1", "colors": ["G", "W"], "subtypes": ["Citizen"], "keywords": [], "artifact": false}
	for word in ["money", "friends", "secrets"]:
		for foe in said:
			if str(said[foe]) != word:
				continue
			for who in [pid, int(foe)]:
				match word:
					"money":
						_do(ex, engine, entry, source, "CREATE_TOKEN", {"count": 1, "token": "treasure", "for": "PID_%d" % int(who)})
					"friends":
						_do(ex, engine, entry, source, "CREATE_TOKEN", {"count": 1, "tapped": false, "spec": citizen, "for": "PID_%d" % int(who)})
					"secrets":
						_do(ex, engine, entry, source, "DRAW", {"n": 1, "who": "PID_%d" % int(who)})


static func _even_out(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, n: int, key: String) -> void:
	var plan := {}
	var finds: Array = []
	for seat in _seats(engine, engine.state.active_player_id):
		var lands := _of(engine, int(seat)).filter(func(o: GameObject) -> bool: return _is_kind(o, "land"))
		if lands.size() > n:
			plan[int(seat)] = [lands.filter(func(o: GameObject) -> bool: return engine.can_be_sacrificed(o)), lands.size() - n]
		elif lands.size() < n:
			finds.append({"kind": "SEARCH_LIBRARY", "params": {"filter": {"basic_land": true}, "n": n - lands.size(), "to": "BATTLEFIELD", "for": "PID_%d" % int(seat)}})
	var out: Variant = _each_picks(ex, engine, entry, key, plan, "Sacrifice %d of your lands")
	if out == null:
		return
	for o in out:
		engine.state.zones.sacrifice((o as GameObject).object_id)
	_then(entry, finds)


static func _transmute(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	if not entry.ctx.has(key):
		var mine := _by_worth(engine, _of(engine, pid).filter(func(o: GameObject) -> bool: return _is_kind(o, "artifact") and engine.can_be_sacrificed(o)), false)
		var one: Variant = _pick(ex, engine, entry, pid, key, "Sacrifice which artifact?", mine, false)
		if not (one is GameObject):
			return
		var worth := RulesEngine.mana_value(one)
		st.zones.sacrifice((one as GameObject).object_id)
		entry.ctx[key] = worth
	var had := int(entry.ctx[key])
	var open: Array = AbilityExecutor.SearchEffects.open(engine, pid, pid)
	var gap := func(o: GameObject) -> int: return maxi(0, RulesEngine.mana_value(o) - had)
	var list := _by_worth(engine, open.map(func(i: Variant) -> GameObject: return st.objects.get(int(i))).filter(func(o: Variant) -> bool: return o != null and _is_kind(o, "artifact")), true)
	if not engine.interactive_seats.has(pid):
		list = list.filter(func(o: GameObject) -> bool: return engine.can_afford(pid, ManaCost.parse("{%d}" % int(gap.call(o)))))
	var found: Variant = _pick(ex, engine, entry, pid, key + "_find", "Search your library for an artifact card (up to mana value %d for free)." % had, list, true)
	if found is String:
		return
	var to := BF
	if found is GameObject and int(gap.call(found)) > 0:
		var price := ManaCost.parse("{%d}" % int(gap.call(found)))
		var pays := KeywordEffects._pay_question(ex, engine, entry, pid, key + "_pay", "Pay {%d} to put %s onto the battlefield? Otherwise it goes to your graveyard." % [int(gap.call(found)), ex._name_of(engine, (found as GameObject).object_id)],
			engine.can_afford(pid, price))
		if pays == "paused":
			return
		if pays != "yes" or not engine.pay_now(pid, price):
			to = GY
	if found is GameObject:
		st.zones.move((found as GameObject).object_id, to, pid)
	engine.searched(pid, pid)
	engine.shuffle_library(pid)


# --- Amounts --------------------------------------------------------------------------------------------------------------------------------------

static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	return DipperEffects.value(ex, engine, entry, source, d)
