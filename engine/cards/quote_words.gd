extends RefCounted
## Abilities given in quotation marks by a sentence: "Until end of turn, creatures you control get +1/+1 and gain "Whenever ~ attacks, draw a
## card."", "It gains haste and "~ attacks each combat if able."" The sentence is read with a real keyword standing in for what's quoted, so
## whatever says who gets a keyword and for how long says it for these too; then the quoted text takes the keyword's place (PUMP grant_text,
## or the rule in plain words a combat rule is, CombatWords).
## No class_name: preload it (QuoteWords).

const CombatWords := preload("res://engine/cards/combat_words.gd")
const HERE := "§"
const SPANS := ["until end of turn", "until your next turn", "until the end of your next turn", "until end of combat"]


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func sentence(r: OracleIr, text: String) -> bool:
	var s := text.strip_edges().trim_suffix(".")
	## (create two 1/1 black Rat creature tokens with "~ can't block," where X is ...: the comma belongs to the sentence around it)
	var out := RegEx.create_from_string(",\" (?=where |and |except )").sub(s, "\", ", true)
	if out != s and r._clause(out):
		return true
	if not s.contains("\"") or s.contains(HERE) or s.to_lower().contains("horsemanship") or _m("\\b(?:when|whenever|if|unless)\\b", s.get_slice("\"", 0)) != null:
		return false
	var quotes: Array = []
	for hit in RegEx.create_from_string("\"([^\"]*)\"").search_all(s):
		var inside := (hit as RegExMatch).get_string(1).strip_edges()
		var comma := "," if inside.ends_with(",") else ""
		quotes.append(inside.trim_suffix(",").trim_suffix("."))
		s = s.replace((hit as RegExMatch).get_string(), HERE + comma)
	if s.contains("\""):
		return false
	s = RegEx.create_from_string(HERE + "(?:,? and |, )" + HERE).sub(s, HERE, true)
	if s.count(HERE) != 1:
		return false
	## What is quoted: rules of combat, or abilities of its own.
	var rules: Array = []
	var says: Array = []
	for q in quotes:
		var rule: Array = CombatWords.rules(str(q).substr(2)) if str(q).begins_with("~ ") and not str(q).contains(". ") else []
		if not rule.is_empty():
			rules.append_array(rule)
		elif OracleIr.quote_reads(str(q)):
			says.append(str(q))
		else:
			return false
	var stand := CombatWords.STAND_IN.to_lower()
	var at := _m("^(.*?)(,? and |, )?" + HERE + "(.*)$", s)
	var before := at.get_string(1).strip_edges()
	var link := at.get_string(2)
	if _m("\\b(?:gains?|has|have)$", before) == null:
		## ("gets +1/+1 and gains trample, haste, and "..."" goes on with the same verb; "gets +2/+2 and "..."" has none)
		if link == "" or _m("\\b(?:gains?|has|have) [a-z, ]+$", before) == null:
			return false
	var said := before + link + (" " if link == "" else "") + stand + at.get_string(3)
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	var before_it := r._effects.duplicate(true)

	var ok := r._clause(said)
	## ("It gains "When ~ dies, draw a card."": no end is named, so it lasts as long as the permanent does, CR 611.2a. Read as if it did end.)
	if not ok and _m("\\b(?:until|for as long as|as long as|this turn|this combat)\\b", said) == null and _m("\\bgains? " + stand + "$", said) != null and says.size() + rules.size() > 0:
		r._effects.clear()
		r._effects.append_array(before_it)
		r._targets.resize(t0)
		## (what a spell still on the stack gains stays with the permanent it becomes, CR 400.7a)
		if r._own_cast or r._spell_trigger:
			if rules.size() > 0 or _m("^(?:~|it|that spell|that creature) gains? " + stand + "$", said) == null or (said.begins_with("~") and not r._own_cast) or not r._other_it and not r._own_cast:
				return false
			r._effects.append({"kind": "SPELL_RIDER", "params": {"rider": {"then": [{"kind": "PUMP", "params": {"self": true, "keywords": [], "grant_text": "\n".join(PackedStringArray(says)), "duration": "PERMANENT"}}]}}})
			return true
		ok = r._clause(said + " until end of turn")

		for i in range(e0, r._effects.size()):
			var given: Dictionary = r._effects[i]
			if str(given["kind"]) != "PUMP" or str((given["params"] as Dictionary).get("duration", "")) != "END_OF_TURN" or (given["params"] as Dictionary).get("keywords") != [CombatWords.STAND_IN]:
				ok = false
				break
			(given["params"] as Dictionary)["duration"] = "PERMANENT"
	if not ok or r._effects.size() <= e0 or not _in_place(r, e0, rules, says):
		## ("It has flying" may have been put into the token made before it)
		r._effects.clear()
		r._effects.append_array(before_it)
		return false
	return true


## The stand-in keyword of the effects from `e0` on becomes what was quoted.
static func _in_place(r: OracleIr, e0: int, rules: Array, says: Array) -> bool:
	var hits := 0
	if str(r._effects.slice(0, e0)).contains(CombatWords.STAND_IN):
		return false
	for i in range(e0, r._effects.size()):
		var fx: Dictionary = r._effects[i]
		var p: Dictionary = fx["params"]
		if not str(fx).contains(CombatWords.STAND_IN):
			continue
		if str(fx["kind"]) != "PUMP" or not (p.get("keywords") is Array) or not (p["keywords"] as Array).has(CombatWords.STAND_IN) or p.has("grant_text"):
			return false
		var kept: Array = (p["keywords"] as Array).filter(func(k: Variant) -> bool: return str(k) != CombatWords.STAND_IN)
		p["keywords"] = kept + rules
		if not says.is_empty():
			p["grant_text"] = "\n".join(PackedStringArray(says))
			## (the ability is there from now on: only for the ones there now, CR 611.2c)
			if p.has("each"):
				p["fixed"] = true
		hits += 1
	return hits > 0
