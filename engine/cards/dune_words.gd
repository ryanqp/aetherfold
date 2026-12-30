extends RefCounted
## More one-of-a-kind sentences, amounts and lines, asked by CrestWords after its own: cards picked one of each kind ("For each color pair, choose
## a card that's exactly those colors"), cards that share a type with what was sacrificed, and what happens to a card shown and not taken.
##
## What it writes is done by engine/abilities/dune_effects.gd. No class_name: preload it (HemWords.NookWords.BrimWords.CrestWords.DuneWords).
const MireWords := preload("res://engine/cards/mire_words.gd")

## Whole texts in other words (ExtraWords.TEXT_SAME): [has to be in it, pattern, instead].
const TEXT_SAME := [
	["Copy that card. You may cast the copy", "(exiles an instant or sorcery card from their graveyard\\.) Copy that card\\.", "$1 Copy the exiled card."],
	["can be cast as though it had flash. That spell can't be countered", "(The next creature spell you cast this turn) can be cast as though it had flash\\. That spell can't be countered\\.",
		"$1 can be cast as though it had flash. $1 can't be countered."],
	["Choose target spell, then flip a coin", "Choose target spell, then flip a coin\\. If you win the flip, gain control of that spell and you may choose new targets for it\\. If you lose the flip, counter that spell\\.",
		"Choose target spell. Flip a coin. If you win the flip, gain control of that spell. If you win the flip, you may choose new targets for that spell. If you lose the flip, counter that spell."],
	["Each opponent who cast a spell this turn with the same name as that card", "Search your library for an? (.+?) card and reveal it\\. Each opponent who cast",
		"Search your library for a $1 card, which you reveal. Each opponent who cast"],
	## (three with the one that just entered)
	["Whenever a creature enters, if there are two or more other creatures on the battlefield", "if there are two or more other creatures on the battlefield",
		"if there are three or more creatures on the battlefield"],
	["If a Pirate was exiled this way", "If a Pirate was exiled this way", "If a Pirate card was exiled this way"],
	["Then repeat this process for an enchantment and a planeswalker", "Target opponent sacrifices a creature of their choice\\. (If they can't, [^.]+\\.) Then repeat this process for an enchantment and a planeswalker\\.",
		"Target opponent sacrifices a creature of their choice. $1 That player sacrifices an enchantment of their choice. $1 That player sacrifices a planeswalker of their choice. $1"],
	["If you put a Cave onto the battlefield this way", "If you put a Cave onto the battlefield this way", "If it's a Cave"],
	["If they do, they can't attack this turn and you put", "If they do, they can't attack this turn and you put", "If they do, creatures the active player controls can't attack this turn and you put"],
	["Remove a number of loyalty counters equal to that card's mana value from ~", "Remove a number of loyalty counters equal to that card's mana value from ~", "Remove X loyalty counters from ~, where X is that card's mana value"],
	["in that ability's activation cost to less than one mana", "the mana in that ability's activation cost to less than one mana", "the mana in that cost to less than one mana"],
	["Until end of turn, that creature has base power and toughness 4/4 and gains", "Until end of turn, that creature has (base power and toughness \\d+/\\d+) and gains (\\w+)\\.",
		"That creature has $1 until end of turn. It gains $2 until end of turn."],
	["exile that creature. Return that card to the battlefield under its owner's control when ~ leaves the battlefield",
		"exile that creature\\. Return that card to the battlefield under its owner's control when ~ leaves the battlefield\\.",
		"exile that creature.\nWhen ~ leaves the battlefield, return each card exiled with it to the battlefield under its owner's control."],
	["If you cast a spell this way, you may spend mana as though it were mana of any color to cast it",
		"You may play those cards for as long as they remain exiled\\. If you cast a spell this way, you may spend mana as though it were mana of any color to cast it\\.",
		"You may play those cards for as long as they remain exiled, and you may spend mana as though it were mana of any color to cast those spells."],
	["Then the chosen player loses X life", "Then the chosen player loses X life", "Then that player loses X life"],
	["~ gets an additional +5/+5 as long as", " ~ gets an additional (\\S+) as long as (your life total is at least 10 greater than your starting life total)\\.", "\nAs long as $2, ~ gets $1."],
	["When you sacrifice one or more Zombies this way", "When you sacrifice one or more \\w+ this way, each opponent", "If any were sacrificed this way, each opponent"],
	["{B} was spent to cast ~, target player reveals their hand, you choose", "(If \\{B\\} was spent to cast ~, )target player reveals their hand, (you choose a nonland card from it), then (that player discards that card)\\.",
		"$1target player reveals their hand. $1$2. $1$3."],
	["untap those creatures and they get an additional", "(If a Food entered the battlefield under your control this turn, )untap those creatures and they get an additional (\\S+) until end of turn\\.",
		"$1untap all attacking creatures. $1attacking creatures get $2 until end of turn."],
	["and creatures that player controls without flying can't block this turn", "(destroy target nonbasic land defending player controls), and creatures that player controls without flying can't block this turn\\.",
		"$1. Creatures without flying that player controls can't block this turn."],
	["instead destroy all creatures, then create two", "Destroy all creatures\\. They can't be regenerated\\.\\s+(?:Threshold — )?(If there are seven or more cards in your graveyard), instead destroy all creatures, then (create two [^.]+)\\. Creatures destroyed this way can't be regenerated\\.",
		"Destroy all creatures. They can't be regenerated. $1, $2."],
	["that player reveals the chosen card, puts it on the bottom of their library, then draws a card", "If you do, that player reveals the chosen card, puts it on the bottom of their library, then draws a card\\.",
		"That player puts that card on the bottom of their library. If you do, that player draws a card."],
	["destroy each of those creatures that didn't attack this turn", "(At the beginning of the next end step, destroy )each of those creatures that didn't attack this turn", "$1all non-Wall creatures that player controls that didn't attack this turn"],
	["If that creature has three or more +1/+0 counters on it, it deals", "If that creature has (three or more \\+1/\\+0 counters on it, it deals damage equal to its power to its controller), then destroy that creature and it can't be regenerated",
		"If enchanted creature has $1, then destroy it. It can't be regenerated"],
	["Activate only if you have exactly zero or seven cards in hand", "Activate only if you have exactly zero or seven cards in hand", "Activate only if you have no cards in hand or if you have exactly seven cards in hand"],
	["with the same name as the exiled card, exile those cards, then that player shuffles", "for any number of cards with the same name as the exiled card, exile those cards, then that player shuffles",
		"for any number of cards with the same name as the exiled card and exile them. Then that player shuffles"],
	["You may put that card into your hand unless it has the same name as another card exiled this way", "Exile the top card of your library\\. You may put that card into your hand unless [^.]+\\. Repeat this process until [^.]+\\.",
		"Exile cards from the top of your library one at a time until you take one or exile two with the same name."],
	["repeat the following process for each opponent in turn order. Reveal the top card", "repeat the following process for each opponent in turn order\\. Reveal the top card of your library\\. That player may pay life equal to that card's mana value\\. If they do, exile that card\\. Otherwise, put it into your hand\\.",
		"each opponent in turn order may buy off the top card of your library."],
	["For each creature tapped this way, that player chooses up to two Plains", "Each player may tap any number of (untapped white creatures) they control\\. For each creature tapped this way, that player chooses up to two Plains\\. Then destroy all Plains that weren't chosen this way by any player\\.",
		"Each player may tap $1 they control and spares up to two Plains for each, then destroy the other Plains."],
	["then reselect the targets at random for the spell and the copy", "Copy it, then reselect the targets at random for the spell and the copy\\. The new targets can't be you or a permanent you control\\.",
		"Copy it, then reselect the targets at random for the spell and the copy, but not you or a permanent you control."],
	["Choose 1, 2, or 3 at random. Its controller mills that many cards", "Choose 1, 2, or 3 at random\\. Its controller mills that many cards, (then exiles cards from the top of their library until they exile a nonland card with a different name than that spell)\\. They may cast that card without paying its mana cost\\. Then they put the exiled cards on the bottom of their library in a random order\\.",
		"Its controller mills one to three cards at random, $1."],
	["You may play lands and cast spells from one of those piles", "You may play lands and cast spells from one of those piles\\. If you cast a spell this way, you cast it without paying its mana cost\\.",
		"You may play lands and cast spells from one of those piles without paying their mana costs."],
	["That creature enters with an additional +1/+1 counter on it", "(can't be countered\\.) That creature enters with an additional \\+1/\\+1 counter on it\\.", "$1 When you next cast a creature spell this turn, that creature enters with an additional +1/+1 counter on it."],
	["It's still a Cave land. Activate only if", "It's still a Cave land\\. Activate only if", "It's still a land. Activate only if"],
	["each player loses life and discards cards equal to the number of", "Then each player loses life and discards cards equal to (the number of permanents they control but don't own)\\.",
		"Then each player loses life and discards cards for each permanent they control but don't own."],
	["Then if that creature's power is greater than ~'s power, put another", "Then if that creature's power is greater than ~'s power, put another", "If that creature's power is greater than ~'s power, put a"],
	["search the graveyard, hand, and library of that spell's controller", "search the graveyard, hand, and library of that spell's controller for any number of cards with the same name as that spell, exile those cards, then that player shuffles",
		"search its controller's graveyard, hand, and library for any number of cards with the same name as that spell and exile them. Then that player shuffles"],
]


