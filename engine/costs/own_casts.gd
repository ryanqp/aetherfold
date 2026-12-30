extends RefCounted
## "You may cast this card from your graveyard ...": a card's own permission to be cast from somewhere that isn't your hand (CR 113.6b: it
## works where it says it does). One reader and one planner, like CastCosts.
##
## The static it's read as: {"scope": "NONE", "cast_me": {"from": ["GRAVEYARD", "EXILE"], "condition", "parts", "text", "instead", "using",
## "more", "with", "exile", "only"}}
##   condition   "as long as you control a Zombie", "if you gained life this turn"
##   parts, text what else it costs (CastCosts.read_paid): "by discarding a card in addition to paying its other costs"
##   instead     the parts are paid rather than the mana cost: "by paying {3}{R} and exiling four other cards ..."
##   using       it's cast for that keyword's cost: "using its blitz ability"
##   more        {"mana": "{1}", "n": amount}: "if you pay {1} more to cast it for each other creature card in your graveyard"
##   with        {"finality": 1}: "If you do, it enters with a finality counter on it."
##   exile       "If you cast it this way and it would be put into your graveyard, exile it instead."
##   only        ", but not from anywhere else"
## The cast carries mode "own_cast" and own_idx (which of the card's permissions, or the key of another permanent's: ZoneCasts); with
## `using`, own_cast's plan is that keyword's.
## No class_name: preload it (OwnCasts).

const CastCosts = preload("res://engine/costs/cast_costs.gd")
const ZoneCasts = preload("res://engine/costs/zone_casts.gd")
const ZONES := {"GRAVEYARD": EngineEnums.ZoneId.GRAVEYARD, "EXILE": EngineEnums.ZoneId.EXILE, "HAND": EngineEnums.ZoneId.HAND}


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


# --- Reading ------------------------------------------------------------------------------------------------------------------------------

## The ability a whole line makes, or {} when any of it isn't understood.
static func read(line: String) -> Dictionary:
	var s := line.strip_edges().trim_suffix(".")
	## "Beam me up {1}{G}": "You may cast this card from your graveyard for {1}{G} if you also return a creature you control to its owner's hand.
	## Then exile this spell."
	var beam := _m("^beam me up ((?:\\{[0-9wubrg]+\\})+)$", s)
	if beam != null:
		var paid := {"from": ["GRAVEYARD"], "exile": true}
		if not _how("by paying %s and returning a creature you control to its owner's hand rather than paying its mana cost" % beam.get_string(1), paid):
			return {}
		for part in paid.get("parts", []):
			for one in part:
				if str(one.get("kind", "")) == "return":
					one["beam"] = true
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE", "cast_me": paid}}
	## "You may cast ~ as though it had flash by tapping three untapped creatures you control with flying in addition to paying its other costs."
	var fast := _m("^you may cast ~ as though it had flash by (tapping .+?)( with flying)? in addition to paying its other costs$", s)
	if fast != null:
		var by := fast.get_string(1).to_lower().replace("tapping ", "tap ")
		var parts: Array = CastCosts.read_paid(by)
		if parts.size() != 1 or (parts[0] as Array).size() != 1:
			return {}
		if fast.get_string(2) != "":
			parts[0][0]["query"] = (parts[0][0]["query"] as Dictionary).merged({"keyword": "Flying"})
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE",
			"cast_me": {"from": ["HAND"], "flash": true, "parts": parts, "text": by + fast.get_string(2)}}}
	var m := _m("^(?:as long as ([^,]+), )?you may cast ~ from (your graveyard or from exile|your graveyard|exile)(, but not from anywhere else)?((?: [^.]+)?)((?:\\. .+)?)$", s)
	if m == null:
		return {}
	var out := {"from": {"exile": ["EXILE"], "your graveyard": ["GRAVEYARD"]}.get(m.get_string(2).to_lower(), ["GRAVEYARD", "EXILE"])}
	if m.get_string(3) != "":
		out["only"] = true
	var when := m.get_string(1)
	var how := m.get_string(4).strip_edges()
	var cond := _m("^(?:as long as|if) (?!you pay\\b)(.+)$", how)
	if cond != null and when == "":
		when = cond.get_string(1)
		how = ""
	if when != "":
		var c := OracleIr.new()._condition(when.to_lower() if not when.contains("~") else when)
		if c.is_empty() or not OracleIr.words_known(c):
			return {}
		out["condition"] = c
	if how != "" and not _how(how, out):
		return {}
	for rider in m.get_string(5).split(". ", false):
		if not _rider(str(rider).trim_prefix(".").strip_edges(), out):
			return {}
	return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE", "cast_me": out}}


