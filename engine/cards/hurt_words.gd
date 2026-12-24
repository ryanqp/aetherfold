extends RefCounted
## Sentences about the damage an ability has just dealt: "If a player is dealt damage this way, they discard a card.", "Creatures dealt damage
## this way can't block this turn.", "Whenever a creature dealt damage this way dies this turn, populate.", and excess damage (CR 120.10):
## "Create a number of Treasure tokens equal to the excess damage dealt to that creature this way."
## The effects that deal the damage get `hurt: true` and HurtEffects keeps what they did; then
##   {"expr": "HURT", "what": objects | players | damage | excess, "query"}   counts it (also inside a {"done": …} condition)
##   a query with "hurt": true                                               is what was dealt damage and is still there
##   who: "HURT"                                                             the players dealt damage
## No class_name: preload it (HurtWords).

const DEALERS := ["DEAL_DAMAGE", "DEAL_DAMAGE_EACH", "DAMAGE_DIVIDED", "DAMAGE_ITSELF", "FIGHT", "BITE", "EACH_DAMAGES_CONTROLLER", "FIGHT_PAIRS", "POWER_DAMAGE_EACH"]


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


## Every effect before this that deals damage is asked to say what it did; false when there is none.
static func _ask(effects: Array) -> bool:
	var some := false
	for raw in effects:
		var fx: Dictionary = raw
		var p: Dictionary = fx["params"]
		if str(fx["kind"]) in DEALERS:
			p["hurt"] = true
			some = true
		elif str(fx["kind"]) == "AS_PLAYERS":
			some = _ask(p.get("do", [])) or some
	return some


## The effects this is about: those before it, or (inside "When you do, …") those of the ability it belongs to.
static func _before(r: OracleIr) -> Array:
	return r._effects if _dealt(r._effects) else OracleIr.MoreWords.outer


static func _dealt(effects: Array) -> bool:
	return effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) in DEALERS or (str(fx["kind"]) == "AS_PLAYERS" and _dealt((fx["params"] as Dictionary).get("do", []))))


## "the number of opponents dealt damage this way", "creature dealt damage this way", "the excess damage dealt to that creature this way", "that
## excess damage" as an amount; null when it isn't one of those.
static func amount(r: OracleIr, phrase: String) -> Variant:
	var p := phrase.strip_edges().to_lower()
	if _m("^(?:the |that )?(?:amount of )?excess damage(?: dealt(?: to (?:that|a) (?:creature|permanent))? this way)?$", p) != null:
		if _dealt(_before(r)):
			_ask(_before(r))
			return {"expr": "HURT", "what": "excess"}
		if r._event_on == "EXCESS_DAMAGE":
			return {"expr": "EVENT_AMOUNT"}
		if p == "that excess damage" and (r._other_it or r._event_on in ["DEALS_DAMAGE", "COMBAT_DAMAGE_TO_CREATURE"]):
			return {"expr": "HURT", "what": "excess_turn"}
		return null
	var m := _m("^(?:the number of )?(.+?) dealt damage this way$", p)
	if m == null or not _dealt(r._effects):
		return null
	var noun := OracleIr.MoreWords.singular(m.get_string(1))
	if noun in ["player", "opponent"]:
		_ask(r._effects)
		return {"expr": "HURT", "what": "players"}
	var q := _kind(r, noun)
	if q.is_empty():
		return null
	_ask(r._effects)
	return {"expr": "HURT", "what": "objects", "query": q}


static func _kind(r: OracleIr, noun: String) -> Dictionary:
	if noun == "permanent":
		return {"permanent": true}
	return r._event_subject(noun, false)


static func sentence(r: OracleIr, s: String) -> bool:
	var low := s.to_lower()
	## "Whenever ~ deals damage to a creature, that creature's controller sacrifices a land."
	if r._event_on == "DEALS_DAMAGE" and low.begins_with("that creature's controller "):
		return r._clause("that player" + s.substr(26))
	if not low.contains("damage") or not (low.contains("this way") or low.contains("excess")) or not _dealt(r._effects):
		return false
	## "You gain life equal to the excess damage dealt this way.": X life, where X is that
	var equal := _m("^(.*\\b(?:gains?|loses?|draws?)) (life|cards) equal to (the excess damage .+)$", s)
	if equal != null:
		return r._clause("%s X %s, where X is %s" % [equal.get_string(1), equal.get_string(2), equal.get_string(3)])
	return _excess(r, s) or _if_hurt(r, s) or _when_dies(r, s) or _of_them(r, s)


