extends RefCounted
## Sentences about dice ("Roll two d8 and choose one result. Draw cards equal to that result."), votes ("Starting with you, each player votes for
## time or knowledge. If time gets more votes, ...") and things done once for each of something. What they do is in
## engine/abilities/dice_effects.gd (DiceEffects).
## No class_name: preload it (DiceWords).

const SIDES := {"four": 4, "six": 6, "eight": 8, "ten": 10, "twelve": 12, "20": 20, "twenty": 20}


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _rolled(r: OracleIr) -> bool:
	return r._dice or r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "ROLL_DIE")


static func _ballot(r: OracleIr) -> Array:
	for i in range(r._effects.size() - 1, -1, -1):
		if str((r._effects[i] as Dictionary)["kind"]) == "VOTE":
			return ((r._effects[i] as Dictionary)["params"] as Dictionary).get("options", ["?"])
	return r._votes


## "the result", "the other result", "even result", "time votes": an amount, null when it's none of these.
static func amount(r: OracleIr, phrase: String) -> Variant:
	var p := phrase.strip_edges().to_lower()
	var here := _rolled(r)
	if here or r._event_on in ["DICE_ROLLED", "EV_DIE"]:
		var m := _m("^(?:the|that) (?:result|roll)(?: (minus|plus) (\\d+|one))?$", p)
		if m != null:
			var d := {"expr": "DIE" if here else "EVENT_AMOUNT"}
			if m.get_string(1) != "":
				d["add"] = OracleIr._num(m.get_string(2)) * (1 if m.get_string(1) == "plus" else -1)
			return d
	if here:
		if p == "the other result":
			return {"expr": "DIE", "of": "OTHER"}
		if p == "the total of those results":
			return {"expr": "DIE", "of": "TOTAL"}
		var kind := _m("^(?:the number of )?(even|odd|different) results?$", p)
		if kind != null:
			return {"expr": "DIE", "of": kind.get_string(1).to_upper()}
		kind = _m("^(?:the number of )?results? of (\\d+)$", p)
		if kind != null:
			return {"expr": "DIE", "of": "EQ", "v": int(kind.get_string(1))}
	if r._event_on == "EV_VOTED":
		var fellow := _m("^(?:the number of )?opponents? who voted for a choice you (didn't vote|voted) for$", p)
		if fellow != null:
			return {"expr": "VOTES", "of": "@AGREED" if fellow.get_string(1) == "voted" else "@DISAGREED"}
	if _m("^(?:the number of )?cards? drawn this way$", p) != null and r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "DRAW"):
		return {"expr": "DRAWN_THIS_WAY"}
	var names := _ballot(r)
	if names.is_empty():
		return null
	var v := _m("^(?:the number of )?(.+?) votes?$", p)
	if v != null and names.has(v.get_string(1)):
		return {"expr": "VOTES", "of": v.get_string(1)}
	if _m("^(?:the number of )?votes? you received$", p) != null:
		return {"expr": "VOTES", "of": "@YOU"}
	if _m("^(?:the number of )?votes? an opponent received$", p) != null:
		return {"expr": "VOTES", "of": "@FOE"}
	return null


static func sentence(r: OracleIr, s: String) -> bool:
	for reader in [_shuffled_in, _unless_each, roll, _if_result, _same, _vote, _if_votes, _voted, _voters, _faces, _planes, _for_each]:
		var e0 := r._effects.size()
		var t0 := r._targets.size()
		if (reader as Callable).call(r, s):
			return true
		r._effects.resize(e0)
		r._targets.resize(t0)
	return false


# --- Dice -------------------------------------------------------------------------------------------------------------------------------

