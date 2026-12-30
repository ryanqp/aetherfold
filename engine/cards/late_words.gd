extends RefCounted
## Reads the lines tried last of all, after ExtraWords and AttackWords: what an opponent picks, creatures that blocked or were blocked this turn, a
## player's part only for those who control something ("each player who controls a white creature"), counters and colors of a target that has just
## left, groups listed with commas ("Auras, Equipment, and modified creatures you control gain ..."), and rules only a card or two have. Their
## effects are in engine/abilities/late_effects.gd. No class_name: preload it (LateWords).

const COLORS := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _add(r: OracleIr, kind: String, params: Dictionary) -> bool:
	r._effects.append({"kind": kind, "params": params})
	return true


## Reads `plain`, the same sentence with the number 1 in it, and puts the amount `n` in that place.
static func _with_n(r: OracleIr, plain: String, n: Variant) -> bool:
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	if n == null or not OracleIr.words_known(n) or not r._clause(plain) or r._effects.size() != e0 + 1 or str(((r._effects[e0] as Dictionary)["params"] as Dictionary).get("n", "")) != "1":
		r._effects.resize(e0)
		r._targets.resize(t0)
		return false
	((r._effects[e0] as Dictionary)["params"] as Dictionary)["n"] = n
	return true


## What a description of permanents means, {} when a word of it isn't known.
static func _things(r: OracleIr, words: String) -> Dictionary:
	var w := RegEx.create_from_string("(?i)^(?:an?|each|all) ").sub(words.strip_edges(), "")
	var q := OracleIr.EventWords._things(r, w)
	return q if OracleIr.words_known(q) else {}


## What a "target ..." that no other reader knows is, as a permanent: "target black or red creature that's attacking or blocking".
static func target_query(r: OracleIr, phrase: String) -> Dictionary:
	## "target artifact or creature that has an activated ability with {T} in its cost"
	var acts := _m("^target (.+?) (?:that has|with) an activated ability( with \\{T\\} in its cost)?$", phrase)
	if acts != null:
		var who := _things(r, acts.get_string(1))
		return who.merged({"has_activated": "TAP" if acts.get_string(2) != "" else true}) if not who.is_empty() else {}
	## "target nonland permanent with the lowest mana value"
	var top := OracleIr.FarWords.topmost(r, phrase)
	if not top.is_empty():
		return top
	var m := _m("^target (.+)$", phrase)
	if m == null or _m("\\b(?:target|card|cards|spell|spells|ability|player|opponent's|source|token's|equal|chosen|same|different|that player|then|and)\\b|[,\"{]", m.get_string(1)) != null:
		return {}
	if _m("\\b(?:creature|artifact|enchantment|land|permanent|planeswalker|battle|token|equipment|aura|vehicle)\\b", m.get_string(1)) == null:
		return {}
	return _things(r, m.get_string(1))


## One sentence of a spell or ability.
static func sentence(r: OracleIr, s: String) -> bool:
	return _amounts(r, s) or _fights(r, s) or _seats(r, s) or _groups(r, s) or _places(r, s) or _bits(r, s)


# --- Counting -----------------------------------------------------------------------------------------------------------------------------------

## "for each <phrase>", when nothing else knows it: null when this doesn't either.
static func count(r: OracleIr, phrase: String) -> Variant:
	var p := phrase.strip_edges().to_lower()
	var m := _m("^(?:([a-z ]+?) )?cards? exiled with (?:it|~)$", p)
	if m != null and m.get_string(1) != "":
		var kind: Variant = r._card_filter(m.get_string(1) + " card")
		if not (kind is Dictionary):
			kind = r._card_filter(m.get_string(1).replace(" and ", " or ") + " card")
		return {"expr": "EXILED_WITH", "query": kind} if kind is Dictionary and OracleIr.words_known(kind) and not (kind as Dictionary).is_empty() else null
	if p in ["creature it's blocking", "creatures it's blocking"]:
		return {"query": {"type": "creature", "fought": {"self": true, "as": "BLOCKED", "now": true}}}
	if p in ["counter removed", "counters removed"] and _m("remove x [a-z0-9+/-]+ counters? from ~", OracleIr._full_line) != null:
		return {"expr": "X"}
	m = _m("^artifact and/or creature cards? in an opponent's graveyard$", p)
	if m != null:
		return null
	if _m("\\b(?:cards?|spells?|counters?|target|player|opponent|times|that|life|color|mana|turns?|damage|this way)\\b", p.replace("that crewed it this turn", "").replace("that was dealt damage this turn", "")) != null:
		return null
	if _m("\\b(?:creatures?|artifacts?|enchantments?|lands?|permanents?|planeswalkers?|tokens?|equipment|auras?|vehicles?)\\b", p) == null:
		return null
	var q := _things(r, p)
	return {"query": q} if not q.is_empty() else null


# --- Amounts ----------------------------------------------------------------------------------------------------------------------------------

static func _hand_of(slot: int) -> Dictionary:
	return {"expr": "OF_SEAT", "who": "TARGET_%d" % slot, "n": {"query": {"zone": "HAND"}}}


