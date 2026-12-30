extends RefCounted
## Reads "Look at / Reveal the top N cards of a library ..." and the sentences after it about those cards ("them", "that card", "the rest", "revealed
## this way"), one effect per sentence (engine/abilities/pile_effects.gd): "You may put a creature card with mana value X or less from among them onto
## the battlefield. Put the rest on the bottom of your library in a random order."
## `on` is set by OracleIr._read_effects while a text about shown cards is read this way (the narrower readers had their try first).
## No class_name: preload it (PileWords).

static var on := false
## 1 while the narrower readers have their try, 2 while `on`.
static var step := 0
## What X is in this text ("the top X cards of your library, where X is the number of lands you control"), null when nothing says it.
static var x: Variant = null
## The conditions of the "If it's a land card, ..." sentences so far: "Otherwise" is none of them.
static var branches: Array = []
## Inside "When you reveal a creature card this way, ...": what "that card" is (a tally key).
static var carry := ""
## The effect with the last "you may" of the sentence, and how many effects there were after "You may put it onto the battlefield if it's a ...".
static var asked_at := -1
static var late_at := -1

const START := "(?i)\\b(?:look(?:s)? at|reveals?) (?:the top |that many cards from the top |x cards from the top |cards from the top )|" + BLIND
## "reveal a card at random from your hand", "choose two cards at random in your graveyard"
const BLIND := "\\b(?:looks? at|reveals?|chooses?) (?:a card|(?:one|two|three|four|five|x) cards) at random (?:from|in) (?:your|their|target player's|target opponent's|that player's) (?:hand|graveyard)"
const LIB := "(your|their|that player's|target player's|target opponent's|each player's|each opponent's|defending player's|that opponent's|its controller's|its owner's|that) library"
const NUM := "one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|twenty|\\d+|x"
const SEATS := "you|that creature's controller|that permanent's controller|each player|each opponent|each other player|target player|target opponent|that player|that opponent|the player|defending player|its controller|its owner|they"
const CUT := "^(?:,? and then|,? then|, and|,| and) (.+)$"
const DEST := "((?:in|)to (?:your|their|its owner's|their owners'|its owners'|that player's|the player's|that) (hands?|graveyards?|library|libraries)" \
	+ "|onto the (battlefield)( tapped)?( and attacking(?: (?:that player|defending player|that player or a planeswalker they control|defending player or a planeswalker they control|that opponent))?)?( under (?:your|their|its owner's|their owners'|that player's) control)?( with an? ([a-z0-9+/-]+) counter on (?:it|them))?" \
	+ "|(?:back )?on (?:the )?(top or bottom|top|bottom)(?: of (?:your|their|its owner's|their owners'|that player's|that|the) (?:library|libraries))?( in any order| in a random order)?" \
	+ "|(back) in any order)"


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func wanted(text: String) -> bool:
	return RegEx.create_from_string(START).search(text) != null


static func begin(to: int) -> void:
	step = to
	on = to == 2
	carry = ""
	x = null
	branches = []
	asked_at = -1
	late_at = -1


## Where the last SHOW is among the effects read so far, -1 when no cards are shown.
static func at(r: OracleIr) -> int:
	for i in range(r._effects.size() - 1, -1, -1):
		if str((r._effects[i] as Dictionary)["kind"]) == "SHOW":
			return i
	return -1


static func sentence(r: OracleIr, raw: String) -> bool:
	var s := raw.strip_edges().trim_suffix(".")
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	if wanted(s) and _start(r, s):
		return true
	r._effects.resize(e0)
	r._targets.resize(t0)
	if at(r) < 0:
		return false
	if _branch(r, s) or _acts(r, s):
		return true
	r._effects.resize(e0)
	r._targets.resize(t0)
	return false


# --- The cards shown ------------------------------------------------------------------------------------------------------------------------

