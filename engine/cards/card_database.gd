class_name CardDatabase
extends RefCounted

const DEFAULT_IR_DIR := "res://engine/cards/ir"

var catalog: CatalogSource
var ir: Dictionary = {}
var tokens: TokenCatalog = TokenCatalog.new()
var loader: IrLoader = IrLoader.new()
## What the Oracle reader made of each card's text, so the same text is read once per database (99 Islands, a token copy,
## every game started from the same deck). Ability objects are never changed after they are built, so copies of a card share
## them; each definition still gets its own array.
var _parsed: Dictionary = {}


func setup(p_catalog: CatalogSource, ir_dir: String = DEFAULT_IR_DIR) -> void:
	catalog = p_catalog if p_catalog != null else CatalogSource.new()
	loader = IrLoader.new()
	ir = {}
	if ir_dir != "" and DirAccess.open(ir_dir) != null:
		ir = loader.load_dir(ir_dir)


func definition_for(name_or_id: String) -> CardDefinition:
	if catalog == null or name_or_id.strip_edges() == "":
		return null
	var row := catalog.find_by_id(name_or_id)
	if row.is_empty():
		row = catalog.find_by_name(name_or_id)
	if row.is_empty():
		return null
	return _from_row(row)


func _from_row(row: Dictionary) -> CardDefinition:
	var d := CardDefinition.from_catalog_row(row)
	for face in [d.back_face, d.other_half]:
		if face != null:
			face.abilities = _abilities_for(face)
	_build_abilities(d)
	return d


## Hand-written IR, else what the Oracle text says.
func _abilities_for(d: CardDefinition) -> Array:
	var abs: Array = _ir_for(d)
	if abs.is_empty():
		abs = _read_oracle(d)
	return abs


## OracleIr's reading of the card (spell abilities, else a permanent's lines), cached by everything the reader looks at.
func _read_oracle(d: CardDefinition) -> Array:
	var key := "\u001f".join(PackedStringArray([d.name, d.type_line, d.mana_cost, d.oracle_text, d.power, d.toughness, d.loyalty, ",".join(PackedStringArray(d.keywords))]))
	if not _parsed.has(key):
		var abs := OracleIr.translate(d)
		if abs.is_empty():
			abs = OracleIr.translate_permanent(d)
		_parsed[key] = abs
	return (_parsed[key] as Array).duplicate()


func _build_abilities(d: CardDefinition) -> void:
	var abs: Array = _ir_for(d)
	if abs.is_empty():
		## No hand-written IR: read what Oracle text says (instants/sorceries, activated abilities,
		## ETBs, mana abilities). Lands also get the mana ability their basic land types give (CR 305.6).
		abs = _read_oracle(d)
		if d.is_land():
			var have := {}
			for a in abs:
				have[(a as Ability).ability_id] = true
			for a in _infer_basic_mana(d):
				if not have.has((a as Ability).ability_id):
					abs.push_front(a)
	if not abs.is_empty():
		d.abilities = abs


## Oracle lines the engine does not act on yet, for a card without hand-written IR: not a keyword the
## engine enforces, not read into an ability, not "enters tapped". The table lists them in History.
func unread_lines(d: CardDefinition) -> Array:
	var out: Array = []
	if d == null or d.is_basic_land() or not _ir_for(d).is_empty():
		return out
	var text := OracleIr.normalize(d)
	var covered: Array = []
	var etb := EtbRules.parse(d)
	for a in d.abilities:
		if (a as Ability).kind == &"SPELL" and (d.is_instant() or d.is_sorcery()):
			return out  ## instants and sorceries are read whole or not at all
		covered.append(str((a as Ability).text).strip_edges())
	for raw in text.split("\n"):
		var line := OracleIr.strip_ability_word(str(raw).strip_edges())
		if line == "" or line.begins_with("•") or covered.has(line) or _keyword_line(line):
			continue
		if _handled_elsewhere(d, line, etb):
			continue
		out.append(KeywordDb.describe_unread(line))
	return out


