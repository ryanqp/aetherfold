extends RefCounted
## Short sentences that few cards have, asked once the other readers have passed: flash for a while, a trigger that counters what aimed at it
## unless its controller pays, "its owner shuffles it into their library", turning face down, a shown part of a hand, two targets of one player
## of which one is picked, drawing "up to" some cards, coins flipped until one is lost, the monarch for somebody else, tokens called after a card.
## What they do is in engine/abilities/small_effects.gd (SmallEffects) unless an older effect fits.
## No class_name: preload it (SmallWords).

const COLORS := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func sentence(r: OracleIr, s: String) -> bool:
	for reader in [_flash, _counter, _shuffled, _players, _picked, _cards, _said_twice, _while_fighting, _unless, _doors, _with_counters, _elsewhere]:
		var e0 := r._effects.size()
		var t0 := r._targets.size()
		if (reader as Callable).call(r, s):
			return true
		r._effects.resize(e0)
		r._targets.resize(t0)
	return false


## Rooms (CR 709.5): "you unlock this door", "you fully unlock a Room", and both events of eerie in one trigger.
static func header(r: OracleIr, h: String) -> Dictionary:
	if _m("^you unlock this door$", h) != null:
		return {"on": "DOOR_UNLOCKED"}
	if _m("^you fully unlock a room$", h) != null:
		return {"on": "FULLY_UNLOCKED", "scope": "YOU"}
	## "Whenever ~ becomes untapped during your untap step"
	var during := _m("^(.+ becomes? untapped) during your untap step$", h)
	if during != null:
		var woke := r._header(during.get_string(1))
		if not woke.is_empty() and not woke.has("condition"):
			woke["condition"] = {"my_turn": true, "step": "UNTAP"}
			return woke
		return {}
	var m := _m("^(.+? enters) and (?:when(?:ever)? )?you fully unlock a room$", h)
	if m != null:
		var t := r._header(m.get_string(1))
		if not t.is_empty() and str(t.get("on", "")) == "ENTERS_BATTLEFIELD":
			t["also_on"] = (t.get("also_on", []) as Array) + ["FULLY_UNLOCKED"]
			return t
	return {}


## "Unlock a locked door of up to one target Room you control", "lock or unlock a door of target Room you control".
static func _doors(r: OracleIr, s: String) -> bool:
	var m := _m("^(lock or unlock a|unlock a locked) door of ((?:up to one )?target room(?: you control)?|a room you control)$", s)
	if m == null:
		return false
	var p := {"do": "EITHER" if m.get_string(1).to_lower().begins_with("lock ") else "UNLOCK"}
	if m.get_string(2).to_lower().begins_with("a room"):
		p["pick"] = {"subtype": "Room", "controller": "SOURCE_CONTROLLER"}
	else:
		p["target"] = r._target(m.get_string(2))
		if int(p["target"]) < 0:
			return false
	r._effects.append({"kind": "DOOR", "params": p})
	return true


## "Creatures enchanted player controls enter tapped.": what the same line about your opponents does, about that player.
static func line(def: CardDefinition, text: String) -> Array:
	if _m("\\benchanted (?:player|opponent) controls\\b", text) == null or _m("\\bopponents?\\b(?! controls)|\"", text) != null:
		return []
	var out := OracleIr.new()._read_line(def, RegEx.create_from_string("(?i)\\benchanted (?:player|opponent) controls\\b").sub(text, "your opponents control", true))
	## (a copy: some of what was read is shared by every line that says the same)
	out = out.duplicate(true)
	if out.is_empty() or OracleIr.has_note(out) or not _theirs(out):
		return []
	return out


## Turns every {"controller": "OPPONENT"} into the enchanted player; whether there was one.
static func _theirs(v: Variant) -> bool:
	var any := false
	if v is Dictionary:
		for k in v:
			if str(k) == "controller" and str(v[k]) == "OPPONENT":
				v[k] = "ENCHANTED_PLAYER"
				any = true
			elif _theirs(v[k]):
				any = true
	elif v is Array:
		for x in v:
			if _theirs(x):
				any = true
	return any


