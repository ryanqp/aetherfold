extends RefCounted
## "~ deals N damage to each A, each B, and each player": damage to any mix of groups and players, each part with its own amount if it says so
## ("2 damage to each attacking creature and 1 damage to you and each creature you control").
## Creatures get DEAL_DAMAGE_EACH {n, query}, players DEAL_DAMAGE {n, who}. "… to each opponent equal to the number of cards in that player's
## hand" is counted for each of them (AS_PLAYERS).
## No class_name: preload it (DamageWords).


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func sentence(r: OracleIr, s: String) -> bool:
	## "~ deals 1 damage to each creature with flying your opponents control. Tap those creatures."
	var those := _m("^(tap|untap|destroy|exile) (those creatures)$|^(those creatures) (?:gain|get|can't|don't) .+$", s)
	if those != null and not r._effects.is_empty() and str((r._effects[-1] as Dictionary)["kind"]) == "DEAL_DAMAGE_EACH":
		return _those(r, s)
	if not s.to_lower().contains(" damage to ") or not s.to_lower().contains("each "):
		return false
	var m := _m("^(?:then )?(~|it|he|she) deals? damage to (each .+?) equal to (.+)$", s)
	if m != null:
		return _equal(r, m)
	## ("…, where X is …")
	var rw: Array = r._rewrite_amount(s) if r._x_override == null and _m(", where x is ", s) != null else []
	if not rw.is_empty():
		if rw[1] is Dictionary:
			r._x_count += 1
			(rw[1] as Dictionary)["memo"] = "x%d" % r._x_count
		r._x_override = rw[1]
		var read := sentence(r, str(rw[0]))
		r._x_override = null
		return read
	## "~ deals damage equal to the revealed card's mana value to that player and each creature that player controls": X damage
	m = _m("^(?:then )?(~|it|he|she) deals damage equal to (.+?) to ((?:that player and |target [a-z ]+ and )?each .+)$", s)
	if m != null and r._x_override == null:
		return r._clause("%s deals X damage to %s, where X is %s" % [m.get_string(1), m.get_string(3), m.get_string(2)])
	m = _m("^(?:then )?(~|it|he|she) deals (.+)$", s)
	if m == null:
		return false
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	var who := m.get_string(1).to_lower()
	## "it deals 1 damage to each of up to one target creature, up to one target player, and/or up to one target planeswalker"
	var several := _m("^(\\d+|x) damage to each of (up to one target .+)$", m.get_string(2))
	if several != null and several.get_string(2).contains(", "):
		var fine := true
		for one in RegEx.create_from_string("(?i),? and/or |, ").sub(several.get_string(2), "|", true).split("|", false):
			fine = fine and r._clause("%s deals %s damage to %s" % [who, several.get_string(1), str(one).strip_edges()])
		if fine:
			return true
		r._effects.resize(e0)
		r._targets.resize(t0)
		return false
	if _more_to(r, who, m.get_string(2)) or _parts(r, who, m.get_string(2)):
		return true
	r._effects.resize(e0)
	r._targets.resize(t0)
	return false


## "1 damage to each nonblack creature and an additional 1 damage to each green creature": 1, 2 or only the additional 1 for each creature, all
## at once.
static func _more_to(r: OracleIr, who: String, text: String) -> bool:
	var m := _m("^(\\d+|x) damage to each (.+?) and (?:an additional (\\d+)|(\\d+) additional) damage to each (.+)$", text)
	if m == null:
		return false
	var n: Variant = r._amt(m.get_string(1))
	var more := int(m.get_string(3) + m.get_string(4))
	var a := group(r, m.get_string(2), who)
	var b := group(r, m.get_string(5), who)
	if a.is_empty() or b.is_empty() or str(a.get("type", "")) != "creature" or str(b.get("type", "")) != "creature":
		return false
	var both: Variant = null
	if n is int:
		both = int(n) + more
	else:
		both = (n as Dictionary).duplicate(true)
		both["add"] = int(both.get("add", 0)) + more
	for part in [[n, {"type": "creature", "all": [a], "none": [b]}], [both, {"type": "creature", "all": [a, b]}], [more, {"type": "creature", "all": [b], "none": [a]}]]:
		r._effects.append({"kind": "DEAL_DAMAGE_EACH", "params": {"n": part[0], "query": part[1]}})
	return true


