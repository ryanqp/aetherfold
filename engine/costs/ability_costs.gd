extends RefCounted
## Costs of activated abilities besides mana, {T} and the oldest few of CostManager (CR 118, 602.1a, 602.2b): "Exile ~", "Discard ~",
## "Sacrifice X lands", "Remove any number of charge counters from ~", "Tap another untapped creature you control", "Collect evidence 3" ...
## One reader (read), one planner (plan) and one payer (pay). OracleIr._costs keeps what read() makes as {"kind": "PART", "part": {...}}.
##
## A part: {"kind", "n", "query", "text"} and what its kind needs.
##   cards       sacrifice / discard / exile (a permanent) / exile_gy / exile_hand / return / tap / untap / reveal / hand_top / gy_bottom /
##               process (to its owner's graveyard from exile) / exiled_with (the same, for a card ~ exiled) /
##               material (exile permanents you control and/or cards in your graveyard: craft, CR 702.167; `yard_only`)
##   n           a number, "X" (named as it's activated), "any" (any number), "some" (one or more), "upto" (up to `max`), "all"
##   counters    uncounter: `name` ("" = any kind), `from` self / one (a permanent of yours) / among; counter: -1/-1 counters on a creature
##   ~ itself    exile_self / return_self / bottom_self (they go once the ability is on the stack), exert, unattach;
##               discard_self / reveal_self / exile_self_hand (activated from the hand); yard_self (from the graveyard to the library)
##   others      mill / exile_top / exile_top_gy / energy / life / evidence / roll (`sides`: a die) / tap_host / sac_host / giver (`act`: sacrifice, unattach, exile
##               or tap the permanent `id` that gave the ability)
## Flags: `other` (not ~), `mv_x` (each has mana value X), `random`, `share` ("subtype", "color", "name", "no_name": what the cards have in
## common), `yard` ("ANY", "SAME": from any graveyard, a single one), `power` (tap any number with that much total power), `mv_sum` (any
## number, and X is their total mana value).
##
## What was paid is kept for the effects: the ability's ctx has `cost` {n, power, toughness, mv}, `amount` (how many: "that many") and the
## exiled cards ("the exiled card").

const CastCosts = preload("res://engine/costs/cast_costs.gd")
const PlayEffects = preload("res://engine/abilities/play_effects.gd")
const BF := EngineEnums.ZoneId.BATTLEFIELD
const HAND := EngineEnums.ZoneId.HAND
const GY := EngineEnums.ZoneId.GRAVEYARD
const LIB := EngineEnums.ZoneId.LIBRARY
const EX := EngineEnums.ZoneId.EXILE

const NUM := "(any number of|one or more|up to three|a|an|another|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fifteen|twenty|fifty|x|all|\\d+)"
const CARD_KINDS := ["sacrifice", "discard", "exile", "exile_gy", "exile_hand", "return", "tap", "untap", "reveal", "hand_top", "gy_bottom", "process", "exiled_with", "material", "unhitch", "exile_spell"]
## ~ goes away as these are paid, after the ability is on the stack.
const LEAVES := ["exile_self", "return_self", "bottom_self", "discard_self", "exile_self_hand", "yard_self"]
const FROM_HAND := ["discard_self", "reveal_self", "exile_self_hand"]
const COUNTED := ["X", "any", "some", "upto"]
const Siskin := preload("res://engine/abilities/siskin_effects.gd")


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string(pattern).search(s)


# --- Reading ----------------------------------------------------------------------------------------------

## One cost, lower case ("exile ~ and two other cards named ~ from your graveyard"): the ways to pay it, each a list of parts that are all
## paid ("forage" has two). [] when it isn't understood.
static func read(text: String) -> Array:
	var p := text.strip_edges()
	if p == "forage":
		return [[{"kind": "exile_gy", "n": 3, "query": {}, "text": "exile three cards from your graveyard"}],
			[{"kind": "sacrifice", "n": 1, "query": {"subtype": "Food"}, "text": "sacrifice a Food"}]]
	## "Pay 2 life or {2}"
	var m := _m("^pay (\\d+) life or (" + CastCosts.MANA + ")$", p)
	if m != null:
		return [[{"kind": "life", "n": int(m.get_string(1)), "text": "pay %s life" % m.get_string(1)}], [{"kind": "mana", "cost": m.get_string(2).to_upper()}]]
	## "Sacrifice an artifact or discard a nonland card"
	m = _m("^(sacrifice .+?) or (discard .+)$", p)
	if m != null:
		var two := [_parts(m.get_string(1)), _parts(m.get_string(2))]
		return two if not two.any(func(w: Array) -> bool: return w.is_empty()) else []
	var parts := _parts(p)
	return [parts] if not parts.is_empty() else []


static func _parts(p: String) -> Array:
	## "Remove five quest counters from ~ and sacrifice it"
	var m := _m("^(remove .+) and (sacrifice|exile|return) (?:it|~)( to its owner's hand)?$", p)
	if m != null and (m.get_string(2) == "return") == (m.get_string(3) != ""):
		var first := _parts(m.get_string(1))
		return first + [{"kind": {"sacrifice": "sac_self", "exile": "exile_self", "return": "return_self"}[m.get_string(2)], "text": "%s ~%s" % [m.get_string(2), m.get_string(3)]}] if not first.is_empty() else []
	var one := _one(p)
	if not one.is_empty():
		return [one]
	## "Sacrifice ~ and a creature you control", "Sacrifice two lands and ~", "Exile ~ and two other cards named ~ from your graveyard"
	m = _m("^(sacrifice|exile) ~ and (.+)$", p)
	if m != null:
		var rest := _parts(m.get_string(1) + " " + m.get_string(2))
		if rest.is_empty() or rest.any(func(r: Dictionary) -> bool: return str(r.kind) in ["discard", "reveal"]):
			return []
		## (from the graveyard: ~ is exiled from there too)
		var gone := "sac_self" if m.get_string(1) == "sacrifice" else ("exile_self_gy" if p.ends_with("from your graveyard") else "exile_self")
		for r2 in rest:
			(r2 as Dictionary)["other"] = true
		return rest + [{"kind": gone, "text": "%s ~" % m.get_string(1)}]
	m = _m("^(sacrifice|exile) (.+?),? and ~$", p)
	if m != null:
		var rest2 := _parts(m.get_string(1) + " " + m.get_string(2))
		if rest2.is_empty():
			return []
		for r3 in rest2:
			(r3 as Dictionary)["other"] = true
		return rest2 + [{"kind": "sac_self" if m.get_string(1) == "sacrifice" else "exile_self", "text": "%s ~" % m.get_string(1)}]
	## "Sacrifice a blue creature, a black creature, and a red creature": three of them.
	m = _m("^sacrifice (an? [^,]+(?:, an? [^,]+)*)(?:,? and|,) (an? [^,]+)$", p)
	if m != null:
		var each: Array = []
		for w in m.get_string(1).split(", ") + PackedStringArray([m.get_string(2)]):
			var got := _one("sacrifice " + str(w))
			if got.is_empty():
				return []
			each.append(got)
		return each
	return []


