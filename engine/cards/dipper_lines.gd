extends "res://engine/cards/kite_lines.gd"
## Whole lines of permanents nothing before KiteLines reads, and a few sentences that take names or quotes a row can't.
## No class_name: preload it (KiteWords.DipperLines).

const LAND_SORTS := ["Cave", "Desert", "Gate", "Lair", "Locus", "Mine", "Planet", "Power-Plant", "Sphere", "Tower", "Town", "Urza's"]
const NO_PHASING := "Can't phase out"


static func _static(spec: Dictionary) -> Array:
	return [OracleIr._st(spec)]


static func _trig(on: Dictionary, effects: Array, targets: Array = []) -> Array:
	return [{"kind": "TRIGGERED", "trigger": on, "costs": [], "targets": targets, "effects": effects, "restrictions": []}]


static func line(def: CardDefinition, t: String) -> Array:
	for reader in [_plain_rules, _kinds, _casting, _entering, _leaving, _uses_more]:
		var got: Array = reader.call(def, t)
		if not got.is_empty():
			return got
	return []


# --- Rules in as many words ----------------------------------------------------------------------------------------------------------------

const RULES := {
	"cards in graveyards lose all abilities": {"scope": "NONE", "yards_mute": true},
	"planeswalkers you control aren't put into their owners' graveyards for having 0 loyalty": {"scope": "NONE", "walkers_stay": true},
	"each player may play lands and cast spells from among cards they exiled with ~ this turn":
		{"scope": "NONE", "play_exiled_with": true, "this_turn": true, "exiled_by_you": true, "anyone": true},
	"you can't cast ~ if you've played a land this turn": {"scope": "NONE", "cast_condition": {"played_land": false}},
	"you can't play lands if ~ was cast this turn": {"scope": "NONE", "ban": {"who": "YOU", "land": {"filter": {}}},
		"condition": {"every": [{"was_cast": true}, {"self_is": {"entered_this_turn": true}}]}},
	"the first activated ability of an artifact you activate each turn costs {2} less to activate":
		{"scope": "NONE", "act_cost": {"who": "YOU", "less": true, "amount": 2, "of": {"type": "artifact"}, "first": "artifact_acts"}},
	"activated abilities of nontoken rebels cost an additional \"sacrifice a land\" to activate": {"scope": "NONE", "act_cost": {"of": {"subtype": "Rebel", "nontoken": true},
		"less": false, "amount": 0, "also": {"kind": "sacrifice", "n": 1, "query": {"type": "land"}, "text": "sacrifice a land"}}},
	"spend only colored mana on x. no more than one mana of each color may be spent this way": {"scope": "NONE", "x_only": "WUBRG", "x_apart": true},
	"enchanted permanent can't be beamed up": {"scope": "ENCHANTED", "keywords": ["Can't be beamed up"]},
	"if you would begin your draw step, you may skip that step instead. if you do, you gain 2 life": {"scope": "NONE", "fast": 2},
	"you can't spend mana to cast ~": {"scope": "NONE", "no_mana": true},
	"the monarch controls enchanted creature": {"scope": "NONE", "monarch_holds": true},
	"mana abilities of ~ cost an additional 1 life to activate": {"scope": "NONE", "mana_life": 1},
	"the first card you foretell each turn costs {0} to foretell": {"scope": "NONE", "foretell_first": 0},
	"black and/or red permanents and spells are colorless sources of damage": {"scope": "NONE", "pale_sources": ["B", "R"]},

	"the attacking player chooses how each creature blocks each combat": {"scope": "NONE", "attacker_sets_blocks": true},
	"while you're searching your library, you may cast ~ from your library": {"scope": "NONE", "cast_in_search": true},
	"enchanted creature is a copy of the chosen creature": {"scope": "NONE", "wears_chosen": true},
	"as long as ~ is on the stack, spells that target it cost {2} more to cast": {"scope": "NONE", "stack_toll": 2},
	"~ has all activated and triggered abilities of the last chosen card": {"scope": "SELF", "borrow": {"from": "CHOSEN_CARD", "triggered": true}},
	"if ~'s power is negative, he assigns combat damage as though his power were positive": {"scope": "NONE", "strikes_below_zero": true},
}


