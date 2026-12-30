extends RefCounted
## Reads lines of one card or a few that no other helper knows: "The owner of target spell or creature puts it on their choice of the top or bottom of
## their library.", "Create a 1/1 Snake, a 2/2 Wolf, and a 3/3 Elephant token.", "Choose up to that many target creatures you control.", ...
## Tried after EdgeWords; what it writes is done by engine/abilities/rim_effects.gd. No class_name: preload it (RimWords).

## Whole texts in words the reader knows (ExtraWords.said_plainly): [has to be in it, pattern, instead].
const TEXT_SAME := [
	["You may put that card onto the battlefield instead of putting it into your hand if a creature died", "(?i)(search your library for a basic land card, reveal it, put it into your hand, then shuffle\\.)\\n(?:Morbid — )?you may put that card onto the battlefield instead of putting it into your hand if a creature died this turn\\.",
		"$1 If a creature died this turn, you may put that card onto the battlefield instead."],
	["Return that card from your graveyard to the battlefield instead if there are seven", "(?i)return target creature card from your graveyard to your hand\\.\\n(?:Threshold — )?return that card from your graveyard to the battlefield instead if there are seven or more cards in your graveyard\\.",
		"If there are seven or more cards in your graveyard, return target creature card from your graveyard to the battlefield. Otherwise, return that card to your hand."],
	["during your main phase, tap that creature and it doesn't untap", "(?i)(target creature gets -4/-0 until end of turn\\.)\\n(draw a card\\.)\\n(?:Addendum — )?(if you cast ~ during your main phase, )tap that creature and it doesn't untap during its controller's next untap step\\.",
		"$1 $2 $3tap that creature. $3that creature doesn't untap during its controller's next untap step."],
	["put +1/+1 counters on that creature equal to its power", "(?i)put (\\+1/\\+1 counters on that creature equal to its power)", "put a number of $1"],

	["target opponent controls. ~ deals damage to that player equal to their total power", "(?i)(destroy all creatures target opponent controls\\. ~ deals damage to that player equal to )their total power", "$1the total power of creatures destroyed this way"],
	["If you sacrifice ~ this way, it deals 6 damage to you", "(?i)sacrifice ~ unless you sacrifice an island\\. if you sacrifice ~ this way, it deals 6 damage to you\\.", "you may sacrifice an Island. If you don't, sacrifice ~ and it deals 6 damage to you."],
	["unless you pay {B}{B}{B}, tap ~", "(?i)unless you pay (\\{B\\}\\{B\\}\\{B\\}), (tap ~ and sacrifice a land of an opponent's choice)\\.", "you may pay $1. If you don't, $2."],
	["Until end of turn, target creature you control gets +1/+1 and target creature an opponent controls gets -1/-1", "(?i)until end of turn, target creature you control gets \\+1/\\+1 and target creature an opponent controls gets -1/-1\\.",
		"Target creature you control gets +1/+1 until end of turn. Target creature an opponent controls gets -1/-1 until end of turn."],
	["and its activated abilities can't be activated", "(?i)until your next turn, up to one target creature gets (\\S+) and its activated abilities can't be activated\\.",
		"Up to one target creature gets $1 until your next turn. Its activated abilities can't be activated until your next turn."],
	["Then that player discards another card at random unless they pay", "(?i)then that player discards another card at random unless they pay (\\{\\d+\\})\\.", "That player may pay $1. If they don't, they discard a card at random."],
	["counter on that Hero for each creature blocking it", "(?i)put a \\+1/\\+1 counter on that hero for each creature blocking it", "put X +1/+1 counters on that creature, where X is the number of creatures blocking it"],
	["from instant spells and from sorcery spells", "(?i)protection from instant spells and from sorcery spells", "protection from instants and from sorceries"],
	["Choose target creature. Whenever it deals combat damage to a player this turn", "(?i)(choose target creature\\. whenever )it( deals combat damage to a player this turn)", "$1that creature$2"],
	["If ~ was kicked, it enters with a +1/+1 counter on it and with \"~ can attack", "(?i)(if ~ was kicked, it enters with a \\+1/\\+1 counter on it) and with \"~ can attack as though it didn't have defender\\.\"",
		"$1.\nAs long as ~ was kicked, ~ can attack as though it didn't have defender."],
	["If ~ was kicked, it enters with flying and with X", "(?i)(if ~ was kicked, it enters )with flying and (with X \\+1/\\+1 counters on it, where X is the discarded card's mana value)\\.",
		"$1$2.\nAs long as ~ was kicked, ~ has flying."],
	["has one or more loyalty counters on him, he's", "(?i)has one or more loyalty counters on him, he's", "has one or more loyalty counters on it, it's"],
	["if you own it, return that card to the battlefield", "(?i)when target creature dies this turn, if you own it, return that card to the battlefield", "when target creature you own dies this turn, return that card to the battlefield"],
	["choose target face-up exiled card. Its owner shuffles it into their library", "(?i)choose target face-up exiled card\\. its owner shuffles it into their library", "shuffle target face-up exiled card into its owner's library"],
	["Reveal a card in your hand, then put that card onto the battlefield if it has the same name as a permanent", "(?i)reveal a card in your hand, then put that card onto the battlefield if it has the same name as a permanent\\.",
		"You may put a permanent card with the same name as a permanent from your hand onto the battlefield."],
	["unless that spell's controller pays {B} or {3}", "(?i)pays \\{B\\} or \\{3\\}", "pays {3/B}"],
	["unless they pay {B} or {3}", "(?i)for each player, ~ deals 1 damage to that player unless they pay \\{B\\} or \\{3\\}", "each player may pay {3/B}. ~ deals 1 damage to each player who doesn't"],
	["Otherwise, it has reach", "(?i)equipped creature has deathtouch during your turn\\. otherwise, it has reach\\.",
		"As long as it's your turn, equipped creature has deathtouch.\nAs long as it's not your turn, equipped creature has reach."],
	["and don't lose the game for having 0 or less life", "(?i)you have no maximum hand size and don't lose the game for having 0 or less life\\.",
		"You have no maximum hand size.\nYou don't lose the game for having 0 or less life."],
	["it can't attack or block, and its activated abilities can't be activated", "(?i)choose target nonland permanent\\. until your next turn, it can't attack or block, and its activated abilities can't be activated\\.",
		"Detain target nonland permanent."],
	["in that player's graveyard", "(?i)(each opponent loses 1 life for each [a-z ]+ card in )that player's graveyard", "$1their graveyard"],
	["You may play target Elemental card", "(?i)you may play target elemental card from your graveyard without", "You may cast target Elemental card from your graveyard without"],
	["ast any number of cards exiled with ~ without", "(?i)cast any number of cards exiled with ~ without", "You may cast any number of spells from among cards exiled with ~ without"],
	["ast any number of red instant", "(?i)cast any number of (red instant and/or sorcery cards from your graveyard without)", "You may cast any number of $1"],
	["create ~ the Returned", "create ~ the Returned, a legendary (\\d+/\\d+ [a-zA-Z ]+? creature token)", "create a legendary $1 named Tuktuk the Returned"],
	["chooses a creature they control and puts", "(?i)(target player) chooses a creature they control and puts (\\w+ \\+1/\\+1 counters?) on it", "$1 puts $2 on a creature they control"],
	["must be blocked if able, and ~ must be blocked", "(?i)~ must be blocked if able, and ~ must be blocked by two or more creatures if able\\.", "~ must be blocked if able.\n~ must be blocked by two or more creatures if able."],
	["until ~ leaves the battlefield", "(?i)(becomes? an? (?:plains|island|swamp|mountain|forest)) until ~ leaves the battlefield", "$1 for as long as ~ remains on the battlefield"],
	["an opponent of your choice gains control of it", "(?i)(if damage would be dealt to ~, prevent that damage and )an opponent of your choice gains control of it", "$1an opponent gains control of ~"],
	["shares a color with it gain \"~ can't block", "(?i)until end of turn, (target creature and each other creature that shares a color with it) gain \"~ can't block\\.\"", "$1 can't block this turn."],
	["planeswalker's controller discards", "(?i)that player or that planeswalker's controller discards", "That player discards"],
	["up to one target artifact, up to one target creature", "(?i)destroy up to one target artifact, up to one target creature, and up to one target land\\.",
		"Destroy up to one target artifact. Destroy up to one target creature. Destroy up to one target land."],
	["onto the battlefield from their hand", "(?i)each other player may put (an artifact or enchantment card) onto the battlefield from their hand", "each opponent may put $1 from their hand onto the battlefield"],
	["to their owners' hands all creatures", "(?i)return to their owners' hands all (creatures with toughness less than or equal to [^.]+)\\.", "Return all $1 to their owners' hands."],
	["creatures able to block it this turn do so", "(?i)until end of turn, (target creature gets \\+\\d/\\+\\d and gains [a-z]+), and all creatures able to block it this turn do so\\.",
		"$1 until end of turn. All creatures able to block it this turn do so."],
	["If ~ was kicked, they get", "(?i)(creatures you control gain [a-z ]+ until end of turn\\. if ~ was kicked, )they get", "$1creatures you control get"],
	["attacking red creatures get", "(?i)attacking red creatures get (\\+\\d/\\+\\d) and attacking white creatures get (\\+\\d/\\+\\d) until end of turn",
		"attacking red creatures get $1 until end of turn and attacking white creatures get $2 until end of turn"],
	["for each card fewer than", "(?i)that player loses 1 life for each card fewer than three in their hand", "that player loses X life, where X is 3 minus the number of cards in their hand"],
	["it connives. When it connives this way", "(?i)(it connives\\.) when it connives this way,", "$1 When you do,"],
	["for each card in your hand until end of turn", "(?i)(gets? [+-]\\d/[+-]\\d) for each card in your hand until end of turn", "$1 until end of turn for each card in your hand"],
	["owner's library third from the top", "(?i)put (?:her|him) into (?:her|his) owner's library third from the top", "put it into its owner's library third from the top"],
	["the bottom of his owner's library", "(?i)put him on the bottom of his owner's library", "put it on the bottom of its owner's library"],
	["they also have vigilance", "(?i)(creatures you control of the chosen type) get \\+1/\\+1\\. as long as you have the city's blessing, they also have vigilance\\.",
		"$1 get +1/+1.\nAs long as you have the city's blessing, $1 have vigilance."],
	["your life total is less than your starting life total, it becomes", "(?i)(your life total is less than your starting life total, )it becomes equal to", "$1your life total becomes equal to"],
	["count the number of permanents you control", "(?i)count the number of permanents you control\\. your life total becomes that number\\.", "your life total becomes equal to the number of permanents you control."],
	["creatures you control have first strike and equip abilities", "(?i)during your turn, creatures you control have first strike and equip abilities you activate cost \\{1\\} less to activate\\.",
		"During your turn, creatures you control have first strike.\nDuring your turn, equip abilities you activate cost {1} less to activate."],
	["This emblem deals", "(?<!: )This emblem deals", "~ deals"],
	["on top of their owners' libraries, then those players shuffle", "(?i)put (~ and (?:target creature|each creature [a-z ]+? it|each creature it's blocking)) on top of their owners' libraries, then those players shuffle(?: their libraries)?\\.",
		"Shuffle $1 into their owners' libraries."],
	["exile ~ from your graveyard", "(?i)(when ~ dies, you may [^.]+\\. if you do, )exile ~ from your graveyard", "$1exile it"],
	["creature card you own exiled with it", "(?i)(return each creature card you own exiled with )it( to the battlefield)", "$1~$2"],
	["creature that's attacking or blocking. You gain", "(?i)target (black or red) creature that's attacking or blocking", "target $1 attacking or blocking creature"],
	["cards from your graveyard on the bottom of your library in any order", "(?i)(target cards from your graveyard on the bottom of your library) in any order", "$1"],
	["~ all Nightstalker permanent cards", "~ all Nightstalker permanent cards", "Return all Nightstalker permanent cards"],
	["loses 2 life plus 2 life for each", "(?i)target player loses 2 life plus 2 life for each (spirit sacrificed this way)\\. you gain that much life", "Target player loses X life and you gain X life, where X is 2 plus twice the number of $1"],
	["on ~, he has", "(?i)(as long as you've put one or more \\+1/\\+1 counters on ~ this turn, )he has", "$1~ has"],
	["and it gains vanishing", "(?i)put two time counters on it and it gains vanishing", "put two time counters on it. ~ gains vanishing"],
	["on each Fungus on the battlefield", "(?i)on each fungus on the battlefield", "on each Fungus"],
	["Goblin, Orc, or Army you control", "Goblin, Orc, or Army you control", "Goblin or Orc or Army you control"],
	["Opponents can't cast spells with the chosen name until your next turn", "(?i)opponents can't cast spells with the chosen name until your next turn", "Your opponents can't cast spells with the chosen name until your next turn"],
	["If enchanted land would be destroyed, instead", "(?i)if enchanted land would be destroyed, instead sacrifice ~ and that land gains indestructible until end of turn\\.", "If enchanted land would be destroyed, sacrifice ~ in its place."],
	["remove all hourglass counters from permanents that player controls", "(?i)remove all hourglass counters from permanents that player controls", "remove all hourglass counters from each permanent that player controls"],
]


