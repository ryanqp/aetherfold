extends RefCounted
## What the text says one creature may, can't or must do in combat ("can't be blocked by creatures with flying", "must be blocked if able",
## "can't attack you"), plus the few rules of the same shape about it elsewhere ("can't be sacrificed", "can't be the target of spells").
## Each is a keyword written in plain words ("Can't be blocked by creatures with flying"), so everything that gives keywords gives these too:
## statics, PUMP effects, Auras. rules() reads the words, parse() says what such a keyword means, CombatRules enforces it.
## No class_name: preload it (CombatWords).

## The real keyword standing in for the rule while the rest of the sentence is read.
const STAND_IN := "Horsemanship"

## [the words, the rules they are]
const PLAIN := [
	["can't be blocked", ["Unblockable"]],
	["can't attack", ["Can't attack"]],
	["can't block", ["Can't block"]],
	["can't (?:attack or block|block or attack)", ["Can't attack", "Can't block"]],
	["can't be blocked by more than one creature", ["Can't be blocked by more than one creature"]],
	["can't be blocked by creatures with (?:greater power|power greater than (?:its|~'s) power)", ["Can't be blocked by creatures with greater power"]],
	["can't be blocked unless all creatures defending player controls block it", ["Can't be blocked unless every creature blocks it"]],
	["can't attack you", ["Can't attack you"]],
	["can't attack you or (?:planeswalkers|permanents) you control", ["Can't attack you or your planeswalkers"]],
	["can't attack planeswalkers you control", ["Can't attack your planeswalkers"]],
	["can't attack you or block creatures you control", ["Can't attack you", "Can't block creatures you control"]],
	["can't attack its owner", ["Can't attack its owner"]],
	["can't attack its owner or planeswalkers its owner controls", ["Can't attack its owner or their planeswalkers"]],
	["can't attack alone", ["Can't attack alone"]],
	["can't block alone", ["Can't block alone"]],
	["can't attack or block alone", ["Can't attack alone", "Can't block alone"]],
	["can only attack alone", ["Can only attack alone"]],
	["must be blocked(?: each combat)? if able", ["Must be blocked"]],
	["blocks?(?: each (?:combat|turn))? if able", ["Must block"]],
	["attacks?(?: each (?:combat|turn))? if able", ["Must attack"]],
	["attacks? or blocks? each (?:combat|turn) if able", ["Must attack or block"]],
	["can attack as though (?:it|they) didn't have defender", ["Can attack despite defender"]],
	["can attack as though (?:it|they) had haste", ["Can attack as though it had haste"]],
	["can assign (?:its|their) combat damage as though (?:it|they) weren't blocked", ["Can assign damage as though unblocked"]],
	["assigns? combat damage equal to (?:its|their) toughness rather than (?:its|their) power", ["Deals combat damage by toughness"]],
	["assigns? no combat damage", ["Assigns no combat damage"]],
	["can block any number of creatures", ["Can block any number of creatures"]],
	["can block creatures with shadow as though (?:they didn't have|it had|they had) shadow", ["Can block creatures with shadow"]],
	["can block creatures with landwalk abilities as though they didn't have those abilities", ["Can block creatures with landwalk"]],
	["can't be sacrificed", ["Can't be sacrificed"]],
	["must be blocked by all creatures able to block (?:it|them)", ["Must be blocked by all"]],
	["can't become untapped", ["Can't become untapped"]],
	["can't have counters put on (?:it|them)", ["Can't have counters put on it"]],
	["(?:is|are) goaded", ["Goaded"]],
	["can't block creatures with power greater than (?:~'s|its|their) power", ["Can't block stronger creatures"]],
	["can't attack a player it has already attacked this turn", ["Can't attack the same player twice"]],
	["can't be equipped", ["Can't be equipped"]],
	["can't be enchanted", ["Can't be enchanted"]],
	["can't be enchanted by other auras", ["Can't be enchanted by other Auras"]],
	["can't be equipped or enchanted|can't be enchanted or equipped", ["Can't be equipped", "Can't be enchanted"]],
	["can't be turned face up", ["Can't be turned face up"]],
	["can block as though (?:it|they) were untapped", ["Can block while tapped"]],
	["must be blocked by two or more creatures if able", ["Must be blocked by two or more"]],
	["can't phase out", ["Can't phase out"]],
	["must be blocked by exactly one creature if able", ["Must be blocked", "Can't be blocked by more than one creature"]],
	["can't attack, block, or crew vehicles", ["Can't attack", "Can't block", "Can't crew"]],
	["can't crew vehicles", ["Can't crew"]],
	["can't attack, block, or transform", ["Can't attack", "Can't block", "Can't transform"]],
	["can't transform", ["Can't transform"]],
	["(?:doesn't|don't) untap during (?:your|its controller's|their controllers') untap steps?", ["Doesn't untap"]],
]