## Sentences that only mean something together, written as one (before they are split at the periods).
static func joined(text: String) -> String:
	## "Target player reveals three cards from their hand and you choose one of them. That player discards that card."
	text = RegEx.create_from_string("(?i)\\b(target (?:player|opponent)|that player) reveals (a number of|[a-z]+) cards from their hand( equal to [^.]+?|, where x is [^.]+?)?(?: and you|\\. you) choose one of (?:them|those cards)\\. that player discards that card\\b") \
		.sub(text, "$1 discards the one you choose of $2 cards they show$3", true)
	text = RegEx.create_from_string("(?i)\\b(target (?:player|opponent)|that player) reveals ([a-z]+) cards from their hand(?: and you|\\. you) choose two of (?:them|those cards)\\. that player discards those cards\\b") \
		.sub(text, "$1 discards the two you choose of $2 cards they show", true)
	## "a 2/2 Elemental creature token that's all colors"
	text = RegEx.create_from_string("(?i)\\bcreate (an?|\\w+) ((?:tapped )?\\d+/\\d+) ([^.\"]*?\\btokens?\\b[^.\"]*?) that(?:'s| are) all colors").sub(text, "create $1 $2 white, blue, black, red, and green $3", true)
	## "Choose two target creatures controlled by the same player. ... one of them ... the other"
	if _m("\\bone of (?:them|those)\\b", text) != null:
		text = RegEx.create_from_string("(?i)\\b(choose two target [a-z]+ controlled by the same (?:player|opponent))\\.").sub(text, "$1 and tell them apart.")
	## "that player gets an additional poison counter"
	text = RegEx.create_from_string("(?i)\\bgets an additional poison counter\\b").sub(text, "gets a poison counter", true)
	## "Choose target creature. Its owner shuffles it into their library."
	text = RegEx.create_from_string("(?i)\\bchoose (target [^.]+)\\. its owner shuffles it into their library").sub(text, "shuffle $1 into its owner's library", true)
	return text


## "You may cast creature spells this turn as though they had flash.", "The next sorcery spell you cast this turn can be cast as though it had
## flash.", "Until your next turn, you may cast sorcery spells as though they had flash."
static func _flash(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:you may cast (.*?)spells this turn as though they had flash|(until your next turn), you may cast (.*?)spells as though they had flash|the next (.*?)(?:spell you cast|card you play) this turn can be (?:cast|played) as though it had flash)$", s)
	if m == null:
		return false
	var kind := (m.get_string(1) + m.get_string(3) + m.get_string(4)).strip_edges()
	var q := {}
	if kind != "":
		var spec := r._spend_only("cast %s spells" % kind)
		if spec.is_empty():
			return false
		q = spec["query"]
	var p := {"query": q}
	if m.get_string(2) != "":
		p["until"] = "YOUR_NEXT_TURN"
	if s.to_lower().begins_with("the next "):
		p["once"] = true
	r._effects.append({"kind": "FLASH_NOW", "params": p})
	return true


## "Whenever ~ becomes the target of a spell or ability an opponent controls, counter that spell or ability unless its controller pays {2}."
static func _counter(r: OracleIr, s: String) -> bool:
	var m := _m("^counter (?:that spell or ability|that spell|that ability|it)(?: unless (?:its controller|that player|that (?:spell|ability)'s controller) pays (.+))?$", s)
	if m == null or not (r._spell_trigger or r._ability_trigger or r._event_on in ["BECOMES_TARGET", "EV_TARGET"]) \
			or r._last_slot(range(r._targets.size()), ["SPELL_ON_STACK", "ABILITY_ON_STACK"]) >= 0:
		return false
	if m.get_string(1) == "":
		r._effects.append({"kind": "COUNTER_SPELL", "params": {"trigger_spell": true}})
		return true
	var price := r._unless_price(m.get_string(1))
	if price.is_empty():
		return false
	price["trigger_spell"] = true
	r._effects.append({"kind": "COUNTER_UNLESS_PAY", "params": price})
	return true