static func _m(pattern: String, text: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(text)


static func _add(r: OracleIr, kind: String, params: Dictionary) -> bool:
	r._effects.append({"kind": kind, "params": params})
	return true


static func _things(r: OracleIr, words: String) -> Dictionary:
	var q := OracleIr.LateWords._things(r, words)
	return q if OracleIr.words_known(q) else {}


## Cards by their words: "nonland", "artifact creature".
static func _cards(r: OracleIr, words: String) -> Dictionary:
	var q: Variant = r._card_filter(words)
	return q if q is Dictionary and not (q as Dictionary).is_empty() and OracleIr.words_known(q) else {}


static func _last(r: OracleIr, kind: String) -> Dictionary:
	return r._effects[-1]["params"] if not r._effects.is_empty() and str(r._effects[-1]["kind"]) == kind else {}


static func _cond(r: OracleIr, words: String) -> Dictionary:
	var c: Dictionary = r._condition(words)
	return c if not c.is_empty() and OracleIr.words_known(c) else {}


static func sentence(r: OracleIr, s: String) -> bool:
	return _top_card(r, s) or _exiled(r, s) or _spells(r, s) or _groups(r, s) or _seats(r, s) or _kicks(r, s) or _ones(r, s) or MireWords.sentence(r, s)


## The one card just revealed or looked at becomes a shown card (PileEffects), so it can be played, taken or put elsewhere.
static func _as_shown(r: OracleIr) -> bool:
	if r._effects.is_empty() or not str(r._effects[-1]["kind"]) in ["REVEAL_TOP", "PEEK_TOP", "SHOW"]:
		return false
	if str(r._effects[-1]["kind"]) != "SHOW":
		r._effects[-1] = {"kind": "SHOW", "params": {"n": 1, "reveal": str(r._effects[-1]["kind"]) == "REVEAL_TOP", "tally": "shown"}}
	return true


static func _top_card(r: OracleIr, s: String) -> bool:
	## "Reveal the top card of your library. You may play that card without paying its mana cost. If you don't, exile it."
	if _m("^you may play that card without paying its mana cost$", s) != null and _as_shown(r):
		return _add(r, "CAST_EXILED", {"cards": "SHOWN", "lands": true})
	## "You may play a land from the top of your library or cast a spell with mana value less than or equal to the damage dealt from ... for free."
	var m := _m("^you may play a land from the top of your library or cast a spell with mana value less than or equal to (.+?) from the top of your library without paying its mana cost$", s)
	if m != null:
		var most: Variant = r._amount_phrase(m.get_string(1))
		return most != null and OracleIr.words_known(most) and _as_shown(r) and _add(r, "CAST_EXILED", {"cards": "SHOWN", "lands": true, "filter": {"limits": {"mv_max": most}}})
	m = _m("^if you don't, (exile it|put (?:it|that card) into your hand)$", s)
	if m != null and str(_last(r, "CAST_EXILED").get("cards", "")) == "SHOWN":
		return _add(r, "SHOWN_PUT", {"cards": "ALL", "to": "EXILE" if m.get_string(1).to_lower().begins_with("exile") else "HAND"})
	## "If it's a land card or a creature card with mana value less than or equal to ..., you may put that card onto the battlefield."
	m = _m("^if it's an? (.+), you may put (?:that card|it) onto the battlefield( tapped)?$", s)
	if m != null and _is_top(r):
		var kind := OracleIr.PileWords._kind(r, "one " + m.get_string(1))
		if kind.is_empty() or not kind.has("filter"):
			return false
		kind["n"] = 1
		return _as_shown(r) and _add(r, "SHOWN_PUT", {"cards": "ALL", "pick": [kind], "may": true, "to": "BATTLEFIELD"}.merged({"tapped": true} if m.get_string(2) != "" else {}))
	return false


static func _is_top(r: OracleIr) -> bool:
	return not r._effects.is_empty() and str(r._effects[-1]["kind"]) in ["REVEAL_TOP", "PEEK_TOP", "SHOW"]


static func _exiled(r: OracleIr, s: String) -> bool:
	## "You may cast that card without paying its mana cost if the spell's mana value is less than or equal to the amount of life you gained this turn."
	var m := _m("^you may cast that card without paying its mana cost if (?:the spell's|its) mana value is (?:less than or equal to (.+)|(\\d+) or less)$", s)
	if m != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) in ["EXILE_UNTIL", "EXILE_TOP"]:
		var most: Variant = int(m.get_string(2)) if m.get_string(2) != "" else r._amount_phrase(m.get_string(1))
		return most != null and OracleIr.words_known(most) and _add(r, "CAST_EXILED", {"filter": {"limits": {"mv_max": most}} if most is Dictionary else {"mv_max": most}})
	if _m("^(?:otherwise|if you don't), put (?:it|that card) into your hand$", s) != null and not _last(r, "CAST_EXILED").is_empty() and not _last(r, "CAST_EXILED").has("cards"):
		return _add(r, "EXILED_REST", {"cards": "IT", "to": "HAND"})
	## "Then put the exiled instant and sorcery cards that weren't cast this way into your hand and the rest on the bottom of your library in a random order."
	m = _m("^then put the exiled (.+?) cards that weren't cast this way into your hand and the rest on the bottom of your library in a random order$", s)
	if m != null and not _last(r, "CAST_EXILED").is_empty():
		var kept := _cards(r, m.get_string(1).replace(" and ", " or "))
		return not kept.is_empty() and _add(r, "EXILED_REST", {"cards": "ALL", "filter": kept, "to": "HAND"}) and _add(r, "EXILED_REST", {"cards": "ALL", "to": "BOTTOM"})
	## "Creature cards exiled this way gain "You may cast ~ from exile as long as you control a Lukka planeswalker.""
	m = _m("^(?:(?:(.+?) )?cards exiled this way gain|for as long as it remains exiled, it has) \"you may cast ~ from exile as long as (.+?)\\.?\"$", s)
	if m != null and not _last(r, "EXILE_TOP").is_empty():
		var said := m.get_string(2)
		var it := _m("^you control an? ~ planeswalker$", said)
		var when := {"controls": {"type": "planeswalker", "subtype": _own_type(r), "controller": "SOURCE_CONTROLLER"}, "min": 1} if it != null else (
			{"spells_cast_min": 1} if _m("^you've cast another spell this turn$", said) != null else _cond(r, said.to_lower()))
		var which := _cards(r, m.get_string(1).to_lower()) if m.get_string(1) != "" else {}
		if when.is_empty() or (it != null and _own_type(r) == "") or (m.get_string(1) != "" and which.is_empty()):
			return false
		return _add(r, "PERMIT", {"until": "EXILED", "cast_only": true, "cond": when}.merged({"filter": which} if not which.is_empty() else {}))
	## "For each player, you may cast a card that player milled this way without paying its mana cost."
	if _m("^for each player, you may cast a card that player milled this way without paying its mana cost$", s) != null:
		return _add(r, "CAST_EXILED", {"cards": "MILLED", "any": true, "per_owner": true})
	## "Then copy each card exiled with ~. You may cast any number of the copies without paying their mana costs."
	if _m("^then copy each card exiled with ~$", s) != null:
		return _add(r, "COPY_CARD", {"cards": "WITH"})
	if _m("^you may cast any number of the copies without paying their mana costs$", s) != null and not _last(r, "COPY_CARD").is_empty():
		return _add(r, "CAST_EXILED", {"any": true})
	## "An opponent separates those cards into two piles. You may play lands and cast spells from one of those piles. If you cast a spell this way, ..."
	if _m("^an opponent separates those cards into two piles$", s) != null and not _last(r, "EXILE_TOP").is_empty():
		return _add(r, "SHOW_THOSE", {}) and _add(r, "SHOWN_PILES", {"split": "OPPONENT", "choose": "YOU"})
	if _m("^you may play lands and cast spells from one of those piles without paying their mana costs$", s) != null and not _last(r, "SHOWN_PILES").is_empty():
		return _add(r, "CAST_EXILED", {"cards": "SHOWN_PICKED", "any": true, "lands": true})
	## "Return an exiled card named Sengir Nosferatu to the battlefield under its owner's control."
	m = _m("^return an exiled card named (.+) to the battlefield under its owner's control$", s)
	if m != null and not m.get_string(1).contains("~"):
		return _add(r, "FROM_EXILE", {"filter": {"name": m.get_string(1).to_lower()}})
	return false