static func _one(p: String) -> Dictionary:
	var whole := {"exile ~": "exile_self", "return ~ to its owner's hand": "return_self", "put ~ on the bottom of its owner's library": "bottom_self", "exert ~": "exert",
		"unattach ~": "unattach", "discard ~": "discard_self", "reveal ~ from your hand": "reveal_self", "exile ~ from your hand": "exile_self_hand",
		"put ~ from your graveyard on the bottom of your library": "yard_self", "sacrifice ~": "sac_self", "reveal your hand": "show_hand"}
	if whole.has(p):
		return {"kind": whole[p], "text": p}
	## (the Equipment or Aura that gave the ability: OracleIr._name_giver)
	var m := _m("^(sacrifice|unattach|exile|tap) @(\\d*)$", p)
	if m != null:
		return {"kind": "giver", "act": m.get_string(1), "id": int(m.get_string(2)), "text": p}
	## "Unattach an Equipment from ~" (that stays on the battlefield)
	if p == "unattach an equipment from ~":
		return {"kind": "unhitch", "n": 1, "query": {"subtype": "Equipment"}, "attached": true, "text": p}
	m = _m("^tap enchanted (?:creature|land|artifact|permanent)$", p)
	if m != null:
		return {"kind": "tap_host", "text": p}
	if _m("^sacrifice enchanted (?:creature|land|artifact|permanent)$", p) != null:
		return {"kind": "sac_host", "text": p}
	var fixed := _counters(p)
	if not fixed.is_empty():
		return fixed
	## Energy (CR 107.14) and life
	m = _m("^pay ((?:\\{e\\})+)$", p)
	if m != null:
		return {"kind": "energy", "n": m.get_string(1).count("{e}"), "text": p}
	m = _m("^pay " + NUM + " \\{e\\}$", p)
	if m != null:
		return {"kind": "energy", "n": _count(m.get_string(1)), "text": p}
	if p == "pay x life":
		return {"kind": "life", "n": "X", "text": p}
	m = _m("^roll a d(\\d+)$", p)
	if m != null:
		return {"kind": "roll", "sides": int(m.get_string(1)), "text": p}
	if p == "pay half your life, rounded up":
		return {"kind": "life", "n": "half", "text": p}
	m = _m("^pay (\\d+) life for each ([a-z0-9+/-]+) counter on ~$", p)
	if m != null:
		return {"kind": "life", "n": {"expr": "SELF_COUNTERS", "name": m.get_string(2), "mult": int(m.get_string(1))}, "text": p}
	## The top of the library
	m = _m("^mill " + NUM + " cards?$", p)
	if m != null:
		return {"kind": "mill", "n": _count(m.get_string(1)), "text": p}
	m = _m("^exile the top (?:" + NUM + " )?cards? of your library$", p)
	if m != null:
		return {"kind": "exile_top", "n": _count(m.get_string(1)) if m.get_string(1) != "" else 1, "text": p}
	m = _m("^exile the top (creature )?card of your graveyard$", p)
	if m != null:
		return {"kind": "exile_top_gy", "n": 1, "query": {"type": "creature"} if m.get_string(1) != "" else {}, "text": p}
	m = _m("^collect evidence (\\d+)$", p)
	if m != null:
		return {"kind": "evidence", "n": int(m.get_string(1)), "text": p}
	m = _m("^blight (\\d+)$", p)
	if m != null or p == "put a -1/-1 counter on a creature you control":
		return {"kind": "counter", "n": int(m.get_string(1)) if m != null else 1, "query": {"type": "creature"}, "text": p}
	return _cards(p)


## "Remove X storage counters from ~", "Remove a counter from a creature you control", "Remove two +1/+1 counters from among creatures you control"
static func _counters(p: String) -> Dictionary:
	## "Remove a +1/+1 counter or a charge counter from a permanent you control"
	var either := _m("^(remove an? )([a-z0-9+/-]+) counter or an? ([a-z0-9+/-]+) (counter from .+)$", p)
	if either != null:
		var one := _counters(either.get_string(1) + either.get_string(2) + " " + either.get_string(4))
		if not one.is_empty():
			one["name"] = either.get_string(2) + "|" + either.get_string(3)
			one["text"] = p
		return one
	var m := _m("^remove " + NUM + " (?:([a-z0-9+/-]+) )?counters? from (.+)$", p)
	if m == null:
		return {}
	var n: Variant = _count(m.get_string(1))
	var out := {"kind": "uncounter", "n": n, "name": m.get_string(2), "text": p}
	var from := m.get_string(3)
	if from == "~":
		out["from"] = "self"
		return out
	var gv := _m("^@(\\d*)$", from)
	if gv != null:
		out["from"] = "self"
		out["id"] = int(gv.get_string(1))
		return out
	## "Remove a time counter from a permanent you control or suspended card you own"
	if from == "a permanent you control or suspended card you own":
		return out.merged({"from": "one", "query": {"permanent": true}, "suspended": true})
	var am := _m("^among (other )?(.+?) you control$", from)
	var one := _m("^(an?|another) (.+?) you control$", from)
	if am == null and one == null:
		return {}
	if am != null:
		out["from"] = "among"
		if am.get_string(1) != "":
			out["other"] = true
	else:
		out["from"] = "one"
		if one.get_string(1) == "another":
			out["other"] = true
	var q: Variant = _noun(am.get_string(2) if am != null else one.get_string(2))
	if not (q is Dictionary):
		return {}
	out["query"] = q
	return out


## The permanents a noun is about, null when it isn't understood. "artifacts, creatures, and planeswalkers" and "white and/or blue creatures"
## are any of them.
static func _noun(text: String) -> Variant:
	var q: Variant = CastCosts._noun(text)
	if q == null and text.contains(" and"):
		q = CastCosts._noun(text.replace(" and/or ", " or ").replace(", and ", ", or ").replace(" and ", " or "))
	if q is Dictionary and str((q as Dictionary).get("name", "")) == "~":
		(q as Dictionary).erase("name")
		(q as Dictionary)["same_name_as_source"] = true
	return q