## "Target player draws three cards, loses 3 life, and gets three poison counters.": two sentences about one player.
static func _said_twice(r: OracleIr, s: String) -> bool:
	var m := _m("^((target (?:player|opponent)|each (?:player|opponent)) .+?),? and gets? (an?|two|three) poison counters?$", s)
	if m != null:
		var who := m.get_string(2) if m.get_string(2).to_lower().begins_with("each") else "that player"
		var said := RegEx.create_from_string("^(.+?), (.+)$").sub(m.get_string(1), "$1 and $2") if s.contains(", and gets") else m.get_string(1)
		return r._clause(said) and r._clause("%s gets %s poison counters" % [who, m.get_string(3)] if m.get_string(3).length() > 2 else "%s gets a poison counter" % who)
	## "Target opponent loses 2 life, gets a poison counter, then mills six cards."
	m = _m("^(target (?:player|opponent)) (\\w+ [^,]+), gets a poison counter, then (\\w+ [^,]+)$", s)
	if m != null:
		return r._clause("%s %s" % [m.get_string(1), m.get_string(2)]) and r._clause("that player gets a poison counter") and r._clause("that player " + m.get_string(3))
	## "Each opponent who has three or more poison counters loses 3 life."
	m = _m("^each opponent who has (\\w+) or more poison counters (.+)$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		var e0 := r._effects.size()
		var t0 := r._targets.size()
		if not r._clause("each opponent " + m.get_string(2)) or r._effects.size() != e0 + 1 or r._targets.size() != t0:
			return false
		var p: Dictionary = (r._effects[e0] as Dictionary)["params"]
		if str(p.get("who", "")) != "EACH_OPPONENT":
			return false
		p["who"] = "SICK_%d" % OracleIr._num(m.get_string(1))
		return true
	return false


## "~ gains banding until end of combat.": what an effect until end of turn does, for the combat only (CR 511.2).
static func _while_fighting(r: OracleIr, s: String) -> bool:
	var m := _m("^(.+) until end of combat$", s)
	if m == null:
		return false
	var e0 := r._effects.size()
	if not r._clause(m.get_string(1) + " until end of turn") or r._effects.size() == e0:
		return false
	for fx in r._effects.slice(e0):
		if not str((fx as Dictionary)["kind"]) in ["PUMP", "BECOME_CREATURE"] or str(((fx as Dictionary)["params"] as Dictionary).get("duration", "END_OF_TURN")) != "END_OF_TURN":
			return false
		((fx as Dictionary)["params"] as Dictionary)["duration"] = "END_OF_COMBAT"
	return true


## "Sacrifice a creature unless an opponent has three or more poison counters.": asked as it happens.
static func _unless(r: OracleIr, s: String) -> bool:
	var m := _m("^([^\"]+?) unless ([^\"]+)$", s)
	if m == null or _m("\\bpays?\\b", m.get_string(2)) != null or m.get_string(1).to_lower().begins_with("if "):
		return false
	var cond := r._condition(m.get_string(2))
	if cond.is_empty():
		return false
	var e0 := r._effects.size()
	if not r._clause(m.get_string(1)) or r._effects.size() == e0:
		return false
	for fx in r._effects.slice(e0):
		if ((fx as Dictionary)["params"] as Dictionary).has("if_cond"):
			return false
		((fx as Dictionary)["params"] as Dictionary)["if_cond"] = {"not": cond}
	return true


## "~'s owner shuffles it into their library.", "Shuffle target nontoken permanent you control into its owner's library."
static func _shuffled(r: OracleIr, s: String) -> bool:
	if _shuffle_in(r, s):
		return true
	## "The owner of target nonland permanent puts it into their library second from the top or on the bottom."
	var deep := _m("^(?:the owner of (target .+)|(target .+)'s owner) puts it (?:into their library second from the top or on the bottom|on their choice of the top or bottom of their library)$", s)
	if deep != null:
		var under := r._target(deep.get_string(1) + deep.get_string(2))
		if under < 0 or str((r._targets[under] as Dictionary)["kind"]) != "PERMANENT":
			return false
		r._effects.append({"kind": "TUCK", "params": {"target": under, "where": "second"} if s.contains("second") else {"target": under}})
		return true
	## "When ~ dies, you may shuffle it into your library.", "Shuffle ~ into your library from your graveyard, then draw a card."
	var also := _m("^(.+?library)(?: from your graveyard)?, then (?:(draws? .+)|(.+))$", s)
	if also != null and _m("^(?:the owner of target|target .+'s owner|shuffle |~'s owner)", s) != null:
		if not _shuffled(r, also.get_string(1)):
			return false
		var last: Dictionary = (r._effects[r._effects.size() - 1] as Dictionary)["params"]
		if last.has("target"):
			return r._clause("its owner " + also.get_string(2) + also.get_string(3))
		return _m("^shuffle ", s) != null and r._clause(also.get_string(2) + also.get_string(3))
	## (a card's own ability in a graveyard is its owner's, CR 113.8)
	if _m("^its owner shuffles their graveyard into their library$", s) != null and r._it_ref().has("self") and not r._host_event and _m("put into (?:a|your) graveyard from anywhere", r._full_line) != null:
		r._effects.append({"kind": "GRAVEYARD_INTO_LIBRARY", "params": {"who": "CONTROLLER"}})
		return true
	var drawn := _m("^(~'s owner shuffles (?:him|her|it|~|them) into their library) and (draws .+)$", s)
	if drawn != null:
		var n0 := r._effects.size()
		if not _shuffled(r, drawn.get_string(1)) or not r._clause("you " + drawn.get_string(2).replace("draws", "draw")) or r._effects.size() != n0 + 2:
			return false
		(r._effects[-1]["params"] as Dictionary)["who"] = "SOURCE_OWNER"
		return true
	if _m("^~'s owner shuffles (?:him|her|them) into their library$", s) != null:
		return _shuffled(r, "~'s owner shuffles it into their library")
	if _m("^enchanted (?:creature|permanent)'s owner shuffles it into their library$", s) != null:
		r._effects.append({"kind": "TUCK", "params": {"attached": true, "where": "shuffle"}})
		return true
	if _m("^shuffle (?:it|~) into your library(?: from your graveyard)?$", s) != null and (s.contains("~") or r._it_ref().has("self")):
		r._effects.append({"kind": "SELF_TO_LIBRARY_SHUFFLE", "params": {}})
		return true
	if _m("^(?:(?:its|~'s) owner shuffles (?:it|~) into their library|shuffle (?:it|~) into its owner's library)$", s) != null:
		if not s.contains("~") and not r._it_ref().has("self"):
			var that := r._it_ref()
			if not that.has("target") or str((r._targets[int(that["target"])] as Dictionary)["kind"]) != "PERMANENT":
				return false
			r._effects.append({"kind": "TUCK", "params": {"target": int(that["target"]), "where": "shuffle"}})
			return true
		r._effects.append({"kind": "SELF_TO_LIBRARY_SHUFFLE", "params": {}})
		return true
	var m := _m("^(?:shuffle (target .+) into its owner's library|(target .+)'s owner shuffles it into their library|the owner of (target .+) shuffles it into their library)$", s)
	if m == null:
		return false
	var slot := r._target(m.get_string(1) + m.get_string(2) + m.get_string(3))
	if slot < 0 or str((r._targets[slot] as Dictionary)["kind"]) != "PERMANENT":
		return false
	r._effects.append({"kind": "TUCK", "params": {"target": slot, "where": "shuffle"}})
	return true


## "Shuffle your hand and graveyard into your library", "... all permanents you own ...", "... all creature cards from your graveyard ...",
## "... a card from your hand ...", "... any number of cards from your hand ...", "you shuffle up to four cards from your graveyard ...".
static func _shuffle_in(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:you )?shuffle (.+) into your library$", s)
	if m == null or m.get_string(1).contains("target ") or _m("^(?:it|~|your graveyard)$", m.get_string(1)) != null:
		return false
	var parts: Array = []
	for raw in RegEx.create_from_string("(?i),? and (?:your )?|, (?:your )?").sub(m.get_string(1), "|", true).split("|", false):
		var t := str(raw).strip_edges().to_lower()
		var whole := _m("^(?:(?:all|the) (?:of the )?cards (?:from|in) )?(?:your )?(hand|graveyard)$", t)
		if whole != null:
			parts.append({"zone": whole.get_string(1).to_upper()})
			continue
		var own := _m("^all (.+?) you own$", t)
		if own != null:
			var q := r._one_query(own.get_string(1)) if own.get_string(1) != "permanents" else {"permanent": true}
			if q.is_empty() or q.has("controller"):
				return false
			parts.append({"zone": "BATTLEFIELD", "filter": q})
			continue
		var some := _m("^(all|a|an|one|any number of|up to (?:one|two|three|four|five|ten|x)|two|three) (.*?)cards?( of that type| of the chosen type)? from your (hand|graveyard)$", t)
		if some == null:
			return false
		var filter: Variant = r._card_filter(some.get_string(2))
		if filter == null:
			return false
		var part := {"zone": some.get_string(4).to_upper()}
		if some.get_string(3) != "":
			filter = (filter as Dictionary).duplicate()
			filter["subtype"] = "$chosen"
			if not r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "CHOOSE_TYPE"):
				return false
		if not (filter as Dictionary).is_empty():
			part["filter"] = filter
		var how := some.get_string(1)
		if how == "any number of":
			part["n"] = 99
		elif how.begins_with("up to "):
			part["n"] = r._amt(how.substr(6))
		elif how != "all":
			part["n"] = OracleIr._num(how)
			part["must"] = true
		parts.append(part)
	if parts.is_empty():
		return false
	r._effects.append({"kind": "SHUFFLE_IN", "params": {"parts": parts}})
	return true