# --- Excess damage --------------------------------------------------------------------------------------------

static func _excess(r: OracleIr, s: String) -> bool:
	## "Excess damage is dealt to that creature's controller instead.", "If the creature you control has trample, excess damage is …"
	var spill := _m("^(if the creature you control has trample, )?(?:the )?excess damage is dealt to that creature's controller instead$", s)
	if spill != null:
		var last: Dictionary = r._effects[r._effects.size() - 1]
		if not str(last["kind"]) in ["DEAL_DAMAGE", "FIGHT"] or (str(last["kind"]) == "FIGHT" and not bool((last["params"] as Dictionary).get("one_sided", false))):
			return false
		(last["params"] as Dictionary)["spill"] = "TRAMPLE" if spill.get_string(1) != "" else "ALWAYS"
		return true
	var m := _m("^(if|when) (?:excess damage (?:was|is) dealt(?: to (that creature|a creature|that permanent|a permanent|the creature (?:an opponent controls|you don't control)))? this way"
		+ "|the creature (?:an opponent|the opponent) controls is dealt excess damage this way|it deals excess damage this way), (.+)$", s)
	if m == null:
		return false
	var much := {"expr": "HURT", "what": "excess"}
	if m.get_string(2).to_lower().ends_with(" creature") or m.get_string(2).to_lower().contains("the creature "):
		much["query"] = {"type": "creature"}
	if _m("\\bcreature (?:an opponent|the opponent) controls\\b|\\bcreature you don't control\\b", s.substr(0, s.length() - m.get_string(3).length())) != null:
		much["query"] = {"type": "creature", "controller": "OPPONENT"}
	var body := m.get_string(3)
	## "create that many tapped Treasure tokens", "add that much {R}": X of them, where X is the excess damage
	var many := RegEx.create_from_string("(?i)\\bthat (?:many|much) ")
	if many.search_all(body).size() == 1 and _m("\\bx\\b", body) == null:
		body = many.sub(body, "X ") + ", where X is that excess damage"
	body = RegEx.create_from_string("(?i)\\bthat amount of excess damage\\b").sub(body, "that excess damage", true)
	_ask(r._effects)
	return _then(r, m.get_string(1), {"done": much, "min": 1}, body, much)


## The rest of "if/when <this happened>, <body>": gated, or a reflexive trigger (CR 603.12).
static func _then(r: OracleIr, how: String, cond: Dictionary, body: String, _much: Variant = null) -> bool:
	if how.to_lower() == "when":
		var refl: Dictionary = r._reflexive(body)
		if refl.is_empty():
			return false
		(refl["params"] as Dictionary)["if_cond"] = cond
		r._effects.append(refl)
		return true
	var e0 := r._effects.size()
	if not r._clause(body) or r._effects.size() == e0:
		return false
	r._gate_effects(e0, cond)
	return true


# --- Who and what was dealt damage ------------------------------------------------------------------------------

static func _if_hurt(r: OracleIr, s: String) -> bool:
	var m := _m("^(if|when) (?:an?|one or more) (.+?) (?:is|are|was|were) dealt damage this way, (.+)$", s)
	if m == null:
		return false
	var noun := OracleIr.MoreWords.singular(m.get_string(2).to_lower())
	var body := m.get_string(3)
	if noun in ["player", "opponent"]:
		_ask(r._effects)
		var cond := {"done": {"expr": "HURT", "what": "players"}, "min": 1}
		var them := _m("^(?:they|that player)(?:'s)? (.+)$", body)
		if them == null:
			return _m("\\b(?:they|that player|their)\\b", body) == null and _then(r, m.get_string(1), cond, body)
		return m.get_string(1).to_lower() == "if" and _players(r, them.get_string(1))
	var q := _kind(r, noun)
	if q.is_empty():
		return false
	_ask(r._effects)
	var it := _m("^(?:(it|that creature|that permanent) (.+)|(\\w+) (it|that creature|that permanent)( .+)?)$", body)
	if it != null and m.get_string(1).to_lower() == "if" and (it.get_string(1) != "" or it.get_string(3).to_lower() in ["tap", "destroy", "exile", "untap", "sacrifice"]):
		var each := "each creature %s" % it.get_string(2) if it.get_string(1) != "" else "%s each creature%s" % [it.get_string(3), it.get_string(5)]
		return _group(r, each, q)
	if _m("\\b(?:it|that creature|that permanent|its|them|they)\\b", body) != null:
		return false
	return _then(r, m.get_string(1), {"done": {"expr": "HURT", "what": "objects", "query": q}, "min": 1}, body)


