extends RefCounted
## Reads lines of one card or a few that no other helper knows: "You gain life equal to that creature's power plus its toughness.", "The next time you
## would lose the game this turn, instead ...", "Each player chooses a land they control of each basic land type.", "When it regenerates this way, ...".
## Tried after FarWords; what it writes is done by engine/abilities/edge_effects.gd. No class_name: preload it (EdgeWords).

## Whole texts in words the reader knows (ExtraWords.said_plainly): [has to be in it, pattern, instead].
const TEXT_SAME := [
	["that spell or ability's controller", "(?i)(becomes the target of a spell or ability, ~ deals \\d+ damage to )that spell or ability's controller", "$1that player"],
	["Choose one. You may play that card", "(?i)(exile the top \\w+ cards of your library\\. )choose one\\. you may play", "$1Choose one of them. You may play"],
	["has base power and toughness 10/10 and gains", "(?i)until end of turn, each creature you control has base power and toughness (\\d+/\\d+) and gains ([a-z]+)\\.",
		"Creatures you control have base power and toughness $1 until end of turn. Creatures you control gain $2 until end of turn."],
	["base power and toughness X/X and gain all creature types", "(?i)until end of turn, creatures you control have base power and toughness X/X and gain all creature types\\.",
		"Creatures you control have base power and toughness X/X until end of turn. Creatures you control gain all creature types until end of turn."],
	["from the battlefield to your hand", "(?i)return target commander you own from the battlefield to your hand", "return target commander you own to your hand"],
	["it enters with an additional X", "(?i)if X is (\\d+) or more, it enters with an additional X \\+1/\\+1 counters on it\\.", "\nIf X is $1 or more, ~ enters with X +1/+1 counters on it."],
	["mills twice that many cards instead", "(?i)(target player mills X cards\\. if ~ was cast from a graveyard, that player mills) twice that many cards instead", "$1 twice X cards instead"],
	["unless you sacrifice an Island, sacrifice ~", "(?i)unless you sacrifice an (\\w+), sacrifice ~ and it deals", "you may sacrifice an $1. If you don't, sacrifice ~ and ~ deals"],

	["choose an opponent. ~ enters with", "(?i)as ~ enters, choose an opponent\\. ~ enters with (an? \\S+ counter on it for each creature) that player controls\\.",
		"As ~ enters, choose an opponent.\n~ enters with $1 the chosen player controls."],
	["gain vigilance and get", "(?i)until end of turn, (other [a-z]+ you control) gain (\\w+) and get (\\+\\d/\\+\\d for each [^.]+)\\.", "$1 get $3 until end of turn. $1 gain $2 until end of turn."],
	["is put into your graveyard this turn, return that card to the battlefield", "(?i)when target creature is put into your graveyard this turn, return that card to the battlefield",
		"when target creature dies this turn, if you own it, return that card to the battlefield"],
	["loses all abilities until end of turn. Destroy those creatures", "(?i)each creature with mana value X or less loses all abilities until end of turn\\. destroy those creatures\\.",
		"Creatures with mana value X or less lose all abilities until end of turn. Destroy each creature with mana value X or less."],
	["with a kicker ability", "(?i)\\bcard with a kicker ability", "card with kicker"],
	["cards that have an Adventure from among the milled", "(?i)put all cards that have an adventure from among the milled cards", "put all adventurecards from among the milled cards"],
	["as you activate this ability", "(?i)(choose target opponent who [^.]+? than you do) as you activate this ability", "$1"],
]
## What "target opponent who ... than you do" compares (PLAYER slot key `ahead`, TargetingManager).
const AHEAD := {"has more life": ["LIFE", 1], "controls more creatures": ["CREATURES", 1], "has at least two more cards in hand": ["HAND", 2],
	"has at least two fewer creature cards in their graveyard": ["YARD_CREATURES", -2]}
const LANDS := ["Plains", "Island", "Swamp", "Mountain", "Forest"]


static func _m(pattern: String, s: String) -> RegExMatch:
	return OracleIr.FarWords._m(pattern, s)


static func _add(r: OracleIr, kind: String, params: Dictionary) -> bool:
	return OracleIr.FarWords._add(r, kind, params)


## "creature you control with flying or haste", "creature you control with flying, deathtouch, and/or lifelink", "creature your opponents control without
## flying or reach": with any (or none) of the named keywords. {} when it isn't understood.
static func group(r: OracleIr, words: String) -> Dictionary:
	var m := _m("^(.+?) (with|without) ([a-z ]+(?:, [a-z ]+)*,? (?:or|and/or) [a-z ]+)$", words.strip_edges())
	if m == null:
		return OracleIr.LateWords._things(r, words)
	var out := OracleIr.LateWords._things(r, m.get_string(1))
	if out.is_empty() or not OracleIr.words_known(out):
		return {}
	var each: Array = []
	for part in m.get_string(3).replace(", and/or ", ",").replace(" and/or ", ",").replace(", or ", ",").replace(" or ", ",").split(",", false):
		var kw := OracleIr.LateWords._things(OracleIr.new(), "creature with " + str(part).strip_edges())
		if not kw.has("keyword"):
			return {}
		each.append({"keyword": kw["keyword"]})
	out["any" if m.get_string(2).to_lower() == "with" else "none"] = each
	return out