static func _players(r: OracleIr, s: String) -> bool:
	## "Target opponent becomes the monarch.", "Whenever ~ deals combat damage to a player, ..., that player becomes the monarch."
	var m := _m("^(target (?:player|opponent)|that player) becomes the monarch$", s)
	if m != null:
		var who := _who(r, m.get_string(1))
		if who != "":
			r._effects.append({"kind": "BECOME_MONARCH", "params": {"who": who}})
		return who != ""
	## "You and permanents you control gain hexproof until end of turn."
	m = _m("^(you|players) gain hexproof until end of turn$", s)
	if m != null:
		r._effects.append({"kind": "PLAYER_SHIELD", "params": {"who": "CONTROLLER" if m.get_string(1).to_lower() == "you" else "EACH_PLAYER"}})
		return true
	m = _m("^you and (.+ you control) gain (hexproof(?: and indestructible)?) until end of turn$", s)
	if m != null:
		var e0 := r._effects.size()
		if not r._clause("%s gain %s until end of turn" % [m.get_string(1), m.get_string(2)]):
			return false
		r._effects.insert(e0, {"kind": "PLAYER_SHIELD", "params": {"who": "CONTROLLER"}})
		return true
	## "Each other player may draw up to three cards."
	m = _m("^(?:(each (?:other )?player|each opponent|target (?:player|opponent)|you|its controller|that player)(?: may)? )?draws? up to (\\w+) cards$", s)
	if m != null and OracleIr._num(m.get_string(2)) > 0:
		var who2 := _who(r, m.get_string(1) if m.get_string(1) != "" else "you")
		if who2 != "":
			r._effects.append({"kind": "DRAW_UP_TO", "params": {"who": who2, "n": OracleIr._num(m.get_string(2))}})
		return who2 != ""
	## "Whenever enchanted artifact becomes tapped, its controller gets a poison counter.", "... they get that many poison counters."
	m = _m("^(?:its controller gets (an?|two|three) poison counters?|(?:they|that player) gets? that many poison counters)$", s)
	if m != null:
		var n: Variant = OracleIr._num(m.get_string(1)) if m.get_string(1) != "" else r._that_much()
		if n == null or (n is int and int(n) <= 0):
			return false
		var e1 := r._effects.size()
		## (whose it is, is worked out the way "its controller loses 1 life" does it)
		if not r._clause("its controller loses 1 life" if m.get_string(1) != "" else "that player loses 1 life") or r._effects.size() != e1 + 1:
			return false
		var whose := str(((r._effects[e1] as Dictionary)["params"] as Dictionary).get("who", ""))
		r._effects.resize(e1)
		if whose == "":
			return false
		r._effects.append({"kind": "POISON", "params": {"n": n, "who": whose}})
		return true
	## "Flip a coin until you lose a flip.": "for each flip you won" counts what came before
	if _m("^flip a coin until you lose a flip$", s) != null:
		r._effects.append({"kind": "FLIP_UNTIL", "params": {}})
		return true
	## "Target player discards the one you choose of three cards they show" (SmallWords.joined)
	m = _m("^(target (?:player|opponent)|that player) discards the (?:one|two) you choose of (a number of|\\w+) cards they show(?: equal to (.+))?$", s)
	if m != null:
		var many: Variant = r._amount_phrase(m.get_string(3)) if m.get_string(3) != "" else r._amt(m.get_string(2))
		var who3 := _who(r, m.get_string(1))
		if many == null or who3 == "" or (many is int and int(many) <= 0) or (m.get_string(3) != "") != (m.get_string(2).to_lower() == "a number of"):
			return false
		r._effects.append({"kind": "SHOW_SOME_DISCARD", "params": {"who": who3, "n": many}})
		if s.contains(" the two you choose "):
			(r._effects[-1]["params"] as Dictionary)["picks"] = 2
		return true
	return false