static func _amounts(r: OracleIr, s: String) -> bool:
	var t0 := r._targets.size()
	## "Draw two cards for each opponent who controls fewer creatures than you."
	var each := _m("^draw (two|three) cards for each (.+)$", s)
	if each != null:
		var many: Variant = r._count_expr(each.get_string(2))
		if not (many is Dictionary) or (many as Dictionary).is_empty() or not OracleIr.words_known(many) or (many as Dictionary).has("mult"):
			return false
		return _add(r, "DRAW", {"n": (many as Dictionary).merged({"mult": OracleIr._num(each.get_string(1))})})
	## "put two +1/+1 counters on ~ for each creature you control"
	each = _m("^put (two|three|four|five) ([+-]\\d/[+-]\\d|[a-z]+) counters on (.+?) for each (.+)$", s)
	if each != null:
		var by: Variant = r._count_expr(each.get_string(4))
		if not (by is Dictionary) or (by as Dictionary).is_empty() or not OracleIr.words_known(by) or (by as Dictionary).has("mult"):
			return false
		return _with_n(r, "put a %s counter on %s" % [each.get_string(2), each.get_string(3)], (by as Dictionary).merged({"mult": OracleIr._num(each.get_string(1))}))
	## "for each counter removed, ~ gets +2/+0 until end of turn"
	each = _m("^for each ([a-z' ]+?), (~|it) gets ([+-]\\d+/[+-]\\d+) until end of turn$", s)
	if each != null:
		return r._clause("%s gets %s until end of turn for each %s" % [each.get_string(2), each.get_string(3), each.get_string(1)])
	## "You gain X life if {G} was spent to cast ~ and X life if {W} was spent to cast ~."
	each = _m("^you gain (x|\\d+) life if (\\{[WUBRG]\\}) was spent to cast ~ and (x|\\d+) life if (\\{[WUBRG]\\}) was spent to cast ~$", s)
	if each != null:
		return r._clause("you gain %s life if %s was spent to cast ~" % [each.get_string(1), each.get_string(2)]) and r._clause("you gain %s life if %s was spent to cast ~" % [each.get_string(3), each.get_string(4)])
	## "~ deals that much damage to that player." just after "Target player loses all poison counters." (Leeches)
	if _m("^~ deals that much damage to that player$", s) != null and not r._effects.is_empty() and str((r._effects[-1] as Dictionary)["kind"]) == "LOSE_COUNTERS":
		return _add(r, "DEAL_DAMAGE", {"n": {"expr": "COUNTERS_REMOVED"}, "who": ((r._effects[-1] as Dictionary)["params"] as Dictionary)["who"]})
	## "~ deals X damage divided evenly, rounded down, among any number of targets.", "... among all creatures target opponent controls."
	each = _m("^~ deals x damage divided evenly, rounded down, among (any number of targets|all creatures target opponent controls)$", s)
	if each != null:
		if each.get_string(1).to_lower().begins_with("any"):
			var many_at := r._add_target("ANY_TARGET", {})
			if many_at < 0:
				return false
			(r._targets[many_at] as Dictionary)["any_number"] = true
			(r._targets[many_at] as Dictionary)["optional"] = true
			return _add(r, "DEAL_DAMAGE", {"n": {"expr": "X", "share": {"expr": "LIVE_TARGETS"}}, "target": many_at, "each_target": many_at})
		var whose := r._add_target("PLAYER", {"opponent": true})
		var there := {"type": "creature", "controller": "TARGET_%d" % whose}
		return whose >= 0 and _add(r, "DEAL_DAMAGE_EACH", {"n": {"expr": "X", "share": {"query": there.duplicate()}, "memo": "share"}, "query": there})
	## "you gain life equal to the mana value of the exiled card used to craft it"
	if _m("^you gain life equal to the mana value of the exiled card used to craft (?:it|~)$", s) != null:
		return _add(r, "GAIN_LIFE", {"n": {"expr": "EXILED_STAT", "stat": "mv"}})
	## "Create an X/X green Phyrexian Horror creature token, where X is ~'s loyalty."
	if s.ends_with("where X is ~'s loyalty"):
		return r._clause(s.left(-"~'s loyalty".length()) + "the number of loyalty counters on ~")
	## "~ deals damage to target player equal to the number of cards in that player's hand." (Sudden Impact)
	var m := _m("^~ deals damage (?:to target (player|opponent) equal to the number of cards in that player's hand|equal to the number of cards in target (player|opponent)'s hand to that player)$", s)
	if m != null:
		return _with_n(r, "~ deals 1 damage to target " + m.get_string(1) + m.get_string(2), _hand_of(t0))
	if _m("^target player loses life equal to the damage already dealt to that player this turn$", s) != null:
		return _with_n(r, "target player loses 1 life", {"expr": "OF_SEAT", "who": "TARGET_%d" % t0, "n": {"expr": "TURN", "of": "HURT_ME"}})
	## "~ deals damage equal to that spell's power to its controller.", "~ deals damage to target spell's controller equal to that spell's mana value."
	var last := r._last_slot(range(t0), ["SPELL_ON_STACK"])
	if last >= 0 and _m("^~ deals damage equal to that spell's power to its controller$", s) != null:
		return _add(r, "DEAL_DAMAGE", {"n": {"expr": "TARGET_POWER", "target": last}, "who": "CONTROLLER_OF_TARGET_%d" % last})
	if _m("^~ deals damage to target spell's controller equal to that spell's mana value$", s) != null:
		var spell := r._add_target("SPELL_ON_STACK", {})
		return spell >= 0 and _add(r, "DEAL_DAMAGE", {"n": {"expr": "TARGET_MV", "target": spell}, "who": "CONTROLLER_OF_TARGET_%d" % spell})
	## "You gain life equal to the number of counters on it.", "You gain 1 life for each of its colors." (of what was exiled or destroyed)
	var gone := r._last_slot(range(t0), ["PERMANENT"])
	if gone >= 0:
		m = _m("^you gain life equal to the number of (?:([a-z]+|[+-]\\d/[+-]\\d) )?counters on it$", s)
		if m != null:
			return _add(r, "GAIN_LIFE", {"n": {"expr": "TARGET_COUNTERS", "target": gone, "name": "*" if m.get_string(1) == "" else m.get_string(1).to_lower()}})
		m = _m("^you gain (\\d+) life for each of its colors$", s)
		if m != null:
			return _add(r, "GAIN_LIFE", {"n": {"expr": "TARGET_COLORS", "target": gone, "mult": int(m.get_string(1))}})
		## "Its controller loses life equal to its power plus its toughness."
		if _m("^its controller loses life equal to its power plus its toughness$", s) != null:
			return _add(r, "LOSE_LIFE", {"n": {"expr": "SUM", "of": [{"expr": "TARGET_POWER", "target": gone}, {"expr": "TARGET_TOUGHNESS", "target": gone}]},
				"who": "CONTROLLER_OF_TARGET_%d" % gone})
	## "Target player discards a number of cards equal to the sacrificed creature's power."
	m = _m("^(.+? discards?) a number of cards equal to (.+)$", s)
	if m != null:
		return _with_n(r, m.get_string(1) + " a card", r._amount_phrase(m.get_string(2)))
	## "When ~ dies, you may put a -1/-1 counter on target creature for each -1/-1 counter on ~." / "put its +1/+1 counters on target creature you control"
	m = _m("^(you may )?put (?:an? ([+-]\\d/[+-]\\d|[a-z]+) counter on (target [a-z' ]+?) for each \\2 counter on (?:~|it)|(?:its|~'s) ([+-]\\d/[+-]\\d|[a-z]+) counters on (target [a-z' ]+))$", s)
	if m != null:
		var what := (m.get_string(2) + m.get_string(4)).to_lower()
		if not _with_n(r, "put a %s counter on %s" % [what, m.get_string(3) + m.get_string(5)], {"expr": "SELF_COUNTERS", "name": what}):
			return false
		return m.get_string(1) == "" or OracleIr.ExtraWords._may(r, "Put those counters on it?")
	## "Draw a card for each charge counter on it." (Insight Engine: just after a counter was put on ~)
	m = _m("^draw a card for each ([a-z]+) counter on it$", s)
	if m != null and r._self_it and not r._effects.is_empty() and str((r._effects[-1] as Dictionary)["kind"]) == "PUT_COUNTER" and bool(((r._effects[-1] as Dictionary)["params"] as Dictionary).get("self", false)):
		return _add(r, "DRAW", {"n": {"expr": "SELF_COUNTERS", "name": m.get_string(1).to_lower()}})
	## "Put a +1/+1 counter on ~ for each of that spell's colors." (Ramos)
	m = _m("^put (a|two) (.+? counter)s? on ~ for each of that spell's colors$", s)
	if m != null and r._spell_trigger:
		return _with_n(r, "put a %s on ~" % m.get_string(2), {"expr": "TRIGGER_COLORS"}.merged({} if m.get_string(1).to_lower() == "a" else {"mult": 2}))
	## "Each creature gets twice -X/-X until end of turn."
	if _m("^each creature gets twice -x/-x until end of turn$", s) != null:
		var x: Dictionary = {"expr": "X", "mult": -2} if not (r._x_override is Dictionary) else (r._x_override as Dictionary).merged({"mult": -2}, true)
		return _add(r, "PUMP", {"each": {"type": "creature"}, "power": x, "toughness": x.duplicate(), "keywords": [], "duration": "END_OF_TURN"})
	return false


# --- Creatures that blocked or were blocked -------------------------------------------------------------------------------------------------

static func _fights(r: OracleIr, s: String) -> bool:
	if not s.contains("block"):
		return false
	var m := _m("^(destroy|exile) target creature that blocked or was blocked by (an? .+?) this turn$", s)
	if m != null:
		var by := _things(r, m.get_string(2))
		var slot := r._add_target("PERMANENT", {"type": "creature", "fought": {"by": by}}) if not by.is_empty() else -1
		if slot < 0:
			return false
		return _add(r, "DESTROY", {"target": slot}) if m.get_string(1).to_lower() == "destroy" else _add(r, "MOVE_ZONE", {"target": slot, "to": "EXILE"})
	if _m("^destroy each creature that blocked or was blocked this turn$", s) != null:
		return _add(r, "DESTROY_ALL", {"query": {"type": "creature", "fought": {}}})
	if _m("^destroy all creatures blocking or blocked by it$", s) != null and r._self_it:
		return _add(r, "DESTROY_ALL", {"query": {"type": "creature", "fought": {"self": true, "now": true}}})
	if _m("^destroy it and all creatures it blocked this turn$", s) != null and r._self_it:
		return _add(r, "DESTROY_ALL", {"query": {"type": "creature", "fought": {"self": true, "as": "BLOCKED"}}}) and r._clause("destroy ~")
	m = _m("^it deals (\\d+) damage to each creature it blocked this combat$", s)
	if m != null and r._self_it:
		return _add(r, "DEAL_DAMAGE_EACH", {"n": int(m.get_string(1)), "query": {"type": "creature", "fought": {"self": true, "as": "BLOCKED", "now": true}}})
	if _m("^return all creatures blocking or blocked by target creature to their owner(?:'s hand|s' hands)$", s) != null:
		var one := r._add_target("PERMANENT", {"type": "creature"})
		return one >= 0 and _add(r, "FOES_HOME", {"target": one})
	return false


# --- Each player who ... ---------------------------------------------------------------------------------------------------------------------------

