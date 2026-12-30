extends RefCounted
## Reads "its mana value", "that creature's power", "that spell's mana value", "~'s toughness" and "the discarded card's mana value" in what an
## ability does: as an amount ("you gain life equal to that creature's mana value"), as a comparison ("with lesser power", "with equal or lesser
## mana value") and as a condition ("If its mana value was 3 or less, ..."). OracleIr asks here when its own readers have no answer.
## The amounts are AbilityExecutor._value expressions: TARGET_*, TRIGGER_*, SELF_*, SPELL_MV, MOVED_STAT and TALLY.
## No class_name: preload it (StatWords).

const STAT := "(power|toughness|mana value)"
const THING := "creature|permanent|artifact|land|enchantment|planeswalker|token|vehicle|equipment|aura"
const OWNER := "(its|~'s|that (?:" + THING + "|card|spell)'s|the (?:discarded|milled|exiled|returned|chosen) card's)"


static var stat_or: bool = false


static func _m(pattern: String, s: String) -> RegExMatch:
	return OracleIr._match(pattern, s)


static func _word(stat: String) -> String:
	return "MV" if stat == "mana value" else stat.to_upper()


static func _target(slot: int, stat: String) -> Dictionary:
	return {"expr": "TARGET_" + _word(stat), "target": slot}


## Counts the amounts found here (a sentence whose amount came from here may still be one an older reader knows whole).
static var found: int = 0


## The amount an "OWNER's STAT" stands for here, null when it isn't plain whose it is.
static func amount(r: OracleIr, phrase: String) -> Variant:
	var ahead := _m("^the number of (?:players|opponents) who control (?:at least (\\w+) )?more (lands|creatures) than you$", phrase)
	if ahead != null:
		return {"expr": "PLAYERS_MORE", "query": {"type": ahead.get_string(2).to_lower().trim_suffix("s")}, "by": OracleIr._num(ahead.get_string(1)) if ahead.get_string(1) != "" else 1}
	if r.stat_depth <= 0:
		return null
	var m := _m("^" + OWNER + " " + STAT + "$", phrase)
	if m == null:
		return null
	var much: Variant = _of(r, m.get_string(1).to_lower(), m.get_string(2).to_lower())
	if much != null:
		found += 1
	return much


## Amounts about a target that is a player: a sentence misread (OracleIr._read_effects turns the whole text down).
static func nonsense(v: Variant, targets: Array) -> bool:
	if v is Array:
		return (v as Array).any(func(one: Variant) -> bool: return nonsense(one, targets))
	if not (v is Dictionary):
		return false
	var d: Dictionary = v
	if str(d.get("expr", "")) in ["TARGET_MV", "TARGET_POWER", "TARGET_TOUGHNESS"]:
		var slot := int(d.get("target", 0))
		return slot >= targets.size() or str((targets[slot] as Dictionary).get("kind", "")) == "PLAYER"
	for k in d:
		if str(k) != "ability" and nonsense(d[k], targets):
			return true
	return false


