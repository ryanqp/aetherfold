extends "res://engine/cards/reading.gd"
## Whole lines of permanents KiteWords asks for, read as a plainer line first; what that one can't say is put into its rules.
## No class_name: preload it (KiteWords.KiteLines).


static func line(def: CardDefinition, t: String) -> Array:
	for reader in [_attacks, _enters, _starts, _casts, _uses, _always]:
		var got: Array = reader.call(def, t)
		if not got.is_empty():
			return got
	return []


## The params of the first effect of that kind in the first ability of `tree`, {} when there's none.
static func _fx(tree: Array, kind: String) -> Dictionary:
	for fx in (tree[0]["effects"] if not tree.is_empty() else []):
		if str(fx["kind"]) == kind:
			return fx["params"]
	return {}


static func _fx_row(kind: String, params: Dictionary = {}) -> Dictionary:
	return {"kind": kind, "params": params}


## The line read as a plainer one, with these effects instead of its own.
static func _with(def: CardDefinition, text: String, effects: Array) -> Array:
	var tree := _plain(def, text)
	if not tree.is_empty():
		tree[0]["effects"] = effects
	return tree


static func _later(step: String, effects: Array, text: String) -> Dictionary:
	return _fx_row("LATER", {"step": step, "whose": "ANY", "ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "effects": effects,
		"restrictions": [], "text": text}})


# --- Whenever it attacks or fights ------------------------------------------------------------------------------------------------------------

static func _attacks(def: CardDefinition, t: String) -> Array:
	## (Robber of the Rich)
	var m := _m("^(whenever ~ attacks, if defending player has more cards in hand than you), exile the top card of their library\\. during any turn you attacked with an? (\\w+), you may cast that card and you may spend mana as though it were mana of any color to cast that spell\\.?$", t)
	if m != null:
		return _with(def, m.get_string(1) + ", draw a card.", [_fx_row("EXILE_TOP", {"n": 1, "link": true, "who": "DEFENDER"}),
			_fx_row("PERMIT", {"cond": {"attacked_with": {"subtype": SubtypeDb.canonical(m.get_string(2))}}, "any": "COLOR", "cast_only": true, "until": "EXILED"})])
	## (Infinite Authority: only what this destroyed counts)
	m = _m("^(whenever enchanted creature blocks or becomes blocked by a creature with toughness \\d or less, destroy the other creature at end of combat)\\. (at the beginning of the next end step, if that creature was destroyed this way, put a \\+1/\\+1 counter on the first creature)\\.?$", t)
	if m != null:
		var foes := _plain(def, m.get_string(1) + ".")
		if not foes.is_empty():
			(foes[0]["effects"] as Array).append_array([_fx_row("VICTOR", {"now": true}), _later("END", [_fx_row("VICTOR")], _big(m.get_string(2)))])
		return foes
	## (Soundwave: the other face lets it convert)
	m = _m("^(whenever one or more creature tokens you control deal combat damage to a player, exile target instant or sorcery card) with mana value equal to the damage dealt from their graveyard\\. copy it\\. you may cast the copy without paying its mana cost\\. if you do, convert ~\\.?$", t)
	if m != null:
		var loud := _with(def, m.get_string(1) + " from that player's graveyard.", [_fx_row("GRAVE_CARD_MOVE", {"target": 0, "to": "EXILE"}), _fx_row("COPY_CARD"),
			_fx_row("CAST_EXILED", {"did_link": "did_1"}), _fx_row("TRANSFORM", {"self": true, "if_link": "did_1"})])
		if not loud.is_empty():
			(loud[0]["targets"][0]["query"] as Dictionary)["limits"] = {"mv": {"expr": "EVENT_AMOUNT"}}
		return loud
	return []


# --- When it enters, or as it does --------------------------------------------------------------------------------------------------------------

