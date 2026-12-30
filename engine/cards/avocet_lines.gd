extends "res://engine/cards/osprey_lines.gd"
## Whole lines nothing before OspreyLines reads, and the conditions and spell lines only they have.
## No class_name: preload it (KiteWords.AvocetLines).

## Whole lines, lower case and without the final period -> what they are.
const LINES := {
	"activated abilities of the chosen permanent can't be activated": {"scope": "NONE", "cant_activate": {"the_chosen": true}, "mana_too": true},
	"you control your opponents while they're searching their libraries": {"scope": "NONE", "search_boss": true},
	"while an opponent is searching their library, they exile each card they find. you may play those cards for as long as they remain exiled, and you may spend mana as though it were mana of any color to cast them":
		{"scope": "NONE", "search_loot": true},
	"you may activate abilities of other creatures you control as though those creatures had haste": {"scope": "NONE", "quick_acts": "OTHERS"},
	"spells cost an additional \"sacrifice a swamp\" to cast for each black mana symbol in their mana costs":
		{"scope": "NONE", "pip_toll": {"pip": "B", "query": {"subtype": "Swamp"}, "noun": "a Swamp"}},
	"activated abilities cost an additional \"sacrifice a swamp\" to activate for each black mana symbol in their activation costs":
		{"scope": "NONE", "act_cost": {"who": "ANY", "of": {}, "also": {"kind": "sacrifice", "per_pip": "B", "n": 1, "query": {"subtype": "Swamp"}, "text": "Sacrifice a Swamp"}}},
	"each player may look at cards they exiled with ~, and they may play lands and cast spells from among those cards":
		{"scope": "NONE", "play_exiled_with": true, "anyone": true, "exiled_by_you": true},
	"~ gets +x/+x, where x is the greatest number of stored results on it of the same value":
		{"scope": "SELF", "power": 0, "toughness": 0, "x_power": {"expr": "STORED_SAME"}, "x_toughness": {"expr": "STORED_SAME"}},
	"if you would roll one or more six-sided dice, instead roll them and you may exchange one result with ~'s base power or base toughness": {"scope": "NONE", "roll_swap": 6},
}


static func line(def: CardDefinition, t: String) -> Array:
	var low := t.to_lower().trim_suffix(".").replace("−", "-")
	if LINES.has(low):
		return _static((LINES[low] as Dictionary).duplicate(true))
	var got := _whole_line(def, low)
	return got if not got.is_empty() else _shaped(def, low)


## An ability that's done instead of the draw it takes the place of.
static func _instead(effects: Array, text: String) -> Dictionary:
	return {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "effects": effects, "restrictions": [], "text": text}


