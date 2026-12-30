extends RefCounted

## Sentences that make tokens that are copies of something (CR 707.2, 707.9, 111.10), for OracleIr. Everything ends up as CREATE_TOKEN with
##   copy_of   SELF, HOST, TRIGGER_OBJECT, PAID, TARGET_n, SACRIFICED (the permanent the cost took), CARD (the card this ability exiled),
##             CARD_WITH (the card ~ exiled earlier), CHOSEN (`choose`: one that fits this query, picked as it resolves), EACH (`of_each`: one
##             for everything that fits; `for_filter` on the cards exiled this way)
##   except    OracleIr._copy_exceptions
## Preload this file, it has no class name: const CopyWords := preload("res://engine/cards/copy_words.gd").

const NUM := "(a|an|one|two|three|four|five|x|that many|\\d+)"
const THAT := "it|them|that (?:creature|artifact|permanent|enchantment|card|token|land|aura|equipment)"


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


## "Create a token that's a copy of ~." / "Create two tapped tokens that are copies of it, except they're 1/1." / "For each creature you
## control, create a token that's a copy of that creature." `whose`: "Target player creates ..." (the CREATE_TOKEN `for`).
static func tokens(r: OracleIr, s: String, whose: String = "") -> bool:
	if _m("\\btokens? that(?:'s| are|'re) (?:a )?cop(?:y|ies) of ", s) == null:
		return false
	var each := _m("^(?:then )?for each ([^,]+), create a (tapped |tapped and attacking )?token that(?:'s) a copy of (?:%s)( and that's tapped and attacking)?(?:,? except (.+))?$" % THAT, s)
	if each != null:
		var p := {"copy_of": "EACH", "count": 1}
		if not _all_of(r, each.get_string(1), p) or not _how(r, each.get_string(2) + each.get_string(3), each.get_string(4), p):
			return false
		if whose != "":
			p["for"] = whose
		r._effects.append({"kind": "CREATE_TOKEN", "params": p})
		return true
	var m := _m("^create %s (tapped |tapped and attacking )?tokens? that(?:'s| are|'re) (?:a )?cop(?:y|ies) of (.+?)( and (?:that's|that are) tapped and attacking)?(?:,? except (.+))?$" % NUM, s)
	if m == null:
		return false
	var q := {}
	var t0 := r._targets.size()
	var e0 := r._effects.size()
	var what := _which(r, m.get_string(3), q)
	if what == "":
		r._targets.resize(t0)
		r._effects.resize(e0)
		return false
	q["copy_of"] = what
	q["count"] = r._that_much() if m.get_string(1).to_lower() == "that many" else r._amt(m.get_string(1))
	q["tapped"] = false
	if q["count"] == null or not _how(r, m.get_string(2) + m.get_string(4), m.get_string(5), q):
		r._targets.resize(t0)
		r._effects.resize(e0)
		return false
	if whose != "":
		## ("Target player creates a token that's a copy of a creature you control": chosen by the one who makes it - not read)
		if q.has("choose"):
			return false
		q["for"] = whose
	r._effects.append({"kind": "CREATE_TOKEN", "params": q})
	return true


## "tapped", "attacking", and the exceptions.
static func _how(r: OracleIr, state: String, except: String, p: Dictionary) -> bool:
	if state.strip_edges() != "":
		p["tapped"] = true
		if state.to_lower().contains("attacking"):
			p["attacking"] = true
	if except == "":
		return true
	var cex := r._copy_exceptions(RegEx.create_from_string("(?i)^the tokens? (?:isn't|aren't) ").sub(except, "it isn't "))
	if cex.is_empty() or cex.has("this_ability") or str(cex.get("name", "")) == "~":
		return false
	p["except"] = cex
	return true