## "Roll a d20.", "roll two d4 and choose one result", "roll X six-sided dice", "roll a d20 and add the number of cards in your hand", with the
## results table under it (OracleIr.die_table).
static func roll(r: OracleIr, s: String) -> bool:
	## ("roll a d20 for each player being attacked and ignore all but the highest roll": only one player is ever attacked here)
	if _m("^roll a d20 for each player being attacked and ignore all but the highest roll$", s) != null:
		return roll(r, "roll a d20")
	## "Roll a six-sided die plus an additional six-sided die for each mana from Treasures spent to activate this ability."
	var plus := _m("^(roll an? (.+?)) plus an additional \\2 for each (.+)$", s)
	if plus != null:
		var more_dice: Variant = r._count_expr(plus.get_string(3))
		if not (more_dice is Dictionary) or not roll(r, plus.get_string(1)):
			return false
		((r._effects.back() as Dictionary)["params"] as Dictionary)["n"] = {"expr": "SUM", "of": [1, more_dice]}
		return true
	var m := _m("^(?:you )?roll (an?|two|three|four|five|six|x|\\d+) (?:d(\\d+)|(four|six|eight|ten|twelve|twenty|20)-sided (?:die|dice))"
		+ "(?: and (choose one result|ignore the lower roll|add (.+)|subtract (.+)))?$", s)
	if m == null:
		return false
	var p := {"sides": int(m.get_string(2)) if m.get_string(2) != "" else int(SIDES[m.get_string(3).to_lower()]), "table": []}
	var n: Variant = 1 if m.get_string(1).to_lower() in ["a", "an"] else r._amt(m.get_string(1))
	if not (n is int and int(n) == 1):
		p["n"] = n
	if m.get_string(4).to_lower() == "choose one result":
		p["keep"] = "CHOOSE"
	elif m.get_string(4).to_lower() == "ignore the lower roll":
		p["keep"] = "HIGHEST"
	if p.has("keep") and not (n is int and int(n) == 2):
		return false
	for k in [["add", 5], ["sub", 6]]:
		if m.get_string(int(k[1])) == "":
			continue
		var more: Variant = r._amount_phrase(m.get_string(int(k[1])))
		if more == null:
			return false
		p[str(k[0])] = more
	for raw in OracleIr.die_table:
		var row: Dictionary = raw
		var got := _row(r, str(row.text), p["table"])
		if got.is_empty():
			return false
		got.merge({"min": int(row["min"]), "max": int(row["max"]), "text": str(row.text)})
		(p["table"] as Array).append(got)
	r._effects.append({"kind": "ROLL_DIE", "params": p})
	r._dice = true
	return true


## "If you search your library this way, shuffle.": after "for each time vote, search ...", once if there was a vote
static func _shuffled_in(r: OracleIr, s: String) -> bool:
	if _m("^if you search your library this way, shuffle$", s) == null or r._effects.is_empty():
		return false
	var last: Dictionary = r._effects.back()
	if str(last["kind"]) != "REPEAT" or not str(last["params"]).contains("SEARCH"):
		return false
	r._effects.append({"kind": "SHUFFLE", "params": {"if_cond": {"amount": ((last["params"] as Dictionary)["n"] as Dictionary).duplicate(true), "n_min": 1}}})
	return true


## "For each opponent, you create a 2/2 black Zombie creature token unless that player sacrifices a creature of their choice."
static func _unless_each(r: OracleIr, s: String) -> bool:
	var m := _m("^for each opponent, (you .+?) unless that player (sacrifices|discards|pays) (.+)$", s)
	if m == null or r._targets.size() > 0:
		return false
	var what := _about(r, m.get_string(1))
	if what.is_empty():
		return false
	var p := {"who": "EACH_OPPONENT", "link": "seat_%d" % (r._effects.size() + 1), "may": true, "bot": false, "else": what,
		"prompt": "%s %s?" % [m.get_string(2).trim_suffix("s").capitalize(), m.get_string(3).trim_suffix(" of their choice")]}
	if m.get_string(2).to_lower() == "pays":
		if _m("^(?:\\{[^}]+\\})+$", m.get_string(3)) == null:
			return false
		p["pay"] = m.get_string(3)
		p["do"] = []
	else:
		var rd := OracleIr.new()
		if not rd._read_effects("%s %s" % [m.get_string(2).trim_suffix("s"), m.get_string(3).trim_suffix(" of their choice")]) or rd._effects.size() != 1 \
				or not str((rd._effects[0] as Dictionary)["kind"]) in ["SACRIFICE", "DISCARD"] or not rd._targets.is_empty():
			return false
		((rd._effects[0] as Dictionary)["params"] as Dictionary)["as_seat"] = true
		p["do"] = rd._effects
	r._effects.append({"kind": "AS_PLAYERS", "params": p})
	return true


