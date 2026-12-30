extends RefCounted
## Offers, shared amounts and choices made for a whole sentence, asked after ListWords: "Each player may pay any amount of mana.", "you may pay
## {1}{G} any number of times. When you pay this cost one or more times, ...", "Creatures of the creature type of your choice get +2/+2 until end
## of turn.", "Each player chooses a number of lands they control equal to the number of lands controlled by the player who controls the fewest,
## then sacrifices the rest." `chain` reads the sentences that need the ones after them, `sentence` the others, `amount` what was paid.
## What they do is in engine/abilities/short_effects.gd (PAY_ANY, BALANCE) and seat_effects.gd ("any player may ...").
## No class_name: preload it (OfferWords).

const MANA := "((?:\\{[^}]+\\})+)"


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _sub(pattern: String, s: String, to: String) -> String:
	return RegEx.create_from_string("(?i)" + pattern).sub(s, to, true)


# --- Several sentences --------------------------------------------------------------------------------------------------------------------

## How many sentences from `i` on were read, 0 when they aren't understood.
static func chain(r: OracleIr, sentences: Array, i: int) -> int:
	var s := str(sentences[i])
	var low := s.to_lower()
	if low.contains(" any number of times") and i + 1 < sentences.size():
		return _any_times(r, sentences, i)
	if low == "pay any amount of mana" and i + 1 < sentences.size():
		return _pay_then(r, sentences, i)
	if low.contains(" controls the fewest, then "):
		return _balance(r, sentences, i)
	return 0


## What follows, with "that many" / "that much" as the number just paid: true when all of it was read and the number was used.
static func _with_paid(r: OracleIr, from: int, body: String, own: bool) -> bool:
	## ("..., then create twice that many 2/2 black Zombie creature tokens with decayed.": another number, so read on its own)
	var twice := _m("^(.+), then ([^,.]*)\\btwice that many\\b([^,.]*)$", body) if own else null
	var first := twice.get_string(1) if twice != null else body
	var said := _sub("\\bthat (?:many|much)\\b", first, "x")
	if said == first or r._x_override != null or _m("\\btwice x\\b", said) != null:
		return false
	r._x_override = {"expr": "PICKED_NUMBER"}
	var good := false
	if own:
		var later := r._reflexive(said)
		good = not later.is_empty()
		if good and twice != null:
			r._x_override = {"expr": "PICKED_NUMBER", "mult": 2}
			var more := r._reflexive(twice.get_string(2) + "x" + twice.get_string(3))
			var also: Dictionary = (more["params"] as Dictionary)["ability"] if not more.is_empty() else {}
			good = not also.is_empty() and (also["targets"] as Array).is_empty()
			if good:
				(((later["params"] as Dictionary)["ability"] as Dictionary)["effects"] as Array).append_array(also["effects"])
				((later["params"] as Dictionary)["ability"] as Dictionary)["text"] = "When you do, " + body
		if good:
			r._effects.append(later)
	else:
		good = OracleIr.ShortWords._rest(r, said)
	r._x_override = null
	return good and str(r._effects.slice(from + 1)).contains("PICKED_NUMBER") and not str(r._effects.slice(from + 1)).contains("NOTE_UNREAD")


## "You may pay {1}{G} any number of times. When you pay this cost one or more times, put that many +1/+1 counters on ~, then ..."
static func _any_times(r: OracleIr, sentences: Array, i: int) -> int:
	var m := _m("^(?:then )?you may pay " + MANA + " any number of times$", str(sentences[i]))
	var then := _m("^when you pay this cost one or more times, (.+)$", str(sentences[i + 1]))
	if m == null or then == null:
		return 0
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	r._pay_links += 1
	var link := "paid_%d" % r._pay_links
	r._effects.append({"kind": "PAY_ANY", "params": {"what": m.get_string(1).to_upper(), "times": true, "link": link}})
	var body := then.get_string(1)
	for k in range(i + 2, sentences.size()):
		body += ". " + str(sentences[k])
	if _with_paid(r, e0, body, true):
		((r._effects[-1] as Dictionary)["params"] as Dictionary)["if_link"] = link
		return sentences.size() - i
	r._effects.resize(e0)
	r._targets.resize(t0)
	return 0


## "Pay any amount of mana. Look at that many cards from the top of your library, then ..."
static func _pay_then(r: OracleIr, sentences: Array, i: int) -> int:
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	r._pay_links += 1
	r._effects.append({"kind": "PAY_ANY", "params": {"what": "MANA", "link": "paid_%d" % r._pay_links}})
	if _with_paid(r, e0, ". ".join(PackedStringArray(sentences.slice(i + 1))), false):
		return sentences.size() - i
	r._effects.resize(e0)
	r._targets.resize(t0)
	return 0


