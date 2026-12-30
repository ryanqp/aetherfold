extends RefCounted
## More one-of-a-kind sentences, amounts and lines, asked by BrimWords after its own: things true "as you cast ~" ("if you controlled a Mount
## as you cast ~"), tokens you may make as something else ("you may instead create that many tokens that are copies of enchanted permanent"),
## untap and draw steps with a string attached.
##
## What it writes is done by engine/abilities/crest_effects.gd. No class_name: preload it (HemWords.NookWords.BrimWords.CrestWords).

const DuneWords = preload("res://engine/cards/dune_words.gd")

## Whole texts in other words (ExtraWords.TEXT_SAME): [has to be in it, pattern, instead].
const TEXT_SAME := [
	["if they don't have any rad counters", "that player gets two rad counters if they don't have any rad counters\\.", "if that player has no rad counters, that player gets two rad counters."],
	["damage to that creature instead if you controlled", "(~ deals [^.]+? damage to that creature) instead if (you controlled [^.]+)\\.", "If $2, $1 instead."],
	["as you cast ~, it deals X plus 2", "(~ deals X damage to (target creature or planeswalker)\\. If you controlled [^.]+ as you cast ~, )it deals X plus 2 damage instead", "$1~ deals X plus 2 damage to that creature or planeswalker instead"],
	["end step and you skip your next draw step", "end step and you skip your next draw step", "end step. You skip your next draw step"],
	["with the chosen name or activates an ability of a source", "(Whenever an opponent )(casts a spell with the chosen name) or (activates an ability of a source with the chosen name), ([^\\n]+)", "$1$2, $4\n$1$3, $4"],
	["from your graveyard or activate an ability of a card in your graveyard", "(Whenever you )(cast a spell from your graveyard) or (activate an ability of a card in your graveyard), ([^\\n]+)", "$1$2, $4\n$1$3, $4"],
	["a creature you control or a creature spell you control becomes the target", "(Whenever )(a creature you control) or (a creature spell you control) (becomes the target of a spell or ability an opponent controls), ([^\\n]+)", "$1$2 $4, $5\n$1$3 $4, $5"],
	["other permanents phase out and whenever one or more other cards", "(Whenever one or more other permanents phase out) and w(henever one or more other cards are put into exile from anywhere), ([^\\n]+)", "$1, $3\nW$2, $3"],
	["for each fungus counter on that creature", "for each fungus counter on that creature", "for each fungus counter on it"],
	["If this mana is spent to cast a creature spell, that creature enters", "If this mana is spent to cast a creature spell, that creature enters", "If that mana is spent on a creature spell, it enters"],
	["put another +1/+1 counter on ~", "you may put another \\+1/\\+1 counter on ~", "you may put a +1/+1 counter on ~"],
	["counter on h", "([Rr]eturn ~ from your graveyard to the battlefield(?: tapped)? with an? \\S+ counter on )(?:her|him)\\b", "$1it"],
	["you may attach an Equipment you control to him", "Then you may attach an Equipment you control to him", "Then you may attach an Equipment you control to it"],
	["as long as it's an enchantment. Otherwise, prevent", "as long as it's an enchantment\\. Otherwise, prevent all damage that would be dealt by enchanted creature", "as long as it's an enchantment.\nAs long as enchanted creature isn't an enchantment, prevent all damage that would be dealt by enchanted creature"],
	["Choose a Dwarf you control. Attach any number", "Choose a Dwarf you control\\. Attach any number of Equipment you control to it", "Attach any number of Equipment you control to a Dwarf you control"],
	["mana value, power, or toughness equal to the chosen number", "with mana value, power, or toughness equal to the chosen number", "with the chosen number anywhere on it"],
	["spell with mana value 4, 5, or 6", "spell with mana value (\\d+), (\\d+), or (\\d+),", "spell with mana value from $1 to $3,"],
	["artifact creature card or Vehicle card", "artifact creature card or Vehicle card", "artifact creature or Vehicle card"],
	["another creature or a token. When you do", "sacrifice another creature or a token\\. When you do", "sacrifice another creature or token. When you do"],
	["without flying if {R} was spent", "(~ deals \\d+ damage to each creature without flying) if (\\{R\\} was spent to cast ~) and (\\d+ damage to each creature with flying) if (\\{G\\} was spent to cast ~)\\.", "If $2, $1. If $4, ~ deals $3."],
	["counter or a loyalty counter on it", "Put a \\+1/\\+1 counter or a loyalty counter on it", "Put your choice of a +1/+1 counter or a loyalty counter on it"],
	["loses 3 life, searches their library", "that player loses 3 life, searches their library for a card, puts it into their hand, then shuffles", "that player loses 3 life. That player searches their library for a card, puts it into their hand, then shuffles"],
	["becomes a green ~ creature", "~ Formula — When ~ enters, up to one other target creature loses all abilities and becomes a green ~ creature", "When ~ enters, up to one other target creature loses all abilities and becomes a green Lizard creature"],
	["has that base power and toughness, becomes that creature type", "Choose one\\. Until end of turn, target creature you control has that base power and toughness, becomes that creature type, and gains that ability\\.", "Choose one —"],
	["Turtle with hexproof", "• (\\d+/\\d+) Turtle with hexproof\\.", "• Until end of turn, target creature you control becomes a Turtle with base power and toughness $1 and gains hexproof."],
	["Spider with reach", "• (\\d+/\\d+) Spider with reach\\.", "• Until end of turn, target creature you control becomes a Spider with base power and toughness $1 and gains reach."],
	["Elephant with trample", "• (\\d+/\\d+) Elephant with trample\\.", "• Until end of turn, target creature you control becomes an Elephant with base power and toughness $1 and gains trample."],
	["until end of turn, ~ gets +1/+0 and creatures you control gain trample", "until end of turn, ~ gets \\+1/\\+0 and creatures you control gain trample", "~ gets +1/+0 until end of turn and creatures you control gain trample until end of turn"],
	["was cast from a graveyard, also put", "If ~ was cast from a graveyard, also put", "If ~ was cast from a graveyard, put"],
	["unless you sacrifice a creature other than ~", "unless you sacrifice a creature other than ~", "unless you sacrifice another creature"],
	["if it had one or more counters on it, you may put that number of", "you may put that number of \\+1/\\+1 counters on target creature", "you may put X +1/+1 counters on target creature, where X is the number of counters on it"],
	["turns face up all cards they own exiled with", "Each player turns face up all cards they own exiled with ~, then puts all permanent cards among them onto the battlefield", "Turn face up all cards exiled with ~. Each player puts all permanent cards they own exiled with ~ onto the battlefield"],
	["combat damage to that player this turn", "(Choose target opponent\\. Whenever a creature you control deals combat damage to )that player( this turn)", "$1an opponent$2"],
	["on that creature and each other creature you control that shares a creature type", "Whenever equipped creature attacks, put a \\+1/\\+1 counter on that creature and each other creature you control that shares a creature type with it", "Whenever equipped creature attacks, put a +1/+1 counter on equipped creature and each creature kin to it"],
	["attack each combat if able and attack a player other than you", "(creatures your opponents control attack each combat if able) and attack a player other than you if able", "$1"],
	["except it's a Vehicle artifact with crew", "it's a Vehicle artifact with crew (\\d+) and it loses all other card types", "it's a Vehicle artifact, it has crew $1, and it loses all other card types"],
	["and that much damage to up to one target creature", "It deals damage equal to the number of charge counters on it to target player and that much damage to up to one target creature", "~ deals X damage to target player and X damage to up to one target creature, where X is the number of charge counters on ~"],
	["causes you to discard cards this turn, return those cards", "causes you to discard cards this turn, return those cards from your graveyard to your hand", "causes you to discard a card this turn, return that card from your graveyard to your hand"],
	["equipped creature has \"Prevent all damage that would be dealt to ~.\"", "equipped creature has \"Prevent all damage that would be dealt to ~\\.\"", "prevent all damage that would be dealt to equipped creature."],
	["{T}: You may cast a spell with suspend from your hand. If you do, pay its suspend cost", "You may cast a spell with suspend from your hand\\. If you do, pay its suspend cost rather than its mana cost\\.", "You may cast a spell with suspend from your hand by paying its suspend cost."],
	["didn't attack or enter this turn. Untap those creatures", "put a \\+1/\\+1 counter on each creature you control that didn't attack or enter this turn\\. Untap those creatures\\.", "untap each creature you control that didn't attack or enter this turn. Put a +1/+1 counter on each of those creatures."],
	## (a new name goes last: "becomes ... named X")
	["Horror creature named Fenric", "becomes a 6/6 legendary Horror creature named Fenric and loses all abilities", "loses all abilities and becomes a legendary Horror creature with base power and toughness 6/6 named Fenric"],
	["named Mileva, the Stalwart", "it becomes a legendary creature named (Mileva, the Stalwart), it has (base power and toughness \\d/\\d), and it gains (\"[^\"]+)\\.\"", "it becomes a legendary creature with $2 and gains $3\" named $1."],
	["Equipment artifact named", "you may have ~ become (a legendary Equipment artifact named [^.]+)\\. If you do, it gains equip (\\{\\d\\}) and (\"[^\"]+)\" and loses all other abilities\\.",
		"you may have ~ become $1, losing its other abilities and gaining \"Equip $2\" and $3\"."],
	["Look at twice X cards from the top", "Look at twice X cards from the top of your library", "Look at the top twice X cards of your library"],
	["to that creature or planeswalker instead", "to that creature or planeswalker instead", "to that permanent instead"],
	["If you do, put twice that many", "(emove any number of \\S+ counters from among creatures you control)\\. If you do, put twice that many", "$1. Put twice that many"],
	["You may cast the copy. If you do, you lose", "You may cast the copy\\. If you do, (you lose \\d+ life)\\.", "You may cast the copy. If it was cast this way, $1."],
	["you may cast the exiled card without paying its mana cost. If you do, return ~", "If you do, return ~ to its owner's hand", "If it was cast this way, return ~ to its owner's hand"],
	["You may copy an instant or sorcery card in it. If you do", "(You may copy an? [^.]+ card in it\\.) If you do, (you may cast the copy)", "$1 $2"],
	["reveal your hand and put all land cards from it onto the battlefield. If you do", "reveal your hand and put all land cards from it onto the battlefield\\. If you do, discard your hand", "reveal your hand, put all land cards from it onto the battlefield, then discard your hand"],
	["When you do, up to that many target", "(sacrifice one or more [^.]+)\\. When you do, up to that many target", "$1. If any were sacrificed this way, up to that many target"],
	["up to three basic Forest cards instead of two", "(Then shuffle\\.)\\s+(?:Spell mastery — )?(If [^.]+, search your library for up to three basic Forest cards instead of two\\.)", "$2 $1"],
	["and has indestructible and \"Prevent all damage", "(As long as [^,]+, )(equipped creature) gets (\\S+) and has indestructible and \"Prevent all damage that would be dealt to (?:this creature|~)\\.\"",
		"$1$2 gets $3 and has indestructible.\n$1prevent all damage that would be dealt to $2."],
	["card put into your graveyard this way", "Whenever (a creature attacks) this turn, (it gets \\+1/\\+0 until end of turn for each [^.]+ card put into your graveyard this way)", "This turn, whenever $1, $2"],
	["exile that many cards from the bottom of your library", "exile that many cards from the bottom of your library", "exile the same number of cards from the bottom of your library"],
	["sacrificed this way, that creature gets an additional", "For each (\\w+) sacrificed this way, (that creature gets an additional \\S+ until end of turn)", "That is, $2 per $1 given up"],
	["that player draws three cards and gains control of", "that player draws three cards and gains control of ~", "that player draws three cards. That player gains control of ~"],
	["for each charge counter removed this way", "Add one mana of any color for each (\\S+) counter removed this way", "Add X mana in any combination of colors, where X is the number of $1 counters removed this way"],
	["unless that creature attacked this turn", "deals 2 damage to that player unless that creature attacked this turn", "deals 2 damage to that player unless enchanted creature attacked this turn"],
	["has indestructible and \"Prevent all damage", "(As long as you have 30 or more life, equipped creature )(gets \\S+ and has indestructible) and (\"Prevent all damage that would be dealt to [^\"]+\")", "$1$2.\n$1has $3"],
]


