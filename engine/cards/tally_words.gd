extends RefCounted
## Reads amounts that count what happened this turn, into {"expr": "TURN", "of": ...} (TurnLog carries them out), and "the greater of" two
## amounts ({"expr": "MAX", "of": [a, b]}): "creature that died under your control this turn", "opponents who lost life this turn",
## "the greatest mana value among instant and sorcery spells you've cast this turn", "the amount of damage dealt to ~ this turn".
## `count` reads what comes after "the number of" / "for each"; `amount` the rest.
## No class_name: preload it (TallyWords).

const OracleIr = preload("res://engine/cards/oracle_ir.gd")
const WHO := {"player": "ANY", "opponent": "OPPONENT", "of your opponents": "OPPONENT", "your opponents": "OPPONENT"}


static func _m(pat: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pat).search(s)


static func _things(r: OracleIr, words: String) -> Dictionary:
	var said := RegEx.create_from_string("(?i) with ([a-z0-9+/-]+) counters on them\\b").sub(words, " with a $1 counter on it")
	var q: Dictionary = r._event_subject(said, false)
	return q if not q.is_empty() and OracleIr.words_known(q) else {}


static func _turn(of: String, more: Dictionary = {}) -> Dictionary:
	var d := {"expr": "TURN", "of": of}
	d.merge(more)
	return d


