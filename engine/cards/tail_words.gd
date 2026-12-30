extends RefCounted
## Reads what LateWords doesn't know either: abilities that work from the command zone or exile (Eminence, "Put ~ from exile onto the
## battlefield"), rules about paying (no life or sacrifices, other mana, {0} instead), coins, exploring and losing the game said as a
## standing rule, orders for a player's next turn ("creatures that player controls attack you if able"), and lines only a card or two have.
## Their effects are in engine/abilities/tail_effects.gd. No class_name: preload it (TailWords).

const COLORS := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _add(r: OracleIr, kind: String, params: Dictionary) -> bool:
	r._effects.append({"kind": kind, "params": params})
	return true


# --- Sentences ----------------------------------------------------------------------------------------------------------------------------------

## One sentence of a spell or ability.
static func sentence(r: OracleIr, s: String) -> bool:
	return _orders(r, s) or _targets(r, s) or _sums(r, s) or _tolls(r, s) or _single(r, s)


## "During target player's next turn, creatures that player controls attack you if able.", "That creature can't attack during its controller's
## next turn.", "Each opponent can't cast instant or sorcery spells during that player's next turn."
static func _orders(r: OracleIr, s: String) -> bool:
	var m := _m("^during target (player|opponent)'s next turn, (?:creatures that player controls attack|each creature that player controls attacks)( you| ~)? if able$", s)
	if m != null:
		var whose := r._add_target("PLAYER", {"opponent": true} if m.get_string(1).to_lower() == "opponent" else {})
		if whose < 0:
			return false
		return _add(r, "ORDER", {"who": "TARGET_%d" % whose, "do": "ATTACK", "at": {" you": "YOU", " ~": "SELF"}.get(m.get_string(2).to_lower(), "")})
	m = _m("^(that creature|it|target creature) can't attack during its controller's next turn$", s)
	if m != null:
		var e0 := r._effects.size()
		if not r._clause(m.get_string(1) + " gains haste until end of turn") or r._effects.size() == e0 or str((r._effects[-1] as Dictionary)["kind"]) != "PUMP":
			return false
		var p: Dictionary = (r._effects[-1] as Dictionary)["params"]
		for k in ["keywords", "duration", "power", "toughness"]:
			p.erase(k)
		p["do"] = "NO_ATTACK"
		(r._effects[-1] as Dictionary)["kind"] = "ORDER"
		return true
	m = _m("^each opponent (can't cast .+?) during that player's next turn$", s)
	if m != null:
		var ban := OracleIr.Bans.read("players " + m.get_string(1).to_lower())
		if ban.is_empty() or ban.has("turn"):
			return false
		ban.erase("who")
		return _add(r, "BAN", {"ban": ban, "until": "SEAT_NEXT", "who": "EACH_OPPONENT"})
	if _m("^you can cast only one more spell this turn$", s) != null:
		return _add(r, "BAN", {"ban": {"cast": {"filter": {}, "more": 1}}, "until": "TURN", "who": "CONTROLLER"})
	if _m("^each opponent can't block with more than one creature this combat$", s) != null:
		return _add(r, "BLOCK_CAP", {"n": 1})
	if _m("^until end of turn, if a creature would enter and it wasn't cast, exile it instead$", s) != null:
		return _add(r, "UNCAST_GONE", {})
	if _m("^until end of turn, if a nontoken creature would enter and it wasn't cast, exile it instead$", s) != null:
		return _add(r, "UNCAST_GONE", {"cards_only": true})
	return false


