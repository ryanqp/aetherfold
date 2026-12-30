class_name KeywordLines
extends RefCounted

## Reads the keyword lines of a card ("Flashback {2}{U}", "Kicker {1}{R}", "Ward {2}", "Cycling {2}") into
## a dictionary the engine looks at when casting, activating from hand, and in combat.
##
## Keys (all lower case): kicker [cost,...], multikicker cost, flashback cost, escape {cost, n}, retrace true,
## madness / miracle / dash / prowl / emerge / morph / megamorph / disguise / ninjutsu cost, suspend {n, cost},
## cycling {cost, type} (type "" is plain cycling, "land", "basic land", "plains", ... for typecycling),
## convoke / delve / extort / flanking / banding / enlist / rebound / phasing true, bloodthirst n,
## echo cost, vanishing n, fading n, cumulative_upkeep {cost, life}, ward {cost, life}, crew n, bushido n, rampage n,
## encore / eternalize / embalm / escalate cost, impending {n, cost}, gift ("card", "treasure", ...),
## demonstrate / improvise / read_ahead true, enchant (what an Aura can enchant: "creature", "creature or vehicle", ...),
## affinity [query, ...], hexproof_from [quality, ...].
## A cost that isn't only mana ("Buyback—Sacrifice a land", "Flashback—{1}{U}, Pay 3 life") leaves the key's mana text empty and is
## described in paid[key]: {parts (CastCosts), text}.

const CastCosts = preload("res://engine/costs/cast_costs.gd")
const MANA := "((?:\\{[0-9wubrgcxp/]+\\})+)"


static func parse(def: CardDefinition) -> Dictionary:
	var out := {}
	if def == null:
		return out
	for raw in OracleIr.normalize(def).split("\n"):
		var line := OracleIr.strip_ability_word(str(raw).strip_edges())
		var low := line.to_lower().trim_suffix(".").strip_edges()
		if low == "" or low.contains(": "):
			continue
		if _one(low, out):
			continue
		for part in low.split(", "):
			_one(str(part).strip_edges(), out)
	var bands := read_bands(OracleIr.normalize(def))
	if not bands.is_empty():
		_creature_band(def, bands)
		out["bands"] = bands
	return out


## A Spacecraft with a power and toughness is an artifact creature from one of its bands on (CR 721.2b): the one its reminder text names ("It's
## an artifact creature at 9+"), else the last.
static func _creature_band(def: CardDefinition, bands: Array) -> void:
	if not def.power.is_valid_int() or not def.toughness.is_valid_int() or bands.any(func(b: Dictionary) -> bool: return str(b["counter"]) != "charge" or int(b["power"]) >= 0):
		return
	var said := RegEx.create_from_string("artifact creature at (\\d+)\\+").search(def.oracle_text)
	var it: Dictionary = bands[-1]
	for b in bands:
		if said != null and int((b as Dictionary)["min"]) == int(said.get_string(1)):
			it = b
	it["power"] = int(def.power)
	it["toughness"] = int(def.toughness)


## Level up (CR 711) and station (CR 721) bands: "LEVEL 2-6" / "STATION 8+" then the band's P/T and abilities.
## Each band: {counter: "level"|"charge", min, max (-1 = no top), power, toughness (-1 = none), keywords, lines}.
static func read_bands(text: String) -> Array:
	var out: Array = []
	var cur: Dictionary = {}
	var re_head := RegEx.create_from_string("^(LEVEL|STATION) (\\d+)(?:-(\\d+)|(\\+))$")
	var re_pt := RegEx.create_from_string("^(\\d+)/(\\d+)$")
	for raw in text.split("\n"):
		var line := str(raw).strip_edges()
		var m := re_head.search(line)
		if m != null:
			cur = {"counter": "level" if m.get_string(1) == "LEVEL" else "charge", "min": int(m.get_string(2)),
				"max": int(m.get_string(3)) if m.get_string(3) != "" else -1, "power": -1, "toughness": -1,
				"keywords": [], "lines": []}
			out.append(cur)
			continue
		if cur.is_empty() or line == "":
			continue
		var pt := re_pt.search(line)
		if pt != null:
			cur["power"] = int(pt.get_string(1))
			cur["toughness"] = int(pt.get_string(2))
			continue
		var words: Array = []
		for part in line.trim_suffix(".").split(", "):
			var w := str(part).strip_edges()
			if KeywordDb.lookup(w.to_lower()).is_empty():
				words = []
				break
			words.append(w.capitalize() if not w.contains(" ") else w.substr(0, 1).to_upper() + w.substr(1).to_lower())
		if not words.is_empty():
			(cur["keywords"] as Array).append_array(words)
		else:
			(cur["lines"] as Array).append(line)
	return out


