extends RefCounted
## "Once during each of your turns, you may cast a permanent spell with mana value 2 or less from your graveyard." (Lurrus), "You may play
## lands and cast spells from the top of your library. If you cast a spell this way, pay life equal to its mana value rather than pay its
## mana cost." (Bolas's Citadel): what a permanent, an emblem or an effect that has resolved lets a player play from their graveyard or off
## the top of their library (CR 601.3b, 305.1). Written by ZoneWords; the casts themselves are OwnCasts' (mode "own_cast", own_idx: the
## permission's key).
##
## A permission: {zone GRAVEYARD / LIBRARY, lands (a query; none: no lands), spells [queries], once (one card a turn; for an effect: one
## card), my_turn, there (how it got to the graveyard this turn), each_kind (one of each permanent type a turn, Muldrotha), parts + text (what else it costs, CastCosts), life (its mana
## value in life instead of its mana cost), free, flash, exile (instead of the graveyard), riders [{for (only spells like this), with
## {counter: n}, tapped, then [effects on the permanent as it enters], when [effects of a "when you do" ability], cast (not for lands)}]}
## It's a static's `zone_play`, or an entry of PlayerState.zone_plays (effect ZONE_PLAY, until the end of the turn).
## No class_name: preload it (ZoneCasts).

const ZONES := {"GRAVEYARD": EngineEnums.ZoneId.GRAVEYARD, "LIBRARY": EngineEnums.ZoneId.LIBRARY, "HAND": EngineEnums.ZoneId.HAND, "EXILE": EngineEnums.ZoneId.EXILE,
	"MY_EXILE": EngineEnums.ZoneId.EXILE}
## Another price for a card you could cast anyway (CR 118.9): HAND, EXILE (only what you may cast from there), CAST (from wherever you cast it: a
## commander too), HAND_TOP (your hand, or the top card of your library). `free`, `mana` ("{W}{U}{B}{R}{G}", or "MV": generic, as much as its mana
## value) or `parts` with `instead` say what it costs.
const PRICES := ["HAND", "EXILE", "CAST", "HAND_TOP"]
const KINDS := ["battle", "planeswalker", "enchantment", "artifact", "creature", "land"]
## ("for each nonland card type, you may cast a spell of that type")
const SPELL_KINDS := ["battle", "planeswalker", "enchantment", "artifact", "creature", "instant", "sorcery", "kindred"]


## Every permission this player has now: [{key, spec, source, used}] (used: the record of what was played with it).
static func all(engine: RulesEngine, pid: int) -> Array:
	var out: Array = []
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	for oid in (bf.sources() if bf != null else []):
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or o.face_down or o.phased_out or not (o.definition is CardDefinition):
			continue
		var list: Array = (o.definition as CardDefinition).abilities
		for i in list.size():
			var ab := list[i] as Ability
			if ab == null or ab.kind != &"STATIC" or ab.unparsed or not ab.static_spec.has("zone_play") or engine.layers.loses_abilities(engine.state, o) or not ab.stands(o):
				continue
			## ("Any player may cast ...": Aluren)
			if o.controller_id != pid and not bool(ab.static_spec.get("zone_anyone", false)):
				continue
			out.append({"key": "%d:%d" % [oid, i], "spec": ab.static_spec["zone_play"], "source": o, "used": o.marks.get_or_add("zone_played", {}).get_or_add(i, {})})
	for lent in engine.state.players[pid].zone_plays:
		## (for the turn it was given in)
		if int((lent as Dictionary).get("turn", engine.state.turn_number)) != engine.state.turn_number:
			continue
		## ("the next spell you cast this turn": another one was cast since)
		if bool((lent["spec"] as Dictionary).get("next", false)) and engine.state.players[pid].spells_this_turn.size() != int((lent as Dictionary).get("casts", 0)):
			## ("the next spell you cast this turn of the chosen type": others don't count)
			var kinds: Array = (lent["spec"] as Dictionary).get("spells", [{}])
			if (engine.state.players[pid].spells_cast as Array).slice(int((lent as Dictionary).get("casts", 0))).any(func(o: GameObject) -> bool:
				return kinds.any(func(q: Dictionary) -> bool: return q.is_empty() or Query._matches(o, o, q))):
				continue
		var permit := {"key": "now:%d" % int(lent["n"]), "spec": lent["spec"], "source": engine.state.objects.get(int(lent["source"])), "used": lent["used"]}
		for k in ["ids", "yard_of", "hand_of", "top_of"]:
			if (lent as Dictionary).has(k):
				permit[k] = lent[k]
		out.append(permit)
	return out


