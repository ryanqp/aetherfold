extends RefCounted
## Conditions about somebody or something the ability already spoke of: "if that player has no cards in hand", "if that opponent controls more
## lands than you", "if you controlled it", "if that artifact had counters on it", "if it wasn't attacking". And "put those counters on ...".
## No class_name: preload it (AboutWords).

const IfWords := preload("res://engine/cards/if_words.gd")


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


# --- That player ------------------------------------------------------------------------------------------

## Whose "that player" is: the player targeted, else the one the trigger is about. "" when there's none.
static func _whose(r: OracleIr) -> String:
	for i in range(r._targets.size() - 1, -1, -1):
		var slot: Dictionary = r._targets[i]
		if str(slot.get("kind", "")) == "PLAYER":
			return "TARGET_%d" % i
		## ("target artifact or creature card from an opponent's graveyard ... Then that player mills X cards.": whose it was)
		if str(slot.get("kind", "")) == "CARD_IN_ZONE" and str((slot.get("query", {}) as Dictionary).get("controller", "")) == "OPPONENT" \
				and str((slot["query"] as Dictionary).get("zone", "")) == "GRAVEYARD":
			return "OWNER_OF_TARGET_%d" % i
		if str(slot.get("kind", "")) == "ANY_TARGET":
			return ""
	if r._is_spell or r._no_event:
		return ""
	if r._damaged_player:
		return "DEFENDER"
	if str(r._event_on) == "EV_ATTACK":
		return "TRIGGER_PLAYER"
	if str(r._event_on).contains("ATTACK"):
		return "DEFENDER"
	if r._player_event:
		return "TRIGGER_PLAYER"
	return "EVENT_CONTROLLER" if r._other_it and not r._self_it else ""


## "that player has two or fewer cards in hand" is "you have two or fewer cards in hand" asked of that player (IfRules `as_player`).
static func player(r: OracleIr, t: String) -> Dictionary:
	## "Exile target card from an opponent's graveyard. If no cards are in that graveyard, ...": its owner's
	if _m("^(?:no cards are in that graveyard|there are no cards in that graveyard|that graveyard is empty)$", t) != null:
		for i in range(r._targets.size() - 1, -1, -1):
			if str((r._targets[i] as Dictionary).get("kind", "")) == "CARD_IN_ZONE":
				var bare := OracleIr.new()._condition("there are no cards in your graveyard")
				return {"as_player": {"who": "OWNER_OF_TARGET_%d" % i, "cond": bare}} if not bare.is_empty() else {}
		return {}
	## "Counter that spell instead if its controller has three or more poison counters."
	var sick := _m("^its controller has (\\w+) or more poison counters$", t)
	if sick != null and OracleIr._num(sick.get_string(1)) > 0:
		var on := r._last_slot(range(r._targets.size()), ["PERMANENT", "SPELL_ON_STACK"])
		return {"as_player": {"who": "CONTROLLER_OF_TARGET_%d" % on, "cond": {"poison_min": OracleIr._num(sick.get_string(1))}}} if on >= 0 else {}
	var few := _m("^(that player|they) (?:has|have) (fewer|more) than (\\w+) poison counters$", t)
	if few != null and OracleIr._num(few.get_string(3)) > 0:
		var ill: Variant = r._amount_phrase("the number of poison counters that player has")
		if ill == null:
			return {}
		var at := OracleIr._num(few.get_string(3))
		return {"done": ill, "max": at - 1} if few.get_string(2).to_lower() == "fewer" else {"done": ill, "min": at + 1}
	var m := _m("^(?:that|the) (?:player|opponent) (.+)$|^they (have|control|didn't|haven't) (.+)$", t)
	if m == null:
		return {}
	var said := m.get_string(1) if m.get_string(1) != "" else m.get_string(2) + " " + m.get_string(3)
	var who := _whose(r)
	if who == "":
		return {}
	if said.to_lower() == "is you":
		return {"as_player": {"who": who, "is_you": true}}
	var out := asked_of(said)
	if out.is_empty():
		return {}
	out["who"] = who
	return {"as_player": out}


