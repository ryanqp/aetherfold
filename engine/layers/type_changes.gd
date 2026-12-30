extends RefCounted

## What permanents and effects do to types, supertypes and colors (CR 613.1d-e, layers 4 and 5): "Nonbasic lands are Mountains", "Each land
## is a Swamp in addition to its other land types", "All creatures are black", "Target land becomes an Island until end of turn".
## The same keys stand in a static ability (Ability.static_spec) and in an effect (ContinuousEffect.change):
##   land_set [types]      basic land types instead of its land types; what's printed on it no longer works (CR 305.7)
##   land_add [types]      basic land types next to the ones it has; land_none true: it has no land types
##   card_set [types]      these card types and no others; subtypes that go with the lost types go too (CR 205.1a)
##   card_add [types]      card types next to the ones it has
##   card_remove [types]   it isn't that any more, and has no subtypes that go with it ("~ isn't a creature until end of turn")
##   super_add [types]     Legendary, Snow; super_remove [types]: it isn't that any more
##   creature_set / creature_add [types]   creature types
##   every_type true       every creature type
##                         ([] for creature_set: it has no creature types)
##   subtype_add [types]   other subtypes ("Artifacts you control are Foods in addition to their other types")
##   subtype_set [types]   artifact types instead of the ones it has ("Enchanted permanent is a colorless Clue artifact")
##   color_set [letters] / color_add [letters]   [] is colorless
##   pt_mv true            base power and toughness are each its mana value
##   elsewhere true        spells and cards that aren't on the battlefield too ("The same is true for ...")
## "CHOSEN" among types or colors is what was chosen for the permanent the ability is on. LayerManager puts them in order.

const SubtypeDb := preload("res://engine/cards/subtype_db.gd")

const BASICS: Array = ["Plains", "Island", "Swamp", "Mountain", "Forest"]
const LINE_KEYS: Array = ["land_none", "land_set", "land_add", "card_set", "card_add", "card_remove", "super_add", "creature_set", "creature_add", "every_type", "subtype_add", "subtype_set"]
const COLOR_KEYS: Array = ["color_set", "color_add"]
const SUPERS: Array = ["Legendary", "Basic", "Snow", "World", "Ongoing", "Token"]
const LAND_TYPES: Array = ["Cave", "Desert", "Forest", "Gate", "Island", "Lair", "Locus", "Mine", "Mountain", "Plains", "Planet", "Power-Plant", "Sphere", "Swamp",
	"Tower", "Town", "Urza's"]
const ENCHANTMENT_TYPES: Array = ["Aura", "Background", "Cartouche", "Case", "Class", "Curse", "Role", "Room", "Rune", "Saga", "Shard", "Shrine"]
const SPELL_TYPES: Array = ["Adventure", "Arcane", "Lesson", "Omen", "Trap", "Siege"]


static func changes_line(ch: Dictionary) -> bool:
	return LINE_KEYS.any(func(k: String) -> bool: return ch.has(k))


static func changes_color(ch: Dictionary) -> bool:
	return ch.has("color_set") or ch.has("color_add")


## What `list` says, with "CHOSEN" as what was chosen for `src`.
static func _named(list: Array, src: GameObject, color: bool = false) -> Array:
	var out: Array = []
	for w in list:
		var name := str(w)
		if name == "CHOSEN":
			name = "" if src == null else (src.chosen_color if color else src.chosen_type)
		## ("Basic lands of the first chosen type are the second chosen type.")
		elif name == "SECOND":
			name = "" if src == null else str(src.marks.get("land_second", ""))
		if name != "" and not out.has(name):
			out.append(name)
	return out


## The type line `line` after the change.
static func apply(line: String, ch: Dictionary, src: GameObject) -> String:
	var halves := line.split("—")
	var front: Array = Array(halves[0].strip_edges().split(" ", false))
	var subs: Array = Array((halves[1] if halves.size() > 1 else "").strip_edges().split(" ", false))
	if ch.has("card_set"):
		var types: Array = ch["card_set"]
		front = front.filter(func(w: String) -> bool: return SUPERS.has(w)) + types
		subs = subs.filter(func(s: String) -> bool: return types.has(goes_with(s)))
	for t in ch.get("card_add", []):
		if not front.has(str(t)):
			front.append(str(t))
	if ch.has("card_remove"):
		front = front.filter(func(w: String) -> bool: return not (ch["card_remove"] as Array).has(w))
		subs = subs.filter(func(s: String) -> bool: return front.has(goes_with(s)))
	for gone in ch.get("super_remove", []):
		front.erase(str(gone))
	for s in ch.get("super_add", []):
		if not front.has(str(s)):
			front.push_front(str(s))
	if bool(ch.get("land_none", false)):
		subs = subs.filter(func(s: String) -> bool: return not LAND_TYPES.has(s))
	if front.has("Land"):
		var basics := _named(ch.get("land_set", []), src).filter(func(b: String) -> bool: return LAND_TYPES.has(b))
		if not basics.is_empty():
			subs = basics + subs.filter(func(s: String) -> bool: return not LAND_TYPES.has(s))
		for lt in _named(ch.get("land_add", []), src):
			if not subs.has(lt) and LAND_TYPES.has(lt):
				subs.append(lt)
	if ch.has("creature_set"):
		var races := _named(ch["creature_set"], src).filter(func(b: String) -> bool: return goes_with(b) == "Creature")
		if not races.is_empty() or (ch["creature_set"] as Array).is_empty():
			subs = subs.filter(func(s: String) -> bool: return goes_with(s) != "Creature") + races
	if ch.has("subtype_set"):
		subs = subs.filter(func(s: String) -> bool: return goes_with(s) != "Artifact") + (ch["subtype_set"] as Array)
	for ct in _named(ch.get("creature_add", []), src) + (ch.get("subtype_add", []) as Array):
		if not subs.has(ct):
			subs.append(ct)
	return " ".join(PackedStringArray(front)) + ("" if subs.is_empty() else " — " + " ".join(PackedStringArray(subs)))


## The card type a subtype belongs to (CR 205.3).
static func goes_with(sub: String) -> String:
	if LAND_TYPES.has(sub):
		return "Land"
	if ENCHANTMENT_TYPES.has(sub):
		return "Enchantment"
	if SPELL_TYPES.has(sub):
		return "Instant"
	return "Artifact" if SubtypeDb.NOT_CREATURE_TYPES.has(sub) else "Creature"


static func apply_color(now: PackedStringArray, ch: Dictionary, src: GameObject) -> PackedStringArray:
	var out := now.duplicate()
	if ch.has("color_set"):
		var set_to: Array = ch["color_set"]
		var cols := _named(set_to, src, true)
		## (no color was chosen for it: nothing changes)
		if set_to.is_empty() or not cols.is_empty():
			out = PackedStringArray(cols)
	for c in _named(ch.get("color_add", []), src, true):
		if not out.has(str(c)):
			out.append(str(c))
	return out
