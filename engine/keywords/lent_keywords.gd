extends RefCounted
## Casting and graveyard keywords that other cards give: "Instant and sorcery cards in your graveyard have flashback", "Spells you cast
## have cascade", "The next spell you cast this turn has storm" (CR 702, 611.2, 613.1f).
##
## A static's spec is {"lend_kw": {"texts": [...], "spell": {...} or "cards": {...}, "condition"?}}: `texts` are keyword lines in lower case,
## where "=mc" is the card's mana cost ("=mc-2": reduced by {2}) and "=mv" its mana value; `spell` is what OracleIr._spell_subject reads (plus
## `first` {words, any, lacks}); `cards` is {zone, who YOU / ANY, filter, lacks} or {self}.
## (Preloaded where it is used, not a class_name: LentKeywords.)
## An effect (LEND_KW) marks the cards it affects for the turn (marks.lent_turn), or waits for the next spell (GameState.next_spell_kw).

## Keywords a spell can be given as it's cast.
const FOR_SPELLS := ["convoke", "delve", "improvise", "cascade", "storm", "demonstrate", "conspire", "rebound", "ripple", "casualty", "replicate", "affinity",
	"emerge", "blitz", "offspring", "evoke", "prowl", "freerunning", "split_second", "sticker_kicker", "web_slinging"]
## Keywords a card in the graveyard or in the hand can be given.
const FOR_GRAVEYARD := ["dredge", "flashback", "escape", "retrace", "jump_start", "unearth", "scavenge", "encore", "embalm", "eternalize", "harmonize", "mayhem"]
const FOR_HAND := ["cycling", "miracle", "foretell", "warp", "ninjutsu", "madness"]
## The ones that are abilities which trigger as the spell is cast.
const TRIGGERS := ["cascade", "storm", "ripple"]

static var _fragments: Dictionary = {}
static var _abilities: Dictionary = {}


# --- Reading ----------------------------------------------------------------------------------------------

## "cascade, cascade" / "escape—{3}{b}, exile four other cards from your graveyard" / "encore {x}, where x is its mana value" as keyword lines.
## [] when one isn't a keyword that can be given there.
static func read_texts(list_text: String, allowed: Array) -> Array:
	var low := list_text.strip_edges().trim_prefix("\"").trim_suffix("\"").trim_suffix(".").strip_edges().to_lower()
	low = low.replace("{x}, where x is its mana value", "=mv")
	var parts: Array = [low] if low.begins_with("escape") else Array(low.split(", "))
	var out: Array = []
	for p in parts:
		var t := str(p).strip_edges().trim_prefix("and ")
		var frag := fragment(_filled(t, "{1}", 1))
		if frag.is_empty() or not frag.keys().all(func(k) -> bool: return allowed.has(str(k))):
			return []
		out.append(t)
	return out


## The parsed form of one keyword line, as KeywordLines makes it for a card. {} when it isn't one.
static func fragment(text: String) -> Dictionary:
	if not _fragments.has(text):
		var out := {}
		if not KeywordLines._one(text, out):
			out = {}
			## (named by their own rules, so the keyword line reader leaves them out)
			if text == "cascade":
				out = {"cascade": true}
		_fragments[text] = out
	return _fragments[text]


## "=mc-2" -> the mana cost with its generic part reduced by {2}; "" when the card has no mana cost (it can't be paid, CR 118.6).
static func _filled(text: String, mana_cost: String, mana_value: int) -> String:
	if not text.contains("="):
		return text
	var m := RegEx.create_from_string("=mc(?:-(\\d+))?").search(text)
	if m != null:
		if mana_cost == "":
			return ""
		var cost := mana_cost.to_lower()
		var less := int(m.get_string(1)) if m.get_string(1) != "" else 0
		if less > 0:
			var g := RegEx.create_from_string("\\{(\\d+)\\}").search(cost)
			if g != null:
				var left := maxi(0, int(g.get_string(1)) - less)
				cost = cost.replace(g.get_string(0), "{%d}" % left if left > 0 else "")
			if cost == "":
				cost = "{0}"
		text = text.replace(m.get_string(0), cost)
	return text.replace("=mv", "{%d}" % mana_value)


# --- What a card has now ----------------------------------------------------------------------------------

