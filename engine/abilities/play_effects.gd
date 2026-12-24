extends RefCounted

## Playing cards an ability just exiled, whoever owns them (CR 305, 601.3, 611.2):
##   PERMIT       "Until the end of your next turn, you may play that card.": each card gets a permission in marks["permits"] (it is gone as
##                soon as the card moves, CR 400.7)
##     cards      IT (the cards the last effect exiled) or ALL (every card this ability exiled)
##     who        CONTROLLER, OWNER (the card's owner) or another AbilityExecutor._players_for word
##     until      TURN, NEXT_TURN (the end of your next turn), NEXT_BEGIN (your next turn), NEXT_COMBAT (the end of combat on it), NEXT_END (your
##                next end step), NEXT_UPKEEP, EXILED (as long as it stays there), SOURCE (as long as you control ~) or ANOTHER (until you exile
##                another card with ~); later: only from the next turn on ("during your next turn")
##     cast_only  spells, not lands; filter: only these cards; n: only that many of them; cond: only while this holds; flash
##     free       without paying its mana cost; life: pay life equal to its mana value instead; any: COLOR or TYPE of mana may be spent;
##                extra: "{2}" more (extra_theirs: only for opponents); instead: "{3}" rather than its mana cost
##     exile_after  "if that spell would be put into a graveyard, exile it instead" (IS: only an instant or sorcery)
##   CAST_EXILED  "You may cast that card without paying its mana cost.": cast now, while the ability resolves (CR 608.2g)
##     n / any    how many ("any number of spells from among them"), total_mv: of that much mana value together, lands: a land is played,
##     pay        for its mana cost (or with life, any)
##   EXILED_REST  those cards still in exile go to the BOTTOM of their owner's library in a random order, or to HAND, GRAVEYARD or BATTLEFIELD
##   EXILE_UNTIL  exile cards from the top of WHO's library until one matches `filter` (or until their mana values are total_mv or more)
##   PICK_EXILED  "Choose one of them.": what follows is about the chosen card (n: how many, all, random, may: or none)
##   COPY_CARD    copies those cards (times: that many copies of each) for a CAST_EXILED: "you may cast the copy"; copies not cast cease to exist
##   SUSPEND_CARD those cards get n time counters and, if they don't have it, suspend
##   EXILE_FROM   WHO exiles n cards (all, any number, random; may: or none) that match `filter` from `zones` (HAND, GRAVEYARD), chosen by them;
##                face_down; until_leaves: until ~ leaves the battlefield (CR 610.3)
##   PROCESS      put n cards your opponents own from exile into their graveyards
##   LOOK_AT      look at the top n cards of a library, for "you may cast a spell from among them ... Put the rest on the bottom"
## `cards` can also be WITH (all cards exiled with this permanent), TARGET_n (a targeted card in a graveyard or exile), YARD:<whose> or
## HANDS:<whose> (the graveyard or hand of an AbilityExecutor._players_for word: "you may cast an instant or sorcery spell from your graveyard"),
## MILLED (the cards this ability milled, still in a graveyard) or LOOKED (what LOOK_AT showed, still in the library).
## Any effect can also be gated by if_exiled / if_not_exiled: {filter} (the card exiled just before).
## Preload this file, it has no class name: const PlayEffects := preload("res://engine/abilities/play_effects.gd").

const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
const RIDERS := ["cast_only", "free", "life", "any", "extra", "extra_theirs", "instead", "exile_after", "cond", "flash", "later"]


static func run(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	match str(fx.kind):
		"PERMIT":
			_permit(ex, engine, entry, source, fx.params)
		"CAST_EXILED":
			_cast_exiled(ex, engine, entry, source, fx.params)
		"EXILED_REST":
			_rest(ex, engine, entry, fx.params)
		"EXILE_UNTIL":
			_exile_until(ex, engine, entry, source, fx.params)
		"PICK_EXILED":
			_choose(ex, engine, entry, source, fx.params)
		"COPY_CARD":
			_copy(ex, engine, entry, source, fx.params)
		"EXILE_FROM":
			_exile_from(ex, engine, entry, source, fx.params)
		"PROCESS":
			_process(ex, engine, entry, fx.params)
		"LOOK_AT":
			var seen: Array = []
			for pid in ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
				seen.append_array(engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, int(pid)).object_ids.slice(0, maxi(0, ex._value(engine, entry, source, fx.params.get("n", 1)))))
			entry.ctx["looked"] = seen
		"SUSPEND_CARD":
			## (CR 702.62b: suspended is a card in exile that has suspend and a time counter)
			for c in _cards(ex, engine, entry, str(fx.params.get("cards", "IT"))):
				(c as GameObject).counters["time"] = int((c as GameObject).counters.get("time", 0)) + ex._value(engine, entry, source, fx.params.get("n", 1))
				var own_suspend: bool = engine.kw.kw_of(c).has("suspend")
				if own_suspend or not bool(fx.params.get("has", false)):
					(c as GameObject).cast_mode = "suspend"