## "2 damage to each attacking creature and 1 damage to you and each creature you control"
static func _parts(r: OracleIr, who: String, text: String) -> bool:
	var some := false
	var players := ""
	## (without another part this would ask about the same sentence again)
	if _m("^(?:\\d+|x) damage to (?:each |you$)", text) == null and _m(",? and (?:each |you$|(?:\\d+|x) damage to each )", text) == null:
		return false
	for piece in RegEx.create_from_string("(?i),? and (?=(?:\\d+|x) damage to )").sub(text, "|", true).split("|", false):
		var m := _m("^(\\d+|x) damage to (.+)$", str(piece))
		if m == null:
			return false
		var n: Variant = r._amt(m.get_string(1))
		for raw in RegEx.create_from_string("(?i),? and (?=each |you$|you )|, (?=each )").sub(m.get_string(2), "|", true).split("|", false):
			var to := str(raw).strip_edges()
			var low := to.to_lower()
			if low.begins_with("each ") or low == "you":
				some = true
				var got := _one(r, who, n, low.trim_prefix("each "), to.substr(5) if low != "you" else to, players)
				if got == "":
					return false
				if got.begins_with("EACH_"):
					players = got
			elif "%s damage to %s" % [m.get_string(1), to] == text or not r._clause("%s deals %s damage to %s" % [who, m.get_string(1), to]):
				return false
	return some


## Reads one part; what it was about: the `who` of players, "GROUP" for permanents, "" when it isn't understood.
static func _one(r: OracleIr, who: String, n: Variant, low: String, said: String, players: String) -> String:
	var seats := {"you": "CONTROLLER", "opponent": "EACH_OPPONENT", "of your opponents": "EACH_OPPONENT", "player": "EACH_PLAYER", "other player": "EACH_OPPONENT"}
	if seats.has(low):
		## ("each other player" on a trigger about a player is everyone but that one)
		if low == "other player" and (r._player_event or r._damaged_player):
			return ""
		r._effects.append(_from(r, who, {"kind": "DEAL_DAMAGE", "params": {"n": n, "who": seats[low]}}))
		return str(seats[low])
	if low.begins_with("of ") or low.contains(" for each "):
		return ""
	var q := group(r, said, who, players)
	if q.is_empty():
		return ""
	r._effects.append(_from(r, who, {"kind": "DEAL_DAMAGE_EACH", "params": {"n": n, "query": q}}))
	return "GROUP"


## Said of each creature, then only of the ones the damage was for.
static func _those(r: OracleIr, s: String) -> bool:
	var q: Dictionary = ((r._effects[-1] as Dictionary)["params"] as Dictionary)["query"]
	var e0 := r._effects.size()
	var said := RegEx.create_from_string("(?i)^those creatures (gain|get|can't|don't)").sub(s, "creatures $1")
	said = RegEx.create_from_string("(?i) those creatures$").sub(said, " each creature")
	if not r._clause(said) or r._effects.size() == e0:
		return false
	for i in range(e0, r._effects.size()):
		var p: Dictionary = (r._effects[i] as Dictionary)["params"]
		var at := "each" if p.get("each") is Dictionary else "query"
		if not (p.get(at) is Dictionary) or JSON.stringify(p[at]) != JSON.stringify({"type": "creature"}):
			return false
		p[at] = q.duplicate(true)
		if at == "each":
			p["fixed"] = true
	return true


## "it" may be another creature than ~, which deals the damage then
static func _from(r: OracleIr, who: String, fx: Dictionary) -> Dictionary:
	if who == "it" and r._other_it and not r._self_it and not r._is_spell and str(fx["kind"]) == "DEAL_DAMAGE_EACH":
		(fx["params"] as Dictionary)["from_trigger_object"] = true
	return fx


