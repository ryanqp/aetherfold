extends RefCounted
## What players can't do: "Your opponents can't cast noncreature spells", "Players can't play lands", "Target player can't cast spells this
## turn", "Its activated abilities can't be activated this turn" (CR 101.2: "can't" beats "can"). Preloaded where it is used: Bans.
##
## A ban: {"who", "cast"?: {filter, zones, not_hand, max}, "land"?: {filter, zones}, "activate"?: {filter, no_mana_ok, loyalty_ok, loyalty_only},
##   "turn"?: "YOURS" (only in the turn of the ban's controller) / "THEIRS" (only in the banned player's own turn), "combat"?: true,
##   "attacked"?: true (only a player who attacked with a creature this turn), "attacked_me"?: true (only one who attacked you or your planeswalkers), "more_than_you"?: query}.
## who: YOU, OPPONENT, ANY, ENCHANTED_PLAYER, HOST_CONTROLLER, DEFENDER. A static carries it as {"ban": {...}}; an effect (BAN) adds it to
## GameState.bans for a turn, until its controller's next turn, or for the rest of the game.


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string(pattern).search(s)


# --- Reading ----------------------------------------------------------------------------------------------

const SUBJECTS := {"you": "YOU", "players": "ANY", "each player": "ANY", "your opponents": "OPPONENT", "each opponent": "OPPONENT", "opponents": "OPPONENT",
	"enchanted player": "ENCHANTED_PLAYER", "enchanted creature's controller": "HOST_CONTROLLER", "enchanted permanent's controller": "HOST_CONTROLLER",
	"defending player": "DEFENDER"}


## "your opponents can't cast blue creature spells" (lower case, no last period) as a ban; {} when any of it isn't understood.
static func read(low: String) -> Dictionary:
	var out := {}
	var t := low
	var lead := _m("^(during your turn|during each player's turn|as long as ~ is attacking), (.+)$", t)
	if lead != null:
		t = lead.get_string(2)
		if lead.get_string(1) == "during your turn":
			out["turn"] = "YOURS"
		elif lead.get_string(1) != "as long as ~ is attacking" or not t.begins_with("defending player "):
			return {}
	var m := _m("^(.+?) can't (.+)$", t)
	if m == null:
		return {}
	var who := m.get_string(1)
	var tail := _m("^(each (?:opponent|player)) who (attacked with a creature this turn|controls more ([a-z]+) than you)$", who)
	if tail != null:
		who = tail.get_string(1)
		if tail.get_string(3) == "":
			out["attacked"] = true
		else:
			var mq: Dictionary = OracleIr.new()._general_query("target " + OracleIr._singular_type(tail.get_string(3)).to_lower())
			if mq.is_empty() or not OracleIr.words_known(mq):
				return {}
			out["more_than_you"] = mq
	if not SUBJECTS.has(who):
		return {}
	out["who"] = SUBJECTS[who]
	if out["who"] == "DEFENDER" and lead == null:
		return {}
	var what := read_what(m.get_string(2))
	if what.is_empty():
		return {}
	for k in what:
		if out.has(k):
			return {}
	out.merge(what)
	return out


