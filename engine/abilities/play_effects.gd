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
##     then       {"cast", "ability"}: what triggers when a card is played ("When you play a card this way, ...") or only when one is cast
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
## MILLED (the cards this ability milled, still in a graveyard), LOOKED (what LOOK_AT showed, still in the library) or SELF_YARD (the card
## whose ability this is, in the graveyard).
## Any effect can also be gated by if_exiled / if_not_exiled: {filter} (the card exiled just before).
## Preload this file, it has no class name: const PlayEffects := preload("res://engine/abilities/play_effects.gd").

const EXILE := EngineEnums.ZoneId.EXILE
const GRAVEYARD := EngineEnums.ZoneId.GRAVEYARD
## (`bend`: that price is a waterbend cost, CR 701.67)
const RIDERS := ["lore_turn", "bend", "land_tapped", "as", "then", "cast_only", "free", "life", "any", "extra", "extra_theirs", "instead", "exile_after", "cond", "flash", "later", "less"]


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
			(engine.state.objects[id] as GameObject).marks.get_or_add("exiled_by", entry.controller_id)
	if str(fx.kind) in ["EXILE_UNTIL", "DIG_KIN", "DIG_OUT"]:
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
		## ("for each of those cards that are still exiled")
		if bool(d.get("still", false)) and (o == null or o.zone != EXILE):
			continue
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
	if which.begins_with("BOTH:"):
		return _cards(ex, engine, entry, "HANDS:" + which.get_slice(":", 1)) + _cards(ex, engine, entry, "YARD:" + which.get_slice(":", 1))
	if which.begins_with("YARD:") or which.begins_with("HANDS:"):
		var zone := GRAVEYARD if which.begins_with("YARD:") else EngineEnums.ZoneId.HAND
		for p in ex._players_for(engine, entry, which.get_slice(":", 1)):
			for oid in engine.state.zones.get_zone(zone, int(p)).object_ids:
				if engine.state.objects.has(oid):
					out.append(engine.state.objects[oid])
		return out
	## ("from your hand, from your graveyard, or from among cards you own in exile")
	if which == "MINE_ANYWHERE":
		for place in [EngineEnums.ZoneId.HAND, GRAVEYARD, EXILE]:
			for mid in engine.state.zones.get_zone(place, entry.controller_id).object_ids:
				var mine: GameObject = engine.state.objects.get(mid)
				if mine != null and not mine.face_down and not mine.spell_copy:
					out.append(mine)
		return out
	## (EVENT: the cards the trigger saw going to exile; BINNED: the ones just discarded, wherever they went)
	if which in ["EVENT", "BINNED"]:
		for seen_id in entry.ctx.get("object_ids" if which == "EVENT" else "binned", []):
			var told_of: GameObject = engine.state.objects.get(int(seen_id))
			if told_of != null and (told_of.zone == EXILE or (which == "BINNED" and told_of.zone == GRAVEYARD)):
				out.append(told_of)
		return out
	## (the card the trigger saw being drawn)
	if which == "DRAWN":
		var fresh: GameObject = engine.state.objects.get(int(entry.ctx.get("drawn_id", 0)))
		return [fresh] if fresh != null and fresh.zone == EngineEnums.ZoneId.HAND else []
	## (the cards a SHOW effect showed, PileEffects)
	if which.begins_with("SHOWN"):
		for id in entry.ctx.get("shown_picked" if which == "SHOWN_PICKED" else "shown", []):
			var there: GameObject = engine.state.objects.get(int(id))
			if there != null and there.zone == int(entry.ctx.get("shown_zone", EngineEnums.ZoneId.LIBRARY)):
				out.append(there)
		return out
	## ("face-up cards your opponents own from exile")
	if which == "FOES_EXILED":
		for theirs in engine.state.objects.values():
			if theirs is GameObject and (theirs as GameObject).zone == EXILE and not (theirs as GameObject).face_down and not (theirs as GameObject).spell_copy \
					and (theirs as GameObject).owner_id != entry.controller_id and (theirs as GameObject).definition is CardDefinition:
				out.append(theirs)
		return out
	## ("each exiled card you own with a kick counter on it", "cards in exile with page counters on them")
	if which.begins_with("MINE_WITH:") or which.begins_with("ANY_WITH:"):
		for o in engine.state.objects.values():
			if o is GameObject and (o as GameObject).zone == EXILE and int((o as GameObject).counters.get(which.get_slice(":", 1), 0)) > 0 \
					and (which.begins_with("ANY") or (o as GameObject).owner_id == entry.controller_id):
				out.append(o)
		return out
	## ("an exiled card an opponent owns with a void counter on it")
	if which.begins_with("FOES_WITH:"):
		for o in engine.state.objects.values():
			if o is GameObject and (o as GameObject).zone == EXILE and (o as GameObject).owner_id != entry.controller_id and int((o as GameObject).counters.get(which.get_slice(":", 1), 0)) > 0:
				out.append(o)
		return out
	## (the card an Aura enchants in a graveyard)
	if which == "HOST":
		var aura: GameObject = engine.state.objects.get(entry.source_id)
		if aura == null:
			aura = engine.as_it_left(entry.source_id).get("old")
		var worn: GameObject = engine.state.objects.get(aura.attached_to) if aura != null else null
		return [worn] if worn != null and worn.zone == GRAVEYARD else []
	if which in ["MILLED", "LOOKED"]:
		for c in entry.ctx.get("milled_cards" if which == "MILLED" else "looked", []):
			var seen: GameObject = c if c is GameObject else engine.state.objects.get(int(c))
			if seen != null and engine.state.objects.get(seen.object_id) == seen and seen.zone == (GRAVEYARD if which == "MILLED" else EngineEnums.ZoneId.LIBRARY):
				out.append(seen)
		return out
	## (the cards a DO_SOME effect picked, still where they were: "Target opponent chooses X cards from their hand.")
	if which == "PICKED":
		for id in entry.ctx.get("picked_ids", []):
			if engine.state.objects.has(int(id)):
				out.append(engine.state.objects[int(id)])
		return out
	if which == "MOVED_ONE":
		var one: GameObject = engine.state.objects.get(int(entry.ctx.get("moved_one", 0)))
		return [one] if one != null and one.zone == EXILE else []
	## (the cards the ability's cost exiled: "Exile a nonland card from your hand: Put four time counters on the exiled card.")
	if which == "PAID":
		for pd in (entry.ctx.get("cost", {}) as Dictionary).get("exiled", []):
			var gone: GameObject = engine.state.objects.get(int(pd))
			if gone != null and gone.zone == EXILE:
				out.append(gone)
		return out
	## (the exiled card an ability beside the commander stands for: GannetEffects)
	if which == "ABOUT":
		var chip: GameObject = engine.state.objects.get(entry.source_id)
		var meant: GameObject = engine.state.objects.get(int(chip.marks.get("about", 0))) if chip != null else null
		return [meant] if meant != null and meant.zone == EXILE else []
	## (the card a cost exiled itself: "Exile ~ from your hand: ... You may cast ~ for as long as it remains exiled.")
	if which == "SELF_NOW":
		var me: GameObject = engine.state.objects.get(int(entry.ctx.get("self_now", 0)))
		return [me] if me != null and me.zone == EXILE else []
	if which == "SELF_YARD":
		var own: GameObject = engine.state.objects.get(entry.source_id)
		return [own] if own != null and own.zone == GRAVEYARD else []
	## (a card named by its id: LEND_CARD)
	if which.begins_with("ID_"):
		var lent: GameObject = engine.state.objects.get(int(which.substr(3)))
		return [lent] if lent != null and lent.zone == EXILE else []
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
	for id in entry.ctx.get("all_exiled" if which in ["ALL", "OTHERS"] else "just_exiled", []):
		var o: GameObject = engine.state.objects.get(int(id))
		## (OTHERS: all of them but the last ones)
		if o != null and o.zone == EXILE and not out.has(o) and not (which == "OTHERS" and (entry.ctx.get("just_exiled", []) as Array).has(o.object_id)):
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
			## ("rather than paying its mana cost, where X is its mana value"; undaunted: {1} less for each opponent, CR 702.125)
			if str(p.get("instead", "")) == "MV":
				pm["instead"] = "{%d}" % RulesEngine.mana_value(o)
			if str(p.get("less", "")) == "OPPONENTS":
				pm["less"] = engine.state.players.filter(func(pl: PlayerState) -> bool: return pl.player_id != int(pid) and not pl.lost).size()
			## ("Until your next end step, each player may play the card they exiled this way": yours, not theirs)
			if bool(p.get("yours", false)):
				pm["clock"] = entry.controller_id
			if p.has("n"):
				pm["pool"] = pool
			(o.marks.get_or_add("permits", []) as Array).append(pm)


