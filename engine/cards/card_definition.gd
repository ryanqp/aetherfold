class_name CardDefinition
extends Resource

## Printed characteristics. No art, Color, or scryfall image fields.

var oracle_id: String = ""
var name: String = ""
var mana_cost: String = ""
var cmc: int = 0
var type_line: String = ""
var oracle_text: String = ""
var power: String = ""
var toughness: String = ""
var loyalty: String = ""
var colors: PackedStringArray = PackedStringArray()
var color_identity: PackedStringArray = PackedStringArray()
var keywords: PackedStringArray = PackedStringArray()
var unimplemented_keywords: PackedStringArray = PackedStringArray()
var commander_legal: bool = true
var abilities: Array = []
## Filled by LayerManager the first time the card is looked at: its static abilities sorted by what they change, so each
## characteristics lookup does not rescan every ability of every permanent. Never serialised.
var layer_cache: Dictionary = {}
## The other face of a double-faced card (transform, disturb, daybound, craft, MDFC back), or null.
var back_face: CardDefinition = null
## A flip card (CR 710): its other half is what the permanent becomes once it's flipped.
var flips: bool = false
## A modal double-faced card (CR 712.3): it may be cast, or played as a land, as either face.
var modal_dfc := false
## A split card's second half or an adventure / aftermath half, castable on its own; null if none.
var other_half: CardDefinition = null
## A preparation card's prepare spell (CR 722): never cast from the card itself; while the creature is prepared its controller
## may cast the copy of this in exile. null if none.
var prepare_spell: CardDefinition = null
var _kw: Dictionary = {}
var _kw_ready: bool = false


## Keyword abilities that carry costs or numbers, read from the Oracle text (see KeywordLines).
func kw() -> Dictionary:
	if not _kw_ready:
		_kw = KeywordLines.parse(self)
		_kw_ready = true
	return _kw


static func from_catalog_row(row: Dictionary) -> CardDefinition:
	var d := CardDefinition.new()
	d.oracle_id = str(row.get("oracle_id", ""))
	d.name = str(row.get("name", ""))
	d.mana_cost = str(row.get("mana_cost", ""))
	d.cmc = int(row.get("cmc", 0))
	d.type_line = str(row.get("type_line", ""))
	d.oracle_text = str(row.get("oracle_text", ""))
	d.power = _str_or_empty(row.get("power", ""))
	d.toughness = _str_or_empty(row.get("toughness", ""))
	d.loyalty = _str_or_empty(row.get("loyalty", ""))
	d.colors = _string_array(row.get("colors", []))
	d.color_identity = _string_array(row.get("color_identity", []))
	d.keywords = _string_array(row.get("keywords", []))
	d.commander_legal = bool(row.get("commander_legal", true))
	## The second face (CR 709 split / adventure halves, CR 712 double-faced cards).
	var faces: Variant = row.get("faces", [])
	if faces is Array and (faces as Array).size() >= 2 and (faces as Array)[1] is Dictionary:
		var f1: Dictionary = (faces as Array)[1]
		var other := CardDefinition.new()
		other.oracle_id = d.oracle_id
		other.name = str(f1.get("name", d.name))
		other.mana_cost = str(f1.get("mana_cost", ""))
		other.cmc = ManaCost.parse(other.mana_cost).cmc()
		other.type_line = str(f1.get("type_line", ""))
		other.oracle_text = str(f1.get("oracle_text", ""))
		other.power = _str_or_empty(f1.get("power", ""))
		other.toughness = _str_or_empty(f1.get("toughness", ""))
		other.loyalty = _str_or_empty(f1.get("loyalty", ""))
		other.colors = _string_array(f1.get("colors", row.get("colors", [])))
		other.color_identity = d.color_identity.duplicate()
		other.commander_legal = d.commander_legal
		var layout := str(row.get("layout", ""))
		if layout in ["split", "adventure", "aftermath"]:
			d.other_half = other
		elif layout == "prepare":
			d.prepare_spell = other
		else:
			d.back_face = other
			d.modal_dfc = layout == "modal_dfc"
			## A flip card has the same color and mana cost either way up (CR 710.1c).
			d.flips = layout == "flip"
			if d.flips:
				other.mana_cost = str(row.get("mana_cost", ""))
				other.cmc = ManaCost.parse(other.mana_cost).cmc()
				other.colors = _string_array(row.get("colors", f1.get("colors", [])))
		## A split card's front half keeps its own name for casting; the whole card's name stays on `d`.
		var f0: Variant = (faces as Array)[0]
		if f0 is Dictionary and layout in ["split", "aftermath"] and str(d.oracle_text) == "":
			d.oracle_text = str((f0 as Dictionary).get("oracle_text", ""))
		## The catalog lists the keywords of both faces together: each face has its own (CR 712.8).
		other.keywords = own_keywords(d.keywords, other.oracle_text)
		d.keywords = own_keywords(d.keywords, d.oracle_text)
	elif d.keywords.has("Hexproof from"):
		d.keywords = own_keywords(d.keywords, d.oracle_text)
	return d