static func _of(r: OracleIr, owner: String, stat: String) -> Variant:
	var last: Dictionary = r._effects[-1] if not r._effects.is_empty() else {}
	var kind := str(last.get("kind", ""))
	if owner == "~'s":
		return null if r._is_spell else {"expr": "SELF_" + _word(stat)}
	if owner.begins_with("the "):
		var verb := owner.get_slice(" ", 1)
		return _done(r, verb, stat) if verb in ["discarded", "milled", "returned"] else null
	var spell := r._last_slot(range(r._targets.size()), ["SPELL_ON_STACK"])
	if owner == "that spell's":
		if stat != "mana value":
			return null
		if spell >= 0:
			return _target(spell, stat)
		return {"expr": "SPELL_MV"} if r._spell_trigger else null
	## ("When you discard a card this way, target player mills cards equal to its mana value")
	if owner in ["that card's", "its"] and (kind in ["DISCARD", "DISCARD_CHOSEN", "MILL"] or (r._effects.is_empty() and not OracleIr.MoreWords.outer.is_empty())):
		var n: Variant = (last.get("params", {}) as Dictionary).get("n", 1)
		if kind != "" and str(n) != "1":
			return null
		return _done(r, "milled" if kind == "MILL" else ("discarded" if kind != "" else ""), stat)
	var yard := r._last_slot(range(r._targets.size()), ["CARD_IN_ZONE"])
	var there := r._last_slot(range(r._targets.size()), ["PERMANENT"])
	## ("exile the top card of your library. Target opponent loses life equal to its mana value")
	if owner in ["that card's", "its"] and r._exiled_at() >= 0 and r._exiled_at() == r._effects.size() - 1:
		## (a permanent that was exiled: as it was on the battlefield, CR 608.2h)
		var gone := int((last.get("params", {}) as Dictionary).get("target", -1))
		if gone >= 0 and gone < r._targets.size() and str((r._targets[gone] as Dictionary).get("kind", "")) == "PERMANENT" and not _many(r, gone):
			return _target(gone, stat)
		return r._amount_phrase_in("that card's " + stat)
	if owner == "that card's":
		if yard >= 0 and not _many(r, yard):
			return _target(yard, stat)
		if not r._is_spell and not r._no_event and r._other_it and r._targets.is_empty() and str(r._event_on) in ["CARD_TO_GY_ANY", "CARD_TO_GRAVEYARD", "DISCARDED", "LEAVES_GRAVEYARD"]:
			return {"expr": "TRIGGER_" + _word(stat)}
		return null
	## ("sacrifice it. If you do, you gain life equal to its toughness": as it was then)
	var lp: Dictionary = last.get("params", {})
	if owner != "~'s" and kind == "SACRIFICE" and (lp.has("target") or bool(lp.get("self", false)) or bool(lp.get("trigger_object", false))):
		## ("When a creature enters, sacrifice ~ and create X ... tokens, where X is that creature's mana value": the one that entered)
		if bool(lp.get("self", false)) and r._other_it:
			return {"expr": "TRIGGER_" + _word(stat)} if owner != "its" else null
		return {"expr": "SACRIFICED_" + _word(stat)}
	if r._just_put_one():
		return {"expr": "MOVED_STAT", "stat": stat} if yard < 0 or (yard > there and stat != "mana value") else (_target(yard, stat) if yard > there else null)
	var ref: Dictionary = r._it_ref()
	if ref.has("moved"):
		return {"expr": "MOVED_STAT", "stat": stat} if yard >= 0 and not _many(r, yard) else null
	## ("reveal the top card of your library ... its mana value": that card's)
	if owner == "its" and not ref.has("target") and not _still_it(r):
		return null
	if ref.has("target"):
		return _target(int(ref["target"]), stat) if not _many(r, int(ref["target"])) and yard < 0 else null
	if ref.has("trigger_object"):
		if r._spell_trigger:
			return {"expr": "SPELL_MV"} if owner == "its" and stat == "mana value" else null
		return {"expr": "TRIGGER_" + _word(stat)}
	if owner == "its":
		if spell >= 0 and stat == "mana value":
			return _target(spell, stat)
		if yard >= 0 and not _many(r, yard):
			return _target(yard, stat)
		if r._spell_trigger:
			return {"expr": "SPELL_MV"} if stat == "mana value" and r._effects.is_empty() else null
		if ref.has("self") and r._self_it and not r._is_spell:
			return {"expr": "SELF_" + _word(stat)}
	return null


## Is "it" still what the ability is about, or did an effect since bring another card into it?
static func _still_it(r: OracleIr) -> bool:
	return r._effects.all(func(fx: Dictionary) -> bool:
		var p: Dictionary = fx["params"]
		return str(fx["kind"]) in ["MAY", "PAY_OPTIONAL", "PICK_OBJECT", "GAIN_LIFE", "LOSE_LIFE", "DEAL_DAMAGE", "SCRY", "PROLIFERATE", "ADD_MANA"] \
			or bool(p.get("self", false)) or bool(p.get("trigger_object", false)) or bool(p.get("attached", false)))


## Can this target slot hold more than one thing?
static func _many(r: OracleIr, slot: int) -> bool:
	var t: Dictionary = r._targets[slot]
	return bool(t.get("any_number", false)) or str(t.get("count", 1)) != "1" or r._targets.filter(func(o: Dictionary) -> bool: return str(o.get("kind", "")) == str(t.get("kind", ""))).size() > 1