static func _enters(def: CardDefinition, t: String) -> Array:
	## (Kitesail Larcenist)
	var m := _m("^when ~ enters, for each player, choose up to one other target artifact or creature that player controls\\. for as long as ~ remains on the battlefield, the chosen permanents become treasure artifacts with \"([^\"]+)\" and lose all other abilities\\.?$", t)
	if m != null:
		var hoard := {"power": 0, "toughness": 0, "keywords": [], "lose_all": true, "grant_text": m.get_string(1).trim_suffix(".") + ".", "duration": {"while": "SOURCE"},
			"change": {"card_set": ["Artifact"], "subtype_set": ["Treasure"]}}
		return _with(def, "When ~ enters, for each player, destroy up to one other target artifact or creature that player controls.",
			[_fx_row("PUMP", hoard.merged({"target": 0})), _fx_row("PUMP", hoard.duplicate(true).merged({"target": 1}))])
	## (Indominus Rex)
	m = _m("^as ~ enters, discard any number of creature cards\\. it enters with an? ([\\w ]+?) counter on it if a card discarded this way has \\1\\. the same is true for ([^.]+)\\.?$", t)
	if m != null:
		var shed: Array = [_fx_row("DO_SOME", {"act": "DISCARD", "any": true, "query": {"type": "creature"}, "tally": "shed", "who": "CONTROLLER", "zone": "HAND"})]
		for word in [m.get_string(1)] + _names(m.get_string(2)):
			if KeywordDb.lookup(_big(str(word))).is_empty():
				return []
			shed.append(_fx_row("PUT_COUNTER", {"self": true, "name": str(word), "n": 1, "if_cond": {"done": {"expr": "TALLY", "key": "shed", "query": {"keyword": _big(str(word))}}, "min": 1}}))
		return [_as_enters(shed)]
	return []


## "flying, first strike, and double strike": each word of the list, in small letters
static func _names(list: String) -> Array:
	return Array(list.to_lower().replace(", and ", ", ").replace(" and ", ", ").split(", ")).map(func(w: String) -> String: return w.strip_edges())


# --- At the beginning of ... ------------------------------------------------------------------------------------------------------------------

static func _starts(def: CardDefinition, t: String) -> Array:
	## (Happily Ever After)
	var m := _m("^at the beginning of your upkeep, if (there are \\w+ colors among permanents you control), there are (\\w+) or more card types among permanents you control and/or cards in your graveyard, and (your life total is [^,]+), you win the game\\.?$", t)
	if m != null:
		var hues := _plain(def, "At the beginning of your upkeep, if %s, you win the game." % m.get_string(1))
		var tale := _plain(def, "At the beginning of your upkeep, if %s, you win the game." % m.get_string(3))
		if hues.is_empty() or tale.is_empty():
			return []
		tale[0]["trigger"]["condition"] = {"every": [hues[0]["trigger"]["condition"], {"amount": {"expr": "KINDS_LEFT"}, "n_min": OracleIr._num(m.get_string(2))}, tale[0]["trigger"]["condition"]]}
		return tale
	## (Zimone, All-Questioning)
	m = _m("^(at the beginning of your end step, if a land entered the battlefield under your control this turn) and you control a prime number of lands, (create [^\"]+ token), then put that many \\+1/\\+1 counters on it\\.?$", t)
	if m != null:
		var prime := _plain(def, "%s, %s, then put five +1/+1 counters on it." % [m.get_string(1), m.get_string(2)])
		var put := _fx(prime, "PUT_COUNTER")
		if put.is_empty():
			return []
		var lands := {"query": {"controller": "SOURCE_CONTROLLER", "type": "land"}}
		put["n"] = lands
		prime[0]["trigger"]["condition"] = {"every": [prime[0]["trigger"]["condition"], {"amount": {"expr": "PRIME", "of": lands}, "n_min": 1}]}
		return prime
	return []


# --- Whenever you cast something ----------------------------------------------------------------------------------------------------------------

static func _casts(def: CardDefinition, t: String) -> Array:
	## (Alania)
	var m := _m("^whenever you cast a spell, if it's the first instant spell, the first sorcery spell, or the first (\\w+) spell other than ~ you've cast this turn, (you may have target opponent draw a card)\\. if you do, copy that spell\\. you may choose new targets for the copy\\.?$", t)
	if m != null:
		var kin := SubtypeDb.canonical(m.get_string(1))
		if kin == "":
			return []
		var storm := _plain(def, "Whenever you cast a spell, target opponent draws a card.")
		if storm.is_empty():
			return []
		storm[0]["trigger"]["only_when"] = {"first_of": [{"type": "instant"}, {"type": "sorcery"}, {"subtype": kin}]}
		storm[0]["effects"] = [_fx_row("MAY", {"link": "may_1", "prompt": _big(m.get_string(2)) + "?"})] + (storm[0]["effects"] as Array).map(func(fx: Dictionary) -> Dictionary:
			return _fx_row(str(fx["kind"]), (fx["params"] as Dictionary).merged({"if_link": "may_1"}))) + [_fx_row("COPY_SPELL_N", {"n": 1, "if_link": "may_1"})]
		return storm
	return []


# --- Abilities you activate -------------------------------------------------------------------------------------------------------------------

