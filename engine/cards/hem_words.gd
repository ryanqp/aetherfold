extends RefCounted
## Reads lines no other helper knows: "Put the cards in your hand on the bottom of your library in any order, then draw that many cards.",
## "If one or more charge counters would be put on an artifact you control, that many plus one ...", "For each kind of counter on target
## permanent, ...", conditions about the turn before this one, "it becomes your choice of a 3/3 creature or a 2/2 creature with flying".
## Tried after RimWords; what it writes is done by engine/abilities/hem_effects.gd. No class_name: preload it (HemWords).

## Whole texts in words the reader knows (ExtraWords.said_plainly): [has to be in it, pattern, instead].
const NookWords = preload("res://engine/cards/nook_words.gd")

const TEXT_SAME := [
	["Pay {1} for each ", "(?m)^Pay (\\{\\d\\}) for each ([^:\"]+? counter on ~): (.+)$", "{0}: $3 This ability costs $1 more to activate for each $2."],
	["deals damage to a creature, that ", "(?i)(whenever an? ([A-Z][a-z]+) you control deals damage to a creature, )that \\2 deals", "$1it deals"],
	["are dealt combat damage, if any of that damage was dealt by a", "(?i)whenever your opponents are dealt combat damage, if any of that damage was dealt by a ([a-z]+), ", "Whenever one or more $1s deal combat damage to an opponent, "],
	["ability causes you to add one or more mana of the chosen color", "(?i)whenever a land's ability causes you to add one or more mana of the chosen color, ", "Whenever you tap a land for mana of the chosen color, "],
	["if enchanted creature has flying, ~ deals", "(?i)(if enchanted creature has flying, ~ deals \\d+ damage to )that creature and ~", "$1enchanted creature. ~"],
	["with power, toughness, or mana value", "with power, toughness, or mana value", "with power or toughness or mana value"],
	["it deals 10 damage divided as you choose", "(?i)(if ~ was kicked, )it (deals \\d+ damage divided as you choose among any number of targets instead)", "$1~ $2"],
	["destroy all Equipment attached to that creature at end of combat", "(?i)(destroy all Equipment attached to that creature) at end of combat", "$1 at the beginning of the next end of combat step"],
	["with vanishing", "(?i)(creature tokens? with )(vanishing \\d+) and \"", "$1\"$2\" and \""],
	["until the end of that turn", "until the end of that turn", "until end of turn"],
	["return the discarded card from your graveyard", "return the discarded card from your graveyard", "return that card from your graveyard"],
	["would deal damage to a player, you may prevent X of that damage, where X is the number of", "(?i)if a source would deal damage to a player, you may prevent X of that damage, where X is ", "If a source would deal damage to you, prevent X of that damage, where X is "],
	["Create a red and white creature token with those characteristics", "(?m)^(\\W*)(\\d/\\d) (Human [A-Z][a-z]+) with (.+)$", "$1Create a $2 red and white $3 creature token with $4"],
	["Create a red and white creature token with those characteristics", "choose one at random\\. Create a red and white creature token with those characteristics", "choose one at random"],
	["When you do, ~ deals X damage to target creature an opponent controls, where X is the amassed", "the amassed Army's power", "the power of the Army you amassed"],
	["then put a +1/+1 counter on that creature for each creature card", "(?i)choose target creature\\. (mill \\w+ cards), then put a \\+1/\\+1 counter on that creature for each (creature card [^.]+)\\.", "$1. Put a +1/+1 counter on target creature for each $2."],
	["until end of turn if its power is 2. Then it fights", "(?i)target creature you control gets (\\S+) until end of turn if its power is (\\d+)\\. then it fights", "Choose target creature you control. If its power is $2, it gets $1 until end of turn. It fights"],
	["before it fights if you control a creature with power 4 or greater", "(?i)target creature you control fights target creature you don't control\\.\\n(?:Ferocious — )?the creature you control gets \\+2/\\+2 until end of turn before it fights if you control a creature with power 4 or greater\\.",
		"Choose target creature you control. If you control a creature with power 4 or greater, that creature gets +2/+2 until end of turn. It fights target creature you don't control."],
	["Shuffle your library, then exile the top card. ", "(?i)(shuffle your library, then exile the top card)\\. ", "$1 of your library. "],
	["instead ~ deals 1 damage to any target and 2 damage to each creature", "(?i)~ deals 2 damage to each creature\\. if the gift was promised, instead ~ deals 1 damage to any target and 2 damage to each creature\\.", "If the gift was promised, ~ deals 1 damage to any target. ~ deals 2 damage to each creature."],
	["You may choose a creature card in your graveyard. If you do, return it", "(?i)you may choose a creature card in your graveyard\\. if you do, return it to the battlefield with an additional \\+1/\\+1 counter on it\\.", "You may return a creature card from your graveyard to the battlefield with a +1/+1 counter on it."],
	["the number of colors among those creatures", "(?i)(Ally creatures you control get [^.]+) the number of colors among those creatures", "$1 the number of colors among Ally creatures you control"],
	["from defending player's graveyard onto the battlefield", "(?i)put target creature card from defending player's graveyard onto the battlefield", "put target creature card from an opponent's graveyard onto the battlefield"],
	["Enchanted creature has base power 0 and has \"", "(?im)^enchanted creature has base power 0 and has (\".+\")$", "Enchanted creature has base power 0.\nEnchanted creature has $1"],
	["Enchanted creature has ward {2} and \"", "(?im)^enchanted creature has ward \\{2\\} and (\".+\")$", "Enchanted creature has ward {2}.\nEnchanted creature has $1"],
	["no other permanents and have no cards in hand", "(?i)no other permanents and have no cards in hand", "no other permanents and you have no cards in hand"],
	["no permanents other than ~ and have no cards in hand", "(?i)you control no permanents other than ~ and have no cards in hand", "you control no other permanents and you have no cards in hand"],
	["If you control that creature, draw two cards", "(?i)(three stun counters on it\\. )if you control that creature, ", "$1If it's a creature you control, "],
	["it gains \"~ can't be blocked\" until end of turn unless", "(?i)it gains \"~ can't be blocked\" until end of turn unless defending player sacrifices a creature of their choice", "defending player may sacrifice a creature. If they don't, ~ can't be blocked this turn"],
	["If the player does, untap the creature", "(?i)(enchanted creature's controller, that player may pay \\{4\\}\\. )if the player does, untap the creature", "$1If they do, untap enchanted creature"],
	["return that card to your hand unless target opponent has ~ deal 3 damage", "(?i)return that card to your hand unless target opponent has ~ deal 3 damage to them", "target opponent may have ~ deal 3 damage to them. If they don't, return that card to your hand"],
	["Untap target creature and each other creature that shares a color with it. Those", "(?i)untap (target creature and each other creature that shares a color with it)\\. those creatures get \\+2/\\+0 until end of turn\\.", "$1 get +2/+0 until end of turn. Untap those creatures."],
	["if you sacrificed one or more permanents this turn, ~ deals that much damage", "(?i)if you sacrificed one or more permanents this turn, ~ deals that much damage to any target", "if you sacrificed a permanent this turn, ~ deals X damage to any target, where X is the number of permanents you've sacrificed this turn"],
	["target creature defending player controls with toughness 2 or less", "(?i)target creature defending player controls with toughness 2 or less", "target creature with toughness 2 or less defending player controls"],
	["Exile all artifacts, creatures, and lands from the battlefield, all cards from all graveyards", "(?i)exile all artifacts, creatures, and lands from the battlefield, all cards from all graveyards, and all cards from all hands", "Exile all artifacts, creatures, and lands. Exile all cards from all graveyards and hands"],
	["return up to one creature card and up to one land card from your graveyard", "(?i)then return up to one creature card and up to one land card from your graveyard to your hand", "Return up to one creature card from your graveyard to your hand. Return up to one land card from your graveyard to your hand"],
	["Activate only as a sorcery and only once.", "(?i)activate only as a sorcery and only once\\.", "Activate only as a sorcery. Activate only once."],
	["you may pay life equal to its power. If you do, put that many +1/+1", "(?i)you may pay life equal to its power\\. if you do, put that many \\+1/\\+1 counters on it", "you may pay X life, where X is its power. If you do, put X +1/+1 counters on it"],
	["create a tapped and attacking", "(?i)create a tapped and attacking (\\d+/\\d+ [^\".]+ token with \"[^\"]+\")", "create a $1 that's tapped and attacking"],
	["damage to himself equal to", "(?i)damage to himself equal to", "damage to itself equal to"],
	["damage to each creature without flying that player controls", "(?i)(if defending player controls no walls, it deals \\d+ damage to each creature without flying) that player controls", "$1 defending player controls"],
	["for each opponent, choose a nonland permanent that player controls. Destroy one of them chosen at random", "(?i)for each opponent, choose a nonland permanent that player controls\\. destroy one of them chosen at random", "choose a nonland permanent an opponent controls. Destroy that permanent"],
	["also regenerate each other creature you control", "(?i)also regenerate each other", "regenerate each other"],
	["Creatures that are green and/or white get an additional -2/-2", "(?i)creatures that are green and/or white get an additional -2/-2", "Green and/or white creatures get -2/-2"],
	["you create a Treasure token for each opponent dealt damage", "(?i)deal damage to your opponents, you create a treasure token for each opponent dealt damage", "deal damage to an opponent, create a Treasure token"],
	["can't cast spells this turn, and creatures that player controls can't attack this turn", "(?i)can't cast spells this turn, and creatures that player controls can't attack this turn", "can't cast spells this turn. Creatures that player controls can't attack this turn"],
	["until end of turn, ~ gains trample and gets +X/+X, where X is that spell's mana value", "(?i)until end of turn, ~ gains trample and gets \\+X/\\+X, where X is that spell's mana value", "~ gains trample until end of turn. ~ gets +X/+X until end of turn, where X is that spell's mana value"],
	["that's tapped and attacking that player", "(?i)(whenever you attack a player, create a [^.]+ token that's tapped and attacking) that player", "$1"],
	["each opponent also discards a card", "(?i)(if you control a liliana planeswalker, each opponent) also discards", "$1 discards"],
	["each player on your team may discard a card", "(?i)each player on your team may discard a card, then each player who discarded a card this way draws a card", "you may discard a card. If you do, draw a card"],
	["for each 1 life you gained", "(?i)put a \\+1/\\+1 counter on target creature for each 1 life you gained", "put X +1/+1 counters on target creature, where X is the amount of life you gained"],
	["that spell's controller mills X cards, where X is the spell's mana value", "(?i)mills X cards, where X is the spell's mana value", "mills X cards, where X is that spell's mana value"],
	["then counter the chosen spell unless its controller pays", "(?i)surveil 2, then counter the chosen spell unless its controller", "Surveil 2. Counter that spell unless its controller"],
	["that's tapped and attacking for each creature card in your graveyard", "(?i)create a (\\d+/\\d+ \\w+ \\w+ creature token) that's tapped and attacking for each creature card in your graveyard", "create X $1s that are tapped and attacking, where X is the number of creature cards in your graveyard"],
	["damage to that artifact's controller equal to the artifact's mana value", "(?i)to that artifact's controller equal to the artifact's mana value", "to that permanent's controller equal to that permanent's mana value"],
	["damage equal to that Wall's mana value to the Wall's controller", "(?i)deals damage equal to that wall's mana value to the wall's controller", "deals damage to that permanent's controller equal to that permanent's mana value"],
	["nonblack, nonland permanent", "(?i)nonblack, nonland permanent", "nonblack nonland permanent"],
	["At this turn's next end of combat, ", "At this turn's next end of combat, ", "At end of combat, "],
	["escapes with two +1/+1 counters on it. When it enters this way, ", "(?i)~ escapes with (\\w+) \\+1/\\+1 counters on it\\. when it enters this way, ", "~ escapes with $1 +1/+1 counters on it.\nWhen ~ enters, if it escaped, "],
	["unless a player has ~ deal 4 damage to them", "(?i)(~ gets \\+2/\\+2 until end of turn) unless a player has ~ deal 4 damage to them", "Any player may have ~ deal 4 damage to them. If no one does, $1"],
	["with that spell's mana value", "(?i)(gain control of target creature|discards all cards) with that spell's mana value", "$1 with mana value equal to that spell's mana value"],
	["you lose 1 life unless you sacrifice ~", "(?i)you lose 1 life unless you sacrifice ~", "you may sacrifice ~. If you don't, you lose 1 life"],
	["At the beginning of each end step, if it's an opponent's turn, ", "(?i)at the beginning of each end step, if it's an opponent's turn, ", "At the beginning of each opponent's end step, "],
	["it's a 0/0 creature in addition to its other types and it has annihilator 2", "(?i)(as long as ~ has eight or more \\+1/\\+1 counters on it, )(it's a 0/0 creature in addition to its other types) and (it has annihilator 2)\\.", "$1$2.\n$1$3."],
	["the other creature gains first strike", "(?i)(blocks or becomes blocked by a creature, )the other creature gains", "$1that creature gains"],
	["and destroy that artifact if it's on the battlefield", "(?i)(counter target activated ability from an artifact source) and destroy that artifact if it's on the battlefield\\.", "$1. If a permanent's ability is countered this way, destroy that permanent."],
	["Choose target creature card in a graveyard. Exile it with a brain counter", "(?i)choose target creature card in a graveyard\\. exile it with a (\\w+) counter on it", "Exile target creature card from a graveyard with a $1 counter on it"],
	["You may look at and play that card this turn", "(?i)you may look at and play that card this turn", "You may look at that card for as long as it remains exiled. You may play that card this turn"],
	["instead only you draw a card", "(?i)each player draws a card\\. if you have the city's blessing, instead only you draw a card", "if you have the city's blessing, draw a card. Otherwise, each player draws a card"],
	["loses banding and all \"bands with other\" abilities", "(?i)loses banding and all \"bands with other\" abilities until end of turn", "loses banding until end of turn and doesn't band with others this turn"],
	["Target creature loses all \"bands with other\" abilities until end of turn", "Target creature loses all \"bands with other\" abilities until end of turn", "Target creature doesn't band with others this turn"],
	["remove all of them and transform it", "(?i)then if there are (\\w+) or more (\\w+) counters on it, remove all of them and transform it", "If there are $1 or more $2 counters on it, remove all $2 counters from it and transform it"],
	["base power and toughness become 6/6 and they gain trample", "(?i)until end of turn, ~'s base power and toughness become (\\d+/\\d+) and they gain (\\w+)", "~ has base power and toughness $1 until end of turn. It gains $2 until end of turn"],
	["then create a 0/0 black Phyrexian Germ creature token and attach that Equipment to it", "(?i)gain control of target Equipment, then create (a 0/0 black Phyrexian Germ creature token) and attach that Equipment to it", "Gain control of target Equipment. Create $1. Attach that Equipment to it"],
	["You destroy four lands you control, then target opponent", "(?i)you destroy (\\w+) lands you control, then target opponent destroys \\w+ lands they control\\. then ~", "Destroy $1 lands you control. Target opponent destroys $1 lands they control. ~"],
	["The same is true for artifacts and enchantments", "(?i)(each opponent who controls more )creatures( than you can't cast )creature( spells\\.) the same is true for artifacts and enchantments\\.", "$1creatures$2creature$3\n$1artifacts$2artifact$3\n$1enchantments$2enchantment$3"],
	["Choose up to two creatures. Destroy the rest", "(?i)choose up to two creatures\\. destroy the rest", "Choose up to two creatures, then destroy the rest"],
	["Then if ~ was cast from a graveyard, put two +1/+1 counters on that token", "(?i)then if ~ was cast from a graveyard, put (\\w+) \\+1/\\+1 counters on that token", "If ~ was cast from a graveyard, put $1 +1/+1 counters on that token"],
	["return an enchantment card from your graveyard to your hand or unlock a locked door", "(?i)(when ~ enters, )return (an enchantment card from your graveyard to your hand) or unlock (a locked door of a room you control)\\.", "$1choose one —\n• Return $2.\n• Unlock $3."],
	["destroy ~ unless you pay {3}{B}{B}{B}. If ~ is destroyed this way", "(?i)destroy ~ unless you pay (\\S+)\\. if ~ is destroyed this way, it deals", "you may pay $1. If you don't, destroy ~. If ~ is destroyed this way, it deals"],
	["destroy that land unless that player pays {1} or 1 life", "(?i)destroy that land unless that player pays \\{1\\} or 1 life", "that player may pay {1} or 1 life. If they don't, destroy enchanted land"],
	["If the player does, they gain control of ~", "(?i)(that player may pay \\{R\\}\\{R\\} or 2 life\\. )if the player does, they gain control of ~", "$1If they do, that player gains control of ~"],
	["draw a card unless target opponent sacrifices a creature of their choice or pays 3 life", "(?i)draw a card unless target opponent sacrifices a creature of their choice or pays (\\d+) life", "target opponent may sacrifice a creature or pay $1 life. If they don't, draw a card"],
	["Target creature gets -4/-0 until end of turn. If you control a Fish, Octopus", "(?i)if you control a Fish, Octopus, Otter, Seal, Serpent, or Whale, ", "If you control a Fish or Octopus or Otter or Seal or Serpent or Whale, "],
	["each with power greater than its base power deals combat damage", "(?i)one or more creatures you control each with power greater than its base power deals combat damage", "one or more creatures you control with power greater than its base power deal combat damage"],
	["that player's life total becomes 1. ~ assigns no combat damage", "(?i)attacks a player and isn't blocked, that player's life total becomes (\\d+)\\. ~ assigns", "attacks and isn't blocked, defending player's life total becomes $1. ~ assigns"],
	["casts a spell other than the first spell they cast each turn or copies a spell", "(?i)whenever enchanted player (casts a spell other than the first spell they cast each turn) or (copies a spell), (.+)\\.", "Whenever enchanted player $1, $3.\nWhenever enchanted player $2, $3."],
	["remove enchanted creature from combat. Then draw a card for each tapped creature its controller controls", "(?i)then draw a card for each tapped creature its controller controls", "Draw a card for each tapped creature enchanted creature's controller controls"],
	["{X}, {T}: Copy the exiled card. You may cast the copy", "(?i)(\\{X\\}, \\{T\\}: )copy the exiled card\\. you may cast the copy without paying its mana cost\\.", "$1You may copy the exiled card. If you do, you may cast the copy without paying its mana cost."],
	["When that creature dies this turn, ~ deals 3 damage to the creature's controller", "(?i)(when that creature dies this turn, ~ deals 3 damage to )the creature's controller", "$1that creature's controller"],
	["those creatures gain indestructible until end of turn", "(?i)(draw a card for each creature you control with a \\+1/\\+1 counter on it\\. )those creatures gain indestructible until end of turn\\.", "$1Creatures you control with a +1/+1 counter on them gain indestructible until end of turn."],
	["Put a +1/+1 counter on each of up to two Soldiers you control", "(?i)put a \\+1/\\+1 counter on each of up to two soldiers you control", "Choose up to two Soldiers you control. Put a +1/+1 counter on each of them"],
	["If that player doesn't, you may draw a card", "(?i)target opponent may exile a card from their graveyard\\. if that player doesn't, you may draw a card", "target opponent may exile a card from their graveyard. If they don't, draw a card"],
]