static func count(r: OracleIr, phrase: String) -> Variant:
	var p := phrase.strip_edges().to_lower().trim_suffix(".")
	## "permanents you control with oil counters on them"
	if _m(" with [a-z0-9+/-]+ counters on (?:them|it)$", p) != null:
		var with_c := _things(r, p.trim_suffix(" it") + " them" if p.ends_with(" it") else p)
		return {"query": with_c} if not with_c.is_empty() else null
	var m := _m("^(other )?(.+?) (?:that died under your control|you controlled that died|you controlled that were put into a graveyard from the battlefield) this turn$", p)
	if m != null:
		var own := _things(r, m.get_string(2))
		return _turn("DIED", {"among": own, "who": "YOU", "other": m.get_string(1) != ""}) if not own.is_empty() else null
	m = _m("^(other )?(.+?) (?:that (?:were|was) )?put into (your graveyard|graveyards|a graveyard|an opponent's graveyard) from the battlefield this turn$", p)
	if m != null:
		var gone := _things(r, m.get_string(2))
		var yard := m.get_string(3)
		return _turn("DIED", {"among": gone, "owner": true, "who": "YOU" if yard.begins_with("your") else ("OPPONENT" if yard.contains("opponent") else "ANY"),
				"other": m.get_string(1) != ""}) if not gone.is_empty() else null
	m = _m("^(other )?(.+?) (?:that|which) died this turn$", p)
	if m != null:
		var dead := _things(r, m.get_string(2))
		return _turn("DIED", {"among": dead, "who": "ANY", "other": m.get_string(1) != ""}) if not dead.is_empty() else null
	m = _m("^creatures? that (?:were|was) exiled under your opponents' control this turn$", p)
	if m != null:
		return _turn("EXILED", {"among": {"type": "creature"}, "who": "OPPONENT"})
	m = _m("^cards? (?:that (?:were|was) )?put into your graveyard from (anywhere|your library|your hand|your hand or library|your library or hand) this turn$", p)
	if m != null:
		var where := m.get_string(1)
		var from: Array = []
		for z in ["hand", "library"]:
			if where.contains(z):
				from.append(z.to_upper())
		return _turn("YARD", {"from": from, "who": "YOU"})
	if _m("^cards? shuffled into your library this way$", p) != null and r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "SHUFFLE_IN"):
		return {"expr": "SHUFFLED_IN"}
	if _m("^times? you(?:'ve)? descended this turn$", p) != null:
		return _turn("DESCENDED", {"who": "YOU"})
	if _m("^cards? you(?:'ve)? discarded this turn$", p) != null:
		return _turn("DISCARDED", {"who": "YOU"})
	if _m("^permanents? you(?:'ve)? sacrificed this turn$", p) != null:
		return _turn("SACRIFICED", {"who": "YOU"})
	## ("for each other artifact or creature you've sacrificed this turn": other than what's sacrificed to cast it, which isn't yet as costs are counted)
	m = _m("^(?:other )?((?:artifact|creature|enchantment|land|planeswalker)s?(?: or (?:artifact|creature|enchantment|land|planeswalker)s?)?) you(?:'ve)? sacrificed this turn$", p)
	if m != null:
		var given := _things(r, m.get_string(1))
		return _turn("SACRIFICED", {"who": "YOU", "among": given}) if not given.is_empty() else null
	if _m("^tokens? you(?:'ve)? created this turn$", p) != null:
		return _turn("TOKENS", {"who": "YOU"})
	m = _m("^(.+?) tokens? you(?:'ve)? created this turn$", p)
	if m != null:
		var made := _things(r, m.get_string(1) + " token")
		return {"expr": "ENTERED_TURN", "who": "YOU", "among": made} if not made.is_empty() else null
	m = _m("^(.+?) you had enter the battlefield under your control this turn$", p)
	if m != null:
		var came := _things(r, m.get_string(1))
		return {"expr": "ENTERED_TURN", "who": "YOU", "among": came} if not came.is_empty() else null
	m = _m("^(player|opponent|of your opponents|your opponents)s? who (?:(?:have )?(lost life)|(?:was|were|has been|have been) dealt (combat )?damage|(discarded) (?:a card|one or more cards)|(?:drew|has drawn) (two|three|\\d+) or more cards) this turn$", p)
	if m != null:
		var did := {"who": str(WHO[m.get_string(1)])}
		if m.get_string(2) != "":
			did["did"] = "LOST_LIFE"
		elif m.get_string(4) != "":
			did["did"] = "DISCARDED"
		elif m.get_string(5) != "":
			did["did"] = "DREW"
			did["n"] = OracleIr._num(m.get_string(5))
		else:
			did["did"] = "HURT_IN_COMBAT" if m.get_string(3) != "" else "HURT"
		return _turn("PLAYERS", did)
	m = _m("^opponents? that (?:were|was) dealt (combat )?damage this turn$", p)
	if m != null:
		return _turn("PLAYERS", {"who": "OPPONENT", "did": "HURT_IN_COMBAT" if m.get_string(1) != "" else "HURT"})
	m = _m("^(player|opponent)s? being attacked$", p)
	if m != null:
		return _turn("PLAYERS", {"who": str(WHO[m.get_string(1)]), "did": "ATTACKED"})
	if _m("^spells? cast this turn$", p) != null:
		return _turn("CAST", {"who": "ANY"})
	m = _m("^(?:other )?spells? you've cast (?:from anywhere other than your hand this turn|this turn from anywhere other than your hand)$", p)
	if m != null and not p.begins_with("other"):
		return {"expr": "CAST_TURN", "who": "YOU", "words": [], "any_of": ["from_exile", "from_graveyard", "from_elsewhere"]}
	if _m("^spells? you've cast this turn other than the first$", p) != null:
		return {"expr": "MAX", "of": [0, {"expr": "SPELLS_THIS_TURN", "add": -1}]}
	if _m("^times? this ability has resolved this turn$", p) != null:
		return _turn("RESOLVED")
	if _m("^1 damage (?:that was )?dealt to you this turn$", p) != null:
		return _turn("HURT_ME")
	m = _m("^1 damage dealt to (?:~|it) this turn$", p)
	if m != null and (p.contains("~") or r._self_it):
		return _turn("HURT_SELF")
	m = _m("^1 life (?:(your opponents|you)(?:'ve| have)? (lost|gained)|(lost) by (all players|your opponents)) this turn$", p)
	if m != null:
		return _life(m.get_string(2) if m.get_string(2) != "" else "lost", m.get_string(1) + m.get_string(4))
	if _m("^card types? among spells you've cast this turn$", p) != null:
		return _turn("CAST_TYPES", {"who": "YOU"})
	m = _m("^(card|permanent) types? among (.+)$", p)
	if m != null:
		var kinds := _things(r, m.get_string(2))
		if kinds.is_empty():
			var there: Variant = r._count_expr(m.get_string(2))
			kinds = (there as Dictionary)["query"] if there is Dictionary and (there as Dictionary).size() == 1 and (there as Dictionary).has("query") and OracleIr.words_known(there) else {}
		return {"expr": "TYPES_AMONG", "among": kinds, "permanents": m.get_string(1) == "permanent"} if not kinds.is_empty() else null
	m = _m("^(noncreature|creature|artifact|enchantment|white|blue|black|red|green|legendary|historic) spells? you've cast this turn$", p)
	if m != null:
		return {"expr": "CAST_TURN", "who": "YOU", "words": [m.get_string(1)]}
	if _m("^times? (?:~|it|he|she) (?:was|were) kicked$", p) != null and not r._spell_trigger:
		return {"expr": "TIMES_KICKED"}
	m = _m("^cards? in all graveyards with the same name as (?:that|the) spell$", p)
	if m != null and r._spell_trigger:
		return {"query": {"zone": "GRAVEYARD", "owners": "ALL", "same_name_as": "THAT_SPELL"}}
	m = _m("^(?:creature|([a-z]+?))s? it devoured$", p)
	if m != null and (m.get_string(1) == "" or SubtypeDb.is_creature_type(m.get_string(1).capitalize())):
		return {"expr": "DEVOURED"} if m.get_string(1) == "" else {"expr": "DEVOURED", "subtype": m.get_string(1).capitalize()}
	if _m("^times? (?:~|it) has mutated$", p) != null:
		return {"expr": "MUTATED"}
	if _m("^creatures? blocking (?:it|~) beyond the first$", p) != null:
		return {"expr": "MAX", "of": [0, {"expr": "BLOCKER_COUNT", "add": -1}]}
	m = _m("^different (power|toughness|mana value)s? among (.+)$", p)
	if m != null:
		var kind_q := _things(r, m.get_string(2))
		if kind_q.is_empty():
			var held: Variant = r._count_expr(m.get_string(2))
			kind_q = (held as Dictionary)["query"] if held is Dictionary and (held as Dictionary).size() == 1 and (held as Dictionary).has("query") and OracleIr.words_known(held) else {}
		return {"expr": "DISTINCT_STAT", "stat": m.get_string(1), "among": kind_q} if not kind_q.is_empty() else null
	## "opponents who control more lands than you", "opponents with four or more cards in hand", "graveyards with seven or more cards in them"
	m = _m("^(player|opponent|of your opponents|your opponents)s? (?:who|with|that) (.+)$", p)
	if m != null:
		var such := _of_players(r, m.get_string(2))
		if not such.is_empty():
			such["who"] = str(WHO[m.get_string(1)])
			return _turn("PLAYERS", such)
	m = _m("^graveyards? with (\\w+) or more cards in (?:it|them)$", p)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _turn("PLAYERS", {"who": "ANY", "did": "AMOUNT", "n": OracleIr._num(m.get_string(1)), "amount": {"query": {"zone": "GRAVEYARD"}}})
	if _m("^cards? types? among permanents? you'?ve sacrificed this turn$", p) != null:
		return _turn("SACRIFICED", {"who": "YOU", "types": true})
	m = _m("^creature types? among (.+)$", p)
	if m != null:
		var kin := _things(r, m.get_string(1).replace(" you already control", " you control"))
		return {"expr": "CREATURE_TYPES", "among": kin} if not kin.is_empty() else null
	if _m("^opponents? you're attacking$", p) != null:
		return _turn("PLAYERS", {"who": "OPPONENT", "did": "ATTACKED"})
	if _m("^counters? among players and permanents$", p) != null:
		return {"expr": "ALL_COUNTERS"}
	## "cards you own in exile and in your graveyard that are instant cards, are sorcery cards, and/or have an Adventure"
	m = _m("^cards? (?:you own in exile and )?in your graveyard that(?:'s| are) (.+)$", p)
	if m != null:
		var either: Array = []
		for one in RegEx.create_from_string("(?:, (?:and/or |or )?| and/or | or )").sub(m.get_string(1), "|", true).split("|", false):
			var words := RegEx.create_from_string("^(?:an? card that (?:has|is) |are |is |has |have )").sub(str(one).strip_edges(), "")
			if words in ["an adventure"]:
				either.append({"adventure": true})
			elif words in ["named ~"]:
				either.append({"name": r.own_full.to_lower()})
			else:
				var cq: Variant = r._card_filter(RegEx.create_from_string("^an? |(?: cards?)$").sub(words, "", true))
				if not (cq is Dictionary) or (cq as Dictionary).is_empty() or not OracleIr.words_known(cq):
					return null
				either.append(cq)
		var such_q := {"zone": "GRAVEYARD"}
		such_q.merge(either[0] if either.size() == 1 else {"any": either})
		if not p.contains("you own in exile"):
			return {"query": such_q}
		var out_q := such_q.duplicate(true)
		out_q["zone"] = "EXILE"
		return {"expr": "SUM", "of": [{"query": such_q}, {"query": out_q}]}
	if _m("^permanents? (?:that (?:was|were) )?sacrificed this turn$", p) != null:
		return _turn("SACRIFICED", {"who": "ANY"})
	if _m("^cards? you've cycled or discarded this turn$", p) != null:
		return _turn("DISCARDED", {"who": "YOU"})
	return null


