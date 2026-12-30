extends RefCounted
## Sentences OracleIr doesn't know as they're printed: put in words it does know ("your opponents" order, "draw cards equal to the number of
## cards discarded this way"), and things chosen without being targets ("Put a +1/+1 counter on a creature you control.", CR 115.10a).
## MoreEffects (engine/abilities/more_effects.gd) runs what is new here. No class_name: preload it (MoreWords).

const DEEP := 4
const THING := "(?:[a-z'-]+,? )*?(?:creature|permanent|artifact|enchantment|land|planeswalker|token|vehicle|equipment|aura)"

static var _depth: int = 0


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func sentence(r: OracleIr, s: String) -> bool:
	if _depth >= DEEP:
		return false
	_depth += 1
	## ("~ deals damage equal to its power to that creature": ~'s own power)
	s = RegEx.create_from_string("(?i)^(~ deals damage equal to )its (power|toughness)\\b").sub(s, "$1~'s $2")
	var t0 := r._targets.size()
	var e0 := r._effects.size()
	var read := false
	var rw: Array = r._rewrite_amount(s) if r._x_override == null and _m(", where x is ", s) != null else []
	if not rw.is_empty():
		if rw[1] is Dictionary:
			r._x_count += 1
			(rw[1] as Dictionary)["memo"] = "x%d" % r._x_count
		r._x_override = rw[1]
		read = sentence(r, str(rw[0]))
		if not read:
			r._targets.resize(t0)
			r._effects.resize(e0)
			read = r._clause(str(rw[0]))
		read = read and r._settle_limits(t0, e0)
		r._x_override = null
		if read and rw[1] is Dictionary:
			r._x_last = (rw[1] as Dictionary).duplicate(true)
		_depth -= 1
		return read
	## "~ deals twice X damage to target creature", "deals X plus 2 damage to any other target"
	var more := _m("\\b(twice|three times|five times|half) x\\b|\\bx (plus|minus) (\\w+)\\b", s)
	if more != null and RegEx.create_from_string("(?i)\\bx\\b").search_all(s).size() == 1 and (more.get_string(2) == "" or OracleIr._num(more.get_string(3)) > 0) \
			and more.get_string(1).to_lower() != "half" and (r._x_override == null or r._x_override is Dictionary):
		var had: Variant = r._x_override
		var n: Dictionary = (had as Dictionary).duplicate(true) if had is Dictionary else {"expr": "X"}
		if more.get_string(1) != "":
			var by: int = {"twice": 2, "three times": 3, "five times": 5}[more.get_string(1).to_lower()]
			n["mult"] = int(n.get("mult", 1)) * by
			n["add"] = int(n.get("add", 0)) * by
		else:
			n["add"] = int(n.get("add", 0)) + OracleIr._num(more.get_string(3)) * (1 if more.get_string(2).to_lower() == "plus" else -1)
		r._x_override = n
		read = r._clause(s.substr(0, more.get_start()) + "X" + s.substr(more.get_end()))
		r._x_override = had
		if read:
			_depth -= 1
			return true
		r._targets.resize(t0)
		r._effects.resize(e0)
	for way in [_which_counter, _other_words, _when_done, _each_done, _all_of, _sweep, _some, _loses, _twice, _special, _chosen, _halves, _group_loses, _to_that_one, _that_card, _another, _up_to_one]:
		read = (way as Callable).call(r, s)
		if read:
			break
		r._targets.resize(t0)
		r._effects.resize(e0)
	_depth -= 1
	return read


## "Put your choice of a reach, menace, or trample counter on it.": read as one kind of counter, then the kinds to choose from
## (PUT_COUNTER any_of, picks).
static func _which_counter(r: OracleIr, s: String) -> bool:
	var m := _m("^(.*?\\bput )your choice of (.+?)( on .+)$", s)
	if m == null:
		return false
	var picks := 1
	var kinds: Array = []
	var from := _m("^(an?|two different) counters? from among (.+)$", m.get_string(2))
	var list := from.get_string(2) if from != null else m.get_string(2)
	if from != null and from.get_string(1).to_lower() != "a":
		picks = 2
	for raw in RegEx.create_from_string(",? (?:or|and) |, ").sub(list, "|", true).split("|", false):
		var one := _m("^(?:(an?|one|two|three) )?(.+?)( counters?)?$", str(raw).strip_edges())
		var kind := one.get_string(2).to_lower()
		if _m("^(?:[+-]\\d+/[+-]\\d+|[a-z]+(?: strike)?)$", kind) == null:
			return false
		kinds.append({"name": kind, "n": OracleIr._num(one.get_string(1)) if one.get_string(1) != "" and one.get_string(1).to_lower() != "a" and one.get_string(1).to_lower() != "an" else 1})
	if kinds.size() < 2 or list.contains(" of "):
		return false
	var e0 := r._effects.size()
	if not r._clause(m.get_string(1) + "a choosable counter" + m.get_string(3)):
		return false
	var set_one := 0
	for i in range(e0, r._effects.size()):
		var p: Dictionary = (r._effects[i] as Dictionary)["params"]
		if str(p.get("name", "")) == "choosable":
			if str((r._effects[i] as Dictionary)["kind"]) != "PUT_COUNTER" or p.has("each"):
				return false
			p.erase("name")
			p["any_of"] = kinds
			if picks > 1:
				p["picks"] = picks
			set_one += 1
	return set_one == 1


# --- The same thing in other words ------------------------------------------------------------------------