## Targets nothing else describes.
static func _targets(r: OracleIr, s: String) -> bool:
	## "~ deals 1 damage to target creature token, player, or planeswalker"
	var m := _m("^~ deals (\\d+) damage to target creature token, player, or planeswalker$", s)
	if m != null:
		var at := r._add_target("ANY_TARGET", {"tokens_only": true})
		return at >= 0 and _add(r, "DEAL_DAMAGE", {"n": int(m.get_string(1)), "target": at})
	## "~ deals 1 damage to any target that was dealt damage this turn"
	m = _m("^~ deals (\\d+) damage to any target that was dealt damage this turn$", s)
	if m != null:
		var hurt := r._add_target("ANY_TARGET", {"hurt_only": true})
		return hurt >= 0 and _add(r, "DEAL_DAMAGE", {"n": int(m.get_string(1)), "target": hurt})
	## "~ deals 4 damage to target player who attacked this turn and 4 damage to you"
	m = _m("^~ deals (\\d+) damage to target player who attacked this turn(?: and (\\d+) damage to you)?$", s)
	if m != null:
		var brawler := r._add_target("PLAYER", {"attacked_turn": true})
		if brawler < 0:
			return false
		_add(r, "DEAL_DAMAGE", {"n": int(m.get_string(1)), "target": brawler})
		return m.get_string(2) == "" or _add(r, "DEAL_DAMAGE", {"n": int(m.get_string(2)), "who": "CONTROLLER"})
	## "Target player other than ~'s owner gains control of it"
	if _m("^target player other than ~'s owner gains control of (?:it|~)$", s) != null:
		var heir := r._add_target("PLAYER", {"not_source_owner": true})
		return heir >= 0 and _add(r, "GAIN_CONTROL", {"self": true, "duration": "", "who": "TARGET_%d" % heir})
	## "Destroy target planeswalker that was activated this turn or tapped creature"
	if _m("^destroy target planeswalker that was activated this turn or tapped creature$", s) != null:
		var one := r._add_target("PERMANENT", {"any": [{"type": "planeswalker", "loyalty_used": true}, {"type": "creature", "tapped": true}]})
		return one >= 0 and _add(r, "DESTROY", {"target": one})
	## "Destroy target land that is snow or could produce {C}"
	m = _m("^destroy target land that is snow or could produce \\{([WUBRGC])\\}$", s)
	if m != null:
		var land := r._add_target("PERMANENT", {"type": "land", "any": [{"snow": true}, {"could_make": m.get_string(1).to_upper()}]})
		return land >= 0 and _add(r, "DESTROY", {"target": land})
	## "Destroy target land with an activated ability that isn't a mana ability"
	if _m("^destroy target land with an activated ability that isn't a mana ability$", s) != null:
		var busy := r._add_target("PERMANENT", {"type": "land", "has_activated": "NOT_MANA"})
		return busy >= 0 and _add(r, "DESTROY", {"target": busy})
	## "Choose target face-up exiled card. Its owner shuffles it into their library"
	if _m("^choose target face-up exiled card$", s) != null:
		return r._add_target("CARD_IN_ZONE", {"zone": "EXILE", "any_owner": true, "face_up": true}) >= 0
	var last := r._last_slot(range(r._targets.size()), ["CARD_IN_ZONE"])
	if last >= 0 and _m("^its owner shuffles it into their library$", s) != null and str(((r._targets[last] as Dictionary).get("query", {}) as Dictionary).get("zone", "")) == "EXILE":
		return _add(r, "TUCK", {"target": last, "where": "shuffle"})
	## "Return target card with flashback you own from exile to your hand"
	if _m("^return target card with flashback you own from exile to your hand$", s) != null:
		var back := r._add_target("CARD_IN_ZONE", {"zone": "EXILE", "own": true, "keyword": "Flashback", "face_up": true})
		return back >= 0 and _add(r, "MOVE_EXILED", {"target": back, "to": "HAND"})
	## "Choose two target creatures that share no creature types. Those creatures fight each other"
	if _m("^choose two target creatures that share no creature types$", s) != null:
		if r._add_target("PERMANENT", {"type": "creature"}) < 0 or r._add_target("PERMANENT", {"type": "creature"}) < 0:
			return false
		(r._targets[-1] as Dictionary)["relation"] = "NO_SHARED_SUBTYPE"
		return true
	if _m("^those creatures fight each other$", s) != null and r._targets.size() >= 2:
		return _add(r, "FIGHT", {"a": r._targets.size() - 2, "b": r._targets.size() - 1})

	## "Untap target attacking creature an opponent controls and remove it from combat"
	m = _m("^untap (target .+?) and remove it from combat$", s)
	if m != null and r._clause("remove %s from combat" % m.get_string(1)) and str((r._effects[-1] as Dictionary)["kind"]) == "REMOVE_FROM_COMBAT":
		((r._effects[-1] as Dictionary)["params"] as Dictionary)["untap"] = true
		return true
	## "If ~ was kicked, it deals 3 damage to another target"
	m = _m("^if ~ was kicked, (?:it|~) deals (\\d+) damage to another target$", s)
	if m != null:
		if not r._clause("if ~ was kicked, destroy another target creature") or str((r._effects[-1] as Dictionary)["kind"]) != "DESTROY":
			return false
		var hit: Dictionary = r._effects[-1]
		var slot: Dictionary = r._targets[int((hit["params"] as Dictionary)["target"])]
		slot["kind"] = "ANY_TARGET"
		slot.erase("query")
		hit["kind"] = "DEAL_DAMAGE"
		(hit["params"] as Dictionary)["n"] = int(m.get_string(1))
		return true
	## "Counter target spell with {X} in its mana cost unless its controller pays {3}"
	m = _m("^(counter target )spell with \\{x\\} in its mana cost(.*)$", s)
	if m != null:
		var t0 := r._targets.size()
		if not r._clause(m.get_string(1) + "spell with mana value 77" + m.get_string(2)) or r._targets.size() != t0 + 1 or (r._targets[t0] as Dictionary).get("query", {}) != {"mv": 77}:
			return false
		(r._targets[t0] as Dictionary)["query"] = {"has_x": true}
		return true
	## "Destroy target artifact. That artifact deals damage equal to its mana value to ~"
	m = _m("^that (artifact|creature|permanent) deals damage equal to its (mana value|power) to ~$", s)
	last = r._last_slot(range(r._targets.size()), ["PERMANENT"])
	if m != null and last >= 0:
		return _add(r, "BITE", {"n": {"expr": "TARGET_MV" if m.get_string(2).to_lower() == "mana value" else "TARGET_POWER", "target": last}, "by": {"target": last}, "to": [{"self": true}]})
	return false


