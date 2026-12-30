extends RefCounted
## The first half of "Whenever <this happens>, ...": events told by engine/triggers/events.gd ("a player attacks you", "you put one or more
## counters on another creature", "you become the monarch") and the older events of TriggerManager said another way ("~ and at least two Zombies
## attack", "a creature you control leaves the battlefield without dying"). No class_name: preload it (EventWords).

const NUM := "one|two|three|four|five|six|seven|eight|nine|ten|\\d+"
const ORD := {"first": 1, "second": 2, "third": 3, "fourth": 4, "fifth": 5, "sixth": 6, "seventh": 7}
const PLAYERS := {"you": "YOU", "an opponent": "OPPONENT", "another player": "OPPONENT", "one or more opponents": "OPPONENT", "one of your opponents": "OPPONENT",
	"one or more of your opponents": "OPPONENT", "a player": "ANY", "one or more players": "ANY", "each player": "ANY", "enchanted player": "HOST", "enchanted opponent": "HOST",
	"the chosen player": "CHOSEN"}
const WHO := "you|an opponent|another player|one or more opponents|one of your opponents|one or more of your opponents|a player|one or more players|enchanted player|enchanted opponent|the chosen player"
## (only players can be attacked at this table)
const SAME := [["defending player", "a player"], [" in a turn", " each turn"], ["{e}{e}", "{e}"]]

static var _deep: int = 0


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _n(word: String) -> int:
	return OracleIr._num(word)


static func header(r: OracleIr, h: String) -> Dictionary:
	if _deep > 3:
		return {}
	_deep += 1
	var out := _header(r, h.strip_edges())
	_deep -= 1
	return out if OracleIr.words_known(out) else {}


static func _header(r: OracleIr, h: String) -> Dictionary:
	var s := h
	for pair in SAME:
		s = s.replacen(str(pair[0]), str(pair[1]))
	## "Whenever Rin and Seri enter or attack": a name of two takes the plural
	var many := _m("^~ (enter|attack|die|become|deal|block|leave)( .+)?$", s)
	if many != null and _m("^~ and ", s) == null:
		r._plural_self = true
		s = "~ %ss%s" % [many.get_string(1).to_lower(), RegEx.create_from_string("\\b(or) (attack|die|enter|leave)\\b").sub(many.get_string(2), "$1 $2s")]
	if s != h:
		var plain := r._header(s)
		if not plain.is_empty():
			return plain
	for way in [_when, _attack, _target, _counters, _moves, _combat, _acts, _casts, _plays, _players, _causes]:
		var got: Dictionary = (way as Callable).call(r, s)
		if not got.is_empty():
			return got
	return {}


## "... for the first time each turn", "... during combat": the rest is an event of its own.
static func _when(r: OracleIr, s: String) -> Dictionary:
	var m := _m("^(.+?) for the first time (each turn|during each of your turns)$", s)
	if m != null:
		var first := r._header(m.get_string(1))
		if first.is_empty():
			return {}
		if str(first["on"]).begins_with("EV_") or str(first["on"]) == "DISCARDED":
			first["first_each_turn"] = true
		else:
			first["once_per_turn"] = true
		if m.get_string(2).to_lower() == "each turn":
			return first
		return _only_if(first, {"my_turn": true})
	m = _m("^(.+?) during (combat|the declare attackers step|your main phase|each of your turns)$", s)
	if m != null:
		var inner := r._header(m.get_string(1))
		match m.get_string(2).to_lower():
			"combat":
				return _only_if(inner, {"step": "COMBAT"})
			"the declare attackers step":
				return _only_if(inner, {"step": "DECLARE_ATTACKERS"})
			"your main phase":
				return _only_if(inner, {"my_turn": true, "main_phase": true})
		return _only_if(inner, {"my_turn": true})
	return {}


static func _only_if(trig: Dictionary, cond: Dictionary) -> Dictionary:
	if trig.is_empty() or trig.has("condition"):
		return {}
	trig["condition"] = cond
	return trig


## What an event is about: {scope, filter, or_self, batch, min, exactly, all}, {} when it isn't understood.
static func subject(r: OracleIr, words: String) -> Dictionary:
	var w := words.strip_edges()
	var low := w.to_lower()
	if low in ["~", "this creature", "this permanent"]:
		return {"scope": "SELF"}
	if _m("^enchanted (?:creature|permanent|land|artifact|enchantment|planeswalker|swamp|island|forest|mountain|plains|vehicle)$", w) != null:
		return {"scope": "ENCHANTED"}
	if low in ["equipped creature", "fortified land"]:
		return {"scope": "EQUIPPED"}
	if low == "your commander":
		return {"scope": "ANY", "filter": {"commander": true, "own": true}}
	var m := _m("^~ (or an?(?:other)?|and/or one or more other) (.+)$", w)
	if m != null:
		var more := _things(r, m.get_string(2))
		if more.is_empty():
			return {}
		var both := {"scope": "ANY", "filter": more, "or_self": true}
		if m.get_string(1).to_lower().begins_with("and/or"):
			both["batch"] = true
		return both
	m = _m("^another (.+)$", w)
	if m != null:
		var others := _things(r, m.get_string(1))
		return {} if others.is_empty() else {"scope": "OTHER", "filter": others}
	m = _m("^all (.+)$", w)
	if m != null:
		var every := _things(r, m.get_string(1))
		return {} if every.is_empty() else {"scope": "ANY", "filter": every, "all": true, "batch": true}
	m = _m("^(?:(%s) or more|at least (%s)|exactly (%s)) (other )?(.+)$" % [NUM, NUM, NUM], w)
	if m != null:
		var some := _things(r, m.get_string(5))
		if some.is_empty():
			return {}
		var out := {"scope": "OTHER" if m.get_string(4) != "" else "ANY", "filter": some, "batch": true}
		var n := _n(m.get_string(1) + m.get_string(2) + m.get_string(3))
		if m.get_string(3) != "":
			out["exactly"] = n
		elif n > 1:
			out["min"] = n
		return out
	m = _m("^an? (.+)$", w)
	if m != null:
		var one := _things(r, m.get_string(1))
		return {} if one.is_empty() else {"scope": "ANY", "filter": one}
	return {}


