extends RefCounted
## What permanents enter with (CR 614.1c, 614.12, 122.6a):
##   "~ enters with X +1/+1 counters on it, where X is ..."            its own ability, done as it enters (trigger `enters_with`)
##   "Other creatures you control enter with an additional ..."        static `enters_extra` {query, name, n} (ZoneManager._enters_with_extra)
##   "This turn, each creature you control enters with ..."            the same static, there for the turn (WATCH)
##   "Whenever you cast a creature spell, that creature enters with"   ENTER_WITH: marked on the spell (marks.enter_with)
##   "Return ... to the battlefield. It enters with an additional ..." counters on what was just put there
## No class_name: preload it (EnterWords).

const NUM := "(an?|one|two|three|four|five|six|seven|eight|nine|ten|twelve|\\d+|x|twice x|a number of)"
const KIND := "([+-]\\d/[+-]\\d|[a-z]+)"
## Counters that aren't put as a plain "N of one kind".
const NOT_KINDS := ["additional", "of", "that", "many", "more", "different", "your", "same"]


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


## A line about what enters with what: [ability], [] when it isn't one.
static func line(r: OracleIr, text: String) -> Array:
	var s := text.strip_edges().trim_suffix(".")
	if ZoneManager.enters_with_line(s + "."):
		return []
	var own := _own(r, s)
	if not own.is_empty():
		return [own]
	var spec := group(s)
	return [] if spec.is_empty() else [{"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": spec}]


## "[If <condition>, ]~ enters with <counters> on it[ if / unless / for each / where X is / equal to ...][ and with <keywords or a quote>]"
static func _own(r: OracleIr, s: String) -> Dictionary:
	var m := _m("^(?:if ([^,\"]+), )?(?:~|it|he|she) enters with (.+)$", s)
	if m == null:
		return {}
	var cond := {}
	if m.get_string(1) != "":
		cond = _cond(m.get_string(1))
		if cond.is_empty():
			return {}
	var rest := m.get_string(2)
	var also: Array = []
	var gains := _m("^(.+? on (?:it|him|her)) and with (.+)$", rest)
	if gains != null:
		rest = gains.get_string(1)
		var what := gains.get_string(2)
		var given := {"self": true, "duration": "PERMANENT", "power": 0, "toughness": 0}
		if what.begins_with("\"") and what.ends_with("\"") and what.count("\"") == 2:
			var quoted := what.trim_prefix("\"").trim_suffix("\"").trim_suffix(".")
			if not OracleIr.quote_reads(quoted):
				return {}
			given["keywords"] = []
			given["grant_text"] = quoted
		else:
			var kws: Array = r._keywords(what)
			if kws.is_empty():
				return {}
			given["keywords"] = kws
		also.append({"kind": "PUMP", "params": given})
	## "... with your choice of a flying counter or a hexproof counter on it": chosen by an ability as it lands, like a color or a type
	rest = RegEx.create_from_string("(?i)^(your choice of two different counters) (on (?:it|him|her)) (from among .+)$").sub(rest, "$1 $3 $2")
	var pick := _m("^(your choice of .+ counters?(?: from among .+)?) on (?:it|him|her)$", rest)
	if pick != null and also.is_empty():
		var ch := OracleIr.new()
		if not ch._read_effects("put %s on ~" % pick.get_string(1)) or not ch._targets.is_empty():
			return {}
		var pt := {"on": "ENTERS_BATTLEFIELD"}
		if not cond.is_empty():
			pt["condition"] = cond
		return {"kind": "TRIGGERED", "trigger": pt, "costs": [], "targets": [], "effects": ch._effects, "restrictions": []}
	## "a +1/+1 counter on it plus an additional +1/+1 counter on it for each other creature you control"
	var plus := _m("^an? \\+1/\\+1 counter on it plus an additional (\\+1/\\+1 counter on it for each .+)$", rest)
	if plus != null:
		var base := _own(r, "~ enters with a " + plus.get_string(1))
		if base.is_empty() or not cond.is_empty() or not also.is_empty() or not (base["effects"][0]["params"]["n"] is Dictionary):
			return {}
		var bn: Dictionary = base["effects"][0]["params"]["n"]
		bn["add"] = 1 + int(bn.get("add", 0))
		return base
	var cut := _m("^(.+?) on (?:it|him|her)(.*)$", rest)
	if cut == null or _m("\\b(?:your choice|a counter of|counters? on it)\\b", cut.get_string(1)) != null:
		return {}
	var tail := cut.get_string(2)
	var iff := _m("^ (if|unless) (.+)$", tail)
	if iff != null:
		if not cond.is_empty():
			return {}
		cond = _cond(iff.get_string(2))
		if cond.is_empty():
			return {}
		if iff.get_string(1).to_lower() == "unless":
			cond = {"not": cond}
		tail = ""
	if tail != "" and _m("^(?:, where x is | for each | equal to )", tail) == null:
		return {}
	var twice := _m("^twice x ", cut.get_string(1)) != null
	var what_put := _m("^(?:twice )?(.+)$", cut.get_string(1)).get_string(1)
	## "with a number of +1/+1 counters on it equal to the number of ...": X of them
	if what_put.to_lower().begins_with("a number of ") and tail.begins_with(" equal to "):
		what_put = "x " + what_put.substr(12)
		tail = ", where x is " + tail.substr(10)
	var put := "put %s on ~%s" % [what_put, tail]
	var e := OracleIr.new()
	if not e._read_effects(put) or not e._targets.is_empty() or e._effects.is_empty():
		return {}
	for fx in e._effects:
		var p: Dictionary = (fx as Dictionary)["params"]
		if str((fx as Dictionary)["kind"]) != "PUT_COUNTER" or not bool(p.get("self", false)):
			return {}
		## (it isn't on the battlefield yet, so it isn't one of the creatures counted)
		_not_itself(p.get("n", 0))
		if twice:
			if not (p["n"] is Dictionary) or tail != "":
				return {}
			(p["n"] as Dictionary)["mult"] = 2 * int((p["n"] as Dictionary).get("mult", 1))
	var trig := {"on": "ENTERS_BATTLEFIELD", "enters_with": true}
	if not cond.is_empty():
		trig["condition"] = cond
	return {"kind": "TRIGGERED", "trigger": trig, "costs": [], "targets": [], "effects": e._effects + also, "restrictions": []}