## Amounts said in a way of their own.
static func _sums(r: OracleIr, s: String) -> bool:
	var t0 := r._targets.size()
	if _m("^~ deals damage to target creature equal to the damage already dealt to it this turn$", s) != null:
		return OracleIr.LateWords._with_n(r, "~ deals 1 damage to target creature", {"expr": "TARGET_HURT", "target": t0})
	## "Amass Orcs 3, then target player mills X cards, where X is the amassed Army's power"
	var m := _m("^(.+?), then (.+?) x (.+?), where x is the amassed army's power$", s)
	if m != null and r._clause(m.get_string(1)):
		return OracleIr.LateWords._with_n(r, "%s a %s" % [m.get_string(2), m.get_string(3).trim_suffix("s")], {"expr": "MADE_POWER"})
	if _m("^you gain x life, where x is twice the damage dealt to you so far this turn by artifacts$", s) != null:
		return _add(r, "GAIN_LIFE", {"n": {"expr": "TURN", "of": "DAMAGE", "who": "YOU", "by_q": {"type": "artifact"}, "mult": 2}})
	## "Return to your hand all cards in your graveyard that you cycled or discarded this turn"
	if _m("^return to your hand all cards in your graveyard that you cycled or discarded this turn$", s) != null:
		return _add(r, "RETURN_ALL_GY", {"query": {"discarded_turn": true}, "to": "HAND"})
	## "Mill six cards, then put all instant and sorcery cards from among them into your hand"
	m = _m("^(mill .+?), then put all (.+? cards) from among them into your hand$", s)
	if m != null:
		return r._clause(m.get_string(1)) and r._clause("Put all %s milled this way into your hand" % m.get_string(2))
	## "Exile target creature if its power is less than or equal to the revealed card's power"
	m = _m("^(.+? target .+?) if its (power|mana value) is less than or equal to the (revealed card|sacrificed creature)'s (power|mana value)$", s)
	if m != null:
		var e0 := r._effects.size()
		if not r._clause(m.get_string(1)) or r._effects.size() != e0 + 1 or r._targets.size() != t0 + 1:
			return false
		var most := {"expr": ("REVEALED_" if m.get_string(3).to_lower() == "revealed card" else "SACRIFICED_") + ("POWER" if m.get_string(4).to_lower() == "power" else "MV")}
		var its := {"expr": "TARGET_POWER" if m.get_string(2).to_lower() == "power" else "TARGET_MV", "target": t0}
		OracleIr.LateWords._when(r._effects[e0], {"done": {"expr": "MINUS", "of": [most.merged({"add": 1}), its]}, "min": 1})
		return true
	## "Return all cards exiled with ~ to their owner's hand and you lose that much life"
	if _m("^return all cards exiled with ~ to their owner's hand and you lose that much life$", s) != null:
		_add(r, "EXILED_BACK", {"to": "HAND"})
		return _add(r, "LOSE_LIFE", {"n": {"expr": "EVENT_AMOUNT"}})
	## "Shuffle ~ and your graveyard into their owner's library"
	if _m("^shuffle ~ and your graveyard into (?:their owner's|your) library$", s) != null:
		_add(r, "SELF_TO_LIBRARY_SHUFFLE", {})
		return _add(r, "GRAVEYARD_INTO_LIBRARY", {"who": "CONTROLLER"})
	return false


## "For each creature, its controller sacrifices it unless they pay X life.", "For each Spirit, return it to its owner's hand unless that player
## pays {3}.", "For each land, destroy that land unless any player pays 1 life."
static func _tolls(r: OracleIr, s: String) -> bool:
	var m := _m("^for each (.+?), (its controller sacrifices it|return it to its owner's hand|destroy (?:that [a-z]+|it)) unless (they|that player|any player|its controller) pays? (x|\\d+|\\{\\d+\\})( life)?$", s)
	if m == null:
		return false
	var q := OracleIr.LateWords._things(r, m.get_string(1))
	if q.is_empty() or (m.get_string(4).contains("{") and m.get_string(5) != "") or (not m.get_string(4).contains("{") and m.get_string(5) == ""):
		return false
	var act := m.get_string(2).to_lower()
	var p := {"query": q, "act": "SACRIFICE" if act.contains("sacrifices") else ("RETURN" if act.begins_with("return") else "DESTROY"), "any": m.get_string(3).to_lower() == "any player"}
	if m.get_string(5) != "":
		p["life"] = {"expr": "X"} if m.get_string(4).to_lower() == "x" else int(m.get_string(4))
	else:
		p["mana"] = m.get_string(4)
	return _add(r, "TOLL_EACH", p)