## What the effects before this did something to ("that card's mana value" after a discard).
static func _done(r: OracleIr, verb: String, stat: String) -> Variant:
	var key := OracleIr.MoreWords.tally_key(r, verb)
	return {"expr": "TALLY", "key": key, "stat": stat} if key != "" else null


## "..., where X is its mana value", "you lose life equal to that creature's mana value", "put a number of time counters on it equal to its mana
## value" -> [the sentence with X, amount]; [] when it's none of these.
static func rewrite(r: OracleIr, s: String) -> Array:
	if r.stat_depth <= 0 or _m("\\b(?:power|toughness|mana value)\\b", s) == null or _m("^(?:when|whenever|if|until) ", s) != null:
		return []
	var tail := OWNER + " " + STAT
	var m := _m("^(.+), where x is " + tail + "$", s)
	if m != null:
		return _with(m.get_string(1), _for(r, m.get_string(1), m.get_string(2).to_lower(), m.get_string(3).to_lower()))
	m = _m("^((?:.+ )?(?:gains?|loses?)) life equal to " + tail + "$", s)
	if m != null:
		return _with(_you(m.get_string(1)) + " x life", _for(r, "", m.get_string(2).to_lower(), m.get_string(3).to_lower()))
	m = _m("^((?:.+ )?(?:draws?|mills?|discards?)) cards equal to " + tail + "$", s)
	if m != null:
		return _with(_you(m.get_string(1)) + " x cards", _for(r, "", m.get_string(2).to_lower(), m.get_string(3).to_lower()))
	m = _m("^(~|it) deals damage to (.+) equal to " + tail + "$", s)
	if m != null and (m.get_string(1) == "~" or r._it_ref().has("self")):
		return _with("~ deals x damage to " + m.get_string(2), _for(r, m.get_string(2), m.get_string(3).to_lower(), m.get_string(4).to_lower()))
	m = _m("^put (?:a number of|that many) (.+?) counters on (.+) equal to " + tail + "$", s)
	if m != null:
		return _with("put x %s counters on %s" % [m.get_string(1), m.get_string(2)], _for(r, m.get_string(2), m.get_string(3).to_lower(), m.get_string(4).to_lower()))
	m = _m("^put a number of (.+?) counters equal to " + tail + " on (.+)$", s)
	if m != null:
		return _with("put x %s counters on %s" % [m.get_string(1), m.get_string(4)], _for(r, "", m.get_string(2).to_lower(), m.get_string(3).to_lower()))
	m = _m("^create a number of (.+?) equal to " + tail + "$", s)
	if m != null:
		return _with("create x " + m.get_string(1), _for(r, "", m.get_string(2).to_lower(), m.get_string(3).to_lower()))
	m = _m("^(?:you )?get an amount of \\{e\\} +equal to " + tail + "$", s)
	if m != null:
		return _with("you get x {e}", _for(r, "", m.get_string(1).to_lower(), m.get_string(2).to_lower()))
	return []


static func _you(head: String) -> String:
	return head if head.contains(" ") else "you " + head


static func _with(sentence: String, much: Variant) -> Array:
	return [sentence, much] if much is Dictionary else []


## "Target creature gets +0/+X until end of turn, where X is its mana value", "Put X +0/+1 counters on target creature, where X is that creature's
## mana value": the target this very sentence names.
static func _for(r: OracleIr, before: String, owner: String, stat: String) -> Variant:
	const NOUNS := "(?:[a-z+/-]+ )*?(?:creature|permanent|artifact|land|enchantment|planeswalker|vehicle)\\b"
	var aims := RegEx.create_from_string("(?i)\\btarget\\b").search_all(before).size()
	if aims > 0 and _m("\\btarget " + NOUNS, before) != null and owner != "~'s" and not owner.contains("card") and not owner.contains("spell"):
		if aims > 1 or before.to_lower().contains("up to") or (owner == "its" and _m("^(?:another )?target ", before) == null):
			return null
		return _target(r._targets.size(), stat)
	return _of(r, owner, stat)