## "Return a creature card from your graveyard to the battlefield with two +1/+1 counters on it."
static func _with_counters(r: OracleIr, s: String) -> bool:
	var m := _m("^(return an? .+? from your graveyard to the battlefield) with (an?|\\w+) (?:additional )?(\\S+) counters? on it$", s)
	if m == null:
		return false
	var from := r._effects.size()
	if not r._clause(m.get_string(1)) or r._effects.size() != from + 1 or str((r._effects[from] as Dictionary)["kind"]) != "TAKE_CARDS":
		return false
	((r._effects[from] as Dictionary)["params"] as Dictionary)["counters"] = {m.get_string(3): 1 if m.get_string(2).to_lower() in ["a", "an"] else r._amt(m.get_string(2))}
	return true


## "Then attach ~ to another one of your opponents chosen at random.", "Put target artifact into its owner's library just beneath the top X cards
## of that library.", "Return up to X cards from among cards exiled with ~ to their owners' hands."
static func _elsewhere(r: OracleIr, s: String) -> bool:
	if _m("^(?:then )?attach ~ to another one of your opponents chosen at random$", s) != null:
		r._effects.append({"kind": "ATTACH_AT_RANDOM", "params": {}})
		return true
	var m := _m("^put (target .+?) into its owner's library just beneath the top (\\w+) cards of that library$", s)
	if m != null:
		var slot := r._target(m.get_string(1))
		if slot < 0:
			return false
		r._effects.append({"kind": "UNDER_TOP", "params": {"target": slot, "n": r._amt(m.get_string(2))}})
		return true
	m = _m("^return up to (\\w+) cards from among cards exiled with ~ to their owners' hands$", s)
	if m != null:
		r._effects.append({"kind": "PICK_EXILED", "params": {"n": r._amt(m.get_string(1)), "cards": "WITH", "may": true}})
		r._effects.append({"kind": "EXILED_REST", "params": {"cards": "IT", "to": "HAND"}})
		return true
	return false