## A filter whose numbers are worked out now ({"limits": {"mv_max": <amount>}}: "with mana value X or less").
static func _settled(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, filt: Dictionary) -> Dictionary:
	if filt.has("kin_of") or filt.has("not_kin_of"):
		filt = ex._kin(engine, entry, source, filt)
	if not filt.has("limits") and not filt.has("named_now") and not filt.has("not_named_as") and not filt.has("like_gone"):
		return filt
	var out := filt.duplicate()
	## ("a nonland card with a different name than that spell")
	if out.has("not_named_as"):
		out.erase("not_named_as")
		out["none"] = (out.get("none", []) as Array) + [{"name": AbilityExecutor.SearchEffects._name_meant(engine, entry, source, str(filt["not_named_as"])).to_lower()}]
	## ("a permanent card that shares a card type with the sacrificed permanent": what it was as it left)
	if out.has("like_gone"):
		out.erase("like_gone")
		var gone: Array = entry.ctx.get("paid_types", [])
		out["type_any"] = ["artifact", "battle", "creature", "enchantment", "instant", "kindred", "land", "planeswalker", "sorcery"].filter(func(t: String) -> bool: return str(gone).to_lower().contains(t))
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
	if obj.marks.has("exiled_with"):
		var by := _standing_of(engine, pid, obj, engine.state.objects.get(int(obj.marks["exiled_with"])), false)
		if not by.is_empty():
			return by
		## ("You may play cards exiled with Tibalt": an emblem he left, for what was exiled with the permanent he was or became)
		for row in engine.state.emblems:
			var em: GameObject = engine.state.objects.get(int(row.get("object_id", 0)))
			var says: Variant = KeywordRules.static_of(em.definition as CardDefinition, "emblem_plays", null) if em != null and int(row["player_id"]) == pid else null
			if says == null:
				continue
			var maker := int(obj.marks["exiled_with"])
			var was: GameObject = engine.state.objects.get(maker, engine.as_it_left(maker).get("old"))
			if maker == int(em.marks.get("emblem_of", -1)) or (was != null and was.linked_from == int(em.marks.get("emblem_of", -1))):
				return {"pid": pid, "until": "EXILED", "turn": 0, "source": 0, "holder": pid, "any": "COLOR"}
	## (cards known by a counter on them can be played with any such permanent)
	if not obj.counters.is_empty():
		for sid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).sources():
			var marked := _standing_of(engine, pid, obj, engine.state.objects.get(sid), true)
			if not marked.is_empty():
				return marked
	return {}