## The rest.
static func _single(r: OracleIr, s: String) -> bool:
	## "Reveal target face-down permanent" followed by "If it's a creature card, you may turn it face up"
	if _m("^reveal target face-down permanent$", s) != null:
		var down := r._add_target("PERMANENT", {"face_down": true})
		return down >= 0 and _add(r, "SHOW_FACE", {"target": down})
	if _m("^if it's a creature card, you may turn it face up$", s) != null and not r._effects.is_empty() and str((r._effects[-1] as Dictionary)["kind"]) == "SHOW_FACE":
		((r._effects[-1] as Dictionary)["params"] as Dictionary)["turn_up"] = "creature"
		return true
	## "Put a +1/+1 counter on ~ or ~ gains flying, first strike, or trample": one of them, picked as it resolves
	var m := _m("^(put an? [+-]\\d/[+-]\\d counter on ~) or ~ gains ((?:[a-z ]+, )+or [a-z ]+)$", s)
	if m != null:
		var says: Array = [m.get_string(1)]
		for kw in m.get_string(2).replace("or ", "").split(", "):
			says.append("~ gains " + str(kw))
		return _choice(r, says)
	## "Put a lore counter on target Saga you control or remove one from it"
	m = _m("^put (an? [a-z]+ counter) on (target .+?) or remove one from it$", s)
	if m != null:
		var t0 := r._targets.size()
		if not r._clause("Put %s on %s" % [m.get_string(1), m.get_string(2)]) or r._targets.size() != t0 + 1:
			return false
		var put: Dictionary = r._effects.pop_back()
		var gone := {"kind": "REMOVE_COUNTERS", "params": {"name": (put["params"] as Dictionary)["name"], "n": 1, "target": t0}}
		return _add(r, "MODAL", {"choose": 1, "modes": [{"text": "Put %s on it" % m.get_string(1), "effects": [put]}, {"text": "Remove one from it", "effects": [gone]}]})
	return false


## A choice made as the ability resolves between things said without a target.
static func _choice(r: OracleIr, says: Array) -> bool:
	var modes: Array = []
	for said in says:
		var e0 := r._effects.size()
		var t0 := r._targets.size()
		if not r._clause(str(said)) or r._targets.size() != t0:
			r._effects.resize(e0)
			r._targets.resize(t0)
			return false
		modes.append({"text": str(said), "effects": r._effects.slice(e0)})
		r._effects.resize(e0)
	return _add(r, "MODAL", {"choose": 1, "modes": modes})


# --- Counting and conditions --------------------------------------------------------------------------------------------------------------------

## "for each <phrase>", when nothing else knows it: null when this doesn't either.
static func count(r: OracleIr, phrase: String) -> Variant:
	var p := phrase.strip_edges().to_lower()
	if p in ["card type among permanents you've sacrificed this turn", "card types among permanents you've sacrificed this turn"]:
		return {"expr": "TURN", "of": "SACRIFICED", "who": "YOU", "types": true}
	var m := _m("^(.+?)(?: that)? could produce \\{([wubrgc])\\}$", p)
	if m != null:
		var q := OracleIr.LateWords._things(r, m.get_string(1).trim_suffix(" that"))
		return null if q.is_empty() else {"query": q.merged({"could_make": m.get_string(2).to_upper()})}
	m = _m("^(.+?) that entered this turn$", p)
	if m != null:
		var here := OracleIr.LateWords._things(r, m.get_string(1))
		return null if here.is_empty() else {"query": here.merged({"entered_this_turn": true})}
	return null


## What an "if ..." or "as long as ..." says, {} when it isn't one of these.
static func condition(_r: OracleIr, t: String) -> Dictionary:
	if t == "you've put one or more +1/+1 counters on ~ this turn":
		return {"amount": {"expr": "TURN", "of": "COUNTERS_PUT", "name": "+1/+1", "self": true}, "n_min": 1}
	var m := _m("^(two|three|four|five) or more sources you controlled dealt damage this turn$", t)
	if m != null:
		return {"amount": {"expr": "TURN", "of": "HITTERS", "who": "YOU"}, "n_min": OracleIr._num(m.get_string(1))}
	return {}


# --- Whole lines --------------------------------------------------------------------------------------------------------------------------------

