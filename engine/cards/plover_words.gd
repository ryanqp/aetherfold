extends "res://engine/cards/reading.gd"
## Oracle text about what somebody else did, owns or left behind: cards their owners may play from exile, tokens of what died, deals between
## players, and rules a player can have ignored. Asked by TernWords after its own; what it writes is done by PloverEffects
## (abilities/plover_effects.gd). No class_name: preload it (TernWords.PloverWords).

const HeronWords := preload("res://engine/cards/heron_words.gd")


static func sentence(r: OracleIr, s: String) -> bool:
	return _one_piece(r, s) or _table(r, s) or _aimed(r, s) or _exiled(r, s) or _after(r, s) or _shared(r, s) or _more(r, s) or HeronWords.sentence(r, s)


## [the whole sentence, the effect it is, its params]: "$1" stands for the first group (a number or a word)
const PIECES := [
	["^~ goes to the player with the lowest life total, one you choose among those tied$", "TO_LOWEST", {}],
	["^you may choose one of the creature cards exiled this way for a token copy of it that's only an artifact$", "MAGICITE", {}],
	["^each money vote gives you a permanent its voter owns$", "MONEY", {}],
	["^the nonland cards exiled this way are suspended with as many time counters as their mana value$", "SUSPEND_EACH", {}],
	["^(?:then )?you may put an exiled creature card used to craft ~ onto the battlefield under your control tapped and attacking$", "CREW_BACK", {}],
	["^the other tokens created with ~ are exiled$", "OTHERS_OUT", {}],
	["^exile up to (\\w+) creature cards put into graveyards this way$", "STITCH", {"n": "$1", "query": {"type": "creature"}}],
	["^each blocking creature is sacrificed by its controller$", "MOVE_ALL", {"query": {"type": "creature", "blocking": true}, "to": "GRAVEYARD"}],
	["^each blocked creature is sacrificed by its controller$", "MOVE_ALL", {"query": {"type": "creature", "attacking": true, "blocked": true}, "to": "GRAVEYARD"}],
	["^you may cast instant and sorcery spells from any graveyard this turn, exiling them afterwards$", "ZONE_PLAY",
		{"spec": {"zone": "GRAVEYARD", "any_yard": true, "spells": [{"type": "instant"}, {"type": "sorcery"}], "exile": true}, "who": "CONTROLLER"}],
	["^you may cast a creature spell from that player's graveyard this turn with mana of any color$", "ZONE_PLAY",
		{"spec": {"zone": "GRAVEYARD", "yard_of": "TRIGGER_PLAYER", "spells": [{"type": "creature"}], "once": true, "any": "COLOR"}, "who": "CONTROLLER"}],
	["^each player gains control of a creature of the next player in a direction you choose$", "SUCCESSION", {}],
	["^each player picks an artifact, a creature and a land of the player to their left to be destroyed$", "LEFT_PICKS", {}],
	["^creatures you control get \\+1/\\+1 until end of turn for each one before them in an order you choose$", "STARLIGHT", {}],
	["^each player sets their hand aside face down in exile for seven new cards$", "JAR", {}],
	["^players take turns putting one of those cards onto the battlefield tapped under their control until none is left$", "AUCTION", {}],
	["^for each \\S+ counter you put on a creature this way, remove an? \\S+ counter from that creature at the beginning of the next cleanup step$", "BORROWED_SIZE", {"step": "CLEANUP"}],
	["^for each \\S+ counter you put on a creature this way, remove an? \\S+ counter from that creature at the beginning of the next end step$", "BORROWED_SIZE", {"step": "END"}],
	["^there is an additional end step after this step$", "ADDITIONAL_PHASES", {"phases": ["END"], "when": "STEP"}],
	["^you may play a card from exile with a discovery counter on it this turn$", "PERMIT", {"cards": "ANY_WITH:discovery", "n": 1, "until": "TURN"}],
	["^you may cast spells with exactly (\\w+) colors from among them this turn$", "PERMIT", {"filter": {"color_count": "$1"}, "cast_only": true, "until": "TURN"}],
]


static func _one_piece(r: OracleIr, s: String) -> bool:
	for row in PIECES:
		var m := _m(str(row[0]), s)
		if m == null:
			continue
		var p: Dictionary = (row[2] as Dictionary).duplicate(true)
		if m.get_group_count() > 0:
			var n := OracleIr._num(m.get_string(1))
			if n <= 0:
				return false
			for k in p:
				if p[k] is Dictionary:
					for k2 in p[k]:
						if str(p[k][k2]) == "$1":
							p[k][k2] = n
				elif str(p[k]) == "$1":
					p[k] = n
		return _add(r, str(row[1]), p)
	return false


