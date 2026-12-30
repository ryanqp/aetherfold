extends RefCounted

## Reads what cards say a permanent is or becomes: "Nonbasic lands are Mountains.", "Enchanted land is a 2/2 blue Elemental creature with
## flying. It's still a land.", "All creatures are black.", "Target land becomes a Swamp until end of turn." The changes are the keys of
## engine/layers/type_changes.gd, with base_pt and keywords next to them. OracleIr calls attached / group_line / effect.

const TypeChanges := preload("res://engine/layers/type_changes.gd")
const SubtypeDb := preload("res://engine/cards/subtype_db.gd")

const COLORS := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}
const CARD_TYPES := {"artifact": "Artifact", "creature": "Creature", "enchantment": "Enchantment", "land": "Land"}
## Who "The same is true for ..." adds: the spells and the cards elsewhere.
const ELSEWHERE := "^(?:(?:creature |permanent )?spells you control and (?:creature |nonland permanent |nonland )?cards you own that aren't on the battlefield)$"


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


## A line about one thing in several sentences as one: "... with flying. It's still a land.", "... 1/1. It has defender and loses ...".
static func joined(line: String) -> String:
	var t := line.strip_edges().trim_suffix(".")
	var m := _m("^(.+)\\. (?:It's|They're|He's|She's) still ((?:an? )?(?:lands?|planeswalkers?|enchantments?|artifacts?|creatures?))$", t)
	if m != null:
		var at := _m("^(.+? (?:is|are) .+)$", m.get_string(1))
		if at != null:
			return "%s that's still %s" % [m.get_string(1), m.get_string(2)]
	t = RegEx.create_from_string("\\. It ((?:has|can't|loses|gets|doesn't) )").sub(t, " and $1", true)
	return RegEx.create_from_string(",? and it loses ").sub(t, " and loses ", true)


