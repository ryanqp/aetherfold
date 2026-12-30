extends RefCounted
## Static rules said in a whole sentence: what enters tapped, what may be cast as though it had flash, damage that can't bring your life
## total under a number, damage prevented for good; and lines that say the same more than once ("The same is true for ...", "Otherwise, ...",
## "... instead as long as ..."). No class_name: preload it (RuleWords).

const IfWords = preload("res://engine/cards/if_words.gd")
const CombatWords = preload("res://engine/cards/combat_words.gd")

## The keywords a "The same is true for ..." line goes through.
const SAME := ["flying", "fear", "first strike", "double strike", "deathtouch", "haste", "hexproof", "indestructible", "intimidate", "landwalk", "lifelink", "menace", "protection",
	"reach", "shadow", "shroud", "skulk", "trample", "vigilance", "protection from any color"]
const LANDWALKS := ["plainswalk", "islandwalk", "swampwalk", "mountainwalk", "forestwalk"]
const COLOR_WORDS := ["white", "blue", "black", "red", "green"]
const QUALITIES := ["white", "blue", "black", "red", "green", "everything", "artifacts", "creatures", "enchantments", "instants", "sorceries", "multicolored",
	"monocolored", "all colors", "Demons", "Dragons", "Vampires", "Werewolves", "Zombies"]


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string(pattern).search(s)


static func _st(spec: Dictionary) -> Array:
	return [{"kind": "STATIC", "static": spec, "costs": [], "targets": [], "effects": [], "restrictions": []}]


static func line(def: CardDefinition, text: String) -> Array:
	var s := text.strip_edges()
	if not s.ends_with(".") and not s.ends_with("\""):
		s += "."
	var one := rule(s)
	if not one.is_empty():
		return one
	var again := repeated(s)
	if not again.is_empty():
		return _all(def, again)
	## "Creatures you control also get +1/+0", "gets an additional +2/+2": bonuses add up anyway
	if not s.contains(" instead"):
		var plain := RegEx.create_from_string("\\b(gets?) an additional ([+-])").sub(s, "$1 $2", true)
		plain = RegEx.create_from_string("\\balso (gets?|has|have) ").sub(plain, "$1 ", true)
		if plain != s:
			return _read(def, plain)
	## "Enchanted creature gets -2/-0. It gets -6/-0 instead as long as its controller has seven or more cards in their graveyard."
	var two := _m("^((~|Enchanted creature|Equipped creature) [^.\"]+)\\. (?:It|He|She|~) ([^.\"]+) instead as long as ([^.]+)\\.$", s)
	if two != null:
		return _all(def, ["%s unless %s." % [two.get_string(1), two.get_string(4)], "%s %s as long as %s." % [two.get_string(2), two.get_string(3), two.get_string(4)]])
	## "As long as you control enchanted creature, it gets +2/+2. Otherwise, it can't block."
	two = _m("^(?:As long as ([^.\"]+?), ([^.\",]+)|([^.\"]+) as long as ([^.\"]+))\\. Otherwise, ([^.\"]+)\\.$", s)
	if two != null:
		var held := two.get_string(1) + two.get_string(4)
		var first := two.get_string(2) + two.get_string(3)
		var other := two.get_string(5)
		var who := _m("(?i)^(~|enchanted creature|equipped creature)\\b|\\b(enchanted creature|equipped creature)$", held if two.get_string(1) != "" else first)
		if who != null:
			var name := who.get_string(1) + who.get_string(2)
			first = RegEx.create_from_string("^(?:it|he|she) ").sub(first, name + " ")
			other = RegEx.create_from_string("^(?:it|he|she) ").sub(other, name + " ")
		return _all(def, ["%s as long as %s." % [_up(first), held], "%s unless %s." % [_up(other), held]])
	return []


static func _up(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)


## Every sentence read as a line of its own; [] when one isn't.
static func _all(def: CardDefinition, lines: Array) -> Array:
	var out: Array = []
	for l in lines:
		var got := _read(def, str(l))
		if got.is_empty():
			return []
		out.append_array(got)
	return out


static func _read(def: CardDefinition, s: String) -> Array:
	var got: Array = OracleIr.new()._read_line(def, s)
	return [] if str(got).contains("NOTE_UNREAD") else got