## What the whole table does, one after the other or all at once.
static func _table(r: OracleIr, s: String) -> bool:
	if _m("^you and that player swap all your creatures until end of turn, and those gain haste$", s) != null:
		return _seat_slot(r) >= 0 and _add(r, "SWAP_ARMIES", {"target": _seat_slot(r)})
	if _m("^each player discards their hand and returns to their hand each card they exiled this way$", s) != null:
		return _add(r, "DISCARD", {"all": true, "who": "EACH_PLAYER"}) and _add(r, "JAR_BACK", {})
	if _m("^search target opponent's library for a card to match each tapped nonland permanent they control by name and put those cards onto the battlefield under your control$", s) != null:
		var foe := int(r._add_target("PLAYER", {"opponent": true}))
		return foe >= 0 and _add(r, "LIKE_THEIRS", {"target": foe})
	if _m("^exile target player's graveyard except basic land cards, along with every card of those names from their library$", s) != null:
		var who := int(r._add_target("PLAYER", {}))
		return who >= 0 and _add(r, "ECHOES", {"target": who})
	var m := _m("^take (target creature defending player controls) out of combat with what only it blocked unblocked, and you may have it block an attacking creature of your choice$", s)
	if m != null:
		var it := _aim(r, m.get_string(1))
		return it >= 0 and _add(r, "REBLOCK", {"target": it, "may": true})
	## (Cyclopean Tomb: which permanent laid the counters is written into what it leaves behind)
	m = _m("^at the beginning of each of your upkeeps for the rest of the game, remove all (\\w+) counters from a land that an? \\w+ counter was put onto with ~ but that an? \\w+ counter has not been removed from with ~$", s)
	if m != null:
		return _add(r, "TOMB", {"name": m.get_string(1).to_lower()})
	m = _m("^all (\\w+) counters laid with @(\\d+) leave a land of your choice$", s)
	if m != null:
		return _add(r, "UNMIRE", {"name": m.get_string(1).to_lower(), "by": int(m.get_string(2))})
	## "For each card type, you may put a card of that type from among the revealed cards into your hand." (Atraxa)
	if _m("^for each card type, you may put a card of that type from among the revealed cards into your hand$", s) != null and not _last(r, "SHOW").is_empty():
		var picks: Array = []
		for kind in ["creature", "planeswalker", "battle", "instant", "sorcery", "enchantment", "artifact", "kindred", "land"]:
			picks.append({"n": 1, "up_to": true, "filter": {"type": kind}})
		return _add(r, "SHOWN_PUT", {"pick": picks, "to": "HAND"})
	return false


