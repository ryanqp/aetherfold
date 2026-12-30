extends RefCounted
## Oracle text whose next sentence is about what the one before it just did: the coin's other side, the card that comes back later, a card of each
## color pair or card type, tokens for what was exiled, damage counted before it was dealt. Asked by DuneWords after its own; what it writes is done
## by MireEffects (abilities/mire_effects.gd).
## No class_name: preload it (OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords.MireWords).
const LarkWords := preload("res://engine/cards/lark_words.gd")

## [text that shows it's there, what it's found by, the plainer words] (ExtraWords.said_plainly)
const TEXT_SAME := [
	["If it's a land card or a creature card with mana value less than or equal to the number of loyalty counters", "If it's a land card or a (creature card with mana value less than or equal to the number of loyalty counters on [^,]+), you may put that card onto the battlefield\\.",
		"If it's a land card, you may put that card onto the battlefield. If it's a $1, you may put that card onto the battlefield."],
	["cards from among the revealed cards into your hand instead of one", "You may put a creature card from among them into your hand\\. Put the rest into your graveyard\\.\\s*(?:Spell mastery — )?If there are two or more instant and/or sorcery cards in your graveyard, put up to two creature cards from among the revealed cards into your hand instead of one\\.",
		"If there are two or more instant and/or sorcery cards in your graveyard, you may put up to two creature cards from among them into your hand. Otherwise, you may put a creature card from among them into your hand. Put the rest into your graveyard."],
	["it gains trample if you control a Dwarf and hexproof if you control an Elf", "Until your next turn, it gains ([a-z ]+) if you control an? ([A-Z][a-z]+) and ([a-z ]+) if you control an? ([A-Z][a-z]+)\\.",
		"If you control a $2, it gains $1 until your next turn. If you control a $4, it gains $3 until your next turn."],
	["roll a six-sided die.\n1 — ", "(?m)^([1-6]) — ", "$1 | "],
	["Roll a six-sided die.\n1 | It ", "(?m)^([1-6] \\| (?:Put two -1/-1 counters on|~ deals 3 damage to|Destroy|Exile)) it\\b", "$1 that creature"],
	["Roll a six-sided die.\n1 | It ", "(?m)^([1-6] \\| )It ", "$1That creature "],
	["that creature's power is greater than ~'s power", "If that creature's power is greater than ~'s power, ", "If that creature has greater power than ~, "],
	["and a spell named Reach Through Mists this turn", "If you've cast a spell named ([A-Z][A-Za-z ]+?) and a spell named ([A-Z][A-Za-z ]+?) this turn, ", "If you've cast the spells $1 plus $2 this turn, "],
	["Put a land card from their graveyard onto the battlefield tapped under your control", "Put a land card from their graveyard onto", "Put a land card from that opponent's graveyard onto"],
	["then you choose a nonland card from it for each card discarded this way", "Target player reveals their hand, then you choose a nonland card from it for each card discarded this way\\. That player discards those cards\\.",
		"Target player reveals their hand and discards a nonland card you choose for each card discarded this way."],
	["target player reveals their hand, you choose a nonland card from it", "If \\{B\\} was spent to cast ~, target player reveals their hand, you choose a nonland card from it, then that player discards that card\\.",
		"If {B} was spent to cast ~, target player reveals their hand and discards a nonland card you choose."],
	["Exile enchanted creature and all Auras attached to it. At the beginning", "Exile enchanted creature and all Auras attached to it\\. At the beginning of the next end step, return that card to the battlefield under its owner's control\\. If you do, return the other cards exiled this way to the battlefield under their owners' control attached to that creature\\.",
		"Exile enchanted creature and all Auras attached to it until the next end step, when they return attached to it."],
	["Return it to the battlefield if it's an artifact creature card. Otherwise, return it", "Choose target (artifact) card in your graveyard\\. Return it to the battlefield if it's an artifact creature card\\. Otherwise, return it to the battlefield and it's (an? [^.]+ creature[^.]*)\\.",
		"Return target $1 card from your graveyard to the battlefield. If it isn't a creature, it becomes $2."],
	["except combat damage that would be dealt by enchanted creatures and enchantment creatures", "Prevent all combat damage that would be dealt this turn except combat damage that would be dealt by enchanted creatures and enchantment creatures\\.",
		"Prevent all combat damage that would be dealt this turn by nonenchantment creatures that aren't enchanted."],
	["When one or more cards are milled this way, exile target", "(When one or more cards are milled this way, exile target [^.]+)\\. Copy the exiled card\\. You may cast the copy without paying its mana cost\\.",
		"$1 and copy it, then you may cast the copy without paying its mana cost."],
	["with equal or lesser mana value than that spell from an opponent's graveyard", "with equal or lesser mana value than that spell from", "with mana value less than or equal to that spell's mana value from"],
	["If you win the flip, destroy target creature an opponent controls. If you lose the flip", "Flip a coin\\. If you win the flip, destroy target creature an opponent controls\\. If you lose the flip, destroy target creature you control unless you pay (\\{\\d+\\}) and repeat this process\\.",
		"Flip a coin for target creature an opponent controls and target creature you control, $1 to flip again."],
	["If you do, return that card to the battlefield under its owner's control with three", "You may sacrifice an? ([a-z ]+)\\. If you do, return that card to the battlefield under its owner's control with (\\w+) (\\S+) counters on it",
		"You may sacrifice a $1, then return that card to the battlefield under its owner's control with $2 $3 counters on it"],
	["When you do, return up to that many target", "(you may discard one or more land cards)\\. When you do, return up to that many", "$1. When you discard one or more land cards this way, return up to that many"],
	["put three refine counters on it. It gains", "exile (an instant or sorcery card) from your hand and put three refine counters on it\\. It gains \"[^\"]+\" and \"When the last refine counter is removed from ~, if it's exiled, you may cast it\\. It costs \\{(\\d+)\\} less to cast this way\\.\"",
		"exile $1 from your hand for three upkeeps, then you may cast it for {$2} less."],
	["If {B} was spent to cast ~, you choose a nonland card from it. If {B}", "target player reveals their hand\\. If \\{B\\} was spent to cast ~, you choose a nonland card from it\\. If \\{B\\} was spent to cast ~, that player discards that card\\.",
		"target player reveals their hand and discards a nonland card you choose."],
	["put it on the bottom of your library. When you do, draw a card", "put it on the bottom of your library\\. When you do, draw a card\\.", "put it on the bottom of your library and draw a card."],
	["look at defending player's hand. You may put", "look at defending player's hand\\. You may put an? (.+?) card from it onto the battlefield under your control tapped and attacking that player or a planeswalker they control\\.",
		"you may put a $1 card from defending player's hand onto the battlefield under your control tapped and attacking."],
	["For each color pair, choose a card that's exactly those colors", "For each color pair, choose a card that's exactly those colors from among them\\. Put the chosen cards into your hand and the rest on",
		"For each color pair, put a card that's exactly those colors from among them into your hand. Put the rest on"],
	["you discarded this way, then do the same for", "You may choose an? (.+?) card with mana value 1 you discarded this way, then do the same for \\1 cards with mana values 2 and 3\\. Return those cards to the battlefield\\.",
		"Return up to one $1 card with each of mana values 1, 2, and 3 you discarded this way to the battlefield."],
	["For each opponent, choose a creature that player controls. Create a token", "for each opponent, choose a creature that player controls\\. Create a token that's a copy of one of those creatures, except its power is equal to the total power of those creatures, its toughness is equal to the total toughness of those creatures, and it's a colorless (\\w+) creature\\.",
		"for each opponent, choose a creature that player controls and create a token that's a copy of one of them with their total power and toughness that's a colorless $1 creature."],
	["For each of those permanents, choose a different opponent", "For each of those permanents, choose a different opponent\\. Each opponent gains control of the permanent for which they were chosen\\.", "Each opponent gains control of a different one of those permanents."],
	["until a card with that name is revealed. If it is", "Target player reveals cards from the top of their library until a card with that name is revealed\\. If it is, [^.]+\\. Otherwise, the player shuffles\\.",
		"Target player digs for a card with that name, keeping it on top of their library and the rest in their graveyard."],
	["if it has three or more colored mana symbols in its mana cost", "look at the top card of your library\\. You may reveal that card if it has (\\w+) or more colored mana symbols in its mana cost\\. If you do, add (\\w+) mana in any combination of its colors and put it into your hand\\. If you don't reveal it, put it into your hand\\.",
		"look at the top card of your library and put it into your hand, revealing it for $2 mana of its colors if it has $1 or more colored mana symbols."],
	["Count the colors of the sacrificed creature, then search", "Count the colors of the sacrificed creature, then search your library for an? (.+?) card that's exactly that many colors plus one\\. Exile that card, then shuffle\\.",
		"Search your library for a $1 card with exactly one more color than the sacrificed creature, exile it, then shuffle."],
	["reveal cards from the top of your library until you reveal that many creature cards, put all", "reveal cards from the top of your library until you reveal that many (.+?) cards, put all \\1 cards revealed this way onto the battlefield, then shuffle the rest of the revealed cards into your library\\.",
		"dig up as many $1 cards from your library onto the battlefield."],

	["then it blocks an attacking creature of your choice", "Remove target blocking creature from combat\\. Creatures it was blocking that hadn't become blocked by another creature this combat become unblocked, then it blocks an attacking creature of your choice\\.",
		"Remove target blocking creature from combat, then it blocks an attacking creature of your choice, leaving creatures only it blocked unblocked."],
	["If any of those cards shares a card type with that spell, copy that spell", "each opponent reveals the top card of their library\\. If any of those cards shares a card type with that spell, copy that spell, you may choose new targets for the copy, and each opponent draws a card\\. Otherwise, you draw a card\\.",
		"each opponent reveals the top card of their library, looking for a card type of that spell. If any of those cards shares a card type with that spell, copy that spell. You may choose new targets for the copy. If any of those cards shares a card type with that spell, each opponent draws a card. If none of those cards shares a card type with that spell, you draw a card."],
	["additional charge counters on it if it's a Spacecraft, where X is", "It enters with X additional (\\S+) counters on it if it's a creature and X additional (\\S+) counters on it if it's a Spacecraft, where X is (the number of [^.]+)\\.",
		"If it's a creature, put X $1 counters on it, where X is $3. If it's a Spacecraft, put X $2 counters on it, where X is $3."],
	["it gets +2/+0 until end of turn if it's attacking one of your opponents. Otherwise, its controller loses", "Whenever enchanted creature attacks, it gets (\\S+) until end of turn if it's attacking one of your opponents\\. Otherwise, its controller loses (\\d+) life\\.",
		"Whenever enchanted creature attacks, it gets $1 until end of turn when it attacks your opponent, or else its controller loses $2 life."],
	["put all Dwarf and Vehicle cards from among them", "put all Dwarf and Vehicle cards", "put all Dwarf or Vehicle cards"],
	["exile it from your graveyard. If you do, create a token that's a copy of it", "exile it from your graveyard\\. If you do, create a token that's a copy of it",
		"exile it from your graveyard. If you do, create a token that's a copy of the discarded card"],
	["Until end of turn, Thopters you control have base power and toughness", "Until end of turn, (\\w+?)s? you control have base power and toughness X/X, where", "$1 creatures you control have base power and toughness X/X until end of turn, where"],
	["base power and toughness 3/1 and has flying for as long as it has a feather counter", "that creature has base power and toughness (\\d+/\\d+) and has flying for as long as it has a (\\w+) counter on it",
		"that creature has base power and toughness $1 and flying as long as it keeps its $2 counter"],
	["at the beginning of each player's upkeep, that player returns one of the exiled cards they own", "For as long as any of those cards remain exiled, at the beginning of each player's upkeep, that player returns one of the exiled cards they own to the battlefield\\.",
		"Each player's upkeep returns one of those cards."],
	["Put one of them into your hand. Then put the other cards exiled this way on the bottom", "Put one of them into your hand\\. Then put the other cards", "Put one of them into your hand. Put the other cards"],
	["you may exile ~. If you do, it gains \"Whenever a land you control enters", "you may exile ~\\. If you do, it gains \"Whenever a land you control enters, if ~ is exiled, you may put a voyage counter on it\\. If you don't, return ~ to the battlefield with X \\+1/\\+1 counters on it and draw X cards, where X is the number of voyage counters on it\\.\"",
		"you may exile ~ on a voyage.\nWhenever a land you control enters, if ~ is on a voyage, put another voyage counter on it or bring it home."],
	["and put a number of time counters on it equal to its mana value. It gains", "exile a card from your hand and put a number of time counters on it equal to its mana value\\. It gains \"When the last time counter is removed from [^\"]+\"",
		"exile a card from your hand until its time counters, as many as its mana value, run out."],
]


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


