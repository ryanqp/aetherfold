extends RefCounted
## The fair: Attractions (CR 717, 701.51, 701.52) and stickers with their tickets (CR 123).
##
## Attractions. Each player's Attraction deck is a pile of its own (PlayerState.attraction_deck, face down; the top one first). It's what their deck
## list names, else one of each Attraction that's legal in Commander, shuffled the first time it's needed. "Open an Attraction" puts the top one onto the
## battlefield. At the beginning of their first main phase a player with an Attraction rolls a six-sided die and visits each one that has that number
## lit (CardDefinition.lights): its "Visit" ability triggers. One that would leave the battlefield for anywhere but exile goes to its owner's junkyard
## (PlayerState.junkyard) and is out of the game.
##   events: VISITED (about the Attraction), PRIZE (its prize was claimed), EV_DID with is.opened / is.visit_roll (n: what was rolled)
##
## Stickers. A player has three sticker sheets (chosen at random from the ones their deck names, else from all of them), each with three name
## stickers, three art stickers, two ability stickers and two power and toughness stickers. PlayerState.stickers holds them, one Dictionary each:
##   {id, kind: NAME | ART | ABILITY | PT, cost (tickets), word | text | p, t, sheet, on: the object it's on (0: still on its sheet), ts, at}
## It stays on a card in any public zone and comes off as the card goes to a hand or a library (`moved`). An ability sticker gives its ability and a
## power and toughness sticker sets base power and toughness, both as ContinuousEffects on the permanent; a name sticker adds its word to the
## name (`name_of`), which nothing copies.
##   event: EV_STICKER (objs: what it was put on; is: {name, art, ability, pt})
## No class_name: preload it (Fair).

const DiceEffects = preload("res://engine/abilities/dice_effects.gd")
const RuleWords = preload("res://engine/cards/rule_words.gd")

## The Attractions that are legal in Commander: an Attraction deck when the deck list has none.
const ATTRACTIONS := ["Balloon Stand", "Bounce Chamber", "Bumper Cars", "Clown Extruder", "Concession Stand", "Costume Shop", "Drop Tower", "Ferris Wheel",
	"Foam Weapons Kiosk", "Fortune Teller", "Hall of Mirrors", "Haunted House", "Information Booth", "Kiddie Coaster", "Merry-Go-Round", "Pick-a-Beeble",
	"Roller Coaster", "Spinny Ride", "Storybook Ride", "Swinging Ship", "Trash Bin", "Tunnel of Love"]
## Every sticker sheet.
const SHEETS := ["Ancestral Hot Dog Minotaur", "Carnival Elephant Meteor", "Contortionist Otter Storm", "Cool Fluffy Loxodon", "Cursed Firebreathing Yogurt",
	"Deep-Fried Plague Myr", "Demonic Tourist Laser", "Eldrazi Guacamole Tightrope", "Elemental Time Flamingo", "Eternal Acrobat Toast", "Familiar Beeble Mascot",
	"Geek Lotus Warrior", "Giant Mana Cake", "Goblin Coward Parade", "Happy Dead Squirrel", "Jetpack Death Seltzer", "Misunderstood Trapeze Elf",
	"Mystic Doom Sandwich", "Narrow-Minded Baloney Fireworks", "Night Brushwagg Ringmaster", "Notorious Sliver War", "Phyrexian Midway Bamboozle",
	"Playable Delusionary Hydra", "Primal Elder Kitty", "Sassy Gremlin Blood", "Slimy Burrito Illusion", "Snazzy Aether Homunculus", "Space Fungus Snickerdoodle",
	"Spooky Clown Mox", "Squid Fire Knight", "Squishy Sphinx Ninja", "Sticky Kavu Daredevil", "Trained Blessed Mind", "Trendy Circus Pirate",
	"Unassuming Gelatinous Serpent", "Unglued Pea-Brained Dinosaur", "Unhinged Beast Hunt", "Unique Charmed Pants", "Unsanctioned Ancient Juggler",
	"Unstable Robot Dragon", "Urza's Dark Cannonball", "Vampire Champion Fury", "Weird Angel Flame", "Werewolf Lightning Mage", "Wild Ogre Bupkis",
	"Wrinkly Monkey Shenanigans", "Yawgmoth Merfolk Soul", "Zombie Cheese Magician"]
