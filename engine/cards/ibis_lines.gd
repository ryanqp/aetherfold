extends "res://engine/cards/reading.gd"
## Whole lines of permanents IbisWords asks for: each is read as a plainer line first, and what the plainer one can't say is put into its rules.
## No class_name: preload it (IbisWords.IbisLines).


static func line(def: CardDefinition, t: String) -> Array:
	for reader in [_upkeeps, _hits, _attacks, _enters, _casts, _uses, _always, _others]:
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


## The line read as a plainer one, with these effects and targets instead of its own.
static func _built(def: CardDefinition, text: String, effects: Array, targets: Array = []) -> Array:
	var tree := _plain(def, text)
	if tree.is_empty():
		return []
	tree[0]["effects"] = effects
	tree[0]["targets"] = targets
	return tree


static func _slot(id: int, kind: String, query: Dictionary, more: Dictionary = {}) -> Dictionary:
	return {"id": id, "kind": kind, "count": 1, "query": query}.merged(more)


static func _static(spec: Dictionary) -> Dictionary:
	return {"kind": "STATIC", "costs": [], "targets": [], "effects": [], "restrictions": [], "static": spec}


static func _fx_row(kind: String, params: Dictionary = {}) -> Dictionary:
	return {"kind": kind, "params": params}


## "When you do, ..." (CR 603.12)
static func _when_you_do(text: String, effects: Array, targets: Array, gates: Dictionary) -> Dictionary:
	return _fx_row("REFLEXIVE", {"ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": targets, "effects": effects, "restrictions": [], "text": text}}.merged(gates))


# --- At the beginning of ... ------------------------------------------------------------------------------------------------------------------

static func _upkeeps(def: CardDefinition, t: String) -> Array:
	var m := _m("^(at the beginning of your upkeep, remove an? (\\w+) counter from ~\\. if there are no \\2 counters on ~), the player with the highest life total wins the game\\. if two or more players are tied for highest life total, the game is a draw\\.?$", t)
	if m != null:
		var last := _plain(def, m.get_string(1) + ", you lose the game.")
		for fx in (last[0]["effects"] if not last.is_empty() else []):
			if str(fx["kind"]) == "LOSE_GAME":
				fx["kind"] = "HIGHEST_WINS"
				(fx["params"] as Dictionary).erase("who")
				return last
		return []
	if _m("^at the beginning of your upkeep, for each land target player controls in excess of the number you control, choose a land that player controls, then the chosen permanents phase out\\. repeat this process for artifacts and creatures\\.?$", t) != null:
		return _built(def, "At the beginning of your upkeep, draw a card.", [_fx_row("EQUIPOISE", {"target": 0})], [_slot(0, "PLAYER", {})])
	m = _m("^at the beginning of your end step, you may exile any number of cards from your graveyard with (\\w+) or more card types among them\\. if you do, put a permanent card from among them onto the battlefield with a finality counter on it\\.?$", t)
	if m != null:
		return _built(def, "At the beginning of your end step, draw a card.", [_fx_row("VARIED", {"types": OracleIr._num(m.get_string(1))})])
	if _m("^at the beginning of your end step, if you gained life this turn, surveil 1\\. if you put a card with mana value less than or equal to the amount of life you gained this turn into your graveyard this way, put that card into your hand\\.?$", t) != null:
		var seen := _plain(def, "At the beginning of your end step, if you gained life this turn, surveil 1.")
		if not seen.is_empty():
			(seen[0]["effects"] as Array).append(_fx_row("KEEP_SEEN", {"mv_max": {"expr": "TURN", "of": "LIFE_GAINED", "who": "YOU"}}))
		return seen
	if _m("^at the beginning of your upkeep, you and target opponent each reveal the top card of your library\\. you each lose life equal to the mana value of the card revealed by the other player\\. you each put the card you revealed into your hand\\.?$", t) != null:
		return _built(def, "At the beginning of your upkeep, draw a card.", [_fx_row("TOPS_TRADE", {"with": 0})], [_slot(0, "PLAYER", {"opponent": true})])
	if _m("^at the beginning of your end step, two target players each reveal the top card of their library\\. they each lose life equal to the mana value of the card revealed by the other player\\. then they each put the card they revealed into their hand\\.?$", t) != null:
		return _built(def, "At the beginning of your end step, draw a card.", [_fx_row("TOPS_TRADE", {"with": 1, "first": 0})], [_slot(0, "PLAYER", {}), _slot(1, "PLAYER", {})])
	if _m("^at the beginning of your upkeep, sacrifice ~ unless you discard a card\\. when you discard a card this way, destroy target nonland permanent an opponent controls with mana value less than or equal to the mana value of the discarded card\\.?$", t) != null:
		var masticore := _plain(def, "At the beginning of your upkeep, sacrifice ~ unless you discard a card.")
		var toll := _fx(masticore, "SAC_UNLESS_DISCARD")
		if toll.is_empty():
			return []
		toll["link"] = "paid_1"
		(masticore[0]["effects"] as Array).append(_when_you_do("When you discard a card this way, destroy target nonland permanent an opponent controls with mana value less than or equal to the discarded card's.",
			[_fx_row("DESTROY", {"target": 0})], [_slot(0, "PERMANENT", {"not_type": "land", "controller": "OPPONENT", "limits": {"mv_max": {"expr": "GONE_MV"}}})], {"if_link": "paid_1"}))
		return masticore
	m = _m("^at the beginning of your upkeep, sacrifice ~ if there are no (\\w+) counters on it\\. otherwise, target opponent may choose that for each 1 damage that would be dealt to you until your next upkeep, you remove an? \\1 counter from ~ instead\\.?$", t)
	if m != null:
		var echo := _plain(def, "At the beginning of your upkeep, sacrifice ~ if there are no %s counters on it. Otherwise, target opponent loses 1 life." % m.get_string(1))
		for fx in (echo[0]["effects"] if not echo.is_empty() else []):
			if str(fx["kind"]) == "LOSE_LIFE":
				var gate: Variant = fx["params"].get("if_cond")
				fx["kind"] = "AS_PLAYERS"
				fx["params"] = {"who": "TARGET_0", "link": "echo", "may": true, "bot": true, "prompt": "Until their next upkeep, damage to them takes %s counters off instead?" % m.get_string(1),
					"do": [], "then": [_fx_row("SHIELD", {"to": {"player": "YOU"}, "until": "YOUR_NEXT_TURN", "instead": true,
						"then": [{"effects": [_fx_row("REMOVE_COUNTERS", {"self": true, "name": m.get_string(1).to_lower(), "n": {"expr": "EVENT_AMOUNT"}})]}]})]}
				if gate != null:
					fx["params"]["if_cond"] = gate
				return echo
		return []
	if _m("^at the beginning of your upkeep, each player exiles the top card of their library\\. until end of turn, you may play the card you own exiled this way and each other card exiled this way with lesser mana value than it without paying their mana costs\\.?$", t) != null:
		return _built(def, "At the beginning of your upkeep, draw a card.", [_fx_row("EXILE_TOP", {"n": 1, "who": "EACH_PLAYER", "link": true}), _fx_row("TRIAD")])
	if _m("^at the beginning of each player's upkeep, that player exiles a card at random from their hand\\. the player may play that card this turn\\. at the beginning of the next end step, if the player hasn't played the card, they put it into their graveyard\\.?$", t) != null:
		return _built(def, "At the beginning of each player's upkeep, that player loses 1 life.", [_fx_row("LAIR")])
	m = _m("^(at the beginning of each player's upkeep, that player may pay (\\{\\d+\\}))\\. if they do, they put an? (\\w+) counter on a creature they control\\. otherwise, exile ~ and each creature without an? \\3 counter on it, then remove all \\3 counters from all creatures\\.?$", t)
	if m != null:
		return _built(def, "At the beginning of each player's upkeep, that player loses 1 life.", [_fx_row("AS_PLAYERS", {"who": "TRIGGER_PLAYER", "link": "rope", "may": true, "pay": m.get_string(2),
			"prompt": "Pay %s to put a %s counter on a creature you control? Otherwise ~ and every creature without one are exiled." % [m.get_string(2), m.get_string(3)], "do": [],
			"then": [_fx_row("DO_SOME", {"act": "PICK", "query": {"type": "creature", "controller": "SOURCE_CONTROLLER"}, "must": true, "n": 1, "as_seat": true}),
				_fx_row("PUT_COUNTER", {"name": m.get_string(3).to_lower(), "n": 1, "each": {"picked": true}, "as_seat": true})],
			"else": [_fx_row("FRAY", {"name": m.get_string(3).to_lower()})]})])
	## Taskmaster: one of two kinds of target
	m = _m("^at the beginning of your first main phase, until your next turn, ~ becomes a copy of up to one target creature on the battlefield or creature card in a graveyard, except (.+)$", t)
	if m != null:
		var r := OracleIr.new()
		var spec: Variant = r._copy_exceptions(m.get_string(1).trim_suffix("."))
		if not spec is Dictionary or (spec as Dictionary).is_empty():
			return []
		var like := func(of: int) -> Dictionary: return _fx_row("COPY_PERMANENT", {"self": true, "of": of, "duration": "UNTIL_YOUR_NEXT_TURN", "except": (spec as Dictionary).duplicate(true)})
		return _built(def, "At the beginning of your first main phase, draw a card.", [like.call(0), like.call(1)], [_slot(0, "PERMANENT", {"type": "creature"}, {"optional": true}),
			_slot(1, "CARD_IN_ZONE", {"type": "creature", "zone": "GRAVEYARD"}, {"optional": true, "relation": "NONE_YET"})])
	return []


