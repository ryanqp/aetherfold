extends RefCounted
## Reads the last odd sentences and lines, each a rule of its own on one card or a few: a choice of two things for the same target, amounts said
## the other way round, what a permanent changes about timing ("any time you could cast an instant", "only any time they could cast a sorcery"),
## what happens as it's turned face up. Tried after SpareWords. No class_name: preload it (ExtraWords).

const KITE := preload("res://engine/cards/kite_words.gd")
const HUES := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}
const LANDWALKS := ["Plainswalk", "Islandwalk", "Swampwalk", "Mountainwalk", "Forestwalk", "Landwalk", "Nonbasic landwalk", "Desertwalk", "Legendary landwalk", "Snow landwalk",
	"Snow-covered landwalk", "Artifact landwalk", "Snow plainswalk", "Snow islandwalk", "Snow swampwalk", "Snow mountainwalk", "Snow forestwalk"]


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _add(r: OracleIr, kind: String, params: Dictionary) -> bool:
	r._effects.append({"kind": kind, "params": params})
	return true


## One sentence of a spell or ability.
static func sentence(r: OracleIr, s: String) -> bool:
	return OracleIr.AttackWords.sentence(r, s) or _choices(r, s) or _amounts(r, s) or _groups(r, s) or _single(r, s) or _text_change(r, s) or _by_chance(r, s) or _foretell(r, s) or _said_so(r, s) \
		or OracleIr.LateWords.sentence(r, s) or OracleIr.TailWords.sentence(r, s) or OracleIr.FairWords.sentence(r, s) or OracleIr.FarWords.sentence(r, s) \
		or OracleIr.EdgeWords.sentence(r, s) or OracleIr.RimWords.sentence(r, s) or OracleIr.HemWords.sentence(r, s)


## The same rules put in words the reader knows, over a card's whole text (OracleIr.normalize): [what must be in it, pattern, what it says].
const TEXT_SAME := [
	["Choose a creature type. ", "(?i)(choose a creature type\\. [^.\\n]*?)\\bof that type\\b", "$1of the chosen type"],
	["sacrifice a creature. ", "(?i)(?<!may )(?<!unless you )\\b(sacrifice a creature)\\. ([^.]+?) equal to that creature's (power|toughness|mana value)", "$1. $2 equal to the sacrificed creature's $3"],
	["they control with the greatest", "(?i)(a creature or planeswalker) they control (with the greatest)", "$1 $2"],
	[" and the rest on the bottom of your library in a random order", "(?i)(put up to (?:two|three) of them into your hand) and the rest on the bottom of your library in a random order\\.",
		"$1. Put the rest on the bottom of your library in a random order."],
	["Pay any amount of life, then look at that many", "(?i)pay any amount of life, then (look at that many cards from the top of your library)\\.", "You may pay any amount of life. If you do, $1."],
	["Choose up to one creature. Destroy the rest", "Choose up to one creature\\. Destroy the rest\\.", "Choose up to one creature, then destroy the rest."],
	["those creatures instead if", "(?m)\\n(?:[A-Z][a-z' ]+ — )?((?:Destroy|Exile) those creatures instead if [^\\n]+)", " $1"],
	["exile it face down. It becomes foretold", "(?i)exile it face down\\. it becomes foretold\\.", "foretell ~ from the battlefield."],
	["exile a card from your hand face down. It becomes foretold", "(?i)exile a card from your hand face down\\. it becomes foretold\\. its foretell cost is its mana cost reduced by \\{(\\d)\\}\\.",
		"foretell a card from your hand for {$1} less."],
	[" from your graveyard at random", "(?i)\\bexile (an? [a-z ]*?card) from your graveyard at random", "exile $1 at random from your graveyard"],
	["equal to the mana value of the discarded card", "(?i)(deals damage) (to any target) equal to the mana value of the discarded card", "$1 equal to the discarded card's mana value $2"],
	["Those players each discard", "(?i)(~ deals \\d+ damage to each opponent)\\. those players each discard", "$1. Each opponent discards"],
	["has hexproof as long as they haven't", "(?i)as long as they haven't dealt", "as long as it hasn't dealt"],
	["if it devoured a creature", "(?m)^(~ has [a-z ]+?) if it devoured a creature\\.$", "$1 as long as it devoured a creature."],
	["card at random from target opponent's graveyard. Put that card", "(?i)choose (an? [a-z ]*?card at random from target opponent's graveyard)\\. put that card (onto the battlefield under your control)",
		"Put $1 $2"],
	["and only once.", "(?i)(activate only if [^.]+?) and only once\\.", "$1. Activate only once."],
	["They may discard up to", "(?i)choose target player\\. they (may discard up to [^.]+?)\\. then they draw a card for each card discarded this way", "Target player $1, then draws a card for each card discarded this way"],
	["When you cast your next instant or sorcery spell this turn", "(?i)when you cast your next instant or sorcery spell this turn", "When you next cast an instant or sorcery spell this turn"],
	["If a permanent dealt damage by ~ would die this turn", "(?i)\\nif a permanent dealt damage by ~ would die this turn, exile it instead", " If a permanent dealt damage this way would die this turn, exile it instead"],
	["X can't be 0.\n•", "(?s)(\\{X\\}[^\\n]*?: Choose one)( —\\n.*)$", "$1. X can't be 0$2"],
]


## A card named after two takes plural verbs: "When Mikey & Mona enter", "Whenever Krang & Shredder enter or attack" -> "~ enters or attacks".
static var _plural: RegEx = null


static func said_plainly(text: String) -> String:
	if text.contains("~ enter") or text.contains("~ attack") or text.contains("~ deal") or text.contains("~ die"):
		if _plural == null:
			_plural = RegEx.create_from_string("(?i)\\b(when(?:ever)? ~ (?:enter|attack|block|die|deal))(?: (or) (attack|block|die))?(?= |,)")
		var two := _plural.search(text)
		if two != null:
			text = _plural.sub(text, "$1s" + (" $2 $3s" if two.get_string(2) != "" else ""), true).replace("if you cast them and", "if you cast it and").replace("exiled with them", "exiled with it")
	for row in KITE.rewordings() + TEXT_SAME + OracleIr.HemWords.NookWords.BrimWords.TEXT_SAME + OracleIr.HemWords.NookWords.BrimWords.CrestWords.TEXT_SAME + OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords.TEXT_SAME + OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords.MireWords.TEXT_SAME + OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords.MireWords.LarkWords.TEXT_SAME + OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords.MireWords.LarkWords.WrenWords.TEXT_SAME + OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords.MireWords.LarkWords.WrenWords.FinchWords.TEXT_SAME + OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords.MireWords.LarkWords.WrenWords.FinchWords.RobinWords.TEXT_SAME + OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords.MireWords.LarkWords.WrenWords.FinchWords.RobinWords.SwiftWords.TEXT_SAME + OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords.MireWords.LarkWords.WrenWords.FinchWords.RobinWords.SwiftWords.TernWords.TEXT_SAME + OracleIr.TailWords.TEXT_SAME + OracleIr.FairWords.TEXT_SAME + OracleIr.FarWords.TEXT_SAME + OracleIr.EdgeWords.TEXT_SAME + OracleIr.RimWords.TEXT_SAME + OracleIr.HemWords.TEXT_SAME:
		if not text.contains(str(row[0])) and not text.containsn(str(row[0])):
			continue
		text = RegEx.create_from_string(str(row[1])).sub(text, str(row[2]), true)
		if str(row[2]).contains("X can't be 0$2"):
			text = text.replace(" X can't be 0.\n", "\n").trim_suffix(" X can't be 0.")
	return text


