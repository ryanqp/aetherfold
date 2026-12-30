@tool
extends RefCounted
## Reads the cost changes OracleIr._cost_change doesn't (CR 601.2f): colored mana ("Cleric spells you cast cost {W}{B} less to cast.
## This effect reduces only the amount of colored mana you pay."), amounts about the spell itself ("... for each creature it targets"),
## two discounts in one line, the Defilers, and the ones an effect makes for the turn ("The next instant or sorcery spell you cast this
## turn costs {X} less to cast"). Carried out by engine/costs/cost_changes.gd, whose header lists the keys.
## No class_name: preload it (CostWords).

const COLORS := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string(pattern).search(s)


## A whole line, as a static's keys: {cost_change / cost_change_self / life_for: ...}. {} when it can't be read.
static func line(r: OracleIr, text: String) -> Dictionary:
	var s := RegEx.create_from_string("  +").sub(text.strip_edges().trim_suffix(".").to_lower(), " ", true)
	if s.contains("\""):
		return {}
	var m := _m("^as an additional cost to cast (white|blue|black|red|green) permanent spells, you may pay 2 life\\. those spells cost \\{([wubrg])\\} less to cast if you paid life this way\\. this effect reduces only the amount of (white|blue|black|red|green) mana you pay$", s)
	if m != null:
		var c := str(COLORS[m.get_string(1)])
		return {"life_for": c} if m.get_string(1) == m.get_string(3) and m.get_string(2).to_upper() == c else {}
	if not s.contains(" to cast"):
		return {}
	var spec := {}
	m = _m("^(.+?)\\. this effect reduces only the amount of colored mana you pay$", s)
	if m != null:
		s = m.get_string(1)
		spec["only_colored"] = true
	m = _m("^(.+?)\\. this effect can't reduce the amount of mana ~ costs by more than \\{(\\d+)\\}$", s)
	if m != null:
		s = m.get_string(1)
		spec["cap"] = int(m.get_string(2))
	## "~ costs {1} less to cast if you control an artifact and {1} less to cast if you control an enchantment", "... It also costs ..."
	m = _m("^(~ costs? .+? less to cast .+?)(?: and |\\. it also costs )(\\{[^}]+\\} less to cast .+)$", s)
	if m != null and spec.is_empty():
		var one := line(r, m.get_string(1))
		var two := line(r, "~ costs " + m.get_string(2))
		if one.has("cost_change_self") and two.has("cost_change_self"):
			(one["cost_change_self"] as Dictionary)["also"] = [two["cost_change_self"]]
			return one
		return {}
	if s.contains(". "):
		return {}
	## "During your turn, spells your opponents cast cost {1} more to cast and abilities your opponents activate cost {1} more to activate
	## unless they're mana abilities"
	m = _m("^(during your turn, )(.+ (?:less|more) to cast) and (.+ (?:less|more) to activate.*)$", s)
	if m != null:
		var cast_part := line(r, m.get_string(1) + m.get_string(2))
		var act_part: Dictionary = r._ability_cost_static(m.get_string(1) + m.get_string(3))
		if cast_part.has("cost_change") and (act_part.get("static", {}) as Dictionary).has("act_cost"):
			cast_part["act_cost"] = (act_part["static"] as Dictionary)["act_cost"]
			return cast_part
		return {}
	var got := _one(r, s, false)
	if got.is_empty() or got.has("now"):
		return {}
	if bool(spec.get("only_colored", false)) and not got.has("mana"):
		return {}
	got.merge(spec)
	var own := bool(got.get("own", false))
	got.erase("own")
	return {"cost_change_self" if own else "cost_change": got} if OracleIr.words_known(got) else {}


## One effect sentence: "Spells you cast this turn that are black and/or red cost {X} less to cast, where X is ...".
static func sentence(r: OracleIr, text: String) -> bool:
	var s := RegEx.create_from_string("  +").sub(text.strip_edges().trim_suffix(".").to_lower(), " ", true)
	if not s.contains(" to cast") or s.contains("\"") or _m("\\b(?:less|more) to cast\\b", s) == null:
		return false
	var got := _one(r, s, true)
	if got.is_empty() or not got.has("now") or bool(got.get("own", false)) or not OracleIr.words_known(got):
		return false
	var p := {}
	for k in ["now", "once", "for"]:
		if got.has(k):
			p[{"now": "until", "once": "once", "for": "who"}[k]] = got[k]
			got.erase(k)
	p["spec"] = got
	r._effects.append({"kind": "COST_NOW", "params": p})
	return true