static func _standing_of(engine: RulesEngine, pid: int, obj: GameObject, src: GameObject, by_counter: bool) -> Dictionary:
	if src == null or src.zone != EngineEnums.ZoneId.BATTLEFIELD or not (src.definition is CardDefinition) or not (obj.definition is CardDefinition) \
			or src.face_down or engine.layers.loses_abilities(engine.state, src):
		return {}
	for a in (src.definition as CardDefinition).abilities:
		var ab := a as Ability
		if ab == null or ab.kind != &"STATIC" or not ab.static_spec.has("play_exiled_with"):
			continue
		var sp: Dictionary = ab.static_spec
		if sp.has("counter") != by_counter or (by_counter and int(obj.counters.get(str(sp["counter"]), 0)) <= 0) \
				or (bool(sp.get("exiled_by_you", false)) and int(obj.marks.get("exiled_by", -1)) != pid):
			continue
		if bool(sp.get("this_turn", false)) and int(obj.marks.get("ex_turn", -1)) != engine.state.turn_number:
			continue
		## ("During each player's turn, that player may cast a spell from among the cards they don't own exiled with ~")
		## ("Each player may play lands and cast spells from among cards they exiled with ~")
		if not bool(sp.get("anyone", false)) and (src.controller_id != pid if not bool(sp.get("each_turn", false)) else engine.state.active_player_id != pid):
			continue
		if bool(sp.get("not_own", false)) and obj.owner_id == pid:
			continue
		if not engine.layers.condition_met(engine.state, src, sp.get("condition", {})) or not Query._matches(obj, src, sp.get("filter", {})):
			continue
		var land := (obj.definition as CardDefinition).is_land()
		if (land and bool(sp.get("cast_only", false))) or (bool(sp.get("own", false)) and obj.owner_id != pid):
			continue
		var pm := {"pid": pid, "until": "SOURCE", "turn": 0, "source": src.object_id, "holder": pid}
		for k in ["any", "flash", "free", "life", "enter_with", "then"]:
			if sp.has(k):
				pm[k] = sp[k]
		## ("Once each turn, you may ...": this permanent notes when it was done)
		if bool(sp.get("once", false)):
			var mark := "exile_play_%s" % str(ab.ability_id)
			if int(src.marks.get(mark, -1)) == engine.state.turn_number:
				continue
			pm["once"] = {"of": src, "mark": mark, "turn": engine.state.turn_number}
		return pm
	return {}