static func _how(how: String, out: Dictionary) -> bool:
	var m := _m("^using its (bestow|blitz|mutate|warp) ability$", how)
	if m != null:
		out["using"] = m.get_string(1).to_lower()
		return true
	m = _m("^if you pay ((?:\\{[0-9wubrg]+\\})+) more to cast it for each (.+)$", how)
	if m != null:
		var n: Variant = OracleIr.new()._count_expr(m.get_string(2).trim_prefix("other "))
		if not (n is Dictionary) or not OracleIr.words_known(n):
			return false
		out["more"] = {"mana": m.get_string(1).to_upper(), "n": n, "other": m.get_string(2).begins_with("other ")}
		return true
	m = _m("^by (.+?) (in addition to paying its other costs|rather than paying its mana cost)$", how)
	if m == null:
		return false
	var cost := m.get_string(1).to_lower()
	for pair in [["\\bpaying ", "pay "], ["\\bexiling ", "exile "], ["\\bsacrificing ", "sacrifice "], ["\\bdiscarding ", "discard "], ["\\bremoving ", "remove "],
			["\\btapping ", "tap "], ["\\breturning ", "return "], [" other cards from your graveyard$", " cards from your graveyard"],
			["^exile another ", "exile a "], ["^foraging$", "forage"]]:
		cost = RegEx.create_from_string(pair[0]).sub(cost, pair[1], true)
	var parts := CastCosts.read_paid(cost)
	if parts.is_empty():
		return false
	out["parts"] = parts
	out["text"] = cost.replace("{w}", "{W}").replace("{u}", "{U}").replace("{b}", "{B}").replace("{r}", "{R}").replace("{g}", "{G}")
	if m.get_string(2).to_lower().begins_with("rather"):
		out["instead"] = true
	return true


static func _rider(s: String, out: Dictionary) -> bool:
	var m := _m("^if you do, (?:it|~) enters with (an?|\\w+) (\\S+(?: strike)?) counters? on it$", s)
	if m != null:
		out["with"] = {m.get_string(2).to_lower(): 1 if m.get_string(1).to_lower() in ["a", "an"] else OracleIr._num(m.get_string(1))}
		return int((out["with"] as Dictionary).values()[0]) > 0
	if _m("^if you cast (?:it|this spell|~) this way and it would be put into your graveyard, exile it instead$", s) != null:
		out["exile"] = true
		return true
	return false


# --- Casting ------------------------------------------------------------------------------------------------------------------------------

## The card's own permissions, in the order they're printed. (`obj`: with the ones its ability stickers give it, CR 123.4)
static func all(def: CardDefinition, obj: GameObject = null) -> Array:
	var out: Array = []
	if def != null:
		for a in def.abilities + (KeywordRules.Fair.abilities_off(obj) if obj != null else []):
			if a is Ability and (a as Ability).kind == &"STATIC" and not (a as Ability).unparsed and (a as Ability).static_spec.has("cast_me"):
				out.append(LayerManager.gated((a as Ability).static_spec, "cast_me", "condition"))
	return out


static func _open(engine: RulesEngine, pid: int, obj: GameObject, how: Dictionary) -> bool:
	return (obj.owner_id == pid or (obj.zone == EngineEnums.ZoneId.GRAVEYARD and engine.yard_is(pid, obj))) and (how["from"] as Array).any(func(z: Variant) -> bool: return int(ZONES[str(z)]) == obj.zone) \
		and (not how.has("condition") or engine.layers.condition_met(engine.state, obj, how["condition"]))


## Whether the card may be cast with this `extra` from where it is.
static func allows(engine: RulesEngine, pid: int, obj: GameObject, extra: Dictionary) -> bool:
	if not extra.has("own_idx"):
		return false
	if extra["own_idx"] is String:
		return not ZoneCasts.how(engine, pid, obj, str(extra["own_idx"])).is_empty()
	var list := all(obj.definition as CardDefinition if obj.definition is CardDefinition else null, obj)
	var i := int(extra["own_idx"])
	if obj.zone == EngineEnums.ZoneId.GRAVEYARD and engine.layers.yards_mute(engine.state) >= 0:
		return false
	return i >= 0 and i < list.size() and _open(engine, pid, obj, list[i])


## "..., but not from anywhere else."
static func only_elsewhere(def: CardDefinition) -> bool:
	return all(def).any(func(how: Dictionary) -> bool: return bool(how.get("only", false)))


## The ways to cast it the menus list.
static func options(kr: KeywordRules, pid: int, obj: GameObject, def: CardDefinition) -> Array:
	var out: Array = []
	var list := all(def, obj)
	for i in list.size():
		var how: Dictionary = list[i]
		if not _open(kr.engine, pid, obj, how):
			continue
		var from := "graveyard" if obj.zone == EngineEnums.ZoneId.GRAVEYARD else "exile"
		if how.has("using"):
			var word := str(how["using"])
			out.append(kr._opt("%s %s" % [word.capitalize(), kr._ct(kr.kw_of(obj), word)], "From %s, for its %s cost" % [from, word], {"mode": word, "own_idx": i}))
			continue
		var label := "Cast: %s" % str(how["text"]) if bool(how.get("instead", false)) else "Cast %s" % def.mana_cost + (", %s" % str(how["text"]) if how.has("text") else "")
		out.append(kr._opt(label, "Its own text lets you cast it from %s" % from, {"mode": "own_cast", "own_idx": i}))
	if not def.is_land():
		out.append_array(priced(kr, pid, obj, def))
	return out