## The params of the last effect of that kind, {} when there is none.
static func _last_of(r: OracleIr, kind: String) -> Dictionary:
	for i in range(r._effects.size() - 1, -1, -1):
		if str(r._effects[i]["kind"]) == kind:
			return r._effects[i]["params"]
	return {}


static func _is_last(r: OracleIr, kind: String) -> bool:
	return not r._effects.is_empty() and str(r._effects[-1]["kind"]) == kind


static func _give(p: Dictionary, key: String, v: Variant) -> bool:
	p[key] = v
	return true


## Reads `s` as other sentences would be, then lets its effects carry `keys` too.
static func _with(r: OracleIr, s: String, keys: Dictionary) -> bool:
	return OracleIr.HemWords.NookWords.BrimWords.CrestWords._with(r, s, keys)


## The last effect only happens when `cond` doesn't hold, `other` when it does: asked once, before either.
static func _instead(r: OracleIr, key: String, cond: Dictionary, other: Dictionary) -> bool:
	return OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords._instead(r, key, cond, other)


static func sentence(r: OracleIr, s: String) -> bool:
	return _coins(r, s) or _returns(r, s) or _that_many(r, s) or _picks_by(r, s) or _tokens(r, s) or _digs(r, s) or _fights(r, s) or _hands(r, s) or LarkWords.sentence(r, s)