static func _plain_rules(def: CardDefinition, t: String) -> Array:
	var low := t.to_lower().trim_suffix(".")
	if _m("^if ~ is your commander, choose a color before the game begins\\. ~ is the chosen color$", low) != null:
		return _static({"scope": "NONE", "commander_hue": true})
	var d := _m("^if a source would deal damage to a player or battle, it deals that much damage plus (\\d+) instead$", low)
	if d != null:
		return _static({"scope": "NONE", "damage_mod": {"from": {}, "plus": int(d.get_string(1)), "to": {"player": "ANY", "object": {"type": "battle"}}}})
	if low == "if you would create one or more tokens, you may create that many clue tokens instead":
		return _static({"scope": "NONE", "token_swap": {"specs": [{"token": "clue", "called": "Clue"}]}})
	## "White legendary creatures you control have "bands with other legendary creatures.""
	d = _m("^(.+ you control) have \"(bands with other [^\"]+?)\\.?\"$", t.trim_suffix("."))
	if d != null and not RulesEngine.Bands.quality(d.get_string(2)).is_empty():
		var lent := OracleIr._read_clean(def, d.get_string(1) + " have flying.")
		if lent.size() == 1 and (lent[0].get("static", {}) as Dictionary).has("keywords"):
			(lent[0]["static"] as Dictionary)["keywords"] = [d.get_string(2).substr(0, 1).to_upper() + d.get_string(2).substr(1)]
			return lent
		return []
	## "Each other Samurai creature you control gets +1/+1 for each point of bushido it has."
	d = _m("^(.+ gets \\+1/\\+1 for each) point of ([a-z]+) it has$", low)
	if d != null:
		var bigger := OracleIr._read_clean(def, t.trim_suffix(".").left(d.get_string(1).length()) + " +1/+1 counter on it.")
		if bigger.size() == 1 and (bigger[0].get("static", {}) as Dictionary).get("x_power") is Dictionary:
			for side in ["x_power", "x_toughness"]:
				(bigger[0]["static"] as Dictionary)[side] = {"expr": "KEYWORD_N", "kw": d.get_string(2)}
			return bigger
		return []
	## "~ enters with a +1/+1 counter on it for each instant and sorcery card exiled with it." (what delve exiled, CR 607.2q)
	d = _m("^~ enters with a \\+1/\\+1 counter on it for each (.+?) cards? exiled with it$", low)
	if d != null:
		var kinds: Variant = OracleIr.new()._card_filter(d.get_string(1).replace(" and ", " or "))
		var with := OracleIr._read_clean(def, "~ enters with a +1/+1 counter on it for each creature you control.")
		if not (kinds is Dictionary) or with.size() != 1 or (with[0]["effects"] as Array).size() != 1:
			return []
		(with[0]["effects"][0]["params"] as Dictionary)["n"] = {"expr": "EXILED", "cards": "WITH", "stat": "count", "query": kinds}
		return with
	d = _m("^when ~ dies, destroy all ([a-z]+) tapped this turn to pay for its abilities$", low)
	if d != null and SubtypeDb.canonical(d.get_string(1)) != "":
		return [{"kind": "TRIGGERED", "trigger": {"on": "DIES"}, "costs": [], "targets": [], "restrictions": [],
			"effects": [_fx_row("DESTROY_ALL", {"query": {"subtype": SubtypeDb.canonical(d.get_string(1)), "tapped_for_self": true}})]}]
	d = _m("^each legendary spell you cast that's one or more colors has (.+)$", low)
	if d != null:
		var slings := OracleIr._read_clean(def, "Each legendary spell you cast has %s." % d.get_string(1))
		if slings.size() != 1 or not (slings[0].get("static", {}) as Dictionary).has("lend_kw"):
			return []
		((slings[0]["static"]["lend_kw"]["spell"] as Dictionary)["filter"] as Dictionary)["any"] = Array(["W", "U", "B", "R", "G"]).map(func(h: String) -> Dictionary: return {"color": h})
		return slings
	## "As long as you've discarded a card this turn, you may pay {B/R} to cast ~."
	d = _m("^as long as ([^,]+), you may pay ((?:\\{[^}]+\\})+) to cast ~$", low)
	if d != null:
		var when := OracleIr.new()._condition(d.get_string(1).replace("you've ", "you "))
		var price: Array = KeywordRules.CastCosts.read_paid("pay " + d.get_string(2))
		if when.is_empty() or not OracleIr.words_known(when) or price.is_empty():
			return []
		return _static({"scope": "NONE", "cast_me": {"from": ["HAND"], "condition": when, "parts": price, "text": "pay " + d.get_string(2).to_upper(), "instead": true}})
	if low == "devour x, where x is the number of creatures devoured this way":
		return [OracleIr.new()._kw("ENTERS_BATTLEFIELD", {}, [{"kind": "AS_ENTERS", "params": {"what": "devour", "n": 1, "each": true}}])]
	if RULES.has(low):
		return _static((RULES[low] as Dictionary).duplicate(true))
	var m := _m("^permanents you control can't be the targets of (.+?)\\.?$", t)
	if m != null and not OracleIr.CombatWords.parse("Can't be the target of " + m.get_string(1)).is_empty():
		return _static({"scope": "ALL", "query": {"controller": "SOURCE_CONTROLLER"}, "keywords": ["Can't be the target of " + m.get_string(1)]})
	return []