## Where a rule's words begin in a sentence.
const START := "(?:(?:is|are) goaded|(?:doesn't|don't) untap during (?:your|its|their)|assigns? no combat damage|can be blocked as though|can't be blocked|can't attack|can't block|can't be sacrificed|can't become untapped|can't have counters|can't be the target of|can't be equipped|can't be enchanted|can't be turned face up|must be blocked|blocks? (?:each|this)|attacks? (?:each|this)|attacks? or blocks? each|can block|can attack (?:this turn )?as though|can only attack alone|can assign (?:its|their) combat|assigns? combat damage equal)"

const COLORS := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}

static var _parsed: Dictionary = {}
static var _groups: Dictionary = {}
static var _printed: Dictionary = {}


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func is_rule(kw: String) -> bool:
	return kw == "Unblockable" or kw == "Goaded" or kw == "Doesn't untap" or kw.begins_with("Can't ") or kw.begins_with("Must ") or kw.begins_with("Can ") or kw.begins_with("Deals combat damage by") \
			or kw.begins_with("Assigns ")


## The rules a phrase is ("can't be blocked except by Walls", "can't block and can't be blocked"), [] when one isn't understood.
static func rules(phrase: String) -> Array:
	var p := phrase.strip_edges().trim_suffix(".")
	var one := _one_rule(p)
	if not one.is_empty() or not (p.contains(" and ") or p.contains(", ")):
		return one
	var all: Array = []
	for part in p.replace(", and ", "|").replace(" and ", "|").replace(", ", "|").split("|", false):
		var more := _one_rule(RegEx.create_from_string("(?i)^(?:it|they|~) ").sub(str(part), ""))
		if more.is_empty():
			return []
		all.append_array(more)
	return all


## "{3}", "{W/P}", "1 life", "{1} for each +1/+1 counter on it", "{X} for each of those creatures, where X is the number of enchantments you
## control" -> the price as it stands in a rule ("" when it isn't understood). An amount to count stays in it as JSON until settle().
static func _price(words: String) -> String:
	var w := words.strip_edges()
	var x: Variant = null
	var amount := _m("^(.+?),? where x is (.+)$", w)
	if amount != null:
		w = amount.get_string(1)
		if _m("^the number of counters on (?:that creature|it)$", amount.get_string(2)) != null:
			x = "per counter"
		else:
			x = OracleIr.new()._amount_phrase(amount.get_string(2))
			if x == null or (x is Dictionary and (x as Dictionary).is_empty()):
				return ""
	w = RegEx.create_from_string("(?i) for each (?:of (?:those creatures|them)|(?:attacking |blocking )?creatures? they control(?: that's (?:attacking|blocking)(?: you| it| a planeswalker you control)?(?: or (?:a )?planeswalkers? you control)?)?|attacking creature|blocking creature)$").sub(w, "")
	if _m("^\\{x\\}$", w) != null:
		if x is String:
			return "{1} " + str(x)
		return "{X}=" + JSON.stringify({"expr": "X"} if x == null else x)
	if x != null:
		return ""
	var m := _m("^\\{1\\} for each (?:([^ ]+) )?counters? on (?:it|~|that creature)$", w)
	if m != null:
		return "{1} per %scounter" % ("" if m.get_string(1) == "" else m.get_string(1).to_lower() + " ")
	m = _m("^\\{1\\} for each (.+)$", w)
	if m != null:
		var n: Variant = OracleIr.new()._amount_phrase("the number of " + _many(m.get_string(1)))
		return "" if n == null or (n is Dictionary and (n as Dictionary).is_empty()) else "{X}=" + JSON.stringify(n)
	if _m("^(?:\\{(?:\\d+|[WUBRG](?:/P)?)\\})+$", w) != null:
		return w
	m = _m("^(\\w+) life$", w)
	return "%d life" % _num(m.get_string(1)) if m != null and _num(m.get_string(1)) > 0 else ""


## "card in your hand" -> "cards in your hand"
static func _many(one: String) -> String:
	var words := one.split(" ")
	words[0] = words[0] + ("" if words[0].ends_with("s") else "s")
	return " ".join(words)