## Lines the engine reads straight from the permanent's text, not through an ability (extra land drops, counter rules,
## riot, "enters tapped unless ...", commander choice ...).
func _handled_elsewhere(d: CardDefinition, line: String, etb: Dictionary) -> bool:
	var low_line := line.to_lower()
	if d.enters_tapped() and low_line.begins_with("~ enters"):
		return true
	## "If you control two or more other lands, ~ enters tapped." (read by EtbRules)
	if not etb.is_empty() and low_line.begins_with("if you control") and low_line.contains("~ enters tapped"):
		return true
	## "Prevent all damage that would be dealt to ~." (RulesEngine.apply_prevention) / "~ can't block creatures with power 2 or
	## greater." (RulesEngine._can_block)
	if low_line == "prevent all damage that would be dealt to ~." or RegEx.create_from_string("^~ can't block creatures with power \\d+ or greater\\.$").search(low_line) != null:
		return true
	## "~ can't attack if defending player controls an untapped creature with power 3 or greater." (RulesEngine._attack_allowed_vs_defenders)
	if RegEx.create_from_string("^~ can't attack if defending player controls an untapped creature with power \\d+ or greater\\.$").search(low_line) != null:
		return true
	## True-Name Nemesis: "~ has protection from the chosen player." (RulesEngine.protected_from)
	if low_line == "~ has protection from the chosen player.":
		return true
	## "Enchanted creature can't be blocked by black creatures." (RulesEngine._block_text_allows)
	var ecb := RegEx.create_from_string("^(?:enchanted|equipped) creature can't be blocked (?:except )?by ([a-z ]+)\\.$").search(low_line)
	if ecb != null and not OracleIr.new()._event_subject(ecb.get_string(1), false).is_empty():
		return true
	## "~ escapes with a +1/+1 counter on it." (ZoneManager._on_enter, for a permanent cast with escape)
	if RegEx.create_from_string("^~ escapes with (a|an|one|two|three|four|five|\\d+) (\\+1/\\+1|[a-z]+) counters? on it\\.$").search(low_line) != null:
		return true
	## "~ doesn't untap during your untap step if it has a depletion counter on it." (TurnManager._held_tapped)
	if RegEx.create_from_string("^~ doesn't untap during your untap step if it has an? [a-z]+ counter on it\\.$").search(low_line) != null:
		return true
	## The Phantoms' prevention (RulesEngine.apply_prevention)
	if low_line == "if damage would be dealt to ~, prevent that damage. remove a +1/+1 counter from ~.":
		return true
	## "If ~ would be put into a graveyard from anywhere, reveal ~ and shuffle it into its owner's library instead." (ZoneManager.move)
	if low_line == "if ~ would be put into a graveyard from anywhere, reveal ~ and shuffle it into its owner's library instead.":
		return true
	## "You may have ~ assign its combat damage as though it weren't blocked." (RulesEngine._assigns_as_unblocked)
	if low_line == "you may have ~ assign its combat damage as though it weren't blocked." \
			or low_line == "enchanted creature's controller may have it assign its combat damage as though it weren't blocked.":
		return true
	## "Untap ~ during each other player's untap step." (TurnManager._untap)
	if low_line == "untap ~ during each other player's untap step.":
		return true
	## "Creatures don't untap during their controllers' untap steps." (TurnManager._held_tapped)
	if low_line in ["creatures don't untap during their controllers' untap steps.", "artifacts don't untap during their controllers' untap steps.", "lands don't untap during their controllers' untap steps."]:
		return true
	## "~ can't block." / "~ can't attack." / "~ can't attack or block.": enforced from the card's own text (Engine._printed_cant).
	## "~ attacks each combat if able." is enforced when attackers are declared (Engine._must_attack).
	if low_line == "~ attacks each combat if able.":
		return true
	## Printed combat-damage prevention on the permanent itself (Engine._prints_combat_prevention).
	if low_line == "prevent all combat damage that would be dealt to ~.":
		return true
	## Enforced while paying (Engine._creature_mana_only_ctx): only creatures' mana can pay for this spell.
	if low_line.begins_with("spend only mana produced by creatures to cast"):
		return true
	## "No maximum hand size" is honoured by RulesEngine.max_hand_size (the cleanup discard, CR 514.1).
	if low_line in ["you have no maximum hand size.", "players have no maximum hand size.", "each player has no maximum hand size."]:
		return true
	if low_line in ["~ can't block.", "~ can't attack.", "~ can't attack or block.", "~ can't block or attack."]:
		return true
	## Enforced from the printed text: the draw step (TurnManager._has_skip_draw) and blocking (Engine._can_block).
	if low_line.begins_with("~ can't attack unless defending player controls a"):
		return true
	if low_line.begins_with("you control enchanted "):
		return true
	## Shown on the table: the revealed top card of the library (TableView._revealed_top).
	if low_line == "you may look at the top card of your library any time." or low_line == "play with the top card of your library revealed.":
		return true
	if low_line in ["~ can block an additional creature each combat.", "~ can block any number of creatures."]:
		return true
	if low_line in ["~ can't attack or block alone.", "~ can't attack alone.", "~ can't block alone.", "~ must be blocked if able.", "damage can't be prevented.", "each player can't cast more than one spell each turn."]:
		return true
	## Deck-building lines, enforced by CommanderValidator: Backgrounds, Doctor's companion, "a deck can have ...".
	if low_line == "choose a background" or low_line == "doctor's companion" or low_line.begins_with("a deck can have ") or low_line.begins_with("draft ~ face up"):
		return true
	## Daybound's entry rule is done with the keyword (KeywordRules.sync_day_night).
	if low_line.begins_with("if it's neither day nor night, it becomes day as"):
		return true
	if low_line.begins_with("if ~ is in your opening hand, you may begin the game with it on the battlefield"):
		return true
	## "Protection from artifacts" (a card type): RulesEngine.protection_types.
	if low_line.begins_with("protection from "):
		var all_types := true
		for part in low_line.trim_prefix("protection from ").trim_suffix(".").replace(", and ", ",").replace(" and ", ",").replace(", ", ",").split(","):
			var w := str(part).strip_edges()
			if not (w in ["artifact", "artifacts", "creature", "creatures", "enchantment", "enchantments", "land", "lands", "planeswalker", "planeswalkers", "instant", "instants", "sorcery", "sorceries"]):
				all_types = false
		if all_types:
			return true
	if low_line == "~ can't be blocked by more than one creature." or low_line == "each creature you control with power 4 or greater can't be blocked by more than one creature." or low_line.begins_with("~ can't attack or block unless you control another creature with power"):
		return true
	## Blocking rules printed on the attacker, enforced as blockers are declared (RulesEngine._can_block, _block_text_allows,
	## min_blockers, lures_blockers): only when the group of creatures is one the reader turns into a query.
	if low_line in ["creatures with power less than ~'s power can't block it.", "all creatures able to block ~ do so."]:
		return true
	if RegEx.create_from_string("^~ can't be blocked except by (two|three|four|five|\\d+) or more creatures\\.$").search(low_line) != null:
		return true
	var blk := RegEx.create_from_string("^~ can't be blocked (except )?by ([^.,]+)\\.$").search(low_line)
	if blk != null and not blk.get_string(2).begins_with("more than") and not blk.get_string(2).contains(" or more ") \
			and not OracleIr.new()._event_subject(blk.get_string(2), false).is_empty():
		return true
	if low_line == "you may choose not to untap ~ during your untap step." or low_line == "~ doesn't untap during your untap step." \
			or low_line == "skip your draw step." or low_line == "~ can block only creatures with flying." \
			or (low_line.begins_with("~ can't be blocked by creatures with power ") and (low_line.ends_with(" or less.") or low_line.ends_with(" or greater."))):
		return true
	if low_line.begins_with("~ enters with") and not low_line.contains(" if ") and not ZoneManager.enters_with_counters(d).is_empty():
		return true
	if low_line == "you may play an additional land on each of your turns." or low_line == "creatures your opponents control enter tapped.":
		return true
	if low_line.ends_with("can be your commander.") or low_line.contains("causes a triggered ability of that creature to trigger"):
		return true
	## ("... triggers an additional time" is read by OracleIr as an extra_trigger static; a variant it can't read stays unread.)
	if low_line.contains("can't be countered") or low_line.contains("have riot") or low_line.contains("prevent all but 1 of that damage") \
			or low_line.contains("while you're the monarch, add an additional"):
		return true
	## "enters tapped unless ..." / reveal-or-tapped / shock: handled as it enters (EtbRules).
	if not etb.is_empty() and low_line.contains("enters") and (low_line.contains("tapped") or low_line.contains("reveal") or low_line.contains("pay")):
		return true
	return false


