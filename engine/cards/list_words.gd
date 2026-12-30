extends RefCounted
## Sentences that name several things to do one after the other, with commas: "You gain 2 life, draw two cards, then discard two cards.",
## "Target opponent discards two cards, mills a card, and loses 1 life.", "If ~ has three or more counters on it, remove them, transform
## ~, and create three Treasure tokens." Each part is read as a sentence of its own, in the order written (CR 608.2c), with the subject
## and the "if" of the whole sentence. An "if" is looked at once (AbilityExecutor._cond_in_run).
## No class_name: preload it (ListWords).

## Words a part can start with (as an instruction; "s" is added for what a player or a permanent does).
const DOES := "(?:remove|transform|create|draw|untap|tap|put|exile|sacrifice|return|destroy|gain|scry|lose|mill|discard|surveil|shuffle|reveal" \
	+ "|get|deal|goad|investigate|proliferate|manifest|populate|counter|regenerate|amass|incubate|connive|explore|add|attach|convert|become|have|copy|double)"
const WHO := "(?:you|it|~|he|she|they|that player|that creature|that permanent|each opponent|each player|each other player|each creature|all creatures|creatures you control|other creatures you control|" \
	+ "(?:up to (?:one|two|three) )?(?:other |another )?target [a-z' -]+?|its (?:controller|owner)|the ring|this turn|until end of turn|until your next turn|for each [^,]+)"


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


## "You may put a creature card with mana value 3 or less from your hand or graveyard onto the battlefield [tapped]": SEEK in those two places.
static func _from_either(r: OracleIr, s: String) -> bool:
	var m := _m("^(you may )?put (an?|up to one|up to two) (.+?) (?:from your (?:hand or graveyard|graveyard or hand) onto the battlefield|onto the battlefield from your (?:hand or graveyard|graveyard or hand))( tapped)?(?: with (an?|two|three) (\\S+) counters? on it)?$", s)
	if m == null or _m("\\bcards?\\b", m.get_string(3)) == null:
		return false
	var filter: Variant = r._card_filter(RegEx.create_from_string("(?i) cards?\\b").sub(m.get_string(3), ""))
	if not (filter is Dictionary) or not OracleIr.words_known(filter):
		return false
	var part := {"n": "ALL", "to": "BATTLEFIELD"}
	if m.get_string(4) != "":
		part["tapped"] = true
	if m.get_string(6) != "":
		part["counters"] = {m.get_string(6).to_lower(): OracleIr._num(m.get_string(5))}
	r._effects.append({"kind": "SEEK", "params": {"zones": ["HAND", "GRAVEYARD"], "picks": [{"filter": filter, "n": 2 if m.get_string(2).to_lower() == "up to two" else 1,
		"up_to": m.get_string(1) != "" or m.get_string(2).to_lower().begins_with("up to")}], "parts": [part]}})
	return true


## "Put target creature card from a graveyard onto the battlefield under your control with a finality counter on it."
static func _with_counters(r: OracleIr, s: String) -> bool:
	var m := _m("^((?:put|return) .+? (?:on)?to the battlefield(?: tapped)?(?: under (?:your|its owner's|their owners') control)?) with (an?|two|three) (?:additional )?(\\S+) counters? on it$", s)
	if m == null:
		return false
	var n0 := r._effects.size()
	if not r._clause(m.get_string(1)) or r._effects.size() != n0 + 1 or not r._it_ref().has("moved"):
		return false
	r._effects.append({"kind": "PUT_COUNTER", "params": {"moved": true, "name": m.get_string(3).to_lower(), "n": OracleIr._num(m.get_string(2))}})
	return true


## "Exile all cards from your hand face down. At the beginning of the next end step, return those cards to your hand."
static func _hand_back(r: OracleIr, s: String) -> bool:
	if _m("^return (?:those cards|the exiled cards) to your hand$", s) == null or r._effects.is_empty():
		return false
	var last: Dictionary = r._effects[-1]
	if str(last["kind"]) != "EXILE_FROM" or str((last["params"] as Dictionary).get("zones", [])) != str(["HAND"]) or str((last["params"] as Dictionary).get("who", "CONTROLLER")) != "CONTROLLER":
		return false
	r._effects.append({"kind": "RETURN_MOVED", "params": {"from": "EXILE", "to": "HAND"}})
	return true


static func sentence(r: OracleIr, s: String) -> bool:
	for reader in [r.CopyWords.choose_one, _from_either, _with_counters, _hand_back, _and_gains, _each_of_them, _marked_exile, _in_turn]:
		var e0 := r._effects.size()
		var t0 := r._targets.size()
		if (reader as Callable).call(r, s):
			return true
		r._effects.resize(e0)
		r._targets.resize(t0)
	return false


