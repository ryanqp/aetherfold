extends RefCounted

## Reads "Search your library for ..." told in one or several sentences (CR 701.19) as one SEEK effect (engine/abilities/seek_effects.gd):
## kinds of cards the plain readers don't know ("with the same name as that creature", "a snow permanent card, a legendary card, or a Saga
## card"), what was found shared out over several places, picked by an opponent, or put somewhere else "instead" or "otherwise".
## Asked last: only what OracleIr's own search readers leave unread comes here.
## Preload this file, it has no class name: const SeekWords := preload("res://engine/cards/seek_words.gd").

const ZONES := "(library|library and/or graveyard|library and graveyard|graveyard and library|graveyard and/or library|graveyard, hand,? and/or library|library, graveyard,? and/or hand|hand and/or library)"
const IT := "(?:it|them|that card|those cards|the cards?|both cards|that [a-z]+ card|the [a-z]+ card|the exiled cards?)"
const PLACE := "(into your hand|into your graveyard|onto the battlefield|on top(?: of your library)?|third from the top|into your library)" \
	+ "( tapped)?( under your control| under target player's control)?( attached to (?:it|~|that creature|that player))?( with (?:an? |(\\w+) )?(?:additional )?(\\S+) counters? on (?:it|them))?( in any order)?"
const CUT := "(?i)(?:, then|, and|,| and| then) (?:then )?(?=(?:reveal|put|exile|shuffle|discard)\\b(?! pile))"
const SPOTS := {"into your hand": "HAND", "into your graveyard": "GRAVEYARD", "onto the battlefield": "BATTLEFIELD", "on top": "TOP", "on top of your library": "TOP",
	"third from the top": "THIRD", "into your library": "SHUFFLE"}


static func _m(pattern: String, text: String) -> RegExMatch:
	return OracleIr._match(pattern, text)


const SEARCHES := ["SEARCH", "SEARCH_LIBRARY", "SEEK"]


## Sentences about the card a search before them found: "If it's an instant or sorcery card, put a +1/+1 counter on ~.", "That Dragon gains
## haste until end of turn.", "Then if you control four or more lands, untap that land."
static func sentence(r: OracleIr, s: String) -> bool:
	if s.contains("\"") or _busy > 0:
		return false
	var at := -1
	for i in range(r._effects.size() - 1, -1, -1):
		if str((r._effects[i] as Dictionary)["kind"]) in SEARCHES:
			at = i
			break
	if at < 0:
		return false
	## ("If X is 4 or greater, it gains haste until end of turn. If you search your library this way, shuffle.")
	if _m("^if you search(?:ed)? your library this way, shuffle$", s) != null:
		return true
	var was := _m("^if (?:it's|it was|that card is|that card was) (an? )?(.+?)( card)?, (.+)$", s)
	if was != null and (was.get_string(1) == "") == (was.get_string(3) == ""):
		var kind := _filter(r, was.get_string(2) + " card")
		if kind.is_empty() or kind.has("like"):
			return false
		var e0 := r._effects.size()
		if not r._clause(was.get_string(4)) or r._effects.size() == e0 \
				or r._effects.slice(e0).any(func(fx: Dictionary) -> bool: return (fx["params"] as Dictionary).has("if_cond") or str(fx["kind"]) == "NOTE_UNREAD"):
			return false
		r._gate_effects(e0, {"done": {"expr": "PICKED", "query": kind["filter"]}, "min": 1})
		return true
	## "that land", "that Dragon": what it was looked for as
	var p: Dictionary = (r._effects[at] as Dictionary)["params"]
	var f: Dictionary = p.get("filter", {}) if not p.has("picks") else ((p["picks"] as Array)[0] as Dictionary).get("filter", {})
	var words: Array = [str(f.get("subtype", "")), str(f.get("type", "")), "land" if f.has("basic_land") else "", "permanent"]
	var that := _m("\\bthat ([a-z][a-z'-]+)('s)?\\b", s)
	if that == null or not words.any(func(w: Variant) -> bool: return str(w) != "" and str(w).to_lower() == that.get_string(1).to_lower()) or not r._it_ref().has("moved"):
		return false
	var said := s.substr(0, that.get_start()) + ("its" if that.get_string(2) != "" else "it") + s.substr(that.get_end())
	_busy += 1
	var ok := r._clause(said)
	_busy -= 1
	return ok