static func _hands(r: OracleIr, s: String) -> bool:
	## "Discard any number of cards. Target player reveals their hand, then you choose a nonland card from it for each card discarded this way. That
	## player discards those cards.", "target player reveals their hand, you choose a nonland card from it, then that player discards that card"
	var m := _m("^target player reveals their hand and discards an? (.+?) card you choose( for each card discarded this way)?$", s)
	if m != null:
		var kind := _cards(r, m.get_string(1))
		var n: Variant = 1
		if m.get_string(2) != "":
			if _last(r, "DO_SOME").is_empty():
				return false
			n = {"expr": "TALLY", "key": str(_last(r, "DO_SOME").get_or_add("tally", "some_%d" % r._effects.size()))}
		var who := r._add_target("PLAYER", {}) if not kind.is_empty() else -1
		return who >= 0 and _add(r, "SEARCH", {"whose": "TARGET_%d" % who, "zones": ["HAND"], "show": "REVEAL", "picks": [{"n": n, "filter": kind}], "to": "DISCARD"})
	## "... search that player's graveyard, hand, and library for any number of cards with the same name as the exiled card and exile them. Then
	## that player shuffles."
	if _m("^search that player's graveyard, hand, and library for any number of cards with the same name as (?:that|the exiled) card and exile them$", s) != null:
		var taken := _last(r, "DISCARD_CHOSEN")
		return bool(taken.get("exile", false)) and _add(r, "SEARCH", {"zones": ["GRAVEYARD", "HAND", "LIBRARY"], "whose": "TARGET_%d" % int(taken["target"]), "same_name": "EXILED", "picks": [{"filter": {}, "any": true}], "to": "EXILE"})
	if _m("^then that player shuffles$", s) != null and str(_last(r, "SEARCH").get("same_name", "")) == "EXILED":
		return true
	## "Put a land card from that opponent's graveyard onto the battlefield tapped under your control." (after they milled)
	m = _m("^put an? (.+?) card from that opponent's graveyard onto the battlefield( tapped)? under your control$", s)
	if m != null and str(_last(r, "MILL").get("who", "")).begins_with("TARGET_"):
		var like := _cards(r, m.get_string(1))
		return not like.is_empty() and _add(r, "TAKE_CARDS", {"pool": "YARD_OF:" + str(_last(r, "MILL")["who"]), "filter": like, "n": 1, "to": "BATTLEFIELD", "tapped": m.get_string(2) != ""})
	## (after "When you do," : the exiled card was the price)
	m = _m("^put an? (\\S+) counter on each creature you control other than ~ that shares a creature type with the exiled card$", s)
	if m != null and OracleIr.MoreWords.outer.any(func(f: Dictionary) -> bool: return str(f["kind"]) == "EXILE_FROM"):
		return _add(r, "PUT_COUNTER", {"each": {"type": "creature", "controller": "SOURCE_CONTROLLER", "other": true, "kin_of": "EXILED"}, "name": m.get_string(1), "n": 1})
	## Reweave
	m = _m("^if the player does, they reveal cards from the top of their library until they reveal an? (.+?) card that shares a card type with the sacrificed permanent, put that card onto the battlefield, then shuffle$", s)
	if m != null and _last(r, "SACRIFICE").has("target"):
		var its := _cards(r, m.get_string(1))
		var seat := "CONTROLLER_OF_TARGET_%d" % int(_last(r, "SACRIFICE")["target"])
		if its.is_empty():
			return false
		_give(_last(r, "SACRIFICE"), "did_link", "gone_1")
		return _add(r, "SHOW", {"tally": "shown", "reveal": true, "who": seat, "until": {"n": 1, "filter": its.merged({"like_gone": true})}, "found": "found", "if_link": "gone_1"}) \
			and _add(r, "SHOWN_PUT", {"cards": "PICKED", "to": "BATTLEFIELD", "under": "OWNER", "by": "OWNER", "if_link": "gone_1"}) \
			and _add(r, "SHOWN_PUT", {"cards": "LEFT", "to": "SHUFFLE", "if_link": "gone_1"})
	## Flickerform
	if _m("^exile enchanted creature and all Auras attached to it until the next end step, when they return attached to it$", s) != null:
		return _add(r, "DRESSED_OUT", {}) and _add(r, "LATER", {"step": "END", "whose": "ANY", "ability": _reflex([{"kind": "DRESSED_BACK", "params": {}}], s)})
	if _m("^then remove a time counter from each other card you own in exile$", s) != null:
		return _add(r, "TICK_OTHERS", {})
	m = _m("^distribute (\\w+) (\\S+) counters among one, two, or three (creatures you control)$", s)
	if m != null and OracleIr._num(m.get_string(1)) == 3:
		return _add(r, "SPLIT_AMONG", {"n": 3, "name": m.get_string(2), "among": _things(r, m.get_string(3))})
	return false


static func amount(r: OracleIr, p: String) -> Variant:
	## ("you may pay {1}{R} and discard a card. If you do, ~ deals damage ... equal to the discarded card's mana value")
	if _m("^the discarded card's mana value$", p) != null and str(r._effects).contains("discard"):
		return {"expr": "GONE_MV"}
	return LarkWords.amount(r, p)


static func condition(r: OracleIr, t: String) -> Dictionary:
	## "If a card with the chosen name is revealed this way, ..." (a hand)
	if _m("^a card with the chosen name is revealed this way$", t) != null and str(_last(r, "SEARCH").get("show", "")) == "REVEAL" and _last(r, "SEARCH").get("zones", []) == ["HAND"]:
		return {"done": {"expr": "NAMED_HELD", "who": str(_last(r, "SEARCH")["whose"])}, "min": 1}
	var two := _m("^you (?:'ve )?cast the spells (.+) plus (.+) this turn$", t)
	if two != null:
		return {"done": {"expr": "NAMES_CAST", "names": [two.get_string(1), two.get_string(2)]}, "min": 2}
	## (Thassa's Oracle: X is how many cards it looked at)
	if _m("^x is greater than or equal to the number of cards in your library$", t) != null and OracleIr.PileWords.x != null:
		return {"done": OracleIr.PileWords.x, "min": {"expr": "LIBRARY"}}
	return LarkWords.condition(r, t)



## The slot of the one spell this is about, -1 when there isn't exactly one.
static func _spell_slot(r: OracleIr) -> int:
	var at := -1
	for i in r._targets.size():
		if str(r._targets[i].get("kind", "")) == "SPELL_ON_STACK":
			if at >= 0:
				return -1
			at = i
	return at


