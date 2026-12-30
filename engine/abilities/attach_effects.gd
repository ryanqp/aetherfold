extends RefCounted

## Attaching Auras, Equipment and Fortifications (CR 301.5, 303.4, 701.3).
##
## Effects (IR):
##   ATTACH {what, to, who, may, n, each_host}   put something on something else. An attachment that can't be there stays where it is (CR 701.3b)
##     what   {"self": true} (left out: ~ itself), {"target": n}, {"targets_from": n} (every target from slot n on), {"each": query},
##            {"trigger_object": true}, {"moved": true}, {"created": true}, or {"choose": query}: picked as it resolves,
##            n of them (1 when left out, -1 "any number")
##     to     the same references, {"attached": true} (what ~ is on), {"player": "TARGET_0" ...}, or {"choose": query}: a creature picked
##            as it resolves; with "another": true one it isn't on now, "same_controller": true one controlled by the same player
##     who    who chooses ("TRIGGER_PLAYER", "CONTROLLER_OF_TARGET_0"), the controller when left out
##     each_host   done for every one of `to` ("for each of those tokens, you may attach an Equipment you control to it")
##     together    one permanent is chosen for all of `what`
##   UNATTACH {what}
##   BECOME_AURA {enchant, end_cost}   ~ is an Aura enchantment that enchants a creature, and nothing else; its controller may pay end_cost to end it
##   RAISE_HOST {target, tapped}       Animate Dead: the creature card ~ is on (or the target) enters under your control and ~ goes on it,
##                                     where it now enchants that creature and no other
## Any effect that puts cards onto the battlefield may carry `onto`, a reference like `to`: they enter attached to it. An Aura that can't be
## there stays in the zone it's in (CR 303.4i); an Equipment enters unattached (CR 301.5e).
##
## An Aura put onto the battlefield without being cast and without being told where goes on what its new controller chooses (CR 303.4f): the
## executor asks between effects (settle). With nothing it could be on it stays where it is (CR 303.4g, ZoneManager.move -> has_home).
##
## Attaching and coming off are events in the game log (ATTACHED, UNATTACHED), written by GameObject.attached_to, for "Whenever ~ becomes
## attached to a creature" and "Whenever ~ becomes unattached from a permanent".
## Preload this file, it has no class name: const AttachEffects := preload("res://engine/abilities/attach_effects.gd").