static func any_for(engine: RulesEngine, pid: int, zone: int) -> bool:
	return all(engine, pid).any(func(p: Dictionary) -> bool: return int(ZONES.get(str(p["spec"]["zone"]), -1)) == zone or (str(p["spec"]["zone"]) == "HAND_TOP" and zone == EngineEnums.ZoneId.LIBRARY))


## Whether the card is somewhere the permission is about.
static func _near(engine: RulesEngine, pid: int, obj: GameObject, where: String) -> bool:
	if not where in PRICES:
		return (engine.yard_is(pid, obj) if where == "GRAVEYARD" else obj.owner_id == pid) and obj.zone == int(ZONES[where])
	match obj.zone:
		EngineEnums.ZoneId.HAND:
			return where != "EXILE" and obj.owner_id == pid
		EngineEnums.ZoneId.COMMAND:
			return where == "CAST" and obj.owner_id == pid
		EngineEnums.ZoneId.LIBRARY:
			return where == "HAND_TOP" and obj.owner_id == pid
		EngineEnums.ZoneId.EXILE:
			## (a permission for one of several cards is used up as it's cast its own way: PlayEffects)
			return where in ["EXILE", "CAST"] and engine.can_play_from_exile(pid, obj) and not RulesEngine.PlayEffects.allowed(engine, pid, obj).has("pool")
	return false


## Which queries of the permission the card fits: null for none.
static func _fit(engine: RulesEngine, pid: int, permit: Dictionary, obj: GameObject) -> bool:
	var spec: Dictionary = permit["spec"]
	if obj == null or not (obj.definition is CardDefinition):
		return false
	## ("from among cards in graveyards": anyone's)
	if permit.has("yard_of"):
		if obj.zone != EngineEnums.ZoneId.GRAVEYARD or obj.owner_id != int(permit["yard_of"]):
			return false
	## ("from that player's hand")
	elif permit.has("hand_of"):
		if obj.zone != EngineEnums.ZoneId.HAND or obj.owner_id != int(permit["hand_of"]):
			return false
	## ("you may play the top card of their library")
	elif permit.has("top_of"):
		if obj.zone != EngineEnums.ZoneId.LIBRARY or obj.owner_id != int(permit["top_of"]):
			return false
	elif not (bool(spec.get("any_yard", false)) and obj.zone == EngineEnums.ZoneId.GRAVEYARD) and not _near(engine, pid, obj, str(spec["zone"])):
		return false
	if bool(spec.get("my_turn", false)) and engine.state.active_player_id != pid:
		return false
	if spec.has("there") and not _there(engine, obj, str(spec["there"])):
		return false
	## ("from among cards you own exiled with ~")
	if bool(spec.get("with_source", false)) and (permit["source"] == null or obj.face_down or int(obj.marks.get("exiled_with", 0)) != (permit["source"] as GameObject).object_id):
		return false
	## ("During your main phase, ...")
	if bool(spec.get("main", false)) and not engine.state.step in [EngineEnums.Step.PRECOMBAT_MAIN, EngineEnums.Step.POSTCOMBAT_MAIN]:
		return false
	## ("the first spell each player casts during each of their turns")
	if bool(spec.get("first_spell", false)) and not engine.state.players[pid].spells_this_turn.is_empty():
		return false
	## ("a card that shares a color with that spell")
	if bool(spec.get("discard_like", false)) and _like_it(engine, pid, obj).is_empty():
		return false
	if permit.has("ids") and not (permit["ids"] as Array).has(obj.object_id):
		return false
	if spec.has("mv_most") and not (obj.definition as CardDefinition).is_land():
		var asked := StackEntry.new()
		asked.controller_id = pid
		asked.source_id = (permit["source"] as GameObject).object_id if permit["source"] != null else 0
		if (obj.definition as CardDefinition).cmc > engine.executor._value(engine, asked, permit["source"], spec["mv_most"]):
			return false
	## ("instant and sorcery spells from the top of your graveyard")
	if bool(spec.get("yard_top", false)) and int((engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, pid).object_ids + [0])[0]) != obj.object_id:
		return false
	if obj.zone == EngineEnums.ZoneId.LIBRARY:
		var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, obj.owner_id)
		if lib.object_ids.is_empty() or int(lib.object_ids[0]) != obj.object_id:
			return false
	var used: Dictionary = permit["used"]
	var spent := int(used.get("turn", -1)) == engine.state.turn_number
	if bool(spec.get("once", false)) and spent:
		return false
	if bool(spec.get("each_kind", false)) and _kind_left(engine, permit, obj) == "":
		return false
	var src: GameObject = permit["source"] if permit["source"] != null else obj
	if (obj.definition as CardDefinition).is_land():
		return spec.has("lands") and ((spec["lands"] as Dictionary).is_empty() or Query._matches(obj, src, spec["lands"]))
	return (spec.get("spells", []) as Array).any(func(q: Dictionary) -> bool: return q.is_empty() or Query._matches(obj, src, q))