static func _coins(r: OracleIr, s: String) -> bool:
	## "If you win the flip, gain control of that spell and you may choose new targets for it." (one sentence each: TEXT_SAME)
	if _m("^gain control of that spell$", s) != null and _spell_slot(r) >= 0:
		return _add(r, "TAKE_SPELL", {"target": _spell_slot(r)})
	if _m("^you may choose new targets for that spell$", s) != null and _spell_slot(r) >= 0 and r._effects.any(func(f: Dictionary) -> bool: return str(f["kind"]) == "TAKE_SPELL"):
		return _add(r, "RETARGET", {"of": {"target": _spell_slot(r)}})
	## "If you win the flip, destroy target creature an opponent controls. If you lose the flip, destroy target creature you control unless you
	## pay {3} and repeat this process." (Crooked Scales)
	var m := _m("^flip a coin for target creature an opponent controls and target creature you control, \\{(\\d+)\\} to flip again$", s)
	if m != null:
		var a := r._add_target("PERMANENT", {"type": "creature", "controller": "OPPONENT"})
		var b := r._add_target("PERMANENT", {"type": "creature", "controller": "SOURCE_CONTROLLER"})
		return a >= 0 and b >= 0 and _add(r, "COIN_DUEL", {"win": a, "lose": b, "cost": "{%s}" % m.get_string(1)})
	## "If an instant card or a card with flash is exiled this way, they lose 1 life. Otherwise, you lose 1 life."
	m = _m("^if an? (\\S+) card or a card with (\\S+) is exiled this way, they (.+)$", s)
	if m != null and SubtypeDb.canonical(m.get_string(2)) == "":
		var kind := _cards(r, m.get_string(1))
		if kind.is_empty():
			return false
		return _with(r, "that player " + m.get_string(3).replace("lose ", "loses "), {"if_exiled": {"any": [kind, {"keyword": m.get_string(2).capitalize()}]}})
	m = _m("^otherwise, (.+)$", s)
	if m != null and not r._effects.is_empty() and (r._effects[-1]["params"] as Dictionary).has("if_exiled") and not (r._effects[-1]["params"] as Dictionary).has("if_not_exiled"):
		return _with(r, m.get_string(1), {"if_not_exiled": (r._effects[-1]["params"]["if_exiled"] as Dictionary).duplicate(true)})
	## "If a Pirate was exiled this way, draw a card." (after a flicker: what it was as it left)
	m = _m("^if an? ([a-z]+)(?: card)? was exiled this way, (.+)$", s)
	if m != null and _last(r, "FLICKER").has("target"):
		var its := _things(r, m.get_string(1))
		if its.is_empty():
			return false
		var gate := {"target": int(_last(r, "FLICKER")["target"]), "query": its, "memo": "flick_%d" % r._effects.size(), "was": true}
		_give(_last(r, "FLICKER"), "note_target", [gate.duplicate(true)])
		return _with(r, m.get_string(2), {"if_target_matches": gate})
	## "If damage is prevented this way, you may have ~ deal that much damage to target creature."
	m = _m("^if damage is prevented this way, you may have ~ deal that much damage to (target .+)$", s)
	if m != null and r._clause("if damage is prevented this way, ~ deals that much damage to " + m.get_string(1)):
		var shield := _last(r, "SHIELD")
		if shield.is_empty() or not (shield.get("then") is Array):
			return false
		var then: Dictionary = (shield["then"] as Array)[-1]
		for f in then["effects"]:
			(f["params"] as Dictionary)["if_link"] = "may_harm"
		(then["effects"] as Array).push_front({"kind": "MAY", "params": {"link": "may_harm", "people_only": true, "prompt": "Deal that much damage to that creature?"}})
		return true
	## "each creature you control with power equal to the amount of {E} paid this way gains indestructible until end of turn"
	m = _m("^each creature you control with power equal to the amount of \\{E\\} paid this way gains ([a-z ]+?) until end of turn$", s)
	if m != null and _last(r, "PAY_OPTIONAL").has("energy"):
		var kws: Array = r._keywords(m.get_string(1))
		return not kws.is_empty() and _add(r, "PUMP", {"each": {"type": "creature", "controller": "SOURCE_CONTROLLER", "limits": {"power_min": {"expr": "ENERGY_PAID"}, "power_max": {"expr": "ENERGY_PAID"}}},
			"power": 0, "toughness": 0, "keywords": kws, "duration": "END_OF_TURN"})
	return false


static func _returns(r: OracleIr, s: String) -> bool:
	## "If you don't, at the beginning of the next end step, return that card to the battlefield under its owner's control with ... on it."
	var m := _m("^if you don't, (at the beginning of the next end step, return that card to the battlefield under its owner's control)(?: with (?:an? (\\S+) counter)(?: and an? (\\S+) counter)? on it)?$", s)
	if m != null and _last(r, "RETURN_MOVED").has("if_link"):
		var back := {"from": "EXILE", "to": "BATTLEFIELD", "one": true, "counters": {}}
		for i in [2, 3]:
			if m.get_string(i) != "":
				back["counters"][m.get_string(i)] = 1
		return _add(r, "LATER", {"step": "END", "whose": "ANY", "if_not_link": str(_last(r, "RETURN_MOVED")["if_link"]), "ability": _reflex([{"kind": "RETURN_MOVED", "params": back}], s)})
	## "You may sacrifice a creature. If you do, return that card to the battlefield under its owner's control with three +1/+1 counters on it and
	## you become the monarch."
	m = _m("^you may sacrifice an? ([a-z ]+?), then return that card to the battlefield under its owner's control with (\\w+) (\\S+) counters on it( and you become the monarch)?$", s)
	if m != null:
		var what := _things(r, m.get_string(1))
		if what.is_empty() or OracleIr._num(m.get_string(2)) < 1 or not r._clause("you may sacrifice a " + m.get_string(1)):
			return false
		var asked: Dictionary = r._effects[-1]["params"]
		var got := str(asked.get("link", asked.get("if_link", "")))
		return got != "" and _add(r, "RETURN_SACKED", {"counters": {m.get_string(3): OracleIr._num(m.get_string(2))}, "if_link": got}) \
			and (m.get_string(4) == "" or _add(r, "BECOME_MONARCH", {"if_link": got}))
	## "That creature gains haste. At the beginning of the next end step, put it on the bottom of your library. When you do, draw a card."
	if _m("^at the beginning of the next end step, put it on the bottom of your library and draw a card$", s) != null and r._effects.any(func(f: Dictionary) -> bool: return str(f["kind"]) == "PUT_FROM_HAND"):
		return _add(r, "DELAY", {"step": "END", "whose": "ANY", "action": "BOTTOM_DRAW", "ref": "LAST_MOVED"})
	## "Look at defending player's hand. You may put a creature card from it onto the battlefield under your control tapped and attacking that player
	## or a planeswalker they control. Return that creature to its owner's hand at the beginning of the next end step."
	m = _m("^you may put an? (.+?) card from defending player's hand onto the battlefield under your control tapped and attacking$", s)
	if m != null:
		var kind := _cards(r, m.get_string(1))
		if kind.is_empty():
			return false
		return _add(r, "SEARCH", {"whose": "DEFENDER", "zones": ["HAND"], "show": "LOOK", "picks": [{"n": 1, "filter": kind}], "may": true, "to": "BATTLEFIELD", "tapped": true, "did_link": "took_1"}) \
			and _add(r, "JOIN_ATTACK", {"if_link": "took_1"})
	if _m("^return that creature to its owner's hand at the beginning of the next end step$", s) != null and _last(r, "JOIN_ATTACK").has("if_link"):
		return _add(r, "DELAY", {"step": "END", "whose": "ANY", "action": "RETURN_HAND", "ref": "LAST_MOVED", "if_link": str(_last(r, "JOIN_ATTACK")["if_link"])})
	## "When an exiled card enters under your control this way, put two +1/+1 counters on it."
	m = _m("^when an exiled card enters under your control this way, put (an?|two|three) (\\S+) counters? on it$", s)
	if m != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "EXILE_UNTIL_LEAVES":
		return _give(r._effects[-1]["params"], "back_with", {m.get_string(2): maxi(1, OracleIr._num(m.get_string(1)))})
	## "Then each player returns all creature cards from their graveyard that weren't put there this way to the battlefield."
	m = _m("^then each player returns all (.+?) cards from their graveyard that weren't put there this way to the battlefield$", s)
	if m != null:
		var those := _cards(r, m.get_string(1))
		if those.is_empty():
			return false
		## (what was in the graveyards before any of this)
		r._effects.push_front({"kind": "NOTE_YARDS", "params": {}})
		return _add(r, "YARDS_BACK", {"filter": those})
	return false