## "[up to one] target creature card [with mana value X] in your graveyard [with mana value X]", "target creature card exiled with ~", "... card
## in exile with a memory counter on it": the slot, -1 when it isn't understood.
static func card_slot(r: OracleIr, phrase: String) -> int:
	var m := _m("^(up to one )?target (.+? )?card((?: with .+?)?) (?:(?:in|from) (a|your|an opponent's|any) graveyard|(in exile|exiled with (?:~|it|him|her)))( with .+?)?( that was put there (?:from (the battlefield|anywhere|their library|your library) )?this turn)?$", phrase)
	if m == null or (m.get_string(3) != "" and m.get_string(6) != ""):
		return -1
	var q := {}
	var late := m.get_string(3) + m.get_string(6)
	var marked := _m("^ with an? ([a-z-]+) counter on (?:it|them)$", late)
	if marked != null:
		late = ""
	if m.get_string(2) != "" or late != "":
		var f := r._search_kind("a " + m.get_string(2) + "card" + late, r._x_override)
		if f.is_empty() or not OracleIr.words_known(f["filter"]):
			return -1
		q = (f["filter"] as Dictionary).duplicate(true)
	if marked != null:
		q["has_counter"] = marked.get_string(1).to_lower()
	if m.get_string(5) != "":
		q["zone"] = "EXILE"
		if m.get_string(5).to_lower() != "in exile":
			q["exiled_with_self"] = true
	else:
		q["zone"] = "GRAVEYARD"
		match m.get_string(4).to_lower():
			"your":
				q["controller"] = "SOURCE_CONTROLLER"
			"an opponent's":
				q["controller"] = "OPPONENT"
			_:
				q["any_owner"] = true
	if m.get_string(7) != "":
		q["put_there"] = {"the battlefield": "BATTLEFIELD", "their library": "LIBRARY", "your library": "LIBRARY"}.get(m.get_string(8).to_lower(), "ANY")
	var slot := r._add_target("CARD_IN_ZONE", q)
	if slot >= 0 and m.get_string(1) != "":
		(r._targets[slot] as Dictionary)["optional"] = true
	return slot


## What one token is a copy of, "" when it isn't understood.
static func _which(r: OracleIr, phrase: String, p: Dictionary) -> String:
	var low := phrase.to_lower().strip_edges()
	if low == "~":
		return "SELF"
	if low.contains("target ") and _m("\\bcard\\b", low) != null:
		var yard := card_slot(r, low)
		return "TARGET_%d" % yard if yard >= 0 else ""
	if low.contains("target "):
		var slot := r._target(low)
		return "TARGET_%d" % slot if slot >= 0 else ""
	if _m("^(?:enchanted|equipped) (?:creature|permanent|artifact|land|enchantment)$", low) != null:
		return "HOST"
	if _m("^the sacrificed (?:creature|artifact|permanent|enchantment|token|land)$", low) != null:
		return "SACRIFICED" if r._no_event else ""
	if low == "the exiled card" or (low in ["that card", "it"] and r._exiled_at() >= 0 and not r._paid_card and r._last_slot(range(r._targets.size()), ["PERMANENT", "CARD_IN_ZONE"]) < 0):
		if r._exiled_at() >= 0 or r._outer_exiled:
			return "CARD"
		return "CARD_WITH" if not r._is_spell and low == "the exiled card" else ""
	if _m("^an? (?:.+ )?card exiled with ~$", low) != null:
		return "CARD" if not r._is_spell and r._choose_with(low.trim_suffix(" exiled with ~"), {}) else ""
	if _m("^(?:%s)$" % THAT, low) != null:
		if not r._effects.is_empty() and str((r._effects[r._effects.size() - 1] as Dictionary)["kind"]) == "NOTE_UNREAD":
			## ("it" is what the sentence nobody could read is about)
			return ""
		if r._paid_card and low in ["that card", "it"]:
			return "PAID"
		var slot2 := r._last_slot(range(r._targets.size()), ["PERMANENT", "CARD_IN_ZONE", "SPELL_ON_STACK"])
		if slot2 >= 0:
			return "TARGET_%d" % slot2
		return "SELF" if r._self_it and not r._spell_trigger else "TRIGGER_OBJECT"
	## "a nonlegendary enchantment you control", "a permanent you control"
	if _m("^an(?:other)? .+ you control$|^a .+ you control$", low) != null:
		var q := r._group_of(RegEx.create_from_string("^an? ").sub(low, ""))
		if q.is_empty():
			q = r._one_query(RegEx.create_from_string("^an? ").sub(low, ""))
		if q.is_empty() or not r.words_known(q):
			return ""
		p["choose"] = q
		return "CHOSEN"
	return ""