# --- When it hits -----------------------------------------------------------------------------------------------------------------------------

static func _hits(def: CardDefinition, t: String) -> Array:
	const HIT := "Whenever ~ deals combat damage to a player, "
	## (Mari, the Killing Quill: taking the counter off is the question)
	var quill := _m("^whenever ~ deals combat damage to a player, you may remove an? (\\w+) counter from a card that player owns in exile\\. if you do, (.+)$", t)
	if quill != null:
		var pays := _plain(def, HIT + "you may pay {1}. If you do, " + quill.get_string(2))
		if pays.is_empty() or str(pays[0]["effects"][0]["kind"]) != "PAY_OPTIONAL":
			return []
		pays[0]["effects"][0] = _fx_row("OFF_EXILED", {"name": quill.get_string(1).to_lower(), "link": str(pays[0]["effects"][0]["params"]["link"])})
		return pays
	if _m("^whenever ~ deals combat damage to a player, exile the top x cards of their library, where x is the amount of damage dealt\\. you may cast any number of spells with mana value x or less from among them without paying their mana costs\\.?$", t) != null:
		return _built(def, HIT + "draw a card.", [_fx_row("EXILE_TOP", {"n": {"expr": "EVENT_AMOUNT"}, "who": "DEFENDER", "link": true}),
			_fx_row("CAST_EXILED", {"cards": "ALL", "any": true, "filter": {"limits": {"mv_max": {"expr": "EVENT_AMOUNT"}}}})])
	if _m("^whenever ~ deals combat damage to a player, they mill that many cards\\. then for each opponent, put a creature card from that player's graveyard that was put there from their library this turn onto the battlefield under your control\\.?$", t) != null:
		var mills := _plain(def, HIT + "they mill that many cards.")
		if not mills.is_empty():
			(mills[0]["effects"] as Array).append(_fx_row("WEAVE"))
		return mills
	if _m("^whenever ~ deals combat damage to a player, exile the top card of each player's library\\. until end of turn, you may play one of those cards\\. if you cast a spell this way, pay life equal to its mana value rather than paying its mana cost\\.?$", t) != null:
		var moon := _plain(def, HIT + "exile the top card of each player's library. Until end of turn, you may play one of those cards.")
		var permit := _fx(moon, "PERMIT")
		if permit.is_empty():
			return []
		permit["life"] = true
		return moon
	if _m("^whenever ~ deals combat damage to a player, you may sacrifice a creature that saddled it this turn\\. if you do, draw x cards, then put up to x land cards from your hand onto the battlefield tapped, where x is the sacrificed creature's power\\.?$", t) != null:
		var ride := _plain(def, HIT + "you may sacrifice another creature. If you do, draw X cards, then put up to X land cards from your hand onto the battlefield tapped, where X is the sacrificed creature's power.")
		var price: Dictionary = _fx(ride, "PAY_OPTIONAL").get("opt_cost", {})
		if price.is_empty():
			return []
		(price["query"] as Dictionary)["rode"] = "saddled"
		return ride
	var m := _m("^(whenever ~ deals combat damage to a player, target instant or sorcery card in your graveyard gains flashback until end of turn\\. the flashback cost is equal to its mana cost\\.) that card gains flashback (\\S+) until end of turn instead if ~ is saddled\\.?$", t)
	if m != null:
		var newt := _plain(def, m.get_string(1))
		var lends := _fx(newt, "LEND_KW")
		if lends.is_empty():
			return []
		var saddled := {"self_is": {"permanent": true, "saddled": true}}
		lends["if_cond"] = {"not": saddled}
		(newt[0]["effects"] as Array).append(_fx_row("LEND_KW", {"target": int(lends["target"]), "texts": ["flashback " + m.get_string(2)], "if_cond": saddled}))
		return newt
	## a source that deals damage to it: its controller loses a card to you
	if _m("^whenever a source deals damage to ~, that source's controller exiles a card from their hand at random\\. if it's a land card, you may put it onto the battlefield under your control\\. otherwise, you may cast it without paying its mana cost\\.?$", t) != null:
		return _built(def, "Whenever a source deals damage to ~, that source's controller loses 2 life.", [_fx_row("FREE_PLAY", {"from": "HAND_EXILED", "by": "CONTROLLER", "may": true})])
	return []