## The permission `pid` has to play this card from exile (or a graveyard), {} when there is none (a free one first).
static func allowed(engine: RulesEngine, pid: int, obj: GameObject) -> Dictionary:
	if obj == null or (not obj.zone in [EXILE, GRAVEYARD] and not obj.marks.has("permits")):
		return {}
	var best := _standing(engine, pid, obj) if obj.zone == EXILE and (obj.marks.has("exiled_with") or not obj.counters.is_empty()) else {}
	for raw in obj.marks.get("permits", []):
		var pm: Dictionary = raw
		## ("for as long as that card remains on top of your library": this turn)
		if str(pm["until"]) == "TOP" and (int(pm["turn"]) != engine.state.turn_number or obj.zone != EngineEnums.ZoneId.LIBRARY
				or int(engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, obj.owner_id).object_ids[0]) != obj.object_id):
			continue
		if not obj.zone in [EXILE, GRAVEYARD] and not str(pm["until"]) in ["NOW", "TOP"]:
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
		## ("for as long as ~ remains on the battlefield")
		if str(pm["until"]) == "STAYS" and (src == null or src.zone != EngineEnums.ZoneId.BATTLEFIELD):
			continue
		## ("During any turn you put a lore counter on ~, you may play that card.")
		if bool(pm.get("lore_turn", false)) and not engine.state.counters_this_turn.any(func(row: Dictionary) -> bool:
				return int(row["obj"]) == int(pm["source"]) and str(row["name"]) == "lore" and int(row.get("by", -1)) == int(pm["pid"])):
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
	if pm.has("once"):
		(pm["once"]["of"] as GameObject).marks[pm["once"]["mark"]] = int(pm["once"]["turn"])
	if pm.has("then") and spell != null:
		spell.marks["cast then"] = pm
	## ("If you cast a spell this way, that creature enters with a finality counter on it.")
	if pm.has("enter_with") and spell != null:
		(spell.marks.get_or_add("enter_with", []) as Array).append({"name": str(pm["enter_with"]), "n": 1})
	var after := str(pm.get("exile_after", ""))
	var def := spell.definition as CardDefinition if spell != null and spell.definition is CardDefinition else null
	if after == "true" or (after == "IS" and def != null and (def.is_instant() or def.is_sorcery())):
		spell.marks["spell goes to exile"] = true
	elif after == "BOTTOM" and spell != null:
		spell.marks["spell goes to bottom"] = true


## "When you play a card this way, ...": that ability triggers (`o`: the spell, or the land that was played).
static func and_then(engine: RulesEngine, pm: Dictionary, o: GameObject, pid: int) -> void:
	var src: GameObject = engine.state.objects.get(int(pm.get("source", 0)))
	var loader := IrLoader.new()
	var made := loader.from_dict({"abilities": [(pm["then"] as Dictionary)["ability"]]})
	if src == null:
		## (sacrificed for it, or a spell that has long resolved: as it was, Apple of Eden)
		src = engine.as_it_left(int(pm.get("source", 0))).get("old")
	if src == null or made.is_empty():
		return
	engine.triggers._put_trigger(engine, src, made[0], {"object_id": o.object_id, "player_id": pid}, true)


## Every card in this player's exile (or graveyard), and those in others' they may play.
static func in_reach(engine: RulesEngine, pid: int, zone: int = EXILE) -> Array:
	var out: Array = []
	## ("from among cards in graveyards", anyone's: Coram)
	var any_yard := zone == EngineEnums.ZoneId.GRAVEYARD and KeywordRules.OwnCasts.ZoneCasts.all(engine, pid).any(func(p: Dictionary) -> bool: return bool((p["spec"] as Dictionary).get("any_yard", false)))
	for p in engine.state.players.size():
		var z: Zone = engine.state.zones.get_zone(zone, p)
		for oid in (z.object_ids if z != null else []):
			var o: GameObject = engine.state.objects.get(oid)
			if p == pid or (zone == GRAVEYARD and engine.yard_is(pid, o)) or (engine.can_play_from_exile(pid, o) if zone == EXILE else not allowed(engine, pid, o).is_empty()):
				out.append(oid)
			elif (any_yard or zone == EngineEnums.ZoneId.HAND) and not KeywordRules.OwnCasts.ZoneCasts.open_for(engine, pid, o).is_empty():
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
	## ("It costs {4} less to cast this way.")
	if pm.has("less"):
		cost = cost.less(int(pm["less"]))
	return cost