## "each token you control", "each creature target player controls", "each creature card in your graveyard", "each creature card exiled this way".
static func _all_of(r: OracleIr, phrase: String, p: Dictionary) -> bool:
	var low := phrase.to_lower().strip_edges()
	var m := _m("^(?:([a-z ]+?) )?cards? exiled this way$", low)
	if m != null:
		if r._exiled_at() < 0:
			return false
		p["of_each"] = {"cards": "ALL"}
		if m.get_string(1) != "":
			var f := r._search_kind("a %s card" % m.get_string(1), null)
			if f.is_empty() or not r.words_known(f["filter"]):
				return false
			(p["of_each"] as Dictionary)["filter"] = f["filter"]
		return true
	if _m("\\b(?:this way|that|those|of them|opponent|player)\\b", RegEx.create_from_string(" (?:target (?:player|opponent) controls|that entered this turn)$").sub(low, "")) != null:
		return false
	m = _m("^(.+?) (target (?:player|opponent)) controls$", low)
	if m != null:
		var q := r._one_query(m.get_string(1))
		var slot := r._target(m.get_string(2)) if not q.is_empty() and r.words_known(q) else -1
		if slot < 0:
			return false
		q["controller"] = "TARGET_%d" % slot
		p["of_each"] = q
		return true
	var n: Variant = r._count_expr(low)
	if n is Dictionary and (n as Dictionary).size() == 1 and (n as Dictionary).get("query") is Dictionary:
		p["of_each"] = (n as Dictionary)["query"]
		return true
	return false


const _UNTIL := "until end of turn|until your next turn|until the next end step|until the end of your next turn|until ~ leaves the battlefield|for as long as [^,]+"


## How long the copying lasts: a word of COPY_PERMANENT's `duration`, a Lasting spec, or null when it isn't understood.
static func _how_long(r: OracleIr, words: String) -> Variant:
	match words.to_lower():
		"until end of turn":
			return "END_OF_TURN"
		"until your next turn":
			return "UNTIL_YOUR_NEXT_TURN"
		"until the next end step":
			return {"until": "END_STEP"}
		"until ~ leaves the battlefield":
			return {"while": "SOURCE"}
	return r._lasts(words)