## AbilityExecutor keeps which cards each effect exiled: ctx["just_exiled"] (the last effect that did) and ctx["all_exiled"].
static func remember(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect, made_from: int) -> void:
	if str(fx.kind) in ["PERMIT", "CAST_EXILED", "EXILED_REST"]:
		return
	## (a token given "When ~ leaves the battlefield, return the exiled card ...": that card is linked to the token, CR 607.2a)
	if str(fx.kind) == "CREATE_TOKEN" and str(fx.params).contains("the exiled card"):
		for tid in entry.ctx.get("created_ids", []):
			if int(tid) >= made_from:
				for xid in entry.ctx.get("just_exiled", []):
					if engine.state.objects.has(int(xid)):
						(engine.state.objects[int(xid)] as GameObject).marks["exiled_with"] = int(tid)
		return
	var gone: Array = []
	for id in range(made_from, engine.state.next_object_id):
		var o: GameObject = engine.state.objects.get(id)
		if o != null and o.zone == EXILE and not o.spell_copy:
			gone.append(id)
	if gone.is_empty():
		return
	(entry.ctx.get_or_add("all_exiled", []) as Array).append_array(gone)
	for id in gone:
		(entry.ctx.get_or_add("all_defs", []) as Array).append((engine.state.objects[id] as GameObject).definition)
	## ("cards exiled with ~", CR 607.2a)
	var src: GameObject = engine.state.objects.get(entry.source_id)
	if src != null and src.zone == EngineEnums.ZoneId.BATTLEFIELD:
		for id in gone:
			(engine.state.objects[id] as GameObject).marks.get_or_add("exiled_with", entry.source_id)
	if str(fx.kind) == "EXILE_UNTIL":
		return
	## ("exile cards from the top of your library until you exile a nonland card. You may cast that card": the last one)
	if str(fx.kind) == "EXILE_UNTIL_NONLAND":
		gone = [int(entry.ctx["last_moved"])] if gone.has(int(entry.ctx.get("last_moved", 0))) else []
	## (an effect that waited for an answer in between did both parts)
	if int(entry.ctx.get("exiled_at", -1)) == entry.cursor:
		gone = (entry.ctx["just_exiled"] as Array) + gone
	_just(engine, entry, gone)


## Whether a card in exile was put there with this permanent ("cards exiled with ~", CR 607.2a).
static func is_with(card: GameObject, src: GameObject) -> bool:
	return int(card.marks.get("exiled_with", 0)) == src.object_id or src.imprinted.has(card.object_id) or src.hideaway_card == card.object_id


## "{T}, Exile a creature card from your graveyard: Discover X, where X is the mana value of the exiled card."
static func paid_with(engine: RulesEngine, entry: StackEntry, ids: Array) -> void:
	_just(engine, entry, ids)
	entry.ctx.erase("exiled_at")
	entry.ctx["all_exiled"] = ids.duplicate()
	entry.ctx["all_defs"] = (entry.ctx["exiled_defs"] as Array).duplicate()


