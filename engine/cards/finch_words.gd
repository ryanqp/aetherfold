extends RefCounted
## Oracle text about differences ("the number of cards in your hand minus ..."), about what each player picks, and about things that happen
## instead of what the sentence before said. Asked by WrenWords after its own; what it writes is done by FinchEffects
## (abilities/finch_effects.gd).
## No class_name: preload it (WrenWords.FinchWords).

const RobinWords := preload("res://engine/cards/robin_words.gd")

## [text that shows it's there, what it's found by, the plainer words] (ExtraWords.said_plainly)
const TEXT_SAME := [
	["gets an additional +", "gets an additional (\\+\\d+/\\+\\d+) and gains", "gets $1 and gains"],
	["The player discards that card", "The player discards that card", "That player discards that card"],
	["number of +1/+1 counters on that creature", "You gain life equal to the number of \\+1/\\+1 counters on that creature\\.", "You gain life equal to the number of +1/+1 counters on it."],
	["If it comes up heads, counter", "Flip a coin\\. If it comes up heads, counter (target [^.]+? spell)\\. If it comes up tails, copy that spell and you may choose new targets for the copy\\.",
		"Flip for it and counter $1, or copy it."],
	["If the player does, put two time counters", "If the player does, put", "If they do, put"],
	["a nonartifact, non-Dragon creature", "nonartifact, non-Dragon creature", "nonartifact non-Dragon creature"],
	["if it targets one or more other permanents you control, create", "spell, if it targets one or more other permanents you control, create", "spell that targets one or more other permanents you control, create"],
	["it gets +4/-X until end of turn, where X is its toughness minus 1", "If target creature has toughness 5 or greater, it gets (\\+4/-4) until end of turn\\. Otherwise, it gets \\+4/-X until end of turn, where X is its toughness minus 1\\.",
		"Target creature gets $1 until end of turn, but its toughness stays at 1 or more."],
	["If you can't, sacrifice it, put a +1/+1 counter on enchanted", "If you can't, sacrifice it, put", "If you can't, sacrifice ~, put"],
	["Whenever one or more of your opponents are attacked", "one or more of your opponents are attacked", "a player attacks one of your opponents"],
	["If you do, it has affinity for artifacts", "If you do, it has affinity for artifacts", "It has affinity for artifacts"],
	["look at that player's hand and choose a card from it. T", "you may pay (\\S+)\\. If you do, look at that player's hand and choose a card from it\\. (?:The|That) player discards that card\\.",
		"you may pay $1. If you do, look at that player's hand to have them discard a card of your choice."],
	["Whenever you attack this turn, ~ deals damage equal to the number of attacking creatures", "Choose (target creature an opponent controls)\\. Whenever you attack this turn, ~ deals damage equal to the number of attacking creatures to that creature\\.",
		"Each attack of yours this turn makes ~ deal damage equal to the number of attacking creatures to $1."],
	["with a single target if that target is you", "Change the target of target spell with a single target if that target is you\\. The new target must be a player\\. X is twice the mana value of that spell\\.",
		"Change the target of target spell that targets only you to another player, where X is twice that spell's mana value."],
	["another legendary source that's not a commander", "legendary source that's not a commander", "legendary noncommander source"],
	["put a creature card with mana value X exiled with ~ onto", "Put a creature card with mana value X exiled with ~ onto the battlefield under your control", "Put a creature card with mana value exactly X exiled with ~ onto the battlefield under your control"],
	["other than the creature tapped this way", "other than the creature tapped this way", "other than enchanted creature"],
	["instead if you control", "(That creature gets -\\d+/-\\d+) instead if", "$1 until end of turn instead if"],
	["that's tapped and attacking for each", "(?i)create an? ([^.]+? creature token) that's tapped and attacking for each ([^.]+)\\.", "for each $2, create a $1 that's tapped and attacking."],
	["onto the battlefield face up. If you do", "onto the battlefield face up\\. If you do", "onto the battlefield. If you do"],
	["if able and up to one target creature can't attack", "if able and up to one target creature can't attack", "if able. Up to one target creature can't attack"],
	["half the creature's power", "half the creature's power", "half that creature's power"],
	["put an additional +1/+1 counter on it. This ability", "put an additional \\+1/\\+1 counter on it\\. This ability", "put a +1/+1 counter on it. This ability"],
	["of your choice, then destroy target creature of an opponent's choice", "Destroy target creature of your choice, then destroy target creature of", "Destroy target creature. Destroy target creature of"],
	["for each of them, create a tapped token that's a copy of it", "for each of them, create a tapped token that's a copy of it", "create a tapped token that's a copy of each of them"],
	["you control gains vigilance and gets", "each (\\w+), (\\w+), and (\\w+) you control gains (\\w+) and gets", "$1s, $2s, and $3s you control gain $4 and get"],
	["where X is that creature's power. If the sacrificed creature was", "(Sacrifice a creature\\. When you do, ~ deals X damage to any target), where X is that creature's power\\. If the sacrificed creature was a (\\w+), draw X cards\\.",
		"$1, where X is the sacrificed creature's power. If the sacrificed creature was a $2, draw cards equal to the sacrificed creature's power."],
	["nonland, nontoken permanents", "nonland, nontoken permanents", "nonland nontoken permanents"],
	["choose a color, then that player reveals", "choose a color, then that player reveals", "choose a color. That player reveals"],
	["from anywhere other than your hand or you cast a spell from anywhere", "Whenever a land you control enters from anywhere other than your hand or you cast a spell from anywhere other than your hand, ([^.\\n]+)\\.",
		"Whenever a land you control enters from anywhere other than your hand, $1.\nWhenever you cast a spell from anywhere other than your hand, $1."],
	["with power less than ~'s from", "with power less than ~'s from", "with power less than ~'s power from"],
	["exile the chosen creature. Otherwise", "exile the chosen creature\\. Otherwise,", "exile that creature. If you lose the flip,"],
	["prevent the next 6 damage this way instead", "prevent the next (\\d+) damage this way instead", "prevent the next $1 damage that would be dealt this turn to any number of targets, divided as you choose instead"],
	["can't be blocked this turn and has base power and toughness", "(That creature can't be blocked this turn) and has base", "$1. That creature has base"],
	["as though they had flash, and each creature you control enters", "(Until your next turn, )(you may cast creature spells as though they had flash), and each", "$1$2. $1each"],
	["madness cost was paid, instead create X of those tokens", "Create three tapped (2/2 black Zombie creature tokens) and you gain 3 life\\. If ~'s madness cost was paid, instead create X of those tokens and you gain X life\\.",
		"If ~'s madness cost wasn't paid, create three tapped $1. If ~'s madness cost wasn't paid, you gain 3 life. If ~'s madness cost was paid, create X tapped $1. If ~'s madness cost was paid, you gain X life."],
	["madness cost was paid, instead gain control of that creature", "Gain control of (target creature) if its toughness is 2 or less\\. If ~'s madness cost was paid, instead gain control of that creature if its toughness is X or less\\.",
		"Gain control of $1 if its toughness is 2 or less, or X or less with ~'s madness cost."],
	["Otherwise, create one of those tokens", "If you control an Eldrazi Spawn, create three (0/1 colorless Eldrazi Spawn creature token)s\\. They have (\"[^\"]+\") Otherwise, create one of those tokens\\.",
		"Create a $1 with $2 Two more of them if you controlled an Eldrazi Spawn."],
	["sacrifices a nontoken permanent or discards a permanent card", "Whenever an opponent sacrifices a nontoken permanent or discards a permanent card, ([^.]+)\\.",
		"Whenever an opponent sacrifices a nontoken permanent, $1.\nWhenever an opponent discards a permanent card, $1."],
	["and the next Spacecraft spell you cast this turn have undaunted", "the next artifact creature spell and the next Spacecraft spell you cast this turn have undaunted",
		"the next artifact creature spell you cast this turn has undaunted. The next Spacecraft spell you cast this turn has undaunted"],
	["damage to that player or planeswalker and 3 damage to that creature instead", "(~ deals 1 damage to target player or planeswalker and 1 damage to target creature that player or that planeswalker's controller controls\\.)\\n(?:Landfall — )?If (you had a land enter the battlefield under your control this turn), ~ deals 3 damage to that player or planeswalker and 3 damage to that creature instead\\.",
		"$1 Each of them is dealt 3 damage instead if $2."],
	["instead destroy all enchantments, then return all cards in your graveyard destroyed this way", "Destroy all enchantments\\.\\n(?:Threshold — )?If there are seven or more cards in your graveyard, instead destroy all enchantments, then return all cards in your graveyard destroyed this way to the battlefield\\.",
		"Destroy all enchantments, and with seven or more cards in your graveyard bring back your own."],
	["for five cards and exile the rest", "Search your library and graveyard for five cards and exile the rest\\. Put the chosen cards on top of your library in any order\\.", "Keep five cards of your library and graveyard as your library."],
	["gain control of all creatures the other controls", "You and target opponent each gain control of all creatures the other controls until end of turn\\. Untap those creatures\\. Those creatures gain haste until end of turn\\.",
		"You and target opponent swap all creatures until end of turn, untapped and with haste."],
	["Each of those creatures deals damage equal to its power to ~", "~ deals damage equal to its power divided as you choose among any number of target creatures\\. Each of those creatures deals damage equal to its power to ~\\.",
		"~ deals X damage divided as you choose among any number of target creatures, where X is ~'s power. Those hit back at ~."],
	["Reorder your graveyard at random", "Reorder your graveyard at random\\. An opponent chooses a card at random in your graveyard\\. If it's a creature card, put it onto the battlefield\\. Otherwise, exile it\\.",
		"A random card of your graveyard rises if it's a creature card, or is exiled."],
	["choose an artifact or land that player controls. Destroy the chosen", "for each opponent, choose an? (.+?) that player controls\\. Destroy the chosen permanents\\.", "destroy an $1 of each opponent, you choose."],
	["permanent they control at random and sacrifices it", "target opponent chooses a permanent they control at random and sacrifices it\\. If a nonland permanent is sacrificed this way, repeat this process\\.",
		"target opponent sacrifices permanents at random until a land goes."],
	["If a player does either, destroy ~", "any player may sacrifice two lands of their choice or have ~ deal 5 damage to that player\\. If a player does either, destroy ~\\.", "any player may give up two lands or 5 life to ~ to destroy it."],
	["Repeat this process until no one puts a card onto the battlefield", "Starting with you, each player may put a permanent card from their hand onto the battlefield\\. Repeat this process until no one puts a card onto the battlefield\\.",
		"Players take turns putting permanent cards from their hands onto the battlefield."],
	["All nontoken permanents of that type phase out", "that player chooses artifact, creature, land, or non-Aura enchantment\\. All nontoken permanents of that type phase out\\.", "that player phases out a kind of permanent."],
	["secretly chooses a creature they control and a creature they don't control", "Each player secretly chooses a creature they control and a creature they don't control\\. Then those choices are revealed\\. Destroy each creature chosen this way\\.",
		"Each player secretly dooms a creature they control and one they don't."],
	["unless its controller has you draw a card", "For each opponent, choose up to one target creature that player controls, then return that creature to its owner's hand unless its controller has you draw a card\\.",
		"Return up to one target creature an opponent controls to its owner's hand unless its controller has you draw a card."],
	["Target opponent chooses a number. You may have that player lose", "Target opponent chooses a number\\. You may have that player lose that much life\\. If you don't, that player sacrifices all but that many permanents of their choice\\.",
		"Target opponent names a number: it's the life they lose or the permanents they keep, you choose."],
	["You may cast it this turn. If that spell would be put into your graveyard", "Surveil 2, then choose an instant or sorcery card in your graveyard\\. You may cast it this turn\\. If that spell would be put into your graveyard, exile it instead\\.",
		"Surveil 2. You may cast an instant or sorcery card of your choice in your graveyard this turn, then it's exiled."],
	["that player returns those cards to their hand", "(Target player) exiles all cards from their hand face down\\. At the beginning of the end step of that player's next turn, that player returns those cards to their hand\\.",
		"$1's hand is exiled face down until the end step of their next turn."],
	["and cast that card without paying its mana cost. Then shuffle", "Search your library for (an? [^.]+? card(?: with [^.]+?)?) and cast that card without paying its mana cost\\. Then shuffle\\.", "You may cast $1 from your library without paying its mana cost, then shuffle."],
	["cards revealed this way into their graveyard. X can't be 0", "until they reveal X land cards, then puts all cards revealed this way into their graveyard\\. X can't be 0\\.", "until they reveal X land cards, then puts all cards revealed this way into their graveyard.\nX can't be 0."],
	["creates a 2/2 green Bear creature token for each card they revealed", "Each player may reveal any number of creature cards from their hand\\. Then each player creates an? ([^.]+? creature token) for each card they revealed this way\\.",
		"Each player reveals creature cards from their hand, each worth a $1."],
	["for each one they gained control of this way", "Draw a card for each one they gained control of this way", "Draw as many cards as they gained control of"],
	["remove a loyalty counter from each of any number", "Remove an? (\\w+) counter from each of any number of permanents you control\\. Exile that many cards from the top of your library\\.",
		"Take a $1 counter off any of your permanents, exiling a card from the top of your library for each."],
	["remove a lore counter from each of any number of Sagas", "you may remove an? (\\w+) counter from each of any number of (Sagas) you control\\. Put a \\+1/\\+1 counter on ~ for each \\w+ counter removed this way\\.",
		"take a $1 counter off any of your $2, putting a +1/+1 counter on ~ for each."],

	["chooses up to five permanents they control. All permanents other than ~", "starting with you, each player chooses up to (\\w+) permanents they control\\. All permanents other than ~ that weren't chosen this way phase out\\.",
		"each player keeps up to $1 permanents, and all others but ~ phase out."],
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


## The params of the last effect when it's of that kind, else {}.
static func _last(r: OracleIr, kind: String) -> Dictionary:
	return r._effects[-1]["params"] if not r._effects.is_empty() and str(r._effects[-1]["kind"]) == kind else {}


## The number of the last target that's a permanent, -1 when there is none.
static func _it(r: OracleIr) -> int:
	return int(r._last_slot(range(r._targets.size()), ["PERMANENT"]))


## A target found by those words: its slot, -1 when they aren't read.
static func _aim(r: OracleIr, words: String) -> int:
	var t0 := r._targets.size()
	if r._target(words) < 0 or r._targets.size() != t0 + 1:
		r._targets.resize(t0)
		return -1
	return t0


## Effects read on their own, as part of what `r` is reading: [] when they aren't, or when they'd need targets of their own.
static func _inner(r: OracleIr, text: String, about_player: bool = false) -> Array:
	var one := OracleIr.new()
	r._context_to(one)
	one._player_event = one._player_event or about_player
	return one._effects if one._read_effects(text) and one._targets.is_empty() and not one._effects.is_empty() and not OracleIr.has_note({"e": one._effects}) else []


## What a sentence says, done only while `cond` holds.
static func _when(r: OracleIr, from: int, cond: Dictionary) -> bool:
	if cond.is_empty() or r._effects.size() <= from:
		return false
	for fx in r._effects.slice(from):
		OracleIr.LateWords._when(fx, cond)
	return true


static func _said(r: OracleIr, text: String, cond: Dictionary = {}) -> bool:
	var at := r._effects.size()
	return r._clause(text) and r._effects.size() > at and (cond.is_empty() or _when(r, at, cond))


## A line read as a plainer one, [] when that isn't one whole ability.
static func _plain(def: CardDefinition, text: String) -> Array:
	var got := OracleIr._read_clean(def, text)
	return got if got.size() == 1 and not OracleIr.has_note(got) else []


static func _as_enters(effects: Array) -> Dictionary:
	return {"kind": "TRIGGERED", "costs": [], "targets": [], "restrictions": [], "trigger": {"on": "AS_ENTERS"}, "effects": effects}


static func sentence(r: OracleIr, s: String) -> bool:
	return _whole(r, s) or _pairs(r, s) or _aims(r, s) or _events(r, s) or _short(r, s) or RobinWords.sentence(r, s)


# --- Sentences TEXT_SAME made one of several ------------------------------------------------------------------------------------

static func _whole(r: OracleIr, s: String) -> bool:
	## "Flip a coin. If it comes up heads, counter target instant or sorcery spell. If it comes up tails, copy that spell ..."
	var m := _m("^flip for it and counter (target .+? spell), or copy it$", s)
	if m != null:
		if not _add(r, "SIDE_UP", {"link": "side_1"}) or not _said(r, "counter " + m.get_string(1)) or _last(r, "COUNTER_SPELL").is_empty():
			return false
		_last(r, "COUNTER_SPELL")["if_link"] = "side_1"
		return _add(r, "COPY_ENTRY", {"of": {"target": int(_last(r, "COUNTER_SPELL")["target"])}, "if_not_link": "side_1"})
	## "If you control an Eldrazi Spawn, create three ... tokens. ... Otherwise, create one of those tokens."
	m = _m("^two more of them if you controlled an? (.+)$", s)
	if m != null and not _last(r, "CREATE_TOKEN").is_empty():
		var have := _things(r, m.get_string(1))
		if have.is_empty():
			return false
		_last(r, "CREATE_TOKEN")["count"] = {"expr": "IF_HERE", "query": have.merged({"controller": "SOURCE_CONTROLLER"}), "yes": 3, "no": 1}
		return true
	## "Landfall — If you had a land enter the battlefield under your control this turn, ~ deals 3 damage to that player ... instead."
	m = _m("^each of them is dealt (\\d+) damage instead if (.+)$", s)
	if m != null:
		var cond := r._condition(m.get_string(2))
		var was := r._effects.size()
		if cond.is_empty() or was == 0 or not r._effects.all(func(f: Dictionary) -> bool: return str(f["kind"]) == "DEAL_DAMAGE"):
			return false
		for i in was:
			var more: Dictionary = r._effects[i].duplicate(true)
			more["params"]["n"] = int(m.get_string(1))
			OracleIr.LateWords._when(r._effects[i], {"not": cond.duplicate(true)})
			OracleIr.LateWords._when(more, cond.duplicate(true))
			r._effects.append(more)
		return true
	m = _m("^destroy all enchantments, and with (\\w+) or more cards in your graveyard bring back your own$", s)
	if m != null:
		return _add(r, "NOTE_AMOUNT", {"key": "yard", "n": {"query": {"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER"}}}) \
			and _add(r, "DESTROY_ALL", {"query": {"type": "enchantment"}, "tally": "finch_gone"}) \
			and _add(r, "ALL_FALLEN", {"key": "finch_gone", "query": {}, "yours": true, "if_cond": {"done": {"expr": "NOTED", "key": "yard"}, "min": OracleIr._num(m.get_string(1))}})
	m = _m("^keep (\\w+) cards of your library and graveyard as your library$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _add(r, "DOOM_PILE", {"n": OracleIr._num(m.get_string(1))})
	m = _m("^you and (target opponent) swap all creatures until end of turn, untapped and with haste$", s)
	if m != null:
		var foe := _aim(r, m.get_string(1))
		return foe >= 0 and _add(r, "TWIST", {"target": foe})
	if _m("^those hit back at ~$", s) != null and not _last(r, "DAMAGE_DIVIDED").is_empty():
		return _add(r, "HIT_BACK", {})
	if _m("^a random card of your graveyard rises if it's a creature card, or is exiled$", s) != null:
		return _add(r, "YARD_LOTTERY", {})
	m = _m("^destroy an? (.+?) of each opponent, you choose$", s)
	if m != null:
		var kind := _things(r, m.get_string(1))
		return not kind.is_empty() and OracleIr.words_known(kind) and _add(r, "ONE_OF_EACH_FOE", {"query": kind})
	m = _m("^(target opponent) sacrifices permanents at random until a land goes$", s)
	if m != null:
		var sad := _aim(r, m.get_string(1))
		return sad >= 0 and _add(r, "RANDOM_SACS", {"target": sad})
	if _m("^any player may give up two lands or 5 life to ~ to destroy it$", s) != null:
		return _add(r, "EITHER_TOLL", {})
	if _m("^players take turns putting permanent cards from their hands onto the battlefield$", s) != null:
		return _add(r, "EUREKA", {})
	if _m("^that player phases out a kind of permanent$", s) != null:
		return _add(r, "PHASE_KIND", {"who": "TRIGGER_PLAYER"})
	if _m("^each player secretly dooms a creature they control and one they don't$", s) != null:
		return _add(r, "DOOM_TWO", {})
	## "... return that creature to its owner's hand unless its controller has you draw a card."
	m = _m("^return ((?:up to one )?target .+?) to its owner's hand unless its controller has you draw a card$", s)
	if m != null:
		var goes := _aim(r, m.get_string(1))
		return goes >= 0 and _add(r, "LET_DRAW", {"target": goes, "link": "let_1"}) and _add(r, "MOVE_ZONE", {"target": goes, "to": "HAND", "if_not_link": "let_1"})
	m = _m("^(target opponent) names a number: it's the life they lose or the permanents they keep, you choose$", s)
	if m != null:
		var who := _aim(r, m.get_string(1))
		return who >= 0 and _add(r, "DAMNATION", {"target": who})
	m = _m("^you may cast an? (.+?) card of your choice in your graveyard this turn, then it's exiled$", s)
	if m != null:
		var like := _cards(r, m.get_string(1))
		if like.is_empty():
			return false
		var card := r._add_target("CARD_IN_ZONE", like.merged({"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER"}))
		r._targets[card].merge({"chosen": true, "optional": true})
		return _add(r, "CHOOSE_YARD", {"slot": card, "query": like}) and _add(r, "ZONE_PLAY", {"spec": {"zone": "GRAVEYARD", "lands": {}, "spells": [{}], "exile": true}, "who": "CONTROLLER", "target": card})
	m = _m("^(target player)'s hand is exiled face down until the end step of their next turn$", s)
	if m != null:
		var bare := _aim(r, m.get_string(1))
		return bare >= 0 and _add(r, "HAND_AWAY", {"target": bare}) and _add(r, "LATER", {"step": "END", "who": "TARGET_%d" % bare, "ability":
			{"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "restrictions": [], "effects": [{"kind": "HAND_HOME", "params": {}}]}})
	m = _m("^you may cast an? (.+?) card(?: (with .+?))? from your library without paying its mana cost, then shuffle$", s)
	if m != null:
		var finds := _inner(r, "search your library for a %s card%s, reveal it, put it into your hand, then shuffle" % [m.get_string(1), " " + m.get_string(2) if m.get_string(2) != "" else ""])
		var hunt: Dictionary = finds[0]["params"].get("filter", {}) if finds.size() == 1 and str(finds[0]["kind"]) == "SEARCH_LIBRARY" else {}
		return not hunt.is_empty() and OracleIr.words_known(hunt) and _add(r, "FIND_IN", {"who": "CONTROLLER", "filter": hunt}) and _add(r, "CAST_EXILED", {"cards": "LOOKED"}) \
			and _add(r, "SHUFFLE_OF", {"who": "CONTROLLER"})
	m = _m("^each player reveals creature cards from their hand, each worth an? (.+? token)$", s)
	if m != null:
		var one := _inner(r, "create a " + m.get_string(1))
		return one.size() == 1 and str(one[0]["kind"]) == "CREATE_TOKEN" and (one[0]["params"] as Dictionary).has("spec") \
			and _add(r, "SUMMONS", {"query": {"type": "creature"}, "spec": one[0]["params"]["spec"]})
	m = _m("^take a (\\w+) counter off any of your (\\w+), (exiling a card from the top of your library|putting a \\+1/\\+1 counter on ~) for each$", s)
	if m != null:
		var off := _things(r, m.get_string(2))
		if off.is_empty() or not _add(r, "SKIM", {"name": m.get_string(1).to_lower(), "query": off, "key": "skimmed"}):
			return false
		return _add(r, "EXILE_TOP", {"n": {"expr": "NOTED", "key": "skimmed"}, "link": true}) if m.get_string(3).begins_with("exiling") \
			else _add(r, "PUT_COUNTER", {"self": true, "name": "+1/+1", "n": {"expr": "NOTED", "key": "skimmed"}})
	m = _m("^each player keeps up to (\\w+) permanents, and all others but ~ phase out$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return _add(r, "KEEP_SOME", {"who": "EACH_PLAYER", "query": {"permanent": true, "other": true}, "n": OracleIr._num(m.get_string(1)), "up_to": true, "then": "PHASE_OUT"})
	## "Gain control of target creature if its toughness is 2 or less. If ~'s madness cost was paid, instead ... if its toughness is X or less."
	m = _m("^gain control of (target .+?) if its toughness is (\\d+) or less, or x or less with ~'s madness cost$", s)
	if m != null:
		var fold := _aim(r, m.get_string(1))
		return fold >= 0 and _add(r, "GAIN_CONTROL", {"target": fold, "duration": "", "if_cond": {"done": {"expr": "MINUS", "of": [{"expr": "TARGET_TOUGH", "target": fold},
			{"expr": "MODE_X", "mode": "madness", "else": int(m.get_string(2))}]}, "min": 0, "max": 0}})
	return false


# --- Two sentences, or one about what the one before did ------------------------------------------------------------------------

static func _pairs(r: OracleIr, s: String) -> bool:
	## "Destroy target creature. ... Return each card put into a graveyard this way to the battlefield under your control."
	if _m("^return each card put into a graveyard this way to the battlefield under your control$", s) != null and not r._effects.is_empty() \
			and r._effects.all(func(f: Dictionary) -> bool: return str(f["kind"]) in ["DESTROY", "DESTROY_ALL"]):
		for f in r._effects:
			f["params"]["tally"] = "finch_gone"
		return _add(r, "ALL_FALLEN", {"key": "finch_gone", "query": {}})
	## "Destroy up to three target creatures and/or other planeswalkers."
	var m := _m("^(.*target creatures and/or )other (planeswalkers)$", s)
	if m != null:
		var t0 := r._targets.size()
		if not _said(r, m.get_string(1) + m.get_string(2)):
			return false
		for t in r._targets.slice(t0):
			t["query"] = {"any": [{"type": "creature"}, {"type": "planeswalker", "other": true}]}
		return true
	## "Up to two target creatures each get +2/+2 until end of turn. If ..., those creatures also gain lifelink until end of turn."
	m = _m("^those creatures (?:also )?gain ([a-z ]+) until end of turn$", s)
	if m != null:
		var words := r._keywords(m.get_string(1))
		var slots: Array = []
		for f in r._effects:
			if str(f["kind"]) == "PUMP" and f["params"].get("target") is int and not slots.has(f["params"]["target"]):
				slots.append(f["params"]["target"])
		if words.is_empty() or slots.is_empty():
			return false
		for t in slots:
			_add(r, "PUMP", {"target": t, "power": 0, "toughness": 0, "keywords": words, "duration": "END_OF_TURN"})
		return true
	if _m("^goad each creature that had counters put on it this way$", s) != null and not _last(r, "AS_PLAYERS").is_empty():
		return _add(r, "GOAD_THOSE", {})
	m = _m("^other (.+?s and .+?s you control get \\S+ until end of turn)$", s)
	if m != null and _said(r, m.get_string(1)) and _last(r, "PUMP").get("each") is Dictionary:
		_last(r, "PUMP")["each"]["other"] = true
		return true
	## "Return the top creature card of your graveyard to the battlefield. That creature gains haste until end of turn. ..."
	m = _m("^that creature gains ([a-z ]+) until end of turn$", s)
	if m != null and str(_last(r, "TAKE_CARDS").get("to", "")) == "BATTLEFIELD":
		var has := r._keywords(m.get_string(1))
		return not has.is_empty() and _add(r, "PUMP", {"moved": true, "power": 0, "toughness": 0, "keywords": has, "duration": "END_OF_TURN"})
	if _m("^it has affinity for artifacts$", s) != null and not _last(r, "PERMIT").is_empty():
		return _add(r, "LEND_THOSE", {"texts": ["affinity for artifacts"]})
	if _m("^exile it at the beginning of the next end step$", s) != null and bool(_last(r, "PUMP").get("moved", false)) and str(r._effects[0]["kind"]) == "TAKE_CARDS":
		return _add(r, "DELAY", {"step": "END", "whose": "ANY", "action": "EXILE", "ref": "LAST_MOVED"})
	## "Target creature's controller reveals a card at random from their hand. ~ deals damage to that creature and that player equal to the
	## revealed card's mana value."
	m = _m("^(target creature)'s controller reveals a card at random from their hand$", s)
	if m != null:
		var hit := _aim(r, m.get_string(1))
		return hit >= 0 and _add(r, "SHOW", {"tally": "shown", "reveal": true, "from": "RANDOM_HAND", "who": "CONTROLLER_OF_TARGET_%d" % hit, "n": 1})
	if _m("^~ deals damage to that creature and that player equal to the revealed card's mana value$", s) != null and str(_last(r, "SHOW").get("from", "")) == "RANDOM_HAND":
		var n := {"expr": "TALLY", "key": "shown", "stat": "mana value"}
		var who := str(_last(r, "SHOW")["who"])
		return _add(r, "DEAL_DAMAGE", {"n": n, "target": _it(r)}) and _add(r, "DEAL_DAMAGE", {"n": n.duplicate(), "who": who})
	## "Choose a creature card with mana value 1 in your graveyard, then do the same for creature cards with mana value 2 and 3. Return those cards to
	## the battlefield."
	m = _m("^choose a (\\w+) card with mana value (\\d+) in your graveyard, then do the same for \\1 cards with mana value (\\d+) and (\\d+)$", s)
	if m != null:
		var kinds: Array = []
		for i in [2, 3, 4]:
			kinds.append({"q": _cards(r, m.get_string(1)).merged({"mv": int(m.get_string(i))}), "label": "a %s card with mana value %s" % [m.get_string(1), m.get_string(i)]})
		return _add(r, "PICK_BY", {"from": "GRAVEYARD", "kinds": kinds, "to": "BATTLEFIELD", "must": true})
	if _m("^return those cards to the battlefield$", s) != null and str(_last(r, "PICK_BY").get("to", "")) == "BATTLEFIELD":
		return true
	m = _m("^draw as many cards as they gained control of$", s)
	if m != null and _last(r, "GAIN_CONTROL").get("target") is int and str(_last(r, "GAIN_CONTROL").get("who", "")).begins_with("TARGET_"):
		var given := _last(r, "GAIN_CONTROL")
		return _add(r, "DRAW", {"n": {"expr": "NOW_THEIRS", "target": int(str(given["who"]).trim_prefix("TARGET_")), "from": int(given["target"])}})
	## "Put the bottom card of your library into your graveyard. If it's a creature card with power less than or equal to ~'s power, put it onto the
	## battlefield."
	if _m("^put the bottom card of your library into your graveyard$", s) != null:
		return _add(r, "BOTTOM_BINNED", {"who": "CONTROLLER", "tally": "finch_bottom"})
	m = _m("^if it's an? (\\w+) card with power less than or equal to ~'s power, put it onto the battlefield$", s)
	if m != null and not _last(r, "BOTTOM_BINNED").is_empty():
		_last(r, "BOTTOM_BINNED")["tally"] = "finch_bottom"
		return _add(r, "ALL_FALLEN", {"key": "finch_bottom", "yours": true, "query": _cards(r, m.get_string(1)).merged({"limits": {"power_max": {"expr": "SELF_POWER"}}})})
	## "If you can't, sacrifice it, put a +1/+1 counter on enchanted creature, and that creature gains flying."
	m = _m("^(if you can't, )?sacrifice ~, put an? (\\S+) counter on enchanted creature, and that creature gains (\\w+)$", s)
	if m != null and not _last(r, "REMOVE_COUNTERS").is_empty():
		var link := {}
		if m.get_string(1) != "":
			var off := _last(r, "REMOVE_COUNTERS")
			off["did_link"] = str(off.get("did_link", "did_finch"))
			link = {"if_not_link": off["did_link"]}
		var flies := r._keywords(m.get_string(3))
		return not flies.is_empty() and _add(r, "PUT_COUNTER", {"attached": true, "name": m.get_string(2), "n": 1}.merged(link)) \
			and _add(r, "PUMP", {"attached": true, "power": 0, "toughness": 0, "keywords": flies, "duration": "PERMANENT"}.merged(link)) and _add(r, "SACRIFICE", {"self": true}.merged(link))
	## "~ deals damage to each opponent who controls more lands than you equal to the difference. Then create a number of Treasure tokens equal to the
	## damage dealt this way."
	if _m("^~ deals damage to each opponent who controls more lands than you equal to the difference$", s) != null:
		return _add(r, "LAND_GAP", {"key": "gap"})
	m = _m("^create a number of (\\w+) tokens equal to the damage dealt this way$", s)
	if m != null and not _last(r, "LAND_GAP").is_empty():
		var coin := _inner(r, "create a %s token" % m.get_string(1))
		if coin.size() != 1 or str(coin[0]["kind"]) != "CREATE_TOKEN":
			return false
		coin[0]["params"]["count"] = {"expr": "NOTED", "key": "gap"}
		r._effects.append(coin[0])
		return true
	## "Choose a nonbasic land type. Each land you control of that type becomes a copy of target creature you control until end of turn and gains
	## haste until end of turn."
	if _m("^choose a nonbasic land type$", s) != null:
		return _add(r, "CHOOSE_LAND_KIND", {})
	m = _m("^each land you control of that type becomes a copy of (target .+?) until end of turn and gains (\\w+) until end of turn$", s)
	if m != null and not r._effects.is_empty() and str(r._effects[-1]["kind"]) == "CHOOSE_LAND_KIND":
		var model := _aim(r, m.get_string(1))
		var swift := r._keywords(m.get_string(2))
		return model >= 0 and not swift.is_empty() and _add(r, "COPY_PERMANENT", {"each": {"picked": true}, "of": model, "duration": "END_OF_TURN"}) \
			and _add(r, "PUMP", {"each": {"picked": true}, "power": 0, "toughness": 0, "keywords": swift, "duration": "END_OF_TURN"})
	## "You may reveal your hand. If cards with at least six different mana values are revealed this way, that player loses the game."
	if _m("^you may reveal your hand$", s) != null and str(r._event_on) == "DEALS_DAMAGE":
		return _add(r, "MAY", {"link": "bared", "prompt": "Reveal your hand?"}) and _add(r, "SHOW_HAND", {"who": "CONTROLLER", "if_link": "bared"})
	if _m("^those spells gain wither$", s) != null and str(r._event_on) == "SPELL_CAST":
		return _add(r, "SPELLS_WITHER", {})
	## "... copy it, then exile the spell you cast with four time counters on it. If it doesn't have suspend, it gains suspend."
	m = _m("^exile the spell you cast with (\\w+) time counters on it$", s)
	if m != null and str(r._event_on) == "SPELL_CAST" and OracleIr._num(m.get_string(1)) > 0:
		return _add(r, "SHELVE_SPELL", {"n": OracleIr._num(m.get_string(1))})
	if _m("^if it doesn't have suspend, it gains suspend$", s) != null and not _last(r, "SHELVE_SPELL").is_empty():
		return true
	## "Whenever ~ blocks a creature, you may return ~ to its owner's hand. If you do, you may put a creature card from your hand onto the battlefield
	## blocking that creature."
	m = _m("^you may put an? (\\w+) card from your hand onto the battlefield blocking that creature$", s)
	if m != null:
		var steps := _cards(r, m.get_string(1))
		return not steps.is_empty() and _add(r, "PUT_FROM_HAND", {"query": steps, "optional": true, "tapped": false}) and _add(r, "BLOCKS_IN", {})
	## "You and the controller of those creatures each draw a card."
	if _m("^you and the controller of those creatures each draw a card$", s) != null and str(r._event_on) == "SOURCE_DAMAGE":
		return _add(r, "DRAW", {"n": 1}) and _add(r, "DRAW", {"n": 1, "who": "DEALER_SEAT"})
	## "Clash with an opponent. ... Otherwise, that player gains control of enchanted creature."
	if _m("^(?:otherwise, )?that player gains control of enchanted creature$", s) != null and r._coin_link.begins_with("clash_"):
		return _add(r, "GIVE_CONTROL", {"attached": true, "who": "CLASHED", "duration": "", "if_not_link": r._coin_link})
	## "Counter target spell. Clash with an opponent. If you win, at the beginning of your next main phase, you may add an amount of {C} ..."
	## (the reader took off "If you win" and ties what's left to the clash)
	m = _m("^at the beginning of your next main phase, (.+)$", s)
	if m != null and not _last(r, "CLASH").is_empty():
		var at := r._effects.size()
		if not _said(r, m.get_string(1)) or OracleIr.has_note({"e": r._effects.slice(at)}):
			return false
		var then: Array = r._effects.slice(at)
		r._effects.resize(at)
		return _add(r, "LATER", {"step": "MAIN", "whose": "YOURS", "ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "restrictions": [],
			"targets": r._targets.duplicate(true), "effects": then}})
	if _m("^they gain haste until end of turn$", s) != null and not _last(r, "FLOCKS").is_empty():
		return _add(r, "PUMP", {"created": true, "keywords": ["Haste"], "duration": "END_OF_TURN"})
	return false


# --- With targets ---------------------------------------------------------------------------------------------------------------

static func _aims(r: OracleIr, s: String) -> bool:
	var m := _m("^each attack of yours this turn makes ~ deal damage equal to the number of attacking creatures to (target .+)$", s)
	if m != null:
		var marked := _aim(r, m.get_string(1))
		return marked >= 0 and _add(r, "PUMP", {"target": marked, "power": 0, "toughness": 0, "keywords": [], "watch": true, "grant_text": "Whenever you attack, @ deals X damage to ~, where X is the number of attacking creatures.", "duration": "END_OF_TURN"})
	if _m("^change the target of target spell that targets only you to another player, where x is twice that spell's mana value$", s) != null:
		var aimed := r._add_target("SPELL_ON_STACK", {"aim": {"single": true, "only": ["YOU"]}, "limits": {"mv": {"expr": "HALF_X"}}})
		return _add(r, "RETARGET", {"change": true, "must": "PLAYER", "of": {"target": aimed}})
	m = _m("^~ deals x damage to (target opponent|target player), where x is (.+) minus the number of cards in (?:that player's|their) hand$", s)
	if m != null:
		var more: Variant = r._amount_phrase(m.get_string(2))
		var hurts := _aim(r, m.get_string(1)) if more is Dictionary and OracleIr.words_known(more) else -1
		return hurts >= 0 and _add(r, "DEAL_DAMAGE", {"target": hurts, "n": {"expr": "MINUS", "of": [more, {"expr": "OF_SEAT", "who": "TARGET_%d" % hurts, "n": {"query": {"zone": "HAND"}}}]}})
	m = _m("^(target player) adds (?:that much|x) (\\{\\w\\})$", s)
	if m != null:
		var rich := _aim(r, m.get_string(1))
		return rich >= 0 and _add(r, "ADD_MANA", {"mana": m.get_string(2), "same_times": {"expr": "X"}, "who": "TARGET_%d" % rich})
	## "Choose target creature. If a spell or ability that targets that creature would cause a source to deal damage to that creature this turn,
	## prevent that damage."
	if _m("^if a spell or ability that targets that creature would cause a source to deal damage to that creature this turn, prevent that damage$", s) != null and _it(r) >= 0:
		return _add(r, "SHIELD", {"from": {}, "to": {"target": _it(r)}, "aimed": true})
	if _m("^prevent all damage that would be dealt to you this turn by a source of your choice that shares a color with the mana spent on this activation cost$", s) != null:
		return _add(r, "SHIELD", {"from": {"pick": true, "q": {"paid_hue": true}}, "to": {"player": "YOU"}})
	## "Choose target permanent you control. Draw a card, then another player of your choice may gain control of that permanent."
	if _m("^another player of your choice may gain control of that permanent$", s) != null and r._targets.size() > 0:
		return _add(r, "OFFER_IT", {"target": r._targets.size() - 1})
	m = _m("^tap all creatures blocking (target .+)$", s)
	if m != null:
		var hit := _aim(r, m.get_string(1))
		return hit >= 0 and _add(r, "TAP_FOES", {"target": hit})
	if _m("^prevent all combat damage that would be dealt this turn by that creature and each creature blocking it$", s) != null and not _last(r, "TAP_FOES").is_empty():
		var by: int = _last(r, "TAP_FOES")["target"]
		r._effects.insert(r._effects.size() - 1, {"kind": "QUIET", "params": {"target": by}})
		return true
	## "Target creature gets +4/-4 if its toughness is 5 or greater, otherwise +4/-X, where X is its toughness minus 1."
	m = _m("^target creature gets \\+(\\d+)/-(\\d+) until end of turn, but its toughness stays at 1 or more$", s)
	if m != null:
		var raging := _aim(r, "target creature")
		return raging >= 0 and _add(r, "PUMP", {"target": raging, "power": int(m.get_string(1)), "toughness": {"expr": "LEAVE_ONE", "target": raging, "most": int(m.get_string(2)), "mult": -1, "now": true},
			"keywords": [], "duration": "END_OF_TURN"})
	m = _m("^(return target permanent to its owner's hand) if that permanent shares a color with the most common color among all permanents or a color tied for most common$", s)
	if m != null:
		return _said(r, m.get_string(1), {"done": {"expr": "COMMON_COLOR", "target": r._targets.size()}, "min": 1})
	## "Target creature you control and up to one other target legendary creature you control each deal damage equal to their power to target creature
	## you don't control."
	m = _m("^(target .+?) and up to one (other target .+?) each deal damage equal to their power to (target .+)$", s)
	if m != null:
		var a := _aim(r, m.get_string(1))
		var b := _aim(r, "another" + m.get_string(2).substr(5)) if a >= 0 else -1
		var c := _aim(r, m.get_string(3)) if b >= 0 else -1
		if c < 0:
			return false
		r._targets[b]["optional"] = true
		return _add(r, "BITE", {"by": {"target": a}, "to": [{"target": c}]}) and _add(r, "BITE", {"by": {"target": b}, "to": [{"target": c}]})
	## "Until end of turn, target creature you control has base power and toughness X/X and becomes a Giant in addition to its other types."
	m = _m("^until end of turn, (target .+?) has base power and toughness (\\S+) and becomes an? (\\w+) in addition to its other types$", s)
	if m != null and SubtypeDb.is_creature_type(m.get_string(3)):
		if not _said(r, "until end of turn, %s has base power and toughness %s" % [m.get_string(1), m.get_string(2)]) or _last(r, "PUMP").is_empty():
			return false
		_last(r, "PUMP")["change"] = {"creature_add": [SubtypeDb.canonical(m.get_string(3))]}
		return true
	m = _m("^(target .+?) becomes a creature in addition to its other types and has base power and base toughness each equal to its mana value$", s)
	if m != null:
		var wakes := _aim(r, m.get_string(1))
		return wakes >= 0 and _add(r, "BECOME_CREATURE", {"target": wakes, "own_mv": true, "duration": "PERMANENT"})
	## "Choose target nonland permanent you control and up to two target nonland permanents you don't control. Destroy one of them at random."
	m = _m("^choose (target .+?) and (up to two target .+)$", s)
	if m != null and r._effects.is_empty():
		if _aim(r, m.get_string(1)) < 0:
			return false
		var group := m.get_string(2)
		for i in 2:
			var one := _aim(r, "target " + group.trim_prefix("up to two target ").replace("permanents", "permanent").replace("creatures", "creature").replace("artifacts", "artifact"))
			if one < 0:
				return false
			r._targets[one]["optional"] = true
		return _add(r, "ONE_AT_RANDOM", {"slots": range(r._targets.size()), "n": 1, "act": "NOTHING_YET"})
	if _m("^destroy one of them at random$", s) != null and str(_last(r, "ONE_AT_RANDOM").get("act", "")) == "NOTHING_YET":
		_last(r, "ONE_AT_RANDOM")["act"] = "DESTROY"
		return true
	## "Exile target nontoken creature you own and the top two cards of your library in a face-down pile, shuffle that pile, then cloak those cards.
	## They enter tapped."
	m = _m("^exile (target .+?) and the top (\\w+) cards of your library in a face-down pile, shuffle that pile, then cloak those cards$", s)
	if m != null and OracleIr._num(m.get_string(2)) > 0:
		var hides := _aim(r, m.get_string(1))
		return hides >= 0 and _add(r, "PILE_CLOAK", {"target": hides, "n": OracleIr._num(m.get_string(2))})
	if _m("^they enter tapped$", s) != null and not _last(r, "PILE_CLOAK").is_empty():
		return true
	## "The next X damage that would be dealt to target creature, planeswalker, or player this turn is dealt to another target creature,
	## planeswalker, or player instead."
	m = _m("^the next (\\w+) damage that would be dealt to target creature, planeswalker, or player this turn is dealt to another target creature, planeswalker, or player instead$", s)
	if m != null:
		var from := r._add_target("ANY_TARGET", {"no_battle": true})
		var to := r._add_target("ANY_TARGET", {"no_battle": true})
		return _add(r, "SHIELD", {"n": r._amt(m.get_string(1)), "from": {}, "to": {"target": from}, "move": {"target": to}})
	m = _m("^target creature attacks or blocks this combat if able$", s)
	if m != null:
		var goes := _aim(r, "target creature")
		return goes >= 0 and _add(r, "PUMP", {"target": goes, "power": 0, "toughness": 0, "keywords": ["Must attack", "Must block"], "duration": "END_OF_COMBAT"})
	m = _m("^up to one target creature attacks or blocks this combat if able$", s)
	if m != null:
		var may := _aim(r, "target creature")
		if may < 0:
			return false
		r._targets[may]["optional"] = true
		return _add(r, "PUMP", {"target": may, "power": 0, "toughness": 0, "keywords": ["Must attack", "Must block"], "duration": "END_OF_COMBAT"})
	## "Exile ~ or up to one target creature." (without a target it's ~ that goes)
	m = _m("^exile ~ or up to one (target creature)$", s)
	if m != null:
		var gone := _aim(r, m.get_string(1))
		if gone < 0:
			return false
		r._targets[gone]["optional"] = true
		return _add(r, "MOVE_ZONE", {"target": gone, "to": "EXILE"}) and _add(r, "MOVE_ALL", {"query": {"self": true}, "to": "EXILE", "if_cond": {"done": {"expr": "NO_AIM", "target": gone}, "min": 1}})
	return false


# --- About an event -------------------------------------------------------------------------------------------------------------

static func _events(r: OracleIr, s: String) -> bool:
	var on := str(r._event_on)
	var m := _m("^that spell deals (damage .+)$", s)
	if m != null and on == "SPELL_CAST" and not r._is_spell:
		if not _said(r, "~ deals " + m.get_string(1)) or _last(r, "DEAL_DAMAGE").is_empty():
			return false
		_last(r, "DEAL_DAMAGE")["from_trigger_object"] = true
		return true
	if _m("^create a token that's a copy of one of those permanents$", s) != null and on == "SPELL_CAST":
		return _add(r, "COPY_AIMED", {"query": {"permanent": true, "controller": "SOURCE_CONTROLLER", "other": true}})
	if _m("^counter that spell if it has the same mana value as the revealed card$", s) != null and on == "SPELL_CAST":
		return _add(r, "COUNTER_SPELL", {"trigger_spell": true, "if_cond": {"done": {"expr": "SAME_MV_SHOWN"}, "min": 1}})
	m = _m("^put an? (\\S+) counter on each of up to x (target creatures), where x is the number of (nonland )?cards milled this way$", s)
	if m != null and on == "MILLED":
		var pals := _aim(r, "target creature")
		if pals < 0:
			return false
		r._targets[pals].merge({"optional": true, "times": {"expr": "EVENT_AMOUNT"}})
		return _add(r, "PUT_COUNTER", {"target": pals, "each_target": pals, "name": m.get_string(1), "n": 1})
	if _m("^you may put that card from a graveyard onto the battlefield under your control$", s) != null and on in ["SACRIFICED", "DISCARDED"]:
		return _add(r, "MAY", {"link": "raised", "prompt": "Put that card onto the battlefield under your control?"}) and _add(r, "CARD_UP", {"if_link": "raised"})
	## "that source's controller loses that much life unless they sacrifice that many permanents of their choice"
	if _m("^(?:that source's controller|that player) loses that much life unless they sacrifice that many permanents of their choice$", s) != null and on == "SOURCE_DAMAGE":
		return _add(r, "AS_PLAYERS", {"who": "TRIGGER_PLAYER", "link": "seat_finch", "may": true, "check": true, "prompt": "Sacrifice that many permanents? If you don't, you lose that much life.",
			"do": [{"kind": "SACRIFICE", "params": {"n": {"expr": "EVENT_AMOUNT"}, "who": "CONTROLLER", "query": {"permanent": true}, "as_seat": true}}],
			"else": [{"kind": "LOSE_LIFE", "params": {"n": {"expr": "EVENT_AMOUNT"}, "who": "CONTROLLER", "as_seat": true}}]})
	m = _m("^for each of those opponents who didn't discard a card with mana value (\\d+) or greater, draw a card$", s)
	if m != null and not _last(r, "DISCARD").is_empty():
		_last(r, "DISCARD")["tally"] = "like_discard"
		return _add(r, "DRAW", {"n": {"expr": "SPARED_SEATS", "query": {"mv_min": int(m.get_string(1))}}})
	m = _m("^each opponent who discarded a card that shares a card type with the card you discarded loses (\\d+) life$", s)
	if m != null and not _last(r, "DISCARD").is_empty():
		_last(r, "DISCARD")["tally"] = "like_discard"
		return _add(r, "LOSE_LIFE", {"n": int(m.get_string(1)), "who": "LIKE_DISCARD"})
	m = _m("^tap ~ and all creatures named (.+?), then an opponent gains control of them$", s)
	if m != null:
		return _add(r, "GROUP_OVER", {"name": m.get_string(1)})
	if _m("^choose a creature you control, then draw cards equal to its total toxic value$", s) != null:
		return _add(r, "DRAW_TOXIC", {})
	if _m("^each opponent dealt combat damage this game by a creature named ~ loses life equal to the amount of life you gained this turn$", s) != null:
		return _add(r, "LOSE_LIFE", {"who": "BITTEN", "n": {"expr": "LIFE_GAINED_TURN"}})
	if _m("^each opponent attacking that player untaps all nonland permanents they control$", s) != null:
		return _add(r, "AS_PLAYERS", {"who": "ATTACKING_FOES", "link": "seat_finch", "do": [{"kind": "UNTAP_EACH", "params": {"query": {"controller": "SOURCE_CONTROLLER", "permanent": true, "not_type": "land"}, "as_seat": true}}]})
	if _m("^return it to the battlefield face down under its owner's control if it's a permanent card, then turn it face up$", s) != null and on == "DIES":
		return _add(r, "FACE_BACK", {})
	m = _m("^return to its owner's hand each creature that player controls with power greater than the number of cards in their hand$", s)
	if m != null:
		return _add(r, "MOVE_ALL", {"to": "HAND", "query": {"type": "creature", "controller": "TRIGGER_PLAYER", "limits": {"power_min": {"expr": "OF_SEAT", "who": "TRIGGER_PLAYER", "n": {"query": {"zone": "HAND"}}, "add": 1}}}})
	## "Whenever that creature deals combat damage to a player this combat, ~ becomes prepared."
	if _m("^whenever that creature deals combat damage to a player this combat, ~ becomes prepared$", s) != null and _last(r, "PUMP").get("target") is int:
		return _add(r, "PUMP", {"target": int(_last(r, "PUMP")["target"]), "power": 0, "toughness": 0, "keywords": [], "watch": true, "grant_text": "Whenever ~ deals combat damage to a player, @ becomes prepared.", "duration": "END_OF_COMBAT"})
	return false


# --- Small ones -----------------------------------------------------------------------------------------------------------------

static func _short(r: OracleIr, s: String) -> bool:
	## "Until end of turn, ~ gains "~'s base power is equal to the number of cards in your hand.""
	var fist := _m("^until end of turn, ~ gains \"~'s base power is equal to ([^\".]+)\\.?\"$", s)
	if fist != null:
		var of: Variant = r._amount_phrase(fist.get_string(1))
		return of is Dictionary and OracleIr.words_known(of) and _add(r, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": [], "base_pt": [of, null], "live": true, "duration": "END_OF_TURN"})
	fist = _m("^gain control of (target .+?) controlled by a player who was dealt combat damage by (\\w+) or more (\\w+) this turn$", s)
	if fist != null:
		var crew := SubtypeDb.canonical(OracleIr.MoreWords.singular(fist.get_string(3)))
		if not SubtypeDb.is_creature_type(crew) or OracleIr._num(fist.get_string(2)) < 1:
			return false
		var loot := _aim(r, fist.get_string(1))
		if loot < 0:
			return false
		(r._targets[loot]["query"] as Dictionary)["raided_by"] = {"subtype": crew, "n": OracleIr._num(fist.get_string(2))}
		return _add(r, "GAIN_CONTROL", {"target": loot, "duration": ""})
	if _m("^look at that player's hand to have them discard a card of your choice$", s) != null:
		return _add(r, "SEARCH", {"whose": "TRIGGER_PLAYER", "zones": ["HAND"], "show": "LOOK", "picks": [{"n": 1, "filter": {}}], "to": "DISCARD"})
	var by := _m("^each player dealt damage this way gets an emblem with (\".+\")$", s)
	if by != null and not r._effects.is_empty() and bool((r._effects[-1]["params"] as Dictionary).get("hurt", false)):
		if not _said(r, "you get an emblem with " + by.get_string(1)) or _last(r, "EMBLEM").is_empty():
			return false
		_last(r, "EMBLEM")["who"] = "HURT"
		return true
	by = _m("^exile any number of (other .+? )you own and control$", s)
	if by != null:
		if not _said(r, "exile any number of %syou control" % by.get_string(1)) or not _last(r, "DO_SOME").get("query") is Dictionary:
			return false
		_last(r, "DO_SOME")["query"]["own"] = true
		return true
	## "For each opponent, create two 3/3 ... creature tokens with flying that attack that opponent this turn if able."
	by = _m("^for each opponent, (create .+?) that attack that opponent this turn if able$", s)
	if by != null:
		var made := _inner(r, by.get_string(1))
		return made.size() == 1 and str(made[0]["kind"]) == "CREATE_TOKEN" and _add(r, "FLOCKS", {"token": made[0]["params"]})
	## "Each opponent chooses an artifact, a creature, an enchantment, and a planeswalker from among the nonland permanents they control, then
	## sacrifices the rest."
	by = _m("^each opponent (chooses an? .+? from among the .+? they control, then sacrifices the rest)$", s)
	if by != null:
		if not _said(r, "each player " + by.get_string(1)) or _last(r, "KEEP_SOME").is_empty():
			return false
		_last(r, "KEEP_SOME")["who"] = "EACH_OPPONENT"
		return true
	## "Put a creature card with mana value X exiled with ~ onto the battlefield under your control."
	by = _m("^put an? (\\w+) card with mana value exactly x exiled with ~ onto the battlefield under your control$", s)
	if by != null:
		var held := _cards(r, by.get_string(1))
		return not held.is_empty() and _add(r, "PICK_EXILED", {"cards": "WITH", "n": 1, "filter": held.merged({"limits": {"mv": {"expr": "X"}}})}) \
			and _add(r, "EXILED_REST", {"cards": "IT", "to": "BATTLEFIELD"})
	## "Return it to the battlefield under your control tapped and attacking at the beginning of the declare attackers step on your next turn."
	if _m("^return it to the battlefield under your control tapped and attacking at the beginning of the declare attackers step on your next turn$", s) != null and str(r._event_on) == "ATTACKS":
		return _add(r, "LATER", {"step": "DECLARE_ATTACKERS", "whose": "YOURS", "later_turn": true, "ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "restrictions": [],
			"effects": [{"kind": "RETURN_MOVED", "params": {"from": "EXILE", "to": "BATTLEFIELD", "one": true, "mine": true, "tapped": true}}, {"kind": "JOIN_ATTACK", "params": {}}]}})
	## "you may return ~ from your graveyard to the battlefield attached to a creature that shares a creature type with that creature"
	if _m("^you may return ~ from your graveyard to the battlefield attached to a creature that shares a creature type with that creature$", s) != null:
		return _add(r, "MAY", {"link": "back_1", "prompt": "Return it to the battlefield, attached to a creature that shares a creature type?"}) \
			and _add(r, "RETURN_SELF_FROM_GY", {"to": "BATTLEFIELD", "tapped": false, "finality": false, "if_link": "back_1", "onto": {"choose": {"type": "creature", "kin_of": "EVENT"}}})
	var m := _m("^transform any number of ([^.]+? you control)$", s)
	if m != null and not m.get_string(1).to_lower().begins_with("target"):
		var kind := _things(r, m.get_string(1))
		return not kind.is_empty() and OracleIr.words_known(kind) and _add(r, "FLIP_ANY", {"query": kind})
	m = _m("^return any number of cards with total mana value (\\w+) or less from your graveyard to your hand(?:, where x is (.+))?$", s)
	if m != null:
		var most: Variant = r._amount_phrase(m.get_string(2)) if m.get_string(2) != "" else r._amt(m.get_string(1))
		return most != null and (not most is Dictionary or OracleIr.words_known(most)) and _add(r, "RISE_WITHIN", {"filter": {}, "total": most, "to": "HAND"})
	m = _m("^you may cast an? (\\w+) spell from among cards you own in exile with (\\w+) counters on them without paying its mana cost$", s)
	if m != null:
		var like := _cards(r, m.get_string(1))
		return not like.is_empty() and _add(r, "CAST_EXILED", {"cards": "MINE_WITH:" + m.get_string(2).to_lower(), "filter": like, "n": 1})
	m = _m("^the next (.+?) spell you cast this turn has undaunted$", s)
	if m != null:
		var next := _cards(r, m.get_string(1))
		return not next.is_empty() and OracleIr.words_known(next) and _add(r, "LEND_KW", {"next": [{"who": "YOU", "filter": next}], "texts": ["undaunted"]})
	## "Put a +1/+1 counter on ~ if it has blocked or been blocked since your last upkeep. Otherwise, remove a +1/+1 counter from it."
	m = _m("^(put an? \\S+ counter on ~) if it has blocked or been blocked since your last upkeep$", s)
	if m != null:
		return _said(r, m.get_string(1), {"done": {"expr": "MET_BLOCK"}, "min": 1})
	m = _m("^otherwise, (remove an? \\S+ counter from) it$", s)
	if m != null and r._effects.size() == 1 and str(r._effects[0]["params"].get("if_cond", {})).contains("MET_BLOCK"):
		return _said(r, m.get_string(1) + " ~", {"done": {"expr": "MET_BLOCK"}, "max": 0, "min": 0})
	m = _m("^that creature's controller gains control of @(\\d*) unless it was unattached from an? (\\w+)$", s)
	if m != null and _it(r) >= 0 and SubtypeDb.is_creature_type(m.get_string(2)):
		return _add(r, "HAND_OVER", {"obj": int(m.get_string(1)), "target": _it(r), "unless": {"subtype": SubtypeDb.canonical(m.get_string(2))}})
	## "When ~ leaves the battlefield or becomes untapped, destroy that creature. It can't be regenerated."
	m = _m("^when ~ leaves the battlefield or becomes untapped, (destroy|exile) that creature$", s)
	if m != null and _it(r) >= 0:
		return _add(r, "WHEN_OVER", {"target": _it(r), "act": m.get_string(1).to_upper(), "lasts": {"while": "TAPPED"}})
	if _m("^it can't be regenerated$", s) != null and str(_last(r, "WHEN_OVER").get("act", "")) == "DESTROY":
		_last(r, "WHEN_OVER")["act"] = "DESTROY_FOR_GOOD"
		return true
	m = _m("^when ~ becomes untapped or you lose control of ~, (destroy|exile) that creature$", s)
	if m != null and str(_last(r, "RETURN_FROM_GRAVEYARD").get("to", "")) == "BATTLEFIELD":
		return _add(r, "WHEN_OVER", {"moved": true, "act": m.get_string(1).to_upper(), "lasts": {"while": "CONTROL_TAPPED"}})
	return false


static func amount(r: OracleIr, p: String) -> Variant:
	return RobinWords.amount(r, p)


static func count(r: OracleIr, p: String) -> Variant:
	## "the number of cards in your hand minus the number of cards in that player's hand"
	var m := _m("^(.+?) minus (?:the )?number of (.+)$", p)
	if m != null:
		var a: Variant = r._count_expr(m.get_string(1))
		var b: Variant = r._count_expr(m.get_string(2))
		return {"expr": "MINUS", "of": [a, b]} if a is Dictionary and b is Dictionary and OracleIr.words_known(a) and OracleIr.words_known(b) else null
	if _m("^untapped lands they controlled at the beginning of this turn$", p) != null:
		return {"expr": "UNTAPPED_AT_START"}
	m = _m("^(.+?) that didn't attack this turn$", p)
	if m != null:
		var home: Variant = r._count_expr(m.get_string(1))
		if home is Dictionary and (home as Dictionary).get("query") is Dictionary:
			home["query"]["stayed_home"] = true
			return home
	m = _m("^creatures? with power less than (\\d+) on the battlefield$", p)
	if m != null:
		return {"query": {"type": "creature", "power_max": int(m.get_string(1)) - 1, "controller": "ANY"}}
	return RobinWords.count(r, p)


static func condition(r: OracleIr, t: String) -> Dictionary:
	if t in ["you put a counter on ~ this turn", "you put one or more counters on ~ this turn"]:
		return {"done": {"expr": "PUT_ON_ME"}, "min": 1}
	var m := _m("^(?:(.+) and )?(?:you )?haven't begun an extra turn this game$", t)
	if m != null:
		var fresh := {"done": {"expr": "EXTRA_TURNS"}, "min": 0, "max": 0}
		var first := r._condition(m.get_string(1).replace("a whale", "a Whale")) if m.get_string(1) != "" else {}
		return fresh if m.get_string(1) == "" else ({"all": [first, fresh]} if not first.is_empty() else {})
	m = _m("^your devotion to (white|blue|black|red|green)(?: and (white|blue|black|red|green))? is (\\w+) or greater$", t)
	if m != null and OracleIr._num(m.get_string(3)) > 0:
		var hues: Array = [m.get_string(1), m.get_string(2)].filter(func(w: String) -> bool: return w != "").map(func(w: String) -> String: return str(OracleIr.COLOR_LETTERS[w]))
		return {"not": {"devotion_lt": {"colors": hues, "n": OracleIr._num(m.get_string(3))}}}
	if t == "a noncreature permanent under your control was destroyed this turn by a spell or ability an opponent controlled":
		return {"turn_fact": "wrecked"}
	if t == "you or a player you're attacking has the initiative":
		return {"done": {"expr": "INITIATIVE_NEAR"}, "min": 1}
	m = _m("^that player or that planeswalker's controller has (more life than you)$", t)
	if m != null:
		var theirs := r._condition("that player has " + m.get_string(1))
		if not theirs.get("as_player") is Dictionary:
			theirs = {"as_player": {"cond": {"versus": {"of": "LIFE", "cmp": "more", "each": true}}, "not_you": true, "who": ""}}
		theirs["as_player"]["who"] = "CONTROLLER_OF_TARGET_0"
		return theirs
	m = _m("^~'s (\\w+) cost wasn't paid$", t)
	if m != null:
		var paid := r._condition("~'s %s cost was paid" % m.get_string(1))
		return {"not": paid} if not paid.is_empty() else {}
	if _m("^~'s emerge cost was paid$", t) != null:
		return {"paid_mode": "emerge"}
	if _m("^that player has another opponent who isn't being attacked$", t) != null and str(r._event_on) == "EV_ATTACK":
		return {"done": {"expr": "UNATTACKED_RIVALS"}, "min": 1}
	m = _m("^cards with at least (\\w+) different mana values are revealed this way$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"done": {"expr": "HAND_MVS", "link": "bared"}, "min": OracleIr._num(m.get_string(1))}
	return RobinWords.condition(r, t)


static func header(r: OracleIr, s: String) -> Dictionary:
	return RobinWords.header(r, s)


## Whole lines that need a rule of their own, read as the plain line they're made of plus what's different about them.
static func _own_lines(def: CardDefinition, t: String) -> Array:
	## "At the beginning of combat on your turn, if you both own and control ~ and a creature named X, exile them, then meld them into Y."
	## (and "..., you may pay {3}{B}{G}. If you do, exile them, ...")
	var m := _m("^(at the beginning of [^,]+), if you both own and control ~ and an? (creature|artifact|land) named ([^.{}]+?)(, you may pay (?:\\{[^}]+\\})+\\. if you do)?, exile them, then meld them into ([^.]+)\\.?$", t)
	if m != null:
		var pays := m.get_string(4)
		var melds := _plain(def, m.get_string(1) + (pays if pays != "" else "") + ", draw a card.")
		if melds.size() != 1 or not melds[0].get("trigger") is Dictionary or (melds[0]["effects"] as Array).size() != (2 if pays != "" else 1):
			return []
		var both := {"every": [{"self_is": {"controller": "SOURCE_CONTROLLER", "owner": "SOURCE_CONTROLLER"}},
			{"controls": {"name": m.get_string(3).to_lower(), "type": m.get_string(2).to_lower(), "controller": "SOURCE_CONTROLLER", "owner": "SOURCE_CONTROLLER"}, "min": 1}]}
		melds[0]["trigger"]["condition"] = both
		melds[0]["trigger"]["intervening"] = true
		var joins := {"kind": "MELD", "params": {"partner": m.get_string(3), "into": m.get_string(5), "if_cond": both.duplicate(true)}}
		if pays != "":
			if str(melds[0]["effects"][0]["kind"]) != "PAY_OPTIONAL":
				return []
			joins["params"]["if_link"] = str(melds[0]["effects"][0]["params"]["link"])
		melds[0]["effects"][-1] = joins
		return melds
	## "During your turn, spells you cast from your hand with mana value X or less have cascade, where X is ..."
	m = _m("^(during your turn, spells you cast from your hand) with mana value x or less (have [a-z ]+), where x is ([^.]+)\\.?$", t)
	if m != null:
		var lends := _plain(def, "%s %s." % [m.get_string(1), m.get_string(2)])
		var most: Variant = OracleIr.new()._amount_phrase(m.get_string(3))
		if lends.size() != 1 or not (most is Dictionary) or not OracleIr.words_known(most) or not (lends[0].get("static", {}) as Dictionary).get("lend_kw") is Dictionary:
			return []
		(lends[0]["static"]["lend_kw"]["spell"] as Dictionary).merge({"filter": {"limits": {"mv_max": most}}})
		return lends
	## "If a creature would deal combat damage to you and/or one or more creatures you control, prevent X of that damage, where X is ..."
	m = _m("^(if a creature would deal combat damage to you) and/or one or more creatures you control, (prevent .+)$", t)
	if m != null:
		var stops := _plain(def, "%s or a creature you control, %s" % [m.get_string(1), m.get_string(2)])
		if stops.size() != 1 or not (stops[0].get("static", {}) as Dictionary).get("shield") is Dictionary:
			return []
		stops[0]["static"]["shield"]["in_all"] = true
		return stops
	## "If ~ would die, return it to its owner's hand instead. Until that player's next turn, that player plays with that card revealed in their hand
	## and can't play it."
	m = _m("^(if ~ would die, return it to its owner's hand instead\\.) until that player's next turn, that player plays with that card revealed in their hand and can't play it\\.?$", t)
	if m != null:
		var back := _plain(def, m.get_string(1))
		if back.size() != 1 or not (back[0].get("static", {}) as Dictionary).get("goes_instead") is Dictionary:
			return []
		back[0]["static"]["goes_instead"]["held_open"] = true
		return back
	## "You may cast Dinosaur creature spells from among cards you own exiled with ~. If you cast a spell this way, that creature enters with a
	## finality counter on it."
	m = _m("^(you may cast .+ exiled with ~\\.) if you cast a spell this way, that creature enters with an? ([a-z+/0-9-]+) counter on it\\.?$", t)
	if m != null:
		var casts := _plain(def, m.get_string(1))
		if casts.size() != 1 or not bool((casts[0].get("static", {}) as Dictionary).get("play_exiled_with", false)):
			return []
		casts[0]["static"]["enter_with"] = m.get_string(2)
		return casts
	## "As an additional cost to cast creature spells, you may pay any amount of mana. If you do, that creature enters with that many additional
	## +1/+1 counters on it."
	if _m("^as an additional cost to cast creature spells, you may pay any amount of mana\\. if you do, that creature enters with that many additional \\+1/\\+1 counters on it\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "feeds": {"type": "creature"}})]
	## "{3}: If ~ is a Scout, he becomes a Ferengi Officer and gains "You may play lands from your graveyard" and "You may play an additional land ...""
	m = _m("^(\\{[^:]+): if ~ is an? (\\w+), (?:he|she|it|they) becomes? an? (\\w+) (\\w+) and gains \"([^\"]+?)\\.?\" and \"([^\"]+?)\\.?\"$", t)
	if m != null:
		var kinds := [SubtypeDb.canonical(m.get_string(2)), SubtypeDb.canonical(m.get_string(3)), SubtypeDb.canonical(m.get_string(4))]
		var texts := [m.get_string(5) + ".", m.get_string(6) + "."]
		if not kinds.all(func(k: String) -> bool: return SubtypeDb.is_creature_type(k)) or not texts.all(func(x: String) -> bool: return OracleIr.emblem_reads(x)):
			return []
		var acts := _plain(def, m.get_string(1) + ": Draw a card.")
		if acts.size() != 1:
			return []
		var was := {"self_subtype": kinds[0], "memo": "was_kind"}
		acts[0]["effects"] = [
			{"kind": "PUMP", "params": {"self": true, "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT", "set_subtypes": [kinds[1], kinds[2]], "if_cond": was}},
			{"kind": "WHILE_HERE", "params": {"texts": texts, "if_cond": was.duplicate()}}]
		return acts
	return []


static func line(def: CardDefinition, t: String) -> Array:
	var more := _own_lines(def, t)
	if not more.is_empty():
		return more
	## "Equipped creature has lifelink if you control a Cleric, deathtouch if you control a Rogue, ..., and flying if you control a Wizard."
	var m := _m("^equipped creature has ((?:[a-z ]+ if you control an? \\w+,? ?(?:and )?)+)\\.?$", t)
	if m != null:
		var out: Array = []
		for part in RegEx.create_from_string("(?i)([a-z ]+?) if you control (an? \\w+)").search_all(m.get_string(1)):
			var one := _plain(def, "Equipped creature has %s as long as you control %s." % [part.get_string(1).strip_edges().trim_prefix("and "), part.get_string(2)])
			if one.is_empty():
				return []
			out.append_array(one)
		return out
	## "If a nontoken creature an opponent owns would die or a creature card not on the battlefield would be put into an opponent's graveyard, exile
	## that card instead."
	m = _m("^(if a nontoken creature an opponent owns would die) or a creature card not on the battlefield would be put into an opponent's graveyard, (exile that card instead)\\.?$", t)
	if m != null:
		var dies := _plain(def, "%s, %s." % [m.get_string(1), m.get_string(2)])
		if dies.is_empty() or not dies[0].get("static") is Dictionary or not (dies[0]["static"] as Dictionary).has("goes_instead"):
			return []
		return dies + [OracleIr._st({"scope": "NONE", "goes_instead": {"tokens": false, "owner": "OPPONENT", "query": {"type": "creature"}, "from": "ELSEWHERE", "to": "EXILE"}})]
	if _m("^your opponents and permanents your opponents control with hexproof can be the targets of spells and abilities you control as though they didn't have hexproof\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "through_hexproof": {"controller": "OPPONENT"}, "through_seats": true})]
	if _m("^creatures your opponents control can be the targets of spells and abilities as though they didn't have hexproof\\. ward abilities of those creatures don't trigger\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "through_hexproof": {"controller": "OPPONENT", "type": "creature"}, "through_all": true}),
			OracleIr._st({"scope": "NONE", "no_ward": {"controller": "OPPONENT", "type": "creature"}})]
	## "If one or more counters would be put on a creature, Spacecraft, or Planet you control, twice that many of each of those kinds of counters are put
	## on it instead."
	m = _m("^if one or more counters would be put on an? (.+?), (.+?), or (.+?) you control, twice that many of each of those kinds of counters are put on it instead\\.?$", t)
	if m != null:
		var kinds := [m.get_string(1), m.get_string(2), m.get_string(3)].map(func(w: String) -> Dictionary: return _things(OracleIr.new(), w.to_lower() if w.to_lower() == "creature" else w))
		return [] if kinds.has({}) or not kinds.all(func(q: Dictionary) -> bool: return OracleIr.words_known(q)) \
			else [OracleIr._st({"scope": "NONE", "counter_repl": {"counter": "", "on": "query", "query": {"any": kinds}, "yours": true, "factor": 2}})]
	## "Whenever an instant or sorcery spell you control that targets only a single creature deals damage to that creature, ..."
	m = _m("^whenever (an instant or sorcery spell you control) that targets only a single creature deals damage to that creature, (.+)$", t)
	if m != null:
		var hits := _plain(def, "Whenever %s deals damage to a creature, %s" % [m.get_string(1), m.get_string(2)])
		if hits.is_empty() or not hits[0].get("trigger") is Dictionary:
			return []
		hits[0]["trigger"]["only_when"] = {"lone_aim": true}
		return hits
	## "Whenever a creature dies, if an Aura you controlled was attached to it, ..."
	m = _m("^whenever a creature dies, if an aura you controlled was attached to it, (.+)$", t)
	if m != null:
		var mourns := _plain(def, "Whenever a creature dies, " + m.get_string(1))
		if mourns.is_empty() or not mourns[0].get("trigger") is Dictionary:
			return []
		mourns[0]["trigger"]["only_when"] = {"your_aura": true}
		return mourns
	m = _m("^(whenever a creature deals combat damage to one of your opponents), if that creature had to attack this combat, (.+)$", t)
	if m != null:
		var driven := _plain(def, "%s, %s" % [m.get_string(1), m.get_string(2)])
		if driven.is_empty() or not driven[0].get("trigger") is Dictionary:
			return []
		driven[0]["trigger"]["only_when"] = {"was_driven": true}
		return driven
	## "Whenever ~ deals combat damage to a player, you may collect evidence X. When you do, ~ deals X damage to each creature and planeswalker ..."
	m = _m("^(.+?, you may collect evidence )x(\\. when you do, ~ deals )x( damage to each .+)$", t)
	if m != null:
		var burns := _plain(def, m.get_string(1) + "1" + m.get_string(2) + "1" + m.get_string(3))
		if burns.is_empty() or (burns[0]["effects"] as Array).size() != 2 or str(burns[0]["effects"][0]["kind"]) != "PAY_OPTIONAL" or str(burns[0]["effects"][1]["kind"]) != "REFLEXIVE":
			return []
		burns[0]["effects"][0] = {"kind": "EVIDENCE_X", "params": {"link": burns[0]["effects"][0]["params"]["link"]}}
		for fx in burns[0]["effects"][1]["params"]["ability"]["effects"]:
			if not (fx["params"] as Dictionary).has("n"):
				return []
			fx["params"]["n"] = {"expr": "NOTED", "key": "evidence"}
		return burns
	## "Whenever ~ attacks, if you attacked with exactly one other creature this combat, you may have that creature's base power and toughness become
	## 4/3 until end of turn."
	m = _m("^whenever ~ attacks, if you attacked with exactly one other creature this combat, you may have that creature's base power and toughness become (\\d+)/(\\d+) until end of turn\\.?$", t)
	if m != null:
		return [{"kind": "TRIGGERED", "trigger": {"on": "ATTACKS", "condition": {"done": {"expr": "MATES"}, "min": 1, "max": 1}, "intervening": true}, "costs": [], "targets": [], "restrictions": [],
			"effects": [{"kind": "MATE_SHAPE", "params": {"pt": [int(m.get_string(1)), int(m.get_string(2))]}}]}]
	## "{2}, {T}, Choose flying, first strike, trample, or shadow: Until end of turn, target creature with the chosen ability loses it and another
	## target creature gains it."
	m = _m("^(.+?), choose ([a-z ,]+?): until end of turn, target creature with the chosen ability loses it and another target creature gains it\\.?$", t)
	if m != null:
		var all: Array = []
		for word in m.get_string(2).replace(", or ", ", ").split(", ", false):
			var one := _plain(def, "%s: Target creature with %s loses %s until end of turn. Another target creature gains %s until end of turn." % [m.get_string(1), word, word, word])
			if one.is_empty():
				return []
			all.append_array(one)
		return all
	## "As long as there are four or more card types among cards in your graveyard, each opponent's maximum hand size is equal to seven minus the
	## number of those card types."
	m = _m("^as long as there are (\\w+) or more card types among cards in your graveyard, each opponent's maximum hand size is equal to (\\w+) minus the number of those card types\\.?$", t)
	if m != null:
		var needs := OracleIr.new()._condition("there are %s or more card types among cards in your graveyard" % m.get_string(1).to_lower())
		return [] if needs.is_empty() else [OracleIr._st({"scope": "NONE", "condition": needs,
			"hand_size": {"who": "OPPONENT", "set": {"expr": "MINUS", "of": [OracleIr._num(m.get_string(2)), {"expr": "GY_TYPES"}]}}})]
	## "Commander creatures you own have "~ enters with an additional +1/+1 counter on it" and "Other creatures you control enter with an additional
	## +1/+1 counter on them.""
	if _m("^commander creatures you own have \"~ enters with an additional \\+1/\\+1 counter on it\" and \"other creatures you control enter with an additional \\+1/\\+1 counter on them\\.\"$", t) != null:
		return [OracleIr._st({"scope": "NONE", "enters_extra": {"query": {"type": "creature", "commander": true, "own": true}, "name": "+1/+1", "n": 1}}),
			OracleIr._st({"scope": "NONE", "enters_extra": {"query": {"type": "creature", "controller": "SOURCE_CONTROLLER"}, "name": "+1/+1",
				"n": {"query": {"type": "creature", "commander": true, "own": true, "controller": "SOURCE_CONTROLLER"}}}})]
	return RobinWords.line(def, t)