# --- What things are -----------------------------------------------------------------------------------------------------------------------

static func _kinds(def: CardDefinition, t: String) -> Array:
	if _m("^~ is every nonbasic land type\\.?$", t) != null:
		return _static({"scope": "SELF", "add_subtypes": LAND_SORTS.duplicate(), "land_sorts": true})
	if _m("^lands you control and land cards in your library are basic\\.?$", t) != null:
		return [OracleIr._st({"scope": "ALL", "query": {"type": "land", "controller": "SOURCE_CONTROLLER"}, "super_add": ["Basic"]}), OracleIr._st({"scope": "NONE", "basic_library": true})]
	## "Each other planeswalker you control has the loyalty abilities of ~."
	if _m("^each other planeswalker you control has the loyalty abilities of ~\\.?$", t) != null:
		var own: Array = []
		for raw in OracleIr.normalize(def).split("\n"):
			if _m("^(?:[+−–-]?(?:\\d+|X)): ", str(raw)) != null:
				own.append(str(raw))
		return _static({"scope": "ALL", "query": {"type": "planeswalker", "controller": "SOURCE_CONTROLLER", "other": true}, "grant_text": "\n".join(PackedStringArray(own))}) if not own.is_empty() else []
	## "Each creature without mana value of the chosen quality enters tapped."
	var m := _m("^each (creature with(?:out)? mana value of the chosen quality) enters tapped\\.?$", t)
	if m != null:
		var one := OracleIr.new()
		var q := one._event_subject(m.get_string(1).to_lower(), false)
		return _static({"scope": "NONE", "group_enters": {"query": q, "tapped": true}}) if not q.is_empty() and OracleIr.words_known(q) else []
	## "Other nontoken artifact creatures and Vehicles you control have modular 1."
	m = _m("^(other nontoken artifact creatures and Vehicles you control) have modular (\\d+)\\.?$", t)
	if m != null:
		var kin := {"controller": "SOURCE_CONTROLLER", "other": true, "nontoken": true, "any": [{"type": "creature", "and_types": ["artifact"]}, {"subtype": "Vehicle"}]}
		return [OracleIr._st({"scope": "NONE", "enters_extra": {"query": kin, "name": "+1/+1", "n": int(m.get_string(2))}}),
			OracleIr._st({"scope": "ALL", "query": kin.duplicate(true), "grant_text": "When ~ dies, you may put its +1/+1 counters on target artifact creature."})]
	## "During your end step, Warrior tokens you control have ..."
	m = _m("^during your end step, ([^\\n]+)$", t)
	if m != null:
		var tree := _plain(def, "During your turn, " + m.get_string(1))
		if not tree.is_empty() and (tree[0].get("static", {}) as Dictionary).get("condition", {}) == {"my_turn": true}:
			tree[0]["static"]["condition"] = {"my_turn": true, "step_min": int(EngineEnums.Step.END), "step_max": int(EngineEnums.Step.END)}
			return tree
	return []


# --- Casting and discarding ------------------------------------------------------------------------------------------------------------------

static func _casting(_def: CardDefinition, t: String) -> Array:
	if _m("^you may discard ~ any time you could cast an instant\\.?$", t) != null:
		return [{"kind": "ACTIVATED", "costs": [{"kind": "PART", "part": {"kind": "discard", "self": true}}], "targets": [], "effects": [_fx_row("NOTHING")],
			"restrictions": ["FROM_HAND", "NO_STACK"]}]
	if _m("^as an additional cost to cast ~, choose a creature type\\.?$", t) != null:
		return _trig({"on": "CAST_SELF", "at_once": true}, [_fx_row("CHOOSE_TYPE")])
	return []


# --- As it enters or changes -----------------------------------------------------------------------------------------------------------------