## The color whose mana symbols the event being read counts ("with one or more blue mana symbols in its mana cost").
static var pip_of := ""


static func _m(pattern: String, text: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(text)


static func _add(r: OracleIr, kind: String, params: Dictionary) -> bool:
	r._effects.append({"kind": kind, "params": params})
	return true


static func _things(r: OracleIr, words: String) -> Dictionary:
	var q := OracleIr.LateWords._things(r, words)
	return q if OracleIr.words_known(q) else {}


## Cards by their words: "nonland", "artifact creature".
static func _cards(r: OracleIr, words: String) -> Dictionary:
	var q: Variant = r._card_filter(words)
	return q if q is Dictionary and not (q as Dictionary).is_empty() and OracleIr.words_known(q) else {}


static func _last(r: OracleIr, kind: String) -> Dictionary:
	return r._effects[-1]["params"] if not r._effects.is_empty() and str(r._effects[-1]["kind"]) == kind else {}


static func _cond(r: OracleIr, words: String) -> Dictionary:
	var c: Dictionary = r._condition(words)
	return c if not c.is_empty() and OracleIr.words_known(c) else {}


static func sentence(r: OracleIr, s: String) -> bool:
	return _more_so(r, s) or _odd(r, s) or _taken(r, s) or _turns(r, s) or _yards(r, s) or _seats(r, s) or _boards(r, s) or _links(r, s) or DuneWords.sentence(r, s)


## Reads `s` as other sentences would be, then lets its effects carry `keys` too.
static func _with(r: OracleIr, s: String, keys: Dictionary) -> bool:
	var e0 := r._effects.size()
	if not r._clause(s) or r._effects.size() == e0:
		return false
	for i in range(e0, r._effects.size()):
		(r._effects[i]["params"] as Dictionary).merge(keys.duplicate(true))
	return true


## Little turns of phrase: groups, durations, whose choice it is.
static func _odd(r: OracleIr, s: String) -> bool:
	## "Attach any number of Equipment you control to a Dwarf you control.": the Dwarf is chosen as it's done, not targeted
	var m := _m("^attach any number of equipment you control to an? ([a-z]+) you control$", s)
	if m != null:
		var host := _things(r, m.get_string(1) + " you control")
		if host.is_empty() or not r._clause("attach any number of Equipment you control to target creature you control"):
			return false
		var at := r._targets.size() - 1
		r._targets[at] = {"id": at, "kind": "PERMANENT", "query": host, "chosen": true, "optional": true}
		r._effects.insert(r._effects.size() - 1, {"kind": "PICK_OBJECT", "params": {"slot": at, "query": host.duplicate(true), "who": "CONTROLLER"}})
		return true
	## "Untap each creature you control that didn't attack or enter this turn. Put a +1/+1 counter on each of those creatures."
	if _m("^untap each creature you control that didn't attack or enter this turn$", s) != null:
		return _add(r, "NOTE_GROUP", {"query": {"type": "creature", "controller": "SOURCE_CONTROLLER", "stayed_home": true, "none": [{"entered_this_turn": true}]}}) \
			and _add(r, "UNTAP_EACH", {"query": {"permanent": true, "picked": true}})
	if _m("^put a \\+1/\\+1 counter on each of those creatures$", s) != null and not _last(r, "NOTE_GROUP").is_empty():
		return _add(r, "PUT_COUNTER", {"name": "+1/+1", "n": 1, "each": {"permanent": true, "picked": true}})
	## "Exile any number of creatures you control, then return them to the battlefield under their owner's control. Then repeat this process X more times."
	m = _m("^exile any number of (.+? you control), then return them to the battlefield under their owner's control$", s)
	if m != null:
		var gone := _things(r, m.get_string(1))
		return not gone.is_empty() and _add(r, "DO_SOME", {"act": "EXILE", "any": true, "query": gone, "who": "CONTROLLER"}) and _add(r, "RETURN_MOVED", {"from": "EXILE", "to": "BATTLEFIELD"})
	if _m("^then repeat this process x more times$", s) != null and r._is_spell and not r._effects.is_empty():
		return _add(r, "AGAIN", {"do": r._effects.duplicate(true), "n": {"expr": "X"}})
	## "Target land you control becomes ... named Vitu-Ghazi."
	m = _m("^((?:it|~|target [a-z ]+?) (?:loses? all abilities and )?becomes? an? .+) named ([A-Z][A-Za-z',  -]+)$", s)
	if m != null and _with(r, m.get_string(1), {}) and str(r._effects[-1]["kind"]) == "PUMP" and r._effects[-1]["params"].get("change") is Dictionary \
			and str(r._effects[-1]["params"].get("duration", "")) == "PERMANENT":
		r._effects[-1]["params"]["change"]["name"] = m.get_string(2)
		return true
	## "You may have ~ become a legendary Equipment artifact named Everflame, Heroes' Legacy, losing its other abilities and gaining "Equip {3}" and "...""
	m = _m("^you may have ~ become (an? .+? named [A-Z][A-Za-z',  -]+), losing its other abilities and gaining \"([^\"]+)\" and \"([^\"]+)\"$", s)
	if m != null and r._clause("~ loses all abilities and becomes " + m.get_string(1)):
		return _give(_last(r, "PUMP"), "grant_text", m.get_string(2) + "\n" + m.get_string(3)) and OracleIr.ExtraWords._may(r, "Have ~ become %s?" % m.get_string(1))
	## "Gain control of target creature. ... ~ deals 2 damage to any other target." (another target than the ones before)
	m = _m("^(~ deals .+? damage to) any other target$", s)
	if m != null and not r._targets.is_empty():
		return r._clause(m.get_string(1) + " any target")
	## "Each creature you control that's a Wolf or a Werewolf deals damage equal to its power to that creature.": the one targeted before
	m = _m("^(each .+? deals damage equal to its power to) that creature$", s)
	if m != null and not r._targets.is_empty():
		var had := r._targets.size()
		var last_one := int(r._last_slot(range(had), ["PERMANENT"]))
		if last_one < 0 or not r._clause(m.get_string(1) + " target creature") or str(r._effects[-1]["kind"]) != "BITE" or r._targets.size() != had + 1:
			return false
		r._targets.pop_back()
		r._effects[-1]["params"]["to"] = [{"target": last_one}]
		return true
	## "Equipped creature fights up to one target creature an opponent controls."
	m = _m("^equipped creature fights ((?:up to one )?(?:another )?target .+)$", s)
	if m != null:
		var foe := r._target(m.get_string(1))
		return foe >= 0 and _add(r, "FIGHT", {"a": "HOST", "b": foe})
	## "~ fights that creature.": the one the event is about
	if _m("^(?:have )?~ fights? that creature$", s) != null and r._event_on in ["EV_TARGET", "ENTERS_BATTLEFIELD", "ATTACKS"] and r._targets.is_empty():
		return _add(r, "FIGHT", {"a": "SELF", "b": "TRIGGER_OBJECT"})
	## "You may put target creature card from that player's graveyard onto the battlefield under your control."
	m = _m("^put target (.+?) card from that player's graveyard onto the battlefield under your control$", s)
	if m != null and r._damaged_player:
		var body := _cards(r, m.get_string(1))
		var dead := r._add_target("CARD_IN_ZONE", body.merged({"zone": "GRAVEYARD", "controller": "OPPONENT"})) if not body.is_empty() else -1
		return dead >= 0 and _add(r, "RETURN_FROM_GRAVEYARD", {"target": dead, "to": "BATTLEFIELD", "under_my_control": true})
	## "Each player returns all cards with the same name as that spell from their graveyard to the battlefield."
	if _m("^each player returns all cards with the same name as that spell from their graveyard to the battlefield$", s) != null and r._spell_trigger:
		return _add(r, "AS_PLAYERS", {"who": "EACH_PLAYER", "link": "crest_seat", "do": [{"kind": "RETURN_ALL_GY", "params": {"query": {"same_name_as": "EVENT"}, "as_seat": true}}]})
	## "You may cast target card with the same name as that spell from your graveyard."
	if _m("^(?:you may )?cast target card with the same name as that spell from your graveyard$", s) != null and r._spell_trigger:
		var twin := r._add_target("CARD_IN_ZONE", {"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER", "limits": {"name": "EVENT"}})
		return twin >= 0 and _add(r, "CAST_EXILED", {"cards": "TARGET_%d" % twin, "pay": true})
	## "~ deals 3 damage to that player for each card of the chosen type revealed this way."
	m = _m("^~ deals (\\d+) damage to that player for each card of the chosen type revealed this way$", s)
	if m != null and _hand_shown(r).begins_with("TARGET_"):
		return _add(r, "DEAL_DAMAGE", {"n": {"expr": "HAND_LIKE", "who": _hand_shown(r), "query": {"card_type": "$chosen"}, "mult": int(m.get_string(1))}, "target": int(_hand_shown(r).substr(7))})
	if _m("^choose a card type$", s) != null and r._is_spell and r._effects.is_empty():
		return _add(r, "CHOOSE_KIND", {})
	## "That spell's controller reveals their hand, then discards each card with the same name as a card spliced onto that spell."
	if _m("^that spell's controller reveals their hand, then discards each card with the same name as a card spliced onto that spell$", s) != null and not _last(r, "COUNTER_SPELL").is_empty():
		var at0 := r._effects.size() - 1
		r._effects.insert(at0, {"kind": "NOTE_SPLICED", "params": {"target": int(_last(r, "COUNTER_SPELL")["target"])}})
		return _add(r, "STRIP_SPLICED", {})
	## "He deals damage equal to that Equipment's mana value divided as you choose among one, two, or three targets.": the one unattached to pay
	if _m("^(?:~|it|he|she) deals damage equal to that equipment's mana value divided as you choose among one, two, or three targets$", s) != null and r._no_event and not r._is_spell:
		return _add(r, "DAMAGE_DIVIDED", {"n": {"expr": "PAID_MV"}, "pool": "ANY", "max": 3})
	## "Exile that many cards from the bottom of your library."
	if _m("^exile the same number of cards from the bottom of your library$", s) != null and not r._is_spell:
		return _add(r, "EXILE_TOP", {"n": {"expr": "EVENT_AMOUNT"}, "bottom": true, "link": true})
	## "Reveal your hand, put all land cards from it onto the battlefield, then discard your hand."
	m = _m("^reveal your hand, put all (.+?) cards from it onto the battlefield, then discard your hand$", s)
	if m != null:
		var down := _cards(r, m.get_string(1))
		return not down.is_empty() and _add(r, "MOVE_ALL", {"to": "BATTLEFIELD", "query": down.merged({"zone": "HAND"})}) and r._clause("discard your hand")
	## "Until end of turn, you may activate loyalty abilities of Jace planeswalkers you control on any player's turn any time you could cast an instant."
	m = _m("^until end of turn, (you may activate loyalty abilities of [a-z]+ planeswalkers you control on any player's turn any time you could cast an instant)$", s)
	if m != null and not line(null, m.get_string(1)).is_empty():
		return _add(r, "WATCH", {"text": m.get_string(1).substr(0, 1).to_upper() + m.get_string(1).substr(1) + ".", "until": "END_OF_TURN"})
	## "At the beginning of your upkeep, sacrifice ~ unless you pay {10}. This cost is reduced by {2} for each basic land type among lands you control."
	m = _m("^this cost is reduced by \\{(\\d+)\\} for each (.+)$", s)
	if m != null and r._effects.size() == 2 and str(r._effects[0]["kind"]) == "PAY_OPTIONAL":
		var off: Variant = r._count_expr(m.get_string(2))
		if not off is Dictionary or not OracleIr.words_known(off):
			return false
		r._effects[0]["params"]["less"] = (off as Dictionary).merged({"mult": int(m.get_string(1))}, true)
		return true
	## "Tap those creatures and put a stun counter on each of them.": all the creatures that dealt the damage
	m = _m("^tap those creatures and put an? (\\S+) counter on each of them$", s)
	if m != null and r._event_on == "SOURCE_DAMAGE":
		return _add(r, "TAP_EACH", {"query": {"permanent": true, "event_group": true}}) and _add(r, "PUT_COUNTER", {"name": m.get_string(1).to_lower(), "n": 1, "each": {"permanent": true, "event_group": true}})
	## "You may sacrifice one or more Treasures. When you do, up to that many target creatures gain double strike until end of turn."
	m = _m("^(?:you may )?sacrifice one or more (.+)$", s)
	if m != null and not r._is_spell:
		var given := _things(r, m.get_string(1) + " you control")
		return not given.is_empty() and _add(r, "DO_SOME", {"act": "SACRIFICE", "any": true, "query": given, "who": "CONTROLLER", "counts": true})
	m = _m("^if any were sacrificed this way, up to that many (target creatures gain .+)$", s)
	if m != null and str(_last(r, "DO_SOME").get("act", "")) == "SACRIFICE":
		_last(r, "DO_SOME")["counts"] = true
		var one := r._reflexive("up to one " + m.get_string(1).replace("target creatures gain", "target creature gains"))
		if one.is_empty() or (one["params"]["ability"]["targets"] as Array).size() != 1:
			return false
		var slot0: Dictionary = one["params"]["ability"]["targets"][0]
		slot0.erase("optional")
		slot0.merge({"times": {"expr": "PICKED_NUMBER"}, "optional": true}, true)
		one["params"]["ability"]["effects"][0]["params"]["each_target"] = 0
		one["params"]["if_cond"] = {"done": {"expr": "PICKED_NUMBER"}, "min": 1}
		r._effects.append(one)
		return true
	## "Unattach up to one Equipment from a creature you control. ..."
	if _m("^unattach an equipment from a creature you control$", s) != null:
		return _boards(r, "you may " + s)
	## "Until your next upkeep, target noncreature artifact becomes an artifact creature with ..."
	m = _m("^until your next upkeep, (.+)$", s)
	if m != null:
		var e0 := r._effects.size()
		return r._clause(m.get_string(1) + " until end of turn") and r._new_durations(e0, {"until": "NEXT_UPKEEP"})
	## "Put a +1/+1 counter on equipped creature and each creature kin to it."
	if _m("^put a \\+1/\\+1 counter on equipped creature and each creature kin to it$", s) != null:
		return _add(r, "PUT_COUNTER", {"name": "+1/+1", "n": 1, "attached": true}) \
			and _add(r, "PUT_COUNTER", {"name": "+1/+1", "n": 1, "each": {"type": "creature", "controller": "SOURCE_CONTROLLER", "kin_of": "HOST", "not_host": true}})
	## "You gain control of all creatures of that type.": the type just chosen
	if _m("^you gain control of all creatures of that type$", s) != null and r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "CHOOSE_TYPE"):
		return _add(r, "GAIN_CONTROL", {"each": {"type": "creature", "subtype": "$chosen"}, "duration": "PERMANENT"})
	## "Enchanted permanent's controller sacrifices a nonland permanent of their choice, then that player loses 1 life."
	m = _m("^enchanted permanent's controller sacrifices an? (.+?) of their choice, then that player loses (\\d+) life$", s)
	if m != null:
		var what := _things(r, m.get_string(1))
		return not what.is_empty() and _add(r, "AS_PLAYERS", {"who": "HOST_CONTROLLER", "link": "crest_seat", "do": [
			{"kind": "SACRIFICE", "params": {"n": 1, "who": "CONTROLLER", "query": what, "as_seat": true}}, {"kind": "LOSE_LIFE", "params": {"n": int(m.get_string(2)), "who": "CONTROLLER", "as_seat": true}}]})
	## "That attacking player may tap or untap target permanent of their choice."
	if _m("^that (?:attacking )?player may tap or untap target permanent(?: of their choice)?$", s) != null and r._event_on == "EV_ATTACK":
		var slot := r._target("target permanent")
		if slot < 0:
			return false
		r._targets[slot]["picker"] = "TRIGGER_PLAYER"
		return _add(r, "AS_PLAYERS", {"who": "TRIGGER_PLAYER", "link": "crest_seat", "may": true, "prompt": "Tap or untap that permanent?",
			"do": [{"kind": "TAP_OR_UNTAP", "params": {"target": slot, "as_seat": true}}]})
	## "Any number of target players may each search their library for a basic land card, put it onto the battlefield under their control, then shuffle."
	m = _m("^any number of target players may each (search their library for .+?, put it onto the battlefield) under their control, then shuffle$", s)
	if m != null:
		var t0 := r._targets.size()
		if not r._clause("target player may %s, then shuffle" % m.get_string(1)) or r._targets.size() != t0 + 1:
			return false
		(r._targets[t0] as Dictionary).merge({"any_number": true, "optional": true, "count": 1}, true)
		r._effects[-1]["params"]["each_target"] = t0
		return true
	## "Put target card from a graveyard on your choice of the top or bottom of its owner's library."
	if _m("^put target card from a graveyard on your choice of the top or bottom of its owner's library$", s) != null:
		var gone := r._add_target("CARD_IN_ZONE", {"zone": "GRAVEYARD"})
		return gone >= 0 and _add(r, "EITHER_END", {"target": gone})
	## "Look at twice X cards from the top of your library."
	if _m("^look at twice x cards from the top of your library$", s) != null:
		if not r._clause("look at the top X cards of your library") or not _last(r, "SHOW").get("n") is Dictionary:
			return false
		var twice: Dictionary = (_last(r, "SHOW")["n"] as Dictionary).duplicate(true)
		twice["mult"] = 2
		_last(r, "SHOW")["n"] = twice
		return true
	## "You may sacrifice another creature or token." (what "When you do" then looks at)
	if _m("^you may sacrifice another creature or token$", s) != null:
		if not r._clause("you may sacrifice another creature") or not _last(r, "PAY_OPTIONAL").get("opt_cost") is Dictionary:
			return false
		_last(r, "PAY_OPTIONAL")["opt_cost"]["query"] = {"any": [{"type": "creature"}, {"token": true}]}
		return true
	## "Each time target permanent would deal damage to a permanent or player this turn, it deals double that damage to that permanent or player instead."
	if _m("^each time target permanent would deal damage to a permanent or player this turn, it deals double that damage to that permanent or player instead$", s) != null:
		var loud := r._target("target permanent")
		return loud >= 0 and _add(r, "DEALS_DOUBLE", {"target": loud})
	## "Turn face up all cards exiled with ~."
	if _m("^turn face up all cards exiled with ~$", s) != null:
		return _add(r, "SHOW_EXILED", {})
	## "Put four +1/+1 counters on each artifact that became a creature this way."
	m = _m("^(put .+? counters on )each artifact that became a creature this way$", s)
	if m != null and not _last(r, "BECOME_CREATURE").is_empty():
		var became := _last(r, "BECOME_CREATURE")
		if became.has("target"):
			return _with(r, m.get_string(1) + "it", {})
		if not became.get("each") is Dictionary:
			return false
		r._effects.insert(r._effects.size() - 1, {"kind": "NOTE_GROUP", "params": {"query": (became["each"] as Dictionary).duplicate(true)}})
		return _with(r, m.get_string(1) + "each artifact you control", {}) and _give(r._effects[-1]["params"], "each", {"permanent": true, "picked": true})
	return false