## Sentences with a target of their own.
static func _aimed(r: OracleIr, s: String) -> bool:
	var gear := _m("^(return target .+? card from your graveyard to the battlefield) attached to that token$", s)
	if gear != null:
		return _said(r, gear.get_string(1)) and _add(r, "ATTACH", {"what": {"moved": true}, "to": {"created": true}})
	## "Exile up to one target Assassin card or card with freerunning from your graveyard."
	var m := _m("^exile up to one target (\\w+) card or card with (\\w+) from your graveyard$", s)
	if m != null:
		if not _said(r, "exile up to one target %s card from your graveyard" % m.get_string(1)):
			return false
		var q: Dictionary = r._targets[-1]["query"]
		if not q.has("subtype"):
			return false
		q["any"] = [{"subtype": q["subtype"]}, {"keyword": OracleIr._cap(m.get_string(2))}]
		q.erase("subtype")
		return true
	m = _m("^exchange control of ~ and (up to one target creature an opponent controls), or sacrifice ~ when there's no exchange$", s)
	if m != null:
		var foe := _aim(r, m.get_string(1))
		if foe < 0:
			return false
		## ("This ability still resolves if its target becomes illegal.")
		r._targets[foe]["still"] = true
		var swapped := _next_link(r)
		return _add(r, "EXCHANGE_CONTROL", {"a": "SELF", "b": foe, "duration": "", "did_link": swapped}) and _add(r, "SACRIFICE", {"self": true, "if_not_link": swapped})
	m = _m("^(up to one target mount or vehicle you control) is saddled or becomes an artifact creature until end of turn$", s)
	if m != null:
		var ride := _aim(r, m.get_string(1))
		if ride < 0 or not _add(r, "SADDLED_NOW", {"target": ride, "if_target_matches": {"target": ride, "query": {"subtype": "Mount"}}}):
			return false
		return _add(r, "BECOME_CREATURE", {"target": ride, "add_types": ["Artifact"], "duration": "END_OF_TURN", "keywords": [],
			"if_target_matches": {"target": ride, "query": {"subtype": "Vehicle"}}})
	m = _m("^you may have target player other than its controller create a token that's a copy of it, then you draw a card if an opponent created a token this way$", s)
	if m != null:
		var to := int(r._add_target("PLAYER", {"not_event": true}))
		var yes := _next_link(r)
		return to >= 0 and _add(r, "MAY", {"link": yes, "prompt": "Have that player create a copy of the token?"}) and _add(r, "TWIN_FOR", {"target": to, "if_link": yes})
	m = _m("^you may suspend it from your graveyard with (\\w+) time counters, and (up to one target creature) along with it$", s)
	if m != null:
		var along := _aim(r, m.get_string(2))
		return along >= 0 and _add(r, "CONCIERGE", {"target": along, "n": OracleIr._num(m.get_string(1))})
	m = _m("^target opponent reveals their hand, and you may exile a nonland card from it or up to one target creature they control until ~ leaves the battlefield$", s)
	if m != null:
		var seat := int(r._add_target("PLAYER", {"opponent": true}))
		if seat < 0:
			return false
		r._targets.append({"id": r._targets.size(), "kind": "PERMANENT", "count": 1, "query": {"type": "creature"}, "optional": true, "relation": "OF_SEAT", "seat_slot": seat})
		return _add(r, "CLOAK", {"target": seat, "creature": r._targets.size() - 1})
	m = _m("^search your library for an? (\\w+) card, or two in case target opponent controls more lands than you, reveal them, put them into your hand(?:, then shuffle)?$", s)
	if m != null:
		var rich := int(r._add_target("PLAYER", {"opponent": true}))
		if rich < 0 or not _said(r, "search your library for up to two %s cards, reveal them, put them into your hand, then shuffle" % m.get_string(1)) or _last(r, "SEARCH_LIBRARY").is_empty():
			return false
		_last(r, "SEARCH_LIBRARY")["n"] = {"expr": "COND_PICK", "cond": {"amount": {"expr": "GAP", "target": rich, "of": "LANDS"}, "n_min": 1}, "yes": 2, "no": 1}
		return true
	m = _m("^target opponent whose turn it is may cast a spell from their hand without paying its mana cost, for a copy of it to you, or else for a card$", s)
	if m != null:
		var turn := int(r._add_target("PLAYER", {"opponent": true, "active": true}))
		var cast := _next_link(r)
		return turn >= 0 and _add(r, "CAST_EXILED", {"cards": "HANDS:TARGET_%d" % turn, "who": "TARGET_%d" % turn, "did_link": cast}) \
			and _add(r, "COPY_CAST", {"target": turn, "if_link": cast}) and _add(r, "DRAW", {"n": 1, "if_not_link": cast})
	m = _m("^target opponent whose turn it is puts (target .+? card) from your graveyard onto the battlefield under their control$", s)
	if m != null:
		var host := int(r._add_target("PLAYER", {"opponent": true, "active": true}))
		if host < 0 or not _said(r, "return %s from your graveyard to the battlefield" % m.get_string(1)) or _last(r, "RETURN_FROM_GRAVEYARD").is_empty():
			return false
		_last(r, "RETURN_FROM_GRAVEYARD")["under_of"] = "TARGET_%d" % host
		return true
	m = _m("^(target nonland permanent card in your graveyard) may be your only spell this turn$", s)
	if m != null:
		var card := _aim(r, m.get_string(1))
		var went := _next_link(r)
		return card >= 0 and _add(r, "CAST_EXILED", {"cards": "TARGET_%d" % card, "pay": true, "did_link": went, "if_cond": {"not": {"spells_cast_min": 1}}}) \
			and _add(r, "BAN", {"ban": {"cast": {"filter": {}}}, "until": "TURN", "who": "CONTROLLER", "if_link": went})
	m = _m("^target white enchantment you control without cumulative upkeep changes one color word for another$", s)
	if m != null:
		if not _said(r, "change the text of target white enchantment you control by replacing all instances of one color word with another"):
			return false
		(r._targets[-1]["query"] as Dictionary)["none"] = [{"keyword": "Cumulative upkeep"}]
		return true
	m = _m("^until end of turn, target nonland permanent loses all abilities and becomes your choice of an? (.+?) or an? (.+)$", s)
	if m != null:
		var frog := _aim(r, "target nonland permanent")
		if frog < 0:
			return false
		var shapes: Array = []
		for i in [1, 2]:
			var one := _m("^(\\w+) (\\w+) creature with base power and toughness (\\d+)/(\\d+)$", m.get_string(i))
			if one == null or not OracleIr.COLOR_LETTERS.has(one.get_string(1).to_lower()) or not SubtypeDb.is_creature_type(one.get_string(2)):
				return false
			shapes.append(one)
		var which := _next_link(r)
		_add(r, "PICK_ONE", {"link": which, "prompt": "Until end of turn it becomes:", "options": shapes.map(func(o: RegExMatch) -> String:
			return "%s %s %s/%s" % [o.get_string(1), o.get_string(2), o.get_string(3), o.get_string(4)])})
		for i in shapes.size():
			var o: RegExMatch = shapes[i]
			_add(r, "PUMP", {"target": frog, "power": 0, "toughness": 0, "keywords": [], "lose_all": true, "duration": "END_OF_TURN", "base_pt": [int(o.get_string(3)), int(o.get_string(4))],
				"change": {"card_set": ["Creature"], "creature_set": [o.get_string(2)], "color_set": [str(OracleIr.COLOR_LETTERS[o.get_string(1).to_lower()])]}, "if_picked": {"link": which, "is": i}})
		return true
	## "Until end of turn, target creature you control gains "..." Only you may activate this ability."
	m = _m("^until end of turn, (target creature you control) gains \"(\\{0\\}: .+?)\" that nobody else may activate$", s)
	if m != null:
		var saint := _aim(r, m.get_string(1))
		return saint >= 0 and OracleIr.quote_reads(m.get_string(2)) and _add(r, "LEND_ACT", {"target": saint, "text": m.get_string(2)})
	m = _m("^(target player) names a card and reveals the top card of their library, for their hand if it's right or their graveyard(?: and (\\d+) damage from ~)? if it's wrong$", s)
	if m != null:
		var guess := int(r._add_target("PLAYER", {}))
		return guess >= 0 and _add(r, "AS_PLAYERS", {"who": "TARGET_%d" % guess, "link": _next_link(r), "do": [
			{"kind": "NAME_CARD", "params": {"about": "OWN_LIBRARY", "as_seat": true}},
			{"kind": "TOP_GUESS", "params": {"hurt": int(m.get_string(2)), "as_seat": true}}]})
	return false