## Query words a type line answers by itself (TurnLog._line_is).
const LINE_KEYS := ["type", "not_type", "type_any", "subtype", "subtype_any", "permanent"]
const PLAYERS := {"you": "YOU", "your": "YOU", "a player": "ANY", "a": "ANY", "an opponent": "OPPONENT", "an opponent's": "OPPONENT", "one of their opponents": "OPPONENT"}


## "a creature card", "nonland permanent", "Food" as the words of a query a type line answers; null when it takes more.
static func _kind_of(r: OracleIr, words: String) -> Variant:
	var w := words.strip_edges().trim_suffix(" cards").trim_suffix(" card").trim_suffix(" tokens").trim_suffix(" token")
	if w in ["card", "cards", "permanent", "permanents"]:
		return {}
	var q: Dictionary = r._general_query("target " + w)
	q = q.duplicate(true)
	q.erase("controller")
	return q if not q.is_empty() and OracleIr.words_known(q) and q.keys().all(func(k: Variant) -> bool: return LINE_KEYS.has(str(k))) else null


## "three or more" / "a" / "another" / "no": {n_min} or {n_max: 0}; {} for anything else.
static func _how_many(words: String) -> Dictionary:
	if words in ["a", "an", "one or more", "any"]:
		return {"n_min": 1}
	if words == "no":
		return {"n_max": 0}
	var m := _m("^(\\w+) or more$", words)
	var n := OracleIr._num(m.get_string(1)) if m != null else 0
	return {"n_min": n} if n > 0 else {}


static func _happened(many: Dictionary, of: String, more: Dictionary) -> Dictionary:
	var out := {"amount": _turn(of, more)}
	out.merge(many)
	return out


