extends RefCounted
## "<These permanents> have <keyword line>" for the keywords that aren't one word: "Vehicles you control have crew 2", "Equipment you control have
## equip {1}", "Artifacts you control have "Ward—Pay 2 life."", "Each land of the chosen type has phasing", "Equipped creatures you control
## get +1/+1 and have haste".
##   keywords    plain ones, and "Ward—..." (KeywordRules.wards_of)
##   grant_kw    what KeywordLines makes of the line (KeywordRules.kw_of merges it into the permanent's own)
##   grant_text  a whole ability: equip
## No class_name: preload it (GrantWords).

const KeywordLines = preload("res://engine/cards/keyword_lines.gd")
const GIVEN := ["crew", "outlast", "absorb", "read_ahead", "phasing", "umbra_armor"]


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


## {} when it isn't one.
static func line(r: OracleIr, text: String) -> Dictionary:
	var t := text.strip_edges().trim_suffix(".")
	var cond := {}
	var m := _m("^(?:as long as ([^,]+)|(during your turn)), (.+)$", t)
	if m != null:
		cond = {"my_turn": true} if m.get_string(2) != "" else r._condition(m.get_string(1))
		if cond.is_empty():
			return {}
		t = m.get_string(3)
	for cut in RegEx.create_from_string(" (?=(?:has|have|gets?) )").search_all(t):
		var who := _who(r, t.substr(0, cut.get_start()))
		if who.is_empty():
			continue
		var spec := _what(r, t.substr(cut.get_end()), str(who["scope"]))
		if spec.is_empty():
			return {}
		spec.merge(who)
		if not cond.is_empty():
			spec["condition"] = cond
		return OracleIr._st(spec)
	return {}


static func _who(r: OracleIr, words: String) -> Dictionary:
	var low := words.to_lower()
	match low:
		"enchanted creature", "enchanted permanent", "enchanted land", "enchanted artifact", "enchanted vehicle":
			return {"scope": "ENCHANTED"}
		"equipped creature", "fortified land":
			return {"scope": "EQUIPPED"}
	var got := OracleIr.TypeWords._group(r, words)
	if not got.is_empty():
		return {"scope": got["scope"], "query": got["query"]}
	low = low.trim_prefix("all ").trim_prefix("each ")
	var others := low.begins_with("other ")
	low = low.trim_prefix("other ")
	if low.contains("target ") or low.begins_with("~") or low in ["it", "they", "you"] or low.contains("\""):
		return {}
	var q := {}
	## "Skeletons, Vampires, and Zombies you control", "Goblins you control and Elementals you control", "Saproling creatures and other Treefolk"
	var several := _m("^([a-z' -]+(?:, [a-z' -]+)+,? and [a-z' -]+?)( you control| your opponents control)?$", low)
	if several != null:
		var any: Array = []
		for part in several.get_string(1).replace(", and ", ", ").replace(" and ", ", ").split(", ", false):
			var one := OracleIr.EventWords._things(r, str(part) + several.get_string(2))
			if one.is_empty():
				return {}
			any.append(one)
		q = {"any": any}
	else:
		var two := _m("^([a-z' -]+? you control) and ([a-z' -]+? you control)$", low)
		if two != null:
			var a := OracleIr.EventWords._things(r, two.get_string(1))
			var b := OracleIr.EventWords._things(r, two.get_string(2))
			if a.is_empty() or b.is_empty():
				return {}
			q = {"any": [a, b]}
		else:
			q = OracleIr.EventWords._things(r, low)
	if q.is_empty() or not OracleIr.words_known(q):
		return {}
	return {"scope": "OTHERS" if others else "ALL", "query": q}


static func _what(r: OracleIr, does: String, scope: String) -> Dictionary:
	var said := OracleIr.TypeWords._as_one(does)
	var plain := OracleIr.TypeWords._clauses(r, said, scope) if not said.contains("\"") else {}
	if not plain.is_empty():
		return plain
	var m := _m("^(?:gets ([+-]\\d+)/([+-]\\d+) and )?has (.+)$", said)
	if m == null:
		return {}
	var spec := {}
	if m.get_string(1) != "":
		spec = {"power": int(m.get_string(1)), "toughness": int(m.get_string(2))}
	var list := m.get_string(3)
	var parts: Array = [list] if list.begins_with("\"") or list.to_lower().begins_with("equip") else Array(list.replace(", and ", ", ").replace(" and ", ", ").split(", ", false))
	for p in parts:
		var k := str(p).trim_prefix("\"").trim_suffix("\"").trim_suffix(".")
		var words := r._keywords(OracleIr.ward_words("has " + k).trim_prefix("has "))
		if not words.is_empty():
			(spec.get_or_add("keywords", []) as Array).append_array(words)
			continue
		if _m("^equip\\b", k) != null and not r._equip_line(k).is_empty() and not spec.has("grant_text"):
			spec["grant_text"] = k.left(1).to_upper() + k.substr(1)
			continue
		var frag := {}
		if not KeywordLines._one(k.to_lower(), frag) or frag.is_empty():
			return {}
		if frag.has("ward"):
			(spec.get_or_add("keywords", []) as Array).append(k.left(1).to_upper() + k.substr(1))
		elif frag.keys().all(func(key: Variant) -> bool: return GIVEN.has(str(key))):
			(spec.get_or_add("grant_kw", {}) as Dictionary).merge(frag)
		else:
			return {}
	return spec
