extends "res://engine/cards/reading.gd"
## Rules text that is still left after PloverWords, asked after it. What these write is carried out by engine/abilities/heron_effects.gd.
## (Rewordings go in TernWords.TEXT_SAME.)
## No class_name: preload it (PloverWords.HeronWords).


const IbisWords := preload("res://engine/cards/ibis_words.gd")


static func sentence(r: OracleIr, s: String) -> bool:
	return _one_piece(r, s) or _two(r, s) or _fate(r, s) or _back(r, s) or _hands(r, s) or _bodies(r, s) or IbisWords.sentence(r, s)


## Sentences that stand for one effect, nothing to work out: "$1" is the number in the first group.
const PIECES := [
	["^~ deals damage to that player equal to the number of cards of a color you choose in their hand, which they reveal$", "HUE_HURT", {}],
	["^copy that spell for another creature of your choice you control that it could target$", "COPY_ENTRY",
		{"of": "TRIGGER", "each": [{"controller": "SOURCE_CONTROLLER", "type": "creature"}], "pick": true}],
	["^each opponent picks a different creature card in your graveyard, and those are returned to the battlefield under your control$", "REJOIN", {}],
	["^put a creature card of your choice from each player's graveyard onto the battlefield under your control as a black zombie in addition with decayed$", "NIGHT_OUT", {}],
	["^you may return a creature card you choose in an opponent's graveyard and one they choose in yours to the battlefield under their owners' control$", "RECLAIM", {}],
	["^that player guesses whether a card you choose in your hand has mana value greater than (\\d+), and a wrong guess lets you cast it without paying its mana cost$", "PREDICAMENT", {"over": "$1"}],
	["^~ deals (\\d+) damage to that player, who may pay any amount of mana to prevent that much of it$", "LEAK", {"n": "$1"}],
	["^copy each ability of a planeswalker of a type you choose that you activate this turn, with new targets if you like$", "WALK_KIN", {}],
	["^a token that's a copy of that creature is created for each flip you won$", "CREATE_TOKEN", {"copy_of": "TRIGGER_OBJECT", "count": {"expr": "FLIPS_WON"}}],
	["^you may cast up to two instant and/or sorcery spells with total mana value (\\d+) or less from your hand and graveyard for free, exiling them afterwards$", "CAST_EXILED",
		{"cards": "BOTH:CONTROLLER", "n": 2, "total_mv": "$1", "filter": {"type_any": ["instant", "sorcery"]}, "exile_after": true}],
	["^search your library for four legendary creature cards with different names, two of which an opponent sends to your hand and the rest back$", "SEEK",
		{"different": "name", "exactly": 4, "opp": {"n": 2, "who": "OPPONENT"}, "parts": [{"n": "CHOSEN", "to": "HAND"}, {"n": "REST", "to": "SHUFFLE"}],
			"picks": [{"filter": {"type": "creature", "legendary": true}, "n": 4}], "reveal": true, "zones": ["LIBRARY"]}],
	["^you may cast instant and sorcery spells with mana value x or less from among them without paying their mana costs$", "CAST_EXILED",
		{"cards": "ALL", "any": true, "filter": {"type_any": ["instant", "sorcery"], "limits": {"mv_max": {"expr": "X"}}}}],
	["^(?:then )?put all cards exiled this way that weren't cast into your graveyard$", "EXILED_REST", {"cards": "ALL", "to": "GRAVEYARD"}],
	["^you may play cards you own exiled this way until the end of your next turn$", "PERMIT", {"cards": "ALL", "filter": {"own": true}, "until": "NEXT_TURN"}],

	["^creatures you control gain flying, fear, first strike, double strike, trample, vigilance, and every kind of landwalk and protection one of them has until end of turn$", "CONCERT", {}],
	["^that player exiles the top card of their library and plays it for free if able, a land straight onto the battlefield$", "FREE_PLAY", {"from": "TOP"}],
	["^that player reveals a card at random from their hand and plays it for free if able, a land straight onto the battlefield$", "FREE_PLAY", {"from": "HAND"}],
	["^(?:then )?you gain life equal to the number of \\S+ counters taken off$", "GAIN_LIFE", {"n": {"expr": "COUNTERS_REMOVED"}}],
]


static func _one_piece(r: OracleIr, s: String) -> bool:
	for row in PIECES:
		var m := _m(str(row[0]), s)
		if m == null:
			continue
		var p: Dictionary = (row[2] as Dictionary).duplicate(true)
		for k in p:
			if p[k] is String and str(p[k]) == "$1":
				p[k] = int(m.get_string(1))
		return _add(r, str(row[1]), p)
	return false