## A condition about this turn ("if a nonland permanent left the battlefield this turn", "if 4 or more damage was dealt to it this turn"),
## as LayerManager.condition_met's {amount, n_min, n_max}. {} when it can't be read.
static func condition(r: OracleIr, text: String) -> Dictionary:
	var t := text.strip_edges().trim_suffix(".").to_lower().replace("you've ", "you ").replace("an opponent has ", "an opponent ").replace("a player has ", "a player ")
	## "it doesn't have the same name as another creature you control or a creature card in your graveyard"
	var twin := _m("^(it|~|that creature|that permanent) (has|have|doesn't have) the same name as (.+)$", t)
	if twin != null:
		var likes: Array = []
		for part in RegEx.create_from_string(" or (?=an?(?:other)? )").sub(twin.get_string(3), "|", true).split("|"):
			var one: Variant = r._namesake(str(part))
			if one == null:
				return {}
			likes.append({"named_like": one})
		var same := {"self_is": {"any" if twin.get_string(2) != "doesn't have" else "none": likes}}
		return same if twin.get_string(1) == "~" else r._about_it("it" + t.trim_prefix(twin.get_string(1)), same)
	if t == "you controlled ~ continuously since the beginning of your most recent turn":
		return {"self_is": {"settled": true}}
	var m := _m("^creatures you control have total (power|toughness) (\\d+) or greater$", t)
	if m != null:
		var total: Variant = r._amount_phrase("the total %s of creatures you control" % m.get_string(1))
		return {"amount": total, "n_min": int(m.get_string(2))} if total is Dictionary else {}
	m = _m("^you control (?:at least (\\w+)|(\\w+) or more) creatures that share a creature type$", t)
	if m != null:
		return {"amount": {"expr": "MOST_ALIKE", "among": {"controller": "SOURCE_CONTROLLER", "type": "creature"}}, "n_min": OracleIr._num(m.get_string(1) + m.get_string(2))}
	## "you control eight or more artifacts with the same name as one another"
	m = _m("^you control (\\w+) or more (.+) with the same name as one another$", t)
	if m != null:
		var alike: Dictionary = r._event_subject(m.get_string(2).replace(", ", " ") + " you control", false)
		return {"amount": {"expr": "MOST_NAMED", "among": alike}, "n_min": OracleIr._num(m.get_string(1))} if not alike.is_empty() and OracleIr.words_known(alike) else {}
	m = _m("^an opponent controls at least (\\w+) (more|fewer) (.+?) than you$", t)
	if m != null:
		var than: Variant = r._count_expr(m.get_string(3) + " you control")
		if not (than is Dictionary) or not OracleIr.words_known(than):
			return {}
		return {"amount": _turn("PLAYERS", {"who": "OPPONENT", "did": "AMOUNT", "than": m.get_string(2), "by": OracleIr._num(m.get_string(1)), "amount": than}), "n_min": 1}
	if t == "a player's life total is less than or equal to half their starting life total":
		return {"amount": _turn("PLAYERS", {"who": "ANY", "did": "HALF_LIFE"}), "n_min": 1}
	m = _m("^this is the (first|second|third|fourth|fifth)(?: or (second|third))? time this ability has resolved this turn$", t)
	if m != null:
		var nth := ["first", "second", "third", "fourth", "fifth"]
		return {"amount": _turn("RESOLVED"), "n_min": nth.find(m.get_string(1)) + 1, "n_max": nth.find(m.get_string(2) if m.get_string(2) != "" else m.get_string(1)) + 1}
	m = _m("^(you|a player|an opponent) (?:has|have) no cards in hand$", t)
	if m != null:
		return {"amount": _turn("PLAYERS", {"who": PLAYERS[m.get_string(1)], "did": "AMOUNT", "most": 0, "amount": {"query": {"zone": "HAND"}}}), "n_min": 1}
	m = _m("^there are (\\w+) or more cards in exile$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"amount": {"query": {"zone": "EXILE"}}, "n_min": OracleIr._num(m.get_string(1))}
	m = _m("^~ has an (even|odd) number of counters on it$", t.replace("it has ", "~ has ") if r._self_it or t.begins_with("~") else t)
	if m != null:
		var odd := {"amount": {"expr": "IS_ODD", "n": {"expr": "SELF_COUNTERS", "name": "*"}}}
		odd.merge({"n_min": 1} if m.get_string(1) == "odd" else {"n_max": 0})
		return odd
	m = _m("^the number of (.+) is (even|odd)$", t)
	if m != null:
		var many: Variant = r._count_expr(m.get_string(1))
		if not (many is Dictionary) or not OracleIr.words_known(many):
			return {}
		var parity := {"amount": {"expr": "IS_ODD", "n": many}}
		parity.merge({"n_min": 1} if m.get_string(2) == "odd" else {"n_max": 0})
		return parity
	m = _m("^you control (more|fewer) (.+?) than (?:defending|attacking) player$", t)
	if m != null:
		var rival: Variant = r._count_expr(m.get_string(2) + " you control")
		if not (rival is Dictionary) or not OracleIr.words_known(rival):
			return {}
		return {"amount": _turn("PLAYERS", {"who": "OPPONENT", "did": "AMOUNT", "than": "fewer" if m.get_string(1) == "more" else "more", "amount": rival}), "n_min": 1}
	m = _m("^it's the first time (?:(\\S+) )?counters have been put on that (?:creature|permanent) this turn$", t)
	if m != null:
		var first_put := {"self": true}
		if m.get_string(1) != "":
			first_put["name"] = m.get_string(1)
		return {"of_trigger": {"amount": _turn("COUNTERS_PUT", first_put), "n_max": 1}, "then_only": true}
	t = RegEx.create_from_string("^(.+ dealt (?:combat |noncombat )?damage) this turn( by .+)$").sub(t, "$1$2 this turn")
	if not t.ends_with(" this turn"):
		return {}
	t = t.trim_suffix(" this turn")
	m = _m("^(?:it|~) was the (first|second|third|fourth|fifth) spell you cast$", t)
	if m != null:
		var nth_c := ["first", "second", "third", "fourth", "fifth"].find(m.get_string(1)) + 1
		return {"amount": _turn("NTH_CAST"), "n_min": nth_c, "n_max": nth_c}
	m = _m("^(no|an?|\\w+ or more) (.+?) attacked$", t)
	if m != null:
		var who_a: Dictionary = r._event_subject(m.get_string(2), false)
		var how_a := _how_many(m.get_string(1))
		if how_a.is_empty() or who_a.is_empty() or not OracleIr.words_known(who_a):
			return {}
		return _happened(how_a, "ATTACKS", {"who": "ANY"} if who_a == {"type": "creature"} else {"who": "ANY", "among": who_a})
	m = _m("^~ or another (.+?) entered(?: the battlefield)? under your control$", t)
	if m != null:
		var came: Variant = _kind_of(r, m.get_string(1))
		if came is Dictionary and not (came as Dictionary).is_empty():
			return {"any": [{"self_is": {"entered_this_turn": true}}, {"amount": {"expr": "ENTERED_TURN", "who": "YOU", "among": came}, "n_min": 1}]}
		return {}
	if t == "a spell was warped":
		return _happened({"n_min": 1}, "WARPED", {"who": "ANY"})
	if t == "you turned a permanent face up":
		return _happened({"n_min": 1}, "FACT", {"who": "YOU", "fact": "turned_up"})
	m = _m("^(~|it) was dealt damage$", t)
	if m != null:
		return _happened({"n_min": 1}, "HURT_SELF", {}) if m.get_string(1) == "~" or r._self_it else {}
	m = _m("^(\\w+) or more damage was dealt to (~|it)$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _happened({"n_min": OracleIr._num(m.get_string(1))}, "HURT_SELF", {}) if m.get_string(2) == "~" or r._self_it else {}
	m = _m("^~ (?:has )?dealt (\\w+) or more damage$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _happened({"n_min": OracleIr._num(m.get_string(1))}, "DEALT", {})
	m = _m("^an? (?:([a-z]+|\\+1/\\+1|-1/-1) )?counter was put on (~|a permanent under your control|a permanent you controlled|a permanent you control)$", t)
	if m != null:
		var put := {"self": true} if m.get_string(2) == "~" else {"who": "YOU"}
		if m.get_string(1) != "":
			put["name"] = m.get_string(1)
		return _happened({"n_min": 1}, "COUNTERS_PUT", put)
	## "a player was dealt combat damage by a Zombie", "an opponent was dealt damage", "a player was dealt 6 or more combat damage"
	m = _m("^(you|an opponent|a player|one of their opponents) (?:was|were|has been|have been|been) dealt (?:(\\w+) or more )?(combat |noncombat )?damage(?: by an? (.+))?$", t)
	if m != null:
		if m.get_string(1) == "one of their opponents" and not r._player_event:
			return {}
		var hurt := {"who": PLAYERS[m.get_string(1)]}
		var n := OracleIr._num(m.get_string(2)) if m.get_string(2) != "" else 1
		if n <= 0:
			return {}
		if m.get_string(2) != "":
			hurt["most"] = true
		if m.get_string(3) != "":
			hurt["combat"] = m.get_string(3) == "combat "
		if m.get_string(4) != "":
			var by: Dictionary = r._event_subject(m.get_string(4), false)
			if by.is_empty() or not OracleIr.words_known(by):
				return {}
			hurt["by_q"] = by
		if m.get_string(1) == "one of their opponents":
			return {"amount": {"expr": "OF_SEAT", "who": "TRIGGER_PLAYER", "n": _turn("DAMAGE", hurt)}, "n_min": n}
		return _happened({"n_min": n}, "DAMAGE", hurt)
	m = _m("^(you|an opponent) cast an? (white|blue|black|red|green) or (white|blue|black|red|green) spell$", t)
	if m != null:
		return {"amount": {"expr": "CAST_TURN", "who": PLAYERS[m.get_string(1)], "words": [], "any_of": [m.get_string(2), m.get_string(3)]}, "n_min": 1}
	m = _m("^an opponent drawn (\\w+) or more cards$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"amount": _turn("PLAYERS", {"who": "OPPONENT", "did": "DREW", "n": OracleIr._num(m.get_string(1))}), "n_min": 1}
	m = _m("^you sacrificed an? (.+)$", t)
	if m != null:
		var sac: Variant = _kind_of(r, m.get_string(1))
		return _happened({"n_min": 1}, "SACRIFICED", {"who": "YOU", "among": sac}) if sac is Dictionary else {}
	## "a creature left the battlefield under your control", "no permanents left the battlefield", "a permanent you controlled left ..."
	m = _m("^(an?|no|\\w+ or more) (.+?)( you controlled)? left the battlefield( under your control)?$", t)
	if m != null:
		return _moved(r, m.get_string(1), m.get_string(2), "LEFT", {"who": "YOU" if m.get_string(3) + m.get_string(4) != "" else "ANY"})
	m = _m("^(an?|no|\\w+ or more) (cards?|.+? cards?) left your graveyard$", t)
	if m != null:
		return _moved(r, m.get_string(1), m.get_string(2), "LEFT_YARD", {"who": "YOU"})
	m = _m("^(an?|no|\\w+ or more) (cards?|.+? cards?) (?:was|were) put into exile$", t)
	if m != null:
		return _moved(r, m.get_string(1), m.get_string(2), "INTO_EXILE", {"who": "ANY"})
	m = _m("^(an?|no|\\w+ or more) (.+?) (?:was|were) (?:put into|returned to) your hand from the battlefield$", t)
	if m != null:
		return _moved(r, m.get_string(1), m.get_string(2), "LEFT", {"who": "YOU", "to": "HAND"})
	## "a land you controlled was put into a graveyard from the battlefield", "three or more cards were put into your graveyard from anywhere
	## other than the battlefield"
	m = _m("^(an?|no|\\w+ or more) (.+?)( you controlled)? (?:was|were) put into (your|a|an opponent's) graveyard from (the battlefield|anywhere|anywhere other than the battlefield)$", t)
	if m != null:
		var yard := {"who": PLAYERS[m.get_string(4)]}
		if m.get_string(3) != "":
			if m.get_string(4) != "a":
				return {}
			yard = {"who": "YOU", "held": true}
		if m.get_string(5) == "the battlefield":
			yard["from"] = ["BATTLEFIELD"]
			if _m("\\bcards?$", m.get_string(2)) == null:
				yard["tokens"] = true
		elif _m("\\bcards?$", m.get_string(2)) == null:
			return {}
		elif m.get_string(5) != "anywhere":
			yard["not_from"] = "BATTLEFIELD"
		return _moved(r, m.get_string(1), m.get_string(2), "YARD", yard)
	return {}


static func _moved(r: OracleIr, many: String, what: String, of: String, more: Dictionary) -> Dictionary:
	var how := _how_many(many)
	var kind: Variant = _kind_of(r, what)
	if how.is_empty() or not (kind is Dictionary):
		return {}
	if not (kind as Dictionary).is_empty():
		more["among"] = kind
	return _happened(how, of, more)


## What is true of the players counted: "control more lands than you", "four or more cards in hand", "have three or more poison counters".
static func _of_players(r: OracleIr, said: String) -> Dictionary:
	var m := _m("^controls? (more|fewer) (.+?) than you$", said)
	if m != null:
		var than: Variant = r._count_expr(m.get_string(2) + " you control")
		return {"did": "AMOUNT", "than": m.get_string(1), "amount": than} if than is Dictionary and OracleIr.words_known(than) else {}
	m = _m("^(?:(?:has|have) )?(\\w+) or more (cards in hand|poison counters)$", said)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"did": "AMOUNT", "n": OracleIr._num(m.get_string(1)), "amount": {"expr": "POISON"} if m.get_string(2) == "poison counters" else {"query": {"zone": "HAND"}}}
	m = _m("^(?:controls?|has|have) (?:an? )(.+)$", said)
	if m != null and _m("\\b(?:life|counters?|hand|graveyard|least|most|greatest)\\b", said) == null:
		var some: Variant = r._count_expr(m.get_string(1) + " you control")
		return {"did": "AMOUNT", "n": 1, "amount": some} if some is Dictionary and OracleIr.words_known(some) else {}
	return {}


static func _life(what: String, who: String) -> Dictionary:
	return _turn("LIFE_LOST" if what == "lost" else "LIFE_GAINED", {"who": {"you": "YOU", "your opponents": "OPPONENT", "all players": "ANY"}[who]})


static func amount(r: OracleIr, phrase: String) -> Variant:
	var p := phrase.strip_edges().to_lower().trim_suffix(".")
	var m := _m("^the (?:total )?(?:amount of )?life (you|your opponents)(?:'ve| have)? (lost|gained) this turn$", p)
	if m != null:
		return _life(m.get_string(2), m.get_string(1))
	m = _m("^the total (?:amount of )?life (lost|gained) by (all players|your opponents|you) this turn$", p)
	if m != null:
		return _life(m.get_string(1), m.get_string(2))
	m = _m("^the (greatest|highest|total) mana value (?:among|of) (other )?(?:(noncreature|creature|artifact|enchantment|instant and sorcery|instant and/or sorcery) )?spells you've cast this turn$", p)
	if m != null and m.get_string(3) != "noncreature":
		var out := {"who": "YOU", "stat": "sum" if m.get_string(1) == "total" else "max"}
		if m.get_string(2) != "":
			out["other"] = true
		if m.get_string(3) != "":
			out["types"] = Array(m.get_string(3).replace("and/or", "and").capitalize().replace(" And ", ",").split(","))
		return _turn("CAST_MV", out)
	if _m("^the (?:greatest )?mana value (?:of a commander you own on the battlefield or in the command zone|among your commanders)$", p) != null:
		return {"expr": "COMMANDER_MV"}
	if r._spell_trigger and _m("^(?:the mana value of (?:that|the) spell|(?:that|the) spell's mana value)$", p) != null:
		return {"expr": "SPELL_MV"}
	if p == "the amount of life you gained" and str(r._event_on) in ["LIFE_GAINED", "EV_LIFE_GAINED"]:
		return {"expr": "EVENT_AMOUNT"}
	## "with mana value less than or equal to that damage", "where X is the amount of damage ~ dealt to that player"
	if r._amount_event and (r._damaged_player or str(r._event_on).contains("DAMAGE")) and not r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]).contains("DAMAGE")) \
			and _m("^(?:that damage|the damage(?: dealt)?|the (?:amount of )?damage (?:~|it) dealt(?: to that player)?)$", p) != null:
		return {"expr": "EVENT_AMOUNT"}
	## "draw cards equal to the power of target creature you control"
	m = _m("^(?:the (power|toughness|mana value) of (target [^,]+)|(target [^,]+?)'s (power|toughness|mana value))$", p)
	if m != null:
		var slot := r._target(m.get_string(2) + m.get_string(3))
		var stat := m.get_string(1) + m.get_string(4)
		return {"expr": "TARGET_MV" if stat == "mana value" else "TARGET_" + stat.to_upper(), "target": slot} if slot >= 0 else null
	if _m("^the (?:greatest|highest) number of cards an opponent has drawn this turn$", p) != null:
		return _turn("MOST_DRAWN", {"who": "OPPONENT"})
	m = _m("^the greatest number of (.+?) that have a creature type in common$", p)
	if m != null:
		var kin := _things(r, m.get_string(1))
		return {"expr": "MOST_ALIKE", "among": kin} if not kin.is_empty() else null
	m = _m("^the total amount of (noncombat |combat )?damage dealt to your opponents this turn$", p)
	if m != null:
		return _turn("DAMAGE", {"who": "OPPONENT"} if m.get_string(1) == "" else {"who": "OPPONENT", "combat": m.get_string(1) == "combat "})
	m = _m("^two plus the total (number of cards .+)$", p)
	if m != null:
		var both: Variant = r._amount_phrase("the " + m.get_string(1))
		return {"expr": "SUM", "of": [2, both]} if both is Dictionary else null
	m = _m("^the (?:total )?(?:amount of )?damage (?:already )?dealt to (~|it|you) this turn( by sources you control(?:led)?)?$", p)
	if m != null:
		if m.get_string(1) == "you":
			return _turn("HURT_ME") if m.get_string(2) == "" else null
		if m.get_string(1) == "it" and not r._self_it:
			return null
		return _turn("HURT_SELF", {"by": "YOU"} if m.get_string(2) != "" else {})
	## "the number of Zombies you control or the number of Zombie cards in your graveyard, whichever is greater"
	m = _m("^(.+?) or (the .+?),? whichever is (?:greater|higher)$", p)
	if m != null:
		var one := m.get_string(1)
		return _greater({"expr": "NUMBER", "add": int(one)} if one.is_valid_int() else r._amount_phrase(one), r._amount_phrase(m.get_string(2)))
	## "the greatest power among creatures you control and creature cards in your graveyard"
	m = _m("^(the (?:greatest|highest) (?:power|toughness|mana value) among )(.+? you control) and (.+? in your graveyard)$", p)
	if m != null:
		return _greater(r._amount_phrase(m.get_string(1) + m.get_string(2)), r._amount_phrase(m.get_string(1) + m.get_string(3)))
	return null