## [what is printed, what it says]. Each pattern is the whole sentence.
const SAME := [
	## (he, she, him and her are always the card itself)
	["^((?:then )?put .+ counters? on) (?:him|her)$", "$1 ~"],
	["^(.*\\b(?:that would be dealt|damage equal to its power)) to (?:him|her)\\b(.*)$", "$1 to ~$2"],
	["^create (.+? tokens?) with ([a-z, ]+?) named (.+?) (that's [a-z ]+)$", "create $1 named $3 with $2 $4"],
	["^(its controller|that player|that spell's controller) may draw up to (\\w+) cards at the beginning of the next turn's upkeep$", "$1 draws up to $2 cards at the beginning of the next turn's upkeep"],
	["^(it|that (?:creature|permanent|card|land|artifact)) gains \"if ~ would leave the battlefield, exile it instead of putting it anywhere else\\.?\"$", "if $1 would leave the battlefield, exile it instead of putting it anywhere else"],
	["^(?:then )?if (?:there are|~ has|it has) (\\w+) or more (\\w+) counters on (?:~|it|her|him), remove (?:them|those counters)(.*)$", "if ~ has $1 or more $2 counters on it, remove all $2 counters from ~$3"],
	["^draw another card( if .+)?$", "draw a card$1"],
	["^~ and (?:each other (.+?)|other (.+?)s) with the same name as it (get|gain) (.+)$", "each $1$2 with the same name as ~ $3s $4"],
	["^return to your hand (all .+)$", "return $1 to your hand"],
	["^return all (.+? cards) that were put into your graveyard from the battlefield this turn to your hand$", "return all $1 in your graveyard that were put there from the battlefield this turn to your hand"],
	["^return to (the battlefield|your hand) ((?:up to one |another )?target .+? card) (?:in|from) your graveyard( with .+)?$", "return $2$3 from your graveyard to $1"],
	["^return ((?:up to one |another )?target .+? card) in your graveyard( with .+?) to (the battlefield|your hand)$", "return $1$2 from your graveyard to $3"],
	["^each of your opponents (.+)$", "each opponent $1"],
	["^sacrifice (~|it) unless any player pays (\\{.+?\\}+|\\d+ life)$", "any player may pay $2. If no player does, sacrifice $1"],
	["^(~ gets [+-]\\d+/[+-]\\d+) and (.+? (?:gains?|gets?) .+ until end of turn)$", "$1 until end of turn. $2"],
	["^(~ gets [^,]+ until end of turn) and deals (\\w+) damage to the player or (?:planeswalker|permanent) it's attacking$", "$1. ~ deals $2 damage to the player or planeswalker it's attacking"],
	["^~ deals (\\w+) damage to the player or permanent it's attacking$", "~ deals $1 damage to the player or planeswalker it's attacking"],
	["^(that player|target player|target opponent|you|each opponent|each player|they) (draw|discard|mill|exile)(s?) cards equal to the damage(?: dealt)?$", "$1 $2$3 that many cards"],
	["^(draw|discard|mill) cards equal to the damage(?: dealt)?$", "$1 that many cards"],
	["^that player exiles (that many|\\w+) cards from the top of their library$", "exile $1 cards from the top of that player's library"],
	["^return each (\\w+) with an (odd|even) (power|toughness|mana value) to its owner's hand$", "return all $1s with $2 $3 to their owners' hands"],
	["^you (untap up to .+|add (?:\\{[WUBRGC]\\})+)$", "$1"],
	["^you (recruit|proliferate|investigate|learn|manifest dread|populate|venture into the dungeon|(?:discover|amass|incubate) .+)$", "$1"],
	["^untap the (creature|permanent|land|artifact)$", "untap that $1"],
	["^(target player|target opponent|that player) (loses \\d+ life) and (reveals their hand)$", "$1 $2. $1 $3"],
	["^(.* )two times x( .+)$", "$1twice x$2"],
	["^the player (sacrifices|discards|draws|loses|creates|exiles|reveals|mills|puts|returns|gains|taps|untaps)( .+)$", "that player $1$2"],
	["^they (create|draw|discard|mill|sacrifice|reveal|exile)( .+)$", "that player $1s$2"],
	["^they lose (half .+|\\d+ life|x life.*)$", "that player loses $1"],
	["^that opponent (.+)$", "that player $1"],
	["^destroy all creatures except for ~$", "destroy all other creatures"],
	["^(untap|tap|transform) all ([a-z ]+?) and all ([a-z ]+)$", "$1 all $2. $1 all $3"],
	["^exile all creatures and graveyards$", "exile all creatures. exile all graveyards"],
	["^exile your hand$", "exile all cards from your hand"],
	["^destroy ~ and target creature it's blocking$", "destroy target creature blocked by ~. destroy ~"],
	["^untap and goad (that creature|it)$", "untap $1. goad $1"],
	["^sacrifice (an? [a-z ]+?) and (an? [a-z ]+?)$", "sacrifice $1. sacrifice $2"],
	["^investigate an additional time$", "investigate"],
	["^(investigate) once (for each .+)$", "$1 $2"],
	["^you (scry|surveil) (.+)$", "$1 $2"],
	["^(create .+? tokens?) with ([a-z, ]+?) named ([a-z' -]+)$", "$1 named $3 with $2"],
	["^(.+ among (?:creatures|permanents)) that player controls$", "$1 they control"],
	["^(.*?(?:, )?)(counter|copy) the spell$", "$1$2 that spell"],
	["^(~ deals .+ each) creature not chosen this way$", "$1 other creature"],
	["^(.*\\b)you put (.+)$", "$1put $2"],
	["^discard all the cards in your hand$", "discard your hand"],
	["^until end of turn, you may have ~ become (.+)$", "you may have ~ become $1 until end of turn"],
	["^return (all .+? cards) in your graveyard that were (put there .+? this turn) to your hand$", "return to your hand $1 in your graveyard that were $2"],
	["^return (all .+? cards) in your graveyard that were (put there .+? this turn) to the battlefield$", "return to the battlefield $1 in your graveyard that were $2"],
	["^then if equipped creature (has .+)$", "if equipped creature $1"],
	["^the owner of each card exiled with ~ puts that card on the bottom of their library$", "put all cards exiled with ~ on the bottom of their owners' libraries"],
	## "You search your library for a card" is you doing it anyway
	["^you (search|destroy|exile|return|create|put|tap|untap|counter|goad|shuffle|look|reveal) (.+)$", "$1 $2"],
	["^(.+), and (after this phase, there is an additional combat phase.*)$", "$1. $2"],
	["^(.+?),? and (there is an additional (?:combat|beginning) phase after this phase.*)$", "$1. $2"],
	["^(.+?),? and (you skip your next [a-z ]+)$", "$1. $2"],
	["^(tap|untap) (it|~|that creature) and ((?:all|each|up to one target|target) .+)$", "$1 $2. $1 $3"],
	["^(.+?),? and (it|~|he|she|that (?:creature|permanent|land)) doesn't untap during (.+)$", "$1. $2 doesn't untap during $3"],
	["^~ (.+) and doesn't untap during your next untap step$", "~ $1. ~ doesn't untap during your next untap step"],
	["^exile cards from the top of (your) library equal to (.+)$", "Exile the top X cards of $1 library, where X is $2"],
	["^(.+?) also (gains?|gets?|deals?|has) (.+)$", "$1 $2 $3"],
	["^remove an? ([+-]\\d/[+-]\\d|[a-z]+) counter from (.+?) for each ([^,]+)$", "remove X $1 counters from $2, where X is the number of $3"],
	["^mill half your library, rounded (up|down)$", "mill X cards, where X is half the number of cards in your library, rounded $1"],
	["^exile the top half of your library, rounded (up|down)$", "exile the top X cards of your library, where X is half the number of cards in your library, rounded $1"],
	["^discard half the cards in your hand, rounded (up|down)$", "discard X cards, where X is half the number of cards in your hand, rounded $1"],
	["^sacrifice half the ([^,]+?) you control(?: of your choice)?, rounded (up|down)$", "sacrifice X $1, where X is half the number of $1 you control, rounded $2"],
	["^(.*\\btarget (?:white |blue |black |red |green )?)creature that's (?:attacking or blocking|blocking or attacking)\\b(.*)$", "$1attacking or blocking creature$2"],
	["^(.*\\beach creature(?: you control)?) that has an? ([a-z0-9+/-]+) counter on it\\b(.*)$", "$1 with a $2 counter on it$3"],
	["^return (it|~|that card) to the battlefield flipped$", "Return $1 to the battlefield under its owner's control. Flip it"],
	["^put (.+?) on (target .+?), (.+?) on (another target .+?), and (.+?) on a third (target .+)$", "Put $1 on $2. Put $3 on $4. Put $5 on another $6"],
	["^~ deals (\\w+ damage) to (target .+?), (\\w+ damage) to (another target .+?), and (\\w+ damage) to a third (target .+)$", "~ deals $1 to $2. ~ deals $3 to $4. ~ deals $5 to another $6"],
	["^~ deals (\\w+ damage) to any target, (\\w+ damage) to another target, and (\\w+ damage) to a third target$", "~ deals $1 to any target. ~ deals $2 to any target. ~ deals $3 to any target"],
	["^(until end of turn|until your next turn), ((?:up to one )?target [^,]+? gets [^, ]+), (up to one other target [^,]+? gets [^, ]+), and (up to one other target [^,]+? gets [^, ]+)$", "$2 $1. $3 $1. $4 $1"],
	["^(until end of turn|until your next turn), (target [^,]+? gets [^, ]+) and (another target [^,]+? gets [^, ]+)$", "$2 $1. $3 $1"],
	["^you and (another )?target player each draw (.+)$", "you draw $2. $1target player draws $2"],
	["^(until end of turn), that (creature|permanent) has base power and toughness (\\d+/\\d+)( and gains .+)$", "that $2 has base power and toughness $3$4 $1"],
	["^((?:.+ )?put .+? counters? on (?:another |up to one (?:other )?)?target creature(?: you control)?),? and that creature gains (.+)$", "$1. That creature gains $2"],
	["^the owner of (target .+?) puts it on (their choice of the top or bottom of their library|the bottom of their library|the top of their library)$", "$1's owner puts it on $2"],
	["^(put (?:up to \\w+ )?target cards .+ on the bottom of .+?) in any order$", "$1"],
	["^draw cards equal to the number of cards discarded this way$", "draw that many cards"],
	["^until end of turn, (?:you )?gain control of (target .+?) and it gains (.+)$", "gain control of $1 until end of turn. It gains $2 until end of turn"],
	["^return (one or two) target (.+)$", "return up to two target $2"],
	["^(draw .+?|you draw .+?) at the beginning of (the next turn's upkeep|the next end step|your next upkeep)$", "at the beginning of $2, $1"],
	["^any number of target opponents each (sacrifice|lose|discard|draw|mill|exile)(.+?) and (lose|discard|draw|mill|gain) (.+)$", "up to one target opponent $1s$2 and $3s $4"],
	["^~ (deal|get|gain|enter|become|fight|connive|explore)( .+)?$", "~ $1s$2"],
	["^(.+? deals?) damage to (target opponent|target player) equal to the number of cards in (?:their|that player's) hand$", "$1 X damage to $2, where X is the number of cards in that player's hand"],
	["^create (an?|one|two|three|x) tapped and attacking (.+? tokens?)((?: with [^\"]+)?)$", "create $1 $2$3 that's tapped and attacking"],
	["^when you cast your next (.+?) this turn, copy that spell$", "when you next cast a $1 this turn, copy that spell"],
	["^create a number of (.+? tokens?) equal to (.+)$", "create X $1, where X is $2"],
	["^return (target .+? card) from your graveyard to the battlefield with (an?|one|two|three|x|\\d+) (?:additional )?([a-z0-9+/-]+ counters?) on it$",
		"return $1 from your graveyard to the battlefield. Put $2 $3 on it"],
	["^(.*)\\btarget ((?-i:[A-Z][a-z]+))(?<!Equipment|Aura|Vehicle|Clue|Food|Treasure|Mountain|Forest|Swamp|Plains|Island|Saga|Room|Spacecraft)( you control| an opponent controls| you don't control) (.+)$", "$1target $2 creature$3 $4"],
	["^(~ deals .+? damage) to them$", "$1 to that player"],
	["^return (it|that creature|that card|that permanent) to your hand$", "return $1 to its owner's hand"],
	["^each opponent loses all counters$", "remove all counters from each opponent"],
	["^(.+? deals?) damage equal to (.+?) to (any target|any other target|target [^.]+|each [^.]+|you|that player|it|that creature|that permanent)$", "$1 X damage to $3, where X is $2"],
	["^(.+? deals?) damage to ([^.]+?) equal to (.+)$", "$1 X damage to $2, where X is $3"],
	["^((?:target creature|~|it|that creature) gets .+?) until end of turn for each (.+? this way)$", "$1 until end of turn for each $2"],
	["^(exile|destroy|tap|untap) ((?:up to one )?target [^,.]+?) and ((?:up to one )?target [^,.]+)$", "$1 $2. $1 $3"],
	["^return ((?:up to one )?target [^,.]+?) and ((?:up to one )?target [^,.]+?) to their owners' hands$", "return $1 to its owner's hand. Return $2 to its owner's hand"],
	["^return ((?:all|target|any number of target) [^,.]*?) (you own|target player owns) to (?:your|their) hands?$", "return $1 $2 to its owner's hand"],
	["^create (.+? tokens?) and ((?:an?|one|two|three|x) [^,.\"]+? tokens?)$", "create $1. Create $2"],

	["^put one back and the rest into that player's graveyard$", "put one of them on top of that library and the rest into that player's graveyard"],
	["^(return all .+ you control) to their owner's hand$", "$1 to their owners' hands"],
	["^(destroy target .+?) ~ is blocking$", "$1 blocked by ~"],
	["^until end of turn, ~ (gains|loses) ([a-z ]+?) and (gains|loses) ([a-z ]+?)$", "~ $1 $2 until end of turn. ~ $3 $4 until end of turn"],
	["^~ (gains|loses) ([a-z ]+?) and (gains|loses) ([a-z ]+?) until end of turn$", "~ $1 $2 until end of turn. ~ $3 $4 until end of turn"],
	["^proliferate, then proliferate again$", "proliferate twice"],
	["^manifest the top (two|three) cards of your library$", "manifest the top card of your library. Manifest the top card of your library"],
	["^sacrifice any number of lands, then add that much (\\{[wubrgc]\\})$", "sacrifice any number of lands. Add $1 for each land sacrificed this way"],
	["^(green|white|blue|black|red) creatures and (green|white|blue|black|red) creatures can't block this turn$", "$1 creatures can't block this turn. $2 creatures can't block this turn"],
	["^exile all creatures and (spacecraft)$", "exile all creatures. Exile all $1"],
	["^exile all other spells and counter all abilities$", "exile all other spells. Counter all abilities"],
]


static func _other_words(r: OracleIr, s: String) -> bool:
	for row in SAME:
		var rx := RegEx.create_from_string("(?i)" + str(row[0]))
		if rx.search(s) == null:
			continue
		var said := rx.sub(s, str(row[1]))
		if said == s:
			continue
		var t0 := r._targets.size()
		var e0 := r._effects.size()
		if _all(r, said):
			return true
		r._targets.resize(t0)
		r._effects.resize(e0)
	return false


## Several sentences in a row, all of them read.
static func _all(r: OracleIr, said: String) -> bool:
	for part in OracleIr.split_sentences(said):
		var p := str(part).strip_edges().trim_suffix(".")
		if p != "" and not r._clause(p):
			return false
	return true


## "You lose life equal to its mana value.": the same words as for gaining it, the other way round.
static func _loses(r: OracleIr, s: String) -> bool:
	var m := _m("^(.+? )?(loses?) (life equal to .+)$", s)
	if m == null or _m("\\b(?:gains?|draws?|then)\\b", s) != null:
		return false
	var e0 := r._effects.size()
	if not r._clause(m.get_string(1) + ("gains " if m.get_string(2).to_lower() == "loses" else "gain ") + m.get_string(3)) or r._effects.size() == e0:
		return false
	for i in range(e0, r._effects.size()):
		var fx: Dictionary = r._effects[i]
		if str(fx["kind"]) != "GAIN_LIFE":
			return false
		fx["kind"] = "LOSE_LIFE"
	return true