const SHEETS_USED := 3
const VOWELS := "aeiouy"


## A card by name: from the match's own cards, else from the whole catalog.
static func _definition(engine: RulesEngine, card: String) -> CardDefinition:
	var d: CardDefinition = engine.cards.definition_for(card) if engine.cards != null else null
	if d != null:
		return d
	var row := CatalogSource.ScryfallWrap.new().find_by_name(card)
	if row.is_empty():
		return null
	var db := engine.cards
	if db == null:
		db = CardDatabase.new()
		db.setup(null)
	return db._from_row(row)


# --- Attractions ----------------------------------------------------------------------------------------------------------------------------------

static func is_attraction(d: Variant) -> bool:
	return d is CardDefinition and (d as CardDefinition).type_line.contains("Attraction")


## A player's Attraction deck, made ready the first time it's asked for.
static func deck(engine: RulesEngine, pid: int) -> Array:
	var p: PlayerState = engine.state.players[pid]
	if p.attractions_ready:
		return p.attraction_deck
	p.attractions_ready = true
	for card in (p.attraction_names if not p.attraction_names.is_empty() else ATTRACTIONS):
		var d := _definition(engine, str(card))
		if is_attraction(d):
			p.attraction_deck.append(d)
	if engine.state.rng != null:
		engine.state.rng.shuffle(p.attraction_deck)
	if p.attraction_names.is_empty():
		_note(engine, pid, "%s's deck list has no Attraction deck, so it's one of each Attraction (%d cards)." % [p.name, p.attraction_deck.size()])
	return p.attraction_deck


## (CR 701.51a) null when there is none left.
static func open(engine: RulesEngine, pid: int) -> GameObject:
	var pile := deck(engine, pid)
	if pile.is_empty():
		_note(engine, pid, "%s has no Attraction left to open." % engine.state.players[pid].name)
		return null
	var d: CardDefinition = pile.pop_front()
	var made: GameObject = engine.state.zones.create(pid, EngineEnums.ZoneId.BATTLEFIELD, {definition = d, controller_id = pid})
	if made == null:
		return null
	var ev := engine.state.log.append(EngineEnums.EventType.ZONE_CHANGE, pid, {from_id = 0, to_id = made.object_id, from_zone = EngineEnums.ZoneId.COMMAND,
		to_zone = EngineEnums.ZoneId.BATTLEFIELD, linked_from = 0, definition = d})
	ev.object_ids.append(made.object_id)
	_note(engine, pid, "%s opens %s." % [engine.state.players[pid].name, d.name])
	RulesEngine.Events.tell(engine, "EV_DID", {"player": pid, "objs": [made], "is": {"opened": true}})
	return made


static func _mine(engine: RulesEngine, pid: int) -> Array:
	var out: Array = []
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o != null and o.controller_id == pid and not o.face_down and is_attraction(o.definition):
			out.append(o)
	return out


## The beginning of a player's first main phase (CR 703.4g): they roll to visit. It doesn't use the stack; only when something lets them change
## what a die shows is it put there, so that can be asked.
static func main_phase(engine: RulesEngine, pid: int) -> void:
	if pid < 0 or pid >= engine.state.players.size() or _mine(engine, pid).is_empty():
		return
	if engine.state.spare_dice.has(pid) or (RuleWords.standing(engine.state, "adjust_roll") + RuleWords.standing(engine.state, "reroll")).any(func(pair: Array) -> bool: return (pair[0] as GameObject).controller_id == pid):
		var fx := AbilityEffect.new()
		fx.kind = &"ROLL_DIE"
		fx.params = {"sides": 6, "visit": true, "table": []}
		engine.put_synthetic(null, pid, [fx], {})
		return
	var rolls := DiceEffects.naturals(engine, pid, 6, 1)
	_note(engine, pid, "%s rolls to visit their Attractions: %d." % [engine.state.players[pid].name, int(rolls[0])])
	DiceEffects._tell(engine, pid, rolls, rolls, 6, int(rolls[0]))
	visit(engine, pid, int(rolls[0]))


