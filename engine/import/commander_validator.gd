class_name CommanderValidator
extends RefCounted

const WORD_NUM := {
	"one": 1, "two": 2, "three": 3, "four": 4, "five": 5,
	"six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
}


## "A deck with this commander can have Angel cards of any color identity and any basic land cards." (Rulebreaker): {"kinds": [words a card has to be
## all of, ...], "basics" | "lands": true, "mv_min", "no_limit": true}; {} for a line that isn't one.
static func deck_rule(line: String) -> Dictionary:
	var low := line.to_lower().strip_edges().trim_suffix(".").trim_prefix("rulebreaker — ")
	if low.ends_with(" has no maximum deck size") and low.begins_with("a deck with this commander"):
		return {"no_limit": true}
	## (Tolabow: `one_color` = the types of card that may bring in one more color, the same for all of them)
	var more := RegEx.create_from_string("^if .+ is your commander, the color identity of ([a-z]+) and ([a-z]+) cards in your deck can include one color of your choice not in your commander's color identity, and your deck can have any basic land cards$").search(low)
	if more != null:
		return {"basics": true, "one_color": [more.get_string(1), more.get_string(2)]}
	## "If ~ is your commander, choose a color before the game begins. ~ is the chosen color." (its color identity then, CR 903.4)
	if RegEx.create_from_string("if .+ is your commander, choose a color before the game begins\\. .+ is the chosen color$").search(low) != null:
		return {"own_hue": true}
	var m := RegEx.create_from_string("^a deck with this commander can have (.+)$").search(low)
	if m == null:
		return {}
	if m.get_string(1) == "any land cards":
		return {"lands": true}
	m = RegEx.create_from_string("^([a-z ]+?) cards(?: with mana value (\\d+) or greater)? of any color identity and any basic land cards$").search(m.get_string(1))
	if m == null:
		return {}
	var out := {"basics": true, "kinds": []}
	for kind in m.get_string(1).split(" and "):
		(out["kinds"] as Array).append(Array(kind.strip_edges().split(" ", false)))
	if m.get_string(2) != "":
		out["mv_min"] = int(m.get_string(2))
	return out


static func _of_types(row: Dictionary, rule: Dictionary) -> bool:
	var line := str(row.get("type_line", "")).to_lower()
	return (rule["one_color"] as Array).any(func(w: Variant) -> bool: return line.contains(str(w)))


static func _beyond(row: Dictionary, allowed: Variant) -> Array:
	return Array(row.get("color_identity", [])).map(func(c: Variant) -> String: return str(c)).filter(func(c: String) -> bool: return not c in allowed)


## "one color of your choice not in your commander's color identity": the one most of the deck's cards need.
## The color a deck needs from a commander that is the color you choose: the one outside of `allowed` that most cards bring in ("W" when none does).
static func hue_needed(rows: Array, allowed: PackedStringArray) -> String:
	var votes := {}
	for row in rows:
		for c in _beyond(row, allowed):
			votes[c] = int(votes.get(c, 0)) + 1
	var best := ""
	for c in ["W", "U", "B", "R", "G"]:
		if int(votes.get(c, 0)) > int(votes.get(best, 0)):
			best = c
	if best == "":
		for c in ["W", "U", "B", "R", "G"]:
			if best == "" and not c in allowed:
				best = c
	return best


static func _choose_hue(rule: Dictionary, deck_rows: Array, allowed: PackedStringArray) -> void:
	var votes := {}
	for row in deck_rows:
		if _of_types(row, rule):
			var out := _beyond(row, allowed)
			if out.size() == 1:
				votes[out[0]] = int(votes.get(out[0], 0)) + 1
	rule["allowed"] = allowed
	for c in votes:
		if not rule.has("hue") or int(votes[c]) > int(votes[rule["hue"]]):
			rule["hue"] = c


