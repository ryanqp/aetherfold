extends RefCounted

## Reads sentences about whole groups of cards: "Return all creature cards from all graveyards to the battlefield under their owners'
## control", "Destroy target artifact and all other artifacts with the same name as that artifact", "They gain haste until end of turn"
## after one of those, and sentences about cards "named ~". OracleIr asks this last (_extra_read): it appends effects and targets to that
## reader and says whether it understood.

const COUNTERS := {"+1/+1": "+1/+1", "-1/-1": "-1/-1", "finality": "finality"}


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func effect(r: OracleIr, s: String) -> bool:
	return _mass_return(r, s) or _same_name(r, s) or _those(r, s) or _cant(r, s) or _named(r, s)


## "Creatures named ~ can't be blocked this turn", "creatures without flying can't block this turn"
static func _cant(r: OracleIr, s: String) -> bool:
	var m := _m("^(?!(?:up to|another|it|they|that|those|each of|you) )((?:all |each )?[a-z][a-z0-9' /+-]*?) can't (be blocked|block) this turn$", s)
	if m == null or _m("\\b(?:target|player|opponent|chosen)\\b", m.get_string(1)) != null:
		return false
	var who := m.get_string(1)
	## ("Enchanted creature can't block this turn": the one ~ is on. "Creatures", "Cowards", "each creature": all of them)
	var one := _m("^(?:enchanted|equipped) [a-z]+$", who) != null and not who.ends_with("s")
	if not one and _m("^(?:all|each) ", who) == null and _m("^(?:[a-z0-9'/+-]+ )*[a-z]+s\\b", who) == null:
		return false
	var ref: Dictionary = r._permanent_ref(who if one or _m("^(?:all|each) ", who) != null else "all " + who)
	if not ref.has("each") and not ref.has("attached"):
		return false
	var p := {"keywords": ["Unblockable" if m.get_string(2).to_lower() == "be blocked" else "Can't block"], "duration": "END_OF_TURN"}
	p.merge(ref)
	r._effects.append({"kind": "PUMP", "params": p})
	return true


## "Return all artifact and enchantment cards from all graveyards to the battlefield under their owners' control", "put all creature cards from
## all graveyards onto the battlefield under your control", "return each Aura card from your graveyard to the battlefield". RETURN_ALL_GY.
static func _mass_return(r: OracleIr, s: String) -> bool:
	if _m("^return all creatures on the battlefield and all creature cards in graveyards to their owners' hands$", s) != null:
		r._effects.append({"kind": "MOVE_ALL", "params": {"query": {"type": "creature"}, "to": "HAND"}})
		r._effects.append({"kind": "RETURN_ALL_GY", "params": {"query": {"type": "creature"}, "to": "HAND", "everyones": true}})
		return true
	var m := _m("^(?:then )?(?:return|put) (?:all|each)(?: of the)? ((?!other )[^.\"]+?) cards?( with [^.\"]+?| of the chosen type)? (?:from|in) (your graveyard|all graveyards|graveyards) (?:to|onto|into) (the battlefield|your hand|their owners' hands)( tapped)?( under (?:your|their owners') control)?( tapped)?(?: with (?:an|a) (?:additional )?(finality|[+-]1/[+-]1) counter on (?:it|them))?$", s)
	if m == null:
		return false
	var every := m.get_string(3).to_lower() != "your graveyard"
	var to := m.get_string(4).to_lower()
	var whose := m.get_string(6).to_lower()
	## (cards of other players must say who gets them, and a hand is always their owner's)
	if every and (to == "your hand" or (to == "the battlefield" and whose == "")):
		return false
	var chosen := m.get_string(2).to_lower() == " of the chosen type"
	var kinds := m.get_string(1).to_lower().replace(", and ", ", or ").replace(" and all ", " or ").replace(" and ", " or ")
	var q: Variant = r._card_filter(kinds + ("" if chosen else m.get_string(2).to_lower()))
	if not (q is Dictionary) or (q as Dictionary).is_empty() or not r.words_known(q):
		return false
	q = (q as Dictionary).duplicate(true)
	if chosen:
		if q.has("subtype") or q.has("any"):
			return false
		q["subtype"] = "$chosen"
	var p := {"query": q}
	if to != "the battlefield":
		p["to"] = "HAND"
	if every:
		p["everyones"] = true
	if whose.contains("owners'"):
		p["owners"] = true
	if m.get_string(5) + m.get_string(7) != "":
		p["tapped"] = true
	if m.get_string(8) != "":
		p["counters"] = {COUNTERS[m.get_string(8).to_lower()]: 1}
	r._effects.append({"kind": "RETURN_ALL_GY", "params": p})
	return true