const TAILS := {
	" that attacked you this turn": {"attacked_seat": "YOU"}, " you neither own nor control": {"controller": "OPPONENT", "own": false},
	" whose controller has eight or more cards in their graveyard": {"seat_yard_min": 8},
	" with a sticker on it": {"stickered": "true"}, " with a name sticker on it": {"stickered": "NAME"}, " with an art sticker on it": {"stickered": "ART"},
	" with an ability sticker on it": {"stickered": "ABILITY"}, " with a power and toughness sticker on it": {"stickered": "PT"},
	" that entered since your last turn ended": {"entered_since_yours": true},
	" that crewed it this turn": {"rode": "crewed"}, " that crewed ~ this turn": {"rode": "crewed"}, " that saddled it this turn": {"rode": "saddled"}, " that saddled ~ this turn": {"rode": "saddled"},
	" you both own and control": {"controller": "SOURCE_CONTROLLER", "owner": "SOURCE_CONTROLLER"}, " with enchant creature": {"enchant": "creature"},
	" that's one or more colors": {"colored": true}, " that are one or more colors": {"colored": true},
	" that isn't all colors": {"none": [{"colors_all": ["W", "U", "B", "R", "G"]}]}, " that aren't all colors": {"none": [{"colors_all": ["W", "U", "B", "R", "G"]}]},
	" that isn't legendary": {"nonlegendary": true}, " that aren't legendary": {"nonlegendary": true},
	" that were dealt damage this turn": {"hurt_turn": true}, " that was dealt damage this turn": {"hurt_turn": true},
	" that dealt damage this turn": {"marked_turn": "dealt_turn"}, " that dealt combat damage to a player this turn": {"marked_turn": "hit_player_turn"},
	" that blocked this turn": {"marked_turn": "blocked_turn"},
	" attacking your opponents and/or planeswalkers they control": {"attacking": true, "attacks": "OPPONENT", "walkers": true},
	" attacking you or a planeswalker you control": {"attacking": true, "attacks": "YOU", "walkers": true},
	" attacking you and/or planeswalkers you control": {"attacking": true, "attacks": "YOU", "walkers": true},
	" attacking your opponents": {"attacking": true, "attacks": "OPPONENT"}, " attacking enchanted player": {"attacking": true, "attacks": "ENCHANTED"},
	" attacking the last chosen player": {"attacking": true, "attacks": "CHOSEN"}, " attacking the chosen player": {"attacking": true, "attacks": "CHOSEN"},
	" with no counters on them": {"none": [{"has_any_counter": true}]}, " with no counters on it": {"none": [{"has_any_counter": true}]},
	" that share a color with equipped creature": {"hue_of": "HOST"}, " that share a color with enchanted creature": {"hue_of": "HOST"},
	" you own or control": {"any": [{"owner": "SOURCE_CONTROLLER"}, {"controller": "SOURCE_CONTROLLER"}]},
	" with a mana ability": {"mana_ability": true}, " with a morph ability": {"morphs": true},
	" that's enchanted or equipped": {"any": [{"enchanted": true}, {"equipped": true}]}, " that are enchanted or equipped": {"any": [{"enchanted": true}, {"equipped": true}]},
	" with mana value of the chosen quality": {"mv_parity": "$chosen"}, " without mana value of the chosen quality": {"mv_parity": "$other"},
	" with mana value equal to the chosen number": {"chosen_number": ["mv"]},
	" with mana value, power, or toughness equal to the chosen number": {"chosen_number": ["mv", "power", "toughness"]},
	" that isn't enchanted": {"none": [{"enchanted": true}]}, " that aren't enchanted": {"none": [{"enchanted": true}]},
	" with an odd mana value": {"mv_odd": true}, " with an even mana value": {"mv_odd": false},
	" with an odd power": {"power_odd": true}, " with an even power": {"power_odd": false},
	" that's enchanted": {"enchanted": true}, " that are enchanted": {"enchanted": true}, " that's equipped": {"equipped": true},
	" that entered this turn": {"entered_this_turn": true}, " that was turned face up this turn": {"turned_up_this_turn": true},
	" other than ~": {"other": true}, " enchanted player controls": {"controller": "ENCHANTED_PLAYER"}, " enchanted opponent controls": {"controller": "ENCHANTED_PLAYER"},
	" owned by another player": {"own": false}, " an opponent owns": {"own": false}, " you don't own": {"own": false},
	" with counters on them": {"has_any_counter": true}, " with counters on it": {"has_any_counter": true}, " with a counter on it": {"has_any_counter": true},
	" with one or more counters on it": {"has_any_counter": true}, " with one or more counters on them": {"has_any_counter": true},
	" that are enchanted by an aura you control": {"has_attached": {"subtype": "Aura", "controller": "SOURCE_CONTROLLER"}},
	" that's enchanted by an aura you control": {"has_attached": {"subtype": "Aura", "controller": "SOURCE_CONTROLLER"}},
	" with power equal to its toughness": {"pt_rel": "EQUAL"}, " with toughness greater than its power": {"pt_rel": "TOUGHER"},
	" that's attacking alone": {"attacking": true, "alone": true},
	" whose power and toughness aren't equal": {"pt_rel": "UNEQUAL"}, " that you've put one or more +1/+1 counters on this turn": {"laid_turn": "+1/+1"},
	" with power greater than its base power": {"pt_rel": "GROWN"}, " each with power greater than its base power": {"pt_rel": "GROWN"},
	" of the chosen color": {"color": "$chosen"}, " of the chosen type": {"subtype": "$chosen"}, " with the chosen name": {"name": "$chosen"}, " that's face up": {"face_up": true}}
const HEADS := {"double-faced ": {"two_faced": true}, "stickered ": {"stickered": "true"}, "renowned ": {"has_counter": "renowned"}, "saddled ": {"saddled": true}, "suspected ": {"suspected": true}, "goaded ": {"goaded": true},
	"enchanted ": {"enchanted": true}, "equipped ": {"equipped": true}, "non-~ ": {"other": true}, "face-up ": {"face_up": true},
	"nonsnow ": {"none": [{"snow": true}]}, "noncommander ": {"none": [{"commander": true}]},
	"non-outlaw ": {"none": [{"subtype_any": ["Assassin", "Mercenary", "Pirate", "Rogue", "Warlock"]}]}}


## The query for "<kind of permanent> <whose> <like this>", {} when a word of it isn't understood.
static func _things(r: OracleIr, words: String) -> Dictionary:
	var w := words.strip_edges()
	var q := r._event_subject(w, false)
	if not q.is_empty() and OracleIr.words_known(q):
		return q
	var low := w.to_lower()
	for tail in TAILS:
		if low.ends_with(str(tail)) and w.length() > str(tail).length():
			return _with(_things(r, w.substr(0, w.length() - str(tail).length())), (TAILS[tail] as Dictionary).duplicate(true))
	for head in HEADS:
		if low.begins_with(str(head)):
			return _with(_things(r, w.substr(str(head).length())), (HEADS[head] as Dictionary).duplicate(true))
	var without := _m("^(.+?) without an? ([a-z]+|[+-]\\d/[+-]\\d) counter on (?:it|them)$", low)
	if without != null:
		return _with(_things(r, without.get_string(1)), {"none": [{"has_counter": without.get_string(2)}]})
	## "creatures you control that share a creature type with it" (Mana Echoes): `kin_of`, whose types (AbilityExecutor._kin)
	var kin := _m("^(.+?) that (don't share|doesn't share|shares?) a creature type with (~|enchanted creature|equipped creature|the sacrificed creature|it|that creature)$", low)
	if kin != null:
		var of := ""
		match kin.get_string(3):
			"~":
				of = "SELF"
			"enchanted creature", "equipped creature":
				of = "HOST"
			"the sacrificed creature":
				of = "SACRIFICED"
			_:
				of = "EVENT" if r._other_it and not r._self_it and not r._event_group else ""
		if of == "":
			return {}
		return _with(_things(r, kin.get_string(1)), {"kin_of": of} if kin.get_string(2).begins_with("share") else {"not_kin_of": of})
	var m := _m("^(.+?) (?:with|that ha(?:s|ve)) ([a-z' ]+?(?:(?:, |,? or |,? and/or )[a-z' ]+?)*)$", w)
	if m != null:
		var any: Array = []
		for part in RegEx.create_from_string(", and/or |, or | and/or | or |, ").sub(m.get_string(2).to_lower(), "|", true).split("|", false):
			var info := KeywordDb.lookup(str(part))
			if info.is_empty() or str(info.get("name", "")) != str(part):
				return {}
			any.append({"keyword": str(part).substr(0, 1).to_upper() + str(part).substr(1)})
		return _with(_things(r, m.get_string(1)), any[0] if any.size() == 1 else {"any": any})
	return {}


static func _with(q: Dictionary, more: Dictionary) -> Dictionary:
	if q.is_empty():
		return {}
	for k in more:
		if q.has(k):
			return {}
		q[k] = (more[k] as Array).duplicate(true) if more[k] is Array else ((more[k] as Dictionary).duplicate(true) if more[k] is Dictionary else more[k])
	return q


const _EACH := ["scope", "filter", "or_self", "batch", "min", "exactly", "all", "or_you"]


static func _trig(on: String, subj: Dictionary, more: Dictionary = {}) -> Dictionary:
	if subj.is_empty():
		return {}
	var out := {"on": on}
	out.merge(subj)
	out.merge(more, true)
	return out


## "the player with the most life or tied for most life" / "the monarch" / "a player who controls eight or more lands"
static func _which_player(r: OracleIr, words: String) -> Dictionary:
	match words.to_lower():
		"the player with the most life or tied for most life", "a player with the most life or tied for most life":
			return {"most_life": true}
		"the monarch":
			return {"monarch": true}
		"the player who has the initiative":
			return {"initiative": true}
		"a player who has more life than you", "a player with more life than you":
			return {"more_life": true}
	var m := _m("^a player who controls (?:(%s) or more|more) (.+?)( than you)?$" % NUM, words)
	if m != null and (m.get_string(1) == "") == (m.get_string(3) != ""):
		var q := _things(r, m.get_string(2))
		if q.is_empty():
			return {}
		return {"controls": q, "than_you": true} if m.get_string(1) == "" else {"controls": q, "min": _n(m.get_string(1))}
	return {}