## "~ fights up to one target creature", "Suspect up to one target creature": read as a target, which may then be left out.
static func _up_to_one(r: OracleIr, s: String) -> bool:
	var rx := RegEx.create_from_string("(?i)\\bup to one (?=(?:other )?target )")
	var hits := rx.search_all(s)
	if hits.is_empty():
		return false
	var which: Array = []
	for h in hits:
		which.append(s.substr(0, (h as RegExMatch).get_start()).to_lower().count("target "))
	var said := RegEx.create_from_string("(?i)\\bup to one other target ").sub(s, "another target ", true)
	said = rx.sub(said, "", true)
	said = said.substr(0, 1).to_upper() + said.substr(1)
	var t0 := r._targets.size()
	if not r._clause(said) or r._targets.size() - t0 != said.to_lower().count("target "):
		return false
	for i in which:
		(r._targets[t0 + int(i)] as Dictionary)["optional"] = true
	return true


## "Return another target permanent you control to its owner's hand", "Target creature fights another target creature": read as a target, then
## kept off the source (`other`). After an earlier target it's only different from that one, and the targets of an ability always are.
static func _another(r: OracleIr, s: String) -> bool:
	var rx := RegEx.create_from_string("(?i)\\b(up to one )?(?:an)?other target ")
	var all := rx.search_all(s)
	if all.size() != 1:
		return false
	var at := all[0].get_start()
	var before := s.substr(0, at).to_lower().count("target ")
	var said := s.substr(0, at) + all[0].get_string(1) + "target " + s.substr(all[0].get_end())
	said = said.substr(0, 1).to_upper() + said.substr(1)
	var t0 := r._targets.size()
	var tied := before > 0 or r._targets.any(func(t: Dictionary) -> bool: return str(t.get("kind", "")) != "PLAYER")
	if not tied and (r._is_spell or (r._other_it and not r._self_it)):
		return false
	if not r._clause(said) or r._targets.size() - t0 != said.to_lower().count("target "):
		return false
	if not tied:
		var slot: Dictionary = r._targets[t0 + before]
		if not str(slot.get("kind", "")) in ["PERMANENT", "CARD_IN_ZONE"]:
			return false
		var q: Dictionary = (slot.get("query", {}) as Dictionary).duplicate(true)
		q["other"] = true
		slot["query"] = q
	return true


## "Creatures your opponents control lose hexproof and indestructible until end of turn.", "All creatures lose all abilities until end of turn.":
## said as if they gained it, then turned round (layer 6, CR 613.1f).
static func _group_loses(r: OracleIr, s: String) -> bool:
	var m := _m("^(.+?) loses? ([a-z, ]+?) until end of turn$", s)
	if m == null or _m("\\btarget (?!player|opponent)|\\b(?:gets?|gains?|has|have|you|life)$|^(?:it|~|that|you)\\b", m.get_string(1)) != null:
		return false
	var all := m.get_string(2).to_lower() == "all abilities"
	var lost: Array = [] if all else r._keywords(m.get_string(2))
	if not all and lost.is_empty():
		return false
	var e0 := r._effects.size()
	if not r._clause("%s gain flying until end of turn" % m.get_string(1)) and not r._clause("%s gains flying until end of turn" % m.get_string(1)):
		return false
	if r._effects.size() != e0 + 1:
		return false
	var fx: Dictionary = r._effects[e0]
	var p: Dictionary = fx["params"]
	if str(fx["kind"]) != "PUMP" or not p.get("each") is Dictionary or JSON.stringify(p.get("keywords", [])) != "[\"Flying\"]":
		return false
	p["keywords"] = []
	if all:
		p["lose_all"] = true
	else:
		p["lose_keywords"] = lost
	return true


## "Choose target creature. … ~ deals 3 damage to that creature."
static func _to_that_one(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:~|it) deals (\\w+|that much) damage to (?:that (?:creature|permanent|planeswalker)|it)$", s)
	if m == null:
		return false
	var it := r._it_ref()
	var n: Variant = r._amt(m.get_string(1))
	## ("you may pay any amount of {E}. ~ deals that much damage to that creature.")
	if m.get_string(1).to_lower() == "that much":
		n = {"expr": "ENERGY_PAID"} if OracleIr.EnergyWords.paid(r) else 0
	if not it.has("target") or (n is int and int(n) <= 0):
		return false
	r._effects.append({"kind": "DEAL_DAMAGE", "params": {"n": n, "target": int(it["target"])}})
	return true


## "Choose target creature card in your graveyard. … Return it to the battlefield." / "return that card to your hand": the card targeted before.
static func _that_card(r: OracleIr, s: String) -> bool:
	var m := _m("^((?:.+ )?return )(?:it|that card|the chosen card)( from your graveyard)?( to (?:the battlefield|your hand)\\b.*)$", "return it to your hand" if _m("^put (?:it|that card) into your hand$", s) != null else s)
	if m == null or r._targets.is_empty():
		return false
	var at := r._targets.size() - 1
	var slot: Dictionary = r._targets[at]
	var from: Dictionary = slot.get("query", {})
	if str(slot.get("kind", "")) != "CARD_IN_ZONE" or str(from.get("zone", "")) != "GRAVEYARD" or str(from.get("controller", "")) != "SOURCE_CONTROLLER":
		return false
	## (it's still there: nothing before this has moved it)
	for raw in r._effects:
		if int(((raw as Dictionary)["params"] as Dictionary).get("target", -1)) == at:
			return false
	var e0 := r._effects.size()
	if not r._clause(m.get_string(1) + "target creature card from your graveyard" + m.get_string(3)) or r._targets.size() != at + 2:
		return false
	r._targets.resize(at + 1)
	var said := 0
	for i in range(e0, r._effects.size()):
		var p: Dictionary = (r._effects[i] as Dictionary)["params"]
		if int(p.get("target", -1)) == at + 1:
			p["target"] = at
			said += 1
	return said == 1


## "Proliferate twice.", "Incubate 2 twice."
## "Destroy all creatures with no counters on them", "Exile all creatures with power or toughness 1 or less".
static func _all_of(r: OracleIr, s: String) -> bool:
	var said := line_said(s)
	if said != "" and r._clause(said):
		return true
	var m := _m("^(destroy|exile|tap|untap) (?:all|each) (.+?)( until ~ leaves the battlefield)?$", s)
	if m == null:
		return false
	var what := m.get_string(2)
	var verb := m.get_string(1).to_lower()
	## "Destroy all creatures target opponent controls."
	var whose := _m("^(.+?) (target opponent|target player|that player|defending player) controls$", what)
	if whose != null:
		what = whose.get_string(1)
	if _m("\\b(?:target|those|that player|them|this way|chosen|cards?|spells?|graveyards?|except|created)\\b|\"", what.replace("on them", "")) != null:
		return false
	what = singular(what)
	var q := r._event_subject(what, false)
	if q.is_empty():
		q = r._general_query("target " + what)
	if q.is_empty():
		return false
	if whose != null:
		if q.has("controller"):
			return false
		if whose.get_string(2).to_lower().begins_with("target"):
			var at := r._target(whose.get_string(2))
			if at < 0:
				return false
			q["controller"] = "TARGET_%d" % at
		elif r._is_spell:
			return false
		else:
			q["controller"] = "DEFENDER" if whose.get_string(2).to_lower() == "defending player" else _that_who(r)
	var p := {"query": q}
	if m.get_string(3) != "":
		if verb != "exile":
			return false
		p["until_leaves"] = true
	r._effects.append({"kind": str({"destroy": "DESTROY_ALL", "exile": "EXILE_ALL", "tap": "TAP_EACH", "untap": "UNTAP_EACH"}[verb]), "params": p})
	return true


const SWEEP_WHO := {"your": "CONTROLLER", "all": "EACH_PLAYER", "each player's": "EACH_PLAYER", "each opponent's": "EACH_OPPONENT", "all opponents'": "EACH_OPPONENT",
	"your opponents'": "EACH_OPPONENT", "that player's": "THAT", "their": "THAT", "target player's": "TARGET", "target opponent's": "TARGET"}


## "Exile all cards from your hand", "Exile all creature cards from all graveyards", "Exile all cards from target player's hand and graveyard", "Exile
## all but the bottom card of target player's library": SWEEP.
static func _sweep(r: OracleIr, s: String) -> bool:
	const WHOSE := "(your|all|each player's|each opponent's|all opponents'|your opponents'|that player's|target player's|target opponent's)"
	var p := {}
	var who := ""
	var m := _m("^(?:you )?exile all (?:the )?((?:[a-z, /-]+? )?)cards?( with [^.\"]+?| that are [a-z ]+?)? (?:from|in) " + WHOSE + " (hand|graveyard|library|libraries)s?(?: and (?:your )?(graveyard|hand|library)s?)?( face down)?$", s)
	if m != null:
		var zones: Array = [m.get_string(4).to_upper().replace("LIBRARIES", "LIBRARY")]
		if m.get_string(5) != "":
			zones.append(m.get_string(5).to_upper())
		p["zones"] = zones
		if m.get_string(6) != "":
			p["face_down"] = true
		var kind := m.get_string(1).strip_edges()
		var with := m.get_string(2)
		if with.begins_with(" that are "):
			kind = (with.substr(10) + " " + kind).strip_edges()
			with = ""
		if kind != "" or with != "":
			var f: Dictionary = r._search_kind("a %scard%s" % [kind + (" " if kind != "" else ""), with], r._x_override)
			if not (f.get("filter") is Dictionary) or (f["filter"] as Dictionary).is_empty():
				return false
			p["query"] = f["filter"]
		who = m.get_string(3)
	else:
		m = _m("^(?:you )?exile all but the bottom (?:(\\w+) )?cards? of " + WHOSE + " library( face down)?$", s)
		if m == null:
			return false
		p = {"zones": ["LIBRARY"], "keep": 1 if m.get_string(1) == "" else OracleIr._num(m.get_string(1))}
		if int(p["keep"]) <= 0:
			return false
		if m.get_string(3) != "":
			p["face_down"] = true
		who = m.get_string(2)
	p["who"] = str(SWEEP_WHO[who.to_lower()])
	if str(p["who"]) == "THAT":
		p["who"] = _that_who(r)
	elif str(p["who"]) == "TARGET":
		var at := r._target(who.to_lower().trim_suffix("'s"))
		if at < 0:
			return false
		p["who"] = "TARGET_%d" % at
	r._effects.append({"kind": "SWEEP", "params": p})
	return true