## "cards in your graveyard that were put there from your library this turn" / "that were milled this turn" / "you've surveilled this turn"
static func _there(engine: RulesEngine, obj: GameObject, how_: String) -> bool:
	if int(obj.marks.get("gy_turn", -1)) != engine.state.turn_number:
		return false
	match how_:
		"LIBRARY":
			return int(obj.marks.get("gy_from", -1)) == EngineEnums.ZoneId.LIBRARY
		"NOT_BATTLEFIELD":
			return int(obj.marks.get("gy_from", -1)) != EngineEnums.ZoneId.BATTLEFIELD
		"MILLED", "SURVEILLED":
			return bool(obj.marks.get("gy_" + how_.to_lower(), false))
	return false


## "a permanent spell of each permanent type": the type it's played as, "" when every one it has was used this turn.
static func _kind_left(engine: RulesEngine, permit: Dictionary, obj: GameObject) -> String:
	var used: Dictionary = permit["used"]
	var gone: Array = used.get("kinds", []) if int(used.get("turn", -1)) == engine.state.turn_number else []
	var line := (obj.definition as CardDefinition).type_line.to_lower()
	for k in (SPELL_KINDS if bool((permit["spec"] as Dictionary).get("spell_kinds", false)) else KINDS):
		if line.contains(k) and not gone.has(k):
			return k
	return ""


## The permissions that cover this card now.
static func open_for(engine: RulesEngine, pid: int, obj: GameObject) -> Array:
	if obj == null or obj.zone in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.STACK]:
		return []
	return all(engine, pid).filter(func(p: Dictionary) -> bool: return _fit(engine, pid, p, obj))


## How a card is cast with the permission `key` (OwnCasts' words), {} when it can't be.
static func how(engine: RulesEngine, pid: int, obj: GameObject, key: String) -> Dictionary:
	for p in open_for(engine, pid, obj):
		if str(p["key"]) == key:
			var out: Dictionary = (p["spec"] as Dictionary).duplicate()
			out["permit"] = key
			## ("~ can't be beamed up to cast a spell this way")
			if out.get("parts", []).any(func(alts: Array) -> bool: return alts.any(func(c: Dictionary) -> bool: return bool(c.get("not_giver", false)))) and p["source"] != null:
				out["parts"] = (out["parts"] as Array).duplicate(true)
				for alts in out["parts"]:
					for c in alts:
						c["query"] = (c["query"] as Dictionary).merged({"none": [{"ids": [(p["source"] as GameObject).object_id]}]})
			if bool(out.get("discard_like", false)):
				out["instead"] = true
				out["parts"] = [[{"kind": "discard", "n": 1, "query": {"ids": _like_it(engine, pid, obj)}, "text": "discard a card that shares a color with it"}]]
				out["text"] = "discard a card that shares a color with it"
			return out
	return {}