static func _attack(r: OracleIr, s: String) -> Dictionary:
	if not s.to_lower().contains("attack"):
		return {}
	## who attacks whom, with what
	var m := _m("^(%s) attacks?(?: (you|a player|enchanted player|enchanted opponent|one of your opponents|one or more of your opponents|another one of your opponents|the player who has the initiative))?(?: with (.+))?$" % WHO, s)
	if m != null:
		var out := {"on": "EV_ATTACK", "who": PLAYERS[m.get_string(1).to_lower()], "scope": "ANY", "batch": true}
		var whom := m.get_string(2).to_lower().replace("another one", "one")
		if whom == "the player who has the initiative":
			out["at_is"] = {"initiative": true}
		elif whom != "":
			out["at"] = PLAYERS[whom]
		if str(out["who"]) == "YOU":
			## ("that player" is the one who is attacked)
			out["about"] = "AT"
		var with := m.get_string(3)
		if with == "":
			return out if whom != "" or m.get_string(1).to_lower() != "you" else {}
		var total := _m("^creatures with total power (\\d+) or greater$", with)
		if total != null:
			out["filter"] = {"type": "creature"}
			out["power_min"] = int(total.get_string(1))
			return out
		var subj := {"scope": "ANY", "filter": {"commander": true, "own": true}} if with.to_lower() == "your commander" else subject(r, with)
		if subj.is_empty() or subj.has("or_self") or not str(subj["scope"]) in ["ANY", "OTHER"]:
			return {}
		out.merge(subj, true)
		return out
	## battalion and its kin
	m = _m("^(~|equipped creature) and (?:at least (%s) (?:other )?|another )(.+?) attack$" % NUM, s)
	if m == null:
		m = _m("^you attack with (~) and (?:at least (%s) (?:other )?|another )(.+)$" % NUM, s)
	if m != null:
		var also := _things(r, m.get_string(3))
		if also.is_empty() or m.get_string(3).contains(" different "):
			return {}
		var pack := {"on": "ATTACKS", "others_min": maxi(1, _n(m.get_string(2))) if m.get_string(2) != "" else 1, "others_filter": also}
		if m.get_string(1) != "~":
			pack["scope"] = "EQUIPPED"
		return pack
	## "~ attacks the player with the most life or tied for most life"
	m = _m("^(.+?) attacks? (the .+|a player who .+|a player with .+)$", s)
	if m != null:
		var which := _which_player(r, m.get_string(2))
		if which.is_empty():
			return {}
		return _trig("EV_ATTACK", subject(r, m.get_string(1)), {"at_is": which, "about": "AT"})
	m = _m("^(.+?) attacks?( you| enchanted player| enchanted opponent| one of your opponents| a player| one or more players)?( alone)?$", s)
	if m != null:
		var subj2 := subject(r, m.get_string(1))
		if subj2.is_empty():
			return {}
		var at := m.get_string(2).strip_edges().to_lower()
		if m.get_string(3) != "":
			return _trig("SELF_ATTACKS_ALONE", subj2, {"at_type": "PLAYER"} if at != "" else {}) if not subj2.has("batch") and at in ["", "a player"] else {}
		var ev := _trig("EV_ATTACK", subj2)
		if at != "":
			ev["at"] = PLAYERS[at]
		return ev
	return {}


## "~ becomes the target of an Aura spell", "you or a permanent you control becomes the target of a spell or ability an opponent controls"
static func _target(r: OracleIr, s: String) -> Dictionary:
	var m := _m("^(.+?) becomes? the target of (?:an? )(.+?)( you control| an opponent controls)?( that targets only it)?$", s)
	if m == null:
		return {}
	var out := {"on": "EV_TARGET"}
	var who := m.get_string(1)
	var you := _m("^you(?:(?: or| and/or) (.+))?$", who)
	if you != null:
		out["or_you"] = true
		if you.get_string(1) != "":
			var with_you := subject(r, RegEx.create_from_string("(?i)^at least one ").sub(you.get_string(1), "one or more "))
			if with_you.is_empty():
				return {}
			out.merge(with_you)
			if who.to_lower().contains("and/or"):
				out["batch"] = true
	else:
		var subj := subject(r, who)
		if subj.is_empty():
			return {}
		out.merge(subj)
	match m.get_string(2).to_lower():
		"spell or ability":
			pass
		"spell":
			out["is"] = {"spell": true}
		"ability":
			out["is"] = {"spell": false}
		"activated ability":
			out["is"] = {"activated": true}
		"instant or sorcery spell":
			out["is"] = {"spell": true}
			out["vs_filter"] = {"type_any": ["instant", "sorcery"]}
		"aura spell":
			out["is"] = {"spell": true}
			out["vs_filter"] = {"subtype": "Aura"}
		_:
			return {}
	match m.get_string(3).strip_edges().to_lower():
		"you control":
			out["who"] = "YOU"
		"an opponent controls":
			out["who"] = "OPPONENT"
	if m.get_string(4) != "":
		(out.get_or_add("is", {}) as Dictionary)["alone"] = true
	return out


static func _counters(r: OracleIr, s: String) -> Dictionary:
	if not s.to_lower().contains(" counter"):
		return {}
	var out := {"on": "EV_COUNTERS"}
	var m := _m("^(you|an opponent|a player) puts? (?:an?|one or more) (?:([+-]\\d/[+-]\\d|[a-z]+(?: strike)?) )?counters? on (.+)$", s)
	var name := ""
	var what := ""
	if m != null:
		out["who"] = PLAYERS[m.get_string(1).to_lower()]
		name = m.get_string(2)
		what = m.get_string(3)
	else:
		m = _m("^(?:an?|one or more) (?:([+-]\\d/[+-]\\d|[a-z]+(?: strike)?) )?counters? (?:is|are) put on (.+)$", s)
		if m == null:
			return {}
		name = m.get_string(1)
		what = m.get_string(2)
	if name != "":
		out["name"] = name.to_lower()
	if _m("\\ban? (?:[^ ]+ )?counter (?:is put )?on\\b", s) != null:
		out["per_one"] = true
	what = what.replacen("they control", "an opponent controls") if m.get_string(1).to_lower() == "an opponent" else what
	var subj := subject(r, what)
	if subj.is_empty():
		## ("on planeswalkers you control")
		subj = subject(r, "one or more " + what)
	if subj.is_empty() or subj.has("exactly"):
		return {}
	out.merge(subj)
	return out


const PLACES := {"your graveyard": "GRAVEYARD", "a graveyard": "GRAVEYARD", "exile": "EXILE", "your hand": "HAND", "your library": "LIBRARY"}


