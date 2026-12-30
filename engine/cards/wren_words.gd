extends RefCounted
## Oracle text about what was there a moment ago (Equipment that was attached to it, artifacts destroyed this way, whoever ~ has hit), about
## piles of face-down cards, cards paid for one by one, and counters that come in greater numbers. Asked by LarkWords after its own; what it
## writes is done by WrenEffects (abilities/wren_effects.gd).
## No class_name: preload it (LarkWords.WrenWords).

## [text that shows it's there, what it's found by, the plainer words] (ExtraWords.said_plainly)
const TEXT_SAME := [
	["Target creature you control fights that creature", "Choose target creature an opponent controls\\. When that creature dies this turn, ([^.]+)\\. Target creature you control fights that creature\\.",
		"Target creature an opponent controls fights target creature you control, and if it dies this turn, $1."],
	["the number of artifacts they controlled that were put into a graveyard this way", "~ deals damage to each player equal to the number of artifacts they controlled that were put into a graveyard this way\\.",
		"~ deals 1 damage to the controller of each permanent that died this way."],
	["~ deals 1 damage to that land's controller unless they pay", "For each land destroyed this way, ~ deals 1 damage to that land's controller unless they pay (\\{\\d+\\})\\.",
		"~ deals 1 damage to the controller of each permanent that died this way unless they pay $1."],
	["flip a coin for each opponent you have", "flip a coin for each opponent you have\\. For each flip you win, ([^.]+)\\. For each flip you lose, ([^.]+)\\.", "flip a coin for each opponent, winning $1 and losing $2."],
	["unless that permanent's controller or that player pays", "(~ deals \\d+ damage to any target) unless that permanent's controller or that player pays (\\{\\d+\\})\\. If they do, ~ deals (\\d+) damage to the permanent or player\\.",
		"$1, or only $3 if its controller or that player pays $2."],
	["For each of them, put your choice of", "For each of them, put your choice of ([^.]+) on it\\.", "Put your choice of $1 on each of them."],
	["it gains trample and gets +X/+X", "it gains (\\w+) and gets \\+X/\\+X until end of turn", "it gets +X/+X and gains $1 until end of turn"],
	["Choose any number of target opponents. Create", "Choose any number of target opponents\\. (Create X [^.]+) those opponents control\\.", "Choose up to one target opponent. $1 that player controls."],
	["on that Hero and a +1/+1 counter on ~", "Put (an? \\S+ counter) on that (\\w+) and (an? \\S+ counter) on ~\\.", "Put $1 on it. Put $3 on ~."],
	["deathtouch, \"Ward", "Commander creatures you own get (\\S+) and have (\\w+), (\\w+), \"([^\"]+?),?\" and \"([^\"]+)\"",
		"Commander creatures you own get $1 and have $2 and $3.\nCommander creatures you own have \"$4.\"\nCommander creatures you own have \"$5\""],
	["power to the creature's controller", "damage equal to (?:the|that) creature's power to the creature's controller", "damage equal to that creature's power to its controller"],
	["until end of turn, and you may put a", "until end of turn, and you may put an? ", "until end of turn. You may put a "],
	["target creature spell or planeswalker spell", "target creature spell or planeswalker spell", "target creature or planeswalker spell"],
	["equal to his power", "damage equal to his power", "damage equal to its power"],
	["draws their second card each turn, or casts their second spell each turn", "Whenever an opponent attacks you with two or more creatures, draws their second card each turn, or casts their second spell each turn, ([^.]+)\\.",
		"Whenever an opponent attacks you with two or more creatures, $1.\nWhenever an opponent draws their second card each turn, $1.\nWhenever an opponent casts their second spell each turn, $1."],
	["also create X", "(If X is \\d+ or more, )also create X", "$1create X"],
	["unless the player puts a", "Whenever a player puts an? (\\w+) onto the battlefield, ~ deals (\\d+) damage to that player unless the player puts", "Whenever a $1 enters, ~ deals $2 damage to its controller unless that player puts"],
	["creatures you control with flying deal combat damage", "one or more creatures you control with (\\w+) deal combat damage", "one or more creatures with $1 you control deal combat damage"],
	["She's a land named", "if she was a nonland creature, (return ~ [^.]+)\\. She's a land named (\\w+)\\. She gains (\"[^\"]+\")", "if it was a nonland creature, $1. It becomes a land named $2 and gains $3"],
	["each player ~ attacked this turn loses the game", "each player ~ attacked this turn loses the game", "each opponent ~ attacked this turn loses the game"],
	["All creatures get -2/-2 until end of turn. If you have the city's blessing", "All creatures get (\\S+) until end of turn\\. If you have the city's blessing, instead only creatures your opponents control get \\1 until end of turn\\.",
		"Creatures get $1 until end of turn, your own only without the city's blessing."],
	["draw three cards instead if an opponent", "(If an opponent has more cards in hand than you), draw two cards\\. Draw three cards instead if (an opponent has at least \\w+ more cards in hand than you)\\.",
		"If $2, draw a card. $1, draw two cards."],
	["Return two of them at random to the battlefield and put the other", "Choose three target creature cards (?:in|from) your graveyard\\. Return two of them at random to the battlefield and put the other on the bottom of your library\\.",
		"Two of three target creature cards from your graveyard at random return, the other goes under your library."],
	["~ deals that much damage to any target. Then put a", "(with mana value equal to the number of \\w+ counters on ~), ~ deals that much damage to any target", "$1, ~ deals damage equal to that spell's mana value to any target"],
	["this turn, if ~ was kicked, you gain life equal to that damage", "Whenever that creature deals combat damage this turn, if ~ was kicked, ", "If ~ was kicked, whenever that creature deals combat damage this turn, "],
	["\"You have no maximum hand size\" and", "(Enchanted creature has) \"You have no maximum hand size\" and (\"[^\"]+\")", "$1 \"You have no maximum hand size.\"\n$1 $2"],
	["and they scry 2. If that cost wasn't paid", "If the (\\{[^ ]+) cost was paid, you draw three cards, then an opponent creates two Treasure tokens and they scry 2\\. If that cost wasn't paid, ([^.]+)\\.",
		"If the $1 cost was paid, you draw three cards. If the $1 cost was paid, an opponent creates two Treasure tokens, then that player scries 2. If the $1 cost wasn't paid, $2."],
	["only if at least one creature is blocking ~, and only once each turn", "Activate only during the declare blockers step, only if at least one creature is blocking ~, and only once each turn\\.",
		"Activate only during the declare blockers step. Activate only if at least one creature is blocking ~. Activate only once each turn."],
	["spell from your hand with mana value less than or equal to", "(?i)you may cast an? (\\w+) spell from your hand (with mana value less than or equal to [^.]+?) without paying its mana cost", "You may cast an $1 spell $2 from your hand without paying its mana cost"],
	["If you draw one or more cards this way, discard two cards", "you may draw X cards, where X is the number of colors of mana spent to cast ~\\. If you draw", "you may draw a card for each color of mana spent to cast ~. If you draw"],
	["the tapped creature's power to target attacking", "the tapped creature's power to target attacking", "the power of the creature tapped this way to target attacking"],
	["on top of its owner's library instead", "(?i)if (you win|you have the city's blessing), you may put that (creature|permanent) on top of its owner's library instead", "You may put that $2 on top of its owner's library instead, but only if $1"],
	["Exile up to one target Equipment attached to that creature. If that creature would die", "(Exile up to one target Equipment attached to that creature\\.) (If that creature would die this turn, exile it instead\\.)", "$2 $1"],
	["enchanted player mills X cards, where X is", "enchanted player mills X cards, where X is the number of cards put into their graveyard from anywhere this turn", "enchanted player mills as many cards as were put into their graveyard this turn"],
	["that attacking creature gains", "that attacking creature gains", "that creature gains"],
	["the opponent to your left controls. Then that player may copy ~", "target creature the opponent to your left controls\\. Then that player may copy ~ and may choose new targets for the copy\\.",
		"target creature an opponent controls. Then each opponent may copy ~ and may choose new targets for the copy."],
	["when each opponent casts their first spell of the game", "when each opponent casts their first spell of the game, ([^.]+)\\.", "at each opponent's first spell of the game, $1."],
	["If an opponent protects it, remove a defense counter from it", "Choose target battle\\. If an opponent protects it, remove a defense counter from it\\. Otherwise, put a defense counter on it\\.",
		"Remove a defense counter from target battle if an opponent protects it, or put one on it if not."],
	["and creatures you control can't be the targets of blue or black spells", "Spells you control can't be countered by blue or black spells this turn, and creatures you control can't be the targets of blue or black spells this turn\\.",
		"Spells you control can't be countered by blue or black spells this turn. Creatures you control can't be the targets of blue or black spells this turn."],
	["For each nonland permanent, choose a player at random", "For each nonland permanent, choose a player at random\\. Then each player gains control of each permanent for which they were chosen\\. Untap those permanents\\.",
		"Scatter all nonland permanents at random among the players, untapped."],
	["This planeswalker deals", "\\]: This planeswalker deals", "]: ~ deals"],
	["you may suspect one of the other creatures. If you do", "you may suspect one of the other creatures\\. If you do, ~ is no longer suspected\\.", "you may suspect one of the other creatures instead of ~."],
	["to it, then attach them to another creature", "(?i)gain control of all Auras and Equipment that were attached to it, then attach them to another creature\\.", "Move all Auras and Equipment that were attached to it to another creature."],
	["f there are cards exiled with ~, put them", "(?i)if there are cards exiled with ~, put them into their owner's graveyard, then ~ deals that much damage to each opponent",
		"put all cards exiled with ~ into their owner's graveyard. ~ deals damage to each opponent, one for each card put there"],
	["You may cast target creature card in a graveyard this turn. When you cast it", "When you cast it this turn, ~ gains all activated abilities of that card until end of turn\\.", "As you do, ~ gains all activated abilities of that card until end of turn."],
	["if you gained life this turn, distribute up to that many", "distribute up to that many (\\S+) counters among any number of other target creatures", "distribute up to as many $1 counters as life you gained among any number of other target creatures"],
]


const FinchWords := preload("res://engine/cards/finch_words.gd")


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _add(r: OracleIr, kind: String, params: Dictionary) -> bool:
	r._effects.append({"kind": kind, "params": params})
	return true


static func _things(r: OracleIr, words: String) -> Dictionary:
	return OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords._things(r, words)


static func _cards(r: OracleIr, words: String) -> Dictionary:
	return OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords._cards(r, words)


## The params of the last effect when it's of that kind, else {}.
static func _last(r: OracleIr, kind: String) -> Dictionary:
	return r._effects[-1]["params"] if not r._effects.is_empty() and str(r._effects[-1]["kind"]) == kind else {}


## The number of the last target that's a permanent, -1 when there is none.
static func _it(r: OracleIr) -> int:
	return int(r._last_slot(range(r._targets.size()), ["PERMANENT"]))


## A target found by those words: its slot, -1 when they aren't read.
static func _aim(r: OracleIr, words: String) -> int:
	var t0 := r._targets.size()
	if r._target(words) < 0 or r._targets.size() != t0 + 1:
		r._targets.resize(t0)
		return -1
	return t0


## Effects read on their own, as part of what `r` is reading: [] when they aren't, or when they'd need targets of their own.
static func _inner(r: OracleIr, text: String, about_player: bool = false) -> Array:
	var one := OracleIr.new()
	r._context_to(one)
	one._player_event = one._player_event or about_player
	return one._effects if one._read_effects(text) and one._targets.is_empty() and not one._effects.is_empty() and not OracleIr.has_note({"e": one._effects}) else []