## What is said of a player ("controls more lands than you", "has no cards in hand"), as the same condition asked with them as "you": {cond, not_you}.
static func asked_of(what: String) -> Dictionary:
	var said := what
	var not_you := false
	if _m(" than (?:each other player|you)$", said) != null:
		## (with two players "more than you" is more than its opponent, and never true of you yourself)
		not_you = said.to_lower().ends_with(" than you")
		said = RegEx.create_from_string("(?i) than (?:each other player|you)$").sub(said, " than each opponent")
	if _m("\\b(?:you|your|yours|opponents?)\\b", said.trim_suffix(" than each opponent")) != null:
		return {}
	for way in [["^controls ", "control "], ["^has ", "have "], ["^is ", "are "], ["^didn't cast ", "haven't cast "], ["^doesn't ", "don't "], [" their ", " your "], [" they ", " you "]]:
		said = RegEx.create_from_string("(?i)" + str(way[0])).sub(said, str(way[1]))
	var cond := {}
	if _m("^had another land enter the battlefield under your control this turn$", said) != null:
		cond = {"amount": {"expr": "ENTERED_TURN", "among": {"type": "land"}, "who": "YOU"}, "n_min": 2}
	var none := _m("^haven't cast an? ([a-z]+) spell this turn$", said)
	if none != null and none.get_string(1).to_lower() in ["creature", "noncreature"]:
		cond = {"not": {"spells_kind_min": {"kind": none.get_string(1).to_lower(), "n": 1}}}
	if cond.is_empty():
		cond = OracleIr.new()._condition("you " + said)
	if cond.is_empty() or _of_this(cond):
		return {}
	var out := {"cond": cond}
	if not_you:
		out["not_you"] = true
	return out


## Conditions that ask about this ability, its trigger or its spell aren't about another player.
static func _of_this(v: Variant) -> bool:
	var js := JSON.stringify(v)
	for key in ["\"of_trigger\"", "\"of_moved\"", "\"was\"", "\"mark\"", "\"done\"", "\"as_player\"", "\"their_turn\"", "\"my_turn\"", "\"self_is\""]:
		if js.contains(key):
			return true
	return false


const MANA_LETTER := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G", "colorless": "C"}
const FOE_WORDS := [["\\battacking (?:that player|that opponent)(?: or a planeswalker they control)?$", "attacking"],
	["\\b(?:that player|that opponent|they) controls?\\b", "an opponent controls"], ["\\b(from|in|into) (?:that player's|that opponent's|their) (graveyard|hand|library)\\b", "$1 an opponent's $2"]]
const ONE_OF := [["each of those (creature|permanent|card|artifact|land)s", "that $1"], ["those (creature|permanent|card|artifact|land)s", "that $1"], ["each of them", "it"], ["them", "it"], ["they (gain|become|get)", "it $1s"],
	["they're", "it's"], ["the chosen (creature|permanent|card|artifact|land)s", "the chosen $1"]]


## "For each opponent, tap up to one target creature that player controls. Put a stun counter on each of those creatures.": with two players
## that's one target an opponent controls. "For each player, destroy up to one target creature that player controls": one of yours and one of
## theirs.
static func per_player(text: String) -> String:
	## "Each player loses half their life, then discards half the cards in their hand. Round up each time."
	var rounds := _m("^(.+)\\. Round (up|down) each time\\.?$", text)
	if rounds != null:
		text = RegEx.create_from_string("(?i)\\bhalf (?:the|your|their)\\b(?:(?!,| and (?:loses?|discards?|sacrifices?|draws?)\\b)[^.])+").sub(rounds.get_string(1), "$0, rounded " + rounds.get_string(2).to_lower(), true) + "."
	if _m("\\bfor each (?:opponent|other player|player), ", text) == null:
		return text
	var out: Array = []
	var single := false
	for raw in OracleIr.split_sentences(text):
		var s := str(raw).strip_edges().trim_suffix(".")
		if s == "":
			continue
		var m := _m("^(then |[^\"]*?, )?for each (opponent|other player|player), (.+)$", s)
		var body := m.get_string(3) if m != null else ""
		if m == null or body.contains("\""):
			if single:
				for w in ONE_OF:
					s = RegEx.create_from_string("(?i)\\b%s\\b" % str(w[0])).sub(s, str(w[1]), true)
				s = s.substr(0, 1).to_upper() + s.substr(1)
			out.append(s)
			continue
		if m.get_string(2).to_lower() == "player":
			var both := _m("^((?:[a-z'/+0-9-]+ )*?)((?:up to one (?:other )?target|another target|target) (?:[^,.]|, non)+?) that player controls((?: until .+| and .+)?)$", body)
			if both == null:
				return text
			body = "%s%s you control%s. %s%s an opponent controls%s" % [both.get_string(1), both.get_string(2), both.get_string(3),
				both.get_string(1).substr(0, 1).to_upper() + both.get_string(1).substr(1), both.get_string(2), both.get_string(3)]
		else:
			var now := body
			for w in FOE_WORDS:
				now = RegEx.create_from_string("(?i)" + str(w[0])).sub(now, str(w[1]), true)
			## ("... and that player gains life equal to its power": the one whose target it is)
			if _m("\\b(?:that (?:player|opponent)|they|their)\\b", now) != null and (now == body or _m("\\btarget\\b", now) == null):
				return text
			body = now
			single = true
		var before := m.get_string(1)
		out.append(before + body if before != "" else body.substr(0, 1).to_upper() + body.substr(1))
	return ". ".join(out) + "."


