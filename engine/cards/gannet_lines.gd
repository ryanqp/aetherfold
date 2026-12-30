extends "res://engine/cards/avocet_lines.gd"
## The last whole lines, read as a whole; what they do is in GannetEffects (engine/abilities/). Asked before AvocetLines.
## No class_name: preload it (KiteWords.GannetLines).

const Avocet := preload("res://engine/cards/avocet_lines.gd")


static func line(def: CardDefinition, t: String) -> Array:
	var got := _ours(def, t.to_lower().trim_suffix(".").replace("−", "-"))
	return got if not got.is_empty() else Avocet.line(def, t)


static func _ours(def: CardDefinition, low: String) -> Array:
	match low:
		"{x}: you may choose a creature card in your hand whose mana cost could be paid by some amount of, or all of, the mana you spent on {x}. if you do, you may cast that card face down as a 2/2 creature spell without paying its mana cost. if the creature that spell becomes as it resolves has not been turned face up and would assign or deal damage, be dealt damage, or become tapped, instead it's turned face up and assigns or deals damage, is dealt damage, or becomes tapped":
			return _with(def, "{X}: Draw a card.", [_fx_row("MASKED")])
		"-14: restart the game, leaving in exile all non-aura permanent cards exiled with ~. then put those cards onto the battlefield under your control":
			return _with(def, "−14: Draw a card.", [_fx_row("RESTART")])
		"whenever a spell or ability is put onto the stack, if it has a single target, reselect its target at random":
			var wild := _with(def, "Whenever you cast a spell, draw a card.", [_fx_row("WILD_AIM")])
			if not wild.is_empty():
				wild[0]["trigger"] = {"on": "EV_STACKED", "who": "ANY", "condition": {"one_aim": true}, "intervening": true}
			return wild
		"whenever a player chooses one or more targets, each player reveals the top card of their library. the player who reveals the card with the greatest mana value may change the target or targets. if two or more cards are tied for greatest, the target or targets remain unchanged. changing targets this way doesn't trigger abilities of permanents named ~":
			var minds := _with(def, "Whenever you cast a spell, draw a card.", [_fx_row("BATTLE_OF_MINDS")])
			if not minds.is_empty():
				minds[0]["trigger"] = {"on": "EV_AIMED", "who": "ANY"}
			return minds
		"equipped creature gets +1/+1 and has all names of nonlegendary creature cards in addition to its name":
			var fit := _plain(def, "Equipped creature gets +1/+1.")
			return [] if fit.is_empty() else fit + _static({"scope": "NONE", "all_names": true})
		"when ~ enters, shuffle your library, then exile cards from the top of your library until you exile a nonland card. that nonland card gains \"exile a card from your hand: create a copy of ~. you may cast the copy. activate only during your turn and only if ~ is exiled.\"":
			return _more(def, "When ~ enters, shuffle your library, then exile cards from the top of your library until you exile a nonland card.", [_fx_row("EXILE_CHIP")])
		"exile a card from your hand: copy the exiled card this is about. you may cast the copy":
			return _with(def, "Exile a card from your hand: Draw a card.", [_fx_row("COPY_CARD", {"cards": "ABOUT"}), _fx_row("CAST_EXILED", {"n": 1, "pay": true})])
		"whenever a source you control deals exactly 1 damage to you and whenever a spell or ability you control causes you to lose exactly 1 life, put a +1/+1 counter on ~. if this is the second time this ability has resolved this turn, draw a card":
			var stung := _plain(def, "Whenever you lose life, put a +1/+1 counter on ~. If this is the second time this ability has resolved this turn, draw a card.")
			if not stung.is_empty():
				stung[0]["trigger"] = {"on": "EV_STUNG", "who": "YOU", "n_is": 1}
			return stung
		"whenever ~ deals combat damage to a player who doesn't have a contract counter, they may discard their hand. if they do, they draw seven cards and get a contract counter. for as long as they have a contract counter, when they lose the game, for each artifact and creature they controlled, create a token that's a copy of it":
			var deal := _with(def, "Whenever ~ deals combat damage to a player, draw a card.", [_fx_row("CONTRACT")])
			if not deal.is_empty():
				(deal[0]["trigger"] as Dictionary)["condition"] = {"no_contract": true}
			return deal
		"the first spell you cast during each of your turns has assist. when you cast that spell, if another player spent mana to cast it, you and that player each draw a card":
			var both := _with(def, "Whenever you cast your first spell during each of your turns, draw a card.", [_fx_row("DRAW", {"n": 1}), _fx_row("HELPER_DRAWS")])
			if both.is_empty():
				return []
			(both[0]["trigger"] as Dictionary).merge({"condition": {"helped": true}, "intervening": true}, true)
			return _static({"scope": "NONE", "first_assist": true}) + both
	return []