## Statics said in full, and what they are.
const STANDING := {
	"if you would flip a coin, instead flip two coins and ignore one": {"two_coins": true},
	"the first time you flip one or more coins each turn, those coins come up heads and you win those flips": {"first_coins_won": true},
	"if you would lose the game, instead exile ~ and your life total becomes 1": {"lose_instead": true},
	"players can't pay life or sacrifice creatures to cast spells or activate abilities": {"no_pay": {"life": true, "sac": {"type": "creature"}}},
	"players can't pay life or sacrifice nonland permanents to cast spells or activate abilities": {"no_pay": {"life": true, "sac": {"none": [{"type": "land"}]}}},
	"players can't pay life to cast spells or to activate abilities that aren't mana abilities": {"no_pay": {"life": true, "mana_ok": true}},
	"each power-up ability of permanents you control can be activated an additional time": {"more_acts": {"word": "power-up", "of": {"controller": "SOURCE_CONTROLLER"}}},
	"creatures you control can boast twice during each of your turns rather than once": {"more_acts": {"word": "boast", "of": {"type": "creature", "controller": "SOURCE_CONTROLLER"}, "twice": true}},
	"foretelling cards from your hand costs {1} less and can be done on any player's turn": {"foretell_easy": 1},
	"you may pay {0} rather than pay the cycling cost of the first card you cycle each turn": {"free_key": {"key": "cycling", "first": true}},
	"as long as you have seven or more cards in hand, you may pay {0} rather than pay cycling costs": {"free_key": {"key": "cycling"}, "condition": {"hand_min": 7}},
	"you may pay {0} rather than pay the echo cost for permanents you control": {"free_key": {"key": "echo"}},
	"if a creature you control would explore, instead it explores, then it explores again": {"explore_more": "AGAIN"},
	"if a creature you control would explore, instead you scry 1, then that creature explores": {"explore_more": "SCRY"},
	"during each opponent's end step, you may cast spells as though they had flash": {"flash_for": {}, "condition": {"all": [{"step": "END"}, {"my_turn": false}]}},
	"you may cast the first creature spell you cast each turn as though it had flash": {"flash_for": {"type": "creature"}, "flash_first": true},
	"planeswalkers' loyalty abilities you activate cost an additional [+1] to activate": {"loyalty_step": 1},
	"loyalty abilities of planeswalkers your opponents control cost {1} more to activate": {"act_cost": {"loyalty": true, "of": {"type": "planeswalker", "controller": "OPPONENT"}, "less": false, "amount": 1}},
	"if ~ would enter and it wasn't cast or no mana was spent to cast it, exile it instead": {"unpaid_exiled": true},
	"players can't cast spells from graveyards or activate abilities of cards in graveyards": {"ban": {"who": "ANY", "cast": {"filter": {}, "zones": ["GRAVEYARD"]}, "activate": {"any": true, "mana_too": true, "zones": ["GRAVEYARD"]}}},
	"during combat, players can't cast spells or activate abilities that aren't mana abilities": {"ban": {"who": "ANY", "combat": true, "cast": {"filter": {}}, "activate": {"any": true}}},
	"players can't cast spells that share a color with the spell most recently cast this turn": {"ban": {"who": "ANY", "cast": {"filter": {}, "hue_last": true}}},
	"permanents your opponents control can't be turned face up during your turn": {"scope": "ALL", "query": {"controller": "OPPONENT"}, "keywords": ["Can't be turned face up"], "condition": {"my_turn": true}},
}
## ... and those about ~ itself.
const OWN := {
	"~ saddles mounts and crews vehicles using its toughness rather than its power": {"crew_toughness": ["saddle", "crew"]},
	"~ stations spacecraft and crews vehicles as though his power were tripled": {"crew_plus": {"for": ["station", "crew"], "each": false, "times": 3}},
	"~ can't attack unless you return an enchantment you control to its owner's hand": {"keywords": ["Can attack only by returning 1 enchantment you control"]},
	"~ can't attack or block unless it's paired with a creature with soulbond": {"keywords": ["Can't attack", "Can't block"], "condition": {"not": {"paired_with": {"keyword": "Soulbond"}}}},
}
## Where a triggered ability works besides (or instead of) the battlefield, and what is true there (CR 113.6b, 702.62b).
const PLACES := {
	", if ~ is in the command zone or on the battlefield, ": ["COMMAND_TOO", {"self_zone": ["COMMAND", "BATTLEFIELD"]}],
	", if ~ is in the command zone, ": ["COMMAND", {"self_zone": ["COMMAND"]}],
	", if ~ is in your graveyard or on the battlefield, ": ["GRAVEYARD_TOO", {"self_zone": ["GRAVEYARD", "BATTLEFIELD"]}],
	", if ~ is on the battlefield or in your graveyard, ": ["GRAVEYARD_TOO", {"self_zone": ["GRAVEYARD", "BATTLEFIELD"]}],

	", if ~ is suspended, ": ["EXILE", {"all": [{"self_zone": ["EXILE"]}, {"self_counters": {"name": "time", "min": 1}}]}],
	## (Cosima, God of the Voyage: exiled by its own ability, MireEffects SAIL)
	", if ~ is on a voyage, ": ["EXILE", {"all": [{"self_zone": ["EXILE"]}, {"paid_mode": "voyage"}]}],
}