## Cards in exile or on their way there.
static func _exiled(r: OracleIr, s: String) -> bool:
	var m := _m("^you may put a card that has an adventure that player owns from exile into that player's graveyard$", s)
	if m != null:
		var seat := _seat_slot(r)
		return seat >= 0 and _add(r, "EXILE_DOWN", {"target": seat, "query": {"adventure": true}})
	m = _m("^during any turn you attacked with a commander, you may play those cards$", s)
	if m != null:
		var led := r._condition("you attacked with a commander this turn")
		return not led.is_empty() and _add(r, "PERMIT", {"cards": "ALL", "until": "EXILED", "cond": led})
	m = _m("^until your next turn, players may play cards they exiled this way, and they can't play cards from their hand$", s)
	if m != null:
		return _add(r, "PERMIT", {"cards": "ALL", "who": "OWNER", "until": "NEXT_BEGIN", "yours": true}) \
			and _said(r, "until your next turn, players can't play lands or cast spells from their hand") and str(r._effects[-1]["kind"]) == "BAN"
	m = _m("^the owners of those cards may play them while they stay exiled, spells for (\\{\\d\\}) more and lands tapped$", s)
	if m != null:
		return _add(r, "PERMIT", {"cards": "ALL", "who": "OWNER", "until": "EXILED", "extra": m.get_string(1), "land_tapped": true})
	m = _m("^you may cast it without paying its mana cost, being a spell with lesser mana value$", s)
	if m != null:
		if not _said(r, "you may cast it without paying its mana cost") or _last(r, "CAST_EXILED").is_empty():
			return false
		_last(r, "CAST_EXILED")["filter"] = {"limits": {"mv_max": {"expr": "SPELL_MV", "add": -1}}}
		return true
	if _m("^if you cast a spell this way, pay life equal to that spell's mana value rather than pay its mana cost$", s) != null and not _last(r, "PERMIT").is_empty():
		_last(r, "PERMIT")["life"] = true
		return true
	if _m("^you have to cast the copies without paying their mana costs$", s) != null:
		return _add(r, "CAST_EXILED", {"any": true, "must": true})
	m = _m("^~ becomes a copy of an? (.+? card) milled this way that you may exile, except it has this ability$", s)
	if m != null:
		var kind := _cards(r, m.get_string(1))
		var away := _next_link(r)
		return not kind.is_empty() and OracleIr.words_known(kind) and _add(r, "STITCH", {"n": 1, "query": kind, "did_link": away}) \
			and _add(r, "COPY_PERMANENT", {"self": true, "of": "MOVED", "except": {"add_keywords": [], "add_subtypes": [], "add_types": [], "this_ability": true}, "if_link": away})
	m = _m("^a permanent spell countered this way is exiled, and you may cast it without paying its mana cost while it stays there$", s)
	if m != null and not _last(r, "COUNTER_SPELL").is_empty():
		_last(r, "COUNTER_SPELL")["exile_if"] = {"permanent": true}
		return _add(r, "PERMIT", {"cards": "IT", "until": "EXILED", "free": true, "cast_only": true})
	m = _m("^search your library for up to (\\w+) creature cards with different powers and reveal them; an opponent sends (\\w+) of them back and the rest go to your hand$", s)
	if m != null:
		return _add(r, "SEEK", {"different": "power", "opp": {"n": OracleIr._num(m.get_string(2)), "who": "OPPONENT"}, "parts": [{"n": "CHOSEN", "to": "SHUFFLE"}, {"n": "REST", "to": "HAND"}],
			"picks": [{"filter": {"type": "creature"}, "n": OracleIr._num(m.get_string(1)), "up_to": true}], "reveal": true, "zones": ["LIBRARY"]})
	return false


## The last effect of one of those kinds keeps count of what it moved: its key, "" when there is none.
static func _counted(r: OracleIr, kinds: Array) -> String:
	var p := _of_kind(r, kinds)
	if p.is_empty():
		return ""
	if not p.has("tally"):
		p["tally"] = "p%d" % r._effects.size()
	return str(p["tally"])