## "Each player who controls a multicolored creature draws a card.", "Each opponent who doesn't control an Elf loses 1 life."
static func _seats(r: OracleIr, s: String) -> bool:
	## "Each player chooses a nonland permanent and puts a doom counter on it." (any of them, whoever controls it)
	var any_one := _m("^each player chooses (an? [a-z ]+?) and puts (an? [a-z]+ counter) on it$", s)
	if any_one != null:
		var at := r._effects.size()
		if not r._clause("each player puts %s on %s they control" % [any_one.get_string(2), any_one.get_string(1)]) or r._effects.size() != at + 1 or str((r._effects[at] as Dictionary)["kind"]) != "AS_PLAYERS":
			return false
		var put: Dictionary = (((r._effects[at] as Dictionary)["params"] as Dictionary)["do"] as Array)[0]
		if str(put["kind"]) != "PICK_PUT" or not (put["params"] as Dictionary).has("query"):
			return false
		((put["params"] as Dictionary)["query"] as Dictionary).erase("controller")
		return true
	## "An opponent chooses a permanent you control other than ~ and exiles it."
	any_one = _m("^an opponent chooses (an? [a-z ]+? you control)( other than ~)? and (exiles|destroys|sacrifices) it$", s)
	if any_one != null and any_one.get_string(3).to_lower() != "sacrifices":
		var theirs := _things(r, any_one.get_string(1))
		if theirs.is_empty() or r._targets.size() >= 4:
			return false
		if any_one.get_string(2) != "":
			theirs["none"] = [{"self": true}]
		var pick := r._targets.size()
		r._targets.append({"id": pick, "kind": "PERMANENT", "count": 1, "query": theirs.duplicate(true), "chosen": true, "optional": true})
		return _add(r, "PICK_OBJECT", {"slot": pick, "query": theirs, "who": "OPPONENT", "optional": false}) \
			and (_add(r, "MOVE_ZONE", {"target": pick, "to": "EXILE"}) if any_one.get_string(3).to_lower() == "exiles" else _add(r, "DESTROY", {"target": pick}))
	## "Counter target spell unless its controller exiles all cards from their graveyard.", "... unless its controller has ~ deal 4 damage to them."
	any_one = _m("^counter (target .*?spell) unless its controller (exiles all cards from their graveyard|has ~ deal (\\d+) damage to them)$", s)
	if any_one != null:
		var e0 := r._effects.size()
		if not r._clause("counter " + any_one.get_string(1)) or r._effects.size() != e0 + 1 or str((r._effects[e0] as Dictionary)["kind"]) != "COUNTER_SPELL":
			return false
		var fizzle: Dictionary = r._effects.pop_back()
		var spell := int((fizzle["params"] as Dictionary)["target"])
		var hurts := any_one.get_string(3) != ""
		var deed := {"kind": "DEAL_DAMAGE", "params": {"n": int(any_one.get_string(3)), "who": "TRIGGER_PLAYER"}} if hurts \
			else {"kind": "YARD_EXILED", "params": {"who": "TRIGGER_PLAYER"}}
		return _add(r, "AS_PLAYERS", {"who": "CONTROLLER_OF_TARGET_%d" % spell, "may": true, "prompt": "Take %s damage to keep your spell?" % any_one.get_string(3) if hurts else "Exile your graveyard to keep your spell?",
			"do": [deed], "else": [fizzle]})
	## "Until your next turn, creatures target player controls have base power and toughness 1/1."
	any_one = _m("^until (your next turn|end of turn), creatures target (player|opponent) controls have base power and toughness (\\d+)/(\\d+)$", s)
	if any_one != null:
		var who := r._add_target("PLAYER", {} if any_one.get_string(2).to_lower() == "player" else {"opponent": true})
		return who >= 0 and _add(r, "PUMP", {"each": {"type": "creature", "controller": "TARGET_%d" % who}, "power": 0, "toughness": 0, "keywords": [],
			"base_pt": [int(any_one.get_string(3)), int(any_one.get_string(4))], "duration": "UNTIL_YOUR_NEXT_TURN" if any_one.get_string(1).to_lower() == "your next turn" else "END_OF_TURN"})
	## "Target player discards two cards, then draws as many cards as they discarded this way."
	if s.to_lower().contains(", then draws as many cards as they discarded this way"):
		return r._clause(s.replacen(", then draws as many cards as they discarded this way", ", then draws that many cards"))
	var m := _m("^(~|it) deals (\\d+|x) damage to (?:(each [a-z ]+?) and )?each (player|opponent) who (controls|doesn't control|has|doesn't have) (.+)$", s)
	if m != null:
		var hit := _of_seat(r, m.get_string(5), m.get_string(6))
		if hit.is_empty() or (m.get_string(3) != "" and not r._clause("%s deals %s damage to %s" % [m.get_string(1), m.get_string(2), m.get_string(3)])):
			return false
		var n: Variant = r._amt(m.get_string(2))
		if n == null:
			return false
		var them := {"kind": "AS_PLAYERS", "params": {"who": "EACH_PLAYER" if m.get_string(4).to_lower() == "player" else "EACH_OPPONENT", "only": hit, "do": [{"kind": "DEAL_DAMAGE", "params":
			{"n": n, "who": "TRIGGER_PLAYER"}}]}}
		## (all of it is dealt at once: who is hit is decided before any of those creatures dies)
		r._effects.insert(r._effects.size() - (1 if m.get_string(3) != "" else 0), them)
		return true
	m = _m("^each (player|opponent) who (controls|doesn't control|has|doesn't have) (.+?) (draws|loses|gains|discards|sacrifices|creates|mills|investigates|puts|exiles)( .+)?$", s)
	if m != null:
		var cond := _of_seat(r, m.get_string(2), m.get_string(3))
		var e0 := r._effects.size()
		var does := "each %s %s%s" % [m.get_string(1), m.get_string(4), m.get_string(5)]
		if cond.is_empty() or not r._clause(does) or r._effects.size() != e0 + 1:
			return false
		var fx: Dictionary = r._effects[e0]
		## (tokens for each player are said with `for`)
		if (fx["params"] as Dictionary).has("for"):
			var made: Dictionary = (fx["params"] as Dictionary).duplicate(true)
			made.erase("for")
			fx = {"kind": "AS_PLAYERS", "params": {"who": (fx["params"] as Dictionary)["for"], "do": [{"kind": fx["kind"], "params": made.merged({"as_seat": true})}]}}
		if str(fx["kind"]) != "AS_PLAYERS":
			fx = {"kind": "AS_PLAYERS", "params": {"who": fx["params"]["who"], "do": [{"kind": fx["kind"], "params": (fx["params"] as Dictionary).merged({"who": "CONTROLLER", "as_seat": true}, true)}]}} \
				if (fx["params"] as Dictionary).has("who") else {}
		if fx.is_empty() or str((fx["params"] as Dictionary)["who"]) not in ["EACH_PLAYER", "EACH_OPPONENT"]:
			return false
		(fx["params"] as Dictionary)["only"] = cond
		r._effects[e0] = fx
		return true
	## "Each player other than target player creates a 5/5 red Dragon creature token with flying." (Death by Dragons)
	m = _m("^each player other than target player ((?:creates|draws|gains|loses) .+)$", s)
	if m != null:
		var slot := r._add_target("PLAYER", {})
		var from := r._effects.size()
		if slot < 0 or not r._clause("each player " + m.get_string(1)) or r._effects.size() != from + 1:
			return false
		var each: Dictionary = r._effects[from]
		if str(each["kind"]) == "AS_PLAYERS":
			(each["params"] as Dictionary)["but"] = "TARGET_%d" % slot
		elif str((each["params"] as Dictionary).get("who", (each["params"] as Dictionary).get("for", ""))) == "EACH_PLAYER":
			var p: Dictionary = (each["params"] as Dictionary).duplicate(true)
			p.erase("for")
			if (each["params"] as Dictionary).has("who"):
				p["who"] = "CONTROLLER"
			p["as_seat"] = true
			r._effects[from] = {"kind": "AS_PLAYERS", "params": {"who": "EACH_PLAYER", "but": "TARGET_%d" % slot, "do": [{"kind": each["kind"], "params": p}]}}
		else:
			return false
		return true
	## "Each player sacrifices all lands they control except for three.", "Each player chooses three permanents they control, then sacrifices the rest."
	m = _m("^each player (?:sacrifices all ([a-z ]+?) they control except for (one|two|three|four|five|six)|chooses (one|two|three|four|five|six) ([a-z ]+?) they control, then sacrifices the rest)$", s)
	if m != null:
		var kinds := _things(r, m.get_string(1) + m.get_string(4))
		if kinds.is_empty():
			return false
		return _add(r, "AS_PLAYERS", {"who": "EACH_PLAYER", "do": [{"kind": "SACRIFICE", "params": {"n": {"query": kinds.merged({"controller": "SOURCE_CONTROLLER"}, true),
			"add": -OracleIr._num(m.get_string(2) + m.get_string(3))}, "who": "CONTROLLER", "query": kinds, "as_seat": true}}]})
	m = _m("^each opponent chooses (one|two|three) cards in their graveyard and exiles the rest$", s)
	if m != null:
		return _add(r, "AS_PLAYERS", {"who": "EACH_OPPONENT", "do": [{"kind": "KEEP_IN_YARD", "params": {"n": OracleIr._num(m.get_string(1)), "as_seat": true}}]})
	## "You may have target opponent sacrifice a creature of their choice.", "you may have target player draw a card"
	m = _m("^you may have (target opponent|target player|that player|each opponent) (sacrifice|discard|draw|lose|gain|mill) (.+)$", s)
	if m != null:
		var e1 := r._effects.size()
		return r._clause("%s %ss %s" % [m.get_string(1), m.get_string(2), m.get_string(3)]) and r._effects.size() == e1 + 1 \
			and OracleIr.ExtraWords._may(r, "Have %s %s %s?" % [m.get_string(1).trim_prefix("target ").replace("opponent", "an opponent").replace("each an", "each"), m.get_string(2), m.get_string(3)])
	## "Unless target player pays {3}, that player loses 5 life and you gain 5 life."
	m = _m("^unless target (player|opponent) pays ((?:\\{[^}]+\\})+), that player loses (\\d+) life and you gain (\\d+) life$", s)
	if m != null:
		var payer := r._add_target("PLAYER", {} if m.get_string(1).to_lower() == "player" else {"opponent": true})
		return payer >= 0 and _add(r, "AS_PLAYERS", {"who": "TARGET_%d" % payer, "may": true, "pay": m.get_string(2), "do": [], "prompt": "Pay %s?" % m.get_string(2),
			"else": [{"kind": "LOSE_LIFE", "params": {"n": int(m.get_string(3)), "who": "TRIGGER_PLAYER"}}, {"kind": "GAIN_LIFE", "params": {"n": int(m.get_string(4))}}]})
	## "You draw a card for each Mountain and red card in it." (Baleful Stare, after a target opponent reveals their hand)
	m = _m("^you draw a card for each ([a-z]+) and (white|blue|black|red|green) card in it$", s)
	if m != null and not r._targets.is_empty() and str((r._targets[-1] as Dictionary)["kind"]) == "PLAYER" and SubtypeDb.canonical(m.get_string(1)) != "":
		return _add(r, "DRAW", {"n": {"expr": "OF_SEAT", "who": "TARGET_%d" % (r._targets.size() - 1), "n": {"query": {"zone": "HAND", "any": [{"subtype": SubtypeDb.canonical(m.get_string(1))},
			{"color": COLORS[m.get_string(2).to_lower()]}]}}}})
	return false