## The keyword lines other cards give this card or spell now.
static func texts(engine: RulesEngine, obj: GameObject) -> Array:
	var out: Array = []
	if engine == null or obj == null or obj.zone == EngineEnums.ZoneId.BATTLEFIELD or not (obj.definition is CardDefinition) or obj.face_down:
		return out
	## (on the stack: what it had as it was cast)
	if obj.zone == EngineEnums.ZoneId.STACK and obj.marks.has("lent"):
		return obj.marks["lent"]
	var def := obj.definition as CardDefinition
	var st := engine.state
	var raw: Array = []
	for g in obj.marks.get("lent_turn", []):
		if int(g.turn) == st.turn_number:
			raw.append(str(g.text))
	for own in def.abilities:
		var oab := own as Ability
		if oab != null and oab.kind == &"STATIC" and oab.static_spec.has("lend_kw") and _lends(engine, obj, oab.static_spec["lend_kw"], obj, true):
			raw.append_array(oab.static_spec["lend_kw"]["texts"])
	if not def.is_land() or obj.zone == EngineEnums.ZoneId.HAND:
		var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) if st.zones != null else null
		for oid in (bf.sources() if bf != null else []):
			var src: GameObject = st.objects.get(oid)
			if src == null or src.face_down or not (src.definition is CardDefinition):
				continue
			var lends: Array = LayerManager.lends_of(src.definition as CardDefinition)
			if lends.is_empty() or engine.layers.loses_abilities(st, src):
				continue
			for spec in lends:
				if _lends(engine, src, spec, obj, false):
					raw.append_array(spec["texts"])
	for n in st.next_spell_kw:
		if int(n.turn) == st.turn_number and int(n.pid) == obj.controller_id and _spell_fits(engine, obj, n.spell, obj):
			raw.append_array(n.texts)
	for t in raw:
		var text := _filled(str(t), def.mana_cost, int(def.cmc))
		if text != "" and not fragment(text).is_empty():
			out.append(text)
	return out


static func _lends(engine: RulesEngine, src: GameObject, spec: Dictionary, obj: GameObject, own: bool) -> bool:
	var cards: Dictionary = spec.get("cards", {})
	if bool(cards.get("self", false)) != own:
		return false
	if spec.has("condition") and not engine.layers.condition_met(engine.state, src, spec["condition"]):
		return false
	if own:
		return not cards.has("zone") or Query._zone_id(str(cards["zone"])) == obj.zone
	if spec.has("spell"):
		var sp: Dictionary = spec["spell"]
		return (str(sp.get("who", "ANY")) != "YOU" or obj.controller_id == src.controller_id) and _spell_fits(engine, obj, sp, src)
	if str(cards.get("who", "YOU")) == "YOU" and obj.owner_id != src.controller_id:
		return false
	if str(cards.zone) != "ANY" and Query._zone_id(str(cards.zone)) != obj.zone:
		return false
	## ("The top card of your library has plot.")
	if bool(cards.get("top", false)):
		var pile: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, obj.owner_id)
		if pile == null or pile.object_ids.is_empty() or int(pile.object_ids[0]) != obj.object_id:
			return false
	if cards.has("lacks") and (obj.definition as CardDefinition).kw().has(str(cards["lacks"])):
		return false
	return (cards.get("filter", {}) as Dictionary).is_empty() or Query._matches(obj, src, cards["filter"])


## Whether a card being cast (or a spell just cast) is one the text is about: "colorless spells you cast from your hand with mana value 7 or
## greater", "the first creature spell you cast each turn".
static func _spell_fits(engine: RulesEngine, obj: GameObject, sp: Dictionary, src: GameObject) -> bool:
	if (obj.definition as CardDefinition).is_land():
		return false
	var from: int = obj.cast_from if obj.zone == EngineEnums.ZoneId.STACK else obj.zone
	if sp.has("zones") and not (sp["zones"] as Array).any(func(z) -> bool: return Query._zone_id(str(z)) == from):
		return false
	if bool(sp.get("not_hand", false)) and from == EngineEnums.ZoneId.HAND:
		return false
	if bool(sp.get("my_turn", false)) and engine.state.active_player_id != obj.controller_id:
		return false
	if not (sp.get("filter", {}) as Dictionary).is_empty() and not Query._matches(obj, src, sp["filter"]):
		return false
	## "The first spell you cast each turn that mana from a Treasure was spent to cast": this one is counted already (RulesEngine._spell_extras)
	if sp.has("first_paid") and (obj.controller_id < 0 or int(engine.state.players[obj.controller_id].turn_facts.get("paid_" + str(sp["first_paid"]), 0)) > 1):
		return false
	if sp.has("first") and obj.controller_id >= 0:
		var f: Dictionary = sp["first"]
		var before := 0
		for types in engine.state.players[obj.controller_id].spells_this_turn:
			var ts := types as Array
			if (f.words as Array).all(func(w) -> bool: return ts.has(str(w))) and not (f.lacks as Array).any(func(w) -> bool: return ts.has(str(w))) \
					and ((f.any as Array).is_empty() or (f.any as Array).any(func(w) -> bool: return ts.has(str(w)))):
				before += 1
		## (this spell, once it has been cast, is one of them)
		if obj.zone == EngineEnums.ZoneId.STACK and bool(obj.marks.get("counted as cast", false)):
			before -= 1
		return before <= 0
	return true


