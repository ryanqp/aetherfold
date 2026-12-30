extends RefCounted
## What a certain mana may be spent on (CR 106.6), and what it does for what it's spent on. Asked where OracleIr._spend_only knows no simpler answer.
##   "Spend this mana only to cast kicked spells.", "... only on costs that contain {X}.", "... only to foretell cards or cast spells that have
##   foretell."                                                       -> {"uses": [use, ...]}, one of which has to fit (RulesEngine._use_fits)
##   "When you spend this mana to cast a Dragon creature spell, scry 2.", "If that mana is spent on a creature spell, it gains haste."
##                                                                    -> {"any_use": true, "then": {"on": use, "ability": {...}, "now": bool}}
## A use is one of
##   {"cast": query, "from": GRAVEYARD | EXILE | NOT_HAND, "not_own", "has_kw", "mode", "no_x"}   a spell like that
##   {"ability": query, "kw": equip | power-up | class level}                                     an ability of a source like that
##   {"act": turn_up | foretell | unlock | cumulative}                                            that special action or payment
##   {"cost_has": "X"}                                                                            any cost with that symbol in it
## No class_name: preload it (ManaWords).

const DOES := "(?:cast|activate|pay|turn|foretell|unlock|gain)"
## (with "if" it's no trigger: it just is so)
const SPENT := "when you spend this mana to cast|when that mana is spent to cast|if (?:any of )?that mana is spent (?:on|to cast)|if you spend this mana to cast"


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _sub(pattern: String, s: String, to: String) -> String:
	return RegEx.create_from_string("(?i)" + pattern).sub(s, to, true)


## {} when any part of it isn't understood. `what` comes after "spend this mana only [to]".
static func spend(r: OracleIr, what: String) -> Dictionary:
	var w := what.to_lower().strip_edges().trim_suffix(".")
	var uses: Array = []
	if _m("^can't be spent to pay generic mana costs?$", w) != null:
		return {"any_use": true, "no_generic": true}
	if _m("^on costs that contain \\{x\\}$", w) != null:
		return {"uses": [{"cost_has": "X"}]}
	w = _sub("(?:,? and/or|,? or|,? and|,) (?:to )?(?=%s )" % DOES, w.trim_prefix("to "), "\u0001")
	for part in w.split("\u0001", false):
		if not _use(r, str(part).strip_edges(), uses):
			return {}
	return {"uses": uses} if not uses.is_empty() else {}


static func _use(r: OracleIr, part: String, uses: Array) -> bool:
	if _m("^pay (?:a )?cumulative upkeep costs?$", part) != null:
		uses.append({"act": "cumulative"})
		return true
	if part == "pay a disturb cost":
		uses.append({"cast": {}, "mode": "disturb"})
		return true
	if _m("^(?:pay a morph cost|(?:pay a mana cost to )?turn (?:permanents|a permanent|creatures|a creature|a manifested creature) face up)$", part) != null:
		uses.append({"act": "turn_up"})
		return true
	if _m("^foretell (?:cards|a card(?: from your hand)?)$", part) != null:
		uses.append({"act": "foretell"})
		return true
	if _m("^unlock (?:doors|a door)$", part) != null:
		uses.append({"act": "unlock"})
		return true
	if part == "gain a class level":
		uses.append({"ability": {}, "kw": "class level"})
		return true
	var m := _m("^pay (?:a cost that contains|costs that contain) \\{([wubrgcx])\\}$", part)
	if m != null:
		uses.append({"cost_has": m.get_string(1).to_upper()})
		return true
	m = _m("^activate (?:an )?(equip|power-up) abilit(?:y|ies)$", part)
	if m != null:
		uses.append({"ability": {}, "kw": m.get_string(1)})
		return true
	m = _m("^activate (?:an )?abilit(?:y|ies)(?: of (?:an? )?(.+))?$", part)
	if m != null:
		var q: Variant = _kinds(r, m.get_string(1)) if m.get_string(1) != "" else {}
		if q == null:
			return false
		uses.append({"ability": q})
		return true
	m = _m("^cast (.+)$", part)
	if m == null:
		return false
	var said := _sub("(\\bspells?(?: (?:with|that|from|you|of) [^,]*?)?),? or (?!greater|less)(?=(?:an? )?[a-z' ,-]*\\bspells?\\b)", m.get_string(1), "$1\u0001")
	for phrase in said.split("\u0001", false):
		var one := cast_use(r, str(phrase).strip_edges())
		if one.is_empty():
			return false
		uses.append(one)
	return true


