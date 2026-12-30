extends "res://engine/cards/merlin_lines.gd"
## Whole lines of permanents nothing before MerlinLines reads, and the conditions and counts only they have.
## No class_name: preload it (KiteWords.OspreyLines).

const EVERY_LAND := ["Plains", "Island", "Swamp", "Mountain", "Forest", "Cave", "Desert", "Gate", "Lair", "Locus", "Mine", "Planet", "Power-Plant", "Sphere", "Tower", "Town", "Urza's"]

## Whole lines, lower case and without the final period -> what they are.
const SAYS := {
	"if a red source you control would deal an amount of noncombat damage less than ~'s power to an opponent, that source deals damage equal to ~'s power instead":
		{"scope": "NONE", "damage_mod": {"combat": false, "from": {"q": {"color": "R", "controller": "SOURCE_CONTROLLER"}}, "to": {"player": "OPPONENT"}, "floor": {"expr": "SELF_POWER"}}},
	"if you would get one or more poison counters, instead you get one poison counter and you can't get additional poison counters this turn": {"scope": "NONE", "one_poison": true},
	"if one or more counters would be put on an artifact or creature you control, that many plus one of each of those kinds of counters are put on that permanent instead":
		{"scope": "NONE", "counter_repl": {"counter": "", "on": "query", "plus": 1, "yours": true, "query": {"controller": "SOURCE_CONTROLLER", "any": [{"type": "artifact"}, {"type": "creature"}]}}},
	"if you would get one or more counters, you get that many plus one of each of those kinds of counters instead":
		{"scope": "NONE", "counter_repl": {"counter": "", "only_players": true, "plus": 1, "players": "YOU", "yours": true}},
	"during your turn, you may play cards you don't own with stash counters on them from exile, and mana of any type can be spent to cast those spells":
		{"scope": "NONE", "play_exiled_with": true, "counter": "stash", "not_own": true, "any": "TYPE", "condition": {"my_turn": true}},
	"each land with an everything counter on it is every land type in addition to its other types":
		{"scope": "ALL", "query": {"type": "land", "has_counter": "everything"}, "land_add": EVERY_LAND},
	"equipped creature has ward {1}, it can't be blocked, and its name and creature type are the last chosen name and creature type":
		{"scope": "EQUIPPED", "keywords": ["Ward {1}", "Unblockable"], "creature_set": ["CHOSEN"], "host_name": "$chosen"},
	"you draw cards from the bottom of your library rather than the top": {"scope": "NONE", "draw_bottom": true},
	"each creature that's attacking one of your opponents has trample": {"scope": "ALL", "query": {"type": "creature", "attacks": "OPPONENT"}, "keywords": ["Trample"]},
	"whenever a land you control is tapped for mana, add an additional one mana of any type that land produced for each other land you control with the same name as it":
		{"scope": "NONE", "tap_mana": {"who": "YOU", "query": {"type": "land"}, "bonus": "SAME", "namesakes": true}},
	"whenever you tap a land for {c}, add an additional {c}": {"scope": "NONE", "tap_mana": {"who": "YOU", "query": {"type": "land"}, "bonus": "{C}", "made": "C"}},
	"the chosen player reveals each card they draw": {"scope": "NONE", "open_draws": true},
	"white creatures get +1/+1 as long as the chosen color is the most common color among nontoken permanents the chosen player controls but isn't tied for most common":
		{"scope": "ALL", "query": {"type": "creature", "color": "W"}, "power": 1, "toughness": 1, "condition": {"top_hue": true}},
	"as long as you control a creature, if damage dealt to a planeswalker you control of the chosen type would result in all loyalty counters on it being removed, instead all but one of those counters are removed":
		{"scope": "NONE", "loyalty_floor": {"type": "planeswalker", "controller": "SOURCE_CONTROLLER", "subtype": "$chosen"},
			"condition": {"controls": {"type": "creature", "controller": "SOURCE_CONTROLLER"}, "min": 1}},
	"~ isn't a creature unless you control three or more permanents you don't own":
		{"scope": "SELF", "lose_types": ["Creature"], "condition": {"controls": {"controller": "SOURCE_CONTROLLER", "own": false, "permanent": true}, "min": 0, "max": 2}},
	"if a creature with a magnet counter on it attacks, all creatures with magnet counters on them attack if able":
		{"scope": "NONE", "attack_along": {"if": {"type": "creature", "has_counter": "magnet"}, "then": {"type": "creature", "has_counter": "magnet"}}},
	"each opponent who attacked you or a planeswalker you control this turn can't cast spells": {"scope": "NONE", "ban": {"who": "OPPONENT", "cast": {}, "attacked_me": true}},
	"face-down creatures you control have \"{2}{u}{b}: turn this creature face up. if you can't, exile it, then you may cast the exiled card without paying its mana cost.\"":
		{"scope": "ALL", "query": {"type": "creature", "controller": "SOURCE_CONTROLLER", "face_down": true},
			"grant_text": "{2}{U}{B}: Turn ~ face up. If you can't, exile it, then you may cast the exiled card without paying its mana cost."},
}