## "cast creature spells", "play lands or cast spells from your hand", "cast spells or activate abilities of artifacts, creatures, or
## enchantments", "cast more than one spell each turn during combat" -> the cast / land / activate parts of a ban.
static func read_what(text: String) -> Dictionary:
	var out := {}
	var t := text
	var m := _m("^(.+?) during (combat|your turn|their own turns?)$", t)
	if m != null:
		t = m.get_string(1)
		match m.get_string(2):
			"combat":
				out["combat"] = true
			"your turn":
				out["turn"] = "YOURS"
			_:
				out["turn"] = "THEIRS"
	for part in RegEx.create_from_string("(?: or |, or |, and | and )(?=(?:cast|play|activate) )").sub(t, "|", true).split("|"):
		var p := str(part).strip_edges()
		if p.begins_with("cast "):
			var c := _read_cast(p.substr(5))
			if c.is_empty() or out.has("cast"):
				return {}
			out["cast"] = c
		elif p.begins_with("play "):
			m = _m("^play (?:([a-z]+) )?(?:lands|land cards)(?: from (?:your |their )?(hand|graveyards?)s?)?( with the same name as .+)?$", p)
			if m == null or out.has("land"):
				return {}
			var land := {"filter": {}}
			if m.get_string(3) != "":
				var alike: Variant = OracleIr.new()._event_subject("land" + m.get_string(3), false)
				if not (alike is Dictionary) or (alike as Dictionary).is_empty() or m.get_string(1) != "nonbasic":
					return {}
				land["filter"] = (alike as Dictionary).merged({"nonbasic": true})
				out["land"] = land
				continue
			if m.get_string(1) == "nonbasic":
				land["filter"] = {"type": "land", "nonbasic": true}
			elif m.get_string(1) != "":
				return {}
			if m.get_string(2) != "":
				land["zones"] = ["HAND" if m.get_string(2) == "hand" else "GRAVEYARD"]
			out["land"] = land
		elif p.begins_with("activate "):
			var a := _read_activate(p.substr(9))
			if a.is_empty() or out.has("activate"):
				return {}
			out["activate"] = a
		else:
			return {}
	## ("play lands or cast spells from your hand": from the hand goes for both)
	if out.has("land") and out.has("cast") and (out["cast"] as Dictionary).has("zones") and not (out["land"] as Dictionary).has("zones"):
		out["land"]["zones"] = out["cast"]["zones"]
	return out if out.has("cast") or out.has("land") or out.has("activate") else {}


static func _read_cast(text: String) -> Dictionary:
	var out := {}
	var t := text
	var m := _m("^more than (one|two|three) (.+?)( each turn)?$", t)
	if m != null:
		out["max"] = OracleIr._num(m.get_string(1))
		t = m.get_string(2)
	t = t.replace("anywhere other than their hands", "anywhere other than your hand").replace("from graveyards or libraries", "from graveyards")
	if text.contains("from graveyards or libraries"):
		out["library_too"] = true
	if t in ["spells", "a spell"]:
		t = "spells"
	var same := ""
	if t.ends_with(" with the same name as the exiled card"):
		same = "EXILED"
		t = t.trim_suffix(" with the same name as the exiled card")
	var subj: Dictionary = OracleIr.new()._spell_subject(t)
	if subj.is_empty() or subj.has("targets") or subj.has("nth_words") or subj.has("my_turn") or str(subj.get("who", "ANY")) != "ANY":
		return {}
	out["filter"] = subj.get("filter", {})
	if same != "":
		out["same_name"] = same
	for k in ["zones", "not_hand"]:
		if subj.has(k):
			out[k] = subj[k]
	if bool(out.get("library_too", false)):
		out["zones"] = ["GRAVEYARD", "LIBRARY"]
		out.erase("library_too")
	return out if OracleIr.words_known(out) else {}


static func _read_activate(text: String) -> Dictionary:
	if text in ["planeswalkers' loyalty abilities", "loyalty abilities of planeswalkers"]:
		return {"loyalty_only": true}
	if text in ["abilities", "activated abilities"]:
		return {"mana_too": true}
	var m := _m("^abilities(?: of (.+?))?( that aren't mana abilities| unless they're mana abilities)?( or loyalty abilities)?$", text)
	if m == null or (m.get_string(1) == "" and m.get_string(2) == ""):
		return {}
	## (never empty: "abilities that aren't mana abilities" is a limit without any of the others)
	var out := {"any": true}
	if m.get_string(2) == "":
		out["mana_too"] = true
	if m.get_string(3) != "":
		out["loyalty_ok"] = true
	if m.get_string(1) != "":
		var q: Variant = OracleIr.new()._event_subject(m.get_string(1), false)
		if not (q is Dictionary) or (q as Dictionary).is_empty() or not OracleIr.words_known(q):
			return {}
		out["filter"] = q
	return out


# --- In play ----------------------------------------------------------------------------------------------

