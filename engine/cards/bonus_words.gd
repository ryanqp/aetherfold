extends RefCounted
## Bonuses that count something: "<who> gets +X/+X, where X is <amount>", "<who> gets +1/+1 for each <what>" (CR 613.4c), with whatever
## else the sentence says ("and has trample", "As long as ..., "). The same sentence with plain numbers is read first; the numbers then become
## static `x_power` / `x_toughness` (amounts, AbilityExecutor._value), worked out by LayerManager for the permanent that says it - or, with
## `x_own`, for each creature that gets it ("Each creature you control gets +1/+1 for each other creature that shares a type with it").
## No class_name: preload it (BonusWords).

## The stand-in for the numbers in the plain sentence.
const FOR_X := 71
## Amounts a permanent can keep counting besides OracleIr.LASTING_AMOUNTS (no event or spell being carried out is needed for them).
const STANDING := ["COLORS_SPENT", "MANA_SPENT", "MOST_CONTROLLED", "OPP_SPELLS_TURN", "ALL_SPELLS_TURN", "OPP_DAMAGE_TURN", "SPELLS_KIND_TURN", "COMMANDER_CASTS",
	"GREATEST_POWER", "LANDS", "LIFE_LOST_TURN", "LIBRARY", "ATTACHED_STAT", "OWN_COLORS", "OWN_SYMBOLS", "OWN_TYPES", "MANA_POOL", "OPP_POISON"]


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


## [abilities], [] when the line isn't one of these or isn't understood.
static func line(def: CardDefinition, text: String) -> Array:
	var s := text.strip_edges().trim_suffix(".")
	if s.contains("\"") or s.contains(":") or s.contains("—") or s.to_lower().contains("until end of turn"):
		return []
	## "~ and enchanted creature each get +1/+1 for each creature you control." (Nighthowler): the same for both
	var both := _m("^~ and (enchanted creature) each get (.+)$", s)
	if both != null:
		var one := line(def, "~ gets " + both.get_string(2))
		var two := line(def, both.get_string(1).capitalize().replace("Creature", "creature") + " gets " + both.get_string(2)) if not one.is_empty() else []
		return one + two if not two.is_empty() else []
	## "~ gets +1/+1 for each creature you control and +1/+1 for each Aura you control." (Eidolon of Countless Battles)
	var twice := _m("^(.*?\\bgets? )([+-]\\d+/[+-]\\d+ for each [^,]+?) and ([+-]\\d+/[+-]\\d+ for each .+)$", s)
	if twice != null:
		var first := line(def, twice.get_string(1) + twice.get_string(2))
		var second := line(def, twice.get_string(1) + twice.get_string(3)) if not first.is_empty() else []
		return first + second if not second.is_empty() else []
	## [how much power, how much toughness], numbers or amounts
	var gives: Array = []
	var own := false
	var plain := ""
	var m := _m("^(.*?\\bgets? )([+-])(x|\\d+)/([+-])(x|y|\\d+)(.*?),? where x is (.+?)(?:,? and y is (.+))?$", s)
	if m != null:
		var y_says := m.get_string(8)
		if y_says.to_lower() in ["its toughness", "its power"] and _m("^the exiled (?:[a-z]+ )?card's", m.get_string(7)) != null:
			y_says = "the exiled card's " + y_says.substr(4)
		var x := _amount(m.get_string(7), _whose(s))
		var y := _amount(y_says, _whose(s)) if y_says != "" else {}
		if x.is_empty() or (y_says != "") != (m.get_string(5).to_lower() == "y") or (y_says != "" and y.is_empty()):
			return []
		own = bool(x.get("own", false)) or bool(y.get("own", false))
		for side in [[2, 3], [4, 5]]:
			var sign := -1 if m.get_string(side[0]) == "-" else 1
			match m.get_string(side[1]).to_lower():
				"x":
					gives.append(_times(x["n"], sign))
				"y":
					gives.append(_times(y["n"], sign))
				_:
					gives.append(sign * int(m.get_string(side[1])))
		plain = "%s+%d/+%d%s" % [m.get_string(1), FOR_X, FOR_X, m.get_string(6)]
	else:
		m = _m("^(.*?\\bgets? )([+-]\\d+)/([+-]\\d+) for each (.+?)((?: and (?:has|have|is|are|can't)| as long as) .+)?$", s)
		if m == null:
			return []
		var each := _amount("the number of " + m.get_string(4), _whose(s))
		if each.is_empty():
			return []
		own = bool(each.get("own", false))
		for side2 in [2, 3]:
			var n := int(m.get_string(side2))
			gives.append(_times(each["n"], n) if n != 0 else 0)
		plain = "%s+%d/+%d%s" % [m.get_string(1), FOR_X, FOR_X, m.get_string(5)]
	if not gives.any(func(g: Variant) -> bool: return g is Dictionary):
		return []
	var read := _plain(def, plain)
	if read.is_empty():
		return []
	var spec: Dictionary = (read[0] as Dictionary)["static"]
	for i in 2:
		var side3: String = ["power", "toughness"][i]
		if gives[i] is Dictionary:
			spec["x_" + side3] = gives[i]
			spec[side3] = 0
		else:
			spec[side3] = gives[i]
	if own:
		spec["x_own"] = true
	return read