static func sentence(r: OracleIr, s: String) -> bool:
	if _also(r, s):
		return true
	return _gone(r, s) or _tolls(r, s) or _bigger(r, s) or _piles(r, s) or _rest(r, s) or FinchWords.sentence(r, s)


# --- What was attached, destroyed, exiled ------------------------------------------------------------------------------------

static func _gone(r: OracleIr, s: String) -> bool:
	## "Destroy target creature. You gain control of all Equipment that were attached to it.", "Return target creature to its owner's hand. Gain
	## control of all Auras and Equipment that were attached to it, then attach them to another creature."
	var m := _m("^(?:you )?gain control of all (auras and )?equipment that were attached to it()$", s)
	if m == null:
		m = _m("^move all (auras and )equipment that were attached to it( to another creature)$", s)
	if m != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) in ["DESTROY", "MOVE_ZONE"] and (r._effects[-1]["params"] as Dictionary).has("target"):
		var kinds: Array = ["Aura", "Equipment"] if m.get_string(1) != "" else ["Equipment"]
		r._effects.insert(r._effects.size() - 1, {"kind": "NOTE_WORN", "params": {"target": int(r._effects[-1]["params"]["target"]), "subtypes": kinds}})
		return _add(r, "TAKE_WORN", {"moved_on": true} if m.get_string(2) != "" else {})
	## "~ deals 1 damage to the controller of each permanent that died this way [unless they pay {2}]."
	m = _m("^~ deals (\\d+) damage to the controller of each permanent that died this way(?: unless they pay (\\{\\d+\\}))?$", s)
	if m != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) in ["DESTROY", "DESTROY_ALL"]:
		var p: Dictionary = r._effects[-1]["params"]
		p["tally"] = str(p.get("tally", "wren_died"))
		return _add(r, "TALLY_HITS", {"key": p["tally"], "n": int(m.get_string(1))}.merged({"cost": m.get_string(2)} if m.get_string(2) != "" else {}))
	## "Whenever a face-down creature you control dies, exile it if it's an instant or sorcery card."
	m = _m("^exile it if it's an? (.+?) card$", s)
	if m != null and r._event_on == "DIES":
		var only := _cards(r, m.get_string(1))
		return not only.is_empty() and _add(r, "RETURN_DIED", {"to": "EXILE", "only": only})
	## "Put a deathtouch counter on the token if a black card was milled this way."
	m = _m("^put an? (\\S+) counter on the token if an? (.+?) card was milled this way$", s)
	if m != null and not _last(r, "MILL").is_empty() and r._effects.any(func(f: Dictionary) -> bool: return str(f["kind"]) == "CREATE_TOKEN"):
		var milled := _cards(r, m.get_string(2))
		if milled.is_empty():
			return false
		var mill := _last(r, "MILL")
		mill["tally"] = str(mill.get("tally", "wren_milled"))
		return _add(r, "PUT_COUNTER", {"created": true, "name": m.get_string(1), "n": 1, "if_cond": {"done": {"expr": "TALLY", "key": mill["tally"], "query": milled}, "min": 1}})
	## "Exile up to one card of each card type from defending player's graveyard. Put a +1/+1 counter on ~ for each card exiled this way."
	if _m("^exile up to one card of each card type from defending player's graveyard$", s) != null:
		return _add(r, "EXILE_KINDS", {"who": "DEFENDER", "tally": "wren_kinds"})
	m = _m("^put an? (\\S+) counter on ~ for each card exiled this way$", s)
	if m != null and not _last(r, "EXILE_KINDS").is_empty():
		return _add(r, "PUT_COUNTER", {"self": true, "name": m.get_string(1), "n": {"expr": "TALLY", "key": "wren_kinds", "query": {}}})
	## "If that creature was a God, its controller reveals their hand and exiles all cards from it with the same name as that creature."
	m = _m("^if that creature was an? ([a-z]+), its controller reveals their hand and exiles all cards from it with the same name as that creature$", s)
	if m != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) in ["EXILE_CARD", "MOVE_ZONE", "EXILE"] and SubtypeDb.is_creature_type(m.get_string(1)):
		return _add(r, "NAMESAKES_GONE", {"target": _it(r), "was": {"subtype": SubtypeDb.canonical(m.get_string(1))}})
	return false


# --- Paying for one thing after another -----------------------------------------------------------------------------------------

static func _tolls(r: OracleIr, s: String) -> bool:
	## "~ deals 4 damage to any target, or only 2 if its controller or that player pays {2}."
	var m := _m("^~ deals (\\d+) damage to any target, or only (\\d+) if its controller or that player pays (\\{\\d+\\})$", s)
	if m != null:
		var at := r._add_target("ANY_TARGET", {})
		return at >= 0 and _add(r, "PAY_OPTIONAL", {"who": "CONTROLLER_OF_TARGET_%d" % at, "cost": m.get_string(3), "link": "softer"}) \
			and _add(r, "DEAL_DAMAGE", {"n": int(m.get_string(1)), "target": at, "if_not_link": "softer"}) and _add(r, "DEAL_DAMAGE", {"n": int(m.get_string(2)), "target": at, "if_link": "softer"})
	## "that player loses 2 life at the beginning of their next draw step unless they pay {2} before that [draw] step": they may pay now, or then
	m = _m("^that player loses (\\d+) life at the beginning of their next draw step unless they pay (\\{\\d+\\}) before that (?:draw )?step$", s)
	if m != null:
		var who := r._that_player_who()
		var at0 := r._effects.size()
		var later := _inner(r, "at the beginning of that player's next draw step, that player loses %s life unless they pay %s" % [m.get_string(1), m.get_string(2)], true)
		if who == "" or later.size() != 1 or str(later[0]["kind"]) != "LATER":
			return false
		r._effects.append_array(later)
		r._effects.insert(at0, {"kind": "PAY_OPTIONAL", "params": {"who": who, "cost": m.get_string(2), "link": "paid_early", "prompt": "Pay %s now, so you don't lose %s life at your next draw step?" % [m.get_string(2), m.get_string(1)]}})
		r._effects[-1]["params"]["if_not_link"] = "paid_early"
		return true

	## "Look at the top five cards of your library. For each card, put that card into your graveyard unless you pay 2 life. Then put the rest into
	## your hand.", "Reveal the top three cards of your library. For each of those cards, put that card into your hand unless any opponent pays 3
	## life. Then exile the rest."
	m = _m("^for each (?:card|of those cards), put that card into your (graveyard|hand) unless (you|any opponent) pays? (\\d+) life$", s)
	if m != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) in ["SHOW", "LOOK_TOP", "LOOK_AT"]:
		var seen: Dictionary = r._effects.pop_back()
		return _add(r, "CARD_TOLL", {"n": seen["params"].get("n", 1), "shown": bool(seen["params"].get("reveal", false)), "life": int(m.get_string(3)), "who": "CONTROLLER" if m.get_string(2).to_lower() == "you" else "EACH_OPPONENT",
			"to": m.get_string(1).to_upper(), "else": ""})
	m = _m("^(?:then )?(put the rest into your hand|exile the rest)$", s)
	if m != null and not _last(r, "CARD_TOLL").is_empty() and str(_last(r, "CARD_TOLL")["else"]) == "":
		_last(r, "CARD_TOLL")["else"] = "EXILE" if m.get_string(1).to_lower().begins_with("exile") else "HAND"
		return true
	## "Choose a number. Flip a coin that many times or until you lose a flip, whichever comes first. If you win all the flips, draw two cards for
	## each flip."
	if _m("^choose a number$", s) != null and _m("Flip a coin that many times or until you lose a flip, whichever comes first\\. If you win all the flips, draw", r._ability_text) != null:
		return _add(r, "FLIP_STREAK", {})
	if _m("^flip a coin that many times or until you lose a flip, whichever comes first$", s) != null:
		return not _last(r, "FLIP_STREAK").is_empty() or (not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "FLIP_STREAK")
	m = _m("^if you win all the flips, draw (\\w+) cards for each flip$", s)
	if m != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "FLIP_STREAK":
		return _add(r, "DRAW", {"n": {"expr": "STREAK", "mult": OracleIr._num(m.get_string(1))}})
	## "flip a coin for each opponent, winning <this> and losing <that>"
	m = _m("^flip a coin for each opponent, winning (.+) and losing (.+)$", s)
	if m != null:
		var win := _inner(r, m.get_string(1), true)
		var lose := _inner(r, m.get_string(2), true)
		return not win.is_empty() and not lose.is_empty() and _add(r, "FOE_COINS", {"win": win, "lose": lose})
	return false


# --- More than printed ------------------------------------------------------------------------------------------------------------