## The condition that player meets: "controls a white creature" as "you control a white creature".
static func _of_seat(r: OracleIr, verb: String, what: String) -> Dictionary:
	var said: String = {"controls": "you control ", "doesn't control": "you don't control ", "has": "you have ", "doesn't have": "you don't have "}[verb.to_lower()]
	var cond := r._condition(said + what)
	return cond if OracleIr.words_known(cond) else {}


# --- Groups ---------------------------------------------------------------------------------------------------------------------------------------

static func _groups(r: OracleIr, s: String) -> bool:
	## "Auras, Equipment, and modified creatures you control gain hexproof until end of turn.", "Red creatures and white creatures you control gain ..."
	var m := _m("^(.+?) you control (gain .+? until end of turn)$", s)
	if m != null and _m("\\b(?:and|or)\\b|,", m.get_string(1)) != null and _m("\\btarget\\b|\\beach\\b", s) == null:
		var any: Array = []
		for part in m.get_string(1).replace(", and ", "|").replace(" and ", "|").replace(", ", "|").split("|", false):
			var one := _things(r, str(part) + " you control")
			if one.is_empty() and str(part).to_lower().ends_with("oes"):
				one = _things(r, str(part).left(-2) + " you control")
			if one.is_empty():
				return false
			any.append(one)
		var e0 := r._effects.size()
		if not r._clause("creatures you control " + m.get_string(2)) or r._effects.size() != e0 + 1 or not ((r._effects[e0] as Dictionary)["params"] as Dictionary).has("each"):
			return false
		((r._effects[e0] as Dictionary)["params"] as Dictionary)["each"] = {"any": any}
		return true
	## "Those creatures get +1/+1 until end of turn." after "Untap all creatures you control."
	m = _m("^those creatures (get|gain) (.+)$", s)
	if m != null and not r._effects.is_empty() and str((r._effects[-1] as Dictionary)["kind"]) == "UNTAP_EACH":
		var same: Dictionary = ((r._effects[-1] as Dictionary)["params"] as Dictionary)["query"]
		var e1 := r._effects.size()
		if not r._clause("creatures you control %s %s" % [m.get_string(1), m.get_string(2)]) or r._effects.size() != e1 + 1 or not ((r._effects[e1] as Dictionary)["params"] as Dictionary).has("each"):
			return false
		((r._effects[e1] as Dictionary)["params"] as Dictionary)["each"] = same.duplicate(true)
		return true
	## "Destroy all other creatures that were dealt damage this turn.", "Return each non-Dinosaur creature to its owner's hand."
	m = _m("^(destroy|exile|return) (all|each) (.+?)(?: to (?:its owner's hand|their owners' hands))?$", s)
	if m != null and (m.get_string(1).to_lower() == "return") == s.to_lower().ends_with("hand" if s.to_lower().ends_with("hand") else "hands") \
			and _m("\\b(?:cards?|spells?|with it|with ~|those|chosen|target|rest|graveyards?|library|libraries|tokens created|attached|equal|except|then|unless)\\b", m.get_string(3)) == null:
		var all_of := _things(r, m.get_string(3).replace("that were ", "that was ").replace("that are ", "that's ").replace("that aren't ", "that isn't "))
		if not all_of.is_empty() and _m("\\b(?:creature|artifact|enchantment|land|permanent|planeswalker|token|battle)s?\\b", m.get_string(3)) != null:
			match m.get_string(1).to_lower():
				"destroy":
					return _add(r, "DESTROY_ALL", {"query": all_of})
				"exile":
					return _add(r, "EXILE_ALL", {"query": all_of})
				_:
					return _add(r, "MOVE_ALL", {"query": all_of, "to": "HAND"})
	## "Destroy target enchantment and each other enchantment that shares a color with it." (Radiance)
	m = _m("^(destroy|exile) target (creature|enchantment|artifact|permanent) and each other \\2 that shares a color with it$", s)
	if m != null:
		var beam := r._target("target " + m.get_string(2))
		if beam < 0:
			return false
		var kin: Dictionary = _things(r, m.get_string(2)).merged({"hue_of": beam, "but_target": beam})
		var kills := m.get_string(1).to_lower() == "destroy"
		return _add(r, "DESTROY_ALL" if kills else "EXILE_ALL", {"query": kin}) and (_add(r, "DESTROY", {"target": beam}) if kills else _add(r, "MOVE_ZONE", {"target": beam, "to": "EXILE"}))
	## "Put a fade counter on each permanent with fading you control.", "put two level counters on each creature you control with level up"
	m = _m("^put (an?|one|two|three) ([a-z]+|\\+1/\\+1|-1/-1) counters? on each (.+)$", s)
	if m != null and _m("\\b(?:target|chosen|those|that player|cards?|spells?|this way)\\b", m.get_string(3)) == null:
		var given := _things(r, m.get_string(3))
		if given.is_empty():
			var fade := _m("^(permanent|creature|artifact) with (fading|vanishing|level up) you control$", m.get_string(3))
			fade = fade if fade != null else _m("^(permanent|creature|artifact) you control with (fading|vanishing|level up)$", m.get_string(3))
			if fade == null:
				return false
			given = {"keyword": fade.get_string(2).capitalize() if fade.get_string(2).to_lower() != "level up" else "Level Up", "controller": "SOURCE_CONTROLLER"}
			given.merge({"permanent": true} if fade.get_string(1).to_lower() == "permanent" else {"type": fade.get_string(1).to_lower()})
		return _add(r, "PUT_COUNTER", {"name": m.get_string(2).to_lower(), "n": maxi(1, OracleIr._num(m.get_string(1))), "each": given})
	## "Each creature with toughness greater than its power can't block this turn."
	if _m("^each creature with toughness greater than its power can't block this turn$", s) != null:
		return _add(r, "PUMP", {"each": {"type": "creature", "pt_rel": "TOUGHER"}, "power": 0, "toughness": 0, "keywords": ["Can't block"], "duration": "END_OF_TURN"})
	## "~ deals 2 damage to each attacking creature or ~ deals 2 damage to each blocking creature."
	m = _m("^(~ deals \\d+ damage to each [a-z ]+?) or (~ deals \\d+ damage to each [a-z ]+)$", s)
	if m != null:
		var modes: Array = []
		for half in [m.get_string(1), m.get_string(2)]:
			var h0 := r._effects.size()
			if not r._clause(half) or r._effects.size() != h0 + 1:
				return false
			modes.append({"effects": [r._effects.pop_back()], "text": str(half).left(1).to_upper() + str(half).substr(1) + "."})
		return _add(r, "MODAL", {"choose": 1, "modes": modes})
	## "Exile each permanent with mana value X or less that's one or more colors." (Ugin)
	m = _m("^(exile|destroy) each (.+?) that's one or more colors$", s)
	if m != null:
		var e2 := r._effects.size()
		if not r._clause("%s each %s" % [m.get_string(1), m.get_string(2)]) or r._effects.size() != e2 + 1 or not ((r._effects[e2] as Dictionary)["params"] as Dictionary).has("query"):
			return false
		(((r._effects[e2] as Dictionary)["params"] as Dictionary)["query"] as Dictionary)["colored"] = true
		return true
	return false


# --- Into libraries and hands ------------------------------------------------------------------------------------------------------------------

