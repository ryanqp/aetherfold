extends "res://engine/cards/dipper_lines.gd"
## Whole lines of permanents nothing before DipperLines reads, and a few conditions and counts.
## No class_name: preload it (KiteWords.MerlinLines).

## Whole lines, lower case and without the final period -> what they are.
const SAID := {
	"if a source would deal damage to the chosen player or a permanent they control, it deals double that damage instead":
		{"scope": "NONE", "damage_mod": {"from": {}, "times": 2, "to": {"player": "CHOSEN", "object": {"controller": "CHOSEN_PLAYER"}}}},
	"a player losing unspent mana causes that player to lose that much life": {"scope": "NONE", "mana_burn": true},
	"if damage would be dealt to you, exile that many cards from your graveyard instead. if you can't, you lose the game": {"scope": "NONE", "shield": {"from": {}, "instead": true,
		"to": {"player": "YOU"}, "then": [{"effects": [{"kind": "SPOIL", "params": {"n": {"expr": "EVENT_AMOUNT"}}}]}]}},
	"lands you control and land cards you own that aren't on the battlefield are deserts in addition to their other types":
		{"scope": "ALL", "query": {"type": "land", "controller": "SOURCE_CONTROLLER"}, "land_add": ["Desert"], "elsewhere": true},
	"all creatures can attack your opponents and planeswalkers your opponents control as though those creatures had haste": {"scope": "NONE", "quick_at": true},
	"if a creature you control would enter while you control an attacking creature, instead it enters tapped and attacking": {"scope": "NONE", "joins_attack": true},
	"each player may attack only the nearest opponent in the last chosen direction and planeswalkers controlled by that opponent": {"scope": "NONE", "one_way": true},
	"each player may attack only the nearest opponent in the chosen direction and planeswalkers controlled by that opponent": {"scope": "NONE", "one_way": true},
	"~ can't attack or block unless you tap an untapped creature you control not declared as an attacking or blocking creature this combat":
		{"scope": "SELF", "keywords": ["Can attack only by tapping 1 creatures", "Can block only by tapping 1 creatures"]},
	"you may assign ~'s combat damage divided as you choose among defending player and/or any number of creatures they control": {"scope": "SELF", "keywords": ["Divides its damage freely"]},
	"you may spend white mana as though it were mana of any color. you may spend other mana only as though it were colorless mana": {"scope": "NONE", "dawn": true},
	"enchanted creature has \"if ~ would untap during your untap step, remove a +1/+1 counter from it instead. if you do, untap it.\"":
		{"scope": "NONE", "untap_fee": {"counter": "+1/+1", "then": true, "query": {"is_host": true}}},
	"note the mana value of each card as it's put into exile": {"scope": "NONE", "notes_exiled": true},
	"~'s power is equal to the greatest number noted for it this turn": {"scope": "SELF", "cda_pt": {"p": {"expr": "EXILED_HIGH"}}},
	"equipped creature is a copy of the last chosen card": {"scope": "NONE", "worn_shape": true},
	"the top card of your library has plot. the plot cost is equal to its mana cost": {"scope": "NONE", "lend_kw": {"cards": {"who": "YOU", "zone": "LIBRARY", "top": true}, "texts": ["plot =mc"]}},
	"you may plot nonland cards from the top of your library": {"scope": "NONE", "plot_top": true},
	"you may cast creature spells from your graveyard using their sneak abilities": {"scope": "NONE", "yard_sneak": {"type": "creature"}},
	"if an effect causes you to discard a card, discard it, but you may put it on top of your library instead of into your graveyard": {"scope": "NONE", "discard_on_top": "EFFECT"},
	"if a spell or ability an opponent controls causes you to discard a card, you may reveal that card and put it on top of your library instead of putting it anywhere else":
		{"scope": "NONE", "discard_on_top": "FOE"},
	"all slivers have \"if ~ would be put into a graveyard, you may put it on top of its owner's library instead.\"": {"scope": "NONE", "or_on_top": {"subtype": "Sliver"}},
	"all instances of color words in the text of spells and permanents are changed to the chosen color word": {"scope": "NONE", "hue_words": true},
	"as long as the top card of your graveyard is a creature card, ~ has the full text of that card and has the text \"{2}: discard a card.\"": {"scope": "NONE", "top_shape": "{2}: Discard a card."},
	"if a source controlled by one of the chosen players would deal damage to the other chosen player or a permanent that player controls, that source deals double that damage to that player or permanent instead":
		{"scope": "NONE", "damage_mod": {"from": {"other_seat": true}, "times": 2, "to": {"two_seats": "THINGS"}}},
	"players can't cast spells or play lands with a name originally printed in the arabian nights expansion":
		{"scope": "NONE", "ban": {"who": "ANY", "cast": {"filter": {"first_in": "ARN"}}, "land": {"filter": {"first_in": "ARN"}}}},
	"any time you could mulligan and ~ is in your hand, you may exile all the cards from your hand, then draw that many cards": {"scope": "NONE", "powder": true},
	"rather than pay {2} for each previous time you've cast ~ from the command zone this game, pay 2 life that many times": {"scope": "NONE", "tax_in_life": 2},
	"other creatures you control that are enchanted by auras you control have base power and toughness 4/4 and have flying": {"scope": "OTHERS", "base_pt": [4, 4], "keywords": ["Flying"],
		"query": {"controller": "SOURCE_CONTROLLER", "type": "creature", "has_attached": {"subtype": "Aura", "controller": "SOURCE_CONTROLLER"}}},
	"each spell you cast costs {1} less to cast for each of the chosen colors it is": {"scope": "NONE", "cost_change": {"who": "YOU", "less": true, "amount": 1, "per": {"what": "CHOSEN_HUES"}}},
	"basic lands of the first chosen type are the second chosen type": {"scope": "ALL", "query": {"basic_land": true, "land_pair_first": true}, "land_set": ["SECOND"]},
	"if damage would be dealt to you, prevent that damage. exile a card from your graveyard for each 1 damage prevented this way": {"scope": "NONE", "shield": {"from": {},
		"to": {"player": "YOU"}, "then": [{"effects": [{"kind": "SPOIL", "params": {"n": {"expr": "EVENT_AMOUNT"}, "safe": true}}]}]}},
	"once during each of your turns, you may play a land or cast a spell from among the cards exiled with ~ without paying its mana cost":
		{"scope": "NONE", "play_exiled_with": {"once": true, "free": true, "condition": {"my_turn": true}}},
	"you may pay {0} rather than pay the power-up cost of the first power-up ability you activate during each of your turns":
		{"scope": "NONE", "act_cost": {"who": "YOU", "free": true, "first": "power_ups", "kw": ["power-up"], "condition": {"my_turn": true}}},
	"the first activated ability you activate during your turn that targets a creature you control costs {2} less to activate":
		{"scope": "NONE", "act_cost": {"who": "YOU", "less": true, "amount": 2, "first": "own_aims", "condition": {"my_turn": true}, "targets": {"query": {"type": "creature", "controller": "SOURCE_CONTROLLER"}}}},
	"if ~ would deal combat damage to a creature, prevent that damage and that creature's owner shuffles it into their library":
		{"scope": "NONE", "shield": {"combat": true, "from": {"self": true}, "to": {"object": {"type": "creature"}}, "then": [{"effects": [{"kind": "SHUFFLE_AWAY", "params": {"trigger_object": true}}], "sure": true}]}},
	"your devotion to each color and each combination of colors is increased by one": {"scope": "NONE", "devotion_more": 1},
	"if an opponent who controls at least as many lands as you do would put a land onto the battlefield, that player instead puts that land onto the battlefield then sacrifices a land of their choice":
		{"scope": "NONE", "land_toll": true},
	"if your life total would be reduced to 0 or less, instead transform ~ and your life total becomes 3. then if ~ didn't transform this way, you lose the game": {"scope": "NONE", "angel_at_zero": 3},
	"each other creature you control gets +3/+3 as long as it's not attacking or blocking":
		{"scope": "OTHERS", "query": {"type": "creature", "controller": "SOURCE_CONTROLLER", "in_combat": false}, "power": 3, "toughness": 3},
	"creature spells you control and creature cards you own in any zone other than the battlefield or the stack get +3/+3": {"scope": "NONE", "beyond": {"p": 3, "t": 3, "query": {"type": "creature"}}},
	"as long as ~ is enchanted by exactly two auras, it has base power and toughness 5/5 and vigilance":
		{"scope": "SELF", "base_pt": [5, 5], "keywords": ["Vigilance"], "condition": {"worn": {"kind": "Aura", "min": 2, "max": 2}}},
	"as long as ~ is enchanted by three or more auras, it has base power and toughness 10/10, vigilance, and trample":
		{"scope": "SELF", "base_pt": [10, 10], "keywords": ["Vigilance", "Trample"], "condition": {"worn": {"kind": "Aura", "min": 3, "max": 99}}},
	"as long as the top card of your library is a creature card, ~ gets +3/+3":
		{"scope": "SELF", "power": 3, "toughness": 3, "condition": {"top_is": {"zone": "LIBRARY", "query": {"type": "creature"}}}},
	"as long as the top card of your library is a land card, ~ has \"{t}: add two mana of any one color.\"":
		{"scope": "SELF", "grant_text": "{T}: Add two mana of any one color.", "condition": {"top_is": {"zone": "LIBRARY", "query": {"type": "land"}}}},
	"as long as the top card of your library is a creature card, creatures you control that share a color with that card get +1/+1":
		{"scope": "ALL", "query": {"type": "creature", "controller": "SOURCE_CONTROLLER", "hue_of_top": true}, "power": 1, "toughness": 1, "condition": {"top_is": {"zone": "LIBRARY", "query": {"type": "creature"}}}},
	"~'s power is equal to the last chosen number and its toughness is equal to 7 minus that number":
		{"scope": "SELF", "cda_pt": {"p": {"expr": "PUT_IN", "key": "chosen_number"}, "t": {"expr": "MINUS", "of": [7, {"expr": "PUT_IN", "key": "chosen_number"}]}}},
	"lands your opponents control with the chosen name lose all land types and abilities, and they gain \"{t}: add one mana of any color.\"":
		{"scope": "ALL", "query": {"type": "land", "controller": "OPPONENT", "name": "$chosen"}, "lose_abilities": true, "set_subtypes": [], "grant_text": "{T}: Add one mana of any color."},
	"spells with the chosen names can't be cast and lands with the chosen names can't be played":
		{"scope": "NONE", "ban": {"who": "ANY", "cast": {"filter": {"named_here": true}}, "land": {"filter": {"named_here": true}}}},
	"creatures controlled by players who chose war get +3/+0": {"scope": "ALL", "query": {"type": "creature", "said": "war"}, "power": 3, "toughness": 0},
	"creatures controlled by players who chose peace get +0/+3": {"scope": "ALL", "query": {"type": "creature", "said": "peace"}, "power": 0, "toughness": 3},
	"~ has all loyalty abilities of all other planeswalkers on the battlefield": {"scope": "SELF", "borrow": {"from": "BATTLEFIELD", "query": {"type": "planeswalker", "other": true}, "only": "LOYALTY"}},
	"enchanted creature gets +2/+2 and can't become suspected": {"scope": "ENCHANTED", "power": 2, "toughness": 2, "keywords": ["Can't become suspected"]},
	"~ can't have more than seven dream counters on it": {"scope": "NONE", "counter_cap": {"name": "dream", "n": 7}},
	"~'s power is equal to the total power of the exiled cards and its toughness is equal to their total toughness":
		{"scope": "SELF", "cda_pt": {"p": {"expr": "EXILED_STAT", "stat": "power"}, "t": {"expr": "EXILED_STAT", "stat": "toughness"}}},
	"~ costs {7} less to cast if it targets a spell or ability that targets a creature you control with power 7 or greater": {"scope": "NONE", "cost_change_self": {"less": true, "amount": 7,
		"targets": {"aims_at": {"has": [{"controller": "SOURCE_CONTROLLER", "type": "creature", "power_min": 7}]}}}},
}