## "For each creature destroyed this way, its controller creates a 1/1 white Spirit creature token with flying.": every player that many times.
static func _each_done(r: OracleIr, s: String) -> bool:
	var m := _m("^for each (.+? this way), (.+)$", s)
	if m == null:
		return false
	var body := m.get_string(2)
	var theirs := _m("^(?:its|that (?:creature|permanent|land|artifact|enchantment|card|token)'s) (?:controller|owner) (.+)$", body)
	if theirs == null:
		var mine := _m("^(?:you )?(create|draw|put|gain|lose|scry|surveil|investigate|amass|mill|discard)\\b(.*)$", body)
		if mine != null:
			return r._clause("%s%s for each %s" % [mine.get_string(1), mine.get_string(2), m.get_string(1)])
		## ("Destroy all creatures target player controls. For each creature that died this way, that player creates ...")
		theirs = _m("^that player ((?:creates|draws|gains|loses|mills|discards)\\b.+)$", body)
		if theirs == null or r.AboutWords._whose(r) == "":
			return false
	var that := body.to_lower().begins_with("that player ")
	var much: Variant = this_way(r, m.get_string(1))
	if not (much is Dictionary):
		return false
	if not that:
		(much as Dictionary)["mine"] = true
	var may := body.to_lower().contains(" may ")
	var list: Array = r._seat_part(theirs.get_string(1).trim_prefix("may "), true)
	if list.size() != 1:
		return false
	var fx: Dictionary = list[0]
	var fp: Dictionary = fx["params"]
	var key := str({"CREATE_TOKEN": "count", "DRAW": "n", "GAIN_LIFE": "n", "LOSE_LIFE": "n", "MILL": "n", "DISCARD": "n", "SEARCH_LIBRARY": "n", "DEAL_DAMAGE": "n"}.get(str(fx["kind"]), ""))
	if key == "" or not typeof(fp.get(key, 1)) in [TYPE_INT, TYPE_FLOAT] or not bool(fp.get("as_seat", false)):
		return false
	(much as Dictionary)["mult"] = int(fp.get(key, 1))
	fp[key] = much
	var p := {"who": r.AboutWords._whose(r) if that else "EACH_PLAYER", "link": "seat_%d" % (r._effects.size() + 1), "do": list}
	if may:
		p["may"] = true
		p["bot"] = true
		p["prompt"] = OracleIr._cap(theirs.get_string(1).trim_prefix("may ")) + " (for each %s)?" % m.get_string(1)
	r._effects.append({"kind": "AS_PLAYERS", "params": p})
	return true


static func _twice(r: OracleIr, s: String) -> bool:
	## "Target creature you control explores, then it explores again."
	var again := _m("^(.+? (explores|connives)), then it \\2 again$", s)
	if again != null:
		var e1 := r._effects.size()
		if not r._clause(again.get_string(1)) or r._effects.size() != e1 + 1:
			return false
		r._effects.append((r._effects[e1] as Dictionary).duplicate(true))
		return true
	var m := _m("^((?:proliferate|incubate|populate|manifest|explore|investigate|scry|surveil|amass|venture|~ connives)\\b[^,.\"]*?) (twice|three times)$", s)
	if m == null:
		return false
	for k in 2 if m.get_string(2).to_lower() == "twice" else 3:
		if not r._clause(m.get_string(1)):
			return false
	return true


# --- Chosen as it resolves, not targeted (CR 608.2d, 115.10a) -----------------------------------------------

## What comes before "a creature you control" when that is something chosen as the effect happens.
const BEFORE := "^(?:(?:.*(?:, |\\band |\\bthen ))?(?:you )?(?:may )?(?:choose|tap|untap|destroy|exile|goad|transform|detain|regenerate|suspect|return|gain control of|" \
	+ "tap or untap|double [a-z +/0-9-]+ on|(?:put|remove|move) [^.]*?\\b(?:on|from|onto)|~ deals [^.]+ to|attach [^.]+ to) )$"


## Reads the sentence as if it said "target", then makes that slot one that's filled as the ability resolves: PICK_OBJECT asks for it just
## before the effects of this sentence, and everything after ("It gains haste ...") finds it in the same slot.
static func _chosen(r: OracleIr, s: String) -> bool:
	if s.contains("\""):
		return false
	if _player_chosen(r, s):
		return true
	var rx := RegEx.create_from_string("(?i)\\b(an?|another|up to one|up to one other|up to two|up to two other) (" + THING
		+ "s?)(?= (?:you control|you don't control|an opponent controls|that player controls|target (?:player|opponent) controls|they control)\\b|$|,|\\.| and | gains?\\b| gets?\\b)")
	for m in rx.search_all(s):
		var before := s.substr(0, m.get_start())
		if m.get_string(2).to_lower().contains("target") or (before != "" and _m(BEFORE, before) == null):
			continue
		var how := m.get_string(1).to_lower()
		var after := s.substr(m.get_end())
		if before == "" and not _m("^ (?:you control )?(?:gains?|gets?|becomes?|fights?|deals|can't|phases)\\b", after):
			continue
		var many := 2 if how.contains("two") else 1
		var said: String = before + {"a": "target ", "an": "target ", "another": "another target "}.get(how, how + " target ") + m.get_string(2) + after
		var nth := RegEx.create_from_string("(?i)\\btarget\\b").search_all(before).size()
		var t0 := r._targets.size()
		var e0 := r._effects.size()
		if not r._clause(said) or r._targets.size() < t0 + nth + many:
			r._targets.resize(t0)
			r._effects.resize(e0)
			continue
		var fine := true
		var asks: Array = []
		for k in many:
			var slot: Dictionary = r._targets[t0 + nth + k]
			if str(slot.get("kind", "")) != "PERMANENT" or slot.has("times") or slot.has("chosen"):
				fine = false
				break
			asks.append({"kind": "PICK_OBJECT", "params": {"slot": t0 + nth + k, "query": (slot.get("query", {}) as Dictionary).duplicate(true), "optional": bool(slot.get("optional", false)) or before.to_lower().ends_with("you may choose ")}})
			slot["chosen"] = true
			slot["optional"] = true
		if not fine:
			r._targets.resize(t0)
			r._effects.resize(e0)
			continue
		## (just before the first effect that is about it: "Incubate 2, then transform an Incubator token you control.")
		var at := e0
		while at < r._effects.size() and not _about_slots((r._effects[at] as Dictionary)["params"], t0 + nth, t0 + nth + many):
			at += 1
		if at >= r._effects.size():
			at = e0
		var gate: Dictionary = (r._effects[at] as Dictionary)["params"] if at < r._effects.size() else {}
		for i in asks.size():
			for g in ["if_link", "if_not_link"]:
				if gate.has(g):
					((asks[i] as Dictionary)["params"] as Dictionary)[g] = gate[g]
			r._effects.insert(at + i, asks[i])
		return true
	return false


## "Choose an opponent.", "choose a player at random", "Choose a second player to draw a card.", "choose an opponent who controls more lands
## than you": "that player" and "they" in what follows is the one chosen.
static func _player_chosen(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:then )?choose (an opponent|a player|another player|a second player|a third player)( at random)?( with the most life(?: or tied for most life)?(?: among your opponents)?| who [^,]+)?$", s)
	if m == null:
		return false
	var p := {"slot": r._targets.size()}
	match m.get_string(1).to_lower():
		"an opponent":
			p["opponent"] = true
		"another player":
			p["other"] = true
		"a second player":
			p["apart"] = 1
		"a third player":
			p["apart"] = 2
	if p.has("apart") and (r._targets.size() < int(p["apart"]) or r._targets.slice(-int(p["apart"])).any(func(d: Dictionary) -> bool: return str(d["kind"]) != "PLAYER" or not d.has("chosen"))):
		return false
	if m.get_string(2) != "":
		p["random"] = true
	var how := m.get_string(3).to_lower()
	if how.begins_with(" with the most life"):
		p["most_life"] = true
	elif how != "":
		var asked := OracleIr.AboutWords.asked_of(how.trim_prefix(" who "))
		if asked.is_empty():
			return false
		p["cond"] = asked
	var query: Dictionary = {"opponent": true} if p.has("opponent") else {}
	if r._add_target("PLAYER", query) != int(p["slot"]):
		return false
	var slot: Dictionary = r._targets[int(p["slot"])]
	slot["chosen"] = true
	slot["optional"] = true
	r._effects.append({"kind": "PICK_PLAYER", "params": p})
	return true


static func _about_slots(v: Variant, from: int, to: int) -> bool:
	if v is Dictionary:
		for k in v:
			if typeof(v[k]) in [TYPE_INT, TYPE_FLOAT] and str(k) in ["target", "a", "b", "of", "from_target", "but_target", "to"] and int(v[k]) >= from and int(v[k]) < to:
				return true
			if _about_slots(v[k], from, to):
				return true
	elif v is Array:
		return (v as Array).any(func(x: Variant) -> bool: return _about_slots(x, from, to))
	elif v is String and str(v).contains("TARGET_"):
		var m := _m("TARGET_(\\d+)$", v)
		return m != null and int(m.get_string(1)) >= from and int(m.get_string(1)) < to
	return false


# --- New effects ------------------------------------------------------------------------------------------

const COLORS := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}


## "Move a +1/+1 counter from target creature onto another target creature", "move any number of counters from among creatures you control
## onto that creature" (CR 122.5).
static func _moved_counters(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:you )?move (an?|two|three|four|five|x|\\d+|all|any number of|one or more|up to (?:one|two|three|four|five|x|\\d+)) (?:([+-]\\d/[+-]\\d|[a-z]+) )?counters?( of each kind not on ~)? from (?:among )?(.+?) onto (.+)$", s)
	if m == null or m.get_string(2).to_lower() in ["of", "or"]:
		return false
	var how := m.get_string(1).to_lower()
	var p := {"up_to": how.begins_with("up to ") or how == "any number of"}
	if m.get_string(3) != "":
		if not how in ["a", "an"]:
			return false
		p["new_kinds"] = true
	elif how in ["any number of", "one or more"]:
		p["any"] = true
		p["up_to"] = true
		if how == "one or more":
			p["some"] = true
	elif how == "all":
		p["all"] = true
	else:
		p["n"] = r._amt(how.trim_prefix("up to "))
	if m.get_string(2) != "":
		p["name"] = m.get_string(2).to_lower()
	var from := m.get_string(4)
	if _m("^(?:~|it|that .+|(?:an)?other target .+|target .+|enchanted .+|equipped .+|all .+|each .+)$", from) == null:
		from = "all " + from
	var who := r._permanent_ref(from)
	if who.is_empty() or (who.has("each") and p.has("n")):
		return false
	var to := m.get_string(5)
	var with_same := _m("^(.+) with the same controller$", to)
	if with_same != null:
		to = with_same.get_string(1)
	var second := _m("^a second (target .+)$", to)
	if second != null:
		to = "another " + second.get_string(1)
	## ("an opponent" and the like aren't places a counter is put by this)
	var end := r._permanent_ref(to)
	if end.is_empty() or end.has("each") or JSON.stringify(end) == JSON.stringify(who):
		return false
	if with_same != null:
		if not end.has("target"):
			return false
		(r._targets[int(end["target"])] as Dictionary)["relation"] = "SAME_CONTROLLER"
	p.merge(who)
	p["move_to"] = end
	r._effects.append({"kind": "TAKE_COUNTERS", "params": p})
	return true


