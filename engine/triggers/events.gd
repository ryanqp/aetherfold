extends RefCounted
## Things that happen, told to every permanent whose trigger listens for them (CR 603.2): what the older, one-purpose events of TriggerManager
## don't cover ("Whenever a player attacks you", "... becomes the monarch", "Whenever you put one or more -1/-1 counters on a creature").
##
## A trigger names its event in "on" (or "also_on"), and says which of them it means with
##   who, at        who did it or whom it happened to / the other player (who is attacked, whose library): YOU, OPPONENT, ANY, HOST (the enchanted
##                  player), CHOSEN
##   scope, filter, or_self   what it's about, as everywhere (TriggerManager._scope_ok); no scope at all when it's only about a player
##   or_you         "you or a permanent you control becomes the target"
##   vs_filter      the other thing (the spell that targets it, the creature that was exploited)
##   min, exactly   how many things have to fit;  n_min, n_is: how much it was;  nth [2]: the how-manieth time this turn
##   power_min      the total power of the things that fit
##   is             {"combat": true, "land": false}: facts that have to be so
##   batch          once for all that happens together (ctx.amount: how many)
##   per_one        once for each ("whenever a +1/+1 counter is put on"), not once for all of them
##   about          whose "that player" is: AT (the one attacked), ITS_CONTROLLER (whoever controls the thing); else who did it
##   first_each_turn   only the first time in a turn that something fits
## `says` tells the reader what the words after the event can lean on: "player" (that player), "defender", "count", "amount" (that much).
##
## EV_ATTACK (objs: the attackers), EV_TARGET (objs, players: what a spell or ability aims at), EV_COUNTERS (objs, n, name), EV_LIFE_LOST, EV_PAID_LIFE,
## EV_SEARCH, EV_SHUFFLE, EV_MONARCH, EV_COIN, EV_DIE, EV_DUNGEON, EV_COPIED, EV_ENERGY, EV_MOVED (objs, from, to: cards put into exile or a
## library), EV_DID (is: which keyword action: clash, investigate, forage ...), EV_COUNTERED (objs: the spell), EV_LOST, EV_VOTED (ctx: voted),
## EV_DILEMMA (modes were chosen for a spell or ability), EV_STUNG (a source of theirs dealt damage to a player, or a spell or ability of theirs made them
## lose life), EV_STACKED (a spell or ability was put onto the stack: ctx.spell_stack_id), EV_AIMED (a player chose targets for it).


static func who_ok(w: GameObject, who: String, pid: int) -> bool:
	match who:
		"", "ANY":
			return true
		"YOU":
			return w.controller_id == pid
		"OPPONENT":
			return pid >= 0 and w.controller_id != pid
		"HOST":
			return pid >= 0 and TargetingManager.decode_player(w.attached_to) == pid
		"CHOSEN":
			return pid >= 0 and w.chosen_player == pid
	return false


## `what`: {player, at, objs, players, vs, n, nth, is, watch: cards that aren't on the battlefield and hear what happens to themselves,
## ctx: more for the ability, counts_as: the event name extra-trigger effects know it by}
static func tell(engine: RulesEngine, on: String, what: Dictionary) -> void:
	var tm := engine.triggers
	if tm == null:
		return
	if int(engine.state.told.get("turn", -1)) != engine.state.turn_number:
		engine.state.told = {"turn": engine.state.turn_number}
	var before: Array = engine.state.told.get_or_add(on, [])
	var itself: Array = what.get("watch", [])
	var watchers: Array = tm._battlefield(engine)
	for g in itself:
		if g != null and not watchers.has(g):
			watchers.append(g)
	for raw in watchers:
		var w := raw as GameObject
		var away := itself.has(w) and w.zone != EngineEnums.ZoneId.BATTLEFIELD
		for a in tm._triggered(engine, w, on, away):
			var ab := a as Ability
			if away and str(ab.trigger.get("scope", "")) != "SELF":
				continue
			var fit: Variant = fitting(engine, w, ab, what)
			if fit == null:
				continue
			if bool(ab.trigger.get("first_each_turn", false)) and before.any(func(b: Dictionary) -> bool: return fitting(engine, w, ab, b) != null):
				continue
			_put(engine, w, ab, on, what, fit)
	before.append(what)