## "<Players dealt damage this way> <do or can't do something>": read for each player, then only those.
static func _players(r: OracleIr, does: String) -> bool:
	var e0 := r._effects.size()
	var plain := RegEx.create_from_string("^(discard|lose|gain|draw|sacrifice|get|exile|reveal|mill)\\b").sub(does, "$1s")
	for said in ["each player " + plain, "players " + does]:
		if r._clause(said) and r._effects.size() > e0:
			var ok := true
			for i in range(e0, r._effects.size()):
				var p: Dictionary = (r._effects[i] as Dictionary)["params"]
				ok = ok and str(p.get("who", "")) == "EACH_PLAYER"
				p["who"] = "HURT"
			if ok:
				return true
		r._effects.resize(e0)
	return false


## What a sentence says of each creature, said only of the ones dealt damage (and of kind `q`).
static func _group(r: OracleIr, said: String, q: Dictionary) -> bool:
	var e0 := r._effects.size()
	if not r._clause(said) or r._effects.size() == e0:
		return false
	for i in range(e0, r._effects.size()):
		var p: Dictionary = (r._effects[i] as Dictionary)["params"]
		var at := "each" if p.get("each") is Dictionary else "query"
		if not (p.get(at) is Dictionary) or JSON.stringify(p[at]) != JSON.stringify({"type": "creature"}):
			return false
		var only: Dictionary = q.duplicate(true)
		only["hurt"] = true
		p[at] = only
		if at == "each":
			p["fixed"] = true
	return true


## "Whenever a creature dealt damage this way dies this turn, <effect>": your own delayed trigger about each of them (CR 603.7).
static func _when_dies(r: OracleIr, s: String) -> bool:
	var m := _m("^when(?:ever)? an? (.+?) dealt damage this way dies this turn, (.+)$", s)
	if m == null:
		return false
	var q := _kind(r, m.get_string(1).to_lower())
	var says := "When ~ dies, " + m.get_string(2)
	if q.is_empty() or not OracleIr.quote_reads(says):
		return false
	_ask(r._effects)
	q = q.duplicate(true)
	q["hurt"] = true
	r._effects.append({"kind": "PUMP", "params": {"each": q, "fixed": true, "grant_text": says, "watch": true, "keywords": [], "duration": "END_OF_TURN"}})
	return true


## "Tap each creature dealt damage this way.", "A creature dealt damage this way can't be regenerated this turn.", "Each player dealt damage this way
## gets an emblem …"
static func _of_them(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:(tap|destroy|untap|exile|goad) )?(each |an? |all )?(\\S.*?) dealt damage this way( .+)?$", s)
	if m == null:
		return false
	var verb := m.get_string(1).to_lower()
	var does := m.get_string(4).strip_edges()
	var noun := OracleIr.MoreWords.singular(m.get_string(3).to_lower())
	if (verb == "") == (does == ""):
		return false
	_ask(r._effects)
	if noun in ["player", "opponent"]:
		return verb == "" and _players(r, does)
	var q := _kind(r, noun)
	if q.is_empty():
		return false
	if verb != "":
		return _group(r, "%s each creature" % verb, q)
	if does.to_lower() == "can't be regenerated this turn":
		q = q.duplicate(true)
		q["hurt"] = true
		r._effects.append({"kind": "MARK_TURN", "params": {"each": q, "mark": "no_regen_turn"}})
		return true
	if _m("^(?:gets?|gains?|loses?|attacks?|doesn't|don't) ", does) != null and m.get_string(2) == "" and not does.to_lower().begins_with("don't"):
		does = RegEx.create_from_string("^(get|gain|lose|attack)\\b").sub(does, "$1s")
	return _group(r, "each creature " + does, q)