static var _busy := 0


## Reads the search that starts at sentences[i] and the sentences that belong to it: how many it took, 0 when it can't.
static func chain(r: OracleIr, sentences: Array, i: int) -> int:
	var s := str(sentences[i])
	## "Sacrifice any number of lands you control, then search your library for up to that many land cards, ..."
	var lead := _m("^((?:sacrifice|exile|discard) [^\"]+?), (?:then )?(search your .+)$", s)
	if lead != null and not s.to_lower().substr(0, lead.get_start(2)).contains("search"):
		var le := r._effects.size()
		var lt := r._targets.size()
		if r._clause(lead.get_string(1)):
			var rest: Array = sentences.duplicate()
			rest[i] = lead.get_string(2)
			if r._clause(lead.get_string(2)):
				return 1
			var n := chain(r, rest, i)
			if n > 0:
				return n
		r._effects.resize(le)
		r._targets.resize(lt)
		return 0
	var m := _m("^(?:then )?(you may )?search your " + ZONES + " for (.+)$", s)
	if m == null or s.contains("\""):
		return 0
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	var links := r._pay_links
	var p := {"zones": []}
	for z in ["library", "graveyard", "hand"]:
		if m.get_string(2).to_lower().contains(z):
			(p["zones"] as Array).append(z.to_upper())
	if m.get_string(2).contains("and/or"):
		p["and_or"] = true
	var used := _whole(r, m.get_string(3), sentences, i, p)
	if used == 0:
		r._effects.resize(e0)
		r._targets.resize(t0)
		r._pay_links = links
		return 0
	var after: Array = p.get("after", [])
	p.erase("after")
	var e1 := r._effects.size()
	if p.has("onto"):
		p["onto"] = _on_what(r, str(p["onto"]))
		if (p["onto"] as Dictionary).is_empty():
			r._effects.resize(e0)
			r._targets.resize(t0)
			return 0
	r._effects.append({"kind": "SEEK", "params": p})
	for more in after:
		var had: Variant = r._x_override
		var text := str(more)
		if text.to_lower().begins_with("create that many "):
			text = "create x " + text.substr(17)
			r._x_override = {"expr": "PICKED"}
		var did := r._clause(text)
		r._x_override = had
		if not did:
			r._effects.resize(e0)
			r._targets.resize(t0)
			r._pay_links = links
			return 0
	if m.get_string(1) != "":
		r._wrap_may(e1, s.substr(s.to_lower().find("search")))
	return used


static func _whole(r: OracleIr, body: String, sentences: Array, i: int, p: Dictionary) -> int:
	## "Search your library for a Plains card, an Island card, and a Mountain card. Reveal those cards, ..."
	var cut := RegEx.create_from_string(CUT).search(body)
	var kinds := body if cut == null else body.substr(0, cut.get_start())
	if not _kinds(r, kinds, p):
		return 0
	var parts: Array = []
	if cut != null and not _acts(r, body.substr(cut.get_end()), p, parts):
		return 0
	var used := 1
	while i + used < sentences.size():
		var next := str(sentences[i + used])
		if not _follow(r, next, p, parts):
			break
		used += 1
	## (every card found has to go somewhere)
	if parts.is_empty() or not str((parts[-1] as Dictionary)["n"]) in ["ALL", "REST"] and not _covers(p, parts):
		return 0
	if parts.any(func(d: Dictionary) -> bool: return str(d["n"]) == "CHOSEN") != p.has("opp"):
		return 0
	p["parts"] = parts
	return used


## "Put one onto the battlefield and the other into your hand" of exactly as many as were found
static func _covers(p: Dictionary, parts: Array) -> bool:
	var most := 0
	for pick in p["picks"]:
		if not (pick as Dictionary).get("n") is int:
			return false
		most += int(pick["n"])
	var placed := 0
	for d in parts:
		if str(d["n"]) == "CHOSEN":
			placed += int((p.get("opp", {}) as Dictionary).get("n", 0))
		elif d["n"] is int:
			placed += int(d["n"])
	return placed >= most


# --- What is done with the cards ----------------------------------------------------------------------------------------------------------------

static func _acts(r: OracleIr, text: String, p: Dictionary, parts: Array) -> bool:
	for raw in RegEx.create_from_string(CUT).sub(text, "\u0001", true).split("\u0001"):
		if not _act(r, str(raw).strip_edges().trim_suffix("."), p, parts):
			return false
	return true


