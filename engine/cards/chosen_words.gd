extends RefCounted
## What a permanent has chosen "as it enters" (CR 614.12a), when it isn't a color, a creature type, a card name or a player (OracleIr and ZoneManager
## read those): "As ~ enters, choose Khans or Dragons." with "• Khans — ..." lines under it (anchor words, CR 614.12b), "choose odd or even",
## "choose a number between 0 and 10", "choose a card type", "choose a land type", "choose another creature you control"; and the lines that look back at
## the choice: "the chosen creature gets +3/+3". The choice itself is made by engine/abilities/choose_effects.gd (CHOOSE_AS).
## No class_name: preload it (ChosenWords).

const CARD_TYPES := ["artifact", "battle", "creature", "enchantment", "instant", "kindred", "land", "planeswalker", "sorcery"]
const LAND_TYPES := ["Plains", "Island", "Swamp", "Mountain", "Forest", "Cave", "Desert", "Gate", "Lair", "Locus", "Mine", "Planet", "Power-Plant", "Sphere",
	"Tower", "Town", "Urza's"]
const COLORS := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _names(text: String) -> Array:
	return Array(text.replace(", or ", ", ").replace(" or ", ", ").split(", ", false)).map(func(w: String) -> String: return w.strip_edges())


## The lines that only count for one anchor word: {"• Khans — At the beginning of ...": ["Khans", "At the beginning of ..."]}, {} for a card without them.
static func anchors(text: String) -> Dictionary:
	var out := {}
	var words: Array = []
	for raw in text.split("\n"):
		var l := str(raw).strip_edges()
		var head := _m("^(?:[^—•.]+ — )?as (?:~|it) enters, choose ([^ ,.]+) or ([^ ,.]+)\\.$", l)
		if head != null:
			words = [head.get_string(1), head.get_string(2)]
			continue
		var b := _m("^• ([^—]+?) — (.+)$", l)
		if b != null and words.has(b.get_string(1)):
			out[l] = [b.get_string(1), b.get_string(2)]
	## (every word it offers has to do something)
	for w in words:
		if not out.values().any(func(v: Array) -> bool: return v[0] == w):
			return {}
	return out


## The choice of "As ~ enters, <choose ...>" as CHOOSE_AS params, {} when it isn't one of these.
static func choice(def: CardDefinition, text: String) -> Dictionary:
	var m := _m("^choose a number(?: between (\\d+) and (\\d+))?$", text)
	if m != null:
		return {"what": "NUMBER", "min": int(m.get_string(1)), "max": int(m.get_string(2)) if m.get_string(2) != "" else 20}
	m = _m("^choose ((?:\\d+, )+or \\d+) at random$", text)
	if m != null:
		return {"what": "NUMBER", "among": _names(m.get_string(1)).map(func(w: String) -> int: return int(w)), "random": true}
	m = _m("^choose a card type(?: other than ([a-z]+) or ([a-z]+))?$", text)
	if m != null:
		return {"what": "CARD_TYPE", "among": CARD_TYPES.filter(func(t: String) -> bool: return not t in [m.get_string(1).to_lower(), m.get_string(2).to_lower()])}
	if _m("^choose a land type$", text) != null:
		return {"what": "LAND_TYPE", "among": LAND_TYPES.duplicate()}
	m = _m("^(you may )?choose (another creature you control|a creature|a nonland permanent)$", text)
	if m != null:
		var q: Dictionary = {"another creature you control": {"type": "creature", "controller": "SOURCE_CONTROLLER", "other": true}, "a creature": {"type": "creature"},
			"a nonland permanent": {"permanent": true, "not_type": "land"}}[m.get_string(2).to_lower()]
		return {"what": "PERMANENT", "query": q.duplicate(), "optional": m.get_string(1) != ""}
	m = _m("^choose ((?:[^ ,]+, )*[^ ,]+,? or [^ ,]+)$", text)
	if m == null:
		return {}
	var names := _names(m.get_string(1))
	if names == ["odd", "even"]:
		return {"what": "WORD", "among": names}
	if names.all(func(w: String) -> bool: return CARD_TYPES.has(w)):
		return {"what": "CARD_TYPE", "among": names}
	if names.all(func(w: String) -> bool: return COLORS.has(w)):
		return {"what": "COLOR", "among": names.map(func(w: String) -> String: return COLORS[w])}
	if names.all(func(w: String) -> bool: return LAND_TYPES.has(w)):
		return {"what": "LAND_TYPE", "among": names}
	if names.all(func(w: String) -> bool: return SubtypeDb.is_creature_type(w)):
		return {"what": "CREATURE_TYPE", "among": names}
	var kept := anchors(OracleIr.normalize(def)) if def != null else {}
	if names.size() == 2 and not kept.is_empty() and kept.values().all(func(v: Array) -> bool: return names.has(v[0])):
		return {"what": "WORD", "among": names, "anchor": true}
	return {}


static func line(def: CardDefinition, text: String) -> Array:
	var m := _m("^as (?:~|it) enters, ((?:you may )?choose .+)$", text)
	if m != null:
		var p := choice(def, m.get_string(1))
		if p.is_empty():
			return []
		return [{"kind": "TRIGGERED", "trigger": {"on": "AS_ENTERS"}, "costs": [], "targets": [], "effects": [{"kind": "CHOOSE_AS", "params": p}], "restrictions": []}]
	## "The chosen creature gets +3/+3 and has flying.": read as if it were an Aura's, for what was chosen
	m = _m("^the chosen (creature|permanent) (gets|has|loses|can't|doesn't) (.+)$", text)
	if m != null and _picks_one(def):
		var out: Array = OracleIr.new()._read_line(def, "Enchanted %s %s %s" % [m.get_string(1), m.get_string(2), m.get_string(3)])
		if out.is_empty() or OracleIr.has_note(out):
			return []
		for ab in out:
			var sp: Dictionary = (ab as Dictionary).get("static", {})
			if str((ab as Dictionary).get("kind", "")) != "STATIC" or str(sp.get("scope", "")) != "ENCHANTED":
				return []
			sp["scope"] = "CHOSEN"
		return out
	## "Sacrifice ~: The chosen creature gains indestructible until end of turn.", "When ~ leaves the battlefield, sacrifice the chosen creature."
	if text.to_lower().contains("the chosen creature") and not text.contains(" enters") and _picks_one(def):
		var as_target := RegEx.create_from_string("(?i)\\bthe chosen creature\\b").sub(text, "target creature")
		if _m("\\btarget creature\\b.*\\btarget\\b|\\bthe chosen\\b", as_target) != null:
			return []
		var got: Array = OracleIr.new()._read_line(def, as_target)
		if got.size() != 1 or OracleIr.has_note(got) or ((got[0] as Dictionary).get("targets", []) as Array).size() != 1:
			return []
		var one: Dictionary = got[0]
		(one["targets"] as Array)[0] = {"kind": "PERMANENT", "query": {"type": "creature"}, "optional": true, "later": true}
		(one["effects"] as Array).push_front({"kind": "PICK_OBJECT", "params": {"slot": 0, "event": "CHOSEN"}})
		return got
	return []


static func _picks_one(def: CardDefinition) -> bool:
	return def != null and _m("\\bas (?:~|it) enters, (?:you may )?choose (?:another creature you control|a creature|a nonland permanent)\\.", OracleIr.normalize(def)) != null