## Every line of the card read on its own, so an instant or sorcery with one odd line no longer blames its simple
## lines: [{line, read}]. Lines handled elsewhere or that are keywords count as read; mode bullets are read as part of
## their "Choose ..." line. This is what the coverage tool counts.
func line_status(d: CardDefinition) -> Array:
	var out: Array = []
	if d == null or d.is_basic_land() or not _ir_for(d).is_empty():
		return out
	var etb := EtbRules.parse(d)
	var covered: Array = []
	var noted: Array = []
	for a in d.abilities:
		## An ability that carries a "Not coded yet" note is only partly read: it doesn't count as covered, and its line is unread.
		if not _has_note(a as Ability):
			covered.append(str((a as Ability).text).strip_edges())
		else:
			noted.append(str((a as Ability).text).strip_edges())
	var text := OracleIr.normalize(d)
	var is_spell := d.is_instant() or d.is_sorcery()
	var lines: Array = []
	for raw in text.split("\n"):
		lines.append(str(raw).strip_edges())
	for i in lines.size():
		var raw_line: String = lines[i]
		var line := OracleIr.strip_ability_word(raw_line)
		if line == "" or line.begins_with("•") or _keyword_line(line) or _handled_elsewhere(d, line, etb):
			continue
		## A die's result rows ("1—9 | Draw a card.") are read with their "Roll a d20." line (OracleIr.die_table).
		if OracleIr.die_row(line) != null:
			continue
		## Level up / station band headers and their P/T lines are applied by LayerManager (KeywordLines.read_bands).
		if RegEx.create_from_string("^(LEVEL|STATION) \\d+(-\\d+|\\+)$").search(line) != null or RegEx.create_from_string("^\\d+/\\d+$").search(line) != null:
			out.append({"line": line, "read": true})
			continue
		if covered.has(line) and not is_spell and not noted.has(line):
			out.append({"line": line, "read": true})
			continue
		var ok := false
		var clean := line.trim_suffix(".")
		if (line.ends_with("—") and line.to_lower().contains("choose ")) or (is_spell and line.to_lower().begins_with("choose ") and i + 1 < lines.size() and str(lines[i + 1]).begins_with("•")):
			## A "Choose one —" line and its bullets: read together as one modal ability.
			if is_spell:
				ok = not OracleIr.new()._read_modal(d, text).is_empty()
			else:
				var bullets: Array = []
				var j := i + 1
				while j < lines.size() and str(lines[j]).begins_with("•"):
					bullets.append(str(lines[j]).substr(1).strip_edges())
					j += 1
				ok = not OracleIr.new()._modal_permanent_line(d, line, bullets).is_empty()
		elif is_spell:
			var rd := OracleIr.new()
			## (a "Roll a d20." line reads with the result rows under it)
			OracleIr.die_table = []
			var rj := i + 1
			while rj < lines.size() and OracleIr.die_row(str(lines[rj])) != null:
				OracleIr.die_table.append(OracleIr.die_row(str(lines[rj])))
				rj += 1
			## Rules about casting it (target / self discounts, "cast ~ only during combat") are read by OracleIr.spell_rule.
			ok = not OracleIr.spell_rule(clean).is_empty() or rd._read_effects(line)
			OracleIr.die_table = []
			## A line that changes the line above ("~ deals 3 damage to any target." / "Morbid — ~ deals 5 damage instead if a
			## creature died this turn."): OracleIr._read reads a spell's lines into one effect list, so it's read after that line.
			if not ok and i > 0 and str(lines[i - 1]) != "" and not str(lines[i - 1]).begins_with("•"):
				var rd2 := OracleIr.new()
				var prev_line := OracleIr.strip_ability_word(str(lines[i - 1]))
				if not _keyword_line(prev_line) and rd2._read_effects(prev_line):
					ok = rd2._read_effects(line)
		elif noted.has(line):
			ok = false
		else:
			ok = OracleIr.line_fully_read(d, clean)
		out.append({"line": line, "read": ok})
	return out