## Entering and leaving said other ways.
static func _moves(r: OracleIr, s: String) -> Dictionary:
	var m := _m("^(.+?) leaves? the battlefield without dying$", s)
	if m != null:
		return _trig("LEAVES", subject(r, m.get_string(1)), {"not_gone_to": ["GRAVEYARD"]})
	m = _m("^(.+?) leaves? the battlefield$", s)
	if m != null:
		return _trig("LEAVES", subject(r, m.get_string(1)))
	m = _m("^(.+?) (?:is|are) (?:exiled|put into exile) from the battlefield$", s)
	if m != null:
		return _trig("LEAVES", subject(r, m.get_string(1)), {"gone_to": ["EXILE"]})
	m = _m("^(.+?) dies or is put into (exile|the command zone)(?: from the battlefield)?$", s)
	if m != null:
		var gone := subject(r, m.get_string(1))
		## (going to the command zone from a graveyard or exile is having died or been exiled)
		return _trig("LEAVES", gone, {"gone_to": ["GRAVEYARD", "EXILE" if m.get_string(2).to_lower() == "exile" else "COMMAND"]})
	m = _m("^(.+?) (?:is|are) (?:returned|put) (?:to|into) (your|its owner's|a player's|an opponent's|their owners')? ?hands?(?: from the battlefield)?$", s)
	if m != null and not m.get_string(1).to_lower().contains(" card"):
		var home := subject(r, m.get_string(1))
		var more := {"gone_to": ["HAND"]}
		if home.is_empty():
			return {}
		if m.get_string(2).to_lower() in ["your", "an opponent's"]:
			if (home.get("filter", {}) as Dictionary).has("own") or not home.has("filter"):
				return {}
			(home["filter"] as Dictionary)["own"] = m.get_string(2).to_lower() == "your"
		if m.get_string(2).to_lower().ends_with("'s") and m.get_string(2).to_lower() != "its owner's":
			more["about"] = "OWNER"
		return _trig("LEAVES", home, more)
	m = _m("^(.+?) (?:is|are) put into (a|an opponent's|your|a player's) graveyard(?: from the battlefield)?$", s)
	if m != null and not m.get_string(1).to_lower().contains(" card") and (s.to_lower().ends_with("battlefield") or _m("\\b(?:permanent|enchanted|you control|controls|creature|artifact|land)\\b", m.get_string(1)) != null):
		var dead := subject(r, m.get_string(1))
		if dead.is_empty():
			return {}
		if m.get_string(2).to_lower() in ["your", "an opponent's"]:
			if not dead.has("filter") or (dead["filter"] as Dictionary).has("own"):
				return {}
			(dead["filter"] as Dictionary)["own"] = m.get_string(2).to_lower() == "your"
		return _trig("DIES", dead, {"about": "OWNER"} if m.get_string(2).to_lower().ends_with("'s") else {})
	m = _m("^(.+?) enters?(?: the battlefield)? (tapped|untapped|attached to a creature|from .+?|under your control|under an opponent's control)$", s)
	if m != null:
		var how := m.get_string(2).to_lower()
		var came := subject(r, m.get_string(1))
		if came.is_empty():
			return {}
		if how in ["tapped", "untapped", "under your control", "under an opponent's control", "attached to a creature"]:
			var add: Dictionary = {"tapped": {"tapped": true}, "untapped": {"untapped": true}, "under your control": {"controller": "SOURCE_CONTROLLER"}, "under an opponent's control": {"controller": "OPPONENT"},
				"attached to a creature": {"attached_to": {"type": "creature"}}}[how]
			if str(came["scope"]) == "SELF":
				return {"on": "ENTERS_BATTLEFIELD", "condition": {"self_is": add}} if how == "attached to a creature" else {}
			if (came.get("filter", {}) as Dictionary).has("controller") and add.has("controller"):
				return {}
			came["filter"] = _with(came.get("filter", {"permanent": true}), add)
			return _trig("ENTERS_BATTLEFIELD", came) if not (came["filter"] as Dictionary).is_empty() else {}
		var from := how.trim_prefix("from ")
		var out := _trig("ENTERS_BATTLEFIELD", came)
		if from.begins_with("anywhere other than "):
			var nots: Array = []
			for z in from.trim_prefix("anywhere other than ").split(" or "):
				var place := str(z) if str(z).begins_with("your ") or str(z).begins_with("a ") or str(z) == "exile" else ("a " + str(z))
				if not PLACES.has(place):
					return {}
				nots.append(PLACES[place])
			out["not_entered_from"] = nots
			return out
		if not PLACES.has(from):
			return {}
		out["entered_from"] = PLACES[from]
		if from == "your graveyard" and str(out["scope"]) != "SELF":
			(out.get_or_add("filter", {}) as Dictionary)["own"] = true
		return out
	## (how the oldest cards say that something enters)
	m = _m("^(a player|an opponent|you) puts? (.+?) onto the battlefield$", s)
	if m != null:
		var put := subject(r, m.get_string(2))
		if put.is_empty() or not put.has("filter") or (put["filter"] as Dictionary).has("controller"):
			return {}
		if m.get_string(1).to_lower() != "a player":
			(put["filter"] as Dictionary)["controller"] = "SOURCE_CONTROLLER" if m.get_string(1).to_lower() == "you" else "OPPONENT"
		return _trig("ENTERS_BATTLEFIELD", put)
	return _cards(r, s)


## Cards moving: "a permanent card is put into your graveyard from your library", "a creature card leaves an opponent's graveyard"
static func _cards(r: OracleIr, s: String) -> Dictionary:
	var m := _m("^~ is put into your graveyard from your library$", s)
	if m != null:
		return {"on": "PUT_INTO_GRAVEYARD", "came_from": "LIBRARY"}
	m = _m("^(an?|another|one or more) (?:(.+?) )?cards? (?:is|are) put into (your|an opponent's|a|graveyards?) ?(?:graveyards?)? ?from (anywhere|your library|their library|a library|your hand|anywhere other than the battlefield|your hand or library)$", s)
	if m != null:
		var kinds: Variant = _kind(r, m.get_string(2))
		if not kinds is Dictionary:
			return {}
		var from := m.get_string(4).to_lower()
		var out := {"on": "CARD_TO_GRAVEYARD" if from.ends_with("the battlefield") else "CARD_TO_GY_ANY", "scope": "ANY"}
		if not (kinds as Dictionary).is_empty():
			out["filter"] = kinds
		match m.get_string(3).to_lower():
			"your":
				out["mine"] = true
			"an opponent's":
				out["theirs"] = true
		if from.ends_with("library") and not from.contains(" or "):
			out["from_zone"] = "LIBRARY"
		elif from == "your hand":
			out["from_zone"] = "HAND"
		elif from.contains(" or "):
			out["from_zones"] = ["HAND", "LIBRARY"]
		if m.get_string(1).to_lower() == "one or more":
			out["batch"] = true
		if m.get_string(1).to_lower() == "another":
			out["another"] = true
		return out
	m = _m("^(an?|one or more) (?:(.+?) )?cards? leaves? (your|an opponent's|a) graveyard$", s)
	if m != null:
		var left: Variant = _kind(r, m.get_string(2))
		if not left is Dictionary:
			return {}
		var lv := {"on": "LEAVES_GRAVEYARD", "scope": "ANY"}
		if not (left as Dictionary).is_empty():
			lv["filter"] = left
		if m.get_string(3).to_lower() != "a":
			lv["mine" if m.get_string(3).to_lower() == "your" else "theirs"] = true
		if m.get_string(1).to_lower() == "one or more":
			lv["batch"] = true
		return lv
	m = _m("^one or more cards are put into (exile|a library)(?: from (.+))?$", s)
	if m != null:
		var to := {"on": "EV_MOVED", "scope": "ANY", "batch": true, "to": "EXILE" if m.get_string(1).to_lower() == "exile" else "LIBRARY"}
		match m.get_string(2).to_lower():
			"", "anywhere":
				pass
			"your graveyard":
				to["from"] = ["GRAVEYARD"]
				to["filter"] = {"own": true}
			"your library and/or your graveyard":
				to["from"] = ["LIBRARY", "GRAVEYARD"]
				to["filter"] = {"own": true}
			"graveyards and/or the battlefield":
				to["from"] = ["GRAVEYARD", "BATTLEFIELD"]
			_:
				return {}
		return to
	return {}


static func _kind(r: OracleIr, words: String) -> Variant:
	var t := words.strip_edges().replacen(" and/or ", " or ")
	if t == "":
		return {}
	if t.to_lower() == "nontoken":
		return null
	var q: Variant = r._card_filter(t)
	return q if q is Dictionary and OracleIr.words_known(q) else null


