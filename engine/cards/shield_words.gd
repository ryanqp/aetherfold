extends RefCounted
## "If damage would be dealt to ~, prevent that damage and put that many +1/+1 counters on it.", "Prevent all noncombat damage that would be
## dealt to creatures you control.", "The next time a source of your choice would deal damage to you this turn, prevent that damage. You gain
## life equal to the damage prevented this way.", "All damage that would be dealt to you is dealt to ~ instead." (CR 614, 615).
## They become the static `shield` or the effect SHIELD (engine/replacement/shields.gd). No class_name: preload it (ShieldWords).

const DMG := "(combat |noncombat |)damage"
## What may come with a prevention: it happens at once, with nobody asked anything.
const StackWords = preload("res://engine/cards/stack_words.gd")

const PLAIN_KINDS := ["PUT_COUNTER", "REMOVE_COUNTERS", "TAKE_COUNTERS", "GAIN_LIFE", "LOSE_LIFE", "CREATE_TOKEN", "MILL", "DRAW", "DEAL_DAMAGE", "EXILE_TOP",
	"POISON", "ADD_POISON", "RAD", "GET_RAD", "GIVE_COUNTERS", "PLAYER_COUNTERS", "DESTROY", "SHUFFLE_INTO_LIBRARY", "GAIN_CONTROL"]

## While a sentence that comes with a prevention is read: "the damage prevented this way" is the event's amount.
static var inside: bool = false
## The text being read goes on about "the damage prevented this way", so its prevention is a SHIELD.
static var wanted: bool = false


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _st(spec: Dictionary) -> Array:
	return [{"kind": "STATIC", "static": spec, "costs": [], "targets": [], "effects": [], "restrictions": []}]


## "1 damage prevented this way", "the damage prevented this way": null for anything else.
static func amount(p: String) -> Variant:
	if inside and _m("^(?:the (?:amount of )?|1 )?damage prevented this way$", p) != null:
		return {"expr": "EVENT_AMOUNT"}
	return null


# --- Lines of a permanent ---------------------------------------------------------------------------------

static func line(text: String) -> Array:
	var s := text.strip_edges().trim_suffix(".")
	if not s.to_lower().contains("damage") or s.contains("\"") or s.contains(" this turn") or s.contains(" this combat"):
		return []
	var r := OracleIr.new()
	var spec := {"scope": "NONE"}
	var m := _m("^" + DMG + " (?:that would be dealt by (.+) )?can't be prevented$", s)
	if m != null:
		var by: Variant = _from(r, m.get_string(2), false)
		if by == null or m.get_string(1).to_lower() == "noncombat ":
			return []
		spec["unpreventable"] = {"from": by}
		if m.get_string(1) != "":
			spec["unpreventable"]["combat"] = true
		return _st(spec) if OracleIr.words_known(spec) else []
	m = _m("^as long as (.+?), (.+)$", s)
	if m != null:
		var cond := r._condition(m.get_string(1))
		if cond.is_empty():
			return []
		spec["condition"] = cond
		s = m.get_string(2)
	m = _m("^(?:during your turn, (.+)|(prevent .+) during your turn)$", s)
	if m != null and not spec.has("condition"):
		spec["condition"] = r._condition("it's your turn")
		s = m.get_string(1) + m.get_string(2)
	var rules := _rules(r, s, false)
	if rules.is_empty() or not r._targets.is_empty():
		return []
	spec["shield"] = rules[0] if rules.size() == 1 else rules
	return _st(spec) if OracleIr.words_known(spec) else []


# --- Sentences of a spell or ability ----------------------------------------------------------------------