## Whether one of the commanders' own rules lets that card be of any color identity.
func _rule_allows(row: Dictionary, rules: Array) -> bool:
	var words := Array(str(row.get("type_line", "")).to_lower().replace("—", " ").split(" ", false))
	for r in rules:
		var rule: Dictionary = r
		if bool(rule.get("lands", false)) and words.has("land"):
			return true
		if bool(rule.get("basics", false)) and words.has("land") and words.has("basic"):
			return true
		if rule.has("one_color"):
			if _of_types(row, rule) and _beyond(row, rule["allowed"]) == [str(rule.get("hue", ""))]:
				return true
			continue
		if float(row.get("cmc", 0)) >= float(rule.get("mv_min", 0)) \
				and (rule.get("kinds", []) as Array).any(func(all: Array) -> bool: return all.all(func(w: String) -> bool: return words.has(w))):
			return true
	return false


func validate(deck: NormalizedDeck, rows: Dictionary, unresolved: PackedStringArray = PackedStringArray()) -> Dictionary:
	var errors := PackedStringArray()
	var warnings := PackedStringArray()
	## An Attraction deck and sticker sheets are apart from the deck (CR 717.3, 123.2): ten or more, each a different card.
	var aside := {"Attractions": 0, "sticker sheets": 0}
	for held in deck.mainboard:
		var kind := str((rows.get(str((held as Dictionary).get("name", "")), {}) as Dictionary).get("type_line", ""))
		if kind.contains("Attraction"):
			aside["Attractions"] += int((held as Dictionary).get("quantity", 1))
		elif kind == "Stickers":
			aside["sticker sheets"] += int((held as Dictionary).get("quantity", 1))
	for what in aside:
		if int(aside[what]) > 0 and int(aside[what]) < 10:
			warnings.append("Only %d %s: a deck that uses them needs at least 10." % [int(aside[what]), what])
	var total := deck.total_cards() - int(aside["Attractions"]) - int(aside["sticker sheets"])
	var rules: Array = []
	for lead in deck.commanders:
		for text in _text_lines(rows.get(str((lead as Dictionary).get("name", "")), {})):
			if not deck_rule(text).is_empty():
				rules.append(deck_rule(text))
	var no_limit := rules.any(func(r: Dictionary) -> bool: return bool(r.get("no_limit", false)))
	if total < 100:
		var need := 100 - total
		errors.append("Deck contains %d cards including commander. Add %d card%s." % [total, need, "s" if need != 1 else ""])
	elif total > 100 and not no_limit:
		errors.append("Deck contains %d cards. Commander decks must contain exactly 100 cards." % total)
	if deck.commanders.is_empty():
		errors.append("No commander found.")
	var cmd_rows: Array = []
	for e in deck.commanders:
		var n := str(e.get("name", ""))
		var row: Dictionary = rows.get(n, {})
		if row.is_empty():
			errors.append("Commander could not be resolved: %s" % n)
			continue
		cmd_rows.append(row)
		if not _can_be_commander(row) and not _is_background(row):
			errors.append("%s is not a legal commander." % n)
	if cmd_rows.size() > 2:
		errors.append("Too many commanders (%d)." % cmd_rows.size())
	elif cmd_rows.size() == 2 and not _pair_legal(cmd_rows[0], cmd_rows[1]):
		errors.append("These two cards are not a legal commander pair (Partner / Partner With / Background).")
	var allowed_ci: PackedStringArray = PackedStringArray()
	for cr in cmd_rows:
		for c in cr.get("color_identity", []):
			var cs := str(c)
			if not cs in allowed_ci:
				allowed_ci.append(cs)
	for own in rules:
		if (own as Dictionary).has("own_hue"):
			var hue := hue_needed(deck.mainboard.map(func(e: Variant) -> Dictionary: return rows.get(str((e as Dictionary).get("name", "")), {})), allowed_ci)
			if hue != "":
				allowed_ci.append(hue)
		if (own as Dictionary).has("one_color"):
			_choose_hue(own, deck.mainboard.map(func(e: Variant) -> Dictionary: return rows.get(str((e as Dictionary).get("name", "")), {})), allowed_ci)
	var copies := {}
	for e2 in deck.mainboard:
		var n2 := str(e2.get("name", ""))
		var q := int(e2.get("quantity", 1))
		copies[n2] = int(copies.get(n2, 0)) + q
		var row2: Dictionary = rows.get(n2, {})
		if row2.is_empty():
			continue
		if not bool(row2.get("commander_legal", true)):
			errors.append("Not Commander-legal: %s" % n2)
		if not _ci_subset(row2.get("color_identity", []), allowed_ci) and not allowed_ci.is_empty() and not _rule_allows(row2, rules):
			var extra := _ci_outside(row2.get("color_identity", []), allowed_ci)
			errors.append("Illegal card:\n%s\n\nReason:\n%s color identity is outside the commander's color identity." % [n2, extra])
		var maxc := _max_copies(row2)
		if q > maxc:
			errors.append("Illegal duplicate: %s x%d (max %d)." % [n2, q, maxc])
	## (a companion that doesn't fit only stays out of the game: the deck itself is fine)
	var friend: Dictionary = rows.get(str(deck.companion.get("name", "")), {})
	if not friend.is_empty():
		var starting: Array = []
		for e3 in deck.commanders + deck.mainboard:
			for _i in int((e3 as Dictionary).get("quantity", 1)):
				starting.append(rows.get(str((e3 as Dictionary).get("name", "")), {}))
		var fault := companion_fault(friend, starting, allowed_ci)
		if fault != "":
			warnings.append("%s can't be your companion: %s." % [str(friend.get("name", "")), fault])
	for u in unresolved:
		warnings.append("Unresolved: %s" % u)
	var commander_ok := deck.commanders.size() >= 1 and deck.commanders.size() <= 2
	var singleton_ok := true
	for k in copies.keys():
		var row3: Dictionary = rows.get(str(k), {})
		if not row3.is_empty() and int(copies[k]) > _max_copies(row3):
			singleton_ok = false
	var identity_ok := true
	for err in errors:
		if str(err).find("color identity") >= 0 or str(err).begins_with("Illegal card:"):
			identity_ok = false
	return {
		ok = errors.is_empty(),
		errors = errors,
		warnings = warnings,
		total = total,
		commander_ok = commander_ok and errors.find("No commander found.") < 0,
		singleton_ok = singleton_ok,
		identity_ok = identity_ok,
		unresolved = unresolved,
		color_identity = allowed_ci,
	}


