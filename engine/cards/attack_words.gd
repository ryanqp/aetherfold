extends RefCounted
## Wording about what is attacked (CR 506.2, 508.5): "attacks you or a planeswalker you control", "attacks a battle", "deals combat damage to a
## player or planeswalker / battle", "the player or planeswalker it's attacking". The part about planeswalkers and battles is taken off, the
## rest is read as it always is, and what it means is put back: `walkers`, `at_type`, `or_to` on a trigger (AttackTargets.fits).
## No class_name: OracleIr.AttackWords.

## Headers: [pattern, what it becomes, what that adds]
const WIDE := [
	["(\\battacks? (?:you|that player|that opponent|one of your opponents|an opponent)) (?:or a|and/or (?:one or more )?) ?planeswalkers? (?:you|they|that player|an opponent) controls?\\b", "$1", {"walkers": true}],
	["(\\battacks? )a player or planeswalker\\b", "$1a player", {"walkers": true}],
	["(\\battacks? )(?:a planeswalker|one or more planeswalkers) you control\\b", "$1you", {"at_type": "PLANESWALKER"}],
	["^(~|equipped creature|enchanted creature|an? [^,]+?) attacks a planeswalker$", "$1 attacks", {"at_type": "PLANESWALKER"}],
	["^(~|equipped creature|enchanted creature|an? [^,]+?) attacks a battle$", "$1 attacks", {"at_type": "BATTLE"}],
	["(\\bdeals? (?:combat )?damage to (?:a player|an opponent|one or more players)) or (?:a )?planeswalker$", "$1", {"or_to": "PLANESWALKER"}],
	["(\\bdeals? (?:combat )?damage to (?:a player|an opponent|one or more players)) or (?:a )?battle$", "$1", {"or_to": "BATTLE"}],
]


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


## A trigger's header with such words, {} when it has none or the rest isn't read. `r._header` calls this first.
static func header(r: OracleIr, h: String) -> Dictionary:
	for row in WIDE:
		if _m(str(row[0]), h) == null:
			continue
		var plain := RegEx.create_from_string("(?i)" + str(row[0])).sub(h, str(row[1]))
		var out := r._header(plain)
		var adds: Dictionary = row[2]
		if out.is_empty() or not _takes(out, adds):
			return {}
		out = out.duplicate(true)
		out.merge(adds, true)
		return out
	return {}


static func has_wide(h: String) -> bool:
	return (h.contains("planeswalker") or h.contains("battle")) and WIDE.any(func(row: Array) -> bool: return _m(str(row[0]), h) != null)


## Only triggers that look at it: never one that would ignore the planeswalker or battle.
static func _takes(trig: Dictionary, adds: Dictionary) -> bool:
	var on := str(trig.get("on", ""))
	if adds.has("or_to"):
		return on == "COMBAT_DAMAGE_TO_PLAYER" or (on == "SOURCE_DAMAGE" and trig.get("to") is Dictionary and (trig["to"] as Dictionary).has("player")) or (on == "DEALS_DAMAGE" and str(trig.get("to", "")) in ["PLAYER", "OPPONENT"])
	if on == "EV_ATTACK":
		return true
	return (on == "ATTACKS" and str(trig.get("scope", "")) != "YOU") or (on == "OPP_ATTACKS" and bool(trig.get("to_you", false)) and adds.has("walkers"))


## "~ attacked a battle this turn"
static func condition(t: String) -> Dictionary:
	var m := _m("^(?:~|it|equipped creature|enchanted creature) attacked a (battle|planeswalker|player) this turn$", t)
	if m != null:
		return {"attacked_a": m.get_string(1).to_upper()}
	## (the ones that were just declared)
	m = _m("^(one|two|three|four|five) or more of those creatures are attacking (you|you and/or planeswalkers you control|you or planeswalkers you control)$", t)
	if m != null:
		var n := {"expr": "ATTACKING_YOU"}
		if m.get_string(2) != "you":
			n["walkers"] = true
		return {"amount": n, "n_min": OracleIr._num(m.get_string(1))}
	if t in ["you're the defending player", "you are the defending player"]:
		return {"you_defend": true}
	return {}


## "target creature that's attacking you or a planeswalker you control" -> what to add to the query for the creature; {} for none
static func aim(whom: String) -> Dictionary:
	match whom.to_lower():
		"you":
			return {"attacking": true, "attacks": "YOU"}
		"you or a planeswalker you control", "you and/or planeswalkers you control", "you or planeswalkers you control":
			return {"attacking": true, "attacks": "YOU", "walkers": true}
		"one of your opponents", "your opponents", "that player", "an opponent":
			return {"attacking": true, "attacks": "OPPONENT"}
		"your opponents and/or planeswalkers they control", "one of your opponents or a planeswalker they control", "your opponents or planeswalkers they control":
			return {"attacking": true, "attacks": "OPPONENT", "walkers": true}
		"the same player or planeswalker", "the same player, planeswalker, or battle", "the same player or permanent":
			return {"attacking": true, "attacks": "SAME"}
	return {}


## "~ deals 1 damage to the player or planeswalker it's attacking.", "... damage equal to its power to ...": `who` ATTACKED.
static func sentence(r: OracleIr, s: String) -> bool:
	const AT := "the player or (?:planeswalker|permanent) (?:it's|that creature is) attacking"
	if not s.contains(" attacking") or not r._event_on in ["ATTACKS", "BECOMES_BLOCKED", "NOT_BLOCKED"]:
		return false
	var m := _m("^(~|it|that creature) deals (\\w+) damage to " + AT + "$", s)
	var n: Variant = null
	if m != null:
		n = (r._x_override if r._x_override != null else {"expr": "X"}) if m.get_string(2).to_lower() == "x" else OracleIr._num(m.get_string(2))
	else:
		m = _m("^(~|it|that creature) deals damage equal to (.+?) to " + AT + "$", s)
		if m == null:
			m = _m("^(~|it|that creature) deals damage to " + AT + " equal to (.+)$", s)
		if m == null:
			return false
		n = {"expr": "TRIGGER_POWER"} if m.get_string(2).to_lower() in ["its power", "that creature's power"] else r._amount_phrase(m.get_string(2))
	if n == null or (n is int and int(n) <= 0) or (n is Dictionary and (n as Dictionary).is_empty()):
		return false
	var p := {"n": n, "who": "ATTACKED"}
	## ("it" is the creature that attacks: ~ itself, or the one it's about)
	if m.get_string(1) != "~":
		p["from_trigger_object"] = true
	r._effects.append({"kind": "DEAL_DAMAGE", "params": p})
	return true


## Lines of their own: "No more than two creatures can attack you or planeswalkers you control each combat."
static func line(text: String) -> Array:
	var t := text.strip_edges().trim_suffix(".")
	if t.to_lower() == "trample over planeswalkers":
		return [OracleIr._st({"scope": "SELF", "keywords": ["Trample over planeswalkers"]})]
	var m := _m("^no more than (one|two|three|four|five) creatures? can attack (~|this planeswalker|you or planeswalkers you control) each combat$", t)
	if m != null:
		var here := not m.get_string(2).to_lower().begins_with("you")
		var lim := {"how": "attack", "n": OracleIr._num(m.get_string(1)), "at": "SELF" if here else "YOU"}
		if not here:
			lim["reach"] = "BOTH"
		return [OracleIr._st({"scope": "NONE", "most_fighters": lim})]
	if _m("^each opponent must attack you or a planeswalker you control with at least one creature each combat if able$", t) != null:
		return [OracleIr._st({"scope": "NONE", "one_attacks": "YOU"})]
	return []