## Blocking, damage, dying with something said about it
static func _combat(r: OracleIr, s: String) -> Dictionary:
	var m := _m("^(.+?) becomes? blocked$", s)
	if m != null:
		return _trig("BECOMES_BLOCKED", subject(r, m.get_string(1)))
	m = _m("^equipped creature becomes blocked by one or more (.+)$", s)
	if m != null:
		var by := _things(r, m.get_string(1))
		return {} if by.is_empty() else {"on": "BECOMES_BLOCKED", "scope": "EQUIPPED", "vs_filter": by}
	m = _m("^equipped creature blocks or becomes blocked by one or more creatures$", s)
	if m != null:
		return {"on": "BECOMES_BLOCKED", "scope": "EQUIPPED", "also_on": ["BLOCKS"]}
	m = _m("^(an?) (.+?) (blocks|becomes blocked by) an? (.+)$", s)
	if m != null:
		var left := _things(r, m.get_string(2))
		var right := _things(r, m.get_string(4))
		if left.is_empty() or right.is_empty():
			return {}
		return {"on": "BLOCKS" if m.get_string(3).to_lower() == "blocks" else "BLOCKED_BY", "scope": "ANY", "filter": left, "vs_filter": right}
	m = _m("^(.+?) blocks?$", s)
	if m != null:
		return _trig("BLOCKS", subject(r, m.get_string(1)))
	## "a creature dealt damage by equipped creature this turn dies"
	m = _m("^an? (.+?) dealt damage by (~|enchanted creature|equipped creature) this turn dies$", s)
	if m != null:
		var hurt := _things(r, m.get_string(1))
		if hurt.is_empty():
			return {}
		return {"on": "DIES", "scope": "ANY", "filter": hurt, "damaged_by_self" if m.get_string(2) == "~" else "damaged_by_host": true}
	m = _m("^(.+?) deals? combat damage to (a player|an opponent|one of your opponents|one or more players)$", s)
	if m != null:
		var subj := subject(r, m.get_string(1))
		if subj.is_empty() or subj.has("exactly") or subj.has("min"):
			return {}
		var hit := _trig("COMBAT_DAMAGE_TO_PLAYER", subj)
		if hit.has("batch"):
			hit.erase("batch")
			hit["once_per_damage"] = true
		if not m.get_string(2).to_lower() in ["a player", "one or more players"]:
			hit["to_opponent"] = true
		return hit
	if _m("^(?:you(?:'re| are) dealt combat damage|combat damage is dealt to you)$", s) != null:
		return {"on": "SOURCE_DAMAGE", "scope": "ANY", "from": {}, "to": {"player": "YOU"}, "combat": true, "together": "PLAYER", "about": "DEALER"}
	m = _m("^(~|equipped creature|enchanted creature) deals (combat )?damage to (an?|one or more) (.+)$", s)
	if m != null:
		var to := {"player": "OPPONENT", "object": {"type": "creature"}} if m.get_string(4).to_lower() == "creature or opponent" else {"object": _things(r, m.get_string(4))}
		if to.get("object") is Dictionary and (to["object"] as Dictionary).is_empty():
			return {}
		var on := {"on": "SOURCE_DAMAGE", "scope": "ANY", "from": {"self": true} if m.get_string(1) == "~" else {"host": true}, "to": to}
		if m.get_string(2) != "":
			on["combat"] = true
		if m.get_string(3).to_lower() == "one or more":
			on["together"] = "SOURCE"
		return on
	return {}


## [what is said, the event, extra keys]: things that happen to one permanent, beyond those of OracleIr._SUBJECT_EVENTS
const HAPPENS := [
	["fights?", "FIGHTS", {}],
	["becomes renowned", "RENOWNED", {}],
	["becomes crewed", "CREWED", {}],
	["crews a vehicle", "CREWS", {}],
	["saddles a mount or crews a vehicle", "SADDLES", {"also_on": ["CREWS"]}],
	["becomes saddled", "SADDLED", {}],
	["evolves", "EVOLVED", {}],
	["trains", "TRAINED", {}],
	["becomes plotted", "PLOTTED", {}],
	["phases? in", "PHASED_IN", {}],
	["phases? out", "PHASED_OUT", {}],
	["phases? out or leaves the battlefield", "PHASED_OUT", {"also_on": ["LEAVES"]}],
	["mutates", "MUTATES", {}],
	["transforms", "TRANSFORMED", {}],
	["exploits a creature", "EXPLOITS", {}],
	["explores a land card", "EXPLORED", {"vs_filter": {"type": "land"}}],
	["explores a nonland card", "EXPLORED", {"vs_filter": {"not_type": "land"}}],
	["becomes? tapped", "TAPPED", {}],
	["becomes? untapped", "UNTAPPED", {}],
	["dies?", "DIES", {}],
	["enters?", "ENTERS_BATTLEFIELD", {}],
]


static func _acts(r: OracleIr, s: String) -> Dictionary:
	for ev in HAPPENS:
		var m := _m("^(.+?) %s$" % str(ev[0]), s)
		if m == null:
			continue
		var subj := subject(r, m.get_string(1))
		if subj.is_empty():
			continue
		return _trig(str(ev[1]), subj, (ev[2] as Dictionary).duplicate(true))
	var m2 := _m("^(.+?) exploits a (.+)$", s)
	if m2 != null:
		var eaten := _things(r, m2.get_string(2))
		return {} if eaten.is_empty() else _trig("EXPLOITS", subject(r, m2.get_string(1)), {"vs_filter": eaten})
	m2 = _m("^(.+?) transforms into an? (.+)$", s)
	if m2 != null and m2.get_string(2) != "~":
		var now := _things(r, m2.get_string(2))
		var what := subject(r, m2.get_string(1))
		if now.is_empty() or not what.has("filter"):
			return {}
		(what["filter"] as Dictionary).merge(now, true)
		(what["filter"] as Dictionary).erase("permanent")
		return _trig("TRANSFORMED", what)
	m2 = _m("^you tap (an|one or more) untapped (.+)$", s)
	if m2 != null:
		var tapped := _things(r, m2.get_string(2))
		if tapped.is_empty():
			return {}
		var tap := {"on": "TAPPED", "scope": "ANY", "filter": tapped, "doer": "YOU"}
		if m2.get_string(1).to_lower() != "an":
			tap["batch"] = true
		return tap
	m2 = _m("^you turn (.+?) face up$", s)
	if m2 != null:
		return _trig("TURNED_FACE_UP", subject(r, m2.get_string(1)), {"doer": "YOU"})
	return {}


const DEEDS := {"investigate": "investigate", "collect evidence": "evidence", "forage": "forage", "discover": "discover", "clash": "clash", "solve a case": "case", "give a gift": "gift"}


