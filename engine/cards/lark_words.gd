extends RefCounted
## Oracle text about what a card is, was, or is put onto: cards brought from a hand or a graveyard, a kind of counter handed on, new targets for
## everything on the stack, what happens "for each" of what the sentence before it did. Asked by MireWords after its own; what it writes is done by
## LarkEffects (abilities/lark_effects.gd).
## No class_name: preload it (OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords.MireWords.LarkWords).

const WrenWords := preload("res://engine/cards/wren_words.gd")

## [text that shows it's there, what it's found by, the plainer words] (ExtraWords.said_plainly)
const TEXT_SAME := [
	["You may look at it for as long as it remains exiled", "You may look at it for as long as it remains exiled", "You may look at that card for as long as it remains exiled"],
	["by sources of the last chosen color", "by sources of the last chosen color", "by sources of the chosen color"],
	["Each attacking creature gets", "^Each attacking creature gets", "Attacking creatures get"],
	["with mana value of that quality can't block", "with mana value of that quality", "with mana value of the chosen quality"],
	["for each opponent you attacked.", "if you attacked this turn, (.+) for each opponent you attacked\\.", "if you attacked this turn, $1 for each opponent you attacked this turn."],
	["You may play that card from exile this turn", "You may play that card from exile this turn", "You may play that card this turn"],
	["permanent spells you control are enchantments", "Nonland permanents you control and permanent spells you control are enchantments in addition to their other types\\.",
		"Nonland permanents you control are enchantments in addition to their other types.\nPermanent spells you control are enchantments in addition to their other types."],
	["deals that much damage to that creature's or spell's controller", "Whenever an? (\\w+) creature or spell deals damage, ~ deals that much damage to that creature's or spell's controller\\.",
		"Whenever a $1 creature deals damage, ~ deals that much damage to that creature's controller.\nWhenever a $1 spell deals damage, ~ deals that much damage to that spell's controller."],
	["then return a card from your graveyard to your hand for each card discarded this way", "Discard X cards, then return a card from your graveyard to your hand for each card discarded this way\\.",
		"Discard X cards. Return as many cards as you discarded from your graveyard to your hand."],
	["draw an additional card for each opponent who has", "draw an additional card for each opponent who has", "draw a card for each opponent who has"],
	["Whenever that creature attacks one of your opponents this turn", "Whenever that creature attacks one of your opponents this turn, ", "This turn, whenever that creature attacks one of your opponents, "],
	["When it dies under your control this turn", "When it dies under your control this turn, ", "This turn, when it dies under your control, "],
	["Add {B} or {G} for each permanent destroyed this way", "Add (\\{[WUBRG]\\}) or (\\{[WUBRG]\\}) for each permanent destroyed this way\\.",
		"Add X mana in any combination of $1 and/or $2, where X is the number of permanents destroyed this way."],
	["Disguise {5}{R}. This cost is reduced by", "(Disguise|Morph) (\\S+)\\. This cost is reduced by \\{1\\} for each ([^.(]+)\\.", "$1 $2\nTurning ~ face up costs {1} less for each $3."],
	["This cost is reduced by {1} for each instant and sorcery card", "(Disguise|Morph) (\\S+)\\. This cost is reduced by \\{1\\} for each ([^.(]+)\\.", "$1 $2\nTurning ~ face up costs {1} less for each $3."],
	["Exile the top card of your library: If the exiled card is", "Exile the top card of your library: If the exiled card is", "Exile the top card of your library: If the card exiled to pay is"],
	["You may look at the top card of your library any time\" and \"", "Equipped creature has \"You may look at the top card of your library any time\" and \"([^\"]+)\"",
		"While a creature you control wears ~, you may look at the top card of your library any time.\nEquipped creature has \"$1\""],
	["you may choose two. Each mode must target a different player", "you may choose two\\. Each mode must target a different player\\.", "choose two if you wish. Each mode must target a different player —"],
	["cards and reveal them, then roll a d20", "cards and reveal them, then roll a d20", "cards, reveal them and keep them aside. Roll a d20"],
	["you may pay {1} up to three times. When you do, choose up to that many", "you may pay (\\{\\d+\\}) up to three times\\. When you do, choose up to that many", "choose up to three, paying $1 for each"],
	["loses \"Prevent all damage that would be dealt to ~.\"", "Until end of turn, ~ loses \"Prevent all damage that would be dealt to ~\\.\"", "~'s protection from damage is off until end of turn."],
	["loses \"Prevent all damage that would be dealt to this creature.\"", "Until end of turn, (?:~|this creature) loses \"Prevent all damage that would be dealt to this creature\\.\"", "~'s protection from damage is off until end of turn."],
	["gains \"Creatures dealt damage by", "Until end of turn, ~ gains \"Creatures dealt damage by (?:~|this creature) this turn can't be regenerated this turn\\.\"", "This turn's creatures hurt by ~ can't be regenerated."],
	["Turn any number of target creatures with morph", "turn any number of target creatures with morph abilities other than ~ face down", "turn face down any number of other target creatures that have a morph ability"],
	["turn any number of target creatures with morph", "turn any number of target creatures with morph abilities other than ~ face down", "turn face down any number of other target creatures that have a morph ability"],
	["if enchanted Equipment is attached to a creature, destroy that creature", "if enchanted Equipment is attached to a creature, destroy that creature", "if enchanted Equipment is attached to a creature, destroy the creature wearing it"],
	["When you cast a spell with the chosen name for the first time this turn", "When you cast a spell with the chosen name for the first time this turn, ", "Your first spell with the chosen name this turn does this: "],
	["you may exile it and collect evidence", "you may exile it and collect evidence (\\d+)\\. If you do, return ~ to the battlefield tapped", "you may exile it with evidence worth $1 to bring it back tapped"],
	["put it into your hand or graveyard, then shuffle", "Search your library for an? (.+?) card, reveal it, put it into your hand or graveyard, then shuffle\\.",
		"Search your library for a $1 card to reveal, for your hand or graveyard."],
	["with flying and devour", "with flying and devour (\\d+)", "with flying and \"Devour $1\""],
	["if it has a single target, change the target to enchanted creature", "Whenever an opponent casts a spell, if it has a single target, change the target to enchanted creature if able",
		"Whenever an opponent casts a spell with a single target, change its single target to enchanted creature"],
	["Put a counter of that kind on each other creature you control", "Choose a kind of counter on a creature you control\\. Put a counter of that kind on each other creature you control\\.",
		"Put a counter of a kind that's on one creature you control on each of the others."],
	["you may reveal X black cards in your hand", "you may reveal X (\\w+) cards in your hand\\. If you do, target creature gets -X/-X until end of turn\\.",
		"reveal any number of $1 cards in your hand. Target creature gets -X/-X until end of turn, where X is the number of cards revealed this way."],
	["Until the end of your next turn, they can't phase in", "Until the end of your next turn, they can't phase in", "They stay phased out until the end of your next turn"],
	["Return target card from your graveyard to your hand. Put up to one other target card", "(Return target card from your graveyard to your hand\\. Put up to one other target card from your graveyard on top of your library\\.) Exile ~\\.\n(?:Adamant — )?If at least three green mana was spent to cast ~, instead return those cards to your hand and exile ~\\.",
		"$1 If at least three green mana was spent to cast ~, that card goes to your hand instead. Exile ~."],
	["for each time ~ was kicked. ~ deals X damage", "Choose any target, then choose another target for each time ~ was kicked\\. ~ deals X damage to each of them\\.", "~ deals X damage to any target and to another for each kick."],
	["Destroy all creatures with power greater than or equal to the chosen number", "Choose a number between (\\d+) and (\\d+)\\. Destroy all creatures with power greater than or equal to the chosen number\\.",
		"Destroy all creatures with at least as much power as a number you choose from $1 to $2."],
	["For each creature chosen this way, create a token that's a copy of it", "Choose target artifact creature you control\\. For each creature chosen this way, create a token that's a copy of it\\.",
		"Create a token that's a copy of target artifact creature you control."],
	["unless either one is a color the other isn't", "Destroy two target (\\w+ creatures) unless either one is a color the other isn't\\. They can't be regenerated\\.", "Destroy two target $1 if they're exactly the same colors. They can't be regenerated."],
	["another target permanent that shares one of those types with it", "Exchange control of target artifact or creature and another target permanent that shares one of those types with it",
		"Exchange control of target artifact or creature and another target one that shares one of those types with it"],
	["When its power becomes 20 this way, it deals 20 damage", "When its power becomes (\\d+) this way, it deals", "If its power is exactly $1 now, when that happens, ~ deals"],
	["creature defending player controls with power less than ~'s power", "target creature defending player controls with power less than ~'s power", "target creature with power less than ~'s power defending player controls"],
	["to target creature that was dealt damage this turn. When that creature dies this turn, flip ~", "When that creature dies this turn, flip ~", "When that creature dies this turn, turn ~ to its flipped side"],
	["each Spider and legendary creature you control", "each Spider and legendary creature you control", "each creature you control that's a Spider or legendary"],
	["choose one at random. If you discarded a card this turn, you choose one instead", "choose one at random\\. If you discarded a card this turn, you choose one instead", "choose one at random unless you discarded a card this turn"],
	["it can't attack or block. Otherwise, ~ has umbra armor", "As long as another player controls enchanted creature, it can't attack or block\\. Otherwise, ~ has umbra armor\\.",
		"As long as another player controls enchanted creature, it can't attack or block.\nAs long as you control enchanted creature, ~ has umbra armor."],
	["All Forests and all Saprolings are 1/1 green Saproling creatures and Forest lands", "All Forests and all Saprolings are 1/1 green Saproling creatures and Forest lands in addition to their other types\\.",
		"Each permanent that's a Forest or a Saproling is a 1/1 green Saproling creature and a Forest land in addition to its other types."],
	["Until your next turn, each creature attacks each combat if able and attacks a player other than you if able", "Until your next turn, each creature attacks each combat if able and attacks a player other than you if able",
		"Until your next turn, each creature attacks each combat if able, and someone other than you if able"],
	["turn the exiled card face up. If it's a creature card, put it onto the battlefield under your control", "turn the exiled card face up\\. If it's a creature card, put it onto the battlefield under your control", "the card exiled with ~ is turned face up, and a creature card among them comes onto the battlefield under your control"],
	["for any number of other spells and/or abilities", "you may choose new targets for any number of other spells and/or abilities", "you may aim any number of other spells and abilities anew"],
]


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _add(r: OracleIr, kind: String, params: Dictionary) -> bool:
	r._effects.append({"kind": kind, "params": params})
	return true


