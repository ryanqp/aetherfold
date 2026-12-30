extends RefCounted
## One-of-a-kind sentences, amounts and lines, asked by HemWords after its own: targets in two different places ("target creatures from the
## battlefield and/or creature cards from graveyards"), prices with two ways to pay ("pay {1} or 1 life"), choices every player makes ("each
## player chooses a creature type"), things done to whatever a cost used up.
##
## What it writes is done by engine/abilities/nook_effects.gd. No class_name: preload it (HemWords.NookWords).


const BrimWords = preload("res://engine/cards/brim_words.gd")


static func _m(pattern: String, text: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(text)


static func _add(r: OracleIr, kind: String, params: Dictionary) -> bool:
	r._effects.append({"kind": kind, "params": params})
	return true


static func _things(r: OracleIr, words: String) -> Dictionary:
	var q := OracleIr.LateWords._things(r, words)
	return q if OracleIr.words_known(q) else {}


static func _last(r: OracleIr, kind: String) -> Dictionary:
	return r._effects[-1]["params"] if not r._effects.is_empty() and str(r._effects[-1]["kind"]) == kind else {}


static func sentence(r: OracleIr, s: String) -> bool:
	return _pays(r, s) or _aims(r, s) or _held(r, s) or _sums(r, s) or _many(r, s) or _each_picks(r, s) or _own(r, s) or BrimWords.sentence(r, s)


# --- Prices -------------------------------------------------------------------------------------------------

static func _pays(r: OracleIr, s: String) -> bool:
	## "That player may pay {1} or 1 life.", "target opponent may sacrifice a creature or pay 3 life"
	var m := _m("^(that player|target opponent) may (?:pay ((?:\\{[^}]+\\})+) or (\\d+) life|sacrifice an? ([a-z ]+?) or pay (\\d+) life)$", s)
	if m != null:
		var who := "TRIGGER_PLAYER"
		if m.get_string(1).to_lower() == "target opponent":
			var foe := r._target("target opponent")
			if foe < 0:
				return false
			who = "TARGET_%d" % foe
		elif not r._targets.is_empty():
			return false
		var ways: Array = []
		if m.get_string(2) != "":
			ways = [{"kind": "mana", "cost": m.get_string(2)}, {"kind": "life", "n": int(m.get_string(3))}]
		else:
			var q := _things(r, m.get_string(4))
			if q.is_empty():
				return false
			ways = [{"kind": "sacrifice", "n": 1, "query": q}, {"kind": "life", "n": int(m.get_string(5))}]
		return _add(r, "PAY_OPTIONAL", {"cost": "", "link": "paid_%d" % (r._effects.size() + 1), "who": who, "costs": ways, "prompt": "Pay? (or decline)"})
	## (what follows such a price)
	m = _m("^if (?:they|that player) (don't|do), (.+)$", s)
	if m != null and _last(r, "PAY_OPTIONAL").has("costs") and _last(r, "PAY_OPTIONAL").has("prompt"):
		var link := str(_last(r, "PAY_OPTIONAL")["link"])
		var e0 := r._effects.size()
		if not r._clause(m.get_string(2)) or r._effects.size() == e0:
			return false
		for i in range(e0, r._effects.size()):
			(r._effects[i]["params"] as Dictionary)["if_not_link" if m.get_string(1).to_lower() == "don't" else "if_link"] = link
		return true
	## "Destroy target creature unless its controller pays life equal to its toughness."
	if _m("^destroy target creature unless its controller pays life equal to its toughness$", s) != null:
		var slot := r._target("target creature")
		var tough: Variant = r._amount_phrase("that creature's toughness") if slot >= 0 else null
		if tough == null:
			return false
		var way := "paid_%d" % (r._effects.size() + 1)
		return _add(r, "PAY_OPTIONAL", {"link": way, "who": "CONTROLLER_OF_TARGET_%d" % slot, "cost": "", "life": tough}) and _add(r, "DESTROY", {"target": slot, "if_not_link": way})
	## "Counter that spell unless its controller discards a card."
	if _m("^counter that spell unless its controller discards a card$", s) != null and r._event_on in ["BECOMES_TARGET", "EV_TARGET"]:
		var got := "paid_%d" % (r._effects.size() + 1)
		return _add(r, "PAY_OPTIONAL", {"link": got, "who": "TRIGGER_PLAYER", "cost": "", "costs": [{"kind": "discard", "n": 1, "query": {}}]}) \
			and _add(r, "COUNTER_SPELL", {"trigger_spell": true, "if_not_link": got})
	## "If it deals damage to you this way, tap it.": after "~ deals 3 damage to you unless you discard a card"
	if _m("^if it deals damage to you this way, tap it$", s) != null and _last(r, "DEAL_DAMAGE").has("if_not_link"):
		return _add(r, "TAP", {"self": true, "if_not_link": str(_last(r, "DEAL_DAMAGE")["if_not_link"]), "if_cond": {"done": {"expr": "DAMAGE_DEALT"}, "min": 1}})
	## "You may pay {X}, where X is less than or equal to the amount of life you gained."
	if _m("^you may pay \\{X\\}, where X is less than or equal to the amount of life you gained$", s) != null and r._event_on in ["EV_LIFE_GAINED", "LIFE_GAINED"]:
		if not r._clause("you may pay {X}") or _last(r, "PAY_OPTIONAL").is_empty():
			return false
		_last(r, "PAY_OPTIONAL")["x_max"] = {"expr": "EVENT_AMOUNT"}
		return true
	## "Exile ~ and target creature unless that creature's controller pays {2}.": from the graveyard
	m = _m("^exile ~ and target creature unless that creature's controller pays ((?:\\{[^}]+\\})+)$", s)
	if m != null:
		var at := r._target("target creature")
		var fee := "paid_%d" % (r._effects.size() + 1)
		return at >= 0 and _add(r, "PAY_OPTIONAL", {"link": fee, "who": "CONTROLLER_OF_TARGET_%d" % at, "cost": m.get_string(1)}) \
			and _add(r, "MOVE_SELF", {"to": "EXILE", "if_not_link": fee}) and _add(r, "MOVE_ZONE", {"target": at, "to": "EXILE", "if_not_link": fee})
	## "Pay any amount of life. Target opponent reveals that many cards from their hand.": none is an amount
	if _m("^pay any amount of life$", s) != null and r._effects.is_empty():
		return _add(r, "PAY_ANY", {"what": "LIFE", "link": "paid_nook"})
	## "Discard two cards unless you discard an instant or sorcery card or a creature card with flying."
	m = _m("^discard (a|two|three) cards? unless you discard an? (.+?) card or an? (.+?) card(?: with ([a-z ]+))?$", s)
	if m != null:
		var one: Variant = r._card_filter(m.get_string(2))
		var two: Variant = r._card_filter(m.get_string(3))
		if not one is Dictionary or not two is Dictionary or not OracleIr.words_known(one) or not OracleIr.words_known(two):
			return false
		if m.get_string(4) != "":
			var has := r._keywords(m.get_string(4))
			if has.size() != 1:
				return false
			two = (two as Dictionary).merged({"keyword": str(has[0])})
		var gave := "paid_%d" % (r._effects.size() + 1)
		return _add(r, "PAY_OPTIONAL", {"link": gave, "who": "CONTROLLER", "cost": "", "costs": [{"kind": "discard", "n": 1, "query": {"any": [one, two]}}]}) \
			and _add(r, "DISCARD", {"n": maxi(1, OracleIr._num(m.get_string(1))), "who": "CONTROLLER", "if_not_link": gave})
	return false


# --- What it's aimed at ---------------------------------------------------------------------------------------

## The slots added since `from` may just as well be aimed at the cards `other` describes.
static func _or_there(r: OracleIr, from: int, other: Dictionary) -> bool:
	if r._targets.size() <= from:
		return false
	for i in range(from, r._targets.size()):
		var slot: Dictionary = r._targets[i]
		slot["either"] = [{"kind": slot["kind"], "query": (slot.get("query", {}) as Dictionary).duplicate(true)}, other.duplicate(true)]
		if bool(slot.get("any_spell", false)):
			slot["either"][0]["any_spell"] = true
	return true


static func _aims(r: OracleIr, s: String) -> bool:
	var t0 := r._targets.size()
	## "Exile up to three other target creatures from the battlefield and/or creature cards from graveyards."
	var m := _m("^(.+? target creatures) from the battlefield and/or creature cards from graveyards$", s)
	if m != null:
		var plain := m.get_string(1).replace(" other target ", " target ")
		if not r._clause(plain) and not r._target_group(plain + ".", OracleIr._GROUP_FREE):
			return false
		if m.get_string(1).contains(" other target "):
			for i in range(t0, r._targets.size()):
				(r._targets[i]["query"] as Dictionary)["other"] = true
		return _or_there(r, t0, {"kind": "CARD_IN_ZONE", "query": {"zone": "GRAVEYARD", "type": "creature", "any_owner": true}})
	## "Choose target artifact card in a graveyard or artifact on the battlefield."
	m = _m("^choose target (artifact|creature|permanent|enchantment|land) card in a graveyard or \\1 on the battlefield$", s)
	if m != null:
		var kind := m.get_string(1).to_lower()
		var slot := r._target("target " + kind)
		return slot >= 0 and _or_there(r, t0, {"kind": "CARD_IN_ZONE", "query": {"zone": "GRAVEYARD", "type": kind, "any_owner": true}})
	## "Return target instant or sorcery card from your graveyard or exiled card with flashback you own to your hand."
	if _m("^return target instant or sorcery card from your graveyard or exiled card with flashback you own to your hand$", s) != null:
		return r._add_target("CARD_IN_ZONE", {"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER", "type_any": ["instant", "sorcery"]}) == t0 \
			and _or_there(r, t0, {"kind": "CARD_IN_ZONE", "query": {"zone": "EXILE", "own": true, "keyword": "Flashback", "face_up": true}}) \
			and _add(r, "MOVE_CARD", {"target": t0, "to": "HAND"})
	## "The owner of target spell, nonland permanent, or card in a graveyard puts it on their choice of the top or bottom of their library."
	m = _m("^the owner of target spell, nonland permanent, or card in a graveyard (puts it on their choice of the top or bottom of their library)$", s)
	if m != null:
		return r._clause("the owner of target spell or nonland permanent " + m.get_string(1)) \
			and _or_there(r, t0, {"kind": "CARD_IN_ZONE", "query": {"zone": "GRAVEYARD", "any_owner": true}})
	## "Choose target creature, then choose another target creature for each time ~ was kicked. Put X +1/+1 counters on each of them."
	if _m("^choose target creature, then choose another target creature for each time ~ was kicked$", s) != null:
		var one := r._target("target creature")
		if one < 0:
			return false
		(r._targets[one] as Dictionary)["times"] = {"expr": "TIMES_KICKED", "add": 1}
		return true
	m = _m("^put (\\w+) (\\S+) counters on each of them$", s)
	if m != null and r._targets.size() == 1 and (r._targets[0] as Dictionary).has("times"):
		var many: Variant = {"expr": "X"} if m.get_string(1).to_lower() == "x" else OracleIr._num(m.get_string(1))
		return _add(r, "PUT_COUNTER", {"name": m.get_string(2), "n": many, "target": 0, "each_target": 0})
	## "Exile X target cards from target player's graveyard."
	m = _m("^exile (x|up to x|up to (?:two|three|four)|two|three) target cards from target (player|opponent)'s graveyard$", s)
	if m != null:
		var who := r._add_target("PLAYER", {"opponent": true} if m.get_string(2).to_lower() == "opponent" else {})
		var cards := r._add_target("CARD_IN_ZONE", {"zone": "GRAVEYARD", "any_owner": true})
		if who < 0 or cards < 0:
			return false
		var how := m.get_string(1).to_lower()
		var slot2: Dictionary = r._targets[cards]
		slot2["relation"] = "YARD_OF_TARGET"
		slot2["times"] = {"expr": "X"} if how.ends_with("x") else OracleIr._num(how.trim_prefix("up to "))
		if how.begins_with("up to "):
			slot2["optional"] = true
		return _add(r, "MOVE_ZONE", {"target": cards, "to": "EXILE", "each_target": cards, "tally": "hem_yard"})
	m = _m("^for each card exiled this way, that player loses (\\d+) life and you gain (\\d+) life$", s)
	if m != null and str(_last(r, "MOVE_ZONE").get("tally", "")) == "hem_yard":
		var n := {"expr": "TALLY", "key": "hem_yard"}
		return _add(r, "LOSE_LIFE", {"n": _times(n, int(m.get_string(1))), "who": "TARGET_%d" % t0 if t0 == 0 else "TARGET_%d" % (int(_last(r, "MOVE_ZONE")["target"]) - 1)}) \
			and _add(r, "GAIN_LIFE", {"n": _times(n, int(m.get_string(2)))})
	## "Gain control of up to two target creatures with total mana value 6 or less for as long as ~ remains on the battlefield."
	m = _m("^gain control of up to (two|three) target creatures with total mana value (\\d+) or less for as long as ~ remains on the battlefield$", s)
	if m != null:
		var at := r._target("target creature")
		if at < 0:
			return false
		(r._targets[at] as Dictionary).merge({"times": OracleIr._num(m.get_string(1)), "optional": true, "total": {"stat": "mv", "max": int(m.get_string(2))}})
		return _add(r, "GAIN_CONTROL", {"target": at, "each_target": at, "duration": {"while": "SOURCE"}})
	## "~ and that creature are goaded for as long as you control ~."
	if _m("^~ and that creature are goaded for as long as you control ~$", s) != null and r._targets.size() == 1:
		return _add(r, "PUMP", {"self": true, "keywords": ["Goaded"], "duration": {"while": "CONTROL"}}) and _add(r, "PUMP", {"target": 0, "keywords": ["Goaded"], "duration": {"while": "CONTROL"}})
	## "Exile target creature or enchantment you don't control until target enchantment you control leaves the battlefield."
	m = _m("^exile (target .+?) until (target .+?) leaves the battlefield$", s)
	if m != null:
		var gone := r._target(m.get_string(1))
		var keeper := r._target(m.get_string(2))
		return gone >= 0 and keeper >= 0 and _add(r, "EXILE_UNTIL_LEAVES", {"target": gone, "keeper": keeper})
	## "Exchange life totals ..." only when they're close
	m = _m("^if the difference between your life total and target player's life total is (\\d+) or less, exchange life totals with that player$", s)
	if m != null:
		var them := r._target("target player")
		return them >= 0 and _add(r, "EXCHANGE_LIFE", {"target": them, "if_cond": {"done": {"expr": "DIFF", "a": {"expr": "LIFE"},
			"b": {"expr": "OF_SEAT", "who": "TARGET_%d" % them, "n": {"expr": "LIFE"}}}, "max": int(m.get_string(1))}})
	## "Counter target spell if it has the same name as that card.": the card the cost used
	if _m("^counter target spell if it has the same name as that card$", s) != null and not r._is_spell:
		var spell := r._add_target("SPELL_ON_STACK", {})
		return spell >= 0 and _add(r, "COUNTER_SPELL", {"target": spell, "if_target_matches": {"target": spell, "query": {"same_name_as": "PAID"}, "spell": true}})
	return false


## Whose creature it is, how long it lasts
static func _held(r: OracleIr, s: String) -> bool:
	## "Gain control of target creature whose controller controls an Island for as long as you control ~ and ~ remains tapped."
	var m := _m("^(gain control of target creature) whose controller controls an? ([A-Z][a-z]+)( for as long as .+)$", s)
	if m != null and SubtypeDb.canonical(m.get_string(2)) != "":
		var t0 := r._targets.size()
		if not r._clause(m.get_string(1) + m.get_string(3)) or r._targets.size() != t0 + 1:
			return false
		(r._targets[t0]["query"] as Dictionary)["seat_has"] = {"query": {"subtype": SubtypeDb.canonical(m.get_string(2))}, "min": 1}
		return true
	## "Target creature gets -X/-X until end of turn, where X is 7 minus the number of cards in that creature's controller's hand."
	m = _m("^target creature gets -X/-X until end of turn, where X is (\\d+) minus the number of cards in that creature's controller's hand$", s)
	if m != null:
		var at := r._target("target creature")
		var less := {"expr": "MAX", "of": [0, {"expr": "MINUS", "of": [int(m.get_string(1)), {"expr": "OF_SEAT", "who": "CONTROLLER_OF_TARGET_%d" % at, "n": {"query": {"zone": "HAND"}}}]}], "memo": "x_held", "mult": -1}
		return at >= 0 and _add(r, "PUMP", {"target": at, "power": less, "toughness": less.duplicate(true), "keywords": [], "duration": "END_OF_TURN"})
	## "Sacrifice a permanent other than that creature or ~." (that creature: the one ~ is on)
	m = _m("^(you may )?sacrifice a permanent other than that creature or ~$", s)
	if m != null and r._host_event:
		if not r._try(m.get_string(1) + "sacrifice another permanent"):
			return false
		var asked: Dictionary = (r._effects[-1] as Dictionary)["params"]
		var what: Dictionary = asked["opt_cost"] if asked.get("opt_cost") is Dictionary else asked
		what["query"] = ((what.get("query") if what.get("query") is Dictionary else {}) as Dictionary).merged({"not_host": true})
		return true
	## "Tap all creatures that blocked ~ this turn. They don't untap during their controller's next untap step."
	if _m("^they don't untap during their controllers?'s?'? next untap steps?$", s) != null and str(_last(r, "DO_SOME").get("act", "")) == "TAP" and bool(_last(r, "DO_SOME").get("must", false)):
		return _add(r, "FREEZE", {"each": (_last(r, "DO_SOME")["query"] as Dictionary).duplicate(true)})
	## "Gain control of target creature that player controls for as long as they're the monarch."
	m = _m("^(gain control of target creature that player controls) for as long as they're the monarch$", s)
	if m != null:
		if not r._clause(m.get_string(1)) or _last(r, "GAIN_CONTROL").is_empty():
			return false
		_last(r, "GAIN_CONTROL")["duration"] = {"while": "MONARCH"}
		return true
	## "Gain control of those permanents.": what the spell the event is about targets
	m = _m("^gain control of those (permanents|creatures)$", s)
	if m != null and r._event_on == "SPELL_CAST" and r._targets.is_empty():
		return _add(r, "GAIN_CONTROL", {"each": {"type": "creature", "aimed": true} if m.get_string(1).to_lower() == "creatures" else {"permanent": true, "aimed": true}})
	## "You have no maximum hand size for as long as you control ~."
	if _m("^you have no maximum hand size for as long as you control ~$", s) != null:
		return _add(r, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": [], "grant_text": "You have no maximum hand size.", "duration": {"while": "CONTROL"}})
	## "If it's paired with a creature, that creature also gets +2/+2 until end of turn."
	m = _m("^if it's paired with a creature, that creature also gets \\+(\\d+)/\\+(\\d+) until end of turn$", s)
	if m != null and r._targets.size() == 1:
		return _add(r, "MATE_TOO", {"target": 0, "power": int(m.get_string(1)), "toughness": int(m.get_string(2))})
	## "Until end of turn, ~ can be the target of spells and abilities controlled by target player as though it didn't have shroud."
	if _m("^until end of turn, ~ can be the target of spells and abilities controlled by target player as though it didn't have shroud$", s) != null:
		var whom := r._target("target player")
		return whom >= 0 and _add(r, "OPEN_TO", {"target": whom})
	## "@'s controller sacrifices it and draws a card." (on the creature an Aura gives this to)
	m = _m("^@(\\d*)'s controller sacrifices it and draws a card$", s)
	if m != null:
		return _add(r, "GIVER_GONE", {"obj": int(m.get_string(1)), "draw": 1})
	## "Sacrifice ~ and attach @ to a creature or land you control."
	m = _m("^sacrifice ~ and attach @(\\d*) to an? ([a-z ]+? you control)$", s)
	if m != null:
		var on := _things(r, m.get_string(2))
		return not on.is_empty() and _add(r, "SACRIFICE", {"self": true}) and _add(r, "GIVER_HOPS", {"obj": int(m.get_string(1)), "query": on})
	## "Return from your graveyard to the battlefield any number of target creature cards that each have a different mana value X or less."
	if _m("^return from your graveyard to the battlefield any number of target creature cards that each have a different mana value X or less$", s) != null:
		var t1 := r._targets.size()
		if not r._target_group("Return any number of target creature cards with different mana values from your graveyard to the battlefield.", OracleIr._GROUP_FREE) or r._targets.size() == t1:
			return false
		for i in range(t1, r._targets.size()):
			(r._targets[i]["query"] as Dictionary)["limits"] = {"mv_max": {"expr": "X"}}
		return true
	return false


## "If ~ would enter, sacrifice a Swamp instead. If you do, put ~ onto the battlefield. If you don't, put it into its owner's graveyard."
static func _toll(t: String) -> Array:
	var m := _m("^if ~ would enter, (you may )?(sacrifice|discard) (an?|two|three) (.+?) instead\\. if you do, put ~ onto the battlefield\\. if you don't, put it into its owner's graveyard$", t)
	if m == null:
		return []
	var r := OracleIr.new()
	var act := m.get_string(2).to_upper()
	var q: Variant = _things(r, OracleIr.MoreWords.singular(m.get_string(4))) if act == "SACRIFICE" else r._card_filter(m.get_string(4).trim_suffix("s").trim_suffix(" card"))
	if not q is Dictionary or (q as Dictionary).is_empty() or not OracleIr.words_known(q):
		return []
	return [OracleIr._st({"scope": "NONE", "enter_toll": {"act": act, "n": maxi(1, OracleIr._num(m.get_string(3))), "query": q, "may": m.get_string(1) != ""}})]


static func _times(n: Dictionary, by: int) -> Variant:
	return n.duplicate() if by == 1 else n.merged({"mult": by})


# --- Amounts of something ------------------------------------------------------------------------------------------

static func _sums(r: OracleIr, s: String) -> bool:
	## "For each counter removed this way, ~ gets +1/+0 until end of turn."
	var m := _m("^for each counter removed this way, ~ gets \\+(\\d)/\\+(\\d) until end of turn$", s)
	if m != null:
		var n := {"expr": "COUNTERS_REMOVED"}
		return _add(r, "PUMP", {"self": true, "power": _times(n, int(m.get_string(1))) if m.get_string(1) != "0" else 0, "toughness": _times(n, int(m.get_string(2))) if m.get_string(2) != "0" else 0,
			"keywords": [], "duration": "END_OF_TURN"})
	## "Its owner draws that many cards and each other player loses that much life.": as many as it had counters
	m = _m("^its owner draws that many cards and each other player loses that much life$", s)
	if m != null and r._self_it:
		var had := {"expr": "SELF_COUNTERS", "name": "-1/-1"}
		return _add(r, "DRAW", {"n": had, "who": "SOURCE_OWNER"}) and _add(r, "LOSE_LIFE", {"n": had.duplicate(), "who": "NOT_OWNER"})
	## "The active player adds {C}{C} for each of your opponents who lost life this turn."
	m = _m("^the active player adds ((?:\\{[WUBRGC]\\})+) for each of your opponents who lost life this turn$", s)
	if m != null:
		var times: Variant = r._count_expr("opponents who lost life this turn")
		return times != null and _add(r, "ADD_MANA", {"mana": m.get_string(1), "times": times, "who": "TRIGGER_PLAYER"})
	## "That player reveals that many cards from their hand. You choose one of them and exile it."
	m = _m("^target opponent reveals that many cards from their hand$", s)
	if m != null:
		var paid: Variant = {"expr": "PICKED_NUMBER"} if not _last(r, "PAY_ANY").is_empty() else r._amount_phrase("the amount of life paid this way")
		if paid == null:
			paid = r._amount_phrase("that much")
		var foe := r._target("target opponent")
		return paid != null and foe >= 0 and _add(r, "SHOW_SOME_DISCARD", {"who": "TARGET_%d" % foe, "n": paid, "exile": true})
	if _m("^you choose one of them and exile it$", s) != null and bool(_last(r, "SHOW_SOME_DISCARD").get("exile", false)):
		return true
	## "~'s base toughness becomes equal to 1 plus the number of creature cards in your graveyard."
	m = _m("^~'s base (power|toughness) becomes equal to (?:(\\d+) plus )?(.+)$", s)
	if m != null:
		var stat: Variant = r._amount_phrase(m.get_string(3))
		if stat == null or not stat is Dictionary:
			return false
		if m.get_string(2) != "":
			stat = {"expr": "SUM", "of": [int(m.get_string(2)), stat]}
		return _add(r, "SET_BASE", {"stat": m.get_string(1).to_lower(), "n": stat})
	## "Until end of turn, target creature becomes a green and blue Fractal with base power and toughness each equal to X plus 1."
	m = _m("^(until end of turn, target creature becomes .+? with base power and toughness) each equal to X plus (\\d+)$", s)
	if m != null:
		if not r._clause(m.get_string(1) + " 7/7") or not _last(r, "PUMP").has("base_pt"):
			return false
		_last(r, "PUMP")["base_pt"] = [{"expr": "X", "add": int(m.get_string(2))}, {"expr": "X", "add": int(m.get_string(2))}]
		return true
	return false


# --- Groups ---------------------------------------------------------------------------------------------------------

static func _many(r: OracleIr, s: String) -> bool:
	## "Flip a coin for each creature that isn't a Demon, Devil, or Imp. Destroy each creature whose coin comes up tails."
	var m := _m("^flip a coin for each creature(?: that isn't an? ([A-Z][a-z]+(?:, [A-Z][a-z]+)*,? or [A-Z][a-z]+))?$", s)
	if m != null:
		var q := {"type": "creature"}
		if m.get_string(1) != "":
			var kinds: Array = []
			for w in m.get_string(1).replace(", or ", ", ").replace(" or ", ", ").split(", "):
				if SubtypeDb.canonical(str(w)) == "":
					return false
				kinds.append(SubtypeDb.canonical(str(w)))
			q["none"] = [{"subtype_any": kinds}]
		return _add(r, "FLIP_EACH", {"query": q})
	if _m("^destroy each creature whose coin comes up tails$", s) != null and not _last(r, "FLIP_EACH").is_empty():
		_last(r, "FLIP_EACH")["lose"] = "DESTROY"
		return true
	## "Choose up to X creatures and/or planeswalkers you control, where X is the number of times ~ was kicked. Those permanents phase out.",
	## "choose any number of permanents you control that had a counter put on them this way. Those permanents phase out"
	m = _m("^choose (?:up to X (.+?), where X is the number of times ~ was kicked|any number of permanents you control that had a counter put on them this way)$", s)
	if m != null:
		var p := {"act": "PICK", "who": "CONTROLLER"}
		if m.get_string(1) != "":
			var those := _things(r, m.get_string(1))
			if those.is_empty():
				return false
			p.merge({"query": those, "n": {"expr": "TIMES_KICKED"}})
		elif not _last(r, "PROLIFERATE").is_empty() or (not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "PROLIFERATE"):
			p.merge({"query": {"controller": "SOURCE_CONTROLLER", "cards": "PROLIFERATED"}, "any": true})
		else:
			return false
		return _add(r, "DO_SOME", p)
	if _m("^those permanents phase out$", s) != null and str(_last(r, "DO_SOME").get("act", "")) == "PICK":
		_last(r, "DO_SOME")["act"] = "PHASE_OUT"
		return true
	## "Then goad each creature that had a double strike counter put on it this way."
	m = _m("^goad each creature that had an? (.+?) counter put on it this way$", s)
	if m != null and str(_last(r, "PUT_COUNTER").get("name", "")) == m.get_string(1):
		var on := {}
		for k in ["target", "each", "each_target"]:
			if _last(r, "PUT_COUNTER").has(k):
				on[k] = _last(r, "PUT_COUNTER")[k]
		return not on.is_empty() and _add(r, "GOAD", on.duplicate(true))
	## "For each non-Saga permanent, choose a counter on it. You may put an additional counter of that kind on that permanent."
	m = _m("^for each non-?saga permanent, choose a counter on it$", s)
	if m != null:
		return _add(r, "ONE_MORE", {"each": {"permanent": true, "none": [{"subtype": "Saga"}]}, "may": true})
	if _m("^you may put an additional counter of that kind on that permanent$", s) != null and _last(r, "ONE_MORE").has("each"):
		return true
	## "Each player who sacrificed a creature this way draws two cards.": after "you and that player each sacrifice a creature"
	m = _m("^each player who sacrificed an? [a-z]+ this way draws (a|two|three) cards?$", s)
	if m != null and r._effects.size() >= 2 and str(r._effects[-1]["kind"]) == "SACRIFICE" and str(r._effects[-2]["kind"]) == "SACRIFICE":
		var pair: Array = [r._effects[-2], r._effects[-1]]
		if pair.any(func(f: Dictionary) -> bool: return (f["params"] as Dictionary).has("did_link")):
			return false
		var n := maxi(1, OracleIr._num(m.get_string(1)))
		for f in pair:
			var link := "did_%s" % str(f["params"]["who"]).to_lower()
			f["params"]["did_link"] = link
			_add(r, "DRAW", {"n": n, "who": str(f["params"]["who"]), "if_link": link})
		return true
	## "Look at each face-down creature that's attacking or blocking."
	if _m("^look at each face-down creature that's attacking or blocking$", s) != null:
		return _add(r, "LOOK_AT_FACE", {"each": {"type": "creature", "face_down": true, "in_combat": true}})
	## "Creatures your opponents control lose hexproof and shroud and can't have hexproof or shroud."
	m = _m("^until end of turn, (.+? lose (.+?)) and can't have .+$", s)
	if m != null:
		if not r._clause(m.get_string(1) + " until end of turn") or not _last(r, "PUMP").has("lose_keywords"):
			return false
		_last(r, "PUMP")["cant_have"] = (_last(r, "PUMP")["lose_keywords"] as Array).duplicate()
		return true
	## "That player discards all nonland cards with the same name as another card in their hand."
	if _m("^that player discards all nonland cards with the same name as another card in their hand$", s) != null and r._last_slot(range(r._targets.size()), ["PLAYER"]) >= 0:
		return _add(r, "DO_SOME", {"act": "DISCARD", "zone": "HAND", "query": {"none": [{"type": "land"}], "twin_held": true}, "any": true, "must": true,
			"who": "TARGET_%d" % r._last_slot(range(r._targets.size()), ["PLAYER"])})
	## "Each opponent chooses a permanent they control that shares a card type with the sacrificed permanent and sacrifices it."
	if _m("^each opponent chooses a permanent they control that shares a card type with the sacrificed permanent and sacrifices it$", s) != null:
		return _add(r, "SACRIFICE", {"n": 1, "who": "EACH_OPPONENT", "query": {"permanent": true, "like_paid": true}})
	## "Each other creature that's attacking one of your opponents gets +1/+1 until end of turn.": besides the enchanted one
	m = _m("^each other creature that's attacking one of your opponents gets \\+(\\d+)/\\+(\\d+) until end of turn$", s)
	if m != null:
		return _add(r, "PUMP", {"each": {"type": "creature", "not_host": true, "attacking": true, "attacks": "OPPONENT"}, "power": int(m.get_string(1)), "toughness": int(m.get_string(2)),
			"keywords": [], "duration": "END_OF_TURN"})
	## "It deals 4 damage to each creature blocking it.": what became blocked and was sacrificed
	m = _m("^it deals (\\d+) damage to each creature blocking it$", s)
	if m != null and r._event_on == "BECOMES_BLOCKED" and not r._self_it:
		return _add(r, "FOES_IN_BLOCK", {"n": int(m.get_string(1))})
	## "Exile all creatures except those that share a creature type with a creature that convoked ~, all artifacts, and all enchantments."
	if _m("^exile all creatures except those that share a creature type with a creature that convoked ~, all artifacts, and all enchantments$", s) != null:
		return _add(r, "DUST", {})
	## "For each player, ~ deals damage to that player and each creature that player controls equal to the number of creatures they control."
	if _m("^for each player, ~ deals damage to that player and each creature that player controls equal to the number of creatures they control$", s) != null:
		return _add(r, "INCITE", {})
	## "Exile all creature cards from target player's graveyard in a face-down pile, shuffle that pile, then manifest those cards."
	if _m("^exile all creature cards from target player's graveyard in a face-down pile, shuffle that pile, then manifest those cards$", s) != null:
		var yard := r._target("target player")
		return yard >= 0 and _add(r, "MANIFEST_YARD", {"target": yard, "query": {"type": "creature"}})
	## "They gain decayed.": the cards that were just put onto the battlefield
	m = _m("^they gain ([a-z ]+)$", s)
	if m != null and str(_last(r, "EXILED_REST").get("to", "")) == "BATTLEFIELD":
		var kws := r._keywords(m.get_string(1))
		if kws.is_empty():
			return false
		_last(r, "EXILED_REST")["tally"] = "landed"
		return _add(r, "PUMP", {"each": {"landed": "landed"}, "keywords": Array(kws), "duration": "PERMANENT"})
	return false


## Choices each player makes first, and what comes of them all together.
static func _each_picks(r: OracleIr, s: String) -> bool:
	var m := _m("^each player chooses a (creature type|color)$", s)
	if m != null:
		return _add(r, "SEATS_NAME", {"what": "TYPE" if m.get_string(1).to_lower() == "creature type" else "COLOR"})
	if _m("^destroy all creatures that aren't of a type chosen this way$", s) != null and str(_last(r, "SEATS_NAME").get("what", "")) == "TYPE":
		return _add(r, "DESTROY_ALL", {"query": {"type": "creature", "unnamed_type": true}})
	if _m("^exile each permanent unless it's colorless or it's only the color its controller chose$", s) != null and str(_last(r, "SEATS_NAME").get("what", "")) == "COLOR":
		return _add(r, "EXILE_ALL", {"query": {"permanent": true, "off_color": true}})
	if _m("^each player chooses a creature type and returns any number of cards of that type from their graveyard to their hand$", s) != null:
		return _add(r, "SEATS_NAME", {"what": "TYPE", "yard": true}) and _add(r, "DO_SOME", {"act": "HAND", "zone": "GRAVEYARD", "query": {"seat_type": true}, "any": true, "who": "EACH_PLAYER"})
	return false


# --- What only one card says ------------------------------------------------------------------------------------------

static func _own(r: OracleIr, s: String) -> bool:
	## "You may cast your commander from the command zone without paying its mana cost."
	if _m("^you may cast (?:your commander|a commander you own) from the command zone without paying its mana cost$", s) != null:
		return _add(r, "FREE_COMMANDER", {})
	## "Choose a suspended card you own and remove that many time counters from it."
	var m := _m("^choose a suspended card you own and remove (that many|\\w+) time counters? from it$", s)
	if m != null:
		var n: Variant = {"expr": "EVENT_AMOUNT"} if m.get_string(1).to_lower() == "that many" else OracleIr._num(m.get_string(1))
		return (not n is Dictionary or r._amount_event) and _add(r, "HURRY", {"n": n})
	## "Target opponent chooses one of the top two cards of your graveyard. Exile that card and put the other one into your hand."
	if _m("^target opponent chooses one of the top two cards of your graveyard$", s) != null:
		var foe := r._target("target opponent")
		return foe >= 0 and _add(r, "FOE_SPLITS", {"who": "TARGET_%d" % foe})
	if _m("^exile that card and put the other one into your hand$", s) != null and not _last(r, "FOE_SPLITS").is_empty():
		return true
	## "Its controller may draw a card if its power is greater than each other creature's power."
	if _m("^its controller may draw a card if its power is greater than each other creature's power$", s) != null and r._other_it:
		return _add(r, "AS_PLAYERS", {"who": "TRIGGER_PLAYER", "link": "seat_%d" % (r._effects.size() + 1), "do": [{"kind": "DRAW", "params": {"n": 1, "as_seat": true}}], "may": true,
			"prompt": "Draw a card?", "bot": true, "if_cond": {"of_trigger": {"is": {"strongest": true}}}})
	## "That player chooses up to two creatures they control, then sacrifices the rest."
	m = _m("^that player chooses up to (one|two|three) ([a-z ]+?) they control, then sacrifices the rest$", s)
	if m != null:
		var kept := _things(r, m.get_string(2))
		return not kept.is_empty() and _add(r, "AS_PLAYERS", {"who": "TRIGGER_PLAYER", "do": [{"kind": "SACRIFICE", "params": {"n": {"query": kept.merged({"controller": "SOURCE_CONTROLLER"}, true),
			"add": -OracleIr._num(m.get_string(1))}, "who": "CONTROLLER", "query": kept, "as_seat": true}}]})
	## "That permanent's controller or that player creates a 1/1 green Squirrel creature token."
	m = _m("^that permanent's controller or that player creates (.+)$", s)
	if m != null:
		return r._clause("its controller creates " + m.get_string(1))
	## "Return ~ from your graveyard to the battlefield face up or face down."
	if _m("^return ~ from your graveyard to the battlefield face up or face down$", s) != null:
		return _add(r, "BACK_EITHER_WAY", {})
	## "That player chooses an attacking creature. It gets +2/+0 until end of turn."
	if _m("^that player chooses an attacking creature$", s) != null and r._player_event:
		var slot := r._add_target("PERMANENT", {"type": "creature", "attacking": true})
		if slot < 0:
			return false
		(r._targets[slot] as Dictionary).merge({"chosen": true, "optional": true})
		return _add(r, "PICK_OBJECT", {"slot": slot, "query": {"type": "creature", "attacking": true}, "who": "TRIGGER_PLAYER"})
	## "Put one of them onto the battlefield.": of the cards the event is about ("whenever one or more creature cards are put into your graveyard")
	m = _m("^(?:(you may) )?(put one of them onto the battlefield|exile one of them from your graveyard)$", s)
	if m != null and r._event_on in ["CARD_TO_GY_ANY", "DISCARDED"]:
		return _add(r, "ONE_FROM_EVENT", {"to": "BATTLEFIELD" if m.get_string(2).to_lower().begins_with("put") else "EXILE", "may": m.get_string(1) != "", "link": "picked_%d" % (r._effects.size() + 1)})
	if _m("^if you do, you may cast it this turn$", s) != null and str(_last(r, "ONE_FROM_EVENT").get("to", "")) == "EXILE":
		return _add(r, "PERMIT", {"cards": "MOVED_ONE", "until": "TURN", "cast_only": true})
	## "Return that card from your graveyard to your hand.": what was just discarded
	if _m("^return that card from your graveyard to your hand$", s) != null and r._event_on == "DISCARDED":
		return _add(r, "MOVE_CARD", {"trigger_object": true, "to": "HAND"})
	## "You may have ~ deal damage to target player equal to the number of cards in that player's hand."
	m = _m("^you may have ~ deal (damage to target .+ equal to .+)$", s)
	if m != null:
		var e1 := r._effects.size()
		return r._clause("~ deals " + m.get_string(1)) and r._effects.size() == e1 + 1 and OracleIr.ExtraWords._may(r, "Deal the damage?")
	## "Put a +1/+1 counter on target creature or that creature gains banding, first strike, or trample."
	m = _m("^put an? (\\S+) counter on target creature or that creature gains ([a-z ,]+)$", s)
	if m != null:
		var kws := r._keywords(m.get_string(2).replace(", or ", ", ").replace(" or ", ", "))
		var it := r._target("target creature") if kws.size() > 1 else -1
		if it < 0:
			return false
		var link := "pick_%d" % (r._effects.size() + 1)
		var counter := "%s counter" % m.get_string(1)
		_add(r, "PICK_ONE", {"link": link, "prompt": "Choose what it gets.", "options": [counter] + Array(kws)})
		_add(r, "PUT_COUNTER", {"name": m.get_string(1), "n": 1, "target": it, "if_picked": {"link": link, "is": counter}})
		for kw in kws:
			_add(r, "PUMP", {"target": it, "power": 0, "toughness": 0, "keywords": [str(kw)], "duration": "PERMANENT", "if_picked": {"link": link, "is": str(kw)}})
		return true
	## "~ gains landwalk of each of the land types of the sacrificed land until end of turn."
	if _m("^target creature gains landwalk of each of the land types of the sacrificed land until end of turn$", s) != null:
		var on := r._target("target creature")
		return on >= 0 and _add(r, "WALKS", {"target": on})
	## "You may reselect which player or permanent target attacking creature is attacking."
	if _m("^you may reselect which player or permanent target attacking creature is attacking$", s) != null:
		var turned := r._target("target attacking creature")
		return turned >= 0 and _add(r, "RE_ATTACK", {"target": turned})
	## "Put one of each of those kinds of counters on up to one other target creature." / "They put the same number and kind of counters on ~."
	if r._event_on == "EV_COUNTERS":
		if _m("^put one of each of those kinds of counters on up to one other target creature$", s) != null:
			var also := r._target("up to one other target creature")
			return also >= 0 and _add(r, "PUT_COUNTER", {"name": "$event", "n": 1, "target": also})
		if _m("^they put the same number and kind of counters on ~$", s) != null:
			return _add(r, "PUT_COUNTER", {"name": "$event", "n": {"expr": "EVENT_AMOUNT"}, "self": true})
	## "Put two +1/+1 counters on that token."
	m = _m("^put (\\w+) (\\S+) counters? on that token$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0 and r._effects.any(func(f: Dictionary) -> bool: return str(f["kind"]) == "CREATE_TOKEN"):
		return _add(r, "PUT_COUNTER", {"name": m.get_string(2), "n": OracleIr._num(m.get_string(1)), "created": true})
	## "Draw a card and repeat this process.": the card belongs to the "if you do" as well
	m = _m("^(draw a card) and repeat this process$", s)
	if m != null:
		var link := ""
		for f in r._effects:
			if str(f["kind"]) == "MAY":
				link = str(f["params"]["link"])
		var cond: Dictionary = {} if r._effects.is_empty() else {"done": {"expr": "TALLY", "key": str((r._effects[-1]["params"] as Dictionary).get("tally", "")), "stat": "same card type"}, "min": 2}
		if link == "" and str((r._effects[-1]["params"] as Dictionary).get("tally", "")) == "":
			return false
		var gate := {"if_link": link} if link != "" else {"if_cond": cond}
		_add(r, "DRAW", {"n": 1}.merged(gate))
		return _add(r, "AGAIN", {"do": r._effects.duplicate(true)}.merged(gate.duplicate(true)))
	## "All creatures blocking ..." a token that enters blocking: "create a 1/1 white Cat Soldier creature token with vigilance that's blocking that creature"
	m = _m("^(create .+? creature token(?: with [a-z ]+)?) that's blocking (that creature|target attacking creature)$", s)
	if m != null:
		var at := r._target("target attacking creature") if m.get_string(2).to_lower().begins_with("target") else -1
		if at < 0 and not r._event_on in ["BLOCKS", "EV_BLOCK"]:
			return false
		return r._clause(m.get_string(1)) and _add(r, "JOIN_BLOCK", {"target": at} if at >= 0 else {"partner": true})
	return false


# --- Amounts, conditions, events ----------------------------------------------------------------------------------------

static func amount(r: OracleIr, p: String) -> Variant:
	var low := p.to_lower()
	if low in ["the amassed army's power", "the power of the army you amassed"]:
		return {"expr": "MADE_POWER"}
	if low == "the mana value of the returned creature":
		return {"expr": "RETURNED_MV"}
	## "(7 minus) the number of cards in that creature's controller's hand"
	var m := _m("^(?:(\\d+) minus )?the number of cards in that creature's controller's hand$", p)
	if m != null and r._last_slot(range(r._targets.size()), ["PERMANENT"]) >= 0:
		var held := {"expr": "OF_SEAT", "who": "CONTROLLER_OF_TARGET_%d" % r._last_slot(range(r._targets.size()), ["PERMANENT"]), "n": {"query": {"zone": "HAND"}}}
		return held if m.get_string(1) == "" else {"done": {"expr": "MINUS", "of": [int(m.get_string(1)), held]}, "min": 0}
	return BrimWords.amount(r, p)


static func count(_r: OracleIr, phrase: String) -> Variant:
	match phrase.to_lower():
		"curses attached to that player", "curses attached to them":
			return {"query": {"subtype": "Curse", "on_player": "TRIGGER_PLAYER"}}
		"permanent you control that you've put a counter on this turn", "permanents you control that you've put a counter on this turn", \
		"permanent you control that you've put one or more counters on this turn":
			return {"query": {"permanent": true, "controller": "SOURCE_CONTROLLER", "laid_turn": "*"}}
	return BrimWords.count(_r, phrase)


## (kinds of land besides the basic ones, CR 205.3i)
const ODD_LANDS := ["Cave", "Cloud", "Desert", "Gate", "Lair", "Locus", "Mine", "Planet", "Power-Plant", "Sphere", "Tower", "Town", "Urza's"]


static func condition(r: OracleIr, t: String) -> Dictionary:
	match t:
		"the discarded card was multicolored", "the sacrificed creature was multicolored", "the sacrificed permanent was multicolored":
			return {"paid_has": "MULTICOLORED"}
		"that land had a nonbasic land type":
			return {"any": ODD_LANDS.map(func(k: String) -> Dictionary: return {"paid_has": k})}
		"~'s additional cost was paid":
			return {"extra_paid": true}
		"they aren't attacking you":
			return {"none_attack_you": true}
		"you've done all four this turn", "you done all four this turn", "you have done all four this turn":
			return {"bent_all": true}
		"it's the declare attackers step":
			return {"step": "DECLARE_ATTACKERS"}
	var m := _m("^enchanted creature has ([a-z ]+)$", t)
	if m != null:
		var kws := r._keywords(m.get_string(1))
		return {"host_is": {"keyword": str(kws[0])}} if kws.size() == 1 else {}
	m = _m("^that spell targets (an? .+)$", t)
	if m != null and r._last_slot(range(r._targets.size()), ["SPELL_ON_STACK", "SPELL_OR_PERMANENT"]) >= 0:
		var aimed := _things(r, m.get_string(1).trim_prefix("a ").trim_prefix("an "))
		return {"spell_aims": {"slot": r._last_slot(range(r._targets.size()), ["SPELL_ON_STACK", "SPELL_OR_PERMANENT"]), "query": aimed}} if not aimed.is_empty() else {}
	return BrimWords.condition(r, t)


static func header(r: OracleIr, h: String) -> Dictionary:
	if _m("^(?:whenever )?~ blocks or becomes blocked by an equipped creature$", h) != null:
		return {"on": "BLOCKS", "also_on": ["BLOCKED_BY"], "about": "PARTNER", "vs_filter": {"type": "creature", "equipped": true}}
	## "Whenever that creature is dealt damage by an attacking creature this turn, you gain that much life."
	var hurt_by := _m("^(?:whenever )?~ is dealt damage by an? ([a-z ]+)$", h)
	if hurt_by != null:
		var dealer := _things(r, hurt_by.get_string(1))
		return {} if dealer.is_empty() else {"on": "DAMAGED", "by": dealer}
	if _m("^(?:whenever )?a permanent other than a basic land enters$", h) != null:
		return {"on": "ENTERS_BATTLEFIELD", "scope": "ANY", "filter": {"permanent": true, "none": [{"basic_land": true}]}}
	## "Whenever you waterbend, earthbend, firebend, or airbend"
	var m := _m("^(?:whenever )?you ((?:(?:water|earth|fire|air)bend(?:, or |, | or )?)+)$", h)
	if m != null:
		var ways: Array = []
		for w in ["water", "earth", "fire", "air"]:
			if m.get_string(1).to_lower().contains(w + "bend"):
				ways.append(w.to_upper() + "BENDS")
		return {"on": ways[0], "scope": "YOU"}.merged({"also_on": ways.slice(1)} if ways.size() > 1 else {})
	## "Whenever an opponent casts a spell other than the first spell they cast each turn"
	m = _m("^(?:whenever )?(enchanted player|an opponent|a player|you) casts? a spell other than (?:the first spell (?:they|you) cast|(?:their|your) first spell) each turn$", h)
	if m != null:
		return {"on": "SPELL_CAST", "filter": {"controller": {"enchanted player": "HOST", "an opponent": "OPPONENT", "a player": "ANY", "you": "SOURCE_CONTROLLER"}[m.get_string(1).to_lower()], "nth_min": 2}}
	if _m("^(?:whenever )?enchanted player copies a spell$", h) != null:
		return {"on": "EV_COPIED", "who": "HOST"}
	## "Whenever a player or permanent becomes the target of an ability you control"
	if _m("^(?:whenever )?a player or permanent becomes the target of an ability you control$", h) != null:
		return {"on": "EV_TARGET", "scope": "ANY", "filter": {"permanent": true}, "batch": true, "is": {"spell": false}, "who": "YOU", "or_any_player": true}
	## "Whenever you cast a spell with power, toughness, or mana value 4"
	m = _m("^(?:whenever )?you cast a spell with power or toughness or mana value (\\d+)$", h)
	if m != null:
		var n := int(m.get_string(1))
		return {"on": "SPELL_CAST", "filter": {"controller": "SOURCE_CONTROLLER", "query": {"any": [{"power_min": n, "power_max": n}, {"toughness_min": n, "toughness_max": n}, {"mv": n}]}}}
	return BrimWords.header(r, h)


# --- Whole lines ----------------------------------------------------------------------------------------------------------

static func line(def: CardDefinition, t: String) -> Array:
	var low := t.to_lower()
	var toll := _toll(t)
	if not toll.is_empty():
		return toll
	## "Whenever you waterbend, earthbend, firebend, or airbend, draw a card. ..."
	var bends := _m("^whenever you ((?:(?:water|earth|fire|air)bend(?:, or |, | or )?){2,}?), (.+)$", t)
	if bends != null:
		var all: Array = []
		for w in ["water", "earth", "fire", "air"]:
			if not bends.get_string(1).to_lower().contains(w + "bend"):
				continue
			var one := OracleIr._read_clean(def, "Whenever you %sbend, %s." % [w, bends.get_string(2)])
			if one.size() != 1 or OracleIr.has_note(one):
				return []
			all.append(one[0])
		return all
	## "Whenever you gain life, you may pay {X}, where X is less than or equal to the amount of life you gained. If you do, draw X cards."
	var up_to := _m("^(whenever you gain life, you may pay \\{X\\}), where X is less than or equal to the amount of life you gained(\\. if you do, .+)$", t)
	if up_to != null:
		var free := OracleIr._read_clean(def, up_to.get_string(1) + up_to.get_string(2) + ".")
		if free.size() != 1 or OracleIr.has_note(free) or str(free[0]["effects"][0]["kind"]) != "PAY_OPTIONAL":
			return []
		free[0]["effects"][0]["params"]["x_max"] = {"expr": "EVENT_AMOUNT"}
		return free
	## "If ~ was cast using web-slinging, ~ enters with X +1/+1 counters on it, where X is the mana value of the returned creature."
	var slung := _m("^(if ~ was cast using web-slinging, )(?:~|he|she|it) enters with X (\\S+) counters on (?:him|her|it), where X is the mana value of the returned creature$", t)
	if slung != null:
		var lands := OracleIr._read_clean(def, "%s~ enters with two %s counters on it." % [slung.get_string(1), slung.get_string(2)])
		if lands.size() != 1 or OracleIr.has_note(lands) or (lands[0]["effects"] as Array).size() != 1 or str(lands[0]["effects"][0]["kind"]) != "PUT_COUNTER":
			return []
		lands[0]["effects"][0]["params"]["n"] = {"expr": "RETURNED_MV"}
		return lands
	## "Whenever you cast a spell that targets one or more creatures or Vehicles you control, put that many +1/+1 counters on ~. Convert ~."
	var aimed := _m("^(whenever you cast a spell that targets one or more .+?, )put that many (\\S+) counters on ~(\\..*)?$", t)
	if aimed != null:
		var fed := OracleIr._read_clean(def, "%sput a %s counter on ~%s." % [aimed.get_string(1), aimed.get_string(2), aimed.get_string(3)])
		if fed.size() != 1 or OracleIr.has_note(fed) or not ((fed[0]["trigger"] as Dictionary).get("filter", {}) as Dictionary).has("targets_query"):
			return []
		fed[0]["effects"][0]["params"]["n"] = {"query": (fed[0]["trigger"]["filter"]["targets_query"] as Dictionary).merged({"aimed": true})}
		return fed
	## "~ has all activated and triggered abilities of the exiled card and gets +X/+X, where X is the exiled card's mana value."
	var like := _m("^~ has all activated and triggered abilities of the exiled card( and gets \\+X/\\+X, where X is the exiled card's mana value)?$", t)
	if like != null:
		var has_them := OracleIr._read_clean(def, "~ has all activated abilities of the exiled card.")
		var bigger := OracleIr._read_clean(def, "~%s." % like.get_string(1).trim_prefix(" and")) if like.get_string(1) != "" else []
		if has_them.size() != 1 or OracleIr.has_note(has_them + bigger) or bigger.size() != (1 if like.get_string(1) != "" else 0):
			return []
		has_them[0]["static"]["borrow"]["triggered"] = true
		return has_them + bigger
	## "~ has each activated ability of the exiled cards used to craft it. You may activate each of those abilities only once each turn."
	if _m("^~ has each activated ability of the exiled cards used to craft it\\. you may activate each of those abilities only once each turn$", t) != null:
		return [OracleIr._st({"scope": "SELF", "borrow": {"from": "EXILED_WITH", "once": true}})]
	## "When a player other than ~'s owner controls it, that player sacrifices it. If the player does, ~ deals 7 damage to the player."
	var m := _m("^when a player other than ~'s owner controls it, that player sacrifices it\\. if the player does, ~ deals (\\d+) damage to the player$", t)
	if m != null:
		var plain := OracleIr._read_clean(def, "When you control no Islands, sacrifice ~. If you do, ~ deals %s damage to you." % m.get_string(1))
		if plain.size() != 1 or OracleIr.has_note(plain):
			return []
		plain[0]["trigger"] = {"on": "STATE_COND", "state": {"not": {"self_is": {"own": true}}}}
		return plain
	## "As ~ transforms into ~, you get an emblem with ..."
	m = _m("^as ~ transforms into ~, (you get an emblem with \".+\")$", t)
	if m != null:
		var turned := OracleIr._read_clean(def, "When ~ transforms into ~, %s." % m.get_string(1))
		if turned.size() != 1 or OracleIr.has_note(turned) or str((turned[0]["trigger"] as Dictionary).get("on", "")) != "TRANSFORMED":
			return []
		turned[0]["trigger"]["at_once"] = true
		return turned
	## "If a permanent with a wind counter on it would untap during its controller's untap step, remove all wind counters from it instead."
	m = _m("^if a permanent with an? (\\S+) counter on it would untap during its controller's untap step, remove all \\1 counters from it instead$", t)
	if m != null:
		return [OracleIr._st({"scope": "NONE", "untap_fee": {"counter": m.get_string(1), "all": true, "query": {"permanent": true}}})]
	## (on the enchanted creature itself: a quoted "If ~ would untap during your untap step, remove a +1/+1 counter from it instead. If you do, untap it.")
	m = _m("^if ~ would untap during your untap step, remove an? (\\S+) counter from it instead\\. if you do, untap it$", t)
	if m != null:
		return [OracleIr._st({"scope": "NONE", "untap_fee": {"counter": m.get_string(1), "then": true, "query": {"self": true}}})]
	## "Each creature you control with toughness greater than its power stations permanents using its toughness rather than its power."
	m = _m("^each (creature you control(?: with toughness greater than its power)?) (stations permanents|crews vehicles) using its toughness rather than its power$", t)
	if m != null:
		var with := {"type": "creature"}
		if low.contains("greater than its power"):
			with["pt_rel"] = "TOUGHER"
		return [OracleIr._st({"scope": "NONE", "stout_help": {"query": with, "acts": ["station" if m.get_string(2).to_lower().begins_with("station") else "crew"]}})]
	## "Each Beast, Camel, Horse, Elephant, and Wolf creature you control is a Mount in addition to its other types and has saddle 2."
	m = _m("^each ([A-Z][a-z]+(?:, [A-Z][a-z]+)*(?:,? and [A-Z][a-z]+)?) creature you control is a (Mount|Vehicle) in addition to its other types and has saddle (\\d+)$", t)
	if m != null:
		var kinds: Array = []
		for w in m.get_string(1).replace(", and ", ", ").replace(" and ", ", ").split(", "):
			if SubtypeDb.canonical(str(w)) == "":
				return []
			kinds.append(SubtypeDb.canonical(str(w)))
		return [OracleIr._st({"scope": "ALL", "query": {"type": "creature", "controller": "SOURCE_CONTROLLER", "subtype_any": kinds}, "add_subtypes": [m.get_string(2)], "keywords": ["Saddle " + m.get_string(3)]})]
	## "Enchanted land loses all land types and abilities and has "{T}: Add {C}" and ..."
	m = _m("^enchanted land loses all land types and abilities and has (\".+\")$", t)
	if m != null:
		var bare := OracleIr._read_clean(def, "Enchanted land loses all abilities and has %s" % m.get_string(1))
		if bare.size() != 1 or not (bare[0].get("static", {}) as Dictionary).has("grant_text"):
			return []
		bare[0]["static"]["set_subtypes"] = []
		return bare
	## "Enchanted permanent can't attack, block, or crew Vehicles. Its activated abilities can't be activated unless they're mana abilities."
	m = _m("^(enchanted (?:creature|permanent)) can't attack, block, or crew vehicles\\. its activated abilities can't be activated unless they're mana abilities$", t)
	if m != null:
		var stuck := OracleIr._read_clean(def, "%s can't attack, block, or crew Vehicles." % m.get_string(1))
		var mute := OracleIr._read_clean(def, "%s's activated abilities can't be activated unless they're mana abilities." % m.get_string(1))
		return stuck + mute if not stuck.is_empty() and not mute.is_empty() and not OracleIr.has_note(stuck + mute) else []
	## "When you cast ~, each player sacrifices X creatures. ~ enters with two +1/+1 counters on it for each creature sacrificed this way."
	m = _m("^(when you cast ~, each player sacrifices x creatures)\\. ~ enters with (\\w+) (\\S+) counters on it for each creature sacrificed this way$", t)
	if m != null:
		var eat := OracleIr._read_clean(def, m.get_string(1) + ".")
		if eat.size() != 1 or OracleIr.has_note(eat) or (eat[0]["effects"] as Array).size() != 1:
			return []
		eat[0]["effects"][0]["params"]["tally"] = "eaten"
		eat[0]["effects"].append({"kind": "GROW_SPELL", "params": {"name": m.get_string(3), "n": {"expr": "TALLY", "key": "eaten", "mult": OracleIr._num(m.get_string(2))}}})
		return eat
	## "When ~ enters during the declare attackers step, ..."
	m = _m("^when ~ enters during the declare attackers step, (you may reselect .+|(?:choose target player and )?any number of target attacking creatures .+)$", t)
	if m != null:
		var land := OracleIr._read_clean(def, "When ~ enters, %s." % m.get_string(1))
		if land.size() != 1 or OracleIr.has_note(land):
			return []
		land[0]["trigger"]["condition"] = {"step": "DECLARE_ATTACKERS"}
		land[0]["trigger"]["intervening"] = false
		return land
	return BrimWords.line(def, t)