## Two players or two things at once.
static func _two(r: OracleIr, s: String) -> bool:
	if _m("^any number of auras on the battlefield and aura cards from your graveyard and hand become attached to ~ as you choose$", s) != null:
		return _add(r, "GATHER", {}) and _add(r, "BRING", {"zones": ["GRAVEYARD", "HAND"], "query": {"subtype": "Aura"}, "n": 99, "may": true, "onto": {"self": true}})
	if _m("^you and target opponent each draw two cards and may suspend a nonland card from their hand with time counters equal to its mana value$", s) != null:
		var foe := int(r._add_target("PLAYER", {"opponent": true}))
		return foe >= 0 and _add(r, "WEDDING", {"target": foe})
	## (T'Pring: the two creatures were just chosen)
	if _m("^you may have them fight each other, and draw a card for each of the two that dies this turn$", s) != null:
		var n := r._targets.size()
		if n < 2 or r._targets.slice(n - 2).any(func(t: Dictionary) -> bool: return str(t["kind"]) != "PERMANENT"):
			return false
		r._pay_links += 1
		var link := "may_%d" % r._pay_links
		_add(r, "MAY", {"link": link, "prompt": "Have the chosen creatures fight each other?"})
		_add(r, "FIGHT", {"a": n - 2, "b": n - 1, "if_link": link})
		for t in [n - 2, n - 1]:
			_add(r, "PUMP", {"target": t, "power": 0, "toughness": 0, "keywords": [], "grant_text": "When ~ dies, draw a card.", "watch": true, "duration": "END_OF_TURN", "if_link": link})
		return true
	var m := _m("^you may attach an equipment you control to that creature until the beginning of the next end step$", s)
	if m != null:
		return _it(r) >= 0 and _add(r, "LEND_GEAR", {"target": _it(r)})
	## "Then for each opponent with three or more poison counters, you create another one of those tokens."
	m = _m("^(?:then )?for each opponent with (\\w+) or more poison counters, you create another one of those tokens$", s)
	if m != null:
		var made := _last(r, "CREATE_TOKEN")
		if made.is_empty() or not made.has("spec"):
			return false
		var more := made.duplicate(true)
		more["count"] = {"expr": "POISONED_FOES", "min": OracleIr._num(m.get_string(1))}
		return _add(r, "CREATE_TOKEN", more)
	## "If the token isn't a creature, it becomes a 2/2 Robot Villain creature in addition to its other types."
	m = _m("^a token that isn't a creature is an? (\\d+)/(\\d+) ([A-Za-z ]+?) creature in addition to its other types$", s)
	if m != null and not _last(r, "CREATE_TOKEN").is_empty():
		var kinds := _kinds(m.get_string(3))
		return not kinds.is_empty() and _add(r, "STAND_UP", {"pt": [int(m.get_string(1)), int(m.get_string(2))], "kinds": kinds})
	return false


static func _kinds(words: String) -> Array:
	var out: Array = []
	for w in words.split(" ", false):
		var kind := SubtypeDb.canonical(str(w))
		if kind == "" or not SubtypeDb.is_creature_type(kind):
			return []
		out.append(kind)
	return out