## What follows from what an effect before it did.
static func _after(r: OracleIr, s: String) -> bool:
	var m := _m("^for each creature exiled this way, its controller gets a basic land card from their library onto the battlefield tapped$", s)
	if m != null:
		var gone := _counted(r, ["MOVE_ZONE", "EXILE_ALL", "MOVE_ALL"])
		return gone != "" and _add(r, "AS_PLAYERS", {"who": "EACH_PLAYER", "link": _next_link(r), "do": [{"kind": "SEARCH_LIBRARY", "params": {"as_seat": true, "filter": {"basic_land": true},
			"n": {"expr": "TALLY", "key": gone, "mine": true, "query": {"type": "creature"}}, "tapped": true, "to": "BATTLEFIELD"}}]})
	m = _m("^its death this way leaves you an? (\\w+) (\\w+) creature token with the power and toughness it had$", s)
	if m != null:
		var prey := _last(r, "DESTROY")
		if not prey.has("target") or not OracleIr.COLOR_LETTERS.has(m.get_string(1).to_lower()) or not SubtypeDb.is_creature_type(m.get_string(2)):
			return false
		return _add(r, "RISEN", {"target": int(prey["target"]), "spec": {"p": "0", "t": "0", "colors": [str(OracleIr.COLOR_LETTERS[m.get_string(1).to_lower()])],
			"subtypes": [m.get_string(2)], "keywords": [], "artifact": false}})
	m = _m("^a (\\w+) sacrificed this way gives them (\\w+) (.+? creature token)s with haste until end of turn$", s)
	if m != null:
		var lost := _counted(r, ["SACRIFICE"])
		var who := _seat_slot(r)
		var t0 := r._targets.size()
		var e0 := r._effects.size()
		if lost == "" or who < 0 or not _said(r, "target player creates %s %ss" % [m.get_string(2), m.get_string(3)]) or r._effects.size() != e0 + 1 or r._targets.size() != t0 + 1:
			return false
		r._targets.resize(t0)
		_last(r, "CREATE_TOKEN")["for"] = "TARGET_PLAYER_%d" % who
		_add(r, "PUMP", {"created": true, "keywords": ["Haste"], "duration": "END_OF_TURN"})
		return _when(r, e0, {"done": {"expr": "TALLY", "key": lost, "query": {"subtype": m.get_string(1)}}, "min": 1})
	m = _m("^your life total goes back to what it started at in case (\\w+) or more cards were returned that way$", s)
	if m != null:
		var back := _counted(r, ["RETURN_FROM_GRAVEYARD"])
		return back != "" and _add(r, "SET_LIFE", {"n": {"expr": "STARTING_LIFE"}, "if_cond": {"done": {"expr": "TALLY", "key": back}, "min": OracleIr._num(m.get_string(1))}})
	m = _m("^in case ~ was bargained, one of them with mana value (\\d+) or less may go onto the battlefield instead$", s)
	if m != null:
		var at := range(r._effects.size()).filter(func(i: int) -> bool: return str(r._effects[i]["kind"]) == "RETURN_FROM_GRAVEYARD")
		if at.is_empty():
			return false
		r._effects.insert(int(at[0]), {"kind": "SECONDS", "params": {"mv": int(m.get_string(1)), "slots": at.map(func(i: int) -> int: return int(r._effects[i]["params"]["target"])),
			"if_cond": {"mark": "bargained"}}})
		return true
	## "Then for each blight counter on it, each opponent loses 4 life unless ..."
	m = _m("^(?:then )?for each (\\w+) counter on (?:it|~), (each opponent loses .+)$", s)
	if m != null:
		var from := r._effects.size()
		if not _said(r, m.get_string(2)):
			return false
		var body := r._effects.slice(from)
		r._effects.resize(from)
		return _add(r, "REPEAT", {"n": {"expr": "SELF_COUNTERS", "name": m.get_string(1)}, "do": body})
	m = _m("^the lack of a creature to sacrifice taps ~ and costs you (\\d+) life$", s)
	if m != null:
		var paid := _of_kind(r, ["SACRIFICE"])
		if paid.is_empty():
			return false
		if not paid.has("did_link"):
			paid["did_link"] = _next_link(r)
		return _add(r, "TAP", {"self": true, "if_not_link": paid["did_link"]}) and _add(r, "LOSE_LIFE", {"n": int(m.get_string(1)), "who": "CONTROLLER", "if_not_link": paid["did_link"]})
	m = _m("^target creature gets (\\+\\d+)/\\+0 until end of turn for each of them$", s)
	if m != null and r._event_on == "DISCARDED":
		if not _said(r, "target creature gets %s/+0 until end of turn" % m.get_string(1)):
			return false
		_last(r, "PUMP")["power"] = {"expr": "EVENT_AMOUNT", "mult": int(m.get_string(1))}
		return true
	m = _m("^put that card onto the battlefield under your control unless that player pays (\\d+) life$", s)
	if m != null:
		var kept := _next_link(r)
		var e1 := r._effects.size()
		if not _add(r, "PAY_OPTIONAL", {"cost": "", "life": int(m.get_string(1)), "who": "TRIGGER_PLAYER", "link": kept}) or not _said(r, "put that card onto the battlefield under your control"):
			return false
		for i in range(e1 + 1, r._effects.size()):
			(r._effects[i]["params"] as Dictionary)["if_not_link"] = kept
		return true
	return false


## What several players do, or who gets something out of it.
static func _shared(r: OracleIr, s: String) -> bool:
	var m := _m("^you may draw a card for each opponent dealt damage this way, then discard as many$", s)
	if m != null:
		var yes := _next_link(r)
		return _add(r, "MAY", {"link": yes, "prompt": "Draw a card for each opponent dealt damage this way, then discard that many?"}) \
			and _add(r, "DRAW", {"n": {"expr": "SEATS_HIT"}, "if_link": yes}) and _add(r, "DISCARD", {"n": {"expr": "SEATS_HIT"}, "who": "CONTROLLER", "if_link": yes})
	if _m("^you may return one of them to its owner's hand to activate loyalty abilities of ~ twice this turn$", s) != null:
		return _add(r, "ONE_HOME", {})
	if _m("^you and defending player each draw a card, then discard a card$", s) != null:
		return _add(r, "DRAW", {"n": 1, "who": "CONTROLLER"}) and _add(r, "DRAW", {"n": 1, "who": "DEFENDER"}) \
			and _add(r, "DISCARD", {"n": 1, "who": "CONTROLLER", "tally": "mine"}) and _add(r, "DISCARD", {"n": 1, "who": "DEFENDER", "tally": "theirs"})
	m = _m("^the better discard earns ~ (\\w+) \\+1/\\+1 counters$", s)
	if m != null and str(_last(r, "DISCARD").get("tally", "")) == "theirs":
		return _add(r, "PUT_COUNTER", {"self": true, "name": "+1/+1", "n": OracleIr._num(m.get_string(1)), "if_cond": {"amount": {"expr": "OUTDID", "mine": "mine", "theirs": "theirs"}, "n_min": 1}})
	m = _m("^you and permanents you control gain hexproof from (\\w+) and from (\\w+) until end of turn$", s)
	if m != null:
		var from_both := ["hexproof from %s" % m.get_string(1).to_lower(), "hexproof from %s" % m.get_string(2).to_lower()]
		return _add(r, "PLAYER_GAINS", {"what": from_both, "who": "CONTROLLER", "until": "TURN"}) and _add(r, "PUMP", {"each": {"controller": "SOURCE_CONTROLLER"}, "power": 0, "toughness": 0,
			"keywords": from_both.map(func(k: String) -> String: return OracleIr._cap(k)), "duration": "END_OF_TURN"})
	return false


