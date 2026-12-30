class_name TextDeckParser
extends RefCounted

const SIDE_SECTIONS := ["sideboard", "maybeboard", "maybe", "considering", "wishlist", "tokens"]
const CMD_SECTIONS := ["commander", "commanders", "command zone", "partner"]
const FRIEND_SECTIONS := ["companion", "companions"]
const MAIN_SECTIONS := ["mainboard", "main", "deck", "library", "about", "attractions", "attraction", "stickers", "sticker sheets"]


func parse(raw: String) -> NormalizedDeck:
	var deck := NormalizedDeck.new()
	deck.source = "text"
	var section := "main"
	var pending_name := ""
	for line in raw.replace("\r\n", "\n").replace("\r", "\n").split("\n"):
		var s := str(line).strip_edges()
		if s.is_empty():
			continue
		if s.begins_with("#") or s.begins_with("//"):
			continue
		if s.to_lower().begins_with("about"):
			continue
		var header := _section(s)
		if header != "":
			section = header
			continue
		if s.to_lower().begins_with("sb:"):
			section = "sideboard"
			s = s.substr(3).strip_edges()
		var parsed: Dictionary = _card_line(s)
		if parsed.is_empty():
			continue
		if section in SIDE_SECTIONS:
			continue
		var n := str(parsed.get("name", ""))
		var q := int(parsed.get("quantity", 1))
		var pr: Dictionary = parsed.get("printing", {})
		if section in FRIEND_SECTIONS:
			deck.set_companion(n, pr)
			continue
		if section in CMD_SECTIONS or n.to_lower().begins_with("commander:"):
			if n.to_lower().begins_with("commander:"):
				n = n.substr(10).strip_edges()
			deck.add_commander(n, q, pr)
		else:
			deck.add_main(n, q, pr)
		pending_name = n
	if deck.name == "Imported Deck" and pending_name != "":
		deck.name = "Imported Deck"
	return deck


func _section(line: String) -> String:
	var s := line.strip_edges()
	if s.ends_with(":"):
		s = s.substr(0, s.length() - 1)
	s = s.to_lower()
	if s in CMD_SECTIONS:
		return "commander"
	if s in FRIEND_SECTIONS:
		return "companion"
	if s in SIDE_SECTIONS:
		return "sideboard"
	if s in MAIN_SECTIONS:
		return "main"
	return ""


func _card_line(line: String) -> Dictionary:
	var s := line.strip_edges()
	if s.begins_with("- "):
		s = s.substr(2).strip_edges()
	var qty := 1
	var rest := s
	var re := RegEx.new()
	re.compile("^(\\d+)\\s*[xX]?\\s+(.+)$")
	var m := re.search(s)
	if m:
		qty = int(m.get_string(1))
		rest = m.get_string(2).strip_edges()
	var printing := _printing(rest)
	rest = _strip_set(rest)
	rest = DeckText.sanitize_name(rest)
	if rest == "" or rest.to_lower() == "deck" or rest.to_lower() == "sideboard":
		return {}
	if qty < 1:
		qty = 1
	if qty > 99:
		qty = 99
	var out := {name = rest, quantity = qty}
	if not printing.is_empty():
		out["printing"] = printing
	return out


## The edition after the name, as Moxfield / Arena / MTGO lists write it: "Sol Ring (C21) 263", "Sol Ring [C21] 263",
## "Sol Ring (C21)". {} when the line names no set.
func _printing(rest: String) -> Dictionary:
	var re := RegEx.create_from_string("\\s[\\(\\[]([A-Za-z0-9]{2,6})[\\)\\]](?:\\s+([0-9A-Za-z★-]+))?")
	var m := re.search(rest)
	if m == null:
		return {}
	var p := {"set": m.get_string(1).to_lower()}
	if m.get_string(2) != "":
		p["collector_number"] = m.get_string(2)
	return p


func _strip_set(name: String) -> String:
	var s := name.strip_edges()
	## "Sol Ring (C21) 263" and "Arcane Signet [CMR] 297": the name ends where the edition starts.
	for opener in [" (", " ["]:
		var cut := s.find(opener)
		if cut > 0:
			s = s.substr(0, cut)
	s = s.replace("*F*", "").replace("*f*", "")
	return s.strip_edges()