## "<Do something to> target X and all other Ys with the same name as that X": one effect on the target and everything else with its name.
static func _same_name(r: OracleIr, s: String) -> bool:
	var t0 := r._targets.size()
	var e0 := r._effects.size()
	const ALIKE := " and all (?:other )?([a-z ]+?)( its controller controls| that player controls| your opponents control)? with the same name as that [a-z]+"
	## "Return target creature card and all other cards with the same name as that card from your graveyard to your hand."
	var yard := _m("^return (target (?:[a-z]+ )*card) and all other cards with the same name as that card from your graveyard to (your hand|the battlefield)( tapped)?$", s)
	if yard != null:
		var card: int = OracleIr.CopyWords.card_slot(r, yard.get_string(1) + " from your graveyard")
		if card < 0:
			return false
		var back := {"query": {"same_name_as": "TARGET_%d" % card}}
		if yard.get_string(2).to_lower() == "your hand":
			back["to"] = "HAND"
		elif yard.get_string(3) != "":
			back["tapped"] = true
		r._effects.append({"kind": "RETURN_ALL_GY", "params": back})
		return true
	var pump := _m("^(target [^.\"]+?)%s (get .+ until end of turn)$" % ALIKE, s)
	var m := _m("^(destroy|exile|return|tap|untap) (target [^.\"]+?)%s( to their owners' hands)?( until ~ leaves the battlefield)?$" % ALIKE, s)
	if pump == null and m == null:
		return false
	var at := 0 if pump != null else 1
	var got := pump if pump != null else m
	var does := "" if pump != null else m.get_string(1).to_lower()
	if m != null and ((does == "return") != (m.get_string(5) != "") or (m.get_string(6) != "" and does != "exile")):
		return false
	var slot := r._target(got.get_string(1 + at))
	if slot < 0:
		return false
	## read as if it were about all of them, then narrowed to that name
	var all_said := "all " + got.get_string(2 + at)
	if not r._try("%s get %s" % [got.get_string(2 + at), pump.get_string(4).substr(4)] if pump != null else "%s %s%s" % [does, all_said, m.get_string(5)]) \
			or r._effects.size() != e0 + 1 or r._targets.size() != t0 + 1:
		return false
	var p: Dictionary = (r._effects[e0] as Dictionary)["params"]
	var key := "each" if p.get("each") is Dictionary else "query"
	if not (p.get(key) is Dictionary):
		return false
	var q: Dictionary = (p[key] as Dictionary).duplicate(true)
	match got.get_string(3 + at).to_lower():
		" its controller controls", " that player controls":
			q["controller"] = "CONTROLLER_OF_TARGET_%d" % slot
		" your opponents control":
			q["controller"] = "OPPONENT"
	q["same_name_as"] = "TARGET_%d" % slot
	p[key] = q
	if m != null and m.get_string(6) != "":
		p["until_leaves"] = true
	return true


## The effect just before put a group of cards onto the battlefield: "they", "those creatures", "each of them" are those.
static func just_put_many(r: OracleIr) -> bool:
	for i in range(r._effects.size() - 1, -1, -1):
		var fx: Dictionary = r._effects[i]
		var p: Dictionary = fx["params"]
		if str(fx["kind"]) == "RETURN_ALL_GY":
			return str(p.get("to", "BATTLEFIELD")) == "BATTLEFIELD"
		if str(fx["kind"]) == "TAKE_CARDS":
			return str(p.get("to", "")) == "BATTLEFIELD" and str(p.get("n", 1)) != "1"
		## ("Put each creature card exiled with ~ onto the battlefield", "Return up to one ..., up to one ..., and up to one ... card")
		if str(fx["kind"]) == "EXILED_REST":
			return str(p.get("to", "")) == "BATTLEFIELD"
		if str(fx["kind"]) == "RETURN_FROM_GRAVEYARD":
			return str(p.get("to", "BATTLEFIELD")) == "BATTLEFIELD" and i > 0 and str(r._effects[i - 1]["kind"]) == "RETURN_FROM_GRAVEYARD"
		if not str(fx["kind"]) in ["PUMP", "PUT_COUNTER"]:
			return false
	return false