static func _more(r: OracleIr, s: String) -> bool:
	if _m("^that attacker assigns no combat damage this turn$", s) != null:
		return _add(r, "PUMP", {"trigger_object": true, "keywords": ["Assigns no combat damage"], "duration": "END_OF_TURN"})
	## "Until end of turn, creatures you control with toughness greater than their power assign combat damage equal to their toughness ..."
	var m := _m("^until end of turn, creatures you control with toughness greater than their power assign combat damage equal to their toughness rather than their power$", s)
	if m != null:
		var rule := "Each creature you control with toughness greater than its power assigns combat damage equal to its toughness rather than its power."
		return OracleIr.emblem_reads(rule) and _add(r, "WATCH", {"text": rule, "until": "END_OF_TURN"})
	m = _m("^you may cast (\\w+) spells this turn as though they had flash, and whenever you cast an? \\w+ spell this turn, it gains \"(when ~ enters, .+?)\"$", s)
	if m != null:
		var watch := "Whenever you cast a %s spell, it gains \"%s\"" % [m.get_string(1), m.get_string(2)]
		return OracleIr.emblem_reads(watch) and _said(r, "you may cast %s spells this turn as though they had flash" % m.get_string(1)) and _add(r, "WATCH", {"text": watch, "until": "END_OF_TURN"})
	m = _m("^it gains \"(when ~ enters, .+?)\"$", s)
	if m != null and r._event_on == "SPELL_CAST":
		return OracleIr.quote_reads(_big(m.get_string(1))) and _add(r, "PUMP", {"trigger_object": true, "keywords": [], "duration": "PERMANENT", "grant_text": _big(m.get_string(1))})
	m = _m("^(return those cards to the battlefield under their owner's control) and those creatures gain haste until end of turn$", s)
	if m != null:
		return r._return_moved(m.get_string(1)) and _add(r, "PUMP", {"each": {"landed": true, "type": "creature"}, "power": 0, "toughness": 0, "keywords": ["Haste"], "duration": "END_OF_TURN"})
	if _m("^a token copy of it with half as many \\+1/\\+1 counters comes at the beginning of the next end step$", s) != null:
		return _add(r, "LATER", {"step": "END", "whose": "ANY", "ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "restrictions": [],
			"effects": [{"kind": "HALF_JELLY", "params": {}}], "text": "Create a token that's a copy of it with half as many +1/+1 counters."}})
	m = _m("^your next instant or sorcery spell this turn with mana value (\\d+) or less is copied, twice in case ~ was kicked$", s)
	if m != null:
		return _add(r, "NEXT_SPELL_COPY", {"types": ["instant", "sorcery"], "mv_max": int(m.get_string(1)), "times": {"expr": "COND_PICK", "cond": r._condition("~ was kicked"), "yes": 2, "no": 1}})
	m = _m("^that enchantment gains \"(cumulative upkeep .+?)\\.?\"$", s)
	if m != null and _it(r) >= 0 and OracleIr.quote_reads(_big(m.get_string(1))):
		return _add(r, "PUMP", {"target": _it(r), "keywords": [], "duration": "PERMANENT", "grant_text": _big(m.get_string(1))})
	m = _m("^you take that creature for the turn, untapped and with haste, given its power is (\\d+) or less or you control another (\\w+)$", s)
	if m != null and _it(r) >= 0:
		var it := _it(r)
		var kin := r._condition("you control another " + m.get_string(2))
		if kin.is_empty():
			return false
		## (looked at once: gaining control of a Lizard doesn't change the answer halfway)
		var asked := {"any": [{"done": {"expr": "SLOT_PICK", "target": it, "query": {"power_max": int(m.get_string(1))}, "yes": 1, "no": 0}, "min": 1}, kin], "memo": "taken%d" % r._effects.size()}
		for fx in [["GAIN_CONTROL", {"target": it, "duration": "END_OF_TURN"}], ["UNTAP", {"target": it}], ["PUMP", {"target": it, "power": 0, "toughness": 0, "keywords": ["Haste"], "duration": "END_OF_TURN"}]]:
			_add(r, str(fx[0]), (fx[1] as Dictionary).merged({"if_cond": asked.duplicate(true)}))
		return true
	## (a token's own rule: Rekindling Phoenix)
	m = _m("^(sacrifice ~ and )?return target card named ([A-Z][^.]+?) from your graveyard to the battlefield$", s)
	if m != null and not m.get_string(2).contains(" or "):
		if m.get_string(1) != "" and not _add(r, "SACRIFICE", {"self": true}):
			return false
		if not _said(r, "return target creature card from your graveyard to the battlefield"):
			return false
		var q: Dictionary = r._targets[-1]["query"]
		q.erase("type")
		q["name"] = m.get_string(2)
		return true
	m = _m("^you may return (target nonland permanent card from your graveyard) to your hand, or to the battlefield if that land is a plains$", s)
	if m != null and r._event_on == "ENTERS_BATTLEFIELD":
		if not _said(r, "return %s to your hand" % m.get_string(1)):
			return false
		var p := _last(r, "RETURN_FROM_GRAVEYARD")
		if p.is_empty():
			return false
		r._effects[-1] = {"kind": "SHEPHERD", "params": {"target": int(p["target"]), "query": {"subtype": "Plains"}}}
		return true
	return false