## What depends on how something went.
static func _fate(r: OracleIr, s: String) -> bool:
	## "draw a card for every five creature types among non-Borg creatures you control"
	var m := _m("^draw a card for every (\\w+) (creature types among .+)$", s)
	if m != null:
		var each: Variant = r._count_expr(m.get_string(2))
		if not each is Dictionary:
			each = r._amount_phrase("the number of " + m.get_string(2))
		if not each is Dictionary or OracleIr._num(m.get_string(1)) <= 1 or not OracleIr.words_known(each):
			return false
		var some := (each as Dictionary).duplicate(true)
		some["div"] = OracleIr._num(m.get_string(1))
		return _add(r, "DREW", {"who": "CONTROLLER"}) and _add(r, "DRAW", {"n": some})
	## "remove all but one +1/+1 counter from it"
	m = _m("^remove all but one (\\S+) counter from (?:~|it)$", s)
	if m != null:
		var kind := m.get_string(1).to_lower()
		return _add(r, "REMOVE_COUNTERS", {"self": true, "name": kind, "n": {"expr": "MINUS", "of": [{"expr": "SELF_COUNTERS", "name": kind}, 1]}})
	## "At the beginning of that player's next end step, you draw a card if they didn't attack you that turn. Otherwise, create ..."
	m = _m("^at the beginning of that player's next end step, you draw a card or, if they attacked you that turn, create (.+)$", s)
	if m != null:
		if r._later(["At the beginning of that player's next end step, you draw a card"], 0) != 1:
			return false
		var later := _last(r, "LATER")
		var gifts := _inner(r, "create " + m.get_string(1))
		if later.is_empty() or gifts.size() != 1:
			return false
		var fx: Array = later["ability"]["effects"]
		if fx.size() != 1 or str(fx[0]["kind"]) != "DRAW":
			return false
		(fx[0]["params"] as Dictionary)["if_cond"] = {"done": {"expr": "CAME_AT_ME"}, "min": 0, "max": 0}
		(gifts[0]["params"] as Dictionary)["if_cond"] = {"done": {"expr": "CAME_AT_ME"}, "min": 1}
		fx.append(gifts[0])
		return true
	## "you may cast the discarded card without paying its mana cost" (Malcolm)
	if _m("^you may cast the discarded card without paying its mana cost$", s) != null and not _last(r, "DISCARD").is_empty():
		return _add(r, "CAST_EXILED", {"cards": "BINNED", "n": 1})
	## "Exile any number of black cards ...: Copy those exiled cards. You may cast up to three of the copies without paying their mana costs."
	if _m("^copy those exiled cards$", s) != null and not r._is_spell and r._effects.is_empty() and _m("(?:^|— )exile [^:.]*cards from your graveyard[^:.]*: copy", OracleIr._full_line) != null:
		return _add(r, "COPY_CARD", {"cards": "PAID"})
	m = _m("^you may cast up to (\\w+) of the copies without paying their mana costs$", s)
	if m != null and not _last(r, "COPY_CARD").is_empty() and OracleIr._num(m.get_string(1)) > 0:
		return _add(r, "CAST_EXILED", {"n": OracleIr._num(m.get_string(1))})
	## "reveal the top card of your library and, if its mana value is less than the result, exile it to play it this turn" (Priority Boarding)
	if _m("^you may reveal the top card of your library and, if its mana value is less than the result, exile it to play it this turn$", s) != null:
		r._pay_links += 1
		var board := "may_%d" % r._pay_links
		return _add(r, "MAY", {"link": board, "prompt": "Reveal the top card of your library?"}) and _add(r, "BOARDING", {"if_link": board})
	## Sanity Grinding
	m = _m("^reveal the top (\\w+) cards of your library, put them on the bottom, and have target opponent mill a card for each (white|blue|black|red|green) mana symbol in their mana costs$", s)
	if m != null:
		var grinds := int(r._add_target("PLAYER", {"opponent": true}))
		return grinds >= 0 and _add(r, "SHOW", {"n": OracleIr._num(m.get_string(1)), "reveal": true, "tally": "shown"}) \
			and _add(r, "MILL", {"n": {"expr": "PIPS_OF", "key": "shown", "color": OracleIr.COLOR_LETTERS[m.get_string(2).to_lower()]}, "who": "TARGET_PLAYER_%d" % grinds}) \
			and _add(r, "SHOWN_PUT", {"cards": "ALL", "to": "BOTTOM", "order": "ANY"})
	return false


## What comes back, or goes away for a while.
static func _back(r: OracleIr, s: String) -> bool:
	var m := _m("^that card returns under its owner's control at the beginning of the next end step, with an additional \\+1/\\+1 counter if it's a creature$", s)
	if m != null:
		if r._later(["Return that card to the battlefield under its owner's control with a +1/+1 counter on it at the beginning of the next end step"], 0) != 1:
			return false
		var one := _home(r)
		one["counters_on"] = {"type": "creature"}
		return one.has("counters")
	m = _m("^(?:those cards|that card) returns? under their owner's control at the beginning of the next end step, lands tapped$", s)
	if m != null:
		if r._later(["Return those cards to the battlefield under their owner's control at the beginning of the next end step"], 0) != 1:
			return false
		var all := _home(r)
		all["tapped_on"] = {"type": "land"}
		return all.has("to")
	## "Untap another target nonland permanent, then it phases out until ~ becomes untapped or leaves the battlefield."
	m = _m("^it phases out until ~ becomes untapped or leaves the battlefield$", s)
	if m != null and _it(r) >= 0:
		return _add(r, "PHASE_OUT", {"target": _it(r), "held": "TAPPED"})
	## "If a creature is put into exile this way, return each other card exiled with ~ to the battlefield under its owner's control."
	m = _m("^each card ~ had exiled before returns to the battlefield under its owner's control once a creature is exiled this way$", s)
	if m != null:
		return _add(r, "LIMO", {})
	## "put onto the battlefield under your control all creature cards in your opponents' graveyards that were put there from the battlefield this turn"
	m = _m("^put onto the battlefield under your control all creature cards in your opponents' graveyards that were put there from the battlefield this turn$", s)
	if m != null:
		return _add(r, "RETURN_ALL_GY", {"everyones": true, "query": {"type": "creature", "owner": "OPPONENT", "put_there": "BATTLEFIELD"}})
	m = _m("^they(?: are|'re) (food|clue|treasure|blood) artifacts with \"([^\"]+)\"$", s)
	if m != null and not _last(r, "RETURN_ALL_GY").is_empty() and OracleIr.quote_reads(_big(m.get_string(2))):
		return _add(r, "PUMP", {"each": {"just_moved": true}, "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT", "grant_text": _big(m.get_string(2)),
			"change": {"card_set": ["Artifact"], "subtype_set": [SubtypeDb.canonical(m.get_string(1))]}})
	## (Gyrus, Waker of Corpses)
	m = _m("^exile target creature card of lesser power from your graveyard$", s)
	if m != null:
		if not _said(r, "exile target creature card from your graveyard") or r._targets.is_empty():
			return false
		(r._targets[-1]["query"] as Dictionary)["limits"] = {"power_max": {"expr": "SELF_POWER", "add": -1}}
		return true
	## "exile up to that many target cards from their graveyard" (Froghemoth)
	m = _m("^exile up to that many target cards from their graveyard$", s)
	if m != null and r._event_on == "COMBAT_DAMAGE_TO_PLAYER":
		if not _said(r, "exile up to one target card from that player's graveyard") or _last(r, "GRAVE_CARD_MOVE").is_empty():
			return false
		var at := int(_last(r, "GRAVE_CARD_MOVE")["target"])
		(r._targets[at] as Dictionary)["times"] = {"expr": "EVENT_AMOUNT"}
		_last(r, "GRAVE_CARD_MOVE")["each_target"] = at
		return true
	## "exile cards equal to its power from the top of its owner's library" (Dead Man's Chest)
	m = _m("^exile cards equal to its power from the top of its owner's library$", s)
	if m != null and r._event_on == "DIES":
		return _add(r, "EXILE_TOP", {"n": {"expr": "TRIGGER_POWER"}, "who": "EVENT_OWNER", "link": true})
	return false