const THEIRS := [["\\b%s('s) (hand|graveyard|library|life total)\\b", "your $2"], ["\\b%s( controls?)\\b", "you control"], ["\\b%s( owns?)\\b", "you own"],
	["\\b%s( has| have)\\b", "you have"], ["\\b%s( lost this turn)\\b", "you've lost this turn"], ["\\b%s( gained this turn)\\b", "you've gained this turn"],
	["\\b%s( discarded this turn)\\b", "you've discarded this turn"], ["\\bdealt to %s( this turn)\\b", "dealt to you this turn"]]


## "the number of cards in that player's hand", "the number of creatures they control", "half their life total, rounded up", "the number of
## cards in target opponent's hand": the amount as it would be read for you, counted by that player (OF_SEAT).
static func of_seat(r: OracleIr, p: String) -> Variant:
	if _m("\\byou(?:r|'ve)?\\b", p) != null:
		return null
	var m := _m("\\b(its controller|another target player|target player|target opponent|that player|that opponent|the player)(?:'s (?:hand|graveyard|library|life total)| controls?| owns?| has| lost this turn| gained this turn| discarded this turn)\\b", p)
	if m == null:
		m = _m("\\bdealt to (target opponent|target player|that player|that opponent) this turn$", p)
	## ("the number of lands defending player controls", in an attack trigger)
	if m == null and str(r._event_on).contains("ATTACK") and _m("\\bdefending player(?:'s| controls?)\\b", p) != null:
		var theirs := RegEx.create_from_string("(?i)\\bdefending player controls?\\b").sub(p, "you control", true)
		theirs = RegEx.create_from_string("(?i)\\bdefending player's\\b").sub(theirs, "your", true)
		var dn: Variant = r._amount_phrase(theirs)
		if dn is Dictionary and not (dn as Dictionary).is_empty() and OracleIr.words_known(dn):
			return {"expr": "OF_SEAT", "who": "DEFENDER", "n": dn}
		return null
	if m == null:
		m = _m("\\b(their) (?:hand|graveyard|library|life total)\\b|\\b(they)(?: (?:control|own|have|lost this turn|gained this turn)\\b|'ve\\b)", p)
	if m == null:
		return null
	var who := (m.get_string(1) + (m.get_string(2) if m.get_group_count() > 1 else "")).to_lower()
	var yours := p
	for sw in THEIRS:
		var word := "their" if who == "their" else who
		var pat: String = str(sw[0]) % word
		if who == "their":
			pat = pat.replace("('s)", "()")
		yours = RegEx.create_from_string("(?i)" + pat).sub(yours, str(sw[1]), true)
	if who in ["their", "they"] or yours != p:
		yours = RegEx.create_from_string("(?i)\\bthey (control|own|have)\\b").sub(yours, "you $1", true)
		yours = RegEx.create_from_string("(?i)\\bthey've\\b").sub(yours, "you've", true)
		yours = RegEx.create_from_string("(?i)\\btheir (hand|graveyard|library|life total)\\b").sub(yours, "your $1", true)
	if yours == p or _m("\\b(?:their|they|that player|that opponent|the player|its controller|target)\\b", yours) != null:
		return null
	var t0 := r._targets.size()
	var n: Variant = r._amount_phrase(yours)
	if not n is Dictionary or (n as Dictionary).is_empty() or r._targets.size() != t0 or not OracleIr.words_known(n):
		return null
	var seat := ""
	if who.contains("target "):
		## (the same words read again - "you draw X cards and lose X life, where X is ... target player's graveyard" - are the same target)
		var known := int(r._amount_slots.get(p, -1))
		var t := known if known >= 0 and known < t0 and str((r._targets[known] as Dictionary).get("kind", "")) == "PLAYER" else r._target(who.trim_prefix("another "))
		seat = "TARGET_%d" % t if t >= 0 else ""
		r._amount_slots[p] = t
	elif who != "its controller":
		## ("deals damage to target player equal to the number of cards in that player's hand": the target isn't there yet)
		if _m("\\btarget (?:player|opponent)\\b", OracleIr._full_line) != null and not r._targets.any(func(d: Dictionary) -> bool: return str(d.get("kind", "")) == "PLAYER"):
			return null
		seat = _whose(r)
	if seat == "" and who in ["its controller", "their", "they"]:
		for i in range(r._targets.size() - 1, -1, -1):
			if str((r._targets[i] as Dictionary).get("kind", "")) == "PERMANENT":
				seat = "CONTROLLER_OF_TARGET_%d" % i
				break
	if seat == "":
		return null
	return {"expr": "OF_SEAT", "who": "TRIGGER_PLAYER" if seat == "EVENT_CONTROLLER" else seat, "n": n}