## The sentence with numbers in place of the amounts: what it gives first, then what else it says. [] when it can't be read.
static func _plain(def: CardDefinition, s: String) -> Array:
	var self_only := _m("^~ gets \\+%d/\\+%d(?: and has (.+))?$" % [FOR_X, FOR_X], s)
	if self_only != null:
		var spec := {"scope": "SELF", "power": FOR_X, "toughness": FOR_X}
		if self_only.get_string(1) != "":
			spec["keywords"] = OracleIr.new()._keywords(self_only.get_string(1).to_lower())
			if (spec["keywords"] as Array).is_empty():
				return []
		return [{"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": spec}]
	var read: Array = OracleIr.new()._read_line(def, s + ".").duplicate(true)
	if read.is_empty() or str(read).contains("NOTE_UNREAD"):
		return []
	var gives: Array = []
	var others: Array = []
	for ab in read:
		if str((ab as Dictionary).get("kind", "")) != "STATIC":
			return []
		var got: Dictionary = ab["static"]
		if int(got.get("power", 0)) == FOR_X and int(got.get("toughness", 0)) == FOR_X:
			for k in ["per", "per_counter", "x_commander_mv", "x_power", "x_toughness"]:
				if got.has(k):
					return []
			gives.append(ab)
		else:
			others.append(ab)
	return gives + others if gives.size() == 1 and not str(others).contains(str(FOR_X)) else []


static func _times(amount: Dictionary, n: int) -> Dictionary:
	var d := amount.duplicate(true)
	d["mult"] = n * int(d.get("mult", 1))
	if d.has("add"):
		d["add"] = n * int(d["add"])
	return d


## Who "it" and "its" are: the permanent itself ("SELF"), the one it's on ("HOST"), or each creature that gets it ("EACH").
static func _whose(s: String) -> String:
	if _m("^(?:as long as [^,]+, )?~ (?:gets|has)\\b", s) != null or _m("^as long as ~ [^,]+, it (?:gets|has)\\b", s) != null:
		return "SELF"
	if _m("\\b(?:enchanted|equipped) (?:creature|permanent) (?:gets|has)\\b|^as long as (?:enchanted|equipped) [^,]+, it (?:gets|has)\\b", s) != null:
		return "HOST"
	return "EACH_MINE" if _m("\\byou control\\b.*\\bgets?\\b", s) != null else "EACH"