# --- Sentences --------------------------------------------------------------------------------------------------------------------------------------

static func sentence(r: OracleIr, s: String) -> bool:
	return _later(r, s) or _groups(r, s) or _cards(r, s) or _chosen(r, s) or _counters(r, s) or _combat(r, s)


static func _later(r: OracleIr, s: String) -> bool:
	## "Exile them at the beginning of the next cleanup step.": like "... the next end step", a step later
	if s.to_lower().ends_with(" at the beginning of the next cleanup step"):
		var e0 := r._effects.size()
		if not r._clause(s.substr(0, s.length() - "cleanup step".length()) + "end step") or r._effects.size() == e0:
			return false
		for i in range(e0, r._effects.size()):
			var p: Dictionary = r._effects[i]["params"]
			if str(p.get("step", "")) != "END":
				return false
			p["step"] = "CLEANUP"
		return true
	## "The next time you would lose the game this turn, instead draw seven cards and your life total becomes 1."
	var m := _m("^the next time you would lose the game this turn, instead draw (\\w+) cards and your life total becomes (\\d+)$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _add(r, "REPRIEVE", {"draw": OracleIr._num(m.get_string(1)), "life": int(m.get_string(2))})
	## "Regenerate ~. When it regenerates this way, put a -1/-1 counter on it." / "You gain control of that creature if it regenerates this way."
	m = _m("^when it regenerates this way, (.+)$", s)
	if m == null:
		m = _m("^(you gain control of that creature) if it regenerates this way$", s)
	if m != null:
		if r._effects.is_empty() or str(r._effects[-1]["kind"]) != "REGENERATE" or (r._effects[-1]["params"] as Dictionary).has("then"):
			return false
		var p2: Dictionary = r._effects[-1]["params"]
		if m.get_string(1).to_lower().begins_with("you gain control"):
			p2["then"] = [{"kind": "GAIN_CONTROL", "params": {"trigger_object": true, "duration": "PERMANENT"}}]
			return true
		if m.get_string(1).to_lower() == "that player may draw a card" and r._targets.size() == 1 and str(r._targets[0]["kind"]) == "PLAYER":
			p2["then"] = [{"kind": "AS_PLAYERS", "params": {"who": "TARGET_0", "may": true, "prompt": "Draw a card?", "link": "seat_1", "do": [{"kind": "DRAW", "params": {"n": 1, "as_seat": true}}]}}]
			return true
		var apart := OracleIr.new()
		r._context_to(apart)
		if not bool(p2.get("self", false)) or not apart._clause(m.get_string(1).replace(" on it", " on ~")) or not apart._targets.is_empty() or OracleIr.has_note(apart._effects):
			return false
		p2["then"] = apart._effects
		return true
	return false


static func _groups(r: OracleIr, s: String) -> bool:
	## "Other Elves you control get +1/+1 for each +1/+1 counter on ~ until end of turn."
	var bigger := _m("^((?:other )?[a-z ]+ you control get) ([+-])(\\d)/([+-])(\\d) for each (.+) until end of turn$", s)
	if bigger != null:
		var per: Variant = r._count_expr(bigger.get_string(6))
		var was: Variant = r._x_override
		if per is Dictionary and not (per as Dictionary).is_empty() and not (per as Dictionary).has("mult") and bigger.get_string(3) in ["0", "1"] and bigger.get_string(5) in ["0", "1"]:
			r._x_override = per
			var done := r._clause("%s %s%s/%s%s until end of turn" % [bigger.get_string(1), bigger.get_string(2), "X" if bigger.get_string(3) == "1" else "0",
				bigger.get_string(4), "X" if bigger.get_string(5) == "1" else "0"])
			r._x_override = was
			return done
		return false
	## "Put a +1/+1 counter on each creature that entered the battlefield under your control this turn."
	bigger = _m("^(put an? \\+1/\\+1 counter on each creature) that entered the battlefield under your control this turn$", s)
	if bigger != null:
		var e9 := r._effects.size()
		if not r._clause(bigger.get_string(1)) or r._effects.size() != e9 + 1 or not (r._effects[e9]["params"] as Dictionary).get("each") is Dictionary:
			return false
		(r._effects[e9]["params"]["each"] as Dictionary)["entered_yours"] = true
		return true
	## "Any number of target players each mill half their library, rounded down."
	var m := _m("^any number of target players each mill (half their library, rounded (?:up|down))$", s)
	if m != null and r._targets.is_empty():
		var e0 := r._effects.size()
		if not r._clause("target player mills " + m.get_string(1)) or r._targets.size() != 1:
			return false
		(r._targets[0] as Dictionary).merge({"optional": true, "any_number": true}, true)
		for i in range(e0, r._effects.size()):
			(r._effects[i]["params"] as Dictionary)["each_target"] = 0
		return true
	## "Return each creature that isn't a Kraken, Leviathan, Octopus, or Serpent to its owner's hand."
	m = _m("^return (?:each|all) ([a-z]+?)s? that (?:isn't|aren't) an? ([a-z]+(?:, [a-z]+)*,? or [a-z]+) to (?:its owner's hand|their owners' hands)$", s)
	if m != null:
		var q := OracleIr.LateWords._things(r, m.get_string(1))
		var kinds := _types(m.get_string(2))
		return not q.is_empty() and not kinds.is_empty() and _add(r, "MOVE_ALL", {"query": q.merged({"none": [{"subtype_any": kinds}]}), "to": "HAND"})
	## "Each creature you control with flying, deathtouch, and/or lifelink gets +1/+0 until end of turn.", "Each equipped creature and Equipment you control
	## gains deathtouch until end of turn.", "Each creature without flanking blocking ~ gets -1/-1 until end of turn."
	m = _m("^each (.+?) (gets [+-]\\d+/[+-]\\d+|gains [a-z ]+) until end of turn$", s)
	if m != null:
		var who := {}
		var bare := _m("^creature without (\\w+) blocking ~$", m.get_string(1))
		var geared := _m("^equipped creature and equipment you control$", m.get_string(1))
		if bare != null:
			who = {"type": "creature", "in_combat_with_self": "BLOCKING", "none": [{"keyword": bare.get_string(1).capitalize()}]}
			if KeywordDb.KEYWORDS.get(bare.get_string(1).to_lower()) == null:
				return false
		elif geared != null:
			who = {"controller": "SOURCE_CONTROLLER", "any": [{"type": "creature", "equipped": true}, {"subtype": "Equipment"}]}
		elif _m(" with .+ and/or ", m.get_string(1)) != null:
			who = group(r, m.get_string(1))
		if who.is_empty() or not OracleIr.words_known(who):
			return false
		var e1 := r._effects.size()
		if not r._clause("each creature %s until end of turn" % m.get_string(2)) or r._effects.size() != e1 + 1 or not (r._effects[e1]["params"] as Dictionary).has("each"):
			return false
		(r._effects[e1]["params"] as Dictionary)["each"] = who
		return true
	## "Each opponent sacrifices a tenth of the creatures they control of their choice, rounded up."
	m = _m("^(each opponent|each player) sacrifices a tenth of the creatures they control of their choice, rounded (up|down)$", s)
	if m != null:
		var part := {"query": {"type": "creature", "controller": "SOURCE_CONTROLLER"}, "div": 10}
		if m.get_string(2).to_lower() == "up":
			part["up"] = true
		return _add(r, "AS_PLAYERS", {"who": "EACH_OPPONENT" if m.get_string(1).to_lower() == "each opponent" else "EACH_PLAYER", "link": "seat_1",
			"do": [{"kind": "SACRIFICE", "params": {"n": part, "who": "CONTROLLER", "query": {"type": "creature"}, "as_seat": true}}]})
	## "For each attacking creature, its owner puts it on their choice of the top or bottom of their library."
	m = _m("^for each (.+?), its owner puts it on their choice of the top or bottom of their library$", s)
	if m != null:
		var sent := OracleIr.LateWords._things(r, m.get_string(1))
		return not sent.is_empty() and OracleIr.words_known(sent) and _add(r, "OWNERS_TUCK", {"query": sent})
	## "For each creature token on the battlefield, its controller creates a token that's a copy of that creature."
	if _m("^for each creature token on the battlefield, its controller creates a token that's a copy of that creature$", s) != null:
		return _add(r, "TWIN_TOKENS", {"query": {"type": "creature", "token": true}})
	## "Each opponent chooses a permanent they control of each permanent type and sacrifices the rest.", "Each player chooses from the lands they control a land
	## of each basic land type, then sacrifices the rest.", "Each player chooses a land they control of each basic land type. Return those lands to their owners'
	## hands."
	m = _m("^(each opponent|each player) chooses (?:(a permanent they control of each permanent type) and sacrifices the rest|from the lands they control (a land of each basic land type), then sacrifices the rest|(a land they control of each basic land type))$", s)
	if m != null:
		var among := {"permanent": true} if m.get_string(2) != "" else {"type": "land"}
		var each: Array = (["artifact", "battle", "creature", "enchantment", "land", "planeswalker"].map(func(t: String) -> Dictionary: return {"type": t}) if m.get_string(2) != ""
			else LANDS.map(func(t: String) -> Dictionary: return {"type": "land", "subtype": t}))
		return _add(r, "EACH_KINDS", {"who": "EACH_OPPONENT" if m.get_string(1).to_lower() == "each opponent" else "EACH_PLAYER", "among": among, "kinds": each,
			"then": "" if m.get_string(4) != "" else "SACRIFICE_REST"})
	if _m("^return those lands to their owners' hands$", s) != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "EACH_KINDS":
		(r._effects[-1]["params"] as Dictionary)["then"] = "HAND"
		return true
	return false


static func _types(words: String) -> Array:
	var out: Array = []
	for w in words.replace(", or ", ",").replace(" or ", ",").split(",", false):
		var kind := SubtypeDb.canonical(str(w).strip_edges())
		if kind == "":
			return []
		out.append(kind)
	return out


static func _cards(r: OracleIr, s: String) -> bool:
	var last: Dictionary = r._effects[-1] if not r._effects.is_empty() else {}
	## "Mill seven cards. Then put all cards that have an Adventure from among the milled cards into your hand."
	if _m("^(?:then )?put all adventurecards from among the milled cards into your hand$", s) != null and str(last.get("kind", "")) == "MILL":
		return _add(r, "TAKE_CARDS", {"filter": {"adventure": true}, "n": 99, "to": "HAND", "all": true})
	## "Exile the top ten cards of your library. Put all artifact cards from among them onto the battlefield."
	var m := _m("^(?:then )?put all (.+? cards) (?:from among them|exiled this way) (onto the battlefield|into your hand)$", s)
	if m != null and str(last.get("kind", "")) == "EXILE_TOP":
		var filt := OracleIr.FarWords._cards(r, m.get_string(1).trim_suffix("s"))
		if filt.is_empty() or not OracleIr.words_known(filt):
			return false
		return _add(r, "PICK_EXILED", {"all": true, "filter": filt}) and _add(r, "EXILED_REST", {"cards": "IT", "to": "BATTLEFIELD" if m.get_string(2).to_lower().begins_with("onto") else "HAND"})
	## "When ~ leaves the battlefield, return the exiled cards to the battlefield tapped under their owners' control.", "..., each player returns to the
	## battlefield all cards they own exiled with it."
	m = _m("^(?:return the exiled cards to the battlefield( tapped)? under their owners' control|each player returns to the battlefield all cards they own exiled with (?:it|~))$", s)
	if m != null and r._event_on == "LEAVES":
		var back := {"cards": "IT", "to": "BATTLEFIELD", "own": true}
		if m.get_string(1) != "":
			back["tapped"] = true
		return _add(r, "PICK_EXILED", {"all": true, "cards": "WITH"}) and _add(r, "EXILED_REST", back)
	## "Return target creature card from your graveyard to the battlefield tapped and attacking."
	m = _m("^(return (?:target .+? card .*from your graveyard|~ from your graveyard) to the battlefield tapped) and attacking$", s)
	if m != null:
		return r._clause(m.get_string(1)) and _add(r, "JOIN_ATTACK", {})
	## "[You may] exile a creature or planeswalker card from each graveyard."
	m = _m("^(you may )?exile an? (.+? card|card) from each graveyard$", s)
	if m != null:
		var kind := {} if m.get_string(2).to_lower() == "card" else OracleIr.FarWords._cards(r, m.get_string(2))
		if m.get_string(2).to_lower() != "card" and (kind.is_empty() or not OracleIr.words_known(kind)):
			return false
		var take := {"act": "EXILE", "zone": "GRAVEYARD", "query": kind, "n": 1, "who": "EACH_PLAYER", "asks": "YOU"}
		if m.get_string(1) == "" and not r._may_body:
			take["must"] = true
		return _add(r, "DO_SOME", take)
	## "Return target card with a kicker ability from your graveyard to your hand." (multikicker is one too, CR 702.33c)
	if _m("^return target card with kicker from your graveyard to your hand$", s) != null:
		if not r._clause("return target card from your graveyard to your hand") or r._targets.is_empty():
			return false
		(r._targets[-1]["query"] as Dictionary)["any"] = [{"keyword": "Kicker"}, {"keyword": "Multikicker"}]
		return true
	if _m("^manifest x cards from the top of your library$", s) != null and r._x_override != null:
		return _add(r, "MANIFEST", {"n": r._x_override})
	## "When target creature is put into your graveyard this turn, return that card to the battlefield." (whoever controls it as it dies)
	## "Manifest a number of cards from the top of your library equal to the number of counters on it."
	m = _m("^manifest a number of cards from the top of your library equal to (.+)$", s)
	if m != null:
		var many: Variant = r._amount_phrase(m.get_string(1))
		return many != null and _add(r, "MANIFEST", {"n": many})
	## "If a permanent you controlled or a token was destroyed this way, draw a card."
	m = _m("^if a permanent you controlled or a token was destroyed this way, (.+)$", s)
	if m != null and str(last.get("kind", "")) == "DESTROY" and r._targets.size() == 1:
		var gate := {"target": 0, "query": {"any": [{"controller": "SOURCE_CONTROLLER"}, {"token": true}]}, "memo": "was0_yours", "was": true}
		var e2 := r._effects.size()
		if not r._clause(m.get_string(1)) or r._effects.size() == e2:
			return false
		for i in range(e2, r._effects.size()):
			(r._effects[i]["params"] as Dictionary)["if_target_matches"] = gate.duplicate(true)
		((last["params"] as Dictionary).get_or_add("note_target", []) as Array).append(gate)
		return true
	return false


static func _chosen(r: OracleIr, s: String) -> bool:
	## "Choose target opponent who has more life than you do as you activate this ability."
	var m := _m("^choose target opponent who (.+?) than you do$", s)
	if m != null and AHEAD.has(m.get_string(1).to_lower()):
		var row: Array = AHEAD[m.get_string(1).to_lower()]
		return r._add_target("PLAYER", {"opponent": true, "ahead": {"of": row[0], "by": row[1]}}) >= 0
	## "[You may have it deal] 2 damage to another creature you control."
	m = _m("^(?:~|it) deals? (\\d+) damage to another creature you control$", s)
	if m != null and r._self_it:
		var q := {"type": "creature", "controller": "SOURCE_CONTROLLER", "none": [{"self": true}]}
		var slot := r._add_target("PERMANENT", q)
		if slot < 0:
			return false
		(r._targets[slot] as Dictionary).merge({"chosen": true, "optional": true}, true)
		## (with nobody to deal it to, there's nothing to say yes to)
		if not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "MAY":
			(r._effects[-1]["params"] as Dictionary)["if_cond"] = {"controls": q, "min": 1}
		return _add(r, "PICK_OBJECT", {"slot": slot, "query": q, "who": "CONTROLLER"}) and _add(r, "DEAL_DAMAGE", {"n": int(m.get_string(1)), "target": slot})
	## "Target opponent gains control of ~ and puts a charge counter on it."
	m = _m("^(target opponent gains control of ~) and puts an? (\\w+) counter on it$", s)
	if m != null:
		return r._clause(m.get_string(1)) and _add(r, "PUT_COUNTER", {"name": m.get_string(2).to_lower(), "n": 1, "self": true})
	## "Target creature gets +X/+X or -X/-X until end of turn, where X is the number of Swamps you control."
	m = _m("^(target creature gets) (\\+x/\\+x) or (-x/-x) (until end of turn, where x is .+)$", s)
	if m != null and r._targets.is_empty():
		var modes: Array = []
		var slots: Array = []
		for part in [m.get_string(2), m.get_string(3)]:
			var one := OracleIr.new()
			if not one._clause("%s %s %s" % [m.get_string(1), str(part).to_upper(), m.get_string(4).replace("where x is", "where X is")]) or one._targets.size() != 1 or OracleIr.has_note(one._effects):
				return false
			slots = one._targets
			modes.append({"effects": one._effects, "text": "It gets %s." % str(part).to_upper()})
		r._targets.append_array(slots)
		return _add(r, "MODAL", {"choose": 1, "modes": modes})
	return false


static func _counters(r: OracleIr, s: String) -> bool:
	## "Put a flying, lifelink, or +1/+1 counter on it."
	var m := _m("^put an? ([a-z ]+(?:, [a-z ]+)*),? or (\\+1/\\+1|[a-z ]+) counter on (it|~)$", s)
	if m != null and (r._self_it or m.get_string(3) == "~"):
		var any: Array = []
		for w in (m.get_string(1) + "," + m.get_string(2)).split(",", false):
			var called := str(w).strip_edges().to_lower()
			if called != "+1/+1" and not called in LayerManager.COUNTER_KEYWORDS:
				return false
			any.append({"name": called, "n": 1})
		return _add(r, "PUT_COUNTER", {"any_of": any, "n": 1, "self": true})
	## "Whenever another nontoken creature you control enters, it endures X, where X is the number of counters on ~."
	m = _m("^it endures (\\d+|x)$", s)
	if m != null and r._other_it and not r._self_it and (m.get_string(1).to_lower() != "x" or r._x_override != null):
		return _add(r, "ENDURE", {"trigger_object": true, "n": r._amt(m.get_string(1))})
	## "It gains haste and "When ~ dies, return it to its owner's hand.""
	m = _m("^(~|it) gains ([a-z ]+) and (\"[^\"]+\")$", s)
	if m != null and (r._self_it or m.get_string(1) == "~"):
		return r._clause("%s gains %s" % [m.get_string(1), m.get_string(2)]) and r._clause("%s gains %s" % [m.get_string(1), m.get_string(3)])
	## "You may move any number of +1/+1 counters from ~ onto other creatures."
	m = _m("^(?:you may )?move any number of (\\+1/\\+1) counters from ~ onto other creatures$", s)
	if m != null:
		return _add(r, "SPREAD_COUNTERS", {"name": m.get_string(1), "query": {"type": "creature", "none": [{"self": true}]}})
	## "Return ~ to its owner's hand unless you remove two oil counters from it."
	m = _m("^(return ~ to its owner's hand|sacrifice ~|tap ~|exile ~) unless you (remove .+? counters? from) (?:it|~)$", s)
	if m != null:
		var ways: Array = OracleIr.AbilityCosts.read(m.get_string(2) + " ~")
		if ways.is_empty() or (ways[0] as Array).is_empty():
			return false
		r._pay_links += 1
		var link := "paid_%d" % r._pay_links
		var e0 := r._effects.size()
		_add(r, "PAY_OPTIONAL", {"cost": "", "link": link, "costs": ways[0]})
		if not r._clause(m.get_string(1)):
			r._effects.resize(e0)
			return false
		for i in range(e0 + 1, r._effects.size()):
			(r._effects[i]["params"] as Dictionary)["if_not_link"] = link
		return true
	return false


static func _combat(r: OracleIr, s: String) -> bool:
	## "Whenever a player gains life this turn, that player loses twice that much life."
	if _m("^that player loses twice that much life$", s) != null and r._amount_event:
		return _add(r, "LOSE_LIFE", {"n": {"expr": "EVENT_AMOUNT", "mult": 2}, "who": "TRIGGER_PLAYER"})
	## "When enchanted creature dies, ~ deals damage equal to that creature's toughness to the creature's controller."
	var bond := _m("^~ deals damage equal to that creature's (power|toughness) to (?:its|that creature's|the creature's) controller$", s)
	if bond != null and r._host_event and r._event_on == "DIES":
		return _add(r, "DEAL_DAMAGE", {"n": {"expr": "TRIGGER_" + bond.get_string(1).to_upper()}, "who": "HOST_CONTROLLER"})
	## "Whenever ~ is dealt combat damage, you gain that much life and attacking player loses that much life."
	var m := _m("^(?:the )?attacking player loses (that much|\\d+) life$", s)
	if m != null and (m.get_string(1) != "that much" or r._amount_event):
		return _add(r, "LOSE_LIFE", {"n": {"expr": "EVENT_AMOUNT"} if m.get_string(1).to_lower() == "that much" else int(m.get_string(1)), "who": "ACTIVE"})
	## "You may have ~ assign its combat damage this turn as though it weren't blocked."
	m = _m("^(?:you may have )?(~|creatures you control) assigns? (?:its|their) combat damage this turn as though (?:it|they) weren't blocked$", s)
	if m != null:
		var p := {"power": 0, "toughness": 0, "keywords": ["Can assign damage as though unblocked"], "duration": "END_OF_TURN"}
		p.merge({"self": true} if m.get_string(1) == "~" else {"each": {"type": "creature", "controller": "SOURCE_CONTROLLER"}})
		return _add(r, "PUMP", p)
	## "Whenever ~ deals combat damage to a creature, you gain 2 life unless that creature's controller pays {2}."
	m = _m("^(.+ unless )that creature's controller( pays .+)$", s)
	if m != null and r._event_on == "COMBAT_DAMAGE_TO_CREATURE" and r._targets.is_empty():
		return r._clause(m.get_string(1) + "that player" + m.get_string(2))
	## "Whenever a Sliver becomes blocked, that Sliver gets +1/+1 until end of turn for each creature blocking it."
	m = _m("^that ([a-z]+) ((?:gets|gains|deals|can't) .+)$", s)
	if m != null and SubtypeDb.is_creature_type(m.get_string(1)) and r._other_it and str(r._event_query.get("subtype", "")) == SubtypeDb.canonical(m.get_string(1)):
		return r._clause("that creature " + m.get_string(2))
	## "Return target creature to its owner's hand if its power is less than ~'s power."
	m = _m("^(return|destroy|exile|tap) (target [a-z ]+?)( to its owner's hand)? if its (power|toughness) is less than ~'s (power|toughness)$", s)
	if m != null:
		var e8 := r._effects.size()
		if not r._clause(m.get_string(1) + " " + m.get_string(2) + m.get_string(3)) or r._effects.size() != e8 + 1:
			return false
		(r._effects[e8]["params"] as Dictionary)["if_target_matches"] = {"target": r._targets.size() - 1,
			"query": {"limits": {m.get_string(4).to_lower() + "_max": {"expr": "SELF_" + m.get_string(5).to_upper(), "add": -1}}}}
		return true
	## "~ deals damage to target creature equal to the number of nonbasic lands that creature's controller controls."
	m = _m("^~ deals damage to (target creature|target planeswalker|target creature or planeswalker) equal to the number of ([a-z ]+?) (?:that creature's|its) controller controls$", s)
	if m != null:
		var hit := r._target(m.get_string(1))
		var held := OracleIr.LateWords._things(r, m.get_string(2).trim_suffix("s"))
		if hit < 0 or held.is_empty() or not OracleIr.words_known(held):
			return false
		return _add(r, "DEAL_DAMAGE", {"target": hit, "n": {"expr": "OF_SEAT", "who": "CONTROLLER_OF_TARGET_%d" % hit, "n": {"query": held.merged({"controller": "SOURCE_CONTROLLER"})}}})
	## "~ and target Frog you control can't be blocked this turn except by creatures with flying or reach."
	m = _m("^~ and (target [a-z ]+?) (can't be blocked this turn except by .+)$", s)
	if m != null:
		return r._clause("~ " + m.get_string(2)) and r._clause("%s %s" % [m.get_string(1), m.get_string(2)])
	## "When its power becomes 20 this way, it deals 20 damage to any target."
	m = _m("^when its power becomes (\\d+) this way, (.+)$", s)
	if m != null and r._self_it and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "PUMP":
		var then := r._reflexive(m.get_string(2))
		if then.is_empty():
			return false
		(then["params"] as Dictionary)["if_cond"] = {"self_is": {"power_min": int(m.get_string(1)), "power_max": int(m.get_string(1))}}
		r._effects.append(then)
		return true
	## "Then the Army you amassed deals damage equal to its power to each non-Army creature."
	m = _m("^(?:then )?the army you amassed deals damage equal to its power to each (.+)$", s)
	if m != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "AMASS":
		var struck := OracleIr.LateWords._things(r, m.get_string(1))
		return not struck.is_empty() and OracleIr.words_known(struck) and _add(r, "BITE", {"stat": "power", "by": {"created": true}, "to": [{"each": struck}]})
	## "~'s base toughness becomes equal to 1 plus the power of target creature blocking or blocked by ~."
	m = _m("^~'s base (power|toughness) becomes equal to (\\d+) plus the (power|toughness) of (target .+)$", s)
	if m != null:
		var at := r._target(m.get_string(4))
		if at < 0:
			return false
		var size := {"expr": "TARGET_" + m.get_string(3).to_upper(), "target": at, "add": int(m.get_string(2))}
		return _add(r, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT",
			"base_pt": [size, null] if m.get_string(1).to_lower() == "power" else [null, size]})
	return false