func _has_note(ab: Ability) -> bool:
	for fx in ab.effects:
		var e := fx as AbilityEffect
		if e == null:
			continue
		if str(e.kind) == "NOTE_UNREAD":
			return true
		for mode in e.params.get("modes", []):
			for mfx in (mode as Dictionary).get("effects", []):
				if str((mfx as Dictionary).get("kind", "")) == "NOTE_UNREAD":
					return true
	return false


func _keyword_line(line: String) -> bool:
	return KeywordDb.line_is_handled(line) or KeywordLines.is_keyword_line(line)


func _ir_for(d: CardDefinition) -> Array:
	if d.oracle_id != "" and ir.has(d.oracle_id):
		return ir[d.oracle_id]
	var key := d.name.strip_edges().to_lower()
	if ir.has(key):
		return ir[key]
	return []


const BASIC_TYPES := [
	["Plains", "W", "plains_w"], ["Island", "U", "island_u"], ["Swamp", "B", "swamp_b"],
	["Mountain", "R", "mountain_r"], ["Forest", "G", "forest_g"],
]


## CR 305.6: a land with a basic land type has "{T}: Add <that color>". Applies to dual lands too.
func _infer_basic_mana(d: CardDefinition) -> Array:
	var out: Array = []
	if not d.is_land():
		return out
	for t in BASIC_TYPES:
		if not d.type_line.contains(str(t[0])):
			continue
		var produced := "{%s}" % t[1]
		var ab := Ability.new()
		ab.ability_id = StringName(str(t[2]))
		ab.kind = &"MANA"
		ab.text = "{T}: Add %s." % produced
		var tap := AbilityCost.new()
		tap.kind = &"TAP"
		ab.costs.append(tap)
		var fx := AbilityEffect.new()
		fx.kind = &"ADD_MANA"
		fx.params = {mana = produced}
		ab.effects.append(fx)
		out.append(ab)
	return out