## "Each player chooses a number of lands they control equal to the number of lands controlled by the player who controls the fewest, then
## sacrifices the rest. Players sacrifice creatures and discard cards the same way."
static func _balance(r: OracleIr, sentences: Array, i: int) -> int:
	var m := _m("^each player chooses a number of ([a-z ]+?) they control equal to the number of ([a-z ]+?) controlled by the player who controls the fewest, then sacrifices the rest$", str(sentences[i]))
	if m == null or m.get_string(1) != m.get_string(2):
		return 0
	var parts: Array = []
	if not _balance_part(r, m.get_string(1), parts):
		return 0
	var used := 1
	if i + 1 < sentences.size():
		var same := _m("^(?:each player|players) (.+) the same way$", str(sentences[i + 1]))
		if same != null:
			used = 2
			for piece in same.get_string(1).split(" and "):
				var one := _m("^(discard|sacrifice)s? ([a-z ]+)$", str(piece).strip_edges())
				if one == null or (one.get_string(1).to_lower() == "discard") != (one.get_string(2) == "cards") or not _balance_part(r, one.get_string(2), parts):
					return 0
	r._effects.append({"kind": "BALANCE", "params": {"parts": parts}})
	return used


static func _balance_part(r: OracleIr, noun: String, parts: Array) -> bool:
	if noun == "cards":
		parts.append({"zone": "HAND"})
		return true
	var q := r._event_subject(OracleIr.MoreWords.singular(noun), true) if noun != "permanents" else {"permanent": true}
	if q.is_empty() or not OracleIr.words_known(q):
		return false
	parts.append({"zone": "BATTLEFIELD", "query": q, "noun": OracleIr.MoreWords.singular(noun)})
	return true


# --- One sentence -------------------------------------------------------------------------------------------------------------------------

static func sentence(r: OracleIr, s: String) -> bool:
	for reader in [_everyone_pays, _type_of_choice, _no_one_does]:
		var e0 := r._effects.size()
		var t0 := r._targets.size()
		if (reader as Callable).call(r, s):
			return true
		r._effects.resize(e0)
		r._targets.resize(t0)
	return false


## "Starting with you, each player may pay any amount of mana."
static func _everyone_pays(r: OracleIr, s: String) -> bool:
	if _m("^(?:starting with you, )?each player(?: starting with you)? may pay any amount of mana$", s) == null:
		return false
	r._pay_links += 1
	r._effects.append({"kind": "PAY_ANY", "params": {"what": "MANA", "who": "EACH_PLAYER", "link": "paid_%d" % r._pay_links}})
	return true


## "Destroy all creatures of the creature type of your choice.": a type is chosen as it's done. "Return up to three target creature cards of the
## creature type of your choice ...": the targets are chosen as it's cast, so they are cards that share a type.
static func _type_of_choice(r: OracleIr, s: String) -> bool:
	if not s.to_lower().contains(" of the creature type of your choice"):
		return false
	if _m("\\btarget\\b", s) != null:
		## (just one: any with a creature type at all)
		var t0 := r._targets.size()
		if not r._clause(_sub(" of the creature type of your choice", s, "")) or r._targets.size() != t0 + 1:
			return false
		((r._targets[-1] as Dictionary).get_or_add("query", {}) as Dictionary)["typed"] = true
		return true
	r._effects.append({"kind": "CHOOSE_TYPE", "params": {"auto": true}})
	return r._clause(OracleIr._kinded(_sub(" of the creature type of your choice", s, " of the chosen type")))


## "If no one does, target player draws three cards.": the target was chosen before anyone was asked.
static func _no_one_does(r: OracleIr, s: String) -> bool:
	var m := _m("^if no (?:one|player|opponent) does, (.+)$", s)
	var last: Dictionary = r._effects[-1] if not r._effects.is_empty() else {}
	if m == null or str(last.get("kind", "")) != "AS_PLAYERS" or not bool((last["params"] as Dictionary).get("first", false)):
		return false
	var e0 := r._effects.size()
	if not r._clause(m.get_string(1)):
		return false
	for fx in r._effects.slice(e0):
		var p: Dictionary = (fx as Dictionary)["params"]
		if p.has("if_link") or p.has("if_not_link"):
			return false
		p["if_not_link"] = str((last["params"] as Dictionary)["link"]) + "_any"
	return r._effects.size() > e0


# --- Amounts ------------------------------------------------------------------------------------------------------------------------------

## "the total amount of mana paid this way", "the amount of mana they paid this way"; null when it's something else.
static func amount(r: OracleIr, phrase: String) -> Variant:
	var m := _m("^(?:the )?(total )?amount of mana (?:(they|that player) )?paid this way$", phrase.strip_edges())
	if m == null or not r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "PAY_ANY" and str((fx["params"] as Dictionary).get("what", "")) == "MANA"):
		return null
	return {"expr": "PAID_BY"} if m.get_string(2) != "" else {"expr": "PICKED_NUMBER"}