## The other cards of that hand that share a color with the card.
static func _like_it(engine: RulesEngine, pid: int, obj: GameObject) -> Array:
	return Array(engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid).object_ids).filter(func(id: int) -> bool:
		var c: GameObject = engine.state.objects.get(id)
		return c != null and c != obj and Array(c.colors_now()).any(func(k: Variant) -> bool: return Array(obj.colors_now()).has(k)))


static func label(how_: Dictionary, def: CardDefinition) -> String:
	if bool(how_.get("free", false)):
		return "Cast without paying its mana cost"
	if bool(how_.get("life", false)):
		return "Cast by paying %d life" % def.cmc
	if how_.has("mana"):
		return "Cast for %s" % ("{%d}" % def.cmc if str(how_["mana"]) == "MV" else str(how_["mana"]))
	if bool(how_.get("instead", false)):
		return "Cast: %s" % str(how_["text"])
	if bool(how_.get("discard_like", false)):
		return "Cast: discard a card that shares a color with it"
	return "Cast %s%s" % [def.mana_cost, ", " + str(how_["text"]) if how_.has("text") else ""]


static func detail(engine: RulesEngine, permit: Dictionary) -> String:
	var src: GameObject = permit["source"]
	var name := (src.definition as CardDefinition).name if src != null and src.definition is CardDefinition else "An effect"
	if str(permit["spec"]["zone"]) in PRICES:
		return "Instead of its mana cost: %s%s" % [name, " (once a turn)" if bool((permit["spec"] as Dictionary).get("once", false)) else ""]
	return "%s lets you cast it from %s%s" % [name, {"GRAVEYARD": "your graveyard", "MY_EXILE": "exile"}.get(str(permit["spec"]["zone"]), "the top of your library"),
		" (once a turn)" if bool((permit["spec"] as Dictionary).get("once", false)) else ""]


static func _use(engine: RulesEngine, permit: Dictionary, obj: GameObject) -> void:
	var used: Dictionary = permit["used"]
	if int(used.get("turn", -1)) != engine.state.turn_number:
		used["kinds"] = []
	if bool((permit["spec"] as Dictionary).get("each_kind", false)):
		(used["kinds"] as Array).append(_kind_left(engine, permit, obj))
	used["turn"] = engine.state.turn_number


static func _riders(spec: Dictionary, obj: GameObject, src: GameObject) -> Array:
	return (spec.get("riders", []) as Array).filter(func(r: Dictionary) -> bool: return not r.has("for") or Query._matches(obj, src if src != null else obj, r["for"]))


## The spell was cast with a permission: it's used, and the spell remembers what comes with it. `was`: the card as it was where it was cast from.
static func cast_with(engine: RulesEngine, pid: int, spell: GameObject, how_: Dictionary) -> void:
	for p in all(engine, pid):
		if str(p["key"]) != str(how_.get("permit", "")):
			continue
		_use(engine, p, spell)
		if bool(how_.get("exile", false)):
			spell.marks["spell goes to exile"] = true
		for r in _riders(p["spec"], spell, p["source"]):
			for with in (r as Dictionary).get("with", {}):
				(spell.marks.get_or_add("enter_with", []) as Array).append({"name": str(with), "n": int(r["with"][with])})
			if r.has("when"):
				_when(engine, pid, p["source"], r["when"])
			if r.has("tapped") or r.has("then"):
				(spell.marks.get_or_add("zone_riders", []) as Array).append(r)


## A land from there: "" when no permission covers it, else it's played with the first that does.
static func land_key(engine: RulesEngine, pid: int, obj: GameObject) -> String:
	if obj == null or not (obj.definition is CardDefinition) or not (obj.definition as CardDefinition).is_land():
		return ""
	var open := open_for(engine, pid, obj)
	return str(open[0]["key"]) if not open.is_empty() else ""