static func _entering(def: CardDefinition, t: String) -> Array:
	if _m("^as ~ enters, you may exchange \\w+ text box and another creature's\\.?$", t) != null:
		return [_as_enters([_fx_row("SWAP_TEXT")])]
	if _m("^as ~ is turned face up, you may attach it to a creature\\.?$", t) != null:
		return _trig({"on": "AS_TURNED_UP"}, [_fx_row("DRESS")])
	if _m("^as ~ transforms into ~, attach it to a player\\.?$", t) != null:
		return _trig({"on": "TRANSFORMED", "at_once": true}, [_fx_row("ONTO_PLAYER")])
	var m := _m("^as ~ enters after it escaped, (put your choice of .+? on it)\\.?$", t)
	if m != null:
		var tree := _plain(def, "When ~ enters, " + m.get_string(1) + ".")
		var put := _fx(tree, "PUT_COUNTER")
		if put.has("any_of"):
			return [_as_enters([_fx_row("PUT_COUNTER", {"self": true, "n": 1, "any_of": put["any_of"], "if_cond": {"paid_mode": "escape"}})])]
	## "~ enters with a -1/-1 counter on it for each creature the chosen player controls."
	m = _m("^~ enters with an? (\\S+) counter on it for each creature the chosen player controls\\.?$", t)
	if m != null:
		return [_as_enters([_fx_row("PUT_COUNTER", {"self": true, "name": m.get_string(1), "n": {"query": {"type": "creature", "controller": "CHOSEN"}}})])]
	return []


static func _leaving(def: CardDefinition, t: String) -> Array:
	## "When ~ leaves the battlefield, exile the token." / "When the token leaves the battlefield, sacrifice ~." (the one it made, CR 607.2)
	if _m("^when ~ leaves the battlefield, exile the token\\.?$", t) != null:
		return _with(def, "When ~ leaves the battlefield, draw a card.", [_fx_row("EXILE_ALL", {"query": {"token": true, "made_by_self": true}})])
	var tie := _m("^when (the token|the creature put onto the battlefield with ~) leaves the battlefield, (sacrifice|transform) ~\\.?$", t)
	if tie != null:
		var tied := _plain(def, "Whenever a creature leaves the battlefield, %s ~." % tie.get_string(2).to_lower())
		if tied.size() != 1 or str((tied[0]["trigger"] as Dictionary).get("on", "")) != "LEAVES":
			return []
		(tied[0]["trigger"] as Dictionary)["filter"] = {"made_by_self": true} if tie.get_string(1).to_lower() == "the token" else {"put_by_self": true}
		return tied
	## "When ~ leaves the battlefield, you gain life equal to the life you lost when it entered."
	if _m("^when ~ leaves the battlefield, you gain life equal to the life you lost when it entered\\.?$", t) != null:
		return _with(def, "When ~ leaves the battlefield, you gain 1 life.", [_fx_row("GAIN_LIFE", {"n": {"expr": "LIFE_THEN"}})])
	## "Whenever a noncreature artifact is sacrificed or destroyed, ..."
	tie = _m("^(whenever an? [^,]+?) is sacrificed or destroyed, (.+)$", t)
	if tie != null:
		var lost := _plain(def, "%s leaves the battlefield, %s" % [tie.get_string(1), tie.get_string(2)])
		if lost.size() == 1 and str((lost[0]["trigger"] as Dictionary).get("on", "")) == "LEAVES":
			(lost[0]["trigger"] as Dictionary)["only_when"] = {"wrecked": true}
			return lost
		return []
	## "Whenever a creature you control but don't own dies, its owner loses 2 life and you gain 2 life."
	tie = _m("^(whenever a creature you control) but don't own dies, its owner (loses \\d+ life)(.*)$", t)
	if tie != null:
		var lent := _plain(def, "%s dies, each opponent %s%s" % [tie.get_string(1), tie.get_string(2), tie.get_string(3)])
		if lent.size() != 1 or not _fx(lent, "LOSE_LIFE").has("who"):
			return []
		_fx(lent, "LOSE_LIFE")["who"] = "EVENT_OWNER"
		((lent[0]["trigger"] as Dictionary).get_or_add("filter", {}) as Dictionary)["own"] = false
		return lent
	## "When ~ leaves the battlefield, sacrifice the chosen creature."
	if _m("^when ~ leaves the battlefield, sacrifice the chosen creature\\.?$", t) != null:
		var gone := _plain(def, "When ~ leaves the battlefield, draw a card.")
		if not gone.is_empty():
			gone[0]["targets"] = [{"id": 0, "kind": "PERMANENT", "later": true, "optional": true, "query": {"type": "creature"}}]
			gone[0]["effects"] = [_fx_row("PICK_OBJECT", {"slot": 0, "event": "CHOSEN"}),
				_fx_row("SACRIFICE", {"target": 0, "if_target_matches": {"target": 0, "query": {"controller": "SOURCE_CONTROLLER"}}})]
		return gone
	if _m("^when ~ is put into your hand from your graveyard, you gain \\d+ life\\.?$", t) != null:
		return _with_trigger(_plain(def, "When ~ enters, " + _m("(you gain \\d+ life)", t).get_string(1) + "."), {"on": "GRAVEYARD_TO_HAND", "zone": "HAND"})
	## "When you remove the last intervention counter from ~, the game is a draw."
	var m := _m("^when you remove the last (\\w+) counter from ~, the game is a draw\\.?$", t)
	if m != null:
		return _trig({"on": "COUNTERS_GONE", "counter": m.get_string(1).to_lower(), "last": true, "by_me": true}, [_fx_row("DRAW_GAME")])
	return []


