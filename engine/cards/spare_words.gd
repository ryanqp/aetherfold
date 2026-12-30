extends RefCounted
## Reads sentences and lines only a card or two has, after every other reader had its turn (RareWords is asked just before). What needs doing in
## a way of its own is in engine/abilities/spare_effects.gd. No class_name: preload it (SpareWords).

const COLORS := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}
const NTH := {"second": 2, "third": 3, "fourth": 4}
const HUE := "(white|blue|black|red|green)"

## The same thing in words another reader knows. A ". " in the second column: two sentences.
const SAME := [
	["^creatures don't untap during target player's next untap step$", "creatures target player controls don't untap during that player's next untap step"],
	["^counter target spell unless its controller pays twice \\{x\\}$", "counter target spell unless its controller pays {X}{X}"],
	["^target player discards their hand unless they pay (\\d+) life$", "target player may pay $1 life. If they don't, they discard their hand"],
	["^(.*\\btarget )(creature|creature or planeswalker|permanent) that's " + HUE + " or " + HUE + "\\b(.*)$", "$1$3 or $4 $2$5"],
	["^(.*\\bcreatures?) that has (an? [^ ]+ counter on it)(.*)$", "$1 with $2$3"],
	["^(.*\\bcreatures?) that have (an? [^ ]+ counters? on (?:it|them))(.*)$", "$1 with $2$3"],
	["^destroy all other permanents except for lands and tokens$", "destroy all other nonland, nontoken permanents"],
	["^destroy all creatures and planeswalkers except for commanders$", "destroy all noncommander creatures and planeswalkers"],
	["^(.*\\bsacrifices? an? [^,]+?) of their choice (with .+)$", "$1 $2"],
	["^sacrifice a permanent for each 1 life you lost$", "sacrifice that many permanents"],
	["^you gain 2 life for each 1 life you lost$", "you gain twice that much life"],
	["^return to its owner's hand (target .+)$", "return $1 to its owner's hand"],
	["^return (target .+? you both own and control) to your hand$", "return $1 to its owner's hand"],
	["^return each creature that dealt damage this turn to its owner's hand$", "return all creatures that dealt damage this turn to their owners' hands"],
	["^when you cast your next (instant or sorcery|instant|sorcery|creature) spell this turn, (.+)$", "when you next cast an $1 spell this turn, $2"],

	["^each player who controls a permanent named ~ draws a card$", "each player who controls a permanent with the same name as ~ draws a card"],
]


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _add(r: OracleIr, kind: String, params: Dictionary) -> bool:
	r._effects.append({"kind": kind, "params": params})
	return true


static func sentence(r: OracleIr, s: String) -> bool:
	return _reworded(r, s) or _time(r, s) or _player_counters(r, s) or _two_things(r, s) or _exiled(r, s) or _places(r, s) or _only_if(r, s) \
		or _groups(r, s) or _few(r, s) or _swaps(r, s) or _face_down(r, s) or _spells(r, s) or _bits(r, s)


static func _reworded(r: OracleIr, s: String) -> bool:
	for row in SAME:
		var rx := RegEx.create_from_string("(?i)" + str(row[0]))
		if rx.search(s) == null:
			continue
		var parts := rx.sub(s, str(row[1])).split(". ")
		var t0 := r._targets.size()
		var e0 := r._effects.size()
		if Array(parts).all(func(one: String) -> bool: return r._clause(one)):
			return true
		r._targets.resize(t0)
		r._effects.resize(e0)
		return false
	return false


# --- Time counters on permanents and suspended cards ----------------------------------------------------------------------------------------

## "Remove two time counters from target permanent or suspended card.", "Put two time counters on each permanent with a time counter on it and each
## suspended card.", "Choose a counter on target permanent or suspended card. Remove that counter from that permanent or card or put another ..."
static func _time(r: OracleIr, s: String) -> bool:
	var m := _m("^(remove|put) (a|one|two|three|x|\\d+) time counters? (?:from|on) (?:(target) permanent( with a time counter on it)? or suspended card|each permanent( with a time counter on it)? and each suspended card)$", s)
	if m != null:
		var n: Variant = r._amt(m.get_string(2))
		var p := {"n": n, "remove": m.get_string(1).to_lower() == "remove"}
		if m.get_string(3) != "":
			var slot := r._add_target("PERMANENT", {"suspended_too": "ANY"}.merged({"has_counter": "time"} if m.get_string(4) != "" else {}))
			if slot < 0:
				return false
			p["target"] = slot
		else:
			p["all"] = true
		return _add(r, "TIME_COUNTERS", p)
	if _m("^choose target permanent you control or suspended card you own$", s) != null:
		return r._add_target("PERMANENT", {"suspended_too": "YOURS", "controller": "SOURCE_CONTROLLER"}) >= 0
	if _m("^choose a counter on target permanent or suspended card$", s) != null:
		return r._add_target("PERMANENT", {"suspended_too": "ANY", "has_any_counter": true}) >= 0
	var spun := not r._targets.is_empty() and ((r._targets[-1] as Dictionary).get("query", {}) as Dictionary).has("suspended_too")
	if spun and _m("^if that permanent or card has a time counter on it, you may remove a time counter from it or put another time counter on it$", s) != null:
		return _add(r, "SPIN_COUNTER", {"target": r._targets.size() - 1, "name": "time", "may": true})
	if spun and _m("^remove that counter from that permanent or card or put another of those counters on it$", s) != null:
		return _add(r, "SPIN_COUNTER", {"target": r._targets.size() - 1})
	return false


