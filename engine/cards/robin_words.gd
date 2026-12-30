extends RefCounted
## Oracle text about what each player or each creature gets out of one sentence ("for each player, ..."), about what was milled, played or paid
## this turn, and about cards that come back later. Asked by FinchWords after its own; what it writes is done by RobinEffects
## (abilities/robin_effects.gd).
## No class_name: preload it (FinchWords.RobinWords).

const SwiftWords := preload("res://engine/cards/swift_words.gd")

## [text that shows it's there, what it's found by, the plainer words] (ExtraWords.said_plainly)
const TEXT_SAME := [
	["sacrifice another creature or an artifact", "you may sacrifice another creature or an artifact", "you may sacrifice another creature or artifact"],
	["acrifice another creature or an artifact:", "acrifice another creature or an artifact:", "acrifice an artifact or another creature:"],

	["exile them, then create that many", "exile them, then create that many ([^.]+? token)s\\. Then shuffle\\.", "exile them, then shuffle. Create a $1 for each card exiled this way."],
	["They each deal damage equal to their power", "(Up to two target creatures you control each get [^.]+\\. )They each deal damage", "$1Those creatures each deal damage"],
	["this effect doesn't affect combat damage", "Prevent all combat damage that would be dealt this turn\\. If ~'s additional cost was paid, this effect doesn't affect combat damage that would be dealt by (\\w+) creatures\\.",
		"If ~'s additional cost wasn't paid, prevent all combat damage that would be dealt this turn. If ~'s additional cost was paid, prevent all combat damage that would be dealt this turn by non$1 creatures."],
	["choose up to that many creatures tapped this way", "Tap all creatures target player controls\\. You may pay any amount of \\{E\\}\\. If you do, choose up to that many creatures tapped this way\\. Put a stun counter on each of them\\.",
		"Tap all creatures target player controls, then pay any amount of {E} to stun that many of them."],
	["You may tap any number of untapped", "You may tap any number of untapped ([^.]+? you control)\\. If you do, put (an? \\S+ counter) on each of those \\w+\\.",
		"Tap any number of untapped $1. Put $2 on each creature tapped this way."],
	["Reveal a number of cards from the top of your library equal to", "Reveal a number of cards from the top of your library equal to ([^.]+)\\.", "Reveal the top X cards of your library, where X is $1."],
	["create a Treasure token. Until end of turn, you may cast a spell from among those cards", "(If a land card was milled this way, create a Treasure token\\.) (Until end of turn, you may cast a spell from among those cards\\.)", "$2 $1"],
	["was spent to cast ~, and creatures you control", "Creatures (your opponents control [^.]+? until end of turn) if (\\{\\w\\}) was spent to cast ~, and (creatures you control [^.]+? until end of turn) if (\\{\\w\\}) was spent to cast ~\\.",
		"If $2 was spent to cast ~, creatures $1. If $4 was spent to cast ~, $3."],
	["token if you don't control", "(create [^.]+? token) if (you don't control an? \\w+)\\. Otherwise,", "if $2, $1. Otherwise,"],
	["from their graveyard. Exile the chosen cards", "You choose an? ([^.]+?) card from it, then choose an? \\1 card from their graveyard\\. Exile the chosen cards\\.",
		"You choose a $1 card from it. Exile that card. Then exile a $1 card of your choice from that player's graveyard."],
	["tapped and attacking with a finality counter on it", "(return target creature card from your graveyard to the battlefield) tapped and attacking with an? (\\w+) counter on it", "$1 with a $2 counter on it. It's tapped and attacking"],
	["If you control Equipment named", "If you control Equipment named ~, ([^.,]+), and ([^.,]+), create ([^.]+? token)\\. Attach those Equipment to it\\.", "With ~, $1 and $2 together, create $3 and attach them to it."],
	["from the battlefield and all", "Exile all ([^.]+?) from the battlefield and all ([^.]+?) from all graveyards\\.", "Exile all $1. Exile all $2 from all graveyards."],
	["to its owner's hand and up to one creature card milled this way", "Return ~ to its owner's hand and up to one creature card milled this way to the battlefield under your control\\.",
		"Return ~ to its owner's hand. Put up to one creature card milled this way onto the battlefield under your control."],
	["If you don't draw a card this way", "Draw a card if it's an artifact card\\. If you don't draw a card this way,", "If it's an artifact card, draw a card. Otherwise,"],
	["ntil end of turn, target creature you control gets +X/+0 and", "until end of turn, (target creature you control gets \\+X/\\+0) and (target creature an opponent controls gets -0/-X), where",
		"$1 until end of turn and $2 until end of turn, where"],
	["on that creature for each card you've discarded this turn", "Then put a (\\S+) counter on that creature for each card you've discarded this turn\\.", "Then put X $1 counters on that creature, where X is the number of cards you've discarded this turn."],
	["counters on it to target opponent. They gain control of ~", "It deals damage equal to the number of (\\w+) counters on it to target opponent\\. They gain control of ~\\.",
		"~ deals damage to target opponent equal to the number of $1 counters on ~. That player gains control of ~."],
	["next cast an instant spell, cast a sorcery spell, or activate", "next cast an instant spell, cast a sorcery spell, or activate", "next cast an instant or sorcery spell or activate"],
	["count the number of +1/+1 counters on creatures you control", "count the number of (\\S+) counters on creatures you control\\. Creatures your opponents control with power less than or equal to that number can't block this turn\\.",
		"creatures your opponents control with power X or less can't block this turn, where X is the number of $1 counters on creatures you control."],
	["instead exile the chosen creature", "choose (target [^.]+?)\\. Exile that creature until ~ leaves the battlefield\\. (If [^.]+?, instead exile) the chosen creature\\.", "exile $1 until ~ leaves the battlefield. $2 that creature."],
	["tap all untapped", "(tap all untapped \\w+ that player controls) and ~ deals X damage to the player, where X is the number of \\w+ tapped this way\\.", "$1, then ~ deals that player damage equal to their number."],
	["If one or more +1/+1 counters are moved this way", "Move all (\\S+) counters from (target land you control) onto (target creature)\\. If one or more \\1 counters are moved this way, you gain that much life and draw a card\\.",
		"Move all $1 counters from $2 onto $3. You gain life equal to the number of counters moved this way, and you draw a card if that's at least one."],
	["from each of two creatures you control. If you do", "you may remove an? (\\S+) counter from each of (\\w+) creatures you control\\. If you do, ([^.]+\\.)", "you may remove $1 counters from $2 creatures you control, one each, to $3"],
	["damage to each other opponent", "until end of turn, whenever (?:he|she|it|~) deals combat damage to an opponent, (?:he|she|it|~) deals that much damage to each other opponent\\.",
		"~ gains \"Whenever ~ deals combat damage to an opponent, ~ deals that much damage to each other opponent\" until end of turn."],
	["by paying {E} rather than paying their mana costs", "You may cast (creature) spells with mana value (\\d+) or less by paying \\{E\\} rather than paying their mana costs\\. If you cast a spell this way, you may cast it as though it had flash\\.",
		"You may pay {E} for a $1 spell with mana value $2 or less instead of its mana cost, and then cast it as though it had flash."],
	["spend colorless mana as though it were mana of any color to cast that spell", "and you may spend colorless mana as though it were mana of any color to cast that spell", "and colorless mana can be spent as though it were mana of any color to cast it"],
	["seven or more verse counters", "If it had (\\w+) or more (\\w+) counters on it, take an extra turn after this one", "If ~ left with $1 or more $2 counters on it, take an extra turn after this one"],
	["Until your next turn, you and planeswalkers you control gain protection from that player", "Until your next turn, you and planeswalkers you control gain protection from that player\\.",
		"Until your next turn, you gain protection from that player. Your planeswalkers gain it too."],
	["Put that card onto the battlefield under your control. Then that player shuffles", "for an artifact, creature, enchantment, or land card\\. Put that card onto", "for an artifact, creature, enchantment, or land card and put that card onto"],
	["Choose target noncreature spell an opponent controls. That player may exile it", "Choose (target noncreature spell an opponent controls)\\. That player may exile it\\. If they don't, (you may cast [^.]+)\\.",
		"The controller of $1 may exile it, or else $2."],
	["puts the bottom card of their library into their graveyard. If it's", "Target player puts the bottom card of their library into their graveyard\\. If it's", "The bottom card of target player's library is put into their graveyard. If it's"],
	["Otherwise, tap it.", "(If it entered under your control, [^.]+\\.) Otherwise, tap it\\.", "$1 Otherwise, tap what came back."],
	["if it attacked or blocked since your last upkeep", "put a (\\S+) counter on enchanted creature if it attacked or blocked since your last upkeep\\. Otherwise, remove a \\1 counter from it\\.",
		"if enchanted creature attacked or blocked since your last upkeep, put a $1 counter on enchanted creature. Otherwise, remove a $1 counter from enchanted creature."],
	["This turn, when target creature you control attacks and isn't blocked", "This turn, when (target creature you control) attacks and isn't blocked, you may gain life equal to its power\\. If you do, it assigns no combat damage this turn\\.",
		"Should $1 attack this turn and not be blocked, you may gain life equal to its power and have it assign no combat damage this turn."],
	["choose to put those cards into your hand", "(Target opponent) may choose to put those cards into your hand\\. If they don't, put those cards into your graveyard and draw (\\w+) cards\\.",
		"$1 may let you put those cards into your hand. If they don't, put those cards into your graveyard and draw $2 cards."],
	["life, untap ~, and transform it", "you gain (\\d+) life, untap ~, and transform it\\.", "untap and transform ~ and gain $1 life."],
	["then faces a villainous choice — They lose", "('s owner shuffles it into their library), then faces a villainous choice — They lose (\\d+) life, or they shuffle another creature they own into their library\\.",
		"$1, then makes a villainous choice between losing $2 life and shuffling another creature they own into it."],
	["that player creates a tapped", "(?:that attacking player|that player) creates (.+?) that's attacking that opponent\\.", "that player creates $1 that's attacking the player it's about."],
	["that attacking player creates a tapped", "(?:that attacking player|that player) creates (.+?) that's attacking that opponent\\.", "that player creates $1 that's attacking the player it's about."],
	["Whenever a creature dealt damage by that creature dies this turn", "Whenever a creature dealt damage by that creature dies this turn, ", "For each creature that dies this turn after being dealt damage by that creature, "],
	["put a commander you own from the command zone onto the battlefield", "you may (put a commander you own from the command zone onto the battlefield)\\. It gains haste\\. Return it to the command zone at the beginning of the next end step\\.",
		"$1 with haste if you like, and return it to the command zone at the beginning of the next end step."],
	["chooses a permanent they control and returns it to its owner's hand", "(Target opponent) chooses (a permanent they control) and returns it to its owner's hand\\.", "$1 returns $2 to its owner's hand."],
	["where X is the number of card types the discarded card has", "where X is the number of card types the discarded card has", "where X is the number of card types of the card discarded for this"],
	["instant and/or sorcery spells from among the revealed cards instead of one", "(?s)You may cast an instant or sorcery spell from among them without paying its mana cost\\.(.*?)\\n(?:Spell mastery — )?If there are two or more instant and/or sorcery cards in your graveyard, you may cast up to two instant and/or sorcery spells from among the revealed cards instead of one\\.",
		"You may cast an instant or sorcery spell from among them without paying its mana cost, or up to two with spell mastery.$1"],
	["to a permanent or player this turn", "where X is the greatest amount of damage dealt by a source to a permanent or player this turn", "where X is the most damage a source dealt to something this turn"],
	["put a stun counter on the chosen creature", "choose (target [^.]+?)\\. Tap it, then you may ([^.]+)\\. If you do, put a stun counter on the chosen creature\\.", "tap $1. Then you may $2. If you do, put a stun counter on that creature."],
	["sacrifice it. If you do, return those cards to the battlefield", "exiled with ~, sacrifice it\\. If you do, return those cards to the battlefield under their owner's control\\.",
		"exiled with ~, sacrifice it. If you do, return each card exiled with ~ to the battlefield under its owner's control."],
	["Until end of turn, target creature gains \"", "Until end of turn, target creature gains (\"[^\"]+\") and it can't be blocked this turn\\.", "Target creature gains $1 until end of turn and can't be blocked this turn."],
	["that attacking player creates", "that attacking player creates", "that player creates"],
	["they may tap that permanent. If they don't, you ", "they may tap that permanent\\. If they don't, you ", "unless they tap that permanent, "],
	["except it's not legendary", "create a token that's a copy of that artifact or creature, except it's not legendary", "create a nonlegendary token copy of that permanent"],
	["When ~ leaves the battlefield this turn, destroy that creature", "When ~ leaves the battlefield this turn, destroy that creature\\. A creature destroyed this way can't be regenerated\\.",
		"That creature is destroyed for good should ~ leave the battlefield this turn."],
	["return the first card to the battlefield", "return the first card to the battlefield", "return that card to the battlefield"],
	["Then that player mills X cards", "(from an opponent's graveyard onto the battlefield tapped under your control\\.) Then that player mills X cards\\.", "$1 Its owner mills X cards."],
	["then repeats this process for an artifact", "then repeats this process for an artifact, an enchantment, and a land\\.",
		"then returns an artifact they control to its owner's hand, then returns an enchantment they control to its owner's hand, then returns a land they control to its owner's hand."],
	["hasn't been chosen this turn. Create a creature token with those", "hasn't been chosen this turn\\. Create a creature token with those characteristics", "hasn't been chosen this turn"],
	["hite Fox with vigilance", "2/2 white Fox with vigilance", "Create a 2/2 white Fox creature token with vigilance"],
	["lue Moonfolk with flying", "1/2 blue Moonfolk with flying", "Create a 1/2 blue Moonfolk creature token with flying"],
	["lack Rat with lifelink", "1/1 black Rat with lifelink", "Create a 1/1 black Rat creature token with lifelink"],
	["untap all creatures, then those creatures phase out", "untap all creatures, then those creatures phase out until ~ leaves the battlefield\\. Put a (\\w+) counter on ~ for each creature that phased out this way\\.",
		"untap all creatures and phase them out until ~ leaves the battlefield, with a $1 counter on ~ for each."],
	["then sacrifices all", "Each player exiles all (\\w+) cards from their graveyard, then sacrifices all \\1s they control, then puts all cards they exiled this way onto the battlefield\\.",
		"Each player trades all $1s they control for all $1 cards in their graveyard."],
	["This ability can't be copied and X can't be 0", "This ability can't be copied and X can't be 0\\.", "X can't be 0. This ability can't be copied."],
	["any target other than that permanent", "~ deals damage equal to the excess to any target other than that permanent", "~ deals that much damage to any target other than that permanent"],
	["Whenever a card is drawn this way", "Draw a card, then each other player may draw a card\\. Whenever a card is drawn this way, ~ deals (\\d+) damage to target opponent chosen at random from among your opponents\\.",
		"Everybody may draw a card, and each of those makes ~ deal $1 damage to a random opponent."],
	["For each of those cards that has the same mana value as another", "Reveal up to (\\w+) nonland cards from your hand\\. For each of those cards that has the same mana value as another card revealed this way, create a Treasure token\\.",
		"Reveal up to $1 nonland cards from your hand to create a Treasure token for each that shares its mana value with another."],
	["ou may cast those cards without paying their mana costs", "For each player, search that player's library for a nonland card and exile it, then that player shuffles\\. You may cast those cards without paying their mana costs\\.",
		"You may cast a nonland card from each player's library without paying its mana cost, then they shuffle."],
	["each secretly choose a creature that player controls", "you and target opponent each secretly choose a creature that player controls\\. Then those choices are revealed, and that player sacrifices those creatures\\.",
		"target opponent sacrifices a creature you secretly choose and one they secretly choose."],
	["each player reveals the top card of their library. ~ enters with X", "each player reveals the top card of their library\\. ~ enters with X (\\S+) counters on it, where X is the total mana value of all cards revealed this way\\.",
		"~ enters with $1 counters for the mana values on top of all libraries."],
	["You choose a card revealed this way. That player puts", "Target player reveals their hand and the top card of their library\\. You choose a card revealed this way\\. That player puts the chosen card on the bottom of their library\\.",
		"Target player puts a card you choose from their hand or the top of their library on the bottom of their library."],
	["Then that player reveals their hand and discards a card of your choice", "Reveal your hand and discard a card of target opponent's choice\\. Then that player reveals their hand and discards a card of your choice\\.",
		"You and target opponent choose a card in each other's hand to be discarded, yours first."],
	["repeat this process", "that player exiles the top (\\w+) cards of their library\\. If two or more of those cards have the same name, repeat this process\\.", "that player exiles $1 cards from the top of their library until no two at once share a name."],
	["For each opponent, you mill a card", "For each opponent, you mill a card, then return that card from your graveyard to your hand unless that player pays (\\d+) life\\.", "For each opponent, mill a card you keep unless they pay $1 life."],
	["or untap all tapped permanents of that type", "Choose ([a-z, ]+)\\. Tap all untapped permanents of the chosen type target player controls, or untap all tapped permanents of that type that player controls\\.",
		"Tap or untap all of target player's permanents of one type: $1."],
	["Return that card and the sacrificed card to the battlefield", "Choose (target creature card in your graveyard)\\. Return that card and the sacrificed card to the battlefield under your control at the beginning of your next upkeep\\.",
		"Both $1 and the sacrificed card come back under your control as your next upkeep begins."],
	["Those players exchange control of those creatures", "Choose any number of creatures target player controls\\. Choose the same number of creatures another target player controls\\. Those players exchange control of those creatures\\.",
		"Two target players swap as many of their creatures as you choose."],
	["Then each player chooses one of their piles at random", "Starting with you, each player separates all permanents they control into three piles\\. Then each player chooses one of their piles at random and sacrifices those permanents\\.",
		"Each player makes three piles of the permanents they control and sacrifices a random one."],
	["choose a creature you control and an opponent. Flip a coin", "choose a creature you control and an opponent\\. Flip a coin\\. If you lose the flip, that opponent gains control of that creature\\.",
		"flip a coin for a creature you control: an opponent of your choice gains control of it if you lose."],
	["may choose a creature they control and have ~ deal that damage to it instead", "~ deals X damage to (target player or planeswalker)\\. That player or that planeswalker's controller may choose a creature they control and have ~ deal that damage to it instead\\.",
		"~ deals X damage to $1, or to a creature of theirs if they'd rather."],
	["If you put +1/+1 counters on five Dragons this way", "for each color, put a \\+1/\\+1 counter on a Dragon you control of that color\\. If you put \\+1/\\+1 counters on five Dragons this way, you win the game\\.",
		"put a +1/+1 counter on a Dragon of each color and win the game if that's five Dragons."],
	["Then if ~ has no egg counters on it, return it", "if ~ is exiled with an? (\\w+) counter on it, remove an? \\1 counter from it\\. Then if ~ has no \\1 counters on it, return it to the battlefield\\.", "if ~ is in exile with an $1 counter on it, remove one, and it hatches with the last."],
	["put a number of +1/+1 counters on that creature equal to the difference", "for each creature you control with power greater than that creature's base power, put a number of (\\S+) counters on that creature equal to the difference\\.",
		"each creature you control gets as many $1 counters as its power is above its base power."],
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


## The number of the last target that's a permanent, -1 when there is none.
static func _it(r: OracleIr) -> int:
	return int(r._last_slot(range(r._targets.size()), ["PERMANENT"]))


## A target found by those words: its slot, -1 when they aren't read.
static func _aim(r: OracleIr, words: String) -> int:
	var t0 := r._targets.size()
	if r._target(words) >= 0 and r._targets.size() == t0 + 1:
		return t0
	r._targets.resize(t0)
	## (a card in a graveyard: read by the sentence that exiles it)
	if words.contains("graveyard"):
		var e0 := r._effects.size()
		if _said(r, "exile " + words.replace(" in your graveyard", " from your graveyard")) and r._targets.size() == t0 + 1 and r._effects.size() == e0 + 1:
			r._effects.resize(e0)
			return t0
		r._effects.resize(e0)
		r._targets.resize(t0)
	return -1


## Effects read on their own, as part of what `r` is reading: [] when they aren't, or when they'd need targets of their own.
static func _inner(r: OracleIr, text: String, about_player: bool = false) -> Array:
	var one := OracleIr.new()
	r._context_to(one)
	one._player_event = one._player_event or about_player
	return one._effects if one._read_effects(text) and one._targets.is_empty() and not one._effects.is_empty() and not OracleIr.has_note({"e": one._effects}) else []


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


## A line read as a plainer one, [] when that isn't one whole ability.
static func _plain(def: CardDefinition, text: String) -> Array:
	var got := OracleIr._read_clean(def, text)
	return got if got.size() == 1 and not OracleIr.has_note(got) else []


static func _as_enters(effects: Array) -> Dictionary:
	return {"kind": "TRIGGERED", "costs": [], "targets": [], "restrictions": [], "trigger": {"on": "AS_ENTERS"}, "effects": effects}


static func sentence(r: OracleIr, s: String) -> bool:
	return _whole(r, s) or _pairs(r, s) or _short(r, s) or SwiftWords.sentence(r, s)


## What stands in the last target slot that is a player, -1 when there is none.
static func _seat_slot(r: OracleIr) -> int:
	return int(r._last_slot(range(r._targets.size()), ["PLAYER"]))


## A link of its own for something that may or may not be done, the one "If you do" asks for.
static func _next_link(r: OracleIr) -> String:
	r._pay_links += 1
	return "paid_%d" % r._pay_links


## A rule about the number of something: done only while it's at least that.
static func _done(amount: Dictionary, least: int = 1) -> Dictionary:
	return {"done": amount, "min": least}


# --- Sentences TEXT_SAME made one of several ------------------------------------------------------------------------------------

static func _whole(r: OracleIr, s: String) -> bool:
	var m := _m("^tap all creatures target player controls, then pay any amount of \\{e\\} to stun that many of them$", s)
	if m != null:
		var hit := _aim(r, "target player")
		return hit >= 0 and _add(r, "STUN_SOME", {"target": hit})
	## "With ~, Sword of Kaldra and Shield of Kaldra together, create Kaldra, ... and attach them to it."
	m = _m("^with ~, (.+?) and (.+?) together, (create .+?) and attach them to it$", s)
	if m != null:
		var set_of := [OracleIr.own_full, m.get_string(1), m.get_string(2)]
		var all := {"every": set_of.map(func(n: String) -> Dictionary: return {"controls": {"name": n.to_lower(), "subtype": "Equipment", "controller": "SOURCE_CONTROLLER"}, "min": 1})}
		return OracleIr.own_full != "" and _said(r, m.get_string(3), all) and _add(r, "ATTACH_SET", {"names": set_of.map(func(n: String) -> String: return n.to_lower()), "if_cond": all.duplicate(true)})
	m = _m("^untap all creatures and phase them out until ~ leaves the battlefield, with an? (\\w+) counter on ~ for each$", s)
	if m != null:
		var here := {"self_zone": ["BATTLEFIELD"]}
		return _add(r, "UNTAP_EACH", {"query": {"type": "creature"}}) and _add(r, "NOTE_AMOUNT", {"key": "phased", "n": {"query": {"type": "creature", "controller": "ANY"}}}) \
			and _add(r, "PHASE_OUT", {"each": {"type": "creature"}, "held": "SOURCE", "if_cond": here}) \
			and _add(r, "PUT_COUNTER", {"self": true, "name": m.get_string(1).to_lower(), "n": {"expr": "NOTED", "key": "phased"}, "if_cond": here.duplicate(true)})
	m = _m("^each player trades all (\\w+)s they control for all \\1 cards in their graveyard$", s)
	if m != null:
		var kind := _things(r, m.get_string(1))
		return not kind.is_empty() and OracleIr.words_known(kind) and _add(r, "TRADE_DEAD", {"query": kind})
	m = _m("^everybody may draw a card, and each of those makes ~ deal (\\d+) damage to a random opponent$", s)
	if m != null:
		return _add(r, "RICHES", {"ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "restrictions": [],
			"targets": [{"id": 0, "kind": "PLAYER", "count": 1, "query": {"opponent": true}, "random": true}],
			"effects": [{"kind": "DEAL_DAMAGE", "params": {"n": int(m.get_string(1)), "target": 0}}]}})
	m = _m("^reveal up to (\\w+) nonland cards from your hand to create a treasure token for each that shares its mana value with another$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _add(r, "SHOW_PAIRS", {"n": OracleIr._num(m.get_string(1)), "query": {"not_type": "land"}, "key": "pairs"}) \
			and _add(r, "CREATE_TOKEN", {"token": "treasure", "count": {"expr": "NOTED", "key": "pairs"}, "tapped": false})
	m = _m("^you may cast an? (\\w+) card from each player's library without paying its mana cost, then they shuffle$", s)
	if m != null:
		var hunt := _cards(r, m.get_string(1))
		return not hunt.is_empty() and _add(r, "RAID_LIBRARIES", {"query": hunt}) and _add(r, "CAST_EXILED", {"cards": "PICKED", "any": true})
	if _m("^target opponent sacrifices a creature you secretly choose and one they secretly choose$", s) != null:
		var prey := _aim(r, "target opponent")
		return prey >= 0 and _add(r, "SECRET_PAIR", {"target": prey})
	m = _m("^~ enters with (\\S+) counters for the mana values on top of all libraries$", s)
	if m != null:
		return _add(r, "TOPS_FEED", {"name": m.get_string(1)})
	if _m("^target player puts a card you choose from their hand or the top of their library on the bottom of their library$", s) != null:
		var bare := _aim(r, "target player")
		return bare >= 0 and _add(r, "EPISODE", {"target": bare})
	if _m("^you and target opponent choose a card in each other's hand to be discarded, yours first$", s) != null:
		var foe := _aim(r, "target opponent")
		return foe >= 0 and _add(r, "PICKED_LOSS", {"whose": "CONTROLLER", "by": "TARGET_%d" % foe}) and _add(r, "PICKED_LOSS", {"whose": "TARGET_%d" % foe, "by": "CONTROLLER"})
	m = _m("^that player exiles (\\w+) cards from the top of their library until no two at once share a name$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _add(r, "SCALPEL", {"n": OracleIr._num(m.get_string(1)), "who": r._that_player_who()})
	m = _m("^for each opponent, mill a card you keep unless they pay (\\d+) life$", s)
	if m != null:
		return _add(r, "MILL_TOLL", {"life": int(m.get_string(1))})
	m = _m("^tap or untap all of target player's permanents of one type: ([a-z]+), ([a-z]+), or ([a-z]+)$", s)
	if m != null:
		var them := _aim(r, "target player")
		return them >= 0 and _add(r, "TYPE_TURN", {"target": them, "types": [1, 2, 3].map(func(i: int) -> String: return m.get_string(i).to_lower())})

	if _m("^two target players swap as many of their creatures as you choose$", s) != null:
		var a := r._add_target("PLAYER", {})
		var b := r._add_target("PLAYER", {})
		return a >= 0 and b >= 0 and _add(r, "SWAP_HERDS", {"a": a, "b": b})
	if _m("^each player makes three piles of the permanents they control and sacrifices a random one$", s) != null:
		return _add(r, "THREE_PILES", {})
	if _m("^flip a coin for a creature you control: an opponent of your choice gains control of it if you lose$", s) != null:
		return _add(r, "RISKY", {})
	m = _m("^~ deals x damage to (target player or planeswalker), or to a creature of theirs if they'd rather$", s)
	if m != null:
		var at := _aim(r, m.get_string(1))
		return at >= 0 and _add(r, "DEFLECTED", {"n": r._amt("x"), "target": at})
	m = _m("^both (target creature card in your graveyard) and the sacrificed card come back under your control as your next upkeep begins$", s)
	if m != null:
		var both := _aim(r, m.get_string(1))
		return both >= 0 and _add(r, "NOTE_GIVEN", {}) and _add(r, "LATER", {"step": "UPKEEP", "whose": "YOURS", "ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [],
			"targets": r._targets.duplicate(true), "restrictions": [], "effects": [{"kind": "RESCUED", "params": {"target": both}}]}})
	if _m("^put a \\+1/\\+1 counter on a dragon of each color and win the game if that's five dragons$", s) != null:
		return _add(r, "FIVE_HUES", {"subtype": "Dragon"})
	m = _m("^stack (\\w+) cards from your graveyard on top of your library$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _add(r, "YARD_ON_TOP", {"n": OracleIr._num(m.get_string(1))})
	m = _m("^each creature you control gets as many (\\S+) counters as its power is above its base power$", s)
	if m != null:
		return _add(r, "OVER_BASE", {"name": m.get_string(1)})
	if _m("^create a nonlegendary token copy of that permanent$", s) != null and str(r._event_on) == "SPELL_CAST":
		return _add(r, "COPY_AIMED", {"query": {"type_any": ["artifact", "creature"], "controller": "SOURCE_CONTROLLER"}, "except": r._copy_exceptions("isn't legendary")})
	return false


# --- Two sentences, or one about what the one before did ------------------------------------------------------------------------

static func _pairs(r: OracleIr, s: String) -> bool:
	## "Exile the top two cards of your library. If ~'s additional cost was paid, exile the top three cards instead."
	var m := _m("^(?:if (.+?), )?exile the top (\\w+) cards instead$", s)
	if m != null and m.get_string(1) != "" and _last(r, "EXILE_TOP").get("n") is int:
		var more := r._condition(m.get_string(1))
		if more.is_empty() or OracleIr._num(m.get_string(2)) <= 0:
			return false
		_last(r, "EXILE_TOP")["n"] = {"expr": "COND_PICK", "cond": more, "yes": OracleIr._num(m.get_string(2)), "no": int(_last(r, "EXILE_TOP")["n"])}
		return true
	## "They may play those cards until the end of their next turn.": who just exiled them
	if _m("^they may play those cards until the end of their next turn$", s) != null and _last(r, "AS_PLAYERS").get("do") is Array:
		var does: Array = _last(r, "AS_PLAYERS")["do"]
		if does.size() != 1 or str(does[0]["kind"]) != "EXILE_TOP":
			return false
		does.append({"kind": "PERMIT", "params": {"until": "NEXT_TURN", "as_seat": true}})
		return true
	## "Put a +1/+1 counter on each creature tapped this way."
	m = _m("^put an? (\\S+) counter on each \\w+ tapped this way$", s)
	if m != null and str(_last(r, "DO_SOME").get("act", "")) == "TAP":
		return _add(r, "PUT_COUNTER", {"each": {"picked": true}, "name": m.get_string(1), "n": 1})
	if _m("^you gain life equal to the number of counters moved this way, and you draw a card if that's at least one$", s) != null and r._effects.any(func(f: Dictionary) -> bool: return str(f["kind"]) == "TAKE_COUNTERS"):
		return _add(r, "GAIN_LIFE", {"n": {"expr": "COUNTERS_REMOVED"}}) and _add(r, "DRAW", {"n": 1, "if_cond": _done({"expr": "COUNTERS_REMOVED"})})
	m = _m("^move all (\\S+) counters from (target .+? you control) onto (target .+)$", s)
	if m != null:
		var from_it := _aim(r, m.get_string(2))
		var onto := _aim(r, m.get_string(3)) if from_it >= 0 else -1
		return onto >= 0 and _add(r, "TAKE_COUNTERS", {"target": from_it, "all": true, "name": m.get_string(1), "move_to": {"target": onto}})
	## "Tap all untapped Islands that player controls, then ~ deals that player damage equal to their number."
	m = _m("^tap (all untapped \\w+ that player controls), then ~ deals that player damage equal to their number$", s)
	if m != null:
		var at0 := r._effects.size()
		if not _said(r, "tap " + m.get_string(1)) or r._effects.size() != at0 + 1 or str(r._effects[at0]["kind"]) != "TAP_EACH":
			return false
		r._effects.insert(at0, {"kind": "NOTE_AMOUNT", "params": {"key": "tapped", "n": {"query": (r._effects[at0]["params"]["query"] as Dictionary).merged({"controller": "TRIGGER_PLAYER"}, true)}}})
		return _add(r, "DEAL_DAMAGE", {"n": {"expr": "NOTED", "key": "tapped"}, "who": r._that_player_who()})
	if _m("^your planeswalkers gain it too$", s) != null and str(_last(r, "PLAYER_GAINS").get("until", "")) == "NEXT_TURN":
		return _add(r, "WALKER_WARD", {})
	## "Exile the top card of your library. During any turn you attacked with three or more creatures, you may play that card."
	m = _m("^during any turn (you attacked with \\w+ or more creatures), you may play that card$", s)
	if m != null and not _last(r, "EXILE_TOP").is_empty():
		var when := r._condition(m.get_string(1).to_lower() + " this turn")
		return not when.is_empty() and _add(r, "PERMIT", {"until": "EXILED", "cond": when})
	## "Create a token that's a copy of target token you control. If that token is a Squirrel, instead create two tokens that are copies of it."
	m = _m("^if that token is an? (\\w+), instead create (\\w+) tokens that are copies of it$", s)
	if m != null and str(_last(r, "CREATE_TOKEN").get("copy_of", "")).begins_with("TARGET_") and SubtypeDb.canonical(m.get_string(1)) != "":
		var slot := int(str(_last(r, "CREATE_TOKEN")["copy_of"]).trim_prefix("TARGET_"))
		_last(r, "CREATE_TOKEN")["count"] = {"expr": "SLOT_PICK", "target": slot, "query": {"subtype": SubtypeDb.canonical(m.get_string(1))}, "yes": OracleIr._num(m.get_string(2)), "no": 1}
		return OracleIr._num(m.get_string(2)) > 0
	## "... put a +1/+1 counter on each tapped creature you control, then untap them."
	if _m("^untap (?:them|those creatures)$", s) != null and _last(r, "PUT_COUNTER").get("each") is Dictionary and bool(_last(r, "PUT_COUNTER")["each"].get("tapped", false)):
		return _add(r, "UNTAP_EACH", {"query": (_last(r, "PUT_COUNTER")["each"] as Dictionary).duplicate(true)})
	if _m("^(?:if you do, )?untap that land$", s) != null and r._effects.any(func(f: Dictionary) -> bool: return str(f["kind"]) in ["SEARCH_LIBRARY", "SEARCH"]):
		return _add(r, "UNTAP", {"moved": true})
	## "Return target creature card from your graveyard to the battlefield with a finality counter on it. It's tapped and attacking."
	if _m("^it's tapped and attacking$", s) != null and r._effects.any(func(f: Dictionary) -> bool: return str(f["kind"]) == "RETURN_FROM_GRAVEYARD" and str(f["params"].get("to", "")) == "BATTLEFIELD"):
		for f in r._effects:
			if str(f["kind"]) == "RETURN_FROM_GRAVEYARD":
				f["params"]["tapped"] = true
		return _add(r, "JOIN_ATTACK", {})
	## "Then exile an artifact or creature card of your choice from that player's graveyard."
	m = _m("^(?:then )?exile an? (.+?) card of your choice from that player's graveyard$", s)
	if m != null and _seat_slot(r) >= 0:
		var like := _cards(r, m.get_string(1))
		return not like.is_empty() and _add(r, "TAKE_CARDS", {"pool": "YARD_OF:TARGET_%d" % _seat_slot(r), "filter": like, "n": 1, "to": "EXILE"})
	## "For each permanent exiled this way, its controller cloaks the top card of their library."
	m = _m("^for each permanent exiled this way, its controller (cloaks|manifests) the top card of their library$", s)
	if m != null:
		var at := r._effects.size()
		if not _said(r, "for each permanent exiled this way, its controller creates a Treasure token") or r._effects.size() != at + 1 or str(r._effects[at]["kind"]) != "AS_PLAYERS":
			return false
		var gives: Dictionary = r._effects[at]["params"]["do"][0]
		if str(gives["kind"]) != "CREATE_TOKEN":
			return false
		r._effects[at]["params"]["do"] = [{"kind": "MANIFEST", "params": {"n": gives["params"]["count"], "cloak": m.get_string(1).to_lower() == "cloaks", "as_seat": true}}]
		return true
	## "Exile target creature and all other creatures its controller controls with the same name as that creature. That player investigates for each
	## nontoken creature exiled this way."
	m = _m("^that player investigates for each (.+?) exiled this way$", s)
	if m != null and not _last(r, "EXILE_ALL").is_empty():
		var each_of := _things(r, m.get_string(1))
		_last(r, "EXILE_ALL")["tally"] = "robin_gone"
		if each_of.is_empty() or not _said(r, "that player investigates") or not _last(r, "AS_PLAYERS").get("do") is Array:
			return false
		_last(r, "AS_PLAYERS")["do"][0]["params"]["count"] = {"expr": "TALLY", "key": "robin_gone", "query": each_of}
		return true

	## "Create a 7/1 red Elemental creature token ... Exile it at the beginning of the next end step. If ~ was kicked, that creature gets +7/+0 ..."
	m = _m("^(?:that creature|it) gets \\+(\\d+)/\\+(\\d+) until end of turn$", s)
	if m != null and r._targets.is_empty() and r._is_spell and r._effects.any(func(f: Dictionary) -> bool: return str(f["kind"]) == "CREATE_TOKEN"):
		return _add(r, "PUMP", {"created": true, "power": int(m.get_string(1)), "toughness": int(m.get_string(2)), "keywords": [], "duration": "END_OF_TURN"})
	## "Target creature's owner shuffles it into their library, then faces a villainous choice — They lose 5 life, or they shuffle another creature
	## they own into their library."
	m = _m("^(target creature)'s owner shuffles it into their library, then makes a villainous choice between losing (\\d+) life and shuffling another creature they own into it$", s)
	if m != null:
		var gone := _aim(r, m.get_string(1))
		return gone >= 0 and _add(r, "TUCK", {"target": gone, "where": "shuffle"}) and _add(r, "AS_PLAYERS", {"who": "OWNER_OF_TARGET_%d" % gone, "link": "robin_seat", "do": [
			{"kind": "VILLAINOUS_CHOICE", "params": {"a": [{"kind": "LOSE_LIFE", "params": {"n": int(m.get_string(2)), "who": "CONTROLLER", "as_seat": true}}],
				"b": [{"kind": "TUCK_OWN", "params": {"as_seat": true}}], "a_text": "You lose %s life" % m.get_string(2), "b_text": "You shuffle another creature you own into your library", "as_seat": true}}]})
	return false


# --- Single sentences -----------------------------------------------------------------------------------------------------------

static func _short(r: OracleIr, s: String) -> bool:
	var m := _m("^unless they tap that permanent, (.+)$", s)
	if m != null and str(r._event_on) == "ENTERS_BATTLEFIELD":
		var else_does := _inner(r, m.get_string(1))
		return not else_does.is_empty() and _add(r, "AS_PLAYERS", {"who": "TRIGGER_PLAYER", "link": "robin_tap", "may": true, "bot": true, "prompt": "Tap it?",
			"do": [{"kind": "TAP", "params": {"trigger_object": true}}], "else": else_does})
	## "Creatures attacking your opponents and/or planeswalkers they control get +2/+0 until end of turn."
	m = _m("^creatures attacking your opponents(?: and/or planeswalkers they control)? (gets? .+)$", s)
	if m != null and _said(r, "creatures you control " + m.get_string(1)) and _last(r, "PUMP").get("each") is Dictionary:
		_last(r, "PUMP")["each"] = {"type": "creature", "attacking": true, "raids_foes": true}
		return true
	## "You may cast up to two ... instead of one.": see _own_line; "return a creature card with lesser mana value than the creature that died ..."
	m = _m("^return an? (.+?) card with lesser mana value than the creature that died from your graveyard to your hand$", s)
	if m != null and str(r._event_on) == "DIES" and _said(r, "return a %s card from your graveyard to your hand" % m.get_string(1)) and _last(r, "TAKE_CARDS").get("filter") is Dictionary:
		_last(r, "TAKE_CARDS")["filter"]["limits"] = {"mv_max": {"expr": "EVENT_MV", "add": -1}}
		return true
	## "return to your hand target creature or planeswalker card in your graveyard that wasn't put there this combat"
	m = _m("^return to your hand (target .+? card in your graveyard) that wasn't put there this combat$", s)
	if m != null:
		var old := r._targets.size()
		if not _said(r, "return %s to your hand" % m.get_string(1)) or r._targets.size() != old + 1:
			return false
		r._targets[old]["query"]["dead_before_combat"] = true
		return true
	## "you may remove +1/+1 counters from two creatures you control, one each, to draw a card and create a 2/2 ... token"
	m = _m("^you may remove (\\S+) counters from (\\w+) creatures you control, one each, to (.+)$", s)
	if m != null and OracleIr._num(m.get_string(2)) > 1:
		var gets := _inner(r, m.get_string(3))
		if gets.is_empty():
			return false
		var link := _next_link(r)
		_add(r, "PEEL", {"name": m.get_string(1), "n": OracleIr._num(m.get_string(2)), "link": link})
		for g in gets:
			g["params"]["if_link"] = link
			r._effects.append(g)
		return true
	## "The controller of target noncreature spell an opponent controls may exile it, or else you may cast a noncreature spell from your hand ..."
	m = _m("^the controller of (target .+? spell an opponent controls) may exile it, or else (you may cast .+)$", s)
	if m != null:
		var at := r._effects.size()
		if not _said(r, "exile " + m.get_string(1)) or r._effects.size() != at + 1 or not r._effects[at]["params"].has("target"):
			return false
		var gone: Dictionary = r._effects.pop_back()
		var instead := _inner(r, m.get_string(2))
		return not instead.is_empty() and _add(r, "AS_PLAYERS", {"who": "CONTROLLER_OF_TARGET_%d" % int(gone["params"]["target"]), "link": "robin_bluff", "may": true, "prompt": "Exile your spell?",
			"do": [gone], "else": instead})
	## "Target player shuffles up to four target cards from their graveyard into their library." (after targets of its own)
	m = _m("^target player shuffles up to (\\w+) target cards from their graveyard into their library$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 1:
		r._add_target("PLAYER", {})
		var pack := r._add_target("CARD_IN_ZONE", {"zone": "GRAVEYARD", "any_owner": true})
		r._targets[pack].merge({"relation": "YARD_OF_TARGET", "times": OracleIr._num(m.get_string(1)), "optional": true}, true)
		return _add(r, "GRAVE_CARD_MOVE", {"target": pack, "to": "LIBRARY_SHUFFLE", "each_target": pack})
	## "put a +1/+1 counter on a Snail you control": one you choose now
	m = _m("^put an? (\\S+) counter on an? (.+? you control)$", s)
	if m != null and not m.get_string(2).begins_with("creature"):
		var one := _things(r, m.get_string(2))
		var at := r._effects.size()
		if one.is_empty() or not OracleIr.words_known(one) or not _said(r, "put a %s counter on a creature you control" % m.get_string(1)) or str(r._effects[at]["kind"]) != "PICK_OBJECT":
			return false
		r._effects[at]["params"]["query"] = one
		r._targets[int(r._effects[at]["params"]["slot"])]["query"] = one.duplicate(true)
		return true
	## "That creature is destroyed for good should ~ leave the battlefield this turn."
	if _m("^that creature is destroyed for good should ~ leave the battlefield this turn$", s) != null and _it(r) >= 0:
		return _add(r, "WHEN_OVER", {"target": _it(r), "act": "DESTROY_FOR_GOOD", "lasts": {"while": "SOURCE", "this_turn": true}})
	m = _m("^for each creature that dies this turn after being dealt damage by that creature, (.+)$", s)
	if m != null and _it(r) >= 0:
		var told := "Whenever a creature dealt damage by ~ this turn dies, %s." % m.get_string(1)
		return OracleIr.quote_reads(told) and _add(r, "PUMP", {"target": _it(r), "power": 0, "toughness": 0, "keywords": [], "watch": true, "duration": "END_OF_TURN", "grant_text": told})
	## "each opponent sacrifices a creature of their choice that dealt combat damage to you this turn"
	m = _m("^(.+? sacrifices? an? .+?)(?: of their choice)? that dealt combat damage to you this turn$", s)
	if m != null:
		var cut := r._effects.size()
		if not _said(r, m.get_string(1)) or r._effects.size() != cut + 1 or not r._effects[cut]["params"].get("query") is Dictionary:
			return false
		r._effects[cut]["params"]["query"]["struck_you"] = true
		return true
	## "Exile ~ and put five cards from your graveyard on top of your library in any order."
	m = _m("^exile ~ and put (\\w+) cards from your graveyard on top of your library in any order$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _add(r, "SELF_EXILE_ON_RESOLVE", {}) and _add(r, "YARD_ON_TOP", {"n": OracleIr._num(m.get_string(1))})
	## "Exile target nonland permanent. You may cast that card for as long as it remains exiled, and colorless mana can be spent as though ..."
	m = _m("^(you may cast that card for as long as it remains exiled), and colorless mana can be spent as though it were mana of any color to cast it$", s)
	if m != null and _said(r, m.get_string(1)) and not _last(r, "PERMIT").is_empty():
		_last(r, "PERMIT")["any"] = "COLORLESS"
		return true
	m = _m("^until end of turn, you may cast (.+?) spells from the top of your graveyard$", s)
	if m != null and _said(r, "until end of turn, you may cast %s spells from your graveyard" % m.get_string(1)) and _last(r, "ZONE_PLAY").get("spec") is Dictionary:
		_last(r, "ZONE_PLAY")["spec"]["yard_top"] = true
		return true
	## "put a commander you own from the command zone onto the battlefield with haste if you like, and return it to the command zone ..."
	if _m("^put a commander you own from the command zone onto the battlefield with haste if you like, and return it to the command zone at the beginning of the next end step$", s) != null:
		return _add(r, "COMMANDER_IN", {}) and _add(r, "PUMP", {"moved": true, "power": 0, "toughness": 0, "keywords": ["Haste"], "duration": "PERMANENT"}) \
			and _add(r, "DELAY", {"step": "END", "whose": "ANY", "action": "COMMAND", "ref": "LAST_MOVED"})
	## "a tapped 2/1 white and black Inkling creature token with flying that's attacking the player it's about"
	m = _m("^(that player creates .+? that's attacking) the player it's about$", s)
	if m != null and str(r._event_on) == "EV_ATTACK" and _said(r, m.get_string(1)):
		for f in r._effects:
			for inner in ((f["params"].get("do", []) as Array) if str(f["kind"]) == "AS_PLAYERS" else [f]):
				if str(inner["kind"]) == "CREATE_TOKEN" and bool(inner["params"].get("attacking", false)):
					inner["params"]["attacking"] = "DEFENDER"
					return true
		return false
	## "For each opponent who has three or more poison counters as you cast ~, put up to one target creature card from that player's graveyard ..."
	m = _m("^for each opponent who has (\\w+) or more poison counters as you cast ~, (put up to one target .+? card from that player's graveyard .+)$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		var t1 := r._targets.size()
		if not _said(r, m.get_string(2).replace("that player's graveyard", "an opponent's graveyard")) or r._targets.size() == t1:
			return false
		for i in range(t1, r._targets.size()):
			r._targets[i]["only_if"] = {"done": {"expr": "POISONED_FOES", "min": OracleIr._num(m.get_string(1))}}
		return true
	m = _m("^the next spell you cast this turn costs (\\{\\d+\\}) less to cast for each counter removed this way$", s)
	if m != null and _said(r, "the next spell you cast this turn costs %s less to cast" % m.get_string(1)) and _last(r, "COST_NOW").get("spec") is Dictionary:
		return _less_each(_last(r, "COST_NOW")["spec"], {"expr": "COUNTERS_REMOVED"})
	## "Until end of turn, ~ becomes a Monk Avatar creature in addition to its other types and gains "~'s power and toughness are each equal to ...""
	m = _m("^(until end of turn, ~ becomes an? .+? creature in addition to its other types) and gains \"~'s power and toughness are each equal to (.+?)\\.?\"$", s)
	if m != null:
		var size: Variant = r._amount_phrase(m.get_string(2).replace(" on it", " on ~"))
		if not size is Dictionary or not OracleIr.words_known(size) or not _said(r, m.get_string(1)) or _last(r, "PUMP").is_empty():
			return false
		_last(r, "PUMP").merge({"base_pt": [size, size], "live": true})
		return true
	m = _m("^you may cast an instant or sorcery spell from among them without paying its mana cost, or up to two with spell mastery$", s)
	if m != null and _said(r, "you may cast an instant or sorcery spell from among them without paying its mana cost") and _last(r, "CAST_EXILED").has("n"):
		_last(r, "CAST_EXILED")["n"] = {"expr": "COND_PICK", "cond": r._condition("there are two or more instant and/or sorcery cards in your graveyard"), "yes": 2, "no": 1}
		return not (_last(r, "CAST_EXILED")["n"]["cond"] as Dictionary).is_empty()
	## "Any number of target enchanted creatures you control and up to one other target creature you control each deal damage equal to their power
	## to target creature you don't control."
	m = _m("^any number of target (.+?) you control and up to one other target (.+?) you control each deal damage equal to their power to (target .+? you don't control)$", s)
	if m != null and r._targets.is_empty():
		var many := _things(r, OracleIr.MoreWords.singular(m.get_string(1)) + " you control")
		var one := _things(r, m.get_string(2) + " you control")
		var foe := _aim(r, m.get_string(3)) if OracleIr.words_known(many) and OracleIr.words_known(one) and not many.is_empty() and not one.is_empty() else -1
		if foe < 0:
			return false
		var lone := r._add_target("PERMANENT", one)
		r._targets[lone]["optional"] = true
		var pack := r._add_target("PERMANENT", many)
		r._targets[pack].merge({"any_number": true, "optional": true})
		return _add(r, "FIGHT", {"a": pack, "b": foe, "one_sided": true, "each_target": pack}) and _add(r, "FIGHT", {"a": lone, "b": foe, "one_sided": true})
	## "Put target creature card in a graveyard that was milled this turn onto the battlefield under your control."
	m = _m("^put (target .+? card in a graveyard) that was milled this turn onto the battlefield under your control$", s)
	if m != null:
		var fresh := r._targets.size()
		if not _said(r, "put %s onto the battlefield under your control" % m.get_string(1)) or r._targets.size() != fresh + 1:
			return false
		r._targets[fresh]["query"]["milled_now"] = true
		return true
	## "put target creature card from an opponent's graveyard onto the battlefield under your control if its mana value is less than or equal to ..."
	m = _m("^(put target .+? card from an opponent's graveyard onto the battlefield under your control) if its mana value is less than or equal to (.+)$", s)
	if m != null:
		var n: Variant = r._amount_phrase(m.get_string(2))
		var at := r._effects.size()
		var slot := r._targets.size()
		if not (n is Dictionary) or not OracleIr.words_known(n) or not _said(r, m.get_string(1)) or r._targets.size() != slot + 1:
			return false
		return _when(r, at, {"done": {"expr": "MINUS", "of": [{"expr": "TARGET_MV", "target": slot}, n]}, "min": 0, "max": 0})
	## "any number of target players other than that player each draw cards equal to ..."
	m = _m("^any number of target players other than that player each (.+)$", s)
	if m != null:
		var seat := r._targets.size()
		if not _said(r, "any number of target players each " + m.get_string(1)) or r._targets.size() != seat + 1:
			return false
		r._targets[seat]["query"] = {"not_event": true}
		return true
	## "... ~ deals that much damage to any target other than that permanent", "put a +1/+1 counter on target creature you control other than that creature"
	m = _m("^(.+ (?:any target|target creature you control)) other than that (?:permanent|creature)$", s)
	if m != null and r._event_on in ["EXCESS_DAMAGE", "OTHER_BECOMES_TARGET", "EV_TARGET"]:
		var t0 := r._targets.size()
		if not _said(r, m.get_string(1)) or r._targets.size() != t0 + 1:
			return false
		r._targets[t0]["query"] = (r._targets[t0].get("query", {}) as Dictionary).merged({"not_event": true})
		return true
	## "Search target opponent's library for an artifact, creature, enchantment, or land card. Put that card onto the battlefield under your control. ..."
	## "... you gain 5 life, untap ~, and transform it"
	m = _m("^untap and transform ~ and gain (\\d+) life$", s)
	if m != null:
		return _add(r, "GAIN_LIFE", {"n": int(m.get_string(1))}) and _add(r, "UNTAP", {"self": true}) and _add(r, "TRANSFORM", {"self": true})
	if _m("^copy that ability$", s) != null and str(r._event_on) == "EV_TARGET":
		return _add(r, "COPY_ENTRY", {"of": "TRIGGER"})
	## "Exile target nonland card from a graveyard, all other cards from graveyards with the same name as that card, and all permanents with that name."
	m = _m("^exile (target .+? card from a graveyard), all other cards from graveyards with the same name as that card, and all permanents with that name$", s)
	if m != null:
		var card := _aim(r, m.get_string(1))
		return card >= 0 and _add(r, "EXILE_ALL", {"query": {"permanent": true, "same_name_as": "TARGET_%d" % card}}) \
			and _add(r, "SWEEP", {"zones": ["GRAVEYARD"], "query": {"same_name_as": "TARGET_%d" % card}, "who": "EACH_PLAYER"})
	## "add that much mana in any combination of {R} and/or {G}"
	m = _m("^add that much mana in any combination of (\\{\\w\\}) and/or (\\{\\w\\})$", s)
	if m != null and r._event_counts:
		return _add(r, "ADD_MANA", {"mana": "{%s|%s}" % [m.get_string(1)[1], m.get_string(2)[1]], "times": {"expr": "EVENT_AMOUNT"}})
	## "It gains "When you don't control a legendary Vampire, exile ~.""
	m = _m("^~ deals damage equal to (.+?) to target opponent$", s)
	if m != null:
		return false
	## "Clash with an opponent. If you win, creatures that player controls don't untap during the player's next untap step."
	m = _m("^creatures that player controls don't untap during (?:the|that) player's next untap step$", s)
	if m != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "CLASH":
		return _add(r, "HOLD_TAPPED", {"query": {"type": "creature"}, "who": "CLASHED"})

	## "This turn, when target creature you control attacks and isn't blocked, you may gain life equal to its power. If you do, it assigns no combat
	## damage this turn."
	m = _m("^should (target creature you control) attack this turn and not be blocked, you may gain life equal to its power and have it assign no combat damage this turn$", s)
	if m != null:
		var goes := _aim(r, m.get_string(1))
		return goes >= 0 and _add(r, "PUMP", {"target": goes, "power": 0, "toughness": 0, "keywords": [], "watch": true, "duration": "END_OF_TURN",
			"grant_text": "When ~ attacks and isn't blocked, you may gain life equal to its power. If you do, ~ assigns no combat damage this turn."})
	if _m("^tap what came back$", s) != null:
		return _add(r, "TAP", {"moved": true})
	## "... to the battlefield tapped and attacking. It gains ..."
	if _m("^(?:it|that creature) gains .+$", s) != null and r._effects.size() > 1 and str(r._effects[-1]["kind"]) == "JOIN_ATTACK" and str(r._effects[-2]["kind"]) == "RETURN_FROM_GRAVEYARD":
		var joins: Dictionary = r._effects.pop_back()
		var fine := _said(r, s)
		r._effects.append(joins)
		return fine
	## "~ deals that much damage to target opponent, creature an opponent controls, or planeswalker an opponent controls"
	m = _m("^~ deals that much damage to (target .+?, .+?, or .+)$", s)
	if m != null and r._event_counts:
		var e1 := r._effects.size()
		if not _said(r, "~ deals 2 damage to " + m.get_string(1)) or r._effects.size() != e1 + 1 or str(r._effects[e1]["kind"]) != "DEAL_DAMAGE":
			return false
		r._effects[e1]["params"]["n"] = {"expr": "EVENT_AMOUNT"}
		return true
	## "Target opponent may let you put those cards into your hand. If they don't, put those cards into your graveyard and draw five cards."
	m = _m("^target opponent may let you put those cards into your hand$", s)
	if m != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "SHOW":
		var says := _aim(r, "target opponent")
		return says >= 0 and _add(r, "AS_PLAYERS", {"who": "TARGET_%d" % says, "link": "robin_lets", "may": true, "bot": true, "prompt": "Let them put those cards into their hand?",
			"do": [{"kind": "SHOWN_PUT", "params": {"cards": "ALL", "to": "HAND"}}]})
	m = _m("^(?:if they don't, )?put those cards into your graveyard and draw (\\w+) cards$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0 and str(_last(r, "AS_PLAYERS").get("link", "")) == "robin_lets":
		_last(r, "AS_PLAYERS")["else"] = [{"kind": "SHOWN_PUT", "params": {"cards": "ALL", "to": "GRAVEYARD"}}, {"kind": "DRAW", "params": {"n": OracleIr._num(m.get_string(1))}}]
		return true
	## "Whenever a creature dealt damage by that creature dies this turn, its controller loses 2 life."
	m = _m("^whenever a creature dealt damage by that creature dies this turn, (.+)$", s)
	if m != null and _it(r) >= 0:
		var text := "Whenever a creature dealt damage by ~ this turn dies, %s." % m.get_string(1)
		return OracleIr.quote_reads(text) and _add(r, "PUMP", {"target": _it(r), "power": 0, "toughness": 0, "keywords": [], "watch": true, "duration": "END_OF_TURN", "grant_text": text})
	## "put a +1/+1 counter on target creature you control if its power is 4 or greater"
	m = _m("^(put an? \\S+ counter on target creature you control) if its power is (\\d+) or greater$", s)
	if m != null:
		var at := r._effects.size()
		var slot := r._targets.size()
		return _said(r, m.get_string(1)) and r._targets.size() == slot + 1 and _when(r, at, _done({"expr": "TARGET_POWER", "target": slot}, int(m.get_string(2))))
	m = _m("^that creature (gets \\+\\d+/\\+\\d+ until end of turn) and fights (target creature you don't control)$", s)
	if m != null and _it(r) >= 0 and r._targets.size() == 1:
		var mine := _it(r)
		var foe := _aim(r, m.get_string(2))
		var plus := _m("\\+(\\d+)/\\+(\\d+)", m.get_string(1))
		return foe >= 0 and _add(r, "PUMP", {"target": mine, "power": int(plus.get_string(1)), "toughness": int(plus.get_string(2)), "keywords": [], "duration": "END_OF_TURN"}) \
			and _add(r, "FIGHT", {"a": mine, "b": foe})
	## "distribute four +1/+1 counters among any number of creatures and/or Vehicles target player controls"
	m = _m("^distribute (\\w+) (\\S+) counters among any number of (.+?) target player controls$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		var kinds := _things(r, m.get_string(3))
		var owner := _aim(r, "target player") if not kinds.is_empty() and OracleIr.words_known(kinds) else -1
		return owner >= 0 and _add(r, "SPLIT_AMONG", {"n": OracleIr._num(m.get_string(1)), "name": m.get_string(2), "among": kinds.merged({"controller": "TARGET_%d" % owner})})
	## "At the beginning of each combat, unless you pay {R}, whenever ~ blocks or becomes blocked by a creature this combat, that creature gains ..."
	m = _m("^unless you pay (\\{\\w\\}), whenever (~ blocks or becomes blocked by a creature) this combat, (.+)$", s)
	if m != null and OracleIr.quote_reads("Whenever %s, %s." % [m.get_string(2), m.get_string(3)]):
		return _add(r, "PAY_OPTIONAL", {"cost": m.get_string(1), "link": "robin_paid"}) and _add(r, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": [], "watch": true,
			"duration": "END_OF_COMBAT", "grant_text": "Whenever %s, %s." % [m.get_string(2), m.get_string(3)], "if_not_link": "robin_paid"})
	## "For each attacking red creature, prevent all combat damage that would be dealt by that creature this turn unless its controller pays {2}{R}."
	m = _m("^for each (attacking .+? creature), prevent all combat damage that would be dealt by that creature this turn unless its controller pays ((?:\\{\\w+\\})+)$", s)
	if m != null:
		var hosts := _things(r, m.get_string(1))
		return not hosts.is_empty() and OracleIr.words_known(hosts) and _add(r, "TOLL_OR_QUIET", {"query": hosts, "cost": m.get_string(2)})
	## "Until your next turn, if that creature would deal combat damage to one of your opponents, it deals triple that damage to that player instead."
	if _m("^until your next turn, if that creature would deal combat damage to one of your opponents, it deals triple that damage to that player instead$", s) != null and _it(r) >= 0:
		return _add(r, "HITS_HARDER", {"target": _it(r), "times": 3})
	## "~'s base power and toughness become equal to the power and toughness of target creature other than ~ until the end of your next upkeep"
	if _m("^~'s base power and toughness become equal to the power and toughness of target creature other than ~ until the end of your next upkeep$", s) != null:
		var model := r._add_target("PERMANENT", {"type": "creature", "other": true})
		return model >= 0 and _add(r, "BORROW_SHAPE", {"target": model})
	## "The next time you cast an instant or sorcery spell from your hand this turn, put that card into your hand instead of into your graveyard as it
	## resolves."
	m = _m("^the next time you cast an? (.+?) spell from your hand this turn, put that card into your hand instead of into your graveyard as it resolves$", s)
	if m != null:
		var like := _cards(r, m.get_string(1))
		return not like.is_empty() and _add(r, "REBUY_NEXT", {"query": like})
	## "You may put a creature card from your hand that shares a creature type with each creature tapped this way onto the battlefield."
	if _m("^you may put a creature card from your hand that shares a creature type with each creature tapped this way onto the battlefield$", s) != null:
		return _add(r, "KIN_OF_TAPPED", {})
	## "For each creature you control, you may search your library for a creature card with the same name as that creature. Put those cards onto the
	## battlefield, then shuffle."
	if _m("^for each creature you control, you may search your library for a creature card with the same name as that creature$", s) != null:
		return _add(r, "CHANT", {})
	if _m("^put those cards onto the battlefield, then shuffle$", s) != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "CHANT":
		return true
	## "each player gains control of a nonland permanent of your choice controlled by the player to their right"
	m = _m("^each player gains control of an? (.+?) of your choice controlled by the player to their right$", s)
	if m != null:
		var what := _things(r, m.get_string(1))
		return not what.is_empty() and OracleIr.words_known(what) and _add(r, "PASS_LEFT", {"query": what})
	## "choose a counter on a permanent you control. Put a counter of that kind on target permanent you control if it doesn't have a counter of that
	## kind on it."
	if _m("^choose a counter on a permanent you control$", s) != null:
		return _add(r, "CHOOSE_COUNTER", {})
	m = _m("^put a counter of that kind on (target .+?) if it doesn't have a counter of that kind on it$", s)
	if m != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "CHOOSE_COUNTER":
		var gets := _aim(r, m.get_string(1))
		return gets >= 0 and _add(r, "THAT_COUNTER", {"target": gets})
	## "you may remove a +1/+1 counter from each of two creatures you control"
	m = _m("^you may remove an? (\\S+) counter from each of (\\w+) creatures you control$", s)
	if m != null and OracleIr._num(m.get_string(2)) > 1:
		return _add(r, "PEEL", {"name": m.get_string(1), "n": OracleIr._num(m.get_string(2)), "link": _next_link(r)})
	m = _m("^remove all counters from up to one target permanent or opponent$", s)
	if m != null:
		var bared := r._add_target("ANY_TARGET", {"permanents": true, "opponent": true})
		r._targets[bared]["optional"] = true
		return _add(r, "STRIP_BARE", {"target": bared})
	## "put a commander you own from the command zone onto the battlefield"
	if _m("^put a commander you own from the command zone onto the battlefield$", s) != null:
		return _add(r, "COMMANDER_IN", {})
	if _m("^return it to the command zone at the beginning of the next end step$", s) != null and r._effects.any(func(f: Dictionary) -> bool: return str(f["kind"]) == "COMMANDER_IN"):
		return _add(r, "DELAY", {"step": "END", "whose": "ANY", "action": "COMMAND", "ref": "LAST_MOVED"})
	## "Each foe chooses one untapped creature they control, then taps the rest."
	m = _m("^each foe chooses one untapped creature they control, then taps the rest$", s)
	if m != null and r._effects.any(func(f: Dictionary) -> bool: return str(f["kind"]) == "FRIEND_OR_FOE"):
		return _add(r, "AS_PLAYERS", {"who": "FOES", "link": "robin_foes", "do": [{"kind": "ONE_UP", "params": {"as_seat": true}}]})
	## "Until end of turn, lands tapped for mana produce mana of the chosen color instead of any other color."
	if _m("^until end of turn, lands tapped for mana produce mana of the chosen color instead of any other color$", s) != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "PLAIN_HUE":
		return true
	if _m("^that player chooses a color$", s) != null and str(r._event_on) == "BEGIN_STEP":
		return _add(r, "PLAIN_HUE", {"who": "TRIGGER_PLAYER"})
	## "exile it, then put it onto the battlefield transformed under its owner's control with a finality counter on it": the spell itself
	m = _m("^exile it, then put it onto the battlefield transformed under its owner's control with an? (\\w+) counter on it$", s)
	if m != null and r._is_spell:
		return _add(r, "SPELL_TURNS", {"counter": m.get_string(1).to_lower()})
	## "return a creature card from its owner's graveyard to the battlefield under the control of that creature's owner"
	if _m("^return a creature card from (?:its|~'s) owner's graveyard to the battlefield under the control of (?:that creature|~)'s owner$", s) != null and str(r._event_on) == "DIES":
		return _add(r, "REINCARNATE", {})
	## "chooses left or right": only the nearest opponent that way may be attacked
	if _m("^choose left or right$", s) != null:
		return _add(r, "CHOOSE_WAY", {})
	if _m("^until your next turn, each player may attack only the nearest opponent in the last chosen direction and planeswalkers controlled by that opponent$", s) != null \
			and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "CHOOSE_WAY":
		return true
	## "Then they shuffle each nonland permanent they control into its owner's library."
	m = _m("^they shuffle each (.+?) they control into its owner's library$", s)
	if m != null and _seat_slot(r) >= 0:
		var all_of := _things(r, m.get_string(1))
		return not all_of.is_empty() and OracleIr.words_known(all_of) and _add(r, "SHUFFLE_AWAY", {"target": _seat_slot(r), "query": all_of})
	return false


## "costs {1} less" for each of something: the number in a cost change ({less: 1} as CostWords writes it) becomes an amount.
static func _less_each(spec: Dictionary, of: Dictionary) -> bool:
	if not spec.get("amount") is int and not spec.get("amount") is float:
		return false
	spec["amount"] = of.merged({"mult": int(spec["amount"])}) if int(spec["amount"]) != 1 else of
	return true


static func amount(r: OracleIr, p: String) -> Variant:
	var t := p.to_lower().strip_edges()
	if t == "the number of card types of the card discarded for this":
		return {"expr": "DISCARD_TYPES"}
	if t == "the most damage a source dealt to something this turn":
		return {"expr": "BIG_HIT"}
	if t == "the total power of creatures goaded this way" and r._effects.any(func(f: Dictionary) -> bool: return str(f["kind"]) == "GOAD"):
		return {"expr": "AIMED_POWER"}
	return SwiftWords.amount(r, p)


static func count(r: OracleIr, p: String) -> Variant:
	var t := p.to_lower().strip_edges()
	if t in ["other instant and sorcery spell you've cast before it this turn", "other instant and sorcery spells you've cast before it this turn"]:
		return {"expr": "SPELLS_BEFORE"}
	if t == "players you attacked this combat":
		return {"expr": "SEATS_ATTACKED"}
	if t in ["kind of counter on it", "kinds of counters on it"]:
		return {"expr": "KINDS_ON"}
	var m := _m("^(?:of )?your opponents who were dealt combat damage by ~ or an? (\\w+) this turn$", t)
	if m != null and SubtypeDb.canonical(m.get_string(1)) != "":
		return {"expr": "FOES_STRUCK", "subtype": SubtypeDb.canonical(m.get_string(1))}
	m = _m("^(.*?) ?cards? in that player's graveyard that was put there from the battlefield this turn$", t)
	if m != null and _seat_slot(r) >= 0:
		var like := _cards(r, m.get_string(1)) if m.get_string(1) != "" else {}
		return {"query": like.merged({"zone": "GRAVEYARD", "put_there": "BATTLEFIELD", "controller": "TARGET_%d" % _seat_slot(r)})} if not like.is_empty() or m.get_string(1) == "" else null
	return SwiftWords.count(r, p)


static func condition(r: OracleIr, t: String) -> Dictionary:
	var m := _m("^~ left with (\\w+) or more (\\w+) counters on it$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _done({"expr": "SELF_COUNTERS", "name": m.get_string(2)}, OracleIr._num(m.get_string(1)))
	if t in ["you played a land or cast a spell this turn from anywhere other than your hand", "you've played a land or cast a spell this turn from anywhere other than your hand"]:
		return {"turn_fact": "from_elsewhere"}
	## "If the player is your opponent and has four or more cards in hand"
	m = _m("^(?:the|that) player is your opponent and has (\\w+) or more cards in hand$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"as_player": {"who": r._that_player_who(), "not_you": true, "cond": r._condition("you have %s or more cards in hand" % m.get_string(1))}}
	if t == "it entered under your control":
		return _done({"expr": "MOVED_MINE"})
	if t == "enchanted creature attacked or blocked since your last upkeep":
		return _done({"expr": "HOST_FOUGHT"})
	m = _m("^an? (.+?) you controlled was destroyed this way$", t)
	if m != null:
		var kind := _things(r, m.get_string(1))
		var any := false
		for f in r._effects:
			if str(f["kind"]) == "DESTROY":
				f["params"]["tally"] = "robin_broken"
				any = true
		return _done({"expr": "TALLY", "key": "robin_broken", "mine": true, "query": kind}) if any and not kind.is_empty() else {}
	return SwiftWords.condition(r, t)


static func header(r: OracleIr, h: String) -> Dictionary:
	var t := h.to_lower().trim_suffix(",")
	if t == "you put one or more counters on a permanent or player":
		return {"on": "EV_COUNTERS", "who": "YOU", "scope": "ANY", "filter": {"permanent": true}, "or_any_player": true}
	## (a state trigger, CR 603.8: "When you don't control a legendary Vampire, exile ~.")
	var m := _m("^(you don't control .+)$", t)
	if m != null:
		var cond := r._condition(m.get_string(1))
		return {"on": "STATE_COND", "state": cond} if not cond.is_empty() else {}
	if t == "a creature you control becomes the target of a backup ability":
		return {"on": "EV_TARGET", "scope": "ANY", "filter": {"type": "creature", "controller": "SOURCE_CONTROLLER"}, "is": {"backup": true}}
	return SwiftWords.header(r, h)


## A triggered line read without the part only an event can answer, which goes into the trigger's `only_when` (RobinEffects.lets).
static func _only(def: CardDefinition, text: String, how: Dictionary) -> Array:
	var got := _plain(def, text)
	if got.is_empty() or not got[0].get("trigger") is Dictionary or (got[0]["trigger"] as Dictionary).is_empty():
		return []
	got[0]["trigger"]["only_when"] = how
	return got


static func line(def: CardDefinition, t: String) -> Array:
	## "..., if a Giant, Wizard, or spell you controlled dealt damage to it this turn, draw a card."
	var m := _m("^(whenever a creature or planeswalker an opponent controls is dealt excess damage), if an? (\\w+), (\\w+), or spell you controlled dealt damage to it this turn, (.+)$", t)
	if m != null and SubtypeDb.canonical(m.get_string(2)) != "" and SubtypeDb.canonical(m.get_string(3)) != "":
		return _only(def, "%s, %s" % [m.get_string(1), m.get_string(4)], {"hurt_by_yours": {"subtype_any": [SubtypeDb.canonical(m.get_string(2)), SubtypeDb.canonical(m.get_string(3))]}})
	## "Whenever a creature you control dies or is put into the command zone, if it had one or more +1/+1 counters on it, you may put that many ..."
	m = _m("^(whenever a creature you control .+?, if it had one or more (\\S+) counters on it, you may put )that many (\\S+ counters on target creature\\.?)$", t)
	if m != null:
		var got := _plain(def, m.get_string(1) + "two " + m.get_string(3))
		if got.is_empty():
			return []
		for fx in got[0]["effects"]:
			if str(fx["kind"]) == "PUT_COUNTER":
				fx["params"]["n"] = {"expr": "HAD_COUNTERS", "name": m.get_string(2)}
			elif str(fx["kind"]) == "MAY":
				fx["params"]["prompt"] = "Put that many %s counters on target creature?" % m.get_string(2)
		return got
	m = _m("^(whenever a creature you control with one or more counters on it dies, exile )that many (cards from the top of your library\\..+)$", t)
	if m != null:
		var got := _plain(def, m.get_string(1) + "the top two " + m.get_string(2).replace("cards from the top of your library", "cards of your library"))
		if got.is_empty() or str(got[0]["effects"][0]["kind"]) != "EXILE_TOP":
			return []
		got[0]["effects"][0]["params"]["n"] = {"expr": "HAD_COUNTERS"}
		return got
	## "Whenever combat damage is dealt to you or a planeswalker you control, if ~ is in your graveyard, destroy target attacking creature, then
	## put ~ on top of your library.": once for you and once for each planeswalker
	m = _m("^whenever combat damage is dealt to you or a planeswalker you control, if ~ is in your graveyard, (.+)$", t)
	if m != null:
		var got := _plain(def, "When ~ dies, " + m.get_string(1))
		if got.is_empty():
			return []
		got[0]["trigger"] = {"on": "SOURCE_DAMAGE", "scope": "ANY", "zone": "GRAVEYARD", "combat": true, "from": {}, "together": "HIT",
			"to": {"player": "YOU", "object": {"type": "planeswalker", "controller": "SOURCE_CONTROLLER"}}, "condition": {"self_zone": ["GRAVEYARD"]}, "intervening": true}
		return got
	## "This ability triggers only if ~ is on the battlefield or if ~ is in your graveyard and you control a Giant."
	m = _m("^(at the beginning of your upkeep, .+?\\.) this ability triggers only if ~ is on the battlefield or if ~ is in your graveyard and (you control an? .+?)\\.?$", t)
	if m != null:
		var got := _plain(def, m.get_string(1))
		var cond := OracleIr.new()._condition(m.get_string(2).to_lower())
		if got.is_empty() or cond.is_empty() or not got[0].get("trigger") is Dictionary or got[0]["trigger"].has("condition"):
			return []
		got[0]["trigger"].merge({"zone": "GRAVEYARD_TOO", "condition": {"any": [{"self_zone": ["BATTLEFIELD"]}, cond]}})
		return got
	## "This ability can't be copied and X can't be 0."
	m = _m("^(.+) this ability can't be copied\\.?$", t)
	if m != null:
		var got := _plain(def, m.get_string(1))
		if not got.is_empty():
			got[0]["restrictions"] = (got[0].get("restrictions", []) as Array) + [{"no_copy": true}]
		return got
	## "For each mana in this ability's activation cost, you may tap an untapped creature you control rather than pay that mana."
	m = _m("^(\\{\\d+\\})(.*?: .+?) for each mana in this ability's activation cost, you may tap an untapped creature you control rather than pay that mana\\.?(.*)$", t)
	if m != null:
		var got := _plain(def, m.get_string(1) + m.get_string(2) + m.get_string(3))
		if got.is_empty() or str(got[0]["costs"][0].get("kind", "")) != "MANA":
			return []
		got[0]["costs"][0]["from"] = "CREATURES"
		return got
	## "Enchanted creature has flying, lifelink, and protection from Vampires, and it gets +X/+X, where X is ..."
	m = _m("^enchanted creature has (.+?), and it (gets \\+x/\\+x, where x is .+)$", t)
	if m != null:
		var has := _plain(def, "Enchanted creature has %s." % m.get_string(1))
		var more := _plain(def, "Enchanted creature " + m.get_string(2).replace("+x/+x", "+X/+X").replace("where x", "where X"))
		return has + more if not has.is_empty() and not more.is_empty() else []
	m = _m("^~ escapes with (\".+\")$", t)
	if m != null and OracleIr.quote_reads(m.get_string(1).trim_prefix("\"").trim_suffix("\"")):
		return [OracleIr._st({"scope": "SELF", "grant_text": m.get_string(1).trim_prefix("\"").trim_suffix("\""), "condition": {"paid_mode": "escape"}})]
	## "You may pay {E} for a creature spell with mana value 3 or less instead of its mana cost, and then cast it as though it had flash."
	m = _m("^you may pay \\{e\\} for an? (.+?) spell with mana value (\\d+) or less instead of its mana cost, and then cast it as though it had flash\\.?$", t)
	if m != null:
		var kind := _cards(OracleIr.new(), m.get_string(1))
		return [] if kind.is_empty() else [OracleIr._st({"scope": "NONE", "zone_play": {"zone": "CAST", "spells": [kind.merged({"mv_max": int(m.get_string(2))})], "instead": true, "flash": true,
			"parts": [[{"kind": "energy", "n": 1, "text": "pay 1 {E}"}]], "text": "pay {e}"}})]
	## "As long as ~ is attached to a creature, ~ can't be attacked and has "...""
	m = _m("^as long as ~ is attached to a creature, ~ can't be attacked and has (\".+\")$", t)
	if m != null:
		var has := _plain(def, "As long as ~ is attached to a creature, ~ has " + m.get_string(1))
		return [] if has.is_empty() else has + [OracleIr._st({"scope": "NONE", "never_attacked": true, "condition": {"host_is": {"type": "creature"}}})]
	## "Each planeswalker with one or more loyalty counters on it loses all abilities and is a creature with power and toughness each equal to ..."
	## (no planeswalker any more: it "is a creature", not "in addition to its other types")
	m = _m("^each planeswalker with one or more loyalty counters on it loses all abilities and is a creature with power and toughness each equal to the number of loyalty counters on it\\.?$", t)
	if m != null:
		return [OracleIr._st({"scope": "ALL", "lose_abilities": true, "pt_counters": "loyalty", "card_set": ["Creature"], "query": {"type": "planeswalker", "counters_min": {"name": "loyalty", "n": 1}}})]
	## "At the beginning of your upkeep, if this card is exiled with an egg counter on it, remove an egg counter from it. Then if this card has no
	## egg counters on it, return it to the battlefield."
	m = _m("^at the beginning of your upkeep, if ~ is in exile with an? (\\w+) counter on it, remove one, and it hatches with the last\\.?$", t)
	if m != null:
		var got := _plain(def, "At the beginning of your upkeep, draw a card.")
		if got.is_empty():
			return []
		got[0]["trigger"].merge({"zone": "EXILE", "condition": {"every": [{"self_zone": ["EXILE"]}, {"done": {"expr": "SELF_COUNTERS", "name": m.get_string(1)}, "min": 1}]}, "intervening": true})
		got[0]["effects"] = [{"kind": "HATCH", "params": {"name": m.get_string(1)}}]
		return got
	## "During your main phase, each card in your graveyard has beam me up. The beam me up cost is equal to that spell's mana cost. ~ can't be beamed up
	## to cast a spell this way. (Only instant and sorcery spells ... if you also return another creature you control to its owner's hand. Then exile that spell.)"
	m = _m("^during your main phase, each card in your graveyard has beam me up\\. the beam me up cost is equal to that spell's mana cost\\. ~ can't be beamed up to cast a spell this way\\.?$", t)
	if m != null:
		return [OracleIr._st({"scope": "NONE", "zone_play": {"zone": "GRAVEYARD", "spells": [{"type": "instant"}, {"type": "sorcery"}], "my_turn": true, "main": true, "exile": true,
			"parts": [[{"kind": "return", "n": 1, "query": {"type": "creature"}, "not_giver": true, "beam": true, "text": "return another creature you control to its owner's hand"}]],
			"text": "return another creature you control to its owner's hand"}})]
	## "Exile any number of historic cards from your graveyard with total mana value 30 or greater: ..."
	m = _m("^exile any number of (?:(.+?) )?cards from your graveyard with total mana value (\\d+) or greater: (.+)$", t)
	if m != null:
		var got := _plain(def, "{0}: " + m.get_string(3))
		var kind := _cards(OracleIr.new(), m.get_string(1)) if m.get_string(1) != "" else {}
		if got.is_empty() or (m.get_string(1) != "" and (kind.is_empty() or not OracleIr.words_known(kind))):
			return []
		got[0]["costs"] = [{"kind": "PART", "part": {"kind": "evidence", "n": int(m.get_string(2)), "query": kind, "plain": true, "text": t.get_slice(":", 0)}}]
		return got
	## "If you would lose the game, instead shuffle your hand, your graveyard, and all permanents you own into your library, then draw seven cards
	## and your life total becomes 20."
	m = _m("^if you would lose the game, instead shuffle your hand, your graveyard, and all permanents you own into your library, then draw (\\w+) cards and your life total becomes (\\d+)\\.?$", t)
	if m != null:
		return [OracleIr._st({"scope": "NONE", "lose_instead": {"mirror": true, "draw": OracleIr._num(m.get_string(1)), "life": int(m.get_string(2))}})]
	## "If another creature you control with a +1/+1 counter on it would be destroyed, instead remove all +1/+1 counters from it and all damage
	## already dealt to it is healed."
	m = _m("^if another creature you control with an? (\\S+) counter on it would be destroyed, instead remove all \\1 counters from it and all damage already dealt to it is healed\\.?$", t)
	if m != null:
		return [OracleIr._st({"scope": "NONE", "patches_up": {"query": {"type": "creature", "controller": "SOURCE_CONTROLLER", "other": true, "has_counter": m.get_string(1)}, "name": m.get_string(1)}})]
	## "Corrupted - For each opponent who has three or more poison counters as you cast ~, put up to one target creature card from ..."
	m = _m("^for each opponent who has (\\w+) or more poison counters as you cast ~, (put up to one target .+? card) from that player's graveyard (.+)$", t)
	if m != null:
		var got := _plain(def, "For each opponent, %s from that player's graveyard %s" % [m.get_string(2), m.get_string(3)])
		if got.is_empty() or (got[0]["targets"] as Array).is_empty():
			return []
		for slot in got[0]["targets"]:
			slot["only_if"] = {"done": {"expr": "POISONED_FOES", "min": OracleIr._num(m.get_string(1))}}
		return got
	return SwiftWords.line(def, t)
