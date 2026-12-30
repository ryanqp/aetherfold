extends RefCounted
## Reads lines about things far off: cards from outside the game (Commander has none of those: rule 11 of its rules, CR 903.11), "If a triggered
## ability of a Wizard you control triggers, that ability triggers an additional time" (CR 603.2d), and other rules of one card or a few.
## Tried after FairWords; what it writes is done by engine/abilities/far_effects.gd. No class_name: preload it (FarWords).

## Whole texts in words the reader knows (ExtraWords.said_plainly): [has to be in it, pattern, instead].
const TEXT_SAME := [
	["from outside the game or choose a face-up", "(?i)you may reveal an? ([a-z]+) card you own from outside the game or choose a face-up \\1 card you own in exile\\. put that card into your hand\\.",
		"You may put a face-up $1 card you own from exile into your hand."],
	["outside the game", "(?i)search your library, graveyard, and/or outside the game for (an instant or sorcery card) you own", "search your library and/or graveyard for $1"],
	["outside the game", "(?i)search your library and/or outside the game for", "search your library for"],
	["outside the game", "(?i)(from outside the game)\\. an opponent chooses one of them\\. you put that card into your hand\\.", "$1."],
	["outside the game", "(?i)(you may play a permanent card) you own from outside the game or (from your graveyard)", "$1 $2"],
	["outside the game", "(?i)you may ((?:reveal|put|play) [^.\\n]*from outside the game)", "$1"],
	["spent to cast it", "(?i)(~ enters with [^.\\n]* unless [^.\\n]* spent to cast) it\\.", "$1 ~."],
	["play a permanent card from your graveyard", "(?i)you may play a permanent card from your graveyard", "you may play a land or cast a permanent spell from your graveyard"],
	["didn't play a land", "(?i)you didn't play a land this turn", "you haven't played a land this turn"],
	["while you have 5 or less life", "(?i)if you would gain life while you have (\\d+) or less life, you gain twice that much life instead", "as long as you have $1 or less life, if you would gain life, you gain twice that much life instead"],
	["this ability but only as a sorcery", "(?i)any player may activate this ability but only as a sorcery\\.", "Any player may activate this ability. Activate only as a sorcery."],
	["in target opponent's graveyard, add {C} and you gain", "(?i)for each ([a-z ]+ card) in target opponent's graveyard, add \\{C\\} and you gain 1 life\\.",
		"Add {C} for each $1 in target opponent's graveyard. You gain 1 life for each $1 in that player's graveyard."],
	## (two players: who attacked you is who you attack)
	["attack players who attacked you", "(?i)~ can attack players who attacked you during their last turn as though it didn't have defender\\.",
		"~ can attack as though it didn't have defender as long as an opponent attacked you during their last turn."],
	["if its power is exactly", "(?i)then (destroy all other creatures) if its power is exactly (\\d+)\\.", "Then if its power is $2, $1."],
	["with that spell's mana value", "(?i)destroy all permanents with that spell's mana value", "destroy each permanent with mana value equal to that spell's mana value"],
	["can't cast additional non", "(?i)each player who has cast an? (non[a-z]+) spell this turn can't cast additional \\1 spells\\.", "Each player can't cast more than one $1 spell each turn."],
	["enchantment card that isn't a God", "(?i)target enchantment card that isn't a God", "target non-God enchantment card"],
	["creatures you control get +1/+1 and creatures", "(?i)until end of turn, creatures you control get ([+-]\\d+/[+-]\\d+) and creatures your opponents control get ([+-]\\d+/[+-]\\d+)\\.",
		"Creatures you control get $1 until end of turn. Creatures your opponents control get $2 until end of turn."],
	["if they attacked you and/or a planeswalker you control", "(?i)whenever an opponent attacks, if they attacked you and/or a planeswalker you control,", "Whenever an opponent attacks you and/or a planeswalker you control,"],
	["card and a", "(?i)return an? ([a-z]+) card and an? ([a-z]+) card from your graveyard to your hand\\.", "return a $1 card from your graveyard to your hand. Return a $2 card from your graveyard to your hand."],
	["for each opponent you have", "(?i)exile a card from the top of your library face down for each opponent you have\\.", "exile the top X cards of your library face down, where X is the number of opponents you have."],
	["investigate twice for each", "(?i)then investigate twice for each (card discarded this way)\\.", "then investigate for each $1. Investigate for each $1."],
	["sacrifice a token or a land", "(?i)sacrifice a token or a land\\.", "sacrifice a token or land."],
	["the blocking creature gets", "(?i)(whenever ~ becomes blocked by a creature, )the blocking creature gets", "$1that creature gets"],
	["other than ~ get", "(?i)([a-z]+ you control) other than ~ (gets? [+-])", "other $1 $2"],
	["mills X cards, where X is the number of cards in that player's graveyard", "(?i)target player mills X cards, where X is the number of cards in that player's graveyard\\.",
		"Target player mills cards equal to the number of cards in their graveyard."],
	["damage equal to its power divided as you choose", "(?i)(when ~ dies, it deals) damage equal to its power (divided as you choose [^.\\n]+)\\.", "$1 X damage $2, where X is its power."],
	["from your graveyard onto the battlefield transformed", "(?i)put ~ from your graveyard onto the battlefield transformed", "Return ~ from your graveyard to the battlefield transformed"],
	["damage equal to its power to that player", "(?i)(target creature an opponent controls deals damage equal to its power to) that player\\.", "$1 its controller."],
	["if enchanted creature has toxic, that creature", "(?i)if enchanted creature has toxic, that creature", "if enchanted creature has toxic, enchanted creature"],
	["of ~ — Whenever", "(?m)^[A-Z][a-z]+ of ~ — (Whenever )", "$1"],
	["As ~ enters, choose a basic land type. Then you may pay", "As ~ enters, choose a basic land type\\. Then you may pay (\\d+) life\\.", "As ~ enters, choose a basic land type.\nAs ~ enters, you may pay $1 life."],
	["and/or a planeswalker you control", "(?i)attacks you and/or a planeswalker you control", "attacks you or a planeswalker you control"],
	["unless that creature's controller has ~ deal", "(?i)unless that creature's controller has ~ deal", "unless its controller has ~ deal"],
	["at the beginning of your first upkeep", "(?i)(you may reveal ~ from your opening hand\\. if you do, )([^.,\\n]+) at the beginning of your first upkeep\\.", "$1at the beginning of your first upkeep, $2."],
	["each player returns to their hand all cards they own exiled with", "(?i)each player returns to their hand all cards they own exiled with (?:it|~)\\.", "return all cards exiled with ~ to their owners' hands."],
	["and gain trample", "(?i)until end of turn, (creatures you control) have (base power and toughness \\d+/\\d+) and gain ([a-z ]+)\\.", "$1 have $2 until end of turn. $1 gain $3 until end of turn."],
	["and at face-down creatures you don't control any time", "(?i)you may look at the top card of your library and at face-down creatures you don't control any time\\.",
		"You may look at the top card of your library any time.\nYou may look at face-down creatures you don't control any time."],
	["add six {R}", "(?i)add six \\{R\\}\\.", "add {R}{R}{R}{R}{R}{R}."],

	["has the same mana value as the discarded card", "(?i)counter target spell if it has the same mana value as the discarded card\\.", "Counter target spell if its mana value is equal to the discarded card's mana value."],
	["tied for", "(?i)(?: if two or more (?:creatures|cards|permanents) are tied for (?:the )?(?:least|greatest|lowest) (?:power|toughness|mana value), you choose one of them\\.)", ""],
	["destroy the creature with the", "(?i)destroy the (creature with the (?:least|greatest) (?:power|toughness))", "destroy a $1"],
	["damage to the creature with the", "(?i)damage to the (creature with the (?:least|greatest) (?:power|toughness))", "damage to a $1"],
	["each opponent chooses a creature with the", "(?i)each opponent chooses (an? [a-z ]+ with the greatest [a-z ]+ among [a-z ]+)\\. return those creatures to their owners' hands\\.", "Each opponent returns $1 to its owner's hand."],
	["Rulebreaker", "(?m)^Rulebreaker — ", ""],
	["prevent all combat damage it would deal and it has", "(?i)(as long as [^,\\n]+), prevent all combat damage it would deal and it has ([a-z]+)\\.", "$1, prevent all combat damage ~ would deal.\n$1, ~ has $2."],
	["destroy the creature instead", "(?i), destroy the creature instead\\.", ", destroy that creature instead."],
	["draws cards equal to the number of cards in their hand, then discards that many", "(?i)target player draws cards equal to the number of cards in their hand, then discards that many cards\\.",
		"Target player draws X cards, then discards X cards, where X is the number of cards in that player's hand."],
	["and other creatures you control get", "(?i)until end of turn, target creature you control gets ([+-]\\d+/[+-]\\d+) and other creatures you control get ([+-]\\d+/[+-]\\d+)\\.",
		"Until end of turn, target creature you control gets $1. Other creatures you control get $2 until end of turn."],
	["all creatures, then any number of target players", "(?i)destroy all creatures, then any number of target players", "Destroy all creatures. Any number of target players"],
	["Activate only if ~ is on the battlefield or in your graveyard", "(?m)^([^:\\n]+): Return ~ to its owner's hand\\. Activate only if ~ is on the battlefield or in your graveyard\\.",
		"$1: Return ~ to its owner's hand.\n$1: Return ~ from your graveyard to your hand."],
	["that ability triggers an additional time", "(?i)a triggered ability of an? ((?:[A-Z][a-z]+ )?(?:creature|permanent)) you control triggers", "a triggered ability of a $1 you control triggers"],
	["the same mana value as the sacrificed creature", "(?i)destroy each creature with the same mana value as the sacrificed creature", "destroy each creature with mana value equal to the sacrificed creature's mana value"],
	["puts them on top of their library in any order", "(?i)target player chooses (\\w+) cards from their hand and puts them on top of their library in any order", "target player puts $1 cards from their hand on top of their library in any order"],
	["only during any upkeep step", "(?i)any player may activate this ability but only during any upkeep step\\.", "Any player may activate this ability. Activate only during any upkeep step."],
	["base power and toughness each equal to the number of", "(?i)creatures you control have base power and toughness each equal to the number of ([a-z ]+)\\.", "Creatures you control have base power and toughness X/X, where X is the number of $1."],
	["loses 2 life for each 1 life they gained", "(?i)until end of turn, whenever a player gains life, that player loses 2 life for each 1 life they gained\\.", "Whenever a player gains life this turn, that player loses twice that much life."],
	["creatures defending player controls get", "(?i)creatures defending player controls get", "creatures your opponents control get"],
	["and only once each turn", "(?i)activate only during your upkeep and only once each turn\\.", "Activate only during your upkeep. Activate only once each turn."],
	["When you cast or cycle ~", "(?m)^When you cast or cycle ~, (.+)$", "When you cast ~, $1\nWhen you cycle ~, $1"],
	["can be cast as though it had flash", "(?i)the first ([a-z]+ spell) you cast each turn costs (\\{\\d+\\}) less to cast and can be cast as though it had flash\\.",
		"The first $1 you cast each turn costs $2 less to cast.\nYou may cast the first $1 you cast each turn as though it had flash."],
	["then do the same for", "(?i)return an? (\\w+) card from your graveyard to your hand, then do the same for (\\w+), (\\w+), and (\\w+)\\.",
		"Return a $1 card from your graveyard to your hand. Return a $2 card from your graveyard to your hand. Return a $3 card from your graveyard to your hand. Return a $4 card from your graveyard to your hand."],
	["target creature on the battlefield to their owners' hands", "(?i)return (target creature card from a graveyard) and target creature on the battlefield to their owners' hands\\.",
		"Return $1 to its owner's hand. Return target creature to its owner's hand."],
	["to the creature's controller", "(?i)damage equal to that creature's toughness to the creature's controller", "damage equal to that creature's toughness to that creature's controller"],
	["sacrifices an artifact, a creature, an enchantment, a land, and a planeswalker", "(?i)each player sacrifices an artifact, a creature, an enchantment, a land, and a planeswalker of their choice\\.",
		"Each player sacrifices an artifact of their choice. Each player sacrifices a creature of their choice. Each player sacrifices an enchantment of their choice. Each player sacrifices a land of their choice. Each player sacrifices a planeswalker of their choice."],
	["except for Krakens", "(?i)return all creatures to their owners' hands except for ([A-Z][a-z]+)s, ([A-Z][a-z]+)s, ([A-Z][a-z]+)es, and ([A-Z][a-z]+)s\\.", "Return each creature that isn't a $1, $2, $3, or $4 to its owner's hand."],
	["except for artifacts and lands", "(?i)destroy all permanents except for artifacts and lands\\.", "Destroy all nonartifact, nonland permanents."],
	["and Spider you control", "(?i)\\beach ([A-Z][a-z]+), ([A-Z][a-z]+), ([A-Z][a-z]+), ([A-Z][a-z]+), and ([A-Z][a-z]+) you control", "each $1, $2, $3, $4, or $5 you control"],
	["and Rogue you control", "(?i)\\beach ([A-Z][a-z]+), ([A-Z][a-z]+), and ([A-Z][a-z]+) you control", "each $1, $2, or $3 you control"],
	["unless you sacrifice an Island, sacrifice ~ and", "(?i)unless you sacrifice an (\\w+), sacrifice ~ and it deals (\\d+) damage to you\\.", "sacrifice ~ unless you sacrifice an $1. If you sacrifice ~ this way, it deals $2 damage to you."],
	["it and Zombies you control gain", "(?i)it and Zombies you control gain (\\w+) until end of turn\\.", "that creature gains $1 until end of turn. Zombies you control gain $1 until end of turn."],
	["during combat.", "(?i)you can't activate this ability during combat\\.", "Activate only if it isn't a combat phase."],
	["for each different power among creatures you control", "(?i)\\{T\\}: Choose a color\\. Add one mana of that color for each different power among creatures you control\\.",
		"{T}: Add X mana of any one color, where X is the number of different powers among creatures you control."],
	["you may have her deal", "(?i)you may have her deal (\\d+) damage to you\\. when you do, she deals", "you may have ~ deal $1 damage to you. When you do, ~ deals"],
	["it escapes with", "(?i)~ enters with ([a-z]+) \\+1/\\+1 counters? on it\\. it escapes with ([a-z]+) \\+1/\\+1 counters? on it instead\\.",
		"~ enters with $1 +1/+1 counters on it unless it escaped.\nIf ~ escaped, it enters with $2 +1/+1 counters on it."],
	["looked at while scrying this way", "(?i)cards? looked at while scrying this way", "cards scried this way"],
	["you may pay X life, where X is its power. If you do, draw X cards", "(?i)you may pay x life, where x is its power\\. if you do, draw x cards", "you may pay life equal to its power. If you do, draw cards equal to its power"],
	["and/or toughness among", "(?i)the greatest power and/or toughness among", "the greatest power or toughness among"],
	["you gain life equal to its power", "(?i)(sacrifices a creature [^.]+)\\. you gain life equal to its power", "$1. You gain life equal to that creature's power"],
	["When enchanted creature dies, return ~ to the battlefield at the beginning", "(?i)return ~ to the battlefield at the beginning of the next end step",
		"return ~ to the battlefield under your control at the beginning of the next end step"],
	["you noted for cards named ~", "(?i)damage to target creature equal to the highest number you noted for cards named ~", "0 damage to target creature"],
	["you noted for cards named ~", "(?i)with power less than or equal to the highest number you noted for cards named ~", "with power 0 or less"],
	["your life total become", "(?i)you may have your life total become ([^.\\n]+)\\.", "you may change your life total to $1."],
	["cast spells only during your turn and", "(?i)you can cast spells only during your turn and you can cast no more than two spells each turn\\.", "You can cast spells only during your turn. You can't cast more than two spells each turn."],
]


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _add(r: OracleIr, kind: String, params: Dictionary) -> bool:
	r._effects.append({"kind": kind, "params": params})
	return true