## The ways another permanent or an effect lets you cast it.
static func priced(kr: KeywordRules, pid: int, obj: GameObject, def: CardDefinition) -> Array:
	var out: Array = []
	## ("You may cast ~ as though it had flash by tapping three untapped creatures you control with flying in addition to paying its other costs.")
	var own := all(def, obj) if obj.zone == EngineEnums.ZoneId.HAND else []
	for i in own.size():
		if bool((own[i] as Dictionary).get("flash", false)) and _open(kr.engine, pid, obj, own[i]):
			out.append(kr._opt("Cast %s as though it had flash" % def.mana_cost, "Any time you could cast an instant: %s as well" % str(own[i]["text"]), {"mode": "own_cast", "own_idx": i}))
	for p in ZoneCasts.open_for(kr.engine, pid, obj):
		## (from another player's hand it's cast like a card of your own hand)
		if (p as Dictionary).has("hand_of"):
			continue
		var way := {"mode": "own_cast", "own_idx": str(p["key"])}
		out.append(kr._opt(ZoneCasts.label(p["spec"], def), ZoneCasts.detail(kr.engine, p), way))
		## (kicker is offered like it is for a card in hand)
		for k in (def.kw().get("kicker", []) as Array).size() if def.kw().get("kicker") is Array else 0:
			var kicked := way.duplicate()
			kicked.merge({"kicks": 1, "kick_idx": k})
			out.append(kr._opt("%s with kicker" % ZoneCasts.label(p["spec"], def), ZoneCasts.detail(kr.engine, p), kicked))
	return out


## The mana it costs that way; what isn't mana goes into `out`.
static func plan(kr: KeywordRules, pid: int, obj: GameObject, def: CardDefinition, extra: Dictionary, out: Dictionary) -> ManaCost:
	if not allows(kr.engine, pid, obj, extra):
		kr._fail(out, "its own text doesn't let you cast it from there right now")
		return null
	var lent: bool = extra["own_idx"] is String
	var how: Dictionary = ZoneCasts.how(kr.engine, pid, obj, str(extra["own_idx"])) if lent else all(def, obj)[int(extra["own_idx"])]
	out["own_cast"] = how
	var base := ManaCost.new() if bool(how.get("instead", false)) or bool(how.get("life", false)) or bool(how.get("free", false)) else ManaCost.for_card(def.mana_cost, int(def.cmc))
	if how.has("mana"):
		base = ManaCost.parse("{%d}" % int(def.cmc) if str(how["mana"]) == "MV" else str(how["mana"]))
	if bool(how.get("life", false)):
		if not kr.engine.state.players[pid].can_pay(int(def.cmc)):
			kr._fail(out, "you don't have enough life")
			return null
		out.life = int(out.get("life", 0)) + int(def.cmc)
	if how.has("parts"):
		CastCosts.plan_paid(kr, pid, obj, {"parts": how["parts"], "text": how["text"]}, "own%s_" % ("" if lent else str(int(extra["own_idx"]))), extra, base, out)
	## ("you may spend mana as though it were mana of any color to cast that spell")
	if how.has("any"):
		base = RulesEngine.PlayEffects.loosen({"any": how["any"]}, base)
	## ("If that spell doesn't target a creature you control, it costs {8} more to cast this way.": planned again once its targets are chosen)
	if how.has("dearer") and not kr.engine.aims_at(obj, how["dearer"]["unless"]):
		base.absorb(ManaCost.parse(str(how["dearer"]["mana"])))
	if how.has("more"):
		## ("other": it counts itself while it's still in the graveyard)
		for _i in maxi(0, kr.engine.amount_now(obj, how["more"]["n"]) - (1 if bool(how["more"]["other"]) and obj.zone == EngineEnums.ZoneId.GRAVEYARD else 0)):
			base.absorb(ManaCost.parse(str(how["more"]["mana"])))
	return base


## What the spell remembers of it.
static func mark(spell: GameObject, plan_dict: Dictionary) -> void:
	var how: Dictionary = plan_dict.get("own_cast", {})
	if how.has("permit"):
		return
	for with in how.get("with", {}):
		(spell.marks.get_or_add("enter_with", []) as Array).append({"name": str(with), "n": int(how["with"][with])})
	if bool(how.get("exile", false)):
		spell.marks["exile instead of graveyard"] = true