## Every ban there is now: [ban, the permanent, emblem or ghost it's read from, the players it's about (null: worked out from who)].
static func _all(engine: RulesEngine, part: String) -> Array:
	var out: Array = []
	var st := engine.state
	var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) if st.zones != null else null
	for oid in (bf.sources() if bf != null else []):
		var src: GameObject = st.objects.get(oid)
		if src == null or src.face_down or not (src.definition is CardDefinition):
			continue
		var bans: Array = LayerManager.bans_of(src.definition as CardDefinition)
		if bans.is_empty() or engine.layers.loses_abilities(st, src):
			continue
		for spec in bans:
			if (spec["ban"] as Dictionary).has(part) and engine.layers.condition_met(st, src, (spec as Dictionary).get("condition", {})):
				out.append([spec["ban"], src, null])
	for b in st.bans:
		if (b.ban as Dictionary).has(part) and _lasts(st, b):
			out.append([b.ban, b.ref, b.pids])
	return out


static func _lasts(st: GameState, b: Dictionary) -> bool:
	match str(b.until):
		"TURN":
			return int(b.turn) == st.turn_number
		"NEXT_TURN":
			return _turns_since(st, b) == 0
		"END_OF_NEXT_TURN":
			return _turns_since(st, b) == 0 or (_turns_since(st, b) == 1 and st.active_player_id == int(b.pid))
		## ("during that player's next turn": `pid` is that player here)
		"SEAT_NEXT":
			return _turns_since(st, b) == 1 and st.active_player_id == int(b.pid)
	return true


## How many turns its controller has begun since the effect started.
static func _turns_since(st: GameState, b: Dictionary) -> int:
	return int(st.players[int(b.pid)].turns_taken) - int(b.turns)


static func _hits(engine: RulesEngine, ban: Dictionary, src: GameObject, pids: Variant, pid: int) -> bool:
	var st := engine.state
	if pids is Array:
		if not (pids as Array).has(pid):
			return false
	else:
		match str(ban.get("who", "ANY")):
			"YOU":
				if src.controller_id != pid:
					return false
			"OPPONENT":
				if src.controller_id == pid:
					return false
			"ENCHANTED_PLAYER":
				if TargetingManager.decode_player(src.attached_to) != pid:
					return false
			"HOST_CONTROLLER":
				var host: GameObject = st.objects.get(src.attached_to)
				if host == null or host.controller_id != pid:
					return false
			"DEFENDER":
				if not (st.combat is CombatState) or not (st.combat as CombatState).attacker_ids.has(src.object_id) or src.controller_id == pid:
					return false
	if bool(ban.get("combat", false)) and (st.step < EngineEnums.Step.BEGIN_COMBAT or st.step > EngineEnums.Step.END_COMBAT):
		return false
	if str(ban.get("turn", "")) == "YOURS" and st.active_player_id != src.controller_id:
		return false
	if str(ban.get("turn", "")) == "THEIRS" and st.active_player_id != pid:
		return false
	if str(ban.get("turn", "")) == "NOT_THEIRS" and st.active_player_id == pid:
		return false
	if bool(ban.get("attacked", false)) and not st.players[pid].attacked_this_turn:
		return false
	## "Each opponent who attacked you or a planeswalker you control this turn can't cast spells."
	if bool(ban.get("attacked_me", false)) and not st.attacks_this_turn.any(func(row: Dictionary) -> bool:
			return int(row.controller) == pid and int(row.defender) == src.controller_id and str(row.get("kind", "")) != RulesEngine.AttackTargets.BATTLE):
		return false
	## "A player who controls more permanents than each other player can't ... That player may sacrifice a permanent of their choice for that player to
	## ignore this effect until end of turn." (Damping Engine)
	if bool(ban.get("most_permanents", false)) and not holds_back(engine, src, pid):
		return false
	if ban.has("more_than_you"):
		var q: Dictionary = (ban["more_than_you"] as Dictionary).duplicate()
		q["controller"] = "SOURCE_CONTROLLER"
		var them := GameObject.new()
		them.controller_id = pid
		them.owner_id = pid
		if Query.count_objects(st, them, q) <= Query.count_objects(st, src, q):
			return false
	return true


