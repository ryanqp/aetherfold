extends RefCounted
## "~ has all activated abilities of all creature cards in all graveyards" (Necrotic Ooze), "... of each other creature with a +1/+1 counter
## on it" (Experiment Kraj), "Creatures you control have all activated abilities of all land cards exiled with ~": a static ability that hands
## out the activated abilities other things have (CR 613.1f). Each one is about the permanent that has it now: "~" in it is that permanent.
##
## The static's spec is {"borrow": {from, query?, whose?, but?, once?, loose?}, scope, query?, condition?}:
##   from   BATTLEFIELD, GRAVEYARD, EXILE, EXILED_WITH (cards exiled with the source), CHOSEN (the permanent chosen for it) or TOP (the top card of its
##          controller's library)
##   query  which of those (about the source's controller)
##   whose  YOU: only cards that player owns
##   but    MANA or LOYALTY: not those abilities
##   once   each of them only once each turn
##   loose  mana may be spent on them as though it were of any color (COLOR) or type (TYPE)
## (Preloaded where it is used, not a class_name: Borrowed.)

## Keyword abilities a player activates on the battlefield that aren't written out as abilities (KeywordRules.kw_of).
const KEYWORDS := ["outlast", "level_up", "transfigure"]
## What only an Equipment or Fortification can do: on anything else it would do nothing (CR 301.5c, 701.3a).
const ATTACHES := ["equip", "fortify", "reconfigure"]

static var _reading := 0
static var _changed: Dictionary = {}


# --- Reading ----------------------------------------------------------------------------------------------

static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func line(text: String) -> Array:
	if not text.contains("all activated abilities of"):
		return []
	var s := text.strip_edges().trim_suffix(".")
	var b := {}
	var tail := _m("^(.+?)\\. you may (?:spend mana as though it were mana of any (color|type) to activate those abilities|(activate each of those abilities only once each turn))$", s)
	if tail != null:
		s = tail.get_string(1)
		if tail.get_string(3) != "":
			b["once"] = true
		else:
			b["loose"] = tail.get_string(2).to_upper()
	var top := _m("^as long as the top card of your library is an? (.+?) card, ~ has all activated abilities of that card$", s)
	if top != null:
		var kind: Variant = OracleIr.new()._card_filter(top.get_string(1).to_lower())
		if not (kind is Dictionary) or (kind as Dictionary).is_empty() or not OracleIr.words_known(kind):
			return []
		b.merge({"from": "TOP", "query": kind})
		return [_static(b, {"scope": "SELF"}, text)]
	var m := _m("^(?:as long as ~ is on the battlefield, )?([^.\"]+?) ha(?:s|ve) all activated abilities of ([^.\"]+?)( except (?:for )?(mana|loyalty) abilities)?$", s)
	if m == null:
		return []
	if m.get_string(4) != "":
		b["but"] = m.get_string(4).to_upper()
	var whom := {"scope": "SELF"}
	if not m.get_string(1).to_lower() in ["~", "it"]:
		var said := RegEx.create_from_string(" with ([+-]\\d/[+-]\\d|[a-z]+) counters on them$").sub(m.get_string(1).to_lower(), " with a $1 counter on it")
		var q := OracleIr.new()._event_subject(said, false)
		if q.is_empty() or not OracleIr.words_known(q):
			return []
		whom = {"scope": "ALL", "query": q}
	if not _whose(m.get_string(2).to_lower(), b):
		return []
	return [_static(b, whom, text)]


## "all creature cards in all graveyards", "all cards you own in exile with cage counters on them", "each other creature with a +1/+1 counter on it"
static func _whose(what: String, b: Dictionary) -> bool:
	if what in ["the exiled card", "the chosen permanent"]:
		b["from"] = "EXILED_WITH" if what == "the exiled card" else "CHOSEN"
		return true
	var cards := _m("^(?:all |the )?(?:([a-z ,]+?) )?cards ((?:you own )?in exile with (?:an? )?([a-z]+) counters? on them|exiled with (?:it|~)|in (your graveyard|all graveyards))$", what)
	if cards != null:
		if cards.get_string(1) != "" and cards.get_string(1) != "all":
			var f: Variant = OracleIr.new()._card_filter(cards.get_string(1).trim_prefix("all "))
			if not (f is Dictionary) or (f as Dictionary).is_empty() or not OracleIr.words_known(f):
				return false
			b["query"] = f
		if cards.get_string(3) != "":
			b["from"] = "EXILE"
			b["query"] = (b.get("query", {}) as Dictionary).merged({"has_counter": cards.get_string(3)})
		elif cards.get_string(4) != "":
			b["from"] = "GRAVEYARD"
		else:
			b["from"] = "EXILED_WITH"
		if cards.get_string(2).begins_with("you own") or cards.get_string(4) == "your graveyard":
			b["whose"] = "YOU"
		return true
	if _m("\\b(?:cards?|chosen|target|that|those)\\b", what.replace("that don't have the same name", "")) != null:
		return false
	var q := OracleIr.new()._event_subject(_m("^(?:all |each )?(.+)$", what).get_string(1).trim_suffix(" on the battlefield"), false)
	if q.is_empty() or not OracleIr.words_known(q):
		return false
	b.merge({"from": "BATTLEFIELD", "query": q})
	return true