static func _with_trigger(tree: Array, on: Dictionary) -> Array:
	if not tree.is_empty():
		tree[0]["trigger"] = on
	return tree


# --- What it can be used for -------------------------------------------------------------------------------------------------------------------

static func _uses_more(def: CardDefinition, t: String) -> Array:
	## "{T}: A player of your choice adds {C}.", "{T}: Choose a player. That player adds one mana of any color they choose."
	if _m("^\\{T\\}: a player of your choice adds \\{C\\}\\.?$", t) != null:
		return _with(def, "{T}: Add {C}.", [_fx_row("ADD_MANA", {"mana": "{C}", "who": "MANA_SEAT"})])
	if _m("^\\{T\\}: choose a player\\. that player adds one mana of any color they choose\\.?$", t) != null:
		return _with(def, "{T}: Add one mana of any color.", [_fx_row("ADD_MANA", {"mana": "{W|U|B|R|G}", "who": "MANA_SEAT"})])
	## "{3}, {T}: Draw two cards. Spend only mana of the chosen color to activate this ability."
	## "{B}: Return all cards exiled with ~ to their owner's hand and you lose that much life."
	var back := _m("^(\\{\\w\\}): return all cards exiled with ~ to their owner's hand and you lose that much life\\.?$", t)
	if back != null:
		return _with(def, back.get_string(1) + ": Draw a card.", [_fx_row("LOSE_LIFE", {"n": {"expr": "EXILED", "cards": "WITH", "stat": "count"}}), _fx_row("EXILED_REST", {"cards": "WITH", "to": "HAND"})])
	## "{T}: If target Plains is tapped for mana, it produces colorless mana instead of white mana."
	if _m("^\\{T\\}: if target Plains is tapped for mana, it produces colorless mana instead of white mana\\.?$", t) != null:
		return _with(def, "{T}: Tap target Plains.", [_fx_row("PALE", {"target": 0})])
	## "Whenever damage that would be dealt to you is prevented, ..." (that much of it)
	var told := _m("^whenever damage that would be dealt to you is prevented, (.+)$", t)
	if told != null:
		return _with_trigger(_plain(def, "Whenever you gain life, " + told.get_string(1)), {"on": "EV_SPARED", "who": "YOU"})
	told = _m("^whenever ~ becomes tapped to pay a teamwork cost, (.+)$", t)
	if told != null:
		return _with_trigger(_plain(def, "Whenever ~ becomes tapped, " + told.get_string(1).replace(" on her", " on ~").replace(" on him", " on ~").replace(" on it", " on ~")), {"on": "EV_TEAMED", "scope": "SELF"})
	## "Whenever ~ and another creature attack different players, ~ can't be blocked this combat."
	if _m("^whenever ~ and another creature attack different players, ~ can't be blocked this combat\\.?$", t) != null:
		var slips := _plain(def, "Whenever ~ attacks, ~ can't be blocked this turn.")
		if _fx(slips, "PUMP").is_empty():
			return []
		_fx(slips, "PUMP")["duration"] = "END_OF_COMBAT"
		(slips[0]["trigger"] as Dictionary)["only_when"] = {"apart_attack": true}
		return slips
	var hue := _m("^([^:\\n]+: .+?)\\. Spend only (mana of the chosen color|white mana|blue mana|black mana|red mana|green mana) to activate this ability\\.?$", t)
	if hue != null:
		var paid := _plain(def, hue.get_string(1) + ".")
		if paid.size() != 1 or str(paid[0].get("kind", "")) != "ACTIVATED":
			return []
		(paid[0].get_or_add("restrictions", []) as Array).append({"only_hue": "$chosen" if hue.get_string(2).ends_with("color") else str(OracleIr.COLOR_LETTERS[hue.get_string(2).get_slice(" ", 0).to_lower()])})
		return paid

	## "At the beginning of your first main phase, add mana equal to enchanted permanent's mana cost."
	hue = _m("^(at the beginning of your first main phase), add mana equal to enchanted permanent's mana cost\\.?$", t)
	if hue != null:
		return _with(def, hue.get_string(1) + ", add {C}.", [_fx_row("HOST_MANA")])
	var m := _m("^(\\{X\\}, \\{T\\}: [^\\n]+?)\\. X is the number of cards in an opponent's hand\\.?$", t)
	if m != null:
		var tree := _plain(def, m.get_string(1) + ".")
		if not tree.is_empty():
			(tree[0].get_or_add("restrictions", []) as Array).append({"x_is": {"expr": "OF_SEAT", "who": "OPPONENT", "n": {"query": {"zone": "HAND"}}}})
		return tree
	## "{U}: Until end of turn, target artifact creature becomes blue and isn't an artifact."
	m = _m("^(\\{U\\}): until end of turn, target artifact creature becomes (white|blue|black|red|green) and isn't an artifact\\.?$", t)
	if m != null:
		return _with(def, m.get_string(1) + ": Target artifact creature gets +1/+1 until end of turn.", [_fx_row("PUMP", {"power": 0, "toughness": 0, "keywords": [], "target": 0,
			"duration": "END_OF_TURN", "set_colors": [str(OracleIr.COLOR_LETTERS[m.get_string(2).to_lower()])], "change": {"card_remove": ["Artifact"]}})])
	## "Exile a face-down permanent you control face up: You may play that card this turn."
	if _m("^exile a face-down permanent you control face up: you may play that card this turn\\.?$", t) != null:
		return [{"kind": "ACTIVATED", "costs": [{"kind": "PART", "part": {"kind": "exile", "n": 1, "query": {"face_down": true}}}], "targets": [], "restrictions": [],
			"effects": [_fx_row("PERMIT", {"cards": "PAID", "until": "TURN"})]}]
	## "Sacrifice a land: Add one mana of any type the sacrificed land could produce."
	if _m("^sacrifice a land: add one mana of any type the sacrificed land could produce\\.?$", t) != null:
		return _with(def, "Sacrifice a land: Add {C}.", [_fx_row("ADD_MANA", {"mana": "{PAID_LAND}"})])
	## "Whenever you discard a nonland card, you may cast it from your graveyard."
	m = _m("^(whenever you discard a nonland card), you may cast it from your graveyard\\.?$", t)
	if m != null:
		return _with(def, m.get_string(1) + ", draw a card.", [_fx_row("CAST_EXILED", {"cards": "EVENT", "n": 1, "pay": true})])
	## "Whenever one or more Treefolk you control attack, add twice that much {G}."
	m = _m("^(whenever one or more [^,]+ you control attack), add twice that much (\\{\\w\\})\\.?(.*)$", t)
	if m != null:
		var hosts := _plain(def, m.get_string(1) + ", add " + m.get_string(2) + "." + m.get_string(3))
		if not _fx(hosts, "ADD_MANA").is_empty():
			_fx(hosts, "ADD_MANA")["times"] = {"expr": "EVENT_AMOUNT", "mult": 2}
			return hosts
	return []


