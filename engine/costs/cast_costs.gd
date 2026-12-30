extends RefCounted
## "As an additional cost to cast this spell, ..." (CR 118.8, 601.2b, 601.2h): one reader and one planner for every printed
## additional cost. KeywordLines keeps what read() makes under kw.add_cost; KeywordRules.plan calls plan_costs() and
## KeywordRules.pay_extras pays what it wrote down.
##
## The shape: {"parts": [[cost, cost, ...], ...], "may": bool, "less": "{2}", "copies": bool}. Every part is paid, with one of its
## costs ("sacrifice a creature or pay {3}{B}"). `may`: "you may ..."; `less`: "~ costs {2} less to cast for each ... this way";
## `copies`: "When you do, copy ~ for each creature sacrificed this way."
## A cost: {"kind", "n", "query", "text"} with kind mana / life / sacrifice / discard / exile (a permanent) / exile_gy / exile_hand /
## return / tap / reveal / behold / counter, and n a number, "X" (named as it's cast, CR 601.2b), "any" (any number), "some" (one or
## more), "all" or "half" (rounded up).
##
## What the caster chose travels in the cast's `extra`: add (pays an optional cost), add_n (how many of "any number"), cost_alt (which
## alternative), x, and cost_picks {"add0": [object ids]}.

const MANA := "((?:\\{[0-9wubrgcxp/]+\\})+)"
const NUM := "(a|an|one|two|three|four|five|six|seven|eight|nine|ten|x|any number of|one or more|all|\\d+)"
## Costs that use cards, and where those cards are.
const FROM_HAND := ["discard", "exile_hand", "reveal"]
## Costs that only show something: the default when there is something to show, since they cost nothing.
const FREE := ["reveal", "behold", "choose"]


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string(pattern).search(s)


# --- Reading ----------------------------------------------------------------------------------------------

## The additional cost a lower-cased line (without its last period) describes, or {} when any part of it isn't understood.
static func read(low: String) -> Dictionary:
	## ("blight X. X can't be greater than the greatest toughness among creatures you control": OracleIr.spell_rule has the limit)
	low = RegEx.create_from_string("\\. x can't be greater than [^.]+\\.?$").sub(low, "")
	if _m("^as an additional cost to cast (?:this spell|~), collect evidence x, where x is the total mana value of the permanents (?:this spell|~) targets\\.?$", low) != null:
		return {"parts": [[{"kind": "evidence", "n": "TARGETS", "text": "collect evidence X"}]]}
	## (each as often as you like: extra.add_ns)
	var both := _m("^as an additional cost to cast (?:this spell|~), you may pay " + MANA + " and/or " + MANA + " any number of times\\.?$", low)
	if both != null:
		return {"may": true, "apart": true, "parts": [both.get_string(1), both.get_string(2)].map(func(c: String) -> Array:
			return [{"kind": "mana", "cost": c.to_upper(), "times": true, "text": "pay %s any number of times" % c.to_upper()}])}
	if _m("^as an additional cost to cast (?:this spell|~), you may choose a creature type and behold two creatures of that type\\.?$", low) != null:
		return {"may": true, "parts": [[{"kind": "behold", "n": 2, "query": {"type": "creature"}, "same_kind": true, "text": "behold two creatures of a type you choose"}]]}
	var m := _m("^as an additional cost to cast (?:this spell|~), (you may )?(.+?)(?:\\. (?:this spell|~) costs " + MANA
		+ " less to cast for each [a-z]+ (?:exiled|sacrificed|tapped|returned|discarded|removed) this way)?(\\. when you do, copy (?:this spell|~) for each [a-z]+ sacrificed this way)?$", low)
	if m == null or m.get_string(2).contains(". "):
		return {}
	var parts := _parts(m.get_string(2))
	if parts.is_empty():
		return {}
	var out := {"parts": parts}
	if m.get_string(1) != "":
		out["may"] = true
	if m.get_string(3) != "":
		out["less"] = m.get_string(3).to_upper()
	if m.get_string(4) != "":
		out["copies"] = true
	return out


## "sacrifice a creature and discard a card": each has to be paid.
static func _parts(text: String) -> Array:
	var whole := _alts(text)
	if not whole.is_empty():
		return [whole]
	var at := text.find(" and ")
	while at > 0:
		var left := _alts(text.substr(0, at))
		if not left.is_empty():
			var right := _parts(text.substr(at + 5))
			if not right.is_empty():
				return [left] + right
		at = text.find(" and ", at + 1)
	return []


## "sacrifice a creature, discard a card, or pay 4 life": the caster picks one.
static func _alts(text: String) -> Array:
	var whole := _one(text)
	if not whole.is_empty():
		return whole
	for sep in [", or ", " or ", ", "]:
		var at := text.find(sep)
		while at > 0:
			var left := _one(text.substr(0, at))
			if not left.is_empty():
				var right := _alts(text.substr(at + str(sep).length()))
				if not right.is_empty():
					return left + right
			at = text.find(sep, at + 1)
	return []


static func _count(word: String) -> Variant:
	match word:
		"x":
			return "X"
		"any number of":
			return "any"
		"one or more":
			return "some"
		"all":
			return "all"
	return maxi(1, OracleIr._num(word))


## The permanents (or cards) a noun is about, null when it isn't understood ("creature that dealt damage this turn").
static func _noun(text: String) -> Variant:
	var t := text.strip_edges().replace(" and/or ", " or ")
	if t in ["permanent", "permanents", "card", "cards", ""]:
		return {}
	## "sacrifice a creature that dealt damage this turn"
	if t.ends_with(" that dealt damage this turn"):
		var such: Variant = _noun(t.trim_suffix(" that dealt damage this turn"))
		return (such as Dictionary).merged({"marked_turn": "dealt_turn"}) if such is Dictionary else null
	if _m("\\b(discard|pay|sacrifice|reveal|exile|return|that|half)\\b", t) != null:
		return null
	var q := OracleIr.new()._event_subject(t, false)
	return q if not q.is_empty() and OracleIr.words_known(q) else null