static func _greater(a: Variant, b: Variant) -> Variant:
	if not a is Dictionary or not b is Dictionary or (a as Dictionary).is_empty() or (b as Dictionary).is_empty() or not OracleIr.words_known(a) or not OracleIr.words_known(b):
		return null
	return {"expr": "MAX", "of": [int(a["add"]) if str((a as Dictionary).get("expr", "")) == "NUMBER" else a, b]}


## Sentences whose amount comes in other words than the readers know, as the same with an X: "mill(s) cards equal to A" = "mill(s) X cards, where
## X is A", "discards a card for each A" = "discards X cards, where X is the number of A".
const AS_X := [
	["^(.*?\\b(?:draws?|mills?|discards?)) cards equal to (.+)$", "$1 X cards, where X is $2"],
	["^(.*?\\b(?:gains?|loses?)) life equal to (.+)$", "$1 X life, where X is $2"],
	["^(.*?\\b(?:puts?)) a number of (.+? counters on .+?) equal to (.+)$", "$1 X $2, where X is $3"],
	["^(.*?\\b(?:creates?)) a number of (.+? tokens.*?) equal to (.+)$", "$1 X $2, where X is $3"],
	["^(.+? deals) damage (to .+?) equal to (.+)$", "$1 X damage $2, where X is $3"],
	["^(.+? deals) damage equal to (.+?) (to .+)$", "$1 X damage $3, where X is $2"],
	["^add an amount of (\\{[wubrgc]\\}) equal to (.+)$", "add X $1, where X is $2"],
	["^(.*?\\bdiscards?) a card for each (.+)$", "$1 X cards, where X is the number of $2"],
	["^(.*?\\bsacrifices?) an? (creature|permanent|artifact|land|enchantment)( of their choice)? for each (.+)$", "$1 X $2s$3, where X is the number of $4"],
	["^(.*?\\bloses?|.*?\\bgains?) (\\d+) life for each (.+)$", "$1 X life, where X is $2 times the number of $3"],
	["^(distribute|you may distribute) a number of (\\S+) counters equal to (.+?) among (any number of .+)$", "$1 X $2 counters among $4, where X is $3"],
]


