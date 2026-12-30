class_name NormalizedDeck
extends RefCounted

var name: String = "Imported Deck"
var source: String = "text"
var source_url: String = ""
var commanders: Array = []
var mainboard: Array = []
## The chosen companion, outside the 100 (CR 702.139): {name, quantity, printing?}, empty without one.
var companion: Dictionary = {}


func set_companion(card_name: String, printing: Dictionary = {}) -> void:
	var one: Array = []
	_add_to(one, card_name, 1, printing)
	if not one.is_empty():
		companion = one[0]


## `printing` is the edition the deck list chose, when it says: {set, collector_number, scryfall_id} (any of them). It is kept
## on the entry ("printing") so the table can show that printing's art; the rules come from the card, whichever printing it is.
func add_commander(card_name: String, quantity: int = 1, printing: Dictionary = {}) -> void:
	_add_to(commanders, card_name, quantity, printing)


func add_main(card_name: String, quantity: int = 1, printing: Dictionary = {}) -> void:
	_add_to(mainboard, card_name, quantity, printing)


## Drops every copy of a card from the mainboard (tokens that a list site includes by mistake).
func remove_main(card_name: String) -> void:
	for i in range(mainboard.size() - 1, -1, -1):
		if str((mainboard[i] as Dictionary).get("name", "")) == card_name:
			mainboard.remove_at(i)


func commander_names() -> PackedStringArray:
	var out := PackedStringArray()
	for e in commanders:
		out.append(str(e.get("name", "")))
	return out


func unique_names() -> PackedStringArray:
	var seen := {}
	var out := PackedStringArray()
	for e in commanders:
		var n := str(e.get("name", ""))
		if n != "" and not seen.has(n):
			seen[n] = true
			out.append(n)
	for e in mainboard:
		var n2 := str(e.get("name", ""))
		if n2 != "" and not seen.has(n2):
			seen[n2] = true
			out.append(n2)
	var n3 := str(companion.get("name", ""))
	if n3 != "" and not seen.has(n3):
		out.append(n3)
	return out


func total_cards() -> int:
	var n := 0
	for e in commanders:
		n += int(e.get("quantity", 1))
	for e in mainboard:
		n += int(e.get("quantity", 1))
	return n


func library_count() -> int:
	var n := 0
	for e in mainboard:
		n += int(e.get("quantity", 1))
	return n


func to_dict() -> Dictionary:
	return {
		name = name,
		source = source,
		sourceUrl = source_url,
		commander = commanders.duplicate(true),
		mainboard = mainboard.duplicate(true),
		companion = companion.duplicate(true),
	}


static func from_dict(d: Dictionary) -> NormalizedDeck:
	var deck := NormalizedDeck.new()
	deck.name = DeckText.sanitize_name(str(d.get("name", "Imported Deck")))
	deck.source = str(d.get("source", "text"))
	deck.source_url = str(d.get("sourceUrl", d.get("source_url", "")))
	for e in d.get("commander", d.get("commanders", [])):
		if e is Dictionary:
			deck.add_commander(str(e.get("name", "")), int(e.get("quantity", 1)), e.get("printing", {}))
	for e2 in d.get("mainboard", []):
		if e2 is Dictionary:
			deck.add_main(str(e2.get("name", "")), int(e2.get("quantity", 1)), e2.get("printing", {}))
	var friend: Variant = d.get("companion", {})
	if friend is Dictionary and str((friend as Dictionary).get("name", "")) != "":
		var its: Variant = (friend as Dictionary).get("printing", {})
		deck.set_companion(str((friend as Dictionary)["name"]), its if its is Dictionary else {})
	return deck


func to_deck_list() -> DeckList:
	var list := DeckList.new()
	var ids := PackedStringArray()
	for e in commanders:
		var oid := str(e.get("oracle_id", e.get("cardId", "")))
		if oid == "":
			oid = str(e.get("name", "")).strip_edges().to_lower()
		ids.append(oid)
	list.commander_oracle_ids = ids
	for e in commanders:
		if (e as Dictionary).has("printing"):
			list.commander_printings[str(e.get("name", ""))] = e["printing"]
	for e2 in mainboard:
		var row := {
			name = str(e2.get("name", "")),
			count = int(e2.get("quantity", 1)),
		}
		if (e2 as Dictionary).has("printing"):
			row["printing"] = e2["printing"]
		list.library.append(row)
	list.companion = companion.duplicate(true)
	return list


func stamp_entry(card_name: String, row: Dictionary) -> void:
	for e in commanders:
		if str(e.get("name", "")) == card_name:
			_stamp(e, row)
	for e2 in mainboard:
		if str(e2.get("name", "")) == card_name:
			_stamp(e2, row)
	if str(companion.get("name", "")) == card_name:
		_stamp(companion, row)


func _stamp(e: Dictionary, row: Dictionary) -> void:
	e["cardId"] = str(row.get("id", e.get("cardId", "")))
	e["oracle_id"] = str(row.get("oracle_id", e.get("oracle_id", "")))
	e["scryfall_id"] = str(row.get("id", e.get("scryfall_id", "")))
	if str(row.get("name", "")) != "":
		e["name"] = str(row.get("name", ""))


func _add_to(arr: Array, card_name: String, quantity: int, printing: Dictionary = {}) -> void:
	var n := DeckText.sanitize_name(card_name)
	if n == "":
		return
	var q := maxi(1, quantity)
	var p := clean_printing(printing)
	for e in arr:
		if str(e.get("name", "")) == n:
			e["quantity"] = int(e.get("quantity", 1)) + q
			if not p.is_empty() and not (e as Dictionary).has("printing"):
				e["printing"] = p
			return
	var entry := {name = n, quantity = q}
	if not p.is_empty():
		entry["printing"] = p
	arr.append(entry)


## Only the known keys, as strings, with empty ones left out: {set, collector_number, scryfall_id}.
static func clean_printing(printing: Variant) -> Dictionary:
	var out := {}
	if not (printing is Dictionary):
		return out
	for k in ["set", "collector_number", "scryfall_id"]:
		var v := str((printing as Dictionary).get(k, "")).strip_edges()
		if v != "" and v != "<null>":
			out[k] = v.to_lower() if k == "set" else v
	return out