## A line that is a whole ability; [] when it isn't one of these.
static func line(def: CardDefinition, t: String) -> Array:
	var low := t.to_lower()
	if STANDING.has(low):
		return [OracleIr._st({"scope": "NONE"}.merged((STANDING[low] as Dictionary).duplicate(true), true))]
	if OWN.has(low):
		return [OracleIr._st({"scope": "SELF"}.merged((OWN[low] as Dictionary).duplicate(true)))]
	var away := _elsewhere(def, t)
	if not away.is_empty():
		return away
	## "{1}{G}{W}{U}: Put ~ onto the battlefield from the command zone.", "...: Return ~ from your graveyard or from exile to the battlefield tapped."
	var m := _m("^([^\"]+?): (?:put ~ onto the battlefield( tapped)? from (the command zone|exile)|put ~ from (exile|the command zone) onto the battlefield( tapped)?|return ~ from (your graveyard or from exile) to the battlefield( tapped)?)$", t)
	if m != null:
		var paid := OracleIr._read_clean(def, m.get_string(1) + ": Draw a card.")
		if paid.size() != 1 or not ((paid[0] as Dictionary).get("restrictions", []) as Array).is_empty():
			return []
		var from := (m.get_string(3) + m.get_string(4) + m.get_string(6)).to_lower()
		var out: Array = []
		for zone in (["FROM_GRAVEYARD", "FROM_EXILE"] if from.contains("graveyard") else (["FROM_EXILE"] if from == "exile" else ["FROM_COMMAND"])):
			var ab: Dictionary = (paid[0] as Dictionary).duplicate(true)
			ab["restrictions"] = [zone]
			ab["effects"] = [{"kind": "COME_IN", "params": {"tapped": (m.get_string(2) + m.get_string(5) + m.get_string(7)) != ""}}]
			out.append(ab)
		return out
	## "For each {B} in a cost, you may pay 2 life rather than pay that mana." / "You may spend white mana as though it were red mana."
	m = _m("^for each \\{([WUBRG])\\} in a cost, you may pay 2 life rather than pay that mana$", t)
	if m != null:
		return [OracleIr._st({"scope": "NONE", "pip_as": {"of": m.get_string(1).to_upper(), "way": "P"}})]
	m = _m("^you may spend (white|blue|black|red|green) mana as though it were (white|blue|black|red|green) mana$", t)
	if m != null:
		return [OracleIr._st({"scope": "NONE", "pip_as": {"of": COLORS[m.get_string(2).to_lower()], "way": COLORS[m.get_string(1).to_lower()]}})]
	## "All lands lose all abilities except mana abilities."
	m = _m("^(?:all )?(.+?) lose all abilities except mana abilities$", t)
	if m != null:
		var losers := OracleIr.LateWords._things(OracleIr.new(), m.get_string(1))
		return [OracleIr._st({"scope": "ALL", "query": losers, "lose_abilities": true, "mana_kept": true})] if not losers.is_empty() else []
	## "Spells your opponents cast that target ~ cost an additional 3 life to cast."
	m = _m("^spells your opponents cast that target ~ cost an additional (\\d+) life to cast$", t)
	if m != null:
		return [OracleIr._st({"scope": "NONE", "cost_increase": {"amount": 0, "life": int(m.get_string(1)), "filter": {}, "who": "OPPONENT", "targets_self": true}})]
	## "~'s equip ability costs {2} less to activate if it targets a colorless creature."
	m = _m("^~'s equip ability costs \\{(\\d+)\\} less to activate if it targets (an? .+)$", t)
	if m != null:
		var suits := OracleIr.LateWords._things(OracleIr.new(), m.get_string(2))
		return [OracleIr._st({"scope": "NONE", "act_cost": {"kw": ["equip"], "source": "SELF", "less": true, "amount": int(m.get_string(1)), "targets": {"query": suits}}})] if not suits.is_empty() else []
	## "Equipped creature has base power and toughness X/X, where X is your life total."
	m = _m("^(equipped|enchanted) creature has base power and toughness x/x, where x is (.+)$", t)
	if m != null:
		var size: Variant = OracleIr.new()._amount_phrase(m.get_string(2))
		return [OracleIr._st({"scope": m.get_string(1).to_upper(), "base_pt": [size, (size as Dictionary).duplicate()]})] if OracleIr.lasting_amount(size) and OracleIr.words_known(size) else []
	## "Enchanted artifact can't attack or block, and its activated abilities can't be activated."
	m = _m("^enchanted (?:artifact|permanent|vehicle) can't (.+)$", t)
	if m != null:
		return OracleIr.new()._read_line(def, "Enchanted creature can't %s." % m.get_string(1))
	## "{T}: Choose a color of a permanent you control. Add one mana of that color." / "... of a card in your graveyard ..."
	m = _m("^([^:\"]+): choose a color of an? (permanent you control|card in your graveyard)\\. add one mana of that color$", t)
	if m != null:
		return OracleIr.new()._read_line(def, "%s: Add one mana of any color among %s." % [m.get_string(1), "permanents you control" if m.get_string(2).to_lower().begins_with("perm") else "cards in your graveyard"])
	## "{T}: Add X {G} or X {W}, where X is the number of other creatures you control."
	m = _m("^([^:\"]+): add x \\{([WUBRG])\\} or x \\{([WUBRG])\\}, where x is (.+)$", t)
	if m != null:
		var made := OracleIr.new()._read_line(def, "%s: Add X mana of any one color, where X is %s." % [m.get_string(1), m.get_string(4)])
		if made.size() != 1 or str((made[0] as Dictionary)["kind"]) != "MANA":
			return []
		for fx in (made[0] as Dictionary)["effects"]:
			if str((fx as Dictionary)["kind"]) == "ADD_MANA":
				((fx as Dictionary)["params"] as Dictionary)["mana"] = "{%s|%s}" % [m.get_string(2).to_upper(), m.get_string(3).to_upper()]
		return made
	## "{2}, {T}: Double the amount of each type of unspent mana you have."
	m = _m("^([^:\"]+): double the amount of each type of unspent mana you have$", t)
	if m != null:
		var pumped := OracleIr.new()._read_line(def, m.get_string(1) + ": Add one mana of any color among permanents you control.")
		if pumped.size() != 1 or str((pumped[0] as Dictionary)["kind"]) != "MANA":
			return []
		((((pumped[0] as Dictionary)["effects"] as Array)[0] as Dictionary)["params"] as Dictionary)["mana"] = "{OWN_POOL}"
		return pumped
	## "As ~ enters or is turned face up, it becomes your choice of 5/1 or 1/5."
	m = _m("^as ~ enters or is turned face up, (.+)$", t)
	if m != null:
		return OracleIr.LateWords._all_read(def, ["As ~ enters, %s." % m.get_string(1), "As ~ is turned face up, %s." % m.get_string(1)])
	## "When you play a card exiled with ~, transform ~.", "Whenever a player plays a card exiled with ~, ..."
	m = _m("^when(ever)? (you play|a player plays|an opponent plays) a card exiled with ~, (.+)$", t)
	if m != null:
		var who: String = {"you play": "SOURCE_CONTROLLER", "a player plays": "", "an opponent plays": "OPPONENT"}[m.get_string(2).to_lower()]
		var does := OracleIr.new()._read_line(def, "Whenever you cast a creature spell, %s." % m.get_string(3))
		if does.size() != 1 or str(((does[0] as Dictionary).get("trigger", {}) as Dictionary).get("on", "")) != "SPELL_CAST":
			return []
		var cast: Dictionary = does[0]
		var land: Dictionary = cast.duplicate(true)
		cast["trigger"] = {"on": "SPELL_CAST", "filter": {"query": {"was_exiled_with_self": true}}.merged({"controller": who} if who != "" else {})}
		land["trigger"] = {"on": "LAND_PLAYED", "who": {"SOURCE_CONTROLLER": "YOU", "OPPONENT": "OPPONENT", "": "ANY"}[who], "filter": {"was_exiled_with_self": true}}
		return [cast, land]
	## "Whenever you create a Blood token, ...", "Whenever you create a creature token, ...": as a token that enters under your control
	m = _m("^whenever you create an? ([a-z]+) token, (.+)$", t)
	if m != null and (SubtypeDb.canonical(m.get_string(1)) != "" or m.get_string(1).to_lower() == "creature"):
		var made_it := OracleIr.new()._read_line(def, "Whenever a token you control enters, %s." % m.get_string(2))
		for ab in made_it:
			var on_new: Dictionary = (ab as Dictionary).get("trigger", {})
			if str(on_new.get("on", "")) != "ENTERS_BATTLEFIELD" or not (on_new.get("filter") is Dictionary):
				return []
			(on_new["filter"] as Dictionary).merge({"type": "creature"} if m.get_string(1).to_lower() == "creature" else {"subtype": SubtypeDb.canonical(m.get_string(1))})
		return made_it
	## "At the beginning of your upkeep, you may have two target players exchange life totals."
	m = _m("^(.+?), you may have (two target players exchange life totals)$", t)
	if m != null:
		var swap := OracleIr.new()._read_line(def, "%s, %s." % [m.get_string(1), m.get_string(2)])
		if swap.size() != 1 or ((swap[0] as Dictionary)["effects"] as Array).size() != 1:
			return []
		var fx1: Dictionary = ((swap[0] as Dictionary)["effects"] as Array)[0]
		(fx1["params"] as Dictionary)["if_link"] = "may_t1"
		((swap[0] as Dictionary)["effects"] as Array).push_front({"kind": "MAY", "params": {"link": "may_t1", "prompt": "Have those players exchange life totals?"}})
		return swap
	## "When you cast ~, you gain half X life and draw half X cards. Round down each time."
	if low == "when you cast ~, you gain half x life and draw half x cards. round down each time":
		var both := OracleIr.new()._read_line(def, "When you cast ~, you gain X life and draw X cards.")
		if both.size() != 1 or ((both[0] as Dictionary)["effects"] as Array).size() != 2:
			return []
		for fx2 in (both[0] as Dictionary)["effects"]:
			var n: Variant = ((fx2 as Dictionary)["params"] as Dictionary).get("n")
			((fx2 as Dictionary)["params"] as Dictionary)["n"] = (n as Dictionary if n is Dictionary else {"expr": "X"}).merged({"div": 2})
		return both
	## "Whenever equipped creature mentors a creature, put a shield counter on that creature."
	m = _m("^whenever (equipped creature|enchanted creature|~) mentors a creature, (.+)$", t)
	if m != null:
		var taught := OracleIr.new()._read_line(def, "Whenever %s attacks, %s." % [m.get_string(1), m.get_string(2)])
		for ab2 in taught:
			if str(((ab2 as Dictionary).get("trigger", {}) as Dictionary).get("on", "")) != "ATTACKS":
				return []
			((ab2 as Dictionary)["trigger"] as Dictionary)["on"] = "MENTORS"
		return taught
	return []