static func sentence(r: OracleIr, s: String) -> bool:
	## ("Draw cards equal to the sacrificed creature's toughness, then discard cards equal to its power": that creature's)
	var its := _m("\\bits (?:power|toughness|mana value)\\b", s)
	if its != null:
		var gone := _m("\\bthe sacrificed (creature|permanent|artifact)'s ", r._ability_text)
		if gone != null:
			s = RegEx.create_from_string("(?i)\\bits (power|toughness|mana value)\\b").sub(s, "the sacrificed %s's $1" % gone.get_string(1).to_lower(), true)
	## ("a nonland permanent an opponent owns enters under your control, they lose life ...": its owner)
	if _m("^they (?:lose|discard|mill|sacrifice)\\b", s) != null and r._event_query.get("own") == false:
		s = RegEx.create_from_string("(?i)^they (\\w+)").sub(s, "its owner $1s")
	## ("Sacrifice ~: It deals damage equal to the number of charge counters on it to any target", "~ deals ... on it": its own)
	if r._effects.is_empty() and r._targets.is_empty() and _m("^(?:~|it) deals\\b", s) != null and _m("\\bcounters on it\\b", s) != null and (s.begins_with("~") or r._no_event):
		return r._clause(RegEx.create_from_string("(?i)^it deals\\b").sub(s, "~ deals").replace(" counters on it", " counters on ~"))
	## ("Choose a creature type. Draw a card for each permanent you control of that type.")
	if s.contains(" of that type") and r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "CHOOSE_TYPE"):
		return r._clause(s.replace(" of that type", " of the chosen type"))
	if s.contains(", whichever is "):
		return r._clause(s.replace(", whichever is ", " whichever is "))
	## "distribute X +1/+1 counters among any number of creatures you control" / "... among it and any number of commanders" (no targets)
	var spread := _m("^(?:you )?distribute (\\w+|that many) ([+-]\\d/[+-]\\d|[a-z]+) counters among (~ and |it and )?any number of ([^,]+)$", s)
	if spread != null and _m("\\btarget\\b", spread.get_string(4)) == null:
		var pool: Dictionary = r.EventWords._things(r, spread.get_string(4))
		var dn: Variant = r._that_much() if spread.get_string(1).to_lower() == "that many" else r._amt(spread.get_string(1))
		if pool.is_empty() or not OracleIr.words_known(pool) or dn == null or dn is int and int(dn) <= 0 or spread.get_string(3).to_lower() == "it and " and not r._self_it:
			return false
		var sp := {"n": dn, "name": spread.get_string(2).to_lower(), "among": pool}
		if spread.get_string(3) != "":
			sp["with_self"] = true
		r._effects.append({"kind": "SPLIT_AMONG", "params": sp})
		return true
	var low := s.to_lower()
	if low.contains("where x is") or low.contains("{x}"):
		return false
	for way in AS_X:
		var re := RegEx.create_from_string("(?i)" + str(way[0]))
		if re.search(s) != null:
			var e0 := r._effects.size()
			var t0 := r._targets.size()
			if r._clause(re.sub(s, str(way[1]))):
				return true
			r._effects.resize(e0)
			r._targets.resize(t0)
	return _made_for_each(r, s) or _then_also(r, s) or _and_its_kin(r, s)