static func _start(r: OracleIr, s: String) -> bool:
	## "Scry 3, then reveal the top card of your library", "Draw two cards, then look at the top ..."
	var lead := _m("^(.+?),? (?:and )?then ((?:(?:" + SEATS + ") )?(?:may )?(?:looks? at|reveals?|chooses?) (?:the top|cards from the top|that many cards from the top|(?:a card|" + NUM + " cards) at random) .+)$", s)
	if lead != null and not wanted(lead.get_string(1)):
		var next := lead.get_string(2)
		if _m("shuffles? (?:your|their) library$", lead.get_string(1)) != null:
			next = RegEx.create_from_string("(?i) the top card$").sub(next, " the top card of your library").replace(" from the top of it until", " from the top of your library until")
		return r._clause(lead.get_string(1)) and _start(r, next)
	## "if you attacked this turn, reveal ...", "if a land was put into a graveyard this turn, look at ..."
	var given := _m("^if (.+?), ((?:(?:" + SEATS + ") )?(?:may )?(?:looks? at|reveals?) .+)$", s)
	if given != null:
		var need: Dictionary = r._condition(given.get_string(1))
		if need.is_empty() or not _start(r, given.get_string(2)):
			return false
		for i in range(maxi(0, at(r)), r._effects.size()):
			((r._effects[i] as Dictionary)["params"] as Dictionary)["if_cond"] = need.duplicate(true)
		return true
	## "Choose any target. Reveal ...": what is chosen stays the same
	var m := _m("^(?:then )?(?:(" + SEATS + ") )?(may )?(look|looks|reveal|reveals" + ("|choose|chooses" if _m(BLIND, s) != null else "") + ") (.+)$", s)
	## (for each of several targets: the cards of one would hide the other's)
	if m == null or r._each_target_text:
		return false
	var p := {"tally": _fresh(r, "shown"), "reveal": not m.get_string(3).to_lower().begins_with("look")}
	var who := m.get_string(1).to_lower()
	var rest := m.get_string(4).trim_prefix("at ")
	## At random from a hand or a graveyard: shown from the "top" of it, as many, shuffled.
	var blind := _m("^(a card|(" + NUM + ") cards) at random (?:from|in) (your|their|target player's|target opponent's|that player's) (hand|graveyard)(.*)$", rest)
	if blind != null:
		p["from"] = "RANDOM_" + blind.get_string(4).to_upper()
		rest = ("the top card" if blind.get_string(2) == "" else "the top %s cards" % blind.get_string(2)) + " of %s library%s" % [blind.get_string(3), blind.get_string(5)]
	var top := _m("^(?:the top card|the top (" + NUM + ") cards|(that many) cards from the top|(x) cards from the top) of " + LIB + "(.*)$", rest)
	## "until a creature card is revealed"
	rest = RegEx.create_from_string("(?i) until ((?:an?|" + NUM + ") .*?\\bcards?\\b(?: with that name)?) (?:is|are) revealed").sub(rest, " until you reveal $1")
	var until := _m("^cards from the top of " + LIB + " until (?:you|they|that player|the player|its controller) reveals? (.+)$", rest) if top == null else null
	if top == null and until == null:
		return false
	var whose := (top.get_string(4) if top != null else until.get_string(1)).to_lower().trim_suffix("'s")
	var seat := _seat(r, who, whose)
	if seat == "":
		return false
	if seat != "CONTROLLER":
		p["who"] = seat
	var link := ""
	if m.get_string(2) != "":
		if who != "" and who != "you":
			return false
		r._pay_links += 1
		link = "may_%d" % r._pay_links
		var ask := RegEx.create_from_string("(?i)^(?:then )?(?:you )?may ").sub(s, "")
		r._effects.append({"kind": "MAY", "params": {"link": link, "prompt": ask.substr(0, 1).to_upper() + ask.substr(1) + "?"}})
		p["if_link"] = link
	var tail := ""
	if top != null:
		tail = top.get_string(5)
		var said := (top.get_string(1) + top.get_string(3)).to_lower()
		var by_x := _m("^, where x is (.+)$", tail) if said == "x" else null
		if by_x != null:
			var got: Array = _where(r, by_x.get_string(1))
			if got.is_empty():
				return false
			x = got[0]
			tail = str(got[1])
		if top.get_string(2) != "":
			p["n"] = r._that_much()
			if p["n"] == null:
				return false
		elif said == "x":
			if x == null and r._x_override != null:
				x = r._x_override
			if x == null and not r._is_spell and not r._no_event and not r._own_cast and not paid_x(r):
				return false
			p["n"] = x if x != null else {"expr": "X"}
		else:
			p["n"] = 1 if said == "" else {"eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "twenty": 20}.get(said, r._num(said))
			if not p["n"] is Dictionary and int(p["n"]) < 1:
				return false
	else:
		var stop := _until(r, until.get_string(2))
		if stop.is_empty() or not bool(p["reveal"]):
			return false
		tail = str(stop["tail"])
		stop.erase("tail")
		p["until"] = stop
		p["found"] = _fresh(r, "found")
	branches = []
	r._effects.append({"kind": "SHOW", "params": p})
	if tail == "":
		return true
	var after := r._effects.size()
	if not _goes_on(r, tail, "YOU" if who == "" or who == "you" else "OWNER", "", who):
		return false
	## ("You may reveal the top card of your library and gain 1 life.")
	if link != "":
		_only_if(r, after, link)
	return true


## Effects read from `from` on that aren't about the shown cards themselves happen only if the player did what `link` stands for.
static func _only_if(r: OracleIr, from: int, link: String) -> void:
	for i in range(from, r._effects.size()):
		var fx: Dictionary = r._effects[i]
		var p: Dictionary = fx["params"]
		if not str(fx["kind"]) in ["SHOWN_PUT", "SHOWN_PILES", "SHOW"] and not p.has("if_link") and not p.has("if_not_link"):
			p["if_link"] = link


static func _fresh(r: OracleIr, name: String) -> String:
	var key := name
	var k := 1
	while str(r._effects).contains("\"%s\"" % key):
		k += 1
		key = "%s%d" % [name, k]
	return key


## Whose library, as an AbilityExecutor._players_for word: "each player reveals the top card of their library", "the top card of target player's library".
static func _seat(r: OracleIr, who: String, whose: String) -> String:
	if who in ["", "you"] and whose == "your":
		return "CONTROLLER"
	var said := who if whose in ["their", "that"] else whose
	if whose == "that" and who in ["", "you"]:
		said = "that player"
	if said in ["that creature's controller", "that permanent's controller"]:
		said = "its controller"
	match said:
		"each player":
			return "EACH_PLAYER"
		"each opponent":
			return "EACH_OPPONENT"
		"each other player":
			return "EACH_OPPONENT"
		"defending player":
			return "DEFENDER"
		"they", "the player":
			said = "that player"
	if said in ["", "you"] or whose == "your":
		return ""
	return r._searched_player(said)


## "until you reveal a creature card with mana value 3 or less, then put ..." -> {filter, n, tail}
static func _until(r: OracleIr, said: String) -> Dictionary:
	var m := _m("^((?:an?|" + NUM + "|that many) .*?\\bcards?)\\b((?: (?:with|named|of|that|other than) .+?)?)((?:,| and) (?:then |and )?(?:puts?|exiles?|shuffles?|that player|they|you|casts?) .+|, where x is .+)?$", said)
	if m == null:
		return {}
	var phrase := m.get_string(1) + m.get_string(2)
	var tail := m.get_string(3)
	var by_x := _m("^, where x is (.+)$", tail)
	if by_x != null:
		var got: Array = _where(r, by_x.get_string(1))
		if got.is_empty():
			return {}
		x = got[0]
		tail = str(got[1])
	var many: Variant = null
	if phrase.to_lower().begins_with("that many "):
		many = _much(r)
		if many == null:
			return {}
		phrase = "one " + phrase.substr(10)
	elif phrase.to_lower().begins_with("x "):
		many = _x_value(r)
		if many == null:
			return {}
		phrase = "one " + phrase.substr(2)
	var kind := _kind(r, phrase)
	if kind.is_empty() or kind.has("up_to") or kind.has("any"):
		return {}
	if many != null:
		kind["n"] = many
	kind["tail"] = tail
	return kind


static func _much(r: OracleIr) -> Variant:
	var key := OracleIr.MoreWords.tally_key(r, "")
	return {"expr": "TALLY", "key": key} if key != "" else r._that_much()


## "the number of lands you control, then put ..." -> [amount, ", then put ..."], [] when it can't be counted.
static func _where(r: OracleIr, said: String) -> Array:
	var cuts: Array = [said.length()]
	for hit in RegEx.create_from_string("(?i)(?:, then|, and|,| and) (?:put|exile|look|reveal|you |separate|manifest|cloak)").search_all(said):
		cuts.append(hit.get_start())
	for i in cuts:
		var said_x := said.substr(0, int(i))
		var got: Variant = r._amount_phrase(said_x)
		if got == null and at(r) < 0:
			var whose: Array = r._rewrite_amount("look at the top x cards, where x is " + said_x)
			got = whose[1] if whose.size() == 2 else null
		if got == null:
			got = r._count_expr(said.substr(0, int(i)).to_lower().trim_prefix("the number of "))
		if got != null and OracleIr.words_known(got):
			return [got, said.substr(int(i))]
	return []


## A card phrase ("up to two creature cards with mana value 3 or less") -> {n, up_to, any, filter}; {} when it isn't understood.
static func _kind(r: OracleIr, phrase: String) -> Dictionary:
	var t := phrase.strip_edges().replace(" and/or ", " or ")
	var rare := OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords.card_phrase(r, t)
	if not rare.is_empty():
		return rare
	var named := _m("^((?:an?|one|up to (?:one|two|three|four)|any number of) (?:.+ )?cards?) (?:with (?:that name|the chosen name)|of the chosen name)$", t)
	if named != null:
		if not named.get_string(0).to_lower().ends_with("the chosen name") and not r._named_now():
			return {}
		var same := _kind(r, named.get_string(1)) if not _m("^\\S+ cards?$", named.get_string(1)) else {"n": 1, "filter": {}}
		if same.is_empty():
			return {}
		(same.get_or_add("filter", {}) as Dictionary)["named_now"] = true
		return same
	## "a Plains card or nonland permanent card with mana value 3 or less"
	var either := _m("^(an?|one|up to (?:one|two|three)|any number of) (.+?) cards? or (?:an? )?(.+? cards?(?: with .+)?)$", t)
	if either != null:
		var one := _kind(r, "%s %s card" % [either.get_string(1), either.get_string(2)])
		var two := _kind(r, "one " + either.get_string(3))
		if one.is_empty() or two.is_empty() or str([one, two]).contains("limits") or str([one, two]).contains("named_now"):
			return {}
		one["filter"] = {"any": [one["filter"], two["filter"]]}
		return one
	var both := _m("^(.+? cards?) with total mana value (.+?) or less$", t)
	if both != null:
		var out := _kind(r, both.get_string(1))
		var worth: Variant = int(both.get_string(2)) if both.get_string(2).is_valid_int() else (_x_value(r) if both.get_string(2).to_lower() == "x" else null)
		if out.is_empty() or worth == null:
			return {}
		out["total_mv"] = worth
		return out
	var got: Dictionary = r._search_kind(t, _x_value(r))
	if got.is_empty() or not OracleIr.words_known(got):
		return {}
	return got


## Was {X} just paid? ("you may pay {X}. If you do, reveal the top X cards ...")
static func paid_x(r: OracleIr) -> bool:
	return (r._effects + OracleIr.MoreWords.outer).any(func(f: Dictionary) -> bool: return str(f["kind"]) == "PAY_OPTIONAL" and str((f["params"] as Dictionary).get("cost", "")).contains("{X}"))


static func _x_value(r: OracleIr) -> Variant:
	if x != null:
		## ("Look at twice X cards ... Put X cards from among them into your hand": X itself, not the number looked at)
		if x is Dictionary and str((x as Dictionary).get("expr", "")) == "X" and int((x as Dictionary).get("mult", 1)) != 1:
			return {"expr": "X"}
		return x
	return r._x_override if r._x_override != null else ({"expr": "X"} if r._is_spell or r._no_event or r._own_cast else null)


# --- What becomes of them -------------------------------------------------------------------------------------------------------------------

static func _acts(r: OracleIr, s: String) -> bool:
	## "Then the player shuffles", "You may have that player shuffle"
	var mix := _m("^(?:then )?(?:(you may (?:then )?have) )?(" + SEATS + ")? ?shuffles?(?: that library)?$", s)
	if mix != null:
		var whose := mix.get_string(2).to_lower()
		if (_mine(r) if whose in ["", "you"] else not _their_cards(r, whose)) == (whose not in ["", "you"]):
			return false
		var sp := {"cards": "LEFT", "pick": [{"n": 0}], "to": "SHUFFLE"}
		if mix.get_string(1) != "":
			r._pay_links += 1
			r._effects.append({"kind": "MAY", "params": {"link": "may_%d" % r._pay_links, "prompt": "Have that player shuffle?"}})
			sp["if_link"] = "may_%d" % r._pay_links
		r._effects.append({"kind": "SHOWN_PUT", "params": sp})
		return true
	var m := _m("^(?:then )?(?:(" + SEATS + "|you each|(?:an|any) opponent) )?(may )?(.+)$", s)
	var who := m.get_string(1).to_lower()
	var by := "YOU" if who in ["", "you"] else ("OPPONENT" if who == "an opponent" or (_mine(r) and who in ["target opponent", "defending player"]) else ("OWNER" if _their_cards(r, who) else ""))
	if by == "":
		return false
	return _act(r, m.get_string(3), by, m.get_string(2) != "", "")


## Are the shown cards that player's? ("Target opponent reveals the top card of their library. That player puts it into their hand.")
static func _their_cards(r: OracleIr, who: String) -> bool:
	var seat := str(((r._effects[at(r)] as Dictionary)["params"] as Dictionary).get("who", "CONTROLLER"))
	if who in ["that player", "the player", "they", "that opponent"]:
		return seat != "CONTROLLER"
	match who:
		"each player":
			return seat == "EACH_PLAYER"
		"each opponent":
			return seat == "EACH_OPPONENT"
		"defending player":
			return seat == "DEFENDER"
		"its controller":
			return seat.begins_with("CONTROLLER_OF") or seat == "TRIGGER_PLAYER"
		"its owner":
			return seat.begins_with("OWNER_OF")
	return false


## After a finished part of a sentence: ", then put the rest ...", " and the rest into your graveyard", ", and you lose 2 life".
static func _goes_on(r: OracleIr, tail: String, by: String, verb: String = "", who: String = "") -> bool:
	var m := _m(CUT, tail)
	if m == null:
		return false
	var more := m.get_string(1)
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	var yes := asked_at if asked_at < e0 else -1
	## ("each player reveals the top card of their library, then draws a card")
	## ("target player reveals a card at random from their hand, then loses life ...": the same player, not a second target)
	if who in ["target player", "target opponent"] and r._targets.any(func(t: Dictionary) -> bool: return str(t.get("kind", "")) == "PLAYER"):
		who = "that player"
	var full := "%s %s" % [who, more] if who in ["each player", "each opponent", "target player", "target opponent", "that player", "defending player"] and _m("^[a-z]+s ", more) != null else more
	for way in 4:
		var ok := false
		match way:
			3:
				## (", lose life equal to that card's mana value, then put it into your hand")
				var two := _m("^(.+?)(,? (?:and )?then (?:puts?|exiles?|shuffles?) .+)$", more)
				ok = two != null and r._clause(two.get_string(1)) and _goes_on(r, two.get_string(2), by)
			0:
				ok = _act(r, more, by, false, verb)
			1:
				ok = sentence(r, more)
			2:
				ok = r._clause(full)
		if ok:
			## ("you may put it onto the battlefield and it gains haste until end of turn", "you may reveal it and put a quest counter on ~")
			if yes >= 0 and not tail.to_lower().begins_with(", then") and range(e0, r._effects.size()).any(func(i: int) -> bool: return str((r._effects[i] as Dictionary)["kind"]) != "SHOWN_PUT"):
				_only_if(r, e0, _did(r, yes))
			return true
		r._effects.resize(e0)
		r._targets.resize(t0)
	return false


## The link that says whether that effect really did something.
static func _did(r: OracleIr, i: int) -> String:
	var p: Dictionary = (r._effects[i] as Dictionary)["params"]
	if not p.has("did_link"):
		r._pay_links += 1
		p["did_link"] = "did_%d" % r._pay_links
	return str(p["did_link"])


## "separate them into two piles", "an opponent chooses one of those piles", "one of those cards", "that player shuffles"
static func _others(r: OracleIr, said: String, by: String, may: bool) -> bool:
	var cut := _m("^separates? (?:them|those cards|the revealed cards|the cards) into (?:two piles|a face-down pile and a face-up pile)$", said)
	var hide := _m("^exiles? any number of them in a face-down pile and the rest in a face-up pile$", said)
	if (cut != null or hide != null) and not may and _picker(r) < 0:
		var p := {"split": by, "tally": _fresh(r, "picked")}
		if hide != null or said.contains("face-down"):
			p["hidden"] = true
		if hide != null:
			p["rest"] = "EXILE"
		r._effects.append({"kind": "SHOWN_PILES", "params": p})
		return true
	if _m("^chooses? one of (?:those|the) piles$", said) != null and not may and _picker(r) > at(r):
		var piles: Dictionary = (r._effects[_picker(r)] as Dictionary)["params"]
		if not piles.has("split") or piles.has("choose"):
			return false
		piles["choose"] = by
		return true
	var pick := _m("^chooses? (.+)$", said)
	if pick != null and not may:
		var q := _what(r, pick.get_string(1), false)
		if not q.has("pick"):
			return false
		q.merge({"to": "KEEP", "tally": _fresh(r, "picked")})
		return _add(r, q, by, false)
	return false


static func _act(r: OracleIr, said: String, by: String, may: bool, carried: String) -> bool:
	if _others(r, said, by, may):
		return true
	var m := _m("^(put|puts|exile|exiles|reveal|reveals|shuffle|shuffles|manifest|cloak|return|returns|discard|discards) (.+)$", said)
	var verb := m.get_string(1).to_lower().trim_suffix("s") if m != null else carried
	var rest := m.get_string(2) if m != null else said
	match verb:
		"discard":
			return str(((r._effects[at(r)] as Dictionary)["params"] as Dictionary).get("from", "")) == "RANDOM_HAND" and _simple(r, rest, by, may, "DISCARD")
		"put", "return":
			return _place(r, rest, by, may)
		"exile":
			return _simple(r, rest, by, may, "EXILE")
		"reveal":
			return _reveal(r, rest, by, may)
		"shuffle":
			return _shuffle(r, rest, by)
		"manifest", "cloak":
			var cut := _m("^(.+?)((?:,|,? and|,? then) .+)?$", rest)
			var p := _what(r, cut.get_string(1), may)
			if p.is_empty():
				return false
			p.merge({"to": "BATTLEFIELD", "face_down": verb})
			_add(r, p, by, may)
			return cut.get_string(2) == "" or _goes_on(r, cut.get_string(2), by)
	return false


static func _add(r: OracleIr, p: Dictionary, by: String, may: bool) -> bool:
	## ("until they reveal four land cards, then puts those cards into their graveyard": all the revealed ones)
	if p.has("those"):
		p.erase("those")
		if str(p["to"]) == "GRAVEYARD":
			p["cards"] = "ALL"
	if by != "YOU":
		p["by"] = by
	asked_at = -1
	if may:
		p["may"] = true
		asked_at = r._effects.size()
	r._effects.append({"kind": "SHOWN_PUT", "params": p})
	return true


static func _place(r: OracleIr, rest: String, by: String, may: bool) -> bool:
	var from := 0
	while true:
		var hit := RegEx.create_from_string("(?i) " + DEST + "(?=$|,| and | then )").search(rest, from)
		if hit == null:
			return false
		from = hit.get_start() + 1
		var p := _what(r, rest.substr(0, hit.get_start()), may)
		if p.is_empty():
			continue
		if not _dest(r, hit, p, by):
			return false
		_add(r, p, by, may)
		var tail := rest.substr(hit.get_end())
		return tail == "" or _goes_on(r, tail, by, "put")
	return false


static func _dest(r: OracleIr, hit: RegExMatch, p: Dictionary, by: String) -> bool:
	var low := hit.get_string(1).to_lower()
	if hit.get_string(2) != "":
		var zone := hit.get_string(2).to_lower()
		p["to"] = "HAND" if zone.begins_with("hand") else ("GRAVEYARD" if zone.begins_with("grave") else "")
		## (a card only ever goes to its owner's hand or graveyard)
		return p["to"] != "" and (_mine(r) == low.contains(" your ") or (low.contains(" their ") and by != "YOU"))
	if hit.get_string(3) != "":
		p["to"] = "BATTLEFIELD"
		if hit.get_string(4) != "":
			p["tapped"] = true
		if hit.get_string(5) != "":
			p["attacking"] = true
		var under := hit.get_string(6).to_lower()
		if under.contains("your control"):
			p["under"] = "YOU"
		elif under != "" or (not _mine(r) and by != "YOU"):
			p["under"] = "OWNER"
		elif not _mine(r):
			return false
		if hit.get_string(8) != "":
			p["counter"] = {"name": hit.get_string(8), "n": 1}
		return true
	p["to"] = "TOP" if hit.get_string(11) != "" or hit.get_string(9).to_lower().begins_with("top") else "BOTTOM"
	if hit.get_string(9).to_lower() == "top or bottom":
		p["either"] = true
	if low.ends_with("random order"):
		p["order"] = "RANDOM"
	elif low.ends_with("any order"):
		p["order"] = "ANY"
	return true


## Are the shown cards from your own library?
static func _mine(r: OracleIr) -> bool:
	return str(((r._effects[at(r)] as Dictionary)["params"] as Dictionary).get("who", "CONTROLLER")) == "CONTROLLER"


static func _simple(r: OracleIr, rest: String, by: String, may: bool, to: String) -> bool:
	var m := _m("^(.+?)( face down)?( with an? ([a-z]+) counter on (?:it|them))?((?:,| and| then) .+)?$", rest)
	var cuts: Array = [[rest.substr(0, rest.length() - m.get_string(5).length()), m.get_string(5)]] if m != null else []
	## ("a card and/or a land card", "a creature, instant, or sorcery card": the cut may come later)
	for hit in RegEx.create_from_string("(?i)(?:,| and| then) ").search_all(rest):
		cuts.append([rest.substr(0, hit.get_start()), rest.substr(hit.get_start())])
	cuts.append([rest, ""])
	for cut in cuts:
		var piece := _m("^(.+?)( face down)?( with an? ([a-z]+) counter on (?:it|them))?$", str(cut[0]))
		var p := _what(r, piece.get_string(1), may) if piece != null else {}
		if p.is_empty():
			continue
		p["to"] = to
		if piece.get_string(2) != "":
			p["face_down"] = true
		if piece.get_string(4) != "":
			p["counter"] = {"name": piece.get_string(4), "n": 1}
		var e0 := r._effects.size()
		_add(r, p, by, may)
		if str(cut[1]) == "" or _goes_on(r, str(cut[1]), by, "exile"):
			return true
		r._effects.resize(e0)
	return false


## "reveal a creature card from among them and put it into your hand" is one step; "reveal up to two creature cards from among them" picks them out for
## the sentences after it.
static func _reveal(r: OracleIr, rest: String, by: String, may: bool) -> bool:
	var both := _m("^(.+?)(?:,? and| then|, then) put (?:it|them|that card|those cards|the revealed cards?|all of them) " + DEST + "((?:,| and| then) .+)?$", rest)
	if both != null:
		var p := _what(r, both.get_string(1), may)
		var hit := RegEx.create_from_string("(?i)" + DEST).search(both.get_string(2))
		if not p.is_empty() and hit != null and _dest(r, hit, p, by):
			p["reveal"] = true
			var e0 := r._effects.size()
			_add(r, p, by, may)
			var tail := both.get_string(both.get_group_count())
			if tail == "" or _goes_on(r, tail, by, "put"):
				return true
			r._effects.resize(e0)
	var q := {}
	var after := ""
	var cut := rest.length()
	var stops: Array = [cut]
	for h in RegEx.create_from_string("(?i)(?:,| and| then) ").search_all(rest):
		stops.append(h.get_start())
	for stop in stops:
		q = _what(r, rest.substr(0, int(stop)), may)
		after = rest.substr(int(stop))
		if not q.is_empty():
			break
	if q.is_empty():
		return false
	q["to"] = "KEEP"
	q["reveal"] = true
	q["tally"] = _fresh(r, "picked")
	_add(r, q, by, may)
	return after == "" or _goes_on(r, after, by)


static func _shuffle(r: OracleIr, rest: String, by: String) -> bool:
	var m := _m("^(.+?) into (?:your|their|that|its owner's) library((?:,| and| then) .+)?$", rest)
	if m == null:
		return false
	var p := _what(r, m.get_string(1), false)
	if p.is_empty():
		return false
	p["to"] = "SHUFFLE"
	_add(r, p, by, false)
	return m.get_string(2) == "" or _goes_on(r, m.get_string(2), by)


## Which effect says what "that card" is: the last one that picked or found cards out of the shown ones; -1 when it's the shown cards themselves.
static func _picker(r: OracleIr) -> int:
	var from := at(r)
	for i in range(r._effects.size() - 1, from, -1):
		var fx: Dictionary = r._effects[i]
		if str(fx["kind"]) == "SHOWN_PILES" or (str(fx["kind"]) == "SHOWN_PUT" and str((fx["params"] as Dictionary).get("to", "")) == "KEEP"):
			return i
	return from if ((r._effects[from] as Dictionary)["params"] as Dictionary).has("until") else -1


static func _used_found(r: OracleIr) -> bool:
	for i in range(at(r) + 1, r._effects.size()):
		var fx: Dictionary = r._effects[i]
		var p: Dictionary = fx["params"]
		if (str(fx["kind"]) == "SHOWN_PUT" and str(p.get("cards", "")) == "PICKED") or str(fx["kind"]) == "CAST_EXILED":
			return true
	return false


static func _only_one(r: OracleIr) -> bool:
	var i := _picker(r)
	if i < 0:
		var p: Dictionary = (r._effects[at(r)] as Dictionary)["params"]
		return p.get("n") is int and int(p["n"]) == 1 and not str(p.get("who", "")).begins_with("EACH")
	var q: Dictionary = (r._effects[i] as Dictionary)["params"]
	if q.has("split"):
		return false
	if q.has("until"):
		return str((q["until"] as Dictionary).get("n", 1)) == "1"
	if not q.has("pick"):
		return _only_shown(r)
	var picks: Array = q["pick"]
	return picks.size() == 1 and str((picks[0] as Dictionary).get("n", "")) == "1"


static func _only_shown(r: OracleIr) -> bool:
	var p: Dictionary = (r._effects[at(r)] as Dictionary)["params"]
	return p.get("n") is int and int(p["n"]) == 1 and not str(p.get("who", "")).begins_with("EACH")


## "the rest", "that card", "one of them", "all creature cards revealed this way", "a land card from among them" -> {cards, pick}
static func _what(r: OracleIr, said: String, may: bool) -> Dictionary:
	var s := said.strip_edges().to_lower().trim_prefix("back ")
	var picker := _picker(r)
	var found := picker >= 0 and picker == at(r)
	if _m("^(?:the (?:rest|others?|remaining cards?)|all (?:the )?other (?:revealed )?cards(?: revealed this way)?|the other (?:revealed )?cards?|the rest of (?:the|those) (?:revealed )?cards|all revealed cards not cast this way"
			+ "|(?:all|the) (?:revealed )?cards (?:revealed this way )?(?:not cast this way|that (?:weren't|were not) (?:cast|put onto the battlefield|put into your hand)(?: this way)?|not put into your hand(?: this way)?))$", s) != null:
		return {"cards": "ALL" if found and (_used_found(r) or s.contains(" not cast") or s.contains("weren't")) else "LEFT"}
	var named := _m("^all (?:of (?:them|those cards)|those cards|the revealed cards|cards) with (that|the chosen) name(?: revealed this way)?$", s)
	if named != null:
		return {"cards": "LEFT", "pick": [{"all": true, "filter": {"named_now": true}}]} if named.get_string(1) != "that" or r._named_now() else {}
	if s in ["it", "that card", "the card", "the revealed card", "the chosen card"] or (found and _m("^the (?:non)?[a-z]+ card$", s) != null):
		return {"cards": "PICKED" if picker >= 0 else "ALL"} if _only_one(r) else {}
	if s in ["that pile", "one pile", "one of those piles", "the other", "the other pile"] and picker >= 0 and str((r._effects[picker] as Dictionary)["kind"]) == "SHOWN_PILES":
		var cut: Dictionary = (r._effects[picker] as Dictionary)["params"]
		if s.begins_with("one"):
			if cut.has("choose"):
				return {}
			cut["choose"] = "YOU"
		return {"cards": "PICKED"} if cut.has("choose") else {}
	if found and _m("^those (?:[a-z]+,? )+cards$", s) != null:
		return {"cards": "PICKED"}
	if _m("^(?:them|(?:all )?those cards|all of (?:them|those cards)|(?:all (?:of )?)?the (?:revealed )?cards(?: revealed this way)?|all (?:revealed cards|cards revealed this way)|both of them|each of them|each of those cards|the revealed cards?|the chosen cards|each card revealed this way)$", s) != null:
		if picker < 0:
			return {"cards": "ALL"}
		## ("until you reveal a land card, then put those cards into your graveyard": all of them)
		if found and (_only_one(r) or s.contains("revealed")):
			return {"cards": "ALL"}
		return {"cards": "PICKED", "those": true} if found else {"cards": "PICKED"}
	var pool := "PICKED" if picker >= 0 and (not found or _m("\\b(?:those|them)\\b", s) != null) else ("ALL" if picker < 0 else "LEFT")
	if picker < 0:
		pool = "LEFT"
	var bare := RegEx.create_from_string("(?: from among (?:them|those cards|the (?:revealed )?cards|the cards revealed this way|cards revealed this way)| (?:that (?:was|were) )?revealed this way| of (?:them|those (?:[a-z]+ )?cards|the (?:revealed )?cards|the cards revealed this way))(?=$| with )").sub(s, "").strip_edges()
	if bare.length() < s.length():
		bare = RegEx.create_from_string("^the (?=.+ cards)").sub(bare, "all ")
	var pick := _picks(r, bare, bare.length() < s.length())
	return {"cards": pool, "pick": pick} if not pick.is_empty() else {}


static func _picks(r: OracleIr, said: String, of_them: bool) -> Array:
	var s := said
	var plain := _m("^(up to )?(" + NUM + "|a|an|any number|a card|one card|a single card)(?: cards?)?( at random)?$", s)
	if plain != null:
		var word := plain.get_string(2).trim_suffix(" card").trim_suffix(" single")
		if word == "any number":
			return [{"any": true}]
		var out := {"n": _x_value(r) if word == "x" else r._num({"a": "one", "an": "one"}.get(word, word))}
		if out["n"] == null or (not out["n"] is Dictionary and int(out["n"]) < 1):
			return []
		if plain.get_string(1) != "":
			out["up_to"] = true
		if plain.get_string(3) != "":
			out["random"] = true
		return [out]
	if not of_them and not s.contains("card"):
		return []
	var but := _m("^all but (one|two|three)$", s)
	if but != null:
		return [{"n": 99, "but": r._num(but.get_string(1))}]
	var all := _m("^(?:all|each|every)(?: the| of the)? (.+?) cards?( with .+)?$", s)
	if all != null:
		var kind := _kind(r, "one %s card%s" % [all.get_string(1), all.get_string(2)])
		return [{"all": true, "filter": kind.get("filter", {})}] if not kind.is_empty() else []
	if _m("^(?:all|each) cards? with ", s) != null:
		var kind2 := _kind(r, "one card" + s.substr(s.find(" with ")))
		return [{"all": true, "filter": kind2.get("filter", {})}] if not kind2.is_empty() else []
	var rand := _m("^an? random (.+)$", s)
	if rand != null:
		s = "a " + rand.get_string(1)
	## "a creature card and/or a land card", "an Angel card, a Demon card, and/or a Dragon card"
	var several := RegEx.create_from_string("(?i),? and(?:/or)? (?=(?:up to one|an?|one) )|, (?=(?:up to one|an?|one) )").sub(s, "\u0001", true).split("\u0001")
	if several.size() > 1:
		var out2: Array = []
		for piece in several:
			var one := _picks(r, str(piece), of_them) if _m("^(?:up to one|an?|one) .+ card(?: with .+)?$", str(piece)) != null else []
			if one.size() != 1:
				return []
			out2.append_array(one)
		return out2
	var one_kind := _kind(r, s)
	if one_kind.is_empty():
		return []
	if rand != null or s.ends_with(" at random"):
		one_kind["random"] = true
	return [one_kind]


# --- Questions about them -------------------------------------------------------------------------------------------------------------------

## The tally key of "that card" (or "those cards"): the ones picked, found or put somewhere last, else the shown ones.
static func card_key(r: OracleIr) -> String:
	var from := at(r)
	for i in range(r._effects.size() - 1, from, -1):
		var fx: Dictionary = r._effects[i]
		var p: Dictionary = fx["params"]
		if str(fx["kind"]) == "SHOWN_PUT" and p.has("pick") and str(p.get("cards", "")) != "LEFT_OVER":
			if not p.has("tally"):
				p["tally"] = _fresh(r, "put")
			return str(p["tally"])
	var show: Dictionary = (r._effects[from] as Dictionary)["params"]
	return str(show["found"]) if show.has("found") else str(show["tally"])


## Amounts about the shown cards: "that card's mana value", "the number of cards put into your graveyard this way"; null when it isn't one.
static func amount(r: OracleIr, phrase: String) -> Variant:
	if at(r) < 0 and carry == "":
		return null
	var p := phrase.strip_edges().to_lower()
	var one := _m("^(?:its|that card's|the revealed card's|the card's|(?:that|the) (?:creature|land|artifact|nonland|permanent) card's) (mana value|power|toughness)$", p)
	if one == null:
		one = _m("^the (mana value|power|toughness) of (?:that card|the revealed card|the card)$", p)
	if at(r) < 0:
		return {"expr": "TALLY", "key": carry, "stat": one.get_string(1)} if one != null and not p.begins_with("its ") else null
	## ("put that card onto the battlefield under your control and lose life equal to that permanent's mana value")
	var put := _m("^(?:that|the) (?:permanent|creature|artifact|enchantment|land)'s (mana value|power|toughness)$", p)
	if put != null and r._just_put_one():
		return {"expr": "TALLY", "key": card_key(r), "stat": put.get_string(1)}
	if one != null:
		return {"expr": "TALLY", "key": card_key(r), "stat": one.get_string(1)} if _one_of(r) else null
	var sum := _m("^(?:their|the) (total|greatest|combined) (mana value|power|toughness)(?: (?:of|among) (?:those cards|(?:the |all )?cards revealed this way|the revealed cards|them))?$", p)
	if sum != null and (p.begins_with("their") or p.contains(" of ") or p.contains(" among ")):
		var out := {"expr": "TALLY", "key": str(((r._effects[at(r)] as Dictionary)["params"] as Dictionary)["tally"]) if p.contains("revealed") else card_key(r), "stat": sum.get_string(2)}
		if sum.get_string(1) == "greatest":
			out["max"] = true
		return out
	var best := _m("^the (total|greatest) (mana value|power|toughness) (?:of|among) (?:the |all )?(.+? cards) ((?:you )?(?:revealed|put (?:into|onto|on) .+|exiled) this way)$", p)
	if best != null:
		var over: Variant = amount(r, "%s %s" % [best.get_string(3), best.get_string(4)])
		if not (over is Dictionary):
			return null
		(over as Dictionary)["stat"] = best.get_string(2)
		if best.get_string(1) == "greatest":
			(over as Dictionary)["max"] = true
		return over
	var many := _m("^(?:the number of )?(.+?) (?:you )?(?:(revealed)|put (?:into|onto|on) (?:your|their|the|its owner's|their owners') (hand|graveyard|battlefield|bottom)[a-z' ]*|(exiled)) this way$", p)
	if many == null:
		return null
	var noun := many.get_string(1).trim_prefix("each ")
	var q := {}
	if not noun in ["card", "cards"]:
		var kind := _kind(r, "one %s" % (OracleIr.MoreWords.singular(noun) if noun.ends_with("s") else noun) + ("" if _m("\\bcards?$", noun) != null else " card"))
		if kind.is_empty():
			return null
		q = kind.get("filter", {})
	var key := ""
	if many.get_string(2) != "":
		key = _revealed_key(r)
	else:
		var zone := {"hand": "HAND", "graveyard": "GRAVEYARD", "battlefield": "BATTLEFIELD", "bottom": "BOTTOM", "": "EXILE"}[many.get_string(3)] as String
		for i in range(at(r) + 1, r._effects.size()):
			var fx: Dictionary = r._effects[i]
			if str(fx["kind"]) != "SHOWN_PUT" or str((fx["params"] as Dictionary).get("to", "")) != zone:
				continue
			if key == "":
				key = str((fx["params"] as Dictionary).get("tally", _fresh(r, "put")))
			if str((fx["params"] as Dictionary).get("tally", key)) != key:
				return null
			(fx["params"] as Dictionary)["tally"] = key
	if key == "":
		return null
	var res := {"expr": "TALLY", "key": key}
	if not (q as Dictionary).is_empty():
		res["query"] = q
	return res


## What is only clear once everything is read: "Look at the top four cards. If ~ was bargained, look at the top eight cards instead." (whichever of
## the two happened is meant after that), and an X that the text sets, wherever it was read as the X of the cost.
static func settle(r: OracleIr) -> bool:
	for i in range(1, r._effects.size()):
		var a: Dictionary = r._effects[i - 1]
		var b: Dictionary = r._effects[i]
		if str(a["kind"]) == "SHOW" and str(b["kind"]) == "SHOW" and str(((a["params"] as Dictionary).get("if_cond", {}) as Dictionary).get("not", "-")) == str((b["params"] as Dictionary).get("if_cond", "")):
			(a["params"] as Dictionary)["tally"] = (b["params"] as Dictionary)["tally"]
	if x is Dictionary and str((x as Dictionary).get("expr", "")) != "X":
		for fx in r._effects:
			if str((fx as Dictionary)["kind"]) in ["SHOW", "SHOWN_PUT", "CAST_EXILED"]:
				_set_x((fx as Dictionary)["params"])
	return true


static func _set_x(v: Variant) -> void:
	var keys: Array = (v as Dictionary).keys() if v is Dictionary else (range((v as Array).size()) if v is Array else [])
	for k in keys:
		var one: Variant = v[k]
		if one is Dictionary and str((one as Dictionary).get("expr", "")) == "X" and (one as Dictionary).size() == 1:
			v[k] = (x as Dictionary).duplicate(true)
		else:
			_set_x(one)


## "you lose life equal to that card's mana value", "~ deals damage equal to its mana value to any target" -> ["you lose x life", amount]
static func rewrite(r: OracleIr, s: String) -> Array:
	if _m("^(?:when|whenever|if|at) ", s) != null:
		return []
	var m := _m("^(.*?\\b(?:gains?|loses?)) life equal to (.+)$", s)
	if m != null:
		var worth: Variant = amount(r, m.get_string(2))
		return [m.get_string(1) + " x life", worth] if worth != null else []
	m = _m("^(.*?\\bdeals?) damage equal to (.+?)( to .+)$", s)
	if m != null:
		var hurt: Variant = amount(r, m.get_string(2))
		return [m.get_string(1) + " x damage" + m.get_string(3), hurt] if hurt != null else []
	m = _m("^(.*?\\bdeals?) damage (to .+?) equal to (.+)$", s)
	if m != null:
		var hurt2: Variant = amount(r, m.get_string(3))
		return [m.get_string(1) + " x damage " + m.get_string(2), hurt2] if hurt2 != null else []
	m = _m("^(.*?\\bdraws?) cards equal to (.+)$", s)
	if m != null:
		var n: Variant = amount(r, m.get_string(2))
		return [m.get_string(1) + " x cards", n] if n != null else []
	m = _m("^(.*?\\bputs?) a number of (\\S+ counters on .+?) equal to (.+)$", s)
	if m != null:
		var c: Variant = amount(r, m.get_string(3))
		return ["%s x %s" % [m.get_string(1), m.get_string(2)], c] if c != null else []
	return []


## "revealed this way": the cards a look picked out to show, else all the shown ones.
static func _revealed_key(r: OracleIr) -> String:
	var show: Dictionary = (r._effects[at(r)] as Dictionary)["params"]
	if bool(show.get("reveal", false)):
		return str(show["tally"])
	var i := -1
	for k in range(at(r) + 1, r._effects.size()):
		if str((r._effects[k] as Dictionary)["kind"]) == "SHOWN_PUT" and bool(((r._effects[k] as Dictionary)["params"] as Dictionary).get("reveal", false)):
			i = k
	if i < 0:
		return ""
	var p: Dictionary = (r._effects[i] as Dictionary)["params"]
	if not p.has("tally"):
		p["tally"] = _fresh(r, "put")
	return str(p["tally"])


## Is "that card" one card?
static func _one_of(r: OracleIr) -> bool:
	for i in range(r._effects.size() - 1, at(r), -1):
		var p: Dictionary = (r._effects[i] as Dictionary)["params"]
		if str((r._effects[i] as Dictionary)["kind"]) == "SHOWN_PUT" and p.has("pick"):
			var picks: Array = p["pick"]
			return picks.size() == 1 and str((picks[0] as Dictionary).get("n", "")) == "1"
	return _only_one(r)


## "it's a creature card", "a land card is revealed this way", "its mana value is 3 or less" -> {"done": ...}; {} when it isn't about the shown cards.
static func cond(r: OracleIr, text: String) -> Dictionary:
	if at(r) < 0:
		return {}
	var t := text.strip_edges().to_lower()
	var m := _m("^(?:it's|it is|that card is|the revealed card is|the card is|that card's|you reveal|you revealed) (not )?((?:an? )?)(.+?)( card)?$", t.trim_suffix(" this way"))
	var neg := m != null and m.get_string(1) != ""
	if m == null:
		m = _m("^(?:it|that card|the revealed card|the card) (isn't|is not) ((?:an? )?)(.+?)( card)?$", t)
		neg = m != null
	if m != null and _one_of(r):
		var said := m.get_string(3)
		## ("If it's a land" / "If it's snow" / "If it's a creature or land card")
		var kind := _kind(r, ("one %s" if _m("\\bcards?\\b", said) != null else "one %s card") % said)
		if kind.is_empty() or (kind.get("filter", {}) as Dictionary).is_empty():
			return {}
		return _is(r, card_key(r), kind["filter"], neg)
	m = _m("^(?:its|that card's|the revealed card's|the card's) mana value is (.+)$", t)
	if m == null:
		m = _m("^(?:it|that card|the revealed card) has mana value (.+)$", t)
	if m != null and _one_of(r):
		var odd := _m("^(odd|even)$", m.get_string(1))
		if odd != null:
			return _is(r, card_key(r), {"mv_odd": odd.get_string(1) == "odd"}, false)
		var worth := m.get_string(1).replace("equal to or less than ", "less than or equal to ")
		var kind3 := _kind(r, "one card with mana value " + worth)
		if kind3.is_empty():
			return {}
		return _is(r, card_key(r), kind3["filter"], false)
	if _m("^(?:it|that card|the revealed card) has the chosen name$", t) != null and _one_of(r):
		return _is(r, card_key(r), {"named_now": true}, false)
	m = _m("^(?:you (?:reveal|revealed) )?(an?|one or more|at least one|no|any|two or more|three or more) (.+? cards?|cards?)(?: (?:is|are|was|were) revealed| (?:is|are|was|were) put (?:into|onto) (?:your|the|their) (hand|graveyard|battlefield))?(?: this way)$", t)
	if m == null:
		var put := _m("^you put (an?|one or more|at least one|no|two or more) (.+? cards?|cards?) (into your hand|onto the battlefield|into your graveyard) this way$", t)
		if put != null:
			var made: Variant = amount(r, "%s put %s this way" % [put.get_string(2), put.get_string(3)])
			return _enough(made, put.get_string(1))
	if m != null:
		var zone := {"hand": "put into your hand", "graveyard": "put into your graveyard", "battlefield": "put onto the battlefield", "": "revealed"}[m.get_string(3)] as String
		return _enough(amount(r, "%s %s this way" % [m.get_string(2), zone]), m.get_string(1))
	m = _m("^all (?:the )?cards revealed this way are (.+?) cards?$", t)
	if m != null:
		var not_all: Variant = amount(r, "non%s card revealed this way" % m.get_string(1))
		return {"not": {"done": not_all, "min": 1}} if not_all is Dictionary else {}
	return {}


static func _is(_r: OracleIr, key: String, filter: Dictionary, neg: bool) -> Dictionary:
	var out := {"done": {"expr": "TALLY", "key": key, "query": filter}, "min": 1}
	return {"not": out} if neg else out


static func _enough(much: Variant, how: String) -> Dictionary:
	if not (much is Dictionary):
		return {}
	if how == "no":
		return {"not": {"done": much, "min": 1}}
	return {"done": much, "min": {"two or more": 2, "three or more": 3}.get(how, 1)}


## "If it's a land card, <effect>." / "Otherwise, <effect>." / "If you do, ...", "When you do, ...", "If you don't, ..." after such a pick
static func _branch(r: OracleIr, s: String) -> bool:
	var e0 := r._effects.size()
	var gate := {}
	## "You may put it onto the battlefield if it's a creature card."
	var late := _m("^(.+) (if (?:it's|that card|its mana value|it has) .+)$", s)
	if late != null and _m("^(?:if|when|otherwise) ?", s) == null and _branch(r, "%s, %s" % [late.get_string(2), late.get_string(1)]):
		## ("Otherwise" is then every way of not doing it)
		if _m("^(?:you )?may ", s) != null and r._effects.size() == e0 + 1:
			late_at = e0 + 1
		return true
	r._effects.resize(e0)
	var m := _m("^(?:if|when) (.+?), (.+)$", s)
	var body := ""
	if _m("^otherwise, ", s) != null:
		body = s.substr(11)
		if late_at == e0 and str((r._effects[e0 - 1] as Dictionary)["kind"]) in ["SHOWN_PUT", "CAST_EXILED"]:
			gate = {"if_not_link": _did(r, e0 - 1)}
		elif branches.is_empty():
			gate = _opposite(r)
			if gate.is_empty():
				return false
		else:
			gate = {"if_cond": {"not": branches[0]} if branches.size() == 1 else {"not": {"some": branches.duplicate(true)}}}
	elif m != null and _m("^(?:you (?:do|don't)|you (?:didn't|don't) (?:put|reveal|cast) .+|you (?:put|cast|revealed) (?:it|that card|the card) .*this way)$", m.get_string(1)) != null:
		var last := _asked(r, m.get_string(1).to_lower())
		if last < 0:
			return false
		gate = {"if_not_link" if m.get_string(1).to_lower().contains("n't") else "if_link": _did(r, last)}
		body = m.get_string(2)
		if s.to_lower().begins_with("when "):
			if gate.has("if_not_link"):
				return false
			var refl: Dictionary = r._reflexive(body)
			if refl.is_empty():
				return false
			(refl["params"] as Dictionary).merge(gate)
			r._effects.append(refl)
			return true
	elif m != null:
		var c := cond(r, m.get_string(1))
		if c.is_empty():
			return false
		## "When you reveal a nonland card this way, ~ deals damage equal to that card's mana value to any target." (CR 603.12)
		if s.to_lower().begins_with("when "):
			carry = card_key(r)
			var then: Dictionary = r._reflexive(m.get_string(2))
			carry = ""
			if then.is_empty():
				return false
			(then["params"] as Dictionary)["if_cond"] = c
			r._effects.append(then)
			return true
		gate = {"if_cond": c}
		body = m.get_string(2)
		## (a second "if" about the same card belongs to the same choice)
		if not branches.any(func(b: Dictionary) -> bool: return str(b) == str(c)):
			branches.append(c)
	else:
		return false
	var known := branches.duplicate(true)
	if not (sentence(r, body) or r._clause(body)) or r._effects.size() == e0:
		return false
	branches = known
	for k in range(e0, r._effects.size()):
		var p: Dictionary = (r._effects[k] as Dictionary)["params"]
		for key in gate:
			if key == "if_cond" and p.has("if_cond"):
				p["if_cond"] = {"every": [gate[key], p["if_cond"]]}
			elif p.has(key):
				return false
			else:
				p[key] = gate[key]
	return true


## "If ~ was bargained, put the revealed cards onto the battlefield. Otherwise, ...": the opposite of what gates the last effect; {} when nothing does.
static func _opposite(r: OracleIr) -> Dictionary:
	if r._effects.is_empty():
		return {}
	var p: Dictionary = (r._effects[r._effects.size() - 1] as Dictionary)["params"]
	var c: Variant = p.get("if_cond")
	if not (c is Dictionary) or (c as Dictionary).has("not") or p.has("if_link") or p.has("if_not_link"):
		return {}
	## (checked once: what the first half does may change the answer)
	if not (c as Dictionary).has("memo") and not (c as Dictionary).has("done"):
		var memo := "o%d" % hash(str(c))
		for fx in r._effects:
			if str((fx["params"] as Dictionary).get("if_cond", "")) == str(c) and not is_same(fx["params"]["if_cond"], c):
				fx["params"]["if_cond"]["memo"] = memo
		(c as Dictionary)["memo"] = memo
	return {"if_cond": {"not": (c as Dictionary).duplicate(true)}}


## Were cards exiled out of the shown ones? ("the exiled card" is that one then)
static func exiled(r: OracleIr) -> bool:
	for i in range(at(r) + 1, r._effects.size()):
		if str(((r._effects[i] as Dictionary)["params"] as Dictionary).get("to", "")) == "EXILE":
			return true
	return false


## Casting "that card" or "a spell from among them": from among the shown ones, still in the library. False when it's about playing them later.
static func adapt(r: OracleIr, e0: int) -> bool:
	var from := at(r)
	if from < 0:
		return true
	for i in range(e0, r._effects.size()):
		var fx: Dictionary = r._effects[i]
		var p: Dictionary = fx["params"]
		if not str(fx["kind"]) in ["CAST_EXILED", "PERMIT", "PICK_EXILED", "COPY_CARD", "EXILED_REST"] or str(p.get("cards", "IT")).begins_with("SHOWN"):
			continue
		var gone := false
		for k in range(from + 1, i):
			var q: Dictionary = r._effects[k]
			gone = gone or str((q["params"] as Dictionary).get("to", "")) == "EXILE"
		if gone:
			continue
		if str(fx["kind"]) != "CAST_EXILED":
			return false
		if str(p.get("n", "1")) == "1" and not p.has("filter") and not p.has("any") and not _only_one(r):
			return false
		p["cards"] = "SHOWN_PICKED" if _picker(r) >= 0 else "SHOWN"
	return true


## "It gains haste": is the card a SHOWN_PUT put onto the battlefield just before one card? (null: that effect was about the rest)
static func put_one(r: OracleIr, i: int) -> Variant:
	var p: Dictionary = (r._effects[i] as Dictionary)["params"]
	if str(p.get("to", "")) != "BATTLEFIELD":
		return null if str(p.get("cards", "")) == "LEFT" and not p.has("pick") else false
	if p.has("pick"):
		var picks: Array = p["pick"]
		return picks.size() == 1 and str((picks[0] as Dictionary).get("n", "")) == "1"
	return _only_one(r)


## The last thing a player could have declined or been unable to do with the shown cards.
static func _asked(r: OracleIr, said: String) -> int:
	var to := ""
	for way in [["into your hand", "HAND"], ["onto the battlefield", "BATTLEFIELD"], ["graveyard", "GRAVEYARD"]]:
		if said.contains(str(way[0])):
			to = str(way[1])
	for i in range(r._effects.size() - 1, at(r), -1):
		var kind := str((r._effects[i] as Dictionary)["kind"])
		var p: Dictionary = (r._effects[i] as Dictionary)["params"]
		## ("If you didn't put a card into your hand this way", or the last thing that could have been left undone)
		if kind == "SHOWN_PUT" and (str(p.get("to", "")) != to if to != "" else (not p.has("may") and not p.has("pick") and not p.has("if_cond"))):
			continue
		if kind == "CAST_EXILED" and (to != "" or said.contains("reveal")):
			continue
		if kind in ["SHOWN_PUT", "CAST_EXILED"]:
			return i
		if kind in ["MAY", "PAY_OPTIONAL"]:
			return -1
	return -1