## What players do and what happens to them
static func _players(r: OracleIr, s: String) -> Dictionary:
	var low := s.to_lower()
	var m := _m("^(%s) (.+)$" % WHO, s)
	if m == null:
		return {}
	var who: String = PLAYERS[m.get_string(1).to_lower()]
	var what := m.get_string(2).to_lower()
	if who == "YOU" and DEEDS.has(what):
		return {"on": "EV_DID", "who": who, "is": {DEEDS[what]: true}}
	match what:
		"gains life", "gain life":
			return {"on": "EV_LIFE_GAINED", "who": who}
		"loses life", "lose life":
			return {"on": "EV_LIFE_LOST", "who": who}
		"gains or loses life", "gain or lose life":
			return {"on": "EV_LIFE_GAINED", "also_on": ["EV_LIFE_LOST"], "who": who}
		"each lose exactly 1 life":
			return {"on": "EV_LIFE_LOST", "who": who, "n_is": 1}
		"pay life":
			return {"on": "EV_PAID_LIFE", "who": who}
		"loses the game":
			return {"on": "EV_LOST", "who": who}
		"becomes the monarch", "become the monarch":
			return {"on": "EV_MONARCH", "who": who}
		"wins a coin flip", "win a coin flip":
			return {"on": "EV_COIN", "who": who, "is": {"won": true}}
		"loses a coin flip", "lose a coin flip":
			return {"on": "EV_COIN", "who": who, "is": {"won": false}}
		"complete a dungeon", "completes a dungeon":
			return {"on": "EV_DUNGEON", "who": who}
		"searches their library", "search your library":
			return {"on": "EV_SEARCH", "who": who, "own_library": true}
		"shuffles their library", "shuffle your library":
			return {"on": "EV_SHUFFLE", "who": who}
		"copy a spell":
			return {"on": "EV_COPIED", "who": who}
		"copy an instant spell":
			return {"on": "EV_COPIED", "who": who, "scope": "ANY", "filter": {"type": "instant"}}
		"clash and win":
			return {"on": "EV_DID", "who": who, "is": {"clash": true, "won": true}}
		"roll a die":
			return {"on": "EV_DIE", "who": who}
		"face a dilemma":
			return {"on": "EV_DILEMMA", "who": who}
		"roll a die's highest natural result":
			return {"on": "EV_DIE", "who": who, "is": {"highest": true}}
		"manifest dread":
			return {"on": "MANIFEST_DREAD", "scope": "YOU"} if who == "YOU" else {}
		"commits a crime":
			return {}
	if _m("^get one or more (?:\\{e\\} ?)+$", what) != null and who == "YOU":
		return {"on": "EV_ENERGY", "who": who}
	## (CR 706.2: a natural 20 is what the die itself shows, before anything is added)
	var n := _m("^roll a natural (\\d+)$", what)
	if n != null:
		return {"on": "EV_DIE", "who": who, "is": {"natural_%s" % n.get_string(1): true}}
	n = _m("^roll an? (\\d+)(?: or (higher|\\d+))?$", what)
	if n != null:
		if n.get_string(2) == "higher":
			return {"on": "EV_DIE", "who": who, "n_min": int(n.get_string(1))}
		if n.get_string(2) != "":
			return {"on": "EV_DIE", "who": who, "n_of": [int(n.get_string(1)), int(n.get_string(2))]}
		return {"on": "EV_DIE", "who": who, "n_is": int(n.get_string(1))}
	n = _m("^roll your (first|second|third) die each turn$", what)
	if n != null:
		return {"on": "EV_DIE", "who": who, "nth": [ORD[n.get_string(1)]]}
	n = _m("^draws? (?:your|their) (first|second|third|fourth|fifth)(?: or (second|third))? card (each turn|during (?:their|each of their) turns?|during each of (?:your|their) draw steps)$", what)
	if n != null:
		var draw := {"on": "DRAWS", "who": who}
		if n.get_string(3).contains("draw steps"):
			if n.get_string(1) != "first" or n.get_string(2) != "":
				return {}
			draw["in_draw_step"] = true
			return draw
		draw["nth"] = [ORD[n.get_string(1)]]
		if n.get_string(2) != "":
			(draw["nth"] as Array).append(ORD[n.get_string(2)])
		if n.get_string(3).begins_with("during"):
			draw["own_turn"] = true
		return draw
	if what in ["draws a card", "draw a card"]:
		return {"on": "DRAWS", "who": who}
	n = _m("^sacrifices? (~|one or more|an?) ?(?:or another )?(.*)$", what)
	if n != null and who != "HOST":
		var gone := _things(r, m.get_string(2).substr(n.get_start(2))) if n.get_string(2) != "" else {}
		var other := n.get_string(2).begins_with("other ")
		if n.get_string(2) == "" or gone.is_empty():
			return {}
		var sac := {"on": "SACRIFICED", "scope": "ANY", "filter": gone, "who": who}
		if n.get_string(1) == "~":
			if not what.contains(" or another "):
				return {}
			sac["or_self"] = true
		elif n.get_string(1) == "one or more":
			sac["batch"] = true
		if other:
			gone["other"] = true
			sac["another"] = true
		return sac
	if low == "you discard ~":
		return {"on": "DISCARDED_SELF"}
	n = _m("^discards? (one or more|an?|another) (?:(.+?) )?cards?$", what)
	if n != null:
		var kinds: Variant = _kind(r, n.get_string(2))
		if not kinds is Dictionary:
			return {}
		var dis := {"on": "DISCARDED", "who": who}
		if not (kinds as Dictionary).is_empty():
			dis["filter"] = kinds
		if n.get_string(1) == "one or more":
			dis["batch"] = true
		return dis
	return {}


static func _causes(_r: OracleIr, s: String) -> Dictionary:
	var m := _m("^a spell or ability an opponent controls causes you to discard (~|a card|cards)$", s)
	if m != null:
		if m.get_string(1) == "~":
			return {"on": "DISCARDED_SELF", "by_opponent": true}
		return {"on": "DISCARDED", "who": "YOU", "by_opponent": true} if m.get_string(1).to_lower() == "a card" else {"on": "DISCARDED", "who": "YOU", "by_opponent": true, "batch": true}
	if _m("^a spell or ability causes (?:a player|its controller) to shuffle their library$", s) != null:
		return {"on": "EV_SHUFFLE", "who": "ANY", "is": {"caused": true}} if s.to_lower().contains("a player") else {"on": "EV_SHUFFLE", "who": "ANY", "is": {"own": true}}
	if _m("^a spell or ability you control counters a spell$", s) != null:
		return {"on": "EV_COUNTERED", "who": "YOU"}
	if _m("^a spell you've cast is countered$", s) != null:
		return {"on": "EV_COUNTERED", "at": "YOU"}
	return {}


const SPELL_TAILS := {
	" with an even mana value": {"mv_odd": false}, " with an odd mana value": {"mv_odd": true}, " that's one or more colors": {"colored": true},
	" that has an adventure": {"adventure": true}, " that has convoke": {"keyword": "Convoke"}, " that has flash": {"keyword": "Flash"}, " that has cascade": {"keyword": "Cascade"},
	" with convoke": {"keyword": "Convoke"}, " with cascade": {"keyword": "Cascade"}, " with flash": {"keyword": "Flash"}}


## Spells: "enchanted player casts a noncreature spell", "you cast your third spell each turn", "you cast a creature spell that has an Adventure"
static func _casts(r: OracleIr, s: String) -> Dictionary:
	var was := _m("^(an? .*spell) is cast(.*)$", s)
	if was != null:
		s = "a player casts %s%s" % [was.get_string(1), was.get_string(2)]
	var kicked := _m("^(%s) kicks? a spell$" % WHO, s)
	if kicked != null:
		s = "%s casts a kicked spell" % kicked.get_string(1)
	var m := _m("^(%s) casts? (?:(an?|another) |(?:your|their) (first|second|third|fourth|fifth) )?(.+?)( each turn| during their turn| during each of your turns)?$" % WHO, s)
	if m == null:
		return {}
	var who: String = PLAYERS[m.get_string(1).to_lower()]
	var d := m.get_string(4).to_lower()
	var turn := m.get_string(5).strip_edges().to_lower()
	var nth: int = ORD.get(m.get_string(3).to_lower(), 0)
	var f := {}
	var q := {}
	if d == "your commander" and who == "YOU" and nth == 0 and turn == "":
		return {"on": "SPELL_CAST", "filter": {"controller": "SOURCE_CONTROLLER", "query": {"commander": true, "own": true}}}
	if (m.get_string(2) == "") == (nth == 0) or (turn == "") != (nth == 0):
		if not (turn == "during their turn" and nth == 0) and not d.ends_with(" other than your first spell"):
			return {}
	if d.ends_with(" other than your first spell that turn"):
		d = d.trim_suffix(" other than your first spell that turn")
		f["nth_min"] = 2
	if d.ends_with(" other than your first spell") and turn == "each turn":
		d = d.trim_suffix(" other than your first spell")
		f["nth_min"] = 2
	if d.ends_with(" during your turn"):
		d = d.trim_suffix(" during your turn")
		f["when_turn"] = "YOURS"
	if d.ends_with(" with one or more targets"):
		d = d.trim_suffix(" with one or more targets")
		f["targets_any"] = true
	for tail in SPELL_TAILS:
		if d.ends_with(str(tail)):
			d = d.trim_suffix(str(tail))
			q.merge(SPELL_TAILS[tail])
	if d.begins_with("modal "):
		d = d.substr(6)
		q["modal"] = true
	var two := _m("^(.+) spell or an? (.+) spell$", d)
	if two != null:
		d = "%s or %s spell" % [two.get_string(1), two.get_string(2)]
	var mv := _m("^(.*spell) with mana value equal to (.+)$", d)
	if mv != null:
		var amount: Variant = r._count_expr(mv.get_string(2))
		if not amount is Dictionary:
			return {}
		d = mv.get_string(1)
		q["limits"] = {"mv_min": amount, "mv_max": (amount as Dictionary).duplicate(true)}
	if not d.contains("spell") or (f.is_empty() and q.is_empty() and nth == 0 and two == null and not who in ["HOST", "CHOSEN"]):
		return {}
	var caster: String = {"YOU": "you cast", "OPPONENT": "an opponent casts"}.get(who, "a player casts")
	var plain := {"on": "SPELL_CAST", "filter": {}} if d == "spell" else r._header("%s a %s" % [caster, d])
	if plain.is_empty() or str(plain.get("on", "")) != "SPELL_CAST" or plain.has("condition") or not plain.get("filter") is Dictionary:
		return {}
	var filter: Dictionary = (plain["filter"] as Dictionary).duplicate(true)
	if who != "ANY":
		filter["controller"] = {"YOU": "SOURCE_CONTROLLER"}.get(who, who)
	else:
		filter.erase("controller")
	for k in f:
		if filter.has(k):
			return {}
		filter[k] = f[k]
	if not q.is_empty():
		var had: Dictionary = filter.get("query", {})
		for k2 in q:
			if had.has(k2):
				return {}
			had[k2] = q[k2]
		filter["query"] = had
	if nth > 0:
		if filter.has("nth") or filter.has("nth_match") or filter.has("aim") or filter.has("targets_query"):
			return {}
		filter["nth" if not (filter.get("types", []) as Array).is_empty() or not filter.has("query") else "nth_match"] = nth
	if turn == "during their turn":
		filter["when_turn"] = "CASTER"
	elif turn == "during each of your turns":
		filter["when_turn"] = "YOURS"
	return {"on": "SPELL_CAST", "filter": filter}