static func _those(r: OracleIr, s: String) -> bool:
	const WHO := "(?:they|them|those (?:creatures|cards|permanents|artifacts|lands|enchantments|vehicles)|each of (?:them|those (?:creatures|permanents|cards)))"
	if _m("\\b%s\\b" % WHO, s) == null or not just_put_many(r):
		return false
	var those := {"just_moved": true}
	var m := _m("^(?:then )?(exile|sacrifice|destroy|tap|untap) %s$" % WHO, s)
	if m != null:
		match m.get_string(1).to_lower():
			"exile":
				r._effects.append({"kind": "EXILE_ALL", "params": {"query": those}})
			"destroy":
				r._effects.append({"kind": "DESTROY_ALL", "params": {"query": those}})
			"sacrifice":
				those["controller"] = "SOURCE_CONTROLLER"
				r._effects.append({"kind": "MOVE_ALL", "params": {"query": those, "to": "GRAVEYARD"}})
			_:
				return false
		return true
	m = _m("^(?:until end of turn, )?%s (?:gains?|have|has) ([a-z ,]+?)( until end of turn| until your next turn)?$" % WHO, s)
	if m != null:
		var kws: Array = r._keywords(m.get_string(1))
		if kws.is_empty():
			return false
		var lasts := {"": "PERMANENT", " until end of turn": "END_OF_TURN"}.get(m.get_string(2).to_lower(), "UNTIL_YOUR_NEXT_TURN") as String
		r._effects.append({"kind": "PUMP", "params": {"each": those, "keywords": kws, "duration": "END_OF_TURN" if s.to_lower().begins_with("until end of turn") else lasts}})
		return true
	m = _m("^put (?:a|an) ([+-]1/[+-]1|finality) counter on %s$" % WHO, s)
	if m != null:
		r._effects.append({"kind": "PUT_COUNTER", "params": {"each": those, "name": m.get_string(1).to_lower(), "n": 1}})
		return true
	return false


## "Return target card named ~ from your graveyard to your hand", "untap target permanent not named ~", "each creature you control named ~ gets
## +1/+0 until end of turn": read without the name, which is then asked of the one target or group the sentence is about (CR 201.2).
static func _named(r: OracleIr, s: String) -> bool:
	var low := s.to_lower()
	var at := low.find(" named ~")
	if at < 0 or r.own_full == "" or low.find(" named ~", at + 1) >= 0 or s.contains("\"") \
			or _m("\\bif\\b|\\bas long as\\b|\\bfor each\\b|\\bnumber of\\b|\\bwhere\\b|\\bwho\\b|\\bnoted\\b|\\bsame name\\b|\\bunless\\b|\\bcalled\\b", low) != null:
		return false
	var before := s.substr(0, at)
	var rest := s.substr(at + 8)
	var is_not := before.to_lower().ends_with(" not")
	if is_not:
		before = before.substr(0, before.length() - 4)
	before = _m("^(.*?)(?: that's| that is| that are)?$", before).get_string(1)
	var t0 := r._targets.size()
	var e0 := r._effects.size()
	if not r._clause(before + rest) or r._effects.size() == e0:
		return false
	## who the name was said of: the target it follows, or the only group there is
	var spots: Array = []
	var of_target := _m("\\btarget [a-z ,-]*$", before) != null
	if of_target:
		if r._targets.size() != t0 + 1:
			return false
		var slot: Dictionary = r._targets[t0]
		if not (slot.get("query") is Dictionary):
			slot["query"] = {}
		spots.append(slot["query"])
	else:
		if r._targets.size() != t0:
			return false
		for i in range(e0, r._effects.size()):
			_groups((r._effects[i] as Dictionary)["params"], spots)
	if spots.size() != 1:
		return false
	(spots[0] as Dictionary)["not_name" if is_not else "name"] = r.own_full.to_lower()
	return true


## The queries an effect picks its objects with, in `out`.
static func _groups(v: Variant, out: Array) -> void:
	if v is Dictionary:
		for k in v:
			if str(k) in ["each", "query", "filter"] and v[k] is Dictionary:
				out.append(v[k])
			else:
				_groups(v[k], out)
	elif v is Array:
		for x in v:
			_groups(x, out)