# --- Counters a player has ------------------------------------------------------------------------------------------------------------------

## "Each opponent loses all counters.", "Target player loses all poison counters. ~ deals that much damage to that player.", "Double the number of
## each kind of counter you have."
static func _player_counters(r: OracleIr, s: String) -> bool:
	var m := _m("^(each opponent|each player|you|target player|target opponent) loses? all (?:(poison|rad|energy|experience) )?counters$", s)
	if m != null:
		var who := str({"each opponent": "EACH_OPPONENT", "each player": "EACH_PLAYER", "you": "CONTROLLER"}.get(m.get_string(1).to_lower(), ""))
		if who == "":
			var slot := r._target(m.get_string(1).to_lower())
			if slot < 0:
				return false
			who = "TARGET_%d" % slot
		return _add(r, "LOSE_COUNTERS", {"who": who, "name": m.get_string(2).to_lower()})
	var last: Dictionary = r._effects[-1] if not r._effects.is_empty() else {}
	if str(last.get("kind", "")) == "LOSE_COUNTERS" and str((last["params"] as Dictionary)["who"]).begins_with("TARGET_"):
		var on := int(str((last["params"] as Dictionary)["who"]).trim_prefix("TARGET_"))
		if _m("^~ deals that much damage to that player$", s) != null:
			return _add(r, "DEAL_DAMAGE", {"n": {"expr": "COUNTERS_REMOVED"}, "target": on})
		if _m("^that player can't get counters for as long as ~ remains on the battlefield$", s) != null:
			return _add(r, "PLAYER_GAINS", {"what": ["no counters"], "who": "TARGET_%d" % on, "until": "SOURCE"})
	if _m("^double the number of each kind of counter you have$", s) != null:
		return _add(r, "DOUBLE_PLAYER_COUNTERS", {"who": "CONTROLLER"})
	return false


# --- ~ and something else --------------------------------------------------------------------------------------------------------------------

## "Exile ~ and target permanent.", "Return ~ and target creature you control to their owner's hand.", "Exile ~ and each creature your opponents
## control.": the other thing first, while ~ is still there to do it.
static func _two_things(r: OracleIr, s: String) -> bool:
	var m := _m("^(exile|destroy|sacrifice|return) ~ and ((?:target|each|all|the exiled) .+?)( to their owners?'s? hands?)?$", s)
	if m == null or (m.get_string(1).to_lower() == "return") != (m.get_string(3) != ""):
		if _m("^return ~ to your hand$", s) != null:
			return r._clause("return it to its owner's hand" if r._self_dies else "return ~ to its owner's hand")
		return false
	var to := " to its owner's hand" if m.get_string(3) != "" else ""
	return r._clause("%s %s%s" % [m.get_string(1), m.get_string(2), to]) and r._clause("%s ~%s" % [m.get_string(1), to])


# --- Exiled cards as targets ----------------------------------------------------------------------------------------------------------------

