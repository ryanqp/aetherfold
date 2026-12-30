extends RefCounted
## Lines that change drawing cards: "If you would draw a card, draw two cards instead.", "If an opponent would draw a card except the first one
## they draw in each of their draw steps, instead that player skips that draw and you draw a card.", "Players can't draw cards.", "{1}: The next
## time you would draw a card this turn, you gain 5 life instead." What they do is in engine/replacement/draw_rules.gd (DrawRules).
## No class_name: preload it (DrawWords).

const WHO := {"you": "YOU", "a player": "EACH", "players": "EACH", "each player": "EACH", "an opponent": "FOES", "each opponent": "FOES", "your opponents": "FOES"}


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func line(text: String) -> Array:
	var s := text.strip_edges().trim_suffix(".")
	var sm := _m("^(players|your opponents|each opponent) can't search libraries$", s)
	if sm != null:
		return [OracleIr._st({"scope": "NONE", "no_search": {"who": WHO[sm.get_string(1).to_lower()]}})]
	if _m("^spells and abilities your opponents control can't cause their controller to search their library$", s) != null:
		return [OracleIr._st({"scope": "NONE", "no_search": {"who": "FOES", "own": true}})]
	sm = _m("^if (an opponent|a player) would search a library, that player searches the top (three|four|five|six) cards of that library instead$", s)
	if sm != null:
		return [OracleIr._st({"scope": "NONE", "search_top": {"who": WHO[sm.get_string(1).to_lower()], "n": OracleIr._num(sm.get_string(2))}})]
	var m := _m("^(players|each player|each opponent|your opponents|you) can't draw (cards|more than (one|two) cards? each turn)( or gain life)?$", s)
	if m != null:
		var out: Array = [OracleIr._st({"scope": "NONE", "draw_limit": {"who": WHO[m.get_string(1).to_lower()], "n": OracleIr._num(m.get_string(3)) if m.get_string(3) != "" else 0}})]
		if m.get_string(4) != "":
			if WHO[m.get_string(1).to_lower()] == "YOU":
				return []
			out.append(OracleIr._st({"scope": "NONE", "no_life_gain": "ALL" if WHO[m.get_string(1).to_lower()] == "EACH" else "OPPONENTS"}))
		return out
	m = _m("^(if|the first time) (you|a player|an opponent) would draw (a card|two or more cards|one or more cards)( each turn)?"
		+ "( except the first (?:one|card) (?:you|they) draw (?:in|during) each of (?:your|their) draw steps)?(?: while (you have no cards in hand|your library has no cards in it))?, (.+)$", s)
	if m == null or (m.get_string(1).to_lower() == "if") != (m.get_string(4) == ""):
		return []
	var rule := {"who": WHO[m.get_string(2).to_lower()]}
	if m.get_string(4) != "":
		rule["once_each_turn"] = true
	if m.get_string(5) != "":
		rule["but_first"] = true
	if m.get_string(6) != "":
		if m.get_string(2).to_lower() != "you":
			return []
		rule["no_hand" if m.get_string(6).to_lower().contains("hand") else "no_library"] = true
	var r := OracleIr.new()
	r._player_event = rule["who"] != "YOU"
	if not _what(r, m.get_string(7), m.get_string(3).to_lower(), rule) or not r._targets.is_empty():
		return []
	return [OracleIr._st({"scope": "NONE", "draw_rule": rule})]