## The things of `what` this trigger means, or null when it isn't about that at all.
static func fitting(engine: RulesEngine, w: GameObject, ab: Ability, what: Dictionary) -> Variant:
	var t := ab.trigger
	if not who_ok(w, str(t.get("who", "ANY")), int(what.get("player", -1))) or not who_ok(w, str(t.get("at", "ANY")), int(what.get("at", -1))):
		return null
	## ("whenever you attack" is about all the attackers, "whenever you attack a player" about the ones attacking that player)
	if what.has("whole"):
		var about_one := t.has("at") or t.has("at_is") or t.has("at_type")
		if about_one == bool(what["whole"]) or (about_one and not RulesEngine.AttackTargets.fits(t, str(what.get("kind", "")))):
			return null
	var n := int(what.get("n", 0))
	if n < int(t.get("n_min", 0)) or (t.has("n_is") and n != int(t["n_is"])) or (t.has("nth") and not (t["nth"] as Array).has(int(what.get("nth", 0)))):
		return null
	if t.has("n_of") and not (t["n_of"] as Array).any(func(k: Variant) -> bool: return int(k) == n):
		return null
	if bool(t.get("own_library", false)) and int(what.get("player", -1)) != int(what.get("at", -1)):
		return null
	## ("a spell or ability you control causes one or more cards to be exiled")
	if bool(t.get("by_me", false)) and int(what.get("by", -1)) != w.controller_id:
		return null
	## ("creatures you control and/or creature cards in your graveyard are put into exile": whose they were there)
	if bool(t.get("was_yours", false)) and int(what.get("yours", -1)) != w.controller_id:
		return null
	if t.has("to") and int(what.get("to", -1)) != Query._zone_id(str(t["to"])):
		return null
	if t.has("from") and not (t["from"] as Array).any(func(z: Variant) -> bool: return Query._zone_id(str(z)) == int(what.get("from", -1))):
		return null
	if t.has("name") and str(t["name"]) != "*" and str(t["name"]) != str(what.get("name", "")):
		return null
	for k in t.get("is", {}):
		if bool((what.get("is", {}) as Dictionary).get(k, false)) != bool(t["is"][k]):
			return null
	if t.get("vs_filter") is Dictionary and (not (what.get("vs") is GameObject) or not Query._matches(what["vs"], w, t["vs_filter"])):
		return null
	if t.has("at_is") and not player_is(engine, w, int(what.get("at", -1)), t["at_is"]):
		return null
	var fit: Array = []
	if t.has("scope"):
		for o in what.get("objs", []):
			if o != null and engine.triggers._scope_ok(engine, ab, w, o, (o as GameObject).object_id == w.object_id):
				fit.append(o)
		var many := fit.size()
		if bool(t.get("or_you", false)) and (what.get("players", []) as Array).has(w.controller_id):
			many += 1
		if bool(t.get("or_any_player", false)):
			many += (what.get("players", []) as Array).size()
		if many < maxi(1, int(t.get("min", 1))) or (t.has("exactly") and many != int(t["exactly"])):
			return null
		if t.has("power_min") and fit.reduce(func(sum: int, o: GameObject) -> int: return sum + maxi(0, engine.power_of(o)), 0) < int(t["power_min"]):
			return null
		if bool(t.get("all", false)) and not _nobody_else(engine, w, ab, fit):
			return null
	elif bool(t.get("or_you", false)) and not (what.get("players", []) as Array).has(w.controller_id):
		return null
	return fit


## "Whenever all non-Wall creatures you control attack": is there one that fits and isn't among them?
static func _nobody_else(engine: RulesEngine, w: GameObject, ab: Ability, fit: Array) -> bool:
	for o in engine.triggers._battlefield(engine):
		if (o as GameObject).zone == EngineEnums.ZoneId.BATTLEFIELD and not fit.has(o) and engine.triggers._scope_ok(engine, ab, w, o, o == w):
			return false
	return true