## One row of the results: read as if it came right after what was done before the roll, so "those cards" and "that creature" are the same ones.
static func _row(r: OracleIr, text: String, before: Array) -> Dictionary:
	## ("Create two of those tokens.": the ones of the first row)
	var more := _m("^create (one|two|three|four) of those tokens(\\. You may roll again)?$", text)
	if more != null and not before.is_empty():
		var made: Dictionary = (before[0] as Dictionary).duplicate(true)
		var its: Array = made["effects"]
		if its.size() != 1 or not str((its[0] as Dictionary)["kind"]).begins_with("CREATE_"):
			return {}
		if more.get_string(1).to_lower() != "one":
			if str((its[0] as Dictionary)["kind"]) != "CREATE_TOKEN":
				return {}
			((its[0] as Dictionary)["params"] as Dictionary)["count"] = OracleIr._num(more.get_string(1))
		if more.get_string(2) != "":
			its.append({"kind": "MAY", "params": {"link": "may_again", "prompt": "Roll again?"}})
			its.append({"kind": "ROLL_AGAIN", "params": {"if_link": "may_again"}})
		return {"effects": its, "targets": made["targets"]}
	var rd := OracleIr.new()
	r._context_to(rd)
	rd._dice = true
	rd._x_override = r._x_override
	rd._pay_links = r._pay_links + 10 * (before.size() + 1)
	rd._targets = r._targets.duplicate(true)
	for i in rd._targets.size():
		(rd._targets[i] as Dictionary)["outer"] = i
	rd._effects = r._effects.duplicate(true)
	if not rd._read_effects(text) or rd._effects.slice(0, r._effects.size()) != r._effects:
		return {}
	return {"effects": rd._effects.slice(r._effects.size()), "targets": rd._targets}


## "Put a number of charge counters on ~ equal to the result.", "You gain life equal to the result.": that many, X in what the reader knows
static func _same(r: OracleIr, s: String) -> bool:
	if r._x_override != null and _m("\\bx\\b", s) != null:
		return false
	var which := "(the result|that result|the other result|the total of those results|the number of [\\w' ]+? votes)"
	var text := ""
	var n: Variant = null
	var m := _m("^(.*?)\\ba number of (.+?) equal to " + which + "(.*)$", s)
	if m != null:
		n = amount(r, m.get_string(3))
		text = m.get_string(1) + "x " + m.get_string(2) + m.get_string(4)
	else:
		m = _m("^(.*?)\\b(life|cards|damage) equal to " + which + "(.*)$", s)
		if m != null:
			n = amount(r, m.get_string(3))
			text = m.get_string(1) + "x " + m.get_string(2) + m.get_string(4)
	if n == null:
		return false
	text = RegEx.create_from_string("(?i)\\bsearch your library for x\\b").sub(text, "search your library for up to x").replace("scry x cards", "scry x")
	return _with_x(r, text, n)


static func _with_x(r: OracleIr, text: String, n: Variant) -> bool:
	var had: Variant = r._x_override
	r._x_override = n
	var ok := r._clause(text)
	r._x_override = had
	return ok