## What the sentence before it exiled, cast, revealed or took.
static func _taken(r: OracleIr, s: String) -> bool:
	## "That player exiles that many cards from the top of their library. You may play those cards this turn."
	if _m("^you may play those cards this turn$", s) != null and _last(r, "AS_PLAYERS").get("do") is Array:
		var does: Array = _last(r, "AS_PLAYERS")["do"]
		return does.size() == 1 and str(does[0]["kind"]) == "EXILE_TOP" and _add(r, "PERMIT", {"cards": "IT", "who": "CONTROLLER", "until": "TURN"})
	## "You may cast the copy. If you do, you lose 2 life.", "You may cast the exiled card without paying its mana cost. If you do, return ~ to ..."
	var m := _m("^if it was cast this way, (.+)$", s)
	if m != null and not _last(r, "CAST_EXILED").is_empty():
		return _with(r, m.get_string(1), {"if_cond": {"done": {"expr": "CASTS_DONE"}, "min": 1}})
	## "Choose an exiled card an opponent owns with a void counter on it. You may play it this turn without paying its mana cost."
	m = _m("^choose an exiled card an opponent owns with an? (\\S+) counter on it$", s)
	if m != null:
		return _add(r, "PICK_EXILED", {"cards": "FOES_WITH:" + m.get_string(1).to_lower(), "n": 1})
	if _m("^you may play it this turn without paying its mana cost$", s) != null and str(_last(r, "PICK_EXILED").get("cards", "")).begins_with("FOES_WITH:"):
		return _add(r, "PERMIT", {"cards": "IT", "who": "CONTROLLER", "until": "TURN", "free": true})
	## "Exile up to one target black card from your graveyard and copy it. You may cast the copy."
	m = _m("^exile ((?:up to one )?target .+? card from your graveyard) and copy it$", s)
	if m != null:
		return r._clause("exile " + m.get_string(1)) and _add(r, "COPY_CARD", {"cards": "TARGET_%d" % (r._targets.size() - 1)})
	if _m("^(?:you may )?cast the copy$", s) != null and str(r._effects[-1]["kind"] if not r._effects.is_empty() else "") == "COPY_CARD":
		return _add(r, "CAST_EXILED", {"cards": "IT", "pay": true})
	## "You may cast a spell with suspend from your hand by paying its suspend cost."
	if _m("^(?:you may )?cast a spell with suspend from your hand by paying its suspend cost$", s) != null:
		return _add(r, "CAST_EXILED", {"cards": "HANDS:CONTROLLER", "filter": {"keyword": "Suspend"}, "instead": "SUSPEND", "pay": true})
	## "Exile target nonland permanent and the top card of your library. For each of those cards, its owner may play it until the end of their next turn."
	m = _m("^exile (target .+?) and the top card of your library$", s)
	if m != null:
		return r._clause("exile " + m.get_string(1)) and _add(r, "EXILE_TOP", {"n": 1})
	if _m("^for each of those cards, its owner may play it until the end of their next turn$", s) != null and not _last(r, "EXILE_TOP").is_empty():
		return _add(r, "PERMIT", {"cards": "ALL", "who": "OWNER", "until": "NEXT_TURN"})
	## "Remove any number of +1/+1 counters from among creatures you control. If you do, put twice that many +1/+1 counters on ~."
	m = _m("^(?:you may )?remove any number of (\\S+) counters from among creatures you control$", s)
	if m != null:
		return _add(r, "TAKE_COUNTERS", {"name": m.get_string(1).to_lower(), "any": true, "up_to": true, "each": {"type": "creature", "controller": "SOURCE_CONTROLLER"}})
	m = _m("^put twice that many (\\S+) counters on ~$", s)
	if m != null and not _last(r, "TAKE_COUNTERS").is_empty():
		return _add(r, "PUT_COUNTER", {"self": true, "name": m.get_string(1).to_lower(), "n": {"expr": "COUNTERS_REMOVED", "mult": 2}})
	## "For each delay counter removed this way, you lose 1 life unless you pay {1}{W}."
	m = _m("^for each \\S+ counter removed this way, you lose (\\d+) life unless you pay ((?:\\{[^}]+\\})+)$", s)
	if m != null and not _last(r, "REMOVE_COUNTERS").is_empty():
		return _add(r, "EACH_UNPAID", {"n": {"expr": "COUNTERS_REMOVED"}, "life": int(m.get_string(1)), "cost": m.get_string(2)})
	## "If ~ deals damage to you this way, tap it."
	if _m("^if ~ deals damage to you this way, tap it$", s) != null and not _last(r, "DEAL_DAMAGE").is_empty():
		return _add(r, "TAP", {"self": true, "if_cond": {"done": {"expr": "DAMAGE_DEALT"}, "min": 1}})
	## "Whenever a creature attacks this turn, it gets +1/+0 until end of turn for each creature card put into your graveyard this way."
	m = _m("^this turn, (whenever a creature attacks), it gets \\+1/\\+0 until end of turn for each (.+?) card put into your graveyard this way$", s)
	if m != null and not _last(r, "MILL").is_empty():
		var dug := _cards(r, m.get_string(2))
		return not dug.is_empty() and _add(r, "WATCH_N", {"text": m.get_string(1).substr(0, 1).to_upper() + m.get_string(1).substr(1) + ", it gets +%N%/+0 until end of turn.", "n": {"expr": "MILLED", "query": dug}})
	## "Search target opponent's library for an instant or sorcery card. You may cast that card without paying its mana cost. Then that player shuffles."
	m = _m("^search target opponent's library for an? (.+?) card$", s)
	if m != null:
		var kind := _cards(r, m.get_string(1))
		var whose := r._target("target opponent")
		return not kind.is_empty() and whose >= 0 and _add(r, "FIND_IN", {"who": "TARGET_%d" % whose, "filter": kind})
	if _m("^you may cast that card without paying its mana cost$", s) != null and not _last(r, "FIND_IN").is_empty():
		return _add(r, "CAST_EXILED", {"cards": "LOOKED"})
	if _m("^then that player shuffles$", s) != null and str(_last(r, "CAST_EXILED").get("cards", "")) == "LOOKED" and r._targets.size() == 1:
		return _add(r, "SHUFFLE_OF", {"who": "TARGET_0"})
	## "Target opponent reveals their hand. You may cast an instant or sorcery spell from among those cards without paying its mana cost."
	m = _m("^you may cast an? (?:(.+?) )?spell from among those cards without paying its mana cost$", s)
	if m != null and _hand_shown(r) != "":
		var like := _cards(r, m.get_string(1)) if m.get_string(1) != "" else {}
		return (m.get_string(1) == "" or not like.is_empty()) and _add(r, "CAST_EXILED", {"cards": "HANDS:" + _hand_shown(r)}.merged({"filter": like} if not like.is_empty() else {}))
	## "You may copy an instant or sorcery card in it. If you do, you may cast the copy without paying its mana cost."
	m = _m("^you may copy an? (.+?) card in it$", s)
	if m != null and _hand_shown(r) != "":
		var one := _cards(r, m.get_string(1))
		return not one.is_empty() and _add(r, "PICK_EXILED", {"cards": "HANDS:" + _hand_shown(r), "filter": one, "n": 1, "may": true}) and _add(r, "COPY_CARD", {"cards": "PICKED"})
	if _m("^(?:you may )?cast the copy without paying its mana cost$", s) != null and not _last(r, "COPY_CARD").is_empty():
		return _add(r, "CAST_EXILED", {"cards": "IT"})
	## "Return that card to the battlefield under its owner's control at the beginning of the next end step.": the one sacrificed to pay
	if _m("^return that card to the battlefield under its owner's control at the beginning of the next end step$", s) != null and r._effects.is_empty() and not r._is_spell and r._no_event:
		return _add(r, "DELAY", {"step": "END", "whose": "ANY", "action": "RETURN_SACRIFICED", "ref": "PAID"})
	## "Put target face-up card they own in exile on the bottom of their library."
	if _m("^put target face-up card they own in exile on the bottom of their library$", s) != null and r._damaged_player:
		var ex := r._add_target("CARD_IN_ZONE", {"zone": "EXILE", "controller": "OPPONENT", "face_up": true})
		return ex >= 0 and _add(r, "GRAVE_CARD_MOVE", {"target": ex, "to": "LIBRARY_BOTTOM"})
	## "If it doesn't have suspend, it gains suspend.", after exiling it with time counters
	if _m("^if it doesn't have suspend, it gains suspend$", s) != null and (_last(r, "GRAVE_CARD_MOVE").get("counters", {}) as Dictionary).has("time"):
		return _add(r, "SUSPEND_CARD", {"n": 0, "cards": "IT"})
	return false


