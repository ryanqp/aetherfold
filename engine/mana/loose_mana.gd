extends RefCounted
## "You may spend mana as though it were mana of any color [to cast planeswalker spells / to activate abilities of creatures you control]"
## (CR 609.4b): the colored symbols of those costs are paid like generic mana (PlayEffects.loosen).
##
## The static's spec is {"loose": {any: COLOR or TYPE, who: YOU or ANY, all?, spells?, acts?}}: `all` is every cost, `spells` what
## OracleIr._spell_subject reads as a filter ({} for any spell), `acts` a query of the permanents whose abilities they are ({self: true}: its own).
## (Preloaded where it is used, not a class_name: LooseMana.)


# --- Reading ----------------------------------------------------------------------------------------------

static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func line(text: String) -> Array:
	var s := text.strip_edges().trim_suffix(".")
	var own := _m("^mana of any (type|color) can be spent to activate ~'s abilities$", s)
	if own != null:
		return [_static({"any": own.get_string(1).to_upper(), "who": "YOU", "acts": {"self": true}}, text)]
	var hue := _m("^(you|players) may spend (white|blue|black|red|green) (mana as though it were mana of any color to .+)$", s)
	if hue != null:
		var all := line("%s may spend %s" % [hue.get_string(1), hue.get_string(3)])
		for one in all:
			(one as Dictionary)["static"]["loose"]["any"] = hue.get_string(2).to_upper()
			(one as Dictionary)["text"] = text
		return all
	var m := _m("^(you|players) may spend mana as though it were mana of any (color|type)(?: to ([^.\"]+))?$", s)
	if m == null:
		return []
	var p := {"any": m.get_string(2).to_upper(), "who": "YOU" if m.get_string(1).to_lower() == "you" else "ANY"}
	if m.get_string(3) == "":
		p["all"] = true
		return [_static(p, text)]
	for part in m.get_string(3).to_lower().replace(" or to activate ", " or activate ").split(" or activate "):
		var said := str(part) if _m("^(?:cast|activate|pay) ", str(part)) != null else "activate " + str(part)
		var cast := _m("^cast (.+)$", said)
		if cast != null:
			var spell := OracleIr.new()._spell_subject(cast.get_string(1)) if cast.get_string(1) != "spells you don't own" else {"filter": {"own": false}}
			if spell.is_empty() or p.has("spells") or spell.keys().any(func(k: Variant) -> bool: return not str(k) in ["who", "filter"]):
				return []
			p["spells"] = spell.get("filter", {})
			continue
		var act := _m("^(?:activate (?:activated )?abilities of|pay the activation costs? of) (.+)$", said)
		if act == null or p.has("acts"):
			return []
		if act.get_string(1) in ["~", "~'s abilities"]:
			p["acts"] = {"self": true}
			continue
		var q := OracleIr.new()._event_subject(act.get_string(1), false)
		if q.is_empty() or not OracleIr.words_known(q):
			return []
		p["acts"] = q
	return [_static(p, text)]


static func _static(p: Dictionary, text: String) -> Dictionary:
	return {"kind": "STATIC", "static": {"scope": "NONE", "loose": p}, "text": text}


# --- Paying ------------------------------------------------------------------------------------------------

## `cost` as player `pid` may pay it. `obj` is the spell, or with `ab` the permanent whose ability it is; neither for any other cost.
static func fit(engine: RulesEngine, pid: int, cost: ManaCost, obj: GameObject = null, ab: Ability = null) -> ManaCost:
	if cost == null or cost.w + cost.u + cost.b + cost.r + cost.g + cost.colorless + cost.hybrid.size() == 0:
		return cost
	cost = _other_ways(engine, pid, cost)
	if RulesEngine.RuleWords.standing(engine.state, "dawn").any(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == pid):
		cost = _dawn(cost)
	var any := ""
	if ab != null:
		for r in ab.restrictions:
			if r is Dictionary and (r as Dictionary).has("loose"):
				any = str((r as Dictionary)["loose"])
	for sid in engine.loose_sources():
		var src: GameObject = engine.state.objects.get(sid)
		if any == "TYPE" or src == null or src.phased_out or engine.layers.loses_abilities(engine.state, src):
			continue
		for spec in LayerManager.loose_of(src.definition as CardDefinition):
			var p: Dictionary = (spec as Dictionary)["loose"]
			if (str(p["who"]) == "ANY" or src.controller_id == pid) and _is_about(p, src, obj, ab) and engine.layers.condition_met(engine.state, src, (spec as Dictionary).get("condition", {})):
				any = str(p["any"])
	if any == "" and engine.mana.pool(pid) != null and engine.mana.pool(pid).all_white:
		any = "WHITE"
	return RulesEngine.PlayEffects.loosen({"any": any}, cost) if any != "" else cost


## "For each {B} in a cost, you may pay 2 life rather than pay that mana." (K'rrik), "You may spend white mana as though it were red mana."
## (Sunglasses of Urza): static `pip_as` {of: B, way: P (2 life) or another color}. Those symbols become ones with a choice (CR 107.4e, 107.4f).
## "You may spend white mana as though it were mana of any color. You may spend other mana only as though it were colorless mana." (Celestial Dawn):
## a colored symbol takes white mana and nothing else, {C} everything but white.
static func _dawn(cost: ManaCost) -> ManaCost:
	const HUES := ["W", "U", "B", "R", "G"]
	const PLAIN := ["C", "U", "B", "R", "G"]
	var out := cost.duplicate_cost()
	out.w = cost.w + cost.u + cost.b + cost.r + cost.g
	for hue in ["u", "b", "r", "g"]:
		out.set(hue, 0)
	out.colorless = 0
	out.hybrid = []
	for sym in cost.hybrid:
		var ways: Array = []
		for part in sym as Array:
			for way in (["W"] if HUES.has(str(part)) else (PLAIN if str(part) == "C" else [part])):
				if not ways.has(way):
					ways.append(way)
		out.hybrid.append(ways)
	for _i in cost.colorless:
		out.hybrid.append(PLAIN.duplicate())
	return out


static func _other_ways(engine: RulesEngine, pid: int, cost: ManaCost) -> ManaCost:
	var out := cost
	for pair in RulesEngine.RuleWords.standing(engine.state, "pip_as"):
		if (pair[0] as GameObject).controller_id != pid:
			continue
		var rule: Dictionary = pair[1]["pip_as"]
		var letter := str(rule["of"])
		if out == cost:
			out = cost.duplicate_cost()
		var field := letter.to_lower()
		for _i in int(out.get(field)):
			out.hybrid.append([letter, str(rule["way"])])
		out.set(field, 0)
		var syms: Array = []
		for sym in out.hybrid:
			syms.append((sym as Array) + [str(rule["way"])] if (sym as Array).has(letter) and not (sym as Array).has(str(rule["way"])) else sym)
		out.hybrid = syms
	return out


static func _is_about(p: Dictionary, src: GameObject, obj: GameObject, ab: Ability) -> bool:
	if bool(p.get("all", false)):
		return true
	if obj == null:
		return false
	if ab == null:
		return p.has("spells") and ((p["spells"] as Dictionary).is_empty() or Query._matches(obj, src, p["spells"]))
	return p.has("acts") and (obj == src if bool((p["acts"] as Dictionary).get("self", false)) else Query._matches(obj, src, p["acts"]))
