extends RefCounted
## CHOOSE_AS: what a permanent chooses as it enters (CR 614.12a) when it isn't a color, creature type, card name or player of its own effect kind.
##   {what: WORD | NUMBER | CARD_TYPE | LAND_TYPE | CREATURE_TYPE | WALKER_TYPE | COLOR | PERMANENT, among: [...], min, max, random, query, optional, anchor, secret}
## A word goes to marks.chosen_word (condition `chosen_word`, query `mv_parity: "$chosen"`), a number to marks.chosen_number (query `chosen_number`),
## a permanent to marks.chosen_object (static scope CHOSEN, PICK_OBJECT event CHOSEN), types to chosen_type, a color to chosen_color.
## Read by engine/cards/chosen_words.gd. No class_name: preload it (ChooseEffects).

const KINDS := ["CHOOSE_AS"]
const ASKS := {"WORD": "Choose one.", "NUMBER": "Choose a number.", "CARD_TYPE": "Choose a card type.", "LAND_TYPE": "Choose a land type.",
	"CREATURE_TYPE": "Choose a creature type.", "WALKER_TYPE": "Choose a planeswalker type.", "COLOR": "Choose a color.", "PERMANENT": "Choose a permanent."}
const HUES := {"W": "White", "U": "Blue", "B": "Black", "R": "Red", "G": "Green"}


static func handles(kind: String) -> bool:
	return kind in KINDS


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if source == null:
		return
	var what := str(fx.params.get("what", "WORD"))
	var pid := entry.controller_id
	var options: Array = []
	if what == "PERMANENT":
		for o in ex._each(engine, entry, source, fx.params.get("query", {})):
			options.append({"value": (o as GameObject).object_id, "label": ex._name_of(engine, (o as GameObject).object_id)})
		if options.is_empty():
			return
	elif what == "NUMBER" and not fx.params.has("among"):
		for i in range(int(fx.params.get("min", 0)), int(fx.params.get("max", 20)) + 1):
			options.append({"value": i, "label": str(i)})
	else:
		for w in fx.params.get("among", []):
			options.append({"value": w, "label": str(HUES.get(w, w)) if what == "COLOR" else str(w).left(1).to_upper() + str(w).substr(1),
				"detail": _says(source, str(w)) if bool(fx.params.get("anchor", false)) else ""})
	var got: Variant = null
	if bool(fx.params.get("random", false)):
		got = options[engine.state.rng.randi_range(0, options.size() - 1)]["value"]
	else:
		var ans := ex._ask(engine, entry, pid, "choose_as_%d" % entry.cursor, ASKS[what], options, bool(fx.params.get("optional", false)))
		if ans.s == "paused" or ans.s == "declined":
			return
		got = ans.value if ans.s == "picked" else _best(engine, pid, source, what, options)
	match what:
		"WORD":
			source.marks["chosen_word"] = str(got)
		"NUMBER":
			source.marks["chosen_number"] = int(got)
		"PERMANENT":
			source.marks["chosen_object"] = int(got)
		"COLOR":
			source.chosen_color = str(got)
		_:
			source.chosen_type = str(got)
	## ("secretly choose": nobody else is told)
	if bool(fx.params.get("secret", false)):
		ex._note(engine, pid, "%s: %s has chosen in secret." % [ex._name_of(engine, source.object_id), str(engine.state.players[pid].name)])
		return
	ex._note(engine, pid, "%s: %s." % [ex._name_of(engine, source.object_id), ex._name_of(engine, int(got)) if what == "PERMANENT" else str(HUES.get(got, got)) if what == "COLOR" else str(got)])


## What an anchor word's line says, for the choice screen.
static func _says(source: GameObject, word: String) -> String:
	if source.definition is CardDefinition:
		for l in (source.definition as CardDefinition).oracle_text.split("\n"):
			if str(l).begins_with("• %s — " % word):
				return str(l).substr(word.length() + 5)
	return ""


## The bot's pick: the type most of its own cards have (the rivals', for a choice that does harm), its strongest creature, a number that comes up often.
static func _best(engine: RulesEngine, pid: int, source: GameObject, what: String, options: Array) -> Variant:
	var text := (source.definition as CardDefinition).oracle_text.to_lower() if source.definition is CardDefinition else ""
	var harm := RegEx.create_from_string("can't (?:be )?cast|an opponent controls|have protection from the chosen|has phasing").search(text) != null
	match what:
		"NUMBER":
			for n in [2, 3, 1]:
				if options.any(func(o: Dictionary) -> bool: return int(o["value"]) == n):
					return n
		"CARD_TYPE", "LAND_TYPE", "CREATURE_TYPE", "WALKER_TYPE":
			var counts := {}
			for oid in engine.state.objects:
				var o: GameObject = engine.state.objects[oid]
				if o == null or not (o.definition is CardDefinition) or (o.owner_id != pid) != harm:
					continue
				for opt in options:
					if (o.definition as CardDefinition).type_line.to_lower().contains(str(opt["value"]).to_lower()):
						counts[opt["value"]] = int(counts.get(opt["value"], 0)) + 1
			if not counts.is_empty():
				var best: Array = counts.keys()
				best.sort_custom(func(a: String, b: String) -> bool: return int(counts[a]) > int(counts[b]))
				return best[0]
		"PERMANENT":
			var pick: Variant = options[0]["value"]
			var top := -1
			for opt in options:
				var c: GameObject = engine.state.objects.get(int(opt["value"]))
				var size := int(engine.state.layers.snapshot(engine.state, c).get("power", 0)) if c != null else 0
				if size > top:
					top = size
					pick = opt["value"]
			return pick
	return options[0]["value"]