## The RETURN_MOVED a LATER at the end of the effects does; {} when there is none.
static func _home(r: OracleIr) -> Dictionary:
	var later := _last(r, "LATER")
	for fx in ((later["ability"] as Dictionary)["effects"] if later.has("ability") else []):
		if str(fx["kind"]) == "RETURN_MOVED":
			return fx["params"]
	return {}


## About somebody's hand, or whom you attack.
static func _hands(r: OracleIr, s: String) -> bool:
	if _m("^you look at that player's hand for a spell you may cast without paying its mana cost$", s) != null:
		var seat := _seat_slot(r)
		return seat >= 0 and _add(r, "SEARCH", {"whose": "TARGET_%d" % seat, "zones": ["HAND"], "show": "LOOK"}) and _add(r, "CAST_EXILED", {"cards": "HANDS:TARGET_%d" % seat})
	## (Sen Triplets)
	if _m("^this turn, you see that player's hand and may play lands and cast spells from it$", s) != null:
		return _seat_slot(r) >= 0 and _add(r, "ZONE_PLAY", {"spec": {"zone": "HAND", "lands": {}, "spells": [{}], "hand_of": "TARGET_%d" % _seat_slot(r)}})
	## (The Madcap Jester)
	if r._event_on == "EV_MOVED" and _m("^you may play those cards until the end of your next turn$", s) != null:
		return _add(r, "PERMIT", {"cards": "EVENT", "until": "NEXT_TURN"})
	if _m("^mana of any type can be spent to cast spells this way$", s) != null and not _last(r, "PERMIT").is_empty():
		_last(r, "PERMIT")["any"] = "TYPE"
		return true
	## (Lavabrink Floodgates)
	var some := _m("^that player may put an? (\\w+) counter on ~ or remove an? \\1 counter from it$", s)
	if some != null:
		return _add(r, "MORE_OR_LESS", {"name": some.get_string(1).to_lower()})
	if _m("^you can't attack that player this turn$", s) != null:
		return _seat_slot(r) >= 0 and _add(r, "KEEP_OFF", {"target": _seat_slot(r)})
	if _m("^you can't sacrifice those creatures this turn$", s) != null and _of_kind(r, ["GAIN_CONTROL"]).has("each"):
		return _add(r, "PUMP", {"each": {"just_gained": true}, "power": 0, "toughness": 0, "keywords": ["Can't be sacrificed"], "duration": "END_OF_TURN"})
	## "If that card is an enchantment card, it enters tapped and attacking." (the card just put from the hand)
	var m := _m("^if that card is an? (artifact|enchantment|creature|land) card, it enters tapped and attacking$", s)
	if m != null and not _last(r, "PUT_FROM_HAND").is_empty():
		_last(r, "PUT_FROM_HAND")["raids"] = {"type": m.get_string(1).to_lower()}
		return true
	return false


