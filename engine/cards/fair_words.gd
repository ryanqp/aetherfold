extends RefCounted
## Reads the lines about Attractions ("Visit — ...", "Prize — ...", "open an Attraction") and stickers ("you get {TK}{TK}", "put a name sticker on it",
## "for each unique vowel on that sticker"). Their rules are in engine/keywords/fair.gd, the effects in engine/abilities/fair_effects.gd.
## No class_name: preload it (FairWords).

const Fair = preload("res://engine/keywords/fair.gd")
const KINDS := {"": "", "name": "NAME", "art": "ART", "ability": "ABILITY", "power and toughness": "PT"}
const MINE := {"subtype": "Attraction", "permanent": true, "controller": "SOURCE_CONTROLLER"}
const COUNTS := {"an": 1, "one": 1, "two": 2, "three": 3}

## Whole texts in words the reader knows (ExtraWords.said_plainly): [has to be in it, pattern, instead].
const TEXT_SAME := [
	["Visit — Choose one.", "(?m)^Visit — Choose one\\.$", "When you visit ~, choose one —"],
	["Visit — After the first combat phase this turn, there's", "(?m)^Visit — After the first combat phase this turn, there's an additional", "When you visit ~, after the first combat phase, there is an additional"],
	["Visit — ", "(?m)^Visit — ", "When you visit ~, "],
	["Prize — ", "(?m)^Prize — ", "When you claim the prize of ~, "],
	["Whenever you roll to visit your Attractions, if you roll a ", "(?i)whenever you roll to visit your attractions, if you roll a (\\d), ", "Whenever you roll a $1 to visit your Attractions, "],
	["{TK} .", "(?i)\\bget seven \\{TK\\} ?\\.", "get {TK}{TK}{TK}{TK}{TK}{TK}{TK}."],
	["seven {TK}", "(?i)\\bget seven \\{TK\\}", "get {TK}{TK}{TK}{TK}{TK}{TK}{TK}"],
	["{TK} .", "\\{TK\\} \\.", "{TK}."],
	["get {TK} or create a Treasure token", "(?i)\\bget \\{TK\\} or (create a treasure token)", "$1 or get {TK}"],
	["As long as seven or more cards are in your graveyard", "(?i)as long as (\\w+) or more cards are in your graveyard", "As long as there are $1 or more cards in your graveyard"],
	["Add {2}.", "\\bAdd \\{2\\}\\.", "Add {C}{C}."],
	["sticker on it other than ~", "(?i)(target creature you control) (with a power and toughness sticker on it) (other than ~)", "$1 $3 $2"],
	["if you control an Employee, a Performer, or a Robot,", "(?i)if you control an employee, a performer, or a robot,", "if you control an Employee or a Performer or a Robot,"],
	["must be blocked if able. Whenever", "(~ must be blocked if able\\.) (Whenever)", "$1\n$2"],
	["Attraction you've visited this turn", "(?i)create an? ([^.]*?creature token) that's tapped and attacking for each attraction you've visited this turn",
		"for each Attraction you've visited this turn, create a $1 that's tapped and attacking"],
	["roll that many dice plus one, then you choose", "(?i)(they roll that many dice plus one), then you choose", "$1 and you choose"],
]


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _add(r: OracleIr, kind: String, params: Dictionary) -> bool:
	r._effects.append({"kind": kind, "params": params})
	return true


# --- Sentences --------------------------------------------------------------------------------------------------------------------------------------

static func sentence(r: OracleIr, s: String) -> bool:
	var low := s.to_lower()
	return ((low.contains("sticker") or low.contains("{tk}")) and _stickers(r, s)) or _rides(r, s)


static func _stickers(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:you )?get ((?:\\{TK\\})+)$", s)
	if m != null:
		return _add(r, "TICKETS", {"n": m.get_string(1).count("{")})
	m = _m("^put (?:an?|(up to two)) (?:(name|art|ability|power and toughness) )?stickers? (?:with ticket cost (x|\\d+) or less )?on (~|it|an? .+?)( without paying that sticker's ticket cost)?$", s)
	if m != null:
		var p := {"kind": KINDS[m.get_string(2).to_lower()]}
		var where := _where(r, m.get_string(4))
		if where.is_empty() or (m.get_string(3) != "") != (m.get_string(5) != ""):
			return false
		p["on"] = where
		if m.get_string(1) != "":
			p["times"] = 2
		if m.get_string(3) != "":
			p["free"] = {"expr": "X"} if m.get_string(3).to_lower() == "x" else int(m.get_string(3))
		return _add(r, "STICK", p)
	m = _m("^distribute up to two (name|art) stickers among one or two (nonland permanents) you own$", s)
	if m != null:
		return _add(r, "STICK", {"kind": KINDS[m.get_string(1).to_lower()], "on": {"query": {"not_type": "land", "permanent": true, "own": true}}, "times": 2})
	return false