## "an Island in addition to its other types", "a 2/2 blue Elemental creature with flying that's still a land", "the chosen color", "snow".
## {} when a word isn't understood. `land`: "the chosen type" is a land type.
static func words(r: OracleIr, phrase: String, land: bool) -> Dictionary:
	var t := phrase.strip_edges().trim_suffix(".")
	var adds := false
	var tints := false
	var m := _m("^(.+?) in addition to (?:its|their|his|her) other (?:(?:(?:card|creature|land) )?(types)|(colors)(?: and types)?)$", t)
	if m != null:
		t = m.get_string(1)
		adds = true
		tints = m.get_string(3) != ""
	var still := false
	m = _m("^(.+?) (?:that's|that is|that are) still (?:an? )?(?:lands?|planeswalkers?|enchantments?|artifacts?|creatures?)$", t)
	if m != null:
		t = m.get_string(1)
		still = true
	var low := t.to_lower()
	match low:
		"legendary", "snow":
			return {"super_add": [low.capitalize()]}
		"colorless":
			return {"color_set": []}
		"all colors":
			return {"color_set": ["W", "U", "B", "R", "G"]}
		"every creature type", "all creature types":
			return {"every_type": true}
		"every basic land type":
			return {"land_add" if adds else "land_set": TypeChanges.BASICS.duplicate()}
		"the chosen color":
			return {"color_add" if tints else "color_set": ["CHOSEN"]}
		"the chosen type", "the chosen creature type", "the chosen land type":
			var kind := "land" if low == "the chosen land type" or (land and low == "the chosen type") else "creature"
			return {kind + ("_add" if adds else "_set"): ["CHOSEN"]}
	var out := {}
	var kws := ""
	m = _m("^(.+?) with (?:base )?power and (?:base )?toughness (?:(\\d+)/(\\d+)|each equal to its mana value)(?:(?:,? and|,) (?:with )?([a-z ,]+))?$", t)
	if m != null:
		t = m.get_string(1)
		kws = m.get_string(4)
		if m.get_string(2) != "":
			out["base_pt"] = [int(m.get_string(2)), int(m.get_string(3))]
		else:
			out["pt_mv"] = true
	else:
		m = _m("^(.+?\\bcreatures?|(?:an? )?\\d+/\\d+ [a-z ]+?) with ([a-z ,]+)$", t)
		if m != null:
			t = m.get_string(1)
			kws = m.get_string(2)
	if kws != "":
		out["keywords"] = r._keywords(kws)
		if (out["keywords"] as Array).is_empty():
			return {}
	m = _m("^(?:an? )?(legendary )?(?:(\\d+)/(\\d+) )?(.+)$", t)
	if m == null:
		return {}
	if m.get_string(1) != "":
		out["super_add"] = ["Legendary"]
	if m.get_string(2) != "":
		out["base_pt"] = [int(m.get_string(2)), int(m.get_string(3))]
	var colors: Array = []
	var colorless := false
	var types: Array = []
	var races: Array = []
	var lands: Array = []
	var others: Array = []
	for w in m.get_string(4).replace(",", " ").split(" ", false):
		var word := w.to_lower()
		if word == "and":
			continue
		if COLORS.has(word):
			colors.append(COLORS[word])
		elif word == "colorless":
			colorless = true
		elif CARD_TYPES.has(word) or CARD_TYPES.has(word.trim_suffix("s")):
			types.append(CARD_TYPES[word if CARD_TYPES.has(word) else word.trim_suffix("s")])
		else:
			var sub := SubtypeDb.canonical(w)
			if sub == "":
				return {}
			var with_type := TypeChanges.goes_with(sub)
			if with_type == "Creature":
				races.append(sub)
			elif TypeChanges.BASICS.has(sub):
				lands.append(sub)
			elif with_type == "Artifact":
				others.append(sub)
			else:
				return {}
	if not colors.is_empty() or colorless:
		out["color_add" if tints else "color_set"] = colors
	## (CR 205.1b: "an artifact creature" keeps the card types it had; "still a land" says so too)
	if not types.is_empty():
		out["card_add" if adds or still or (types.has("Artifact") and types.has("Creature")) else "card_set"] = types
	if not races.is_empty():
		out["creature_add" if adds or still else "creature_set"] = races
	if not lands.is_empty():
		out["land_add" if adds or still else "land_set"] = lands
	if not others.is_empty():
		## ("is a Food" on something that might not be an artifact)
		if types.is_empty() and not adds:
			return {}
		out["subtype_add" if adds or still else "subtype_set"] = others
	if out.has("base_pt") and types.is_empty() and races.is_empty():
		return {}
	return out if out.keys().any(func(k: String) -> bool: return not k in ["keywords", "base_pt", "pt_mv"]) else {}


## "loses all other abilities, card types, and creature types" next to what it is: those types and no others.
static func settle(spec: Dictionary) -> Dictionary:
	if not spec.has("only"):
		return spec
	for k in ["card", "creature"]:
		if spec.has(k + "_add"):
			spec[k + "_set"] = spec[k + "_add"]
			spec.erase(k + "_add")
	if spec.has("card_set") or spec.has("creature_set") and str(spec["only"]) == "creature":
		spec.erase("only")
	return spec


## One clause about what an Aura or Equipment is on: "is ...", "loses all other card types and abilities". {} when it's not one of these.
static func clause(r: OracleIr, t: String, scope: String) -> Dictionary:
	var m := _m("^loses all other ((?:(?:abilities|card types|creature types|types|colors)(?:,? and |, )?)+)$", t)
	if m != null:
		var out := {"scope": scope}
		if m.get_string(1).contains("abilities"):
			out["lose_abilities"] = true
		if m.get_string(1).contains("types"):
			out["only"] = "creature" if not m.get_string(1).replace("creature types", "").contains("types") else "card"
		return out if not m.get_string(1).contains("colors") else {}
	if _m("^loses all creature types$", t) != null:
		return {"scope": scope, "creature_set": []}
	m = _m("^isn't an? (creature|planeswalker)$", t)
	if m != null:
		return {"scope": scope, "lose_types": [m.get_string(1).capitalize()]}
	if _m("^has base power and (?:base )?toughness each equal to its mana value$", t) != null:
		return {"scope": scope, "pt_mv": true}
	m = _m("^has base power and toughness (\\d+)/(\\d+)$", t)
	if m != null:
		return {"scope": scope, "base_pt": [int(m.get_string(1)), int(m.get_string(2))]}
	m = _m("^is (.+)$", t)
	if m == null:
		return {}
	var spec := words(r, m.get_string(1), false)
	if not spec.is_empty():
		spec["scope"] = scope
	return spec