## The planeswalker types (CR 205.3j).
const WALKERS := ["Abian", "Ajani", "Aminatou", "Angrath", "Arlinn", "Ashiok", "Bahamut", "Basri", "Bolas", "Calix", "Chandra", "Comet", "Dack", "Dakkon", "Daretti", "Davriel",
	"Dellian", "Dihada", "Domri", "Dovin", "Ellywick", "Elminster", "Elspeth", "Ersta", "Estrid", "Freyalise", "Garruk", "Gideon", "Greensleeves", "Grist", "Guff", "Huatli", "Jace",
	"Jared", "Jaya", "Jeska", "Kaito", "Karn", "Kasmina", "Kaya", "Kiora", "Koth", "Liliana", "Lolth", "Lukka", "Luxior", "Minsc", "Mordenkainen", "Nahiri", "Narset", "Niko", "Nissa",
	"Nixilis", "Oko", "Quintorius", "Ral", "Rowan", "Saheeli", "Samut", "Sarkhan", "Serra", "Sifa", "Sivitri", "Sorin", "Svega", "Szat", "Tamiyo", "Tasha", "Teferi", "Teyo", "Tezzeret",
	"Tibalt", "Tyvar", "Ugin", "Urza", "Venser", "Vivien", "Vraska", "Vronos", "Will", "Windgrace", "Worzel", "Wrenn", "Xenagos", "Yanggu", "Yanling", "Zariel"]


static func line(def: CardDefinition, t: String) -> Array:
	var low := t.to_lower().trim_suffix(".")
	if SAYS.has(low):
		return _static((SAYS[low] as Dictionary).duplicate(true))
	for reader in [_by_words, _by_pattern]:
		var got: Array = reader.call(def, t, low)
		if not got.is_empty():
			return got
	return []


## What `text` says, and these effects after it.
static func _more(def: CardDefinition, text: String, effects: Array) -> Array:
	var got := _plain(def, text)
	if not got.is_empty():
		(got[0]["effects"] as Array).append_array(effects)
	return got


## What `text` says, only while `cond` holds as it triggers and as it resolves (CR 603.4).
static func _only_if(tree: Array, cond: Dictionary) -> Array:
	if not tree.is_empty():
		(tree[0]["trigger"] as Dictionary).merge({"condition": cond, "intervening": true})
	return tree