## "it", "a nonland permanent you own", "a creature you own that entered this turn", "a creature card in your graveyard"
static func _where(r: OracleIr, words: String) -> Dictionary:
	var w := words.to_lower()
	if w == "~" or (w == "it" and (r._self_it or r._it_ref() == {"self": true})):
		return {"self": true}
	if w == "a creature card in your graveyard":
		return {"yard": {"type": "creature"}}
	if not w.contains(" you own"):
		return {}
	var q := OracleIr.LateWords._things(r, w)
	return {} if q.is_empty() else {"query": q}


static func _rides(r: OracleIr, s: String) -> bool:
	if _m("^that player mills twice that many cards$", s) != null:
		if not r._clause("that player mills that many cards"):
			return false
		var mill: Dictionary = (r._effects[-1] as Dictionary)["params"]
		if not (mill.get("n") is Dictionary):
			return false
		mill["n"] = (mill["n"] as Dictionary).merged({"mult": 2 * int((mill["n"] as Dictionary).get("mult", 1))}, true)
		return true
	if _m("^tap each creature an opponent controls with the same power and/or same toughness as ~$", s) != null:
		var same := func(stat: String) -> Dictionary: return {"limits": {stat + "_min": {"expr": "SELF_" + stat.to_upper()}, stat + "_max": {"expr": "SELF_" + stat.to_upper()}}}
		return _add(r, "TAP_EACH", {"query": {"type": "creature", "controller": "OPPONENT", "any": [same.call("power"), same.call("toughness")]}})
	if _m("^the next time target player would roll one or more dice this turn, instead they roll that many dice plus one and you choose one of those rolls to ignore$", s) != null:
		return r._add_target("PLAYER", {}) >= 0 and _add(r, "SPARE_DIE", {"target": r._targets.size() - 1})
	var m := _m("^open (an|one|two|three) attractions?$", s)
	if m != null:
		return _add(r, "OPEN_ATTRACTION", {"n": int(COUNTS[m.get_string(1).to_lower()])})
	if _m("^roll to visit your attractions$", s) != null:
		return _add(r, "ROLL_DIE", {"sides": 6, "visit": true, "table": []})
	if _m("^claim the prize!?$", s) != null:
		return _add(r, "CLAIM_PRIZE", {})
	m = _m("^then if there are (\\w+) or more ([a-z]+) counters on ~, claim the prize!?$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _add(r, "CLAIM_PRIZE", {"if_cond": {"self_counters": {"name": m.get_string(2).to_lower(), "min": OracleIr._num(m.get_string(1))}}})
	if _m("^after the first combat phase, there is an additional combat phase$", s) != null:
		return _add(r, "ADDITIONAL_PHASES", {"phases": ["COMBAT"], "when": "FIRST_COMBAT"})
	if _m("^choose a letter$", s) != null:
		return _add(r, "CHOOSE_LETTER", {})
	m = _m("^return an? (.+?) with the lowest (toughness|power) among \\1s(.*?) to its owner's hand$", s)
	if m == null:
		m = _m("^return an? (creature you don't control) with the lowest (toughness|power) among (creatures you don't control) to its owner's hand$", s)
	if m != null:
		var weak := OracleIr.LateWords._things(r, m.get_string(1))
		if weak.is_empty() or r._add_target("PERMANENT", weak) < 0:
			return false
		var slot := r._targets.size() - 1
		(r._targets[slot] as Dictionary).merge({"chosen": true, "optional": true}, true)
		_add(r, "PICK_OBJECT", {"slot": slot, "query": weak.merged({"most": {"stat": m.get_string(2).to_lower(), "least": true, "among": weak, "of": "ANY"}}), "who": "CONTROLLER"})
		return _add(r, "MOVE_ZONE", {"target": slot, "to": "HAND"})
	if _m("^choose target creature that hasn't been phased out with ~$", s) != null:
		return r._add_target("PERMANENT", {"type": "creature", "none": [{"rode_with_self": true}]}) >= 0
	if _m("^that creature phases out until you roll a 3 or less while rolling to visit your attractions$", s) != null and not r._targets.is_empty():
		return _add(r, "ON_A_RIDE", {"target": r._targets.size() - 1})
	m = _m("^(target creature) gains (flying) until end of turn, or until any player rolls a (\\d), whichever comes first$", s)
	if m != null:
		if not r._clause("%s gains %s until end of turn" % [m.get_string(1), m.get_string(2)]):
			return false
		((r._effects[-1] as Dictionary)["params"] as Dictionary)["ends_on_roll"] = int(m.get_string(3))
		return true
	return _tunnel(r, s)


## "Choose an opponent. They choose a creature they control, then you choose a creature you control. You may exile the chosen creatures. If you do,
## return them to the battlefield under their owners' control at the beginning of the next end step. Otherwise, the chosen creatures fight each other."
static func _tunnel(r: OracleIr, s: String) -> bool:
	var m := _m("^(they|you)? ?choose a creature (they|you) control$", s)
	if m != null:
		var theirs := m.get_string(2).to_lower() == "they"
		if r._targets.size() != (1 if theirs else 2) or not bool((r._targets[0] as Dictionary).get("chosen", false)) or str((r._targets[0] as Dictionary)["kind"]) != "PLAYER":
			return false
		var slot := r._add_target("PERMANENT", {"type": "creature"})
		if slot < 0:
			return false
		(r._targets[slot] as Dictionary).merge({"chosen": true, "optional": true}, true)
		return _add(r, "PICK_OBJECT", {"slot": slot, "query": {"type": "creature", "controller": "TARGET_0" if theirs else "SOURCE_CONTROLLER"}, "who": "TARGET_0" if theirs else "CONTROLLER"})
	if r._targets.size() != 3 or not r._targets.all(func(t: Dictionary) -> bool: return bool(t.get("chosen", false))):
		return false
	if _m("^exile the chosen creatures$", s) != null:
		for k in [1, 2]:
			_add(r, "MOVE_ZONE", {"target": k, "to": "EXILE"})
			_add(r, "DELAY", {"step": "END", "whose": "ANY", "action": "RETURN_BATTLEFIELD", "ref": "LAST_MOVED"})
		return true
	if _m("^return them to the battlefield under their owners' control at the beginning of the next end step$", s) != null:
		return str((r._effects[-1] as Dictionary)["kind"]) == "DELAY"
	if _m("^the chosen creatures fight each other$", s) != null:
		return _add(r, "FIGHT", {"a": 1, "b": 2})
	return false


# --- Events, conditions, amounts ----------------------------------------------------------------------------------------------------------------------

static func header(h: String) -> Dictionary:
	var s := h.to_lower()
	match s:
		"you visit ~":
			return {"on": "VISITED"}
		"you visit an attraction":
			return {"on": "VISITED", "scope": "ANY", "filter": MINE.duplicate()}
		"you claim the prize of ~":
			return {"on": "PRIZE"}
		"you claim the prize of an attraction":
			return {"on": "PRIZE", "scope": "ANY", "filter": MINE.duplicate()}
		"you open an attraction":
			return {"on": "EV_DID", "who": "YOU", "is": {"opened": true}}
		"you roll to visit your attractions":
			return {"on": "EV_DID", "who": "YOU", "is": {"visit_roll": true}}
	var m := _m("^you roll a (\\d) to visit your attractions$", s)
	if m != null:
		return {"on": "EV_DID", "who": "YOU", "is": {"visit_roll": true}, "n_is": int(m.get_string(1))}
	m = _m("^you (?:put|place) an? (?:(name|art|ability|power and toughness) )?sticker(?: on (~|a creature))?$", s)
	if m != null:
		var out := {"on": "EV_STICKER", "who": "YOU"}
		if m.get_string(1) != "":
			out["is"] = {str(KINDS[m.get_string(1)]).to_lower(): true}
		if m.get_string(2) == "~":
			out["scope"] = "SELF"
		elif m.get_string(2) != "":
			out.merge({"scope": "ANY", "filter": {"type": "creature"}})
		return out
	return {}


## ("... if you control an Employee, a Performer, or a Robot, ... If you control all three, ...")
static var _three: Array = []


static func condition(r: OracleIr, t: String) -> Dictionary:
	if t in ["you've visited an attraction this turn", "you visited an attraction this turn"]:
		return {"amount": {"expr": "TURN", "of": "FACT", "who": "YOU", "fact": "visited"}, "n_min": 1}
	## "you control an Employee, a Performer, or a Robot" ... "you control all three"
	var m := _m("^you control an? ([a-z]+) or an? ([a-z]+) or an? ([a-z]+)$", t)
	if m != null:
		var kinds: Array = []
		for i in [1, 2, 3]:
			var q := OracleIr.LateWords._things(r, m.get_string(i))
			if q.is_empty():
				return {}
			kinds.append({"controls": q.merged({"controller": "SOURCE_CONTROLLER"}), "min": 1})
		_three = kinds
		return {"any": kinds}
	if t == "you control all three" and not _three.is_empty():
		return {"all": _three}
	return {}


static func count(r: OracleIr, phrase: String) -> Variant:
	var p := phrase.strip_edges().to_lower()
	if p in ["attractions you've visited this turn", "attraction you've visited this turn"]:
		return {"expr": "TURN", "of": "FACT", "who": "YOU", "fact": "visited"}
	if p in ["unique vowels on that sticker", "unique vowel on that sticker"]:
		return {"expr": "STICKERS", "of": "VOWELS"}
	if p in ["supertypes, card types, and subtypes it has", "supertypes, card types, and subtypes ~ has"]:
		return {"expr": "STICKERS", "of": "TYPE_LINE"}
	var m := _m("^([a-z])'s in name stickers on ~$", p)
	if m != null:
		return {"expr": "STICKERS", "of": "LETTER", "letter": m.get_string(1)}
	m = _m("^name stickers? on (?:~|it)(?: with (\\w+) or (more|fewer) letters)?( that begins with the chosen letter)?$", p)
	if m != null:
		var out := {"expr": "STICKERS", "of": "NAMES"}
		if m.get_string(1) != "":
			out["min" if m.get_string(2) == "more" else "max"] = OracleIr._num(m.get_string(1))
		if m.get_string(3) != "":
			out["starts"] = true
		return out
	m = _m("^(permanents you control|cards in your graveyard) with an? (?:(name|art|ability|power and toughness) )?stickers?(?: on (?:it|them))?$", p)
	if m != null:
		var like := {"stickered": KINDS[m.get_string(2)] if m.get_string(2) != "" else true}
		return {"query": like.merged({"permanent": true, "controller": "SOURCE_CONTROLLER"} if m.get_string(1).begins_with("perm") else {"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER"})}
	return null


static func amount(phrase: String) -> Variant:
	if _m("^the amount of generic mana in that spell's mana cost$", phrase.strip_edges()) != null:
		return {"expr": "TRIGGER_GENERIC"}
	return null


# --- Lines ----------------------------------------------------------------------------------------------------------------------------------------------

static func line(def: CardDefinition, t: String) -> Array:
	## "Equipped creature gets +1/+1 and has all abilities of ability stickers on ~."
	if _m("^equipped creature gets \\+1/\\+1 and has all abilities of ability stickers on ~$", t) != null:
		return [OracleIr._st({"scope": "EQUIPPED", "power": 1, "toughness": 1}), OracleIr._st({"scope": "EQUIPPED", "sticker_abilities": "SELF"})]
	if _m("^~ has all abilities of ability stickers on other permanents you own and cards in your graveyard$", t) != null:
		return [OracleIr._st({"scope": "SELF", "sticker_abilities": "OTHERS"})]
	## "Enchanted creature gets +2/+0 for each name sticker on ~ with seven or fewer letters."
	var each := _m("^enchanted creature gets \\+(\\d)/\\+(\\d) for each (name sticker on ~.*)$", t)
	if each != null:
		var stuck: Variant = count(OracleIr.new(), each.get_string(3))
		if stuck == null:
			return []
		return [OracleIr._st({"scope": "ENCHANTED", "power": 0, "toughness": 0, "x_power": (stuck as Dictionary).merged({"mult": int(each.get_string(1))}),
			"x_toughness": (stuck as Dictionary).merged({"mult": int(each.get_string(2))})})]
	## "Once each turn, you may pay {1} to reroll one or more dice you rolled."
	var reroll := _m("^once each turn, you may pay ((?:\\{\\d+\\})+) to reroll one or more dice you rolled$", t)
	if reroll != null:
		return [OracleIr._st({"scope": "NONE", "reroll": reroll.get_string(1)})]
	## "{X}, {T}: Exile target instant or sorcery card with mana value X from your graveyard and choose an Attraction you control that doesn't have a midway
	## counter on it. Put a midway counter on it. For as long as that Attraction is on the battlefield, whenever you visit it, copy the exiled card. You may ..."
	var side := _m("^(\\{X\\}, \\{T\\}: Exile target instant or sorcery card with mana value X from your graveyard) and choose an Attraction you control that doesn't have an? ([a-z]+) counter on it\\. Put an? \\2 counter on it\\. For as long as that Attraction is on the battlefield, whenever you visit it, copy the exiled card\\. You may cast the copy without paying its mana cost$", t)
	if side != null:
		var taken := OracleIr._read_clean(def, side.get_string(1) + ".")
		if taken.size() != 1 or OracleIr.has_note(taken):
			return []
		((taken[0] as Dictionary)["effects"] as Array).append({"kind": "SIDESHOW", "params": {"name": side.get_string(2).to_lower()}})
		return taken
	## "~'s power is equal to the number of permanents you control with an art sticker plus the number of cards in your graveyard with an art sticker."
	var m := _m("^~'s power is equal to the number of (permanents you control with an? \\w+ sticker) plus the number of (cards in your graveyard with an? \\w+ sticker)$", t)
	if m != null:
		var r := OracleIr.new()
		return [OracleIr._st({"scope": "SELF", "cda_pt": [{"expr": "SUM", "of": [count(r, m.get_string(1)), count(r, m.get_string(2))]}, null]})]
	## "Whenever you place a sticker, create a Treasure token. If it's an art sticker, instead create two Treasure tokens."
	m = _m("^(whenever you place a sticker), ([^.]+)\\. if it's an art sticker, instead ([^.]+)$", t)
	if m != null:
		var out: Array = []
		for k in 2:
			var one := OracleIr._read_clean(def, "%s, %s." % [m.get_string(1), m.get_string(2 + k)])
			if one.size() != 1 or OracleIr.has_note(one):
				return []
			((one[0] as Dictionary)["trigger"] as Dictionary)["is"] = {"art": k == 1}
			out.append(one[0])
		return out
	## "At the beginning of each combat, you may have ~'s base power become equal to the total power of all stickers on permanents you control and its
	## base toughness become equal to those stickers' total toughness."
	m = _m("^(at the beginning of each combat), you may have ~'s base power become equal to the total power of all stickers on permanents you control and its base toughness become equal to those stickers' total toughness$", t)
	if m != null:
		var plain := OracleIr._read_clean(def, "%s, you may have ~ get +1/+1 until end of turn." % m.get_string(1))
		if plain.size() != 1 or OracleIr.has_note(plain):
			return []
		var fxs: Array = (plain[0] as Dictionary)["effects"]
		var last: Dictionary = (fxs[-1] as Dictionary)["params"]
		if str((fxs[-1] as Dictionary)["kind"]) != "PUMP":
			return []
		for k2 in ["power", "toughness", "keywords"]:
			last.erase(k2)
		last["duration"] = "PERMANENT"
		last["base_pt"] = [{"expr": "STICKERS", "of": "POWER"}, {"expr": "STICKERS", "of": "TOUGHNESS"}]
		return plain
	return []


# --- Sticker sheets -----------------------------------------------------------------------------------------------------------------------------------------

## Whether the engine does what a line of a sticker sheet says: a size, or an ability every word of which is read.
static func sheet_line_reads(db: CardDatabase, text: String) -> bool:
	var st := Fair.sticker_of(text)
	if st.is_empty():
		return false
	if str(st["kind"]) == "PT":
		return true
	if Fair.gives(str(st["text"])).has("keywords") or Fair.gives(str(st["text"])).has("grant"):
		return true
	var d := CardDefinition.new()
	d.name = "~"
	d.type_line = "Creature"
	d.power = "1"
	d.toughness = "1"
	d.oracle_text = str(Fair.gives(str(st["text"]))["text"])
	d.abilities = db._read_oracle(d)
	if LayerManager.granted_abilities(d.oracle_text).is_empty():
		return false
	var status := db._face_status(d)
	return not status.is_empty() and status.all(func(row: Dictionary) -> bool: return bool(row["read"]))