## "your starting life total", "the number of poison counters you have", "the lowest life total among all players"
static func plain(p: String) -> Variant:
	match p:
		"your starting life total", "their starting life total":
			return {"expr": "STARTING_LIFE"}
		"the number of poison counters you have":
			return {"expr": "POISON"}
		"the number of cards in your library":
			return {"expr": "LIBRARY"}
		"the lowest life total among all players", "the lowest life total among players":
			return {"expr": "HIGHEST_LIFE", "lowest": true, "opponents": false}
		"the highest life total among all players":
			return {"expr": "HIGHEST_LIFE", "opponents": false}
	return null


## "the difference between its power and toughness", and "the difference" after a condition that compares two numbers: "if you have fewer than
## seven cards in hand, draw cards equal to the difference", "if that creature has greater power than ~, ... equal to the difference".
static func difference(r: OracleIr, p: String) -> Variant:
	var m := _m("^the difference between (.+?)(?:'s)? (power|toughness) and (?:its |their )?(power|toughness)$", p)
	if m != null:
		var whose := m.get_string(1) if m.get_string(1) in ["its", "his", "her"] else m.get_string(1) + "'s"
		return _apart(r, "%s %s" % [whose, m.get_string(2)], "%s %s" % [whose, m.get_string(3)])
	if p != "the difference":
		return null
	var line := (OracleIr._full_line + " " + r._ability_text).to_lower()
	m = _m("\\bif you have fewer than (\\w+) cards in hand, ", line)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		var held: Variant = r._amount_phrase("the number of cards in your hand")
		return {"expr": "DIFF", "a": OracleIr._num(m.get_string(1)), "b": held} if held != null else null
	if r._spell_trigger and _m("\\bif the amount of mana spent to cast (?:it|that spell) was less than its mana value, ", line) != null:
		return {"expr": "MINUS", "of": [{"expr": "SPELL_MV"}, {"expr": "SPELL_MANA_SPENT"}]}
	m = _m("\\bif (?:target player|that player|they) (?:has|have) fewer than (\\w+) poison counters, ", line)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		var ill: Variant = r._amount_phrase("the number of poison counters that player has")
		return {"expr": "DIFF", "a": OracleIr._num(m.get_string(1)), "b": ill} if ill != null else null
	m = _m("\\bif (?:its controller|that player|they) (?:has|have) more than (\\w+) cards in hand, ", line)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		var too: Variant = of_seat(r, "the number of cards in " + ("its controller's" if line.contains("if its controller has") else "their") + " hand")
		return {"expr": "DIFF", "a": too, "b": OracleIr._num(m.get_string(1))} if too != null else null
	m = _m("\\bif (?:that player|they|target opponent|that opponent) (?:has|have) more cards in hand than you, ", line)
	if m != null:
		return _apart(r, "the number of cards in that player's hand", "the number of cards in your hand")
	m = _m("\\bif (?:that player|they|target opponent|that opponent) controls? (?:fewer|more) ([a-z]+) than you, ", line)
	if m != null:
		return _apart(r, "the number of %s that player controls" % m.get_string(1), "the number of %s you control" % m.get_string(1))
	m = _m("\\bif (?:it|that creature) (?:had|has) (?:greater (power|toughness) than ~|(power|toughness) greater than ~'s (?:power|toughness)), ", line)
	if m != null:
		var stat := m.get_string(1) + m.get_string(2)
		return _apart(r, "that creature's " + stat, "~'s " + stat)
	return null