## "with lesser power", "with equal or lesser mana value": compared with the creature or spell this ability is about.
static func compared(r: OracleIr, s: String) -> String:
	if r.stat_depth <= 0:
		return s
	var m := _m("^(.*?) with (equal or )?(lesser|greater) " + STAT + "\\b(?! than)(.*)$", s)
	if m == null or m.get_string(1).to_lower().contains("blocked") or m.get_string(1).to_lower().contains("block "):
		return s
	var stat := m.get_string(4).to_lower()
	var much: Variant = null
	if r._is_spell or r._no_event:
		return s
	if r._spell_trigger:
		much = {"expr": "SPELL_MV"} if stat == "mana value" else null
	elif r._other_it:
		much = {"expr": "TRIGGER_" + _word(stat)}
	elif r._self_it:
		much = {"expr": "SELF_" + _word(stat)}
	if much == null:
		return s
	if m.get_string(2) == "":
		much["add"] = -1 if m.get_string(3).to_lower() == "lesser" else 1
	return "%s with %s %d or %s%s" % [m.get_string(1), stat, r._limit_number(much), "less" if m.get_string(3).to_lower() == "lesser" else "greater", m.get_string(5)]


## "its mana value was 3 or less", "that creature's power is less than or equal to the number of Islands you control" -> {"done": amount, "min", "max"}
## (AbilityExecutor._cond_holds: only for what an ability does); {} when it isn't about such a number.
static func cond(r: OracleIr, text: String) -> Dictionary:
	if r.stat_depth <= 0:
		return {}
	var m := _m("^" + OWNER + " " + STAT + " (?:is|was) (\\d+)( or less| or greater)?$", text)
	if m != null:
		var much: Variant = _of(r, m.get_string(1).to_lower(), m.get_string(2).to_lower())
		if not (much is Dictionary):
			return {}
		var n := int(m.get_string(3))
		match m.get_string(4).strip_edges().to_lower():
			"or less":
				return _at_most(much, n)
			"or greater":
				return {"done": much, "min": n}
		return {"done": much, "min": n, "max": n}
	## "the amount of mana spent to cast that spell was less than its mana value" / "... is greater than ~'s power"
	m = _m("^the amount of mana spent to cast (it|that spell|~) (?:is|was) (less than or equal to|greater than or equal to|less than|greater than|equal to) (.+)$", text)
	if m != null:
		var paid := {"expr": "MANA_SPENT"}
		var cost := {"expr": "SELF_MV"}
		if m.get_string(1) != "~":
			var at_spell := r._last_slot(range(r._targets.size()), ["SPELL_ON_STACK"])
			if at_spell >= 0:
				paid = {"expr": "TARGET_SPENT", "target": at_spell}
				cost = {"expr": "TARGET_MV", "target": at_spell}
			elif r._spell_trigger:
				paid = {"expr": "SPELL_MANA_SPENT"}
				cost = {"expr": "SPELL_MV"}
			else:
				return {}
		elif m.get_string(3).to_lower() == "its mana value":
			return {}
		var against: Variant = cost if m.get_string(3).to_lower() == "its mana value" else r._amount_phrase(m.get_string(3))
		return _compare(paid, m.get_string(2).to_lower(), against) if against is Dictionary and OracleIr.words_known(against) else {}
	m = _m("^" + OWNER + " " + STAT + " (?:is|was) (less than or equal to|greater than or equal to|less than|greater than|equal to) (.+)$", text)
	if m == null or (m.get_string(4).contains(" or ") and _m("^" + OWNER + " " + STAT + " (?:is|was) .+? or (?:its|that|~'s) .+$", text) != null):
		## "its power is greater than ~'s power or its toughness is greater than ~'s toughness"
		var at := text.find(" or its ")
		if at < 0 or stat_or:
			return {}
		stat_or = true
		var one := cond(r, text.substr(0, at))
		var other := cond(r, text.substr(at + 4))
		stat_or = false
		return {"some": [one, other]} if not one.is_empty() and not other.is_empty() else {}
	var left: Variant = _of(r, m.get_string(1).to_lower(), m.get_string(2).to_lower())
	var right: Variant = r._amount_phrase("~'s " + m.get_string(2).to_lower() if m.get_string(4) == "~'s" else m.get_string(4))
	if not (left is Dictionary) or not (right is Dictionary) or not OracleIr.words_known(right):
		return {}
	return _compare(left, m.get_string(3).to_lower(), right)