## An ability that is only what it does (LATER, REFLEXIVE).
static func _reflex(fxs: Array, text: String) -> Dictionary:
	return {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "effects": fxs, "restrictions": [], "text": text}


## "When you sacrifice one or more artifacts this way, tap up to that many target creatures and draw that many cards.": as many as that was.
static func _that_many(r: OracleIr, s: String) -> bool:
	var some := _last(r, "DO_SOME")
	if some.is_empty():
		return false
	var m := _m("^when you (?:do|(?:sacrifice|discard) one or more [a-z ]+ this way), (.*\\bup to that many target .+)$", s)
	var each := _m("^if any were sacrificed this way, (each opponent sacrifices) that many (.+)$", s)
	if m == null and each == null:
		return false
	var n := {"expr": "TALLY", "key": str(some.get_or_add("tally", "some_%d" % r._effects.size()))}
	var had: Variant = r._x_override
	r._x_override = n
	var ok := false
	if m != null:
		var refl: Dictionary = r._reflexive(m.get_string(1).replace("that many", "X"))
		if not refl.is_empty():
			(refl["params"] as Dictionary)["if_cond"] = {"done": n.duplicate(), "min": 1}
			r._effects.append(refl)
			ok = true
	else:
		ok = _with(r, "%s X %s" % [each.get_string(1), each.get_string(2)], {"if_cond": {"done": n.duplicate(), "min": 1}})
	r._x_override = had
	return ok


static func _picks_by(r: OracleIr, s: String) -> bool:
	## "For each permanent type, return up to one card of that type from your graveyard to the battlefield."
	if _m("^for each permanent type, return up to one card of that type from your graveyard to the battlefield$", s) != null:
		var kinds: Array = ["artifact", "battle", "creature", "enchantment", "land", "planeswalker"].map(func(t: String) -> Dictionary:
			return {"q": {"type": t}, "label": "%s %s card" % ["an" if t[0] in ["a", "e"] else "a", t]})
		return _add(r, "PICK_BY", {"from": "GRAVEYARD", "kinds": kinds, "to": "BATTLEFIELD"})
	var m := _m("^you lose (\\d+) life for each card returned this way$", s)
	if m != null and str(_last(r, "PICK_BY").get("from", "")) == "GRAVEYARD":
		return _add(r, "LOSE_LIFE", {"n": {"expr": "TALLY", "key": "returned", "mult": int(m.get_string(1))}, "who": "CONTROLLER"})
	## "For each color pair, put a card that's exactly those colors from among them into your hand."
	if _m("^for each color pair, put a card that's exactly those colors from among them into your hand$", s) != null and OracleIr.PileWords.at(r) >= 0:
		var pairs: Array = []
		var names := {"W": "white", "U": "blue", "B": "black", "R": "red", "G": "green"}
		for i in 5:
			for j in range(i + 1, 5):
				var a: String = "WUBRG"[i]
				var b: String = "WUBRG"[j]
				pairs.append({"q": {"color_count": 2, "all": [{"color": a}, {"color": b}]}, "label": "a %s and %s card" % [names[a], names[b]]})
		return _add(r, "PICK_BY", {"from": "SHOWN", "kinds": pairs, "to": "HAND", "must": true})
	## "For each card type among noncreature spells you've cast this turn, you may put a card of that type from among the revealed cards into your hand."
	if _m("^for each card type among noncreature spells you've cast this turn, you may put a card of that type from among the revealed cards into your hand$", s) != null and OracleIr.PileWords.at(r) >= 0:
		return _add(r, "PICK_BY", {"from": "SHOWN", "kinds": "CAST_TYPES", "to": "HAND"})
	## "Choose an artifact or creature card with mana value 1 you discarded this way, then do the same for ... with mana values 2 and 3. Return those
	## cards to the battlefield." (Queen Kayla bin-Kroog)
	m = _m("^return up to one (.+?) card with each of mana values 1, 2, and 3 you discarded this way to the battlefield$", s)
	if m != null:
		var like := _cards(r, m.get_string(1))
		var gone := _last_of(r, "DISCARD")
		if like.is_empty() or gone.is_empty():
			return false
		var key := str(gone.get_or_add("tally", "gone"))
		return _add(r, "PICK_BY", {"from": "TALLY:" + key, "to": "BATTLEFIELD", "kinds": [1, 2, 3].map(func(n: int) -> Dictionary: return {"q": like.merged({"mv": n}), "label": "a card with mana value %d" % n})})
	return false