static func _m(pattern: String, text: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(text)


static func _add(r: OracleIr, kind: String, params: Dictionary) -> bool:
	r._effects.append({"kind": kind, "params": params})
	return true


static func _things(r: OracleIr, words: String) -> Dictionary:
	var q := OracleIr.LateWords._things(r, words)
	return q if OracleIr.words_known(q) else {}


# --- Sentences -----------------------------------------------------------------------------------------

static func sentence(r: OracleIr, s: String) -> bool:
	return _hands(r, s) or _counters(r, s) or _this_way(r, s) or _wide(r, s) or _aimed(r, s) or _instead(r, s) or _fights(r, s) or _seats(r, s) or _such(r, s) \
		or _lasting(r, s) or NookWords.sentence(r, s)


## "Target non-Wall creature an opponent controls gains forestwalk until your next upkeep.": until that upkeep begins
static func _lasting(r: OracleIr, s: String) -> bool:
	var m := _m("^(.+) until your next upkeep$", s)
	if m == null:
		return false
	var e0 := r._effects.size()
	if not r._clause(m.get_string(1) + " until end of turn") or r._effects.size() == e0:
		return false
	for i in range(e0, r._effects.size()):
		if str((r._effects[i]["params"] as Dictionary).get("duration", "")) != "END_OF_TURN":
			return false
		r._effects[i]["params"]["duration"] = {"until": "NEXT_UPKEEP"}
	return true


## Who blocked whom: "destroy all creatures that blocked or were blocked by it this turn", "creatures that were blocked by that creature this
## combat gain trample until end of turn".
static func _fights(r: OracleIr, s: String) -> bool:
	var m := _m("^(.*?)\\b(all )?creatures that (blocked or were blocked by|were blocked by|blocked) (it|that creature|~) this (turn|combat)( gain [a-z ]+ until end of turn)?$", s)
	if m == null:
		return false
	var how := {"as": {"blocked": "BLOCKING", "were blocked by": "BLOCKED"}.get(m.get_string(3).to_lower(), "")}
	if how["as"] == "":
		how.erase("as")
	if m.get_string(5).to_lower() == "combat":
		how["now"] = true
	var it := {"self": true} if m.get_string(4) == "~" else r._it_ref()
	if it.has("target"):
		how["target"] = it["target"]
	elif it.has("self"):
		how["self"] = true
	else:
		return false
	var those := {"type": "creature", "fought": how}
	match m.get_string(1).strip_edges().to_lower():
		"destroy":
			return m.get_string(6) == "" and _add(r, "DESTROY_ALL", {"query": those})
		"tap":
			return m.get_string(6) == "" and _add(r, "DO_SOME", {"act": "TAP", "query": those, "any": true, "must": true, "who": "CONTROLLER"})
		"":
			var kws := r._keywords(m.get_string(6).trim_prefix(" gain ").trim_suffix(" until end of turn"))
			return not kws.is_empty() and _add(r, "PUMP", {"each": those, "keywords": Array(kws), "duration": "END_OF_TURN"})
	return false


## What one player does or gets.
static func _seats(r: OracleIr, s: String) -> bool:
	## "Destroy four lands you control." / "Target opponent destroys four lands they control."
	var m := _m("^(?:(destroy)|target opponent destroys) (two|three|four|five|six) ([a-z ]+?) (you|they) control$", s)
	if m != null and (m.get_string(1) != "") == (m.get_string(4).to_lower() == "you"):
		var q := _things(r, m.get_string(3))
		var who := "CONTROLLER"
		if m.get_string(1) == "" and not q.is_empty():
			who = "TARGET_%d" % r._add_target("PLAYER", {"opponent": true})
		return not q.is_empty() and _add(r, "DO_SOME", {"act": "DESTROY", "query": q.merged({"controller": "SOURCE_CONTROLLER"}, true), "n": OracleIr._num(m.get_string(2)), "must": true, "who": who})
	## "Defending player's life total becomes 1."
	m = _m("^defending player's life total becomes (\\d+)$", s)
	if m != null:
		return _add(r, "SET_LIFE", {"n": int(m.get_string(1)), "who": "DEFENDER"})
	## "~ deals damage to target player equal to the number of cards in that player's hand[ and you gain that much life]."
	m = _m("^~ deals damage to target (player|opponent) equal to (the number of .+? in that player's (?:hand|graveyard)|the number of cards that player owns in exile)( and you gain that much life)?$", s)
	if m != null:
		var at := r._add_target("PLAYER", {"opponent": true} if m.get_string(1).to_lower() == "opponent" else {})
		var n: Variant = amount(r, m.get_string(2)) if at >= 0 else null
		if n == null:
			return false
		if m.get_string(3) != "" and n is Dictionary:
			n["memo"] = "x_hem"
		return _add(r, "DEAL_DAMAGE", {"n": n, "target": at}) and (m.get_string(3) == "" or _add(r, "GAIN_LIFE", {"n": (n as Dictionary).duplicate(true)}))
	## "Each of its controller's opponents draws a card and gains 2 life."
	m = _m("^each of its controller's opponents (.+)$", s)
	if m != null and r._other_it:
		var e0 := r._effects.size()
		if not r._clause("each opponent " + m.get_string(1)):
			return false
		for i in range(e0, r._effects.size()):
			var p: Dictionary = r._effects[i]["params"]
			if str(p.get("who", "")) != "EACH_OPPONENT":
				return false
			p["who"] = "TRIGGER_FOES"
		return true
	## "Its owner creates a tapped 1/1 white Soldier creature token for each quest counter on it."
	m = _m("^its owner creates (.+)$", s)
	if m != null and r._self_it:
		var e1 := r._effects.size()
		if not r._clause("create " + m.get_string(1)) or r._effects.size() != e1 + 1 or str(r._effects[e1]["kind"]) != "CREATE_TOKEN":
			return false
		var made: Dictionary = r._effects.pop_back()
		made["params"]["as_seat"] = true
		return _add(r, "AS_PLAYERS", {"who": "SOURCE_OWNER", "link": "seat_%d" % (r._effects.size() + 1), "do": [made]})
	## "You may have its controller create a 1/1 white Warrior creature token ..."
	m = _m("^you may have (its controller) create (.+)$", s)
	if m != null:
		var e2 := r._effects.size()
		return r._clause("%s creates %s" % [m.get_string(1), m.get_string(2)]) and r._effects.size() == e2 + 1 and OracleIr.ExtraWords._may(r, "Have its controller create it?")
	## "~ deals 5 damage to each opponent who discarded their hand this way."
	m = _m("^~ deals (\\d+) damage to each opponent who discarded their hand this way$", s)
	if m != null:
		var last: Dictionary = r._effects[-1] if not r._effects.is_empty() else {}
		if str(last.get("kind", "")) != "AS_PLAYERS" or not bool((last["params"] as Dictionary).get("may", false)) or not str((last["params"] as Dictionary)["do"]).contains("DISCARD") or (last["params"] as Dictionary).has("then"):
			return false
		last["params"]["then"] = [{"kind": "DEAL_DAMAGE", "params": {"n": int(m.get_string(1)), "who": "CONTROLLER", "as_seat": true}}]
		last["params"]["then_opp"] = true
		return true
	## "Return any number of cards with different mana values from your graveyard to your hand."
	m = _m("^return any number of cards with different mana values from your graveyard to your hand$", s)
	if m != null:
		return _add(r, "DO_SOME", {"act": "HAND", "zone": "GRAVEYARD", "query": {}, "any": true, "unlike": "mv", "who": "CONTROLLER", "mine": true})
	## "Put up to two creature cards from graveyards onto the battlefield under your control."
	m = _m("^put up to (two|three) (creature|artifact|enchantment|planeswalker) cards from graveyards onto the battlefield under your control$", s)
	if m != null:
		for _i in OracleIr._num(m.get_string(1)):
			_add(r, "TAKE_CARDS", {"pool": "ANY", "filter": {"type": m.get_string(2).to_lower()}, "n": 1, "may": true, "to": "BATTLEFIELD"})
		return true
	return false


## Things picked, named or chosen.
static func _such(r: OracleIr, s: String) -> bool:
	## "Until your next turn, spells with the chosen name can't be cast and lands with the chosen name can't be played."
	if _m("^until your next turn, spells with the chosen name can't be cast and lands with the chosen name can't be played$", s) != null and r._named_now():
		return _add(r, "BAN", {"until": "NEXT_TURN", "who": "EACH_PLAYER", "ban": {"cast": {"filter": {"same_name_as": "NAMED"}}}}) \
			and _add(r, "BAN", {"until": "NEXT_TURN", "who": "EACH_PLAYER", "ban": {"land": {"filter": {"same_name_as": "NAMED"}}}})
	## "Your opponents can't cast spells with the same mana value as that spell until your next turn."
	if _m("^your opponents can't cast spells with the same mana value as that spell until your next turn$", s) != null:
		var mv: Variant = r._amount_phrase("that spell's mana value")
		return mv != null and _add(r, "BAN", {"until": "NEXT_TURN", "who": "EACH_OPPONENT", "ban": {"cast": {"filter": {"limits": {"mv": mv}}}}})
	## "Until your next turn, target player who was dealt combat damage by ~ this turn can't cast noncreature spells."
	var m := _m("^until your next turn, target player who was dealt combat damage by ~ this turn can't cast (noncreature|creature) spells$", s)
	if m != null:
		var at := r._add_target("PLAYER", {"hit_by_self": true})
		return at >= 0 and _add(r, "BAN", {"until": "NEXT_TURN", "target": at, "ban": {"cast": {"filter": {"not_type": "creature"} if m.get_string(1).to_lower() == "noncreature" else {"type": "creature"}}}})
	## "Birds, Frogs, Otters, and Rats you control get +1/+1 until end of turn."
	m = _m("^([A-Z][a-z]+(?:, [A-Z][a-z]+)+,? and [A-Z][a-z]+) you control (get|gain) (.+) until end of turn$", s)
	if m != null:
		var kinds: Array = []
		for w in m.get_string(1).replace(", and ", ", ").replace(" and ", ", ").split(", "):
			var kind := SubtypeDb.canonical(OracleIr.MoreWords.singular(str(w)))
			if kind == "":
				return false
			kinds.append(kind)
		var e0 := r._effects.size()
		if not r._clause("creatures you control %s %s until end of turn" % [m.get_string(2), m.get_string(3)]) or r._effects.size() != e0 + 1 or not (r._effects[e0]["params"] as Dictionary).get("each") is Dictionary:
			return false
		var each: Dictionary = r._effects[e0]["params"]["each"]
		each["subtype_any"] = kinds
		return true
	## "Untap them." after a group got something
	if _m("^untap them$", s) != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "PUMP" and (r._effects[-1]["params"] as Dictionary).get("each") is Dictionary:
		return _add(r, "DO_SOME", {"act": "UNTAP", "query": (r._effects[-1]["params"]["each"] as Dictionary).duplicate(true), "any": true, "must": true, "who": "CONTROLLER"})
	## "Choose up to two creatures. Destroy the rest."
	m = _m("^choose up to (two|three) (creature|artifact|permanent)s, then destroy the rest$", s)
	if m != null:
		return _add(r, "KEEP_ONE", {"query": {"type": m.get_string(2).to_lower()}, "random": false, "n": OracleIr._num(m.get_string(1))})
	## "Attach that Equipment to it.": the token just made
	if _m("^attach that equipment to it$", s) != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "CREATE_TOKEN" and r._targets.size() == 1:
		return _add(r, "ATTACH", {"what": {"target": 0}, "to": {"created": true}})
	## "Put four time counters on the exiled card. If it doesn't have suspend, it gains suspend.": the card its cost exiled
	m = _m("^put (\\w+) time counters on the exiled card$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0 and not r._is_spell:
		return _add(r, "SUSPEND_CARD", {"cards": "PAID", "n": OracleIr._num(m.get_string(1))})
	if _m("^if it doesn't have suspend, it gains suspend$", s) != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "SUSPEND_CARD":
		return true
	## "Return up to that many target permanents that player controls to their owner's hand."
	m = _m("^return up to that many target (permanents|creatures|artifacts) that player controls to their owners?'s? hands?$", s)
	if m != null and r._amount_event:
		var on := r._target("target %s that player controls" % OracleIr.MoreWords.singular(m.get_string(1)))
		if on < 0:
			return false
		(r._targets[on] as Dictionary).merge({"optional": true, "times": {"expr": "EVENT_AMOUNT"}})
		return _add(r, "MOVE_ZONE", {"target": on, "to": "HAND", "each_target": on})
	## "When you do, up to that many target creatures each get -2/-2 until end of turn.": as many as were discarded
	m = _m("^up to that many target creatures each get (\\S+/\\S+) until end of turn$", s)
	if m != null:
		var hit := r._target("target creature")
		var pt := _m("^([+-]\\d+)/([+-]\\d+)$", m.get_string(1))
		if hit < 0 or pt == null:
			return false
		(r._targets[hit] as Dictionary).merge({"optional": true, "times": {"expr": "DISCARDED_COUNT"}})
		return _add(r, "PUMP", {"target": hit, "power": int(pt.get_string(1)), "toughness": int(pt.get_string(2)), "keywords": [], "duration": "END_OF_TURN", "each_target": hit})
	return false


static func _hands(r: OracleIr, s: String) -> bool:
	## "Put the cards in your hand on the bottom of your library in any order, then draw that many cards."
	if _m("^put (?:all )?(?:the )?cards (?:in|from) your hand on the bottom of your library in any order, then draw that many cards$", s) != null:
		return _add(r, "HAND_TO_LIBRARY", {"n": "ALL", "where": "bottom"}) and _add(r, "DRAW", {"n": {"expr": "PICKED_NUMBER"}})
	## "Up to one target player puts all the cards from their graveyard on the bottom of their library in a random order."
	var m := _m("^(up to one )?target (player|opponent) puts (?:all the cards from )?their graveyard on the bottom of their library in a random order$", s)
	if m != null:
		var at := r._add_target("PLAYER", {"opponent": true} if m.get_string(2).to_lower() == "opponent" else {})
		if at < 0:
			return false
		if m.get_string(1) != "":
			(r._targets[at] as Dictionary)["optional"] = true
		return _add(r, "YARD_BOTTOM", {"who": "TARGET_%d" % at})
	## "Target player draws X cards plus an additional card for each time they've cast a commander from the command zone this game."
	m = _m("^target player draws X cards plus an additional card for each time they've cast a commander from the command zone this game$", s)
	if m != null:
		var who := r._add_target("PLAYER", {})
		return who >= 0 and _add(r, "DRAW", {"n": {"expr": "SUM", "of": [r._amt("x"), {"expr": "OF_SEAT", "who": "TARGET_%d" % who, "n": {"expr": "COMMANDER_CASTS"}}]}, "who": "TARGET_%d" % who})
	## "Target opponent may exile a card from their graveyard. If they don't, ..."
	m = _m("^target opponent may exile a card from their graveyard$", s)
	if m != null:
		var foe := r._add_target("PLAYER", {"opponent": true})
		return foe >= 0 and _add(r, "AS_PLAYERS", {"who": "TARGET_%d" % foe, "link": "seat_%d" % (r._effects.size() + 1), "may": true, "check": true, "prompt": "Exile a card from your graveyard?", "bot": true,
			"do": [{"kind": "TAKE_CARDS", "params": {"pool": "YOURS", "filter": {}, "n": 1, "to": "EXILE", "as_seat": true}}]})
	return false


static func _counters(r: OracleIr, s: String) -> bool:
	## "For each kind of counter on target permanent, put another counter of that kind on it or remove one from it."
	var m := _m("^for each kind of counter on (target .+?), put another counter of that kind on it or remove one from it$", s)
	if m != null:
		var on := r._target(m.get_string(1))
		return on >= 0 and _add(r, "KIND_BY_KIND", {"target": on})
	## "Choose a counter on target enchantment you control. Put another counter of that kind on it."
	m = _m("^choose a counter on (target .+)$", s)
	if m != null:
		var held := r._target(m.get_string(1))
		return held >= 0 and _add(r, "ONE_MORE", {"target": held})
	if _m("^put another counter of that kind on it$", s) != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "ONE_MORE":
		return true
	## "Return target permanent card from your graveyard to the battlefield with a hexproof counter and an indestructible counter on it."
	m = _m("^(return .+? to the battlefield) with an? ([a-z]+) counter and an? ([a-z]+) counter on it$", s)
	if m != null:
		if not r._clause("%s with a %s counter on it" % [m.get_string(1), m.get_string(2)]):
			return false
		var last: Dictionary = (r._effects[-1] as Dictionary).duplicate(true)
		if str(last["kind"]) != "PUT_COUNTER" or not bool((last["params"] as Dictionary).get("moved", false)):
			return false
		(last["params"] as Dictionary)["name"] = m.get_string(3).to_lower()
		r._effects.append(last)
		return true
	return false


static func _this_way(r: OracleIr, s: String) -> bool:
	## "Each player loses life equal to the number of creatures they controlled that were destroyed this way."
	var m := _m("^each player loses life equal to the number of (.+?) they controlled that were (destroyed|exiled) this way$", s)
	if m != null:
		var n: Variant = OracleIr.MoreWords.this_way(r, "%s %s this way" % [m.get_string(1), m.get_string(2)])
		if not n is Dictionary or str((n as Dictionary).get("expr", "")) != "TALLY":
			return false
		(n as Dictionary)["mine"] = true
		return _add(r, "AS_PLAYERS", {"who": "EACH_PLAYER", "link": "seat_%d" % (r._effects.size() + 1), "do": [{"kind": "LOSE_LIFE", "params": {"n": n, "who": "CONTROLLER", "as_seat": true}}]})
	## "The controller of each of those artifacts gains life equal to its mana value."
	m = _m("^the controller of each of those (artifact|creature|enchantment|land|permanent)s gains life equal to its (mana value|power|toughness)$", s)
	if m != null:
		var of: Variant = OracleIr.MoreWords.this_way(r, "%ss destroyed this way" % m.get_string(1).to_lower())
		if not of is Dictionary or str((of as Dictionary).get("expr", "")) != "TALLY":
			return false
		(of as Dictionary)["mine"] = true
		(of as Dictionary)["stat"] = m.get_string(2).to_lower()
		return _add(r, "AS_PLAYERS", {"who": "EACH_PLAYER", "link": "seat_%d" % (r._effects.size() + 1), "do": [{"kind": "GAIN_LIFE", "params": {"n": of, "who": "CONTROLLER", "as_seat": true}}]})
	## "If fewer than two cards were discarded this way, you draw cards equal to the difference."
	m = _m("^if fewer than (\\w+) cards were discarded this way, you draw cards equal to the difference$", s)
	if m != null:
		var gone: Variant = OracleIr.MoreWords.this_way(r, "cards discarded this way")
		return gone is Dictionary and OracleIr._num(m.get_string(1)) > 0 and _add(r, "DRAW", {"n": {"expr": "MINUS", "of": [OracleIr._num(m.get_string(1)), gone]}})
	## "For each opponent who didn't discard two nonland cards this way, you draw a card."
	m = _m("^for each opponent who didn't discard (\\w+) (nonland )?cards this way, you draw a card$", s)
	if m != null:
		var such: Variant = OracleIr.MoreWords.this_way(r, "%scards discarded this way" % m.get_string(2).to_lower())
		return such is Dictionary and OracleIr._num(m.get_string(1)) > 0 and _add(r, "DRAW", {"n": 1, "if_cond": {"done": such, "max": OracleIr._num(m.get_string(1)) - 1}})
	## "Put up to one land card discarded this way onto the battlefield tapped under your control."
	m = _m("^put up to one ([a-z ]+?)cards? (discarded|milled) this way onto the battlefield( tapped)? under your control$", s)
	if m != null:
		var held: Variant = OracleIr.MoreWords.this_way(r, "cards %s this way" % m.get_string(2).to_lower())
		var q: Variant = r._card_filter(m.get_string(1).strip_edges())
		return held is Dictionary and str((held as Dictionary).get("expr", "")) == "TALLY" and q is Dictionary and OracleIr.words_known(q) \
			and _add(r, "PICK_TALLY", {"tally_of": str((held as Dictionary)["key"]), "query": q, "tapped": m.get_string(3) != ""})
	return false


static func _wide(r: OracleIr, s: String) -> bool:
	## "Return all permanents to their owners' hands except for Giants, Wizards, and lands."
	var m := _m("^(return all [a-z ]+? to their owners' hands|destroy all [a-z ]+?) except for (.+)$", s)
	if m != null:
		var none: Array = []
		for w in m.get_string(2).replace(", and ", ", ").replace(" and ", ", ").split(", "):
			var one := _things(r, OracleIr.MoreWords.singular(str(w)))
			if one.is_empty():
				return false
			none.append(one)
		var e0 := r._effects.size()
		if not r._clause(m.get_string(1)) or r._effects.size() != e0 + 1 or not (r._effects[e0]["params"] as Dictionary).get("query") is Dictionary:
			return false
		var had: Dictionary = r._effects[e0]["params"]["query"]
		had["none"] = (had.get("none", []) as Array) + none
		return true
	## "Prevent all combat damage that would be dealt this turn by creatures other than Werewolves and Wolves."
	m = _m("^(prevent all combat damage that would be dealt this turn by creatures) other than ([a-z]+) and ([a-z]+)$", s)
	if m != null:
		var kinds: Array = []
		for i in [2, 3]:
			var kind := SubtypeDb.canonical(OracleIr.MoreWords.singular(m.get_string(i)))
			if kind == "":
				return false
			kinds.append({"subtype": kind})
		return _add(r, "SHIELD", {"combat": true, "from": {"q": {"type": "creature", "none": kinds}}, "to": {"player": "ANY", "object": {}}})
	## "Each Dragon you control deals 1 damage to that creature."
	m = _m("^each (.+?) you control deals (\\d+) damage to that creature$", s)
	if m != null:
		var by := _things(r, m.get_string(1) + " you control")
		var it := r._it_ref()
		if by.is_empty() or it.is_empty():
			return false
		return _add(r, "EACH_HITS", {"query": by, "n": int(m.get_string(2))}.merged(it))
	## "~ deals 5 damage to each creature and each non-Bolas planeswalker."
	m = _m("^~ deals (\\d+) damage to each creature and each non-([a-z]+) planeswalker$", s)
	if m != null:
		var but := SubtypeDb.canonical(m.get_string(2))
		return _add(r, "DEAL_DAMAGE_EACH", {"n": int(m.get_string(1)), "query": {"any": [{"type": "creature"}, {"type": "planeswalker", "not_subtype": but if but != "" else m.get_string(2)}]}})
	## "Put all commanders from the command zone onto the battlefield under your control."
	if _m("^put all commanders from the command zone onto the battlefield under your control$", s) != null:
		return _add(r, "ALL_COMMANDERS", {})
	## "Each token that would be created under an opponent's control this turn is created under your control instead."
	if _m("^each token that would be created under an opponent's control this turn is created under your control instead$", s) != null:
		return _add(r, "TOKEN_THIEF", {})
	## "The player with the most life gains control of ~."
	if _m("^the player with the most life gains control of ~$", s) != null:
		return _add(r, "GIVE_CONTROL", {"who": "MOST_LIFE", "duration": ""})
	## "It deals damage ... Destroy all other permanents with that name."
	if _m("^destroy all other permanents with that name$", s) != null and not r._self_it:
		return _add(r, "DESTROY_ALL", {"query": {"permanent": true, "same_name_as": "EVENT", "not_event": true}})
	return false


static func _aimed(r: OracleIr, s: String) -> bool:
	## "Destroy target Forest, green enchantment, or green planeswalker."
	var m := _m("^(destroy|exile) target ([a-z ]+), ([a-z ]+), or ([a-z ]+)$", s)
	if m != null:
		var any: Array = []
		for i in [2, 3, 4]:
			var one := _things(r, m.get_string(i))
			if one.is_empty():
				return false
			any.append(one)
		var at := r._add_target("PERMANENT", {"any": any})
		return at >= 0 and _add(r, "DESTROY" if m.get_string(1).to_lower() == "destroy" else "MOVE_ZONE", {"target": at} if m.get_string(1).to_lower() == "destroy" else {"target": at, "to": "EXILE"})
	## "Choose target spell or permanent that's red or green. Its owner puts it on their choice of the top or bottom of their library."
	m = _m("^choose target spell or permanent that's ([a-z]+) or ([a-z]+)$", s)
	if m != null:
		var hues: Array = []
		for i in [1, 2]:
			var hue := str({"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}.get(m.get_string(i).to_lower(), ""))
			if hue == "":
				return false
			hues.append({"color": hue})
		var slot := r._add_target("SPELL_OR_PERMANENT", {"any": hues})
		if slot < 0:
			return false
		(r._targets[slot] as Dictionary)["spells"] = {"any": hues.duplicate(true)}
		return true
	if _m("^its owner puts it on their choice of the top or bottom of their library$", s) != null and r._targets.size() == 1 and str((r._targets[0] as Dictionary)["kind"]) in ["SPELL_OR_PERMANENT", "PERMANENT"]:
		return _add(r, "OWNER_TUCKS", {"target": 0})
	## "Return target nonland permanent and each other nonland permanent with the same mana value as that permanent to their owners' hands."
	m = _m("^return (target ([a-z ]*permanent)) and each other \\2 with the same mana value as that permanent to their owners' hands$", s)
	if m != null:
		var one_t := r._target(m.get_string(1))
		var rest := _things(r, m.get_string(2))
		return one_t >= 0 and not rest.is_empty() and _add(r, "MOVE_ALL", {"query": rest.merged({"limits": {"mv": {"expr": "TARGET_MV", "target": one_t}}}), "to": "HAND"})
	## "Target creature an opponent controls gets -2/-2 until end of turn if that opponent controls no other creatures."
	m = _m("^(target creature an opponent controls gets \\S+ until end of turn) if that opponent controls no other creatures$", s)
	if m != null:
		var e0 := r._effects.size()
		if not r._clause(m.get_string(1)) or r._effects.size() != e0 + 1:
			return false
		OracleIr.LateWords._when(r._effects[e0], {"as_player": {"who": "CONTROLLER_OF_TARGET_%d" % int(r._effects[e0]["params"]["target"]), "cond": {"controls": {"type": "creature", "controller": "SOURCE_CONTROLLER"}, "max": 1}}})
		return true
	## "That creature blocks ~ this turn if able.": the one that was just chosen
	if _m("^that creature blocks ~ this turn if able$", s) != null and not r._targets.is_empty() and str((r._targets[-1] as Dictionary)["kind"]) == "PERMANENT":
		return _add(r, "MUST_BLOCK", {"target": r._targets.size() - 1, "source_only": true})
	return false


static func _instead(r: OracleIr, s: String) -> bool:
	## "Destroy target creature if it has mana value 2 or less. Destroy that creature if it has mana value 4 or less instead if <condition>."
	var m := _m("^(?:destroy|counter) that (?:creature|spell) if (?:it has|its) mana value (?:is )?(\\d+) or less instead if (.+)$", s)
	var kick := _m("^if (.+?), counter that spell if its mana value is (\\d+) or less instead$", s) if m == null else null
	if m != null or kick != null:
		if r._effects.is_empty():
			return false
		var said := (m if m != null else kick).get_string(2 if m != null else 1)
		var cond: Dictionary = {"was_kicked": true} if said == "~ was kicked" else r._condition(said)
		var was: Dictionary = r._effects[-1]
		var only: Variant = (was["params"] as Dictionary).get("if_target_matches")
		if cond.is_empty() or not OracleIr.words_known(cond) or not only is Dictionary or not ((only as Dictionary).get("query", {}) as Dictionary).has("mv_max") or (was["params"] as Dictionary).has("if_cond"):
			return false
		var more: Dictionary = was.duplicate(true)
		more["params"]["if_target_matches"]["query"]["mv_max"] = int((m if m != null else kick).get_string(1 if m != null else 2))
		more["params"]["if_cond"] = cond
		(was["params"] as Dictionary)["if_cond"] = {"not": cond}
		r._effects.append(more)
		return true
	## "~ deals 4 damage to each of those permanents and/or players instead if there are seven or more cards in your graveyard."
	m = _m("^~ deals (\\d+) damage to each of those permanents and/or players instead if (.+)$", s)
	if m != null:
		var when := r._condition(m.get_string(2))
		if when.is_empty() or not OracleIr.words_known(when) or r._effects.is_empty() or str(r._effects[-1]["kind"]) != "DEAL_DAMAGE" or (r._effects[-1]["params"] as Dictionary).has("if_cond"):
			return false
		var harder: Dictionary = (r._effects[-1] as Dictionary).duplicate(true)
		harder["params"]["n"] = int(m.get_string(1))
		harder["params"]["if_cond"] = when
		(r._effects[-1]["params"] as Dictionary)["if_cond"] = {"not": when}
		r._effects.append(harder)
		return true
	## "If ~ was kicked, whenever a creature you control dies this turn, draw a card."
	m = _m("^if (.+?), (whenever .+? this turn, .+)$", s)
	if m != null:
		var gate: Dictionary = {"was_kicked": true} if m.get_string(1) == "~ was kicked" else r._condition(m.get_string(1))
		if gate.is_empty() or not OracleIr.words_known(gate):
			return false
		var had := r._effects.size()
		var t0 := r._targets.size()
		var before: Array = r._effects.duplicate()
		if r._watch([m.get_string(2)], 0) != 1 or r._effects.size() != had + 1 or r._targets.size() != t0:
			r._effects.assign(before)
			r._targets.resize(t0)
			return false
		## (the watching begins before what else the spell does, when that may already kill something: it isn't always the last effect)
		for fx in r._effects:
			if not before.any(func(b: Dictionary) -> bool: return is_same(b, fx)):
				OracleIr.LateWords._when(fx, gate)
		return true
	return false


# --- Amounts, conditions ----------------------------------------------------------------------------------

static func amount(r: OracleIr, p: String) -> Variant:
	var low := p.to_lower()
	if low == "the number of planeswalker types among planeswalkers you control":
		return {"expr": "KINDS_AMONG", "among": {"type": "planeswalker", "controller": "SOURCE_CONTROLLER"}}
	if low == "the number of counters on it" and r._other_it and not r._self_it:
		return {"expr": "EVENT_COUNTERS", "name": "*"}
	if low == "the number of times that spell was kicked":
		return {"expr": "EVENT_KICKS"}
	if low == "the number of colors among permanents you control and spells you've cast this turn":
		return {"expr": "COLORS_AMONG", "among": {"controller": "SOURCE_CONTROLLER", "permanent": true}, "casts": true}
	var m := _m("^(\\d+) minus (.+)$", low)
	if m != null:
		var less: Variant = r._amount_phrase(m.get_string(2))
		return {"expr": "MINUS", "of": [int(m.get_string(1)), less]} if less != null else null
	## "the number of cards in that creature's controller's hand", "the number of land cards in that player's graveyard"
	m = _m("^the number of (?:([a-z ]+) )?cards in (that creature's controller's|its controller's|that land's controller's) (hand|graveyard)$", low)
	if m != null and r._last_slot(range(r._targets.size()), ["PERMANENT"]) >= 0:
		return _of_seat(r, "CONTROLLER_OF_TARGET_%d" % r._last_slot(range(r._targets.size()), ["PERMANENT"]), m.get_string(1), m.get_string(3))
	m = _m("^the number of (?:([a-z ]+) )?cards in that player's (hand|graveyard)$", low)
	if m != null:
		var slot := r._last_slot(range(r._targets.size()), ["PLAYER", "PERMANENT"])
		if slot >= 0:
			return _of_seat(r, ("TARGET_%d" if str((r._targets[slot] as Dictionary)["kind"]) == "PLAYER" else "CONTROLLER_OF_TARGET_%d") % slot, m.get_string(1), m.get_string(2))
	## "the number of cards that player owns in exile"
	if low == "the number of cards that player owns in exile" and r._last_slot(range(r._targets.size()), ["PLAYER"]) >= 0:
		var own: Variant = OracleIr.ExtraWords.count(r, "cards you own in exile")
		return {"expr": "OF_SEAT", "who": "TARGET_%d" % r._last_slot(range(r._targets.size()), ["PLAYER"]), "n": own} if own is Dictionary else null
	return NookWords.amount(r, p)


static func _of_seat(r: OracleIr, who: String, words: String, zone: String) -> Variant:
	var q: Variant = r._card_filter(words.strip_edges()) if words.strip_edges() != "" else {}
	if not q is Dictionary or not OracleIr.words_known(q):
		return null
	return {"expr": "OF_SEAT", "who": who, "n": {"query": (q as Dictionary).merged({"zone": zone.to_upper()})}}


static func condition(r: OracleIr, t: String) -> Dictionary:
	match t:
		"an opponent lost life last turn", "a player other than you lost life last turn":
			return {"opp_last_turn": "LOST_LIFE"}
		"an opponent was dealt noncombat damage last turn":
			return {"opp_last_turn": "NONCOMBAT"}
		"a player other than you lost life this turn":
			return r._condition("an opponent lost life this turn")
		"you haven't been dealt combat damage since your last turn", "you weren't dealt combat damage since your last turn", "you been dealt combat damage since your last turn":
			return {"unhurt_since": true} if not t.begins_with("you been") else {}
		"a player has more life than each other player":
			return {"life_leader": true}
		"~ has counters on it", "it has counters on it":
			return {"self_is": {"has_any_counter": true}}
		"{c} wasn't spent to cast it":
			return {"not": r._condition("{C} was spent to cast it")} if not r._condition("{C} was spent to cast it").is_empty() else {}
		"you were the monarch as the turn began":
			return {"was_monarch": true}
		"~ is destroyed this way", "~ was destroyed this way":
			return {"self_left": true}
		"they were cast using web-slinging", "~ was cast using web-slinging", "it was cast using web-slinging":
			return {"paid_mode": "web_slinging"}
		"equipped creature didn't deal combat damage to a creature this turn":
			return {"not": {"host_is": {"marked_turn": "struck_creature_turn"}}}

		"you control neither creature":
			if r._targets.size() == 2:
				return {"all": [_not_yours(0), _not_yours(1)]}
	var m := _m("^you had another ([a-z]+) enter the battlefield under your control last turn$", t)
	if m != null:
		var q := _things(r, m.get_string(1))
		return {} if q.is_empty() else {"entered_last": q}
	m = _m("^you(?:'ve)? cycled (\\w+) or more cards this turn$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"fact": {"who": "YOU", "what": "cycled", "min": OracleIr._num(m.get_string(1))}}
	## "you control four or fewer lands"
	m = _m("^you control (\\w+) or fewer (.+)$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		var few := _things(r, OracleIr.MoreWords.singular(m.get_string(2)) + " you control")
		return {} if few.is_empty() else {"controls": few, "min": 0, "max": OracleIr._num(m.get_string(1))}
	## "you control a permanent named Guan Yu, Sainted Warrior or a permanent named Zhang Fei, Fierce Warrior"
	m = _m("^you control a permanent named (.+?) or a permanent named (.+)$", t)
	if m != null:
		var called: Array = []
		for i in [1, 2]:
			called.append({"controls": {"name": m.get_string(i), "controller": "SOURCE_CONTROLLER"}, "min": 1})
		return {"any": called}
	## "you control a Fish or Octopus or Otter or Seal or Serpent or Whale"
	m = _m("^you control an? ([a-z]+(?: or [a-z]+){2,})$", t)
	if m != null:
		var any_kind: Array = []
		for w in m.get_string(1).split(" or "):
			if SubtypeDb.canonical(str(w)) == "":
				return {}
			any_kind.append(SubtypeDb.canonical(str(w)))
		return {"controls": {"subtype_any": any_kind, "controller": "SOURCE_CONTROLLER"}, "min": 1}
	## "you control a Fish, Octopus, Otter, Seal, Serpent, or Whale"
	m = _m("^you control an? ([a-z]+(?:, [a-z]+)+),? or ([a-z]+)$", t)
	if m != null:
		var kinds: Array = []
		for w in (m.get_string(1) + ", " + m.get_string(2)).split(", "):
			var kind := SubtypeDb.canonical(str(w))
			if kind == "":
				return {}
			kinds.append(kind)
		return {"controls": {"subtype_any": kinds, "controller": "SOURCE_CONTROLLER"}, "min": 1}
	## "you control a creature with a +1/+1 counter on it that attacked this turn"
	m = _m("^you control an? (.+?) with an? (\\S+) counter on it that attacked this turn$", t)
	if m != null:
		var had := _things(r, m.get_string(1) + " you control")
		return {} if had.is_empty() else {"controls": had.merged({"has_counter": m.get_string(2), "attacked_this_turn": true}), "min": 1}
	return NookWords.condition(r, t)


static func _not_yours(slot: int) -> Dictionary:
	return {"not": {"as_player": {"who": "CONTROLLER_OF_TARGET_%d" % slot, "is_you": true}}}


static func count(r: OracleIr, phrase: String) -> Variant:
	## "tapped creature enchanted creature's controller controls"
	var m := _m("^(.+?) enchanted creature's controller controls$", phrase)
	if m != null:
		var q := _things(r, OracleIr.MoreWords.singular(m.get_string(1)))
		return null if q.is_empty() else {"expr": "OF_SEAT", "who": "HOST_CONTROLLER", "n": {"query": q.merged({"controller": "SOURCE_CONTROLLER"}, true)}}
	if phrase.to_lower().contains("planeswalker types among") or phrase.to_lower().begins_with("times that spell was kicked") or phrase.to_lower().begins_with("colors among permanents you control and spells"):
		return amount(r, "the number of " + phrase)
	return NookWords.count(r, phrase)


# --- Headers and whole lines ---------------------------------------------------------------------------------

static func header(r: OracleIr, h: String) -> Dictionary:
	## "Whenever ~ deals 4 or more damage"
	var m := _m("^(~ deals) (\\d+) or more (damage(?: to .+)?)$", h)
	if m != null:
		var to := {"damage": {"player": "ANY", "object": {}}, "damage to a player": {"player": "ANY"}, "damage to an opponent": {"player": "OPPONENT"}, "damage to a creature": {"object": {"type": "creature"}}}
		if not to.has(m.get_string(3).to_lower()):
			return {}
		return {"on": "SOURCE_DAMAGE", "scope": "ANY", "from": {"self": true}, "to": to[m.get_string(3).to_lower()], "min": int(m.get_string(2))}
	return NookWords.header(r, h)


static func line(def: CardDefinition, t: String) -> Array:
	var low := t.to_lower()
	## "Lands on the battlefield and land cards in graveyards can't be the targets of spells or abilities your opponents control."
	if low == "lands on the battlefield and land cards in graveyards can't be the targets of spells or abilities your opponents control":
		return [OracleIr._st({"scope": "NONE", "foes_cant_target": {"type": "land"}})]
	## "Any player may cast creature spells with mana value 3 or less without paying their mana costs and as though they had flash."
	var free := _m("^any player may cast (.+? spells(?: with .+?)?) without paying their mana costs and as though they had flash$", t)
	if free != null:
		var mine := OracleIr._read_clean(def, "You may cast %s as though they had flash." % free.get_string(1))
		if mine.size() != 1 or not (mine[0].get("static", {}) as Dictionary).get("flash_for") is Dictionary:
			return []
		var such: Dictionary = mine[0]["static"]["flash_for"]
		return [OracleIr._st({"scope": "NONE", "zone_play": {"zone": "HAND", "free": true, "flash": true, "spells": [such]}, "zone_anyone": true})]
	## "Whenever a creature enters, that creature's controller may have it deal damage equal to its power to any target of their choice.", "...
	## may have target creature of their choice get -3/-3 until end of turn."
	var theirs := _m("^(whenever a creature enters), that creature's controller may have (it|target creature)(?: of their choice)? (deal|get) (.+?)(?: of their choice)?$", t)
	if theirs != null:
		var plain := OracleIr._read_clean(def, "%s, %s %ss %s." % [theirs.get_string(1), theirs.get_string(2), theirs.get_string(3), theirs.get_string(4)])
		if plain.size() != 1 or OracleIr.has_note(plain) or (plain[0]["targets"] as Array).size() != 1:
			return []
		(plain[0]["targets"][0] as Dictionary).merge({"picker": "TRIGGER_PLAYER", "optional": true})
		return plain
	## "During your next untap step, as you untap your permanents, return ~ to its owner's hand."
	var home := _m("^(.+?)\\. during your next untap step, as you untap your permanents, return ~ to its owner's hand$", t)
	if home != null:
		var tap := OracleIr._read_clean(def, home.get_string(1) + ".")
		if tap.size() != 1 or OracleIr.has_note(tap):
			return []
		(tap[0]["effects"] as Array).append({"kind": "MARK", "params": {"self": true, "mark": "home at untap"}})
		return tap
	## "If one or more charge counters would be put on an artifact you control, that many plus one charge counters are put on it instead."
	var m := _m("^if one or more (\\S+) counters would be put on (an?|another) (.+?), that many (plus one \\1 counters|\\1 counters minus one) are put on it instead$", t)
	if m != null:
		var on := _things(OracleIr.new(), m.get_string(3))
		if on.is_empty():
			return []
		if m.get_string(2).to_lower() == "another":
			on["other"] = true
		return [OracleIr._st({"scope": "NONE", "counter_repl": {"counter": m.get_string(1), "on": "query", "query": on, "yours": false, "plus": 1 if m.get_string(4).begins_with("plus") else -1}})]
	## "As ~ enters, it becomes your choice of a 3/3 creature, a 2/2 creature with flying, or a 1/6 creature with defender."
	m = _m("^as ~ enters( or is turned face up)?, it becomes your choice of (.+)$", t)
	if m != null:
		return _forms(def, m.get_string(2), m.get_string(1) != "")
	## "As ~ enters, you may return a nonland permanent you control to its owner's hand. If you do, ~ enters with a +1/+1 counter on it."
	m = _m("^as ~ enters, (you may .+?)\\. if you do, ~ enters with (an?|\\w+) (\\S+) counters? on it$", t)
	if m != null:
		var fed := OracleIr._read_clean(def, "When ~ enters, %s. If you do, put %s %s counter%s on ~." % [m.get_string(1), m.get_string(2), m.get_string(3), "" if m.get_string(2) in ["a", "an"] else "s"])
		if fed.size() != 1 or OracleIr.has_note(fed) or str(fed[0]["kind"]) != "TRIGGERED" or not (fed[0].get("targets", []) as Array).is_empty():
			return []
		fed[0]["trigger"] = {"on": "AS_ENTERS"}
		return fed
	## "As ~ enters, remove all counters from all permanents. ~ enters with a +1/+1 counter on it for each counter removed this way."
	if low == "as ~ enters, remove all counters from all permanents. ~ enters with a +1/+1 counter on it for each counter removed this way":
		return [{"kind": "TRIGGERED", "trigger": {"on": "AS_ENTERS"}, "costs": [], "targets": [], "restrictions": [],
			"effects": [{"kind": "STRIP_COUNTERS", "params": {"name": "*", "who": "EACH_PLAYER"}}, {"kind": "PUT_COUNTER", "params": {"self": true, "name": "+1/+1", "n": {"expr": "PICKED_NUMBER"}}}]}]
	## "As ~ enters, you may reveal a Dragon card from your hand. If you do or if you control a Dragon, ~ enters with a +1/+1 counter on it."
	m = _m("^as ~ enters, you may reveal an? ([a-z]+) card from your hand\\. if you do or if you control an? \\1, ~ enters with an? (\\S+) counter on it$", t)
	if m != null:
		var kin := SubtypeDb.canonical(m.get_string(1))
		if kin == "":
			return []
		return [{"kind": "TRIGGERED", "trigger": {"on": "AS_ENTERS"}, "costs": [], "targets": [], "restrictions": [],
			"effects": [_shows(kin), {"kind": "PUT_COUNTER", "params": {"self": true, "name": m.get_string(2), "n": 1, "if_cond": _shown_or_held(kin)}}]}]
	## "When ~ enters, you may reveal a Dinosaur card from your hand. If you do or if you control another Dinosaur, you gain 3 life."
	m = _m("^when ~ enters, you may reveal an? ([a-z]+) card from your hand\\. if you do or if you control another \\1, (.+)$", t)
	if m != null:
		var kin2 := SubtypeDb.canonical(m.get_string(1))
		var then := OracleIr._read_clean(def, "When ~ enters, %s." % m.get_string(2))
		if kin2 == "" or then.size() != 1 or OracleIr.has_note(then):
			return []
		for fx in (then[0]["effects"] as Array):
			if (fx["params"] as Dictionary).has("if_cond"):
				return []
			(fx["params"] as Dictionary)["if_cond"] = _shown_or_held(kin2)
		(then[0]["effects"] as Array).push_front(_shows(kin2))
		return then
	## "{X}{X}, {T}: ~ deals ... X is the number of pin counters on ~.": the X the ability itself sets
	m = _m("^(\\{X\\}.*?: .+?)\\. X is (?!the mana value of that card)(.+)$", t)
	if m != null:
		var n: Variant = {"expr": "EXILED_STAT", "stat": "mv"} if m.get_string(2).to_lower() == "the mana value of the exiled card" else OracleIr.new()._amount_phrase(m.get_string(2))
		if m.get_string(2).to_lower() == "the number of cards in an opponent's hand":
			n = {"expr": "OF_SEAT", "who": "OPPONENT", "n": {"query": {"zone": "HAND"}}}
		var made := OracleIr._read_clean(def, m.get_string(1) + ".")
		if n == null or made.size() != 1 or OracleIr.has_note(made) or str(made[0]["kind"]) != "ACTIVATED":
			return []
		(made[0].get_or_add("restrictions", []) as Array).append({"x_is": n})
		return made
	## "At the beginning of your upkeep, if ~ is the only creature card in your graveyard, you may return ~ to the battlefield."
	m = _m("^(at the beginning of your upkeep), if ~ is the only creature card in your graveyard, you may return ~ to the battlefield$", t)
	if m != null:
		var back := OracleIr._read_clean(def, m.get_string(1) + ", you may return ~ from your graveyard to the battlefield.")
		if back.size() != 1 or OracleIr.has_note(back):
			return []
		(back[0]["trigger"] as Dictionary)["condition"] = {"not": {"controls": {"zone": "GRAVEYARD", "type": "creature"}, "min": 2}}
		(back[0]["trigger"] as Dictionary)["intervening"] = true
		return back
	return NookWords.line(def, t)


static func _shows(kin: String) -> Dictionary:
	return {"kind": "DO_SOME", "params": {"act": "REVEAL", "zone": "HAND", "query": {"subtype": kin}, "n": 1, "who": "CONTROLLER", "counts": true}}


static func _shown_or_held(kin: String) -> Dictionary:
	return {"any": [{"done": {"expr": "PICKED_NUMBER"}, "min": 1}, {"controls": {"subtype": kin, "controller": "SOURCE_CONTROLLER", "other": true}, "min": 1}]}


## The forms a Primal Clay can take: the choice is a word it remembers, and each form is a rule that is on while that word is the one.
static func _forms(def: CardDefinition, text: String, face_up_too: bool) -> Array:
	var words: Array = []
	var out: Array = []
	for raw in text.replace(", or ", "|").replace(" or ", "|").replace(", ", "|").split("|"):
		var m := _m("^(?:an? )?(\\d+)/(\\d+)(?: (?:([a-z]+) )?(?:artifact )?creature)?(?: with ([a-z ]+?))?( in addition to its other types)?$", str(raw).strip_edges())
		if m == null:
			return []
		var word := str(raw).strip_edges().trim_prefix("a ").trim_prefix("an ").trim_suffix(" in addition to its other types")
		var form := {"scope": "SELF", "base_pt": [int(m.get_string(1)), int(m.get_string(2))], "condition": {"chosen_word": word}}
		if m.get_string(4) != "":
			var kws := OracleIr.new()._keywords(m.get_string(4))
			if kws.is_empty():
				return []
			form["keywords"] = Array(kws)
		if m.get_string(3) != "" and m.get_string(3).to_lower() != "artifact":
			var kind := SubtypeDb.canonical(m.get_string(3))
			if kind == "":
				return []
			form["add_subtypes"] = [kind]
		words.append(word)
		out.append(OracleIr._st(form))
	if words.size() < 2:
		return []
	for on in (["AS_ENTERS", "AS_TURNED_UP"] if face_up_too else ["AS_ENTERS"]):
		out.push_front({"kind": "TRIGGERED", "trigger": {"on": on}, "costs": [], "targets": [], "restrictions": [], "effects": [{"kind": "CHOOSE_AS", "params": {"what": "WORD", "among": words}}]})
	return out
