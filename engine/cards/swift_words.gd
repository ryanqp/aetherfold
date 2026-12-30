extends "res://engine/cards/reading.gd"
## Oracle text about what somebody has done so far this game or turn (a spell cast twice, a third time this turn), about cards that come back
## in another shape, and about effects that depend on what a creature is doing. Asked by RobinWords after its own; what it writes is done by
## SwiftEffects (abilities/swift_effects.gd).
## No class_name: preload it (RobinWords.SwiftWords).

const TernWords := preload("res://engine/cards/tern_words.gd")
## [text that shows it's there, what it's found by, the plainer words] (ExtraWords.said_plainly)
const TEXT_SAME := [
	["the first creature assigns no combat damage", "(?i)(if you do, )the first creature (assigns no combat damage this turn)", "$1enchanted creature $2"],
	["to each of the chosen creatures", "(?i)(choose up to one target creature that player controls\\. ~ deals damage .+? to each of )the chosen creatures", "$1those creatures"],
	["unless its controller pays mana equal to", "(?i)unless its controller pays mana equal to ([^.]+)\\.", "unless its controller pays {X}, where X is $1."],
	["destroy target Equipment attached to it", "destroy target Equipment attached to it", "destroy target Equipment attached to ~"],
	["during turns other than yours, ~'s power and toughness are each", "(?i)(during your turn, ~'s power and toughness are each equal to [^.]+\\.) (during turns other than yours, ~) ?'s power and toughness are each (\\d+)\\.",
		"$1\n$2 has base power and toughness $3/$3."],
	["You gain life equal to that creature card's toughness, then that player discards that card", "(?i)you gain life equal to that creature card's toughness, then that player discards that card\\.",
		"That player discards that card. You gain life equal to that card's toughness."],
	["divided as you choose among them instead", "(?i)(~ deals x damage divided as you choose among [^.]+)\\. if x is (\\d+) or more, ~ deals twice x damage divided as you choose among them instead\\.",
		"$1. That's twice as much for an X of $2 or more."],
	["If ~'s madness cost was paid, it deals X damage divided", "(?i)(~ deals \\d+ damage divided as you choose among any number of targets)\\. if (~'s madness cost was paid), it deals x damage divided as you choose among those permanents and/or players instead\\.",
		"$1, or X if $2."],
	["can't attack or block and its activated abilities can't be activated", "(?i)until your next turn, target creature can't attack or block and its activated abilities can't be activated\\.", "Detain target creature."],
	["repeat this process for instant cards with mana values 2 and 1", "(?i)search your library for an instant card with mana value 3, reveal it, and put it into your hand\\. then repeat this process for instant cards with mana values 2 and 1\\.",
		"Search your library for an instant card with mana value 3, an instant card with mana value 2, and an instant card with mana value 1, reveal them, and put them into your hand."],
	["where X is the exiled creature card's power and Y is its toughness", "(?i)~ gets \\+x/\\+y until end of turn, where x is the exiled creature card's power and y is its toughness", "~ gets bonuses equal to that card's power and toughness until end of turn"],
	["under your control. Sacrifice it at the beginning of your next end step", "(?i)(if a creature card is put into a graveyard this way, return it to the battlefield under your control)\\. sacrifice it at the beginning of your next end step\\.",
		"$1 and sacrifice it at the beginning of your next end step."],
	["If the creature you control entered this turn, put a +1/+1 counter on it", "(?i)(if the creature you control entered this turn, put a \\+1/\\+1 counter on )it\\.", "$1the creature you control."],
	["the creature you control deals twice that much damage instead", "(?i)(target creature you control deals damage equal to its power) (to target creature an opponent controls)\\. if ~ was kicked, the creature you control deals twice that much damage instead\\.",
		"$1 (twice its power if ~ was kicked) $2."],
	["creatures each with base power or toughness", "(?i)(sacrifice any number of creatures) each (with base power or toughness)", "$1 $2"],
	["When this ability resolves for the third time this turn", "(?i)when this ability resolves for the (second|third) time this turn", "When this ability resolves a $1 time"],
	["then destroy the chosen permanent if", "(?i)choose target creature, planeswalker, or vehicle\\. (mill two cards, then destroy )the chosen permanent (if )", "$1target creature, planeswalker, or Vehicle $2"],
	["on the bottom of your library in any order. If a card named ~ was revealed this way", "(?i)(reveal the top seven cards of your library, then put those cards on the bottom of your library in any order\\.) if a card named ~ was revealed this way",
		"$1 If ~ was among those cards"],
	["tapped 1/1 black Fungus Zombie", "(?i)that attacking player (creates a tapped .+?) that's attacking that opponent", "that player $1 that's attacking the player it's about"],
	["Sand Warrior creature tokens that are red, green, and white at the beginning", "(?i)create x 1/1 sand warrior creature tokens that are red, green, and white at the beginning of your next upkeep, where x is the number of lands you control at that time",
		"at the beginning of your next upkeep, create X 1/1 red, green, and white Sand Warrior creature tokens, where X is the number of lands you control"],
	["mana of any type can be spent to cast them", "(?i)(you may cast spells from among those cards for as long as they remain exiled, and mana of any type can be spent to cast )them", "$1those spells"],
	["If you do, search your library for a Sphinx", "(?i)then you may exile ~ and four cards named ~ from your graveyard\\. if you do, (search your library for a sphinx creature card, put it onto the battlefield, then shuffle)\\.",
		"You may exile four cards named ~ from your graveyard. If you do, exile ~, then $1."],
	["When the permanent you don't control dies this turn", "(?i)when the permanent you don't control dies this turn", "When that permanent dies this turn"],
	["looks at the top three cards of your library, then puts them back", "(?i)that player looks at the top three cards of your library, then puts them back in any order", "that opponent puts the top three cards of your library back in an order they choose"],
	["separates them into a face-down pile and a face-up pile. Put one pile", "(?i)target opponent looks at the top four cards of your library and separates them into a face-down pile and a face-up pile\\. put one pile",
		"look at the top four cards of your library. Target opponent separates them into a face-down pile and a face-up pile. Put one pile"],
	["~ deals damage to any target equal to 1 plus the number of instant", "(?i)~ deals damage to any target equal to (1 plus the number of instant and sorcery spells cast before that spell this turn)", "~ deals X damage to any target, where X is $1"],
	["Choose target creature or planeswalker. If it was dealt noncombat damage this turn", "(?i)(choose target creature or planeswalker\\. if )it (was dealt noncombat damage this turn)", "$1that permanent $2"],
	["Put a +1/+1 counter on the creature you control if the gift was promised", "(?i)put a (\\+1/\\+1) counter on the creature you control if the gift was promised\\.", "If the gift was promised, put a $1 counter on the creature you control."],
	["Return it to the battlefield under its owner's control tapped and attacking at the beginning of that player's next declare attackers step", "(?i)exile ~\\. return it to the battlefield under its owner's control tapped and attacking at the beginning of that player's next declare attackers step\\. it can't be blocked that combat\\.",
		"Exile ~ until its owner's next declare attackers step, when it comes back attacking and unblockable."],
	["you may copy the other. If you do", "(?i)whenever a player casts a card, if it has the same name as one of the cards exiled with ~, you may copy the other\\.", "Whenever a player casts a nontoken spell with the same name as a card exiled with ~, you may copy the other one."],
	["Otherwise, you may put a face-up exiled card they own", "(?i)otherwise, (you may put a face-up exiled card they own into their graveyard)", "Failing that, $1"],
	["who cast one or more sorcery spells this turn. ~ deals", "(?i)choose a player who cast one or more sorcery spells this turn\\. ~ deals damage to that player equal to half the damage dealt by one of those sorcery spells this turn, rounded down",
		"~ deals half the damage a sorcery dealt this turn, rounded down, to the player who cast that sorcery"],
	["When that creature leaves the battlefield, return ~ from exile", "(?i)when that creature leaves the battlefield, return ~ from exile to the battlefield under its owner's control", "It returns to the battlefield under its owner's control once that creature leaves the battlefield"],
	["and that's blocking that creature. Exile those tokens", "(?i)for each creature attacking you or a planeswalker you control, create a token that's a copy of that creature and that's blocking that creature\\. exile those tokens at end of combat",
		"Each creature attacking you or a planeswalker you control is blocked by a token copy of it that's exiled at end of combat"],
	["its controller may pay {1}. If that player doesn't, creatures you control blocking", "(?i)for each attacking creature without flying, its controller may pay (\\{\\d+\\})\\. if that player doesn't, creatures you control blocking that creature gain first strike until end of turn",
		"Creatures you control blocking a creature without flying gain first strike until end of turn unless that creature's controller pays $1"],
	["An opponent chooses from among them a creature card, a land card", "(?i)reveal the cards in your library\\. an opponent chooses from among them a creature card, a land card, and a noncreature, nonland card\\. you put the chosen cards into your hand\\. then shuffle",
		"Reveal your library and put a creature card, a land card, and a noncreature, nonland card of an opponent's choice from it into your hand, then shuffle"],
	["and dealt by the creature this turn", "(?i)tap target creature that player controls\\. that creature deals damage equal to its power to the player\\. prevent all combat damage that would be dealt to and dealt by the creature this turn",
		"Tap target creature the active player controls. That creature deals damage equal to its power to its controller. Prevent all combat damage that would be dealt to and dealt by that creature this turn"],
	["Sacrifice it when you lose control of ~", "(?i)put that card onto the battlefield under your control\\. sacrifice it when you lose control of ~", "put that card onto the battlefield under your control and sacrifice it when you lose control of ~"],
	["puts the cards from their hand on top of their library", "(?i)target opponent puts the cards from their hand on top of their library\\. search that player's library for that many cards\\. the player puts those cards into their hand, then shuffles",
		"Target opponent puts their hand on top of their library, then gets that many cards of your choice from it and shuffles"],
	["When that token leaves the battlefield, put the exiled card", "(?i)when that token leaves the battlefield, put the exiled card into your hand", "The exiled card goes to your hand once that token leaves the battlefield"],
	["the top card of that player's library, and any face-down creatures", "(?i)look at (target player's hand), (the top card of that player's library), and any (face-down creatures) they control", "Look at $1. Look at $2. Look at the $3 that player controls"],
	["to the battlefield unless any player pays", "(?i)discard a card at random\\. if you discard a creature card this way, return it from your graveyard to the battlefield unless any player pays (\\d+) life",
		"discard a card at random and return it to the battlefield if it's a creature card, unless any player pays $1 life"],
	["If it shares a card type with that permanent, you may reveal", "(?i)look at the top card of your library\\. if it shares a card type with that permanent, you may reveal that card and put it into your hand",
		"look at the top card of your library, revealing it and putting it into your hand if you wish when it shares a card type with that permanent"],
	["or chose a Dragon as you cast ~, ~ deals damage", "(?i)if you revealed a dragon card or chose a dragon as you cast ~, ~ deals damage equal to the power of that card or creature instead", "It deals damage equal to the power of the Dragon you revealed or chose as you cast ~ instead of that much"],
	["had the highest result, ~ can't attack those players", "(?i)each player rolls a d20\\. if one or more opponents had the highest result, ~ can't attack those players or planeswalkers they control this combat",
		"each player rolls a d20, and ~ can't attack an opponent with the highest result or planeswalkers they control this combat"],
	["choose target player and any number of target attacking creatures their opponents control", "(?i)choose target player and any number of target attacking creatures their opponents control\\. those creatures are now attacking that player",
		"any number of target attacking creatures are now attacking target player who doesn't control them"],
	["and that player may draw a card. If they do, that player can't attack you", "(?i)you draw a card and that player may draw a card\\. if they do, that player can't attack you or permanents you control during their next turn",
		"you draw a card and that player may draw a card so that they can't attack you or permanents you control during their next turn"],
	["That player puts ~ from its owner's graveyard onto the battlefield", "(?i)choose target opponent\\. that player puts ~ from its owner's graveyard onto the battlefield under their control at the beginning of the next end step",
		"target opponent puts ~ from its owner's graveyard onto the battlefield under their control at the beginning of the next end step"],
	["a copy of the exiled card attacking that opponent", "(?i)for each opponent, create a tapped token that's a copy of the exiled card attacking that opponent\\. at the beginning of your next end step, sacrifice those tokens",
		"create a tapped token copy of the exiled card attacking each opponent, sacrificed at the beginning of your next end step"],
	["four or more times this game, put it onto the battlefield", "(?i)shuffle it into your library from your graveyard\\. if you've cycled a card named ~ four or more times this game, put it onto the battlefield from your graveyard instead",
		"shuffle it into your library from your graveyard, or put it onto the battlefield instead with four cards named ~ cycled this game"],
	["Each opponent sacrifices the creatures in their chosen pile", "(?i)each opponent separates the creatures they control into two piles\\. for each opponent, you choose one of their piles\\. each opponent sacrifices the creatures in their chosen pile",
		"Each opponent separates the creatures they control into two piles and sacrifices the pile of your choice"],
	["If the player does, they may cast a spell from among other cards", "(?i)that player exiles it\\. if the player does, they may cast a spell from among other cards exiled with ~ without paying its mana cost",
		"that player exiles it and may cast another card exiled with ~ without paying its mana cost"],
	["exile it and up to one creature that saddled it", "(?i)at end of combat, exile it and up to one creature that saddled it this turn, then return those cards to the battlefield under their owner's control",
		"at end of combat, exile and return it together with up to one creature that saddled it this turn"],
	["in any order. If you do, return ~ to its owner's hand. Otherwise, draw", "(?i)(if you do, return ~ to its owner's hand\\. )otherwise, (draw three cards)", "$1If you don't, $2"],
	["to each player who sacrificed a Plains this way", "(?i)each player who tapped a land for mana this turn sacrifices a land of their choice\\. ~ deals (\\d+) damage to each player who sacrificed a plains this way",
		"each player who tapped a land for mana this turn sacrifices a land, and ~ deals $1 damage to those who sacrificed a Plains"],
	["you may exile ~ from your graveyard. When you do, return each nonland", "(?i)you may exile ~ from your graveyard\\. when you do, (return each nonland)", "if ~ is in your graveyard, you may exile ~. If you do, $1"],
	["from among those nonland cards without paying", "(?i)from among those nonland cards without paying", "from among cards exiled this way without paying"],
	["as it resolves. If you do, it becomes plotted", "(?i)exile that spell instead of putting it into your graveyard as it resolves\\. if you do, it becomes plotted", "exile that spell plotted instead of putting it into your graveyard as it resolves"],
	["Destroy all other nonland permanents", "(?i)choose a nonland permanent you don't control, then each other player chooses a nonland permanent they don't control that hasn't been chosen this way\\. destroy all other nonland permanents",
		"Each player, starting with you, chooses another nonland permanent they don't control, and all nonland permanents but those are destroyed"],
	["reveals exactly the chosen number of cards", "(?i)choose a number greater than 0 and a color\\. target opponent reveals their hand\\. if that opponent reveals exactly the chosen number of cards of the chosen color, you draw a card",
		"Choose a number greater than 0 and a color, then target opponent reveals their hand and you draw a card if it has exactly that many cards of that color"],
]


