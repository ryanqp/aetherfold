class_name EtbRules
extends RefCounted

## Lands (and other permanents) that "enter tapped unless ...", read from Oracle text. The zone
## manager asks `tapped_on_entry` as the permanent enters, so it is never untapped by mistake (CR 614.1c).
##
## Rule kinds:
##   REVEAL        "As ~ enters, you may reveal a Mountain or Forest card from your hand. If you don't, ~ enters tapped."
##   CONTROL       "~ enters tapped unless you control a Plains or an Island."
##   MAX_OTHER     "... unless you control two or fewer other lands."
##   MIN_OTHER     "... unless you control two or more other lands."
##   MIN_BASIC     "~ enters tapped unless you control two or more basic lands."
##   REVEAL_OR     "~ enters tapped unless you revealed a Dragon card this way or you control a Dragon."
##   PAY_LIFE      "As ~ enters, you may pay 2 life. If you don't, it enters tapped."
##   NOT_MY_TURN   "~ enters tapped if it's not your turn."
## There is no prompt yet: revealing is free so it always happens when it can; paying life happens
## while you are at PAY_LIFE_FLOOR life or more.

const PAY_LIFE_FLOOR := 8

const NUMBERS := {"one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10}


static func parse(def: CardDefinition) -> Dictionary:
	if def == null or def.oracle_text == "":
		return {}
	var text := OracleIr.normalize(def).to_lower().replace("\n", " ")
	var m := _m("as ~ enters(?: the battlefield)?, you may reveal an? (.+?) cards? from your hand\\. if you don't, (?:~|it) enters(?: the battlefield)? tapped", text)
	if m != null:
		return {"kind": "REVEAL", "types": _types(m.get_string(1))}
	## "As ~ enters, you may reveal a Dragon card from your hand. ~ enters tapped unless you revealed a Dragon card this way or you control a Dragon."
	m = _m("as ~ enters, you may reveal an? ([a-z]+) card from your hand\\. ~ enters tapped unless you revealed an? \\1 card this way or you control an? \\1(?:\\.|$)", text)
	if m != null:
		return {"kind": "REVEAL_OR", "types": _types(m.get_string(1))}
	## "As ~ enters, you may behold a Jace. If you don't, ~ enters tapped." (one you control or one in your hand)
	m = _m("as ~ enters, you may behold an? ([a-z]+)\\. if you don't, (?:~|it) enters tapped", text)
	if m != null:
		return {"kind": "REVEAL_OR", "types": _types(m.get_string(1))}
	m = _m("as ~ enters(?: the battlefield)?, you may pay (\\d+) life\\. if you don't, (?:~|it) enters(?: the battlefield)? tapped", text)
	if m != null:
		return {"kind": "PAY_LIFE", "n": int(m.get_string(1))}
	m = _m("~ enters(?: the battlefield)? tapped unless you control (\\w+) or more basic lands", text)
	if m != null and NUMBERS.has(m.get_string(1)):
		return {"kind": "MIN_BASIC", "n": int(NUMBERS[m.get_string(1)])}
	m = _m("~ enters(?: the battlefield)? tapped unless you control (\\w+) or (fewer|more) other lands", text)
	if m != null and NUMBERS.has(m.get_string(1)):
		return {"kind": "MAX_OTHER" if m.get_string(2) == "fewer" else "MIN_OTHER", "n": int(NUMBERS[m.get_string(1)])}
	## "If you control two or more other lands, ~ enters tapped." (the dungeon lands: Hall of Storm Giants): tapped unless one or
	## fewer other lands.
	m = _m("if you control (\\w+) or more other lands, ~ enters(?: the battlefield)? tapped", text)
	if m != null and NUMBERS.has(m.get_string(1)):
		return {"kind": "MAX_OTHER", "n": int(NUMBERS[m.get_string(1)]) - 1}
	## "~ enters tapped unless you control three or more other Swamps." (Witch's Cottage)
	m = _m("~ enters(?: the battlefield)? tapped unless you control (\\w+) or more other ([a-z]+?)s(?:\\.|$)", text)
	if m != null and NUMBERS.has(m.get_string(1)) and m.get_string(2) != "land":
		return {"kind": "MIN_OTHER_TYPE", "n": int(NUMBERS[m.get_string(1)]), "type": m.get_string(2).substr(0, 1).to_upper() + m.get_string(2).substr(1)}
	## "~ enters tapped unless you have two or more opponents." (Bountiful Promenade, Luxurious Locale ...)
	m = _m("~ enters(?: the battlefield)? tapped unless you have (\\w+) or more opponents", text)
	if m != null and NUMBERS.has(m.get_string(1)):
		return {"kind": "MIN_OPPONENTS", "n": int(NUMBERS[m.get_string(1)])}
	## "~ enters tapped unless a player has 13 or less life." (the Bond lands: Abandoned Campground ...)
	m = _m("~ enters(?: the battlefield)? tapped unless a player has (\\d+) or less life", text)
	if m != null:
		return {"kind": "ANY_LIFE_MAX", "n": int(m.get_string(1))}
	## "~ enters tapped unless your opponents control eight or more lands." (Turbulent Fen and the Zendikar Rising cycle)
	m = _m("~ enters(?: the battlefield)? tapped unless your opponents control (\\w+) or more lands", text)
	if m != null and (NUMBERS.has(m.get_string(1)) or m.get_string(1).is_valid_int()):
		return {"kind": "OPP_LANDS_MIN", "n": int(NUMBERS.get(m.get_string(1), int(m.get_string(1))))}
	if _m("~ enters(?: the battlefield)? tapped (?:if it's not|unless it's) your turn", text) != null:
		return {"kind": "NOT_MY_TURN"}
	## "~ enters tapped unless it's your first, second, or third turn of the game." (Starting Town)
	if _m("~ enters(?: the battlefield)? tapped unless it's your first, second, or third turn of the game", text) != null:
		return {"kind": "EARLY_TURN", "n": 3}
	m = _m("~ enters(?: the battlefield)? tapped unless you control an? (.+?)(?:\\.|$)", text)
	if m != null:
		return {"kind": "CONTROL", "types": _types(m.get_string(1))}
	return {}


## Whether `def` enters tapped for `controller`, given the board as it is just before it arrives.
## `hand` and `battlefield` are arrays of GameObject; `life` is the controller's life. `world`: lowest_life (any player still
## in the game), opponent_lands (lands the controller's opponents control).
static func tapped_on_entry(rule: Dictionary, hand: Array, battlefield: Array, life: int, opponents: int = 1, world: Dictionary = {}) -> bool:
	match str(rule.get("kind", "")):
		"NOT_MY_TURN":
			return not bool(world.get("my_turn", true))
		"EARLY_TURN":
			return not bool(world.get("my_turn", true)) or int(world.get("turns_taken", 1)) > int(rule.get("n", 3))
		"ANY_LIFE_MAX":
			return int(world.get("lowest_life", life)) > int(rule.get("n", 0))
		"OPP_LANDS_MIN":
			return int(world.get("opponent_lands", 0)) < int(rule.get("n", 0))
		"MIN_OTHER_TYPE":
			var have := 0
			for o in battlefield:
				var obj := o as GameObject
				if obj != null and obj.definition is CardDefinition and (obj.definition as CardDefinition).type_line.contains(str(rule.get("type", "?"))):
					have += 1
			return have < int(rule.get("n", 0))
		"MIN_OPPONENTS":
			return opponents < int(rule.get("n", 0))
		"REVEAL":
			return not _any_has(hand, rule.get("types", []))
		"REVEAL_OR":
			return not _any_has(hand, rule.get("types", [])) and not _any_has(battlefield, rule.get("types", []))
		"CONTROL":
			return not _any_has(battlefield, rule.get("types", []))
		"MAX_OTHER":
			return _count_lands(battlefield) > int(rule.get("n", 0))
		"MIN_OTHER":
			return _count_lands(battlefield) < int(rule.get("n", 0))
		"MIN_BASIC":
			return _count_basic_lands(battlefield) < int(rule.get("n", 0))
		"PAY_LIFE":
			return life < PAY_LIFE_FLOOR
	return false


static func _count_basic_lands(objs: Array) -> int:
	var n := 0
	for o in objs:
		var obj := o as GameObject
		if obj != null and obj.definition is CardDefinition and (obj.definition as CardDefinition).is_basic_land():
			n += 1
	return n


static func _any_has(objs: Array, types: Array) -> bool:
	for o in objs:
		var obj := o as GameObject
		if obj == null or not (obj.definition is CardDefinition):
			continue
		var tl := (obj.definition as CardDefinition).type_line
		for t in types:
			if tl.contains(str(t)):
				return true
	return false


static func _count_lands(objs: Array) -> int:
	var n := 0
	for o in objs:
		var obj := o as GameObject
		if obj != null and obj.definition is CardDefinition and (obj.definition as CardDefinition).is_land():
			n += 1
	return n


## "mountain or forest" / "plains or an island" / "basic land" -> ["Mountain", "Forest"] ...
static func _types(list_text: String) -> Array:
	var out: Array = []
	for part in list_text.replace(", or ", ",").replace(" or ", ",").split(","):
		var w := str(part).strip_edges()
		for article in ["an ", "a "]:
			if w.begins_with(article):
				w = w.substr(article.length())
		if w == "basic land":
			out.append("Basic")
		elif w != "":
			out.append(w.substr(0, 1).to_upper() + w.substr(1))
	return out


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)