static func _apart(r: OracleIr, a: String, b: String) -> Variant:
	var x: Variant = r._amount_phrase(a)
	## (one that died: its power as it last was, CR 608.2h)
	if x == null and r._event_on in ["DIES", "LEAVES", "DIES_OR_EXILED"] and a in ["that creature's power", "that creature's toughness"]:
		x = {"expr": "TRIGGER_" + a.get_slice(" ", 2).to_upper()}
	var y: Variant = r._amount_phrase(b)
	return {"expr": "DIFF", "a": x, "b": y} if x != null and y != null and x is Dictionary and y is Dictionary else null


# --- What it was ------------------------------------------------------------------------------------------

## "it was a Soldier", "that artifact had counters on it", "you controlled it", "it wasn't attacking" -> {q: query, neg, spell}. {} when unread.
static func was(r: OracleIr, text: String) -> Dictionary:
	var t := text.strip_edges()
	if _m("^you controlled (?:it|that (?:creature|permanent|land|artifact|enchantment|token))$", t) != null:
		return {"q": {"controller": "SOURCE_CONTROLLER"}, "neg": false, "spell": false}
	var m := _m("^(?:it|that (?:creature|permanent|spell|land|artifact|enchantment|token|card)) (was|wasn't|had|didn't have|had no) (.+)$", t)
	if m == null:
		return {}
	var verb := m.get_string(1).to_lower()
	var rest := m.get_string(2)
	var hurt := _m("^dealt damage this turn$", rest)
	if hurt != null and verb in ["was", "wasn't"]:
		return {"q": {"hurt_turn": true}, "neg": verb == "wasn't", "spell": false}
	if verb in ["was", "wasn't"]:
		var spell := rest.to_lower().ends_with(" spell")
		var noun := RegEx.create_from_string("(?i)^an? | spell$| card$").sub(rest, "", true)
		if _m("^[a-z' -]+$", noun) == null:
			return {}
		var q: Dictionary = {"token": true} if noun.to_lower() == "token" else r._general_query("target " + noun)
		if q.is_empty() or not OracleIr.words_known(q):
			return {}
		q.erase("permanent")
		return {"q": q, "neg": verb == "wasn't", "spell": spell}
	var many := _m("^(?:(one|two|three|four|five|six|seven) or more |an? )?(?:([a-z0-9+/-]+) )?counters? on it$", rest)
	if many != null and verb == "had":
		var n := maxi(1, OracleIr._num(many.get_string(1)))
		if n == 1:
			return {"q": {"has_counter": many.get_string(2)} if many.get_string(2) != "" else {"has_any_counter": true}, "neg": false, "spell": false}
		return {"q": {"counters_min": {"name": many.get_string(2), "n": n}}, "neg": false, "spell": false} if many.get_string(2) != "" else {}
	if rest.to_lower() in ["no counters on it", "counters on it"]:
		return {"q": {"has_any_counter": true}, "neg": true, "spell": false}
	if verb == "had no":
		return {}
	var sq := IfWords._said(r, "it has " + rest)
	if sq.is_empty():
		return {}
	return {"q": sq.get("NOT", sq), "neg": sq.has("NOT") != (verb == "didn't have"), "spell": false}