static func amount(r: OracleIr, p: String) -> Variant:
	if _m("^the exiled creature's power$", p) != null:
		return {"expr": "GONE_POWER"}
	if _m("^the total power of the cards exiled this way$", p) != null:
		return {"expr": "EXILED", "stat": "power"}
	var m := _m("^one plus the number of (opponents who .+ this way)$", p)
	if m != null:
		var n: Variant = count(r, m.get_string(1))
		return (n as Dictionary).merged({"add": 1}) if n is Dictionary else null
	return HeronWords.amount(r, p)


static func count(r: OracleIr, p: String) -> Variant:
	if _m("^opponents who \\w+ this way$", p) != null and not _of_kind(r, ["AS_PLAYERS"]).is_empty():
		return {"expr": "SEATS_DID"}
	return HeronWords.count(r, p)


static func condition(r: OracleIr, t: String) -> Dictionary:
	if _m("^it's the first end step of the turn$", t) != null:
		return {"first_end_step": true}
	if _m("^a permanent entered the battlefield face down under your control this turn$", t) != null:
		return {"amount": {"expr": "TURN", "of": "FACT", "who": "YOU", "fact": "came_down"}, "n_min": 1}
	var m := _m("^that spell's power is (\\d+) or (greater|less)$", t)
	if m != null:
		return {"amount": {"expr": "SPELL_POWER"}, ("n_min" if m.get_string(2).to_lower() == "greater" else "n_max"): int(m.get_string(1))}
	return HeronWords.condition(r, t)


static func header(r: OracleIr, h: String) -> Dictionary:
	var m := _m("^one or more lands enter under an opponent's control without being played$", h)
	if m != null:
		var base := r._header("Whenever one or more lands enter under an opponent's control")
		if base.is_empty():
			base = {"on": "ENTERS_BATTLEFIELD", "scope": "ANY", "batch": true, "filter": {"type": "land", "controller": "OPPONENT"}}
		base["only_when"] = {"unplayed": true}
		return base
	return HeronWords.header(r, h)