## "If ~ is an Angel, put two +1/+1 counters on it and it gains "Whenever ~ deals combat damage to a player, draw a card.""
static func _and_gains(r: OracleIr, s: String) -> bool:
	var m := _m("^(if [^,\"]+, )?([^\"]+?) and (it gains \"[^\"]+\")$", s)
	return m != null and r._clause(m.get_string(1) + m.get_string(2)) and r._clause(m.get_string(1) + m.get_string(3))


## "Exile the top X cards of your library and put a study counter on each of them.", "exile the top card of each player's library with a
## collection counter on it", "Exile that many cards from the top of your library face down. Put an intel counter on each of them."
static func _marked_exile(r: OracleIr, s: String) -> bool:
	var down := _m("^(exile (?:that many|x|\\w+) cards? from the top of your library) face down$", s)
	if down != null:
		if not r._clause(down.get_string(1)) or str((r._effects[-1] as Dictionary)["kind"]) != "EXILE_TOP":
			return false
		(r._effects[-1]["params"] as Dictionary)["face_down"] = true
		return true
	var m := _m("^(exile [^.]+?librar(?:y|ies)(?: face down)?) (?:and put (an?|two) (\\S+) counters? on (?:it|each of them)|with (an?|two) (\\S+) counters? on (?:it|them|each of them))$", s)
	var name := ""
	var n := 1
	if m != null:
		var n0 := r._effects.size()
		if not r._clause(m.get_string(1)) or r._effects.size() != n0 + 1:
			return false
		name = m.get_string(3) + m.get_string(5)
		n = OracleIr._num(m.get_string(2) + m.get_string(4))
	else:
		m = _m("^put (an?|two) (\\S+) counters? on (?:it|each of them|that card|each of those cards)$", s)
		if m == null:
			return false
		name = m.get_string(2)
		n = OracleIr._num(m.get_string(1))
	if r._effects.is_empty() or str((r._effects[-1] as Dictionary)["kind"]) != "EXILE_TOP" or n < 1:
		return false
	(r._effects[-1]["params"] as Dictionary)["counters"] = {name.to_lower(): n}
	return true


## "Tap all creatures your opponents control. Put a stun counter on each of those creatures.", "Other creatures you control get +2/+2 until end
## of turn. Put an indestructible counter on each of them.": the same ones as before. What came before doesn't change which those are.
static func _each_of_them(r: OracleIr, s: String) -> bool:
	var both := _m("^((?:tap|untap) all [^,.]+?) and (put (?:an?|two|three) \\S+ counters? on each of them)$", s)
	if both != null and not r._clause(both.get_string(1)):
		return false
	var m := _m("^put (an?|one|two|three|x) (\\S+) counters? on each of (?:them|those (?:creatures|permanents|lands|artifacts|vehicles))$", both.get_string(2) if both != null else s)
	if r._effects.is_empty():
		return false
	var last: Dictionary = r._effects[-1]
	var p: Dictionary = last["params"]
	## "Create two 0/0 green and blue Fractal creature tokens. Put X +1/+1 counters on each of them."
	var fresh := _m("^put (an?|one|two|three|x) (\\S+) counters? on each of (?:them|those tokens)$", s)
	if fresh != null and str(last["kind"]) == "CREATE_TOKEN":
		r._effects.append({"kind": "PUT_COUNTER", "params": {"created": true, "name": fresh.get_string(2).to_lower(), "n": r._amt(fresh.get_string(1))}})
		return true
	if m == null:
		return false
	var q := {}
	if str(last["kind"]) in ["TAP_EACH", "UNTAP_EACH"]:
		q = p.get("query", {})
	elif str(last["kind"]) == "PUMP" and p.get("each") is Dictionary:
		q = p["each"]
	if q.is_empty() or _m("tapped|power|toughness|keyword|counter|total", str(q.keys())) != null:
		return false
	r._effects.append({"kind": "PUT_COUNTER", "params": {"each": q.duplicate(true), "name": m.get_string(2).to_lower(), "n": r._amt(m.get_string(1))}})
	return true


static func _in_turn(r: OracleIr, s: String) -> bool:
	if not s.contains(", ") or s.contains("\"") or _m("\\b(?:choose|chooses|instead|unless|would|may)\\b.*, (?:and |then |and then )", s) != null:
		return false
	var given := ""
	var said := s
	var m := _m("^(?:then )?(if [^,]+, )(.+)$", said)
	if m != null:
		given = m.get_string(1)
		said = m.get_string(2)
	var parts := split(said)
	if parts.size() < (2 if given != "" else 3) and _m(", then ", said) == null or parts.size() < 2:
		return false
	var all := owned(parts)
	if all.is_empty():
		return false
	var first := r._effects.size()
	for part in all:
		var n := r._effects.size()
		if not r._clause(given + str(part)) or r._effects.size() == n:
			return false
	## (the "if" stands before each of them the same way, or the whole isn't read)
	if given != "":
		var cond: Variant = (r._effects[first]["params"] as Dictionary).get("if_cond")
		for k in range(first, r._effects.size()):
			if cond == null or JSON.stringify((r._effects[k]["params"] as Dictionary).get("if_cond")) != JSON.stringify(cond):
				return false
	return true