## The cost of a keyword that isn't only mana ("sacrifice a land", "{1}{u}, pay 3 life"), as parts that are all paid. [] when unknown.
static func read_paid(text: String) -> Array:
	var t := text.strip_edges().replace(" in your hand", " from your hand")
	if t.contains(", ") and not t.contains(" or "):
		var out: Array = []
		for p in t.split(", "):
			var got := _paid_part(str(p))
			if got.is_empty():
				return []
			out.append(got)
		return out
	var whole := _paid_part(t)
	return [whole] if not whole.is_empty() else _parts(t)


## "You may return an Island you control to its owner's hand rather than pay ~'s mana cost", "If you control a Swamp, you may pay 4 life
## rather than ...", "If an opponent controls a Plains and you control a Swamp, you may cast ~ without paying its mana cost": {parts, text,
## condition}, or {} when any of it isn't understood.
static func read_alternative(low: String) -> Dictionary:
	var out := {}
	var cond := ""
	var m := _m("^(?:if (.+?), )?you may (.+?) rather than pay (?:~'s|this spell's) mana cost(?: if (.+))?$", low)
	if m != null:
		cond = m.get_string(1) + m.get_string(3)
		if m.get_string(1) != "" and m.get_string(3) != "":
			return {}
		out = {"parts": read_paid(m.get_string(2)), "text": m.get_string(2)}
		if (out["parts"] as Array).is_empty():
			return {}
	if m == null:
		m = _m("^if (.+?), rather than pay (?:~'s|this spell's) mana cost, you may have (an opponent|each other player) gain (\\d+) life$", low)
		if m != null:
			cond = m.get_string(1)
			out = {"parts": [[{"kind": "opp_gain", "n": int(m.get_string(3)), "text": "%s gains %s life" % [m.get_string(2), m.get_string(3)]}]],
				"text": "%s gains %s life" % [m.get_string(2), m.get_string(3)]}
	if m == null:
		m = _m("^if (.+?), you may cast (?:~|this spell|it) without paying its mana cost$", low)
		if m == null:
			return {}
		cond = m.get_string(1)
		out = {"parts": [], "text": "nothing"}
	if cond != "":
		var c := OracleIr.new()._condition(cond)
		if c.is_empty() or not OracleIr.words_known(c):
			return {}
		out["condition"] = c
		out["when"] = cond
	return out


static func _paid_part(text: String) -> Array:
	if _m("^" + MANA + "$", text) != null:
		return [{"kind": "mana", "cost": text.to_upper(), "text": "pay " + text.to_upper()}]
	## ("Morph—Sacrifice another creature": what is being paid for never pays for itself)
	text = RegEx.create_from_string("^(sacrifice|return|tap|exile) another ").sub(text, "$1 a ")
	## "exile the top three black cards of your graveyard" (Spinning Darkness)
	var top := _m("^exile the top (\\w+) (?:([a-z]+) )?cards of your graveyard$", text)
	if top != null and OracleIr._num(top.get_string(1)) > 0:
		var kind: Variant = OracleIr.new()._card_filter(top.get_string(2)) if top.get_string(2) != "" else {}
		if not (kind is Dictionary) or not OracleIr.words_known(kind):
			return []
		return [{"kind": "exile_gy", "n": OracleIr._num(top.get_string(1)), "query": kind, "top": true, "text": text}]
	return _alts(text)