## "If the result is 3 or less, ...", "If you rolled 6 or higher, ...", "If the result is equal to or less than the number of Robots you control, ..."
static func _if_result(r: OracleIr, s: String) -> bool:
	var here := _rolled(r)
	if not here and not r._event_on in ["DICE_ROLLED", "EV_DIE"]:
		return false
	var die := {"expr": "DIE"} if here else {"expr": "EVENT_AMOUNT"}
	var cond := {}
	var body := ""
	var m := _m("^if (?:the (?:result|roll) (?:is|was)|you rolled) (\\d+)(?: or (less|lower|higher|more|greater))?, (.+)$", s)
	if m != null:
		var at := int(m.get_string(1))
		cond = {"amount": die, "n_min": at if not m.get_string(2) in ["less", "lower"] else -999}
		if not m.get_string(2) in ["higher", "more", "greater"]:
			cond["n_max"] = at
		body = m.get_string(3)
	## ("If you rolled 6 or higher, instead create that token and a Treasure token": the Treasure is what's more)
	if not cond.is_empty() and r._effects.size() == 1 and str((r._effects[0] as Dictionary)["kind"]) == "CREATE_TOKEN":
		body = RegEx.create_from_string("(?i)^instead create that token and ").sub(body, "create ")
	m = _m("^if any of those results was (\\d+) or higher, (.+)$", s)
	if m != null:
		cond = {"amount": {"expr": "DIE", "of": "MAX"}, "n_min": int(m.get_string(1))}
		body = m.get_string(2)
	m = _m("^if you rolled (\\d+) exactly (two|three|four|five|six|seven) times, (.+)$", s)
	if m != null and here:
		var times := OracleIr._num(m.get_string(2))
		cond = {"amount": {"expr": "DIE", "of": "EQ", "v": int(m.get_string(1))}, "n_min": times, "n_max": times}
		body = m.get_string(3)
	m = _m("^if the result is (equal to or less than|less than or equal to|less than|equal to|greater than) (the number of .+?|~'s mana value), (.+)$", s)
	if m != null and here:
		var than: Variant = r._amount_phrase(m.get_string(2))
		if than == null:
			return false
		cond = {"amount": {"expr": "DIE", "less": than}, "n_min": -999, "n_max": 0}
		match m.get_string(1).to_lower():
			"less than":
				cond["n_max"] = -1
			"equal to":
				cond["n_min"] = 0
			"greater than":
				cond.erase("n_max")
				cond["n_min"] = 1
		body = m.get_string(3)
	## "If the result is greater than the damage dealt or the result is 12, double ..."
	m = _m("^if the result is greater than the damage dealt or the result is (\\d+), (.+)$", s)
	if m != null and here and r._amount_event:
		cond = {"any": [{"amount": {"expr": "DIE", "less": {"expr": "EVENT_AMOUNT"}}, "n_min": 1}, {"amount": {"expr": "DIE"}, "n_min": int(m.get_string(1)), "n_max": int(m.get_string(1))}]}
		body = m.get_string(2)
	if cond.is_empty():
		return false
	var from := r._effects.size()
	var that := RegEx.create_from_string("(?i)\\bthat (?:much (damage|life)|many (cards))\\b")
	if that.search(body) != null:
		if r._x_override != null or not _with_x(r, that.sub(body, "x $1$2"), die):
			return false
	elif not r._clause(body):
		return false
	r._gate_effects(from, cond)
	return true


# --- Votes ------------------------------------------------------------------------------------------------------------------------------