static func _not_itself(v: Variant) -> void:
	if v is Dictionary:
		var q: Variant = (v as Dictionary).get("query")
		if q is Dictionary and not (q as Dictionary).has("zone"):
			(q as Dictionary)["other"] = true
		for k in v:
			_not_itself(v[k])


static func _cond(words: String) -> Dictionary:
	var w := words.strip_edges()
	if _m("^(?:~|it) was kicked$", w) != null:
		return {"kicked": true}
	return OracleIr.new()._condition(w)


## "Each other creature you control enters with an additional +1/+1 counter on it for each ..." as a static's spec, {} when it isn't one.
static func group(s: String) -> Dictionary:
	var cond := {}
	var body := s
	var m := _m("^as long as ([^,]+), (.+)$", s)
	if m != null:
		cond = OracleIr.new()._condition(m.get_string(1))
		if cond.is_empty():
			return {}
		body = m.get_string(2)
	m = _m("^(?:each )?((?:other )?[a-z' ,-]+?) enters? with %s (?:(additional) )?(?:%s )?%s counters? on (?:it|them)(.*)$" % [NUM, NUM, KIND], body)
	if m == null or NOT_KINDS.has(m.get_string(5).to_lower()):
		return {}
	var who := m.get_string(1).to_lower()
	if _m("\\byou control\\b", who) == null or _m("^(?:if|when|whenever|as|that|the|it) ", who) != null:
		return {}
	## "an additional X +1/+1 counters": the second number counts
	var many := m.get_string(4) if m.get_string(4) != "" else m.get_string(2)
	if m.get_string(4) != "" and not m.get_string(2).to_lower() in ["a", "an"]:
		return {}
	var r := OracleIr.new()
	var others := who.begins_with("other ")
	## "each creature you control that's a Wolf or a Werewolf", "each nontoken creature you control that wasn't cast from your hand"
	var more := _m("^(.+? you control) that(?:'s an? (.+)| (wasn't cast from your hand)| (has an adventure))$", who)
	var kinds: Array = []
	if more != null:
		who = more.get_string(1)
		if more.get_string(2) != "":
			for k in more.get_string(2).replace(" or a ", ",").replace(" or an ", ",").replace(", ", ",").split(",", false):
				kinds.append(OracleIr._cap(str(k).strip_edges()))
	var q: Dictionary = r._event_subject(who.trim_prefix("other "), false)
	if more != null and not q.is_empty():
		if not kinds.is_empty():
			if q.has("subtype") or q.has("subtype_any"):
				return {}
			q["subtype_any"] = kinds
		elif more.get_string(4) != "":
			q["adventure"] = true
		else:
			q["not_cast_from"] = "HAND"
	if q.is_empty() or not OracleIr.words_known(q):
		return {}
	if others:
		q["other"] = true
	var n: Variant = amount(r, many.to_lower(), m.get_string(6))
	if n == null:
		return {}
	var spec := {"scope": "NONE", "enters_extra": {"query": q, "name": m.get_string(5).to_lower(), "n": n}}
	if not cond.is_empty():
		spec["condition"] = cond
	return spec