static func sentence(r: OracleIr, s: String) -> bool:
	return _sizes(r, s) or _those(r, s) or _back(r, s) or _seats(r, s) or _choices(r, s) or _whole(r, s) or _aimed(r, s) or _fights(r, s) or TernWords.sentence(r, s)


# --- How big, how much, how often ---------------------------------------------------------------------------------------------------

static func _sizes(r: OracleIr, s: String) -> bool:
	## "target land you control becomes a creature with haste and "~'s power and toughness are each equal to the number of lands you control.""
	var m := _m("^(target land you control) becomes a creature with (\\w+) and \"~'s power and toughness are each equal to (the number of .+?)\\.?\"$", s)
	if m != null:
		var size: Variant = r._amount_phrase(m.get_string(3))
		var slot := _aim(r, m.get_string(1))
		var kw: Variant = r._keywords(m.get_string(2))
		return size is Dictionary and slot >= 0 and kw is Array and _add(r, "PUMP", {"target": slot, "power": 0, "toughness": 0, "keywords": kw, "base_pt": [size, size], "live": true,
			"change": {"card_add": ["Creature"]}, "duration": "PERMANENT"})
	## "put a +1/+1 counter on each of them for every three cards in your graveyard" (after the tokens)
	m = _m("^put a (\\S+) counter on each of them for every (\\w+) (.+)$", s)
	if m != null and not _of_kind(r, ["CREATE_TOKEN"]).is_empty() and OracleIr._num(m.get_string(2)) > 1:
		var of: Variant = r._count_expr(m.get_string(3))
		return of is Dictionary and not OracleIr.has_note(of) and _add(r, "PUT_COUNTER", {"created": true, "name": m.get_string(1), "n": (of as Dictionary).merged({"div": OracleIr._num(m.get_string(2))})})
	## "That's twice as much for an X of 6 or more." (after "~ deals X damage divided as you choose among ...")
	m = _m("^that's twice as much for an x of (\\d+) or more$", s)
	if m != null:
		var split := _of_kind(r, ["SPLIT_AMONG", "DAMAGE_DIVIDED", "DEAL_DAMAGE"])
		if not split.has("n"):
			return false
		split["n"] = {"expr": "COND_PICK", "cond": {"x_min": int(m.get_string(1))}, "yes": {"expr": "X", "mult": 2}, "no": split["n"]}
		return true
	## "create a green Fungus Dinosaur creature token with base power and toughness each equal to the total power of those creatures"
	m = _m("^create an? ([a-z ]+ creature token)( with .+?)? with base power and toughness each equal to (.+)$", s)
	if m != null:
		var big: Variant = r._amount_phrase(m.get_string(3))
		if not big is Dictionary or OracleIr.has_note(big):
			return false
		var had: Variant = r._x_override
		r._x_override = big
		var made := _said(r, "create an X/X %s%s" % [m.get_string(1), m.get_string(2)])
		r._x_override = had
		return made
	## "Put a +1/+1 counter on that token for each Aura and Equipment attached to ~."
	m = _m("^put a (\\S+) counter on that token for each (.+)$", s)
	if m != null and not _last(r, "CREATE_TOKEN").is_empty():
		var of: Variant = r._count_expr(m.get_string(2))
		return of is Dictionary and not OracleIr.has_note(of) and _add(r, "PUT_COUNTER", {"created": true, "name": m.get_string(1), "n": of})
	## "~ deals 2 damage divided as you choose among any number of targets, or X if ~'s madness cost was paid."
	m = _m("^(~ deals (?:x|\\d+) damage divided as you choose among .+?), or (twice x|x) if (.+)$", s)
	if m != null:
		var at := r._effects.size()
		var cond := _cond(r, m.get_string(3).to_lower())
		if cond.is_empty() or not _said(r, m.get_string(1)) or r._effects.size() != at + 1 or not (r._effects[at]["params"] as Dictionary).has("n"):
			return false
		var p: Dictionary = r._effects[at]["params"]
		p["n"] = {"expr": "COND_PICK", "cond": cond, "yes": {"expr": "X", "mult": 2} if m.get_string(2).to_lower().begins_with("twice") else {"expr": "X"}, "no": p["n"]}
		return true
	## "Target creature you control deals damage equal to its power (twice its power if ~ was kicked) to target creature an opponent controls."
	m = _m("^(target creature you control deals damage equal to )its power \\(twice its power if (~ was kicked)\\) (to target .+)$", s)
	if m != null:
		var cond := _cond(r, m.get_string(2).to_lower())
		if cond.is_empty() or not _said(r, m.get_string(1) + "twice its power " + m.get_string(3)) or _last(r, "BITE").get("mult") != 2 or not (_last(r, "BITE")["by"] as Dictionary).has("target"):
			return false
		var one := {"expr": "TARGET_POWER", "target": int(_last(r, "BITE")["by"]["target"])}
		_last(r, "BITE")["n"] = {"expr": "COND_PICK", "cond": cond, "yes": one.merged({"mult": 2}), "no": one}
		return true
	## "~ gets bonuses equal to that card's power and toughness until end of turn" (after "exile the top card of your library")
	if s.to_lower() == "~ gets bonuses equal to that card's power and toughness until end of turn":
		return _add(r, "PUMP", {"self": true, "power": {"expr": "EXILED", "stat": "power"}, "toughness": {"expr": "EXILED", "stat": "toughness"}, "keywords": [], "duration": "END_OF_TURN"})
	## "If ~'s power is 1 or more, it gets -1/-0 until end of turn and put a -0/-1 counter on target creature blocking or blocked by ~."
	m = _m("^if ~'s power is (\\d+) or more, it (gets \\S+ until end of turn) and (put .+)$", s)
	if m != null:
		var from := r._effects.size()
		return _said(r, "~ " + m.get_string(2)) and _said(r, m.get_string(3)) and _when(r, from, _atleast({"expr": "SELF_POWER", "memo": "strong"}, int(m.get_string(1))))
	## "you may pay {2} for each wage counter on it", "destroy ~ unless you pay {1} for each music counter on it"
	m = _m("^(?:you may pay|(destroy ~) unless you pay) \\{(\\d+)\\} for each (.+)$", s)
	if m != null:
		var each: Variant = r._count_expr(m.get_string(3).replace(" on it", " on ~"))
		if not each is Dictionary or OracleIr.has_note(each):
			return false
		r._pay_links += 1
		var link := "paid_%d" % r._pay_links
		_add(r, "PAY_OPTIONAL", {"link": link, "cost": "{X}", "x": (each as Dictionary).merged({"mult": int(m.get_string(2))})})
		return m.get_string(1) == "" or _add(r, "DESTROY", {"self": true, "if_not_link": link})
	## "If it doesn't have "...," it gains that ability."
	m = _m("^if it doesn't have \"(.+?),?\" it gains that ability$", s)
	if m != null and _it(r) >= 0 and OracleIr.quote_reads(m.get_string(1).trim_suffix(".") + "."):
		return _add(r, "LEARN_TEXT", {"target": _it(r), "text": m.get_string(1).trim_suffix(".") + "."})
	## "Put a lifelink counter on it if you control a white permanent other than that creature or ~."
	m = _m("^put a (\\S+) counter on it if you control an? (white|blue|black|red|green) permanent other than that creature or ~$", s)
	if m != null and _it(r) >= 0:
		return _add(r, "PUT_COUNTER", {"target": _it(r), "name": m.get_string(1), "n": 1}) and _when(r, r._effects.size() - 1, _atleast({"expr": "OTHERS_OF", "target": _it(r),
			"query": {"permanent": true, "controller": "SOURCE_CONTROLLER", "color": OracleIr.COLOR_LETTERS[m.get_string(2).to_lower()], "other": true}}))
	return false