## How far ahead (or behind) you are of the opponent with the most life
const LEAD := {"expr": "SUM", "of": [{"expr": "LIFE"}, {"expr": "HIGHEST_LIFE", "opponents": true, "mult": -1}]}


static func _m(pattern: String, s: String) -> RegExMatch:
	return OracleIr.FarWords._m(pattern, s)


static func _add(r: OracleIr, kind: String, params: Dictionary) -> bool:
	return OracleIr.FarWords._add(r, kind, params)


# --- Sentences --------------------------------------------------------------------------------------------------------------------------------------

static func sentence(r: OracleIr, s: String) -> bool:
	return _many(r, s) or _yards(r, s) or _owners(r, s) or _things(r, s) or _instead(r, s) or _singles(r, s)


static func _singles(r: OracleIr, s: String) -> bool:
	## "Return target card exiled with ~ to its owner's hand."
	if _m("^return target card exiled with ~ to its owner's hand$", s) != null:
		var held := r._add_target("CARD_IN_ZONE", {"zone": "EXILE", "any_owner": true, "exiled_with_self": true})
		return held >= 0 and _add(r, "MOVE_EXILED", {"target": held, "to": "HAND"})
	## "Shuffle target face-up exiled card into its owner's library."
	if _m("^shuffle target face-up exiled card into its owner's library$", s) != null:
		var lost := r._add_target("CARD_IN_ZONE", {"zone": "EXILE", "any_owner": true, "face_up": true})
		return lost >= 0 and _add(r, "SHUFFLED_HOME", {"target": lost})
	## "Clash with an opponent. If you win, ... Otherwise, that player discards a card."
	var m := _m("^otherwise, (.+)$", s)
	if m != null and r._coin_link.begins_with("clash_") and not r._effects.is_empty() and str((r._effects[-1]["params"] as Dictionary).get("if_link", "")) == r._coin_link:
		var e0 := r._effects.size()
		if not r._clause(m.get_string(1)):
			return false
		for i in range(e0, r._effects.size()):
			(r._effects[i]["params"] as Dictionary)["if_not_link"] = r._coin_link
		return true
	## "Put two cards from your hand both on top of your library or both on the bottom of your library."
	m = _m("^put (\\w+) cards from your hand both on top of your library or both on the bottom of your library$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _add(r, "HAND_TO_LIBRARY", {"n": OracleIr._num(m.get_string(1)), "where": "either"})
	## "Target creature without first strike, double strike, or vigilance can't attack or block until your next turn."
	m = _m("^target creature without ([a-z ]+), ([a-z ]+), or ([a-z ]+) (can't .+)$", s)
	if m != null:
		var t0 := r._targets.size()
		if not r._clause("target creature without %s %s" % [m.get_string(1), m.get_string(4)]) or r._targets.size() != t0 + 1:
			return false
		var none: Array = []
		for i in [2, 3]:
			var kws := r._keywords(m.get_string(i))
			if kws.size() != 1:
				return false
			none.append({"keyword": kws[0]})
		(r._targets[t0]["query"] as Dictionary)["none"] = none
		return true
	## "Choose a land type." (each time, for "landwalk of the chosen type")
	if _m("^choose a land type$", s) != null and not r._is_spell and r._ability_text.to_lower().contains("landwalk of the chosen type"):
		var probe := OracleIr._read_clean(CardDefinition.new(), "As ~ enters, choose a land type.")
		if probe.size() != 1 or (probe[0]["effects"] as Array).size() != 1:
			return false
		r._effects.append((probe[0]["effects"][0] as Dictionary).duplicate(true))
		return true
	## "At the beginning of the end step on your next turn, sacrifice that token."
	m = _m("^at the beginning of the end step on your next turn, (.+)$", s)
	if m != null:
		var e1 := r._effects.size()
		if not r._clause("at the beginning of your next end step, " + m.get_string(1)) or r._effects.size() != e1 + 1 or str(r._effects[e1]["kind"]) != "DELAY":
			return false
		(r._effects[e1]["params"] as Dictionary)["later_turn"] = true
		return true
	## "Sacrifice a land of an opponent's choice."
	m = _m("^sacrifice an? ([a-z ]+) of an opponent's choice$", s)
	if m != null:
		var q := OracleIr.LateWords._things(r, m.get_string(1))
		return not q.is_empty() and OracleIr.words_known(q) and _add(r, "DO_SOME", {"act": "SACRIFICE", "query": q, "n": 1, "must": true, "who": "CONTROLLER", "asks": "FOE"})
	## "~'s controller sacrifices it, then draws two cards."
	m = _m("^~'s controller sacrifices it, then draws (\\w+) cards$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _add(r, "AS_PLAYERS", {"who": "HOLDER", "link": "seat_%d" % (r._effects.size() + 1), "do": [{"kind": "SACRIFICE", "params": {"self": true}}, {"kind": "DRAW", "params": {"n": OracleIr._num(m.get_string(1)), "as_seat": true}}]})
	## "~ deals 1 damage to that player or a planeswalker that player controls."
	m = _m("^~ deals (\\d+) damage to that player or a planeswalker that player controls$", s)
	if m != null and r._that_player_who() != "":
		return _add(r, "HIT_ONE_OF", {"who": r._that_player_who(), "n": int(m.get_string(1))})
	## "~ deals 7 damage to target opponent, creature an opponent controls, or planeswalker an opponent controls."
	m = _m("^~ deals (\\w+) damage to target opponent, creature an opponent controls, or planeswalker an opponent controls$", s)
	if m != null:
		var any := r._add_target("ANY_TARGET", {"opponent": true, "no_battle": true, "theirs": true})
		return any >= 0 and _add(r, "DEAL_DAMAGE", {"n": r._amt(m.get_string(1)), "target": any})
	## "You may activate the loyalty abilities of planeswalkers you control twice this turn rather than only once."
	if _m("^you may activate the loyalty abilities of planeswalkers you control twice this turn rather than only once$", s) != null:
		return _add(r, "WATCH", {"text": "You may activate the loyalty abilities of planeswalkers you control twice each turn rather than only once.", "until": "END_OF_TURN"})
	return false


## A number in "for each ..." (without "for each")
static func count(r: OracleIr, phrase: String) -> Variant:
	var p := phrase.strip_edges().to_lower()
	if p in ["1 life lost this way", "life lost this way", "of 1 life lost this way"] and r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "LOSE_LIFE"):
		return {"expr": "LIFE_LOST"}
	## "for each Aura you controlled that was attached to it" (a creature that died)
	if p in ["aura you controlled that was attached to it", "auras you controlled that were attached to it"] and r._event_on == "DIES" and not r._self_it:
		return {"expr": "AURAS_WERE"}
	## "the number of creatures you controlled that were destroyed this way"
	var m := _m("^(.+?) you controlled that (?:were|was) (destroyed|exiled|sacrificed) this way$", p)
	if m != null:
		var n: Variant = OracleIr.MoreWords.this_way(r, "%s %s this way" % [m.get_string(1), m.get_string(2)])
		if n is Dictionary and str((n as Dictionary).get("expr", "")) == "TALLY":
			(n as Dictionary)["mine"] = true
			return n
	## "for each creature you controlled that dealt combat damage to a player this turn"
	m = _m("^creatures? you controll?(?:ed)? that dealt combat damage to a player this turn$", p)
	if m != null:
		return {"query": {"type": "creature", "controller": "SOURCE_CONTROLLER", "marked_turn": "hit_player_turn"}}
	## "each counter on that creature" (a target, as it was if it's gone)
	if _m("^(?:of )?counters? on that creature$", p) != null and r._last_slot(range(r._targets.size()), ["PERMANENT"]) >= 0:
		return {"expr": "TARGET_COUNTERS", "target": r._last_slot(range(r._targets.size()), ["PERMANENT"])}
	return null


## Lists and numbers of targets
static func _many(r: OracleIr, s: String) -> bool:
	## "Create a 1/1 green Snake creature token, a 2/2 green Wolf creature token, and a 3/3 green Elephant creature token.", "Create a Treasure token
	## and a 2/2 blue Bird creature token with flying."
	var m := _m("^create ((?:an?|two|three) [^\",]*?tokens?(?: with [a-z ]+)?)(?:, ((?:an?|two|three) [^\",]*?tokens?(?: with [a-z ]+)?),)? and ((?:an?|two|three) [^\",]*?tokens?(?: with [a-z ]+)?)$", s)
	if m != null:
		var e0 := r._effects.size()
		for i in [1, 2, 3]:
			if m.get_string(i) != "" and not r._clause("create " + m.get_string(i)):
				r._effects.resize(e0)
				return false
		return true
	## "Choose up to that many target creatures you control. Put a +1/+1 counter on each of them."
	m = _m("^choose up to that many target (.+)$", s)
	if m != null and r._event_counts and r._targets.is_empty():
		var q := OracleIr.LateWords._things(r, OracleIr.MoreWords.singular(m.get_string(1).get_slice(" ", 0)) + m.get_string(1).substr(m.get_string(1).get_slice(" ", 0).length()))
		if q.is_empty() or not OracleIr.words_known(q):
			return false
		var slot := r._add_target("PERMANENT", q)
		(r._targets[slot] as Dictionary).merge({"optional": true, "times": {"expr": "EVENT_AMOUNT"}}, true)
		return slot >= 0
	## "Any number of target opponents each discard their hands, then draw seven cards."
	m = _m("^any number of target opponents each discard their hands, then draw (\\w+) cards$", s)
	if m != null and r._targets.is_empty() and r._effects.is_empty():
		if not r._clause("target opponent discards their hand, then draws %s cards" % m.get_string(1)) or r._targets.size() != 1:
			return false
		(r._targets[0] as Dictionary).merge({"optional": true, "any_number": true}, true)
		for f in r._effects:
			(f["params"] as Dictionary)["each_target"] = 0
		return true
	## "Exile up to twice X target cards from graveyards."
	if _m("^exile up to twice x target cards from graveyards$", s) != null:
		var many := r._add_target("CARD_IN_ZONE", {"zone": "GRAVEYARD"})
		if many < 0:
			return false
		(r._targets[many] as Dictionary).merge({"optional": true, "times": {"expr": "X", "mult": 2}}, true)
		return _add(r, "EXILE_CARD", {"target": many, "each_target": many})
	## "Shuffle up to four target cards with mana value 3 or greater from your graveyard into your library."
	m = _m("^(shuffle up to \\w+ target cards) with mana value (\\d+) or (less|greater) (from your graveyard into your library)$", s)
	if m != null:
		var t0 := r._targets.size()
		if not r._read_effects(m.get_string(1) + " " + m.get_string(4)) or r._targets.size() == t0:
			return false
		for i in range(t0, r._targets.size()):
			(r._targets[i]["query"] as Dictionary)["mv_max" if m.get_string(3).to_lower() == "less" else "mv_min"] = int(m.get_string(2))
		return true
	## "Tap up to three target creatures. Put a stun counter on one of them.", "Put a stun counter on either of them."
	m = _m("^put an? ([a-z0-9+/-]+) counter on (?:one|either) of them$", s)
	if m != null:
		var among: Array = []
		for i in r._targets.size():
			if str(r._targets[i]["kind"]) == "PERMANENT":
				among.append(i)
		return among.size() > 1 and _add(r, "ONE_OF_THEM", {"name": m.get_string(1), "among": among})
	return false


## Cards in graveyards that somebody else picks
static func _yards(r: OracleIr, s: String) -> bool:
	## "Return target creature card of an opponent's choice from your graveyard to your hand."
	var m := _m("^(return target [a-z ]*card) of an opponent's choice (from your graveyard to your hand)$", s)
	if m != null:
		var t0 := r._targets.size()
		if not r._clause(m.get_string(1) + " " + m.get_string(2)) or r._targets.size() != t0 + 1:
			return false
		(r._targets[t0] as Dictionary)["picker"] = "OPPONENT"
		return true
	## "Mill two cards, then return a nonland card of an opponent's choice from your graveyard to your hand."
	m = _m("^return an? ([a-z ]*)card of an opponent's choice from your graveyard to your hand$", s)
	if m != null:
		var q := _cards(r, m.get_string(1))
		return not q.has("never") and _add(r, "DO_SOME", {"act": "HAND", "zone": "GRAVEYARD", "query": q, "n": 1, "must": true, "who": "CONTROLLER", "asks": "FOE"})
	## "Target opponent chooses an artifact card in their graveyard. Put that card onto the battlefield under your control.", "Each opponent chooses a
	## creature card in their graveyard. Put those cards onto the battlefield under your control.", "Target opponent puts a creature card of their choice
	## from their graveyard onto the battlefield under your control."
	m = _m("^(target opponent|each opponent) chooses an? ([a-z ]+) card in their graveyard$", s)
	var both := m == null
	if m == null:
		m = _m("^(target opponent|each opponent) puts an? ([a-z ]+) card of their choice from their graveyard onto the battlefield under your control$", s)
	if m != null:
		var q2 := _cards(r, m.get_string(2))
		if q2.is_empty() or q2.has("never"):
			return false
		var who := "EACH_OPPONENT"
		if m.get_string(1).to_lower() == "target opponent":
			who = "TARGET_%d" % r._add_target("PLAYER", {"opponent": true})
		var p := {"act": "PLAY", "zone": "GRAVEYARD", "query": q2, "n": 1, "must": true, "who": who, "mine": true}
		if not both:
			p["then"] = true
		return _add(r, "DO_SOME", p)
	if _m("^put (?:that card|those cards) onto the battlefield under your control$", s) != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "DO_SOME" \
			and bool((r._effects[-1]["params"] as Dictionary).get("then", false)):
		(r._effects[-1]["params"] as Dictionary).erase("then")
		return true
	## "Choose three cards in each graveyard. Their owners shuffle those cards into their libraries."
	m = _m("^choose (\\w+) cards in each graveyard$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _add(r, "DO_SOME", {"act": "SHUFFLE", "zone": "GRAVEYARD", "query": {}, "n": OracleIr._num(m.get_string(1)), "must": true, "who": "EACH_PLAYER", "asks": "YOU", "then": true})
	if _m("^their owners shuffle those cards into their libraries$", s) != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "DO_SOME" \
			and bool((r._effects[-1]["params"] as Dictionary).get("then", false)):
		(r._effects[-1]["params"] as Dictionary).erase("then")
		return true
	return false


static func _cards(r: OracleIr, words: String) -> Dictionary:
	if words.strip_edges() == "":
		return {}
	var q: Variant = r._card_filter(words.strip_edges())
	return q if q is Dictionary and OracleIr.words_known(q) else {"never": true}


## What an owner does with it
static func _owners(r: OracleIr, s: String) -> bool:
	## "The owner of target spell or nonland permanent puts it on their choice of the top or bottom of their library."
	var m := _m("^the owner of target spell or (creature|nonland permanent) puts it on their choice of the top or bottom of their library$", s)
	if m != null:
		var slot := r._add_target("SPELL_OR_PERMANENT", {"type": "creature"} if m.get_string(1).to_lower() == "creature" else {"not_type": "land"})
		if slot < 0:
			return false
		(r._targets[slot] as Dictionary)["any_spell"] = true
		return _add(r, "OWNER_TUCKS", {"target": slot})
	## "The owner of up to one target creature draws two cards, then shuffles that creature into their library."
	m = _m("^the owner of (up to one target creature|target creature) draws (\\w+) cards, then shuffles (?:that creature|it) into their library$", s)
	if m != null and OracleIr._num(m.get_string(2)) > 0:
		var on := r._target(m.get_string(1))
		if on < 0:
			return false
		_add(r, "AS_PLAYERS", {"who": "OWNER_OF_TARGET_%d" % on, "link": "seat_%d" % (r._effects.size() + 1), "do": [{"kind": "DRAW", "params": {"n": OracleIr._num(m.get_string(2)), "as_seat": true}}]})
		return _add(r, "TUCK", {"target": on, "where": "shuffle"})
	## "You may return a nonland permanent you own to your hand."
	m = _m("^return an? ([a-z ]*permanent|creature|land|artifact|enchantment) you own to (?:your|its owner's) hand$", s)
	if m != null:
		var q := OracleIr.LateWords._things(r, m.get_string(1))
		if q.is_empty() or not OracleIr.words_known(q):
			return false
		q.erase("controller")
		q["owner"] = "SOURCE_CONTROLLER"
		return _add(r, "DO_SOME", {"act": "HAND", "query": q, "n": 1, "must": true, "who": "CONTROLLER"})
	return false


static func _things(r: OracleIr, s: String) -> bool:
	## "Your opponents can't cast spells with the chosen name until your next turn."
	if _m("^your opponents can't cast spells with the chosen name until your next turn$", s) != null and r._named_now():
		return _add(r, "BAN", {"until": "NEXT_TURN", "who": "EACH_OPPONENT", "ban": {"cast": {"filter": {"same_name_as": "NAMED"}}}})
	## "Shuffle ~ and each creature blocking or blocked by it into their owners' libraries.", "... each creature it's blocking ..."
	var into := _m("^shuffle ~ and each creature (blocking or blocked by it|it's blocking) into their owners' libraries$", s)
	if into != null:
		var foes := {"type": "creature", "in_combat_with_self": true}
		if into.get_string(1).to_lower() == "it's blocking":
			foes["in_combat_with_self"] = "BLOCKED"
		return _add(r, "SHUFFLE_THESE", {"query": foes, "self": true})
	## "It gains haste and "When ~ dies, return it to its owner's hand."" (for good: no duration is given, CR 611.2a)
	var both := _m("^it gains ([a-z ]+) and (\".+\")$", s)
	if both != null and r._self_it:
		var words := r._keywords(both.get_string(1))
		var b0 := r._effects.size()
		if words.is_empty() or not r._clause("it gains " + both.get_string(2)) or r._effects.size() != b0 + 1 or str(r._effects[b0]["kind"]) != "PUMP" \
				or str(r._effects[b0]["params"].get("duration", "")) != "PERMANENT":
			return false
		(r._effects[b0]["params"] as Dictionary)["keywords"] = (r._effects[b0]["params"].get("keywords", []) as Array) + words
		return true
	## "Untap target attacking creature an opponent controls and remove it from combat."
	var m := _m("^(untap target attacking creature) an opponent controls( and remove it from combat)$", s)
	if m != null:
		if not r._clause(m.get_string(1) + m.get_string(2)):
			return false
		(r._targets[-1]["query"] as Dictionary)["controller"] = "OPPONENT"
		return true
	## "Put a +1/+1 counter on each other creature target player controls."
	m = _m("^(put an? \\+1/\\+1 counter on each )other (creature target player controls)$", s)
	if m != null:
		var e0 := r._effects.size()
		if not r._clause(m.get_string(1) + m.get_string(2)) or r._effects.size() != e0 + 1:
			return false
		(r._effects[e0]["params"]["each"] as Dictionary)["none"] = [{"self": true}]
		return true
	## "Whenever equipped creature dies, return that card to the battlefield under your control if it's a Samurai card.", "When enchanted creature dies,
	## return that card to the battlefield under your control with a +1/+1 counter on it."
	m = _m("^(return that card to the battlefield under your control)(?: if it's an? ([a-z]+) card| with an? ([a-z0-9+/-]+) counter on it)$", s)
	if m != null:
		var e1 := r._effects.size()
		if not r._clause(m.get_string(1)) or r._effects.size() != e1 + 1 or str(r._effects[e1]["kind"]) != "RETURN_DIED":
			return false
		if m.get_string(2) != "":
			var only := _cards(r, m.get_string(2))
			if only.is_empty() or only.has("never"):
				return false
			(r._effects[e1]["params"] as Dictionary)["only"] = only
		else:
			(r._effects[e1]["params"] as Dictionary)["counter"] = m.get_string(3)
		return true
	## "Target planeswalker you control deals damage equal to its loyalty to target creature or planeswalker an opponent controls."
	m = _m("^(target planeswalker you control) deals damage equal to its loyalty to (target .+)$", s)
	if m != null:
		var by := r._target(m.get_string(1))
		var to := r._target(m.get_string(2))
		return by >= 0 and to > by and _add(r, "BITE", {"stat": "loyalty", "by": {"target": by}, "to": [{"target": to}]})
	## "Choose target creature you don't control. Each creature you control deals 1 damage to that creature."
	m = _m("^each creature you control deals (\\d+) damage to that creature$", s)
	if m != null and r._last_slot(range(r._targets.size()), ["PERMANENT"]) >= 0:
		return _add(r, "BITE", {"n": int(m.get_string(1)), "by": {"each": {"type": "creature", "controller": "SOURCE_CONTROLLER"}}, "to": [{"target": r._last_slot(range(r._targets.size()), ["PERMANENT"])}]})
	## "Whenever a creature enters, destroy all other creatures that share a color with it."
	if _m("^destroy all other creatures that share a color with it$", s) != null and r._other_it and not r._self_it:
		return _add(r, "DESTROY_ALL", {"query": {"type": "creature", "colored": true, "hue_of": "EVENT"}})
	## "~ deals 2 damage to each creature for each Aura attached to that creature."
	m = _m("^~ deals (\\d+) damage to each creature for each ([a-z]+) attached to that creature$", s)
	if m != null and SubtypeDb.canonical(m.get_string(2)) != "":
		return _add(r, "HIT_EACH", {"query": {"type": "creature"}, "n": {"query": {"subtype": SubtypeDb.canonical(m.get_string(2)), "attached_to_source": true}, "mult": int(m.get_string(1))}})
	## "Target player sacrifices a creature of their choice other than enchanted creature."
	m = _m("^(target player sacrifices a creature)(?: of their choice)? other than enchanted creature$", s)
	if m != null:
		var e2 := r._effects.size()
		if not r._clause(m.get_string(1) + " of their choice") or r._effects.size() != e2 + 1 or not r._effects[e2]["params"].get("query") is Dictionary:
			return false
		(r._effects[e2]["params"]["query"] as Dictionary)["none"] = [{"is_host": true}]
		return true
	## "Put two time counters on it. ~ gains vanishing."
	if _m("^~ gains vanishing$", s) != null:
		return _add(r, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": ["Vanishing"], "duration": "PERMANENT"})
	## "Remove all hourglass counters from each permanent that player controls."
	m = _m("^remove all ([a-z]+) counters from each permanent that player controls$", s)
	if m != null:
		return _add(r, "STRIP_COUNTERS", {"name": m.get_string(1), "who": r._that_player_who()})
	## "Double the toughness of each creature you control until end of turn."
	if _m("^double the toughness of each creature you control until end of turn$", s) != null:
		return _add(r, "DOUBLE_TOUGH", {"query": {"type": "creature", "controller": "SOURCE_CONTROLLER"}})
	return false


## "If you attacked this turn, instead ~ deals 5 damage to that permanent or player and the damage can't be prevented."
static func _instead(r: OracleIr, s: String) -> bool:
	var m := _m("^if (.+), instead ~ deals (\\d+) damage to that permanent or player( and the damage can't be prevented)?$", s)
	if m == null or r._effects.is_empty() or str(r._effects[-1]["kind"]) != "DEAL_DAMAGE" or not (r._effects[-1]["params"] as Dictionary).has("target"):
		return false
	var cond := r._condition(m.get_string(1))
	if cond.is_empty() or not OracleIr.words_known(cond):
		return false
	var low: Dictionary = r._effects[-1]["params"]
	var key := "rim%d" % r._effects.size()
	var high := low.duplicate(true)
	low["if_cond"] = {"once": key, "is": cond, "yes": false}
	high["if_cond"] = {"once": key, "is": cond}
	high["n"] = int(m.get_string(2))
	if m.get_string(3) != "":
		high["unpreventable"] = true
	return _add(r, "DEAL_DAMAGE", high)


# --- Amounts, conditions, headers --------------------------------------------------------------------------------------------------------------------

static func amount(r: OracleIr, phrase: String) -> Variant:
	## "2 plus twice the number of Spirits sacrificed this way"
	var m := _m("^(\\d+) plus twice (the number of .+)$", phrase)
	if m != null:
		var n: Variant = r._amount_phrase(m.get_string(2))
		if n is Dictionary and not (n as Dictionary).is_empty() and not (n as Dictionary).has("div"):
			n["mult"] = 2 * int(n.get("mult", 1))
			n["add"] = 2 * int(n.get("add", 0)) + int(m.get_string(1))
			return n
	## "the number of colors that spell is"
	if phrase.to_lower() == "the number of colors that spell is" and r._spell_trigger:
		return {"expr": "SPELL_COLORS"}
	## "your life total minus the life total of an opponent with the most life"
	if phrase.to_lower() == "your life total minus the life total of an opponent with the most life":
		return LEAD.duplicate(true)
	return null


static func condition(r: OracleIr, t: String) -> Dictionary:
	if t in ["you have the most life or are tied for most life", "you have the most life or tied for most life"]:
		return {"amount": LEAD, "n_min": 0}
	var m := _m("^there are fewer than (\\w+) (.+)$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		var most := r._condition("there are %s or more %s" % [m.get_string(1), m.get_string(2)])
		return {"not": most} if not most.is_empty() else {}
	m = _m("^you(?:'ve)? cast (\\w+) or more instant and(?:/or)? sorcery spells this turn$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"amount": {"expr": "CAST_TURN", "who": "YOU", "words": [], "any_of": ["instant", "sorcery"]}, "n_min": OracleIr._num(m.get_string(1))}
	if t == "~ didn't enter the battlefield this turn":
		return {"not": {"self_is": {"entered_this_turn": true}}}
	if t == "it isn't your main phase":
		return {"not": {"my_turn": true, "main_phase": true}}
	if t in ["~ dealt damage to another creature this turn", "it dealt damage to another creature this turn"]:
		return {"self_is": {"marked_turn": "hurt_creature_turn"}}
	if t in ["~ dealt combat damage to a player this turn", "it dealt combat damage to a player this turn"]:
		return {"self_is": {"marked_turn": "hit_player_turn"}}
	m = _m("^you(?:'ve)? put one or more (\\S+) counters on ~ this turn$", t)
	if m != null:
		return {"self_is": {"laid_turn": m.get_string(1)}}
	return {}


## "If an opponent controls that creature, put a stun counter on it.": about the last target ({} for anything else)
static func target_is(t: String) -> Dictionary:
	if _m("^(?:an opponent controls (?:that creature|that permanent|it)|you don't control (?:that creature|that permanent|it))$", t) != null:
		return {"controller": "OPPONENT"}
	if _m("^it's attacking a battle$", t) != null:
		return {"attacking": true, "attacks": "A_BATTLE"}
	return {}


static func header(r: OracleIr, h: String) -> Dictionary:
	## "Whenever ~ or a creature it's paired with is dealt damage"
	if _m("^~ or a creature it's paired with is dealt damage$", h) != null:
		return {"on": "DAMAGED", "scope": "ANY", "filter": {"any": [{"self": true}, {"paired_with_source": true}]}}
	## "Whenever another creature you control or a land you control dies"
	var m := _m("^another creature you control or an? (land|artifact|enchantment) you control dies$", h)
	if m != null:
		return {"on": "DIES", "scope": "ANY", "filter": {"controller": "SOURCE_CONTROLLER", "any": [{"type": "creature", "none": [{"self": true}]}, {"type": m.get_string(1).to_lower()}]}}
	## "Whenever you put one or more counters on a Goblin, Orc, or Army you control"
	m = _m("^(you put one or more (?:\\+1/\\+1 )?counters on an? )([a-z]+) or ([a-z]+) or ([a-z]+)( you control)$", h)
	if m != null:
		var out := r._header(m.get_string(1) + m.get_string(2) + m.get_string(5))
		if out.is_empty() or not out.get("filter") is Dictionary or not (out["filter"] as Dictionary).has("subtype"):
			return {}
		var kinds: Array = []
		for i in [2, 3, 4]:
			var st := SubtypeDb.canonical(m.get_string(i))
			if st == "":
				return {}
			kinds.append(st)
		(out["filter"] as Dictionary).erase("subtype")
		out["filter"]["subtype_any"] = kinds
		return out
	## "Whenever ~ attacks while you have the most life or are tied for most life"
	m = _m("^~ attacks while (.+)$", h)
	if m != null:
		var cond := r._condition(m.get_string(1))
		if not cond.is_empty() and OracleIr.words_known(cond):
			return {"on": "ATTACKS", "condition": cond}
	## "Whenever you cast a spell using teamwork"
	if _m("^you cast a spell using teamwork$", h) != null:
		var cast := r._header("you cast a spell")
		if cast.is_empty():
			return {}
		cast["filter"] = ((cast.get("filter", {}) as Dictionary)).merged({"query": {"cast_mark": "teamwork"}})
		return cast
	## "When ~'s echo cost is paid"
	if _m("^~'s echo cost is paid$", h) != null:
		return {"on": "ECHO_PAID"}
	## "Whenever a creature is championed with ~" / "When a Faerie is championed with ~"
	m = _m("^an? ([a-z]+) is championed with ~$", h)
	if m != null and (m.get_string(1).to_lower() == "creature" or SubtypeDb.is_creature_type(m.get_string(1))):
		return {"on": "CHAMPIONED", "scope": "SELF", "vs_filter": {} if m.get_string(1).to_lower() == "creature" else {"subtype": SubtypeDb.canonical(m.get_string(1))}}
	return {}


# --- Lines ------------------------------------------------------------------------------------------------------------------------------------------

static func line(def: CardDefinition, t: String) -> Array:
	var low := t.to_lower()
	## "Whenever ~ attacks, blocks, or becomes the target of a spell, ...", "Whenever an opponent discards a card or mills one or more cards, ...": two
	## events that never are the same one
	for row in [["^whenever ~ attacks, blocks, or becomes the target of a spell, (.+)$", "Whenever ~ attacks or blocks, ", "Whenever ~ becomes the target of a spell, "],
			["^whenever an opponent discards a card or mills one or more cards, (.+)$", "Whenever an opponent discards a card, ", "Whenever an opponent mills one or more cards, "]]:
		var two := _m(row[0], t)
		if two != null:
			var one := OracleIr._read_clean(def, row[1] + two.get_string(1) + ".")
			var other := OracleIr._read_clean(def, row[2] + two.get_string(1) + ".")
			return one + other if not one.is_empty() and not other.is_empty() and not OracleIr.has_note(one + other) else []
	## "Whenever ~ attacks, you may sacrifice a Food or pay {2}{W}. When you do, tap target creature an opponent controls."
	var pay := _m("^((?:whenever|when) [^,]+, you may )([^.]+?) or pay ((?:\\{[^}]+\\})+)(\\. when you do, .+)$", t)
	if pay != null:
		var got := OracleIr._read_clean(def, pay.get_string(1) + pay.get_string(2) + pay.get_string(4) + ".")
		if got.size() != 1 or OracleIr.has_note(got) or (got[0]["effects"] as Array).size() != 2 or str(got[0]["effects"][0]["kind"]) != "PAY_OPTIONAL":
			return []
		var link := str(got[0]["effects"][0]["params"]["link"])
		(got[0]["effects"] as Array).insert(1, {"kind": "PAY_OPTIONAL", "params": {"cost": pay.get_string(3), "link": link, "if_not_link": link}})
		return got
	## "As long as ~ is untapped, each spell that would cost less than three mana to cast costs three mana to cast."
	if low == "as long as ~ is untapped, each spell that would cost less than three mana to cast costs three mana to cast":
		return [OracleIr._st({"scope": "NONE", "cost_floor": 3, "condition": {"self_is": {"untapped": true}}})]
	if low == "if a spell or ability would cause its controller to gain life, that player loses that much life instead":
		return [OracleIr._st({"scope": "NONE", "life_gain_loses": "OWN_EFFECTS"})]
	## "Whenever enchanted land is tapped for mana, its controller adds an additional {G} for each Elf on the battlefield."
	var more := _m("^whenever enchanted land is tapped for mana, its controller adds an additional (\\{[WUBRGC]\\}) for each (.+?)(?: on the battlefield)?$", t)
	if more != null:
		var times: Variant = OracleIr.new()._count_expr(more.get_string(2))
		return [OracleIr._st({"scope": "ENCHANTED", "extra_mana": more.get_string(1), "extra_times": times})] if times is Dictionary and OracleIr.words_known(times) else []
	## "If enchanted land would be destroyed, instead sacrifice ~ and that land gains indestructible until end of turn." (see TEXT_SAME)
	if low == "if enchanted land would be destroyed, sacrifice ~ in its place":
		return [OracleIr._st({"scope": "NONE", "guards_host": true})]
	## "If ~ is in a graveyard, effects from spells named Muscle Burst count it as a card named Muscle Burst."
	var m := _m("^if ~ is in a graveyard, effects from spells named (.+) count it as a card named (.+)$", t)
	if m != null and m.get_string(1) == m.get_string(2):
		return [OracleIr._st({"scope": "NONE", "yard_name": m.get_string(1)})]
	## "If a creature you control would connive, instead you draw a card, then that creature connives."
	if low == "if a creature you control would connive, instead you draw a card, then that creature connives":
		return [OracleIr._st({"scope": "NONE", "connive_draw": true})]
	## "Spells and abilities your opponents control can't cause you to discard cards or sacrifice permanents."
	if low == "spells and abilities your opponents control can't cause you to discard cards or sacrifice permanents":
		return [OracleIr._st({"scope": "NONE", "no_forced_sac": true}), OracleIr._st({"scope": "NONE", "no_forced_discard": true})]
	## "Basic lands each player controls have shroud as long as that player controls three or fewer lands."
	m = _m("^basic lands each player controls have shroud as long as that player controls (\\w+) or fewer lands$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return [OracleIr._st({"scope": "ALL", "keywords": ["Shroud"], "query": {"basic_land": true, "type": "land", "seat_has": {"query": {"type": "land"}, "max": OracleIr._num(m.get_string(1))}}})]
	return []
