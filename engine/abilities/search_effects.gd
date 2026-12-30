extends RefCounted

## Searching and picking cards from hidden zones, more than "search your library for ..." (CR 701.19, 701.16): "Search its controller's
## graveyard, hand, and library for any number of cards with the same name as that spell and exile them", "Search your library and/or
## graveyard for ...", "Target opponent reveals their hand. You choose a nonland card from it. Exile that card." Effect SEARCH:
##   whose     whose zones (AbilityExecutor._players_for; without it, yours)
##   zones     ["LIBRARY", "GRAVEYARD", "HAND"]
##   show      REVEAL or LOOK: their hand is shown first; then a card that can be chosen must be (unless `may`)
##   picks     [{filter, n, any, up_to}]: n cards of each kind ("a Forest card and a Plains card"); any: as many as you like
##   all       no choice: every card that fits ("discards all cards with that name"); random: at random
##   may       "you may choose"
##   same_name TARGET_<n>, NAMED (the name chosen) or PICKED (the card chosen before): only cards with that name
##   different the cards found have different names
##   to        HAND, BATTLEFIELD (under your control), GRAVEYARD, EXILE, DISCARD, TOP, BOTTOM, THIRD (from the top), SHUFFLE or STAY;
##             tapped, face_down; until_leaves (exiled until ~ leaves the battlefield, CR 610.3)
## A library that was searched is shuffled after. What was picked is in ctx["picked_names"] and ctx["picked_ids"] for the rest of the ability.
## Preload this file, it has no class name: const SearchEffects := preload("res://engine/abilities/search_effects.gd").

const ZONES := {"LIBRARY": EngineEnums.ZoneId.LIBRARY, "GRAVEYARD": EngineEnums.ZoneId.GRAVEYARD, "HAND": EngineEnums.ZoneId.HAND}
const RuleWords = preload("res://engine/cards/rule_words.gd")
const PLACES := {"HAND": "to put into your hand", "BATTLEFIELD": "to put onto the battlefield", "GRAVEYARD": "to put into the graveyard", "EXILE": "to exile",
	"DISCARD": "for them to discard", "TOP": "to put on top of the library", "BOTTOM": "to put on the bottom of the library", "THIRD": "to put third from the top",
	"SHUFFLE": "to shuffle into the library", "STAY": ""}


## What `by` can find in the library of `owner` (CR 701.23): nothing with "Players can't search libraries" (static no_search {who, own}; own:
## only what they control themselves; PlayerState.no_search_turn), the top cards alone with "that player searches the top four cards of that
## library instead" (static search_top {who, n}).
static func open(engine: RulesEngine, by: int, owner: int) -> Array:
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, owner)
	if lib == null or cant(engine, by):
		return []
	var ids: Array = lib.object_ids
	for pair in RuleWords.standing(engine.state, "search_top"):
		var r: Dictionary = pair[1]["search_top"]
		if str(r["who"]) == "EACH" or (pair[0] as GameObject).controller_id != by:
			ids = ids.slice(0, int(r["n"]))
	return ids


static func cant(engine: RulesEngine, by: int) -> bool:
	if engine.state.players[by].no_search_turn == engine.state.turn_number:
		return true
	for pair in RuleWords.standing(engine.state, "no_search"):
		var r: Dictionary = pair[1]["no_search"]
		if str(r["who"]) != "EACH" and (pair[0] as GameObject).controller_id == by:
			continue
		## ("Any player may pay {2} for that player to ignore this effect until end of turn.")
		if bool(r.get("toll", false)) and int(engine.state.players[by].turn_facts.get("ignores_no_search", 0)) > 0:
			continue
		if not bool(r.get("own", false)) or engine.state.acting.is_empty() or (engine.state.acting.back() as StackEntry).controller_id == by:
			return true
	return false