## "... and mana of any type can be spent to cast it": every colored (TYPE: and colorless) symbol is paid like generic mana (CR 609.4b).
static func loosen(pm: Dictionary, cost: ManaCost) -> ManaCost:
	if str(pm.get("any", "")) == "":
		return cost
	## ("you may spend colorless mana as though it were mana of any color": {W} is {W/C} then)
	## ("you may spend mana from snow sources as though it were mana of any color": {W/S})
	## ("you may spend blue mana as though it were mana of any color": {W} is {W/U})
	const ONLY := {"COLORLESS": "C", "SNOW": "S", "WHITE": "W", "BLUE": "U", "BLACK": "B", "RED": "R", "GREEN": "G"}
	if ONLY.has(str(pm["any"])):
		var also := str(ONLY[str(pm["any"])])
		var either := cost.duplicate_cost()
		either.hybrid = either.hybrid.map(func(h: Variant) -> Array: return (h as Array) if (h as Array).has(also) else (h as Array) + [also])
		for hue in ["w", "u", "b", "r", "g"]:
			if hue.to_upper() == also:
				continue
			for _i in int(either.get(hue)):
				either.hybrid.append([hue.to_upper(), also])
			either.set(hue, 0)
		return either
	var out := ManaCost.new()
	out.generic = cost.generic + cost.w + cost.u + cost.b + cost.r + cost.g
	for h in cost.hybrid:
		if str(h).contains("P"):  ## (still payable with 2 life)
			out.hybrid.append(h)
		else:
			out.generic += 1
	if str(pm["any"]) == "TYPE":
		out.generic += cost.colorless
	else:
		out.colorless = cost.colorless
	out.snow = cost.snow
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
					and _fits(ex, engine, entry, source, c, filt) and (c.definition as CardDefinition).cmc + int(done["mv"]) <= worth \
					and not (done.get("owners", []) as Array).has(c.owner_id))
			if open.is_empty():
				return
			open.sort_custom(func(a: GameObject, b: GameObject) -> bool: return (a.definition as CardDefinition).cmc > (b.definition as CardDefinition).cmc)
			id = int((open[0] as GameObject).object_id)
			if engine.interactive_seats.has(pid):
				## (`must`: "cast the copies if able")
				var ans := ex._ask(engine, entry, pid, "%s_%d" % [key, (done["tried"] as Array).size()], _question(open, p),
					open.map(func(c: GameObject) -> Dictionary: return ex._card_option(engine, c.object_id)), not bool(p.get("must", false)))
				if ans.s == "auto":
					ans = {"s": "picked", "value": id}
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
			## ("For each player, you may cast a card that player milled this way")
			if bool(p.get("per_owner", false)) and card != null:
				(done.get_or_add("owners", []) as Array).append(card.owner_id)
			done["mv"] = int(done["mv"]) + worth_one
			if card != null:
				(entry.ctx.get_or_add("cast_now", []) as Array).append({"owner": card.owner_id, "mv": worth_one})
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
	## ("by paying its suspend cost")
	if str(pm.get("instead", "")) == "SUSPEND":
		pm["instead"] = str(((o.definition as CardDefinition).kw().get("suspend", {}) as Dictionary).get("cost", "{0}"))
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
	if def != null and str(extra.get("mode", "")) == "siege":
		def = def.back_face
	elif def != null and def.other_half != null and str(extra.get("mode", "")) != "fuse":
		def = def.other_half if str(extra.get("mode", "")) in KeywordRules.HALF_MODES else def.first_half()
	var slots: Array = engine.kw.open_slots(obj, def, extra) if def != null else []
	var more := extra.duplicate()
	## ("Madness {X}{R}", "Miracle {X}{R}", a spell with {X} you pay for: how much, first)
	if def != null and not more.has("x") and ((not free and _asks_x(engine, obj, def, str(extra.get("mode", "")))) or _names_x(def)):
		var xs := engine.kw.x_choices(pid, obj, extra)
		if xs.is_empty():
			return "no"
		var said := ex._ask(engine, entry, pid, "x_%d" % id, "%s: what is X?" % def.name, xs.map(func(x: int) -> Dictionary: return {"value": x, "label": "X = %d" % x, "detail": ""}))
		if said.s == "paused":
			return "paused"
		more["x"] = int(said.value) if said.s == "picked" else int(xs[0])
	if not slots.is_empty() and engine.targeting != null and engine.interactive_seats.has(pid) and not def.mana_cost.contains("{X}"):
		var was := obj.controller_id
		obj.controller_id = pid
		var chosen: Variant = _targets(ex, engine, entry, pid, id, def.name, slots)
		obj.controller_id = was
		if chosen == null:
			return "paused"
		if (chosen as Array).size() < slots.size():
			return "no"
		more["targets"] = chosen
	return "cast" if engine.kw.cast_now(pid, id, more, free) else "no"