static func _act(r: OracleIr, a: String, p: Dictionary, parts: Array) -> bool:
	if a.to_lower().begins_with("then "):
		a = a.substr(5)
	if _m("^(?:reveal|show) " + IT + "$", a) != null:
		p["reveal"] = true
		return true
	if _m("^(?:then )?shuffle(?: your library| the rest into your library)?$", a) != null or _m("^if you search(?:ed)? your library this way, shuffle$", a) != null:
		return true
	if parts.is_empty():
		var ex := _m("^exile " + IT + "( face down)?$", a)
		if ex != null:
			var d := {"n": "ALL", "to": "EXILE"}
			if ex.get_string(1) != "":
				d["face_down"] = true
			parts.append(d)
			return true
		var some := _m("^put (one|two|three|up to one)(?: of (?:them|those cards))? " + PLACE + ",? and (?:put )?(?:the (?:other|rest|others)) " + PLACE + "$", a)
		if some != null:
			var first := _part(r, some, 1, int(OracleIr._num(some.get_string(1))), p)
			var rest := _part(r, some, 9, "REST", p)
			if first.is_empty() or rest.is_empty() or some.get_string(1).begins_with("up"):
				return false
			parts.append(first)
			parts.append(rest)
			return true
		## (after "an opponent chooses two of those cards")
		var chosen := _m("^(?:put|shuffle) (?:the chosen cards?|that card) " + PLACE + ",? and (?:put )?(?:the (?:other|rest|others)) " + PLACE + "$", a)
		if chosen != null and p.has("opp"):
			var c1 := _part(r, chosen, 0, "CHOSEN", p)
			var c2 := _part(r, chosen, 8, "REST", p)
			if c1.is_empty() or c2.is_empty():
				return false
			parts.append(c1)
			parts.append(c2)
			return true
		var all := _m("^put " + IT + " " + PLACE + "$", a)
		if all != null and not p.has("opp"):
			var d2 := _part(r, all, 0, "ALL", p)
			if d2.is_empty():
				return false
			## ("exile up to one target creature you own, then search your library for a basic land card. Put both cards onto the battlefield")
			if a.to_lower().contains(" both cards ") and (p["picks"] as Array).size() == 1 and str(((p["picks"] as Array)[0] as Dictionary).get("n", 1)) == "1":
				var ahead: Dictionary = r._effects[-1] if not r._effects.is_empty() else {}
				if str(ahead.get("kind", "")) != "MOVE_ZONE" or str((ahead["params"] as Dictionary).get("to", "")) != "EXILE":
					return false
				p["also"] = true
			parts.append(d2)
			return true
		return false
	if _m("^discard (?:a card|three cards) at random$|^create that many ", a) != null:
		(p.get_or_add("after", []) as Array).append(a)
		return true
	return false


## The place named in groups at+1 .. at+8 of a PLACE match.
static func _part(r: OracleIr, m: RegExMatch, at: int, n: Variant, p: Dictionary) -> Dictionary:
	var out := {"n": n, "to": SPOTS[m.get_string(at + 1).to_lower()]}
	var field: bool = out["to"] == "BATTLEFIELD"
	if not field and (m.get_string(at + 2) + m.get_string(at + 3) + m.get_string(at + 4) + m.get_string(at + 5)) != "":
		return {}
	if m.get_string(at + 2) != "":
		out["tapped"] = true
	if m.get_string(at + 3).contains("target player"):
		out["under"] = "TARGET_%d" % r._target("target player")
	if m.get_string(at + 4) != "":
		p["onto"] = m.get_string(at + 4).strip_edges().trim_prefix("attached to ")
	if m.get_string(at + 5) != "":
		var many := m.get_string(at + 6).to_lower()
		var much: Variant = 1 if many in ["", "an", "a", "additional"] else ({"expr": "X"} if many == "x" else OracleIr._num(many))
		if many == "x" and r._x_override != null:
			much = r._x_override
		if much is int and int(much) <= 0:
			return {}
		out["counters"] = {m.get_string(at + 7).to_lower(): much}
	return out


static func _on_what(r: OracleIr, who: String) -> Dictionary:
	if who == "~":
		return {"self": true}
	if who == "that player":
		return {}
	var ref: Dictionary = r._it_ref()
	return ref if not ref.has("moved") and not ref.has("created") else {}