## ("If that card's mana value is 1 or less": not when there was no card at all)
static func _at_most(much: Dictionary, most: Variant) -> Dictionary:
	var cond := {"done": much, "min": -1000000, "max": most}
	if str(much.get("expr", "")) != "TALLY" or not much.has("stat"):
		return cond
	return {"every": [{"done": {"expr": "TALLY", "key": much["key"]}, "min": 1}, cond]}


## "A is less than B" as a condition AbilityExecutor._cond_holds checks.
static func _compare(left: Dictionary, how: String, right: Dictionary) -> Dictionary:
	match how:
		"less than or equal to":
			return _at_most(left, right)
		"greater than or equal to":
			return {"done": left, "min": right}
		"less than":
			(right as Dictionary)["add"] = int((right as Dictionary).get("add", 0)) - 1
			return _at_most(left, right)
		"greater than":
			(right as Dictionary)["add"] = int((right as Dictionary).get("add", 0)) + 1
			return {"done": left, "min": right}
	return {"done": left, "min": right, "max": (right as Dictionary).duplicate(true)}


# --- Whole sentences (after every other reader) -------------------------------------------------------

## Creatures that deal damage themselves, doubling, "base power becomes ...", life and cards for the same number. True when `s` was one of them.
static func sentence(r: OracleIr, s: String) -> bool:
	var e_was := r._effects.size()
	var t_was := r._targets.size()
	if _sentence(r, s):
		return true
	r._effects.resize(e_was)
	r._targets.resize(t_was)
	return false


static func _sentence(r: OracleIr, s: String) -> bool:
	if s.contains("\""):
		return false
	## "..., where X is ~'s toughness"
	if r._x_override == null and _m(", where x is ", s) != null:
		var rw: Array = r._rewrite_amount(s)
		if rw.is_empty():
			rw = rewrite(r, s)
		if rw.is_empty():
			return false
		if rw[1] is Dictionary:
			r._x_count += 1
			(rw[1] as Dictionary)["memo"] = "x%d" % r._x_count
		var t0 := r._targets.size()
		var from := r._effects.size()
		r._x_override = rw[1]
		var read := sentence(r, str(rw[0])) and r._settle_limits(t0, from)
		r._x_override = null
		if read and rw[1] is Dictionary:
			r._x_last = (rw[1] as Dictionary).duplicate(true)
		return read
	## "you may have it deal damage equal to its power to target creature"
	var may := _m("^you may (have .+)$", s)
	if may != null:
		var e0 := r._effects.size()
		if not sentence(r, may.get_string(1)):
			return false
		r._wrap_may(e0, may.get_string(1))
		return true
	var t := _plain(s)
	var lead := _m("^until end of turn, (.+)$", t)
	if lead != null:
		t = lead.get_string(1) + " until end of turn"
	return _bites(r, t) or _doubles(r, t) or _becomes(r, t) or _both(r, t) or _group(r, t) or _pair(r, t) or (t != s and lead == null and r._clause_in(t))


## "~ and another target creature each get +1/+0 until end of turn": the same said about both.
static func _pair(r: OracleIr, s: String) -> bool:
	var m := _m("^(~|enchanted creature|equipped creature|(?:up to one )?target [a-z ]+?) and ((?:another |up to one other |each other |other )[a-z ,'~-]+?)(?: each| both)? (get|gain) (.+ until end of turn)$", s)
	if m == null or _m("\\b(?:it|them|their|its|choice)\\b", m.get_string(2) + " " + m.get_string(4)) != null:
		return false
	var verb := m.get_string(3)
	var many := _m("^other ", m.get_string(2)) != null
	var said := RegEx.create_from_string("(?i) and (get|gain) ")
	var one := said.sub(m.get_string(4), " and $1s ", true)
	return r._clause("%s %ss %s" % [m.get_string(1), verb, one]) and r._clause("%s %s %s" % [m.get_string(2), verb if many else verb + "s", m.get_string(4) if many else one])