## "As long as a card exiled with ~ has flying, ~ has flying. The same is true for first strike, landwalk, and trample." -> the first sentence
## once for each keyword (after a trigger's own words, as sentences of one effect).
static func repeated(s: String) -> Array:
	var m := _m("^([^.]+)\\. The same is true for ([^.]+)\\.$", s)
	if m == null:
		return []
	var said := m.get_string(1)
	var words: Array = Array(m.get_string(2).replace(", and ", ", ").replace(" and ", ", ").split(", ", false))
	if not words.all(func(w: String) -> bool: return w in SAME):
		return []
	var lead := ""
	for k in SAME:
		if said.count(str(k)) >= 2 and str(k).length() > lead.length():
			lead = k
	if lead == "":
		return []
	var each: Array = []
	for w in [lead] + words:
		match str(w):
			"landwalk":
				each.append_array(LANDWALKS)
			"protection":
				each.append_array(QUALITIES.map(func(q: String) -> String: return "protection from " + q))
			"protection from any color":
				each.append_array(COLOR_WORDS.map(func(q: String) -> String: return "protection from " + q))
			_:
				each.append(w)
	var trig := _m("^((?:At|When|Whenever) [^,]+, )(.+)$", said)
	if trig == null:
		return each.map(func(k: String) -> String: return said.replace(lead, k) + ".")
	return [trig.get_string(1) + ". ".join(PackedStringArray(each.map(func(k: String) -> String:
		var t := trig.get_string(2).replace(lead, k)
		return t if k == lead else _up(t)))) + "."]


## One sentence that is a rule by itself.
static func rule(s: String) -> Array:
	## "During your turn, <rule>"
	var turn := _m("^During your turn, (.+)$", s)
	if turn != null:
		var timed: Array = []
		for ab in rule(_up(turn.get_string(1))):
			var one := IfWords.with_condition(ab, {"my_turn": true})
			if one.is_empty():
				return []
			timed.append(one)
		return timed
	## "Artifacts, creatures, and lands your opponents control enter tapped.", "Lands you control enter untapped."
	var m := _m("^([^.\"]+?)(?: played by your opponents)? enter (tapped|untapped)\\.$", s)
	if m != null:
		var who := m.get_string(1).to_lower() + (" your opponents control" if s.contains(" played by your opponents ") else "")
		var q := _shared_side(who)
		return [] if q.is_empty() else _st({"scope": "NONE", "group_enters": {"query": q, "tapped": m.get_string(2) == "tapped"}})
	## "You may cast spells as though they had flash.", "Any player may cast Sliver spells as though they had flash."
	m = _m("^(You|Any player) may cast ([^.\"]*?)spells( with [^.\"]+?)? as though they had flash\\.$", s)
	if m != null:
		var spec := {"scope": "NONE", "flash_for": {}}
		if m.get_string(1) != "You":
			spec["flash_anyone"] = true
		if m.get_string(2).strip_edges() != "":
			var said := OracleIr.new()._spell_subject(m.get_string(2) + "spells" + m.get_string(3))
			if said.is_empty() or not (said.get("filter") is Dictionary) or (said["filter"] as Dictionary).is_empty() or not OracleIr.words_known(said) \
					or not said.keys().all(func(k: Variant) -> bool: return str(k) in ["who", "filter"]):
				return []
			spec["flash_for"] = said["filter"]
		return _st(spec)
	## "You may cast ~ as though it had flash if you control a Human." (the condition is read by IfWords)
	if s in ["You may cast ~ as though it had flash.", "~ has flash."]:
		return _st({"scope": "NONE", "self_flash": true})
	m = _m("^All (.+?) able to block (~|enchanted creature|equipped creature|~ or enchanted creature) do so\\.$", s)
	if m != null and (m.get_string(1) == "creatures" or not CombatWords.group(m.get_string(1)).is_empty()):
		var lures: Array = []
		for who in m.get_string(2).split(" or "):
			lures.append_array(_st({"scope": {"~": "SELF", "enchanted creature": "ENCHANTED", "equipped creature": "EQUIPPED"}[who],
				"keywords": ["Must be blocked by all" + ("" if m.get_string(1) == "creatures" else " " + m.get_string(1))]}))
		return lures
	## "If ~ attacks, all creatures you control attack if able.", "If a creature you control attacks, ~ also attacks if able."
	m = _m("^If (.+?) attacks, (?:all )?(.+?) (?:also )?attacks? if able\\.$", s)
	if m != null:
		var ends: Array = []
		for who2 in [m.get_string(1), m.get_string(2).replace("creatures that opponent controls", "creatures your opponents control").replace(" counters on them", " counter on it")]:
			if who2 == "~":
				ends.append("SELF")
			else:
				var them := OracleIr.new()._event_subject(str(who2).trim_prefix("a ").trim_prefix("an "), false)
				if them.is_empty() or not OracleIr.words_known(them):
					return []
				ends.append(them)
		return _st({"scope": "NONE", "attack_along": {"if": ends[0], "then": ends[1]}})
	if s == "Each opponent must attack with at least one creature each combat if able.":
		return _st({"scope": "NONE", "one_attacks": true})
	m = _m("^Damage that would reduce your life total to less than (\\d+) reduces it to (\\d+) instead\\.$", s)
	if m != null and m.get_string(1) == m.get_string(2):
		return _st({"scope": "NONE", "life_floor": int(m.get_string(1))})
	if s == "Damage doesn't cause you to lose life.":
		return _st({"scope": "NONE", "damage_life": "NONE"})
	if s == "All damage is dealt to you as though its source had infect.":
		return _st({"scope": "NONE", "damage_life": "POISON"})
	m = _m("(?i)^prevent all (combat )?damage (?:that would be dealt to (~|you|enchanted creature|equipped creature)|(?:that would be dealt by )?(~|enchanted creature|equipped creature)(?: would deal)?)\\.$", s)
	if m != null and not (m.get_string(3) != "" and s.contains(" by ") == s.contains(" would deal.")):
		var side := {"combat_only": m.get_string(1) != "", "to": "ANY", "from": "ANY"}
		side["to" if m.get_string(2) != "" else "from"] = {"~": "SELF", "you": "YOU"}.get((m.get_string(2) + m.get_string(3)).to_lower(), "ENCHANTED")
		return _st({"scope": "NONE", "prevent_damage": side})
	return []