static func line(def: CardDefinition, t: String) -> Array:
	var low := t.to_lower().trim_suffix(".")
	if SAID.has(low):
		return _static((SAID[low] as Dictionary).duplicate(true))
	for reader in [_on_entry, _others]:
		var got: Array = reader.call(def, t, low)
		if not got.is_empty():
			return got
	return []


## "As ~ enters, ..."
static func _on_entry(def: CardDefinition, _t: String, low: String) -> Array:
	if low == "as ~ enters, you may have it become a copy of any creature on the battlefield until end of turn, except it has haste":
		var copy := _plain(def, "You may have ~ enter as a copy of any creature on the battlefield, except it has haste.")
		if copy.size() != 1 or not (copy[0].get("static", {}) as Dictionary).has("enter_as_copy"):
			return []
		(copy[0]["static"]["enter_as_copy"] as Dictionary)["this_turn"] = true
		return copy
	if low == "as ~ enters, choose two colors":
		return [_as_enters([_fx_row("TWO_HUES")])]
	if low == "as ~ enters, choose a color word":
		return [_as_enters([_fx_row("CHOOSE_AS", {"what": "COLOR", "among": ["W", "U", "B", "R", "G"]})])]
	if low == "as ~ enters, choose two players":
		return [_as_enters([_fx_row("TWO_SEATS")])]
	if low == "as ~ enters, put a phylactery counter on an artifact you control":
		return [_as_enters([_fx_row("MARK_ONE", {"name": "phylactery", "query": {"type": "artifact", "controller": "SOURCE_CONTROLLER"}})])]
	if low == "as ~ enters, note your life total":
		return [_as_enters([_fx_row("NOTE_LIFE")])]
	if low == "as ~ enters, choose a nonbasic land card name":
		return [_as_enters([_fx_row("CHOOSE_NAME", {"filter": {"type": "land", "nonbasic": true}})])]
	if low == "as ~ enters, you and an opponent each choose a card name other than a basic land card name":
		return [_as_enters([_fx_row("TWO_NAMES")])]
	if low == "as ~ enters, each player chooses war or peace":
		return [_as_enters([_fx_row("EACH_SAYS", {"among": ["war", "peace"]})])]
	if low == "as ~ enters, exile any number of creature cards from your graveyard":
		return [_as_enters([_fx_row("OUT_IN", {"query": {"type": "creature"}})])]
	if low == "you may have ~ enter tapped. if you do, you get two rad counters":
		return [_as_enters([_fx_row("TAP_IN", {"rad": 2})])]
	if low == "as ~ enters, secretly choose an opponent":
		return _plain(def, "As ~ enters, choose an opponent.")
	if low == "as ~ enters, choose a card type shared among two exiled cards used to craft it":
		return [_as_enters([_fx_row("SHARED_TYPE")])]
	if low == "~ enters with three +1/+1 counters on it if you didn't cast it from your hand":
		var unless := _plain(def, "~ enters with three +1/+1 counters on it.")
		if not unless.is_empty():
			(unless[0]["trigger"] as Dictionary)["condition"] = {"not": {"cast_zone": "HAND"}}
		return unless
	if low == "~ enters with a number of +1/+1 counters on it equal to the greatest mana value among cards in exile":
		var top := _plain(def, "~ enters with three +1/+1 counters on it.")
		if not top.is_empty():
			(top[0]["effects"][0]["params"] as Dictionary)["n"] = {"expr": "MAX_MV", "query": {"zone": "EXILE", "owners": "ALL"}}
		return top
	if low == "as ~ enters, choose left or right":
		return [_as_enters([_fx_row("CHOOSE_WAY")])]
	var some := _m("^as ~ enters, choose two abilities from among (.+)$", low)
	if some != null:
		return [_as_enters([_fx_row("SOME_WORDS", {"n": 2, "among": _abilities(some.get_string(1))})])]
	## "As ~ becomes attached to a creature, ...": KeywordRules.does_at_once "AS_WORN"
	if low == "as ~ becomes attached to a creature, choose a color":
		return _trig({"on": "AS_WORN", "at_once": true}, [_fx_row("CHOOSE_AS", {"what": "COLOR", "among": ["W", "U", "B", "R", "G"]})])
	if low == "as ~ becomes attached to a creature, choose an exiled creature card used to craft ~":
		return _trig({"on": "AS_WORN", "at_once": true}, [_fx_row("PICK_EXILED", {"cards": "WITH", "filter": {"type": "creature"}, "n": 1}),
			_fx_row("COPY_PERMANENT", {"of": "CARD", "trigger_object": true, "duration": {"while": "ATTACHED"}})])
	if low == "as ~ enters, choose two basic land types":
		return [_as_enters([_fx_row("TWO_LANDS")])]
	if low == "as ~ enters, pay any amount of life":
		return [_as_enters([_fx_row("LIFE_IN")])]
	if low == "as ~ enters, pay any amount of life. the amount you pay can't be more than the total number of white nontoken permanents your opponents control plus the total number of white cards in their graveyards":
		return [_as_enters([_fx_row("LIFE_IN", {"most": {"expr": "SUM", "of": [{"query": {"permanent": true, "color": "W", "nontoken": true, "controller": "OPPONENT"}},
			{"query": {"zone": "GRAVEYARD", "owners": "OPPONENTS", "color": "W"}}]}})])]
	var m := _m("^as ~ enters, sacrifice any number of untapped (\\w+)s$", low)
	if m != null and SubtypeDb.canonical(m.get_string(1)) != "":
		return [_as_enters([_fx_row("EAT_IN", {"query": {"subtype": SubtypeDb.canonical(m.get_string(1)), "tapped": false}})])]
	return []