## One target for each slot, null while a person chooses; shorter than the slots when a required one has nothing legal.
## Whether what is paid to cast it that way has an {X} in it.
static func _asks_x(engine: RulesEngine, obj: GameObject, def: CardDefinition, mode: String) -> bool:
	return str(engine.kw.kw_of(obj).get(mode, "")).contains("{X}") if mode != "" else def.mana_cost.contains("{X}")


## (a number chosen as an additional cost is chosen even when the spell is free)
static func _names_x(def: CardDefinition) -> bool:
	return bool(KeywordRules.static_of(def, "x_named", false))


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
			if not TargetingManager.taken(slot, out, int(tid)) and TargetingManager.fits_with(engine, slot, out, int(tid)):
				options.append(int(tid))
		options = engine.flag_first(pid, options, out, slots.slice(i + 1), id).map(func(tid: int) -> Dictionary: return ex._target_option(engine, tid))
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
	if p.has("filter"):
		left = left.filter(func(c: GameObject) -> bool: return Query._matches(c, c, p["filter"]))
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
					(entry.ctx.get_or_add("landed_ids", []) as Array).append(landed.object_id)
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
				if found.size() >= int(p.get("n", 1)):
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
		## (`anywhere`: "exile a card from a graveyard" - any player's, the one who does it chooses)
		for seat in (range(engine.state.players.size()) if bool(p.get("anywhere", false)) else [int(pid)]):
			for zn in p.get("zones", ["HAND"]):
				for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.HAND if str(zn) == "HAND" else GRAVEYARD, int(seat)).object_ids:
					var o: GameObject = engine.state.objects.get(oid)
					if o != null and _fits(ex, engine, entry, source, o, filt):
						open.append(oid)
		var n := open.size() if bool(p.get("all", false)) or bool(p.get("any", false)) else mini(open.size(), ex._value(engine, entry, source, p.get("n", 1)))
		## ("you may exile three cards from your graveyard": three or none, CR 608.2d)
		var whole := may and not bool(p.get("any", false)) and not bool(p.get("all", false))
		if whole and open.size() < ex._value(engine, entry, source, p.get("n", 1)):
			continue
		if may and bool(p.get("all", false)):
			var sure := ex._ask_yes_no(engine, entry, int(pid), "outall_%d_%d" % [entry.cursor, int(pid)], "Exile all of them?")
			if sure.s == "paused":
				return
			if sure.s == "auto" or bool(sure.get("value", false)):
				go.append_array(open)
			continue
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
			if bool(p.get("anywhere", false)) and engine.state.objects[a].owner_id != engine.state.objects[b].owner_id:
				return engine.state.objects[b].owner_id == int(pid)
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
		if whole and got.size() < n:
			continue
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
		entry.ctx["picked_ids"] = ids
		_just(engine, entry, ids)
		_last_chosen(source, ids)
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
	entry.ctx["picked_ids"] = got
	_just(engine, entry, got)
	_last_chosen(source, got)


## ("~ has all activated and triggered abilities of the last chosen card.": Borrowed asks for it)
static func _last_chosen(source: GameObject, ids: Array) -> void:
	if source != null and not ids.is_empty():
		source.marks["chosen_card"] = int(ids.back())


static func _copy(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var made: Array = []
	for c in _cards(ex, engine, entry, str(p.get("cards", "IT"))):
		for _i in ex._value(engine, entry, source, p.get("times", 1)):
			var copy: GameObject = engine.state.zones.make_spell_copy(entry.controller_id, (c as GameObject).definition as CardDefinition)
			if copy != null:
				made.append(copy.object_id)
	(entry.ctx.get_or_add("loose_copies", []) as Array).append_array(made)
	_just(engine, entry, made)