static func _bigger(r: OracleIr, s: String) -> bool:
	## "It gets an additional -1/-1 until end of turn for each modified creature you controlled as you cast ~."
	var m := _m("^it gets an additional ([+-]\\d+)/([+-]\\d+) until end of turn for each (.+?) you controlled as you cast ~$", s)
	if m != null and r._is_spell and _it(r) >= 0:
		var had := _things(r, m.get_string(3) + " you control")
		if had.is_empty():
			return false
		var many := {"expr": "AT_CAST", "of": {"query": had}}
		return _add(r, "PUMP", {"target": _it(r), "power": many.merged({"mult": int(m.get_string(1))}), "toughness": many.duplicate(true).merged({"mult": int(m.get_string(2))}), "keywords": [], "duration": "END_OF_TURN"})
	## "~ and Drakes you control each get +X/+X until end of turn, where X is ..."
	m = _m("^~ and (.+? you control) each (get .+)$", s)
	if m != null:
		var at := r._effects.size()
		if not r._clause("%s %s" % [m.get_string(1), m.get_string(2)]) or r._effects.size() != at + 1 or str(r._effects[at]["kind"]) != "PUMP" or not r._effects[at]["params"].get("each") is Dictionary:
			return false
		r._effects[at]["params"]["each"] = {"any": [{"self": true}, r._effects[at]["params"]["each"]]}
		return true
	## "Creatures get -2/-2 until end of turn, your own only without the city's blessing."
	m = _m("^creatures get (\\S+) until end of turn, your own only without the city's blessing$", s)
	if m != null:
		if not r._clause("creatures your opponents control get %s until end of turn" % m.get_string(1)) or not r._clause("creatures you control get %s until end of turn" % m.get_string(1)):
			return false
		var bless := r._condition("you have the city's blessing")
		if bless.is_empty():
			return false
		OracleIr.LateWords._when(r._effects[-1], {"not": bless})
		return true
	## "Target creature an opponent controls fights target creature you control, and if it dies this turn, you gain 3 life."
	m = _m("^target creature an opponent controls fights target creature you control, and if it dies this turn, (.+)$", s)
	if m != null:
		if _inner(r, m.get_string(1)).is_empty():
			return false
		var a := _aim(r, "target creature an opponent controls")
		var b := _aim(r, "target creature you control")
		return a >= 0 and b >= 0 and _add(r, "PUMP", {"target": a, "power": 0, "toughness": 0, "keywords": [], "grant_text": "When ~ dies, %s." % m.get_string(1), "watch": true, "duration": "END_OF_TURN"}) \
			and _add(r, "FIGHT", {"a": b, "b": a})
	## "Each of those creatures deals damage equal to its toughness to the other."
	m = _m("^each of those creatures deals damage equal to its (power|toughness) to the other$", s)
	if m != null and r._targets.size() == 2 and r._targets.all(func(d: Dictionary) -> bool: return str(d["kind"]) == "PERMANENT"):
		return _add(r, "EACH_OTHER", {"a": 0, "b": 1, "stat": m.get_string(1).to_upper()})
	## "it deals that much damage to target planeswalker that player controls or battle that player protects"
	m = _m("^(?:~|it) deals that much damage to target planeswalker that player controls or battle that player protects$", s)
	if m != null and r._damaged_player:
		var big := r._add_target("PERMANENT", {"any": [{"type": "planeswalker", "controller": "OPPONENT"}, {"type": "battle", "guarded": true}]})
		return big >= 0 and _add(r, "DEAL_DAMAGE", {"n": {"expr": "EVENT_AMOUNT"}, "target": big})
	## "Put a +1/+1 counter on it if it's a creature and a loyalty counter on it if it's a planeswalker."
	m = _m("^put an? (\\S+) counter on it if it's an? ([a-z]+) and an? (\\S+) counter on it if it's an? ([a-z]+)$", s)
	if m != null and _it(r) >= 0:
		for k in [[m.get_string(1), m.get_string(2)], [m.get_string(3), m.get_string(4)]]:
			_add(r, "PUT_COUNTER", {"target": _it(r), "name": k[0], "n": 1, "if_target_matches": {"target": _it(r), "query": {"type": str(k[1]).to_lower()}}})
		return true
	m = _m("^choose (target commander that entered this turn|target creature an opponent controls)$", s)
	if m != null:
		return _aim(r, m.get_string(1)) >= 0
	## "distribute up to that many +1/+1 counters among any number of other target creatures" (the life gained this turn)
	m = _m("^distribute up to as many (\\S+) counters as life you gained among any number of (other )?target creatures$", s)
	if m != null and r._targets.is_empty():
		if not r._target_group("distribute X %s counters among any number of %starget creatures, where X is the amount of life you gained this turn" % [m.get_string(1), m.get_string(2)], OracleIr._GROUP_FREE + "|" + OracleIr._GROUP_FIXED):
			return false
		_last(r, "SPLIT_AMONG")["up_to"] = true
		return true
	## "Each player sacrifices a Plains or a white permanent of their choice for each white permanent they control."
	m = _m("^each player sacrifices an? ([a-z]+) or an? (.+?) permanent of their choice for each (.+?) permanent they control$", s)
	if m != null:
		var kinds := [_things(r, m.get_string(1)), _things(r, m.get_string(2) + " permanent")]
		var per := _things(r, m.get_string(3) + " permanent")
		if kinds.has({}) or per.is_empty():
			return false
		per["controller"] = "SOURCE_CONTROLLER"
		return _add(r, "AS_PLAYERS", {"who": "EACH_PLAYER", "link": "each_gives", "do": [{"kind": "SACRIFICE", "params": {"who": "CONTROLLER", "as_seat": true, "query": {"any": kinds}, "n": {"query": per}}}]})
	return false


# --- Face-down piles ----------------------------------------------------------------------------------------------------------------

static func _piles(r: OracleIr, s: String) -> bool:
	## "exile it and the top card of your library in a face-down pile, shuffle that pile, then manifest those cards", "exile it and the top six
	## cards of your library in a face-down pile" ("If you do, shuffle that pile and put it back on top of your library.")
	var m := _m("^exile (?:it|~) and the top (?:(\\w+) )?cards? of your library in a face-down pile(, shuffle that pile, then manifest those cards)?$", s)
	if m != null:
		return _add(r, "FACE_PILE", {"n": OracleIr._num(m.get_string(1)) if m.get_string(1) != "" else 1, "then": "MANIFEST" if m.get_string(2) != "" else "NONE"})
	if _m("^if you do, shuffle that pile and put it back on top of your library$", s) != null and not _last(r, "FACE_PILE").is_empty():
		_last(r, "FACE_PILE")["then"] = "TOP"
		return true
	return false


# --- The others ---------------------------------------------------------------------------------------------------------------------

static func _rest(r: OracleIr, s: String) -> bool:
	## "Its activated abilities can't be activated for as long as it remains tapped."
	if _m("^its activated abilities can't be activated for as long as it remains tapped$", s) != null and _it(r) >= 0:
		return _add(r, "PUMP", {"target": _it(r), "power": 0, "toughness": 0, "keywords": ["Can't activate abilities"], "duration": {"while": "ITS_TAPPED"}})
	## "each opponent ~ attacked this turn loses the game"
	if _m("^each opponent ~ attacked this turn loses the game$", s) != null:
		return _add(r, "LOSE_GAME", {"who": "ATTACKED_BY_ME"})
	## "for each attacking creature, you may reselect which player or permanent that creature is attacking"
	if _m("^for each attacking creature, you may reselect which player or permanent that creature is attacking$", s) != null:
		return _add(r, "RE_ATTACK_ALL", {})
	## "Remove any number of counters from among permanents on the battlefield. You draw cards and lose life equal to the number of counters
	## removed this way."
	if _m("^remove any number of counters from among permanents on the battlefield$", s) != null:
		return _add(r, "STRIP_ANY", {})
	if _m("^you draw cards and lose life equal to the number of counters removed this way$", s) != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "STRIP_ANY":
		return _add(r, "DRAW", {"n": {"expr": "STRIPPED"}}) and _add(r, "LOSE_LIFE", {"n": {"expr": "STRIPPED"}, "who": "CONTROLLER"})
	## "[If you win,] you may put that creature on top of its owner's library instead." (of the creature just returned to a hand)
	var m := _m("^you may put that (?:creature|permanent) on top of its owner's library instead(?:, but only if (.+))?$", s)
	if m != null and _last(r, "MOVE_ZONE").has("target") and str(_last(r, "MOVE_ZONE").get("to", "")) == "HAND":
		var back: Dictionary = r._effects.pop_back()
		var ask := {"kind": "MAY", "params": {"link": "on_top", "prompt": "Put it on top of its owner's library instead?", "people_only": true, "bot_declines": true}}
		if m.get_string(1) != "":
			if m.get_string(1).to_lower() == "you win" and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "CLASH":
				ask["params"]["if_link"] = str(r._effects[-1]["params"]["link"])
			else:
				var when := r._condition(m.get_string(1).to_lower())
				if when.is_empty():
					return false
				OracleIr.LateWords._when(ask, when)
		r._effects.append(ask)
		var top := back.duplicate(true)
		top["params"].merge({"to": "LIBRARY", "if_link": "on_top"}, true)
		back["params"]["if_not_link"] = "on_top"
		r._effects.append_array([top, back])
		return true
	## "Choose a permanent you control. Prevent all combat damage target creature would deal this turn if it shares a color with that permanent."
	if _m("^choose a permanent you control$", s) != null and _m("if it shares a color with that permanent", r._ability_text) != null:
		return true
	if _m("^prevent all combat damage target creature would deal this turn if it shares a color with that permanent$", s) != null:
		var dog := _aim(r, "target creature")
		return dog >= 0 and _add(r, "HUE_SHIELD", {"target": dog})
	## "~ deals 2 damage to up to one target creature or planeswalker and 2 damage to target player"
	m = _m("^~ deals (\\d+) damage to up to one target creature or planeswalker and (\\d+) damage to target player$", s)
	if m != null:
		var one := r._add_target("PERMANENT", {"type_any": ["creature", "planeswalker"]})
		var two := r._add_target("PLAYER", {})
		if one < 0 or two < 0:
			return false
		r._targets[one]["optional"] = true
		return _add(r, "DEAL_DAMAGE", {"n": int(m.get_string(1)), "target": one}) and _add(r, "DEAL_DAMAGE", {"n": int(m.get_string(2)), "target": two})
	## "Choose three target creature cards from your graveyard." (two of them come back at random: ExtraWords._by_chance)
	if _m("^choose three target creature cards from your graveyard$", s) != null and r._targets.is_empty():
		return r._target_group("three target creature cards from your graveyard", OracleIr._GROUP_FIXED)
	return false


# --- Amounts, conditions, headers ---------------------------------------------------------------------------------------------------

static func amount(r: OracleIr, p: String) -> Variant:
	var mine: Variant = _amount_more(r, p)
	return mine if mine != null else FinchWords.amount(r, p)


static func count(r: OracleIr, phrase: String) -> Variant:
	var mine: Variant = _count_more(r, phrase)
	return mine if mine != null else FinchWords.count(r, phrase)