static func _tokens(r: OracleIr, s: String) -> bool:
	## "If the discarded card was an artifact card, exile it from your graveyard. If you do, create a token that's a copy of it, except ..."
	var m := _m("^if the discarded card was an? (.+?) card, exile it from your graveyard$", s)
	if m != null and not _last(r, "DISCARD").is_empty():
		var kind := _cards(r, m.get_string(1))
		return not kind.is_empty() and _add(r, "EXILE_DISCARDED", {"filter": kind, "tally": str(_last(r, "DISCARD").get_or_add("tally", "gone")), "did_link": "gone_1"})
	m = _m("^if you do, (create a token that's a copy of )the discarded card(, except .+)?$", s)
	if m != null and not _last(r, "EXILE_DISCARDED").is_empty():
		var link := str(_last(r, "EXILE_DISCARDED")["did_link"])
		return _copy_of(r, "%s@%s" % [m.get_string(1), m.get_string(2)], "MOVED", {"if_link": link})
	## "If you do, create a tapped and attacking token that's a copy of the blighted creature, except ..."
	m = _m("^(create an? (?:tapped and attacking )?token that's a copy of )the blighted creature(, except .+)?$", s)
	if m != null and not _last(r, "BLIGHT").is_empty():
		return _copy_of(r, "%s@%s" % [m.get_string(1), m.get_string(2)], "BLIGHTED", {})
	## "For each opponent, choose a creature that player controls. Create a token that's a copy of one of those creatures, except its power is equal to
	## the total power of those creatures, its toughness ..., and it's a colorless Eldrazi creature." (Benthic Anomaly)
	m = _m("^for each opponent, choose a creature that player controls and create a token that's a copy of one of them with their total power and toughness that's a colorless ([a-z]+) creature$", s)
	if m != null and SubtypeDb.canonical(m.get_string(1)) != "":
		return _add(r, "FUSED_COPY", {"subtype": SubtypeDb.canonical(m.get_string(1))})
	## "Each player creates a 0/0 green and blue Fractal creature token and puts a number of +1/+1 counters on it equal to the total power of
	## creatures they controlled that were exiled this way."
	m = _m("^each player (creates .+? token) and puts a number of (\\S+) counters on it equal to the total power of creatures they controlled that were exiled this way$", s)
	if m != null and not _last(r, "EXILE_ALL").is_empty():
		var over: Dictionary = _last(r, "EXILE_ALL")["query"]
		var e0 := r._effects.size()
		if not r._clause("you " + m.get_string(1).replace("creates ", "create ")) or r._effects.size() != e0 + 1 or str(r._effects[-1]["kind"]) != "CREATE_TOKEN":
			return false
		var spec: Dictionary = r._effects[-1]["params"]["spec"]
		r._effects.resize(e0)
		r._effects.insert(e0 - 1, {"kind": "NOTE_SEATS", "params": {"query": over.duplicate(true)}})
		return _add(r, "SEAT_TOKENS", {"spec": spec, "counter": m.get_string(2)})
	## "For each opponent who controlled a creature returned this way, you create two 1/1 ..."
	m = _m("^for each opponent who controlled an? (.+?) returned this way, (you create .+)$", s)
	if m != null and not _last(r, "MOVE_ALL").is_empty():
		var at := r._effects.size()
		if not r._clause(m.get_string(2)) or r._effects.size() != at + 1 or str(r._effects[-1]["kind"]) != "CREATE_TOKEN" or not (r._effects[-1]["params"]["count"] is int):
			return false
		r._effects[-1]["params"]["count"] = {"expr": "SEATS_HAD", "mult": int(r._effects[-1]["params"]["count"])}
		r._effects.insert(at - 1, {"kind": "NOTE_SEATS", "params": {"query": (r._effects[at - 1]["params"]["query"] as Dictionary).duplicate(true)}})
		return true
	## "They're goaded for the rest of the game. For each of those permanents, choose a different opponent. Each opponent gains control of the
	## permanent for which they were chosen."
	if _m("^they're goaded for the rest of the game$", s) != null and OracleIr.PileWords.at(r) >= 0:
		return _add(r, "GOAD", {"each": {"landed": true}, "duration": "GAME"})
	if _m("^each opponent gains control of a different one of those permanents$", s) != null and str(_last(r, "GOAD").get("each", "")).contains("landed"):
		return _add(r, "SHARE_OUT", {})
	m = _m("^sacrifice those (?:lands|creatures|permanents|artifacts) at the beginning of (your|the) next end step$", s)
	if m != null and OracleIr.PileWords.at(r) >= 0:
		return _add(r, "DELAY", {"step": "END", "whose": "YOURS" if m.get_string(1).to_lower() == "your" else "ANY", "action": "SACRIFICE", "each": {"landed": true}})
	return false


## "Create a token that's a copy of @, except ...": read as a copy of a target, which then is what `ref` says (AbilityExecutor._copy_model).
static func _copy_of(r: OracleIr, said: String, ref: String, keys: Dictionary) -> bool:
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	if not r._clause(said.replace("@", "target permanent")) or r._effects.size() != e0 + 1 or r._targets.size() != t0 + 1 or str(r._effects[-1]["params"].get("copy_of", "")) != "TARGET_%d" % t0:
		return false
	r._targets.resize(t0)
	(r._effects[-1]["params"] as Dictionary)["copy_of"] = ref
	(r._effects[-1]["params"] as Dictionary).merge(keys)
	return true