## What a static ability may say about a group or about ~ itself, and still be enforced for it.
const FOR_ANY := ["scope", "lose_types", "power", "toughness", "keywords", "lose_keywords", "base_pt", "pt_mv", "lose_abilities", "grant_text", "add_subtypes",
	"land_set", "land_add", "card_set", "card_add", "super_add", "creature_set", "creature_add", "every_type", "subtype_add", "subtype_set", "color_set", "color_add"]


## "have base power and toughness 2/2 and are Bears in addition to their other types" as if it were about one creature: "has ... and is ..."
static func _as_one(text: String) -> String:
	var quotes: Array = []
	var t := text
	for q in RegEx.create_from_string("\"[^\"]*\"").search_all(text):
		quotes.append((q as RegExMatch).get_string())
		t = t.replace((q as RegExMatch).get_string(), "\"%d\"" % (quotes.size() - 1))
	for v in [["are", "is"], ["have", "has"], ["get", "gets"], ["lose", "loses"], ["gain", "gains"], ["become", "becomes"]]:
		t = RegEx.create_from_string("(^|, |\\band )%s " % v[0]).sub(t, "$1%s " % v[1], true)
	for i in quotes.size():
		t = t.replace("\"%d\"" % i, quotes[i])
	return t


## Several clauses about one thing (OracleIr reads those of Auras): "gets +1/+1, is black, and has \"...\"". {} when any of them isn't known.
static func _clauses(r: OracleIr, text: String, scope: String) -> Dictionary:
	var spec: Dictionary = r._quoted_clauses(text, scope) if text.contains("\"") else r._attached_clauses(text.to_lower(), scope)
	return spec if spec.keys().all(func(k: String) -> bool: return FOR_ANY.has(k)) else {}


## Who a line is about: "Nonbasic lands", "Each other creature you control", "All nonland permanents" -> {scope, query, land}. {} unknown.
static func _group(r: OracleIr, text: String) -> Dictionary:
	var low := text.to_lower().trim_prefix("all ").trim_prefix("each ")
	var others := low.begins_with("other ")
	low = low.trim_prefix("other ")
	if low.contains("target ") or low.begins_with("~") or low.begins_with("enchanted ") or low.begins_with("equipped ") or low in ["it", "they", "you"] \
			or _m("\\b(?:gets?|has|have|is|are)\\b", low) != null and _m(" (?:that are|that's) ", low) == null:
		return {}
	var more := {}
	for tail in [[" of the chosen type", {"subtype": "$chosen"}], [" of the chosen color", {"color": "$chosen"}],
			[" that are enchanted or equipped", {"any": [{"enchanted": true}, {"equipped": true}]}], [" that are enchanted", {"enchanted": true}],
			[" that are equipped", {"equipped": true}], [" that's enchanted", {"enchanted": true}], [" that's equipped", {"equipped": true}]]:
		if low.contains(str(tail[0])):
			low = low.replace(str(tail[0]), "")
			more.merge(tail[1])
	low = RegEx.create_from_string(" with ([a-z+/0-9-]+) counters on them").sub(low, " with a $1 counter on it")
	## "Each Fungus and Saproling you control", "Creatures you control that are Zombies and/or tokens"
	var both := _m("^([a-z'-]+(?: creatures?)?) (?:and|or|and/or) ([a-z'-]+(?: creatures?)?)( you control| your opponents control)?$", low)
	if both != null and more.is_empty():
		var one := _group(r, both.get_string(1) + both.get_string(3))
		var two := _group(r, both.get_string(2) + both.get_string(3))
		return {} if one.is_empty() or two.is_empty() else {"scope": "OTHERS" if others else "ALL", "query": {"any": [one["query"], two["query"]]}, "land": false}
	var q := {}
	var m := _m("^(nonland )?permanents?( you control| your opponents control)?( with an? \\S+ counter on it)?$", low)
	if m != null:
		if m.get_string(3) != "":
			q = {"has_counter": m.get_string(3).split(" ")[3]}
		if m.get_string(1) != "":
			q["not_type"] = "land"
		if m.get_string(2) != "":
			q["controller"] = "SOURCE_CONTROLLER" if m.get_string(2) == " you control" else "OPPONENT"
	else:
		q = r._event_subject(low, false)
		if q.is_empty() or not OracleIr.words_known(q):
			return {}
	for k in more:
		if q.has(k):
			return {}
		q[k] = more[k]
	return {"scope": "OTHERS" if others else "ALL", "query": q, "land": str(q.get("type", "")) == "land" or TypeChanges.LAND_TYPES.has(str(q.get("subtype", "")))}