## "Shuffle all cards from your graveyard into your library. Target player mills that many cards.": as many as what came before counted.
static func that_many(r: OracleIr, s: String) -> bool:
	if r._x_override != null or r._effects.is_empty() or s.contains("\"") or _m("\\bthat (?:many|much)\\b", s) == null or _m("\\bx\\b", s) != null:
		return false
	var before := str((r._effects[-1] as Dictionary)["kind"])
	if before != "SHUFFLE_IN" and not (r._is_spell and before in ["REMOVE_COUNTERS", "DEAL_DAMAGE"]):
		return false
	## ("If excess damage was dealt this way, create that many ...", "Discard your hand, then draw that many cards": another number)
	if _m("\\bexcess\\b", s) != null or _m("^(?:discard|exile|sacrifice|mill|remove|put|shuffle|destroy|pay|tap|reveal)s?\\b.*(?:, then|\\band) .*\\bthat (?:many|much)\\b", s) != null:
		return false
	var n: Variant = r._that_much()
	if not (n is Dictionary) or str((n as Dictionary).get("expr", "")) in ["", "EVENT_AMOUNT"]:
		return false
	r._x_override = n
	var good := r._clause(RegEx.create_from_string("(?i)\\bthat (?:many|much)\\b").sub(s, "X", true))
	r._x_override = null
	return good


## "remove those counters, transform ~, and create three Treasure tokens" -> its three parts ([] when a comma stands for something else).
static func split(s: String) -> PackedStringArray:
	var out := PackedStringArray()
	var rest := s
	var cut := RegEx.create_from_string("(?i), (?:and then |and |then )?(?=(?:%s (?:[a-z']+ )?|%ss? |gets |loses |discards |has |doubles |copies )(?!or\\b))" % [WHO, DOES])
	var at := 0
	for found in cut.search_all(s):
		out.append(s.substr(at, found.get_start() - at))
		at = found.get_end()
	rest = s.substr(at)
	out.append(rest)
	## (every part must be one: "destroy target artifact, creature, or land" has none)
	for i in out.size():
		if _m("^(?:%s |%ss? )" % [WHO, DOES], out[i]) == null:
			return PackedStringArray()
	return out


## Each part with its own subject: "target player mills two cards", "draws two cards" -> "that player draws two cards".
static func owned(parts: PackedStringArray) -> Array:
	var out: Array = []
	var who := ""
	var lasts := _m("\\b(?:until end of turn|until your next turn|this turn|as long as|for as long as)\\b", parts[-1]) != null
	for i in parts.size():
		var part := parts[i]
		if i < parts.size() - 1 and _m("\\bwhere x is\\b|\\bmay\\b|\\bif\\b", part) != null:
			return []
		## ("gets +2/+2, gains flying, and becomes blue until end of turn": all of it for that long)
		if lasts and i < parts.size() - 1 and _m("\\b(?:gets?|gains? (?!(?:\\d+|x|that much) life)|becomes?|loses? all|has|have|can't)\\b", part) != null \
				and _m("\\b(?:until end of turn|until your next turn|this turn)\\b", part) == null:
			return []
		var m := _m("^(you|it|~|he|she|they|that player|that creature|that permanent|each opponent|each player|each other player|its (?:controller|owner)|(?:up to one )?(?:other |another )?target [a-z' -]+?) (?=[a-z]+s? )", part)
		if m != null and _m("^(?:%ss?|has|copies|loses|discards|doubles) " % DOES, part.substr(m.get_end())) != null:
			who = m.get_string(1).to_lower()
			out.append(part)
			if who.contains("target "):
				who = "that player" if _m("target (?:player|opponent)$", who) != null else "it"
			continue
		if _m("^%s " % WHO, part) != null:
			who = ""
			out.append(part)
			continue
		var plain := _m("^%s " % DOES, part) != null and _m("^(?:gets|loses|discards|has|doubles|copies) ", part) == null
		if who == "you" and plain:
			out.append("you " + part)
		elif who in ["", "you"]:
			if not plain:
				return []
			out.append(part)
		elif plain and not who in ["they"]:
			## ("~ deals 5 damage to any target, then draw a card": the rest is for you)
			who = ""
			out.append(part)
		else:
			out.append(who + " " + part)
	return out