## "attacks the player with the most life or tied for most life", "... the monarch", "... a player who controls eight or more lands"
static func player_is(engine: RulesEngine, w: GameObject, pid: int, want: Dictionary) -> bool:
	if pid < 0 or pid >= engine.state.players.size():
		return false
	if bool(want.get("monarch", false)) and engine.state.monarch_id != pid:
		return false
	if bool(want.get("initiative", false)) and engine.state.initiative_id != pid:
		return false
	if bool(want.get("most_life", false)) and engine.state.players.any(func(p: PlayerState) -> bool: return p.life > engine.state.players[pid].life):
		return false
	if bool(want.get("more_life", false)) and engine.state.players[pid].life <= engine.state.players[w.controller_id].life:
		return false
	if bool(want.get("poisoned", false)) and engine.state.players[pid].poison <= 0:
		return false
	if want.get("controls") is Dictionary:
		var n := 0
		var mine := 0
		for o in engine.triggers._battlefield(engine):
			if (o as GameObject).zone == EngineEnums.ZoneId.BATTLEFIELD and Query._matches(o, w, want["controls"]):
				n += 1 if (o as GameObject).controller_id == pid else 0
				mine += 1 if (o as GameObject).controller_id == w.controller_id else 0
		if n < int(want.get("min", 1)) or (bool(want.get("than_you", false)) and n <= mine):
			return false
	return true


static func _put(engine: RulesEngine, w: GameObject, ab: Ability, on: String, what: Dictionary, fit: Array) -> void:
	var tm := engine.triggers
	var t := ab.trigger
	var each := not bool(t.get("batch", false))
	for o in (fit if each and not fit.is_empty() else [fit[0] if not fit.is_empty() else null]):
		var ctx := {player_id = int(what.get("player", -1)), object_id = (o as GameObject).object_id if o != null else 0,
			amount = int(what["n"]) if what.has("n") else fit.size()}
		if not each:
			ctx["object_ids"] = fit.map(func(f: GameObject) -> int: return f.object_id)
		if what.has("name"):
			ctx["counter"] = str(what["name"])
		## ("If you won, ...": how the clash went)
		if what.has("is"):
			ctx["is"] = what["is"]
		if what.has("at"):
			ctx["defender"] = int(what["at"])
		if each and o != null and bool(what.get("whole", false)):
			RulesEngine.AttackTargets.tell(engine, ctx, (o as GameObject).object_id)
		## ("a creature you control ...: its controller": whoever controls the thing it's about)
		if o != null and str(t.get("about", "")) == "ITS_CONTROLLER":
			ctx["player_id"] = (o as GameObject).controller_id
		if str(t.get("about", "")) == "AT":
			ctx["player_id"] = int(what.get("at", -1))
		ctx.merge(what.get("ctx", {}), true)
		## ("Whenever a +1/+1 counter is put on ~": once for each of them)
		var times := 1
		if bool(t.get("per_one", false)) and what.has("n"):
			times = int(what["n"])
			ctx["amount"] = 1
		for _i in times * tm.trigger_count(engine, str(what.get("counts_as", on)), o, w, ctx):
			if each:
				tm._put_trigger(engine, w, ab, ctx, true)
			else:
				tm._put_together(engine, w, ab, ctx, "%s%d_%s_%d_%d%s" % [on, w.object_id, str(ab.ability_id), engine._zone_seq, _i, str(what.get("apart", ""))])


## Whose spell or ability is being carried out now (-1: nobody's, a cost or a game rule).
static func acting(engine: RulesEngine) -> int:
	return (engine.state.acting.back() as StackEntry).controller_id if not engine.state.acting.is_empty() else -1


## The attackers were declared (CR 508.1): once for them all (`whole`), for "whenever you attack", and once for each player, planeswalker or
## battle attacked, for "whenever you attack a player" and the like.
static func attacked(engine: RulesEngine, attacker: int, attackers: Array) -> void:
	var by := {}
	var all: Array = []
	for aid in attackers:
		var a: GameObject = engine.state.objects.get(int(aid))
		if a != null:
			all.append(a)
			var o := RulesEngine.AttackTargets.thing(engine, a.object_id)
			(by.get_or_add([engine.defender_of(a.object_id), o.object_id if o != null else 0, RulesEngine.AttackTargets.kind_of(engine, o) if o != null else "PLAYER"], []) as Array).append(a)
	if all.is_empty():
		return
	tell(engine, "EV_ATTACK", {"player": attacker, "at": engine.defender_of((all[0] as GameObject).object_id), "objs": all, "counts_as": "YOU_ATTACK", "whole": true})
	for whom in by:
		tell(engine, "EV_ATTACK", {"player": attacker, "at": int(whom[0]), "objs": by[whom], "counts_as": "YOU_ATTACK", "whole": false, "kind": str(whom[2]), "apart": str(whom),
			"ctx": {"attacked_object": int(whom[1]), "attacked_kind": str(whom[2])}})