## A static line about a group: "Each land is a Swamp in addition to its other land types.", 'Artifacts you control are Foods in addition to
## their other types and have "..."', "Creatures you control are every creature type. The same is true for ...". {} when it isn't one.
static func group_line(r: OracleIr, line: String) -> Dictionary:
	var t := joined(line)
	var elsewhere := false
	var m := _m("^(.+?)\\. The same is true for (.+)$", t)
	if m != null:
		if _m(ELSEWHERE, m.get_string(2)) == null:
			return {}
		elsewhere = true
		t = m.get_string(1)
	var cond := {}
	var about_it := false
	m = _m("^(?:as long as (.+?)|(during your turn)|(during turns other than yours)), (.+)$", t)
	if m != null:
		cond = {"my_turn": true} if m.get_string(2) != "" else ({"not": {"my_turn": true}} if m.get_string(3) != "" else r._condition(m.get_string(1)))
		if cond.is_empty():
			return {}
		about_it = m.get_string(1).begins_with("~ ")
		t = m.get_string(4)
	else:
		m = _m("^([^\"]+|.+\" ?) as long as ([^\"]+)$", t)
		if m != null:
			cond = r._condition(m.get_string(2))
			if cond.is_empty() or not (cond.has("host_is") or _m("\\b(?:it|its|they|their)\\b", m.get_string(2)) == null):
				return {}
			t = m.get_string(1)
	var spec := {}
	var who := {}
	m = _m("^all cards that aren't on the battlefield, spells, and permanents are (.+)$", t)
	if m != null:
		who = {"scope": "ALL", "query": {}, "land": false}
		elsewhere = true
		spec = words(r, m.get_string(1), false)
	elif _m("^~ |^(?:it|he|she)(?:'s)? ", t) != null:
		## ~ itself: "As long as there are seven or more cards in your graveyard, ~ gets +1/+1, is black, and has "..."."
		if (not about_it and not t.begins_with("~ ")) or (cond.is_empty() and not t.begins_with("~ is ")):
			return {}
		t = RegEx.create_from_string("(?i)^(?:it|he|she)'s ").sub(t, "~ is ")
		## ("~ is the chosen type": a land or a creature, whichever was chosen)
		spec = {"creature_set": ["CHOSEN"], "land_set": ["CHOSEN"]} if t.to_lower() == "~ is the chosen type" else _clauses(r, t.substr(t.find(" ") + 1), "SELF")
		who = {"scope": "SELF"}
	else:
		for cut in RegEx.create_from_string(" (?=(?:is|are|has|have|gets?|loses?) )").search_all(t):
			who = _group(r, t.substr(0, cut.get_start()))
			if who.is_empty():
				continue
			var said := _as_one(t.substr(cut.get_end()))
			spec = words(r, said.substr(3), bool(who["land"])) if said.begins_with("is ") else {}
			if spec.is_empty():
				spec = _clauses(r, said, str(who["scope"]))
			break
	if spec.is_empty() or who.is_empty() or spec.has("only"):
		return {}
	spec["scope"] = who["scope"]
	if who.has("query"):
		spec["query"] = who["query"]
	if elsewhere:
		spec["elsewhere"] = true
	if not cond.is_empty():
		spec["condition"] = cond
	return spec