## Whose hand the sentence before it showed, as an AbilityExecutor._players_for word; "" for none.
static func _hand_shown(r: OracleIr) -> String:
	var p := _last(r, "SEARCH")
	return str(p["whose"]) if p.get("zones", []) == ["HAND"] and not p.has("picks") and p.get("whose") is String else ""


## More of what was just given: "That creature gets an additional -3/-3 until end of turn if you controlled a Faerie as you cast ~."
static func _more_so(r: OracleIr, s: String) -> bool:
	var m := _m("^(.+?) (gets?) an additional ([+-]\\S+/[+-]\\S+ until end of turn)(?: if (.+))?$", s)
	if m != null:
		var when := {}
		if m.get_string(4) != "":
			when = _cond(r, m.get_string(4))
			if when.is_empty():
				return false
		return _with(r, "%s %s %s" % [m.get_string(1), m.get_string(2), m.get_string(3)], {"if_cond": when} if not when.is_empty() else {})
	## "For each Spirit sacrificed this way, that creature gets an additional +3/+0 until end of turn."
	m = _m("^that is, (that creature gets) an additional \\+(\\d+)/\\+(\\d+) until end of turn per (\\w+) given up$", s)
	if m != null:
		var like := _things(r, m.get_string(4))
		var each := {"expr": "PAID_FITS", "query": like}
		var p := _last(r, "PUMP").duplicate(true)
		if like.is_empty() or not p.has("target") or not _add(r, "PUMP", p):
			return false
		p = _last(r, "PUMP")
		for row in [["power", 2], ["toughness", 3]]:
			var by := int(m.get_string(int(row[1])))
			p[row[0]] = each.duplicate(true).merged({"mult": by}, true) if by != 0 else 0
		return true
	return false


