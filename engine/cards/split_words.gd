extends RefCounted
## Two ways a line says more than one thing at once, both read by putting it more simply for OracleIr:
##   line():  "Enchanted creature gets +2/+2, has flying, and can't attack you" - each half is a line of its own about the same creatures.
##   mixed(): "each creature you control that's a Wolf or a Werewolf" - one made-up kind of creature ("Mixedkind", which SubtypeDb knows
##            as "$mixed"); unmixed() puts the real choices ({any: [...]}) into the queries that were read.
## No class_name: preload it (SplitWords).

const VERBS := "(?:gets?|has|have|loses?|can't|can|attacks?|blocks?|must|is|are|isn't|aren't|doesn't|don't|assigns?|untaps?)"
const KIND := "(?:[A-Z][a-z]+|artifacts?|creatures?|enchantments?|lands?|planeswalkers?|tokens?|instants?|sorcery|sorceries)"
const NOUN := "((?:creature |artifact |enchantment |nonland |nontoken |permanent )?(?:creatures?|permanents?|cards?|tokens?|artifacts?|enchantments?|lands?))"


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string(pattern).search(s)


## The abilities of a sentence that says several things of the same permanents, [] when it isn't one or any of them isn't understood.
static func line(def: CardDefinition, text: String) -> Array:
	var s := text.strip_edges().trim_suffix(".")
	if s.contains("\"") or s.contains(":") or s.contains("—") or s.contains(". ") or s.contains(";") or _m("(?i)\\b(?:when|whenever|at the|until|unless|may|would|instead|this turn)\\b", s) != null:
		return []
	## "~ gets +1/+1 and has flying as long as you control a Forest": the condition is about all of it
	var tail := _m("^([^,]+(?:, [^,]+)*?) as long as ([^,]+)$", s)
	if tail != null and not s.to_lower().begins_with("as long as "):
		s = "As long as %s, %s" % [tail.get_string(2), tail.get_string(1)]
	var m := _m("^((?:[Aa]s long as [^,]+, )?(?!.*\\b(?:spells?|abilities) )(?:[^,]|, (?=[A-Z]|or |and/or ))+?) (" + VERBS + " .+)$", s)
	if m == null:
		return []
	var parts: Array = []
	var rest := m.get_string(2)
	while true:
		var cut := _m("(?:,? and |, )(?=" + VERBS + " )", rest)
		if cut == null:
			break
		parts.append(rest.substr(0, cut.get_start()))
		rest = rest.substr(cut.get_end())
	parts.append(rest)
	if parts.size() < 2 or (rest.contains("where X is") and not rest.begins_with("get")):
		return []
	var out: Array = []
	for p in parts:
		var read: Array = OracleIr.new()._read_line(def, "%s %s." % [m.get_string(1), p])
		if read.is_empty() or str(read).contains("NOTE_UNREAD") or not OracleIr.words_known(read) \
				or read.any(func(ab: Dictionary) -> bool: return str(ab.get("kind", "")) != "STATIC"):
			return []
		out.append_array(read)
	return out


## {text, kinds} for a text that says "creature you control that's a Wolf or a Werewolf", {} for any other.
static func mixed(text: String) -> Dictionary:
	var m := _m("(?<!those )\\b" + NOUN + "((?: (?:you control|you don't control|an opponent controls|your opponents control|you own|they control))?) (?:that's|that is|that are) (?:either )?"
		+ "((?:an? )?" + KIND + "(?:(?:,? and/or |,? or |, )(?:an? )?" + KIND + ")*)(?![a-z]| (?:creature|artifact|card|token|spell|permanent|land|enchantment|planeswalker|or|with|and/or)s?\\b)", text)
	if m == null:
		return {}
	var kinds: Array = []
	for part in m.get_string(3).replace(", and/or ", ",").replace(", or ", ",").replace(" and/or ", ",").replace(" or ", ",").split(",", false):
		var w := RegEx.create_from_string("^an? ").sub(str(part).strip_edges(), "")
		if w in ["token", "tokens"]:
			kinds.append({"token": true})
			continue
		var q: Dictionary = OracleIr.new()._event_subject(w.to_lower(), false)
		if q.is_empty() or not OracleIr.words_known(q):
			return {}
		kinds.append(q)
	return {"text": text.substr(0, m.get_start()) + "Mixedkind " + m.get_string(1) + m.get_string(2) + text.substr(m.get_end()), "kinds": kinds}


static func unmixed(v: Variant, kinds: Array) -> Variant:
	if v is Array:
		return (v as Array).map(func(x: Variant) -> Variant: return unmixed(x, kinds))
	if not (v is Dictionary):
		return v
	var out := {}
	for k in v:
		if str(k) == "subtype" and str(v[k]) == "$mixed":
			continue
		out[k] = unmixed(v[k], kinds)
	if str((v as Dictionary).get("subtype", "")) == "$mixed":
		if kinds.size() == 1:
			out["all"] = (out.get("all", []) as Array) + kinds.duplicate(true)
		elif out.has("any"):
			out["all"] = (out.get("all", []) as Array) + [{"any": kinds.duplicate(true)}]
		else:
			out["any"] = kinds.duplicate(true)
	return out


## Nothing of the made-up kind is left in what was read.
static func settled(v: Variant) -> bool:
	return not str(v).to_lower().contains("mixed")