## "you may have it become a 3/3 Elemental creature": "you may" is asked elsewhere, this is "have it become ...".
static func causative(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:you )?(?:may )?have (it|~|that (?:creature|land|permanent|artifact)|target [a-z ]+?) become (.+)$", s.strip_edges())
	return m != null and _m("^(?:you )?may ", s) == null and effect(r, "%s becomes %s" % [m.get_string(1), m.get_string(2)])


## An effect that changes what something is: "Target land becomes a Swamp until end of turn", "All lands you control become 1/1 creatures
## until end of turn", "Creatures target player controls lose all abilities and have base power and toughness 0/2 until end of turn". True when
## it was read.
static func effect(r: OracleIr, s: String) -> bool:
	var t := RegEx.create_from_string("^(?i)(it)'s |^(?i)(they)'re ").sub(s.strip_edges().trim_suffix("."), "$1$2 is ")
	var lasts: String = r._until if r._until != "" else "PERMANENT"
	for dur in [["until end of turn", "END_OF_TURN"], ["until your next turn", "UNTIL_YOUR_NEXT_TURN"]]:
		if t.to_lower().begins_with(str(dur[0]) + ", "):
			t = t.substr(str(dur[0]).length() + 2)
			lasts = dur[1]
		elif t.to_lower().ends_with(" " + str(dur[0])):
			t = t.substr(0, t.length() - str(dur[0]).length() - 1)
			lasts = dur[1]
	var m := _m("^([^\"]+?) ((?:becomes?|is|are|loses?|has|have|gains?|gets?) .+)$", t)
	if m == null:
		return false
	var who := m.get_string(1)
	var said := _as_one(m.get_string(2))
	## ("That creature is a Zombie in addition ...": only about something already named; "X is Y" is a condition or a rule elsewhere)
	if (said.begins_with("is ") or said.begins_with("has ")) and lasts == "PERMANENT" \
			and _m("^(?:it|they|that (?:creature|permanent|land|artifact)|those (?:creatures|permanents|lands|artifacts)|each of (?:them|those (?:creatures|permanents|lands|artifacts)))$", who) == null:
		return false
	var p := _said(r, said, _m("\\blands?\\b", who) != null)
	if p.is_empty():
		return false
	var t0 := r._targets.size()
	var ref: Dictionary
	if _m("^target (?:spell or permanent|permanent or spell|spell or creature)$", who) != null:
		## (only colors: a spell's other characteristics aren't changed by these)
		if p.keys().any(func(k: String) -> bool: return not k in ["change", "power", "toughness", "keywords"]) or not (p["keywords"] as Array).is_empty():
			return false
		ref = {"target": r._add_target("SPELL_OR_PERMANENT", {"type": "creature"} if who.to_lower().ends_with("creature") else {}), "spell_too": true}
	else:
		ref = r._permanent_ref("it" if who.to_lower() in ["he", "she"] else who)
		if ref.is_empty() and _m("^[a-z' -]+ (?:you control|your opponents control|(?:target (?:player|opponent)|that player) controls)$", who) != null:
			ref = r._permanent_ref("all " + who)
	if ref.is_empty():
		r._targets.resize(t0)
		return false
	p.merge(ref.duplicate(true))
	p["duration"] = lasts
	r._effects.append({"kind": "PUMP", "params": p})
	return true