static func _whole_line(def: CardDefinition, low: String) -> Array:
	match low:
		"+1: create a 1/1 black and green insect creature token, then mill a card. if an insect card was milled this way, put a loyalty counter on ~ and repeat this process":
			var once := _plain(def, "+1: Create a 1/1 black and green Insect creature token, then mill a card.")
			if once.is_empty():
				return []
			var again: Array = [_fx_row("PUT_COUNTER", {"self": true, "name": "loyalty", "n": 1})] + (once[0]["effects"] as Array).duplicate(true)
			(once[0]["effects"] as Array).append(_fx_row("MILLED_AGAIN", {"query": {"subtype": "Insect"}, "do": again}))
			return once
		"as ~ enters, roll a six-sided die twice. its base power becomes the first result and its base toughness becomes the second result":
			return _trig({"on": "AS_ENTERS"}, [_fx_row("ROLL_BASE")]) + _static({"scope": "SELF", "cda_pt": {"p": {"expr": "ROLLED", "i": 0}, "t": {"expr": "ROLLED", "i": 1}}})
		"{2}: the next time you would draw a card this turn, instead put the top card of the exiled pile into its owner's hand":
			return _with(def, "{2}: Draw a card.", [_fx_row("DRAW_RULE", {"once": true,
				"rule": {"who": "YOU", "do": _instead([_fx_row("PILE_TOP")], "put the top card of the exiled pile into its owner's hand")}})])
		"if you would draw a card, you may instead put the top card of the pile you exiled into your hand":
			return _static({"scope": "NONE", "draw_rule": {"who": "YOU", "may": true, "pile": true, "do": _instead([_fx_row("PILE_TOP")], "put the top card of the pile you exiled into your hand")}})
		"{1}, {t}: put a charge counter on ~. note the type of mana spent to pay this activation cost":
			return _more(def, "{1}, {T}: Put a charge counter on ~.", [_fx_row("NOTE_MANA")])
		"{x}, {t}: you may exile a nonland card from your hand. you may cast that card for as long as it remains exiled. put a charge counter on ~ and note the type and amount of mana spent to pay this activation cost":
			return _more(def, "{X}, {T}: You may exile a nonland card from your hand. You may cast that card for as long as it remains exiled. Put a charge counter on ~.", [_fx_row("NOTE_MANA")])
		"{t}, remove a charge counter from ~: add one mana of ~'s last noted type", "{t}, remove a charge counter from ~: add ~'s last noted type and amount of mana":
			return _with(def, "{T}, Remove a charge counter from ~: Add {C}.", [_fx_row("ADD_MANA", {"mana": "{OWN_NOTED}"})])
		"{t}: when you next activate an ability that isn't a mana ability this turn by spending four or more mana to activate it, copy that ability. you may choose new targets for the copy":
			return _with(def, "{T}: Draw a card.", [_fx_row("WATCH", {"until": "END_OF_TURN", "once": true,
				"text": "Whenever you spend four or more mana to activate an ability, copy that ability. You may choose new targets for the copy."})])
		"whenever you spend four or more mana to activate an ability, copy that ability. you may choose new targets for the copy":
			var twin := _plain(def, "Whenever you activate an ability that isn't a mana ability, copy that ability. You may choose new targets for the copy.")
			if not twin.is_empty():
				(twin[0]["trigger"] as Dictionary)["spent_min"] = 4
			return twin
		"whenever you cast a sorcery spell, copy the enchanted instant card. you may cast the copy without paying its mana cost. if you do, exile the enchanted card and attach ~ to another instant card in a graveyard":
			return _with(def, "Whenever you cast a sorcery spell, draw a card.", [_fx_row("COPY_CARD", {"cards": "HOST"}), _fx_row("CAST_EXILED", {"n": 1, "did_link": "cast_it"}),
				_fx_row("VOLUTE", {"if_link": "cast_it"})])
		"if a player would draw a card, that player exiles the top card of one of their opponents' libraries face down instead":
			return _static({"scope": "NONE", "draw_rule": {"who": "EACH", "do": _instead([_fx_row("FATE_OUT")], "exile the top card of one of their opponents' libraries face down")}})
		"when ~ enters, roll five six-sided dice and store those results on it":
			return _with(def, "When ~ enters, draw a card.", [_fx_row("ROLL_DIE", {"sides": 6, "n": 5}), _fx_row("STORE_ROLLS")])
		"at the beginning of combat on your turn, you may reroll any number of ~'s stored results":
			return _with(def, "At the beginning of combat on your turn, draw a card.", [_fx_row("REROLL_STORED")])
		"+1: creatures in each sector can be blocked this turn only by creatures in the same sector":
			return _with(def, "+1: Draw a card.", [_fx_row("SECTOR_PICK", {"act": "each_sector_blocks"})])
		"-1: put a +1/+1 counter on each creature in the sector of your choice":
			return _with(def, "−1: Draw a card.", [_fx_row("SECTOR_PICK", {"act": "counters"})])
		"-5: destroy all creatures in the sector of your choice":
			return _with(def, "−5: Draw a card.", [_fx_row("SECTOR_PICK", {"act": "destroy"})])
		"{w}{u}{b}{r}{g}, {t}: mill five cards. put all creature cards with activated abilities that aren't mana abilities from among the milled cards into your hand":
			return _with(def, "{W}{U}{B}{R}{G}, {T}: Draw a card.", [_fx_row("MILL", {"n": 5, "who": "CONTROLLER"}),
				_fx_row("TAKE_CARDS", {"filter": {"type": "creature", "has_act": true}, "all": true, "to": "HAND"})])
		"{1}: prevent the next 1 damage to what this guards this turn":
			return _with(def, "{1}: Draw a card.", [_fx_row("GUARD")])
		"discard a land card: put two charge counters on the spell. you may choose a new target for it":
			return _with(def, "Discard a land card: Draw a card.", [_fx_row("STORM_UP", {"n": 2})])
	return []


static func _shaped(def: CardDefinition, low: String) -> Array:
	## "As long as ~ isn't on the battlefield, it's a 1/1 Insect creature in addition to its other types." (CardDefinition.in_zone)
	var m := _m("^as long as ~ isn't on the battlefield, it's an? (\\d+)/(\\d+) ([a-z]+) creature in addition to its other types$", low)
	if m != null and SubtypeDb.canonical(m.get_string(3)) != "":
		return _static({"scope": "NONE", "away": {"p": m.get_string(1), "t": m.get_string(2), "subtype": SubtypeDb.canonical(m.get_string(3))}})
	## "When ~ enters, search your library for five cards, exile them in a face-down pile, and shuffle that pile. Then shuffle your library."
	m = _m("^when ~ enters, search your library for (\\w+) cards, exile them in a face-down pile, and shuffle that pile\\. then shuffle your library$", low)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _with(def, "When ~ enters, draw a card.", [_fx_row("SEARCH", {"zones": ["LIBRARY"], "picks": [{"filter": {}, "n": OracleIr._num(m.get_string(1))}], "to": "EXILE",
			"face_down": true}), _fx_row("PILE")])
	return []


static func condition(_r: OracleIr, t: String) -> Dictionary:
	return {"other_act": true} if t == "~ has another activated ability" else {}


## Lines of an instant or sorcery that are about the spell itself.
static func spell_rule(s: String) -> Dictionary:
	if s.to_lower().trim_suffix(".") == "while ~ is on the stack, any player may discard a land card to put two charge counters on it and choose a new target for it":
		return OracleIr._st({"scope": "NONE", "on_stack": "Discard a land card: Put two charge counters on the spell. You may choose a new target for it."})
	return {}