## The same of the one that died or left: "if it didn't die", "if he wasn't a Spirit", "if it didn't have decayed".
static func left(r: OracleIr, text: String) -> Dictionary:
	if r._is_spell or not str(r._event_on) in ["DIES", "LEAVES", "DIES_OR_EXILED"] or not r._targets.is_empty():
		return {}
	var over := _m("^it had (?:greater (power|toughness) than ~|(power|toughness) greater than ~'s (?:power|toughness))$", text)
	if over != null:
		return {"it_beats": [(over.get_string(1) + over.get_string(2)).to_lower()]} if r._event_on == "DIES" and not r._self_dies else {}
	var t := RegEx.create_from_string("(?i)^(?:he|she|~) ").sub(text, "it ")
	if t == "it didn't die":
		return {"not": {"left_to": "GRAVEYARD"}} if r._event_on == "LEAVES" else {}
	var what := was(r, t)
	if what.is_empty() or bool(what["spell"]) or str(what["q"]).contains("hurt_turn"):
		return {}
	return {"not": {"was": what["q"]}} if bool(what["neg"]) else {"was": what["q"]}


# --- Sentences --------------------------------------------------------------------------------------------

## "Put a point counter on ~. Then if it has ten or more point counters on it, ...": ~, whatever set this off.
## "Destroy target creature if it has mana value 2 or less.": any creature may be chosen (CR 608.2c).
static func sentence(r: OracleIr, s: String) -> bool:
	## "if that player controls a Plains, they gain 1 life"
	var they := _m("^they (gain|lose|draw|discard|return|sacrifice|create|mill|get|exile|reveal|untap|tap) (.+)$", s)
	if they != null and r._effects.is_empty() and r._targets.is_empty() and not r._is_spell and _m("\\bif that player ", OracleIr._full_line) != null:
		return r._clause("that player %ss %s" % [they.get_string(1).to_lower(), they.get_string(2)])
	## "If target opponent has more cards in hand than you, draw ...": that player is the target
	var aimed := _m("^if (target (?:opponent|player)) (has|controls|have|is|didn't) (.+?), (.+)$", s)
	if aimed != null:
		var slot := r._target(aimed.get_string(1))
		return slot >= 0 and r._clause("if that player %s %s, %s" % [aimed.get_string(2), aimed.get_string(3), aimed.get_string(4)])
	## "~ attacks that player this combat if able", "target creature attacks target opponent this turn if able"
	var sent := _m("^(~|(?:another |up to one )?(?:other )?target .+?) attacks (that player|you|target opponent|target player) (this turn|this combat) if able$", s)
	if sent != null:
		var goes := r._permanent_ref(sent.get_string(1))
		if goes.is_empty() and sent.get_string(1) != "~":
			var gt := r._target(sent.get_string(1))
			goes = {"target": gt} if gt >= 0 else {}
		if goes.is_empty():
			return false
		var foe := "CONTROLLER"
		if sent.get_string(2).to_lower().begins_with("target "):
			var ft := r._target(sent.get_string(2))
			if ft < 0:
				return false
			foe = "TARGET_%d" % ft
		elif sent.get_string(2).to_lower() == "that player":
			foe = _whose(r)
			if foe == "":
				return false
			foe = "TRIGGER_PLAYER" if foe == "EVENT_CONTROLLER" else foe
		goes.merge({"keywords": ["Must attack that player"], "seat_of": foe, "duration": "END_OF_TURN" if sent.get_string(3).to_lower() == "this turn" else "END_OF_COMBAT"})
		r._effects.append({"kind": "PUMP", "params": goes})
		return true
	var keeps := _m("^until end of turn, you don't lose unspent (?:(white|blue|black|red|green) )?mana as steps and phases end$", s)
	if keeps != null:
		r._effects.append({"kind": "KEEP_MANA", "params": {"color": MANA_LETTER.get(keeps.get_string(1).to_lower(), "ALL")}})
		return true
	if _m("^for each player, choose friend or foe$", s) != null:
		r._effects.append({"kind": "FRIEND_OR_FOE", "params": {}})
		return true
	## "sacrifice X non-God creatures", "return two artifacts you control to their owner's hand", "exile three permanents you control"
	## ("sacrifice a creature with the greatest power among creatures you control")
	var limited := r._mark_limits(s) if _m("^sacrifice an? .+ with the (?:greatest|highest) ", s) != null else s
	var away := _m("^(?:you )?(sacrifice|exile|return) (a|an|one|two|three|four|five|six|seven|x|\\d+) (.+?)( you control)?( to (?:its|their) owners?'s? hands?)?(?: of your choice)?$", limited)
	if away != null and (away.get_string(1).to_lower() == "return") == (away.get_string(5) != "") and (away.get_string(4) != "" or away.get_string(1).to_lower() == "sacrifice") \
			and (away.get_string(1).to_lower() == "sacrifice" or not away.get_string(2).to_lower() in ["a", "an", "one"]) \
			and (away.get_string(2).to_lower() != "x" or r._x_override != null) and _m("\\b(?:cards?|target|that|those|it|them|you|who|this)\\b", away.get_string(3)) == null:
		var things := r._event_subject(OracleIr.MoreWords.singular(away.get_string(3)), false)
		if things.is_empty() or (limited != s and not r._settle(things)):
			return false
		var ap := {"n": r._x_override if away.get_string(2).to_lower() == "x" else OracleIr._num(away.get_string(2)), "who": "CONTROLLER", "query": things}
		if away.get_string(1).to_lower() != "sacrifice":
			ap["to"] = "HAND" if away.get_string(5) != "" else "EXILE"
		r._effects.append({"kind": "SACRIFICE", "params": ap})
		return true
	## "Target player's life total becomes 10.", "each player's life total becomes the number of creatures they control"
	var sets := _m("^(your|(?:up to one )?target player's|target opponent's|that player's|each player's|each opponent's) life total becomes (?:equal to )?(.+)$", s)
	if sets != null:
		var whose := sets.get_string(1).to_lower().trim_suffix("'s")
		var seat := {"your": "CONTROLLER", "each player": "EACH_PLAYER", "each opponent": "EACH_OPPONENT"}.get(whose, "") as String
		if whose.contains("target "):
			var lt := r._target(whose)
			seat = "TARGET_%d" % lt if lt >= 0 else ""
		elif whose == "that player":
			seat = _whose(r)
			seat = "TRIGGER_PLAYER" if seat == "EVENT_CONTROLLER" else seat
		if seat == "":
			return false
		var said := sets.get_string(2)
		if said.is_valid_int():
			r._effects.append({"kind": "SET_LIFE", "params": {"n": int(said), "who": seat}})
			return true
		if seat.begins_with("EACH_") and _m("\\b(?:they control|their hand|their graveyard|their library)\\b", said) != null:
			var own: Variant = r._amount_phrase(said.replace("they control", "you control").replace("their ", "your "))
			if not own is Dictionary or not OracleIr.words_known(own):
				return false
			r._effects.append({"kind": "AS_PLAYERS", "params": {"who": seat, "link": "seat_%d" % (r._effects.size() + 1), "do": [{"kind": "SET_LIFE", "params": {"n": own, "as_seat": true}}]}})
			return true
		var to: Variant = r._amount_phrase(said)
		if not to is Dictionary or (to as Dictionary).is_empty() or not OracleIr.words_known(to):
			return false
		r._effects.append({"kind": "SET_LIFE", "params": {"n": to, "who": seat}})
		return true
	## "they get a number of poison counters equal to the difference"
	var sick := _m("^(that player|they|target player|target opponent|each opponent) gets? a number of poison counters equal to (.+)$", s)
	if sick != null:
		var ill := {"each opponent": "EACH_OPPONENT"}.get(sick.get_string(1).to_lower(), "") as String
		if sick.get_string(1).to_lower().begins_with("target"):
			var pt := r._target(sick.get_string(1))
			ill = "TARGET_%d" % pt if pt >= 0 else ""
		elif ill == "":
			ill = _whose(r)
			ill = "TRIGGER_PLAYER" if ill == "EVENT_CONTROLLER" else ill
		var many: Variant = r._amount_phrase(sick.get_string(2)) if ill != "" else null
		if not many is Dictionary or not OracleIr.words_known(many):
			return false
		r._effects.append({"kind": "POISON", "params": {"n": many, "who": ill}})
		return true
	## "You and that player each create three 1/1 white Spirit creature tokens with flying."
	var both := _m("^you and ((?:that|target|another target) (?:player|opponent)) each (create|sacrifice|draw|gain|lose|mill|discard) (.+)$", s)
	if both != null:
		if not r._clause("you %s %s" % [both.get_string(2), both.get_string(3)]):
			return false
		var them := both.get_string(1)
		if them.to_lower() == "another target player":
			var ot := r._add_target("PLAYER", {"opponent": true})
			if ot < 0:
				return false
			them = "that player"
		return r._clause("%s %ss %s" % [them, both.get_string(2), both.get_string(3)])
	## "exile target creature if it attacked or blocked this turn", "her controller loses 3 life"
	if _m("^(?:her|his) controller ", s) != null and not r._targets.is_empty():
		return r._clause("its" + s.substr(3))
	if _m("^(?:he|she)'s an? .+ in addition to (?:his|her) other types$", s) != null:
		return r._clause("it's" + s.substr(s.find("'") + 2).replace(" to his ", " to its ").replace(" to her ", " to its "))
	var m := _m("^(?:then )?if (?:it|he|she) has (.+? counters? on) (?:it|him|her), (.+)$", s)
	if m != null and not r._effects.is_empty() and r._targets.is_empty():
		## (the last thing counters were put on or taken off)
		for i in range(r._effects.size() - 1, -1, -1):
			var last: Dictionary = r._effects[i]
			if not str(last["kind"]) in ["PUT_COUNTER", "REMOVE_COUNTERS", "TAKE_COUNTERS"]:
				continue
			if not bool((last["params"] as Dictionary).get("self", false)):
				return false
			var body := RegEx.create_from_string("(?i)\\b(?:it|him|her)(?=$|[.,]| and )").sub(m.get_string(2), "~")
			var kind := _m("([a-z0-9+/-]+) counters? on$", m.get_string(1))
			body = RegEx.create_from_string("(?i)^remove (?:them all|all of them)\\b").sub(body, "remove all %s counters from ~" % kind.get_string(1))
			return r._clause("if ~ has %s it, %s" % [m.get_string(1), body])
		return false
	m = _m("^((?:destroy|exile|sacrifice|tap|return) (?:up to one )?(?:another )?target .+?) if ((?:it|that creature) .+)$", s)
	if m != null and not m.get_string(2).contains(" instead"):
		var t0 := r._targets.size()
		var e0 := r._effects.size()
		if not r._clause(m.get_string(1)) or r._targets.size() != t0 + 1 or r._effects.size() == e0:
			return false
		var q := IfWords._said(r, m.get_string(2).to_lower())
		if m.get_string(2).to_lower() in ["it attacked or blocked this turn", "that creature attacked or blocked this turn"]:
			q = {"fought_turn": true}
		if q.is_empty() or not OracleIr.words_known(q.get("NOT", q)):
			return false
		var gate := {"target": t0, "query": q.get("NOT", q), "memo": "if%d_%d" % [t0, absi(str(q).hash()) % 100000], "was": true}
		if q.has("NOT"):
			gate["negate"] = true
		for i in range(e0, r._effects.size()):
			((r._effects[i] as Dictionary)["params"] as Dictionary)["if_target_matches"] = gate.duplicate(true)
		return true
	return false