## "KIND spells ... cost {N} less to cast TAIL" as a spec; `own`: about ~ itself; `now`: how long, `once` ("the next ..."), `for` (which
## player: "that player").
static func _one(r: OracleIr, said: String, effect: bool) -> Dictionary:
	var s := said
	var spec := {}
	var conds: Array = []
	var lead := _m("^(until your next turn|until end of turn|this turn), (.+)$", s)
	if lead != null:
		s = lead.get_string(2)
		spec["now"] = "YOUR_NEXT_TURN" if lead.get_string(1) == "until your next turn" else "TURN"
	lead = _m("^if your life total is less than your starting life total, (~ costs \\{x\\} less to cast, where x is) the difference$", s)
	if lead != null:
		return {"own": true, "less": true, "amount": {"expr": "MINUS", "of": [{"expr": "STARTING_LIFE"}, {"expr": "LIFE"}]}}
	lead = _m("^(during your turn|(?:if|as long as) .+?), (.+ costs? \\{.+)$", s)
	if lead != null:
		s = lead.get_string(2)
		conds.append({"my_turn": true} if lead.get_string(1) == "during your turn" else r._condition(lead.get_string(1).trim_prefix("if ").trim_prefix("as long as ")))
	var m := _m("^(.+?) costs? ((?:\\{[^}]+\\})+) (less|more) to cast(.*)$", s)
	if m == null:
		return {}
	spec["less"] = m.get_string(3) == "less"
	var tail := m.get_string(4)
	for until in [[" this turn", "TURN"], [" until your next turn", "YOUR_NEXT_TURN"], [" until end of turn", "TURN"]]:
		if tail == str(until[0]) or tail.begins_with(str(until[0]) + ","):
			spec["now"] = until[1]
			tail = tail.substr(str(until[0]).length())
	## How much.
	var mana := m.get_string(2)
	var amount: Variant = 1
	if _m("^\\{\\d+\\}$", mana) != null:
		amount = int(mana.trim_prefix("{").trim_suffix("}"))
	elif mana == "{x}":
		var by := _m("^, where x is (.+)$", tail)
		if by != null:
			amount = r._amount_phrase(by.get_string(1).trim_suffix(" as this ability resolves"))
			tail = ""
		else:
			amount = r._x_override
		if not (amount is Dictionary) and not (amount is int):
			return {}
	elif _m("^(?:\\{(?:\\d+|[wubrg])\\})+$", mana) != null and bool(spec["less"]):
		spec["mana"] = mana.to_upper()
	else:
		return {}
	var each := _m("^ for each (.+)$", tail)
	if each != null:
		var per := _per(r, each.get_string(1))
		if per.is_empty():
			var ce: Variant = null
			if _m("^(.+?) its controller controls$", each.get_string(1)) != null:
				spec["of_caster"] = true
				ce = r._count_expr(each.get_string(1).trim_suffix(" its controller controls") + " you control")
			else:
				ce = r._count_expr(each.get_string(1))
			if not (ce is Dictionary) or not (amount is int) or str((ce as Dictionary).get("expr", "")) == "COST":
				return {}
			ce = (ce as Dictionary).duplicate(true)
			ce["mult"] = int(amount) * int(ce.get("mult", 1))
			amount = ce
		else:
			spec["per"] = per
		tail = ""
	spec["amount"] = amount
	if tail == " during your turn":
		conds.append({"my_turn": true})
	elif tail == " during your end step":
		conds.append({"my_turn": true, "step_min": int(EngineEnums.Step.END), "step_max": int(EngineEnums.Step.END)})
	elif tail.begins_with(" if it targets ") and s.begins_with("~ "):
		var tq := r._cost_targets(tail.substr(15))
		if tq.is_empty():
			return {}
		spec["targets"] = tq
	elif tail.begins_with(" if ") or tail.begins_with(" as long as "):
		conds.append(r._condition(tail.trim_prefix(" if ").trim_prefix(" as long as ")))
	elif tail != "":
		return {}
	## Which spells.
	if m.get_string(1) == "~":
		spec["own"] = true
	else:
		var subj := _spells(r, m.get_string(1), effect)
		if subj.is_empty():
			return {}
		if bool(subj.get("my_turn", false)):
			conds.append({"my_turn": true})
			subj.erase("my_turn")
		spec.merge(subj, true)
	if effect != spec.has("now"):
		return {}
	var cond := {}
	for c in conds:
		if (c as Dictionary).is_empty():
			return {}
		cond = c if cond.is_empty() else {"all": [cond, c]}
	if not cond.is_empty():
		spec["condition"] = cond
	return spec


static func _per(r: OracleIr, each: String) -> Dictionary:
	var m := _m("^(.+?) (?:it targets|that's targeted by it)$", each)
	if m != null:
		var q: Dictionary = r._event_subject(m.get_string(1), false)
		return {"what": "TARGETS", "query": q} if not q.is_empty() and OracleIr.words_known(q) else {}
	match each:
		"other spell that player has cast this turn":
			return {"what": "OTHER_SPELLS"}
		"card with the same name as that spell in your graveyard":
			return {"what": "SAME_NAME"}
		"card type they share with cards exiled with ~":
			return {"what": "TYPES_EXILED"}
		"time it's been cast from the command zone this game":
			return {"what": "COMMANDER_CASTS"}
	return {}


