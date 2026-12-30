class_name PreconEffects
extends RefCounted

## Effects for the keywords and keyword actions of the Commander precon decks: Auras attaching, living weapon,
## behold, clash, empower, double, demonstrate, gift, read ahead (Sagas), loyalty-ability effects (put cards back,
## reveal until, blink, emblems), pack tactics and Angelic Destiny's return. Called by AbilityExecutor for kinds it
## doesn't know. An effect that asks the player something asks first and changes the game after: a paused effect
## runs again from its start once answered (answers are kept in entry.choices).

const AttachEffects := preload("res://engine/abilities/attach_effects.gd")

const KINDS := ["AURA_ATTACH", "LIVING_WEAPON", "BEHOLD", "CLASH", "EMPOWER", "HAND_TO_LIBRARY",
	"REVEAL_UNTIL_PUT", "FLICKER", "DESTROY_ALL_POWER", "EMBLEM", "WATCH", "RETURN_CARD_CHOICE", "SACRIFICE_GREATEST",
	"PUT_FROM_HAND_ATTACKING", "RETURN_SELF_HAND", "EXILE_ALL", "DEMONSTRATE", "READ_AHEAD", "GIFT",
	"SELF_EXILE_ON_RESOLVE", "SELF_SHUFFLE_ON_RESOLVE", "DISCARD_ANY_DRAW", "TAP_ATTACHED", "TUCK", "BOUNCE_ANY"]