static func _cards(p: String) -> Dictionary:
	if p == "discard your hand" or p == "reveal your hand":
		return {"kind": p.get_slice(" ", 0), "n": "all", "query": {}, "text": p}
	## "Exile one or more other artifacts you control with total mana value X"
	var heap := _m("^(exile|sacrifice) one or more (other )?([a-z ]+?)s you control with total mana value x$", p)
	if heap != null:
		var of: Variant = _noun(heap.get_string(3))
		if not of is Dictionary:
			return {}
		return {"kind": heap.get_string(1), "n": "mv", "mv_sum": true, "query": of, "text": p}.merged({"other": true} if heap.get_string(2) != "" else {})
	## "Discard a legendary card with the same name as a legendary permanent you control"
	var twin := _m("^discard an? (?:([a-z ]+) )?card with the same name as (an? .+)$", p)
	if twin != null:
		var kind: Variant = OracleIr.new()._card_filter(twin.get_string(1)) if twin.get_string(1) != "" else {}
		var like: Variant = OracleIr.new()._namesake(twin.get_string(2))
		if not kind is Dictionary or not OracleIr.words_known(kind) or like == null:
			return {}
		return {"kind": "discard", "n": 1, "query": (kind as Dictionary).merged({"named_like": like}), "text": p}
	## "Discard a land card or Shrine card", "Discard a Mountain card or a red card"
	var m := _m("^discard an? ([a-z' -]+?) card or (?:an? )?([a-z' -]+?) card$", p)
	if m != null:
		var qa: Variant = OracleIr.new()._card_filter(m.get_string(1))
		var qb: Variant = OracleIr.new()._card_filter(m.get_string(2))
		if not (qa is Dictionary) or not (qb is Dictionary) or not OracleIr.words_known(qa) or not OracleIr.words_known(qb):
			return {}
		return {"kind": "discard", "n": 1, "query": {"any": [qa, qb]}, "text": p}
	## From the hand
	m = _m("^(discard|reveal|exile|put) " + NUM + " (?:([a-z' ,~-]+?) )?cards?( with mana value x| with the same name| with different names| named ~)?( from your hand)?( that share a color)?( at random)?( on top of your library)?$", p)
	if m != null:
		var verb := m.get_string(1)
		if (verb == "discard") == (m.get_string(5) != "") or (verb == "put") != (m.get_string(8) != ""):
			return {}
		var kind: String = {"discard": "discard", "reveal": "reveal", "exile": "exile_hand", "put": "hand_top"}[verb]
		return _card_part(p, kind, m.get_string(2), m.get_string(3), m.get_string(4) + m.get_string(6), m.get_string(7) != "")
	## "Exile any number of black cards from your graveyard with fifteen or more black mana symbols among their mana costs"
	m = _m("^exile any number of (white|blue|black|red|green) cards from your graveyard with (\\w+) or more \\1 mana symbols among their mana costs$", p)
	if m != null and OracleIr._num(m.get_string(2)) > 0:
		var hue := str(OracleIr.COLOR_LETTERS[m.get_string(1)])
		return {"kind": "exile_gy", "n": "power", "power": OracleIr._num(m.get_string(2)), "pips": hue, "query": {"color": hue}, "text": p}
	## From graveyards
	m = _m("^(exile|put) " + NUM + " (?:([a-z' ,~-]+?) )?cards?( with mana value x| named ~)? from (your graveyard|a graveyard|a single graveyard)( on the bottom of your library)?$", p)
	if m != null:
		if (m.get_string(1) == "put") != (m.get_string(6) != "") or (m.get_string(6) != "" and m.get_string(5) != "your graveyard"):
			return {}
		var gp := _card_part(p, "gy_bottom" if m.get_string(6) != "" else "exile_gy", m.get_string(2), m.get_string(3), m.get_string(4), false)
		if not gp.is_empty() and m.get_string(5) != "your graveyard":
			gp["yard"] = "SAME" if m.get_string(5) == "a single graveyard" else "ANY"
		return gp
	if p == "exile cards from your graveyard equal to the number of opponents you have":
		return {"kind": "exile_gy", "n": {"expr": "OPPONENTS"}, "query": {}, "text": p}
	if p == "put a card an opponent owns from exile into that player's graveyard":
		return {"kind": "process", "n": 1, "query": {}, "text": p}
	m = _m("^put an? (?:([a-z' -]+?) )?card exiled with ~ into its owner's graveyard$", p)
	if m != null:
		return _card_part(p, "exiled_with", "a", m.get_string(1), "", false)
	if p == "exile a spell you control":
		return {"kind": "exile_spell", "n": 1, "query": {}, "text": p}
	if p == "exile an instant or sorcery spell you control":
		return {"kind": "exile_spell", "n": 1, "query": {"type_any": ["instant", "sorcery"]}, "text": p}
	if p == "discard the last card you drew this turn":
		return {"kind": "discard", "n": 1, "query": {"last_drawn": true}, "text": p}
	## Permanents
	if p == "untap a tapped land an opponent controls":
		return {"kind": "untap", "n": 1, "query": {"type": "land"}, "whose": "OPPONENT", "text": p}
	## "Sacrifice three artifact tokens with different names"
	if p.begins_with("sacrifice ") and p.ends_with(" with different names"):
		var apart := _cards(p.trim_suffix(" with different names"))
		return apart.merged({"share": "no_name", "text": p}, true) if not apart.is_empty() else {}
	m = _m("^sacrifice an? ([a-z' -]+?) attached to ~$", p)
	if m != null:
		var aq: Variant = _noun(m.get_string(1))
		return {"kind": "sacrifice", "n": 1, "query": aq, "attached": true, "text": p} if aq is Dictionary else {}
	m = _m("^tap any number of untapped creatures you control( other than ~)? with total power (\\d+) or (?:greater|more)$", p)
	if m != null:
		return {"kind": "tap", "n": "power", "power": int(m.get_string(2)), "query": {"type": "creature"}, "other": m.get_string(1) != "", "text": p}
	var kind2 := ""
	var share := ""
	m = _m("^return " + NUM + " (other )?(.+?) you control to (?:its|their) owners?'s? hands?$", p)
	if m != null:
		kind2 = "return"
	if m == null:
		m = _m("^tap " + NUM + " (other )?untapped (.+? you control(?: with [a-z ]+| named ~)?|tokens you control)( other than ~)?( that share a creature type)?$", p)
		if m != null:
			kind2 = "tap"
			share = "subtype" if m.get_string(5) != "" else ""
	if m == null:
		m = _m("^exile " + NUM + " (other )?(.+?) you control$", p)
		if m != null:
			kind2 = "exile"
	if m == null:
		m = _m("^sacrifice " + NUM + " (other )?(.+?)(?: you control)?( with mana value x)?( other than ~)?$", p)
		if m != null:
			kind2 = "sacrifice"
	if m == null or (m.get_string(3).contains(" from ") or m.get_string(3).contains("total ")):
		return {}
	var noun := m.get_string(3).trim_suffix(" you control").replace(" you control ", " ")
	## (a Clue, a Food ... is any permanent with that type; "nonland permanents")
	var q: Variant = _noun(noun)
	if not (q is Dictionary):
		return {}
	var out := {"kind": kind2, "n": _count(m.get_string(1)), "query": q, "text": p}
	if str(out.n) == "upto":
		out["max"] = 3
	if m.get_string(1) == "another" or m.get_string(2) != "" or p.contains(" other than ~"):
		out["other"] = true
	if share != "":
		out["share"] = share
	if kind2 == "sacrifice" and m.get_string(4) != "":
		out["mv_x"] = true
	return out


static func _card_part(p: String, kind: String, count: String, noun: String, tail: String, random: bool) -> Dictionary:
	var out := {"kind": kind, "n": _count(count), "query": {}, "text": p}
	if str(out.n) == "upto":
		out["max"] = 3
	var word := noun.strip_edges()
	if word.begins_with("other ") or word == "other" or count == "another":
		out["other"] = true
		word = word.trim_prefix("other").strip_edges()
	if word != "":
		var q: Variant = OracleIr.new()._card_filter(word)
		if not (q is Dictionary) or (q as Dictionary).is_empty() or not OracleIr.words_known(q):
			return {}
		out["query"] = q
	match tail.strip_edges():
		"":
			pass
		"with mana value x":
			out["mv_x"] = true
		"with the same name":
			out["share"] = "name"
		"with different names":
			out["share"] = "no_name"
		"that share a color":
			out["share"] = "color"
		"named ~":
			out["named_self"] = true
		_:
			return {}
	if random:
		out["random"] = true
	return out