## The permanents a noun after "each" is about: "creature with flying your opponents control", "tapped creature target player controls",
## "creature except for tokens you control", "creature that doesn't have first strike or haste". {} when not understood.
static func group(r: OracleIr, noun: String, who: String = "~", players: String = "") -> Dictionary:
	var said := noun.strip_edges()
	var none: Array = []
	var extra := {}
	## "each other creature that shares a color with it / with the same name as that creature / with the same controller", after a target
	var m := _m("^other (creature) (?:(that shares a color with (?:it|that creature))|(with the same name as that creature)|with the same controller)$", said)
	if m != null:
		var slot := r._targets.size() - 1
		if slot < 0 or str((r._targets[slot] as Dictionary).get("kind", "")) != "PERMANENT" or r._effects.is_empty() \
				or int(((r._effects[-1] as Dictionary)["params"] as Dictionary).get("target", -1)) != slot:
			return {}
		if m.get_string(2) != "":
			return {"type": "creature", "but_target": slot, "hue_of": slot}
		if m.get_string(3) != "":
			return {"type": "creature", "but_target": slot, "same_name_as": "TARGET_%d" % slot}
		return {"type": "creature", "but_target": slot, "controller": "CONTROLLER_OF_TARGET_%d" % slot}
	## "each creature that player or that planeswalker's controller controls"
	m = _m("^(creature) that player or that planeswalker's controller controls$", said)
	if m != null:
		var at := r._targets.size() - 1
		if at < 0 or not str((r._targets[at] as Dictionary).get("kind", "")) in ["PLAYER", "ANY_TARGET"]:
			return {}
		return {"type": "creature", "controller": "CONTROLLER_OF_TARGET_%d" % at}
	m = _m("^(.+?) except for (.+)$", said)
	if m != null:
		var out: Dictionary = r._event_subject(m.get_string(2), false)
		if out.is_empty():
			return {}
		none.append(out)
		said = m.get_string(1)
	m = _m("^(.+?) that (?:doesn't|don't) have ([a-z, ]+)$", said)
	if m != null:
		var kws: Array = r._keywords(m.get_string(2).replace(", or ", " and ").replace(" or ", " and "))
		if kws.is_empty():
			return {}
		for kw in kws:
			none.append({"keyword": kw})
		said = m.get_string(1)
	m = _m("^(.+?) that didn't enter this turn$", said)
	if m != null:
		none.append({"entered_this_turn": true})
		said = m.get_string(1)
	m = _m("^(.+?)(?: that was)? dealt damage this turn$", said)
	if m != null:
		extra["hurt_turn"] = true
		said = m.get_string(1)
	## whose
	m = _m("^(.+?) (target player|target opponent|that player|that opponent|they) controls?$", said)
	if m != null:
		var whose := m.get_string(2).to_lower()
		said = m.get_string(1)
		if whose.begins_with("target "):
			var slot: int = r._target(m.get_string(2))
			if slot < 0:
				return {}
			extra["controller"] = "TARGET_%d" % slot
		else:
			extra["controller"] = _that_player(r, players)
			if str(extra["controller"]) == "":
				return {}
	## "creature blocking it": only when "it" is ~ itself, or what ~ is attached to
	if _m(" blocking (?:it|him|her)$", said) != null:
		if r._host_event:
			said = RegEx.create_from_string("(?i) blocking (?:it|him|her)$").sub(said, " blocking equipped creature")
		elif r._other_it and not r._self_it:
			return {}
	said = said.replace("creature and planeswalker", "creature or planeswalker")
	var q: Dictionary = r._event_subject(said, false)
	if q.is_empty() or (extra.has("controller") and q.has("controller")):
		return {}
	q = q.duplicate(true)
	q.merge(extra)
	if not none.is_empty():
		q["none"] = none
	return q


## Who "that player" / "they" is in "each creature that player controls".
static func _that_player(r: OracleIr, players: String) -> String:
	if players == "EACH_OPPONENT":
		return "OPPONENT"
	for i in range(r._targets.size() - 1, -1, -1):
		var slot: Dictionary = r._targets[i]
		if str(slot.get("kind", "")) == "PLAYER":
			return "TARGET_%d" % i
		if str(slot.get("kind", "")) == "PERMANENT":
			return "CONTROLLER_OF_TARGET_%d" % i
	if r._player_event or r._damaged_player:
		return r._that_player_who()
	return ""


## "~ deals damage to each creature and each player equal to <amount>": one amount for all, or one each player counts alone.
static func _equal(r: OracleIr, m: RegExMatch) -> bool:
	var to := m.get_string(2).to_lower()
	var amount := m.get_string(3)
	if _m("\\b(?:that player|that opponent|they|their|those players)\\b", amount) == null:
		if _m("\\bthat creature\\b|\\bits\\b", amount) != null:
			return false
		return r._clause("%s deals X damage to %s, where X is %s" % [m.get_string(1), m.get_string(2), amount])
	if to in ["target player", "target opponent"]:
		return r._target(to) >= 0 and r._clause("%s deals X damage to that player, where X is %s" % [m.get_string(1), amount])
	if to == "that player":
		return r._clause("%s deals X damage to that player, where X is %s" % [m.get_string(1), amount])
	if not to in ["each opponent", "each player", "each of your opponents", "each friend", "each foe"]:
		return false
	for sw in [["\\b(?:that player|that opponent|they) controls?\\b", "you control"], ["\\bthat (?:player|opponent) has\\b", "you've"], ["\\bthey(?:'ve| have)\\b", "you've"],
			["\\b(?:that player's|that opponent's|their)\\b", "your"]]:
		amount = RegEx.create_from_string("(?i)" + str(sw[0])).sub(amount, str(sw[1]), true)
	if _m("\\b(?:that player|that opponent|they)\\b", amount) != null:
		return false
	var n: Variant = r._amount_phrase(amount)
	if not n is Dictionary or (n as Dictionary).is_empty():
		return false
	r._effects.append({"kind": "AS_PLAYERS", "params": {"who": {"each player": "EACH_PLAYER", "each friend": "FRIENDS", "each foe": "FOES"}.get(to, "EACH_OPPONENT"), "link": "seat_%d" % (r._effects.size() + 1),
		"do": [{"kind": "DEAL_DAMAGE", "params": {"n": n, "who": "CONTROLLER", "as_seat": true}}]}})
	return true