static func _by_words(def: CardDefinition, _t: String, low: String) -> Array:
	match low:
		"when ~ leaves the battlefield, destroy all tokens created with ~. they can't be regenerated":
			return _with(def, "When ~ leaves the battlefield, draw a card.", [_fx_row("DESTROY_ALL", {"query": {"token": true, "made_by_self": true}, "no_regen": true})])
		"at the beginning of your end step, target opponent loses life equal to the life that player lost this turn. if no life is lost this way, convert ~":
			return _with(def, "At the beginning of your end step, target opponent loses 1 life.", [_fx_row("BLEED_AGAIN", {"target": 0})])
		"at the beginning of combat on your turn, choose flying or indestructible at random. ~ gains that ability until end of turn":
			return _with(def, "At the beginning of combat on your turn, draw a card.", [_fx_row("LUCKY_WORD", {"among": ["Flying", "Indestructible"]})])
		"whenever ~ deals combat damage to a player, draw cards equal to its base power":
			return _with(def, "Whenever ~ deals combat damage to a player, draw a card.", [_fx_row("DRAW", {"n": {"expr": "SELF_BASE_POWER"}})])
		"at end of combat, if ~ and at least two other creatures attacked this combat, exile ~, then return it to the battlefield transformed under its owner's control":
			var goes := _plain(def, "When ~ attacks, exile ~, then return it to the battlefield transformed under its owner's control.")
			if goes.is_empty():
				return []
			return _only_if(_with_trigger(goes, {"on": "BEGIN_STEP", "step": "END_COMBAT", "whose": "EACH"}), {"fought_beside": 2})
		"when ~ enters, you may have target player reveal their hand. if you do, choose a nonland card from it and exile that card":
			var peek := _plain(def, "When ~ enters, target player reveals their hand. You choose a nonland card from it and exile that card.")
			if not peek.is_empty():
				(peek[0]["effects"][0]["params"] as Dictionary)["if_link"] = "look_in"
				(peek[0]["effects"] as Array).push_front(_fx_row("MAY", {"link": "look_in", "prompt": "Have that player reveal their hand, and exile a nonland card from it?"}))
			return peek
		"whenever a player casts a spell that shares a color or mana value with the exiled card, ~ deals 2 damage to that player":
			var caster := _plain(def, "Whenever a player casts a spell, ~ deals 2 damage to that player.")
			if not caster.is_empty():
				((caster[0]["trigger"] as Dictionary).get_or_add("filter", {}) as Dictionary)["query"] = {"any": [{"hue_of_exiled": true}, {"mv_of_exiled": true}]}
			return caster
		"whenever ~ attacks, attacking creatures you control gain indestructible until end of turn. if those creatures have total power 8 or greater, convert ~":
			return _more(def, "Whenever ~ attacks, attacking creatures you control gain indestructible until end of turn.", [_fx_row("TRANSFORM", {"self": true,
				"if_cond": _atleast({"expr": "TOTAL_AMONG", "stat": "power", "among": {"type": "creature", "controller": "SOURCE_CONTROLLER", "attacking": true}}, 8)})])
		"whenever you cast an instant or sorcery spell from your hand, exile that card with a dream counter on it instead of putting it into your graveyard as it resolves":
			return _with(def, "Whenever you cast an instant or sorcery spell from your hand, draw a card.", [_fx_row("KEEP_AS", {"counter": "dream"})])
		"whenever a player casts an instant or sorcery spell from their hand, exile it instead of putting it into a graveyard as it resolves":
			return _with(def, "Whenever a player casts an instant or sorcery spell from their hand, draw a card.", [_fx_row("KEEP_AS")])
		"whenever a player casts an instant or sorcery spell, exile it instead of putting it into a graveyard as it resolves":
			return _with(def, "Whenever a player casts an instant or sorcery spell, draw a card.", [_fx_row("KEEP_AS")])
		"whenever ~ attacks, you may cast a spell from among cards you own in exile with dream counters on them without paying its mana cost":
			return _with(def, "Whenever ~ attacks, draw a card.", [_fx_row("CAST_EXILED", {"cards": "MINE_WITH:dream", "n": 1})])
		"{x}, {t}, sacrifice ~: you may cast any number of spells from among cards exiled with ~ with total mana value x or less without paying their mana costs":
			return _with(def, "{X}, {T}, Sacrifice ~: Draw X cards.", [_fx_row("CAST_EXILED", {"cards": "WITH", "any": true, "total_mv": {"expr": "X"}})])
		"at the beginning of your upkeep, if there are four or more cards exiled with ~, choose one of them at random. you may cast it without paying its mana cost":
			return _with(def, "At the beginning of your upkeep, if there are four or more cards exiled with ~, draw a card.",
				[_fx_row("PICK_EXILED", {"cards": "WITH", "n": 1, "random": true}), _fx_row("CAST_EXILED", {"cards": "PICKED", "n": 1})])
		"reveal your hand: if you have seven or more land cards in your hand, flip ~":
			return _with(def, "Reveal your hand: Draw a card.", [_fx_row("FLIP", {"self": true, "if_cond": _atleast({"query": {"zone": "HAND", "type": "land"}}, 7)})])
		"reveal the player you chose: choose new targets for target spell or ability if it's controlled by the chosen player and if it targets you or a permanent you control":
			return _with(def, "{0}: You may choose new targets for target spell or ability.", [_fx_row("RETARGET", {"of": {"target": 0},
				"if_aim": {"by_chosen": true, "has": ["YOU", {"permanent": true, "controller": "SOURCE_CONTROLLER"}]}})])
		"when ~ enters, mill six cards. you may put a card with {x} in its mana cost from among them into your hand":
			return _swapped(_plain(def, "When ~ enters, mill six cards. You may put a creature card from among them into your hand."))
		"{t}: reveal any number of cards with {x} in their mana cost in your hand. add {c}{c} for each card revealed this way":
			return _swapped(_plain(def, "{T}: Reveal any number of creature cards in your hand. Add {C}{C} for each card revealed this way."))
		"whenever ~ attacks, create a tapped and attacking token that's a copy of another target attacking creature. if that creature is a kraken, leviathan, octopus, or serpent, create two of those tokens instead":
			var deep := _plain(def, "Whenever ~ attacks, create a tapped and attacking token that's a copy of another target attacking creature.")
			if not deep.is_empty():
				var twin: Dictionary = (deep[0]["effects"][0] as Dictionary).duplicate(true)
				(twin["params"] as Dictionary)["if_target_matches"] = {"target": 0, "query": {"subtype_any": ["Kraken", "Leviathan", "Octopus", "Serpent"]}}
				(deep[0]["effects"] as Array).append(twin)
			return deep
		"at the beginning of your end step, if you didn't activate a loyalty ability of a planeswalker this turn, you lose 2 life":
			return _only_if(_plain(def, "At the beginning of your end step, you lose 2 life."), {"not": {"fact": {"what": "loyalty", "who": "YOU", "min": 1}}})
		"{4}, {t}: for each planeswalker you control, you may activate one of its loyalty abilities once this turn as though none of its loyalty abilities have been activated this turn":
			return _with(def, "{4}, {T}: Draw a card.", [_fx_row("MORE_LOYALTY")])
		"at the beginning of your upkeep, each opponent draws a card. you draw a card for each card drawn this way":
			return _more(def, "At the beginning of your upkeep, each opponent draws a card.", [_fx_row("DRAW", {"n": {"expr": "DRAWN_THIS_WAY"}})])
		"whenever a player attacks you with one or more creatures, that player gets twice that many rad counters":
			var glow := _plain(def, "Whenever a player attacks you with one or more creatures, that player gets that many rad counters.")
			if not glow.is_empty():
				(glow[0]["effects"][0]["params"] as Dictionary)["n"] = {"expr": "EVENT_AMOUNT", "mult": 2}
			return glow
		"whenever a creature you control enters, it fights up to one target creature you don't control with the same mana value":
			var bell := _plain(def, "Whenever a creature you control enters, it fights up to one target creature you don't control.")
			if not bell.is_empty():
				(bell[0]["targets"][0]["query"] as Dictionary)["limits"] = {"mv": {"expr": "TRIGGER_MV"}}
			return bell
		"when ~ enters, choose up to two other target creatures you control. for each {w}{w} spent to cast ~, put a +1/+1 counter on each of them":
			var share := _plain(def, "When ~ enters, put a +1/+1 counter on each of up to two other target creatures you control.")
			for fx in (share[0]["effects"] if not share.is_empty() else []):
				if str(fx["kind"]) != "PUT_COUNTER":
					return []
				(fx["params"] as Dictionary)["n"] = _spent("W")
			return share
		"when ~ enters, for each {r}{r} spent to cast it, it gets +1/+0 and gains trample and haste until end of turn":
			return _with(def, "When ~ enters, draw a card.", [_fx_row("PUMP", {"self": true, "power": _spent("R"), "toughness": 0, "keywords": ["Trample", "Haste"], "duration": "END_OF_TURN",
				"if_cond": _atleast(_spent("R"))})])
		"whenever you attack with at least two creatures that have first strike, double strike, vigilance, and/or haste, transform ~":
			return _trig({"on": "ATTACKS", "scope": "YOU", "attackers_min": 2, "attacker_filter": {"type": "creature",
				"any": ["First strike", "Double strike", "Vigilance", "Haste"].map(func(w: String) -> Dictionary: return {"keyword": w})}}, [_fx_row("TRANSFORM", {"self": true})])
		"{2}{w}, {t}: choose a creature at random that attacked this turn. destroy that creature":
			return _with(def, "{2}{W}, {T}: Draw a card.", [_fx_row("PICK_OBJECT", {"slot": 0, "random": true, "query": {"type": "creature", "attacked_this_turn": true}}), _fx_row("DESTROY", {"target": 0})])
		"as ~ becomes attached to a creature, choose a creature card name and a creature type":
			return _trig({"on": "AS_WORN", "at_once": true}, [_fx_row("CHOOSE_NAME", {"filter": {"type": "creature"}}), _fx_row("CHOOSE_TYPE")])
		"whenever an opponent scries, surveils, or searches their library, put a +1/+1 counter on ~. then ~ deals damage to that player equal to its power":
			var pry := [_fx_row("PUT_COUNTER", {"self": true, "name": "+1/+1", "n": 1}), _fx_row("DEAL_DAMAGE", {"n": {"expr": "SELF_POWER"}, "who": "TRIGGER_PLAYER"})]
			return _trig({"on": "SCRIED", "also_on": ["SURVEILED"], "scope": "OPPONENT"}, pry) + _trig({"on": "EV_SEARCH", "who": "OPPONENT", "own_library": true}, pry.duplicate(true))
		"at the beginning of combat on your turn, equipped creature or a creature you control named vecna gets +x/+x until end of turn, where x is the number of cards in your hand", "at the beginning of combat on your turn, equipped creature or a creature you control named ~ gets +x/+x until end of turn, where x is the number of cards in your hand":
			var held := {"query": {"zone": "HAND"}}
			return _with(def, "At the beginning of combat on your turn, draw a card.", [_fx_row("PICK_OBJECT", {"slot": 0, "query": {"type": "creature", "any": [{"is_host": true},
				{"name": "Vecna", "controller": "SOURCE_CONTROLLER"}]}}), _fx_row("PUMP", {"target": 0, "power": held, "toughness": held.duplicate(true), "keywords": [], "duration": "END_OF_TURN"})])
		"equip—pay 1 life for each card in your hand":
			var fits := _plain(def, "Equip {1}")
			if not fits.is_empty():
				fits[0]["costs"] = [{"kind": "PART", "part": {"kind": "life", "n": {"query": {"zone": "HAND"}}, "text": "pay 1 life for each card in your hand"}}]
			return fits
		"whenever ~ attacks, you may discard a card. then you get an experience counter for each player who discarded a card this turn":
			return _more(def, "Whenever ~ attacks, you may discard a card.", [_fx_row("GET_EXPERIENCE", {"n": {"expr": "TURN", "of": "PLAYERS", "who": "ANY", "did": "DISCARDED"}})])
		"{2}{b}: until end of turn, ~ gets +1/+1 for each experience counter you have and gains menace":
			return _with(def, "{2}{B}: Draw a card.", [_fx_row("PUMP", {"self": true, "power": {"expr": "EXPERIENCE"}, "toughness": {"expr": "EXPERIENCE"}, "keywords": ["Menace"], "duration": "END_OF_TURN"})])
		"when you attack enchanted player or a planeswalker they control or when they attack you or a planeswalker you control, sacrifice ~":
			return _trig({"on": "EV_ATTACK", "who": "YOU", "scope": "ANY", "batch": true, "at": "HOST", "walkers": true}, [_fx_row("SACRIFICE", {"self": true})]) \
				+ _trig({"on": "EV_ATTACK", "who": "HOST", "scope": "ANY", "batch": true, "at": "YOU", "walkers": true}, [_fx_row("SACRIFICE", {"self": true})])
		"when ~ enters, enchanted player creates a clue token, a food token, and a junk token":
			var load := _plain(def, "When ~ enters, target opponent creates a Clue token, a Food token, and a Junk token.")
			if load.is_empty() or (load[0]["effects"] as Array).size() != 1 or str(load[0]["effects"][0]["kind"]) != "AS_PLAYERS":
				return []
			load[0]["targets"] = []
			(load[0]["effects"][0]["params"] as Dictionary)["who"] = "HOST_SEAT"
			return load
		"at the beginning of combat on enchanted player's turn, that player may pay {1} for each artifact they control. if they don't, creatures can't attack this combat":
			return _trig({"on": "BEGIN_STEP", "step": "BEGIN_COMBAT", "whose": "ENCHANTED_PLAYER"}, [_fx_row("TOLL_OR_CALM", {"each": {"type": "artifact"}})])
		"when ~ enters, each player chooses two nontoken, non-vehicle creatures they control. exile them until ~ leaves the battlefield":
			var boat := _plain(def, "When ~ enters, each player chooses two nontoken creatures they control. Exile them until ~ leaves the battlefield.")
			if boat.is_empty() or str(boat[0]["effects"][0]["kind"]) != "EACH_PICKS":
				return []
			((boat[0]["effects"][0]["params"] as Dictionary)["query"] as Dictionary)["not_subtype"] = "Vehicle"
			return boat
		"whenever ~ attacks, put a card exiled with it into its owner's graveyard. if you do, investigate":
			return _plain(def, "Whenever ~ attacks, put a card exiled with ~ into its owner's graveyard. If you do, investigate.")
		"whenever you attack, if the number of attacking creatures is greater than the number of quest counters on ~, put a quest counter on it":
			return _only_if(_plain(def, "Whenever you attack, put a quest counter on ~."), _atleast({"expr": "MINUS", "of": [{"query": {"type": "creature", "attacking": true}},
				{"expr": "SELF_COUNTERS", "name": "quest"}]}))
		"whenever you attack, bolster 2. the chosen creature gains trample until end of turn. when that creature deals combat damage to a player this turn, convert ~":
			return _more(def, "Whenever you attack, bolster 2.", [_fx_row("LEAD_ON")])
		"when ~ enters, choose a creature an opponent controls. until end of turn, creatures other than ~ and the chosen creature get -2/-2":
			return _with(def, "When ~ enters, draw a card.", [_fx_row("CHOOSE_AS", {"what": "PERMANENT", "query": {"type": "creature", "controller": "OPPONENT"}}),
				_fx_row("PUMP", {"each": {"type": "creature", "other": true, "the_chosen": false}, "power": -2, "toughness": -2, "keywords": [], "duration": "END_OF_TURN"})])
		"when the chosen creature leaves the battlefield, transform ~":
			return _trig({"on": "LEAVES", "scope": "ANY", "filter": {"the_chosen": true}}, [_fx_row("TRANSFORM", {"self": true})])
		"as ~ transforms into ~, choose an opponent":
			return _trig({"on": "TRANSFORMED", "at_once": true}, [_fx_row("NAME_FOE")])
	return _more_words(def, low)


