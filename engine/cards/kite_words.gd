extends "res://engine/cards/reading.gd"
## Rules text that is still left after IbisWords, asked after it. What these write is carried out by engine/abilities/kite_effects.gd.
## Whole lines of permanents are in KiteLines (kite_lines.gd).
## No class_name: preload it (IbisWords.KiteWords).

const KiteLines := preload("res://engine/cards/kite_lines.gd")
const KiteRows := preload("res://engine/cards/kite_rows.gd")
const LinnetRows := preload("res://engine/cards/linnet_rows.gd")
const DipperRows := preload("res://engine/cards/dipper_rows.gd")
const DipperLines := preload("res://engine/cards/dipper_lines.gd")
const MerlinRows := preload("res://engine/cards/merlin_rows.gd")
const MerlinLines := preload("res://engine/cards/merlin_lines.gd")
const OspreyRows := preload("res://engine/cards/osprey_rows.gd")
const OspreyLines := preload("res://engine/cards/osprey_lines.gd")
const GannetLines := preload("res://engine/cards/gannet_lines.gd")

## The rows as they're used: {plain, pattern, start (its first words), effects, targets}.
static var _ready_rows: Array = []
static var _said_rows: Array = []


static func sentence(r: OracleIr, s: String) -> bool:
	return _row(r, s) or _afterwards(r, s) or _alone(r, s) or DipperLines.sentence(r, s) or MerlinLines.sentence(r, s)


## Several printed sentences told as one (ExtraWords.said_plainly): [a part of them, a pattern for them, the one sentence].
static func rewordings() -> Array:
	if _said_rows.is_empty():
		_said_rows = KiteRows.OTHER_WORDS + LinnetRows.OTHER_WORDS + DipperRows.OTHER_WORDS + MerlinRows.OTHER_WORDS + OspreyRows.OTHER_WORDS
		for row in KiteRows.ROWS + LinnetRows.ROWS + DipperRows.ROWS + MerlinRows.ROWS + OspreyRows.ROWS:
			## (written as a part and a pattern when the words don't fit)
			if row[0] is Array:
				_said_rows.append([str(row[0][0]), "(?i)" + str(row[0][1]), str(row[1])])
				continue
			var part := ""
			for piece in RegEx.create_from_string("\\$\\d").sub(str(row[0]), "\n", true).split("\n"):
				if piece.length() > part.length():
					part = piece
			_said_rows.append([part, "(?i)" + _pattern(str(row[0])), str(row[1])])
	return _said_rows


## Words with "$1", "$2" ... standing for a number or a word.
static func _pattern(words: String) -> String:
	var out := RegEx.create_from_string("([\\\\.^|?*+()\\[\\]{}])").sub(words, "\\$1", true)
	for n in range(1, 10):
		var at := out.find("$%d" % n)
		if at < 0:
			continue
		out = out.substr(0, at) + "(?<n%d>[^.,\\n]+?)" % n + out.substr(at + 2).replace("$%d" % n, "\\k<n%d>" % n)
	## (the permanent that gives this ability: "@" as it's printed, "@123" once it's given)
	return out.replace("@", "@(?<giver>\\d*)")