## A spell or ability has its targets (CR 115.1, 603.2e): once for each of them.
static func aimed(engine: RulesEngine, entry: StackEntry) -> void:
	var objs: Array = []
	var players: Array = []
	var spells: Array = []
	for tid in entry.targets:
		var pid := TargetingManager.decode_player(int(tid))
		if pid >= 0:
			if not players.has(pid):
				players.append(pid)
			continue
		if int(tid) >= GameState.STACK_IDS_FROM and engine.state.stack is MagicStack:
			for on_it in (engine.state.stack as MagicStack).entries:
				var hit := on_it as StackEntry
				var cast: GameObject = engine.state.objects.get(hit.object_id) if hit != null and hit.stack_id == int(tid) and hit.kind == StackEntry.Kind.SPELL else null
				if cast != null and not spells.has(cast):
					spells.append(cast)
			continue
		var o: GameObject = engine.state.objects.get(int(tid))
		if o != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD and not objs.has(o):
			objs.append(o)
	if not spells.is_empty():
		tell(engine, "EV_TARGET_SPELL", {"player": entry.controller_id, "objs": spells})
	if objs.is_empty() and players.is_empty():
		return
	tell(engine, "EV_TARGET", {"player": entry.controller_id, "objs": objs, "players": players, "vs": engine.state.objects.get(entry.object_id if entry.kind == StackEntry.Kind.SPELL else entry.source_id),
		"is": {"spell": entry.kind == StackEntry.Kind.SPELL, "activated": entry.kind == StackEntry.Kind.ACTIVATED, "alone": objs.size() + players.size() == 1,
			"backup": entry.effects.any(func(fx: Variant) -> bool: return fx is AbilityEffect and (fx as AbilityEffect).kind == &"BACKUP")},
		"ctx": {"spell_stack_id": entry.stack_id, "controller_of_source": entry.controller_id}})


## Counters were put on a permanent (CR 122.6: also as it enters with them), by whoever's effect or cost it was.
static func counters_put(engine: RulesEngine, obj: GameObject, name: String, n: int, whose: int = -1) -> void:
	if n <= 0 or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var by := whose if whose >= 0 else acting(engine)
	var doing: StackEntry = engine.state.acting.back() if not engine.state.acting.is_empty() else null
	engine.state.counters_this_turn.append({"obj": obj.object_id, "name": name, "n": n, "controller": obj.controller_id, "by": by, "on": engine.is_creature_now(obj),
		"entry": doing.stack_id if doing != null else 0})
	## (which permanents' abilities put some on it: Cyclopean Tomb takes its own off again)
	if doing != null and doing.kind != StackEntry.Kind.SPELL:
		(obj.marks.get_or_add("laid_by", {}) as Dictionary)[doing.source_id] = true
	tell(engine, "EV_COUNTERS", {"player": by if by >= 0 else obj.controller_id, "objs": [obj], "n": n, "name": name})
	## "Whenever one or more +1/+1 counters are put on ~", "Whenever you put one or more ... on ~" (adapt, support, entering with some too)
	if name == "+1/+1" and engine.triggers != null:
		engine.triggers.fire_object_event(engine, "COUNTERS_PUT", obj, {player_id = obj.controller_id, amount = n, by = by if by >= 0 else obj.controller_id})


## A keyword action or something else a player simply did ("Whenever you investigate", "Whenever you collect evidence").
static func did(engine: RulesEngine, pid: int, what: String, extra: Dictionary = {}) -> void:
	var told := {"player": pid, "is": {what: true}.merged(extra.get("is", {}), true)}
	told.merge(extra)
	tell(engine, "EV_DID", told)