## Turns: what is so during the extra one, steps skipped.
static func _turns(r: OracleIr, s: String) -> bool:
	## "Take an extra turn after this one. During that turn, damage can't be prevented."
	var m := _m("^during that turn, (damage can't be prevented|power-up abilities can't be activated)$", s)
	if m != null and not _last(r, "EXTRA_TURN").is_empty():
		var rules: Array = _last(r, "EXTRA_TURN").get_or_add("marks", [])
		rules.append("no_prevention" if m.get_string(1).to_lower().begins_with("damage") else "no_power_up")
		return true
	return false


## Graveyards.
static func _yards(r: OracleIr, s: String) -> bool:
	## "Return an enchantment card from your graveyard to your hand for each card revealed this way."
	var m := _m("^return an? (.+?) card from your graveyard to your hand for each card revealed this way$", s)
	if m != null:
		if not r._clause("return up to X %s cards from your graveyard to your hand, where X is the number of cards revealed this way" % m.get_string(1)):
			return false
		if not _last(r, "DO_SOME").is_empty():
			_last(r, "DO_SOME")["must"] = true
		return true
	## "If you discard a land card this way, put it from your graveyard onto the battlefield tapped."
	m = _m("^if you discard an? (.+?) card this way, put it from your graveyard onto the battlefield( tapped)?$", s)
	if m != null and _last(r, "DISCARD").has("n"):
		var q := _cards(r, m.get_string(1))
		if q.is_empty():
			return false
		var key := str(_last(r, "DISCARD").get_or_add("tally", "crest_gone"))
		return _add(r, "FALLEN_BACK", {"key": key, "n": 1, "query": q, "yours": true}.merged({"tapped": true} if m.get_string(2) != "" else {}))
	## "If the gift was promised, return a creature card put into your graveyard this way to the battlefield under your control."
	m = _m("^return an? (.+?) card put into your graveyard this way to the battlefield under your control$", s)
	if m != null and not _last(r, "DESTROY_ALL").is_empty():
		var back := _cards(r, m.get_string(1))
		if back.is_empty():
			return false
		var dead := str(_last(r, "DESTROY_ALL").get_or_add("tally", "crest_gone"))
		return _add(r, "FALLEN_BACK", {"key": dead, "n": 1, "query": back, "yours": true})
	## "Separate all creature cards in your graveyard into two piles. Exile the pile of an opponent's choice and return the other to the battlefield."
	m = _m("^separate all (.+?) cards in your graveyard into two piles$", s)
	if m != null:
		var split := _cards(r, m.get_string(1))
		return not split.is_empty() and _add(r, "YARD_PILES", {"query": split})
	if _m("^exile the pile of an opponent's choice and return the other to the battlefield$", s) != null:
		return not _last(r, "YARD_PILES").is_empty()
	## "Exile target nonland card from your graveyard with two time counters on it. If it doesn't have suspend, it gains suspend."
	m = _m("^exile (target (?:[a-z]+ )?card from your graveyard) with (\\w+) time counters on it$", s)
	if m != null and OracleIr._num(m.get_string(2)) > 0:
		return r._clause("exile " + m.get_string(1)) and _add(r, "SUSPEND_CARD", {"n": OracleIr._num(m.get_string(2)), "has": true, "cards": "IT"})
	if _m("^if it doesn't have suspend, it gains suspend$", s) != null and not _last(r, "SUSPEND_CARD").is_empty():
		_last(r, "SUSPEND_CARD").erase("has")
		return true
	## "Return target card from your graveyard to your hand if it shares a card type with the card exiled this way."
	m = _m("^(return target card from your graveyard to your hand) if it shares a card type with the card exiled this way$", s)
	if m != null:
		var t0 := r._targets.size()
		return _with(r, m.get_string(1), {"if_cond": {"done": {"expr": "SHARED_WITH_PAID", "target": t0}, "min": 1}})
	## "Return all other Klingon and Warrior creature cards from your graveyard to the battlefield.": but for what was just sacrificed
	m = _m("^return all other ([A-Z][a-z]+) and ([A-Z][a-z]+) creature cards from your graveyard to the battlefield$", s)
	if m != null and SubtypeDb.is_creature_type(m.get_string(1)) and SubtypeDb.is_creature_type(m.get_string(2)):
		return _add(r, "MOVE_ALL", {"to": "BATTLEFIELD", "query": {"zone": "GRAVEYARD", "type": "creature", "subtype_any": [m.get_string(1), m.get_string(2)], "not_paid": true}})
	return false


## Each player, and what others own.
static func _seats(r: OracleIr, s: String) -> bool:
	## "You and those players each draw a card, then discard a card at random.": the ones attacked
	if _m("^you and those players each draw a card, then discard a card at random$", s) != null and r._event_on == "EV_ATTACK":
		return _add(r, "DRAW", {"n": 1}) and _add(r, "DRAW", {"n": 1, "who": "DEFENDER"}) \
			and _add(r, "DISCARD", {"n": 1, "who": "CONTROLLER", "random": true}) and _add(r, "DISCARD", {"n": 1, "who": "DEFENDER", "random": true})
	## "Each player returns all creature cards of a type chosen this way from their graveyard to the battlefield."
	if _m("^each player returns all creature cards of a type chosen this way from their graveyard to the battlefield$", s) != null and str(_last(r, "SEATS_NAME").get("what", "")) == "TYPE":
		return _add(r, "RETURN_ALL_GY", {"everyones": true, "owners": true, "query": {"type": "creature", "named_type": true}})
	## "Starting with you, each player may choose an artifact or enchantment you don't control. Destroy each permanent chosen this way."
	var m := _m("^starting with you, each player may choose an? (.+?) you don't control$", s)
	if m != null:
		var open := _things(r, m.get_string(1) + " you don't control")
		return not open.is_empty() and _add(r, "SEATS_PICK", {"query": open})
	if _m("^destroy each permanent chosen this way$", s) != null and not _last(r, "SEATS_PICK").is_empty():
		return _add(r, "DESTROY_ALL", {"query": {"permanent": true, "picked": true}})
	## "Target creature's controller sacrifices it, then creates X 1/1 ... creature tokens, where X is that creature's power."
	m = _m("^target creature's controller sacrifices it, then creates (X .+? creature tokens?), where X is that creature's (power|toughness)$", s)
	if m != null:
		var at := r._target("target creature")
		if at < 0:
			return false
		_add(r, "SACRIFICE", {"target": at, "who": "CONTROLLER_OF_TARGET_%d" % at, "tally": "crest_gone"})
		if not r._clause("create " + m.get_string(1).replace("X ", "two ").replace("x ", "two ")) or _last(r, "CREATE_TOKEN").is_empty():
			return false
		_last(r, "CREATE_TOKEN").merge({"count": {"expr": "TALLY", "key": "crest_gone", "stat": m.get_string(2).to_lower()}, "for": "CONTROLLER_OF_TARGET_%d" % at}, true)
		return true
	## "Target player activates a mana ability of each land they control. Then that player loses all unspent mana and you add the mana lost this way."
	if _m("^target player activates a mana ability of each land they control$", s) != null:
		var who := r._target("target player")
		return who >= 0 and _add(r, "DRAIN_LANDS", {"who": "TARGET_%d" % who})
	if _m("^(?:then )?that player loses all unspent mana and you add the mana lost this way$", s) != null:
		return not _last(r, "DRAIN_LANDS").is_empty()
	return false