## One cost, as a list ("forage" is two: exile three cards from your graveyard, or sacrifice a Food, CR 701.61). [] when unknown.
static func _one(text: String) -> Array:
	var p := text.strip_edges()
	## "Pay {E}{E}{E}" / "Pay eight {E}" (energy) / "Pay six {C}"
	var em := _m("^pay ((?:\\{e\\})+)$", p)
	if em != null:
		return [{"kind": "energy", "n": em.get_string(1).count("{e}"), "text": "pay " + em.get_string(1).to_upper()}]
	em = _m("^pay (two|three|four|five|six|seven|eight|nine|ten) (\\{[ewubrgc]\\})$", p)
	if em != null:
		var many := OracleIr._num(em.get_string(1))
		if em.get_string(2) == "{e}":
			return [{"kind": "energy", "n": many, "text": "pay %d {E}" % many}]
		return [{"kind": "mana", "cost": em.get_string(2).to_upper().repeat(many), "text": "pay %s" % em.get_string(2).to_upper().repeat(many)}]
	var m := _m("^pay " + MANA + "( any number of times)?$", p)
	if m != null:
		var mc := {"kind": "mana", "cost": m.get_string(1).to_upper(), "text": "pay " + m.get_string(1).to_upper()}
		if m.get_string(2) != "":
			mc["times"] = true
		return [mc] if not m.get_string(1).contains("x") else []
	m = _m("^pay (\\d+|x) life$", p)
	if m != null:
		return [{"kind": "life", "n": "X" if m.get_string(1) == "x" else int(m.get_string(1)), "text": p}]
	if p == "forage":
		return [{"kind": "exile_gy", "n": 3, "query": {}, "text": "exile three cards from your graveyard"},
			{"kind": "sacrifice", "n": 1, "query": {"subtype": "Food"}, "text": "sacrifice a Food"}]
	if p == "put a card an opponent owns from exile into that player's graveyard":
		return [{"kind": "process", "n": 1, "query": {"own": false}, "text": p}]
	if p == "discard your hand":
		return [{"kind": "discard", "n": "all", "query": {}, "text": p}]
	if p == "reveal your hand":
		return [{"kind": "reveal", "n": "all", "query": {}, "text": p}]
	if p in ["discard another card", "another card"]:
		return [{"kind": "discard", "n": 1, "query": {}, "text": "discard another card"}]
	## The Shoals: "exile a blue card with mana value X from your hand": that card's mana value is the spell's X.
	m = _m("^exile an? ([a-z ]+?) card with mana value x from your hand$", p)
	if m != null:
		var sq: Variant = OracleIr.new()._card_filter(m.get_string(1))
		return [{"kind": "exile_hand", "n": 1, "query": sq, "sets_x": true, "text": p}] if sq is Dictionary and OracleIr.words_known(sq) else []
	## "sacrifice an artifact or creature with mana value X"
	m = _m("^sacrifice an? (.+) with mana value x$", p)
	if m != null:
		var given: Variant = _noun(m.get_string(1))
		return [{"kind": "sacrifice", "n": 1, "query": given, "sets_x": true, "text": p}] if given is Dictionary else []
	if p == "sacrifice half the lands you control, rounded up":
		return [{"kind": "sacrifice", "n": "half", "query": {"type": "land"}, "text": p}]
	if _m("^put an? -1/-1 counter on a creature you control$", p) != null:
		return [{"kind": "counter", "n": 1, "query": {"type": "creature"}, "text": p}]
	m = _m("^remove any number of (\\S+) counters from among creatures you control$", p)
	if m != null:
		return [{"kind": "strip", "n": "any", "name": m.get_string(1), "query": {"type": "creature", "has_counter": m.get_string(1)}, "text": p}]
	m = _m("^remove (\\w+) counters from among creatures you control$", p)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return [{"kind": "strip", "n": OracleIr._num(m.get_string(1)), "name": "*", "query": {"type": "creature", "has_any_counter": true}, "text": p}]
	m = _m("^remove x( \\(not 0\\))? (\\w+) counters from among planeswalkers you control$", p)
	if m != null:
		return [{"kind": "strip", "n": "X", "least": 1 if m.get_string(1) != "" else 0, "name": m.get_string(2), "query": {"type": "planeswalker", "has_counter": m.get_string(2)},
			"text": p.replace(" (not 0)", "")}]
	if _m("^remove a counter from a creature you control$", p) != null:
		return [{"kind": "uncounter", "n": 1, "query": {"type": "creature"}, "text": p}]
	## Blight N (CR 701.68): that many -1/-1 counters on one creature you control.
	m = _m("^blight (\\d+|x)$", p)
	if m != null:
		return [{"kind": "counter", "n": int(m.get_string(1)) if m.get_string(1) != "x" else "X", "query": {"type": "creature"}, "text": p}]
	if p == "choose a creature you control or a warped creature card you own in exile":
		return [{"kind": "choose", "n": 1, "query": {"type": "creature"}, "text": p}]
	## Behold (CR 701.4): choose one you control or reveal one from your hand; the Champions exile it.
	## Collect evidence N (CR 701.59)
	m = _m("^collect evidence (\\d+)$", p)
	if m != null:
		return [{"kind": "evidence", "n": int(m.get_string(1)), "text": p}]
	m = _m("^an opponent gains (\\d+) life$", p)
	if m != null:
		return [{"kind": "opp_gain", "n": int(m.get_string(1)), "text": p}]
	m = _m("^behold (two|three|four) ([a-z' -]+?)$", p)
	if m != null:
		var few: Variant = OracleIr.new()._card_filter(OracleIr.MoreWords.singular(m.get_string(2)))
		if few is Dictionary and not (few as Dictionary).is_empty() and OracleIr.words_known(few):
			return [{"kind": "behold", "n": OracleIr._num(m.get_string(1)), "query": few, "text": p}]
	m = _m("^behold an? ([a-z' -]+?)( and exile it)?$", p)
	if m == null:
		var both := _m("^(?:reveal an? (.+?) card from your hand or choose an? (.+?) you control|choose an? (.+?) you control or reveal an? (.+?) card from your hand)$", p)
		if both != null and both.get_string(1) + both.get_string(4) == both.get_string(2) + both.get_string(3):
			var bq: Variant = _noun(both.get_string(1) + both.get_string(4))
			return [{"kind": "behold", "n": 1, "query": bq, "text": p}] if bq is Dictionary else []
	if m != null:
		var hq: Variant = _noun(m.get_string(1))
		if not (hq is Dictionary) or (hq as Dictionary).is_empty():
			return []
		var bh := {"kind": "behold", "n": 1, "query": hq, "text": p}
		if m.get_string(2) != "":
			bh["exile"] = true
		return [bh]
	var kind := ""
	var noun := ""
	var count := ""
	var random := false
	m = _m("^(discard|reveal) " + NUM + " (?:([a-z ,-]+?) )?cards?( from your hand)?( at random)?$", p)
	if m != null and (m.get_string(1) == "reveal") == (m.get_string(4) != ""):
		kind = m.get_string(1)
		count = m.get_string(2)
		noun = m.get_string(3)
		random = m.get_string(5) != ""
	if kind == "":
		m = _m("^exile " + NUM + " (?:([a-z ,/-]+?) )?cards? from your (graveyard|hand)$", p)
		if m != null:
			kind = "exile_gy" if m.get_string(3) == "graveyard" else "exile_hand"
			count = m.get_string(1)
			noun = m.get_string(2)
	if kind != "":
		var cq: Variant = OracleIr.new()._card_filter(noun)
		if not (cq is Dictionary) or not OracleIr.words_known(cq):
			return []
		var cc := {"kind": kind, "n": _count(count), "query": cq, "text": p}
		if random:
			cc["random"] = true
		return [cc]
	m = _m("^return " + NUM + " ([a-z ,/-]+?) you control to (?:its|their) owners?'s? hands?$", p)
	if m != null:
		kind = "return"
	if m == null:
		m = _m("^tap " + NUM + " untapped ([a-z ,/-]+?) you control$", p)
		kind = "tap" if m != null else ""
	if m == null:
		m = _m("^exile " + NUM + " ([a-z ,/-]+?) you control$", p)
		kind = "exile" if m != null else ""
	if m == null:
		m = _m("^sacrifice " + NUM + " ([a-z0-9 ,/-]+?)(?: you control)?$", p)
		kind = "sacrifice" if m != null else ""
	if m == null:
		return []
	var q: Variant = _noun(m.get_string(2))
	return [{"kind": kind, "n": _count(m.get_string(1)), "query": q, "text": p}] if q is Dictionary else []