## What a permanent is crafted with (CR 702.167b): "artifact", "two creatures", "one or more Dinosaurs", "a Dinosaur, a Merfolk, a Pirate, and a
## Vampire", "four or more red instant and/or sorcery cards", "two that share a card type". [] when it isn't understood.
static func craft(materials: String) -> Array:
	var text := materials.strip_edges().to_lower()
	if text.contains(", "):
		var each: Array = []
		for one in text.replace(", and ", ", ").split(", "):
			var part := craft(RegEx.create_from_string("^an? ").sub(str(one), ""))
			if part.size() != 1:
				return []
			each.append(part[0])
		return each
	var m := _m("^(?:(one|two|three|four|five|six|seven)( or more)? ?)?(.*)$", text)
	var least := maxi(1, OracleIr._num(m.get_string(1))) if m.get_string(1) != "" else 1
	var out := {"kind": "material", "n": "some" if m.get_string(2) != "" else least, "query": {}, "text": "exile %s you control and/or from your graveyard" % (text if text != "one or more" else "one or more permanents")}
	if m.get_string(2) != "" and least > 1:
		out["min"] = least
	var noun := m.get_string(3)
	if noun == "that share a card type":
		out["share"] = "type"
		return [out]
	if noun == "nonlands with activated abilities":
		out["query"] = {"not_type": "land", "has_activated": true}
		return [out]
	if noun == "":
		return [out] if m.get_string(1) != "" else []
	var cards := _m("^(?:(white|blue|black|red|green) )?(instant and/or sorcery|creature|artifact) cards$", noun)
	if cards != null:
		out["yard_only"] = true
		out["query"] = {"types": Array(cards.get_string(2).split(" and/or "))}
		if cards.get_string(1) != "":
			(out["query"] as Dictionary)["color"] = OracleIr.COLOR_LETTERS[cards.get_string(1)]
		out["text"] = "exile %s from your graveyard" % text
		return [out]
	var single := OracleIr.MoreWords.singular(noun)
	if single in ["artifact", "creature", "enchantment", "land", "planeswalker"]:
		out["query"] = {"type": single}
	elif SubtypeDb.canonical(single) != "":
		out["query"] = {"subtype": SubtypeDb.canonical(single)}
	else:
		return []
	return [out]


static func _count(word: String) -> Variant:
	if word == "up to three":
		return "upto"
	return CastCosts._count(word)


# --- The number a player names -----------------------------------------------------------------------------

static func parts_of(ab: Ability) -> Array:
	var out: Array = []
	if ab != null:
		for c in ab.costs:
			if c is AbilityCost and (c as AbilityCost).kind == &"PART":
				out.append((c as AbilityCost).part)
	return out


## Whether the player names how many of something the ability costs ("Sacrifice X lands", "Remove any number of ...", "a card with mana value X").
static func counts(ab: Ability) -> bool:
	return parts_of(ab).any(func(p: Dictionary) -> bool: return str(p.get("n", 1)) in COUNTED or bool(p.get("mv_x", false)) or p.has("mv_sum"))


static func _total(engine: RulesEngine, ids: Array) -> int:
	return ids.reduce(func(sum: int, id: Variant) -> int: return sum + _mv(engine, int(id)), 0)


## The total mana values those cards can make: {total: the fewest cards for it, the first ones in the list when it's a tie}.
static func sums(engine: RulesEngine, ids: Array) -> Dictionary:
	var out := {}
	for id in ids:
		var with_it := {_mv(engine, int(id)): [id]}
		for n in out:
			var all_in: Array = (out[n] as Array) + [id]
			var at: int = int(n) + _mv(engine, int(id))
			if not with_it.has(at) or (with_it[at] as Array).size() > all_in.size():
				with_it[at] = all_in
		for n in with_it:
			if not out.has(n) or (out[n] as Array).size() > (with_it[n] as Array).size():
				out[n] = with_it[n]
	return out


## Which of `from` can still be added to what was picked, so that it all adds up to `x`.
static func adds_up(engine: RulesEngine, got: Array, from: Array, x: int) -> Array:
	var left := from.filter(func(id: Variant) -> bool: return not got.has(id))
	return left.filter(func(id: Variant) -> bool:
		var rest := x - _total(engine, got) - _mv(engine, int(id))
		return rest == 0 or (rest > 0 and sums(engine, left.filter(func(o: Variant) -> bool: return o != id)).has(rest)))


## The same for an ability that's still IR.
static func counts_ir(costs: Array) -> bool:
	for c in costs:
		if c is Dictionary and (c as Dictionary).get("part") is Dictionary:
			var p: Dictionary = c["part"]
			if str(p.get("n", 1)) in COUNTED or bool(p.get("mv_x", false)) or p.has("mv_sum"):
				return true
	return false


## The numbers that can be named for an ability that counts, largest first; `most`: what the mana allows (-1 when no {X} is in its cost).
static func numbers(engine: RulesEngine, obj: GameObject, ab: Ability, most: int = -1) -> Array:
	var low := 0
	for r in ab.restrictions:
		if r is Dictionary and (r as Dictionary).has("min_x"):
			low = int(r["min_x"])
	var high := most if most >= 0 else 99
	var exact: Array = []
	for p in parts_of(ab):
		var part: Dictionary = p
		if bool(part.get("mv_x", false)):
			var have := {}
			for id in pool(engine, obj, ab, part, -1):
				have[_mv(engine, id)] = true
			exact.append(have)
		if part.has("mv_sum"):
			exact.append(sums(engine, pool(engine, obj, ab, part, -1)))
		var n := str(part.get("n", 1))
		if not n in COUNTED:
			continue
		if n == "some":
			low = maxi(low, int(part.get("min", 1)))
		if n == "upto":
			high = mini(high, int(part.max))
		high = mini(high, available(engine, obj, ab, part))
	var out: Array = []
	for k in range(high, low - 1, -1):
		if exact.all(func(h: Dictionary) -> bool: return h.has(k)):
			out.append(k)
	return out


## How many of what a part takes there are.
static func available(engine: RulesEngine, obj: GameObject, ab: Ability, part: Dictionary) -> int:
	var pid := payer(obj)
	match str(part.kind):
		"energy":
			return engine.state.players[pid].energy
		"life":
			return engine.state.players[pid].life
		"mill", "exile_top":
			return engine.state.zones.get_zone(LIB, pid).object_ids.size()
		"uncounter":
			var total := 0
			for v in counter_values(engine, obj, part):
				total += int(v.count)
			return total
	return pool(engine, obj, ab, part, -1).size()


## Who pays right now when it isn't the permanent's controller (CostManager.payer); -1 otherwise.
static var acting: int = -1


static func payer(obj: GameObject) -> int:
	return acting if acting >= 0 else obj.controller_id if obj.controller_id >= 0 else obj.owner_id


static func _mv(engine: RulesEngine, id: int) -> int:
	var o: GameObject = engine.state.objects.get(id)
	return (o.definition as CardDefinition).cmc if o != null and o.definition is CardDefinition else -1


# --- What can pay -------------------------------------------------------------------------------------------