static func _vote(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:starting with you, )?each player (secretly )?votes for (.+?)(?:, then those votes are revealed)?$", s)
	if m == null:
		return false
	var what := m.get_string(2)
	var p := {}
	if m.get_string(1) != "":
		p["secret"] = true
	var things := _m("^(up to one |an? )(.+)$", what)
	if _m("^a player$", what) != null:
		p["players"] = "ALL"
	elif _m("^another player$", what) != null:
		p["players"] = "OTHERS"
	elif things != null:
		if things.get_string(1).to_lower().begins_with("up"):
			p["may"] = true
		var card := _m("^(.+?) card in your graveyard$", things.get_string(2))
		var q: Variant = r._card_filter(card.get_string(1)) if card != null else r._general_query("target " + things.get_string(2))
		if not (q is Dictionary) or (q as Dictionary).is_empty() or not OracleIr.words_known(q):
			return false
		p["query"] = (q as Dictionary).duplicate(true)
		if card != null:
			(p["query"] as Dictionary)["zone"] = "GRAVEYARD"
			p["hostile"] = false
	else:
		var words := RegEx.create_from_string("(?i)^([\\w' ]+?)(?:, ([\\w' ]+?))?(?:, ([\\w' ]+?))?,? or ([\\w' ]+)$").search(what)
		if words == null:
			return false
		var options: Array = []
		for i in range(1, 5):
			if words.get_string(i) != "":
				options.append(words.get_string(i).to_lower())
		p["options"] = options
	r._effects.append({"kind": "VOTE", "params": p})
	r._votes = p.get("options", ["?"])
	return true


static func _if_votes(r: OracleIr, s: String) -> bool:
	var m := _m("^if (.+?) gets more votes( or the vote is tied)?, (.+)$", s)
	if m == null or not _ballot(r).has(m.get_string(1).to_lower()):
		return false
	var from := r._effects.size()
	var body := m.get_string(3)
	if not r._clause(body):
		return false
	r._gate_effects(from, {"amount": {"expr": "VOTES", "of": m.get_string(1).to_lower(), "lead": true}, "n_min": 0 if m.get_string(2) != "" else 1})
	return true


static func _voted(r: OracleIr, s: String) -> bool:
	if _m("^you choose how each player votes this turn$", s) != null:
		r._effects.append({"kind": "VOTES_FOR_ALL", "params": {}})
		return true
	if _ballot(r).is_empty():
		return false
	var act := ""
	var m := _m("^(exile|destroy) each (?:permanent|creature) with the most votes or tied for most votes$", s)
	if m != null:
		act = m.get_string(1).to_upper()
	elif _m("^return each card with the most votes or tied for most votes to your hand$", s) != null:
		act = "HAND"
	elif _m("^~ gains protection from each color with the most votes or tied for most votes$", s) != null:
		act = "COLORS"
	elif _m("^for each creature with one or more votes, put that many stun counters on it, then tap it$", s) != null:
		act = "STUN"
	elif _m("^if no (?:creature|permanent) got votes, .+$", s) != null:
		var from := r._effects.size()
		if not r._clause(s.substr(s.find(", ") + 2)):
			return false
		r._gate_effects(from, {"amount": {"expr": "VOTES"}, "n_max": 0})
		return true
	if act == "":
		return false
	r._effects.append({"kind": "VOTED_ACT", "params": {"act": act}})
	return true