static func _special(r: OracleIr, s: String) -> bool:
	if _moved_counters(r, s) or OracleIr.AboutWords.counters(r, s) or OracleIr.AboutWords.sentence(r, s):
		return true
	var sky := _m("^it becomes (day|night)$", s)
	if sky != null:
		r._effects.append({"kind": "SET_DAY", "params": {"to": sky.get_string(1).to_lower()}})
		return true
	## "Remove up to three counters from target permanent." / "Remove a counter from target creature you control." / "Remove X counters from ~.":
	## of any kinds, picked as they're removed
	var m := _m("^remove (a|one|two|three|four|five|x|\\d+|any number of|up to (?:one|two|three|four|five|x|\\d+)) (?:([+-]\\d/[+-]\\d|[a-z]+) )?counters? from (.+)$", s)
	if m != null and not m.get_string(2).to_lower() in ["of", "or"] and not m.get_string(3).contains(","):
		var how := m.get_string(1).to_lower()
		var p := {"up_to": how.begins_with("up to ") or how == "any number of"}
		if how == "any number of":
			p["any"] = true
		else:
			p["n"] = r._amt(how.trim_prefix("up to "))
		if m.get_string(2) != "":
			p["name"] = m.get_string(2).to_lower()
		var who := r._host_ref(m.get_string(3))
		if who.is_empty() or who.has("each"):
			return false
		p.merge(who)
		r._effects.append({"kind": "TAKE_COUNTERS", "params": p})
		return true
	## "Double target creature's power and toughness until end of turn."
	m = _m("^(?:until end of turn, )?double (target .+?)'s power and toughness(?: until end of turn)?$", s)
	if m == null:
		m = _m("^(?:until end of turn, )?double the power and toughness of (target .+?)(?: until end of turn)?$", s)
	if m != null and s.to_lower().contains("until end of turn"):
		var at := r._target(m.get_string(1))
		if at < 0:
			return false
		r._effects.append({"kind": "PUMP", "params": {"target": at, "power": {"expr": "TARGET_POWER", "target": at}, "toughness": {"expr": "TARGET_TOUGHNESS", "target": at},
			"duration": "END_OF_TURN"}})
		return true
	## "You may play up to two additional lands this turn."
	m = _m("^(?:you may )?play (?:up to )?(two|three|x) additional lands this turn$", s)
	if m != null:
		r._effects.append({"kind": "EXTRA_LAND", "params": {"n": r._amt(m.get_string(1))}})
		return true
	## "Turn target face-down creature face up."
	m = _m("^turn (target face-down creature.*?) face up$", s)
	if m != null:
		var ft := r._target(m.get_string(1))
		if ft < 0:
			return false
		r._effects.append({"kind": "TURN_UP", "params": {"target": ft}})
		return true
	## "You may turn a permanent you control face up."
	m = _m("^turn an? (?:face-down )?(creature|permanent) you control face up$", s)
	if m != null:
		var down := {"face_down": true, "controller": "SOURCE_CONTROLLER"}
		down.merge({"type": "creature"} if m.get_string(1) == "creature" else {"permanent": true})
		r._targets.append({"kind": "PERMANENT", "query": down, "chosen": true, "optional": true})
		r._effects.append({"kind": "PICK_OBJECT", "params": {"slot": r._targets.size() - 1, "query": down, "who": "CONTROLLER"}})
		r._effects.append({"kind": "TURN_UP", "params": {"target": r._targets.size() - 1}})
		return true
	## "Put any number of cards from your hand on the bottom of your library, then draw that many cards [plus one]."
	## "Until end of turn, spells ...", "Your opponents can't gain life this turn.", "Players can't gain life this turn."
	m = _m("^(players|your opponents|each opponent|target player|target opponent|that player|you) can't gain life (?:this turn|(for the rest of the game))$", s)
	if m != null:
		var who2 := {"players": "EACH_PLAYER", "your opponents": "EACH_OPPONENT", "each opponent": "EACH_OPPONENT", "you": "CONTROLLER"}.get(m.get_string(1).to_lower(), "") as String
		if m.get_string(1).to_lower() == "that player":
			who2 = _that_who(r)
		elif who2 == "":
			var pt := r._target(m.get_string(1))
			if pt < 0:
				return false
			who2 = "TARGET_%d" % pt
		r._effects.append({"kind": "NO_LIFE_GAIN", "params": {"who": who2}})
		if m.get_string(2) != "":
			(r._effects[r._effects.size() - 1]["params"] as Dictionary)["game"] = true
		return true
	return false


# --- "with the greatest power among creatures they control" -------------------------------------------------

## The sentence with that part as a plain limit ("with power 900107 or less"): the number stands for the query key `most` {stat, among: whose
## things it's compared with}. Unchanged when there is none.
static func most(r: OracleIr, s: String) -> String:
	var t := RegEx.create_from_string("(?i)\\bthe ([a-z]+) with the greatest (power|toughness|mana value) or tied for (?:the )?greatest (?:power|toughness|mana value)\\b").sub(s, "a $1 with the greatest $2")
	var m := _m("^(.*?)( you control| they control| that player controls)? with the (?:greatest|highest) (power|toughness|mana value)( among (.+?)( you control| they control| that player controls| on the battlefield| (?:target opponent|your opponents|an opponent) controls?)?)?(?= gains?\\b| gets?\\b| until\\b|,|$)(.*)$", t)
	if m == null:
		return s
	var kinds := m.get_string(5).to_lower()
	var q := {}
	for word in kinds.replace(",", " ").split(" ", false):
		if str(word) in ["and", "or", "other"]:
			continue
		var one := str(word).trim_suffix("s")
		if one == "permanent":
			continue
		if not one in ["creature", "artifact", "enchantment", "planeswalker", "land"]:
			return s
		(q.get_or_add("type_any", []) as Array).append(one)
	if kinds == "" and _m("\\bcreature$", m.get_string(1)) != null:
		q["type_any"] = ["creature"]
	var spec := {"stat": m.get_string(3).to_lower(), "among": q, "of": "ALL" if m.get_string(6).to_lower().strip_edges() == "on the battlefield" else "SAME"}
	return "%s%s with %s %d or less%s" % [m.get_string(1), m.get_string(2), m.get_string(3).to_lower(), r._limit_number({"most": spec}), m.get_string(7)]


