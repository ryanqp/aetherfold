class_name CardDatabase
extends RefCounted

const DEFAULT_IR_DIR := "res://engine/cards/ir"
## Lines that only do something in a Conspiracy draft, or count what was noted or removed in one: nothing, in a deck that was built. Also what
## replaces planeswalking: nobody planeswalks without a planar deck (CR 901.4), and there is none in a Commander game here.
const DRAFT_ONLY := "^(?:if you would planeswalk, |reveal ~ as you draft it\\b|as you draft an? (?:creature )?card, |instead of drafting a card from a booster pack, |immediately after the draft, |during the draft, " \
	+ "|as long as ~ is face up during the draft, |each player passes the last card from each booster pack " \
	+ "|[^.]*\\b(?:chosen as you drafted|you exiled with|you noted for|you guessed correctly for a card named|you guessed correctly for) (?:cards named )?~[.,]" \
	+ "|when ~ enters, you may search your hand and/or library for a card with a name noted as you drafted cards named ~\\." \
	+ "|before you shuffle your deck to start the game, you may reveal ~ from your deck and exile [^.]* you drafted that (?:isn't|aren't) in your deck\\.$" \
	+ "|~ enters with x \\+1/\\+1 counters on it, where x is the (?:highest number you noted for|number of cards you removed from the draft with) cards named ~\\.$" \
	+ "|if you removed an? [^.]* from the draft with cards named ~, |other creatures you control of a type you noted for cards named ~ " \
	+ "|as long as you control one or more creatures with a name you noted for cards named ~, |~ attacks a player you noted for cards named ~ )"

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
	for face in d.other_faces():
		(face as CardDefinition).abilities = _abilities_for(face)
	_build_abilities(d)
	return d.in_zone(false)


## Hand-written IR, else what the Oracle text says.
func _abilities_for(d: CardDefinition) -> Array:
	var abs: Array = _ir_for(d)
	if abs.is_empty():
		abs = _read_oracle(d)
	return abs


## OracleIr's reading of the card (spell abilities, else a permanent's lines), cached by everything the reader looks at.
func _read_oracle(d: CardDefinition) -> Array:
	## (what a sticker sheet says is about what its stickers are put on: Fair.on_sheet)
	if d.type_line == "Stickers":
		return []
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


## Oracle lines the engine does not act on yet: not a keyword it enforces, not read into an ability, not done elsewhere. The table lists
## them in History and the inspector. The same count as `line_status` (what the coverage tool uses), on every face: an instant or sorcery
## with a sentence that isn't coded is listed too.
func unread_lines(d: CardDefinition) -> Array:
	var out: Array = []
	for st in line_status(d):
		if not bool((st as Dictionary)["read"]):
			out.append(KeywordDb.describe_unread(str((st as Dictionary)["line"])))
	return out


