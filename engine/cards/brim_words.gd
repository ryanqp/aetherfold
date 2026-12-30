extends RefCounted
## One-of-a-kind sentences, amounts and lines, asked by NookWords after its own: "choose some, then sacrifice the rest" ("each player
## chooses from among the permanents they control an artifact, a creature, an enchantment, and a land"), things split into two piles on the
## battlefield, something done to each creature by its own size ("each enchantment deals 2 damage to its controller"), cards that go
## elsewhere when an opponent makes you discard them.
##
## What it writes is done by engine/abilities/brim_effects.gd. No class_name: preload it (HemWords.NookWords.BrimWords).

const CrestWords = preload("res://engine/cards/crest_words.gd")

## Whole texts in other words (ExtraWords.TEXT_SAME): [has to be in it, pattern, instead].
const TEXT_SAME := [
	["For each player, you choose from among the permanents", "Then each player sacrifices all other nonland permanents they control", "Each player sacrifices all nonland permanents they control not chosen this way"],
	["For each blocking creature, flip a coin. If you win the flip, prevent", "For each blocking creature, flip a coin", "Flip a coin for each blocking creature"],
	["n your graveyard with three or more creature cards above it", "(~ is in your graveyard with three or more creature cards above it, you may )put ~ onto the battlefield", "$1return ~ from your graveyard to the battlefield"],
	["untap all Forests put onto the battlefield this way", "then shuffle\\.\\nIf ~ was kicked, untap all Forests put onto the battlefield this way\\. They become", "then shuffle. If ~ was kicked, untap all Forests put onto the battlefield this way and they become"],

	["you may choose new targets for the spell", "(exchange control of ~ and that spell\\. If you do, you may choose new targets for )the spell", "$1that spell"],
	["spell, exile ~ from your graveyard. That planeswalker enters", "(When you cast an? [A-Za-z ]+ spell, )exile ~ from your graveyard\\. That", "$1if ~ is in your graveyard, exile ~. That"],
	["Destroy those creatures", "(?i)for each opponent, choose (a creature with the greatest power among creatures that player controls)\\. Destroy those creatures", "for each opponent, destroy $1"],
	["then attach it to that creature", "return ~ from your graveyard to the battlefield, then attach it to that creature", "return ~ from your graveyard to the battlefield attached to that creature"],
	["tap it and up to one target", "When ~ enters, tap it and up to one target", "When ~ enters, tap ~ and up to one target"],
	["can't play lands this turn if ", "can't play lands this turn if (\\{.\\}) was spent to cast ~ and can't cast creature spells this turn if (\\{.\\}) was spent to cast ~", "can't play lands this turn if $1 was spent to cast ~. That player can't cast creature spells this turn if $2 was spent to cast ~"],
	["cast a spell from your hand with mana value", "cast a spell from your hand (with mana value \\d+ or less) without", "cast a spell $1 from your hand without"],
	["You may look at and play those cards for as long as they remain exiled", "You may look at and play those cards for as long as they remain exiled", "You may look at those cards for as long as they remain exiled. You may play those cards for as long as they remain exiled"],
	["If you do, it isn't an Equipment", "(become an? [^.]+? artifact creature with [^.]+)\\. If you do, it isn't an Equipment", "$1 that's no longer an Equipment"],
	["except for creatures that couldn't attack", "destroy all untapped creatures that didn't attack this turn, except for creatures that couldn't attack", "destroy all untapped creatures that could have attacked this turn but didn't"],
	["Citizens you control get an additional", "(?i)(creatures you control get \\+2/\\+2 until end of turn\\. [A-Z][a-z]+ you control )get an additional", "$1get"],
	["he deals 2 damage to you", "\\bhe deals 2 damage to you", "it deals 2 damage to you"],
	["ither of those creatures", "([Ww])henever either of those creatures", "$1henever any of those creatures"],
	["return all Aura cards from your graveyard", "destroy all other creatures, then return all non-Aura enchantment cards", "destroy all other creatures. Return all non-Aura enchantment cards"],
	["p to one hundred target creatures", "(?i)up to one hundred target creatures", "any number of target creatures"],
	["you control that doesn't have a ", "(target creature you control) that doesn't have a (\\S+) counter on it", "$1 without a $2 counter on it"],
	["creature that has been dealt damage this turn", "a creature that has been dealt damage this turn", "a creature that was dealt damage this turn"],
	["If you don't draw a card this way, put a", "draw a card if (you control [^.]+)\\. If you don't draw a card this way, put", "if $1, draw a card. Otherwise, put"],
	["if he's equipped, ", "if he's equipped, (.+) attached to him", "if it's equipped, $1 attached to it"],
	["If you win, those creatures gain", "(?i)(create [^.]+ creature tokens\\. clash with an opponent\\. if you win, those )creatures gain", "$1tokens gain"],
	["Also put a +1/+1 counter on that creature if ", "Also put a", "Put a"],
	["You gain 1 life for each of those creatures", "(put a \\+1/\\+1 counter on )(each other creature you control)\\. You gain 1 life for each of those creatures", "$1$2. You gain 1 life for $2"],
	["if there are cards exiled with it, you may play one of them", "if there are cards exiled with it, you may play one of them", "you may play a card exiled with ~"],
	["That player gains control of ~", "choose one of your opponents\\. That player gains control of ~", "an opponent of your choice gains control of ~"],
	["return her to the battlefield under her", "return her to the battlefield under her owner's control with a \\+1/\\+1 counter on her\\. She loses", "return it to the battlefield under its owner's control with a +1/+1 counter on it. It loses"],
	["gain control of the other creature", "(enchanted creature deals damage to a creature, gain control of )the other creature", "$1that creature"],
	["is the power of the creature that died", "is the power of the creature that died", "is that creature's power"],
	["unless it came under your control this turn", "if ~ didn't attack this turn, it deals (\\d+) damage to you unless it came under your control this turn", "if ~ didn't attack or come under your control this turn, it deals $1 damage to you"],
	["with a +1/+1 counter on it leaves the battlefield, create", "(a creature you control) with a \\+1/\\+1 counter on it leaves the battlefield, (create an? [A-Za-z]+ token for each)", "$1 leaves the battlefield, if it had one or more +1/+1 counters on it, $2"],
	["return the chosen cards to the battlefield", "return the chosen cards to the battlefield", "return those cards to the battlefield"],
	["then do the same for Aura cards", "from your graveyard to the battlefield, then do the same for Aura cards", "from your graveyard to the battlefield. Return all Aura cards from your graveyard to the battlefield"],
	["That creature can block up to two additional", "That creature can block up to two additional", "It can block up to two additional"],
	["nchanted permanent can't attack, block, or crew Vehicles, and its", "(?i)(enchanted permanent can't attack, block, or crew vehicles), and its", "$1. Its"],
	["you put a +1/+1 counter on target creature and create", "(plays a land from exile or casts a spell from exile, )you put", "$1put"],
]

const KINDS_OF := {"artifact": {"type": "artifact"}, "creature": {"type": "creature"}, "enchantment": {"type": "enchantment"}, "land": {"type": "land"},
	"planeswalker": {"type": "planeswalker"}}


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


static func _cond(r: OracleIr, words: String) -> Dictionary:
	var c: Dictionary = r._condition(words)
	return c if not c.is_empty() and OracleIr.words_known(c) else {}


static func sentence(r: OracleIr, s: String) -> bool:
	return _rest(r, s) or _piles(r, s) or _sizes(r, s) or _yards(r, s) or _own(r, s) or _twice(r, s) or _more(r, s) or CrestWords.sentence(r, s)


## Reads `s` and gives the effects it made (taken off again), [] when it doesn't read or needs a target of its own.
static func _made(r: OracleIr, s: String) -> Array:
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	var fine := r._try(s) and r._targets.size() == t0
	var out: Array = r._effects.slice(e0)
	r._effects.resize(e0)
	r._targets.resize(t0)
	return out if fine else []


# --- The same thing, bigger or other when something is true -----------------------------------------------------------