static func run(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p := fx.params
	var owner := entry.controller_id
	if p.has("whose"):
		var who: Array = ex._players_for(engine, entry, str(p["whose"]))
		if who.is_empty():
			return
		owner = int(who[0])
	var wanted := ""
	var nobody := false
	if p.has("same_name"):
		wanted = _name_meant(engine, entry, source, str(p["same_name"]))
		nobody = wanted == ""
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, owner)
	var shown := ""
	if p.has("show"):
		shown = ", ".join(PackedStringArray(hand.object_ids.map(func(o: Variant) -> String: return ex._name_of(engine, int(o)))))
		if not entry.ctx.has("hand_shown_%d" % entry.cursor):
			entry.ctx["hand_shown_%d" % entry.cursor] = true
			ex._note(engine, entry.controller_id, "%s's hand: %s." % [engine.state.players[owner].name, shown if shown != "" else "(empty)"])
	var picked: Variant = [] if nobody else _pick(ex, engine, entry, source, p, owner, wanted, shown)
	if picked is Array:
		_finish(ex, engine, entry, owner, picked, p)


## The object ids chosen, or null while a person is still choosing.
static func _pick(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, owner: int, wanted: String, shown: String) -> Variant:
	var me := entry.controller_id
	var ref := ex._ref(entry, source)
	var picked: Array = []
	var names := {}
	var pi := 0
	for raw in p.get("picks", []):
		var pick: Dictionary = raw
		var any := bool(pick.get("any", false))
		## Every card of one name out of someone's deck, "discards all ...": all of them, there's nothing to choose.
		var all := bool(p.get("all", false)) or (wanted != "" and any)
		var n := 9999 if any or bool(p.get("all", false)) else ex._value(engine, entry, source, pick.get("n", 1))
		## (only a search for a kind of card may find nothing, CR 701.19b, 701.19c; from a hand everyone sees, a card that can be chosen is)
		var may_stop := any or bool(pick.get("up_to", false)) or bool(p.get("may", false)) \
			or (not p.has("show") and (wanted != "" or not (pick.get("filter", {}) as Dictionary).is_empty()))
		for i in n:
			var options := _options(ex, engine, owner, p, pick.get("filter", {}), ref, wanted, picked, names, all or bool(p.get("random", false)))
			if options.is_empty():
				break
			var got := -1
			if bool(p.get("random", false)):
				got = _at_random(engine, entry, options, "searchr%d_%d" % [pi, i])
			elif all or not engine.interactive_seats.has(me):
				got = _best(ex, engine, me, options, str(p.get("to", "")) == "SHUFFLE" or p.has("show"))
			else:
				var ans := ex._ask(engine, entry, me, "search%d_%d_%d" % [entry.cursor, pi, i], _question(engine, me, owner, p, picked.size(), may_stop, shown), options, may_stop)
				if ans.s == "paused":
					return null
				if ans.s != "picked":
					break
				got = int(ans.value)
			picked.append(got)
			if bool(p.get("different", false)):
				names[ex._name_of(engine, got)] = true
		pi += 1
	return picked


## (kept, so the same card is meant when the effect runs again after another choice)
static func _at_random(engine: RulesEngine, entry: StackEntry, options: Array, key: String) -> int:
	if not entry.ctx.has(key):
		entry.ctx[key] = int((options[engine.state.rng.randi_range(0, options.size() - 1)] as Dictionary)["value"])
	return int(entry.ctx[key])


static func _options(ex: AbilityExecutor, engine: RulesEngine, owner: int, p: Dictionary, filt: Dictionary, ref: GameObject, wanted: String, picked: Array,
		names: Dictionary, all: bool) -> Array:
	var out: Array = []
	var seen := {}
	for z in p.get("zones", ["LIBRARY"]):
		var zone: Zone = engine.state.zones.get_zone(int(ZONES[str(z)]), owner)
		if zone == null:
			continue
		for oid in (open(engine, ref.controller_id if ref != null else owner, owner) if str(z) == "LIBRARY" else zone.object_ids):
			var c: GameObject = engine.state.objects.get(oid)
			if c == null or picked.has(int(oid)) or not Query._matches(c, ref, filt):
				continue
			var nm := ex._name_of(engine, int(oid))
			if (wanted != "" and nm != wanted and not (wanted.begins_with("*") and Query.goes_by(c, wanted))) or names.has(nm) or (seen.has(nm + str(z)) and not all):
				continue
			seen[nm + str(z)] = true
			var o := ex._card_option(engine, int(oid))
			if (p.get("zones", []) as Array).size() > 1:
				o["label"] = "%s (%s)" % [str(o["label"]), str(z).to_lower()]
			out.append(o)
	return out