## Keywords the rules look up by name on a permanent or a spell: a face has one only when a line of its own says so.
const BY_NAME := ["flying", "reach", "menace", "first strike", "double strike", "trample", "deathtouch", "lifelink", "indestructible", "hexproof",
	"shroud", "haste", "defender", "vigilance", "flash", "fear", "intimidate", "skulk", "shadow", "horsemanship", "infect", "wither", "prowess", "changeling",
	"decayed", "phasing", "convoke", "delve", "improvise", "split second", "exalted", "toxic", "ward", "banding", "flanking", "landwalk", "plainswalk",
	"islandwalk", "swampwalk", "mountainwalk", "forestwalk", "ascend", "riot", "undying", "persist", "station", "crew", "equip", "cycling", "protection",
	"unblockable", "living metal", "umbra armor", "daybound", "nightbound", "devoid", "partner", "infinity"]


## The ones that are followed by a cost, a number or a quality.
const WITH_MORE := ["toxic", "ward", "crew", "equip", "cycling", "protection", "partner"]


## Which of a card's listed keywords belong to the face with this text. "Hexproof from black" is kept as that, not as hexproof.
static func own_keywords(listed: PackedStringArray, text: String) -> PackedStringArray:
	var plain := RegEx.create_from_string("\\([^)]*\\)").sub(text, "", true).to_lower()
	var parts := PackedStringArray()
	for line in plain.split("\n"):
		for p in str(line).replace(";", ",").split(","):
			parts.append(str(p).strip_edges())
	var out := PackedStringArray()
	for k in listed:
		var low := str(k).to_lower()
		if low == "hexproof from":
			for p2 in parts:
				if str(p2).begins_with("hexproof from ") and not str(p2).contains("."):
					out.append("Hexproof from " + str(p2).trim_prefix("hexproof from "))
			continue
		if not low in BY_NAME:
			if plain.contains(low):
				out.append(str(k))
			continue
		for p3 in parts:
			var s := str(p3)
			if s == low or (low in WITH_MORE and s.begins_with(low) and s.length() > low.length() and s[low.length()] in [" ", "{", "—"]):
				out.append(str(k))
				break
	return out


## A Saga's last chapter number (CR 714.2b): the highest chapter of its chapter abilities, 0 if none.
func saga_final_chapter() -> int:
	var best := 0
	for a in abilities:
		if a is Ability and str((a as Ability).trigger.get("on", "")) == "CHAPTER":
			for c in (a as Ability).trigger.get("chapters", []):
				best = maxi(best, int(c))
	return best


## The card's other faces and halves that have rules of their own: a back face, a split or adventure half, a prepare spell.
func other_faces() -> Array:
	var out: Array = []
	for f in [back_face, other_half, prepare_spell]:
		if f != null:
			out.append(f)
	return out


## Every face of the card, this one first: what "is the whole card read?" is about.
func all_faces() -> Array:
	return [self] + other_faces()