## (called before the land moves; what comes back is done to the land once it's on the battlefield: land_landed)
static func play_land(engine: RulesEngine, pid: int, obj: GameObject) -> Array:
	for p in open_for(engine, pid, obj):
		_use(engine, p, obj)
		var riders := _riders(p["spec"], obj, p["source"]).filter(func(r: Dictionary) -> bool: return not r.has("cast"))
		for r in riders:
			if (r as Dictionary).has("when"):
				_when(engine, pid, p["source"], r["when"])
		return riders
	return []


static func _when(engine: RulesEngine, pid: int, source: GameObject, effects: Array) -> void:
	engine.put_synthetic(source, pid, _built(effects), {})


static func _built(effects: Array) -> Array:
	var out: Array = []
	for d in effects:
		var fx := AbilityEffect.new()
		fx.kind = StringName(str((d as Dictionary).get("kind", "")))
		fx.params = ((d as Dictionary).get("params", {}) as Dictionary).duplicate(true)
		out.append(fx)
	return out


## What comes with it, as the permanent enters: "it enters tapped", "it gains haste until end of turn", 'it gains "When ~ dies, ..."'.
static func landed(engine: RulesEngine, o: GameObject, riders: Array = []) -> void:
	if o == null or o.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	for r in riders + (o.marks.get("zone_riders", []) as Array):
		if bool((r as Dictionary).get("tapped", false)):
			o.tapped = true
		for with in ((r as Dictionary).get("with", {}) if not riders.is_empty() else {}):
			engine.add_counters(o, str(with), int(r["with"][with]))
		if (r as Dictionary).has("then"):
			var entry := StackEntry.new()
			entry.kind = StackEntry.Kind.TRIGGERED
			entry.source_id = o.object_id
			entry.controller_id = o.controller_id
			entry.effects = _built(r["then"])
			## (something to choose: riot)
			if bool((r as Dictionary).get("ask", false)):
				engine.put_synthetic(o, o.controller_id, entry.effects, {"object_id": o.object_id})
				continue
			for fx in entry.effects:
				if engine.executor._late_gates_pass(engine, entry, o, fx):
					engine.executor._apply(engine, entry, o, fx)
	o.marks.erase("zone_riders")


## ZONE_PLAY: "Until end of turn, you may cast creature spells from your graveyard."
static func lend(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	for pid in ex._players_for(engine, entry, str(p.get("who", "CONTROLLER"))):
		var st: PlayerState = engine.state.players[int(pid)]
		engine.state.zone_play_n += 1
		var lent := {"n": engine.state.zone_play_n, "spec": p["spec"], "source": entry.source_id, "used": {}, "turn": engine.state.turn_number, "casts": st.spells_this_turn.size()}
		## ("a creature spell from that player's graveyard")
		if (p["spec"] as Dictionary).has("yard_of"):
			var whose: Array = ex._players_for(engine, entry, str(p["spec"]["yard_of"]))
			if whose.is_empty():
				continue
			lent["yard_of"] = int(whose[0])
		if (p["spec"] as Dictionary).has("hand_of"):
			var holder: Array = ex._players_for(engine, entry, str(p["spec"]["hand_of"]))
			if holder.is_empty():
				continue
			lent["hand_of"] = int(holder[0])
		if (p["spec"] as Dictionary).has("top_of"):
			var stacked: Array = ex._players_for(engine, entry, str(p["spec"]["top_of"]))
			if stacked.is_empty():
				continue
			lent["top_of"] = int(stacked[0])
		if p.has("target"):
			var slot := int(p["target"])
			if slot >= entry.targets.size() or int(entry.targets[slot]) == TargetingManager.NO_TARGET:
				continue
			lent["ids"] = [int(entry.targets[slot])]
		elif bool(p.get("now", false)):
			## (only the cards that are there as it resolves, CR 611.2c)
			lent["ids"] = engine.state.zones.get_zone(int(ZONES[str(p["spec"]["zone"])]), int(pid)).object_ids.duplicate()
		st.zone_plays.append(lent)