static func _one_rule(p: String) -> Array:
	## "can't attack you unless their controller pays {2} for each creature they control that's attacking you"
	var toll := _m("^can't (attack or block|attack|block|be blocked)( you(?: or planeswalkers you control)?| planeswalkers you control| creatures .+?)? unless (?:its controller|their controller|you|defending player|that player|they) pays? (.+)$", p)
	if toll != null:
		var price := _price(toll.get_string(3))
		var whom := toll.get_string(2).to_lower().replace(" you or planeswalkers you control", " you or your planeswalkers").replace(" planeswalkers you control", " your planeswalkers")
		var acts: Array = toll.get_string(1).to_lower().split(" or ")
		if price == "" or (whom.begins_with(" creatures") and (acts != ["block"] or group(_no_side(whom.strip_edges())).is_empty())) or (whom.begins_with(" you") and acts != ["attack"]):
			return []
		return acts.map(func(a: String) -> String: return "Can %s%s only for %s" % [a, whom, price])
	## "can't attack unless at least two other creatures attack", "... unless a creature with greater power also attacks"
	var along := _m("^can't (attack or block|attack|block) unless (?:at least (\\w+) other creatures|an? (.+?) also) (?:attacks?|blocks?|attacks? or blocks?)$", p)
	if along != null:
		var with_n := _num(along.get_string(2)) if along.get_string(2) != "" else 0
		if with_n <= 0 and along.get_string(3) != "creature with greater power" and group(along.get_string(3) + "s").is_empty():
			return []
		return Array(along.get_string(1).to_lower().split(" or ")).map(func(a: String) -> String: return "Can't %s without %s" % [a, ("%d others" % with_n) if with_n > 0 else "a " + along.get_string(3)])
	for pair in PLAIN:
		if _m("^(?:%s)$" % str(pair[0]), p) != null:
			return (pair[1] as Array).duplicate()
	## "Creatures with islandwalk can be blocked as though they didn't have islandwalk." (Undertow)
	var seen := _m("^can be blocked as though (?:it|they) didn't have (land|plains|island|swamp|mountain|forest)walk$", p)
	if seen != null:
		return ["Can be blocked despite %swalk" % seen.get_string(1).to_lower()]
	var m := _m("^can block an additional (?:([a-z-]+) )?creatures?(?: each combat)?$", p)
	if m != null:
		var n := 1 if m.get_string(1) == "" else (99 if m.get_string(1) == "ninety-nine" else _num(m.get_string(1)))
		return ["Can block %d more" % n] if n > 0 else []
	m = _m("^can't be blocked except by ([a-z]+|\\d+) or more creatures$", p)
	if m != null:
		var need := _num(m.get_string(1))
		return ["Can't be blocked except by %d or more creatures" % need] if need > 0 else []
	## "can block Dragons as though it had reach"
	m = _m("^can block (.+?) as though (?:it|they) had reach$", p)
	if m != null:
		return ["Can block as though reach " + m.get_string(1)] if not group(m.get_string(1)).is_empty() else []
	## "can't attack unless you sacrifice two Islands", "... unless their controller sacrifices a land of their choice for each green creature
	## they control that's attacking"
	m = _m("^can't attack unless (?:you|its controller|their controller) sacrifices? (an?|two|three|four) (.+?)(?: of their choice)?(?: for each .+? they control that's attacking)?$", p)
	if m != null:
		var of := m.get_string(2) if m.get_string(2).ends_with("s") else m.get_string(2) + "s"
		return ["Can attack only by sacrificing %d %s" % [_num(m.get_string(1)) if not m.get_string(1).to_lower() in ["a", "an"] else 1, of]] if not group(of).is_empty() else []
	m = _m("^must be blocked by (an?) ([a-z' -]+) if able$", p)
	if m != null:
		return ["Must be blocked by %s %s" % [m.get_string(1), m.get_string(2)]] if not group(m.get_string(2) + "s").is_empty() else []
	m = _m("^(can't be blocked (?:except )?by|can't block|can block only) (.+)$", p)
	if m != null:
		var who := m.get_string(2)
		if who.contains(" more than ") or group(_no_side(who)).is_empty():
			return []
		return [m.get_string(1).left(1).to_upper() + m.get_string(1).substr(1).to_lower() + " " + who]
	m = _m("^can't be the targets? of (.+)$", p)
	if m != null and not _targeting(m.get_string(1)).is_empty():
		return ["Can't be the target of " + m.get_string(1)]
	return []


