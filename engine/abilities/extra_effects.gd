extends RefCounted
## Effects ExtraWords writes:
##   CHANGE_TEXT       {target, kinds ["color", "land", "creature"], to, but, duration}: every instance of one word becomes another (CR 612).
##                     You choose the word and what it becomes (`to`: always that; `but`: not that). A spell's text changes too.
##   REDISTRIBUTE_LIFE {}: each player ends up with one of the players' life totals, as you choose
##   MAKE_FORETOLD     {target | trigger_object | self | hand}: exiled face down; it becomes foretold (CR 702.143e). `hand`: a card you choose from
##                     your hand, its foretell cost its mana cost less `less`
##   ONE_AT_RANDOM     {slots, n, act DESTROY | RETURN, rest LIBRARY_BOTTOM}: `n` of those targets, picked by chance; `rest` goes for the others
##   REORDER_GRAVEYARD {random}: your graveyard in the order you say (index 0 is its top card)
##   RANDOM_COUNTER_KIND {kinds}: a counter on this permanent of one of the kinds it doesn't have yet
##   DISCARD_SOME_RANDOM {tally}: you say how many, chance says which
##   DEFEATED          {}: a Siege's own ability (CR 310.11b, engine/combat/attack_targets.gd)
## No class_name: preload it (ExtraEffects).

const KINDS := ["CHANGE_TEXT", "REDISTRIBUTE_LIFE", "MAKE_FORETOLD", "ONE_AT_RANDOM", "REORDER_GRAVEYARD", "RANDOM_COUNTER_KIND", "DISCARD_SOME_RANDOM", "DEFEATED"]
const COLORS := ["white", "blue", "black", "red", "green"]
const BASICS := ["Plains", "Island", "Swamp", "Mountain", "Forest"]


static func handles(kind: String) -> bool:
	return KINDS.has(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	match str(fx.kind):
		"CHANGE_TEXT":
			_change_text(ex, engine, entry, fx.params)
		"REDISTRIBUTE_LIFE":
			_redistribute(ex, engine, entry, source)
		"MAKE_FORETOLD":
			_foretold(ex, engine, entry, source, fx)
		"ONE_AT_RANDOM":
			_one_at_random(ex, engine, entry, source, fx.params)
		"DEFEATED":
			RulesEngine.AttackTargets.defeated(ex, engine, entry)
		"REORDER_GRAVEYARD":
			_reorder(ex, engine, entry, bool(fx.params.get("random", false)))
		"RANDOM_COUNTER_KIND":
			var free: Array = (fx.params["kinds"] as Array).filter(func(k: Variant) -> bool: return source != null and int(source.counters.get(str(k), 0)) == 0)
			if not free.is_empty():
				AbilityExecutor.SpareEffects._do(ex, engine, entry, source, "PUT_COUNTER", {"self": true, "name": str(free[engine.state.rng.randi_range(0, free.size() - 1)]), "n": 1})
		"DISCARD_SOME_RANDOM":
			var held: int = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, entry.controller_id).object_ids.size()
			var ans := ex._ask(engine, entry, entry.controller_id, "some_%d" % entry.cursor, "Discard how many cards at random?",
				range(held + 1).map(func(k: int) -> Dictionary: return {"value": k, "label": str(k)}))
			if ans.s != "paused" and held > 0:
				var many := int(ans.value) if ans.s == "picked" else (0 if ans.s == "declined" else held)
				if many > 0:
					AbilityExecutor.SpareEffects._do(ex, engine, entry, source, "DISCARD", {"n": many, "random": true, "who": "CONTROLLER"})


# --- Words in the text (CR 612) ----------------------------------------------------------------------------------------------------------