static func _more_words(def: CardDefinition, low: String) -> Array:
	var foe_first := OracleIr._st({"scope": "NONE", "choose_player": {"opponent": true}})
	match low:
		"whenever a player casts a spell they don't own, that player creates a treasure token":
			var paid := _plain(def, "Whenever a player casts a spell, that player creates a Treasure token.")
			if not paid.is_empty():
				((paid[0]["trigger"] as Dictionary).get_or_add("filter", {}) as Dictionary)["query"] = {"not_owners": true}
			return paid
		"whenever a creature deals combat damage to one of your opponents, its controller looks at the top card of that opponent's library and exiles it face down. they may play that card for as long as it remains exiled. mana of any type can be spent to cast a spell this way":
			return _with(def, "Whenever a creature deals combat damage to one of your opponents, its controller draws a card.", [_fx_row("AS_PLAYERS", {"who": "TRIGGER_PLAYER", "link": "seat_1", "do": [
				_fx_row("EXILE_TOP", {"n": 1, "who": "DEFENDER", "face_down": "LOOK", "link": true, "as_seat": true}), _fx_row("PERMIT", {"until": "EXILED", "any": "TYPE", "as_seat": true})]})])
		"when ~ enters, suspect target creature an opponent controls. as long as ~ remains on the battlefield, that creature is also goaded":
			return _more(def, "When ~ enters, suspect target creature an opponent controls.", [_fx_row("GOAD", {"target": 0, "duration": {"while": "SOURCE"}})])
		"at the beginning of combat on your turn, if two or more players have lost the game, gain control of all goaded and/or suspected creatures until end of turn. untap them. they gain haste until end of turn":
			var marked := {"type": "creature", "any": [{"goaded": true}, {"suspected": true}]}
			return _only_if(_with(def, "At the beginning of combat on your turn, draw a card.", [_fx_row("GAIN_CONTROL", {"each": marked, "duration": "END_OF_TURN"}),
				_fx_row("UNTAP_EACH", {"query": {"just_gained": true}}), _fx_row("PUMP", {"each": {"just_gained": true}, "keywords": ["Haste"], "duration": "END_OF_TURN"})]), {"players_out": 2})
		"{2}{u}, {t}: target player draws a card, then exiles a card from their hand. if a creature card is exiled this way, that player creates a token that's a copy of that card":
			return _more(def, "{2}{U}, {T}: Target player draws a card, then exiles a card from their hand.",
				[_fx_row("CREATE_TOKEN", {"copy_of": "CARD", "count": 1, "tapped": false, "for": "TARGET_PLAYER_0", "if_exiled": {"type": "creature"}})])
		"when ~ leaves the battlefield, exile all tokens created with it at the beginning of the next end step":
			return _with(def, "When ~ leaves the battlefield, draw a card.", [_fx_row("DELAY", {"step": "END", "whose": "ANY", "action": "EXILE", "each": {"token": true, "made_by_self": true}})])
		"at the beginning of each player's upkeep, that player puts a flood counter on target non-island land they control of their choice. that land is an island for as long as it has a flood counter on it":
			var flood := _plain(def, "At the beginning of each upkeep, put a flood counter on target land. That land is an Island for as long as it has a flood counter on it.")
			if not flood.is_empty():
				(flood[0]["targets"][0] as Dictionary).merge({"picker": "TRIGGER_PLAYER", "query": {"type": "land", "not_subtype": "Island", "active_player": true}}, true)
			return flood
		"at the beginning of each end step, if all lands on the battlefield are islands, remove all flood counters from them":
			return _only_if(_plain(def, "At the beginning of each end step, remove all flood counters from all lands."), {"amount": {"query": {"type": "land", "not_subtype": "Island"}}, "n_max": 0})
		"at the beginning of each upkeep, if ~ is on the battlefield, each player creates a 2/2 black zombie creature token with haste named tombspawn for each creature card in their graveyard":
			var risen := _plain(def, "At the beginning of each upkeep, each player creates a 2/2 black Zombie creature token with haste for each creature card in their graveyard.")
			if risen.is_empty():
				return []
			((risen[0]["effects"][0]["params"]["do"][0]["params"] as Dictionary)["spec"] as Dictionary).merge({"name": "Tombspawn", "rules": []}, true)
			return _only_if(risen, {"self_zone": ["BATTLEFIELD"]})
		"at the beginning of each end step and when ~ leaves the battlefield, destroy all tokens created with ~. they can't be regenerated":
			var fall := {"query": {"token": true, "made_by_self": true}, "no_regen": true}
			return _with(def, "At the beginning of each end step, draw a card.", [_fx_row("DESTROY_ALL", fall)]) \
				+ _with(def, "When ~ leaves the battlefield, draw a card.", [_fx_row("DESTROY_ALL", fall.duplicate(true))])
		"whenever a creature you control dies, each opponent chooses a creature they control and exiles it":
			return _with(def, "Whenever a creature you control dies, draw a card.", [_fx_row("EACH_PICKS", {"who": "EACH_OPPONENT", "query": {"type": "creature"}, "n": 1, "noun": "a creature"}),
				_fx_row("EXILE_ALL", {"query": {"picked": true}})])
		"at the beginning of your end step, if a player controls no creatures, sacrifice ~, then put a creature card exiled with it onto the battlefield under your control with two additional +1/+1 counters on it":
			var back := _plain(def, "At the beginning of your end step, put a creature card exiled with ~ onto the battlefield under your control with two additional +1/+1 counters on it.")
			if not back.is_empty():
				(back[0]["effects"] as Array).push_front(_fx_row("SACRIFICE", {"self": true}))
			return _only_if(back, {"someone_without": {"type": "creature"}})
		"whenever a source you control deals noncombat damage to a creature equal to that creature's toughness, draw a card":
			var shot := _plain(def, "Whenever a source you control deals noncombat damage to a creature, draw a card.")
			if not shot.is_empty():
				(shot[0]["trigger"] as Dictionary)["as_toughness"] = true
			return shot
		"{x}, {t}: if a source you control would deal noncombat damage to a permanent or player this turn, it deals that much damage plus x instead":
			return _with(def, "{X}, {T}: Draw a card.", [_fx_row("WATCH", {"text": "If a source you control would deal noncombat damage to a permanent or player, it deals that much damage plus =x instead.",
				"until": "END_OF_TURN"})])
		"as ~ enters, choose an opponent and a card name other than a basic land card name":
			return [foe_first] + _trig({"on": "AS_ENTERS"}, [_fx_row("CHOOSE_NAME", {"filter": {"none": [{"basic_land": true}]}})])
		"when the chosen player draws a card with the chosen name, sacrifice ~. if you do, ~ deals 10 damage to that player":
			return _with_trigger(_plain(def, "Whenever an opponent draws a card, sacrifice ~. If you do, ~ deals 10 damage to that player."), {"on": "DRAWS", "who": "CHOSEN", "card": {"name": "$chosen"}})
		"as ~ enters, choose a color and an opponent":
			return [foe_first] + _trig({"on": "AS_ENTERS"}, [_fx_row("CHOOSE_COLOR")])
		"when the chosen color isn't the most common color among nontoken permanents the chosen player controls or is tied for most common, sacrifice ~":
			return _trig({"on": "STATE_COND", "state": {"not": {"top_hue": true}}}, [_fx_row("SACRIFICE", {"self": true})])
		"as ~ enters, choose a planeswalker type":
			return _trig({"on": "AS_ENTERS"}, [_fx_row("CHOOSE_AS", {"what": "WALKER_TYPE", "among": WALKERS})])
		"at the beginning of your upkeep, you may remove any number of +1/+1 counters from ~. if you do, create that many 1/1 colorless tetravite artifact creature tokens. they each have flying and \"~ can't be enchanted.\"":
			var small := _plain(def, "At the beginning of your upkeep, you may remove any number of +1/+1 counters from ~. If you do, create that many 1/1 colorless Tetravite artifact creature tokens with flying.")
			for fx in (small[0]["effects"] if not small.is_empty() else []):
				if str(fx["kind"]) == "CREATE_TOKEN":
					(fx["params"]["spec"] as Dictionary)["rules"] = ["~ can't be enchanted."]
			return small
		"at the beginning of your upkeep, you may exile any number of tokens created with ~. if you do, put that many +1/+1 counters on ~":
			var home := _plain(def, "At the beginning of your upkeep, you may exile any number of tokens you control. If you do, put that many +1/+1 counters on ~.")
			if home.is_empty() or str(home[0]["effects"][0]["kind"]) != "DO_SOME":
				return []
			(home[0]["effects"][0]["params"] as Dictionary)["query"] = {"token": true, "made_by_self": true}
			return home
		"{2}{u}{b}: turn ~ face up. if you can't, exile it, then you may cast the exiled card without paying its mana cost":
			return _with(def, "{2}{U}{B}: Draw a card.", [_fx_row("UP_OR_OUT", {"link": "went_out"}), _fx_row("CAST_EXILED", {"n": 1, "if_link": "went_out"})])
		"whenever an assassin you control deals combat damage to an opponent, cloak the top card of that player's library":
			return _with(def, "Whenever an Assassin you control deals combat damage to an opponent, draw a card.", [_fx_row("MANIFEST", {"cloak": true, "whose": "DEFENDER", "n": 1})])
		"at the beginning of your end step, exile the bottom card of each opponent's library face down. for as long as those cards remain exiled, you may look at them, you may cast permanent spells from among them, and you may spend mana as though it were mana of any color to cast those spells":
			return _with(def, "At the beginning of your end step, draw a card.", [_fx_row("EXILE_TOP", {"n": 1, "who": "EACH_OPPONENT", "bottom": true, "face_down": "LOOK", "link": true}),
				_fx_row("PERMIT", {"until": "EXILED", "cast_only": true, "any": "COLOR", "filter": {"permanent": true, "not_type": "land"}})])
		"sacrifice ~, reveal the creature type you chose: if target attacking creature token is the chosen type, put three +1/+1 counters on it and it gains deathtouch until end of turn":
			var stab := _plain(def, "Sacrifice ~: Put three +1/+1 counters on target attacking creature token. It gains deathtouch until end of turn.")
			for fx in (stab[0]["effects"] if not stab.is_empty() else []):
				(fx["params"] as Dictionary)["if_target_matches"] = {"target": 0, "query": {"subtype": "$chosen"}}
			if not stab.is_empty():
				(stab[0]["effects"] as Array).push_front(_fx_row("TELL_KIND"))
			return stab
		"at the beginning of your upkeep, if this card is exiled with a scream counter on it, remove a scream counter from it. if there are no more scream counters on it, put it into your graveyard and each player returns all creature cards from their graveyard to the battlefield", \
		"at the beginning of your upkeep, if ~ is exiled with a scream counter on it, remove a scream counter from it. if there are no more scream counters on it, put it into your graveyard and each player returns all creature cards from their graveyard to the battlefield":
			var done := {"not": {"self_counters": {"name": "scream", "min": 1}}}
			var night := _with(def, "At the beginning of your upkeep, draw a card.", [_fx_row("REMOVE_COUNTERS", {"self": true, "name": "scream", "n": 1}), _fx_row("YARD_SELF", {"if_cond": done}),
				_fx_row("RETURN_ALL_GY", {"query": {"type": "creature"}, "to": "BATTLEFIELD", "everyones": true, "owners": true, "if_cond": done.duplicate(true)})])
			if not night.is_empty():
				(night[0]["trigger"] as Dictionary)["zone"] = "EXILE"
			return _only_if(night, {"self_counters": {"name": "scream", "min": 1}})
		"whenever a creature with a magnet counter on it attacks, all creatures with magnet counters on them block that creature this turn if able":
			return _with(def, "Whenever a creature with a magnet counter on it attacks, draw a card.", [_fx_row("DRAWN_IN", {"query": {"type": "creature", "has_counter": "magnet"}})])
		"when ~ enters, choose four nonenchantment permanents you don't control and put an aim counter on each of them":
			return _with(def, "When ~ enters, draw a card.", [_fx_row("DO_SOME", {"act": "PICK", "n": 4, "must": true, "bot": true, "who": "CONTROLLER", "zone": "BATTLEFIELD",
				"query": {"permanent": true, "not_type": "enchantment", "controller": "OPPONENT"}}), _fx_row("PUT_COUNTER", {"each": {"picked": true}, "name": "aim", "n": 1})])
		"at the beginning of your end step, if two or more permanents you don't control have an aim counter on them, destroy one of those permanents at random":
			var aimed := {"permanent": true, "controller": "OPPONENT", "has_counter": "aim"}
			return _only_if(_with(def, "At the beginning of your end step, draw a card.", [_fx_row("PICK_OBJECT", {"slot": 0, "random": true, "query": aimed}), _fx_row("DESTROY", {"target": 0})]),
				{"amount": {"query": aimed.duplicate(true)}, "n_min": 2})
		"whenever you cast a permanent spell with a mana cost that contains {x}, double the value of x":
			return _with(def, "Whenever you cast a permanent spell with {X} in its mana cost, draw a card.", [_fx_row("DOUBLE_X")])
		"whenever you cast an instant or sorcery spell or activate an ability, if that spell's mana cost or that ability's activation cost contains {x}, copy that spell or ability. you may choose new targets for the copy":
			var twice := _plain(def, "Whenever you cast an instant or sorcery spell with {X} in its mana cost, copy that spell. You may choose new targets for the copy.")
			var again := _plain(def, "Whenever you activate an ability with {X} in its activation cost, copy that ability. You may choose new targets for the copy.")
			return twice + again if not twice.is_empty() and not again.is_empty() else []
		"when ~ enters, if you cast it, for each player, choose a creature with power 2 or less that player controls. then destroy all creatures except creatures chosen this way":
			return _with(def, "When ~ enters, if you cast it, destroy all creatures.", [_fx_row("SPARE_ONE", {"query": {"type": "creature", "power_max": 2}}),
				_fx_row("DESTROY_ALL", {"query": {"type": "creature", "picked": false}})])
		"whenever an opponent casts a spell during their turn, they can't attack you or planeswalkers you control this turn":
			return _with(def, "Whenever an opponent casts a spell during their turn, draw a card.", [_fx_row("PEACE", {"who": "TRIGGER_PLAYER", "now": true})])
		"when ~ enters, each opponent reveals their hand. for each opponent, exile a creature card they revealed this way until ~ leaves the battlefield":
			return _with(def, "When ~ enters, draw a card.", [_fx_row("HANDS_OPEN", {"filter": {"type": "creature"}})])
		"{x}: choose a creature card exiled with ~ with mana value x. ~ becomes a copy of that card":
			var guise := _plain(def, "{X}: ~ becomes a copy of a creature card exiled with it.")
			if guise.is_empty() or str(guise[0]["effects"][0]["kind"]) != "PICK_EXILED":
				return []
			(guise[0]["effects"][0]["params"] as Dictionary)["filter"] = {"type": "creature", "limits": {"mv": {"expr": "X"}}}
			return guise
		"as ~ enters, you get an emblem with \"you may play cards exiled with ~, and you may spend mana as though it were mana of any color to cast those spells.\"":
			return _trig({"on": "AS_ENTERS"}, [_fx_row("EMBLEM", {"texts": ["You may play cards exiled with the planeswalker this emblem is from, and you may spend mana as though it were mana of any color to cast those spells."]})])
		"you may play cards exiled with the planeswalker this emblem is from, and you may spend mana as though it were mana of any color to cast those spells":
			return _static({"scope": "NONE", "emblem_plays": true, "any": "COLOR"})
		"~ enters with an additional loyalty counter on him for each instant and sorcery spell you've cast this turn":
			return _plain(def, "~ enters with a loyalty counter on it for each instant and sorcery spell you've cast this turn.")
		"whenever a creature you control deals combat damage to a player, turn that creature face up or put a +1/+1 counter on it":
			return _with(def, "Whenever a creature you control deals combat damage to a player, draw a card.", [_fx_row("UP_OR_COUNTER")])
		"when ~ enters, create volo's journal, a legendary colorless book artifact token with hexproof and \"whenever you cast a creature spell, note one of its creature types that hasn't been noted for volo's journal.\"":
			return _with(def, "When ~ enters, draw a card.", [_fx_row("CREATE_TOKEN", {"count": 1, "tapped": false, "spec": {"name": "Volo's Journal", "type_line": "Token Legendary Artifact — Book", "p": "", "t": "",
				"colors": [], "subtypes": ["Book"], "keywords": ["Hexproof"], "artifact": true, "rules": ["Whenever you cast a creature spell, note one of its creature types that hasn't been noted for ~."]}})])
		"whenever you cast a creature spell, note one of its creature types that hasn't been noted for ~":
			return _with(def, "Whenever you cast a creature spell, draw a card.", [_fx_row("NOTE_KIND")])
		"{2}, {t}: draw a card for each creature type noted for target permanent you control named volo's journal":
			var book := _with(def, "{2}, {T}: Untap target permanent you control.", [_fx_row("DRAW", {"n": {"expr": "KINDS_NOTED", "target": 0}})])
			if not book.is_empty():
				(book[0]["targets"][0]["query"] as Dictionary)["name"] = "Volo's Journal"
			return book
	return []