static func _static(b: Dictionary, whom: Dictionary, text: String) -> Dictionary:
	return {"kind": "STATIC", "static": whom.merged({"borrow": b}), "text": text}


# --- What is handed out -------------------------------------------------------------------------------------

## The activated abilities `spec` of permanent `src` hands out.
static func abilities(layers: LayerManager, state: GameState, src: GameObject, spec: Dictionary) -> Array:
	var b: Dictionary = spec["borrow"]
	var out: Array = []
	if _reading > 0:  ## (two permanents that take their abilities from each other: neither has more for it)
		return out
	_reading += 1
	for from in _givers(state, src, b):
		for a in (layers.abilities_for(state, from) if (from as GameObject).zone == EngineEnums.ZoneId.BATTLEFIELD else ((from as GameObject).definition as CardDefinition).abilities):
			var ab := a as Ability
			if ab == null or ab.unparsed or not (ab.kind in [&"ACTIVATED", &"MANA"] or (bool(b.get("triggered", false)) and ab.kind == &"TRIGGERED")) or (ab.granted and (from as GameObject).zone != EngineEnums.ZoneId.BATTLEFIELD):
				continue
			if ab.restrictions.has("FROM_GRAVEYARD") or ab.restrictions.has("FROM_HAND") or ATTACHES.has(RulesEngine.ability_word(ab)):
				continue
			if str(b.get("but", "")) == "LOYALTY" and ab.restrictions.has("LOYALTY"):
				continue
			## ("all loyalty abilities of all other planeswalkers")
			if str(b.get("only", "")) == "LOYALTY" and not ab.restrictions.has("LOYALTY"):
				continue
			if str(b.get("but", "")) == "MANA" and _makes_mana(ab):
				continue
			out.append(_as_given(ab, b))
	_reading -= 1
	return out


## The keyword abilities it hands out (outlast, level up, transfigure).
static func keywords(state: GameState, src: GameObject, spec: Dictionary) -> Dictionary:
	var out := {}
	for from in _givers(state, src, spec["borrow"]):
		var has: Dictionary = ((from as GameObject).definition as CardDefinition).kw()
		for k in KEYWORDS:
			if has.has(k):
				out[k] = has[k]
	return out


static func _makes_mana(ab: Ability) -> bool:
	return ab.kind == &"MANA" or (ab.targets.is_empty() and ab.effects.any(func(fx: Variant) -> bool: return str((fx as AbilityEffect).kind) == "ADD_MANA"))


static func _givers(state: GameState, src: GameObject, b: Dictionary) -> Array:
	var out: Array = []
	var ids: Array = []
	var from := str(b["from"])
	match from:
		"BATTLEFIELD":
			ids = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids
		"TOP":
			var deck: Zone = state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, src.controller_id)
			ids = [deck.object_ids[0]] if deck != null and not deck.object_ids.is_empty() else []
		## ("the chosen permanent")
		"CHOSEN":
			ids = [int(src.marks.get("chosen_object", 0))] if (state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids as Array).has(int(src.marks.get("chosen_object", 0))) else []
		## ("the last chosen card": PlayEffects' PICK_EXILED notes it)
		"CHOSEN_CARD":
			var card: GameObject = state.objects.get(int(src.marks.get("chosen_card", 0)))
			ids = [card.object_id] if card != null and card.zone == EngineEnums.ZoneId.EXILE else []
		_:
			for pid in state.players.size():
				if str(b.get("whose", "")) == "YOU" and pid != src.controller_id:
					continue
				var z: Zone = state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD if from == "GRAVEYARD" else EngineEnums.ZoneId.EXILE, pid)
				if z != null:
					ids = ids + z.object_ids
	for id in ids:
		var o: GameObject = state.objects.get(id)
		if o == null or o == src or o.face_down or o.phased_out or not (o.definition is CardDefinition):
			continue
		if from == "EXILED_WITH" and int(o.marks.get("exiled_with", 0)) != src.object_id and not src.imprinted.has(o.object_id):
			continue
		if (b.get("query", {}) as Dictionary).is_empty() or Query._matches(o, src, b["query"]):
			out.append(o)
	return out


## The ability as it's given: with "only once each turn" or what may be spent on it, when that was said.
static func _as_given(ab: Ability, b: Dictionary) -> Ability:
	var more: Array = []
	if bool(b.get("once", false)) and not ab.restrictions.has("ONCE_EACH_TURN"):
		more.append("ONCE_EACH_TURN")
	if b.has("loose"):
		more.append({"loose": str(b["loose"])})
	if more.is_empty():
		return ab
	var key := "%s~%s" % [str(ab.ability_id), str(more).md5_text().left(6)]
	if not _changed.has(key) or (_changed[key] as Ability).text != ab.text:
		var t := LayerManager.copy_ability(ab, key)
		t.restrictions = ab.restrictions + more
		_changed[key] = t
	return _changed[key]