## The battlefield.
static func _boards(r: OracleIr, s: String) -> bool:
	## "Destroy target nonartifact creature that player controls of their choice."
	var m := _m("^(destroy|exile|tap) (target .+? that player controls) of their choice$", s)
	if m != null:
		var at := r._targets.size()
		if not r._clause("%s %s" % [m.get_string(1), m.get_string(2)]) or r._targets.size() != at + 1:
			return false
		r._targets[at]["picker"] = "TRIGGER_PLAYER"
		return true
	## "Put a +1/+1 counter on each of any number of target creatures and a charge counter on each of any number of target artifacts."
	m = _m("^put an? (\\S+) counter on each of any number of target ([a-z]+)s and an? (\\S+) counter on each of any number of target ([a-z]+)s$", s)
	if m != null:
		for row in [[1, 2], [3, 4]]:
			var slot := r._target("target " + m.get_string(int(row[1])))
			if slot < 0:
				return false
			(r._targets[slot] as Dictionary).merge({"any_number": true, "optional": true, "count": 1}, true)
			_add(r, "PUT_COUNTER", {"name": m.get_string(int(row[0])).to_lower(), "n": 1, "target": slot, "each_target": slot})
		return true
	## "It blocks each attacking creature this turn if able."
	if _m("^it blocks each attacking creature this turn if able$", s) != null and str(_last(r, "MARK_TURN").get("mark", "")) == "block_any_turn":
		return _add(r, "MARK_TURN", {"target": int(_last(r, "MARK_TURN")["target"]), "mark": "block_each_turn"})
	## "You may unattach an Equipment from a creature you control. If you do, tap that creature ..."
	if _m("^you may unattach an equipment from a creature you control$", s) != null:
		var off := r._add_target("PERMANENT", {"type": "creature"})
		(r._targets[off] as Dictionary).merge({"chosen": true, "optional": true})
		return _add(r, "UNHITCH", {"slot": off})
	m = _m("^if you do, (tap that creature) and (it gains .+)$", s)
	if m != null and not _last(r, "UNHITCH").is_empty():
		var to := {"target": int(_last(r, "UNHITCH")["slot"])}
		return _add(r, "TAP", to) and r._clause(m.get_string(2))
	## "For each kind of counter on permanents you control, you may put your choice of a +1/+1 counter or a counter of that kind on ~."
	if _m("^for each kind of counter on permanents you control, you may put your choice of a \\+1/\\+1 counter or a counter of that kind on ~$", s) != null:
		return _add(r, "KINDS_ON", {})
	## "~ deals damage to target creature equal to the number of creatures you control in excess of the number of creatures target opponent controls."
	m = _m("^~ deals damage to (target creature) equal to the number of creatures you control in excess of the number of creatures target opponent controls$", s)
	if m != null:
		var hit := r._target(m.get_string(1))
		var foe := r._target("target opponent")
		var over := {"expr": "MAX", "of": [0, {"expr": "MINUS", "of": [{"query": {"type": "creature", "controller": "SOURCE_CONTROLLER"}},
			{"expr": "OF_SEAT", "who": "TARGET_%d" % foe, "n": {"query": {"type": "creature", "controller": "SOURCE_CONTROLLER"}}}]}]}
		return hit >= 0 and foe >= 0 and _add(r, "DEAL_DAMAGE", {"n": over, "target": hit})
	## "Each opponent sacrifices a permanent of their choice that shares a card type with it."
	if _m("^each opponent sacrifices a permanent of their choice that shares a card type with it$", s) != null:
		return _add(r, "SACRIFICE", {"n": 1, "who": "EACH_OPPONENT", "query": {"permanent": true, "like_event": true}})
	## "It gets +1/+0 until end of turn for each other attacking creature that shares a creature type with it."
	m = _m("^it gets \\+1/\\+0 until end of turn for each other attacking creature that shares a creature type with it$", s)
	if m != null and r._event_on in ["ATTACKS", "EV_ATTACK"]:
		return r._clause("it gets +1/+0 until end of turn") and _give(_last(r, "PUMP"), "power", {"expr": "KIN_FIGHTING"})
	## "That player taps an untapped artifact, creature, or land they control for each fade counter on ~."
	m = _m("^that player taps an untapped artifact, creature, or land they control for each (\\S+) counter on ~$", s)
	if m != null and r._that_player_who() != "":
		return _add(r, "DO_SOME", {"act": "TAP", "zone": "BATTLEFIELD", "n": {"expr": "SELF_COUNTERS", "name": m.get_string(1).to_lower()}, "must": true, "who": r._that_player_who(),
			"query": {"type_any": ["artifact", "creature", "land"], "tapped": false}})
	## "Destroy X target Mountains. ~ deals damage to each creature and each player equal to the number of Mountains put into a graveyard this way."
	m = _m("^~ deals damage to each creature and each player equal to the number of ([A-Z][a-z]+)s put into a graveyard this way$", s)
	if m != null and not _last(r, "DESTROY").is_empty() and SubtypeDb.canonical(m.get_string(1)) != "":
		var key := str(_last(r, "DESTROY").get_or_add("tally", "crest_gone"))
		var n := {"expr": "TALLY", "key": key, "died": true, "query": {"subtype": SubtypeDb.canonical(m.get_string(1))}}
		return _add(r, "DEAL_DAMAGE_EACH", {"n": n, "query": {"type": "creature"}}) and _add(r, "DEAL_DAMAGE", {"n": n.duplicate(true), "who": "EACH_PLAYER"})
	## "Destroy each nonland permanent with mana value X whose controller was dealt combat damage by ~ this turn."
	m = _m("^destroy each (.+?) with mana value X whose controller was dealt combat damage by ~ this turn$", s)
	if m != null:
		var struck := _things(r, m.get_string(1))
		return not struck.is_empty() and _add(r, "DESTROY_ALL", {"query": struck.merged({"seat_struck": true, "limits": {"mv": {"expr": "X"}}})})
	## "Put a time counter on it for each suspended card you own and each other permanent you control with a time counter on it."
	m = _m("^put a time counter on (?:it|~) for each suspended card you own and each (other permanent you control with a time counter on it)$", s)
	if m != null:
		var ticking := _things(r, m.get_string(1))
		return not ticking.is_empty() and _add(r, "PUT_COUNTER", {"self": true, "name": "time", "n": {"expr": "SUM", "of": [{"expr": "SUSPENDED"}, {"query": ticking}]}})
	return false


static func _give(p: Dictionary, key: String, v: Variant) -> bool:
	if p.is_empty():
		return false
	p[key] = v
	return true


## What leans on the sentence or the cost before it.
static func _links(r: OracleIr, s: String) -> bool:
	## "Look at the top eight cards of your library. Exile four of them at random, then put the rest on top of your library in any order."
	var m := _m("^exile (\\w+) of them at random, then put the rest on top of your library in any order$", s)
	if m != null and not _last(r, "SHOW").is_empty() and OracleIr._num(m.get_string(1)) > 0:
		return _add(r, "SHOWN_PUT", {"cards": "LEFT", "pick": [{"n": OracleIr._num(m.get_string(1)), "random": true}], "to": "EXILE"}) \
			and _add(r, "SHOWN_PUT", {"cards": "LEFT", "to": "TOP", "order": "ANY"})
	## "Reveal the top card of your library. If it's a land card, put it into your graveyard and repeat this process."
	m = _m("^if it's an? ([a-z]+) card, put it into your graveyard and repeat this process$", s)
	if m != null and int(_last(r, "SHOW").get("n", 0)) == 1:
		var show := _last(r, "SHOW")
		show.erase("n")
		show["until"] = {"filter": {"none": [{"type": m.get_string(1).to_lower()}]}, "n": 1}
		return _add(r, "SHOWN_PUT", {"cards": "LEFT", "to": "GRAVEYARD"})
	## "You may reveal your hand and put all land cards from it onto the battlefield. If you do, discard your hand."
	m = _m("^you may reveal your hand and put all ([a-z]+) cards from it onto the battlefield$", s)
	if m != null:
		return _add(r, "MOVE_ALL", {"to": "BATTLEFIELD", "query": {"zone": "HAND", "type": m.get_string(1).to_lower()}}) \
			and OracleIr.ExtraWords._may(r, "Reveal your hand and put all %s cards from it onto the battlefield?" % m.get_string(1).to_lower())
	if _m("^if you do, discard your hand$", s) != null and not _last(r, "MOVE_ALL").is_empty() and str(_last(r, "MOVE_ALL")["query"].get("zone", "")) == "HAND":
		var link: Variant = _last(r, "MOVE_ALL").get("if_link")
		return link != null and r._clause("discard your hand") and _give(r._effects[-1]["params"], "if_link", link)
	## "Choose a color. Target player adds three mana of the chosen color for each artifact sacrificed this way."
	m = _m("^target player adds (\\w+) mana of the chosen color for each artifact sacrificed this way$", s)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		if not r._effects.is_empty() and str(r._effects[-1]["kind"]).contains("COLOR"):
			r._effects.pop_back()
		var who := r._target("target player")
		return who >= 0 and _add(r, "COLOR_MANA", {"who": "TARGET_%d" % who, "n": OracleIr._num(m.get_string(1))})
	## "Until end of turn, they don't lose this mana as steps and phases end."
	if _m("^until end of turn, they don't lose this mana as steps and phases end$", s) != null and _last(r, "AS_PLAYERS").get("do") is Array:
		var does: Array = _last(r, "AS_PLAYERS")["do"]
		if does.size() != 1 or str(does[0]["kind"]) != "ADD_MANA":
			return false
		does[0]["params"]["keep_turn"] = true
		return true
	## "You may put any number of creature and/or land cards from among them onto the battlefield.": exiled just before
	m = _m("^you may put any number of ([a-z]+) and/or ([a-z]+) cards from among them onto the battlefield$", s)
	if m != null and not _last(r, "EXILE_TOP").is_empty():
		return _add(r, "PICK_EXILED", {"all": true, "may": true, "filter": {"type_any": [m.get_string(1).to_lower(), m.get_string(2).to_lower()]}}) \
			and _add(r, "EXILED_REST", {"cards": "IT", "to": "BATTLEFIELD"})
	## "When you play a card this way, ~ deals 2 damage to each player.", "When you cast a spell this way, its owner loses life equal to its mana value."
	m = _m("^when you (play a card|cast a spell) this way, (.+)$", s)
	if m != null:
		for i in range(r._effects.size() - 1, -1, -1):
			if str(r._effects[i]["kind"]) == "PERMIT":
				var got: Array = OracleIr.new()._read_line(CardDefinition.new(), "Whenever you cast a spell, " + m.get_string(2).replace("its owner", "that spell's owner"))
				if got.size() != 1 or OracleIr.has_note(got) or not (got[0]["targets"] as Array).is_empty():
					return false
				got[0]["trigger"] = {"on": "REFLEXIVE"}
				(r._effects[i]["params"] as Dictionary)["then"] = {"cast": m.get_string(1).to_lower() == "cast a spell", "ability": got[0]}
				return true
		return false
	## "Create that many 1/1 blue Merfolk creature tokens." after a spell with some blue mana symbols in its cost
	m = _m("^create that many (.+? creature tokens)$", s)
	if m != null and r._event_on == "SPELL_CAST" and pip_of != "":
		if not r._clause("create two " + m.get_string(1)) or _last(r, "CREATE_TOKEN").is_empty():
			return false
		_last(r, "CREATE_TOKEN")["count"] = {"expr": "SPELL_PIPS", "color": pip_of}
		return true
	return false