## The kind of card-using cost in a spec ("sacrifice", "reveal", ...): what "the revealed card" or "this way" is about.
static func main_kind(spec: Dictionary) -> String:
	for part in spec.get("parts", []):
		for alt in part:
			if not str((alt as Dictionary).kind) in ["mana", "life"]:
				return str(alt.kind)
	return ""


# --- Planning a cast --------------------------------------------------------------------------------------

## Adds what the chosen costs come to: mana to `base`, the rest to `out` (sac_ids, discard_ids, exile_ids, return_ids, tap_ids, life,
## counter_ids), and what was paid for "this way" (cost_ids, cost_n). Fails `out` when a cost can't be paid.
static func plan_costs(kr: KeywordRules, pid: int, obj: GameObject, spec: Dictionary, extra: Dictionary, base: ManaCost, out: Dictionary) -> void:
	if bool(spec.get("may", false)) and not bool(extra.get("add", false)):
		return
	var parts: Array = spec["parts"]
	var ns: Array = extra.get("add_ns", [])
	for i in parts.size():
		var alts: Array = parts[i]
		var bid := extra.merged({"add_n": int(ns[i]) if i < ns.size() else 0}, true) if bool(spec.get("apart", false)) else extra
		_plan_one(kr, pid, obj, alts[which(kr, pid, obj, alts, extra, out)], "add%d" % i, bid, base, out)
		if not bool(out.ok):
			return
	out["cost_paid"] = true
	if bool(spec.get("apart", false)):
		out["add_ns"] = ns.duplicate()
	if spec.has("less"):
		base.generic -= ManaCost.parse(str(spec["less"])).generic * int(out.get("cost_n", 0))
	if bool(spec.get("copies", false)):
		out["replicate"] = int(out.get("cost_n", 0))


## Adds a keyword's own cost ("Kicker—Sacrifice a land"; paid = {parts, text}) to a plan. What "this way" and "the sacrificed creature" are
## about stays the printed additional cost, if there is one.
## Whether what it costs depends on what it's aimed at ("collect evidence X, where X is the total mana value of the permanents ~ targets").
static func weighs_targets(def: CardDefinition) -> bool:
	return def != null and ((def.kw().get("add_cost", {}) as Dictionary).get("parts", []) as Array).any(func(alts: Array) -> bool:
		return alts.any(func(a: Dictionary) -> bool: return str(a.get("n", "")) == "TARGETS"))


static func plan_paid(kr: KeywordRules, pid: int, obj: GameObject, paid: Dictionary, key: String, extra: Dictionary, base: ManaCost, out: Dictionary) -> void:
	var kept := {}
	for k in ["cost_n", "cost_ids", "cost_kind"]:
		if out.has(k):
			kept[k] = out[k]
	var parts: Array = paid.get("parts", [])
	for i in parts.size():
		var alts: Array = parts[i]
		_plan_one(kr, pid, obj, alts[which(kr, pid, obj, alts, {}, out)], "%s%d" % [key, i], extra, base, out)
		if not bool(out.ok):
			return
	for k2 in ["cost_n", "cost_ids", "cost_kind"]:
		out.erase(k2)
		if kept.has(k2):
			out[k2] = kept[k2]


## The plan of a keyword cost paid outside casting (cycling, turning a creature face up, unearth): {ok, mana, ...}.
static func outside(kr: KeywordRules, pid: int, obj: GameObject, kw: Dictionary, key: String, mana: String, extra: Dictionary) -> Dictionary:
	var out := {"ok": true, "error": "", "mana": kr._kcost(pid, obj, key, mana)}
	var paid: Dictionary = kw.get("paid", {})
	if paid.has(key):
		plan_paid(kr, pid, obj, paid[key], key, extra, out["mana"], out)
	## (Drought: activating an ability costs a Swamp more for each black mana symbol; these keywords are activated abilities)
	if Query.ACTED.has(key):
		for pair in RulesEngine.RuleWords.standing(kr.engine.state, "act_cost"):
			var also: Dictionary = (pair[1]["act_cost"] as Dictionary).get("also", {})
			var owed := pips(mana, str(also["per_pip"])) if also.has("per_pip") else 0
			if owed > 0 and bool(out.ok):
				plan_paid(kr, pid, obj, {"parts": [[also.merged({"n": owed}, true)]]}, "toll%d_" % (pair[0] as GameObject).object_id, extra, out["mana"], out)
	## "Cycling {X}{1}{U}": the X named, else the most that can be paid
	var cost: ManaCost = out["mana"]
	if cost.x > 0:
		var per := cost.x
		cost.x = 0
		out["x"] = int(extra["x"]) if extra.has("x") else kr.engine.max_x_for(pid, cost, per)
		cost.name_x(int(out["x"]) * per)
	if bool(out.ok) and not (out["mana"] as ManaCost).is_zero() and not kr.engine.can_afford(pid, out["mana"]):
		out.ok = false
	return out