## The cards that could pay a part, the least valuable first (~ itself last). `x`: the X named, -1 when it isn't yet.
static func pool(engine: RulesEngine, obj: GameObject, ab: Ability, part: Dictionary, x: int) -> Array:
	var kind := str(part.kind)
	var pid := payer(obj)
	var ids: Array = []
	match kind:
		"discard", "reveal", "exile_hand", "hand_top":
			ids = engine.state.zones.get_zone(HAND, pid).object_ids.duplicate()
		"exile_gy", "gy_bottom":
			for yp in engine.state.players.size():
				if yp == pid or part.has("yard"):
					ids.append_array(engine.state.zones.get_zone(GY, yp).object_ids)
		"exile_spell":
			ids = Siskin.spells_of(engine, pid)
		"process":
			for xp in engine.state.players.size():
				if xp != pid:
					ids.append_array(engine.state.zones.get_zone(EX, xp).object_ids)
		"exiled_with":
			for xp2 in engine.state.players.size():
				for eid in engine.state.zones.get_zone(EX, xp2).object_ids:
					var eo: GameObject = engine.state.objects.get(eid)
					if eo != null and PlayEffects.is_with(eo, obj):
						ids.append(eid)
		"material":
			ids = engine.state.zones.get_zone(GY, pid).object_ids.duplicate()
			if not bool(part.get("yard_only", false)):
				for mid in engine.state.zones.get_zone(BF).object_ids:
					var mo: GameObject = engine.state.objects.get(mid)
					if mo != null and not mo.phased_out and mo.controller_id == pid:
						ids.append(mid)
		_:
			var theirs := str(part.get("whose", "")) == "OPPONENT"
			for bid in engine.state.zones.get_zone(BF).object_ids:
				var bo: GameObject = engine.state.objects.get(bid)
				if bo != null and not bo.phased_out and (bo.controller_id != pid) == theirs:
					ids.append(bid)
	var q: Dictionary = part.get("query", {})
	var out: Array = []
	for id in ids:
		var o: GameObject = engine.state.objects.get(int(id))
		if o == null or not (o.definition is CardDefinition) or (o.spell_copy and kind != "exile_spell"):
			continue
		if o.object_id == obj.object_id and (bool(part.get("other", false)) or (kind == "tap" and ab != null and ab.has_tap_cost()) or _goes_itself(ab)):
			continue
		if (kind == "tap" and o.tapped) or (kind == "untap" and not (o.tapped and engine.can_untap(o))):
			continue
		if bool(part.get("attached", false)) and o.attached_to != obj.object_id:
			continue
		if bool(part.get("named_self", false)) and (o.definition as CardDefinition).name != (obj.definition as CardDefinition).name:
			continue
		## ("... and pay its mana cost": only a card whose cost can be paid)
		if bool(part.get("pay_it", false)) and not engine._act_paying and not engine.can_afford(pid, RulesEngine.card_price(o)):
			continue
		if bool(part.get("mv_x", false)) and x >= 0 and (o.definition as CardDefinition).cmc != x:
			continue
		if q.is_empty() or Query._matches(o, obj, q):
			out.append(int(id))
	var kr := engine.kw
	out.sort_custom(func(a, b) -> bool: return _price(kr, obj, int(a), kind) < _price(kr, obj, int(b), kind))
	return out


## Whether ~ itself is given up by the cost already.
static func _goes_itself(ab: Ability) -> bool:
	if ab == null:
		return false
	return ab.has_sacrifice_cost() or parts_of(ab).any(func(p: Dictionary) -> bool: return str(p.kind) in LEAVES or str(p.kind) == "exile_self_gy")


static func _price(kr: KeywordRules, obj: GameObject, id: int, kind: String) -> int:
	## (a card already in the graveyard goes before anything on the table)
	var there := kr._obj(id)
	var spare := 100 if kind == "material" and there != null and there.zone == GY else 0
	return CastCosts.price(kr, id, kind) + (1000 if id == obj.object_id else 0) - spare


## The counters an uncounter part could take: [{value, oid, name, count}], the ones best rid of first. `value` is how a pick names them.
static func counter_values(engine: RulesEngine, obj: GameObject, part: Dictionary) -> Array:
	var holders: Array = [obj]
	if part.has("id"):
		holders = [engine.state.objects[part.id]] if engine.state.objects.has(part.id) else []
	if str(part.from) != "self":
		holders = []
		var wide := part.duplicate()
		wide["kind"] = "holder"
		for id in pool(engine, obj, null, wide, -1):
			holders.append(engine.state.objects[id])
		if bool(part.get("suspended", false)):
			for card in engine.state.zones.get_zone(EngineEnums.ZoneId.EXILE, payer(obj)).object_ids:
				var waits: GameObject = engine.state.objects.get(card)
				if waits != null and waits.cast_mode == "suspend" and int(waits.counters.get("time", 0)) > 0:
					holders.append(waits)
	var out: Array = []
	for h in holders:
		var o: GameObject = h
		var names: Array = o.counters.keys()
		names.sort()
		for i in names.size():
			var n := int(o.counters[names[i]])
			if n > 0 and (str(part.name) == "" or str(names[i]) in str(part.name).split("|")):
				out.append({"value": o.object_id * 64 + i, "oid": o.object_id, "name": str(names[i]), "count": n})
	out.sort_custom(func(a, b) -> bool: return _counter_price(engine, a) < _counter_price(engine, b))
	return out


static func _counter_price(engine: RulesEngine, v: Dictionary) -> int:
	if str(v.name) in ["-1/-1", "stun", "bounty", "blight", "doom", "rust", "paralyzation"]:
		return 0
	var o: GameObject = engine.state.objects[v.oid]
	return 10 + (0 if str(v.name) != "+1/+1" else (20 if engine.toughness_of(o) > 1 else 40)) + (5 if o.definition is CardDefinition and (o.definition as CardDefinition).is_creature() else 0)


## How many a part takes, with X named (0 before that): -1 when it's a total to reach.
static func need(engine: RulesEngine, obj: GameObject, ab: Ability, part: Dictionary, x: int) -> int:
	var n: Variant = part.get("n", 1)
	if n is int or n is float:
		return int(n)
	if n is Dictionary:
		return engine.amount_now(obj, n)
	match str(n):
		"X", "any":
			return maxi(0, x)
		"some":
			return maxi(int(part.get("min", 1)), x)
		"upto":
			return clampi(x, 0, int(part.max))
		"all":
			return available(engine, obj, ab, part)
		"half":
			return ceili(engine.state.players[payer(obj)].life / 2.0)
	return -1


## What each part will use: {ok, uses: {cost index: ids or counter values}, n}. `picks`: the player's own, by cost index.
static func plan(engine: RulesEngine, obj: GameObject, ab: Ability, x: int, picks: Dictionary = {}) -> Dictionary:
	var uses := {}
	var taken := {}
	var jobs: Array = []
	for i in ab.costs.size():
		var c := ab.costs[i] as AbilityCost
		if c == null or c.kind != &"PART":
			continue
		var part: Dictionary = c.part
		var kind := str(part.kind)
		var n := need(engine, obj, ab, part, x)
		if part.has("mv_sum"):
			part = part.merged({"mv_sum": x}, true)
		if kind in CARD_KINDS or kind == "counter":
			jobs.append({"i": i, "part": part, "n": 1 if kind == "counter" else n, "pool": pool(engine, obj, ab, part, x)})
			continue
		if not _enough(engine, obj, ab, part, n):
			return {"ok": false}
		match kind:
			"uncounter":
				var got := _counter_picks(engine, obj, part, n, picks.get(str(i)))
				if got.size() < n:
					return {"ok": false}
				uses[i] = got
			"evidence":
				var ev: Array = engine.kw._evidence(payer(obj), obj.object_id, n, part.get("query", {}))
				if ev.is_empty():
					return {"ok": false}
				uses[i] = ev
				for e in ev:
					taken[e] = true
	## (the part with the fewest cards to choose from first: a blue creature, a black creature and a red creature must be three)
	jobs.sort_custom(func(a, b) -> bool: return (a.pool as Array).size() - int(a.n) < (b.pool as Array).size() - int(b.n))
	if not _assign(engine, jobs, 0, taken, uses, picks):
		return {"ok": false}
	return {"ok": true, "uses": uses}