static func _row(r: OracleIr, s: String) -> bool:
	if _ready_rows.is_empty():
		for row in KiteRows.ROWS + LinnetRows.ROWS + DipperRows.ROWS + MerlinRows.ROWS + OspreyRows.ROWS:
			var plain := str(row[1]).trim_suffix(".")
			_ready_rows.append({"start": plain.get_slice("$", 0).get_slice("@", 0).to_lower(), "pattern": RegEx.create_from_string("(?i)^" + _pattern(plain) + "$"), "effects": row[2], "targets": row[3] if row.size() > 3 else []})
	var low := s.to_lower()
	for row in _ready_rows:
		if not low.begins_with(str(row["start"])):
			continue
		var m := (row["pattern"] as RegEx).search(s)
		if m == null:
			continue
		var slots: Array = []
		var it := _it(r)
		for t in row["targets"]:
			var i := int(r._add_target(str(t[0]), _fill(t[1], m, slots + [it])))
			if i < 0:
				return false
			var more: Dictionary = _fill(t[2], m, slots + [it]) if (t as Array).size() > 2 else {}
			## ("up to three target ...": so many slots of one)
			var times: int = int(more["times"]) if more.get("times") is int else 1
			if more.get("times") is int:
				more.erase("times")
			(r._targets[i] as Dictionary).merge(more, true)
			slots.append(i)
			for _again in times - 1:
				var j := int(r._add_target(str(t[0]), _fill(t[1], m, slots + [it])))
				(r._targets[j] as Dictionary).merge(more, true)
		slots.append(it)
		for fx in row["effects"]:
			_add(r, str(fx[0]), _fill(fx[1] if (fx as Array).size() > 1 else {}, m, slots))
		return true
	return false


## The same with what the words said put in: "$1" a number, "$w1" words, "$k1" a subtype, "#0" a target's number.
static func _fill(v: Variant, m: RegExMatch, slots: Array) -> Variant:
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _fill(v[k], m, slots)
		return d
	if v is Array:
		return (v as Array).map(func(x: Variant) -> Variant: return _fill(x, m, slots))
	if not v is String or (not (v as String).contains("$") and not (v as String).contains("#")):
		return v
	var t := v as String
	if t.begins_with("$w"):
		return m.get_string("n" + t.substr(2)).to_lower()
	if t.begins_with("$k"):
		return SubtypeDb.canonical(m.get_string("n" + t.substr(2)))
	if t.begins_with("$"):
		return OracleIr._num(m.get_string("n" + t.substr(1)))
	if t == "#it":
		return int(slots[-1])
	if t == "#giver":
		return int(m.get_string("giver"))
	for i in slots.size() - 1:
		if t == "#%d" % i:
			return int(slots[i])
		t = t.replace("#%d" % i, str(slots[i]))
	return t