static func _question(engine: RulesEngine, me: int, owner: int, p: Dictionary, so_far: int, may_stop: bool, shown: String) -> String:
	var where := " and ".join(PackedStringArray((p.get("zones", []) as Array).map(func(z: Variant) -> String: return str(z).to_lower())))
	return "%s%s %s: choose a card %s%s%s.%s" % ["" if p.has("show") else "Search ", ("Your" if p.has("show") else "your") if owner == me else "%s's" % engine.state.players[owner].name, where,
		str(PLACES[str(p.get("to", "HAND"))]), ", %d chosen" % so_far if so_far > 0 else "", " (or skip)" if may_stop else "",
		"\nTheir hand: %s." % shown if shown != "" else ""]


## The rival's pick: what helps it most, or out of another player's hand the most expensive card.
static func _best(ex: AbilityExecutor, engine: RulesEngine, me: int, options: Array, by_price: bool) -> int:
	var best := -1
	var score := -1000000
	for o in options:
		var c: GameObject = engine.state.objects[int(o.value)]
		var sc := (c.definition as CardDefinition).cmc if by_price and c.definition is CardDefinition else ex._search_score(engine, me, c)
		if sc > score:
			score = sc
			best = int(o.value)
	return best


static func _finish(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, owner: int, picked: Array, p: Dictionary) -> void:
	var to := str(p.get("to", "HAND"))
	var used_library := picked.is_empty()
	var from_hand := 0
	var top: Array = []
	var found: Array = []
	var ids: Array = []
	for id in picked:
		var c: GameObject = engine.state.objects[int(id)]
		used_library = used_library or c.zone == EngineEnums.ZoneId.LIBRARY
		from_hand += 1 if c.zone == EngineEnums.ZoneId.HAND else 0
		found.append(ex._name_of(engine, int(id)))
		if to == "TOP" and c.zone == EngineEnums.ZoneId.LIBRARY:
			top.append(int(id))
			continue
		var moved := c if to == "STAY" and engine.state.found_by.is_empty() else _put(ex, engine, entry, owner, c, p)
		if moved != null:
			ids.append(moved.object_id)
	entry.ctx["picked_names"] = found
	entry.ctx["picked_ids"] = ids
	entry.ctx["searched_from_hand"] = from_hand
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, owner)
	## (whoever looks through it, not whose library it is)
	if (p.get("zones", []) as Array).has("LIBRARY"):
		engine.searched(entry.controller_id, owner)
	if to == "SHUFFLE" or ((p.get("zones", []) as Array).has("LIBRARY") and (used_library or not bool(p.get("and_or", false)))):
		engine.shuffle_library(owner)
	if not top.is_empty():
		ex._put_on_top(lib, top, engine)
	## (what was found is public, except a card put into a hand or on top unrevealed, or exiled face down)
	if not found.is_empty() and (bool(p.get("reveal", false)) or to in ["BATTLEFIELD", "GRAVEYARD"] or (to == "EXILE" and not bool(p.get("face_down", false)))):
		ex._note(engine, entry.controller_id, "Found %s." % ", ".join(PackedStringArray(found)))