## Lines the engine reads straight from the permanent's text, not through an ability (extra land drops, counter rules,
## riot, "enters tapped unless ...", commander choice ...).
func _handled_elsewhere(d: CardDefinition, line: String, etb: Dictionary) -> bool:
	var low_line := line.to_lower()
	if d.enters_tapped() and RegEx.create_from_string("^~ enters(?: the battlefield)? tapped\\.?$").search(low_line) != null:
		return true
	## "If you control two or more other lands, ~ enters tapped." (read by EtbRules)
	if not etb.is_empty() and low_line.begins_with("if you control") and low_line.contains("~ enters tapped"):
		return true

	## "~ can't block creatures with power 2 or greater.", "~ must be blocked if able.": combat rules printed on it (CombatRules.on)
	if not OracleIr.CombatWords.line_rules(line).is_empty():
		return true
	## "~ can't attack if defending player controls an untapped creature with power 3 or greater." (RulesEngine._attack_allowed_vs_defenders)
	if RegEx.create_from_string("^~ can't attack if defending player controls an untapped creature with power \\d+ or greater\\.$").search(low_line) != null:
		return true
	## True-Name Nemesis: "~ has protection from the chosen player." (RulesEngine.protected_from)
	if low_line == "~ has protection from the chosen player.":
		return true

	## "~ escapes with a +1/+1 counter on it." (ZoneManager._on_enter, for a permanent cast with escape)
	if RegEx.create_from_string("^~ escapes with (a|an|one|two|three|four|five|\\d+) (\\+1/\\+1|[a-z]+) counters? on it\\.$").search(low_line) != null:
		return true
	## "~ doesn't untap during your untap step if it has a depletion counter on it." (TurnManager._held_tapped)
	if RegEx.create_from_string("^~ doesn't untap during your untap step if it has an? [a-z]+ counter on it\\.$").search(low_line) != null:
		return true

	## "If ~ would be put into a graveyard from anywhere, reveal ~ and shuffle it into its owner's library instead." (ZoneManager.move)
	if low_line == "if ~ would be put into a graveyard from anywhere, reveal ~ and shuffle it into its owner's library instead." \
			or low_line == "if ~ would be put into a graveyard from anywhere, exile it instead.":
		return true
	## "You may have ~ assign its combat damage as though it weren't blocked." (RulesEngine._assigns_as_unblocked)
	if low_line == "you may have ~ assign its combat damage as though it weren't blocked." \
			or low_line == "enchanted creature's controller may have it assign its combat damage as though it weren't blocked.":
		return true
	## "Untap ~ during each other player's untap step." (TurnManager._untap)
	if low_line == "untap ~ during each other player's untap step.":
		return true


	## Enforced while paying (RulesEngine._only_mana_from): only creatures' (basic lands') mana can pay for this spell.
	if low_line.begins_with("spend only mana produced by creatures to cast") or low_line.begins_with("spend only mana produced by basic lands to cast"):
		return true
	## "No maximum hand size" is honoured by RulesEngine.max_hand_size (the cleanup discard, CR 514.1).
	if low_line in ["you have no maximum hand size.", "players have no maximum hand size.", "each player has no maximum hand size."]:
		return true

	## Enforced from the printed text (Holding)
	if low_line.begins_with("you control enchanted "):
		return true
	## Shown on the table: the revealed top card of the library (TableView._revealed_top).
	if low_line == "you may look at the top card of your library any time." or low_line == "play with the top card of your library revealed.":
		return true
	if low_line == "each player can't cast more than one spell each turn.":
		return true
	## Deck-building lines, enforced by CommanderValidator: Backgrounds, Doctor's companion, "a deck can have ...".
	if low_line == "as you create your deck, circle two of the colors below.":
		return true
	if low_line == "choose a background" or low_line == "doctor's companion" or low_line.begins_with("a deck can have ") or low_line.begins_with("draft ~ face up"):
		return true
	if (low_line.begins_with("a deck with this commander ") or low_line.contains(" is your commander, the color identity of ") or low_line.contains(" is your commander, choose a color ")) and not CommanderValidator.deck_rule(line).is_empty():
		return true
	## What a card does while it's drafted (CR 905.2): there's no draft before a Commander game, so nothing is ever noted, removed or passed.
	if RegEx.create_from_string(DRAFT_ONLY).search(low_line) != null:
		return true
	## No Contraption or teammate can be in a two-player Commander game (CR 717, 808).
	if low_line == "if a rigger you control would assemble a contraption, it assembles two contraptions instead.":
		return true
	## Daybound's entry rule is done with the keyword (KeywordRules.sync_day_night).
	if low_line.begins_with("if it's neither day nor night, it becomes day as"):
		return true
	if low_line.begins_with("if ~ is in your opening hand, you may begin the game with it on the battlefield") or low_line.begins_with("if ~ is in your opening hand, you may begin the game with him on the battlefield") \
			or low_line.begins_with("if ~ is in your opening hand, you may begin the game with her on the battlefield"):
		return true

	if low_line.begins_with("~ can't attack or block unless you control another creature with power"):
		return true
	## Blocking rules printed on the attacker, enforced as blockers are declared (RulesEngine._can_block, lures_blockers)
	if low_line == "creatures with power less than ~'s power can't block it.":
		return true

	if low_line == "you may choose not to untap ~ during your untap step." or low_line == "~ doesn't untap during your untap step." \
			or low_line == "skip your draw step.":
		return true
	if ZoneManager.enters_with_counters(d, line).size() == 1:
		return true
	## What color it is is in its catalog row already (CR 604.3 characteristic-defining abilities)
	if low_line == "~ is colorless." and d.colors.is_empty():
		return true
	if low_line in ["~ is all colors.", "~ is all colors. this ability doesn't affect its color identity."] and d.colors.size() == 5:
		return true
	if low_line == "you may play an additional land on each of your turns.":
		return true
	if low_line.ends_with("can be your commander.") or low_line.contains("entering under an opponent's control causes a triggered ability of that creature to trigger"):
		return true
	## ("... triggers an additional time" is read by OracleIr as an extra_trigger static; a variant it can't read stays unread.)
	if low_line == "~ can't be countered." or RegEx.create_from_string(TriggerManager.RIOT_FOR).search(low_line) != null \
			or low_line.contains("while you're the monarch, add an additional"):
		return true
	if str(etb.get("kind", "")) == "REVEAL_OR" and (low_line.begins_with("as ~ enters, you may reveal") or low_line.begins_with("as ~ enters, you may behold")):
		return true
	## "enters tapped unless ..." / reveal-or-tapped / shock: handled as it enters (EtbRules).
	if not etb.is_empty() and RegEx.create_from_string("^(?:~ enters tapped unless .+|~ enters tapped if it's not your turn\\.|as ~ enters, you may (?:reveal|pay) [^.]+\\. if you don't, (?:~|it) enters tapped\\.?)$").search(low_line) != null:
		return true
	return false