## Whole lines in other words; "" when there's nothing to change.
const LINE_SAME := [
	["(?i)^(whenever a creature an opponent controls attacks, (?:if you're the defending player, )?)((?:create|draw|you) .+?) unless that creature's controller pays (\\{[^ ]+\\})\\.?$",
		"$1that creature's controller may pay $3. If they don't, $2."],
	["(?i)^as long as enchanted creature is face down, it can't be turned face up\\.?$", "Enchanted creature can't be turned face up."],
	["(?i)^at the beginning of the monarch's end step, that player ", "At the beginning of each player's end step, if that player is the monarch, that player "],
	["(?i)^(.*)\\b(?:put|return) (all|each) ((?:permanent |creature )?cards?) exiled with (?:it|~) (?:onto|to) the battlefield under the control of that card's owner\\.?$", "$1return $2 $3 exiled with ~ to the battlefield under its owner's control."],
	["(?i)^(.*)\\b(?:put|return) (all|each) ((?:permanent |creature )?cards?) exiled with it (?:onto|to) the battlefield( under [a-z' ]+)?\\.?$", "$1return $2 $3 exiled with ~ to the battlefield$4."],
	["(?i)^(.*)\\breturn (all|each) ((?:permanent |creature )?cards?) exiled with ~ to the battlefield\\.?$", "$1return $2 $3 exiled with ~ to the battlefield under your control."],
	["(?i)^~ has flash as long as (.+)$", "You may cast ~ as though it had flash if $1"],
	["(?i)^(\\{.+: )~ loses (defender) and becomes (an? [a-z]+) until end of turn\\.?$", "$1~ loses $2 until end of turn. ~ becomes $3 until end of turn."],
	["(?i)^exile any number of target creatures that have ([-+]1/[-+]1) counters on them\\.?$", "Exile any number of target creatures with a $1 counter on them."],
	["(?i)\\bput target permanent you own on the bottom of your library\\.?$", "Put target permanent you own on the bottom of its owner's library."],
	["(?i)^for (every (?:two|three|four|five|six|seven|eight|nine|ten) [^,]+|each [^,]+), ([^,.]+? gets? \\+\\d+/\\+\\d+)\\.?$", "$2 for $1."],
	["(?i)^(.*) activate only if ([^.]+?) and only once\\.?$", "$1 Activate only if $2. Activate only once."],
	["(?i)^(.*)\\blook at its controller's hand\\.?$", "$1Look at that player's hand."],
	["(?i)^(.*: )turn target face-down attacking creature you control face up\\.?$", "$1Turn target attacking face-down creature you control face up."],
	["(?i)^target player discards their hand unless they pay 7 life\\.?$", "Target player may pay 7 life. If they don't, they discard their hand."],
	["(?i)^when you cast your next (instant or sorcery|instant|sorcery|creature) spell this turn, (.+)$", "When you next cast an $1 spell this turn, $2"],
	["(?i)^creatures with power greater than ~'s power can't block it\\.?$", "~ can't be blocked by creatures with greater power."],
	["(?i)^(\\{.+: )creatures without defender can't block ~ this turn\\.?$", "$1~ can't be blocked this turn except by creatures with defender."],
	["(?i)^you may have ~ assign (?:his|her|their) combat damage as though (?:he|she|they) weren't blocked\\.?$", "You may have ~ assign its combat damage as though it weren't blocked."],
	["(?i)^when(?:ever)? ~ blocks a creature, destroy both creatures\\.?$", "Whenever ~ blocks a creature, destroy that creature and ~."],
	["(?i)\\b(create an? \\d+/\\d+) ([A-Z][a-z]+ creature token) that's ([a-z]+, [a-z]+, and [a-z]+)\\b", "$1 $3 $2"],
	["(?i)^each player may play an additional land during each of their turns\\.?$", "Each player may play an additional land on each of their turns."],
	["(?i)^whenever you attack with ~ and another (legendary creature|[a-z]+), ", "Whenever ~ and at least one other $1 attack, "],
	["(?i)^(.+: )until end of turn, ~ has base power (\\d+) and gains ([a-z ]+?)\\.?$", "$1~ has base power $2 until end of turn. ~ gains $3 until end of turn."],
	["(?i)\\buntap up to two target creatures and up to two target lands\\.?$", "Untap up to two target creatures. Untap up to two target lands."],
	["(?i)\\b(target opponent|target player) exiles a creature they control and their graveyard\\.?$", "$1 exiles a creature they control. Exile that player's graveyard."],
	["(?i)\\btarget creatures that have ([^.]+? counters) on them\\.?$", "target creatures with $1 on them."],
	["(?i)^~ enters with two \\+1/\\+1 counters on it for each time it was kicked\\.?$", "~ enters with a number of +1/+1 counters on it equal to twice the number of times it was kicked."],
	["(?i)^~ enters with two \\+1/\\+1 counters on it for each creature that convoked it\\.?$", "~ enters with a number of +1/+1 counters on it equal to twice the number of creatures that convoked it."],
	["(?i)^(if ~ was kicked, it enters with (?:two|three|four)) additional ", "$1 "],
	["(?i)^(whenever you cast an? )([a-z]+), ([a-z]+), or ([a-z]+) (spell, )", "$1$2 or $3 or $4 $5"],
	["(?i)\\btap enchanted creature and remove it from combat\\.?$", "tap enchanted creature. Remove enchanted creature from combat."],
	["(?i)^(at the beginning of your upkeep, )sacrifice ~ unless any player pays (\\{\\d\\})\\.?$", "$1any player may pay $2. If no player does, sacrifice ~."],
	["(?i)^(\\{.+: )(.+?) unless any player pays (\\{\\d\\})\\.?$", "$1Any player may pay $3. If no player does, $2."],
	["(?i)^unless any player pays (\\{\\d\\}), (.+)$", "Any player may pay $1. If no player does, $2"],
	["(?i)^(.+?\\. )then if any player pays (\\{\\d\\}), (.+)$", "$1Any player may pay $2. If a player does, $3"],
	["(?i)^creatures you control get \\+0/\\+1 until end of turn\\. they get an additional \\+0/\\+2 until end of turn unless any player pays \\{2\\}\\.?$",
		"Creatures you control get +0/+1 until end of turn. Any player may pay {2}. If no player does, creatures you control get +0/+2 until end of turn."],
	["(?i)^target creature gets \\+1/\\+1 until end of turn\\. that creature gets an additional \\+4/\\+4 until end of turn unless any player pays \\{2\\}\\.?$",
		"Target creature gets +1/+1 until end of turn. Any player may pay {2}. If no player does, that creature gets +4/+4 until end of turn."],
	["(?i)^as long as you've discarded a card this turn, you may pay (\\{.+?\\}) to cast ~\\.?$", "If you've discarded a card this turn, you may pay $1 rather than pay ~'s mana cost."],
	["(?i)^you can't sacrifice ([a-z]+) tokens\\.?$", "$1 tokens you control can't be sacrificed."],
	["(?i)^equip—pay (\\{\\d\\}) or remove a counter from ~\\.?$", "Equip—$1 or Remove a counter from ~."],
	["(?i)^whenever you create or sacrifice a token, ", "Whenever a token you control enters or you sacrifice a token, "],
	["(?i)^whenever you create a token, ", "Whenever a token you control enters, "],
	["(?i)^whenever you create one or more tokens, ", "Whenever one or more tokens you control enter, "],
	["(?i)\\breturn each other (creature|permanent|artifact) you control to its owner's hand\\.?$", "return all other $1s you control to their owners' hands."],
	["(?i)^return each creature that dealt damage this turn to its owner's hand\\.?$", "Return all creatures that dealt damage this turn to their owners' hands."],
	["(?i)^(at the beginning of the next end step, destroy all non-wall creatures) that player controls (that didn't attack this turn)\\. ignore this effect for each creature the player didn't control continuously since the beginning of the turn\\.?$",
		"$1 the active player has controlled continuously since the beginning of the turn $2."],
	["(?i)^(whenever a player attacks with one or more creatures, destroy all untapped non-wall creatures) that player controls that didn't attack, except for creatures the player hasn't controlled continuously since the beginning of the turn\\.?$",
		"$1 the active player has controlled continuously since the beginning of the turn that aren't attacking."],
	["(?i)^(as long as [^,]+, )?for (each [^,]+?), you may have that creature assign its combat damage as though it weren't blocked\\.?$", "$1$2 can assign its combat damage as though it weren't blocked."],
	["(?i)^(.+?) (?:have|has|gains?) \"you may have ~ assign its combat damage as though it weren't blocked\\.?\"$", "$1 can assign their combat damage as though they weren't blocked."],
	["(?i)\\btarget ((?:[a-z]+ )?)(creature|permanent) that's (attacking or blocking|blocking or attacking|attacking|blocking)(?=[.,])", "target $1$3 $2"],
	["(?i)\\bflip it\\b(?=\\.$)", "flip ~"],
	["(?i)\\bsupport x\\b", "put a +1/+1 counter on each of up to X target creatures"],
	["(?i)^you can spend mana of any type to cast (.+)$", "You may spend mana as though it were mana of any type to cast $1"],
	["(?i)^each (vehicle|land)( you control)? gets (.+?) as long as it's a creature\\.?$", "Each $1 creature$2 gets $3."],
	["(?i)^(.+?) can't be the targets of (spells\\b.*)$", "$1 can't be the target of $2"],

	["(?i)\\b(you may exile (?:~|it|him|her))\\. If you do, return (it|him|her) to the battlefield transformed ", "$1, then return $2 to the battlefield transformed "],
	["(?i)\\bthat player chooses draw step, main phase, or combat phase\\. The player skips each instance of the chosen step or phase this turn\\.?$",
		"that player skips their draw step, main phases, or combat phases this turn."],
	["(?i)^you draw a card during each opponent's draw step\\.?$", "At the beginning of each opponent's draw step, draw a card."],
	["(?i)^if ([^.\"]+?), you may cast ~ as though it had flash\\.$", "You may cast ~ as though it had flash if $1."],
	["(?i)\\b(?<!each )(other )?(creature|permanent|artifact)s (you control|your opponents control) with counters on them (have|get|gain|can't)\\b", "each $1$2 $3 with a counter on it $4"],
	["(?i)\\bcreatures (you control |your opponents control )?with (no counters on them|power or toughness \\d+ or (?:less|greater)) (have|get|gain|can't)\\b", "each creature $1with $2 $3"],
	## "a creature other than ~" is another creature
	["(?i)\\b(up to one )target " + _THING + " other than ~(?!')", "$1other target $2"],
	["\\bTarget " + _THING + " other than ~(?!')", "Another target $1"],
	["\\btarget " + _THING + " other than ~(?!')", "another target $1"],
	["(?i)\\b(each|all|for each|number of|control no) " + _THING + " other than ~(?!')", "$1 other $2"],
	["\\b(?<!such )an? " + _THING + " other than ~(?!')", "another $1"],
	["(?i)^" + _THING + " other than ~(?= (?:get|have|gain|can't|become))", "Other $1"],
	## a permanent's rule said the short way
	["(?i)^((?!spells |players |you |your |creature spells of |nontoken ).+?) spells( with [^,.]+)? can't be cast\\.?$", "Players can't cast $1 spells$2."],
	["(?i)^double all damage (~|equipped creature|enchanted creature) would deal\\.?$", "If $1 would deal damage to a permanent or player, it deals double that damage instead."],
	["(?i)^double all damage that creature sources you control would deal\\.?$", "If a creature you control would deal damage to a permanent or player, it deals double that damage instead."],
	["(?i)^double all damage that creatures you control with counters on them would deal\\.?$", "If a creature you control with a counter on it would deal damage to a permanent or player, it deals double that damage instead."],
	["(?i)^double all damage that sources you control of the chosen type would deal\\.?$", "If a source you control of the chosen type would deal damage to a permanent or player, it deals double that damage instead."],
	["(?i)^each other ([a-z]+) you control gets (.+?) and has (.+)$", "Other $1s you control get $2 and have $3"],
	["(?i)^each ([a-z ]+?) you control has (ward .+)$", "$1s you control have $2"],
	["(?i)^as long as (~ is on the battlefield), players can't cycle cards\\.?$", "Players can't cycle cards."],
	["(?i)^(~ has flash) as long as (.+?)\\.?$", "As long as $2, $1."],
	["(?i)^(~ gets [^.]+?) as long as it isn't (attacking or blocking)\\.?$", "As long as ~ isn't $2, $1."],
	["(?i)^~ has hexproof unless it's (attacking(?: or blocking)?)\\.?$", "As long as ~ isn't $1, ~ has hexproof."],
]
const _THING := "((?:(?!if )[a-z-]+ )*?(?:creature|permanent|artifact|land|enchantment|planeswalker|Thopter|artifacts and creature)s?(?: you control| you don't control| an opponent controls)?)"


static func line_said(line: String) -> String:
	for row in LINE_SAME:
		var rx := RegEx.create_from_string(str(row[0]))
		if rx.search(line) == null:
			continue
		var out := rx.sub(line, str(row[1]))
		out = out.replace(" on it have ", " on it has ").replace(" on it get ", " on it gets ").replace(" on it gain ", " on it gains ").replace(" no counters on them ", " no counters on it ")
		return RegEx.create_from_string("((?:less|greater|no counters on it)) (have|get|gain)\\b").sub(out, "$1 $2s").replace(" haves ", " has ")
	return ""


# --- Legendary tokens with a name --------------------------------------------------------------------------

## "create Voja, Friend to Elves, a legendary 3/3 green and white Wolf creature token." -> "create a legendary 3/3 green and white Wolf creature
## token named Voja, Friend to Elves." (CR 111.4). Its name in a later sentence is that token. "§" keeps a comma in the name together.
static func named_tokens(raw: String) -> String:
	## ("If a creature is destroyed this way, you gain life equal to its toughness.": that creature's)
	var text := raw
	if raw.contains(" this way, "):
		text = RegEx.create_from_string("(?i)\\b(if an? [^.\"]+? (?:is|was) (?:destroyed|sacrificed|discarded|exiled|returned) this way, [^.\"]+? equal to )(?:its|that (?:card|creature|permanent)'s) (power|toughness|mana value)\\b").sub(raw, "$1their total $2", true)
	if not text.contains(", a legendary "):
		return text
	var rx := RegEx.create_from_string("\\b([Cc]reates?) ((?:The )?[A-Z][^.\"{}]*?), a legendary ([^.\"]*? tokens?)\\b")
	var m := rx.search(text)
	if m == null:
		return text
	var full := m.get_string(2)
	var short := full.get_slice(",", 0)
	var tail := text.substr(m.get_end())
	## its own abilities say ~, the other sentences say "that token"
	var out := ""
	var quoted := false
	for piece in tail.split("\""):
		if quoted:
			out += "\"" + _swap(piece, full, short, "~") + "\""
		else:
			out += _swap(piece, full, short, "that token")
		quoted = not quoted
	return text.substr(0, m.get_start()) + "%s a legendary %s named %s" % [m.get_string(1), m.get_string(3), full.replace(",", "§")] + out


static func _swap(piece: String, full: String, short: String, to: String) -> String:
	var out := piece.replace(full, to)
	return RegEx.create_from_string("\\b" + short + "\\b").sub(out, to, true)