static func _things(r: OracleIr, words: String) -> Dictionary:
	return OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords._things(r, words)


static func _cards(r: OracleIr, words: String) -> Dictionary:
	return OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords._cards(r, words)


static func _cond(r: OracleIr, words: String) -> Dictionary:
	return OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords._cond(r, words)


## The params of the last effect when it's of that kind, else {}.
static func _last(r: OracleIr, kind: String) -> Dictionary:
	return r._effects[-1]["params"] if not r._effects.is_empty() and str(r._effects[-1]["kind"]) == kind else {}


static func _is_last(r: OracleIr, kind: String) -> bool:
	return not r._effects.is_empty() and str(r._effects[-1]["kind"]) == kind


## A target found by those words (creatures, permanents, cards): its slot, -1 when they aren't read.
static func _aim(r: OracleIr, words: String) -> int:
	var t0 := r._targets.size()
	if r._target(words) < 0 or r._targets.size() != t0 + 1:
		r._targets.resize(t0)
		return -1
	return t0


static func sentence(r: OracleIr, s: String) -> bool:
	return _counters(r, s) or _brought(r, s) or _aims(r, s) or _follow(r, s) or _become(r, s) or _others(r, s) or _more_aims(r, s) or _more(r, s) or WrenWords.sentence(r, s)


# --- Counters and what's left behind --------------------------------------------------------------------------------------

static func _counters(r: OracleIr, s: String) -> bool:
	if _m("^put a counter of a kind that's on one creature you control on each of the others$", s) != null:
		return _add(r, "SPREAD_KIND", {"query": {"type": "creature", "controller": "SOURCE_CONTROLLER"}})
	## "If that spell is a Lesson, put an additional +1/+1 counter on that land." (after earthbending it)
	var m := _m("^put an additional (\\S+) counter on that land$", s)
	if m != null:
		for i in range(r._effects.size() - 1, -1, -1):
			if str(r._effects[i]["kind"]) == "EARTHBEND":
				return _add(r, "PUT_COUNTER", {"target": int(r._effects[i]["params"]["target"]), "name": m.get_string(1), "n": 1})
		return false
	m = _m("^put an? (\\S+) counter on the creature tapped to pay ~'s additional cost$", s)
	if m != null and r._is_spell:
		return _add(r, "COUNTER_ON_PAID", {"name": m.get_string(1), "n": 1})
	return false


# --- Cards brought from a hand or a graveyard -------------------------------------------------------------------------------