## "artifacts, creatures, and lands your opponents control": the player goes with every part of the list.
static func _shared_side(who: String) -> Dictionary:
	var m := _m("^(.+?)( your opponents control| you control)?$", who)
	var parts: Array = []
	for p in m.get_string(1).replace(", and ", "|").replace(" and ", "|").replace(", ", "|").split("|", false):
		var q := CombatWords.group(str(p) + m.get_string(2))
		if q.is_empty():
			return {}
		parts.append(q)
	return parts[0] if parts.size() == 1 else {"any": parts}


# --- What they do -----------------------------------------------------------------------------------------

## What the rules of the permanents on the battlefield say with `key` in their static, when they hold now: [[permanent, spec], ...]
static func standing(state: GameState, key: String) -> Array:
	var out: Array = []
	if state == null or state.zones == null or state.layers == null:
		return out
	for oid in state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).sources():
		var src: GameObject = state.objects.get(oid)
		if src == null or src.face_down or not (src.definition is CardDefinition):
			continue
		for a in (src.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and ab.static_spec.has(key) and ab.speaks(src, key) and not state.layers.loses_abilities(state, src):
				out.append([src, ab.static_spec])
	for pair in state.layers.handed_statics(state):
		if (pair[1] as Ability).static_spec.has(key) and (pair[1] as Ability).speaks(pair[0], key):
			out.append([pair[0], (pair[1] as Ability).static_spec])
	return out


## "Creatures your opponents control enter tapped." / "Lands you control enter untapped." (CR 614.1d): 1 tapped, 0 untapped, -1 nothing is
## said about it. Whoever controls it picks the order (CR 616.1), so untapped wins.
static func enters_how(state: GameState, obj: GameObject) -> int:
	var how := -1
	for pair in standing(state, "group_enters"):
		var g: Dictionary = pair[1]["group_enters"]
		if pair[0] != obj and Query._matches(obj, pair[0], g["query"]):
			if not bool(g["tapped"]):
				return 0
			how = 1
	return how


## Life lost to `n` damage dealt to a player without infect (CR 120.3a), and the poison counters it gives instead.
## Who controlled the last spell fitting `query` that dealt damage to that player this turn (Suffocation); -1: none did.
static func burner(state: GameState, pid: int, query: Dictionary) -> int:
	var last := -1
	for e in state.log.since(state.turn_seq):
		var pay: Dictionary = (e as GameEvent).payload
		if (e as GameEvent).type != EngineEnums.EventType.DAMAGE or int(pay.get("to_player", -1)) != pid or int(pay.get("amount", 0)) <= 0 or not pay.get("by") is GameObject:
			continue
		var by: GameObject = pay["by"]
		if by.definition is CardDefinition and ((by.definition as CardDefinition).is_instant() or (by.definition as CardDefinition).is_sorcery()) and Query._matches(by, by, query):
			last = int(pay.get("seat", by.controller_id))
	return last


static func hurt(engine: RulesEngine, pid: int, n: int) -> void:
	var p: PlayerState = engine.state.players[pid]
	var loss := n
	for pair in standing(engine.state, "damage_life"):
		if (pair[0] as GameObject).controller_id == pid:
			if str(pair[1]["damage_life"]) == "POISON":
				p.poison += loss
			loss = 0
	var floors: Array = standing(engine.state, "life_floor").filter(func(pr: Array) -> bool: return (pr[0] as GameObject).controller_id == pid).map(
		func(pr: Array) -> int: return int(pr[1]["life_floor"]))
	if int(engine.state.turn_marks.get("life_floor_%d" % pid, -1)) == engine.state.turn_number:
		floors.append(1)
	for f in floors:
		if p.life >= int(f):
			loss = mini(loss, p.life - int(f))
	p.life -= engine.life_to_lose(pid, loss)
