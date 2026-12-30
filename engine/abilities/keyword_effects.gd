class_name KeywordEffects
extends RefCounted

const Lasting = preload("res://engine/layers/lasting.gd")

## Effects behind the keyword abilities and keyword actions: ward, echo, vanishing, fading, cumulative upkeep,
## extort, enlist, flanking, rampage, madness, miracle, adapt, connive, learn, incubate, support, manifest, cloak,
## suspect, goad, fateseal. Called by AbilityExecutor for kinds it doesn't know.
## An effect that asks the player something asks first and changes the game after, because a paused
## effect runs again from its start once the answer is in.

const KINDS := ["ECHO", "COUNTDOWN", "CUMULATIVE_UPKEEP", "EXTORT", "ENLIST", "FLANKING", "RAMPAGE", "WARD", "MADNESS",
	"MIRACLE", "ADAPT", "LEARN", "INCUBATE", "SUPPORT", "MANIFEST", "SUSPECT", "GOAD", "FATESEAL", "INCUBATOR_FLIP"]


static func handles(kind: String) -> bool:
	return KINDS.has(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	match str(fx.kind):
		"ECHO":
			_echo(ex, engine, entry, source, fx)
		"COUNTDOWN":
			_countdown(engine, source, fx)
		"CUMULATIVE_UPKEEP":
			_cumulative(ex, engine, entry, source, fx)
		"EXTORT":
			_extort(ex, engine, entry, fx)
		"ENLIST":
			_enlist(ex, engine, entry, source)
		"FLANKING":
			_flanking(engine, entry, source)
		"RAMPAGE":
			_rampage(engine, entry, source, fx)
		"WARD":
			_ward(ex, engine, entry, fx)
		"MADNESS", "MIRACLE":
			_cast_offer(ex, engine, entry, fx)
		"ADAPT":
			## ("The next time target creature adapts this turn, it adapts as though it had no +1/+1 counters on it.")
			var anyway: bool = source != null and int(source.marks.get("adapts_anyway", -1)) == engine.state.turn_number
			if source != null and (int(source.counters.get("+1/+1", 0)) == 0 or anyway):
				engine.add_counters(source, "+1/+1", int(fx.params.get("n", 1)), entry.controller_id)
			if source != null:
				source.marks.erase("adapts_anyway")
		"LEARN":
			_learn(ex, engine, entry)
		"INCUBATE":
			_incubate(engine, entry, fx)
		"SUPPORT":
			_support(engine, entry, source, fx)
		"MANIFEST":
			_manifest(engine, entry, source, fx)
		"SUSPECT":
			for t in ex._affected(engine, entry, source, fx):
				var off := bool(fx.params.get("off", false))
				if off or not engine.has_keyword(t, "Can't become suspected"):
					(t as GameObject).suspected = not off
		"GOAD":
			var gspec: Variant = fx.params.get("duration", "")
			for gone in ex._affected(engine, entry, source, fx):
				var g: GameObject = gone
				if bool(fx.params.get("off", false)):
					g.goaded_by.clear()
					g.marks.erase("goaded_while")
				elif str(gspec) != "":
					## ("for the rest of the game", "for as long as ~ remains on the battlefield")
					(g.marks.get_or_add("goaded_while", []) as Array).append({} if not (gspec is Dictionary) else Lasting.start(engine, entry, gspec))
				elif not g.goaded_by.has(entry.controller_id):
					g.goaded_by.append(entry.controller_id)
		"FATESEAL":
			_fateseal(ex, engine, entry, fx)
		"INCUBATOR_FLIP":
			_incubator_flip(engine, source)


# --- Small helpers ------------------------------------------------------------------------------

static func _counters(obj: GameObject, name: String, n: int) -> void:
	if obj == null or n == 0:
		return
	obj.counters[name] = maxi(0, int(obj.counters.get(name, 0)) + n)
	if int(obj.counters[name]) == 0:
		obj.counters.erase(name)


static func _target_obj(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect, source: GameObject) -> GameObject:
	if bool(fx.params.get("trigger_object", false)) or bool(fx.params.get("attached", false)):
		var about: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)) if bool(fx.params.get("trigger_object", false)) \
			else AbilityExecutor.AttachEffects.host_of(entry, source))
		return about if about != null and about.zone == EngineEnums.ZoneId.BATTLEFIELD else null
	if bool(fx.params.get("self", false)) or not fx.params.has("target"):
		return source
	var idx := int(fx.params.get("target", 0))
	if idx < 0 or idx >= entry.targets.size():
		return null
	var o: GameObject = engine.state.objects.get(int(entry.targets[idx]))
	if o == null or o.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return null
	return o