## "two" + " for each Goblin you already control", "x" + ", where X is ~'s power", "a number of" + " equal to ...": an int, an amount or null.
static func amount(r: OracleIr, many: String, tail: String) -> Variant:
	var t := tail.strip_edges().trim_prefix(",").strip_edges()
	if t == "":
		return null if many in ["x", "twice x", "a number of"] else OracleIr._num(many)
	var m := _m("^for each (.+)$", t)
	if m != null:
		if many in ["x", "twice x", "a number of"]:
			return null
		var each: Variant = r._count_expr(m.get_string(1).replace(" already ", " "))
		if not (each is Dictionary):
			return null
		var by := OracleIr._num(many)
		if by != 1:
			each["mult"] = by * int(each.get("mult", 1))
			if each.has("add"):
				each["add"] = by * int(each["add"])
		return each
	m = _m("^(?:where x is|equal to) (.+)$", t)
	if m == null or not many in ["x", "twice x", "a number of"]:
		return null
	var got: Variant = r._count_expr(m.get_string(1))
	if not (got is Dictionary):
		got = r._amount_phrase(m.get_string(1).to_lower())
	if got is Dictionary and many == "twice x":
		got["mult"] = 2 * int(got.get("mult", 1))
	return got if got is Dictionary else null


## A sentence of an effect.
static func effect(r: OracleIr, s: String) -> bool:
	## "This turn, each creature you control enters with an additional +1/+1 counter on it."
	var m := _m("^(this turn|until end of turn|until your next turn), (.+? enters? with .+)$", s)
	if m != null:
		if group(m.get_string(2)).is_empty() or m.get_string(2).contains("~"):
			return false
		var said := m.get_string(2).substr(0, 1).to_upper() + m.get_string(2).substr(1) + "."
		r._effects.append({"kind": "WATCH", "params": {"text": said,
			"until": "UNTIL_YOUR_NEXT_TURN" if m.get_string(1).to_lower() == "until your next turn" else "END_OF_TURN"}})
		return true
	## "[If a Hero enters this way, ]that creature enters with two additional +1/+1 counters on it[, where X is ...]."
	m = _m("^(?:if (?:a|an) ([a-z]+) (?:enters|is put onto the battlefield) this way, )?(?:that (?:creature|permanent|artifact|vehicle|planeswalker|token)|it|the token) enters with %s (?:(additional) )?(?:%s )?%s counters? on it(.*)$"
		% [NUM, NUM, KIND], s)
	if m == null or NOT_KINDS.has(m.get_string(5).to_lower()):
		return false
	var many := m.get_string(4) if m.get_string(4) != "" else m.get_string(2)
	var tail := m.get_string(6)
	var made: bool = not r._effects.is_empty() and str((r._effects[-1] as Dictionary)["kind"]) == "CREATE_TOKEN"
	## ("where X is its mana value": of the spell this is about)
	var own_mv := _m("^, where x is its mana value(?: minus (\\d+))?$", tail)
	var n: Variant = null
	if own_mv != null:
		if not r._spell_trigger or many.to_lower() != "x":
			return false
		n = {"expr": "SPELL_MV"}
		if own_mv.get_string(1) != "":
			n["add"] = -int(own_mv.get_string(1))
	else:
		n = amount(r, many.to_lower(), tail)
	if n == null:
		return false
	var p := {"name": m.get_string(5).to_lower(), "n": n}
	var kind := m.get_string(1)
	if r._spell_trigger and kind == "":
		r._effects.append({"kind": "ENTER_WITH", "params": p})
		return true
	if made and kind == "":
		p["created"] = true
	elif not r._effects.is_empty() and str((r._effects[-1] as Dictionary)["kind"]) in ["RETURN_FROM_GRAVEYARD", "PUT_FROM_HAND", "SEARCH_LIBRARY", "PUT_CARD_ONTO_BATTLEFIELD", "GRAVE_CARD_MOVE", "RETURN_MOVED"]:
		p["moved"] = true
		if kind != "":
			p["if_moved_subtype"] = OracleIr._cap(kind)
	else:
		return false
	r._effects.append({"kind": "PUT_COUNTER", "params": p})
	return true