## They rolled `result` to visit their Attractions (CR 701.52a).
static func visit(engine: RulesEngine, pid: int, result: int) -> void:
	engine.note_fact(pid, "visit_rolls")
	RulesEngine.Events.tell(engine, "EV_DID", {"player": pid, "n": result, "is": {"visit_roll": true}})
	## ("That creature phases out until you roll a 3 or less while rolling to visit your Attractions.")
	if result <= 3:
		for o in engine.state.objects.values():
			if (o as GameObject).phased_out and int((o as GameObject).marks.get("on a ride", -1)) == pid:
				back_in(engine, o)
	for a in _mine(engine, pid):
		var here := a as GameObject
		if (here.definition as CardDefinition).lights.has(result):
			engine.note_fact(pid, "visited")
			_note(engine, pid, "%s visits %s." % [engine.state.players[pid].name, (here.definition as CardDefinition).name])
			engine.triggers.fire_object_event(engine, "VISITED", here, engine.triggers._ctx_for(engine, here))
			## "For as long as that Attraction is on the battlefield, whenever you visit it, copy the exiled card. You may cast the copy ..." (Myra)
			for show in here.marks.get("sideshow", []):
				var card: GameObject = engine.state.objects.get(int((show as Dictionary)["card"]))
				if int((show as Dictionary)["by"]) != pid or card == null or card.zone != EngineEnums.ZoneId.EXILE:
					continue
				var copy := AbilityEffect.new()
				copy.kind = &"COPY_CARD"
				copy.params = {"cards": "WITH", "did_link": "copied"}
				var play := AbilityEffect.new()
				play.kind = &"CAST_EXILED"
				play.params = {"if_link": "copied"}
				engine.put_synthetic(here, pid, [copy, play], {})


## A permanent out on the Ferris Wheel phases in again, with what's attached to it.
static func back_in(engine: RulesEngine, o: GameObject) -> void:
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	var group: Array = [o]
	for x in engine.state.objects.values():
		if (x as GameObject).phased_out and (x as GameObject).attached_to == o.object_id:
			group.append(x)
	for g in group:
		(g as GameObject).phased_out = false
		(g as GameObject).marks.erase("on a ride")
		if not bf.object_ids.has((g as GameObject).object_id):
			bf.object_ids.append((g as GameObject).object_id)
	for g2 in group:
		engine.triggers.fire_object_event(engine, "PHASED_IN", g2, engine.triggers._ctx_for(engine, g2))


# --- Stickers -------------------------------------------------------------------------------------------------------------------------------------

## The stickers of a player's three sheets, made ready the first time they're asked for.
static func stickers(engine: RulesEngine, pid: int) -> Array:
	var p: PlayerState = engine.state.players[pid]
	if p.stickers_ready:
		return p.stickers
	p.stickers_ready = true
	var names: Array = Array(p.sheet_names) if not p.sheet_names.is_empty() else SHEETS.duplicate()
	if engine.state.rng != null:
		engine.state.rng.shuffle(names)
	var used: Array = []
	for card in names:
		var d := _definition(engine, str(card))
		if d == null or d.type_line != "Stickers":
			continue
		for st in on_sheet(d):
			st["id"] = "%d:%d" % [pid, p.stickers.size()]
			p.stickers.append(st)
		used.append(d.name)
		if used.size() >= SHEETS_USED:
			break
	_note(engine, pid, "%s's sticker sheets: %s." % [engine.state.players[pid].name, ", ".join(PackedStringArray(used))])
	return p.stickers


## What a sticker sheet holds. (Its name is its three name stickers.)
static func on_sheet(d: CardDefinition) -> Array:
	var out: Array = []
	## (three name stickers to a sheet: the four words of Ancestral Hot Dog Minotaur are "Ancestral", "Hot Dog" and "Minotaur")
	var words := Array(d.name.split(" ", false))
	if words.size() == 4:
		words = [words[0], "%s %s" % [words[1], words[2]], words[3]]
	for w in words:
		out.append({"kind": "NAME", "cost": 0, "word": str(w), "sheet": d.name, "on": 0, "ts": 0, "at": 0})
	for _i in 3:
		out.append({"kind": "ART", "cost": 0, "sheet": d.name, "on": 0, "ts": 0, "at": 0})
	for line in d.oracle_text.split("\n", false):
		var st := sticker_of(str(line))
		if not st.is_empty():
			st.merge({"sheet": d.name, "on": 0, "ts": 0, "at": 0})
			out.append(st)
	return out