## "The creature you control gets +2/+1 until end of turn if it's a Knight.": about that one of the two targets, not the last one named.
static func yours_if(r: OracleIr, s: String) -> bool:
	var m := _m("^(the creature you control gets .+ until end of turn) if it's an? (.+)$", s)
	if m == null:
		return false
	var at := -1
	for i in r._targets.size():
		if str((r._targets[i] as Dictionary).get("kind", "")) == "PERMANENT" and str(((r._targets[i] as Dictionary).get("query", {}) as Dictionary).get("controller", "")) == "SOURCE_CONTROLLER":
			at = i if at < 0 else 99
	var q := OracleIr.LateWords._things(r, m.get_string(2))
	var e0 := r._effects.size()
	if at < 0 or at == 99 or q.is_empty() or not OracleIr.words_known(q) or not r._clause(m.get_string(1)) or r._effects.size() != e0 + 1:
		return false
	(r._effects[e0]["params"] as Dictionary)["if_target_matches"] = {"target": at, "query": q}
	return true


# --- Amounts, conditions, headers ------------------------------------------------------------------------------------------------------------------

static func amount(r: OracleIr, phrase: String) -> Variant:
	## "that creature's power plus its toughness"
	var m := _m("^(that creature's|its|~'s) (power|toughness) plus its (power|toughness)$", phrase)
	if m != null:
		var parts: Array = [r._amount_phrase("%s %s" % [m.get_string(1), m.get_string(2)]), r._amount_phrase("%s %s" % [m.get_string(1), m.get_string(3)])]
		return {"expr": "SUM", "of": parts} if not parts.has(null) else null
	## "Target player sacrifices a creature of their choice. You draw cards equal to that creature's power."
	m = _m("^that creature's (power|toughness)$", phrase)
	if m != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "SACRIFICE":
		var p: Dictionary = r._effects[-1]["params"]
		if str(p.get("n", 1)) == "1" and not str(p.get("who", "")).begins_with("EACH"):
			return {"expr": "SACRIFICED_" + m.get_string(1).to_upper()}
	return null