## A copy of the printed card (token copies: encore, eternalize, embalm). Abilities are shared, not re-read.
func copy_def() -> CardDefinition:
	var d := CardDefinition.new()
	d.oracle_id = oracle_id
	d.name = name
	d.mana_cost = mana_cost
	d.cmc = cmc
	d.type_line = type_line
	d.oracle_text = oracle_text
	d.power = power
	d.toughness = toughness
	d.loyalty = loyalty
	d.colors = colors.duplicate()
	d.color_identity = color_identity.duplicate()
	d.keywords = keywords.duplicate()
	d.commander_legal = commander_legal
	d.abilities = abilities.duplicate()
	d.prepare_spell = prepare_spell  ## (CR 722.4: the prepare spell is copiable, being prepared isn't)
	return d


func is_land() -> bool:
	return type_line.contains("Land")


func is_creature() -> bool:
	return type_line.contains("Creature")


func is_basic_land() -> bool:
	return type_line.begins_with("Basic Land")


func enters_tapped() -> bool:
	## One line says it ("This land enters tapped."); another line may be about something else entirely (Rupture Spire's
	## "When this land enters, sacrifice it unless you pay {1}."), so each line is judged on its own.
	for line in oracle_text.to_lower().split("\n"):
		var l := str(line)
		if l.find("enters the battlefield tapped") < 0 and l.find("enters tapped") < 0:
			continue
		if l.find("unless") >= 0 or l.find("if you don't") >= 0:
			continue
		## "If you control two or more other lands, this land enters tapped." (conditional: EtbRules)
		if l.begins_with("if you control"):
			continue
		return true
	return false


func is_instant() -> bool:
	return type_line.contains("Instant")


func is_sorcery() -> bool:
	return type_line.contains("Sorcery")


func is_permanent_type() -> bool:
	return (
		is_creature()
		or is_land()
		or type_line.contains("Artifact")
		or type_line.contains("Enchantment")
		or type_line.contains("Planeswalker")
	)


func spell_ability() -> Ability:
	var spells := parsed_spell_abilities()
	if spells.is_empty():
		return null
	return spells[0]


func parsed_spell_abilities() -> Array:
	var out: Array = []
	for a in abilities:
		if a is Ability and (a as Ability).kind == &"SPELL" and not (a as Ability).unparsed:
			out.append(a)
	return out


## True when any parsed ability has an effect of this kind (COUNTER_SPELL, DRAW, ...).
func has_effect(effect_kind: StringName) -> bool:
	for a in abilities:
		if not (a is Ability) or (a as Ability).unparsed:
			continue
		for e in (a as Ability).effects:
			if e is AbilityEffect and (e as AbilityEffect).kind == effect_kind:
				return true
	return false


func spell_effect_param(effect_kind: StringName, param: String, fallback: Variant = null) -> Variant:
	for a in parsed_spell_abilities():
		for e in (a as Ability).effects:
			if e is AbilityEffect and (e as AbilityEffect).kind == effect_kind:
				return (e as AbilityEffect).params.get(param, fallback)
	return fallback


## A parsed spell target whose query requires a creature (Unsummon). Any-target burn is not this.
func spell_requires_creature_target() -> bool:
	for a in parsed_spell_abilities():
		for t in (a as Ability).targets:
			if not (t is Dictionary):
				continue
			var query: Variant = (t as Dictionary).get("query", {})
			if query is Dictionary and str((query as Dictionary).get("type", "")) == "creature":
				return true
	return false


func spell_moves_target_to_hand() -> bool:
	for a in parsed_spell_abilities():
		for e in (a as Ability).effects:
			if e is AbilityEffect and (e as AbilityEffect).kind == &"MOVE_ZONE":
				if str((e as AbilityEffect).params.get("to", "")) == "HAND":
					return true
	return false


func find_ability(p_ability_id: StringName) -> Ability:
	for a in abilities:
		if a is Ability and (a as Ability).ability_id == p_ability_id:
			return a
	return null


func mana_abilities() -> Array:
	var out: Array = []
	for a in abilities:
		if a is Ability and (a as Ability).is_mana():
			out.append(a)
	return out


static func _str_or_empty(v: Variant) -> String:
	if v == null:
		return ""
	return str(v)


static func _string_array(v: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	if v is PackedStringArray:
		return v
	if v is Array:
		for item in v:
			out.append(str(item))
	return out