## "{TK}{TK} — 1/5", "{TK}{TK}{TK} — Flying": a sticker with its ticket cost; {} for anything else.
static func sticker_of(line: String) -> Dictionary:
	var m := RegEx.create_from_string("^((?:\\{TK\\})+) — (.+)$").search(line.strip_edges())
	if m == null:
		return {}
	var cost := m.get_string(1).count("{TK}")
	var size := RegEx.create_from_string("^(\\d+)/(\\d+)$").search(m.get_string(2))
	if size != null:
		return {"kind": "PT", "cost": cost, "p": int(size.get_string(1)), "t": int(size.get_string(2))}
	return {"kind": "ABILITY", "cost": cost, "text": m.get_string(2)}


static var _gives: Dictionary = {}


## What an ability sticker gives: {keywords} for a list of keywords, else {text} (an ability to be read like any granted one).
static func gives(text: String) -> Dictionary:
	if not _gives.has(text):
		var d := CardDefinition.new()
		d.name = "~"
		d.type_line = "Creature"
		d.oracle_text = KeywordDb.tidy(text)
		var said := OracleIr.strip_ability_word(OracleIr.normalize(d).strip_edges())
		var plain := said.trim_suffix(".").to_lower()
		var kws: Array = ["Ward " + said.trim_suffix(".").substr(5)] if RegEx.create_from_string("^ward \\{\\d+\\}$").search(plain) != null else OracleIr.new()._keywords(plain)
		## ("Outlast {1}": a keyword with a cost of its own is given like a quoted ability)
		var priced := {}
		if kws.is_empty() and plain.begins_with("outlast "):
			KeywordLines._one(plain, priced)
		_gives[text] = {"keywords": kws} if not kws.is_empty() else ({"grant": priced} if not priced.is_empty() else {"text": said})
	return _gives[text]


## The stickers on something, the oldest first.
static func on(state: GameState, o: GameObject, kind: String = "") -> Array:
	var out: Array = []
	if o == null or state == null or not state.stickered:
		return out
	for p in state.players:
		for st in p.stickers:
			if int(st["on"]) == o.object_id and (kind == "" or str(st["kind"]) == kind):
				out.append(st)
	if out.size() > 1:
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["ts"]) < int(b["ts"]))
	return out


## (Query `stickered`: true, or one of the kinds)
static func has(o: GameObject, kind: String) -> bool:
	var st: Variant = o.game.get_ref() if o != null and o.game != null else null
	return st != null and not on(st, o, "" if kind == "true" else kind).is_empty()


## `st` is put on `o`: its tickets are paid (unless `free`), it does what it does, and whoever listens hears it.
static func place(engine: RulesEngine, pid: int, st: Dictionary, o: GameObject, free: bool = false, at: int = 0) -> void:
	if not free:
		engine.state.players[pid].tickets -= int(st["cost"])
	st["on"] = o.object_id
	st["at"] = at
	st["ts"] = engine.state.next_timestamp
	engine.state.next_timestamp += 1
	engine.state.stickered = true
	_bind(engine.state, st, o)
	engine.note_fact(pid, "stickers")
	_note(engine, pid, "%s puts a sticker on %s: %s." % [engine.state.players[pid].name, name_of(o), label(st)])
	RulesEngine.Events.tell(engine, "EV_STICKER", {"player": pid, "objs": [o], "is": {str(st["kind"]).to_lower(): true}, "watch": [] if o.zone == EngineEnums.ZoneId.BATTLEFIELD else [o]})


static func label(st: Dictionary) -> String:
	match str(st["kind"]):
		"NAME":
			return "the word \"%s\"" % str(st["word"])
		"ART":
			return "an art sticker"
		"PT":
			return "%d/%d" % [int(st["p"]), int(st["t"])]
	return str(st["text"])


## Ability stickers (layer 6) and power and toughness stickers (layer 7b) are lasting changes of the permanent, as old as the sticker on it.
static func _bind(state: GameState, st: Dictionary, o: GameObject) -> void:
	if o.zone != EngineEnums.ZoneId.BATTLEFIELD or not str(st["kind"]) in ["ABILITY", "PT"]:
		return
	var fx := ContinuousEffect.new()
	fx.until_eot = false
	fx.object_ids = [o.object_id]
	fx.source_id = o.object_id
	fx.controller_id = o.controller_id
	fx.timestamp = int(st["ts"])
	if str(st["kind"]) == "PT":
		fx.sets_power = true
		fx.set_power = int(st["p"])
		fx.sets_toughness = true
		fx.set_toughness = int(st["t"])
	else:
		_give(fx, str(st["text"]), o)
	state.effects.append(fx)