static func sentence(r: OracleIr, text: String) -> bool:
	var s := text.strip_edges().trim_suffix(".")
	var low := s.to_lower()
	if inside or not low.contains("damage"):
		return false
	if _m("^(?:the|that) damage can't be prevented$", low) != null:
		for i in range(r._effects.size() - 1, -1, -1):
			var fx: Dictionary = r._effects[i]
			if str(fx["kind"]) in ["DEAL_DAMAGE", "DEAL_DAMAGE_EACH", "SPLIT_DAMAGE"]:
				(fx["params"] as Dictionary)["unpreventable"] = true
				return true
		return false
	if low.contains("prevented this way"):
		return _goes_on(r, s)
	if not (low.contains(" would ") and (low.contains("prevent") or low.contains("instead"))):
		return false
	var until := ""
	var m := _m("^until (end of turn|your next turn), (.+)$", s)
	if m != null:
		until = "TURN" if m.get_string(1).to_lower() == "end of turn" else "YOUR_NEXT_TURN"
		s = m.get_string(2)
	m = _m("^(.+) for as long as ~ remains on the battlefield$", s)
	if m != null:
		until = "WHILE_SELF"
		s = m.get_string(1)
	for said in [[" this turn", "TURN"], [" this combat", "COMBAT"]]:
		if until == "" and s.contains(said[0]):
			until = said[1]
			s = s.replace(said[0], "")
	if until == "" or s.contains(" this turn") or s.contains(" this combat"):
		return false
	var t0 := r._targets.size()
	var rules := _rules(r, s, true)
	if rules.is_empty():
		r._targets.resize(t0)
		return false
	for rule in rules:
		var p: Dictionary = rule
		if until != "TURN":
			p["until"] = until
		r._effects.append({"kind": "SHIELD", "params": p})
	return true


## "You gain life equal to the damage prevented this way.", "If damage is prevented this way, ~ deals that much damage to any target."
static func _goes_on(r: OracleIr, s: String) -> bool:
	if r._effects.is_empty() or str((r._effects[r._effects.size() - 1] as Dictionary)["kind"]) != "SHIELD":
		return false
	var p: Dictionary = (r._effects[r._effects.size() - 1] as Dictionary)["params"]
	var more: Variant = _follow(r, s, "", true)
	if more == null:
		return false
	p["then"] = (p.get("then", []) as Array) + [more]
	return true


# --- The rule ---------------------------------------------------------------------------------------------