## "each other Hero you control gets +X/+X until end of turn", "other creatures you control gain trample and get +X/+X until end of turn"
static func _group(r: OracleIr, s: String) -> bool:
	var m := _m("^(each .+?|(?:up to one )?(?:other |another )?target .+?|(?:other |attacking |all )?[a-z -]*creatures(?: you control)?|(?:other )?[a-z]+ you control) ((?:gets?|gains?|has|have) .+) until end of turn$", s)
	if m == null:
		return false
	var ref := who(r, m.get_string(1))
	if ref.is_empty() and m.get_string(1).ends_with(" you control"):
		var q: Dictionary = r._event_subject(m.get_string(1), false)
		ref = {"each": q} if not q.is_empty() and OracleIr.words_known(q) else {}
	if not ref.has("each") and not ref.has("target"):
		return false
	var p := {"power": 0, "toughness": 0, "keywords": [], "duration": "END_OF_TURN"}
	var cut := RegEx.create_from_string("(?i)(?:,? and |, )(?=(?:gains?|gets?|has|have) )").sub(m.get_string(2), "|", true)
	for part in cut.split("|"):
		var gm := _m("^gets? ([+-])(\\d+|x)/([+-])(\\d+|x)$", str(part))
		if gm != null:
			for k in [["power", 1], ["toughness", 3]]:
				var n: Variant = r._amt(gm.get_string(int(k[1]) + 1).to_lower())
				if gm.get_string(int(k[1])) == "-":
					if n is Dictionary:
						n = (n as Dictionary).duplicate(true)
						n["mult"] = -int((n as Dictionary).get("mult", 1))
						n["add"] = -int((n as Dictionary).get("add", 0))
					else:
						n = -int(n)
				p[k[0]] = n
			continue
		gm = _m("^(?:gains?|has|have) (.+)$", str(part))
		if gm == null:
			return false
		var kws: Array = r._keywords(gm.get_string(1).to_lower())
		if kws.is_empty():
			return false
		(p["keywords"] as Array).append_array(kws)
	r._effects.append({"kind": "PUMP", "params": p.merged(ref)})
	return true


## "have it deal ..." (after "you may") -> "it deals ..."
static func _plain(s: String) -> String:
	var m := _m("^have (.+?) (deal|become|get|gain|lose|fight) (.+)$", s)
	if m == null:
		return s
	var who := m.get_string(1)
	var verb := m.get_string(2)
	var many := _m("^(?:the )?base power|'s base power and toughness$|\\b(?:creatures|permanents)\\b|^(?:other|those|your|that player|target player|target opponent|you)\\b", who) != null
	return "%s %s %s" % [who, verb if many else verb + "s", m.get_string(3)]


## Whom a sentence is about, as effect params: {self} / {target: n} / {trigger_object} / {attached} / {each: query}; {} when it isn't plain. A
## "target ..." is chosen here.
static func who(r: OracleIr, text: String) -> Dictionary:
	var t := text.strip_edges()
	var low := t.to_lower()
	if low == "~":
		return {} if r._is_spell else {"self": true}
	if low in ["it", "he", "she", "that creature", "that permanent", "that token", "that vehicle", "that land"]:
		var ref: Dictionary = r._it_ref()
		if ref.has("target") and _many(r, int(ref["target"])):
			return {}
		if ref.has("self") and (low.begins_with("that") or not r._self_it):
			return {}
		return ref
	if low in ["enchanted creature", "equipped creature", "enchanted permanent"]:
		return {} if r._is_spell else {"attached": true}
	if _m("^(?:up to one )?(?:another |other )?target ", low) != null:
		var slot := r._target(t)
		return {"target": slot} if slot >= 0 and str((r._targets[slot] as Dictionary).get("kind", "")) == "PERMANENT" else {}
	if low.begins_with("each ") or _m("^(?:other |attacking |all )?[a-z -]*creatures\\b", low) != null:
		var q: Dictionary = r._event_subject(t.trim_prefix("each ").trim_prefix("Each ").trim_prefix("all "), false)
		return {"each": q} if not q.is_empty() and OracleIr.words_known(q) else {}
	return {}