## The planeswalker type of the card being read ("a Lukka planeswalker" on Lukka is written with "~"): its first name.
static func _own_type(_r: OracleIr) -> String:
	return SubtypeDb.canonical(OracleIr.own_name.get_slice(",", 0).get_slice(" ", 0))


static func _spells(r: OracleIr, s: String) -> bool:
	## "If an artifact or creature spell is countered this way, put that card onto the battlefield under your control instead of into its owner's graveyard."
	var m := _m("^if an? (.+?) spell is countered this way, put that card onto the battlefield under your control instead of into its owner's graveyard$", s)
	if m != null and not _last(r, "COUNTER_SPELL").is_empty():
		var which := _cards(r, m.get_string(1))
		return not which.is_empty() and _give(_last(r, "COUNTER_SPELL"), "mine", which)
	## "If the spell is countered this way, exile it with three time counters on it instead of putting it into its owner's graveyard. If it doesn't
	## have suspend, it gains suspend."
	m = _m("^if (?:the|that) spell is countered this way, exile it with (\\w+) time counters on it instead of putting it into its owner's graveyard$", s)
	if m != null and not _last(r, "COUNTER_SPELL").is_empty() and OracleIr._num(m.get_string(1)) > 0:
		return _give(_last(r, "COUNTER_SPELL"), "suspend", OracleIr._num(m.get_string(1)))
	if _m("^if it doesn't have suspend, it gains suspend$", s) != null and _last(r, "COUNTER_SPELL").has("suspend"):
		return true
	## "If an ability of an artifact, creature, or planeswalker is countered this way, that permanent loses all abilities for as long as ~ remains ..."
	m = _m("^if an ability of an? (.+?) is countered this way, that permanent loses all abilities for as long as ~ remains on the battlefield$", s)
	if m != null and not _last(r, "COUNTER_SPELL").is_empty():
		var its := _things(r, m.get_string(1).replace(", or ", ", ").replace(", ", " or "))
		return not its.is_empty() and _add(r, "COUNTERED_SOURCE", {"do": "BLANK", "query": its})
	## "Copy it, then reselect the targets at random for the spell and the copy. The new targets can't be you or a permanent you control."
	if _m("^copy it, then reselect the targets at random for the spell and the copy, but not you or a permanent you control$", s) != null and not _last(r, "TAKE_SPELL").is_empty():
		var at := int(_last(r, "TAKE_SPELL").get("target", 0))
		return _add(r, "RANDOM_AIM", {"target": at, "copy": true})
	## "Its controller mills 1, 2, or 3 cards at random, then exiles cards from the top of their library until they exile a nonland card with a
	## different name than that spell. ..." (Tibalt's Trickery)
	m = _m("^its controller mills one to (\\w+) cards at random, then exiles cards from the top of their library until they exile a nonland card with a different name than that spell$", s)
	if m != null and not _last(r, "COUNTER_SPELL").is_empty():
		_give(_last(r, "COUNTER_SPELL"), "seat", true)
		return _add(r, "MILL", {"n": {"expr": "RANDOM", "min": 1, "max": OracleIr._num(m.get_string(1))}, "who": "COUNTERED_SEAT"}) \
			and _add(r, "EXILE_UNTIL", {"who": "COUNTERED_SEAT", "filter": {"not_type": "land", "not_named_as": "TARGET_%d" % int(_last_of(r, "COUNTER_SPELL").get("target", 0))}}) \
			and _add(r, "CAST_EXILED", {"who": "COUNTERED_SEAT"}) and _add(r, "EXILED_REST", {"cards": "ALL", "to": "BOTTOM"})
	return false