## "first strike, vigilance, and lifelink" -> their names as keywords.
static func _abilities(list: String) -> Array:
	return Array(list.replace(", and ", ", ").replace(" and ", ", ").split(", ")).map(func(w: String) -> String: return w.left(1).to_upper() + w.substr(1))


static func _others(def: CardDefinition, _t: String, low: String) -> Array:
	## "Humans you control have each of the chosen abilities." (as it entered: "choose two abilities from among ...")
	var each := _m("^(.+) have each of the chosen abilities$", low)
	if each != null:
		var from := _m("choose two abilities from among ([^.]+)\\.", OracleIr.normalize(def).to_lower())
		var all: Array = []
		for word in (_abilities(from.get_string(1)) if from != null else []):
			var one := _plain(def, "%s have %s." % [_t.left(each.get_string(1).length()), str(word).to_lower()])
			if one.size() != 1 or str(one[0]["kind"]) != "STATIC":
				return []
			(one[0]["static"] as Dictionary)["condition"] = {"picked": str(word)}
			all.append_array(one)
		return all
	if low == "each noncreature, non-equipment artifact is an equipment with equip {x} and \"equipped creature gets +x/+0,\" where x is that artifact's mana value":
		var brawl := {"type": "artifact", "not_type": "creature", "not_printed": "Equipment"}
		return _static({"scope": "ALL", "query": brawl, "subtype_add": ["Equipment"]}) + _static({"scope": "ALL", "query": brawl.duplicate(), "grant_text": "Equip {=mv}\nEquipped creature gets +=mv/+0"})
	var more := _named_ones(def, low)
	if not more.is_empty():
		return more
	if low == "whenever one or more other nontoken permanents with a name originally printed in the arabian nights expansion are on the battlefield, their controllers sacrifice them":
		var old := {"permanent": true, "nontoken": true, "first_in": "ARN", "other": true}
		return _trig({"on": "STATE_COND", "state": {"controls": old, "min": 1}}, [_fx_row("MOVE_ALL", {"query": old, "to": "GRAVEYARD"})])
	if low == "whenever damage is dealt to one of the chosen players, the other chosen player also loses that much life":
		return _trig({"on": "SOURCE_DAMAGE", "from": {}, "to": {"two_seats": true}, "together": "PLAYER"}, [_fx_row("OTHER_LOSES", {"n": {"expr": "EVENT_AMOUNT"}})])
	if low == "whenever you discard one or more cards, exile them from your graveyard":
		return _with(def, "Whenever you discard one or more cards, draw a card.", [_fx_row("OUT_WITH")])
	if low == "when enchanted creature dies, choose a creature at random ~ can enchant. return ~ to the battlefield attached to that creature":
		return _with(def, "When enchanted creature dies, draw a card.", [_fx_row("WANDER", {"random": true})])
	if low == "when enchanted creature leaves the battlefield, that creature's controller returns ~ from its owner's graveyard to the battlefield":
		return _with(def, "When enchanted creature leaves the battlefield, draw a card.", [_fx_row("WANDER", {"who": "TRIGGER_PLAYER"})])
	each = _m("^creature cards in your graveyard have sneak ((?:\\{\\w\\})+)$", low)
	if each != null:
		var lends := _plain(def, "Creature cards in your graveyard have flashback %s." % each.get_string(1).to_upper())
		if lends.size() == 1 and (lends[0].get("static", {}) as Dictionary).has("lend_kw"):
			(lends[0]["static"]["lend_kw"] as Dictionary)["texts"] = ["sneak " + each.get_string(1)]
			return lends
		return []
	if low.begins_with("pay enchanted creature's mana cost: remove a net counter from ~"):
		var fee := _plain(def, "{1}: Remove a net counter from ~.")
		if fee.size() != 1 or not low.ends_with("only the controller of the enchanted creature may activate this ability"):
			return []
		fee[0]["costs"] = [{"kind": "MANA", "mana": "{0}"}]
		(fee[0]["restrictions"] as Array).append_array(["ANY_PLAYER", {"host_seat": true}, {"host_cost": true}])
		return fee
	if low.begins_with("exile a creature card from your graveyard and pay its mana cost: create a token that's a copy of that card"):
		var twin := _plain(def, "Exile a creature card from your graveyard: Create a token that's a copy of that card. Activate only as a sorcery.")
		if twin.size() != 1 or (twin[0]["effects"] as Array).size() != 1:
			return []
		twin[0]["costs"] = [{"kind": "PART", "part": {"kind": "exile_gy", "n": 1, "query": {"type": "creature"}, "pay_it": true, "text": "exile a creature card from your graveyard"}}]
		(twin[0]["effects"][0]["params"] as Dictionary)["copy_of"] = "PAID"
		(twin[0]["restrictions"] as Array).append({"card_cost": true})
		return twin
	if low == "enchanted creature gets +2/+2 and can't be blocked unless it's attacking its owner or a permanent its owner controls":
		return _static({"scope": "ENCHANTED", "power": 2, "toughness": 2}) \
			+ _static({"scope": "ENCHANTED", "keywords": ["Unblockable"], "condition": {"host_is": {"attacks": "NOT_OWNER"}}})
	if low == "whenever you lose life, for each 1 life you lost, exile a permanent you control or a card from your hand or graveyard":
		return _with(def, "Whenever you lose life, draw a card.", [_fx_row("GIVE_UP", {"n": {"expr": "EVENT_AMOUNT"}})])
	if low == "whenever you cast a spell, if it's at least one of the chosen colors, you gain 1 life for each of the chosen colors it is":
		return _trig({"on": "SPELL_CAST", "filter": {"controller": "SOURCE_CONTROLLER", "query": {"chosen_hues": true}}}, [_fx_row("GAIN_LIFE", {"n": {"expr": "HUES_IT_IS"}})])
	if low == "{t}: add one mana of either of the circled colors":
		return _with(def, "{T}: Add {C}.", [_fx_row("ADD_MANA", {"mana": "{OWN_CIRCLED}"})])
	var m := _m("^~'s power and toughness are each equal to (.+)$", low)
	if m != null:
		var size: Variant = count(null, m.get_string(1))
		return _static({"scope": "SELF", "cda_pt": {"p": size, "t": size}}) if size is Dictionary else []
	if low == "creatures with flying can't attack or block, and their activated abilities with {t} in their costs can't be activated":
		return _plain(def, "Creatures with flying can't attack or block.") + _static({"scope": "NONE", "cant_activate": {"type": "creature", "keyword": "Flying"}, "mana_too": true, "tap_only": true})
	if low == "whenever a permanent entering causes a triggered ability to trigger, counter that ability unless its controller pays {2}":
		return _trig({"on": "EV_ENTER_TRIGGER"}, [_fx_row("PAY_OPTIONAL", {"cost": "{2}", "link": "paid_1", "who": "TRIGGER_PLAYER"}), _fx_row("COUNTER_SPELL", {"if_not_link": "paid_1", "trigger_spell": true})])
	if low == "whenever you copy a spell, up to one target opponent may also copy that spell. they may choose new targets for that copy":
		return _trig({"on": "EV_COPIED", "who": "YOU"}, [_fx_row("COPY_ENTRY", {"of": "TRIGGER", "by": "TARGET_PLAYER_0", "may": true})],
			[{"id": 0, "kind": "PLAYER", "count": 1, "optional": true, "query": {"opponent": true}}])
	if low == "when a legendary creature you control attacks and isn't blocked, if ~ is exiled, put it onto the battlefield attacking":
		return _trig({"on": "NOT_BLOCKED", "scope": "ANY", "zone": "EXILE", "filter": {"type": "creature", "legendary": true, "controller": "SOURCE_CONTROLLER"}}, [_fx_row("STRIKE_IN")])
	if low == "when you cast ~ from anywhere other than exile, exile it with three time counters on it. it gains suspend. then investigate":
		var late := _with(def, "When you cast ~, investigate.", [_fx_row("HOLD_BACK", {"n": 3}), _fx_row("CREATE_TOKEN", {"count": 1, "token": "clue", "tells": "investigate"})])
		if late.is_empty():
			return []
		(late[0]["trigger"] as Dictionary)["condition"] = {"not": {"cast_zone": "EXILE"}}
		return late
	m = _m("^when ~ deals damage to player (\\d+), sacrifice ~\\. you lose (\\d+) life$", low)
	if m != null:
		return _trig({"on": "SOURCE_DAMAGE", "from": {"self": true}, "to": {"pid": int(m.get_string(1))}}, [_fx_row("SACRIFICE", {"self": true}), _fx_row("LOSE_LIFE", {"n": int(m.get_string(2)), "who": "CONTROLLER"})])
	m = _m("^sacrifice ~: creature cards in your graveyard gain \"you may cast ~ from your graveyard\\.?\" until end of turn$", low)
	if m != null:
		return _with(def, "Sacrifice ~: Draw a card.", [_fx_row("PERMIT", {"cards": "YARD:CONTROLLER", "filter": {"type": "creature"}, "cast_only": true, "until": "TURN"})])
	m = _m("^((?:\\{[^}]+\\}, )*\\{t\\}): each player adds ((?:\\{\\w\\})+)$", low)
	if m != null:
		return _with(def, "%s: Add {C}." % m.get_string(1).to_upper(), [_fx_row("ADD_MANA", {"mana": m.get_string(2).to_upper(), "who": "EACH_PLAYER"})])
	return []