## Lands and cards played: "you play a land from exile", "an opponent plays a nonbasic land"
static func _plays(r: OracleIr, s: String) -> Dictionary:
	var m := _m("^(%s) plays? (an?|another) (.+?)( from exile)?$" % WHO, s)
	if m == null:
		return {}
	var out := {"on": "LAND_PLAYED", "scope": "ANY", "who": PLAYERS[m.get_string(1).to_lower()]}
	var q := _things(r, m.get_string(3))
	if q.is_empty() or q.has("controller"):
		return {}
	if str(q.get("type", "")) != "land" and not str(q.get("subtype", "")) in ["Plains", "Island", "Swamp", "Mountain", "Forest", "Desert", "Gate"] and not q.has("basic_land") and not q.has("not_basic_land"):
		return {}
	if q != {"type": "land"}:
		out["filter"] = q
	if m.get_string(2).to_lower() == "another":
		(out.get_or_add("filter", {"type": "land"}) as Dictionary)["other"] = true
	if m.get_string(4) != "":
		out["from"] = "EXILE"
	return out


# --- What the event was about, in the sentences after it -----------------------------------------------------

static var _busy: int = 0
const CARDS := ["DIES", "LEAVES", "SACRIFICED", "CARD_TO_GRAVEYARD", "CARD_TO_GY_ANY", "PUT_INTO_GRAVEYARD", "DISCARDED", "DISCARDED_SELF", "DIES_OR_EXILED"]


## Before the text after the event is read: words that only make sense with this event, said the way the readers know them.
static func body(trig: Dictionary, text: String) -> String:
	var on := str(trig.get("on", ""))
	if bool(trig.get("plural", false)):
		trig.erase("plural")
		text = _sub("\\b(them|they)\\b", text, "it")
	match on:
		"EV_ATTACK", "OPP_ATTACKS":
			if str(trig.get("who", "ANY")) != "YOU":
				text = _sub("\\b(?:that|the) attacking player\\b", text, "that player")
		"SOURCE_DAMAGE":
			if str(trig.get("about", "")) == "DEALER":
				text = _sub("\\b(?:that|the) attacking player\\b", text, "that player")
		"BLOCKS", "BLOCKED_BY":
			if str(trig.get("scope", "SELF")) == "ANY":
				text = _sub("\\bthe blocking creature\\b", text, "that creature")
			elif str(trig.get("scope", "SELF")) != "SELF" and not trig.has("about") and _m("\\bthat creature\\b", text) != null and _m("\\bit\\b", text) == null:
				trig["about"] = "PARTNER"
		"DIES":
			## (a dead creature can't get a counter: "a creature dealt damage by enchanted creature this turn dies, put a +1/+1 counter on that creature")
			if bool(trig.get("damaged_by_host", false)):
				text = _sub("(counters? on) that creature\\b", text, "$1 enchanted creature")
	return text


static func _sub(pattern: String, text: String, to: String) -> String:
	var out := RegEx.create_from_string("(?i)" + pattern).sub(text, to, true)
	return out.substr(0, 1).to_upper() + out.substr(1) if text != "" and text.substr(0, 1) != text.substr(0, 1).to_lower() else out


## "~ deals 1 damage to that creature", "those creatures gain menace until end of turn", "return that card to the battlefield under your control":
## read as if the one it's about had been a target, in a slot that the trigger fills in by itself (PICK_OBJECT `event`).
static func sentence(r: OracleIr, s: String) -> bool:
	if r._is_spell or r._no_event or _busy > 0 or str(r._event_on) == "":
		return false
	if str(r._event_on) == "EV_DID" and _m("^discover again for the same value$", s) != null:
		r._effects.append({"kind": "DISCOVER", "params": {"n": {"expr": "EVENT_AMOUNT"}}})
		return true
	_busy += 1
	var out := _those(r, s) or _other_one(r, s) or _that_one(r, s) or _that_card(r, s)
	_busy -= 1
	return out


static func _slot(r: OracleIr, creature: bool, how: Dictionary) -> int:
	r._targets.append({"kind": "PERMANENT", "query": {"type": "creature"} if creature else {"permanent": true}, "chosen": true, "optional": true})
	var p := {"slot": r._targets.size() - 1}
	p.merge(how)
	r._effects.append({"kind": "PICK_OBJECT", "params": p})
	return r._targets.size() - 1


static func _undo(r: OracleIr, t0: int, e0: int) -> bool:
	r._targets.resize(t0)
	r._effects.resize(e0)
	return false


## Reads `s` with the slot there; the new effects have to be about it.
static func _with_slot(r: OracleIr, s: String, creature: bool, how: Dictionary) -> bool:
	var t0 := r._targets.size()
	var e0 := r._effects.size()
	var slot := _slot(r, creature, how)
	if not r._clause(s):
		return _undo(r, t0, e0)
	var first := -1
	for i in range(e0 + 1, r._effects.size()):
		if str((r._effects[i] as Dictionary).get("kind", "")) == "NOTE_UNREAD":
			return _undo(r, t0, e0)
		if first < 0 and OracleIr._uses_target((r._effects[i] as Dictionary)["params"], slot):
			first = i
	if first < 0:
		return _undo(r, t0, e0)
	## ("remove all fuse counters from it and destroy it. That creature deals 4 damage to its controller.": known before it's gone)
	if str(how.get("event", "")) == "OBJECT":
		for i in e0:
			var before: Dictionary = r._effects[i]
			if str(before["kind"]) in ["DESTROY", "SACRIFICE", "MOVE_ZONE"] and bool((before["params"] as Dictionary).get("trigger_object", false)):
				r._effects.insert(i, r._effects.pop_at(e0))
				break
	## (asked just before it's needed: "You may sacrifice one of them": first whether, then which)
	if how.has("query") and first > e0 + 1:
		var pick: Dictionary = r._effects[e0]
		r._effects.remove_at(e0)
		var gate: Dictionary = (r._effects[first - 1] as Dictionary)["params"]
		for g in ["if_link", "if_not_link"]:
			if gate.has(g):
				(pick["params"] as Dictionary)[g] = gate[g]
		r._effects.insert(first - 1, pick)
	return true


static func _of_creatures(r: OracleIr) -> bool:
	var q := JSON.stringify(r._event_query)
	return q.contains("\"creature\"") or str(r._event_on) in ["EV_ATTACK", "ATTACKS", "OPP_ATTACKS", "BLOCKS", "BECOMES_BLOCKED", "BLOCKED_BY", "COMBAT_DAMAGE_TO_PLAYER", "ATTACKS_ALONE", "SELF_ATTACKS_ALONE"]