## "Put target face-up exiled card into its owner's graveyard.", "Return target exiled card with flashback you own to your hand.", "Put target card you
## don't own in exile that has an Adventure on the bottom of its owner's library."
static func _exiled(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:put|return) target (?:(face-up )?(exiled )card|card)( with (?:flashback|warp|disturb|foretell))?( you own| you don't own)?( in exile)?( that has an adventure)? (to your hand|into its owner's graveyard|on the bottom of its owner's library)$", s)
	if m != null and (m.get_string(2) != "") != (m.get_string(5) != ""):
		var q := {"zone": "EXILE", "any_owner": true, "face_up": true}
		if m.get_string(3) != "":
			q["keyword"] = m.get_string(3).to_lower().trim_prefix(" with ").capitalize()
		if m.get_string(4) != "":
			q["owner"] = "SOURCE_CONTROLLER" if m.get_string(4).to_lower() == " you own" else "OTHER"
		if m.get_string(6) != "":
			q["adventure"] = true
		var slot := r._add_target("CARD_IN_ZONE", q)
		return slot >= 0 and _add(r, "MOVE_EXILED", {"target": slot, "to": "HAND" if m.get_string(7).contains("hand") else ("GRAVEYARD" if m.get_string(7).contains("graveyard") else "BOTTOM")})
	## "Return target card with mana value 4 or greater from your graveyard to your hand."
	m = _m("^return target card with mana value (\\d+|x) or (less|greater) from your graveyard to your hand$", s)
	if m != null:
		var by := {"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER"}
		var key := "mv_max" if m.get_string(2).to_lower() == "less" else "mv_min"
		if m.get_string(1).to_lower() == "x":
			by["limits"] = {key: r._amt("x")}
		else:
			by[key] = int(m.get_string(1))
		var at := r._add_target("CARD_IN_ZONE", by)
		return at >= 0 and _add(r, "RETURN_FROM_GRAVEYARD", {"target": at, "to": "HAND"})
	## "Exile ~, then return it to the battlefield under an opponent's control."
	if _m("^exile ~, then return (?:it|him|her) to the battlefield under an opponent's control$", s) != null and not r._is_spell:
		return _add(r, "SELF_EXILE_ON_RESOLVE", {}) and _add(r, "RETURN_MOVED", {"from": "EXILE", "one": true, "to": "BATTLEFIELD", "theirs": true})
	return false


# --- Places in a library --------------------------------------------------------------------------------------------------------------------

## "Put target creature into its owner's library second from the top."
static func _places(r: OracleIr, s: String) -> bool:
	var m := _m("^put (target .+?) into its owner's library (second|third|fourth) from the top$", s)
	if m != null:
		var t := r._target(m.get_string(1).to_lower())
		return t >= 0 and str((r._targets[t] as Dictionary)["kind"]) == "PERMANENT" and _add(r, "INTO_LIBRARY", {"target": t, "from_top": NTH[m.get_string(2).to_lower()]})
	m = _m("^put ~ from your graveyard into your library (second|third|fourth) from the top$", s)
	return m != null and _add(r, "SELF_TO_LIBRARY", {"from_top": NTH[m.get_string(1).to_lower()]})


# --- Only when something about the target holds -------------------------------------------------------------------------------------------------

static func _only_if(r: OracleIr, s: String) -> bool:
	if _m("^counter target loyalty ability of a planeswalker$", s) != null:
		var a := r._add_target("ABILITY_ON_STACK", {"activated": true, "triggered": false, "loyalty": true})
		return a >= 0 and _add(r, "COUNTER_SPELL", {"target": a})
	var m := _m("^counter target spell (if its controller is poisoned|if it shares a color with a creature you control|that's the second spell cast this turn)$", s)
	if m != null:
		var slot := r._add_target("SPELL_ON_STACK", {"nth_cast": 2} if m.get_string(1).begins_with("that's") else {})
		if slot < 0:
			return false
		match m.get_string(1).to_lower():
			"if its controller is poisoned":
				return _add(r, "COUNTER_SPELL", {"target": slot, "if_cond": {"as_player": {"who": "CONTROLLER_OF_TARGET_%d" % slot, "cond": {"poison_min": 1}}}})
			"if it shares a color with a creature you control":
				return _add(r, "COUNTER_KIN", {"target": slot})
		return _add(r, "COUNTER_SPELL", {"target": slot})
	if _m("^destroy target creature if no other creature has greater power$", s) != null:
		var c := r._add_target("PERMANENT", {"type": "creature"})
		return c >= 0 and _add(r, "DESTROY", {"target": c, "if_target_matches": {"target": c, "query": {"most": {"among": {"type": "creature"}, "of": "ALL", "stat": "power"}}}})
	## "Target player who lost life this turn loses 1 life.", "Target player dealt damage by ~ this turn loses 1 life."
	m = _m("^target player (who lost life this turn|dealt damage by ~ this turn) loses (\\d+) life$", s)
	if m != null:
		var pl := r._add_target("PLAYER", {"lost_life_turn": true} if m.get_string(1).to_lower().begins_with("who") else {"hurt_by_source": true})
		return pl >= 0 and _add(r, "LOSE_LIFE", {"n": int(m.get_string(2)), "target": pl})
	return false


# --- Groups ---------------------------------------------------------------------------------------------------------------------------------

static func _groups(r: OracleIr, s: String) -> bool:
	## "Exile each creature with power greater than the number of cards in your hand.": what "destroy" would take
	var m := _m("^exile ((?:each|all) .+)$", s)
	if m != null:
		var t0 := r._targets.size()
		var e0 := r._effects.size()
		if r._clause("destroy " + m.get_string(1)) and r._effects.size() == e0 + 1 and r._targets.size() == t0:
			var fx: Dictionary = r._effects[e0]
			if str(fx["kind"]) == "DESTROY_ALL" and (fx["params"] as Dictionary).keys() == ["query"]:
				r._effects[e0] = {"kind": "EXILE_ALL", "params": fx["params"]}
				return true
		r._targets.resize(t0)
		r._effects.resize(e0)
		return false
	m = _m("^return each (creature without a (\\+1/\\+1|-1/-1|[a-z]+) counter on it|nonland permanent that's not historic) to its owner's hand$", s)
	if m != null:
		var q := {"type": "creature", "no_counter": m.get_string(2)} if m.get_string(2) != "" else {"permanent": true, "not_type": "land", "none": [{"historic": true}]}
		return _add(r, "MOVE_ALL", {"query": q, "to": "HAND"})
	## "Goblins and Orcs you control gain menace until end of turn."
	m = _m("^([a-z]+?)s and ([a-z]+?)s you control ((?:gain|get) .+ until end of turn)$", s)
	if m != null and SubtypeDb.canonical(m.get_string(1)) != "" and SubtypeDb.canonical(m.get_string(2)) != "":
		var e1 := r._effects.size()
		if not r._clause("creatures you control " + m.get_string(3)):
			return false
		for i in range(e1, r._effects.size()):
			var each: Variant = ((r._effects[i] as Dictionary)["params"] as Dictionary).get("each")
			if not (each is Dictionary) or str((each as Dictionary).get("type", "")) != "creature":
				return false
			(each as Dictionary).erase("type")
			(each as Dictionary)["any"] = [{"subtype": SubtypeDb.canonical(m.get_string(1))}, {"subtype": SubtypeDb.canonical(m.get_string(2))}]
		return true
	## "Put a flying counter on each creature that convoked it.", "... on each green creature that entered this turn."
	m = _m("^put (an?|one|two|three) ([^ ]+) counters? on each ((?:[a-z]+ )?creature) that (convoked (?:it|~)|entered(?: the battlefield)? this turn)$", s)
	if m != null:
		var them := OracleIr.EventWords._things(r, m.get_string(3))
		if them.is_empty() or not OracleIr.words_known(them):
			return false
		them["convoked_it" if m.get_string(4).to_lower().begins_with("convoked") else "entered_this_turn"] = true
		return _add(r, "PUT_COUNTER", {"name": m.get_string(2).to_lower(), "n": OracleIr._num(m.get_string(1)), "each": them})
	return false


# --- A few cards each -----------------------------------------------------------------------------------------------------------------------

static func _few(r: OracleIr, s: String) -> bool:
	var m := _m("^each player with exactly (\\d+) life loses the game, then each player (gains|loses) (\\d+) life$", s)
	if m != null:
		return _add(r, "LOSE_AT_LIFE", {"life": int(m.get_string(1))}) and r._clause("each player %s %s life" % [m.get_string(2), m.get_string(3)])
	m = _m("^draw (two|three|four|five) cards, then discard (one|two) of (?:them|those cards)$", s)
	if m != null:
		return _add(r, "DRAW_DISCARD", {"draw": OracleIr._num(m.get_string(1)), "n": OracleIr._num(m.get_string(2))})
	## "Draw four cards, then choose X cards in your hand and discard the rest.", "Target player chooses a card in their hand and discards the rest."
	m = _m("^(?:(draw .+), then )?(target player |target opponent |each player |you )?chooses? (an?|one|two|three|x) cards? in (?:your|their) hand and discards? the rest$", s)
	if m != null:
		if m.get_string(1) != "" and not r._clause(m.get_string(1)):
			return false
		var who := str({"": "CONTROLLER", "you ": "CONTROLLER", "each player ": "EACH_PLAYER"}.get(m.get_string(2).to_lower(), ""))
		if who == "":
			var slot := r._target(m.get_string(2).strip_edges().to_lower())
			who = "TARGET_%d" % slot if slot >= 0 else ""
		return who != "" and _add(r, "DISCARD_DOWN", {"who": who, "keep": r._amt(m.get_string(3))})
	if _m("^each player loses a third of their life, rounded up$", s) != null:
		return _add(r, "LOSE_THIRD", {"who": "EACH_PLAYER"})
	m = _m("^each opponent with no cards in hand loses (\\d+) life$", s)
	if m != null:
		return _add(r, "LOSE_LIFE", {"n": int(m.get_string(1)), "who": "EACH_OPPONENT", "empty_handed": true})
	if _m("^you gain twice that much life$", s) != null:
		var e0 := r._effects.size()
		if not r._clause("you gain that much life") or r._effects.size() != e0 + 1:
			return false
		var n: Variant = ((r._effects[e0] as Dictionary)["params"] as Dictionary)["n"]
		if not (n is Dictionary) or (n as Dictionary).has("mult"):
			return false
		(n as Dictionary)["mult"] = 2
		return true
	## "Return X cards at random from your graveyard to your hand."
	m = _m("^return (x|two|three) cards at random from your graveyard to your hand$", s)
	if m != null:
		return _add(r, "TAKE_CARDS", {"filter": {}, "n": r._amt(m.get_string(1)), "pool": "YOURS", "random": true, "to": "HAND"})
	if _m("^remove (target (?:attacking|blocking|attacking or blocking) creature) from combat$", s) != null:
		var c := r._target(s.to_lower().trim_prefix("remove ").trim_suffix(" from combat"))
		return c >= 0 and _add(r, "REMOVE_FROM_COMBAT", {"target": c, "untap": false})
	## "Turn target creature with a morph ability face down."
	m = _m("^turn (target .+?|enchanted creature|~) face down$", s)
	if m != null:
		var what := {}
		match m.get_string(1).to_lower():
			"~":
				what = {"self": true}
			"enchanted creature":
				what = {"attached": true}
			_:
				var t := r._target(m.get_string(1).to_lower())
				if t < 0 or str((r._targets[t] as Dictionary)["kind"]) != "PERMANENT":
					return false
				what = {"target": t}
		return _add(r, "FACE_DOWN", what)
	m = _m("^for each color among ((?:monocolored )?permanents) you control, add one mana of that color$", s)
	if m != null:
		return _add(r, "ADD_MANA", {"mana": "{OWN_EACH %s}" % m.get_string(1).to_lower()})
	## "Target snow land is no longer snow.", "Target nonsnow permanent becomes snow until end of turn."
	m = _m("^target (snow|nonsnow) (basic land|land|permanent) (isn't snow|is no longer snow|becomes snow)( until end of turn)?$", s)
	if m != null:
		var was := m.get_string(1).to_lower() == "snow"
		if was == (m.get_string(3).to_lower() == "becomes snow"):
			return false
		var q: Dictionary = {"permanent": {}, "land": {"type": "land"}, "basic land": {"type": "land", "basic_land": true}}[m.get_string(2).to_lower()].duplicate()
		if was:
			q["snow"] = true
		else:
			q["none"] = [{"snow": true}]
		var on := r._add_target("PERMANENT", q)
		return on >= 0 and _add(r, "PUMP", {"target": on, "power": 0, "toughness": 0, "keywords": [], "change": {"super_remove" if was else "super_add": ["Snow"]},
			"duration": "END_OF_TURN" if m.get_string(4) != "" else "PERMANENT"})
	## "That spell gains deathtouch and lifelink." (the spell the trigger is about)
	m = _m("^(?:that spell|it) gains (deathtouch|lifelink|deathtouch and lifelink|lifelink and deathtouch)$", s)
	if m != null and r._spell_trigger:
		return _add(r, "SPELL_GAINS", {"keywords": Array(m.get_string(1).to_lower().split(" and "))})
	## "Create ten Scryb Sprites tokens.": a card's name, not a kind of token (CR 111.10 names no such token)
	## (the pattern ignores case, so every word is checked for its capital: "a green Saproling creature token" is no card's name)
	m = _m("^create (an?|one|two|three|four|five|ten) ([A-Z][A-Za-z']+(?: [A-Z][A-Za-z']+)+) tokens?$", s)
	if m != null and Array(m.get_string(2).split(" ")).all(func(w: String) -> bool: return w.left(1) != w.left(1).to_lower()) \
			and not Array(m.get_string(2).split(" ")).all(func(w: String) -> bool: return SubtypeDb.canonical(w) != ""):
		return _add(r, "NAMED_TOKENS", {"name": m.get_string(2), "n": OracleIr._num(m.get_string(1))})
	return false


# --- Face down -------------------------------------------------------------------------------------------------------------------------------

## What puts cards onto the battlefield, and can do it face down (the executor's `enters_down`)
const ENTRIES := ["RETURN_SELF_FROM_GY", "RETURN_FROM_GRAVEYARD", "RETURN_DIED", "PUT_FROM_HAND", "TAKE_CARDS", "RETURN_MOVED", "PUT_TOP_DOWN"]


## What the cards put there or turned face down look like: "They're 2/2 Cyberman artifact creatures.", "It's a Forest land."
static func looks(r: OracleIr, s: String) -> bool:
	var last: Dictionary = r._effects[-1]
	var p: Dictionary = last["params"]
	if not (str(last["kind"]) == "FACE_DOWN" or p.has("enters_down")):
		return false
	var m := _m("^(?:they're|it's) (?:an? )?(\\d+)/(\\d+) ((?:[a-z-]+ )*?)(artifact )?creatures?$", s)
	var land := _m("^it's an? (plains|island|swamp|mountain|forest) land$", s)
	if m != null or land != null:
		var look := {}
		if land != null:
			look = {"type_line": "Land — " + land.get_string(1).capitalize()}
		else:
			var subs: Array = []
			for w in m.get_string(3).split(" ", false):
				if SubtypeDb.canonical(w) == "":
					return false
				subs.append(SubtypeDb.canonical(w))
			look = {"type_line": ("Artifact " if m.get_string(4) != "" else "") + "Creature" + (" — " + " ".join(PackedStringArray(subs)) if not subs.is_empty() else ""),
				"p": int(m.get_string(1)), "t": int(m.get_string(2))}
		if str(last["kind"]) == "FACE_DOWN" and not p.has("as"):
			p["as"] = look
			return true
		if p.has("enters_down") and (p["enters_down"] as Dictionary).is_empty():
			p["enters_down"] = look
			return true
	return false


## "Return it to the battlefield face down under your control.", "Put any number of cards from your hand onto the battlefield face down."
static func _face_down(r: OracleIr, s: String) -> bool:
	## "As ~ enters, turn all other nontoken creatures face down."
	var m := _m("^turn all ((?:other )?[a-z, -]*?creatures) face down$", s)
	if m != null:
		var all := OracleIr.TypeWords._group(r, m.get_string(1))
		if all.is_empty() or not OracleIr.words_known(all):
			return false
		var q: Dictionary = (all["query"] as Dictionary).duplicate(true)
		if str(all.get("scope", "ALL")) == "OTHERS":
			q["other"] = true
		return _add(r, "FACE_DOWN", {"each": q})
	## "Put the top two cards of that player's library onto the battlefield face down under your control."
	m = _m("^put the top (card|(?:two|three|four|x) cards) of (your|that player's|target player's|target opponent's) library onto the battlefield face down(?: under your control)?$", s)
	if m != null:
		var who := "CONTROLLER"
		match m.get_string(2).to_lower():
			"that player's":
				who = r._that_player_who()
			"target player's", "target opponent's":
				var slot := r._target(m.get_string(2).to_lower().trim_suffix("'s"))
				who = "TARGET_%d" % slot if slot >= 0 else ""
		if who == "":
			return false
		return _add(r, "PUT_TOP_DOWN", {"who": who, "n": 1 if m.get_string(1).to_lower() == "card" else r._amt(m.get_string(1).split(" ")[0].to_lower()), "enters_down": {}})
	m = _m("^(.+? (?:on)?to the battlefield)( under (?:your|its owner's|their owner's|their owners') control)? face down( under (?:your|its owner's|their owner's|their owners') control)?( and tapped)?$", s)
	if m == null:
		return false
	var t0 := r._targets.size()
	var e0 := r._effects.size()
	if r._clause(m.get_string(1) + (" tapped" if m.get_string(4) != "" else "") + m.get_string(2) + m.get_string(3)):
		var marked := 0
		for i in range(e0, r._effects.size()):
			if str((r._effects[i] as Dictionary)["kind"]) in ENTRIES:
				((r._effects[i] as Dictionary)["params"] as Dictionary)["enters_down"] = {}
				marked += 1
		if marked == 1:
			return true
	r._targets.resize(t0)
	r._effects.resize(e0)
	return false


# --- Spells on the stack ---------------------------------------------------------------------------------------------------------------------

## "target spell", "target instant or sorcery spell": a slot for it, -1 when a word isn't understood
static func _spell_slot(r: OracleIr, phrase: String) -> int:
	var kinds: Array = OracleIr.ZoneWords.spells(phrase.to_lower().trim_prefix("target ").strip_edges())
	if kinds.is_empty():
		return -1
	return r._add_target("SPELL_ON_STACK", kinds[0] if kinds.size() == 1 else {"any": kinds})


static func _spells(r: OracleIr, s: String) -> bool:
	## "Target spell becomes colorless.", "Target instant or sorcery spell becomes the color of your choice."
	var m := _m("^(target (?:[a-z, ]+ )?spell) becomes (colorless|the color of your choice|" + HUE.substr(1, HUE.length() - 2) + ")$", s)
	if m != null:
		var slot := _spell_slot(r, m.get_string(1))
		if slot < 0:
			return false
		var hue := m.get_string(2).to_lower()
		return _add(r, "PUMP", {"target": slot, "spell_target": true, "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT",
			"change": {"color_set": [] if hue == "colorless" else ["PICK" if hue.begins_with("the") else COLORS[hue]]}})
	## "Counter target instant spell if it's blue."
	m = _m("^counter target ((?:[a-z]+ )?spell) if it's " + HUE + "$", s)
	if m != null:
		var at := _spell_slot(r, "target " + m.get_string(1))
		return at >= 0 and _add(r, "COUNTER_SPELL", {"target": at, "if_target_matches": {"target": at, "query": {"color": COLORS[m.get_string(2).to_lower()]}}})
	## "Counter target creature spell with power or toughness 2 or less."
	m = _m("^counter target creature spell with (power or toughness|power|toughness) (\\d+) or (less|greater)$", s)
	if m != null:
		var end := "_max" if m.get_string(3).to_lower() == "less" else "_min"
		var q := {"type": "creature"}
		if m.get_string(1).to_lower() == "power or toughness":
			q["any"] = [{"power" + end: int(m.get_string(2))}, {"toughness" + end: int(m.get_string(2))}]
		else:
			q[m.get_string(1).to_lower() + end] = int(m.get_string(2))
		var on := r._add_target("SPELL_ON_STACK", q)
		return on >= 0 and _add(r, "COUNTER_SPELL", {"target": on})
	if _m("^counter target instant spell, sorcery spell, or triggered ability$", s) != null:
		var any := r._add_target("ABILITY_ON_STACK", {"activated": false, "triggered": true, "spells": {"type_any": ["instant", "sorcery"]}})
		return any >= 0 and _add(r, "COUNTER_SPELL", {"target": any})
	return false


# --- Odds and ends ---------------------------------------------------------------------------------------------------------------------------

static func _bits(r: OracleIr, s: String) -> bool:
	## "Target opponent chosen at random gains control of ~.": read as if you chose, and nobody does
	if s.contains(" chosen at random"):
		var t0 := r._targets.size()
		if r._clause(s.replace(" chosen at random", "")) and r._targets.size() == t0 + 1:
			if not (r._targets[t0] as Dictionary).has("chosen"):
				(r._targets[t0] as Dictionary)["random"] = true
				return true
			for fx in r._effects:
				if str((fx as Dictionary)["kind"]) == "PICK_OBJECT" and int((fx["params"] as Dictionary).get("slot", -1)) == t0:
					(fx["params"] as Dictionary)["random"] = true
					return true
		return false
	if _m("^simultaneously untap all tapped creatures and tap all untapped creatures$", s) != null:
		return _add(r, "TAP_SWAP", {"query": {"type": "creature"}})
	if _m("^put the top card of your graveyard on the bottom of your library$", s) != null:
		return _add(r, "GY_TOP_UNDER", {})
	## "Create your choice of a Blood token, a Clue token, or a Food token."
	var m := _m("^create (?:your choice of )?(an? [^,]+? token), (an? [^,]+? token),? or (an? [^,]+? token)$", s)
	if m != null:
		var modes: Array = []
		var e0 := r._effects.size()
		for i in [1, 2, 3]:
			if not r._clause("create " + m.get_string(i)) or r._effects.size() != e0 + 1:
				r._effects.resize(e0)
				return false
			modes.append({"effects": [r._effects.pop_back()], "text": "Create %s." % m.get_string(i)})
		return _add(r, "MODAL", {"choose": 1, "modes": modes})
	## "~ loses defender.", "It loses defender.": for good, when no end is given (CR 611.2c)
	m = _m("^(~|it) loses (defender|flying|first strike|reach|vigilance|trample|haste)$", s)
	if m != null and not OracleIr._full_line.to_lower().contains("until"):
		var it: Dictionary = {"self": true} if m.get_string(1) == "~" else r._it_ref()
		if it.is_empty():
			return false
		return _add(r, "PUMP", it.merged({"power": 0, "toughness": 0, "keywords": [], "lose_keywords": [m.get_string(2).to_lower().left(1).to_upper() + m.get_string(2).to_lower().substr(1)],
			"duration": "PERMANENT"}))
	## "Target creature gets +2/+2 and gains horsemanship."
	m = _m("^target creature(?: you control)? gets [+-]\\d+/[+-]\\d+ and gains [a-z ,]+$", s)
	if m != null and not OracleIr._full_line.to_lower().contains("until") and not s.contains(" until "):
		var from := r._effects.size()
		if not r._clause(s + " until end of turn"):
			return false
		for i in range(from, r._effects.size()):
			var p: Dictionary = (r._effects[i] as Dictionary)["params"]
			if str(p.get("duration", "")) != "END_OF_TURN":
				return false
			p["duration"] = "PERMANENT"
		return true
	## "Exile target Spirit, creature with disturb, or enchantment."
	m = _m("^(exile|destroy) target ([a-z]+), ([a-z]+(?: with [a-z]+)?),? or ([a-z]+(?: with [a-z]+)?)$", s)
	if m != null:
		var kinds: Array = []
		for i in [2, 3, 4]:
			var q := OracleIr.EventWords._things(r, m.get_string(i))
			if q.is_empty() or not OracleIr.words_known(q):
				return false
			kinds.append(q)
		var slot := r._add_target("PERMANENT", {"any": kinds})
		return slot >= 0 and _add(r, "MOVE_ZONE" if m.get_string(1).to_lower() == "exile" else "DESTROY",
			{"target": slot, "to": "EXILE"} if m.get_string(1).to_lower() == "exile" else {"target": slot})
	return false


# --- Life totals and power --------------------------------------------------------------------------------------------------------------------

## "Exchange your life total with ~'s power.", "Exchange target opponent's life total with ~'s toughness."
static func _swaps(r: OracleIr, s: String) -> bool:
	var m := _m("^exchange (your|target opponent's|target player's) life total with ~'s (power|toughness)$", s)
	if m == null:
		return false
	var who := "CONTROLLER"
	if m.get_string(1).to_lower() != "your":
		var slot := r._target(m.get_string(1).to_lower().trim_suffix("'s"))
		if slot < 0:
			return false
		who = "TARGET_%d" % slot
	return _add(r, "SWAP_LIFE_STAT", {"who": who, "stat": m.get_string(2).to_lower()})


# --- Lines ---------------------------------------------------------------------------------------------------------------------------------

static func line(def: CardDefinition, text: String) -> Array:
	var t := text.strip_edges().trim_suffix(".")
	match t.to_lower():
		"cards in graveyards can't be the targets of spells or abilities":
			return [OracleIr._st({"scope": "NONE", "no_grave_targets": true})]
		"if an opponent would gain life, that player loses that much life instead":
			return [OracleIr._st({"scope": "NONE", "life_gain_loses": "OPPONENTS"})]
		"if a player would gain life, that player gains no life instead":
			return [OracleIr._st({"scope": "NONE", "no_life_gain": "ALL"})]
		"~ can't attack during extra turns":
			return [OracleIr._st({"scope": "SELF", "keywords": ["Can't attack"], "condition": {"extra_turn": true}})]
		"you may look at face-down creatures you don't control any time", "you may look at face-down creatures your opponents control any time":
			return [OracleIr._st({"scope": "NONE", "peek": "FACE_DOWN"})]
		"you may look at cards exiled with ~":
			return [OracleIr._st({"scope": "NONE", "peek": "EXILED"})]
		"all lands are no longer snow":
			return [OracleIr._st({"scope": "ALL", "query": {"type": "land"}, "change": {"super_remove": ["Snow"]}})]
		"all damage is dealt as though its source had wither":
			return [OracleIr._st({"scope": "NONE", "all_wither": true})]
		"if you would scry a number of cards, draw that many cards instead":
			return [OracleIr._st({"scope": "NONE", "scry_draws": true})]
		"you may look at an additional two cards each time you surveil":
			return [OracleIr._st({"scope": "NONE", "surveil_more": 2})]
		"each opponent who cast a spell this turn can't attack with creatures":
			return [OracleIr._st({"scope": "NONE", "no_attack_after_cast": true})]
		## (a spell cast from a hand could never have {X} counted out of it: X is in the cost as printed)
		"noncreature spells with {x} in their mana costs can't be cast":
			return [OracleIr._st({"scope": "NONE", "ban": {"cast": {"filter": {"not_type": "creature", "has_x": true}}, "who": "ANY"}})]
	var both := _two_lines(def, t)
	if not both.is_empty():
		return both
	## "Exile a card from your hand: Add {B}{B} or {G}{G}.": one ability for each
	var m := _m("^(.+: add )(\\{[wubrg]\\}\\{[wubrg]\\}) or (\\{[wubrg]\\}\\{[wubrg]\\})$", t)
	if m != null:
		var two: Array = []
		for one in [m.get_string(2), m.get_string(3)]:
			var got := OracleIr.new()._read_line(def, m.get_string(1) + str(one).to_upper() + ".")
			if got.size() != 1 or str((got[0] as Dictionary)["kind"]) != "MANA":
				return []
			two.append(got[0])
		return two
	return _counted_keyword(def, t)


## Two rules in one line, each read as a line of its own.
const TWO := [
	["^(~ (?:has|gets) [^,.]+?) and (other [^,.]+? (?:have|get) [^,.]+)$", "$1.\n$2."],
	["^(players can't cast [^,.]+? from) (graveyards) or (exile)$", "$1 $2.\n$1 $3."],
	["^((?:[a-z]+ )?spells(?: with [a-z ]+)? you cast) (cost \\{\\d\\} less to cast) and (can't be countered)$", "$1 $2.\n$1 $3."],
	["^([a-z ]+? you control) and ([a-z ]+? spells you control) (have [a-z ]+)$", "$1 $3.\n$2 $3."],
	["^(~ has )([a-z ]+?) and (ward \\{\\d+\\}|[a-z ]+?)( as long as [^,.]+)$", "$1$2$4.\n$1$3$4."],
]


static func _two_lines(def: CardDefinition, t: String) -> Array:
	for row in TWO:
		var rx := RegEx.create_from_string("(?i)" + str(row[0]))
		if rx.search(t) == null:
			continue
		var out: Array = []
		for one in rx.sub(t, str(row[1])).split("\n"):
			var got := OracleIr.new()._read_line(def, one.left(1).to_upper() + one.substr(1))
			## ("~ has deathtouch": only said in a line with something else, or it would be a keyword of its own)
			var plain := _m("^~ has ([a-z ]+)\\.?$", one)
			if got.is_empty() and plain != null and OracleIr.KEYWORDS.has(plain.get_string(1).to_lower()):
				got = [OracleIr._st({"scope": "SELF", "keywords": [plain.get_string(1).left(1).to_upper() + plain.get_string(1).substr(1).to_lower()]})]
			if got.is_empty() or OracleIr.has_note(got):
				return []
			out.append_array(got)
		return out
	return []


## "Firebending X, where X is ~'s power.", "~ has bushido X, where X is the number of attacking creatures.", "Equipped creature has menace and
## mobilize X, where X is its power."
static func _counted_keyword(def: CardDefinition, t: String) -> Array:
	var given := _m("^equipped creature has (?:([a-z ]+) and )?(mobilize|firebending) x, where x is its (power|toughness)$", t)
	if given != null:
		var both := OracleIr.new()._read_line(def, "Equipped creature has \"%s X, where X is ~'s %s.\"" % [given.get_string(2).capitalize(), given.get_string(3).to_lower()])
		if both.size() != 1 or given.get_string(1) == "":
			return both
		var plain := OracleIr.new()._read_line(def, "Equipped creature has %s." % given.get_string(1))
		return plain + both if plain.size() == 1 else []
	var m := _m("^(?:~ has )?(firebending|bushido|soulshift|mobilize) x, where x is (.+)$", t)
	if m == null:
		return []
	var r := OracleIr.new()
	r._self_it = true
	var n: Variant = r._amount_phrase(m.get_string(2))
	if n == null or not r._targets.is_empty():
		return []
	match m.get_string(1).to_lower():
		"firebending":
			return [r._kw("ATTACKS", {}, [{"kind": "FIREBEND", "params": {"n": n}}])]
		"mobilize":
			return [r._kw("ATTACKS", {}, [{"kind": "MOBILIZE", "params": {"n": n}}])]
		"bushido":
			var pump := [{"kind": "PUMP", "params": {"self": true, "power": n, "toughness": n, "duration": "END_OF_TURN"}}]
			return [r._kw("BLOCKS", {}, pump), r._kw("BECOMES_BLOCKED", {}, pump.duplicate(true))]
	return [{"kind": "TRIGGERED", "trigger": {"on": "DIES"}, "costs": [], "restrictions": [],
		"targets": [{"id": 0, "kind": "CARD_IN_ZONE", "count": 1, "optional": true, "query": {"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER", "subtype": "Spirit", "limits": {"mv_max": n}}}],
		"effects": [{"kind": "RETURN_FROM_GRAVEYARD", "params": {"target": 0, "to": "HAND"}}]}]