# --- When something attacks -------------------------------------------------------------------------------------------------------------------

static func _attacks(def: CardDefinition, t: String) -> Array:
	var m := _m("^(whenever ~ attacks, exile up to one other target nonland permanent\\. at the beginning of the next end step, return that card to the battlefield under its owner's control\\.) if it entered under your control, put a (\\S+) counter on ~\\.?$", t)
	if m != null:
		var herd := _plain(def, m.get_string(1))
		var later := _fx(herd, "LATER")
		if later.is_empty():
			return []
		(later["ability"]["effects"] as Array).append(_fx_row("PUT_COUNTER", {"self": true, "name": m.get_string(2), "n": 1,
			"if_cond": {"done": {"expr": "BACK_WITH_YOU"}, "min": 1}}))
		return herd
	m = _m("^whenever a creature you control attacks or enters attacking, you may pay (\\S+)\\. if you do, you may put a creature card with mana value less than that creature's mana value from your hand onto the battlefield tapped and attacking\\.?$", t)
	if m != null:
		var out: Array = []
		for how in ["attacks", "enters"]:
			var one := _plain(def, "Whenever a creature you control %s, you may pay %s. If you do, you may put a creature card from your hand onto the battlefield tapped and attacking." % [how, m.get_string(1)])
			var puts := _fx(one, "PUT_FROM_HAND")
			if puts.is_empty():
				return []
			(puts["pick"][0]["filter"] as Dictionary)["limits"] = {"mv_max": {"expr": "TRIGGER_MV", "add": -1}}
			if how == "enters":
				(one[0]["trigger"]["filter"] as Dictionary)["attacking"] = true
			out.append_array(one)
		return out
	m = _m("^whenever ~ attacks, defending player chooses a (nonlegendary creature) card in your graveyard\\. you return that card to the battlefield with an additional (\\S+) counter on it\\. the creature is an? (\\w+) in addition to its other types\\.?$", t)
	if m != null:
		var kind := SubtypeDb.canonical(m.get_string(3))
		if not SubtypeDb.is_creature_type(kind):
			return []
		return _built(def, "Whenever ~ attacks, draw a card.", [_fx_row("DO_SOME", {"act": "PICK", "zone": "GRAVEYARD", "query": {"type": "creature", "legendary": false}, "asks": "DEFENDER", "must": true, "n": 1}),
			_fx_row("RETURN_ALL_GY", {"query": {"picked": true}, "counters": {m.get_string(2): 1}}),
			_fx_row("PUMP", {"each": {"just_moved": true}, "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT", "change": {"creature_add": [kind]}})])
	m = _m("^(whenever ~ attacks, target creature card in your graveyard) that's an artifact or that has mana value (\\d+) or less (gains escape until end of turn\\. .+)$", t)
	if m != null:
		var escape := _plain(def, "%s %s" % [m.get_string(1), m.get_string(3)])
		if escape.is_empty() or (escape[0]["targets"] as Array).size() != 1:
			return []
		(escape[0]["targets"][0]["query"] as Dictionary)["any"] = [{"type": "artifact"}, {"mv_max": int(m.get_string(2))}]
		return escape
	m = _m("^(whenever ~ attacks, tap target creature defending player controls and put a stun counter on it\\.) then you may remove up to (\\w+) stun counters from among all permanents\\. draw cards equal to the number of stun counters removed this way\\.?$", t)
	if m != null:
		var webs := _plain(def, m.get_string(1))
		if not webs.is_empty():
			(webs[0]["effects"] as Array).append_array([_fx_row("OFF_AMONG", {"n": OracleIr._num(m.get_string(2)), "name": "stun", "link": "paid_1", "up_to": true, "everyones": true}),
				_fx_row("DRAW", {"n": {"expr": "COUNTERS_REMOVED"}, "if_link": "paid_1"})])
		return webs
	m = _m("^(whenever you attack with \\w+ or more creatures, put \\w+ (\\w+) counters on ~\\. when you do, ~ deals damage equal to the number of \\2 counters on it to up to one target creature) unless its controller has ~ deal that much damage to them\\.?$", t)
	if m != null:
		var novac := _plain(def, m.get_string(1) + ".")
		var next := _fx(novac, "REFLEXIVE")
		var shots: Array = next.get("ability", {}).get("effects", [])
		if shots.size() != 1 or str(shots[0]["kind"]) != "DEAL_DAMAGE":
			return []
		var much: Variant = shots[0]["params"]["n"]
		next["ability"]["effects"] = [_fx_row("AS_PLAYERS", {"who": "CONTROLLER_OF_TARGET_0", "link": "struck", "may": true, "prompt": "Take the damage yourself to spare that creature?",
			"do": [_fx_row("DEAL_DAMAGE", {"n": much, "who": "TRIGGER_PLAYER"})], "else": [shots[0]]})]
		return novac
	if _m("^whenever ~ attacks while saddled, choose a nonlegendary creature that saddled it this turn and create a tapped and attacking token that's a copy of it\\. sacrifice that token at the beginning of the next end step\\. repeat this process once\\.?$", t) != null:
		var steps: Array = []
		for i in 2:
			steps.append(_fx_row("DO_SOME", {"act": "PICK", "query": {"type": "creature", "legendary": false, "rode": "saddled"}, "must": true, "n": 1, "any_seat": true}))
			steps.append(_fx_row("CREATE_TOKEN", {"copy_of": "PICKED", "count": 1, "tapped": true, "attacking": true}))
			steps.append(_fx_row("DELAY", {"step": "END", "whose": "ANY", "action": "SACRIFICE", "ref": "LAST_CREATED"}))
		return _built(def, "Whenever ~ attacks while saddled, draw a card.", steps)
	m = _m("^(whenever a creature you control attack)ing causes a triggered ability of that creature to trigger, put an? (\\w+) counter on ~\\. then if it has (\\w+) or more \\2 counters on it, you may copy that ability\\. you may choose new targets for the copy\\.?$", t)
	if m != null:
		var fire := _plain(def, "%ss, put a %s counter on ~. Then if it has %s or more %s counters on it, you may draw a card." % [m.get_string(1), m.get_string(2), m.get_string(3), m.get_string(2)])
		for fx in (fire[0]["effects"] if not fire.is_empty() else []):
			if str(fx["kind"]) == "DRAW":
				fx["kind"] = "COPY_ENTRY"
				(fx["params"] as Dictionary).erase("n")
				fx["params"]["of"] = "TRIGGER"
				fire[0]["trigger"] = {"on": "EV_DID", "who": "YOU", "is": {"attack_trigger": true}}
				if not _fx(fire, "MAY").is_empty():
					_fx(fire, "MAY")["prompt"] = "Copy that ability?"
				return fire
		return []
	return []