## "Change the text of target spell or permanent by replacing all instances of one color word with another." (CR 612)
static func _text_change(r: OracleIr, s: String) -> bool:
	var no := _m("^the new creature type can't be ([a-z]+)$", s)
	if no != null:
		if r._effects.is_empty() or str((r._effects[-1] as Dictionary)["kind"]) != "CHANGE_TEXT" or SubtypeDb.canonical(no.get_string(1)) == "":
			return false
		((r._effects[-1] as Dictionary)["params"] as Dictionary)["but"] = SubtypeDb.canonical(no.get_string(1))
		return true
	var m := _m("^change the text of (target .+?|that creature|that permanent) by replacing all instances of one (color word|basic land type|creature type) with (another|[a-z]+)"
		+ "( or one basic land type with another)?( until end of turn)?$", s)
	if m == null:
		return false
	var p := {"kinds": [{"color word": "color", "basic land type": "land", "creature type": "creature"}[m.get_string(2).to_lower()]]}
	if m.get_string(3).to_lower() != "another":
		p["to"] = SubtypeDb.canonical(m.get_string(3))
		if str(p["to"]) == "":
			return false
	if m.get_string(4) != "":
		(p["kinds"] as Array).append("land")
	if m.get_string(5) != "":
		p["duration"] = "END_OF_TURN"
	var what := m.get_string(1).to_lower()
	if what == "target spell or permanent":
		p["target"] = r._add_target("SPELL_OR_PERMANENT", {})
	elif what.begins_with("target "):
		p["target"] = r._target(what)
	else:
		p["target"] = r._last_slot(range(r._targets.size()), ["PERMANENT"])
	return int(p["target"]) >= 0 and _add(r, "CHANGE_TEXT", p)


## Things picked by chance.
static func _by_chance(r: OracleIr, s: String) -> bool:
	## "Choose three target nonenchantment permanents. Destroy one of them at random."
	var three := _m("^choose ((?:two|three|four) target .+)$", s)
	if three != null and r._effects.is_empty() and _m("\\b(?:one|two) of them (?:chosen )?at random\\b", r._ability_text) != null:
		var aim := OracleIr.new()
		if not aim._clause("destroy " + three.get_string(1)) or aim._effects.any(func(f: Dictionary) -> bool: return str(f["kind"]) != "DESTROY") or aim._targets.size() < 2:
			return false
		r._targets.append_array(aim._targets)
		return true
	var m := _m("^(?:then )?destroy one of them (?:chosen )?at random$", s)
	if m != null and r._targets.size() > 1 and r._effects.is_empty():
		return _add(r, "ONE_AT_RANDOM", {"slots": range(r._targets.size()), "n": 1, "act": "DESTROY"})
	m = _m("^return two of them at random to the battlefield and put the other on the bottom of your library$", s)
	if m != null and r._targets.size() == 3 and r._effects.is_empty():
		return _add(r, "ONE_AT_RANDOM", {"slots": [0, 1, 2], "n": 2, "act": "RETURN", "rest": "LIBRARY_BOTTOM"})
	m = _m("^(?:then )?reorder your graveyard (as you choose|at random)$", s)
	if m != null:
		return _add(r, "REORDER_GRAVEYARD", {"random": true} if m.get_string(1).to_lower() == "at random" else {})
	if _m("^discard any number of cards at random$", s) != null:
		return _add(r, "DISCARD_SOME_RANDOM", {})
	## "Choose a kind of counter at random that ~ doesn't have on it from among flying, first strike, ... and +1/+1."
	m = _m("^choose a kind of counter at random that ~ doesn't have on it from among ([a-z ,+/\\d]+)$", s)
	if m != null:
		return _add(r, "RANDOM_COUNTER_KIND", {"kinds": Array(m.get_string(1).to_lower().replace(", and ", ", ").split(", "))})
	if _m("^put a counter of that kind on ~$", s) != null:
		return not r._effects.is_empty() and str((r._effects[-1] as Dictionary)["kind"]) == "RANDOM_COUNTER_KIND"
	## "Put a creature card at random from target opponent's graveyard onto the battlefield under your control."
	m = _m("^put an? ([a-z ]*?)card at random from (target (?:opponent|player))'s graveyard onto the battlefield under your control$", s)
	if m != null:
		var f: Variant = r._card_filter(m.get_string(1).strip_edges())
		var seat := r._target(m.get_string(2))
		return f is Dictionary and OracleIr.words_known(f) and seat >= 0 and _add(r, "TAKE_CARDS", {"pool": "TARGET_%d" % seat, "filter": f, "n": 1, "random": true, "to": "BATTLEFIELD"})
	m = _m("^choose a creature at random$", s)
	if m != null:
		var slot := r._add_target("PERMANENT", {"type": "creature"})
		if slot < 0:
			return false
		(r._targets[slot] as Dictionary).merge({"chosen": true, "optional": true})
		return _add(r, "PICK_OBJECT", {"slot": slot, "query": {"type": "creature"}, "random": true})
	return false


static func _foretell(r: OracleIr, s: String) -> bool:
	if _m("^foretell ~ from the battlefield$", s) != null:
		return _add(r, "MAKE_FORETOLD", {"self": true})
	var m := _m("^(?:then )?foretell a card from your hand for \\{(\\d)\\} less$", s)
	return m != null and _add(r, "MAKE_FORETOLD", {"hand": true, "less": int(m.get_string(1))})


