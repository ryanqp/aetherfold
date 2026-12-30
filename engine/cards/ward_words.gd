extends RefCounted
## "You have shroud.", "You and creatures you control have protection from the chosen card type.", "Your life total can't change.", "Players can't get
## counters.", and the same for a while: "Until your next turn, your life total can't change and you gain protection from everything."
## What it means is in engine/keywords/player_wards.gd. No class_name: preload it (WardWords).

const WARD := "(shroud|hexproof(?: from [^.]+)?|protection from [^.]+)"
const WHO := {"you": "YOU", "players": "EACH", "each player": "EACH", "your opponents": "OPPONENTS", "each opponent": "OPPONENTS"}


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


## The words of `player_has` for "hexproof from blue and from black"; "" when a quality isn't understood.
static func _ward(text: String) -> String:
	var w := text.strip_edges().to_lower().trim_suffix(".")
	if w in ["shroud", "hexproof"]:
		return w
	match w:
		"protection from each of your opponents":
			return "protection from your opponents"
		"protection from the chosen card name":
			return w
		"protection from the chosen card type", "protection from the chosen color", "hexproof from the chosen color", "protection from the color of your choice", \
				"protection from that player":
			return w
	return w if not KeywordDb.qualities(w).is_empty() else ""


static func line(def: CardDefinition, text: String) -> Array:
	var t := text.strip_edges().trim_suffix(".")
	var m := _m("^((?:during your turn|as long as [^,]+), )?you (and (.+?) )?have " + WARD + "$", t)
	if m != null:
		var what := _ward(m.get_string(4))
		if what == "":
			return []
		var out: Array = [OracleIr._st({"scope": "NONE", "player_has": {"what": [what], "who": "YOU"}})]
		if m.get_string(1) != "":
			## (the condition, read from the same line about ~ itself)
			var dummy: Array = OracleIr.new()._read_line(def, m.get_string(1) + "~ has hexproof")
			var cond: Dictionary = ((dummy[0] as Dictionary).get("static", {}) as Dictionary).get("condition", {}) if dummy.size() == 1 else {}
			if cond.is_empty():
				return []
			(out[0]["static"] as Dictionary)["condition"] = cond.duplicate(true)
		if m.get_string(2) != "":
			var them := m.get_string(3)
			var rest: Array = OracleIr.new()._read_line(def, "%s%s %s %s" % [m.get_string(1), them, "has" if them == "~" else "have", m.get_string(4)])
			if rest.is_empty() or OracleIr.has_note(rest):
				return []
			out.append_array(rest)
		return out
	if _m("^your life total can't change$", t) != null:
		return [OracleIr._st({"scope": "NONE", "player_has": {"what": ["life fixed"], "who": "YOU"}})]
	if _m("^you can't lose the game$", t) != null:
		return [OracleIr._st({"scope": "NONE", "cant_lose": true})]
	m = _m("^(you|players|your opponents) can't get (poison |energy |rad |experience )?counters$", t)
	if m != null:
		return [OracleIr._st({"scope": "NONE", "player_has": {"what": ["no " + (m.get_string(2).to_lower().strip_edges() if m.get_string(2) != "" else "counters")], "who": WHO[m.get_string(1).to_lower()]}})]
	return []


## "You gain hexproof until your next turn.", "Until end of turn, your life total can't change, and permanents you control gain hexproof ..."
static func sentence(r: OracleIr, s: String) -> bool:
	var low := s.to_lower()
	if not (low.contains("shroud") or low.contains("hexproof") or low.contains("protection from") or low.contains("life total can't change") \
			or low.contains("lose the game") or low.contains("lose life")):
		return false
	var text := s.strip_edges().trim_suffix(".")
	var until := ""
	for d in [["until end of turn", "TURN"], ["until your next turn", "NEXT_TURN"], ["until that player's next turn", "THEIR_NEXT_TURN"]]:
		if text.to_lower().begins_with(str(d[0]) + ", "):
			text = text.substr(str(d[0]).length() + 2)
			until = str(d[1])
		elif text.to_lower().ends_with(" " + str(d[0])):
			text = text.left(text.length() - str(d[0]).length() - 1)
			until = str(d[1])
	if until == "THEIR_NEXT_TURN" and r._that_player_who() == "" and r._last_slot(range(r._targets.size()), ["PLAYER"]) < 0:
		return false
	var parts := RegEx.create_from_string("(?i)(?:, and|,| and) (?=(?:you|your|their|they|players|permanents|creatures|each|all|that)\\b)").sub(text, "\n", true).split("\n")
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	var mine := 0
	for raw in parts:
		var part := str(raw).strip_edges()
		## "your opponents can't win the game" goes with "you can't lose the game" (nobody wins but by the others losing)
		if mine > 0 and _m("^(?:your opponents|players) can't win the game(?: this turn)?$", part) != null:
			continue
		if _one(r, part, until):
			mine += 1
			continue
		if until == "" or parts.size() == 1 or not r._clause(part + {"TURN": " until end of turn", "NEXT_TURN": " until your next turn", "THEIR_NEXT_TURN": " until that player's next turn"}[until]):
			r._effects.resize(e0)
			r._targets.resize(t0)
			return false
	return mine > 0


static func _one(r: OracleIr, part: String, until: String) -> bool:
	## "You and permanents you control gain hexproof from blue and from black"
	var both := _m("^you and ((?:each )?(?:permanents?|creatures?|planeswalkers?|other [a-z]+s?) you control) gains? " + WARD + "$", part)
	if both != null:
		if until == "" or not _one(r, "you gain " + both.get_string(2), until):
			return false
		if both.get_string(2).to_lower().ends_with("the color of your choice"):
			return false
		return r._clause("%s gain %s %s" % [both.get_string(1), both.get_string(2), {"TURN": "until end of turn", "NEXT_TURN": "until your next turn"}.get(until, "")])
	var m := _m("^(you|they|that player|players|each player|target player|target opponent) (?:each )?gains? " + WARD + "$", part)
	var what: Array = []
	var who := ""
	var says := until
	if m != null:
		who = m.get_string(1).to_lower()
		for w in m.get_string(2).split(" and hexproof"):
			what.append(_ward(str(w)))
	else:
		m = _m("^(your|their) life total can't change( this turn)?$", part)
		if m != null:
			who = "you" if m.get_string(1).to_lower() == "your" else "they"
			what = ["life fixed"]
		else:
			m = _m("^(you|they|that player|players) can't lose (life|the game)(?: or win the game)?( this turn)?$", part)
			if m == null:
				return false
			who = m.get_string(1).to_lower()
			what = ["no life loss" if m.get_string(2).to_lower() == "life" else "cant lose"]
		var tail := m.get_string(m.get_group_count())
		if tail != "":
			says = "TURN"
	if says == "" or what.has(""):
		return false
	var seat := ""
	match who:
		"you":
			seat = "CONTROLLER"
		"players", "each player":
			seat = "EACH_PLAYER"
		"target player", "target opponent":
			var slot := r._add_target("PLAYER", {"opponent": true} if who == "target opponent" else {})
			seat = "TARGET_%d" % slot
		_:
			var at := r._last_slot(range(r._targets.size()), ["PLAYER"])
			seat = "TARGET_%d" % at if at >= 0 else r._that_player_who()
	if seat == "":
		return false
	if what.has("protection from that player") and r._last_slot(range(r._targets.size()), ["PLAYER"]) < 0:
		return false
	var p := {"what": what, "who": seat, "until": says}
	if what.has("protection from the color of your choice"):
		p["color"] = true
	r._effects.append({"kind": "PLAYER_GAINS", "params": p})
	return true