## Lines only one card has.
static func _named_ones(def: CardDefinition, low: String) -> Array:
	match low:
		"when you control no permanents with phylactery counters on them, sacrifice ~":
			return _trig({"on": "STATE_COND", "state": {"not": {"controls": {"permanent": true, "has_counter": "phylactery", "controller": "SOURCE_CONTROLLER"}, "min": 1}}}, [_fx_row("SACRIFICE", {"self": true})])
		"at the beginning of your upkeep, you may choose a number between 0 and 7":
			return _with(def, "At the beginning of your upkeep, draw a card.", [_fx_row("CHOOSE_AS", {"what": "NUMBER", "min": 0, "max": 7, "optional": true})])
		"at the beginning of your upkeep, draw a card if your life total is greater than or equal to the last noted life total for ~. then note your life total":
			return _with(def, "At the beginning of your upkeep, draw a card.", [_fx_row("DRAW", {"n": 1, "if_cond": {"done": {"expr": "MINUS", "of": [{"expr": "LIFE", "add": 1}, {"expr": "PUT_IN", "key": "life_in"}]}, "min": 1}}),
				_fx_row("NOTE_LIFE")])
		"when ~ enters, untap enchanted creature. it gains hexproof until end of turn. if it's suspected, it's no longer suspected":
			var cleared := _plain(def, "When ~ enters, untap enchanted creature. It gains hexproof until end of turn.")
			if not cleared.is_empty():
				(cleared[0]["effects"] as Array).append(_fx_row("SUSPECT", {"attached": true, "off": true}))
			return cleared
		"whenever a nontoken creature leaves the battlefield, exile all tokens with the same name as that creature":
			return _exiling(def, "Whenever a nontoken creature leaves the battlefield, exile all tokens.", {"same_name_as": "EVENT"})
		"when ~ leaves the battlefield, exile all tokens created with ~":
			return _exiling(def, "When ~ leaves the battlefield, exile all tokens.", {"made_by_self": true})
		"when ~ leaves the battlefield, exile the creature put onto the battlefield with ~":
			return _exiling(def, "When ~ leaves the battlefield, exile all creatures.", {"put_by_self": true})
		"when the creature put onto the battlefield with ~ dies, exile it and return ~ to its owner's hand":
			var fell := _plain(def, "Whenever another creature dies, exile it and return ~ to its owner's hand.")
			if not fell.is_empty():
				((fell[0]["trigger"] as Dictionary).get_or_add("filter", {}) as Dictionary)["put_by_self"] = true
			return fell
		"whenever a creature becomes blocked by a creature with lesser power, destroy the blocking creature":
			return _trig({"on": "BLOCKS", "scope": "ANY", "filter": {"type": "creature"}, "one_by_one": true, "only_when": {"beats": "ATTACKER"}}, [_fx_row("DESTROY", {"trigger_object": true})])
		"whenever a creature blocks a creature with lesser power, destroy the attacking creature":
			return _trig({"on": "BLOCKS", "scope": "ANY", "filter": {"type": "creature"}, "one_by_one": true, "about": "PARTNER", "only_when": {"beats": "BLOCKER"}}, [_fx_row("DESTROY", {"trigger_object": true})])
		"whenever an opponent who controls an artifact named ~ draws a card during their turn, you draw a card":
			return _ringed(def, "Whenever an opponent draws a card, you draw a card.")
		"whenever an opponent who controls an artifact named ~ gains life during their turn, you gain that much life":
			return _ringed(def, "Whenever an opponent gains life, you gain that much life.")
		"whenever you untap one or more permanents during your untap step, put that many time counters on ~":
			return _trig({"on": "EV_UNTAP_STEP", "who": "YOU"}, [_fx_row("PUT_COUNTER", {"self": true, "name": "time", "n": {"expr": "EVENT_AMOUNT"}})])
		"when there are 1,000 or more time counters on ~, sacrifice it and each opponent loses 1,000 life":
			return _trig({"on": "STATE_COND", "state": {"self_counters": {"name": "time", "min": 1000}}}, [_fx_row("SACRIFICE", {"self": true}), _fx_row("LOSE_LIFE", {"n": 1000, "who": "EACH_OPPONENT"})])
		"when ~ dies, exile it with three time counters on it and it gains suspend":
			return _with(def, "When ~ dies, draw a card.", [_fx_row("LIE_LOW", {"n": 3})])
		"whenever a land you control enters, you may get two rad counters":
			return _with(def, "Whenever a land you control enters, draw a card.", [_fx_row("MAY", {"link": "may_1", "prompt": "Get two rad counters?", "bot_declines": true}), _fx_row("RAD", {"n": 2, "who": "CONTROLLER", "if_link": "may_1"})])
		"{t}: put target land card in a graveyard that was milled this turn onto the battlefield tapped under your control":
			var mud := _plain(def, "{T}: Put target land card from a graveyard onto the battlefield tapped under your control.")
			if not mud.is_empty():
				(mud[0]["targets"][0]["query"] as Dictionary)["put_there"] = "MILLED"
			return mud
		"{1}{w}: choose another target creature. its controller may exile it with an aegis counter on it":
			return _with(def, "{1}{W}: Tap another target creature.", [_fx_row("AS_PLAYERS", {"who": "CONTROLLER_OF_TARGET_0", "link": "seat_1", "may": true, "bot": false, "prompt": "Exile it with an aegis counter on it?",
				"do": [_fx_row("OUT_MARKED", {"target": 0, "name": "aegis", "as_seat": true})]})])
		"{2}{w}, {t}: return all exiled cards with aegis counters on them to the battlefield under their owners' control":
			return _with(def, "{2}{W}, {T}: Draw a card.", [_fx_row("EXILED_REST", {"cards": "ANY_WITH:aegis", "to": "BATTLEFIELD", "own": true})])
		"{t}: for each color among the exiled cards used to craft ~, add one mana of that color":
			return _with(def, "{T}: Add {C}.", [_fx_row("ADD_MANA", {"mana": "{OWN_EXILED EACH}"})])
		"{t}: the next spell you cast this turn of the chosen type can be cast without paying its mana cost":
			return _with(def, "{T}: Draw a card.", [_fx_row("FREE_KIND")])
		"~ has echo {x}, where x is your life total":
			var owed := OracleIr._read_clean(def, "Echo {3}")
			for one in owed:
				for fx in one["effects"]:
					if str(fx["kind"]) == "ECHO":
						fx["params"] = {"cost": "", "my_life": true}
						return owed
		"when ~ enters, it deals an amount of damage of your choice to you and target creature. the damage can't be prevented":
			return _with(def, "When ~ enters, it deals 1 damage to target creature.", [_fx_row("HURT_BOTH", {"target": 0})])
		"{0}: the next 1 damage that would be dealt to ~ this turn is dealt to its owner instead. only ~'s owner may activate this ability":
			var mine := _with(def, "{0}: Draw a card.", [_fx_row("SHIELD", {"from": {}, "to": {"object": {"self": true}}, "n": 1, "move": {"owner": true}})])
			if not mine.is_empty():
				(mine[0]["restrictions"] as Array).append_array(["ANY_PLAYER", {"owner_seat": true}])
			return mine
		"when ~ dies, its owner loses half their life, rounded up":
			return _with(def, "When ~ dies, draw a card.", [_fx_row("LOSE_LIFE", {"n": {"expr": "HALF_LIFE_UP"}, "who": "SOURCE_OWNER"})])
		"cumulative upkeep—gain control of a land you don't control":
			var tolls := _plain(def, "Cumulative upkeep {1}")
			if not tolls.is_empty():
				tolls[0]["effects"] = [_fx_row("CUMULATIVE_UPKEEP", {"grab": {"type": "land"}})]
			return tolls
		"when ~ leaves the battlefield, each player gains control of each land they own that you control":
			return _with(def, "When ~ leaves the battlefield, draw a card.", [_fx_row("GAIN_CONTROL", {"each": {"type": "land", "controller": "SOURCE_CONTROLLER"}, "who": "OWNER", "duration": ""})])
		"when ~ enters, secretly choose an opponent":
			return _with(def, "When ~ enters, draw a card.", [_fx_row("PICK_PLAYER", {"slot": 0, "opponent": true, "keep": true})]).map(func(a: Dictionary) -> Dictionary:
				a["targets"] = [{"id": 0, "kind": "PLAYER", "count": 1, "query": {}, "chosen": true, "optional": true}]
				return a)
		"reveal the player you chose: exile target creature that's attacking you if it's controlled by the chosen player":
			var seen := _plain(def, "{0}: Exile target creature that's attacking you.")
			if not seen.is_empty():
				(seen[0]["effects"][0]["params"] as Dictionary)["if_target_matches"] = {"target": 0, "query": {"controller": "CHOSEN_PLAYER"}}
			return seen
		"reveal the player you chose: you and target permanent you control each gain protection from the chosen player until end of turn":
			return _with(def, "{0}: Tap target permanent you control.", [_fx_row("WARD_OFF", {"target": 0})])
		"whenever equipped creature attacks, until the end of defending player's next turn, that player gets two rad counters whenever they cast a spell":
			return _with(def, "Whenever equipped creature attacks, defending player gets two rad counters.", [_fx_row("FALLOUT")])
		"{t}: add one mana of any color. if you control a god, a demigod, or a legendary enchantment, you gain 1 life":
			var altar := _plain(def, "{T}: Add one mana of any color. If you control a Demigod, you gain 1 life.")
			if not altar.is_empty():
				(altar[0]["effects"][-1]["params"] as Dictionary)["if_cond"] = {"controls": {"controller": "SOURCE_CONTROLLER", "any": [{"subtype": "God"}, {"subtype": "Demigod"}, {"type": "enchantment", "legendary": true}]}, "min": 1}
			return altar
		"{t}, exile ~ and artifacts you control named eye of vecna and hand of vecna: create vecna, a legendary 8/8 black zombie god creature token with indestructible and all triggered abilities of the exiled cards":
			var vecna := _plain(def, "{T}, Exile ~: Create Vecna, a legendary 8/8 black Zombie God creature token with indestructible.")
			if vecna.is_empty():
				return []
			for part in ["Eye of Vecna", "Hand of Vecna"]:
				(vecna[0]["costs"] as Array).append({"kind": "PART", "mana": "", "part": {"kind": "exile", "n": 1, "query": {"type": "artifact", "name": part}, "text": "exile an artifact you control named %s" % part}})
			vecna[0]["effects"] = [_fx_row("HEIR", {"spec": vecna[0]["effects"][0]["params"]["spec"]})]
			return vecna
		"~ has annihilator x, where x is the number of +1/+1 counters on it":
			var eats := _plain(def, "Annihilator 2")
			if not eats.is_empty():
				(eats[0]["effects"][0]["params"] as Dictionary)["n"] = {"expr": "SELF_COUNTERS", "name": "+1/+1"}
			return eats
	return []