## Pays it. False, with nothing paid, when it can't be paid.
static func pay_outside(kr: KeywordRules, pid: int, obj: GameObject, kw: Dictionary, key: String, mana: String, extra: Dictionary) -> bool:
	var pl := outside(kr, pid, obj, kw, key, mana, extra)
	if not bool(pl.ok):
		return false
	if not (pl["mana"] as ManaCost).is_zero() and not kr.engine.pay_now(pid, pl["mana"]):
		return false
	kr.pay_extras(pid, pl, {})
	if pl.has("x"):
		obj.marks["paid_x"] = int(pl["x"])
		obj.x_paid = int(pl["x"])
	return true


## The ways to pay such a cost, so the player picks the card: one for each card when it takes one of several, else a single way.
## [{text, extra}], empty when it can't be paid.
static func ways(kr: KeywordRules, pid: int, obj: GameObject, kw: Dictionary, key: String, mana: String) -> Array:
	var pl := outside(kr, pid, obj, kw, key, mana, {})
	if not bool(pl.ok):
		return []
	var paid: Dictionary = kw.get("paid", {})
	if pl.has("x"):
		return range(mini(int(pl["x"]), 20), -1, -1).map(func(x: int) -> Dictionary: return {"text": "%s with X = %d" % [mana, x], "extra": {"x": x}})
	if not paid.has(key):
		return [{"text": mana, "extra": {}}]
	var asks: Array = pl.get("choosing", [])
	if asks.size() == 1 and int((asks[0] as Dictionary).need) == 1:
		var out: Array = []
		for cid in (asks[0] as Dictionary).candidates:
			if out.size() < 10:
				out.append({"text": "%s %s" % [str(asks[0].verb), kr._label(kr._obj(int(cid)))], "extra": {"cost_picks": {str(asks[0].index): [int(cid)]}}})
		return out
	return [{"text": str(paid[key].text), "extra": {}}]


## The alternative being paid: the caster's, else something that only has to be shown, else the mana, else the first that can be paid.
## "choose a creature type and behold two creatures of that type": the types at least two of these have, the most shared first. What the player's
## own cards are is what they'd think of (two changelings can be anything).
static func shared_kinds(kr: KeywordRules, pid: int, ids: Array) -> Array:
	var words := {}
	for o in kr.engine.state.objects.values():
		if o is GameObject and (o as GameObject).owner_id == pid and (o as GameObject).definition is CardDefinition and ((o as GameObject).definition as CardDefinition).is_creature():
			for w in Query._subtype_words(((o as GameObject).definition as CardDefinition).type_line):
				if SubtypeDb.is_creature_type(str(w)):
					words[str(w)] = 0
	for w in words:
		words[w] = ids.filter(func(id: Variant) -> bool: return Query._matches(kr._obj(int(id)), null, {"subtype": w})).size()
	var fit := words.keys().filter(func(w: String) -> bool: return int(words[w]) >= 2)
	fit.sort_custom(func(a: String, b: String) -> bool: return int(words[a]) > int(words[b]) or (int(words[a]) == int(words[b]) and a < b))
	return fit


static func which(kr: KeywordRules, pid: int, obj: GameObject, alts: Array, extra: Dictionary, out: Dictionary) -> int:
	if alts.size() == 1:
		return 0
	if extra.has("cost_alt"):
		return clampi(int(extra["cost_alt"]), 0, alts.size() - 1)
	var mana := -1
	for i in alts.size():
		var k := str((alts[i] as Dictionary).kind)
		if k == "mana" and mana < 0:
			mana = i
		elif k != "mana" and bool(extra.get("or_pay_alt", false)):
			return i
		elif k in FREE and payable(kr, pid, obj, alts[i], out):
			return i
	if mana >= 0:
		return mana
	for j in alts.size():
		if payable(kr, pid, obj, alts[j], out):
			return j
	return 0


## Whether there is enough for a cost, mana aside.
static func payable(kr: KeywordRules, pid: int, obj: GameObject, alt: Dictionary, out: Dictionary) -> bool:
	var kind := str(alt.kind)
	if kind == "mana":
		return true
	var n: Variant = alt.get("n", 1)
	if kind == "opp_gain":
		return true
	if kind == "evidence":
		return not kr._evidence(pid, obj.object_id, int(n)).is_empty()
	if kind == "energy":
		return kr.engine.state.players[pid].energy >= int(n)
	if kind == "life":
		return not kr.engine.cant_pay_with("life") and (str(n) == "X" or kr.engine.state.players[pid].can_pay(int(n)))
	if bool(alt.get("same_kind", false)):
		return not shared_kinds(kr, pid, pool(kr, pid, obj, alt, out)).is_empty()
	var have := pool(kr, pid, obj, alt, out).size()
	if kind == "strip":
		return have > 0
	if kind == "counter":
		return have > 0
	return have >= int(n) if n is int else (str(n) != "some" or have > 0)