## A sentence after the search that still belongs to it.
static func _follow(r: OracleIr, raw: String, p: Dictionary, parts: Array) -> bool:
	var s := raw.strip_edges().trim_suffix(".")
	if s.to_lower().begins_with("then "):
		s = s.substr(5)
	if _m("^if you search(?:ed)? your library this way, shuffle$", s) != null:
		return true
	## ("search for exactly two cards. If you do, reveal those cards.": finding none does nothing anyway)
	if p.has("exactly") and s.to_lower().begins_with("if you do, "):
		s = s.substr(11)
	if s.to_lower().contains("reveal "):
		p["reveal"] = true
	## "If ~ was kicked, search your library for two basic land cards instead of one.", "If evidence was collected, instead search your library
	## for a creature or land card."
	var more := _m("^if (.+?), (?:instead )?search your library for (.+?)(?: instead(?: of .+)?)?$", s)
	if more != null and (p["picks"] as Array).size() == 1 and _m("\\binstead\\b", s) != null:
		var alt := {}
		var what := more.get_string(2)
		var cut := RegEx.create_from_string(CUT).search(what)
		if cut != null:
			var same: Array = []
			if not _acts(r, what.substr(cut.get_end()), alt, same) or str(same) != str(parts):
				return false
			what = what.substr(0, cut.get_start())
		var need: Dictionary = r._condition(more.get_string(1))
		if need.is_empty() or not _kinds(r, what, alt) or alt.has("different") != p.has("different"):
			return false
		(p.get_or_add("picks_if", []) as Array).append({"cond": need, "picks": alt["picks"]})
		return true
	if parts.is_empty() and not p.has("opp"):
		var opp := _m("^(target opponent|an opponent) chooses (one|two|three)(?: of (?:those cards|them))?$", s)
		if opp != null:
			p["opp"] = {"n": OracleIr._num(opp.get_string(2)), "who": "EACH_OPPONENT" if opp.get_string(1).to_lower() == "an opponent" else "TARGET_%d" % r._target("target opponent")}
			return true
		var dice := _m("^choose (one|two) of them at random$", s)
		if dice != null:
			p["opp"] = {"n": OracleIr._num(dice.get_string(1)), "random": true}
			return true
	var no := _m("^(?:otherwise|if you don't(?: put (?:it|that card|the card) onto the battlefield)?), (?:reveal " + IT + " and )?(put " + IT + " .+)$", s)
	if no != null and parts.is_empty() and p.has("else_to"):
		return _acts(r, no.get_string(1), p, parts)
	## "If an opponent controls more lands than you, put it onto the battlefield tapped.", "... instead", "You may put that card ... if ..."
	var lead := _m("^if (.+?), (you may )?put " + IT + " " + PLACE + "( instead(?: of putting (?:it|them) into your hand)?)?$", s)
	if lead != null and (lead.get_string(11) != "") == (not parts.is_empty()):
		return _other(r, p, lead.get_string(1), lead.get_string(2) != "", _part(r, lead, 2, "ALL", p))
	var trail := _m("^(you may )?put " + IT + " " + PLACE + " if (.+)$", s)
	if trail != null and parts.is_empty():
		return _other(r, p, trail.get_string(10), trail.get_string(1) != "", _part(r, trail, 1, "ALL", p))
	if _m("^(?:reveal|put|shuffle|exile)\\b", s) == null:
		return false
	var had := [parts.duplicate(true), p.duplicate(true)]
	if _acts(r, s, p, parts):
		return true
	parts.clear()
	parts.append_array(had[0])
	p.clear()
	p.merge(had[1])
	return false


## (one more place it may go to, when `text` is so)
static func _other(r: OracleIr, p: Dictionary, text: String, may: bool, part: Dictionary) -> bool:
	if part.is_empty():
		return false
	var one := {"part": part}
	if may:
		one["may"] = true
	var t := text.strip_edges()
	var of_card := _m("^(?:it's|that card is|it is) (an? .+?)(?: card)?$", t)
	var named := _m("^you reveal (a card named .+?) this way$", t)
	var worth := _m("^(?:its|that card's) (mana value|power|toughness) is (.+)$", t)
	if of_card != null:
		var kind := _filter(r, of_card.get_string(1).trim_prefix("an ").trim_prefix("a ") + " card")
		if kind.is_empty() or kind.has("like"):
			return false
		one["filter"] = kind["filter"]
	elif named != null:
		var card := _filter(r, named.get_string(1).trim_prefix("a "))
		if card.is_empty():
			return false
		one["filter"] = card["filter"]
	elif worth != null:
		var mv := _filter(r, "card with %s %s" % [worth.get_string(1), worth.get_string(2)])
		if mv.is_empty():
			return false
		one["filter"] = mv["filter"]
	else:
		var cond: Dictionary = r._condition(t)
		if cond.is_empty() or JSON.stringify(cond).contains("of_moved"):
			return false
		one["cond"] = cond
	(p.get_or_add("else_to", []) as Array).append(one)
	return true