static func line(def: CardDefinition, t: String) -> Array:
	## "When ~ deals combat damage to a player who controls more lands than you, return it to its owner's hand. If you do, ..."
	var m := _m("^(when(?:ever)? ~ deals combat damage to a player) who controls more lands than you, return it to its owner's hand\\. (if you do, .+)$", t)
	if m != null:
		var hawk := _plain(def, "%s, return ~ to its owner's hand. %s" % [m.get_string(1), OracleIr._cap(m.get_string(2))])
		return _only(hawk, {"richer": "LANDS"})
	m = _m("^(whenever a player attacks one of your opponents), if that opponent has more life than another of your opponents, (.+)$", t)
	if m != null:
		var demon := _only(_plain(def, "%s, %s" % [m.get_string(1), m.get_string(2)]), {"richer_foe": true})
		## (and again as it resolves, CR 603.4)
		for fx in (demon[0]["effects"] if not demon.is_empty() else []):
			OracleIr.LateWords._when(fx, {"amount": {"expr": "RICHER_FOE"}, "n_min": 1})
		return demon
	m = _m("^whenever a player casts an instant or sorcery spell that targets only a single (\\w+), that player copies that spell for each other \\1 that spell could target\\. each copy targets a different one of those \\1s\\.?$", t)
	if m != null:
		var golem := _plain(def, "Whenever a player casts an instant or sorcery spell that targets only ~, copy that spell for each other creature that spell could target. Each copy targets a different one of those creatures.")
		if golem.is_empty() or not SubtypeDb.is_creature_type(m.get_string(1)) or str(golem[0]["effects"][0]["kind"]) != "COPY_ENTRY":
			return []
		(golem[0]["trigger"]["filter"] as Dictionary)["aim"] = {"only": [{"subtype": m.get_string(1)}]}
		(golem[0]["effects"][0]["params"] as Dictionary).merge({"each": [{"subtype": m.get_string(1)}], "by": "ITS_CONTROLLER"}, true)
		return golem
	m = _m("^(if damage would be dealt to ~ while it has a \\+1/\\+1 counter on it, prevent that damage and remove that many \\+1/\\+1 counters from it)\\. each player gets as many rad counters\\.?$", t)
	if m != null:
		var flies := _plain(def, m.get_string(1) + ".")
		if flies.is_empty() or not (flies[0]["static"] as Dictionary).has("shield"):
			return []
		(flies[0]["static"]["shield"]["then"][0]["effects"] as Array).append({"kind": "RAD", "params": {"who": "EACH_PLAYER", "n": {"expr": "COUNTERS_REMOVED"}}})
		return flies
	m = _m("^whenever an opponent is dealt combat damage by one or more creatures you control, if that player lost less than (\\w+) life this turn, they lose life equal to the difference\\.?$", t)
	if m != null:
		var spider := _plain(def, "Whenever one or more creatures you control deal combat damage to an opponent, that player loses 1 life.")
		if spider.is_empty() or str(spider[0]["effects"][0]["kind"]) != "LOSE_LIFE":
			return []
		spider[0]["effects"][0]["params"]["n"] = {"expr": "MINUS", "of": [OracleIr._num(m.get_string(1)), {"expr": "OF_SEAT", "who": "TRIGGER_PLAYER", "n": {"expr": "LIFE_LOST_TURN"}}]}
		return spider
	m = _m("^whenever a source you control deals damage, if at least one permanent or player was dealt exactly (\\d+) of that damage, (.+)$", t)
	if m != null:
		var lava := _plain(def, "Whenever a source you control deals damage to a permanent or player, " + m.get_string(2))
		if lava.is_empty() or str(lava[0]["trigger"]["on"]) != "SOURCE_DAMAGE":
			return []
		(lava[0]["trigger"] as Dictionary).merge({"exactly": int(m.get_string(1)), "together": "SOURCE"}, true)
		return lava
	m = _m("^whenever an island is tapped for mana, its controller may add an additional \\{u\\}\\. if that island is snow, its controller may add an additional \\{u\\}\\{u\\} instead\\. that mana is for cumulative upkeep costs and nothing else\\.?$", t)
	if m != null:
		var only := {"uses": [{"act": "cumulative"}]}
		return [OracleIr._st({"scope": "NONE", "tap_mana": {"who": "ANY", "query": {"subtype": "Island", "none": [{"snow": true}]}, "bonus": "{U}", "spend_only": only}}),
			OracleIr._st({"scope": "NONE", "tap_mana": {"who": "ANY", "query": {"subtype": "Island", "snow": true}, "bonus": "{U}{U}", "spend_only": only.duplicate(true)}})]
	## Titania's Song
	m = _m("^each noncreature artifact loses all abilities and becomes an artifact creature with power and toughness each equal to its mana value\\.?( if ~ leaves the battlefield, this effect continues until end of turn\\.?)?$", t)
	if m != null:
		var song := [OracleIr._st({"scope": "ALL", "lose_abilities": true, "card_add": ["Artifact", "Creature"], "pt_mv": true, "query": {"type": "artifact", "not_type": "creature"}})]
		if m.get_string(1) != "":
			song.append({"kind": "TRIGGERED", "trigger": {"on": "LEAVES", "at_once": true}, "costs": [], "targets": [], "restrictions": [], "effects": [{"kind": "WATCH", "params": {
				"text": "Each noncreature artifact loses all abilities and becomes an artifact creature with power and toughness each equal to its mana value.", "until": "END_OF_TURN"}}]})
		return song
	m = _m("^~'s equip abilities cost \\{(\\d)\\} less to activate\\.?$", t)
	if m != null:
		return [OracleIr._st({"scope": "NONE", "act_cost": {"amount": int(m.get_string(1)), "kw": ["equip"], "less": true, "source": "SELF", "who": "ANY"}})]
	m = _m("^enchanted creature can't attack or block, and its activated abilities can't be activated, unless its controller had this ignored this turn\\.?$", t)
	if m != null:
		var curse := _plain(def, "Enchanted creature can't attack or block, and its activated abilities can't be activated.")
		if curse.is_empty():
			return []
		(curse[0]["static"] as Dictionary)["condition"] = {"not": {"ignored": true}}
		return curse
	m = _m("^enchanted creature's controller may (.+?) to have this ignored this turn\\.?$", t)
	if m != null:
		var way := _plain(def, "%s: Draw a card." % OracleIr._cap(m.get_string(1).trim_suffix(" of their choice").replace(" their ", " your ")))
		if way.is_empty() or (way[0]["costs"] as Array).is_empty():
			return []
		way[0]["effects"] = [{"kind": "IGNORED", "params": {}}]
		(way[0]["restrictions"] as Array).append_array(["ANY_PLAYER", "NO_STACK", {"host_seat": true}])
		return way
	## (Martyrdom's lent ability; a battle can't be chosen)
	m = _m("^\\{0\\}: the next (\\d+) damage that would be dealt to target creature, planeswalker, or player this turn is dealt to ~ instead\\.?$", t)
	if m != null:
		var saved := _plain(def, "{0}: The next %s damage that would be dealt to any target this turn is dealt to ~ instead." % m.get_string(1))
		if saved.is_empty() or (saved[0]["targets"] as Array).size() != 1:
			return []
		(saved[0]["targets"][0].get_or_add("query", {}) as Dictionary)["no_battle"] = true
		return saved
	m = _m("^~'s power is equal to (the number of .+?) and its toughness is equal to that number plus (\\d+)\\.?$", t)
	if m != null:
		var size: Variant = OracleIr.new()._amount_phrase(m.get_string(1))
		if not size is Dictionary or not OracleIr.words_known(size):
			return []
		var taller := (size as Dictionary).duplicate(true)
		taller["add"] = int(taller.get("add", 0)) + int(m.get_string(2))
		return [OracleIr._st({"scope": "SELF", "cda_pt": {"p": size, "t": taller}})]
	return HeronWords.line(def, t)


## A triggered line that only goes off when that's so about its event (PloverEffects.lets).
static func _only(tree: Array, when: Dictionary) -> Array:
	if tree.is_empty() or str(tree[0]["kind"]) != "TRIGGERED":
		return []
	(tree[0]["trigger"] as Dictionary)["only_when"] = when
	return tree