## "At the beginning of your upkeep, if ~ is in the command zone, you gain 2 life.", "This ability triggers only if ~ is in the command zone or on
## the battlefield." (Eminence, CR 207.2c): the ability without that part, which works in those zones.
static func _elsewhere(def: CardDefinition, t: String) -> Array:
	var said := ""
	var place: Array = []
	for part in PLACES:
		var at := t.findn(str(part))
		if at > 0 and not t.contains("\""):
			said = t.substr(0, at) + ", " + t.substr(at + str(part).length())
			place = PLACES[part]
	var last := _m("^(.+)\\. this ability triggers only if ~ is in the command zone or on the battlefield$", t)
	if last != null:
		said = last.get_string(1)
		place = PLACES[", if ~ is in the command zone or on the battlefield, "]
	if said == "":
		return []
	if str(place[0]) == "EXILE" and said.ends_with("remove a time counter from it"):
		said = said.trim_suffix("it") + "~"
	var out: Array = OracleIr.new()._read_line(def, said + ".")
	for ab in out:
		var trig: Dictionary = (ab as Dictionary).get("trigger", {})
		if str((ab as Dictionary).get("kind", "")) != "TRIGGERED" or trig.is_empty() or trig.has("zone"):
			return []
		trig["zone"] = place[0]
		var cond: Dictionary = (place[1] as Dictionary).duplicate(true)
		if not (trig.get("condition", {}) as Dictionary).is_empty():
			if not bool(trig.get("intervening", false)):
				return []
			cond = {"all": [cond, trig["condition"]]}
		trig["condition"] = cond
		trig["intervening"] = true
	return out