## The shields a sentence (or a permanent's line, all its sentences) says, [] when it isn't understood. `now`: it's an effect.
static func _rules(r: OracleIr, s: String, now: bool) -> Array:
	var out := {}
	var from_words := ""
	var to_words := ""
	var tail := ""
	var where: Variant = null
	var m := _m("^(.+?), where X is ([^.]+)$", s)
	if m != null and not s.contains(". "):
		where = r._amount_phrase(m.get_string(2))
		if not (where is Dictionary):
			return []
		s = m.get_string(1)
	## "prevent (all | the next N) damage ..."
	var parts := s.split(". ", true, 1)
	m = _m("^prevent (all|the next (\\d+|x)) " + DMG + " (.+)$", parts[0])
	if m != null:
		if m.get_string(2) != "":
			out["n"] = _n(m.get_string(2), where)
			if out["n"] == null:
				return []
		_combat(out, m.get_string(3))
		var rest := m.get_string(4)
		var both := _m("^that would be dealt to and dealt by (.+)$", rest)
		if both != null:
			var side_to := _to(r, both.get_string(1), now)
			if side_to.is_empty() or parts.size() > 1:
				return []
			var side_by: Variant = side_to if side_to.has("target") or side_to.has("self") or side_to.has("host") else ({"q": side_to["object"]} if side_to.has("object") else null)
			if side_by == null:
				return []
			var a := out.duplicate(true)
			a.merge({"from": {}, "to": side_to})
			var b := out.duplicate(true)
			b.merge({"from": side_by, "to": {"player": "ANY", "object": {}}})
			return [a, b]
		var shape := _m("^that would be dealt(?: to (.+?))??(?: by (.+))?$", rest)
		if shape == null:
			shape = _m("^that would be dealt by ()(.+?)$", rest)
		var by_shape := _m("^that would be dealt by (.+?) to (.+)$", rest)
		var would := _m("^(?:that )?(.+?) would deal(?: to (.+))?$", rest)
		if would != null and not rest.contains("would be dealt"):
			from_words = would.get_string(1)
			to_words = would.get_string(2)
		elif by_shape != null:
			from_words = by_shape.get_string(1)
			to_words = by_shape.get_string(2)
		elif shape != null:
			to_words = shape.get_string(1)
			from_words = shape.get_string(2)
		else:
			return []
		if out.has("n") and now:
			var split := _m("^(any number of targets), divided as you choose$", to_words)
			if split != null:
				out["divide"] = true
				to_words = ""
			elif _m("^each ", to_words) != null:
				out["each"] = true
				to_words = "" if to_words.to_lower() == "each creature and each player" else "a " + to_words.substr(5)
				if to_words == "":
					to_words = "a creature or a player"
		elif out.has("n"):
			return []
		return _done(r, out, from_words, to_words, "", parts[1] if parts.size() > 1 else "", now)
	## "All damage that would be dealt to you is dealt to ~ instead."
	m = _m("^(all|the next (\\d+|x)) " + DMG + " that (?:would be dealt(?: to (.+?))?(?: by (.+?))?|(.+?) would deal(?: to (.+?))?) (?:is|are) dealt to (.+?) instead$", parts[0])
	if m != null and parts.size() == 1:
		if m.get_string(2) != "":
			out["n"] = _n(m.get_string(2), where)
			if out["n"] == null or not now:
				return []
		_combat(out, m.get_string(3))
		return _done(r, out, m.get_string(5) + m.get_string(6), m.get_string(4) + m.get_string(7), "that damage is dealt to %s instead" % m.get_string(8), "", now)
	## "The next time a source of your choice would deal damage to you, prevent that damage."
	m = _m("^the next time (?:(.+?) would deal " + DMG + "(?: to (.+?))?|" + DMG + " would be dealt to (.+?)), (.+)$", parts[0])
	if m != null:
		if not now:
			return []
		out["once"] = true
		_combat(out, m.get_string(2) + m.get_string(4))
		return _done(r, out, m.get_string(1), m.get_string(3) + m.get_string(5), _with_x(m.get_string(6), where), parts[1] if parts.size() > 1 else "", now)
	## "If a source would deal damage to you, prevent 1 of that damage."
	m = _m("^if (.+?) would deal (?:(\\d+) or (less|more) )?" + DMG + "(?: to (.+?))?(?: while (.+?))?, (.+)$", parts[0])
	if m != null:
		if m.get_string(2) != "":
			out["at_most" if m.get_string(3).to_lower() == "less" else "at_least"] = int(m.get_string(2))
		_combat(out, m.get_string(4))
		if not _while(r, out, m.get_string(6)):
			return []
		return _done(r, out, m.get_string(1), m.get_string(5), _with_x(m.get_string(7), where), parts[1] if parts.size() > 1 else "", now)
	m = _m("^if " + DMG + " would be dealt to (.+?)(?: while (.+?))?, (.+)$", parts[0])
	if m != null:
		_combat(out, m.get_string(1))
		if not _while(r, out, m.get_string(3)):
			return []
		return _done(r, out, "", m.get_string(2), _with_x(m.get_string(4), where), parts[1] if parts.size() > 1 else "", now)
	m = _m("^if (.+?) would be dealt " + DMG + "(?: by (.+?))?(?: while (.+?))?, (.+)$", parts[0])
	if m != null:
		_combat(out, m.get_string(2))
		if not _while(r, out, m.get_string(4)):
			return []
		return _done(r, out, m.get_string(3), m.get_string(1), _with_x(m.get_string(5), where), parts[1] if parts.size() > 1 else "", now)
	return []


static func _with_x(tail: String, where: Variant) -> String:
	_x = where
	return tail


static var _x: Variant = null


static func _n(word: String, where: Variant) -> Variant:
	if word.is_valid_int():
		return int(word)
	return where if where != null else {"expr": "X"}


static func _combat(out: Dictionary, word: String) -> void:
	if word != "":
		out["combat"] = word.to_lower().strip_edges() == "combat"


static func _while(r: OracleIr, out: Dictionary, words: String) -> bool:
	if words == "":
		return true
	var cond := r._condition(RegEx.create_from_string("(?i)^it ").sub(words, "~ "))
	out["cond"] = cond
	return not cond.is_empty()