## "Exile all cards from your hand, then draw that many cards.": two things in one sentence, when either is only known here.
static func _halves(r: OracleIr, s: String) -> bool:
	if s.contains("\"") or _m("^(?:if|when|whenever|at|for each|until|as long as|you may|unless) ", s) != null:
		return false
	var t0 := r._targets.size()
	var e0 := r._effects.size()
	for sep in [", then ", " and "]:
		var at := s.to_lower().find(sep)
		var tries := 0
		while at > 0 and tries < 2:
			var right := s.substr(at + str(sep).length())
			if _m("^(?:you |then )?[a-z~]+ .", right) != null and r._clause(s.substr(0, at)) and r._effects.size() > e0:
				var mid := r._effects.size()
				if r._clause(right) and r._effects.size() > mid:
					return true
			r._targets.resize(t0)
			r._effects.resize(e0)
			at = s.to_lower().find(sep, at + 1)
			tries += 1
	return false


# --- Any number of things, and what was done "this way" ------------------------------------------------------

const ACTS := {"sacrifice": "SACRIFICE", "discard": "DISCARD", "tap": "TAP", "untap": "UNTAP", "reveal": "REVEAL", "exile": "EXILE", "return": "HAND", "put": "PUT"}
const WHO := {"": "CONTROLLER", "you": "CONTROLLER", "each player": "EACH_PLAYER", "each opponent": "EACH_OPPONENT", "that player": "THAT", "target player": "TARGET", "target opponent": "TARGET"}


## "You may tap any number of untapped creatures you control.", "Sacrifice any number of other permanents", "discard up to two cards", "Reveal any
## number of white cards in your hand", "Put any number of land cards from your hand onto the battlefield tapped": DO_SOME.
static func _some(r: OracleIr, s: String) -> bool:
	## "Sacrifice any number of lands, then draw that many cards."
	var two := _m("^([^\"]*?(?:any number of|one or more|up to \\w+) [^\"]+?), then (.+)$", s)
	if two != null:
		return _some(r, two.get_string(1)) and r._clause(two.get_string(2))
	if _m("^draw that many cards plus one$", s) != null:
		r._effects.append({"kind": "DRAW", "params": {"n": {"expr": "EVENT_AMOUNT", "add": 1}}})
		return true
	## "sacrifice all other creatures you control"
	var each := _m("^sacrifice all (?:the )?(.+?)(?: you control)?$", s)
	if each != null and _m("\\b(?:that|those|them|of)\\b", each.get_string(1)) == null:
		var eq := r._event_subject(singular(each.get_string(1)), false)
		if eq.is_empty():
			return false
		eq["controller"] = "SOURCE_CONTROLLER"
		r._effects.append({"kind": "MOVE_ALL", "params": {"to": "GRAVEYARD", "query": eq}})
		return true
	## "Reveal a creature card in your hand." (the one kept in mind for "that card")
	var one := _m("^(?:you )?reveal (an?) ((?:[a-z]+ )*?card(?: with [^.]+)?) ((?:from|in) your hand)$", s)
	if one != null:
		if not _some(r, "reveal up to one %s %s" % [one.get_string(2), one.get_string(3)]):
			return false
		((r._effects[-1] as Dictionary)["params"] as Dictionary)["must"] = true
		return true
	var m := _m("^(?:(you|each player|each opponent|that player|target player|target opponent) )?(?:may )?(sacrifice|discard|tap|untap|reveal|exile|return|put)s? (any number of|one or more|up to (one|two|three|four|five|six|seven|eight|nine|ten|x|\\d+)) (.+)$", s)
	if m == null or s.contains("\"") or _m("\\btarget\\b", m.get_string(5)) != null:
		return false
	var act := str(ACTS[m.get_string(2).to_lower()])
	var p := {"act": act}
	if m.get_string(4) == "":
		p["any"] = true
	else:
		p["n"] = r._amt(m.get_string(4))
	var what := m.get_string(5)
	var tail := _m("^(.+?) (?:from|in) (?:your|their) hand (onto the battlefield( tapped)?|on the bottom of (?:your|their) library(?: in any order)?)$", what)
	if act == "PUT":
		if tail == null:
			return false
		what = tail.get_string(1)
		p["act"] = "PLAY" if tail.get_string(2).to_lower().begins_with("onto") else "BOTTOM"
		p["zone"] = "HAND"
		if tail.get_string(3) != "":
			p["tapped"] = true
	elif act == "REVEAL" or act == "DISCARD":
		p["zone"] = "HAND"
		var hand := _m("^(.+?) (?:from|in) (?:your|their) hand$", what)
		if hand != null:
			what = hand.get_string(1)
		elif act == "REVEAL":
			return false
	elif act == "EXILE" or act == "HAND":
		var from := _m("^(.+?) from (?:your|their) (graveyard|hand)( to (?:your|their) hand)?$", what)
		if from != null:
			if (from.get_string(3) != "") != (act == "HAND"):
				return false
			p["zone"] = from.get_string(2).to_upper()
			what = from.get_string(1)
		elif act == "HAND":
			var home := _m("^(.+?) to (?:your|their|its) (?:owner's |owners' |owner's? )?hands?$", what)
			if home == null:
				return false
			what = home.get_string(1)
	if p.has("zone"):
		var kind := _m("^(.*?) ?cards?$", what)
		if kind == null:
			## ("creature cards with power 5 or greater", "cards with {X} in their mana cost")
			kind = _m("^(.*?) ?cards?( with .+)$", what)
			if kind == null:
				return false
			var wf: Dictionary = r._search_kind("a %scard%s" % [kind.get_string(1) + (" " if kind.get_string(1) != "" else ""), kind.get_string(2).to_lower().replace(" in their mana cost", " in its mana cost")], r._x_override)
			if not (wf.get("filter") is Dictionary) or (wf["filter"] as Dictionary).is_empty() or not OracleIr.words_known(wf["filter"]):
				return false
			p["query"] = wf["filter"]
		elif kind.get_string(1) != "":
			var f: Variant = r._card_filter(kind.get_string(1))
			if not (f is Dictionary) or (f as Dictionary).is_empty():
				return false
			p["query"] = f
	else:
		## (whose they are is said by who does it: "sacrifice any number of artifacts", CR 701.21a)
		var q := r._event_subject(singular(what), false)
		if q.is_empty():
			return false
		p["query"] = q
	var who := str(WHO[m.get_string(1).to_lower()])
	if who == "THAT":
		who = _that_who(r)
	elif who == "TARGET":
		var at := r._target(m.get_string(1))
		if at < 0:
			return false
		who = "TARGET_%d" % at
	p["who"] = who
	r._effects.append({"kind": "DO_SOME", "params": p})
	return true


## What an effect has to be for "<verb> this way" to be about it.
const DONE_BY := {
	"sacrificed": ["SACRIFICE", "SACRIFICE_GREATEST"], "discarded": ["DISCARD", "DISCARD_CHOSEN", "DISCARD_SOME_RANDOM"], "destroyed": ["DESTROY", "DESTROY_ALL", "DESTROY_ALL_POWER"],
	"exiled": ["SWEEP", "EXILE_ALL", "MOVE_ZONE", "EXILE_GRAVEYARD", "EXILE_CARD"], "returned": ["MOVE_ALL", "MOVE_ZONE", "RETURN_FROM_GRAVEYARD", "RETURN_ALL_GY", "BOUNCE_ANY"],
	"milled": ["MILL"], "tapped": [], "untapped": [], "revealed": [], "put": ["EXILED_REST"]}


## The effects before a "When you do, ..." while that is being read: what it counts was done by them.
static var outer: Array = []


## The tally key of the last effects that did `verb` ("" = whatever took things from someone), given to them now; "" when nothing before this did.
static func tally_key(r: OracleIr, verb: String) -> String:
	var key := _key_in(r._effects, verb, "t" if outer.is_empty() else "u")
	if key == "" and not outer.is_empty():
		key = _key_in(outer, verb, "t")
	return key if key != "" or not _cost_does(r, verb) else "cost"


## Whether the ability's or spell's own cost is what did it: "{1}, Sacrifice another creature: ... If a Saproling was sacrificed this way, ..."
static func _cost_does(r: OracleIr, verb: String) -> bool:
	if verb == "":
		return false
	if r._is_spell:
		return OracleIr.cost_kind in ({"sacrificed": ["sacrifice"], "discarded": ["discard"], "exiled": ["exile", "exile_gy", "exile_hand"], "returned": ["return"], "tapped": ["tap"]}.get(verb, []) as Array)
	if not verb in ["sacrificed", "discarded", "exiled", "returned", "tapped"]:
		return false
	var cost := _m("^([^\":.]+): ", OracleIr._full_line)
	return cost != null and _m("(?:^|, )%s (?!~)" % {"sacrificed": "sacrifice", "discarded": "discard", "exiled": "exile", "returned": "return", "tapped": "tap"}.get(verb, "\\1"), cost.get_string(1)) != null


## "that many" inside a "When you do, ...": what was just done
static func outer_count(r: OracleIr) -> Variant:
	if outer.is_empty():
		return null
	var key := tally_key(r, "")
	return {"expr": "TALLY", "key": key} if key != "" else null


## "You may sacrifice any number of creatures": choosing none is the no, so it isn't asked first.
static func tidy(effects: Array, from: int) -> void:
	for i in range(effects.size() - 2, from - 1, -1):
		var ask: Dictionary = effects[i]
		var then: Dictionary = effects[i + 1]
		if str(ask["kind"]) != "MAY" or str(then["kind"]) != "DO_SOME":
			continue
		var link := str((ask["params"] as Dictionary).get("link", ""))
		var tied := effects.filter(func(fx: Dictionary) -> bool: return JSON.stringify(fx).contains("\"%s\"" % link))
		if tied.size() == 2 and str((then["params"] as Dictionary).get("if_link", "")) == link:
			(then["params"] as Dictionary).erase("if_link")
			effects.remove_at(i)


static func _key_in(effects: Array, verb: String, letter: String) -> String:
	var key := ""
	for i in range(effects.size() - 1, -1, -1):
		var fx: Dictionary = effects[i]
		var p: Dictionary = fx["params"]
		var kind := str(fx["kind"])
		var fits: bool = kind in DONE_BY.get(verb, ["DISCARD", "DISCARD_CHOSEN", "SACRIFICE"]) or (verb == "" and p.has("tally"))
		if kind == "AS_PLAYERS":
			## ("each player may sacrifice any number of creatures")
			var inner := _key_in(p.get("do", []), verb, letter + "s%d_" % (i + 1))
			if inner == "":
				if key != "":
					break
				continue
			return inner
		if kind == "DO_SOME":
			var act := str(p.get("act", ""))
			fits = verb == "" or str({"SACRIFICE": "sacrificed", "DISCARD": "discarded", "TAP": "tapped", "UNTAP": "untapped", "REVEAL": "revealed", "EXILE": "exiled", "HAND": "returned",
				"PLAY": "put", "BOTTOM": "put"}.get(act, "")) == verb
		elif kind == "MOVE_ZONE":
			fits = fits and (str(p.get("to", "")) == "EXILE") == (verb == "exiled")
		elif kind == "SACRIFICE" and p.has("to"):
			## ("return a land you control to its owner's hand")
			fits = verb == "" or verb == ("returned" if str(p["to"]) == "HAND" else "exiled")
		if not fits:
			if key != "":
				break
			continue
		if key == "":
			key = str(p.get("tally", "%s%d" % [letter, i + 1]))
		if p.has("tally") and str(p["tally"]) != key:
			break
		p["tally"] = key
	return key