## Odds and ends.
static func _said_so(r: OracleIr, s: String) -> bool:
	var m := _m("^an opponent ((?:draws|creates|gains|loses|discards) .+)$", s)
	if m != null:
		return r._clause("choose an opponent") and r._clause("that player " + m.get_string(1))
	if _m("^redistribute any number of players' life totals$", s) != null:
		return _add(r, "REDISTRIBUTE_LIFE", {})
	if _m("^turn target face-down attacking creature you control face up$", s) != null:
		var down := r._add_target("PERMANENT", {"type": "creature", "face_down": true, "attacking": true, "controller": "SOURCE_CONTROLLER"})
		return down >= 0 and _add(r, "TURN_UP", {"target": down})
	if _m("^~'s base power becomes equal to target creature's power$", s) != null:
		var of := r._add_target("PERMANENT", {"type": "creature"})
		return of >= 0 and _add(r, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": [], "base_pt": [{"expr": "TARGET_POWER", "target": of}, null], "duration": "PERMANENT"})
	## "When you cast ~, counter it unless you sacrifice a land."
	m = _m("^counter it unless you (sacrifice an? [a-z ]+)$", s)
	if m != null and r._own_cast:
		var inner := OracleIr.new()
		if not inner._clause(m.get_string(1)) or not inner._targets.is_empty() or OracleIr.has_note(inner._effects):
			return false
		return _add(r, "AS_PLAYERS", {"who": "CONTROLLER", "may": true, "do": inner._effects, "else": [{"kind": "COUNTER_SPELL", "params": {"trigger_spell": true}}],
			"prompt": m.get_string(1).left(1).to_upper() + m.get_string(1).substr(1) + "? If you don't, ~ is countered."})
	m = _m("^remove ~ from combat and (create .+)$", s)
	if m != null:
		return r._clause("remove ~ from combat") and r._clause(m.get_string(1))
	## "Destroy target creature. If another creature died this turn, draw a card."
	m = _m("^if another creature died this turn, (.+)$", s)
	if m != null and r._targets.size() == 1 and r._effects.size() == 1:
		var e0 := r._effects.size()
		if not r._clause(m.get_string(1)):
			return false
		for i in range(e0, r._effects.size()):
			((r._effects[i] as Dictionary)["params"] as Dictionary)["if_cond"] = {"amount": {"expr": "TURN", "of": "DIED", "who": "ANY", "among": {"type": "creature"}, "not_targets": true}, "n_min": 1}
		return true
	return false


## "You may cast ~ as though it had flash if X is 3 or less." -> {"x_max": 3} (KeywordRules, cast mode "flash_if"); {} for anything else.
static func fast_if(s: String) -> Dictionary:
	var m := _m("^you may cast ~ as though it had flash if (?:x is (\\d+) or less|(it's cast using teamwork)|it targets (a commander|a permanent you control)|you behold an? ([a-z]+) as an additional cost to cast it)$", s)
	if m == null:
		return {}
	if m.get_string(4) != "":
		var kin := SubtypeDb.canonical(m.get_string(4))
		return {"behold": kin} if kin != "" else {}
	if m.get_string(1) != "":
		return {"x_max": int(m.get_string(1))}
	if m.get_string(3).to_lower() == "a permanent you control":
		return {"targets": {"permanent": true, "controller": "SOURCE_CONTROLLER"}}
	return {"teamwork": true} if m.get_string(2) != "" else {"targets": {"commander": true}}


## How many there are of something nothing else counts; null when it isn't understood.
static func count(r: OracleIr, phrase: String) -> Variant:
	var p := phrase.strip_edges().to_lower()
	if p in ["player who has lost the game", "players who have lost the game"]:
		return {"expr": "PLAYERS_OUT"}
	if p in ["players in the game", "player in the game"]:
		return {"expr": "PLAYERS_LEFT"}
	if p in ["creature that convoked it", "creatures that convoked it", "creature that convoked ~", "creatures that convoked ~"]:
		return {"expr": "CONVOKED"}
	if _m("^creatures? that left the battlefield under your control this turn$", p) != null:
		return {"expr": "TURN", "of": "LEFT", "who": "YOU", "among": {"type": "creature"}}
	var m := _m("^(foretold )?(.*?) ?cards? you own in exile(?: (that has an adventure|that have an adventure)| with an? ([a-z]+) counter on (?:it|them)| with ([a-z]+) counters on (?:it|them))?$", p)
	if m == null:
		return null
	var q: Variant = r._card_filter(m.get_string(2))
	if not (q is Dictionary) or not OracleIr.words_known(q):
		return null
	var out: Dictionary = (q as Dictionary).duplicate(true)
	out["zone"] = "EXILE"
	if m.get_string(1) != "":
		out["foretold"] = true
	if m.get_string(3) != "":
		out["adventure"] = true
	if m.get_string(4) + m.get_string(5) != "":
		out["has_counter"] = m.get_string(4) + m.get_string(5)
	return {"query": out}


## A condition nothing else reads; {} when it isn't understood.
static func condition(r: OracleIr, text: String) -> Dictionary:
	var t := text.strip_edges().trim_suffix(".").to_lower()
	if t in ["~ hasn't dealt combat damage yet", "it hasn't dealt combat damage yet"]:
		return {"not": {"self_mark": "dealt combat damage"}}
	## (a Case's "To solve — There are five colors among permanents you control.": the first part alone)
	if t.ends_with(" and ~ isn't solved"):
		var first := r._condition(t.trim_suffix(" and ~ isn't solved"))
		return {} if first.is_empty() or not OracleIr.words_known(first) else {"all": [first, {"solved": false}]}
	if t in ["a player attacked you during their last turn", "an opponent attacked you during their last turn"]:
		return {"foe_attacked_last_turn": true}
	if _m("^the (?:\\{[^}]+\\})+ cost was paid$", t) != null:
		return {"any": [{"paid_mode": "alt_cost"}, {"paid_mode": "own_cast"}]}
	var m := _m("^you own an? (.*?card in exile.*)$", t)
	if m != null:
		var n: Variant = count(r, m.get_string(1).replace("card in exile", "cards you own in exile"))
		if n is Dictionary:
			return {"amount": n, "n_min": 1}
	var late := OracleIr.LateWords.condition(r, t)
	if late.is_empty():
		late = OracleIr.TailWords.condition(r, t)
	if late.is_empty():
		late = OracleIr.FairWords.condition(r, t.to_lower())
	if late.is_empty():
		late = OracleIr.FarWords.condition(r, t.to_lower())
	if late.is_empty():
		late = OracleIr.EdgeWords.condition(r, t.to_lower())
	if late.is_empty():
		late = OracleIr.RimWords.condition(r, t.to_lower())
	return late if not late.is_empty() else OracleIr.HemWords.condition(r, t.to_lower())


## "~ gains your choice of flying, deathtouch, or lifelink until end of turn.", "Put your choice of a +1/+1, first strike, or trample counter on that
## creature.", "Create your choice of a Clue token, a Food token, or a Treasure token.": the sentence once for each thing on the list, one of which you
## choose as it resolves (the target, if it has one, is the same for them all)
static func _your_choice(r: OracleIr, s: String) -> bool:
	var m := _m("^(.*?)your choice of (.+?,? or (?:an? |two |three )?[^ ]+(?: strike| strike counter| counters?| tokens?)?)((?: on | until ).+)?$", s)
	if m == null or m.get_string(1).to_lower().contains(" enter"):
		return false
	var items: Array = Array(m.get_string(2).replace(", or ", ", ").replace(" or ", ", ").split(", ", false)).map(func(w: String) -> String: return w.strip_edges())
	if items.size() < 2:
		return false
	## "a reach, menace, trample, or haste counter"
	var noun := _m(" (counter|token)s?$", str(items[-1]))
	if noun != null:
		items = items.map(func(w: String) -> String:
			var one := w if _m(" (?:counter|token)s?$", w) != null else w + " " + noun.get_string(1)
			return one if _m("^(?:an?|two|three) ", one) != null else "a " + one)
	var modes: Array = []
	var slots: Variant = null
	for item in items:
		var one := OracleIr.new()
		r._context_to(one)
		one._targets = r._targets.duplicate(true)
		if not one._clause(m.get_string(1) + str(item) + m.get_string(3)) or one._effects.is_empty() or OracleIr.has_note(one._effects):
			return false
		if slots != null and str(slots) != str(one._targets):
			return false
		slots = one._targets
		modes.append({"effects": one._effects, "text": str(item).left(1).to_upper() + str(item).substr(1)})
	r._targets = slots
	return _add(r, "MODAL", {"choose": 1, "modes": modes})


## "Target land becomes a Plains or an Island until end of turn.", "Target creature loses first strike or swampwalk until end of turn.": you
## choose which as it resolves, for the one target
static func _choices(r: OracleIr, s: String) -> bool:
	if not s.contains(" or "):
		return false
	if _your_choice(r, s):
		return true
	if not r._targets.is_empty():
		return false
	var m: RegExMatch = null
	for pattern in ["^(target [a-z ]+? (?:loses|becomes) )(an? [a-z]+|[a-z ]+?) or (an? [a-z]+|[a-z ]+?)( until end of turn)$",
			"^(target [a-z' ]+? gets )([+-]\\d+/[+-]\\d+) or ([+-]\\d+/[+-]\\d+)( until end of turn)$",
			"^(put )(an? [^ ]+ counter) or (an? [^ ]+ counter)( on target .+)$",
			"^until end of turn, (target [a-z' ]+? has )(base power \\d+) or (base toughness \\d+)$"]:
		m = _m(pattern, s)
		if m != null:
			break
	if m == null:
		return false
	var parts: Array = Array(m.strings).slice(1).filter(func(w: String) -> bool: return w != "")
	var before := str(parts.pop_front())
	var after := " until end of turn" if s.to_lower().begins_with("until end of turn, ") else str(parts.pop_back())
	var modes: Array = []
	var slots: Array = []
	for part in parts:
		var one := OracleIr.new()
		if not one._clause(before + str(part) + after) or one._targets.size() != 1 or OracleIr.has_note(one._effects):
			return false
		if not slots.is_empty() and str(slots[0]) != str(one._targets[0]):
			return false
		slots = one._targets
		modes.append({"effects": one._effects, "text": (before + str(part)).left(1).to_upper() + (before + str(part)).substr(1) + "."})
	r._targets.append_array(slots)
	return _add(r, "MODAL", {"choose": 1, "modes": modes})


## Amounts said the other way round.
static func _amounts(r: OracleIr, s: String) -> bool:
	## "Target player mills a card for each Locus you control."
	var m := _m("^(.*\\bmills?) (a card|two cards|three cards) for each (.+)$", s)
	if m != null:
		var n: Variant = r._count_expr(m.get_string(3).to_lower())
		var e0 := r._effects.size()
		if not (n is Dictionary) or not OracleIr.words_known(n) or not r._clause(m.get_string(1) + " a card") or r._effects.size() != e0 + 1:
			return false
		var each := {"a card": 1, "two cards": 2, "three cards": 3}[m.get_string(2).to_lower()] as int
		((r._effects[e0] as Dictionary)["params"] as Dictionary)["n"] = n if each == 1 else (n as Dictionary).merged({"mult": each}, true)
		return true
	## "Target creature gets +2/+2 until end of turn for each of its colors."
	m = _m("^target creature gets \\+(\\d)/\\+(\\d) until end of turn for each of its colors$", s)
	if m != null:
		var slot := r._add_target("PERMANENT", {"type": "creature"})
		var by := {"expr": "TARGET_COLORS", "target": slot}
		return slot >= 0 and _add(r, "PUMP", {"target": slot, "power": by.merged({"mult": int(m.get_string(1))}), "toughness": by.merged({"mult": int(m.get_string(2))}), "keywords": [],
			"duration": "END_OF_TURN"})
	if _m("^until end of turn, double target creature's power x times$", s) != null:
		var up := r._add_target("PERMANENT", {"type": "creature"})
		return up >= 0 and _add(r, "PUMP", {"target": up, "power": {"expr": "POWER_TIMES_X", "target": up}, "toughness": 0, "keywords": [], "duration": "END_OF_TURN"})
	if _m("^target player draws 2ˣ cards$", s) != null:
		var who := r._add_target("PLAYER", {})
		return who >= 0 and _add(r, "DRAW", {"n": {"expr": "TWO_TO_X"}, "who": "TARGET_%d" % who})
	## "Exile up to twice X target cards from graveyards."
	if _m("^exile up to twice x target cards from graveyards$", s) != null:
		var t0 := r._targets.size()
		if not r._clause("exile up to x target cards from graveyards") or r._targets.size() != t0 + 1 or not ((r._targets[t0] as Dictionary).get("times") is Dictionary):
			return false
		(r._targets[t0] as Dictionary)["times"] = ((r._targets[t0] as Dictionary)["times"] as Dictionary).merged({"mult": 2}, true)
		return true
	## "Shuffle up to four target cards with mana value 3 or greater from your graveyard into your library.", "Put up to four target cards from
	## your graveyard on the bottom of your library in any order."
	m = _m("^(?:shuffle|put) (up to (?:two|three|four) target cards)( with mana value (\\d+) or (greater|less))? from your graveyard (into your library|on the bottom of your library in any order)$", s)
	if m != null and (m.get_string(2) != "" or s.to_lower().begins_with("put")):
		var from := r._targets.size()
		if not r._clause("shuffle %s from your graveyard into your library" % m.get_string(1)):
			return false
		for i in range(from, r._targets.size()):
			if m.get_string(2) != "":
				((r._targets[i] as Dictionary)["query"] as Dictionary)["mv_min" if m.get_string(4).to_lower() == "greater" else "mv_max"] = int(m.get_string(3))
		if s.to_lower().begins_with("put"):
			((r._effects[-1] as Dictionary)["params"] as Dictionary)["to"] = "LIBRARY_BOTTOM"
		return true
	m = _m("^incubate (\\d+) x times$", s)
	if m != null:
		return _add(r, "INCUBATE", {"n": int(m.get_string(1)), "times": r._x_override if r._x_override != null else {"expr": "X"}})
	return false


static func _groups(r: OracleIr, s: String) -> bool:
	## "Each creature with mana value X can't attack or block this turn."
	var m := _m("^each creature with mana value x can't (attack or block|attack|block) this turn$", s)
	if m != null:
		var x: Variant = r._x_override if r._x_override != null else {"expr": "X"}
		var rules := {"attack or block": ["Can't attack", "Can't block"], "attack": ["Can't attack"], "block": ["Can't block"]}[m.get_string(1).to_lower()] as Array
		return _add(r, "PUMP", {"each": {"type": "creature", "limits": {"mv_min": x, "mv_max": x}}, "duration": "END_OF_TURN", "keywords": rules.duplicate()})
	## "Destroy all creatures with power greater than target creature's power."
	if _m("^destroy all creatures with power greater than target creature's power$", s) != null:
		var slot := r._add_target("PERMANENT", {"type": "creature"})
		return slot >= 0 and _add(r, "DESTROY_ALL", {"query": {"type": "creature", "limits": {"power_min": {"expr": "TARGET_POWER", "target": slot, "add": 1}}}})
	if _m("^target creature loses all landwalk abilities until end of turn$", s) != null:
		var on := r._add_target("PERMANENT", {"type": "creature"})
		return on >= 0 and _add(r, "PUMP", {"target": on, "power": 0, "toughness": 0, "keywords": [], "lose_keywords": LANDWALKS.duplicate(), "duration": "END_OF_TURN"})
	## "Up to two target players each draw a card."
	m = _m("^up to two target players each (draw a card|gain \\d+ life|discard a card)$", s)
	if m != null:
		for _i in 2:
			var seat := r._add_target("PLAYER", {})
			if seat < 0:
				return false
			(r._targets[seat] as Dictionary)["optional"] = true
			var e0 := r._effects.size()
			if not r._clause("you " + m.get_string(1)) or r._effects.size() != e0 + 1 or not str((r._effects[e0] as Dictionary)["kind"]) in ["DRAW", "GAIN_LIFE", "DISCARD"]:
				return false
			((r._effects[e0] as Dictionary)["params"] as Dictionary)["who"] = "TARGET_%d" % seat
		return true
	## "Counter up to four target spells and/or abilities."
	m = _m("^counter up to (two|three|four) target spells and/or abilities$", s)
	if m != null:
		for _i in OracleIr._num(m.get_string(1)):
			var at := r._add_target("ABILITY_ON_STACK", {"activated": true, "triggered": true, "spells": true})
			if at < 0:
				return false
			(r._targets[at] as Dictionary)["optional"] = true
			_add(r, "COUNTER_SPELL", {"target": at})
		return true
	return false


static func _single(r: OracleIr, s: String) -> bool:
	## "Target land becomes a Swamp until its controller's next untap step."
	var theirs := _m("^(target .+?) until its controller's next untap step$", s)
	if theirs != null:
		var e0 := r._effects.size()
		if not r._clause(theirs.get_string(1) + " until your next turn") or r._effects.size() != e0 + 1:
			return false
		var p: Dictionary = (r._effects[e0] as Dictionary)["params"]
		if str(p.get("duration", "")) != "UNTIL_YOUR_NEXT_TURN" or not p.has("target"):
			return false
		p["duration"] = "UNTIL_THEIR_NEXT_TURN"
		return true
	if _m("^the player whose turn it is may end the turn$", s) != null:
		return _add(r, "AS_PLAYERS", {"who": "ACTIVE", "may": true, "do": [{"kind": "END_TURN", "params": {}}], "prompt": "End the turn?"})
	if _m("^each player who controls a permanent named ~ draws a card$", s) != null:
		return _add(r, "DRAW", {"n": 1, "who": "HOLDS_SAME_NAME"})
	## "Counter target spell unless its controller discards their hand."
	if _m("^counter target spell unless its controller discards their hand$", s) != null:
		var spell := r._add_target("SPELL_ON_STACK", {})
		return spell >= 0 and _add(r, "AS_PLAYERS", {"who": "CONTROLLER_OF_TARGET_%d" % spell, "may": true, "prompt": "Discard your hand? If you don't, your spell is countered.",
			"do": [{"kind": "DISCARD", "params": {"all": true, "as_seat": true}}], "else": [{"kind": "COUNTER_SPELL", "params": {"target": spell}}]})
	## "Put a +1/+1 counter on each permanent you control that's a creature or Vehicle."
	var both := _m("^(put (?:a|two|three) .+? counters? on each) permanent (you control) that's a ([a-z]+) or ([a-z]+)$", s)
	if both != null:
		return r._clause("%s %s and %s %s" % [both.get_string(1), both.get_string(3), both.get_string(4), both.get_string(2)])
	var three := _m("^(~ deals \\d+ damage to each creature), planeswalker, and battle$", s)
	if three != null:
		return r._clause(three.get_string(1) + " and each planeswalker and each battle")
	## "You may collect evidence 4." with nothing said to follow (something else cares that you did)
	var m := _m("^you may (collect evidence \\d+)$", s)
	if m != null:
		r._pay_links += 1
		return _add(r, "PAY_OPTIONAL", {"cost": "", "link": "paid_%d" % r._pay_links, "costs": OracleIr.AbilityCosts.read(m.get_string(1).to_lower())[0], "who": "CONTROLLER"})
	if _m("^return target nonland permanent or suspended card to its owner's hand$", s) != null:
		var slot := r._add_target("PERMANENT", {"suspended_too": "ANY", "not_type": "land"})
		return slot >= 0 and _add(r, "MOVE_ZONE", {"target": slot, "to": "HAND", "suspended_too": true})
	if _m("^you may have target creature block it this turn if able$", s) != null:
		return r._clause("target creature blocks ~ this turn if able") and _may(r, "Have that creature block it?")
	m = _m("^put (an? [a-z ]+? you control) on top of its owner's library$", s)
	if m != null:
		return r._clause("choose " + m.get_string(1)) and r._clause("put it on top of its owner's library")
	## "Create a 2/2 creature token of the chosen color and type."
	m = _m("^create an? (\\d+|x)/(\\d+|x) creature token of the chosen (color and type|type and color|type|color)$", s)
	if m != null:
		var is_x := m.get_string(1).to_lower() == "x"
		if is_x and not (r._x_override is Dictionary):
			return false
		var hue: Array = ["$chosen"] if m.get_string(3).contains("color") else []
		var made := {"spec": {"p": "0" if is_x else m.get_string(1), "t": "0" if is_x else m.get_string(2), "colors": hue, "keywords": [], "artifact": false,
			"subtypes": ["$chosen"] if m.get_string(3).contains("type") else []}, "count": 1, "tapped": false}
		if is_x:
			made["pt_amount"] = r._x_override
		return _add(r, "CREATE_TOKEN", made)
	## "Remove a counter from a creature you control. If you do, draw a card.": any kind, you choose
	if _m("^remove a counter from a creature you control$", s) != null:
		return r._clause("remove a +1/+1 counter from a creature you control") and _any_kind(r)
	if _m("^you may have it become no longer suspected$", s) != null:
		var sus := r._last_slot(range(r._targets.size()), ["PERMANENT"])
		return sus >= 0 and _add(r, "SUSPECT", {"target": sus, "off": true}) and _may(r, "Have it become no longer suspected?")
	if _m("^sacrifice a permanent that's one or more colors$", s) != null:
		return _add(r, "SACRIFICE", {"n": 1, "query": {"permanent": true, "colored": true}, "who": "CONTROLLER"})
	if _m("^you may change any targets of target arcane spell$", s) != null:
		return r._clause("you may choose new targets for target arcane spell")
	return false


## The counters just taken off are of any kind, only from something that has one.
static func _any_kind(r: OracleIr) -> bool:
	for fx in r._effects:
		var p: Dictionary = (fx as Dictionary)["params"]
		if str((fx as Dictionary)["kind"]) == "PICK_OBJECT" and p.get("query") is Dictionary:
			(p["query"] as Dictionary)["has_any_counter"] = true
		elif str((fx as Dictionary)["kind"]) == "REMOVE_COUNTERS" and str(p.get("name", "")) == "+1/+1":
			p["name"] = "*"
			return true
	return false


## The effect just read is only done if you say yes.
static func _may(r: OracleIr, prompt: String) -> bool:
	r._pay_links += 1
	var link := "may_x%d" % r._pay_links
	((r._effects[-1] as Dictionary)["params"] as Dictionary)["if_link"] = link
	r._effects.insert(r._effects.size() - 1, {"kind": "MAY", "params": {"link": link, "prompt": prompt}})
	return true


# --- Whole lines ------------------------------------------------------------------------------------------------------------------------------

const STANDING := {
	"creatures that attacked during their controller's last turn can't attack": {"scope": "ALL", "query": {"type": "creature", "attacked_last_turn": true}, "keywords": ["Can't attack"]},
	"you gain life rather than lose life from radiation": {"rad_heals": true},
	"your opponents can't lose the game": {"foes_cant_lose": true},
	"you can't win the game": {"cant_win": true},
	"each opponent can cast spells only any time they could cast a sorcery": {"sorcery_only": true},
	"your opponents can cast spells only any time they could cast a sorcery": {"sorcery_only": true},
	"you may activate equip abilities any time you could cast an instant": {"fast_acts": "EQUIP"},
	"stun counters can't be removed from permanents your opponents control": {"stuns_stay": true},
	"~ crews vehicles using its toughness rather than its power": {"crew_toughness": true},
	"untap ~ during each other player's untap step": {"untap_others": {"query": {"self": true}}},
	"if a nontoken creature would enter and it wasn't cast, exile it instead": {"uncast_exiled": {"type": "creature"}},
}


## A line that gives something an ability in quotation marks is read with a real keyword standing in for it (as QuoteWords does for
## sentences), then the quoted text takes that keyword's place: "As long as enchanted permanent is an Equipment, it has "Equipped creature
## has flying."", "Equipped creature gets +0/+1 and has "~ has hexproof as long as it's untapped."", and for a group that becomes Equipment
## too: "Clues you control are Equipment in addition to their other types and have "Equipped creature gets +2/+0" and equip {2}."
static func _quoted(def: CardDefinition, t: String) -> Array:
	var m := _m("^([^\"]*?)\"([^\"]+)\"([^\"]*)$", t)
	if m == null or t.to_lower().contains("horsemanship"):
		return []
	var said := m.get_string(2).strip_edges().trim_suffix(",").trim_suffix(".")
	var stand := OracleIr.CombatWords.STAND_IN
	var lead := m.get_string(1)
	var after := m.get_string(3)
	var also: Array = []
	var gear := _m("^(.+? you control) are equipment in addition to their other types and have $", lead)
	if gear != null:
		## the ways to equip said after the quotes
		for way in RegEx.create_from_string("(?i),? and |, ").sub(after, "|", true).split("|", false):
			var w := str(way).strip_edges()
			if OracleIr.new()._equip_line(w).is_empty():
				return []
			also.append(w.left(1).to_upper() + w.substr(1))
		lead = gear.get_string(1) + " have "
		after = ""
	elif after != "":
		return []
	if _m("\\b(?:has|have) $", lead) == null:
		return []
	var rule: Array = OracleIr.CombatWords.rules(said.substr(2)) if said.begins_with("~ ") and not said.contains(". ") else []
	if rule.is_empty() and not OracleIr.quote_reads(said):
		return []
	var out := OracleIr.new()._read_line(def, lead + stand.to_lower() + ".")
	if out.size() != 1 or str((out[0] as Dictionary).get("kind", "")) != "STATIC":
		return []
	var spec: Dictionary = (out[0] as Dictionary)["static"]
	if spec.get("keywords") != [stand] or spec.has("grant_text"):
		return []
	if rule.is_empty():
		spec.erase("keywords")
		spec["grant_text"] = "\n".join(PackedStringArray([said] + also))
	else:
		spec["keywords"] = rule
	if gear != null:
		spec["subtype_add"] = ["Equipment"]
	return out


static func line(def: CardDefinition, text: String) -> Array:
	var t := text.strip_edges().trim_suffix(".")
	var low := t.to_lower()
	var ruled := _rule_line(def, t)
	if ruled.is_empty():
		ruled = OracleIr.AttackWords.line(t)
	if ruled.is_empty():
		ruled = OracleIr.LateWords.line(def, t)
	if ruled.is_empty():
		ruled = OracleIr.TailWords.line(def, t)
	if ruled.is_empty():
		ruled = OracleIr.FairWords.line(def, t)
	if ruled.is_empty():
		ruled = OracleIr.FarWords.line(def, t)
	if ruled.is_empty():
		ruled = OracleIr.EdgeWords.line(def, t)
	if ruled.is_empty():
		ruled = OracleIr.RimWords.line(def, t)
	if ruled.is_empty():
		ruled = OracleIr.HemWords.line(def, t)
	## "Creatures your opponents control lose flying and can't have or gain flying." (the Archetypes)
	var never := _m("^creatures your opponents control lose ([a-z ]+) and can't have or gain ([a-z ]+)$", t)
	if never != null and never.get_string(1).to_lower() == never.get_string(2).to_lower() and never.get_string(1).to_lower() in OracleIr.KEYWORDS:
		var gone := never.get_string(1).left(1).to_upper() + never.get_string(1).substr(1).to_lower()
		return [OracleIr._st({"scope": "ALL", "query": {"type": "creature", "controller": "OPPONENT"}, "lose_keywords": [gone], "cant_have": [gone]})]
	if low == "counters remain on ~ as it moves to any zone other than a player's hand or library":
		return [OracleIr._st({"scope": "NONE", "keeps_counters": true})]
	if not ruled.is_empty():
		return ruled
	var quick := fast_if(t)
	if not quick.is_empty():
		return [OracleIr._st({"scope": "NONE", "flash_if": quick})]
	## "All creatures attack enchanted creature's controller each combat if able."
	var hunt := _m("^(?:all )?creatures attack (enchanted creature's controller|enchanted player) each combat if able$", t)
	if hunt != null:
		return [OracleIr._st({"scope": "ALL", "query": {"type": "creature"}, "keywords": ["Must attack " + hunt.get_string(1).to_lower()]})]
	## "Whenever you cast a spell with one or more targets, draw that many cards."
	var aims := _m("^(whenever you cast a spell with one or more targets, )draw that many cards$", t)
	if aims != null:
		var trig := _lines(def, [aims.get_string(1) + "draw a card."])
		if trig.size() == 1:
			(((trig[0] as Dictionary)["effects"] as Array)[0] as Dictionary)["params"] = {"n": {"expr": "SPELL_TARGETS"}}
		return trig
	## "As ~ enters, look at an opponent's hand, then choose any card name."
	var peek := _m("^as (?:~|it) enters, look at an opponent's hand, then choose (any card name|a card type other than creature)$", t)
	if peek != null:
		var pick: Dictionary = {"kind": "CHOOSE_NAME", "params": {"nonland": false}} if peek.get_string(1).to_lower() == "any card name" else {"kind": "CHOOSE_AS", "params":
			{"what": "CARD_TYPE", "among": OracleIr.ChosenWords.CARD_TYPES.filter(func(w: String) -> bool: return w != "creature")}}
		return [{"kind": "TRIGGERED", "trigger": {"on": "AS_ENTERS"}, "costs": [], "targets": [], "restrictions": [],
			"effects": [{"kind": "SEARCH", "params": {"whose": "EACH_OPPONENT", "zones": ["HAND"], "show": "LOOK"}}, pick]}]
	if _m("^as (?:~|it) enters, choose a noncreature, nonland card name$", t) != null:
		return [{"kind": "TRIGGERED", "trigger": {"on": "AS_ENTERS"}, "costs": [], "targets": [], "restrictions": [],
			"effects": [{"kind": "CHOOSE_NAME", "params": {"nonland": true, "filter": {"none": [{"type": "creature"}, {"type": "land"}]}}}]}]
	if _m("^as (?:~|it) enters, an opponent chooses a creature type$", t) != null:
		return [{"kind": "TRIGGERED", "trigger": {"on": "AS_ENTERS"}, "costs": [], "targets": [], "restrictions": [],
			"effects": [{"kind": "CHOOSE_TYPE", "params": {"auto": true, "who": "OPPONENT"}}]}]
	if STANDING.has(low):
		return [OracleIr._st({"scope": "NONE"}.merged(STANDING[low]))]
	if low == "you can't win the game and your opponents can't lose the game":
		return [OracleIr._st({"scope": "NONE", "cant_win": true, "foes_cant_lose": true})]
	var m := _m("^(during your turn|as long as [^,]+), you may activate (equip|loyalty|her loyalty|his loyalty|its loyalty) abilities any time you could cast an instant$", t)
	if m != null:
		var cond := OracleIr.new()._condition(m.get_string(1).substr(11)) if low.begins_with("as long") else {"my_turn": true}
		if cond.is_empty() or not OracleIr.words_known(cond):
			return []
		return [OracleIr._st({"scope": "NONE", "condition": cond, "fast_acts": {"equip": "EQUIP", "loyalty": "LOYALTY"}.get(m.get_string(2).to_lower(), "OWN_LOYALTY")})]
	## "Saproling creatures and other Treefolk creatures get +1/+1."
	m = _m("^([a-z]+) creatures and other ([a-z]+) creatures get \\+(\\d)/\\+(\\d)$", t)
	if m != null and SubtypeDb.canonical(m.get_string(1)) != "" and SubtypeDb.canonical(m.get_string(2)) != "":
		return [OracleIr._st({"scope": "ALL", "power": int(m.get_string(3)), "toughness": int(m.get_string(4)), "query": {"type": "creature",
			"any": [{"subtype": SubtypeDb.canonical(m.get_string(1))}, {"subtype": SubtypeDb.canonical(m.get_string(2)), "other": true}]}})]
	## "Non-Human Werewolves you control can't transform."
	m = _m("^([a-z -]+? you control) can't transform$", t)
	if m != null:
		var g := OracleIr.TypeWords._group(OracleIr.new(), m.get_string(1))
		if not g.is_empty() and OracleIr.words_known(g["query"]):
			return [OracleIr._st({"scope": g["scope"], "query": g["query"], "keywords": ["Can't transform"]})]
	var turned := _as_it_turns(def, t)
	if not turned.is_empty():
		return turned
	turned = _quoted(def, t)
	if not turned.is_empty():
		return turned
	## "Equipped creature gets +1/+1. If it's a Warrior, it gets +2/+1 instead."
	m = _m("^equipped creature gets \\+(\\d+)/\\+(\\d+)\\. if it's an? ([a-z]+), it gets \\+(\\d+)/\\+(\\d+) instead$", t)
	if m != null:
		return _lines(def, ["Equipped creature gets +%s/+%s." % [m.get_string(1), m.get_string(2)], "As long as equipped creature is a %s, it gets +%d/+%d." % [m.get_string(3),
			int(m.get_string(4)) - int(m.get_string(1)), int(m.get_string(5)) - int(m.get_string(2))]])
	## "{T}: Add {U}. If you played a land this turn, add {B} instead."
	m = _m("^(.*: add )((?:\\{[wubrgc]\\})+)\\. if (you|~) ([^,.]+), add ((?:\\{[wubrgc]\\})+) instead$", t)
	if m != null:
		var yes := OracleIr.new()._condition("%s %s" % [m.get_string(3), m.get_string(4)])
		if yes.is_empty() or not OracleIr.words_known(yes):
			return []
		var out: Array = []
		for way in [[m.get_string(2), {"not": yes}], [m.get_string(5), yes]]:
			var got := OracleIr.new()._read_line(def, m.get_string(1) + str(way[0]) + ".")
			if got.size() != 1 or str((got[0] as Dictionary)["kind"]) != "MANA" or OracleIr.has_note(got):
				return []
			var ab: Dictionary = (got[0] as Dictionary).duplicate(true)
			ab["restrictions"] = (ab.get("restrictions", []) as Array) + [{"cond": way[1]}]
			out.append(ab)
		return out
	return []


## Several lines this one says, [] when any of them isn't read.
## Lines that are a rule of their own.
static func _rule_line(def: CardDefinition, t: String) -> Array:
	var r := OracleIr.new()
	## "~ has protection from each color among permanents you control.": what it is changes, so it isn't read off the card as a keyword
	var m := _m("^(~|(?:equipped|enchanted) creature) has (protection from each [a-z' -]+?)(?:\\. this effect doesn't remove ~)?$", t)
	if m != null:
		var kws := r._keywords(m.get_string(2))
		if not kws.is_empty():
			return [OracleIr._st({"scope": {"~": "SELF", "equipped creature": "EQUIPPED", "enchanted creature": "ENCHANTED"}[m.get_string(1).to_lower()], "keywords": kws})]
	## "Each creature with the greatest mana value has protection from each color."
	m = _m("^each creature with the greatest (mana value|power|toughness) has (.+)$", t)
	if m != null:
		var gets := r._keywords(m.get_string(2))
		if not gets.is_empty():
			return [OracleIr._st({"scope": "ALL", "keywords": gets, "query": {"type": "creature", "most": {"among": {"type": "creature"}, "of": "ALL",
				"stat": {"mana value": "mv", "power": "power", "toughness": "toughness"}[m.get_string(1).to_lower()]}}})]
	## "~ has ward {X}, where X is the number of experience counters you have."
	m = _m("^(?:~ has )?ward \\{x\\}, where x is (.+)$", t)
	if m != null:
		var by: Variant = r._amount_phrase(m.get_string(1))
		return [OracleIr._st({"scope": "NONE", "ward_x": by})] if by is Dictionary and OracleIr.words_known(by) else []
	## "For every seven Foods you control, Squirrels you control get +3/+3."
	m = _m("^for every (two|three|four|five|six|seven|eight|nine|ten) ([a-z' -]+?) you control, (.+? gets? [+]\\d+/[+]\\d+)$", t)
	if m != null:
		var got := OracleIr.new()._read_line(def, "%s for each %s you control." % [m.get_string(3).left(1).to_upper() + m.get_string(3).substr(1), OracleIr.MoreWords.singular(m.get_string(2))])
		if got.size() != 1 or not ((got[0] as Dictionary).get("static", {}) as Dictionary).has("x_power"):
			return []
		var ab: Dictionary = (got[0] as Dictionary).duplicate(true)
		for k in ["x_power", "x_toughness"]:
			((ab["static"] as Dictionary)[k] as Dictionary)["div"] = OracleIr._num(m.get_string(1))
		return [ab]
	## "Nonartifact creatures get +2/+2 as long as they all share a color."
	m = _m("^([a-z -]+?creatures) get ([+]\\d+/[+]\\d+) as long as they all share a color$", t)
	if m != null:
		var g := OracleIr.TypeWords._group(r, m.get_string(1))
		var base := OracleIr.new()._read_line(def, "%s get %s." % [m.get_string(1), m.get_string(2)])
		if g.is_empty() or not OracleIr.words_known(g["query"]) or base.size() != 1:
			return []
		var one: Dictionary = (base[0] as Dictionary).duplicate(true)
		(one["static"] as Dictionary)["condition"] = {"share_color": g["query"]}
		return [one]
	if _m("^you can't choose an untapped (?:permanent|creature) as ~'s target as you cast it$", t) != null:
		return [OracleIr._st({"scope": "NONE", "aims_tapped": true})]
	if _m("^if ~ was kicked, it has split second$", t) != null:
		return [OracleIr._st({"scope": "NONE", "split_second_if": {"kicked": true}})]
	return []


static func _lines(def: CardDefinition, said: Array) -> Array:
	var out: Array = []
	for one in said:
		var got := OracleIr.new()._read_line(def, str(one))
		if got.is_empty() or OracleIr.has_note(got):
			return []
		out.append_array(got)
	return out


## "As ~ is turned face up, put five +1/+1 counters on it.", "As ~ enters or is turned face up, put X +1/+1 counters on it, where X is ...":
## the first half is how it enters (KeywordRules.turn_up_now does the second)
static func _as_it_turns(def: CardDefinition, t: String) -> Array:
	var m := _m("^as ~ (enters or )?is turned face up, put (.+? \\+1/\\+1 counters on it(?:, where x is .+)?)$", t)
	if m == null:
		return []
	var r := OracleIr.new()
	r._self_it = true
	if not r._read_effects("Put " + m.get_string(2).replace(" on it", " on ~") + ".") or r._effects.size() != 1 or not r._targets.is_empty() or OracleIr.has_note(r._effects):
		return []
	if str((r._effects[0] as Dictionary)["kind"]) != "PUT_COUNTER":
		return []
	var out := [{"kind": "TRIGGERED", "trigger": {"on": "AS_TURNED_UP"}, "costs": [], "targets": [], "restrictions": [], "effects": r._effects}]
	if m.get_string(1) != "":
		var enters := OracleIr.new()._read_line(def, "~ enters with " + m.get_string(2) + ".")
		if enters.is_empty() or OracleIr.has_note(enters):
			return []
		out.append_array(enters)
	return out