## The same with "a card with {X} in its mana cost" wherever it says "a creature card".
static func _swapped(tree: Array) -> Array:
	return JSON.parse_string(JSON.stringify(tree).replace("{\"type\":\"creature\"}", "{\"has_x\":true}").replace(" creature cards", " cards with {X} in their mana cost")) if not tree.is_empty() else []


## The colored mana that was spent to cast ~, in pairs of that color.
static func _spent(hue: String, mult: int = 1) -> Dictionary:
	return {"expr": "SPENT_OF", "c": hue, "per": 2, "mult": mult}


static func _by_pattern(def: CardDefinition, t: String, low: String) -> Array:
	## "{6}{U}: ~'s base power and toughness become 7/9."
	var m := _m("^([^:]+): ~'s base power and toughness become (\\d+)/(\\d+)$", low)
	if m != null:
		return _with(def, "%s: Draw a card." % t.get_slice(":", 0), [_fx_row("PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT",
			"base_pt": [int(m.get_string(2)), int(m.get_string(3))]})])
	## "When ~ enters, for each {U}{U} spent to cast it, draw a card."
	m = _m("^when ~ enters, for each \\{(\\w)\\}\\{(\\w)\\} spent to cast it, (draw a card|each opponent discards a card)$", low)
	if m != null and m.get_string(1) == m.get_string(2):
		var got := _plain(def, "When ~ enters, %s." % m.get_string(3))
		if got.is_empty() or (got[0]["effects"] as Array).size() != 1:
			return []
		(got[0]["effects"][0]["params"] as Dictionary)["n"] = _spent(m.get_string(1).to_upper())
		return got
	## "~ enters with three +1/+1 counters on it for each {G}{G} spent to cast it."
	m = _m("^~ enters with (\\w+) \\+1/\\+1 counters on it for each \\{(\\w)\\}\\{(\\w)\\} spent to cast it$", low)
	if m != null and m.get_string(2) == m.get_string(3) and OracleIr._num(m.get_string(1)) > 0:
		var in_with := _plain(def, "~ enters with three +1/+1 counters on it.")
		if in_with.is_empty():
			return []
		(in_with[0]["effects"][0]["params"] as Dictionary)["n"] = _spent(m.get_string(2).to_upper(), OracleIr._num(m.get_string(1)))
		return in_with
	return []