## "a Shaman or another Wizard you control", "another Wolf or battle you control", "a creature you control with power 2 or less", "another creature you
## control of the chosen type", "a legendary permanent or an artifact" -> a query, {} when it isn't understood.
static func group(words: String) -> Dictionary:
	var t := words.strip_edges()
	var yours := _m(" you control(?= of the chosen type$|$)", t) != null
	if yours:
		t = RegEx.create_from_string("(?i) you control(?= of the chosen type$|$)").sub(t, "")
	var chosen := t.to_lower().ends_with(" of the chosen type")
	t = t.substr(0, t.length() - " of the chosen type".length()) if chosen else t
	var parts: Array = [t]
	var m := _m("^(.+?) or ((?:an?|another) .+|[a-z]+)$", t)
	if m != null and _m("\\d or (?:less|more|greater)\\b", t) == null:
		parts = [m.get_string(1), m.get_string(2)]
	var any: Array = []
	var others := false
	for part in parts:
		var one := str(part)
		if _m("^another ", one) != null:
			others = true
			one = one.substr(8)
		elif _m("^an? ", one) != null:
			others = false
		var q := OracleIr.LateWords._things(OracleIr.new(), one)
		if q.is_empty() or OracleIr.has_note(q):
			return {}
		if others:
			q["none"] = (q.get("none", []) as Array) + [{"self": true}]
		any.append(q)
	var out: Dictionary = any[0] if any.size() == 1 else {"any": any}
	if yours:
		out["controller"] = "SOURCE_CONTROLLER"
	if chosen:
		out["subtype"] = "$chosen"
	return out


# --- Where mana came from ----------------------------------------------------------------------------------------------------------------------------

## "a Treasure", "Caves", "an artifact source", "creatures": the word in a type line, lower case; "" when it's no such thing.
static func mana_kind(words: String) -> String:
	var w := words.to_lower().trim_suffix(" sources").trim_suffix(" source").trim_prefix("an ").trim_prefix("a ").strip_edges()
	for t in ["artifact", "creature", "enchantment", "land"]:
		if w in [t, t + "s"]:
			return t
	return SubtypeDb.canonical(w).to_lower()


## What a text looks for in the mana spent (RulesEngine._mana_asked): kinds, "~" for its own mana.
static func mana_asked(text: String) -> Array:
	var out: Array = []
	for m in RegEx.create_from_string("(?i)mana from ((?:an? )?[a-z]+)").search_all(text):
		var kind := mana_kind(m.get_string(1))
		if kind != "":
			out.append(kind)
	if _m("using mana produced by", text) != null:
		out.append("~")
	return out


## Whose mana "to cast it" is about: the spell of the trigger, or this card's own.
static func _whose_mana(r: OracleIr, who: String) -> String:
	if who == "that spell" or (who == "it" and (r._spell_trigger or (r._other_it and not r._self_it))):
		return "EVENT"
	return "SELF" if who == "~" or r._self_it or r._is_spell else "ENTERING"


# --- Sentences --------------------------------------------------------------------------------------------------------------------------------------

static func sentence(r: OracleIr, s: String) -> bool:
	## "For each mana from a Desert spent to cast ~, create a tapped Treasure token."
	var m := _m("^for each (mana from .+? spent to (?:cast|activate) (?:~|it|this ability)), (create .+)$", s)
	if m != null:
		return r._clause("%s for each %s" % [m.get_string(2), m.get_string(1)])
	if s.to_lower().contains("outside the game") and _wishes(r, s):
		return true
	return _moving(r, s) or _fighting(r, s) or _players(r, s) or _greatest(r, s) or _making(r, s)