## "each opponent who voted for a choice you voted for creates a Treasure token", "each player who received no votes may ...", "each opponent who
## lost 3 or more life this turn ...": like each opponent (player), only fewer of them
static func _voters(r: OracleIr, s: String) -> bool:
	var both := _m("^you and (each opponent who voted for a choice you voted for) (may .+)$", s)
	if both != null:
		return r._clause("you " + both.get_string(2)) and _voters(r, "%s %s" % [both.get_string(1), both.get_string(2)])
	var fewer := {"^each opponent who voted for a choice you voted for (.+)$": ["AGREED", "each opponent "],
		"^each opponent who voted for a choice you didn't vote for (.+)$": ["DISAGREED", "each opponent "],
		"^each player who received no votes (.+)$": ["NO_VOTES", "each player "]}
	for pattern in fewer:
		var m := _m(pattern, s)
		if m == null:
			continue
		var from := r._effects.size()
		if not r._clause(str(fewer[pattern][1]) + m.get_string(1)) or r._effects.size() != from + 1:
			return false
		var p: Dictionary = (r._effects[from] as Dictionary)["params"]
		var key := "for" if p.has("for") else "who"
		if not str(p.get(key, "")) in ["EACH_OPPONENT", "EACH_PLAYER"]:
			return false
		p[key] = fewer[pattern][0]
		return true
	## "For each vote an opponent received, ~ deals 2 damage to that player ...": each of them on their own
	var got := _m("^for each vote an opponent received, (.+)$", s)
	if got != null and not _ballot(r).is_empty():
		var do := _about(r, got.get_string(1))
		if do.is_empty():
			return false
		r._effects.append({"kind": "AS_PLAYERS", "params": {"who": "EACH_OPPONENT", "link": "seat_%d" % (r._effects.size() + 1),
			"do": [{"kind": "REPEAT", "params": {"n": {"expr": "VOTES", "of": "@THAT"}, "do": do}}]}})
		return true
	## "For each money vote, choose a permanent owned by the voter and gain control of it."
	got = _m("^for each (.+?) vote, (.+ the voter .+)$", s)
	if got != null and _ballot(r).has(got.get_string(1).to_lower()):
		var each := _about(r, got.get_string(2).replace("the voter's", "that player's").replace("owned by the voter", "that player owns").replace("the voter", "that player"))
		if each.is_empty():
			return false
		r._effects.append({"kind": "AS_PLAYERS", "params": {"who": "EACH_PLAYER", "link": "seat_%d" % (r._effects.size() + 1),
			"do": [{"kind": "REPEAT", "params": {"n": {"expr": "VOTES", "of": got.get_string(1).to_lower(), "by": "THAT"}, "do": each}}]}})
		return true
	return false


## What is said about "that player", read as if they set a trigger off (AS_PLAYERS says who it is, one at a time).
static func _about(r: OracleIr, text: String) -> Array:
	var rd := OracleIr.new()
	r._context_to(rd)
	rd._player_event = true
	rd._no_event = false
	rd._damaged_player = false
	rd._is_spell = false
	rd._event_on = "EV_FACED"
	rd._pay_links = r._pay_links + 20
	## ("They sacrifice a creature": "that player sacrifices a creature")
	var t := text
	var they := _m("^they (\\w+) (.+)$", text)
	if they != null:
		var verb := they.get_string(1).to_lower()
		t = "that player %s %s" % [verb if verb in ["may", "can't", "each"] else {"have": "has", "search": "searches"}.get(verb, verb + "s"), they.get_string(2)]
	if not rd._read_effects(t) or not rd._targets.is_empty():
		return []
	return rd._effects


## "Each opponent faces a villainous choice — That player sacrifices a creature of their choice, or you draw a card." (CR 701.55)
static func _faces(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:then )?(.+?) faces a villainous choice — (.+)$", s)
	if m == null:
		return false
	var who := ""
	var bled := _m("^each opponent who lost (\\d+) or more life this turn$", m.get_string(1))
	if bled != null:
		who = "BLED_" + bled.get_string(1)
	elif m.get_string(1).to_lower() == "defending player":
		who = "DEFENDER"
	else:
		who = r.SmallWords._who(r, m.get_string(1))
	if who == "":
		return false
	var text := m.get_string(2)
	var at := text.find(", or ")
	while at > 0:
		var a := _about(r, text.substr(0, at).replace("hat opponent", "hat player"))
		var b := _about(r, text.substr(at + 5).replace("hat opponent", "hat player"))
		if not a.is_empty() and not b.is_empty():
			r._effects.append({"kind": "AS_PLAYERS", "params": {"who": who, "link": "seat_%d" % (r._effects.size() + 1), "do": [{"kind": "VILLAINOUS_CHOICE",
				"params": {"a": a, "b": b, "a_text": text.substr(0, at), "b_text": text.substr(at + 5)}}]}})
			return true
		at = text.find(", or ", at + 5)
	return false


static func header(h: String) -> Dictionary:
	if _m("^players finish voting$", h) != null:
		return {"on": "EV_VOTED"}
	return {}