static func _bites(r: OracleIr, s: String) -> bool:
	const VERB := "(?:each )?deals?"
	var by_text := ""
	var to_text := ""
	var p := {"stat": "power"}
	var m := _m("^(.+?) " + VERB + " damage equal to (twice )?(?:its|their) (power|toughness)(?: plus (\\d+))? to (.+)$", s)
	if m != null:
		to_text = m.get_string(5)
		p["add"] = int(m.get_string(4))
	else:
		m = _m("^(.+?) " + VERB + " damage to (.+) equal to (twice )?(?:its|their) (power|toughness)$", s)
		if m != null:
			to_text = m.get_string(2)
	if m != null:
		by_text = m.get_string(1)
		var twice := m.get_string(2) if m.get_string(2).to_lower().begins_with("twice") else m.get_string(3)
		p["mult"] = 2 if twice.to_lower().begins_with("twice") else 1
		p["stat"] = "toughness" if m.get_string(3) == "toughness" or m.get_string(4) == "toughness" else "power"
	else:
		## "that creature deals 3 damage to you", "each other Bird you control deals 1 damage to ..."
		m = _m("^(.+?) " + VERB + " (\\d+|x) damage to (.+)$", s)
		if m == null or m.get_string(1).to_lower() in ["~", "it", "he", "she"]:
			return false
		by_text = m.get_string(1)
		to_text = m.get_string(3)
		p["n"] = r._amt(m.get_string(2).to_lower())
		## ("deals X damage to any other target and X damage to itself")
		to_text = to_text.replace(" and %s damage to " % m.get_string(2), " and ")
		## (its own power, taken for ~'s by an earlier reader)
		if p["n"] is Dictionary and str((p["n"] as Dictionary).get("expr", "")).begins_with("SELF_") and by_text != "~":
			return false
	if by_text.ends_with(" each"):
		by_text = by_text.trim_suffix(" each")
	var t0 := r._targets.size()
	var ref := {"dealer": true}
	var by := who(r, by_text)
	if by.is_empty():
		return false
	ref = by
	var to: Array = []
	for piece in _list(to_text):
		var one := _struck(r, str(piece), ref)
		if one.is_empty():
			r._targets.resize(t0)
			return false
		to.append(one)
	for k in ["mult", "add"]:
		if int(p.get(k, 0)) == (1 if k == "mult" else 0):
			p.erase(k)
	if p.has("n"):
		p.erase("stat")
	p["by"] = by
	p["to"] = to
	r._effects.append({"kind": "BITE", "params": p})
	return true


static func _list(text: String) -> Array:
	var m := _m("^(you|~|itself|its controller|each opponent) and (.+)$", text)
	if m != null:
		return [m.get_string(1), m.get_string(2)]
	m = _m("^(.+) and (each opponent|each player|its controller|you|~|itself)$", text)
	return [text] if m == null else [m.get_string(1), m.get_string(2)]


static func _struck(r: OracleIr, text: String, by: Dictionary) -> Dictionary:
	var low := text.strip_edges().to_lower()
	match low:
		"itself", "himself", "herself":
			return {"itself": true}
		"its controller", "their controller", "their controllers":
			return {"its_controller": true}
		"its owner":
			return {"its_owner": true}
		"you":
			return {"who": "CONTROLLER"}
		"each opponent":
			return {"who": "EACH_OPPONENT"}
		"each player":
			return {"who": "EACH_PLAYER"}
		"defending player", "the player it's attacking":
			return {"who": "DEFENDER"} if r._event_on in ["ATTACKS", "BECOMES_BLOCKED", "ATTACKS_UNBLOCKED", "YOU_ATTACK", "ENLISTS"] else {}
		"that player":
			return {"who": r._that_player_who()} if r._player_event or r._damaged_player else {}
		"~":
			return {} if by.has("self") or r._is_spell else {"self": true}
		"that creature", "that permanent":
			var ref: Dictionary = r._it_ref()
			return ref if by.has("self") and (ref.has("trigger_object") or (ref.has("target") and not _many(r, int(ref["target"])))) else {}
	if low.begins_with("each "):
		var q: Dictionary = r._event_subject(low.trim_prefix("each "), false)
		return {"each": q} if not q.is_empty() and OracleIr.words_known(q) else {}
	if low.contains("target"):
		if by.has("self"):
			text = text.trim_suffix(" by it") + " by ~" if text.ends_with(" by it") else text
		var slot := r._target("any target" if low == "any other target" else text)
		return {"target": slot} if slot >= 0 else {}
	return {}