## `kw` (what the card itself says) with what other cards give it. A keyword it has itself keeps its own cost; affinity adds up.
static func add_to(engine: RulesEngine, obj: GameObject, kw: Dictionary) -> Dictionary:
	var given := texts(engine, obj)
	if given.is_empty():
		return kw
	var out := kw.duplicate()
	for t in given:
		var frag := fragment(str(t))
		for k in frag:
			if frag[k] is Array and out.get(k) is Array:
				out[k] = (out[k] as Array) + (frag[k] as Array)
			elif not out.has(k):
				out[k] = frag[k]
	return out


# --- As a spell is cast -----------------------------------------------------------------------------------

## The spell was put on the stack: it keeps what it was given, and "the next spell you cast this turn has ..." is used up. Returns its
## given triggered abilities (cascade once for each time it was given, CR 702.85d).
static func on_cast(engine: RulesEngine, spell: GameObject) -> Array:
	var given := texts(engine, spell)
	for i in range(engine.state.next_spell_kw.size() - 1, -1, -1):
		var n: Dictionary = engine.state.next_spell_kw[i]
		if int(n.turn) != engine.state.turn_number or (int(n.pid) == spell.controller_id and not bool(n.spell.get("every", false)) and _spell_fits(engine, spell, n.spell, spell)):
			engine.state.next_spell_kw.remove_at(i)
	if given.is_empty():
		return []
	spell.marks["lent"] = given
	var out: Array = []
	for t in given:
		if str(t).get_slice(" ", 0) in TRIGGERS:
			out.append_array(_triggers_of(str(t)))
	return out


static func _triggers_of(text: String) -> Array:
	if not _abilities.has(text):
		var out: Array = []
		var d := OracleIr.new()._keyword_trigger(text)
		if not d.is_empty():
			d["ability_id"] = "lent_" + text.replace(" ", "_")
			d["text"] = text.substr(0, 1).to_upper() + text.substr(1)
			var ab: Ability = IrLoader.new()._ability_from(d)
			if ab != null:
				out.append(ab)
		_abilities[text] = out
	return _abilities[text]


# --- Until end of turn ------------------------------------------------------------------------------------

## LEND_KW: {texts, target | cards | next}.
static func run(engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	if p.has("next"):
		## ("The next spell they cast this turn has cascade": `who`)
		for seat in engine.executor._players_for(engine, entry, str(p.get("who", "CONTROLLER"))):
			for n in p["next"]:
				engine.state.next_spell_kw.append({"pid": int(seat), "turn": engine.state.turn_number, "spell": n, "texts": p["texts"]})
		return
	## "Whenever you cast an instant spell from your hand, it gains rebound": the spell that set it off, still on the stack.
	if bool(p.get("cast_spell", false)):
		var sp: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
		if sp != null and sp.zone == EngineEnums.ZoneId.STACK:
			sp.marks["lent"] = (sp.marks.get("lent", []) as Array) + (p["texts"] as Array)
		return
	var hit: Array = []
	if p.has("target"):
		var i := int(p["target"])
		if i >= 0 and i < entry.targets.size():
			hit.append(engine.state.objects.get(int(entry.targets[i])))
	else:
		var cards: Dictionary = p["cards"]
		var ref: GameObject = engine.executor._ref(entry, source)
		var z: Zone = engine.state.zones.get_zone(Query._zone_id(str(cards.zone)), entry.controller_id)
		for oid in (z.object_ids if z != null else []):
			var o: GameObject = engine.state.objects.get(oid)
			if o != null and ((cards.get("filter", {}) as Dictionary).is_empty() or Query._matches(o, ref, cards["filter"])):
				hit.append(o)
	for h in hit:
		if h is GameObject:
			var list: Array = ((h as GameObject).marks.get("lent_turn", []) as Array).duplicate()
			for t in p["texts"]:
				list.append({"turn": engine.state.turn_number, "text": str(t)})
			(h as GameObject).marks["lent_turn"] = list