static func _give(fx: ContinuousEffect, text: String, o: GameObject) -> void:
	var what := gives(text)
	for kw in what.get("keywords", []):
		fx.add_keywords.append(str(kw))
	if what.has("text"):
		fx.add_abilities.append_array(LayerManager.granted_abilities(str(what["text"]), o))
	if what.has("grant"):
		var ab := Ability.new()
		ab.ability_id = StringName("sticker_%d" % absi(text.hash()))
		ab.kind = &"STATIC"
		ab.text = text
		ab.static_spec = {"scope": "SELF", "grant_kw": what["grant"]}
		fx.add_abilities.append(ab)


## "~ has all abilities of ability stickers on other permanents you own and cards in your graveyard" (static `sticker_abilities`: OTHERS, or SELF:
## the ones on ~, for what it equips): looked at again whenever state-based actions are.
static func relend(state: GameState) -> void:
	var loans: Array = []
	for pair in RuleWords.standing(state, "sticker_abilities"):
		var src: GameObject = pair[0]
		var spec: Dictionary = pair[1]
		var to: GameObject = state.objects.get(src.attached_to) if str(spec.get("scope", "")) == "EQUIPPED" else src
		if to == null or to.zone != EngineEnums.ZoneId.BATTLEFIELD:
			continue
		for p in state.players:
			for st in p.stickers:
				var o: GameObject = state.objects.get(int(st["on"])) if str(st["kind"]) == "ABILITY" else null
				if o == null:
					continue
				if o == src if str(spec["sticker_abilities"]) == "SELF" else (o != src and o.owner_id == src.controller_id and o.zone in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.GRAVEYARD]):
					loans.append([src, to, st])
	var now := str(loans.map(func(l: Array) -> String: return "%d>%d:%s" % [(l[0] as GameObject).object_id, (l[1] as GameObject).object_id, str((l[2] as Dictionary)["id"])]))
	if now == state.sticker_loans or (loans.is_empty() and state.sticker_loans == ""):
		return
	state.sticker_loans = now
	state.effects = state.effects.filter(func(e: Variant) -> bool: return not (e is ContinuousEffect and (e as ContinuousEffect).on_loan))
	for l in loans:
		var fx := ContinuousEffect.new()
		fx.until_eot = false
		fx.on_loan = true
		fx.object_ids = [(l[1] as GameObject).object_id]
		fx.source_id = (l[0] as GameObject).object_id
		fx.controller_id = (l[0] as GameObject).controller_id
		fx.timestamp = (l[0] as GameObject).timestamp
		_give(fx, str((l[2] as Dictionary)["text"]), l[1])
		state.effects.append(fx)


## A card moved: its stickers go with it, or back to their sheets (a hand or a library, or a token that's gone: `now` is null).
static func moved(state: GameState, old: GameObject, now: GameObject) -> void:
	for st in on(state, old):
		if now == null or now.zone in [EngineEnums.ZoneId.HAND, EngineEnums.ZoneId.LIBRARY]:
			st["on"] = 0
			continue
		st["on"] = now.object_id
		st["ts"] = state.next_timestamp
		state.next_timestamp += 1
		_bind(state, st, now)


## The abilities its ability stickers give a card that isn't on the battlefield ("You may cast ~ from your graveyard by paying 2 life ...").
static func abilities_off(o: GameObject) -> Array:
	var out: Array = []
	var st: Variant = o.game.get_ref() if o != null and o.game != null else null
	if st == null or not (st as GameState).stickered:
		return out
	for s in on(st, o, "ABILITY"):
		var what := gives(str(s["text"]))
		if what.has("text"):
			out.append_array(LayerManager.granted_abilities(str(what["text"]), o))
	return out