const MOST := "with the (least|lowest|greatest|highest) (power|toughness|mana value)(?: (?:among|or tied for) (.+?))?"


## {"stat", "among", "of", "least"} for "with the greatest power among creatures on the battlefield" said about `q`; {} when a word of it isn't known.
static func _most(r: OracleIr, m: RegExMatch, at: int, q: Dictionary, own: bool = false) -> Dictionary:
	var stat := m.get_string(at + 1).to_lower()
	var out := {"stat": "mv" if stat == "mana value" else stat, "among": {}, "of": "ALL"}
	if m.get_string(at).to_lower() in ["least", "lowest"]:
		out["least"] = true
	var among := m.get_string(at + 2).to_lower()
	if among == "":
		for k in q:
			if not str(k) in ["controller", "other", "but_target"]:
				out["among"][k] = q[k]
		out["of"] = "SAME" if own else "ALL"
		return out
	if among.ends_with(" on the battlefield"):
		among = among.trim_suffix(" on the battlefield")
	elif among.ends_with(" they control") or among.ends_with(" that player controls") or among.ends_with(" you control"):
		among = among.trim_suffix(" they control").trim_suffix(" that player controls").trim_suffix(" you control")
		out["of"] = "SAME"
	else:
		return {}
	out["among"] = {"permanent": true} if among == "permanents" else {"type_any": Array(among.replace(" and ", ",").replace(" or ", ",").split(",", false)).map(func(w: String) -> String: return w.strip_edges().trim_suffix("s"))}
	for w in (out["among"] as Dictionary).get("type_any", []):
		if not str(w) in ["creature", "artifact", "enchantment", "land", "planeswalker"]:
			return {}
	return out


## "Destroy a creature with the least power.", "Target opponent exiles a creature or planeswalker with the greatest mana value among creatures and
## planeswalkers they control.", "Destroy target creature if it has the least power or is tied for least power among creatures on the battlefield."
## "target nonland permanent with the lowest mana value", "target creature with the greatest power among creatures on the battlefield" -> its query
static func topmost(r: OracleIr, phrase: String) -> Dictionary:
	var m := _m("^target ([a-z ]+?) %s$" % MOST, phrase)
	if m == null:
		return {}
	var q := OracleIr.LateWords._things(r, m.get_string(1))
	var most := _most(r, m, 2, q) if not q.is_empty() else {}
	return {} if most.is_empty() else q.merged({"most": most})


static func _greatest(r: OracleIr, s: String) -> bool:
	if _m("\\bwith the (?:least|lowest|greatest|highest) |\\bhas the (?:least|greatest) ", s) == null:
		return false
	var m := _m("^(destroy|exile|~ deals (\\d+) damage to) an? ([a-z ]+?) %s$" % MOST, s)
	if m != null:
		var q := OracleIr.LateWords._things(r, m.get_string(3))
		var most := _most(r, m, 4, q) if not q.is_empty() else {}
		if most.is_empty() or r._add_target("PERMANENT", q) < 0:
			return false
		var slot := r._targets.size() - 1
		(r._targets[slot] as Dictionary).merge({"chosen": true, "optional": true}, true)
		_add(r, "PICK_OBJECT", {"slot": slot, "query": q.merged({"most": most}), "who": "CONTROLLER"})
		if m.get_string(2) != "":
			return _add(r, "DEAL_DAMAGE", {"n": int(m.get_string(2)), "target": slot})
		return _add(r, "DESTROY", {"target": slot}) if m.get_string(1).to_lower() == "destroy" else _add(r, "MOVE_ZONE", {"target": slot, "to": "EXILE"})
	m = _m("^(target opponent|target player|each opponent|each player|each opponent who lost life this turn) (exiles|sacrifices|returns) an? ([a-z ]+?)(?: (?:they|that player) controls?)? %s( to its owner's hand)?$" % MOST, s)
	if m != null and (m.get_string(2).to_lower() == "returns") == (m.get_string(7) != ""):
		var who := m.get_string(1).to_lower()
		var theirs := OracleIr.LateWords._things(r, m.get_string(3))
		var best := _most(r, m, 4, theirs, true) if not theirs.is_empty() else {}
		if best.is_empty() or str(best["of"]) != "SAME":
			return false
		var seat: String = {"each opponent": "EACH_OPPONENT", "each player": "EACH_PLAYER", "each opponent who lost life this turn": "BLED_1"}.get(who, "")
		if seat == "":
			var aim := r._target(who)
			if aim < 0:
				return false
			seat = "TARGET_%d" % aim
		return _add(r, "DO_SOME", {"act": {"exiles": "EXILE", "sacrifices": "SACRIFICE", "returns": "HAND"}[m.get_string(2).to_lower()], "zone": "BATTLEFIELD", "who": seat,
			"query": theirs.merged({"most": best}), "n": 1, "must": true})
	m = _m("^destroy (target creature) if it has the (least|greatest) (power|toughness) or is tied for (?:the )?\\2 \\3 among creatures on the battlefield$", s)
	if m != null:
		var hit := r._target(m.get_string(1))
		var rank := {"stat": m.get_string(3).to_lower(), "among": {"type_any": ["creature"]}, "of": "ALL"}
		if m.get_string(2).to_lower() == "least":
			rank["least"] = true
		return hit >= 0 and _add(r, "DESTROY", {"target": hit, "if_target_matches": {"target": hit, "query": {"most": rank}}})
	return false


## Tokens, and things made for one card.
static func _making(r: OracleIr, s: String) -> bool:
	## "Create a 1/1 red Dinosaur creature token with haste and a 1/1 white Human Soldier creature token."
	var m := _m("^create (an? [^,\"]+? creature token with [a-z ]+?) and (an? [^,\"]* creature token(?: with [a-z, ]+)?)$", s)
	if m != null:
		var e0 := r._effects.size()
		if r._clause("create " + m.get_string(1)) and r._clause("create " + m.get_string(2)):
			return true
		r._effects.resize(e0)
		return false
	## "... each of your teammates creates a token that's a copy of ~.": with two players there are none
	m = _m("^each of your teammates (.+)$", s)
	if m != null:
		var e1 := r._effects.size()
		var t1 := r._targets.size()
		if not r._clause("each opponent " + m.get_string(1)) and not r._clause("you " + m.get_string(1).trim_prefix("creates ").insert(0, "create ")) or r._targets.size() != t1:
			r._effects.resize(e1)
			return false
		r._effects.resize(e1)
		return _add(r, "AS_PLAYERS", {"who": "TEAMMATES", "link": "seat_%d" % (e1 + 1), "do": []})
	if _m("^simultaneously, all phased-out creatures phase in and all creatures with phasing phase out$", s) != null:
		return _add(r, "PHASE_SWAP", {})
	## "Each player chooses a creature. Destroy each creature chosen this way.": any creature, not only one of their own
	if _m("^(?:starting with you, )?each player chooses a creature$", s) != null:
		return _add(r, "EACH_PICKS", {"who": "EACH_PLAYER", "query": {"type": "creature"}, "n": 1, "noun": "a creature", "anyones": true})
	## "Return any number of permanent cards with different names from your graveyard to the battlefield."
	m = _m("^return any number of ([a-z ]*cards) with different names from your graveyard to (the battlefield|your hand)$", s)
	if m != null:
		var kind := _cards(r, m.get_string(1).trim_suffix("s"))
		return not kind.is_empty() and OracleIr.words_known(kind) and _add(r, "DO_SOME", {"act": "PLAY" if m.get_string(2).to_lower() == "the battlefield" else "HAND",
			"zone": "GRAVEYARD", "query": kind, "any": true, "unlike": "name"})
	return false