static func condition(_r: OracleIr, t: String) -> Dictionary:
	## "red sources you controlled dealt 4 or more noncombat damage this turn"
	var m := _m("^(white|blue|black|red|green) sources you controlled dealt (\\w+) or more noncombat damage this turn$", t)
	if m != null:
		return {"seared": {"query": {"color": OracleIr.COLOR_LETTERS[m.get_string(1).to_lower()]}, "min": OracleIr._num(m.get_string(2))}}
	if _m("^a creature is attacking and a creature is blocking$", t) != null:
		return {"all": [{"amount": {"query": {"type": "creature", "attacking": true}}, "n_min": 1}, {"amount": {"query": {"type": "creature", "blocking": true}}, "n_min": 1}]}
	if _m("^you control a creature that fought this turn$", t) != null:
		return {"controls": {"type": "creature", "controller": "SOURCE_CONTROLLER", "has_fought": true}, "min": 1}
	## "there are twenty-five or more loyalty counters among Jaces you control"
	m = _m("^there are ([\\w-]+) or more (\\w+) counters among (\\w+)s you control$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _atleast({"expr": "COUNTERS_AMONG", "name": m.get_string(2), "among": {"permanent": true, "controller": "SOURCE_CONTROLLER", "subtype": _big(m.get_string(3))}}, OracleIr._num(m.get_string(1)))
	return {}