## "a creature spell of the chosen type", "spells with mana value 5 or greater", "spells you don't own", "your commander": the use it is, or {}.
static func cast_use(r: OracleIr, phrase: String) -> Dictionary:
	var low := phrase.to_lower()
	if low == "your commander":
		return {"cast": {"commander": true}}
	if low == "the last card exiled with ~":
		return {"cast": {"noted_card": true}}
	## "a spell or activate an ability"
	if low.ends_with(" or activate an ability"):
		var both := cast_use(r, phrase.substr(0, phrase.length() - " or activate an ability".length()))
		return both.merged({"ability": {}}) if not both.is_empty() else {}
	var m := _m("^(?:an? )?(.*?) ?\\bspells?(?: (.+))?$", low)
	if m == null:
		return {}
	var use := {}
	var tail := m.get_string(2)
	var also := {}
	for pair in [[" ?from (?:your|a) graveyard$", "GRAVEYARD"], [" ?from exile$", "EXILE"], [" ?from anywhere other than your hand$", "NOT_HAND"]]:
		if _m(str(pair[0]), tail) != null:
			use["from"] = pair[1]
			tail = _sub(str(pair[0]), tail, "")
	var kw := _m("^(?:with|that (?:has|have)) (devoid|flashback|foretell|freerunning)$", tail)
	if kw != null:
		use["has_kw"] = kw.get_string(1)
		tail = ""
	elif tail == "you don't own":
		use["not_own"] = true
		tail = ""
	elif _m("^with \\{x\\} in (?:its|their) mana costs?$", tail) != null:
		also["has_x"] = true
		tail = ""
	elif tail == "that's one or more colors without {x} in its mana cost":
		also["colored"] = true
		use["no_x"] = true
		tail = ""
	elif tail == "with no abilities":
		also["no_abilities"] = true
		tail = ""
	elif tail == "of the chosen type":
		also["subtype"] = "$chosen"
		tail = ""
	elif tail in ["of that color", "of the chosen color"]:
		also["color"] = "$chosen"
		tail = ""
	else:
		var colors := _m("^with exactly (two|three|four|five) colors$", tail)
		if colors != null:
			also["color_count"] = OracleIr._num(colors.get_string(1))
			tail = ""
		var worth := _m("^with mana value (\\d+) or (greater|less)$", tail)
		if worth != null:
			also["mv_min" if worth.get_string(2) == "greater" else "mv_max"] = int(worth.get_string(1))
			tail = ""
	if tail != "":
		return {}
	var kinds := m.get_string(1).strip_edges()
	if kinds.begins_with("face-down"):
		also["face_down"] = true
		kinds = ""
	if kinds.begins_with("kicked"):
		also["kicked"] = true
		kinds = kinds.trim_prefix("kicked").strip_edges()
	var q: Variant = _kinds(r, kinds) if kinds != "" else {}
	if q == null:
		return {}
	(q as Dictionary).merge(also)
	use["cast"] = q
	return use


## "artifact", "a Cleric, Rogue, Warrior, or Wizard", "colorless Eldrazi", "creature sources of the chosen type": the query, null when it isn't one.
static func _kinds(r: OracleIr, text: String) -> Variant:
	var w := _sub(" sources?\\b", " " + text.to_lower() + " ", " ").strip_edges()
	var chosen := w.ends_with("of the chosen type")
	if chosen:
		w = w.trim_suffix("of the chosen type").strip_edges()
	var any: Array = []
	## ("a red instant or sorcery": both are red)
	var both := _m("^(?:an? )?([a-z]+) instant or sorcery$", w)
	if both != null:
		w = "%s instant or %s sorcery" % [both.get_string(1), both.get_string(1)]
	for raw in _sub("(?:, and/or | and/or |, or | or |, and |, | and )", w, "\u0001").split("\u0001", false):
		var one := _sub("^an? ", str(raw).strip_edges(), "").strip_edges()
		if one in ["permanent", "permanents", "source", ""]:
			any.append({})
			continue
		var q: Variant = r._card_filter(OracleIr.MoreWords.singular(one))
		if q is Dictionary and (q as Dictionary).is_empty() or q == null:
			q = r._card_filter(OracleIr.MoreWords.singular(one).trim_suffix(" permanent"))
		if not (q is Dictionary) or (q as Dictionary).is_empty() or not OracleIr.words_known(q):
			return null
		any.append(q)
	var out: Dictionary = {} if any.is_empty() else ((any[0] as Dictionary).duplicate(true) if any.size() == 1 else {"any": any})
	if chosen:
		out["subtype"] = "$chosen"
	return out


## "When you spend this mana to cast <spell>, <effect>" / "If that mana is spent on <spell>, <effect>" (`now`: no trigger, it just is so, as the
## spell is cast): {} when the spell or the effect isn't understood.
static func spent(r: OracleIr, spell: String, effect: String, now: bool) -> Dictionary:
	var use := cast_use(r, spell.trim_suffix(" this turn"))
	if use.is_empty():
		return {}
	var body := _sub("^that spell can't be countered$", effect.trim_suffix("."), "")
	if body == "":
		return {}
	## (read as what a trigger about casting such a spell would do: "it" and "that creature" are the spell and what it becomes)
	var def := CardDefinition.new()
	var kind := "a creature spell" if _m("\\bcreature spell\\b", spell) != null else "a spell"
	var got: Array = OracleIr.new()._read_line(def, "Whenever you cast %s, %s" % [kind, body])
	if got.size() != 1 or str((got[0] as Dictionary).get("kind", "")) != "TRIGGERED" or str(got[0]).contains("NOTE_UNREAD") \
			or str(((got[0] as Dictionary).get("trigger", {}) as Dictionary).get("on", "")) != "SPELL_CAST":
		return {}
	var ab: Dictionary = got[0]
	if now and not (ab.get("targets", []) as Array).is_empty():
		return {}
	ab["trigger"] = {"on": "REFLEXIVE"}
	ab["text"] = "When you spend this mana to cast %s, %s" % [spell, effect]
	return {"any_use": true, "then": {"on": use, "ability": ab, "now": now}}