## Several at once: "those creatures get +4/+4 until end of turn", "put a +1/+1 counter on each of them", "you may return one of them to its owner's
## hand"
static func _those(r: OracleIr, s: String) -> bool:
	if not r._event_group or not r._targets.is_empty() or r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) in ["CREATE_TOKEN", "SHOW", "TAKE_CARDS", "GAIN_CONTROL", "SEARCH_LIBRARY", "RETURN_ALL_GY"]):
		return false
	var one := _m("\\b(up to )?one of (?:those [a-z]+|them)\\b", s)
	if one != null:
		var how := {"query": {"event": true}}
		if one.get_string(1) != "":
			how["optional"] = true
		return _with_slot(r, s.substr(0, one.get_start()) + "that creature" + s.substr(one.get_end()), _of_creatures(r), how)
	var t := s
	const MANY := "(?:those (?:creatures|permanents|tokens|artifacts|lands|vehicles|[A-Z][a-z]+s)|they|them)"
	if _m("\\b%s\\b" % MANY, t) == null or _m("\\btarget\\b", t) != null:
		return false
	t = _sub("\\beach of %s\\b" % MANY, t, "that creature")
	t = _sub("\\b(?:those (?:creatures|permanents|tokens|artifacts|lands|vehicles|[A-Z][a-z]+s)|they) each (gain|get)\\b", t, "that creature $1s")
	t = _sub("\\b(?:those (?:creatures|permanents|tokens|artifacts|lands|vehicles|[A-Z][a-z]+s)|they) (gain|get|phase|become|deal|lose)\\b", t, "that creature $1s")
	t = _sub("\\b(?:those (?:creatures|permanents|tokens|artifacts|lands|vehicles)) (can't|don't)\\b", t, "that creature $1").replace("creature don't", "creature doesn't")
	t = _sub("\\bthose (?:creatures|permanents|tokens|artifacts|lands|vehicles)\\b", t, "that creature")
	t = _sub("\\bthem\\b", t, "that creature")
	t = _sub("\\b(and|then) (gain|get)\\b", t, "$1 $2s")
	if t == s or _m("\\b(?:they|them|their|those)\\b", t) != null:
		return false
	var e0 := r._effects.size()
	var slot := r._targets.size()
	if not _with_slot(r, t, _of_creatures(r), {"event": "EACH"}):
		return false
	## (the ones after it in a row of targets would be taken for more of these)
	if r._targets.size() != slot + 1:
		return _undo(r, slot, e0)
	for i in range(e0 + 1, r._effects.size()):
		var p: Dictionary = (r._effects[i] as Dictionary)["params"]
		if OracleIr._uses_target(p, slot):
			p["each_target"] = slot
	return true


## The one the event was about.
static func _that_one(r: OracleIr, s: String) -> bool:
	if str(r._event_on) in CARDS or r._event_group or (str(r._event_on) in ["BLOCKS", "BLOCKED_BY", "EXPLOITS", "ATTACHED", "UNATTACHED"] and not r._event_partner):
		return false
	var ref := r._it_ref()
	if not (ref.has("trigger_object") or (r._host_event and ref.has("self") and r._targets.is_empty())):
		return false
	var that := _m("\\b(?:that (creature|permanent|artifact|enchantment|land|planeswalker|token|vehicle|aura|equipment)|the (creature|permanent)('s| deals| gets| gains))\\b", s)
	if that == null:
		if r._host_event or str(r._event_on) in ["DEALS_DAMAGE", "SOURCE_DAMAGE", "COMBAT_DAMAGE_TO_CREATURE"]:
			return false
		## ("it" is ~ when the text named ~ last)
		var it := _m("\\b(?:it|its|it's)\\b", s)
		if it == null or s.substr(0, it.get_start()).contains("~") or r._ability_text.substr(0, maxi(0, r._ability_text.find(s))).contains("~") or _m("\\b(?:token|card|spell|ability)\\b", s.substr(0, it.get_start())) != null:
			return false
	elif that.get_string(2) != "":
		s = s.substr(0, that.get_start()) + "that" + s.substr(that.get_start() + 3)
	## (a card that was only shown can't get, gain or deal anything)
	var only_shown := that != null and _m("\\b(?:that|the) creature (?:gets|gains|deals)\\b", s) != null
	if r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "PICK_OBJECT" or (str(fx["kind"]) in NEW_ONES and not (only_shown and str(fx["kind"]) == "SHOW"))):
		return false
	## ("Whenever a land you control enters, ... That creature" isn't the land)
	var only := str(r._event_query.get("type", ""))
	if that != null and only != "" and (that.get_string(1) + that.get_string(2)).to_lower() in ["creature", "artifact", "enchantment", "land", "planeswalker"] \
			and (that.get_string(1) + that.get_string(2)).to_lower() != only and only in ["land", "enchantment", "planeswalker"]:
		return false
	var creature := _of_creatures(r) or (that != null and (that.get_string(1) + that.get_string(2)).to_lower() == "creature")
	return _with_slot(r, s, creature, {"event": "OBJECT"})


## Effects that bring in something else "that creature" or "it" could be
const NEW_ONES := ["PUT_FROM_HAND", "PUT_FROM_HAND_ATTACKING", "SEARCH", "SEARCH_LIBRARY", "SEEK", "SHOW", "SHOWN_PUT", "LOOK_TOP", "TAKE_CARDS", "RETURN_FROM_GRAVEYARD",
	"RETURN_DIED", "RETURN_SELF_FROM_GY", "MANIFEST", "MANIFEST_DREAD", "EXILE_TOP", "EXILE_UNTIL", "CAST_EXILED", "EXILED_REST", "TOP_CARD_DECIDE"]


## The other one: the Vehicle that ~ crews, the Mount it saddles
static func _other_one(r: OracleIr, s: String) -> bool:
	if not str(r._event_on) in ["CREWS", "SADDLES"]:
		return false
	var m := _m("(?i)\\bthat (?:mount or vehicle|vehicle|mount)\\b", s)
	if m == null:
		return false
	return _with_slot(r, s.substr(0, m.get_start()) + "that permanent" + s.substr(m.get_end()), false, {"event": "OTHER"}) \
		or _with_slot(r, s.substr(0, m.get_start()) + "that creature" + s.substr(m.get_end()), true, {"event": "OTHER"})


## A card that went to a graveyard (or to exile): "exile that card", "put it onto the battlefield under your control"
static func _that_card(r: OracleIr, s: String) -> bool:
	if not str(r._event_on) in CARDS or r._event_group or not r._targets.is_empty() or r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) in ["CREATE_TOKEN", "SHOW", "PICK_OBJECT", "SEARCH_LIBRARY"]):
		return false
	var m := _m("^((?:you )?(?:may )?(?:exile|return|put) )(that card|it|that creature)(?= |$)", s)
	if m == null:
		return false
	var tail := s.substr(m.get_end())
	if m.get_string(1).to_lower().ends_with("put ") and _m("^ (?:onto the battlefield|on (?:top|the bottom) of|into)", tail) == null:
		return false
	## ("put it onto the battlefield": under your control, as whoever puts it there; CR 110.2a)
	var owned := _m("^ (?:onto|to) the battlefield\\b", tail) != null
	for kind in (["permanent card", "creature card"] if owned else ["card"]):
		for place in ["a graveyard", "your graveyard"]:
			var t0 := r._targets.size()
			var e0 := r._effects.size()
			if r._clause("%starget %s from %s%s" % [m.get_string(1), kind, place, tail]) and r._targets.size() == t0 + 1 and not str(r._effects).contains("NOTE_UNREAD"):
				(r._targets[t0] as Dictionary)["chosen"] = true
				(r._targets[t0] as Dictionary)["optional"] = true
				for fx in r._effects.slice(e0):
					var p: Dictionary = (fx as Dictionary)["params"]
					if p.has("prompt"):
						p["prompt"] = str(p["prompt"]).replace("target %s from %s" % [kind, place], m.get_string(2).to_lower())
					if str((fx as Dictionary)["kind"]) == "RETURN_FROM_GRAVEYARD":
						if str(r._event_on) == "LEAVES":
							p["or_exile"] = true
						## (under the control of whoever the ability is, CR 110.2a)
						if owned and not tail.contains("owner's control"):
							p["under_my_control"] = true
				r._effects.insert(e0, {"kind": "PICK_OBJECT", "params": {"slot": t0, "event": "CARD"}})
				return true
			_undo(r, t0, e0)
	return false