static func _num(w: String) -> int:
	var words := ["", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
	return int(w) if w.is_valid_int() else maxi(0, words.find(w.to_lower()))


## "creatures you control" -> "creatures": whose they are is kept apart (parse).
static func _no_side(who: String) -> String:
	return RegEx.create_from_string("(?i) (?:you control|your opponents control|seat \\d+ controls|not seat \\d+ controls)$").sub(who, "")


## "creatures with power 2 or less and/or Walls", "Slivers", "black creatures" -> a query, {} when it isn't understood.
static func group(who: String) -> Dictionary:
	var p := who.strip_edges().to_lower()
	if _groups.has(p):
		return _groups[p]
	var out := {}
	if p == "creatures that don't have a name":
		## (only what's face down has none, CR 708.2a)
		out = {"type": "creature", "face_down": true}
	elif p.ends_with(" the monarch controls"):
		var theirs := group(p.trim_suffix(" the monarch controls"))
		if not theirs.is_empty():
			out = theirs.duplicate(true)
			out["of_monarch"] = true
	elif not (p.contains(" and/or ") or (p.contains(", ") and p.contains(" and "))):
		out = OracleIr.new()._event_subject(p, false)
		if not out.is_empty() and not OracleIr.words_known(out):
			out = {}
	else:
		var any: Array = []
		for part in p.replace(", and/or ", "|").replace(" and/or ", "|").replace(", and ", "|").replace(" and ", "|").replace(", ", "|").split("|", false):
			var one := group(str(part))
			if one.is_empty():
				any = []
				break
			any.append(one)
		if not any.is_empty():
			out = {"any": any}
	_groups[p] = out
	return out


## "white spells or abilities from white sources", "abilities your opponents control" -> [{abilities, opp, query}], [] when not understood.
static func _targeting(what: String) -> Array:
	var w := what.strip_edges()
	const QUALITY := "([a-z]+(?: or [a-z]+)*)"
	const OPP := "( your opponents control)?"
	var out: Array = []
	var m := _m("^(?:%s )?spells%s(?: or (?:(abilities)(?: from %s sources)?%s))?$" % [QUALITY, OPP, QUALITY, OPP], w)
	if m != null:
		var all_opp := m.get_string(2) != "" or (m.get_string(5) != "" and m.get_string(4) == "")
		out.append({"abilities": false, "opp": all_opp, "query": m.get_string(1)})
		if m.get_string(3) != "":
			out.append({"abilities": true, "opp": m.get_string(5) != "", "query": m.get_string(4)})
	else:
		m = _m("^abilities(?: from %s sources)?%s$" % [QUALITY, OPP], w)
		if m == null:
			return []
		out.append({"abilities": true, "opp": m.get_string(2) != "", "query": m.get_string(1)})
	for part in out:
		var any: Array = []
		for word in str(part["query"]).to_lower().split(" or ", false):
			if COLORS.has(word):
				any.append({"color": COLORS[word]})
			elif COLORS.has(str(word).trim_prefix("non")):
				any.append({"not_color": COLORS[str(word).trim_prefix("non")]})
			elif word in ["artifact", "creature", "enchantment", "instant", "sorcery", "land", "planeswalker"]:
				any.append({"type": word})
			elif SubtypeDb.canonical(word) != "":
				any.append({"subtype": SubtypeDb.canonical(word)})
			else:
				return []
		part["query"] = {} if any.is_empty() else (any[0] if any.size() == 1 else {"any": any})
	return out


## What a rule keyword means: one key each, see CombatRules. {} for any other keyword.
static func parse(kw: String) -> Dictionary:
	if _parsed.has(kw):
		return _parsed[kw]
	var out := {}
	match kw:
		"Unblockable":
			out = {"no_block": true}
		"Goaded":
			out = {"goaded": true}
		"Can't attack":
			out = {"no_attack": true}
		"Can't block":
			out = {"cant_block": true}
		"Can't be blocked by more than one creature":
			out = {"one_blocker": true}
		"Can't be blocked by creatures with greater power":
			out = {"not_by_stronger": true}
		"Can't block stronger creatures":
			out = {"wont_block_stronger": true}
		"Can't attack the same player twice":
			out = {"no_attack_again": true}
		"Can't be equipped":
			out = {"no_equip": true}
		"Can't be enchanted":
			out = {"no_enchant": "ANY"}
		"Can't be enchanted by other Auras":
			out = {"no_enchant": "OTHERS"}
		"Can't become enchanted":
			out = {"no_new_enchant": true}
		"Can't change hands":
			out = {"no_steal": true}
		"Can't be turned face up":
			out = {"no_turn_up": true}
		"Can block while tapped":
			out = {"block_tapped": true}
		"Can't be blocked unless every creature blocks it":
			out = {"all_block": true}
		"Can't attack its owner":
			out = {"no_attack_owner": true}
		"Can't attack its owner or their planeswalkers":
			out = {"no_attack_owner": true, "reach": "BOTH"}
		"Can't attack alone", "Can only attack alone", "Can't block alone":
			out = {{"Can't attack alone": "not_lone_attacker", "Can only attack alone": "lone_attacker", "Can't block alone": "not_lone_blocker"}[kw]: true}
		"Must be blocked":
			out = {"must_be_blocked": {}}
		"Must be blocked by two or more":
			out = {"block_crowd": 2}
		"Can't phase out":
			out = {"no_phase": true}
		"Must attack a player":
			out = {"must": "attack", "at_players": true}
		"Must block", "Must attack", "Must attack or block":
			out = {"must": kw.substr(5)}
		"Can attack despite defender":
			out = {"ignores_defender": true}
		"Can attack as though it had haste":
			out = {"as_haste": true}  ## (RulesEngine._legal_attacker_ids asks for the word)
		"Can assign damage as though unblocked", "Assigns damage as though unblocked":
			out = {"past_blockers": true}  ## (RulesEngine._assigns_as_unblocked asks for the word)
		"May strike a creature unblocked":
			out = {"strikes_creature": true}  ## (RulesEngine._combat_damage_prepare asks for the word)
		"Can't block creatures with power at least its toughness":
			out = {"wont_block_tougher": true}
		"Deals combat damage by toughness":
			out = {"by_toughness": true}
		"Assigns no combat damage":
			out = {"no_damage": true}
		"Can block any number of creatures":
			out = {"more_blocks": 99}
		"Can block creatures with shadow", "Can block creatures with landwalk":
			out = {"blocks_despite": kw.get_slice(" with ", 1)}
		"Can be blocked despite landwalk", "Can be blocked despite plainswalk", "Can be blocked despite islandwalk", "Can be blocked despite swampwalk", \
				"Can be blocked despite mountainwalk", "Can be blocked despite forestwalk":
			out = {"walk_off": kw.get_slice(" despite ", 1).trim_suffix("walk")}
		"Can't be sacrificed":
			out = {"no_sacrifice": true}
		"Must be blocked by all":
			out = {"lure": true}
		"Can't become untapped":
			out = {"no_untap": true}
		"Doesn't untap":
			out = {"stays_tapped": true}
		"Can't have counters put on it":
			out = {"no_counters": true}
		"Can't crew":
			out = {"no_crew": true}
		## ("attacks a player other than you if able": with two seats there is no one else, CR 508.1d)
		"Attacks others":
			out = {"others": true}
		"Can't transform":
			out = {"no_transform": true}
		_:
			var m := _m("^Can block (\\d+) more$", kw)
			if m != null:
				out = {"more_blocks": int(m.get_string(1))}
			m = _m("^Can block as though reach (.+)$", kw)
			if m != null:
				out = {"reach_for": group(m.get_string(1))}
			m = _m("^Must be blocked by all (.+)$", kw)
			if m != null:
				out = {"lure_by": group(m.get_string(1))}
			m = _m("^Can attack only by returning (\\d+) (.+)$", kw)
			if m != null:
				out = {"toll": {"on": "attack", "seat": -1, "mana": "", "life": 0, "per": "", "query": {}, "sac": {"n": int(m.get_string(1)), "q": group(m.get_string(2)), "back": true}}}
			m = _m("^Can (attack|block) only by tapping (\\d+) (.+)$", kw)
			if m != null:
				out = {"toll": {"on": m.get_string(1).to_lower(), "seat": -1, "mana": "", "life": 0, "per": "", "query": {}, "sac": {"n": int(m.get_string(2)), "q": group(m.get_string(3)), "tap": true}}}
			m = _m("^Can attack only by sacrificing (\\d+) (.+)$", kw)
			if m != null:
				out = {"toll": {"on": "attack", "seat": -1, "mana": "", "life": 0, "per": "", "query": {}, "sac": {"n": int(m.get_string(1)), "q": group(m.get_string(2))}}}
			if out.is_empty():
				var reach := "BOTH" if kw.contains(" or its planeswalkers only ") else ("WALKERS" if kw.contains(" planeswalkers of seat ") else "")
				m = _m("^Can (attack|block|be blocked)(?: seat (\\d+)| (creatures .+?))? only for (\\S+?|\\d+ life)(?: per (?:(\\S+) )?(counter))?$",
					kw.replace(" or its planeswalkers only ", " only ").replace(" planeswalkers of seat ", " seat "))
				if m != null:
					var toll := {"on": {"attack": "attack", "block": "block", "be blocked": "blocked"}[m.get_string(1).to_lower()], "seat": -1 if m.get_string(2) == "" else int(m.get_string(2)),
						"mana": "" if m.get_string(4).ends_with(" life") else m.get_string(4), "life": int(m.get_string(4)) if m.get_string(4).ends_with(" life") else 0,
						"per": "" if m.get_string(6) == "" else ("*" if m.get_string(5) == "" else m.get_string(5)), "query": {}}
					if reach != "":
						toll["reach"] = reach
					if m.get_string(3) != "":
						toll["query"] = (parse("Can't block " + m.get_string(3)) as Dictionary).get("wont_block", {})
					if m.get_string(3) == "" or not (toll["query"] as Dictionary).is_empty():
						out = {"toll": toll}
			if out.is_empty():
				m = _m("^Can't (attack|block) without (?:(\\d+) others|a (.+))$", kw)
				if m != null:
					var stronger := m.get_string(3).to_lower() == "creature with greater power"
					out = {"company": {"on": m.get_string(1).to_lower(), "n": maxi(1, int(m.get_string(2))), "stronger": stronger, "query": {} if m.get_string(3) == "" or stronger else group(m.get_string(3) + "s")}}
			if out.is_empty():
				m = _m("^Can't be blocked except by (\\d+) or more creatures$", kw)
				if m != null:
					out = {"min_blockers": int(m.get_string(1))}
			if out.is_empty():
				m = _m("^Must attack seat (\\d+)( or its planeswalkers)?$", kw)
				if m != null:
					out = {"must": "attack", "at": int(m.get_string(1))}
					if m.get_string(2) != "":
						out["reach"] = "BOTH"
			if out.is_empty():
				m = _m("^Can't attack (\\S+) planeswalkers of seat (\\d+)$", kw)
				if m != null:
					out = {"no_attack_seat": int(m.get_string(2)), "reach": "WALKERS", "walker": m.get_string(1)}
				m = _m("^Can't attack (planeswalkers of )?seat (\\d+)( or its planeswalkers)?$", kw)
				if m != null:
					out = {"no_attack_seat": int(m.get_string(2))}
					if m.get_string(1) + m.get_string(3) != "":
						out["reach"] = "WALKERS" if m.get_string(1) != "" else "BOTH"
			if out.is_empty():
				m = _m("^Must be blocked by an? (.+)$", kw)
				if m != null:
					out = {"must_be_blocked": group(m.get_string(1) + "s")}
			if out.is_empty():
				m = _m("^Can't be the target of (.+)$", kw)
				if m != null:
					out = {"no_target": _targeting(m.get_string(1))}
			if out.is_empty():
				m = _m("^(Can't be blocked except by|Can't be blocked by|Can't block|Can block only) (.+)$", kw)
				if m != null:
					var q := group(_no_side(m.get_string(2)))
					var side := _m(" (not )?seat (\\d+) controls$", m.get_string(2))
					if side != null and not q.is_empty():
						q = q.duplicate(true)
						q["not_controller_id" if side.get_string(1) != "" else "controller_id"] = int(side.get_string(2))
					if not q.is_empty():
						out = {{"can't be blocked except by": "only_by", "can't be blocked by": "not_by", "can't block": "wont_block", "can block only": "only_blocks"}[m.get_string(1).to_lower()]: q}
	_parsed[kw] = out
	return out


## A rule given by something `seat` controls: "you" in it is that player.
static func settle(kw: String, seat: int, src: GameObject = null) -> String:
	var s := kw.replace(" attack your planeswalkers", " attack planeswalkers of seat %d" % seat).replace(" or your planeswalkers", " or its planeswalkers")
	## "... can't attack Jaces you control"
	s = RegEx.create_from_string("^Can't attack your ([A-Z][a-z]+) planeswalkers$").sub(s, "Can't attack $1 planeswalkers of seat %d" % seat)
	s = s.replace("Can't attack you", "Can't attack seat %d" % seat).replace("Can attack you ", "Can attack seat %d " % seat)
	## (a price that counts something: what it is now)
	var counted := s.find("{X}=")
	if counted >= 0:
		var gs: GameState = src.game.get_ref() as GameState if src != null and src.game != null else null
		var n := int(gs.zones.amount_fn.call(src, JSON.parse_string(s.substr(counted + 4)))) if gs != null and gs.zones.amount_fn.is_valid() else 0
		s = s.left(counted) + "{%d}" % maxi(0, n)
	s = RegEx.create_from_string(" you control(?=$| only for )").sub(s, " seat %d controls" % seat)
	## "All creatures attack enchanted creature's controller each combat if able.", "... attack enchanted player ..."
	if s.begins_with("Must attack enchanted "):
		var on: GameObject = (src.game.get_ref() as GameState).objects.get(src.attached_to) if src != null and src.game != null and src.game.get_ref() != null else null
		var foe := on.controller_id if on != null and s.ends_with("'s controller") else (TargetingManager.decode_player(src.attached_to) if src != null and s.ends_with(" player") else -1)
		return "Must attack seat %d" % foe if foe >= 0 else ""
	return s if s.begins_with("Can't be the target of ") else RegEx.create_from_string(" your opponents control$").sub(s, " not seat %d controls" % seat)


## The rules printed on the card as lines of their own ("~ can't block.").
static func printed(def: CardDefinition) -> Array:
	var id := def.get_instance_id()
	if _printed.has(id) and str(_printed[id][0]) == def.oracle_text:
		return _printed[id][1]
	var out: Array = []
	## (without the label in front: "Berzerker — ~ attacks or blocks each combat if able.")
	for raw in OracleIr.normalize(def).split("\n"):
		out.append_array(line_rules(OracleIr.strip_ability_word(str(raw).strip_edges())))
	_printed[id] = [def.oracle_text, out]
	return out


static func line_rules(line: String) -> Array:
	var m := _m("^(?:~|this token|this creature) (" + START + ".*)\\.$", line.strip_edges())
	if m == null or m.get_string(1).contains(" as long as ") or m.get_string(1).contains(". ") or m.get_string(1).contains("{X}"):
		return []
	if m.get_string(1).contains(" this turn") and not m.get_string(1).ends_with("already attacked this turn"):
		return []
	return rules(m.get_string(1))


## What was read about the stand-in, with the rules in its place; {n: how many places}.
static func _swapped(v: Variant, by: Array, count: Dictionary) -> Variant:
	if v is Array:
		var out: Array = []
		for x in v:
			if x is String and x == STAND_IN:
				out.append_array(by)
				count["n"] = int(count.get("n", 0)) + 1
			else:
				out.append(_swapped(x, by, count))
		return out
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _swapped(v[k], by, count)
		return d
	return v


## "Enchanted creature can't attack you or planeswalkers you control.", "As long as ~ is equipped, it must be blocked if able.",
## "Creatures you control with power 1 or less can't be blocked." -> the STATIC abilities, [] when it isn't one or isn't understood.
## `asked`: also for "~ can't block.", a line that needs no ability of its own (printed()).
static func line(def: CardDefinition, text: String, asked: bool = false) -> Array:
	var s := text.strip_edges().trim_suffix(".")
	if s.contains("\"") or s.contains(":") or s.contains("—") or s.contains(". ") or s.to_lower().contains("horsemanship") \
			or _m("\\b(?:when|whenever|at the|until|this turn|this combat)\\b", s) != null:
		return []
	var m := _m("^(as long as [^,]+, )?(.+?) (" + START + ".*)$", s)
	if m == null or _m("\\b(?:gets?|gains?|has|have|loses?) ", m.get_string(2)) != null or (not asked and not line_rules(text).is_empty()):
		return []
	var said := m.get_string(3)
	var lead := m.get_string(1)
	var who := m.get_string(2)
	var tail := _m("^(.+?) (?:as long as|if) (?!able)(.+)$", said)
	if tail != null:
		if lead != "":
			return []
		said = tail.get_string(1)
		## ("Enchanted creature can't be blocked as long as it's attacking alone": the creature it's said of)
		var about := tail.get_string(2)
		about = RegEx.create_from_string("^(?:it|he|she)'s ").sub(about, who.to_lower() + " is ")
		about = RegEx.create_from_string("^(?:its|his|her) ").sub(about, who.to_lower() + "'s ")
		about = RegEx.create_from_string("^(?:it|he|she) ").sub(about, who.to_lower() + " ")
		lead = "As long as %s, " % about
	var by := rules(said)
	if by.is_empty():
		return []
	for verb in ["has", "have"]:
		var subject := who
		if verb == "have" and who.to_lower() == "creatures":
			subject = "all creatures"
		if lead == "":
			subject = subject.left(1).to_upper() + subject.substr(1)
		var read: Array = OracleIr.new()._read_line(def, "%s%s %s %s." % [lead, subject, verb, STAND_IN.to_lower()])
		if read.is_empty() or str(read).contains("NOTE_UNREAD") or not OracleIr.words_known(read) or read.any(func(ab: Dictionary) -> bool: return str(ab.get("kind", "")) != "STATIC"):
			continue
		var count := {}
		var out: Array = _swapped(read, by, count)
		if int(count.get("n", 0)) == read.size():
			return out
	## ("~ can't attack unless you control another artifact": the half before the condition, IfWords)
	return [OracleIr._st({"scope": "SELF", "keywords": by})] if asked and who == "~" and lead == "" else []


## A sentence of an effect: "Target creature can't be blocked this turn except by Walls.", "It gets +2/+2 until end of turn and must be blocked
## this turn if able." The reader's effects and targets hold it when true.
static func sentence(r: OracleIr, text: String) -> bool:
	var s := text.strip_edges().trim_suffix(".")
	if s.contains("\"") or s.contains(":") or s.to_lower().contains("horsemanship"):
		return false
	var span := ""
	for d in ["until end of turn, ", "this turn, ", "until your next turn, "]:
		if s.to_lower().begins_with(str(d)):
			span = " until your next turn" if str(d).contains("next") else " until end of turn"
			s = s.substr(str(d).length())
	var m := _m("^(.*?)\\b(" + START + ".*)$", s)
	if m == null:
		return false
	var before := m.get_string(1).strip_edges()
	var said := m.get_string(2)
	var rest := _m("^(.+?),? and (you .+|scry .+)$", said)
	if rest != null:
		said = rest.get_string(1)
	var combat := said.contains(" this combat")
	for d2 in [[" each combat this turn", " until end of turn"], [" this turn", " until end of turn"], [" this combat", " until end of turn"], [" until end of turn", " until end of turn"],
			[" until your next turn", " until your next turn"]]:
		if said.contains(str(d2[0])):
			said = said.replace(str(d2[0]), "")
			span = d2[1]
	var by := rules(said)
	if by.is_empty():
		return false
	var joined := _m("^(.+?),? and$", before)
	if joined != null:
		before = joined.get_string(1)
		if before.contains(" until end of turn"):
			before = before.replace(" until end of turn", "")
			span = " until end of turn" if span == "" else span
			if span != " until end of turn" or combat:
				return false
	if span == "" or before == "" or _m("^(?:when|whenever|if|unless)\\b", before) != null:
		return false
	var ways: Array = []
	if joined != null:
		ways = ["%s and %s" % [before, STAND_IN.to_lower()]] if _m("\\bgains? [a-z ,]+$", before) != null else ["%s and gains %s" % [before, STAND_IN.to_lower()], "%s and gain %s" % [before, STAND_IN.to_lower()]]
	else:
		ways = ["%s gains %s" % [before, STAND_IN.to_lower()], "%s gain %s" % [before, STAND_IN.to_lower()]]
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	for way in ways:
		if r._clause(str(way) + span) and r._effects.size() > e0:
			var count := {}
			var added: Array = _swapped(r._effects.slice(e0), by, count)
			if int(count.get("n", 0)) > 0:
				var those := _m("^(?:they|those|each of (?:them|those))\\b", before) != null
				for fx in added:
					## ("... can't be blocked by creatures that player controls": which player that is, settled as it happens)
					if str((fx as Dictionary).get("kind", "")) == "PUMP" and str((fx["params"] as Dictionary).get("keywords", [])).contains(" that player controls"):
						var them := OracleIr.AboutWords._whose(r)
						if them == "":
							return false
						(fx["params"] as Dictionary)["seat_of"] = "TRIGGER_PLAYER" if them == "EVENT_CONTROLLER" else them
					if str((fx as Dictionary).get("kind", "")) == "PUMP":
						if combat:
							(fx["params"] as Dictionary)["duration"] = "END_OF_COMBAT"
						if those and (fx["params"] as Dictionary).has("each"):
							(fx["params"] as Dictionary)["fixed"] = true
				r._effects.resize(e0)
				r._effects.append_array(added)
				return rest == null or r._clause(rest.get_string(2))
		r._effects.resize(e0)
		r._targets.resize(t0)
	return false