## Every line of the card read on its own, so an instant or sorcery with one odd line no longer blames its simple
## lines: [{line, read}]. Lines handled elsewhere or that are keywords count as read; mode bullets are read as part of
## their "Choose ..." line. This is what the coverage tool counts.
func line_status(d: CardDefinition) -> Array:
	var out: Array = []
	for face in (d.all_faces() if d != null else []):
		for st in _face_status(face):
			(st as Dictionary)["face"] = face
			out.append(st)
	return out


## The lines of one face, as {line, read}.
func _face_status(d: CardDefinition) -> Array:
	## (each line is read alone, but "this way" and "additional cost was paid" need to know there is a cost)
	var was := OracleIr.cost_kind
	OracleIr.cost_kind = OracleIr._cost_kind_of(d)
	var out := _face_lines(d)
	OracleIr.cost_kind = was
	return out


func _face_lines(d: CardDefinition) -> Array:
	var out: Array = []
	if d == null or d.is_basic_land() or not _ir_for(d).is_empty():
		return out
	if d.type_line == "Stickers":
		for sticker in d.oracle_text.split("\n", false):
			out.append({"line": str(sticker), "read": OracleIr.FairWords.sheet_line_reads(self, str(sticker))})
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
	## (a spell's lines are checked one by one below; only its other abilities - "When you cycle ~, ..." - cover a line by their text)
	if is_spell:
		covered = covered_apart(d)
	var lines: Array = []
	var anchored := OracleIr.ChosenWords.anchors(text) if not is_spell else {}
	for raw in text.split("\n"):
		var l0 := str(raw).strip_edges()
		## (an anchor word's line counts for what it does: "• Khans — At the beginning of ...")
		lines.append(str((anchored[l0] as Array)[1]) if anchored.has(l0) else l0)
	var skipped: Array = []
	var does := false
	for i in lines.size():
		var raw_line: String = lines[i]
		var line := OracleIr.strip_ability_word(raw_line)
		skipped.append(line.to_lower())
		## Spree and tiered modes are counted one by one: "+ {1} — Destroy target artifact."
		var priced := OracleIr.paid_mode(raw_line)
		if not priced.is_empty():
			out.append({"line": line, "read": OracleIr.mode_reads(str(priced["text"]))})
			continue
		## ("{P}{P} — Draw a card.": so are the modes of the Season cards)
		var paws := RegEx.create_from_string("^(?:\\{P\\})+ — (.+)$").search(raw_line)
		if paws != null:
			out.append({"line": line, "read": is_spell and OracleIr.mode_reads(paws.get_string(1))})
			continue
		if line == "" or line.begins_with("•") or _keyword_line(line) or _handled_elsewhere(d, line, etb):
			continue
		skipped.pop_back()
		## A die's result rows ("1—9 | Draw a card.") are read with their "Roll a d20." line (OracleIr.die_table).
		if OracleIr.die_row(line) != null:
			continue
		## Level up / station band headers and their P/T lines are applied by LayerManager (KeywordLines.read_bands).
		if RegEx.create_from_string("^(LEVEL|STATION) \\d+(-\\d+|\\+)$").search(line) != null or RegEx.create_from_string("^\\d+/\\d+$").search(line) != null:
			out.append({"line": line, "read": true})
			continue
		if covered.has(line) and not noted.has(line):
			out.append({"line": line, "read": true})
			continue
		## "Exhaust — {3}: ...", "Boast — {1}: ...": the ability's own text goes without the word in front.
		var worded := OracleIr.prefixed(line)
		if worded != null:
			out.append({"line": line, "read": covered.has(worded.get_string(2)) and not noted.has(worded.get_string(2)) and not noted.has(line)})
			continue
		var ok := false
		var clean := line.trim_suffix(".")
		if line.contains("{P} worth of modes"):
			var seasonal := OracleIr.new()
			seasonal._is_spell = true
			ok = is_spell and not seasonal._read_modal(d, text).is_empty()
		elif (line.ends_with("—") and line.to_lower().contains("choose ")) or (is_spell and line.to_lower().begins_with("choose ") and i + 1 < lines.size() and str(lines[i + 1]).begins_with("•")):
			## A "Choose one —" line and its bullets: read together as one modal ability.
			if is_spell:
				var mr := OracleIr.new()
				mr._is_spell = true
				ok = not mr._read_modal(d, text).is_empty()
			else:
				var bullets: Array = []
				var j := i + 1
				while j < lines.size() and str(lines[j]).begins_with("•"):
					bullets.append(str(lines[j]).substr(1).strip_edges())
					j += 1
				ok = not OracleIr.new()._modal_permanent_line(d, line, bullets).is_empty()
		elif is_spell:
			var rd := OracleIr.new()
			rd._is_spell = true
			## (a "Roll a d20." line reads with the result rows under it)
			OracleIr.die_table = []
			var rj := i + 1
			while rj < lines.size() and OracleIr.die_row(str(lines[rj])) != null:
				OracleIr.die_table.append(OracleIr.die_row(str(lines[rj])))
				rj += 1
			## Rules about casting it (target / self discounts, "cast ~ only during combat") are read by OracleIr.spell_rule.
			ok = not OracleIr.spell_rule(clean).is_empty()
			if not ok:
				ok = rd._read_effects(line)
				does = does or ok
			OracleIr.die_table = []
			## A line that changes the line above ("~ deals 3 damage to any target." / "Morbid — ~ deals 5 damage instead if a
			## creature died this turn."): OracleIr._read reads a spell's lines into one effect list, so it's read after that line.
			if not ok and i > 0 and str(lines[i - 1]) != "" and not str(lines[i - 1]).begins_with("•"):
				var rd2 := OracleIr.new()
				rd2._is_spell = true
				var prev_line := OracleIr.strip_ability_word(str(lines[i - 1]))
				if not _keyword_line(prev_line) and rd2._read_effects(prev_line):
					ok = rd2._read_effects(line)
			## (OracleIr._read says it another way when that's what can be read)
			if not ok:
				var said := OracleIr.MoreWords.line_said(line)
				ok = said != "" and OracleIr.new()._reads_fully(said)
		elif noted.has(line):
			ok = false
		else:
			ok = OracleIr.line_fully_read(d, clean) and not OracleIr.was_turned_down(d, clean)
		out.append({"line": line, "read": ok and not (is_spell and OracleIr.rejected.has(d.name))})
	## (every line can be read, but the card as a whole can't: a spell without an effect of its own does nothing)
	if is_spell and does and not d.abilities.any(func(a: Variant) -> bool: return (a as Ability).kind == &"SPELL" and not (a as Ability).effects.is_empty()):
		out[-1]["read"] = false
	## A spell's lines read together say what they say alone, or the card isn't read: a sentence left over in the spell that no line answers for
	## ("each of those creatures", after a line that makes a token).
	if is_spell and not out.is_empty() and out.all(func(row: Dictionary) -> bool: return bool(row["read"])):
		for a in d.abilities:
			for fx in ((a as Ability).effects if (a as Ability).kind == &"SPELL" else []):
				if str((fx as AbilityEffect).kind) != "NOTE_UNREAD":
					continue
				var left := str((fx as AbilityEffect).params.get("text", "")).to_lower().trim_suffix(".")
				if OracleIr.spell_rule(str((fx as AbilityEffect).params.get("text", ""))).is_empty() and not skipped.any(func(l: String) -> bool: return l.contains(left)):
					out[-1]["read"] = false
	return out


## The texts of an instant's or sorcery's abilities other than the spell itself.
func covered_apart(d: CardDefinition) -> Array:
	var out: Array = []
	for a in d.abilities:
		if (a as Ability).kind != &"SPELL" and not _has_note(a as Ability) and str((a as Ability).text) != "":
			out.append(str((a as Ability).text).strip_edges())
	return out


func _has_note(ab: Ability) -> bool:
	for fx in ab.effects:
		var e := fx as AbilityEffect
		if e == null:
			continue
		## (also inside a mode, a row of a die table or "When you do, ...")
		if str(e.kind) == "NOTE_UNREAD" or OracleIr.has_note(e.params):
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
static var _basic_mana: Dictionary = {}


## The mana ability that goes with a basic land type (CR 305.6), null for anything else.
static func basic_mana(land_type: String) -> Ability:
	if _basic_mana.is_empty():
		for t in BASIC_TYPES:
			var d := CardDefinition.new()
			d.type_line = "Land — " + str(t[0])
			_basic_mana[str(t[0])] = CardDatabase.new()._infer_basic_mana(d)[0]
	return _basic_mana.get(land_type)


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