# --- What is looked for -----------------------------------------------------------------------------------------------------------------------

static func _kinds(r: OracleIr, text: String, p: Dictionary) -> bool:
	var t := text.strip_edges()
	var x: Variant = r._x_override
	var wx := _m("^(.+?), where x is (.+)$", t)
	if wx != null:
		x = r._amount_phrase(wx.get_string(2))
		if not (x is Dictionary) or not OracleIr.words_known(x):
			return false
		t = wx.get_string(1)
	var each := _m("^a land card of each basic land type$", t)
	if each != null:
		p["picks"] = ["Plains", "Island", "Swamp", "Mountain", "Forest"].map(func(k: String) -> Dictionary: return {"n": 1, "filter": {"type": "land", "subtype": k}})
		return true
	var diff := _m("^(.+?)(?: (?:with|that (?:each )?have) different (names|powers))((?: that each have .+)?)$", t)
	if diff != null:
		p["different"] = diff.get_string(2).to_lower().trim_suffix("s")
		t = diff.get_string(1) + diff.get_string(3)
	var exactly := _m("^exactly (\\w+) (.+)$", t)
	if exactly != null:
		p["exactly"] = OracleIr._num(exactly.get_string(1))
		t = exactly.get_string(1) + " " + exactly.get_string(2)
	## "a Forest card and a Plains card": one of each
	var list: Array = []
	## ("a card named Magnifying Glass and/or a card named Thinking Cap": up to one of each)
	if _m("^an? .*\\bcard\\b.* and/or an? .*\\bcard\\b", t) != null and _m("\\bcards\\b| or an? ", t) == null:
		t = t.replace(" and/or ", " and ")
	if _m("\\bcards? or (?:an? )?|\\bcards? and/or ", t) == null and _m(",? or an? [^,]*\\bcard", t) == null:
		var pieces := RegEx.create_from_string("(?i),? and (?=an? [^,]*\\bcard)|, (?=an? [^,]*\\bcard)").sub(t, "\u0001", true).split("\u0001")
		for piece in pieces:
			var one := _pick(r, str(piece).strip_edges(), x)
			if one.is_empty():
				return false
			list.append(one)
	else:
		var any := _pick(r, t, x)
		if any.is_empty():
			return false
		list.append(any)
	p["picks"] = list
	return true


static func _pick(r: OracleIr, text: String, said: Variant) -> Dictionary:
	## (X a permanent was cast with counts as it enters)
	var x: Variant = said
	if x == null and (r._is_spell or r._no_event or (r._self_it and r._event_on == "ENTERS_BATTLEFIELD")):
		x = {"expr": "X"}
	var m := _m("^(any number of|up to (?:that many|\\w+)|an?|one|two|three|four|five|six|seven|eight|nine|ten|x|any) (.*\\bcards?\\b.*)$", text)
	if m == null:
		return {}
	var cnt := m.get_string(1).to_lower()
	var out := {}
	if cnt.begins_with("up to "):
		out["up_to"] = true
		cnt = cnt.substr(6)
	if cnt == "any number of":
		out["any"] = true
	elif cnt == "that many":
		var many: Variant = _that_many(r)
		if many == null:
			return {}
		out["n"] = many
	elif cnt == "x":
		if x == null:
			return {}
		out["n"] = x
	else:
		out["n"] = 1 if cnt == "any" else int(OracleIr._num(cnt))
		if int(out["n"]) <= 0:
			return {}
	var f := _filter(r, m.get_string(2), x)
	if f.is_empty():
		return {}
	out.merge(f)
	return out