static func _planes(r: OracleIr, s: String) -> bool:
	if _m("^(?:planeswalk|chaos ensues|roll the planar die)$", s) == null:
		return false
	r._effects.append({"kind": "PLANAR", "params": {}})
	return true


# --- For each ---------------------------------------------------------------------------------------------------------------------------

## "For each even result, put two -1/-1 counters on that creature.": what follows, that many times
static func _for_each(r: OracleIr, s: String) -> bool:
	var m := _m("^for each (.+?), (.+)$", s)
	var body := ""
	var n: Variant = null
	if m != null:
		n = amount(r, m.get_string(1))
		body = m.get_string(2)
	else:
		m = _m("^(.+) for each (.+)$", s)
		if m != null:
			n = amount(r, m.get_string(2))
			body = m.get_string(1)
	if n == null:
		return false
	## "Reveal cards from the top of your library until you reveal a creature card for each wild vote."
	if _m("\\buntil you\\b", body) != null:
		var till := _m("^(.+ until you (?:reveal|exile)) an? (.+ card)$", body)
		return till != null and r._x_override == null and _with_x(r, "%s x %ss" % [till.get_string(1), till.get_string(2)], n)
	var from := r._effects.size()
	var slots := r._targets.size()
	## ("exile the top card of your library for each present vote": that many cards, all at once)
	var many := _m("^(.*\\b)(?:the top card (of .+)|(mills?|draws?|discards?) a card)$", body)
	if many != null and r._x_override == null and _with_x(r, many.get_string(1) + ("the top x cards " + many.get_string(2) if many.get_string(2) != "" else many.get_string(3) + " x cards"), n):
		return true
	r._effects.resize(from)
	r._targets.resize(slots)
	if not r._clause(body) or r._targets.size() != slots:
		return false
	var inner := r._effects.slice(from)
	if inner.is_empty() or inner.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) in ["NOTE_UNREAD", "SELF_EXILE_ON_RESOLVE", "MODAL", "REFLEXIVE", "REPEAT"]):
		return false
	r._effects.resize(from)
	r._effects.append({"kind": "REPEAT", "params": {"n": n, "do": inner}})
	return true


# --- Whole lines ------------------------------------------------------------------------------------------------------------------------

static func line(text: String) -> Array:
	var s := text.strip_edges().trim_suffix(".")
	if _m("^if you would roll one or more dice, instead roll that many dice plus one and ignore the lowest roll$", s) != null:
		return [OracleIr._st({"scope": "NONE", "extra_die": 1})]
	if _m("^if you would roll one or more planar dice, instead roll that many planar dice plus one and ignore one$", s) != null:
		return [OracleIr._st({"scope": "NONE", "planar_die": 1})]
	if _m("^while voting, you (?:may vote an additional time|get an additional vote)$", s) != null:
		return [OracleIr._st({"scope": "NONE", "extra_vote": 1})]
	if _m("^if an opponent would face a villainous choice, they face that choice an additional time$", s) != null:
		return [OracleIr._st({"scope": "NONE", "face_twice": 1})]
	if _m("^room abilities of dungeons you own trigger an additional time$", s) != null:
		return [OracleIr._st({"scope": "NONE", "rooms_more": 1})]
	if _m("^each opponent can't venture into the dungeon more than once each turn$", s) != null:
		return [OracleIr._st({"scope": "NONE", "venture_once": 1})]
	var m := _m("^(once each turn, )?after you roll a die, you may (?:pay (\\d+) life|remove a (\\+1/\\+1) counter from ~)\\. If you do, increase or decrease the result by 1$", s)
	if m != null:
		var how := {"life": int(m.get_string(2))} if m.get_string(2) != "" else {"counter": m.get_string(3)}
		if m.get_string(1) != "":
			how["once"] = true
		return [OracleIr._st({"scope": "NONE", "adjust_roll": how})]
	return []