static func _twice(r: OracleIr, s: String) -> bool:
	## "Prevent the next 1 damage that would be dealt to any target this turn. If it's a green creature, prevent the next 2 damage instead."
	var m := _m("^if it's an? (white|blue|black|red|green) creature, prevent the next (\\d+) damage instead$", s)
	if m != null and str(_last(r, "PREVENT").get("to", "")) == "TARGET_0":
		var more := _last(r, "PREVENT").duplicate(true)
		var gate := {"target": 0, "query": {"type": "creature", "color": OracleIr.COLOR_LETTERS[m.get_string(1).to_lower()]}}
		_last(r, "PREVENT")["if_target_matches"] = gate.merged({"negate": true})
		more.merge({"n": int(m.get_string(2)), "if_target_matches": gate}, true)
		return _add(r, "PREVENT", more)
	## "~ deals 3 damage to any target. If ~ was kicked, instead it deals 10 damage to that permanent or player and the damage can't be prevented."
	m = _m("^if ~ was kicked, instead it deals (\\d+) damage to that permanent or player and the damage can't be prevented$", s)
	if m != null and _last(r, "DEAL_DAMAGE").has("target"):
		if not r._try("if ~ was kicked, it deals %s damage instead" % m.get_string(1)) or not _last(r, "DEAL_DAMAGE").has("if_kicked"):
			return false
		_last(r, "DEAL_DAMAGE")["unpreventable"] = true
		return true
	## "Destroy target artifact if its mana value is 2 or less. If ~ was kicked, destroy that artifact if its mana value is 5 or less instead."
	m = _m("^if ~ was kicked, destroy that (?:artifact|creature|permanent) if its mana value is (\\d+) or less instead$", s)
	if m != null and _last(r, "DESTROY").get("if_target_matches") is Dictionary and not _last(r, "DESTROY").has("if_cond"):
		var big := _last(r, "DESTROY").duplicate(true)
		_last(r, "DESTROY")["if_cond"] = {"not": {"was_kicked": true}}
		big["if_target_matches"]["query"] = {"mv_max": int(m.get_string(1))}
		big["if_cond"] = {"was_kicked": true}
		return _add(r, "DESTROY", big)
	## "If there are seven or more cards in your graveyard, instead ~ deals 4 damage to that creature and 4 damage to that creature's controller."
	m = _m("^if (.+), instead ~ deals (\\d+) damage to that creature and (\\d+) damage to that creature's controller$", s)
	if m != null and _last(r, "DEAL_DAMAGE").has("target"):
		var it := int(_last(r, "DEAL_DAMAGE")["target"])
		if not r._try("if %s, ~ deals %s damage to that creature instead" % [m.get_string(1), m.get_string(2)]) or not _last(r, "DEAL_DAMAGE").has("if_cond"):
			return false
		return _add(r, "DEAL_DAMAGE", {"n": int(m.get_string(3)), "who": "CONTROLLER_OF_TARGET_%d" % it, "if_cond": (_last(r, "DEAL_DAMAGE")["if_cond"] as Dictionary).duplicate(true)})
	## "Create a Food token. If the sacrificed creature's toughness was 4 or greater, create two Food tokens instead."
	m = _m("^if the sacrificed creature's (power|toughness) was (\\d+) or greater, (create .+) instead$", s)
	if m != null and not _last(r, "CREATE_TOKEN").is_empty() and not _last(r, "CREATE_TOKEN").has("if_cond"):
		var many := _made(r, m.get_string(3))
		if many.size() != 1:
			return false
		var was := {"done": {"expr": "SACRIFICED_" + m.get_string(1).to_upper()}, "min": int(m.get_string(2))}
		_last(r, "CREATE_TOKEN")["if_cond"] = {"not": was}
		many[0]["params"]["if_cond"] = was
		r._effects.append_array(many)
		return true
	## "If you have 5 or less life, instead you and each permanent you control gain protection from the color of your choice until end of turn."
	m = _m("^if (.+), instead you and each permanent you control gain protection from the color of your choice until end of turn$", s)
	if m != null and not _last(r, "PROTECT_COLOR_CHOICE").is_empty():
		var low := _cond(r, m.get_string(1))
		if low.is_empty():
			return false
		OracleIr.LateWords._when(r._effects[-1], {"not": low})
		_add(r, "CHOOSE_COLOR", {"if_cond": low})
		_add(r, "PUMP", {"each": {"controller": "SOURCE_CONTROLLER", "permanent": true}, "keywords": ["Protection from the chosen color"], "duration": "END_OF_TURN", "if_cond": low})
		return _add(r, "PLAYER_GAINS", {"what": ["protection from the chosen color"], "who": "CONTROLLER", "until": "TURN", "if_cond": low})
	## "{T}: Add one mana of any type that a land you control could produce. If ~ has a +1/+1 counter on it, add three mana of that type instead."
	m = _m("^if (.+), add (two|three|four|five) mana of that type instead$", s)
	if m != null and not _last(r, "ADD_MANA").is_empty() and not _last(r, "ADD_MANA").has("if_cond"):
		var grown := _cond(r, m.get_string(1))
		if grown.is_empty():
			return false
		var lots := _last(r, "ADD_MANA").duplicate(true)
		_last(r, "ADD_MANA")["if_cond"] = {"not": grown}
		lots.merge({"same_times": OracleIr._num(m.get_string(2)), "if_cond": grown}, true)
		return _add(r, "ADD_MANA", lots)
	return false


# --- More of a kind ------------------------------------------------------------------------------------------------------

