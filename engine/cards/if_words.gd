extends RefCounted
## Conditions read from words: "you have the city's blessing", "a creature died under your control this turn", "it had counters on it",
## "this is the second time this ability has resolved this turn". IfRules (engine/layers/if_rules.gd) says whether one holds.
## No class_name: preload it (IfWords).

const COLOR_WORDS := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}
const NTH := {"first": 1, "second": 2, "third": 3, "fourth": 4, "fifth": 5}
## Said of one thing: these words before "permanent" make a group the reader knows.
const ONE_WORD := ["white", "blue", "black", "red", "green", "colorless", "multicolored", "monocolored", "legendary", "modified", "enchanted", "equipped", "attacking",
	"blocking", "tapped", "untapped", "historic", "goaded", "nonbasic", "basic", "snow", "suspected", "renowned", "saddled"]


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string(pattern).search(s)


## `text`: lower case, no full stop, "you've" already "you". {} when it isn't understood.
static func read(r: OracleIr, text: String) -> Dictionary:
	var t := text.replace("there's ", "there is ").replace("you're ", "you are ").replace("defending player", "an opponent").replace("attacking player", "an opponent")
	t = RegEx.create_from_string("^you have (cast|completed|discarded|created|sacrificed|scried|activated|gained|lost) ").sub(t, "you $1 ")
	if text.contains("defending player"):
		var same: Dictionary = r._condition_one(t)
		if not same.is_empty():
			return same
	## "it has fewer than four +1/+1 counters on it", "it has exactly four ..."
	var holds := _m("^(.+ has) (fewer than|exactly) (\\w+) (.+ counters on (?:it|~))$", t)
	if holds != null:
		var many := OracleIr._num(holds.get_string(3))
		var least: Dictionary = r._condition("%s %d or more %s" % [holds.get_string(1), many, holds.get_string(4)]) if many > 0 else {}
		if least.is_empty():
			return {}
		if holds.get_string(2) == "fewer than":
			return {"not": least}
		return {"all": [least, {"not": r._condition("%s %d or more %s" % [holds.get_string(1), many + 1, holds.get_string(4)])}]}
	## "you control ten or more Gates with different names"
	var unlike := _m("^(you control \\w+ or more .+?) with different names$", t)
	if unlike != null:
		var some: Dictionary = r._condition_one(unlike.get_string(1))
		if some.has("controls") and some.size() == 2 and some.has("min"):
			some["unlike"] = "name"
			return some
		return {}
	var whose := RegEx.create_from_string("^it(?:'s| is)( not|n't)? (?:their|that player's) turn$").search(t.replace("it isn't", "it is not"))
	if whose != null and not r._is_spell:
		return {"their_turn": whose.get_string(1) == ""}
	var out := _about_players(r, t)
	if out.is_empty():
		out = _about_things(r, t)
	if out.is_empty():
		out = OracleIr.AboutWords.player(r, text)
	return out if not out.is_empty() else OracleIr.AboutWords.left(r, text)


## "if it was attacking", "if it was enchanted or equipped", "if it had a death counter on it": the one that left the battlefield, as it last was
## (CR 603.10a) -> {left_was: query}.
static func _as_it_left(r: OracleIr, t: String) -> Dictionary:
	if r._is_spell or not str(r._event_on) in ["DIES", "LEAVES", "DIES_OR_EXILED"] or not r._targets.is_empty() \
			or r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) in ["RETURN_DIED", "CREATE_TOKEN", "SHOW", "SEARCH_LIBRARY", "SEARCH"]):
		return {}
	var m := _m("^(?:it|~|that (?:creature|permanent|token)) (was(?:n't)?|had) (.+)$", t)
	if m == null:
		return {}
	var out: Array = []
	if m.get_string(1) == "had":
		var c := _m("^(an?|no) ([a-z0-9/+' -]+?) counters? on it$", m.get_string(2))
		if c == null:
			return {}
		out = [{"left_was": {"has_counter": c.get_string(2)}}]
		return {"not": out[0]} if c.get_string(1) == "no" else out[0]
	for part in m.get_string(2).split(" or "):
		var word := str(part)
		if word in ["attacking", "blocking", "enchanted", "equipped", "modified"]:
			out.append({"left_was": {word: true}})
		elif word == "a token":
			out.append({"left_was": {"token": true}})
		else:
			return {}
	var one: Dictionary = out[0] if out.size() == 1 else {"any": out}
	return {"not": one} if m.get_string(1) != "was" else one


## Statics that say how something is played or enters: they are asked for before their permanent is there, so no condition fits them here.
const NOT_WHILE := ["attach_only", "flash_cost", "flash_sac_cleanup", "enters_prepared", "choose_player", "enter_as_copy", "cast_me", "cast_condition",
	"cant_attack_block_unless", "cost_reduction_self", "cost_change_self", "cost_reduction_if_target"]