## What follows something that was just done.
static func _afterwards(r: OracleIr, s: String) -> bool:
	var last := str(r._effects.back()["kind"]) if not r._effects.is_empty() else ""
	var was: Dictionary = r._effects.back()["params"] if last != "" else {}
	if last == "CREATE_TOKEN" and _m("^the token enters tapped and attacking that player$", s) != null:
		was["tapped"] = true
		was["attacking"] = "DEFENDER"
		return true
	## (the abilities were lent with it: Grell Philosopher)
	var hue := _m("^you may spend (white|blue|black|red|green) mana as though it were mana of any color to activate those abilities$", s)
	if last == "SHARE_ACTS" and hue != null:
		was["loose"] = hue.get_string(1).to_upper()
		return true
	if last == "PERMIT" and _m("^that card has undaunted while exiled$", s) != null:
		was["less"] = "OPPONENTS"
		return true
	if last == "ZONE_PLAY" and was.get("spec") is Dictionary:
		var dear := _m("^if that spell doesn't target (.+), it costs (\\{\\d+\\}) more to cast this way$", s)
		if dear != null:
			var spared := _things(r, dear.get_string(1))
			if spared.is_empty():
				return false
			(was["spec"] as Dictionary)["dearer"] = {"mana": dear.get_string(2), "unless": spared}
			return true
	## ("Target opponent exiles the top X cards of their library face down. You may look at those cards for as long as they remain exiled")
	if _m("^you may look at (?:those cards|that card|it) for as long as (?:they|it) remains? exiled$", s) != null:
		for i in range(r._effects.size() - 1, -1, -1):
			if str(r._effects[i]["kind"]) == "EXILE_TOP" and r._effects[i]["params"].has("face_down"):
				r._effects[i]["params"]["face_down"] = "LOOK"
				return true
		## (said about what each of several players did: Outrageous Robbery, Ixhel)
		var inner: Array = was.get("do", []) if last == "AS_PLAYERS" else []
		if inner.size() == 1 and str(inner[0]["kind"]) == "EXILE_TOP" and inner[0]["params"].has("face_down"):
			var off: Dictionary = (inner[0]["params"] as Dictionary).duplicate(true)
			off.erase("as_seat")
			off.merge({"who": was["who"], "face_down": "LOOK"}, true)
			r._effects[-1] = {"kind": "EXILE_TOP", "params": off}
			return true
		return false
	if last == "PERMIT" and _m("^if you cast a spell this way, you may spend mana as though it were mana of any type to cast it$", s) != null:
		was["any"] = "TYPE"
		return true
	if last == "SHIELD" and _m("^what is prevented this way is dealt back by ~ to the creature it came from or to its source's controller$", s) != null:
		was["then"] = [{"effects": [{"kind": "BACK_AT", "params": {}}]}]
		return true
	if last == "ASSIMILATE" and _m("^(?:they|that player) puts? the rest on the bottom(?: of their library)? in a random order$", s) != null:
		return _add(r, "EXILED_REST", {"cards": "ALL", "to": "BOTTOM"})
	## (a spell cast by what happens later)
	if last == "LATER" and _m("^if that spell would be put into (?:your|a) graveyard, exile it instead$", s) != null:
		var fxs: Array = (was["ability"] as Dictionary)["effects"]
		if not fxs.is_empty() and str(fxs.back()["kind"]) == "CAST_EXILED":
			(fxs.back()["params"] as Dictionary)["exile_after"] = true
			return true
		return false
	if last == "BECOME_CREATURE" and was.has("moved"):
		var more := _m("^put (an?|\\w+) (\\+1/\\+1|\\w+) counters? on it for each (.+)$", s)
		var n: Variant = r._count_expr(more.get_string(3)) if more != null else null
		if n is Dictionary and not (n as Dictionary).is_empty():
			var per := OracleIr._num(more.get_string(1))
			return _add(r, "PUT_COUNTER", {"moved": true, "name": more.get_string(2).to_lower(), "n": n if per == 1 else (n as Dictionary).merged({"mult": per})})
	return false