## Banned as a companion only (Commander announcement of February 9, 2026).
const NO_COMPANIONS := ["lutri, the spellchaser"]
const PERMANENTS := ["Artifact", "Battle", "Creature", "Enchantment", "Land", "Planeswalker"]
const TYPES := ["Artifact", "Battle", "Creature", "Enchantment", "Instant", "Kindred", "Land", "Planeswalker", "Sorcery"]
const BASIC_TYPES := ["Plains", "Island", "Swamp", "Mountain", "Forest"]
## Keywords that are activated abilities (CR 702), at the start of a line.
const ACTIVATED_WORDS := "aura swap|commander ninjutsu|craft|crew|embalm|encore|equip|eternalize|fortify|level up|ninjutsu|outlast|reconfigure|reinforce|saddle|scavenge|station|" \
		+ "transfigure|transmute|unearth|(?:[a-z]+ )?[a-z]*cycling"


## Why that card can't be the companion of a deck of these cards, commander included (CR 702.139b, 903), or "" when it can. The cards are catalog rows
## (name, type_line, mana_cost, cmc, layout, oracle_text, faces, keywords, color_identity).
func companion_fault(friend: Dictionary, starting: Array, identity: PackedStringArray) -> String:
	var asks := ""
	for line in _text_lines(friend):
		if line.begins_with("companion —"):
			asks = line.trim_prefix("companion —").get_slice("(", 0).strip_edges().trim_suffix(".")
	if asks == "":
		return "it has no companion ability"
	if str(friend.get("name", "")).to_lower() in NO_COMPANIONS:
		return "it's banned as a companion in Commander"
	if not _ci_subset(friend.get("color_identity", []), identity):
		return "%s is outside your commander's color identity" % _ci_outside(friend.get("color_identity", []), identity)
	if asks.contains("more than the minimum deck size"):
		return "a Commander deck is always 100 cards"
	var names := {}
	var shared: Array = TYPES.duplicate()
	for c in starting:
		var row := c as Dictionary
		if row.is_empty():
			continue
		var card := str(row.get("name", ""))
		var type_line := str(row.get("type_line", "")).get_slice(" // ", 0)
		var land := type_line.contains("Land")
		var mv := float(row.get("cmc", 0))
		var permanent := PERMANENTS.any(func(t: String) -> bool: return type_line.contains(t))
		var fits := true
		if asks == "your starting deck contains only cards with even mana values":
			fits = int(mv) % 2 == 0
		elif asks == "your starting deck contains only cards with odd mana values and land cards":
			fits = land or int(mv) % 2 == 1
		elif asks == "your starting deck contains only cards with mana value 3 or greater and land cards":
			fits = land or mv >= 3.0
		elif asks == "each permanent card in your starting deck has mana value 2 or less":
			fits = not permanent or mv <= 2.0
		elif asks.begins_with("each creature card in your starting deck is a"):
			fits = not type_line.contains("Creature") or Array(row.get("keywords", [])).has("Changeling") or Array(asks.trim_prefix("each creature card in your starting deck is a").trim_suffix(" card") \
				.replace(", or ", ", ").split(",")).any(func(k: Variant) -> bool: return type_line.to_lower().contains(str(k).trim_prefix("n ").strip_edges()))
		elif asks == "each nonland card in your starting deck has a different name":
			fits = land or not names.has(card)
			names[card] = true
		elif asks == "each nonland card in your starting deck shares a card type":
			if not land:
				shared = shared.filter(func(t: String) -> bool: return type_line.contains(t))
			fits = not shared.is_empty()
		elif asks == "each permanent card in your starting deck has an activated ability":
			fits = not permanent or _has_activated(row, type_line)
		elif asks == "no card in your starting deck has more than one of the same mana symbol in its mana cost":
			var seen := {}
			for m in RegEx.create_from_string("\\{([^}]+)\\}").search_all(str(row.get("mana_cost", "")) if str(row.get("layout", "")) in ["split", "aftermath"] \
					else str(row.get("mana_cost", "")).get_slice(" // ", 0)):
				fits = fits and not seen.has(m.get_string(1))
				seen[m.get_string(1)] = true
		else:
			return "its condition isn't known to this game"
		if not fits:
			return "%s breaks its condition (%s)" % [card, asks]
	return ""