## Creatures that are what they aren't, get what others have, or carry copies.
static func _bodies(r: OracleIr, s: String) -> bool:
	## "each creature that isn't an Insect, Rat, Spider, or Squirrel gets -1/-1 until end of turn for each creature you control that's an Insect, ..."
	var m := _m("^(?:then )?each creature that isn't an? ([a-z, ]+?) gets ([+-]\\d)/([+-]\\d) until end of turn for each creature you control that's an? \\1$", s)
	if m != null:
		var kinds := _kinds(m.get_string(1).replace(",", " ").replace(" or ", " "))
		if kinds.is_empty():
			return false
		var n := func(by: String) -> Dictionary: return {"expr": "COUNT", "query": {"controller": "SOURCE_CONTROLLER", "type": "creature", "subtype_any": kinds}, "mult": int(by), "add": 0, "now": true, "memo": "massacre" + by}
		return _add(r, "PUMP", {"each": {"type": "creature", "none": [{"subtype_any": kinds}]}, "power": n.call(m.get_string(2)), "toughness": n.call(m.get_string(3)), "duration": "END_OF_TURN"})

	m = _m("^it (?:also )?has base power and toughness (\\d+)/(\\d+) until your next turn$", s)
	if m != null and _it(r) >= 0:
		return _add(r, "PUMP", {"target": _it(r), "power": 0, "toughness": 0, "keywords": [], "base_pt": [int(m.get_string(1)), int(m.get_string(2))], "duration": "UNTIL_YOUR_NEXT_TURN"})
	if _m("^(?:then )?for each nontoken permanent attached to it, create a token that's a copy of that permanent attached to that creature$", s) != null:
		return _add(r, "TWIN_GEAR", {})
	if _m("^each other attacking creature you control gets a token copy of that aura$", s) != null:
		return _add(r, "CREATE_TOKEN", {"copy_of": "SACRIFICED", "count": 1, "attach_to": {"each": {"attacking": true, "other": true, "controller": "SOURCE_CONTROLLER", "type": "creature"}}})
	## "a Curse card that doesn't have the same name as a Curse attached to enchanted player" (Curse of Misfortunes)
	m = _m("^((?:you may )?search your library for a curse card) that doesn't have the same name as a curse attached to enchanted player, (put it onto the battlefield attached to) that player(, then shuffle)?$", s)
	if m != null:
		if not _said(r, "%s, %s enchanted player, then shuffle" % [m.get_string(1), m.get_string(2)]):
			return false
		var picks: Array = _of_kind(r, ["SEARCH"]).get("picks", [])
		if picks.size() != 1:
			return false
		(picks[0]["filter"] as Dictionary)["not_named_like"] = {"among": {"subtype": "Curse", "attached_to_host": true}}
		return true
	return false


static func amount(r: OracleIr, p: String) -> Variant:
	if _m("^(?:the )?amount of \\{e\\} paid this way$", p) != null:
		return {"expr": "ENERGY_PAID"}
	return IbisWords.amount(r, p)


static func count(r: OracleIr, p: String) -> Variant:
	var m := _m("^opponents? who had (\\w+) or more lands enter the battlefield under their control this turn$", p)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"expr": "TURN", "of": "PLAYERS", "who": "OPPONENT", "did": "LANDED", "n": OracleIr._num(m.get_string(1))}
	return IbisWords.count(r, p)


static func condition(r: OracleIr, t: String) -> Dictionary:
	## (asked of the player whose effect this is, also when the ability sits on somebody else's creature)
	if _m("^your commander is with you$", t) != null:
		return {"done": {"expr": "MY_COMMANDER"}, "min": 1}
	if _m("^~ wasn't foretold$", t) != null:
		return {"not": {"paid_mode": "foretold"}}
	if _m("^the exiled card's mana value is (\\d+) or greater$", t) != null:
		return {"done": {"expr": "EXILED_MV"}, "min": int(_m("(\\d+)", t).get_string(1))}
	var m := _m("^(\\w+) or more \\{e\\} was paid this way$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"done": {"expr": "ENERGY_PAID"}, "min": OracleIr._num(m.get_string(1))}
	m = _m("^an? (\\w+) counter was removed from a permanent you controlled this turn$", t)
	if m != null:
		return {"done": {"expr": "TAKEN_OFF", "name": m.get_string(1).to_lower()}, "min": 1}
	m = _m("^a permanent with an? (\\w+) counter on it was put into a graveyard this turn$", t)
	if m != null:
		return {"done": {"expr": "BURIED_WITH", "name": m.get_string(1).to_lower()}, "min": 1}
	m = _m("^you draw (\\w+) or more cards this way$", t)
	if m != null and r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "DREW"):
		return {"done": {"expr": "DREW_SINCE", "who": "CONTROLLER"}, "min": OracleIr._num(m.get_string(1))}
	if _m("^you didn't draw cards this way$", t) != null:
		for i in r._effects.size():
			if str(r._effects[i]["kind"]) == "DRAW":
				r._effects.insert(i, {"kind": "DREW", "params": {"who": "CONTROLLER"}})
				return {"done": {"expr": "DREW_SINCE", "who": "CONTROLLER"}, "min": 0, "max": 0}
	return IbisWords.condition(r, t)