## `text` ("..., exile all tokens.") with the words of `more` added to what it exiles.
static func _exiling(def: CardDefinition, text: String, more: Dictionary) -> Array:
	var got := _plain(def, text)
	if got.is_empty():
		return []
	for fx in got[0]["effects"]:
		for word in ["query", "each"]:
			if (fx["params"] as Dictionary).get(word) is Dictionary:
				(fx["params"][word] as Dictionary).merge(more, true)
				return got
	return []


static func _ringed(def: CardDefinition, text: String) -> Array:
	var got := _plain(def, text)
	if not got.is_empty():
		(got[0]["trigger"] as Dictionary)["only_when"] = {"ringed": def.name}
	return got


## What a sentence of an instant or sorcery says about the card itself (OracleIr.spell_rule); {} when it's something it does.
static func spell_rule(s: String) -> Dictionary:
	var low := s.to_lower().trim_suffix(".")
	if low.begins_with("~ costs ") and SAID.has(low):
		return _static((SAID[low] as Dictionary).duplicate(true))[0]
	var span := _m("^as an additional cost to cast ~, choose a number between 0 and (\\d+)$", low)
	if span != null:
		return _static({"scope": "NONE", "x_named": true, "x_most": int(span.get_string(1))})[0]
	if low == "x can't be greater than the greatest toughness among creatures you control":
		return _static({"scope": "NONE", "x_most": {"expr": "GREATEST_AMONG", "among": {"type": "creature", "controller": "SOURCE_CONTROLLER"}, "stat": "toughness"}})[0]
	if low == "cast ~ only if you were dealt damage this turn by a red instant or sorcery spell":
		return _static({"scope": "NONE", "cast_condition": {"burnt_by": {"color": "R"}}})[0]
	var aloft := _m("^as long as ~ is on the stack, each creature has \"([^\"]+)\"$", s.trim_suffix("."))
	if aloft != null and OracleIr.quote_reads(aloft.get_string(1)):
		return _static({"scope": "ALL", "query": {"type": "creature"}, "grant_text": aloft.get_string(1), "from_stack": true})[0]
	## (a sorcery revealed from the opening hand)
	var m := _m("^with ~ revealed from your opening hand, (.+) at the beginning of the first upkeep$", s.trim_suffix("."))
	if m != null:
		var got := OracleIr._read_clean(CardDefinition.new(), "You may reveal ~ from your opening hand. If you do, at the beginning of the first upkeep, %s." % m.get_string(1))
		return got[0] if got.size() == 1 and (got[0].get("static", {}) as Dictionary).has("opening") else {}
	return {}


