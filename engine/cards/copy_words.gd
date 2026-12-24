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


## What one token is a copy of, "" when it isn't understood.
static func _which(r: OracleIr, phrase: String, p: Dictionary) -> String:
	var low := phrase.to_lower().strip_edges()
	if low == "~":
		return "SELF"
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