static func handles(kind: String) -> bool:
	return KINDS.has(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	match str(fx.kind):
		"AURA_ATTACH":
			_aura_attach(engine, entry, source, fx)
		"LIVING_WEAPON":
			_living_weapon(engine, entry, source)
		"BEHOLD":
			_behold(ex, engine, entry, fx)
		"CLASH":
			entry.ctx["_clash_link"] = str(fx.params.get("link", ""))
			_clash(ex, engine, entry, source)
		"EMPOWER":
			empower(engine, entry.controller_id, str(fx.params.get("name", "Jace")), int(fx.params.get("n", 1)))
		"HAND_TO_LIBRARY":
			_hand_to_library(ex, engine, entry, fx)
		"REVEAL_UNTIL_PUT":
			_reveal_until_put(engine, entry, fx)
		"FLICKER":
			_flicker(engine, entry, fx)
		"DESTROY_ALL_POWER":
			_destroy_all_power(engine, fx)
		"WATCH":
			_watch(engine, entry, source, fx)
		"EMBLEM":
			if fx.params.has("texts"):
				_emblem_of(ex, engine, entry, source, fx)
			else:
				_emblem(engine, entry, fx)
		"RETURN_CARD_CHOICE":
			_return_card_choice(ex, engine, entry, fx)
		"SACRIFICE_GREATEST":
			_sacrifice_greatest(ex, engine, entry, fx)
		"PUT_FROM_HAND_ATTACKING":
			_put_from_hand_attacking(ex, engine, entry, source, fx)
		"RETURN_SELF_HAND":
			_return_self_hand(engine, entry, source)
		"EXILE_ALL":
			_exile_all(ex, engine, entry, source, fx)
		"DEMONSTRATE":
			_demonstrate(ex, engine, entry)
		"READ_AHEAD":
			_read_ahead(ex, engine, entry, source, fx)
		"GIFT":
			_gift(ex, engine, entry, source, fx)
			RulesEngine.Events.did(engine, entry.controller_id, "gift")
		"SELF_SHUFFLE_ON_RESOLVE":
			## A spell: "Shuffle ~ into its owner's library." as it finishes resolving (MagicStack); a permanent's own ability: now.
			## (`where: BOTTOM`: "Put ~ on the bottom of its owner's library.")
			if source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD and entry.kind != StackEntry.Kind.SPELL:
				engine.state.zones.move(source.object_id, EngineEnums.ZoneId.LIBRARY, source.owner_id)
				engine.shuffle_library(source.owner_id)
			elif str(fx.params.get("where", "")) == "BOTTOM":
				entry.ctx["bottom_self"] = true
			else:
				entry.ctx["shuffle_self"] = true
		"SELF_EXILE_ON_RESOLVE":
			## A spell is exiled as it finishes resolving (MagicStack); a permanent's own ability ("{1}{W}{U}: Exile ~.") exiles it
			## now, and "Return it to the battlefield ... at the beginning of the next end step" finds it as ctx.last_moved.
			if source != null and source.zone == EngineEnums.ZoneId.BATTLEFIELD and entry.kind != StackEntry.Kind.SPELL:
				var gone: GameObject = engine.state.zones.move(source.object_id, EngineEnums.ZoneId.EXILE, source.owner_id)
				if gone != null:
					entry.ctx["last_moved"] = gone.object_id
					entry.ctx["self_now"] = gone.object_id
			elif entry.kind != StackEntry.Kind.SPELL:
				## "When ~ dies, target land becomes a Swamp. Exile ~.": the card in the graveyard
				if source != null and source.zone == EngineEnums.ZoneId.GRAVEYARD:
					var buried: GameObject = engine.state.zones.move(source.object_id, EngineEnums.ZoneId.EXILE, source.owner_id)
					if buried != null:
						entry.ctx["last_moved"] = buried.object_id
						entry.ctx["self_now"] = buried.object_id
			else:
				entry.ctx["exile_self"] = true
				## "Exile ~ with three time counters on it." (MagicStack puts them on as it lands in exile)
				if int(fx.params.get("time", 0)) > 0:
					entry.ctx["exile_time"] = int(fx.params["time"])
				## ("Exile ~ with two scream counters on it.")
				if fx.params.has("under"):
					entry.ctx["exile_under"] = fx.params["under"]
		"DISCARD_ANY_DRAW":
			_discard_any_draw(ex, engine, entry, int(fx.params.get("most", 99)))
		"TAP_ATTACHED":
			if source != null and engine.state.objects.has(source.attached_to):
				(engine.state.objects[source.attached_to] as GameObject).tapped = true
		"TUCK":
			_tuck(ex, engine, entry, fx)
		"BOUNCE_ANY":
			_bounce_any(engine, entry, fx)


static func _def(o: GameObject) -> CardDefinition:
	return o.definition as CardDefinition if o != null and o.definition is CardDefinition else null


static func _bf_ids(engine: RulesEngine) -> Array:
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	return bf.object_ids.duplicate() if bf != null else []


static func _log_enter(engine: RulesEngine, pid: int, obj: GameObject) -> void:
	engine.state.log.append(EngineEnums.EventType.ZONE_CHANGE, pid, {
		from_id = 0, to_id = obj.object_id, from_zone = -1, to_zone = EngineEnums.ZoneId.BATTLEFIELD, linked_from = 0,
	})


# --- Auras (CR 303.4, 702.5) --------------------------------------------------------------------------

## The Aura spell resolves: it will enter attached to its target if that is still legal; otherwise the spell
## doesn't resolve (CR 608.3b) and goes to the graveyard. MagicStack.resolve_top does the attaching.
static func _aura_attach(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var idx := int(fx.params.get("target", 0))
	var host: GameObject = null
	## "Enchant player" (a Curse, CR 303.4): it enters attached to that player (an encoded player id in attached_to).
	if bool(fx.params.get("player", false)):
		var tp := TargetingManager.decode_player(int(entry.targets[idx])) if idx >= 0 and idx < entry.targets.size() else -1
		if tp < 0 or tp >= engine.state.players.size() or engine.state.players[tp].lost:
			entry.ctx["aura_fizzle"] = true
			return
		entry.ctx["aura_target"] = TargetingManager.encode_player(tp)
		return
	if idx >= 0 and idx < entry.targets.size():
		host = engine.state.objects.get(int(entry.targets[idx]))
	## ("Enchant creature card in a graveyard")
	if host != null and source != null and host.zone == EngineEnums.ZoneId.GRAVEYARD and AttachEffects.at_home(source, host):
		entry.ctx["aura_target"] = host.object_id
		return
	if host == null or host.zone != EngineEnums.ZoneId.BATTLEFIELD or (source != null and engine.protected_from(host, source)):
		entry.ctx["aura_fizzle"] = true
		return
	entry.ctx["aura_target"] = host.object_id


# --- Living weapon (CR 702.92) ------------------------------------------------------------------------

static func _living_weapon(engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var def := TokenCatalog.new().from_spec({"subtypes": ["Phyrexian", "Germ"], "colors": ["B"], "p": "0", "t": "0"})
	def.name = "Phyrexian Germ"
	var germ: GameObject = engine.state.zones.create(entry.controller_id, EngineEnums.ZoneId.BATTLEFIELD, {
		definition = def, is_token = true, controller_id = entry.controller_id})
	if germ == null:
		return
	_log_enter(engine, entry.controller_id, germ)
	source.attached_to = germ.object_id
	engine.executor.more_tokens(engine, entry.controller_id, def)


# --- Behold (CR 701.4) --------------------------------------------------------------------------------

## "You may behold a Dragon": choose a Dragon you control or reveal a Dragon card from your hand. Whether you did
## is kept under the link for the "if you do" effects that follow.
static func _behold(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var link := str(fx.params.get("link", "paid"))
	var sub := str(fx.params.get("subtype", ""))
	var options: Array = []
	for oid in _bf_ids(engine):
		var o: GameObject = engine.state.objects.get(oid)
		if o != null and o.controller_id == pid and engine.layers.has_subtype(engine.state, o, sub):
			var opt := ex._card_option(engine, o.object_id)
			opt["label"] = "Choose %s (on the battlefield)" % str(opt.label)
			options.append(opt)
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	if hand != null:
		for hid in hand.object_ids:
			var h: GameObject = engine.state.objects.get(hid)
			if h != null and _def(h) != null and (Query._subtype_words(_def(h).type_line).has(sub) or Query._is_changeling(_def(h), _def(h).type_line)):
				var opt2 := ex._card_option(engine, h.object_id)
				opt2["label"] = "Reveal %s from your hand" % str(opt2.label)
				options.append(opt2)
	if options.is_empty():
		entry.choices[link] = false
		return
	var ans := ex._ask(engine, entry, pid, link + "_pick", "Behold a %s?" % sub, options, true)
	if ans.s == "paused":
		return
	entry.choices[link] = ans.s != "declined"


# --- Clash (CR 701.23) --------------------------------------------------------------------------------

## Each clashing player reveals their top card and puts it on the top or bottom; you win if yours had the greater
## mana value. Winning sets off "whenever you win a clash".
static func _clash(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	var me := entry.controller_id
	var opp := -1
	if source != null:
		opp = engine.defender_of(source.object_id)
	if opp < 0:
		for p in engine.state.players:
			if p.player_id != me and not p.lost:
				opp = p.player_id
				break
	if opp < 0:
		return
	entry.ctx["clash_with"] = opp
	var tops := {}
	for pid in [me, opp]:
		var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
		tops[pid] = int(lib.object_ids[0]) if lib != null and not lib.object_ids.is_empty() else -1
	## Each player decides where their revealed card goes (the rival keeps spells and bottoms lands).
	for pid2 in [me, opp]:
		var tid := int(tops[pid2])
		if tid < 0:
			continue
		var link := "clash_bottom_%d" % pid2
		var bottom := false
		var ans := ex._ask_yes_no(engine, entry, pid2, link, "Clash: put %s on the bottom of your library? (No keeps it on top.)" % ex._name_of(engine, tid), [tid])
		if ans.s == "paused":
			return
		if ans.s == "picked":
			bottom = bool(ans.value)
		else:
			var d := _def(engine.state.objects.get(tid))
			bottom = d != null and d.is_land()
		entry.choices[link] = bottom
	var mv := {}
	for pid3 in [me, opp]:
		var t3 := int(tops[pid3])
		var d3 := _def(engine.state.objects.get(t3)) if t3 >= 0 else null
		mv[pid3] = d3.cmc if d3 != null else -1
		if t3 >= 0 and bool(entry.choices.get("clash_bottom_%d" % pid3, false)):
			engine.put_library_bottom(t3, pid3)
	engine.state.log.append(EngineEnums.EventType.ABILITY_ACTIVATED, me, {clash = true, object_id = source.object_id if source != null else 0})
	## ("If you win, ..." right after the clash: CLASH link)
	var clink := str(entry.ctx.get("_clash_link", ""))
	if clink != "":
		entry.choices[clink] = int(mv[me]) > int(mv[opp])
	for clasher in [me, opp]:
		RulesEngine.Events.did(engine, int(clasher), "clash", {"is": {"clash": true, "won": int(mv[clasher]) > int(mv[opp if clasher == me else me])}})
	if int(mv[me]) > int(mv[opp]) and engine.triggers != null:
		engine.triggers.fire_player_event(engine, "CLASH_WON", me)
	if int(mv[opp]) > int(mv[me]) and engine.triggers != null:
		engine.triggers.fire_player_event(engine, "CLASH_WON", opp)


# --- Empower (Reality Fracture) -----------------------------------------------------------------------

## "Empower Jace N": put N loyalty counters on a Jace token you control. If you don't control one, first create a
## blue Jace planeswalker token with "[−1]: Surveil 1" and "[−3]: Draw a card."
static func empower(engine: RulesEngine, pid: int, walker: String, n: int) -> GameObject:
	var token: GameObject = null
	for oid in _bf_ids(engine):
		var o: GameObject = engine.state.objects.get(oid)
		if o != null and o.is_token and o.controller_id == pid and _def(o) != null and _def(o).type_line.contains("Planeswalker") \
				and Query._subtype_words(_def(o).type_line).has(walker):
			token = o
			break
	if token == null:
		var d := CardDefinition.new()
		d.name = walker
		d.type_line = "Token Planeswalker — %s" % walker
		d.oracle_text = "−1: Surveil 1.\n−3: Draw a card."
		d.loyalty = "0"
		d.colors = PackedStringArray(["U"])
		d.color_identity = PackedStringArray(["U"])
		d.abilities = OracleIr.translate_permanent(d)
		token = engine.state.zones.create(pid, EngineEnums.ZoneId.BATTLEFIELD, {definition = d, is_token = true, controller_id = pid})
		if token == null:
			return null
		_log_enter(engine, pid, token)
	token.counters["loyalty"] = int(token.counters.get("loyalty", 0)) + n
	return token


# --- Double (CR 701.10) -------------------------------------------------------------------------------

# --- Loyalty-ability effects --------------------------------------------------------------------------

## "Put a card from your hand on the bottom (top) of your library": you choose; the rival puts back its worst card.
static func _hand_to_library(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var n := 0
	## "Put the cards in your hand on the bottom of your library in any order, then draw that many cards."
	if str(fx.params.get("n", 1)) == "ALL":
		if not entry.ctx.has("h2l_all"):
			entry.ctx["h2l_all"] = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid).object_ids.size()
		n = int(entry.ctx["h2l_all"])
		entry.ctx["picked_number"] = n
	else:
		n = int(fx.params.get("n", 1))
	var where := str(fx.params.get("where", "bottom"))
	## "put two cards from your hand both on top of your library or both on the bottom of your library"
	if where == "either":
		var at := ex._ask(engine, entry, pid, "h2l_where", "Put the cards on the top or the bottom of your library?", [{"value": "top", "label": "Top"}, {"value": "bottom", "label": "Bottom"}])
		if at.s == "paused":
			return
		where = str(at.value) if at.s == "picked" else "bottom"
	for i in n:
		var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
		if hand == null or hand.object_ids.is_empty():
			return
		var link := "h2l_%d" % i
		if entry.choices.has(link + "_done"):
			continue
		var options: Array = []
		for hid in hand.object_ids:
			options.append(ex._card_option(engine, int(hid)))
		var ans := ex._ask(engine, entry, pid, link, "Put a card from your hand on the %s of your library." % where, options)
		if ans.s == "paused":
			return
		var pick := int(ans.value) if ans.s == "picked" else ex._cheapest_in_hand(engine, pid, [])
		var card: GameObject = engine.state.objects.get(pick)
		if card != null and card.zone == EngineEnums.ZoneId.HAND:
			if where == "top":
				engine.state.zones.move(pick, EngineEnums.ZoneId.LIBRARY, pid)
			else:
				engine.put_library_bottom(pick, pid)
		entry.choices[link + "_done"] = true


## "Reveal cards from the top of your library until you reveal a creature or planeswalker card. Put that card onto
## the battlefield and the rest on the bottom of your library in a random order."
static func _reveal_until_put(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	if lib == null:
		return
	var types: Array = fx.params.get("types", ["creature"])
	var rest: Array = []
	var found := -1
	var guard := 0
	while not lib.object_ids.is_empty() and guard < 300:
		guard += 1
		var top_id := int(lib.object_ids[0])
		var d := _def(engine.state.objects.get(top_id))
		var hit := false
		if d != null:
			for t in types:
				var tt := str(t).to_lower()
				if (tt == "nonland" and not d.is_land()) or d.type_line.to_lower().contains(tt):
					hit = true
		lib.object_ids.remove_at(0)
		if hit:
			found = top_id
			break
		rest.append(top_id)
	engine.state.rng.shuffle(rest)
	for rid in rest:
		lib.object_ids.append(rid)
	if found < 0:
		return
	## Back in the library for a moment so the move below is an ordinary zone change.
	lib.object_ids.push_front(found)
	var to := EngineEnums.ZoneId.BATTLEFIELD if str(fx.params.get("to", "HAND")) == "BATTLEFIELD" else EngineEnums.ZoneId.HAND
	engine.state.zones.move(found, to, pid)


## Exile a permanent, then return it to the battlefield under your control (CR 400.7: it's a new object).
static func _flicker(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var idx := int(fx.params.get("target", 0))
	if idx < 0 or idx >= entry.targets.size():
		return
	var obj: GameObject = engine.state.objects.get(int(entry.targets[idx]))
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var gone: GameObject = engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.EXILE, obj.owner_id)
	if gone == null:
		return
	## ("under its owner's control", and "that creature" from here on is the one that came back)
	var back: GameObject = engine.state.zones.move(gone.object_id, EngineEnums.ZoneId.BATTLEFIELD, gone.owner_id if bool(fx.params.get("owner", false)) else entry.controller_id)
	entry.ctx["last_moved"] = back.object_id if back != null else 0


static func _destroy_all_power(engine: RulesEngine, fx: AbilityEffect) -> void:
	var need := int(fx.params.get("min", 4))
	for oid in _bf_ids(engine):
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or not engine.is_creature_now(o) or engine.power_of(o) < need:
			continue
		engine.destroy_permanent(o)


## An emblem (CR 114) that says "Creatures you control get +N/+N and have <keywords>": a continuous effect that
## never ends.
## "You get an emblem with '...'" (CR 114): an object in the command zone whose abilities work from there. It isn't a permanent, and nothing
## removes it.
static func _emblem_of(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pids: Array = [entry.controller_id]
	if fx.params.has("target"):
		var i := int(fx.params["target"])
		pids = [TargetingManager.decode_player(int(entry.targets[i]))] if i >= 0 and i < entry.targets.size() else []
	elif fx.params.has("who"):
		pids = ex._players_for(engine, entry, str(fx.params["who"]))
	var text := "\n".join(PackedStringArray(fx.params["texts"]))
	for pid in pids:
		if int(pid) < 0 or int(pid) >= engine.state.players.size():
			continue
		var o := _ability_object(engine, int(pid), text, "Emblem", source)
		o.marks["emblem_of"] = source.object_id if source != null else entry.source_id
		engine.state.emblems.append({"player_id": int(pid), "text": text.replace("~", "this emblem"), "object_id": o.object_id})


## An object that isn't a permanent, whose static and triggered abilities work: an emblem, or a trigger that lasts for a while.
static func _ability_object(engine: RulesEngine, pid: int, text: String, called: String, source: GameObject) -> GameObject:
	var def := OracleIr.emblem_def(text)
	if source != null and source.definition is CardDefinition:
		def.name = "%s (%s)" % [called, (source.definition as CardDefinition).name] if called != "" else (source.definition as CardDefinition).name
	var o := GameObject.new()
	o.object_id = engine.state.next_object_id
	engine.state.next_object_id += 1
	o.owner_id = pid
	o.controller_id = pid
	o.zone = EngineEnums.ZoneId.COMMAND
	o.definition = def
	o.timestamp = engine.state.next_timestamp
	engine.state.next_timestamp += 1
	o.game = weakref(engine.state)
	if source != null:
		o.chosen_type = source.chosen_type
		o.chosen_color = source.chosen_color
		o.chosen_name = source.chosen_name
	engine.state.objects[o.object_id] = o
	engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).emblem_ids.append(o.object_id)
	engine.layers.forget_grants()
	return o


## "Whenever a creature dies this turn, ..." (CR 603.7): a triggered ability of the one who controls this, until it ends. "~" in what it
## does is the card that made it (`watch_of`).
## An ability a permanent gained for good: it works for its controller for as long as that permanent is there.
static func watch_while(engine: RulesEngine, entry: StackEntry, source: GameObject, text: String) -> void:
	var o := _ability_object(engine, entry.controller_id, text, "", source)
	o.marks["watch_of"] = source.object_id
	engine.state.watches.append({"object_id": o.object_id, "eot": false, "until_turn_of": -1, "while_here": source.object_id})


static func _watch(engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	## ("=x": the X of what made it)
	var text := str(fx.params["text"]).replace("=x", str(int(entry.ctx.get("x", 0))))
	var o := _ability_object(engine, entry.controller_id, text, "", source)
	o.marks["watch_of"] = entry.source_id if entry.object_id == 0 else entry.object_id
	## ("When you next cast a creature spell this turn, ...": gone once it has triggered)
	if bool(fx.params.get("once", false)):
		o.marks["watch_once"] = true
	var next_turn := str(fx.params.get("until", "")) == "UNTIL_YOUR_NEXT_TURN"
	engine.state.watches.append({"object_id": o.object_id, "eot": not next_turn and str(fx.params.get("until", "")) != "EVER", "until_turn_of": entry.controller_id if next_turn else -1, "text": text,
		"combat": str(fx.params.get("until", "")) == "COMBAT"})
	## ("until the end of your next turn": LayerManager.end_watches)
	if str(fx.params.get("until", "")) == "NEXT_TURN_END":
		(engine.state.watches.back() as Dictionary).merge({"eot": false, "after": [entry.controller_id, engine.state.players[entry.controller_id].turns_taken]}, true)


static func _emblem(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var eff := ContinuousEffect.new()
	eff.until_eot = false
	eff.controller_id = entry.controller_id
	eff.source_id = 0
	eff.query = {"type": "creature", "controller_id": entry.controller_id}
	eff.power = int(fx.params.get("power", 0))
	eff.toughness = int(fx.params.get("toughness", 0))
	for k in fx.params.get("keywords", []):
		eff.add_keywords.append(str(k))
	eff.timestamp = engine.state.next_timestamp
	engine.state.next_timestamp += 1
	engine.state.effects.append(eff)
	engine.state.emblems.append({"player_id": entry.controller_id, "text": "Creatures you control get +%d/+%d%s." % [eff.power, eff.toughness, (" and have " + ", ".join(eff.add_keywords).to_lower()) if not eff.add_keywords.is_empty() else ""]})


# --- Gift (CR 702.174) --------------------------------------------------------------------------------

## The promised gift: the opponent draws a card (gift a card) or gets the token.
static func _gift(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var kind := str(fx.params.get("kind", "card"))
	for p in engine.state.players:
		if p.player_id == entry.controller_id or p.lost:
			continue
		match kind:
			"card", "extra card":
				engine.draw_card(p.player_id)
			"treasure", "food", "clue":
				var d := TokenCatalog.new().definition_for(kind)
				var t: GameObject = engine.state.zones.create(p.player_id, EngineEnums.ZoneId.BATTLEFIELD, {definition = d, is_token = true, controller_id = p.player_id})
				if t != null:
					_log_enter(engine, p.player_id, t)
					engine.executor.more_tokens(engine, p.player_id, d)
			"tapped fish", "octopus":
				var fish := kind == "tapped fish"
				var made := AbilityEffect.new()
				made.kind = &"CREATE_TOKEN"
				made.params = {"spec": {"p": "1" if fish else "8", "t": "1" if fish else "8", "colors": ["U"], "subtypes": ["Fish" if fish else "Octopus"], "keywords": [], "artifact": false},
					"count": 1, "tapped": fish, "for": "PID_%d" % p.player_id}
				ex._apply(engine, entry, source, made)
			"extra turn":
				engine.state.extra_turns.insert(0, {"pid": p.player_id, "lose": false, "skip": []})
		break


## "Return target creature card from your graveyard to your hand" when the gift was promised (Consumed by Greed).
## The card is picked as the spell resolves, so a cast without the gift needs no graveyard target.
static func _return_card_choice(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var gy: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, pid)
	if gy == null:
		return
	var ty := str(fx.params.get("type", "creature"))
	var options: Array = []
	var best := -1
	var best_mv := -1
	for gid in gy.object_ids:
		var d := _def(engine.state.objects.get(gid))
		if d != null and d.type_line.to_lower().contains(ty):
			options.append(ex._card_option(engine, int(gid)))
			if d.cmc > best_mv:
				best_mv = d.cmc
				best = int(gid)
	if options.is_empty():
		return
	var ans := ex._ask(engine, entry, pid, "return_card", "Return a %s card from your graveyard to your hand." % ty, options)
	if ans.s == "paused":
		return
	var pick := int(ans.value) if ans.s == "picked" else best
	var to := EngineEnums.ZoneId.BATTLEFIELD if str(fx.params.get("to", "HAND")) == "BATTLEFIELD" else EngineEnums.ZoneId.HAND
	if engine.state.objects.has(pick):
		engine.state.zones.move(pick, to, pid)


## "Target opponent sacrifices a creature with the greatest power among creatures they control." They pick among tied.
static func _sacrifice_greatest(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var idx := int(fx.params.get("target", 0))
	var opp := -1
	if idx >= 0 and idx < entry.targets.size():
		opp = TargetingManager.decode_player(int(entry.targets[idx]))
	if opp < 0:
		return
	var top := -1000
	var tied: Array = []
	for oid in _bf_ids(engine):
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or o.controller_id != opp or not engine.is_creature_now(o):
			continue
		var pw := engine.power_of(o)
		if pw > top:
			top = pw
			tied = [o.object_id]
		elif pw == top:
			tied.append(o.object_id)
	if tied.is_empty():
		return
	var pick := int(tied[0])
	if tied.size() > 1:
		var options: Array = []
		for t in tied:
			options.append(ex._card_option(engine, int(t)))
		var ans := ex._ask(engine, entry, opp, "sac_greatest", "Sacrifice one of your creatures with the greatest power.", options)
		if ans.s == "paused":
			return
		if ans.s == "picked":
			pick = int(ans.value)
	var victim: GameObject = engine.state.objects.get(pick)
	if victim != null and victim.zone == EngineEnums.ZoneId.BATTLEFIELD:
		engine.state.zones.sacrifice(pick)


# --- Pack tactics payoff, Angelic Destiny, Sunfall ------------------------------------------------------

## "You may put a Dragon creature card from your hand onto the battlefield tapped and attacking." (CR 506.3)
static func _put_from_hand_attacking(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var sub := str(fx.params.get("subtype", ""))
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	if hand == null:
		return
	var options: Array = []
	var best := -1
	var best_mv := -1
	for hid in hand.object_ids:
		var d := _def(engine.state.objects.get(hid))
		if d != null and d.is_creature() and (sub == "" or Query._subtype_words(d.type_line).has(sub)):
			options.append(ex._card_option(engine, int(hid)))
			if d.cmc > best_mv:
				best_mv = d.cmc
				best = int(hid)
	if options.is_empty():
		return
	var ans := ex._ask(engine, entry, pid, "put_attacking", "Put a %s from your hand onto the battlefield tapped and attacking?" % (sub if sub != "" else "creature"), options, true)
	if ans.s == "paused" or ans.s == "declined":
		return
	var pick := int(ans.value) if ans.s == "picked" else best
	var landed: GameObject = engine.state.zones.move(pick, EngineEnums.ZoneId.BATTLEFIELD, pid)
	if landed == null:
		return
	engine.land_tapped(landed)
	if engine.state.combat is CombatState:
		(engine.state.combat as CombatState).join(landed.object_id, source.object_id if source != null else 0)


## "Return ~ to its owner's hand": Angelic Destiny from the graveyard; a resolving spell (Research the Deep: "If you win, return ~
## to its owner's hand") goes to the hand instead of the graveyard as it finishes (MagicStack, CR 608.2n); a permanent's own ability
## from the battlefield.
static func _return_self_hand(engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	if source == null:
		return
	if entry.kind == StackEntry.Kind.SPELL and source.zone == EngineEnums.ZoneId.STACK:
		entry.ctx["hand_self"] = true
		return
	if source.zone != EngineEnums.ZoneId.GRAVEYARD and source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	engine.state.zones.move(source.object_id, EngineEnums.ZoneId.HAND, source.owner_id)


static func _exile_all(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var n := 0
	## "... until ~ leaves the battlefield": nothing is exiled when it has left already (CR 610.3)
	var held := bool(fx.params.get("until_leaves", false))
	if held and (source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD):
		return
	for o in ex._each(engine, entry, source, fx.params.get("query", {})):
		var obj: GameObject = o
		var token := obj.is_token
		var gone: GameObject = engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.EXILE, obj.owner_id)
		if gone != null or token:
			n += 1
		if held and gone != null and not token:
			var linked: Array = engine.state.exile_links.get(source.object_id, [])
			linked.append(gone.object_id)
			engine.state.exile_links[source.object_id] = linked
		## (Worldgorger Dragon: "return the exiled cards"; a token stays gone, CR 111.7)
		elif not token:
			ex._remember_exiled(engine, entry, gone)
	entry.ctx["exiled_count"] = n


# --- Demonstrate (CR 702.144) -------------------------------------------------------------------------

## "When you cast this spell, you may copy it. If you do, choose an opponent to also copy it."
static func _demonstrate(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> void:
	var spell := KeywordActions._cast_entry(engine, int(entry.ctx.get("spell_stack_id", 0)))
	if spell == null:
		return
	var pid := entry.controller_id
	var ans := ex._ask_yes_no(engine, entry, pid, "demonstrate", "Demonstrate: copy %s? (If you do, your opponent copies it too.)" % ex._name_of(engine, spell.object_id), [spell.object_id])
	if ans.s == "paused":
		return
	if ans.s == "picked" and not bool(ans.value):
		return
	var opp := -1
	for p in engine.state.players:
		if p.player_id != pid and not p.lost:
			opp = p.player_id
			break
	## The opponent's copy goes on the stack first, so yours resolves first (CR 702.144a, 707.10).
	if opp >= 0:
		copy_spell(engine, spell, opp)
	copy_spell(engine, spell, pid)


## Puts a copy of a spell on the stack under `controller` (CR 707.10). It has the spell's targets; when new ones may be chosen a
## person is asked as the copy resolves (AbilityExecutor._pick_copy_targets) and the bot's are picked here. `same_targets`: the card
## doesn't say "You may choose new targets for the copy."
static func copy_spell(engine: RulesEngine, spell: StackEntry, controller: int, same_targets: bool = false) -> StackEntry:
	var obj: GameObject = engine.state.objects.get(spell.object_id)
	var def := _def(obj)
	## (a copy of a copy, or of an epic spell that's long gone: what it was is in ctx.copy_def)
	if def == null and spell.ctx.get("copy_def") is CardDefinition:
		def = spell.ctx["copy_def"]
	if def == null:
		def = engine.state.left_defs.get(spell.object_id) as CardDefinition
	## "~ can't be copied." (Display of Power)
	if def != null and def.abilities.any(func(a: Ability) -> bool: return a.kind == &"STATIC" and bool(a.static_spec.get("cant_copy", false))):
		return null
	var first_id := spell.object_id if spell.object_id != 0 else spell.source_id
	var copy := StackEntry.new()
	copy.stack_id = engine.state.next_stack_id
	engine.state.next_stack_id += 1
	copy.kind = StackEntry.Kind.SPELL
	copy.object_id = 0
	copy.source_id = first_id
	copy.controller_id = controller
	copy.ability_id = spell.ability_id
	copy.effects = spell.effects.duplicate()
	copy.ctx = spell.ctx.duplicate()
	copy.ctx["copy"] = true
	copy.ctx["copy_def"] = def
	## (the choices made for the spell - kicked, X, how it was cast - are copied too, CR 707.10: kept for a permanent spell's token)
	if obj != null:
		copy.ctx["copy_choices"] = {"kicked": obj.kicked, "x_paid": obj.x_paid, "marks": obj.marks.duplicate()}
	copy.ctx.erase("targets_checked")
	for stale in ["new_targets", "copy_old_targets", "copy_new_targets", "storm"]:
		copy.ctx.erase(stale)
	var sp: Ability = def.spell_ability() if def != null else null
	var person := engine.interactive_seats.has(controller)
	if (same_targets or person) and spell.targets.size() == spell.target_slots.size():
		copy.targets = spell.targets.duplicate()
		copy.target_slots = spell.target_slots.duplicate()
		copy.ctx["new_targets"] = person and not same_targets
	elif sp != null and engine.targeting != null:
		var hostile := TargetingManager.effects_hostile(sp.effects)
		copy.ctx["aimed"] = true
		## New targets: rather something no other copy of the spell (or the spell) is aimed at already - two of them on one creature
		## would leave the later one without a legal target (CR 608.2b).
		var taken: Array = spell.targets.duplicate()
		for se in (engine.state.stack as MagicStack).entries:
			if (se as StackEntry).source_id == spell.object_id:
				taken.append_array((se as StackEntry).targets)
		for slot in (spell.target_slots if not spell.target_slots.is_empty() else sp.targets):
			var aim := TargetingManager.slot_hostile(slot, hostile)
			var tid := engine.targeting.auto_pick(engine, slot, spell.object_id, controller, aim, copy.targets)
			if taken.has(tid) and engine.state.objects.has(tid):
				var other := engine.targeting.auto_pick(engine, slot, spell.object_id, controller, aim, copy.targets + taken)
				## (but never one that's worse than sharing: the second Bolt doesn't go at your own face)
				if other >= 0 and (TargetingManager.auto_score(engine, other, controller, aim) >= 0 or TargetingManager.auto_score(engine, tid, controller, aim) < 0):
					tid = other
			if tid < 0 and not bool((slot as Dictionary).get("optional", false)):
				return null
			copy.targets.append(tid)
			copy.target_slots.append(slot)
	(engine.state.stack as MagicStack).push(copy)
	_one_more_copy(engine, spell, controller)
	engine.state.log.append(EngineEnums.EventType.ABILITY_ACTIVATED, controller, {object_id = spell.object_id, stack_id = copy.stack_id, copy = true})
	if engine.triggers != null:
		engine.triggers.on_spell_copied(engine, obj, controller, copy.stack_id)
		RulesEngine.Events.tell(engine, "EV_COPIED", {"player": controller, "objs": [obj] if obj != null else [], "ctx": {"spell_stack_id": copy.stack_id}})
	return copy


## "If you would copy a spell one or more times, instead copy it that many times plus an additional time. You may choose new targets for the
## additional copy." (Twinning Staff): once for each effect that makes copies.
static func _one_more_copy(engine: RulesEngine, spell: StackEntry, controller: int) -> void:
	var by: StackEntry = engine.state.acting.back() if not engine.state.acting.is_empty() else null
	var now := "%d:%d:%d:%d" % [spell.stack_id, controller, by.stack_id if by != null else 0, by.cursor if by != null else 0]
	if engine.state.copied_by == now:
		return
	var more := RulesEngine.RuleWords.standing(engine.state, "copy_more").filter(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == controller).size()
	if more == 0:
		return
	engine.state.copied_by = now
	for _i in more:
		copy_spell(engine, spell, controller)


# --- Sagas: read ahead (CR 714.3d) --------------------------------------------------------------------

## As a read-ahead Saga enters, its controller chooses a chapter; it gets that many lore counters and only that
## chapter triggers.
static func _read_ahead(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null or source.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var final := int(fx.params.get("final", 3))
	var options: Array = []
	var numerals := ["I", "II", "III", "IV", "V", "VI"]
	for c in range(1, final + 1):
		var text := ""
		for a in _def(source).abilities:
			var ab := a as Ability
			if ab != null and str(ab.trigger.get("on", "")) == "CHAPTER" and (ab.trigger.get("chapters", []) as Array).has(c):
				text = ab.text
		options.append({"value": c, "label": "Chapter %s" % numerals[c - 1], "detail": text})
	var ans := ex._ask(engine, entry, entry.controller_id, "read_ahead", "Read ahead: start %s at which chapter?" % ex._name_of(engine, source.object_id), options)
	if ans.s == "paused":
		return
	var chosen := int(ans.value) if ans.s == "picked" else 1
	engine.triggers.add_lore(engine, source, chosen, true)


# --- More precon effects --------------------------------------------------------------------------------

## "Discard any number of cards, then draw that many cards." Cards are picked one at a time; "Done" stops.
static func _discard_any_draw(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, most: int = 99) -> void:
	var pid := entry.controller_id
	var n := int(entry.ctx.get("dad_n", 0))
	var guard := 0
	## ("Discard up to two cards, then draw that many cards": no more than `most`)
	while guard < 20 and n < most:
		guard += 1
		var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
		if hand == null or hand.object_ids.is_empty():
			break
		var link := "dad_%d" % n
		var options: Array = []
		for hid in hand.object_ids:
			options.append(ex._card_option(engine, int(hid)))
		var ans := ex._ask(engine, entry, pid, link, "Discard a card to draw one? (%d discarded so far)" % n, options, true)
		if ans.s == "paused":
			return
		if ans.s == "auto":
			## The rival trades away its lands beyond the fifth and nothing else.
			var lands := Query.count_objects(engine.state, ex._ref(entry, null), {"controller": "SOURCE_CONTROLLER", "type": "land"})
			var pick := -1
			if lands >= 5:
				for hid2 in hand.object_ids:
					var d := _def(engine.state.objects.get(hid2))
					if d != null and d.is_land():
						pick = int(hid2)
						break
			if pick < 0:
				break
			engine.discard_card(pid, pick)
			n += 1
			entry.ctx["dad_n"] = n
			continue
		if ans.s != "picked":
			break
		engine.discard_card(pid, int(ans.value))
		n += 1
		entry.ctx["dad_n"] = n
	for _i in n:
		engine.draw_card(pid)
	entry.ctx["dad_n"] = 0


## "The owner of target nonland permanent puts it on their choice of the top or bottom of their library."
static func _tuck(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var obj: GameObject = null
	if bool(fx.params.get("self", false)):
		obj = engine.state.objects.get(entry.source_id)
	elif bool(fx.params.get("attached", false)):
		var on: GameObject = engine.state.objects.get(entry.source_id)
		obj = engine.state.objects.get(on.attached_to) if on != null else null
	else:
		var idx := int(fx.params.get("target", 0))
		if idx < 0 or idx >= entry.targets.size() or int(entry.targets[idx]) < 0:
			return
		obj = engine.state.objects.get(int(entry.targets[idx]))
	## ("When ~ dies, put it on top of its owner's library.": from the graveyard it's in by now)
	if obj == null or obj.is_token or (obj.zone != EngineEnums.ZoneId.BATTLEFIELD and not (bool(fx.params.get("self", false)) and obj.zone == EngineEnums.ZoneId.GRAVEYARD)):
		if obj != null and obj.is_token and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
			engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.LIBRARY, obj.owner_id)
		return
	var owner := obj.owner_id
	var where := str(fx.params.get("where", ""))
	if where in ["", "second"]:
		var ans := ex._ask(engine, entry, owner, "tuck", "Put %s %s or on the bottom of your library?" % [ex._name_of(engine, obj.object_id), "on the top" if where == "" else "second from the top"],
			[{"value": "top" if where == "" else "second", "label": "Top of library" if where == "" else "Second from the top"}, {"value": "bottom", "label": "Bottom of library"}])
		if ans.s == "paused":
			return
		where = str(ans.value) if ans.s == "picked" else ("top" if where == "" else "second")
	var moved: GameObject = engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.LIBRARY, owner)
	if moved != null and where == "shuffle":
		engine.shuffle_library(owner)
	if moved != null and where in ["bottom", "second"]:
		var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, owner)
		lib.object_ids.erase(moved.object_id)
		lib.object_ids.insert(mini(1, lib.object_ids.size()) if where == "second" else lib.object_ids.size(), moved.object_id)


## "Return target spell or creature to its owner's hand."
static func _bounce_any(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var idx := int(fx.params.get("target", 0))
	if idx < 0 or idx >= entry.targets.size():
		return
	var tid := int(entry.targets[idx])
	var on_stack := bool(fx.params.get("stack", false))
	if on_stack or tid >= TargetingManager.STACK_ID_BASE:
		var sid := tid if on_stack else tid - TargetingManager.STACK_ID_BASE
		for e in (engine.state.stack as MagicStack).entries:
			var se := e as StackEntry
			if se.stack_id == sid and se.object_id != 0:
				var spell: GameObject = engine.state.objects.get(se.object_id)
				(engine.state.stack as MagicStack).remove_by_stack_id(sid)
				if spell != null:
					engine.state.zones.move(spell.object_id, EngineEnums.ZoneId.HAND, spell.owner_id)
				return
		return
	var obj: GameObject = engine.state.objects.get(tid)
	if obj != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
		engine.state.zones.move(tid, EngineEnums.ZoneId.HAND, obj.owner_id)