## Both sides, what happens instead, and what comes with it.
static func _done(r: OracleIr, out: Dictionary, from_words: String, to_words: String, tail: String, rest: String, now: bool) -> Array:
	var from: Variant = _from(r, from_words, now)
	if from == null:
		return []
	out["from"] = from
	out["to"] = _to(r, to_words, now)
	if (out["to"] as Dictionary).is_empty():
		return []
	var header := _header(from_words, to_words, bool(out.get("combat", false)))
	var then: Array = []
	if tail != "" and not _tail(r, out, tail, then, header, now):
		return []
	if rest != "":
		for one in OracleIr.split_sentences(rest):
			var got: Variant = _follow(r, str(one), header, now)
			if got == null:
				return []
			then.append(got)
	if not then.is_empty():
		out["then"] = then
	return [out]


static func _tail(r: OracleIr, out: Dictionary, tail: String, then: Array, header: String, now: bool) -> bool:
	var m := _m("^prevent (?:(that damage|half (?:of )?that damage, rounded (up|down)|all but (\\d+) of that damage|(\\d+|x) of that damage)|(\\d+) damage that spell would deal to that permanent or player)(?:,? and (.+)|, (.+))?$", tail)
	if m != null:
		if m.get_string(2) != "":
			out["n"] = {"half": m.get_string(2).to_lower()}
		elif m.get_string(3) != "":
			out["n"] = {"but": int(m.get_string(3))}
		elif m.get_string(4) + m.get_string(5) != "":
			var w := m.get_string(4) + m.get_string(5)
			if w.to_lower() == "x" and _x == null and not now:
				return false
			out["n"] = _n(w, _x)
		var more := m.get_string(6) + m.get_string(7)
		if more == "":
			return true
		## ("prevent that damage, remove that many +1/+1 counters from ~, and create that many ...": one after another)
		var pieces: Array = [more]
		if m.get_string(7) != "":
			pieces = Array(more.replace(", then ", ", and ").split(", and "))
			if pieces.size() != 2:
				return false
		for one in pieces:
			var got: Variant = _follow(r, str(one), header, now)
			if got == null:
				return false
			then.append(got)
		return true
	m = _m("^(?:that damage is dealt to (.+)|(?:it|that source|that creature|that spell) deals that damage to (.+)) instead$", tail)
	if m != null:
		var home := _home(r, m.get_string(1) + m.get_string(2), now, bool((out["to"] as Dictionary).get("host", false)))
		out["move"] = home
		return not home.is_empty()
	m = _m("^(?:instead (.+)|(.+) instead)$", tail)
	if m == null or _m("\\bdeals?\\b", tail) != null:
		return false
	out["instead"] = true
	var parts := Array((m.get_string(1) + m.get_string(2)).split(" and that player "))
	for i in parts.size():
		var did: Variant = _follow(r, ("that player " if i > 0 else "") + str(parts[i]), header, now)
		if did == null:
			return false
		then.append(did)
	return true


## Who is dealt it instead (Shields._new_home).
static func _home(r: OracleIr, words: String, now: bool, about_host: bool) -> Dictionary:
	var p := words.to_lower()
	## ("All damage that would be dealt to enchanted creature is dealt to its controller instead.")
	if p == "its controller" and about_host:
		return {"host": true, "host_controller": true}
	if p in ["that source's controller", "that spell's controller", "its controller"]:
		return {"source": true}
	if p == "its owner":
		return {"owner": true}
	if p == "itself":
		return {"dealer": true}
	if p in ["the chosen creature", "that creature", "the chosen permanent"] and now and not r._targets.is_empty():
		return {"target": r._targets.size() - 1}
	var side := _to(r, words, now)
	return side if side.has("self") or side.has("host") or side.has("target") or str(side.get("player", "")) == "YOU" else {}


# --- Sides ------------------------------------------------------------------------------------------------

static func _split(p: String) -> PackedStringArray:
	return RegEx.create_from_string("(?i),? and/or |, and |, or | and | or |, ").sub(p, "|", true).split("|", false)


## Parts of a list whose "you control" stands only at the end would lose it.
static func _own_words(parts: PackedStringArray) -> bool:
	var last := parts[parts.size() - 1].to_lower()
	for tail in [" you control", " your opponents control", " an opponent controls", " you don't control"]:
		if last.ends_with(tail):
			for i in parts.size() - 1:
				if not parts[i].to_lower().ends_with(tail) and not parts[i].to_lower() in ["you", "~", "enchanted creature", "equipped creature"]:
					return false
	return true