## The name of a permanent or card, with the words its name stickers add (CR 123.6a). "_____" isn't a word: a sticker goes over it.
static func name_of(o: GameObject) -> String:
	if o == null or not (o.definition is CardDefinition) or o.face_down:
		return ""
	var plain := (o.definition as CardDefinition).name
	var st: Variant = o.game.get_ref() if o.game != null else null
	if st == null or not (st as GameState).stickered:
		return plain
	plain = str(o.marks.get("named", plain))
	## 'Enchanted creature ... is a Citizen creature with base power and toughness 1/1 named Legitimate Businessperson.'
	for pair in RuleWords.standing(st, "host_name"):
		if (pair[0] as GameObject).attached_to == o.object_id and o.object_id != 0:
			var chosen := (pair[0] as GameObject).chosen_name
			plain = str(pair[1]["host_name"]) if str(pair[1]["host_name"]) != "$chosen" else (chosen if chosen != "" else plain)
	var words := Array(plain.split(" ", false))
	for s in on(st, o, "NAME"):
		var at := clampi(int(s["at"]), 0, words.size())
		if at < words.size() and is_blank(str(words[at])):
			words[at] = str(words[at]).replace("_____", str(s["word"]))
		else:
			words.insert(at, str(s["word"]))
	return " ".join(PackedStringArray(words))


static func is_blank(word: String) -> bool:
	return word.contains("_____")


## Where a word can go in that name: over the first blank, else before, between or after the words.
static func spots(o: GameObject) -> Array:
	var words := name_of(o).split(" ", false)
	for i in words.size():
		if is_blank(words[i]):
			return [i]
	return range(words.size() + 1)


# --- What cards ask about stickers -----------------------------------------------------------------------------------------------------------------

static func unique_vowels(word: String) -> int:
	var seen := {}
	for c in word.to_lower():
		if VOWELS.contains(c):
			seen[c] = true
	return seen.size()


static func letters(word: String) -> int:
	var n := 0
	for c in word.to_lower():
		if c >= "a" and c <= "z":
			n += 1
	return n


## {"expr": "STICKERS", "of": VOWELS (on the one just put there: `word`) | LETTER {letter} (in the name stickers on ~) | NAMES {min, max: letters, starts:
## true: with the letter chosen for ~} | POWER | TOUGHNESS (of the stickers on permanents that player controls) | TYPE_LINE (how many supertypes, card
## types and subtypes ~ has)}
static func amount(state: GameState, source: GameObject, pid: int, p: Dictionary, word: String) -> int:
	match str(p.get("of", "")):
		"VOWELS":
			return unique_vowels(word)
		"TYPE_LINE":
			return _kinds(state, source)
		"LETTER":
			var found := 0
			for s in on(state, source, "NAME"):
				found += str(s["word"]).to_lower().count(str(p["letter"]))
			return found
		"NAMES":
			var n := 0
			for s2 in on(state, source, "NAME"):
				var w := str(s2["word"])
				if letters(w) >= int(p.get("min", 0)) and letters(w) <= int(p.get("max", 99)) and (not bool(p.get("starts", false)) \
						or w.to_lower().begins_with(str(source.marks.get("letter", "?")))):
					n += 1
			return n
		"POWER", "TOUGHNESS":
			var sum := 0
			for q in state.players:
				for s3 in q.stickers:
					var o: GameObject = state.objects.get(int(s3["on"]))
					if str(s3["kind"]) == "PT" and o != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD and o.controller_id == pid:
						sum += int(s3["p" if str(p["of"]) == "POWER" else "t"])
			return sum
	return 0


static func _kinds(state: GameState, o: GameObject) -> int:
	if o == null or not (o.definition is CardDefinition):
		return 0
	var line_now: String = state.layers.line_now(state, o) if state.layers != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD else (o.definition as CardDefinition).type_line
	var parts := line_now.split("—")
	var n := parts[0].split(" ", false).size()
	if parts.size() < 2:
		return n
	## (every creature type, for a changeling)
	var eng: RulesEngine = state.engine.get_ref() as RulesEngine if state.engine != null else null
	if eng != null and eng.has_keyword(o, "Changeling"):
		return n + SubtypeDb.creature_types() + _subtypes(parts[1]).filter(func(w: String) -> bool: return not SubtypeDb.is_creature_type(w)).size()
	return n + _subtypes(parts[1]).size()


static func _subtypes(words: String) -> Array:
	return Array(words.replace("Time Lord", "Time_Lord").split(" ", false)).map(func(w: String) -> String: return w.replace("_", " "))


static func _note(engine: RulesEngine, pid: int, text: String) -> void:
	engine.state.log.append(EngineEnums.EventType.NOTE, pid, {text = text})