## Cards and permanents that go somewhere.
static func _moving(r: OracleIr, s: String) -> bool:
	var m := _m("^(you may )?put an? (.*?)card you own from exile into your hand$", s)
	if m != null:
		var kind := m.get_string(2).strip_edges().to_lower().trim_prefix("face-up").strip_edges()
		var held: Dictionary = {} if kind == "" else _cards(r, kind)
		if kind != "" and (held.is_empty() or not OracleIr.words_known(held)):
			return false
		held["own"] = true
		if m.get_string(2).to_lower().begins_with("face-up"):
			held["face_up"] = true
		var p := {"act": "HAND", "zone": "EXILE", "query": held, "n": 1}
		if m.get_string(1) == "":
			p["must"] = true
		return _add(r, "DO_SOME", p)
	## "Put all exiled cards you own with intel counters on them into your hand."
	m = _m("^put all exiled cards you own with ([a-z]+) counters on them into your hand$", s)
	if m != null:
		return _add(r, "EXILED_HOME", {"query": {"own": true, "has_counter": m.get_string(1).to_lower()}, "to": "HAND"})
	## "... then return the top creature card of your graveyard to the battlefield."
	m = _m("^(?:then )?(?:return|put) the top (.+? )?card of your graveyard (?:to|onto|into) (the battlefield|your hand)$", s)
	if m != null:
		var top: Dictionary = {} if m.get_string(1) == "" else _cards(r, m.get_string(1).strip_edges())
		if m.get_string(1) != "" and (top.is_empty() or not OracleIr.words_known(top)):
			return false
		return _add(r, "TAKE_CARDS", {"pool": "YOURS", "filter": top, "n": 1, "top": true, "to": "HAND" if m.get_string(2).to_lower() == "your hand" else "BATTLEFIELD"})
	## "Choose target player. Return half the creatures they control to their owner's hand, rounded up.": you choose which
	m = _m("^return half the (creatures|permanents|lands|artifacts) (?:they|that player) controls? to their owner's hands?, rounded (up|down)$", s)
	if m != null:
		var seat := r._last_slot(range(r._targets.size()), ["PLAYER"])
		var theirs := {"controller": "TARGET_%d" % seat}
		if m.get_string(1).to_lower() != "permanents":
			theirs["type"] = m.get_string(1).to_lower().trim_suffix("s")
		var half := {"query": theirs.duplicate(), "div": 2}
		if m.get_string(2).to_lower() == "up":
			half["up"] = true
		return seat >= 0 and _add(r, "DO_SOME", {"act": "HAND", "zone": "BATTLEFIELD", "query": theirs, "n": half, "must": true})
	## "Shuffle ~ and up to three target cards from a single graveyard into their owners' libraries.", "Shuffle ~ and target creature with a stun counter
	## on it into their owners' libraries."
	m = _m("^shuffle (~ and )?(up to (?:two|three|four|five) target cards) from a single graveyard into their owners' libraries$", s)
	if m != null:
		var e0 := r._effects.size()
		if not r._clause("shuffle %s from a single graveyard into their owner's library" % m.get_string(2)):
			r._effects.resize(e0)
			return false
		return m.get_string(1) == "" or _add(r, "SELF_TO_LIBRARY_SHUFFLE", {})
	m = _m("^shuffle ~ and (target .+) into their owners' libraries$", s)
	if m != null:
		return r._clause("shuffle %s into its owner's library" % m.get_string(1)) and _add(r, "SELF_TO_LIBRARY_SHUFFLE", {})
	## "When a legendary creature an opponent controls dies, put ~ on the bottom of its owner's library."
	if _m("^put ~ on the bottom of (?:its|her|his|their) owner's library$", s) != null:
		return _add(r, "OWN_BOTTOM", {})
	## "Return target card that has an Adventure from your graveyard to your hand."
	m = _m("^(return target (?:[a-z]+ )?card) that has an adventure (from your graveyard to (?:your hand|the battlefield))$", s)
	if m != null:
		var t0 := r._targets.size()
		if not r._clause("%s %s" % [m.get_string(1), m.get_string(2)]) or r._targets.size() != t0 + 1:
			return false
		((r._targets[t0] as Dictionary)["query"] as Dictionary)["adventure"] = true
		return true
	## "When ~ enters, choose target face-up exiled card. Its owner shuffles it into their library."
	if _m("^choose target face-up exiled card$", s) != null:
		return r._add_target("CARD_IN_ZONE", {"zone": "EXILE", "face_up": true}) >= 0
	if _m("^its owner shuffles it into their library$", s) != null and not r._targets.is_empty() \
			and str((r._targets[-1] as Dictionary)["kind"]) == "CARD_IN_ZONE" and str((r._targets[-1]["query"] as Dictionary).get("zone", "")) == "EXILE":
		return _add(r, "SHUFFLED_HOME", {"target": r._targets.size() - 1})
	## "Whenever another creature you own dies, return it to your hand unless target opponent pays 3 life."
	m = _m("^return it to your hand unless (target opponent) pays (\\d+) life$", s)
	if m != null and r._event_on in ["DIES", "CARD_TO_GRAVEYARD"]:
		var who := r._target(m.get_string(1))
		if who < 0:
			return false
		var link := "paid_%d" % (r._effects.size() + 1)
		_add(r, "PAY_OPTIONAL", {"link": link, "who": "TARGET_%d" % who, "cost": "", "life": int(m.get_string(2))})
		var at := r._effects.size()
		if not r._clause("return it to your hand") or r._effects.size() != at + 1:
			return false
		(r._effects[at]["params"] as Dictionary)["if_not_link"] = link
		return true
	## "When ~ enters, sacrifice it unless you return a basic land card from your graveyard to your hand."
	m = _m("^sacrifice (?:it|~) unless you return an? ([a-z ]+? card) from your graveyard to your hand$", s)
	if m != null:
		var kind2 := _cards(r, m.get_string(1))
		return not kind2.is_empty() and OracleIr.words_known(kind2) \
			and _add(r, "DO_SOME", {"act": "HAND", "zone": "GRAVEYARD", "query": kind2, "n": 1}) \
			and _add(r, "SAC_IF_NONE", {})
	return false


static func _cards(r: OracleIr, words: String) -> Dictionary:
	var q: Variant = r._card_filter(words.strip_edges().trim_suffix(" cards").trim_suffix(" card"))
	return q if q is Dictionary else {}