static func count(r: OracleIr, phrase: String) -> Variant:
	var p := phrase.strip_edges()
	if _m("^other spells? you've cast this turn$", p) != null:
		return {"expr": "CAST_TURN", "who": "YOU", "words": [], "other": true}
	## "each creature the chosen player controls"
	var m := _m("^(.+?)s? the chosen player controls$", p)
	if m != null:
		var q := OracleIr.LateWords._things(r, m.get_string(1))
		return {"query": q.merged({"controller": "CHOSEN_PLAYER"})} if not q.is_empty() and OracleIr.words_known(q) else null
	## "Whenever a legendary creature with counters on it dies, draw a card for each counter on it."
	m = _m("^(?:(\\S+) )?counters? on it$", p)
	if m != null and r._event_on in ["DIES", "LEAVES", "DIES_OR_EXILED"] and r._other_it and not r._self_it:
		return {"expr": "SELF_COUNTERS", "name": m.get_string(1).to_lower() if m.get_string(1) != "" else "*", "gone": true}
	if _m("^of that spell's colors$|^colors? of that spell$", p) != null and r._spell_trigger:
		return {"expr": "SPELL_COLORS"}
	return null


static func condition(r: OracleIr, t: String) -> Dictionary:
	var m := _m("^you drew (\\w+) or more cards this turn$", t)
	if m != null:
		return r._condition("you've drawn %s or more cards this turn" % m.get_string(1))
	m = _m("^there are (\\w+) or more ((?:permanent|card) types among cards in .+)$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		var sorts: Variant = r._amount_phrase("the number of " + m.get_string(2))
		return {"amount": sorts, "n_min": OracleIr._num(m.get_string(1))} if sorts != null else {}
	if t == "you own it" and r._event_on == "DIES":
		return {"left_was": {"owner": "SOURCE_CONTROLLER"}}
	if _m("^~ dealt damage to an opponent this turn$", t) != null:
		return {"amount": {"expr": "TURN", "of": "DEALT", "to": "OPPONENT"}, "n_min": 1}
	if t == "~ didn't attack or come under your control this turn":
		return {"not": {"any": [{"self_is": {"attacked_this_turn": true}}, {"self_is": {"new_here": true}}]}}
	return {}


static func header(r: OracleIr, h: String) -> Dictionary:
	## "Whenever a creature you control with flash or haste is dealt damage"
	var m := _m("^an? (.+? with [a-z ]+ or [a-z ]+) is dealt (combat )?damage$", h)
	if m != null:
		var q := group(r, m.get_string(1))
		if not q.is_empty():
			var out := {"on": "DAMAGED", "scope": "ANY", "filter": q}
			if m.get_string(2) != "":
				out["combat_only"] = true
			return out
	return {}


# --- Lines ------------------------------------------------------------------------------------------------------------------------------------------

static func line(def: CardDefinition, t: String) -> Array:
	var low := t.to_lower()
	## "Creatures your opponents control without flying or reach can't block creatures with power 2 or less."
	var m := _m("^(creatures .+?) can't block (creatures .+)$", t)
	if m != null:
		var r := OracleIr.new()
		var by := group(r, m.get_string(1).to_lower().replace("creatures ", "creature "))
		var q := OracleIr.LateWords._things(r, m.get_string(2).to_lower().replace("creatures ", "creature "))
		if by.is_empty() or q.is_empty() or not OracleIr.words_known([by, q]):
			return []
		return [OracleIr._st({"scope": "NONE", "cant_be_blocked_by_group": {"query": q, "by": by}})]
	## "Creatures you control have base power and toughness X/X, where X is the number of creatures you control."
	m = _m("^creatures you control have base power and toughness X/X, where X is (.+)$", t)
	if m != null:
		var size: Variant = OracleIr.new()._amount_phrase(m.get_string(1))
		if size == null or not OracleIr.lasting_amount(size):
			return []
		return [OracleIr._st({"scope": "ALL", "query": {"type": "creature", "controller": "SOURCE_CONTROLLER"}, "base_pt": [size, size]})]
	if low == "if one or more +1/+1 counters would be put on ~, that many plus one +1/+1 counters are put on it instead":
		return [OracleIr._st({"scope": "NONE", "counter_repl": {"counter": "+1/+1", "on": "self", "yours": false, "plus": 1}})]
	if low == "if you would lose the game, instead exile ~ and your life total becomes equal to your starting life total":
		return [OracleIr._st({"scope": "NONE", "lose_instead": "START"})]
	if low == "prevent all damage that would be dealt to you and permanents you control by sources with the chosen name":
		return [OracleIr._st({"scope": "NONE", "shield": {"from": {"q": {"name": "$chosen"}}, "to": {"player": "YOU", "object": {"controller": "SOURCE_CONTROLLER"}}}})]
	## "Equipped creature gets +1/+1 for each land on the battlefield with the same name as the exiled card."
	if low == "equipped creature gets +1/+1 for each land on the battlefield with the same name as the exiled card":
		var n := {"query": {"type": "land", "named_as_exiled": true}}
		return [OracleIr._st({"scope": "EQUIPPED", "power": 0, "toughness": 0, "x_power": n, "x_toughness": n.duplicate(true)})]
	## "Sacrifice an artifact, creature, or land: Remove a time counter from ~. Activate only if ~ is suspended." (CR 702.62b)
	m = _m("^(.+?): (remove a time counter from ~)\\. activate only if ~ is suspended$", t)
	if m != null:
		var paid := OracleIr._read_clean(def, m.get_string(1) + ": Draw a card.")
		if paid.size() != 1 or not ((paid[0] as Dictionary).get("restrictions", []) as Array).is_empty():
			return []
		(paid[0] as Dictionary)["effects"] = [{"kind": "TIME_COUNTERS", "params": {"self": true, "n": 1, "remove": true}}]
		(paid[0] as Dictionary)["restrictions"] = ["FROM_EXILE", {"cond": {"self_counters": {"name": "time", "min": 1}}}]
		return paid
	return []