static func _digs(r: OracleIr, s: String) -> bool:
	## "Target player reveals cards from the top of their library until a card with that name is revealed. If it is, that player puts the rest of
	## the revealed cards into their graveyard and puts the card with the chosen name on top of their library. Otherwise, the player shuffles."
	if _m("^target player digs for a card with that name, keeping it on top of their library and the rest in their graveyard$", s) != null and _is_last(r, "NAME_CARD"):
		var who := r._add_target("PLAYER", {})
		return who >= 0 and _add(r, "DIG_FOR_NAME", {"who": "TARGET_%d" % who})
	## Omnath, Locus of All: "look at the top card of your library. You may reveal that card if it has three or more colored mana symbols in its mana
	## cost. If you do, add three mana in any combination of its colors and put it into your hand. If you don't reveal it, put it into your hand."
	var m := _m("^look at the top card of your library and put it into your hand, revealing it for (\\w+) mana of its colors if it has (\\w+) or more colored mana symbols$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0 and OracleIr._num(m.get_string(2)) > 0:
		return _add(r, "SYMBOL_DRAW", {"n": OracleIr._num(m.get_string(1)), "min": OracleIr._num(m.get_string(2))})
	if _m("^if it's a double-faced card, you may transform it$", s) != null and OracleIr.PileWords.at(r) >= 0:
		return _add(r, "MAY_FLIP", {})
	## "Count the colors of the sacrificed creature, then search your library for a creature card that's exactly that many colors plus one. Exile that
	## card, then shuffle. You may cast the exiled card."
	m = _m("^search your library for an? (.+?) card with exactly one more color than the sacrificed creature, exile it, then shuffle$", s)
	if m != null:
		var kind := _cards(r, m.get_string(1))
		return not kind.is_empty() and _add(r, "SEARCH", {"zones": ["LIBRARY"], "picks": [{"n": 1, "filter": kind.merged({"limits": {"color_count": {"expr": "GONE_COLORS", "add": 1}}})}], "to": "EXILE"})
	## Invasion of Alara
	m = _m("^exile cards from the top of your library until you exile two (.+? cards with mana value \\d+ or less)$", s)
	if m != null:
		var two := OracleIr.PileWords._kind(r, "one " + m.get_string(1).replace("cards", "card"))
		return two.has("filter") and not str(two).contains("limits") and _add(r, "EXILE_UNTIL", {"filter": two["filter"], "n": 2})
	## (one of the two, not of all that were exiled on the way there)
	if _m("^you may cast one of those two cards without paying its mana cost$", s) != null and _last(r, "EXILE_UNTIL").has("n"):
		return _add(r, "CAST_EXILED", {"cards": "IT", "n": 1, "filter": (_last(r, "EXILE_UNTIL")["filter"] as Dictionary).duplicate(true)})
	if _m("^put one of them into your hand$", s) != null and _last(r, "CAST_EXILED").get("cards", "") == "IT" and _last_of(r, "EXILE_UNTIL").has("n"):
		return _add(r, "PICK_EXILED", {"cards": "IT", "n": 1, "filter": (_last_of(r, "EXILE_UNTIL")["filter"] as Dictionary).duplicate(true)}) \
			and _add(r, "EXILED_REST", {"cards": "PICKED", "to": "HAND"})
	## "Shuffle your library, then reveal the top card. Until end of turn, for as long as that card remains on top of your library, play with the top
	## card of your library revealed and you may play that card without paying its mana cost." (Temporal Aperture)
	if _m("^until end of turn, for as long as that card remains on top of your library, play with the top card of your library revealed and you may play that card without paying its mana cost$", s) != null:
		return _add(r, "FREE_TOP", {})
	## "Exile all creatures you control. At the beginning of the next end step, reveal cards from the top of your library until you reveal that many
	## creature cards, put all creature cards revealed this way onto the battlefield, then shuffle the rest into your library."
	m = _m("^at the beginning of the next end step, dig up as many (.+?) cards from your library onto the battlefield$", s)
	if m != null and not _last(r, "EXILE_ALL").is_empty():
		var like := _cards(r, m.get_string(1))
		if like.is_empty():
			return false
		_give(_last(r, "EXILE_ALL"), "tally", "sent")
		var fxs: Array = [{"kind": "SHOW", "params": {"tally": "shown", "reveal": true, "until": {"n": {"expr": "TALLY", "key": "sent"}, "filter": like}, "found": "found"}},
			{"kind": "SHOWN_PUT", "params": {"cards": "PICKED", "to": "BATTLEFIELD"}}, {"kind": "SHOWN_PUT", "params": {"cards": "LEFT", "to": "SHUFFLE"}}]
		return _add(r, "LATER", {"step": "END", "whose": "ANY", "ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "effects": fxs, "restrictions": [], "text": s}})
	## "Creatures they control can't attack Jaces you control this turn." (their type is a planeswalker type)
	m = _m("^creatures (?:they|that player) controls? can't attack ([a-z]+?)s you control this turn$", s)
	if m != null and SubtypeDb.canonical(m.get_string(1)) != "" and r._that_player_who() != "":
		return _add(r, "PUMP", {"each": {"type": "creature", "active_player": true}, "power": 0, "toughness": 0, "keywords": ["Can't attack your %s planeswalkers" % SubtypeDb.canonical(m.get_string(1))], "duration": "END_OF_TURN"})
	return false


static func _fights(r: OracleIr, s: String) -> bool:
	## "You gain life equal to the damage dealt, but not more life than the player's life total before the damage was dealt, the planeswalker's
	## loyalty before the damage was dealt, or the creature's toughness." (Drain Life)
	if _m("^you gain life equal to the damage dealt, but not more life than the player's life total before the damage was dealt, the planeswalker's loyalty before the damage was dealt, or the creature's toughness$", s) != null \
			and _last(r, "DEAL_DAMAGE").has("target"):
		r._effects.insert(r._effects.size() - 1, {"kind": "NOTE_CAP", "params": {"target": int(_last(r, "DEAL_DAMAGE")["target"])}})
		return _add(r, "GAIN_LIFE", {"n": {"expr": "CAPPED"}, "who": "CONTROLLER"})
	## "When that creature dies, if it has an egg counter on it, draw a card and create ..."
	var m := _m("^when that creature dies, if it has an? (\\S+) counter on it, (.+)$", s)
	if m != null and _last(r, "PUT_COUNTER").has("target"):
		var words := "When ~ dies, if it had an %s counter on it, %s." % [m.get_string(1), m.get_string(2)]
		return OracleIr.emblem_reads(words) and _add(r, "PUMP", {"power": 0, "toughness": 0, "keywords": [], "grant_text": words, "watch": true, "duration": "PERMANENT", "target": int(_last(r, "PUT_COUNTER")["target"])})
	## "If you control a Villain with greater mana value than that creature, gain control of that creature until the end of your next turn instead."
	m = _m("^if you control an? (.+?) with greater mana value than that creature, gain control of that creature until the end of your next turn instead$", s)
	if m != null and _last(r, "GAIN_CONTROL").has("target"):
		var of := _things(r, m.get_string(1) + " you control")
		var at := int(_last(r, "GAIN_CONTROL")["target"])
		if of.is_empty():
			return false
		return _instead(r, "than_%d" % r._effects.size(), {"done": {"expr": "MINUS", "of": [{"expr": "MAX_MV", "query": of}, {"expr": "TARGET_MV", "target": at}]}, "min": 1},
			{"kind": "GAIN_CONTROL", "params": {"target": at, "duration": {"until": "NEXT_TURN_END"}}})
	## "If excess damage would be dealt to that creature this way, instead that damage is dealt to that creature's controller and you convert ~."
	if _m("^if excess damage would be dealt to that creature this way, instead that damage is dealt to that creature's controller and you convert ~$", s) != null and _last(r, "DEAL_DAMAGE").has("target"):
		_give(_last(r, "DEAL_DAMAGE"), "spill", "ALWAYS")
		return _add(r, "TRANSFORM", {"self": true, "if_cond": {"done": {"expr": "SPILLED"}, "min": 1}})
	## "~ and a creature named Phyrexian Dragon Engine are attacking, and you both own and control them, exile them, then meld them into ..."
	m = _m("^if ~ and a creature named ([^,]+) are attacking, and you both own and control them, exile them, then meld them into (.+)$", s)
	if m != null:
		var into := m.get_string(2).replace("~", OracleIr.own_name.get_slice(",", 0))
		return _add(r, "MELD", {"partner": m.get_string(1), "into": into, "if_cond": {"every": [{"self_is": {"attacking": true}},
			{"controls": {"name": m.get_string(1).to_lower(), "attacking": true, "controller": "SOURCE_CONTROLLER", "owner": "SOURCE_CONTROLLER"}, "min": 1}]}})
	## Balduvian Warlord
	m = _m("^remove target blocking creature from combat, then it blocks an attacking creature of your choice, leaving creatures only it blocked unblocked$", s)
	if m != null:
		var who := r._add_target("PERMANENT", {"type": "creature", "blocking": true})
		return who >= 0 and _add(r, "REBLOCK", {"target": who})
	## "For each creature that dealt damage to ~ this turn, destroy that creature unless its controller pays 2 life. A creature destroyed this way
	## can't be regenerated."
	m = _m("^for each creature that dealt damage to ~ this turn, destroy that creature unless its controller pays (\\d+) life$", s)
	if m != null:
		return _add(r, "AVENGE", {"life": int(m.get_string(1))})
	if _m("^a creature destroyed this way can't be regenerated$", s) != null and not _last(r, "AVENGE").is_empty():
		return _give(_last(r, "AVENGE"), "no_regen", true)
	## "You get {E}{E}{E}{E}, then sacrifice that creature unless you pay an amount of {E} equal to its mana value."
	if _m("^(?:then )?sacrifice that creature unless you pay an amount of \\{E\\} equal to its mana value$", s) != null and r._targets.size() == 1:
		return _add(r, "ENERGY_OR_LOSE", {"target": 0})
	## "Each opponent reveals the top card of their library. If any of those cards shares a card type with that spell, ... Otherwise, ..."
	m = _m("^each opponent reveals the top card of their library, looking for a card type of that spell$", s)
	if m != null and r._spell_trigger:
		return _add(r, "TOPS_LIKE", {"link": "tops_1"})
	m = _m("^that creature has base (power|toughness) (\\d+) until end of turn$", s)
	if m != null and r._last_slot(range(r._targets.size()), ["PERMANENT"]) >= 0:
		var flat := int(m.get_string(2))
		return _add(r, "PUMP", {"target": int(r._last_slot(range(r._targets.size()), ["PERMANENT"])), "power": 0, "toughness": 0, "keywords": [], "duration": "END_OF_TURN", "base_pt": [flat, null] if m.get_string(1).to_lower() == "power" else [null, flat]})
	if _m("^that creature has base power and toughness \\d+/\\d+ and flying as long as it keeps its \\S+ counter$", s) != null and r._last_slot(range(r._targets.size()), ["PERMANENT"]) >= 0:
		m = _m("toughness (\\d+)/(\\d+) and flying as long as it keeps its (\\S+) counter$", s)
		return _add(r, "PUMP", {"target": int(r._last_slot(range(r._targets.size()), ["PERMANENT"])), "power": 0, "toughness": 0, "base_pt": [int(m.get_string(1)), int(m.get_string(2))], "keywords": ["Flying"],
			"duration": {"while": "COUNTER", "name": m.get_string(3)}})
	m = _m("^it gets ([+-]\\d+)/([+-]\\d+) until end of turn when it attacks your opponent, or else its controller loses (\\d+) life$", s)
	if m != null and r._event_on in ["EV_ATTACK", "ATTACKS"]:
		var foe := {"done": {"expr": "AT_FOE"}, "min": 1}
		return _add(r, "PUMP", {"trigger_object": true, "power": int(m.get_string(1)), "toughness": int(m.get_string(2)), "keywords": [], "duration": "END_OF_TURN", "if_cond": foe}) \
			and _add(r, "LOSE_LIFE", {"n": int(m.get_string(3)), "who": "TRIGGER_PLAYER", "if_cond": {"not": foe}})
	## "If a card is exiled this way, that creature gains "Whenever ~ deals combat damage to a player, copy the exiled card. ..."" (Massimo)
	if _m("^if a card is exiled this way, that creature gains \"whenever ~ deals combat damage to a player, copy the exiled card\\. you may cast the copy without paying its mana cost\\.?\"$", s) != null and r._event_on != "":
		return _add(r, "LEND_CARD", {"if_exiled": {"any_owner": true}})
	m = _m("^copy the exiled card #(\\d+)(?: \\(.+\\))?$", s)
	if m != null:
		return _add(r, "COPY_CARD", {"cards": "ID_" + m.get_string(1)})
	m = _m("^you may play lands from among those cards for as long as they remain exiled$", s)
	if m != null and str(r._effects).contains("EXILE_TOP"):
		return _add(r, "PERMIT", {"until": "EXILED", "filter": {"type": "land"}})
	## "When you cast that spell, ~ gets +X/+0 until end of turn, where X is that spell's mana value."
	m = _m("^when you cast that spell, (.+)$", s)
	if m != null and not _last(r, "CAST_EXILED").is_empty():
		var got: Array = OracleIr.new()._read_line(CardDefinition.new(), "Whenever you cast a spell, " + m.get_string(1))
		## (the "where X is ..." is still to come: read again with it)
		if got.size() != 1 or OracleIr.has_note(got) or not (got[0]["targets"] as Array).is_empty() or str(got).contains("\"expr\": \"X\""):
			return false
		got[0]["trigger"] = {"on": "REFLEXIVE"}
		return _give(_last(r, "CAST_EXILED"), "then", {"cast": true, "ability": got[0]})
	## Cosima, God of the Voyage
	if _m("^exile ~ on a voyage$", s) != null:
		return _add(r, "SAIL", {})
	if _m("^put another voyage counter on it or bring it home$", s) != null:
		return _add(r, "SAIL_ON", {})
	## Alaundo the Seer
	if _m("^exile a card from your hand until its time counters, as many as its mana value, run out$", s) != null:
		return _add(r, "HOLD_CARD", {})
	## Uvilda, Dean of Perfection
	m = _m("^you may exile an? (.+?) card from your hand for (\\w+) upkeeps, then you may cast it for \\{(\\d+)\\} less$", s)
	if m != null:
		var held := _cards(r, m.get_string(1))
		return not held.is_empty() and OracleIr._num(m.get_string(2)) > 0 and _add(r, "HOLD_CARD", {"may": true, "filter": held, "n": OracleIr._num(m.get_string(2)), "name": "refine", "less": int(m.get_string(3))})
	## "Exile all permanents. For as long as any of those cards remain exiled, at the beginning of each player's upkeep, that player returns one of the
	## exiled cards they own to the battlefield." (Dimensional Breach)
	if _m("^each player's upkeep returns one of those cards$", s) != null and not _last(r, "EXILE_ALL").is_empty():
		return _add(r, "BREACH", {}) and _add(r, "EMBLEM", {"texts": ["At the beginning of each player's upkeep, that player returns one of their breached cards to the battlefield."]})
	if _m("^that player returns one of their breached cards to the battlefield$", s) != null:
		return _add(r, "BREACH_BACK", {})
	m = _m("^if (any|none) of those cards shares a card type with that spell, (.+)$", s)
	if m != null and r._effects.any(func(f: Dictionary) -> bool: return str(f["kind"]) == "TOPS_LIKE"):
		return _with(r, m.get_string(2), {"if_link" if m.get_string(1).to_lower() == "any" else "if_not_link": "tops_1"})
	return false