static func _brought(r: OracleIr, s: String) -> bool:
	## "Put up to X land cards from your hand and/or graveyard onto the battlefield tapped."
	var m := _m("^put up to (\\w+) (.+?) cards from your hand and/or graveyard onto the battlefield( tapped)?$", s)
	if m != null:
		var n: Variant = r._amt(m.get_string(1))
		var what := _cards(r, m.get_string(2))
		return n != null and not what.is_empty() and _add(r, "BRING", {"zones": ["HAND", "GRAVEYARD"], "query": what, "n": n, "may": true, "tapped": m.get_string(3) != ""})
	## "put an Aura or Equipment card from your hand or graveyard onto the battlefield" (attached to ~: AttachWords._onto)
	m = _m("^(you may )?put an? (.+?) card from your hand or graveyard onto the battlefield( tapped)?( attached to ~)?$", s)
	if m != null:
		var one := _cards(r, m.get_string(2))
		return not one.is_empty() and _add(r, "BRING", {"zones": ["HAND", "GRAVEYARD"], "query": one, "n": 1, "tapped": m.get_string(3) != ""}.merged({"may": true} if m.get_string(1) != "" else {}) \
			.merged({"onto": {"self": true}} if m.get_string(4) != "" else {}))
	## "Search your library for up to two basic land cards, reveal them and keep them aside." + what a die says about them
	m = _m("^search your library for up to (\\w+) (.+?) cards, reveal them and keep them aside$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		var kept := _cards(r, m.get_string(2))
		return not kept.is_empty() and _add(r, "FIND_SOME", {"filter": kept, "n": OracleIr._num(m.get_string(1))})
	m = _m("^put (those cards|one of those cards) (into your hand|onto the battlefield tapped)( and the other into your hand)?, then shuffle$", s)
	if m != null and r._effects.any(func(f: Dictionary) -> bool: return str(f["kind"]) == "FIND_SOME") and (m.get_string(1).to_lower().begins_with("one")) == (m.get_string(3) != ""):
		return _add(r, "PLACE_FOUND", {"bf": 0 if m.get_string(2).contains("hand") else (1 if m.get_string(3) != "" else "ALL"), "tapped": not m.get_string(2).contains("hand")})
	## "Return up to two creature cards with total mana value 4 or less from your graveyard to the battlefield."
	m = _m("^return up to (\\w+) (.+?) cards with total mana value (\\d+) or less from your graveyard to the battlefield( tapped)?$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		var kind := _cards(r, m.get_string(2))
		return not kind.is_empty() and _add(r, "BRING", {"zones": ["GRAVEYARD"], "query": kind, "n": OracleIr._num(m.get_string(1)), "may": true, "total": int(m.get_string(3)), "tapped": m.get_string(4) != ""})
	## Dina's Guidance
	m = _m("^search your library for an? (.+?) card to reveal, for your hand or graveyard$", s)
	if m != null:
		var like := _cards(r, m.get_string(1))
		return not like.is_empty() and _add(r, "FIND_IN", {"who": "CONTROLLER", "filter": like, "reveal": true}) and _add(r, "FOUND_HOME", {}) and _add(r, "SHUFFLE", {})
	## "Return each Aura card from your graveyard to the battlefield. Only creatures can be enchanted this way."
	if _m("^only creatures can be enchanted this way$", s) != null and _is_last(r, "RETURN_ALL_GY"):
		_last(r, "RETURN_ALL_GY")["onto"] = {"choose": {"type": "creature"}}
		return true
	## Clone Shell, Summoner's Egg
	if _m("^the card exiled with ~ is turned face up, and a creature card among them comes onto the battlefield under your control$", s) != null:
		return _add(r, "SHOW_EXILED", {}) and _add(r, "PICK_EXILED", {"cards": "WITH", "all": true, "filter": {"type": "creature"}}) and _add(r, "EXILED_REST", {"cards": "IT", "to": "BATTLEFIELD"})
	## Once and Future: the card for the top of the library
	m = _m("^if (at least three green mana was spent to cast ~), that card goes to your hand instead$", s)
	if m != null and not r._effects.is_empty():
		var rich := _cond(r, m.get_string(1))
		var up: Dictionary = r._effects[-1]
		if rich.is_empty() or not up["params"].has("target"):
			return false
		return OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords._instead(r, "rich", rich, {"kind": "RETURN_FROM_GRAVEYARD", "params": {"target": int(up["params"]["target"]), "to": "HAND"}})
	return false


# --- Targets ----------------------------------------------------------------------------------------------------------------

static func _aims(r: OracleIr, s: String) -> bool:
	if _m("^you may aim any number of other spells and abilities anew$", s) != null:
		return _add(r, "RETARGET_ANY", {})
	if _m("^change its single target to enchanted creature$", s) != null and r._spell_trigger:
		return _add(r, "RETARGET", {"change": true, "to": "HOST", "if_aim": {"single": true}})
	## "X target blocked creatures assign their combat damage this turn as though they weren't blocked."
	var m := _m("^target (blocked creature|creature) assigns its combat damage this turn as though it weren't blocked$", s)
	if m != null:
		var struck := _aim(r, "target " + m.get_string(1))
		return struck >= 0 and _add(r, "PUMP", {"target": struck, "power": 0, "toughness": 0, "keywords": ["Assigns damage as though unblocked"], "duration": "END_OF_TURN"})
	## Comet Storm
	if _m("^~ deals X damage to any target and to another for each kick$", s) != null:
		var first := r._add_target("ANY_TARGET", {})
		r._targets[first]["times"] = {"expr": "TIMES_KICKED", "add": 1}
		return _add(r, "DEAL_DAMAGE", {"n": {"expr": "X"}, "target": first, "each_target": first})
	## "Destroy two target nonblack creatures if they're exactly the same colors."
	m = _m("^destroy two target (.+?)s if they're exactly the same colors$", s)
	if m != null:
		var a := _aim(r, "target " + m.get_string(1))
		var b := _aim(r, "target " + m.get_string(1))
		if a < 0 or b < 0:
			return false
		(r._targets[b]["query"] as Dictionary)["other"] = true
		var same := {"once": "same_colors", "is": {"done": {"expr": "SAME_COLORS", "a": a, "b": b}, "min": 1}}
		return _add(r, "DESTROY", {"target": a, "if_cond": same, "no_regen": true}) and _add(r, "DESTROY", {"target": b, "if_cond": same.duplicate(true), "no_regen": true})
	if _m("^exchange control of target artifact or creature and another target one that shares one of those types with it$", s) != null:
		var one := _aim(r, "target artifact or creature")
		var two := r._add_target("PERMANENT", {"type_any": ["artifact", "creature"]})
		if one < 0:
			return false
		r._targets[two]["relation"] = "SHARED_TYPE"
		r._targets[two]["of_types"] = ["artifact", "creature"]
		return _add(r, "EXCHANGE_CONTROL", {"a": one, "b": two, "duration": ""})
	## "~ deals 20 damage to any target when that happens"
	m = _m("^if its power is exactly (\\d+) now, when that happens, (~ deals .+)$", s)
	if m != null:
		var refl: Dictionary = r._reflexive(m.get_string(2))
		if refl.is_empty():
			return false
		(refl["params"] as Dictionary)["if_cond"] = {"done": {"expr": "SELF_POWER"}, "min": int(m.get_string(1)), "max": int(m.get_string(1))}
		r._effects.append(refl)
		return true
	return false


# --- What follows from the sentence before -------------------------------------------------------------------------------------

static func _follow(r: OracleIr, s: String) -> bool:
	if _m("^if you lost life this way, draw that many cards$", s) != null and _is_last(r, "EXCHANGE_LIFE"):
		var after := {"n": {"expr": "SWAP_LOST"}}
		if _last(r, "EXCHANGE_LIFE").has("if_link"):
			after["if_link"] = _last(r, "EXCHANGE_LIFE")["if_link"]
		return _add(r, "DRAW", after)
	## "Until end of turn, you may play cards exiled with ~. Spells you cast this way cost {2} less to cast."
	var m := _m("^spells you cast this way cost \\{(\\d+)\\} less to cast$", s)
	if m != null and _is_last(r, "PERMIT"):
		_last(r, "PERMIT")["less"] = int(m.get_string(1))
		return true
	## Chandra, Chill of Compliance
	m = _m("^if you put an? (.+?) card into your graveyard this way, put that card into your hand$", s)
	if m != null and _is_last(r, "SURVEIL"):
		var kind := _cards(r, m.get_string(1))
		return not kind.is_empty() and _add(r, "BINNED_BACK", {"filter": kind})
	## "Surveil 2. Then for each card you put on top of your library, you draw a card and you lose 3 life."
	m = _m("^(?:then )?for each card you put on top of your library(?: this way)?, you draw a card and you lose (\\d+) life$", s)
	if m != null and _is_last(r, "SURVEIL"):
		return _add(r, "DRAW", {"n": {"expr": "KEPT_ON_TOP"}}) and _add(r, "LOSE_LIFE", {"n": {"expr": "KEPT_ON_TOP", "mult": int(m.get_string(1))}, "who": "CONTROLLER"})
	if _m("^they stay phased out until the end of your next turn$", s) != null and _is_last(r, "PHASE_OUT"):
		_last(r, "PHASE_OUT")["held"] = "YOUR_NEXT_TURN"
		return true
	## "You gain 2 life for each green mana symbol in those cards' mana costs."
	m = _m("^you gain (\\d+) life for each (white|blue|black|red|green) mana symbol in those cards' mana costs$", s)
	if m != null and _is_last(r, "DO_SOME") and str(_last(r, "DO_SOME").get("act", "")) == "REVEAL":
		var key := str(_last(r, "DO_SOME").get_or_add("tally", "some_%d" % r._effects.size()))
		return _add(r, "GAIN_LIFE", {"n": {"expr": "PIPS_OF", "key": key, "color": OracleIr.COLOR_LETTERS[m.get_string(2).to_lower()], "mult": int(m.get_string(1))}})
	## "When that creature dies this turn, turn ~ to its flipped side."
	m = _m("^turn @(\\d*) to its flipped side$", s)
	if m != null:
		return _add(r, "FLIP", {"obj": int(m.get_string(1))})
	## "Whenever that creature attacks one of your opponents this turn, you draw a card."
	m = _m("^this turn, whenever that creature attacks one of your opponents, (.+)$", s)
	if m != null and _is_last(r, "GOAD") and _last(r, "GOAD").has("target"):
		var says := "Whenever ~ attacks one of your opponents, %s." % m.get_string(1)
		if not OracleIr.emblem_reads(says):
			return false
		return _add(r, "PUMP", {"power": 0, "toughness": 0, "keywords": [], "grant_text": says, "watch": true, "duration": "END_OF_TURN", "target": int(_last(r, "GOAD")["target"])})
	if _m("^that card deals damage equal to its power to ~$", s) != null and (_is_last(r, "EXILE_CARD") or _is_last(r, "GRAVE_CARD_MOVE")):
		return _add(r, "CARD_BITES", {})
	return false


# --- Whom and what it's about ----------------------------------------------------------------------------------------------------

## A PUMP for each creature of the slot.
static func _each_of(slot: int, params: Dictionary) -> Dictionary:
	return {"target": slot, "each_target": slot, "power": 0, "toughness": 0, "duration": "END_OF_TURN"}.merged(params, true)


static func _more_aims(r: OracleIr, s: String) -> bool:
	## "~ deals 3 damage to target creature or player." (not a planeswalker or battle)
	var m := _m("^(~ deals .+? damage to) target (attacking )?creature or player$", s)
	if m != null:
		var t0 := r._targets.size()
		if not r._try(m.get_string(1) + " any target") or r._targets.size() != t0 + 1 or str(r._targets[t0]["kind"]) != "ANY_TARGET":
			return false
		r._targets[t0]["query"] = {"living": true}.merged({"creature_is": {"type": "creature", "attacking": true}} if m.get_string(2) != "" else {})
		return true
	## Outmaneuver
	if _m("^X target blocked creatures assign their combat damage this turn as though they weren't blocked$", s) != null:
		var struck := _aim(r, "target blocked creature")
		if struck < 0:
			return false
		r._targets[struck]["times"] = {"expr": "X"}
		return _add(r, "PUMP", _each_of(struck, {"keywords": ["Assigns damage as though unblocked"]}))
	## "Gain control of target creature if its power is less than or equal to the number of colors of mana spent to cast ~."
	m = _m("^gain control of (target .+?) if its power is less than or equal to (the number of .+)$", s)
	if m != null:
		var most: Variant = r._amount_phrase(m.get_string(2))
		var got := _aim(r, m.get_string(1)) if most is Dictionary else -1
		return got >= 0 and _add(r, "GAIN_CONTROL", {"target": got, "duration": "", "if_target_matches": {"target": got, "query": {"limits": {"power_max": most}}}})
	## "Put a stun counter on each of those creatures you don't control."
	m = _m("^put an? (\\S+) counter on (?:it|that creature|each of those creatures|each of them) you don't control$", s)
	if m != null and not r._effects.is_empty() and r._effects[-1]["params"].has("target"):
		var those := int(r._effects[-1]["params"]["target"])
		return _add(r, "PUT_COUNTER", {"name": m.get_string(1).to_lower(), "n": 1, "target": those, "if_target_matches": {"target": those, "query": {"controller": "OPPONENT"}}} \
			.merged({"each_target": those} if r._effects[-1]["params"].has("each_target") else {}))
	## "Return those cards to your hand." (cards of your graveyard, each a target)
	if _m("^copy each card exiled with ~$", s) != null:
		return _add(r, "COPY_CARD", {"cards": "WITH"})
	if _m("^return those cards to your hand$", s) != null and _yard_targets(r):
		for i in r._targets.size():
			_add(r, "GRAVE_CARD_MOVE", {"target": i, "to": "HAND"})
		return true
	## a group of targets after another target ("Destroy target planeswalker. Tap up to five target permanents that player controls.")
	if _group_after(r, s):
		return true
	## Weaver of Lies
	if _m("^turn face down any number of other target creatures that have a morph ability$", s) != null:
		var down := r._add_target("PERMANENT", {"type": "creature", "morphs": true, "other": true})
		r._targets[down].merge({"any_number": true, "optional": true})
		return _add(r, "FACE_DOWN", {"target": down, "each_target": down})
	## "Put any number of target artifact cards from target player's graveyard on top of their library in any order." (the last one chosen is on top)
	m = _m("^put (any number of|an?) target (?:(.+?) )?cards? from target player's graveyard on top of their library(?: in any order)?$", s)
	if m != null and r._targets.is_empty():
		var kind := _cards(r, m.get_string(2)) if m.get_string(2) != "" else {}
		if m.get_string(2) != "" and kind.is_empty():
			return false
		r._add_target("PLAYER", {})
		var card := r._add_target("CARD_IN_ZONE", kind.merged({"zone": "GRAVEYARD"}))
		r._targets[card]["relation"] = "YARD_OF_TARGET"
		if m.get_string(1).to_lower() == "any number of":
			r._targets[card].merge({"any_number": true, "optional": true})
			return _add(r, "GRAVE_CARD_MOVE", {"target": card, "to": "LIBRARY_TOP", "each_target": card})
		return _add(r, "GRAVE_CARD_MOVE", {"target": card, "to": "LIBRARY_TOP"})
	## "Exile up to one other target creature from the battlefield or creature card from a graveyard."
	m = _m("^exile (up to one )?(other )?target creature from the battlefield or creature card from a graveyard$", s)
	if m != null:
		var here := {"type": "creature"}.merged({"other": true} if m.get_string(2) != "" else {})
		var there := r._add_target("PERMANENT", here)
		r._targets[there]["either"] = [{"kind": "PERMANENT", "query": here.duplicate()}, {"kind": "CARD_IN_ZONE", "query": {"zone": "GRAVEYARD", "type": "creature"}}]
		if m.get_string(1) != "":
			r._targets[there]["optional"] = true
		return _add(r, "MOVE_ZONE", {"target": there, "to": "EXILE"})
	## "{T}: The next time target creature adapts this turn, it adapts as though it had no +1/+1 counters on it."
	if _m("^the next time target creature adapts this turn, it adapts as though it had no \\+1/\\+1 counters on it$", s) != null:
		return _add(r, "ADAPTS_ANYWAY", {"target": _aim(r, "target creature")})
	## "exchange its power and the power of target creature it's blocking until end of combat"
	m = _m("^exchange (?:its|~'s) power and the power of (target creature(?: it's blocking)?) until end of combat$", s)
	if m != null:
		var foe := _aim(r, m.get_string(1))
		return foe >= 0 and _add(r, "SWAP_POWER", {"target": foe})
	## "If the top card of target player's graveyard is a creature card, put that card on top of that player's library."
	m = _m("^if the top card of target player's graveyard is an? (.+?) card, put that card on top of that player's library$", s)
	if m != null and r._targets.is_empty():
		var top := _cards(r, m.get_string(1))
		if top.is_empty():
			return false
		r._add_target("PLAYER", {})
		return _add(r, "YARD_TOP_UP", {"who": "TARGET_0", "filter": top})
	## "Target player reveals their hand and discards all cards of each of the sacrificed creature's colors."
	if _m("^target player reveals their hand and discards all cards of each of the sacrificed creature's colors$", s) != null and r._targets.is_empty():
		r._add_target("PLAYER", {})
		return _add(r, "DROP_COLORS", {"who": "TARGET_0"})
	return false


static func _yard_targets(r: OracleIr) -> bool:
	return not r._targets.is_empty() and r._targets.all(func(t: Dictionary) -> bool: return str(t["kind"]) == "CARD_IN_ZONE")


## Reads "Tap up to five target permanents [that player controls]" by itself and moves its slots behind the ones there already are.
static func _group_after(r: OracleIr, s: String) -> bool:
	if r._targets.is_empty() or r._in_group or _m("\\b(?:up to \\w+|any number of|two|three|four|five|x) (?:other )?target\\b", s) == null \
			or not OracleIr._repeats_last(r._targets + [{}]):
		return false
	var theirs := _m("^(.+ target [a-z ]+?)(?: that player controls| they control)$", s)
	var said := theirs.get_string(1) if theirs != null else s
	if _m("\\b(?:that player|they|them|it|its|their|that creature|those creatures|that card)\\b", said) != null:
		return false
	if theirs != null and str(r._targets[-1]["kind"]) != "PLAYER":
		return false
	var apart := OracleIr.new()
	r._context_to(apart)
	if not apart._target_group(said + ".", OracleIr._GROUP_FREE) and not apart._target_group(said + ".", OracleIr._GROUP_FIXED):
		return false
	if OracleIr.has_note(apart._effects) or apart._targets.is_empty():
		return false
	var by := r._targets.size()
	for slot in apart._targets:
		(slot as Dictionary)["id"] = r._targets.size()
		if theirs != null:
			if (slot as Dictionary).has("relation"):
				return false
			slot["relation"] = "OF_SEAT"
			slot["seat_slot"] = by - 1
		r._targets.append(slot)
	for fx in apart._effects:
		_shift(fx["params"], by)
		r._effects.append(fx)
	return true


## Moves every mention of a target slot by `by` (not inside abilities that have targets of their own).
static func _shift(v: Variant, by: int) -> void:
	if v is Array:
		for x in v:
			_shift(x, by)
	if not (v is Dictionary):
		return
	for k in (v as Dictionary):
		if str(k) == "ability":
			continue
		var was: Variant = v[k]
		if str(k) in ["target", "each_target", "of_slot", "but_target", "slot"] and (was is int or was is float):
			v[k] = int(was) + by
		elif was is String and _m("^(?:CONTROLLER_OF_|OWNER_OF_)?TARGET_\\d+$", was) != null:
			v[k] = str(was).left(str(was).rfind("_") + 1) + str(int(str(was).get_slice("_", str(was).get_slice_count("_") - 1)) + by)
		else:
			_shift(was, by)


## "a land or double-faced card": null when it isn't a list like that
static func two_faced(r: OracleIr, words: String) -> Variant:
	var m := _m("^(?:(.+) or )?double-faced$", words)
	if m == null:
		return null
	if m.get_string(1) == "":
		return {"two_faced": true}
	var other: Variant = r._card_filter(m.get_string(1))
	return {"any": [other, {"two_faced": true}]} if other is Dictionary else null


## The sentences that need more than a word or two.
static func _more(r: OracleIr, s: String) -> bool:
	if _m("^return as many cards as you discarded from your graveyard to your hand$", s) != null and _is_last(r, "DISCARD"):
		return _add(r, "TAKE_CARDS", {"pool": "YOURS", "filter": {}, "n": {"expr": "DISCARDED_COUNT"}, "to": "HAND"})
	var m := _m("^double the number of each kind of counter on each creature you control that's an? ([a-z]+) or legendary$", s)
	if m != null and SubtypeDb.is_creature_type(m.get_string(1)):
		return _add(r, "DOUBLE_COUNTERS", {"every_kind": true, "each": {"controller": "SOURCE_CONTROLLER", "type": "creature", "any": [{"subtype": SubtypeDb.canonical(m.get_string(1))}, {"legendary": true}]}})
	## (whoever exiled their own card face down may look at it anyway: TableView)
	if _m("^you may look at that card for as long as it remains exiled$", s) != null and _is_last(r, "EXILE_FROM") and bool(_last(r, "EXILE_FROM").get("face_down", false)) \
			and _last(r, "EXILE_FROM").get("zones", []) == ["HAND"] and not _last(r, "EXILE_FROM").has("who"):
		return true
	m = _m("^target opponent skips their next X turns, where X is the number of coins that came up heads$", s)
	if m != null and _is_last(r, "FLIP_COINS"):
		var whom := r._add_target("PLAYER", {"opponent": true})
		return _add(r, "SKIP", {"what": "TURN", "n": {"expr": "FLIPS_WON"}, "who": "TARGET_%d" % whom})
	## "~ deals 1 damage to each opponent and each battle they protect."
	m = _m("^(~ deals \\d+ damage to) each opponent and each battle they protect$", s)
	if m != null:
		return r._clause(m.get_string(1) + " each opponent") and r._clause(m.get_string(1) + " each battle an opponent protects")
	m = _m("^~ deals (\\d+) damage to each battle an opponent protects$", s)
	if m != null:
		return _add(r, "DEAL_DAMAGE_EACH", {"n": int(m.get_string(1)), "query": {"type": "battle", "guarded": "OPPONENT"}})
	## "Whenever you cast a spell that targets one or more creatures, those creatures gain flying until end of turn."
	m = _m("^those creatures (gain|get) (.+) until end of turn$", s)
	if m != null and r._event_on == "SPELL_CAST" and r._targets.is_empty() and r._effects.is_empty():
		if not r._clause("creatures you control %s %s until end of turn" % [m.get_string(1), m.get_string(2)]) or not _last(r, "PUMP").has("each"):
			return false
		_last(r, "PUMP")["each"] = {"type": "creature", "aimed": true}
		return true
	## "When ~ dies, the base power and toughness of each creature that dealt damage to it this turn become 0/2."
	m = _m("^the base power and toughness of each creature that dealt damage to it this turn become (\\d+)/(\\d+)$", s)
	if m != null and r._event_on == "DIES":
		return _add(r, "HITTERS_BECOME", {"base_pt": [int(m.get_string(1)), int(m.get_string(2))]})
	m = _m("^this turn, when it dies under your control, (.+)$", s)
	if m != null and _last(r, "PUMP").has("target"):
		var says := "When ~ dies under your control, %s." % m.get_string(1)
		return OracleIr.emblem_reads(says) and _add(r, "PUMP", {"power": 0, "toughness": 0, "keywords": [], "grant_text": says, "watch": true, "duration": "END_OF_TURN", "target": int(_last(r, "PUMP")["target"])})
	m = _m("^your first spell with the chosen name this turn does this: (.+)$", s)
	if m != null:
		var told := "Whenever you cast a spell with the chosen name, %s." % m.get_string(1)
		return OracleIr.emblem_reads(told) and _add(r, "WATCH", {"text": told, "until": "END_OF_TURN", "once": true, "if_cond": {"done": {"expr": "CHOSEN_CAST"}, "min": 0, "max": 0}})
	if _m("^~'s protection from damage is off until end of turn$", s) != null:
		return _add(r, "SHIELD_OFF", {})
	if _m("^this turn's creatures hurt by ~ can't be regenerated$", s) != null:
		return _add(r, "HITS_STAY", {})
	if _m("^destroy the creature wearing it$", s) != null:
		return _add(r, "WEARER_DIES", {})
	m = _m("^you may exile it with evidence worth (\\d+) to bring it back tapped$", s)
	if m != null:
		return _add(r, "RISE_BY_EVIDENCE", {"n": int(m.get_string(1))})
	## "it's goaded for as long as they control it" (it has just been given away)
	if _m("^it's goaded for as long as they control it$", s) != null and _is_last(r, "GAIN_CONTROL"):
		return _add(r, "GOAD_HELD", {})
	## "you may cast it from your graveyard as an Adventure until the end of your next turn"
	if _m("^you may cast it from your graveyard as an Adventure until the end of your next turn$", s) != null:
		return _add(r, "PERMIT", {"cards": "SELF_YARD", "who": "CONTROLLER", "until": "NEXT_TURN", "cast_only": true, "as": "adventure"})
	## "Choose an exiled card used to craft ~ at random." (they're exiled with it)
	if _m("^choose an exiled card used to craft ~ at random$", s) != null:
		return _add(r, "PICK_EXILED", {"cards": "WITH", "random": true, "n": 1})
	## "Exile one of the creatures it's fighting" (Godsend: the equipped creature's)
	if _m("^exile one of those creatures$", s) != null and r._event_on in ["BLOCKS", "BECOMES_BLOCKED"] and r._host_event:
		return _add(r, "FOE_EXILED", {})
	## "put them onto the battlefield tapped" (the cards that were just put into your graveyard)
	if _m("^put them onto the battlefield tapped$", s) != null and r._event_on == "CARD_TO_GY_ANY":
		return _add(r, "GROUP_BACK", {"tapped": true})
	if _m("^~ becomes that color until end of turn$", s) != null and _is_last(r, "ADD_MANA"):
		return _add(r, "MANA_HUE", {})
	if _m("^~ becomes the creature type of your choice in addition to its other types until end of turn$", s) != null:
		return _add(r, "CHOOSE_TYPE", {}) and _add(r, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": [], "add_subtypes": ["$chosen"], "duration": "END_OF_TURN"})
	return false


# --- What it becomes --------------------------------------------------------------------------------------------------------

static func _become(r: OracleIr, s: String) -> bool:
	## "Target nontoken creature becomes a 6/6 legendary Horror creature named Fenric and loses all abilities."
	var m := _m("^(target .+?) becomes an? (\\d+)/(\\d+) legendary ([a-z]+) creature named ([A-Z][A-Za-z' ]*?) and loses all abilities$", s)
	if m != null:
		if not r._clause("%s becomes a %s/%s %s creature and loses all abilities" % [m.get_string(1), m.get_string(2), m.get_string(3), m.get_string(4)]) or _last(r, "PUMP").is_empty():
			return false
		var ch: Dictionary = _last(r, "PUMP").get_or_add("change", {})
		ch["name"] = m.get_string(5)
		ch["super_add"] = ["Legendary"]
		return true
	## "Another target creature you control gains protection from the card type of your choice until end of turn."
	m = _m("^((?:another )?target .+?) gains protection from the card type of your choice until end of turn$", s)
	if m != null:
		var slot := _aim(r, m.get_string(1))
		return slot >= 0 and _add(r, "PROTECT_KIND", {"target": slot})
	## "Until end of turn, target non-Brushwagg creature gets +1/+1 for each supertype, card type, and subtype it has."
	m = _m("^until end of turn, (target .+?) gets \\+1/\\+1 for each supertype, card type, and subtype it has$", s)
	if m != null:
		var big := _aim(r, m.get_string(1))
		var words := {"expr": "TYPE_WORDS", "target": big}
		return big >= 0 and _add(r, "PUMP", {"target": big, "power": words, "toughness": words.duplicate(), "duration": "END_OF_TURN"})
	return false


# --- One of a kind -------------------------------------------------------------------------------------------------------------

static func _others(r: OracleIr, s: String) -> bool:
	var m := _m("^destroy all creatures with at least as much power as a number you choose from (\\d+) to (\\d+)$", s)
	if m != null:
		return _add(r, "PICK_NUMBER", {"min": int(m.get_string(1)), "max": int(m.get_string(2))}) \
			and _add(r, "DESTROY_ALL", {"query": {"type": "creature", "limits": {"power_min": {"expr": "PICKED_NUMBER"}}}})
	if _m("^each player reveals their hand, chooses one card of each color from it, then discards all other nonland cards$", s) != null:
		return _add(r, "KEEP_A_COLOR", {})
	## "Until your next turn, each creature attacks each combat if able, and someone other than you if able."
	if _m("^until your next turn, each creature attacks each combat if able, and someone other than you if able$", s) != null:
		return _add(r, "PUMP", {"each": {"type": "creature"}, "power": 0, "toughness": 0, "keywords": ["Must attack", "Attacks others"], "duration": "UNTIL_YOUR_NEXT_TURN"})
	## "This turn, whenever an attacking creature deals combat damage to you, it deals that much damage to its controller."
	if _m("^this turn, whenever an attacking creature deals combat damage to you, it deals that much damage to its controller$", s) != null:
		return _add(r, "WATCH", {"text": "Whenever an attacking creature deals combat damage to you, it deals that much damage to its controller.", "until": "END_OF_TURN"})
	if _m("^it deals that much damage to its controller$", s) != null and r._event_on == "SOURCE_DAMAGE" and r._amount_event:
		return _add(r, "DEALER_BITES", {})
	## "for each 1 life you lost, sacrifice a permanent other than ~ unless you discard a card"
	if _m("^for each 1 life you lost, sacrifice a permanent other than ~ unless you discard a card$", s) != null and r._amount_event:
		return _add(r, "PAY_FOR_EACH", {"n": {"expr": "EVENT_AMOUNT"}})
	## "destroy target permanent unless its controller has ~ deal damage to them equal to his power"
	m = _m("^(destroy target .+?) unless its controller has ~ deal damage to them equal to (?:its|his|her|their) power$", s)
	if m != null and r._targets.is_empty():
		var inner := OracleIr.new()
		r._context_to(inner)
		if not inner._clause(m.get_string(1)) or inner._effects.size() != 1 or inner._targets.size() != 1:
			return false
		r._targets.append_array(inner._targets)
		return _add(r, "AS_PLAYERS", {"who": "CONTROLLER_OF_TARGET_0", "link": "struck", "may": true, "prompt": "Take damage equal to its power to keep that permanent?",
			"do": [{"kind": "DEAL_DAMAGE", "params": {"n": {"expr": "SELF_POWER"}, "who": "CONTROLLER", "as_seat": true}}], "else": inner._effects})
	## "copy each exiled card you own with a kick counter on it. You may cast the copies."
	m = _m("^copy each exiled card you own with an? ([a-z]+) counter on it$", s)
	if m != null:
		return _add(r, "COPY_CARD", {"cards": "MINE_WITH:" + m.get_string(1).to_lower()})
	m = _m("^you may cast a spell from among cards in exile with ([a-z]+) counters on them without paying its mana cost$", s)
	if m != null:
		return _add(r, "CAST_EXILED", {"cards": "ANY_WITH:" + m.get_string(1).to_lower()})
	return false


# --- Amounts, conditions, headers, lines ---------------------------------------------------------------------------------------

static func amount(r: OracleIr, p: String) -> Variant:
	if _m("^the number of coins that (?:came|come) up heads$", p) != null and r._effects.any(func(f: Dictionary) -> bool: return str(f["kind"]) == "FLIP_COINS"):
		return {"expr": "FLIPS_WON"}
	if _m("^the total number of rad counters among players$", p) != null:
		return {"expr": "RAD_ALL"}
	if _m("^that player's life total as the turn began$", p) != null and r._player_event:
		return {"expr": "LIFE_AT_TURN_START"}
	## "+1/+0 for each {B} or {R} spent this way" (its cumulative upkeep)
	var m := _m("^(?:the number of )?\\{([wubrg])\\} or \\{([wubrg])\\} spent this way$", p)
	if m != null and r._event_on == "EV_DID":
		return {"expr": "UPKEEP_SPENT", "colors": [m.get_string(1).to_upper(), m.get_string(2).to_upper()]}
	if _m("^the discarded card's mana value$", p) != null:
		return {"expr": "COST_DISCARD_MV"}
	if _m("^(?:the total mana value of those cards|their total mana value)$", p) != null and _yard_targets(r):
		return {"expr": "SUM", "of": range(r._targets.size()).map(func(i: int) -> Dictionary: return {"expr": "TARGET_MV", "target": i})}
	return WrenWords.amount(r, p)


static func count(r: OracleIr, phrase: String) -> Variant:
	var spent := _m("^\\{([wubrg])\\} or \\{([wubrg])\\} spent this way$", phrase)
	if spent != null and r._event_on == "EV_DID":
		return amount(r, phrase)
	## "draw an additional card for each opponent who has one or fewer cards in hand"
	var m := _m("^opponents? who (?:has|have) (\\w+) or fewer cards in hand$", phrase)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"expr": "SEATS_SHORT", "max": OracleIr._num(m.get_string(1))}
	m = _m("^different mana costs? among (.+)$", phrase)
	if m != null:
		var among: Variant = OracleIr.new()._count_expr(m.get_string(1))
		if among is Dictionary and (among as Dictionary).has("query"):
			return {"expr": "DISTINCT_STAT", "stat": "mana cost", "among": among["query"]}
	return WrenWords.count(r, phrase)


static func condition(r: OracleIr, t: String) -> Dictionary:
	## "it entered from your library or was cast from your library"
	if _m("^it entered from your library or was cast from your library$", t) != null:
		return {"is": {"entered_from": "LIBRARY", "owner": "SOURCE_CONTROLLER"}}

	## "a Pirate and a Vehicle attacked this combat"
	var m := _m("^an? (\\S+) and an? (\\S+) attacked this combat$", t)
	if m != null and r._event_on == "ATTACKS":
		var kinds := [SubtypeDb.canonical(m.get_string(1)), SubtypeDb.canonical(m.get_string(2))]
		if kinds.has(""):
			return {}
		return {"every": kinds.map(func(k: String) -> Dictionary: return {"controls": {"subtype": k, "attacking": true, "controller": "SOURCE_CONTROLLER"}, "min": 1})}
	m = _m("^defending player controls (\\w+) or more creatures that share a creature type$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"amount": {"expr": "MOST_ALIKE", "among": {"controller": "OPPONENT", "type": "creature"}}, "n_min": OracleIr._num(m.get_string(1))}
	if _m("^enchanted equipment is attached to a creature$", t) != null:
		return {"host_is": {"attached": true}}
	## "If the exiled card is a snow land, ..." (the ability's cost exiled it), "If the modified creature was sacrificed, ..."
	m = _m("^the card exiled to pay is an? (snow )?(.+?)(?: card)?$", t)
	if m != null:
		var paid := _cards(r, m.get_string(2))
		return {} if paid.is_empty() else {"done": {"expr": "PAID_FITS", "query": paid.merged({"snow": true} if m.get_string(1) != "" else {})}, "min": 1}
	if _m("^the modified creature was sacrificed$", t) != null:
		return {"done": {"expr": "PAID_FITS", "query": {"modified": true}}, "min": 1}
	if _m("^(?:you|you've) sacrificed a nontoken permanent this turn$", t) != null:
		return {"sacrificed": "nontoken"}
	m = _m("^that spell is an? ([a-z]+)$", t)
	if m != null and SubtypeDb.canonical(m.get_string(1)) != "" and r._event_on == "SPELL_CAST":
		return {"of_trigger": {"self_is": {"subtype": SubtypeDb.canonical(m.get_string(1))}}}
	return WrenWords.condition(r, t)


static func header(r: OracleIr, h: String) -> Dictionary:
	var s := RegEx.create_from_string("(?i)^when(?:ever)? ").sub(h, "")
	var m := _m("^(.+ casts? an? .*spell) with a single target$", s)
	if m != null:
		var plain := r._header(m.get_string(1))
		if str(plain.get("on", "")) != "SPELL_CAST" or not plain.get("filter") is Dictionary:
			return {}
		plain["filter"]["one_target"] = true
		return plain
	## "Whenever a player casts a spell with mana value equal to the number of charge counters on ~, ..."
	m = _m("^(.+ casts? an? .*spell) with mana value equal to (the number of .+)$", s)
	if m != null:
		var worth: Variant = OracleIr.new()._amount_phrase(m.get_string(2))
		var bare := r._header(m.get_string(1))
		if not (worth is Dictionary) or str(bare.get("on", "")) != "SPELL_CAST" or not bare.get("filter") is Dictionary:
			return {}
		bare["filter"]["mv_now"] = worth
		return bare
	## "Whenever you cast a spell with {H} in its mana cost, ..." ({H}: any Phyrexian mana symbol, CR 107.4)
	m = _m("^(.+ casts? an? .*spell) with \\{h\\} in its mana cost$", s)
	if m != null:
		var hot := r._header(m.get_string(1))
		if str(hot.get("on", "")) != "SPELL_CAST" or not hot.get("filter") is Dictionary:
			return {}
		(hot["filter"].get_or_add("query", {}) as Dictionary)["phyrexian_cost"] = true
		return hot
	m = _m("^a player doesn't pay ~'s cumulative upkeep$", s)
	if m != null:
		return {"on": "EV_DID", "who": "ANY", "scope": "SELF", "is": {"upkeep_unpaid": true}}
	if _m("^~'s cumulative upkeep is paid$", s) != null:
		return {"on": "EV_DID", "who": "ANY", "scope": "SELF", "is": {"upkeep_paid": true}}
	return WrenWords.header(r, h)


## A line read as a plainer one with a cut-off part put back, [] when that isn't one whole ability.
static func _plain(def: CardDefinition, text: String) -> Array:
	var got := OracleIr._read_clean(def, text)
	return got if got.size() == 1 and not OracleIr.has_note(got) else []


static func _at_enter(effects: Array) -> Array:
	return [{"kind": "TRIGGERED", "costs": [], "targets": [], "restrictions": [], "trigger": {"on": "AS_ENTERS"}, "effects": effects}]


## Lines about costs, choices as it enters, and what others give it.
static func _more_lines(def: CardDefinition, t: String) -> Array:
	var letters: Dictionary = OracleIr.COLOR_LETTERS
	## "As long as you control enchanted creature, ~ has umbra armor."
	if _m("^as long as you control enchanted creature, ~ has umbra armor\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "umbra": true, "condition": {"host_yours": true}})]
	var m := _m("^as long as you control enchanted (creature|permanent|artifact|land), (~ has .+)$", t)
	if m != null:
		var own := _plain(def, "As long as you control a creature, " + m.get_string(2))
		if own.is_empty() or not (own[0].get("static") is Dictionary) or not (own[0]["static"] as Dictionary).has("condition"):
			return []
		own[0]["static"]["condition"] = {"host_yours": true}
		return own
	## "Permanent spells you control are enchantments in addition to their other types."
	m = _m("^permanent spells you control are (artifact|enchantment)s in addition to their other types\\.?$", t)
	if m != null:
		return [OracleIr._st({"scope": "ALL", "query": {"permanent": true, "controller": "SOURCE_CONTROLLER"}, "card_add": [m.get_string(1).capitalize()], "elsewhere": true, "only_zone": "STACK"})]
	## "Turning ~ face up costs {1} less for each instant and sorcery card in your graveyard."
	m = _m("^turning ~ face up costs \\{1\\} less for each (.+?)\\.?$", t)
	if m != null:
		var off: Variant = OracleIr.new()._count_expr(m.get_string(1))
		return [OracleIr._st({"scope": "NONE", "turn_up_less": off})] if off is Dictionary and OracleIr.words_known(off) else []
	m = _m("^while a creature you control wears ~, you may look at the top card of your library any time\\.?$", t)
	if m != null:
		return [OracleIr._st({"scope": "NONE", "top_seen": true, "condition": {"every": [{"host_is": {"type": "creature"}}, {"host_yours": true}]}})]
	## "Whenever you scry, if you control an Island, you may exile ~ from your graveyard. If you do, draw a card."
	m = _m("^(when(?:ever)? .+?), you may exile ~ from your graveyard\\. if you do, (.+)$", t)
	if m != null:
		var late := _plain(def, "%s, %s" % [m.get_string(1), m.get_string(2)])
		if late.is_empty() or str(late[0]["kind"]) != "TRIGGERED" or late[0]["trigger"].has("zone"):
			return []
		late[0]["trigger"]["zone"] = "GRAVEYARD"
		for fx in late[0]["effects"]:
			if fx["params"].has("did_link") or fx["params"].has("if_link"):
				return []
			fx["params"]["if_link"] = "left_yard"
		late[0]["effects"] = [{"kind": "LEAVE_YARD", "params": {"link": "left_yard"}}] + late[0]["effects"]
		return late
	## "As ~ enters, each opponent reveals their hand. You choose the name of a nonland card revealed this way."
	if _m("^as ~ enters, each opponent reveals their hand\\. you choose the name of a nonland card revealed this way\\.?$", t) != null:
		return _at_enter([{"kind": "NAME_SHOWN", "params": {}}])
	## "As ~ enters, choose white Citizen, blue Camarid, black Thrull, red Goblin, or green Saproling."
	m = _m("^as ~ enters, choose ((?:(?:or )?(?:white|blue|black|red|green) [a-z]+(?:, )?){2,})\\.?$", t)
	if m != null:
		var pairs: Array = []
		for one in m.get_string(1).replace(", or ", ", ").split(", ", false):
			var kin := SubtypeDb.canonical(str(one).get_slice(" ", 1))
			if kin == "":
				return []
			pairs.append([letters[str(one).get_slice(" ", 0).to_lower()], kin])
		return _at_enter([{"kind": "PICK_PAIR", "params": {"pairs": pairs}}])
	## "If ~ was kicked, it enters with flying and with X +1/+1 counters on it, where X is the discarded card's mana value."
	m = _m("^if ~ was kicked, it enters with (?:([a-z]+) and with )?X \\+1/\\+1 counters on it, where X is the discarded card's mana value\\.?$", t)
	if m != null:
		var out := _plain(def, "If ~ was kicked, it enters with three +1/+1 counters on it.")
		if out.is_empty() or (out[0]["effects"] as Array).size() != 1:
			return []
		out[0]["effects"][0]["params"]["n"] = {"expr": "COST_DISCARD_MV"}
		if m.get_string(1) != "":
			out.append(OracleIr._st({"scope": "SELF", "keywords": [m.get_string(1).capitalize()], "condition": {"was_kicked": true}}))
		return out
	## "As long as an opponent has three or more poison counters and ~ is in your graveyard, it has flashback {2}{G}."
	m = _m("^as long as (.+?) and ~ is in your graveyard, it has flashback ((?:\\{[^}]+\\})+)\\.?$", t)
	if m != null:
		var when := _cond(OracleIr.new(), m.get_string(1).to_lower())
		var paid := {"from": ["GRAVEYARD"], "exile": true, "condition": when}
		if when.is_empty() or not KeywordRules.OwnCasts._how("by paying %s rather than paying its mana cost" % m.get_string(2).to_lower(), paid):
			return []
		return [OracleIr._st({"scope": "NONE", "cast_me": paid})]
	## "Whenever a Zombie or Mutant you control dies, if its power was different from its base power, draw a card."
	m = _m("^(whenever .+? dies), if its power was different from its base power, (.+)$", t)
	if m != null:
		var changed := _plain(def, "%s, %s" % [m.get_string(1), m.get_string(2)])
		if not changed.is_empty():
			changed[0]["trigger"]["only_when"] = {"power_off_base": true}
		return changed
	m = _m("^when ~ dies under your control, (.+)$", t)
	if m != null:
		var mine := _plain(def, "When ~ dies, " + m.get_string(1))
		if not mine.is_empty():
			mine[0]["trigger"]["only_when"] = {"under_you": true}
		return mine
	## "Whenever a player loses the game, if they were attacked this turn by an Assassin you controlled, you win the game."
	m = _m("^(whenever a player loses the game), if they were attacked this turn by an? ([a-z]+) you controlled, (.+)$", t)
	if m != null and SubtypeDb.is_creature_type(m.get_string(2)):
		var fell := _plain(def, "%s, %s" % [m.get_string(1), m.get_string(3)])
		if not fell.is_empty():
			fell[0]["trigger"]["only_when"] = {"hunted_by": {"subtype": SubtypeDb.canonical(m.get_string(2))}}
		return fell
	## "Whenever ~ deals damage to a player, if it has dealt 10 or more damage to that player this turn, they lose the game."
	m = _m("^whenever ~ deals damage to a player, if it has dealt (\\d+) or more damage to that player this turn, they lose the game\\.?$", t)
	if m != null:
		var full := _plain(def, "Whenever ~ deals damage to a player, that player loses the game.")
		if not full.is_empty():
			full[0]["trigger"]["only_when"] = {"dealt_it": int(m.get_string(1))}
		return full
	## "When you sacrifice ~ while casting a spell with emerge, ...", "When ~ is exiled from the battlefield while you're activating a craft ability, ..."
	m = _m("^(when you sacrifice ~) while casting a spell with emerge, (.+)$", t)
	if m == null:
		m = _m("^(when ~ is exiled from the battlefield) while you're activating a craft ability, (.+)$", t)
	if m != null:
		var gone := _plain(def, "%s, %s" % [m.get_string(1), m.get_string(2)])
		if not gone.is_empty():
			gone[0]["trigger"]["only_when"] = {"gone_for": "emerge" if t.contains("emerge") else "craft"}
		return gone
	## "Whenever one or more creatures your opponents control are dealt excess noncombat damage, ..."
	m = _m("^whenever one or more creatures your opponents control are dealt excess noncombat damage, (.+)$", t)
	if m != null:
		var hurt := _plain(def, "Whenever a creature an opponent controls is dealt excess noncombat damage, " + m.get_string(1))
		if not hurt.is_empty():
			hurt[0]["trigger"]["only_when"] = {"once_a_hit": true}
		return hurt
	## "At the beginning of each player's upkeep, that player may put a +1/+1 counter on target creature of their choice."
	m = _m("^(at the beginning of each player's upkeep), that player may (.*\\btarget [a-z ]+?) of their choice\\.?$", t)
	if m != null:
		var theirs := _plain(def, "%s, %s." % [m.get_string(1), m.get_string(2)])
		if theirs.is_empty() or (theirs[0]["targets"] as Array).size() != 1:
			return []
		(theirs[0]["targets"][0] as Dictionary).merge({"picker": "TRIGGER_PLAYER", "optional": true})
		return theirs
	## "Whenever equipped creature blocks or becomes blocked by one or more creatures, you may exile one of those creatures."
	m = _m("^whenever equipped creature blocks or becomes blocked by one or more creatures, you may exile one of those creatures\\.?$", t)
	if m != null:
		return _plain(def, "Whenever equipped creature blocks or becomes blocked, exile one of those creatures.")
	## "You may remove a loyalty counter from a planeswalker you control rather than pay ~'s crew cost."
	if _m("^you may remove a loyalty counter from a planeswalker you control rather than pay ~'s crew cost\\.?$", t) != null:
		var crewed := _plain(def, "Remove a loyalty counter from a planeswalker you control: ~ becomes an artifact creature until end of turn.")
		if not crewed.is_empty():
			crewed[0]["effects"] = [{"kind": "CREW_FREE", "params": {}}]
		return crewed
	## "{T}: Reveal any number of artifact cards in your hand. Add {C}{C} for each card revealed this way." (a mana ability, CR 605.1a)
	m = _m("^\\{T\\}: reveal any number of ([a-z]+) cards in your hand\\. add ((?:\\{[WUBRGC]\\})+) for each card revealed this way\\.?$", t)
	if m != null:
		var shown := _plain(def, "{T}, Reveal X %s cards from your hand: Draw a card." % m.get_string(1))
		if shown.is_empty():
			return []
		shown[0]["kind"] = "MANA"
		for one in shown[0]["costs"]:
			if one.has("part") and str(one["part"]["kind"]) == "reveal":
				one["part"]["n"] = "any"
		shown[0]["effects"] = [{"kind": "ADD_MANA", "params": {"mana": m.get_string(2).to_upper(), "same_times": {"expr": "X"}}}]
		return shown
	## "{T}, Mill a card: For each colored mana symbol in the milled card's mana cost, add one mana of that color."
	m = _m("^(\\{T\\}, mill a card): for each colored mana symbol in the milled card's mana cost, add one mana of that color\\.?$", t)
	if m == null:
		m = _m("^(\\{T\\}, untap a tapped land an opponent controls): add one mana of any type that land could produce\\.?$", t)
	if m != null:
		var made := _plain(def, m.get_string(1) + ": Add {G}.")
		if not made.is_empty():
			made[0]["effects"][0]["params"]["mana"] = "{PAID_LAND}" if t.to_lower().contains("untap a tapped land") else "{PAID_PIPS}"
		return made
	## "{1}: Add one mana of any color. ~ becomes that color until end of turn." (a mana ability too)
	m = _m("^(\\{\\d+\\}: add one mana of any color\\.) ~ becomes that color until end of turn\\.$", t)
	if m != null:
		var hue := _plain(def, m.get_string(1))
		if hue.is_empty():
			return []
		hue[0]["kind"] = "MANA"
		(hue[0]["effects"] as Array).append({"kind": "MANA_HUE", "params": {}})
		return hue
	## "Commander creatures you own have "The first Dragon spell you cast each turn costs {2} less to cast.""
	m = _m("^commander creatures you own have \"(the first .+ spell you cast each turn costs .+ less to cast\\.|room abilities of dungeons you own trigger an additional time\\.)\"$", t)
	if m != null:
		var given := _plain(def, m.get_string(1))
		if given.is_empty() or not (given[0].get("static") is Dictionary) or (given[0]["static"] as Dictionary).has("condition"):
			return []
		## (once for each of the commanders, and never more than two)
		var twice: Array = []
		for n in [1, 2]:
			var copy: Dictionary = (given[0] as Dictionary).duplicate(true)
			copy["static"]["condition"] = {"controls": {"commander": true, "type": "creature", "own": true, "controller": "SOURCE_CONTROLLER"}, "min": n}
			twice.append(copy)
		return twice
	## "As long as ~ is attacking, prevent all damage Deserts would deal to ~ and to creatures banded with ~."
	m = _m("^as long as ~ is attacking, prevent all damage ([a-z]+?)s would deal to ~ and to creatures banded with ~\\.?$", t)
	if m != null and SubtypeDb.canonical(m.get_string(1)) != "":
		return [OracleIr._st({"scope": "NONE", "shield": {"from": {"q": {"subtype": SubtypeDb.canonical(m.get_string(1))}}, "to": {"any_of": [{"self": true}, {"banded": true}]}}, "condition": {"attacking": true}})]
	return []


static func line(_def: CardDefinition, t: String) -> Array:
	var more := _more_lines(_def, t)
	if not more.is_empty():
		return more
	## "As ~ enters, choose a creature you control it could be attached to. If you do, it enters attached to that creature."
	if _m("^as ~ enters, choose a creature you control it could be attached to\\. if you do, it enters attached to that creature\\.?$", t) != null:
		return [{"kind": "TRIGGERED", "costs": [], "targets": [], "restrictions": [], "trigger": {"on": "AS_ENTERS"}, "effects": [
			{"kind": "ENTER_ON", "params": {"query": {"type": "creature", "controller": "SOURCE_CONTROLLER"}}}]}]
	## "If ~ would enter, instead sacrifice each other permanent named ~ you control, then put ~ onto the battlefield."
	if _m("^if ~ would enter, instead sacrifice each other permanent named ~ you control, then put ~ onto the battlefield\\.?$", t) != null:
		var all := OracleIr.new()
		if not all._clause("sacrifice all other permanents named ~ you control"):
			return []
		return [{"kind": "TRIGGERED", "costs": [], "targets": [], "restrictions": [], "trigger": {"on": "AS_ENTERS"}, "effects": all._effects}]
	## "As ~ enters, roll X d6. It enters with a number of +1/+1 counters on it equal to the total of those results."
	var m := _m("^as ~ enters, roll X d(\\d+)\\. it enters with a number of \\+1/\\+1 counters on it equal to the total of those results\\.?$", t)
	if m != null:
		return [{"kind": "TRIGGERED", "costs": [], "targets": [], "restrictions": [], "trigger": {"on": "AS_ENTERS"}, "effects": [
			{"kind": "ROLL_DIE", "params": {"sides": int(m.get_string(1)), "table": [], "n": {"expr": "X"}}}, {"kind": "PUT_COUNTER", "params": {"self": true, "name": "+1/+1", "n": {"expr": "DIE", "of": "TOTAL"}}}]}]
	## "Each permanent that's a Forest or a Saproling is a 1/1 green Saproling creature and a Forest land in addition to its other types."
	m = _m("^each permanent that's an? ([a-z]+) or an? ([a-z]+) is a (\\d+)/(\\d+) (white|blue|black|red|green) ([a-z]+) creature and an? ([a-z]+) land in addition to its other types\\.?$", t)
	if m != null:
		return [OracleIr._st({"scope": "ALL", "query": {"permanent": true, "subtype_any": [SubtypeDb.canonical(m.get_string(1)), SubtypeDb.canonical(m.get_string(2))]}, "base_pt": [int(m.get_string(3)), int(m.get_string(4))],
			"color_set": [OracleIr.COLOR_LETTERS[m.get_string(5).to_lower()]], "card_add": ["Creature", "Land"], "creature_add": [SubtypeDb.canonical(m.get_string(6))], "land_add": [SubtypeDb.canonical(m.get_string(7))]})]
	## "Each creature card in your graveyard has the chosen creature type in addition to its other types."
	if _m("^each creature card in your graveyard has the chosen creature type in addition to its other types\\.?$", t) != null:
		return [OracleIr._st({"scope": "ALL", "query": {"type": "creature", "controller": "SOURCE_CONTROLLER"}, "creature_add": ["CHOSEN"], "elsewhere": true, "only_zone": "GRAVEYARD"})]
	## "You may pay {0} rather than pay the equip cost of the first equip ability you activate [during] each [of your] turn[s]."
	m = _m("^you may pay \\{0\\} rather than pay the equip cost of the first equip ability you activate (each turn|during each of your turns)\\.?$", t)
	if m != null:
		return [OracleIr._st({"scope": "NONE", "act_cost": {"free": true, "first": true, "kw": ["equip"], "who": "YOU"}.merged({"condition": {"my_turn": true}} if m.get_string(1).contains("your") else {})})]
	if _m("^if there are exactly two permanents named ~ on the battlefield, the \"legend rule\" doesn't apply to them\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "no_legend_rule": {"pair": true}})]
	## "For each kind of counter on ~, each other Dinosaur you control enters with a counter of that kind on it."
	m = _m("^for each kind of counter on ~, each other ([a-z]+) you control enters with a counter of that kind on it\\.?$", t)
	if m != null and SubtypeDb.is_creature_type(m.get_string(1)):
		return [OracleIr._st({"scope": "NONE", "enters_extra": {"query": {"subtype": SubtypeDb.canonical(m.get_string(1)), "controller": "SOURCE_CONTROLLER", "other": true}, "kinds_on_me": true}})]
	## "During your turn, as long as you've sacrificed a nontoken permanent this turn, you may play cards exiled with ~."
	m = _m("^during your turn, as long as (.+?), (you may play cards exiled with ~)\\.?$", t)
	if m != null:
		var cond := _cond(OracleIr.new(), m.get_string(1).to_lower())
		return [] if cond.is_empty() else [OracleIr._st({"scope": "NONE", "play_exiled_with": true, "condition": {"every": [{"my_turn": true}, cond]}})]
	## "Enchanted creature can't block creatures with power equal to or greater than the enchanted creature's toughness."
	if _m("^enchanted creature can't block creatures with power equal to or greater than (?:the enchanted creature|it)'s toughness\\.?$", t) != null:
		return [OracleIr._st({"scope": "ENCHANTED", "keywords": ["Can't block creatures with power at least its toughness"]})]
	## "Each opponent can't cast noncreature spells with mana value greater than the number of lands that player controls."
	m = _m("^each opponent can't cast (?:([a-z]+) )?spells with mana value greater than the number of lands that player controls\\.?$", t)
	if m != null:
		var what := _cards(OracleIr.new(), m.get_string(1)) if m.get_string(1) != "" else {}
		return [] if m.get_string(1) != "" and what.is_empty() else [OracleIr._st({"scope": "NONE", "ban": {"who": "OPPONENT", "cast": {"filter": what, "over_lands": true}}})]
	if _m("^players can't search libraries\\. any player may pay \\{2\\} for that player to ignore this effect until end of turn\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "no_search": {"who": "EACH", "toll": true}}),
			{"kind": "ACTIVATED", "costs": [{"kind": "MANA", "mana": "{2}"}], "targets": [], "effects": [{"kind": "IGNORES", "params": {"what": "no_search"}}], "restrictions": ["ANY_PLAYER", "NO_STACK"]}]
	if _m("^triggered abilities you control can't cause you to sacrifice or exile creature tokens you control\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "tokens_kept": {"type": "creature", "token": true, "controller": "SOURCE_CONTROLLER"}})]
	if _m("^each land with an activated ability that isn't a mana ability doesn't untap during its controller's untap step\\.?$", t) != null:
		return [OracleIr._st({"scope": "ALL", "keywords": ["Doesn't untap"], "query": {"type": "land", "has_activated": "NOT_MANA"}})]
	m = _m("^~ can't be the target of spells that can target only ([a-z]+)s or of abilities that can target only \\1s\\.?$", t)
	if m != null and SubtypeDb.canonical(m.get_string(1)) != "":
		return [OracleIr._st({"scope": "NONE", "no_kind_aim": SubtypeDb.canonical(m.get_string(1))})]
	if _m("^if damage would be dealt to ~, instead that damage is dealt, but all other damage already dealt to (?:it|him|her|them) is healed\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "heals_first": true})]
	if _m("^~ can't be destroyed by lethal damage unless lethal damage dealt by a single source is marked on it\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "one_blow": true})]
	if _m("^if ~ is unblocked, you may have it assign its combat damage to a creature defending player controls\\.?$", t) != null:
		return [OracleIr._st({"scope": "SELF", "keywords": ["May strike a creature unblocked"]})]
	## "Whenever a creature you control attacks a player, if no other creatures are attacking that player, choose one —"
	m = _m("^(whenever a creature you control attacks) a player, if no other creatures are attacking that player, (.+)$", t)
	if m != null:
		var lone := OracleIr._read_clean(_def, "%s, %s" % [m.get_string(1), m.get_string(2)])
		if lone.size() != 1 or OracleIr.has_note(lone) or str(lone[0]["trigger"].get("on", "")) != "ATTACKS":
			return []
		lone[0]["trigger"]["only_when"] = {"lone_at": true}
		return lone
	## "Whenever a creature you control dies, if it was attacking or blocking alone, ..."
	m = _m("^(whenever .+? dies), if it was attacking or blocking alone, (.+)$", t)
	if m != null:
		var fell := OracleIr._read_clean(_def, "%s, %s" % [m.get_string(1), m.get_string(2)])
		if fell.size() != 1 or OracleIr.has_note(fell) or str(fell[0]["trigger"].get("on", "")) != "DIES":
			return []
		fell[0]["trigger"]["only_when"] = {"fought_alone": true}
		return fell
	## "Whenever a player attacks, if one or more players being attacked are poisoned, the attacking player draws a card."
	m = _m("^whenever a player attacks, if one or more players being attacked are poisoned, the attacking player (.+)$", t)
	if m != null:
		var sick := OracleIr._read_clean(_def, "Whenever a player attacks, that player " + m.get_string(1))
		if sick.size() != 1 or OracleIr.has_note(sick):
			return []
		sick[0]["trigger"]["only_when"] = {"at_poisoned": true}
		return sick
	## "Whenever a white instant or sorcery spell causes you to gain life, ..."
	m = _m("^whenever an? (.+?) spell causes you to gain life, (.+)$", t)
	if m != null:
		var by := _cards(OracleIr.new(), m.get_string(1))
		var well := OracleIr._read_clean(_def, "Whenever you gain life, " + m.get_string(2))
		if by.is_empty() or well.size() != 1 or OracleIr.has_note(well):
			return []
		well[0]["trigger"]["only_when"] = {"by_spell": by}
		return well
	## "Whenever you activate a loyalty ability, if you removed two or more loyalty counters to activate it, draw a card."
	m = _m("^(whenever you activate a loyalty ability), if you removed (\\w+) or more loyalty counters to activate it, (.+)$", t)
	if m != null:
		var spent := OracleIr._read_clean(_def, "%s, %s" % [m.get_string(1), m.get_string(3)])
		if spent.size() != 1 or OracleIr.has_note(spent) or OracleIr._num(m.get_string(2)) <= 0:
			return []
		spent[0]["trigger"]["only_when"] = {"removed_min": OracleIr._num(m.get_string(2))}
		return spent
	## "Enchanted creature can't attack or block, and its activated abilities with {T} in their costs can't be activated."
	if _m("^enchanted creature can't attack or block, and its activated abilities with \\{T\\} in their costs can't be activated\\.?$", t) != null:
		return [OracleIr._st({"scope": "ENCHANTED", "cant_attack_block": true, "no_activate": {"mana_too": true, "tap_only": true}})]
	## "As long as you control another creature, prevent all damage that would be dealt to ~ by spells that target it."
	m = _m("^(?:as long as (.+?), )?prevent all damage that would be dealt to ~ by spells that target it\\.?$", t)
	if m != null:
		var when := _cond(OracleIr.new(), m.get_string(1).to_lower()) if m.get_string(1) != "" else {}
		if m.get_string(1) != "" and when.is_empty():
			return []
		return [OracleIr._st({"scope": "NONE", "shield": {"from": {"aims_at_me": true}, "to": {"self": true}}}.merged({"condition": when} if not when.is_empty() else {}))]
	## "As a historic permanent you control enters, it becomes a 7/7 Dinosaur creature in addition to its other types."
	m = _m("^as an? (.+?) you control enters, it becomes a (\\d+)/(\\d+) ([a-z]+) creature in addition to its other types\\.?$", t)
	if m != null and SubtypeDb.is_creature_type(m.get_string(4)):
		var such := _things(OracleIr.new(), m.get_string(1) + " you control")
		return [] if such.is_empty() else [OracleIr._st({"scope": "NONE", "enters_as": {"query": such, "base_pt": [int(m.get_string(2)), int(m.get_string(3))], "card_add": ["Creature"], "creature_add": [SubtypeDb.canonical(m.get_string(4))]}})]
	## "The first spell each player casts during each of their turns may be cast without paying its mana cost."
	if _m("^the first spell each player casts during each of their turns may be cast without paying its mana cost\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "zone_anyone": true, "zone_play": {"zone": "CAST", "free": true, "first_spell": true, "my_turn": true, "spells": [{}]}})]
	## "Rather than pay the mana cost for a spell, its controller may discard a card that shares a color with that spell."
	if _m("^rather than pay the mana cost for a spell, its controller may discard a card that shares a color with that spell\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "zone_anyone": true, "zone_play": {"zone": "CAST", "discard_like": true, "spells": [{}]}})]
	return WrenWords.line(_def, t)