## Whether this player controls more permanents than each other one, and hasn't had the rule ignored this turn.
static func holds_back(engine: RulesEngine, src: GameObject, pid: int) -> bool:
	var let_go: Dictionary = src.marks.get("ignored", {})
	if int(let_go.get("turn", -1)) == engine.state.turn_number and int(let_go.get("seat", -1)) == pid:
		return false
	var have := {}
	for id in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects.get(id)
		if o != null and not o.phased_out:
			have[o.controller_id] = int(have.get(o.controller_id, 0)) + 1
	return engine.state.players.all(func(p: PlayerState) -> bool: return p.player_id == pid or p.lost or int(have.get(p.player_id, 0)) < int(have.get(pid, 0)))


static func _zone_hit(part: Dictionary, zone: int) -> bool:
	if part.has("zones") and not (part["zones"] as Array).any(func(z) -> bool: return Query._zone_id(str(z)) == zone):
		return false
	return not (bool(part.get("not_hand", false)) and zone == EngineEnums.ZoneId.HAND)


static func forbids_cast(engine: RulesEngine, pid: int, obj: GameObject) -> bool:
	if AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.DuneEffects.MireEffects.LarkEffects.WrenEffects.FinchEffects.held_open(engine.state, obj):
		return true
	for e in _all(engine, "cast"):
		var ban: Dictionary = e[0]
		var part: Dictionary = ban["cast"]
		if not _hits(engine, ban, e[1], e[2], pid) or not _zone_hit(part, obj.zone):
			continue
		if not (part.get("filter", {}) as Dictionary).is_empty() and not Query._matches(obj, e[1], part["filter"]):
			continue
		## ("with mana value greater than the number of lands that player controls": the X they mean counts, CR 202.3e)
		if bool(part.get("over_lands", false)) and RulesEngine.mana_value(obj) + engine.x_asked * (obj.definition as CardDefinition).mana_cost.count("{X}") \
				<= Query.count_objects(engine.state, obj, {"type": "land", "controller_id": pid}):
			continue
		if part.has("same_name") and not _named_like_exiled(engine, e[1], obj):
			continue
		if part.has("max") and _cast_count(engine, pid, part, e[1]) < int(part["max"]):
			continue
		## "Players can't cast spells that share a color with the spell most recently cast this turn." (Mana Maze)
		if bool(part.get("hue_last", false)):
			var before: GameObject = engine.state.last_cast if engine.state.last_cast_turn == engine.state.turn_number else null
			if before == null or before == obj or not Array(before.colors_now()).any(func(c: Variant) -> bool: return Array(obj.colors_now()).has(c)):
				continue
		return true
	return false


## How many spells of the kind the player has cast this turn. Only the kinds kept for each spell can be counted.
static func _cast_count(engine: RulesEngine, pid: int, part: Dictionary, _src: GameObject) -> int:
	var n := 0
	var f: Dictionary = part.get("filter", {})
	for types in engine.state.players[pid].spells_this_turn:
		var ts := types as Array
		var ok := true
		for k in f:
			match str(k):
				"type":
					ok = ok and ts.has(str(f[k]))
				"not_type":
					ok = ok and not ts.has(str(f[k]))
				"not_subtype":
					ok = ok and not ts.has(str(f[k]).to_lower())
				"subtype":
					ok = ok and ts.has(str(f[k]).to_lower())
		if ok:
			n += 1
	return n


static func _named_like_exiled(engine: RulesEngine, src: GameObject, obj: GameObject) -> bool:
	for z in engine.state.players.size():
		for xid in engine.state.zones.get_zone(EngineEnums.ZoneId.EXILE, z).object_ids:
			var x: GameObject = engine.state.objects.get(xid)
			if x != null and int(x.marks.get("exiled_with", 0)) == src.object_id and x.definition is CardDefinition \
					and (x.definition as CardDefinition).name == (obj.definition as CardDefinition).name:
				return true
	return false


static func forbids_land(engine: RulesEngine, pid: int, obj: GameObject) -> bool:
	if obj != null and obj.zone == EngineEnums.ZoneId.GRAVEYARD and engine.yard_shut(pid):
		return true
	for e in _all(engine, "land"):
		var part: Dictionary = e[0]["land"]
		if _hits(engine, e[0], e[1], e[2], pid) and _zone_hit(part, obj.zone) \
				and ((part.get("filter", {}) as Dictionary).is_empty() or Query._matches(obj, e[1], part["filter"])):
			return true
	return false