## Whether a card has an activated ability: "cost: effect", a keyword that is one, or a basic land type (CR 305.6).
func _has_activated(row: Dictionary, type_line: String) -> bool:
	if type_line.contains("Land") and BASIC_TYPES.any(func(t: String) -> bool: return type_line.contains(t)):
		return true
	var faces: Array = row.get("faces", []) if row.get("faces", []) is Array else []
	var text := str(row.get("oracle_text", ""))
	if text == "" and not faces.is_empty() and faces[0] is Dictionary:
		text = str((faces[0] as Dictionary).get("oracle_text", ""))
	text = RegEx.create_from_string("\\([^)]*\\)|\"[^\"]*\"").sub(text.to_lower(), "", true)
	for line in text.split("\n"):
		if str(line).contains(": ") or RegEx.create_from_string("^(?:%s)\\b" % ACTIVATED_WORDS).search(str(line)) != null:
			return true
	return false


func _can_be_commander(row: Dictionary) -> bool:
	var tl := str(row.get("type_line", ""))
	var ot := str(row.get("oracle_text", ""))
	if tl.find("Legendary") >= 0 and tl.find("Creature") >= 0:
		return true
	if ot.to_lower().find("can be your commander") >= 0:
		return true
	## ("As long as ~ isn't on the battlefield, it's a 1/1 Insect creature in addition to its other types.")
	if tl.find("Legendary") >= 0 and RegEx.create_from_string("isn't on the battlefield, it's an? \\d+/\\d+ [A-Za-z]+ creature").search(ot.replace("’", "'")) != null:
		return true
	if tl.find("Legendary") >= 0 and tl.find("Planeswalker") >= 0 and ot.to_lower().find("can be your commander") >= 0:
		return true
	return false


func _is_background(row: Dictionary) -> bool:
	return str(row.get("type_line", "")).find("Background") >= 0


## The rules lines of a card, lower-cased, one per line (the Oracle text of every face).
func _text_lines(row: Dictionary) -> PackedStringArray:
	var text := str(row.get("oracle_text", ""))
	var faces: Variant = row.get("faces", [])
	if faces is Array:
		for f in faces:
			if f is Dictionary:
				text += "\n" + str((f as Dictionary).get("oracle_text", ""))
	var out := PackedStringArray()
	for l in text.to_lower().split("\n"):
		var line := str(l).strip_edges()
		if line != "":
			out.append(line)
	return out