# --- What those cards, creatures or players get -----------------------------------------------------------------------------------

static func _those(r: OracleIr, s: String) -> bool:
	## "goad each creature your opponents control that's enchanted by an Aura you control"
	if s.to_lower() == "goad each creature your opponents control that's enchanted by an aura you control":
		return _add(r, "GOAD", {"each": {"type": "creature", "controller": "OPPONENT", "has_attached": {"subtype": "Aura", "controller": "SOURCE_CONTROLLER"}}})
	## "Then put a creature card from among them onto the battlefield under your control." (after "exile the top seven cards of that player's library")
	var m := _m("^(?:then )?(you may )?put (an?|any number of) ([a-z ]*?)cards? (?:from among them|exiled this way) onto the battlefield under your control$", s)
	if m != null and not _of_kind(r, ["EXILE_TOP"]).is_empty():
		var like := _cards(r, (m.get_string(3) + "card").strip_edges()) if m.get_string(3) != "" else {}
		if m.get_string(3) != "" and like.is_empty():
			return false
		return _add(r, "BRING_EXILED", {"filter": like, "n": 1 if m.get_string(2).to_lower() != "any number of" else 1000, "may": m.get_string(1) != "" or m.get_string(2).to_lower() == "any number of"})
	## "you may put any number of land cards that player owns from exile onto the battlefield under your control"
	m = _m("^(?:then )?you may put any number of ([a-z ]+?) cards that player owns from exile onto the battlefield under your control$", s)
	if m != null and _seat_slot(r) >= 0:
		var like := _cards(r, m.get_string(1) + " card")
		return not like.is_empty() and _add(r, "BRING_EXILED", {"filter": like, "n": 1000, "may": true, "whose": "TARGET_%d" % _seat_slot(r)})
	## "for as long as ~ remains tapped, if a triggered ability of that creature triggers, that ability triggers an additional time"
	if s.to_lower() == "for as long as ~ remains tapped, if a triggered ability of that creature triggers, that ability triggers an additional time" and _it(r) >= 0:
		return _add(r, "PUMP", {"target": _it(r), "power": 0, "toughness": 0, "keywords": ["Triggers twice"], "duration": {"while": "TAPPED"}})
	## "each player loses all unspent mana"
	if s.to_lower() == "each player loses all unspent mana":
		return _add(r, "NO_MANA", {"who": "EACH_PLAYER"})
	## "each player chooses up to seven cards in their hand, then shuffles the rest into their library"
	m = _m("^each player chooses up to (\\w+) cards in their hand, then shuffles the rest into their library$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _add(r, "KEEP_CARDS", {"n": OracleIr._num(m.get_string(1))})
	## "Then put all cards exiled this way into their owners' hands."
	if s.to_lower().trim_prefix("then ") == "put all cards exiled this way into their owners' hands" and not _of_kind(r, ["EXILE_ALL"]).is_empty():
		return _add(r, "RETURN_MOVED", {"from": "EXILE", "to": "HAND"})
	## "Players dealt damage this way can't cast noncreature spells this turn."
	m = _m("^players dealt damage this way (can't cast .+? this turn)$", s)
	if m != null:
		var t0 := r._targets.size()
		if not _said(r, "target player " + m.get_string(1)) or _last(r, "BAN").is_empty() or r._targets.size() != t0 + 1:
			return false
		r._targets.resize(t0)
		_last(r, "BAN").erase("target")
		_last(r, "BAN")["who"] = "HURT"
		return true
	## "Prevent all damage that would be dealt to those permanents this turn." (after "Permanents you control with counters on them gain ...")
	if s.to_lower() == "prevent all damage that would be dealt to those permanents this turn" and _last(r, "PUMP").get("each") is Dictionary:
		return _add(r, "SAFE_NOW", {"query": (_last(r, "PUMP")["each"] as Dictionary).duplicate(true)})
	## "choose any number of creatures with different powers. Each of them gets +X/+X and gains vigilance until end of turn"
	m = _m("^choose any number of ([a-z ]+) with different (powers|mana values)$", s)
	if m != null:
		var like := _things(r, m.get_string(1))
		return not like.is_empty() and _add(r, "DO_SOME", {"act": "PICK", "any": true, "query": like, "unlike": "power" if m.get_string(2).to_lower() == "powers" else "mv", "who": "CONTROLLER"})
	m = _m("^each of them (gets? .+|gains? .+)$", s)
	if m != null and str(_last(r, "DO_SOME").get("act", "")) == "PICK":
		if not _said(r, "~ " + m.get_string(1)) or _last(r, "PUMP").is_empty() or not bool(_last(r, "PUMP").get("self", false)):
			return false
		_last(r, "PUMP").erase("self")
		_last(r, "PUMP")["each"] = {"picked": true}
		return true
	## "Those lands become 4/4 Elemental creatures with trample." (after a search that put them onto the battlefield)
	m = _m("^those lands become (\\d+)/(\\d+) (\\w+) creatures(?: with (.+))?$", s)
	if m != null and not _of_kind(r, ["SEARCH", "SEARCH_LIBRARY"]).is_empty() and SubtypeDb.is_creature_type(m.get_string(3)):
		var kws: Variant = r._keywords(m.get_string(4)) if m.get_string(4) != "" else []
		return kws is Array and _add(r, "PUMP", {"moved": true, "power": 0, "toughness": 0, "keywords": kws, "base_pt": [int(m.get_string(1)), int(m.get_string(2))],
			"change": {"card_add": ["Creature"], "creature_add": [SubtypeDb.canonical(m.get_string(3))]}, "duration": "PERMANENT"})
	## "You may cast spells from among those cards for as long as they remain exiled, and mana of any type can be spent to cast those spells."
	## (after "Exile all creature cards from target player's graveyard.")
	if s.to_lower().trim_prefix("you may ") == "cast spells from among those cards for as long as they remain exiled, and mana of any type can be spent to cast those spells" and not _last(r, "SWEEP").is_empty():
		return _add(r, "PERMIT", {"any": "TYPE", "cast_only": true, "until": "EXILED"})
	## "create a 4/4 white Angel creature token with flying that's tapped and attacking that player" (the one the trigger is about)
	m = _m("^(create an? .+ tokens?.*? (?:that's|that are) tapped and attacking) that player$", s)
	if m != null and r._event_on in ["EV_ATTACK", "ATTACKS"]:
		if not _said(r, m.get_string(1)) or not bool(_last(r, "CREATE_TOKEN").get("attacking", false)):
			return false
		_last(r, "CREATE_TOKEN")["attacking"] = "DEFENDER"
		return true
	## "~ isn't a creature until end of turn"
	if s.to_lower() == "~ isn't a creature until end of turn":
		return _add(r, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": [], "change": {"card_remove": ["Creature"]}, "duration": "END_OF_TURN"})
	## "Its activated abilities can't be activated." (for good, after "Put a petrification counter on target creature. It becomes ...")
	if s.to_lower() == "its activated abilities can't be activated" and _it(r) >= 0 and str(_last(r, "PUMP").get("duration", "")) == "PERMANENT":
		return _add(r, "PUMP", {"target": _it(r), "power": 0, "toughness": 0, "keywords": ["Can't activate abilities"], "duration": "PERMANENT"})
	return false


# --- What comes back, and when --------------------------------------------------------------------------------------------------------

static func _back(r: OracleIr, s: String) -> bool:
	## "return ~ from your graveyard to the battlefield tapped and attacking with a +1/+1 counter on it"
	var m := _m("^(return ~ from your graveyard to the battlefield tapped and attacking) with an? (\\S+) counter on it$", s)
	if m != null:
		var at := r._effects.size()
		if not _said(r, m.get_string(1)) or _of_kind(r, ["RETURN_SELF_FROM_GY"], at).is_empty():
			return false
		_of_kind(r, ["RETURN_SELF_FROM_GY"], at)["counter"] = m.get_string(2)
		return true
	## "If a creature card is put into a graveyard this way, return it to the battlefield under your control." (after "Destroy target creature.")
	m = _m("^if a (creature) card is put into a graveyard this way, return it to the battlefield under your control and sacrifice it at the beginning of your next end step$", s)
	if m != null and not _of_kind(r, ["DESTROY"]).is_empty():
		return _add(r, "RETURN_MOVED", {"from": "GRAVEYARD", "to": "BATTLEFIELD", "mine": true, "only": {"type": "creature"}}) \
			and _add(r, "DELAY", {"step": "END", "whose": "YOURS", "action": "SACRIFICE", "ref": "LAST_MOVED"})
	## "put a +1/+1 counter on the creature you control" (of two targets: "target creature you control and target creature you don't control")
	m = _m("^put a (\\S+) counter on the creature you control$", s)
	if m != null:
		for i in r._targets.size():
			if (r._targets[i].get("query", {}) as Dictionary).get("controller") == "SOURCE_CONTROLLER":
				return _add(r, "PUT_COUNTER", {"target": i, "name": m.get_string(1), "n": 1})
		return false
	## "Choose target permanent card in your graveyard. If it has mana value 3 or less, you may put it onto the battlefield. If you don't put it
	## onto the battlefield, put it into your hand."
	m = _m("^if it has mana value (\\d+) or less, you may put it onto the battlefield$", s)
	if m != null and r._targets.size() == 1 and str(r._targets[0]["kind"]) == "CARD_IN_ZONE":
		r._pay_links += 1
		var link := "may_%d" % r._pay_links
		_add(r, "MAY", {"link": link, "prompt": "Put it onto the battlefield? If you don't, it goes to your hand.", "if_target_matches": {"target": 0, "query": {"mv_max": int(m.get_string(1))}}})
		return _add(r, "GRAVE_CARD_MOVE", {"target": 0, "to": "BATTLEFIELD", "if_link": link})
	if s.to_lower() == "if you don't put it onto the battlefield, put it into your hand" and not _last(r, "GRAVE_CARD_MOVE").is_empty() and _last(r, "GRAVE_CARD_MOVE").has("if_link"):
		return _add(r, "GRAVE_CARD_MOVE", {"target": 0, "to": "HAND", "if_not_link": str(_last(r, "GRAVE_CARD_MOVE")["if_link"])})
	## "If you do, exile ~, then search your library for a Sphinx creature card, ..."
	m = _m("^exile ~, then (search your library for .+)$", s)
	if m != null and r._is_spell:
		return _add(r, "SELF_EXILE_ON_RESOLVE", {}) and OracleIr.ShortWords._rest(r, m.get_string(1))
	## "Choose target creature with mana value less than X. Search your library for a creature card with the same name as that creature, ..."
	m = _m("^choose (target .+? with mana value (?:less than x|\\d+ or less))$", s)
	if m != null:
		return _aim(r, m.get_string(1)) >= 0
	## "return target artifact card from your graveyard to the battlefield if its mana value is less than or equal to their total power"
	m = _m("^(return target .+? card from your graveyard to the battlefield) if its mana value is less than or equal to (their total power)$", s)
	if m != null:
		var most: Variant = r._amount_phrase(m.get_string(2))
		var at := r._effects.size()
		if not most is Dictionary or not _said(r, m.get_string(1)) or r._effects.size() != at + 1 or not (r._effects[at]["params"] as Dictionary).has("target"):
			return false
		r._effects[at]["params"]["if_target_matches"] = {"target": int(r._effects[at]["params"]["target"]), "query": {"limits": {"mv_max": most}}}
		return true
	m = _m("^search your library for a (creature|permanent) card with the same name as that creature, put it onto the battlefield( tapped)?, then shuffle$", s)
	if m != null and _it(r) >= 0:
		return _add(r, "SEEK", {"zones": ["LIBRARY"], "picks": [{"n": 1, "like": [{"what": "name", "of": {"target": _it(r)}}], "filter": {"type": "creature"} if m.get_string(1).to_lower() == "creature" else {"permanent": true}}],
			"parts": [{"n": "ALL", "to": "BATTLEFIELD", "tapped": m.get_string(2) != ""}]})
	## "Search that player's library for a card with the same name and put it onto the battlefield under your control. Then that player shuffles."
	if s.to_lower() == "search that player's library for a card with the same name and put it onto the battlefield under your control" and _it(r) >= 0:
		return _add(r, "SEARCH", {"whose": "CONTROLLER_OF_TARGET_%d" % _it(r), "zones": ["LIBRARY"], "picks": [{"n": 1, "filter": {"same_name_as": "TARGET_%d" % _it(r)}}], "to": "BATTLEFIELD"})
	## "choose up to one target card in a graveyard that was discarded or put there from a library this turn. Put that card into its owner's hand."
	if s.to_lower() == "choose up to one target card in a graveyard that was discarded or put there from a library this turn":
		r._add_target("CARD_IN_ZONE", {"zone": "GRAVEYARD", "any_owner": true, "any": [{"discarded_turn": true}, {"put_there": "LIBRARY"}]})
		r._targets[-1]["optional"] = true
		return true
	if s.to_lower() == "put that card into its owner's hand" and not r._targets.is_empty() and str(r._targets[-1]["kind"]) == "CARD_IN_ZONE" and r._effects.is_empty():
		return _add(r, "GRAVE_CARD_MOVE", {"target": r._targets.size() - 1, "to": "HAND"})
	return false


# --- What players do -----------------------------------------------------------------------------------------------------------------

static func _seats(r: OracleIr, s: String) -> bool:
	## "You and target opponent each flip a coin. ~ deals 1 damage to each player whose coin comes up tails. Repeat this process until ..."
	var m := _m("^you and target opponent each flip a coin$", s)
	if m != null:
		r._add_target("PLAYER", {"opponent": true})
		return _add(r, "BOTH_FLIP", {"target": r._targets.size() - 1})
	if s.to_lower() == "~ deals 1 damage to each player whose coin comes up tails" and _last(r, "BOTH_FLIP").has("target"):
		_last(r, "BOTH_FLIP")["n"] = 1
		return true
	if s.to_lower() == "repeat this process until both players' coins come up heads on the same flip" and _last(r, "BOTH_FLIP").has("n"):
		_last(r, "BOTH_FLIP")["again"] = true
		return true
	## "For each opponent, choose up to one target creature that player controls. ~ deals damage equal to ... to each of those creatures."
	m = _m("^~ deals damage equal to (the greatest .+?) to (?:that creature|each of those creatures)$", s)
	if m != null and _it(r) >= 0:
		var n: Variant = r._amount_phrase(m.get_string(1))
		return n is Dictionary and not OracleIr.has_note(n) and _add(r, "DEAL_DAMAGE", {"n": n, "target": _it(r)})
	## "~ deals X damage to a random opponent"
	m = _m("^~ deals (x|\\d+) damage to a random opponent$", s)
	if m != null:
		var n: Variant = r._amt(m.get_string(1))
		return n != null and _add(r, "DEAL_DAMAGE", {"n": n, "who": "RANDOM_FOE"})
	## "That player may search their library for that many basic land cards, put those cards onto the battlefield tapped, then shuffle."
	m = _m("^that player may search their library for that many (.+? cards), put those cards onto the battlefield( tapped)?, then shuffle$", s)
	if m != null and not _of_kind(r, ["EXILE_ALL"]).is_empty() and _seat_slot(r) >= 0:
		var p := _of_kind(r, ["EXILE_ALL"])
		var key := str(p.get_or_add("tally", "gone_%d" % r._effects.size()))
		var like := _cards(r, m.get_string(1).trim_suffix("s"))
		return not like.is_empty() and _add(r, "AS_PLAYERS", {"who": "TARGET_%d" % _seat_slot(r), "link": _next_link(r), "may": true, "prompt": "Search your library for that many basic lands?",
			"do": [{"kind": "SEARCH_LIBRARY", "params": {"filter": like, "n": {"expr": "TALLY", "key": key}, "to": "BATTLEFIELD", "tapped": m.get_string(2) != "", "as_seat": true}}]})
	## "defending player chooses a nonland card in your graveyard. Return that card to your hand. ~ gets +X/+0 until end of turn, where X is the
	## mana value of that card"
	m = _m("^defending player chooses an? (.+? card) in your graveyard$", s)
	if m != null:
		var like := _cards(r, m.get_string(1))
		return not like.is_empty() and _add(r, "DO_SOME", {"act": "HAND", "zone": "GRAVEYARD", "query": like, "who": "CONTROLLER", "asks": "DEFENDER", "must": true, "n": 1, "tally": "handed"})
	if s.to_lower() == "return that card to your hand" and str(_last(r, "DO_SOME").get("asks", "")) == "DEFENDER":
		return true
	## "each opponent loses ... Then for each opponent who has less life than you, create ..."
	m = _m("^(?:then )?for each opponent who has less life than you, (create an? .+)$", s)
	if m != null:
		var at := r._effects.size()
		if not _said(r, m.get_string(1)) or r._effects.size() != at + 1 or _last(r, "CREATE_TOKEN").get("count") != 1:
			return false
		_last(r, "CREATE_TOKEN")["count"] = {"expr": "POORER_FOES"}
		return true
	## "that player sacrifices a creature of their choice that they controlled since the beginning of the turn"
	m = _m("^(that player sacrifices an? [a-z ]+ of their choice) that they controlled since the beginning of the turn$", s)
	if m != null:
		if not _said(r, m.get_string(1)) or not _last(r, "SACRIFICE").get("query") is Dictionary:
			return false
		_last(r, "SACRIFICE")["query"] = (_last(r, "SACRIFICE")["query"] as Dictionary).merged({"settled": true})
		return true
	## "If they lost life this turn, they reveal their hand, you choose a nonland card from it, and they discard that card. Otherwise, they
	## discard a card." (after "choose target opponent")
	m = _m("^if they lost life this turn, they reveal their hand, you choose an? (.+? card) from it, and they discard that card$", s)
	if m != null and _seat_slot(r) >= 0:
		var like := _cards(r, m.get_string(1))
		return not like.is_empty() and _add(r, "DISCARD_CHOSEN", {"target": _seat_slot(r), "filter": like}) and _when(r, r._effects.size() - 1, _atleast(_bled(r)))
	if s.to_lower() == "otherwise, they discard a card" and not _last(r, "DISCARD_CHOSEN").is_empty() and _seat_slot(r) >= 0:
		return _add(r, "DISCARD", {"n": 1, "who": "TARGET_%d" % _seat_slot(r)}) and _when(r, r._effects.size() - 1, {"done": _bled(r), "max": 0})
	## "that opponent puts the top three cards of your library back in an order they choose"
	m = _m("^that opponent puts the top (\\w+) cards of your library back in an order they choose$", s)
	if m != null and _seat_slot(r) >= 0:
		return _add(r, "FOE_ORDERS", {"n": OracleIr._num(m.get_string(1)), "who": "TARGET_%d" % _seat_slot(r)})
	## "~'s owner draws a card, then that player may put a land card from their hand onto the battlefield"
	m = _m("^~'s owner draws a card, then that player may put an? (.+? card) from their hand onto the battlefield$", s)
	if m != null:
		var like := _cards(r, m.get_string(1))
		return not like.is_empty() and _add(r, "AS_PLAYERS", {"who": "SOURCE_OWNER", "link": _next_link(r), "do": [{"kind": "DRAW", "params": {"n": 1, "as_seat": true}},
			{"kind": "PUT_FROM_HAND", "params": {"optional": true, "tapped": false, "query": like, "as_seat": true}}]})
	return false


## How much life the player chosen for this has lost this turn.
static func _bled(r: OracleIr) -> Dictionary:
	return {"expr": "BLED", "target": _seat_slot(r)}


# --- What you may do, and what follows ----------------------------------------------------------------------------------------------

static func _choices(r: OracleIr, s: String) -> bool:
	## "When one or more nonland cards are exiled this way, put that many +1/+1 counters on target attacking creature.", "When you discard one or
	## more nonland cards this way, tap up to that many target creatures ...", "..., ~ deals twice that much damage to target creature"
	var m := _m("^when (?:one or more (.*?)cards are exiled this way|you discard one or more (.*?)cards this way), (.+)$", s)
	if m != null:
		var made := _of_kind(r, ["AS_PLAYERS", "EXILE_FROM"] if m.get_string(2) == "" and s.to_lower().begins_with("when one") else ["DISCARD", "DO_SOME"])
		var kind := (m.get_string(1) + m.get_string(2)).strip_edges()
		var like := _cards(r, kind + " card") if kind != "" else {}
		if made.is_empty() or (kind != "" and like.is_empty()):
			return false
		if made.has("do"):
			made = (made["do"] as Array)[0]["params"] if str((made["do"] as Array)[0]["kind"]) == "EXILE_FROM" else {}
			if made.is_empty():
				return false
		var n := {"expr": "TALLY", "key": str(made.get_or_add("tally", "some_%d" % r._effects.size()))}
		if not like.is_empty():
			n["query"] = like
		var twice := _m("\\btwice that (?:much|many)\\b", m.get_string(3)) != null
		var had: Variant = r._x_override
		r._x_override = n.merged({"mult": 2}) if twice else n.duplicate(true)
		var body := RegEx.create_from_string("(?i)\\b(?:twice )?that (?:much|many)\\b").sub(m.get_string(3), "X", true)
		var refl: Dictionary = r._reflexive(body) if body != m.get_string(3) else {}
		r._x_override = had
		if refl.is_empty():
			return false
		(refl["params"] as Dictionary)["if_cond"] = _atleast(n)
		r._effects.append(refl)
		return true
	## "When this ability resolves for the third time this turn, ~ fights up to one target creature you don't control."
	m = _m("^when this ability resolves a (second|third|fourth) time, (.+)$", s)
	if m != null:
		var refl: Dictionary = r._reflexive(m.get_string(2))
		if refl.is_empty():
			return false
		(refl["params"] as Dictionary)["if_cond"] = {"nth_resolve": {"second": 2, "third": 3, "fourth": 4}[m.get_string(1).to_lower()]}
		r._effects.append(refl)
		return true
	## "Otherwise, you may put a face-up exiled card they own into their graveyard." (after "You may choose a nonland card from it. If you do, ...")
	if s.to_lower() == "failing that, you may put a face-up exiled card they own into their graveyard" and not _of_kind(r, ["SEARCH"]).is_empty() and _seat_slot(r) >= 0:
		var key := str(_of_kind(r, ["SEARCH"]).get_or_add("tally", "taken"))
		return _add(r, "EXILE_TO_YARD", {"who": "TARGET_%d" % _seat_slot(r)}) and _when(r, r._effects.size() - 1, {"done": {"expr": "TALLY", "key": key}, "max": 0})
	## "remove a counter from a creature or planeswalker you control" (in "You may ... If you do, ...")
	m = _m("^remove a counter from an? ([a-z ]+) you control$", s)
	if m != null:
		var like := _things(r, m.get_string(1) + " you control")
		return not like.is_empty() and _add(r, "TAKE_ONE", {"query": like, "link": "took_%d" % r._effects.size()})
	## "Choose target creature with mana value 3 or less. If ~ was kicked, instead choose target creature. Exile the chosen creature, then its
	## controller gains life equal to its mana value."
	m = _m("^if ~ was kicked, instead choose (target .+)$", s)
	if m != null and r._targets.size() == 1 and r._effects.is_empty():
		var slot := _aim(r, m.get_string(1))
		if slot != 1:
			return false
		r._targets[0]["only_if"] = {"kicked": false}
		r._targets[1]["only_if"] = {"kicked": true}
		return true
	if s.to_lower() == "exile the chosen creature, then its controller gains life equal to its mana value" and r._targets.size() == 2 and r._targets[1].get("only_if") == {"kicked": true}:
		for i in 2:
			_add(r, "MOVE_ZONE", {"target": i, "to": "EXILE"})
			_add(r, "GAIN_LIFE", {"n": {"expr": "TARGET_MV", "target": i}, "who": "CONTROLLER_OF_TARGET_%d" % i})
		return true
	return false

# --- Sentences that stand for one effect of its own -----------------------------------------------------------------------------------

## [the sentence, the effect, its params ("$1": what the first group says, a number when it's one)]
const WHOLE := [
	["~ deals half the damage a sorcery dealt this turn, rounded down, to the player who cast that sorcery", "BACKDRAFT", {}],
	["each creature attacking you or a planeswalker you control is blocked by a token copy of it that's exiled at end of combat", "MIRRORED", {}],
	["creatures you control blocking a creature without flying gain first strike until end of turn unless that creature's controller pays (\\{\\d+\\})", "FLATS", {"cost": "$1"}],
	["reveal your library and put a creature card, a land card, and a noncreature, nonland card of an opponent's choice from it into your hand, then shuffle", "FOE_FINDS",
		{"kinds": [{"label": "a creature card", "q": {"type": "creature"}}, {"label": "a land card", "q": {"type": "land"}}, {"label": "a noncreature, nonland card", "q": {"none": [{"type": "creature"}, {"type": "land"}]}}]}],
	["put that card onto the battlefield under your control and sacrifice it when you lose control of ~", "BITE_BACK", {}],
	["discard a card at random and return it to the battlefield if it's a creature card, unless any player pays (\\d+) life", "RIFT", {"life": "$1"}],
	["look at the top card of your library, revealing it and putting it into your hand if you wish when it shares a card type with that permanent", "TOP_CARD_DECIDE",
		{"filter": {"like_event": true}, "may": true, "reveal": false, "to": "HAND"}],
	["each player rolls a d20, and ~ can't attack an opponent with the highest result or planeswalkers they control this combat", "ROLL_OFF", {}],
	["create a tapped token copy of the exiled card attacking each opponent, sacrificed at the beginning of your next end step", "LEGION", {}],
	["each opponent separates the creatures they control into two piles and sacrifices the pile of your choice", "EXAMPLE", {}],
	["that player exiles it and may cast another card exiled with ~ without paying its mana cost", "POOL", {}],
	["each player who tapped a land for mana this turn sacrifices a land, and ~ deals (\\d+) damage to those who sacrificed a plains", "DESOLATE", {"n": "$1"}],
	["exile that spell plotted instead of putting it into your graveyard as it resolves", "LATE_PLOT", {}],
	["each player, starting with you, chooses another nonland permanent they don't control, and all nonland permanents but those are destroyed", "FORTUNATE", {}],
	["exile ~ until its owner's next declare attackers step, when it comes back attacking and unblockable", "STEP_OUT", {}],
	["(?:until end of turn, )?your opponents and creatures your opponents control with hexproof can be the targets of spells and abilities you control as though they didn't have hexproof", "OPEN_FOES", {}],
	["exile the top card of your library face down and look at it", "EXILE_TOP", {"n": 1, "face_down": "LOOK", "link": true}],
	["remove all counters from any number of artifacts, creatures, and enchantments", "DRAIN_OFF", {"query": {"type_any": ["artifact", "creature", "enchantment"]}}],
	["(?:until your next turn, )?you can't be attacked except by creatures with flying and/or islandwalk", "SANCTUARY", {}],
]


static func _whole(r: OracleIr, s: String) -> bool:
	for row in WHOLE:
		var m := _m("^%s$" % str(row[0]), s)
		if m == null:
			continue
		var p := (row[2] as Dictionary).duplicate(true)
		for k in p:
			if str(p[k]) == "$1":
				p[k] = int(m.get_string(1)) if m.get_string(1).is_valid_int() else m.get_string(1)
		return _add(r, str(row[1]), p)
	return false


## What is delayed until a step: effects without targets of their own.
static func _later(step: String, effects: Array, text: String) -> Dictionary:
	return {"step": step, "whose": "ANY", "ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "effects": effects, "restrictions": [], "text": text}}


# --- One-of-a-kind effects with a target ------------------------------------------------------------------------------------------------

static func _aimed(r: OracleIr, s: String) -> bool:
	var t := s.to_lower()
	## "exile it and choose target creature an opponent controls. It returns ... once that creature leaves the battlefield" (Lucius)
	var m := _m("^exile it and choose (target .+)$", s)
	if m != null and str(r._event_on) == "DIES":
		return _said(r, "exile it") and _aim(r, m.get_string(1)) >= 0
	if t == "it returns to the battlefield under its owner's control once that creature leaves the battlefield" and _it(r) >= 0:
		return _add(r, "WAIT_FOR", {"target": _it(r), "to": "BATTLEFIELD"})
	if t == "the exiled card goes to your hand once that token leaves the battlefield" and not _of_kind(r, ["CREATE_TOKEN"]).is_empty() and not _of_kind(r, ["EXILE_TOP"]).is_empty():
		return _add(r, "WAIT_FOR", {"created": true, "to": "HAND"})
	## "counter target artifact spell you control that isn't the target of an ability from another creature named ~"
	m = _m("^(counter target .+? spell you control) that isn't the target of an ability from another creature named ~$", s)
	if m != null:
		var t0 := r._targets.size()
		if not _said(r, m.get_string(1)) or r._targets.size() != t0 + 1:
			return false
		(r._targets[t0].get_or_add("query", {}) as Dictionary)["unaimed_kin"] = true
		return true
	if t == "target opponent puts their hand on top of their library, then gets that many cards of your choice from it and shuffles":
		var foe: int = r._add_target("PLAYER", {"opponent": true})
		return _add(r, "REDEAL", {"target": foe}) and _add(r, "SEARCH", {"whose": "TARGET_%d" % foe, "zones": ["LIBRARY"], "picks": [{"n": {"expr": "NOTED", "key": "redeal"}, "filter": {}}], "to": "HAND"})
	if t == "choose a number greater than 0 and a color, then target opponent reveals their hand and you draw a card if it has exactly that many cards of that color":
		return _add(r, "GLASS", {"target": r._add_target("PLAYER", {"opponent": true})})
	if t == "target opponent puts ~ from its owner's graveyard onto the battlefield under their control at the beginning of the next end step":
		var foe: int = r._add_target("PLAYER", {"opponent": true})
		return _add(r, "LATER", _later("END", [{"kind": "GIVE_DEAD", "params": {"who": "TARGET_%d" % foe}}], s))
	if t == "look at the top card of that player's library" and _seat_slot(r) >= 0:
		return _add(r, "LOOK_TARGET_TOP", {"target": _seat_slot(r)})
	if t == "look at the face-down creatures that player controls" and _seat_slot(r) >= 0:
		return _add(r, "LOOK_AT_FACE", {"each": {"type": "creature", "face_down": true, "controller": "TARGET_%d" % _seat_slot(r)}})
	## "Choose target attacking or blocking creature whose controller controls an Island." (whatever is done to it follows)
	m = _m("^choose (target .*creature) whose controller controls an? ([a-z]+)$", s)
	if m != null:
		var has := _things(r, m.get_string(2))
		var slot := _aim(r, m.get_string(1)) if not has.is_empty() else -1
		if slot < 0:
			return false
		(r._targets[slot].get_or_add("query", {}) as Dictionary)["seat_has"] = {"query": has, "min": 1}
		return true
	## "its controller chooses target creature one of their opponents controls" (when it died: Necrotic Plague)
	m = _m("^its controller chooses target ([a-z ]+) one of their opponents controls$", s)
	if m != null and str(r._event_on) in ["DIES", "LEAVES"]:
		var q := _things(r, m.get_string(1))
		if q.is_empty():
			return false
		var slot: int = r._add_target("PERMANENT", q.merged({"foe_of_event": true}))
		r._targets[slot]["picker"] = "TRIGGER_PLAYER"
		return true
	if t == "return ~ from its owner's graveyard to the battlefield attached to that creature" and _it(r) >= 0:
		return _add(r, "RETURN_SELF_FROM_GY", {"to": "BATTLEFIELD", "onto": {"target": _it(r)}})
	if t == "return ~ to the battlefield attached to that creature at the beginning of the next end step" and not _last(r, "RETURN_DIED").is_empty():
		return _add(r, "LATER", _later("END", [{"kind": "AURA_BACK", "params": {}}], s))
	if t == "any number of target attacking creatures are now attacking target player who doesn't control them":
		var seat: int = r._add_target("PLAYER", {})
		var slot: int = r._add_target("PERMANENT", {"type": "creature", "attacking": true})
		r._targets[slot].merge({"any_number": true, "optional": true, "relation": "NOT_OF_SEAT", "seat_slot": seat})
		return _add(r, "TURNED_ON", {"seat": seat, "target": slot, "each_target": slot})
	## "gain control of target creature with power less than or equal to ~'s power for as long as ~ remains tapped and that creature's power
	## remains less than or equal to ~'s power"
	m = _m("^(gain control of target creature with power less than or equal to ~'s power for as long as ~ remains tapped) and that creature's power remains less than or equal to ~'s power$", s)
	if m != null:
		var at := r._effects.size()
		if not _said(r, m.get_string(1)) or r._effects.size() != at + 1 or not (r._effects[at]["params"] as Dictionary).has("target") or not (r._effects[at]["params"] as Dictionary).has("duration"):
			return false
		r._effects[at]["params"]["duration"] = {"while": "LEASH"}
		r._effects.insert(at, {"kind": "LEASH", "params": {"target": r._effects[at]["params"]["target"]}})
		return true
	if t == "destroy target creature if it shares a color with the most common color among all permanents or a color tied for most common":
		var t1 := r._targets.size()
		return _said(r, "destroy target creature", _atleast({"expr": "COMMON_COLOR", "target": t1}))
	if t == "put ~'s counters on that creature and attach an equipment that was attached to ~ to that creature" and _it(r) >= 0:
		return _add(r, "LEGACY", {"target": _it(r)})
	## "the next time a source of your choice would deal damage to you this turn, instead that source deals that much damage to you and ~ deals
	## that much damage to that source's controller"
	m = _m("^(the next time a source of your choice would deal damage to you this turn), instead that source deals that much damage to you and (~ deals that much damage to that source's controller)$", s)
	if m != null:
		if not r._clause(m.get_string(1) + ", prevent that damage") or not r._clause("if damage is prevented this way, " + m.get_string(2)):
			return false
		var guard := _last(r, "SHIELD")
		if not guard.has("then"):
			return false
		guard["passes"] = true
		return true
	return false


# --- The rest of what this batch says ---------------------------------------------------------------------------------------------------

static func _fights(r: OracleIr, s: String) -> bool:
	var t := s.to_lower()
	var its := "TRIGGER_PLAYER"
	if t == "copy the other one":
		return _add(r, "TWIN_COPY", {})
	if t == "you may cast the copy without paying its mana cost" and not _of_kind(r, ["TWIN_COPY"]).is_empty():
		return _add(r, "CAST_EXILED", {})
	if t == "reselect which player ~ is attacking" or t == "you may reselect which player ~ is attacking":
		return _add(r, "RE_ATTACK", {"self": true, "seats": true})
	var m := _m("^you may have ~ become a copy of an (artifact or creature) card from among those cards until end of turn$", s)
	if m != null:
		return _add(r, "SEEM", {"filter": {"type_any": ["artifact", "creature"]}})
	m = _m("^you may put an? (.+? card) with mana value less than or equal to that damage from your hand onto the battlefield$", s)
	if m != null and r._event_on == "COMBAT_DAMAGE_TO_PLAYER":
		var like := _cards(r, m.get_string(1))
		return not like.is_empty() and _add(r, "PUT_FROM_HAND", {"optional": true, "tapped": false, "pick": [{"n": 1, "filter": like.merged({"limits": {"mv_max": {"expr": "EVENT_AMOUNT"}}})}]})
	m = _m("^you may put an? (.+? card) with mana value less than or equal to (.+) onto the battlefield from your hand or graveyard(?: with (\\w+) (\\S+) counters? on it)?$", s)
	if m != null:
		var like := _cards(r, m.get_string(1))
		var most: Variant = r._amount_phrase(m.get_string(2))
		if like.is_empty() or not most is Dictionary or OracleIr.has_note(most):
			return false
		var p := {"zones": ["HAND", "GRAVEYARD"], "filter": like.merged({"limits": {"mv_max": most}}), "may": true}
		if m.get_string(4) != "":
			p.merge({"counter": m.get_string(4), "n": OracleIr._num(m.get_string(3))})
		return _add(r, "BRING_CARD", p)
	## "It deals damage equal to the power of the Dragon you revealed or chose as you cast ~ instead of that much."
	if t == "it deals damage equal to the power of the dragon you revealed or chose as you cast ~ instead of that much":
		var hit := _last(r, "DEAL_DAMAGE")
		if not hit.has("n"):
			return false
		hit["n"] = {"expr": "COND_PICK", "cond": {"cost_paid": true}, "yes": {"expr": "COST", "stat": "power"}, "no": hit["n"]}
		return true
	if t == "you draw a card and that player may draw a card so that they can't attack you or permanents you control during their next turn" and r._damaged_player:
		return _add(r, "DRAW", {"n": 1}) and _add(r, "AS_PLAYERS", {"who": its, "link": _next_link(r), "may": true, "prompt": "Draw a card? You can't attack that player on your next turn then",
			"do": [{"kind": "DRAW", "params": {"n": 1, "as_seat": true}}, {"kind": "PEACE", "params": {"who": its}}]})
	m = _m("^you may exile a card from your hand with a number of time counters on it equal to its mana value$", s)
	if m != null:
		return _add(r, "EXILE_FROM", {"zones": ["HAND"], "may": true, "did_link": r._done_link() if not r._effects.is_empty() else "held_1"}) \
			and _add(r, "SUSPEND_CARD", {"n": {"expr": "EXILED_MV"}, "has": true, "cards": "IT", "if_link": _last_link(r)})
	m = _m("^each player exiles (\\w+) permanents they control and/or cards from their hand$", s)
	if m != null:
		var n: Variant = r._amt(m.get_string(1))
		return not OracleIr.has_note(n) and _add(r, "SHED", {"n": n})
	if t == "if you cast a spell this way, pay life equal to its mana value rather than pay its mana cost" and not _of_kind(r, ["PERMIT"]).is_empty():
		_of_kind(r, ["PERMIT"])["life"] = true
		return true
	m = _m("^it becomes an? (\\w+) creature with (.+?) and base power and toughness equal to ~'s power and toughness$", s)
	if m != null and _it(r) >= 0 and SubtypeDb.is_creature_type(SubtypeDb.canonical(m.get_string(1))):
		var kw: Variant = r._keywords(m.get_string(2))
		return kw is Array and not (kw as Array).is_empty() and _add(r, "BECOME_CREATURE", {"target": _it(r), "power": {"expr": "SELF_POWER"}, "toughness": {"expr": "SELF_TOUGHNESS"},
			"subtypes": [SubtypeDb.canonical(m.get_string(1))], "keywords": kw, "duration": "PERMANENT"})
	if t == "at end of combat, exile and return it together with up to one creature that saddled it this turn":
		return _add(r, "LATER", _later("END_COMBAT", [{"kind": "FETCH_PAIR", "params": {}}], s))
	m = _m("^shuffle it into your library from your graveyard, or put it onto the battlefield instead with (\\w+) cards named ~ cycled this game$", s)
	if m != null:
		var often := _atleast({"expr": "CYCLED_NAMED"}, OracleIr._num(m.get_string(1)))
		var at := r._effects.size()
		return _add(r, "SELF_TO_LIBRARY_SHUFFLE", {}) and _when(r, at, {"not": often}) and _add(r, "RETURN_SELF_FROM_GY", {"to": "BATTLEFIELD"}) and _when(r, at + 1, often)
	if t == "you may cast that card without paying its mana cost if the two spells have the same mana value" and not _of_kind(r, ["SHOW"]).is_empty():
		return _add(r, "CAST_EXILED", {"cards": "SHOWN"}) and _when(r, r._effects.size() - 1, {"done": {"expr": "SAME_MV_SHOWN"}, "min": 1})
	if t == "you may cast it without paying its mana cost" and str(r._full_line).to_lower().contains("if ~ is in your graveyard, you may pay ") and not _of_kind(r, ["PAY_OPTIONAL"]).is_empty():
		return _add(r, "CAST_EXILED", {"cards": "SELF_YARD"})
	if t == "until your next turn, if a source would deal damage to that player or a permanent that player controls, it deals double that damage instead" and r._damaged_player:
		return _add(r, "HURT_MORE", {"who": its})
	return false


## Amounts, null for others.
static func amount(r: OracleIr, p: String) -> Variant:
	var t := p.to_lower().strip_edges()
	if t == "1 plus the number of instant and sorcery spells cast before that spell this turn":
		return {"expr": "CAST_BEFORE_IT", "query": {"type_any": ["instant", "sorcery"]}, "add": 1}
	if t == "the damage dealt to your opponents this turn":
		return {"expr": "FOES_HURT_TURN"}
	## (the creatures that died together, or attacked together)
	if t in ["the total power of those creatures", "their total power"] and r._event_on in ["DIES", "ATTACKS"] and _of_kind(r, ["DO_SOME"]).is_empty():
		return {"expr": "POWER_OF_THOSE"}
	if t == "twice the number of counters removed this way" and not _of_kind(r, ["DRAIN_OFF"]).is_empty():
		return {"expr": "STRIPPED", "mult": 2}
	if t == "the mana value of that card" and str(_last(r, "DO_SOME").get("tally", "")) != "":
		return {"expr": "TALLY", "key": str(_last(r, "DO_SOME")["tally"]), "stat": "mana value"}
	return TernWords.amount(r, p)


## "for each ...", null for others.
static func count(r: OracleIr, p: String) -> Variant:
	var t := p.to_lower().strip_edges()
	if t in ["spell or ability that caused one or more players to guess or to group cards or permanents into a pile this turn"]:
		return {"expr": "GUESSES"}
	if t in ["creature goaded this way", "creatures goaded this way"] and _last(r, "GOAD").get("each") is Dictionary:
		return {"query": (_last(r, "GOAD")["each"] as Dictionary).duplicate(true)}
	## ("other than @": the Aura that lent the ability)
	if t == "instant and sorcery spells cast before that spell this turn":
		return {"expr": "CAST_BEFORE_IT", "query": {"type_any": ["instant", "sorcery"]}}
	var m := _m("^aura and equipment attached to ~( other than @\\d*)?$", t)
	if m != null:
		var q := {"permanent": true, "subtype_any": ["Aura", "Equipment"], "attached_to_source": true}
		if m.get_string(1) != "":
			q["not_id"] = int(m.get_string(1).trim_prefix(" other than @"))
		return {"query": q}
	return TernWords.count(r, p)


static func condition(r: OracleIr, t: String) -> Dictionary:
	var m := _m("^you're attacking (\\w+) or more opponents$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _atleast({"expr": "SEATS_ATTACKED"}, OracleIr._num(m.get_string(1)))
	## "If ~ was cast from your hand and you've cast another spell named ~ this game" (~ is one of them)
	if t in ["you cast another spell named ~ this game", "you've cast another spell named ~ this game"]:
		return _atleast({"expr": "CAST_NAMED"}, 2)
	if t == "you own a card named ~ in exile, in your hand, in your graveyard, and on the battlefield":
		return _atleast({"expr": "ZONES_NAMED"}, 4)
	m = _m("^your opponents control no (\\w+) with (\\S+) counters on them$", t)
	if m != null:
		var q := _things(r, m.get_string(1))
		return {"controls": q.merged({"controller": "OPPONENT", "has_counter": m.get_string(2)}, true), "min": 0, "max": 0} if not q.is_empty() else {}
	m = _m("^there were (\\w+) or more card types among the sacrificed permanents$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _atleast({"expr": "TALLY", "key": "cost", "stat": "types"}, OracleIr._num(m.get_string(1)))
	m = _m("^the ring has tempted you (\\w+) or more times this game$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _atleast({"expr": "RING_TIMES"}, OracleIr._num(m.get_string(1)))
	if t == "~ was among those cards" and not _of_kind(r, ["SHOW"]).is_empty():
		return _atleast({"expr": "SHOWN_TWIN"})
	if t == "no counters were removed this way" and not _of_kind(r, ["REMOVE_COUNTERS", "TAKE_COUNTERS"]).is_empty():
		return {"done": {"expr": "COUNTERS_REMOVED", "memo": "off"}, "min": 0, "max": 0}
	m = _m("^a source you controlled dealt (\\d+) or more damage this turn$", t)
	if m != null:
		return _atleast({"expr": "BIG_SOURCE"}, int(m.get_string(1)))
	if t == "that permanent was dealt noncombat damage this turn" and _it(r) >= 0:
		return _atleast({"expr": "HURT_OFF_COMBAT", "target": _it(r), "memo": "hurt"})
	if t == "it has mana value less than the sacrificed permanent's mana value" and not _of_kind(r, ["SEARCH", "SEARCH_LIBRARY"]).is_empty():
		return _atleast({"expr": "UNDER_PAID"})
	## "Whenever ~ blocks a creature, if at least one other Wall creature is blocking that creature and no non-Wall creatures are blocking that creature"
	m = _m("^(?:at least one other|(no)) (non-)?(\\w+) creatures? (?:is|are) blocking that creature$", t)
	if m != null and SubtypeDb.is_creature_type(SubtypeDb.canonical(m.get_string(3))) and (m.get_string(1) != "") == (m.get_string(2) != ""):
		var kind := SubtypeDb.canonical(m.get_string(3))
		if m.get_string(1) != "":
			return {"done": {"expr": "BLOCKS_ALONG", "query": {"not_subtype": kind}}, "min": 0, "max": 0}
		return _atleast({"expr": "BLOCKS_ALONG", "query": {"subtype": kind}})
	if t == "the creature you control entered this turn" and not r._targets.is_empty():
		return _atleast({"expr": "SLOT_PICK", "target": 0, "query": {"entered_this_turn": true}, "yes": 1, "no": 0})
	if t == "two cards that share all their card types were milled this way" and not _of_kind(r, ["MILL"]).is_empty():
		return _atleast({"expr": "TWIN_MILLED"})
	m = _m("^you return(?:ed)? (\\w+) or more nontoken permanents you control this way$", t)
	if m != null and not _of_kind(r, ["MOVE_ALL"]).is_empty() and OracleIr._num(m.get_string(1)) > 0:
		return _atleast({"expr": "TALLY", "key": str(_of_kind(r, ["MOVE_ALL"]).get_or_add("tally", "home")), "mine": true, "query": {"nontoken": true}}, OracleIr._num(m.get_string(1)))
	m = _m("^you(?:'ve)? cycled a card named ~ (\\w+) or more times this game$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _atleast({"expr": "CYCLED_NAMED"}, OracleIr._num(m.get_string(1)))
	if t == "~ hasn't been exerted this turn":
		return {"done": {"expr": "EXERTED_NOW"}, "min": 0, "max": 0}
	if t == "a creature dealt damage by ~ this turn died":
		return _atleast({"expr": "BITTEN_DEAD"})
	m = _m("^(?:it|~) was crewed by exactly (\\w+) creatures$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"done": {"expr": "CREW_SIZE"}, "min": OracleIr._num(m.get_string(1)), "max": OracleIr._num(m.get_string(1))}
	if t == "that card is returned to its owner's hand this way" and not _of_kind(r, ["RETURN_DIED"]).is_empty():
		return _atleast({"expr": "TALLY", "key": str(_of_kind(r, ["RETURN_DIED"]).get_or_add("tally", "back"))})
	if t == "that creature shares a color with the mana that land produced" and _it(r) >= 0:
		return _atleast({"expr": "LAND_HUE", "target": _it(r)})
	return TernWords.condition(r, t)


static func header(r: OracleIr, h: String) -> Dictionary:
	var t := h.to_lower().trim_suffix(",")
	## (casting a card: a copy of one isn't a card, CR 707.12)
	if t == "a player casts a card":
		var cast: Dictionary = r._header("a player casts a spell")
		if not cast.is_empty():
			(cast.get_or_add("filter", {}) as Dictionary)["query"] = {"nontoken": true}
		return cast
	if t == "you pay ~'s cumulative upkeep":
		return {"on": "EV_DID", "who": "YOU", "scope": "SELF", "is": {"upkeep_paid": true}}
	if t == "fortified land is tapped for mana":
		return {"on": "TAPPED_FOR_MANA", "scope": "HOST", "who": "ANY", "filter": {}}
	## "Whenever a Vehicle crewed by ~ this turn attacks"
	var m := _m("^an? (vehicle|mount) (crewed|saddled) by ~ this turn attacks$", t)
	if m != null:
		return {"on": "ATTACKS", "scope": "ANY", "filter": {"subtype": m.get_string(1).capitalize(), "driven_by_self": m.get_string(2)}}
	return TernWords.header(r, h)


static func line(def: CardDefinition, t: String) -> Array:
	## "Enchanted planeswalker has "[−12]: You get an emblem with '...'""
	var m := _m("^enchanted planeswalker has \"\\[([−+-]?\\d+)\\]: you get an emblem with '(.+)'\"\\.?$", t)
	if m != null and OracleIr.emblem_reads(m.get_string(2)):
		return [OracleIr._st({"scope": "ENCHANTED", "grant_text": "%s: You get an emblem with \"%s\"" % [m.get_string(1).replace("-", "−"), m.get_string(2)]})]
	## "Each other Vehicle and creature you control enters with an additional +1/+1 counter on it if its mana value is 4 or less. Otherwise, it
	## enters with three additional +1/+1 counters on it."
	m = _m("^(each other .+? you control enters with an additional \\+1/\\+1 counter on it) if its mana value is (\\d+) or less\\. otherwise, it enters with (\\w+) additional \\+1/\\+1 counters on it\\.?$", t)
	if m != null:
		var got := _plain(def, m.get_string(1) + ".")
		if got.is_empty() or not (got[0].get("static", {}) as Dictionary).has("enters_extra"):
			return []
		var big: Dictionary = got[0].duplicate(true)
		got[0]["static"]["enters_extra"]["query"] = {"all": [got[0]["static"]["enters_extra"]["query"], {"mv_max": int(m.get_string(2))}]}
		big["static"]["enters_extra"]["query"] = {"all": [big["static"]["enters_extra"]["query"], {"mv_min": int(m.get_string(2)) + 1}]}
		big["static"]["enters_extra"]["n"] = OracleIr._num(m.get_string(3))
		return [got[0], big]
	## "As ~ enters, remove all counters from any number of artifacts, creatures, and enchantments. ~ enters with X +1/+1 counters on it, where
	## X is twice the number of counters removed this way."
	m = _m("^as ~ enters, (remove all counters from any number of [a-z, ]+)\\. ~ enters with x (\\S+) counters on it, where x is twice the number of counters removed this way\\.?$", t)
	if m != null:
		var r := OracleIr.new()
		if not _whole(r, m.get_string(1)):
			return []
		return [_as_enters(r._effects + [{"kind": "PUT_COUNTER", "params": {"self": true, "name": m.get_string(2), "n": {"expr": "STRIPPED", "mult": 2}}}])]
	## "The first time you would create one or more tokens each turn, you may instead create that many tokens that are copies of ..."
	m = _m("^(?:as long as ~ is attached to a creature, )?(?:the first time you would create one or more tokens (each turn|during each of your turns)|if you would create one or more tokens), you may instead (.+?)\\.?$", t)
	if m != null:
		var swap := {} if m.get_string(1) == "" else {"first": "TURN" if m.get_string(1).to_lower() == "each turn" else "YOURS"}
		var what := m.get_string(2).to_lower()
		var host := _m("^create that many tokens that are copies of (?:enchanted|equipped) ([a-z]+)$", what)
		if host != null:
			swap.merge({"host": true, "on": host.get_string(1)})
		elif what == "choose a creature other than ~ and create that many tokens that are copies of that creature":
			swap["pick"] = {"type": "creature"}
		else:
			var each := _m("^create that many (.+? creature tokens(?: with [a-z ]+?)?) or that many (.+? creature tokens(?: with [a-z ]+)?)$", m.get_string(2))
			if each == null:
				return []
			swap["specs"] = []
			for i in [1, 2]:
				var one := OracleIr.FarWords.token_rule("", each.get_string(i), true)
				if one.is_empty():
					return []
				one["called"] = each.get_string(i).replace(" tokens", "")
				(swap["specs"] as Array).append(one)
		return [OracleIr._st({"scope": "NONE", "token_swap": swap})]
	## "If ~ is in your opening hand and you're not the starting player, you may begin the game with ~ on the battlefield with a luck counter on
	## it. If you do, exile a card from your hand."
	m = _m("^if ~ is in your opening hand and you're not the starting player, you may begin the game with ~ on the battlefield with an? (\\w+) counter on it\\. if you do, exile a card from your hand\\.?$", t)
	if m != null:
		return [OracleIr._st({"scope": "NONE", "opening": {"step": "NOW", "whose": "YOURS", "second": true, "ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [],
			"effects": [{"kind": "START_HERE", "params": {"counter": m.get_string(1).to_lower()}}], "restrictions": [], "text": t}}})]
	## "Whenever one or more cards are put into exile from your hand or a spell or ability you control exiles one or more permanents from the
	## battlefield, ..."
	m = _m("^whenever one or more cards are put into exile from your hand or a spell or ability you control exiles one or more permanents from the battlefield, (.+)$", t)
	if m != null:
		var got := _plain(def, "Whenever one or more cards are put into exile from your graveyard, " + m.get_string(1))
		if got.is_empty() or str((got[0]["trigger"] as Dictionary).get("on", "")) != "EV_MOVED":
			return []
		got[0]["trigger"]["from"] = ["HAND"]
		var other: Dictionary = got[0].duplicate(true)
		other["trigger"] = {"on": "LEAVES", "scope": "ANY", "batch": true, "filter": {}, "gone_to": ["EXILE"], "only_when": {"by_yours": true}}
		return [got[0], other]
	## "If you would draw a card during your draw step, instead you may skip that draw. If you do, until your next turn, you can't be attacked
	## except by creatures with flying and/or islandwalk."
	m = _m("^if you would draw a card during your draw step, instead you may skip that draw\\. if you do, (.+?)\\.?$", t)
	if m != null:
		var act: Dictionary = OracleIr.DrawWords.effects(OracleIr.new(), m.get_string(1))
		return [OracleIr._st({"scope": "NONE", "draw_rule": {"who": "YOU", "in_step": true, "may": true, "do": act}})] if not act.is_empty() else []
	## "Reveal the first card you draw on each of your turns. Whenever you reveal a land card this way, ... Whenever you reveal a nonland card
	## this way, ..."
	m = _m("^reveal the first card you draw on each of your turns\\. whenever you reveal a land card this way, (.+?\\.) whenever you reveal a nonland card this way, (.+)$", t)
	if m != null:
		var out: Array = [OracleIr._st({"scope": "NONE", "show_first_draw": "OWN"})]
		for i in [1, 2]:
			var got := _plain(def, "Whenever you draw your first card each turn, " + m.get_string(i))
			if got.is_empty() or str((got[0]["trigger"] as Dictionary).get("on", "")) != "DRAWS":
				return []
			(got[0]["trigger"] as Dictionary).merge({"own_turn": true, "card": {"type": "land"} if i == 1 else {"not_type": "land"}}, true)
			out.append(got[0])
		return out
	## "During your turn, you may cast creature spells from among cards you own exiled with ~ by removing three counters from among creatures you
	## control in addition to paying their other costs."
	m = _m("^during your turn, you may cast ([a-z]+) spells from among cards you own exiled with ~ by removing (\\w+ counters from among creatures you control) in addition to paying their other costs\\.?$", t)
	if m != null:
		var parts: Array = KeywordRules.CastCosts.read_paid("remove " + m.get_string(2).to_lower())
		var kind := _cards(OracleIr.new(), m.get_string(1) + " card")
		return [OracleIr._st({"scope": "NONE", "zone_play": {"zone": "MY_EXILE", "with_source": true, "my_turn": true, "spells": [kind], "parts": parts, "text": "remove " + m.get_string(2).to_lower()}})] \
			if not parts.is_empty() and not kind.is_empty() else []
	return TernWords.line(def, t)