## The band a permanent is in now (its level or charge counters), or {}. Every station band it has reached counts (CR 721.2a).
static func band_for(def: CardDefinition, counters: Dictionary) -> Dictionary:
	if def == null:
		return {}
	var bands: Array = def.kw().get("bands", [])
	var out: Dictionary = {}
	for b in bands:
		var bd: Dictionary = b
		var n := int(counters.get(str(bd.counter), 0))
		if n < int(bd.min) or (int(bd.max) >= 0 and n > int(bd.max)):
			continue
		if out.is_empty():
			out = bd
			continue
		out = out.duplicate()
		out["keywords"] = (out["keywords"] as Array) + (bd["keywords"] as Array)
		out["lines"] = (out["lines"] as Array) + (bd["lines"] as Array)
		if int(bd["power"]) >= 0:
			out["power"] = bd["power"]
			out["toughness"] = bd["toughness"]
	return out


## True when the text is a keyword line this reader knows (used to skip it when reading spell effects).
static func is_keyword_line(text: String) -> bool:
	var probe := {}
	return _one(text.to_lower().trim_suffix(".").strip_edges(), probe)


## Keywords followed by a mana cost: "Buyback {3}", "Unearth {B}" ... (key -> cost text).
const COSTED := ["buyback", "entwine", "overload", "replicate", "surge", "spectacle", "bestow", "evoke", "blitz",
	"unearth", "scavenge", "foretell", "disturb", "plot", "warp", "sneak", "mayhem", "freerunning", "offspring",
	"squad", "cleave", "web-slinging", "harmonize", "mutate", "transmute", "fortify", "outlast", "level up",
	"reconfigure", "sticker kicker", "more than meets the eye", "aura swap", "transfigure", "recover", "encore", "eternalize", "embalm",
	"escalate"]
## Keywords followed by a number: "Modular 2", "Saddle 3" ... (key -> n).
const NUMBERED := ["tribute", "amplify", "devour", "modular", "graft", "soulshift", "poisonous", "frenzy", "afflict",
	"absorb", "backup", "mobilize", "firebending", "casualty", "teamwork", "dredge", "ripple", "saddle", "toxic"]
## Keywords whose cost can be something else than mana.
const PAID := "eternalize|buyback|kicker|entwine|escalate|replicate|squad|flashback|evoke|freerunning|madness|morph|megamorph|cycling|unearth|warp|blitz|bestow"
## Keywords that are just a word.
const FLAGS := ["convoke", "delve", "extort", "flanking", "banding", "enlist", "rebound", "phasing", "demonstrate",
	"improvise", "split second", "storm", "gravestorm", "epic", "conspire", "cipher", "haunt", "unleash", "wither",
	"living metal", "decayed", "exploit", "melee", "mentor", "training", "ingest", "provoke", "undaunted", "soulbond",
	"fuse", "daybound", "nightbound", "compleated", "bargain", "ravenous", "jump-start", "sunburst", "umbra armor",
	"totem armor", "increment", "storied", "paradigm", "station", "start your engines!", "for mirrodin!", "job select",
	"assist", "spree", "tiered", "mayhem", "space sculptor"]