const KINDS := ["ATTACH", "UNATTACH", "BECOME_AURA", "RAISE_HOST"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
## `onto` said a host, but it's gone: an Aura can't enter.
const NOWHERE := -99


static func run(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if str(fx.kind) == "UNATTACH":
		for a in things(ex, engine, entry, source, fx.params.get("what", {})):
			(a as GameObject).attached_to = 0
		return
	if str(fx.kind) == "BECOME_AURA":
		if source != null and source.zone == BF:
			source.marks["as_aura"] = str(fx.params.get("end_cost", ""))
			source.marks["enchant"] = str(fx.params.get("enchant", "creature"))
		return
	if str(fx.kind) == "RAISE_HOST":
		_raise(engine, entry, source, fx)
		return
	_attach(ex, engine, entry, source, fx)


static func _raise(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.zone != BF:
		return
	var slot := int(fx.params.get("target", -1))
	var card: GameObject = engine.state.objects.get(source.attached_to if slot < 0 else (int(entry.targets[slot]) if slot < entry.targets.size() else 0))
	if card == null or card.zone != EngineEnums.ZoneId.GRAVEYARD:
		return
	var up: GameObject = engine.state.zones.move(card.object_id, BF, entry.controller_id)
	if up == null:
		return
	up.tapped = up.tapped or bool(fx.params.get("tapped", false))
	entry.ctx["last_moved"] = up.object_id
	source.marks["as_aura"] = ""
	source.marks["enchant"] = "creature"
	source.marks["enchant_only"] = up.object_id
	put_on(engine, source, up.object_id)


## Whether what it's on is where it can be enchanted: the battlefield, or a graveyard for "Enchant creature card in a graveyard".
static func at_home(att: GameObject, host: GameObject) -> bool:
	## ("enchant creature put onto the battlefield with ~": Animate Dead can't move to another creature)
	if att.marks.has("enchant_only") and int(att.marks["enchant_only"]) != host.object_id:
		return false
	return host.zone == (EngineEnums.ZoneId.GRAVEYARD if enchants(att).ends_with(" card in a graveyard") else BF)


# --- where something may be ---------------------------------------------------------------------------------------------------------------


static func line_of(engine: RulesEngine, obj: GameObject) -> String:
	if engine.layers != null and obj.zone == BF:
		return engine.layers.line_now(engine.state, obj)
	return (obj.definition as CardDefinition).type_line if obj.definition is CardDefinition else ""


static func is_attachment(line: String) -> bool:
	return line.contains("Aura") or line.contains("Equipment") or line.contains("Fortification")


## Whether this Aura, Equipment or Fortification could be on that permanent or player (CR 301.5, 303.4). `att` may still be a card somewhere
## else, about to enter under `pid`'s control.
static func may_be_on(engine: RulesEngine, att: GameObject, host_id: int, pid: int = -1) -> bool:
	if att == null or host_id == 0 or host_id == att.object_id or not (att.definition is CardDefinition) or att.face_down:
		return false
	var line := line_of(engine, att)
	if not is_attachment(line):
		return false
	var me := pid if pid >= 0 else att.controller_id
	var what := enchants(att)
	var player := TargetingManager.decode_player(host_id)
	if player >= 0:
		return line.contains("Aura") and player < engine.state.players.size() and not engine.state.players[player].lost \
			and (what == "player" or (what == "opponent" and player != me))
	if line.contains("Aura") and what in ["player", "opponent"]:
		return false
	## An Aura that's also a creature can't enchant anything, an Equipment that's also a creature can't equip (CR 303.4d, 301.5c)
	if line.contains("Creature") and not (att.definition as CardDefinition).kw().has("reconfigure"):
		return false
	var host: GameObject = engine.state.objects.get(host_id)
	if host == null or not at_home(att, host) or host.phased_out:
		return false
	if me == att.controller_id:
		return engine.attachment_ok(att, host)
	var was := att.controller_id
	att.controller_id = me
	var ok := engine.attachment_ok(att, host)
	att.controller_id = was
	return ok


## What the "Enchant ..." line of an Aura says ("creature", "player").
static func enchants(att: GameObject) -> String:
	if att.marks.has("enchant"):
		return str(att.marks["enchant"])
	return str((att.definition as CardDefinition).kw().get("enchant", "")) if att.definition is CardDefinition else ""


## Everything this attachment could be on: permanents matching `among`, and players for a Curse.
static func homes(engine: RulesEngine, att: GameObject, pid: int, among: Dictionary = {}) -> Array:
	var out: Array = []
	var bf: Zone = engine.state.zones.get_zone(BF)
	for oid in (bf.object_ids if bf != null else []):
		var o: GameObject = engine.state.objects.get(oid)
		if o != null and may_be_on(engine, att, o.object_id, pid) and (among.is_empty() or Query._matches(o, _seen_by(att, pid), among)):
			out.append(o.object_id)
	if among.is_empty() and enchants(att).ends_with(" card in a graveyard"):
		for gp in engine.state.players:
			var yard: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, gp.player_id)
			for gid in (yard.object_ids if yard != null else []):
				if may_be_on(engine, att, int(gid), pid):
					out.append(int(gid))
	if among.is_empty():
		for p in engine.state.players:
			if may_be_on(engine, att, TargetingManager.encode_player(p.player_id), pid):
				out.append(TargetingManager.encode_player(p.player_id))
	return out


## (whose "you control" the query is about: the player it enters under)
static func _seen_by(att: GameObject, pid: int) -> GameObject:
	if pid < 0 or att.controller_id == pid:
		return att
	var by := GameObject.new()
	by.object_id = att.object_id
	by.controller_id = pid
	by.owner_id = att.owner_id
	by.definition = att.definition
	by.game = att.game
	return by


## Puts it there. False when it can't be there or is there already (CR 701.3b).
static func put_on(engine: RulesEngine, att: GameObject, host_id: int) -> bool:
	if att == null or att.zone != BF or att.attached_to == host_id or not may_be_on(engine, att, host_id):
		return false
	att.attached_to = host_id
	return true


# --- entering attached ---------------------------------------------------------------------------------------------------------------------


static func _engine(gs: GameState) -> RulesEngine:
	return gs.engine.get_ref() as RulesEngine if gs != null and gs.engine != null else null



static func _is_aura(card: GameObject) -> bool:
	return card.definition is CardDefinition and not card.face_down and (card.definition as CardDefinition).type_line.contains("Aura") \
		and not (card.definition as CardDefinition).is_creature()


## CR 303.4g, 303.4i: an Aura that would enter with nothing it can be on doesn't. (An Aura spell knows its target: not asked here.)
static func has_home(gs: GameState, card: GameObject, pid: int) -> bool:
	if card.marks.has("enters_as"):
		var own: Variant = card.definition
		var becomes: Variant = card.marks["enters_as"]
		card.marks.erase("enters_as")
		card.definition = becomes
		var found := has_home(gs, card, pid)
		card.definition = own
		card.marks["enters_as"] = becomes
		return found
	var engine := _engine(gs)
	if engine == null or not _is_aura(card):
		return true
	var me := pid if pid >= 0 else card.controller_id
	if gs.entering_host != 0:
		return may_be_on(engine, card, gs.entering_host, me)
	return not homes(engine, card, me, gs.entering_among).is_empty()


## A permanent has just entered (not as a spell): on the host the effect named, or remembered until its controller has chosen one.
static func entered(gs: GameState, obj: GameObject) -> void:
	var engine := _engine(gs)
	if engine == null or not (obj.definition is CardDefinition) or obj.face_down:
		return
	var aura := _is_aura(obj)
	if gs.entering_host != 0:
		if is_attachment((obj.definition as CardDefinition).type_line) and may_be_on(engine, obj, gs.entering_host):
			obj.attached_to = gs.entering_host
	elif aura or (not gs.entering_among.is_empty() and is_attachment((obj.definition as CardDefinition).type_line)):
		gs.homeless.append(obj.object_id)
		if not gs.entering_among.is_empty():
			obj.marks["host_among"] = gs.entering_among


## Asks where the Auras that just entered go. False while a person is choosing.
static func settle(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> bool:
	while not engine.state.homeless.is_empty():
		var id := int(engine.state.homeless[0])
		var obj: GameObject = engine.state.objects.get(id)
		if obj != null and obj.zone == BF and obj.attached_to == 0:
			var pid := obj.controller_id
			var options := homes(engine, obj, pid, obj.marks.get("host_among", {}))
			var ans := ex._ask(engine, entry, pid, "home_%d" % id, "What is %s attached to?" % ex._name_of(engine, id), _options(ex, engine, options)) \
				if options.size() > 1 else {"s": "auto"}
			if ans.s == "paused":
				return false
			put_on(engine, obj, int(ans.value) if ans.s == "picked" else best_home(engine, obj, pid, options))
		engine.state.homeless.erase(id)
	return true


## An Aura that entered some other way than through an effect being carried out: it goes on the best thing for its controller.
static func settle_alone(engine: RulesEngine, obj: GameObject) -> bool:
	engine.state.homeless.erase(obj.object_id)
	if obj.attached_to != 0 or bool(obj.marks.get("had_host", false)):
		return false
	return put_on(engine, obj, best_home(engine, obj, obj.controller_id, homes(engine, obj, obj.controller_id, obj.marks.get("host_among", {}))))


## The bot's pick: what helps goes on its own best creature, what harms on the opponent's.
static func best_home(engine: RulesEngine, att: GameObject, pid: int, options: Array) -> int:
	var hostile := false
	if line_of(engine, att).contains("Aura"):
		hostile = true
		for a in (att.definition as CardDefinition).abilities:
			for f in (a as Ability).effects:
				if str((f as AbilityEffect).kind) == "AURA_ATTACH" and bool((f as AbilityEffect).params.get("helpful", false)):
					hostile = false
	var best := 0
	var best_score := -10000000
	for id in options:
		var sc := engine.targeting.auto_score(engine, int(id), pid, hostile)
		if sc > best_score:
			best_score = sc
			best = int(id)
	return best


static func _options(ex: AbilityExecutor, engine: RulesEngine, ids: Array) -> Array:
	var out: Array = []
	for id in ids:
		var player := TargetingManager.decode_player(int(id))
		if player >= 0:
			out.append({"value": int(id), "label": str(engine.state.players[player].name), "detail": "Player"})
			continue
		var o := ex._card_option(engine, int(id))
		var obj: GameObject = engine.state.objects.get(int(id))
		if obj != null and obj.zone == BF:
			o["detail"] = "%s's. %s" % [str(engine.state.players[obj.controller_id].name), str(o.get("detail", ""))]
		out.append(o)
	return out


# --- effects -------------------------------------------------------------------------------------------------------------------------------


## What ~ is on, or was on when it was sacrificed or put into the graveyard for its own ability: "Sacrifice ~: Enchanted creature gets ...".
static func host_of(entry: StackEntry, source: GameObject) -> int:
	if source != null and source.zone == BF:
		return source.attached_to
	if entry.ctx.has("self_host"):
		return int(entry.ctx["self_host"])
	## ("Return enchanted creature and all Auras attached to that creature to their owners' hands": ~ was one of them)
	if source != null and source.aura_host_left != 0:
		return source.aura_host_left
	return int(entry.ctx.get("host_was", source.marks.get("was_on", 0) if source != null else 0))


## `onto`: what the cards an effect is about to put onto the battlefield will be attached to.
static func say_where(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, ref: Dictionary) -> void:
	if ref.has("choose"):
		## ("attached to a creature that shares a creature type with that creature")
		engine.state.entering_among = ex._kin(engine, entry, source, ref["choose"])
		return
	var ids := host_ids(ex, engine, entry, source, ref)
	engine.state.entering_host = int(ids[ids.size() - 1]) if not ids.is_empty() else NOWHERE


## The permanents a reference is about.
static func things(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, ref: Dictionary) -> Array:
	if ref.has("targets_from"):
		var out: Array = []
		for i in range(int(ref["targets_from"]), entry.targets.size()):
			var o: GameObject = engine.state.objects.get(int(entry.targets[i]))
			if o != null and o.zone == BF:
				out.append(o)
		return out
	var as_fx := AbilityEffect.new()
	as_fx.kind = &"ATTACH"
	as_fx.params = ref if not ref.is_empty() else {"self": true}
	return ex._affected(engine, entry, source, as_fx)


## The ids "attached to that creature" is about, whether or not they are still on the battlefield.
static func meant(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, ref: Dictionary) -> Array:
	if ref.has("target"):
		return [int(entry.targets[int(ref["target"])])] if int(ref["target"]) < entry.targets.size() else []
	if ref.has("targets_from"):
		return entry.targets.slice(int(ref["targets_from"]))
	if bool(ref.get("self", false)):
		return [source.object_id if source != null else entry.source_id]
	if bool(ref.get("attached", false)):
		return [host_of(entry, source)]
	if bool(ref.get("trigger_object", false)):
		return [int(entry.ctx.get("object_id", 0))]
	return host_ids(ex, engine, entry, source, ref)


## The ids `to` or `onto` names: permanents or one player. ({"choose": ...} is handled by who asks.)
static func host_ids(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, ref: Dictionary) -> Array:
	if ref.has("player"):
		return ex._players_for(engine, entry, str(ref["player"])).map(func(p: Variant) -> int: return TargetingManager.encode_player(int(p)))
	if ref.has("target") and int(ref["target"]) < entry.targets.size() and TargetingManager.decode_player(int(entry.targets[int(ref["target"])])) >= 0:
		return [int(entry.targets[int(ref["target"])])]
	## ("attached to enchanted player")
	if bool(ref.get("attached", false)) and TargetingManager.decode_player(host_of(entry, source)) >= 0:
		return [host_of(entry, source)]
	return things(ex, engine, entry, source, ref).map(func(o: Variant) -> int: return (o as GameObject).object_id)


static func _chooser(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> int:
	if not p.has("who"):
		return entry.controller_id
	var who: Array = ex._players_for(engine, entry, str(p["who"]))
	return int(who[0]) if not who.is_empty() else entry.controller_id


## (who the "you control" of a choice is about)
static func _ref_of(engine: RulesEngine, entry: StackEntry, source: GameObject, pid: int) -> GameObject:
	if source != null and source.controller_id == pid:
		return source
	var by := GameObject.new()
	by.object_id = source.object_id if source != null else 0
	by.controller_id = pid
	by.owner_id = pid
	by.game = weakref(engine.state)
	by.attached_to = source.attached_to if source != null else 0
	return by


static func _attach(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p := fx.params
	var to: Dictionary = p.get("to", {})
	var what: Dictionary = p.get("what", {})
	var pid := _chooser(ex, engine, entry, p)
	var key := "attached_%d" % entry.cursor
	if not entry.ctx.has(key):
		entry.ctx[key] = 0
	entry.ctx["attached_now"] = entry.ctx[key]
	if not to.has("choose"):
		var hosts := host_ids(ex, engine, entry, source, to)
		if hosts.size() > 1 and not bool(p.get("each_host", false)):
			hosts = [hosts[hosts.size() - 1]]
		for h in hosts:
			if what.has("choose"):
				if not _choose_what(ex, engine, entry, source, p, pid, int(h), key):
					return
			else:
				for a in things(ex, engine, entry, source, what):
					_done(entry, key, a, put_on(engine, a, int(h)))
		return
	## "attach it to a creature you control", "for each Aura you control, you may attach it to a creature you control"
	var atts := things(ex, engine, entry, source, what)
	if bool(p.get("together", false)):
		_all_to_one(ex, engine, entry, source, p, pid, atts, key)
		return
	for a2 in atts:
		var att := a2 as GameObject
		var link := "host_%d_%d" % [entry.cursor, att.object_id]
		var ref := _ref_of(engine, entry, source, pid)
		var on: GameObject = engine.state.objects.get(att.attached_to) if att.attached_to > 0 else null
		var ids := homes(engine, att, -1, {}).filter(func(id: int) -> bool:
			var o: GameObject = engine.state.objects.get(id)
			return id != att.attached_to and o != null and Query._matches(o, ref, to["choose"]) \
				and (not bool(to.get("same_controller", false)) or (on != null and o.controller_id == on.controller_id)))
		if ids.is_empty() and not entry.choices.has(link):
			continue
		var ans := ex._ask(engine, entry, pid, link, "Attach %s to which permanent?" % ex._name_of(engine, att.object_id), _options(ex, engine, ids), bool(p.get("may", false)))
		if ans.s == "paused":
			return
		if ans.s == "declined":
			continue
		var chosen := int(ans.value) if ans.s == "picked" else best_home(engine, att, pid, ids)
		_done(entry, key, att, put_on(engine, att, chosen))


## "Attach all Auras enchanting target permanent to another permanent with the same controller": one place for all of them; those that can't be
## there stay where they are (CR 701.3b).
static func _all_to_one(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, pid: int, atts: Array, key: String) -> void:
	var to: Dictionary = p["to"]
	var ref := _ref_of(engine, entry, source, pid)
	var ids: Array = []
	var first := 0
	for a in atts:
		var att := a as GameObject
		first = att.object_id if first == 0 else first
		var on: GameObject = engine.state.objects.get(att.attached_to) if att.attached_to > 0 else null
		for id in homes(engine, att, -1, {}):
			var o: GameObject = engine.state.objects.get(int(id))
			if int(id) != att.attached_to and not ids.has(int(id)) and o != null and Query._matches(o, ref, to["choose"]) \
					and (not bool(to.get("same_controller", false)) or (on != null and o.controller_id == on.controller_id)):
				ids.append(int(id))
	var link := "host_all_%d" % entry.cursor
	if ids.is_empty() and not entry.choices.has(link):
		return
	var ans := ex._ask(engine, entry, pid, link, "Attach them to which permanent?", _options(ex, engine, ids), bool(p.get("may", false)))
	if ans.s in ["paused", "declined"]:
		return
	var chosen := int(ans.value) if ans.s == "picked" else best_home(engine, engine.state.objects[first], pid, ids)
	for a2 in atts:
		_done(entry, key, a2, put_on(engine, a2, chosen))


## "attach an Equipment you control to it", "attach any number of Equipment you control to it". False while a person is choosing.
static func _choose_what(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, pid: int, host: int, key: String) -> bool:
	var what: Dictionary = p["what"]
	var n := int(what.get("n", 1))
	var may := bool(p.get("may", false)) or n < 0
	var i := 0
	while n < 0 or i < n:
		var link := "gear_%d_%d_%d" % [entry.cursor, host, i]
		i += 1
		var ref := _ref_of(engine, entry, source, pid)
		var ids: Array = []
		var bf: Zone = engine.state.zones.get_zone(BF)
		for oid in bf.object_ids:
			var o: GameObject = engine.state.objects.get(oid)
			if o != null and o.attached_to != host and Query._matches(o, ref, what["choose"]) and may_be_on(engine, o, host):
				ids.append(int(oid))
		if ids.is_empty() and not entry.choices.has(link):
			break
		var ans := ex._ask(engine, entry, pid, link, "Attach what to %s?%s" % [ex._name_of(engine, host), "" if n == 1 else " (Decline when you're done.)"], _options(ex, engine, ids), may)
		if ans.s == "paused":
			return false
		if ans.s == "declined":
			break
		var id := int(ans.value) if ans.s == "picked" else _best_gear(engine, ids)
		## (the bot doesn't move what is already on another creature of its own)
		if id == 0:
			break
		var att: GameObject = engine.state.objects.get(id)
		_done(entry, key, att, put_on(engine, att, host))
	return true


static func _best_gear(engine: RulesEngine, ids: Array) -> int:
	var best := 0
	var best_mv := -1
	for id in ids:
		var o: GameObject = engine.state.objects.get(int(id))
		if o.attached_to == 0 and (o.definition as CardDefinition).cmc > best_mv:
			best_mv = (o.definition as CardDefinition).cmc
			best = int(id)
	return best


## ("If you do, ...", "that Equipment")
static func _done(entry: StackEntry, key: String, att: GameObject, yes: bool) -> void:
	if not yes:
		return
	entry.ctx[key] = int(entry.ctx[key]) + 1
	entry.ctx["attached_now"] = entry.ctx[key]
	entry.ctx["last_attached"] = att.object_id