## `ab` null: any mana ability of it.
static func forbids_activate(engine: RulesEngine, pid: int, obj: GameObject, ab: Ability, is_mana: bool) -> bool:
	for e in _all(engine, "activate"):
		var part: Dictionary = e[0]["activate"]
		var loyalty := ab != null and ab.restrictions.has("LOYALTY")
		if is_mana and not bool(part.get("mana_too", false)):
			continue
		if loyalty and bool(part.get("loyalty_ok", false)) or (bool(part.get("loyalty_only", false)) and not loyalty):
			continue
		if not _zone_hit(part, obj.zone):
			continue
		if part.has("ids"):
			if (part["ids"] as Array).has(obj.object_id) and _tap_fits(part, ab):
				return true
			continue
		if _hits(engine, e[0], e[1], e[2], pid) and ((part.get("filter", {}) as Dictionary).is_empty() or Query._matches(obj, e[1], part["filter"])):
			return true
	return false


static func _tap_fits(part: Dictionary, ab: Ability) -> bool:
	return not bool(part.get("tap_only", false)) or (ab != null and ab.costs.any(func(c) -> bool: return (c as AbilityCost).kind == &"TAP"))


# --- Effects ----------------------------------------------------------------------------------------------

## BAN: {ban, until: TURN / NEXT_TURN / END_OF_NEXT_TURN / GAME, who? or target? (a player), object? (the activated abilities of one permanent)}.
static func run(engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var ban: Dictionary = (p["ban"] as Dictionary).duplicate(true)
	var pids: Variant = null
	## "You can cast only one more spell this turn."
	if (ban.get("cast", {}) as Dictionary).has("more"):
		ban["cast"]["max"] = int(ban["cast"]["more"]) + engine.state.players[entry.controller_id].spells_this_turn.size()
		ban["cast"].erase("more")
	## ("spells with the same name as that creature": the name it has, or had, now)
	var such: Dictionary = (ban.get("cast", {}) as Dictionary).get("filter", {})
	if such.has("same_name_as"):
		var called: String = AbilityExecutor.SearchEffects._name_meant(engine, entry, source, str(such["same_name_as"]))
		if called == "":
			return
		such.erase("same_name_as")
		such["name"] = called
	## ("spells with the same mana value as that spell": the number it has now)
	if such.has("limits"):
		ban["cast"]["filter"] = AbilityExecutor.PlayEffects._settled(engine.executor, engine, entry, source, such)
	## ("lands with the chosen name can't be played")
	var lands: Dictionary = (ban.get("land", {}) as Dictionary).get("filter", {}) if ban.get("land") is Dictionary else {}
	if lands.has("same_name_as"):
		var land_named: String = AbilityExecutor.SearchEffects._name_meant(engine, entry, source, str(lands["same_name_as"]))
		if land_named == "":
			return
		lands.erase("same_name_as")
		lands["name"] = land_named
	if p.has("object"):
		var ids: Array = []
		var on := AbilityEffect.new()
		on.kind = &"BAN"
		on.params = p["object"]
		for o in engine.executor._affected(engine, entry, source, on):
			ids.append((o as GameObject).object_id)
		if ids.is_empty():
			return
		ban["activate"]["ids"] = ids
	elif p.has("target"):
		var i := int(p["target"])
		var pid := TargetingManager.decode_player(int(entry.targets[i])) if i >= 0 and i < entry.targets.size() else -1
		if pid < 0:
			return
		pids = [pid]
	elif p.has("who"):
		pids = engine.executor._players_for(engine, entry, str(p["who"]))
	if str(p.get("until", "")) == "SEAT_NEXT":
		for seat in pids:
			engine.state.bans.append({"ban": ban, "ref": engine.executor._ref(entry, source), "pids": [int(seat)], "until": "SEAT_NEXT", "pid": int(seat),
				"turn": engine.state.turn_number, "turns": engine.state.players[int(seat)].turns_taken})
		return
	engine.state.bans.append({"ban": ban, "ref": engine.executor._ref(entry, source), "pids": pids, "until": str(p.get("until", "TURN")), "pid": entry.controller_id,
		"turn": engine.state.turn_number, "turns": engine.state.players[entry.controller_id].turns_taken})