static func _one(low: String, out: Dictionary) -> bool:
	var m: RegExMatch
	for key0 in COSTED:
		m = _m("^" + key0 + "[ —-]+" + MANA + "$", low)
		if m != null:
			out[key0.replace(" ", "_").replace("-", "_")] = _cost(m.get_string(1))
			return true
	for key1 in NUMBERED:
		m = _m("^" + key1 + " (\\d+)$", low)
		if m != null:
			out[key1] = int(m.get_string(1))
			return true
	for key2 in FLAGS:
		if low == key2:
			out[key2.replace(" ", "_").replace("-", "_").replace("!", "")] = true
			return true
	## Awaken N—{cost} (CR 702.113), reinforce N—{cost} (CR 702.77). "Reinforce X—{X}{G}{G}": n is "X", named as it's paid.
	m = _m("^(awaken|reinforce) (\\d+|x)[ —-]+" + MANA + "$", low)
	if m != null and (m.get_string(2) == "x") == m.get_string(3).contains("{x}") and not (m.get_string(1) == "awaken" and m.get_string(2) == "x"):
		out[m.get_string(1)] = {"n": "X" if m.get_string(2) == "x" else int(m.get_string(2)), "cost": _cost(m.get_string(3))}
		return true
	## Affinity for artifacts / Equipment / snow lands (CR 702.41): each line counts its own permanents.
	m = _m("^affinity for (.+)$", low)
	if m != null:
		var aq: Variant = CastCosts._noun(m.get_string(1))
		if not (aq is Dictionary) or (aq as Dictionary).is_empty():
			return false
		out["affinity"] = (out.get("affinity", []) as Array) + [aq]
		return true
	## Hexproof from black / from artifacts and enchantments / from monocolored (CR 702.11d).
	if low.begins_with("hexproof from "):
		var hq := KeywordDb.qualities(low)
		if hq.is_empty():
			return false
		out["hexproof_from"] = (out.get("hexproof_from", []) as Array) + hq
		return true
	## "Buyback—Sacrifice a land", "Flashback—{1}{U}, Pay 3 life", "Evoke—Exile a blue card from your hand" ...
	m = _m("^(" + PAID + ")[ ]?—[ ]?(.+)$", low)
	if m != null and _m("^" + MANA + "$", m.get_string(2)) == null:
		## ("Remove X loyalty counters ... If you cast this spell this way, X can't be 0.")
		var pp := CastCosts.read_paid(RegEx.create_from_string("remove x (\\w+ counters from among planeswalkers you control)\\. if you cast (?:~|this spell) this way, x can't be 0\\.?$") \
			.sub(m.get_string(2), "remove x (not 0) $1"))
		if pp.is_empty():
			return false
		var pkey := m.get_string(1)
		match pkey:
			"kicker":
				out["kicker"] = [""]
			"cycling":
				out["cycling"] = {"cost": "", "type": ""}
			_:
				out[pkey] = ""
		var paid: Dictionary = out.get("paid", {})
		paid[pkey] = {"parts": pp, "text": m.get_string(2)}
		out["paid"] = paid
		return true
	## Emerge from artifact {cost} (CR 702.119b): an artifact is sacrificed instead of a creature.
	m = _m("^emerge from (artifact|enchantment|land) " + MANA + "$", low)
	if m != null:
		out["emerge"] = _cost(m.get_string(2))
		out["emerge_from"] = m.get_string(1)
		return true
	## Suspend X—{X}{W}{W}. X can't be 0. (CR 702.62)
	m = _m("^suspend x[ —-]+" + MANA + "\\. x can't be 0$", low)
	if m != null and m.get_string(1).contains("{x}"):
		out["suspend"] = {"n": "X", "cost": _cost(m.get_string(1))}
		return true
	m = _m("^crew (\\d+)\\. activate only once each turn$", low)
	if m != null:
		out["crew"] = int(m.get_string(1))
		out["crew_once"] = true
		return true
	## Prototype {cost} — P/T (CR 702.160).
	m = _m("^prototype " + MANA + " [—-] (\\d+)/(\\d+)$", low)
	if m != null:
		out["prototype"] = {"cost": _cost(m.get_string(1)), "p": m.get_string(2), "t": m.get_string(3)}
		return true
	## Splice onto Arcane {cost} (CR 702.47) / Splice onto Arcane—Exile four cards from your graveyard.
	m = _m("^splice onto ([a-z ]+?) " + MANA + "$", low)
	if m != null:
		out["splice"] = {"onto": m.get_string(1), "cost": _cost(m.get_string(2))}
		return true
	m = _m("^splice onto ([a-z ]+?)[ ]?—[ ]?(.+)$", low)
	if m != null:
		var sp := CastCosts.read_paid(m.get_string(2))
		if sp.is_empty():
			return false
		out["splice"] = {"onto": m.get_string(1), "cost": ""}
		var spaid: Dictionary = out.get("paid", {})
		spaid["splice"] = {"parts": sp, "text": m.get_string(2)}
		out["paid"] = spaid
		return true

	## Champion a creature / a Faerie (CR 702.72).
	m = _m("^champion an? ([a-z]+(?: or [a-z]+)?)$", low)
	if m != null:
		out["champion"] = m.get_string(1)
		return true
	## "Goblin offering" (CR 702.48).
	m = _m("^([a-z]+) offering$", low)
	if m != null:
		out["offering"] = m.get_string(1)
		return true
	## Landwalk (CR 702.14): islandwalk, nonbasic landwalk, legendary landwalk, snow swampwalk ...
	m = _m("^((?:nonbasic |legendary |snow |desert |artifact )?(?:plains|island|swamp|mountain|forest|land|desert|cave|gate|lair|locus|mine|planet|power-plant|sphere|tower|town|urza's))walk$", low)
	if m != null:
		var lw: Array = out.get("landwalk", [])
		lw.append(m.get_string(1))
		out["landwalk"] = lw
		return true
	## "As an additional cost to cast this spell, [you may] waterbend {N}." (CR 701.67): artifacts and creatures you
	## control can be tapped to pay up to N of the generic mana in it.
	m = _m("^as an additional cost to cast (?:this spell|~), (you may )?waterbend \\{(\\d+)\\}$", low)
	if m != null:
		out["waterbend_cost"] = {"n": int(m.get_string(2)), "optional": m.get_string(1) != ""}
		return true
	if _m("^as an additional cost to cast (?:this spell|~), waterbend \\{x\\}$", low) != null:
		out["waterbend_cost"] = {"n": "X", "optional": false}
		return true
	## "Collect evidence N" as an optional additional cost (CR 701.59c).
	m = _m("^as an additional cost to cast (?:this spell|~), you may collect evidence (\\d+)(?:\\. (?:this spell|~) costs " + MANA + " less to cast if evidence was collected)?$", low)
	if m != null:
		out["collect_evidence"] = int(m.get_string(1))
		if m.get_string(2) != "":
			out["evidence_less"] = _cost(m.get_string(2))
		return true
	## "Strive — This spell costs {1}{U} more to cast for each target beyond the first." (RulesEngine.strive_extra)
	m = _m("^(?:strive — )?(?:this spell|~) costs " + MANA + " more to cast for each target beyond the first$", low)
	if m != null:
		out["strive"] = _cost(m.get_string(1))
		return true
	## Every other "As an additional cost to cast this spell, ..." (CR 118.8): CastCosts.
	if low.begins_with("as an additional cost to cast "):
		var spec := CastCosts.read(low)
		if spec.is_empty():
			return false
		out["add_cost"] = spec
		return true
	## Sephara: "You may pay {W} and tap four untapped creatures you control with flying rather than pay ~'s mana cost."
	m = _m("^you may pay " + MANA + " and tap (two|three|four|five|\\d+) untapped creatures you control with ([a-z]+) rather than pay (?:~'s|this spell's) mana cost$", low)
	if m != null:
		out["alt_tap"] = {"cost": _cost(m.get_string(1)), "n": OracleIr._num(m.get_string(2)), "keyword": m.get_string(3)}
		return true
	## Force of Will / Force of Negation / Unmask: "[If it's not your turn, ]you may [pay 1 life and ]exile a blue card from your hand
	## rather than pay this spell's mana cost." (an alternative cost, CR 118.9)
	m = _m("^(if it's not your turn, )?you may (?:pay (\\d+) life and )?exile an? (white|blue|black|red|green) card from your hand rather than pay (?:~'s|this spell's) mana cost$", low)
	if m != null:
		out["alt_pitch"] = {"color": {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}[m.get_string(3)],
			"life": int(m.get_string(2)) if m.get_string(2) != "" else 0, "not_your_turn": m.get_string(1) != ""}
		return true
	## Flawless Maneuver / Fierce Guardianship: "If you control a commander, you may cast ~ without paying its mana cost."
	if _m("^if you control a commander, you may cast (?:this spell|~) without paying its mana cost$", low) != null:
		out["free_commander"] = true
		return true
	## Any other alternative cost (CR 118.9): "[If <condition>,] you may <costs> rather than pay ~'s mana cost [if <condition>]."
	var alt := CastCosts.read_alternative(low.trim_suffix(". spend only mana produced by treasures to cast it this way"))
	if not alt.is_empty():
		if low.ends_with("spend only mana produced by treasures to cast it this way"):
			alt["only_from"] = ["treasure"]
		out["alt_cost"] = (out.get("alt_cost", []) as Array) + [alt]
		return true
	## Dash, prowl ... handled below; "Companion — <condition>" is deck building only.
	if low.begins_with("companion —") or low.begins_with("companion -"):
		out["companion"] = true
		return true
	if low.begins_with("hidden agenda") or low == "double agenda":
		out["hidden_agenda"] = true
		return true
	if low == "kicker {x}. x can't be 0":
		out["kicker"] = ["{X}"]
		out["kicker_x_least"] = 1
		return true
	m = _m("^kicker " + MANA + "(?: and/or " + MANA + ")?$", low)
	if m != null:
		var list: Array = [_cost(m.get_string(1))]
		if m.get_string(2) != "":
			list.append(_cost(m.get_string(2)))
		out["kicker"] = list
		return true
	## Graveyard and casting keywords from the precons (CR 702.141, 702.129, 702.128, 702.120).
	for key3 in ["encore", "eternalize", "embalm", "escalate"]:
		m = _m("^" + key3 + "[ —-]+" + MANA + "$", low)
		if m != null:
			out[key3] = _cost(m.get_string(1))
			return true
	## Impending N—{cost} (CR 702.176).
	m = _m("^impending (\\d+)[ —-]+" + MANA + "$", low)
	if m != null:
		out["impending"] = {"n": int(m.get_string(1)), "cost": _cost(m.get_string(2))}
		return true
	## Gift a card / a Treasure / a Food ... (CR 702.174).
	m = _m("^gift an? ([a-z ]+)$", low)
	if m != null:
		out["gift"] = m.get_string(1).strip_edges()
		return true
	## Enchant creature / permanent / creature or Vehicle / creature, land, or planeswalker (CR 702.5, 303.4).
	m = _m("^enchant ([a-z0-9 ,'-]+)$", low)
	if m != null:
		if not m.get_string(1) in ["player", "opponent"] and OracleIr.new()._enchant_query(m.get_string(1)).is_empty() and m.get_string(1) != "permanent":
			return false
		out["enchant"] = m.get_string(1).strip_edges()
		return true
	if low == "read ahead":
		out["read_ahead"] = true
		return true
	m = _m("^multikicker " + MANA + "$", low)
	if m != null:
		out["multikicker"] = _cost(m.get_string(1))
		return true
	m = _m("^flashback[ —-]+" + MANA + "$", low)
	if m != null:
		out["flashback"] = _cost(m.get_string(1))
		return true
	## "Flashback {8}{G}{G}. This spell costs {X} less to cast this way, where X is the greatest mana value of a commander you own on the
	## battlefield or in the command zone." (KeywordRules, "flashback")
	m = _m("^flashback[ —-]+" + MANA + "\\. (?:this spell|~) costs \\{x\\} less to cast this way, where x is the greatest mana value of a commander you own on the battlefield or in the command zone\\.?$", low)
	if m != null:
		out["flashback"] = _cost(m.get_string(1))
		out["flashback_commander"] = true
		return true
	m = _m("^escape[ —-]+" + MANA + ", exile (a|one|two|three|four|five|six|seven|eight|nine|ten|\\d+) other cards? from your graveyard$", low)
	if m != null:
		out["escape"] = {"cost": _cost(m.get_string(1)), "n": OracleIr._num(m.get_string(2))}
		return true
	## "Escape—{4}{G}{U}, Exile a land you control, Exile five other cards from your graveyard."
	m = _m("^escape[ —-]+" + MANA + ", (exile an? [a-z ]+ you control), exile (\\w+) other cards from your graveyard$", low)
	if m != null and OracleIr._num(m.get_string(3)) > 0:
		var also := CastCosts.read_paid(m.get_string(2))
		if also.is_empty():
			return false
		out["escape"] = {"cost": _cost(m.get_string(1)), "n": OracleIr._num(m.get_string(3))}
		var with_it: Dictionary = out.get("paid", {})
		with_it["escape"] = {"parts": also, "text": m.get_string(2)}
		out["paid"] = with_it
		return true
	m = _m("^escape[ —-]+" + MANA + ", exile any number of other cards from your graveyard with (\\w+) or more card types among them$", low)
	if m != null and OracleIr._num(m.get_string(2)) > 0:
		out["escape"] = {"cost": _cost(m.get_string(1)), "n": 1, "types": OracleIr._num(m.get_string(2))}
		return true
	if low == "retrace":
		out["retrace"] = true
		return true
	for key in ["madness", "miracle", "dash", "prowl", "emerge", "megamorph", "morph", "disguise", "ninjutsu", "echo"]:
		m = _m("^" + key + "[ —-]+" + MANA + "$", low)
		if m != null:
			out[key] = _cost(m.get_string(1))
			return true
	m = _m("^suspend (\\d+)[ —-]+" + MANA + "$", low)
	if m != null:
		out["suspend"] = {"n": int(m.get_string(1)), "cost": _cost(m.get_string(2))}
		return true
	m = _m("^(basic land|[a-z]+)?cycling[ —-]+" + MANA + "$", low)
	if m != null:
		out["cycling"] = {"cost": _cost(m.get_string(2)), "type": m.get_string(1).strip_edges()}
		return true
	m = _m("^(basic landcycling|artifact landcycling|[a-z]+cycling) " + MANA + "$", low)
	if m != null:
		out["cycling"] = {"cost": _cost(m.get_string(2)), "type": m.get_string(1).trim_suffix("cycling").strip_edges()}
		return true
	## Commander ninjutsu (CR 702.49d): ninjutsu that works from the command zone too.
	m = _m("^commander ninjutsu[ —-]+" + MANA + "$", low)
	if m != null:
		out["ninjutsu"] = _cost(m.get_string(1))
		out["commander_ninjutsu"] = true
		return true
	for key2 in ["bloodthirst", "vanishing", "fading", "crew", "bushido", "rampage"]:
		m = _m("^" + key2 + " (\\d+)$", low)
		if m != null:
			out[key2] = int(m.get_string(1))
			return true
	m = _m("^cumulative upkeep[ —-]+" + MANA + "$", low)
	if m != null:
		out["cumulative_upkeep"] = {"cost": _cost(m.get_string(1)), "life": 0}
		return true
	m = _m("^cumulative upkeep[ —-]+pay (\\d+) life$", low)
	if m != null:
		out["cumulative_upkeep"] = {"cost": "", "life": int(m.get_string(1))}
		return true
	m = _m("^ward[ —-]+" + MANA + "$", low)
	if m != null:
		out["ward"] = {"cost": _cost(m.get_string(1)), "life": 0}
		return true
	## "Ward—Waterbend {4}": artifacts and creatures can be tapped for it (CR 701.67).
	m = _m("^ward[ —-]+waterbend \\{(\\d+)\\}$", low)
	if m != null:
		out["ward"] = {"cost": "{%s}" % m.get_string(1), "life": 0, "bend": int(m.get_string(1))}
		return true
	## "Reconfigure—Pay {2} or {E}{E}{E}."
	m = _m("^reconfigure[ —-]+pay ((?:\\{[0-9wubrg]+\\})+) or ((?:\\{e\\})+)$", low)
	if m != null:
		out["reconfigure"] = _cost(m.get_string(1))
		out["reconfigure_energy"] = m.get_string(2).count("{e}")
		return true
	if low == "recover—pay half your life, rounded up":
		out["recover"] = "half life"
		return true
	if low == "casualty x. the copy isn't legendary and has starting loyalty x":
		out["casualty"] = 0
		out["casualty_x"] = true
		return true
	m = _m("^ward[ —-]+pay (\\d+) life$", low)
	if m != null:
		out["ward"] = {"cost": "", "life": int(m.get_string(1))}
		return true
	## "Ward—{2}, Pay 2 life": both.
	m = _m("^ward[ ]?—[ ]?" + MANA + ", pay (\\d+) life$", low)
	if m != null:
		out["ward"] = {"cost": _cost(m.get_string(1)), "life": int(m.get_string(2))}
		return true
	## "Ward—Discard a card", "Ward—Sacrifice a creature", "Ward—Pay life equal to ~'s power": one of `costs`, paid as it resolves.
	m = _m("^ward[ ]?—[ ]?(.+)$", low)
	if m != null:
		var wc := OracleIr.new()._pay_phrase(m.get_string(1))
		if wc.is_empty():
			return false
		out["ward"] = {"cost": "", "life": 0, "costs": wc, "text": m.get_string(1)}
		return true
	return false





static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string(pattern).search(s)


## Costs are matched on lower-cased text; mana symbols go back to upper case.
static func _cost(text: String) -> String:
	return text.to_upper()