## Combat, sizes, what happens to creatures.
static func _fighting(r: OracleIr, s: String) -> bool:
	## "Whenever a creature you control becomes blocked, you may untap it and remove it from combat."
	var m := _m("^(untap (?:it|that creature) and )?remove (?:it|that creature) from combat$", s)
	if m != null and r._other_it and not r._self_it:
		return _add(r, "REMOVE_FROM_COMBAT", {"trigger_object": true, "untap": m.get_string(1) != ""})
	m = _m("^detain (each .+)$", s)
	if m != null:
		var q := OracleIr.LateWords._things(r, m.get_string(1))
		return not q.is_empty() and _add(r, "DETAIN", {"each": q})
	## "Whenever ~ becomes blocked by a creature, exile that creature until ~ leaves the battlefield."
	if _m("^exile that creature until ~ leaves the battlefield$", s) != null and r._other_it:
		return _add(r, "EXILE_UNTIL_LEAVES", {"trigger_object": true})
	## "Whenever a creature you control attacks, up to one target creature blocks it this combat if able."
	m = _m("^((?:up to one )?target .+?) blocks it this (combat|turn) if able$", s)
	if m != null and r._other_it and not r._self_it:
		var mark := r._target(m.get_string(1))
		var forced := {"target": mark, "by_event": true}
		if m.get_string(2).to_lower() == "combat":
			forced["this_combat"] = true
		return mark >= 0 and _add(r, "MUST_BLOCK", forced)
	## "Target creature you control with a +1/+1 counter on it fights target creature an opponent controls."
	m = _m("^(target creature you control with .+?) fights (target .+)$", s)
	if m != null:
		var one := r._target(m.get_string(1))
		var two := r._target(m.get_string(2)) if one >= 0 else -1
		return two >= 0 and _add(r, "FIGHT", {"a": one, "b": two})
	## "If ~ is a Warrior, it becomes a Human Spirit Warrior with trample and lifelink."
	m = _m("^(?:~|it) becomes an? ((?:[A-Z][a-z]+ ?)+) with ([a-z ,]+)$", s)
	if m != null and (r._self_it or s.begins_with("~")):
		var races: Array = []
		for w in m.get_string(1).strip_edges().split(" "):
			if not SubtypeDb.is_creature_type(w):
				return false
			races.append(w)
		var lent := r._keywords(m.get_string(2))
		return not lent.is_empty() and _add(r, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": lent, "change": {"creature_set": races}, "duration": "PERMANENT"})
	## "Destroy target nonland permanent if another permanent with the same name is on the battlefield."
	m = _m("^(destroy|exile) (target .+?) if another permanent with the same name is on the battlefield$", s)
	if m != null:
		var at3 := r._effects.size()
		if not r._clause("%s %s" % [m.get_string(1), m.get_string(2)]) or r._effects.size() != at3 + 1:
			return false
		(r._effects[at3]["params"] as Dictionary)["if_target_matches"] = {"target": r._targets.size() - 1, "query": {"twin": true}}
		return true
	## "{T}: Destroy target artifact if its mana value is equal to the amount of unspent mana you have.", "Counter target spell if its mana value is
	## less than or equal to the greatest mana value among permanents you control."
	m = _m("^(destroy|counter|exile) (target .+?) if its (mana value|power|toughness) is ((?:less than or |greater than or )?equal to) (.+)$", s)
	if m != null:
		var amount: Variant = {"expr": "COST", "stat": "mv"} if m.get_string(5).to_lower() == "the discarded card's mana value" else r._amount_phrase(m.get_string(5))
		var at4 := r._effects.size()
		if amount == null or not r._clause("%s %s" % [m.get_string(1), m.get_string(2)]) or r._effects.size() != at4 + 1:
			return false
		var end: String = {"equal to": "", "less than or equal to": "_max", "greater than or equal to": "_min"}[m.get_string(4).to_lower()]
		var stat := "mv" if m.get_string(3).to_lower() == "mana value" else m.get_string(3).to_lower()
		if stat != "mv" and end == "":
			return false
		var gate := {"target": r._targets.size() - 1, "query": {"limits": {stat + end: amount}}}
		if m.get_string(1).to_lower() == "counter":
			gate["spell"] = true
		(r._effects[at4]["params"] as Dictionary)["if_target_matches"] = gate
		return true
	## "When ~ enters, return to your hand the creature card in your graveyard with the greatest power."
	m = _m("^return to your hand the ([a-z]+) card in your graveyard with the greatest (power|toughness|mana value)$", s)
	if m != null:
		var kind3 := _cards(r, m.get_string(1) + " card")
		if kind3.is_empty() or not OracleIr.words_known(kind3):
			return false
		var top := {"stat": "mv" if m.get_string(2).to_lower() == "mana value" else m.get_string(2).to_lower(), "among": kind3, "yard": true}
		return _add(r, "DO_SOME", {"act": "HAND", "zone": "GRAVEYARD", "query": kind3.merged({"most": top}), "n": 1, "must": true})
	if _m("^if two or more cards are tied for greatest (?:power|toughness|mana value), you choose one of them$", s) != null:
		return not r._effects.is_empty() and str(r._effects[-1]).contains("\"yard\": true")
	## "You may have ~'s base power become 1 plus the greatest power among other creatures you control until end of turn."
	m = _m("^you may have ~'s base power become (.+) until end of turn$", s)
	if m != null:
		var size: Variant = r._amount_phrase(m.get_string(1))
		var at5 := r._effects.size()
		if size == null or not r._clause("you may have ~ get +1/+0 until end of turn") or r._effects.size() == at5:
			r._effects.resize(at5)
			return false
		var bump: Dictionary = r._effects[-1]
		if str(bump["kind"]) != "PUMP":
			r._effects.resize(at5)
			return false
		(bump["params"] as Dictionary).merge({"power": 0, "toughness": 0, "base_pt": [size, null]}, true)
		return true
	## "Each opponent sacrifices ...", "defending player sacrifices a creature with the least power among creatures they control"
	m = _m("^defending player (sacrifices an? .+)$", s)
	if m != null and _m(" with the (?:least|lowest) ", s) != null:
		var at6 := r._effects.size()
		if not _greatest(r, "each opponent " + m.get_string(1)):
			return false
		(r._effects[at6]["params"] as Dictionary)["who"] = "DEFENDER"
		return true
	## "Whenever you manifest dread, put a card you put into your graveyard this way into your hand."
	if _m("^put a card you put into your graveyard this way into your hand$", s) != null and r._event_on == "MANIFEST_DREAD":
		return _add(r, "BINNED_HOME", {})
	## "Whenever equipped creature dies, you may pay X life, where X is its power. If you do, draw X cards."
	m = _m("^pay life equal to (.+)$", s) if r._may_body else null
	if m != null:
		var its := _m("^its (power|toughness)$", m.get_string(1))
		var price: Variant = {"expr": r._its_stat("its", its.get_string(1).to_lower())} if its != null else r._amount_phrase(m.get_string(1))
		if price == null:
			return false
		r._pay_links += 1
		return _add(r, "PAY_OPTIONAL", {"cost": "", "link": "paid_%d" % r._pay_links, "life": price, "who": "CONTROLLER"})
	## "Wraiths you control have base power and toughness 9/9 until end of turn."
	m = _m("^(.+ you control) have base power and toughness (\\d+)/(\\d+) until end of turn$", s)
	if m != null:
		var each := OracleIr.LateWords._things(r, m.get_string(1))
		return not each.is_empty() and OracleIr.words_known(each) and _add(r, "PUMP", {"each": each, "power": 0, "toughness": 0,
			"base_pt": [int(m.get_string(2)), int(m.get_string(3))], "duration": "END_OF_TURN"})
	## "Another target creature blocks it this turn if able." (Feral Contest, Monstrous Step): the one targeted before
	m = _m("^((?:up to one |another |up to one other ).*target creature|up to one other target creature) blocks it this (turn|combat) if able$", s)
	if m != null and r._targets.size() == 1 and not r._other_it:
		var made_to := r._target(m.get_string(1))
		var must := {"target": made_to, "of": 0}
		if m.get_string(2).to_lower() == "combat":
			must["this_combat"] = true
		return made_to >= 0 and _add(r, "MUST_BLOCK", must)
	## "It phases out until ~ leaves the battlefield.", "It can't phase in for as long as you control ~."
	if _m("^it phases out until ~ leaves the battlefield$", s) != null and not r._targets.is_empty():
		return _add(r, "PHASE_OUT", {"target": r._targets.size() - 1, "held": "HERE"})
	if _m("^it can't phase in for as long as you control ~$", s) != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "PHASE_OUT":
		(r._effects[-1]["params"] as Dictionary)["held"] = "CONTROL"
		return true
	## "Exile any number of other nontoken creatures you control until ~ leaves the battlefield."
	m = _m("^exile any number of (?:other )?((?:[a-z-]+ )*[a-z]+ you control) until (?:~|it) leaves the battlefield$", s)
	if m != null and not s.to_lower().contains("target"):
		var held := OracleIr.LateWords._things(r, m.get_string(1))
		return not held.is_empty() and OracleIr.words_known(held) and _add(r, "DO_SOME", {"act": "EXILE", "query": held.merged({"other": true}), "any": true, "until_leaves": true})
	## "Sacrifice it unless you sacrifice any number of creatures with total power 12 or greater."
	m = _m("^sacrifice (?:it|~) unless you sacrifice any number of (creatures) with total power (\\d+) or greater$", s)
	if m != null:
		return _add(r, "SAC_UNLESS_TOTAL", {"query": {"type": "creature"}, "n": int(m.get_string(2))})
	## "~ deals half X damage, rounded down, to any target, and half X damage, rounded up, to you."
	if _m("^~ deals half x damage, rounded down, to any target, and half x damage, rounded up, to you$", s) != null:
		var hit := r._target("any target")
		return hit >= 0 and _add(r, "DEAL_DAMAGE", {"n": {"expr": "X", "div": 2}, "target": hit}) and _add(r, "DEAL_DAMAGE", {"n": {"expr": "X", "div": 2, "up": true}, "who": "CONTROLLER"})
	## "Return target creature card of that color ... For each color, return up to one target card of that color from your graveyard to your hand."
	m = _m("^for each color, return up to one target ((?:[a-z]+ )?card) of that color from your graveyard to your hand$", s)
	if m != null and r._targets.is_empty():
		var kind4 := {} if m.get_string(1).to_lower() == "card" else _cards(r, m.get_string(1))
		if m.get_string(1).to_lower() != "card" and kind4.is_empty():
			return false
		for hue in ["white", "blue", "black", "red", "green"]:
			var at7 := r._add_target("CARD_IN_ZONE", kind4.merged({"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER", "color": hue}))
			(r._targets[at7] as Dictionary)["optional"] = true
			_add(r, "MOVE_ZONE", {"target": at7, "to": "HAND"})
		return true
	## "Each creature with mana value X or less loses all abilities until end of turn. Destroy those creatures."
	## "When ~ enters, exile target creature an opponent controls until an opponent becomes the monarch."
	m = _m("^exile (target .+?) until an opponent becomes the monarch$", s)
	if m != null:
		var jailed := r._target(m.get_string(1))
		return jailed >= 0 and _add(r, "EXILE_TILL_MONARCH", {"target": jailed})
	## "Until end of turn, target creature you control gains flying and has base toughness 1."
	m = _m("^(?:until end of turn, )?(target .+?) (?:gains (.+?) and )?has base (power|toughness) (\\d+)( until end of turn)?$", s)
	if m != null and (s.to_lower().begins_with("until end of turn, ") != (m.get_string(5) != "")):
		var given: Array = [] if m.get_string(2) == "" else r._keywords(m.get_string(2))
		if m.get_string(2) != "" and given.is_empty():
			return false
		var slot := r._target(m.get_string(1))
		var size := int(m.get_string(4))
		return slot >= 0 and _add(r, "PUMP", {"target": slot, "power": 0, "toughness": 0, "keywords": given, "duration": "END_OF_TURN",
			"base_pt": [size, null] if m.get_string(3).to_lower() == "power" else [null, size]})
	## "..., the creature you control gains indestructible until end of turn."
	m = _m("^the creature you control (gains|gets) (.+)$", s)
	if m != null and r._is_spell:
		var mine := -1
		for i in r._targets.size():
			var spec: Dictionary = r._targets[i]
			if str(spec["kind"]) == "PERMANENT" and str((spec.get("query", {}) as Dictionary).get("controller", "")) == "SOURCE_CONTROLLER":
				mine = i
		var at := r._effects.size()
		if mine < 0 or not r._clause("~ %s %s" % [m.get_string(1), m.get_string(2)]) or r._effects.size() != at + 1:
			r._effects.resize(at)
			return false
		var p: Dictionary = r._effects[at]["params"]
		if str(r._effects[at]["kind"]) != "PUMP" or not bool(p.get("self", false)):
			r._effects.resize(at)
			return false
		p.erase("self")
		p["target"] = mine
		return true
	## Radiance: "Target creature and each other creature that shares a color with it get +1/+1 until end of turn."
	m = _m("^(target creature) and each other creature that shares a color with it (get|gain) (.+)$", s)
	if m != null:
		var at2 := r._effects.size()
		if not r._clause("%s %ss %s" % [m.get_string(1), m.get_string(2), m.get_string(3)]) or r._effects.size() != at2 + 1 or str(r._effects[at2]["kind"]) != "PUMP":
			return false
		var more: Dictionary = (r._effects[at2]["params"] as Dictionary).duplicate(true)
		var beam := int(more["target"])
		more.erase("target")
		more["each"] = {"type": "creature", "hue_of": beam, "but_target": beam}
		return _add(r, "PUMP", more)
	return false


## What players do, or are made to do.
static func _players(r: OracleIr, s: String) -> bool:
	## "Whenever a player casts a noncreature spell, each of that player's opponents may draw a card."
	var m := _m("^each of that player's opponents (.+)$", s)
	if m != null and r._player_event:
		var at := r._effects.size()
		if not r._clause("each opponent %s" % m.get_string(1)) or r._effects.size() != at + 1:
			r._effects.resize(at)
			return false
		var p: Dictionary = r._effects[at]["params"]
		if str(p.get("who", "")) != "EACH_OPPONENT":
			r._effects.resize(at)
			return false
		p["who"] = "TRIGGER_FOES"
		return true
	m = _m("^change your life total to (.+)$", s)
	if m != null:
		var n: Variant = int(m.get_string(1)) if m.get_string(1).is_valid_int() else r._amount_phrase(m.get_string(1))
		return n != null and _add(r, "SET_LIFE", {"n": n, "who": "CONTROLLER"})
	## "Whenever ~ attacks, you may draw cards equal to its power. If you do, discard that many cards."
	if _m("^discard that many cards$", s) != null and r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "DRAW"):
		for i in range(r._effects.size() - 1, -1, -1):
			var had: Dictionary = r._effects[i]["params"]
			if str(r._effects[i]["kind"]) == "DRAW":
				if had.get("n") is Dictionary and not (had["n"] as Dictionary).has("memo"):
					(had["n"] as Dictionary)["memo"] = "drew"
				var again: Variant = had["n"]
				return _add(r, "DISCARD", {"n": (again as Dictionary).duplicate(true) if again is Dictionary else again, "who": "CONTROLLER"})
	## "Whenever you attack, each opponent loses life equal to the number of creatures attacking them."
	if _m("^each opponent loses life equal to the number of creatures attacking them$", s) != null:
		return _add(r, "AS_PLAYERS", {"who": "EACH_OPPONENT", "link": "seat_%d" % (r._effects.size() + 1),
			"do": [{"kind": "LOSE_LIFE", "params": {"n": {"query": {"type": "creature", "attacking": true, "attacks": "YOU"}}, "who": "CONTROLLER", "as_seat": true}}]})
	## "For each spell and ability your opponents control, counter it unless its controller pays {4}."
	m = _m("^for each (spell|spell and ability|ability) your opponents control, counter it unless its controller pays ((?:\\{[0-9wubrgcx]+\\})+)$", s)
	if m != null and not m.get_string(2).to_lower().contains("x"):
		return _add(r, "TAX_STACK", {"cost": m.get_string(2).to_upper(), "what": {"spell": "SPELLS", "ability": "ABILITIES"}.get(m.get_string(1).to_lower(), "BOTH")})
	return false


