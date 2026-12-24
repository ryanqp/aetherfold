extends RefCounted
## Sentences with energy counters (CR 107.14): "you get that many {E}", "you get an amount of {E} equal to its mana value", "you may pay any amount
## of {E}", "you may pay an amount of {E} equal to that card's mana value" and "the amount of {E} paid this way".
## A payment of a chosen or counted amount is PAY_OPTIONAL with energy: "ANY" (0 or more) / "SOME" (1 or more) / an amount; what was paid is
## {"expr": "ENERGY_PAID"}, what you have is {"expr": "ENERGY"}.
## No class_name: preload it (EnergyWords).

const E := "\\{e\\}"


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


## "{E}{E} , then", "{E}  equal to": what taking out the reminder text leaves behind.
static func tidy(text: String) -> String:
	text = RegEx.create_from_string("\\{E\\} +(?=[.,]|$)").sub(text, "{E}", true)
	return RegEx.create_from_string("\\{E\\}  +").sub(text, "{E} ", true)


## Did this ability (or the one whose "When you do" this is) pay an amount of energy that isn't printed?
static func paid(r: OracleIr) -> bool:
	for list in [r._effects, OracleIr.MoreWords.outer]:
		for raw in list:
			var fx: Dictionary = raw
			if str(fx["kind"]) == "PAY_OPTIONAL" and (fx["params"] as Dictionary).has("energy") and not typeof((fx["params"] as Dictionary)["energy"]) in [TYPE_INT, TYPE_FLOAT]:
				return true
	return false


## "the amount of {E} paid this way", "{E} paid this way" (after "for each"), "the amount of {E} you have"
static func amount(r: OracleIr, phrase: String) -> Variant:
	var p := phrase.strip_edges().to_lower()
	if _m("^(?:the (?:amount|number) of )?" + E + " (?:you )?paid this way$", p) != null and paid(r):
		return {"expr": "ENERGY_PAID"}
	if _m("^(?:the (?:amount|number) of )?" + E + " you have$", p) != null:
		return {"expr": "ENERGY"}
	if _m("^(?:the amount of )?" + E + " you've paid or lost this turn$", p) != null:
		return {"expr": "FACT", "what": "energy_spent"}
	return null


static func sentence(r: OracleIr, s: String) -> bool:
	if not s.to_lower().contains("{e}"):
		return _m("^if you pay, ", s) != null and paid_link(r) and r._clause("If you do, " + s.substr(12))
	## "you get X {E}, where X is …"
	var rw: Array = r._rewrite_amount(s) if r._x_override == null and _m(", where x is ", s) != null else []
	if not rw.is_empty():
		if rw[1] is Dictionary:
			r._x_count += 1
			(rw[1] as Dictionary)["memo"] = "x%d" % r._x_count
		r._x_override = rw[1]
		var read := sentence(r, str(rw[0]))
		r._x_override = null
		return read
	var m := _m("^(?:then )?(?:(.+?),? (?:and|then) )?(?:you )?(may )?get (.+)$", s)
	if m != null and _gets(r, m):
		return true
	## "You get {E}{E}, then you may pay any amount of {E}." / "Pay any amount of {E}."
	m = _m("^(?:then )?(?:(.+?),? then )?(?:you )?(?:may )?pay (any amount of|one or more|(?:an? )?amount of|\\w+) " + E + "(?: equal to (.+))?$", s)
	if m != null:
		if m.get_string(1) != "" and not r._clause(m.get_string(1)) and not sentence(r, m.get_string(1)):
			return false
		var how := m.get_string(2).to_lower()
		var need: Variant = null
		if m.get_string(3) != "":
			if not how.ends_with("amount of"):
				return false
			need = _worth(r, m.get_string(3))
		elif how == "any amount of":
			need = "ANY"
		elif how == "one or more":
			need = "SOME"
		elif OracleIr._num(how) > 0:
			need = OracleIr._num(how)
		if need == null:
			return false
		r._pay_links += 1
		r._effects.append({"kind": "PAY_OPTIONAL", "params": {"cost": "", "link": "paid_%d" % r._pay_links, "energy": need}})
		return true
	## "If you paid one or more {E} this way, …", "If seven or more {E} was paid this way, …"
	m = _m("^if (?:you paid )?(\\w+) or more " + E + "(?: was paid| were paid)? this way, (.+)$", s)
	if m != null and paid(r):
		var e0 := r._effects.size()
		if not r._clause(m.get_string(2)) or r._effects.size() == e0:
			return false
		r._gate_effects(e0, {"done": {"expr": "ENERGY_PAID"}, "min": OracleIr._num(m.get_string(1))})
		return true
	## "The creature gets -1/-1 until end of turn for each {E} paid this way."
	m = _m("^the (creature|permanent) (gets .+)$", s)
	if m != null and not r._targets.is_empty():
		return r._clause("that %s %s" % [m.get_string(1), m.get_string(2)])
	return false


static func paid_link(r: OracleIr) -> bool:
	return r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "PAY_OPTIONAL")


static func _worth(r: OracleIr, phrase: String) -> Variant:
	var of := _m("^(?:its|that (?:card|permanent|creature)'s) mana value$", phrase)
	if of != null:
		for i in range(r._targets.size() - 1, -1, -1):
			if str((r._targets[i] as Dictionary)["kind"]) in ["PERMANENT", "CARD_IN_ZONE", "SPELL_ON_STACK"]:
				return {"expr": "TARGET_MV", "target": i}
	return r._amount_phrase(phrase)


## "get {E}{E}", "get six {E}", "get X {E}", "get that many {E}", "get {E} for each creature you control", "get an amount of {E} equal to …"
static func _gets(r: OracleIr, m: RegExMatch) -> bool:
	var e0 := r._effects.size()
	if m.get_string(1) != "":
		## ("You draw two cards, lose 2 life, and get {E}{E}")
		var before := m.get_string(1)
		var cut := before.rfind(", ")
		if not r._clause(before if cut < 0 else before.substr(0, cut) + " and " + before.substr(cut + 2)):
			return false
	var n: Variant = null
	var what := m.get_string(3)
	var plain := _m("^((?:" + E + ")+)$", what)
	var each := _m("^" + E + " for each (.+)$", what)
	var equal := _m("^(?:an? )?(?:amount|number) of " + E + " equal to (.+)$", what)
	var some := _m("^(that many|x|\\w+) " + E + "$", what)
	if plain != null:
		n = plain.get_string(1).to_lower().count("{e}")
	elif each != null:
		n = r._count_expr(each.get_string(1))
	elif equal != null:
		n = _worth(r, equal.get_string(1))
	elif some != null:
		match some.get_string(1).to_lower():
			"that many":
				n = r._that_much()
			"x":
				n = r._amt("X")
			_:
				n = OracleIr._num(some.get_string(1)) if OracleIr._num(some.get_string(1)) > 0 else null
	if n == null or (n is Dictionary and (n as Dictionary).is_empty()):
		r._effects.resize(e0)
		return false
	## ("You may get {E}{E}. If you don't, …")
	var at := r._effects.size()
	r._effects.append({"kind": "GET_ENERGY", "params": {"n": n}})
	if m.get_string(2) != "":
		r._wrap_may(at, "get energy")
	return true
