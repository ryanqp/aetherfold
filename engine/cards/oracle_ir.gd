class_name OracleIr
extends RefCounted

## Reads plain Oracle text into IR, so cards with no hand-written `engine/cards/ir/*.json` still do
## something. Hand-written IR always wins (see CardDatabase).
##
## Instants and sorceries are all-or-nothing: every sentence must match a known pattern, otherwise
## this returns [] and the card behaves as before (a half understood spell would be worse than one
## that is clearly not implemented yet). On permanents each line stands alone: a line that isn't
## understood is skipped and the card keeps its other abilities. Patterns are listed in
## docs/adding-a-card.md.
##
## What it reads: mana abilities, Equip, activated abilities, triggered abilities ("When ~ enters",
## "Whenever ~ attacks", "When ~ dies", "At the beginning of your upkeep", "Whenever you cast ...",
## landfall, enrage, ...), static abilities ("Creatures you control get +1/+1", "Equipped creature
## gets ...", cost reductions) and the effects those use (damage, destroy, exile, bounce, draw, life,
## tokens, counters, pump, search your library, scry, fights, return from graveyard, untap, ...).

const NUMBER_WORDS := {
	"a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5,
	"six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13,
	"fourteen": 14, "fifteen": 15, "twenty": 20,
}

## Permanent types a spell can name after "target", mapped to a targeting query.
const PERMANENT_QUERIES := {
	"creature": {"type": "creature"},
	"artifact": {"type": "artifact"},
	"enchantment": {"type": "enchantment"},
	"land": {"type": "land"},
	"nonland permanent": {"not_type": "land"},
	"permanent": {},
}

const KEYWORDS := [
	"flying", "first strike", "double strike", "deathtouch", "haste", "hexproof", "indestructible",
	"lifelink", "menace", "reach", "trample", "vigilance", "exalted", "shroud", "defender", "fear", "intimidate", "skulk", "infect", "wither",
	"decayed", "changeling", "prowess",
]

## "Enrage — ...", "Landfall — ...": the word only labels the ability that follows.
const ABILITY_WORDS := [
	"landfall", "enrage", "constellation", "heroic", "raid", "revolt", "morbid", "undergrowth",
	"delirium", "metalcraft", "threshold", "magecraft", "alliance", "eerie", "survival", "valiant",
	"fateful hour", "formidable", "ferocious", "hellbent", "spell mastery", "kinship", "radiance",
	"rally", "inspired", "lieutenant", "tempting offer", "council's dilemma", "will of the council",
	"celebration", "corrupted", "eminence", "imprint", "pack tactics", "probing telepathy", "coven", "max speed",
	## The rest of the ability words (CR 207.2c): they label the ability that follows and mean nothing by themselves.
	"converge", "domain", "adamant", "addendum", "battalion", "chroma", "cohort", "grandeur", "join forces", "parley",
	"secret council", "sweep", "paradox", "flurry", "void", "descend 4", "descend 8", "fathomless descent", "bloodrush",
]

const COLOR_LETTERS := {
	"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G",
}

var _targets: Array = []
var _pay_links: int = 0
var _effects: Array = []
## Extra abilities a spell comes with (its own cost discount).
var _extra: Array = []
## Set while reading a trigger on "this creature": a leading "it" means the creature itself.
var _self_it: bool = false
## Set while reading a trigger about another object ("whenever a creature you control ..."): a bare "it" is that object.
var _other_it: bool = false
## What "X" means in the sentence being read ("..., where X is the number of creatures you control"), or null for the X paid.
var _x_override: Variant = null
## The coin flip the next "if you win / lose the flip" sentence depends on.
var _coin_link: String = ""
## Set while reading the action of "You may <action>. If you do / When you do, ..." (_may_chain): actions that are only ever
## optional payments ("tap another untapped Citizen you control") are read only then.
var _may_body: bool = false
## Set once "Reveal the top card of your library." was read (REVEAL_TOP): "that card's mana value", "if it's a creature card" and
## "put it into your hand" in the sentences after it are about that card.
var _revealed_top: bool = false
## Where the effects of the sentence being read, and of the one before it, start ("..., instead ..." replaces the one before).
var _cur_start: int = 0
var _prev_start: int = 0
## True while reading a "deals combat damage to a creature" trigger: "that creature" is the creature that was damaged.
var _damaged_creature: bool = false
## Set while reading a block trigger ("whenever ~ blocks or becomes blocked by a creature"): "that creature" is the other one.
var _combat_trigger: bool = false
## Set while reading "whenever ~ deals combat damage to a player": "that player" is the player who was dealt the damage.
var _damaged_player: bool = false
## A "dies" trigger about another creature (enchanted creature, a creature you control): "that card" is the card in the graveyard.
var _died_other: bool = false
## A "whenever you cast ..." trigger: "that spell" / "it" is the spell just cast.
var _spell_trigger: bool = false
## "When ~ dies": "it" is the card, now in the graveyard.
var _self_dies: bool = false
## The link of the last "that player may pay {N}" (Smothering Tithe), for the "If the player doesn't, ..." after it.
var _last_pay_link: String = ""


## Who "that player" is in the sentence being read: the damaged player in a combat-damage trigger, else the trigger's player.
## On a trigger of the permanent itself "it" is ~, unless a sentence before named something else for it to be: a target, a card
## returned or exiled, a token just made ("Tap target permanent. It doesn't untap ...", "Return target Vehicle card ... It gains
## haste.").
func _it_is_other() -> bool:
	if not _targets.is_empty():
		return true
	if not _effects.is_empty() and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) in ["RETURN_FROM_GRAVEYARD", "RETURN_DIED", "CREATE_TOKEN", "EXILE_UNTIL_NONLAND"]:
		return true
	return false

func _that_player_who() -> String:
	return "DEFENDER" if _damaged_player else "TRIGGER_PLAYER"


# --- Entry points ------------------------------------------------------------------------

## While a card is being loaded for play, a sentence the reader can't turn into an effect becomes a "Not coded yet" note
## and the rest of the ability still works. The coverage tool leaves this off so it counts only what is truly read.
static var lenient: bool = false
## The result table under a "Roll a d20." line ("1—9 | Draw a card." ...), while that line is read: [{min, max, text}].
static var die_table: Array = []


## "1—9 | Each player draws a card." / "20 | Copy that spell." — a row of a die's result table (CR 706.2), or null.
static func die_row(line: String) -> Variant:
	var m := _match("^(\\d+)(?:[—–-](\\d+))? \\| (.+)$", line.strip_edges())
	if m == null:
		return null
	var lo := int(m.get_string(1))
	var hi := int(m.get_string(2)) if m.get_string(2) != "" else (lo if m.get_string(1) != "" else lo)
	## "20 | ..." is that number; "1—9" a range. A flavor name before a dash ("Trapped! — You lose 3 life.") is dropped.
	var text := m.get_string(3).strip_edges()
	var named := _match("^[A-Z][A-Za-z' ,!?-]{0,40} — (.+)$", text)
	if named != null:
		text = named.get_string(1)
	return {"min": lo, "max": hi, "text": text.trim_suffix(".")}
## Tools only (catalog coverage): when `diag_on`, the pieces that failed to read are recorded here ("H:header", "C:cost",
## "S:sentence"), so a report can show what exactly stops each line.
static var diag_on: bool = false
static var diag: Array = []


static func translate(def: CardDefinition) -> Array:
	lenient = true
	var out := _translate(def)
	lenient = false
	return out


static func _translate(def: CardDefinition) -> Array:
	if def == null or not _applies(def):
		return []
	var reader := OracleIr.new()
	var ability := reader._read(def)
	if ability.is_empty():
		return []
	var loader := IrLoader.new()
	var all: Array = [ability]
	all.append_array(reader._extra)
	var abilities := loader.from_dict({"abilities": all})
	if not loader.errors.is_empty():
		return []
	return abilities


## Abilities on permanents. Each line is read on its own; a line that isn't understood is skipped.
## A line of several sentences that doesn't read whole is read one sentence at a time.
static func translate_permanent(def: CardDefinition) -> Array:
	lenient = true
	var out := _translate_permanent(def)
	lenient = false
	return out


static func _translate_permanent(def: CardDefinition) -> Array:
	if def == null or _applies(def):
		return []
	var out: Array = []
	var n := 0
	var in_band := false
	var band := {}
	var class_level := 1
	var re_band := RegEx.create_from_string("^(LEVEL|STATION) \\d+(-\\d+|\\+)$")
	var raw_lines: PackedStringArray = normalize(def).split("\n")
	var modal_found: Array = []
	var li := -1
	while li + 1 < raw_lines.size():
		li += 1
		var raw := raw_lines[li]
		var line := strip_ability_word(str(raw).strip_edges())
		if line == "":
			continue
		## "When ~ enters, choose one —" followed by its bullet lines: one triggered / activated ability with the modes.
		modal_found = []
		if line.ends_with("—") and line.to_lower().contains("choose "):
			var bullets: Array = []
			while li + 1 < raw_lines.size() and str(raw_lines[li + 1]).strip_edges().begins_with("•"):
				li += 1
				bullets.append(str(raw_lines[li]).strip_edges().substr(1).strip_edges())
			modal_found = OracleIr.new()._modal_permanent_line(def, line, bullets)
			if modal_found.is_empty():
				continue
		elif line.begins_with("•"):
			continue
		## "... roll a d20." followed by its result table ("1—9 | ...", "20 | ..."): the table goes with the roll (ROLL_DIE).
		die_table = []
		if die_row(line) != null:
			continue
		while li + 1 < raw_lines.size() and die_row(str(raw_lines[li + 1])) != null:
			li += 1
			die_table.append(die_row(str(raw_lines[li])))
		## A level / station band's abilities only count in that band (read by LayerManager), not always.
		if re_band.search(line) != null:
			in_band = true
			var bmm := RegEx.create_from_string("^(LEVEL|STATION) (\\d+)(?:-(\\d+)|(\\+))$").search(line)
			band = {"name": "level" if bmm.get_string(1) == "LEVEL" else "charge", "min": int(bmm.get_string(2)),
				"max": int(bmm.get_string(3)) if bmm.get_string(3) != "" else -1}
			continue
		if in_band:
			## The band's P/T and keywords are applied by LayerManager (KeywordLines.read_bands); other lines are abilities
			## that only work while the counters are in the band.
			if RegEx.create_from_string("^\\d+/\\d+$").search(line) != null or _band_keyword_line(line):
				continue
		## Prefixed activated abilities: boast, exhaust, max speed limit when; channel and forecast are activated
		## from the hand (the "discard ~" / "reveal ~" part is done by the special action).
		var prefix := ""
		var praw := str(raw).strip_edges()
		var pm := RegEx.create_from_string("^(?i)(boast|exhaust|max speed|channel|forecast) — (.+)$").search(praw)
		if pm != null:
			prefix = pm.get_string(1).to_upper().replace(" ", "_")
			line = pm.get_string(2)
			if prefix == "CHANNEL" or prefix == "FORECAST":
				line = RegEx.create_from_string("(?i),? (discard|reveal) ~(?: from your hand)?(?=:)").sub(line, "", true)
				if line.begins_with(":") or line.begins_with(", "):
					line = "{0}" + line.trim_prefix(",")
		## Class (CR 716): "{2}{G}: Level 2" gains the next level at sorcery speed; the lines below it count from that level.
		var cl := RegEx.create_from_string("^((?:\\{[^}]+\\})+): Level (\\d+)$").search(line) if def.type_line.contains("Class") else null
		if cl != null:
			var lvl := int(cl.get_string(2))
			class_level = lvl
			n += 1
			var lvl_ab := {"ability_id": "%s_level_%d" % [_snake(def.name), lvl], "kind": "ACTIVATED",
				"costs": [{"kind": "MANA", "mana": cl.get_string(1)}], "targets": [],
				"effects": [{"kind": "PUT_COUNTER", "params": {"name": "level", "n": 1, "self": true}}],
				"restrictions": ["SORCERY_SPEED", {"cond": {"class_level_is": lvl - 1}}], "text": line}
			var lvl_loader := IrLoader.new()
			var lvl_parsed := lvl_loader.from_dict({"abilities": [lvl_ab]})
			if lvl_loader.errors.is_empty():
				out.append_array(lvl_parsed)
			continue
		var found: Array = modal_found if not modal_found.is_empty() else _read_whole_or_by_sentence(def, line)
		die_table = []
		if class_level > 1:
			for f in found:
				_gate_class_level(f as Dictionary, class_level)
		if in_band and not band.is_empty():
			for f in found:
				_gate_with(f as Dictionary, {"counter_band": band})
		if prefix != "":
			for f in found:
				if str((f as Dictionary).get("kind", "")) == "ACTIVATED":
					var rs: Array = (f as Dictionary).get("restrictions", [])
					rs.append(prefix)
					(f as Dictionary)["restrictions"] = rs
		for item in found:
			var d: Dictionary = item
			n += 1
			d["ability_id"] = "%s_%s%d" % [_snake(def.name), str(d.get("kind", "x")).to_lower(), n]
			d["text"] = line
			## A quoted ability the permanent has only while a condition holds (celebration): read it as a granted ability. (An
			## Aura's or Equipment's grant to another permanent stays as `grant_text`: LayerManager.granted_abilities.)
			var st_spec: Dictionary = d.get("static", {})
			if st_spec.has("grant_text") and str(st_spec.get("scope", "SELF")) == "SELF":
				var gtext := str(st_spec["grant_text"])
				st_spec.erase("grant_text")
				var granted: Array = OracleIr.new()._read_line(def, gtext)
				if granted.size() != 1:
					continue
				var g: Dictionary = granted[0]
				g["ability_id"] = "%s_granted%d" % [_snake(def.name), n]
				g["granted"] = true
				g["text"] = gtext
				var gl := IrLoader.new()
				var gparsed := gl.from_dict({"abilities": [g]})
				if not gl.errors.is_empty():
					continue
				st_spec["grant_ability_ids"] = [g["ability_id"]]
				out.append_array(gparsed)
			var loader := IrLoader.new()
			var parsed := loader.from_dict({"abilities": [d]})
			if loader.errors.is_empty():
				out.append_array(parsed)
	return out


## A Class level's ability only works once that level is reached: triggers and statics carry a condition, activations a restriction.
static func _gate_class_level(ab: Dictionary, level: int) -> void:
	_gate_with(ab, {"class_level": level})


## Adds a LayerManager.condition_met condition to an ability: triggers and statics carry it, activations a restriction.
static func _gate_with(ab: Dictionary, cond: Dictionary) -> void:
	match str(ab.get("kind", "")):
		"TRIGGERED":
			var trig: Dictionary = ab.get("trigger", {})
			var old_c: Dictionary = trig.get("condition", {})
			old_c.merge(cond, true)
			trig["condition"] = old_c
			ab["trigger"] = trig
		"STATIC":
			var sp: Dictionary = ab.get("static", {})
			var old_s: Dictionary = sp.get("condition", {})
			old_s.merge(cond, true)
			sp["condition"] = old_s
			ab["static"] = sp
		_:
			var rs: Array = ab.get("restrictions", [])
			rs.append({"cond": cond})
			ab["restrictions"] = rs


## A band line made only of keywords ("Flying", "First strike, vigilance"): applied by LayerManager from KeywordLines.read_bands.
static func _band_keyword_line(line: String) -> bool:
	for part in line.trim_suffix(".").split(", "):
		if KeywordDb.lookup(str(part).strip_edges().to_lower()).is_empty():
			return false
	return line.strip_edges() != ""


static func _read_whole_or_by_sentence(def: CardDefinition, line: String) -> Array:
	var found := _read_clean(def, line)
	if not found.is_empty() or not line.contains(". "):
		return found
	## A mana ability with extra sentences ("Spend this mana only to cast ...") is read whole or not at all:
	## reading just its first sentence would drop the restriction.
	if line.to_lower().begins_with("{t}: add") or line.to_lower().contains(": add "):
		return found
	var missing: Array = []
	for part in line.split(". "):
		var got := _read_clean(def, str(part))
		if got.is_empty():
			missing.append(str(part).strip_edges().trim_suffix("."))
		found.append_array(got)
	## Some sentences read and some not: the abilities that were read still work, but each carries a "Not coded yet" note for
	## the rest, so the line counts as unread and History says what to apply by hand (nothing is dropped silently).
	if not found.is_empty() and not missing.is_empty():
		for ab in found:
			var fx: Array = (ab as Dictionary).get("effects", [])
			fx.append({"kind": "NOTE_UNREAD", "params": {"text": ". ".join(missing)}})
			(ab as Dictionary)["effects"] = fx
	return found


## Whether the whole line is read with nothing left over: read whole, or every one of its sentences read on its own (a line where
## only some sentences read is not). Used by CardDatabase.line_status, which is what coverage counts.
static func line_fully_read(def: CardDefinition, line: String) -> bool:
	var found := _read_clean(def, line)
	if not found.is_empty():
		return not _has_unread_note(found)
	if not line.contains(". ") or line.to_lower().begins_with("{t}: add") or line.to_lower().contains(": add "):
		return false
	for part in line.split(". "):
		var f := _read_clean(def, str(part))
		if f.is_empty() or _has_unread_note(f):
			return false
	return true


static func _has_unread_note(abilities: Array) -> bool:
	for a in abilities:
		if not (a is Dictionary):
			continue
		for fx in (a as Dictionary).get("effects", []):
			if fx is Dictionary and str((fx as Dictionary).get("kind", "")) == "NOTE_UNREAD":
				return true
			if fx is Dictionary:
				for mode in ((fx as Dictionary).get("params", {}) as Dictionary).get("modes", []):
					for mfx in (mode as Dictionary).get("effects", []):
						if str((mfx as Dictionary).get("kind", "")) == "NOTE_UNREAD":
							return true
	return false


## Drops the sentences that only add a condition or a discount we handle apart, trims the final period, reads the line.
static func _read_clean(def: CardDefinition, line: String) -> Array:
	var text := line.strip_edges()
	var restrictions: Array = []
	var once := false
	var re_cost := RegEx.create_from_string("(?i)\\.?\\s*this ability costs \\{[^}]+\\} less to activate[^.]*\\.?")
	text = re_cost.sub(text, "", true)
	var re_city := RegEx.create_from_string("(?i)\\.?\\s*activate only if you have the city's blessing\\.?")
	if re_city.search(text) != null:
		restrictions.append("CITYS_BLESSING")
		text = re_city.sub(text, "", true)
	var re_once := RegEx.create_from_string("(?i)\\.?\\s*(?:do this only once each turn|this ability triggers only once each turn)\\.?")
	if re_once.search(text) != null:
		once = true
		text = re_once.sub(text, "", true)
	## "Activate only as a sorcery." / "Activate only during your turn." / "Activate only once each turn." /
	## "Activate only if <condition>.": timing and condition restrictions on an activated ability.
	## "Any player may activate this ability." (Flailing Manticore, CR 602.2): whoever activates it pays and controls it.
	## "Spend this mana only to cast artifact spells or activate abilities of artifacts." (Slobad: a restriction on the mana this
	## ability makes, CR 106.6; RulesEngine._mana_restriction_ok)
	var re_spend := RegEx.create_from_string("(?i)\\.\\s*spend this mana only to ([^.]+)\\.?$")
	var spm := re_spend.search(text)
	var spend_sentence := ""
	if spm != null and text.to_lower().contains("add "):
		spend_sentence = spm.get_string(1)
		var sp_spec := OracleIr.new()._spend_only(spm.get_string(1))
		if sp_spec.is_empty():
			return []
		restrictions.append({"spend_only": sp_spec})
		text = re_spend.sub(text, ".", true)
	## "Activate no more than twice each turn." / "Activate only twice each turn." (CR 602.5b)
	var re_twice := RegEx.create_from_string("(?i)\\.?\\s*activate (?:this ability )?(?:no more than|only) twice each turn\\.?")
	if re_twice.search(text) != null:
		restrictions.append("TWICE_EACH_TURN")
		text = re_twice.sub(text, "", true)
	var re_any := RegEx.create_from_string("(?i)\\.?\\s*any player may activate this ability\\.?")
	if re_any.search(text) != null:
		restrictions.append("ANY_PLAYER")
		text = re_any.sub(text, "", true)
	## "Activate only as a sorcery and only if you've cast an instant or sorcery spell this turn." (Hall of Oracles): both.
	var re_sorc_if := RegEx.create_from_string("(?i)\\.?\\s*activate (?:this ability )?only as a sorcery and only if ([^.]+)\\.?")
	var smi := re_sorc_if.search(text)
	if smi != null:
		var sic := OracleIr.new()._condition(smi.get_string(1))
		if sic.is_empty():
			return []
		restrictions.append("SORCERY_SPEED")
		restrictions.append({"cond": sic})
		text = re_sorc_if.sub(text, "", true)
	var re_act := RegEx.create_from_string("(?i)\\.?\\s*activate (?:this ability )?only (as a sorcery|as an instant|during your turn|once each turn|if (?:[^.]+)|during [^.]+|before [^.]+|after [^.]+)\\.?")
	var am := re_act.search(text)
	if am != null:
		var what := am.get_string(1).to_lower()
		if what == "as a sorcery":
			restrictions.append("SORCERY_SPEED")
		elif what == "as an instant":
			pass  ## (the default for activated abilities, CR 602.5d)
		elif what == "during your turn":
			restrictions.append("MY_TURN")
		elif what == "once each turn":
			restrictions.append("ONCE_EACH_TURN")
		elif what.begins_with("if "):
			var cond := OracleIr.new()._condition(what.trim_prefix("if "))
			if cond.is_empty():
				return []
			restrictions.append({"cond": cond})
		else:
			## "Activate only during your upkeep." / "... during combat" / "... before attackers are declared" (CR 602.5d)
			var tcond := cast_timing(what)
			if tcond.is_empty():
				return []
			restrictions.append({"cond": tcond})
		text = re_act.sub(text, "", true)
	text = text.strip_edges().trim_suffix(".").strip_edges()
	if text == "":
		return []
	var out: Array = OracleIr.new()._read_line(def, text)
	## A mana ability's "spend this mana only" is a restriction on activating it (RulesEngine._mana_restriction_ok); anywhere else
	## (a loyalty ability, a trigger) it is read with the effects: the mana goes into the pool marked (ManaPool.restricted).
	if spend_sentence != "":
		var non_mana := false
		for item0 in out:
			if str((item0 as Dictionary).get("kind", "")) != "MANA":
				non_mana = true
		if non_mana:
			var kept: Array = []
			for rr0 in restrictions:
				if not (rr0 is Dictionary and (rr0 as Dictionary).has("spend_only")):
					kept.append(rr0)
			restrictions = kept
			out = OracleIr.new()._read_line(def, text + ". Spend this mana only to " + spend_sentence)
	for item in out:
		var d: Dictionary = item
		if not restrictions.is_empty():
			for rr in restrictions:
				if rr is Dictionary and (rr as Dictionary).has("spend_only") and str(d.get("kind", "")) != "MANA":
					return []
			var r: Array = d.get("restrictions", [])
			r.append_array(restrictions)
			d["restrictions"] = r
		if once and d.has("trigger"):
			(d["trigger"] as Dictionary)["once_per_turn"] = true
	return out


## Oracle text with reminder text removed and the card's own name (and "this creature") as "~".
static func normalize(def: CardDefinition) -> String:
	var text := def.oracle_text.replace("\r", "").replace("’", "'")
	text = RegEx.create_from_string("\\([^)]*\\)").sub(text, "", true)
	if def.name != "":
		text = text.replace(def.name, "~")
		var front := def.name.split(" // ")[0]
		if front != def.name:
			text = text.replace(front, "~")
		if front.contains(", "):
			var short := front.split(", ")[0]
			if short.length() >= 3:
				text = text.replace(short, "~")
		## "Kaervek the Merciless" / "Gray Merchant of Asphodel" are written "Kaervek" / "Gray Merchant" in their own text.
		for sep in [" the ", " of "]:
			if front.contains(sep) and not front.contains(", "):
				var short2 := front.split(sep)[0]
				if short2.length() >= 4:
					text = text.replace(short2, "~")
	text = RegEx.create_from_string("(?i)\\bthis (creature|artifact|enchantment|land|permanent|equipment|aura|vehicle|saga|spell|card|token|siege|class|spacecraft|case|battle|planet|room|station|background|role|attraction|contraption)\\b").sub(text, "~", true)
	text = text.replace("this ~", "~").replace("This ~", "~")
	## Exert (CR 701.43): "You may exert ~ as it attacks. When you do, ..." is asked as it attacks, so it reads as an attack trigger.
	text = RegEx.create_from_string("(?im)^you may exert ~ as it attacks\\.").sub(text, "Whenever ~ attacks, you may exert ~.", true)
	## "~ is put into a graveyard from the battlefield" is "~ dies" (CR 700.4).
	text = text.replace(" is put into a graveyard from the battlefield", " dies").replace(" is put into your graveyard from the battlefield", " dies")
	## Station bands (CR 721): Scryfall now writes a band as "10+ | Flying" (the band's first ability after the bar, the rest on
	## the lines below) where it used to write "STATION 10+" on its own line. Back to the one shape the band readers know.
	if _has_keyword(def, "station"):
		text = RegEx.create_from_string("(?m)^(\\d+)\\+ \\| ").sub(text, "STATION $1+\n", true)
	return text


static func _has_keyword(def: CardDefinition, word: String) -> bool:
	for k in def.keywords:
		if str(k).to_lower() == word:
			return true
	return false


static func strip_ability_word(line: String) -> String:
	var low := line.to_lower()
	for w in ABILITY_WORDS:
		if low.begins_with(str(w) + " — "):
			return line.substr(str(w).length() + 3).strip_edges()
	## Flavor words (CR 207.2d, "Teleport — {3}{W}: ~ phases out.") and ability words not listed above label the ability after
	## them and mean nothing. Keywords written with a dash (boast, exhaust, channel ...), Saga chapters and Case lines keep theirs.
	var fm := RegEx.create_from_string("^([A-Z][A-Za-z' ,!\\-]{0,40}?) — (.+)$").search(line)
	if fm != null:
		var label := fm.get_string(1).to_lower()
		if RegEx.create_from_string("^[ivx, ]+$").search(label) == null and not label in KEEP_LABELS and not KeywordDb.KEYWORDS.has(label):
			return fm.get_string(2).strip_edges()
	return line


## Dash labels that mean something (keywords and markers handled where the line is read).
const KEEP_LABELS := ["boast", "exhaust", "max speed", "channel", "forecast", "to solve", "solved", "visit", "power-up", "infinity",
	"will of the planeswalkers", "level up", "companion", "strive"]


# --- Lines on permanents -------------------------------------------------------------------

## One Oracle line -> zero or more IR ability dictionaries (no ability_id or text yet).
func _read_line(def: CardDefinition, line: String) -> Array:
	var abs := _read_line_text(def, line)
	return abs if words_known(abs) else []


func _read_line_text(def: CardDefinition, line: String) -> Array:
	var m: RegExMatch

	# Infinity (CR 702.186b): "∞ — [ability]" is that ability only while the permanent is harnessed (CR 701.64).
	m = _match("^∞ — (.+)$", line)
	if m != null:
		var inner := _read_line(def, m.get_string(1))
		var gated: Array = []
		for ab in inner:
			if ab is Dictionary and str((ab as Dictionary).get("kind", "")) == "TRIGGERED":
				((ab as Dictionary).trigger as Dictionary)["if_harnessed"] = true
				gated.append(ab)
		return gated if gated.size() == inner.size() else []

	# Saga chapter abilities (CR 714.2): "I — ...", "I, II — ...". They trigger as lore counters are added.
	m = _match("^((?:i|ii|iii|iv|v|vi)(?:, (?:i|ii|iii|iv|v|vi))*) — (.+)$", line)
	if m != null and def.type_line.contains("Saga"):
		var chapters: Array = []
		for c in m.get_string(1).to_lower().split(", "):
			chapters.append(["i", "ii", "iii", "iv", "v", "vi"].find(str(c)) + 1)
		var ch := _trigger_with({"on": "CHAPTER", "chapters": chapters}, m.get_string(2))
		return [ch] if not ch.is_empty() else []

	# Enchant (CR 702.5, 303.4a): an Aura spell targets what it will enchant; it enters attached to it.
	## "Enchant player" / "Enchant opponent" (Curses): it targets a player and enters attached to them (CR 303.4).
	m = _match("^enchant (player|opponent)$", line)
	if m != null:
		var pslot := {"id": 0, "kind": "PLAYER", "count": 1}
		if m.get_string(1).to_lower() == "opponent":
			pslot["query"] = {"opponent": true}
		return [{
			"kind": "SPELL", "costs": [{"kind": "MANA", "mana": def.mana_cost}] if def.mana_cost != "" else [],
			"targets": [pslot],
			"effects": [{"kind": "AURA_ATTACH", "params": {"target": 0, "helpful": false, "player": true}}],
		}]
	m = _match("^enchant ([a-z ,]+)$", line)
	if m != null:
		var eq := _enchant_query(m.get_string(1).to_lower())
		if eq.is_empty():
			return []
		var low_text := def.oracle_text.to_lower()
		var helpful := low_text.contains("enchanted creature gets +") or low_text.contains("enchanted creature has ")
		return [{
			"kind": "SPELL", "costs": [{"kind": "MANA", "mana": def.mana_cost}] if def.mana_cost != "" else [],
			"targets": [{"id": 0, "kind": "PERMANENT", "count": 1, "query": eq}],
			"effects": [{"kind": "AURA_ATTACH", "params": {"target": 0, "helpful": helpful}}],
		}]

	## Filter lands and Signets: "{1}, {T}: Add {B}{R}." is still a mana ability (CR 605.1a); the {1} comes from mana already in the pool.
	m = _match("^((?:\\{[0-9wubrgcx/]+\\})+), \\{t\\}: add (\\{[wubrgc]\\}(?:\\{[wubrgc]\\})*)$", line.to_lower().trim_suffix("."))
	if m != null:
		return [{
			"kind": "MANA", "costs": [{"kind": "MANA", "mana": m.get_string(1).to_upper()}, {"kind": "TAP"}], "targets": [],
			"effects": [{"kind": "ADD_MANA", "params": {"mana": m.get_string(2).to_upper()}}], "restrictions": [],
		}]
	# Pain lands: "{T}: Add {R} or {G}. ~ deals 1 damage to you." (still a mana ability, CR 605.1a).
	m = _match("^\\{T\\}: add (.+?)\\. ~ deals (\\d+) damage to you$", line)
	if m != null:
		var pain_mana := _mana_text(m.get_string(1))
		if pain_mana != "":
			return [{
				"kind": "MANA", "costs": [{"kind": "TAP"}], "targets": [],
				"effects": [{"kind": "ADD_MANA", "params": {"mana": pain_mana}}, {"kind": "DEAL_DAMAGE", "params": {"n": int(m.get_string(2)), "who": "CONTROLLER"}}],
				"restrictions": [],
			}]

	# "{T}: Add {R}. Spend this mana only to cast an instant or sorcery spell." / "... only to activate abilities." / "... only to
	# cast artifact spells or activate abilities of artifacts." (CR 106.6)
	m = _match("^\\{T\\}: add (.+?)\\. spend this mana only to (.+)$", line)
	if m != null:
		var smana := _mana_text(m.get_string(1))
		var sspec := _spend_only(m.get_string(2))
		if smana != "" and not sspec.is_empty():
			return [{
				"kind": "MANA", "costs": [{"kind": "TAP"}], "targets": [],
				"effects": [{"kind": "ADD_MANA", "params": {"mana": smana}}],
				"restrictions": [{"spend_only": sspec}],
			}]
	# "Spend this mana only to cast a Dinosaur spell or activate an ability of a Dinosaur source." (CR 106.6)
	m = _match("^\\{T\\}: add (.+?)\\. spend this mana only to cast (?:an? )?([a-z]+)(?: creature)? spells?( of the chosen type)?(?: or activate an abilit(?:y|ies) of an? ([a-z]+) sources?( of the chosen type)?)?$", line)
	if m != null:
		var rmana := _mana_text(m.get_string(1))
		if rmana != "":
			var rq := {}
			var noun := m.get_string(2).to_lower()
			if noun == "creature":
				rq["type"] = "creature"
			else:
				rq["subtype"] = _cap(noun)
			if m.get_string(3) != "":
				rq["subtype"] = "$chosen"
			if noun != "creature" and line.to_lower().contains(noun + " creature spell"):
				rq["type"] = "creature"
			return [{
				"kind": "MANA", "costs": [{"kind": "TAP"}], "targets": [],
				"effects": [{"kind": "ADD_MANA", "params": {"mana": rmana}}],
				"restrictions": [{"spend_only": {"query": rq, "abilities": line.to_lower().contains("activate an abilit")}}],
			}]

	# Seance Board: "{T}: Add X mana of any one color, where X is the number of soul counters on ~. Spend this mana only to cast
	# instant, sorcery, Demon, and Spirit spells."
	m = _match("^\\{T\\}: add x mana of any one color, where x is the number of ([a-z]+) counters on ~\\. spend this mana only to cast (.+?) spells$", line)
	if m != null:
		var any_specs: Array = []
		for part in m.get_string(2).to_lower().replace(", and ", ",").replace(" and ", ",").replace(" or ", ",").split(","):
			var pw := str(part).strip_edges()
			if pw in ["instant", "sorcery", "creature", "artifact", "enchantment", "land", "planeswalker"]:
				any_specs.append({"type": pw})
			elif pw != "":
				any_specs.append({"subtype": _cap(pw)})
		return [{
			"kind": "MANA", "costs": [{"kind": "TAP"}], "targets": [],
			"effects": [{"kind": "ADD_MANA", "params": {"mana": "{W|U|B|R|G}", "per_counter": m.get_string(1).to_lower()}}],
			"restrictions": [{"spend_only": {"query": {"any": any_specs}, "abilities": false}}],
		}]
	# "Whenever you tap a land for mana, add one mana of any type that land produced."
	if _match("^whenever you tap a land for mana, add one mana of any type that land produced$", line) != null:
		return [{"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE", "extra_land_mana": true}}]
	# CR 603.2d: "If an artifact or creature entering the battlefield causes a triggered ability of a permanent you control to
	# trigger, that ability triggers an additional time." (Panharmonicon; Yarok: a permanent; Teysa Karlov, Drivnod: a creature
	# dying; Isshin: a creature attacking; Wayta: a creature you control being dealt damage; Naban: a Wizard entering under your
	# control.) Read as {"extra_trigger": {on, subject}}; TriggerManager puts each such trigger on the stack once more.
	m = _match("^if (?:an? |one or more )?(.+?) (entering the battlefield|entering|dying|attacking|being dealt damage)( under your control)? causes an? triggered ability of an? permanent you control to trigger, that ability triggers an additional time$", line)
	if m == null:
		m = _match("^(permanents|creatures|artifacts) (entering the battlefield|entering)() cause triggered abilities of permanents you control to trigger an additional time$", line)
	if m != null:
		var ex_on := _trigger_event_names(m.get_string(2))
		var ex_subject: Variant = _trigger_subject(m.get_string(1), m.get_string(3) != "")
		if not ex_on.is_empty() and ex_subject != null:
			return [{"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
				"static": {"scope": "NONE", "extra_trigger": {"on": ex_on, "subject": ex_subject}}}]
	# Token replacement effects (CR 614.1a), applied by RulesEngine.tokens_to_create: "If an effect would create one or more tokens
	# under your control, it creates twice that many of those tokens instead." (Doubling Season, Anointed Procession, Parallel Lives
	# with "creature tokens"); "If one or more tokens would be created, twice that many of those tokens are created instead."
	# (Primal Vigor: anyone's); Ojer Taq: "three times that many".
	m = _match("^if an effect would create one or more (creature )?tokens under your control, it creates (twice|three times) that many of those tokens instead$", line)
	var tok_any := false
	if m == null:
		m = _match("^if one or more (creature )?tokens would be created( under your control)?, (twice|three times) that many of those tokens are created instead$", line)
		tok_any = m != null and m.get_string(2) == ""
	if m != null:
		var tfactor := 3 if line.to_lower().contains("three times") else 2
		return [{"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "token_mult": {"factor": tfactor, "creature_only": m.get_string(1) != "", "yours": not tok_any}}}]
	# Counter replacement effects (CR 614.1a), applied by RulesEngine.counters_to_put: Doubling Season "If an effect would put one or
	# more counters on a permanent you control, it puts twice that many of those counters on that permanent instead."; Corpsejack
	# Menace / Branching Evolution "twice that many +1/+1 counters", Hardened Scales "that many plus one", Primal Vigor on any creature.
	if _match("^if an effect would put one or more counters on a permanent you control, it puts twice that many of those counters on that permanent instead$", line) != null:
		return [{"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "counter_repl": {"counter": "", "on": "permanent", "yours": true, "factor": 2}}}]
	m = _match("^if one or more \\+1/\\+1 counters would be put on a creature( you control)?, (twice that many|that many plus one) \\+1/\\+1 counters are put on (?:it|that creature) instead$", line)
	if m != null:
		var cspec := {"counter": "+1/+1", "on": "creature", "yours": m.get_string(1) != ""}
		if m.get_string(2).to_lower() == "twice that many":
			cspec["factor"] = 2
		else:
			cspec["plus"] = 1
		return [{"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "counter_repl": cspec}}]
	# CR 603.2e-style stoppers: "Creatures entering the battlefield don't cause abilities to trigger." (Torpor Orb, Tocatli Honor
	# Guard), "... or dying ..." (Hushbringer, Hushwing Gryff), "Permanents entering the battlefield don't cause abilities of
	# permanents your opponents control to trigger." (Elesh Norn, Mother of Machines).
	m = _match("^(.+?) (entering the battlefield|entering|dying)(?: or (dying))? (?:don't|do not) cause (?:triggered )?abilities( of permanents your opponents control)? to trigger$", line)
	if m != null:
		var nt_on := _trigger_event_names(m.get_string(2))
		if m.get_string(3) != "":
			nt_on.append_array(_trigger_event_names(m.get_string(3)))
		var nt_subject: Variant = _trigger_subject(m.get_string(1), false)
		if not nt_on.is_empty() and nt_subject != null:
			return [{"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
				"static": {"scope": "NONE", "no_trigger": {"on": nt_on, "subject": nt_subject, "opponents_only": m.get_string(4) != ""}}}]
	# "You have hexproof." (Leyline of Sanctity, Orbs of Warding ...)
	if _match("^you have hexproof$", line) != null:
		return [{"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "player_hexproof": true}}]
	# "You, planeswalkers you control, and other creatures you control have hexproof."
	if _match("^you, planeswalkers you control, and other creatures you control have hexproof$", line) != null:
		return [
			{"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE", "player_hexproof": true}},
			{"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "OTHERS", "query": {"controller": "SOURCE_CONTROLLER", "type": "creature"}, "keywords": ["Hexproof"]}},
		]
	# Forsaken Monument: "Whenever you tap a permanent for {C}, add an additional {C}."
	if _match("^whenever you tap a permanent for \\{c\\}, add an additional \\{c\\}$", line) != null:
		return [{"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE", "extra_colorless": 1}}]
	# Path of Ancestry: the scry rider rides on the mana ability.
	if _match("^\\{T\\}: add one mana of any color in your commander's color identity\\. when that mana is spent to cast a creature spell that shares a creature type with your commander, scry 1$", line) != null:
		return [{
			"kind": "MANA", "costs": [{"kind": "TAP"}], "targets": [],
			"effects": [{"kind": "ADD_MANA", "params": {"mana": "{CI}"}}],
			"restrictions": [{"on_spend": {"query": {"type": "creature", "shares_type_with_commander": true}, "scry": 1}}],
		}]

	# Temple of the False God: "{T}: Add {C}{C}. Activate only if you control five or more lands."
	m = _match("^\\{T\\}: add (.+?)\\. activate only if you control (\\w+) or more lands$", line)
	if m != null and _num(m.get_string(2)) > 0:
		var tmana := _mana_text(m.get_string(1))
		if tmana != "":
			return [{
				"kind": "MANA", "costs": [{"kind": "TAP"}], "targets": [],
				"effects": [{"kind": "ADD_MANA", "params": {"mana": tmana}}],
				"restrictions": [{"min_lands": _num(m.get_string(2))}],
			}]

	# Progenitor's Icon: "{T}: The next spell of the chosen type you cast this turn can be cast as though it had flash."
	if _match("^\\{T\\}: the next spell of the chosen type you cast this turn can be cast as though it had flash$", line) != null:
		return [{
			"kind": "ACTIVATED", "costs": [{"kind": "TAP"}], "targets": [],
			"effects": [{"kind": "GRANT_FLASH", "params": {}}], "restrictions": [],
		}]

	# "{T}: Add {R} for each tapped land your opponents control." (Dominating Vizier-style): one mana per matching permanent.
	m = _match("^\\{T\\}: add (\\{[wubrgc]\\}) for each (.+)$", line)
	if m != null:
		var per: Variant = _count_expr(m.get_string(2))
		if per != null and (per as Dictionary).has("query"):
			return [{
				"kind": "MANA", "costs": [{"kind": "TAP"}], "targets": [],
				"effects": [{"kind": "ADD_MANA", "params": {"mana": m.get_string(1).to_upper(), "per_query": (per as Dictionary)["query"]}}], "restrictions": [],
			}]
		return []

	# CR 605.1a: "{T}: Add ..." is a mana ability (no stack, no targets).
	m = _match("^\\{T\\}: add (.+)$", line)
	if m != null:
		var produced := _mana_text(m.get_string(1))
		if produced != "":
			return [{
				"kind": "MANA", "costs": [{"kind": "TAP"}], "targets": [],
				"effects": [{"kind": "ADD_MANA", "params": {"mana": produced}}], "restrictions": [],
			}]
		## "{T}: Add {R} or {G}. ~ doesn't untap during your next untap step." / "{T}: Add an amount of {G} equal to ~'s power." /
		## "{T}: Add two mana of any one color.": more than plain mana, read by the general reader below (which reads it whole or not
		## at all).

	# CR 702.6: Equip {N}.
	m = _match("^equip (\\{[0-9WUBRGC]+\\}(?:\\{[0-9WUBRGC]+\\})*)\\.?$", line)
	if m != null:
		return [{
			"kind": "ACTIVATED",
			"costs": [{"kind": "MANA", "mana": m.get_string(1)}],
			"targets": [{"id": 0, "kind": "PERMANENT", "count": 1, "query": {"type": "creature", "controller": "SOURCE_CONTROLLER"}}],
			"effects": [{"kind": "ATTACH", "params": {"target": 0}}],
			"restrictions": ["SORCERY_SPEED"],
		}]

	# CR 702.108: prowess.
	if _match("^prowess$", line) != null:
		return [{
			"kind": "TRIGGERED",
			"trigger": {"on": "SPELL_CAST", "filter": {"controller": "SOURCE_CONTROLLER", "types": ["noncreature"]}},
			"costs": [], "targets": [],
			"effects": [{"kind": "PUMP", "params": {"self": true, "power": 1, "toughness": 1, "duration": "END_OF_TURN"}}],
			"restrictions": [],
		}]

	# Keyword abilities that are triggers (CR 702): exalted, battle cry, afterlife, annihilator, evolve,
	# undying, persist, renown, fabricate, cascade.
	var km := _keyword_multi(line)
	if not km.is_empty():
		return km
	var kt := _keyword_trigger(line)
	if not kt.is_empty():
		return [kt]

	## "As long as you control your commander, ~ gets +2/+2 and creatures you control have vigilance.": one static per effect.
	var cm2 := _match("^as long as (.+?), (~ gets [^,]+?) and ((?:other )?(?:[a-z ]*)creatures[a-z ]* (?:have|gain|get) .+)$", line)
	if cm2 != null:
		var first_st := _static_line("as long as %s, %s" % [cm2.get_string(1), cm2.get_string(2)])
		var second_st := _static_line("as long as %s, %s" % [cm2.get_string(1), cm2.get_string(3)])
		if not first_st.is_empty() and not second_st.is_empty():
			return [first_st, second_st]
	var st := _static_line(line)
	if not st.is_empty():
		return [st]

	# Thriving lands: "As ~ enters, choose a color other than green." / "{T}: Add one mana of the chosen color."
	m = _match("^as (?:~|it) enters, choose a color other than (white|blue|black|red|green)$", line)
	if m != null:
		return [{
			"kind": "TRIGGERED", "trigger": {"on": "ENTERS_BATTLEFIELD"}, "costs": [], "targets": [],
			"effects": [{"kind": "CHOOSE_COLOR", "params": {"not": COLOR_LETTERS[m.get_string(1).to_lower()]}}], "restrictions": [],
		}]
	## "As ~ enters, choose a card name." (Pithing Needle) / "... a nonland card name." (Phyrexian Revoker, Meddling Mage): the
	## name is chosen as it enters (CHOOSE_NAME sets GameObject.chosen_name; "$chosen" in a query compares against it).
	m = _match("^as (?:~|it) enters, choose a (nonland )?card name$", line)
	if m != null:
		return [{"kind": "TRIGGERED", "trigger": {"on": "ENTERS_BATTLEFIELD"}, "costs": [], "targets": [], "restrictions": [],
			"effects": [{"kind": "CHOOSE_NAME", "params": {"nonland": m.get_string(1) != ""}}]}]
	## "Activated abilities of sources with the chosen name can't be activated [unless they're mana abilities]." (RulesEngine.activation_locked)
	m = _match("^activated abilities of sources with the chosen name can't be activated( unless they're mana abilities)?$", line)
	if m != null:
		return [{"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "cant_activate": {"name": "$chosen"}, "mana_too": m.get_string(1) == ""}}]
	## "Spells with the chosen name can't be cast." (Meddling Mage; RulesEngine._cast_forbidden)
	if _match("^spells with the chosen name can't be cast$", line) != null:
		return [{"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "cant_cast": {"name": "$chosen"}}}]
	## "As ~ enters, choose a color / a creature type": the choice is made as it enters.
	m = _match("^as (?:~|it) enters, (choose a (?:color|creature type))$", line)
	if m != null:
		var ar := OracleIr.new()
		if ar._read_effects(m.get_string(1)):
			return [{"kind": "TRIGGERED", "trigger": {"on": "ENTERS_BATTLEFIELD"}, "costs": [], "targets": [], "effects": ar._effects, "restrictions": []}]
	if _match("^\\{T\\}: add one mana of the chosen color$", line) != null:
		return [{
			"kind": "MANA", "costs": [{"kind": "TAP"}], "targets": [],
			"effects": [{"kind": "ADD_MANA", "params": {"mana": "{CHOSEN}"}}], "restrictions": [],
		}]

	# CR 702.75: Hideaway N.
	m = _match("^hideaway (\\d+)$", line)
	if m != null:
		return [{
			"kind": "TRIGGERED", "trigger": {"on": "ENTERS_BATTLEFIELD"}, "costs": [], "targets": [],
			"effects": [{"kind": "HIDEAWAY", "params": {"n": int(m.get_string(1))}}], "restrictions": [],
		}]

	# "As ~ enters, choose a creature type."
	m = _match("^as ~ enters, choose a creature type$", line)
	if m != null:
		return [{
			"kind": "TRIGGERED", "trigger": {"on": "ENTERS_BATTLEFIELD"}, "costs": [], "targets": [],
			"effects": [{"kind": "CHOOSE_TYPE", "params": {"auto": true}}], "restrictions": [],
		}]

	# "If ~ was kicked, it enters with two +1/+1 counters on it." (CR 702.33) / "~ enters with a +1/+1 counter on it if you attacked
	# this turn." (raid) / "~ enters with a +1/+1 counter on it for each time it was kicked." (multikicker): read like the
	# plain "enters with" line, as it enters, with the condition checked then.
	m = _match("^if (?:~|it) was kicked, (?:~|it) enters with (a|an|one|two|three|four|five|six|seven|eight|nine|ten|\\d+) (\\+1/\\+1|-1/-1|[a-z]+) counters? on it$", line)
	var econd := {"kicked": true}
	if m == null:
		m = _match("^~ enters with (a|an|one|two|three|four|five|six|seven|eight|nine|ten|\\d+) (\\+1/\\+1|-1/-1|[a-z]+) counters? on it if (.+)$", line)
		econd = _condition(m.get_string(3)) if m != null else {}
	## Adamant: "If at least three blue mana was spent to cast ~, ~ enters with a +1/+1 counter on it." (the condition first)
	if m == null:
		var am2 := _match("^if (.+?), (?:~|it) enters with (a|an|one|two|three|four|five|\\d+) (\\+1/\\+1|-1/-1|[a-z]+) counters? on it$", line)
		if am2 != null:
			econd = _condition(am2.get_string(1))
			if not econd.is_empty():
				return [{
					"kind": "TRIGGERED", "trigger": {"on": "ENTERS_BATTLEFIELD", "condition": econd, "enters_with": true}, "costs": [], "targets": [],
					"effects": [{"kind": "PUT_COUNTER", "params": {"name": am2.get_string(3).to_lower(), "n": _num(am2.get_string(2)), "self": true}}],
					"restrictions": [],
				}]
	if m != null and not econd.is_empty():
		return [{
			"kind": "TRIGGERED", "trigger": {"on": "ENTERS_BATTLEFIELD", "condition": econd, "enters_with": true}, "costs": [], "targets": [],
			"effects": [{"kind": "PUT_COUNTER", "params": {"name": m.get_string(2).to_lower(), "n": _num(m.get_string(1)), "self": true}}],
			"restrictions": [],
		}]
	m = _match("^~ enters with (?:a|an|one) (\\+1/\\+1|[a-z]+) counter on it for each time it was kicked$", line)
	if m != null:
		return [{
			"kind": "TRIGGERED", "trigger": {"on": "ENTERS_BATTLEFIELD", "enters_with": true}, "costs": [], "targets": [],
			"effects": [{"kind": "PUT_COUNTER", "params": {"name": m.get_string(1).to_lower(), "n": {"expr": "TIMES_KICKED"}, "self": true}}],
			"restrictions": [],
		}]
	# "~ enters with two +1/+1 counters on it."
	m = _match("^~ enters with (a|an|one|two|three|four|five|six|seven|eight|nine|ten|\\d+) \\+1/\\+1 counters? on it$", line)
	if m != null:
		return [{
			"kind": "TRIGGERED", "trigger": {"on": "ENTERS_BATTLEFIELD", "enters_with": true}, "costs": [], "targets": [],
			"effects": [{"kind": "PUT_COUNTER", "params": {"name": "+1/+1", "n": _num(m.get_string(1)), "self": true}}],
			"restrictions": [],
		}]

	# "~ enters with a +1/+1 counter on it for each Zombie card in your graveyard."
	m = _match("^~ enters with (?:a|an|one) \\+1/\\+1 counter on it for each (.+)$", line)
	if m != null:
		var ec: Variant = _count_expr(m.get_string(1))
		if ec != null:
			return [{
				"kind": "TRIGGERED", "trigger": {"on": "ENTERS_BATTLEFIELD", "enters_with": true}, "costs": [], "targets": [],
				"effects": [{"kind": "PUT_COUNTER", "params": {"name": "+1/+1", "n": ec, "self": true}}],
				"restrictions": [],
			}]

	## "~ enters with a divinity counter on it if you cast it from your hand." (the Myojin)
	m = _match("^~ enters with an? ([a-z0-9+/-]+) counter on it if you cast it from your hand$", line)
	if m != null:
		return [{"kind": "TRIGGERED", "trigger": {"on": "ENTERS_BATTLEFIELD", "enters_with": true}, "costs": [], "targets": [],
			"effects": [{"kind": "PUT_COUNTER", "params": {"name": m.get_string(1), "n": 1, "self": true, "if_cast_from_hand": true}}],
			"restrictions": []}]
	# "Whenever ~ enters or attacks, ..." is two triggers with the same effect (also "enters or deals combat damage to a player").
	m = _match("^(?:when|whenever) ~ enters or (attacks|deals combat damage to a player), (.+)$", line)
	if m != null:
		var both: Array = []
		for on in ["ENTERS_BATTLEFIELD", "ATTACKS" if m.get_string(1).to_lower() == "attacks" else "COMBAT_DAMAGE_TO_PLAYER"]:
			var one := _trigger_with({"on": on}, m.get_string(2))
			if one.is_empty():
				return []
			both.append(one)
		return both
	## "When you cycle ~ and when ~ dies, you may tap or untap target permanent." (Esper Sojourners): two triggers.
	m = _match("^when you cycle ~ and when ~ dies, (.+)$", line)
	if m != null:
		var cyc_t := _trigger_line("when you cycle ~, %s" % m.get_string(1))
		var dies_t := _trigger_line("when ~ dies, %s" % m.get_string(1))
		if cyc_t.is_empty() or dies_t.is_empty():
			return []
		return [cyc_t, dies_t]
	## "~ enters with a number of +1/+1 counters on it equal to the amount of mana spent to cast it." (Gyrus)
	if _match("^~ enters with a number of \\+1/\\+1 counters on it equal to the amount of mana spent to cast it$", line) != null:
		return [{"kind": "TRIGGERED", "trigger": {"on": "ENTERS_BATTLEFIELD", "enters_with": true}, "costs": [], "targets": [],
			"effects": [{"kind": "PUT_COUNTER", "params": {"name": "+1/+1", "n": {"expr": "MANA_SPENT"}, "self": true}}], "restrictions": []}]
	## "When ~ enters and at the beginning of your upkeep, ..." (Mystic Barrier, Sphinx of Jwar Isle's cousins): two triggers.
	m = _match("^when ~ enters and (at the beginning of [a-z' ]+?), (.+)$", line)
	if m != null:
		var ent2 := _trigger_with({"on": "ENTERS_BATTLEFIELD"}, m.get_string(2))
		var later := _trigger_line("%s, %s" % [m.get_string(1), m.get_string(2)])
		if ent2.is_empty() or later.is_empty():
			return []
		return [ent2, later]

	## "Whenever ~ blocks or becomes blocked [by a creature], ...": two triggers.
	var bb := _match("^(when|whenever) ~ blocks or becomes blocked(?: by a creature)?, (.+)$", line)
	if bb != null:
		var b1 := _trigger_with({"on": "BLOCKS"}, bb.get_string(2))
		var b2 := _trigger_with({"on": "BECOMES_BLOCKED"}, bb.get_string(2))
		if not b1.is_empty() and not b2.is_empty():
			return [b1, b2]
	## "When ~ enters or dies, ..." / "Whenever ~ attacks or blocks, ...": the same effect for two events, read as two triggers.
	var two := _match("^(when|whenever) ~ (enters|attacks|dies|blocks) or (enters|attacks|dies|blocks|is put into a graveyard from the battlefield), (.+)$", line)
	if two != null:
		var second := "dies" if two.get_string(3).to_lower().begins_with("is put into") else two.get_string(3).to_lower()
		var first_t := _trigger_line("%s ~ %s, %s" % [two.get_string(1), two.get_string(2).to_lower(), two.get_string(4)])
		var second_t := _trigger_line("%s ~ %s, %s" % [two.get_string(1), second, two.get_string(4)])
		if not first_t.is_empty() and not second_t.is_empty():
			return [first_t, second_t]
	## Syr Konrad: three headers sharing one effect, "Whenever A, or B, or C, effect".
	var trio := _match("^(when|whenever) (.+?), or (an? [a-z ]+ card (?:is put into|leaves) .+?), or (an? [a-z ]+ card leaves your graveyard), (.+)$", line)
	if trio != null:
		var trio_out: Array = []
		for hdr in [trio.get_string(2), trio.get_string(3), trio.get_string(4)]:
			var tt := _trigger_line("%s %s, %s" % [trio.get_string(1), str(hdr), trio.get_string(5)])
			if tt.is_empty():
				trio_out = []
				break
			trio_out.append(tt)
		if not trio_out.is_empty():
			return trio_out
	## Tectonic Giant: "Whenever ~ attacks or becomes the target of a spell an opponent controls, ...": two triggers.
	var tgt2 := _match("^(when|whenever) ~ attacks or becomes the target of a spell an opponent controls, (.+)$", line)
	if tgt2 != null:
		var at_t := _trigger_with({"on": "ATTACKS"}, tgt2.get_string(2))
		var tg_t := _trigger_with({"on": "BECOMES_TARGET", "opp_only": true}, tgt2.get_string(2))
		if not at_t.is_empty() and not tg_t.is_empty():
			return [at_t, tg_t]
	## "Whenever your commander enters or attacks, ..." (Tome of Legends): two triggers.
	var cmd2 := _match("^(when|whenever) your commander enters or attacks, (.+)$", line)
	if cmd2 != null:
		var ent_t := _trigger_line("%s a commander you control enters, %s" % [cmd2.get_string(1), cmd2.get_string(2)])
		var att_t := _trigger_with({"on": "ATTACKS", "scope": "ANY", "filter": {"controller": "SOURCE_CONTROLLER", "commander": true}}, cmd2.get_string(2))
		if not ent_t.is_empty() and not att_t.is_empty():
			return [ent_t, att_t]
	var trig := _trigger_line(line)
	if not trig.is_empty():
		return [trig]

	# Planeswalker loyalty abilities (CR 606): "+1: ...", "−3: ...", "0: ...". Once per turn, as a sorcery.
	m = _match("^([+−-]?)(\\d+): (.+)$", line)
	if m != null:
		var lr := OracleIr.new()
		if not lr._read_effects(m.get_string(3)):
			return []
		var sign := m.get_string(1)
		var amount := int(m.get_string(2))
		if sign == "−" or sign == "-":
			amount = -amount
		return [{
			"kind": "ACTIVATED", "costs": [{"kind": "LOYALTY", "mana": str(amount)}], "targets": lr._targets,
			"effects": lr._effects, "restrictions": ["LOYALTY"],
		}]

	# Activated: "{1}, {T}: effect" or "Sacrifice ~: effect".
	m = _match("^((?:\\{[^}]+\\}|waterbend \\{\\d+\\}|exile ~ from your graveyard|sacrifice ~|sacrifice (?:a|an|another|two|three|four|\\d+) [a-z' -]+?|tap (?:a|an|two|three|four|\\d+) untapped [a-z' -]+? you control|untap (?:a|an|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|\\d+) tapped [a-z' -]+? you control|return (?:a|an|another) [a-z' -]+? you control to its owner's hand|discard (?:a|an) (?:creature |land |artifact |enchantment |instant |sorcery |nonland )?card|remove (?:a|an|one|two|three|four|five|six|seven|\\d+) [a-z0-9+/-]+ counters? from ~|pay (?:\\{e\\})+|pay life equal to the number of colors in your commanders' color identity|pay \\d+ life|put an? [a-z0-9+/-]+ counter on ~|, )+): (.+)$", line)
	if m == null:
		return []
	var reader := OracleIr.new()
	var costs := reader._costs(m.get_string(1))
	if costs.is_empty() and diag_on:
		diag.append("C:" + m.get_string(1))
	if costs.is_empty() or not reader._read_effects(m.get_string(2)):
		return []
	## CR 605.1a: an activated ability that could add mana, has no target and isn't a loyalty ability is a mana ability (it
	## doesn't use the stack): "Sacrifice a creature: Add {C}{C}." (Ashnod's Altar), and with a rider on itself, "{T}: Add {R} or
	## {G}. ~ doesn't untap during your next untap step." (Mogg Hollows), like pain lands.
	var adds_mana := false
	var only_mana := not reader._effects.is_empty() and reader._targets.is_empty()
	for fx in reader._effects:
		var fk := str((fx as Dictionary).get("kind", ""))
		if fk == "ADD_MANA":
			adds_mana = true
		elif not (fk == "FREEZE" and bool(((fx as Dictionary).get("params", {}) as Dictionary).get("self", false))):
			only_mana = false
	only_mana = only_mana and adds_mana
	## CR 113.6k: "Exile ~ from your graveyard" as a cost, or "Return ~ from your graveyard to ..." as the effect: the ability works
	## only while the card is in your graveyard.
	var restr: Array = []
	var from_gy := false
	for c0 in costs:
		if str((c0 as Dictionary).get("kind", "")) == "EXILE_SELF":
			from_gy = true
	for fx0 in reader._effects:
		if str((fx0 as Dictionary).get("kind", "")) in ["RETURN_SELF_FROM_GY", "RETURN_SELF_HAND"] and m.get_string(2).to_lower().contains("from your graveyard"):
			from_gy = true
	if from_gy:
		restr.append("FROM_GRAVEYARD")
		only_mana = false
	return [{
		"kind": "MANA" if only_mana else "ACTIVATED", "costs": costs, "targets": reader._targets, "effects": reader._effects,
		"restrictions": restr,
	}]


## "Creatures you control get +1/+1", "Equipped creature gets +2/+2 and has menace", cost reductions.
## One keyword line that is really a triggered ability, or {}.
func _keyword_trigger(line: String) -> Dictionary:
	var low := line.to_lower().strip_edges()
	var m: RegExMatch
	if low == "exalted":
		return _kw("ATTACKS_ALONE", {}, [{"kind": "PUMP", "params": {"trigger_object": true, "power": 1, "toughness": 1, "duration": "END_OF_TURN"}}])
	if low == "battle cry":
		return _kw("ATTACKS", {}, [{"kind": "PUMP", "params": {"each": {"controller": "SOURCE_CONTROLLER", "attacking": true, "other": true, "type": "creature"}, "power": 1, "toughness": 0, "duration": "END_OF_TURN"}}])
	m = _match("^afterlife (\\d+)$", low)
	if m != null:
		return _kw("DIES", {}, [{"kind": "CREATE_TOKEN", "params": {"count": int(m.get_string(1)), "spec": {"subtypes": ["Spirit"], "colors": ["W", "B"], "p": "1", "t": "1", "keywords": ["Flying"]}}}])
	m = _match("^annihilator (\\d+)$", low)
	if m != null:
		return _kw("ATTACKS", {}, [{"kind": "SACRIFICE", "params": {"n": int(m.get_string(1)), "who": "EACH_OPPONENT"}}])
	if low == "evolve":
		return _kw("ENTERS_BATTLEFIELD", {"scope": "OTHER", "greater_pt": true, "filter": {"controller": "SOURCE_CONTROLLER", "type": "creature"}}, [{"kind": "PUT_COUNTER", "params": {"self": true, "name": "+1/+1", "n": 1}}])
	if low == "undying":
		return _kw("DIES", {"unless_counter": "+1/+1"}, [{"kind": "RETURN_SELF", "params": {"name": "+1/+1"}}])
	if low == "persist":
		return _kw("DIES", {"unless_counter": "-1/-1"}, [{"kind": "RETURN_SELF", "params": {"name": "-1/-1"}}])
	m = _match("^renown (\\d+)$", low)
	if m != null:
		return _kw("COMBAT_DAMAGE_TO_PLAYER", {"unless_counter": "renowned"}, [
			{"kind": "PUT_COUNTER", "params": {"self": true, "name": "+1/+1", "n": int(m.get_string(1))}},
			{"kind": "PUT_COUNTER", "params": {"self": true, "name": "renowned", "n": 1}}])
	m = _match("^fabricate (\\d+)$", low)
	if m != null:
		return _kw("ENTERS_BATTLEFIELD", {}, [{"kind": "FABRICATE", "params": {"n": int(m.get_string(1))}}])
	if low == "cascade":
		return _kw("SPELL_CAST", {"scope_self": true}, [{"kind": "CASCADE", "params": {}}])
	## CR 702.92: living weapon - a 0/0 black Phyrexian Germ token, then attach this Equipment to it.
	if low == "living weapon":
		return _kw("ENTERS_BATTLEFIELD", {}, [{"kind": "LIVING_WEAPON", "params": {}}])
	## CR 702.163 For Mirrodin! (2/2 red Rebel), CR 702.182 job select (1/1 colorless Hero): token, then attach.
	if low == "for mirrodin!":
		return _kw("ENTERS_BATTLEFIELD", {}, [{"kind": "EQUIP_TOKEN", "params": {"spec": {"subtypes": ["Rebel"], "colors": ["R"], "p": "2", "t": "2"}}}])
	if low == "job select":
		return _kw("ENTERS_BATTLEFIELD", {}, [{"kind": "EQUIP_TOKEN", "params": {"spec": {"subtypes": ["Hero"], "colors": [], "p": "1", "t": "1"}}}])
	## CR 702.70 poisonous N, CR 702.115 ingest: combat damage to a player.
	m = _match("^poisonous (\\d+)$", low)
	if m != null:
		return _kw("COMBAT_DAMAGE_TO_PLAYER", {}, [{"kind": "POISON", "params": {"n": int(m.get_string(1))}}])
	if low == "ingest":
		return _kw("COMBAT_DAMAGE_TO_PLAYER", {}, [{"kind": "EXILE_TOP", "params": {"n": 1, "who": "DEFENDER"}}])
	## CR 702.68 frenzy N: whenever it attacks and isn't blocked, +N/+0.
	m = _match("^frenzy (\\d+)$", low)
	if m != null:
		return _kw("NOT_BLOCKED", {}, [{"kind": "PUMP", "params": {"self": true, "power": int(m.get_string(1)), "toughness": 0, "duration": "END_OF_TURN"}}])
	## CR 702.130 afflict N: whenever it becomes blocked, defending player loses N life.
	m = _match("^afflict (\\d+)$", low)
	if m != null:
		return _kw("BECOMES_BLOCKED", {}, [{"kind": "LOSE_LIFE", "params": {"n": int(m.get_string(1)), "who": "DEFENDER"}}])
	## CR 702.121 melee: +1/+1 for each opponent you attacked this combat (one in a duel).
	if low == "melee":
		return _kw("ATTACKS", {}, [{"kind": "PUMP", "params": {"self": true, "power": 1, "toughness": 1, "duration": "END_OF_TURN"}}])
	## CR 702.134 mentor: +1/+1 counter on target attacking creature with lesser power.
	if low == "mentor":
		return _kw("ATTACKS", {}, [{"kind": "MENTOR", "params": {}}])
	## CR 702.149 training: attacks with another creature with greater power: +1/+1 counter.
	if low == "training":
		return _kw("ATTACKS", {"with_greater_power": true}, [{"kind": "PUT_COUNTER", "params": {"self": true, "name": "+1/+1", "n": 1}}])
	## CR 702.181 mobilize N.
	m = _match("^mobilize (\\d+)$", low)
	if m != null:
		return _kw("ATTACKS", {}, [{"kind": "MOBILIZE", "params": {"n": int(m.get_string(1))}}])
	## CR 702.189 firebending N.
	m = _match("^firebending (\\d+)$", low)
	if m != null:
		return _kw("ATTACKS", {}, [{"kind": "FIREBEND", "params": {"n": int(m.get_string(1))}}])
	## CR 702.191 increment.
	if low == "increment":
		return _kw("SPELL_CAST", {"filter": {"controller": "SOURCE_CONTROLLER"}}, [{"kind": "INCREMENT", "params": {}}])
	## CR 702.110 exploit.
	if low == "exploit":
		return _kw("ENTERS_BATTLEFIELD", {}, [{"kind": "EXPLOIT", "params": {}}])
	## CR 702.165 backup N.
	m = _match("^backup (\\d+)$", low)
	if m != null:
		return {"kind": "TRIGGERED", "trigger": {"on": "ENTERS_BATTLEFIELD"}, "costs": [], "restrictions": [],
			"targets": [{"id": 0, "kind": "PERMANENT", "count": 1, "query": {"type": "creature", "controller": "SOURCE_CONTROLLER"}}],
			"effects": [{"kind": "BACKUP", "params": {"target": 0, "n": int(m.get_string(1))}}]}
	## CR 702.147 decayed: when it attacks, sacrifice it at end of combat.
	if low == "decayed":
		return _kw("ATTACKS", {}, [{"kind": "MARK", "params": {"self": true, "mark": "sacrifice at end of combat"}}])
	## CR 702.39 provoke: target creature defending player controls untaps and blocks it if able.
	if low == "provoke":
		return {"kind": "TRIGGERED", "trigger": {"on": "ATTACKS"}, "costs": [], "restrictions": [],
			"targets": [{"id": 0, "kind": "PERMANENT", "count": 1, "optional": true, "query": {"type": "creature", "controller": "OPPONENT"}}],
			"effects": [{"kind": "PROVOKE", "params": {"target": 0}}]}
	## CR 702.98 unleash, CR 702.104 tribute N, CR 702.38 amplify N, CR 702.82 devour N, CR 702.44 sunburst,
	## CR 702.156 ravenous, CR 702.72 champion: decided as it enters.
	for kw_enter in ["unleash", "sunburst", "ravenous"]:
		if low == kw_enter:
			return _kw("ENTERS_BATTLEFIELD", {}, [{"kind": "AS_ENTERS", "params": {"what": kw_enter}}])
	m = _match("^(tribute|amplify|devour) (\\d+)$", low)
	if m != null:
		return _kw("ENTERS_BATTLEFIELD", {}, [{"kind": "AS_ENTERS", "params": {"what": m.get_string(1), "n": int(m.get_string(2))}}])
	m = _match("^champion an? ([a-z]+)$", low)
	if m != null:
		return _kw("ENTERS_BATTLEFIELD", {}, [{"kind": "CHAMPION", "params": {"type": m.get_string(1)}}])
	## CR 702.40 storm, 702.69 gravestorm, 702.60 ripple N, 702.50 epic: when you cast it.
	if low == "storm" or low == "gravestorm":
		return _kw("SPELL_CAST", {"scope_self": true}, [{"kind": "STORM", "params": {"grave": low == "gravestorm"}}])
	m = _match("^ripple (\\d+)$", low)
	if m != null:
		return _kw("SPELL_CAST", {"scope_self": true}, [{"kind": "RIPPLE", "params": {"n": int(m.get_string(1))}}])
	## CR 702.95 soulbond: pair as this or another creature enters.
	if low == "soulbond":
		return _kw("ENTERS_BATTLEFIELD", {"scope": "ANY", "filter": {"type": "creature", "controller": "SOURCE_CONTROLLER"}}, [{"kind": "SOULBOND", "params": {}}])
	## CR 702.105: dethrone - attacking the player with the most life (or tied) puts a +1/+1 counter on it.
	if low == "dethrone":
		return _kw("ATTACKS", {}, [{"kind": "PUT_COUNTER", "params": {"self": true, "name": "+1/+1", "n": 1, "if_defender_most_life": true}}])
	return {}


## Keyword lines that turn into several abilities: echo, vanishing, fading, cumulative upkeep, extort,
## bloodthirst, bushido, flanking, rampage, enlist. A comma list of them ("flanking, bushido 1") is read part by part.
func _keyword_multi(line: String) -> Array:
	var low := line.to_lower().strip_edges()
	var out: Array = _keyword_one(low)
	if not out.is_empty():
		return out
	if not low.contains(", ") or low.contains(":"):
		return []
	for part in low.split(", "):
		var got := _keyword_one(str(part).strip_edges())
		if got.is_empty():
			if not KeywordDb.line_is_handled(str(part)):
				return []
			continue
		out.append_array(got)
	return out


func _keyword_one(low: String) -> Array:
	var m: RegExMatch
	## CR 702.43 modular N: enters with N +1/+1 counters; when it dies, you may put them on target artifact creature.
	m = _match("^modular (\\d+)$", low)
	if m != null:
		return [
			_kw("ENTERS_BATTLEFIELD", {}, [{"kind": "AS_ENTERS", "params": {"what": "modular", "n": int(m.get_string(1))}}]),
			{"kind": "TRIGGERED", "trigger": {"on": "DIES"}, "costs": [], "restrictions": [],
				"targets": [{"id": 0, "kind": "PERMANENT", "count": 1, "optional": true, "query": {"type": "artifact"}}],
				"effects": [{"kind": "MOVE_COUNTERS", "params": {"target": 0, "name": "+1/+1"}}]},
		]
	## CR 702.58 graft N: enters with N counters; whenever another creature enters, you may move one onto it.
	m = _match("^graft (\\d+)$", low)
	if m != null:
		return [
			_kw("ENTERS_BATTLEFIELD", {}, [{"kind": "AS_ENTERS", "params": {"what": "graft", "n": int(m.get_string(1))}}]),
			_kw("ENTERS_BATTLEFIELD", {"scope": "OTHER", "filter": {"type": "creature"}}, [{"kind": "GRAFT_MOVE", "params": {}}]),
		]
	## CR 702.46 soulshift N.
	m = _match("^soulshift (\\d+)$", low)
	if m != null:
		return [{"kind": "TRIGGERED", "trigger": {"on": "DIES"}, "costs": [], "restrictions": [],
			"targets": [{"id": 0, "kind": "CARD_IN_ZONE", "count": 1, "optional": true, "query": {"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER", "subtype": "Spirit", "mv_max": int(m.get_string(1))}}],
			"effects": [{"kind": "RETURN_FROM_GRAVEYARD", "params": {"target": 0, "to": "HAND"}}]}]
	var upkeep := {"on": "BEGIN_STEP", "step": "UPKEEP", "whose": "YOURS"}
	m = _match("^echo[ —-]+((?:\\{[^}]+\\})+)$", low)
	if m != null:
		return [
			_kw("ENTERS_BATTLEFIELD", {}, [{"kind": "PUT_COUNTER", "params": {"self": true, "name": "echo", "n": 1}}]),
			_kw_trig(upkeep, [{"kind": "ECHO", "params": {"cost": m.get_string(1).to_upper()}}]),
		]
	m = _match("^vanishing (\\d+)$", low)
	if m != null:
		return [
			_kw("ENTERS_BATTLEFIELD", {}, [{"kind": "PUT_COUNTER", "params": {"self": true, "name": "time", "n": int(m.get_string(1))}}]),
			_kw_trig(upkeep, [{"kind": "COUNTDOWN", "params": {"counter": "time", "mode": "vanishing"}}]),
		]
	m = _match("^fading (\\d+)$", low)
	if m != null:
		return [
			_kw("ENTERS_BATTLEFIELD", {}, [{"kind": "PUT_COUNTER", "params": {"self": true, "name": "fade", "n": int(m.get_string(1))}}]),
			_kw_trig(upkeep, [{"kind": "COUNTDOWN", "params": {"counter": "fade", "mode": "fading"}}]),
		]
	m = _match("^cumulative upkeep[ —-]+((?:\\{[^}]+\\})+)$", low)
	if m != null:
		return [_kw_trig(upkeep, [{"kind": "CUMULATIVE_UPKEEP", "params": {"cost": m.get_string(1).to_upper(), "life": 0}}])]
	m = _match("^cumulative upkeep[ —-]+pay (\\d+) life$", low)
	if m != null:
		return [_kw_trig(upkeep, [{"kind": "CUMULATIVE_UPKEEP", "params": {"cost": "", "life": int(m.get_string(1))}}])]
	if low == "extort":
		return [_kw("SPELL_CAST", {"filter": {"controller": "SOURCE_CONTROLLER"}}, [{"kind": "EXTORT", "params": {}}])]
	m = _match("^bloodthirst (\\d+)$", low)
	if m != null:
		return [_kw("ENTERS_BATTLEFIELD", {}, [{"kind": "PUT_COUNTER", "params": {"self": true, "name": "+1/+1", "n": int(m.get_string(1)), "if_opp_damaged": true}}])]
	m = _match("^bushido (\\d+)$", low)
	if m != null:
		var n := int(m.get_string(1))
		var pump := [{"kind": "PUMP", "params": {"self": true, "power": n, "toughness": n, "duration": "END_OF_TURN"}}]
		return [_kw("BLOCKS", {}, pump), _kw("BECOMES_BLOCKED", {}, pump.duplicate(true))]
	if low == "flanking":
		return [_kw("BECOMES_BLOCKED", {}, [{"kind": "FLANKING", "params": {}}])]
	m = _match("^rampage (\\d+)$", low)
	if m != null:
		return [_kw("BECOMES_BLOCKED", {}, [{"kind": "RAMPAGE", "params": {"n": int(m.get_string(1))}}])]
	if low == "enlist":
		return [_kw("ATTACKS", {}, [{"kind": "ENLIST", "params": {}}])]
	return []


func _kw_trig(trig: Dictionary, effects: Array) -> Dictionary:
	return {"kind": "TRIGGERED", "trigger": trig.duplicate(), "costs": [], "targets": [], "effects": effects, "restrictions": []}


func _kw(on: String, extra: Dictionary, effects: Array) -> Dictionary:
	var trig := {"on": on}
	for k in extra.keys():
		trig[k] = extra[k]
	return {"kind": "TRIGGERED", "trigger": trig, "costs": [], "targets": [], "effects": effects, "restrictions": []}



func _st(spec: Dictionary) -> Dictionary:
	return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": spec}


const TYPE_WORDS := ["artifact", "creature", "enchantment", "land", "planeswalker"]


## A quoted ability granted to another permanent reads completely: every line of it becomes an ability with nothing left unread.
static func quote_reads(text: String) -> bool:
	var d := CardDefinition.new()
	d.name = "~"
	d.type_line = "Creature"
	d.oracle_text = text
	var abs_found := translate_permanent(d)
	if abs_found.is_empty():
		return false
	for a in abs_found:
		var ab := a as Ability
		if ab == null or ab.unparsed:
			return false
		for fx in ab.effects:
			if fx is AbilityEffect and (fx as AbilityEffect).kind == &"NOTE_UNREAD":
				return false
	return true


## "Spend this mana only to <what>": {query, abilities, ability_query, no_spells} for RulesEngine._mana_restriction_ok, {} when
## not understood. Kinds of spells (instant, sorcery, artifact, creature ...) and "activate abilities [of artifacts]".
func _spend_only(what: String) -> Dictionary:
	var w := what.to_lower().strip_edges().trim_suffix(".")
	var spec := {"abilities": false}
	var spells_q: Variant = null
	var parts := w.split(" or activate ")
	var cast_part := parts[0]
	if cast_part.begins_with("activate "):
		spec["no_spells"] = true
		spec["abilities"] = true
		cast_part = ""
		var only_ab := _match("^activate abilit(?:y|ies)(?: of (?:an? )?([a-z]+?)s?)?$", w)
		if only_ab == null:
			return {}
		if only_ab.get_string(1) != "":
			spec["ability_query"] = {"type": only_ab.get_string(1)}
		spec["query"] = {}
		return spec
	var card_types := ["instant", "sorcery", "artifact", "creature", "enchantment", "planeswalker", "battle"]
	if cast_part in ["cast spells", "cast a spell"]:
		## ("Spend this mana only to cast spells.": any spell, but not abilities)
		spec["query"] = {}
	else:
		var cm := _match("^cast (?:an? )?(.+?) spells?$", cast_part)
		if cm == null:
			return {}
		var kinds := cm.get_string(1).replace(", and/or ", " or ").replace(" and/or ", " or ").replace(", and ", " or ").replace(", or ", " or ") \
			.replace(", ", " or ").replace(" and ", " or ").split(" or ", false)
		var types: Array = []
		var specs: Array = []
		for k in kinds:
			var kk := str(k).strip_edges().trim_prefix("a ").trim_prefix("an ")
			if kk in card_types:
				types.append(kk)
				specs.append({"type": kk})
				continue
			## "Dragon spells" / "legendary spells" / "Elf creature spells": a subtype or supertype, as a card filter reads it.
			var fq: Variant = _card_filter(kk)
			if not (fq is Dictionary) or (fq as Dictionary).is_empty():
				return {}
			specs.append(fq)
		if types.size() == specs.size():
			spells_q = {"type": types[0]} if types.size() == 1 else {"type_any": types}
		else:
			spells_q = specs[0] if specs.size() == 1 else {"any": specs}
		spec["query"] = spells_q
	if parts.size() > 1:
		var ab := _match("^(?:an )?abilit(?:y|ies)(?: of (?:an? )?([a-z]+?)(?:s| sources?)?)?$", parts[1])
		if ab == null:
			return {}
		spec["abilities"] = true
		var abw := ab.get_string(1)
		if abw == "":
			spec["ability_query"] = {}
		elif abw in card_types:
			spec["ability_query"] = {"type": abw}
		else:
			var aq: Variant = _card_filter(abw)
			if not (aq is Dictionary) or (aq as Dictionary).is_empty():
				return {}
			spec["ability_query"] = aq
	return spec


## What "You may <verb> <what> from the top of your library" allows: {lands: bool, spells: [query, ...]} ({} when not understood).
func _play_from_top(verb: String, what: String) -> Dictionary:
	var out := {"lands": verb.begins_with("play lands"), "spells": []}
	var w := what.strip_edges()
	if verb == "play" and w == "lands":
		out["lands"] = true
		return out
	if verb == "play" and w == "cards":
		out["lands"] = true
		out["spells"] = [{}]
		return out
	if not w.ends_with("spells") or w.contains(" with ") or w.contains(" that "):
		return {}
	var words := w.trim_suffix("spells").strip_edges()
	if words == "":
		out["spells"] = [{}]
		return out
	for part in words.replace(", and ", ", ").replace(", or ", ", ").replace(" and ", ", ").replace(" or ", ", ").split(",", false):
		var p := str(part).strip_edges()
		if p in ["creature", "instant", "sorcery", "artifact", "enchantment", "planeswalker", "battle", "kindred"]:
			(out["spells"] as Array).append({"type": p})
		elif p in ["legendary", "historic"] or p.contains(" "):
			return {}
		elif p != "":
			(out["spells"] as Array).append({"subtype": _cap(p)})
	return out if not (out["spells"] as Array).is_empty() else {}


## Statics the Commander precons use: Auras ("enchanted creature ..."), equipment that counts, conditional
## abilities (celebration, corrupted, eminence), imprint, graveyard statics, flash grants. {} when not one of them.
func _precon_static(line: String) -> Dictionary:
	var m: RegExMatch
	var low := line.to_lower().strip_edges().trim_suffix(".")
	# 'Enchanted creature has "{T}: ~ deals 1 damage to any target."' / 'Equipped creature gets +1/+1 and has "Whenever ~ deals
	# combat damage to a player, draw a card."': the quoted ability is the creature's own (LayerManager.granted_abilities).
	m = _match("^(enchanted|equipped) (creature|permanent|land|artifact) (.*?)\\bha(?:s|ve) \"(.+)\"$", low)
	if m != null:
		var qm := RegEx.create_from_string("\"(.+)\"\\.?$").search(line.strip_edges())
		if qm != null:
			var gscope := "ENCHANTED" if m.get_string(1) == "enchanted" else "EQUIPPED"
			var ghead := m.get_string(3).strip_edges().trim_suffix(",").strip_edges().trim_suffix(" and").strip_edges().trim_suffix(",")
			var gspec: Dictionary = {"scope": gscope} if ghead == "" else _attached_clauses(ghead, gscope)
			if not gspec.is_empty() and quote_reads(qm.get_string(1)):
				gspec["grant_text"] = qm.get_string(1)
				return _st(gspec)
	## "As long as ~ has a +1/+1 counter on it, it can attack as though it didn't have defender." (Skyclave Sentinel, Pillar of War:
	## RulesEngine._defender_ignored reads attack_despite_defender_self, CR 702.3b)
	m = _match("^as long as (.+?), (?:~|it) can attack as though it didn't have defender$", low)
	if m != null:
		var adc := _condition(m.get_string(1))
		if adc.is_empty():
			return {}
		return _st({"attack_despite_defender_self": true, "condition": adc})
	## Soulbond (CR 702.95): "As long as ~ is paired with another creature, both creatures have flying." / "... each of those creatures
	## gets +1/+1." / '... each of those creatures has "{R}: ~ gets +1/+0 until end of turn."' (scope PAIRED: it and its partner)
	m = _match("^as long as ~ is paired with another creature, (?:both creatures|each of those creatures) (have|has|gets?) (.+)$", low)
	if m != null:
		var pspec := {"scope": "PAIRED"}
		var prest := m.get_string(2).strip_edges()
		if m.get_string(1).begins_with("get"):
			var ppt := _match("^([+-]\\d+)/([+-]\\d+)$", prest)
			if ppt == null:
				return {}
			pspec["power"] = int(ppt.get_string(1))
			pspec["toughness"] = int(ppt.get_string(2))
		elif prest.begins_with("\""):
			var pqm := RegEx.create_from_string("\"(.+)\"\\.?$").search(line.strip_edges())
			if pqm == null or not quote_reads(pqm.get_string(1).strip_edges().trim_suffix(".")):
				return {}
			pspec["grant_text"] = pqm.get_string(1).strip_edges().trim_suffix(".")
		else:
			var pkw := _keywords(prest)
			if pkw.is_empty():
				return {}
			pspec["keywords"] = pkw
		return _st(pspec)
	## 'Creatures you control have "{T}: Add one mana of any color."' / 'Commander creatures you own have menace and "Whenever ...".'
	## (a group granted a quoted ability while this permanent is on the battlefield: LayerManager.granted_abilities)
	m = _match("^(.+?) have (?:([a-z ,]+?) and )?\"(.+)\"$", low)
	if m != null and not m.get_string(1).begins_with("enchanted") and not m.get_string(1).begins_with("equipped") and not m.get_string(1).begins_with("~"):
		var gqm := RegEx.create_from_string("\"(.+)\"\\.?$").search(line.strip_edges())
		var gsub := m.get_string(1)
		var gq := {}
		if gsub == "commander creatures you own":
			gq = {"commander": true, "type": "creature", "owner": "SOURCE_CONTROLLER"}
		else:
			gq = _event_subject(gsub, false)
			if not gq.has("controller"):
				gq = {}
		if not gq.is_empty() and gqm != null and quote_reads(gqm.get_string(1).strip_edges().trim_suffix(".")):
			var gs2 := {"scope": "ALL", "query": gq, "grant_text": gqm.get_string(1).strip_edges().trim_suffix(".")}
			if m.get_string(2) != "":
				var gk2 := _keywords(m.get_string(2).strip_edges().trim_suffix(","))
				if gk2.is_empty():
					return {}
				gs2["keywords"] = gk2
			return _st(gs2)
	# "Enchanted creature gets +4/+4, has flying and first strike, and is an Angel in addition to its other types."
	m = _match("^enchanted (creature|permanent) (.+)$", low)
	if m != null:
		var spec := _attached_clauses(m.get_string(2), "ENCHANTED")
		if not spec.is_empty():
			return _st(spec)
	## "Prevent all combat damage that would be dealt to and dealt by enchanted creature / ~ / creatures you control." (two shields)
	m = _match("^prevent all (combat )?damage that would be dealt to and dealt by (enchanted creature|~|creatures you control)$", low)
	if m != null:
		var co := m.get_string(1) != ""
		var who := m.get_string(2)
		if who == "creatures you control":
			var cyq := {"type": "creature", "controller": "SOURCE_CONTROLLER"}
			return _st({"scope": "NONE", "prevent_damage": [{"combat_only": co, "to": "QUERY", "to_query": cyq, "from": "ANY"},
				{"combat_only": co, "to": "ANY", "from": "QUERY", "from_query": cyq}]})
		var wk := "SELF" if who == "~" else "ENCHANTED"
		return _st({"scope": "NONE", "prevent_damage": [{"combat_only": co, "to": wk, "from": "ANY"}, {"combat_only": co, "to": "ANY", "from": wk}]})
	## A permanent's prevention: "Prevent all damage that would be dealt to ~ by creatures." / "... dealt by enchanted creature." /
	## "Prevent all damage that would be dealt to creatures you control." / "Prevent all combat damage that would be dealt to you by
	## unblocked creatures." (RulesEngine._static_prevents, CR 615) - only while the permanent is on the battlefield.
	m = _match("^prevent all (combat )?damage that would be dealt (?:to (~|enchanted creature|you|(?:[a-z ]*?)creatures?(?: tokens)?(?: you control| your opponents control)?)(?: by ([a-z' ]+))?|by (enchanted creature|equipped creature|~))$", low)
	if m != null and not (m.get_string(2) == "~" and m.get_string(3) == "") and not low.contains("this turn"):
		var pd := {"combat_only": m.get_string(1) != "", "to": "ANY", "from": "ANY"}
		var pto := m.get_string(2)
		if m.get_string(4) != "":
			## ("... dealt by ~": the permanent itself; "... by enchanted / equipped creature": what it's attached to)
			pd["from"] = "SELF" if m.get_string(4) == "~" else "ENCHANTED"
		elif pto == "~":
			pd["to"] = "SELF"
		elif pto == "enchanted creature":
			pd["to"] = "ENCHANTED"
		elif pto == "you":
			pd["to"] = "YOU"
		else:
			var ptq := _event_subject(pto, false)
			if ptq.is_empty():
				return {}
			pd["to"] = "QUERY"
			pd["to_query"] = ptq
		if m.get_string(3) != "":
			var pfq := _source_group(m.get_string(3))
			if pfq.is_empty():
				return {}
			pd["from"] = "QUERY"
			pd["from_query"] = pfq
		return _st({"scope": "NONE", "prevent_damage": pd})
	## "Equipped creature gets +10/+10 and loses flying." (Colossus Hammer) and the other clause lists, for Equipment
	m = _match("^equipped creature (.+)$", low)
	if m != null:
		var espec := _attached_clauses(m.get_string(1), "EQUIPPED")
		if not espec.is_empty():
			return _st(espec)
	# "All creatures attack each combat if able." (Grand Melee) / "Creatures your opponents control attack each combat if able."
	m = _match("^(all creatures|creatures your opponents control|creatures you control) attack each combat if able$", low)
	if m != null:
		var maq := {"type": "creature"}
		if m.get_string(1) == "creatures your opponents control":
			maq["controller"] = "OPPONENT"
		elif m.get_string(1) == "creatures you control":
			maq["controller"] = "SOURCE_CONTROLLER"
		return _st({"scope": "NONE", "must_attack": true, "query": maq})
	# "You may play lands from the top of your library." (Courser of Kruphix) / "You may cast creature spells from the top of your
	# library." (Elven Chorus) / "You may play lands and cast spells from the top of your library." (Future Sight): the top card
	# only (RulesEngine.can_play_from_top).
	m = _match("^you may (play lands and cast|play lands and play|play|cast) (.+?) from the top of your library$", low)
	if m != null:
		var pft := _play_from_top(m.get_string(1), m.get_string(2))
		if not pft.is_empty():
			return _st({"scope": "NONE", "play_from_top": pft})
	# "You may play lands from your graveyard." (Crucible of Worlds, Ramunap Excavator): any land card there, as the land drop.
	m = _match("^you may (play lands and cast|play|cast) (.+?) from your graveyard$", low)
	if m != null:
		var pfg := _play_from_top(m.get_string(1), m.get_string(2))
		if not pfg.is_empty():
			return _st({"scope": "NONE", "play_from_graveyard": pfg})
	# "Whenever enchanted land is tapped for mana, its controller adds an additional {G}." (Wild Growth, Fertile Ground, Utopia
	# Sprawl): a triggered mana ability (CR 605.1b), kept as the Aura's spec and added as the land makes its mana.
	m = _match("^whenever enchanted (land|forest|plains|island|swamp|mountain) is tapped for mana, its controller adds an additional (.+)$", low)
	if m != null:
		var extra := _mana_text(line.strip_edges().trim_suffix(".").substr(line.to_lower().find("additional ") + 11))
		if extra != "" and not extra.contains("OPP") and not extra.contains("OWN") and not extra.contains("CI"):
			return _st({"scope": "ENCHANTED", "extra_mana": extra})
	# "Equipped creature gets +1/+1 for each artifact and/or enchantment you control."
	m = _match("^equipped creature gets \\+1/\\+1 for each (artifact and/or enchantment|artifact|creature|enchantment|land|equipment)s? you control$", low)
	if m != null:
		var per := {"controller": "SOURCE_CONTROLLER"}
		if m.get_string(1) == "artifact and/or enchantment":
			per["type_any"] = ["artifact", "enchantment"]
		elif m.get_string(1) == "equipment":
			per["subtype"] = "Equipment"
		else:
			per["type"] = m.get_string(1)
		return _st({"scope": "EQUIPPED", "power": 1, "toughness": 1, "per": per})
	# "Equipped creature gets +X/+X, where X is the greatest mana value among your commanders."
	if _match("^equipped creature gets \\+x/\\+x, where x is the greatest mana value among your commanders$", low) != null:
		return _st({"scope": "EQUIPPED", "power": 1, "toughness": 1, "x_commander_mv": true})
	# Celebration: "As long as two or more nonland permanents entered the battlefield under your control this turn,
	# ~ is a Dragon with base power and toughness 4/4, flying, and "{R}: Dragons you control get +1/+0 until end of turn.""
	m = _match("^as long as (two|three|\\d+) or more nonland permanents entered the battlefield under your control this turn, ~ (.+)$", line.strip_edges().trim_suffix("."))
	if m != null:
		var cspec := _self_becomes(m.get_string(2))
		if not cspec.is_empty():
			(cspec["static"] as Dictionary)["condition"] = {"celebration": _num(m.get_string(1))}
			return cspec
	# Corrupted: "As long as an opponent has three or more poison counters, creatures you control with toxic have lifelink."
	m = _match("^as long as an opponent has (three|\\d+) or more poison counters, creatures you control with ([a-z]+) have ([a-z ,]+)$", low)
	if m != null:
		var kwc := _keywords(m.get_string(3))
		if not kwc.is_empty():
			return _st({"scope": "ALL", "query": {"controller": "SOURCE_CONTROLLER", "type": "creature", "keyword": _cap(m.get_string(2))},
				"keywords": kwc, "condition": {"opp_poison_min": _num(m.get_string(1))}})
	# Eminence: "As long as ~ is in the command zone or on the battlefield, other Sphinx spells you cast cost {1} less to cast."
	m = _match("^as long as ~ is in the command zone or on the battlefield, (other )?([a-z]+) spells you cast cost \\{(\\d)\\} less to cast$", low)
	if m != null:
		var ef := {"type": "creature"} if m.get_string(2) == "creature" else {"subtype": _cap(m.get_string(2))}
		if m.get_string(1) != "":
			ef["other"] = true
		return _st({"scope": "SELF", "cost_reduction": {"amount": int(m.get_string(3)), "filter": ef}, "command_zone": true})
	# Imprint (Duplicant): it has the power, toughness and creature types of the last creature card exiled with it.
	if _match("^as long as a card exiled with ~ is a creature card, ~ has the power, toughness, and creature types of the last creature card exiled with (?:it|~)\\. it's still an? [a-z]+$", low) != null:
		return _st({"scope": "SELF", "imprint_pt": true})
	# "Other nontoken creatures you control get +1/+1 and have vigilance." / "Other creatures you control with flying have indestructible."
	m = _match("^(other )?(nontoken )?creatures you control( with [a-z]+)? (?:get ([+-]\\d+)/([+-]\\d+)(?: and (?:have|gain) ([a-z ,]+?))?|(?:have|gain) ([a-z ,]+?))$", low)
	if m != null and (m.get_string(2) != "" or m.get_string(3) != ""):
		var kt := m.get_string(6) if m.get_string(6) != "" else m.get_string(7)
		var kws := _keywords(kt) if kt != "" else []
		if kt != "" and kws.is_empty():
			return {}
		var q := {"controller": "SOURCE_CONTROLLER", "type": "creature"}
		if m.get_string(2) != "":
			q["nontoken"] = true
		if m.get_string(3) != "":
			q["keyword"] = _cap(m.get_string(3).trim_prefix(" with "))
		var sp := {"scope": "OTHERS" if m.get_string(1) != "" else "ALL", "query": q}
		if m.get_string(4) != "":
			sp["power"] = int(m.get_string(4))
			sp["toughness"] = int(m.get_string(5))
		if not kws.is_empty():
			sp["keywords"] = kws
		return _st(sp)
	# "~ has hexproof as long as it's untapped." / "~ gets +1/+1 as long as it's tapped."
	m = _match("^~ (?:has|gains) ([a-z ,]+?) as long as (?:it's|~ is) (untapped|tapped)$", low)
	if m != null:
		var kwu := _keywords(m.get_string(1))
		if not kwu.is_empty():
			return _st({"scope": "SELF", "keywords": kwu, "condition": {"untapped": m.get_string(2) == "untapped"}})
	# "Each creature you control with a +1/+1 counter on it has trample." / "Creatures you control with a +1/+1 counter on them have flying."
	m = _match("^(?:each creature|creatures) you control with an? ([+-]\\d+/[+-]\\d+|[a-z]+) counters? on (?:it|them) (?:has|have|gains?) ([a-z ,]+)$", low)
	if m != null:
		var kwc2 := _keywords(m.get_string(2))
		if not kwc2.is_empty():
			return _st({"scope": "ALL", "query": {"controller": "SOURCE_CONTROLLER", "type": "creature", "has_counter": m.get_string(1)}, "keywords": kwc2})
	# Anger: "As long as ~ is in your graveyard and you control a Mountain, creatures you control have haste."
	m = _match("^as long as ~ is in your graveyard and you control an? ([a-z]+), creatures you control have ([a-z ,]+)$", low)
	if m != null:
		var kwg := _keywords(m.get_string(2))
		if not kwg.is_empty():
			return _st({"scope": "ALL", "query": {"controller": "SOURCE_CONTROLLER", "type": "creature"}, "keywords": kwg,
				"from_graveyard": true, "condition": {"controls": {"controller": "SOURCE_CONTROLLER", "subtype": _cap(m.get_string(1))}}})
	# "You may cast green creature spells as though they had flash." (CR 702.8 via a static, Yeva / Shimmer Myr)
	m = _match("^you may cast (?:(white|blue|black|red|green) )?(creature|artifact|enchantment|instant|sorcery) spells as though they had flash$", low)
	if m != null:
		var fq := {"type": m.get_string(2)}
		if m.get_string(1) != "":
			fq["color"] = COLOR_LETTERS[m.get_string(1)]
		return _st({"scope": "SELF", "flash_for": fq})
	return {}


## The clauses after "enchanted creature" / "equipped creature": "gets +4/+4, has flying and first strike, and is an
## Angel in addition to its other types", "loses all abilities and is a green Elk creature with base power and
## toughness 3/3", "is a colorless land with "{T}: Add {C}" and loses all other card types and abilities",
## "is a Vehicle artifact with crew 5 and it loses all other card types", "doesn't untap during its controller's untap
## step unless that player is the monarch". {} when a clause isn't understood.
func _attached_clauses(text: String, scope: String) -> Dictionary:
	var t := text.strip_edges().trim_suffix(".")
	var spec := {"scope": scope}
	var m: RegExMatch
	## "... can't attack or block, and its activated abilities can't be activated [unless they're mana abilities]." (Arrest,
	## Lawmage's Binding): the rest as usual plus a lock on the enchanted permanent's activated abilities (activation_locked).
	m = _match("^(.+?),? and its activated abilities can't be activated( unless they're mana abilities)?$", t)
	if m == null:
		m = _match("^()its activated abilities can't be activated( unless they're mana abilities)?$", t)
	if m != null:
		var rest := {"scope": scope} if m.get_string(1) == "" else _attached_clauses(m.get_string(1), scope)
		if rest.is_empty():
			return {}
		rest["no_activate"] = {"mana_too": m.get_string(2) == ""}
		return rest
	m = _match("^loses all abilities and is an? (white |blue |black |red |green |colorless )?([a-z]+) creature with base power and toughness (\\d+)/(\\d+)$", t)
	if m != null:
		spec["lose_abilities"] = true
		spec["set_type_line"] = "Creature — %s" % _cap(m.get_string(2))
		spec["base_pt"] = [int(m.get_string(3)), int(m.get_string(4))]
		return spec
	m = _match("^is a colorless land with \"\\{t\\}: add (\\{[wubrgc]\\})\" and loses all other card types and abilities$", t)
	if m != null:
		spec["lose_abilities"] = true
		spec["set_type_line"] = "Land"
		spec["grant_mana"] = m.get_string(1).to_upper()
		return spec
	m = _match("^is a vehicle artifact with crew (\\d+) and it loses all other card types$", t)
	if m != null:
		spec["set_type_line"] = "Artifact — Vehicle"
		spec["grant_kw"] = {"crew": int(m.get_string(1))}
		return spec
	if _match("^doesn't untap during its controller's untap step unless that player is the monarch$", t) != null:
		spec["doesnt_untap"] = true
		spec["unless_monarch"] = true
		return spec
	if _match("^doesn't untap during its controller's untap step$", t) != null:
		spec["doesnt_untap"] = true
		return spec
	m = _match("^has base power and toughness (\\d+)/(\\d+)$", t)
	if m != null:
		spec["base_pt"] = [int(m.get_string(1)), int(m.get_string(2))]
		return spec
	if _match("^can't attack or block$", t) != null:
		spec["cant_attack_block"] = true
		return spec
	## "Enchanted creature gets +2/+2 and is goaded." (CR 701.15: it attacks each combat if able, and a player other than you)
	m = _match("^(.+?),? and is goaded$", t)
	if m == null:
		m = _match("^()is goaded$", t)
	if m != null:
		var grest := {"scope": scope} if m.get_string(1) == "" else _attached_clauses(m.get_string(1), scope)
		if grest.is_empty():
			return {}
		grest["goaded"] = true
		return grest
	if _match("^can't attack$", t) != null:
		spec["cant_attack"] = true
		return spec
	if _match("^can't block$", t) != null:
		spec["cant_block"] = true
		return spec
	## "Enchanted creature attacks each combat if able." (Lust for War) / "... gets +1/+1 and can't block." (Gnarled Scarhide) /
	## "... gets +2/+2 and attacks each combat if able." (Furor of the Bitten)
	if _match("^attacks each combat if able$", t) != null:
		spec["must_attack"] = true
		return spec
	m = _match("^(.+?),? and (can't block|can't attack|attacks each combat if able)$", t)
	if m != null:
		var trest := _attached_clauses(m.get_string(1), scope)
		if trest.is_empty():
			return {}
		trest[{"can't block": "cant_block", "can't attack": "cant_attack", "attacks each combat if able": "must_attack"}[m.get_string(2).to_lower()]] = true
		return trest
	## "gets -2/-0 and loses flying" / "gets +1/+0 and can't be blocked": the last part read on its own below.
	var lm2 := _match("^(.+?),? and (loses [a-z ]+|can't be blocked(?: (?:except )?by [a-z0-9 ]+)?)$", t)
	if lm2 != null and not lm2.get_string(2).to_lower().begins_with("loses all"):
		t = lm2.get_string(1) + ", " + lm2.get_string(2)
	## A list of "gets +N/+N", "has <keywords>", "is a <Type> in addition to its other types".
	var parts: Array = []
	for p in t.replace(", and ", ", ").split(", "):
		var ps := str(p).strip_edges()
		if ps.begins_with("and "):
			ps = ps.substr(4)
		parts.append(ps)
	for part in parts:
		var pt := str(part)
		var g := _match("^gets ([+-]\\d+)/([+-]\\d+)(?: and has ([a-z ]+))?$", pt)
		if g != null:
			spec["power"] = int(g.get_string(1))
			spec["toughness"] = int(g.get_string(2))
			if g.get_string(3) != "":
				var k0 := _keywords(g.get_string(3))
				if k0.is_empty():
					return {}
				spec["keywords"] = k0
			continue
		var h := _match("^(?:has|gains) ([a-z ]+)$", pt)
		if h != null:
			var k1 := _keywords(h.get_string(1))
			if k1.is_empty():
				return {}
			var have: Array = spec.get("keywords", [])
			have.append_array(k1)
			spec["keywords"] = have
			continue
		var ty := _match("^is an? ([a-z]+) in addition to its other types$", pt)
		if ty != null:
			spec["add_subtypes"] = [_cap(ty.get_string(1))]
			continue
		## "Enchanted creature gets -2/-0 and loses flying." (layer 6: LayerManager applies a static's losses as the oldest)
		var lo := _match("^loses ([a-z ]+)$", pt)
		if lo != null and lo.get_string(1) != "all abilities":
			var lk := _keywords(lo.get_string(1))
			if lk.is_empty():
				return {}
			var lost: Array = spec.get("lose_keywords", [])
			lost.append_array(lk)
			spec["lose_keywords"] = lost
			continue
		## "... and can't be blocked by creatures with flying" / "... except by creatures with flying": checked from the text as blockers
		## are declared (RulesEngine._block_text_allows), so only the group has to be understood here.
		var cbg := _match("^can't be blocked (?:except )?by (.+)$", pt)
		if cbg != null:
			if cbg.get_string(1).to_lower() != "more than one creature" and _event_subject(cbg.get_string(1), false).is_empty():
				return {}
			spec["block_text"] = true
			continue
		## "Equipped creature gets +1/+0 and can't be blocked." (Unblockable is checked as blockers are declared)
		if pt == "can't be blocked":
			var ub: Array = spec.get("keywords", [])
			ub.append("Unblockable")
			spec["keywords"] = ub
			continue
		return {}
	return spec if spec.size() > 1 else {}


## "~ is a Dragon with base power and toughness 4/4, flying, and "{R}: Dragons you control get +1/+0 until end of turn.""
## -> a SELF static (and the quoted ability, granted while the condition holds). {} when not understood.
func _self_becomes(text: String) -> Dictionary:
	var m := _match("^is an? ([a-z]+) with base power and toughness (\\d+)/(\\d+)(?:, ([a-z ]+?))?(?:,? and \"(.+)\")?$", text.strip_edges().trim_suffix("."))
	if m == null:
		return {}
	var spec := {"scope": "SELF", "set_subtypes": [_cap(m.get_string(1))], "base_pt": [int(m.get_string(2)), int(m.get_string(3))]}
	if m.get_string(4) != "":
		var k := _keywords(m.get_string(4))
		if k.is_empty():
			return {}
		spec["char_keywords"] = k
	if m.get_string(5) != "":
		spec["grant_text"] = m.get_string(5).trim_suffix(".")
	return _st(spec)


## A sentence that is a rule about casting the card rather than an effect, as a STATIC ability; {} when it isn't one:
##   "~ costs {2} less to cast if it targets a Dinosaur you control" / "... a tapped creature" (CR 601.2f)
##   "~ costs {1} less to cast for each ..." (_self_discount)
##   "Cast ~ only during combat" and other timing (a cast_condition checked by RulesEngine._cast_forbidden)
static func spell_rule(sentence: String) -> Dictionary:
	var r := OracleIr.new()
	var s := sentence.strip_edges().trim_suffix(".")
	var disc := _match("^~ costs \\{(\\d+)\\} less to cast if it targets an? ([a-z]+) you control$", s)
	var disc_q := {}
	if disc != null and not (disc.get_string(2).to_lower() in ["creature", "permanent", "artifact", "enchantment", "land", "planeswalker", "tapped", "attacking"]):
		disc_q = {"type": "creature", "subtype": _cap(disc.get_string(2)), "controller": "SOURCE_CONTROLLER"}
	else:
		disc = _match("^~ costs \\{(\\d+)\\} less to cast if it targets (?:an? )?(.+)$", s)
		if disc != null:
			disc_q = r._general_query("target " + disc.get_string(2))
	if disc != null and not disc_q.is_empty():
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "cost_reduction_if_target": {"amount": int(disc.get_string(1)), "query": disc_q}}}
	var own := r._self_discount(s)
	if not own.is_empty():
		return own
	## "You may cast ~ as though it had flash if you pay {2} more to cast it." (Asinine Antics, Rout)
	var ffs := _match("^you may cast ~ as though it had flash if you pay ((?:\\{[0-9wubrgc]+\\})+) more to cast it$", s)
	if ffs != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "flash_cost": ffs.get_string(1).to_upper()}}
	var tm := _match("^cast ~ only (.+)$", s)
	if tm != null:
		var cc := cast_timing(tm.get_string(1))
		if not cc.is_empty():
			return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
				"static": {"scope": "NONE", "cast_condition": cc}}
	return {}


## "during combat", "during the declare attackers step and only if you've been attacked this step", "after combat" ... as a
## condition (LayerManager.condition_met: step_min / step_max are EngineEnums.Step values, my_turn, attacked_me, spells_cast_min).
## {} when the wording isn't known.
static func cast_timing(phrase: String) -> Dictionary:
	var p := phrase.to_lower().strip_edges().trim_suffix(".")
	var out := {}
	var parts := p.replace(", ", " and only ").split(" and only ")
	for i in parts.size():
		var w := str(parts[i]).strip_edges().trim_prefix("only ")
		match w:
			"during any upkeep step", "during an upkeep step", "during each upkeep":
				out["step_min"] = EngineEnums.Step.UPKEEP
				out["step_max"] = EngineEnums.Step.UPKEEP
			"during combat":
				out["step_min"] = EngineEnums.Step.BEGIN_COMBAT
				out["step_max"] = EngineEnums.Step.END_COMBAT
			"during combat before blockers are declared":
				out["step_min"] = EngineEnums.Step.BEGIN_COMBAT
				out["step_max"] = EngineEnums.Step.DECLARE_ATTACKERS
			"during combat after blockers are declared":
				out["step_min"] = EngineEnums.Step.DECLARE_BLOCKERS
				out["step_max"] = EngineEnums.Step.END_COMBAT
			"during combat on an opponent's turn":
				out["step_min"] = EngineEnums.Step.BEGIN_COMBAT
				out["step_max"] = EngineEnums.Step.END_COMBAT
				out["my_turn"] = false
			"during the declare attackers step":
				out["step_min"] = EngineEnums.Step.DECLARE_ATTACKERS
				out["step_max"] = EngineEnums.Step.DECLARE_ATTACKERS
			"during the declare blockers step":
				out["step_min"] = EngineEnums.Step.DECLARE_BLOCKERS
				out["step_max"] = EngineEnums.Step.DECLARE_BLOCKERS
			"after combat":
				out["step_min"] = EngineEnums.Step.POSTCOMBAT_MAIN
			"before the combat damage step":
				out["step_max"] = EngineEnums.Step.DECLARE_BLOCKERS
			"before attackers are declared", "before the declare attackers step":
				out["step_max"] = EngineEnums.Step.BEGIN_COMBAT
			"during your turn":
				out["my_turn"] = true
			"during an opponent's turn":
				out["my_turn"] = false
			"during your upkeep":
				out["step_min"] = EngineEnums.Step.UPKEEP
				out["step_max"] = EngineEnums.Step.UPKEEP
				out["my_turn"] = true
			"during an opponent's upkeep":
				out["step_min"] = EngineEnums.Step.UPKEEP
				out["step_max"] = EngineEnums.Step.UPKEEP
				out["my_turn"] = false
			"if you've been attacked this step":
				out["attacked_me"] = true
			"if you've cast another spell this turn":
				out["spells_cast_min"] = 1
			_:
				## "Cast ~ only if you've cast another green spell this turn." / "Activate only as a sorcery and only if ...": any
				## condition the condition reader knows.
				if w.begins_with("if "):
					var cc := OracleIr.new()._condition(w.substr(3))
					if cc.is_empty():
						return {}
					out.merge(cc, true)
				else:
					return {}
	return out


## "Noncreature spells cost {1} more to cast." (Thalia), "Spells cost {1} more to cast." (Sphere of Resistance), "Black spells you
## cast cost {1} more to cast.", "Spells your opponents cast cost {1} more to cast.", "Spells your opponents cast that target ~
## cost {2} more to cast." (Icefall Regent): a cost_increase static (RulesEngine.cost_increase, CR 601.2f). {} otherwise.
func _tax_static(line: String) -> Dictionary:
	var m := _match("^(?:([a-z ]+?) )?spells(?: (you|your opponents) cast)?(?: that target (~))? costs? \\{(\\d+|[wubrg])\\} more to cast$", line.strip_edges().trim_suffix("."))
	if m == null:
		return {}
	var filt := {}
	for w in m.get_string(1).to_lower().split(" ", false):
		var word := str(w)
		if COLOR_LETTERS.has(word) and not filt.has("color"):
			filt["color"] = COLOR_LETTERS[word]
		elif word in ["multicolored", "monocolored", "colorless"]:
			filt[word] = true
		elif word.begins_with("non") and word.substr(3) in ["creature", "artifact", "enchantment", "land", "instant", "sorcery", "planeswalker"] and not filt.has("not_type"):
			filt["not_type"] = word.substr(3)
		elif word in ["creature", "artifact", "enchantment", "instant", "sorcery", "planeswalker", "battle"] and not filt.has("type"):
			filt["type"] = word
		else:
			return {}
	var whom := m.get_string(2).to_lower()
	var spec := {"amount": int(m.get_string(4)), "filter": filt, "who": "YOU" if whom == "you" else ("OPPONENT" if whom != "" else "ANY")}
	## "Black spells you cast cost {B} more to cast." (Andradite Leech): colored mana added to the cost (RulesEngine.colored_tax).
	if not m.get_string(4).is_valid_int():
		spec["amount"] = 0
		spec["mana"] = "{%s}" % m.get_string(4).to_upper()
	if m.get_string(3) != "":
		spec["targets_self"] = true
	return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE", "cost_increase": spec}}


func _static_line(line: String) -> Dictionary:
	var m: RegExMatch
	var timing := spell_rule(line)
	if not timing.is_empty() and (timing["static"] as Dictionary).has("cast_condition"):
		return timing
	var tax := _tax_static(line)
	if not tax.is_empty():
		return tax
	m = _match("^~ gets ([+-]\\d+)/([+-]\\d+) as long as it's attacking$", line)
	if m != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "power": int(m.get_string(1)), "toughness": int(m.get_string(2)), "condition": {"attacking": true}}}
	## "During your turn, ~ has first strike." / "~ gets +1/+1 during your turn.": the same static, only on your turn.
	m = _match("^during your turn, (.+)$", line)
	if m == null:
		m = _match("^(.+?) during your turn$", line)
	if m != null:
		var inner := _static_line(m.get_string(1))
		if inner.is_empty():
			## "~ has flying" / "~ gets +1/+1" on their own are not statics the line reader returns: build them here.
			var kmm := _match("^~ (?:has|gains) ([a-z ,]+)$", m.get_string(1))
			var pmm := _match("^~ gets ([+-]\\d+)/([+-]\\d+)$", m.get_string(1))
			var ispec := {"scope": "SELF"}
			if kmm != null and not _keywords(kmm.get_string(1)).is_empty():
				ispec["keywords"] = _keywords(kmm.get_string(1))
			elif pmm != null:
				ispec["power"] = int(pmm.get_string(1))
				ispec["toughness"] = int(pmm.get_string(2))
			if ispec.size() > 1:
				inner = {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": ispec}
		if not inner.is_empty() and inner.has("static"):
			var isp: Dictionary = inner["static"]
			var ic: Dictionary = isp.get("condition", {})
			ic["my_turn"] = true
			isp["condition"] = ic
			return inner
	## "Lands you control have "{T}: Add one mana of any color."" (Chromatic Lantern), "Creatures you control have ..." (Cryptolith Rite).
	m = _match("^(lands|creatures|artifacts|permanents) you control have \"\\{t\\}: add (one mana of any color|\\{[wubrgc]\\})\\.?\"$", line)
	if m != null:
		var gq := {"controller": "SOURCE_CONTROLLER"}
		if m.get_string(1).to_lower() != "permanents":
			gq["type"] = m.get_string(1).to_lower().trim_suffix("s")
		var gm := "{W|U|B|R|G}" if m.get_string(2).to_lower().begins_with("one mana") else m.get_string(2).to_upper()
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "ALL", "query": gq, "grant_tap_mana": gm}}
	## Rishkar, Peema Renegade: "Each creature you control with a counter on it has '{T}: Add {G}.'"
	m = _match("^each creature you control with an? ([+-]\\d+/[+-]\\d+|[a-z]+) counters? on it has \"\\{t\\}: add (\\{[wubrgc]\\})\\.?\"$", line)
	if m == null:
		m = _match("^each creature you control with a counter on it has \"\\{t\\}: add (\\{[wubrgc]\\})\\.?\"$", line)
		if m != null:
			return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
				"static": {"scope": "ALL", "query": {"controller": "SOURCE_CONTROLLER", "type": "creature", "has_any_counter": true}, "grant_tap_mana": m.get_string(1).to_upper()}}
	else:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "ALL", "query": {"controller": "SOURCE_CONTROLLER", "type": "creature", "has_counter": m.get_string(1).to_lower()}, "grant_tap_mana": m.get_string(2).to_upper()}}
	## "Skeletons you control and other Zombies you control get +1/+1 and have deathtouch." (Death Baron)
	m = _match("^([a-z]+?)s you control and other ([a-z]+?)s you control get ([+-]\\d+)/([+-]\\d+)(?: and (?:have|gain) ([a-z ,]+))?$", line)
	if m != null:
		var lk: Array = _keywords(m.get_string(5)) if m.get_string(5) != "" else []
		if m.get_string(5) == "" or not lk.is_empty():
			var lspec := {"scope": "OTHERS", "query": {"controller": "SOURCE_CONTROLLER", "subtype_any": [_cap(m.get_string(1)), _cap(m.get_string(2))]},
				"power": int(m.get_string(3)), "toughness": int(m.get_string(4))}
			if not lk.is_empty():
				lspec["keywords"] = lk
			return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": lspec}
	## "You may cast ~ as though it had flash if you pay {2} more to cast it." (Asinine Antics; a cast option, KeywordRules.flash_for)
	var ffm := _match("^you may cast ~ as though it had flash if you pay ((?:\\{[0-9wubrgc]+\\})+) more to cast it$", line)
	if ffm != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "flash_cost": ffm.get_string(1).to_upper()}}
	## "~ can't be blocked as long as it's attacking alone." (Dream Prowler)
	if _match("^~ can't be blocked as long as it's attacking alone$", line) != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "keywords": ["Unblockable"], "condition": {"attacking_alone": true}}}
	## "~ can't be blocked as long as defending player controls an Island." (Bouncing Beebles; the defending player is the opponent
	## at a two-seat table, as elsewhere in this reader)
	var dpc := _match("^~ can't be blocked as long as defending player controls an? ([a-z]+)$", line)
	if dpc != null:
		var dq := _general_query("target " + dpc.get_string(1))
		if dq.is_empty():
			return {}
		dq["controller"] = "OPPONENT"
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "keywords": ["Unblockable"], "condition": {"controls": dq, "min": 1}}}
	## "~ can't be blocked as long as you control no other creatures." (Jeskai Infiltrator)
	if _match("^~ can't be blocked as long as you control no other creatures$", line) != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "keywords": ["Unblockable"], "condition": {"controls": {"controller": "SOURCE_CONTROLLER", "type": "creature", "other": true}, "max": 0}}}
	var st0 := _precon_static(line)
	if not st0.is_empty():
		return st0
	## Whispersilk Cloak: "Equipped creature can't be blocked and has shroud."
	m = _match("^equipped creature can't be blocked and has ([a-z ,]+?)$", line)
	if m != null:
		var cloak_kws := _keywords(m.get_string(1))
		if cloak_kws.is_empty():
			return {}
		cloak_kws.append("Unblockable")
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "EQUIPPED", "keywords": cloak_kws}}
	# Equipment / auras that boost or grant.
	m = _match("^equipped creature (?:gets ([+-]\\d+)/([+-]\\d+)(?: and has ([a-z ,]+?))?|has ([a-z ,]+?))$", line)
	if m != null:
		var kws := _keywords(m.get_string(3) if m.get_string(3) != "" else m.get_string(4))
		if (m.get_string(3) != "" or m.get_string(4) != "") and kws.is_empty():
			return {}
		var spec := {"scope": "EQUIPPED"}
		if m.get_string(1) != "":
			spec["power"] = int(m.get_string(1))
			spec["toughness"] = int(m.get_string(2))
		if not kws.is_empty():
			spec["keywords"] = kws
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": spec}

	# "As long as your devotion to red and green is less than seven, ~ isn't a creature."
	m = _match("^as long as your devotion to (white|blue|black|red|green) and (white|blue|black|red|green) is less than (\\w+), ~ isn't a creature$", line)
	if m != null and _num(m.get_string(3)) > 0:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {
			"scope": "SELF", "lose_types": ["Creature"],
			"condition": {"devotion_lt": {"colors": [COLOR_LETTERS[m.get_string(1).to_lower()], COLOR_LETTERS[m.get_string(2).to_lower()]], "n": _num(m.get_string(3))}},
		}}
	## The single-color Theros gods: "As long as your devotion to black is less than five, ~ isn't a creature." (CR 700.5)
	m = _match("^as long as your devotion to (white|blue|black|red|green) is less than (\\w+), ~ isn't a creature$", line)
	if m != null and _num(m.get_string(2)) > 0:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {
			"scope": "SELF", "lose_types": ["Creature"],
			"condition": {"devotion_lt": {"colors": [COLOR_LETTERS[m.get_string(1).to_lower()]], "n": _num(m.get_string(2))}},
		}}
	# "Other Dinosaurs you control get +1/+1", "Creatures you control of the chosen type get +1/+1".
	m = _match("^(other )?(creatures|[a-z]+s) you control( of the chosen type)? (?:get ([+-]\\d+)/([+-]\\d+)(?: and (?:have|gain) ([a-z ,]+?))?|(?:have|gain) ([a-z ,]+?))$", line)
	if m != null:
		var kw_text := m.get_string(6) if m.get_string(6) != "" else m.get_string(7)
		var kws2 := _keywords(kw_text) if kw_text != "" else []
		if kw_text != "" and kws2.is_empty():
			return {}
		## "Dinosaurs", "Artifacts", "Outlaws", "Commanders" you control
		var q := _event_subject(m.get_string(2), true)
		if q.is_empty():
			return {}
		if m.get_string(3) != "":
			q["subtype"] = "$chosen"
		var spec2 := {"scope": "OTHERS" if m.get_string(1) != "" else "ALL", "query": q}
		if m.get_string(4) != "":
			spec2["power"] = int(m.get_string(4))
			spec2["toughness"] = int(m.get_string(5))
		if not kws2.is_empty():
			spec2["keywords"] = kws2
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": spec2}

	# "~ gets +2/+2 as long as you control a Dinosaur."
	m = _match("^~ gets ([+-]\\d+)/([+-]\\d+) as long as you control an? ([a-z]+)$", line)
	if m != null:
		var acq := _event_subject(m.get_string(3), true)
		if acq.is_empty():
			return {}
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {
			"scope": "SELF", "power": int(m.get_string(1)), "toughness": int(m.get_string(2)),
			"condition": {"controls": acq},
		}}

	# "~ can't attack or block unless you control seven or more lands."
	m = _match("^~ can't attack or block unless you control (\\w+) or more lands$", line)
	if m != null and _num(m.get_string(1)) > 0:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "cant_attack_block_unless": {"lands": _num(m.get_string(1))}}}
	## "~ can't attack or block unless you control another creature with power 4 or greater." (Rhonas the Indomitable)
	m = _match("^~ can't attack or block unless you control another creature with power (\\d+) or greater$", line)
	if m != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "cant_attack_block_unless": {"other_power_min": int(m.get_string(1))}}}
	m = _match("^~ can't attack or block unless you have the city's blessing$", line)
	if m != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "cant_attack_block_unless": {"permanents": 10}}}

	# "Creatures your opponents control get -2/-2." (Elesh Norn) / "Creatures your opponents control have ...".
	m = _match("^((?:[a-z]+ )?creatures) (your opponents control|an opponent controls) (?:get ([+-]\\d+)/([+-]\\d+)|(?:have|gain) ([a-z ,]+))$", line)
	if m != null:
		var opq := _event_subject(m.get_string(1) + " an opponent controls", false)
		var op_kw: Array = []
		if m.get_string(5) != "":
			op_kw = _keywords(m.get_string(5))
		if not opq.is_empty() and (m.get_string(5) == "" or not op_kw.is_empty()):
			var op_spec := {"scope": "ALL", "query": opq}
			if m.get_string(3) != "":
				op_spec["power"] = int(m.get_string(3))
				op_spec["toughness"] = int(m.get_string(4))
			if not op_kw.is_empty():
				op_spec["keywords"] = op_kw
			return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": op_spec}
	# "Each other Angel you control enters with an additional +1/+1 counter on it [for each Angel you already control]."
	m = _match("^each (other )?(.+?) you control( of the chosen type)? enters with an additional \\+1/\\+1 counter on it(?: for each (.+?) you already control)?$", line)
	if m != null:
		var who_text := m.get_string(2).to_lower()
		var chosen_type := m.get_string(3) != "" or who_text.contains(" of the chosen type")
		who_text = who_text.replace(" of the chosen type", "")
		var eq := _event_subject(who_text + " you control", false)
		if not eq.is_empty():
			if chosen_type:
				eq["subtype"] = "$chosen"
			if m.get_string(1) != "":
				eq["other"] = true
			var ex_spec := {"query": eq, "n": 1}
			if m.get_string(4) != "":
				var per_q := _event_subject(m.get_string(4).to_lower() + " you control", false)
				if per_q.is_empty():
					return {}
				ex_spec["per"] = per_q
			return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE", "enters_extra": ex_spec}}
	# Clone: "You may have ~ enter as a copy of any creature on the battlefield[, except ...]." (CR 707.2, a replacement effect
	# on entering, CR 614.1c; ZoneManager._enter_as_copy)
	m = _match("^you may have ~ enter as a copy of (any|an?) ([a-z ]+?)(?: on the battlefield)?(?:, except (.+))?$", line)
	if m != null:
		var subj := m.get_string(2).to_lower()
		## (copies of a card in a graveyard, of what entered this turn, or limited by mana value aren't read yet)
		if subj.contains("card") or subj.contains("graveyard") or subj.contains("entered") or subj.contains("mana value"):
			return {}
		var cq := {}
		if subj == "permanent":
			cq = {}
		elif subj == "nonland permanent":
			cq = {"nonland": true}
		else:
			cq = _event_subject(subj, false)
			if cq.is_empty():
				return {}
		var cspec := {"query": cq}
		if m.get_string(3) != "":
			var ex := _copy_exceptions(m.get_string(3).to_lower())
			if ex.is_empty():
				return {}
			cspec.merge(ex)
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE", "enter_as_copy": cspec}}
	# "~ is also a Cleric, Rogue, Warrior, and Wizard." (Stonework Packbeast, the party-type creatures; CR 205.3)
	m = _match("^~ is also an? ([a-z]+(?:, [a-z]+)*,? and [a-z]+)$", line)
	if m != null:
		var also: Array = []
		for w in m.get_string(1).replace(", and ", ",").replace(" and ", ",").split(",", false):
			also.append(_cap(str(w).strip_edges()))
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "SELF", "add_subtypes": also}}
	# Metallic Mimic: "~ is the chosen type in addition to its other types."
	if _match("^~ is the chosen type in addition to its other types$", line) != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "SELF", "add_chosen_subtype": true}}
	# Gravecrawler: "You may cast ~ from your graveyard as long as you control a Zombie."
	m = _match("^you may cast ~ from your graveyard as long as you control an? ([a-z]+)$", line)
	if m != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE",
			"cast_from_graveyard_if": {"controls": {"controller": "SOURCE_CONTROLLER", "subtype": _cap(m.get_string(1))}, "min": 1}}}
	# "If a creature an opponent controls would die, exile it instead." (Vren, the Relentless) / "If another creature would die,
	# exile it instead." (ZoneManager._dies_exiled)
	m = _match("^if (?:an?|another) ((?:nontoken )?creature(?: an opponent controls| your opponents control| you control)?) would die, exile it instead$", line)
	if m != null:
		var dq := {"type": "creature"}
		var dsub := m.get_string(1).to_lower()
		if dsub.contains("nontoken"):
			dq["nontoken"] = true
		if dsub.contains("opponent"):
			dq["controller"] = "OPPONENT"
		elif dsub.contains("you control"):
			dq["controller"] = "SOURCE_CONTROLLER"
		if line.to_lower().begins_with("if another"):
			dq["other"] = true
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE", "dies_exile_query": dq}}
	# Kalitas, Traitor of Ghet: the death of an opponent's nontoken creature becomes exile and a token for you.
	m = _match("^if a nontoken creature an opponent controls would die, instead exile that card and create an? (\\d+)/(\\d+) ([a-z]+) ([a-z]+) creature token$", line)
	if m != null and COLOR_LETTERS.has(m.get_string(3).to_lower()):
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE",
			"dies_exile_make_token": {"p": m.get_string(1), "t": m.get_string(2), "colors": [COLOR_LETTERS[m.get_string(3).to_lower()]],
				"subtypes": [_cap(m.get_string(4))], "keywords": [], "artifact": false}}}
	# "~ gets +1/+0 for each legendary creature you control." / "Equipped creature gets +1/+1 for each soul counter on ~."
	m = _match("^(~|enchanted creature|equipped creature) gets ([+-]\\d+)/([+-]\\d+) for each (.+)$", line)
	if m != null:
		var per_spec := {"scope": {"~": "SELF", "enchanted creature": "ENCHANTED", "equipped creature": "EQUIPPED"}[m.get_string(1).to_lower()],
			"power": int(m.get_string(2)), "toughness": int(m.get_string(3))}
		var per_what := m.get_string(4).to_lower()
		var cm := _match("^([a-z+/-]+) counters? on ~$", per_what)
		if cm != null:
			per_spec["per_counter"] = cm.get_string(1)
			return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": per_spec}
		var pe: Variant = _count_expr(per_what)
		if pe != null and (pe as Dictionary).has("query"):
			per_spec["per"] = (pe as Dictionary)["query"]
			return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": per_spec}
	# Graaz: "Juggernauts you control attack each combat if able." / "... can't be blocked by Walls." / "Other creatures you control
	# have base power and toughness 5/3 and are Juggernauts in addition to their other creature types."
	m = _match("^([a-z' -]+?) you control attack each combat if able$", line)
	if m != null:
		var mq := _event_subject(m.get_string(1).to_lower() + " you control", false)
		if not mq.is_empty():
			return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE", "must_attack": true, "query": mq}}
	m = _match("^([a-z' -]+?) you control can't be blocked by ([a-z' -]+)$", line)
	if m != null:
		var bq := _event_subject(m.get_string(1).to_lower() + " you control", false)
		var by_q := _event_subject(m.get_string(2).to_lower(), false)
		if not bq.is_empty() and not by_q.is_empty():
			return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE", "cant_be_blocked_by_group": {"query": bq, "by": by_q}}}
	m = _match("^other creatures you control have base power and toughness (\\d+)/(\\d+) and are ([a-z]+)s in addition to their other creature types$", line)
	if m != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "OTHERS",
			"query": {"controller": "SOURCE_CONTROLLER", "type": "creature"}, "base_pt": [int(m.get_string(1)), int(m.get_string(2))], "add_subtypes": [_cap(m.get_string(3))]}}
	# Attack / block taxes (Archangel of Tithes, Propaganda).
	m = _match("^as long as ~ is untapped, creatures can't attack you or planeswalkers you control unless their controller pays \\{(\\d)\\} for each of those creatures$", line)
	if m != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "attack_tax": int(m.get_string(1)), "while": "UNTAPPED"}}
	m = _match("^creatures can't attack you(?: or planeswalkers you control)? unless their controller pays \\{(\\d)\\} for each creature they control that's attacking you(?: or planeswalkers you control)?$", line)
	if m != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "attack_tax": int(m.get_string(1))}}
	m = _match("^as long as ~ is attacking, creatures can't block unless their controller pays \\{(\\d)\\} for each of those creatures$", line)
	if m != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "block_tax": int(m.get_string(1))}}
	# "If you would gain life, you gain twice that much life instead." / "~'s power and toughness are each equal to your life total."
	if _match("^if you would gain life, you gain twice that much life instead$", line) != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE", "life_gain_mult": 2}}
	if _match("^~'s power and toughness are each equal to your life total$", line) != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "cda_pt": {"power": true, "toughness": true, "life": true, "query": {}}}}
	# "As long as ~ has four or more +1/+1 counters on it, it has flying and vigilance."
	m = _match("^as long as ~ has (two|three|four|five|six|seven|eight|nine|ten|\\d+) or more ([+/0-9a-z-]+) counters on it, (?:it|~) has ([a-z ,]+)$", line)
	if m != null:
		var ckws := _keywords(m.get_string(3))
		if not ckws.is_empty():
			return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "SELF", "keywords": ckws,
				"condition": {"self_counters": {"name": m.get_string(2).to_lower(), "min": _num(m.get_string(1))}}}}
	# "You can't lose the game and your opponents can't win the game."
	if _match("^you can't lose the game and your opponents can't win the game$", line) != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "cant_lose": true}}
	# Alisaie Leveilleur: "The second spell you cast each turn costs {2} less to cast." (RulesEngine.cost_reduction, "nth")
	m = _match("^the (first|second|third) (spell|creature spell|noncreature spell|instant or sorcery spell) you cast each turn costs \\{(\\d+)\\} less to cast$", line)
	if m != null:
		var nth_f := {}
		match m.get_string(2).to_lower():
			"creature spell":
				nth_f = {"type": "creature"}
			"noncreature spell":
				nth_f = {"not_type": "creature"}
			"instant or sorcery spell":
				nth_f = {"type_any": ["instant", "sorcery"]}
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "SELF",
			"cost_reduction": {"amount": int(m.get_string(3)), "filter": nth_f, "nth": {"first": 1, "second": 2, "third": 3}[m.get_string(1).to_lower()],
				"nth_kind": m.get_string(2).to_lower()}}}
	# "As ~ enters, choose an opponent." / "As ~ enters, choose a player." (ZoneManager._enter_choose_player: GameObject.chosen_player)
	m = _match("^as ~ enters, choose (an opponent|a player)$", line)
	if m != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE",
			"choose_player": {"opponent": m.get_string(1).to_lower() == "an opponent"}}}
	# Spider Climb: "You may cast ~ as though it had flash. If you cast it any time a sorcery couldn't have been cast, the controller
	# of the permanent it becomes sacrifices it at the beginning of the next cleanup step." (RulesEngine._timing_ok_to_cast,
	# TurnManager's cleanup)
	if _match("^you may cast ~ as though it had flash\\. if you cast it any time a sorcery couldn't have been cast, the controller of the permanent it becomes sacrifices it at the beginning of the next cleanup step$", line) != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE", "flash_sac_cleanup": true}}
	# "Activated abilities of artifacts can't be activated." (Collector Ouphe, Stony Silence) / "... of creatures your opponents
	# control ..." / "... unless they're mana abilities." (RulesEngine.activation_locked)
	m = _match("^activated abilities of ((?:artifacts|creatures|lands|planeswalkers|enchantments)(?:(?:,| and|, and) (?:artifacts|creatures|lands|planeswalkers|enchantments))*)( your opponents control)? can't be activated( unless they're mana abilities)?$", line)
	if m != null:
		var caq := {}
		var catypes: Array = []
		for cw in m.get_string(1).replace(", and ", ",").replace(" and ", ",").split(",", false):
			catypes.append(str(cw).strip_edges().trim_suffix("s"))
		if catypes.size() == 1:
			caq["type"] = catypes[0]
		else:
			caq["type_any"] = catypes
		if m.get_string(2) != "":
			caq["controller"] = "OPPONENT"
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "cant_activate": caq, "mana_too": m.get_string(3) == ""}}
	# "Creatures you control can attack as though they didn't have defender." (Felothar; RulesEngine._defender_ignored)
	m = _match("^(creatures|walls|[a-z]+ creatures) you control can attack as though they didn't have defender$", line)
	if m != null:
		var adq := {"type": "creature", "controller": "SOURCE_CONTROLLER"}
		var adw := m.get_string(1).to_lower()
		if adw != "creatures":
			var adt := adw.trim_suffix(" creatures")
			if COLOR_LETTERS.has(adt):
				adq["color"] = COLOR_LETTERS[adt]
			else:
				adq["subtype"] = _cap(_singular_type(adt))
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE", "attack_despite_defender": adq}}
	# "You don't lose the game for having 0 or less life." (Georgiou, Lich-style cards: SbaManager._check_life)
	if _match("^you don't lose the game for having 0 or less life$", line) != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "no_lose_life": true}}
	# Doran, the Siege Tower / Felothar: "Each creature [you control] assigns combat damage equal to its toughness rather than its
	# power." (RulesEngine._combat_amount, CR 510.1a)
	m = _match("^each creature( you control)?( with toughness greater than its power)? assigns combat damage equal to its toughness rather than its power$", line)
	if m != null:
		var dq := {"type": "creature"}
		if m.get_string(1) != "":
			dq["controller"] = "SOURCE_CONTROLLER"
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE", "damage_by_toughness": dq, "toughness_gt_power": m.get_string(2) != ""}}
	# Herald of War: "Angel spells and Human spells you cast cost {1} less to cast for each +1/+1 counter on ~."
	m = _match("^([a-z]+(?: spells and [a-z]+)*) spells you cast cost \\{(\\d)\\} less to cast for each \\+1/\\+1 counter on ~$", line)
	if m != null:
		var hw: Array = []
		for part in m.get_string(1).to_lower().replace(" spells", "").split(" and "):
			hw.append(_cap(str(part)))
		var hwf := {"subtype_any": hw} if hw.size() > 1 else {"subtype": hw[0]}
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "cost_reduction": {"amount": int(m.get_string(2)), "filter": hwf, "per_counter": "+1/+1"}}}
	# Angel of Vitality: "If you would gain life, you gain that much life plus 1 instead."
	m = _match("^if you would gain life, you gain that much life plus (\\d+) instead$", line)
	if m != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "life_gain_plus": int(m.get_string(1))}}
	# Serra Avenger: "You can't cast ~ during your first, second, or third turns of the game."
	if _match("^you can't cast ~ during your first, second, or third turns of the game$", line) != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "cast_condition": {"own_turns_min": 4}}}
	# "Players can't gain life." / "Your opponents can't gain life." / "You can't cast ~ unless an opponent lost life this turn."
	m = _match("^(players|your opponents|each opponent|opponents) can't gain life$", line)
	if m != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "no_life_gain": "ALL" if m.get_string(1).to_lower() == "players" else "OPPONENTS"}}
	## Dazzling Theater: "Creature spells you cast have convoke."
	if _match("^creature spells you cast have convoke$", line) != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "grant_spell_kw": {"keyword": "convoke", "query": {"controller": "SOURCE_CONTROLLER", "type": "creature"}}}}
	## Darksteel Angel: "Creatures you control can't have -1/-1 counters put on them."
	m = _match("^creatures you control can't have ([-−+0-9/]+) counters put on them$", line)
	if m != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "no_counters": {"counter": m.get_string(1).replace("−", "-"), "query": {"controller": "SOURCE_CONTROLLER", "type": "creature"}}}}
	## Leyline Tyrant: "You don't lose unspent red mana as steps and phases end."
	if _match("^you don't lose unspent red mana as steps and phases end$", line) != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "keep_mana": "R"}}
	## Void Winnower: "Your opponents can't cast spells with even mana values." / "... can't block with creatures with even mana values."
	m = _match("^your opponents can't (cast spells|block with creatures) with (even|odd) mana values$", line)
	if m != null:
		var parity_q := {"controller": "OPPONENT", "mv_parity": m.get_string(2).to_lower()}
		var parity_static := {"scope": "ALL", "query": parity_q}
		if m.get_string(1).to_lower() == "cast spells":
			parity_static = {"scope": "NONE", "cant_cast": parity_q}
		else:
			parity_static["cant_block"] = true
			parity_q["type"] = "creature"
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": parity_static}
	m = _match("^you can't cast ~ unless (.+)$", line)
	if m != null:
		var cc := _condition(m.get_string(1))
		if not cc.is_empty():
			return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
				"static": {"scope": "NONE", "cast_condition": cc}}
	var own_discount := _self_discount(line)
	if not own_discount.is_empty():
		return own_discount
	# Characteristic-defining power / toughness: "~'s power and toughness are each equal to the number of lands you control."
	m = _match("^~'s (power and toughness are each|power is|toughness is) equal to the number of (.+)$", line)
	if m != null:
		var ce: Variant = _count_expr(m.get_string(2))
		if ce != null and (ce as Dictionary).has("query"):
			var kind := m.get_string(1).to_lower()
			return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "SELF",
				"cda_pt": {"power": kind != "toughness is", "toughness": kind != "power is", "query": (ce as Dictionary)["query"]}}}
	# "~ can't be blocked." (Unblockable is checked when blockers are declared.)
	if _match("^~ can't be blocked$", line) != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "SELF", "keywords": ["Unblockable"]}}
	# "As long as <condition>, <lord phrase>" (Righteous Valkyrie: creatures you control get +2/+2 at 7 life over the start).
	m = _match("^as long as (.+?), (.+)$", line)
	if m != null:
		var lcond := _condition(m.get_string(1))
		if not lcond.is_empty():
			var lord := _lord_static(m.get_string(2))
			if not lord.is_empty():
				(lord["static"] as Dictionary)["condition"] = lcond
				return lord
	# "[During your turn,] [if <condition>,] you may play lands and cast spells from among cards exiled with ~."
	m = _match("^(during your turn, )?(?:if (.+?), )?you may (?:play lands and cast spells|cast spells|play cards|play lands) from among (?:the )?cards exiled with (?:~|this [a-z]+)$", line)
	if m != null:
		var pcond := {}
		var pok := true
		if m.get_string(2) != "":
			pcond = _condition(m.get_string(2))
			pok = not pcond.is_empty()
		if m.get_string(1) != "":
			pcond["my_turn"] = true
		if pok:
			return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
				"static": {"scope": "NONE", "play_exiled_with": true, "condition": pcond}}
	# "As long as there are seven or more cards in your graveyard, ~ gets +2/+2 and can't block." (Childhood Horror): the "can't
	# block" pseudo-keyword (RulesEngine._can_block) while the condition holds.
	m = _match("^as long as (.+?), ~ gets ([+-]\\d+)/([+-]\\d+) and can't (block|attack)$", line)
	if m != null:
		var cbc := _condition(m.get_string(1))
		if not cbc.is_empty():
			return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "SELF", "condition": cbc,
				"power": int(m.get_string(2)), "toughness": int(m.get_string(3)), "keywords": ["Can't %s" % m.get_string(4).to_lower()]}}
	# "As long as <condition>, ~ gets +1/+1 and has flying." / "~ gets +2/+2 as long as <condition>."
	var self_part :="(?:~|this creature|it) (?:gets ([+-]\\d+)/([+-]\\d+)(?: and (?:has|gains?) ([a-z ,]+?))?|(?:has|gains?) ([a-z ,]+?))"
	m = _match("^as long as (.+?), " + self_part + "$", line)
	var cond_text := ""
	var off := 0
	if m != null:
		cond_text = m.get_string(1)
		off = 1
	else:
		m = _match("^" + self_part + " as long as (.+)$", line)
		if m != null:
			cond_text = m.get_string(5)
	if m != null:
		var scond := _condition(cond_text)
		var skw_text := m.get_string(3 + off) if m.get_string(3 + off) != "" else m.get_string(4 + off)
		var skws := _keywords(skw_text) if skw_text != "" else []
		if not scond.is_empty() and (skw_text == "" or not skws.is_empty()):
			var sspec := {"scope": "SELF", "condition": scond}
			if m.get_string(1 + off) != "":
				sspec["power"] = int(m.get_string(1 + off))
				sspec["toughness"] = int(m.get_string(2 + off))
			if not skws.is_empty():
				sspec["keywords"] = skws
			return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": sspec}
	# "Dinosaur spells you cast cost {1} less to cast."
	# "Black creature spells you cast cost {1} less to cast." (Bontu's Monument, Hazoret's Monument)
	m = _match("^(white|blue|black|red|green) creature spells you cast cost \\{(\\d)\\} less to cast$", line)
	if m != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "cost_reduction": {"amount": int(m.get_string(2)), "filter": {"type": "creature", "color": COLOR_LETTERS[m.get_string(1).to_lower()]}}}}
	## Thornscape Familiar: "Red spells and white spells you cast cost {1} less to cast." / "Black spells you cast cost {1} less."
	m = _match("^(white|blue|black|red|green) spells(?: and (white|blue|black|red|green) spells)? you cast cost \\{(\\d)\\} less to cast$", line)
	if m != null:
		var cdf := {"color": COLOR_LETTERS[m.get_string(1).to_lower()]}
		if m.get_string(2) != "":
			cdf = {"any": [{"color": COLOR_LETTERS[m.get_string(1).to_lower()]}, {"color": COLOR_LETTERS[m.get_string(2).to_lower()]}]}
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "cost_reduction": {"amount": int(m.get_string(3)), "filter": cdf}}}
	## The Scarabs: "Enchanted creature gets +2/+2 as long as an opponent controls a black permanent." (a conditional Aura pump)
	m = _match("^(enchanted|equipped) creature gets ([+-]\\d+)/([+-]\\d+) as long as (.+)$", line)
	if m != null:
		var ecc := _condition(m.get_string(4))
		if not ecc.is_empty():
			return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {
				"scope": "ENCHANTED" if m.get_string(1).to_lower() == "enchanted" else "EQUIPPED",
				"power": int(m.get_string(2)), "toughness": int(m.get_string(3)), "condition": ecc}}
	## The Spheres: "If a red source would deal damage to you, prevent 1 of that damage." (RulesEngine.apply_prevention)
	m = _match("^if an? (white|blue|black|red|green) source would deal damage to you, prevent (\\d+|one|two|three) of that damage$", line)
	if m != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "prevent_color_to_you": {"color": COLOR_LETTERS[m.get_string(1).to_lower()], "n": _num(m.get_string(2))}}}
	## Kutzil, Malamet Exemplar: "Your opponents can't cast spells during your turn." (RulesEngine._cast_forbidden, on_your_turn)
	m = _match("^your opponents can't cast (spells|creature spells|noncreature spells|instant spells|sorcery spells) during your turn$", line)
	if m != null:
		var ccq := {"controller": "OPPONENT"}
		match m.get_string(1).to_lower():
			"creature spells":
				ccq["type"] = "creature"
			"noncreature spells":
				ccq["not_type"] = "creature"
			"instant spells":
				ccq["type"] = "instant"
			"sorcery spells":
				ccq["type"] = "sorcery"
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "NONE", "cant_cast": ccq, "on_your_turn": true}}
	## Rakdos, Lord of Riots: "Creature spells you cast cost {1} less to cast for each 1 life your opponents have lost this turn."
	m = _match("^creature spells you cast cost \\{(\\d)\\} less to cast for each 1 life your opponents have lost this turn$", line)
	if m != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "cost_reduction": {"amount": int(m.get_string(1)), "filter": {"type": "creature"}, "per_opp_life_lost": true}}}
	m = _match("^(creature|[a-z]+) spells you cast( of the chosen type)? cost \\{(\\d)\\} less to cast$", line)
	if m != null and not m.get_string(1).to_lower() in ["instant", "sorcery", "artifact", "enchantment", "noncreature", "historic"]:
		## ("Goblin spells", "Colorless spells", "Red spells")
		var f := _general_query("target " + m.get_string(1))
		if f.is_empty():
			return {}
		if m.get_string(2) != "":
			f["subtype"] = "$chosen"
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "cost_reduction": {"amount": int(m.get_string(3)), "filter": f}}}
	m = _match("^creature spells you cast with power (\\d+) or greater cost \\{(\\d)\\} less to cast$", line)
	if m != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "cost_reduction": {"amount": int(m.get_string(2)), "filter": {"type": "creature", "power_min": int(m.get_string(1))}}}}
	m = _match("^(instant and sorcery|instant|sorcery|artifact|enchantment|noncreature|historic) spells you cast cost \\{(\\d)\\} less to cast$", line)
	if m != null:
		var kind_word := m.get_string(1).to_lower()
		var cf := {}
		match kind_word:
			"instant and sorcery":
				cf = {"type_any": ["instant", "sorcery"]}
			"noncreature":
				cf = {"not_type": "creature"}
			"historic":
				cf = {"type_any": ["artifact", "legendary", "saga"]}
			_:
				cf = {"type": kind_word}
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "cost_reduction": {"amount": int(m.get_string(2)), "filter": cf}}}
	return _lord_static(line)


## "When ~ enters, ...", "Whenever ~ attacks, ...", "At the beginning of your upkeep, ...".
func _trigger_line(line: String) -> Dictionary:
	var m: RegExMatch
	m = _match("^at the beginning of (your|each|the|each player's|each opponent's) (upkeep|draw step|end step|combat on your turn), (.+)$", line)
	if m != null:
		var step_word := m.get_string(2).to_lower()
		var step := "UPKEEP" if step_word == "upkeep" else ("DRAW" if step_word == "draw step" else ("END" if step_word == "end step" else "BEGIN_COMBAT"))
		var whose_word := m.get_string(1).to_lower()
		var whose := "YOURS" if whose_word == "your" else ("EACH" if whose_word in ["each", "the", "each player's"] else "OPPONENT")
		return _trigger_with({"on": "BEGIN_STEP", "step": step, "whose": whose}, m.get_string(3))
	m = _match("^at the beginning of (your|each player's) (?:first|precombat) main phase, (.+)$", line)
	if m != null:
		return _trigger_with({"on": "BEGIN_STEP", "step": "MAIN1", "whose": "YOURS" if m.get_string(1).to_lower() == "your" else "EACH"}, m.get_string(2))
	## "At the beginning of your second main phase" / "... of each of your postcombat main phases" (Saga-like and Day cards)
	m = _match("^at the beginning of (your|each player's|each of your) (?:second|postcombat) main phases?, (.+)$", line)
	if m != null:
		return _trigger_with({"on": "BEGIN_STEP", "step": "MAIN2", "whose": "EACH" if m.get_string(1).to_lower() == "each player's" else "YOURS"}, m.get_string(2))
	## Black Vise / The Rack: "At the beginning of the chosen player's upkeep, ~ deals X damage to that player, where X is ..."
	m = _match("^at the beginning of the chosen player's (upkeep|draw step|end step), (.+)$", line)
	if m != null:
		var chstep: String = {"upkeep": "UPKEEP", "end step": "END", "draw step": "DRAW"}[m.get_string(1).to_lower()]
		return _trigger_with({"on": "BEGIN_STEP", "step": chstep, "whose": "CHOSEN_PLAYER"}, m.get_string(2))
	## Curses (Enchant player, CR 303.4): "At the beginning of enchanted player's upkeep, that player mills two cards." — on that
	## player's turn; "that player" / "they" / "enchanted player" is them.
	m = _match("^at the beginning of enchanted player's (upkeep|end step|draw step), (.+)$", line)
	if m != null:
		var cstep: String = {"upkeep": "UPKEEP", "end step": "END", "draw step": "DRAW"}[m.get_string(1).to_lower()]
		var ctext := m.get_string(2).replace("enchanted player", "that player")
		ctext = RegEx.create_from_string("^they ").sub(ctext, "that player ")
		return _trigger_with({"on": "BEGIN_STEP", "step": cstep, "whose": "ENCHANTED_PLAYER"}, ctext)
	## "Whenever enchanted player is attacked, create a Gold token. Each opponent attacking that player does the same." (Curse of
	## Opulence and its cycle)
	m = _match("^whenever enchanted player is attacked, (.+)$", line)
	if m != null:
		return _trigger_with({"on": "ENCHANTED_PLAYER_ATTACKED", "scope": "NONE"}, m.get_string(1))
	## "At the beginning of the upkeep of enchanted creature's controller, that player loses 2 life." (Aura curses on creatures)
	m = _match("^at the beginning of the upkeep of enchanted (?:creature|land|permanent|artifact)'s controller, (.+)$", line)
	if m != null:
		return _trigger_with({"on": "BEGIN_STEP", "step": "UPKEEP", "whose": "ENCHANTED_CONTROLLER"}, m.get_string(1))
	m = _match("^at the beginning of combat on your turn, (.+)$", line)
	if m != null:
		return _trigger_with({"on": "BEGIN_STEP", "step": "BEGIN_COMBAT", "whose": "YOURS"}, m.get_string(1))
	m = _match("^at the beginning of each combat, (.+)$", line)
	if m != null:
		return _trigger_with({"on": "BEGIN_STEP", "step": "BEGIN_COMBAT", "whose": "EACH"}, m.get_string(1))
	## A list inside the trigger condition has commas of its own: "an ability of an artifact, creature, or land".
	line = line.replace("artifact, creature, or land", "artifact or creature or land").replace("noncreature, nonland card", "noncreature nonland card")
	m = _match("^(?:when|whenever) (.+?), ((?:you may |if |[a-z~]).+)$", line)
	if m == null:
		return {}
	var header := m.get_string(1)
	var trig := _header(header)
	if trig.is_empty():
		if diag_on:
			diag.append("H:" + header)
		return {}
	var rest := m.get_string(2)
	## Intervening "if" clauses (CR 603.4): checked when the trigger would go on the stack.
	var gm := _match("^if the gift was promised, (.+)$", rest)
	if gm != null:
		trig["if_gift"] = true
		rest = gm.get_string(1)
	var pm := _match("^if you attacked with creatures with total power (\\d+) or greater this combat, (.+)$", rest)
	if pm != null:
		trig["attack_power_min"] = int(pm.get_string(1))
		rest = pm.get_string(2)
	var lm := _match("^if (?:you control|it's attacking) (?:your commander|the player with the most life or tied for most life), (.+)$", rest)
	if lm != null:
		if rest.to_lower().contains("commander"):
			trig["if_controls_commander"] = true
		else:
			trig["if_defender_most_life"] = true
		rest = lm.get_string(1)
	## Angelic Sleuth: "..., if it had counters on it, investigate."
	if rest.to_lower().begins_with("if it had counters on it, "):
		trig["if_had_counters"] = true
		rest = rest.substr(26)
	## Gruff Triplets: "When ~ enters, if it isn't a token, create two tokens that are copies of it."
	if rest.to_lower().begins_with("if it isn't a token, "):
		trig["if_not_token"] = true
		rest = rest.substr(21)
	## Harsh Mentor: only non-mana abilities are announced to this trigger anyway.
	if rest.to_lower().begins_with("if it isn't a mana ability, "):
		rest = rest.substr(28)
	var im := _match("^if (.+?), (.+)$", rest)
	if im != null and not trig.has("condition"):
		var icond := _condition(im.get_string(1))
		if not icond.is_empty():
			trig["condition"] = icond
			rest = im.get_string(2)
	return _trigger_with(trig, rest)


func _trigger_with(trig: Dictionary, effect_text: String) -> Dictionary:
	## "At the beginning of your upkeep, if <condition>, <effect>": the intervening if is checked when the trigger would go on the stack.
	var iff := _match("^if (.+?), (.+)$", effect_text)
	if iff != null and not trig.has("condition"):
		var icd := _condition(iff.get_string(1))
		if not icd.is_empty():
			trig["condition"] = icd
			effect_text = iff.get_string(2)
	var reader := OracleIr.new()
	reader._self_it = str(trig.get("scope", "SELF")) == "SELF"
	reader._other_it = str(trig.get("scope", "SELF")) in ["ANY", "OTHER"] or str(trig.get("on", "")) == "ATTACKS_ALONE"
	reader._damaged_creature = str(trig.get("on", "")) == "COMBAT_DAMAGE_TO_CREATURE"
	reader._combat_trigger = str(trig.get("on", "")) in ["BLOCKS", "BECOMES_BLOCKED"] and str(trig.get("scope", "SELF")) == "SELF"
	reader._damaged_player = str(trig.get("on", "")) == "COMBAT_DAMAGE_TO_PLAYER"
	## (sacrifice triggers carry who/filter instead of a scope; "When you sacrifice ~" has scope_self)
	reader._died_other = (str(trig.get("on", "")) == "DIES" and str(trig.get("scope", "SELF")) != "SELF") \
		or (str(trig.get("on", "")) == "SACRIFICED" and not bool(trig.get("scope_self", false)))
	reader._spell_trigger = str(trig.get("on", "")) == "SPELL_CAST" and not bool(trig.get("scope_self", false))
	reader._self_dies = str(trig.get("on", "")) == "DIES" and str(trig.get("scope", "SELF")) == "SELF"
	## "At the beginning of the upkeep of enchanted creature's controller, put a -1/-1 counter on that creature." (Unstable
	## Mutation): "that creature" is the enchanted one.
	if str(trig.get("whose", "")) == "ENCHANTED_CONTROLLER":
		effect_text = effect_text.replace("that creature", "enchanted creature").replace("That creature", "Enchanted creature")
	## "Whenever enchanted creature attacks, put a +1/+1 counter on it. Then if it has three or more +1/+1 counters on it, ..."
	## (the Ordeals): "it" is the enchanted / equipped creature, not the Aura.
	if str(trig.get("scope", "")) in ["ENCHANTED", "EQUIPPED"]:
		var host_word := "enchanted creature" if str(trig.get("scope", "")) == "ENCHANTED" else "equipped creature"
		var cre := RegEx.create_from_string("(counters? on) it\\b")
		effect_text = cre.sub(effect_text, "$1 " + host_word, true)
		effect_text = effect_text.replace("if it has", "if " + host_word + " has").replace("If it has", "If " + host_word + " has")
	if not reader._read_effects(effect_text):
		return {}
	return {"kind": "TRIGGERED", "trigger": trig, "costs": [], "targets": reader._targets, "effects": reader._effects, "restrictions": []}


## The trigger condition: "~ enters", "another Dinosaur you control enters", "~ dies", ...
func _header(h: String) -> Dictionary:
	var m: RegExMatch
	## A card named for two characters ("David and Carol Marcus") is written in the plural: "When ~ enter", "Whenever ~ attack".
	var plural := _match("^~ (enter|attack|block|die|deal)\\b(.*)$", h)
	if plural != null:
		var verb := plural.get_string(1).to_lower()
		h = "~ " + ("dies" if verb == "die" else verb + "s") + plural.get_string(2)
	## "When this creature enters or transforms into ~" / "Whenever this creature transforms into ~" (CR 701.28; the transform
	## fires TRANSFORMED on the face it became, KeywordActions.transform).
	if _match("^~ enters or transforms into ~$", h) != null:
		return {"on": "ENTERS_BATTLEFIELD", "also_on": ["TRANSFORMED"]}
	if _match("^~ transforms into ~$", h) != null or _match("^~ transforms$", h) != null:
		return {"on": "TRANSFORMED"}
	## "When you sacrifice ~" (Daemogoth Woe-Eater): the card's own trigger as it's sacrificed.
	if _match("^you sacrifice ~$", h) != null:
		return {"on": "SACRIFICED", "scope_self": true}
	## "Whenever ~ becomes the target of a spell or ability you control for the first time each turn" (Veteran Guardmouse) /
	## "... becomes the target of a spell" / "... of a spell or ability an opponent controls" (TriggerManager.on_targeted).
	m = _match("^~ becomes the target of a (spell|spell or ability)(?: (you control|an opponent controls))?( for the first time each turn)?$", h)
	if m != null:
		var bt := {"on": "BECOMES_TARGET", "spell_only": m.get_string(1).to_lower() == "spell",
			"by": "YOU" if m.get_string(2).to_lower() == "you control" else ("OPPONENT" if m.get_string(2) != "" else "ANY")}
		if m.get_string(3) != "":
			bt["once_per_turn"] = true
		return bt
	## "Whenever day becomes night or night becomes day" (CR 726.2): not the first time it becomes day.
	if _match("^day becomes night or night becomes day$", h) != null:
		return {"on": "DAY_NIGHT_CHANGED", "scope": "YOU"}
	## "Whenever you commit a crime" (CR 700.13; TriggerManager.check_crime).
	if _match("^you commit a crime$", h) != null:
		return {"on": "CRIME", "scope": "YOU"}
	## "Whenever a creature dealt damage by ~ this turn dies" (Sengir Vampire, Blood Cultist): its last known damage sources.
	if _match("^an? (?:creature|permanent) dealt damage by ~ this turn dies$", h) != null:
		return {"on": "DIES", "scope": "ANY", "filter": {"type": "creature"}, "damaged_by_self": true}
	## "Whenever you cycle or discard a card" (Ruthless Sniper): cycling discards the card (CR 702.29a), so this is the discard
	## event, once per card.
	## "Whenever you discard one or more cards" (Toluz, Clever Conductor): once per batch of discards.
	var dbm := _match("^(you|an opponent|a player) discards? one or more cards$", h)
	if dbm != null:
		return {"on": "DISCARDED", "scope": "ANY", "batch": true, "who": {"you": "YOU", "a player": "ANY", "an opponent": "OPPONENT"}[dbm.get_string(1).to_lower()]}
	var cdm := _match("^(you|a player|an opponent) cycles? or discards? (?:a|another) card$", h)
	if cdm != null:
		return {"on": "DISCARDED", "scope": "ANY", "who": {"you": "YOU", "a player": "ANY", "an opponent": "OPPONENT"}[cdm.get_string(1).to_lower()]}
	## "Whenever ~ blocks a creature with flying" / "... blocks a green creature": BLOCKS with a filter on what it blocks.
	var bm := _match("^~ blocks an? (.+)$", h)
	if bm != null and bm.get_string(1).to_lower() != "creature":
		var bq := _general_query("target " + bm.get_string(1).to_lower())
		if not bq.is_empty():
			return {"on": "BLOCKS", "vs_filter": bq}
	## "Whenever ~ attacks while saddled" (Brightfield Mustang): the attack trigger, only while it's saddled.
	var sm := _match("^(.+?) while saddled$", h)
	if sm != null:
		var sinner := _header(sm.get_string(1))
		if not sinner.is_empty() and not sinner.has("condition"):
			sinner["condition"] = {"saddled": true}
			return sinner
	## "~ attacks while you don't control another Dinosaur": the event with a condition checked when it triggers.
	var wm := _match("^(.+?) while (you (?:don't )?control .+)$", h)
	if wm != null:
		var wcond := _condition(wm.get_string(2))
		if not wcond.is_empty():
			var winner := _header(wm.get_string(1))
			if not winner.is_empty() and not winner.has("condition"):
				winner["condition"] = wcond
				return winner
	## "Whenever you sacrifice a Food" / "a player sacrifices a permanent" / "an opponent sacrifices a creature".
	m = _match("^(an opponent|a player|you) sacrifices? (?:an? |another )?(permanent|creature|artifact|enchantment|land|[a-z]+)$", h)
	if m != null:
		var sac_noun := m.get_string(2).to_lower()
		var sac_filter := {}
		if sac_noun in ["creature", "artifact", "enchantment", "land"]:
			sac_filter = {"type": sac_noun}
		elif sac_noun != "permanent":
			sac_filter = {"subtype": _cap(sac_noun)}
		return {"on": "SACRIFICED", "scope": "ANY", "filter": sac_filter, "who": {"an opponent": "OPPONENT", "a player": "ANY", "you": "YOU"}[m.get_string(1).to_lower()]}
	## "When you cycle ~" (Shark Typhoon, Decree of Pain): the card's own trigger, from the graveyard.
	if _match("^you cycle ~$", h) != null:
		return {"on": "CYCLED_SELF", "scope": "ANY"}
	## "Whenever you discard a card" / "an opponent discards a card".
	m = _match("^(an opponent|a player|you) discards? an? ((?:non)?(?:land|creature)(?: (?:non)?(?:land|creature))? )?card$", h)
	if m != null:
		var disc_trig := {"on": "DISCARDED", "scope": "ANY", "who": {"an opponent": "OPPONENT", "a player": "ANY", "you": "YOU"}[m.get_string(1).to_lower()]}
		## Waste Not: "a noncreature, nonland card".
		var disc_not: Array = []
		var disc_only: Array = []
		for dw in m.get_string(2).replace(",", "").split(" ", false):
			var dws := str(dw).to_lower()
			if dws.begins_with("non"):
				disc_not.append(dws.substr(3))
			else:
				disc_only.append(dws)
		if not disc_not.is_empty() or not disc_only.is_empty():
			disc_trig["card_filter"] = {"not_types": disc_not, "only_types": disc_only}
		return disc_trig
	## "Whenever you create one or more creature tokens".
	if _match("^you create one or more (?:creature )?tokens$", h) != null:
		return {"on": "TOKENS_CREATED", "scope": "ANY"}
	## Mana from lands: "an opponent taps a land for mana" (Manabarbs / Storm Cauldron style).
	m = _match("^(an opponent|a player|you) taps? an? (?:land|permanent) for mana$", h)
	if m != null and not m.get_string(0).to_lower().contains("permanent"):
		return {"on": "TAPPED_FOR_MANA", "scope": "ANY", "who": {"an opponent": "OPPONENT", "a player": "ANY", "you": "YOU"}[m.get_string(1).to_lower()]}
	## "When enchanted creature dies" (Angelic Destiny): watched by the Aura, even from the graveyard.
	if _match("^enchanted creature dies$", h) != null:
		return {"on": "DIES", "scope": "ENCHANTED"}
	## "When you control no Islands, sacrifice ~." (CR 603.8)
	m = _match("^you control no ([a-z]+?)s$", h)
	if m != null:
		return {"on": "STATE_NO_TYPE", "subtype": _cap(m.get_string(1))}
	## Thunderbreak Regent: "Whenever a Dragon you control becomes the target of a spell or ability an opponent controls".
	m = _match("^an? ([a-z]+) you control becomes the target of a spell or ability an opponent controls$", h)
	if m != null:
		var tw := m.get_string(1).to_lower()
		var tq := {"controller": "SOURCE_CONTROLLER"}
		if tw in ["creature", "artifact", "enchantment", "land", "planeswalker"]:
			tq["type"] = tw
		else:
			tq["subtype"] = _cap(tw)
		return {"on": "OTHER_BECOMES_TARGET", "scope": "ANY", "filter": tq}
	## "When ~ becomes the target of a spell or ability [an opponent controls]" (CR 603.2).
	m = _match("^(?:~|this creature) becomes the target of a spell or ability( an opponent controls)?$", h)
	if m != null:
		return {"on": "BECOMES_TARGET", "opp_only": m.get_string(1) != ""}
	## "Whenever equipped creature dies" (Skullclamp): watched by the Equipment.
	if _match("^equipped creature dies$", h) != null:
		return {"on": "DIES", "scope": "EQUIPPED"}
	## "Whenever this creature mutates" (CR 702.140d).
	if _match("^(?:~|this creature) mutates$", h) != null:
		return {"on": "MUTATES"}
	if _match("^you win a clash$", h) != null:
		return {"on": "CLASH_WON", "scope": "YOU"}
	## "Whenever you cast your first noncreature spell each turn" (CR 603.2): only the first such spell counts.
	m = _match("^you cast your first (noncreature|creature|instant or sorcery|instant|sorcery|artifact|enchantment) spell each turn$", h)
	if m != null:
		var cf := _cast_filter(m.get_string(1))
		if not cf.is_empty():
			(cf["filter"] as Dictionary)["nth"] = 1
			return cf
	## "Whenever you cast your first spell during each opponent's turn" (Alela, Cunning Conqueror): the first of that turn.
	m = _match("^you cast your first (spell|noncreature spell|creature spell|instant or sorcery spell) during each opponent's turn$", h)
	if m != null:
		var ocf: Dictionary = {"on": "SPELL_CAST", "filter": {"controller": "SOURCE_CONTROLLER"}} if m.get_string(1) == "spell" else _cast_filter(m.get_string(1).trim_suffix(" spell"))
		if not ocf.is_empty():
			(ocf["filter"] as Dictionary)["nth"] = 1
			(ocf["filter"] as Dictionary)["when_turn"] = "OPPONENT"
			return ocf
	if _match("^an opponent casts a spell$", h) != null:
		return {"on": "SPELL_CAST", "filter": {"controller": "OPPONENT"}}
	if _match("^you cast a spell that targets (?:~|this creature)$", h) != null:
		return {"on": "SPELL_CAST", "filter": {"controller": "SOURCE_CONTROLLER", "targets_self": true}}
	if _match("^you cast a spell from anywhere other than your hand$", h) != null:
		return {"on": "SPELL_CAST", "filter": {"controller": "SOURCE_CONTROLLER", "not_from_hand": true}}
	## "Whenever you cast a spell from your graveyard" (Burning Vengeance) / "... from exile" / "a player casts a spell from a graveyard"
	## (Ash Zealot) / "you cast a spell of the chosen color" (Diamond Mare)
	m = _match("^(you cast|a player casts|an opponent casts) a spell (?:from (your graveyard|a graveyard|their graveyard|exile)|of the chosen (color|type))$", h)
	if m != null:
		var zf := {}
		if not m.get_string(1).to_lower().begins_with("a player"):
			zf["controller"] = "SOURCE_CONTROLLER" if m.get_string(1).to_lower().begins_with("you") else "OPPONENT"
		if m.get_string(2) != "":
			zf["from_zone"] = "EXILE" if m.get_string(2).to_lower() == "exile" else "GRAVEYARD"
		else:
			zf["query"] = {"color" if m.get_string(3).to_lower() == "color" else "subtype": "$chosen"}
		return {"on": "SPELL_CAST", "filter": zf}
	if _match("^(?:another|a) player casts a spell from anywhere other than their hand$", h) != null:
		return {"on": "SPELL_CAST", "filter": {"controller": "OPPONENT", "not_from_hand": true}}
	if _match("^a player casts a spell$", h) != null:
		return {"on": "SPELL_CAST", "filter": {}}
	m = _match("^a player casts an? (instant or sorcery|creature|noncreature|instant|sorcery|artifact|enchantment) spell$", h)
	if m != null:
		var pf := _cast_filter(m.get_string(1))
		if not pf.is_empty():
			(pf["filter"] as Dictionary).erase("controller")
			return pf
	m = _match("^an opponent casts an? (instant or sorcery|creature|noncreature|instant|sorcery|artifact|enchantment) spell$", h)
	if m != null:
		var of := _cast_filter(m.get_string(1))
		if not of.is_empty():
			(of["filter"] as Dictionary)["controller"] = "OPPONENT"
			return of
	if _match("^a commander you control enters(?: the battlefield)?(?: or attacks)?$", h) != null:
		return {"on": "ENTERS_BATTLEFIELD", "scope": "ANY", "filter": {"controller": "SOURCE_CONTROLLER", "commander": true}}
	m = _match("^an? ([a-z]+) you control with ([a-z]+) enters(?: the battlefield)?$", h)
	if m != null and m.get_string(2) in KEYWORDS:
		var kf := _noun_filter(m.get_string(1))
		kf["keyword"] = _cap(m.get_string(2))
		return {"on": "ENTERS_BATTLEFIELD", "scope": "ANY", "filter": kf}
	m = _match("^another nontoken ([a-z]+) you control enters(?: the battlefield)?$", h)
	if m != null:
		var nf := _noun_filter(m.get_string(1))
		nf["nontoken"] = true
		return {"on": "ENTERS_BATTLEFIELD", "scope": "OTHER", "filter": nf}
	m = _match("^an? nontoken ([a-z]+) you control dies$", h)
	if m != null:
		var df := _noun_filter(m.get_string(1))
		df["nontoken"] = true
		return {"on": "DIES", "scope": "ANY", "filter": df}
	if _match("^a creature attacks you or a planeswalker you control$", h) != null:
		return {"on": "ATTACKS", "scope": "ANY", "filter": {"controller": "OPPONENT", "type": "creature"}}
	if _match("^~ enters(?: the battlefield)?$", h) != null:
		return {"on": "ENTERS_BATTLEFIELD"}
	m = _match("^~ or another ([a-z]+) you control enters(?: the battlefield)?$", h)
	if m != null:
		return {"on": "ENTERS_BATTLEFIELD", "scope": "ANY", "filter": _noun_filter(m.get_string(1))}
	m = _match("^another ([a-z]+) you control enters(?: the battlefield)?$", h)
	if m != null:
		return {"on": "ENTERS_BATTLEFIELD", "scope": "OTHER", "filter": _noun_filter(m.get_string(1))}
	m = _match("^another ([a-z]+) enters(?: the battlefield)? under your control$", h)
	if m != null:
		return {"on": "ENTERS_BATTLEFIELD", "scope": "OTHER", "filter": _noun_filter(m.get_string(1))}
	m = _match("^an? ([a-z]+) you control enters(?: the battlefield)?$", h)
	if m != null:
		return {"on": "ENTERS_BATTLEFIELD", "scope": "ANY", "filter": _noun_filter(m.get_string(1))}
	if _match("^~ attacks$", h) != null:
		return {"on": "ATTACKS"}
	## "Whenever ~ deals combat damage to a player or planeswalker / battle": only players can be attacked at this table, so
	## combat damage only ever reaches players.
	if _match("^~ deals combat damage to a player or (?:planeswalker|battle)$", h) != null:
		return {"on": "COMBAT_DAMAGE_TO_PLAYER"}
	## "Whenever a creature attacks you" (Briar Patch): an attacker whose defending player is you.
	m = _match("^an? (.+?) attacks you$", h)
	if m != null:
		var atf := _event_subject(m.get_string(1), false)
		if not atf.is_empty():
			return {"on": "ATTACKS", "scope": "ANY", "filter": atf, "to_you": true}
	## "Whenever a creature deals combat damage to you" (Hixus, Prison Warden)
	m = _match("^an? (.+?) deals combat damage to you$", h)
	if m != null:
		var cdf := _event_subject(m.get_string(1), false)
		if not cdf.is_empty():
			return {"on": "COMBAT_DAMAGE_TO_PLAYER", "scope": "ANY", "filter": cdf, "to_you": true}
	## Battalion: "Whenever ~ and at least two other creatures attack" / "... two other Soldiers attack".
	m = _match("^~ and at least (one|two|three|four|\\d+) other (.+?) attack$", h)
	if m != null:
		var bt := {"on": "ATTACKS", "others_min": _num(m.get_string(1))}
		if not (m.get_string(2).to_lower() in ["creatures", "creature"]):
			var bf := _event_subject(m.get_string(2), false)
			if bf.is_empty():
				return {}
			bt["others_filter"] = bf
		return bt
	## "Whenever ~ attacks for the first time each turn" (Aurelia, with additional combat phases): its first attack only.
	if _match("^~ attacks for the first time each turn$", h) != null:
		return {"on": "ATTACKS", "once_per_turn": true}
	if _match("^~ blocks(?: a creature)?$", h) != null:
		return {"on": "BLOCKS"}
	if _match("^~ becomes blocked(?: by a creature)?$", h) != null:
		return {"on": "BECOMES_BLOCKED"}
	if _match("^~ leaves the battlefield$", h) != null:
		return {"on": "LEAVES"}
	## "Whenever equipped creature deals combat damage to a player, ..." (Skullclamp-style Equipment, Auras): watched by the attachment.
	m = _match("^(equipped|enchanted) creature deals combat damage to a player$", h)
	if m != null:
		return {"on": "COMBAT_DAMAGE_TO_PLAYER", "scope": "EQUIPPED" if m.get_string(1).to_lower() == "equipped" else "ENCHANTED"}
	## God-Eternal Bontu: "When ~ dies or is put into exile from the battlefield".
	if _match("^(?:~|this creature) dies or is put into exile from the battlefield$", h) != null:
		return {"on": "DIES_OR_EXILED"}
	## Syr Konrad: cards reaching or leaving a graveyard.
	m = _match("^an? ([a-z]+) card is put into a graveyard from anywhere other than the battlefield$", h)
	if m != null and m.get_string(1).to_lower() in TYPE_WORDS:
		return {"on": "CARD_TO_GRAVEYARD", "scope": "ANY", "filter": {"type": m.get_string(1).to_lower()}}
	## "Whenever a land card is put into your graveyard from anywhere" / "Whenever one or more creature cards are put into your
	## graveyard from your library" (once per batch, CR 603.2c)
	m = _match("^an? ([a-z]+ )?card is put into (your|an opponent's) graveyard from anywhere$", h)
	if m != null:
		var ga := {"on": "CARD_TO_GY_ANY", "scope": "ANY", "mine": true} if m.get_string(2).to_lower() == "your" else {"on": "CARD_TO_GY_ANY", "scope": "ANY", "theirs": true}
		var gat := m.get_string(1).strip_edges().to_lower()
		if gat != "":
			if not (gat in TYPE_WORDS or gat in ["instant", "sorcery"]):
				return {}
			ga["filter"] = {"type": gat}
		return ga
	m = _match("^one or more ([a-z]+ )?cards are put into your graveyard from (anywhere|your library)$", h)
	if m != null:
		var gb := {"on": "CARD_TO_GY_ANY", "scope": "ANY", "mine": true, "batch": true}
		var gbt := m.get_string(1).strip_edges().to_lower()
		if gbt != "":
			if not (gbt in TYPE_WORDS or gbt in ["instant", "sorcery"]):
				return {}
			gb["filter"] = {"type": gbt}
		if m.get_string(2).to_lower() == "your library":
			gb["from_zone"] = "LIBRARY"
		return gb
	m = _match("^an? ([a-z]+) card leaves your graveyard$", h)
	if m != null and m.get_string(1).to_lower() in TYPE_WORDS:
		return {"on": "LEAVES_GRAVEYARD", "scope": "ANY", "filter": {"type": m.get_string(1).to_lower()}, "mine": true}
	## "Whenever one or more [creature] cards leave your graveyard" (Fang, Desecrated Tomb): once for each batch of cards that leave
	## together (CR 603.2c), not once per card.
	m = _match("^one or more (?:([a-z]+) )?cards leave your graveyard$", h)
	if m != null and (m.get_string(1) == "" or m.get_string(1).to_lower() in TYPE_WORDS):
		var lg := {"on": "LEAVES_GRAVEYARD", "scope": "ANY", "mine": true, "batch": true}
		if m.get_string(1) != "":
			lg["filter"] = {"type": m.get_string(1).to_lower()}
		return lg
	## Parapet Thrasher: "Whenever one or more Dragons you control deal combat damage to an opponent".
	m = _match("^one or more ([a-z]+?)s you control deal combat damage to an opponent$", h)
	if m != null:
		var gq := {"controller": "SOURCE_CONTROLLER"}
		if m.get_string(1).to_lower() == "creature":
			gq["type"] = "creature"
		else:
			gq["subtype"] = _cap(m.get_string(1))
		return {"on": "GROUP_COMBAT_DAMAGE_TO_OPPONENT", "scope": "ANY", "filter": gq}
	if _match("^~ attacks alone$", h) != null:
		return {"on": "SELF_ATTACKS_ALONE"}
	## "Whenever a creature you control attacks alone" / "a Samurai or Warrior you control attacks alone": exalted's event with a filter.
	m = _match("^an? (.+) you control attacks alone$", h)
	if m != null:
		var aaq := _event_subject(m.get_string(1) + " you control", true)
		if not aaq.is_empty():
			return {"on": "ATTACKS_ALONE", "scope": "ANY", "filter": aaq}
	## Things a player does: "whenever you exert a creature", "you cycle a card", "you surveil", "the Ring tempts you".
	if _match("^you exert (?:a|one or more) creatures?$", h) != null:
		return {"on": "EXERTED", "scope": "YOU"}
	if _match("^you cycle (?:a|another) card$", h) != null:
		return {"on": "CYCLED", "scope": "YOU"}
	m = _match("^(a player|an opponent) cycles a card$", h)
	if m != null:
		return {"on": "PLAYER_CYCLED", "who": "ANY" if m.get_string(1).to_lower() == "a player" else "OPPONENT"}
	if _match("^you surveil$", h) != null:
		return {"on": "SURVEILED", "scope": "YOU"}
	if _match("^you scry$", h) != null:
		return {"on": "SCRIED", "scope": "YOU"}
	## "Whenever you scry or surveil" (Denzilore Fatehold): either event.
	if _match("^you scry or surveil$", h) != null:
		return {"on": "SCRIED", "also_on": ["SURVEILED"], "scope": "YOU"}
	## "Whenever ~ deals combat damage to an opponent" (two seats: the player it damaged is always an opponent).
	if _match("^~ deals combat damage to an opponent$", h) != null:
		return {"on": "COMBAT_DAMAGE_TO_PLAYER"}
	## "Whenever you attack a player" (Long-Range Sensor): you attack (two seats: the player is the opponent).
	if _match("^you attack a player$", h) != null:
		return {"on": "ATTACKS", "scope": "YOU"}
	## "Whenever a creature you control with a +1/+1 counter on it dies" (Skyclave Shadowcat): its last known counters.
	## "Whenever a creature with a -1/-1 counter on it dies" (The Scorpion God): any player's; "an opponent controls" theirs.
	m = _match("^an? ([a-z]+)( you control| an opponent controls)? with an? (\\+1/\\+1|-1/-1|[a-z]+) counter on it dies$", h)
	if m != null:
		var cdf: Dictionary = _noun_filter(m.get_string(1))
		match m.get_string(2).strip_edges().to_lower():
			"":
				cdf.erase("controller")
			"an opponent controls":
				cdf["controller"] = "OPPONENT"
		cdf["has_counter"] = m.get_string(3).to_lower()
		return {"on": "DIES", "scope": "ANY", "filter": cdf}
	if _match("^the ring tempts you$", h) != null:
		return {"on": "RING_TEMPTS", "scope": "YOU"}
	m = _match("^you cast your (first|second|third|fourth) spell each turn$", h)
	if m != null:
		return {"on": "SPELL_CAST", "filter": {"controller": "SOURCE_CONTROLLER", "nth": {"first": 1, "second": 2, "third": 3, "fourth": 4}[m.get_string(1).to_lower()]}}
	## The Lord of Pain: "Whenever a player casts their first spell each turn".
	if _match("^a player casts their first spell each turn$", h) != null:
		return {"on": "SPELL_CAST", "filter": {"nth": 1}}
	## Esper Sentinel: "Whenever an opponent casts their first noncreature spell each turn" / "... their first spell each turn"
	m = _match("^an opponent casts their (first|second) (noncreature |creature |instant or sorcery )?spell each turn$", h)
	if m != null:
		var ospf := {"controller": "OPPONENT", "nth": {"first": 1, "second": 2}[m.get_string(1).to_lower()]}
		var okind := m.get_string(2).strip_edges().to_lower()
		if okind != "":
			ospf["types"] = ["instant", "sorcery"] if okind == "instant or sorcery" else [okind]
		return {"on": "SPELL_CAST", "filter": ospf}
	if _match("^you attack$", h) != null:
		return {"on": "ATTACKS", "scope": "YOU"}
	## "Whenever one or more creatures you control attack" (the same as "whenever you attack") / "one or more Elves you control
	## attack" (Grand Warlord Radha's cousins: only when at least one of them attacks).
	m = _match("^one or more (.+?) you control attack(?: a player)?$", h)
	if m != null:
		if m.get_string(1).to_lower() == "creatures":
			return {"on": "ATTACKS", "scope": "YOU"}
		var af := _event_subject(m.get_string(1), false)
		if not af.is_empty():
			return {"on": "ATTACKS", "scope": "YOU", "attacker_filter": af}
	m = _match("^an? ([a-z]+) you control attacks$", h)
	if m != null:
		return {"on": "ATTACKS", "scope": "ANY", "filter": _noun_filter(m.get_string(1))}
	if _match("^~ dies$", h) != null:
		return {"on": "DIES"}
	m = _match("^another ([a-z]+) you control dies$", h)
	if m != null:
		return {"on": "DIES", "scope": "OTHER", "filter": _noun_filter(m.get_string(1))}
	m = _match("^an? ([a-z]+) you control dies$", h)
	if m != null:
		return {"on": "DIES", "scope": "ANY", "filter": _noun_filter(m.get_string(1))}
	if _match("^~ deals combat damage to a player$", h) != null:
		return {"on": "COMBAT_DAMAGE_TO_PLAYER"}
	if _match("^~ deals combat damage to a player or planeswalker$", h) != null:
		return {"on": "COMBAT_DAMAGE_TO_PLAYER"}
	if _match("^~ deals combat damage to a creature$", h) != null:
		return {"on": "COMBAT_DAMAGE_TO_CREATURE"}
	m = _match("^an? ([a-z]+) you control deals combat damage to a player$", h)
	if m != null:
		return {"on": "COMBAT_DAMAGE_TO_PLAYER", "scope": "ANY", "filter": _noun_filter(m.get_string(1))}
	## "Whenever a creature you control with a counter on it / with deathtouch / with power 2 or less deals combat damage to a
	## player" (Ray Fillet, Oona's Blackguard): any group of your creatures the subject reader knows.
	m = _match("^an? (creature you control .+) deals combat damage to a player$", h)
	if m != null:
		var cdq := _event_subject(m.get_string(1), false)
		if not cdq.is_empty() and str(cdq.get("controller", "")) == "SOURCE_CONTROLLER":
			return {"on": "COMBAT_DAMAGE_TO_PLAYER", "scope": "ANY", "filter": cdq}
	if _match("^~ is dealt damage$", h) != null or _match("^a source deals damage to ~$", h) != null:
		return {"on": "DAMAGED"}
	## "Whenever you're dealt damage, put that many charge counters on ~." (Sun Droplet, Darien)
	if _match("^you(?:'re| are) dealt damage$", h) != null:
		return {"on": "YOU_DAMAGED"}
	## "Whenever a creature deals damage to you, destroy it." (Dread) / "Whenever a source an opponent controls deals damage to you"
	m = _match("^an? (creature|source)( an opponent controls)? deals damage to you$", h)
	if m != null:
		var ysf := {"type": "creature"} if m.get_string(1).to_lower() == "creature" else {}
		if m.get_string(2) != "":
			ysf["controller"] = "OPPONENT"
		return {"on": "YOU_DAMAGED", "scope": "ANY", "source_filter": ysf}
	## "Whenever enchanted creature becomes the target of a spell or ability" (Crystallization): "that creature" is the enchanted one.
	m = _match("^enchanted (creature|permanent) becomes the target of a (spell or ability|spell)$", h)
	if m != null:
		return {"on": "ENCHANTED_BECOMES_TARGET", "scope": "ANY", "spell_only": m.get_string(2).to_lower() == "spell"}
	## "Whenever you attack while creatures you control have total power 8 or greater" (Tactical Officer)
	m = _match("^you attack while creatures you control have total power (\\d+) or greater$", h)
	if m != null:
		return {"on": "ATTACKS", "scope": "YOU", "you_power_min": int(m.get_string(1))}
	## "Whenever you roll one or more dice" (CR 706)
	if _match("^you roll one or more dice$", h) != null:
		return {"on": "DICE_ROLLED"}
	## "Whenever you lose life, ..." (ctx.amount: how much)
	if _match("^you lose life$", h) != null:
		return {"on": "YOU_LOSE_LIFE"}
	if _match("^you lose life for the first time each turn$", h) != null:
		return {"on": "YOU_LOSE_LIFE", "first_each_turn": true}
	## "Whenever an opponent draws their second card each turn" (Defacing Duskmage)
	m = _match("^an opponent draws their (second|third) card each turn$", h)
	if m != null:
		return {"on": "DRAWS", "who": "OPPONENT", "nth": 2 if m.get_string(1).to_lower() == "second" else 3}
	m = _match("^an? ([a-z]+) you control is dealt damage$", h)
	if m != null:
		return {"on": "DAMAGED", "scope": "ANY", "filter": _noun_filter(m.get_string(1))}
	if _match("^one or more creatures you control with trample deal combat damage to a player$", h) != null:
		return {"on": "TRAMPLE_DAMAGE"}
	if _match("^an opponent activates an ability of a creature or land that isn't a mana ability$", h) != null:
		return {"on": "OPP_ACTIVATES"}
	if _match("^you gain life$", h) != null:
		return {"on": "LIFE_GAINED", "scope": "YOU"}
	m = _match("^(you|an opponent|a player) draws? a card$", h)
	if m != null:
		return {"on": "DRAWS", "who": {"you": "YOU", "an opponent": "OPPONENT", "a player": "ANY"}[m.get_string(1).to_lower()]}
	if _match("^you cast a creature spell of the chosen type$", h) != null:
		return {"on": "SPELL_CAST", "filter": {"controller": "SOURCE_CONTROLLER", "query": {"type": "creature", "subtype": "$chosen"}}}
	if _match("^you cast a spell$", h) != null:
		return {"on": "SPELL_CAST", "filter": {"controller": "SOURCE_CONTROLLER"}}
	m = _match("^you cast (?:an? )?(.+?) spell$", h)
	if m != null:
		var ycf := _cast_filter(m.get_string(1))
		if not ycf.is_empty():
			return ycf
	m = _match("^there are (two|three|four|five|six|seven|\\d+) or more ([a-z]+) counters on ~$", h)
	if m != null:
		return {"on": "STATE_COUNTERS", "counter": m.get_string(2).to_lower(), "min": _num(m.get_string(1))}
	if _match("^equipped creature attacks$", h) != null:
		return {"on": "ATTACKS", "scope": "EQUIPPED"}
	m = _match("^you draw your (second|third|fourth) card each turn$", h)
	if m != null:
		return {"on": "DRAWS", "who": "YOU", "nth": {"second": 2, "third": 3, "fourth": 4}[m.get_string(1).to_lower()]}
	m = _match("^(one or more )?(?:an? )?([a-z' -]+?) you control deals? combat damage to a player$", h)
	if m != null:
		var cd_subject := _event_subject(m.get_string(2).to_lower(), false)
		if not cd_subject.is_empty():
			cd_subject["controller"] = "SOURCE_CONTROLLER"
			var cdt := {"on": "COMBAT_DAMAGE_TO_PLAYER", "scope": "ANY", "filter": cd_subject}
			if m.get_string(1) != "":
				cdt["once_per_turn"] = true
			return cdt
	if _match("^another permanent you control leaves the battlefield$", h) != null:
		return {"on": "LEAVES", "scope": "OTHER", "filter": {"controller": "SOURCE_CONTROLLER"}}
	m = _match("^you attack with (two|three|four|\\d+) or more creatures$", h)
	if m != null:
		return {"on": "ATTACKS", "scope": "YOU", "attackers_min": _num(m.get_string(1))}
	m = _match("^another player attacks with (two|three|four|\\d+) or more creatures$", h)
	if m != null:
		return {"on": "OPP_ATTACKS", "attackers_min": _num(m.get_string(1))}
	if _match("^you put one or more \\+1/\\+1 counters on ~$", h) != null:
		return {"on": "COUNTERS_PUT"}
	## "Whenever you expend 4, ..." (expend: spending your fourth total mana on spells this turn)
	m = _match("^you expend (\\d+)$", h)
	if m != null:
		return {"on": "EXPEND", "n": int(m.get_string(1))}
	## "When this Class becomes level 2, ..." (CR 716.2c: the level-up ability's counter makes it that level).
	m = _match("^~ becomes level (\\d+)$", h)
	if m != null:
		return {"on": "CLASS_LEVEL", "level": int(m.get_string(1))}
	if _match("^you gain life for the first time each turn$", h) != null:
		return {"on": "LIFE_GAINED", "scope": "YOU", "first_each_turn": true}
	if _match("^an opponent loses life for the first time during each of their turns$", h) != null:
		return {"on": "OPP_LOSES_LIFE_FIRST"}
	## "Whenever an opponent activates an ability of an artifact, creature, or land (on the battlefield)".
	m = _match("^an opponent activates an ability of an? ([a-z ]+?)(?: on the battlefield)?$", h)
	if m != null:
		var types: Array = []
		for part in m.get_string(1).to_lower().replace(" or ", " ").split(" ", false):
			if str(part) in ["artifact", "creature", "land", "planeswalker"]:
				types.append(str(part))
		if not types.is_empty():
			return {"on": "OPP_ACTIVATES", "types": types}
	## "Whenever one or more other creatures die" (Morbid Opportunist).
	m = _match("^one or more (other )?(.+?) (?:die|enter)$", h)
	if m != null:
		var mf := _event_subject(m.get_string(2), false)
		if not mf.is_empty():
			return {"on": "DIES" if h.to_lower().ends_with("die") else "ENTERS_BATTLEFIELD", "scope": "OTHER" if m.get_string(1) != "" else "ANY", "filter": mf}
	## "Whenever ~ or another creature dies" (Blood Artist): itself and any other creature.
	m = _match("^~ or another (.+?) (dies|enters(?: the battlefield)?)$", h)
	if m != null:
		var of2 := _event_subject(m.get_string(1), false)
		if not of2.is_empty():
			return {"on": "DIES" if m.get_string(2) == "dies" else "ENTERS_BATTLEFIELD", "scope": "ANY", "filter": of2}
	## Any subject the generic grammar knows: "a creature an opponent controls dies", "another nontoken artifact you control
	## enters", "a creature you control with flying attacks".
	m = _match("^(an?|another|one or more) (.+?) (enters(?: the battlefield)?|dies|attacks)(?: under your control)?$", h)
	if m != null:
		var gf := _event_subject(m.get_string(2), h.to_lower().ends_with("under your control"))
		if not gf.is_empty():
			var ev := m.get_string(3).to_lower()
			var on := "ENTERS_BATTLEFIELD" if ev.begins_with("enters") else ("DIES" if ev == "dies" else "ATTACKS")
			return {"on": on, "scope": "OTHER" if m.get_string(1).to_lower() == "another" else "ANY", "filter": gf}
	## "When you cast this spell" (Emrakul, Ulamog, Eldrazi cast triggers): the spell's own trigger, while it is on the stack.
	if _match("^you cast ~$", h) != null:
		return {"on": "SPELL_CAST", "scope_self": true}
	## "Whenever one or more +1/+1 counters are put on ~".
	if _match("^one or more \\+1/\\+1 counters are put on ~$", h) != null:
		return {"on": "COUNTERS_PUT"}
	var cast_h := _cast_header(h)
	if not cast_h.is_empty():
		return cast_h
	return _subject_event_header(h)


## "Look at the top card of your library. [If it's a creature card,] you may [reveal it and] put it into your hand. [If you don't
## put it into your hand, / Otherwise,] [you may] put it on the bottom of your library." -> TOP_CARD_DECIDE (or PEEK_TOP for a
## bare look). Returns how many sentences it used, 0 if this isn't such a chain.
func _top_card_chain(sentences: Array, i: int) -> int:
	var first := str(sentences[i]).to_lower()
	var lm := _match("^(look at|reveal) the top card of your library$", first)
	if lm == null:
		## "Scry 1, then reveal the top card of your library. ~ gets -X/-X ..., where X is that card's mana value." (Putrid
		## Cyclops): when the look-chain reader doesn't know what follows, the scry, then the reveal remembered (REVEAL_TOP).
		var sm := _match("^scry (\\d+), then reveal the top card of your library$", first)
		if sm == null or i + 1 >= sentences.size():
			return 0
		var se0 := _effects.size()
		var st0 := _targets.size()
		var spl := _pay_links
		var sknown := _look_chain(sentences, i)
		_effects.resize(se0)
		_targets.resize(st0)
		_pay_links = spl
		if sknown > 0:
			return 0
		_effects.append({"kind": "SCRY", "params": {"n": int(sm.get_string(1))}})
		_effects.append({"kind": "REVEAL_TOP", "params": {}})
		_revealed_top = true
		return 1
	var reveal := lm.get_string(1).to_lower() == "reveal"
	var dests := "(into your hand|onto the battlefield( tapped)?|into your graveyard|on the bottom of your library|on top of your library)"
	var params := {"reveal": reveal}
	var used := 1
	var nxt := str(sentences[i + 1]).to_lower() if i + 1 < sentences.size() else ""
	var main_m := _match("^(?:if (?:it's|that card is) (?:an? )?(.+?) card, )?(you may )?(?:reveal (?:it|that card) and )?put (?:it|that card) " + dests + "$", nxt)
	var ex_m := _match("^(you may )?exile (?:it|that card)(?: face down)?$", nxt)
	if main_m != null:
		if main_m.get_string(1) != "":
			var flt: Variant = _card_filter(main_m.get_string(1))
			if flt == null:
				return 0
			params["filter"] = flt
		params["may"] = main_m.get_string(2) != ""
		params["to"] = _dest_word(main_m.get_string(3))
		params["tapped"] = main_m.get_string(4) != ""
		used = 2
	elif ex_m != null:
		params["may"] = ex_m.get_string(1) != ""
		params["to"] = "EXILE"
		used = 2
	elif nxt == "" or not reveal:
		if reveal:
			return 0
		_effects.append({"kind": "PEEK_TOP", "params": {}})
		return 1
	else:
		## (a reveal the look-chain reader knows is left to it: the caller tries that next)
		var le0 := _effects.size()
		var lt0 := _targets.size()
		var lpl := _pay_links
		var known := _look_chain(sentences, i)
		_effects.resize(le0)
		_targets.resize(lt0)
		_pay_links = lpl
		if known > 0:
			return 0
		## "Reveal the top card of your library. You gain life equal to that card's mana value." / "... If it's a creature card,
		## draw a card.": the card is revealed and remembered (REVEAL_TOP); the sentences after it are read about it.
		_effects.append({"kind": "REVEAL_TOP", "params": {}})
		_revealed_top = true
		return 1
	var third := str(sentences[i + 2]).to_lower() if i + 2 < sentences.size() else ""
	var else_m := _match("^(?:if you don't(?: put (?:it|that card|the card) (?:into your hand|onto the battlefield|into your graveyard))?,|otherwise,) (you may )?put (?:it|that card|the card) " + dests + "$", third)
	if else_m != null:
		params["else_may"] = else_m.get_string(1) != ""
		params["else_to"] = _dest_word(else_m.get_string(2))
		used = 3
	_effects.append({"kind": "TOP_CARD_DECIDE", "params": params})
	return used


func _dest_word(phrase: String) -> String:
	var p := phrase.to_lower()
	if p.begins_with("into your hand"):
		return "HAND"
	if p.begins_with("onto the battlefield"):
		return "BATTLEFIELD"
	if p.begins_with("into your graveyard"):
		return "GRAVEYARD"
	if p.contains("bottom"):
		return "BOTTOM"
	return "TOP"


## A card in a graveyard: "creature" / "instant or sorcery" / "" (any card), in "a" / "your" / "an opponent's" graveyard.
## {} when the kind of card isn't understood.
func _grave_card_query(desc: String, whose: String) -> Dictionary:
	var q := {"zone": "GRAVEYARD"}
	var d := desc.strip_edges().to_lower()
	if d != "":
		var kinds := _general_query("target " + d)
		if kinds.is_empty():
			return {}
		for k in kinds.keys():
			if k != "controller":
				q[k] = kinds[k]
	var w := whose.to_lower()
	if w == "your":
		q["controller"] = "SOURCE_CONTROLLER"
	elif w.contains("opponent"):
		q["controller"] = "OPPONENT"
	return q


## Casting headers the fixed patterns above don't have: "a player casts a blue spell", "you cast a multicolored spell",
## "an opponent casts a spell with mana value 4 or greater", "you cast an instant or sorcery spell during an opponent's turn",
## "you cast a spell that targets a creature you control", "you cast or copy an instant or sorcery spell" (magecraft: casting).
func _cast_header(h: String) -> Dictionary:
	var m := _match("^(you|a player|an opponent|another player|each opponent) (?:casts?|cast or copy|casts or copies) (?:an?|another) (.+?)(?: spell)?(?: (during an opponent's turn|during your turn|that targets (.+)|from your hand|from their hand))?$", h)
	if m == null:
		return {}
	var who := m.get_string(1).to_lower()
	var desc := m.get_string(2).to_lower().trim_suffix(" spell").trim_suffix(" spells")
	## "... a spell with mana value 5 or greater" / "... a creature spell with mana value 3 or less": the mana value part.
	var mv_part := {}
	var mvm := _match("^(.*?) ?(?:spells? )?with mana value (\\d+) or (greater|less)$", desc)
	if mvm != null:
		mv_part["mv_min" if mvm.get_string(3).to_lower() == "greater" else "mv_max"] = int(mvm.get_string(2))
		desc = mvm.get_string(1).strip_edges().trim_suffix(" spell")
	var trig := {}
	var plain_kinds := true
	for w in desc.split(" ", false):
		if COLOR_LETTERS.has(str(w)) or str(w) in ["multicolored", "monocolored", "colorless", "with", "legendary", "historic"] or str(w).begins_with("non") and COLOR_LETTERS.has(str(w).substr(3)):
			plain_kinds = false
	var cf := {}
	if desc == "spell" or desc == "":
		cf = {"on": "SPELL_CAST", "filter": {"types": []}}
	elif plain_kinds:
		cf = _cast_filter(desc)
	if not cf.is_empty() and ((cf.get("filter", {}) as Dictionary).has("types") or (cf.get("filter", {}) as Dictionary).has("query")):
		trig = cf.duplicate(true)
	else:
		var q := _general_query("target " + desc)
		if q.is_empty():
			return {}
		trig = {"on": "SPELL_CAST", "filter": {"query": q}}
	var f: Dictionary = trig["filter"]
	if not mv_part.is_empty():
		var fq: Dictionary = (f.get("query", {}) as Dictionary).duplicate()
		fq.merge(mv_part)
		f["query"] = fq
	f.erase("controller")
	if who == "you":
		f["controller"] = "SOURCE_CONTROLLER"
	elif who != "a player":
		f["controller"] = "OPPONENT"
	var tail := m.get_string(3).to_lower()
	if tail == "during an opponent's turn":
		f["when_turn"] = "OPPONENT"
	elif tail == "during your turn":
		f["when_turn"] = "YOURS"
	elif tail in ["from your hand", "from their hand"]:
		## "Whenever you cast an instant or sorcery spell from your hand" (Cryptic Pursuit)
		f["from_hand"] = true
	elif tail.begins_with("that targets"):
		## ("that targets a creature you control": the article goes)
		var tq_text := m.get_string(4).to_lower()
		for art in ["a ", "an ", "one or more "]:
			tq_text = tq_text.trim_prefix(art)
		var tq := _general_query("target " + tq_text)
		if tq.is_empty():
			return {}
		f["targets_query"] = tq
	## Magecraft-style "cast or copy": a copy of a spell put on the stack triggers it too (TriggerManager.on_spell_copied).
	if h.to_lower().contains(" or cop"):
		f["or_copy"] = true
	return trig


## "<subject> <event>" headers the fixed patterns above don't cover. The subject is ~, enchanted / equipped creature, "another X",
## "a / an X", "one or more Xs" or "~ or another X"; the event is one of EVENTS below (several separated by "or" listen to all).
const _SUBJECT_EVENTS := [
	["attacks and isn't blocked", "NOT_BLOCKED", {}],
	["attacks or blocks", "ATTACKS", {"also_on": ["BLOCKS"]}],
	["blocks or becomes blocked(?: by a creature)?", "BLOCKS", {"also_on": ["BECOMES_BLOCKED"]}],
	["becomes blocked by a creature", "BECOMES_BLOCKED", {}],
	["enters or attacks", "ENTERS_BATTLEFIELD", {"also_on": ["ATTACKS"]}],
	["enters or leaves the battlefield", "ENTERS_BATTLEFIELD", {"also_on": ["LEAVES"]}],
	["enters or is turned face up", "ENTERS_BATTLEFIELD", {"also_on": ["TURNED_FACE_UP"]}],
	["enters or dies", "ENTERS_BATTLEFIELD", {"also_on": ["DIES"]}],
	["attacks or dies", "ATTACKS", {"also_on": ["DIES"]}],
	["becomes tapped", "TAPPED", {}],
	["becomes untapped", "UNTAPPED", {}],
	["is turned face up", "TURNED_FACE_UP", {}],
	["deals combat damage", "DEALS_DAMAGE", {"combat_only": true}],
	["deals noncombat damage to an opponent", "DEALS_DAMAGE", {"to": "OPPONENT", "noncombat_only": true}],
	["deals damage to an opponent", "DEALS_DAMAGE", {"to": "OPPONENT"}],
	["deals damage to a player", "DEALS_DAMAGE", {"to": "PLAYER"}],
	["deals damage to a creature", "DEALS_DAMAGE", {"to": "CREATURE"}],
	["deals damage", "DEALS_DAMAGE", {}],
	["is dealt combat damage", "DAMAGED", {"combat_only": true}],
	["is dealt damage", "DAMAGED", {}],
	["becomes monstrous", "BECOMES_MONSTROUS", {"self_only": true}],
	["exploits a creature", "EXPLOITS", {"self_only": true}],
	["is put into a graveyard from anywhere", "PUT_INTO_GRAVEYARD", {"self_only": true}],
	["becomes blocked", "BECOMES_BLOCKED", {}],
	["blocks(?: a creature)?", "BLOCKS", {}],
	["attacks", "ATTACKS", {}],
	["dies", "DIES", {}],
	["leaves the battlefield", "LEAVES", {}],
	["enters(?: the battlefield)?", "ENTERS_BATTLEFIELD", {}],
]


func _subject_event_header(h: String) -> Dictionary:
	for ev in _SUBJECT_EVENTS:
		var m := _match("^(.+?) " + str(ev[0]) + "$", h)
		if m == null:
			continue
		var subj := m.get_string(1).to_lower()
		var trig := {"on": str(ev[1])}
		var extra: Dictionary = ev[2]
		for k in extra.keys():
			if k != "self_only":
				trig[k] = extra[k]
		if subj == "~":
			return trig
		if bool(extra.get("self_only", false)):
			return {}
		if subj in ["enchanted creature", "enchanted permanent", "enchanted land", "enchanted artifact"]:
			trig["scope"] = "ENCHANTED"
			return trig
		if subj == "equipped creature":
			trig["scope"] = "EQUIPPED"
			return trig
		var sm := _match("^(~ or another|another|an?|one or more) (.+)$", subj)
		if sm == null:
			return {}
		var q := _event_subject(sm.get_string(2), false)
		if q.is_empty():
			return {}
		trig["scope"] = "OTHER" if sm.get_string(1) == "another" else "ANY"
		trig["filter"] = q
		return trig
	return {}


## The permanents an event's subject can be: "creature an opponent controls", "nontoken artifact you control", "Goblin".
## A filter for TriggerManager (Query keys), {} when not understood.
## The "except ..." part of an enter-as-a-copy line (CR 707.9: exceptions to the copied values): {add_types, add_subtypes,
## not_legendary, add_keywords, base_pt, plus_counters}, or {} when one of the exceptions isn't understood.
func _copy_exceptions(text: String) -> Dictionary:
	var out := {"add_types": [], "add_subtypes": [], "add_keywords": []}
	for raw in RegEx.create_from_string(", and |, | and (?=it |it's |is |has |isn't )").sub(text, "|", true).split("|", false):
		var item := str(raw).strip_edges()
		if item.begins_with("it's "):
			item = "is " + item.substr(5)
		elif item.begins_with("it "):
			item = item.substr(3)
		var m := _match("^is an? (.+?) in addition to its other (?:creature )?types$", item)
		if m == null:
			## "except it's an artifact" (no "in addition": the copy keeps its types and is an artifact too, CR 707.9b)
			m = _match("^is an? (artifact|enchantment)$", item)
		if m != null:
			for w in m.get_string(1).to_lower().split(" ", false):
				if str(w) in ["artifact", "enchantment", "creature", "land"]:
					(out.add_types as Array).append(_cap(str(w)))
				else:
					(out.add_subtypes as Array).append(_cap(str(w)))
			continue
		m = _match("^is (\\d+)/(\\d+)$", item)
		if m != null:
			out["base_pt"] = [m.get_string(1), m.get_string(2)]
			continue
		if item == "isn't legendary":
			out["not_legendary"] = true
			continue
		m = _match("^has ([a-z ,]+)$", item)
		if m != null:
			for kwp in m.get_string(1).replace(", and ", ",").replace(" and ", ",").split(",", false):
				var kwn := str(kwp).strip_edges()
				var info := KeywordDb.lookup(kwn)
				if info.is_empty() or str(info.get("name", "")) != kwn or str(info.get("status", "")) != "ENFORCED":
					return {}
				(out.add_keywords as Array).append(kwn.substr(0, 1).to_upper() + kwn.substr(1))
			continue
		m = _match("^enters with (an|one|two|three|x) additional \\+1/\\+1 counters? on it$", item)
		if m != null:
			var pcw := m.get_string(1).to_lower()
			out["plus_counters"] = "X" if pcw == "x" else (1 if pcw == "an" else _num(pcw))
			continue
		return {}
	return out


func _event_subject(phrase: String, under_your_control: bool) -> Dictionary:
	## "enchanted creature" alone is what this Aura is attached to (read elsewhere), never "any enchanted creature"
	if _match("^(?:enchanted|equipped) (?:creature|permanent|land|artifact|planeswalker)$", phrase) != null:
		return {}
	var p := phrase.to_lower().replace(" your opponents control", " an opponent controls").replace(" your opponent controls", " an opponent controls")
	## "other creatures you control": everything but the source ("other" is never a creature type)
	var other := p.begins_with("other ")
	p = p.trim_prefix("other ")
	var words: Array = []
	for part in p.split(" ", false):
		var word := str(part)
		words.append(_singular_type(word).to_lower() if word.ends_with("s") and not word.ends_with("ss") and not word in ["controls"] else word)
	var q := _general_query("target " + " ".join(PackedStringArray(words)))
	if q.is_empty():
		return {}
	if under_your_control:
		q["controller"] = "SOURCE_CONTROLLER"
	if other:
		q["other"] = true
	return q


## "entering the battlefield" / "dying" / "attacking" / "being dealt damage" -> the trigger event names that event causes.
func _trigger_event_names(phrase: String) -> Array:
	match phrase.to_lower():
		"entering the battlefield", "entering":
			return ["ENTERS_BATTLEFIELD"]
		"dying":
			return ["DIES"]
		"attacking":
			return ["ATTACKS", "SELF_ATTACKS_ALONE", "ATTACKS_ALONE", "YOU_ATTACK"]
		"being dealt damage":
			return ["DAMAGED"]
	return []


## The thing an event is about in "if <a creature> dying causes ...": a permanent query ({} for any permanent), or null
## when the phrase isn't understood.
func _trigger_subject(phrase: String, under_your_control: bool) -> Variant:
	var p := phrase.to_lower().strip_edges()
	for art in ["one or more ", "an ", "a "]:
		if p.begins_with(art):
			p = p.substr(art.length())
			break
	p = p.replace(" and ", " or ")
	if p in ["permanent", "permanents"]:
		return {"controller": "SOURCE_CONTROLLER"} if under_your_control else {}
	var q := _event_subject(p, under_your_control)
	return q if not q.is_empty() else null


func _cast_filter(what: String) -> Dictionary:
	var types: Array = []
	var parts: Array = []
	for part in what.to_lower().replace(", or ", ",").replace(" or ", ",").split(",", false):
		var w := str(part).strip_edges()
		parts.append(w)
		if w in ["instant", "sorcery", "creature", "artifact", "enchantment", "noncreature"]:
			types.append(w)
	if types.size() == parts.size():
		return {"on": "SPELL_CAST", "filter": {"controller": "SOURCE_CONTROLLER", "types": types}}
	## "a Dinosaur spell" / "a blue spell" / "a historic spell" / "a multicolored spell"; among several kinds, any one of them ("a
	## noncreature or Dragon spell", "a Spirit or Arcane spell").
	var alts: Array = []
	for p in parts:
		var aq := _general_query("target " + str(p))
		if aq.is_empty():
			return {}
		alts.append(aq)
	if alts.is_empty():
		return {}
	return {"on": "SPELL_CAST", "filter": {"controller": "SOURCE_CONTROLLER", "query": alts[0] if alts.size() == 1 else {"any": alts}}}


## "Dinosaur" -> creatures of that type you control; "creature" and "land" as such.
func _noun_filter(noun: String) -> Dictionary:
	var n := noun.to_lower()
	if n == "creature" or n == "permanent":
		return {"type": "creature", "controller": "SOURCE_CONTROLLER"} if n == "creature" else {"controller": "SOURCE_CONTROLLER"}
	if n == "land":
		return {"type": "land", "controller": "SOURCE_CONTROLLER"}
	if n == "artifact":
		return {"type": "artifact", "controller": "SOURCE_CONTROLLER"}
	## "a Goblin" / "an enchantment" (constellation: any enchantment, not only enchantment creatures) / "a nontoken creature"
	var nq := _general_query("target " + n)
	if nq.is_empty():
		return UNKNOWN_QUERY.duplicate()
	nq["controller"] = "SOURCE_CONTROLLER"
	return nq


# --- Effects ------------------------------------------------------------------------------

## Whole-text effects that don't split into sentences: reveal-and-cast, exile-and-cast.
func _whole(effect_text: String) -> bool:
	var t := effect_text.strip_edges().trim_suffix(".")
	## Combustible Gearhulk: the opponent may have you draw three cards; if not, you mill three and they take the damage.
	var pm := _match("^reveal the top (a|one|two|three|four|five|six|seven|\\d+) cards? of your library\\. an opponent separates those cards into two piles\\. put one pile into your hand and the other (into your graveyard|on the bottom of your library)$", t)
	if pm != null:
		_effects.append({"kind": "PILES", "params": {"n": _num(pm.get_string(1)), "rest": "GRAVEYARD" if pm.get_string(2).ends_with("graveyard") else "BOTTOM"}})
		return true
	if _match("^choose odd or even\\. exile each creature with mana value of the chosen quality$", t) != null:
		_effects.append({"kind": "EXILE_BY_PARITY", "params": {}})
		return true
	var cw := _match("^the owner of (target permanent) shuffles it into their library, then reveals the top card of their library\\. if it's a permanent card, they put it onto the battlefield$", t)
	if cw != null:
		var cwt := _target(cw.get_string(1))
		if cwt >= 0:
			_effects.append({"kind": "CHAOS_WARP", "params": {"target": cwt}})
			return true
	## Coiling Oracle / Thrasios: "[Scry 1, then ]reveal the top card of your library. If it's a land card, put it onto the
	## battlefield[ tapped]. Otherwise, put that card into your hand / draw a card."
	var rt := _match("^(?:scry (\\d+), then )?reveal the top card of your library\\. if it's a land card, put it onto the battlefield( tapped)?\\. otherwise, (put that card into your hand|draw a card)$", t)
	if rt != null:
		if rt.get_string(1) != "":
			_effects.append({"kind": "SCRY", "params": {"n": int(rt.get_string(1))}})
		_effects.append({"kind": "REVEAL_TOP_BRANCH", "params": {"tapped": rt.get_string(2) != "", "draw": rt.get_string(3) == "draw a card"}})
		return true
	## Decimate: one target of each kind (read here, whole, because " and " would split the sentence).
	if _match("^destroy target artifact, target creature, target enchantment, and target land$", t) != null:
		var dec_slots: Array = []
		for dec_noun in ["artifact", "creature", "enchantment", "land"]:
			var dec := _target("target " + dec_noun)
			if dec < 0:
				return false
			dec_slots.append(dec)
		for dec2 in dec_slots:
			_effects.append({"kind": "DESTROY", "params": {"target": dec2}})
		return true
	## Ancient Excavation: "Draw cards equal to the number of cards in your hand, then discard a card for each card drawn this way."
	if _match("^draw cards equal to the number of cards in your hand, then discard a card for each card drawn this way$", t) != null:
		_effects.append({"kind": "DRAW_HAND_SIZE", "params": {}})
		_effects.append({"kind": "DISCARD", "params": {"n": {"expr": "DRAWN_THIS_WAY"}, "who": "CONTROLLER"}})
		return true
	if _match("^count the number of cards in your library\\. your life total becomes that number$", t) != null:
		_effects.append({"kind": "SET_LIFE", "params": {"n": {"expr": "LIBRARY"}}})
		return true
	if _match("^target opponent may have you draw three cards\\. if the player doesn't, you mill three cards, then ~ deals damage to that player equal to the total mana value of those cards$", t) != null:
		var gslot := _add_target("PLAYER", {"opponent": true})
		if gslot >= 0:
			_effects.append({"kind": "OPP_DRAW_OR_MILL", "params": {"target": gslot}})
			return true
	if _match("^reveal the top card of your library\\. if it's a creature card that shares a creature type with a creature you control, you may cast it without paying its mana cost\\. if you don't cast it, put it on the bottom of your library$", t) != null:
		_effects.append({"kind": "REVEAL_TOP_CAST_FREE", "params": {}})
		return true
	if _match("^exile the top card of each player's library, then you may cast any number of spells from among those cards without paying their mana costs$", t) != null:
		_effects.append({"kind": "EXILE_TOP_EACH_CAST_FREE", "params": {}})
		return true
	return false


## The MODAL effect's parameters for "Choose one —" (header) and its bullet texts; {} if a mode isn't understood.
func _modal_params(header: String, bullets: Array) -> Dictionary:
	var hm := _match("^choose (one or more|one or both|one|two|three)\\b(.*)$", header)
	if hm == null or bullets.size() < 2:
		return {}
	var how := hm.get_string(1).to_lower()
	var count := 2 if how == "one or both" else (bullets.size() if how == "one or more" else _num(hm.get_string(1)))
	var rest := hm.get_string(2).to_lower()
	var modes: Array = []
	for b in bullets:
		var rd := OracleIr.new()
		rd._self_it = _self_it
		rd._other_it = _other_it
		## A named mode ("Smash It — Destroy target artifact.", "Archery — ..."): the name is flavor; the effect follows the dash.
		var btext := str(b)
		var named := _match("^[A-Z][A-Za-z' ,!?-]{0,40} — (.+)$", btext)
		if named != null:
			btext = named.get_string(1)
		if not rd._read_effects(btext):
			if not lenient:
				return {}
			rd._effects = [{"kind": "NOTE_UNREAD", "params": {"text": str(b)}}]
			rd._targets = []
		modes.append({"text": str(b), "effects": rd._effects, "targets": rd._targets})
	var params := {"choose": 1 if how == "one or both" or how == "one or more" else count, "modes": modes}
	if how == "one or both" or how == "one or more":
		params["any_up_to"] = count
	if rest.contains("same mode more than once"):
		params["repeat"] = true
	if rest.contains("you control a commander"):
		params["both_if_commander"] = true
	if rest.contains("hasn't been chosen this turn"):
		params["no_repeat_turn"] = true
	return params


## A permanent's "When ~ enters, choose one —" / "{2}, {T}: Choose one —" line and its bullets as one ability.
## The trigger or cost is read from the line with a stand-in effect, then the modes replace that effect.
func _modal_permanent_line(def: CardDefinition, line: String, bullets: Array) -> Array:
	var cm := _match("^(.*?)(?:, |: )?(choose (?:one or more|one or both|one|two|three)\\b.*) —$", line)
	if cm == null:
		return []
	var lead := cm.get_string(1).strip_edges()
	if lead == "":
		return []
	var sep := ": " if line.substr(lead.length()).begins_with(": ") else ", "
	var stand_in := OracleIr.new()._read_line(def, lead + sep + "you gain 1 life")
	if stand_in.is_empty() or stand_in.size() > 2:
		return []
	_self_it = str(((stand_in[0] as Dictionary).get("trigger", {}) as Dictionary).get("scope", "SELF")) == "SELF"
	var params := _modal_params(cm.get_string(2), bullets)
	if params.is_empty():
		return []
	## "Whenever ~ attacks or blocks, choose one —": one trigger per event, each with the same modes.
	var out: Array = []
	for si in stand_in.size():
		var ab: Dictionary = stand_in[si]
		ab["effects"] = [{"kind": "MODAL", "params": params.duplicate(true)}]
		ab["targets"] = []
		out.append(ab)
	return out


## "Choose one — • ... • ..." spells: each bullet is read as a mode; the choice is made as the spell resolves.
func _read_modal(def: CardDefinition, text: String) -> Dictionary:
	var header := ""
	var bullets: Array = []
	for raw in text.split("\n"):
		var l := str(raw).strip_edges()
		if l == "":
			continue
		if l.begins_with("•"):
			bullets.append(l.substr(1).strip_edges())
		elif KeywordLines.is_keyword_line(l) or KeywordDb.line_is_handled(l):
			continue  ## "Escalate {G}" / "Gift a card" above the modes are cast options, not effects
		elif header == "" and bullets.is_empty():
			header = l
		else:
			return {}
	var params := _modal_params(header, bullets)
	if params.is_empty():
		return {}
	var costs: Array = []
	if def.mana_cost != "":
		costs.append({"kind": "MANA", "mana": def.mana_cost})
	return {
		"ability_id": "%s_spell" % _snake(def.name),
		"kind": "SPELL",
		"costs": costs,
		"targets": [],
		"effects": [{"kind": "MODAL", "params": params}],
		"text": def.oracle_text,
	}


## Reads each sentence of an ability's effect text. False if any is not understood or nothing was read.
## True when every subtype in the IR is a real one (CR 205.3), put in the spelling of a type line. A word that isn't one can never
## match, so a line that carries one would count as read and do nothing in play: such a line stays unread.
static func words_known(v: Variant) -> bool:
	if v is Array:
		for x in v:
			if not words_known(x):
				return false
		return true
	if not (v is Dictionary):
		return true
	var d: Dictionary = v
	for k in d:
		if str(k) in ["subtype", "not_subtype"]:
			var w := str(d[k])
			if w == "" or w.begins_with("$"):
				continue
			var c := SubtypeDb.canonical(w)
			if c == "":
				return false
			d[k] = c
		elif str(k) in ["subtype_any", "not_subtypes", "set_subtypes", "add_subtypes"] and d[k] is Array:
			for i in (d[k] as Array).size():
				var w2 := str(d[k][i])
				if w2.begins_with("$"):
					continue
				var c2 := SubtypeDb.canonical(w2)
				if c2 == "":
					return false
				d[k][i] = c2
		elif (d[k] is Dictionary or d[k] is Array) and not words_known(d[k]):
			return false
	return true


## The effects of a text, one sentence after another; a text whose IR names an unknown subtype is left unread with a note.
func _read_effects(effect_text: String) -> bool:
	var we0 := _effects.size()
	var wt0 := _targets.size()
	var ok := _read_effects_text(effect_text)
	if words_known(_effects.slice(we0)) and words_known(_targets.slice(wt0)):
		return ok
	_effects.resize(we0)
	_targets.resize(wt0)
	_effects.append({"kind": "NOTE_UNREAD", "params": {"text": effect_text.trim_suffix(".")}})
	return false


func _read_effects_text(effect_text: String) -> bool:
	## Restless Spire: the quoted "During your turn, ~ has first strike." would split the sentence. It is read as plain first strike
	## (the creature is animated on your own turn to attack, which is when it matters).
	effect_text = effect_text.replace(" with \"During your turn, ~ has first strike.\"", " with first strike.")
	_prev_start = _cur_start
	_cur_start = _effects.size()
	if _whole(effect_text):
		return true
	var sentences: Array = []
	for sentence in effect_text.split(". "):
		var s := str(sentence).strip_edges().trim_suffix(".").strip_edges()
		if s != "":
			sentences.append(s)
	var i := 0
	while i < sentences.size():
		if i > 0:
			_prev_start = _cur_start
			_cur_start = _effects.size()
		var s2: String = sentences[i]
		var nxt: String = sentences[i + 1] if i + 1 < sentences.size() else ""
		## Star Athlete: "Choose up to one target nonland permanent. Its controller may sacrifice it. If they don't, ~ deals 5 damage
		## to that player."
		var sa := _match("^choose up to one target (.+)$", str(s2))
		if sa != null and i + 2 < sentences.size():
			var sa2 := _match("^its controller may sacrifice it$", nxt)
			var sa3 := _match("^if they don't, ~ deals (\\d+) damage to that player$", str(sentences[i + 2]))
			if sa2 != null and sa3 != null:
				var sslot := _target("up to one target " + sa.get_string(1))
				if sslot >= 0:
					_effects.append({"kind": "UNLESS_SAC", "params": {"who": "CONTROLLER_OF_TARGET_%d" % sslot, "sac_target": sslot, "n": int(sa3.get_string(1))}})
					i += 3
					continue
		## "Target opponent reveals their hand and you choose a nonland card from it. Exile that card." (Tidehollow Sculler) / "...
		## That player discards that card." - the reveal and the choice in one sentence.
		var rvc := _match("^target (player|opponent) reveals their hand and you choose (?:a|an) (?:([a-z' ,-]+?) )?card from it$", str(s2))
		if rvc != null and _match("^(exile that card(?: until ~ leaves the battlefield)?|that player discards (?:that card|it))$", nxt) != null:
			var rcf: Variant = _card_filter(rvc.get_string(2))
			var rcs := _target("target " + rvc.get_string(1).to_lower())
			if rcf is Dictionary and rcs >= 0:
				_effects.append({"kind": "DISCARD_CHOSEN", "params": {"target": rcs, "filter": rcf, "exile": nxt.to_lower().begins_with("exile"), "until_leaves": nxt.to_lower().contains(" until ")}})
				i += 2
				continue
		## "Target opponent reveals their hand. You choose a nonland card from it. That player discards that card."
		var rv := _match("^target (player|opponent) reveals their hand$", str(s2))
		if rv != null:
			var rslot := _target("target " + rv.get_string(1).to_lower())
			if rslot >= 0:
				var cm1 := _match("^you choose (?:a|an) (?:([a-z' ,-]+?) )?card from it$", nxt)
				var third: String = sentences[i + 2] if i + 2 < sentences.size() else ""
				if cm1 != null and _match("^that player discards (?:that card|it)$", third) != null:
					var rflt: Variant = _card_filter(cm1.get_string(1))
					if rflt != null:
						_effects.append({"kind": "DISCARD_CHOSEN", "params": {"target": rslot, "filter": rflt}})
						i += 3
						continue
				## "You choose a nonland card from it. Exile that card." (Castigate's sentence pair, Intimidation Tactics) / "You
				## choose a nonland card from it and exile that card." / "You choose a card from it with mana value 4 or greater
				## and exile that card." (Appetite for Brains)
				var xflt: Variant = null
				var xused := 0
				## "... Exile that card until ~ leaves the battlefield." (Kitesail Freebooter, Brain Maggot): back to the hand then, CR 610.3
				var xuntil := false
				if cm1 != null and _match("^exile (?:that card|it)(?: until ~ leaves the battlefield)?$", third) != null:
					xflt = _card_filter(cm1.get_string(1))
					xused = 3
					xuntil = third.to_lower().contains(" until ")
				else:
					var cm2 := _match("^you choose (?:a|an) (?:([a-z' ,-]+?) )?card from it(?: with mana value (\\d+) or (greater|less))? and exile (?:that card|it)$", nxt)
					if cm2 != null:
						xflt = _card_filter(cm2.get_string(1))
						if xflt is Dictionary and cm2.get_string(2) != "":
							(xflt as Dictionary)["mv_min" if cm2.get_string(3).to_lower() == "greater" else "mv_max"] = int(cm2.get_string(2))
						xused = 2
				if xflt is Dictionary and xused > 0:
					_effects.append({"kind": "DISCARD_CHOSEN", "params": {"target": rslot, "filter": xflt, "exile": true, "until_leaves": xuntil}})
					i += xused
					continue
				_effects.append({"kind": "REVEAL_HAND", "params": {"target": rslot}})
				i += 1
				continue
		## "Look at the top N cards of your library. You may reveal a X card from among them and put it into your hand.
		## Put the rest on the bottom ...": one LOOK_TOP effect.
		var top_used := _top_card_chain(sentences, i)
		if top_used > 0:
			i += top_used
			continue
		var used := _look_chain(sentences, i)
		if used > 0:
			i += used
			continue
		## Kinship: "You may look at the top card of your library. If it shares a creature type with ~, you may reveal it. If you do,
		## <effect>." (the effect only when the top card shares a creature type and is revealed)
		if s2.to_lower() == "you may look at the top card of your library" and nxt.to_lower() == "if it shares a creature type with ~, you may reveal it" \
				and i + 2 < sentences.size() and str(sentences[i + 2]).to_lower().begins_with("if you do, "):
			var k0 := _effects.size()
			var kt0 := _targets.size()
			_pay_links += 1
			var klink := "kin_%d" % _pay_links
			_effects.append({"kind": "TOP_SHARES_TYPE", "params": {"link": klink}})
			var kb := _effects.size()
			if _clause(str(sentences[i + 2]).substr(11)):
				for kk in range(kb, _effects.size()):
					((_effects[kk] as Dictionary)["params"] as Dictionary)["if_link"] = klink
				i += 3
				continue
			_effects.resize(k0)
			_targets.resize(kt0)
		## "Mill four cards. When you do, return target creature card ..." (Yathan Roadwatcher): an action that always happens, then a
		## reflexive trigger (CR 603.12) whose target is chosen after it.
		## (the reflexive ability is the rest of the text: "When you do, put a +1/+1 counter on target creature. That creature gains
		## trample until end of turn." is one ability, CR 603.12a - tried whole first, then just its first sentence)
		var rest_all := ""
		if nxt.to_lower().begins_with("when you do, ") and i + 2 < sentences.size():
			rest_all = nxt + ". " + ". ".join(PackedStringArray(sentences.slice(i + 2)))
		if not s2.to_lower().begins_with("you may ") and nxt.to_lower().begins_with("when you do, "):
			var rx0 := _effects.size()
			var rt0 := _targets.size()
			if _clause(s2):
				var rfx := _reflexive(rest_all.substr(13)) if rest_all != "" else {}
				if not rfx.is_empty():
					_effects.append(rfx)
					i = sentences.size()
					continue
				rfx = _reflexive(nxt.substr(13))
				if not rfx.is_empty():
					_effects.append(rfx)
					i += 2
					continue
			_effects.resize(rx0)
			_targets.resize(rt0)
		## "You may X. If you do, Y." : a yes / no question, then Y only when the answer was yes.
		if s2.to_lower().begins_with("you may ") and _match("^(?:if you do|when you do), ", nxt) != null:
			if rest_all != "":
				var wx0 := _effects.size()
				var wt0 := _targets.size()
				var wpl := _pay_links
				if _may_chain_reflexive_only(s2, rest_all):
					i = sentences.size()
					continue
				_effects.resize(wx0)
				_targets.resize(wt0)
				_pay_links = wpl
			if not _may_chain(s2, nxt):
				return false
			i += 2
			continue
		if not _clause(s2):
			if diag_on:
				diag.append("S:" + s2)
			if not lenient:
				return false
			_effects.append({"kind": "NOTE_UNREAD", "params": {"text": s2}})
		i += 1
	for fx in _effects:
		if str((fx as Dictionary).get("kind", "")) != "NOTE_UNREAD":
			return true
	return false


## A lord: "Black creatures get +1/+1.", "Other Zombie creatures you control get +1/+1.", "Dragon creatures you control get
## +3/+3.", "Zombie creatures you control get +2/+1 and have deathtouch." Any group the grammar knows.
func _lord_static(line: String) -> Dictionary:
	var m := _match("^(.+?) (?:get ([+-]\\d+)/([+-]\\d+)(?: and (?:have|gain) ([a-z ,]+))?|(?:have|gain) ([a-z ,]+))$", line)
	if m == null:
		return {}
	var group := m.get_string(1).to_lower().trim_prefix("all ")
	var others := group.begins_with("other ")
	group = group.trim_prefix("other ")
	var of_chosen := group.contains(" of the chosen color")
	group = group.replace(" of the chosen color", "")
	if group.begins_with("target ") or group.contains(" and ") or group.contains("enchanted") or group.contains("equipped") or group.begins_with("~") or group.begins_with("each "):
		return {}
	var q := _event_subject(group, false)
	if q.is_empty():
		return {}
	if of_chosen:
		q["color"] = "$chosen"
	var kw_text := m.get_string(4) if m.get_string(4) != "" else m.get_string(5)
	var kws: Array = _keywords(kw_text) if kw_text != "" else []
	if kw_text != "" and kws.is_empty():
		return {}
	var spec := {"scope": "OTHERS" if others else "ALL", "query": q}
	if m.get_string(2) != "":
		spec["power"] = int(m.get_string(2))
		spec["toughness"] = int(m.get_string(3))
	if not kws.is_empty():
		spec["keywords"] = kws
	return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": spec}


## "~ costs {3} less to cast if <condition>" / "~ costs {1} less to cast for each <thing you control>" as a static ability.
func _self_discount(line: String) -> Dictionary:
	if _match("^~ costs \\{x\\} less to cast, where x is the total power of creatures you control$", line) != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "cost_reduction_self": {"total_power": true}}}
	## "~ costs {X} less to cast, where X is the greatest power / toughness among creatures you control." (The Great Henge, Ghalta
	## the Immovable)
	var gm := _match("^~ costs \\{x\\} less to cast, where x is the greatest (power|toughness) among creatures you control$", line)
	if gm != null:
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "cost_reduction_self": {"greatest": gm.get_string(1).to_lower()}}}
	var m := _match("^~ costs \\{(\\d+)\\} less to cast if (.+)$", line)
	if m != null:
		var cond := _condition(m.get_string(2))
		if cond.is_empty():
			return {}
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "cost_reduction_self": {"amount": int(m.get_string(1)), "condition": cond}}}
	m = _match("^~ costs \\{(\\d+)\\} less to cast for each (.+)$", line)
	if m != null:
		var ce: Variant = _count_expr(m.get_string(2))
		## "... for each creature in your party" (CR 700.8; RulesEngine.party_size)
		if ce is Dictionary and str((ce as Dictionary).get("expr", "")) == "PARTY":
			return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
				"static": {"scope": "SELF", "cost_reduction_self": {"amount": int(m.get_string(1)), "party": true}}}
		if ce == null or not (ce as Dictionary).has("query"):
			return {}
		return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [],
			"static": {"scope": "SELF", "cost_reduction_self": {"amount": int(m.get_string(1)), "per": (ce as Dictionary)["query"]}}}
	return {}


## A card filter written before "card(s)": "creature", "Human creature", "nonland", "" (any card). null if not understood.
func _card_filter(text: String) -> Variant:
	var t := text.strip_edges().to_lower().replace(",", "")
	if t == "":
		return {}
	var basic := false
	if t.begins_with("basic "):
		basic = true
		t = t.substr(6)
	var words: Array = []
	for part in t.split(" ", false):
		words.append(str(part))
	var q := _general_query("target " + " ".join(PackedStringArray(words)))
	if q.is_empty():
		return null
	if basic:
		q["basic_land"] = true
		q.erase("type")
	return q


## "If that creature is white or blue, ~ deals 4 damage to it instead." and its other orders: {n, query} for a check on the
## target, {n, cond} for a game condition, {} when the sentence isn't one.
func _damage_instead(s: String) -> Dictionary:
	var low := s.strip_edges().to_lower()
	const DMG := "(?:it|~) deals (\\d+) damage(?: to (?:that creature|that permanent|that player|it))? instead"
	const WHO := "(?:that creature|that permanent|that target|it)(?: is|'s)"
	var n := ""
	var quality := ""
	var cond_text := ""
	## "If that creature has a +1/+1 counter on it, ~ deals 5 damage to it instead." (Bring Low)
	var hc := RegEx.create_from_string("^if (?:that creature|that permanent|it) has an? ([a-z0-9+/-]+) counter on it, " + DMG + "$").search(low)
	if hc != null:
		return {"n": int(hc.get_string(2)), "query": {"has_counter": hc.get_string(1)}}
	var m := RegEx.create_from_string("^if " + WHO + " (.+?), " + DMG + "$").search(low)
	if m != null:
		quality = m.get_string(1)
		n = m.get_string(2)
	else:
		m = RegEx.create_from_string("^" + DMG + " if " + WHO + " (.+)$").search(low)
		if m != null:
			n = m.get_string(1)
			quality = m.get_string(2)
		else:
			m = RegEx.create_from_string("^" + DMG + " if (.+)$").search(low)
			if m != null:
				n = m.get_string(1)
				cond_text = m.get_string(2)
			else:
				m = RegEx.create_from_string("^if (.+?), " + DMG + "$").search(low)
				if m == null:
					return {}
				cond_text = m.get_string(1)
				n = m.get_string(2)
	if quality != "":
		var qq := _quality_query(quality)
		return {} if qq.is_empty() else {"n": int(n), "query": qq}
	if cond_text.contains("kicked") or cond_text.contains("gift") or cond_text.contains("as you cast"):
		return {}
	var cond: Variant = _condition(cond_text)
	if not (cond is Dictionary) or (cond as Dictionary).is_empty():
		return {}
	return {"n": int(n), "cond": cond}


## "loses all abilities and becomes a blue Frog with base power and toughness 1/1" / "becomes a Dragon with base power and
## toughness 4/4, loses all abilities, and gains flying" / "has base power and toughness 0/1" / "becomes an Avatar in addition
## to its other types and gains flying, first strike, lifelink, and hexproof" / "gets +2/+2": PUMP params, {} if a part isn't
## understood.
func _become_parts(pred: String) -> Dictionary:
	var parts: Array = []
	var cut := RegEx.create_from_string("(?i)(?:,? and |, )(?=(?:loses|becomes|has|gains|gets) )")
	var last := 0
	for mm in cut.search_all(pred):
		parts.append(pred.substr(last, mm.get_start() - last))
		last = mm.get_end()
	parts.append(pred.substr(last))
	var out := {}
	var changes_kind := false
	for part0 in parts:
		var part := str(part0).strip_edges()
		var low := part.to_lower()
		if low == "loses all abilities":
			out["lose_all"] = true
			continue
		var hb := RegEx.create_from_string("^has base power and toughness (\\d+)/(\\d+)$").search(low)
		if hb != null:
			out["base_pt"] = [int(hb.get_string(1)), int(hb.get_string(2))]
			changes_kind = true
			continue
		var addt := RegEx.create_from_string("^becomes an? ([A-Z][a-z]+(?: [A-Z][a-z]+)*) in addition to its other types$").search(part)
		if addt != null:
			out["add_subtypes"] = Array(addt.get_string(1).split(" "))
			changes_kind = true
			continue
		var bc := RegEx.create_from_string("^becomes an? ((?:(?:white|blue|black|red|green)(?: and (?:white|blue|black|red|green))? )?)([A-Z][a-z]+(?: [A-Z][a-z]+)*)(?: creature)? with base power and toughness (\\d+)/(\\d+)(?: and ([a-z ,]+))?$").search(part)
		if bc != null:
			var cols: Array = []
			for cw in bc.get_string(1).strip_edges().split(" and ", false):
				cols.append(COLOR_LETTERS[str(cw).strip_edges()])
			if not cols.is_empty():
				out["set_colors"] = cols
			out["set_subtypes"] = Array(bc.get_string(2).split(" "))
			out["base_pt"] = [int(bc.get_string(3)), int(bc.get_string(4))]
			## "becomes a Bird with base power and toughness 1/1 and flying" (Eccentric Apprentice)
			if bc.get_string(5) != "":
				var wk := _keywords(bc.get_string(5).strip_edges())
				if wk.is_empty():
					return {}
				out["keywords"] = (out.get("keywords", []) as Array) + wk
			changes_kind = true
			continue
		var gn := RegEx.create_from_string("^gains (.+)$").search(low)
		if gn != null and not gn.get_string(1).contains("\""):
			var gk := _keywords(gn.get_string(1).strip_edges())
			if gk.is_empty():
				return {}
			out["keywords"] = (out.get("keywords", []) as Array) + gk
			continue
		var gt := RegEx.create_from_string("^gets ([+-]\\d+)/([+-]\\d+)$").search(low)
		if gt != null:
			out["power"] = int(gt.get_string(1))
			out["toughness"] = int(gt.get_string(2))
			continue
		return {}
	if not changes_kind and not out.has("lose_all"):
		return {}
	return out


## "You may sacrifice another creature. When you do, ..." / "You may discard a land card. If you do, ..." / "You may exile a creature
## card from your graveyard. If you do, ..." / "... exile two cards from your graveyard": the body of the "you may" is a payment
## (PAY_OPTIONAL opt_cost), so what follows happens only if it was paid. 1 = read, 0 = such a payment that isn't understood, -1 =
## not one.
func _may_cost(s: String) -> int:
	var oc := {}
	var sm2 := _match("^sacrifice (another|a|an) ([a-z ,'-]+?)$", s)
	if sm2 != null:
		var sw := sm2.get_string(2).to_lower()
		var sq2 := {} if sw == "permanent" else _group_query(sw)
		if sq2.is_empty() and sw != "permanent":
			return 0
		oc = {"kind": "sacrifice", "query": sq2, "n": 1, "other": sm2.get_string(1).to_lower() == "another"}
	var dm2 := _match("^discard (a|an|two) (?:([a-z]+) )?cards?$", s)
	if dm2 != null:
		var dq2 := {}
		if dm2.get_string(2) != "":
			var dcf: Variant = _card_filter(dm2.get_string(2))
			if not (dcf is Dictionary):
				return 0
			dq2 = dcf
		oc = {"kind": "discard", "query": dq2, "n": _num(dm2.get_string(1))}
	var xm2 := _match("^exile (a|an|one|two|three|four|five) (?:([a-z ]+?) )?cards? from your graveyard$", s)
	if xm2 != null:
		var xq2 := {}
		if xm2.get_string(2) != "":
			var xcf: Variant = _card_filter(xm2.get_string(2))
			if not (xcf is Dictionary):
				return 0
			xq2 = xcf
		oc = {"kind": "exile_gy", "query": xq2, "n": _num(xm2.get_string(1))}
	if oc.is_empty():
		return -1
	_pay_links += 1
	_effects.append({"kind": "PAY_OPTIONAL", "params": {"cost": "", "link": "paid_%d" % _pay_links, "opt_cost": oc}})
	return 1


## "green" / "white or blue" / "white and/or blue" / "an artifact creature" / "a Spirit": what the object must be, {} if unknown.
func _quality_query(phrase: String) -> Dictionary:
	var p := phrase.strip_edges().to_lower()
	var cm := RegEx.create_from_string("^(white|blue|black|red|green)(?: (?:or|and/or) (white|blue|black|red|green))?$").search(p)
	if cm != null:
		if cm.get_string(2) == "":
			return {"color": COLOR_LETTERS[cm.get_string(1)]}
		return {"any": [{"color": COLOR_LETTERS[cm.get_string(1)]}, {"color": COLOR_LETTERS[cm.get_string(2)]}]}
	if p.begins_with("a ") or p.begins_with("an "):
		var cf: Variant = _card_filter(p.substr(p.find(" ") + 1))
		if cf is Dictionary and not (cf as Dictionary).is_empty():
			return cf
	return {}


## The sentences from `i` that make up one "look at the top N cards" effect: [look, take..., rest...]. Returns how many
## were used, 0 if sentence i isn't such a start or a following one isn't understood.
func _look_chain(sentences: Array, i: int) -> int:
	var first := str(sentences[i])
	## "Look at the top three cards of your library, then put one of them into your hand and the rest on the bottom ...": one sentence.
	var tail := ""
	var then_at := first.to_lower().find(", then put ")
	if then_at >= 0:
		tail = first.substr(then_at + 7)
		first = first.substr(0, then_at)
	## "Scry 2, then reveal the top card of your library. If it's a creature card, put it into your hand." (Llanowar Empath): the
	## scry comes first (added below once the rest is read).
	var pre_scry := 0
	var psm := _match("^scry (\\d+), then (reveal the top card of your library)$", first)
	if psm != null:
		pre_scry = int(psm.get_string(1))
		first = psm.get_string(2)
	## "Reveal the top card of your library and put that card into your hand." (Dark Confidant-style; not a draw, CR 121.1)
	var and_put := _match("^(?:you )?reveal the top card of your library and put (?:that card|it) into your hand$", first)
	if and_put != null:
		first = "reveal the top card of your library"
	var n: Variant = null
	var lm := _match("^(?:you )?(?:look at|reveal) the top (?:card|(a|one|two|three|four|five|six|seven|eight|nine|ten|\\d+|x) cards) of your library$", first)
	if lm != null:
		n = 1 if lm.get_string(1) == "" else _amt(lm.get_string(1))
	else:
		## "Look at the top X cards of your library, where X is the number of artifacts you control."
		lm = _match("^(?:you )?(?:look at|reveal) the top x cards of your library, where x is (.+)$", first)
		if lm == null:
			return 0
		n = _count_expr(lm.get_string(1).to_lower().trim_prefix("the number of "))
		if n == null:
			return 0
	var rest_of := func(r: String) -> String:
		r = r.to_lower()
		if r.contains("hand"):
			return "HAND"
		return "GRAVEYARD" if r.contains("graveyard") else ("TOP" if r.contains("top") else ("BOTTOM_RANDOM" if r.contains("random") else "BOTTOM"))
	var rest_words := "(on the bottom(?: of your library)?(?: in a random order| in any order)?|into your graveyard|on top of your library in any order|into your hand)"
	var take := {}
	if and_put != null:
		take = {"filter": {}, "count": 99, "optional": false, "to": "HAND", "all": true}
	var rest := ""
	var used := 1
	var follow: Array = []
	if tail != "":
		follow.append(tail)
	for k in range(i + 1, sentences.size()):
		follow.append(str(sentences[k]))
	var fi := 0
	while fi < follow.size():
		var s0 := str(follow[fi])
		## "Reveal the top card of your library. If it's a creature card, put it into your hand." (Llanowar Empath) and the like.
		var ifm := _match("^if it's an? ([a-z ,/-]+?) card, put it (into your hand|onto the battlefield tapped|onto the battlefield|into your graveyard)$", s0)
		if ifm != null and take.is_empty() and n is int and int(n) == 1:
			var iflt: Variant = _card_filter(ifm.get_string(1))
			if iflt == null:
				return 0
			var dest := ifm.get_string(2).to_lower()
			take = {"filter": iflt, "count": 1, "optional": false, "all": true,
				"to": "BATTLEFIELD" if dest.contains("battlefield") else ("GRAVEYARD" if dest.contains("graveyard") else "HAND")}
			if dest.ends_with("tapped"):
				take["tapped"] = true
			used += 1
			fi += 1
			continue
		## "Otherwise, put it into your graveyard." / "... on the bottom of your library." / "... into your hand."
		var om := _match("^otherwise, put (?:it|that card) (into your graveyard|on the bottom of your library|into your hand)$", s0)
		if om != null and not take.is_empty():
			rest = "HAND" if om.get_string(1).contains("hand") else rest_of.call(om.get_string(1))
			used += 1
			fi += 1
			break
		if and_put != null:
			break
		var s := str(follow[fi])
		var counted := fi > 0 or tail == ""
		## "... a creature card with power 2 or less from among them ...": the "with" part belongs to the filter.
		var with_part := "((?: with (?:power|toughness|mana value) \\d+(?: or (?:less|greater))?)?)"
		var m := _match("^you may reveal (?:(a|an|up to one|up to two|up to three|one|any number of) )?([a-z' ,-]+?) cards?" + with_part + " from among them and put (?:it|that card|them|those cards|the revealed cards?) into your hand$", s)
		var to := "HAND"
		if m == null:
			m = _match("^you may put (a|an|up to one|up to two|up to three|any number of) ([a-z' ,-]+?) cards?" + with_part + " from among them (into your hand|onto the battlefield tapped|onto the battlefield)$", s)
			if m != null:
				to = "BATTLEFIELD" if m.get_string(4).contains("battlefield") else "HAND"
				if m.get_string(4).ends_with("tapped"):
					take["tapped"] = true
		if m != null and take.get("filter") == null:
			var flt: Variant = _card_filter(m.get_string(2) + m.get_string(3))
			if flt == null:
				return 0
			take["filter"] = flt
			take["count"] = _look_count(m.get_string(1))
			take["optional"] = true
			take["to"] = to
			used += 1 if counted else 0
			fi += 1
			continue
		## "Put up to two instant and/or sorcery cards from among them into your hand and the rest into your graveyard."
		## "Put up to two creature cards with mana value 3 or less from among them onto the battlefield." (Collected Company)
		m = _match("^put (up to one|up to two|up to three|any number of) ([a-z' ,/-]+?) cards?" + with_part + " from among them (into your hand|onto the battlefield tapped|onto the battlefield)(?: and the rest " + rest_words + ")?$", s)
		if m != null and take.get("filter") == null:
			var flt2: Variant = _card_filter(m.get_string(2).replace(" and/or ", " or ") + m.get_string(3))
			if flt2 == null:
				return 0
			take = {"filter": flt2, "count": _look_count(m.get_string(1)), "optional": true,
				"to": "BATTLEFIELD" if m.get_string(4).contains("battlefield") else "HAND"}
			if m.get_string(4).ends_with("tapped"):
				take["tapped"] = true
			used += 1 if counted else 0
			fi += 1
			if m.get_string(5) != "":
				rest = rest_of.call(m.get_string(5))
				break
			continue
		## "You may put one of those cards back on top of your library." (Sage of Days)
		m = _match("^you may put (one|a|up to one) of (?:them|those cards) back on top of your library$", s)
		if m != null and take.get("filter") == null:
			take = {"filter": {}, "count": 1, "optional": true, "to": "TOP"}
			used += 1 if counted else 0
			fi += 1
			continue
		## "Put all Merfolk cards revealed this way into your hand and the rest on the bottom of your library in any order."
		m = _match("^put all ([a-z' ,/-]+?) cards revealed this way into your hand(?: and the rest " + rest_words + ")?$", s)
		if m != null and take.get("filter") == null:
			var flt3: Variant = _card_filter(m.get_string(1).replace(" and/or ", " or "))
			if flt3 == null:
				return 0
			take = {"filter": flt3, "count": 99, "optional": false, "to": "HAND", "all": true}
			used += 1 if counted else 0
			fi += 1
			if m.get_string(2) != "":
				rest = rest_of.call(m.get_string(2))
				break
			continue
		## "Put one of them into your hand and the rest on the bottom ..." / "Put one into your hand and the other into your graveyard."
		m = _match("^put (one|a|two)(?: of (?:them|those cards))? into your (hand|graveyard) and the (?:rest|other) " + rest_words + "$", s)
		if m != null and take.get("filter") == null:
			take = {"filter": {}, "count": _num(m.get_string(1)), "optional": false, "to": m.get_string(2).to_upper()}
			rest = rest_of.call(m.get_string(3))
			used += 1 if counted else 0
			fi += 1
			break
		## "Put one of them into your hand." / "Put one of them into your graveyard." (Jace, the Living Guildpact: the other stays on top)
		m = _match("^put (one|a|two)(?: of (?:them|those cards))? into your (hand|graveyard)$", s)
		if m != null and take.get("filter") == null:
			take = {"filter": {}, "count": _num(m.get_string(1)), "optional": false, "to": m.get_string(2).to_upper()}
			used += 1 if counted else 0
			fi += 1
			continue
		m = _match("^put the rest (?:of the cards )?" + rest_words + "$", s)
		if m != null:
			rest = rest_of.call(m.get_string(1))
			used += 1 if counted else 0
			fi += 1
			break
		break
	if take.is_empty() and rest == "":
		return 0
	## A one-sentence chain must use its whole ", then put ..." half.
	if tail != "" and fi == 0:
		return 0
	var params := {"n": n}
	if not take.is_empty():
		params["take"] = take
	if rest != "":
		params["rest"] = rest
	if pre_scry > 0:
		_effects.append({"kind": "SCRY", "params": {"n": pre_scry}})
	_effects.append({"kind": "LOOK_TOP", "params": params})
	## "You lose life equal to its mana value." / "Each opponent loses life equal to its mana value." (Dark Tutelage, Sorin)
	if fi < follow.size():
		var lm2 := _match("^(you lose|each opponent loses) life equal to (?:its|that card's) mana value$", str(follow[fi]))
		if lm2 != null:
			_effects.append({"kind": "LOSE_LIFE", "params": {"n": {"expr": "LOOK_TAKEN_MV"},
				"who": "CONTROLLER" if lm2.get_string(1).to_lower() == "you lose" else "EACH_OPPONENT"}})
			used += 1
			fi += 1
	## "If you didn't put a card into your hand this way, put a +1/+1 counter on ~.": only when nothing was taken.
	if fi < follow.size():
		var none_m := _match("^if you didn't put a card into your hand this way, (.+)$", str(follow[fi]))
		if none_m != null:
			var e0 := _effects.size()
			var t0 := _targets.size()
			if _clause(none_m.get_string(1)):
				for k2 in range(e0, _effects.size()):
					((_effects[k2] as Dictionary)["params"] as Dictionary)["if_look_none"] = true
				used += 1
			else:
				_effects.resize(e0)
				_targets.resize(t0)
	return used


func _look_count(word: String) -> int:
	match word.to_lower():
		"up to two":
			return 2
		"up to three":
			return 3
		"any number of":
			return 99
	return 1


## _may_chain where the payoff is a "When you do, ..." reflexive ability of several sentences: read only as that reflexive ability.
func _may_chain_reflexive_only(may_sentence: String, payoff_text: String) -> bool:
	return _may_chain(may_sentence, payoff_text, true)


## "You may sacrifice a creature. If you do, draw a card.": MAY (asks), the action and the payoff both gated on the answer.
func _may_chain(may_sentence: String, payoff_sentence: String, reflexive_only: bool = false) -> bool:
	var e0 := _effects.size()
	var t0 := _targets.size()
	_pay_links += 1
	var link := "may_%d" % _pay_links
	_effects.append({"kind": "MAY", "params": {"link": link, "prompt": may_sentence.substr(0, 1).to_upper() + may_sentence.substr(1) + "?"}})
	var a0 := _effects.size()
	_may_body = true
	var body_ok := _clause(may_sentence.substr(8))
	_may_body = false
	if not body_ok:
		_effects.resize(e0)
		_targets.resize(t0)
		return false
	## "You may pay {2}. When you do, ...": the payment is its own question (PAY_OPTIONAL asks "Pay {2}?"), so there is no separate "may"
	## step, and what follows happens only if the payment was actually made.
	var pay_link := ""
	if a0 < _effects.size() and str((_effects[a0] as Dictionary).get("kind", "")) == "PAY_OPTIONAL":
		pay_link = str(((_effects[a0] as Dictionary)["params"] as Dictionary).get("link", ""))
	var b0 := _effects.size()
	var body := _match("^(?:if you do|when you do), (.+)$", payoff_sentence).get_string(1)
	## "You may sacrifice another creature. When you do, ~ deals damage equal to that creature's power to any target.": that creature
	## is the one sacrificed (SACRIFICED_POWER, kept by PAY_OPTIONAL opt_cost).
	if pay_link != "":
		var poc: Variant = ((_effects[a0] as Dictionary)["params"] as Dictionary).get("opt_cost")
		if poc is Dictionary and str((poc as Dictionary).get("kind", "")) == "sacrifice":
			body = body.replace("that creature's power", "the sacrificed creature's power").replace("that creature's toughness", "the sacrificed creature's toughness")
	## "When you do, ..." is a reflexive triggered ability (CR 603.12): its own ability, put on the stack after this one, with
	## its targets chosen then. Only if the player did it.
	if payoff_sentence.to_lower().begins_with("when you do, "):
		var refl := _reflexive(body)
		if not refl.is_empty():
			var gate := pay_link if pay_link != "" else link
			(refl["params"] as Dictionary)["if_link"] = gate
			if pay_link != "":
				_effects.remove_at(e0)
			else:
				for k0 in range(a0, _effects.size()):
					((_effects[k0] as Dictionary)["params"] as Dictionary)["if_link"] = link
			_effects.append(refl)
			return true
	if reflexive_only or not _clause(body):
		_effects.resize(e0)
		_targets.resize(t0)
		return false
	if pay_link != "":
		_effects.remove_at(e0)
		for k in range(e0 + 1 + (b0 - a0) - 1, _effects.size()):
			((_effects[k] as Dictionary)["params"] as Dictionary)["if_link"] = pay_link
		return true
	for k in range(a0, _effects.size()):
		((_effects[k] as Dictionary)["params"] as Dictionary)["if_link"] = link
	return true


## "When you do, <effect>" (CR 603.12): the effect read as a triggered ability of its own (its own targets), as a REFLEXIVE effect
## that puts it on the stack. {} when it can't be read.
func _reflexive(body: String) -> Dictionary:
	var rd := OracleIr.new()
	rd._self_it = _self_it
	rd._other_it = _other_it
	rd._died_other = _died_other
	rd._damaged_player = _damaged_player
	rd._combat_trigger = _combat_trigger
	if not rd._read_effects(body) or rd._effects.is_empty():
		return {}
	var abd := {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": rd._targets, "effects": rd._effects,
		"restrictions": [], "text": "When you do, " + body}
	var loader := IrLoader.new()
	loader.from_dict({"abilities": [abd]})
	if not loader.errors.is_empty():
		return {}
	return {"kind": "REFLEXIVE", "params": {"ability": abd}}


## "If you control a Dragon, draw a card" / "Draw a card if it's your turn": the effect with a condition gate.
## 1 = read, 0 = the condition was understood but the effect wasn't, -1 = no condition here.
func _gated_clause(s: String) -> int:
	var cond := {}
	var body := ""
	var lead := _match("^if (.+?), (.+)$", s)
	if lead != null:
		cond = _condition(lead.get_string(1))
		body = lead.get_string(2)
	if cond.is_empty():
		var low := s.to_lower()
		var at := low.rfind(" if ")
		while at > 0 and cond.is_empty():
			cond = _condition(s.substr(at + 4))
			if not cond.is_empty():
				body = s.substr(0, at)
			else:
				at = low.rfind(" if ", at - 1)
	if cond.is_empty():
		return -1
	var e0 := _effects.size()
	var t0 := _targets.size()
	if _clause(body):
		_gate_effects(e0, cond)
		return 1
	_effects.resize(e0)
	_targets.resize(t0)
	return 0


## Plain effects that ask no question of their own: "you may <one of these>" puts a MAY question in front of them.
const PLAIN_MAY_EFFECTS := ["DRAW", "GAIN_LIFE", "LOSE_LIFE", "CREATE_TOKEN", "PUT_COUNTER", "MILL", "UNTAP", "TAP", "PUMP", "DEAL_DAMAGE",
	"DESTROY", "RETURN_HAND", "EXILE", "SCRY", "SURVEIL", "SEARCH_LIBRARY", "MOVE_ZONE", "ATTACH", "RETURN_DIED", "COPY_SPELL_N", "EXILE_DIED", "FIGHT", "REMOVE_FROM_COMBAT", "SEARCH_LIB_GY_NAMED"]


## One sentence, or two joined by ", then " / " and ". Anything half-read is rolled back. "You may <effect>": the player is asked
## (a MAY in front of the effects, see _wrap_may) instead of the effect simply happening.
func _clause(s: String) -> bool:
	## "Add four mana in any combination of colors. Spend this mana only to cast Dragon spells." (CR 106.6) on a spell, trigger or
	## loyalty ability: the mana just added goes into the pool marked with what it may pay for (ManaPool.restricted).
	var spm := _match("^spend this mana only to (.+)$", s)
	if spm != null:
		var sspec := _spend_only(spm.get_string(1))
		if sspec.is_empty() or _effects.is_empty() or str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) != "ADD_MANA":
			return false
		var last_p: Dictionary = (_effects[_effects.size() - 1] as Dictionary).get("params", {})
		if bool(last_p.get("keep_turn", false)):
			return false
		last_p["spend_only"] = sspec
		return true
	if s.to_lower().begins_with("you may "):
		var e0 := _effects.size()
		if _clause_body(s.substr(8)):
			_wrap_may(e0, s.substr(8))
			return true
		return false
	return _clause_body(s)


## CR 603.5 / 608.2d: "you may" leaves the choice to the player. The effects read from `text` (from index e0) get a MAY question in
## front, asked of people only (`people_only`: the bot takes it, as it always has); they happen only on a yes. A leading "unless
## that player pays" payment (Rhystic Study) stays first, and the question is asked only when they didn't pay. Effects that ask
## their own question (search, put from hand, pay ...) or are already chained are left as they are.
func _wrap_may(e0: int, text: String) -> void:
	var first := e0
	var gate := ""
	if first < _effects.size():
		var lead: Dictionary = _effects[first]
		if str(lead.get("kind", "")) == "PAY_OPTIONAL" and (lead.get("params", {}) as Dictionary).has("who"):
			gate = str((lead["params"] as Dictionary).get("link", ""))
			first += 1
	if first >= _effects.size():
		return
	for k in range(first, _effects.size()):
		var fx: Dictionary = _effects[k]
		var p: Dictionary = fx.get("params", {})
		if not (str(fx.get("kind", "")) in PLAIN_MAY_EFFECTS) or p.has("if_link"):
			return
		if gate != "" and str(p.get("if_not_link", "")) != gate:
			return
	_pay_links += 1
	var link := "may_%d" % _pay_links
	var mp := {"link": link, "prompt": text.substr(0, 1).to_upper() + text.substr(1) + "?", "people_only": true}
	if gate != "":
		mp["if_not_link"] = gate
	_effects.insert(first, {"kind": "MAY", "params": mp})
	for k2 in range(first + 1, _effects.size()):
		((_effects[k2] as Dictionary)["params"] as Dictionary)["if_link"] = link


func _clause_body(s: String) -> bool:
	if _self_it and s.to_lower().begins_with("it ") and not _it_is_other():
		s = "~ " + s.substr(3)
	## "exile it" / "sacrifice it" on a trigger of the permanent itself means ~ (Mazemind Tome).
	if _self_it and s.to_lower() in ["exile it", "sacrifice it", "destroy it"]:
		s = s.substr(0, s.length() - 2) + "~"
	## Characters written with pronouns (Zuko: "put a +1/+1 counter on him"; "he gains flying"): ~ itself on its own trigger.
	if _self_it and _targets.is_empty():
		var sl := s.to_lower()
		if sl.ends_with(" on him") or sl.ends_with(" on her"):
			s = s.substr(0, s.length() - 3) + "~"
		elif sl.begins_with("he ") or sl.begins_with("she "):
			s = "~ " + s.substr(s.find(" ") + 1)
	if _try(s):
		return true
	## A condition the specific readers don't know about ("... if you control three or more artifacts").
	var gated := _gated_clause(s)
	if gated >= 0:
		return gated == 1
	## "Target opponent loses X life and you gain X life, where X is the number of +1/+1 counters on it.": the "where X is" belongs
	## to both halves (split first, it would only reach the second, and the first would use the X paid).
	var body := s
	var where_tail := ""
	var wsm := _match("^(.+)(, where x is .+)$", s)
	if wsm != null:
		body = wsm.get_string(1)
		where_tail = wsm.get_string(2)
	for sep in [", then ", " and "]:
		var i := body.to_lower().find(sep)
		if i < 0:
			continue
		var t0 := _targets.size()
		var e0 := _effects.size()
		var left := body.substr(0, i)
		var right := body.substr(i + sep.length())
		if where_tail != "":
			if _mentions_x(left):
				left += where_tail
			if _mentions_x(right):
				right += where_tail
		if _try(left) and _try(right):
			return true
		_targets.resize(t0)
		_effects.resize(e0)
	return false


## Whether a clause uses the amount X ("loses X life", "+X/+0", "an X/X token", "X target creatures").
static func _mentions_x(clause: String) -> bool:
	var c := " " + clause.to_lower() + " "
	return c.contains(" x ") or c.contains("+x") or c.contains("-x") or c.contains(" x/")


## "Destroy all other creatures": when this spell just made tokens, those are spared.
func _destroy_other_creatures() -> void:
	var spared := false
	for fxd in _effects:
		if str((fxd as Dictionary).get("kind", "")) == "CREATE_TOKEN":
			spared = true
	var dq := {"type": "creature"}
	if spared:
		dq["except_created"] = true
	else:
		dq["other"] = true
	_effects.append({"kind": "DESTROY_ALL", "params": {"query": dq}})


func _try(s: String) -> bool:
	var t0 := _targets.size()
	var e0 := _effects.size()
	s = s.replace("−", "-")
	if _may_body:
		var mc := _may_cost(s)
		if mc >= 0:
			return mc == 1
	## "you create a tapped 2/2 Zombie" (after "... and"): the same as "create ...".
	if s.to_lower().begins_with("you create "):
		s = s.substr(4)
	if s.to_lower().begins_with("then "):
		s = s.substr(5)
		if s.to_lower().begins_with("you may "):
			s = s.substr(8)
	## "you may have ~ deal 1 damage to that player" (the "may" is dropped before this): "have ~ deal" is "~ deals".
	if s.to_lower().begins_with("have ~ deal "):
		s = "~ deals " + s.substr(12)
	var hp := _match("^have (that player|target opponent|target player) (lose|discard|mill) (.+)$", s)
	if hp != null:
		s = "%s %ss %s" % [hp.get_string(1).to_lower(), hp.get_string(2).to_lower(), hp.get_string(3)]
	## "Creatures your opponents control get -1/-0 until your next turn." / "Until your next turn, up to one target creature gets
	## -3/-0.": read as the until-end-of-turn form, then made to last until your next turn (CR 611.2b). Only power / toughness and
	## keyword changes (PUMP) have that duration so far; anything else stays unread.
	var unt := s
	if unt.to_lower().begins_with("until your next turn, "):
		unt = unt.substr(22) + " until your next turn"
	if unt.to_lower().ends_with(" until your next turn"):
		var ue0 := _effects.size()
		var ut0 := _targets.size()
		if _try(unt.substr(0, unt.length() - 21) + " until end of turn"):
			var all_pump := ue0 < _effects.size()
			for uk in range(ue0, _effects.size()):
				var ufx: Dictionary = _effects[uk]
				if str(ufx.get("kind", "")) != "PUMP" or str((ufx.get("params", {}) as Dictionary).get("duration", "")) != "END_OF_TURN":
					all_pump = false
			if all_pump:
				for uk2 in range(ue0, _effects.size()):
					((_effects[uk2] as Dictionary)["params"] as Dictionary)["duration"] = "UNTIL_YOUR_NEXT_TURN"
				return true
		## (not a pump: the readers that know "until your next turn" themselves get the sentence as written)
		_effects.resize(ue0)
		_targets.resize(ut0)
	## After "Reveal the top card of your library." (REVEAL_TOP): "If it's a creature card, draw a card." (gate if_revealed), "Put it
	## into your hand.", "You gain life equal to that card's mana value." / "..., where X is that card's mana value."
	if _revealed_top:
		var rvg := _match("^if (?:it's|that card is) (?:an? )?(.+?) card, (.+)$", s)
		if rvg == null:
			rvg = _match("^if (?:an? )?(.+?) card is revealed this way, (.+)$", s)
		if rvg != null:
			var rflt: Variant = _card_filter(rvg.get_string(1))
			var rg0 := _effects.size()
			var rgt0 := _targets.size()
			if rflt is Dictionary and _clause(rvg.get_string(2)):
				for rk in range(rg0, _effects.size()):
					((_effects[rk] as Dictionary)["params"] as Dictionary)["if_revealed"] = rflt
				return true
			_effects.resize(rg0)
			_targets.resize(rgt0)
			return false
		var rvm := _match("^put (?:it|that card|the revealed card) (into your hand|onto the battlefield( tapped)?|into your graveyard|on the bottom of your library)$", s)
		if rvm != null:
			_effects.append({"kind": "MOVE_REVEALED", "params": {"to": _dest_word(rvm.get_string(1)), "tapped": rvm.get_string(2) != ""}})
			return true
		var rv_what := {"mana value": "REVEALED_MV", "power": "REVEALED_POWER", "toughness": "REVEALED_TOUGHNESS"}
		var rvx := _match("^(.+), where x is (?:that card's|its|the revealed card's) (mana value|power|toughness)$", s)
		var rv_head := ""
		if rvx != null:
			rv_head = rvx.get_string(1)
		else:
			rvx = _match("^(.+?) equal to (?:that card's|its|the revealed card's) (mana value|power|toughness)(.*)$", s)
			## (two amounts in one sentence - "draw cards equal to its power and gain life equal to its toughness" - are read half
			## by half by the " and " splitter, each with its own X)
			if rvx != null and (rvx.get_string(3).contains(" equal to ") or rvx.get_string(1).contains(" equal to ")):
				rvx = null
			if rvx != null:
				var h := rvx.get_string(1)
				rv_head = h.replace("gain life", "gain x life").replace("gains life", "gains x life").replace("lose life", "lose x life") \
					.replace("loses life", "loses x life").replace("deals damage", "deals x damage").replace("draw cards", "draw x cards") + rvx.get_string(3)
				if rv_head == h + rvx.get_string(3):
					rv_head = ""
		if rv_head != "":
			var saved_x: Variant = _x_override
			_x_override = {"expr": rv_what[rvx.get_string(2).to_lower()]}
			var rv_ok := _try(rv_head)
			_x_override = saved_x
			if rv_ok:
				return true
	## "Target creature gets +2/+0 until end of turn and can't be blocked this turn." / "... gains haste until end of turn and can't
	## be blocked this turn": the pump, with the evasion (or "can't block") added to it.
	var cbm := _match("^(.+ until end of turn) and (can't be blocked|can't block) this turn$", s)
	if cbm != null:
		var ce0 := _effects.size()
		var ct0 := _targets.size()
		if _try(cbm.get_string(1)):
			var pumps := ce0 < _effects.size()
			for ck in range(ce0, _effects.size()):
				var cfx: Dictionary = _effects[ck]
				if str(cfx.get("kind", "")) != "PUMP" or str((cfx.get("params", {}) as Dictionary).get("duration", "")) != "END_OF_TURN":
					pumps = false
			if pumps:
				var extra_kw := "Unblockable" if cbm.get_string(2).to_lower() == "can't be blocked" else "Can't block"
				for ck2 in range(ce0, _effects.size()):
					var cp: Dictionary = (_effects[ck2] as Dictionary)["params"]
					var ckw: Array = cp.get("keywords", [])
					ckw.append(extra_kw)
					cp["keywords"] = ckw
				return true
		_effects.resize(ce0)
		_targets.resize(ct0)
	## "When ~ enters, create a 1/1 white Soldier creature token, then attach ~ to it." (Ancestral Blade, the living-weapon-like
	## Equipment): the token sentence, then ATTACH to the token just made.
	var cat := _match("^(.*create an? .+? tokens?(?: with [^,]+)?),? then attach ~ to it$", s)
	if cat != null:
		var ca0 := _effects.size()
		var cat0 := _targets.size()
		if _try(cat.get_string(1)) and _effects.size() > ca0 and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) == "CREATE_TOKEN":
			_effects.append({"kind": "ATTACH", "params": {"created": true}})
			return true
		_effects.resize(ca0)
		_targets.resize(cat0)
	if s.to_lower() in ["attach ~ to it", "attach it to that token", "attach ~ to that token"]:
		for cfx in _effects:
			if str((cfx as Dictionary).get("kind", "")) == "CREATE_TOKEN":
				_effects.append({"kind": "ATTACH", "params": {"created": true}})
				return true
	## "Create two 1/1 red Human creature tokens that are tapped and attacking." (Hanweir Garrison) / "... a 1/1 ... token that's
	## tapped and attacking": read as the token sentence, then marked `attacking` (CREATE_TOKEN puts them into combat).
	## (Brimaz: "... token with vigilance that's attacking" - attacking, untapped)
	var tam := _match("^(.*create .+? tokens?(?: with [a-z ,]+)?)(?: that are| that's) (tapped and )?attacking$", s)
	if tam != null:
		var te0 := _effects.size()
		var tt0 := _targets.size()
		if _try(tam.get_string(1)):
			var toks := 0
			for tk in range(te0, _effects.size()):
				if str((_effects[tk] as Dictionary).get("kind", "")) == "CREATE_TOKEN":
					((_effects[tk] as Dictionary)["params"] as Dictionary)["attacking"] = true
					if tam.get_string(2) != "":
						((_effects[tk] as Dictionary)["params"] as Dictionary)["tapped"] = true
					toks += 1
			if toks > 0:
				return true
		_effects.resize(te0)
		_targets.resize(tt0)
	## After a token is made: "That token gains haste until end of turn and attacks this combat if able." (Legion Warboss) / "That
	## token attacks this combat if able." / "They gain first strike until end of turn." / "That token gains haste." (for good)
	var made_tok := false
	for mfx in _effects:
		if str((mfx as Dictionary).get("kind", "")) == "CREATE_TOKEN":
			made_tok = true
	if made_tok:
		var tg := _match("^(?:that token|those tokens|they) gains? ([a-z ,]+?)( until end of turn)?( and attacks? this combat if able)?$", s)
		var ta := _match("^(?:that token|those tokens|they) attacks? this combat if able$", s)
		if ta != null:
			_effects.append({"kind": "PUMP", "params": {"created": true, "keywords": ["Must attack"], "duration": "END_OF_TURN"}})
			return true
		if tg != null:
			var tkws := _keywords(tg.get_string(1))
			if not tkws.is_empty():
				_effects.append({"kind": "PUMP", "params": {"created": true, "keywords": tkws, "duration": "END_OF_TURN" if tg.get_string(2) != "" else "PERMANENT"}})
				if tg.get_string(3) != "":
					_effects.append({"kind": "PUMP", "params": {"created": true, "keywords": ["Must attack"], "duration": "END_OF_TURN"}})
				return true
	## 'Until end of turn, target creature gains "When this creature dies, return it to the battlefield tapped under its owner's
	## control."' / '... gets +1/+0 and gains deathtouch and "..."' (PUMP grant_text: the quoted ability for this turn)
	var gs := s
	if gs.to_lower().begins_with("until end of turn, "):
		gs = gs.substr(19) + " until end of turn"
	var gq := _match("^((?:another |up to one )?target [a-z ,'-]+?) (?:gets ([+-]\\d+)/([+-]\\d+) and )?gains (?:([a-z ,]+?) and )?\"(.+?)\\.?\" until end of turn$", gs)
	if gq != null:
		var qtext := gq.get_string(5).strip_edges().trim_suffix(".")
		if quote_reads(qtext):
			var gkws: Array = []
			## ("gains trample, wither, and "...": the list's last comma)
			if gq.get_string(4) != "":
				gkws = _keywords(gq.get_string(4).strip_edges().trim_suffix(","))
				if gkws.is_empty():
					return false
			var gslot := _target(gq.get_string(1))
			if gslot < 0:
				return false
			var gpp := {"target": gslot, "keywords": gkws, "grant_text": qtext, "duration": "END_OF_TURN"}
			if gq.get_string(2) != "":
				gpp["power"] = int(gq.get_string(2))
				gpp["toughness"] = int(gq.get_string(3))
			_effects.append({"kind": "PUMP", "params": gpp})
			return true
	## "Put a +1/+1 counter on each other creature you control. Those creatures gain trample until end of turn." (Spider-Man, Miles
	## Morales): the group the effect just before was about.
	var tcg := _match("^(?:those creatures|they) gain ([a-z ,]+) until end of turn$", s)
	if tcg != null and not _effects.is_empty():
		var lastg: Dictionary = (_effects[_effects.size() - 1] as Dictionary).get("params", {})
		var gk := _keywords(tcg.get_string(1))
		if lastg.get("each") is Dictionary and not gk.is_empty():
			_effects.append({"kind": "PUMP", "params": {"each": (lastg["each"] as Dictionary).duplicate(true), "keywords": gk, "duration": "END_OF_TURN"}})
			return true
	## "Each creature you control with a counter on it gains flying until end of turn." (Baxter): the group, singular wording.
	var ecg := _match("^each ((?:other )?creature (?:you control|your opponents control)(?: [a-z0-9+/ -]+)?) gains ([a-z ,]+) until end of turn$", s)
	if ecg != null:
		var eq := _event_subject(ecg.get_string(1).to_lower(), false)
		var ek := _keywords(ecg.get_string(2))
		if not eq.is_empty() and not ek.is_empty():
			_effects.append({"kind": "PUMP", "params": {"each": eq, "keywords": ek, "duration": "END_OF_TURN"}})
			return true
	## "~ deals 1 damage to target creature. It can't block this turn." / "Those creatures can't block this turn." (after targets):
	## the targets chosen just before.
	var tcb := _match("^(that creature|it|those creatures) can't (be blocked|block) this turn$", s)
	if tcb != null and not _targets.is_empty() and not _self_it:
		var tkw := "Unblockable" if tcb.get_string(2).to_lower() == "be blocked" else "Can't block"
		var many := tcb.get_string(1).to_lower() == "those creatures"
		var added := 0
		for ts in (range(_targets.size()) if many else [_targets.size() - 1]):
			if str((_targets[ts] as Dictionary).get("kind", "")) != "PERMANENT":
				continue
			_effects.append({"kind": "PUMP", "params": {"target": ts, "keywords": [tkw], "duration": "END_OF_TURN"}})
			added += 1
		if added > 0:
			return true
	## "Until end of turn, creatures you control gain trample": the duration moves to the end, where the readers look for it.
	if s.to_lower().begins_with("until end of turn, "):
		s = s.substr(19) + " until end of turn"
	## "Target creature loses all abilities and becomes a blue Frog with base power and toughness 1/1 until end of turn." /
	## "... becomes a blue Dragon Illusion with base power and toughness 4/4, loses all abilities, and gains flying" / "... has
	## base power and toughness 4/4 and gains flying and hexproof" / "... becomes an Avatar in addition to its other types and
	## gains flying": one PUMP that changes what the creature is for the turn.
	var bcm := _match("^((?:up to one |another )?target [a-z ,'-]+?) ((?:loses all abilities|becomes an? |has base power and toughness ).+) until end of turn$", s)
	if bcm != null:
		var bcp := _become_parts(bcm.get_string(2))
		if not bcp.is_empty():
			var bt0 := _targets.size()
			var bslot := _target(bcm.get_string(1).to_lower())
			if bslot >= 0:
				bcp["target"] = bslot
				bcp["duration"] = "END_OF_TURN"
				_effects.append({"kind": "PUMP", "params": bcp})
				return true
			_targets.resize(bt0)
	## "~ deals 3 damage to target creature and 2 damage to target player": the second half has no subject.
	if _match("^\\d+ damage to ", s) != null:
		s = "~ deals " + s
	## "draw a card and gain 1 life": the second half has no subject.
	for verb in ["gain ", "lose ", "draw ", "discard ", "sacrifice ", "mill "]:
		if s.to_lower().begins_with(verb) and not s.to_lower().begins_with("gain control") and not s.to_lower().contains(" at the beginning of "):
			s = "you " + s
			break
	if _self_it and s.to_lower().begins_with("it ") and not _it_is_other():
		s = "~ " + s.substr(3)
	## Amounts written as "..., where X is the number of ...", "equal to the number of ..." or "for each ...": the sentence
	## is read with X standing for that count.
	var rw := _rewrite_amount(s)
	if not rw.is_empty():
		_x_override = rw[1]
		var ok := _sentence(str(rw[0])) or _more_sentence(str(rw[0]))
		_x_override = null
		if ok:
			return true
		_targets.resize(t0)
		_effects.resize(e0)
		return false
	if _sentence(s):
		return true
	_targets.resize(t0)
	_effects.resize(e0)
	if _more_sentence(s):
		return true
	_targets.resize(t0)
	_effects.resize(e0)
	## "... and you create a tapped 2/2 Zombie": two actions in one sentence, each read by itself.
	var both := _match("^(.+?),? and (you (?:create|draw|gain|lose|put|return|sacrifice|exile|scry|mill|get|search) .+)$", s)
	if both != null:
		if _try(both.get_string(1)) and _try(both.get_string(2)):
			return true
		_targets.resize(t0)
		_effects.resize(e0)
	## "Each opponent discards a card, you draw a card, and you gain 2 life." (Daemogoth Woe-Eater): three actions, each with its
	## own subject.
	var three := _match("^(.+?), ((?:you|each opponent|each player|target player|target opponent|that player|~) .+?),? and ((?:you|each opponent|each player|target player|target opponent|that player|~) .+)$", s)
	if three != null:
		if _try(three.get_string(1)) and _try(three.get_string(2)) and _try(three.get_string(3)):
			return true
		_targets.resize(t0)
		_effects.resize(e0)
	## "~ gets +2/+2 until end of turn and deals 2 damage to each opponent." (The Howling Abomination): one subject, two actions.
	var shared := _match("^(~|it) ((?:gets|gains|deals|has|becomes) .+?) and ((?:gets|gains|deals|has|becomes|can't|loses) .+)$", s)
	if shared != null and (shared.get_string(1) == "~" or _self_it):
		var second := shared.get_string(3)
		## ("gets +1/+1 until end of turn and gains flying": the duration covers both halves)
		if shared.get_string(2).to_lower().ends_with(" until end of turn") and second.to_lower().begins_with("gains ") \
				and not second.to_lower().contains("until end of turn"):
			second += " until end of turn"
		if _try("~ " + shared.get_string(2)) and _try("~ " + second):
			return true
		_targets.resize(t0)
		_effects.resize(e0)
	return false


## [sentence with X, what X is] for a sentence whose amount is a count; [] if it isn't one.
func _rewrite_amount(s: String) -> Array:
	## Black Vise: "..., where X is the number of cards in their hand minus 4." / The Rack: "..., where X is 3 minus the number of
	## cards in their hand." (the player the trigger is about; nothing happens for 0 or less)
	var hm := _match("^(.+), where x is the number of cards in (?:their|that player's) hand minus (\\d+)$", s)
	if hm != null:
		return [hm.get_string(1), {"expr": "TRIGGER_PLAYER_HAND", "add": -int(hm.get_string(2))}]
	hm = _match("^(.+), where x is (\\d+) minus the number of cards in (?:their|that player's) hand$", s)
	if hm != null:
		return [hm.get_string(1), {"expr": "TRIGGER_PLAYER_HAND", "mult": -1, "add": int(hm.get_string(2))}]
	## "..., where X is one plus the amount of life you gained this turn." (Sickbay): the count plus a number.
	var pm := _match("^(.+), where x is (one|two|three|\\d+) plus (?:the number of|the amount of) (.+)$", s)
	if pm != null:
		var pe: Variant = _count_expr(pm.get_string(3))
		if pe is Dictionary:
			(pe as Dictionary)["add"] = int((pe as Dictionary).get("add", 0)) + _num(pm.get_string(2))
			return [pm.get_string(1), pe]
		return []
	var m := _match("^(.+), where x is (?:the number of|the amount of) (.+)$", s)
	if m != null:
		var e: Variant = _count_expr(m.get_string(2))
		return [m.get_string(1), e] if e != null else []
	m = _match("^(.+), where x is half the number of (.+?), rounded (down|up)$", s)
	if m != null:
		var half: Variant = _count_expr(m.get_string(2))
		if half != null and m.get_string(3) == "down":
			(half as Dictionary)["div"] = 2
			return [m.get_string(1), half]
		return []
	m = _match("^(.+), where x is the difference between those players' life totals$", s)
	if m != null:
		return [m.get_string(1), {"expr": "LIFE_DIFF"}]
	## "Create a 1/1 white Spirit creature token with flying for each card type among cards discarded this way."
	m = _match("^(?:you )?create an? (.+? creature token)(.*) for each card type among cards discarded this way$", s)
	if m != null:
		return ["create x " + m.get_string(1) + "s" + m.get_string(2), {"expr": "DISCARDED_TYPES"}]
	## Worm Harvest: "Create a 1/1 black and green Worm creature token for each land card in your graveyard."
	m = _match("^(?:you )?create an? (.+? creature token)(.*) for each (.+)$", s)
	if m != null and not m.get_string(3).begins_with("card type among"):
		var tok_each: Variant = _count_expr(m.get_string(3))
		if tok_each != null and (tok_each as Dictionary).has("query"):
			return ["create x " + m.get_string(1) + "s" + m.get_string(2), tok_each]
	## "For each creature your opponents control, create a 4/4 green Phyrexian Beast creature token."
	m = _match("^for each (creature (?:your opponents control|an opponent controls)), create an? (.+? creature token)(.*)$", s)
	if m != null:
		var each_n: Variant = _count_expr(m.get_string(1))
		if each_n != null:
			return ["create x " + m.get_string(2) + "s" + m.get_string(3), each_n]
		return []
	## "For each creature card exiled this way, create a 1/1 colorless Spirit creature token." (Release to Memory)
	m = _match("^for each (creature )?card exiled this way, create an? (.+? creature token)(.*)$", s)
	if m != null:
		return ["create x " + m.get_string(2) + "s" + m.get_string(3), {"expr": "EXILED_CREATURES" if m.get_string(1) != "" else "EXILED_COUNT"}]
	## Monstrous Onslaught: "..., where X is the greatest power among creatures you control as you cast ~".
	m = _match("^(.+), where x is the greatest power among creatures you control(?: as you cast ~)?$", s)
	if m != null:
		return [m.get_string(1), {"expr": "GREATEST_POWER"}]
	m = _match("^(.+), where x is the sacrificed creature's power$", s)
	if m != null:
		return [m.get_string(1), {"expr": "SACRIFICED_POWER"}]
	## "~ deals damage equal to the sacrificed creature's power to any target." (Fling) / "You gain life equal to the sacrificed
	## creature's toughness." (Bushmeat Poacher) / "Draw cards equal to ...".
	m = _match("^(?:~|it) deals damage equal to the sacrificed creature's (power|toughness) to (.+)$", s)
	if m != null:
		return ["~ deals x damage to " + m.get_string(2), {"expr": "SACRIFICED_" + m.get_string(1).to_upper()}]
	m = _match("^(?:you )?(gain life|draw cards) equal to the sacrificed creature's (power|toughness)$", s)
	if m != null:
		return [("you gain x life" if m.get_string(1).to_lower() == "gain life" else "draw x cards"), {"expr": "SACRIFICED_" + m.get_string(2).to_upper()}]
	m = _match("^(?:you )?create an? ((?:\\d+/\\d+ )?[a-z0-9/ ,-]+? creature tokens?) for each creature sacrificed this way$", s)
	if m != null:
		return ["create x " + m.get_string(1).replace("creature token", "creature tokens").replace("tokens s", "tokens"), {"expr": "SACRIFICED_COUNT"}]
	m = _match("^(.+), where x is that spell's mana value$", s)
	if m != null:
		return [m.get_string(1), {"expr": "SPELL_MV"}]
	m = _match("^(?:you )?(gain life|draw cards) equal to your devotion to (white|blue|black|red|green)$", s)
	if m != null:
		var dev := {"expr": "DEVOTION", "color": COLOR_LETTERS[m.get_string(2).to_lower()]}
		return ["you gain x life" if m.get_string(1).to_lower() == "gain life" else "draw x cards", dev]
	if _match("^(?:you )?draw that many cards$", s) != null:
		return ["draw x cards", {"expr": "EVENT_AMOUNT"}]
	## "Whenever you discard one or more cards, put that many +1/+1 counters on ~ / create that many tapped 2/2 black Zombie
	## creature tokens / ~ deals that much damage to each opponent." (the count of the event)
	m = _match("^put that many (.+? counters? on .+)$", s)
	if m != null:
		return ["put x " + m.get_string(1), {"expr": "EVENT_AMOUNT"}]
	m = _match("^create that many (.+)$", s)
	if m != null:
		return ["create x " + m.get_string(1), {"expr": "EVENT_AMOUNT"}]
	## "Investigate that many times." (Piper Wright)
	if _match("^investigate that many times$", s) != null:
		return ["investigate x times", {"expr": "EVENT_AMOUNT"}]
	m = _match("^(that player|that source's controller|each opponent) (mills|discards) that many cards$", s)
	if m != null:
		return ["%s %s x cards" % [m.get_string(1), m.get_string(2)], {"expr": "EVENT_AMOUNT"}]
	## (only ~ itself: on an Equipment's or Aura's trigger "it" is the creature, a different source)
	m = _match("^(~) deals that much damage to (each opponent|each other opponent|any target|target .+|each creature .+)$", s)
	if m != null:
		return ["~ deals x damage to " + m.get_string(2), {"expr": "EVENT_AMOUNT"}]
	## "You and that player each draw that many cards." (Diviner Spirit) / "... each draw two cards." (Black Widow)
	m = _match("^you and that player each draw (that many|a|one|two|three|\\d+) cards?$", s)
	if m != null:
		var dn: Variant = {"expr": "EVENT_AMOUNT"} if m.get_string(1).to_lower() == "that many" else _num(m.get_string(1))
		return ["you and that player each draw x cards", dn]
	## "... that player loses life equal to the number of creature cards in your graveyard." (Graveblade Marauder)
	m = _match("^(that player|each opponent|target player|target opponent) loses life equal to (?:the number|the amount) of (.+)$", s)
	if m != null:
		var le2: Variant = _count_expr(m.get_string(2))
		return [m.get_string(1) + " loses x life", le2] if le2 != null else []
	## "~ deals 1 damage to each opponent. You gain life equal to the damage dealt this way." (Creeping Bloodsucker)
	if _match("^you gain life equal to the damage dealt this way$", s) != null:
		return ["you gain x life", {"expr": "DAMAGE_DEALT"}]
	## "Whenever ~ is dealt damage, you lose that much life." (Filthy Cur)
	if _match("^you lose that much life$", s) != null:
		return ["you lose x life", {"expr": "EVENT_AMOUNT"}]
	if _match("^(?:you )?draw cards equal to (?:its|~'s) power$", s) != null:
		return ["draw x cards", {"expr": "SELF_POWER"}]
	m = _match("^(?:you )?draw a card for each (?:artifact|creature|enchantment|land|permanent|planeswalker) destroyed this way$", s)
	if m != null:
		return ["draw x cards", {"expr": "DESTROYED_COUNT"}]
	m = _match("^(?:you )?gain (\\d+) life for each (?:artifact|creature|enchantment|land|permanent|planeswalker) destroyed this way$", s)
	if m != null:
		return ["you gain x life", {"expr": "DESTROYED_COUNT", "mult": int(m.get_string(1))}]
	m = _match("^(.+), where x is your life total$", s)
	if m != null:
		return [m.get_string(1), {"expr": "LIFE"}]
	## "{T}: Add X mana of any one color, where X is ~'s power." (Helga) / "... where X is ~'s toughness"
	m = _match("^(.+), where x is ~'s (power|toughness)$", s)
	if m != null:
		return [m.get_string(1), {"expr": "SELF_POWER" if m.get_string(2).to_lower() == "power" else "SELF_TOUGHNESS"}]
	m = _match("^((?:you )?put x \\+1/\\+1 counters? on target .+), where x is that creature's power$", s)
	if m != null:
		return [m.get_string(1), {"expr": "TARGET_POWER", "target": 0}]
	m = _match("^(.+), where x is the greatest power among creatures you control( until end of turn)?$", s)
	if m != null:
		return [m.get_string(1) + m.get_string(2), {"expr": "GREATEST_POWER"}]
	m = _match("^target player gains (\\d+) life for each (.+)$", s)
	if m != null:
		var tpe: Variant = _count_expr(m.get_string(2))
		if tpe != null:
			(tpe as Dictionary)["mult"] = int(m.get_string(1))
			return ["target player gains x life", tpe]
		return []
	m = _match("^you gain (\\d+) life for each spell you've cast this turn$", s)
	if m != null:
		return ["you gain x life", {"expr": "SPELLS_THIS_TURN", "mult": int(m.get_string(1))}]
	m = _match("^(.+), where x is your devotion to (white|blue|black|red|green)$", s)
	if m != null:
		return [m.get_string(1), {"expr": "DEVOTION", "color": COLOR_LETTERS[m.get_string(2).to_lower()]}]
	m = _match("^(?:you )?lose life equal to (?:the number|the amount) of (.+)$", s)
	if m != null:
		var le: Variant = _count_expr(m.get_string(1))
		return ["you lose x life", le] if le != null else []
	m = _match("^(?:~|it) deals damage equal to (?:the number|the amount) of (.+?) to (target .+)$", s)
	if m != null:
		var e2b: Variant = _count_expr(m.get_string(1))
		return ["~ deals x damage to " + m.get_string(2), e2b] if e2b != null else []
	m = _match("^(?:~|it) deals damage to (.+?) equal to (?:the number|the amount) of (.+)$", s)
	if m != null:
		var e2: Variant = _count_expr(m.get_string(2))
		return ["~ deals x damage to " + m.get_string(1), e2] if e2 != null else []
	m = _match("^(?:you )?gain life equal to (?:the number|the amount) of (.+)$", s)
	if m != null:
		var e3: Variant = _count_expr(m.get_string(1))
		return ["you gain x life", e3] if e3 != null else []
	m = _match("^(?:you )?draw cards equal to (?:the number|the amount) of (.+)$", s)
	if m != null:
		var e4: Variant = _count_expr(m.get_string(1))
		return ["draw x cards", e4] if e4 != null else []
	m = _match("^(?:you )?draw a card for each (.+)$", s)
	if m != null:
		var e5: Variant = _count_expr(m.get_string(1))
		return ["draw x cards", e5] if e5 != null else []
	m = _match("^(?:you )?gain (\\d+) life for each (.+)$", s)
	if m != null:
		var e6: Variant = _count_expr(m.get_string(2))
		if e6 != null:
			(e6 as Dictionary)["mult"] = int(m.get_string(1))
			return ["you gain x life", e6]
		return []
	m = _match("^(?:~|it) deals (\\d+) damage to (.+?) for each (.+)$", s)
	if m != null:
		var e7: Variant = _count_expr(m.get_string(3))
		if e7 != null:
			(e7 as Dictionary)["mult"] = int(m.get_string(1))
			return ["~ deals x damage to " + m.get_string(2), e7]
	## "Create a number of 1/1 white Soldier creature tokens equal to your devotion to white." (Evangel of Heliod) / "... equal to the
	## number of opponents you have" (Company Commander) / "... equal to the number of creatures you control"
	m = _match("^(?:you )?create a number of (.+? tokens?)(.*?) equal to (.+)$", s)
	if m != null:
		var nwhat := m.get_string(3).to_lower()
		var namt: Variant = null
		var dv := _match("^your devotion to (white|blue|black|red|green)$", nwhat)
		if dv != null:
			namt = {"expr": "DEVOTION", "color": COLOR_LETTERS[dv.get_string(1)]}
		else:
			namt = _count_expr(nwhat.trim_prefix("the number of ").trim_prefix("the amount of "))
		if namt != null:
			return ["create x " + m.get_string(1) + m.get_string(2), namt]
	## "At the beginning of your end step, you lose 2 life for each card in your hand." (Demonic Lore)
	m = _match("^(?:you )?lose (\\d+) life for each (.+)$", s)
	if m != null:
		var e8: Variant = _count_expr(m.get_string(2))
		if e8 != null:
			(e8 as Dictionary)["mult"] = int(m.get_string(1))
			return ["you lose x life", e8]
	## "That player loses 1 life for each artifact they control." (Emissary of Despair)
	m = _match("^(that player|each opponent|target player|target opponent) loses (\\d+) life for each (.+)$", s)
	if m != null:
		var e9: Variant = _count_expr(m.get_string(3))
		if e9 != null:
			(e9 as Dictionary)["mult"] = int(m.get_string(2))
			return ["%s loses x life" % m.get_string(1), e9]
	## "Create a Treasure token for each artifact they control." (Hoard Hauler)
	m = _match("^(?:you )?create an? (tapped )?(treasure|food|clue|junk|blood|map|powerstone|lander|gold|shard) token for each (.+)$", s)
	if m != null:
		var e10: Variant = _count_expr(m.get_string(3))
		if e10 != null:
			return ["create x %s%s tokens" % [m.get_string(1), m.get_string(2)], e10]
	## "Put a +1/+1 counter on it for each land that player controls." (Planet Killer)
	m = _match("^put an? (\\+1/\\+1|[a-z]+) counter on (~|it|target [a-z ]+?) for each (.+)$", s)
	if m != null:
		var e11: Variant = _count_expr(m.get_string(3))
		if e11 != null:
			return ["put x %s counters on %s" % [m.get_string(1), m.get_string(2)], e11]
	return []


## "{1}, {T}" -> [MANA {1}, TAP]. Empty when the cost has anything else in it (discard, X, pay life).
func _costs(cost_text: String) -> Array:
	var costs: Array = []
	var mana := ""
	for part in cost_text.split(", "):
		var p := str(part).strip_edges()
		if p == "{T}":
			costs.append({"kind": "TAP"})
			continue
		## The untap symbol (CR 107.6): untap ~ as a cost.
		if p == "{Q}":
			costs.append({"kind": "UNTAP"})
			continue
		if p.to_lower() == "sacrifice ~":
			costs.append({"kind": "SACRIFICE_SELF"})
			continue
		if p.to_lower() == "exile ~ from your graveyard":
			costs.append({"kind": "EXILE_SELF"})
			continue
		if _match("^discard (a|an) card$", p) != null:
			costs.append({"kind": "DISCARD"})
			continue
		## "Discard a creature card: ..." (Vampire Hounds) / "Discard a land card" / "Discard a nonland card"
		var dcm := _match("^discard (?:a|an) (creature|land|artifact|enchantment|instant|sorcery|nonland) card$", p)
		if dcm != null:
			costs.append({"kind": "DISCARD", "mana": dcm.get_string(1).to_lower()})
			continue
		var rcm := _match("^remove (a|an|one|two|three|four|five|six|seven|\\d+) ([a-z0-9+/-]+) counters? from ~$", p)
		if rcm != null:
			var rn := _num(rcm.get_string(1))
			costs.append({"kind": "REMOVE_COUNTER", "mana": rcm.get_string(2).to_lower() + ("" if rn <= 1 else "|%d" % rn)})
			continue
		var epm := _match("^pay ((?:\\{e\\})+)$", p)
		if epm != null:
			costs.append({"kind": "PAY_ENERGY", "mana": str(epm.get_string(1).to_lower().count("{e}"))})
			continue
		if _match("^pay life equal to the number of colors in your commanders' color identity$", p) != null:
			costs.append({"kind": "PAY_LIFE", "mana": "ID_COLORS"})
			continue
		var sm := _match("^sacrifice (a|an|another|two|three|four|\\d+) ([a-z' -]+?)$", p)
		if sm != null:
			var scount := _num(sm.get_string(1))
			var sfirst := "another" if sm.get_string(1).to_lower() == "another" else "a"
			costs.append({"kind": "SACRIFICE", "mana": ("%s|%d|%s" % [sfirst, scount, sm.get_string(2).to_lower()]) if scount > 1 else ("%s|%s" % [sfirst, sm.get_string(2).to_lower()])})
			continue
		var upm := _match("^untap (a|an|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|\\d+) tapped ([a-z' -]+?) you control$", p)
		if upm != null:
			costs.append({"kind": "UNTAP_PERMANENTS", "mana": "a|%d|%s" % [_num(upm.get_string(1)), upm.get_string(2).to_lower()]})
			continue
		var tpm := _match("^tap (a|an|two|three|four|\\d+) untapped ([a-z' -]+?) you control$", p)
		if tpm != null:
			costs.append({"kind": "TAP_PERMANENTS", "mana": "a|%d|%s" % [_num(tpm.get_string(1)), tpm.get_string(2).to_lower()]})
			continue
		var rom := _match("^return (a|an|another) ([a-z' -]+?) you control to its owner's hand$", p)
		if rom != null:
			costs.append({"kind": "RETURN_OWN", "mana": "%s|%s" % ["another" if rom.get_string(1).to_lower() == "another" else "a", rom.get_string(2).to_lower()]})
			continue
		## "Waterbend {N}" (CR 701.67): N generic, payable by tapping artifacts and creatures you control.
		var wm := _match("^waterbend \\{(\\d+)\\}$", p.to_lower())
		if wm != null:
			costs.append({"kind": "MANA", "mana": "{%s}" % wm.get_string(1), "from": "WATERBEND"})
			continue
		var lm := _match("^pay (\\d+) life$", p)
		if lm != null:
			costs.append({"kind": "PAY_LIFE", "mana": lm.get_string(1)})
			continue
		var cm := _match("^put an? ([a-z0-9+/-]+) counter on ~$", p)
		if cm != null:
			costs.append({"kind": "ADD_COUNTER", "mana": cm.get_string(1).to_lower()})
			continue
		if _match("^(\\{[0-9WUBRGCXPS/]+\\})+$", p) == null:
			return []
		mana += p
	if mana != "":
		costs.push_front({"kind": "MANA", "mana": mana})
	return costs


## Only spells that are cast and then resolve once. Permanents need triggers and static abilities.
static func _applies(def: CardDefinition) -> bool:
	if def.is_land() or def.is_creature():
		return false
	return def.type_line.contains("Instant") or def.type_line.contains("Sorcery")


func _read(def: CardDefinition) -> Dictionary:
	var text := normalize(def)
	if text.contains("•"):
		return _read_modal(def, text)
	var any := false
	var spell_lines := text.split("\n")
	var sli := -1
	while sli + 1 < spell_lines.size():
		sli += 1
		var line := strip_ability_word(str(spell_lines[sli]).strip_edges())
		if line == "":
			continue
		## A die's result rows go with the "Roll a d20." line above them (ROLL_DIE), never on their own.
		die_table = []
		if die_row(line) != null:
			continue
		while sli + 1 < spell_lines.size() and die_row(str(spell_lines[sli + 1])) != null:
			sli += 1
			die_table.append(die_row(str(spell_lines[sli])))
		## "When you cycle ~, ..." (Decree of Pain, Shark Typhoon): its own triggered ability, read apart from the spell.
		var cyc := _match("^when you cycle ~, (.+)$", line)
		if cyc != null:
			var crd := OracleIr.new()
			if crd._read_effects(cyc.get_string(1).trim_suffix(".")):
				var cab := crd._kw("CYCLED_SELF", {"scope": "ANY"}, crd._effects)
				cab["targets"] = crd._targets
				cab["ability_id"] = "%s_cycled" % _snake(def.name)
				_extra.append(cab)
				any = true
			continue
		var kept: Array = []
		for sentence in line.split(". "):
			var s := str(sentence).strip_edges().trim_suffix(".").strip_edges()
			if s == "":
				continue
			## Keyword lines (flashback, kicker, convoke ...) are cast options, not effects.
			if KeywordDb.line_is_handled(s) or KeywordLines.is_keyword_line(s):
				continue
			## "..., then shuffle" ends many searches; the shuffle is part of the search itself.
			if s.to_lower().begins_with("search your library") and s.to_lower().ends_with(", then shuffle"):
				s = s.substr(0, s.length() - 14)
			## Rules about casting the spell itself: target discounts, self discounts, "cast ~ only during combat".
			var rule := spell_rule(s)
			if not rule.is_empty():
				rule["ability_id"] = "%s_rule_%d" % [_snake(def.name), _extra.size()]
				_extra.append(rule)
				continue
			kept.append(s)
		## The line's remaining sentences are read together (chains like "look at the top N ..." and "you may X. If you do, Y"
		## span sentences). A sentence that isn't understood is announced in History when the spell resolves.
		if not kept.is_empty() and _read_effects(". ".join(PackedStringArray(kept))):
			any = true
		die_table = []
	if not any or _effects.is_empty():
		return {}
	var costs: Array = []
	if def.mana_cost != "":
		costs.append({"kind": "MANA", "mana": def.mana_cost})
	return {
		"ability_id": "%s_spell" % _snake(def.name),
		"kind": "SPELL",
		"costs": costs,
		"targets": _targets,
		"effects": _effects,
		"text": def.oracle_text,
	}


## What an Aura can enchant ("creature", "creature or Vehicle", "creature, land, or planeswalker") as a target query.
func _enchant_query(what: String) -> Dictionary:
	var w := what.strip_edges()
	var ctrl := ""
	if w.ends_with(" you control"):
		ctrl = "SOURCE_CONTROLLER"
		w = w.trim_suffix(" you control")
	elif w.ends_with(" an opponent controls") or w.ends_with(" you don't control"):
		ctrl = "OPPONENT"
		w = w.trim_suffix(" an opponent controls").trim_suffix(" you don't control")
	var q := {}
	if w == "permanent":
		pass
	elif w in TYPE_WORDS:
		q["type"] = w
	else:
		var types: Array = []
		var any: Array = []
		for part in w.replace(", or ", ",").replace(" or ", ",").split(","):
			var t := str(part).strip_edges()
			if t in TYPE_WORDS:
				types.append(t)
				any.append({"type": t})
			elif t == "vehicle":
				any.append({"subtype": "Vehicle"})
			else:
				return {}
		q["any"] = any
	if ctrl != "":
		q["controller"] = ctrl
	return q


## Effect sentences of the precon keywords and keyword actions (behold, clash, empower, double, gift, loyalty
## abilities ...). False when the sentence is none of them.
func _precon_sentence(s: String) -> bool:
	var m: RegExMatch
	var low := s.to_lower().strip_edges()
	if _action_sentence(low):
		return true
	# Behold (CR 701.4): "behold a Dragon" - choose one you control or reveal one from your hand. "If you do" follows.
	m = _match("^behold an? ([a-z]+)$", low)
	if m != null:
		_pay_links += 1
		_effects.append({"kind": "BEHOLD", "params": {"subtype": _cap(m.get_string(1)), "link": "paid_%d" % _pay_links}})
		return true
	# Clash (CR 701.23).
	if _match("^clash with (?:defending player|an opponent|target opponent)$", low) != null:
		_pay_links += 1
		_coin_link = "clash_%d" % _pay_links
		_effects.append({"kind": "CLASH", "params": {"link": _coin_link}})
		return true
	# Empower <name> N (Reality Fracture): loyalty counters on your <name> token, made first if you have none.
	m = _match("^empower ([a-z]+) (\\d+)$", low)
	if m != null:
		_effects.append({"kind": "EMPOWER", "params": {"name": _cap(m.get_string(1)), "n": int(m.get_string(2))}})
		return true
	# Double (CR 701.10): "double the power and toughness of each creature you control until end of turn".
	if _match("^double the power and toughness of each creature you control until end of turn$", low) != null:
		_effects.append({"kind": "DOUBLE_PT", "params": {"each": {"controller": "SOURCE_CONTROLLER", "type": "creature"}}})
		return true
	# "Put a card from your hand on the bottom (top) of your library." (after drawing, Jace / Aminatou)
	m = _match("^put (a|one|two) cards? from your hand on (?:the )?(top|bottom) of your library$", low)
	if m != null:
		_effects.append({"kind": "HAND_TO_LIBRARY", "params": {"n": _num(m.get_string(1)), "where": m.get_string(2)}})
		return true
	# Jace, Multiverse Architect -3: "Reveal cards from the top of your library until you reveal a creature or
	# planeswalker card." then "Put that card onto the battlefield (into your hand) and the rest on the bottom ..."
	m = _match("^reveal cards from the top of your library until you reveal an? ((?:creature|planeswalker|artifact|land|nonland)(?: or (?:creature|planeswalker|artifact|land))?) card$", low)
	if m != null:
		var tys: Array = []
		for t in m.get_string(1).split(" or "):
			tys.append(str(t))
		_effects.append({"kind": "REVEAL_UNTIL_PUT", "params": {"types": tys, "to": "HAND"}})
		return true
	m = _match("^put that card (onto the battlefield|into your hand) and the rest on the bottom of your library in a random order$", low)
	if m != null and not _effects.is_empty() and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) == "REVEAL_UNTIL_PUT":
		((_effects[_effects.size() - 1] as Dictionary)["params"] as Dictionary)["to"] = "BATTLEFIELD" if m.get_string(1).contains("battlefield") else "HAND"
		return true
	# "Exile another target permanent you own, then return it to the battlefield under your control." (blink)
	m = _match("^exile (another target (?:nonland )?permanent you own|another target creature you control|(?:up to one (?:other )?)?target creature you control), then return (?:it|that card) to the battlefield under (?:your|its owner's) control$", low)
	if m != null:
		var bt := _target(m.get_string(1).replace(" you own", " you control"))
		if bt < 0:
			return false
		_effects.append({"kind": "FLICKER", "params": {"target": bt}})
		return true
	# "Exile another target planeswalker or creature you control." (Jace -3 first sentence)
	m = _match("^exile another target (planeswalker or creature|creature or planeswalker) you control$", low)
	if m != null:
		var et := _add_target("PERMANENT", {"type_any": ["creature", "planeswalker"], "controller": "SOURCE_CONTROLLER", "other": true})
		_effects.append({"kind": "MOVE_ZONE", "params": {"target": et, "to": "EXILE"}})
		return true
	# Elspeth -3: "Destroy all creatures with power 4 or greater."
	m = _match("^destroy all creatures with power (\\d+) or greater$", low)
	if m != null:
		_effects.append({"kind": "DESTROY_ALL_POWER", "params": {"min": int(m.get_string(1))}})
		return true
	# Emblems (CR 114): "You get an emblem with "Creatures you control get +2/+2 and have flying.""
	m = _match("^you get an emblem with \"creatures you control get \\+(\\d+)/\\+(\\d+)(?: and have ([a-z ,]+))?\\.?\"$", low)
	if m != null:
		var ek := _keywords(m.get_string(3)) if m.get_string(3) != "" else []
		if m.get_string(3) != "" and ek.is_empty():
			return false
		_effects.append({"kind": "EMBLEM", "params": {"power": int(m.get_string(1)), "toughness": int(m.get_string(2)), "keywords": ek}})
		return true
	# Gift: "If the gift was promised, <effect>" inside a spell.
	m = _match("^if the gift was promised, return target creature card from your graveyard to your hand$", low)
	if m != null:
		_effects.append({"kind": "RETURN_CARD_CHOICE", "params": {"type": "creature", "to": "HAND", "if_gift": true}})
		return true
	m = _match("^if the gift was promised, (.+)$", s)
	if m != null:
		var ge := _effects.size()
		if not _clause(m.get_string(1)):
			return false
		for gi in range(ge, _effects.size()):
			((_effects[gi] as Dictionary)["params"] as Dictionary)["if_gift"] = true
		return true
	# Consumed by Greed: "Target opponent sacrifices a creature with the greatest power among creatures they control."
	if _match("^target opponent sacrifices a creature with the greatest power among creatures they control$", low) != null:
		var op := _add_target("PLAYER", {"opponent": true})
		_effects.append({"kind": "SACRIFICE_GREATEST", "params": {"target": op}})
		return true
	# Pack tactics payoff: "put a Dragon creature card from your hand onto the battlefield tapped and attacking".
	m = _match("^(?:you may )?put an? ([a-z]+) creature card from your hand onto the battlefield tapped and attacking$", low)
	if m != null:
		_effects.append({"kind": "PUT_FROM_HAND_ATTACKING", "params": {"subtype": _cap(m.get_string(1))}})
		return true
	# Angelic Destiny: "return ~ to its owner's hand" (from the graveyard, after what it enchanted died).
	if _match("^return ~ to its owner's hand$", low) != null:
		_effects.append({"kind": "RETURN_SELF_HAND", "params": {}})
		return true
	# Hit the Mother Lode: "If the discovered card's mana value is less than 10, create a number of tapped Treasure
	# tokens equal to the difference."
	m = _match("^if the discovered card's mana value is less than (\\d+), create a number of tapped treasure tokens equal to the difference$", low)
	if m != null:
		_effects.append({"kind": "CREATE_TOKEN", "params": {"token": "treasure", "tapped": true, "count": {"expr": "DISCOVER_DIFF", "n": int(m.get_string(1))}}})
		return true
	# Sunfall: "Exile all creatures." / "Incubate X, where X is the number of creatures exiled this way."
	if _match("^exile all creatures$", low) != null:
		_effects.append({"kind": "EXILE_ALL", "params": {"query": {"type": "creature"}}})
		return true
	if _match("^incubate x, where x is the number of creatures exiled this way$", low) != null:
		_effects.append({"kind": "INCUBATE", "params": {"n": {"expr": "EXILED_COUNT"}}})
		return true
	# "<Dragons> you control get +1/+0 until end of turn." (a creature type)
	m = _match("^([a-z]+)s you control get ([+-]\\d+)/([+-]\\d+) until end of turn$", low)
	if m != null and m.get_string(1) != "creature":
		_effects.append({"kind": "PUMP", "params": {"each": {"controller": "SOURCE_CONTROLLER", "type": "creature", "subtype": _cap(m.get_string(1))},
			"power": int(m.get_string(2)), "toughness": int(m.get_string(3)), "duration": "END_OF_TURN"}})
		return true
	# "Attacking creatures with flying get +1/+1 until end of turn." (Inniaz)
	m = _match("^attacking creatures( with [a-z]+)? get ([+-]\\d+)/([+-]\\d+) until end of turn$", low)
	if m != null:
		var aq := {"type": "creature", "attacking": true}
		if m.get_string(1) != "":
			aq["keyword"] = _cap(m.get_string(1).trim_prefix(" with "))
		_effects.append({"kind": "PUMP", "params": {"each": aq, "power": int(m.get_string(2)), "toughness": int(m.get_string(3)), "duration": "END_OF_TURN"}})
		return true
	# "Its controller creates two Treasure tokens." / "Its controller investigates." (the target's controller)
	m = _match("^its controller creates (a|an|one|two|three|four|\\d+) (treasure|food|clue) tokens?$", low)
	if m != null:
		_effects.append({"kind": "CREATE_TOKEN", "params": {"token": m.get_string(2), "count": _num(m.get_string(1)), "for": "TARGET_CONTROLLER"}})
		return true
	if _match("^its controller investigates$", low) != null:
		_effects.append({"kind": "CREATE_TOKEN", "params": {"token": "clue", "count": 1, "for": "TARGET_CONTROLLER"}})
		return true
	# "Mill two cards." (no subject: you)
	m = _match("^mill (a|an|one|two|three|four|five|six|seven|eight|nine|ten|\\d+) cards?$", low)
	if m != null:
		_effects.append({"kind": "MILL", "params": {"n": _num(m.get_string(1)), "who": "CONTROLLER"}})
		return true
	# "Return target card from your graveyard to your hand." (any card)
	if _match("^return target card from your graveyard to your hand$", low) != null:
		var rc := _add_target("CARD_IN_ZONE", {"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER"})
		_effects.append({"kind": "RETURN_FROM_GRAVEYARD", "params": {"target": rc, "to": "HAND"}})
		return true
	# "You gain life equal to that card's mana value." (after returning it)
	if _match("^you gain life equal to that card's mana value$", low) != null:
		_effects.append({"kind": "GAIN_LIFE", "params": {"n": {"expr": "TARGET_MV", "target": 0}}})
		return true
	# "Exile ~." at the end of a spell: it goes to exile as it resolves.
	if _match("^exile ~$", low) != null:
		_effects.append({"kind": "SELF_EXILE_ON_RESOLVE", "params": {}})
		return true
	# "Exile ~ with three time counters on it." (Inspiring Refrain, Rousing Refrain): suspended again if it has suspend.
	var etm := _match("^exile ~ with (two|three|four|five|\\d+) time counters on it$", low)
	if etm != null:
		_effects.append({"kind": "SELF_EXILE_ON_RESOLVE", "params": {"time": _num(etm.get_string(1))}})
		return true
	# "Shuffle ~ into its owner's library." at the end of a spell (Black Sun's Zenith): it goes there instead of the graveyard.
	if _match("^shuffle ~ into its owner's library$", low) != null and not _self_it:
		_effects.append({"kind": "SELF_SHUFFLE_ON_RESOLVE", "params": {}})
		return true
	# "~ deals N damage to each creature and each opponent." (The Elder Dragon War I)
	m = _match("^~ deals (\\d+) damage to each creature and each opponent$", low)
	if m != null:
		_effects.append({"kind": "DEAL_DAMAGE_EACH", "params": {"n": int(m.get_string(1)), "query": {"type": "creature"}}})
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": int(m.get_string(1)), "who": "EACH_OPPONENT"}})
		return true
	# "Discard any number of cards, then draw that many cards." (The Elder Dragon War II)
	if _match("^discard any number of cards, then draw that many cards$", low) != null:
		_effects.append({"kind": "DISCARD_ANY_DRAW", "params": {}})
		return true
	# "Tap enchanted creature." (Fall from Favor)
	if _match("^tap enchanted (?:creature|permanent)$", low) != null:
		_effects.append({"kind": "TAP_ATTACHED", "params": {}})
		return true
	# "Draw a card for each creature you control." / Ferocious "You gain 4 life for each creature you control with power 4 or greater."
	m = _match("^(?:you )?draw a card for each creature you control$", low)
	if m != null:
		_effects.append({"kind": "DRAW", "params": {"n": {"query": {"controller": "SOURCE_CONTROLLER", "type": "creature"}}}})
		return true
	m = _match("^you gain (\\d+) life for each creature you control with power (\\d+) or greater$", low)
	if m != null:
		_effects.append({"kind": "GAIN_LIFE", "params": {"n": {"query": {"controller": "SOURCE_CONTROLLER", "type": "creature", "power_min": int(m.get_string(2))}, "mult": int(m.get_string(1))}}})
		return true
	# Skrelv's Hive: "create a 1/1 colorless Phyrexian Mite artifact creature token with toxic 1 and "~ can't block.""
	m = _match("^create (a|an|one|two|x) (\\d+)/(\\d+) (colorless|white|blue|black|red|green) ([a-z ]+?) (artifact )?creature tokens? with toxic (\\d+) and \"(?:~|this token|this creature) can't block\\.?\"$", low)
	if m != null:
		var colors_m := [] if m.get_string(4) == "colorless" else [COLOR_LETTERS[m.get_string(4)]]
		var subs_m: Array = []
		for w in m.get_string(5).split(" "):
			subs_m.append(_cap(str(w)))
		_effects.append({"kind": "CREATE_TOKEN", "params": {"count": _amt(m.get_string(1)), "spec": {"subtypes": subs_m, "colors": colors_m,
			"p": m.get_string(2), "t": m.get_string(3), "artifact": m.get_string(6) != "", "toxic": int(m.get_string(7)), "cant_block": true}}})
		return true
	# Plan for All Outcomes: "the owner of up to one other target nonland permanent puts it on their choice of the top or
	# bottom of their library"
	if _match("^the owner of up to one other target nonland permanent puts it on their choice of the top or bottom of their library$", low) != null:
		var tk := _target("up to one another target nonland permanent")
		if tk < 0:
			tk = _add_target("PERMANENT", {"not_type": "land", "other": true})
			_targets[tk]["optional"] = true
		_effects.append({"kind": "TUCK", "params": {"target": tk}})
		return true
	# Fatehold Charm: "Return target spell or creature to its owner's hand."
	## "Return target spell to its owner's hand." (Reprieve): it isn't countered, it just leaves the stack.
	if _match("^return target spell to its owner's hand$", low) != null:
		var rs := _add_target("SPELL_ON_STACK", {})
		if rs < 0:
			return false
		_effects.append({"kind": "BOUNCE_ANY", "params": {"target": rs, "stack": true}})
		return true
	if _match("^return target spell or creature to its owner's hand$", low) != null:
		var sc := _add_target("SPELL_OR_PERMANENT", {"type": "creature"})
		_effects.append({"kind": "BOUNCE_ANY", "params": {"target": sc}})
		return true
	# "Each player mills N cards." / gift-free mills.
	m = _match("^each player mills (a|an|one|two|three|four|five|six|seven|eight|nine|ten|\\d+) cards?$", low)
	if m != null:
		_effects.append({"kind": "MILL", "params": {"n": _num(m.get_string(1)), "who": "EACH_PLAYER"}})
		return true
	return false


## Returns true when the sentence was understood and its effects were queued.
## Keyword actions (CR 701) written as a sentence: venture, the initiative, the Ring, triple, exchange, regenerate,
## transform, detain, monstrosity, exert, time travel, forage, manifest dread, endure, harness, airbend, earthbend,
## blight.
func _action_sentence(low: String) -> bool:
	var m: RegExMatch
	m = _match("^venture into (the dungeon|undercity)$", low)
	if m != null:
		_effects.append({"kind": "VENTURE", "params": {"dungeon": "undercity" if m.get_string(1) == "undercity" else ""}})
		return true
	if _match("^(?:you )?take the initiative$", low) != null:
		_effects.append({"kind": "TAKE_INITIATIVE", "params": {}})
		return true
	if _match("^the ring tempts you$", low) != null:
		_effects.append({"kind": "RING_TEMPTS", "params": {}})
		return true
	m = _match("^triple (?:the power and toughness of|~'s power and toughness|its power and toughness)(?: (target [a-z ]+?))?(?: until end of turn)?$", low)
	if m != null:
		if m.get_string(1) != "":
			var tt := _target(m.get_string(1))
			if tt < 0:
				return false
			_effects.append({"kind": "TRIPLE_PT", "params": {"target": tt, "power": true, "toughness": true}})
			return true
	m = _match("^exchange control of (target [a-z ]+?) and (target [a-z ]+)$", low)
	if m != null:
		var a := _target(m.get_string(1))
		var b := _target(m.get_string(2))
		if a < 0 or b < 0:
			return false
		_effects.append({"kind": "EXCHANGE_CONTROL", "params": {"a": a, "b": b}})
		return true
	m = _match("^exchange life totals with (target (?:player|opponent))$", low)
	if m != null:
		var lt := _target(m.get_string(1))
		if lt < 0:
			return false
		_effects.append({"kind": "EXCHANGE_LIFE", "params": {"target": lt}})
		return true
	m = _match("^(regenerate|transform|detain|heal|airbend) (~|target [a-z ]+)$", low)
	if m != null:
		var kind := m.get_string(1).to_upper()
		if m.get_string(2) == "~":
			_effects.append({"kind": kind, "params": {"self": true}})
			return true
		var t := _target(m.get_string(2))
		if t < 0:
			return false
		_effects.append({"kind": kind, "params": {"target": t}})
		return true
	m = _match("^monstrosity (\\d+|x)$", low)
	if m != null:
		_effects.append({"kind": "MONSTROSITY", "params": {"n": {"expr": "X"} if m.get_string(1) == "x" else int(m.get_string(1))}})
		return true
	if _match("^(?:you may )?exert ~$", low) != null:
		_effects.append({"kind": "EXERT", "params": {}})
		return true
	for word in ["time travel", "forage", "manifest dread", "harness ~"]:
		if low == word:
			_effects.append({"kind": word.replace(" ~", "").replace(" ", "_").to_upper(), "params": {}})
			return true
	m = _match("^~ endures (\\d+)$", low)
	if m != null:
		_effects.append({"kind": "ENDURE", "params": {"n": int(m.get_string(1))}})
		return true
	m = _match("^earthbend (\\d+)$", low)
	if m != null:
		var et := _add_target("PERMANENT", {"type": "land", "controller": "SOURCE_CONTROLLER"})
		_effects.append({"kind": "EARTHBEND", "params": {"target": et, "n": int(m.get_string(1))}})
		return true
	m = _match("^blight (\\d+)$", low)
	if m != null:
		_effects.append({"kind": "BLIGHT", "params": {"n": int(m.get_string(1))}})
		return true
	return false


## Group and player effects that many cards share, tried when no specific reader matched:
## "Destroy all planeswalkers.", "Each player loses 2 life.", "Target creature can't block this turn."
func _more_sentence(s: String) -> bool:
	var m: RegExMatch
	## Smothering Tithe: "That player may pay {2}. If the player doesn't, you create a Treasure token." — the player the trigger is
	## about is asked (PAY_OPTIONAL); the next sentence happens only if they didn't pay.
	m = _match("^(?:that player|that opponent|they|its controller) may pay (\\{[0-9wubrgc]\\}(?:\\{[0-9wubrgc]\\})*)$", s)
	if m != null:
		_pay_links += 1
		_last_pay_link = "paid_%d" % _pay_links
		_effects.append({"kind": "PAY_OPTIONAL", "params": {"cost": m.get_string(1).to_upper(), "link": _last_pay_link, "who": "TRIGGER_PLAYER"}})
		return true
	m = _match("^if (?:the player|that player|they|he or she|the opponent) (?:doesn't|don't|does not)(?: pay)?, (.+)$", s)
	if m != null and _last_pay_link != "":
		var pe0 := _effects.size()
		var pt0 := _targets.size()
		if not _clause(m.get_string(1)):
			_effects.resize(pe0)
			_targets.resize(pt0)
			return false
		for k in range(pe0, _effects.size()):
			((_effects[k] as Dictionary)["params"] as Dictionary)["if_not_link"] = _last_pay_link
		return true
	## "You may draw a card unless that player pays {1}." (Rhystic Study, Mystic Remora): the player the trigger is about may pay
	## first (PAY_OPTIONAL asked of them); only if they don't does the rest happen, and a "you may" is then still your choice.
	m = _match("^(?:you )?(may )?(.+?) unless (?:that player|that opponent|they|he or she|its controller|that spell's controller) pays (\\{[0-9wubrgcx]\\}(?:\\{[0-9wubrgc]\\})*)$", s)
	## ({X}: only with a "where X is ..." amount, Esper Sentinel)
	if m != null and m.get_string(3).to_lower().contains("{x}") and not (_x_override is Dictionary):
		m = null
	if m != null:
		var ue0 := _effects.size()
		var ut0 := _targets.size()
		_pay_links += 1
		var ulink := "paid_%d" % _pay_links
		var upp := {"cost": m.get_string(3).to_upper(), "link": ulink, "who": "TRIGGER_PLAYER"}
		if m.get_string(3).to_lower() == "{x}":
			upp["x"] = _x_override
		_effects.append({"kind": "PAY_OPTIONAL", "params": upp})
		var ub0 := _effects.size()
		var ubody := m.get_string(2)
		var uok := false
		if m.get_string(1) != "":
			_pay_links += 1
			var mlink := "may_%d" % _pay_links
			_effects.append({"kind": "MAY", "params": {"link": mlink, "prompt": ubody.substr(0, 1).to_upper() + ubody.substr(1) + "?"}})
			var ua0 := _effects.size()
			uok = _clause(ubody)
			if uok:
				for k in range(ua0, _effects.size()):
					((_effects[k] as Dictionary)["params"] as Dictionary)["if_link"] = mlink
		else:
			uok = _clause(ubody)
		if not uok:
			_effects.resize(ue0)
			_targets.resize(ut0)
			return false
		for k2 in range(ub0, _effects.size()):
			((_effects[k2] as Dictionary)["params"] as Dictionary)["if_not_link"] = ulink
		return true
	## "... up to two target creatures ..." / "... each of up to two target creatures": one optional slot per target, the same
	## effect repeated for each (the slots are independent, so the same creature may be picked twice).
	m = _match("^(.*?)(?:each of )?up to (two|three) target ([a-z' -]+?)( you control| you don't control| an opponent controls)?( to their owners' hands| to their owner's hand)?$", s)
	if m != null:
		var words: Array = []
		var fixed := false
		for w in m.get_string(3).split(" ", false):
			if not fixed and w.ends_with("s") and not w.ends_with("ss"):
				words.append(_singular_type(w).to_lower())
				fixed = true
			else:
				words.append(w)
		if fixed:
			var single := m.get_string(1) + "up to one target " + " ".join(PackedStringArray(words)) + m.get_string(4) + (" to its owner's hand" if m.get_string(5) != "" else "")
			var t0 := _targets.size()
			var e0 := _effects.size()
			var all_ok := true
			for _i in _num(m.get_string(2)):
				if not _try(single):
					all_ok = false
					break
			if all_ok:
				return true
			_targets.resize(t0)
			_effects.resize(e0)
			return false
	## "Exile two target permanents." (Ulamog, the Ceaseless Hunger) / "Destroy two target artifacts.": one slot per target, the same
	## effect for each (CR 115.3: the targets are different objects; the picker doesn't offer one twice).
	m = _match("^((?:exile|destroy|tap|untap|return) )(two|three) target ([a-z' -]+?)( you control| you don't control| an opponent controls)?( to their owners' hands)?$", s)
	if m != null:
		var twords: Array = []
		var tfixed := false
		for w in m.get_string(3).split(" ", false):
			if not tfixed and w.ends_with("s") and not w.ends_with("ss"):
				twords.append(_singular_type(w).to_lower())
				tfixed = true
			else:
				twords.append(w)
		if tfixed:
			var tsingle := m.get_string(1) + "target " + " ".join(PackedStringArray(twords)) + m.get_string(4) + (" to its owner's hand" if m.get_string(5) != "" else "")
			var tt0 := _targets.size()
			var te0 := _effects.size()
			var tall := true
			for _i in _num(m.get_string(2)):
				if not _try(tsingle):
					tall = false
					break
			if tall:
				return true
			_targets.resize(tt0)
			_effects.resize(te0)
	## "Counter target spell if it's blue." / "Destroy target permanent if it's red." (Hydroblast, Pyroblast, the Charms): any spell
	## or permanent can be the target; the effect happens only if it has that color as it resolves.
	m = _match("^((?:counter|destroy|exile|return) target (spell|permanent|creature|artifact|enchantment|land)(?: to its owner's hand)?) if it's (white|blue|black|red|green|multicolored|colorless)$", s)
	if m != null:
		var ct0 := _targets.size()
		var ce0 := _effects.size()
		if _try(m.get_string(1)) and _targets.size() == ct0 + 1:
			var cw := m.get_string(3).to_lower()
			var cq := {"multicolored": true} if cw == "multicolored" else ({"colorless": true} if cw == "colorless" else {"color": COLOR_LETTERS[cw]})
			for ck in range(ce0, _effects.size()):
				((_effects[ck] as Dictionary)["params"] as Dictionary)["if_target_matches"] = {"target": ct0, "query": cq, "spell": m.get_string(2).to_lower() == "spell"}
			return true
		_targets.resize(ct0)
		_effects.resize(ce0)
		return false
	## "Tap one or two target creatures." / "One or two target creatures each get +2/+2 until end of turn." / "Return one or two
	## target permanent cards from your graveyard to your hand.": at least one target, at most two (CR 115.1d) - a slot that must
	## be chosen, then one that may be, the same effect for each.
	m = _match("^(.*?)one or two target (.+)$", s)
	if m != null and not m.get_string(2).contains(" and/or "):
		var one := _singular_rest(m.get_string(2))
		if one != "":
			var ot0 := _targets.size()
			var oe0 := _effects.size()
			if _try(m.get_string(1) + "target " + one) and _try(m.get_string(1) + "up to one target " + one):
				return true
			_targets.resize(ot0)
			_effects.resize(oe0)
			return false
	m = _match("^(?:enchanted|equipped) creature gets ([+-]\\d+)/([+-]\\d+)(?: and gains ([a-z ,]+?))? until end of turn$", s)
	if m != null:
		var ak2: Array = []
		if m.get_string(3) != "":
			ak2 = _keywords(m.get_string(3))
			if ak2.is_empty():
				return false
		_effects.append({"kind": "PUMP", "params": {"attached": true, "power": int(m.get_string(1)), "toughness": int(m.get_string(2)), "keywords": ak2, "duration": "END_OF_TURN"}})
		return true
	## "When ~ enters, enchanted creature gains first strike until end of turn." (Captain's Tutelage, Accelerated Evolution)
	m = _match("^(?:enchanted|equipped) creature gains ([a-z ,]+?) until end of turn$", s)
	if m != null:
		var ak3 := _keywords(m.get_string(1))
		if ak3.is_empty():
			return false
		_effects.append({"kind": "PUMP", "params": {"attached": true, "power": 0, "toughness": 0, "keywords": ak3, "duration": "END_OF_TURN"}})
		return true
	m = _match("^all ([a-z' -]+?) gain ([a-z ,]+?) until end of turn$", s)
	if m != null:
		var ak := _keywords(m.get_string(2))
		var aq := _event_subject(m.get_string(1), false)
		if ak.is_empty() or aq.is_empty():
			return false
		_effects.append({"kind": "PUMP", "params": {"each": aq, "keywords": ak, "duration": "END_OF_TURN"}})
		return true
	m = _match("^exile (target (?:artifact|creature|land|instant|sorcery|enchantment|planeswalker) card) from a graveyard$", s)
	if m != null:
		var gtype := m.get_string(1).to_lower().split(" ")[1]
		var gslot := _add_target("CARD_IN_ZONE", {"zone": "GRAVEYARD", "type": gtype})
		if gslot < 0:
			return false
		_effects.append({"kind": "EXILE_CARD", "params": {"target": gslot}})
		return true
	m = _match("^exile (target player|target opponent)'s graveyard$", s)
	if m != null:
		var xp := _target(m.get_string(1))
		if xp < 0:
			return false
		_effects.append({"kind": "EXILE_GRAVEYARD", "params": {"who": "TARGET_%d" % xp}})
		return true
	## "Discard a card at random." (Aether Rift, Hellfire Mongrel's cousins)
	if _match("^(?:you )?discard a card at random$", s) != null:
		_effects.append({"kind": "DISCARD", "params": {"n": 1, "who": "CONTROLLER", "random": true}})
		return true
	## "Destroy target creature and target land." (Spiteful Blow): two targets, each destroyed.
	m = _match("^destroy (target [a-z ]+?) and (target [a-z ]+)$", s)
	if m != null:
		var d1 := _target(m.get_string(1))
		var d2 := _target(m.get_string(2)) if d1 >= 0 else -1
		if d1 < 0 or d2 < 0:
			return false
		_effects.append({"kind": "DESTROY", "params": {"target": d1}})
		_effects.append({"kind": "DESTROY", "params": {"target": d2}})
		return true
	## Stomped by the Foot: "Target creature gets -2/-2 until end of turn. If ~ was kicked, that creature gets -5/-5 until end of turn
	## instead.": the first pump only when not kicked, the second only when kicked.
	m = _match("^if ~ was kicked, (?:that creature|it) gets ([+-]\\d+)/([+-]\\d+) until end of turn instead$", s)
	if m != null and not _effects.is_empty() and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) == "PUMP":
		var prev: Dictionary = _effects[_effects.size() - 1]
		var pp: Dictionary = prev["params"]
		pp["if_cond"] = {"kicked": false}
		var np := pp.duplicate()
		np.erase("if_cond")
		np["power"] = int(m.get_string(1))
		np["toughness"] = int(m.get_string(2))
		np["if_kicked"] = true
		_effects.append({"kind": "PUMP", "params": np})
		return true
	## "~ deals 2 damage to any target. If ~ was kicked, it deals 5 damage instead." / "... it deals 4 damage to that creature
	## instead.": the first damage only when not kicked, the kicked amount only when kicked (same target).
	m = _match("^if ~ was kicked, (?:it|~) deals (\\d+) damage(?: to (?:that creature|that permanent|that player|it))? instead$", s)
	if m != null and not _effects.is_empty() and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) == "DEAL_DAMAGE":
		var dprev: Dictionary = (_effects[_effects.size() - 1] as Dictionary)["params"]
		if not dprev.has("target"):
			return false
		dprev["if_cond"] = {"kicked": false}
		var dnp := dprev.duplicate()
		dnp.erase("if_cond")
		dnp["n"] = int(m.get_string(1))
		dnp["if_kicked"] = true
		_effects.append({"kind": "DEAL_DAMAGE", "params": dnp})
		return true
	## "If that creature is white or blue, ~ deals 4 damage to it instead." / "It deals 5 damage instead if that target is white
	## and/or blue." / "If it's an artifact creature, ..." / "... instead if a creature died this turn." / "If you control three or
	## more snow permanents, it deals 3 damage instead.": the first damage when the check fails, the new amount when it holds (the
	## same target; the check is made as the spell resolves).
	var dinst := _damage_instead(s)
	if not dinst.is_empty() and not _effects.is_empty() and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) == "DEAL_DAMAGE":
		var diprev: Dictionary = (_effects[_effects.size() - 1] as Dictionary)["params"]
		if diprev.has("target") and not diprev.has("if_cond") and not diprev.has("if_target_matches") and not diprev.has("if_kicked"):
			var dinp := diprev.duplicate()
			dinp["n"] = int(dinst.n)
			if dinst.has("query"):
				diprev["if_target_matches"] = {"target": int(diprev.target), "query": dinst.query, "negate": true}
				dinp["if_target_matches"] = {"target": int(diprev.target), "query": dinst.query}
			else:
				diprev["if_cond"] = {"not": dinst.cond}
				dinp["if_cond"] = dinst.cond
			_effects.append({"kind": "DEAL_DAMAGE", "params": dinp})
			return true
	## "~ deals 3 damage to each of two targets." / "... each of two target creatures": one slot per target, the same damage each.
	m = _match("^~ deals (\\d+|x) damage to each of (two|three) (targets|target creatures|target creatures and/or planeswalkers|target players)$", s)
	if m != null:
		var each_kind := m.get_string(3).to_lower()
		var phrase := "any target" if each_kind == "targets" else ("target player" if each_kind == "target players" else ("target creature or planeswalker" if each_kind.contains("planeswalkers") else "target creature"))
		for _k in _num(m.get_string(2)):
			var es := _target(phrase)
			if es < 0:
				return false
			_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": _amt(m.get_string(1)), "target": es}})
		return true
	## "~ deals 3 damage to any target and 1 damage to any other target." (two different targets)
	m = _match("^~ deals (\\d+) damage to any target and (\\d+) damage to any other target$", s)
	if m != null:
		var a1 := _target("any target")
		var a2 := _target("any target")
		if a1 < 0 or a2 < 0:
			return false
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": int(m.get_string(1)), "target": a1}})
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": int(m.get_string(2)), "target": a2}})
		return true
	## "~ deals 3 damage to target player and 1 damage to each creature that player controls." / "... target player and each creature
	## that player controls"
	m = _match("^~ deals (\\d+) damage to (target player|target opponent)(?: and (\\d+) damage to| and) each creature that player controls$", s)
	if m != null:
		var tpd := _target(m.get_string(2))
		if tpd < 0:
			return false
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": int(m.get_string(1)), "target": tpd}})
		var cn := int(m.get_string(3)) if m.get_string(3) != "" else int(m.get_string(1))
		_effects.append({"kind": "DEAL_DAMAGE_EACH", "params": {"n": cn, "query": {"type": "creature", "controller": "TARGET_%d" % tpd}}})
		return true
	## "Up to two target creatures each get +0/+3 until end of turn. Untap those creatures." (Triton Tactics): every target so far.
	m = _match("^(untap|tap) (?:those creatures|those permanents|those lands|them)$", s)
	if m != null and _targets.size() >= 2:
		for ti in _targets.size():
			_effects.append({"kind": "UNTAP" if m.get_string(1).to_lower() == "untap" else "TAP", "params": {"target": ti}})
		return true
	## "Creatures you control get +2/+1 until end of turn. Untap those creatures." (War Flare) / "... gain hexproof until end of
	## turn. Untap them." (Essence of Antiquity): the group the pump just before was about.
	if m != null and m.get_string(1).to_lower() == "untap" and not _effects.is_empty():
		var lastfx: Dictionary = _effects[_effects.size() - 1]
		if str(lastfx.get("kind", "")) == "PUMP" and (lastfx.get("params", {}) as Dictionary).get("each") is Dictionary:
			_effects.append({"kind": "UNTAP_EACH", "params": {"query": ((lastfx["params"] as Dictionary)["each"] as Dictionary).duplicate(true)}})
			return true
	## "Mugging deals 2 damage to target creature. That creature can't block this turn.": the target just chosen.
	if _match("^that creature can't block this turn$", s) != null and not _targets.is_empty() and not _other_it:
		_effects.append({"kind": "PUMP", "params": {"target": _targets.size() - 1, "keywords": ["Can't block"], "duration": "END_OF_TURN"}})
		return true
	m = _match("^(target [a-z ]*creature you control|target [a-z]+ you control) deals damage equal to its power to ((?:another )?target creature(?: or planeswalker)?(?: you don't control| an opponent controls)?)$", s)
	if m != null:
		var ba := _target(m.get_string(1))
		var bb := _target(m.get_string(2))
		if ba < 0 or bb < 0:
			return false
		_effects.append({"kind": "FIGHT", "params": {"a": ba, "b": bb, "one_sided": true}})
		return true
	m = _match("^tap (up to one target .+)$", s)
	if m != null:
		var tt := _target(m.get_string(1))
		if tt < 0:
			return false
		_effects.append({"kind": "TAP", "params": {"target": tt}})
		return true
	m = _match("^~ gets ([+-]\\d+)/([+-]\\d+) and gains ([a-z ,]+?) until end of turn$", s)
	if m != null:
		var sk := _keywords(m.get_string(3))
		if sk.is_empty():
			return false
		_effects.append({"kind": "PUMP", "params": {"self": true, "power": int(m.get_string(1)), "toughness": int(m.get_string(2)), "keywords": sk, "duration": "END_OF_TURN"}})
		return true
	## "~ gains indestructible until end of turn. Tap it." (Iron-Shield Elf) / "Put a +1/+1 counter on ~. Untap it." (Tactical
	## Officer): with no target, "it" is ~ when the effect before was about ~.
	m = _match("^(tap|untap) it$", s)
	if m != null and _targets.is_empty() and not _effects.is_empty():
		var lpp: Dictionary = (_effects[_effects.size() - 1] as Dictionary).get("params", {})
		if bool(lpp.get("self", false)) or _self_it:
			_effects.append({"kind": "TAP" if m.get_string(1).to_lower() == "tap" else "UNTAP", "params": {"self": true}})
			return true
	if m != null and not _targets.is_empty() and m.get_string(1).to_lower() == "untap":
		_effects.append({"kind": "UNTAP", "params": {"target": _targets.size() - 1}})
		return true
	## "~ has base power and toughness 1/1 until end of turn." (Marsh Flitter)
	m = _match("^~ has base power and toughness (\\d+)/(\\d+) until end of turn$", s)
	if m != null:
		_effects.append({"kind": "SET_CHARACTERISTICS", "params": {"power": int(m.get_string(1)), "toughness": int(m.get_string(2)), "duration": "END_OF_TURN"}})
		return true
	## "That player discards a card at random." (Urgoros)
	m = _match("^that player discards (a|one|two|\\d+) cards? at random$", s)
	if m != null:
		_effects.append({"kind": "DISCARD", "params": {"n": _num(m.get_string(1)), "who": _that_player_who(), "random": true}})
		return true
	## "Damage can't be prevented this turn." (Isengard Unleashed, Flaring Pain)
	if _match("^damage can't be prevented this turn$", s) != null:
		_effects.append({"kind": "MARK_GAME_TURN", "params": {"mark": "no_prevention"}})
		return true
	## "Target instant or sorcery card in your graveyard gains flashback until end of turn. The flashback cost is equal to its mana
	## cost." (Snapcaster Mage, CR 702.34)
	m = _match("^(?:up to one )?target ([a-z ,'-]+?) card in your graveyard gains flashback until end of turn$", s)
	if m != null:
		## (the same kind of target as "return target instant or sorcery card from your graveyard to your hand")
		var fbq := {"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER"}
		var fnoun := m.get_string(1).to_lower()
		if fnoun in ["instant", "sorcery", "creature", "artifact", "enchantment"]:
			fbq["type"] = fnoun
		elif _match("^(instant|sorcery|creature|artifact|enchantment) or (instant|sorcery|creature|artifact|enchantment)$", fnoun) != null:
			fbq["type_any"] = fnoun.split(" or ")
		else:
			return false
		var fbt := _add_target("CARD_IN_ZONE", fbq)
		if fbt < 0:
			return false
		if s.to_lower().begins_with("up to one"):
			(_targets[fbt] as Dictionary)["optional"] = true
		_effects.append({"kind": "MARK_TURN_CARD", "params": {"target": fbt, "mark": "flashback_turn"}})
		return true
	if _match("^the flashback cost is equal to its mana cost$", s) != null and not _effects.is_empty() \
			and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) == "MARK_TURN_CARD":
		return true
	## "Look at the top card of target player's library." (Mishra's Bauble; the card is shown only to you) and "You may put that
	## card into their graveyard / on the bottom of that player's library." (Eye Spy, Jace, the Mind Sculptor)
	m = _match("^look at the top card of (target player|target opponent)'s library$", s)
	if m != null:
		var ltp := _target(m.get_string(1))
		if ltp < 0:
			return false
		_effects.append({"kind": "LOOK_TARGET_TOP", "params": {"target": ltp}})
		return true
	m = _match("^(?:you may )?put that card (into their graveyard|into that player's graveyard|on the bottom of that player's library|on the bottom of their library)$", s)
	if m != null and not _effects.is_empty() and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) == "LOOK_TARGET_TOP":
		((_effects[_effects.size() - 1] as Dictionary)["params"] as Dictionary)["may_move"] = "GRAVEYARD" if m.get_string(1).contains("graveyard") else "BOTTOM"
		return true
	## "Target player shuffles their graveyard into their library." (Clear the Mind) / "Shuffle your graveyard into your library."
	## / "Each player shuffles their graveyard into their library."
	m = _match("^(?:(target player|target opponent|each player|you) shuffles? (?:their|your)|shuffle your) graveyard into (?:their|your) library$", s)
	if m != null:
		var gwho := "CONTROLLER"
		var gsub := m.get_string(1).to_lower()
		if gsub.begins_with("target"):
			var gtp := _target(gsub)
			if gtp < 0:
				return false
			gwho = "TARGET_%d" % gtp
		elif gsub == "each player":
			gwho = "EACH_PLAYER"
		_effects.append({"kind": "GRAVEYARD_INTO_LIBRARY", "params": {"who": gwho}})
		return true
	## "When ~ enters, sacrifice it unless {G} was spent to cast it." (Plaxmanta, the Invasion "Saproling Burst"-era colour checks)
	m = _match("^(?:you )?sacrifice (?:it|~) unless \\{([wubrg])\\} was spent to cast (?:it|~)$", s)
	if m != null and _self_it:
		_effects.append({"kind": "SAC_UNLESS_SPENT", "params": {"color": m.get_string(1).to_upper()}})
		return true
	## "Target opponent exiles a card from their hand." (Unscrupulous Agent) / "That player exiles a card from their hand." (that player
	## picks it)
	m = _match("^(target opponent|target player|that player|each opponent) exiles a card from their hand$", s)
	if m != null:
		var exw := m.get_string(1).to_lower()
		var exwho := "EACH_OPPONENT" if exw == "each opponent" else _that_player_who()
		if exw.begins_with("target"):
			var ext := _target(exw)
			if ext < 0:
				return false
			exwho = "TARGET_%d" % ext
		_effects.append({"kind": "EXILE_FROM_HAND", "params": {"who": exwho}})
		return true
	## "Target opponent gains 5 life." (Fiery Justice)
	m = _match("^(target opponent|target player) gains (\\d+) life$", s)
	if m != null:
		var gl := _target(m.get_string(1))
		if gl < 0:
			return false
		_effects.append({"kind": "GAIN_LIFE", "params": {"n": int(m.get_string(2)), "who": "TARGET_%d" % gl}})
		return true
	## "Whenever you cast a spell while ~ is attacking, copy that spell." / "... you may copy it." (CR 707.10): the spell just cast;
	## "You may choose new targets for the copy" follows.
	if _spell_trigger and _match("^copy (?:that spell|it)$", s) != null:
		_effects.append({"kind": "COPY_SPELL_N", "params": {"n": 1}})
		return true
	## "Target creature can't attack this turn." (Martyred Rusalka) / "... can't attack or block this turn." (Pacifism-like
	## instants)
	m = _match("^((?:up to one )?target [a-z ,'-]+?) can't attack( or block)? this turn$", s)
	if m != null:
		var ca := _target(m.get_string(1))
		if ca < 0:
			return false
		_effects.append({"kind": "PUMP", "params": {"target": ca, "keywords": ["Can't attack", "Can't block"] if m.get_string(2) != "" else ["Can't attack"], "duration": "END_OF_TURN"}})
		return true
	## "Destroy target artifact. You gain life equal to its mana value." (Divine Offering)
	if _match("^you gain life equal to its mana value$", s) != null and not _targets.is_empty():
		_effects.append({"kind": "GAIN_LIFE", "params": {"n": {"expr": "TARGET_MV", "target": _targets.size() - 1}}})
		return true
	## "Untap target creature and gain control of it until end of turn." (Threaten's cousins)
	m = _match("^untap (target [a-z ,'-]+?) and gain control of it until end of turn$", s)
	if m != null:
		var th := _target(m.get_string(1))
		if th < 0:
			return false
		_effects.append({"kind": "UNTAP", "params": {"target": th}})
		_effects.append({"kind": "GAIN_CONTROL", "params": {"target": th, "duration": "END_OF_TURN"}})
		return true
	## "Target creature gets -1/-1 until end of turn. Tap that creature." (Stabbing Pain)
	if _match("^tap (?:that creature|it|that permanent)$", s) != null and not _targets.is_empty():
		_effects.append({"kind": "TAP", "params": {"target": _targets.size() - 1}})
		return true
	## "Destroy target creature. Its controller discards a card." (Assassin's Strike): the player who controlled the target.
	m = _match("^its controller (draws .+|loses .+|gains .+|discards .+|mills .+|sacrifices .+|creates .+)$", s)
	if m != null and not _targets.is_empty():
		var e0 := _effects.size()
		if not _clause_body("that player " + m.get_string(1)):
			return false
		for k in range(e0, _effects.size()):
			var kp: Dictionary = (_effects[k] as Dictionary).get("params", {})
			if str(kp.get("who", "")) in ["TRIGGER_PLAYER", "TARGET_CONTROLLER", "DEFENDER"]:
				kp["who"] = "CONTROLLER_OF_TARGET_%d" % (_targets.size() - 1)
		return true
	## "Whenever a source deals damage to ~, that source's controller mills that many cards." (Belltower Sphinx)
	m = _match("^that source's controller (sacrifices .+|discards .+|loses .+|mills .+|gets .+)$", s)
	if m != null:
		var sc0 := _effects.size()
		if not _clause_body("that player " + m.get_string(1)):
			return false
		for k3 in range(sc0, _effects.size()):
			var scp: Dictionary = (_effects[k3] as Dictionary).get("params", {})
			if str(scp.get("who", "")) in ["TRIGGER_PLAYER", "DEFENDER"]:
				scp["who"] = "DAMAGE_SOURCE_CONTROLLER"
		return true
	## "Whenever ~ attacks, defending player sacrifices a creature." (Nefarox): the player it attacks.
	m = _match("^defending player (sacrifices .+|discards .+|loses .+|mills .+)$", s)
	if m != null and not _damaged_player:
		var d0 := _effects.size()
		if not _clause_body("that player " + m.get_string(1)):
			return false
		for k2 in range(d0, _effects.size()):
			var dp: Dictionary = (_effects[k2] as Dictionary).get("params", {})
			if str(dp.get("who", "")) == "TRIGGER_PLAYER":
				dp["who"] = "DEFENDER"
		return true
	## "Target creature can't block ~ this turn." (Shrewd Hatchling, Goblin Tunneler's cousins)
	m = _match("^((?:up to one )?target [a-z ,'-]+?) can't block ~ this turn$", s)
	if m != null:
		var cbs := _target(m.get_string(1))
		if cbs < 0:
			return false
		_effects.append({"kind": "CANT_BLOCK_SOURCE", "params": {"target": cbs}})
		return true
	## "Target creature can't block this turn." / "Target creature an opponent controls can't block this turn." (Arena Athlete)
	m = _match("^((?:up to one )?target [a-z ,'-]+?) can't block this turn$", s)
	if m != null:
		var cb := _target(m.get_string(1))
		if cb < 0:
			return false
		_effects.append({"kind": "PUMP", "params": {"target": cb, "keywords": ["Can't block"], "duration": "END_OF_TURN"}})
		return true
	## "Target player draws X cards." (Stroke of Genius, Braingeyser): X as the spell was cast.
	m = _match("^(target player|target opponent) draws x cards$", s)
	if m != null:
		var dx := _target(m.get_string(1))
		if dx < 0:
			return false
		var dxn: Variant = _x_override if _x_override != null else {"expr": "X"}
		_effects.append({"kind": "DRAW", "params": {"n": dxn, "who": "TARGET_%d" % dx}})
		return true
	## "Return all creature cards from your graveyard to the battlefield [tapped]." (Splendid Reclamation, Resurgent Belief)
	m = _match("^return all (creature|land|artifact|enchantment|artifact and enchantment|enchantment and artifact|nonland permanent|permanent) cards from your graveyard to the battlefield( tapped)?(?: under your control)?$", s)
	if m != null:
		var rq := {}
		var rtype := m.get_string(1).to_lower()
		if rtype.contains(" and "):
			rq["type_any"] = ["artifact", "enchantment"]
		elif rtype == "nonland permanent":
			rq["type_any"] = ["artifact", "creature", "enchantment", "planeswalker", "battle"]
		elif rtype == "permanent":
			rq["type_any"] = ["artifact", "creature", "enchantment", "planeswalker", "battle", "land"]
		else:
			rq["type"] = rtype
		_effects.append({"kind": "RETURN_ALL_GY", "params": {"query": rq, "tapped": m.get_string(2) != ""}})
		return true
	## "Up to two target creatures can't block this turn." / "Two target creatures each get -2/-2 until end of turn."
	if _match("^two target players exchange life totals$", s) != null:
		var xa := _add_target("PLAYER", {})
		var xb := _add_target("PLAYER", {})
		if xa < 0 or xb < 0:
			return false
		_effects.append({"kind": "SWAP_LIFE_TOTALS", "params": {"a": xa, "b": xb}})
		return true
	## "Exile target nonland permanent. Each player other than its controller creates a token that's a copy of it."
	if _match("^each player other than its controller creates a token that's a copy of it$", s) != null and not _targets.is_empty():
		_effects.append({"kind": "CREATE_TOKEN", "params": {"copy_of": "TARGET_%d" % (_targets.size() - 1), "count": 1, "for": "EACH_PLAYER_EXCEPT_TARGET_CONTROLLER"}})
		return true
	## "If X is 5 or more, destroy all other creatures." (the tokens this spell just made are spared)
	m = _match("^if x is (\\d+) or more, (.+)$", s)
	if m != null:
		var e_from := _effects.size()
		if m.get_string(2) == "destroy all other creatures":
			_destroy_other_creatures()
		elif not _try(m.get_string(2)):
			return false
		for i in range(e_from, _effects.size()):
			((_effects[i] as Dictionary)["params"] as Dictionary)["if_x_min"] = int(m.get_string(1))
		return true
	if _match("^destroy all other creatures$", s) != null:
		_destroy_other_creatures()
		return true
	if _match("^put a number of \\+1/\\+1 counters equal to its power on each creature you control named ~$", s) != null:
		_effects.append({"kind": "PUT_COUNTER", "params": {"name": "+1/+1", "n": {"expr": "TRIGGER_POWER"},
			"each": {"controller": "SOURCE_CONTROLLER", "type": "creature", "same_name_as_source": true}}})
		return true
	## Tutors for any card: "Search your library for a card, put that card into your hand, then shuffle."
	if _match("^search your library for (?:a|an) card,? (?:and )?put (?:that card|it) into your hand,? then shuffle$", s) != null:
		_effects.append({"kind": "SEARCH_LIBRARY", "params": {"filter": {}, "n": 1, "to": "HAND"}})
		return true
	## Cards in graveyards: "Exile up to one target card from a graveyard.", "Exile target creature card from an opponent's
	## graveyard.", "Exile up to two target cards from a single graveyard."
	m = _match("^exile (up to (one|two|three) |one |two |three )?target (?:(.+?) )?cards? from (a|an opponent's|your|a single|target player's|each opponent's|) ?graveyards?$", s)
	if m != null:
		var gx_q := _grave_card_query(m.get_string(3), m.get_string(4))
		if gx_q.is_empty() and m.get_string(3) != "":
			return false
		var gx_n := _num(m.get_string(2)) if m.get_string(2) != "" else (_num(m.get_string(1).strip_edges()) if m.get_string(1) != "" else 1)
		for _gi in maxi(1, gx_n):
			var gslot := _targets.size()
			if gslot >= 4:
				break
			var gtarget := {"id": gslot, "kind": "CARD_IN_ZONE", "count": 1, "query": gx_q}
			if m.get_string(2) != "":
				gtarget["optional"] = true
			_targets.append(gtarget)
			_effects.append({"kind": "GRAVE_CARD_MOVE", "params": {"target": gslot, "to": "EXILE"}})
		return true
	## "Put target card from a graveyard on the bottom of its owner's library." / "Put target creature card from your graveyard on
	## top of your library."
	m = _match("^put (up to one )?target (?:(.+?) )?card from (a|your|an opponent's) graveyard (on top of|on the bottom of) (?:its owner's|your|their) library$", s)
	if m != null:
		var gp_q := _grave_card_query(m.get_string(2), m.get_string(3))
		if gp_q.is_empty() and m.get_string(2) != "":
			return false
		var gp_slot := _targets.size()
		var gp_t := {"id": gp_slot, "kind": "CARD_IN_ZONE", "count": 1, "query": gp_q}
		if m.get_string(1) != "":
			gp_t["optional"] = true
		_targets.append(gp_t)
		_effects.append({"kind": "GRAVE_CARD_MOVE", "params": {"target": gp_slot, "to": "LIBRARY_TOP" if m.get_string(4).to_lower() == "on top of" else "LIBRARY_BOTTOM"}})
		return true
	## Auras and Equipment acting on what they're attached to: "Regenerate enchanted creature.", "Untap equipped creature."
	m = _match("^(regenerate|untap|tap|exile|destroy|sacrifice) (?:enchanted|equipped) (?:creature|permanent|land|artifact)$", s)
	if m != null:
		_effects.append({"kind": "ATTACHED_ACT", "params": {"act": m.get_string(1).to_lower()}})
		return true
	if _match("^return (?:enchanted|equipped) (?:creature|permanent) to its owner's hand$", s) != null:
		_effects.append({"kind": "ATTACHED_ACT", "params": {"act": "bounce"}})
		return true
	## "Return ~ from your graveyard to the battlefield [tapped]."
	## (also "... with a finality counter on it", CR 122.1g)
	m = _match("^return ~ from your graveyard to the battlefield( tapped)?(?: under your control)?( with a finality counter on it)?$", s)
	## "When ~ dies, return it to the battlefield tapped under its owner's control." (the card in the graveyard, Feign Death's grant)
	if m == null:
		m = _match("^return ~ to the battlefield( tapped)? under (?:its owner's|your) control( with a finality counter on it| with an? (?:\\+1/\\+1|[a-z]+) counter on it)?$", s)
	## (on ~'s own dies trigger "it" is ~ itself when nothing else was named: no target, not a trigger about another object)
	if m == null and _targets.is_empty() and not _other_it and not _died_other:
		m = _match("^return it to the battlefield( tapped)? under (?:its owner's|your) control( with a finality counter on it| with an? (?:\\+1/\\+1|[a-z]+) counter on it)?$", s)
	if m != null:
		var rsp := {"to": "BATTLEFIELD", "tapped": m.get_string(1) != "", "finality": m.get_string(2).contains("finality")}
		## ("... with a +1/+1 counter on it")
		var wc := _match("with an? (\\+1/\\+1|[a-z]+) counter on it", m.get_string(2))
		if wc != null and not m.get_string(2).contains("finality"):
			rsp["counter"] = wc.get_string(1).to_lower()
		_effects.append({"kind": "RETURN_SELF_FROM_GY", "params": rsp})
		return true
	## The older Oblivion Ring wording: "Return the exiled card to the battlefield under its owner's control."
	m = _match("^return the exiled cards? to (the battlefield under (?:its|their) owners?'s? control|(?:its|their) owners?'s? hands?)$", s)
	if m != null:
		_effects.append({"kind": "RETURN_EXILED", "params": {"to": "HAND" if m.get_string(1).to_lower().contains("hand") else "BATTLEFIELD"}})
		return true
	m = _match("^(?:you may )?tap or untap (target .+)$", s)
	if m != null:
		var tu := _target(m.get_string(1))
		if tu < 0:
			return false
		_effects.append({"kind": "TAP_OR_UNTAP", "params": {"target": tu}})
		return true
	## Coin flips (CR 705): "Flip a coin. If you win the flip, X. If you lose the flip, Y."
	if _match("^flip a coin$", s) != null:
		_pay_links += 1
		_coin_link = "coin_%d" % _pay_links
		_effects.append({"kind": "FLIP_COIN", "params": {"link": _coin_link}})
		return true
	m = _match("^if you (win|lose) the flip, (.+)$", s)
	## (after a clash, CR 701.23: "If you win, put a +1/+1 counter on ~." - the CLASH effect's link says whether you won)
	if m == null and _coin_link.begins_with("clash_"):
		m = _match("^if you (win), (.+)$", s)
	if m != null and _coin_link != "":
		var cf_from := _effects.size()
		if not _try(m.get_string(2)):
			return false
		for ci in range(cf_from, _effects.size()):
			((_effects[ci] as Dictionary)["params"] as Dictionary)["if_link" if m.get_string(1).to_lower() == "win" else "if_not_link"] = _coin_link
		return true
	## A Saga's last chapter: "Exile ~, then return it to the battlefield transformed under your control."
	m = _match("^exile ~, then return it to the battlefield transformed under (your|its owner's) control$", s)
	if m != null:
		_effects.append({"kind": "BLINK_TRANSFORM", "params": {"control": "OWNER" if m.get_string(1).to_lower() != "your" else ""}})
		return true
	m = _match("^(target .+?|~) gains protection from the color of your choice until end of turn$", s)
	if m != null:
		var pc := {"duration": "END_OF_TURN"}
		if m.get_string(1) != "~":
			var pcs := _target(m.get_string(1))
			if pcs < 0:
				return false
			pc["target"] = pcs
		_effects.append({"kind": "PROTECT_COLOR_CHOICE", "params": pc})
		return true
	## "Its controller loses 2 life." / "~ deals 2 damage to that creature's controller." after a target was chosen; on a trigger
	## with no target it is the player whose permanent set it off.
	m = _match("^(?:its|that creature's|that permanent's|that land's|that artifact's) controller (loses|gains) (\\d+|x) life$", s)
	if m != null:
		var lw := "CONTROLLER_OF_TARGET_%d" % (_targets.size() - 1) if not _targets.is_empty() else "TRIGGER_PLAYER"
		_effects.append({"kind": "LOSE_LIFE" if m.get_string(1).to_lower() == "loses" else "GAIN_LIFE", "params": {"n": _amt(m.get_string(2)), "who": lw}})
		return true
	m = _match("^~ deals (\\d+|x) damage to (?:its|that creature's|that permanent's|that land's|that artifact's|that spell's) controller$", s)
	if m != null:
		var dw := "CONTROLLER_OF_TARGET_%d" % (_targets.size() - 1) if not _targets.is_empty() else "TRIGGER_PLAYER"
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": _amt(m.get_string(1)), "who": dw}})
		return true
	## Poison: "That player gets a poison counter." / "Target player gets two poison counters." / "Each opponent gets a poison counter."
	m = _match("^(that player|target player|target opponent|each opponent|each player|you|defending player) gets? (a|an|one|two|three|four|\\d+) poison counters?$", s)
	if m != null:
		var pw2 := m.get_string(1).to_lower()
		var pwho := {"that player": "TRIGGER_PLAYER", "each opponent": "EACH_OPPONENT", "each player": "EACH_PLAYER", "you": "CONTROLLER", "defending player": "DEFENDER"}.get(pw2, "") as String
		if pw2.begins_with("target"):
			var ps := _target(pw2)
			if ps < 0:
				return false
			pwho = "TARGET_%d" % ps
		_effects.append({"kind": "POISON", "params": {"n": _num(m.get_string(2)), "who": pwho}})
		return true
	if _match("^each opponent loses life equal to the life that player lost this turn$", s) != null:
		_effects.append({"kind": "LOSE_LIFE", "params": {"n": 0, "who": "EACH_OPPONENT", "as_lost_this_turn": true}})
		return true
	## Arc Lightning / Forked Bolt / Monstrous Onslaught: "~ deals N damage divided as you choose among one, two, or three targets".
	m = _match("^~ deals (\\d+|x) damage divided as you choose among (one, two, or three|one or two|up to two|up to three|any number of) (?:target )?(targets?|creatures)$", s)
	if m != null:
		var split_max := {"one, two, or three": 3, "one or two": 2, "up to two": 2, "up to three": 3, "any number of": 0}[m.get_string(2).to_lower()] as int
		_effects.append({"kind": "DAMAGE_DIVIDED", "params": {"n": _amt(m.get_string(1)), "pool": "CREATURE" if m.get_string(3).to_lower() == "creatures" else "ANY", "max": split_max}})
		return true
	m = _match("^each creature deals (\\d+) damage to its controller$", s)
	if m != null:
		_effects.append({"kind": "EACH_DAMAGES_CONTROLLER", "params": {"n": int(m.get_string(1))}})
		return true
	if _match("^each of those tokens fights a different one of those creatures$", s) != null:
		_effects.append({"kind": "FIGHT_PAIRS", "params": {"query": {"type": "creature", "controller": "OPPONENT"}}})
		return true
	if _match("^starting with the next opponent in turn order, each player chooses a creature you don't control$", s) != null:
		_effects.append({"kind": "EACH_PLAYER_CHOOSES", "params": {"query": {"type": "creature", "controller": "OPPONENT"}}})
		return true
	if _match("^destroy the chosen creatures$", s) != null:
		_effects.append({"kind": "DESTROY_CHOSEN", "params": {}})
		return true
	## "~ deals 4 damage to any target and 3 damage to each of up to two other targets." (Hellkite Tyrant-style splash)
	m = _match("^(?:~|it) deals (\\d+) damage to any target and (\\d+) damage to each of up to two other targets$", s)
	if m != null:
		var first_t := _add_target("ANY_TARGET", {})
		var second_t := _add_target("ANY_TARGET", {})
		var third_t := _add_target("ANY_TARGET", {})
		if first_t < 0 or second_t < 0 or third_t < 0:
			return false
		(_targets[second_t] as Dictionary)["optional"] = true
		(_targets[third_t] as Dictionary)["optional"] = true
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": int(m.get_string(1)), "target": first_t}})
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": int(m.get_string(2)), "target": second_t}})
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": int(m.get_string(2)), "target": third_t}})
		return true
	m = _match("^(up to two|two) target (creatures?(?: you don't control| an opponent controls)?)(?: can't block this turn| each get ([+-]\\d+)/([+-]\\d+) until end of turn)$", s)
	if m != null:
		for _i in 2:
			var tw := _target(("up to one target " if m.get_string(1).to_lower() == "up to two" else "target ") + m.get_string(2).replace("creatures", "creature"))
			if tw < 0:
				return false
			if m.get_string(3) != "":
				_effects.append({"kind": "PUMP", "params": {"target": tw, "power": int(m.get_string(3)), "toughness": int(m.get_string(4)), "duration": "END_OF_TURN"}})
			else:
				_effects.append({"kind": "PUMP", "params": {"target": tw, "keywords": ["Can't block"], "duration": "END_OF_TURN"}})
		return true
	m = _match("^creatures (you don't control|your opponents control|an opponent controls|without flying) can't block this turn$", s)
	if m != null:
		var cq := {"type": "creature"}
		if m.get_string(1).to_lower() == "without flying":
			cq["not_keyword"] = "Flying"
		else:
			cq["controller"] = "OPPONENT"
		_effects.append({"kind": "PUMP", "params": {"each": cq, "keywords": ["Can't block"], "duration": "END_OF_TURN"}})
		return true
	m = _match("^(?:~|it) deals damage equal to its power to (.+)$", s)
	if m != null:
		return _damage({"expr": "SELF_POWER"}, m.get_string(1))
	## Creature lands: "~ becomes a 3/3 green and white Llama creature until end of turn." (+ "It's still a land.")
	m = _match("^~ becomes an? (\\d+)/(\\d+) ([a-z, ]+?) creature(?: with ([a-z ,]+?))?(?: until end of turn)?$", s)
	if m != null:
		var bk: Array = []
		if m.get_string(4) != "":
			bk = _keywords(m.get_string(4))
			if bk.is_empty():
				return false
		_effects.append({"kind": "BECOME_CREATURE", "params": {"power": int(m.get_string(1)), "toughness": int(m.get_string(2)), "keywords": bk, "duration": "END_OF_TURN"}})
		return true
	if _match("^it's still an? (?:land|artifact|enchantment|permanent)$", s) != null:
		return true
	m = _match("^(create .+? creature tokens?) named .+$", s)
	if m != null:
		return _try(m.get_string(1))
	m = _match("^each creature you control with power (\\d+) or greater gets ([+-]\\d+)/([+-]\\d+)(?: and gains ([a-z ,]+?))? until end of turn$", s)
	if m != null:
		var ek: Array = []
		if m.get_string(4) != "":
			ek = _keywords(m.get_string(4))
			if ek.is_empty():
				return false
		_effects.append({"kind": "PUMP", "params": {"each": {"controller": "SOURCE_CONTROLLER", "type": "creature", "power_min": int(m.get_string(1))},
			"power": int(m.get_string(2)), "toughness": int(m.get_string(3)), "keywords": ek, "duration": "END_OF_TURN"}})
		return true
	m = _match("^(creatures you control) gain ([a-z ,]+?) and get \\+(x|\\d+)/\\+(x|\\d+) until end of turn$", s)
	if m != null:
		var gk := _keywords(m.get_string(2))
		var gq2 := _event_subject(m.get_string(1), true)
		if gk.is_empty() or gq2.is_empty():
			return false
		_effects.append({"kind": "PUMP", "params": {"each": gq2, "power": _amt(m.get_string(3)), "toughness": _amt(m.get_string(4)), "keywords": gk, "duration": "END_OF_TURN"}})
		return true
	m = _match("^attach (?:it|~) to (target creature you control)$", s)
	if m != null:
		var at := _target(m.get_string(1))
		if at < 0:
			return false
		_effects.append({"kind": "ATTACH", "params": {"target": at}})
		return true
	if _match("^return (?:it|~) to its owner's hand$", s) != null:
		_effects.append({"kind": "SELF_TO_HAND", "params": {}})
		return true
	if _match("^(?:~|it) can't be blocked this turn$", s) != null:
		_effects.append({"kind": "PUMP", "params": {"self": true, "keywords": ["Unblockable"], "duration": "END_OF_TURN"}})
		return true
	if _match("^draw a card at the beginning of the next turn's upkeep$", s) != null:
		_effects.append({"kind": "DELAY", "params": {"step": "UPKEEP", "whose": "ANY", "action": "DRAW", "ref": "SELF"}})
		return true
	m = _match("^exile (target .+?) until ~ leaves the battlefield$", s)
	if m != null:
		var xs := _target(m.get_string(1))
		if xs < 0:
			return false
		_effects.append({"kind": "EXILE_UNTIL_LEAVES", "params": {"target": xs}})
		return true
	m = _match("^destroy all (.+)$", s)
	if m != null:
		var dq := _event_subject(m.get_string(1), false)
		if dq.is_empty():
			return false
		_effects.append({"kind": "DESTROY_ALL", "params": {"query": dq}})
		return true
	m = _match("^exile all (graveyards|opponents' graveyards)$", s)
	if m != null:
		_effects.append({"kind": "EXILE_GRAVEYARD", "params": {"who": "EACH_PLAYER" if m.get_string(1).to_lower() == "graveyards" else "EACH_OPPONENT"}})
		return true
	m = _match("^exile all (.+)$", s)
	if m != null:
		var xq := _event_subject(m.get_string(1), false)
		if xq.is_empty():
			return false
		_effects.append({"kind": "EXILE_ALL", "params": {"query": xq}})
		return true
	m = _match("^(untap|tap) (?:all|each) (.+)$", s)
	if m != null:
		var uq := _event_subject(m.get_string(2), false)
		if uq.is_empty():
			return false
		_effects.append({"kind": "UNTAP_EACH" if m.get_string(1).to_lower() == "untap" else "TAP_EACH", "params": {"query": uq}})
		return true
	m = _match("^regenerate (?:all|each) (.+)$", s)
	if m != null:
		var rq := _event_subject(m.get_string(1), false)
		if rq.is_empty():
			return false
		_effects.append({"kind": "REGENERATE", "params": {"each": rq}})
		return true
	m = _match("^each player loses (\\d+) life(?: and draws (a|one|two|three|\\d+) cards?)?$", s)
	if m != null:
		_effects.append({"kind": "LOSE_LIFE", "params": {"n": int(m.get_string(1)), "who": "EACH_PLAYER"}})
		if m.get_string(2) != "":
			_effects.append({"kind": "DRAW", "params": {"n": _num(m.get_string(2)), "who": "EACH_PLAYER"}})
		return true
	m = _match("^each player discards their hand, then draws (a|one|two|three|four|five|six|seven|\\d+) cards?$", s)
	if m != null:
		_effects.append({"kind": "DISCARD", "params": {"all": true, "who": "EACH_PLAYER"}})
		_effects.append({"kind": "DRAW", "params": {"n": _num(m.get_string(1)), "who": "EACH_PLAYER"}})
		return true
	## "~ doesn't untap during your next untap step." (Mogg Hollows, Grim Monolith-style riders on the source itself)
	if _match("^~ doesn't untap during your next untap step$", s) != null:
		_effects.append({"kind": "FREEZE", "params": {"self": true}})
		return true
	## "{1}: ~ becomes the creature type of your choice until end of turn." (Mistform Wall, CR 205.3d)
	if _match("^~ becomes the creature type of your choice until end of turn$", s) != null:
		_effects.append({"kind": "CHOOSE_TYPE", "params": {}})
		_effects.append({"kind": "SET_CHARACTERISTICS", "params": {"subtypes": ["$chosen"], "duration": "END_OF_TURN"}})
		return true
	## "When ~ attacks or blocks, sacrifice it at end of combat." (the mark decayed uses, CR 702.147)
	if _match("^(?:you )?sacrifice (?:it|~) at end of combat$", s) != null and _self_it:
		_effects.append({"kind": "MARK", "params": {"self": true, "mark": "sacrifice at end of combat"}})
		return true
	## "Whenever ~ blocks or becomes blocked by a creature, ~ deals 2 damage to that creature." (Inferno Elemental)
	m = _match("^~ deals (\\d+) damage to (?:that creature|it)$", s)
	if m != null and _combat_trigger:
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": int(m.get_string(1)), "combat_partner": true}})
		return true
	## "{T}: Add an amount of {G} equal to ~'s power." (Cradle Clearcutter): a mana ability (CR 605.1a), the amount counted as it's made.
	m = _match("^add an amount of (\\{[wubrgc]\\}) equal to ~'s power$", s)
	if m != null:
		_effects.append({"kind": "ADD_MANA", "params": {"mana": m.get_string(1).to_upper(), "per_power": true}})
		return true
	## "That creature doesn't untap during its controller's untap step for as long as you control ~." (Icefall Regent)
	if _match("^(?:that creature|that permanent|that artifact|it) doesn't untap during its controller's untap step for as long as you control ~$", s) != null and not _targets.is_empty():
		_effects.append({"kind": "FREEZE", "params": {"target": _targets.size() - 1, "while_source": true}})
		return true
	## "Tap target artifact. It doesn't untap during its controller's untap step for as long as ~ remains tapped." (Phyrexian
	## Gremlins, Rust Tick)
	if _match("^(?:that creature|that permanent|that artifact|that land|it) doesn't untap during its controller's untap step for as long as ~ remains tapped$", s) != null and not _targets.is_empty():
		_effects.append({"kind": "FREEZE", "params": {"target": _targets.size() - 1, "while_source": true, "while_tapped": true}})
		return true
	## "Switch target creature's power and toughness until end of turn." (Twisted Image, CR 613.4d)
	m = _match("^switch (target [a-z ,'-]+?)'s power and toughness until end of turn$", s)
	if m != null:
		var sw_t := _target(m.get_string(1))
		if sw_t < 0:
			return false
		_effects.append({"kind": "SWITCH_PT", "params": {"target": sw_t}})
		return true
	## "When ~ dies, put its counters on target creature you control." (Star Pupil, Essence Channeler-style): its last-known counters.
	m = _match("^put (?:its|~'s) counters on (target .+)$", s)
	if m != null and _self_it:
		var mc_t := _target(m.get_string(1))
		if mc_t < 0:
			return false
		_effects.append({"kind": "MOVE_COUNTERS", "params": {"target": mc_t, "name": "ALL"}})
		return true
	m = _match("^(?:(target creature) |it |that creature |that land |that permanent )?doesn't untap during its controller's next untap step$", s)
	if m != null:
		var fz := -1
		if m.get_string(1) != "":
			fz = _target(m.get_string(1))
		elif not _targets.is_empty():
			fz = _targets.size() - 1
		elif not _self_it:
			## "Whenever an opponent taps a land for mana, that land doesn't untap ...": the land that set the trigger off.
			_effects.append({"kind": "FREEZE", "params": {"trigger_object": true}})
			return true
		if fz < 0:
			return false
		_effects.append({"kind": "FREEZE", "params": {"target": fz}})
		return true
	## "If that creature would die this turn, exile it instead." / "If a creature dealt damage this way would die this turn, exile
	## it instead." (Magma Spray, Anger of the Gods): the replacement has to be in place before the damage (state-based actions
	## run as soon as damage is dealt), so it goes in front of the damage effect.
	m = _match("^if (?:that (?:creature|permanent|creature or planeswalker)|a creature dealt damage this way|a creature dealt damage this turn by ~) would die this turn, exile it instead$", s)
	if m != null and not _effects.is_empty():
		var last_fx: Dictionary = _effects[_effects.size() - 1]
		var lkind := str(last_fx.get("kind", ""))
		if lkind == "DEAL_DAMAGE_EACH":
			(last_fx["params"] as Dictionary)["exile_if_dies"] = true
			return true
		if not _targets.is_empty():
			var at := _effects.size() - 1 if lkind == "DEAL_DAMAGE" else _effects.size()
			_effects.insert(at, {"kind": "EXILE_IF_DIES", "params": {"target": _targets.size() - 1}})
			return true
	m = _match("^(target creature) has base power and toughness (\\d+)/(\\d+) until end of turn$", s)
	if m != null:
		var bt := _target(m.get_string(1))
		if bt < 0:
			return false
		_effects.append({"kind": "SET_CHARACTERISTICS", "params": {"target": bt, "power": int(m.get_string(2)), "toughness": int(m.get_string(3)), "duration": "END_OF_TURN"}})
		return true
	m = _match("^target (player|opponent) creates (a|an|one|two|three) (treasure|food|clue) tokens?$", s)
	if m != null:
		var cp := _target("target " + m.get_string(1).to_lower())
		if cp < 0:
			return false
		_effects.append({"kind": "CREATE_TOKEN", "params": {"token": m.get_string(3).to_lower(), "count": _num(m.get_string(2)), "for": "TARGET_PLAYER_%d" % cp}})
		return true
	m = _match("^(?:you may )?play (?:it|that card) this turn$", s)
	if m != null and not _effects.is_empty() and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) == "EXILE_TOP":
		((_effects[_effects.size() - 1] as Dictionary)["params"] as Dictionary)["may_play"] = "END_OF_TURN"
		return true
	m = _match("^(?:you )?draw (an|one|two|three) additional cards?$", s)
	if m != null:
		_effects.append({"kind": "DRAW", "params": {"n": _num(m.get_string(1)) if m.get_string(1) != "an" else 1}})
		return true
	m = _match("^(target creature) attacks this turn if able$", s)
	if m != null:
		var ma := _target(m.get_string(1))
		if ma < 0:
			return false
		_effects.append({"kind": "PUMP", "params": {"target": ma, "keywords": ["Must attack"], "duration": "END_OF_TURN"}})
		return true
	m = _match("^(target opponent|each opponent) loses that much life$", s)
	if m != null:
		if m.get_string(1).to_lower() == "each opponent":
			_effects.append({"kind": "LOSE_LIFE", "params": {"n": {"expr": "EVENT_AMOUNT"}, "who": "EACH_OPPONENT"}})
		else:
			var lt := _target("target opponent")
			if lt < 0:
				return false
			_effects.append({"kind": "LOSE_LIFE", "params": {"n": {"expr": "EVENT_AMOUNT"}, "target": lt}})
		return true
	if _match("^you gain that much life$", s) != null:
		_effects.append({"kind": "GAIN_LIFE", "params": {"n": {"expr": "EVENT_AMOUNT"}}})
		return true
	m = _match("^(?:you )?take (an|one|two|three) extra turns? after this one$", s)
	if m != null:
		_effects.append({"kind": "EXTRA_TURN", "params": {"n": _num(m.get_string(1)) if m.get_string(1) != "an" else 1}})
		return true
	if _match("^at the beginning of that turn's end step, you lose the game$", s) != null and not _effects.is_empty() \
			and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) == "EXTRA_TURN":
		((_effects[_effects.size() - 1] as Dictionary)["params"] as Dictionary)["lose"] = true
		return true
	if _match("^for each creature token you control, create a token that's a copy of that creature$", s) != null:
		_effects.append({"kind": "COPY_EACH", "params": {"query": {"controller": "SOURCE_CONTROLLER", "type": "creature", "token": true}}})
		return true
	if _match("^end the turn$", s) != null:
		_effects.append({"kind": "END_TURN", "params": {}})
		return true
	## "Target player takes an extra turn after this one." (Walk the Aeons, Time Walk's cousins, CR 500.7)
	m = _match("^(target player|target opponent) takes an extra turn after this one$", s)
	if m != null:
		var etp := _target(m.get_string(1))
		if etp < 0:
			return false
		_effects.append({"kind": "EXTRA_TURN", "params": {"n": 1, "who": "TARGET_%d" % etp}})
		return true
	m = _match("^you get ((?:\\{e\\})+)$", s)
	if m != null:
		_effects.append({"kind": "GET_ENERGY", "params": {"n": m.get_string(1).to_lower().count("{e}")}})
		return true
	m = _match("^you get (an|one|two|three) experience counters?$", s)
	if m != null:
		_effects.append({"kind": "GET_EXPERIENCE", "params": {"n": _num(m.get_string(1))}})
		return true
	m = _match("^(?:~|it) deals (\\d+) damage to you$", s)
	if m != null:
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": int(m.get_string(1)), "who": "CONTROLLER"}})
		return true
	if _match("^untap ~$", s) != null:
		_effects.append({"kind": "UNTAP", "params": {"self": true}})
		return true
	m = _match("^untap (another target .+)$", s)
	if m != null:
		var ut := _target(m.get_string(1))
		if ut < 0:
			return false
		_effects.append({"kind": "UNTAP", "params": {"target": ut}})
		return true
	m = _match("^put (target [a-z ]+?) on the bottom of its owner's library$", s)
	if m != null:
		var bt := _target(m.get_string(1))
		if bt < 0:
			return false
		_effects.append({"kind": "TUCK", "params": {"target": bt, "where": "bottom"}})
		return true
	m = _match("^it has \"(.+?)\\.?\"$", s)
	if m != null and not _effects.is_empty() and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) == "CREATE_TOKEN":
		var tp: Dictionary = (_effects[_effects.size() - 1] as Dictionary)["params"]
		var spec: Dictionary = tp.get("spec", {})
		if spec.is_empty():
			return false
		var trules: Array = spec.get("rules", [])
		trules.append(m.get_string(1) + ".")
		spec["rules"] = trules
		tp["spec"] = spec
		return true
	m = _match("^(?:you )?discard (?:all the cards in )?your hand, then draw that many cards( plus one)?$", s)
	if m != null:
		_effects.append({"kind": "DISCARD", "params": {"all": true}})
		_effects.append({"kind": "DRAW", "params": {"n": {"expr": "DISCARDED_COUNT", "add": 1 if m.get_string(1) != "" else 0}}})
		return true
	m = _match("^each player discards (a|one|two|three|\\d+) cards?$", s)
	if m != null:
		_effects.append({"kind": "DISCARD", "params": {"n": _num(m.get_string(1)), "who": "EACH_PLAYER"}})
		return true
	m = _match("^put (target [a-z ]+?) on top of its owner's library$", s)
	if m != null:
		var tk := _target(m.get_string(1))
		if tk < 0:
			return false
		_effects.append({"kind": "TUCK", "params": {"target": tk, "where": "top"}})
		return true
	m = _match("^(target (?:opponent|player)) exiles (a|an|one|two|three|\\d+) ([a-z' -]+?) (?:they|that player) controls?$", s)
	if m != null:
		var xq := _group_query(m.get_string(3))
		if xq.is_empty():
			return false
		var xp := _target(m.get_string(1))
		if xp < 0:
			return false
		_effects.append({"kind": "SACRIFICE", "params": {"n": _num(m.get_string(2)), "who": "TARGET_%d" % xp, "query": xq, "to": "EXILE"}})
		return true
	m = _match("^(target (?:opponent|player)) sacrifices (a|an|one|two|three|\\d+) ([a-z' -]+?)(?: of (?:their|his or her) choice)?$", s)
	if m != null:
		var sq := _group_query(m.get_string(3))
		if sq.is_empty():
			return false
		var sp := _target(m.get_string(1))
		if sp < 0:
			return false
		_effects.append({"kind": "SACRIFICE", "params": {"n": _num(m.get_string(2)), "who": "TARGET_%d" % sp, "query": sq}})
		return true
	m = _match("^destroy (target .+?) that was dealt damage this turn$", s)
	if m != null:
		var dd := _target(m.get_string(1))
		if dd < 0:
			return false
		var dtq: Dictionary = (_targets[dd] as Dictionary).get("query", {})
		dtq["damaged"] = true
		(_targets[dd] as Dictionary)["query"] = dtq
		_effects.append({"kind": "DESTROY", "params": {"target": dd}})
		return true
	m = _match("^(?:~|it) deals (\\d+|x) damage to each creature( without flying)? and each planeswalker( you don't control)?$", s)
	if m != null:
		var pq := {"type_any": ["creature", "planeswalker"]}
		if m.get_string(2) != "":
			pq["not_keyword"] = "Flying"
		if m.get_string(3) != "":
			pq["controller"] = "OPPONENT"
		_effects.append({"kind": "DEAL_DAMAGE_EACH", "params": {"n": _amt(m.get_string(1)), "query": pq}})
		return true
	if _match("^search your library for a card,(?: reveal it,)? then shuffle and put that card on top$", s) != null:
		_effects.append({"kind": "SEARCH_LIBRARY", "params": {"filter": {}, "n": 1, "to": "TOP"}})
		return true
	m = _match("^search your library for (?:a|an|one) ([a-z ,]+?) card, reveal it, then shuffle and put that card on top$", s)
	if m != null:
		var tf: Variant = _card_filter(m.get_string(1))
		if tf == null:
			return false
		_effects.append({"kind": "SEARCH_LIBRARY", "params": {"filter": tf, "n": 1, "to": "TOP"}})
		return true
	m = _match("^search your library for an? ([a-z]+) card and an? ([a-z]+) card, put them onto the battlefield( tapped)?, then shuffle$", s)
	if m != null:
		var f1: Variant = _card_filter(m.get_string(1))
		var f2: Variant = _card_filter(m.get_string(2))
		if f1 == null or f2 == null:
			return false
		_effects.append({"kind": "SEARCH_LIBRARY", "params": {"filters": [f1, f2], "n": 1, "to": "BATTLEFIELD", "tapped": m.get_string(3) != ""}})
		return true
	m = _match("^look at the top (a|one|two|three|four|five|six|seven|x|\\d+) cards? of your library, then put them back in any order$", s)
	if m != null:
		_effects.append({"kind": "REORDER_TOP", "params": {"n": _amt(m.get_string(1))}})
		return true
	if _match("^put (?:~|it) on top of its owner's library$", s) != null:
		_effects.append({"kind": "TUCK", "params": {"self": true, "where": "top"}})
		return true
	if _match("^put your commander into your hand from the command zone$", s) != null:
		_effects.append({"kind": "COMMANDER_TO_HAND", "params": {}})
		return true
	m = _match("^(target player) returns each commander they control from the battlefield to the command zone$", s)
	if m != null:
		var cv := _target(m.get_string(1))
		if cv < 0:
			return false
		_effects.append({"kind": "COMMANDERS_TO_COMMAND", "params": {"who": "TARGET_%d" % cv}})
		return true
	m = _match("^that (?:creature|permanent)'s controller creates (.+)$", s)
	if m != null:
		var before := _effects.size()
		if _try("create " + m.get_string(1)) and _effects.size() > before and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) == "CREATE_TOKEN":
			((_effects[_effects.size() - 1] as Dictionary)["params"] as Dictionary)["for"] = "TARGET_CONTROLLER"
			return true
		return false
	m = _match("^put (?:~|it) into (?:your|its owner's) library (second|third|fourth|fifth|sixth|seventh) from the top$", s)
	if m != null:
		_effects.append({"kind": "SELF_TO_LIBRARY", "params": {"from_top": {"second": 2, "third": 3, "fourth": 4, "fifth": 5, "sixth": 6, "seventh": 7}[m.get_string(1).to_lower()]}})
		return true
	m = _match("^remove (target attacking creature you control) from combat and untap it$", s)
	if m != null:
		var rc := _target("target creature you control")
		if rc < 0:
			return false
		_effects.append({"kind": "REMOVE_FROM_COMBAT", "params": {"target": rc}})
		return true
	## Gustcloak Runner: "Whenever ~ becomes blocked, you may untap it and remove it from combat." (the "you may" is asked by MAY)
	if _match("^untap (?:it|~) and remove (?:it|~) from combat$", s) != null and _self_it:
		_effects.append({"kind": "REMOVE_FROM_COMBAT", "params": {"target": "SELF"}})
		return true
	if _match("^(?:you )?discard any number of cards, then draw that many cards$", s) != null:
		_effects.append({"kind": "DISCARD_ANY_DRAW", "params": {}})
		return true
	## "Discard up to two cards, then draw that many cards." (Kinetic Augur)
	m = _match("^(?:you )?discard up to (one|two|three|four|\\d+) cards?, then draw that many cards$", s)
	if m != null:
		_effects.append({"kind": "DISCARD_ANY_DRAW", "params": {"most": _num(m.get_string(1))}})
		return true
	m = _match("^up to (two|three) target ([a-z' -]+?) each get (.+)$", s)
	if m != null:
		var nw: Array = m.get_string(2).split(" ", false)
		if not nw.is_empty() and str(nw[nw.size() - 1]).ends_with("s"):
			nw[nw.size() - 1] = _singular_type(str(nw[nw.size() - 1])).to_lower()
			var single_each := "up to one target " + " ".join(PackedStringArray(nw)) + " gets " + m.get_string(3)
			var te0 := _targets.size()
			var ee0 := _effects.size()
			var each_ok := true
			for _k in _num(m.get_string(1)):
				if not _try(single_each):
					each_ok = false
					break
			if each_ok:
				return true
			_targets.resize(te0)
			_effects.resize(ee0)
			return false
	m = _match("^(.+?) get ([+-]\\d+)/([+-]\\d+) until end of turn$", s)
	if m != null and not m.get_string(1).to_lower().begins_with("target"):
		var gq := _event_subject(m.get_string(1).to_lower().trim_prefix("all ").trim_prefix("each "), false)
		if gq.is_empty() or not str(gq.get("type", "")) == "creature":
			return false
		_effects.append({"kind": "PUMP", "params": {"each": gq, "power": int(m.get_string(2)), "toughness": int(m.get_string(3)), "duration": "END_OF_TURN"}})
		return true
	## "Permanents you control gain indestructible until end of turn." / "Other creatures you control gain haste until end of turn."
	## / "Artifact creatures you control get +1/+1 and gain flying until end of turn.": any group the subject grammar knows.
	m = _match("^(.+?) (?:get ([+-]\\d+)/([+-]\\d+) and )?gain ([a-z ,]+) until end of turn$", s)
	if m != null:
		var gsub := m.get_string(1).to_lower().trim_prefix("all ")
		if gsub.begins_with("target") or gsub.begins_with("~") or gsub.begins_with("you") or gsub.contains(" and ") or gsub in ["they", "it", "those creatures", "that creature"]:
			return false
		## ("Other creatures you control": "other" is not a creature type - everything but the source)
		var g_other := gsub.begins_with("other ")
		var gsing := _singular_rest(gsub.trim_prefix("other "))
		var gq2 := _event_subject(gsing, false) if gsing != "" else {}
		var gkw := _keywords(m.get_string(4))
		if gq2.is_empty() or gkw.is_empty():
			return false
		if g_other:
			gq2["other"] = true
		var gparams := {"each": gq2, "keywords": gkw, "duration": "END_OF_TURN"}
		if m.get_string(2) != "":
			if str(gq2.get("type", "")) != "creature":
				return false
			gparams["power"] = int(m.get_string(2))
			gparams["toughness"] = int(m.get_string(3))
		_effects.append({"kind": "PUMP", "params": gparams})
		return true
	return false


func _sentence(s: String) -> bool:
	var m: RegExMatch
	if _precon_sentence(s):
		return true

	# --- Cards that need their own effects (see engine/abilities/card_effects.gd) ---
	m = _match("^(target creature you control) deals damage equal to its power to each other creature and each opponent$", s)
	if m != null:
		var ci_slot := _target(m.get_string(1))
		if ci_slot < 0:
			return false
		_effects.append({"kind": "POWER_DAMAGE_EACH", "params": {"source": ci_slot}})
		return true
	m = _match("^(?:you )?draw cards equal to the greatest power among (non-human )?creatures you control$", s)
	if m != null:
		var gq := {"controller": "SOURCE_CONTROLLER", "type": "creature"}
		if m.get_string(1) != "":
			gq["not_subtype"] = "Human"
		_effects.append({"kind": "DRAW", "params": {"n": {"expr": "GREATEST_POWER", "query": gq}}})
		return true
	m = _match("^cast a spell with mana value (\\d+) or less from your hand without paying its mana cost$", s)
	if m != null:
		_effects.append({"kind": "CAST_FREE_FROM_HAND", "params": {"max_mv": int(m.get_string(1))}})
		return true
	## (hybrid symbols too: "you may pay {1}{B/G}" — Aphelia; paid like a hybrid mana cost, CR 107.4e)
	m = _match("^pay (\\{(?:[0-9WUBRGCX]+|[WUBRG2]/[WUBRG])\\}(?:\\{(?:[0-9WUBRGCX]+|[WUBRG2]/[WUBRG])\\})*)$", s)
	if m != null:
		_pay_links += 1
		var popt := {"cost": m.get_string(1).to_upper(), "link": "paid_%d" % _pay_links}
		## "Then you may pay {X}, where X is the number of +1/+1 counters on it." (Primordial Ooze): X is set, not chosen.
		if m.get_string(1).to_upper().contains("{X}") and _x_override != null:
			popt["x"] = _x_override
		_effects.append({"kind": "PAY_OPTIONAL", "params": popt})
		return true
	## "You may tap another untapped Citizen you control. If you do, ..." (Civil Servant, Gravelgill Scoundrel): tapping is the
	## payment (PAY_OPTIONAL tap_own); only inside "you may" (_may_body).
	m = _match("^tap (?:another|an|a) untapped ([a-z -]+?) you control$", s)
	if m != null and _may_body:
		var toq := _event_subject(m.get_string(1).to_lower(), false)
		if toq.is_empty():
			return false
		_pay_links += 1
		_effects.append({"kind": "PAY_OPTIONAL", "params": {"cost": "", "link": "paid_%d" % _pay_links, "tap_own": toq}})
		return true
	# Energy (CR 107.14) or life as the optional payment: "you may pay {E}{E}. If you do, ...".
	m = _match("^pay ((?:\\{e\\})+|(\\d+|x) life)$", s)
	if m != null:
		_pay_links += 1
		var pparams := {"cost": m.get_string(1).to_upper(), "link": "paid_%d" % _pay_links}
		if m.get_string(2) != "":
			pparams["life"] = _num(m.get_string(2))
		else:
			pparams["energy"] = m.get_string(1).to_lower().count("{e}")
		_effects.append({"kind": "PAY_OPTIONAL", "params": pparams})
		return true
	m = _match("^(?:if you do|when you do), (.+)$", s)
	if m != null and _pay_links > 0:
		var pe := _effects.size()
		if not _clause(m.get_string(1)):
			return false
		for i3 in range(pe, _effects.size()):
			((_effects[i3] as Dictionary)["params"] as Dictionary)["if_link"] = "paid_%d" % _pay_links
		return true
	m = _match("^(target creature(?: with power \\d+ or (?:less|greater))?) can't be blocked this turn$", s)
	if m != null:
		var ub := _target(m.get_string(1))
		if ub < 0:
			return false
		_effects.append({"kind": "PUMP", "params": {"target": ub, "keywords": ["Unblockable"], "duration": "END_OF_TURN"}})
		return true
	m = _match("^((?:another )?target .+?) gets \\+x/\\+0 and gains ([a-z ,]+) until end of turn$", s)
	if m != null:
		var xk := _keywords(m.get_string(2))
		var xs := _target(m.get_string(1))
		if xk.is_empty() or xs < 0:
			return false
		_effects.append({"kind": "PUMP", "params": {"target": xs, "power": {"expr": "X"}, "toughness": 0, "keywords": xk, "duration": "END_OF_TURN"}})
		return true
	m = _match("^search your library for up to two basic land cards that share a land type, put them onto the battlefield tapped(?:, then shuffle)?$", s)
	if m != null:
		_effects.append({"kind": "SEARCH_LIBRARY", "params": {"filter": {"basic_land": true}, "n": 2, "to": "BATTLEFIELD", "tapped": true, "same_type": true}})
		return true
	m = _match("^~ gains your choice of ([a-z]+), ([a-z]+), or ([a-z]+) until end of turn$", s)
	if m != null:
		var opts: Array = []
		for gi in [1, 2, 3]:
			var w := m.get_string(gi).to_lower()
			if not w in KEYWORDS:
				return false
			opts.append(_cap(w))
		_effects.append({"kind": "GAIN_KEYWORD_CHOICE", "params": {"options": opts}})
		return true
	m = _match("^return target creature card of the chosen type from your graveyard to the battlefield with a finality counter on it$", s)
	if m != null:
		var fi := _targets.size()
		_targets.append({"id": fi, "kind": "CARD_IN_ZONE", "count": 1, "query": {"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER", "type": "creature", "subtype": "$chosen"}})
		_effects.append({"kind": "RETURN_FROM_GRAVEYARD", "params": {"target": fi, "to": "BATTLEFIELD", "finality": true}})
		return true
	m = _match("^(another target creature you control) gains haste and gets \\+x/\\+x until end of turn, where x is that creature's power$", s)
	if m != null:
		var xs2 := _target(m.get_string(1))
		if xs2 < 0:
			return false
		_effects.append({"kind": "PUMP", "params": {"target": xs2, "power": {"expr": "TARGET_POWER", "target": xs2}, "toughness": {"expr": "TARGET_POWER", "target": xs2}, "keywords": ["Haste"], "duration": "END_OF_TURN"}})
		return true
	## "~ becomes a copy of target artifact, creature, enchantment, or land until end of turn."
	m = _match("^(?:~|it) becomes a copy of target ([a-z, ]+?) until end of turn$", s)
	if m != null:
		var ctypes: Array = []
		for w in m.get_string(1).replace(", or ", ",").replace(" or ", ",").replace(", ", ",").split(","):
			var tw := str(w).strip_edges().to_lower()
			if tw in ["artifact", "creature", "enchantment", "land", "planeswalker"]:
				ctypes.append(tw)
			else:
				return false
		var cslot := _add_target("PERMANENT", {"type_any": ctypes})
		if cslot < 0:
			return false
		_effects.append({"kind": "BECOME_COPY", "params": {"target": cslot, "duration": "END_OF_TURN"}})
		return true
	m = _match("^have it become a copy of (another target .+?), except its name is ~ and it has this ability$", s)
	if m != null:
		var cs := _target(m.get_string(1))
		if cs < 0:
			return false
		_effects.append({"kind": "BECOME_COPY", "params": {"target": cs}})
		return true
	m = _match("^(?:~|it) deals that much damage to any target that isn't an? ([a-z]+)$", s)
	if m != null:
		var nd := _add_target("ANY_TARGET", {"not_subtype": _cap(m.get_string(1))})
		if nd < 0:
			return false
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": {"expr": "EVENT_AMOUNT"}, "target": nd, "from_trigger_object": true}})
		return true
	if _match("^(?:you )?sacrifice (?:~|it)$", s) != null:
		_effects.append({"kind": "SACRIFICE", "params": {"self": true}})
		return true
	# "You may play an additional land this turn." / "Put that many +1/+1 counters on each creature you control."
	if _match("^(?:you may )?play an additional land this turn$", s) != null:
		_effects.append({"kind": "EXTRA_LAND", "params": {"n": 1}})
		return true
	if _match("^put that many \\+1/\\+1 counters on each creature you control$", s) != null:
		_effects.append({"kind": "PUT_COUNTER", "params": {"name": "+1/+1", "n": {"expr": "EVENT_AMOUNT"}, "each": {"controller": "SOURCE_CONTROLLER", "type": "creature"}}})
		return true
	# "If you do, you gain 4 life." after a mandatory action ("exile it. If you do, ..."): it simply follows.
	m = _match("^if you do, (.+)$", s)
	if m != null and _pay_links == 0 and not _effects.is_empty():
		return _clause(m.get_string(1))
	# Thirst for Knowledge: "Discard two cards unless you discard an artifact card."
	m = _match("^you discard (a|an|one|two|three|\\d+) cards? unless you discard an? ([a-z]+) card$", s)
	if m != null:
		_effects.append({"kind": "DISCARD_ALT", "params": {"n": _num(m.get_string(1)), "unless_type": m.get_string(2).to_lower()}})
		return true
	# Master Transmuter: "You may put an artifact card from your hand onto the battlefield."
	m = _match("^put (?:a|an) ([a-z' -]+?) card from your hand onto the battlefield( tapped)?$", s)
	if m != null:
		var hq: Variant = _card_filter(m.get_string(1))
		if hq == null:
			return false
		_effects.append({"kind": "PUT_FROM_HAND", "params": {"query": hq, "optional": true, "tapped": m.get_string(2) != ""}})
		return true
	# "~ deals 2 damage to that player unless they sacrifice a creature of their choice." (Mogis, God of Slaughter)
	m = _match("^(?:~|it) deals (\\d+) damage to that player unless they sacrifice (?:a|an) ([a-z' -]+?)(?: of their choice)?$", s)
	if m != null:
		var usq := _group_query(m.get_string(2))
		if usq.is_empty():
			return false
		_effects.append({"kind": "UNLESS_SAC", "params": {"who": "TRIGGER_PLAYER", "query": usq, "n": int(m.get_string(1))}})
		return true
	# Enchanter's Bane: "target enchantment deals damage equal to its mana value to its controller unless that player sacrifices it."
	m = _match("^(target .+?) deals damage equal to its mana value to its controller unless that player sacrifices it$", s)
	if m != null:
		var ebs := _target(m.get_string(1))
		if ebs < 0:
			return false
		_effects.append({"kind": "UNLESS_SAC", "params": {"who": "CONTROLLER_OF_TARGET_%d" % ebs, "sac_target": ebs, "n": {"expr": "TARGET_MV", "target": ebs}}})
		return true
	# "Target player draws two cards and loses 2 life." (Sign in Blood): one chosen player for both halves.
	m = _match("^target player draws (a|an|one|two|three|four|five|\\d+) cards? and loses (\\d+) life$", s)
	if m != null:
		var dl := _add_target("PLAYER", {})
		if dl < 0:
			return false
		_effects.append({"kind": "DRAW", "params": {"n": _num(m.get_string(1)), "who": "TARGET_%d" % dl}})
		_effects.append({"kind": "LOSE_LIFE", "params": {"n": int(m.get_string(2)), "who": "TARGET_%d" % dl}})
		return true
	# "If it's an Angel, put two +1/+1 counters on it." (Defy Death: the card that just came back)
	m = _match("^if it's an? ([a-z]+), put (a|an|one|two|three|\\d+) \\+1/\\+1 counters? on it$", s)
	if m != null and not _effects.is_empty():
		_effects.append({"kind": "PUT_COUNTER", "params": {"name": "+1/+1", "n": _num(m.get_string(2)), "moved": true, "if_moved_subtype": _cap(m.get_string(1))}})
		return true
	# "Whenever you discard a card, you may exile that card from your graveyard."
	if _match("^exile that card from your graveyard$", s) != null:
		_effects.append({"kind": "EXILE_CARD", "params": {"target": "TRIGGER_OBJECT"}})
		return true
	# Zul Ashur: "You may cast target Zombie creature card from your graveyard this turn."
	m = _match("^(?:you may )?cast target (?:([a-z]+) )?(creature|artifact|enchantment|instant|sorcery|planeswalker) card from your graveyard this turn$", s)
	if m != null:
		var pq := {"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER", "type": m.get_string(2).to_lower()}
		if m.get_string(1) != "":
			pq["subtype"] = _cap(m.get_string(1))
		var pslot := _targets.size()
		if pslot >= 3:
			return false
		_targets.append({"id": pslot, "kind": "CARD_IN_ZONE", "count": 1, "query": pq})
		_effects.append({"kind": "PERMIT_GRAVEYARD_CAST", "params": {"target": pslot}})
		return true
	# Cemetery Recruitment: "If it's a Zombie card, draw a card." (the card that just went back to your hand)
	m = _match("^if it's an? ([a-z]+) card, (draw a card|you gain (\\d+) life)$", s)
	if m != null and not _effects.is_empty():
		if m.get_string(2) == "draw a card":
			_effects.append({"kind": "DRAW", "params": {"n": 1, "if_moved_subtype": _cap(m.get_string(1))}})
		else:
			_effects.append({"kind": "GAIN_LIFE", "params": {"n": int(m.get_string(3)), "if_moved_subtype": _cap(m.get_string(1))}})
		return true
	# "Exile up to two target artifacts and/or enchantments." (Angel of the Ruins): one optional slot per target.
	m = _match("^(destroy|exile) up to (two|three) target (.+)$", s)
	if m != null:
		var uphrase := m.get_string(3).to_lower().replace(" and/or ", " or ")
		var uwords: Array = []
		for part in uphrase.split(" ", false):
			var uw := str(part)
			uwords.append(_singular_type(uw).to_lower() if uw.ends_with("s") and not uw.ends_with("ss") else uw)
		var ok_up := true
		var slots: Array = []
		for _i in _num(m.get_string(2)):
			var us2 := _target("up to one target " + " ".join(PackedStringArray(uwords)))
			if us2 < 0:
				ok_up = false
				break
			slots.append(us2)
		if not ok_up:
			return false
		for sl in slots:
			if m.get_string(1).to_lower() == "destroy":
				_effects.append({"kind": "DESTROY", "params": {"target": sl}})
			else:
				_effects.append({"kind": "MOVE_ZONE", "params": {"target": sl, "to": "EXILE"}})
		return true
	# "You and target opponent each draw three cards." (Secret Rendezvous) / Cut a Deal.
	m = _match("^you and target opponent each draw (a|an|one|two|three|four|five|\\d+) cards?$", s)
	if m != null:
		var rs := _add_target("PLAYER", {"opponent": true})
		if rs < 0:
			return false
		_effects.append({"kind": "DRAW", "params": {"n": _num(m.get_string(1))}})
		_effects.append({"kind": "DRAW", "params": {"n": _num(m.get_string(1)), "who": "TARGET_%d" % rs}})
		return true
	if _match("^each opponent draws a card, then you draw a card for each opponent who drew a card this way$", s) != null:
		_effects.append({"kind": "DRAW", "params": {"n": 1, "who": "EACH_OPPONENT"}})
		_effects.append({"kind": "DRAW", "params": {"n": {"expr": "OPPONENTS"}}})
		return true
	# "you gain that much life" (Metropolis Reformer: after being dealt damage).
	if _match("^you gain that much life$", s) != null:
		_effects.append({"kind": "GAIN_LIFE", "params": {"n": {"expr": "EVENT_AMOUNT"}}})
		return true
	# Each player: "each player draws a card and loses 1 life" (Stormfist Crusader).
	# "Each player draws a card, then discards a card." (Geier Reach Sanitarium)
	m = _match("^each player draws (a|an|one|two|three|\\d+) cards?, then discards (a|an|one|two|three|\\d+) cards?$", s)
	if m != null:
		_effects.append({"kind": "DRAW", "params": {"n": _num(m.get_string(1)), "who": "EACH_PLAYER"}})
		_effects.append({"kind": "DISCARD", "params": {"n": _num(m.get_string(2)), "who": "EACH_PLAYER"}})
		return true
	# "Defending player sacrifices a creature of their choice." (Nefarox) / "That player sacrifices a creature." (the player the
	# trigger is about)
	m = _match("^(defending player|that player) sacrifices (a|an|one|two|three|\\d+) ([a-z' -]+?)(?: of their choice)?$", s)
	if m != null:
		var tsq := _group_query(m.get_string(3))
		if tsq.is_empty():
			return false
		var tsw := "DEFENDER" if m.get_string(1).to_lower() == "defending player" else _that_player_who()
		_effects.append({"kind": "SACRIFICE", "params": {"n": _num(m.get_string(2)), "who": tsw, "query": tsq}})
		return true
	# "Each player sacrifices a creature of their choice." / "Each other player sacrifices six creatures."
	m = _match("^each (player|other player|opponent) sacrifices (a|an|one|two|three|four|five|six|seven|\\d+) ([a-z' -]+?)(?: of their choice)?$", s)
	if m != null:
		var esq := _group_query(m.get_string(3))
		if esq.is_empty():
			return false
		_effects.append({"kind": "SACRIFICE", "params": {"n": _num(m.get_string(2)), "who": "EACH_PLAYER" if m.get_string(1) == "player" else "EACH_OPPONENT", "query": esq}})
		return true
	# "All creatures get -1/-1 until end of turn for each Swamp you control." (Mutilate)
	## "All creatures get -X/-X until end of turn." (Toxic Deluge: X from the life paid)
	m = _match("^(?:all|each) creatures get ([+-])x/([+-])x until end of turn$", s)
	if m != null and _x_override == null:
		_effects.append({"kind": "PUMP", "params": {"each": {"type": "creature"}, "duration": "END_OF_TURN",
			"power": {"expr": "X", "mult": -1 if m.get_string(1) == "-" else 1}, "toughness": {"expr": "X", "mult": -1 if m.get_string(2) == "-" else 1}}})
		return true
	## "Each other player loses X life." (Bond of Agony) / "Each opponent loses X life."
	m = _match("^each (other player|opponent) loses x life$", s)
	if m != null:
		_effects.append({"kind": "LOSE_LIFE", "params": {"n": _x_override if _x_override != null else {"expr": "X"}, "who": "EACH_OPPONENT"}})
		return true
	m = _match("^(?:all|each) creatures get ([+-]\\d+)/([+-]\\d+) until end of turn for each (.+)$", s)
	if m != null:
		var mce: Variant = _count_expr(m.get_string(3))
		if mce != null and (mce as Dictionary).has("query"):
			var mq: Dictionary = (mce as Dictionary)["query"]
			var pw := {"query": mq, "mult": int(m.get_string(1))}
			var tg := {"query": mq, "mult": int(m.get_string(2))}
			_effects.append({"kind": "PUMP", "params": {"each": {"type": "creature"}, "power": pw, "toughness": tg, "duration": "END_OF_TURN"}})
			return true
	m = _match("^each player draws (a|an|one|two|three|four|five|six|seven|eight|nine|ten|\\d+|x) cards?(?: and loses (\\d+) life)?$", s)
	if m != null:
		## ("Each player draws X cards." (Fascination): X as it was cast, or the "where X is" amount)
		var epn: Variant = ((_x_override if _x_override != null else {"expr": "X"}) if m.get_string(1).to_lower() == "x" else _num(m.get_string(1)))
		_effects.append({"kind": "DRAW", "params": {"n": epn, "who": "EACH_PLAYER"}})
		if m.get_string(2) != "":
			_effects.append({"kind": "LOSE_LIFE", "params": {"n": int(m.get_string(2)), "who": "EACH_PLAYER"}})
		return true
	## "Each opponent creates a 1/1 white Human creature token." (Slaughter Specialist): the token sentence, made by each opponent.
	m = _match("^each opponent creates (.+)$", s)
	if m != null:
		var oc0 := _effects.size()
		var oct0 := _targets.size()
		if _try("create " + m.get_string(1)):
			var made := 0
			for oci in range(oc0, _effects.size()):
				if str((_effects[oci] as Dictionary).get("kind", "")) == "CREATE_TOKEN":
					((_effects[oci] as Dictionary)["params"] as Dictionary)["for"] = "EACH_OPPONENT"
					made += 1
			if made > 0:
				return true
		_effects.resize(oc0)
		_targets.resize(oct0)
		return false
	## "Each opponent gains 10 life." (Aria of Flame)
	m = _match("^each opponent gains (\\d+|x) life$", s)
	if m != null:
		_effects.append({"kind": "GAIN_LIFE", "params": {"n": _amt(m.get_string(1)), "who": "EACH_OPPONENT"}})
		return true
	## "You and that player each draw that many cards." (after the rewrite: X = the combat damage dealt)
	m = _match("^you and that player each draw (x|a|one|two|three|\\d+) cards?$", s)
	if m != null:
		var ydn: Variant = _amt(m.get_string(1)) if m.get_string(1).to_lower() == "x" else _num(m.get_string(1))
		_effects.append({"kind": "DRAW", "params": {"n": ydn}})
		_effects.append({"kind": "DRAW", "params": {"n": ydn, "who": "TRIGGER_PLAYER"}})
		return true
	## "Shuffle the cards from your hand into your library, then draw that many cards." (Whirlpool Rider)
	if _match("^(?:you )?shuffle (?:the cards from )?your hand into your library, then draw that many cards$", s) != null:
		_effects.append({"kind": "SHUFFLE_HAND_DRAW", "params": {}})
		return true
	## "Each player gains 2 life." / "Each player mills X cards." (modes of the Confluences and Charms)
	m = _match("^each player (gains (\\d+|x) life|mills (x|twice x) cards)$", s)
	if m != null:
		var xv: Variant = _x_override if _x_override != null else {"expr": "X"}
		if m.get_string(1).to_lower().begins_with("gains"):
			_effects.append({"kind": "GAIN_LIFE", "params": {"n": xv if m.get_string(2).to_lower() == "x" else int(m.get_string(2)), "who": "EACH_PLAYER"}})
		else:
			if m.get_string(3).to_lower() == "twice x":
				xv = {"expr": "X", "mult": 2} if _x_override == null else null
				if xv == null:
					return false
			_effects.append({"kind": "MILL", "params": {"n": xv, "who": "EACH_PLAYER"}})
		return true
	# "That player draws an additional card" (Spiteful Visions), "they lose 1 life", "that player loses 3 life".
	m = _match("^(?:that player|they) draws? (a|an|one|two|three|\\d+) cards?$", s)
	if m != null and m.get_string(1) != "an additional":
		_effects.append({"kind": "DRAW", "params": {"n": _num(m.get_string(1)), "who": "TRIGGER_PLAYER"}})
		return true
	m = _match("^(?:that player|they) draws? an additional card$", s)
	if m != null:
		_effects.append({"kind": "DRAW", "params": {"n": 1, "who": "TRIGGER_PLAYER"}})
		return true
	## "That player mills two cards." / "... discards a card." (also "that many": x from the event)
	m = _match("^(?:that player|they) (mills?|discards?) (a|an|one|two|three|four|\\d+|x) cards?$", s)
	if m != null:
		var tpn: Variant = (_x_override if _x_override != null else {"expr": "X"}) if m.get_string(2).to_lower() == "x" else _num(m.get_string(2))
		_effects.append({"kind": "MILL" if m.get_string(1).to_lower().begins_with("mill") else "DISCARD", "params": {"n": tpn, "who": _that_player_who()}})
		return true
	m = _match("^(?:that player|they) loses? (\\d+) life$", s)
	if m != null:
		_effects.append({"kind": "LOSE_LIFE", "params": {"n": int(m.get_string(1)), "who": "TARGET_CONTROLLER" if not _targets.is_empty() else "TRIGGER_PLAYER"}})
		return true
	# "Destroy target creature. You lose life equal to that permanent's mana value." (Feed the Swarm)
	m = _match("^you lose life equal to that (?:permanent|creature)'s mana value$", s)
	if m != null and not _targets.is_empty():
		_effects.append({"kind": "LOSE_LIFE", "params": {"n": {"expr": "TARGET_MV", "target": _targets.size() - 1}, "who": "CONTROLLER"}})
		return true
	# "~ deals that much damage to target opponent" (Brash Taunter), "deals 1 damage to that creature's controller".
	m = _match("^(?:~|it) deals that much damage to (target .+)$", s)
	if m != null:
		var tm := _target(m.get_string(1))
		if tm < 0:
			return false
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": {"expr": "EVENT_AMOUNT"}, "target": tm}})
		return true
	m = _match("^(?:~|it) deals (\\d+) damage to that (?:creature's controller|permanent's controller)$", s)
	if m != null:
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": int(m.get_string(1)), "who": "TRIGGER_PLAYER"}})
		return true
	## Volcanic Vision: the mana value of the card just returned (the last target chosen).
	m = _match("^(?:~|it) deals damage equal to that card's mana value to (.+)$", s)
	if m != null and not _targets.is_empty():
		return _damage({"expr": "TARGET_MV", "target": _targets.size() - 1}, m.get_string(1))
	m = _match("^(?:~|it) deals damage equal to that spell's mana value to (.+)$", s)
	if m != null:
		## Vial Smasher the Fierce: the opponent picked at random (its planeswalkers are not chosen as the target).
		if m.get_string(1).to_lower() == "that player or a planeswalker that player controls":
			_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": {"expr": "SPELL_MV"}, "who": "CHOSEN_OPPONENT"}})
			return true
		return _damage({"expr": "SPELL_MV"}, m.get_string(1))
	if _match("^choose an opponent at random$", s) != null:
		_effects.append({"kind": "CHOOSE_RANDOM_OPPONENT", "params": {}})
		return true
	# Gray Merchant: "each opponent loses X life" / "you gain life equal to the life lost this way".
	m = _match("^each opponent loses (\\d+|x) life$", s)
	if m != null:
		_effects.append({"kind": "LOSE_LIFE", "params": {"n": _amt(m.get_string(1)), "who": "EACH_OPPONENT"}})
		return true
	if _match("^you gain life equal to the life lost this way$", s) != null:
		_effects.append({"kind": "GAIN_LIFE", "params": {"n": {"expr": "LIFE_LOST"}}})
		return true
	m = _match("^(?:~|it) deals damage equal to its power to that player$", s)
	if m != null:
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": {"expr": "SELF_POWER"}, "who": "TRIGGER_PLAYER"}})
		return true
	m = _match("^(?:~|it) deals (\\d+|x) damage to that player$", s)
	if m != null and (m.get_string(1).to_lower() != "x" or _x_override != null):
		var tpn: Variant = _x_override if m.get_string(1).to_lower() == "x" else int(m.get_string(1))
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": tpn, "who": "TRIGGER_PLAYER"}})
		return true
	m = _match("^that player (loses|discards|mills) (\\d+|a|one|two|three) (?:life|cards?)$", s)
	if m != null:
		var tn := _num(m.get_string(2))
		match m.get_string(1).to_lower():
			"loses":
				_effects.append({"kind": "LOSE_LIFE", "params": {"n": tn, "who": "TRIGGER_PLAYER"}})
			"discards":
				_effects.append({"kind": "DISCARD", "params": {"n": tn, "who": "TRIGGER_PLAYER"}})
			_:
				_effects.append({"kind": "MILL", "params": {"n": tn, "who": "TRIGGER_PLAYER"}})
		return true
	m = _match("^(?:~|it) deals (\\d+) damage to it$", s)
	if m != null:
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": int(m.get_string(1)), "trigger_object": true}})
		return true
	m = _match("^if a ([a-z]+) is dealt damage this way, ~ gets ([+-]\\d+)/([+-]\\d+) until end of turn$", s)
	if m != null:
		_effects.append({"kind": "PUMP", "params": {"self": true, "power": int(m.get_string(2)), "toughness": int(m.get_string(3)), "duration": "END_OF_TURN", "if_trigger_subtype": _cap(m.get_string(1))}})
		return true
	m = _match("^(?:you may )?exile target card from a graveyard$", s)
	if m != null:
		var gs := _targets.size()
		_targets.append({"id": gs, "kind": "CARD_IN_ZONE", "count": 1, "optional": true, "query": {"zone": "GRAVEYARD"}})
		_effects.append({"kind": "EXILE_CARD", "params": {"target": gs}})
		return true
	m = _match("^if an? (creature|noncreature) card is exiled this way, (.+)$", s)
	if m != null:
		var ge := _effects.size()
		if not _clause(m.get_string(2)):
			return false
		for i4 in range(ge, _effects.size()):
			((_effects[i4] as Dictionary)["params"] as Dictionary)["if_exiled_creature" if m.get_string(1).to_lower() == "creature" else "if_exiled_noncreature"] = true
		return true
	m = _match("^put target card with mana value x exiled with ~ into its owner's graveyard$", s)
	if m != null:
		_effects.append({"kind": "GRAVEYARD_EXILED_WITH", "params": {}})
		return true
	m = _match("^you gain x life$", s)
	if m != null:
		_effects.append({"kind": "GAIN_LIFE", "params": {"n": _amt("x")}})
		return true
	m = _match("^create an? x/x ([a-z ]+?) ([a-z ]+?) creature token with ([a-z]+), where x is the amount of damage those creatures dealt to that player$", s)
	if m != null:
		var colors1 := m.get_string(1).to_lower()
		if not COLOR_LETTERS.has(colors1):
			return false
		var subs1: Array = []
		for w2 in m.get_string(2).split(" ", false):
			subs1.append(_cap(w2))
		var kw1 := _keywords(m.get_string(3))
		if kw1.is_empty():
			return false
		_effects.append({"kind": "CREATE_TOKEN", "params": {"count": 1, "pt_x": true, "spec": {"p": "0", "t": "0", "colors": [COLOR_LETTERS[colors1]], "subtypes": subs1, "keywords": kw1, "artifact": false}}})
		return true

	m = _match("^creatures you control gain lifelink, indestructible, and protection from each color until end of turn$", s)
	if m != null:
		_effects.append({"kind": "PUMP", "params": {"each": {"controller": "SOURCE_CONTROLLER", "type": "creature"},
			"keywords": ["Lifelink", "Indestructible", "Protection from white", "Protection from blue", "Protection from black", "Protection from red", "Protection from green"], "duration": "END_OF_TURN"}})
		return true
	m = _match("^non-human creatures you control get ([+-]\\d+)/([+-]\\d+) until end of turn$", s)
	if m != null:
		_effects.append({"kind": "PUMP", "params": {"each": {"controller": "SOURCE_CONTROLLER", "type": "creature", "not_subtype": "Human"},
			"power": int(m.get_string(1)), "toughness": int(m.get_string(2)), "duration": "END_OF_TURN"}})
		return true


	# Keyword actions as sentences: investigate, proliferate, explore, amass, bolster, populate.
	if _match("^investigate once for each opponent who has more cards in hand than you$", s) != null:
		_effects.append({"kind": "CREATE_TOKEN", "params": {"token": "clue", "count": {"expr": "OPP_MORE_HAND"}}})
		return true
	if _match("^investigate$", s) != null:
		_effects.append({"kind": "CREATE_TOKEN", "params": {"token": "clue", "count": 1}})
		return true
	## "Investigate twice." / "... three times." (CR 701.36)
	m = _match("^investigate (twice|three times|x times)$", s)
	if m != null:
		var ivn: Variant = 2 if m.get_string(1) == "twice" else (3 if m.get_string(1) == "three times" else (_x_override if _x_override != null else {"expr": "X"}))
		_effects.append({"kind": "CREATE_TOKEN", "params": {"token": "clue", "count": ivn}})
		return true
	## "Prevent all combat damage that would be dealt by target creature this turn." (Horn of Deafening)
	m = _match("^prevent all (combat )?damage that would be dealt by (target [a-z ,'-]+?) this turn$", s)
	if m != null:
		var pdb := _target(m.get_string(2))
		if pdb < 0:
			return false
		_effects.append({"kind": "PREVENT", "params": {"to": "FROM_TARGET_%d" % pdb, "combat_only": m.get_string(1) != ""}})
		return true
	## "You skip your next turn." (Wormfang Manta, Lethal Vapors-style)
	if _match("^you skip your next turn$", s) != null:
		_effects.append({"kind": "SKIP_TURN", "params": {}})
		return true
	if _match("^proliferate$", s) != null:
		_effects.append({"kind": "PROLIFERATE", "params": {}})
		return true
	if _match("^(?:~|it) explores$|^explore$", s) != null:
		_effects.append({"kind": "EXPLORE", "params": {}})
		return true
	m = _match("^(target creature you control) explores$", s)
	if m != null:
		var xs := _target(m.get_string(1))
		if xs < 0:
			return false
		_effects.append({"kind": "EXPLORE", "params": {"target": xs}})
		return true
	m = _match("^amass (?:[a-z]+ )?(\\d+)$", s)
	if m != null:
		_effects.append({"kind": "AMASS", "params": {"n": int(m.get_string(1))}})
		return true
	m = _match("^bolster (\\d+)$", s)
	if m != null:
		_effects.append({"kind": "BOLSTER", "params": {"n": int(m.get_string(1))}})
		return true
	if _match("^populate$", s) != null:
		_effects.append({"kind": "POPULATE", "params": {}})
		return true
	# Keyword actions: connive, adapt, learn, incubate, support, manifest, cloak, suspect, goad, fateseal.
	if _match("^(?:~|it) connives$|^connive$", s) != null:
		_effects.append({"kind": "CONNIVE", "params": {"n": 1, "self": true}})
		return true
	m = _match("^(target [a-z ]+?) connives$", s)
	if m != null:
		var cslot := _target(m.get_string(1))
		if cslot < 0:
			return false
		_effects.append({"kind": "CONNIVE", "params": {"n": 1, "target": cslot}})
		return true
	m = _match("^adapt (\\d+)$", s)
	if m != null:
		_effects.append({"kind": "ADAPT", "params": {"n": int(m.get_string(1))}})
		return true
	if _match("^learn$", s) != null:
		_effects.append({"kind": "LEARN", "params": {}})
		return true
	m = _match("^incubate (\\d+)$", s)
	if m != null:
		_effects.append({"kind": "INCUBATE", "params": {"n": int(m.get_string(1))}})
		return true
	m = _match("^support (\\d+)$", s)
	if m != null:
		_effects.append({"kind": "SUPPORT", "params": {"n": int(m.get_string(1))}})
		return true
	if _match("^manifest the top card of your library$", s) != null:
		_effects.append({"kind": "MANIFEST", "params": {"n": 1}})
		return true
	if _match("^cloak the top card of your library$", s) != null:
		_effects.append({"kind": "MANIFEST", "params": {"n": 1, "cloak": true}})
		return true
	m = _match("^suspect (target [a-z ]+)$", s)
	if m != null:
		var sslot := _target(m.get_string(1))
		if sslot < 0:
			return false
		_effects.append({"kind": "SUSPECT", "params": {"target": sslot}})
		return true
	if _match("^suspect (?:~|it)$|^(?:~|it) becomes suspected$", s) != null:
		_effects.append({"kind": "SUSPECT", "params": {"self": true}})
		return true
	m = _match("^goad (target [a-z ]+)$", s)
	if m != null:
		var gslot := _target(m.get_string(1))
		if gslot < 0:
			return false
		_effects.append({"kind": "GOAD", "params": {"target": gslot}})
		return true
	m = _match("^fateseal (\\d+)$", s)
	if m != null:
		_effects.append({"kind": "FATESEAL", "params": {"n": int(m.get_string(1))}})
		return true
	# "If you cast it [from your hand], ..." (CR 601.2): only when the permanent came from a spell.
	m = _match("^if you cast (?:it|~)( from your hand)?, (.+)$", s)
	if m != null:
		var ec := _effects.size()
		if not _clause(m.get_string(2)):
			return false
		for i2 in range(ec, _effects.size()):
			((_effects[i2] as Dictionary)["params"] as Dictionary)["if_cast_from_hand" if m.get_string(1) != "" else "if_cast"] = true
		return true
	# Kicker: "If this spell was kicked, ..." (CR 702.33).
	m = _match("^if (?:~|it|he|she|this spell) was kicked, (.+)$", s)
	if m != null:
		var e0 := _effects.size()
		if not _clause(m.get_string(1)):
			return false
		for i in range(e0, _effects.size()):
			((_effects[i] as Dictionary)["params"] as Dictionary)["if_kicked"] = true
		return true

	# CR 120.3: damage.
	## Stuffy Doll: "{T}: ~ deals 1 damage to itself."
	m = _match("^~ deals (\\d+) damage to itself$", s)
	if m != null:
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": int(m.get_string(1)), "to_self": true}})
		return true
	m = _match("^(?:~|it) deals (\\d+|x) damage to (.+)$", s)
	if m != null:
		return _damage(_amt(m.get_string(1)), m.get_string(2))

	# CR 701.7: destroy.
	m = _match("^destroy all ((?:non-?[a-z]+ )?creature)s$", s)
	if m != null:
		## ("nontoken", "nonwhite", "nonenchantment", "non-Dragon")
		var q := _general_query("target " + m.get_string(1))
		if q.is_empty():
			return false
		_effects.append({"kind": "DESTROY_ALL", "params": {"query": q}})
		return true
	# "Return all attacking creatures to their owners' hands." / "Each player sacrifices all permanents they control that are
	# one or more colors." / "Exile each opponent's graveyard." / "Destroy all artifacts, creatures, and enchantments."
	if _match("^return all attacking creatures to (?:their owners' hands|their owner's hand)$", s) != null:
		_effects.append({"kind": "MOVE_ALL", "params": {"query": {"type": "creature", "attacking": true}, "to": "HAND"}})
		return true
	if _match("^each player sacrifices all permanents they control that are one or more colors$", s) != null:
		_effects.append({"kind": "MOVE_ALL", "params": {"query": {"colored": true}, "to": "GRAVEYARD"}})
		return true
	if _match("^exile each opponent's graveyard$", s) != null:
		_effects.append({"kind": "EXILE_GRAVEYARD", "params": {"who": "EACH_OPPONENT"}})
		return true
	m = _match("^destroy all (artifacts|creatures|enchantments|lands|planeswalkers)(?:,? (artifacts|creatures|enchantments|lands|planeswalkers))*(?:,? and (artifacts|creatures|enchantments|lands|planeswalkers))$", s)
	if m != null:
		var dtypes: Array = []
		for part in s.to_lower().trim_prefix("destroy all ").replace(", and ", ",").replace(" and ", ",").split(","):
			dtypes.append(str(part).strip_edges().trim_suffix("s"))
		_effects.append({"kind": "DESTROY_ALL", "params": {"query": {"type_any": dtypes}}})
		return true
	# "Destroy all tapped creatures." / "Destroy all artifacts and enchantments your opponents control."
	m = _match("^destroy all ((?:[a-z]+ )*(?:creatures?|artifacts?|enchantments?|lands?|permanents?)(?: you control| your opponents control| an opponent controls)?(?: with mana value \\d+(?: or less| or greater)?)?)$", s)
	if m != null:
		var dq := _event_subject(m.get_string(1), false)
		if dq.is_empty():
			return false
		_effects.append({"kind": "DESTROY_ALL", "params": {"query": dq}})
		return true
	# "Return a land you control to its owner's hand." (a permanent of your choice goes back)
	m = _match("^return (a|an|another|two) ([a-z ]+?) you control to its owner's hand$", s)
	if m != null:
		var rq := _group_query(m.get_string(2))
		if m.get_string(2).to_lower() == "permanent":
			rq = {"type_any": ["creature", "artifact", "enchantment", "land", "planeswalker", "battle"]}
		if rq.is_empty():
			return false
		if m.get_string(1).to_lower() == "another":
			rq["other"] = true
		_effects.append({"kind": "SACRIFICE", "params": {"n": _num(m.get_string(1)), "who": "CONTROLLER", "query": rq, "to": "HAND"}})
		return true
	m = _match("^destroy ((?:up to one )?(?:another |other )?target .+)$", s)
	if m != null:
		var slot := _target(m.get_string(1))
		if slot < 0:
			return false
		_effects.append({"kind": "DESTROY", "params": {"target": slot}})
		return true

	# CR 701.13: exile.
	m = _match("^exile ((?:up to one )?(?:another |other )?target .+)$", s)
	if m != null:
		var slot2 := _target(m.get_string(1))
		if slot2 < 0:
			return false
		_effects.append({"kind": "MOVE_ZONE", "params": {"target": slot2, "to": "EXILE"}})
		return true

	# Bounce.
	m = _match("^return ((?:up to one )?(?:another |other )?target .+?) to its owner's hand$", s)
	if m != null:
		var slot3 := _target(m.get_string(1))
		if slot3 < 0:
			return false
		_effects.append({"kind": "MOVE_ZONE", "params": {"target": slot3, "to": "HAND"}})
		return true

	## Far Wanderings: "If there are seven or more cards in your graveyard, instead search ...": it replaces the sentence before.
	m = _match("^if (.+?), instead (.+)$", s)
	if m != null and _prev_start < _cur_start:
		var inst_cond := _condition(m.get_string(1))
		if not inst_cond.is_empty():
			var prev_from := _prev_start
			var prev_to := _cur_start
			var inst_from := _effects.size()
			if _try(m.get_string(2)):
				for pi in range(prev_from, prev_to):
					((_effects[pi] as Dictionary)["params"] as Dictionary)["if_cond"] = {"not": inst_cond}
				_gate_effects(inst_from, inst_cond)
				return true
			_effects.resize(inst_from)
	## Grave Upheaval: "Put target creature card from a graveyard onto the battlefield under your control."
	m = _match("^put target (creature|artifact|enchantment|land) card from a graveyard onto the battlefield under your control$", s)
	if m != null:
		var up_idx := _targets.size()
		_targets.append({"id": up_idx, "kind": "CARD_IN_ZONE", "count": 1, "query": {"zone": "GRAVEYARD", "type": m.get_string(1).to_lower(), "any_owner": true}})
		_effects.append({"kind": "RETURN_FROM_GRAVEYARD", "params": {"target": up_idx, "to": "BATTLEFIELD", "under_my_control": true}})
		return true
	## Evacuation / Devastation Tide: "Return all creatures to their owners' hands."
	m = _match("^return all (nonland permanents|creatures|artifacts|enchantments|permanents) to their owners' hands$", s)
	if m != null:
		var ra_q := {}
		match m.get_string(1).to_lower():
			"nonland permanents":
				ra_q = {"not_type": "land"}
			"creatures":
				ra_q = {"type": "creature"}
			"artifacts":
				ra_q = {"type": "artifact"}
			"enchantments":
				ra_q = {"type": "enchantment"}
		_effects.append({"kind": "MOVE_ALL", "params": {"query": ra_q, "to": "HAND"}})
		return true
	## "Return all nontoken creatures to their owners' hands." / "Return all creature tokens ..." / "Return all creatures you don't
	## control ...": any group the subject grammar knows.
	m = _match("^return all (.+?) to their owners' hands$", s)
	if m != null:
		var rg := _singular_rest(m.get_string(1).to_lower())
		var rgq := _event_subject(rg, false) if rg != "" else {}
		if rgq.is_empty():
			return false
		_effects.append({"kind": "MOVE_ALL", "params": {"query": rgq, "to": "HAND"}})
		return true
	## In Garruk's Wake: "Destroy all creatures you don't control and all planeswalkers you don't control."
	if _match("^destroy all creatures you don't control and all planeswalkers you don't control$", s) != null:
		_effects.append({"kind": "DESTROY_ALL", "params": {"query": {"type": "creature", "controller": "OPPONENT"}}})
		_effects.append({"kind": "DESTROY_ALL", "params": {"query": {"type": "planeswalker", "controller": "OPPONENT"}}})
		return true
	## Curtains' Call / Decimate: several distinct targets.
	m = _match("^destroy (two|three) target (creatures|artifacts|enchantments|lands|permanents)$", s)
	if m != null:
		var dn_slots: Array = []
		for _i in _num(m.get_string(1)):
			var dsl := _target("target " + _singular_type(m.get_string(2)).to_lower())
			if dsl < 0:
				return false
			dn_slots.append(dsl)
		for dsl2 in dn_slots:
			_effects.append({"kind": "DESTROY", "params": {"target": dsl2}})
		return true
	if _match("^destroy target artifact, target creature, target enchantment, and target land$", s) != null:
		var dec_slots: Array = []
		for dec_noun in ["artifact", "creature", "enchantment", "land"]:
			var dec := _target("target " + dec_noun)
			if dec < 0:
				return false
			dec_slots.append(dec)
		for dec2 in dec_slots:
			_effects.append({"kind": "DESTROY", "params": {"target": dec2}})
		return true
	## Windfall / Whispering Madness.
	if _match("^each player discards their hand, then draws cards equal to the greatest number of cards a player discarded this way$", s) != null:
		_effects.append({"kind": "WHEEL_GREATEST", "params": {}})
		return true
	# Back from the graveyard.
	m = _match("^return (another |up to one )?target (.+?) card(?: with mana value (\\d+) or (less|greater))? from your graveyard to (your hand|the battlefield)(?: tapped)?$", s)
	if m != null:
		var gq := {"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER"}
		var up_to := m.get_string(1).to_lower() == "up to one "
		if m.get_string(1) != "" and not up_to:
			gq["other"] = true
		var noun := m.get_string(2).to_lower()
		if noun in ["creature", "artifact", "enchantment", "land", "planeswalker"]:
			gq["type"] = noun
		elif _match("^(artifact|creature|enchantment|land|planeswalker|instant|sorcery) or (artifact|creature|enchantment|land|planeswalker|instant|sorcery)$", noun) != null:
			gq["type_any"] = noun.split(" or ")
		else:
			## "sorcery" / "noncreature, nonland" / "blue or red creature" / "Dragon permanent" / "outlaw"
			var gn := _general_query("target " + noun)
			if gn.is_empty():
				return false
			gq.merge(gn)
		if m.get_string(3) != "" and m.get_string(3).to_lower() != "x":
			gq["mv_max" if m.get_string(4).to_lower() == "less" else "mv_min"] = int(m.get_string(3))
		var idx := _targets.size()
		var gslot := {"id": idx, "kind": "CARD_IN_ZONE", "count": 1, "query": gq}
		if up_to:
			gslot["optional"] = true
		_targets.append(gslot)
		_effects.append({"kind": "RETURN_FROM_GRAVEYARD", "params": {"target": idx, "to": "HAND" if m.get_string(5) == "your hand" else "BATTLEFIELD"}})
		return true

	# Draw a card for each other Dinosaur you control (Earthshaker Dreadmaw).
	m = _match("^(?:you )?draw a card for each (other )?([a-z]+) you control$", s)
	if m != null:
		var dq := _general_query("target " + m.get_string(2))
		if dq.is_empty():
			return false
		dq["controller"] = "SOURCE_CONTROLLER"
		if m.get_string(1) != "":
			dq["other"] = true
		_effects.append({"kind": "DRAW", "params": {"n": {"query": dq}}})
		return true

	# CR 121: draw.
	m = _match("^(?:you )?draw (a|an|one|two|three|four|five|six|seven|eight|nine|ten|\\d+|x) cards?$", s)
	if m != null:
		_effects.append({"kind": "DRAW", "params": {"n": _amt(m.get_string(1))}})
		return true

	# CR 119: life.
	m = _match("^you gain (\\d+) life$", s)
	if m != null:
		_effects.append({"kind": "GAIN_LIFE", "params": {"n": int(m.get_string(1))}})
		return true
	m = _match("^you gain life equal to (?:that creature's|its) (toughness|power)$", s)
	if m != null:
		_effects.append({"kind": "GAIN_LIFE", "params": {"n": {"expr": "TRIGGER_TOUGHNESS" if m.get_string(1).to_lower() == "toughness" else "TRIGGER_POWER"}}})
		return true
	m = _match("^target player gains (\\d+|x) life$", s)
	if m != null:
		var pslot := _add_target("PLAYER", {})
		if pslot < 0:
			return false
		_effects.append({"kind": "GAIN_LIFE", "params": {"n": _amt(m.get_string(1)), "target": pslot}})
		return true
	m = _match("^each opponent loses (\\d+|x) life$", s)
	if m != null:
		_effects.append({"kind": "LOSE_LIFE", "params": {"n": _amt(m.get_string(1)), "who": "EACH_OPPONENT"}})
		return true
	if _match("^you lose x life$", s) != null:
		_effects.append({"kind": "LOSE_LIFE", "params": {"n": _amt("x"), "who": "CONTROLLER"}})
		return true
	# Warstorm Surge: "it deals damage equal to its power to any target" (the creature that entered).
	m = _match("^(?:it|that creature) deals damage equal to its power to (any target|target .+)$", s)
	if m != null and _targets.is_empty():
		var wt := _target(m.get_string(1))
		if wt < 0:
			return false
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": {"expr": "TRIGGER_POWER"}, "target": wt, "from_trigger_object": true}})
		return true
	m = _match("^you lose (\\d+) life$", s)
	if m != null:
		_effects.append({"kind": "LOSE_LIFE", "params": {"n": int(m.get_string(1)), "who": "CONTROLLER"}})
		return true
	m = _match("^target player loses (\\d+|x) life$", s)
	if m != null:
		var plslot := _add_target("PLAYER", {})
		if plslot < 0:
			return false
		_effects.append({"kind": "LOSE_LIFE", "params": {"n": _amt(m.get_string(1)), "target": plslot}})
		return true
	m = _match("^target opponent loses (\\d+|x) life$", s)
	if m != null:
		var oslot := _add_target("PLAYER", {"opponent": true})
		if oslot < 0:
			return false
		_effects.append({"kind": "LOSE_LIFE", "params": {"n": _amt(m.get_string(1)), "target": oslot}})
		return true

	# CR 701.22: scry.
	m = _match("^scry (\\d+)$", s)
	if m != null:
		_effects.append({"kind": "SCRY", "params": {"n": int(m.get_string(1))}})
		return true

	# Tokens.
	m = _match("^create (a|an|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|twenty|x|\\d+) (tapped )?(treasure|food|clue|junk|blood|map|powerstone|lander|mutagen|gold|shard) tokens?$", s)
	if m != null:
		_effects.append({"kind": "CREATE_TOKEN", "params": {"token": m.get_string(3).to_lower(), "count": _amt(m.get_string(1)), "tapped": m.get_string(2) != ""}})
		return true
	var token_for := ""
	if s.to_lower().begins_with("its controller creates "):
		token_for = "TARGET_CONTROLLER"
		s = "create " + s.substr(23)
	elif s.to_lower().begins_with("each player creates "):
		token_for = "EACH_PLAYER"
		s = "create " + s.substr(20)
	else:
		## "Target opponent creates a 2/2 black Rat creature token with deathtouch."
		var tcm := _match("^(target (?:player|opponent)) creates (.+)$", s)
		if tcm != null:
			var tcs := _target(tcm.get_string(1))
			if tcs < 0:
				return false
			token_for = "TARGET_PLAYER_%d" % tcs
			s = "create " + tcm.get_string(2)
	## A token with its own rules: create a 1/1 Devil creature token with "When this creature dies, it deals 1 damage to any target."
	var token_rules: Array = []
	var qi := s.find("\"")
	if qi > 0 and s.to_lower().begins_with("create ") and s.ends_with("\""):
		token_rules.append(s.substr(qi + 1, s.length() - qi - 2).trim_suffix(".").strip_edges())
		s = s.substr(0, qi).strip_edges().trim_suffix(" and").trim_suffix(" with")
	var x_count: Variant = null
	var xm := _match("^(create x .+?), where x is (?:its|that creature's|~'s) (power|toughness)$", s)
	if xm != null:
		s = RegEx.create_from_string("(?i)^create x ").sub(xm.get_string(1), "create one ")
		x_count = {"expr": "TRIGGER_POWER" if xm.get_string(2).to_lower() == "power" else "TRIGGER_TOUGHNESS"}
	m = _match("^create (a|an|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|twenty|x|\\d+) (tapped )?(\\d+|x)/(\\d+|x) ((?:white|blue|black|red|green|colorless)(?:(?:,| and|, and) (?:white|blue|black|red|green))*) ([a-z' -]+?) (artifact )?creature tokens?(?: with ([a-z ,]+))?$", s)
	if m != null:
		var colors: Array = []
		for word in m.get_string(5).to_lower().replace(",", " ").replace(" and ", " ").split(" ", false):
			if COLOR_LETTERS.has(word):
				colors.append(COLOR_LETTERS[word])
		var subs: Array = []
		for word2 in m.get_string(6).split(" ", false):
			subs.append(_cap(word2))
		var kws: Array = []
		if m.get_string(8) != "":
			kws = _keywords(m.get_string(8))
			if kws.is_empty():
				return false
		var spec := {"p": m.get_string(3), "t": m.get_string(4), "colors": colors, "subtypes": subs, "keywords": kws, "artifact": m.get_string(7) != ""}
		## "an X/X blue Shark token ... where X is that spell's mana value": a 0/0 that gets X counters.
		var size_x: Variant = null
		if m.get_string(3).to_lower() == "x" or m.get_string(4).to_lower() == "x":
			if m.get_string(3).to_lower() != "x" or m.get_string(4).to_lower() != "x":
				return false
			spec["p"] = "0"
			spec["t"] = "0"
			size_x = _x_override if _x_override != null else {"expr": "X"}
		if not token_rules.is_empty():
			spec["rules"] = token_rules
		var tparams := {"spec": spec, "count": x_count if x_count != null else (1 if size_x != null else _amt(m.get_string(1))), "tapped": m.get_string(2) != ""}
		if size_x != null:
			tparams["pt_amount"] = size_x
		if token_for != "":
			tparams["for"] = token_for
		_effects.append({"kind": "CREATE_TOKEN", "params": tparams})
		return true

	# Counters.
	m = _match("^(?:you )?put (a|an|one|two|three|four|five|six|seven|eight|nine|ten|\\d+|x) ([+-]1/[+-]1|[a-z]+) counters? on (.+)$", s)
	if m != null:
		return _counters(_amt(m.get_string(1)), m.get_string(3), m.get_string(2).to_lower())

	# Pump and keywords until end of turn.
	m = _match("^~ gets ([+-]\\d+)/([+-]\\d+) until end of turn( for each land you control)?$", s)
	if m != null:
		var p: Variant = int(m.get_string(1))
		var t: Variant = int(m.get_string(2))
		if m.get_string(3) != "":
			p = {"expr": "LANDS", "mult": int(m.get_string(1))}
			t = {"expr": "LANDS", "mult": int(m.get_string(2))}
		_effects.append({"kind": "PUMP", "params": {"self": true, "power": p, "toughness": t, "duration": "END_OF_TURN"}})
		return true
	## "~ gets +1/+1 until end of turn for each other attacking Goblin." / "... for each other creature you control."
	m = _match("^~ gets ([+-]\\d+)/([+-]\\d+) until end of turn for each (.+)$", s)
	## (in a trigger about the card itself, "it gets ..." is the card: Rabid Elephant)
	if m == null and _self_it and _targets.is_empty():
		m = _match("^it gets ([+-]\\d+)/([+-]\\d+) until end of turn for each (.+)$", s)
	if m != null:
		var pe: Variant = _count_expr(m.get_string(3))
		if pe == null:
			return false
		var pw := int(m.get_string(1))
		var tw := int(m.get_string(2))
		var pexp := (pe as Dictionary).duplicate(true)
		var texp := (pe as Dictionary).duplicate(true)
		pexp["mult"] = pw
		texp["mult"] = tw
		_effects.append({"kind": "PUMP", "params": {"self": true, "power": pexp, "toughness": texp, "duration": "END_OF_TURN"}})
		return true
	m = _match("^~ gains ([a-z ,]+) until end of turn$", s)
	if m != null:
		var own := _keywords(m.get_string(1))
		if own.is_empty():
			return false
		_effects.append({"kind": "PUMP", "params": {"self": true, "keywords": own, "duration": "END_OF_TURN"}})
		return true
	m = _match("^creatures you control get ([+-]\\d+)/([+-]\\d+)(?: and gain ([a-z ,]+))? until end of turn$", s)
	if m != null:
		var all_kws: Array = []
		if m.get_string(3) != "":
			all_kws = _keywords(m.get_string(3))
			if all_kws.is_empty():
				return false
		_effects.append({"kind": "PUMP", "params": {"each": {"controller": "SOURCE_CONTROLLER", "type": "creature"},
			"power": int(m.get_string(1)), "toughness": int(m.get_string(2)), "keywords": all_kws, "duration": "END_OF_TURN"}})
		return true
	## "Whenever a creature you control with flying enters, it gains haste until end of turn": "it" is the creature that triggered.
	m = _match("^it gains ([a-z ,]+) until end of turn$", s)
	if m != null and not _self_it:
		var itk := _keywords(m.get_string(1))
		if itk.is_empty():
			return false
		_effects.append({"kind": "PUMP", "params": {"trigger_object": true, "keywords": itk, "duration": "END_OF_TURN"}})
		return true
	m = _match("^creatures you control gain ([a-z ,]+) until end of turn$", s)
	if m != null:
		var each_kws := _keywords(m.get_string(1))
		if each_kws.is_empty():
			return false
		_effects.append({"kind": "PUMP", "params": {"each": {"controller": "SOURCE_CONTROLLER", "type": "creature"},
			"keywords": each_kws, "duration": "END_OF_TURN"}})
		return true
	## "Creatures target player controls get +1/+1 and gain haste until end of turn." / "Creatures target opponent controls get
	## -1/-1 until end of turn." / "Creatures target player controls gain trample until end of turn." (the group is the creatures
	## that player controls as the spell resolves)
	m = _match("^creatures (target player|target opponent) controls (?:get ([+-]\\d+)/([+-]\\d+)(?: and gain ([a-z ,]+))?|gain ([a-z ,]+)) until end of turn$", s)
	if m != null:
		var tp_kws: Array = []
		var kw_text := m.get_string(4) if m.get_string(4) != "" else m.get_string(5)
		if kw_text != "":
			tp_kws = _keywords(kw_text)
			if tp_kws.is_empty():
				return false
		var tpl := _target(m.get_string(1))
		if tpl < 0:
			return false
		var tparams := {"each": {"controller": "TARGET_%d" % tpl, "type": "creature"}, "keywords": tp_kws, "duration": "END_OF_TURN"}
		if m.get_string(2) != "":
			tparams["power"] = int(m.get_string(2))
			tparams["toughness"] = int(m.get_string(3))
		_effects.append({"kind": "PUMP", "params": tparams})
		return true
	## "Creatures target player controls can't block this turn." (Ember Gale)
	m = _match("^creatures (target player|target opponent) controls can't block this turn$", s)
	if m != null:
		var cbl := _target(m.get_string(1))
		if cbl < 0:
			return false
		_effects.append({"kind": "PUMP", "params": {"each": {"controller": "TARGET_%d" % cbl, "type": "creature"}, "keywords": ["Can't block"], "duration": "END_OF_TURN"}})
		return true
	## "~ gets -X/-X until end of turn" / "Target creature gets +X/+0 until end of turn", X from "where X is ..." (or the X paid).
	m = _match("^(~|(?:another |up to one )?target .+?|each .+?) gets ([+-])(x|\\d+)/([+-])(x|\\d+) until end of turn$", s)
	if m != null and m.get_string(1).to_lower().contains(" gains "):
		m = null
	if m != null and (m.get_string(3).to_lower() == "x" or m.get_string(5).to_lower() == "x"):
		var xparams := {"power": _signed_amt(m.get_string(2), m.get_string(3)), "toughness": _signed_amt(m.get_string(4), m.get_string(5)),
			"keywords": [], "duration": "END_OF_TURN"}
		if m.get_string(1) == "~":
			xparams["self"] = true
		elif m.get_string(1).to_lower().begins_with("each "):
			## "Each creature gets -X/-X until end of turn" (Essence Pulse) / "each other creature ..."
			var xq := _event_subject(m.get_string(1).substr(5), false)
			if xq.is_empty() or str(xq.get("type", "")) != "creature":
				return false
			xparams["each"] = xq
		else:
			var xslot := _target(m.get_string(1))
			if xslot < 0:
				return false
			xparams["target"] = xslot
		_effects.append({"kind": "PUMP", "params": xparams})
		return true
	m = _match("^((?:another |up to one )?target .+?) gets ([+-]\\d+)/([+-]\\d+)(?: and (gains|loses) ([a-z ,]+))? until end of turn$", s)
	## ("Target Elf you control gains trample and gets +2/+2 ...": the other order, read below)
	if m != null and m.get_string(1).to_lower().contains(" gains "):
		m = null
	if m != null:
		var tk: Array = []
		if m.get_string(5) != "":
			tk = _keywords(m.get_string(5))
			if tk.is_empty():
				return false
		var ps := _target(m.get_string(1))
		if ps < 0:
			return false
		var tpp := {"target": ps, "power": int(m.get_string(2)), "toughness": int(m.get_string(3)), "keywords": [], "duration": "END_OF_TURN"}
		## ("... gets -2/-0 and loses flying until end of turn": layer 6 removes it, CR 613.1f)
		tpp["lose_keywords" if m.get_string(4).to_lower() == "loses" else "keywords"] = tk
		_effects.append({"kind": "PUMP", "params": tpp})
		return true
	m = _match("^((?:another |up to one (?:other )?)?target .+?) gains ([a-z ,]+) until end of turn$", s)
	if m != null:
		var gk := _keywords(m.get_string(2))
		if gk.is_empty():
			return false
		var gs := _target(m.get_string(1))
		if gs < 0:
			return false
		_effects.append({"kind": "PUMP", "params": {"target": gs, "keywords": gk, "duration": "END_OF_TURN"}})
		return true
	## "Target Elf you control gains trample and gets +X/+X until end of turn, where X is the number of Forests you control."
	## (Mirkwood Channeler) / "Target creature gains flying and gets +2/+0 until end of turn." (the other order)
	m = _match("^((?:another |up to one (?:other )?)?target .+?) gains ([a-z ,]+?) and gets ([+-])(x|\\d+)/([+-])(x|\\d+) until end of turn$", s)
	if m != null:
		var gk2 := _keywords(m.get_string(2))
		if gk2.is_empty():
			return false
		var gs2 := _target(m.get_string(1))
		if gs2 < 0:
			return false
		_effects.append({"kind": "PUMP", "params": {"target": gs2, "keywords": gk2, "power": _signed_amt(m.get_string(3), m.get_string(4)),
			"toughness": _signed_amt(m.get_string(5), m.get_string(6)), "duration": "END_OF_TURN"}})
		return true
	## (after "you may" was taken off by the MAY reader: "have target Vampire get +2/+0 until end of turn")
	m = _match("^have ((?:another |up to one )?target .+?) get ([+-]\\d+)/([+-]\\d+) until end of turn$", s)
	if m != null:
		return _try("%s gets %s/%s until end of turn" % [m.get_string(1), m.get_string(2), m.get_string(3)])
	## "You may have target Vampire get +2/+0 until end of turn." (Anointed Deacon): the controller may - the pump, as a MAY.
	m = _match("^you may have ((?:another |up to one )?target .+?) get ([+-]\\d+)/([+-]\\d+) until end of turn$", s)
	if m != null:
		var e0 := _effects.size()
		if _try("%s gets %s/%s until end of turn" % [m.get_string(1), m.get_string(2), m.get_string(3)]) and _effects.size() == e0 + 1:
			_pay_links += 1
			var mlk := "may_%d" % _pay_links
			((_effects[e0] as Dictionary)["params"] as Dictionary)["if_link"] = mlk
			_effects.insert(e0, {"kind": "MAY", "params": {"link": mlk, "prompt": "Give %s %s/%s until end of turn?" % [m.get_string(1), m.get_string(2), m.get_string(3)]}})
			return true
		_effects.resize(e0)
		return false

	# Copies: "Create a token that's a copy of ~." / "...of target creature you control." / "Create two tapped tokens that are copies of it."
	m = _match("^create (a|an|one|two|three|four|five|x|\\d+) (tapped )?tokens? that(?:'s| are) (?:a )?cop(?:y|ies) of (~|it|that creature|target .+)$", s)
	if m != null:
		var cwho := m.get_string(3).to_lower()
		var cref := "SELF"
		if cwho.begins_with("target"):
			var cts := _target(cwho)
			if cts < 0:
				return false
			cref = "TARGET_%d" % cts
		elif cwho in ["it", "that creature"]:
			cref = "TARGET_%d" % (_targets.size() - 1) if not _targets.is_empty() else ("SELF" if _self_it else "TRIGGER_OBJECT")
		_effects.append({"kind": "CREATE_TOKEN", "params": {"copy_of": cref, "count": _amt(m.get_string(1)), "tapped": m.get_string(2) != ""}})
		return true
	# Damage prevention: "Prevent all combat damage that would be dealt this turn." / "Prevent the next 3 damage that would be
	# dealt to any target this turn." / "Prevent all damage that would be dealt to you this turn."
	m = _match("^prevent (all|the next (\\d+|x)) (combat )?damage that would be dealt(?: to (you|~|it|you and permanents you control|any target|target creature|target player|target creature or player|target opponent))? this turn$", s)
	if m != null:
		var pto := "ANY"
		var pwho := m.get_string(4).to_lower()
		if pwho == "you":
			pto = "YOU"
		elif pwho in ["~", "it"]:
			pto = "SELF"
		elif pwho == "you and permanents you control":
			pto = "YOUR_STUFF"
		elif pwho != "":
			var pslot2 := _target(pwho if pwho.begins_with("target") or pwho == "any target" else "target " + pwho)
			if pslot2 < 0:
				return false
			pto = "TARGET_%d" % pslot2
		var pn: Variant = -1 if m.get_string(1).to_lower() == "all" else _amt(m.get_string(2))
		_effects.append({"kind": "PREVENT", "params": {"to": pto, "combat_only": m.get_string(3) != "", "n": pn}})
		return true
	## "Prevent all damage that would be dealt to you this turn by attacking creatures." / "... dealt this turn to creatures you
	## control." / "... dealt to creatures this turn." (to a group, and / or from a group, for this turn)
	if s.to_lower().contains("this turn"):
		var pg := _match("^prevent all (combat )?damage that would be dealt (?:this turn )?to (you|creatures|[a-z ]*creatures (?:you control|your opponents control)|[a-z ]*creatures)(?: this turn)?(?: by ([a-z' ]+?))?(?: this turn)?$", s)
		if pg != null and (pg.get_string(2).to_lower() != "you" or pg.get_string(3) != ""):
			var gp := {"combat_only": pg.get_string(1) != ""}
			if pg.get_string(2).to_lower() == "you":
				gp["to"] = "YOU"
			else:
				var gtq := _event_subject(pg.get_string(2).to_lower(), false)
				if gtq.is_empty():
					return false
				gp["to"] = "TO_QUERY"
				gp["to_query"] = gtq
			if pg.get_string(3) != "":
				var gfq := _source_group(pg.get_string(3).to_lower())
				if gfq.is_empty():
					return false
				gp["query"] = gfq
			_effects.append({"kind": "PREVENT", "params": gp})
			return true
	## "Prevent all combat damage that would be dealt to players this turn." (Defend the Hearth) / "... to you and creatures you
	## control this turn."
	m = _match("^prevent all (combat )?damage that would be dealt to (players|you and creatures you control) this turn$", s)
	if m != null:
		_effects.append({"kind": "PREVENT", "params": {"to": "PLAYERS" if m.get_string(2).to_lower() == "players" else "YOU_AND_CREATURES",
			"combat_only": m.get_string(1) != ""}})
		return true
	## "Prevent all combat damage that would be dealt by nongreen creatures this turn." (Hunter's Ambush) / "... dealt this turn by
	## non-Elf creatures" / "... this turn by creatures target opponent controls" (Encircling Fissure)
	m = _match("^prevent all (combat )?damage that would be dealt (?:this turn )?by (.+?)(?: this turn)?$", s)
	if m != null and s.to_lower().contains("this turn") and not m.get_string(2).to_lower().begins_with("target") \
			and not m.get_string(2).to_lower().begins_with("~") and not m.get_string(2).to_lower().begins_with("that"):
		var bygrp := m.get_string(2).to_lower()
		var byq := {}
		var bytp := _match("^creatures (target player|target opponent) controls$", bygrp)
		if bytp != null:
			var byslot := _target(bytp.get_string(1))
			if byslot < 0:
				return false
			byq = {"type": "creature", "controller": "TARGET_%d" % byslot}
		else:
			byq = _event_subject(bygrp, false)
			if byq.is_empty():
				return false
		_effects.append({"kind": "PREVENT", "params": {"to": "FROM_QUERY", "query": byq, "combat_only": m.get_string(1) != ""}})
		return true
	# Circle of Protection: "The next time a red source of your choice would deal damage to you this turn, prevent that damage."
	m = _match("^the next time an? (?:(white|blue|black|red|green) )?source of your choice would deal damage to you this turn, prevent that damage$", s)
	if m != null:
		var cop := {}
		if m.get_string(1) != "":
			cop["color"] = {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}[m.get_string(1).to_lower()]
		_effects.append({"kind": "PREVENT_NEXT_FROM_SOURCE", "params": cop})
		return true
	# Impulse draw: "Until the end of your next turn, you may play those cards." / "You may play that card this turn.":
	# the permission is added to the exile just before it.
	## (a leading "Until end of turn, " is moved to the end before sentences are read: "... play that card until end of turn")
	m = _match("^(?:until (?:the )?end of (your next turn|turn), )?(?:you may )?(play|cast) (?:that card|those cards|it|them)(?: this turn| until (?:the )?end of (your next turn|turn))?$", s)
	if m != null:
		var until_next := m.get_string(1).to_lower() == "your next turn" or m.get_string(3).to_lower() == "your next turn"
		for k in range(_effects.size() - 1, -1, -1):
			var pk := str((_effects[k] as Dictionary).get("kind", ""))
			## "cast" only after "until you exile a nonland card" (a land can't be cast, so there it means the same as "play").
			if pk == "EXILE_UNTIL_NONLAND" or (pk == "EXILE_TOP" and m.get_string(2).to_lower() == "play"):
				((_effects[k] as Dictionary)["params"] as Dictionary)["may_play"] = "NEXT_TURN" if until_next else "END_OF_TURN"
				return true
		return false
	# "Exile the top card of your library." (remembered as exiled with this permanent)
	m = _match("^exile the top (?:card|(two|three|four|five|\\d+) cards) of your library$", s)
	if m != null:
		_effects.append({"kind": "EXILE_TOP", "params": {"n": _num(m.get_string(1)) if m.get_string(1) != "" else 1, "link": true}})
		return true

	# A group gets a boost until end of turn: "Creatures your opponents control get -2/-2 until end of turn."
	m = _match("^((?:other |nontoken |attacking |blocking )*(?:[a-z]+ )*creatures?(?: you control| your opponents control| an opponent controls)?|creatures [a-z ]+? control) get ([+-]\\d+)/([+-]\\d+)(?: and gain ([a-z ,]+))? until end of turn$", s)
	if m != null and not m.get_string(1).to_lower().begins_with("target"):
		var grp := m.get_string(1).to_lower()
		var other_only := grp.begins_with("other ")
		var gq := _event_subject(grp.trim_prefix("other "), false)
		var gk: Array = []
		if m.get_string(4) != "":
			gk = _keywords(m.get_string(4))
			if gk.is_empty():
				return false
		if not gq.is_empty():
			if other_only:
				gq["other"] = true
			_effects.append({"kind": "PUMP", "params": {"each": gq, "power": int(m.get_string(2)), "toughness": int(m.get_string(3)), "keywords": gk, "duration": "END_OF_TURN"}})
			return true
	# Control: "Gain control of target creature until end of turn."
	m = _match("^gain control of (target .+?)( until end of turn)?$", s)
	if m != null:
		var gcs := _target(m.get_string(1))
		if gcs < 0:
			return false
		_effects.append({"kind": "GAIN_CONTROL", "params": {"target": gcs, "duration": "END_OF_TURN" if m.get_string(2) != "" else ""}})
		return true
	# Swords to Plowshares: "Its controller gains life equal to its power." / Beast Within-style leftovers.
	m = _match("^its controller gains life equal to its power$", s)
	if m != null and not _targets.is_empty():
		_effects.append({"kind": "GAIN_LIFE", "params": {"n": {"expr": "TARGET_POWER", "target": _targets.size() - 1}, "who": "TARGET_CONTROLLER"}})
		return true
	## ("It can't be regenerated." is applied to the destroy or damage before it: _more_sentence, CR 701.19c.)
	# Brainstorm / Ponder: "Draw three cards, then put two cards from your hand on top of your library in any order."
	m = _match("^(?:then )?put (a|one|two|three|\\d+) cards? from your hand on top of your library(?: in any order)?$", s)
	if m != null:
		_effects.append({"kind": "PUT_BACK", "params": {"n": _num(m.get_string(1))}})
		return true
	if _match("^shuffle your library$", s) != null:
		_effects.append({"kind": "SHUFFLE", "params": {}})
		return true
	## "Tap target creature. Destroy it." / "When enchanted land becomes tapped, destroy it." (Blight): the last target, else the
	## permanent the trigger is about.
	if not _damaged_creature and _match("^destroy (?:it|that creature|that permanent|that land|that artifact)$", s) != null:
		if not _targets.is_empty():
			_effects.append({"kind": "DESTROY", "params": {"target": _targets.size() - 1}})
			return true
		if not _self_it:
			_effects.append({"kind": "DESTROY", "params": {"trigger_object": true}})
			return true
	## The creature this one just dealt combat damage to: "destroy that creature", "tap that creature and it doesn't untap ...".
	if _damaged_creature:
		if _match("^destroy that creature$", s) != null:
			_effects.append({"kind": "DESTROY", "params": {"trigger_object": true}})
			return true
		m = _match("^tap that creature(?: and it doesn't untap during its controller's next untap step)?$", s)
		if m != null:
			_effects.append({"kind": "TAP", "params": {"trigger_object": true}})
			if s.to_lower().contains("untap"):
				_effects.append({"kind": "FREEZE", "params": {"trigger_object": true}})
			return true
	if _match("^(?:you )?discard your hand$", s) != null:
		_effects.append({"kind": "DISCARD", "params": {"all": true}})
		return true
	m = _match("^double the number of ([+-]1/[+-]1|[a-z]+) counters on (~|it|enchanted creature|equipped creature)$", s)
	if m != null:
		var dparams := {"name": m.get_string(1).to_lower()}
		if m.get_string(2).to_lower() in ["~", "it"]:
			dparams["self"] = true
		else:
			dparams["attached"] = true
		_effects.append({"kind": "DOUBLE_COUNTERS", "params": dparams})
		return true
	m = _match("^remove (all|a|an|one|two|three|\\d+) ([+-]1/[+-]1|[a-z]+) counters? from (~|it|enchanted creature|equipped creature)$", s)
	if m != null:
		var rparams := {"name": m.get_string(2).to_lower()}
		if m.get_string(1).to_lower() == "all":
			rparams["all"] = true
		else:
			rparams["n"] = _num(m.get_string(1))
		if m.get_string(3).to_lower() in ["~", "it"]:
			rparams["self"] = true
		else:
			rparams["attached"] = true
		_effects.append({"kind": "REMOVE_COUNTERS", "params": rparams})
		return true
	## "Remove a -1/-1 counter from target creature." / "Remove all counters from target creature." (Suncleanser) / "Remove two
	## loyalty counters from each planeswalker." (Pestilent Haze) - a named kind, or "all counters" of every kind. ("Remove up to
	## three counters" lets the player pick the kinds: not read yet.)
	m = _match("^remove (all|a|an|one|two|three|four|five|\\d+) (?:([+-]1/[+-]1|[a-z]+) )?counters? from ((?:up to one )?target .+|each [a-z ]+)$", s)
	if m != null and (m.get_string(2) != "" or m.get_string(1).to_lower() == "all"):
		var rp := {}
		if m.get_string(2) != "":
			rp["name"] = m.get_string(2).to_lower()
		else:
			rp["any_kind"] = true
		if m.get_string(1).to_lower() == "all":
			rp["all"] = true
		else:
			rp["n"] = _num(m.get_string(1))
		var rwhere := m.get_string(3)
		if rwhere.to_lower().begins_with("each "):
			var req := _event_subject(rwhere.substr(5).to_lower(), false)
			if req.is_empty():
				return false
			rp["each"] = req
		else:
			var rslot := _target(rwhere)
			if rslot < 0:
				return false
			rp["target"] = rslot
		_effects.append({"kind": "REMOVE_COUNTERS", "params": rp})
		return true
	## Marchesa's Decree: "Whenever a creature attacks you or a planeswalker you control, that creature's controller loses 1 life."
	m = _match("^(?:that creature's controller|that permanent's controller|that player) (loses|gains) (\\d+|x) life$", s)
	if m != null and not _damaged_creature:
		_effects.append({"kind": "LOSE_LIFE" if m.get_string(1).to_lower() == "loses" else "GAIN_LIFE",
			"params": {"n": _amt(m.get_string(2)), "who": "TRIGGER_PLAYER"}})
		return true
	if _match("^you win the game$", s) != null:
		_effects.append({"kind": "WIN_GAME", "params": {}})
		return true
	# "Untap it." / "It gains haste until end of turn." / "That creature gets +2/+0 until end of turn.": the thing just chosen
	# (or made), else the permanent itself.
	m = _match("^untap (?:it|that creature|that permanent)$", s)
	if m != null and not _targets.is_empty():
		_effects.append({"kind": "UNTAP", "params": {"target": _targets.size() - 1}})
		return true
	## "Whenever ~ attacks while saddled, untap it ...": in a trigger about the card itself, "it" is the card.
	if _match("^untap it$", s) != null and _targets.is_empty() and _self_it:
		_effects.append({"kind": "UNTAP", "params": {"self": true}})
		return true
	m = _match("^(?:it|that creature) gains ([a-z ,]+?)(?: until end of turn)?$", s)
	if m != null and not _targets.is_empty():
		var itk := _keywords(m.get_string(1))
		if itk.is_empty():
			return false
		_effects.append({"kind": "PUMP", "params": {"target": _targets.size() - 1, "keywords": itk, "duration": "END_OF_TURN"}})
		return true
	m = _match("^(?:it|that creature) gets ([+-]\\d+)/([+-]\\d+) until end of turn$", s)
	if m != null and not _targets.is_empty():
		_effects.append({"kind": "PUMP", "params": {"target": _targets.size() - 1, "power": int(m.get_string(1)), "toughness": int(m.get_string(2)), "duration": "END_OF_TURN"}})
		return true
	## "Whenever a creature you control becomes blocked, it gets +1/+1 until end of turn": "it" is the creature that triggered.
	if m != null and _targets.is_empty() and _other_it:
		_effects.append({"kind": "PUMP", "params": {"trigger_object": true, "power": int(m.get_string(1)), "toughness": int(m.get_string(2)), "duration": "END_OF_TURN"}})
		return true
	# Delayed: "At the beginning of the next end step, sacrifice it." / "Exile it at the beginning of the next end step."
	m = _match("^at the beginning of (the|your) next (end step|upkeep), (exile|sacrifice|destroy|return) (it|~|that creature|that token|that permanent|them|those tokens|those creatures)(?: to (?:its|their) owners?'s? hands?)?$", s)
	var dm_step := ""
	var dm_whose := ""
	var dm_verb := ""
	var dm_who := ""
	var dm_hand := false
	if m != null:
		dm_whose = "YOURS" if m.get_string(1).to_lower() == "your" else "ANY"
		dm_step = m.get_string(2).to_lower()
		dm_verb = m.get_string(3).to_lower()
		dm_who = m.get_string(4).to_lower()
		dm_hand = s.to_lower().ends_with("to its owner's hand")
	else:
		m = _match("^(?:you )?(exile|sacrifice|destroy) (it|~|that creature|that token|that permanent|them|those tokens|those creatures) at the beginning of (the|your) next (end step|upkeep)$", s)
		if m != null:
			dm_verb = m.get_string(1).to_lower()
			dm_who = m.get_string(2).to_lower()
			dm_whose = "YOURS" if m.get_string(3).to_lower() == "your" else "ANY"
			dm_step = m.get_string(4).to_lower()
	if dm_verb != "" and (dm_verb != "return" or dm_hand):
		var dref := "SELF"
		if dm_who != "~":
			var made := false
			for prior in _effects:
				if str((prior as Dictionary).get("kind", "")) == "CREATE_TOKEN":
					made = true
			var plural := dm_who in ["them", "those tokens", "those creatures"]
			if made:
				dref = "ALL_CREATED" if plural else "LAST_CREATED"
			elif plural:
				## ("them" with no tokens just made: several targets, not read yet)
				return false
			elif not _targets.is_empty():
				dref = "TARGET_%d" % (_targets.size() - 1)
		_effects.append({"kind": "DELAY", "params": {"step": "UPKEEP" if dm_step == "upkeep" else "END", "whose": dm_whose,
			"action": {"exile": "EXILE", "sacrifice": "SACRIFICE", "destroy": "DESTROY", "return": "RETURN_HAND"}[dm_verb], "ref": dref}})
		return true

	# "You sacrifice a creature" / "sacrifice another artifact or creature" / "sacrifice two Goblins".
	m = _match("^you sacrifice (a|an|another|two|three|\\d+) ([a-z' ]+?)(?: of your choice)?$", s)
	if m != null:
		var sq := _group_query(m.get_string(2))
		if sq.is_empty():
			return false
		if m.get_string(1).to_lower() == "another":
			sq["other"] = true
		_effects.append({"kind": "SACRIFICE", "params": {"n": _num(m.get_string(1)), "who": "CONTROLLER", "query": sq}})
		return true

	# Tap.
	m = _match("^tap ((?:another )?target .+)$", s)
	if m != null:
		var ts := _target(m.get_string(1))
		if ts < 0:
			return false
		_effects.append({"kind": "TAP", "params": {"target": ts}})
		return true

	# Untap.
	m = _match("^untap all lands you control$", s)
	if m != null:
		_effects.append({"kind": "UNTAP_EACH", "params": {"query": {"controller": "SOURCE_CONTROLLER", "type": "land"}}})
		return true
	m = _match("^untap each creature you control$", s)
	if m != null:
		_effects.append({"kind": "UNTAP_EACH", "params": {"query": {"controller": "SOURCE_CONTROLLER", "type": "creature"}}})
		return true
	## "Tap all creatures target player controls." (Dawnglare Invoker) / "Untap all lands target player controls."
	m = _match("^(tap|untap) all (creatures|lands|artifacts|permanents) (target player|target opponent) controls$", s)
	if m != null:
		var tap_pl := _target(m.get_string(3))
		if tap_pl < 0:
			return false
		var taq := {"controller": "TARGET_%d" % tap_pl}
		if m.get_string(2).to_lower() != "permanents":
			taq["type"] = m.get_string(2).to_lower().trim_suffix("s")
		_effects.append({"kind": "TAP_EACH" if m.get_string(1).to_lower() == "tap" else "UNTAP_EACH", "params": {"query": taq}})
		return true
	## "Untap all creatures you control." (Aurelia) / "Untap all attacking creatures." (Karlach) / "Untap all creatures that attacked
	## this turn." (Relentless Assault) / "Untap all permanents you control."
	m = _match("^untap all (attacking )?(creatures|permanents)( you control)?( that attacked this turn)?$", s)
	if m != null:
		var uq := {"type": "creature"} if m.get_string(2).to_lower() == "creatures" else {}
		if m.get_string(1) != "":
			uq["attacking"] = true
		if m.get_string(3) != "":
			uq["controller"] = "SOURCE_CONTROLLER"
		if m.get_string(4) != "":
			uq["attacked_this_turn"] = true
		_effects.append({"kind": "UNTAP_EACH", "params": {"query": uq}})
		return true
	m = _match("^untap ((?:up to one )?(?:another )?target .+)$", s)
	if m != null:
		var us := _target(m.get_string(1))
		if us < 0:
			return false
		_effects.append({"kind": "UNTAP", "params": {"target": us}})
		return true

	# "Its controller may search their library for a basic land card, put that card onto the battlefield tapped, then shuffle."
	## (Assassin's Trophy: "... put it onto the battlefield, then shuffle", untapped; Erode: "put it onto the battlefield tapped")
	m = _match("^its controller may search their library for a basic land card, put (?:that card|it) onto the battlefield( tapped)?(?:, then shuffle)?$", s)
	if m != null:
		_effects.append({"kind": "SEARCH_LIBRARY", "params": {"filter": {"basic_land": true}, "n": 1, "to": "BATTLEFIELD", "tapped": m.get_string(1) != "", "for": "TARGET_CONTROLLER"}})
		return true

	# Search your library.
	m = _match("^search your library for (?:(a|an|one|two|three)|up to (one|two|three)) (basic land|land|[a-z, ]+?) cards?, (?:reveal (?:it|them|those cards), )?put (?:it|them|that card|those cards) (onto the battlefield tapped|onto the battlefield|into your hand)$", s)
	if m != null:
		return _search(m)
	m = _match("^search your library for up to two basic land cards, reveal those cards, put one onto the battlefield tapped and the other into your hand$", s)
	if m != null:
		_effects.append({"kind": "SEARCH_LIBRARY", "params": {"filter": {"basic_land": true}, "n": 1, "to": "BATTLEFIELD", "tapped": true}})
		_effects.append({"kind": "SEARCH_LIBRARY", "params": {"filter": {"basic_land": true}, "n": 1, "to": "HAND"}})
		return true
	if _match("^(?:then )?shuffle(?: your library)?$", s) != null:
		return true
	# Any other card type / subtype / mana value: "search your library for an Equipment card with mana value 3 or less ...".
	## "Search your library for up to three cards named ~, reveal them, put them into your hand, then shuffle." (Squadron Hawk)
	m = _match("^search your library for (a|up to (?:one|two|three|four)|any number of) cards? named ~(?:, reveal (?:it|them|those cards))?,? (?:and )?put (?:it|them|that card|those cards) (into your hand|onto the battlefield tapped|onto the battlefield)(?:, then shuffle)?$", s)
	if m != null:
		var nm_cnt := 99 if m.get_string(1).to_lower() == "any number of" else (1 if m.get_string(1).to_lower() == "a" else _num(m.get_string(1).to_lower().trim_prefix("up to ")))
		var nm_dest := m.get_string(2).to_lower()
		_effects.append({"kind": "SEARCH_LIBRARY", "params": {"filter": {"same_name_as_source": true}, "n": nm_cnt,
			"to": "HAND" if nm_dest == "into your hand" else "BATTLEFIELD", "tapped": nm_dest.ends_with("tapped")}})
		return true
	## "Search your library and/or graveyard for a card named Ashiok, Sculptor of Fears, reveal it, and put it into your hand." (the
	## planeswalker decks' companions); "If you search your library this way, shuffle." follows and is part of it.
	m = _match("^search your library and/or graveyard for a card named (.+?), reveal it, (?:and |then )?put it into your hand$", s)
	if m != null:
		_effects.append({"kind": "SEARCH_LIB_GY_NAMED", "params": {"name": m.get_string(1)}})
		return true
	if _match("^if you search your library this way, shuffle$", s) != null and not _effects.is_empty() \
			and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) in ["SEARCH_LIB_GY_NAMED", "MAY"]:
		return true
	## (also "... a Mercenary permanent card with mana value 3 or less, put it onto the battlefield": the "with" part follows "card")
	m = _match("^search your library for (?:(a|an|one|two|three)|up to (one|two|three|four|five|six|seven|eight|nine|ten|x)) (.+?) cards?( with [^,]+?)?(?:, reveal (?:it|them|those cards|that card))?,? (?:and )?put (?:it|them|that card|those cards) (onto the battlefield tapped|onto the battlefield|into your hand)(?:, then shuffle)?$", s)
	if m != null:
		var sf: Variant = null
		## "... with mana value X or less" (Green Sun's Zenith-style): the X is worked out as the search happens (mv_max_x)
		var with_part := m.get_string(4)
		var mvx := with_part.to_lower().strip_edges() == "with mana value x or less"
		if mvx:
			with_part = ""
		## "a basic land card or a Gate card" (Gatecreeper Vine) / "basic land cards and/or Gate cards": either kind
		var alt := _match("^(.+?) cards? (?:or|and/or) (?:an? )?(.+)$", m.get_string(3))
		if alt != null:
			if with_part != "":
				return false
			var fa: Variant = _card_filter(alt.get_string(1))
			var fb: Variant = _card_filter(alt.get_string(2))
			## ("a card with flash": a keyword, not a kind of card)
			if fb == null and alt.get_string(2).to_lower().begins_with("card with "):
				var kwf := alt.get_string(2).substr(10).strip_edges()
				fb = {"keyword": _cap(kwf)} if kwf.to_lower() in KEYWORDS else null
			if not (fa is Dictionary and fb is Dictionary) or (fa as Dictionary).is_empty() or (fb as Dictionary).is_empty():
				return false
			sf = {"any": [fa, fb]}
		else:
			sf = _card_filter(m.get_string(3) + with_part)
		if sf == null:
			return false
		var sfilt: Dictionary = sf
		if mvx:
			sfilt["mv_max_x"] = _amt("x")
		var cnt: Variant = _num(m.get_string(1)) if m.get_string(1) != "" else (_amt("x") if m.get_string(2).to_lower() == "x" else _num(m.get_string(2)))
		var sdest := m.get_string(5).to_lower()
		_effects.append({"kind": "SEARCH_LIBRARY", "params": {"filter": sfilt, "n": cnt,
			"to": "HAND" if sdest == "into your hand" else "BATTLEFIELD", "tapped": sdest.ends_with("tapped")}})
		return true

	# CR 701.14: fights, and "deals damage equal to its power".
	m = _match("^(?:~|it) fights (.+)$", s)
	if m != null:
		var fs := _target(m.get_string(1))
		if fs < 0:
			return false
		_effects.append({"kind": "FIGHT", "params": {"a": "SELF", "b": fs}})
		return true
	m = _match("^that creature fights (target .+)$", s)
	if m != null and not _targets.is_empty():
		var fs2 := _target(m.get_string(1))
		if fs2 < 0:
			return false
		_effects.append({"kind": "FIGHT", "params": {"a": 0, "b": fs2}})
		return true
	m = _match("^(target creature you control) fights ((?:another )?target .+)$", s)
	if m != null:
		var a1 := _target(m.get_string(1))
		var b1 := _target(m.get_string(2))
		if a1 < 0 or b1 < 0:
			return false
		_effects.append({"kind": "FIGHT", "params": {"a": a1, "b": b1}})
		return true
	m = _match("^(target creature you control) deals damage equal to its power to ((?:another )?target .+)$", s)
	if m != null:
		var a2 := _target(m.get_string(1))
		var b2 := _target(m.get_string(2))
		if a2 < 0 or b2 < 0:
			return false
		_effects.append({"kind": "FIGHT", "params": {"a": a2, "b": b2, "one_sided": true}})
		return true

	# Mana Geyser: "Add {R} for each tapped land your opponents control."
	m = _match("^add (\\{[wubrgc]\\}) for each (.+)$", s)
	if m != null:
		var geyser: Variant = _count_expr(m.get_string(2))
		## "Add {B} for each charge counter on ~." (Black Market) / "... for each creature in your party": an amount, not a query.
		if geyser is Dictionary and (geyser as Dictionary).has("expr") and not (geyser as Dictionary).has("query"):
			_effects.append({"kind": "ADD_MANA", "params": {"mana": m.get_string(1).to_upper(), "same_times": geyser}})
			return true
		if geyser == null or not (geyser as Dictionary).has("query"):
			return false
		_effects.append({"kind": "ADD_MANA", "params": {"mana": m.get_string(1).to_upper(), "per_query": (geyser as Dictionary)["query"]}})
		return true
	# Rituals and "add {G}".
	## "Add an amount of {B} equal to the sacrificed creature's mana value." (Sacrifice, Soul Burn-style)
	m = _match("^add an amount of (\\{[wubrgc]\\}) equal to the sacrificed (?:creature|permanent|artifact)'s mana value$", s)
	if m != null:
		_effects.append({"kind": "ADD_MANA", "params": {"mana": m.get_string(1).to_upper(), "same_times": {"expr": "SACRIFICED_MV"}}})
		return true
	## "Add eight {C}." (Su-Chi Cave Guard) / "Add three {R}.": that many of one symbol.
	m = _match("^add (two|three|four|five|six|seven|eight|nine|ten) (\\{[wubrgc]\\})$", s)
	if m != null:
		_effects.append({"kind": "ADD_MANA", "params": {"mana": m.get_string(2).to_upper().repeat(_num(m.get_string(1)))}})
		return true
	m = _match("^add (.+)$", s)
	if m != null:
		var produced := _mana_text(m.get_string(1))
		## "Add three mana of any one color." (Gilded Lotus): one color, that many times (CR 106.1b).
		var one_color := _match("^(two|three|four|five|x) mana of any one color$", m.get_string(1))
		if produced == "" and one_color != null:
			var times: Variant = {"two": 2, "three": 3, "four": 4, "five": 5}.get(one_color.get_string(1).to_lower(), null)
			## "Add X mana of any one color, where X is ~'s power." (Helga): X read from the "where" clause.
			if times == null:
				times = _x_override if _x_override != null else {"expr": "X"}
			_effects.append({"kind": "ADD_MANA", "params": {"mana": "{W|U|B|R|G}", "same_times": times}})
			return true
		if produced == "":
			return false
		_effects.append({"kind": "ADD_MANA", "params": {"mana": produced}})
		return true

	# "Counter target creature spell." / "Counter target noncreature spell." / "Counter target instant or sorcery spell."
	m = _match("^counter target ((?:non)?(?:creature|artifact|enchantment|planeswalker|instant|sorcery|land)(?: or (?:non)?(?:creature|artifact|enchantment|planeswalker|instant|sorcery|land))*) spell$", s)
	if m != null:
		var sq := {}
		var kinds: Array = []
		for part in m.get_string(1).to_lower().split(" or "):
			var pw0 := str(part)
			if pw0.begins_with("non"):
				sq["not_type"] = pw0.substr(3)
			else:
				kinds.append(pw0)
		if kinds.size() == 1:
			sq["type"] = kinds[0]
		elif kinds.size() > 1:
			sq["type_any"] = kinds
		var qs := _add_target("SPELL_ON_STACK", sq)
		if qs < 0:
			return false
		_effects.append({"kind": "COUNTER_SPELL", "params": {"target": qs}})
		return true

	# "Counter target spell unless its controller pays {1}." (Mana Leak, Force Spike ...)
	m = _match("^counter target (?:([a-z]+(?: or [a-z]+)*) )?spell unless its controller pays (\\{[^.]+)$", s)
	if m != null:
		var uq := {}
		if m.get_string(1) != "":
			var ukinds: Array = []
			for part in m.get_string(1).to_lower().split(" or "):
				var up := str(part)
				if up.begins_with("non"):
					uq["not_type"] = up.substr(3)
				else:
					ukinds.append(up)
			if ukinds.size() == 1:
				uq["type"] = ukinds[0]
			elif ukinds.size() > 1:
				uq["type_any"] = ukinds
		var us := _add_target("SPELL_ON_STACK", uq)
		if us < 0:
			return false
		_effects.append({"kind": "COUNTER_UNLESS_PAY", "params": {"target": us, "cost": m.get_string(2).to_upper()}})
		return true
	# "Sacrifice ~ unless you discard a card." / "... unless you discard a land card." (Molten-Tail Masticore, Cursed Monstrosity)
	m = _match("^(?:you )?sacrifice (?:~|it) unless you discard an? (?:(creature|land|artifact|enchantment|instant|sorcery) )?card$", s)
	if m != null and (_self_it or s.contains("~")):
		_effects.append({"kind": "SAC_UNLESS_DISCARD", "params": {"type": m.get_string(1).to_lower()}})
		return true
	# "Sacrifice ~ unless you sacrifice a creature." (Contamination) / "... unless you sacrifice an Island."
	m = _match("^(?:you )?sacrifice (?:~|it) unless you sacrifice (?:an?|another) ([a-z ]+?)$", s)
	if m != null and (_self_it or s.contains("~")):
		var suq := _group_query(m.get_string(1))
		if not suq.is_empty() or m.get_string(1).to_lower() == "permanent":
			_effects.append({"kind": "SAC_UNLESS_SAC", "params": {"query": suq, "what": m.get_string(1).to_lower()}})
			return true
	# "Sacrifice ~ unless you return a land you control to its owner's hand." (Vapor Snare) / "... an untapped Island you control ..."
	m = _match("^(?:you )?sacrifice (?:~|it) unless you return an? ((?:untapped )?[a-z]+) you control to its owner's hand$", s)
	if m != null and (_self_it or s.contains("~")):
		var rw := m.get_string(1).to_lower()
		var ruq := _group_query(rw.trim_prefix("untapped "))
		if not ruq.is_empty():
			if rw.begins_with("untapped "):
				ruq["untapped"] = true
			_effects.append({"kind": "SAC_UNLESS_SAC", "params": {"query": ruq, "what": rw, "return_it": true}})
			return true
	# "Sacrifice ~ unless you pay {U}." (an upkeep cost)
	m = _match("^(?:you )?sacrifice (?:~|it) unless you pay (\\{[^.]+)$", s)
	if m != null:
		_pay_links += 1
		var plink := "paid_%d" % _pay_links
		_effects.append({"kind": "PAY_OPTIONAL", "params": {"cost": m.get_string(1).to_upper(), "link": plink}})
		_effects.append({"kind": "SACRIFICE", "params": {"self": true, "if_not_link": plink}})
		return true
	# "Tap ~ unless you pay 1 life." (Carnophage) / "... unless you pay {E}." (Electrozoa) / "Sacrifice ~ unless you pay 2 life."
	m = _match("^(?:you )?(tap|sacrifice) (?:~|it) unless you pay ((\\d+) life|(?:\\{e\\})+|\\{[^.]+)$", s)
	if m != null:
		_pay_links += 1
		var tlink := "paid_%d" % _pay_links
		var tpay := {"cost": m.get_string(2).to_upper(), "link": tlink}
		if m.get_string(3) != "":
			tpay["life"] = int(m.get_string(3))
		elif m.get_string(2).to_lower().begins_with("{e}"):
			tpay["energy"] = m.get_string(2).to_lower().count("{e}")
		_effects.append({"kind": "PAY_OPTIONAL", "params": tpay})
		if m.get_string(1).to_lower() == "tap":
			_effects.append({"kind": "TAP", "params": {"self": true, "if_not_link": tlink}})
		else:
			_effects.append({"kind": "SACRIFICE", "params": {"self": true, "if_not_link": tlink}})
		return true
	# Vein Drinker: "~ deals damage equal to its power to target creature. That creature deals damage equal to its power to ~.":
	# both hit each other (a fight in all but name).
	if _match("^that creature deals damage equal to its power to ~$", s) != null and not _effects.is_empty() and not _targets.is_empty():
		var last: Dictionary = _effects[_effects.size() - 1]
		var lp: Dictionary = last.get("params", {})
		var self_hit := str(last.get("kind", "")) == "DEAL_DAMAGE" and int(lp.get("target", -1)) == _targets.size() - 1 \
			and lp.get("n") is Dictionary and str((lp["n"] as Dictionary).get("expr", "")) == "SELF_POWER"
		var self_bite := str(last.get("kind", "")) == "FIGHT" and str(lp.get("a", "")) == "SELF" and bool(lp.get("one_sided", false))
		if self_hit or self_bite:
			_effects[_effects.size() - 1] = {"kind": "FIGHT", "params": {"a": "SELF", "b": _targets.size() - 1}}
			return true
	# Bite: "It deals damage equal to its power to target creature you don't control." after a creature was chosen.
	m = _match("^(?:it|that creature) deals damage equal to its power to (target .+)$", s)
	if m != null and not _targets.is_empty():
		var bite_from := _targets.size() - 1
		var bite_to := _target(m.get_string(1))
		if bite_to < 0:
			return false
		_effects.append({"kind": "FIGHT", "params": {"a": bite_from, "b": bite_to, "one_sided": true}})
		return true
	m = _match("^return ~ from your graveyard to (?:your|its owner's) hand$", s)
	if m != null:
		_effects.append({"kind": "RETURN_SELF_HAND", "params": {}})
		return true
	# Target player: draws, discards, mills, loses or gains life.
	m = _match("^target (player|opponent) discards (a|an|one|two|three|four|five|\\d+|x) cards? at random$", s)
	if m != null:
		var rtp := _target("target " + m.get_string(1).to_lower())
		if rtp < 0:
			return false
		_effects.append({"kind": "DISCARD", "params": {"n": _amt(m.get_string(2)), "who": "TARGET_%d" % rtp, "random": true}})
		return true
	m = _match("^target (player|opponent) (draws|discards|mills) (a|an|one|two|three|four|five|\\d+) cards?$", s)
	if m != null:
		var tp := _target("target " + m.get_string(1).to_lower())
		if tp < 0:
			return false
		var cnt := _num(m.get_string(3))
		match m.get_string(2).to_lower():
			"draws":
				_effects.append({"kind": "DRAW", "params": {"n": cnt, "who": "TARGET_%d" % tp}})
			"discards":
				_effects.append({"kind": "DISCARD", "params": {"n": cnt, "who": "TARGET_%d" % tp}})
			_:
				_effects.append({"kind": "MILL", "params": {"n": cnt, "who": "TARGET_%d" % tp}})
		return true

	# "Counter target blue spell." / "Counter target red or green spell with mana value 3 or less." / "Counter target spell with mana value 4."
	m = _match("^counter target ((?:white|blue|black|red|green)(?: or (?:white|blue|black|red|green))*) ?spell(?: with mana value (\\d+)( or less| or greater)?)?$", s)
	if m == null:
		m = _match("^counter target () ?spell with mana value (\\d+)( or less| or greater)?$", s)
	if m != null:
		var cq := {}
		var colors_c: Array = []
		for cw in m.get_string(1).to_lower().split(" or ", false):
			if COLOR_LETTERS.has(str(cw).strip_edges()):
				colors_c.append({"color": COLOR_LETTERS[str(cw).strip_edges()]})
		if colors_c.size() == 1:
			cq["color"] = (colors_c[0] as Dictionary)["color"]
		elif colors_c.size() > 1:
			cq["any"] = colors_c
		if m.get_string(2) != "":
			cq["mv_min" if m.get_string(3) == " or greater" else ("mv_max" if m.get_string(3) != "" else "mv")] = int(m.get_string(2))
		var cs2 := _add_target("SPELL_ON_STACK", cq)
		if cs2 < 0:
			return false
		_effects.append({"kind": "COUNTER_SPELL", "params": {"target": cs2}})
		return true

	# Counter.
	m = _match("^counter target spell$", s)
	if m != null:
		var cs := _add_target("SPELL_ON_STACK", {})
		if cs < 0:
			return false
		_effects.append({"kind": "COUNTER_SPELL", "params": {"target": cs}})
		return true
	## "Create a 1/1 colorless Eldrazi Scion creature token. It has "Sacrifice this creature: Add {C}."" (and "They have ..."): the
	## quoted ability goes on the token just described (CR 111.10).
	m = _match("^(?:it has|~ has|they have|each of them has) \"(.+)\"$", s)
	if m != null and not _effects.is_empty() and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) == "CREATE_TOKEN":
		var tparams: Dictionary = (_effects[_effects.size() - 1] as Dictionary)["params"]
		if tparams.get("spec") is Dictionary:
			var tspec: Dictionary = tparams["spec"]
			var trules: Array = tspec.get("rules", [])
			trules.append(m.get_string(1).strip_edges())
			tspec["rules"] = trules
			return true
	## "Target creature loses flying until end of turn." (Canopy Claws) / "~ loses defender until end of turn." (Torpid Moloch)
	m = _match("^((?:up to one )?target [a-z ,'-]+?|~) loses ([a-z ,]+?) until end of turn$", s)
	if m != null and not m.get_string(2).to_lower().contains("all abilities"):
		var lk := _keywords(m.get_string(2))
		if lk.is_empty():
			return false
		var lp := {"lose_keywords": lk, "duration": "END_OF_TURN"}
		if m.get_string(1) == "~":
			lp["self"] = true
		else:
			var lt := _target(m.get_string(1))
			if lt < 0:
				return false
			lp["target"] = lt
		_effects.append({"kind": "PUMP", "params": lp})
		return true
	## "Return target Vehicle card from your graveyard to the battlefield. It gains haste." (Greasefang): the card just returned.
	m = _match("^(?:it|that creature) gains haste( until end of turn)?$", s)
	if m != null and not _effects.is_empty() and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) in ["RETURN_FROM_GRAVEYARD", "MOVE_ZONE", "RETURN_DIED"]:
		_effects.append({"kind": "PUMP", "params": {"moved": true, "keywords": ["Haste"], "duration": "END_OF_TURN" if m.get_string(1) != "" else "PERMANENT"}})
		return true
	## "Tap target permanent. It doesn't untap during its controller's next untap step." (Frost Titan, Sleep). (On a trigger of
	## the permanent itself "it" was read as "~", but after a target "it" is that target.)
	var frz := _match("^(?:it|that creature|that permanent) doesn't untap during its controller's next untap step$", s)
	if frz == null and not _targets.is_empty():
		frz = _match("^~ doesn't untap during its controller's next untap step$", s)
	## "Whenever ~ attacks, it doesn't untap during its controller's next untap step." (Lead Golem): ~ itself.
	if frz == null and _targets.is_empty() and _self_it and _match("^~ doesn't untap during its controller's next untap step$", s) != null:
		_effects.append({"kind": "FREEZE", "params": {"self": true}})
		return true
	if frz != null:
		if not _targets.is_empty():
			_effects.append({"kind": "FREEZE", "params": {"target": _targets.size() - 1}})
		elif _other_it:
			_effects.append({"kind": "FREEZE", "params": {"trigger_object": true}})
		elif _combat_trigger:
			## "Whenever ~ blocks a creature, that creature doesn't untap ..." (Labyrinth Minotaur): the creature it blocks.
			_effects.append({"kind": "MARK_COMBAT_PARTNER", "params": {"mark": "frozen"}})
		else:
			return false
		return true
	## "Target creature can't be regenerated this turn." (Gravebind)
	m = _match("^(target [a-z ,'-]+?) can't be regenerated this turn$", s)
	if m != null:
		var nr := _target(m.get_string(1))
		if nr < 0:
			return false
		_effects.append({"kind": "MARK_TURN", "params": {"target": nr, "mark": "no_regen_turn"}})
		return true
	## "~ phases out." / "Target creature phases out." (CR 702.26: treated as though it doesn't exist until its controller's
	## next untap step)
	m = _match("^(~|it|target [a-z ,'-]+?) phases out$", s)
	if m != null:
		if m.get_string(1) == "~":
			_effects.append({"kind": "PHASE_OUT", "params": {"self": true}})
		elif m.get_string(1).to_lower() == "it":
			## "Put a +1/+1 counter on target creature. It phases out." (Slip Out the Back): the last target.
			if _targets.is_empty():
				return false
			_effects.append({"kind": "PHASE_OUT", "params": {"target": _targets.size() - 1}})
		else:
			var po := _target(m.get_string(1))
			if po < 0:
				return false
			_effects.append({"kind": "PHASE_OUT", "params": {"target": po}})
		return true
	## "Your life total becomes 20." (Providence's cousins, CR 119.5)
	m = _match("^your life total becomes (\\d+)$", s)
	if m != null:
		_effects.append({"kind": "SET_LIFE", "params": {"n": int(m.get_string(1))}})
		return true
	## "You lose the game." (Demonic Pact) / "that player loses the game" (Phage, CR 104.3a)
	m = _match("^(you|that player) loses? the game$", s)
	if m != null:
		_effects.append({"kind": "LOSE_GAME", "params": {"who": "YOU" if m.get_string(1).to_lower() == "you" else _that_player_who()}})
		return true
	## "After this phase, there is an additional combat phase." (Aurelia) / "After this main phase, there is an additional combat
	## phase followed by an additional main phase." (Relentless Assault, Seize the Day): CR 500.8.
	m = _match("^after this (main )?phase, there is an additional combat phase( followed by an additional main phase)?$", s)
	if m != null:
		_effects.append({"kind": "ADDITIONAL_PHASES", "params": {"phases": ["COMBAT", "MAIN"] if m.get_string(2) != "" else ["COMBAT"]}})
		return true
	## "Whenever ~ becomes blocked, regenerate it." (Duskworker) / "... regenerate that creature" after a target or about the
	## creature that set the trigger off.
	if _match("^regenerate (?:it|that creature)$", s) != null:
		if not _targets.is_empty():
			_effects.append({"kind": "REGENERATE", "params": {"target": _targets.size() - 1}})
		elif _self_it:
			_effects.append({"kind": "REGENERATE", "params": {"self": true}})
		elif _other_it:
			_effects.append({"kind": "REGENERATE", "params": {"trigger_object": true}})
		else:
			return false
		return true
	## "Whenever a player casts a spell, tap ~." (Ogre Recluse)
	if _match("^tap ~$", s) != null:
		_effects.append({"kind": "TAP", "params": {"self": true}})
		return true
	## "Whenever a creature with power 4 or greater enters, its controller draws a card." (Kavu Lair): the player the trigger is
	## about, the same as "that player".
	m = _match("^its controller (draws .+|loses .+|gains .+|discards .+|mills .+)$", s)
	if m != null and _other_it and _targets.is_empty() and not _damaged_player:
		return _clause_body("that player " + m.get_string(1))
	## "Exile cards from the top of your library until you exile a nonland card." (Territorial Bruntar, Undying Flames): "that
	## card" afterwards is the nonland card.
	if _match("^exile cards from the top of your library until you exile a nonland card$", s) != null:
		_effects.append({"kind": "EXILE_UNTIL_NONLAND", "params": {}})
		return true
	if _match("^you may cast (?:that card|it|the exiled card) without paying its mana cost$", s) != null and not _effects.is_empty() \
			and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) == "EXILE_UNTIL_NONLAND":
		_effects.append({"kind": "CAST_FOUND_FREE", "params": {}})
		return true
	## "~ deals damage to any target equal to that card's mana value." (Undying Flames)
	m = _match("^~ deals damage to (.+?) equal to that card's mana value$", s)
	if m != null and not _effects.is_empty() and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) == "EXILE_UNTIL_NONLAND":
		var uf := _target(m.get_string(1))
		if uf < 0:
			return false
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": {"expr": "LAST_MOVED_MV"}, "target": uf}})
		return true
	## "When enchanted creature becomes the target of a spell or ability, exile that creature." (Crystallization) / "return that
	## creature to its owner's hand": the creature the trigger is about, still on the battlefield.
	m = _match("^(exile|destroy) that creature$", s)
	if m != null and _other_it and not _died_other and _targets.is_empty():
		if m.get_string(1).to_lower() == "exile":
			_effects.append({"kind": "MOVE_ZONE", "params": {"trigger_object": true, "to": "EXILE"}})
		else:
			_effects.append({"kind": "DESTROY", "params": {"trigger_object": true}})
		return true
	m = _match("^return that creature to its owner's hand$", s)
	if m != null and _other_it and not _died_other and _targets.is_empty():
		_effects.append({"kind": "MOVE_ZONE", "params": {"trigger_object": true, "to": "HAND"}})
		return true
	## "Whenever you sacrifice another creature, exile it." (Prowling Geistcatcher) / "Whenever another creature dies, you may exile
	## it.": the card in the graveyard, remembered as exiled with ~.
	if _died_other and _targets.is_empty() and _match("^exile (?:it|that card)$", s) != null:
		_effects.append({"kind": "EXILE_DIED", "params": {}})
		return true
	## "If that creature was a token, put a +1/+1 counter on ~." (Prowling Geistcatcher): only for a token (last known).
	m = _match("^if that creature was a token, (.+)$", s)
	if m != null and _died_other:
		var tk0 := _effects.size()
		if not _clause(m.get_string(1)):
			return false
		for tk in range(tk0, _effects.size()):
			((_effects[tk] as Dictionary)["params"] as Dictionary)["if_trigger_token"] = true
		return true
	## "When enchanted creature dies, return that card to its owner's hand." (Demonic Vigor) / "... to the battlefield under
	## your control." (False Demise): the card that died, if it's still in the graveyard (CR 400.7).
	m = _match("^(?:you may )?return (?:that card|it) to (its owner's hand|the battlefield(?: tapped)? under (?:your|its owner's) control)$", s)
	if m != null and _died_other:
		var rd_to := m.get_string(1).to_lower()
		var rd := {"to": "HAND" if rd_to.contains("hand") else "BATTLEFIELD"}
		if rd_to.contains("your control"):
			rd["under_my_control"] = true
		if rd_to.contains("tapped"):
			rd["tapped"] = true
		_effects.append({"kind": "RETURN_DIED", "params": rd})
		return true
	## "Whenever a creature you control enters, you may attach this Equipment to it." (Stormrider Rig, Bitterthorn): the creature
	## that set the trigger off.
	if _other_it and _match("^attach ~ to (?:it|that creature)$", s) != null:
		_effects.append({"kind": "ATTACH", "params": {"trigger_object": true}})
		return true
	## "Target creature blocks ~ this turn if able." (Sisters of Stone Death, Hunting Grounds) / "Target creature blocks this turn
	## if able." (Brute Force's cousins): a blocking requirement (CR 509.1c).
	m = _match("^((?:up to one )?target [a-z ,'-]+?) blocks (~ )?this turn if able$", s)
	if m != null:
		var mb := _target(m.get_string(1))
		if mb < 0:
			return false
		_effects.append({"kind": "MUST_BLOCK", "params": {"target": mb, "source_only": m.get_string(2) != ""}})
		return true
	## "Target creature you control can't be blocked this turn." (Jefferies Tube) and other groups the target reader knows.
	m = _match("^((?:up to one )?target [a-z ,'-]+?) can't be blocked this turn$", s)
	if m != null:
		var ub := _target(m.get_string(1))
		if ub < 0:
			return false
		_effects.append({"kind": "PUMP", "params": {"target": ub, "keywords": ["Unblockable"], "duration": "END_OF_TURN"}})
		return true
	## "Target opponent gains control of ~." (Humble Defector, Steal Enchantment's reverse): ~ goes to that player.
	m = _match("^(target opponent|target player) gains control of ~$", s)
	if m != null:
		var gc := _target(m.get_string(1))
		if gc < 0:
			return false
		_effects.append({"kind": "GIVE_CONTROL", "params": {"target": gc}})
		return true
	## "That player exiles the top ten cards of their library." (Raven Guild Master) / "Target opponent exiles the top card of their
	## library.": the same as exiling the top cards of that player's library.
	m = _match("^(that player|target player|target opponent|each opponent|each player) exiles the top (card|(?:two|three|four|five|six|seven|eight|nine|ten|x|\\d+) cards) of their library$", s)
	if m != null:
		return _try("exile the top %s of %s's library" % [m.get_string(2), m.get_string(1).to_lower()])
	## "Exile the top X cards of your library." / "Exile the top card of that player's library." (impulse draw follows)
	m = _match("^exile the top (?:card|(two|three|four|five|six|seven|eight|nine|ten|x|\\d+) cards) of (your|that player's|target player's|target opponent's|each opponent's|each player's) library$", s)
	if m != null and not (m.get_string(1) == "" and m.get_string(2).to_lower() == "your"):
		var et_n: Variant = 1 if m.get_string(1) == "" else ({"expr": "X"} if m.get_string(1).to_lower() == "x" else _num(m.get_string(1)))
		var et_whose := m.get_string(2).to_lower()
		var et := {"n": et_n, "link": true}
		if et_whose == "that player's":
			et["who"] = _that_player_who()
		elif et_whose == "each opponent's":
			et["who"] = "EACH_OPPONENT"
		elif et_whose == "each player's":
			et["who"] = "EACH_PLAYER"
		elif et_whose.begins_with("target"):
			var etp := _target(et_whose.trim_suffix("'s"))
			if etp < 0:
				return false
			et["who"] = "TARGET_%d" % etp
		_effects.append({"kind": "EXILE_TOP", "params": et})
		return true
	## Stuffy Doll: "Whenever ~ is dealt damage, it deals that much damage to the chosen player." / Saskia: "Whenever a creature you
	## control deals combat damage to a player, it deals that much damage to the chosen player." (the creature is the source)
	if _match("^(?:it|~) deals that much damage to the chosen player$", s) != null:
		var cpp := {"n": {"expr": "EVENT_AMOUNT"}, "who": "CHOSEN_PLAYER"}
		if _other_it and not _self_it:
			cpp["from_trigger_object"] = true
		_effects.append({"kind": "DEAL_DAMAGE", "params": cpp})
		return true
	## Curse of Opulence and its cycle: "Each opponent attacking that player does the same." (the effects so far, again, for the
	## attacking player if they're your opponent)
	if _match("^each opponent attacking that player does the same$", s) != null and not _effects.is_empty():
		_effects.append({"kind": "SAME_FOR_ATTACKING_OPPONENT", "params": {}})
		return true
	## "When you next cast an instant or sorcery spell this turn, copy that spell [twice]." (Chandra, the Firebrand; a delayed
	## trigger, CR 603.7) / "... with mana value 3 or less ..."
	## Howl of the Horde's raid: "If you attacked this turn, when you next cast an instant or sorcery spell this turn, copy that spell
	## an additional time.": a second delayed trigger (both go off on that spell).
	m = _match("^if (.+?), when you next cast an? (instant or sorcery|instant|sorcery) spell this turn, copy that spell an additional time$", s)
	if m != null:
		var hcond := _condition(m.get_string(1))
		if hcond.is_empty():
			return false
		_effects.append({"kind": "NEXT_SPELL_COPY", "params": {"types": Array(m.get_string(2).to_lower().split(" or ")), "times": 1, "if_cond": hcond}})
		return true
	m = _match("^when you next cast an? (instant or sorcery|instant|sorcery) spell(?: with mana value (\\d+) or less)? this turn, copy (?:that spell|it)( twice)?(?:\\. you may choose new targets for the copy| and you may choose new targets for the copy)?$", s)
	if m != null:
		var nsp := {"types": m.get_string(1).to_lower().split(" or "), "times": 2 if m.get_string(3) != "" else 1}
		nsp["types"] = Array(nsp["types"])
		if m.get_string(2) != "":
			nsp["mv_max"] = int(m.get_string(2))
		_effects.append({"kind": "NEXT_SPELL_COPY", "params": nsp})
		return true
	## "Until end of turn, you don't lose this mana as steps and phases end." (Colossal Plow, Grand Warlord Radha): the mana just added.
	if _match("^(?:until end of turn, )?you don't lose this mana as steps and phases end(?: until end of turn)?$", s) != null:
		for k in range(_effects.size() - 1, -1, -1):
			if str((_effects[k] as Dictionary).get("kind", "")) == "ADD_MANA":
				((_effects[k] as Dictionary)["params"] as Dictionary)["keep_turn"] = true
				return true
		return false
	## "Target permanent becomes white until end of turn." (Cloudchaser Kestrel) / "Target creature becomes the color of your choice
	## until end of turn." (layer 5, CR 613.1e; a spell as the target isn't offered yet, so "target spell or permanent" stays unread)
	m = _match("^((?:up to one )?target (?:creature|permanent|artifact|enchantment|land|nonland permanent)[a-z ]*?) becomes (white|blue|black|red|green|colorless|the color of your choice)( until end of turn)?$", s)
	if m != null:
		var bct := _target(m.get_string(1))
		if bct < 0:
			return false
		var bcw := m.get_string(2).to_lower()
		var bcols: Array = [] if bcw == "colorless" else ([COLOR_LETTERS[bcw]] if COLOR_LETTERS.has(bcw) else [])
		var bcp := {"target": bct, "colors": bcols, "eot": m.get_string(3) != ""}
		if bcw == "colorless":
			bcp["colorless"] = true
		_effects.append({"kind": "SET_COLOR", "params": bcp})
		return true
	## "Whenever ~ attacks, defending player exiles the top twenty cards of their library." (Ulamog, the Ceaseless Hunger)
	m = _match("^(defending player|each opponent|each player|target opponent|target player) exiles the top (card|two|three|four|five|six|seven|eight|nine|ten|twenty|x|\\d+)(?: cards)? of their library$", s)
	if m != null:
		var etw := m.get_string(2).to_lower()
		var etn: Variant = 1 if etw == "card" else ({"expr": "X"} if etw == "x" else (20 if etw == "twenty" else _num(etw)))
		var etwho_s := m.get_string(1).to_lower()
		var etwho := ""
		if etwho_s.begins_with("target"):
			var etslot := _target(etwho_s)
			if etslot < 0:
				return false
			etwho = "TARGET_%d" % etslot
		else:
			etwho = {"defending player": "DEFENDER", "each opponent": "EACH_OPPONENT", "each player": "EACH_PLAYER"}[etwho_s]
		_effects.append({"kind": "EXILE_TOP", "params": {"n": etn, "who": etwho, "link": true}})
		return true
	## "Choose target creature you control. ..." (Loki, The Inner Light): the target, for the sentences after it ("that creature").
	m = _match("^choose (target [a-z ,'-]+)$", s)
	if m != null:
		return _target(m.get_string(1)) >= 0
	## "Target creature gets -X/-X until end of turn." (Sickening Shoal, Death Wind): X as the spell was cast (CR 107.3).
	## (also "+X/+0": one side X, the other a number)
	m = _match("^(target [a-z ,'-]+?) gets ([+-])(x|\\d+)/([+-])(x|\\d+) until end of turn$", s)
	if m != null and (m.get_string(3).to_lower() == "x" or m.get_string(5).to_lower() == "x"):
		var xt := _target(m.get_string(1))
		if xt < 0:
			return false
		var xp: Variant = {"expr": "X", "mult": -1 if m.get_string(2) == "-" else 1} if m.get_string(3).to_lower() == "x" else (m.get_string(2) + m.get_string(3)).to_int()
		var xtg: Variant = {"expr": "X", "mult": -1 if m.get_string(4) == "-" else 1} if m.get_string(5).to_lower() == "x" else (m.get_string(4) + m.get_string(5)).to_int()
		_effects.append({"kind": "PUMP", "params": {"target": xt, "duration": "END_OF_TURN", "power": xp, "toughness": xtg}})
		return true
	## "Target creature deals damage to itself equal to its power." (Repentance, Kiku)
	m = _match("^(target [a-z ,'-]+?) deals damage to itself equal to its power$", s)
	if m != null:
		var st := _target(m.get_string(1))
		if st < 0:
			return false
		_effects.append({"kind": "DAMAGE_ITSELF", "params": {"target": st}})
		return true
	## "Switch ~'s power and toughness until end of turn." (Aeromoeba)
	if _match("^switch ~'s power and toughness until end of turn$", s) != null:
		_effects.append({"kind": "SWITCH_PT", "params": {"self": true}})
		return true
	## "Whenever ~ blocks a creature, destroy that creature at end of combat." (Infernal Medusa, Cockatrice): marked now, destroyed
	## as the end of combat step begins (TurnManager).
	if _match("^destroy that creature at end of combat$", s) != null and _combat_trigger:
		_effects.append({"kind": "MARK_COMBAT_PARTNER", "params": {"mark": "destroy at end of combat"}})
		return true
	## "Target land you control becomes a 3/3 Elemental creature with haste until end of turn. It's still a land." (Llanowar
	## Loamspeaker) / "Target creature becomes a 4/4 Bird until end of turn" (layers 4 and 7b; a color word is not read here)
	m = _match("^(target [a-z ,'-]+?) becomes an? (\\d+)/(\\d+) ([a-z ]*?)(?:creature|artifact creature)?( with [a-z ,]+?)? until end of turn$", s)
	if m != null:
		var bsubs: Array = []
		for w in m.get_string(4).strip_edges().split(" ", false):
			if str(w) in ["white", "blue", "black", "red", "green", "colorless"]:
				return false
			bsubs.append(_cap(str(w)))
		var bkw: Array = []
		if m.get_string(5) != "":
			bkw = _keywords(m.get_string(5).trim_prefix(" with "))
			if bkw.is_empty():
				return false
		var bct := _target(m.get_string(1))
		if bct < 0:
			return false
		_effects.append({"kind": "BECOME_CREATURE", "params": {"target": bct, "power": int(m.get_string(2)), "toughness": int(m.get_string(3)),
			"keywords": bkw, "subtypes": bsubs, "duration": "END_OF_TURN"}})
		return true
	if _match("^it's still an? (land|artifact|enchantment|creature)$", s) != null and not _effects.is_empty() \
			and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) == "BECOME_CREATURE":
		return true
	## "Creatures you control can't be blocked this turn." (Keeper of Keys) / "Creatures with power 3 or less can't block this turn."
	## (Temur Charm)
	m = _match("^(creatures|[a-z]+s) you control can't be blocked this turn$", s)
	if m != null:
		var cbq := _event_subject(m.get_string(1), true)
		if cbq.is_empty():
			return false
		_effects.append({"kind": "PUMP", "params": {"each": cbq, "keywords": ["Unblockable"], "duration": "END_OF_TURN"}})
		return true
	m = _match("^creatures with power (\\d+) or less can't block this turn$", s)
	if m != null:
		_effects.append({"kind": "PUMP", "params": {"each": {"type": "creature", "power_max": int(m.get_string(1))}, "keywords": ["Can't block"], "duration": "END_OF_TURN"}})
		return true
	## "Creatures you control don't untap during your next untap step." (Rhonas's Last Stand)
	m = _match("^(creatures|[a-z]+s) you control don't untap during your next untap step$", s)
	if m != null:
		var fzq := _event_subject(m.get_string(1), true)
		if fzq.is_empty():
			return false
		_effects.append({"kind": "FREEZE", "params": {"each": fzq}})
		return true
	## "Double target creature's power until end of turn." / "Double ~'s power until end of turn."
	m = _match("^double (target [a-z ,'-]+?|~)'s power until end of turn$", s)
	if m != null:
		if m.get_string(1) == "~":
			_effects.append({"kind": "PUMP", "params": {"self": true, "power": {"expr": "SELF_POWER"}, "duration": "END_OF_TURN"}})
		else:
			var dpt := _target(m.get_string(1))
			if dpt < 0:
				return false
			_effects.append({"kind": "PUMP", "params": {"target": dpt, "power": {"expr": "TARGET_POWER", "target": dpt}, "duration": "END_OF_TURN"}})
		return true
	## "Each opponent discards a card and loses 2 life." (Angrath)
	m = _match("^each opponent discards (a|one|two) cards? and loses (\\d+) life$", s)
	if m != null:
		_effects.append({"kind": "DISCARD", "params": {"n": _num(m.get_string(1)), "who": "EACH_OPPONENT"}})
		_effects.append({"kind": "LOSE_LIFE", "params": {"n": int(m.get_string(2)), "who": "EACH_OPPONENT"}})
		return true
	## "Target player draws a card, then discards a card." (Cephalid Looter)
	m = _match("^(target player|target opponent) draws (a|one|two|three) cards?, then discards (a|one|two|three) cards?$", s)
	if m != null:
		var lp0 := _target(m.get_string(1))
		if lp0 < 0:
			return false
		_effects.append({"kind": "DRAW", "params": {"n": _num(m.get_string(2)), "who": "TARGET_%d" % lp0}})
		_effects.append({"kind": "DISCARD", "params": {"n": _num(m.get_string(3)), "who": "TARGET_%d" % lp0}})
		return true
	## "Each player shuffles their hand and graveyard into their library." (Jace, the Living Guildpact's -8 before "You draw seven")
	if _match("^each player shuffles their hand and graveyard into their library$", s) != null:
		_effects.append({"kind": "WHEEL_SHUFFLE", "params": {"n": 0}})
		return true
	## "You may have it fight target creature you don't control." (Affectionate Indrik) / "you may have it deal 1 damage to ..."
	m = _match("^have (?:it|~) (fight|deal) (.+)$", s)
	if m != null and (_self_it or _targets.is_empty()):
		return _clause_body("~ %s %s" % ["fights" if m.get_string(1).to_lower() == "fight" else "deals", m.get_string(2)])
	## "Untap target attacking creature. Prevent all combat damage that would be dealt to and dealt by that creature this turn."
	## (Maze of Ith) / "Prevent all damage target creature would deal this turn." (CR 615)
	m = _match("^prevent all (combat )?damage that would be dealt to and dealt by (?:that creature|it) this turn$", s)
	if m != null and not _targets.is_empty():
		var mz := _targets.size() - 1
		_effects.append({"kind": "PREVENT", "params": {"to": "TARGET_%d" % mz, "combat_only": m.get_string(1) != ""}})
		_effects.append({"kind": "PREVENT", "params": {"to": "FROM_TARGET_%d" % mz, "combat_only": m.get_string(1) != ""}})
		return true
	m = _match("^prevent all (combat )?damage (target [a-z ,'-]+?) would deal this turn$", s)
	if m != null:
		var pd := _target(m.get_string(2))
		if pd < 0:
			return false
		_effects.append({"kind": "PREVENT", "params": {"to": "FROM_TARGET_%d" % pd, "combat_only": m.get_string(1) != ""}})
		return true
	## "~ can block an additional creature this turn." (Luminous Guardian) / "Target creature can block any number of creatures this
	## turn." (RulesEngine._extra_blocks)
	m = _match("^(~|target [a-z ,'-]+?) can block (an additional creature|any number of creatures) this turn$", s)
	if m != null:
		var bmark := "block_any_turn" if m.get_string(2).begins_with("any") else "block_extra_turn"
		if m.get_string(1) == "~":
			_effects.append({"kind": "MARK_TURN", "params": {"self": true, "mark": bmark}})
		else:
			var bt := _target(m.get_string(1))
			if bt < 0:
				return false
			_effects.append({"kind": "MARK_TURN", "params": {"target": bt, "mark": bmark}})
		return true
	## "Whenever equipped creature is dealt damage, it deals that much damage to any target." (Blazing Sunsteel): the creature the
	## trigger is about deals it.
	m = _match("^it deals that much damage to (any target|target .+)$", s)
	if m != null and not _self_it and _targets.is_empty():
		var bs := _target(m.get_string(1))
		if bs < 0:
			return false
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": {"expr": "EVENT_AMOUNT"}, "target": bs, "from_trigger_object": true}})
		return true
	## "When ~ blocks, destroy it at end of combat." (Cinder Wall)
	if _self_it and _targets.is_empty() and _match("^destroy (?:it|~) at end of combat$", s) != null:
		_effects.append({"kind": "MARK_TURN", "params": {"self": true, "mark": "destroy at end of combat"}})
		return true
	## "Whenever ~ blocks a creature, that creature doesn't untap during its controller's next untap step." (Labyrinth Minotaur)
	if _combat_trigger and _match("^that creature doesn't untap during its controller's next untap step$", s) != null:
		_effects.append({"kind": "MARK_COMBAT_PARTNER", "params": {"mark": "frozen"}})
		return true
	## "untap that creature" / "put a +1/+1 counter on that creature" about the creature the trigger is about (Finest Hour)
	m = _match("^(untap|tap) that creature$", s)
	if m != null and _other_it and _targets.is_empty():
		_effects.append({"kind": "UNTAP" if m.get_string(1).to_lower() == "untap" else "TAP", "params": {"trigger_object": true}})
		return true
	## "When you draw a card, destroy ~." (Fasting) / "Then destroy ~ if it has five or more hunger counters on it."
	if _match("^destroy ~$", s) != null:
		_effects.append({"kind": "DESTROY", "params": {"self": true}})
		return true
	## "Then if it has three or more +1/+1 counters on it, sacrifice ~." (the Ordeals)
	m = _match("^(?:then )?if (.+?), sacrifice ~$", s)
	if m != null:
		var osc := _condition(m.get_string(1))
		if not osc.is_empty():
			_effects.append({"kind": "SACRIFICE", "params": {"self": true, "if_cond": osc}})
			return true
	m = _match("^destroy ~ if (.+)$", s)
	if m != null:
		var dsc := _condition(m.get_string(1))
		if not dsc.is_empty():
			_effects.append({"kind": "DESTROY", "params": {"self": true, "if_cond": dsc}})
			return true
	## "Whenever ~ deals combat damage to a creature, destroy that creature at end of combat." (Ohran Viper)
	if _match("^destroy that creature at end of combat$", s) != null and _damaged_creature:
		_effects.append({"kind": "MARK_COMBAT_PARTNER", "params": {"mark": "destroy at end of combat", "trigger_object": true}})
		return true
	## "Whenever ~ blocks, return it to its owner's hand at end of combat." (Wall of Junk): done as the end of combat step begins.
	if _match("^return (?:it|~) to its owner's hand at end of combat$", s) != null and _self_it:
		_effects.append({"kind": "MARK_TURN", "params": {"self": true, "mark": "return_hand_end_combat"}})
		return true
	## "Look at target opponent's hand." (Gitaxian Probe, Sorcerous Sight): shown like a reveal (the owner already knows it).
	m = _match("^look at (target (?:player|opponent))'s hand$", s)
	if m != null:
		var lh := _target(m.get_string(1))
		if lh < 0:
			return false
		_effects.append({"kind": "REVEAL_HAND", "params": {"target": lh}})
		return true
	## "Tap target creature. Exile it." / "... exile that card": the last target.
	if _match("^exile (?:it|that creature|that permanent)$", s) != null and not _targets.is_empty() and not _self_it:
		_effects.append({"kind": "MOVE_ZONE", "params": {"target": _targets.size() - 1, "to": "EXILE"}})
		return true
	## "Each player shuffles their hand and graveyard into their library, then draws seven cards." (Timetwister, Game Plan)
	m = _match("^each player shuffles their hand and graveyard into their library, then draws (a|one|two|three|four|five|six|seven|\\d+) cards?$", s)
	if m != null:
		_effects.append({"kind": "WHEEL_SHUFFLE", "params": {"n": _num(m.get_string(1))}})
		return true
	## "That player loses half their life, rounded up." / "Target player loses half their life, rounded up." (Quietus Spike)
	m = _match("^(that player|target player|target opponent|each opponent) loses half (?:their|his or her) life, rounded (up|down)$", s)
	if m != null:
		var hwho := m.get_string(1).to_lower()
		var hparams := {"n": {"expr": "HALF_LIFE_UP" if m.get_string(2).to_lower() == "up" else "HALF_LIFE_DOWN"}}
		if hwho.begins_with("target"):
			var ht := _target(hwho)
			if ht < 0:
				return false
			hparams["target"] = ht
		else:
			hparams["who"] = "EACH_OPPONENT" if hwho == "each opponent" else _that_player_who()
		_effects.append({"kind": "LOSE_LIFE", "params": hparams})
		return true
	## "Target creature's owner puts it on their choice of the top or bottom of their library." (Misleading Motes)
	m = _match("^(target [a-z ,'-]+?)'s owner puts it on (?:their|his or her) choice of the top or bottom of (?:their|his or her) library$", s)
	if m != null:
		var tb := _target(m.get_string(1))
		if tb < 0:
			return false
		_effects.append({"kind": "TOP_OR_BOTTOM", "params": {"target": tb}})
		return true
	## "Add two mana of any one color." (one color for all of it, CR 106.1b)
	m = _match("^add (two|three|four|five) mana of any one color$", s)
	if m != null:
		_effects.append({"kind": "ADD_MANA", "params": {"mana": "{W|U|B|R|G}", "same_times": {"two": 2, "three": 3, "four": 4, "five": 5}[m.get_string(1).to_lower()]}})
		return true
	## "Destroy target creature. It can't be regenerated." / "Destroy all creatures. They can't be regenerated." (CR 701.19c)
	## (in a trigger about the card itself "it" has become "~": Phage's "destroy that creature. It can't be regenerated.")
	if _match("^(?:it|~|they|that creature|those creatures) can't be regenerated(?: this turn)?$", s) != null and not _effects.is_empty():
		var lk := str((_effects[_effects.size() - 1] as Dictionary).get("kind", ""))
		if lk in ["DESTROY", "DESTROY_ALL"]:
			((_effects[_effects.size() - 1] as Dictionary)["params"] as Dictionary)["no_regen"] = true
			return true
		if lk == "DEAL_DAMAGE" and ((_effects[_effects.size() - 1] as Dictionary)["params"] as Dictionary).has("target"):
			## "~ deals 3 damage to target creature. It can't be regenerated this turn." — marked before the damage is dealt.
			var dmg_t := int(((_effects[_effects.size() - 1] as Dictionary)["params"] as Dictionary)["target"])
			_effects.insert(_effects.size() - 1, {"kind": "MARK_TURN", "params": {"target": dmg_t, "mark": "no_regen_turn"}})
			return true
	## "When ~ is put into a graveyard from anywhere, shuffle it into its owner's library." (Dread, the Eldrazi titans)
	if _match("^shuffle (?:it|~) into its owner's library$", s) != null and _self_it and _targets.is_empty():
		_effects.append({"kind": "SELF_TO_LIBRARY_SHUFFLE", "params": {}})
		return true
	## "~ gets +1/+1 until end of turn and can't be blocked this turn." (Nimrodel Watcher)
	m = _match("^~ gets ([+-]\\d+)/([+-]\\d+) until end of turn and can't be blocked this turn$", s)
	if m != null:
		_effects.append({"kind": "PUMP", "params": {"self": true, "power": int(m.get_string(1)), "toughness": int(m.get_string(2)),
			"keywords": ["Unblockable"], "duration": "END_OF_TURN"}})
		return true
	## "Tap up to two target creatures. Those creatures don't untap during their controller's next untap step." (Snow Day)
	if _match("^(?:those|the) (?:creatures|permanents|lands) don't untap during their controllers?'s? next untap step$", s) != null and _targets.size() >= 1:
		for ti in _targets.size():
			_effects.append({"kind": "FREEZE", "params": {"target": ti}})
		return true
	## "Roll a d20." with its result table on the lines below (CR 706): each row is read like a mode; the row the roll lands in runs.
	m = _match("^(?:you )?roll a (d4|d6|d8|d10|d12|d20|four-sided die|six-sided die|eight-sided die|ten-sided die|twelve-sided die|20-sided die|twenty-sided die)$", s)
	if m != null and not die_table.is_empty():
		var sides_words := {"four-sided die": 4, "six-sided die": 6, "eight-sided die": 8, "ten-sided die": 10, "twelve-sided die": 12,
			"20-sided die": 20, "twenty-sided die": 20}
		var die := m.get_string(1).to_lower()
		var sides := int(sides_words.get(die, int(die.substr(1)) if die.begins_with("d") else 0))
		var rows: Array = []
		for row in die_table:
			var rd := OracleIr.new()
			rd._self_it = _self_it
			rd._other_it = _other_it
			if not rd._read_effects(str((row as Dictionary).text)):
				return false
			rows.append({"min": int((row as Dictionary)["min"]), "max": int((row as Dictionary)["max"]), "text": str((row as Dictionary).text),
				"effects": rd._effects, "targets": rd._targets})
		_effects.append({"kind": "ROLL_DIE", "params": {"sides": sides, "table": rows}})
		return true
	## "Exile target creature. Return that card to the battlefield under its owner's control at the beginning of the next end step."
	## (CR 603.7 delayed trigger; the card that was exiled, as the new object it became)
	m = _match("^return (?:that card|it|the exiled card|that creature) to the battlefield under its owner's control at the beginning of the next end step$", s)
	if m != null and not _effects.is_empty():
		var lastfx: Dictionary = _effects[_effects.size() - 1]
		## (also after "Exile ~." on a permanent's own ability: Stenn, Paranoid Partisan)
		if (str(lastfx.get("kind", "")) == "MOVE_ZONE" and str((lastfx.get("params", {}) as Dictionary).get("to", "")) == "EXILE") \
				or str(lastfx.get("kind", "")) == "SELF_EXILE_ON_RESOLVE":
			_effects.append({"kind": "DELAY", "params": {"step": "END", "whose": "ANY", "action": "RETURN_BATTLEFIELD", "ref": "LAST_MOVED"}})
			return true
	## "Return target Vehicle card from your graveyard to the battlefield. ... Return it to its owner's hand at the beginning of your
	## next end step." (Greasefang) / "Whenever another multicolored creature you control dies, return it to its owner's hand at the
	## beginning of the next end step." (Rienne)
	m = _match("^return (?:it|that card|that creature) to its owner's hand at the beginning of (the|your) next end step$", s)
	if m != null:
		var whose := "YOURS" if m.get_string(1).to_lower() == "your" else "ANY"
		var kinds_before: Array = []
		for ef in _effects:
			kinds_before.append(str((ef as Dictionary).get("kind", "")))
		if _died_other and _effects.is_empty():
			_effects.append({"kind": "DELAY", "params": {"step": "END", "whose": whose, "action": "RETURN_HAND_FROM_GRAVEYARD", "ref": "DIED_CARD"}})
			return true
		## "When ~ dies, return it to its owner's hand at the beginning of the next end step." (The Scorpion God): the card itself.
		if _self_dies and _effects.is_empty():
			_effects.append({"kind": "DELAY", "params": {"step": "END", "whose": whose, "action": "RETURN_HAND_FROM_GRAVEYARD", "ref": "SELF"}})
			return true
		if kinds_before.has("RETURN_FROM_GRAVEYARD") or kinds_before.has("RETURN_DIED"):
			_effects.append({"kind": "DELAY", "params": {"step": "END", "whose": whose, "action": "RETURN_HAND", "ref": "LAST_MOVED"}})
			return true
	## "~ can attack this turn as though it didn't have defender." / "Target creature can attack this turn as though ..."
	m = _match("^(~|it|(?:up to one )?target [a-z ]+?) can attack this turn as though (?:it|they) didn't have defender$", s)
	if m != null:
		var who_d := m.get_string(1).to_lower()
		if who_d == "~" or (who_d == "it" and _self_it and _targets.is_empty()):
			_effects.append({"kind": "MARK_TURN", "params": {"self": true, "mark": "ignore_defender_turn"}})
			return true
		var dt := _target(m.get_string(1)) if who_d.contains("target") else (_targets.size() - 1 if who_d == "it" else -1)
		if dt < 0:
			return false
		_effects.append({"kind": "MARK_TURN", "params": {"target": dt, "mark": "ignore_defender_turn"}})
		return true
	## "Copy target instant or sorcery spell [you control] [twice]." (CR 707.10) — the copy is put on the stack by its controller;
	## its targets are picked like any copy's (PreconEffects.copy_spell).
	m = _match("^copy target (instant or sorcery |instant |sorcery )?spell( you control| an opponent controls)?( twice)?$", s)
	if m != null:
		var cq := {}
		match m.get_string(1).strip_edges().to_lower():
			"instant or sorcery":
				cq["any"] = [{"type": "instant"}, {"type": "sorcery"}]
			"instant":
				cq["type"] = "instant"
			"sorcery":
				cq["type"] = "sorcery"
		if m.get_string(2) != "":
			cq["stack_controller"] = "YOU" if m.get_string(2).contains("you control") else "OPPONENT"
		var ct := _add_target("SPELL_ON_STACK", cq)
		if ct < 0:
			return false
		_effects.append({"kind": "COPY_TARGET_SPELL", "params": {"target": ct, "n": 2 if m.get_string(3) != "" else 1}})
		return true
	## "You may choose new targets for the copy." after a copy: the copy's targets are chosen as it's made.
	if _match("^(?:you may )?choose new targets for the (?:copy|copies)$", s) != null and not _effects.is_empty() \
			and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) in ["COPY_TARGET_SPELL", "COPY_SPELL_N", "NEXT_SPELL_COPY"]:
		return true
	## "If that spell is countered this way, exile it instead of putting it into its owner's graveyard." (Deny the Divine,
	## Dissipate): the counter just read exiles the spell.
	if _match("^if (?:that spell|it) is countered this way, exile it instead of putting it into its owner's graveyard$", s) != null \
			and not _effects.is_empty() and str((_effects[_effects.size() - 1] as Dictionary).get("kind", "")) == "COUNTER_SPELL":
		((_effects[_effects.size() - 1] as Dictionary)["params"] as Dictionary)["exile"] = true
		return true
	## "Counter target activated or triggered ability." (Stifle) / "... activated ability you don't control" / "triggered ability".
	m = _match("^counter target (activated or triggered|activated|triggered) ability( you don't control| an opponent controls)?$", s)
	if m != null:
		var akind := m.get_string(1).to_lower()
		var ab_q := {"activated": akind != "triggered", "triggered": akind != "activated"}
		if m.get_string(2) != "":
			ab_q["opponents"] = true
		var ca := _add_target("ABILITY_ON_STACK", ab_q)
		if ca < 0:
			return false
		_effects.append({"kind": "COUNTER_SPELL", "params": {"target": ca}})
		return true

	# Hideaway payoff: "play the exiled card without paying its mana cost [if creatures you control have total power N or greater]".
	m = _match("^play the exiled card without paying its mana cost(?: if creatures you control have total power (\\d+) or greater)?$", s)
	if m != null:
		var hp := {}
		if m.get_string(1) != "":
			hp["min_total_power"] = int(m.get_string(1))
		_effects.append({"kind": "PLAY_HIDDEN", "params": hp})
		return true

	# Mill, discard, surveil.
	m = _match("^(?:you )?surveil (\\d+)$", s)
	if m != null:
		_effects.append({"kind": "SURVEIL", "params": {"n": int(m.get_string(1))}})
		return true
	m = _match("^(each opponent|you) mills? (a|an|one|two|three|four|five|six|seven|eight|nine|ten|\\d+|x) cards?$", s)
	if m != null:
		## ("each opponent mills X cards, where X is the amount of life you gained this turn": X from the rewrite)
		_effects.append({"kind": "MILL", "params": {"n": _amt(m.get_string(2)), "who": "EACH_OPPONENT" if m.get_string(1).to_lower() == "each opponent" else "CONTROLLER"}})
		return true
	m = _match("^(each opponent|you) discards? (a|an|one|two|three|four|five|\\d+|x) cards?$", s)
	if m != null:
		_effects.append({"kind": "DISCARD", "params": {"n": _amt(m.get_string(2)), "who": "EACH_OPPONENT" if m.get_string(1).to_lower() == "each opponent" else "CONTROLLER"}})
		return true

	# CR 724: the monarch.
	if _match("^you become the monarch$", s) != null:
		_effects.append({"kind": "BECOME_MONARCH", "params": {}})
		return true

	# CR 701.57: discover.
	m = _match("^(?:you may )?discover (\\d+|x)(?:, where x is (?:that creature's|its|~'s) (toughness|power))?$", s)
	if m != null:
		var dn: Variant = int(m.get_string(1)) if m.get_string(1).is_valid_int() else 0
		if not m.get_string(1).is_valid_int():
			if m.get_string(2) == "":
				return false
			dn = {"expr": "TRIGGER_TOUGHNESS" if m.get_string(2).to_lower() == "toughness" else "TRIGGER_POWER"}
		_effects.append({"kind": "DISCOVER", "params": {"n": dn}})
		return true

	if _match("^choose a color$", s) != null:
		_effects.append({"kind": "CHOOSE_COLOR", "params": {}})
		return true
	# Choose a creature type (the "As ~ enters" line wraps this).
	if _match("^choose a creature type$", s) != null:
		_effects.append({"kind": "CHOOSE_TYPE", "params": {"auto": true}})
		return true

	# "for each opponent, exile up to one target nonland permanent that player controls until ~ leaves."
	m = _match("^for each opponent, exile up to one target (nonland permanent|permanent|creature|artifact|enchantment|land) that player controls until ~ leaves the battlefield$", s)
	if m != null:
		var es := _add_permanent(m.get_string(1), true)
		if es < 0:
			return false
		_targets[es]["optional"] = true
		_effects.append({"kind": "EXILE_UNTIL_LEAVES", "params": {"target": es}})
		return true

	return false


## An amount word: a number, or X (the X paid for the spell / ability, or what a "where X is ..." clause defined).
func _amt(word: String) -> Variant:
	if word.to_lower() == "x":
		return _x_override if _x_override != null else {"expr": "X"}
	return _num(word)


## The sources a prevention covers: "creatures", "attacking creatures", "artifact sources", "sources you don't control" (a spell is
## a source too, so "sources" is no card type). {} when not understood.
func _source_group(phrase: String) -> Dictionary:
	var p := phrase.strip_edges().to_lower()
	var sm := _match("^((?:[a-z]+ )?)sources?(?: (you control|you don't control|your opponents control|an opponent controls))?$", p)
	if sm != null:
		var sq := {}
		var adj := sm.get_string(1).strip_edges()
		if adj != "":
			if not (adj in ["artifact", "creature", "enchantment", "land", "planeswalker", "white", "blue", "black", "red", "green"]):
				return {}
			if COLOR_LETTERS.has(adj):
				sq["color"] = COLOR_LETTERS[adj]
			else:
				sq["type"] = adj
		var who := sm.get_string(2)
		if who == "you control":
			sq["controller"] = "SOURCE_CONTROLLER"
		elif who != "":
			sq["controller"] = "OPPONENT"
		if sq.is_empty():
			sq["any"] = [{}]
		return sq
	return _event_subject(p, false)


## "-" / "+" and "x" / "3" from a "+X/-3" pump: an int, or the X expression (negated for "-").
func _signed_amt(sign: String, word: String) -> Variant:
	if word.to_lower() != "x":
		return int(word) * (-1 if sign == "-" else 1)
	var xe: Variant = _amt("x")
	if sign != "-":
		return xe
	var neg := (xe as Dictionary).duplicate(true)
	neg["mult"] = -int(neg.get("mult", 1))
	if neg.has("add"):
		neg["add"] = -int(neg["add"])
	return neg


## "the number of creatures you control" / "card in your graveyard" / "basic land types among lands you control" as a
## counting expression, or null when it isn't understood.
func _count_expr(phrase: String) -> Variant:
	var p := phrase.strip_edges().to_lower()
	## "for each color among permanents you control" (Rime Chill) / "the number of colors among Allies you control"; "the number of
	## differently named lands you control" (The Traveler). (AbilityExecutor counts them; a static that needs a plain query can't)
	var amc := _match("^colors? among ([a-z ]+ you control)$", p)
	if amc != null:
		var amq := _event_subject(amc.get_string(1), true)
		return {"expr": "COLORS_AMONG", "among": amq} if not amq.is_empty() else null
	var dnl := _match("^differently named ([a-z ]+ you control)$", p)
	if dnl != null:
		var dnq := _event_subject(dnl.get_string(1), true)
		return {"expr": "DISTINCT_NAMES", "among": dnq} if not dnq.is_empty() else null
	if p == "basic land types among lands you control":
		return {"expr": "DOMAIN"}
	if p == "experience counters you have":
		return {"expr": "EXPERIENCE"}
	## "the number of opponents you have" (the players still in the game other than you)
	if p == "opponents you have":
		return {"expr": "OPPONENTS"}
	## "where X is the amount of life you gained this turn" (PlayerState.life_gained_this_turn)
	if p in ["life you gained this turn", "life you've gained this turn"]:
		return {"expr": "LIFE_GAINED_TURN"}
	## "for each creature in your party" (CR 700.8)
	if p == "creature in your party" or p == "creatures in your party":
		return {"expr": "PARTY"}
	## "for each +1/+1 counter on it" (Marketback Walker) / "for each charge counter on ~": counters on the source itself.
	var sc := _match("^([a-z+/-]+|\\+1/\\+1|-1/-1) counters? on (?:it|~)$", p)
	if sc != null and (_self_it or not p.ends_with(" it")):
		return {"expr": "SELF_COUNTERS", "name": sc.get_string(1)}
	if p in ["creature blocking it", "creatures blocking it", "creature blocking ~"]:
		return {"expr": "BLOCKER_COUNT"}
	## Converge (an ability word, CR 207.2c): "for each color of mana spent to cast it".
	if p in ["color of mana spent to cast it", "color of mana spent to cast ~", "color of mana spent to cast this spell"]:
		return {"expr": "COLORS_SPENT"}
	## "for each Aura attached to it" / "... Equipment attached to it" / "... Aura and Equipment attached to it".
	var att := _match("^(aura|equipment|aura and equipment|aura or equipment)s? attached to (?:it|~)$", p)
	if att != null:
		var aq := {"attached_to_source": true}
		if att.get_string(1) == "aura" or att.get_string(1) == "equipment":
			aq["subtype"] = _cap(att.get_string(1))
		else:
			aq["any"] = [{"subtype": "Aura"}, {"subtype": "Equipment"}]
		return {"query": aq}
	## "the number of Zombies on the battlefield plus the number of Zombie cards in all graveyards": two counts added.
	var plus_at := p.find(" plus the number of ")
	if plus_at > 0:
		var left: Variant = _count_expr(p.substr(0, plus_at))
		var right: Variant = _count_expr(p.substr(plus_at + 20))
		if left is Dictionary and right is Dictionary and (left as Dictionary).has("query") and (right as Dictionary).has("query"):
			((left as Dictionary)["query"] as Dictionary)["plus"] = (right as Dictionary)["query"]
			return left
		return null
	## "for each artifact they control" / "... land that player controls" on "Whenever ~ deals combat damage to a player": the
	## permanents of the player who was dealt the damage (counted on the battlefield, AbilityExecutor COUNT via _each).
	if _damaged_player and (p.ends_with(" they control") or p.ends_with(" that player controls")):
		var tpc: Variant = _count_expr(p.trim_suffix(" they control").trim_suffix(" that player controls") + " you control")
		if tpc is Dictionary and (tpc as Dictionary).has("query") and str(((tpc as Dictionary)["query"] as Dictionary).get("controller", "")) == "SOURCE_CONTROLLER":
			((tpc as Dictionary)["query"] as Dictionary)["controller"] = "TRIGGER_PLAYER"
			return tpc
		return null
	var any_controller := false
	p = p.replace(" your opponents control", " an opponent controls").replace(" in your opponents' graveyards", " in opponents' graveyards")
	if p.ends_with(" on the battlefield"):
		p = p.trim_suffix(" on the battlefield")
		any_controller = true
	var zone := ""
	var owners := ""
	for z in [[" in your graveyard", "GRAVEYARD"], [" in opponents' graveyards", "GRAVEYARD"], [" in all graveyards", "GRAVEYARD"], [" in your hand", "HAND"], [" in exile", "EXILE"]]:
		if p.ends_with(str(z[0])):
			p = p.trim_suffix(str(z[0]))
			zone = str(z[1])
			if str(z[0]).contains("opponents'"):
				owners = "OPPONENTS"
			elif str(z[0]).contains("all graveyards"):
				owners = "ALL"
	var words: Array = []
	var other := false
	for part in p.split(" ", false):
		var word := str(part)
		if word == "other":
			other = true
			continue
		words.append(_singular_type(word).to_lower() if word.ends_with("s") and not word.ends_with("ss") and not word in ["controls", "its"] else word)
	var q: Dictionary
	if zone != "":
		## "cards in your graveyard" / "creature cards in your graveyard"
		var kinds: Array = []
		for w in words:
			if str(w) != "card" and str(w) != "and":
				kinds.append(str(w))
		q = {"zone": zone}
		if owners != "":
			q["owners"] = owners
		## "instant and sorcery cards in your graveyard": either type counts.
		if kinds.size() > 1 and kinds.all(func(k) -> bool: return str(k) in ["instant", "sorcery", "creature", "artifact", "enchantment", "land", "planeswalker"]):
			q["type_any"] = kinds
		elif kinds.size() == 1 and kinds[0] in BASE_TYPES:
			q["type"] = kinds[0]
		elif not kinds.is_empty():
			## "Zombie cards in your graveyard" / "instant cards" / "permanent cards" / "historic cards"
			var kq := {} if words.has("and") else _general_query("target " + " ".join(PackedStringArray(kinds)))
			if kq.is_empty():
				return null
			q.merge(kq)
	else:
		q = _general_query("target " + " ".join(PackedStringArray(words)))
		if q.is_empty():
			return null
		## Attackers on your own turn are yours: "each other attacking Goblin".
		if q.has("attacking") and not q.has("controller") and not any_controller:
			q["controller"] = "SOURCE_CONTROLLER"
		if not q.has("controller") and not p.contains("opponent") and not any_controller:
			return null
	if other:
		q["other"] = true
	return {"query": q}


func _damage(n: Variant, rest: String) -> bool:
	var r := rest.to_lower().strip_edges()
	if r == "each opponent":
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": n, "who": "EACH_OPPONENT"}})
		return true
	if r == "each other opponent":
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": n, "who": "EACH_OTHER_OPPONENT"}})
		return true
	## "... deals 1 damage to each creature [without flying] defending player controls" (Ronin Cliffrider, Scalding Salamander): at a
	## two-seat table the defending player is the opponent.
	var edp := _match("^each creature( without flying| with flying)? defending player controls$", r)
	if edp != null:
		var edq := {"type": "creature", "controller": "OPPONENT"}
		if edp.get_string(1) == " without flying":
			edq["not_keyword"] = "Flying"
		elif edp.get_string(1) == " with flying":
			edq["keyword"] = "Flying"
		_effects.append({"kind": "DEAL_DAMAGE_EACH", "params": {"n": n, "query": edq}})
		return true
	## "it deals that much damage to each creature that player controls" (Balefire Dragon): the player the trigger is about.
	if r == "each creature that player controls" and _damaged_player:
		_effects.append({"kind": "DEAL_DAMAGE_EACH", "params": {"n": n, "query": {"type": "creature", "controller": "TRIGGER_PLAYER"}}})
		return true
	## "~ deals X damage to you" (after an amount rewrite: "... to you for each Treasure you control", Black Market Tycoon)
	if r == "you":
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": n, "who": "CONTROLLER"}})
		return true
	if r == "each other creature":
		_effects.append({"kind": "DEAL_DAMAGE_EACH", "params": {"n": n, "query": {"type": "creature", "other": true}}})
		return true
	if r == "each creature":
		_effects.append({"kind": "DEAL_DAMAGE_EACH", "params": {"n": n, "query": {"type": "creature"}}})
		return true
	## "~ deals 5 damage to each planeswalker." (Flame Blitz) / "... each planeswalker your opponents control"
	if r in ["each planeswalker", "each planeswalker your opponents control", "each planeswalker you don't control"]:
		var pwq := {"type": "planeswalker"}
		if r != "each planeswalker":
			pwq["controller"] = "OPPONENT"
		_effects.append({"kind": "DEAL_DAMAGE_EACH", "params": {"n": n, "query": pwq}})
		return true
	if r == "each player":
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": n, "who": "EACH_PLAYER"}})
		return true
	if r == "defending player":
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": n, "who": "DEFENDER"}})
		return true
	if r == "each creature and each player":
		_effects.append({"kind": "DEAL_DAMAGE_EACH", "params": {"n": n, "query": {"type": "creature"}}})
		_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": n, "who": "EACH_PLAYER"}})
		return true
	## "~ deals 2 damage to each creature target opponent controls." (Savage Alliance) / "... each creature and planeswalker target
	## player controls"
	var etp := _match("^each creature( and planeswalker)? (target player|target opponent) controls$", r)
	if etp != null:
		var etp_slot := _target(etp.get_string(2))
		if etp_slot < 0:
			return false
		var etq := {"controller": "TARGET_%d" % etp_slot}
		if etp.get_string(1) != "":
			etq["type_any"] = ["creature", "planeswalker"]
		else:
			etq["type"] = "creature"
		_effects.append({"kind": "DEAL_DAMAGE_EACH", "params": {"n": n, "query": etq}})
		return true
	## "~ deals 3 damage to each creature and planeswalker [you don't control / your opponents control]." / "... to each creature,
	## planeswalker, and battle." (Splatter Technique, Riveteers Confluence)
	## (battles aren't modelled - no defense counters, CR 310 - so "..., and battle" stays unread)
	var ecp := _match("^each creature and planeswalker( you don't control| your opponents control| you control)?$", r)
	if ecp != null:
		var ecq := {"type_any": ["creature", "planeswalker"]}
		if ecp.get_string(1) == " you control":
			ecq["controller"] = "SOURCE_CONTROLLER"
		elif ecp.get_string(1) != "":
			ecq["controller"] = "OPPONENT"
		_effects.append({"kind": "DEAL_DAMAGE_EACH", "params": {"n": n, "query": ecq}})
		return true
	var em := _match("^each creature(?: (with|without) ([a-z ]+?))?( you don't control| you control)?( and each player)?$", r)
	if em != null:
		if em.get_string(4) != "":
			_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": n, "who": "EACH_PLAYER"}})
		var eq := {"type": "creature"}
		if em.get_string(1) != "":
			if not em.get_string(2) in KEYWORDS:
				return false
			eq["keyword" if em.get_string(1) == "with" else "not_keyword"] = _cap(em.get_string(2)) if not " " in em.get_string(2) else em.get_string(2).substr(0, 1).to_upper() + em.get_string(2).substr(1)
		if em.get_string(3) == " you control":
			eq["controller"] = "SOURCE_CONTROLLER"
		elif em.get_string(3) != "":
			eq["controller"] = "OPPONENT"
		_effects.append({"kind": "DEAL_DAMAGE_EACH", "params": {"n": n, "query": eq}})
		return true
	## "each nonartifact creature and each player", "each creature you don't control": any adjectives, optional players.
	var eg := _match("^each ((?:[a-z-]+ )*creature)(?: (you control|your opponents control|an opponent controls|you don't control))?( and each player)?$", r)
	if eg != null:
		var egq := _event_subject(eg.get_string(1) + (" " + eg.get_string(2) if eg.get_string(2) != "" else ""), false)
		if not egq.is_empty():
			if eg.get_string(2) == "you don't control":
				egq["controller"] = "OPPONENT"
			_effects.append({"kind": "DEAL_DAMAGE_EACH", "params": {"n": n, "query": egq}})
			if eg.get_string(3) != "":
				_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": n, "who": "EACH_PLAYER"}})
			return true
	var slot := _target(rest)
	if slot < 0:
		return false
	_effects.append({"kind": "DEAL_DAMAGE", "params": {"n": n, "target": slot}})
	return true


func _counters(n: Variant, where: String, kind: String = "+1/+1") -> bool:
	var w := where.to_lower().strip_edges()
	## "Put a +1/+1 counter on enchanted creature": the creature the Aura / Equipment is attached to.
	if w == "enchanted creature" or w == "equipped creature" or w == "enchanted permanent":
		_effects.append({"kind": "PUT_COUNTER", "params": {"name": kind, "n": n, "attached": true}})
		return true
	if w == "~" or w == "it":
		_effects.append({"kind": "PUT_COUNTER", "params": {"name": kind, "n": n, "self": true}})
		return true
	## "Whenever another creature you control enters, put a +1/+1 counter on that creature." (Good-Fortune Unicorn): the creature
	## the trigger is about.
	if w in ["that creature", "that permanent"] and _other_it and _targets.is_empty():
		_effects.append({"kind": "PUT_COUNTER", "params": {"name": kind, "n": n, "trigger_object": true}})
		return true
	## "~ deals 2 damage to target creature. Put a -1/-1 counter on that creature.": the permanent just targeted.
	if w in ["that creature", "that permanent"] and not _other_it and not _targets.is_empty() \
			and str((_targets[_targets.size() - 1] as Dictionary).get("kind", "")) == "PERMANENT":
		_effects.append({"kind": "PUT_COUNTER", "params": {"name": kind, "n": n, "target": _targets.size() - 1}})
		return true
	## "Tap one or two target creatures. Put a stun counter on each of them." (Succumb to the Cold): every permanent target so far.
	if w in ["each of them", "each of those creatures", "each of those permanents"] and not _targets.is_empty():
		var put_n := 0
		for ts in _targets.size():
			if str((_targets[ts] as Dictionary).get("kind", "")) == "PERMANENT":
				_effects.append({"kind": "PUT_COUNTER", "params": {"name": kind, "n": n, "target": ts}})
				put_n += 1
		return put_n > 0
	## "Put a +1/+1 counter on each creature each opponent controls." (Aku Djinn)
	var eoc := _match("^each (creature|permanent) (?:each opponent|your opponents) controls?$", w)
	if eoc != null:
		var eoq := {"controller": "OPPONENT"}
		if eoc.get_string(1) == "creature":
			eoq["type"] = "creature"
		_effects.append({"kind": "PUT_COUNTER", "params": {"name": kind, "n": n, "each": eoq}})
		return true
	## "Put a +1/+1 counter on each creature target player controls." (Twisted Fates' wording): the group that player controls.
	var tpc := _match("^each (creature|artifact|permanent|planeswalker) (target player|target opponent) controls$", w)
	if tpc != null:
		var tpslot := _target(tpc.get_string(2))
		if tpslot < 0:
			return false
		var tpq := {"controller": "TARGET_%d" % tpslot}
		if tpc.get_string(1) != "permanent":
			tpq["type"] = tpc.get_string(1)
		_effects.append({"kind": "PUT_COUNTER", "params": {"name": kind, "n": n, "each": tpq}})
		return true
	## "each other creature you control", "each green creature that entered this turn" ...: a group, read as a query.
	if w.begins_with("each "):
		var words: Array = []
		var other := false
		## "each creature you control with a +1/+1 counter on it" (Edgar, Moonlit Sovereign)
		var with_counter := ""
		var wcm := _match("^(.+?) with an? ([a-z0-9+/-]+) counter on it$", w)
		if wcm != null:
			with_counter = wcm.get_string(2).to_lower()
			w = wcm.get_string(1)
		for part in w.substr(5).split(" ", false):
			var word := str(part)
			if word == "other":
				other = true
				continue
			words.append(_singular_type(word).to_lower() if word.ends_with("s") and not word.ends_with("ss") and not word in ["controls"] else word)
		var gq := _general_query("target " + " ".join(PackedStringArray(words)))
		if gq.is_empty():
			return false
		if other:
			gq["other"] = true
		if with_counter != "":
			gq["has_counter"] = with_counter
		_effects.append({"kind": "PUT_COUNTER", "params": {"name": kind, "n": n, "each": gq}})
		return true
	var slot := _target(where)
	if slot < 0:
		return false
	_effects.append({"kind": "PUT_COUNTER", "params": {"name": kind, "n": n, "target": slot}})
	return true


## "...a Plains, Island, Swamp, or Mountain card" / "a basic land card" / "up to two basic land cards".
func _search(m: RegExMatch) -> bool:
	var count := _num(m.get_string(1)) if m.get_string(1) != "" else _num(m.get_string(2))
	var what := m.get_string(3).to_lower().strip_edges()
	var basic_only := what.begins_with("basic ") and what != "basic land"
	if basic_only:
		what = what.trim_prefix("basic ")
	var filt := {}
	if what == "basic land":
		filt = {"basic_land": true}
	elif what == "land":
		filt = {"type": "land"}
	else:
		var subs: Array = []
		for part in what.replace(", or ", ",").replace(" or ", ",").split(","):
			var w := str(part).strip_edges()
			if not (w in ["plains", "island", "swamp", "mountain", "forest"]):
				return false
			subs.append(_cap(w))
		if subs.is_empty():
			return false
		filt = {"subtype_any": subs}
		if basic_only:
			filt["basic_land"] = true
	var dest := m.get_string(4).to_lower()
	_effects.append({"kind": "SEARCH_LIBRARY", "params": {
		"filter": filt, "n": count,
		"to": "HAND" if dest == "into your hand" else "BATTLEFIELD",
		"tapped": dest == "onto the battlefield tapped",
	}})
	return true


# --- Targets --------------------------------------------------------------------------------

## "target creature you don't control", "another target Dinosaur you control", "any target",
## "up to one target creature" -> a target slot. Returns its index, or -1 if the phrase isn't understood.
func _target(phrase: String) -> int:
	var s := phrase.strip_edges()
	var optional := false
	if s.to_lower().begins_with("up to one "):
		optional = true
		s = s.substr(10)
	var other := false
	if s.to_lower().begins_with("another "):
		other = true
		s = s.substr(8)
	## "up to one other target creature you control" (Chief Kyle): "other" after "up to one" is the same as "another".
	elif s.to_lower().begins_with("other target "):
		other = true
		s = s.substr(6)
	## "target creature defending player controls" (Fiend Binder): with two seats the defending player is the opponent.
	## (A game with more seats would need the attacked player here.)
	if s.to_lower().ends_with(" defending player controls"):
		s = s.substr(0, s.length() - 26) + " an opponent controls"
	var low := s.to_lower()
	var idx := -1
	if low == "any target":
		idx = _add_target("ANY_TARGET", {})
	elif low == "target player":
		idx = _add_target("PLAYER", {})
	elif low == "target opponent":
		idx = _add_target("PLAYER", {"opponent": true})
	elif low == "target opponent or planeswalker":
		idx = _add_target("ANY_TARGET", {"opponent": true, "pw_only": true})
	elif low == "target player or planeswalker":
		idx = _add_target("ANY_TARGET", {"pw_only": true})
	elif _match("^target (creature|artifact) or (vehicle|equipment|spacecraft)( you control| you don't control| an opponent controls)?$", s) != null:
		## "target creature or Vehicle you control" (Tales of Master Seshiro): a card type or a subtype
		var mv2 := _match("^target (creature|artifact) or (vehicle|equipment|spacecraft)( you control| you don't control| an opponent controls)?$", s)
		var qv := {"any": [{"type": mv2.get_string(1).to_lower()}, {"subtype": _cap(mv2.get_string(2))}]}
		var whov := mv2.get_string(3).strip_edges().to_lower()
		if whov == "you control":
			qv["controller"] = "SOURCE_CONTROLLER"
		elif whov != "":
			qv["controller"] = "OPPONENT"
		if other:
			qv["other"] = true
		idx = _add_target("PERMANENT", qv)
	elif _match("^target (artifact|creature|enchantment|land|planeswalker) or (artifact|creature|enchantment|land|planeswalker)( you control| you don't control| an opponent controls| that player controls| that opponent controls)?$", s) != null:
		var m2 := _match("^target (artifact|creature|enchantment|land|planeswalker) or (artifact|creature|enchantment|land|planeswalker)( you control| you don't control| an opponent controls| that player controls| that opponent controls)?$", s)
		var q2 := {"type_any": [m2.get_string(1).to_lower(), m2.get_string(2).to_lower()]}
		var who2 := m2.get_string(3).strip_edges().to_lower()
		if who2 == "you control":
			q2["controller"] = "SOURCE_CONTROLLER"
		elif who2 != "":
			q2["controller"] = "OPPONENT"
		if other:
			q2["other"] = true
		idx = _add_target("PERMANENT", q2)
	else:
		var m := _match("^target (nontoken )?(nonland permanent|permanent|creature|artifact|enchantment|land|planeswalker|[a-z]+)( you control| you don't control| an opponent controls| that player controls| that opponent controls)?$", s)
		if m == null:
			var gq := _general_query(s)
			if gq.is_empty():
				return -1
			if other:
				gq["other"] = true
			idx = _add_target("PERMANENT", gq)
			if idx >= 0 and optional:
				_targets[idx]["optional"] = true
			return idx
		var noun := m.get_string(2).to_lower()
		var q: Dictionary
		if PERMANENT_QUERIES.has(noun):
			q = (PERMANENT_QUERIES[noun] as Dictionary).duplicate()
		elif noun == "planeswalker":
			q = {"type": "planeswalker"}
		else:
			## "target Goblin" / "target token" / "target commander" / "target historic ..."
			q = _general_query("target " + noun)
			if q.is_empty():
				return -1
		if m.get_string(1) != "":
			q["nontoken"] = true
		var who := m.get_string(3).strip_edges().to_lower()
		if who == "you control":
			q["controller"] = "SOURCE_CONTROLLER"
		elif who != "":
			q["controller"] = "OPPONENT"
		if other:
			q["other"] = true
		idx = _add_target("PERMANENT", q)
	if idx >= 0 and optional:
		_targets[idx]["optional"] = true
	return idx


## A condition phrase ("you control three or more artifacts", "there are seven or more cards in your graveyard",
## "it's your turn", "you have no cards in hand", "a creature died this turn" ...) as a LayerManager.condition_met
## dictionary. {} when any of it is not understood.
func _condition(text: String) -> Dictionary:
	var t := text.strip_edges().trim_suffix(".").to_lower().replace("you've ", "you ")
	var m: RegExMatch
	m = _match("^it(?:'s| is) (not )?your turn$", t)
	if m != null:
		return {"my_turn": m.get_string(1) == ""}
	if t == "it isn't your turn":
		return {"my_turn": false}
	## "if it's the first combat phase of the turn" (Karlach, Finest Hour): no additional combat phase has begun yet.
	m = _match("^it's the first combat phase of (the|your) turn$", t)
	if m != null:
		return {"first_combat": true, "my_turn": true} if m.get_string(1) == "your" else {"first_combat": true}
	m = _match("^the (?:discarded|sacrificed|exiled) (?:card|[a-z]+)(?: card)? (was|wasn't) an? ([a-z]+)(?: card)?$", t)
	if m != null:
		return {"paid_has" if m.get_string(1) == "was" else "paid_lacks": _cap(m.get_string(2))}
	if _match("^you(?:'re| are) the monarch$", t) != null:
		return {"monarch": true}
	if t == "no spells were cast last turn":
		return {"spells_last_turn_max": 0}
	if t == "a player cast two or more spells last turn":
		return {"player_spells_last_turn_min": 2}
	m = _match("^(?:~|it) is (tapped|untapped)$", t)
	if m != null:
		return {"untapped": m.get_string(1) == "untapped"}
	## "~ has first strike as long as it's attacking." / "... as long as it's blocking."
	m = _match("^(?:~|it)(?:'s| is) (attacking|blocking)$", t)
	if m != null:
		return {m.get_string(1).to_lower(): true}
	## "~ has defender as long as it's a Wall." (Mistform Wall): its current creature types.
	m = _match("^(?:~|it)(?:'s| is) an? ([a-z]+)$", t)
	if m != null and not (m.get_string(1).to_lower() in ["creature", "artifact", "enchantment", "land", "permanent", "token", "spell"]):
		return {"self_subtype": _cap(m.get_string(1))}
	m = _match("^you have exactly (\\w+) life$", t)
	if m != null and _num(m.get_string(1)) > 0:
		return {"life_exact": _num(m.get_string(1))}
	if _match("^you attacked(?: with a creature)? this turn$", t) != null:
		return {"attacked": true}
	if _match("^a creature died this turn$", t) != null:
		return {"creature_died": true}
	if _match("^a permanent (?:you controlled left the battlefield|left the battlefield under your control) this turn$", t) != null:
		return {"permanent_left": true}
	## Descend (CR 701.58): "if you descended this turn" - a permanent card went to your graveyard this turn.
	if _match("^you descended this turn$", t) != null:
		return {"descended": true}
	if _match("^you gained life this turn$", t) != null:
		return {"gained_life": true}
	if _match("^an opponent lost life this turn$", t) != null:
		return {"opp_lost_life": true}
	if _match("^an opponent has more life than you$", t) != null:
		return {"opp_more_life": true}
	if _match("^you control your commander$", t) != null:
		return {"controls_commander": true}
	if _match("^you control the artifact with the greatest mana value or tied for the greatest mana value$", t) != null:
		return {"greatest_artifact": true}
	if _match("^you control the creature with the greatest power or tied for the greatest power$", t) != null:
		return {"greatest_power": true}
	if _match("^none of those creatures attacked you$", t) != null:
		return {"no_attacker_at_me": true}
	m = _match("^you have at least (\\w+) life more than your starting life total$", t)
	if m != null and _num(m.get_string(1)) > 0:
		return {"life_over_start": _num(m.get_string(1))}
	m = _match("^an opponent controls more (creatures|lands) than you$", t)
	if m != null:
		return {"opp_more_creatures" if m.get_string(1) == "creatures" else "opp_more_lands": true}
	## "as long as an opponent controls a black permanent" (the Scarabs) / "if an opponent controls an artifact"
	m = _match("^(?:an opponent controls|defending player controls) an? ([a-z ]+)$", t)
	if m != null:
		var ocq := _event_subject(m.get_string(1), false) if m.get_string(1).to_lower() != "permanent" else {}
		if not ocq.is_empty() or m.get_string(1).to_lower() == "permanent":
			ocq["controller"] = "OPPONENT"
			return {"controls": ocq, "min": 1}
	m = _match("^you gained (\\w+) or more life this turn$", t)
	if m != null and _num(m.get_string(1)) > 0:
		return {"gained_life_min": _num(m.get_string(1))}
	if _match("^you have no cards in (?:your )?hand$", t) != null:
		return {"hand_max": 0}
	m = _match("^you have (\\w+) or (more|fewer) cards in (?:your )?hand$", t)
	if m != null and _num(m.get_string(1)) > 0:
		return {"hand_min" if m.get_string(2) == "more" else "hand_max": _num(m.get_string(1))}
	m = _match("^(?:you have (\\w+) or (more|less|fewer) life|your life total is (\\w+) or (less|more|greater|lower|higher))$", t)
	if m != null:
		var n := _num(m.get_string(1) if m.get_string(1) != "" else m.get_string(3))
		var dir := m.get_string(2) if m.get_string(2) != "" else m.get_string(4)
		if n > 0:
			return {"life_min": n} if dir in ["more", "greater", "higher"] else {"life_max": n}
	## "if you control a Plains or a Swamp" (the Alliances / Mirage pain-free lands): either land type.
	m = _match("^you control an? ([a-z]+) or an? ([a-z]+)$", t)
	if m != null:
		var oa := m.get_string(1).to_lower()
		var ob := m.get_string(2).to_lower()
		if oa in TYPE_WORDS and ob in TYPE_WORDS:
			return {"controls": {"controller": "SOURCE_CONTROLLER", "type_any": [oa, ob]}, "min": 1}
		if not (oa in TYPE_WORDS) and not (ob in TYPE_WORDS):
			return {"controls": {"controller": "SOURCE_CONTROLLER", "subtype_any": [_cap(oa), _cap(ob)]}, "min": 1}
	## "as long as ~ is equipped / enchanted / untapped / tapped" (the permanent itself)
	m = _match("^(?:~|it) is (equipped|enchanted|untapped|tapped)$", t)
	if m != null:
		return {"self_state": m.get_string(1).to_lower()}
	## "as long as ~ is renowned" (CR 702.112b: renown is tracked as a "renowned" counter, see the renown reader)
	if _match("^(?:~|it) is renowned$", t) != null:
		return {"self_counter": "renowned"}
	## "as long as ~ has a counter on it" (Demon Wall: a counter of any kind)
	if _match("^(?:~|it) has a counter on it$", t) != null:
		return {"self_any_counter": true}
	## "as long as ~ is enchanted or equipped" (Novice Knight)
	if _match("^(?:~|it) is enchanted or equipped$", t) != null:
		return {"self_state": "enchanted_or_equipped"}
	## "as long as ~ is monstrous" (CR 701.37b: KeywordActions marks it)
	if _match("^(?:~|it) is monstrous$", t) != null:
		return {"self_mark": "monstrous"}
	## "as long as ~ is paired with another creature" (soulbond, CR 702.95)
	if _match("^(?:~|it) is paired with another creature$", t) != null:
		return {"self_paired": true}
	## "as long as it has a divinity counter on it" (the Myojin): a counter on the permanent itself.
	m = _match("^(?:it|~) has an? ([a-z0-9+/-]+) counter on it$", t)
	if m != null:
		return {"self_counter": m.get_string(1)}
	## "if it has five or more hunger counters on it" (Fasting) / "if there are three or more time counters on ~"
	m = _match("^(?:(?:it|~) has|there are) (two|three|four|five|six|seven|eight|nine|ten|\\d+) or more ([a-z0-9+/-]+) counters on (?:it|~)$", t)
	if m != null:
		return {"self_counters": {"name": m.get_string(2).to_lower(), "min": _num(m.get_string(1))}}
	## "if enchanted creature has three or more +1/+1 counters on enchanted creature" (the Ordeals, after "it" was read as the
	## enchanted creature): counters on what the Aura / Equipment is attached to.
	m = _match("^(enchanted|equipped) creature has (two|three|four|five|six|seven|\\d+) or more ([a-z0-9+/-]+) counters on (?:it|(?:enchanted|equipped) creature)$", t)
	if m != null:
		return {"attached_counters": {"name": m.get_string(3).to_lower(), "min": _num(m.get_string(2))}}
	## Adamant: "if at least three blue mana was spent to cast this spell" / "... three mana of the same color ..." / "... colorless"
	m = _match("^at least (two|three|four|five|\\d+) (white|blue|black|red|green|colorless) mana was spent to cast (?:~|it|this spell)$", t)
	if m != null:
		var acol: String = "C" if m.get_string(2).to_lower() == "colorless" else str(COLOR_LETTERS[m.get_string(2).to_lower()])
		return {"spent_min": {"color": acol, "n": _num(m.get_string(1))}}
	m = _match("^at least (two|three|four|five|\\d+) mana of the same color was spent to cast (?:~|it|this spell)$", t)
	if m != null:
		return {"spent_min": {"same": true, "n": _num(m.get_string(1))}}
	## "if you didn't cast a spell this turn" (Edgar, Moonlit Sovereign) / "if you cast a spell this turn"
	m = _match("^you (didn't cast|cast) a spell this turn$", t)
	if m != null:
		return {"spells_cast_min": 1} if m.get_string(1).to_lower() == "cast" else {"not": {"spells_cast_min": 1}}
	## "~ costs {1} less to cast if you've cast another spell this turn" (checked as it's cast: this spell isn't counted yet)
	if _match("^you cast another spell this turn$", t) != null:
		return {"spells_kind_min": {"kind": "spell", "n": 1, "another": true}}
	## "if you've cast a noncreature spell this turn" / "... another instant or sorcery spell this turn" (PlayerState.spells_this_turn
	## keeps each spell's types; "another" doesn't count the source itself when it was cast this turn)
	m = _match("^you cast (another |a |an )(instant or sorcery|noncreature|creature|instant|sorcery|artifact|enchantment|white|blue|black|red|green|historic|legendary) spell this turn$", t)
	if m != null:
		return {"spells_kind_min": {"kind": m.get_string(2).to_lower(), "n": 1, "another": m.get_string(1).to_lower() == "another "}}
	## "if there are no depletion counters on ~" (the depletion lands) / "if ~ has no charge counters on it"
	m = _match("^(?:there are no ([a-z0-9+/-]+) counters on (?:~|it)|(?:~|it) has no ([a-z0-9+/-]+) counters on it)$", t)
	if m != null:
		return {"not": {"self_counter": m.get_string(1) if m.get_string(1) != "" else m.get_string(2)}}
	## "your life total is less than or equal to half your starting life total" (Myrkul)
	if _match("^your life total is less than or equal to half your starting life total$", t) != null:
		return {"life_half_or_less": true}
	## "if your life total is less than 7" (Elderscale Wurm) / "greater than 20"
	m = _match("^your life total is (less|greater) than (\\w+)$", t)
	if m != null and _num(m.get_string(2)) > 0:
		return {"life_max": _num(m.get_string(2)) - 1} if m.get_string(1) == "less" else {"life_min": _num(m.get_string(2)) + 1}
	m = _match("^(?:there are|you have) (\\w+) or more cards in your graveyard$", t)
	if m != null and _num(m.get_string(1)) > 0:
		return {"controls": {"zone": "GRAVEYARD"}, "min": _num(m.get_string(1))}
	m = _match("^(?:there are|you have) (\\w+) or more card types among cards in your graveyard$", t)
	if m != null and _num(m.get_string(1)) > 0:
		return {"graveyard_types_min": _num(m.get_string(1))}
	m = _match("^(?:there are|you have) (\\w+) or more (instant and/or sorcery|creature|land|artifact|permanent) cards? in your graveyard$", t)
	if m != null and _num(m.get_string(1)) > 0:
		var gq := {"zone": "GRAVEYARD"}
		match m.get_string(2):
			"instant and/or sorcery":
				gq["type_any"] = ["instant", "sorcery"]
			"permanent":
				gq["type_any"] = ["artifact", "battle", "creature", "enchantment", "land", "planeswalker"]
			_:
				gq["type"] = m.get_string(2)
		return {"controls": gq, "min": _num(m.get_string(1))}
	m = _match("^creatures you control have total power (\\w+) or greater$", t)
	if m != null and _num(m.get_string(1)) > 0:
		return {"power_total_min": _num(m.get_string(1))}
	m = _match("^you control a creature with power (\\w+) or greater$", t)
	if m != null and _num(m.get_string(1)) > 0:
		return {"power_any_min": _num(m.get_string(1))}
	m = _match("^you control (\\w+) or more creatures with different powers$", t)
	if m != null and _num(m.get_string(1)) > 0:
		return {"distinct_powers_min": _num(m.get_string(1))}
	m = _match("^you (?:control|don't control) (.+)$", t)
	if m != null:
		var negative := t.begins_with("you don't control")
		var noun := m.get_string(1)
		var need := 1
		var nm := _match("^(?:(a|an|another)|(no)|(\\w+) or more|at least (\\w+)|any) (.+)$", noun)
		if nm == null:
			return {}
		var rest := nm.get_string(5)
		if nm.get_string(3) != "" or nm.get_string(4) != "":
			need = _num(nm.get_string(3) if nm.get_string(3) != "" else nm.get_string(4))
			if need <= 0:
				return {}
		var other := nm.get_string(1) == "another" or rest.begins_with("other ")
		rest = rest.trim_prefix("other ")
		var words: Array = []
		for w in rest.split(" ", false):
			var word := str(w)
			words.append(_singular_type(word).to_lower() if word.ends_with("s") and not word.ends_with("ss") else word)
		var q := _general_query("target " + " ".join(PackedStringArray(words)))
		if q.is_empty():
			return {}
		q["controller"] = "SOURCE_CONTROLLER"
		if other:
			q["other"] = true
		if negative or nm.get_string(2) != "":
			return {"controls": q, "min": 0, "max": 0}
		return {"controls": q, "min": need}
	return {}


## Tags every effect added since `from` so it only happens while `cond` holds.
func _gate_effects(from: int, cond: Dictionary) -> void:
	for i in range(from, _effects.size()):
		((_effects[i] as Dictionary)["params"] as Dictionary)["if_cond"] = cond


## "creature or artifact", "Goblins", "nonland permanent": the permanents a sacrifice / each-style effect means, as a
## query without a controller (the effect says whose). {} when not understood.
func _group_query(phrase: String) -> Dictionary:
	if _match("^(?:enchanted|equipped) (?:creature|permanent|land|artifact|planeswalker)$", phrase) != null:
		return {}
	var words: Array = []
	for part in phrase.to_lower().split(" ", false):
		var word := str(part)
		words.append(_singular_type(word).to_lower() if word.ends_with("s") and not word.ends_with("ss") else word)
	var q := _general_query("target " + " ".join(PackedStringArray(words)))
	q.erase("controller")
	return q


const BASE_TYPES :=["creature", "artifact", "enchantment", "land", "planeswalker", "battle"]


## "target nonblack creature with flying an opponent controls" -> a permanent query, composed from adjectives, nouns
## ("artifact or enchantment"), a controller phrase and "with <keyword>" / "with mana value N or less". {} if any word
## is not understood (so a half-read target never slips through).
## A query nothing matches, for a noun that isn't understood where the caller can't say so: words_known turns the line down.
const UNKNOWN_QUERY := {"subtype": "?"}


func _general_query(phrase: String) -> Dictionary:
	var low := phrase.strip_edges().to_lower()
	if not low.begins_with("target "):
		return {}
	low = low.substr(7)
	## "artifact, enchantment, or creature with flying" (Broken Wings): only a creature can have the keyword or the power, so the
	## qualifier belongs to the creature. ("creature or planeswalker with mana value 3 or less" goes on being about both.)
	var own := _match("^((?:(?:artifact|enchantment|land|planeswalker|battle|vehicle)(?:, | ))+)(?:and/)?or ((?:[a-z]+ )*creature with(?:out)? (?!mana value)[a-z0-9 ]+?)( you control| you don't control| an opponent controls)?$", low)
	if own != null:
		var alts: Array = []
		for alt in own.get_string(1).replace(",", " ").split(" ", false):
			alts.append(_general_query("target " + str(alt)))
		alts.append(_general_query("target " + own.get_string(2)))
		if alts.any(func(x) -> bool: return (x as Dictionary).is_empty()):
			return {}
		var oq := {"any": alts}
		if own.get_string(3) != "":
			oq["controller"] = "SOURCE_CONTROLLER" if own.get_string(3) == " you control" else "OPPONENT"
		return oq
	var q := {}
	var mv := _match("^(.*?) with mana value (\\d+)( or less| or greater)?(.*)$", low)
	if mv != null:
		q["mv_min" if mv.get_string(3) == " or greater" else ("mv_max" if mv.get_string(3) != "" else "mv")] = int(mv.get_string(2))
		low = (mv.get_string(1) + mv.get_string(4)).strip_edges()
	var pw := _match("^(.*?) with (power|toughness) (\\d+) or (less|greater)(.*)$", low)
	if pw != null:
		q["%s_%s" % [pw.get_string(2), "max" if pw.get_string(4) == "less" else "min"]] = int(pw.get_string(3))
		low = (pw.get_string(1) + pw.get_string(5)).strip_edges()
	## "a creature you control with a +1/+1 counter on it" / "... with a counter on it" / "... with one or more counters on it"
	var hc := _match("^(.*?) with (?:a|an|one or more) ((?:[+-]1/[+-]1|[a-z]+) )?counters? on (?:it|them)(.*)$", low)
	if hc != null:
		if hc.get_string(2) == "":
			q["has_any_counter"] = true
		else:
			q["has_counter"] = hc.get_string(2).strip_edges()
		low = (hc.get_string(1) + hc.get_string(3)).strip_edges()
	var nkw := _match("^(.*?) without ([a-z ]+?)((?: you control| you don't control| an opponent controls| that player controls)?)$", low)
	if nkw != null:
		if not nkw.get_string(2) in KEYWORDS:
			return {}
		q["not_keyword"] = nkw.get_string(2).substr(0, 1).to_upper() + nkw.get_string(2).substr(1)
		low = (nkw.get_string(1) + nkw.get_string(3)).strip_edges()
	var kw := _match("^(.*?) with ([a-z ]+?)((?: you control| you don't control| an opponent controls| that player controls)?)$", low)
	if kw != null:
		var kword := kw.get_string(2)
		if not kword in KEYWORDS:
			return {}
		q["keyword"] = kword.substr(0, 1).to_upper() + kword.substr(1)
		low = (kw.get_string(1) + kw.get_string(3)).strip_edges()
	for suffix in [" you control", " you don't control", " an opponent controls", " that player controls", " they control"]:
		if low.ends_with(suffix):
			q["controller"] = "SOURCE_CONTROLLER" if suffix == " you control" else "OPPONENT"
			low = low.trim_suffix(suffix)
			break
	var types: Array = []
	var not_types: Array = []
	var subs: Array = []
	var colors: Array = []
	var not_colors: Array = []
	var not_subs: Array = []
	## what each alternative of "A, B, or C" names ("t" a card type, "s" a subtype)
	var segs: Array = [""]
	low = low.replace("attacking or blocking", "incombat").replace("blocking or attacking", "incombat")
	low = low.replace(", and/or ", " | ").replace(" and/or ", " | ").replace(", or ", " | ").replace(" or ", " | ").replace("time lord", "time_lord")
	## "artifact, creature, or land" is a list; "nonartifact, nonblack creature" is one description
	low = low.replace(", ", " | " if low.contains(" | ") else " ")
	for w in low.split(" ", false):
		var word := str(w).replace("_", " ")
		if word == "|":
			segs.append("")
			continue
		if word.ends_with("s") and word.trim_suffix("s") in BASE_TYPES:
			word = word.trim_suffix("s")
		if word == "tapped":
			q["tapped"] = true
		elif word == "untapped":
			q["untapped"] = true
		elif word == "attacking":
			q["attacking"] = true
		elif word == "blocking":
			q["blocking"] = true
		elif word in ["enchanted", "equipped", "modified", "nonattacking", "nonblocking"]:
			q[word] = true
		elif word == "incombat":
			q["in_combat"] = true
		elif word == "nontoken":
			q["nontoken"] = true
		elif word == "token":
			q["token"] = true
		elif word == "legendary":
			q["legendary"] = true
		elif word == "nonlegendary":
			q["nonlegendary"] = true
		elif word == "snow":
			q["snow"] = true
		elif word == "permanent":
			## A "permanent card" in a library, hand or graveyard isn't an instant or sorcery (on the battlefield it changes nothing).
			q["permanent"] = true
		elif word in BASE_TYPES or word in ["instant", "sorcery", "kindred"]:
			types.append(word)
			segs[-1] += "t"
		elif word == "basic":
			q["basic_land"] = true
		elif word == "nonbasic":
			q["nonbasic"] = true
		elif word == "historic":
			q["historic"] = true
		elif word == "commander" or word == "commanders":
			q["commander"] = true
		## Outlaws (CR 700.12): Assassins, Mercenaries, Pirates, Rogues and Warlocks.
		elif word == "outlaw" or word == "outlaws":
			subs.append_array(["Assassin", "Mercenary", "Pirate", "Rogue", "Warlock"])
			segs[-1] += "s"
		elif word.begins_with("non") and word.substr(3) in BASE_TYPES:
			not_types.append(word.substr(3))
		elif word in ["multicolored", "monocolored", "colorless"]:
			q[word] = true
		elif word.begins_with("non") and COLOR_LETTERS.has(word.substr(3)):
			not_colors.append(COLOR_LETTERS[word.substr(3)])
		elif COLOR_LETTERS.has(word):
			colors.append(COLOR_LETTERS[word])
		## "non-Dragon" / "nonhuman": every creature except that type.
		elif word.begins_with("non") and SubtypeDb.canonical(word.substr(3).trim_prefix("-")) != "":
			not_subs.append(SubtypeDb.canonical(word.substr(3).trim_prefix("-")))
		## Only a real subtype (CR 205.3): any other word means the phrase isn't understood.
		elif SubtypeDb.canonical(word) != "":
			subs.append(SubtypeDb.canonical(word))
			segs[-1] += "s"
		else:
			return {}
	## "a creature or Vehicle": either one. ("Elf or Warrior creature": the last noun belongs to both.)
	if segs.size() > 1 and not types.is_empty() and not subs.is_empty():
		var lead_t := false
		for si in segs.size() - 1:
			if str(segs[si]).contains("t"):
				lead_t = true
		if lead_t or not str(segs[-1]).contains("t") or not str(segs[-1]).contains("s"):
			for seg in segs:
				if str(seg).length() != 1:
					return {}
			var either: Array = []
			for ty in types:
				either.append({"type": ty})
			for su in subs:
				either.append({"subtype": su})
			q["any"] = either
			types = []
			subs = []
	if colors.size() == 1:
		q["color"] = colors[0]
	elif colors.size() > 1:
		## "white or blue creature": either color
		if segs.size() < 2 or q.has("any"):
			return {}
		var cany: Array = []
		for cl in colors:
			cany.append({"color": cl})
		q["any"] = cany
	if not_colors.size() == 1:
		q["not_color"] = not_colors[0]
	elif not_colors.size() > 1:
		q["not_colors"] = not_colors
	if not_subs.size() == 1:
		q["not_subtype"] = not_subs[0]
	elif not_subs.size() > 1:
		q["not_subtypes"] = not_subs
	if subs.size() == 1:
		q["subtype"] = subs[0]
	elif subs.size() > 1:
		q["subtype_any"] = subs
	if types.size() == 1:
		q["type"] = types[0]
	elif types.size() > 1:
		q["type_any"] = types
	if not_types.size() == 1:
		q["not_type"] = not_types[0]
	elif not_types.size() > 1:
		q["not_types"] = not_types
	if q.is_empty() and not low.contains("permanent"):
		return {}
	return q


func _add_permanent(type_name: String, opponents_only: bool) -> int:
	var query: Dictionary = (PERMANENT_QUERIES[type_name.to_lower()] as Dictionary).duplicate()
	if opponents_only:
		query["controller"] = "OPPONENT"
	return _add_target("PERMANENT", query)


## Adds a target slot and returns its index.
func _add_target(kind: String, query: Dictionary) -> int:
	if _targets.size() >= 4:
		return -1
	var slot := {"id": _targets.size(), "kind": kind, "count": 1}
	if not query.is_empty():
		slot["query"] = query
	_targets.append(slot)
	return _targets.size() - 1


# --- Small helpers --------------------------------------------------------------------------

## "flying and first strike" -> ["Flying", "First strike"]. Empty if any word is unknown.
func _keywords(list_text: String) -> Array:
	var out: Array = []
	## "protection from red and from blue" (Sword of Fire and Ice): two protections.
	var pm := RegEx.create_from_string("(?i)protection from (white|blue|black|red|green)((?:,? (?:and )?from (?:white|blue|black|red|green))+)").search(list_text)
	if pm != null:
		var pcolors: Array = [pm.get_string(1)]
		for pc in RegEx.create_from_string("(?i)from (white|blue|black|red|green)").search_all(pm.get_string(2)):
			pcolors.append((pc as RegExMatch).get_string(1))
		var prot: PackedStringArray = []
		for c in pcolors:
			prot.append("protection from " + str(c))
		list_text = list_text.replace(pm.get_string(0), ", ".join(prot))
	for part in list_text.replace(", and ", ",").replace(" and ", ",").split(","):
		var kw := str(part).strip_edges().to_lower()
		## "protection from white" is a keyword the engine enforces per color.
		if kw.begins_with("protection from ") and COLOR_LETTERS.has(kw.substr(16)):
			out.append("Protection from " + kw.substr(16))
			continue
		if not kw in KEYWORDS:
			return []
		out.append(kw.substr(0, 1).to_upper() + kw.substr(1))
	return out


## "{R}{G}" stays as is; "{R} or {G}" becomes "{R|G}"; "one mana of any color" becomes "{W|U|B|R|G}";
## "...in your commander's color identity" becomes "{CI}". "" when the text says anything else
## (extra sentences such as pain damage, conditions, "any type a land could produce").
static func _mana_text(t: String) -> String:
	t = t.strip_edges().trim_suffix(".").strip_edges()
	var low := t.to_lower()
	## Filter lands: "Add {W}{W}, {W}{U}, or {U}{U}" is two mana, each of the two colors.
	var fl := _match("^\\{([WUBRG])\\}\\{\\1\\}, \\{\\1\\}\\{([WUBRG])\\}, or \\{\\2\\}\\{\\2\\}$", t)
	if fl != null:
		var pair := "{%s|%s}" % [fl.get_string(1), fl.get_string(2)]
		return pair + pair
	var combo := _match("^(two|three|four|five) mana in any combination of colors$", low)
	if combo != null:
		return "{W|U|B|R|G}".repeat({"two": 2, "three": 3, "four": 4, "five": 5}[combo.get_string(1)])
	if low == "one mana of any color":
		return "{W|U|B|R|G}"
	if low == "one mana of any color in your commander's color identity":
		return "{CI}"
	if low == "one mana of any color that a land an opponent controls could produce":
		return "{OPP}"
	if low == "one mana of any type that a land you control could produce" or low == "one mana of any color that a land you control could produce":
		return "{OWN}"
	if low == "one mana of the chosen color":
		return "{CHOSEN}"
	## Thriving lands: "{R} or one mana of the chosen color" (CR 106.5).
	var thr := _match("^\\{([WUBRGC])\\} or one mana of the chosen color$", t)
	if thr != null:
		return "{%s|CHOSEN}" % thr.get_string(1)
	if _match("^(\\{[WUBRGC]\\})+$", t) != null:
		return t
	var letters: Array = []
	for part in t.replace(", or ", ",").replace(" or ", ",").split(","):
		var p := str(part).strip_edges()
		if _match("^\\{[WUBRGC]\\}$", p) == null:
			return ""
		letters.append(p.substr(1, 1).to_upper())
	if letters.size() >= 2:
		return "{%s}" % "|".join(PackedStringArray(letters))
	return ""


static func _num(word: String) -> int:
	var w := word.to_lower()
	if w.is_valid_int():
		return int(w)
	return int(NUMBER_WORDS.get(w, 0))


static func _cap(word: String) -> String:
	var w := word.strip_edges()
	return w.substr(0, 1).to_upper() + w.substr(1).to_lower() if w != "" else w


## The rest of a "one or two target ..." phrase for one target: "creatures each get +2/+2 until end of turn" -> "creature gets
## +2/+2 until end of turn", "nonland permanents to their owners' hands" -> "nonland permanent to its owner's hand", "permanent
## cards from your graveyard to your hand" -> "permanent card from ...". "" when there is no plural noun to make singular.
static func _singular_rest(rest: String) -> String:
	var words: Array = []
	var fixed := false
	for w in rest.split(" ", false):
		var ws := str(w)
		if not fixed and ws.ends_with("s") and not ws.ends_with("ss") and not ws.ends_with("'s") and ws.length() > 3:
			var sing := _singular_type(ws)
			words.append(sing.to_lower() if ws == ws.to_lower() else sing)
			fixed = true
		else:
			words.append(ws)
	if not fixed:
		return ""
	var out := " ".join(PackedStringArray(words))
	out = out.replace(" each get ", " gets ").replace(" each gain ", " gains ").replace(" to their owners' hands", " to its owner's hand") \
		.replace(" to their owner's hand", " to its owner's hand")
	var vm := RegEx.create_from_string("^([a-z' -]+?) (get|gain) ").search(out)
	if vm != null:
		out = vm.get_string(1) + " " + vm.get_string(2) + "s " + out.substr(vm.get_end())
	return out


## "dinosaurs" -> "Dinosaur", "elves" -> "Elf".
static func _singular_type(plural: String) -> String:
	var w := plural.to_lower()
	## (a real subtype first: "Allies" is Ally, "Plains" is Plains, "Heroes" is Hero)
	var known := SubtypeDb.canonical(w)
	if known != "":
		return known
	if w.ends_with("ves"):
		return _cap(w.trim_suffix("ves") + "f")
	if w.ends_with("s"):
		return _cap(w.trim_suffix("s"))
	return _cap(w)


static func _match(pattern: String, s: String) -> RegExMatch:
	var re := RegEx.create_from_string("(?i)" + pattern)
	return re.search(s)


static func _snake(card_name: String) -> String:
	var re := RegEx.create_from_string("[^a-z0-9]+")
	return re.sub(card_name.to_lower(), "_", true).trim_prefix("_").trim_suffix("_")