## The cards that could pay a cost, the least valuable first.
static func pool(kr: KeywordRules, pid: int, obj: GameObject, alt: Dictionary, out: Dictionary) -> Array:
	var kind := str(alt.kind)
	var used := {}
	for key in ["sac_ids", "discard_ids", "exile_ids", "return_ids", "tap_ids"]:
		for u in out.get(key, []):
			used[int(u)] = true
	var ids: Array = []
	if kind in FROM_HAND or kind == "behold":
		ids.append_array(kr._zone_ids(EngineEnums.ZoneId.HAND, pid))
	if kind == "exile_gy":
		ids.append_array(kr._zone_ids(EngineEnums.ZoneId.GRAVEYARD, pid))
	elif kind == "choose":
		ids.append_array((kr._zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1) as Array).filter(func(id: Variant) -> bool: return kr._obj(int(id)) != null and kr._obj(int(id)).controller_id == pid))
		ids.append_array((kr._zone_ids(EngineEnums.ZoneId.EXILE, pid) as Array).filter(func(id: Variant) -> bool:
			return kr._obj(int(id)) != null and kr._obj(int(id)).owner_id == pid and kr._obj(int(id)).exile_cast == "warp"))
	elif kind == "process":
		for seat in kr.engine.state.players:
			if seat.player_id != pid:
				ids.append_array(kr._zone_ids(EngineEnums.ZoneId.EXILE, seat.player_id))
		return ids
	elif not (kind in FROM_HAND):
		for bid in kr._zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
			var bo := kr._obj(int(bid))
			if bo != null and bo.controller_id == pid and not (kind == "tap" and bo.tapped) and not (kind == "uncounter" and one_counter(bo) == "") \
					and not (kind == "sacrifice" and (not kr.engine.can_be_sacrificed(bo) or kr.engine.cant_pay_with("sacrifice", bo))):
				ids.append(int(bid))
	var q: Dictionary = alt.get("query", {})
	## ("the top three black cards of your graveyard": those three and no others)
	if bool(alt.get("top", false)):
		return ids.filter(func(id: Variant) -> bool: return int(id) != obj.object_id and Query._matches(kr._obj(int(id)), obj, q)).slice(0, int(alt.n)).filter(
			func(id: Variant) -> bool: return not used.has(int(id)))
	var fit: Array = []
	for id in ids:
		var o := kr._obj(int(id))
		if o == null or used.has(int(id)) or o.object_id == obj.object_id or kr._def(o) == null:
			continue
		## ("Enchanted permanent ... can't be beamed up.")
		if bool(alt.get("beam", false)) and kr.engine.has_keyword(o, "Can't be beamed up"):
			continue
		if q.is_empty() or Query._matches(o, obj, q):
			fit.append(int(id))
	fit.sort_custom(func(a, b) -> bool: return price(kr, int(a), kind) < price(kr, int(b), kind))
	## (each creature once for every counter it has, those that can spare them first)
	if kind == "strip":
		var spare: Array = []
		var last: Array = []
		for id in fit:
			var o := kr._obj(int(id))
			var held := int(o.counters.get(str(alt.name), 0)) if str(alt.name) != "*" else int(o.counters.values().reduce(func(a: int, b: Variant) -> int: return a + int(b), 0))
			for i in held:
				## (the last loyalty counter costs the planeswalker)
				if str(alt.name) == "loyalty":
					(spare if i < held - 1 else last).append(int(id))
					continue
				(spare if kr.engine.toughness_of(o) - (i + 1 if str(alt.name) == "+1/+1" else 0) > o.damage_marked else last).append(int(id))
		return spare + last
	return fit


## What giving up a card costs, for the automatic choice: tokens, then cheap permanents, lands late; the toughest creature for counters;
## a creature that makes no mana for tapping; a land that's tapped already for returning.
## The counter "remove a counter from a creature you control" takes: one that's bad for the creature first, a +1/+1 counter last. "" when it has none.
static func one_counter(o: GameObject) -> String:
	var names: Array = o.counters.keys().filter(func(k: Variant) -> bool: return int(o.counters[k]) > 0)
	names.sort_custom(func(a: Variant, b: Variant) -> bool: return _keep(str(a)) < _keep(str(b)))
	return str(names[0]) if not names.is_empty() else ""


static func _keep(counter: String) -> int:
	return {"-1/-1": 0, "stun": 0, "finality": 1, "+1/+1": 3}.get(counter, 2)


static func price(kr: KeywordRules, oid: int, kind: String) -> int:
	var o := kr._obj(oid)
	var v := kr._value_of(oid)
	if o == null or o.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return v
	if kind == "counter":
		return -kr.engine.toughness_of(o)
	if kind == "tap":
		return v + (50 if not kr._def(o).mana_abilities().is_empty() else 0)
	if kr._def(o).is_land():
		return 7 - (1 if o.tapped else 0)
	return 1 + maxi(0, kr.engine.power_of(o)) if o.is_token else v


## X as the caster named it, or the most that can be paid and that there are cards for (`cap`). 0 for a spell without {X} in its cost.
static func _x_of(kr: KeywordRules, pid: int, extra: Dictionary, base: ManaCost, out: Dictionary, cap: int) -> int:
	var x := int(extra.get("x", -1))
	if x < 0:
		x = 0
		if base.x > 0:
			var bare := base.duplicate_cost()
			var per := bare.x
			bare.x = 0
			x = mini(cap, kr.engine.max_x_for(pid, bare, per))
	out["x"] = x
	out["x_fixed"] = x
	return x