## A Commander game has nothing outside it to fetch, so these do nothing, and History says why.
static func _wishes(r: OracleIr, s: String) -> bool:
	for way in ["^(?:reveal|put|play) (?:an?|exactly two|up to four) (?:[a-z]+ (?:or [a-z]+ )?)?cards? you own(?: named ~| with different names)? from outside the game(?:,? and put (?:it|them) into your hand| into your hand| on top of your library| this turn)?$",
			"^shuffle up to [a-z]+ cards you own from outside the game into your library$",
			"^cast any number of [a-z]+ spells from among cards you own outside the game without paying their mana costs$",
			"^the next time you would draw a card this turn, instead put a card you own from outside the game into your hand$"]:
		if _m(way, s) != null:
			return _add(r, "OUTSIDE", {})
	return false


# --- What sets it off, when, how many ----------------------------------------------------------------------------------------------------------------

static func header(r: OracleIr, h: String) -> Dictionary:
	## "Whenever you cast an artifact or creature spell using mana produced by ~"
	var m := _m("^(.*\\bcasts? an? .+ spell) using mana produced by ~$", h)
	if m != null:
		var trig := r._header(m.get_string(1))
		if trig.is_empty() or trig.has("condition"):
			return {}
		trig["condition"] = {"spent_from": {"mine": true, "of": "EVENT"}}
		return trig
	if _m("^(?:whenever |when )?you choose a creature as your ring-bearer$", h) != null:
		return {"on": "EV_DID", "who": "YOU", "is": {"ring_bearer": true}}
	if _m("^(?:whenever |when )?an opponent gains control of a permanent from you$", h) != null:
		return {"on": "TAKEN_FROM_YOU"}
	## "Whenever you cast a Doctor spell or creature spell with doctor's companion"
	if _m("^you cast a doctor spell or creature spell with doctor's companion$", h) != null:
		return {"on": "SPELL_CAST", "who": "YOU", "filter": {"query": {"any": [{"subtype": "Doctor"}, {"type": "creature", "keyword": "Doctor's companion"}]}}}
	## "Whenever an opponent casts a noncreature spell with mana value less than ~'s power"
	m = _m("^(.*\\bcasts? an? .*spell) with mana value (less|greater) than ~'s (power|toughness)$", h)
	if m != null:
		var trig2 := r._header(m.get_string(1))
		if str(trig2.get("on", "")) != "SPELL_CAST":
			return {}
		var less := m.get_string(2).to_lower() == "less"
		var fits: Dictionary = trig2.get_or_add("filter", {})
		(fits.get_or_add("query", {}) as Dictionary)["limits"] = {"mv_max" if less else "mv_min": {"expr": "SELF_" + m.get_string(3).to_upper(), "add": -1 if less else 1}}
		return trig2
	return {}