# --- Its counters -----------------------------------------------------------------------------------------

## "Put those counters on target creature you control", "put its counters on ~", "put that many +1/+1 counters on target creature": what was on
## the one that died or left.
static func counters(r: OracleIr, s: String) -> bool:
	if not r._event_on in ["DIES", "LEAVES", "DIES_OR_EXILED"] or r._is_spell:
		return false
	var m := _m("^put (?:its|~'s|those|his|her) counters on (~|that token|it|(?:up to one )?(?:other )?target .+)$", s)
	if m != null:
		var to := {"self": true}
		if m.get_string(1).to_lower() in ["that token", "it"]:
			to = r._it_ref()
			if not to.has("created"):
				return false
		elif m.get_string(1) != "~":
			var t := r._target(m.get_string(1))
			if t < 0:
				return false
			to = {"target": t}
		to["name"] = "ALL"
		r._effects.append({"kind": "MOVE_COUNTERS", "params": to})
		return true
	## ("if it had one or more +1/+1 counters on it, you may put that many +1/+1 counters on target creature")
	m = _m("^put (?:that many|that number of) (.+? counters on .+)$", s)
	var had := _m("\\bit had (?:one or more |an? )?(?:([a-z0-9+/-]+) )?counters? on it\\b", r._ability_text)
	if m == null or had == null or r._x_override != null:
		return false
	r._x_override = {"expr": "SELF_COUNTERS", "name": had.get_string(1) if had.get_string(1) != "" else "*", "gone": true}
	var read := r._clause("put x " + m.get_string(1))
	r._x_override = null
	return read