static func _more(r: OracleIr, s: String) -> bool:
	## "When ~ enters, for each opponent, choose a creature with the greatest power among creatures that player controls. Destroy those creatures."
	if _m("^for each opponent, destroy a creature with the greatest power among creatures that player controls$", s) != null:
		return _add(r, "KEEP_SOME", {"query": {"type": "creature"}, "who": "EACH_OPPONENT", "yours": true, "greatest": true, "then": "DESTROY"})
	## "... destroy all untapped creatures that didn't attack this turn, except for creatures that couldn't attack."
	if _m("^destroy all untapped creatures that could have attacked this turn but didn't$", s) != null:
		return _add(r, "DESTROY_ALL", {"query": {"type": "creature", "tapped": false, "stayed_home": true, "marked_turn": "could_attack_turn"}})
	## "Whenever a creature you control with menace becomes blocked, defending player sacrifices a creature of their choice that's blocking it."
	if _m("^defending player sacrifices a creature(?: of their choice)? that's blocking it$", s) != null and r._event_on == "BECOMES_BLOCKED":
		return _add(r, "BLOCKER_GOES", {"who": "DEFENDER"})
	## "Then return the exiled cards to the battlefield under your control."
	if _m("^(?:then )?return the exiled cards to the battlefield under your control$", s) != null:
		return _add(r, "RETURN_EXILED", {"to": "BATTLEFIELD", "mine": true})
	var m: RegExMatch = null

	## "~ deals that much damage to each other creature defending player controls." (each but the one that was just dealt damage)
	if _m("^~ deals that much damage to each other creature defending player controls$", s) != null and r._event_on == "SOURCE_DAMAGE":
		return _add(r, "DEAL_DAMAGE_EACH", {"n": {"expr": "EVENT_AMOUNT"}, "query": {"type": "creature", "controller": "TRIGGER_PLAYER", "not_event": true}})
	## "You may have ~'s base power and toughness become 4/1 or 1/4 until end of turn."
	m = _m("^have ~'s base power and toughness become (\\d+/\\d+) or (\\d+/\\d+) until end of turn$", s)
	if m != null:
		var modes: Array = []
		for size in [m.get_string(1), m.get_string(2)]:
			var fx := _made(r, "~ has base power and toughness %s until end of turn" % size)
			if fx.size() != 1:
				return false
			modes.append({"text": "~'s base power and toughness become %s until end of turn." % size, "effects": fx, "targets": []})
		return _add(r, "MODAL", {"choose": 1, "modes": modes})
	## "That player chooses a permanent for each card in their graveyard, then untaps those permanents."
	if _m("^that player chooses a permanent for each card in their graveyard, then untaps those permanents$", s) != null:
		return _add(r, "DO_SOME", {"act": "UNTAP", "zone": "BATTLEFIELD", "who": "TRIGGER_PLAYER", "query": {"permanent": true}, "any_seat": true, "must": true,
			"n": {"expr": "OF_SEAT", "who": "TRIGGER_PLAYER", "n": {"query": {"zone": "GRAVEYARD"}}}})
	## "Exile the top two cards of target opponent's library face down. You may look at and play those cards for as long as they remain exiled."
	m = _m("^you may look at and play (those cards|that card) for as long as (they remain|it remains) exiled$", s)
	if m != null:
		return r._try("you may look at %s for as long as %s exiled" % [m.get_string(1), m.get_string(2)]) and r._try("you may play %s for as long as %s exiled" % [m.get_string(1), m.get_string(2)])
	## "Untap all Forests put onto the battlefield this way. They become 3/3 green creatures with haste that are still lands."
	m = _m("^untap all (?:[a-z]+) put onto the battlefield this way and they become (\\d+)/(\\d+) (white|blue|black|red|green) creatures with ([a-z]+) that are still lands$", s)
	if m != null and str(_last(r, "SEARCH_LIBRARY").get("to", "")) == "BATTLEFIELD":
		var kw := r._keywords(m.get_string(4))
		return kw.size() == 1 and _add(r, "UNTAP_EACH", {"query": {"landed": true}}) and _add(r, "PUMP", {"each": {"landed": true}, "base_pt": [int(m.get_string(1)), int(m.get_string(2))],
			"change": {"card_add": ["Creature"], "color_set": [OracleIr.COLOR_LETTERS[m.get_string(3).to_lower()]]}, "keywords": kw, "duration": "PERMANENT"})
	## "Choose any number of creatures with different powers. Those creatures gain double strike until end of turn."
	if _m("^choose any number of creatures with different powers$", s) != null:
		return _add(r, "DO_SOME", {"act": "PICK", "zone": "BATTLEFIELD", "who": "CONTROLLER", "query": {"type": "creature"}, "any": true, "any_seat": true, "unlike": "power"})
	m = _m("^those creatures (gain .+ until end of turn)$", s)
	if m != null and str(_last(r, "DO_SOME").get("act", "")) == "PICK":
		var gives := _made(r, "creatures you control " + m.get_string(1))
		if gives.size() != 1 or str(gives[0]["kind"]) != "PUMP":
			return false
		gives[0]["params"]["each"] = {"picked": true}
		r._effects.append_array(gives)
		return true
	## "Until the end of your next turn, target creature attacks that player each combat if able."
	m = _m("^(target .+) attacks that player each combat if able until end of turn$", s)
	if m != null:
		return r._clause("%s attacks that player this turn if able" % m.get_string(1))
	## "If that artifact had counters on it, put that many +1/+1 counters or charge counters on an artifact you control."
	m = _m("^if that (?:artifact|creature|permanent) had counters on it, put that many (\\S+) counters or (\\S+) counters on (an? .+ you control)$", s)
	if m != null and _last(r, "DESTROY").has("target"):
		var on := _things(r, m.get_string(3))
		var had := {"expr": "TARGET_COUNTERS", "target": int(_last(r, "DESTROY")["target"]), "name": "*"}
		if on.is_empty():
			return false
		var some := {"done": had, "min": 1}
		var at := r._targets.size()
		r._targets.append({"id": at, "kind": "PERMANENT", "count": 1, "query": on.duplicate(true), "chosen": true, "optional": true})
		return _add(r, "PICK_OBJECT", {"slot": at, "query": on, "optional": false, "if_cond": some}) and _add(r, "PUT_COUNTER", {"target": at, "n": 1, "if_cond": some,
			"any_of": [{"name": m.get_string(1).to_lower(), "n": had}, {"name": m.get_string(2).to_lower(), "n": had}]})
	## "... destroy target nonland permanent of that player's choice that one of your opponents controls."
	m = _m("^destroy (target .+?) of that player's choice that one of your opponents controls$", s)
	if m != null and r._targets.is_empty() and r._event_on == "COMBAT_DAMAGE_TO_PLAYER":
		if not r._try("destroy %s an opponent controls" % m.get_string(1)):
			return false
		(r._targets[0] as Dictionary)["picker"] = "TRIGGER_PLAYER"
		return true
	## "~ deals damage equal to that spell's mana value to any target that isn't a commander."
	m = _m("^(~ deals .+ to any target) that isn't a commander$", s)
	if m != null:
		var before := r._targets.size()
		if not r._try(m.get_string(1)) or r._targets.size() != before + 1 or str(r._targets[-1]["kind"]) != "ANY_TARGET":
			return false
		(r._targets[-1] as Dictionary)["query"] = ((r._targets[-1] as Dictionary).get("query", {}) as Dictionary).merged({"none": [{"commander": true}]})
		return true
	## "Target creature gains protection from the color of its controller's choice until end of turn."
	m = _m("^(target .+?) gains protection from the color of its controller's choice until end of turn$", s)
	if m != null:
		if not r._try(m.get_string(1) + " gains protection from the color of your choice until end of turn") or _last(r, "PROTECT_COLOR_CHOICE").is_empty():
			return false
		_last(r, "PROTECT_COLOR_CHOICE")["by"] = "CONTROLLER_OF_TARGET_%d" % int(_last(r, "PROTECT_COLOR_CHOICE")["target"])
		return true
	## "Up to two target players each manifest two cards from their hands. For each card manifested this way, you draw a card."
	m = _m("^up to two target players each manifest (one|two|three) cards? from their hands$", s)
	if m != null and r._targets.is_empty():
		for i in 2:
			r._targets.append({"id": i, "kind": "PLAYER", "count": 1, "optional": true})
			_add(r, "HAND_DOWN", {"who": "TARGET_%d" % i, "n": OracleIr._num(m.get_string(1))})
		return true
	if _m("^for each card manifested this way, you draw a card$", s) != null and not _last(r, "HAND_DOWN").is_empty():
		return _add(r, "DRAW", {"n": {"expr": "PUT_DOWN"}})
	## "... each creature you control attacking a player gets +1/+0 until end of turn for each creature that player controls."
	m = _m("^each creature you control attacking a player gets \\+(\\d+)/\\+(\\d+) until end of turn for each creature that player controls$", s)
	if m != null:
		var one := {"query": {"type": "creature", "controller": "TRIGGER_PLAYER"}}
		return _add(r, "EACH_ONE", {"query": {"type": "creature", "controller": "SOURCE_CONTROLLER", "attacking": true, "at_player": true}, "aimed_at": true, "do": [{"kind": "PUMP", "params": {
			"trigger_object": true, "power": one.merged({"mult": int(m.get_string(1))}), "toughness": one.merged({"mult": int(m.get_string(2))}), "keywords": [], "duration": "END_OF_TURN"}}]})
	## "Whenever a Wolf you control attacks, ... target creature an opponent controls blocks that Wolf this combat if able."
	m = _m("^(target .+?) blocks that ([a-z]+) this combat if able$", s)
	if m != null and r._event_on in ["ATTACKS", "EV_ATTACK"] and (m.get_string(2).to_lower() == "creature" or SubtypeDb.canonical(m.get_string(2)) != ""):
		return r._clause("%s blocks it this turn if able" % m.get_string(1))
	## "Target opponent chooses X cards from their hand. Look at those cards. You may cast a spell from among them without paying its mana cost."
	m = _m("^target opponent chooses (x|\\w+) cards from their hand$", s)
	if m != null and r._targets.is_empty() and r._amt(m.get_string(1)) != null:
		var foe := r._add_target("PLAYER", {"opponent": true})
		return foe >= 0 and _add(r, "DO_SOME", {"act": "PICK", "zone": "HAND", "who": "TARGET_%d" % foe, "query": {}, "n": r._amt(m.get_string(1)), "must": true})
	if str(_last(r, "DO_SOME").get("act", "")) == "PICK" and str(_last(r, "DO_SOME").get("zone", "")) == "HAND":
		if _m("^look at those cards$", s) != null:
			_last(r, "DO_SOME")["shown"] = true
			return true
		if _m("^you may cast a spell from among them without paying its mana cost$", s) != null:
			return _add(r, "CAST_EXILED", {"cards": "PICKED", "n": 1})
	## "Return a creature card put into a graveyard this way to the battlefield under your control.", "Return up to two creature cards put into
	## graveyards this way ..."
	m = _m("^return (a|up to two) creature cards? put into (?:a graveyard|graveyards) this way to the battlefield under your control$", s)
	if m != null:
		## (what to look at is what the sentence before destroyed or sacrificed; inside a die's table it's the text around it that did)
		var key := "brim_gone"
		for i in range(r._effects.size() - 1, -1, -1):
			if str((r._effects[i] as Dictionary)["kind"]) in ["DESTROY_ALL", "SACRIFICE"]:
				key = str(((r._effects[i] as Dictionary)["params"] as Dictionary).get_or_add("tally", key))
				break
		return _add(r, "FALLEN_BACK", {"key": key, "n": 1 if m.get_string(1).to_lower() == "a" else 2, "query": {"type": "creature"}})
	## "Whenever a creature of the chosen color deals damage to you or a white creature you control, ~ deals that much damage to that creature."
	if _m("^~ deals that much damage to that creature$", s) != null and r._event_on == "SOURCE_DAMAGE":
		return _add(r, "DEAL_DAMAGE", {"n": {"expr": "EVENT_AMOUNT"}, "trigger_object": true})
	## "That creature can block up to two additional creatures this turn."
	if _m("^it can block up to two additional creatures this turn$", s) != null and r._targets.size() == 1:
		return _add(r, "MARK_TURN", {"target": 0, "mark": "block_extra2_turn"})
	## "Exile up to one target creature you own, then return it to the battlefield under your control tapped and attacking."
	m = _m("^(exile (?:up to one )?target .+, then return it to the battlefield under your control) tapped and attacking$", s)
	if m != null:
		if not r._clause(m.get_string(1)) or _last(r, "RETURN_MOVED").is_empty():
			return false
		_last(r, "RETURN_MOVED")["tapped"] = true
		return _add(r, "JOIN_ATTACK", {})
	## "~ deals 2 damage to that player unless they sacrifice that artifact." (the one ~ enchants)
	m = _m("^~ deals (\\d+) damage to that player unless they sacrifice that (?:artifact|creature|land|permanent)$", s)
	if m != null and not r._no_event:
		return _add(r, "AS_PLAYERS", {"who": "TRIGGER_PLAYER", "link": "brim_pay", "may": true, "bot": false, "prompt": "Sacrifice the enchanted permanent instead of taking %s damage?" % m.get_string(1),
			"do": [{"kind": "SACRIFICE", "params": {"attached": true}}], "else": [{"kind": "DEAL_DAMAGE", "params": {"n": int(m.get_string(1)), "who": "TRIGGER_PLAYER"}}]})
	## "Choose a nonland card name. Target player reveals their hand. That player discards a card with that name. If they can't, you draw a card."
	if _m("^that player discards a card with that name$", s) != null and r._named_now() and r._targets.size() == 1:
		return _add(r, "DO_SOME", {"act": "DISCARD", "zone": "HAND", "who": "TARGET_0", "query": {"name": "$chosen"}, "n": 1, "must": true, "tally": "brim_named"})
	if _m("^if they can't, you draw a card$", s) != null and str(_last(r, "DO_SOME").get("tally", "")) == "brim_named":
		return _add(r, "DRAW", {"n": 1, "if_cond": {"done": {"expr": "TALLY", "key": "brim_named"}, "min": 0, "max": 0}})
	## "Whenever a nontoken creature dies, you may exile that card. If you do, return each other card exiled with ~ to its owner's graveyard."
	if _m("^(?:if you do, )?return each other card exiled with ~ to its owner's graveyard$", s) != null and not _last(r, "EXILE_DIED").is_empty():
		return _add(r, "OTHERS_BACK", _last(r, "EXILE_DIED").duplicate(true))
	## "Counter target spell. If that spell is countered this way, its controller may put a creature card from their hand onto the battlefield."
	m = _m("^if that spell is countered this way, its controller may put an? (.+?) card from their hand onto the battlefield$", s)
	if m != null and _last(r, "COUNTER_SPELL").has("target"):
		var q: Variant = r._card_filter(m.get_string(1))
		return q is Dictionary and OracleIr.words_known(q) and _add(r, "DO_SOME", {"act": "PLAY", "zone": "HAND", "who": "COUNTERED_SEAT", "query": q, "n": 1})
	## "That spell or ability's controller gains control of that creature." (the enchanted one)
	if _m("^that spell or ability's controller gains control of that creature$", s) != null and r._event_on == "ENCHANTED_BECOMES_TARGET":
		return _add(r, "GIVE_CONTROL", {"who": "TRIGGER_PLAYER", "duration": "", "attached": true})
	## "If the {2}{W}{W} cost was paid, an opponent chooses up to two nonland permanents they control and returns them to their owner's hand."
	m = _m("^if the ((?:\\{[^}]+\\})+) cost was paid, an opponent chooses up to (\\w+) (.+? permanents) they control and returns them to their owner's hand$", s)
	if m != null and OracleIr._num(m.get_string(2)) > 0:
		var such := _things(r, OracleIr.MoreWords.singular(m.get_string(3)))
		if such.is_empty():
			return false
		var paid := {"any": [{"paid_mode": "alt_cost"}, {"paid_mode": "own_cast"}]}
		var slot := r._targets.size()
		r._targets.append({"id": slot, "kind": "PLAYER", "count": 1, "chosen": true, "query": {"opponent": true}})
		return _add(r, "PICK_PLAYER", {"opponent": true, "slot": slot, "if_cond": paid}) \
			and _add(r, "DO_SOME", {"act": "HAND", "zone": "BATTLEFIELD", "who": "TARGET_%d" % slot, "query": such, "n": OracleIr._num(m.get_string(2)), "bot": true, "if_cond": paid})
	## "~ deals X damage to target opponent or planeswalker and half X damage, rounded up, to you, where X is the number of Mountains you control."
	m = _m("^~ deals x damage to (target .+?) and half x damage, rounded (up|down), to you, where x is (.+)$", s)
	if m != null:
		if not r._try("~ deals X damage to %s, where X is %s" % [m.get_string(1), m.get_string(3)]) or _last(r, "DEAL_DAMAGE").is_empty():
			return false
		var n: Variant = _last(r, "DEAL_DAMAGE")["n"]
		return _add(r, "DEAL_DAMAGE", {"n": {"expr": "HALF", "of": n, "up": m.get_string(2).to_lower() == "up"}, "who": "CONTROLLER"})
	## "Destroy target creature. If a white creature dies this way, ~ deals damage to that creature's controller equal to the creature's power."
	m = _m("^if an? (.+?) dies this way, ~ deals damage to that creature's controller equal to the creature's power$", s)
	if m != null and _last(r, "DESTROY").has("target"):
		var kind := _things(r, m.get_string(1))
		if kind.is_empty():
			return false
		var d := _last(r, "DESTROY")
		d["tally"] = str(d.get("tally", "brim_died"))
		return _add(r, "DEAL_DAMAGE", {"who": "CONTROLLER_OF_TARGET_%d" % int(d["target"]), "n": {"expr": "TALLY", "key": d["tally"], "query": kind, "died": true, "stat": "power"}})
	## "You may cast a spell from your hand without paying its mana cost if it has the same name as a spell that was cast this turn."
	if _m("^you may cast a spell from your hand without paying its mana cost if it has the same name as a spell that was cast this turn$", s) != null:
		return _add(r, "CAST_NAMESAKE", {})
	## "Turn it face up if it's face down. Then it deals damage equal to its power to each other creature."
	if _m("^turn it face up if it's face down$", s) != null and r._targets.size() == 1 and str(r._targets[0]["kind"]) == "PERMANENT":
		return _add(r, "TURN_UP", {"target": 0})
	if _m("^then it deals damage equal to its power to each other creature$", s) != null and _last(r, "TURN_UP").has("target"):
		var hits := _made(r, "that creature deals damage equal to its power to each other creature")
		r._effects.append_array(hits)
		return not hits.is_empty()
	## "Draw X cards, where X is the greatest power among creatures you controlled as you cast ~. If ~ was cast from exile, you gain twice X life."
	if _m("^draw x cards, where x is the greatest power among creatures you controlled as you cast ~$", s) != null and r._is_spell:
		return _add(r, "DRAW", {"n": {"expr": "AT_CAST", "of": {"expr": "GREATEST_POWER"}}})
	m = _m("^if ~ was cast from exile, you gain twice x life$", s)
	if m != null and str((_last(r, "DRAW").get("n", {}) as Dictionary).get("expr", "") if _last(r, "DRAW").get("n") is Dictionary else "") == "AT_CAST":
		return _add(r, "GAIN_LIFE", {"n": (_last(r, "DRAW")["n"] as Dictionary).merged({"mult": 2}), "if_cond": {"cast_zone": "EXILE"}})
	## "Return each creature your opponents control with toughness X or less to its owner's hand, where X is the number of Islands you control."
	m = _m("^return each creature your opponents control with (toughness|power|mana value) x or less to its owner's hand, where x is (.+)$", s)
	if m != null:
		var most: Variant = r._amount_phrase(m.get_string(2))
		var key := {"toughness": "toughness_max", "power": "power_max", "mana value": "mv_max"}[m.get_string(1).to_lower()] as String
		return most is Dictionary and OracleIr.words_known(most) and _add(r, "MOVE_ALL", {"to": "HAND", "query": {"type": "creature", "controller": "OPPONENT", "limits": {key: most}}})
	## "Prevent the next 1 damage that would be dealt to target creature and each other creature that shares a color with it this turn."
	m = _m("^prevent the next (\\d+) damage that would be dealt to (target creature) and each other creature that shares a color with it this turn$", s)
	if m != null and r._targets.is_empty():
		var one := r._target(m.get_string(2))
		return one >= 0 and _add(r, "PREVENT", {"to": "TARGET_%d" % one, "n": int(m.get_string(1))}) \
			and _add(r, "SHIELD_THEM", {"n": int(m.get_string(1)), "query": {"type": "creature", "hue_of": one, "but_target": one}})
	## "It gains haste until end of turn if it exploited that creature."
	m = _m("^it gains ([a-z ]+) until end of turn if it exploited that creature$", s)
	if m != null and not r._no_event:
		var gets := r._keywords(m.get_string(1))
		return not gets.is_empty() and _add(r, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": gets, "duration": "END_OF_TURN", "if_cond": {"done": {"expr": "EXPLOITED_IT"}, "min": 1}})
	## "You may add an amount of {C} equal to the number of creatures you control that share a creature type with it."
	m = _m("^add an amount of (\\{[WUBRGC]\\}) equal to the number of creatures you control that share a creature type with it$", s)
	if m != null and not r._no_event:
		return _add(r, "ADD_MANA", {"mana": m.get_string(1).to_upper(), "same_times": {"expr": "KIN_OF_EVENT"}})
	return false


# --- Choose some, the rest goes ------------------------------------------------------------------------------------

## "an artifact, a creature, an enchantment, and a land" -> one query for each; [] when it's anything else
static func _one_each(words: String) -> Array:
	var out: Array = []
	for part in words.to_lower().replace(", and ", ", ").replace(" and ", ", ").split(", "):
		var kind := part.trim_prefix("an ").trim_prefix("a ").strip_edges()
		if not KINDS_OF.has(kind):
			return []
		out.append((KINDS_OF[kind] as Dictionary).duplicate())
	return out


static func _rest(r: OracleIr, s: String) -> bool:
	## "Each player chooses any number of creatures they control with total power 4 or less, then sacrifices all other creatures they control."
	var m := _m("^each player chooses any number of creatures they control with total power (\\d+) or less, then sacrifices all other creatures they control$", s)
	if m != null:
		return _add(r, "KEEP_SOME", {"query": {"type": "creature"}, "total": int(m.get_string(1))})
	## "Each player chooses from among the permanents they control an artifact, a creature, an enchantment, and a land, then sacrifices the rest."
	## "Each player chooses an artifact, ... from among the nonland permanents they control, then sacrifices the rest."
	m = _m("^each player chooses from among the (nonland )?permanents they control (an? .+?), then sacrifices the rest$", s)
	var words := m.get_string(2) if m != null else ""
	if m == null:
		m = _m("^each player chooses (an? .+?) from among the (nonland )?permanents they control, then sacrifices the rest$", s)
		words = m.get_string(1) if m != null else ""
	if m != null:
		var picks := _one_each(words)
		return not picks.is_empty() and _add(r, "KEEP_SOME", {"query": {"permanent": true, "not_type": "land"} if s.to_lower().contains("nonland") else {"permanent": true}, "picks": picks})
	## "If {B}{R} was spent to cast this spell, you choose the permanents for each player instead."
	m = _m("^if ((?:\\{[WUBRG]\\})+) was spent to cast ~, you choose the permanents for each player instead$", s)
	if m != null and not _last(r, "KEEP_SOME").is_empty():
		var paid := _cond(r, m.get_string(1) + " was spent to cast ~")
		if paid.is_empty():
			return false
		_last(r, "KEEP_SOME")["yours_if"] = paid
		return true
	## "For each player, you choose from among the permanents that player controls an artifact, a creature, an enchantment, and a planeswalker.
	## Then each player sacrifices all other nonland permanents they control."
	m = _m("^for each player, (?:you )?choose from among the permanents that player controls (an? .+)$", s)
	if m != null:
		var each := _one_each(m.get_string(1))
		return not each.is_empty() and _add(r, "KEEP_SOME", {"query": {}, "picks": each, "yours": true})
	m = _m("^for each player, (?:you )?choose a creature that player controls$", s)
	if m != null:
		return _add(r, "KEEP_SOME", {"query": {}, "n": 1, "yours": true, "of": {"type": "creature"}})
	m = _m("^(?:then )?each player sacrifices all (?:(nonland permanents|other creatures) they control(?: not chosen this way)?|(creatures) they control not chosen this way|other (creatures) they control that don't share a creature type with the chosen creature they control)$", s)
	if m != null and _last(r, "KEEP_SOME").get("query") == {}:
		_last(r, "KEEP_SOME")["query"] = {"permanent": true, "not_type": "land"} if m.get_string(1).to_lower() == "nonland permanents" else {"type": "creature"}
		if m.get_string(3) != "":
			_last(r, "KEEP_SOME")["kin_stay"] = true
		return true
	## "Each player chooses a party from among creatures they control, then sacrifices the rest."
	if _m("^each player chooses a party from among creatures they control, then sacrifices the rest$", s) != null:
		return _add(r, "KEEP_SOME", {"query": {"type": "creature"}, "up_to": true, "picks": ["Cleric", "Rogue", "Warrior", "Wizard"].map(func(w: String) -> Dictionary: return {"subtype": w})})
	## "Each player chooses up to two creatures they control, then sacrifices the rest.", "that player chooses up to two creatures ..."
	m = _m("^(each player|that player) chooses (up to )?(an?|one|two|three|four|five|six) ([a-z ]+?) they control, then sacrifices the rest$", s)
	if m != null:
		var kinds := _things(r, OracleIr.MoreWords.singular(m.get_string(4)))
		if kinds.is_empty():
			kinds = _things(r, m.get_string(4))
		if kinds.is_empty():
			return false
		var p := {"query": kinds, "n": maxi(1, OracleIr._num(m.get_string(3)))}
		if m.get_string(2) != "":
			p["up_to"] = true
		if m.get_string(1).to_lower() == "that player":
			p["who"] = "TRIGGER_PLAYER"
		return _add(r, "KEEP_SOME", p)
	## "For each different power among creatures on the battlefield, choose a creature with that power. Destroy each creature not chosen this way."
	if _m("^for each different power among creatures on the battlefield, choose a creature with that power$", s) != null:
		return _add(r, "KEEP_SOME", {"query": {"type": "creature"}, "by_power": true, "then": ""})
	if _m("^destroy each creature not chosen this way$", s) != null and str(_last(r, "KEEP_SOME").get("then", "SACRIFICE")) == "":
		_last(r, "KEEP_SOME")["then"] = "DESTROY"
		return true
	## "Then you draw a card for each opponent who has more cards in their hand than you."
	if _m("^(?:then )?you draw a card for each opponent who has more cards in (?:their )?hand than you$", s) != null:
		return _add(r, "DRAW", {"n": {"expr": "OPP_MORE_HAND"}})
	## "Return all nonland permanents not chosen this way to their owners' hands."
	if _m("^return all nonland permanents not chosen this way to their owners' hands$", s) != null and not _last(r, "EACH_PICKS").is_empty():
		_last(r, "EACH_PICKS")["keep"] = true
		return _add(r, "MOVE_ALL", {"query": {"permanent": true, "not_type": "land", "picked": false}, "to": "HAND"})
	return false


# --- Two piles on the battlefield ------------------------------------------------------------------------------------

static func _piles(r: OracleIr, s: String) -> bool:
	## "Separate all permanents target player controls into two piles." (what happens to a pile is in the next sentence)
	var m := _m("^separate all (permanents|creatures|lands) (target player|target opponent|that player) controls into two piles$", s)
	if m != null:
		var who := "TRIGGER_PLAYER"
		if m.get_string(2).to_lower() != "that player":
			var them := r._target(m.get_string(2))
			if them < 0:
				return false
			who = "TARGET_%d" % them
		elif not r._targets.is_empty():
			return false
		return _add(r, "SPLIT_UP", {"who": who, "query": {"permanent": true} if m.get_string(1).to_lower() == "permanents" else {"type": m.get_string(1).to_lower().trim_suffix("s")}, "then": ""})
	var split := _last(r, "SPLIT_UP")
	if split.is_empty() or str(split["then"]) != "":
		return false
	## "That player sacrifices all permanents in the pile of their choice." / "Destroy all creatures in the pile of that player's choice."
	if _m("^that player sacrifices all permanents in the pile of their choice$", s) != null:
		split["then"] = "SACRIFICE"
		return true
	if _m("^destroy all creatures in the pile of that player's choice$", s) != null:
		split["then"] = "DESTROY"
		return true
	if _m("^only creatures in the pile of their choice can attack this turn$", s) != null:
		split["then"] = "MAY_ATTACK"
		return true
	return false


# --- By their own size ---------------------------------------------------------------------------------------------------

static func _sizes(r: OracleIr, s: String) -> bool:
	## "Put a number of +1/+1 counters on each other creature you control equal to that creature's toughness."
	var m := _m("^put a number of (\\S+) counters on each (.+?) equal to that creature's (power|toughness)$", s)
	if m != null:
		var them := _things(r, m.get_string(2))
		return not them.is_empty() and _add(r, "EACH_ONE", {"query": them, "do": [{"kind": "PUT_COUNTER", "params": {"name": m.get_string(1), "trigger_object": true,
			"n": {"expr": "TRIGGER_POWER" if m.get_string(3).to_lower() == "power" else "TRIGGER_TOUGHNESS"}}}]})
	## "Each enchantment deals 2 damage to its controller, then each Aura attached to a creature deals 2 damage to the creature it's attached to."
	m = _m("^each enchantment deals (\\d+) damage to its controller, then each Aura attached to a creature deals (\\d+) damage to the creature it's attached to$", s)
	if m != null:
		return _add(r, "THEY_HURT", {"query": {"type": "enchantment"}, "to": "CONTROLLER", "n": int(m.get_string(1))}) \
			and _add(r, "THEY_HURT", {"query": {"subtype": "Aura"}, "to": "HOST", "n": int(m.get_string(2))})
	## "For each blocking creature, flip a coin. If you win the flip, prevent all combat damage that would be dealt by that creature this turn."
	if _m("^flip a coin for each blocking creature$", s) != null:
		return _add(r, "FLIP_EACH", {"query": {"type": "creature", "blocking": true}, "win": ""})
	if _m("^if you win the flip, prevent all combat damage that would be dealt by that creature this turn$", s) != null and _last(r, "FLIP_EACH").has("win"):
		_last(r, "FLIP_EACH")["win"] = "NO_COMBAT_DAMAGE"
		return true
	## "Target creature deals damage to itself equal to its power. If that creature has flying, it deals twice that much damage to itself instead."
	m = _m("^if that creature has ([a-z ]+), it deals twice that much damage to itself instead$", s)
	if m != null and r._targets.size() == 1 and not _last(r, "DAMAGE_ITSELF").is_empty():
		var kw := r._keywords(m.get_string(1))
		if kw.size() != 1:
			return false
		_last(r, "DAMAGE_ITSELF")["twice_if"] = {"keyword": str(kw[0])}
		return true
	return false


# --- Graveyards and hands ----------------------------------------------------------------------------------------------

static func _yards(r: OracleIr, s: String) -> bool:
	## "You may put an artifact card from that player's graveyard onto the battlefield under your control."
	var m := _m("^you may put an? (.+?) card from that player's graveyard onto the battlefield under your control$", s)
	if m != null and r._targets.size() == 1 and str(r._targets[0]["kind"]) == "PLAYER":
		var q: Variant = r._card_filter(m.get_string(1))
		return q is Dictionary and OracleIr.words_known(q) and _add(r, "DO_SOME", {"act": "PLAY", "zone": "GRAVEYARD", "who": "TARGET_0", "query": q, "n": 1, "asks": "YOU", "mine": true})
	## "If its controller has more than four cards in hand, they exile cards from their hand equal to the difference."
	m = _m("^if its controller has more than (\\w+) cards in hand, they exile cards from their hand equal to the difference$", s)
	if m != null and r._targets.size() == 1:
		var over := {"expr": "MAX", "of": [0, {"expr": "MINUS", "of": [{"expr": "OF_SEAT", "who": "CONTROLLER_OF_TARGET_0", "n": {"query": {"zone": "HAND"}}}, OracleIr._num(m.get_string(1))]}]}
		return _add(r, "DO_SOME", {"act": "EXILE", "zone": "HAND", "who": "CONTROLLER_OF_TARGET_0", "query": {}, "n": over, "must": true})
	## "Return that many creature cards from your graveyard to the battlefield.": as many as were just sacrificed
	m = _m("^return that many (.+?) cards from your graveyard to the battlefield$", s)
	if m != null and str(_last(r, "DO_SOME").get("act", "")) == "SACRIFICE":
		var back: Variant = r._card_filter(m.get_string(1))
		_last(r, "DO_SOME")["counts"] = true
		return back is Dictionary and OracleIr.words_known(back) and _add(r, "DO_SOME", {"act": "PLAY", "zone": "GRAVEYARD", "who": "CONTROLLER", "query": back, "n": {"expr": "PICKED_NUMBER"}, "must": true})
	## "Each player may discard up to three cards. ~ deals damage to each player equal to 3 minus the number of cards they discarded this way."
	m = _m("^~ deals damage to each player equal to (\\d+) minus the number of cards they discarded this way$", s)
	if m != null and str(_last(r, "AS_PLAYERS").get("who", "")) == "EACH_PLAYER" and (_last(r, "AS_PLAYERS")["do"] as Array).size() == 1:
		var one: Dictionary = _last(r, "AS_PLAYERS")["do"][0]
		if str(one["kind"]) != "DO_SOME" or str(one["params"].get("act", "")) != "DISCARD":
			return false
		r._effects.pop_back()
		return _add(r, "DO_SOME", {"act": "DISCARD", "zone": "HAND", "who": "EACH_PLAYER", "query": {}, "n": int(one["params"]["n"]), "seat_did": true}) \
			and _add(r, "SEATS_HURT", {"base": int(m.get_string(1))})
	## "For each blue instant card revealed this way, that player discards that card unless they pay 4 life."
	m = _m("^for each (.+?) card revealed this way, that player discards that card unless they pay (\\d+) life$", s)
	if m != null and r._targets.size() == 1 and str(r._targets[0]["kind"]) == "PLAYER":
		var which: Variant = r._card_filter(m.get_string(1))
		return which is Dictionary and OracleIr.words_known(which) and _add(r, "CARD_BY_CARD", {"who": "TARGET_0", "query": which, "life": int(m.get_string(2))})
	## "You choose a nonland card from it or a card from their graveyard. Exile that card."
	m = _m("^you choose an? (.+?) card from it or a card from their graveyard$", s)
	if m != null and r._targets.size() == 1 and str(r._targets[0]["kind"]) == "PLAYER":
		var held: Variant = r._card_filter(m.get_string(1))
		return held is Dictionary and OracleIr.words_known(held) and _add(r, "HAND_OR_YARD", {"who": "TARGET_0", "query": held})
	if _m("^exile that card$", s) != null and not _last(r, "HAND_OR_YARD").is_empty():
		return true
	## "Each opponent who didn't discard a nonland card this way loses 3 life."
	m = _m("^(?:then )?each opponent who didn't discard an? (.+?) card this way loses (\\d+) life$", s)
	if m != null and not _last(r, "DISCARD").is_empty() and str(_last(r, "DISCARD").get("who", "")) == "EACH_OPPONENT":
		var kept: Variant = r._card_filter(m.get_string(1))
		if not kept is Dictionary or not OracleIr.words_known(kept):
			return false
		_last(r, "DISCARD")["tally"] = "brim_gone"
		return _add(r, "SPARED_LOSE", {"tally": "brim_gone", "query": kept, "n": int(m.get_string(2))})
	return false


# --- One of a kind ---------------------------------------------------------------------------------------------------------

static func _own(r: OracleIr, s: String) -> bool:
	var m: RegExMatch = null
	## "If any of them are suspected, they're no longer suspected."
	if _m("^if any of them are suspected, they're no longer suspected$", s) != null and _last(r, "PUMP").get("each") is Dictionary:
		return _add(r, "SUSPECT", {"each": (_last(r, "PUMP")["each"] as Dictionary).duplicate(true), "off": true})
	## "Choose one of your opponents. That player gains control of ~."
	if _m("^an opponent of your choice gains control of ~$", s) != null:
		var slot := r._targets.size()
		r._targets.append({"id": slot, "kind": "PLAYER", "count": 1, "chosen": true, "query": {"opponent": true}})
		return _add(r, "PICK_PLAYER", {"opponent": true, "slot": slot}) and _add(r, "GIVE_CONTROL", {"who": "TARGET_%d" % slot, "duration": ""})
	## "~ deals damage to that player equal to that permanent's mana value.": the one they just sacrificed
	if _m("^~ deals damage to that player equal to that (?:permanent|creature|artifact)'s mana value$", s) != null and not _last(r, "SACRIFICE").is_empty() and str(_last(r, "SACRIFICE").get("who", "")).begins_with("TARGET_"):
		return _add(r, "DEAL_DAMAGE", {"n": {"expr": "SACRIFICED_MV"}, "who": str(_last(r, "SACRIFICE")["who"])})
	## "Put the same number of each kind of counter on that creature." (~'s counters)
	if _m("^put the same number of each kind of counter on that creature$", s) != null and r._targets.is_empty():
		return _add(r, "COUNTERS_LIKE", {"whom": "TRIGGER"})
	## "You may put the same number and kind of counters on ~." (as were put on that creature)
	if _m("^put the same number and kind of counters on ~$", s) != null:
		return _add(r, "COUNTERS_LIKE", {"whom": "SELF_EVENT"})
	## "You may exchange control of ~ and that spell. If you do, you may choose new targets for the spell."
	if _m("^exchange control of ~ and that spell$", s) != null and r._event_on == "SPELL_CAST":
		return _add(r, "SWAP_SPELL", {})
	## "Choose a creature on the battlefield. Any number of target creatures you control each become a copy of that creature until end of turn."
	if _m("^choose a creature on the battlefield$", s) != null and r._effects.is_empty() and r._targets.is_empty():
		r._targets.append({"id": 0, "kind": "PERMANENT", "count": 1, "chosen": true, "optional": true, "query": {"type": "creature"}})
		return _add(r, "PICK_OBJECT", {"slot": 0, "query": {"type": "creature"}, "optional": false})
	m = _m("^any number of target creatures you control each become a copy of that creature until end of turn$", s)
	if m != null and not _last(r, "PICK_OBJECT").is_empty() and r._targets.size() == 1:
		var them := r._target("target creature you control")
		if them != 1:
			return false
		(r._targets[them] as Dictionary).merge({"any_number": true, "optional": true}, true)
		return _add(r, "COPY_PERMANENT", {"of": 0, "target": them, "each_target": them, "duration": "END_OF_TURN"})
	## "Move a loyalty counter from ~ onto that planeswalker."
	m = _m("^move an? (\\w+) counter from ~ onto that (?:planeswalker|creature|permanent)$", s)
	if m != null and r._targets.is_empty() and not r._no_event:
		return _add(r, "COUNTER_OVER", {"name": m.get_string(1).to_lower()})
	## "Choose a counter on target permanent. Put an additional counter of that kind on that permanent.": ONE_MORE asks for the kind
	if _m("^(?:put an additional counter of that kind on that permanent|give that permanent or player another counter of that kind)$", s) != null:
		return not _last(r, "ONE_MORE").is_empty()
	## "For each kind of counter on target permanent or player, give that permanent or player another counter of that kind."
	m = _m("^for each kind of counter on (target permanent or player|target permanent), give that permanent(?: or player)? another counter of that kind$", s)
	if m != null:
		var held := r._target(m.get_string(1))
		return held >= 0 and _add(r, "ONE_MORE", {"target": held, "all": true})
	## "You may put ~ on top of your library." (from the graveyard)
	if _m("^put ~ on top of your library$", s) != null:
		return _add(r, "TUCK", {"self": true, "where": "top"})
	## "Creatures controlled by that player or by that planeswalker's controller can't block this turn."
	if _m("^creatures controlled by that player or by that planeswalker's controller can't block this turn$", s) != null and r._targets.size() == 1:
		return _add(r, "PUMP", {"each": {"type": "creature", "controller": "CONTROLLER_OF_TARGET_0"}, "keywords": ["Can't block"], "duration": "END_OF_TURN"})
	## "Put a +1/+1 counter and a counter from among flying, first strike, lifelink, or vigilance on it."
	m = _m("^put a (\\S+) counter and a counter from among ([a-z, ]+) on (it|that creature)$", s)
	if m != null and r._targets.size() == 1:
		var names: Array = []
		for w in m.get_string(2).to_lower().replace(", or ", ", ").replace(" or ", ", ").split(", "):
			if not str(w).strip_edges() in LayerManager.COUNTER_KEYWORDS:
				return false
			names.append({"name": str(w).strip_edges(), "n": 1})
		return _add(r, "PUT_COUNTER", {"name": m.get_string(1), "n": 1, "target": 0}) and _add(r, "PUT_COUNTER", {"n": 1, "target": 0, "any_of": names})
	## "Put target creature on top of its owner's library. If that creature is red, you may put it on the bottom of its owner's library instead."
	m = _m("^if that creature is (white|blue|black|red|green), you may put it on the bottom of its owner's library instead$", s)
	if m != null and str(_last(r, "TUCK").get("where", "")) == "top" and _last(r, "TUCK").has("target"):
		var at := int(_last(r, "TUCK")["target"])
		r._effects.pop_back()
		_add(r, "MAY", {"link": "brim_low", "prompt": "Put it on the bottom of its owner's library instead?", "if_target_matches": {"target": at, "query": {"color": OracleIr.COLOR_LETTERS[m.get_string(1).to_lower()]}}})
		return _add(r, "TUCK", {"target": at, "where": "top", "if_not_link": "brim_low"}) and _add(r, "TUCK", {"target": at, "where": "bottom", "if_link": "brim_low"})
	## "Any player may have ~ deal 6 damage to them. If no one does, destroy all creatures. Creatures destroyed this way can't be regenerated."
	if _m("^creatures destroyed this way can't be regenerated$", s) != null:
		var other: Array = _last(r, "AS_PLAYERS").get("else", [])
		if other.is_empty() or str(other[-1]["kind"]) != "DESTROY_ALL":
			return false
		other[-1]["params"]["no_regen"] = true
		return true
	## "Another target player creates a Treasure token."
	m = _m("^another target player (.+)$", s)
	if m != null and r._targets.size() == 1 and str(r._targets[0]["kind"]) == "PLAYER" and not (r._targets[0] as Dictionary).has("query"):
		var slot := r._targets.size()
		if not r._try("target player " + m.get_string(1)) or r._targets.size() != slot + 1 or str(r._targets[slot]["kind"]) != "PLAYER":
			return false
		(r._targets[slot] as Dictionary).erase("again")
		return true
	return false


static func amount(r: OracleIr, p: String) -> Variant:
	## "the number of red mana symbols in the sacrificed creature's mana cost"
	var m := _m("^the number of (white|blue|black|red|green) mana symbols in the sacrificed (?:creature|permanent|artifact)'s mana cost$", p)
	if m != null:
		return {"expr": "PAID_SYMBOLS", "color": OracleIr.COLOR_LETTERS[m.get_string(1).to_lower()]}
	## "Each player sacrifices a nontoken creature of their choice. Roll a d20 and add the toughness of the creature you sacrificed this way."
	m = _m("^the (power|toughness) of the creature you sacrificed this way$", p)
	if m != null and str(_last(r, "SACRIFICE").get("who", "")) == "EACH_PLAYER":
		_last(r, "SACRIFICE")["tally"] = "brim_gone"
		return {"expr": "TALLY", "key": "brim_gone", "stat": m.get_string(1).to_lower(), "mine": true}
	## "that creature's power" after "target player sacrifices a creature ..."
	m = _m("^that creature's (power|toughness|mana value)$", p)
	if m != null and _last(r, "AS_PLAYERS").get("do") is Array:
		var done: Array = _last(r, "AS_PLAYERS")["do"]
		if done.size() == 1 and str(done[0]["kind"]) == "SACRIFICE" and int(done[0]["params"].get("n", 1)) == 1 and str(_last(r, "AS_PLAYERS")["who"]).begins_with("TARGET_"):
			return {"expr": {"power": "SACRIFICED_POWER", "toughness": "SACRIFICED_TOUGHNESS", "mana value": "SACRIFICED_MV"}[m.get_string(1).to_lower()]}
	## "3 plus the amount of damage dealt to ~ this turn by other sources named ~"
	m = _m("^(?:(\\d+) plus )?the amount of damage dealt to ~ this turn by other sources named ~$", p)
	if m != null:
		return {"expr": "SUM", "of": [int(m.get_string(1)), {"expr": "HURT_BY_NAMESAKES"}]}
	return CrestWords.amount(r, p)


static func count(r: OracleIr, phrase: String) -> Variant:
	if _m("^damage dealt to ~ this turn by other sources named ~$", phrase) != null:
		return {"expr": "HURT_BY_NAMESAKES"}
	## "Sacrifice a creature. Return up to X cards ..., where X is the number of colors that creature was."
	if _m("^colors that creature was$", phrase) != null:
		for i in range(r._effects.size() - 1, -1, -1):
			if str(r._effects[i]["kind"]) == "SACRIFICE":
				var p: Dictionary = r._effects[i]["params"]
				p["tally"] = str(p.get("tally", "brim_was"))
				return {"expr": "TALLY_COLORS", "key": p["tally"]}
	## "Whenever one or more cards are put into your graveyard from your library, each opponent loses 1 life for each card type among those cards."
	if _m("^card types? among those cards$", phrase) != null and r._event_on == "CARD_TO_GY_ANY":
		return {"expr": "EVENT_TYPES"}
	return CrestWords.count(r, phrase)


static func condition(r: OracleIr, t: String) -> Dictionary:
	## "unless they have exactly three or exactly four cards in hand"
	var m := _m("^(?:they have|that player has) exactly (\\w+) or exactly (\\w+) cards in hand$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0 and OracleIr._num(m.get_string(2)) > 0:
		var who := r._that_player_who()
		return {"any": [m.get_string(1), m.get_string(2)].map(func(w: String) -> Dictionary:
			return {"done": {"expr": "OF_SEAT", "who": who, "n": {"query": {"zone": "HAND"}}}, "min": OracleIr._num(w), "max": OracleIr._num(w)})} if who != "" else {}
	## "~ attacked this combat"
	if _m("^~ attacked this combat$", t) != null:
		return {"attacked_combat": true}
	## "you had 200 or more cards in your starting deck"
	m = _m("^you had (\\d+) or more cards in your starting deck$", t)
	if m != null:
		return {"deck_began": int(m.get_string(1))}
	## "~ has loyalty counters on it"
	m = _m("^~ has (?:one or more )?(\\w+) counters on it$", t)
	if m != null and not SubtypeDb.is_creature_type(m.get_string(1)):
		return {"self_counter": m.get_string(1).to_lower()}
	## "you control a creature named Keeper of ~" (a name with its own in it)
	m = _m("^you (don't )?control a (creature|permanent|artifact|land) named (.*~.*)$", t)
	if m != null and r.own_name != "":
		var held := {"controls": {"type": m.get_string(2).to_lower(), "name": m.get_string(3).replace("~", r.own_name).to_lower(), "controller": "SOURCE_CONTROLLER"}, "min": 1}
		return {"not": held} if m.get_string(1) != "" else held
	## "~ is in your graveyard with three or more creature cards above it"
	m = _m("^~ is in your graveyard with (\\w+) or more (\\w+) cards above it$", t)
	if m != null:
		var over := _things(r, m.get_string(2))
		return {"yard_above": {"query": over, "min": OracleIr._num(m.get_string(1))}} if not over.is_empty() else {}
	return CrestWords.condition(r, t)


static func header(r: OracleIr, h: String) -> Dictionary:
	if _m("^(?:whenever )?the final chapter ability of a saga you control triggers$", h) != null:
		return {"on": "FINAL_CHAPTER", "scope": "ANY"}
	## "Whenever an attacking creature you control or a blocking creature an opponent controls dies, ..."
	var m := _m("^whenever an attacking creature you control or a blocking creature an opponent controls dies$", "whenever " + RegEx.create_from_string("(?i)^whenever ").sub(h, ""))
	if m != null:
		return {"on": "DIES", "scope": "ANY", "filter": {"type": "creature", "any": [{"attacking": true, "controller": "SOURCE_CONTROLLER"}, {"blocking": true, "controller": "OPPONENT"}]}}
	## "Whenever a creature of the chosen color deals damage to you or a white creature you control, ..."
	m = _m("^(?:whenever )?an? chosencolor (.+?) deals damage to you or an? (.+? you control)$", h)
	if m == null:
		m = _m("^(?:whenever )?an? (.+?) of the chosen color deals damage to you or an? (.+? you control)$", h)
	if m != null:
		var from := _things(r, m.get_string(1))
		var hurt := _things(r, m.get_string(2))
		if from.is_empty() or hurt.is_empty():
			return {}
		return {"on": "SOURCE_DAMAGE", "scope": "ANY", "from": {"q": from.merged({"color": "$chosen"})}, "to": {"any_of": [{"player": "YOU"}, {"object": hurt}]}, "object": "DEALER"}
	return CrestWords.header(r, h)


static func line(def: CardDefinition, t: String) -> Array:
	## "If a spell or ability an opponent controls causes you to discard ~, put it onto the battlefield (with two +1/+1 counters on it) instead of
	## putting it into your graveyard."
	var m := _m("^if a spell or ability an opponent controls causes you to discard ~, put it onto the battlefield(?: with (\\w+) (\\S+) counters on it)? instead of putting it into your graveyard\\.?$", t)
	if m != null:
		return [OracleIr._st({"scope": "NONE", "discard_lands": {"n": OracleIr._num(m.get_string(1)) if m.get_string(1) != "" else 0, "name": m.get_string(2) if m.get_string(2) != "" else "+1/+1"}})]
	## "As long as equipped creature's toughness is greater than its power, it assigns combat damage equal to its toughness rather than its power."
	m = _m("^as long as (equipped|enchanted) creature's toughness is greater than its power, it (.+)$", t)
	if m != null:
		var plain := OracleIr._read_clean(def, "%s creature %s" % [m.get_string(1).capitalize(), m.get_string(2)])
		if plain.size() != 1 or OracleIr.has_note(plain) or (plain[0].get("static", {}) as Dictionary).has("condition") or str(plain[0]["kind"]) != "STATIC":
			return []
		plain[0]["static"]["condition"] = {"host_is": {"pt_rel": "TOUGHER"}}
		return plain
	## "Whenever a player plays a land from exile or casts a spell from exile, ...": one ability for each
	m = _m("^whenever a player plays a land from exile or casts a spell from exile, (.+)$", t)
	if m != null:
		var one := OracleIr._read_clean(def, "Whenever a player plays a land from exile, " + m.get_string(1))
		var two := OracleIr._read_clean(def, "Whenever a player casts a spell from exile, " + m.get_string(1))
		return one + two if one.size() == 1 and two.size() == 1 and not OracleIr.has_note(one + two) else []
	return _ruled(def, t)


## Rules of one or two cards (each has its own key in the static's spec).
static func _ruled(def: CardDefinition, t: String) -> Array:
	## "If a spell or ability you control would counter a spell, instead exile that spell and you may play that card without paying its mana cost."
	if _m("^if a spell or ability you control would counter a spell, instead exile that spell and you may play that card without paying its mana cost\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "counters_taken": true})]
	## "If one or more creature tokens would be created under your control, that many 4/4 white Angel creature tokens with flying and vigilance are
	## created instead.", "If you would create a Fish token, create a 3/3 blue Shark creature token instead."
	var swap := _m("^if one or more (?:([a-z]+) )?tokens would be created under your control, that many (.+ tokens(?: with [^.]+)?) are created instead\\.?$", t)
	var single := swap == null
	if single:
		swap = _m("^if you would create an? ([a-z]+) token, create an? (.+ token(?: with [^.]+)?) instead\\.?$", t)
	if swap != null and not swap.get_string(2).to_lower().begins_with("of those"):
		var into := OracleIr.FarWords.token_rule(swap.get_string(1), swap.get_string(2), not single)
		return [OracleIr._st({"scope": "NONE", "tokens_into": into})] if not into.is_empty() else []
	## "If you would pay life while your library has at least that many cards in it, exile that many cards from the top of your library instead."
	if _m("^if you would pay life while your library has at least that many cards in it, exile that many cards from the top of your library instead\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "life_from_library": true})]
	## "If you would put one or more charge counters on an artifact you control, put twice that many charge counters on that artifact instead."
	var m := _m("^if you would put one or more (\\S+) counters on an? (.+?) you control, put twice that many \\1 counters on that [a-z]+ instead\\.?$", t)
	if m != null:
		var on := _things(OracleIr.new(), m.get_string(2))
		return [OracleIr._st({"scope": "NONE", "counter_repl": {"counter": m.get_string(1).to_lower(), "on": "query", "query": on, "yours": true, "factor": 2}})] if not on.is_empty() else []
	## "If tapped for mana, Plains produce {R}, Swamps produce {G}, ... instead of any other type."
	m = _m("^if tapped for mana, (.+) instead of any other type\\.?$", t)
	if m != null:
		var out: Array = []
		for piece in m.get_string(1).replace(", and ", ", ").split(", "):
			var one := _m("^(plains|islands|swamps|mountains|forests) produce (\\{[WUBRG]\\})$", str(piece))
			if one == null:
				return []
			var basic: String = one.get_string(1).to_lower() if one.get_string(1).to_lower() == "plains" else one.get_string(1).to_lower().trim_suffix("s")
			out.append(OracleIr._st({"scope": "NONE", "tap_mana": {"who": "ANY", "query": {"subtype": basic.capitalize()}, "instead": one.get_string(2).to_upper()}}))
		return out
	## "Enchanted creature gets +3/+3 unless it shares a color with the most common color among all permanents or a color tied for most common."
	m = _m("^(enchanted creature gets [+-]\\d+/[+-]\\d+) unless it shares a color with the most common color among all permanents or a color tied for most common\\.?$", t)
	if m != null:
		var bonus := OracleIr._read_clean(def, m.get_string(1))
		if bonus.size() != 1 or OracleIr.has_note(bonus) or str(bonus[0]["kind"]) != "STATIC" or (bonus[0]["static"] as Dictionary).has("condition"):
			return []
		bonus[0]["static"]["condition"] = {"not": {"host_common": true}}
		return bonus
	## "Creatures your opponents control with hexproof can be the targets of spells and abilities you control as though they didn't have hexproof."
	if _m("^creatures your opponents control with hexproof can be the targets? of spells and abilities you control as though they didn't have hexproof\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "through_hexproof": {"type": "creature"}})]
	## "Creatures can't attack a player unless that player cast a spell or put a nontoken permanent onto the battlefield during their last turn."
	if _m("^creatures can't attack a player unless that player cast a spell or put a nontoken permanent onto the battlefield during their last turn\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "no_attack_idle": true})]
	## "For each 1 damage that would be dealt to ~, if it has a +1/+1 counter on it, remove a +1/+1 counter from it and prevent that 1 damage."
	m = _m("^for each 1 damage that would be dealt to ~, if it has an? (\\S+) counter on it, remove an? \\1 counter from it and prevent that 1 damage\\.?$", t)
	if m != null:
		return [OracleIr._st({"scope": "NONE", "soaks": m.get_string(1).to_lower()})]
	## "Once during each of your turns, you may cast an enchantment spell by paying life equal to its mana value rather than paying its mana cost."
	m = _m("^once during each of your turns, you may cast an? ([a-z ,]+?) spell by paying life equal to its mana value rather than paying its mana cost\\.?$", t)
	if m != null:
		var kinds: Array = OracleIr.ZoneWords.spells(m.get_string(1).to_lower() + " spell")
		return [OracleIr._st({"scope": "NONE", "zone_play": {"zone": "CAST", "life": true, "once": true, "my_turn": true, "spells": kinds}})] if not kinds.is_empty() else []
	return CrestWords.line(def, t)