static func _sacrifice(engine: RulesEngine, obj: GameObject) -> void:
	if obj != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
		engine.state.zones.sacrifice(obj.object_id)


static func _lose(engine: RulesEngine, pid: int, n: int) -> void:
	if engine.player_held(pid, "less life"):
		return
	var lost := engine.life_to_lose(pid, n)
	engine.state.players[pid].life -= lost
	engine.state.log.append(EngineEnums.EventType.LIFE_CHANGE, pid, {to_player = pid, amount = lost, gain = false})


static func _gain(engine: RulesEngine, pid: int, n: int) -> void:
	engine.gain_life(pid, n)


static func _can_pay(engine: RulesEngine, pid: int, cost: ManaCost, life: int) -> bool:
	if life > 0 and (engine.state.players[pid].life <= life or not engine.state.players[pid].can_pay(life)):
		return false
	return engine.can_afford(pid, cost)


static func _pay(engine: RulesEngine, pid: int, cost: ManaCost, life: int) -> bool:
	if not _can_pay(engine, pid, cost, life):
		return false
	if not cost.is_zero() and not engine.pay_now(pid, cost):
		return false
	if life > 0:
		_lose(engine, pid, life)
	return true


## Asks "pay or not?" and returns {s: "paused"|"yes"|"no"}. The rival pays whenever it can.
static func _pay_question(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, link: String, prompt: String, can: bool) -> String:
	if not can:
		return "no"
	var ans := ex._ask_yes_no(engine, entry, pid, link, prompt)
	if ans.s == "paused":
		return "paused"
	if ans.s == "picked":
		return "yes" if bool(ans.value) else "no"
	return "yes"


static func _pump_self(engine: RulesEngine, obj: GameObject, p: int, t: int, controller: int) -> void:
	if obj == null:
		return
	var effect := ContinuousEffect.new()
	effect.object_ids = [obj.object_id]
	effect.source_id = obj.object_id
	effect.controller_id = controller
	effect.timestamp = engine.state.next_timestamp
	engine.state.next_timestamp += 1
	effect.until_eot = true
	effect.power = p
	effect.toughness = t
	engine.state.effects.append(effect)


# --- Upkeep keywords ------------------------------------------------------------------------------