static func _put(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, owner: int, c: GameObject, p: Dictionary) -> GameObject:
	var zm: ZoneManager = engine.state.zones
	match str(p.get("to", "HAND")):
		"BATTLEFIELD":
			var on: GameObject = zm.move(c.object_id, EngineEnums.ZoneId.BATTLEFIELD, entry.controller_id)
			if on != null:
				on.tapped = on.tapped or bool(p.get("tapped", false))
				entry.ctx["last_moved"] = on.object_id
				(entry.ctx.get_or_add("landed_ids", []) as Array).append(on.object_id)
			return on
		"DISCARD":
			return engine.discard_card(owner, c.object_id)
		"EXILE":
			return _exile(ex, engine, entry, owner, c, p)
		"GRAVEYARD":
			return zm.move(c.object_id, EngineEnums.ZoneId.GRAVEYARD, owner)
		"TOP", "BOTTOM", "THIRD", "SHUFFLE":
			var back: GameObject = zm.move(c.object_id, EngineEnums.ZoneId.LIBRARY, owner)
			var lib: Zone = zm.get_zone(EngineEnums.ZoneId.LIBRARY, owner)
			if back != null and lib.object_ids.has(back.object_id):
				lib.object_ids.erase(back.object_id)
				var at: int = {"TOP": 0, "THIRD": mini(2, lib.object_ids.size())}.get(str(p["to"]), lib.object_ids.size())
				lib.object_ids.insert(at, back.object_id)
			return back
	return zm.move(c.object_id, EngineEnums.ZoneId.HAND, owner)


static func _exile(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, owner: int, c: GameObject, p: Dictionary) -> GameObject:
	var holder: GameObject = engine.state.objects.get(entry.source_id)
	var until := bool(p.get("until_leaves", false))
	## (~ already left the battlefield: nothing happens, CR 610.3b)
	if until and (holder == null or holder.zone != EngineEnums.ZoneId.BATTLEFIELD):
		return null
	var from := c.zone
	var out: GameObject = engine.state.zones.move(c.object_id, EngineEnums.ZoneId.EXILE, owner)
	if out == null:
		return null
	out.face_down = bool(p.get("face_down", false))
	if until:
		out.marks["return_zone"] = from
		(engine.state.exile_links.get_or_add(holder.object_id, []) as Array).append(out.object_id)
	else:
		ex._remember_exiled(engine, entry, out)
	return out


## The name of the card "with the same name as that spell / creature / card" is about, even after it left; "" when there is none.
static func _name_meant(engine: RulesEngine, entry: StackEntry, source: GameObject, what: String) -> String:
	if what == "NAMED":
		return str(entry.ctx.get("named", source.chosen_name if source != null else ""))
	if what == "PICKED":
		var got: Array = entry.ctx.get("picked_names", [])
		return str(got[0]) if not got.is_empty() else ""
	## ("cards with the same name as the exiled card")
	if what == "EXILED":
		var gone: Array = entry.ctx.get("exiled_defs", [])
		return (gone[-1] as CardDefinition).name if not gone.is_empty() and gone[-1] is CardDefinition else ""
	var id := int(entry.ctx.get("object_id", 0))
	## ("if it has the same name as that card": the card the cost used)
	if what == "PAID":
		id = int(entry.ctx.get("paid_card", 0))
	if what.begins_with("TARGET_"):
		var slot := int(what.substr(7))
		var known: Dictionary = entry.ctx.get("t_names", {})
		if known.has(slot):
			return str(known[slot])
		id = int(entry.targets[slot]) if slot < entry.targets.size() else 0
	var o: GameObject = engine.state.objects.get(id)
	## ("all tokens with the same name as that creature": it has left the battlefield)
	if what == "EVENT" and (o == null or o.zone != EngineEnums.ZoneId.BATTLEFIELD):
		## (a spell is still on the stack, and never was on the battlefield)
		var left: Variant = engine.as_it_left(id).get("old")
		if left is GameObject:
			o = left
	## (a face-down permanent has no name, CR 708.2a)
	if o != null and o.face_down and o.zone == EngineEnums.ZoneId.BATTLEFIELD:
		return ""
	return ("*" if engine.state.all_names.has(id) else "") + (o.definition as CardDefinition).name if o != null and o.definition is CardDefinition else ""