## "For each opponent you attacked this turn, create a tapped and attacking 2/1 red Klingon Warrior creature token with haste.": that many at once
## (and "for each ..., investigate" that many times). "For each card discarded this way, put two +1/+1 counters on ~.": what the tally says.
static func _made_for_each(r: OracleIr, s: String) -> bool:
	var m := _m("^for each (.+?), (.+)$", s)
	if m == null or _m("\\b(?:that|it|its|them|their|they|those|target)\\b", m.get_string(2).replace("token that's a copy of ~", "")) != null \
			or _m("\\b(?:chosen|chose|target)\\b", m.get_string(1)) != null:
		return false
	var done := m.get_string(1).to_lower().ends_with(" this way") and _m("^(?:[a-z]+ )?card exiled this way$", m.get_string(1)) == null
	var n: Variant = OracleIr.MoreWords.this_way(r, m.get_string(1)) if done else r._count_expr(m.get_string(1))
	if done and not n is Dictionary:
		n = r._amount_phrase("the number of " + OracleIr.MoreWords.plural_head(m.get_string(1)))
		if n is Dictionary and str((n as Dictionary).get("expr", "")) == "":
			return false
	if not n is Dictionary or (n as Dictionary).is_empty() or not OracleIr.words_known(n):
		return false
	var e0 := r._effects.size()
	if not r._clause(m.get_string(2)) or r._effects.size() == e0:
		return false
	var fx: Dictionary = r._effects[e0]
	if r._effects.size() == e0 + 1 and str(fx["kind"]) == "CREATE_TOKEN" and fx["params"].get("count") is int:
		var many := (n as Dictionary).duplicate(true)
		many["mult"] = int(many.get("mult", 1)) * int(fx["params"]["count"])
		fx["params"]["count"] = many
		return true
	var body: Array = r._effects.slice(e0)
	r._effects.resize(e0)
	r._effects.append({"kind": "REPEAT", "params": {"n": n, "do": body}})
	return true