static func _plan_one(kr: KeywordRules, pid: int, obj: GameObject, alt: Dictionary, key: String, extra: Dictionary, base: ManaCost, out: Dictionary) -> void:
	var kind := str(alt.kind)
	var n: Variant = alt.get("n", 1)
	if kind == "mana":
		var times := maxi(0, int(extra.get("add_n", 1))) if bool(alt.get("times", false)) else 1
		## (kept apart too: a spell cast without paying its mana cost still pays this, CR 118.9d)
		var more: ManaCost = out.get("cost_mana", ManaCost.new())
		for _i in times:
			base.absorb(ManaCost.parse(str(alt.cost)))
			more.absorb(ManaCost.parse(str(alt.cost)))
		out["cost_mana"] = more
		out["cost_n"] = times
		return
	if kind == "energy":
		if kr.engine.state.players[pid].energy < int(out.get("energy", 0)) + int(n):
			kr._fail(out, "not enough energy to pay %d" % int(n))
			return
		out["energy"] = int(out.get("energy", 0)) + int(n)
		return
	if kind == "opp_gain":
		out["opp_gain"] = int(out.get("opp_gain", 0)) + int(n)
		return
	if kind == "evidence":
		## (nothing to collect when what it targets has no mana value)
		if str(n) == "TARGETS":
			n = kr.engine.aimed_worth()
			if int(n) <= 0:
				out["evidence"] = true
				return
		var ev: Array = kr._evidence(pid, obj.object_id, int(n))
		if ev.is_empty():
			kr._fail(out, "not enough mana value in your graveyard to collect evidence %d" % int(n))
			return
		out["exile_ids"] = (out.get("exile_ids", []) as Array) + ev
		out["cost_exiles"] = (out.get("cost_exiles", []) as Array) + ev
		out["evidence"] = true
		return
	if kind == "life":
		var amount := _x_of(kr, pid, extra, base, out, kr.engine.state.players[pid].life) if str(n) == "X" else int(n)
		if not kr.engine.state.players[pid].can_pay(int(out.get("life", 0)) + amount) or (amount > 0 and kr.engine.cant_pay_with("life")):
			kr._fail(out, "not enough life to pay %d" % amount)
			return
		out["life"] = int(out.get("life", 0)) + amount
		out["cost_n"] = amount
		return
	var have := pool(kr, pid, obj, alt, out)
	if bool(alt.get("same_kind", false)):
		var kinds := shared_kinds(kr, pid, have)
		var word := str(extra.get("cost_type", kinds[0] if not kinds.is_empty() else ""))
		have = have.filter(func(id: Variant) -> bool: return word != "" and Query._matches(kr._obj(int(id)), null, {"subtype": word}))
		out["cost_word"] = word
	var need := int(n) if n is int else 0
	match str(n):
		"X":
			## (not said: as many as can be spared)
			var bid := extra
			if alt.has("least") and not extra.has("x"):
				var walkers := {}
				for h in have:
					walkers[int(h)] = true
				bid = extra.merged({"x": maxi(int(alt.least), have.size() - walkers.size())}, true)
			need = _x_of(kr, pid, bid, base, out, have.size())
			if need < int(alt.get("least", 0)):
				kr._fail(out, "X can't be 0")
				return
			## ("blight 0" needs no creature)
			if kind == "counter" and need == 0:
				return
		"any":
			need = clampi(int(extra.get("add_n", 0)), 0, have.size())
		"some":
			need = maxi(1, int(extra.get("add_n", 1)))
		"all":
			need = have.size()
		"half":
			need = ceili(have.size() / 2.0)
	var counters := need
	if kind == "counter":
		need = 1
	if have.size() < need:
		kr._fail(out, "it also costs: %s" % str(alt.text))
		return
	var ids: Array = []
	if bool(alt.get("random", false)):
		kr.engine.state.rng.shuffle(have)
		ids = have.slice(0, need)
	else:
		ids = kr.choose_for(out, extra, key, have, need, verb(alt))
	if bool(alt.get("sets_x", false)) and not ids.is_empty():
		out["x"] = kr._def(kr._obj(int(ids[0]))).cmc
		out["x_fixed"] = out["x"]
	match kind:
		"sacrifice":
			out["sac_ids"] = (out.get("sac_ids", []) as Array) + ids
		"discard":
			out["discard_ids"] = (out.get("discard_ids", []) as Array) + ids
		"exile", "exile_gy", "exile_hand":
			out["exile_ids"] = (out.get("exile_ids", []) as Array) + ids
			out["cost_exiles"] = (out.get("cost_exiles", []) as Array) + ids
		"return":
			out["return_ids"] = (out.get("return_ids", []) as Array) + ids
		"tap":
			out["tap_ids"] = (out.get("tap_ids", []) as Array) + ids
		"counter":
			out["counter_ids"] = (out.get("counter_ids", []) as Array) + [[ids[0], counters]]
		"uncounter":
			out["uncounter_ids"] = (out.get("uncounter_ids", []) as Array) + ids
		"strip":
			out["strip_ids"] = (out.get("strip_ids", []) as Array) + ids.map(func(i: Variant) -> Array: return [int(i), str(alt.name)])
		"process":
			out["process_ids"] = (out.get("process_ids", []) as Array) + ids
		"behold":
			if bool(alt.get("exile", false)):
				out["exile_ids"] = (out.get("exile_ids", []) as Array) + ids
				out["cost_exiles"] = (out.get("cost_exiles", []) as Array) + ids
	out["cost_kind"] = kind
	out["cost_n"] = int(out.get("cost_n", 0)) + ids.size()
	out["cost_ids"] = (out.get("cost_ids", []) as Array) + ids


## "sacrifice" / "put a counter on" ...: how the pick screen says what happens to the card.
static func verb(alt: Dictionary) -> String:
	if str(alt.kind) == "behold":
		return "behold and exile" if bool(alt.get("exile", false)) else "behold"
	if str(alt.kind) == "choose":
		return "choose"
	return str({"sacrifice": "sacrifice", "discard": "discard", "exile": "exile", "exile_gy": "exile", "exile_hand": "exile", "return": "return to your hand",
		"tap": "tap", "reveal": "reveal", "process": "put into its owner's graveyard", "counter": "put the -1/-1 counters on", "uncounter": "remove a counter from"}.get(str(alt.kind), "use"))