static func _assign(engine: RulesEngine, jobs: Array, at: int, taken: Dictionary, uses: Dictionary, picks: Dictionary) -> bool:
	if at >= jobs.size():
		return true
	var job: Dictionary = jobs[at]
	var open: Array = (job.pool as Array).filter(func(id: int) -> bool: return not taken.has(id))
	var tries: Array = []
	var want: Variant = picks.get(str(job.i))
	if want is Array and _fits(engine, job.part, want, open, int(job.n)):
		tries.append(want)
	elif int(job.n) == 1 and jobs.size() > 1:
		for id in open:
			tries.append([id])
	else:
		var auto: Variant = _automatic(engine, job.part, open, int(job.n))
		if auto is Array:
			tries.append(auto)
	for t in tries:
		for id2 in t:
			taken[int(id2)] = true
		uses[int(job.i)] = (t as Array).map(func(v: Variant) -> int: return int(v))
		if _assign(engine, jobs, at + 1, taken, uses, picks):
			return true
		for id3 in t:
			taken.erase(int(id3))
		uses.erase(int(job.i))
	return false


## Whether the player's picks pay the part.
static func _fits(engine: RulesEngine, part: Dictionary, want: Array, open: Array, n: int) -> bool:
	var seen := {}
	for w in want:
		if not open.has(int(w)) or seen.has(int(w)):
			return false
		seen[int(w)] = true
	if part.has("mv_sum"):
		return not want.is_empty() and _total(engine, want) == int(part["mv_sum"])
	if n < 0:
		return _power(engine, want, str(part.get("pips", ""))) >= int(part.power)
	return want.size() == n and _related(engine, part, want)


## (`pips`: how many mana symbols of that color are in their mana costs instead)
static func _power(engine: RulesEngine, ids: Array, pips: String = "") -> int:
	var total := 0
	for id in ids:
		var o: GameObject = engine.state.objects[int(id)]
		total += maxi(0, engine.power_of(o)) if pips == "" else AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.pips(o, pips)
	return total


## The least valuable cards that pay the part; null when there aren't enough.
static func _automatic(engine: RulesEngine, part: Dictionary, open: Array, n: int) -> Variant:
	if part.has("mv_sum"):
		return sums(engine, open).get(int(part["mv_sum"]))
	if n < 0:
		var pips := str(part.get("pips", ""))
		var crew: Array = open.duplicate()
		crew.sort_custom(func(a, b) -> bool: return _power(engine, [a], pips) > _power(engine, [b], pips))
		var some: Array = []
		for id in crew:
			if _power(engine, some, pips) >= int(part.power):
				break
			some.append(id)
		return some if _power(engine, some, pips) >= int(part.power) else null
	if open.size() < n:
		return null
	if bool(part.get("random", false)):
		var mixed := open.duplicate()
		engine.state.rng.shuffle(mixed)
		return mixed.slice(0, n)
	if not part.has("share") and str(part.get("yard", "")) != "SAME":
		return open.slice(0, n)
	return _search(engine, part, open, n, 0, [])


static func _search(engine: RulesEngine, part: Dictionary, open: Array, n: int, from: int, got: Array) -> Variant:
	if got.size() == n:
		return got
	for i in range(from, open.size()):
		var next := got + [open[i]]
		if _related(engine, part, next):
			var whole: Variant = _search(engine, part, open, n, i + 1, next)
			if whole != null:
				return whole
	return null


static func _related(engine: RulesEngine, part: Dictionary, ids: Array) -> bool:
	if str(part.get("yard", "")) == "SAME":
		var owner := -1
		for id in ids:
			var o: GameObject = engine.state.objects[int(id)]
			if owner >= 0 and o.owner_id != owner:
				return false
			owner = o.owner_id
	if not part.has("share") or ids.size() < 2:
		return true
	if str(part.share) == "subtype":
		var words := {}
		for wid in ids:
			for w in Query._subtype_words(str(engine.layers.snapshot(engine.state, engine.state.objects[int(wid)]).get("type_line", ""))):
				if SubtypeDb.is_creature_type(w):
					words[w] = true
		return words.keys().any(func(t: String) -> bool: return ids.all(func(tid: int) -> bool: return Query._matches(engine.state.objects[tid], null, {"subtype": t})))
	if str(part.share) == "type":
		var lines := ids.map(func(tid2: Variant) -> String: return str(engine.layers.snapshot(engine.state, engine.state.objects[int(tid2)]).get("type_line", "")).to_lower())
		return ["artifact", "battle", "creature", "enchantment", "instant", "land", "planeswalker", "sorcery", "kindred"].any(func(t: String) -> bool:
			return lines.all(func(l: String) -> bool: return l.get_slice("—", 0).contains(t)))
	var common: Array = []
	for k in ids.size():
		var c: GameObject = engine.state.objects[int(ids[k])]
		var d := c.definition as CardDefinition
		var traits: Array = []
		traits = Array(d.colors) if str(part.share) == "color" else [d.name]
		if str(part.share) == "no_name":
			if common.has(d.name):
				return false
			common.append(d.name)
			continue
		common = traits if k == 0 else common.filter(func(t: Variant) -> bool: return traits.has(t))
		if common.is_empty():
			return false
	return true


static func _counter_picks(engine: RulesEngine, obj: GameObject, part: Dictionary, n: int, want: Variant) -> Array:
	var have := counter_values(engine, obj, part)
	if str(part.from) == "one":
		## (all of them off one permanent)
		have = have.filter(func(v: Dictionary) -> bool: return _held(engine, int(v.oid), str(part.name)) >= n)
	if want is Array and (want as Array).size() == n:
		var left := {}
		for v in have:
			left[int(v.value)] = int(v.count)
		var fine := true
		for w in want:
			left[int(w)] = int(left.get(int(w), 0)) - 1
			fine = fine and int(left[int(w)]) >= 0
		if fine and (str(part.from) != "one" or (want as Array).all(func(w2: Variant) -> bool: return int(w2) / 64 == int(want[0]) / 64)):
			return want
	var out: Array = []
	for v2 in have:
		if str(part.from) == "one" and not out.is_empty() and int(out[0]) / 64 != int(v2.oid):
			continue
		for _i in int(v2.count):
			if out.size() < n:
				out.append(int(v2.value))
	return out


static func _held(engine: RulesEngine, oid: int, name: String) -> int:
	var total := 0
	var o: GameObject = engine.state.objects[oid]
	for k in o.counters:
		if name == "" or str(k) in name.split("|"):
			total += int(o.counters[k])
	return total