# --- When it enters, dies or leaves -----------------------------------------------------------------------------------------------------------

static func _enters(def: CardDefinition, t: String) -> Array:
	var short := def.name.get_slice(" // ", 0).get_slice(",", 0)
	if _m("^when ~ enters, target opponent exiles the top card of their library, a card at random from their graveyard, and a card at random from their hand\\. you may cast a spell from among cards exiled this way without paying its mana cost\\.?$", t) != null:
		return _built(def, "When ~ enters, target opponent discards a card.", [_fx_row("EXILE_TOP", {"n": 1, "who": "TARGET_0", "link": true}),
			_fx_row("EXILE_FROM", {"who": "TARGET_0", "zones": ["GRAVEYARD"], "n": 1, "random": true}), _fx_row("EXILE_FROM", {"who": "TARGET_0", "zones": ["HAND"], "n": 1, "random": true}),
			_fx_row("CAST_EXILED", {"cards": "ALL", "n": 1})], [_slot(0, "PLAYER", {"opponent": true})])
	var m := _m("^(when ~ dies, create a legendary black aura curse enchantment token named )~('s curse attached to target opponent\\..+)$", t)
	if m != null:
		return _plain(def, m.get_string(1) + short + m.get_string(2))
	if _m("^when ~ enters, for each player, destroy up to one nonbasic land that player controls\\. for each land destroyed this way, its controller may search their library for a basic land card, put it onto the battlefield tapped, then shuffle\\.?$", t) != null:
		return _built(def, "When ~ enters, draw a card.", [_fx_row("BUZZ", {"query": {"type": "land", "nonbasic": true}})])
	if _m("^when ~ enters, for each opponent, tap up to one untapped creature you control\\. when you do, gain control of target creature that player controls with power less than or equal to the tapped creature's power for as long as you control ~\\.?$", t) != null:
		return _built(def, "When ~ enters, draw a card.", [_fx_row("TAP_TO_TAKE")])
	m = _m("^you may have ~ enter as a copy of any (.+?) on the battlefield, except it isn't legendary\\. if you do, it enters with additional counters on it equal to the same number and kinds of counters the copied permanent has on it\\.?$", t)
	if m != null:
		var twin := _plain(def, "You may have ~ enter as a copy of any %s on the battlefield, except it isn't legendary." % m.get_string(1))
		if twin.is_empty() or not (twin[0]["static"] as Dictionary).has("enter_as_copy"):
			return []
		(twin[0]["static"]["enter_as_copy"] as Dictionary)["its_counters"] = true
		return twin
	m = _m("^(when ~ enters, return target creature or vehicle an opponent controls to its owner's hand\\.) if that opponent's speed is greater than each other player's speed, reduce that opponent's speed by 1\\. this effect can't reduce their speed below 1\\.?$", t)
	if m != null:
		var slow := _plain(def, m.get_string(1))
		if not slow.is_empty():
			(slow[0]["effects"] as Array).append(_fx_row("SLOW", {"who": "CONTROLLER_OF_TARGET_0"}))
		return slow
	if _m("^when ~ enters, attach any number of target equipment you control to target creature you control\\. when one or more equipment become attached to that creature this way, that creature deals damage equal to its power to up to one target creature\\.?$", t) != null:
		var king := _plain(def, "When ~ enters, attach any number of target Equipment you control to target creature you control.")
		var puts_on := _fx(king, "ATTACH")
		if puts_on.is_empty():
			return []
		puts_on["did_link"] = "did_1"
		(king[0]["effects"] as Array).append(_when_you_do("When one or more Equipment become attached to that creature this way, it deals damage equal to its power to up to one target creature.",
			[_fx_row("OUTER_BITE", {"by": int((puts_on["to"] as Dictionary)["target"]), "to": 0})], [_slot(0, "PERMANENT", {"type": "creature"}, {"optional": true})], {"if_link": "did_1"}))
		return king
	m = _m("^when ~ enters, if you cast (?:him|her|it|them), exile up to one target nonland card of each card type from your graveyard\\. copy those cards\\. you may cast any number of spells with total mana value (\\d+) or less from among the copies without paying their mana costs\\.?$", t)
	if m != null:
		var slots: Array = []
		for kind in ["artifact", "battle", "creature", "enchantment", "instant", "kindred", "planeswalker", "sorcery"]:
			slots.append(_slot(slots.size(), "CARD_IN_ZONE", {"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER", "type": kind, "none": [{"type": "land"}]}, {"optional": true}))
		return _built(def, "When ~ enters, if you cast it, draw a card.", [_fx_row("EXILE_CARD", {"target": 0, "each_target": 0}), _fx_row("COPY_CARD", {"cards": "ALL"}),
			_fx_row("CAST_EXILED", {"any": true, "total_mv": int(m.get_string(1))})], slots)
	m = _m("^when ~ enters, you get ((?:\\{e\\})+)\\s*\\. then if you cast it from your hand, exile cards from the top of your library until you exile a nonland card\\. you may cast that card by paying an amount of \\{e\\} equal to its mana value rather than paying its mana cost\\.?$", t)
	if m != null:
		var raptor := _plain(def, "When ~ enters, you get %s. Then if you cast it from your hand, exile cards from the top of your library until you exile a nonland card. You may cast that card without paying its mana cost." % m.get_string(1).to_upper())
		if raptor.is_empty() or _fx(raptor, "EXILE_UNTIL").is_empty() or str(raptor[0]["effects"][-1]["kind"]) != "CAST_EXILED":
			return []
		raptor[0]["effects"][-1] = _fx_row("FOR_ENERGY", {"if_cast_from_hand": true})
		return raptor
	if _m("^when ~ enters, each player who controls fewer lands than the player who controls the most lands searches their library for a number of basic land cards less than or equal to the difference, puts those cards onto the battlefield tapped, then shuffles\\.?$", t) != null:
		return _built(def, "When ~ enters, draw a card.", [_fx_row("LEVEL_LANDS")])
	m = _m("^when ~ enters, you may cast an instant or sorcery spell with mana value less than or equal to the number of (\\w+?)s you control from a graveyard without paying its mana cost\\. if that spell would be put into a graveyard, exile it instead\\.?$", t)
	if m != null:
		var spirit := SubtypeDb.canonical(m.get_string(1))
		if not SubtypeDb.is_creature_type(spirit):
			return []
		return _built(def, "When ~ enters, draw a card.", [_fx_row("CAST_EXILED", {"cards": "YARD:EACH_PLAYER", "n": 1, "exile_after": "true", "filter": {"type_any": ["instant", "sorcery"],
			"limits": {"mv_max": {"expr": "COUNT", "query": {"subtype": spirit, "controller": "SOURCE_CONTROLLER"}}}}})])
	m = _m("^(whenever equipped creature dies, you may reveal cards from the top of your library until you reveal a creature card) that shares a creature type with it(\\. put that card into your hand and .+)$", t)
	if m != null:
		var blade := _plain(def, m.get_string(1) + m.get_string(2))
		var until := _fx(blade, "REVEAL_UNTIL_PUT")
		var ask := _fx(blade, "MAY")
		if until.is_empty() or ask.is_empty():
			return []
		blade[0]["effects"] = [_fx_row("MAY", ask), _fx_row("SHOW", {"reveal": true, "tally": "shown", "found": "found", "until": {"n": 1, "filter": {"type": "creature", "kin_of": "EVENT"}}, "if_link": str(ask["link"])}),
			_fx_row("SHOWN_PUT", {"cards": "PICKED", "to": "HAND", "if_link": str(ask["link"])}), _fx_row("SHOWN_PUT", {"cards": "ALL", "to": "BOTTOM", "order": "RANDOM", "if_link": str(ask["link"])})]
		return blade
	m = _m("^(whenever a creature you control with a counter on it dies, you may return another target permanent card) with mana value less than or equal to the number of counters on that creature (from your graveyard to your hand(?:\\. do this only once each turn)?\\.?)$", t)
	if m != null:
		var puca := _plain(def, "%s %s" % [m.get_string(1), m.get_string(2)])
		if puca.is_empty() or (puca[0]["targets"] as Array).size() != 1:
			return []
		(puca[0]["targets"][0]["query"] as Dictionary)["limits"] = {"mv_max": {"expr": "ITS_COUNTERS"}}
		return puca
	m = _m("^whenever another creature dealt damage this turn by an? (\\w+) you controlled dies, (.+)$", t)
	if m != null:
		var brood := _plain(def, "Whenever another creature dies, " + m.get_string(2))
		var spider := SubtypeDb.canonical(m.get_string(1))
		if brood.is_empty() or not SubtypeDb.is_creature_type(spider):
			return []
		(brood[0]["trigger"] as Dictionary)["only_when"] = {"bitten_by": {"subtype": spider}}
		return brood
	return []