# --- Sentences -------------------------------------------------------------------------------------------------------------------------------

static func sentence(r: OracleIr, s: String) -> bool:
	if _m("^reverse the game's turn order$", s) != null:
		return _add(r, "REVERSE", {})
	var strip := _m("^remove up to (\\w+) counters from target artifact, creature, planeswalker, or opponent$", s)
	if strip != null:
		return _add(r, "STRIP", {"n": OracleIr._num(strip.get_string(1)), "target": r._add_target("ANY_TARGET",
			{"opponent": true, "permanents": true, "perm_is": {"type_any": ["artifact", "creature", "planeswalker"]}})})
	## "Create a 1/1 green Saproling creature token that's blocking target creature attacking you."
	strip = _m("^(create an? .+ token) that's blocking target creature attacking you$", s)
	if strip != null:
		return _said(r, strip.get_string(1)) and _add(r, "BLOCKS_IN", {"target": r._add_target("PERMANENT", {"type": "creature", "attacking": true, "attacks": "YOU"})})
	## "Each of X target creatures you control connive. You may have any number of them phase out."
	if _m("^you may have any number of (?:them|it) phase out$", s) != null and _last(r, "CONNIVE").has("target"):
		return _add(r, "DO_SOME", {"act": "PHASE_OUT", "zone": "BATTLEFIELD", "query": {"aimed": true}, "any": true})
	## "Choose a creature card name, then goad all creatures with a name chosen for ~." (each chapter adds one)
	if _m("^(?:choose a creature card name, then )?goad all creatures with a name chosen for ~$", s) != null:
		if not r._effects.is_empty() and str(r._effects.back()["kind"]) in ["NAME_CARD", "CHOOSE_NAME"]:
			r._effects.pop_back()
		return _add(r, "NAME_GOAD", {})
	if _m("^counter target spell if it would destroy a land you control$", s) != null:
		return _add(r, "LAND_GUARD", {"target": r._add_target("SPELL_ON_STACK", {})})
	if _m("^until end of turn, you may look at face-down creatures you don't control any time$", s) != null:
		return _add(r, "WATCH", {"text": "You may look at face-down creatures you don't control any time."})
	## "Return all cards exiled with ~ to their owner's hand and you lose that much life." (counted before they go)

	## "Mill six cards, then put all instant and sorcery cards from among them into your hand."
	var dug := _m("^put all (.+?) cards from among them into your hand$", s)
	if dug != null and not r._effects.is_empty() and str(r._effects.back()["kind"]) == "MILL":
		var kept: Variant = r._card_filter(dug.get_string(1).replace(" and ", " or "))
		return kept is Dictionary and not (kept as Dictionary).is_empty() and _add(r, "TAKE_CARDS", {"filter": kept, "all": true, "to": "HAND"})
	if _m("^untap those lands$", s) != null and r._effects.any(func(e: Dictionary) -> bool: return str(e["kind"]) == "SHOWN_PUT" and str(e["params"].get("to", "")) == "BATTLEFIELD"):
		return _add(r, "UNTAP_EACH", {"query": {"landed": true}})
	## (Regicide: nobody chose a color, because the deck was built and not drafted, so no creature fits)
	if _m("^destroy target creature that's one or more of the colors chosen as you drafted cards named ~$", s) != null:
		return _add(r, "DESTROY", {"target": r._add_target("PERMANENT", {"type": "creature", "none": [{"type": "creature"}]})})
	## "You choose which creatures block this combat and how those creatures block."
	var b := _m("^you choose which creatures block this (turn|combat) and how those creatures block$", s)
	if b != null:
		return _add(r, "BLOCK_BOSS", {"combat": true} if b.get_string(1).to_lower() == "combat" else {})
	b = _m("^(creatures your opponents control block this turn if able),? and you choose how those creatures block$", s)
	if b != null:
		return _said(r, b.get_string(1)) and _add(r, "BLOCK_BOSS", {})
	## "If a source would deal damage to a player or battle this turn, it deals that much damage plus 2 instead." (Rankle and Torbran)
	b = _m("^(if a source would deal damage to a player or battle) this turn, (it deals that much damage plus \\d+ instead)$", s)
	if b != null:
		return _add(r, "WATCH", {"text": "%s, %s." % [OracleIr._cap(b.get_string(1).substr(0, 1)) + b.get_string(1).substr(1), b.get_string(2)]})
	b = _m("^you gain (\\d+) life plus an additional (\\d+) life for each additional (?:\\{[^}]+\\})+ you paid$", s)
	if b != null:
		return _add(r, "GAIN_LIFE", {"n": {"expr": "SUM", "of": [int(b.get_string(1)), {"expr": "COST", "mult": int(b.get_string(2))}]}})
	b = _m("^exile target creature if it has mana value (\\d+) or less or its controller has (\\w+) or more poison counters$", s)
	if b != null:
		var gone := r._add_target("PERMANENT", {"type": "creature"})
		return _add(r, "MOVE_ZONE", {"target": gone, "to": "EXILE", "if_target_matches": {"target": gone,
			"query": {"any": [{"mv_max": int(b.get_string(1))}, {"controller_poison_min": int(OracleIr._num(b.get_string(2)))}]}}})
	b = _m("^(target creature) loses banding until end of turn and doesn't band with others this turn$", s)
	if b != null:
		var alone := r._add_target("PERMANENT", {"type": "creature"})
		return _add(r, "PUMP", {"target": alone, "power": 0, "toughness": 0, "keywords": ["No bands with other"], "lose_keywords": ["Banding"], "duration": "END_OF_TURN"})
	if _m("^target creature doesn't band with others this turn$", s) != null:
		return _add(r, "PUMP", {"target": r._add_target("PERMANENT", {"type": "creature"}), "power": 0, "toughness": 0, "keywords": ["No bands with other"], "duration": "END_OF_TURN"})
	b = _m("^(?:attacking creatures|all creatures) banded with (?:~|it) gain (.+) until end of turn$", s)
	if b != null:
		var from_b := r._effects.size()
		if not _said(r, "Creatures you control gain %s until end of turn" % b.get_string(1)):
			return false
		var lift := _of_kind(r, ["PUMP"], from_b)
		if lift.is_empty() or not lift.has("each"):
			return false
		lift["each"] = {"banded": true}
		return true
	b = _m("^(create an? .+ creature token named ([^.]+?)) that bands with others of that name$", s)
	if b != null:
		var wolves := r._effects.size()
		if not _said(r, b.get_string(1)):
			return false
		var made := _of_kind(r, ["CREATE_TOKEN"], wolves)
		if made.is_empty() or not (made.get("spec") is Dictionary):
			return false
		made["spec"] = (made["spec"] as Dictionary).duplicate(true)
		made["spec"]["keywords"] = (made["spec"].get("keywords", []) as Array) + ["Bands with other creatures named " + b.get_string(2)]
		return true
	if _m("^you choose how those creatures block$", s) != null:
		return _add(r, "BLOCK_BOSS", {})
	b = _m("^(when(?:ever)? .+?) this combat, (.+)$", s)
	if b != null:
		return OracleIr.quote_reads("%s, %s." % [b.get_string(1), b.get_string(2)]) and _add(r, "WATCH", {"text": "%s, %s." % [b.get_string(1), b.get_string(2)], "until": "COMBAT"})
	if _m("^you choose which creatures attack this turn$", s) != null:
		return _add(r, "WHO_ATTACKS", {})
	## "Until your next upkeep, target permanent can't phase out."
	var m := _m("^until your next upkeep, (~|target permanent) can't phase out$", s)
	if m != null:
		var held := {"power": 0, "toughness": 0, "keywords": [NO_PHASING], "duration": {"until": "NEXT_UPKEEP"}}
		if m.get_string(1) == "~":
			held["self"] = true
		else:
			held["target"] = r._add_target("PERMANENT", {})
		return _add(r, "PUMP", held)
	## "airbend up to one other target creature or spell"
	m = _m("^airbend (up to one )?(other )?target creature or spell$", s)
	if m != null:
		var q := {"type": "creature"}
		if m.get_string(2) != "":
			q["other"] = true
		var slot := r._add_target("SPELL_OR_PERMANENT", {"query": q, "spells": {}})
		if m.get_string(1) != "":
			r._targets[slot]["optional"] = true
		return _add(r, "AIRBEND", {"target": slot})
	## "Put three +1/+1 counters on a Cave you control."
	m = _m("^put (\\w+) \\+1/\\+1 counters on an? (\\w+) you control$", s)
	if m != null and LAND_SORTS.has(m.get_string(2)):
		var from := r._effects.size()
		if not _said(r, "Put %s +1/+1 counters on a land you control" % m.get_string(1)):
			return false
		var pick := _of_kind(r, ["PICK_OBJECT"], from)
		if pick.is_empty():
			return false
		(pick["query"] as Dictionary)["subtype"] = m.get_string(2)
		return true
	## "Target player searches their library or graveyard for a card named Ezio, Blade of Vengeance, for their hand."
	m = _m("^target player searches their library or graveyard for a card named (.+), for their hand$", s)
	if m != null:
		var who := r._add_target("PLAYER", {})
		return _add(r, "AS_PLAYERS", {"who": "TARGET_%d" % who, "link": _next_link(r), "do": [_fx_row("SEARCH", {"zones": ["LIBRARY", "GRAVEYARD"],
			"picks": [{"n": 1, "filter": {"name": m.get_string(1)}}], "reveal": true, "to": "HAND", "as_seat": true})]})
	## (Huatli's second chapter: quotes within quotes)
	m = _m("^~ gains \"([^\"]+?) have '([^\"]+)'\"$", s)
	if m != null:
		var gift := "%s have \"%s\"" % [m.get_string(1), m.get_string(2)]
		return OracleIr.quote_reads(m.get_string(2)) and _add(r, "WHILE_HERE", {"texts": [gift]})
	return false


static func condition(_r: OracleIr, t: String) -> Dictionary:
	if _m("^(?:~|this spell) is the first spell you(?:'ve)? cast this game$", t) != null:
		return {"first_this_game": true}
	if _m("^all cards exiled with ~ share a card type$", t) != null:
		return {"exiled_share_type": true}
	return {}