static func header(r: OracleIr, h: String) -> Dictionary:
	## The Madcap Jester
	if _m("^a spell or ability you control causes one or more cards to be exiled from an opponent's library$", h) != null:
		return {"on": "EV_MOVED", "scope": "ANY", "batch": true, "from": ["LIBRARY"], "to": "EXILE", "who": "OPPONENT", "by_me": true}
	return IbisWords.header(r, h)


static func line(def: CardDefinition, t: String) -> Array:
	var short := def.name.get_slice(" // ", 0).get_slice(",", 0)
	## (the counters it takes are as many as the dead creature cost)
	var m := _m("^whenever another nontoken creature you control dies, if its mana value was 1 or greater, you may remove that many (\\w+) counters from ~\\. if you do, return that card to the battlefield under its owner's control\\.?$", t)
	if m != null:
		var kept := _plain(def, "Whenever another nontoken creature you control dies, you may remove a %s counter from ~. If you do, return that card to the battlefield under its owner's control." % m.get_string(1))
		var off := _effect(kept, "REMOVE_COUNTERS")
		if off.is_empty():
			return []
		(kept[0]["trigger"]["filter"] as Dictionary)["mv_min"] = 1
		off["n"] = {"expr": "EVENT_MV"}
		## (all of them or none: with too few there's nothing to do)
		var asks := _effect(kept, "MAY")
		asks["if_cond"] = {"done": {"expr": "MINUS", "of": [{"expr": "SUM", "of": [{"expr": "SELF_COUNTERS", "name": m.get_string(1)}, 1]}, {"expr": "EVENT_MV"}]}, "min": 1}
		return kept
	## "you may remove three quest counters from among permanents you control. When you do, ..."
	m = _m("^(.+?, )you may remove (\\w+) (\\S+) counters from among permanents you control\\. (when you do, .+)$", t)
	if m != null and OracleIr._num(m.get_string(2)) > 0:
		var vault := _plain(def, "%syou may pay {1}. %s" % [m.get_string(1), OracleIr._cap(m.get_string(4))])
		var pays := _effect(vault, "PAY_OPTIONAL")
		if pays.is_empty() or str(vault[0]["effects"][0]["kind"]) != "PAY_OPTIONAL":
			return []
		vault[0]["effects"][0] = {"kind": "OFF_AMONG", "params": {"n": OracleIr._num(m.get_string(2)), "name": m.get_string(3).to_lower(), "link": str(pays["link"])}}
		return vault
	## one of the cards looked at, of a kind the usual words don't say
	m = _m("^(when ~ enters, .+?)(a land or double-faced card|a card that shares a creature type with it)( from among them .+)$", t)
	if m != null:
		var two := m.get_string(2).to_lower().begins_with("a land")
		var dig := _plain(def, m.get_string(1) + ("a land card" if two else "an Elf card") + m.get_string(3))
		var look := _effect(dig, "LOOK_TOP")
		if look.is_empty():
			return []
		(look["take"] as Dictionary)["filter"] = {"any": [{"type": "land"}, {"two_faced": true}]} if two else {"shares_type": "SOURCE"}
		return dig
	m = _m("^if a creature card with ([a-z ]+?) was exiled with ~'s delve ability, ~ has \\1\\. the same is true for ([^.]+)\\.?$", t)
	if m != null:
		var out: Array = []
		for raw in ([m.get_string(1)] + Array(m.get_string(2).replace(", and ", ", ").split(", ", false))):
			var one := _plain(def, "As long as a card exiled with ~ has %s, ~ has %s." % [raw, raw])
			if one.is_empty() or not (one[0]["static"].get("condition", {}) as Dictionary).has("controls"):
				return []
			(one[0]["static"]["condition"]["controls"] as Dictionary)["type"] = "creature"
			out.append_array(one)
		return out
	## "target creature gains your choice of first strike or vigilance until end of turn. If that creature is equipped, it gains first strike and vigilance ... instead."
	m = _m("^(.+?, target creature) gains your choice of ([a-z ]+?) or ([a-z ]+?) until end of turn\\. if that creature is equipped, it gains \\2 and \\3 until end of turn instead\\.?$", t)
	if m != null:
		var lady := _plain(def, "%s gains your choice of %s or %s until end of turn." % [m.get_string(1), m.get_string(2), m.get_string(3)])
		var choice := _effect(lady, "MODAL")
		var both := _plain(def, "%s gains %s and %s until end of turn." % [m.get_string(1), m.get_string(2), m.get_string(3)])
		if choice.is_empty() or _effect(both, "PUMP").is_empty():
			return []
		var armed := {"target": 0, "query": {"equipped": true}}
		choice["if_target_matches"] = armed.merged({"negate": true})
		_effect(both, "PUMP")["if_target_matches"] = armed
		(lady[0]["effects"] as Array).append(both[0]["effects"][0])
		return lady
	## "create Icingdeath, Frost Tongue, a legendary white Equipment artifact token with ..."
	m = _m("^(when .+?, )create ~, ([^,]+), a legendary (.+? token) with (.+)$", t)
	if m != null:
		var tongue := _plain(def, "%screate a legendary %s named %s with %s" % [m.get_string(1), m.get_string(3), m.get_string(2), m.get_string(4)])
		var made := _effect(tongue, "CREATE_TOKEN")
		if made.is_empty() or not made.has("spec"):
			return []
		(made["spec"] as Dictionary)["name"] = "%s, %s" % [short, m.get_string(2)]
		return tongue
	m = _m("^(at the beginning of your upkeep), if there are (\\w+) or more land cards in your graveyard and you both own and control ~ and (an? (?:land|creature|artifact) named .+?), exile them, then meld them into ~, ([^,.]+)\\.?$", t)
	if m != null:
		var gaea := _plain(def, "%s, if you both own and control ~ and %s, exile them, then meld them into %s." % [m.get_string(1), m.get_string(3), m.get_string(4)])
		var melds := _effect(gaea, "MELD")
		if melds.is_empty() or OracleIr._num(m.get_string(2)) <= 0:
			return []
		var buried := {"amount": {"expr": "COUNT", "query": {"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER", "type": "land"}}, "n_min": OracleIr._num(m.get_string(2))}
		(gaea[0]["trigger"]["condition"]["every"] as Array).append(buried)
		if melds.has("if_cond"):
			(melds["if_cond"]["every"] as Array).append(buried.duplicate(true))
		melds["into"] = "%s, %s" % [short, m.get_string(4)]
		return gaea
	m = _m("^whenever a creature deals combat damage to a player, if that player controls one or more lands with (\\w+) counters on them, that creature's controller gains control of one of those lands of their choice and untaps it\\.?$", t)
	if m != null:
		var turf := _plain(def, "Whenever a creature deals combat damage to a player, draw a card.")
		if turf.is_empty():
			return []
		turf[0]["effects"] = [{"kind": "TURF", "params": {"name": m.get_string(1).to_lower()}}]
		turf[0]["trigger"]["only_when"] = {"hit_holds": {"type": "land", "counters_min": {"name": m.get_string(1).to_lower(), "n": 1}}}
		return turf
	if _m("^\\{t\\}: you choose target creature an opponent controls, and that opponent chooses target creature\\. flip a coin\\. if you win the flip, destroy the creature you chose\\. if you lose the flip, destroy the creature your opponent chose\\.?$", t) != null:
		var mogg := _plain(def, "{T}: Flip a coin. If you win the flip, destroy target creature an opponent controls. If you lose the flip, destroy target creature.")
		if mogg.is_empty() or (mogg[0]["targets"] as Array).size() != 2:
			return []
		(mogg[0]["targets"][1] as Dictionary).merge({"picker": "OPPONENT", "again": true}, true)
		return mogg
	## In Search of Greatness
	m = _m("^(at the beginning of your upkeep), you may cast a permanent spell from your hand with mana value equal to (\\d+) plus the greatest mana value among other permanents you control without paying its mana cost\\. if you don't, (.+)$", t)
	if m != null:
		var search := _plain(def, "%s, %s" % [m.get_string(1), m.get_string(3)])
		if search.is_empty() or (search[0]["effects"] as Array).size() != 1:
			return []
		var worth := {"expr": "GREATEST_AMONG", "stat": "mana value", "among": {"controller": "SOURCE_CONTROLLER", "other": true}, "add": int(m.get_string(2))}
		(search[0]["effects"][0]["params"] as Dictionary)["if_not_link"] = "did_1"
		(search[0]["effects"] as Array).push_front({"kind": "CAST_EXILED", "params": {"cards": "HANDS:CONTROLLER", "did_link": "did_1",
			"filter": {"permanent": true, "not_type": "land", "limits": {"mv_max": worth, "mv_min": worth.duplicate(true)}}}})
		return search
	## Farrel's Mantle: the attacking creature's controller decides
	m = _m("^(whenever enchanted creature attacks and isn't blocked), its controller may have it (deal damage equal to .+? to another target creature)\\. if that player does, the attacking creature assigns no combat damage this turn\\.?$", t)
	if m != null:
		var cloak := _plain(def, "%s, you may have it %s. If you do, that attacker assigns no combat damage this turn." % [m.get_string(1), m.get_string(2)])
		var ask := _effect(cloak, "MAY")
		if ask.is_empty():
			return []
		var from := str(ask["link"])
		for fx in cloak[0]["effects"]:
			if str(fx["kind"]) == "MAY":
				fx["kind"] = "AS_PLAYERS"
				fx["params"] = {"who": "HOST_CONTROLLER", "link": "mantle", "may": true, "first": true, "prompt": str(ask["prompt"]), "do": []}
			elif str(fx["params"].get("if_link", "")) == from:
				fx["params"]["if_link"] = "mantle_any"
			else:
				return []
		## ("another target creature": not the one that attacks)
		(cloak[0]["targets"][-1]["query"] as Dictionary)["not_host"] = true
		return cloak
	m = _m("^(if damage would be dealt to ~ while it has a (\\S+) counter on it, prevent that damage and remove that many \\2 counters from it)\\. when one or more counters are removed from ~ this way, it deals that much damage to any target\\.?$", t)
	if m != null:
		var hot := _plain(def, m.get_string(1) + ".")
		if hot.is_empty() or not (hot[0]["static"] as Dictionary).has("shield"):
			return []
		(hot[0]["static"]["shield"]["then"][0]["effects"] as Array).append({"kind": "REFLEXIVE", "params": {"if_cond": {"done": {"expr": "COUNTERS_REMOVED"}, "min": 1}, "ability": {"kind": "TRIGGERED",
			"trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [{"id": 0, "kind": "ANY_TARGET", "count": 1, "query": {}}], "restrictions": [], "text": "When you do, it deals that much damage to any target.",
			"effects": [{"kind": "DEAL_DAMAGE", "params": {"n": {"expr": "COUNTERS_REMOVED"}, "target": 0}}]}}})
		return hot
	m = _m("^(\\W?\\d+): tap any number of untapped creatures you control\\. when you do, (.+? target nonland permanent an opponent controls) with mana value x or less (.+?), where x is the number of creatures tapped this way\\.?$", t)
	if m != null:
		var teferi := _plain(def, "%s: Tap any number of untapped creatures you control. When you do, %s %s." % [m.get_string(1), m.get_string(2), m.get_string(3)])
		var taps := _effect(teferi, "DO_SOME")
		var next := _effect(teferi, "REFLEXIVE")
		if taps.is_empty() or next.is_empty() or (next["ability"]["targets"] as Array).size() != 1:
			return []
		taps["tally"] = "tapped"
		(next["ability"]["targets"][0]["query"] as Dictionary)["limits"] = {"mv_max": {"expr": "TALLY", "key": "tapped"}}
		return teferi
	m = _m("^(whenever an aura you control becomes attached to a nonland permanent an opponent controls) with mana value less than or equal to that aura's mana value, gain control of that permanent for as long as that aura is attached to it\\.?$", t)
	if m != null:
		var charm := _plain(def, m.get_string(1) + ", gain control of that permanent for as long as ~ remains attached to it.")
		var holds := _effect(charm, "GAIN_CONTROL")
		if holds.is_empty():
			return []
		holds["duration"] = {"while": "WORN"}
		charm[0]["trigger"]["only_when"] = {"no_dearer": true}
		return charm
	m = _m("^slivers you control and nontoken creatures you control are the chosen type in addition to their other creature types\\. (the same is true for creature spells you control and creature cards you own that aren't on the battlefield)\\.?$", t)
	if m != null:
		var kin := _plain(def, "Creatures you control are the chosen type in addition to their other types. %s." % OracleIr._cap(m.get_string(1)))
		if kin.is_empty():
			return []
		(kin[0]["static"]["query"] as Dictionary)["any"] = [{"subtype": "Sliver"}, {"nontoken": true}]
		return kin
	m = _m("^as long as ~ is untapped, (.+? you control) can't be enchanted, they have indestructible, and other players can't gain control of them\\. this effect doesn't remove auras already attached to those \\w+\\.?$", t)
	if m != null:
		var beast := _plain(def, "As long as ~ is untapped, %s have indestructible." % m.get_string(1))
		if beast.is_empty() or not (beast[0]["static"] as Dictionary).has("keywords"):
			return []
		(beast[0]["static"]["keywords"] as Array).append_array(["Can't become enchanted", "Can't change hands"])
		return beast
	m = _m("^whenever a player casts an instant or sorcery spell that targets only ~, that player copies that spell for each other creature they control that the spell could target\\. each copy targets a different one of those creatures\\.?$", t)
	if m != null:
		var mirror := _plain(def, "Whenever a player casts an instant or sorcery spell that targets only ~, copy that spell for each other creature that spell could target. Each copy targets a different one of those creatures.")
		var twin := _effect(mirror, "COPY_ENTRY")
		if twin.is_empty():
			return []
		twin.merge({"each": [{"type": "creature", "controller": "ITS_CONTROLLER"}], "by": "ITS_CONTROLLER"}, true)
		return mirror
	return IbisWords.line(def, t)


## The params of the first effect of that kind in the only ability of `tree`, {} when there's none.
static func _effect(tree: Array, kind: String) -> Dictionary:
	for fx in (tree[0]["effects"] if not tree.is_empty() else []):
		if str(fx["kind"]) == kind:
			return fx["params"]
	return {}