## "Double its power until end of turn", "double the power and toughness of target creature you control until end of turn", "... and it gains trample".
static func _doubles(r: OracleIr, s: String) -> bool:
	var t := s
	var m := _m("^(double|triple) (.+?)'s power( and toughness)? until end of turn$", t)
	if m == null:
		m = _m("^(double|triple) (its) power( and toughness)? until end of turn$", t)
	var whom := "" if m == null else m.get_string(2)
	if m == null:
		m = _m("^(double|triple) the power( and toughness)? of (.+?) until end of turn$", t)
		if m == null:
			return false
		whom = m.get_string(3)
	var ref := who(r, "it" if whom.to_lower() == "its" else whom)
	if ref.is_empty():
		return false
	var p := ref.duplicate(true)
	if not s.to_lower().contains("power and toughness"):
		p["power_only"] = true
	if m.get_string(1).to_lower() == "triple":
		p["times"] = 3
	r._effects.append({"kind": "DOUBLE_PT", "params": p})
	return true


## "~'s base power and toughness become equal to that creature's power and toughness until end of turn", "other creatures you control have base power
## and toughness X/X until end of turn", "the base power and toughness of target Human you control become equal to ~'s power and toughness".
static func _becomes(r: OracleIr, t: String) -> bool:
	var whom := ""
	var what := ""
	var both := true
	var m := _m("^(.+?)'s base power( and toughness)? becomes? (.+) until end of turn$", t)
	if m == null:
		m = _m("^(its) base power( and toughness)? becomes? (.+) until end of turn$", t)
	if m != null:
		whom = m.get_string(1)
		both = m.get_string(2) != ""
		what = m.get_string(3)
	else:
		m = _m("^(?:the )?base power( and toughness)? of (.+?) becomes? (.+) until end of turn$", t)
		if m != null:
			both = m.get_string(1) != ""
			whom = m.get_string(2)
			what = m.get_string(3)
		else:
			m = _m("^(.+?) (?:has|have) base power( and toughness)? (.+) until end of turn$", t)
			if m == null:
				return false
			whom = m.get_string(1)
			both = m.get_string(2) != ""
			what = m.get_string(3)
	var nums: Array = []
	var pm := _m("^(\\d+|x)/(\\d+|x)$", what)
	var one := _m("^(?:equal to )?(\\d+|x)$", what)
	var like := _m("^equal to " + OWNER + " (power and toughness|power|toughness)$", what)
	if pm != null and both:
		nums = [r._amt(pm.get_string(1).to_lower()), r._amt(pm.get_string(2).to_lower())]
	elif one != null and not both:
		nums = [r._amt(one.get_string(1).to_lower()), null]
	elif like != null:
		var owner := like.get_string(1).to_lower()
		var stat := like.get_string(2).to_lower()
		if stat == "power and toughness":
			nums = [_of(r, owner, "power"), _of(r, owner, "toughness")] if both else []
		else:
			var a: Variant = _of(r, owner, stat)
			nums = [a, a.duplicate(true) if both else null] if a is Dictionary else []
		if nums.is_empty() or nums[0] == null or (both and nums[1] == null):
			return false
	if nums.is_empty():
		return false
	var ref := who(r, "it" if whom.to_lower() == "its" else whom)
	if ref.is_empty():
		return false
	r._effects.append({"kind": "PUMP", "params": ref.merged({"power": 0, "toughness": 0, "duration": "END_OF_TURN", "base_pt": nums})})
	return true


## "you gain life and draw cards equal to its power", "you gain X life and draw X cards"
static func _both(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:you )?gain life and draw cards equal to (.+)$", s)
	var much: Variant = null
	if m != null:
		much = r._amount_phrase(m.get_string(1))
	elif _m("^(?:you )?gain x life and draw x cards$", s) != null:
		much = r._amt("x")
	if not (much is Dictionary) or not OracleIr.words_known(much):
		return false
	r._effects.append({"kind": "GAIN_LIFE", "params": {"n": much}})
	r._effects.append({"kind": "DRAW", "params": {"n": (much as Dictionary).duplicate(true)}})
	return true