## What happens instead, into `rule`. `r` reads the effects (a target of theirs is the ability's own).
static func _what(r: OracleIr, body: String, many: String, rule: Dictionary) -> bool:
	var at := body.find(". ")
	var first := body if at < 0 else body.substr(0, at)
	var rest := "" if at < 0 else body.substr(at)
	var low := first.to_lower()
	if low.begins_with("instead "):
		first = first.substr(8)
	elif low.ends_with(" instead"):
		first = first.left(first.length() - 8)
	elif low.contains(" may instead "):
		first = first.substr(0, low.find(" may instead ")) + " may " + first.substr(low.find(" may instead ") + 13)
	else:
		return false
	var may := _m("^you may (.+)$", first)
	if may != null:
		if rule.get("who", "") != "YOU":
			return false
		rule["may"] = true
		first = may.get_string(1)
	if rest == "":
		var n := _m("^(?:you )?draw (two|three|four) cards$", first)
		if n != null and many == "a card":
			rule["n"] = OracleIr._num(n.get_string(1))
			return true
		if _m("^(?:you )?draw that many cards plus one$", first) != null and many == "one or more cards":
			rule["plus"] = 1
			return true
		if _m("^you and that player each draw a card$", first) != null and many == "two or more cards":
			rule["min"] = 2
			rule["each"] = 1
			return true
		var skips := _m("^(?:that player skips|skip) that draw( and you draw a card)?$", first)
		if skips != null and many == "a card":
			rule["skip"] = true
			if skips.get_string(1) != "":
				rule["you_draw"] = true
			return true
	if many != "a card":
		return false
	## ("that player exiles that card face up": the card is the top one of their library, and cards are exiled face up anyway)
	first = RegEx.create_from_string("(?i)\\bexiles that card face up\\b").sub(first, "exiles the top card of their library")
	var ab := effects(r, first + rest)
	if ab.is_empty():
		return false
	rule["do"] = ab
	return true


## The sentences as an ability of its own; its targets stay with what is being read. {} when it isn't understood.
static func effects(r: OracleIr, body: String) -> Dictionary:
	var t0 := r._targets.size()
	var e0 := r._effects.size()
	var was := [r._ability_text, r._prev_start, r._cur_start, r.lenient]
	r.lenient = false
	var fine := r._read_effects_text(body)
	r._ability_text = was[0]
	r._prev_start = was[1]
	r._cur_start = was[2]
	r.lenient = was[3]
	var inner := r._effects.slice(e0)
	r._effects.resize(e0)
	if fine and not inner.is_empty() and not inner.any(func(fx) -> bool: return str((fx as Dictionary).kind) in ["NOTE_UNREAD", "SELF_EXILE_ON_RESOLVE"]):
		var abd := {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": r._targets.duplicate(true), "effects": inner, "restrictions": [], "text": body}
		var loader := IrLoader.new()
		loader.from_dict({"abilities": [abd]})
		if loader.errors.is_empty():
			return abd
	r._targets.resize(t0)
	return {}


## "Players can't search libraries this turn."
static func sentence(r: OracleIr, s: String) -> bool:
	var m := _m("^(players|your opponents|each opponent) can't search libraries this turn$", s)
	if m != null:
		r._effects.append({"kind": "NO_SEARCH", "params": {"who": "EACH_PLAYER" if WHO[m.get_string(1).to_lower()] == "EACH" else "EACH_OPPONENT"}})
	return m != null


## "The next time you would draw a card this turn, ...", "Until end of turn, if target player would draw a card, ...". The sentences used, 0
## when this isn't one, -1 when it isn't understood.
static func made(r: OracleIr, sentences: Array, i: int) -> int:
	var s := str(sentences[i])
	var m := _m("^(the next time|until end of turn, if) (you|they|that player|target player|target opponent) would draw a card(?: this turn)?, (.+)$", s)
	if m == null:
		return 0
	var who := "CONTROLLER"
	match m.get_string(2).to_lower():
		"you":
			pass
		"target player", "target opponent":
			var slot := r._target(m.get_string(2))
			if slot < 0:
				return -1
			who = "TARGET_%d" % slot
		_:
			who = r.AboutWords._whose(r)
			if who == "":
				return -1
	var body := m.get_string(3)
	var used := 1
	while i + used < sentences.size() and _m("^(?:they|then|if|otherwise|put|you may (?:play|cast) (?:it|that card|them|those cards))\\b", str(sentences[i + used])) != null:
		body += ". " + str(sentences[i + used])
		used += 1
	var rule := {"who": "YOU" if who == "CONTROLLER" else "EACH"}
	if not _what(r, body, "a card", rule):
		return -1
	var p := {"rule": rule, "once": m.get_string(1).to_lower() == "the next time"}
	if who != "CONTROLLER":
		p["who"] = who
	r._effects.append({"kind": "DRAW_RULE", "params": p})
	return used