## "the next instant or sorcery spell you cast this turn", "spells you cast from exile this turn", "each creature spell you cast with
## toughness greater than its power", "spells that player casts": who casts, which spells, from where.
static func _spells(r: OracleIr, said: String, effect: bool) -> Dictionary:
	var t := said
	var out := {}
	if effect:
		var m := _m("^the next (.+)$", t)
		if m != null:
			out["once"] = true
			t = m.get_string(1)
		m = _m("^(.+?) this turn( that (?:are|is|share|shares|has|have) .+)?$", t)
		if m != null:
			out["now"] = "TURN"
			t = m.get_string(1) + m.get_string(2)
		m = _m("^(.*?spells?) (that player|they) casts?$", t)
		if m != null:
			t = m.get_string(1)
			out["for"] = _that_player(r) if m.get_string(2) == "that player" else "YOU"
			if str(out["for"]) == "":
				return {}
			if m.get_string(2) == "they":
				out["for"] = _that_player(r)
				if str(out["for"]) == "":
					return {}
	else:
		var first := _m("^the first (.+?) (each turn|during each of your turns)$", t)
		if first != null:
			t = first.get_string(1)
			out["first"] = true
			if first.get_string(2) != "each turn":
				out["my_turn"] = true
	t = t.trim_prefix("each ")
	if t == "your commander":
		out.merge({"who": "YOU", "filter": {"commander": true, "owner": "SOURCE_CONTROLLER"}})
		return out
	if not out.has("for"):
		out["who"] = "ANY"
		for w in [[" you cast but don't own", "YOU"], [" you cast", "YOU"], [" your opponents cast", "OPPONENT"], [" enchanted player casts", "HOST"], [" a player casts", "ANY"]]:
			var at := t.find(str(w[0]))
			if at > 0 and (at + str(w[0]).length() == t.length() or t[at + str(w[0]).length()] == " "):
				out["who"] = w[1]
				if str(w[0]).ends_with("own"):
					out["not_own"] = true
				t = t.erase(at, str(w[0]).length())
				break
	var one := _m("^(?:(.+?) )?spells?((?: .*)?)$", t)
	if one == null:
		return {}
	var filter := {}
	var kind := one.get_string(1)
	if kind != "":
		var both := _m("^(face-down|kicked|historic|modified|legendary|permanent) ?(.*)$", kind)
		if both != null and both.get_string(1) in ["face-down", "kicked"]:
			filter[both.get_string(1).replace("-", "_")] = true
			kind = both.get_string(2)
		if kind != "":
			var kq := r._general_query("target " + kind.replace(", and ", ", or ").replace(" and ", " or ")) if kind != "permanent" else {"not_type": "land", "permanent": true}
			if kq.is_empty():
				return {}
			filter.merge(kq)
	var quals := one.get_string(2)
	while quals != "":
		var hit := false
		for z in [[" from your hand", ["HAND"]], [" from your graveyard or from exile", ["GRAVEYARD", "EXILE"]], [" from your graveyard", ["GRAVEYARD"]], [" from exile", ["EXILE"]]]:
			if not hit and quals.begins_with(str(z[0])):
				out["zones"] = z[1]
				quals = quals.substr(str(z[0]).length())
				hit = true
		if hit:
			continue
		var q := _m("^ (?:of the chosen (type|color)|with the chosen (name))(.*)$", quals)
		if q != null:
			filter[{"type": "subtype", "color": "color", "name": "name"}[q.get_string(1) + q.get_string(2)]] = "$chosen"
			quals = q.get_string(3)
			continue
		q = _m("^ that targets? enchanted (?:player|creature|permanent)(.*)$", quals)
		if q != null:
			out["targets"] = {"host": true}
			quals = q.get_string(1)
			continue
		q = _m("^ that (?:are|is) (white|blue|black|red|green) and/or (white|blue|black|red|green)(.*)$", quals)
		if q != null:
			filter["any"] = [{"color": COLORS[q.get_string(1)]}, {"color": COLORS[q.get_string(2)]}]
			quals = q.get_string(3)
			continue
		q = _m("^ with (\\{x\\} in its mana cost|toughness greater than its power|an adventure|[a-z ]+?)$", quals)
		if q == null:
			q = _m("^ that (?:has|have) (an adventure)$", quals)
		if q != null:
			match q.get_string(1):
				"{x} in its mana cost":
					filter["has_x"] = true
				"toughness greater than its power":
					filter["pt_rel"] = "TOUGHER"
				"an adventure":
					filter["adventure"] = true
				_:
					var wq := r._general_query("target creature with " + q.get_string(1))
					if wq.is_empty():
						return {}
					wq.erase("type")
					filter.merge(wq)
			quals = ""
			continue
		q = _m("^ that shares? a creature type with ~$", quals)
		if q != null:
			filter["shares_type"] = "SOURCE"
			quals = ""
			continue
		q = _m("^ that shares? a card type with the exiled card$", quals)
		if q != null:
			filter["type_of_exiled"] = true
			quals = ""
			continue
		return {}
	if not filter.is_empty():
		out["filter"] = filter
	return out


## Whose spells "that player" casts: the target of the ability, else the player it's about.
static func _that_player(r: OracleIr) -> String:
	for i in range(r._targets.size() - 1, -1, -1):
		if str((r._targets[i] as Dictionary).get("kind", "")) == "PLAYER":
			return "TARGET_%d" % i
	return "TRIGGER_PLAYER" if r._player_event else ""