static func _change_text(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	var slot := int(p.get("target", 0))
	var tid := int(entry.targets[slot]) if slot < entry.targets.size() else TargetingManager.NO_TARGET
	var spell := AbilityExecutor.StackEffects.on_stack(engine, tid)
	var obj: GameObject = engine.state.objects.get(spell.object_id if spell != null else tid)
	if obj == null or not (obj.definition is CardDefinition) or obj.face_down:
		return
	var own := obj.definition as CardDefinition
	var found := words_in(own, p.get("kinds", []))
	if found.is_empty():
		engine.state.log.append(EngineEnums.EventType.NOTE, entry.controller_id, {"text": "%s has no such word in its text." % own.name})
		return
	var from := str(found[0])
	var link := "word_%d" % entry.cursor
	if found.size() > 1:
		var ans := ex._ask(engine, entry, entry.controller_id, link + "_from", "Which word of %s changes?" % own.name, _options(found))
		if ans.s == "paused":
			return
		if ans.s == "picked":
			from = str(ans.value)
	var to := str(p.get("to", ""))
	if to == "":
		var others: Array = COLORS if COLORS.has(from) else (BASICS if BASICS.has(from) else [])
		if others.is_empty():
			others = ex._creature_types(engine, entry.controller_id, obj).map(func(o: Dictionary) -> String: return str(o["value"]))
		others = others.filter(func(w: Variant) -> bool: return str(w) != from and str(w) != str(p.get("but", "")))
		if others.is_empty():
			return
		to = str(others[0])
		var into := ex._ask(engine, entry, entry.controller_id, link + "_to", "What does \"%s\" become?" % from, _options(others))
		if into.s == "paused":
			return
		if into.s == "picked":
			to = str(into.value)
	var said := reworded(engine, own, from, to)
	if spell != null:
		obj.marks["enters_as"] = said
		obj.marks["enters_as_eot"] = str(p.get("duration", "")) == "END_OF_TURN"
		if obj.printed_def == null:
			obj.printed_def = own
		_reread(spell, own, said)
	elif str(p.get("duration", "")) == "END_OF_TURN":
		if not obj.marks.has("copy_revert"):
			obj.marks["copy_revert"] = own
			obj.marks.erase("copy_until")
			obj.marks.erase("copy_lasts")
	if obj.printed_def == null:
		obj.printed_def = own
	obj.definition = said
	ZoneManager.Rooms.settle(obj)
	engine.state.log.append(EngineEnums.EventType.NOTE, entry.controller_id, {"text": "%s: \"%s\" becomes \"%s\"." % [own.name, from, to]})
	engine.sba.check(engine)


static func _options(words: Array) -> Array:
	return words.map(func(w: Variant) -> Dictionary: return {"value": str(w), "label": str(w).left(1).to_upper() + str(w).substr(1)})


## A spell on the stack does what its text says now; its targets stay (CR 612.3).
static func _reread(spell: StackEntry, own: CardDefinition, said: CardDefinition) -> void:
	var was := own.spell_ability()
	var now := said.spell_ability()
	if was == null or now == null or now.effects.size() != spell.effects.size() or now.targets.size() != spell.target_slots.size():
		return
	spell.effects = now.effects.duplicate()
	spell.target_slots = now.targets.duplicate(true)


## The color words, basic land types and creature types a card's text and type line use, whichever of these are asked for.
static func words_in(def: CardDefinition, kinds: Array) -> Array:
	var out: Array = []
	var text := (OracleIr.normalize(def) + "\n" + def.type_line).to_lower()
	if kinds.has("color"):
		for c in COLORS:
			if _pattern(c).search(text) != null:
				out.append(c)
	if kinds.has("land"):
		for b in BASICS:
			if _pattern(b).search(text) != null:
				out.append(b)
	if kinds.has("creature"):
		for w in RegEx.create_from_string("[a-z][a-z'-]+").search_all(text):
			var kind := SubtypeDb.canonical((w as RegExMatch).get_string().trim_prefix("non-"))
			if kind != "" and SubtypeDb.is_creature_type(kind) and not out.has(kind):
				out.append(kind)
	return out


static func _pattern(word: String) -> RegEx:
	return RegEx.create_from_string("(?i)\\b(non-?)?(%s)(walk|cycling)?\\b" % "|".join(PackedStringArray(_forms(word))))


## "Elf", "Elves"
static func _forms(word: String) -> Array:
	return [word] if COLORS.has(word) or word == "Plains" else [plural(word), word]


static func plural(kind: String) -> String:
	if kind == "Plains":
		return kind
	for w in SubtypeDb.IRREGULAR:
		if str(SubtypeDb.IRREGULAR[w]) == kind:
			return str(w).left(1).to_upper() + str(w).substr(1)
	if kind.ends_with("y") and not kind.ends_with("ey") and not kind.ends_with("ay"):
		return kind.trim_suffix("y") + "ies"
	return kind + ("es" if RegEx.create_from_string("(?:s|x|ch|sh)$").search(kind) != null else "s")


## The card with every instance of one word changed to another: its rules text and its type line, never its name (CR 612.2).
static func reworded(engine: RulesEngine, own: CardDefinition, from: String, to: String) -> CardDefinition:
	var d := own.copy_def()
	d.oracle_text = _swap(OracleIr.normalize(own).replace("~", own.name), from, to)
	d.type_line = _swap(own.type_line, from, to)
	var words := PackedStringArray()
	for k in own.keywords:
		words.append(_swap(str(k), from, to))
	d.keywords = words
	d.abilities = engine.cards._read_oracle(d)
	if d.is_land():
		var have := d.abilities.map(func(a: Ability) -> StringName: return a.ability_id)
		for a in engine.cards._infer_basic_mana(d):
			if not have.has((a as Ability).ability_id):
				d.abilities.push_front(a)
	return d


static func _swap(text: String, from: String, to: String) -> String:
	var out := ""
	var at := 0
	for hit in _pattern(from).search_all(text):
		var m := hit as RegExMatch
		var was := m.get_string(2)
		## ("Plains" is one or many: many unless something before it says there's one)
		var many := was.to_lower() != from.to_lower() or (from == "Plains" and m.get_string(3) == "" and RegEx.create_from_string(
			"(?i)(?:\\b(?:an?|target|another|each|every|basic|per|enchanted|that|this|or)|—) ?$").search(text.left(m.get_start())) == null)
		var now := plural(to) if many and not COLORS.has(to) else to
		now = now.left(1).to_upper() + now.substr(1) if was.left(1) == was.left(1).to_upper() else now.to_lower()
		if m.get_string(3) != "" or m.get_string(1) == "non":
			now = now.to_lower() if was == was.to_lower() else now
		out += text.substr(at, m.get_start() - at) + m.get_string(1) + now + m.get_string(3)
		at = m.get_end()
	out += text.substr(at)
	## "an Island" -> "a Swamp"
	out = RegEx.create_from_string("\\b([Aa])n (?=[Pp]lains|[Ss]wamp|[Mm]ountain|[Ff]orest)").sub(out, "$1 ", true)
	return RegEx.create_from_string("\\b([Aa]) (?=[Ii]sland|[Ee]l(?:f|k)|[Oo](?:gre|rc|oze))").sub(out, "$1n ", true)


# --- Players and cards -------------------------------------------------------------------------------------------------------------------

static func _redistribute(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	var seats: Array = []
	for k in engine.state.players.size():
		var pid := (entry.controller_id + k) % engine.state.players.size()
		if not engine.state.players[pid].lost:
			seats.append(pid)
	var left: Array = seats.map(func(s: int) -> int: return engine.state.players[s].life)
	left.sort_custom(func(a: int, b: int) -> bool: return a > b)
	var gets := {}
	for i in seats.size():
		var pick: int = left[0]
		if i < seats.size() - 1:
			var ans := ex._ask(engine, entry, entry.controller_id, "life_%d" % i, "Which life total does %s get?" % ("you" if seats[i] == entry.controller_id else engine.state.players[seats[i]].name),
				left.map(func(n: int) -> Dictionary: return {"value": n, "label": "%d life" % n}))
			if ans.s == "paused":
				return
			if ans.s == "picked":
				pick = int(ans.value)
		left.erase(pick)
		gets[seats[i]] = pick
	for s in gets:
		if engine.state.players[s].life != int(gets[s]):
			AbilityExecutor.SpareEffects._do(ex, engine, entry, source, "SET_LIFE", {"n": int(gets[s]), "who": "PID_%d" % s})


## "protection from each of that creature's colors": the colors of what this ability is about, as it's given ("" when it has none).
static func hued(engine: RulesEngine, entry: StackEntry, kw: String) -> String:
	if RegEx.create_from_string("from each of (?:that|the exiled) (?:creature|permanent|spell)'s colors$").search(kw) == null:
		return kw
	var ids: Array = entry.targets.filter(func(t: Variant) -> bool: return int(t) > 0 and int(t) < TargetingManager.PLAYER_ID_BASE)
	ids.append(int(entry.ctx.get("object_id", 0)))
	var about: GameObject = engine.state.objects.get(int(ids[0]))
	## (it has moved since: exiled by the same ability)
	if about == null:
		for o in engine.state.objects.values():
			if o is GameObject and (o as GameObject).linked_from == int(ids[0]):
				about = o
	if about == null:
		return ""
	var said: Array = Array(about.colors_now()).map(func(h: Variant) -> String: return str({"W": "white", "U": "blue", "B": "black", "R": "red", "G": "green"}.get(str(h), "")))
	return "" if said.is_empty() else "Protection from " + " and from ".join(PackedStringArray(said))


static func _one_at_random(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var there: Array = (p["slots"] as Array).filter(func(s: Variant) -> bool: return int(s) < entry.targets.size() and engine.state.objects.has(int(entry.targets[int(s)])))
	var picked: Array = []
	while picked.size() < int(p.get("n", 1)) and not there.is_empty():
		var one: int = there[engine.state.rng.randi_range(0, there.size() - 1)]
		there.erase(one)
		picked.append(one)
	for s in picked:
		if str(p["act"]) == "RETURN":
			AbilityExecutor.SpareEffects._do(ex, engine, entry, source, "RETURN_FROM_GRAVEYARD", {"target": int(s), "to": "BATTLEFIELD"})
		else:
			AbilityExecutor.SpareEffects._do(ex, engine, entry, source, str(p["act"]), {"target": int(s)})
	if str(p.get("rest", "")) == "LIBRARY_BOTTOM":
		for s in there:
			var left: GameObject = engine.state.objects[int(entry.targets[int(s)])]
			engine.put_library_bottom(left.object_id, left.owner_id)


static func _reorder(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, by_chance: bool) -> void:
	var yard: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, entry.controller_id)
	if by_chance:
		engine.state.rng.shuffle(yard.object_ids)
		return
	var left: Array = Array(yard.object_ids).duplicate()
	var said: Array = []
	while left.size() > 1:
		var ans := ex._ask(engine, entry, entry.controller_id, "yard_%d_%d" % [entry.cursor, said.size()],
			"Reorder your graveyard: which card is %s? (Decline to leave the rest as they are.)" % ("on top" if said.is_empty() else "next"),
			left.map(func(id: Variant) -> Dictionary: return ex._card_option(engine, int(id))), true)
		if ans.s == "paused":
			return
		if ans.s != "picked":
			break
		said.append(int(ans.value))
		left.erase(int(ans.value))
	yard.object_ids.assign(said + left)


static func _foretold(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var those: Array = []
	if bool(fx.params.get("hand", false)):
		var held: Array = Array(engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, entry.controller_id).object_ids).duplicate()
		if held.is_empty():
			return
		var ans := ex._ask(engine, entry, entry.controller_id, "foretell_%d" % entry.cursor, "Exile which card face down? It becomes foretold.",
			held.map(func(id: Variant) -> Dictionary: return ex._card_option(engine, int(id))))
		if ans.s == "paused":
			return
		those = [engine.state.objects.get(int(ans.value) if ans.s == "picked" else int(held[0]))]
	else:
		those = ex._affected(engine, entry, source, fx)
	for o in those:
		var card := o as GameObject
		var kw := (card.definition as CardDefinition).kw() if card.definition is CardDefinition else {}
		var gone: GameObject = engine.state.zones.move(card.object_id, EngineEnums.ZoneId.EXILE, card.owner_id)
		if gone == null:
			continue
		gone.marks["foretell_cost"] = str(kw.get("foretell", (gone.definition as CardDefinition).mana_cost))
		if fx.params.has("less"):
			gone.marks["foretell_cost"] = ManaCost.parse((gone.definition as CardDefinition).mana_cost).less(int(fx.params["less"])).to_text()
		gone.exile_cast = "foretell"
		## (face down: only its owner may look at it, CR 702.143a)
		gone.face_down = true
		gone.foretold_turn = engine.state.turn_number