## The parts that don't choose cards.
static func _enough(engine: RulesEngine, obj: GameObject, ab: Ability, part: Dictionary, n: int) -> bool:
	match str(part.kind):
		"energy", "mill", "exile_top", "uncounter":
			return available(engine, obj, ab, part) >= n
		"life":
			return engine.state.players[payer(obj)].can_pay(n) and not (ab != null and engine.cant_pay_with("life", null, ab.is_mana()))
		"exile_top_gy":
			return _top_of_yard(engine, obj, part) != null
		"roll":
			return true
		"exile_self", "return_self", "bottom_self", "exert":
			return obj.zone == BF
		"unattach":
			return obj.zone == BF and obj.attached_to != 0
		"giver":
			var gv: GameObject = engine.state.objects.get(int(part.id))
			if gv == null or gv.zone != BF or gv.phased_out:
				return false
			return {"sacrifice": gv.controller_id == payer(obj), "unattach": gv.attached_to == obj.object_id, "exile": true, "tap": not gv.tapped}[part.act]
		"discard_self", "reveal_self", "exile_self_hand":
			return obj.zone == HAND
		"yard_self", "exile_self_gy":
			return obj.zone == GY
		"tap_host", "sac_host":
			var host: GameObject = engine.state.objects.get(obj.attached_to)
			return host != null and host.zone == BF and not (str(part.kind) == "tap_host" and host.tapped) and (str(part.kind) == "tap_host" or host.controller_id == payer(obj))
	return true


static func _top_of_yard(engine: RulesEngine, obj: GameObject, part: Dictionary) -> GameObject:
	var ids: Array = engine.state.zones.get_zone(GY, payer(obj)).object_ids
	for i in range(ids.size() - 1, -1, -1):
		var o: GameObject = engine.state.objects.get(ids[i])
		if o != null and o.object_id != obj.object_id and ((part.get("query", {}) as Dictionary).is_empty() or Query._matches(o, obj, part.query)):
			return o
		if (part.get("query", {}) as Dictionary).is_empty():
			break
	return null


# --- Choosing -----------------------------------------------------------------------------------------------

## The parts a player has a real choice in, as CostManager.choices lists them. `x`: the number named.
static func choices(engine: RulesEngine, obj: GameObject, ab: Ability, x: int) -> Array:
	var out: Array = []
	for i in ab.costs.size():
		var c := ab.costs[i] as AbilityCost
		if c == null or c.kind != &"PART":
			continue
		var part: Dictionary = c.part
		var n := need(engine, obj, ab, part, x)
		var kind := str(part.kind)
		if bool(part.get("random", false)) or n == 0:
			continue
		if kind == "uncounter":
			var vals := counter_values(engine, obj, part)
			if str(part.from) == "one":
				vals = vals.filter(func(v: Dictionary) -> bool: return _held(engine, int(v.oid), str(part.name)) >= n)
			var total := 0
			for v in vals:
				total += int(v.count)
			if vals.size() < 2 or total <= n:
				continue
			var options: Array = []
			var caps := {}
			for v2 in vals:
				var h: GameObject = engine.state.objects[v2.oid]
				options.append({"value": int(v2.value), "object_id": int(v2.oid), "label": "%s counter from %s" % [str(v2.name).capitalize() if not str(v2.name).contains("/") else str(v2.name), (h.definition as CardDefinition).name],
					"detail": "%d on it" % int(v2.count)})
				caps[int(v2.value)] = int(v2.count)
			out.append({"index": i, "kind": "PART", "need": n, "candidates": options.map(func(o: Dictionary) -> int: return int(o.value)), "options": options, "caps": caps, "verb": "remove"})
			continue
		if not (kind in CARD_KINDS or kind == "counter"):
			continue
		if kind == "counter":
			n = 1
		var ids := pool(engine, obj, ab, part, x)
		if part.has("mv_sum"):
			out.append({"index": i, "kind": "PART", "need": -1, "mv_sum": x, "candidates": adds_up(engine, [], ids, x), "verb": verb(part)})
		elif n < 0:
			out.append({"index": i, "kind": "PART", "need": -1, "power": int(part.power), "candidates": ids, "verb": verb(part)}.merged({"pips": part["pips"]} if part.has("pips") else {}))
		elif ids.size() > n:
			out.append({"index": i, "kind": "PART", "need": n, "candidates": ids, "verb": verb(part)})
	return out


static func verb(part: Dictionary) -> String:
	return str({"sacrifice": "sacrifice", "discard": "discard", "exile": "exile", "exile_spell": "exile", "material": "exile", "exile_gy": "exile", "exile_hand": "exile", "return": "return to its owner's hand", "tap": "tap",
		"untap": "untap", "unhitch": "unattach", "reveal": "reveal", "hand_top": "put on top of your library", "gy_bottom": "put on the bottom of your library", "process": "put into its owner's graveyard",
		"exiled_with": "put into its owner's graveyard", "counter": "put the -1/-1 counters on"}.get(str(part.kind), "use"))


## "How many?" for the number prompt, with the part it is about.
static func number_title(ab: Ability) -> String:
	for p in parts_of(ab):
		var part: Dictionary = p
		if str(part.get("n", 1)) in ["any", "some", "upto"]:
			return "How many? (%s)" % str(part.text).replace("~", "it")
	return "How much is X?"


## Whether the bot may use an ability with this cost on its own.
static func bot_ok(part: Dictionary) -> bool:
	return str(part.kind) in ["energy", "exile_gy", "reveal", "reveal_self", "exert", "untap", "discard_self", "evidence"] and not str(part.get("n", 1)) in COUNTED


# --- Paying -------------------------------------------------------------------------------------------------