## "As long as you control an artifact, <any static ability>.", "<any static ability> as long as it's your turn.", "~ can't attack unless you
## control another artifact." -> the static abilities with that condition, [] when either half isn't understood.
static func line(def: CardDefinition, text: String) -> Array:
	var s := text.strip_edges()
	if not s.ends_with(".") and not s.ends_with("\""):
		s += "."
	var bare := RegEx.create_from_string("\"[^\"]*\"").sub(s, "\"\"", true)
	if bare.trim_suffix(".").contains(". ") or _m("(?i)\\b(?:when|whenever|at the beginning|until|pays?)\\b|\\bthis turn, ", bare) != null and _m("(?i) (?:unless|if) .*\\b(?:pays?|when)\\b|\\b(?:when|whenever|at the beginning|until)\\b", bare) != null:
		return []
	if _m("^[^\"]*: ", s) != null or s.contains(" — "):
		return []
	var ways: Array = []
	if s.to_lower().begins_with("as long as "):
		var at := s.find(", ")
		while at > 0:
			ways.append([s.substr(11, at - 11), s.substr(at + 2), false])
			at = s.find(", ", at + 2)
	elif s.begins_with("If "):
		if s.find(", ") > 0:
			ways.append([s.substr(3, s.find(", ") - 3), s.substr(s.find(", ") + 2), false, true])
	else:
		for word in [" as long as ", " unless ", " if "]:
			var tail := bare.find(word)
			if tail > 0 and bare.find("\"") < 0:
				ways.append([s.substr(tail + word.length()).trim_suffix("."), s.substr(0, tail) + ".", word == " unless ", word == " if "])
	for way in ways:
		var said := str(way[1])
		var held := str(way[0])
		## Who "it" is: in "As long as ~ is attacking, it ..." what was just named, in "~ has flying as long as it's modified" the subject
		var lead := _m("(?i)^(~|(?:enchanted|equipped) (?:creature|permanent|artifact|land))(?:'s)?(?![a-z])", held if s.to_lower().begins_with("as long as ") else said)
		if lead == null and s.to_lower().begins_with("as long as "):
			lead = _m("(?i)\\bcontrols? ((?:enchanted|equipped) (?:creature|permanent|artifact|land))$", held)
		if lead != null:
			var who := lead.get_string(1).to_lower()
			if s.to_lower().begins_with("as long as "):
				said = RegEx.create_from_string("^(?:it|he|she) ").sub(said, who + " ")
				said = RegEx.create_from_string("^(?:its|his|her) ").sub(said, who + "'s ")
			else:
				held = RegEx.create_from_string("(?i)^(?:it|he|she)'s ").sub(held, who + " is ")
				held = RegEx.create_from_string("(?i)^(?:it|he|she) ").sub(held, who + " ")
				held = RegEx.create_from_string("(?i)^(?:its|his|her) ").sub(held, who + "'s ")
		elif _m("(?i)^(?:it|he|she|its|his|her|that creature)\\b", said) != null:
			continue
		## "As long as ~ is in your graveyard and you control a Mountain, ...": it works from there (CR 113.6b)
		var buried := _m("(?i)^(?:~ is in your graveyard(?: and (.+))?|(.+) and ~ is in your graveyard)$", held) if way.size() == 3 and not bool(way[2]) else null
		if buried != null:
			held = buried.get_string(1) + buried.get_string(2)
		var cond := while_condition(held) if held != "" else {}
		if cond.is_empty() and held != "":
			continue
		if way[2]:
			cond = {"not": cond}
		said = said.left(1).to_upper() + said.substr(1)
		var read: Array = [] if way.size() > 3 and bool(way[3]) else OracleIr.new()._read_line(def, said)
		if read.is_empty() and said.to_lower() == "~ can't be blocked.":
			read = [OracleIr._st({"scope": "SELF", "keywords": ["Unblockable"]})]
		if read.is_empty() or str(read).contains("NOTE_UNREAD"):
			read = OracleIr.CombatWords.line(def, said, true)
		if read.is_empty():
			read = OracleIr.RuleWords.rule(said)
		if read.is_empty():
			read = OracleIr.TurnWords.line(said)
		if read.is_empty():
			read = OracleIr.DrawWords.line(said)
		if read.is_empty() or not OracleIr.words_known(read):
			continue
		var out: Array = []
		for ab in read:
			var one := with_condition(ab, cond)
			if buried != null and not one.is_empty():
				one["static"]["from_graveyard"] = true
				if not (one["static"] as Dictionary).keys().all(func(k: Variant) -> bool: return str(k) in FROM_YARD):
					one = {}
			if one.is_empty():
				out = []
				break
			out.append(one)
		if not out.is_empty():
			return out
	return []


## What a static depends on: said of the permanent itself, of the player, or of what it's attached to.
static func while_condition(held: String) -> Dictionary:
	var low := held.to_lower()
	if low.contains("is in your graveyard") or low.contains("is on the stack"):
		return {}
	match low:
		"you control enchanted creature", "you control equipped creature", "you control enchanted permanent":
			return {"host_yours": true}
		"another player controls enchanted creature", "an opponent controls enchanted creature":
			return {"host_yours": false}
	var on := _m("^(?:enchanted|equipped) (?:creature|permanent|artifact|land)((?:'s)? .+)$", low)
	if on != null:
		if _m("\\b(?:you|your|opponents?|~)\\b", on.get_string(1)) != null:
			return {}
		## (its controller is "you" to the creature)
		var its := _m("^'s controller (controls|has|is) (.+)$", on.get_string(1))
		if its != null:
			var from_there := OracleIr.new()._condition("you %s %s" % [{"controls": "control", "has": "have", "is": "are"}[its.get_string(1)], its.get_string(2).replace("their ", "your ")])
			return {} if from_there.is_empty() else {"host": from_there}
		var of_host := OracleIr.new()._condition("~" + on.get_string(1))
		return {} if of_host.is_empty() else {"host": of_host}
	if _m("\\b(?:it|he|she|that creature|that player)\\b(?!'s your turn|'s not your turn)", low) != null and not low.begins_with("~"):
		return {}
	return OracleIr.new()._condition(held)


## The same static ability with one more condition, {} when it isn't one that can have it.
static func with_condition(ab: Variant, cond: Dictionary) -> Dictionary:
	if not (ab is Dictionary) or str(ab.get("kind", "")) != "STATIC" or not (ab.get("static") is Dictionary) or not (ab.get("effects", []) as Array).is_empty() \
			or not (ab.get("trigger", {}) as Dictionary).is_empty() or not (ab.get("replacement", {}) as Dictionary).is_empty():
		return {}
	var out: Dictionary = (ab as Dictionary).duplicate(true)
	var spec: Dictionary = out["static"]
	if spec.is_empty() or NOT_WHILE.any(func(k: String) -> bool: return spec.has(k)):
		return {}
	## (X is only chosen as it's cast)
	if spec.has("self_flash") and _m("\"x_(?:min|max)\"", JSON.stringify(cond)) != null:
		return {}
	_and(spec, "condition", cond)
	## (these are asked about on their own)
	for inner in [["tap_mana", "cond"], ["damage_mod", "cond"], ["lend_kw", "condition"]]:
		if spec.get(inner[0]) is Dictionary:
			_and(spec[inner[0]], str(inner[1]), cond)
	return out