## "Target creature gets +1/+0 until end of turn for each creature you control and can't be blocked this turn.": one after the other
## "Enchanted creature and other creatures that share a creature type with it get +1/+1 until end of turn", "it and other creatures you
## control that share a creature type with it each get +2/+0 and gain undying until end of turn": the one, then its kin.
static func _and_its_kin(r: OracleIr, s: String) -> bool:
	var m := _m("^(enchanted creature|equipped creature|~|it) and other creatures( you control)? that share a creature type with it (?:each )?((?:gets?|gains?) .+)$", s)
	if m == null or (m.get_string(1) == "it" and not r._self_it):
		return false
	var said := RegEx.create_from_string("\\bget\\b").sub(RegEx.create_from_string("\\bgain\\b").sub(m.get_string(3), "gains", true), "gets", true)
	var e0 := r._effects.size()
	if not r._clause(("~" if m.get_string(1) == "it" else m.get_string(1)) + " " + said) or r._effects.size() != e0 + 1 or str((r._effects[e0] as Dictionary)["kind"]) != "PUMP":
		return false
	var kin: Dictionary = (r._effects[e0] as Dictionary).duplicate(true)
	var p: Dictionary = kin["params"]
	for k in ["self", "attached", "trigger_object"]:
		p.erase(k)
	p["each"] = {"type": "creature", "kin_of": "SELF" if m.get_string(1) in ["~", "it"] else "HOST"}
	(p["each"] as Dictionary).merge({"other": true} if m.get_string(1) in ["~", "it"] else {"not_host": true})
	if m.get_string(2) != "":
		(p["each"] as Dictionary)["controller"] = "SOURCE_CONTROLLER"
	r._effects.append(kin)
	return true


static func _then_also(r: OracleIr, s: String) -> bool:
	var m := _m("^((?:target|~|equipped|enchanted) ?.*? gets? [+-]\\S+ until end of turn(?: for each .+?|, where X is .+?)) and ((?:can't be blocked|gains?) .+)$", s)
	if m == null:
		return false
	var first := m.get_string(1)
	if not r._clause(first):
		return false
	return r._clause(("~ " if first.begins_with("~") else "that creature ") + m.get_string(2))