## Echo (CR 702.30): pay the echo cost or sacrifice it.
static func _echo(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD or int(source.counters.get("echo", 0)) <= 0:
		return
	var pid := source.controller_id
	var free := engine.kw.free_key(pid, "echo")
	var price := str(fx.params.get("cost", ""))
	## ("echo {X}, where X is your life total": as it is now)
	if bool(fx.params.get("my_life", false)):
		price = "{%d}" % maxi(0, int(engine.state.players[pid].life))
	var cost := ManaCost.new() if free else ManaCost.parse(price)
	if fx.params.has("costs") and not free:
		var got := _pay_other(ex, engine, entry, pid, "echo", fx.params["costs"], 1, "Echo: pay for %s, or sacrifice it." % ex._name_of(engine, source.object_id), source)
		if got == "paused":
			return
		_counters(source, "echo", -1)
		if got != "paid":
			_sacrifice(engine, source)
		else:
			engine.triggers.fire_object_event(engine, "ECHO_PAID", source, {})
		return
	var a := _pay_question(ex, engine, entry, pid, "echo", "Pay echo %s for %s? (No sacrifices it.)" % [price, ex._name_of(engine, source.object_id)], engine.can_afford(pid, cost))
	if a == "paused":
		return
	_counters(source, "echo", -1)
	if a == "yes" and _pay(engine, pid, cost, 0):
		engine.triggers.fire_object_event(engine, "ECHO_PAID", source, {})
		return
	_sacrifice(engine, source)


## A cost that isn't mana (OracleIr._pay_phrase), `times` over: "paid", "unpaid" or "paused". The bot pays when `keep` is worth more.
static func _pay_other(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, key: String, costs: Array, times: int, prompt: String, keep: GameObject, stake: float = -1.0) -> String:
	var all: Array = []
	for c in costs:
		var more: Dictionary = (c as Dictionary).duplicate()
		if times > 1:
			more["n"] = int(more.get("n", 1)) * times
			if str(more.get("kind", "")) == "mana":
				more["cost"] = str(more["cost"]).repeat(times)
		all.append(more)
	var pay := AbilityEffect.new()
	pay.kind = &"PAY_OPTIONAL"
	pay.params = {"costs": all, "prompt": prompt, "stake": stake if stake >= 0.0 else float(engine.kw._value_of(keep.object_id))}
	return CardEffects._pay_one_of(ex, engine, entry, pid, pay, key)


## Vanishing (CR 702.63) and fading (CR 702.32): count a counter down each upkeep.
static func _countdown(engine: RulesEngine, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var name := str(fx.params.get("counter", "time"))
	var left := int(source.counters.get(name, 0))
	if str(fx.params.get("mode", "vanishing")) == "fading":
		if left <= 0:
			_sacrifice(engine, source)
		else:
			_counters(source, name, -1)
		return
	if left > 0:
		_counters(source, name, -1)
		if left - 1 <= 0:
			_sacrifice(engine, source)


## Cumulative upkeep (CR 702.24): an age counter, then pay the cost once for each.
## "When a player doesn't pay ~'s cumulative upkeep, ...", "Whenever ~'s cumulative upkeep is paid, ... for each {B} or {R} spent this way"
static func _upkeep_told(engine: RulesEngine, source: GameObject, pid: int, paid: bool) -> void:
	var pool: ManaPool = engine.mana.pool(pid)
	source.marks["upkeep_spent"] = pool.spent_amounts.duplicate(true) if paid and pool != null else {}
	RulesEngine.Events.did(engine, pid, "upkeep_paid" if paid else "upkeep_unpaid", {"objs": [source]})


static func _cumulative(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	## (rules that add to or double the counters you put count here too: the new counters are there before you pay, CR 702.24a)
	var age := int(source.counters.get("age", 0)) + (0 if engine.counters_prevented(source, "age") else engine.counters_to_put(source, "age", 1, source.controller_id))
	var base := ManaCost.parse(str(fx.params.get("cost", "")))
	var total := ManaCost.new()
	for _i in age:
		total.absorb(base)
	var life := int(fx.params.get("life", 0)) * age
	var pid := source.controller_id
	var nm := ex._name_of(engine, source.object_id)
	## "Cumulative upkeep—Sacrifice a creature": that many times.
	if fx.params.has("costs"):
		var got := _pay_other(ex, engine, entry, pid, "cu", fx.params["costs"], age, "Cumulative upkeep for %s (age %d): pay, or sacrifice it." % [nm, age], source)
		if got == "paused":
			return
		engine.add_counters(source, "age", 1, pid)
		_upkeep_told(engine, source, pid, got == "paid")
		if got != "paid":
			_sacrifice(engine, source)
		return
	## "Cumulative upkeep—Put two cards from a single graveyard on the bottom of their owner's library": that many times.
	if fx.params.has("yards"):
		var went: Variant = AbilityExecutor.DipperEffects.yard_toll(ex, engine, entry, pid, int(fx.params["yards"]), age, nm)
		if went == null:
			return
		engine.add_counters(source, "age", 1, pid)
		_upkeep_told(engine, source, pid, bool(went))
		if not bool(went):
			_sacrifice(engine, source)
		return
	## "Cumulative upkeep—Gain control of a land you don't control": that many lands, or it can't be paid (CR 702.24a).
	if fx.params.has("grab"):
		var took: Variant = AbilityExecutor.DipperEffects.MerlinEffects.grab(ex, engine, entry, pid, fx.params["grab"], age, nm)
		if took == null:
			return
		engine.add_counters(source, "age", 1, pid)
		_upkeep_told(engine, source, pid, bool(took))
		if not bool(took):
			_sacrifice(engine, source)
		return
	## "Cumulative upkeep—Draw a card" / "—Put a -1/-1 counter on ~": something to do, that many times.
	if fx.params.has("do"):
		var doing := _pay_question(ex, engine, entry, pid, "cu", "Cumulative upkeep for %s: %s, %d time%s? (No sacrifices it.)" % [nm, str(fx.params.get("text", "")), age, "" if age == 1 else "s"], true)
		if doing == "paused":
			return
		engine.add_counters(source, "age", 1, pid)
		_upkeep_told(engine, source, pid, doing == "yes")
		if doing != "yes":
			_sacrifice(engine, source)
			return
		var loader := IrLoader.new()
		for _t in age:
			for d in fx.params["do"]:
				var one: AbilityEffect = loader._effect_from(d)
				if one != null:
					ex._apply(engine, entry, engine.state.objects.get(source.object_id), one)
		return
	engine._pay_act = "cumulative"
	var able := _can_pay(engine, pid, total, life)
	engine._pay_act = ""
	var a := _pay_question(ex, engine, entry, pid, "cu", "Pay cumulative upkeep for %s (age %d)? (No sacrifices it.)" % [nm, age], able)
	if a == "paused":
		return
	engine.add_counters(source, "age", 1, pid)
	engine._pay_act = "cumulative"
	var done := a == "yes" and _pay(engine, pid, total, life)
	engine._pay_act = ""
	_upkeep_told(engine, source, pid, done)
	if done:
		return
	_sacrifice(engine, source)


# --- Cast triggers ----------------------------------------------------------------------------------

## Extort (CR 702.101): pay {W/B}; each opponent loses 1 life and you gain that much.
static func _extort(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var cost := ManaCost.parse("{W/B}")
	var a := _pay_question(ex, engine, entry, pid, "extort", "Extort: pay {W/B} to drain each opponent for 1?", engine.can_afford(pid, cost))
	if a != "yes" or not _pay(engine, pid, cost, 0):
		return
	var gained := 0
	for p in engine.state.players:
		if p.player_id != pid and not p.lost:
			_lose(engine, p.player_id, 1)
			gained += 1
	if gained > 0:
		_gain(engine, pid, gained)
	if engine.sba != null:
		engine.sba.check(engine)


## Madness (CR 702.35) and miracle (CR 702.94): offer to cast the card for its special cost.
static func _cast_offer(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var oid := int(fx.params.get("object_id", 0))
	var obj: GameObject = engine.state.objects.get(oid)
	if obj == null:
		return
	var is_madness := str(fx.kind) == "MADNESS"
	var want_zone := EngineEnums.ZoneId.EXILE if is_madness else EngineEnums.ZoneId.HAND
	if obj.zone != want_zone:
		return
	var pid := entry.controller_id
	var mode := "madness" if is_madness else "miracle"
	var pl: Dictionary = engine.kw.plan(pid, obj, {"mode": mode})
	var ok: bool = bool(pl.ok) and engine.kw.afford(pid, obj, pl.cost)
	var nm := ex._name_of(engine, oid)
	var a := _pay_question(ex, engine, entry, pid, mode, "%s: cast %s for its %s cost?" % [mode.capitalize(), nm, mode], ok)
	if a == "paused":
		return
	if a == "yes" and AbilityExecutor.PlayEffects.cast_asking(ex, engine, entry, pid, oid, {"mode": mode}, false) != "no":
		return
	if is_madness and obj.zone == EngineEnums.ZoneId.EXILE:
		engine.state.zones.move(oid, EngineEnums.ZoneId.GRAVEYARD, obj.owner_id)


## Ward (CR 702.21): counter the spell or ability unless its controller pays.
static func _ward(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var sid := int(fx.params.get("target_stack_id", 0))
	var found: StackEntry = null
	for e in (engine.state.stack as MagicStack).entries:
		if (e as StackEntry).stack_id == sid:
			found = e
	if found == null:
		return
	var payer := found.controller_id
	## Ward—Discard a card / Sacrifice a creature / Pay life equal to its power ...
	if fx.params.has("costs"):
		var what := ex._name_of(engine, found.source_id if found.object_id == 0 else found.object_id)
		var worth := 5.0
		var fo: GameObject = engine.state.objects.get(found.object_id)
		if fo != null and fo.definition is CardDefinition:
			worth = 3.0 + float((fo.definition as CardDefinition).cmc)
		var got := _pay_other(ex, engine, entry, payer, "ward", fx.params["costs"], 1, "Ward: pay, or %s is countered." % what, null, worth)
		if got != "paused":
			entry.choices["fee_paid"] = got == "paid"
		if got != "paid" and got != "paused":
			engine.counter_entry(sid)
		return
	var cost := ManaCost.parse(str(fx.params.get("cost", "")))
	var life := int(fx.params.get("life", 0))
	var parts := PackedStringArray()
	if str(fx.params.get("cost", "")) != "":
		parts.append(str(fx.params["cost"]))
	if life > 0:
		parts.append("%d life" % life)
	var label := " and ".join(parts)
	var ask := "Ward: pay %s or your spell or ability is countered." % label
	if fx.params.has("by"):
		ask = "%s: pay %s or your spell is countered." % [str(fx.params["by"]), label]
	## "Ward—Waterbend {4}"
	if fx.params.has("bend"):
		var bend := int(fx.params["bend"])
		var bent := _pay_question(ex, engine, entry, payer, "ward", "Ward: waterbend %s or your spell or ability is countered. (Artifacts and creatures you tap help to pay for it.)" % label,
			AbilityExecutor.DipperEffects.can_bend(engine, payer, cost, bend))
		if bent != "paused" and not (bent == "yes" and AbilityExecutor.DipperEffects.pay_bend(engine, payer, cost, bend)):
			engine.counter_entry(sid)
		return
	var a := _pay_question(ex, engine, entry, payer, "ward", ask, _can_pay(engine, payer, cost, life))
	if a == "paused":
		return
	## ("Counter target spell unless its controller pays {2}. If they do, surveil 2.")
	entry.choices["fee_paid"] = a == "yes" and _pay(engine, payer, cost, life)
	if bool(entry.choices["fee_paid"]):
		return
	if fx.params.has("to"):
		AbilityExecutor.StackEffects.countered_to(ex, engine, entry, sid, str(fx.params["to"]))
		return
	engine.counter_entry(sid)


# --- Combat keywords -----------------------------------------------------------------------------------

## Enlist (CR 702.154): tap a non-attacking creature to add its power.
static func _enlist(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var pid := source.controller_id
	var cs: CombatState = engine.state.combat as CombatState
	var options: Array = []
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or o.controller_id != pid or o.tapped or o.object_id == source.object_id or not engine.is_creature_now(o):
			continue
		if cs != null and cs.attacker_ids.has(o.object_id):
			continue
		if o.summoned_this_turn and not engine.has_keyword(o, "Haste"):
			continue
		options.append(ex._card_option(engine, int(oid)))
	if options.is_empty():
		return
	var ans := ex._ask(engine, entry, pid, "enlist", "Enlist: tap a creature to add its power to %s." % ex._name_of(engine, source.object_id), options, true)
	if ans.s == "paused":
		return
	var pick := -1
	if ans.s == "picked":
		pick = int(ans.value)
	elif ans.s == "auto":
		var best := -1
		for opt in options:
			var cand: GameObject = engine.state.objects.get(int(opt.value))
			if cand != null and engine.power_of(cand) > best:
				best = engine.power_of(cand)
				pick = int(opt.value)
		if best <= 0:
			pick = -1
	var lent: GameObject = engine.state.objects.get(pick)
	if lent == null:
		return
	lent.tapped = true
	_pump_self(engine, source, engine.power_of(lent), 0, pid)
	if engine.triggers != null:
		engine.triggers._fire(engine, "ENLISTS", source, source, engine.triggers._ctx_for(engine, source))


## Flanking (CR 702.25): blockers without flanking get -1/-1 until end of turn.
static func _flanking(engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	for bid in entry.ctx.get("blocker_ids", []):
		var b: GameObject = engine.state.objects.get(int(bid))
		if b != null and not engine.has_keyword(b, "Flanking") and not (b.definition is CardDefinition and (b.definition as CardDefinition).kw().has("flanking")):
			_pump_self(engine, b, -1, -1, entry.controller_id)
	if engine.sba != null:
		engine.sba.check(engine)


## Rampage N (CR 702.23): +N/+N for each creature blocking it beyond the first.
static func _rampage(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var extra := int(entry.ctx.get("blocker_count", 1)) - 1
	if extra > 0 and source != null:
		var n := int(fx.params.get("n", 1))
		_pump_self(engine, source, n * extra, n * extra, entry.controller_id)


# --- Keyword actions -----------------------------------------------------------------------------------

## Learn (CR 701.48): with no sideboard, the rummage half: discard a card to draw one.
static func _learn(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> void:
	var pid := entry.controller_id
	## "As long as ~ is in your graveyard, if you would learn, you may instead return ~ to the battlefield." (Retriever Phoenix)
	for gid in engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, pid).object_ids.duplicate():
		var bird: GameObject = engine.state.objects.get(gid)
		if bird == null or not (bird.definition is CardDefinition) \
				or not (bird.definition as CardDefinition).abilities.any(func(a: Variant) -> bool: return (a as Ability).kind == &"STATIC" and (a as Ability).static_spec.has("learn_back")):
			continue
		var back := ex._ask_yes_no(engine, entry, pid, "learn_%d" % int(gid), "Return %s to the battlefield instead of learning?" % ex._name_of(engine, int(gid)), [int(gid)])
		if back.s == "paused":
			return
		if back.s == "auto" or (back.s == "picked" and bool(back.value)):
			engine.state.zones.move(int(gid), EngineEnums.ZoneId.BATTLEFIELD, pid)
			return
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	if hand == null or hand.is_empty():
		return
	var options: Array = []
	for oid in hand.object_ids:
		options.append(ex._card_option(engine, int(oid)))
	var ans := ex._ask(engine, entry, pid, "learn", "Learn: discard a card to draw a card? (There's no sideboard to fetch a Lesson from.)", options, true)
	if ans.s == "paused" or ans.s == "declined":
		return
	var pick := int(ans.value) if ans.s == "picked" else -1
	if pick < 0:
		return
	engine.discard_card(pid, pick)
	engine.draw_card(pid)


## Incubate N (CR 701.53): an Incubator artifact token with N +1/+1 counters.
static func _incubate(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	## "Incubate 3 X times."
	for _i in (1 if not fx.params.has("times") else engine.executor._value(engine, entry, engine.executor._own(engine, entry), fx.params["times"])):
		_incubate_once(engine, entry, fx)
		engine.executor.more_tokens(engine, entry.controller_id, TokenCatalog.new().definition_for(TokenCatalog.INCUBATOR)).map(func(o: GameObject) -> void:
			if (o.definition as CardDefinition).name.contains("Incubator"):
				o.counters["+1/+1"] = _incubators(entry, fx))


static func _incubate_once(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var def := TokenCatalog.new().definition_for(TokenCatalog.INCUBATOR)
	var obj: GameObject = engine.state.zones.create(entry.controller_id, EngineEnums.ZoneId.BATTLEFIELD, {
		definition = def, is_token = true, controller_id = entry.controller_id})
	if obj == null:
		return
	obj.counters["+1/+1"] = _incubators(entry, fx)
	engine.state.log.append(EngineEnums.EventType.ZONE_CHANGE, entry.controller_id, {
		from_id = 0, to_id = obj.object_id, from_zone = -1, to_zone = EngineEnums.ZoneId.BATTLEFIELD, linked_from = 0,
	})


static func _incubators(entry: StackEntry, fx: AbilityEffect) -> int:
	var raw_n: Variant = fx.params.get("n", 1)
	return int(entry.ctx.get("exiled_count", 0)) if raw_n is Dictionary else int(raw_n)


static func _incubator_flip(engine: RulesEngine, source: GameObject) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	KeywordActions.transform(engine, source)


## Support N (CR 701.41): a +1/+1 counter on each of up to N other creatures you control (the biggest first).
static func _support(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var picks: Array = []
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o != null and o.controller_id == entry.controller_id and engine.is_creature_now(o) and (source == null or o.object_id != source.object_id):
			picks.append(o)
	picks.sort_custom(func(a, b) -> bool: return engine.power_of(a) > engine.power_of(b))
	for i in mini(int(fx.params.get("n", 1)), picks.size()):
		engine.add_counters(picks[i], "+1/+1", 1, entry.controller_id)


## Manifest (CR 701.40) and cloak (CR 701.58): the top card of your library as a face-down 2/2 creature.
static func _manifest(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var from_hand := str(fx.params.get("from", "")) == "HAND"
	var whose := pid
	## "manifest the top card of that player's library": under your control
	if fx.params.has("whose"):
		var them := engine.executor._players_for(engine, entry, str(fx.params["whose"]))
		if them.is_empty():
			return
		whose = int(them[0])
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND if from_hand else EngineEnums.ZoneId.LIBRARY, whose)
	if lib == null or lib.is_empty():
		return
	var cloak := bool(fx.params.get("cloak", false))
	for _i in maxi(0, engine.executor._value(engine, entry, source, fx.params.get("n", 1))):
		if lib.is_empty():
			break
		var top_id := int(lib.object_ids[0])
		## "Manifest a card from your hand."
		if from_hand:
			var ex := engine.executor
			var which: Dictionary = ex._ask(engine, entry, pid, "manifest_hand", "Put which card onto the battlefield face down?",
				lib.object_ids.map(func(i: int) -> Dictionary: return ex._card_option(engine, i)), false)
			if str(which["s"]) == "paused":
				return
			if str(which["s"]) == "picked":
				top_id = int(which["value"])
		engine.state.entering_face_down = true
		var moved: GameObject = engine.state.zones.move(top_id, EngineEnums.ZoneId.BATTLEFIELD, pid)
		engine.state.entering_face_down = false
		if moved == null:
			continue
		## ("Manifest the top card of your library, then put two +1/+1 counters on it.")
		entry.ctx["last_moved"] = moved.object_id
		moved.face_down = true
		moved.cast_mode = "cloak" if cloak else "manifest"
		if cloak:
			moved.ward_extra = "{2}"


## Fateseal N (CR 701.29): look at the top N cards of an opponent's library; each may go to the bottom.
static func _fateseal(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var opp := -1
	for p in engine.state.players:
		if p.player_id != pid and not p.lost:
			opp = p.player_id
			break
	if opp < 0:
		return
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, opp)
	if lib == null:
		return
	var tops: Array = []
	for i in mini(int(fx.params.get("n", 1)), lib.object_ids.size()):
		tops.append(int(lib.object_ids[i]))
	var away: Array = []
	for i in tops.size():
		var oid: int = tops[i]
		var ans := ex._ask_yes_no(engine, entry, pid, "seal_%d" % i, "Fateseal: put %s on the bottom of its owner's library? (No keeps it on top.)" % ex._name_of(engine, oid), [oid])
		if ans.s == "paused":
			return
		if ans.s == "picked":
			if bool(ans.value):
				away.append(oid)
		else:
			var c: GameObject = engine.state.objects.get(oid)
			if c != null and c.definition is CardDefinition and not (c.definition as CardDefinition).is_land() and (c.definition as CardDefinition).cmc >= 3:
				away.append(oid)
	for oid2 in away:
		engine.put_library_bottom(int(oid2), opp)