## "creature sacrificed this way", "the number of nonland cards discarded this way", "the total power of creatures sacrificed this way", "their total
## power" -> {"expr": "TALLY", ...}; null when no effect before this did that.
static func this_way(r: OracleIr, phrase: String) -> Variant:
	var p := phrase.strip_edges().to_lower()
	## ("for each creature that died this way": destroyed, and not exiled instead)
	if p.ends_with(" that died this way"):
		var dead: Variant = this_way(r, p.trim_suffix(" that died this way") + " destroyed this way")
		if dead is Dictionary and str((dead as Dictionary)["expr"]) == "TALLY":
			(dead as Dictionary)["died"] = true
		return dead
	if p.contains("dealt damage this way") or p.contains("excess damage"):
		return OracleIr.HurtWords.amount(r, p)
	if OracleIr.PileWords.on:
		var shown: Variant = OracleIr.PileWords.amount(r, p)
		if shown != null:
			return shown
	var out := {"expr": "TALLY"}
	var m := _m("^their (?:total|combined) (power|toughness|mana value)$", p)
	if m != null:
		var last := tally_key(r, "")
		if last == "":
			return null
		out.merge({"key": last, "stat": m.get_string(1)})
		return out
	m = _m("^the (power|toughness|mana value) of the (?:creature|card|permanent) (sacrificed|discarded|destroyed|exiled|returned|tapped|revealed) this way$", p)
	if m != null:
		var one := tally_key(r, m.get_string(2))
		if one == "":
			return null
		out.merge({"key": one, "stat": m.get_string(1)})
		return out
	m = _m("^(?:the )?(?:(number) of |(total|greatest|combined) (power|toughness|mana value) (?:of|among) (?:the )?|(card types?) among (?:the )?)?(.+?) (?:(?:that (?:was|were) |you )?"
		+ "(sacrificed|discarded|destroyed|exiled|returned|milled|tapped|untapped|revealed)(?: to [a-z' ]*hands?)?|(?:that (?:was|were) )?(put) (?:into|onto|on) [a-z' ]+?) this way$", p)
	if m == null:
		return null
	var verb := m.get_string(6) + m.get_string(7)
	var noun := m.get_string(5)
	if noun.begins_with("the ") or _m("\\b(?:that|those|each|your|their|other)\\b", noun) != null:
		return null
	var q := {}
	if not noun in ["card", "cards", "permanent", "permanents", "one"]:
		var bare := _m("^(.+?) cards?$", noun)
		var got: Variant = r._card_filter(bare.get_string(1)) if bare != null else r._event_subject(singular(noun), false)
		## ("a card with the chosen name")
		if _m("^cards? with the chosen name$", noun) != null:
			got = {"named_now": true} if r._named_now() else {}
		if not (got is Dictionary) or (got as Dictionary).is_empty():
			return null
		q = got
	var key := tally_key(r, verb)
	if key == "":
		return null
	out["key"] = key
	if m.get_string(3) != "":
		out["stat"] = m.get_string(3)
		if m.get_string(2) == "greatest":
			out["max"] = true
	elif m.get_string(4) != "":
		out["stat"] = "types"
	if not q.is_empty():
		out["query"] = q
	## ("cards you discarded this way": not what the others did)
	if _m("\\byou (?:sacrificed|discarded|exiled|returned|tapped|untapped|revealed|milled)\\b", p) != null:
		out["mine"] = true
	return out


## "When you discard a nonland card this way, <effect>" (CR 603.12): "when you do", only if such a card was among them.
static func _when_done(r: OracleIr, s: String) -> bool:
	var m := _m("^when (you|an?|one or more) (.+? this way), (.+)$", s)
	if m == null or r._effects.is_empty():
		return false
	var said := "%s %s" % [m.get_string(1), m.get_string(2)]
	if m.get_string(1).to_lower() == "you":
		var verb := _m("^(sacrifice|discard|tap|untap|reveal|exile|return|mill)\\b(.*)$", m.get_string(2))
		if verb == null:
			return false
		said = "you " + str({"sacrifice": "sacrificed", "discard": "discarded", "tap": "tapped", "untap": "untapped", "reveal": "revealed", "exile": "exiled", "return": "returned",
			"mill": "milled"}[verb.get_string(1).to_lower()]) + verb.get_string(2)
	var cond := done_cond(r, said)
	if cond.is_empty():
		return false
	var body := RegEx.create_from_string("(?i)\\bthat (?:card|creature|permanent|artifact|land)'s (power|toughness|mana value)\\b").sub(m.get_string(3), "their total $1", true)
	var refl: Dictionary = r._reflexive(body)
	if refl.is_empty():
		return false
	(refl["params"] as Dictionary)["if_cond"] = cond
	r._effects.append(refl)
	return true


## "a creature was sacrificed this way", "you discarded a nonland card this way", "no cards were exiled this way" as a condition; {} when it isn't.
static func done_cond(r: OracleIr, text: String) -> Dictionary:
	var out := _done_cond(r, text)
	## ("if another Desert was returned this way": not ~ itself)
	if _m("^(?:(?:you|that player|they|the player|that opponent) \\w+ )?another (?!card)", text) != null:
		for d in [out, out.get("not", {})]:
			if (d as Dictionary).get("done") is Dictionary:
				(((d as Dictionary)["done"] as Dictionary).get_or_add("query", {}) as Dictionary)["other"] = true
	return out


static func _done_cond(r: OracleIr, text: String) -> Dictionary:
	## ("two cards that share a color were milled this way": the most of them that have a color in common)
	var alike := _m("^two (.*?)cards that share a (color|card type) (?:was|were|are) (milled|discarded|exiled|revealed) this way$", text)
	if alike != null:
		var those: Variant = this_way(r, "%scards %s this way" % [alike.get_string(1), alike.get_string(3)])
		if not (those is Dictionary) or str((those as Dictionary)["expr"]) != "TALLY":
			return {}
		(those as Dictionary)["stat"] = "same " + alike.get_string(2).to_lower()
		return {"done": those, "min": 2}
	## ("that creature dies this way", "a white creature died this way", "that artifact is put into a graveyard this way": destroyed, and not exiled instead)
	var dead := _m("^(an?|one or more|two or more|no|that) (.+?) (?:dies|died|die|(?:is|are|was|were) put into (?:a|your|their|its owner's) graveyards?) this way$", text)
	if dead != null and tally_key(r, "destroyed") != "":
		var died := _done(r, "a" if dead.get_string(1).to_lower() == "that" else dead.get_string(1), dead.get_string(2), "destroyed", false)
		for d in [died, died.get("not", {})]:
			if (d as Dictionary).get("done") is Dictionary:
				((d as Dictionary)["done"] as Dictionary)["died"] = true
		return died
	text = _in_past(text)
	var m := _m("^(an?|one or more|at least one|two or more|three or more|no|the) (.+?) (?:was|were|is|are) (sacrificed|discarded|destroyed|exiled|returned|milled|tapped|revealed)(?: this way)$", text)
	if m == null:
		m = _m("^(?:you )()(an?|one or more|at least one|two or more|no) (.+?) this way$", RegEx.create_from_string("(?i)^you (sacrificed|discarded|exiled|tapped|revealed) (an?|one or more|at least one|two or more|no) (.+?) this way$").sub(text, "you $2 $3 $1 this way"))
		if m == null:
			return {}
		var parts := _m("^(.+?) (sacrificed|discarded|exiled|tapped|revealed)$", m.get_string(3))
		if parts == null:
			return {}
		return _done(r, m.get_string(2), parts.get_string(1), parts.get_string(2), true)
	return _done(r, m.get_string(1), m.get_string(2), m.get_string(3), false)


## "you sacrifice an Island this way" -> "you sacrificed an Island this way"; "that player discards an artifact card this way" -> "an artifact card was
## discarded this way"; "you return a nonland card to your hand this way" -> "a nonland card was returned this way"; "another Desert was ..." -> "a Desert".
static func _in_past(text: String) -> String:
	var m := _m("^(you|that player|they|the player|that opponent) (sacrifice|discard|exile|return|tap|reveal|mill)(?:s|d|ed)? (an?|another|one or more|at least one|two or more|no) (.+?)(?: to (?:your|their|its owner's) hand)? this way$", text)
	if m == null:
		return RegEx.create_from_string("(?i)^another\\b").sub(text, "a")
	var verb := m.get_string(2).to_lower()
	var how := "a" if m.get_string(3).to_lower() == "another" else m.get_string(3)
	if m.get_string(1).to_lower() == "you" and verb in ["sacrifice", "discard", "exile", "tap", "reveal"]:
		return "you %s %s %s this way" % [verb + ("d" if verb.ends_with("e") else ("ped" if verb == "tap" else "ed")), how, m.get_string(4)]
	return "%s %s was %s this way" % [how, m.get_string(4), {"sacrifice": "sacrificed", "discard": "discarded", "exile": "exiled", "return": "returned", "tap": "tapped", "reveal": "revealed", "mill": "milled"}[verb]]


static func _done(r: OracleIr, how: String, noun: String, verb: String, mine: bool) -> Dictionary:
	var much: Variant = this_way(r, "%s %s this way" % [noun, verb])
	if not (much is Dictionary):
		return {}
	if mine:
		(much as Dictionary)["mine"] = true
	if how.to_lower() == "no":
		return {"not": {"done": much, "min": 1}}
	return {"done": much, "min": {"two or more": 2, "three or more": 3}.get(how.to_lower(), 1)}


## "counter removed this way" -> "counters removed this way".
static func plural_head(phrase: String) -> String:
	return RegEx.create_from_string("^((?:[a-z0-9+/{}-]+ )*?)(card|counter|creature|permanent|land|artifact|token)\\b").sub(phrase, "$1$2s")


## "nontoken artifacts and/or creatures you control" -> "nontoken artifact or creature you control".
static func singular(phrase: String) -> String:
	var out: Array = []
	for raw in phrase.replace(" and/or ", " or ").split(" ", false):
		var w := str(raw)
		var bare := w.trim_suffix(",")
		if bare.to_lower() in ["creatures", "artifacts", "enchantments", "lands", "planeswalkers", "permanents", "tokens", "cards", "spells"]:
			bare = bare.trim_suffix("s")
		elif bare.ends_with("s") and SubtypeDb.canonical(bare) != "":
			bare = SubtypeDb.canonical(bare)
		out.append(bare + ("," if w.ends_with(",") else ""))
	return " ".join(PackedStringArray(out))


## "that player" in a later sentence: the one an earlier sentence targeted, else the one the trigger is about.
static func _that_who(r: OracleIr) -> String:
	for i in range(r._targets.size() - 1, -1, -1):
		if str((r._targets[i] as Dictionary)["kind"]) == "PLAYER":
			return "TARGET_%d" % i
	return r._that_player_who()