static func amount(r: OracleIr, p: String) -> Variant:
	if _m("^the amount of life you gained this turn$", p) != null:
		return r._count_expr("life you gained this turn")
	return DuneWords.amount(r, p)


static func count(r: OracleIr, phrase: String) -> Variant:
	if _m("^(?:\\S+ )?counters? removed this way$", phrase) != null and (not _last(r, "REMOVE_COUNTERS").is_empty() or not _last(r, "TAKE_COUNTERS").is_empty()):
		return {"expr": "COUNTERS_REMOVED"}
	if _m("^permanents you own that your opponents control$", phrase) != null:
		return {"query": {"permanent": true, "owner": "SOURCE_CONTROLLER", "controller": "OPPONENT"}}
	if _m("^suspended cards? you own$", phrase) != null:
		return {"expr": "SUSPENDED"}
	if _m("^differently named dungeons? you've completed$", phrase) != null:
		return {"expr": "DUNGEONS_DONE"}
	if _m("^unlocked doors among rooms you control$", phrase) != null:
		return {"expr": "DOORS_OPEN"}
	if _m("^times? (?:it|~) regenerated this turn$", phrase) != null:
		return {"expr": "REGENERATED"}
	return DuneWords.count(r, phrase)


static func condition(r: OracleIr, t: String) -> Dictionary:
	## "you controlled a Mount as you cast ~": looked at when it was cast (RulesEngine._spell_extras)
	var m := _m("^you controlled (.+) as you cast ~$", t)
	if m != null and r._is_spell:
		var then := _cond(r, "you control " + m.get_string(1))
		return {"cast_cond": then} if not then.is_empty() else {}
	## "that player has no rad counters", "that player doesn't have ..."
	if _m("^that player has no rad counters$", t) != null:
		var who := r._that_player_who()
		return {"done": {"expr": "RAD", "who": who}, "min": 0, "max": 0} if who != "" else {}
	## "an Assassin crewed it this turn"
	m = _m("^an? ([a-z]+) (crewed|saddled) (?:it|~) this turn$", t)
	if m != null and SubtypeDb.is_creature_type(SubtypeDb.canonical(m.get_string(1))):
		return {"controls": {"subtype": SubtypeDb.canonical(m.get_string(1)), "rode": m.get_string(2).to_lower()}, "min": 1}
	if _m("^it's the first time that creature has become tapped this turn$", t) != null and r._event_on == "TAPPED":
		return {"first_tap": true}
	if _m("^no opponent has more life than that player$", t) != null and r._event_on in ["ATTACKS", "EV_ATTACK"]:
		return {"no_foe_richer": true}
	m = _m("^you control (an?|two or more|three or more|four or more) (creatures?)(?: that each have| with) (power greater than (?:its|their) base power|toughness greater than (?:its|their) power)$", t)
	if m != null:
		return {"controls": {"type": "creature", "controller": "SOURCE_CONTROLLER", "pt_rel": "GROWN" if m.get_string(3).to_lower().contains("base") else "TOUGHER"},
			"min": maxi(1, OracleIr._num(m.get_string(1).get_slice(" ", 0)))}
	if _m("^~'s mayhem cost was paid$", t) != null:
		return {"paid_mode": "mayhem"}
	## "three or more creature cards are above ~" (in the graveyard)
	m = _m("^(\\w+) or more ([a-z]+) cards are above ~$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		var over := _cards(r, m.get_string(2))
		return {"yard_above": {"query": over, "min": OracleIr._num(m.get_string(1))}} if not over.is_empty() else {}
	## "the sacrificed creature was red"
	m = _m("^the sacrificed (?:creature|permanent|artifact) was (.+)$", t)
	if m != null and not r._is_spell:
		var like := _things(r, m.get_string(1) + " permanent")
		return {"done": {"expr": "PAID_FITS", "query": like}, "min": 1} if not like.is_empty() else {}
	## "you won" (the clash)
	if _m("^you won$", t) != null and r._event_on == "EV_DID":
		return {"event_is": {"won": true}}
	## "you've cast a spell from a graveyard or activated an ability of a card in a graveyard this turn"
	if _m("^you(?:'ve)? cast a spell from a graveyard or activated an ability of a card in a graveyard this turn$", t) != null:
		return {"any": [{"turn_fact": "yard_cast"}, {"turn_fact": "yard_act"}]}
	if _m("^that spell was all colors$", t) != null and r._spell_trigger:
		return {"of_trigger": {"is": {"all_colors": true}}}
	if _m("^enchanted creature attacked this turn$", t) != null:
		return {"host_is": {"attacked_this_turn": true}}
	## "a creature spell you cast this turn was countered by a spell or ability an opponent controlled"
	m = _m("^an? ([a-z]+) spell you cast this turn was countered by a spell or ability an opponent controlled$", t)
	if m != null:
		return {"turn_fact": "countered_" + m.get_string(1).to_lower()}
	if _m("^~ regenerated this turn$", t) != null:
		return {"regenerated": true}
	return DuneWords.condition(r, t)


static func header(r: OracleIr, h: String) -> Dictionary:
	var s := RegEx.create_from_string("(?i)^when(?:ever)? ").sub(h, "")
	## "you cast an Equipment spell or a spell that targets a creature you control"
	var m := _m("^(you cast) (an? .+? spell) or (a spell that targets .+)$", s)
	if m != null:
		var two: Array = []
		for part in [m.get_string(2), m.get_string(3)]:
			var one := r._header("%s %s" % [m.get_string(1), part])
			if str(one.get("on", "")) != "SPELL_CAST" or not one.get("filter") is Dictionary or one.size() != 2:
				return {}
			two.append(one["filter"])
		return {"on": "SPELL_CAST", "filter": {"controller": "SOURCE_CONTROLLER", "either": two}}
	## "you cast a noncreature spell with one or more blue mana symbols in its mana cost"
	m = _m("^(.+ casts? an? .*spell) with one or more (white|blue|black|red|green) mana symbols in its mana cost$", s)
	if m != null:
		var plain := r._header(m.get_string(1))
		if str(plain.get("on", "")) != "SPELL_CAST" or not plain.get("filter") is Dictionary:
			return {}
		(plain["filter"].get_or_add("query", {}) as Dictionary)["pip"] = OracleIr.COLOR_LETTERS[m.get_string(2).to_lower()]
		pip_of = str(plain["filter"]["query"]["pip"])
		return plain
	## "you cast a creature spell with mana value 4, 5, or 6"
	m = _m("^(.+ casts? an? .*spell) with mana value from (\\d+) to (\\d+)$", s)
	if m != null:
		var base := r._header(m.get_string(1))
		if str(base.get("on", "")) != "SPELL_CAST" or not base.get("filter") is Dictionary:
			return {}
		(base["filter"].get_or_add("query", {}) as Dictionary).merge({"mv_min": int(m.get_string(2)), "mv_max": int(m.get_string(3))})
		return base
	## "an opponent casts a spell with mana value, power, or toughness equal to the chosen number"
	if _m("^an opponent casts a spell with the chosen number anywhere on it$", s) != null:
		return {"on": "SPELL_CAST", "filter": {"controller": "OPPONENT", "query": {"chosen_number": ["mv", "power", "toughness"]}}}
	## "an opponent casts an instant spell other than the first instant spell that player casts each turn"
	m = _m("^(an opponent|a player|you) casts? an? ([a-z]+) spell other than the first \\2 spell (?:that player|they|you) casts? each turn$", s)
	if m != null:
		var kind := _cards(r, m.get_string(2))
		return {} if kind.is_empty() else {"on": "SPELL_CAST", "filter": {"query": kind, "nth_from": 2}.merged({"controller": {"an opponent": "OPPONENT", "you": "SOURCE_CONTROLLER"}[m.get_string(1).to_lower()]} if m.get_string(1).to_lower() != "a player" else {})}
	## "one or more creatures deal combat damage to you while you're the monarch"
	m = _m("^(.+) while (you're the monarch)$", s)
	if m != null:
		var ev := r._header(m.get_string(1))
		var when := _cond(r, m.get_string(2))
		if ev.is_empty() or ev.has("condition") or when.is_empty():
			return {}
		ev["condition"] = when
		return ev
	## "a creature spell you control becomes the target of a spell or ability an opponent controls"
	m = _m("^an? (?:([a-z]+) )?spell you control becomes the target of a spell or ability an opponent controls$", s)
	if m != null:
		var what := _cards(r, m.get_string(1)) if m.get_string(1) != "" else {}
		if m.get_string(1) != "" and what.is_empty():
			return {}
		return {"on": "EV_TARGET_SPELL", "scope": "ANY", "filter": what.merged({"controller": "SOURCE_CONTROLLER"}, true), "who": "OPPONENT"}
	## "an opponent activates an ability of a source with the chosen name", "you activate an ability of a card in your graveyard"
	m = _m("^(an opponent|you) activates? an ability of a (source with the chosen name|card in your graveyard)$", s)
	if m != null:
		return {"on": "ABILITY_ACTIVATED", "who": "YOU" if m.get_string(1).to_lower() == "you" else "OPPONENT", "mana_too": true,
			"of": {"name": "$chosen"} if m.get_string(2).begins_with("source") else {"zone": "GRAVEYARD", "owner": "SOURCE_CONTROLLER"}}
	## "another creature becomes the target of an ability of a land you control named Labyrinth of Skophos"
	m = _m("^(another creature) becomes the target of an ability of a ([a-z]+) you control named (.+)$", s)
	if m != null:
		return {"on": "EV_TARGET", "scope": "OTHER", "filter": {"type": "creature"}, "is": {"spell": false}, "vs_filter": {"type": m.get_string(2).to_lower(), "controller": "SOURCE_CONTROLLER", "name": m.get_string(3).to_lower()}}
	## "one or more creatures deal combat damage to you while you're the monarch"
	m = _m("^one or more creatures deal combat damage to you( while you're the monarch)?$", s)
	if m != null:
		return {"on": "SOURCE_DAMAGE", "combat": true, "from": {"query": {"type": "creature"}}, "to": {"player": "YOU"}, "object": "DEALER", "together": "PLAYER"} \
			.merged({"if_now": {"monarch": true}} if m.get_string(1) != "" else {})
	## "one or more creatures an opponent controls attack you and aren't blocked"
	if _m("^one or more creatures an opponent controls attack you and aren't blocked$", s) != null:
		return {"on": "SOME_NOT_BLOCKED"}
	## "you choose to put one or more cards on the bottom of your library while scrying"
	if _m("^you choose to put one or more cards on the bottom of your library while scrying$", s) != null:
		return {"on": "EV_DID", "who": "YOU", "name": "scry_away"}
	if _m("^one or more other cards are put into exile from anywhere$", s) != null:
		return {"on": "EV_MOVED", "scope": "ANY", "batch": true, "to": "EXILE", "filter": {"other": true}}
	return DuneWords.header(r, h)


static func line(def: CardDefinition, t: String) -> Array:
	## "Whenever a permanent you control transforms or a permanent you control enters transformed, ...": either, once each turn between them
	var m := _m("^(whenever a permanent you control )transforms or (a permanent you control enters) transformed, (.+)$", t)
	if m != null:
		var both: Array = []
		for one in ["%stransforms, %s" % [m.get_string(1), m.get_string(3)], "%senters, %s" % [m.get_string(1), m.get_string(3)]]:
			var got := OracleIr._read_clean(def, one)
			if got.size() != 1 or OracleIr.has_note(got):
				return []
			got[0]["trigger"]["share"] = "crest"
			both.append(got[0])
		(both[1]["trigger"].get_or_add("filter", {}) as Dictionary)["transformed"] = true
		return both
	## "Once during each of your turns, you may cast a spell from your hand by paying life equal to its mana value rather than paying its mana cost."
	if _m("^once during each of your turns, you may cast a spell from your hand by paying life equal to its mana value rather than paying its mana cost\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "zone_play": {"zone": "CAST", "life": true, "once": true, "my_turn": true, "spells": [{}]}})]
	## "At the beginning of your end step, you may pay {X}. If you do, draw X cards. X can't be greater than the amount of life you gained this turn."
	m = _m("^(.+?, you may pay \\{X\\}\\. if you do, .+)\\. X can't be greater than (the amount of life you gained this turn)\\.?$", t)
	if m != null:
		var free := OracleIr._read_clean(def, m.get_string(1) + ".")
		if free.size() != 1 or OracleIr.has_note(free) or str(free[0]["effects"][0]["kind"]) != "PAY_OPTIONAL":
			return []
		var most: Variant = OracleIr.new()._count_expr("life you gained this turn")
		if most == null:
			return []
		free[0]["effects"][0]["params"]["x_max"] = most
		return free
	## "When ~ enters, for each isolation counter on it, exile up to one target nonland permanent an opponent controls until ~ leaves the battlefield."
	m = _m("^(when ~ enters, )for each (\\S+) counter on it, (exile up to one target .+? until ~ leaves the battlefield)\\.?$", t)
	if m != null:
		var one_of := OracleIr._read_clean(def, "%s%s." % [m.get_string(1), m.get_string(3)])
		if one_of.size() != 1 or OracleIr.has_note(one_of) or (one_of[0]["targets"] as Array).size() != 1 or (one_of[0]["effects"] as Array).size() != 1:
			return []
		one_of[0]["targets"][0]["times"] = {"expr": "SELF_COUNTERS", "name": m.get_string(2).to_lower()}
		one_of[0]["effects"][0]["params"]["each_target"] = int(one_of[0]["effects"][0]["params"].get("target", 0))
		return one_of
	## "If a creature is attacking you and you control a Forest and a Plains, you may cast ~ without paying its mana cost and as though it had flash."
	m = _m("^(if .+?, you may cast ~ without paying its mana cost) and as though it had flash\\.?$", t)
	if m != null:
		var own := OracleIr._read_clean(def, m.get_string(1) + ".")
		if own.size() != 1 or not (own[0].get("static", {}) as Dictionary).get("cast_me") is Dictionary:
			return []
		(own[0]["static"]["cast_me"] as Dictionary)["flash"] = true
		return own
	## "You may activate loyalty abilities of Jace planeswalkers you control on any player's turn any time you could cast an instant."
	m = _m("^you may activate loyalty abilities of ([a-z]+) planeswalkers you control on any player's turn any time you could cast an instant\\.?$", t)
	if m != null:
		var whose := SubtypeDb.canonical(m.get_string(1))
		return [OracleIr._st({"scope": "NONE", "fast_acts": "LOYALTY", "query": {"type": "planeswalker", "subtype": whose}})] if whose != "" else []
	## "Creatures you control have trample and haste and get +2/+2 for each differently named dungeon you've completed."
	m = _m("^creatures you control have ([a-z ]+?) and get \\+(\\d+)/\\+(\\d+) for each (.+?)\\.?$", t)
	if m != null:
		var gains := OracleIr.new()._keywords(m.get_string(1))
		var per: Variant = OracleIr.new()._count_expr(m.get_string(4))
		if gains.is_empty() or not per is Dictionary or not OracleIr.words_known(per):
			return []
		return [OracleIr._st({"scope": "ALL", "query": {"type": "creature", "controller": "SOURCE_CONTROLLER"}, "keywords": gains, "power": 0, "toughness": 0,
			"x_power": (per as Dictionary).merged({"mult": int(m.get_string(2))}), "x_toughness": (per as Dictionary).merged({"mult": int(m.get_string(3))})})]
	## "During each of your turns, you may play a land and cast a spell from among cards in graveyards that were put there from libraries this turn."
	if _m("^during each of your turns, you may play a land and cast a spell from among cards in graveyards that were put there from libraries this turn\\.?$", t) != null:
		var both: Array = []
		for part in [{"lands": {}, "spells": []}, {"spells": [{}]}]:
			both.append(OracleIr._st({"scope": "NONE", "zone_play": (part as Dictionary).merged({"zone": "GRAVEYARD", "any_yard": true, "once": true, "my_turn": true, "there": "LIBRARY"})}))
		return both
	## "If a creature is attacking you and you control a Forest and a Plains, you may cast ~ without paying its mana cost [and as though it had flash]."
	m = _m("^if (.+?), you may cast ~ without paying its mana cost( and as though it had flash)?\\.?$", t)
	if m != null:
		var need := {"every": []}
		for piece in m.get_string(1).split(" and you "):
			var says := (piece if (need["every"] as Array).is_empty() else "you " + piece).to_lower()
			var pair := _m("^you control an? (\\S+) and an? (\\S+)$", says)
			for one_says in ([says] if pair == null else ["you control a " + pair.get_string(1), "you control a " + pair.get_string(2)]):
				var c := OracleIr.new()._condition(one_says)
				if c.is_empty() or not OracleIr.words_known(c):
					return []
				(need["every"] as Array).append(c)
		return [OracleIr._st({"scope": "NONE", "cast_me": {"from": ["HAND"], "free": true, "condition": need, "text": "without paying its mana cost"}.merged({"flash": true} if m.get_string(2) != "" else {})})]
	## "As ~ enters, you may sacrifice any number of creatures and/or planeswalkers. If you do, it enters with twice that many +1/+1 counters on it."
	m = _m("^as ~ enters, you may sacrifice any number of (.+?)\\. if you do, it enters with (twice )?that many \\+1/\\+1 counters on it\\.?$", t)
	if m != null:
		var fed := OracleIr._read_clean(def, "When ~ enters, sacrifice any number of other %s. Put that many +1/+1 counters on it." % m.get_string(1).replace(" and/or ", " and "))
		if fed.size() != 1 or OracleIr.has_note(fed) or (fed[0]["effects"] as Array).size() != 2 or not fed[0]["effects"][1]["params"].get("n") is Dictionary:
			return []
		fed[0]["trigger"] = {"on": "AS_ENTERS"}
		if m.get_string(2) != "":
			fed[0]["effects"][1]["params"]["n"]["mult"] = 2
		return fed
	## "As ~ enters, exile up to X creature cards from your graveyard. It enters with three +1/+1 counters on it for each creature card exiled this way."
	m = _m("^as ~ enters, exile up to X (.+?) cards from your graveyard\\. it enters with (\\w+) \\+1/\\+1 counters on it for each \\1 card exiled this way\\.?$", t)
	if m != null and OracleIr._num(m.get_string(2)) > 0:
		var kind := _cards(OracleIr.new(), m.get_string(1))
		return [] if kind.is_empty() else [{"kind": "TRIGGERED", "costs": [], "targets": [], "restrictions": [], "trigger": {"on": "AS_ENTERS"}, "effects": [
			{"kind": "DO_SOME", "params": {"act": "EXILE", "zone": "GRAVEYARD", "who": "CONTROLLER", "query": kind, "n": {"expr": "X"}, "counts": true}},
			{"kind": "PUT_COUNTER", "params": {"self": true, "name": "+1/+1", "n": {"expr": "PICKED_NUMBER", "mult": OracleIr._num(m.get_string(2))}}}]}]
	## "If you would put one or more counters on a creature you control, put twice that many of each of those kinds of counters on that creature instead."
	if _m("^if you would put one or more counters on a creature you control, put twice that many of each of those kinds of counters on that creature instead\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "counter_repl": {"counter": "", "on": "creature", "yours": true, "factor": 2, "by_you": true}})]
	## "If a player would draw a card, instead they draw a card and reveal it. If it's a creature card, that player discards it unless they pay 3 life."
	m = _m("^if a player would draw a card, instead they draw a card and reveal it\\. if it's an? ([a-z]+) card, that player discards it unless they pay (\\d+) life\\.?$", t)
	if m != null:
		var shown := _cards(OracleIr.new(), m.get_string(1))
		return [] if shown.is_empty() else [OracleIr._st({"scope": "NONE", "draw_rule": {"who": "EACH", "do": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [],
			"restrictions": [], "effects": [{"kind": "DRAW_TAXED", "params": {"filter": shown, "life": int(m.get_string(2))}}]}}})]
	return DuneWords.line(def, t)