## Instructions that stand on their own.
static func _alone(r: OracleIr, s: String) -> bool:
	if _m("^you may return one of those \\w+ to its owner's hand$", s) != null:
		return _add(r, "ONE_HOME", {"only": true})
	var m := _m("^both of them get \\+(\\d)/\\+(\\d) with (\\w+) this turn, in which they attack when able$", s)
	if m != null:
		var it := _it(r)
		if it < 0:
			return false
		for who in [{"self": true}, {"target": it}]:
			_add(r, "PUMP", {"power": int(m.get_string(1)), "toughness": int(m.get_string(2)), "keywords": [_big(m.get_string(3)), "Must attack"], "duration": "END_OF_TURN"}.merged(who))
		return true
	m = _m("^exile up to one (.+) card from that player's graveyard$", s)
	if m != null:
		var kind := _cards(r, m.get_string(1))
		var seat := _seat_slot(r)
		return not kind.is_empty() and _add(r, "SEARCH", {"whose": "TARGET_%d" % seat if seat >= 0 else r._that_player_who(), "zones": ["GRAVEYARD"], "picks": [{"filter": kind, "n": 1, "up_to": true}], "to": "EXILE"})
	if _m("^for as long as you control ~, you may cast the exiled card during your turn by waterbending \\{x\\} rather than paying its mana cost$", s) != null:
		return _add(r, "PERMIT", {"cond": {"my_turn": true}, "cast_only": true, "instead": "MV", "bend": true, "until": "SOURCE"})
	if _m("^the exiled card may be played this turn by whoever dealt that damage, with mana of any color$", s) != null:
		return _add(r, "PERMIT", {"who": "DAMAGE_SOURCE_CONTROLLER", "until": "TURN", "any": "COLOR"})
	if _m("^you may play that card without paying its mana cost for as long as ~ remains on the battlefield$", s) != null:
		return _add(r, "PERMIT", {"free": true, "until": "STAYS"})
	m = _m("^it's a (\\w+) artifact with \"([^\"]+?)[,.]?\",? and (?:it )?loses all other card types$", s)
	if m != null:
		var text := m.get_string(2) + "."
		return OracleIr.quote_reads(text) and _add(r, "PUMP", {"moved": true, "power": 0, "toughness": 0, "keywords": [], "grant_text": text, "duration": "PERMANENT",
			"change": {"card_set": ["Artifact"], "subtype_set": [_big(m.get_string(1).to_lower())]}})
	if _m("^sacrifice that token unless you pay an amount of \\{e\\} equal to its mana value$", s) != null:
		return _add(r, "ENERGY_OR_LOSE", {"created": true})
	if _m("^put any of those cards you didn't play into your graveyard$", s) != null:
		return _add(r, "EXILED_REST", {"cards": "ALL", "to": "GRAVEYARD"})
	m = _m("^return the exiled card to the battlefield( tapped)?$", s)
	if m != null:
		return _add(r, "EXILED_REST", {"cards": "WITH", "to": "BATTLEFIELD", "tapped": m.get_string(1) != ""})
	m = _m("^put (\\w+) counters on any number of target (.+), each an? (\\d+)/(\\d+) (\\w+) (\\w+) creature as well while it has one$", s)
	if m != null:
		var lands := _things(r, m.get_string(2))
		var tone := str(OracleIr.COLOR_LETTERS.get(m.get_string(5).to_lower(), ""))
		if lands.is_empty() or tone == "":
			return false
		var slot := int(r._add_target("PERMANENT", lands))
		(r._targets[slot] as Dictionary).merge({"any_number": true, "optional": true}, true)
		var name := m.get_string(1).to_lower()
		_add(r, "PUT_COUNTER", {"name": name, "n": 1, "target": slot, "each_target": slot})
		return _add(r, "BECOME_CREATURE", {"power": int(m.get_string(3)), "toughness": int(m.get_string(4)), "colors": [tone], "subtypes": [SubtypeDb.canonical(m.get_string(6))],
			"keywords": [], "duration": {"while": "COUNTER", "name": name}, "target": slot, "each_target": slot})
	m = _m("^put a counter on ~ for each keyword another target creature has that ~ lacks among (.+)$", s)
	if m != null:
		var words := KiteLines._names(m.get_string(1))
		if words.any(func(w: String) -> bool: return KeywordDb.lookup(_big(w)).is_empty()):
			return false
		return _add(r, "KEY_COUNTERS", {"target": int(r._add_target("PERMANENT", {"type": "creature", "other": true})), "words": words})
	if _m("^put a \\+1/\\+1 counter on your ring-bearer$", s) != null:
		return _add(r, "PUT_COUNTER", {"name": "+1/+1", "n": 1, "each": {"type": "creature", "controller": "SOURCE_CONTROLLER", "ring_bearer": true}})
	if _m("^you may cast a copy of the card noted for ~ without paying its mana cost$", s) != null:
		return _add(r, "COPY_NOTED", {})
	m = _m("^~ gets its share of the results until end of turn, with (.+) for the others$", s)
	if m != null:
		return _add(r, "SHARES", {"words": KiteLines._names(m.get_string(1).replace(" or ", ", "))})
	m = _m("^return target creature card from an opponent's graveyard to the battlefield under their control with an? (\\w+) counter on it$", s)
	if m != null:
		var dead := int(r._add_target("CARD_IN_ZONE", {"zone": "GRAVEYARD", "type": "creature", "controller": "OPPONENT"}))
		_add(r, "RETURN_FROM_GRAVEYARD", {"target": dead, "to": "BATTLEFIELD"})
		return _add(r, "PUT_COUNTER", {"moved": true, "name": m.get_string(1).to_lower(), "n": 1})
	m = _m("^for as long as that creature has an? (\\w+) counter on it, it is goaded, can't attack you or (?:a permanent|permanents) you control, and can't block creatures you control$", s)
	if m != null:
		return _add(r, "PUMP", {"moved": true, "power": 0, "toughness": 0, "keywords": ["Goaded", "Can't attack you or your planeswalkers", "Can't block creatures you control"],
			"duration": {"while": "COUNTER", "name": m.get_string(1).to_lower()}})
	m = _m("^(~|each (.+)) gains all activated abilities of (target .+) until end of turn$", s)
	if m != null:
		var model := _aim(r, m.get_string(3))
		if model < 0:
			return false
		if m.get_string(2) == "":
			return _add(r, "SHARE_ACTS", {"target": model, "self": true})
		var group := _things(r, m.get_string(2))
		return not group.is_empty() and _add(r, "SHARE_ACTS", {"target": model, "each": group})
	return _assimilates(r, s)