static func condition(r: OracleIr, t: String) -> Dictionary:
	## "you control artifacts named Crown of Empires and Scepter of Empires", "there are no Zombies on the battlefield"
	var both := _m("^you control (creatures|artifacts|lands|permanents) named ([a-z',\\- ]+?) and ([a-z',\\- ]+)$", t)
	if both != null:
		var one := r._condition("you control an artifact named " + both.get_string(2))
		var two := r._condition("you control an artifact named " + both.get_string(3))
		if one.is_empty() or two.is_empty():
			return {}
		if both.get_string(1).to_lower() != "artifacts":
			var word := both.get_string(1).to_lower().trim_suffix("s")
			for c in [one, two]:
				if not (c.get("controls") is Dictionary):
					return {}
				((c as Dictionary)["controls"] as Dictionary).erase("type")
				if word != "permanent":
					((c as Dictionary)["controls"] as Dictionary)["type"] = word
		return {"all": [one, two]}
	var none := _m("^there are no ([a-z ]+?) on the battlefield$", t)
	if none != null:
		var any_of := OracleIr.LateWords._things(r, none.get_string(1))
		if any_of.is_empty() or not OracleIr.words_known(any_of):
			return {}
		return {"amount": {"query": any_of}, "n_max": 0}
	if t in ["it isn't a combat phase", "it isn't combat"]:
		return {"any": [{"step_max": EngineEnums.Step.PRECOMBAT_MAIN}, {"step_min": EngineEnums.Step.POSTCOMBAT_MAIN}]}
	if t == "it's enchanted or equipped" and r._self_it:
		return {"any": [{"is": {"enchanted": true}}, {"is": {"equipped": true}}]}
	var m := _m("^mana from ((?:an? )?[a-z]+(?: sources?)?) was spent to activate it$", t)
	if m != null and r._event_on == "ABILITY_ACTIVATED" and mana_kind(m.get_string(1)) != "":
		return {"spent_from": {"kinds": [mana_kind(m.get_string(1))], "min": 1, "of": "EVENT"}}
	m = _m("^(?:(\\w+) or more )?mana from ((?:an? )?[a-z]+(?: sources?)?) (?:was|were) spent to (cast|activate) (it|~|that spell|this ability)$", t)
	if m != null:
		var kind := mana_kind(m.get_string(2))
		var least := OracleIr._num(m.get_string(1)) if m.get_string(1) != "" else 1
		if kind == "" or least <= 0 or (m.get_string(3) == "activate") != (m.get_string(4) == "this ability"):
			return {}
		if m.get_string(3) == "activate":
			return {"done": {"expr": "SPENT_FROM", "kinds": [kind], "of": "ACT"}, "min": least}
		var whose := _whose_mana(r, m.get_string(4))
		return {} if whose == "ENTERING" else {"spent_from": {"kinds": [kind], "min": least, "of": whose}}
	m = _m("^exactly (\\w+) colors of mana were spent to activate this ability$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"done": {"expr": "ACT_COLORS"}, "min": OracleIr._num(m.get_string(1)), "max": OracleIr._num(m.get_string(1))}
	if t == "no colored mana was spent to cast it" and r._spell_trigger:
		return {"of_trigger": {"not": {"spent_colors_min": 1}}}
	m = _m("^you (?:control an?|each control an?) ([a-z ]+?) %s$" % MOST, t)
	if m != null:
		var kind := OracleIr.LateWords._things(r, m.get_string(1))
		var most := _most(r, m, 2, kind) if not kind.is_empty() else {}
		return {} if most.is_empty() else {"controls": kind.merged({"most": most}), "min": 1}
	m = _m("^you control the (creature|artifact) with the greatest (power|toughness|mana value) or tied for the greatest \\2$", t)
	if m != null:
		return {"controls": {"type": m.get_string(1), "most": {"stat": "mv" if m.get_string(2) == "mana value" else m.get_string(2), "among": {"type_any": [m.get_string(1)]}, "of": "ALL"}}, "min": 1}
	m = _m("^you control each creature on the battlefield with the greatest (power|toughness)$", t)
	if m != null:
		var top := {"stat": m.get_string(1), "among": {"type_any": ["creature"]}, "of": "ALL"}
		return {"all": [{"controls": {"type": "creature", "most": top}, "min": 1}, {"not": {"amount": {"query": {"type": "creature", "controller": "OPPONENT", "most": top.duplicate(true)}}, "n_min": 1}}]}
	m = _m("^enchanted (?:creature|permanent) is an? (creature) %s$" % MOST, t)
	if m != null:
		var of_all := _most(r, m, 2, {"type": "creature"})
		return {} if of_all.is_empty() else {"host": {"type": "creature", "most": of_all}}
	match t:
		"you chose a creature other than ~ as your ring-bearer":
			return {"ring_other": true}
		"an opponent searched their library this turn":
			return {"fact": {"who": "OPPONENT", "what": "searched", "min": 1}}
		"~ is the first spell you've cast this game", "~ is the first spell you cast this game":
			return {"first_spell": true}

		"you didn't attack with a creature this turn", "you haven't attacked with a creature this turn":
			var did := r._condition_any("you attacked with a creature this turn")
			return {} if did.is_empty() else {"not": did}

		"enchanted creature has toxic":
			return {"host": {"keyword": "Toxic"}}
		"its toughness was less than 1" when r._event_on == "DIES":
			return {"left_was": {"toughness_max": 0}}
		"~ dealt damage to it this turn" when r._event_on == "DIES":
			return {"hurt_the_dead": true}
	m = _m("^you have (\\w+) or (more|fewer) cards in your library$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		var size := OracleIr._num(m.get_string(1))
		return {"amount": {"expr": "LIBRARY"}, "n_min": size} if m.get_string(2) == "more" else {"not": {"amount": {"expr": "LIBRARY"}, "n_min": size + 1}}
	m = _m("^(\\w+) or more (.*?)cards are in your graveyard$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return r._condition_any("there are %s or more %scards in your graveyard" % [m.get_string(1), m.get_string(2)])
	m = _m("^all (.+?) you control are (white|blue|black|red|green|colorless|tapped|untapped|artifacts|creatures)$", t)
	if m != null:
		var mine := OracleIr.LateWords._things(r, m.get_string(1) + " you control")
		var said := m.get_string(2)
		if mine.is_empty():
			return {}
		mine["none"] = [{"color": OracleIr.COLOR_LETTERS[said]} if OracleIr.COLOR_LETTERS.has(said) else ({"type": said.trim_suffix("s")} if said.ends_with("s") else {said: true})]
		return {"not": {"controls": mine, "min": 1}}
	m = _m("^you (?:have )?cast a spell with mana value (\\d+) or greater this turn$", t)
	if m != null:
		return {"amount": {"expr": "TURN", "of": "CAST_MV", "stat": "max"}, "n_min": int(m.get_string(1))}
	m = _m("^you (?:have )?put (?:an?|one or more) (?:([a-z0-9+/-]+) )?counters? on a creature this turn$", t)
	if m != null:
		var laid := {"expr": "TURN", "of": "COUNTERS_BY", "among": {"type": "creature"}}
		if m.get_string(1) != "":
			laid["name"] = m.get_string(1)
		return {"amount": laid, "n_min": 1}
	return {}


## An amount nothing else reads ("your Ring-bearer's power"); null when it isn't understood.
static func amount(r: OracleIr, phrase: String) -> Variant:
	var m := _m("^your ring-bearer's (power|toughness)$", phrase)
	if m != null:
		return {"expr": "GREATEST_AMONG", "stat": m.get_string(1).to_lower(), "among": {"ring_bearer": true, "controller": "SOURCE_CONTROLLER"}}
	m = _m("^the (greatest|total) (power|toughness|mana value) (?:among|of) (?:those creatures|them)$", phrase)
	if m != null and r._event_on == "ATTACKS" and r._event_group:
		return {"expr": "GREATEST_AMONG" if m.get_string(1).to_lower() == "greatest" else "TOTAL_AMONG", "stat": m.get_string(2).to_lower(),
			"among": r._attackers.merged({"attacking": true, "controller": "SOURCE_CONTROLLER"}, true)}
	m = _m("^the greatest power or toughness among (.+)$", phrase)
	if m != null:
		var of_them: Array = [r._amount_phrase("the greatest power among " + m.get_string(1)), r._amount_phrase("the greatest toughness among " + m.get_string(1))]
		return {"expr": "MAX", "of": of_them} if not of_them.has(null) else null
	return null


static func count(r: OracleIr, phrase: String) -> Variant:
	var m := _m("^mana from ((?:an? )?[a-z]+(?: sources?)?)(?: that was)? spent to (cast|activate) (it|~|them|that spell|this ability)$", phrase.strip_edges())
	if m != null and mana_kind(m.get_string(1)) != "":
		var whose := "ACT" if m.get_string(3).to_lower() == "this ability" else ("ENTERING" if m.get_string(3).to_lower() == "them" else _whose_mana(r, m.get_string(3).to_lower()))
		return {"expr": "SPENT_FROM", "kinds": [mana_kind(m.get_string(1))], "of": whose}
	if _m("^cards? scried this way$", phrase.strip_edges()) != null and r._event_on == "SCRIED":
		return {"expr": "EVENT_AMOUNT"}
	m = _m("^((?:the number of )?.+) defending player controls$", phrase.strip_edges())
	if m != null and not r._event_on.contains("ATTACK"):
		return r._count_expr(m.get_string(1).trim_prefix("the number of ") + " your opponents control")
	if _m("^(?:the amount of )?unspent mana you have$", phrase.strip_edges()) != null:
		return {"expr": "MANA_POOL", "color": ""}
	m = _m("^((?:.+ )?cards?) in the chosen player's graveyard$", phrase.strip_edges())
	if m != null:
		var kind := m.get_string(1).to_lower().trim_suffix("s")
		var q := {} if kind == "card" else _cards(r, kind)
		if kind != "card" and (q.is_empty() or not OracleIr.words_known(q)):
			return null
		return {"query": q.merged({"zone": "GRAVEYARD", "owners": "CHOSEN"})}
	return null


# --- Lines ------------------------------------------------------------------------------------------------------------------------------------------

static func line(def: CardDefinition, t: String) -> Array:
	var out := _twice(t)
	if out.is_empty() and t.to_lower().contains("mana of that color"):
		out = _hued_mana(def, t)
	if out.is_empty() and t.to_lower().contains("mana from "):
		out = _paid_spells(t)
	if out.is_empty():
		out = _odd_lines(def, t)
	return out


const LANDWALKS := ["plains", "islands", "swamps", "mountains", "forests"]


static func _more_tokens(m: RegExMatch) -> Array:
	var each := m.get_string(3).to_lower() == "that many"
	var rule := token_rule((m.get_string(1) + m.get_string(2)).strip_edges(), m.get_string(4), each)
	return [OracleIr._st({"scope": "NONE", "tokens_too": rule.merged({"each": each})})] if not rule.is_empty() else []


## {of (which tokens: {type} or {subtype}), token or spec (what else is made)}, {} when it isn't understood. `many`: `words` are about several.
static func token_rule(like: String, words: String, many: bool) -> Dictionary:
	var of := {}
	if like.to_lower() in ["creature", "artifact", "enchantment"]:
		of["type"] = like.to_lower()
	elif like != "":
		if SubtypeDb.canonical(like) == "":
			return {}
		of["subtype"] = SubtypeDb.canonical(like)
	var r := OracleIr.new()
	var one := RegEx.create_from_string("(?i)\\btokens\\b").sub(words, "token") if many else words
	if not r._clause("create a " + one) or r._effects.size() != 1 or str(r._effects[0]["kind"]) != "CREATE_TOKEN":
		return {}
	var p: Dictionary = r._effects[0]["params"]
	for k in p:
		if not str(k) in ["spec", "token", "count", "tapped"] or (str(k) == "count" and not (p[k] is int and int(p[k]) == 1)) or (str(k) == "tapped" and bool(p[k])):
			return {}
	var rule := {"of": of}
	if p.has("token"):
		rule["token"] = p["token"]
	else:
		rule["spec"] = p["spec"]
	return rule


static func _odd_lines(def: CardDefinition, t: String) -> Array:
	var low := t.to_lower()
	match low:
		"creatures with landwalk abilities can be blocked as though they didn't have those abilities":
			return [OracleIr._st({"scope": "ALL", "query": {"type": "creature"}, "keywords": ["Can be blocked despite landwalk"]})]
		"you may activate loyalty abilities of ~ on any player's turn any time you could cast an instant":
			return [OracleIr._st({"scope": "NONE", "fast_acts": "OWN_LOYALTY"})]
		"you can cast spells only during your turn. you can't cast more than two spells each turn":
			return [OracleIr._st({"scope": "NONE", "ban": {"cast": {"filter": {}}, "who": "YOU", "turn": "NOT_THEIRS"}}), OracleIr._st({"scope": "NONE", "ban": {"who": "YOU", "cast": {"max": 2, "filter": {}}}})]
	## "If one or more tokens would be created under your control, those tokens plus that many 1/1 green Squirrel creature tokens are created instead."
	var plus := _m("^(?:if you would create one or more (.*?)tokens, instead create|if one or more (.*?)tokens would be created under your control,) those tokens plus (that many|an? additional|an?) (.+? tokens?(?: with [a-z ]+?)?)(?: are created instead)?$", t)
	if plus != null:
		return _more_tokens(plus)
	## "As you cascade, you may put a land card from among the exiled cards onto the battlefield tapped."
	if low == "as you cascade, you may put a land card from among the exiled cards onto the battlefield tapped":
		return [OracleIr._st({"scope": "NONE", "cascade_land": true})]
	## "{X}, {T}: Create a token that's a copy of the exiled card. X is the mana value of that card."
	if low.ends_with(". x is the mana value of that card") and low.contains("{x}") and low.contains("the exiled card"):
		var made := OracleIr._read_clean(def, t.substr(0, low.rfind(". x is ")) + ".")
		if made.size() != 1 or str(made[0]["kind"]) != "ACTIVATED":
			return []
		(made[0].get_or_add("restrictions", []) as Array).append({"x_is": {"expr": "EXILED_STAT", "stat": "mv"}})
		return made
	## "You may reveal ~ from your opening hand. If you do, at the beginning of the first upkeep, each opponent mills seven cards."
	var first := _m("^you may reveal ~ from your opening hand\\. if you do, at the beginning of (the first upkeep|your first upkeep|your first main phase of the game), (.+)$", t)
	if first != null:
		var acts1 := OracleIr._read_clean(def, "At the beginning of your upkeep, %s." % first.get_string(2))
		if acts1.size() != 1 or OracleIr.has_note(acts1) or not (acts1[0].get("targets", []) as Array).is_empty() or JSON.stringify(acts1).contains("\"self\":true"):
			return []
		var whole := {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "effects": acts1[0]["effects"], "restrictions": []}
		return [OracleIr._st({"scope": "NONE", "opening": {"step": "MAIN1" if first.get_string(1).ends_with("game") else "UPKEEP",
			"whose": "ANY" if first.get_string(1).to_lower().begins_with("the ") else "YOURS", "ability": whole}})]
	## "Spells your opponents cast that target you or a permanent you control cost {2} more to cast."
	var aimed := _m("^spells your opponents cast that target you or (a permanent you control) cost (\\{\\d+\\}) more to cast$", t)
	if aimed != null:
		var tax := OracleIr._read_clean(def, "Spells your opponents cast that target %s cost %s more to cast." % [aimed.get_string(1), aimed.get_string(2)])
		if tax.size() != 1 or not str(tax[0]).contains("\"targets\": {"):
			return []
		var rule: Dictionary = (tax[0]["static"] as Dictionary).get("cost_change", {})
		if not rule.get("targets") is Dictionary:
			return []
		(rule["targets"] as Dictionary)["me"] = true
		return tax
	## "Reveal the first card you draw each turn. Whenever you reveal a creature card this way, draw a card."
	var peeked := _m("^reveal the first card you draw each turn\\. whenever you reveal an? (.+ card) this way, (.+)$", t)
	if peeked != null:
		var shown := _cards(OracleIr.new(), peeked.get_string(1))
		var then2 := OracleIr._read_clean(def, "Whenever you draw your first card each turn, %s." % peeked.get_string(2))
		if shown.is_empty() or not OracleIr.words_known(shown) or then2.size() != 1 or OracleIr.has_note(then2) or str((then2[0]["trigger"] as Dictionary).get("on", "")) != "DRAWS":
			return []
		(then2[0]["trigger"] as Dictionary)["card"] = shown
		return [OracleIr._st({"scope": "NONE", "show_first_draw": true})] + then2
	if low == "lethal damage dealt to creatures you control is determined by their power rather than their toughness":
		return [OracleIr._st({"scope": "NONE", "lethal_by_power": true})]
	## "{T}: Add {C}. If you control creatures named Mine Worker and Power Plant Worker, add {C}{C}{C} instead.": the words of the condition are read below
	## "As ~ enters, sacrifice any number of permanents. ~ enters with that many +1/+1 counters on it."
	var eaten := _m("^as ~ enters, sacrifice any number of (?:other )?(.+?)\\. ~ enters with that many \\+1/\\+1 counters on it$", t)
	if eaten != null:
		var fed := OracleIr._read_clean(def, "When ~ enters, sacrifice any number of other %s. Put that many +1/+1 counters on it." % eaten.get_string(1))
		if fed.size() != 1 or OracleIr.has_note(fed) or str(fed[0]["kind"]) != "TRIGGERED":
			return []
		fed[0]["trigger"] = {"on": "AS_ENTERS"}
		return fed
	if low == "as long as ~ is in your graveyard, if you would learn, you may instead return ~ to the battlefield":
		return [OracleIr._st({"scope": "NONE", "condition": {"self_zone": ["GRAVEYARD"]}, "learn_back": true})]
	if low == "during combat, players can't cast instant spells or activate abilities that aren't mana abilities":
		return [OracleIr._st({"scope": "NONE", "condition": {"step_min": EngineEnums.Step.BEGIN_COMBAT, "step_max": EngineEnums.Step.END_COMBAT},
			"ban": {"who": "ANY", "cast": {"filter": {"type": "instant"}}, "activate": {}}})]
	## "As long as you have 5 or less life, if you would gain life, you gain twice that much life instead."
	var held := _m("^as long as (you have \\d+ or less life), (if you would gain life, you gain twice that much life instead)$", t)
	if held != null:
		var while_low := OracleIr.new()._condition_any(held.get_string(1))
		return [] if while_low.is_empty() else [OracleIr._st({"scope": "NONE", "condition": while_low, "life_gain_mult": 2})]
	## "Whenever an opponent casts a spell or activates an ability, if mana from a Treasure was spent to cast it or activate it, ...": one for each
	var m := _m("^(whenever (?:you|an opponent|a player)) casts? a spell or activates? an ability, if (.+?) was spent to cast it or activate it, (.+)$", t)
	if m != null:
		var s := "" if m.get_string(1).to_lower().ends_with("you") else "s"
		var casts := OracleIr._read_clean(def, "%s cast%s a spell, if %s was spent to cast it, %s." % [m.get_string(1), s, m.get_string(2), m.get_string(3)])
		var acts := OracleIr._read_clean(def, "%s activate%s an ability, if %s was spent to activate it, %s." % [m.get_string(1), s, m.get_string(2), m.get_string(3)])
		return [] if casts.is_empty() or acts.is_empty() else casts + acts
	## "Whenever an opponent gains control of a permanent from you, ...", "Whenever you choose a creature as your Ring-bearer, ..."
	## "Prevent all damage that would be dealt to a creature by another creature if they share a color."
	if low == "prevent all damage that would be dealt to a creature by another creature if they share a color":
		return [OracleIr._st({"scope": "NONE", "shield": {"from": {"other": true, "share_color": true, "q": {"type": "creature"}}, "to": {"object": {"type": "creature"}}}})]
	return []


## "Each spell you cast has split second if mana from an artifact was spent to cast it.", "The first spell you cast each turn that mana from a Treasure was
## spent to cast has cascade."
static func _paid_spells(t: String) -> Array:
	var m := _m("^each spell you cast has ([a-z ]+) if mana from ((?:an? )?[a-z]+) was spent to cast it$", t)
	var first := false
	var what := ""
	var kind := ""
	if m != null:
		what = m.get_string(1)
		kind = mana_kind(m.get_string(2))
	else:
		m = _m("^the first spell you cast each turn that mana from ((?:an? )?[a-z]+) was spent to cast has ([a-z ]+)$", t)
		if m == null:
			return []
		first = true
		what = m.get_string(2)
		kind = mana_kind(m.get_string(1))
	var texts := OracleIr.LentKeywords.read_texts(what, OracleIr.LentKeywords.FOR_SPELLS)
	if kind == "" or texts.is_empty():
		return []
	var spell := {"who": "YOU", "filter": {"spent_from": {"kinds": [kind]}}}
	if first:
		spell["first_paid"] = kind
	return [OracleIr._st({"scope": "NONE", "lend_kw": {"spell": spell, "texts": texts}})]


## "{2}, {T}: Choose a color. Add an amount of mana of that color equal to your devotion to that color." (Nykthos): the amount depends on the color, so
## it's five mana abilities to choose from; "{T}: Choose a color. Add one mana of that color for each different power among creatures you control."
static func _hued_mana(def: CardDefinition, t: String) -> Array:
	var m := _m("^([^:]+): choose a color\\. add (?:an amount of mana of that color equal to (.+)|one mana of that color for each (.+))$", t)
	if m == null:
		return []
	var much := m.get_string(2) if m.get_string(2) != "" else "the number of " + m.get_string(3).replace("different power among", "different powers among")
	if not much.to_lower().contains("that color"):
		return OracleIr._read_clean(def, "%s: Add X mana of any one color, where X is %s." % [m.get_string(1), much])
	var out: Array = []
	for hue in ["white", "blue", "black", "red", "green"]:
		var one := OracleIr._read_clean(def, "%s: Add an amount of {%s} equal to %s." % [m.get_string(1), OracleIr.COLOR_LETTERS[hue], much.replace("that color", hue)])
		if one.size() != 1 or str((one[0] as Dictionary)["kind"]) != "MANA" or OracleIr.has_note(one):
			return []
		out.append_array(one)
	return out


## CR 603.2d: "If a triggered ability of <whose> triggers, that ability triggers an additional time" (static `twice`), "If <something happening> causes a
## triggered ability of a permanent you control to trigger, ..." (`extra_trigger`: TriggerManager.trigger_count).
static func _twice(t: String) -> Array:
	var m := _m("^(?:as long as (.+?), )?if a triggered ability of (.+?) triggers(?: while (.+?))?, (?:that ability|it) triggers an additional time$", t)
	if m != null:
		var st := {"scope": "NONE", "twice": {}}
		var when := m.get_string(1) if m.get_string(1) != "" else m.get_string(3)
		if when != "":
			st["condition"] = OracleIr.new()._condition_any(when)
			if (st["condition"] as Dictionary).is_empty():
				return []
		var whose := m.get_string(2)
		if _m("^equipped creature$", whose) != null:
			st["twice"] = {"host": true}
		elif _m("^~ or an equipment attached to it$", whose) != null:
			st["twice"] = {"query": {"any": [{"self": true}, {"subtype": "Equipment", "attached_to_source": true}]}}
		else:
			var split := _m("^an? ([a-z]+) spell you control or (another .+)$", whose)
			if split != null:
				var spell := group("a %s permanent you control" % split.get_string(1))
				if spell.is_empty():
					return []
				st["twice"]["spell"] = spell
				whose = split.get_string(2)
			var q: Dictionary = {"controller": "SOURCE_CONTROLLER"} if whose == "a permanent you control" else group(whose)
			if q.is_empty():
				return []
			st["twice"]["query"] = q
		return [OracleIr._st(st)]
	m = _m("^if (.+?) causes a triggered ability of a permanent you control to trigger, that ability triggers an additional time$", t)
	if m == null:
		return []
	var moving := _m("^(.+?) entering or leaving the battlefield$", m.get_string(1))
	if moving != null:
		var who := group(moving.get_string(1))
		return [] if who.is_empty() else [OracleIr._st({"scope": "NONE", "extra_trigger": {"on": ["ENTERS_BATTLEFIELD", "LEAVES", "DIES", "DIES_OR_EXILED"], "subject": who}})]
	var cause: Dictionary = {"a player drawing a card": {"on": ["DRAWS"]},
		"you gaining life": {"on": ["LIFE_GAINED", "EV_LIFE_GAINED"], "by_you": true},
		"turning a face-down permanent face up": {"on": ["TURNED_FACE_UP"]},
		"you casting or copying an instant or sorcery spell": {"on": ["SPELL_CAST", "EV_COPIED"], "by_you": true, "subject": {"type_any": ["instant", "sorcery"]}},
		"a creature you control dealing combat damage to a player": {"on": ["COMBAT_DAMAGE_TO_PLAYER", "DEALS_DAMAGE", "SOURCE_DAMAGE", "YOU_DAMAGED"], "combat_hit": true,
			"subject": {"type": "creature", "controller": "SOURCE_CONTROLLER"}}}.get(m.get_string(1).to_lower(), {})
	return [] if cause.is_empty() else [OracleIr._st({"scope": "NONE", "extra_trigger": cause})]