## The player a phrase names, as an effect's `who`; "" when it isn't known.
static func _who(r: OracleIr, phrase: String) -> String:
	match phrase.to_lower():
		"you":
			return "CONTROLLER"
		"each player":
			return "EACH_PLAYER"
		"each other player", "each opponent":
			return "EACH_OPPONENT"
		"target player", "target opponent":
			var slot := r._target(phrase)
			return "TARGET_%d" % slot if slot >= 0 else ""
		"each opponent who voted for a choice you voted for":
			return "AGREED"
		"each opponent who voted for a choice you didn't vote for":
			return "DISAGREED"
		"its controller":
			var on := r._last_slot(range(r._targets.size()), ["PERMANENT", "SPELL_ON_STACK", "ABILITY_ON_STACK"])
			return "CONTROLLER_OF_TARGET_%d" % on if on >= 0 else ""
		"that player":
			return r.AboutWords._whose(r)
	return ""


## Two targets one player controls, of which one is picked: "Their controller chooses and sacrifices one of them. Return the other to its
## owner's hand." After PICK_OF_TWO the picked one is the first target and "the other" the second.
static func _picked(r: OracleIr, s: String) -> bool:
	## "Choose two target creatures controlled by the same player.": when what follows tells them apart
	var two := _m("^choose two target (creature|permanent|artifact|land)s controlled by the same (player|opponent) and tell them apart$", s)
	if two != null and r._targets.is_empty():
		var kind := two.get_string(1) + (" an opponent controls" if two.get_string(2).to_lower() == "opponent" else "")
		if r._target("target " + kind) < 0 or r._target("another target " + kind) < 0:
			return false
		(r._targets[1] as Dictionary)["relation"] = "SAME_CONTROLLER"
		return true
	var pair := r._targets.size() == 2 and str((r._targets[1] as Dictionary).get("relation", "")) == "SAME_CONTROLLER"
	if not pair and r._targets.size() == 1 and str((r._targets[0] as Dictionary).get("relation", "")) == "SAME_CONTROLLER" and int((r._targets[0] as Dictionary).get("count", 1)) == 2:
		pair = true
	if not pair:
		return false
	var said := r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "PICK_OF_TWO")
	var m := _m("^(?:(?:that player|their controller) (?:chooses and )?sacrifices one of (?:them|those creatures)(?: of their choice)?)$", s)
	if m != null and not said:
		r._effects.append({"kind": "PICK_OF_TWO", "params": {"who": "CONTROLLER_OF_TARGET_0"}})
		r._effects.append({"kind": "SACRIFICE", "params": {"target": 0, "who": "CONTROLLER_OF_TARGET_0"}})
		return true
	if _m("^(?:that player|their controller) chooses one of (?:them|those creatures)$", s) != null and not said:
		r._effects.append({"kind": "PICK_OF_TWO", "params": {"who": "CONTROLLER_OF_TARGET_0"}})
		return true
	m = _m("^(exile|destroy) one of (?:them|those creatures) and (.+ the other)$", s)
	if m != null and not said:
		r._effects.append({"kind": "PICK_OF_TWO", "params": {"who": "CONTROLLER"}})
		return _on_slot(r, m.get_string(1) + " target creature", 0) and _on_slot(r, RegEx.create_from_string("(?i)\\bthe other$").sub(m.get_string(2), "target creature"), 1)
	if not said:
		return false
	m = _m("^(.+ damage to) that creature, and the other (can't .+)$", s)
	if m != null:
		return _on_slot(r, m.get_string(1) + " target creature", 0) and _on_slot(r, "target creature " + m.get_string(2), 1)
	if _m("\\bthe other\\b", s) != null:
		return _on_slot(r, RegEx.create_from_string("(?i)\\bthe other\\b").sub(s, "target creature"), 1)
	return false