## Assimilate: a card goes onto the battlefield under your control, or you gain control of a permanent, with a +1/+1 counter either way; it's a
## Borg artifact creature and loses all other creature types.
static func _assimilates(r: OracleIr, s: String) -> bool:
	if _m("^assimilate an? creature card exiled with (?:~|it)$", s) != null:
		return _add(r, "ASSIMILATE", {"cards": "WITH"})
	if _m("^assimilate that card$", s) != null and not _of_kind(r, ["EXILE_UNTIL"]).is_empty():
		return _add(r, "ASSIMILATE", {"cards": "IT"})
	if _m("^for each opponent, assimilate up to one target creature card from that player's graveyard that was put there from the battlefield this turn$", s) != null:
		var fallen := int(r._add_target("CARD_IN_ZONE", {"zone": "GRAVEYARD", "type": "creature", "controller": "OPPONENT", "put_there": "BATTLEFIELD"}))
		(r._targets[fallen] as Dictionary)["optional"] = true
		return _add(r, "ASSIMILATE", {"target": fallen})
	var m := _m("^assimilate target creature card from (a|an opponent's) graveyard$", s)
	if m != null:
		var q := {"zone": "GRAVEYARD", "type": "creature", "any_owner": true}
		if m.get_string(1).to_lower() != "a":
			q["controller"] = "OPPONENT"
		return _add(r, "ASSIMILATE", {"target": int(r._add_target("CARD_IN_ZONE", q))})
	m = _m("^assimilate (target [^,.]*creature[^,.]*)$", s)
	if m != null:
		var it := _aim(r, m.get_string(1))
		return it >= 0 and _add(r, "ASSIMILATE", {"target": it})
	if _m("^exile the borg assimilated with (?:~|this saga), then return it to the battlefield under its owner's control$", s) != null:
		return _add(r, "ASSIMILATE", {"home": true})
	return false


static func amount(r: OracleIr, p: String) -> Variant:
	return MerlinLines.count(r, p) if p.contains(" as ") else null


static func count(r: OracleIr, p: String) -> Variant:
	if _m("^permanents? you own that your opponents control$", p) != null:
		return {"query": {"permanent": true, "owner": "SOURCE_CONTROLLER", "controller": "OPPONENT"}}
	return MerlinLines.count(r, p)


static func condition(r: OracleIr, t: String) -> Dictionary:
	var got := DipperLines.condition(r, t)
	if got.is_empty():
		got = MerlinLines.condition(r, t)
	if got.is_empty():
		got = OspreyLines.condition(r, t)
	return got if not got.is_empty() else GannetLines.condition(r, t)


static func header(_r: OracleIr, _h: String) -> Dictionary:
	return {}


static func line(def: CardDefinition, t: String) -> Array:
	var got := KiteLines.line(def, t)
	if got.is_empty():
		got = DipperLines.line(def, t)
	if got.is_empty():
		got = MerlinLines.line(def, t)
	if got.is_empty():
		got = OspreyLines.line(def, t)
	return got if not got.is_empty() else GannetLines.line(def, t)