static func condition(r: OracleIr, t: String) -> Dictionary:
	## "you sacrificed three or more clues this turn"
	var m := _m("^you sacrificed (\\w+) or more ([a-z]+?)s this turn$", t)
	if m != null and SubtypeDb.canonical(m.get_string(2)) != "" and OracleIr._num(m.get_string(1)) > 0:
		return {"amount": {"expr": "SACKED_TURN", "subtype": SubtypeDb.canonical(m.get_string(2))}, "n_min": OracleIr._num(m.get_string(1))}
	m = _m("^you have at least (\\d+) life more than your starting life total$", t)
	if m != null:
		return r._condition("your life total is at least %s greater than your starting life total" % m.get_string(1))
	if _m("^that player attacked you during their last turn$", t) != null:
		return {"foe_attacked_last_turn": true}
	## "a player controls more Wizards than each other player", "a player has more cards in hand than each other player"
	m = _m("^a player controls more ([a-z]+) than each other player$", t)
	if m != null:
		var most := r._leader_word("the player who controls the most " + m.get_string(1))
		return {"leader": most} if most != "" else {}
	if _m("^a player has more cards in hand than each other player$", t) != null:
		return {"leader": "MOST_HAND"}
	m = _m("^an opponent has at least (\\w+) more cards in hand than you$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"amount": {"expr": "FOE_HAND_OVER"}, "n_min": OracleIr._num(m.get_string(1))}
	var mine := _condition_more(r, t)
	return mine if not mine.is_empty() else FinchWords.condition(r, t)


static func header(r: OracleIr, h: String) -> Dictionary:
	var s := RegEx.create_from_string("(?i)^when(?:ever)? ").sub(h, "")
	if _m("^you attack with ~ and/or your commander$", s) != null:
		return {"on": "EV_ATTACK", "who": "YOU", "scope": "ANY", "batch": true, "filter": {"any": [{"self": true}, {"commander": true, "own": true}]}}
	## "you cast an instant or sorcery spell with mana value greater than the number of experience counters you have"
	var m := _m("^(.+ casts? an? .*spell) with mana value greater than (the number of .+)$", s)
	if m != null:
		var worth: Variant = OracleIr.new()._amount_phrase(m.get_string(2))
		var bare := r._header(m.get_string(1))
		if not (worth is Dictionary) or str(bare.get("on", "")) != "SPELL_CAST" or not bare.get("filter") is Dictionary:
			return {}
		bare["filter"]["mv_over"] = worth
		return bare
	var mine := _header_more(r, s)
	return mine if not mine.is_empty() else FinchWords.header(r, s)


# --- Lines --------------------------------------------------------------------------------------------------------------------------

## A line read as a plainer one, [] when that isn't one whole ability.
static func _plain(def: CardDefinition, text: String) -> Array:
	var got := OracleIr._read_clean(def, text)
	return got if got.size() == 1 and not OracleIr.has_note(got) else []


static func line(def: CardDefinition, t: String) -> Array:
	## "Whenever ~ and/or one or more other nontoken creatures you control enter, if none of them were cast or no mana was spent to cast them, ..."
	var m := _m("^whenever ~ and/or (one or more) other (.+? you control enter), if none of them were cast or no mana was spent to cast them, (.+)$", t)
	if m != null:
		var group := _plain(def, "Whenever %s %s, %s" % [m.get_string(1), m.get_string(2), m.get_string(3)])
		if group.is_empty() or not group[0]["trigger"].get("filter") is Dictionary:
			return []
		group[0]["trigger"]["filter"] = {"any": [{"self": true}, group[0]["trigger"]["filter"]]}
		group[0]["trigger"]["only_when"] = {"all_unpaid": true}
		return group
	## "Enchanted creature loses all abilities and is a ... creature with base power and toughness 1/1 named Legitimate Businessperson."
	m = _m("^(enchanted creature .+?),? named ([A-Z][A-Za-z' ]+)\\.?$", t)
	if m != null:
		var plain := _plain(def, m.get_string(1) + ".")
		if plain.is_empty() or not plain[0].get("static") is Dictionary:
			return []
		plain[0]["static"]["host_name"] = m.get_string(2)
		return plain
	## "{2}{U/B}, Exile ~ from your graveyard: Put a +1/+1 counter on target creature you control. It gains ~'s other abilities."
	m = _m("^(.+: .+? target creature you control)\\. it gains ~'s other abilities\\.?$", t)
	if m != null and def != null:
		var most := _plain(def, m.get_string(1) + ".")
		var others: Array = []
		for one in OracleIr.normalize(def).split("\n", false):
			if not str(one).contains("other abilities"):
				others.append(str(one))
		if most.is_empty() or others.is_empty():
			return []
		(most[0]["effects"] as Array).append({"kind": "PUMP", "params": {"target": 0, "power": 0, "toughness": 0, "keywords": [], "grant_text": "\n".join(PackedStringArray(others)), "duration": "PERMANENT"}})
		return most
	m = _m("^when ~ enters during the declare attackers step, (.+)$", t)
	if m != null:
		var in_time := _plain(def, "When ~ enters, " + m.get_string(1))
		if in_time.is_empty():
			return []
		in_time[0]["trigger"]["only_when"] = {"step": "DECLARE_ATTACKERS"}
		return in_time
	## "As ~ enters, sacrifice any number of creatures. ~'s power becomes the total power of those creatures and its toughness becomes their total
	## toughness."
	if _m("^as ~ enters, sacrifice any number of creatures\\. ~'s power becomes the total power of those creatures and its toughness becomes their total toughness\\.?$", t) != null:
		return [{"kind": "TRIGGERED", "costs": [], "targets": [], "restrictions": [], "trigger": {"on": "AS_ENTERS"}, "effects": [{"kind": "EATEN_STATS", "params": {}}]}]
	## Counters in greater numbers (CR 614.1a, RulesEngine.counters_to_put)
	m = _m("^if (you|an opponent) would put one or more counters on a permanent( you control| or player)?, (?:they )?put (that many plus one|twice that many|half that many) of each of those kinds of counters on that permanent(?: or player)? instead(, rounded down)?\\.?$", t)
	if m == null:
		m = _m("^if one or more counters would be put on a permanent( you control)(), (that many plus one|twice that many) of each of those kinds of counters are put on that permanent instead\\.?$", t)
	if m != null:
		var foe := m.get_string(1).to_lower() == "an opponent"
		var on := m.get_string(1) + m.get_string(2)
		var rule := {"counter": "", "on": "permanent", "yours": on.to_lower().contains("you control")}
		if not on.to_lower().begins_with(" you control"):
			rule["by_foe" if foe else "by_you"] = true
		if on.to_lower().contains("or player"):
			rule["players"] = true
		match m.get_string(3).to_lower():
			"that many plus one":
				rule["plus"] = 1
			"twice that many":
				rule["factor"] = 2
			_:
				rule["halve"] = true
		return [OracleIr._st({"scope": "NONE", "counter_repl": rule})]
	m = _m("^if you would put one or more \\+1/\\+1 counters on a creature you control, put (that many plus one|twice that many) \\+1/\\+1 counters on it instead\\.?$", t)
	if m != null:
		return [OracleIr._st({"scope": "NONE", "counter_repl": {"counter": "+1/+1", "on": "creature", "yours": true, "by_you": true}.merged({"factor": 2} if m.get_string(1).to_lower().begins_with("twice") else {"plus": 1})})]
	if _m("^if a modular triggered ability would put one or more \\+1/\\+1 counters on a creature you control, that many plus one \\+1/\\+1 counters are put on it instead\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "counter_repl": {"counter": "+1/+1", "on": "creature", "yours": true, "plus": 1, "modular": true}})]
	## "At the beginning of your upkeep, ~ deals X damage to target opponent previously dealt damage by it, where X is ..."
	m = _m("^(.+? deals .+? damage to target opponent) previously dealt damage by it(, .+|\\.)$", t)
	if m != null:
		var again := _plain(def, m.get_string(1) + m.get_string(2))
		if again.is_empty() or (again[0]["targets"] as Array).size() != 1:
			return []
		again[0]["targets"][0]["query"]["hit_before"] = true
		return again
	var mine := _line_more(def, t)
	return mine if not mine.is_empty() else FinchWords.line(def, t)


# --- More sentences -----------------------------------------------------------------------------------------------------------------

## What a sentence says, done only while `cond` holds.
static func _when(r: OracleIr, from: int, cond: Dictionary) -> bool:
	if cond.is_empty() or r._effects.size() <= from:
		return false
	for fx in r._effects.slice(from):
		OracleIr.LateWords._when(fx, cond)
	return true


static func _said(r: OracleIr, text: String, cond: Dictionary = {}) -> bool:
	var at := r._effects.size()
	return r._clause(text) and r._effects.size() > at and (cond.is_empty() or _when(r, at, cond))


## Conditions about the permanent the trigger is about: whose it is.
const ITS_YOURS := {"amount": {"expr": "EVENT_MINE"}, "n_min": 1}
const NOT_YOURS := {"amount": {"expr": "EVENT_MINE"}, "n_max": 0}


static func _also(r: OracleIr, s: String) -> bool:
	return _marks(r, s) or _seats(r, s) or _hands(r, s) or _swaps(r, s) or _makes(r, s)


# Counters
static func _marks(r: OracleIr, s: String) -> bool:
	## "Put a +1/+1 counter on target creature you control, then double the number of +1/+1 counters on each creature that had a +1/+1 counter put
	## on it this way."
	var m := _m("^(?:then )?double the number of (\\S+) counters on each creature that had an? \\1 counter put on it this way$", s)
	if m != null and str(_last(r, "PUT_COUNTER").get("name", "")) == m.get_string(1):
		var on := {"name": m.get_string(1)}
		for key in ["target", "each_target", "each"]:
			if _last(r, "PUT_COUNTER").has(key):
				on[key] = _last(r, "PUT_COUNTER")[key]
		return on.size() > 1 and _add(r, "DOUBLE_COUNTERS", on)
	## "Remove a defense counter from target battle if an opponent protects it, or put one on it if not."
	if _m("^remove a defense counter from target battle if an opponent protects it, or put one on it if not$", s) != null:
		var at := r._add_target("PERMANENT", {"type": "battle"})
		return at >= 0 and _add(r, "PUT_COUNTER", {"target": at, "name": "defense", "n": 1, "if_target_matches": {"target": at, "query": {"none": [{"guarded": true}]}}}) \
			and _add(r, "REMOVE_COUNTERS", {"target": at, "name": "defense", "n": 1, "if_target_matches": {"target": at, "query": {"guarded": true}}})
	## "When you do, you may remove a counter from another target permanent or opponent."
	if _m("^you may remove a counter from another target permanent or opponent$", s) != null:
		var plucked := r._add_target("ANY_TARGET", {"permanents": true, "other": true, "opponent": true})
		r._targets[plucked]["harms"] = true
		return plucked >= 0 and _add(r, "PLUCK", {"target": plucked})
	## "remove all fuse counters from it and destroy it"
	m = _m("^remove all (\\S+) counters from it and destroy it$", s)
	if m != null and r._event_on == "EV_COUNTERS":
		return _add(r, "REMOVE_COUNTERS", {"trigger_object": true, "name": m.get_string(1), "all": true}) and _add(r, "DESTROY", {"trigger_object": true})
	if _m("^put two loyalty counters on it for each planeswalker destroyed this way$", s) != null and r._effects.size() > 1 and str(r._effects[0]["kind"]) == "DESTROY":
		r._effects[0]["params"]["tally"] = "wren_died"
		return r._last_slot(range(r._targets.size()), ["PERMANENT"]) >= 0 and _add(r, "PUT_COUNTER", {"target": _it(r), "name": "loyalty", "n": {"expr": "DIED_OF", "key": "wren_died", "mult": 2}})
	return false


# Players
static func _seats(r: OracleIr, s: String) -> bool:
	## "Each opponent who does can't attack you or permanents you control during their next turn."
	if _m("^each opponent who does can't attack you or permanents you control during their next turn$", s) != null and not _last(r, "AS_PLAYERS").is_empty():
		var asked := _last(r, "AS_PLAYERS")
		(asked["do"] as Array).append({"kind": "TRUCE", "params": {}})
		return true
	## "each player gains control of ..."
	if _m("^choose left or right$", s) != null and _m("controlled by the next player in the chosen direction", r._ability_text) != null:
		return true
	var m := _m("^each player gains control of all nonland permanents other than ~ controlled by the next player in the chosen direction$", s)
	if m != null:
		return _add(r, "PASS_AROUND", {})
	if _m("^scatter all nonland permanents at random among the players, untapped$", s) != null:
		return _add(r, "SCRAMBLE", {"untap": true})
	if _m("^enchanted player mills as many cards as were put into their graveyard this turn$", s) != null:
		return _add(r, "MILL", {"n": {"expr": "BINNED_TURN"}, "who": "HOST_PLAYER"})
	## "It becomes a land named Moon and gains "{T}: Add {C}."" (the card that just came back)
	m = _m("^it becomes a land named (\\w+) and gains \"([^\"]+)\"$", s)
	if m != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "RETURN_SELF_FROM_GY":
		return OracleIr.quote_reads(m.get_string(2)) and _add(r, "PUMP", {"moved": true, "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT",
			"change": {"card_set": ["Land"], "name": m.get_string(1)}, "grant_text": m.get_string(2)})
	## "enchanted player loses the game"
	m = _m("^enchanted player ((?:loses|mills|discards|draws|sacrifices|exiles) .+)$", s)
	if m != null:
		var theirs := _inner(r, "that player " + m.get_string(1), true)
		if theirs.is_empty():
			return false
		r._effects.append_array(_about(theirs, "TRIGGER_PLAYER", "HOST_PLAYER"))
		return true
	## "choose another target player. ~ deals damage equal to that spell's mana value to the chosen player."
	if _m("^choose another target player$", s) != null and r._spell_trigger:
		return r._add_target("PLAYER", {"not_event": true}) >= 0
	if _m("^~ deals damage equal to that spell's mana value to the chosen player$", s) != null and r._spell_trigger and r._last_slot(range(r._targets.size()), ["PLAYER"]) >= 0:
		return _add(r, "DEAL_DAMAGE", {"n": {"expr": "SPELL_MV"}, "target": int(r._last_slot(range(r._targets.size()), ["PLAYER"]))})
	## "If that player doesn't, they tap all lands with mana abilities they control and lose all unspent mana."
	if _m("^if that player doesn't, they tap all lands with mana abilities they control and lose all unspent mana$", s) != null and not _last(r, "COUNTER_UNLESS_PAY").is_empty():
		return _add(r, "AS_PLAYERS", {"who": "CONTROLLER_OF_TARGET_0", "link": "sunk", "if_not_link": "fee_paid", "do": [
			{"kind": "TAP_EACH", "params": {"as_seat": true, "query": {"type": "land", "mana_ability": true, "controller": "SOURCE_CONTROLLER"}}},
			{"kind": "NO_MANA", "params": {"as_seat": true, "who": "CONTROLLER"}}]})
	## "that player creates a 1/1 red Goblin creature token with "Creatures you control attack each combat if able.""
	m = _m("^that player (creates .+? token with \".+\")$", s)
	if m != null and r._that_player_who() != "":
		var one := OracleIr.new()
		if one._clause("create" + m.get_string(1).substr(7)) and one._targets.is_empty() and one._effects.size() == 1 and str(one._effects[0]["kind"]) == "CREATE_TOKEN":
			((one._effects[0] as Dictionary)["params"] as Dictionary)["as_seat"] = true
			return _add(r, "AS_PLAYERS", {"who": r._that_player_who(), "link": "seat_makes", "do": one._effects})
	## "you and defending player each discard a card or sacrifice a permanent. You draw a card for each land card put into a graveyard this way."
	if _m("^you and defending player each discard a card or sacrifice a permanent$", s) != null:
		return _add(r, "GIVE_ONE", {"tally": "given"})
	if _m("^you draw a card for each land card put into a graveyard this way$", s) != null and _is_last(r, "GIVE_ONE"):
		return _add(r, "DRAW", {"n": {"expr": "TALLY", "key": "given", "query": {"type": "land"}}})
	## "Any opponent may have you put that card into your hand. If no player does, you draw three cards."
	if _m("^any opponent may have you put that card into your hand$", s) != null and _is_last(r, "SEARCH"):
		return _add(r, "LET_HAVE", {"link": "let_have"})
	m = _m("^if no player does, you (draw .+)$", s)
	if m != null and _is_last(r, "LET_HAVE"):
		var at := r._effects.size()
		if not r._clause(m.get_string(1)):
			return false
		for fx in r._effects.slice(at):
			fx["params"]["if_not_link"] = "let_have"
		return true
	## "~ deals damage to each opponent equal to the power of the creature they exiled."
	if _m("^~ deals damage to each opponent equal to the power of the creature they exiled$", s) != null:
		for fx in r._effects:
			if str(fx["kind"]) == "DO_SOME" and str(fx["params"].get("act", "")) == "EXILE":
				fx["params"]["tally"] = "gave_up"
				return _add(r, "TALLY_HITS", {"key": "gave_up", "n": 1, "stat": "power"})
	return false


static func _is_last(r: OracleIr, kind: String) -> bool:
	return not r._effects.is_empty() and str(r._effects[-1]["kind"]) == kind


# Cards in hand, in exile, in the library
static func _hands(r: OracleIr, s: String) -> bool:
	## "If you cast an artifact spell ... from your hand or graveyard by paying life equal to its mana value rather than paying its mana cost"
	var m := _m("^you may cast an? (.+?) spell from your hand or graveyard by paying life equal to its mana value rather than paying its mana cost$", s)
	if m != null:
		var like := _cards(r, m.get_string(1))
		return not like.is_empty() and _add(r, "CAST_EXILED", {"cards": "BOTH:CONTROLLER", "n": 1, "filter": like, "life": true})
	## "reveal any number of other artifact cards from your hand"; "~ enters with a +1/+1 counter on it for each card revealed this way" (a line)
	## "exile all cards from your hand face down. If you do, put all other cards you own exiled with ~ into your hand": one swap
	if _m("^you may trade your hand for the cards you own exiled with ~$", s) != null:
		return _add(r, "HAND_TRADE", {})
	if _m("^put all commanders you own from the command zone and from your graveyard into your hand$", s) != null:
		return _add(r, "COMMANDERS_HOME", {})
	## "Choose up to seven face-up exiled cards you own. Exile all the cards from your library, then put the chosen cards on top of your library."
	m = _m("^choose up to (\\w+) face-up exiled cards you own$", s)
	if m != null:
		return _add(r, "NEW_LIBRARY", {"n": OracleIr._num(m.get_string(1))})
	if _m("^exile all the cards from your library(?:, then put the chosen cards on top of your library)?$", s) != null and _is_last(r, "NEW_LIBRARY"):
		return true
	if _m("^(?:then )?put the chosen cards on top of your library$", s) != null and _is_last(r, "NEW_LIBRARY"):
		return true
	## "Search your library for an artifact card with a mana ability or a basic land card, reveal it, ..."
	m = _m("^search your library for an? (.+? card with a mana ability) or (a basic land card)(, .+)$", s)
	if m != null:
		var at := r._effects.size()
		if not r._clause("search your library for an %s%s" % [m.get_string(1), m.get_string(3)]) or r._effects.size() != at + 1 or not r._effects[at]["params"].get("filter") is Dictionary:
			return false
		r._effects[at]["params"]["filter"] = {"any": [r._effects[at]["params"]["filter"], {"type": "land", "basic_land": true}]}
		return true
	## "return any number of artifact creature cards with total mana value 6 or less from your graveyard to the battlefield"
	m = _m("^(?:then )?return any number of (.+?) cards with total mana value (\\d+) or less from your graveyard to the battlefield$", s)
	if m != null:
		var kind := _cards(r, m.get_string(1))
		return not kind.is_empty() and _add(r, "RISE_WITHIN", {"filter": kind, "total": int(m.get_string(2))})
	## "Target player puts the bottom card of their library into their graveyard. If it's a creature card, you create ..."
	if _m("^the bottom card of target player's library is put into their graveyard$", s) != null:
		var who := r._add_target("PLAYER", {})
		return who >= 0 and _add(r, "BOTTOM_BINNED", {"who": "TARGET_%d" % who, "tally": "bottomed"})
	m = _m("^if it's an? (.+?) card, you (.+)$", s)
	if m != null and _is_last(r, "BOTTOM_BINNED"):
		var such := _cards(r, m.get_string(1))
		return not such.is_empty() and _said(r, m.get_string(2), {"done": {"expr": "TALLY", "key": "bottomed", "query": such}, "min": 1})
	## "Exile cards from the top of your library until you exile a nonland permanent card. Put that card onto the battlefield or into your hand."
	if _m("^put that card onto the battlefield or into your hand$", s) != null and _is_last(r, "EXILE_UNTIL"):
		return _add(r, "MAY", {"link": "to_field", "prompt": "Put it onto the battlefield? (If not, it goes to your hand.)", "people_only": true}) \
			and _add(r, "EXILED_REST", {"cards": "IT", "to": "HAND", "if_not_link": "to_field"}) and _add(r, "EXILED_REST", {"cards": "IT", "to": "BATTLEFIELD", "if_link": "to_field"})
	## "put them into their owner's graveyard, then ~ deals that much damage to each opponent"
	if _m("^~ deals damage to each opponent, one for each card put there$", s) != null and _is_last(r, "EXILED_REST") and str(_last(r, "EXILED_REST").get("to", "")) == "GRAVEYARD":
		_last(r, "EXILED_REST")["tally"] = "emptied"
		return _add(r, "DEAL_DAMAGE", {"n": {"expr": "TALLY", "key": "emptied", "query": {}}, "who": "EACH_OPPONENT"})
	## "return each other card exiled with ~ to its owner's hand", "return all other permanent cards exiled with ~ to the battlefield under their
	## owners' control"
	if _m("^return each other card exiled with ~ to its owner's hand$", s) != null:
		return _add(r, "REST_BACK", {"to": "HAND"})
	if _m("^(?:then )?return all other permanent cards exiled with ~ to the battlefield under their owners' control$", s) != null:
		return _add(r, "REST_BACK", {"to": "BATTLEFIELD", "filter": {"permanent": true}})
	## "Create two ... tokens for each card of the chosen type revealed this way."
	m = _m("^(create .+?) for each card of the chosen type revealed this way$", s)
	if m != null and r._effects.any(func(f: Dictionary) -> bool: return str(f["kind"]) == "CHOOSE_KIND"):
		var made := r._effects.size()
		if not r._clause(m.get_string(1)) or r._effects.size() != made + 1 or str(r._effects[made]["kind"]) != "CREATE_TOKEN" or not r._effects[made]["params"].get("count", 1) is int:
			return false
		r._effects[made]["params"]["count"] = {"expr": "HAND_OF_KIND", "mult": int(r._effects[made]["params"].get("count", 1))}
		return true
	## "exile the top X cards of your library, where X is their total power"
	if _m("^exile the top x cards of your library, where x is their total power$", s) != null and r._event_on == "ATTACKS":
		return _add(r, "EXILE_TOP", {"n": {"expr": "THEIR_POWER"}, "link": true})
	## "manifest the top card of that player's library"
	if _m("^manifest the top card of that player's library$", s) != null and r._that_player_who() != "":
		return _add(r, "MANIFEST", {"whose": r._that_player_who()})
	return false


# Permanents that move or change hands
static func _swaps(r: OracleIr, s: String) -> bool:
	## "When you do, that creature fights up to one target creature you don't control." (that creature: the one the sentence before was about)
	var m := _m("^when you do, that creature fights (up to one )?target creature you don't control$", s)
	if m != null and _it(r) >= 0:
		var foe := {"id": 0, "kind": "PERMANENT", "count": 1, "query": {"type": "creature", "controller": "OPPONENT"}}
		if m.get_string(1) != "":
			foe["optional"] = true
		return _add(r, "REFLEXIVE", {"ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [foe], "restrictions": [], "text": s,
			"effects": [{"kind": "FIGHT", "params": {"a": "OUTER_%d" % _it(r), "b": 0}}]}})
	## "Tap all untapped creatures that share a creature type with it or untap all tapped creatures that share a creature type with it."
	if _m("^tap all untapped creatures that share a creature type with it or untap all tapped creatures that share a creature type with it$", s) != null and r._event_on != "":
		return _add(r, "KIN_TURN", {})
	## "(whenever another permanent becomes the target ...) return that permanent to its owner's hand"
	if _m("^return that permanent to its owner's hand$", s) != null and r._event_on in ["EV_TARGET", "OTHER_BECOMES_TARGET"]:
		return _add(r, "MOVE_ZONE", {"trigger_object": true, "to": "HAND"})
	## "return another permanent you control that shares a permanent type with it to its owner's hand"
	if _m("^you may return another permanent you control that shares a permanent type with it to its owner's hand$", s) != null and r._event_on != "":
		return _add(r, "LIKE_BACK", {})
	m = _m("^return target creature to its owner's hand if that creature's power is less than or equal to (the number of .+)$", s)
	if m != null:
		var most: Variant = r._amount_phrase(m.get_string(1))
		var up := _aim(r, "target creature")
		if not (most is Dictionary) or up < 0:
			return false
		## (a difference is never less than 0: nothing is left of its power)
		return _add(r, "MOVE_ZONE", {"target": up, "to": "HAND"}) and _when(r, r._effects.size() - 1, {"done": {"expr": "MINUS", "of": [{"expr": "TARGET_POWER", "target": up}, most]}, "min": 0, "max": 0})
	m = _m("^return to their owners' hands all creatures your opponents control with toughness less than the exploited creature's toughness$", s)
	if m != null and r._event_on == "EXPLOITS":
		return _add(r, "MOVE_ALL", {"to": "HAND", "query": {"type": "creature", "controller": "OPPONENT", "limits": {"toughness_max": {"expr": "EATEN_TOUGHNESS", "add": -1}}}})
	## "exile up to one target Equipment attached to that creature"
	m = _m("^(exile|destroy) (up to one )?target (equipment|aura) attached to that creature$", s)
	if m != null and _it(r) >= 0:
		var worn := r._add_target("PERMANENT", {"subtype": m.get_string(3).capitalize()})
		r._targets[worn]["relation"] = "WORN_BY_TARGET"
		if m.get_string(2) != "":
			r._targets[worn]["optional"] = true
		return _add(r, "MOVE_ZONE", {"target": worn, "to": "EXILE"}) if m.get_string(1).to_lower() == "exile" else _add(r, "DESTROY", {"target": worn})
	## "tap all lands that player controls that could produce any type of mana that land could produce"
	if _m("^tap all lands that player controls that could produce any type of mana that land could produce$", s) != null and r._event_on != "":
		return _add(r, "WEB_TAP", {})
	## "Return ~ and up to one other target creature card from your graveyard to the battlefield."
	m = _m("^return ~ and (up to one )?other target (.+?) card from your graveyard to the battlefield$", s)
	if m != null and r._targets.is_empty():
		var card := _cards(r, m.get_string(2))
		if card.is_empty():
			return false
		var slot := r._add_target("CARD_IN_ZONE", card.merged({"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER", "other": true}))
		if m.get_string(1) != "":
			r._targets[slot]["optional"] = true
		return _add(r, "RETURN_SELF_FROM_GY", {"to": "BATTLEFIELD"}) and _add(r, "GRAVE_CARD_MOVE", {"target": slot, "to": "BATTLEFIELD"})
	## "put target creature card from an opponent's graveyard onto the battlefield under your control tapped and attacking"
	m = _m("^put (target .+? card from an opponent's graveyard) onto the battlefield under your control tapped and attacking$", s)
	if m != null:
		return _said(r, "put %s onto the battlefield tapped under your control" % m.get_string(1)) and _add(r, "JOIN_ATTACK", {})
	## "Return ~ to the battlefield under its owner's control when that token dies."
	if _m("^return ~ to the battlefield under its owner's control when that token dies$", s) != null and not _last(r, "CREATE_TOKEN").is_empty():
		return _add(r, "BACK_WITH_TOKEN", {})

	## "Exile those tokens when ~ leaves the battlefield."
	if _m("^exile (?:those tokens|that token) when ~ leaves the battlefield$", s) != null and not _last(r, "CREATE_TOKEN").is_empty():
		return _add(r, "GONE_WITH_ME", {})
	## "you may suspect one of the other creatures. If you do, ~ is no longer suspected."
	if _m("^you may suspect one of the other creatures instead of ~$", s) != null and r._event_on != "":
		return _add(r, "SHIFT_BLAME", {})
	## "choose up to one target creature or planeswalker spell. Its owner puts it on their choice of the top or bottom of their library."
	m = _m("^choose up to one (target .+ spell)$", s)
	if m != null and _m("Its owner puts it on their choice of the top or bottom of their library", r._ability_text) != null and r._targets.is_empty():
		var chosen: Variant = r._target(m.get_string(1))
		if int(chosen) < 0:
			return false
		r._targets[int(chosen)]["optional"] = true
		return true
	if _m("^its owner puts it on their choice of the top or bottom of their library$", s) != null and r._targets.size() == 1 and str(r._targets[0]["kind"]) == "SPELL_ON_STACK":
		return _add(r, "OWNER_TUCKS", {"target": 0})
	## "You may cast target creature card in a graveyard this turn. When you cast it this turn, ~ gains all activated abilities of that card until
	## end of turn."
	if _m("^you may cast target creature card in a graveyard this turn$", s) != null:
		var lies := r._add_target("CARD_IN_ZONE", {"zone": "GRAVEYARD", "type": "creature"})
		return lies >= 0 and _add(r, "PERMIT", {"cards": "TARGET_%d" % lies, "until": "TURN", "cast_only": true})
	if _m("^as you do, ~ gains all activated abilities of that card until end of turn$", s) != null and _is_last(r, "PERMIT"):
		_last(r, "PERMIT")["then"] = {"ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "restrictions": [], "text": s, "effects": [{"kind": "TAKE_ACTS", "params": {}}]}}
		return true
	## "Destroy any number of target planeswalkers. Choose a planeswalker you control. Put two loyalty counters on it for each planeswalker
	## destroyed this way."
	m = _m("^choose an? (.+? you control)$", s)
	if m != null and _m("Put \\w+ \\w+ counters on it for each", r._ability_text) != null:
		var one_of := _things(r, m.get_string(1))
		if one_of.is_empty():
			return false
		var at := r._add_target("PERMANENT", one_of)
		(r._targets[at] as Dictionary).merge({"chosen": true, "optional": true})
		return _add(r, "PICK_OBJECT", {"slot": at, "query": one_of, "who": "CONTROLLER"})
	## "return it to the battlefield with one fewer revival counter on it at the beginning of the next end step"
	m = _m("^return it to the battlefield with one fewer (\\w+) counter on it at the beginning of the next end step$", s)
	if m != null and r._event_on == "DIES":
		return _add(r, "LATER", {"step": "END", "whose": "ANY", "ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "restrictions": [], "text": s,
			"effects": [{"kind": "ONE_LIFE_LESS", "params": {"name": m.get_string(1)}}]}})
	## "exile ~ and you may cast it this turn"
	if _m("^exile ~ and you may cast it this turn$", s) != null:
		return _said(r, "exile ~") and _add(r, "PERMIT", {"cards": "SELF_NOW", "until": "TURN", "cast_only": true})
	## "This turn, when target creature you control attacks and isn't blocked, it assigns no combat damage this turn and you put a cube counter on ~."
	m = _m("^this turn, when target creature you control attacks and isn't blocked, it assigns no combat damage this turn and you put an? (\\w+) counter on ~$", s)
	if m != null:
		var by := _aim(r, "target creature you control")
		return by >= 0 and _add(r, "PUMP", {"target": by, "power": 0, "toughness": 0, "keywords": [], "watch": true, "duration": "END_OF_TURN",
			"grant_text": "When ~ attacks and isn't blocked, ~ assigns no combat damage this turn. Put a %s counter on @. This ability triggers only once." % m.get_string(1)})
	m = _m("^put an? (\\w+) counter on @(\\d*)$", s)
	if m != null:
		return _add(r, "PUT_COUNTER", {"each": {"ids": [int(m.get_string(2))]}, "name": m.get_string(1), "n": 1})
	## "Two of three target creature cards from your graveyard at random return, the other goes under your library."
	if _m("^two of three target creature cards from your graveyard at random return, the other goes under your library$", s) != null and r._targets.is_empty():
		if not r._clause("return three target creature cards from your graveyard to the battlefield") or r._targets.size() != 3:
			return false
		r._effects.clear()
		return _add(r, "RANDOM_BACK", {"n": 2})
	## "Choose target nonlegendary creature. The next time one or more creatures or planeswalkers enter this turn, they enter as copies of the
	## chosen creature."
	if _m("^the next time one or more creatures or planeswalkers enter this turn, they enter as copies of the chosen creature$", s) != null:
		return r._last_slot(range(r._targets.size()), ["PERMANENT"]) >= 0 and _add(r, "MIRROR_NEXT", {"target": r._last_slot(range(r._targets.size()), ["PERMANENT"])})
	m = _m("^choose (target .+)$", s)
	if m != null and _m("they enter as copies of the chosen creature", r._ability_text) != null:
		return _aim(r, m.get_string(1)) >= 0
	if _m("^until end of turn, if one or more creatures would enter from exile or after being cast from exile, their owners shuffle them into their libraries instead$", s) != null:
		return _add(r, "NO_BLINK", {})
	## "If you both own and control ~ and a creature named Hanweir Garrison, exile them, then meld them into Hanweir, the Writhing Township."
	m = _m("^if you both own and control ~ and an? (creature|artifact|land) named (.+?), exile them, then meld them into (.+)$", s)
	if m != null and r._event_on == "":
		return _add(r, "MELD", {"partner": m.get_string(2), "into": m.get_string(3).replace("~", OracleIr.own_name.get_slice(",", 0)),
			"if_cond": {"every": [{"self_is": {"controller": "SOURCE_CONTROLLER", "owner": "SOURCE_CONTROLLER"}},
				{"controls": {"name": m.get_string(2).to_lower(), "type": m.get_string(1).to_lower(), "controller": "SOURCE_CONTROLLER", "owner": "SOURCE_CONTROLLER"}, "min": 1}]}})
	return false


# Mana, tokens, new shapes
static func _makes(r: OracleIr, s: String) -> bool:
	## "(whenever ~ or equipped creature attacks) add an amount of {G} equal to its power"
	var m := _m("^add an amount of \\{([wubrgc])\\} equal to its power$", s)
	if m != null and r._event_on == "ATTACKS":
		return _add(r, "ADD_MANA", {"mana": "{%s}" % m.get_string(1).to_upper(), "times": {"expr": "TRIGGER_POWER"}})
	## "choose any number of artifact tokens and/or creature tokens you control with different names. For each of them, create a token that's a copy
	## of it."
	m = _m("^choose any number of ([a-z]+) tokens and/or ([a-z]+) tokens you control with different names$", s)
	if m != null and _m("For each of them, create a token that's a copy of it", r._ability_text) != null:
		return _add(r, "TWIN_EACH", {"query": {"token": true, "controller": "SOURCE_CONTROLLER", "type_any": [m.get_string(1).to_lower(), m.get_string(2).to_lower()]}})
	if _m("^for each of them, create a token that's a copy of it$", s) != null and _is_last(r, "TWIN_EACH"):
		return true
	## "Until end of turn, ~ becomes a Construct artifact creature with "~'s power and toughness are each equal to ..."", "~ becomes a Bear creature
	## in addition to its other types and gains "...""
	m = _m("^(until end of turn, )?~ becomes an? ([a-z]+) (artifact )?creature (?:with|(in addition to its other types) and gains) \"(~'s power and toughness are each equal to .+?)\\.?\"$", s)
	if m != null and SubtypeDb.is_creature_type(m.get_string(2)):
		var shape := {"self": true, "duration": "END_OF_TURN" if m.get_string(1) != "" else "PERMANENT", "subtypes": [SubtypeDb.canonical(m.get_string(2))], "grant_text": m.get_string(5) + ".", "keywords": []}
		if m.get_string(3) != "":
			shape["add_types"] = ["Artifact"]
		if m.get_string(4) != "":
			shape["keep_creature_types"] = true
		return _reads(m.get_string(5) + ".") and _add(r, "BECOME_CREATURE", shape)
	## "it becomes an Illusion creature with power and toughness each equal to that spell's mana value"
	m = _m("^(?:it|~) becomes an? ([a-z]+) creature with power and toughness each equal to that spell's mana value$", s)
	if m != null and r._spell_trigger and SubtypeDb.is_creature_type(m.get_string(1)):
		return _add(r, "BECOME_CREATURE", {"self": true, "power": {"expr": "SPELL_MV"}, "toughness": {"expr": "SPELL_MV"}, "subtypes": [SubtypeDb.canonical(m.get_string(1))], "only_creature": true, "keywords": [], "duration": "PERMANENT"})
	## "Target creature becomes a Treasure artifact with "{T}, Sacrifice ~: Add one mana of any color" and loses all other card types and abilities."
	m = _m("^target creature becomes a treasure artifact with \"(\\{T\\}, sacrifice ~: add one mana of any color)\\.?\" and loses all other card types and abilities$", s)
	if m != null:
		var gold := _aim(r, "target creature")
		return gold >= 0 and _add(r, "PUMP", {"target": gold, "power": 0, "toughness": 0, "keywords": [], "lose_all": true, "grant_text": m.get_string(1) + ".", "duration": "PERMANENT",
			"change": {"card_set": ["Artifact"], "subtype_set": ["Treasure"]}})
	## "If you draw one or more cards this way, discard two cards.", "you may draw a card for each other creature you control that shares a creature
	## type with it. If you do, discard a card."
	m = _m("^if you draw one or more cards this way, (discard .+)$", s)
	if m != null and not _last(r, "DRAW").is_empty():
		_last(r, "DRAW")["did_link"] = "drew_some"
		var at := r._effects.size()
		if not r._clause(m.get_string(1)):
			return false
		for fx in r._effects.slice(at):
			fx["params"]["if_link"] = "drew_some"
		return true
	## "at each opponent's first spell of the game, counter that spell unless that player pays {1}"
	m = _m("^at each opponent's first spell of the game, (.+)$", s)
	if m != null:
		var text := "Whenever an opponent casts their first spell of the game, %s." % m.get_string(1)
		return _reads(text) and _add(r, "WATCH", {"text": text, "until": "EVER"})
	## "Then each opponent may copy ~ and may choose new targets for the copy."
	if _m("^(?:then )?each opponent may copy ~ and may choose new targets for the copy$", s) != null and r._is_spell:
		return _add(r, "COPY_ENTRY", {"of": "SELF", "by": "EACH_OPPONENT", "may": true})
	## "you may copy the spell countered this way" ("You may choose new targets for the copy.": it always asks)
	if _m("^(?:you may )?copy the spell countered this way$", s) != null and _last(r, "COUNTER_SPELL").has("target"):
		var stopped := int(_last(r, "COUNTER_SPELL")["target"])
		return _add(r, "MAY", {"link": "copy_it", "prompt": "Copy the countered spell?", "people_only": true}) and _add(r, "COPY_COUNTERED", {"target": stopped, "if_link": "copy_it"})
	if _m("^you may choose new targets for the copy$", s) != null and _is_last(r, "COPY_COUNTERED"):
		return true
	## "Spells you control can't be countered by blue or black spells this turn."
	if _m("^spells you control can't be countered by blue or black spells this turn$", s) != null:
		return _add(r, "UNCOUNTERABLE", {"by": {"any": [{"color": "U"}, {"color": "B"}]}})
	if _m("^creatures you control can't be the targets of blue or black spells this turn$", s) != null:
		return _reads("Creatures you control can't be the targets of blue or black spells.") and _add(r, "WATCH", {"text": "Creatures you control can't be the targets of blue or black spells.", "until": "END_OF_TURN"})
	## "~ deals X damage to any target. If ~ would deal damage to a creature, that damage can't be prevented or dealt instead to another permanent
	## or player."
	if _m("^if ~ would deal damage to a creature, that damage can't be prevented or dealt instead to another permanent or player$", s) != null and _last(r, "DEAL_DAMAGE").has("target"):
		r._effects[-1] = {"kind": "BURST", "params": {"n": _last(r, "DEAL_DAMAGE")["n"], "target": _last(r, "DEAL_DAMAGE")["target"]}}
		return true
	## "If you sacrificed an Angel this way, create a number of Blood tokens equal to its toughness instead."
	m = _m("^if you sacrificed an? ([a-z]+) this way, create a number of ([a-z]+) tokens equal to its toughness instead$", s)
	if m != null and not _last(r, "CREATE_TOKEN").is_empty():
		var had := r._condition("you sacrificed an %s this way" % m.get_string(1).to_lower())
		if had.is_empty():
			return false
		var at := r._effects.size() - 1
		var more: Dictionary = (r._effects[at] as Dictionary).duplicate(true)
		more["params"]["count"] = {"expr": "SACRIFICED_TOUGHNESS"}
		OracleIr.LateWords._when(r._effects[at], {"not": had})
		OracleIr.LateWords._when(more, had)
		r._effects.append(more)
		return true
	## "draw a card if you control that creature. If you don't control it, its controller loses 1 life."
	m = _m("^(.+) if you control that creature$", s)
	if m != null and r._event_on != "":
		return _said(r, m.get_string(1), ITS_YOURS)
	m = _m("^if you don't control it, (.+)$", s)
	if m != null and r._event_on != "":
		return _said(r, m.get_string(1), NOT_YOURS)
	## "counter it if a card with the same name is in a graveyard or a nontoken permanent with the same name is on the battlefield"
	if _m("^counter it if a card with the same name is in a graveyard or a nontoken permanent with the same name is on the battlefield$", s) != null and r._spell_trigger:
		return _said(r, "counter that spell", {"amount": {"expr": "NAMESAKES"}, "n_min": 1})
	return false


## Whether that text is a whole ability the reader knows.
static func _reads(text: String) -> bool:
	var got := _plain(CardDefinition.new(), text)
	return got.size() == 1


# --- More headers, conditions and lines --------------------------------------------------------------------------------------------

static func _header_more(r: OracleIr, s: String) -> Dictionary:
	if not _first_game(r, s).is_empty():
		return _first_game(r, s)
	if _m("^~ enters from anywhere other than a graveyard or exile$", s) != null:
		return {"on": "ENTERS_BATTLEFIELD", "not_entered_from": ["GRAVEYARD", "EXILE"]}
	var m := _m("^(.+ casts? an? .*spell) with mana value equal to ~'s power$", s)
	if m != null:
		return _spell(r, m.get_string(1), "mv_now", {"expr": "SELF_POWER"})
	m = _m("^(.+ casts? a .*spell) that shares a creature type with ~$", s)
	if m != null:
		var kin := r._header(m.get_string(1))
		if str(kin.get("on", "")) == "SPELL_CAST":
			kin["only_when"] = {"spell_kin": true}
			return kin
		return {}
	m = _m("^(you cast a creature spell) that doesn't share a creature type with a creature you control or a creature card in your graveyard$", s)
	if m != null:
		var alone := r._header(m.get_string(1))
		alone["only_when"] = {"spell_alone": true}
		return alone
	if _m("^a creature an opponent controls with the greatest power among creatures that player controls dies$", s) != null:
		return {"on": "DIES", "scope": "ANY", "filter": {"type": "creature", "controller": "OPPONENT"}, "only_when": {"was_biggest": true}}
	if _m("^~ or equipped creature attacks$", s) != null:
		return {"on": "ATTACKS", "scope": "ANY", "filter": {"any": [{"self": true}, {"is_host": true}]}}
	if _m("^the final chapter ability of a saga you control resolves$", s) != null:
		return {"on": "FINAL_RESOLVED", "scope": "ANY"}
	m = _m("^a creature has (\\w+) or more (\\w+) counters on it$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"on": "EV_COUNTERS", "name": m.get_string(2).to_lower(), "scope": "ANY", "filter": {"type": "creature", "counters_min": {"name": m.get_string(2).to_lower(), "n": OracleIr._num(m.get_string(1))}}}
	if _m("^a creature attacking one of your opponents becomes blocked by two or more creatures$", s) != null:
		return {"on": "BECOMES_BLOCKED", "scope": "ANY", "filter": {"type": "creature"}, "only_when": {"blockers": 2, "at_foe": true}}
	m = _m("^a spell or ability an opponent controls (destroys|causes) an? (.+?)(?: you control| to be put into your graveyard from the battlefield)$", s)
	if m != null:
		var hit := _things(r, m.get_string(2) + (" permanent you control" if _m("^noncreature$", m.get_string(2)) != null else " you control")) if m.get_string(1).to_lower() == "destroys" else _things(r, m.get_string(2))
		if hit.is_empty():
			return {}
		hit.erase("controller")
		return {"on": "DIES", "scope": "ANY", "filter": hit.merged({"controller": "SOURCE_CONTROLLER"} if m.get_string(1).to_lower() == "destroys" else {"owner": "SOURCE_CONTROLLER"}),
			"only_when": {"foe_did": "destroyed" if m.get_string(1).to_lower() == "destroys" else "moved"}}
	return {}


## "an opponent casts their first spell of the game" (it's on the opponent's own count: PlayerState.cast_this_game)
static func _first_game(r: OracleIr, s: String) -> Dictionary:
	return _spell(r, "an opponent casts a spell", "first_game", true) if _m("^an opponent casts their first spell of the game$", s) != null else {}


## The same effects about somebody else.
static func _about(v: Variant, from: String, to: String) -> Variant:
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _about(v[k], from, to)
		return d
	if v is Array:
		return (v as Array).map(func(x: Variant) -> Variant: return _about(x, from, to))
	return to if v is String and str(v) == from else v


static func _spell(r: OracleIr, head: String, key: String, value: Variant) -> Dictionary:
	var bare := r._header(head)
	if str(bare.get("on", "")) != "SPELL_CAST" or not bare.get("filter") is Dictionary:
		return {}
	bare["filter"][key] = value
	return bare


static func _condition_more(r: OracleIr, t: String) -> Dictionary:
	if _m("^it's on the battlefield$", t) != null:
		return {"self_zone": ["BATTLEFIELD"]}
	var m := _m("^the (\\{.+\\}) cost wasn't paid$", t)
	if m != null:
		var paid := r._condition("the %s cost was paid" % m.get_string(1))
		return {"not": paid} if not paid.is_empty() else {}
	m = _m("^there are (\\w+) or more basic land types among lands that player controls$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"as_player": {"who": "TRIGGER_PLAYER", "cond": {"amount": {"expr": "DOMAIN"}, "n_min": OracleIr._num(m.get_string(1))}}}
	if t in ["your life total is 0 or less"]:
		return {"amount": {"expr": "LIFE"}, "n_max": 0}
	m = _m("^the exploited creature had power (\\d+) or greater$", t)
	if m != null:
		return {"amount": {"expr": "EATEN_POWER"}, "n_min": int(m.get_string(1))}
	if _m("^that creature was cast for its warp cost$", t) != null and _it(r) >= 0:
		return {"amount": {"expr": "CAST_AS", "target": _it(r), "mode": "warped"}, "n_min": 1}
	m = _m("^you put (\\w+) or more (\\S+) counters on creatures this way$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"done": {"expr": "PLACED_HERE"}, "min": OracleIr._num(m.get_string(1))}
	if t in ["you had no cards in hand at the beginning of this turn", "you had a card in hand"]:
		return {"amount": {"expr": "HAND_AT_TURN_START"}, "n_max": 0} if t.contains("no cards") else {"amount": {"expr": "HAND_AT_TURN_START"}, "n_min": 1}
	if _m("^at least one creature is blocking ~$", t) != null:
		return {"controls": {"type": "creature", "in_combat_with_self": "BLOCKING", "controller": "ANY"}, "min": 1}
	return {}


static func _count_more(_r: OracleIr, p: String) -> Variant:
	if _m("^\\+1/\\+1 counters? you've put on creatures under your control this turn$", p) != null:
		return {"expr": "COUNTERS_PUT_TURN", "name": "+1/+1"}
	if _m("^cards put into their graveyard from anywhere this turn$", p) != null:
		return {"expr": "BINNED_TURN"}
	if _m("^other creature you control that shares a creature type with (?:it|~)$", p) != null:
		return {"expr": "KINFOLK"}
	return null


static func _amount_more(r: OracleIr, p: String) -> Variant:
	if _m("^that saga's mana value$", p) != null and r._event_on in ["FINAL_RESOLVED", "FINAL_CHAPTER"]:
		return {"expr": "EVENT_MV"}
	if _m("^the number of cards put into their graveyard from anywhere this turn$", p) != null:
		return {"expr": "BINNED_TURN"}
	return null


static func _line_more(def: CardDefinition, t: String) -> Array:
	## "As ~ enters, flip a coin. If the coin comes up heads, ~ enters as a 5/2 creature with haste. If it comes up tails, ~ enters as a 2/5 creature
	## with defender."
	var m := _m("^as ~ enters, flip a coin\\. if the coin comes up heads, ~ enters as a (\\d+)/(\\d+) creature with ([a-z ]+)\\. if it comes up tails, ~ enters as a (\\d+)/(\\d+) creature with ([a-z ]+)\\.?$", t)
	if m != null:
		return [_as_enters([{"kind": "COIN_SHAPE", "params": {"heads": {"pt": [int(m.get_string(1)), int(m.get_string(2))], "keywords": [m.get_string(3).capitalize()]},
			"tails": {"pt": [int(m.get_string(4)), int(m.get_string(5))], "keywords": [m.get_string(6).capitalize()]}}}])]
	## "As ~ enters, you may reveal any number of other artifact cards from your hand. ~ enters with a +1/+1 counter on it for each card revealed
	## this way."
	m = _m("^as ~ enters, you may reveal any number of (?:other )?(.+?) cards from your hand\\. ~ enters with an? (\\S+) counter on it for each card revealed this way\\.?$", t)
	if m != null:
		var kind := _cards(OracleIr.new(), m.get_string(1))
		return [] if kind.is_empty() else [_as_enters([{"kind": "SHOW_FROM_HAND", "params": {"filter": kind, "key": "hand_shown"}},
			{"kind": "PUT_COUNTER", "params": {"self": true, "name": m.get_string(2), "n": {"expr": "TALLY", "key": "hand_shown", "query": {}}}}])]
	## "Each other creature you control enters with a number of additional +1/+1 counters on it equal to ~'s power and as a Mutant in addition to its
	## other types."
	m = _m("^each (.+? you control) (enters with .+?) and as an? ([a-z]+) in addition to its other types\\.?$", t)
	if m != null and SubtypeDb.is_creature_type(m.get_string(3)):
		var who := _things(OracleIr.new(), m.get_string(1))
		var more := _plain(def, "Each %s %s." % [m.get_string(1), m.get_string(2)])
		if who.is_empty() or more.is_empty():
			return []
		return more + [OracleIr._st({"scope": "NONE", "enters_as": {"query": who, "card_add": [], "creature_add": [SubtypeDb.canonical(m.get_string(3))]}})]
	## "Each creature you control has vigilance if it's white, hexproof if it's blue, ..., and trample if it's green."
	m = _m("^each creature you control has ((?:[a-z ]+ if it's (?:white|blue|black|red|green),? ?(?:and )?)+)\\.?$", t)
	if m != null:
		var out: Array = []
		for part in RegEx.create_from_string("(?i)([a-z ]+?) if it's (white|blue|black|red|green)").search_all(m.get_string(1)):
			var kw := part.get_string(1).strip_edges().trim_prefix("and ")
			var one := _plain(def, "%s creatures you control have %s." % [part.get_string(2).capitalize(), kw])
			if one.is_empty():
				return []
			out.append_array(one)
		return out
	## "As long as an opponent controls a creature with flying not named ~, ~ has flying. The same is true for first strike, trample, and protection
	## from any color."
	m = _m("^as long as an opponent controls a creature with ([a-z ]+) not named ~, ~ has \\1\\. the same is true for (.+)\\.?$", t)
	if m != null:
		var words: Array = [m.get_string(1)]
		for w in m.get_string(2).trim_suffix(".").replace(", and ", ", ").replace(" and ", ", ").split(", ", false):
			words.append_array(["protection from white", "protection from blue", "protection from black", "protection from red", "protection from green"] if str(w) == "protection from any color" else [w])
		var all: Array = []
		for w in words:
			var ward := str(w).begins_with("protection from ")
			var one := _plain(def, "As long as an opponent controls a creature with %s, ~ has %s." % ["flying" if ward else w, "flying" if ward else w])
			if one.is_empty() or not one[0].get("static") is Dictionary or not (one[0]["static"] as Dictionary).has("condition"):
				return []
			if ward:
				one[0]["static"]["keywords"] = ["Protection from " + str(w).trim_prefix("protection from ")]
				one[0]["static"]["condition"]["controls"]["keyword"] = "Protection from " + str(w).trim_prefix("protection from ")
			if not _not_named(one[0]["static"]["condition"], def):
				return []
			all.append_array(one)
		return all
	## "Whenever enchanted creature or another modified creature you control dies, ..."
	m = _m("^whenever enchanted creature or another modified creature you control dies, (.+)$", t)
	if m != null:
		var host := _plain(def, "Whenever enchanted creature dies, " + m.get_string(1))
		var rest := _plain(def, "Whenever another modified creature you control dies, " + m.get_string(1))
		if host.is_empty() or rest.is_empty():
			return []
		rest[0]["trigger"]["filter"]["not_host"] = true
		return host + rest
	## "If a creature dying causes a triggered ability of ~ or an emblem you own to trigger, that ability triggers an additional time."
	if _m("^if a creature dying causes a triggered ability of ~ or an emblem you own to trigger, that ability triggers an additional time\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "extra_trigger": {"on": ["DIES", "DIES_OR_EXILED", "LEAVES"], "subject": {"type": "creature"}, "maker": "SELF_OR_EMBLEM"}})]
	## "During your turn, as long as you haven't activated an exhaust ability this turn, you may activate exhaust abilities as though they haven't been
	## activated."
	if _m("^during your turn, as long as you haven't activated an exhaust ability this turn, you may activate exhaust abilities as though they haven't been activated\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "exhaust_again": true})]
	## "If you would draw a card, reveal the top card of your library instead. If it's a creature card, put it into your graveyard. Otherwise, draw
	## a card."
	m = _m("^if you would draw a card, reveal the top card of your library instead\\. if it's an? ([a-z]+) card, put it into your graveyard\\. otherwise, draw a card\\.?$", t)
	if m != null:
		var falls := _cards(OracleIr.new(), m.get_string(1))
		return [] if falls.is_empty() else [OracleIr._st({"scope": "NONE", "draw_rule": {"who": "YOU", "do": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [],
			"restrictions": [], "effects": [{"kind": "RENEWAL", "params": {"filter": falls}}]}}})]
	## "~ attacks an opponent with the most life among your opponents each combat if able unless you control a creature named Silver Surfer, ..."
	m = _m("^~ attacks an opponent with the most life among your opponents each combat if able unless you control a creature named (.+?)\\.?$", t)
	if m != null:
		var fights := _plain(def, "As long as you don't control a creature named Herald, ~ attacks each combat if able.")
		if fights.size() != 1 or not fights[0].get("static") is Dictionary:
			return []
		fights[0]["static"]["condition"]["controls"]["name"] = m.get_string(1).to_lower()
		return fights
	## "You have no maximum hand size." (in quotes: something else has it)
	if _m("^you have no maximum hand size\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "hand_size": {"who": "YOU", "none": true}})]
	## "You may reveal ~ from your opening hand. If you do, at each opponent's first spell of the game, counter that spell unless ..."
	m = _m("^you may reveal ~ from your opening hand\\. if you do, at each opponent's first spell of the game, (.+?)\\.?$", t)
	if m != null:
		var text := "Whenever an opponent casts their first spell of the game, %s." % m.get_string(1)
		return [OracleIr._st({"scope": "NONE", "opening": {"step": "NOW", "whose": "ANY", "ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "restrictions": [],
			"effects": [{"kind": "WATCH", "params": {"text": text, "until": "EVER"}}]}}})] if _reads(text) else []
	if _m("^you may activate loyalty abilities of planeswalkers you control on any player's turn any time you could cast an instant\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "fast_acts": "LOYALTY"})]
	if _m("^if you would copy a spell one or more times, instead copy it that many times plus an additional time\\. you may choose new targets for the additional copy\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "copy_more": 1})]
	## "At the beginning of your upkeep, if ~ is in your graveyard with a creature card directly above it, ..."
	m = _m("^(at the beginning of .+?), if ~ is in your graveyard with a creature card directly above it, (.+)$", t)
	if m != null:
		var from_yard := _plain(def, "%s, if ~ is in your graveyard, %s" % [m.get_string(1), m.get_string(2)])
		if from_yard.is_empty() or not from_yard[0].get("trigger") is Dictionary or from_yard[0]["trigger"].has("condition") or str(from_yard[0]["trigger"].get("zone", "")) != "GRAVEYARD":
			return []
		from_yard[0]["trigger"]["condition"] = {"yard_above": {"type": "creature"}}
		from_yard[0]["trigger"]["intervening"] = true
		return from_yard
	## "At the beginning of your end step, you may tap two untapped creatures and/or Treasures you control. If you do, draw a card. ..."
	m = _m("^(.+?you may tap \\w+ untapped )(\\w+?)s and/or (\\w+?)s( you control\\. if you do, .+)$", t)
	if m != null:
		var both: Array = [m.get_string(2), m.get_string(3)].map(func(w: String) -> Dictionary: return _things(OracleIr.new(), w))
		var taps := _plain(def, m.get_string(1) + "artifacts" + m.get_string(4))
		if both.has({}) or not both.all(func(q: Dictionary) -> bool: return OracleIr.words_known(q)) or taps.is_empty():
			return []
		for tap_fx in taps[0]["effects"]:
			if str(tap_fx["kind"]) == "PAY_OPTIONAL" and tap_fx["params"].get("opt_cost") is Dictionary and str(tap_fx["params"]["opt_cost"].get("kind", "")) == "tap":
				tap_fx["params"]["opt_cost"]["query"] = {"any": both}
				return taps
		return []
	## "During each player's turn, that player may cast a spell from among the cards they don't own exiled with ~, and mana of any type can be
	## spent to cast it."
	if _m("^during each player's turn, that player may cast a spell from among the cards they don't own exiled with ~, and mana of any type can be spent to cast it\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "play_exiled_with": true, "cast_only": true, "each_turn": true, "not_own": true, "once": true, "any": true})]
	m = _m("^at the beginning of your upkeep, you may exile all cards from your hand face down\\. if you do, put all other cards you own exiled with ~ into your hand\\.?$", t)
	if m != null:
		return _plain(def, "At the beginning of your upkeep, you may trade your hand for the cards you own exiled with ~.")
	return []


static func _as_enters(effects: Array) -> Dictionary:
	return {"kind": "TRIGGERED", "costs": [], "targets": [], "restrictions": [], "trigger": {"on": "AS_ENTERS"}, "effects": effects}


## Adds "not named ~" to the query of a condition about what an opponent controls.
static func _not_named(cond: Variant, def: CardDefinition) -> bool:
	if not (cond is Dictionary):
		return false
	for key in cond:
		if cond[key] is Dictionary and (cond[key] as Dictionary).has("type"):
			cond[key]["none"] = (cond[key].get("none", []) as Array) + [{"name": def.name.to_lower()}]
			return true
		if cond[key] is Dictionary and _not_named(cond[key], def):
			return true
	return false