## Reads `s`, whose one target is really the target in slot `slot`.
static func _on_slot(r: OracleIr, s: String, slot: int) -> bool:
	var rd := OracleIr.new()
	r._context_to(rd)
	rd._pay_links = r._pay_links
	if not rd._clause(s) or rd._targets.size() != 1 or rd._effects.is_empty():
		return false
	for fx in rd._effects:
		var p: Dictionary = (fx as Dictionary)["params"]
		if int(p.get("target", -1)) != 0 or str(p).contains("TARGET_0"):
			return false
		p["target"] = slot
	r._effects.append_array(rd._effects)
	return true


static func _cards(r: OracleIr, s: String) -> bool:
	## "{3}{U}{U}: Turn ~ face down."
	if _m("^turn (?:~|it) face down$", s) != null and (s.contains("~") or r._it_ref().has("self")):
		r._effects.append({"kind": "TURN_DOWN", "params": {}})
		return true
	## "Return up to one target instant card and up to one target sorcery card from your graveyard to your hand."
	var m := _m("^return ((?:up to one )?target .+? card(?: with [a-z ]+)?(?:(?:,| and|, and) (?:up to one )?target .+? card(?: with [a-z ]+)?)+) from your graveyard to (your hand|the battlefield)$", s)
	if m != null:
		for raw in RegEx.create_from_string("(?i)(up to one )?target ((?:(?!target ).)+? card(?: with [a-z ]+?)?)(?=(?:,| and|, and) (?:up to one )?target |$)").search_all(m.get_string(1)):
			var part := raw as RegExMatch
			var e0 := r._effects.size()
			var t0 := r._targets.size()
			if not r._clause("return target %s from your graveyard to %s" % [part.get_string(2), m.get_string(2)]) or r._effects.size() != e0 + 1 or r._targets.size() != t0 + 1 \
					or str((r._effects[e0] as Dictionary)["kind"]) != "RETURN_FROM_GRAVEYARD":
				return false
			if part.get_string(1) != "":
				(r._targets[t0] as Dictionary)["optional"] = true
		return true
	## "Sacrifice ~ unless you pay its mana cost."
	if _m("^sacrifice ~ unless you pay its mana cost$", s) != null:
		r._pay_links += 1
		var link := "paid_%d" % r._pay_links
		r._effects.append({"kind": "PAY_OPTIONAL", "params": {"own_cost": true, "link": link}})
		r._effects.append({"kind": "SACRIFICE", "params": {"self": true, "if_not_link": link}})
		return true
	return false