# --- When something is cast, played or moved --------------------------------------------------------------------------------------------------

static func _casts(def: CardDefinition, t: String) -> Array:
	if _m("^whenever you cast an instant or sorcery spell that targets a creature you control, exile that card instead of putting it into your graveyard as it resolves\\. if you do, return it to your hand at the beginning of the next end step\\.?$", t) != null:
		return _built(def, "Whenever you cast an instant or sorcery spell that targets a creature you control, draw a card.", [_fx_row("HOMEWARD")])
	if _m("^whenever you cast an instant or sorcery spell from your hand, you may cast up to one target card of the other type from your graveyard\\. if a spell cast from your graveyard this way would be put into your graveyard, exile it instead\\.?$", t) != null:
		var out: Array = []
		for pair in [["instant", "sorcery"], ["sorcery", "instant"]]:
			var one := _built(def, "Whenever you cast an %s spell from your hand, draw a card." % pair[0] if pair[0] == "instant" else "Whenever you cast a sorcery spell from your hand, draw a card.",
				[_fx_row("CAST_EXILED", {"cards": "TARGET_0", "n": 1, "pay": true, "exile_after": "true"})],
				[_slot(0, "CARD_IN_ZONE", {"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER", "type": pair[1]}, {"optional": true})])
			if one.is_empty():
				return []
			out.append_array(one)
		return out
	if _m("^whenever an opponent casts a spell from their hand, you may reveal the top card of your library\\. if it shares a card type with that spell, counter that spell and that opponent may cast the revealed card without paying its mana cost\\.?$", t) != null:
		return _built(def, "Whenever an opponent casts a spell from their hand, draw a card.", [_fx_row("MAY", {"link": "may_1", "prompt": "Reveal the top card of your library?"}), _fx_row("SWINDLE", {"if_link": "may_1"})])
	if _m("^whenever ~ becomes the target of an ability that targets only it, you may pay (\\S+)\\. if you do, copy that ability for each other creature you control that ability could target\\. each copy targets a different one of those creatures\\.?$", t) != null:
		var cost := _m("you may pay (\\S+)\\.", t).get_string(1)
		return _built(def, "Whenever ~ becomes the target of an ability that targets only it, draw a card.", [_fx_row("PAY_OPTIONAL", {"cost": cost, "link": "paid_1"}),
			_fx_row("COPY_ENTRY", {"of": "TRIGGER", "each": [{"controller": "SOURCE_CONTROLLER", "type": "creature"}], "if_link": "paid_1"})])
	if _m("^whenever you play a card with the same name as one of the exiled cards, you may put one of those cards with that name into its owner's hand\\. then if there are no cards exiled with ~, sacrifice it\\. if you do, take an extra turn after this one\\.?$", t) != null:
		var city := OracleIr._read_clean(def, "Whenever you play a card, draw a card.")
		if city.size() != 2:
			return []
		for one in city:
			one["effects"] = [_fx_row("CITY")]
			var trig: Dictionary = one["trigger"]
			if str(trig["on"]) == "SPELL_CAST":
				(trig.get_or_add("filter", {}) as Dictionary)["query"] = {"named_like": {"exiled_with": true}}
			else:
				trig["filter"] = {"named_like": {"exiled_with": true}}
		return city
	if _m("^whenever one or more creatures you control and/or creature cards in your graveyard are put into exile, you may choose a creature card from among them\\. until end of turn, target token you control becomes a copy of it, except it has flying\\.?$", t) != null:
		var kaya := _plain(def, "Whenever a creature you control attacks, target token you control gains flying until end of turn.")
		if kaya.is_empty() or (kaya[0]["targets"] as Array).size() != 1:
			return []
		kaya[0]["trigger"] = {"on": "EV_MOVED", "scope": "ANY", "batch": true, "filter": {"type": "creature"}, "from": ["BATTLEFIELD", "GRAVEYARD"], "to": "EXILE", "was_yours": true}
		kaya[0]["effects"] = [_fx_row("PICK_EXILED", {"cards": "EVENT", "filter": {"type": "creature"}, "n": 1, "may": true}),
			_fx_row("COPY_PERMANENT", {"target": 0, "of": "PICKED", "duration": "END_OF_TURN", "except": {"add_types": [], "add_subtypes": [], "add_keywords": ["Flying"]}})]
		return kaya
	if _m("^whenever you exert a creature, reveal cards from the top of your library until you reveal an equipment card\\. put that card onto the battlefield attached to that creature, then put the rest on the bottom of your library in a random order\\.?$", t) != null:
		return _built(def, "Whenever you exert a creature, draw a card.", [_fx_row("SHOW", {"reveal": true, "tally": "shown", "found": "found", "until": {"n": 1, "filter": {"subtype": "Equipment"}}}),
			_fx_row("SHOWN_PUT", {"cards": "PICKED", "to": "BATTLEFIELD"}), _fx_row("ATTACH", {"what": {"moved": true}, "to": {"trigger_object": true}}),
			_fx_row("SHOWN_PUT", {"cards": "ALL", "to": "BOTTOM", "order": "RANDOM"})])
	var m := _m("^whenever a land you control enters, you may pay (\\S+) if ~ is attached to a creature you control\\. if you do, create a token that's a copy of that creature\\. if you didn't create a token this way, (create .+)$", t)
	if m != null:
		var bug := _plain(def, "Whenever a land you control enters, you may pay %s. If you do, create a token that's a copy of enchanted creature. If you don't, %s" % [m.get_string(1), m.get_string(2)])
		var pays := _fx(bug, "PAY_OPTIONAL")
		if pays.is_empty():
			return []
		pays["if_cond"] = {"host_is": {"type": "creature", "controller": "SOURCE_CONTROLLER"}}
		return bug
	if _m("^whenever one or more cards leave your graveyard, (.+?) then put a number of \\+1/\\+1 counters on it equal to the greatest mana value among those cards(?:\\. do this only once each turn)?\\.?$", t) != null:
		var swarm := _plain(def, t.replace("a number of +1/+1 counters on it equal to the greatest mana value among those cards", "two +1/+1 counters on it"))
		var grows := _fx(swarm, "PUT_COUNTER")
		if grows.is_empty():
			return []
		grows["n"] = {"expr": "EVENT_TOP_MV"}
		if not _fx(swarm, "MAY").is_empty():
			_fx(swarm, "MAY")["prompt"] = "Create an Insect with a +1/+1 counter for each point of the greatest mana value among those cards?"
		return swarm
	if _m("^whenever you discard one or more cards at random, select one or more targets at random, choose one or more modes at random, flip one or more coins, or roll one or more dice, (.+)$", t) != null:
		var lucky := _plain(def, "Whenever you gain life, " + _m("roll one or more dice, (.+)$", t).get_string(1))
		if lucky.is_empty():
			return []
		lucky[0]["trigger"] = {"on": "EV_DID", "who": "YOU", "is": {"by_chance": true}}
		return lucky

	return []