static func _last_of(r: OracleIr, kind: String) -> Dictionary:
	for i in range(r._effects.size() - 1, -1, -1):
		if str(r._effects[i]["kind"]) == kind:
			return r._effects[i]["params"]
	return {}


static func _give(p: Dictionary, key: String, v: Variant) -> bool:
	p[key] = v
	return true


## Reads `s` as other sentences would be, then lets its effects carry `keys` too.
static func _with(r: OracleIr, s: String, keys: Dictionary) -> bool:
	return OracleIr.HemWords.NookWords.BrimWords.CrestWords._with(r, s, keys)


static func _groups(r: OracleIr, s: String) -> bool:
	## "Choose up to two Soldiers you control. Put a +1/+1 counter on each of them."
	var m := _m("^choose up to (\\w+) ([^\"]+? you control)$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 1 and not m.get_string(2).contains("target"):
		var q := _things(r, m.get_string(2))
		return not q.is_empty() and _add(r, "DO_SOME", {"act": "PICK", "who": "CONTROLLER", "query": q, "n": OracleIr._num(m.get_string(1)), "bot": true})
	m = _m("^put (an?|two|three) (\\S+) counters? on each of them$", s)
	if m != null and str(_last(r, "DO_SOME").get("act", "")) == "PICK":
		return _add(r, "PUT_COUNTER", {"each": {"picked": true, "permanent": true}, "name": m.get_string(2), "n": maxi(1, OracleIr._num(m.get_string(1)))})
	## "~ deals damage to the player equal to the number of creatures tapped this way."
	if _m("^~ deals damage to (?:the|that) player equal to the number of creatures tapped this way$", s) != null and not _last(r, "TAP_EACH").is_empty() and r._that_player_who() != "":
		_last(r, "TAP_EACH")["tally"] = "tapped"
		return _add(r, "DEAL_DAMAGE", {"n": {"expr": "TALLY", "key": "tapped"}, "who": r._that_player_who()})
	## "Then for each kind of counter among creatures you control, put a counter of that kind on either of those tokens."
	m = _m("^then for each kind of counter among (.+?), put a counter of that kind on either of those tokens$", s)
	if m != null and not _last(r, "CREATE_TOKEN").is_empty():
		var over := _things(r, m.get_string(1))
		return not over.is_empty() and _add(r, "KINDS_OVER", {"query": over})
	## "If the token is an Aura, untap ~, then scry 2."
	m = _m("^if the token is an? (\\S+), (.+)$", s)
	if m != null and not _last(r, "CREATE_TOKEN").is_empty():
		var like := _things(r, m.get_string(1))
		if like.is_empty():
			return false
		return _with(r, m.get_string(2), {"if_cond": {"done": {"expr": "MADE", "query": like}, "min": 1}})
	## "Then each creature your opponents control gets -1/-1 until end of turn for each poison counter its controller has."
	m = _m("^then each creature your opponents control gets (-\\d+)/(-\\d+) until end of turn for each poison counter its controller has$", s)
	if m != null:
		return _add(r, "AS_PLAYERS", {"who": "EACH_OPPONENT", "link": "sick_%d" % r._effects.size(), "do": [{"kind": "PUMP", "params": {"as_seat": true, "each": {"type": "creature", "controller": "SOURCE_CONTROLLER"},
			"keywords": [], "duration": "END_OF_TURN", "power": {"expr": "POISON", "mult": int(m.get_string(1))}, "toughness": {"expr": "POISON", "mult": int(m.get_string(2))}}}]})
	## "When you do, put a +1/+1 counter on each creature you control other than ~ that shares a creature type with the exiled card."
	m = _m("^when you do, put an? (\\S+) counter on each creature you control other than ~ that shares a creature type with the exiled card$", s)
	if m != null and not _last(r, "EXILE_FROM").is_empty():
		return _add(r, "PUT_COUNTER", {"each": {"type": "creature", "controller": "SOURCE_CONTROLLER", "other": true, "kin_of": "EXILED"}, "name": m.get_string(1), "n": 1})
	## "Whenever any of those creatures deals combat damage to a player this combat, put a +1/+1 counter on it."
	m = _m("^whenever any of those creatures deals combat damage to a player this combat, put an? (\\S+) counter on it$", s)
	if m != null:
		for i in range(r._effects.size() - 1, -1, -1):
			var p: Dictionary = r._effects[i]["params"]
			if str(r._effects[i]["kind"]) == "PUMP" and p.has("each_target"):
				return _add(r, "PUMP", {"target": p["target"], "each_target": p["each_target"], "keywords": [], "duration": "END_OF_COMBAT", "watch": true,
					"grant_text": "Whenever ~ deals combat damage to a player, put a %s counter on it." % m.get_string(1)})
	## "return any number of other creature cards with total power X or less from your graveyard to the battlefield, where X is ~'s power"
	m = _m("^return any number of other creature cards with total power X or less from your graveyard to the battlefield, where X is ~'s power$", s)
	if m != null and r._event_on == "DIES":
		var worth: Variant = r._amount_phrase("~'s power")
		return worth != null and _add(r, "PICK_BY", {"from": "GRAVEYARD", "kinds": [{"q": {"type": "creature"}, "other": true, "any": true, "label": "a creature card"}], "total_power": worth, "to": "BATTLEFIELD"})
	return false


static func _seats(r: OracleIr, s: String) -> bool:
	## "Then each player who didn't discard a creature card this way loses 4 life."
	var m := _m("^then each player who didn't discard an? (.+?) card this way loses (\\d+) life$", s)
	if m != null and not _last(r, "DISCARD").is_empty():
		var kind := _cards(r, m.get_string(1))
		if kind.is_empty():
			return false
		var key := str(_last(r, "DISCARD").get_or_add("tally", "gone"))
		return _add(r, "SPARED_LOSE", {"tally": key, "query": kind, "n": int(m.get_string(2)), "who": "EACH_PLAYER"})
	## "Each player who discarded a card with the greatest mana value among cards discarded this way loses life equal to that mana value."
	if _m("^each player who discarded a card with the greatest mana value among cards discarded this way loses life equal to that mana value$", s) != null and not _last(r, "DISCARD").is_empty():
		return _add(r, "DEAREST_LOSE", {"tally": str(_last(r, "DISCARD").get_or_add("tally", "gone"))})
	## "That creature's controller may have ~ deal 1 damage to it."
	m = _m("^that creature's controller may have ~ deal (\\d+) damage to it$", s)
	if m != null and r._last_slot(range(r._targets.size()), ["PERMANENT"]) >= 0:
		var at := int(r._last_slot(range(r._targets.size()), ["PERMANENT"]))
		return _add(r, "AS_PLAYERS", {"who": "CONTROLLER_OF_TARGET_%d" % at, "link": "harm_%d" % r._effects.size(), "may": true, "bot": false,
			"prompt": "Have it deal %s damage to that creature?" % m.get_string(1), "do": [{"kind": "DEAL_DAMAGE", "params": {"n": int(m.get_string(1)), "target": at}}]})
	## "Each player who discarded a card this way may search their library for a basic land card, reveal it, put it into their hand, then shuffle."
	m = _m("^each player who (discarded a card|sacrificed a permanent) this way may (search their library for .+)$", s)
	if m != null and _last(r, "AS_PLAYERS").has("may") and not _last(r, "AS_PLAYERS").has("then"):
		var fxs := _read_for_seat(m.get_string(2))
		if fxs.is_empty():
			return false
		_last(r, "AS_PLAYERS")["then"] = fxs
		_last(r, "AS_PLAYERS")["check"] = true
		return true
	if _m("^then each player loses life and discards cards for each permanent they control but don't own$", s) != null:
		var borrowed := {"query": {"permanent": true, "controller": "SOURCE_CONTROLLER", "own": false}}
		return _add(r, "AS_PLAYERS", {"who": "EACH_PLAYER", "link": "borrow_%d" % r._effects.size(), "do": [{"kind": "LOSE_LIFE", "params": {"n": borrowed, "who": "CONTROLLER", "as_seat": true}},
			{"kind": "DISCARD", "params": {"n": borrowed.duplicate(true), "who": "CONTROLLER", "as_seat": true}}]})
	## "Each opponent who cast a spell this turn with the same name as that card loses 6 life."
	m = _m("^each opponent who cast a spell this turn with the same name as that card loses (\\d+) life$", s)
	if m != null and not _last(r, "FIND_IN").is_empty():
		return _add(r, "CASTERS_LOSE", {"n": int(m.get_string(1))})
	m = _m("^search your library for an? (.+?) card, which you reveal$", s)
	if m != null:
		var want := _cards(r, m.get_string(1))
		return not want.is_empty() and _add(r, "FIND_IN", {"who": "CONTROLLER", "filter": want, "reveal": true})
	## "Each opponent in turn order may buy off the top card of your library." (Protection Racket)
	if _m("^each opponent in turn order may buy off the top card of your library$", s) != null:
		return _add(r, "BUY_OFF", {})
	## "Exile cards from the top of your library one at a time until you take one or exile two with the same name." (Tainted Pact)
	if _m("^exile cards from the top of your library one at a time until you take one or exile two with the same name$", s) != null:
		return _add(r, "ONE_AT_A_TIME", {})
	## "Target opponent guesses whether a card with that name is in your hand. You may reveal your hand. If you do and your opponent guessed wrong, ..."
	if _m("^target opponent guesses whether a card with that name is in your hand$", s) != null and str(r._effects[-1]["kind"] if not r._effects.is_empty() else "") == "NAME_CARD":
		var who := r._add_target("PLAYER", {"opponent": true})
		return who >= 0 and _add(r, "GUESS_HAND", {"who": "TARGET_%d" % who})
	m = _m("^if you do and your opponent guessed wrong, (.+)$", s)
	if m != null and not _last(r, "SHOW_HAND").is_empty() and _last(r, "SHOW_HAND").has("if_link"):
		return _with(r, m.get_string(1), {"if_link": _last(r, "SHOW_HAND")["if_link"], "if_cond": {"done": {"expr": "GUESSED_WRONG"}, "min": 1}})
	## "Each player spares two Plains for each untapped white creature they tap. Destroy the other Plains." (Raiding Party)
	m = _m("^each player may tap untapped (.+?) they control and spares up to (\\w+) ([a-z]+) for each, then destroy the other \\3$", s)
	if m != null and OracleIr._num(m.get_string(2)) > 0:
		var taps := _things(r, m.get_string(1))
		var land := _things(r, m.get_string(3))
		return not taps.is_empty() and not land.is_empty() and _add(r, "SPARED_BY_TAPS", {"tap": taps, "query": land, "per": OracleIr._num(m.get_string(2))})
	return false


## What `text` says, for the player whose turn it is to do it (SeatEffects: as_seat), [] when it isn't understood.
static func _read_for_seat(text: String) -> Array:
	var sub := OracleIr.new()
	sub._no_event = true
	if not sub._clause(_as_you(text)) or sub._effects.is_empty() or not sub._targets.is_empty() or OracleIr.has_note(sub._effects):
		return []
	for f in sub._effects:
		(f["params"] as Dictionary)["as_seat"] = true
	return sub._effects


static func _as_you(text: String) -> String:
	return text.replace("their library", "your library").replace("their hand", "your hand").replace("they ", "you ")


static func _kicks(r: OracleIr, s: String) -> bool:
	## "Return target creature to its owner's hand. If ~ was kicked, put that permanent on the bottom of its owner's library instead."
	if _m("^if ~ was kicked, put (?:that permanent|that creature|it) on the bottom of its owner's library instead$", s) != null and str(_last(r, "MOVE_ZONE").get("to", "")) == "HAND" and _last(r, "MOVE_ZONE").has("target"):
		var at := int(_last(r, "MOVE_ZONE")["target"])
		return _instead(r, "kick_%d" % r._effects.size(), {"was_kicked": true}, {"kind": "TUCK", "params": {"target": at, "where": "bottom"}})
	## "Prevent the next 2 damage ... If ~ was kicked, prevent the next 4 damage that would be dealt to that permanent or player this turn instead."
	var m := _m("^if ~ was kicked, prevent the next (\\d+) damage that would be dealt to that permanent or player this turn instead$", s)
	if m != null and not _last(r, "PREVENT").is_empty():
		return _instead(r, "kick_%d" % r._effects.size(), {"was_kicked": true}, {"kind": "PREVENT", "params": _last(r, "PREVENT").duplicate(true).merged({"n": int(m.get_string(1))}, true)})
	return false


## The last effect only happens when `cond` doesn't hold, `other` when it does: asked once, before either.
static func _instead(r: OracleIr, key: String, cond: Dictionary, other: Dictionary) -> bool:
	OracleIr.LateWords._when(r._effects[-1], {"once": key, "is": cond, "yes": false})
	OracleIr.LateWords._when(other, {"once": key, "is": cond})
	r._effects.append(other)
	return true


static func _ones(r: OracleIr, s: String) -> bool:
	## "If that Equipment was attached to a creature, ~ deals 2 damage to that creature."
	var m := _m("^if that Equipment was attached to a creature, ~ deals (\\d+) damage to that creature$", s)
	if m != null and _last(r, "DESTROY").has("target"):
		var on := r._targets.size()
		r._targets.append({"id": on, "kind": "PERMANENT", "count": 1, "query": {"type": "creature"}, "chosen": true, "optional": true})
		r._effects.insert(r._effects.size() - 1, {"kind": "NOTE_HOST", "params": {"target": int(_last(r, "DESTROY")["target"]), "slot": on}})
		return _add(r, "DEAL_DAMAGE", {"n": int(m.get_string(1)), "target": on})
	## "Until end of combat, you don't lose this mana as steps end."
	if _m("^until end of combat, you don't lose this mana as steps(?: and phases)? end$", s) != null and _m("^(\\{R\\})+$", str(_last(r, "ADD_MANA").get("mana", ""))) != null:
		return _give(_last(r, "ADD_MANA"), "keep_combat", true)
	## "~ deals 10 damage to an opponent chosen at random"
	m = _m("^~ deals (\\d+) damage to an opponent chosen at random$", s)
	if m != null:
		var slot := r._targets.size()
		r._targets.append({"id": slot, "kind": "PLAYER", "count": 1, "chosen": true, "optional": true, "query": {"opponent": true}})
		return _add(r, "PICK_PLAYER", {"slot": slot, "opponent": true, "random": true}) and _add(r, "DEAL_DAMAGE", {"n": int(m.get_string(1)), "target": slot})
	## "If ~ and a creature named X are attacking, ... meld them into Y. It enters tapped and attacking."
	if _m("^it enters tapped and attacking$", s) != null and not _last(r, "MELD").is_empty():
		return _give(_last(r, "MELD"), "attacking", true)
	## "Untap the chosen permanents you control. Tap the chosen permanents you don't control."
	m = _m("^(un)?tap the chosen permanents you (control|don't control)$", s)
	if m != null and not r._targets.is_empty():
		for i in r._targets.size():
			r._effects.append({"kind": "UNTAP" if m.get_string(1) != "" else "TAP", "params": {"target": i, "if_target_matches": {"target": i,
				"query": {"controller": "SOURCE_CONTROLLER" if m.get_string(2).to_lower() == "control" else "OPPONENT"}}}})
		return true
	m = _m("^choose up to one target ([a-z]+), up to one target ([a-z]+), and up to one target ([a-z]+)$", s)
	if m != null:
		for i in 3:
			var one := _things(r, m.get_string(i + 1))
			if one.is_empty() or r._add_target("PERMANENT", one) < 0:
				return false
			r._targets[-1]["optional"] = true
		return true
	return false


static func amount(r: OracleIr, p: String) -> Variant:
	return MireWords.amount(r, p)


static func count(r: OracleIr, phrase: String) -> Variant:
	return MireWords.LarkWords.count(r, phrase)


static func condition(r: OracleIr, t: String) -> Dictionary:
	## "your life total is at least 10 greater than your starting life total"
	var m := _m("^your life total is at least (\\d+) greater than your starting life total$", t)
	if m != null:
		return {"life_over_start": int(m.get_string(1))}
	## "the number of other Caves you control plus the number of Cave cards in your graveyard is three or greater"
	m = _m("^the number of (.+? you control) plus the number of (.+? cards in your graveyard) is (\\w+) or greater$", t)
	if m != null and OracleIr._num(m.get_string(3)) > 0:
		var two: Array = [r._count_expr(m.get_string(1)), r._count_expr(m.get_string(2))]
		if two[0] == null or two[1] == null or not OracleIr.words_known(two):
			return {}
		return {"amount": {"expr": "SUM", "of": two}, "n_min": OracleIr._num(m.get_string(3))}
	if _m("^that creature's power is greater than ~'s power$", t) != null:
		var its: Variant = r._amount_phrase("that creature's power")
		var own: Variant = r._amount_phrase("~'s power")
		return {"done": {"expr": "MINUS", "of": [its, own]}, "min": 1} if its is Dictionary and own is Dictionary and OracleIr.words_known([its, own]) else {}
	return MireWords.condition(r, t)


static func header(r: OracleIr, h: String) -> Dictionary:
	return MireWords.LarkWords.header(r, h)


static func line(def: CardDefinition, t: String) -> Array:
	return MireWords.LarkWords.line(def, t)


## Kinds of cards picked among others that PileWords doesn't know -> {n, filter}; {} when it isn't one of them.
static func card_phrase(r: OracleIr, t: String) -> Dictionary:
	var m := _m("^(an?|one|up to one) ((?:\\S+ )*?)card that (shares|doesn't share) a creature type with (that creature|enchanted creature|the sacrificed creature|a creature you control)$", t)
	if m != null:
		var f := _cards(r, m.get_string(2).strip_edges()) if m.get_string(2) != "" else {}
		var whom := m.get_string(4).to_lower()
		var of: String = {"that creature": "EVENT", "enchanted creature": "HOST", "the sacrificed creature": "SACRIFICED", "a creature you control": "YOURS"}[whom]
		if (m.get_string(2) != "" and f.is_empty()) or (of == "EVENT" and r._event_on == ""):
			return {}
		f["kin_of" if m.get_string(3).to_lower() == "shares" else "not_kin_of"] = of
		return {"n": 1, "filter": f}.merged({"up_to": true} if m.get_string(1).to_lower() == "up to one" else {})
	## "a land card or a card with {X} in its mana cost"
	m = _m("^(an?|one) (\\S+) card or a card with \\{X\\} in its mana cost$", t)
	if m != null:
		var kind := _cards(r, m.get_string(2))
		return {"n": 1, "filter": {"any": [kind, {"has_x": true}]}} if not kind.is_empty() else {}
	## "a creature card with greater mana value", "a nonlegendary creature card with lesser mana value" (than what was just exiled or sacrificed)
	m = _m("^(an?|one) (.+?) card with (greater|lesser) mana value$", t)
	if m != null:
		var like := _cards(r, m.get_string(2))
		var gone: Variant = _gone_mv(r)
		if like.is_empty() or gone == null:
			return {}
		var by: Dictionary = (gone as Dictionary).duplicate(true)
		by["add"] = 1 if m.get_string(3).to_lower() == "greater" else -1
		like["limits"] = {"mv_min" if m.get_string(3).to_lower() == "greater" else "mv_max": by}
		return {"n": 1, "filter": like}
	## "a permanent card that shares a card type with the sacrificed permanent"
	if _m("^(?:an?|one) permanent card that shares a card type with the sacrificed permanent$", t) != null:
		return {"n": 1, "filter": {"permanent": true, "like_gone": true}}
	return {}


## The mana value of what was exiled or sacrificed just before, null when nothing was.
static func _gone_mv(r: OracleIr) -> Variant:
	for i in range(r._effects.size() - 1, -1, -1):
		match str(r._effects[i]["kind"]):
			"SACRIFICE":
				return {"expr": "SACRIFICED_MV"}
			"PAY_OPTIONAL":
				return {"expr": "SACRIFICED_MV"} if str(r._effects[i]["params"]).contains("sacrifice") else null
			"MOVE_ZONE":
				return {"expr": "EXILED_MV"} if str(r._effects[i]["params"].get("to", "")) == "EXILE" else null
	return null