## Plain Partner (CR 702.124f): a line that is just "Partner" (reminder text allowed). "Partner with ..." and the
## "Partner — Survivors" style variants are different abilities and do not pair with it.
func _has_partner(row: Dictionary) -> bool:
	for line in _text_lines(row):
		if line == "partner" or line.begins_with("partner ("):
			return true
	return false


## "Partner — Father & Son", "Partner — Survivors" ...: the variant's name, or "". Two cards pair only with the same variant.
func _partner_variant(row: Dictionary) -> String:
	for line in _text_lines(row):
		if line.begins_with("partner —") or line.begins_with("partner -") or line.begins_with("partner—"):
			var rest := line.substr(line.find("—") + 1) if line.find("—") >= 0 else line.substr(line.find("-") + 1)
			var paren := rest.find("(")
			if paren >= 0:
				rest = rest.substr(0, paren)
			return rest.strip_edges()
	return ""


func _has_line(row: Dictionary, prefix: String) -> bool:
	for line in _text_lines(row):
		if line.begins_with(prefix):
			return true
	return false


func _is_doctor(row: Dictionary) -> bool:
	var tl := str(row.get("type_line", ""))
	return tl.contains("Time Lord") and tl.contains("Doctor") and tl.contains("Legendary") and tl.contains("Creature")


func _partner_with(row: Dictionary) -> String:
	var ot := str(row.get("oracle_text", ""))
	var re := RegEx.new()
	re.compile("(?i)Partner with ([^\\n(]+)")
	var m := re.search(ot)
	if m:
		return m.get_string(1).strip_edges()
	return ""


## Two commanders are legal together when they share Partner, the same Partner variant, name each other (Partner with),
## both have Friends forever, one "chooses a Background" and the other is one, or a Doctor meets a "Doctor's companion".
func _pair_legal(a: Dictionary, b: Dictionary) -> bool:
	if _is_background(a) and _has_line(b, "choose a background") and _can_be_commander(b):
		return true
	if _is_background(b) and _has_line(a, "choose a background") and _can_be_commander(a):
		return true
	if _has_partner(a) and _has_partner(b):
		return true
	var va := _partner_variant(a)
	if va != "" and va == _partner_variant(b):
		return true
	if _has_line(a, "friends forever") and _has_line(b, "friends forever"):
		return true
	if (_is_doctor(a) and _has_line(b, "doctor's companion")) or (_is_doctor(b) and _has_line(a, "doctor's companion")):
		return true
	var aw := _partner_with(a)
	var bw := _partner_with(b)
	if aw != "" and DeckText.normalize_key(aw) == DeckText.normalize_key(str(b.get("name", ""))):
		return true
	if bw != "" and DeckText.normalize_key(bw) == DeckText.normalize_key(str(a.get("name", ""))):
		return true
	return false


func _max_copies(row: Dictionary) -> int:
	var def := CardDefinition.from_catalog_row(row)
	if def.is_basic_land():
		return 99
	var ot := str(row.get("oracle_text", "")).to_lower()
	if ot.find("a deck can have any number of cards named") >= 0:
		return 99
	var re := RegEx.new()
	re.compile("a deck can have up to ([a-z0-9]+) cards named")
	var m := re.search(ot)
	if m:
		var w := m.get_string(1)
		if w.is_valid_int():
			return int(w)
		if WORD_NUM.has(w):
			return int(WORD_NUM[w])
	return 1


func _ci_subset(have: Variant, allowed: PackedStringArray) -> bool:
	if have == null:
		return true
	for c in have:
		if not str(c) in allowed:
			return false
	return true


func _ci_outside(have: Variant, allowed: PackedStringArray) -> String:
	var names := {"W": "White", "U": "Blue", "B": "Black", "R": "Red", "G": "Green"}
	var extra: PackedStringArray = PackedStringArray()
	for c in have:
		if not str(c) in allowed:
			extra.append(str(names.get(str(c), str(c))))
	return " / ".join(extra)