static func _to(r: OracleIr, words: String, now: bool) -> Dictionary:
	var p := words.strip_edges()
	var t0 := r._targets.size()
	var one := _to_one(r, p, now)
	if not one.is_empty() and OracleIr.words_known(one):
		return one
	r._targets.resize(t0)
	var parts := _split(p)
	if parts.size() < 2 or p.to_lower().contains("target") or not _own_words(parts):
		return {}
	var sides: Array = []
	for part in parts:
		var side := _to_one(r, str(part), now)
		if side.is_empty() or not OracleIr.words_known(side):
			return {}
		sides.append(side)
	return {"any_of": sides}


static func _to_one(r: OracleIr, p: String, now: bool) -> Dictionary:
	var low := p.to_lower()
	if low in ["players", "each player", "one or more players"]:
		return {"player": "ANY"}
	if low in ["opponents", "your opponents"]:
		return {"player": "OPPONENT"}
	if now:
		if low == "any target" or _m("^(?:another |up to one (?:other )?)?target ", low) != null:
			var slot := r._target(p)
			return {"target": slot} if slot >= 0 else {}
		if low in ["it", "him", "her", "that creature", "that permanent", "that land", "that permanent or player", "the creature"]:
			return _said(r)
	if _m("^(?:~|you|enchanted creature|equipped creature|enchanted player|an? .+|another .+|)$", low) != null:
		var side := r._damage_to(low.trim_prefix("another ") if not low.begins_with("another ") else "a " + low.trim_prefix("another "))
		if low.begins_with("another ") and not side.is_empty():
			side["other"] = true
		return side
	if low.begins_with("other "):
		var rest := _to_one(r, p.substr(6), now)
		if rest.has("object"):
			rest["other"] = true
			return rest
		return {}
	var q := r._event_subject(low, false)
	if q.is_empty():
		q = r._general_query("target " + low.replace("creatures", "creature").replace(" them", " it")) if low.begins_with("creatures with ") else {}
	return {"object": q} if not q.is_empty() else {}


static func _said(r: OracleIr) -> Dictionary:
	var it := r._it_ref()
	if it.has("target") or it.has("self"):
		return {"target": int(it["target"])} if it.has("target") else {"self": true}
	return {"it": true} if it.has("trigger_object") else {}


## What deals it. Null when it isn't understood.
static func _from(r: OracleIr, words: String, now: bool) -> Variant:
	var p := words.strip_edges()
	if p == "":
		return {}
	var t0 := r._targets.size()
	var one: Variant = _from_one(r, p, now)
	if one is Dictionary and OracleIr.words_known(one):
		return one
	r._targets.resize(t0)
	## "black and/or red sources", "artifact or creature spells"
	var two := _m("^([a-z]+) (?:and/or|and|or) ([a-z]+) (sources|creatures)$", p)
	var parts := PackedStringArray(["%s %s" % [two.get_string(1), two.get_string(3)], "%s %s" % [two.get_string(2), two.get_string(3)]]) if two != null else _split(p)
	if parts.size() < 2 or p.to_lower().contains("target") or not _own_words(parts):
		return null
	var sides: Array = []
	for part in parts:
		var side: Variant = _from_one(r, str(part), now)
		if not (side is Dictionary) or not OracleIr.words_known(side):
			return null
		sides.append(side)
	return {"any": sides}