static func _places(r: OracleIr, s: String) -> bool:
	## "Put target artifact, creature, or enchantment on top of its owner's library.", "Put target creature with power 4 or greater on the bottom ..."
	var m := _m("^put (target .+?) on (top|the bottom) of its owner's library$", s)
	if m != null:
		var slot := r._target(m.get_string(1))
		return slot >= 0 and str((r._targets[slot] as Dictionary)["kind"]) == "PERMANENT" \
			and _add(r, "TUCK", {"target": slot, "where": "top" if m.get_string(2).to_lower() == "top" else "bottom"})
	m = _m("^put (enchanted (?:creature|artifact|land|permanent)|target spell or nonland permanent) into its owner's library (second|third|fourth) from the top$", s)
	if m != null:
		var deep: int = {"second": 2, "third": 3, "fourth": 4}[m.get_string(2).to_lower()]
		if m.get_string(1).to_lower().begins_with("enchanted"):
			return _add(r, "INTO_LIBRARY", {"attached": true, "from_top": deep})
		if not r._clause("return target spell or nonland permanent to its owner's hand") or str((r._effects[-1] as Dictionary)["kind"]) != "TAKE_OFF":
			return false
		((r._effects[-1] as Dictionary)["params"] as Dictionary)["to"] = "LIBRARY_%d" % deep
		return true
	## "You may put it on your choice of the top or bottom of its owner's library." (Arashin Sovereign)
	if _m("^you may put it on your choice of the top or bottom of its owner's library$", s) != null and r._self_it:
		return _add(r, "TUCK", {"self": true}) and OracleIr.ExtraWords._may(r, "Put it on the top or bottom of its owner's library?")
	## "put that creature on top of its owner's library" (Elven Warhounds)
	m = _m("^put that (?:creature|permanent) on (top|the bottom) of its owner's library$", s)
	if m != null and str(r._event_on) in ["BLOCKED_BY", "BLOCKS", "SOURCE_DAMAGE"]:
		var home := r._effects.size()
		if not r._clause("return that creature to its owner's hand") or r._effects.size() != home + 1 or str((r._effects[home] as Dictionary)["kind"]) != "MOVE_ZONE":
			return false
		((r._effects[home] as Dictionary)["params"] as Dictionary)["to"] = "LIBRARY" if m.get_string(1).to_lower() == "top" else "LIBRARY_BOTTOM"
		return true
	## "Put each card exiled with it into its owner's hand.", "Return all cards exiled with ~ to their owner's hand."
	m = _m("^(?:put|return) (?:each card|all cards) exiled with (?:it|~) (?:in)?to (?:its|their) owner(?:'s|s') (hand|graveyard)s?$", s)
	if m != null:
		return _add(r, "EXILED_BACK", {"to": m.get_string(1).to_upper()})
	## "Shuffle all creature cards from target player's graveyard into that player's library."
	m = _m("^shuffle all (.+?) cards from target player's graveyard into (?:that player's|their) library$", s)
	if m != null:
		var q: Variant = r._card_filter(m.get_string(1))
		var whose := r._add_target("PLAYER", {}) if q is Dictionary and OracleIr.words_known(q) else -1
		return whose >= 0 and _add(r, "YARD_SHUFFLED", {"who": "TARGET_%d" % whose, "query": q})
	return false


# --- The rest ---------------------------------------------------------------------------------------------------------------------------------------