## "Discard any number of cards. Search your library for up to that many ...": what the effect before did
static func _that_many(r: OracleIr) -> Variant:
	var key: String = OracleIr.MoreWords.tally_key(r, "")
	return {"expr": "TALLY", "key": key} if key != "" else r._that_much()


## "basic land card", "snow permanent card, a legendary card, or a Saga card", "creature card with the same name as that creature"
## -> {filter, like?, total_mv?}; {} when it isn't understood. A filter of nothing ("a card") is {filter: {}}.
static func _filter(r: OracleIr, text: String, x: Variant = null) -> Dictionary:
	var t := text.strip_edges()
	## (a name may have "~" in it: "Hammer of Nazahn")
	if t.contains(" named ") and not t.ends_with(" named ~"):
		t = t.replace("~", OracleIr.own_name)
	var pieces := RegEx.create_from_string("(?i),? (?:or|and/or) (?:an? )?(?=[^,]*\\bcards?\\b)|, (?:an? )?(?=[^,]*\\bcards?\\b)").sub(t, "\u0001", true).split("\u0001")
	var several: Array = []
	for piece in pieces:
		## ("instant or sorcery card": one kind)
		if not several.is_empty() and _m("\\bcards?\\b", str(several[-1])) == null:
			several[-1] = "%s or %s" % [several[-1], piece]
		else:
			several.append(str(piece))
	if several.size() > 1:
		var any: Array = []
		for piece in several:
			var one := _filter(r, str(piece), x) if _m("\\bcards?\\b", str(piece)) != null else {}
			if one.is_empty() or one.has("like") or one.has("total_mv") or (one["filter"] as Dictionary).is_empty():
				return {}
			any.append(one["filter"])
		return {"filter": {"any": any}}
	var out := {}
	var f := {}
	var like: Array = []
	for guard in 6:
		var was := t
		t = RegEx.create_from_string("(?i)(mana value (?:less than or equal to|equal to|less than) that) (?:aura|equipment|creature|artifact|permanent|spell)$").sub(t, "$1 permanent's mana value")
		var m := _m("^(.*\\bcards?\\b.*?) not named (~|[^,]+)$", t)
		if m != null:
			f["not_name"] = r.own_full.to_lower() if m.get_string(2) == "~" else m.get_string(2).to_lower()
			t = m.get_string(1)
			continue
		m = _m("^(.*\\bcards?\\b.*?) (?:with a basic land type|that (?:each )?ha(?:s|ve) a basic land type)$", t)
		if m != null:
			f["subtype_any"] = ["Plains", "Island", "Swamp", "Mountain", "Forest"]
			t = m.get_string(1)
			continue
		m = _m("^(.*\\bcards?\\b.*?) with no abilities$", t)
		if m != null:
			f["no_abilities"] = true
			t = m.get_string(1)
			continue
		m = _m("^(.*\\bcards?\\b.*?) with enchant creature$", t)
		if m != null:
			f["enchant"] = "creature"
			t = m.get_string(1)
			continue
		m = _m("^(.*\\bcards?\\b.*?) with mana cost ((?:\\{\\w+\\})+)(?: or ((?:\\{\\w+\\})+))?$", t)
		if m != null:
			f["cost_any"] = [m.get_string(2).to_upper()] + ([m.get_string(3).to_upper()] if m.get_string(3) != "" else [])
			t = m.get_string(1)
			continue
		m = _m("^(.*\\bcards?\\b.*?) with total mana value (\\d+|x) or less$", t)
		if m != null:
			out["total_mv"] = int(m.get_string(2)) if m.get_string(2) != "x" else (x if x != null else {"expr": "X"})
			t = m.get_string(1)
			continue
		m = _m("^(.*\\bcards?\\b)(.*?) that (?:each )?ha(?:s|ve) mana value (.+)$", t)
		if m != null:
			t = m.get_string(1) + " with mana value " + m.get_string(3) + m.get_string(2)
			continue
		m = _like(r, t, like)
		if m != null:
			t = m.get_string(1)
			continue
		## "with deathtouch, hexproof, reach, or trample", "with flash"
		m = _m("^(.*\\bcards?\\b.*?) with ([a-z ,-]+)$", t)
		if m != null and not m.get_string(2).begins_with("mana value") and not m.get_string(2).begins_with("power") and not m.get_string(2).begins_with("toughness"):
			var words: Array = []
			for w in RegEx.create_from_string(",? or |, ").sub(m.get_string(2).to_lower(), "\u0001", true).split("\u0001"):
				if not KeywordDb.KEYWORDS.has(str(w)):
					return {}
				words.append(str(w))
			f.merge({"keyword": _cap(words[0])} if words.size() == 1 else {"any": words.map(func(w2: String) -> Dictionary: return {"keyword": _cap(w2)})})
			t = m.get_string(1)
			continue
		if t == was:
			break
	if not like.is_empty():
		out["like"] = like
	var base := {}
	if not t.to_lower() in ["card", "cards"]:
		var one: Dictionary = r._search_kind("a " + _singular(t), x)
		if one.is_empty():
			return {}
		base = one["filter"]
		if base.is_empty():
			return {}
	for k in base:
		if f.has(k):
			return {}
	f.merge(base)
	if not OracleIr.words_known(f):
		return {}
	out["filter"] = f
	return out