## "~ becomes a copy of target creature card in your graveyard until end of turn, except its name is ~ and it has this ability.", "Until end of
## turn, each other creature you control becomes a copy of ~.", "you may have it become a copy of another creature you control" (CR 707.2):
## COPY_PERMANENT, who = the permanents named, `of` = what is copied (AbilityExecutor._copy_model).
static func become(r: OracleIr, s: String) -> bool:
	var text := s
	var lasts: Variant = ""
	var lead := _m("^(%s), (.+)$" % _UNTIL, text)
	if lead != null:
		## ("for as long as ~ remains attached to it, you may have that creature become a copy of ...")
		var asks := _m("^you may (have .+)$", lead.get_string(2))
		if asks != null:
			return _m("\\b(?:%s)$" % _UNTIL, lead.get_string(2)) == null and r._clause("you may %s %s" % [asks.get_string(1), lead.get_string(1).to_lower()])
		lasts = _how_long(r, lead.get_string(1))
		text = lead.get_string(2)
	var m := _m("^(?:have )?(.+?)(?: each)? becomes? (?:a )?cop(?:y|ies) of (.+)$", text)
	if m == null or lasts == null:
		return false
	var rest := m.get_string(2)
	var exc := {}
	var tail := _m("^(.+?),? (%s)$" % _UNTIL, rest)
	if tail != null and str(lasts) == "":
		lasts = _how_long(r, tail.get_string(2))
		rest = tail.get_string(1)
	var xp := rest.to_lower().find(", except ")
	if xp > 0:
		exc = r._copy_exceptions(rest.substr(xp + 9))
		rest = rest.substr(0, xp)
		if exc.is_empty() or exc.has("plus_counters"):
			return false
		var inner := _m("^(.+?),? (%s)$" % _UNTIL, rest)
		if inner != null and str(lasts) == "":
			lasts = _how_long(r, inner.get_string(2))
			rest = inner.get_string(1)
	if lasts == null:
		return false
	var before := r._targets.size()
	var who := m.get_string(1)
	## ("each creature you control other than the chosen creature": what is copied stays as it is anyway)
	var others := _m("^(each creature .+?) other than (?:the chosen creature|that creature)$", who)
	if others != null:
		who = others.get_string(1)
	var host := r._host_ref(who)
	if host.is_empty() and r._damaged_creature and who.to_lower() == "that creature":
		host = {"trigger_object": true}
	## ("Shards you control become copies of it", "creatures you control other than ~", "any number of target creatures you control each")
	if host.is_empty() and _m("^[a-z' -]+ you control(?: other than ~)?$", who) != null:
		var but_me := who.to_lower().ends_with(" other than ~")
		host = r._permanent_ref("all " + who.trim_suffix(" other than ~"))
		if but_me and host.get("each") is Dictionary:
			(host["each"] as Dictionary)["other"] = true
	if host.is_empty() and _m("^any number of target ", who) != null:
		host = r._host_ref("each of " + who)
	if host.is_empty():
		return false
	var p := host.duplicate(true)
	if not _model(r, rest, before, p) or str(p["of"]) == str(host.get("target", -1)) or (str(p["of"]) == "SELF" and host.has("self")):
		return false
	## "each other creature": other than the one copied (which stays as it is anyway)
	if p.get("each") is Dictionary and str(p["of"]) != "SELF" and _m("\\bother than ~|^other ", who) == null:
		(p["each"] as Dictionary).erase("other")
	## ("... becomes a copy of that creature for as long as that creature remains tapped": the one copied)
	if lasts is Dictionary and str((lasts as Dictionary).get("while", "")) == "ITS_TAPPED":
		lasts = {"while": "MODEL_TAPPED"}
	if str(lasts) != "":
		p["duration"] = lasts
	if not exc.is_empty():
		p["except"] = exc
	r._effects.append({"kind": "COPY_PERMANENT", "params": p})
	return true


## What it becomes a copy of, into p.of (a target's number or one of CREATE_TOKEN's `copy_of` words). `before`: how many targets there were
## before the sentence said who becomes the copy.
static func _model(r: OracleIr, phrase: String, before: int, p: Dictionary) -> bool:
	var rest := RegEx.create_from_string("(?i)^a second target ").sub(phrase, "another target ")
	var low := rest.to_lower().strip_edges()
	if low.contains("target "):
		var slot := card_slot(r, low) if _m("\\bcard\\b", low) != null else r._target(rest)
		p["of"] = slot
		return slot >= 0
	if low in ["the exiled creature", "the exiled permanent", "the card exiled with ~", "the card exiled with it"]:
		low = "the exiled card"
	low = RegEx.create_from_string(" exiled with (?:it|him|her)$").sub(low, " exiled with ~")
	var that := _m("^(?:%s|that spell|the chosen creature)$" % THAT, low) != null
	if that:
		## ("When ~ enters attached to a creature, each other creature you control becomes a copy of that creature.")
		if _m("^when ~ enters attached to an? [a-z ]*creature, ", r._full_line) != null:
			p["of"] = "HOST"
			return low != "it"
		var last := r._last_slot(range(before), ["PERMANENT"])
		if last >= 0:
			p["of"] = last
			return true
		if low == "that spell" or (not r._is_spell and (r._other_it or r._damaged_creature) and r._effects.is_empty()):
			p["of"] = "TRIGGER_OBJECT"
			return low != "that spell" or r._spell_trigger
		## ("Reveal the top card of your library. If it's a creature card, ~ becomes a copy of that card.")
		var shown_at: int = r.PileWords.at(r)
		if shown_at >= 0:
			## ("... reveals cards from the top of their library until they reveal a creature card": the one that was found)
			p["of"] = "FOUND" if ((r._effects[shown_at] as Dictionary)["params"] as Dictionary).has("until") else "SHOWN"
			return low in ["it", "that card"]
		if r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "REVEAL_TOP"):
			p["of"] = "REVEALED"
			return low in ["it", "that card"]
		if r._it_ref().has("moved"):
			p["of"] = "MOVED"
			return true
		## ("Search your library for a Dragon permanent card and put it into your graveyard. If you do, ~ becomes a copy of that card.")
		var found: Dictionary = r._effects[-1] if not r._effects.is_empty() else {}
		if str(found.get("kind", "")) in ["SEARCH", "SEEK", "SEARCH_LIBRARY"] and low in ["it", "that card"]:
			p["of"] = "PICKED"
			return true
	if _m("^an(?:other)? (?!.*\\bcard\\b).+ you control$|^a (?!.*\\bcard\\b).+ you control$", low) != null:
		var q := r._one_query(RegEx.create_from_string("^an? ").sub(low, "")) if not low.begins_with("another ") else r._one_query(low.substr(8))
		if q.is_empty() or not OracleIr.words_known(q):
			return false
		if low.begins_with("another "):
			q["other"] = true
		p["choose"] = q
		p["of"] = "CHOSEN"
		return true
	var got := _which(r, low, p)
	p["of"] = int(got.substr(7)) if got.begins_with("TARGET_") else got
	## (nothing here is called "that card" and is ~ itself)
	return got != "" and not (that and got == "SELF")