## Pays every part (`uses` from plan). ~ itself goes later (leave): the ability is put on the stack first. Returns what was paid:
## {n, power, toughness, mv, types, exiled: [new ids], cards: [new ids]}.
static func pay(engine: RulesEngine, obj: GameObject, ab: Ability, x: int, uses: Dictionary) -> Dictionary:
	var pid := payer(obj)
	var info := {"n": 0, "power": 0, "toughness": 0, "mv": 0, "types": [], "exiled": [], "cards": [], "took": 0}
	var counted := counts(ab)
	for i in ab.costs.size():
		var c := ab.costs[i] as AbilityCost
		if c == null or c.kind != &"PART":
			continue
		var part: Dictionary = c.part
		var kind := str(part.kind)
		var ids: Array = uses.get(i, [])
		var n := need(engine, obj, ab, part, x)
		## (the number the text means is the one the player named, when there is one)
		var main := str(part.get("n", 1)) in COUNTED or not counted
		if main and not kind in LEAVES:
			info.n = n if kind in ["uncounter", "energy", "life", "mill", "exile_top"] else ids.size()
		if kind in CARD_KINDS or kind == "evidence":
			for id in ids:
				_note(engine, info, int(id))
				_use(engine, pid, kind, int(id), info)
			if kind == "evidence" and not bool(part.get("plain", false)):
				RulesEngine.Events.did(engine, pid, "evidence")
			continue
		match kind:
			"counter":
				var on: GameObject = engine.state.objects.get(int(ids[0])) if not ids.is_empty() else null
				if on != null and not engine.counters_prevented(on, "-1/-1"):
					engine.add_counters(on, "-1/-1", n)
			"uncounter":
				for v in ids:
					var h: GameObject = engine.state.objects.get(int(v) / 64)
					var names: Array = h.counters.keys()
					names.sort()
					var nm := str(names[int(v) % 64])
					## (the last one off a suspended card: it's played, CR 702.62a)
					if nm == "time" and h.zone == EngineEnums.ZoneId.EXILE:
						AbilityExecutor.SpareEffects.tick(engine.executor, engine, h, -1)
						continue
					h.counters[nm] = int(h.counters[nm]) - 1
			"energy":
				engine.state.players[pid].spend_energy(n)
			"roll":
				## (what it shows is known before anyone can respond: the ability's ctx has it, "the result")
				info["rolls"] = RulesEngine.DiceEffects.naturals(engine, pid, int(part["sides"]), 1)
				RulesEngine.DiceEffects._tell(engine, pid, info["rolls"], info["rolls"], int(part["sides"]), int((info["rolls"] as Array)[0]))
				engine.state.log.append(EngineEnums.EventType.NOTE, pid, {text = "%s rolled %d on a d%d." % [engine.state.players[pid].name, int((info["rolls"] as Array)[0]), int(part["sides"])]})
			"life":
				var lost: int = engine.life_to_lose(pid, n)
				engine.state.players[pid].life -= lost
				engine.state.log.append(EngineEnums.EventType.LIFE_CHANGE, pid, {to_player = pid, amount = lost, gain = false})
				RulesEngine.Events.tell(engine, "EV_PAID_LIFE", {"player": pid, "n": n, "for_mana": ab != null and ab.is_mana()})
			"mill", "exile_top":
				var fresh: Array = []
				for _k in n:
					var lib: Array = engine.state.zones.get_zone(LIB, pid).object_ids
					if lib.is_empty():
						break
					_note(engine, info, int(lib[0]))
					var top: GameObject = engine.state.zones.move(int(lib[0]), GY if kind == "mill" else EX, pid)
					if top != null:
						fresh.append(top)
						(info.cards as Array).append(top.object_id)
						if top.zone == EX:
							(info.exiled as Array).append(top.object_id)
				if kind == "mill" and engine.triggers != null:
					engine.triggers.on_milled(engine, fresh)
			"exile_top_gy":
				var t := _top_of_yard(engine, obj, part)
				if t != null:
					_note(engine, info, t.object_id)
					_use(engine, pid, "exile_gy", t.object_id, info)
			"show_hand":
				var shown: Array = []
				for hid in engine.state.zones.get_zone(HAND, pid).object_ids:
					var held: GameObject = engine.state.objects.get(hid)
					if held != null and held.definition is CardDefinition:
						shown.append((held.definition as CardDefinition).name)
				engine.state.log.append(EngineEnums.EventType.ABILITY_ACTIVATED, pid, {object_id = obj.object_id, note = "Reveals their hand: %s." % (", ".join(PackedStringArray(shown)) if not shown.is_empty() else "no cards")})
			"exert":
				obj.marks["exerted"] = true
				obj.marks["exerted_turn"] = engine.state.turn_number
				obj.marks["frozen"] = true
				if engine.triggers != null:
					engine.triggers.fire_player_event(engine, "EXERTED", pid, {object_id = obj.object_id})
			"unattach":
				obj.attached_to = 0
			"giver":
				var gvo: GameObject = engine.state.objects[int(part.id)]
				match str(part.act):
					"unattach":
						gvo.attached_to = 0
					"tap":
						gvo.tapped = true
						(gvo.marks.get_or_add("tapped_for", []) as Array).append([engine.state.turn_number, obj.object_id])
					"sacrifice":
						_note(engine, info, gvo.object_id)
						_use(engine, pid, "sacrifice", gvo.object_id, info)
					"exile":
						engine.state.zones.move(gvo.object_id, EX, gvo.owner_id)
			"tap_host":
				engine.state.objects[obj.attached_to].tapped = true
				_note(engine, info, obj.attached_to)
			"sac_host":
				_note(engine, info, obj.attached_to)
				_use(engine, pid, "sacrifice", obj.attached_to, info)
			"reveal_self":
				_say(engine, pid, "Reveals %s." % (obj.definition as CardDefinition).name)
	## (a counter with none left isn't there)
	for hid in engine.state.zones.get_zone(BF).object_ids:
		var ho: GameObject = engine.state.objects.get(hid)
		if ho != null:
			for k2 in ho.counters.keys():
				if int(ho.counters[k2]) <= 0:
					ho.counters.erase(k2)
	return info


static func _say(engine: RulesEngine, pid: int, text: String) -> void:
	engine.state.log.append(EngineEnums.EventType.NOTE, pid, {text = text})


## A card as it was just before it paid (CR 608.2h).
static func _note(engine: RulesEngine, info: Dictionary, id: int) -> void:
	var o: GameObject = engine.state.objects.get(id)
	if o == null or not (o.definition is CardDefinition):
		return
	info.took = id
	info.power += engine.power_of(o)
	info.toughness += engine.toughness_of(o)
	info.mv += (o.definition as CardDefinition).cmc
	(info.types as Array).append(engine.layers.type_words(engine.state, o))


static func _use(engine: RulesEngine, pid: int, kind: String, id: int, info: Dictionary) -> void:
	var o: GameObject = engine.state.objects.get(id)
	if o == null:
		return
	var gone: GameObject = null
	match kind:
		"sacrifice":
			gone = engine.state.zones.sacrifice(id)
		"discard":
			gone = engine.discard_card(pid, id)
		"exile", "exile_gy", "exile_hand", "evidence", "material":
			if engine.state.combat is CombatState:
				(engine.state.combat as CombatState).attacker_ids.erase(id)
			## ("exiled from the battlefield while you're activating a craft ability")
			if kind == "material":
				o.marks["gone_for"] = "craft"
			gone = engine.state.zones.move(id, EX, o.owner_id)
			if gone != null and gone.zone == EX:
				(info.exiled as Array).append(gone.object_id)
		"return":
			if engine.state.combat is CombatState:
				(engine.state.combat as CombatState).attacker_ids.erase(id)
			gone = engine.state.zones.move(id, HAND, o.owner_id)
		"exile_spell":
			gone = Siskin.exile_spell(engine, id)
			if gone != null and gone.zone == EX:
				(info.exiled as Array).append(gone.object_id)
		"process", "exiled_with":
			gone = engine.state.zones.move(id, GY, o.owner_id)
		"hand_top", "gy_bottom":
			gone = engine.state.zones.move(id, LIB, o.owner_id)
			if gone != null and kind == "hand_top":
				var lib: Array = engine.state.zones.get_zone(LIB, o.owner_id).object_ids
				lib.erase(gone.object_id)
				lib.push_front(gone.object_id)
		"tap":
			o.tapped = true
			(info.get_or_add("tapped", []) as Array).append(o)
			gone = o
		"unhitch":
			o.attached_to = 0
			gone = o
		"untap":
			o.tapped = false
			gone = o
		"reveal":
			_say(engine, pid, "Reveals %s." % (o.definition as CardDefinition).name)
			gone = o
	if gone != null:
		(info.cards as Array).append(gone.object_id)


## ~ itself goes where its cost puts it, once the ability is on the stack.
static func leave(engine: RulesEngine, obj: GameObject, ab: Ability, entry: StackEntry) -> void:
	for p in parts_of(ab):
		var gone: GameObject = null
		match str((p as Dictionary).kind):
			"exile_self", "exile_self_hand", "exile_self_gy":
				gone = engine.state.zones.move(obj.object_id, EX, obj.owner_id)
			"return_self":
				if engine.state.combat is CombatState:
					(engine.state.combat as CombatState).attacker_ids.erase(obj.object_id)
				gone = engine.state.zones.move(obj.object_id, HAND, obj.owner_id)
			"bottom_self", "yard_self":
				gone = engine.state.zones.move(obj.object_id, LIB, obj.owner_id)
			"discard_self":
				gone = engine.discard_card(payer(obj), obj.object_id)
		if gone != null and entry != null:
			entry.ctx["self_now"] = gone.object_id