# --- Activated abilities ----------------------------------------------------------------------------------------------------------------------

static func _uses(def: CardDefinition, t: String) -> Array:
	var m := _m("^(\\{1\\}\\{r\\}\\{w\\}, \\{t\\}, sacrifice an? \\w+|.+?): choose target card exiled with ~\\. you may cast that card this turn without paying its mana cost\\. if that spell would be put into a graveyard, put it on the bottom of its owner's library instead\\.?$", t)
	if m != null:
		return _built(def, m.get_string(1) + ": Draw a card.", [_fx_row("PERMIT", {"cards": "TARGET_0", "free": true, "cast_only": true, "until": "TURN", "exile_after": "BOTTOM"})],
			[_slot(0, "CARD_IN_ZONE", {"zone": "EXILE", "exiled_with_self": true})])
	m = _m("^(\\S+, \\{t\\}): an opponent chooses target creature they control\\. create a token that's a copy of that creature\\. (.+)$", t)
	if m != null:
		var echo := _plain(def, "%s: Create a token that's a copy of target creature an opponent controls. %s" % [m.get_string(1), m.get_string(2)])
		if echo.is_empty() or (echo[0]["targets"] as Array).size() != 1:
			return []
		(echo[0]["targets"][0] as Dictionary)["picker"] = "OPPONENT"
		return echo
	m = _m("^(\\S+, \\{t\\}, exile two creature cards from your graveyard, sacrifice ~): an opponent chooses one of the exiled cards\\. you put that card on the bottom of your library and return the other to the battlefield tapped\\. you become the monarch\\.?$", t)
	if m != null:
		return _built(def, m.get_string(1) + ": Draw a card.", [_fx_row("FOE_SORTS", {"cards": "IT", "n": 1, "picked": "BOTTOM", "rest": "BATTLEFIELD", "tapped": true}), _fx_row("BECOME_MONARCH")])
	m = _m("^(\\S+, \\{t\\}): target creature can't be regenerated this turn\\. damage that would be dealt to that creature this turn can't be prevented or dealt instead to another permanent or player\\. when the creature dies this turn, exile the creature\\.?$", t)
	if m != null:
		var bird := _plain(def, m.get_string(1) + ": Target creature can't be regenerated this turn.")
		if not bird.is_empty():
			(bird[0]["effects"] as Array).append_array([_fx_row("SURE_HURT", {"target": 0}),
				_fx_row("PUMP", {"target": 0, "power": 0, "toughness": 0, "keywords": [], "duration": "END_OF_TURN", "watch": true, "grant_text": "When ~ dies, exile it."})])
		return bird
	m = _m("^(\\S+, \\{t\\}): whenever target creature deals combat damage to a non-wall creature this turn, destroy that non-wall creature\\. when the targeted creature leaves the battlefield this turn, sacrifice ~\\.? ?(activate only .+)?$", t)
	if m != null:
		var dagger := _plain(def, "%s: Target creature gets +1/+0 until end of turn. %s" % [m.get_string(1), m.get_string(2)])
		if not dagger.is_empty():
			dagger[0]["effects"] = [_fx_row("PUMP", {"target": 0, "power": 0, "toughness": 0, "keywords": [], "duration": "END_OF_TURN", "watch": true,
				"grant_text": "Whenever ~ deals combat damage to a non-Wall creature, destroy that creature."}), _fx_row("TETHER", {"target": 0, "gone": "IT"})]
		return dagger

	if _m("^\\{t\\}: tap all untapped wolf creatures you control\\. each wolf tapped this way deals damage equal to its power to target creature\\. that creature deals damage equal to its power divided as its controller chooses among any number of those wolves\\.?$", t) != null:
		return _built(def, "{T}: Draw a card.", [_fx_row("WILD_HUNT", {"target": 0, "kind": "Wolf"})], [_slot(0, "PERMANENT", {"type": "creature"})])
	m = _m("^(\\S+, exile ~): you may put a creature card from your hand onto the battlefield\\. if you do, that creature gains haste until end of turn\\. at the beginning of the next end step, sacrifice that creature\\. if you do, return ~ to the battlefield\\.?$", t)
	if m != null:
		return _built(def, m.get_string(1) + ": Draw a card.", [_fx_row("PUT_FROM_HAND", {"optional": true, "tapped": false, "pick": [{"n": 1, "filter": {"type": "creature"}}], "did_link": "did_1"}),
			_fx_row("PUMP", {"moved": true, "power": 0, "toughness": 0, "keywords": ["Haste"], "duration": "END_OF_TURN", "if_link": "did_1"}),
			_fx_row("LATER", {"step": "END", "whose": "ANY", "if_link": "did_1", "ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "restrictions": [],
				"effects": [_fx_row("DOPPEL_BACK")]}})])
	if _m("^\\{1\\}, \\{t\\}: you and target opponent each secretly choose 1, 2, or 3\\. then those choices are revealed\\. if they match, sacrifice ~ and put all cards exiled with it into their owners' hands\\. otherwise, exile the top card of your library face down\\.?$", t) != null:
		return _built(def, "{1}, {T}: Draw a card.", [_fx_row("SAFE", {"target": 0, "link": "paid_1"}), _fx_row("EXILED_REST", {"cards": "WITH", "to": "HAND", "if_link": "paid_1"}),
			_fx_row("SACRIFICE", {"self": true, "if_link": "paid_1"}), _fx_row("EXILE_TOP", {"n": 1, "face_down": "NO", "link": true, "if_not_link": "paid_1"})], [_slot(0, "PLAYER", {"opponent": true})])
	m = _m("^0: until end of turn, ~ becomes a human soldier creature with power and toughness each equal to the number of loyalty counters on him and gains indestructible\\. (he's still a planeswalker\\. .+)$", t)
	if m != null:
		var gideon := _plain(def, "0: Until end of turn, ~ becomes a 4/4 Human Soldier creature with indestructible. " + m.get_string(1))
		var body := _fx(gideon, "BECOME_CREATURE")
		if body.is_empty():
			return []
		body.merge({"power": {"expr": "SELF_COUNTERS", "name": "loyalty"}, "toughness": {"expr": "SELF_COUNTERS", "name": "loyalty"}}, true)
		return gideon
	if _m("^\\{5\\}, sacrifice ~: exchange control of target artifact, creature, or land you control and target permanent an opponent controls that shares one of those types with it\\. if those permanents are exchanged this way, destroy all auras attached to them\\.?$", t) != null:
		var chaos := _plain(def, "{5}, Sacrifice ~: Exchange control of target artifact, creature, or land you control and target permanent an opponent controls that shares a card type with it.")
		var swaps := _fx(chaos, "EXCHANGE_CONTROL")
		if swaps.is_empty():
			return []
		(chaos[0]["targets"][1]["query"] as Dictionary)["type_any"] = ["artifact", "creature", "land"]
		chaos[0]["targets"][1]["of_types"] = ["artifact", "creature", "land"]
		swaps["did_link"] = "did_1"
		(chaos[0]["effects"] as Array).append(_fx_row("STRIP_AURAS", {"slots": [0, 1], "if_link": "did_1"}))
		return chaos
	if _m("^\\{t\\}: choose two target blocking creatures controlled by the same opponent\\. if each of those creatures could block all creatures that the other is blocking, remove both of them from combat\\. each one then blocks all creatures the other was blocking\\.?$", t) != null:
		return _built(def, "{T}: Draw a card.", [_fx_row("SWAP_BLOCKS", {"a": 0, "b": 1})], [_slot(0, "PERMANENT", {"type": "creature", "blocking": true, "controller": "OPPONENT"}),
			_slot(1, "PERMANENT", {"type": "creature", "blocking": true, "controller": "OPPONENT"}, {"relation": "SAME_CONTROLLER"})])
	m = _m("^(\\{u\\}, \\{t\\}, sacrifice ~: shuffle your library), then exile the top x cards, where x is one plus the number of spells cast this turn\\. until end of turn, you may play lands and cast spells from among cards exiled this way without paying their mana costs\\.?$", t)
	if m != null:
		var mind := _plain(def, m.get_string(1) + ". Exile the top three cards of your library. Until end of turn, you may play those cards without paying their mana costs.")
		var tops := _fx(mind, "EXILE_TOP")
		if tops.is_empty():
			return []
		tops["n"] = {"expr": "TURN", "of": "CAST", "who": "ANY", "add": 1}
		return mind
	## Damping Engine: whoever has the most permanents may get around it
	if _m("^a player who controls more permanents than each other player can't play lands or cast artifact, creature, or enchantment spells\\. that player may sacrifice a permanent of their choice for that player to ignore this effect until end of turn\\.?$", t) != null:
		var engine := _plain(def, "Players can't play lands or cast artifact, creature, or enchantment spells.")
		var way := _plain(def, "Sacrifice a permanent: Draw a card.")
		if engine.is_empty() or way.is_empty() or not (engine[0]["static"] as Dictionary).has("ban"):
			return []
		(engine[0]["static"]["ban"] as Dictionary).merge({"most_permanents": true, "ignorable": true})
		way[0]["effects"] = [_fx_row("IGNORED")]
		(way[0]["restrictions"] as Array).append_array(["ANY_PLAYER", "NO_STACK", {"banned_seat": true}])
		return engine + way
	return []