## "You may put a card an opponent owns from exile into that player's graveyard." (all n of them, or none)
static func _process(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	var open: Array = []
	for pid in engine.state.players.size():
		if pid != entry.controller_id:
			open.append_array(engine.state.zones.get_zone(EXILE, pid).object_ids)
	open = open.filter(func(id: int) -> bool: return engine.state.objects.has(id) and not (engine.state.objects[id] as GameObject).spell_copy)
	var n := int(p.get("n", 1))
	if open.size() < n:
		return
	var go: Array = []
	for i in n:
		var left := open.filter(func(id: int) -> bool: return not go.has(id))
		var ans := ex._ask(engine, entry, entry.controller_id, "proc_%d_%d" % [entry.cursor, i], "Choose a card an opponent owns in exile to put into their graveyard.",
			left.map(func(id: int) -> Dictionary: return ex._card_option(engine, id)))
		if ans.s == "paused":
			return
		go.append(int(ans.value) if ans.s == "picked" else int(left[0]))
	for id in go:
		if engine.state.objects.has(int(id)):
			engine.state.zones.move(int(id), GRAVEYARD, (engine.state.objects[int(id)] as GameObject).owner_id)


static func _just(engine: RulesEngine, entry: StackEntry, ids: Array) -> void:
	entry.ctx["just_exiled"] = ids
	entry.ctx["exiled_at"] = entry.cursor
	entry.ctx["exiled_defs"] = ids.map(func(id: Variant) -> Variant: return (engine.state.objects[int(id)] as GameObject).definition if engine.state.objects.has(int(id)) else null)


## "that card's mana value" (of several: together), also after it was cast
static func mana_value(entry: StackEntry) -> int:
	var n := 0
	for d in entry.ctx.get("exiled_defs", []):
		n += (d as CardDefinition).cmc if d is CardDefinition else 0
	return n


## "the exiled card's power", "the greatest mana value among cards exiled this way", "for each creature card exiled this way":
## {stat: count, mv, power, toughness; max: the greatest instead of all together; cards: IT, ALL, WITH; query}
static func amount(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> int:
	var which := str(d.get("cards", "IT"))
	var ids: Array = []
	var defs: Array = []
	if which == "WITH":
		for c in _cards(ex, engine, entry, which):
			ids.append((c as GameObject).object_id)
			defs.append((c as GameObject).definition)
	else:
		ids = entry.ctx.get("all_exiled" if which == "ALL" else "just_exiled", [])
		defs = entry.ctx.get("all_defs" if which == "ALL" else "exiled_defs", [])
	var ghost := GameObject.new()
	ghost.zone = EXILE
	ghost.owner_id = entry.controller_id
	ghost.controller_id = entry.controller_id
	var ref := ex._ref(entry, source)
	var total := 0
	for i in mini(ids.size(), defs.size()):
		var def := defs[i] as CardDefinition
		if def == null:
			continue
		ghost.definition = def
		if not Query._matches(ghost, ref, d.get("query", {})):
			continue
		var n := 1
		var o: GameObject = engine.state.objects.get(int(ids[i]))
		match str(d.get("stat", "count")):
			"mv":
				n = def.cmc
			"power":
				n = engine.power_of(o) if o != null and o.zone == EXILE and not o.face_down else (int(def.power) if def.power.is_valid_int() else 0)
			"toughness":
				n = engine.toughness_of(o) if o != null and o.zone == EXILE and not o.face_down else (int(def.toughness) if def.toughness.is_valid_int() else 0)
		total = maxi(total, n) if bool(d.get("max", false)) else total + n
	return total


## "the exiled card's owner"
static func owners(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> Array:
	var out: Array = []
	for c in _cards(ex, engine, entry, "IT" if entry.ctx.has("just_exiled") else "WITH"):
		var pid := (c as GameObject).owner_id
		if not out.has(pid) and pid >= 0 and pid < engine.state.players.size() and not engine.state.players[pid].lost:
			out.append(pid)
	return out


## "If it's a nonland card, ..." / "Otherwise, ...": the card exiled just before (its answer doesn't change once it was cast).
static func gate(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, params: Dictionary) -> bool:
	var defs: Array = entry.ctx.get("exiled_defs", [])
	if defs.is_empty() or not (defs[0] is CardDefinition):
		return false
	var ghost := GameObject.new()
	ghost.definition = defs[0]
	ghost.zone = EXILE
	ghost.owner_id = entry.controller_id
	ghost.controller_id = entry.controller_id
	var ref := ex._ref(entry, source)
	var filt := _settled(ex, engine, entry, source, params.get("if_exiled", params.get("if_not_exiled", {})))
	## ("If you exiled a land card this way": any of them)
	var any := false
	for d in defs:
		ghost.definition = d
		any = any or (d is CardDefinition and Query._matches(ghost, ref, filt))
	return any == params.has("if_exiled")


static func _cards(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, which: String) -> Array:
	var out: Array = []
	if which.begins_with("YARD:") or which.begins_with("HANDS:"):
		var zone := GRAVEYARD if which.begins_with("YARD:") else EngineEnums.ZoneId.HAND
		for p in ex._players_for(engine, entry, which.get_slice(":", 1)):
			for oid in engine.state.zones.get_zone(zone, int(p)).object_ids:
				if engine.state.objects.has(oid):
					out.append(engine.state.objects[oid])
		return out
	## (the cards a SHOW effect showed, PileEffects)
	if which.begins_with("SHOWN"):
		for id in entry.ctx.get("shown_picked" if which == "SHOWN_PICKED" else "shown", []):
			var there: GameObject = engine.state.objects.get(int(id))
			if there != null and there.zone == EngineEnums.ZoneId.LIBRARY:
				out.append(there)
		return out
	if which in ["MILLED", "LOOKED"]:
		for c in entry.ctx.get("milled_cards" if which == "MILLED" else "looked", []):
			var seen: GameObject = c if c is GameObject else engine.state.objects.get(int(c))
			if seen != null and engine.state.objects.get(seen.object_id) == seen and seen.zone == (GRAVEYARD if which == "MILLED" else EngineEnums.ZoneId.LIBRARY):
				out.append(seen)
		return out
	## (the card a cost exiled itself: "Exile ~ from your hand: ... You may cast ~ for as long as it remains exiled.")
	if which == "SELF_NOW":
		var me: GameObject = engine.state.objects.get(int(entry.ctx.get("self_now", 0)))
		return [me] if me != null and me.zone == EXILE else []
	if which.begins_with("TARGET_"):
		var at := int(which.substr(7))
		var t: GameObject = engine.state.objects.get(int(entry.targets[at])) if at < entry.targets.size() else null
		return [t] if t != null and t.zone in [EXILE, GRAVEYARD] else []
	if which == "WITH":
		var src: GameObject = engine.state.objects.get(entry.source_id)
		var ids := [entry.source_id, int(entry.ctx.get("old_id", entry.source_id))]
		## ("When ~ leaves the battlefield, ... the exiled card": exiled by the permanent it was)
		if src != null and src.zone != EngineEnums.ZoneId.BATTLEFIELD and src.linked_from != 0:
			ids.append(src.linked_from)
		for p in engine.state.players.size():
			for oid in engine.state.zones.get_zone(EXILE, p).object_ids:
				var x: GameObject = engine.state.objects.get(oid)
				if x != null and not x.spell_copy and (ids.has(int(x.marks.get("exiled_with", 0))) or (src != null and (src.imprinted.has(oid) or src.hideaway_card == oid))):
					out.append(x)
		return out
	for id in entry.ctx.get("all_exiled" if which == "ALL" else "just_exiled", []):
		var o: GameObject = engine.state.objects.get(int(id))
		if o != null and o.zone == EXILE and not out.has(o):
			out.append(o)
	return out


static func _permit(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var until := str(p.get("until", "TURN"))
	var cards := _cards(ex, engine, entry, str(p.get("cards", "IT")))
	if until == "ANOTHER" and not cards.is_empty():
		_end(engine.state, func(pm: Dictionary) -> bool: return str(pm["until"]) == "ANOTHER" and int(pm["source"]) == entry.source_id)
	var pool := {"left": ex._value(engine, entry, source, p["n"])} if p.has("n") else {}
	var filt := _settled(ex, engine, entry, source, p.get("filter", {}))
	for c in cards:
		var o: GameObject = c
		if not Query._matches(o, ex._ref(entry, source), filt):
			continue
		var who: Array = [o.owner_id] if str(p.get("who", "")) == "OWNER" else ex._players_for(engine, entry, str(p.get("who", "CONTROLLER")))
		for pid in who:
			var pm := {"pid": int(pid), "until": until, "turn": engine.state.turn_number, "late": engine.state.step in [EngineEnums.Step.END, EngineEnums.Step.CLEANUP],
				"source": entry.source_id, "holder": entry.controller_id}
			for k in RIDERS:
				if p.has(k):
					pm[k] = p[k]
			## ("Until your next end step, each player may play the card they exiled this way": yours, not theirs)
			if bool(p.get("yours", false)):
				pm["clock"] = entry.controller_id
			if p.has("n"):
				pm["pool"] = pool
			(o.marks.get_or_add("permits", []) as Array).append(pm)


## A filter whose numbers are worked out now ({"limits": {"mv_max": <amount>}}: "with mana value X or less").
static func _settled(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, filt: Dictionary) -> Dictionary:
	if not filt.has("limits") and not filt.has("named_now"):
		return filt
	var out := filt.duplicate()
	## ("with that name", "with the chosen name")
	if out.has("named_now"):
		var said := str(entry.ctx.get("named", source.chosen_name if source != null else ""))
		out.erase("named_now")
		out["name"] = said if said != "" else "?"
	out.erase("limits")
	for k in filt.get("limits", {}):
		var v := ex._value(engine, entry, source, filt["limits"][k])
		if str(k) == "mv_below":  ## ("with mana value less than ...")
			out["mv_max"] = v - 1
		else:
			out[k] = v
	return out


## Does this card (or the copy of one that may be cast now) fit?
static func _fits(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, c: GameObject, filt: Dictionary) -> bool:
	if filt.is_empty():
		return true
	var o := c
	if c.spell_copy:
		o = GameObject.new()
		o.definition = c.definition
		o.zone = EXILE
		o.owner_id = c.owner_id
		o.controller_id = c.owner_id
	return Query._matches(o, ex._ref(entry, source), filt)


## "You may play lands and cast spells from among cards exiled with ~." on a permanent `pid` controls (a static ability), as a permission.
static func _standing(engine: RulesEngine, pid: int, obj: GameObject) -> Dictionary:
	var src: GameObject = engine.state.objects.get(int(obj.marks.get("exiled_with", 0)))
	if src == null or src.zone != EngineEnums.ZoneId.BATTLEFIELD or not (src.definition is CardDefinition) or not (obj.definition is CardDefinition) \
			or engine.layers.loses_abilities(engine.state, src):
		return {}
	for a in (src.definition as CardDefinition).abilities:
		var ab := a as Ability
		if ab == null or ab.kind != &"STATIC" or not ab.static_spec.has("play_exiled_with"):
			continue
		var sp: Dictionary = ab.static_spec
		if src.controller_id != pid or not engine.layers.condition_met(engine.state, src, sp.get("condition", {})) or not Query._matches(obj, src, sp.get("filter", {})):
			continue
		var land := (obj.definition as CardDefinition).is_land()
		if (land and bool(sp.get("cast_only", false))) or (bool(sp.get("own", false)) and obj.owner_id != pid):
			continue
		var pm := {"pid": pid, "until": "SOURCE", "turn": 0, "source": src.object_id, "holder": pid}
		for k in ["any", "flash", "free"]:
			if sp.has(k):
				pm[k] = sp[k]
		return pm
	return {}


## The permission `pid` has to play this card from exile (or a graveyard), {} when there is none (a free one first).
static func allowed(engine: RulesEngine, pid: int, obj: GameObject) -> Dictionary:
	if obj == null or (not obj.zone in [EXILE, GRAVEYARD] and not obj.marks.has("permits")):
		return {}
	var best := _standing(engine, pid, obj) if obj.zone == EXILE and obj.marks.has("exiled_with") else {}
	for raw in obj.marks.get("permits", []):
		var pm: Dictionary = raw
		if not obj.zone in [EXILE, GRAVEYARD] and str(pm["until"]) != "NOW":
			continue
		if int(pm["pid"]) != pid or not (obj.definition is CardDefinition) or (pm.has("pool") and int((pm["pool"] as Dictionary)["left"]) <= 0):
			continue
		if bool(pm.get("cast_only", false)) and (obj.definition as CardDefinition).is_land():
			continue
		if bool(pm.get("later", false)) and (engine.state.turn_number <= int(pm["turn"]) or engine.state.active_player_id != pid):
			continue
		var src: GameObject = engine.state.objects.get(int(pm["source"]))
		if str(pm["until"]) == "SOURCE" and (src == null or src.zone != EngineEnums.ZoneId.BATTLEFIELD or src.controller_id != int(pm["holder"])):
			continue
		if pm.has("cond"):
			if src == null:
				src = GameObject.new()
				src.controller_id = int(pm["holder"])
				src.owner_id = int(pm["holder"])
			if not engine.layers.condition_met(engine.state, src, pm["cond"]):
				continue
		if best.is_empty() or bool(pm.get("free", false)):
			best = pm
	return best


## The permission was used: `spell` is the spell cast with it (none for a land).
static func used(pm: Dictionary, spell: GameObject = null) -> void:
	if pm.has("pool"):
		(pm["pool"] as Dictionary)["left"] = int((pm["pool"] as Dictionary)["left"]) - 1
	var after := str(pm.get("exile_after", ""))
	var def := spell.definition as CardDefinition if spell != null and spell.definition is CardDefinition else null
	if after == "true" or (after == "IS" and def != null and (def.is_instant() or def.is_sorcery())):
		spell.marks["spell goes to exile"] = true


## Every card in this player's exile (or graveyard), and those in others' they may play.
static func in_reach(engine: RulesEngine, pid: int, zone: int = EXILE) -> Array:
	var out: Array = []
	for p in engine.state.players.size():
		var z: Zone = engine.state.zones.get_zone(zone, p)
		for oid in (z.object_ids if z != null else []):
			var o: GameObject = engine.state.objects.get(oid)
			if p == pid or (engine.can_play_from_exile(pid, o) if zone == EXILE else not allowed(engine, pid, o).is_empty()):
				out.append(oid)
	return out


## What it costs with this permission: `base` is its mana cost.
static func price(pm: Dictionary, pid: int, base: ManaCost) -> ManaCost:
	var cost := ManaCost.new() if bool(pm.get("free", false)) or bool(pm.get("life", false)) else base
	if pm.has("instead"):
		cost = ManaCost.parse(str(pm["instead"]))
	if pm.has("extra") and (not bool(pm.get("extra_theirs", false)) or pid != int(pm["holder"])):
		cost = cost.duplicate_cost()
		cost.absorb(ManaCost.parse(str(pm["extra"])))
	return cost


## "... and mana of any type can be spent to cast it": every colored (TYPE: and colorless) symbol is paid like generic mana (CR 609.4b).
static func loosen(pm: Dictionary, cost: ManaCost) -> ManaCost:
	if str(pm.get("any", "")) == "":
		return cost
	var out := ManaCost.new()
	out.generic = cost.generic + cost.w + cost.u + cost.b + cost.r + cost.g + cost.hybrid.size()
	if str(pm["any"]) == "TYPE":
		out.generic += cost.colorless
	else:
		out.colorless = cost.colorless
	out.x = cost.x
	return out


static func label(pm: Dictionary, def: CardDefinition) -> String:
	var more := " (+%s)" % str(pm["extra"]) if pm.has("extra") else ""
	if bool(pm.get("free", false)):
		return "Cast without paying its mana cost" + more
	if bool(pm.get("life", false)):
		return "Cast by paying %d life" % def.cmc + more
	if pm.has("instead"):
		return "Cast by paying %s" % str(pm["instead"])
	return "Cast %s%s%s" % [def.mana_cost, more, ", with any mana" if str(pm.get("any", "")) != "" else ""]


static func detail(pm: Dictionary) -> String:
	return "You may play it from here %s" % {"TURN": "until the end of the turn", "NEXT_TURN": "until the end of your next turn", "NEXT_BEGIN": "until your next turn",
		"NEXT_COMBAT": "until the end of combat on your next turn", "NEXT_END": "until your next end step", "NEXT_UPKEEP": "until your next upkeep",
		"EXILED": "for as long as it stays exiled", "SOURCE": "for as long as you control what exiled it",
		"ANOTHER": "until another card is exiled this way"}.get(str(pm.get("until", "")), "")


## Permissions that end now: `step` is the step that begins (CLEANUP ends the turn, CR 514.2).
static func expire(st: GameState, step: int) -> void:
	if not step in [EngineEnums.Step.UNTAP, EngineEnums.Step.UPKEEP, EngineEnums.Step.POSTCOMBAT_MAIN, EngineEnums.Step.END, EngineEnums.Step.CLEANUP]:
		return
	var turn := st.turn_number
	var active := st.active_player_id
	_end(st, func(pm: Dictionary) -> bool:
		var next := turn > int(pm["turn"]) and int(pm.get("clock", pm["pid"])) == active
		match str(pm["until"]):
			"TURN":
				return step == EngineEnums.Step.CLEANUP
			"NEXT_TURN":
				return step == EngineEnums.Step.CLEANUP and next
			"NEXT_BEGIN":
				return next
			"NEXT_COMBAT":
				return next and step in [EngineEnums.Step.POSTCOMBAT_MAIN, EngineEnums.Step.END, EngineEnums.Step.CLEANUP]
			"NEXT_UPKEEP":
				return next and step != EngineEnums.Step.UNTAP
			"NEXT_END":
				return step in [EngineEnums.Step.END, EngineEnums.Step.CLEANUP] and int(pm.get("clock", pm["pid"])) == active and (next or not bool(pm["late"]))
		return false)


static func _end(st: GameState, over: Callable) -> void:
	for p in st.players.size():
		for oid in st.zones.get_zone(EXILE, p).object_ids + st.zones.get_zone(GRAVEYARD, p).object_ids:
			var o: GameObject = st.objects.get(oid)
			if o != null and o.marks.has("permits"):
				o.marks["permits"] = (o.marks["permits"] as Array).filter(func(pm: Dictionary) -> bool: return not bool(over.call(pm)))
				if (o.marks["permits"] as Array).is_empty():
					o.marks.erase("permits")


## "You may cast [any number of spells from among] them without paying their mana costs." A person picks one at a time; the rival casts what it
## can, the most expensive first. Runs again after every answer: ctx keeps what was dealt with.
static func _cast_exiled(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	_cast_them(ex, engine, entry, source, p)
	## (a copy that wasn't cast ceases to exist, CR 704.5e)
	if engine.state.mode != EngineEnums.EngineMode.AWAITING_DECISION:
		for id in entry.ctx.get("loose_copies", []):
			var o: GameObject = engine.state.objects.get(int(id))
			if o != null and o.zone == EXILE:
				engine.state.zones.get_zone(EXILE, o.owner_id).object_ids.erase(int(id))
				engine.state.objects.erase(int(id))


static func _cast_them(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var who: Array = ex._players_for(engine, entry, str(p.get("who", "CONTROLLER"))) if str(p.get("who", "")) != "OWNER" else []
	if str(p.get("who", "")) == "OWNER":
		for c in _cards(ex, engine, entry, str(p.get("cards", "IT"))):
			who = [(c as GameObject).owner_id]
	if who.is_empty():
		return
	var pid := int(who[0])
	var key := "cast_%d" % entry.cursor
	var done: Dictionary = entry.ctx.get_or_add(key, {"tried": [], "n": 0, "mv": 0})
	var most := 9999 if p.get("any") is bool and bool(p["any"]) else ex._value(engine, entry, source, p.get("n", 1))
	var worth := ex._value(engine, entry, source, p["total_mv"]) if p.has("total_mv") else 99999
	var filt := _settled(ex, engine, entry, source, p.get("filter", {}))
	while int(done["n"]) < most:
		var id := int(done.get("now", 0))
		if id == 0:
			var open: Array = _cards(ex, engine, entry, str(p.get("cards", "IT"))).filter(func(c: GameObject) -> bool:
				return not (done["tried"] as Array).has(c.object_id) and _can_now(engine, pid, c, bool(p.get("lands", false))) \
					and _fits(ex, engine, entry, source, c, filt) and (c.definition as CardDefinition).cmc + int(done["mv"]) <= worth)
			if open.is_empty():
				return
			open.sort_custom(func(a: GameObject, b: GameObject) -> bool: return (a.definition as CardDefinition).cmc > (b.definition as CardDefinition).cmc)
			id = int((open[0] as GameObject).object_id)
			if engine.interactive_seats.has(pid):
				var ans := ex._ask(engine, entry, pid, "%s_%d" % [key, (done["tried"] as Array).size()], _question(open, p),
					open.map(func(c: GameObject) -> Dictionary: return ex._card_option(engine, c.object_id)), true)
				if ans.s != "picked":
					return
				id = int(ans.value)
			done["now"] = id
		var card: GameObject = engine.state.objects.get(id)
		var worth_one := (card.definition as CardDefinition).cmc if card != null and card.definition is CardDefinition else 0
		var went := _cast_one(ex, engine, entry, pid, id, p)
		if went == "paused":
			return
		done.erase("now")
		(done["tried"] as Array).append(id)
		if went == "cast":
			done["n"] = int(done["n"]) + 1
			done["mv"] = int(done["mv"]) + worth_one
		else:
			ex._note(engine, pid, "%s can't be cast now." % ex._name_of(engine, id))


static func _question(open: Array, p: Dictionary) -> String:
	var how := "" if bool(p.get("pay", false)) else (" by paying life equal to its mana value" if bool(p.get("life", false)) else " without paying its mana cost")
	if p.has("instead"):
		how = " by paying %s" % str(p["instead"])
	return "Cast %s%s? (or stop here)" % ["this card" if open.size() == 1 else "one of these cards", how]


static func _can_now(engine: RulesEngine, pid: int, c: GameObject, lands: bool) -> bool:
	if not (c.definition is CardDefinition):
		return false
	return not (c.definition as CardDefinition).is_land() or (lands and engine.can_play_land_now(pid))


static func _cast_one(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, id: int, p: Dictionary) -> String:
	var o: GameObject = engine.state.objects.get(id)
	if o == null:
		return "no"
	if (o.definition as CardDefinition).is_land():
		if engine.state.zones.move(id, EngineEnums.ZoneId.BATTLEFIELD, pid) == null:
			return "no"
		engine.note_land_played(pid)
		return "cast"
	## (what it costs and what becomes of it goes through the same permission a lasting one does)
	var pm := {"pid": pid, "until": "NOW", "turn": engine.state.turn_number, "late": false, "source": entry.source_id, "holder": entry.controller_id}
	for k in RIDERS:
		if p.has(k) and (k != "any" or p[k] is String):  ## (`any` alone is "any number of them" here, not "mana of any type")
			pm[k] = p[k]
	if not o.marks.has("permits"):
		o.marks["permits"] = []
	(o.marks["permits"] as Array).insert(0, pm)
	var went := cast_asking(ex, engine, entry, pid, id, {}, not bool(p.get("pay", false)) and not bool(p.get("life", false)))
	if engine.state.objects.get(id) == o and o.marks.has("permits"):
		(o.marks["permits"] as Array).erase(pm)
	return went


## Casts a card while an ability resolves (cascade, discover, "you may cast it without paying ..."), a person choosing its targets first (CR 601.2c).
## "paused" while they choose (the effect runs again after), else "cast" or "no".
static func cast_asking(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, id: int, extra: Dictionary = {}, free: bool = true) -> String:
	var obj: GameObject = engine.state.objects.get(id)
	var def := obj.definition as CardDefinition if obj != null and obj.definition is CardDefinition else null
	var sp: Ability = def.spell_ability() if def != null else null
	var more := extra.duplicate()
	if sp != null and not sp.targets.is_empty() and engine.targeting != null and engine.interactive_seats.has(pid) and not def.mana_cost.contains("{X}"):
		var was := obj.controller_id
		obj.controller_id = pid
		var chosen: Variant = _targets(ex, engine, entry, pid, id, def.name, sp.targets)
		obj.controller_id = was
		if chosen == null:
			return "paused"
		if (chosen as Array).size() < sp.targets.size():
			return "no"
		more["targets"] = chosen
	return "cast" if engine.kw.cast_now(pid, id, more, free) else "no"


## One target for each slot, null while a person chooses; shorter than the slots when a required one has nothing legal.
static func _targets(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, id: int, name: String, slots: Array) -> Variant:
	var out: Array = []
	var stopped: Variant = null
	for i in slots.size():
		var slot: Dictionary = slots[i]
		var optional := bool(slot.get("optional", false))
		if stopped is Dictionary and engine._same_slot_group(stopped, slot):
			out.append(TargetingManager.NO_TARGET)
			continue
		var options: Array = []
		for tid in engine.targeting.legal_ids(engine, slot, id):
			if not out.has(int(tid)) and TargetingManager.fits_with(engine, slot, out, int(tid)):
				options.append(ex._target_option(engine, int(tid)))
		if options.is_empty() and not optional:
			return []
		var pick := TargetingManager.NO_TARGET
		if options.size() == 1 and not optional:
			pick = int((options[0] as Dictionary).value)
		elif not options.is_empty():
			var ans := ex._ask(engine, entry, pid, "for_%d_%d" % [id, i], "%s: choose a target%s." % [name, " (or skip it)" if optional else ""], options, optional)
			if ans.s == "paused":
				return null
			if ans.s == "picked":
				pick = int(ans.value)
		if pick == TargetingManager.NO_TARGET:
			stopped = slot
		out.append(pick)
	return out


static func _rest(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	var left := _cards(ex, engine, entry, str(p.get("cards", "ALL")))
	var to := str(p.get("to", "BOTTOM"))
	if to == "BOTTOM":
		engine.state.rng.shuffle(left)
	for c in left:
		var o: GameObject = c
		match to:
			"HAND":
				engine.state.zones.move(o.object_id, EngineEnums.ZoneId.HAND, o.owner_id)
			"GRAVEYARD":
				engine.state.zones.move(o.object_id, EngineEnums.ZoneId.GRAVEYARD, o.owner_id)
			"BATTLEFIELD":
				## (an instant or sorcery can't go there: it stays in exile, CR 304.4, 307.4)
				if o.definition is CardDefinition and ((o.definition as CardDefinition).is_instant() or (o.definition as CardDefinition).is_sorcery()):
					continue
				var landed: GameObject = engine.state.zones.move(o.object_id, EngineEnums.ZoneId.BATTLEFIELD, o.owner_id if bool(p.get("own", false)) else entry.controller_id)
				if landed != null:
					var put: Dictionary = p.get("counters", {})
					for cn in put:
						engine.add_counters(landed, str(cn), int(put[cn]))
					landed.tapped = landed.tapped or bool(p.get("tapped", false))
					entry.ctx["last_moved"] = landed.object_id
			_:
				engine.put_library_bottom(o.object_id, o.owner_id)


static func _exile_until(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var filt := _settled(ex, engine, entry, source, p.get("filter", {}))
	var worth := ex._value(engine, entry, source, p["total_mv"]) if p.has("total_mv") else 0
	var found: Array = []
	for pid in ex._players_for(engine, entry, str(p.get("who", "CONTROLLER"))):
		var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, int(pid))
		var sum := 0
		while lib != null and not lib.object_ids.is_empty():
			var o: GameObject = engine.state.zones.move(int(lib.object_ids[0]), EXILE, int(pid))
			if o == null:
				break
			if source != null:
				o.marks["exiled_with"] = source.object_id
			if worth > 0:
				sum += (o.definition as CardDefinition).cmc if o.definition is CardDefinition else 0
				found.append(o.object_id)
				if sum >= worth:
					break
			elif Query._matches(o, ex._ref(entry, source), filt):
				found.append(o.object_id)
				break
	entry.ctx["last_moved"] = int(found[-1]) if not found.is_empty() else 0
	_just(engine, entry, found)


## "Exile a card from your hand.", "You may exile an instant card with mana value 2 or less from your hand.", "each player exiles two cards from
## their hand": everyone chooses first, then the cards go (CR 101.4).
static func _exile_from(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var until := bool(p.get("until_leaves", false))
	## (~ already left the battlefield: nothing happens, CR 610.3b)
	if until and (source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD):
		return
	var filt := _settled(ex, engine, entry, source, p.get("filter", {}))
	var may := bool(p.get("may", false)) or bool(p.get("any", false))
	var go: Array = []
	for pid in ex._players_for(engine, entry, str(p.get("who", "CONTROLLER"))):
		var open: Array = []
		for zn in p.get("zones", ["HAND"]):
			for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.HAND if str(zn) == "HAND" else GRAVEYARD, int(pid)).object_ids:
				var o: GameObject = engine.state.objects.get(oid)
				if o != null and _fits(ex, engine, entry, source, o, filt):
					open.append(oid)
		var n := open.size() if bool(p.get("all", false)) or bool(p.get("any", false)) else mini(open.size(), ex._value(engine, entry, source, p.get("n", 1)))
		if bool(p.get("random", false)):
			var kept := "outr_%d_%d" % [entry.cursor, int(pid)]
			if not entry.ctx.has(kept):
				engine.state.rng.shuffle(open)
				entry.ctx[kept] = open.slice(0, n)
			go.append_array(entry.ctx[kept])
			continue
		if n >= open.size() and not may:
			go.append_array(open)
			continue
		## (the rival gives up its cheapest cards, but exiles its best one when it's a choice)
		open.sort_custom(func(a: int, b: int) -> bool:
			var ca := (engine.state.objects[a].definition as CardDefinition).cmc
			var cb := (engine.state.objects[b].definition as CardDefinition).cmc
			return ca > cb if may else ca < cb)
		var got: Array = []
		for i in n:
			var left := open.filter(func(id: int) -> bool: return not got.has(id))
			var ans := ex._ask(engine, entry, int(pid), "out_%d_%d_%d" % [entry.cursor, int(pid), i], "Choose %s card to exile%s." % ["a" if i == 0 else "another", " (or stop here)" if may else ""],
				left.map(func(id: int) -> Dictionary: return ex._card_option(engine, id)), may)
			if ans.s == "paused":
				return
			if ans.s == "declined" or (ans.s != "picked" and bool(p.get("any", false))):
				break
			got.append(int(ans.value) if ans.s == "picked" else int(left[0]))
		go.append_array(got)
	for id in go:
		var was: GameObject = engine.state.objects.get(int(id))
		if was == null:
			continue
		var from := was.zone
		var out: GameObject = engine.state.zones.move(int(id), EXILE, was.owner_id)
		if out == null:
			continue
		if bool(p.get("face_down", false)):
			out.face_down = true
			out.marks["looker"] = -1  ## (nobody may look unless the card says so, CR 406.3)
		if until:
			out.marks["return_zone"] = from
			(engine.state.exile_links.get_or_add(source.object_id, []) as Array).append(out.object_id)


## "Choose one of them." / "Choose a nonland card exiled this way."
static func _choose(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var filt := _settled(ex, engine, entry, source, p.get("filter", {}))
	var open := _cards(ex, engine, entry, str(p.get("cards", "IT"))).filter(func(c: GameObject) -> bool: return Query._matches(c, ex._ref(entry, source), filt))
	open.sort_custom(func(a: GameObject, b: GameObject) -> bool: return (a.definition as CardDefinition).cmc > (b.definition as CardDefinition).cmc)
	var ids: Array = open.map(func(c: GameObject) -> int: return c.object_id)
	var may := bool(p.get("may", false))
	var n := ids.size() if bool(p.get("all", false)) else ex._value(engine, entry, source, p.get("n", 1))
	if bool(p.get("random", false)):
		var kept := "pickr_%d" % entry.cursor
		if not entry.ctx.has(kept):
			engine.state.rng.shuffle(ids)
			entry.ctx[kept] = ids.slice(0, n)
		_just(engine, entry, entry.ctx[kept])
		return
	if n >= ids.size() and not may:
		_just(engine, entry, ids)
		return
	var got: Array = []
	for i in n:
		var left := ids.filter(func(id: int) -> bool: return not got.has(id))
		if left.is_empty():
			break
		var ans := ex._ask(engine, entry, entry.controller_id, "pick_%d_%d" % [entry.cursor, i], "Choose %s of the exiled cards%s." % ["one" if i == 0 else "another", " (or stop here)" if may else ""],
			left.map(func(id: int) -> Dictionary: return ex._card_option(engine, id)), may)
		if ans.s == "paused":
			return
		if ans.s == "declined":
			break
		got.append(int(ans.value) if ans.s == "picked" else int(left[0]))
	_just(engine, entry, got)


static func _copy(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var made: Array = []
	for c in _cards(ex, engine, entry, str(p.get("cards", "IT"))):
		for _i in ex._value(engine, entry, source, p.get("times", 1)):
			var copy: GameObject = engine.state.zones.make_spell_copy(entry.controller_id, (c as GameObject).definition as CardDefinition)
			if copy != null:
				made.append(copy.object_id)
	(entry.ctx.get_or_add("loose_copies", []) as Array).append_array(made)
	_just(engine, entry, made)