## What a card can say from a graveyard.
const FROM_YARD := ["scope", "query", "keywords", "power", "toughness", "condition", "enters_extra", "grant_text", "from_graveyard"]


static func _and(spec: Dictionary, key: String, cond: Dictionary) -> void:
	if cond.is_empty():
		return
	var was: Variant = spec.get(key)
	spec[key] = {"all": [was, cond.duplicate(true)]} if was is Dictionary and not (was as Dictionary).is_empty() else cond.duplicate(true)


static func _cmp(word: String) -> String:
	return "more" if word in ["more", "greater", "higher"] else "fewer"


static func _about_players(r: OracleIr, t: String) -> Dictionary:
	match t:
		"you have the city's blessing":
			return {"blessing": true}
		"you completed a dungeon":
			return {"dungeons_min": 1}
		"you have a full party":
			return {"amount": {"expr": "PARTY"}, "n_min": 4}
		"you have max speed":
			return {"speed_min": 4}
		"you have an enduring story":
			return {"story": true}
		"you have the initiative":
			return {"initiative": true}
		"there is no monarch":
			return {"no_monarch": true}
		"an opponent is the monarch":
			return {"opp_monarch": true}
		"an opponent is poisoned":
			return {"opp_poison_min": 1}
		"it's your main phase":
			return {"my_turn": true, "main_phase": true}
		"it's a combat phase":
			return {"step": "COMBAT"}
		"it's your combat phase":
			return {"my_turn": true, "step": "COMBAT"}
		"you cast ~ during your main phase", "you cast this spell during your main phase", "you cast it during your main phase":
			return {"mark": "main_phase_cast"}
		"~ was bargained", "it was bargained", "this spell was bargained", "it's bargained":
			return {"mark": "bargained"}
		"evidence was collected":
			return {"mark": "evidence collected"}
		"the gift was promised":
			return {"gift": true}
		"the gift wasn't promised":
			return {"gift": false}
		"tribute wasn't paid":
			return {"not": {"mark": "tribute paid"}}
		"no creatures died this turn":
			return {"not": {"creatures_died_min": 1}}
		"you gained or lost life this turn":
			return {"any": [{"gained_life": true}, {"life_lost": {"who": "YOU", "min": 1}}]}
		"you gained and lost life this turn":
			return {"all": [{"gained_life": true}, {"life_lost": {"who": "YOU", "min": 1}}]}
		"you didn't lose life this turn":
			return {"not": {"life_lost": {"who": "YOU", "min": 1}}}
		"you cast both a creature spell and a noncreature spell this turn":
			return {"all": [{"spells_kind_min": {"kind": "creature", "n": 1}}, {"spells_kind_min": {"kind": "noncreature", "n": 1}}]}
		"you haven't cast a spell from your hand this turn":
			return {"not": {"spells_kind_min": {"kind": "from_hand", "n": 1}}}
		"you haven't cast a spell this turn":
			return {"not": {"spells_cast_min": 1}}
	var more := _about_cards(r, t)
	if not more.is_empty():
		return more
	var m := _m("^(?:~'s|its|his|her) (prowl|surge|spectacle|madness|freerunning|sneak|dash|evoke|blitz|escape) cost was paid$", t)
	if m != null:
		return {"paid_mode": m.get_string(1)}
	if t in ["it escaped", "~ escaped"]:
		return {"paid_mode": "escape"}
	if t == "~ was foretold":
		return {"paid_mode": "foretold"}
	m = _m("^you (?:haven't|have not) completed (lost mine of phandelver|dungeon of the mad mage|tomb of annihilation|undercity)$", t)
	if m != null:
		return {"not": {"dungeon_done": m.get_string(1).to_lower()}}
	m = _m("^you completed (\\w+) or more dungeons$", t)
	if m != null:
		return {"dungeons_min": OracleIr._num(m.get_string(1))}
	m = _m("^you cast (\\w+) or more spells this turn$", t)
	if m != null:
		return {"spells_cast_min": OracleIr._num(m.get_string(1))}
	## "you've discarded a card this turn", "a player discarded a card this turn", "you created a token this turn"
	m = _m("^(you|an opponent|a player) (discarded|created) (?:an?|(\\w+) or more) (cards?|tokens?) this turn$", t)
	if m != null and (m.get_string(2) == "created") == m.get_string(4).begins_with("token"):
		return {"fact": {"who": _who(m.get_string(1)), "what": "discarded" if m.get_string(2) == "discarded" else "tokens", "min": 1 if m.get_string(3) == "" else OracleIr._num(m.get_string(3))}}
	m = _m("^you(?:'ve| have)? paid or lost (\\w+) or more \\{e\\} this turn$", t)
	if m != null:
		return {"fact": {"who": "YOU", "what": "energy_spent", "min": OracleIr._num(m.get_string(1))}}
	m = _m("^you(?:'ve| have)? rolled (?:(two|three|four|five) or more dice|a (\\d+)) this turn$", t)
	if m != null:
		return {"fact": {"who": "YOU", "what": "dice" if m.get_string(2) == "" else "rolled_" + m.get_string(2), "min": OracleIr._num(m.get_string(1)) if m.get_string(2) == "" else 1}}
	if _m("^you(?:'ve| have)? faced a dilemma this turn$", t) != null:
		return {"fact": {"who": "YOU", "what": "dilemmas", "min": 1}}
	if t == "that creature was dealt excess damage this turn":
		return {"it_excess": true}
	m = _m("^a creature or planeswalker (an opponent|you) controlled was dealt excess damage this turn$", t)
	if m != null:
		return {"fact": {"who": "YOU" if m.get_string(1) == "you" else "OPPONENT", "what": "excess", "min": 1}}
	if t in ["you scried or surveilled this turn", "you scryed or surveilled this turn"]:
		return {"fact": {"who": "YOU", "what": "scried", "min": 1}}
	if t == "you activated a loyalty ability this turn" or t == "you activated a loyalty ability of a planeswalker this turn":
		return {"fact": {"who": "YOU", "what": "loyalty", "min": 1}}
	m = _m("^(you|an opponent|a player) (?:was|were|has been|have been) dealt (?:(\\d+) or more )?damage this turn$", t)
	if m != null:
		return {"damage_taken": {"who": _who(m.get_string(1)), "min": maxi(1, int(m.get_string(2)))}}
	m = _m("^(you|an opponent|a player) lost (?:(\\w+) or more )?life this turn$", t)
	if m != null:
		return {"life_lost": {"who": _who(m.get_string(1)), "min": 1 if m.get_string(2) == "" else OracleIr._num(m.get_string(2))}}
	## "a creature died under your control this turn", "another Human died under your control this turn", "two or more creatures died ..."
	m = _m("^(?:an?|(another)|(\\w+) or more) (.+?) (?:died|was put into a graveyard from the battlefield) under (your|an opponent's) control this turn$", t)
	if m == null:
		m = _m("^(?:an?|(another)|(\\w+) or more) (.+? you controlled|creature an opponent controlled) (died) this turn$", t)
	if m != null:
		var dq := r._event_subject(m.get_string(3).trim_suffix(" you controlled").trim_suffix(" an opponent controlled"), false)
		var dn := 1 if m.get_string(2) == "" else OracleIr._num(m.get_string(2))
		if dq.is_empty() or dn <= 0 or not OracleIr.words_known(dq):
			return {}
		return {"deaths": {"query": dq, "who": "OPPONENT" if t.contains("opponent") else "YOU", "min": dn, "other": m.get_string(1) != ""}}
	## "a non-Zombie creature died this turn", "a creature not named ~ died this turn"
	m = _m("^an? (?!creature died)(.+?) died this turn$", t)
	if m != null and _m("\\b(?:you|that|it|opponent|player)\\b", m.get_string(1)) == null:
		var own_q := r._general_query("target " + m.get_string(1))
		if own_q.is_empty() or not OracleIr.words_known(own_q):
			return {}
		return {"deaths": {"query": own_q, "who": "ANY", "min": 1}}
	## Whole zones: "your library has no cards in it", "a graveyard has twenty or more cards in it", "there are seven or more cards in exile"
	m = _m("^(your|a) (library|graveyard|hand) has (?:(no)|(\\w+) or (more|fewer)) cards in it$", t)
	if m != null:
		var zn := 0 if m.get_string(3) != "" else OracleIr._num(m.get_string(4))
		return {"zone_size": {"zone": m.get_string(2).to_upper(), "who": "YOU" if m.get_string(1) == "your" else "ANY", "min" if m.get_string(5) == "more" else "max": zn}}
	m = _m("^there are (no|\\w+ or (?:more|fewer)) cards in your (library|graveyard)$", t)
	if m != null:
		var zw := m.get_string(1)
		return {"zone_size": {"zone": m.get_string(2).to_upper(), "who": "YOU", "min" if zw.ends_with("more") else "max": 0 if zw == "no" else OracleIr._num(zw.get_slice(" ", 0))}}
	m = _m("^there are (\\w+) or more cards in exile$", t)
	if m != null:
		return {"zone_size": {"zone": "EXILE", "who": "ANY", "min": OracleIr._num(m.get_string(1))}}
	if t == "you own a card in exile":
		return {"zone_size": {"zone": "EXILE", "who": "YOU", "min": 1}}
	m = _m("^you have (?:exactly (\\w+)|fewer than (\\w+)) cards in (?:your )?hand$", t)
	if m != null:
		return {"zone_size": {"zone": "HAND", "who": "YOU", "min": OracleIr._num(m.get_string(1)), "max": OracleIr._num(m.get_string(1))}} if m.get_string(1) != "" \
			else {"zone_size": {"zone": "HAND", "who": "YOU", "max": OracleIr._num(m.get_string(2)) - 1}}
	## One player against the others
	m = _m("^you have (more|fewer|less) (cards in hand|life) than (each|an) (?:opponent|other player)$", t)
	if m != null:
		return {"versus": {"of": "HAND" if m.get_string(2) != "life" else "LIFE", "cmp": _cmp(m.get_string(1)), "each": m.get_string(3) == "each"}}
	if t == "no opponent has more life than you":
		return {"not": {"opp_more_life": true}}
	m = _m("^you control (more|fewer) (.+?) than (each|an) (?:opponent|other player)$", t)
	if m != null:
		var vq := r._event_subject(m.get_string(2), false)
		return {} if vq.is_empty() or not OracleIr.words_known(vq) else {"versus": {"of": vq, "cmp": _cmp(m.get_string(1)), "each": m.get_string(3) == "each"}}
	m = _m("^(you|an opponent) controls? the most (.+?) or (?:is|are) tied for the most$", t)
	if m != null:
		var mq := r._event_subject(m.get_string(2), false)
		return {} if mq.is_empty() or not OracleIr.words_known(mq) else {"most": {"who": _who(m.get_string(1)), "query": mq}}
	m = _m("^you control exactly (\\w+) (.+)$", t)
	if m != null:
		var eq := r._event_subject(m.get_string(2), false)
		if eq.is_empty() or not OracleIr.words_known(eq):
			return {}
		eq["controller"] = "SOURCE_CONTROLLER"
		return {"controls": eq, "min": OracleIr._num(m.get_string(1)), "max": OracleIr._num(m.get_string(1))}
	m = _m("^no opponent controls an? (.+)$", t)
	if m != null:
		var nq := r._event_subject(m.get_string(1), false)
		if nq.is_empty() or not OracleIr.words_known(nq):
			return {}
		nq["controller"] = "OPPONENT"
		return {"not": {"controls": nq, "min": 1}}
	m = _m("^(?:an?|(another)|(no)) (.+?) (?:is|are) on the battlefield$|^there is (?:an?|(another)) (.+?) on the battlefield$", t)
	if m != null and m.get_string(3) + m.get_string(5) != "~":
		var bq := r._event_subject(m.get_string(3) + m.get_string(5), false)
		if bq.is_empty() or not OracleIr.words_known(bq):
			return {}
		if m.get_string(1) + m.get_string(4) != "":
			bq["other"] = true
		return {"controls": bq, "min": 1} if m.get_string(2) == "" else {"not": {"controls": bq, "min": 1}}
	m = _m("^an opponent has (\\w+) or (less|fewer|more) life$", t)
	if m != null:
		return {"opp_life": {"min" if m.get_string(2) == "more" else "max": OracleIr._num(m.get_string(1))}}
	m = _m("^an opponent has (?:a|(\\w+) or more) rad counters?$", t)
	if m != null:
		return {"opp_rad_min": 1 if m.get_string(1) == "" else OracleIr._num(m.get_string(1))}
	m = _m("^your life total is (greater|less|higher|lower) than (or equal to )?your starting life total$", t)
	if m != null:
		return {"life_vs_start": {"cmp": _cmp(m.get_string(1)), "or_equal": m.get_string(2) != ""}}
	m = _m("^x is (\\w+)(?: or (more|greater|less|fewer))?$", t)
	if m != null and (m.get_string(1).is_valid_int() or OracleIr._num(m.get_string(1)) > 0):
		var xn := OracleIr._num(m.get_string(1))
		if m.get_string(2) == "":
			return {"x_min": xn, "x_max": xn}
		return {"x_min": xn} if m.get_string(2) in ["more", "greater"] else {"x_max": xn}
	## "this is the second time this ability has resolved this turn", and after "If it's the first time, ...": "it's the third time"
	m = _m("^(?:this is|it's) the (\\w+) time(?: this ability has resolved this turn)?$", t)
	if m != null and NTH.has(m.get_string(1)) and (t.contains("resolved") or r._ability_text.to_lower().contains("time this ability has resolved this turn")):
		return {"nth_resolve": NTH[m.get_string(1)]}
	## "If this ability has been activated four or more times this turn, sacrifice ~ at the beginning of the next end step."
	m = _m("^this ability has been activated (\\w+) or more times this turn$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"acts_min": OracleIr._num(m.get_string(1))}
	## "if ~ was cast from a graveyard", "if you cast it from your hand", "if it was cast"
	m = _m("^(?:(?:~|it|he|she|this spell) was cast|you cast (?:~|it|him|her|this spell))(?: from (a|your|anywhere other than your) (graveyard|hand)| from (exile))?$", t)
	if m != null:
		var cast := {"was_cast": true}
		if m.get_string(3) != "" or m.get_string(2) == "graveyard":
			cast = {"cast_zone": "EXILE" if m.get_string(3) != "" else "GRAVEYARD"}
		elif m.get_string(2) == "hand":
			cast = {"cast_zone": "HAND"} if not m.get_string(1).begins_with("anywhere") else {"all": [{"was_cast": true}, {"not": {"cast_zone": "HAND"}}]}
		return cast if t.contains("~") or t.contains("this spell") else r._about_it("it", cast)
	if _m("^(?:~|this spell) wasn't cast from your hand$", t) != null:
		return {"not": {"cast_zone": "HAND"}}
	if _m("^~ is blocked$", t) != null:
		return {"self_is": {"blocked": true}}
	if _m("^you(?:'ve)? played a land this turn$", t) != null:
		return {"played_land": true}
	if _m("^you haven't played a land this turn$", t) != null:
		return {"played_land": false}
	if _m("^(?:it|~) devoured a creature$", t) != null:
		return {"devoured": true}
	## "When ~ dies, if it was blocked this turn, ..."
	if _m("^it was blocked this turn$", t) != null and r._event_on == "DIES":
		return {"left_was": {"marked_turn": "got_blocked_turn"}}
	## "To solve — You control no suspected Skeletons."
	m = _m("^you control no ([a-z ]+)$", t)
	if m != null:
		var none := OracleIr.EventWords._things(r, m.get_string(1))
		return {} if none.is_empty() or not OracleIr.words_known(none) else {"not": {"controls": none.merged({"controller": "SOURCE_CONTROLLER"}, true), "min": 1}}
	return {}


static func _known(q: Dictionary) -> Dictionary:
	return q if OracleIr.words_known(q) else {}


## Cards in graveyards, exile and on top of a library, the board as a whole.
static func _about_cards(r: OracleIr, t: String) -> Dictionary:
	match t:
		"you have 0 or less life":
			return {"life_max": 0}
		"you surveilled this turn":
			return {"fact": {"who": "YOU", "what": "surveilled", "min": 1}}
		"an opponent cast a spell this turn", "an opponent has cast a spell this turn":
			return {"opp_spells_min": 1}
		"an opponent's life total is less than half their starting life total":
			return {"opp_below_half": true}
		"an opponent owns a card in exile":
			return {"zone_size": {"zone": "EXILE", "who": "OPPONENT", "min": 1}}
		"you control a permanent of each color":
			return {"all": COLOR_WORDS.values().map(func(c: String) -> Dictionary: return {"controls": {"controller": "SOURCE_CONTROLLER", "permanent": true, "color": c}, "min": 1})}
		"you control a commander that's a creature or planeswalker":
			return {"controls": {"controller": "SOURCE_CONTROLLER", "commander": true, "type_any": ["creature", "planeswalker"]}, "min": 1}
	var m := _m("^there are (\\w+) or more cards in a single graveyard$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"zone_size": {"zone": "GRAVEYARD", "who": "ANY", "min": OracleIr._num(m.get_string(1))}}
	m = _m("^you have (\\w+) or more unspent mana$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"amount": {"expr": "MANA_POOL"}, "n_min": OracleIr._num(m.get_string(1))}
	## "an artifact card is in your graveyard", "there is a Lesson card in your graveyard", "an instant card and a sorcery card are in your graveyard"
	m = _m("^(?:there is )?(an? .*card.*?)(?: is| are)? in (your|a) graveyard$", t)
	if m == null:
		m = _m("^(an? .*card) in (your|a) graveyard has (.+)$", t)
	if m != null:
		var parts: Array = []
		for one in RegEx.create_from_string("\\bcard and an? ").sub(m.get_string(1), "card|", true).split("|"):
			var words := RegEx.create_from_string("^an? ").sub(str(one), "").replace("card", "cards")
			if m.get_group_count() > 2:
				words += " with " + m.get_string(3)
			## ("with islandwalk", "with protection from red": any one keyword)
			var kw := words.get_slice(" with ", 1) if words.count(" with ") == 1 else ""
			var one_kw := r._keywords(kw) if kw != "" else []
			var cond := r._condition("there are one or more %s in your graveyard" % (words if one_kw.size() != 1 else words.get_slice(" with ", 0)))
			var q: Variant = cond.get("controls", (cond["amount"] as Dictionary).get("query") if cond.get("amount") is Dictionary else null)
			if not (q is Dictionary):
				return {}
			if one_kw.size() == 1:
				(q as Dictionary)["keyword"] = one_kw[0]
			if m.get_string(2) == "a":
				(q as Dictionary)["owners"] = "ALL"
			parts.append(cond)
		return parts[0] if parts.size() == 1 else {"all": parts}
	## "a card exiled with ~ has flying", "an exiled creature card with a blood counter on it has flying", "an exiled card used to craft it has flying"
	m = _m("^an? (exiled )?((?:[a-z]+ )?card)( exiled with (?:~|it)| used to craft (?:~|it)| with an? ([a-z]+) counter on it) has (.+)$", t)
	if m != null:
		var xq := {"keyword": OracleIr._cap(m.get_string(5))} if m.get_string(2) == "card" else r._event_subject(m.get_string(2) + " with " + m.get_string(5), false)
		if xq.is_empty() or r._keywords(m.get_string(5)).is_empty():
			return {}
		xq.merge({"zone": "EXILE", "any_owner": true}, true)
		if m.get_string(4) != "":
			xq["has_counter"] = m.get_string(4)
		else:
			xq["exiled_with_self"] = true
		return {"controls": xq, "min": 1}
	m = _m("^the top card of your (library|graveyard) is (an? )?(.+)$", t)
	if m != null:
		var tq := {"color": COLOR_WORDS[m.get_string(3)]} if m.get_string(2) == "" and COLOR_WORDS.has(m.get_string(3)) else r._event_subject(m.get_string(3), false)
		return {} if tq.is_empty() or _known(tq).is_empty() else {"top_is": {"zone": m.get_string(1).to_upper(), "query": tq}}
	m = _m("^(white|blue|black|red|green) is the most common color among all permanents or is tied for most common$", t)
	if m != null:
		return {"common_color": COLOR_WORDS[m.get_string(1)]}
	## "a creature you control has flying", "a creature has a -1/-1 counter on it", "any player controls a black permanent"
	m = _m("^(an?|another) (.+?) has (an? [^ ]+ counter on it|[a-z ]+)$", t)
	if m != null and not m.get_string(2).contains("card"):
		var side := _m("^(.+?)( you control| an opponent controls)$", m.get_string(2))
		var hq := r._event_subject((side.get_string(1) if side != null else m.get_string(2)) + (side.get_string(2) if side != null else "") + " with " + m.get_string(3), false)
		if hq.is_empty() or _known(hq).is_empty():
			return {}
		if m.get_string(1) == "another":
			hq["other"] = true
		return {"controls": hq, "min": 1}
	m = _m("^any player controls an? (.+)$", t)
	if m != null:
		var aq := _known(r._event_subject(m.get_string(1), false))
		return {} if aq.is_empty() else {"controls": aq, "min": 1}
	m = _m("^an opponent controls an? (.+) not named ~$", t)
	if m != null:
		var oq := _known(r._event_subject(m.get_string(1), false))
		return {} if oq.is_empty() else {"controls": oq.merged({"controller": "OPPONENT", "not_same_name": true}), "min": 1}
	## "you control an artifact creature or a Plan", "you control another Merfolk or an Island"
	m = _m("^you control (an?|another) (.+?) or (an?|another) (.+)$", t)
	if m != null and not m.get_string(4).contains(" or "):
		var left := r._condition("you control %s %s" % [m.get_string(1), m.get_string(2)])
		var right := r._condition("you control %s %s" % [m.get_string(3), m.get_string(4)])
		return {} if left.is_empty() or right.is_empty() else {"any": [left, right]}
	if t == "you control a permanent with flash":
		return {"controls": {"controller": "SOURCE_CONTROLLER", "permanent": true, "keyword": "Flash"}, "min": 1}
	m = _m("^you control an? (.+?) with (\\w+) or more ([^ ]+) counters on it$", t)
	if m != null and OracleIr._num(m.get_string(2)) > 0:
		var kq := _known(r._event_subject(m.get_string(1), false))
		return {} if kq.is_empty() else {"controls": kq.merged({"controller": "SOURCE_CONTROLLER", "counters_min": {"name": m.get_string(3), "n": OracleIr._num(m.get_string(2))}}), "min": 1}
	return {}


static func _who(w: String) -> String:
	return {"you": "YOU", "an opponent": "OPPONENT", "a player": "ANY"}[w]


## About the permanent itself or what the ability is about: "it's black", "its power is 2 or less", "it had counters on it".
static func _about_things(r: OracleIr, t: String) -> Dictionary:
	var gone := _as_it_left(r, t)
	if not gone.is_empty():
		return gone
	var cast_kind := _m("^it's an? (.+) spell$", t)
	if cast_kind != null and r._spell_trigger:
		var sq := r._event_subject(cast_kind.get_string(1), false).duplicate(true)
		if sq.is_empty() or not OracleIr.words_known(sq):
			return {}
		sq.erase("permanent")
		return {"of_trigger": {"is": sq}}
	## "If that creature has greater power than ~, put a number of +1/+1 counters on ~ equal to the difference.": the target
	var stronger := _m("^(?:it|that creature) has greater (power|toughness) than ~$", t)
	if stronger != null and r._it_ref().has("target"):
		var st := stronger.get_string(1).to_upper()
		return {"done": {"expr": "TARGET_" + st, "target": int(r._it_ref()["target"])}, "min": {"expr": "SELF_" + st, "add": 1}}
	if t == "it isn't being declared as an attacker" and r._event_on == "TAPPED":
		return {"attack_tap": false}
	if t == "it wasn't sacrificed" and r._event_on == "DIES":
		return {"was_sacrificed": false}
	## "Return target creature card from your graveyard to your hand. If that card is a Goblin card, ...": the card just returned
	var card := _m("^(?:that card is|it's) an? (.+?)(?: card)?$", t)
	if card != null and not r._effects.is_empty() and str((r._effects[-1] as Dictionary)["kind"]) == "RETURN_FROM_GRAVEYARD" and not bool(((r._effects[-1] as Dictionary)["params"] as Dictionary).get("all", false)):
		var kind := r._event_subject(card.get_string(1) + " permanent" if card.get_string(1).to_lower() in ["legendary", "historic"] else card.get_string(1), false).duplicate(true)
		if not kind.is_empty() and OracleIr.words_known(kind):
			kind.erase("permanent")
			return {"of_moved": {"is": kind}}
	if t in ["~ is your ring-bearer", "it's your ring-bearer"]:
		return {"ring_bearer": true}
	if t in ["~ hasn't dealt damage yet", "it hasn't dealt damage yet"]:
		return {"not": {"self_mark": "dealt damage"}}
	if t in ["~ is attacking alone", "it's attacking alone"]:
		return {"attacking_alone": true} if t.begins_with("~") else r._about_it(t, {"attacking_alone": true})
	if t in ["~ is solved", "~ isn't solved"]:
		return {"solved": t == "~ is solved"}
	## The cards it has exiled (CR 607.2a): "a card is exiled with it", "there are four or more creature cards exiled with ~"
	if t.ends_with(" exiled with ~") or t.ends_with(" exiled with it"):
		if t in ["a card is exiled with ~", "a card is exiled with it", "there are cards exiled with ~", "there are cards exiled with it"]:
			return {"exiled_with": {"min": 1}}
		if t in ["there are no cards exiled with ~", "there are no cards exiled with it"]:
			return {"not": {"exiled_with": {"min": 1}}}
		var xm := OracleIr._match("^(?:there are )?(\\w+) or more (.*?)cards (?:have been |are )?exiled with (?:~|it)$", t)
		if xm != null:
			var xw := {"min": OracleIr._num(xm.get_string(1))}
			if xm.get_string(2) == "different mana values among ":
				return {}
			if xm.get_string(2) == "card types among ":
				return {"exiled_with": {"types": xw["min"]}}
			if xm.get_string(2) != "":
				var xf: Variant = r._card_filter(xm.get_string(2).strip_edges())
				if not (xf is Dictionary) or (xf as Dictionary).is_empty():
					return {}
				xw["query"] = xf
			return {"exiled_with": xw} if int(xw["min"]) > 0 else {}
		xm = OracleIr._match("^cards with (\\w+) or more different mana values are exiled with (?:~|it)$", t)
		return {"exiled_with": {"values": OracleIr._num(xm.get_string(1))}} if xm != null else {}
	if t in ["~ entered this turn", "it entered this turn"]:
		return r._about_it(t, {"self_is": {"entered_this_turn": true}})
	var top := _m("^(~|equipped creature|enchanted creature) has the greatest (power|toughness)(?: or is tied for (?:the )?greatest (?:power|toughness))? among creatures (on the battlefield|you control)$", t)
	if top != null:
		var best := {"self_is": {"most": {"stat": top.get_string(2), "among": {"type_any": ["creature"]}, "of": "ALL" if top.get_string(3) == "on the battlefield" else "SAME"}}}
		return best if top.get_string(1) == "~" else {"host": best}
	if t in ["~ is attacking or blocking", "~ isn't attacking or blocking", "~ is not attacking or blocking"]:
		var busy := {"any": [{"attacking": true}, {"blocking": true}]}
		return busy if t == "~ is attacking or blocking" else {"not": busy}
	var worn := _m("^~ is enchanted by (exactly )?(\\w+)( or more)? auras?$", t)
	if worn != null and OracleIr._num(worn.get_string(2)) > 0 and (worn.get_string(1) != "") != (worn.get_string(3) != ""):
		var auras := OracleIr._num(worn.get_string(2))
		return {"worn": {"kind": "Aura", "min": auras, "max": auras if worn.get_string(1) != "" else 1 << 30}}
	var fight := _m("^~ is blocking or blocked by an? (.+)$", t)
	if fight != null:
		var foe := _known(r._event_subject(fight.get_string(1), false))
		return {} if foe.is_empty() else {"fighting": foe}
	var crowd := _m("^(\\w+) or more creatures are blocking (~|it)$", t)
	if crowd != null and OracleIr._num(crowd.get_string(1)) > 0:
		return r._about_it(t if crowd.get_string(2) == "~" else "it", {"blockers_min": OracleIr._num(crowd.get_string(1))})
	var even := _m("^~'s (power|toughness|mana value) is (even|odd)$", t)
	if even != null:
		return {"stat_parity": {"stat": even.get_string(1), "odd": even.get_string(2) == "odd"}}
	var m := _m("^(~|it) has an (even|odd) number of (?:([a-z0-9+/-]+) )?counters on it$", t)
	if m != null:
		return r._about_it(t, {"counter_parity": {"odd": m.get_string(2) == "odd", "name": m.get_string(3)}})
	## (being in the graveyard isn't one: it says where the ability works, and is read as that)
	if t in ["~ is on the battlefield", "~ is on the stack", "~ is still on the battlefield"]:
		return {"zone_now": {"battlefield": "BATTLEFIELD", "stack": "STACK"}[t.get_slice(" ", t.get_slice_count(" ") - 1)]}
	## The creature that died or left, as it was
	var then := RegEx.create_from_string("^(?:it|that creature|that permanent) (?:was|had) |^(?:its|that creature's|that permanent's) .+ was ")
	if then.search(t) != null:
		var left := r._ability_text.to_lower()
		if not (left.contains(" dies") or left.contains(" die,") or left.contains(" leaves the battlefield") or left.contains(" leave the battlefield") or left.contains("into a graveyard from the battlefield")):
			return {}
		if t.ends_with(" had no counters on it"):
			return {"not": {"was": {"has_any_counter": true}}}
		var had := _m("^(?:it|that creature|that permanent) had (?:one or more )?counters on it$", t)
		if had != null:
			return {"was": {"has_any_counter": true}}
		var was_q := _said(r, t.replace(" was ", " is ").replace(" had ", " has "))
		return {} if was_q.is_empty() else {"was": was_q}
	## What it is now
	if _m("^(?:it's|its|it|that (?:creature|permanent|land|artifact|enchantment|token)(?:'s)?)\\b", t) != null:
		var more := _m("^(?:it|that (?:creature|permanent)) has greater (power|toughness|power or toughness) than ~$", t)
		if more != null:
			## ("that creature" is the one that entered, whatever was done to ~ since)
			var those := t.begins_with("that ") and r._event_on == "ENTERS_BATTLEFIELD" and not r._self_it
			return {"it_beats": Array(more.get_string(1).split(" or "))} if those or r._about_it("it", {"x": 1}).has("of_trigger") else {}
		var q := _said(r, t)
		if q.is_empty():
			return {}
		var no := q.has("NOT")
		var is_q: Dictionary = {"is": q["NOT"]} if no else {"is": q}
		return r._about_it("it", {"not": is_q} if no else is_q)
	if t.begins_with("~ ") or t.begins_with("~'s "):
		var sq := _said(r, t.replace("~'s ", "its ").replace("~ ", "it "))
		if not sq.is_empty():
			return {"not": {"self_is": sq["NOT"]}} if sq.has("NOT") else {"self_is": sq}
	return {}


## "it's black", "it isn't a Human", "it has flying", "its mana value is 3 or less" -> the query it must match ({NOT: query} for "isn't").
static func _said(r: OracleIr, t: String) -> Dictionary:
	var s := RegEx.create_from_string("^(?:that (?:creature|permanent|land|artifact|enchantment|token))('s)?").sub(t, "it$1").replace("it's not ", "it isn't ").replace("it is not ", "it isn't ")
	s = s.replace("it is ", "it's ")
	if s == "it entered this turn":
		return {"entered_this_turn": true}
	var piled := _m("^it has (one|two|three|four|five|six|seven|eight|nine|ten) or more ([a-z0-9+/-]+) counters on it$", s)
	if piled != null:
		return {"counters_min": {"name": piled.get_string(2), "n": OracleIr._num(piled.get_string(1))}}
	if s.begins_with("it's another "):
		var kin: Dictionary = _said(r, "it's a " + s.substr(13))
		if kin.is_empty() or kin.has("NOT"):
			return {}
		kin = kin.duplicate(true)
		kin["other"] = true
		return kin
	var sized := _m("^it's (\\d+)/(\\d+)$", s)
	if sized != null:
		return {"power_min": int(sized.get_string(1)), "power_max": int(sized.get_string(1)), "toughness_min": int(sized.get_string(2)), "toughness_max": int(sized.get_string(2))}
	if s in ["it entered from your graveyard or you cast it from your graveyard", "it entered from a graveyard or you cast it from a graveyard"]:
		return {"entered_from": "GRAVEYARD", "owner": "SOURCE_CONTROLLER"} if s.contains("your") else {"entered_from": "GRAVEYARD"}
	if s in ["it attacked during your last turn", "it attacked during its controller's last turn"]:
		return {"attacked_last_turn": true}
	var lacks := _m("^it doesn't have (.+)$", s)
	if lacks != null:
		var had := _said(r, "it has " + lacks.get_string(1))
		return {} if had.is_empty() or had.has("NOT") else {"NOT": had}
	var m := _m("^it('s| isn't) (?:(an? )?(.+))$", s)
	if m != null:
		var what := m.get_string(3)
		if what == "a token" or what == "token":
			return {}
		var q := {}
		if m.get_string(2) != "":
			q = r._event_subject(what, false)
		elif what in ONE_WORD or _m("^(?:%s)(?: or (?:%s))+$" % ["|".join(PackedStringArray(COLOR_WORDS.keys())), "|".join(PackedStringArray(COLOR_WORDS.keys()))], what) != null:
			q = r.EventWords._things(r, what + " permanent")
		if q.is_empty() or not OracleIr.words_known(q):
			return {}
		return {"NOT": q} if m.get_string(1) != "'s" else q
	m = _m("^(?:its|it's) (power|toughness|mana value) is (\\d+)( or (?:less|greater))?$", s)
	if m == null:
		m = _m("^it has (power|toughness|mana value) (\\d+)( or (?:less|greater))?$", s)
	if m != null:
		var key: String = {"power": "power", "toughness": "toughness", "mana value": "mv"}[m.get_string(1)]
		var n := int(m.get_string(2))
		match m.get_string(3):
			" or less":
				return {key + "_max": n}
			" or greater":
				return {key + "_min": n}
		return {key + "_min": n, key + "_max": n}
	if s == "its toughness is greater than its power":
		return r._event_subject("creature with toughness greater than its power", false)
	m = _m("^it has (.+)$", s)
	if m != null:
		var hq := r._event_subject("permanent with " + m.get_string(1), false).duplicate(true)
		if hq.is_empty() or not OracleIr.words_known(hq):
			return {}
		## (it may be an instant card or spell)
		hq.erase("permanent")
		return hq
	return {}