# --- Rules that hold all the time -------------------------------------------------------------------------------------------------------------

static func _always(def: CardDefinition, t: String) -> Array:
	if _m("^if enchanted player would lose life, they lose twice that much life instead\\.?$", t) != null:
		return [_static({"scope": "NONE", "host_loses_double": true})]
	var m := _m("^the first time you would draw a card each turn, instead look at the top two cards of your library\\. put one of them into your graveyard and the other back on top of your library\\. then draw a card\\.?$", t)
	if m != null:
		var rule := _plain(def, "The first time you would draw a card each turn, instead draw two cards.")
		if rule.is_empty() or not (rule[0]["static"] as Dictionary).has("draw_rule"):
			return []
		(rule[0]["static"]["draw_rule"] as Dictionary).erase("n")
		rule[0]["static"]["draw_rule"]["do"] = {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "restrictions": [],
			"effects": [_fx_row("LOOK_TOP", {"n": 2, "take": {"filter": {}, "count": 1, "optional": false, "to": "GRAVEYARD"}, "rest": "TOP"}), _fx_row("DRAW", {"n": 1})],
			"text": "Look at the top two cards of your library, put one into your graveyard, then draw a card."}
		return rule
	## "Assassins, Mercenaries, and Rogues you control have deathtouch and "Whenever ~ ...""
	m = _m("^((?:[a-z' -]+, )+and [a-z' -]+ you control have )([a-z ]+?) and (\".+\")$", t)
	if m != null:
		var words := _plain(def, m.get_string(1) + m.get_string(2) + ".")
		var says := _plain(def, m.get_string(1) + m.get_string(3))
		return words + says if not words.is_empty() and not says.is_empty() else []
	if _m("^(if a player would draw a card except the first one they draw in each of their draw steps, that player discards a card instead\\.) if the player discards a card this way, they draw a card\\. if the player doesn't discard a card this way, they mill a card\\.?$", t) != null:
		var chains := _plain(def, "If a player would draw a card except the first one they draw in each of their draw steps, that player discards a card instead.")
		var does: Array = ((chains[0]["static"] as Dictionary).get("draw_rule", {}) as Dictionary).get("do", {}).get("effects", []) if not chains.is_empty() else []
		if does.size() != 1:
			return []
		does[0]["params"]["did_link"] = "did_1"
		does.append_array([_fx_row("DRAW", {"n": 1, "who": "TRIGGER_PLAYER", "if_link": "did_1"}), _fx_row("MILL", {"n": 1, "who": "TRIGGER_PLAYER", "if_not_link": "did_1"})])
		chains[0]["static"]["draw_rule"]["do"]["text"] = "that player discards a card, then draws a card if they did or mills a card if they didn't"
		return chains
	if _m("^during each player's turn, that player may play a land or cast a spell from among cards exiled with ~, and they may spend mana as though it were mana of any color to cast that spell\\. when they do, exile the top card of their library\\.?$", t) != null:
		return [_static({"scope": "NONE", "play_exiled_with": true, "each_turn": true, "once": true, "any": "COLOR", "then": {"ability": {"kind": "TRIGGERED",
			"trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "restrictions": [], "effects": [_fx_row("EXILE_TOP", {"n": 1, "who": "TRIGGER_PLAYER", "link": true})],
			"text": "Exile the top card of their library."}}})]
	m = _m("^as long as an exiled creature card with an? (\\w+) counter on it has ([a-z ]+?), ~ has \\2\\. the same is true for (.+?)\\.?$", t)
	if m != null:
		var all := OracleIr._read_clean(def, "As long as a creature card with %s is in a graveyard, ~ has %s. The same is true for %s." % [m.get_string(2), m.get_string(2), m.get_string(3)])
		if all.size() < 2 or OracleIr.has_note(all):
			return []
		for one in all:
			var there: Dictionary = ((one["static"] as Dictionary).get("condition", {}) as Dictionary).get("controls", {})
			if str(there.get("zone", "")) != "GRAVEYARD":
				return []
			there.merge({"zone": "EXILE", "counters_min": {"name": m.get_string(1).to_lower(), "n": 1}}, true)
		return all
	m = _m("^as ~ enters or is turned face up, you may choose another creature on the battlefield\\. if you do, until ~ is turned face down, it becomes a copy of that creature, except it has \"([^\"]+)\"\\.?$", t)
	if m != null and OracleIr.quote_reads(_big(m.get_string(1))):
		var shift := _plain(def, "You may have ~ enter as a copy of any creature on the battlefield, except it has \"%s\"" % _big(m.get_string(1)))
		if shift.is_empty() or not (shift[0]["static"] as Dictionary).has("enter_as_copy"):
			return []
		(shift[0]["static"]["enter_as_copy"] as Dictionary)["until_down"] = true
		return shift + [{"kind": "TRIGGERED", "costs": [], "targets": [], "restrictions": [], "trigger": {"on": "AS_TURNED_UP"}, "effects": [_fx_row("SHAPE", {"rules": [_big(m.get_string(1))]})]}]
	m = _m("^as ~ enters, exile x (creature) cards from your graveyard\\. if you can't, put ~ into its owner's graveyard instead of onto the battlefield\\. for each creature card exiled this way, ~ enters with an? (\\S+), (\\S+), or (\\S+) counter on it\\.?$", t)
	if m != null:
		return [_static({"scope": "NONE", "enter_toll": {"act": "EXILE_GY", "n": "X", "query": {"type": m.get_string(1).to_lower()}, "may": false, "each_with": [m.get_string(2), m.get_string(3), m.get_string(4)]}})]
	return []


static func _others(def: CardDefinition, t: String) -> Array:
	var m := _m("^(when a player doesn't pay ~'s cumulative upkeep, ~ deals )x( damage to target player or planeswalker and each creature that player or that planeswalker's controller controls), where x is twice the number of age counters on ~ minus 2\\.?$", t)
	if m != null:
		var blaze := _plain(def, m.get_string(1) + "3" + m.get_string(2) + ".")
		if blaze.is_empty():
			return []
		for fx in blaze[0]["effects"]:
			if not (fx["params"] as Dictionary).has("n"):
				return []
			fx["params"]["n"] = {"expr": "SELF_COUNTERS", "name": "age", "mult": 2, "add": -2}
		return blaze
	return []