## "each flip you won" -> how many (FLIP_UNTIL); null for anything else.
static func count(r: OracleIr, phrase: String) -> Variant:
	if _m("^(?:the number of )?(?:coin )?flips? you(?:'ve)? won(?: this way)?$", phrase.strip_edges()) != null and r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "FLIP_UNTIL"):
		return {"expr": "FLIPS_WON"}
	## "each card they own in exile with a hit counter on it"
	var kept := _m("^cards? you own in exile with an? ([a-z]+) counter on (?:it|them)$", phrase.strip_edges())
	if kept != null:
		return {"query": {"zone": "EXILE", "has_counter": kept.get_string(1).to_lower()}}
	if _m("^dilemmas? you(?:'ve| have) faced this turn$", phrase.strip_edges()) != null:
		return {"expr": "FACT", "what": "dilemmas"}
	if _m("^poison counters? you have$", phrase.strip_edges()) != null:
		return {"expr": "POISON"}
	if _m("^different names among unlocked doors of rooms you control$", phrase.strip_edges()) != null:
		return {"expr": "DOOR_NAMES"}
	return null


## What a player does in their own part of "each player may put two +1/+1 counters on a creature they control": [] when it isn't one of these.
static func seat(t: String) -> Array:
	var m := _m("^puts? (\\w+) (\\+1/\\+1|-1/-1|[a-z]+) counters? on (?:an? (.+)|one of (?:their|your) (.+)s) (?:they|you) control$", t.trim_suffix(" of your choice"))
	if m == null or OracleIr._num(m.get_string(1)) <= 0:
		return []
	var q := OracleIr.new()._general_query("target %s you control" % (m.get_string(3) + m.get_string(4)))
	if q.is_empty():
		return []
	return [{"kind": "PICK_PUT", "params": {"n": OracleIr._num(m.get_string(1)), "name": m.get_string(2).to_lower(), "query": q}}]