static func sentence(_r: OracleIr, _s: String) -> bool:
	return false


static func condition(_r: OracleIr, t: String) -> Dictionary:
	if _m("^you (?:didn't|haven't) play(?:ed)? a card from exile this turn$", t) != null:
		return {"not": {"fact": {"what": "exile_played", "who": "YOU", "min": 1}}}
	if t == "~ started the turn untapped":
		return {"began_untapped": true}
	return {}


static func count(r: OracleIr, p: String) -> Variant:
	if _m("^(?:the )?life paid as (?:it|~) entered$", p) != null:
		return {"expr": "PUT_IN", "key": "life_in"}
	if _m("^(?:the )?(?:number of )?\\w+ sacrificed as (?:it|~) entered$", p) != null:
		return {"expr": "PUT_IN", "key": "eaten_in"}
	if _m("^rad counters? you have$", p) != null:
		return {"expr": "RAD", "who": "CONTROLLER"}
	if _m("^(?:the )?(?:number of )?colors among the exiled cards used to craft (?:it|~)$", p) != null:
		return {"expr": "COLORS_AMONG", "among": {"zone": "EXILE", "owners": "ALL", "exiled_with_self": true}}
	if _m("^creature its cost took$", p) != null:
		return {"expr": "COST", "stat": "n"}
	if p.ends_with(" as you cast ~") and r != null:
		var then: Variant = r._count_expr(p.trim_suffix(" as you cast ~"))
		return {"expr": "AT_CAST", "of": then} if then is Dictionary and not (then as Dictionary).is_empty() else null
	if _m("^times you chose a mode for that spell$", p) != null:
		return {"expr": "MODES_CHOSEN"}
	var m := _m("^(\\w+) cards in your graveyard that were put there from the battlefield this turn$", p)
	if m != null:
		var kind: Variant = OracleIr.new()._card_filter(m.get_string(1))
		if kind is Dictionary:
			return {"query": (kind as Dictionary).merged({"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER", "put_there": "BATTLEFIELD"})}
	return null