static func _bits(r: OracleIr, s: String) -> bool:
	if _m("^~ gains (?:flying|trample|haste|vigilance|menace|reach|deathtouch|lifelink|first strike|double strike|indestructible|hexproof)$", s) != null and OracleIr._full_line.contains(": "):
		return _add(r, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": r._keywords(s.substr(8)), "duration": "PERMANENT"})
	if _m("^~ can't be regenerated this turn$", s) != null:
		return _add(r, "MARK_TURN", {"self": true, "mark": "no_regen_turn"})
	## "draw a card, then discard a card unless her additional cost was paid"
	var paid := _m("^(.+?, then .+?) unless (?:~'s|her|his|its|their) additional cost was paid$", s)
	if paid != null:
		var unpaid := r._condition("~'s additional cost was paid")
		var from := r._effects.size()
		if not r._clause(paid.get_string(1)) or r._effects.size() < from + 2:
			return false
		_when(r._effects[-1], {"not": unpaid if not unpaid.is_empty() else {"cost_paid": true}})
		return true
	## "Destroy target nonland permanent if it's a creature or if {G}{W} was spent to cast ~."
	paid = _m("^(destroy|exile) (target [a-z ]+?) if it's (an? [a-z]+|[a-z]+) or if (.+)$", s)
	if paid != null:
		var d0 := r._effects.size()
		if not r._clause("%s %s if it's %s" % [paid.get_string(1), paid.get_string(2), paid.get_string(3)]) or r._effects.size() != d0 + 1:
			return false
		var or_if := r._condition(paid.get_string(4))
		var again: Dictionary = (r._effects[d0] as Dictionary).duplicate(true)
		if or_if.is_empty() or not OracleIr.words_known(or_if) or not (again["params"] as Dictionary).has("if_target_matches"):
			return false
		(again["params"] as Dictionary).erase("if_target_matches")
		_when(again, or_if)
		r._effects.append(again)
		return true
	## "Exile that creature instead if its controller has three or more poison counters."
	paid = _m("^exile that creature instead if its controller (.+)$", s)
	if paid != null:
		var gone_at := r._last_slot(range(r._targets.size()), ["PERMANENT"])
		var theirs := r._condition("you " + _yours(paid.get_string(1)))
		if gone_at < 0 or theirs.is_empty() or not OracleIr.words_known(theirs):
			return false
		var out := {"kind": "MOVE_ZONE", "params": {"target": gone_at, "to": "EXILE"}}
		_when(out, {"as_player": {"who": "CONTROLLER_OF_TARGET_%d" % gone_at, "cond": theirs}})
		r._effects.append(out)
		return true
	## "Counter target spell if you control more creatures than that spell's controller."
	paid = _m("^counter target spell if you control more ([a-z ]+?) than that spell's controller$", s)
	if paid != null:
		var kind_of := _things(r, paid.get_string(1))
		var aim := r._add_target("SPELL_ON_STACK", {}) if not kind_of.is_empty() else -1
		if aim < 0:
			return false
		var mine := {"query": kind_of.merged({"controller": "SOURCE_CONTROLLER"})}
		var stop := {"kind": "COUNTER_SPELL", "params": {"target": aim}}
		_when(stop, {"done": {"expr": "MINUS", "of": [mine, {"expr": "OF_SEAT", "who": "CONTROLLER_OF_TARGET_%d" % aim, "n": mine.duplicate(true)}]}, "min": 1})
		r._effects.append(stop)
		return true
	## "Destroy up to one Equipment attached to that creature."
	paid = _m("^(destroy|exile) up to one (equipment|aura) attached to that creature$", s)
	if paid != null:
		var wearer := r._last_slot(range(r._targets.size()), ["PERMANENT"])
		if wearer < 0 or r._targets.size() >= 4:
			return false
		var worn := {"subtype": paid.get_string(2).capitalize(), "on": {"target": wearer}}
		var chosen := r._targets.size()
		r._targets.append({"id": chosen, "kind": "PERMANENT", "count": 1, "query": {"subtype": worn["subtype"]}, "chosen": true, "optional": true})
		return _add(r, "PICK_OBJECT", {"slot": chosen, "query": worn, "optional": true}) \
			and (_add(r, "DESTROY", {"target": chosen}) if paid.get_string(1).to_lower() == "destroy" else _add(r, "MOVE_ZONE", {"target": chosen, "to": "EXILE"}))
	## "target creature defending player controls blocks it this combat if able"
	paid = _m("^(target .+?) blocks (it|~) this (combat|turn) if able$", s)
	if paid != null and (paid.get_string(2) == "~" or r._self_it):
		var b0 := r._effects.size()
		if not r._clause("%s blocks ~ this turn if able" % paid.get_string(1)) or r._effects.size() != b0 + 1 or str((r._effects[b0] as Dictionary)["kind"]) != "MUST_BLOCK":
			return false
		if paid.get_string(3).to_lower() == "combat":
			((r._effects[b0] as Dictionary)["params"] as Dictionary)["this_combat"] = true
		return true
	paid = _m("^you may have (target creature blocks?.*) ~ this turn if able$", s)
	if paid != null:
		return r._clause("target creature blocks ~ this turn if able") and OracleIr.ExtraWords._may(r, "Have a creature block it this turn if able?")
	## "Until end of turn, target creature has base power 1 or base toughness 1."
	paid = _m("^until end of turn, (target creature) has base power (\\d+) or base toughness (\\d+)$", s)
	if paid != null:
		var small := r._target(paid.get_string(1))
		if small < 0:
			return false
		var ways: Array = []
		for w in [["Base power %s" % paid.get_string(2), [int(paid.get_string(2)), null]], ["Base toughness %s" % paid.get_string(3), [null, int(paid.get_string(3))]]]:
			ways.append({"effects": [{"kind": "PUMP", "params": {"target": small, "power": 0, "toughness": 0, "keywords": [], "duration": "END_OF_TURN", "base_pt": w[1]}}], "text": w[0]})
		return _add(r, "MODAL", {"choose": 1, "modes": ways})
	## "Put a card you own with a silver counter on it from exile into your hand."
	paid = _m("^put an? card you own with an? ([a-z]+) counter on it from exile into your hand$", s)
	if paid != null:
		return _add(r, "DO_SOME", {"act": "HAND", "zone": "EXILE", "query": {"own": true, "has_counter": paid.get_string(1).to_lower()}, "n": 1, "must": true})
	## "Put a +1/+1 counter on target creature with power X."
	paid = _m("^(.+ target creature) with power x$", s)
	if paid != null:
		var p0 := r._targets.size()
		if not r._clause(paid.get_string(1)) or r._targets.size() != p0 + 1:
			return false
		((r._targets[p0] as Dictionary)["query"] as Dictionary)["limits"] = {"power_min": {"expr": "X"}, "power_max": {"expr": "X"}}
		return true
	## "~'s controller loses 2 life and you draw a card" when anyone may activate it
	paid = _m("^~'s controller (loses \\d+ life|discards a card|sacrifices ~)$", s)
	if paid != null and paid.get_string(1).to_lower().begins_with("loses"):
		return _add(r, "LOSE_LIFE", {"n": int(paid.get_string(1).get_slice(" ", 1)), "who": "HOLDER"})
	## "~ deals 2 damage to enchanted creature's controller"
	paid = _m("^~ deals (\\d+) damage to enchanted (?:creature|artifact|land|permanent|enchantment|planeswalker)'s controller$", s)
	if paid != null:
		return _add(r, "DEAL_DAMAGE", {"n": int(paid.get_string(1)), "who": "HOST_CONTROLLER"})
	## "Enchanted creature fights up to one target creature you don't control."
	var m := _m("^(you may have )?enchanted creature fights? ((?:up to one )?target creature .+)$", s)
	if m != null:
		var slot := r._target(m.get_string(2))
		if slot < 0 or not _add(r, "FIGHT", {"a": "HOST", "b": slot}):
			return false
		return m.get_string(1) == "" or OracleIr.ExtraWords._may(r, "Have enchanted creature fight it?")
	## "If it's a creature, it can't block this turn." after damage to any target
	if _m("^if it's a creature, it can't block this turn$", s) != null:
		var hit := r._last_slot(range(r._targets.size()), ["ANY_TARGET", "PERMANENT"])
		return hit >= 0 and _add(r, "PUMP", {"target": hit, "power": 0, "toughness": 0, "keywords": ["Can't block"], "duration": "END_OF_TURN"})
	m = _m("^(that player|the attacking player) gains control of ~ and untaps it$", s)
	if m != null:
		return r._clause(m.get_string(1) + " gains control of ~") and r._clause("untap ~")
	return false


## An effect that happens only if `cond` holds as it resolves.
static func _when(fx: Dictionary, cond: Dictionary) -> void:
	var p: Dictionary = fx["params"]
	p["if_cond"] = {"every": [p["if_cond"], cond]} if p.has("if_cond") else cond


static func _yours(verb: String) -> String:
	return RegEx.create_from_string("^(has|controls|doesn't control)\\b").sub(verb, "$1", false).replace("has ", "have ").replace("doesn't control", "don't control").replace("controls ", "control ")


# --- Triggers ------------------------------------------------------------------------------------------------------------------------------------

## The event of "When/Whenever <h>, ...": {} when it isn't one of these.
static func header(r: OracleIr, h: String) -> Dictionary:
	var m := _m("^~ blocks (two|three) or more creatures$", h)
	if m != null:
		return {"on": "BLOCKS", "min_blocking": OracleIr._num(m.get_string(1))}
	m = _m("^one or more (.+?) (?:fight or become blocked|become blocked or fight)$", h)
	if m != null:
		var out := r._header("one or more %s become blocked" % m.get_string(1))
		if out.is_empty() or str(out["on"]) != "BECOMES_BLOCKED":
			return {}
		out["also_on"] = ["FIGHTS"]
		return out
	if _m("^your commander is put into the command zone from anywhere$", h) != null:
		return {"on": "EV_MOVED", "scope": "ANY", "to": "COMMAND", "filter": {"own": true, "commander": true}}
	m = _m("^the first (noncreature|creature|artifact|enchantment|instant|sorcery) spell of a turn is cast$", h)
	if m != null:
		return {"on": "SPELL_CAST", "filter": {"types": [m.get_string(1).to_lower()], "nth_all": 1}}
	m = _m("^~ transforms into (?:~|[^,]+?) or dies$", h)
	if m != null:
		var turned := r._header("~ transforms into ~")
		if turned.is_empty():
			return {}
		turned["also_on"] = ["DIES"]
		return turned
	## "you cast a Doctor spell or creature spell with doctor's companion", "you discard a Spirit card or a card with disturb"
	m = _m("^(you|an opponent|a player) (casts?|discards?) (an? .+?) or (?:an? )?((?:[a-z]+ )*(?:spell|card)(?: with .+)?)$", h)
	if m != null:
		var one := r._header("%s %s %s" % [m.get_string(1), m.get_string(2), m.get_string(3)])
		var two := r._header("%s %s a %s" % [m.get_string(1), m.get_string(2), m.get_string(4)])
		return _either(one, two)
	return {}


## Two events that differ only in what they're about, as one that asks for either.
static func _either(one: Dictionary, two: Dictionary) -> Dictionary:
	if one.is_empty() or two.is_empty() or str(one["on"]) != str(two["on"]) or not one.get("filter") is Dictionary or not two.get("filter") is Dictionary:
		return {}
	var out := one.duplicate(true)
	var other := two.duplicate(true)
	var a: Dictionary = out["filter"]
	var b: Dictionary = other["filter"]
	if str(one["on"]) == "SPELL_CAST":
		if not a.get("query") is Dictionary or not b.get("query") is Dictionary:
			return {}
		var qa: Dictionary = a["query"]
		var qb: Dictionary = b["query"]
		a.erase("query")
		b.erase("query")
		if str(out) != str(other):
			return {}
		a["query"] = {"any": [qa, qb]}
		return out
	out.erase("filter")
	other.erase("filter")
	if str(out) != str(other):
		return {}
	out["filter"] = {"any": [a, b]}
	return out


# --- Conditions -----------------------------------------------------------------------------------------------------------------------------------

static func condition(r: OracleIr, t: String) -> Dictionary:
	match t:
		"you have a card in hand":
			return {"hand_min": 1}
		"it's your first, second, or third turn of the game":
			return {"turns_max": 3}
		"you control a ring-bearer":
			return {"has_bearer": true}
		"you don't control a ring-bearer":
			return {"has_bearer": false}
		"you lost life last turn":
			return {"life_lost_last": true}
		"you don't have max speed":
			return {"not": {"speed_min": 4}}
		"it wasn't cast or no mana was spent to cast it", "~ wasn't cast or no mana was spent to cast it", "it wasn't cast or no mana was spent to cast ~":
			return {"nothing_spent": true}
		"no mana was spent to cast it", "no mana was spent to cast ~":
			return {"all": [{"nothing_spent": true}, {"was_cast": true}]}
	var m := _m("^(?:~|it) has (one|two|three|four|five|\\d+) or fewer ([a-z]+|\\+1/\\+1) counters on it$", t)
	if m != null:
		return {"not": {"self_counters": {"name": m.get_string(2), "min": OracleIr._num(m.get_string(1)) + 1}}}
	m = _m("^enchanted (?:creature|artifact|permanent)'s (power|toughness) is (\\d+) or (greater|less)$", t)
	if m != null:
		return {"host_is": {m.get_string(1) + ("_min" if m.get_string(3) == "greater" else "_max"): int(m.get_string(2))}}
	m = _m("^enchanted creature is an? ([a-z]+) or ([a-z]+)$", t)
	if m != null and SubtypeDb.canonical(m.get_string(1)) != "" and SubtypeDb.canonical(m.get_string(2)) != "":
		return {"host_is": {"any": [{"subtype": SubtypeDb.canonical(m.get_string(1))}, {"subtype": SubtypeDb.canonical(m.get_string(2))}]}}
	if t == "you control a land of each basic land type and a creature of each color":
		return {"all": [{"amount": {"expr": "DOMAIN"}, "n_min": 5}, {"amount": {"expr": "COLORS_AMONG", "among": {"type": "creature", "controller": "SOURCE_CONTROLLER"}}, "n_min": 5}]}
	m = _m("^each player has (\\d+) or less life$", t)
	if m != null:
		return {"lives_max": int(m.get_string(1))}
	m = _m("^you control the (most|fewest) ([a-z ]+?)$", t)
	if m != null:
		var held := _things(r, m.get_string(2))
		return {} if held.is_empty() else {"most" if m.get_string(1) == "most" else "fewest": {"who": "YOU", "query": held}}
	m = _m("^you control (two|three|four|five) or more (lands|creatures|permanents) with the same name$", t)
	if m != null:
		var q := _things(r, m.get_string(2) + " you control")
		return {} if q.is_empty() else {"same_named": {"query": q, "min": OracleIr._num(m.get_string(1))}}
	m = _m("^you've cast (two|three|four|five) or more instant and sorcery spells this turn$", t)
	if m != null:
		return {"amount": {"expr": "CAST_TURN", "who": "YOU", "words": [], "any_of": ["instant", "sorcery"]}, "n_min": OracleIr._num(m.get_string(1))}
	m = _m("^(two|three|four|five) or more (creature )?cards were put into graveyards from anywhere this turn$", t)
	if m != null:
		return {"amount": {"expr": "TURN", "of": "YARD", "who": "ANY"}.merged({"among": {"type": "creature"}} if m.get_string(2) != "" else {}), "n_min": OracleIr._num(m.get_string(1))}
	m = _m("^there are (two|three|four|five) or more unlocked doors among rooms you control$", t)
	if m != null:
		return {"amount": {"expr": "DOORS"}, "n_min": OracleIr._num(m.get_string(1))}
	m = _m("^~ blocked or was blocked by (an? .+?) this turn$", t)
	if m != null:
		var by := _things(r, m.get_string(1))
		return {} if by.is_empty() else {"self_is": {"fought": {"by": by}}}
	return {}


# --- Whole lines ------------------------------------------------------------------------------------------------------------------------------------

## Statics said in full, and what they are.
const STANDING := {
	"you may activate abilities of creatures you control as though those creatures had haste": {"quick_acts": true},
	"spells and abilities your opponents control can't cause you to sacrifice permanents": {"no_forced_sac": true},
	"if an opponent would mill one or more cards, they mill twice that many cards instead": {"mill_more": {"mult": 2, "add": 0}},
	"if an opponent would mill one or more cards, they mill that many cards plus four instead": {"mill_more": {"mult": 1, "add": 4}},
	"if you would scry a number of cards, scry that many cards plus one instead": {"scry_more": 1},
	"if an opponent would lose life during your turn, they lose twice that much life instead": {"foes_lose_double": true},
	"you may activate the loyalty abilities of ~ twice each turn rather than only once": {"loyalty_acts": {"query": {"self": true}, "n": 2}},
	"you may activate the loyalty abilities of planeswalkers you control twice each turn rather than only once": {"loyalty_acts": {"query": {"controller": "SOURCE_CONTROLLER", "type": "planeswalker"}, "n": 2}},
	"if you would create a clue, food, or treasure token, instead create one of each": {"token_set": {"of": ["clue", "food", "treasure"], "make": ["clue", "food", "treasure"]}},
	"if you would create a food token, instead create a food token and a treasure token": {"token_set": {"of": ["food"], "make": ["food", "treasure"]}},
}


static func line(def: CardDefinition, t: String) -> Array:
	var low := t.to_lower()
	if STANDING.has(low):
		return [OracleIr._st({"scope": "NONE"}.merged((STANDING[low] as Dictionary).duplicate(true)))]
	var said := _same(t)
	if said != "" and said.to_lower() != low:
		return OracleIr.new()._read_line(def, said + ".")
	var r := OracleIr.new()
	var hurts := _hurt_line(def, t)
	if not hurts.is_empty():
		return hurts
	## "Equipped creature has deathtouch during your turn. Otherwise, it has reach."
	var two := _m("^(.+? has [a-z ]+? (?:during your turn|as long as [^.]+))\\. otherwise, it has ([a-z ]+)$", t)
	if two != null:
		var first := OracleIr.new()._read_line(def, two.get_string(1) + ".")
		var other: Array = r._keywords(two.get_string(2))
		if first.size() != 1 or str((first[0] as Dictionary)["kind"]) != "STATIC" or other.is_empty() or not ((first[0] as Dictionary)["static"] as Dictionary).has("condition"):
			return []
		var second: Dictionary = (first[0] as Dictionary).duplicate(true)
		(second["static"] as Dictionary)["keywords"] = other
		(second["static"] as Dictionary)["condition"] = {"not": ((first[0] as Dictionary)["static"] as Dictionary)["condition"]}
		return [first[0], second]
	## "~'s power and toughness are each equal to the exiled card's mana value.", "... the total power of the exiled cards used to craft it"
	two = _m("^~'s (power and toughness are each|power is|toughness is) equal to (?:the exiled card's (mana value|power)|the total (power|mana value) of the exiled cards used to craft (?:it|~))$", t)
	if two != null:
		var sized := {"expr": "EXILED_STAT", "stat": "mv" if (two.get_string(2) + two.get_string(3)).to_lower() == "mana value" else "power"}
		var cda := {}
		if two.get_string(1).to_lower() != "toughness is":
			cda["p"] = sized
		if two.get_string(1).to_lower() != "power is":
			cda["t"] = sized.duplicate()
		return [OracleIr._st({"scope": "SELF", "cda_pt": cda})]
	## "~ can block an additional creature each combat for each Equipment attached to ~."
	two = _m("^~ can block an additional creature each combat for each (.+)$", t)
	if two != null:
		var per: Variant = r._count_expr(two.get_string(1))
		return [OracleIr._st({"scope": "SELF", "more_blocks_each": per})] if per is Dictionary and OracleIr.words_known(per) else []
	## "Each creature you control gets +1/+0 for each time it has attacked this turn."
	two = _m("^each creature you control gets \\+(\\d)/\\+(\\d) for each time it has attacked this turn$", t)
	if two != null:
		return [OracleIr._st({"scope": "ALL", "query": {"type": "creature", "controller": "SOURCE_CONTROLLER"}, "x_own": true, "x_power": {"expr": "TIMES_ATTACKED", "mult": int(two.get_string(1))},
			"x_toughness": {"expr": "TIMES_ATTACKED", "mult": int(two.get_string(2))}})]
	## "Except for creatures named ~ and artifact creatures, creatures you control can't attack."
	if low == "except for creatures named ~ and artifact creatures, creatures you control can't attack":
		return [OracleIr._st({"scope": "ALL", "keywords": ["Can't attack"], "query": {"type": "creature", "controller": "SOURCE_CONTROLLER", "none": [{"name": def.name.to_lower()}, {"type": "artifact"}]}})]
	## "Equipment named Sword of Kaldra, ~, and Helm of Kaldra have indestructible."
	two = _m("^equipment named ([^\"]+?) have ([a-z ]+)$", t)
	if two != null:
		var called: Array = Array(two.get_string(1).replace(", and ", "|").replace(", ", "|").split("|", false)).map(func(w: String) -> Dictionary: return {"name": w.replace("~", def.name).to_lower()})
		var lent: Array = r._keywords(two.get_string(2))
		return [OracleIr._st({"scope": "ALL", "keywords": lent, "query": {"subtype": "Equipment", "any": called}})] if not lent.is_empty() else []
	## "Creatures you control that are Zombies and/or tokens get +1/+1 and have flying."
	two = _m("^creatures you control that are ([a-z]+) and/or tokens (.+)$", t)
	if two != null and SubtypeDb.canonical(OracleIr.MoreWords.singular(two.get_string(1))) != "":
		var plain := OracleIr.new()._read_line(def, "Creatures you control %s." % two.get_string(2))
		for ab in plain:
			var sq: Dictionary = ((ab as Dictionary).get("static", {}) as Dictionary).get("query", {})
			if str((ab as Dictionary).get("kind", "")) != "STATIC" or sq != {"type": "creature", "controller": "SOURCE_CONTROLLER"}:
				return []
			sq["any"] = [{"subtype": SubtypeDb.canonical(OracleIr.MoreWords.singular(two.get_string(1)))}, {"token": true}]
		return plain
	## "Each untapped creature you control gets +0/+2 as long as it's not attacking."
	two = _m("^(each .+?creature you control gets \\+\\d/\\+\\d) as long as it's not attacking$", t)
	if two != null:
		var calm := OracleIr.new()._read_line(def, two.get_string(1) + ".")
		if calm.size() != 1 or not ((calm[0] as Dictionary).get("static", {}) as Dictionary).get("query") is Dictionary:
			return []
		(((calm[0] as Dictionary)["static"] as Dictionary)["query"] as Dictionary)["nonattacking"] = true
		return calm
	## "You have no maximum hand size and don't lose the game for having 0 or less life."
	two = _m("^(you have no maximum hand size) and (don't lose the game .+)$", t)
	if two != null:
		return _all_read(def, [two.get_string(1) + ".", "You " + two.get_string(2) + "."])
	## "{3}{G}{G}: Return ~ and target land card from your graveyard to the battlefield tapped."
	two = _m("^([^:\"]+): return ~ and (target .+? card) from your graveyard to (the battlefield(?: tapped)?|your hand)$", t)
	if two != null:
		var alone := OracleIr._read_clean(def, "%s: Return ~ from your graveyard to %s." % [two.get_string(1), two.get_string(3)])
		if alone.size() != 1 or not r._read_effects("Return %s from your graveyard to %s" % [two.get_string(2), two.get_string(3)]):
			return []
		var both: Dictionary = (alone[0] as Dictionary).duplicate(true)
		if not (both["targets"] as Array).is_empty():
			return []
		both["targets"] = r._targets
		(both["effects"] as Array).append_array(r._effects)
		return [both]
	## "At the beginning of your first main phase, add {R} or {G} for each Raccoon you control."
	two = _m("^(at the beginning of .+?), add (\\{[WUBRG]\\}) or (\\{[WUBRG]\\}) for each (.+)$", t)
	if two != null:
		var mana := OracleIr.new()._read_line(def, "%s, add %s for each %s." % [two.get_string(1), two.get_string(2), two.get_string(4)])
		if mana.size() != 1 or str((((mana[0] as Dictionary)["effects"] as Array)[0] as Dictionary)["kind"]) != "ADD_MANA":
			return []
		((((mana[0] as Dictionary)["effects"] as Array)[0] as Dictionary)["params"] as Dictionary)["mana"] = "{%s|%s}" % [two.get_string(2).substr(1, 1), two.get_string(3).substr(1, 1)]
		return mana
	## "Creatures with power greater than the number of cards in your hand can't attack." (Ensnaring Bridge), "Creatures your opponents control with power
	## less than ~'s power are goaded.", "Creatures with power less than ~'s power can't block creatures you control."
	var m := _m("^creatures( your opponents control)? with (power|toughness) (less|greater) than (.+?) ((?:can't|are goaded).*)$", t)
	if m != null and m.get_string(5).to_lower() != "can't block ~":
		var n: Variant = r._amount_phrase(m.get_string(4))
		var rule: Array = OracleIr.CombatWords.rules(m.get_string(5))
		if not (n is Dictionary) or not OracleIr.words_known(n) or rule.is_empty():
			return []
		var less := m.get_string(3).to_lower() == "less"
		var q := {"type": "creature", "limits": {m.get_string(2).to_lower() + ("_max" if less else "_min"): (n as Dictionary).merged({"add": int((n as Dictionary).get("add", 0)) + (-1 if less else 1)}, true)}}
		if m.get_string(1) != "":
			q["controller"] = "OPPONENT"
		return [OracleIr._st({"scope": "ALL", "query": q, "keywords": rule})]
	## "Creatures with power less than the number of Islands you control can't block ~.", "Creatures with power 2 or less can't block it."
	m = _m("^creatures with (power|toughness) (less|greater) than (.+?) can't block ~$", t)
	if m != null:
		var than: Variant = r._amount_phrase(m.get_string(3))
		if not (than is Dictionary) or not OracleIr.words_known(than):
			return []
		var under := m.get_string(2).to_lower() == "less"
		return [OracleIr._st({"scope": "NONE", "cant_be_blocked_by_group": {"query": {"self": true}, "by": {"type": "creature", "limits": {m.get_string(1).to_lower() + ("_max" if under else "_min"):
			(than as Dictionary).merged({"add": int((than as Dictionary).get("add", 0)) + (-1 if under else 1)}, true)}}}})]
	## "For each basic land type among lands you control, ~ has landwalk of that type." (Magnigoth Treefolk)
	if low == "for each basic land type among lands you control, ~ has landwalk of that type":
		var walks: Array = []
		for land in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
			walks.append(OracleIr._st({"scope": "SELF", "keywords": [land + "walk"], "condition": {"controls": {"subtype": land, "controller": "SOURCE_CONTROLLER"}, "min": 1}}))
		return walks
	## "~ gets +3/+3 for each opponent whose life total is less than half their starting life total." (Anya)
	m = _m("^~ gets \\+(\\d)/\\+(\\d) for each opponent whose life total is less than half their starting life total$", t)
	if m != null:
		var hurt := {"expr": "TURN", "of": "PLAYERS", "did": "AMOUNT", "who": "OPPONENT", "amount": {"expr": "LIFE"}, "under_half": 0}
		return [OracleIr._st({"scope": "SELF", "x_power": hurt.merged({"mult": int(m.get_string(1))}), "x_toughness": hurt.merged({"mult": int(m.get_string(2))})})]
	## "Whenever you cast a spell that's white, blue, black, or red, put a +1/+1 counter on ~." (Quirion Dryad)
	m = _m("^(whenever you cast a )spell that's ((?:(?:white|blue|black|red|green), )+(?:or )?(?:white|blue|black|red|green)), (.+)$", t)
	if m != null:
		var hues: Array = Array(m.get_string(2).to_lower().replace("or ", "").split(", ")).map(func(w: String) -> Dictionary: return {"color": COLORS[w]})
		return _refiltered(def, "%swhite spell, %s." % [m.get_string(1), m.get_string(3)], func(f: Dictionary) -> bool:
			if str(f.get("color", "")) != "W":
				return false
			f.erase("color")
			f["any"] = hues
			return true)
	m = _m("^(whenever you cast a creature spell with power )(\\d+), (\\d+), or (\\d+), (.+)$", t)
	if m != null and int(m.get_string(4)) == int(m.get_string(2)) + 2 and int(m.get_string(3)) == int(m.get_string(2)) + 1:
		var top := int(m.get_string(4))
		return _refiltered(def, "%s%s or greater, %s." % [m.get_string(1), m.get_string(2), m.get_string(5)], func(f: Dictionary) -> bool:
			if not f.has("power_min"):
				return false
			f["power_max"] = top
			return true)
	return []


static func _all_read(def: CardDefinition, lines: Array) -> Array:
	var out: Array = []
	for l in lines:
		var got := OracleIr.new()._read_line(def, str(l))
		if got.is_empty() or OracleIr.has_note(got):
			return []
		out.append_array(got)
	return out


## Damage seen from the side of what dealt it: "Whenever a creature deals damage to ~, ~ deals that much damage to that creature.", "Whenever
## enchanted creature deals damage, ...", "Whenever a creature deals combat damage to its owner, ...", "Whenever ~ deals 6 or more damage to an
## opponent, ...". "That creature" is the one dealing it.
static func _hurt_line(def: CardDefinition, t: String) -> Array:
	var m := _m("^whenever ~ deals (\\d+) or more damage to an opponent, (.+)$", t)
	if m != null:
		var base := OracleIr.new()._read_line(def, "Whenever ~ deals damage to an opponent, %s." % m.get_string(2))
		if base.size() != 1:
			return []
		(base[0] as Dictionary)["trigger"] = {"on": "SOURCE_DAMAGE", "scope": "ANY", "from": {"self": true}, "to": {"player": "OPPONENT"}, "min": int(m.get_string(1))}
		return base
	m = _m("^whenever a creature deals (combat )?damage to its owner, (.+)$", t)
	if m != null:
		var hit := OracleIr.new()._read_line(def, "Whenever a creature deals combat damage to you, %s." % m.get_string(2))
		if hit.size() != 1 or _m("\\b(?:that|its|their|they)\\b", m.get_string(2)) != null:
			return []
		var trig := {"on": "SOURCE_DAMAGE", "scope": "ANY", "from": {"q": {"type": "creature"}}, "to": {"player": "ANY"}, "to_its_owner": true}
		if m.get_string(1) != "":
			trig["combat"] = true
		(hit[0] as Dictionary)["trigger"] = trig
		return hit
	m = _m("^whenever (an?|enchanted) creature deals (combat )?damage(?: to (~|enchanted creature|enchanted planeswalker))?, (.+)$", t)
	if m == null or (m.get_string(1).to_lower() != "enchanted" and m.get_string(3) == "") or _m("\\bthat creature\\b", m.get_string(4)) == null:
		return []
	## ("that much" is put in afterwards: read alone, the sentence has nothing to count)
	var much := RegEx.create_from_string("(?i)~ deals that much damage to that creature").sub(m.get_string(4), "~ deals 990 damage to it")
	var read := OracleIr.new()._read_line(def, "Whenever a creature deals combat damage to you, %s." % much)
	for fx in ((read[0] as Dictionary)["effects"] as Array) if read.size() == 1 else []:
		var fp: Dictionary = (fx as Dictionary)["params"]
		if fp.get("n") is int and int(fp["n"]) == 990:
			fp["n"] = {"expr": "EVENT_AMOUNT"}
	if read.size() != 1 or not str((read[0] as Dictionary)["trigger"].get("on", "")) in ["COMBAT_DAMAGE_TO_PLAYER", "YOU_DAMAGED"]:
		return []
	var ev := {"on": "SOURCE_DAMAGE", "scope": "ANY", "from": {"host": true} if m.get_string(1).to_lower() == "enchanted" else {"q": {"type": "creature"}}, "object": "DEALER"}
	match m.get_string(3).to_lower():
		"":
			ev["to"] = {"player": "ANY", "object": {}}
			ev["together"] = "SOURCE"
		"~":
			ev["to"] = {"self": true}
		_:
			ev["to"] = {"host": true}
	if m.get_string(2) != "":
		ev["combat"] = true
	(read[0] as Dictionary)["trigger"] = ev
	return read


## The same trigger with its spell filter changed by `fix` (false: it isn't written as thought, so the line stays unread).
static func _refiltered(def: CardDefinition, said: String, fix: Callable) -> Array:
	var read := OracleIr.new()._read_line(def, said)
	if read.size() != 1 or not ((read[0] as Dictionary).get("trigger", {}) as Dictionary).get("filter") is Dictionary:
		return []
	var out: Dictionary = (read[0] as Dictionary).duplicate(true)
	var f: Dictionary = (out["trigger"] as Dictionary)["filter"]
	return [out] if fix.call(f["query"] if f.get("query") is Dictionary else f) else []


## A line said in words the reader knows; "" when there are none.
const LINES := [
	["^as long as you control exactly one creature, that creature gets (.+?) and has (.+)$", "As long as you control exactly one creature, creatures you control get $1 and have $2"],
	["^creature cards you own that aren't on the battlefield have flash$", "You may cast creature spells as though they had flash"],
	["^whenever a player kicks a spell, (.+)$", "Whenever a player casts a kicked spell, $1"],
	["^when ~ dies during combat, (.+)$", "When ~ dies, if it's combat, $1"],
	["^~ gets (.+?) as long as there are (.+)$", "As long as there are $2, ~ gets $1"],
	["^(creatures you control) can't be the targets of (.+)$", "$1 can't be the target of $2"],

]


static func _same(t: String) -> String:
	for row in LINES:
		var rx := RegEx.create_from_string("(?i)" + str(row[0]))
		if rx.search(t) != null:
			return rx.sub(t, str(row[1]))
	return ""