static func _uses(def: CardDefinition, t: String) -> Array:
	## (Goblin Lyre)
	var m := _m("^(sacrifice ~: flip a coin\\. if you win the flip, ~ deals damage to target opponent or planeswalker equal to the number of creatures you control)\\. if you lose the flip, ~ deals damage to you equal to the number of creatures that opponent or that planeswalker's controller controls\\.?$", t)
	if m != null:
		var tune := _plain(def, m.get_string(1) + ".")
		var coin := _fx(tune, "FLIP_COIN")
		if coin.is_empty():
			return []
		(tune[0]["effects"] as Array).append(_fx_row("DEAL_DAMAGE", {"n": {"query": {"controller": "CONTROLLER_OF_TARGET_0", "type": "creature"}}, "who": "CONTROLLER", "if_not_link": str(coin["link"])}))
		return tune
	return []


# --- What's always true -------------------------------------------------------------------------------------------------------------------------

static func _always(def: CardDefinition, t: String) -> Array:
	## (Bello)
	var m := _m("^during your turn, each non-equipment artifact and non-aura enchantment you control with mana value (\\d+) or greater (is a \\d+/\\d+ \\w+ creature in addition to its other types and has .+)$", t)
	if m != null:
		var wild := _plain(def, "During your turn, each noncreature artifact you control with mana value %s or greater %s" % [m.get_string(1), m.get_string(2)])
		if not wild.is_empty():
			var whom: Dictionary = wild[0]["static"]["query"]
			whom.erase("type")
			whom.erase("not_type")
			whom["any"] = [{"type": "artifact", "not_subtype": "Equipment"}, {"type": "enchantment", "not_subtype": "Aura"}]
		return wild
	## (Olag, Ludevic's Hubris)
	if _m("^as ~ transforms into ~, it becomes a copy of a creature card exiled with it as a legendary blue and black 4/4 zombie named ~, with a \\+1/\\+1 counter for each creature card exiled with it$", t) != null:
		return [{"kind": "TRIGGERED", "trigger": {"on": "TRANSFORMED", "at_once": true}, "costs": [], "targets": [], "restrictions": [], "effects": [_fx_row("HUBRIS", {})]}]
	## (Unpredictable Cyclone; the types of the cycled card come with it: DrawRules.entry_for)
	if _m("^if a cycling ability of another nonland card would cause you to draw a card, instead exile cards from the top of your library until you exile a card that shares a card type with the cycled card\\. " \
			+ "you may cast that card without paying its mana cost\\. then put the exiled cards that weren't cast this way on the bottom of your library in a random order$", t) != null:
		return [OracleIr._st({"scope": "NONE", "draw_rule": {"who": "YOU", "cycled": {"not_type": "land"}, "do": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "restrictions": [],
			"text": _big(t.get_slice("instead ", 1)), "effects": [_fx_row("DIG_KIN", {"who": "CONTROLLER"}), _fx_row("CAST_EXILED", {"cards": "IT", "n": 1}), _fx_row("EXILED_REST", {"cards": "ALL", "to": "BOTTOM"})]}}})]
	## (Snowblind)
	if _m("^enchanted creature gets -x/-y\\. if that creature is attacking, x is the number of snow lands defending player controls\\. otherwise, x is the number of snow lands its controller controls\\. y is equal to x or to enchanted creature's toughness minus 1, whichever is smaller\\.?$", t) != null:
		return [{"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "ENCHANTED", "power": 0, "toughness": 0, "x_power": {"expr": "SNOWED"},
			"x_toughness": {"expr": "SNOWED", "spare": 1}}}]
	## (Abundance)
	m = _m("^if you would draw a card, you may instead choose land or nonland and reveal cards from the top of your library until you reveal a card of the chosen kind\\. put that card into your hand and put all other cards revealed this way on the bottom of your library in (any|a random) order\\.?$", t)
	if m != null:
		var find := func(filter: Dictionary, gate: String) -> Dictionary: return _fx_row("SHOW", {"reveal": true, "tally": "shown", "until": {"n": 1, "filter": filter}, gate: "land"})
		return [{"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": {"scope": "NONE", "draw_rule": {"who": "YOU", "may": true, "do": {"kind": "TRIGGERED",
			"trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "restrictions": [], "text": _big(t.get_slice("instead ", 1)), "effects": [_fx_row("LAND_OR_NOT", {"link": "land"}),
			find.call({"type": "land"}, "if_link"), find.call({"not_type": "land"}, "if_not_link"), _fx_row("SHOWN_PUT", {"cards": "PICKED", "to": "HAND"}),
			_fx_row("SHOWN_PUT", {"cards": "LEFT", "to": "BOTTOM", "order": "ANY" if m.get_string(1).to_lower() == "any" else "RANDOM"})]}}}}]
	return []