## What the bot adds to a plain cast: it shows a card when that's all the cost is, and gives up a few cards from its graveyard (else at
## most two of anything, no life beyond 3) for a cost that says X.
static func bot_extra(kr: KeywordRules, pid: int, obj: GameObject) -> Dictionary:
	var d := kr._def(obj)
	if d == null or not d.kw().has("add_cost"):
		return {}
	var spec: Dictionary = d.kw().add_cost
	var out := {}
	for alts in spec["parts"]:
		var alt: Dictionary = alts[0]
		if bool(spec.get("may", false)) and str(alt.kind) in FREE and not bool(alt.get("exile", false)) and payable(kr, pid, obj, alt, {}):
			out["add"] = true
		elif str(alt.get("n", 1)) == "X" and not d.mana_cost.contains("{X}"):
			var most := kr.engine.state.players[pid].life / 4 if str(alt.kind) == "life" else pool(kr, pid, obj, alt, {}).size()
			out["x"] = mini(most, 6 if str(alt.kind) == "exile_gy" else (3 if str(alt.kind) == "life" else 2))
	return out


# --- Ways to cast ----------------------------------------------------------------------------------------

const DOING := {"sacrifice": "sacrificing", "discard": "discarding", "pay": "paying", "exile": "exiling", "return": "returning", "tap": "tapping", "reveal": "revealing",
	"behold": "beholding", "blight": "blighting", "put": "putting", "choose": "choosing"}


## "sacrifice a creature" -> "sacrificing a creature", with a number for "any number of" / "one or more" / "X".
static func _doing(alt: Dictionary, n: int = -1) -> String:
	var t := str(alt.text)
	if n >= 0:
		if bool(alt.get("times", false)):
			return "paying %s %s" % [str(alt.cost), "once" if n == 1 else "%d times" % n]
		t = RegEx.create_from_string("\\b(any number of|one or more|x)\\b").sub(t, str(n))
	var first := t.get_slice(" ", 0)
	return str(DOING.get(first, first)) + t.substr(first.length())


## The cast options a printed additional cost adds: [{label, detail, extra}]. The plain "Cast" pays the default (see which()) and leaves
## an optional cost unpaid.
## How many symbols of that color a mana cost has (a hybrid symbol is one of each of its colors, CR 107.4e).
static func pips(cost: String, hue: String) -> int:
	return RegEx.create_from_string("\\{([^}]+)\\}").search_all(cost).filter(func(m: RegExMatch) -> bool: return m.get_string(1).split("/").has(hue)).size()


## "you may pay {1}{R} and/or {1}{G} any number of times": every way there's mana and a target for ("destroy another target artifact" for each).
static func _apart(kr: KeywordRules, pid: int, obj: GameObject, spec: Dictionary) -> Array:
	var out: Array = []
	var a: Dictionary = spec["parts"][0][0]
	var b: Dictionary = spec["parts"][1][0]
	var def := kr._def(obj)
	var spell: Ability = def.spell_ability() if def != null else null
	var most := 6
	if spell != null and not spell.targets.is_empty() and kr.engine.targeting != null:
		most = clampi(kr.engine.targeting.legal_ids(kr.engine, spell.targets[0], obj.object_id).size() - 1, 0, 6)
	for n in range(1, most + 1):
		for i in range(n, -1, -1):
			var cost := ManaCost.parse(def.mana_cost)
			for _j in i:
				cost.absorb(ManaCost.parse(str(a.cost)))
			for _k in n - i:
				cost.absorb(ManaCost.parse(str(b.cost)))
			if not kr.engine.can_afford(pid, cost):
				continue
			var said: Array = []
			for pair in [[str(a.cost), i], [str(b.cost), n - i]]:
				if int(pair[1]) > 0:
					said.append("%s %s" % [pair[0], "once" if int(pair[1]) == 1 else "%d times" % int(pair[1])])
			out.append(kr._opt("Cast, paying %s" % " and ".join(PackedStringArray(said)), "An additional cost", {"add": true, "add_ns": [i, n - i]}))
	return out


static func options(kr: KeywordRules, pid: int, obj: GameObject, spec: Dictionary, has_x: bool) -> Array:
	var out: Array = []
	var may := bool(spec.get("may", false))
	if bool(spec.get("apart", false)):
		return _apart(kr, pid, obj, spec)
	for pi in (spec["parts"] as Array).size():
		var alts: Array = spec["parts"][pi]
		var plain := which(kr, pid, obj, alts, {}, {})
		for i in alts.size():
			var alt: Dictionary = alts[i]
			if not payable(kr, pid, obj, alt, {}):
				continue
			var ex := {}
			if may:
				ex["add"] = true
			if bool(alt.get("same_kind", false)):
				for word in shared_kinds(kr, pid, pool(kr, pid, obj, alt, {})).slice(0, 12):
					out.append(kr._opt("Cast, beholding two creatures of the type %s" % str(word), "An optional additional cost", {"add": true, "cost_type": word}))
				continue
			if alts.size() > 1:
				ex["cost_alt"] = i
			var n: Variant = alt.get("n", 1)
			var counted := bool(alt.get("times", false)) or str(n) in ["any", "some"]
			if counted or (str(n) == "X" and not has_x):
				var most := 10
				if str(alt.kind) == "life":
					most = mini(15, kr.engine.state.players[pid].life - 1)
				elif str(alt.kind) != "mana":
					most = mini(15, pool(kr, pid, obj, alt, {}).size())
				for k in range(1, most + 1):
					var kx := ex.duplicate()
					kx["add_n" if counted else "x"] = k
					if str(n) == "X":
						out.append(kr._opt("Cast with X = %d" % k, _doing(alt, k), kx))
					elif not (str(n) == "some" and k == 1 and not may):
						out.append(kr._opt("Cast, %s" % _doing(alt, k), "An additional cost", kx))
			elif may:
				out.append(kr._opt("Cast, %s" % _doing(alt), "An optional additional cost", ex))
			elif i != plain:
				out.append(kr._opt("Cast, %s" % _doing(alt), "Instead of %s" % _doing(alts[plain]), ex))
	return out