static func _from_one(r: OracleIr, p: String, now: bool) -> Variant:
	var low := p.to_lower()
	if low in ["spells", "a spell"]:
		return {"spell": true}
	if low in ["instant and sorcery spells", "an instant or sorcery spell"]:
		return {"spell": true, "q": {"type_any": ["instant", "sorcery"]}}
	if low == "an instant or sorcery spell of the chosen color":
		return {"spell": true, "q": {"type_any": ["instant", "sorcery"], "color": "$chosen"}}
	if low == "an instant or sorcery source":
		return {"q": {"type_any": ["instant", "sorcery"]}}
	if now:
		var m := _m("^an? (?:(.+?) )?(source|creature) of your choice(?: (with .+))?$", p)
		if m != null:
			var what := "a %s%s%s" % [m.get_string(1) + (" " if m.get_string(1) != "" else ""), m.get_string(2), " " + m.get_string(3) if m.get_string(3) != "" else ""]
			var side: Variant = r._damage_from(what)
			if not (side is Dictionary) or not ((side as Dictionary).keys().all(func(k: Variant) -> bool: return str(k) == "q")):
				return null
			return (side as Dictionary).merged({"pick": true})
		if low == "a source you control":
			return r._damage_from(low)
		if low == "sources of the color of your choice":
			return {"color_pick": true}
		m = _m("^creatures other than (target creature.*)$", p)
		if m != null:
			var but := r._target(m.get_string(1))
			return {"target": but, "not": true} if but >= 0 else null
		m = _m("^target (.*spell)$", p)
		if m != null:
			var at := StackWords.slot(r, p)
			return {"target": at} if at >= 0 else null
		if low.begins_with("target ") or low.begins_with("another target ") or low.begins_with("up to one target "):
			var slot := r._target(p)
			return {"target": slot} if slot >= 0 else null
		if low in ["it", "that creature", "that source", "that permanent", "the creature"]:
			var ref := _said(r)
			return ref if not ref.is_empty() else null
	if _m("^(?:~|enchanted creature|equipped creature|an? .+|any .+|another .+)$", low) != null:
		return r._damage_from(p)
	if low.begins_with("other "):
		var rest: Variant = _from_one(r, p.substr(6), now)
		if rest is Dictionary and (rest as Dictionary).has("q"):
			(rest as Dictionary)["other"] = true
			return rest
		return null
	## "non-Human sources", "colorless sources"
	var kind := _m("^((?:non-?)?[a-z]+) sources$", p)
	if kind != null:
		return r._damage_from("a %s source" % kind.get_string(1))
	var q := r._source_group(p)
	if q.is_empty() and low.begins_with("creatures with "):
		q = r._general_query("target " + low.replace("creatures", "creature").replace(" them", " it"))
	return {"q": q} if not q.is_empty() else null


# --- What comes with it -----------------------------------------------------------------------------------

## The event a permanent's shield is about, in the words of a trigger: so "that many", "that creature" and "that source's controller" read alike.
static func _header(from_words: String, to_words: String, combat: bool) -> String:
	var to := to_words.to_lower()
	var kind := "combat damage" if combat else "damage"
	if to == "~":
		return "Whenever ~ is dealt damage"
	if to == "you":
		return "Whenever you're dealt damage"
	if to in ["equipped creature", "enchanted creature"]:
		return "Whenever %s is dealt damage" % to
	if from_words == "~":
		return "Whenever ~ deals %s to %s" % [kind, to_words]
	if _m("^(?:a player|an opponent)$", to) != null:
		return "Whenever a source deals damage to %s" % to
	if _m("^(?:an?|another) (?:[a-z]+ )*creature\\b", to) != null and not to.contains(" or "):
		return "Whenever a creature is dealt damage"
	return ""


## "You gain life equal to the damage prevented this way" and the like, said as "that much" and "that many".
static func _plainly(text: String) -> String:
	var s := text.replace("The source's controller", "that source's controller").replace("the source's controller", "that source's controller")
	var m := _m("^you gain life equal to the (?:amount of )?damage prevented this way$", s)
	if m != null:
		return "you gain that much life"
	m = _m("^(?:for each 1 damage prevented this way, )?put an? (\\S+) counter on (.+?)(?: for each 1 damage prevented this way)?$", s)
	if m != null and s.to_lower().contains("prevented this way"):
		return "put that many %s counters on %s" % [m.get_string(1), m.get_string(2)]
	m = _m("^(.*?draws?|exile) cards (from the top of your library )?equal to the damage prevented this way$", s)
	if m != null:
		return ("%s that many cards %s" % [m.get_string(1), m.get_string(2)]).strip_edges()
	return s