## "Choose a nonlegendary creature on the battlefield.": picked as it resolves, a slot the next sentences call "that creature".
static func choose_one(r: OracleIr, s: String) -> bool:
	var m := _m("^choose (?:an?|(another)) ((?:non)?[a-z -]*?(?:creature|artifact|enchantment|land|permanent|planeswalker))(?: on the battlefield)$", s)
	if m == null:
		return false
	var q := r._one_query(m.get_string(2))
	if q.is_empty() or not OracleIr.words_known(q):
		return false
	if m.get_string(1) != "":
		q["other"] = true
	r._targets.append({"kind": "PERMANENT", "query": q.duplicate(true), "chosen": true, "optional": true})
	r._effects.append({"kind": "PICK_OBJECT", "params": {"slot": r._targets.size() - 1, "query": q, "who": "CONTROLLER"}})
	return true


## "You may have ~ enter as a copy of any creature card in a graveyard, except it's a Bird in addition to its other types." (CR 614.1c): the
## static's `enter_as_copy` = {query, zone, cond, ...exceptions} (ZoneManager._enter_as_copy), {} when it isn't understood.
static func enters(r: OracleIr, line: String) -> Dictionary:
	if _m("^as ~ enters, you may exile two creature cards from graveyards\\. if you do, it enters as a copy of one of those cards with a number of additional \\+1/\\+1 counters on it equal to the power of the other card\\.?$", line) != null:
		return {"query": {"type": "creature"}, "zone": "GRAVEYARD", "pair": true}
	## "..., and its power and toughness are equal to ~'s power and toughness" (its own)
	var sized := _m("^(.+), and its power and toughness are equal to ~'s power and toughness\\.?$", line)
	if sized != null:
		var kept := enters(r, sized.get_string(1))
		if not kept.is_empty():
			kept["own_size"] = true
		return kept
	line = line.replace(" on the battlefield with mana value less than or equal to the amount of mana spent to cast ~", " with mana value less than or equal to the amount of mana spent to cast ~")
	## "When you do, tap the copied creature and it doesn't untap during its controller's untap step for as long as you control ~." (a trigger of its
	## own, CR 603.12), "If you do, it gains haste until end of turn.": MireEffects.copied
	var then := _m("^(.+)\\. (when you do, tap the copied creature and it doesn't untap during its controller's untap step for as long as you control ~|if you do, it gains haste until end of turn)\\.?$", line)
	if then != null:
		var first := enters(r, then.get_string(1))
		if not first.is_empty():
			first["then"] = "HOLD" if then.get_string(2).to_lower().begins_with("when") else "HASTE"
		return first
	## "You may have ~ enter tapped as a copy of any land on the battlefield."
	if line.contains(" enter tapped as a copy of "):
		var plain := enters(r, line.replace(" enter tapped as a copy of ", " enter as a copy of "))
		if not plain.is_empty():
			plain["tapped"] = true
		return plain
	## "When you do, exile that card." (the card copied, out of its graveyard)
	var gone := _m("^(.+ card in a graveyard.*)\\. when you do, exile that card\\.?$", line)
	if gone != null:
		var plain2 := enters(r, gone.get_string(1))
		if not plain2.is_empty():
			plain2["then"] = "EXILE"
		return plain2
	## "..., except if ~ was embalmed, the token has no mana cost, it's white, and it's a Zombie in addition to its other types."
	if line.contains(", except if ~ was embalmed, the token has "):
		var odd := enters(r, line.replace(", except if ~ was embalmed, the token has ", ", except it has "))
		if not odd.is_empty():
			odd["embalmed_only"] = true
		return odd
	var m := _m("^(if [^,]+, )?you may have ~ enter as a copy of (?:any|an?|(another)) ([^\"]+?)(?:,? except (.+))?$", line)
	if m == null:
		return {}
	var spec := {}
	var what := m.get_string(3).trim_suffix(" on the battlefield")
	var q := {}
	if what.to_lower() == "permanent":
		q = {"permanent": true}
	elif _m("\\bcards?\\b", what) != null:
		var t0 := r._targets.size()
		var slot := card_slot(r, "target " + what)
		if slot != t0:
			r._targets.resize(t0)
			return {}
		q = ((r._targets[slot] as Dictionary).get("query", {}) as Dictionary).duplicate(true)
		r._targets.resize(t0)
		if not str(q.get("zone", "")) in ["GRAVEYARD", "EXILE"]:
			return {}
		spec["zone"] = q["zone"]
		q.erase("zone")
		q.erase("any_owner")
	else:
		var limit := _m("^(.+?) with mana value less than or equal to the amount of mana spent to cast ~$", what)
		q = r._one_query(limit.get_string(1) if limit != null else what)
		if limit != null:
			spec["max_mv"] = {"expr": "MANA_SPENT"}
	if q.is_empty() or not OracleIr.words_known(q):
		return {}
	if m.get_string(2) != "":
		q["other"] = true
	spec["query"] = q
	if m.get_string(1) != "":
		var cond: Variant = r._condition(m.get_string(1).substr(3).trim_suffix(", "))
		if not (cond is Dictionary) or (cond as Dictionary).is_empty() or (cond as Dictionary).has("done"):
			return {}
		spec["cond"] = cond
	var but := m.get_string(4)
	if but == "":
		return spec
	## "it enters with an additional +1/+1 counter on it if it's a creature", "it enters with a shield counter on it if you control that creature"
	var held: Array = []
	var wrx := RegEx.create_from_string("(?i)(?:, and |, | and |^)it enters with an? (?:additional )?(\\S+) counter on it if (it's an? ([a-z]+)|you control that creature)")
	var wm := wrx.search(but)
	while wm != null:
		var one := {"name": wm.get_string(1).to_lower(), "n": 1}
		if wm.get_string(3) != "":
			if not wm.get_string(3).to_lower() in ["creature", "planeswalker", "artifact", "enchantment", "land"]:
				return {}
			one["type"] = wm.get_string(3).to_lower()
		else:
			one["yours"] = true
		held.append(one)
		but = but.substr(0, wm.get_start()) + but.substr(wm.get_end())
		wm = wrx.search(but)
	if not held.is_empty():
		spec["enters_with"] = held
		but = RegEx.create_from_string("(?i)^,? ?(?:and )?").sub(but, "")
		if but == "":
			return spec
	if but.to_lower() == "it has ~'s other abilities":
		spec["own_abilities"] = true
		return spec
	var ex := r._copy_exceptions(but)
	if ex.is_empty() or ex.has("this_ability"):
		return {}
	spec.merge(ex)
	return spec