## {n: an amount that can be counted at any time, own: it's counted from the side of each creature that gets it}, {} when it can't be read.
static func _amount(phrase: String, whose: String) -> Dictionary:
	var r := OracleIr.new()
	r._self_it = whose == "SELF"
	var p := RegEx.create_from_string("(?i)\\b(?:on them|on that creature)$").sub(phrase.strip_edges(), "on it")
	p = RegEx.create_from_string("(?i)\\bthe exiled [a-z]+ card's\\b").sub(p, "the exiled card's")
	var host := whose == "HOST"
	var each := whose.begins_with("EACH")
	var own := false
	var more := {}
	var m: RegExMatch
	if host or each:
		m = _m("^(the number of other creatures?.*?) (?:that )?shares? (?:at least one|a) creature type with it$", p)
		if m != null:
			more["shares_type"] = "HOST" if host else "SOURCE"
			p = m.get_string(1).trim_suffix(" that")
		m = _m("^(the number of other creatures?.*?) with the same name as (?:it|that creature)$", p)
		if m != null and each:
			more["same_name_as_source"] = true
			p = m.get_string(1)
		m = _m("^the number of (?:([a-z-]+) counters? on it|of its (colors)|of its (creature types), to a maximum of (\\d+)|(white|blue|black|red|green) mana symbols? in its mana cost)$", p)
		if m == null:
			m = _m("^the number of ()()(counters?) on it$", p)
		if m != null:
			var stat := {}
			if m.get_string(2) != "":
				stat = {"expr": "ATTACHED_STAT", "stat": "colors"} if host else {"expr": "OWN_COLORS"}
			elif m.get_string(3).to_lower() == "creature types" and each:
				stat = {"expr": "OWN_TYPES", "max": int(m.get_string(4))}
			elif m.get_string(3).to_lower().begins_with("counter") or m.get_string(1) != "":
				var kind := m.get_string(1).to_lower() if m.get_string(1) != "" else "*"
				stat = {"expr": "ATTACHED_STAT", "stat": "counters", "name": kind} if host else {"expr": "SELF_COUNTERS", "name": kind}
			elif m.get_string(0).contains(" mana symbol") and each:
				stat = {"expr": "OWN_SYMBOLS", "color": {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}[m.get_string(5).to_lower()]}
			return {"n": stat, "own": each} if not stat.is_empty() else {}
		m = _m("^the number of (\\+1/\\+1|-1/-1) counters? on it$", p)
		if m != null:
			return {"n": {"expr": "ATTACHED_STAT", "stat": "counters", "name": m.get_string(1)} if host else {"expr": "SELF_COUNTERS", "name": m.get_string(1)}, "own": each}
	if host:
		if _m("^its mana value$", p) != null:
			return {"n": {"expr": "ATTACHED_STAT", "stat": "mv"}}
		var yard := _m("^the number of (.*?cards?) in its controller's (graveyard|hand)$", p)
		if yard != null:
			var there: Variant = r._amount_phrase("the number of %s in your %s" % [yard.get_string(1), yard.get_string(2)])
			if not (there is Dictionary) or not (there as Dictionary).has("query"):
				return {}
			((there as Dictionary)["query"] as Dictionary)["owners"] = "HOST"
			return {"n": there}
	if (host or each) and _m("\\b(?:its?|that creature|them|they)\\b", p) != null:
		return {}
	if each and _m("^the number of other\\b", p) != null:
		## ("All Slivers get +1/+1 for each other Sliver": other than the one getting it)
		own = true
		if p.to_lower().contains("you control") and whose != "EACH_MINE":
			return {}
	var got: Variant = r._amount_phrase(p)
	if got == null and p.contains(" of the chosen type"):
		got = OracleIr._unkinded(OracleIr.new()._amount_phrase(OracleIr._kinded(p)))
	if not (got is Dictionary) or not r._targets.is_empty() or not OracleIr.words_known(got):
		return {}
	var d: Dictionary = (got as Dictionary).duplicate(true)
	var expr := str(d.get("expr", ""))
	if not d.has("query") and not STANDING.has(expr) and not OracleIr.LASTING_AMOUNTS.has(expr) and not (expr == "EXILED" and str(d.get("cards", "")) == "WITH"):
		return {}
	var q: Dictionary = d["query"] if d.has("query") else (d["among"] if d.get("among") is Dictionary else {})
	if not more.is_empty() and not d.has("query"):
		return {}
	q.merge(more)
	if host:
		OracleIr._other_than_host(q)
	return {"n": d, "own": own}