## One sentence that comes with it, as {effects, from, sure, ability}. Null when it isn't understood.
static func _follow(r: OracleIr, text: String, header: String, now: bool) -> Variant:
	var s := text.strip_edges().trim_suffix(".")
	var out := {}
	var m := _m("^(if|when|whenever) (?:one or more )?damage(?: from (.+?))? is prevented this way(?: this turn)?, (.+)$", s)
	var when := false
	if m != null:
		if m.get_string(2) != "":
			var by: Variant = _from(r, m.get_string(2), false)
			if by == null:
				return null
			out["from"] = by
		when = m.get_string(1).to_lower() != "if"
		s = m.get_string(3)
	s = _plainly(s)
	var each := _m("^for each 1 damage prevented this way, (.+)$", s)
	if each != null:
		s = each.get_string(1) + " for each 1 damage prevented this way"
	## "mill twice that many cards", "remove that many +1/+1 counters from ~"
	var times := 1
	if s.to_lower().contains("twice that many "):
		times = 2
		s = s.replace("twice that many ", "that many ")
	var gone := _m("^remove that many (\\S+) counters from (~|it)$", s)
	if gone != null:
		s = "remove a %s counter from %s" % [gone.get_string(1), gone.get_string(2)]
	var had := inside
	inside = true
	## "If damage would be dealt to ~, sacrifice that many permanents instead."
	var effects: Array = [{"kind": "SACRIFICE", "params": {"n": {"expr": "EVENT_AMOUNT"}, "query": {"permanent": true}, "who": "CONTROLLER"}}] if s.to_lower() == "sacrifice that many permanents" \
		else _read(r, s, header, now, out, when)
	inside = had
	if effects.is_empty() and not out.has("ability"):
		return null
	if out.has("ability"):
		return out
	if gone != null:
		if effects.size() != 1 or not str((effects[0] as Dictionary)["kind"]) in ["REMOVE_COUNTERS", "TAKE_COUNTERS"]:
			return null
		(effects[0]["params"] as Dictionary)["n"] = {"expr": "EVENT_AMOUNT"}
	if times > 1:
		if effects.size() != 1 or not ((effects[0]["params"] as Dictionary).get("n") is Dictionary):
			return null
		(effects[0]["params"] as Dictionary)["n"] = {"expr": "EVENT_AMOUNT", "mult": times}
	out["effects"] = effects
	## (something that has nothing to do with how much was prevented happens anyway, CR 615.12)
	if m == null and not JSON.stringify(effects).contains("EVENT_AMOUNT"):
		out["sure"] = true
	return out


static func _read(r: OracleIr, s: String, header: String, now: bool, out: Dictionary, when: bool) -> Array:
	var made: Array = []
	if now:
		var e0 := r._effects.size()
		var t0 := r._targets.size()
		var was := r._amount_event
		r._amount_event = true
		var ok := r._clause(s)
		r._amount_event = was
		made = r._effects.slice(e0)
		r._effects.resize(e0)
		## (a spell's own ability that triggers later has no source to come from any more)
		if not ok or (when and (r._is_spell and r._targets.size() > t0)):
			r._targets.resize(t0)
			return []
	else:
		if header == "":
			return []
		var d := CardDefinition.new()
		d.name = "~"
		d.type_line = "Artifact Creature"
		d.oracle_text = "%s, %s." % [header, s]
		var got: Array = OracleIr.new()._read_line(d, d.oracle_text)
		if got.size() != 1 or str((got[0] as Dictionary).get("kind", "")) != "TRIGGERED" or OracleIr.has_note(got) or ((got[0] as Dictionary).get("trigger", {}) as Dictionary).has("condition"):
			return []
		var ab: Dictionary = got[0]
		if when:
			ab["trigger"] = {"on": "REFLEXIVE"}
			ab["text"] = "When damage is prevented this way, %s." % s
			out["ability"] = ab
			return []
		if not (ab.get("targets", []) as Array).is_empty():
			return []
		made = ab.get("effects", [])
	return made if _all_plain(made) else []


static func _all_plain(effects: Array) -> bool:
	for fx in effects:
		var p: Dictionary = (fx as Dictionary).get("params", {})
		if str((fx as Dictionary).get("kind", "")) == "AS_PLAYERS" and not p.has("may") and not p.has("pay") and not p.has("then") and _all_plain(p.get("do", [])):
			continue
		if not str((fx as Dictionary).get("kind", "")) in PLAIN_KINDS:
			return false
	return true