## "loses all abilities, becomes a blue Frog with base power and toughness 1/1, and gains flying" as PUMP params. {} when part of it isn't
## understood, or none of it changes what the permanent is (the other readers know those).
static func _said(r: OracleIr, text: String, land: bool) -> Dictionary:
	var out := {"power": 0, "toughness": 0, "keywords": []}
	var change := {}
	var rest := text
	var quote := _m("^(.+?),? and gains \"([^\"]+)\"$", text)
	if quote != null:
		if not OracleIr.quote_reads(quote.get_string(2).trim_suffix(".")):
			return {}
		out["grant_text"] = quote.get_string(2).trim_suffix(".")
		rest = quote.get_string(1)
	var at := 0
	var parts: Array = []
	for cut in RegEx.create_from_string("(?i)(?:,? and |, )(?=(?:loses|becomes|has|gains|gets|is) )").search_all(rest):
		parts.append(rest.substr(at, cut.get_start() - at))
		at = cut.get_end()
	parts.append(rest.substr(at))
	for part in parts:
		var pt := str(part).strip_edges()
		var low := pt.to_lower()
		var now := {}
		if low == "loses all abilities":
			out["lose_all"] = true
			continue
		if low in ["gains all creature types", "gains every creature type"]:
			now = {"every_type": true}
		elif low == "loses all creature types":
			now = {"creature_set": []}
		elif low == "gains all basic land types":
			now = {"land_add": TypeChanges.BASICS.duplicate()}
		elif low.begins_with("gets "):
			var g := _m("^gets ([+-]\\d+)/([+-]\\d+)$", pt)
			if g == null or int(out["power"]) != 0 or int(out["toughness"]) != 0:
				return {}
			out["power"] = int(g.get_string(1))
			out["toughness"] = int(g.get_string(2))
			continue
		elif low.begins_with("gains "):
			var kws: Array = r._keywords(pt.substr(6))
			if kws.is_empty():
				return {}
			out["keywords"] = (out["keywords"] as Array) + kws
			continue
		elif low == "has no abilities":
			out["lose_all"] = true
			continue
		elif low.begins_with("has ") and not low.contains("base ") and not (r._keywords(pt.substr(4)) as Array).is_empty():
			## ("It has flying and is an Angel in addition to its other types.")
			out["keywords"] = (out["keywords"] as Array) + (r._keywords(pt.substr(4)) as Array)
			continue
		elif low.begins_with("has "):
			now = clause(r, pt.replace("base power and base toughness", "base power and toughness"), "")
			now.erase("scope")
		elif low in ["becomes the basic land type of your choice", "becomes a basic land type of your choice"]:
			now = {"land_set": ["PICK"]}
		elif low == "becomes the basic land type of your choice in addition to its other types":
			now = {"land_add": ["PICK"]}
		elif low == "becomes the creature type of your choice":
			now = {"creature_set": ["PICK"]}
		elif low == "becomes the color of your choice":
			now = {"color_set": ["PICK"]}
		elif low == "becomes the color or colors of your choice":
			now = {"color_set": ["PICK_ANY"]}
		elif low.begins_with("becomes ") or low.begins_with("is "):
			now = words(r, pt.substr(pt.find(" ") + 1), land)
		if now.is_empty() or now.has("pt_mv"):
			return {}
		if now.has("base_pt"):
			if out.has("base_pt"):
				return {}
			out["base_pt"] = now["base_pt"]
		out["keywords"] = (out["keywords"] as Array) + (now.get("keywords", []) as Array)
		for k in now:
			if k in ["base_pt", "keywords"]:
				continue
			if change.has(k):
				return {}
			change[k] = now[k]
	if change.is_empty() and not bool(out.get("lose_all", false)):
		return {}
	if not change.is_empty():
		out["change"] = change
	return out