static func _singular(t: String) -> String:
	return RegEx.create_from_string("(?i)\\bcards\\b").sub(t, "card")


static func _cap(w: String) -> String:
	return w.substr(0, 1).to_upper() + w.substr(1)


## "with the same name as that creature", "that shares a color with ~", "that doesn't have the same name as a Room you control" -> appended to
## `like`; the match without it in group 1, or null.
static func _like(r: OracleIr, t: String, like: Array) -> RegExMatch:
	var same := _m("^(.*\\bcards?\\b.*?) with the same total power and toughness$", t)
	if same != null and r._other_it:
		like.append({"what": "total", "of": {"trigger": true}})
		return same
	var m := _m("^(.*\\bcards?\\b.*?) (?:and )?(?:with (?:the same (name|mana value|total power and toughness) as)|with a (different name) than|that (?:shares a (color|creature type|land type) with|(doesn't have the same name) as|(doesn't share a land type) with|(could enchant))) (.+)$", t)
	if m == null:
		return null
	var one := {}
	if m.get_string(2) != "":
		one["what"] = {"name": "name", "mana value": "mana value"}.get(m.get_string(2).to_lower(), "total")
	elif m.get_string(3) != "" or m.get_string(5) != "":
		one = {"what": "name", "not": true}
	elif m.get_string(4) != "":
		one["what"] = m.get_string(4).to_lower()
	elif m.get_string(6) != "":
		one = {"what": "land type", "not": true}
	else:
		one["what"] = "enchants"
	var of := _whose(r, m.get_string(8))
	if of.is_empty():
		return null
	one["of"] = of
	like.append(one)
	return m


static func _whose(r: OracleIr, text: String) -> Dictionary:
	var t := text.to_lower().strip_edges()
	if t in ["~", "this planeswalker", "this creature"]:
		return {"self": true}
	if _m("^(?:up to one )?(?:another |other )?target ", t) != null:
		var slot: int = r._target(text)
		return {"target": slot} if slot >= 0 else {}
	if t in ["it", "that creature", "that permanent", "that card", "that spell", "that land"]:
		var key: String = OracleIr.MoreWords.tally_key(r, "")
		if t == "that card" and key != "":
			return {"tally": key}
		if t == "that spell":
			return {"trigger": true} if r._spell_trigger else {}
		var ref: Dictionary = r._it_ref()
		if ref.has("target"):
			return {"target": ref["target"]}
		if ref.has("trigger_object") and t != "that card":
			return {"trigger": true}
		return {"self": true} if ref.has("self") and t == "it" else ({"trigger": true} if r._other_it and t != "that card" else {})
	## "a card in your graveyard", "another creature you control", "each Aura you control"
	var yard := _m("^(?:an?|each|any) (?:(.+?) )?card in your graveyard$", t)
	if yard != null:
		var f: Variant = r._card_filter(yard.get_string(1)) if yard.get_string(1) != "" else {}
		if not (f is Dictionary) or (yard.get_string(1) != "" and (f as Dictionary).is_empty()):
			return {}
		(f as Dictionary)["zone"] = "GRAVEYARD"
		return {"each": f}
	var some := _m("^(?:an?|each|any) (.+)$", text)
	if some != null or t.begins_with("another "):
		var q: Dictionary = r._event_subject(some.get_string(1) if some != null else text.substr(8), false)
		if q.is_empty() or not OracleIr.words_known(q):
			return {}
		if t.begins_with("another "):
			q["other"] = true
		return {"each": q}
	return {}