## A rule about casting the card itself, as OracleIr.spell_rule reads them; {} when it isn't one.
static func spell_rule(s: String) -> Dictionary:
	var m := _m("^~ costs (\\d+) life more to cast for each target$", s)
	if m != null:
		return OracleIr._st({"scope": "NONE", "life_per_target": int(m.get_string(1))})
	return {}


## Whole texts in other words (ExtraWords.TEXT_SAME): [has to be in it, pattern, instead].
const TEXT_SAME := [
	## (Inalla: "that's a copy of that Wizard")
	["copy of that ", "(?i)(\\bwhenever another (?:nontoken )?)([A-Z][a-z]+)( you control enters, [^|]*?\\bcopy of that )\\2\\b", "$1$2$3creature"],
	["then draw a card for each charge counter on it", "(?i)(put a charge counter on ~, then draw a card for each charge counter on) it", "$1 ~"],
	["cards, where X is that creature's power", "(?i)(sacrifice another creature: draw x cards, where x is) that creature's power", "$1 the sacrificed creature's power"],
	["counter from it.", "(?i)(sacrifice ~ unless you remove an? [+-]\\d/[+-]\\d counter from) it\\.", "$1 ~."],
	["'s base power becomes equal to", "(?i)until end of turn, ~'s base power becomes equal to ([^.]+)\\.", "~ has base power X until end of turn, where X is $1."],
	["if enchanted creature is a Wolf or Werewolf, untap that creature", "(?i)(if enchanted creature is a wolf or werewolf, untap) that creature", "$1 enchanted creature"],
	["target creature that's blocking it", "(?i)target creature that's blocking it", "target creature blocking it"],
	["For any number of opponents, destroy target", "(?i)for any number of opponents, destroy target nonland permanent that player controls", "For each opponent, destroy up to one target nonland permanent that player controls"],
	["with equal toughness. Destroy the chosen creatures", "(?i)choose any number of target creatures with equal toughness\\. destroy the chosen creatures\\.", "Destroy any number of target creatures with equal toughness."],
	["10,000 Needles", "(?m)^10,000 Needles — ", ""],
	["Whenever you remove a time counter from ~ while it's exiled", "(?i)whenever you remove a time counter from ~ while it's exiled", "Whenever a time counter is removed from ~ while it's exiled"],
	["When it dies this turn, ", "(?i)(target creature gets [^.]+? until end of turn\\.) when it dies this turn, ", "$1 When that creature dies this turn, "],
	["if they were a creature, return them", "(?i)when ~ dies, if they were a creature, return them to the battlefield\\. they're an artifact\\.",
		"When ~ dies, if it was a creature, return it to the battlefield under its owner's control. It's an artifact."],
	["Choose target creature you don't control. Each creature you control deals", "(?i)choose (target creature you don't control)\\. (each creature you control deals damage equal to its power to) that creature", "$2 $1"],
	["on the battlefield.", "(?i)(you may begin the game with) (?:him|her|them) (on the battlefield)", "$1 it $2"],
]
