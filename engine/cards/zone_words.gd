extends RefCounted
## Reads what lets a player play cards from their graveyard or off the top of their library, with what limits it and what comes with it, as
## a ZoneCasts permission:
##   "Once during each of your turns, you may cast a permanent spell with mana value 2 or less from your graveyard."
##   "You may cast spells from the top of your library by removing a counter from a creature you control in addition to paying their other costs."
##   "During your turn, you may cast creature spells with power or toughness 1 or less from your graveyard. If you cast a spell this way, that
##   creature enters with a finality counter on it."
##   "Until end of turn, you may play lands and cast spells from your graveyard." (sentence: an effect, ZONE_PLAY)
## No class_name: preload it (ZoneWords).

## "... from among cards in your graveyard that were put there from your library this turn": what the card had to have happen to it
const THERE := {"that were put there from your library this turn": "LIBRARY", "that were put there from anywhere other than the battlefield this turn": "NOT_BATTLEFIELD",
	"that were milled this turn": "MILLED", "you've surveilled this turn": "SURVEILLED"}


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


## The static ability a whole line makes, {} when any of it isn't understood.
static func line(text: String) -> Dictionary:
	var parts := sentences(text)
	var priced := other_price(str(parts[0])) if parts.size() == 1 else {}
	if not priced.is_empty():
		return OracleIr._st({"scope": "NONE", "zone_play": priced})
	if parts.is_empty() or _m(" (?:from the top of your library|(?:from|in) your graveyard)\\b", str(parts[0])) == null:
		return {}
	var first := RegEx.create_from_string("(?i)^you may look at the top card of your library any time, and (?=you may )").sub(str(parts[0]), "")
	var spec := permit(first)
	if spec.is_empty():
		return {}
	for i in range(1, parts.size()):
		if not rider(str(parts[i]), spec):
			return {}
	var st := {"scope": "NONE"}
	if spec.has("condition"):
		st["condition"] = spec["condition"]
		spec.erase("condition")
	st["zone_play"] = spec
	return OracleIr._st(st)


## One sentence of a spell or ability: the permission itself, for this turn, or what a permission just given comes with.
static func sentence(r: OracleIr, s: String) -> bool:
	## "If you haven't cast it, return it to its owner's hand", "if any of those cards remain exiled, put them into your graveyard, then ...":
	## what is still in exile of the cards this exiled
	var rest := _m("^if (?:you haven't (?:cast|played) (?:it|the card|that card|them)|any of those cards remain exiled|(?:it|that card|the card) (?:is still|remains) exiled), (?:return|put) (?:it|them|that card|those cards) "
			+ "(?:to|into|on) (?:(?:its owner's|their owners'|your) (hand|graveyard)s?|the bottom of (?:your|its owner's|their owners') librar(?:y|ies)(?: in (?:any|a random) order)?)(?:, then (.+))?$", s)
	if rest != null:
		if r._exiled_at() < 0:
			return false
		r._effects.append({"kind": "EXILED_REST", "params": {"cards": "ALL", "to": "BOTTOM" if rest.get_string(1) == "" else rest.get_string(1).to_upper()}})
		return rest.get_string(2) == "" or r._clause(rest.get_string(2))
	if not r._effects.is_empty() and str((r._effects[-1] as Dictionary)["kind"]) == "ZONE_PLAY":
		return rider(s, ((r._effects[-1] as Dictionary)["params"] as Dictionary)["spec"])
	## "You may play target snow permanent card from your graveyard this turn."
	var one := _m("^you may (?:play|cast) (target .+ card) from your graveyard this turn$", s)
	if one != null:
		var cards: Variant = OracleIr.new()._card_filter(one.get_string(1).substr(7).trim_suffix(" card"))
		if not (cards is Dictionary) or (cards as Dictionary).is_empty() or not OracleIr.words_known(cards):
			return false
		var slot := r._add_target("CARD_IN_ZONE", _with(cards, {"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER"}))
		r._effects.append({"kind": "ZONE_PLAY", "params": {"spec": {"zone": "GRAVEYARD", "lands": {}, "spells": [{}]}, "who": "CONTROLLER", "target": slot}})
		return true
	## 'Until end of turn, each legendary card in your graveyard gains "You may play ~ from your graveyard."': the ones there now
	var each := _m("^until end of turn, each (.+?) card in your graveyard gains \"you may play ~ from your graveyard\\.?\"$", s)
	if each != null:
		var land: Variant = OracleIr.new()._card_filter(each.get_string(1) + " land")
		var kinds := spells(each.get_string(1).to_lower() + " spell")
		if not (land is Dictionary) or not OracleIr.words_known(land) or kinds.is_empty():
			return false
		r._effects.append({"kind": "ZONE_PLAY", "params": {"spec": {"zone": "GRAVEYARD", "lands": land, "spells": kinds}, "who": "CONTROLLER", "now": true}})
		return true
	var m := _m("^(?:until end of turn, |this turn, )(you may .+)$", s)
	var said := m.get_string(1) if m != null else ""
	if m == null:
		m = _m("^(you may .+) this turn(, and if .+)?$", s)
		if m == null:
			return false
		said = m.get_string(1)
		## ("..., and if a card would be put into your graveyard from anywhere this turn, exile it instead")
		if m.get_string(2) != "":
			if not sentence(r, said + " this turn"):
				return false
			return r._clause(m.get_string(2).trim_prefix(", and ").left(1).to_upper() + m.get_string(2).trim_prefix(", and ").substr(1))
	said = RegEx.create_from_string("(?i)^you may look at the top card of your library any time,? and (?=you may )").sub(said, "")
	var spec := permit(said)
	if spec.is_empty():
		spec = other_price(said)
	if spec.is_empty() or spec.has("condition") or bool(spec.get("my_turn", false)):
		return false
	r._effects.append({"kind": "ZONE_PLAY", "params": {"spec": spec, "who": "CONTROLLER"}})
	return true


## Another way to pay for what you could cast anyway (CR 118.9): "You may cast spells from your hand without paying their mana costs."
## (Omniscience), "You may pay {W}{U}{B}{R}{G} rather than pay the mana cost for spells you cast." (Fist of Suns), "Once each turn, you may pay {0}
## rather than pay the mana cost for a spell you cast with mana value X or less, where X is the number of time counters on ~." (As Foretold)
static func other_price(text: String) -> Dictionary:
	var s := text.strip_edges().trim_suffix(".")
	var lead := "^(once during each of your turns, |once each turn, |during your turn, )?you may "
	var most := " with mana value less than or equal to "
	var free := _m(lead + "cast (an? )?((?:[a-z, -]+ )?spells?)(?:" + most + "([^,]+?))?( from your hand(?: or the top of your library)?)?(?:" + most + "([^,]+?))? without paying (?:its|their) mana costs?$", s)
	var out := {}
	var kinds := ""
	var cap := ""
	var one := false
	if free != null:
		out["zone"] = "CAST" if free.get_string(5) == "" else ("HAND" if free.get_string(5).to_lower() == " from your hand" else "HAND_TOP")
		out["free"] = true
		kinds = free.get_string(3)
		cap = free.get_string(4) + free.get_string(6)
		one = free.get_string(2) != ""
	else:
		var paid := _m(lead + "(pay ((?:\\{[0-9wubrgcx]+\\})+)|pay [a-z]+ \\{e\\}|collect evidence \\d+) rather than pay the mana cost for (an? )?((?:[a-z, -]+ )?spells?) you cast( from exile| from your hand)?( with mana value x or less)?(?:, where x is (.+))?$", s)
		if paid == null:
			return {}
		out["zone"] = {"": "CAST", " from exile": "EXILE", " from your hand": "HAND"}[paid.get_string(6).to_lower()]
		if paid.get_string(3) == "":
			var parts: Array = KeywordRules.OwnCasts.CastCosts.read_paid(paid.get_string(2).to_lower())
			if parts.is_empty():
				return {}
			out.merge({"parts": parts, "text": paid.get_string(2).to_lower(), "instead": true})
		elif paid.get_string(3).to_upper() == "{X}":
			if paid.get_string(7) != "" or paid.get_string(8).to_lower() != "that spell's mana value":
				return {}
			out["mana"] = "MV"
		elif paid.get_string(3).to_upper().contains("X"):
			return {}
		else:
			out["mana"] = paid.get_string(3).to_upper()
		if paid.get_string(7) != "":
			cap = paid.get_string(8)
			if cap == "":
				return {}
		elif paid.get_string(8) != "" and str(out.get("mana", "")) != "MV":
			return {}
		kinds = paid.get_string(5)
		one = paid.get_string(4) != ""
	var first := _m(lead, s).get_string(1).to_lower()
	## ("you may cast a spell from your hand without paying its mana cost", with no "once each turn": one spell, right now)
	if one != first.begins_with("once"):
		return {}
	if one:
		out["once"] = true
	if first != "" and first != "once each turn, ":
		out["my_turn"] = true
	out["spells"] = spells(kinds.strip_edges().to_lower())
	if (out["spells"] as Array).is_empty():
		return {}
	if cap != "":
		var r := OracleIr.new()
		r._self_it = true
		var n: Variant = r._amount_phrase(cap)
		if not (n is Dictionary) or not OracleIr.words_known(n) or not r._targets.is_empty():
			return {}
		out["mv_most"] = n
	return out


## The sentences of a line; what's in quotes stays whole.
static func sentences(text: String) -> Array:
	var out: Array = []
	var at := 0
	var quoted := false
	for i in text.length():
		if text[i] == "\"":
			quoted = not quoted
			if not quoted and i > 0 and text[i - 1] == "." and (i + 1 >= text.length() or text[i + 1] == " "):
				out.append(text.substr(at, i + 1 - at).strip_edges())
				at = i + 1
		elif text[i] == "." and not quoted and (i + 1 >= text.length() or text[i + 1] == " "):
			out.append(text.substr(at, i - at).strip_edges())
			at = i + 1
	if text.substr(at).strip_edges() != "":
		out.append(text.substr(at).strip_edges())
	return out.filter(func(p: String) -> bool: return p != "")


## Trigger lines said another way: "Whenever one or more creatures you control enter, if one or more of them entered from a graveyard or was cast
## from a graveyard, ..." (only those count), "Whenever you cast a spell, if it's the second creature spell you cast this turn, ..." (your second
## creature spell each turn), "Whenever you cast a Dragon creature spell, it gains "When ~ dies, exile it."" (what the permanent it becomes has).
static func reworded(def: CardDefinition, line_: String) -> Array:
	var m := _m("^(whenever one or more .+? enter), if one or more of them entered from (a graveyard|exile)(?: or (?:was|were) cast from (?:a graveyard|exile))?, (.+)$", line_)
	if m != null:
		var out := OracleIr.new()._read_line(def, "%s, %s" % [m.get_string(1), m.get_string(3)])
		if out.size() != 1 or not (out[0] as Dictionary).has("trigger"):
			return []
		var trig: Dictionary = out[0]["trigger"]
		if not trig.has("filter") or str(trig["on"]) != "ENTERS_BATTLEFIELD":
			return []
		(trig["filter"] as Dictionary)["entered_from"] = "GRAVEYARD" if m.get_string(2) == "a graveyard" else "EXILE"
		return out
	## "Whenever a player plays a land or casts a spell, if it shares a card type with the exiled card, ~ deals 2 damage to that player."
	m = _m("^(whenever (?:you play a land or cast a spell|(?:a player|an opponent) plays a land or casts a spell)), if it shares a card type with the exiled card, (.+)$", line_)
	if m != null:
		var alike: Array = []
		for how in [["you play a land or cast a spell", "you play a land", "you cast a spell"], ["a player plays a land or casts a spell", "a player plays a land", "a player casts a spell"],
				["an opponent plays a land or casts a spell", "an opponent plays a land", "an opponent casts a spell"]]:
			if m.get_string(1).to_lower() != "whenever " + str(how[0]):
				continue
			for k in 2:
				var each := OracleIr.new()._read_line(def, "Whenever %s, %s" % [how[k + 1], m.get_string(2)])
				if each.size() != 1 or not (each[0] as Dictionary).has("trigger"):
					return []
				var tr: Dictionary = each[0]["trigger"]
				tr["filter"] = (tr.get("filter", {}) as Dictionary).duplicate(true)
				if str(tr["on"]) == "SPELL_CAST":
					(tr["filter"] as Dictionary)["query"] = {"type_of_exiled": true}
				else:
					(tr["filter"] as Dictionary)["type_of_exiled"] = true
				alike.append(each[0])
		return alike
	## "Whenever you cycle ~ or cycle another card while ~ is on the battlefield, ...": two events, seen from two places
	m = _m("^whenever you cycle ~ or (?:cycle )?another card(?: while ~ is on the battlefield)?, (.+)$", line_)
	if m != null:
		var both: Array = []
		for start in ["When you cycle ~", "Whenever you cycle another card"]:
			var half := OracleIr.new()._read_line(def, "%s, %s" % [start, m.get_string(1)])
			if half.size() != 1 or not (half[0] as Dictionary).has("trigger"):
				return []
			both.append(half[0])
		return both
	m = _m("^whenever you cast a spell, if it's the (first|second|third) (.*?)spell you(?:'ve)? cast this turn, (.+)$", line_)
	if m != null:
		return OracleIr.new()._read_line(def, "Whenever you cast your %s %sspell each turn, %s" % [m.get_string(1), m.get_string(2), m.get_string(3)])
	m = _m("^(whenever you cast an? [^,]*?(?:creature|artifact|enchantment|permanent|planeswalker|aura|equipment) spell[^,]*), (?:it|that spell|that creature|that artifact) (gains \".+\")$", line_)
	if m != null:
		var given := {}
		if not _comes(m.get_string(2), given):
			return []
		var cast := OracleIr.new()._read_line(def, m.get_string(1) + ", draw a card.")
		if cast.size() != 1 or str((cast[0] as Dictionary).get("kind", "")) != "TRIGGERED":
			return []
		cast[0]["effects"] = [{"kind": "SPELL_RIDER", "params": {"rider": given}}]
		return cast
	return []


## What a trigger about a permanent spell being cast says about that spell: it's done as the permanent lands (CR 400.7a).
##   "Whenever you cast an Elf spell, it gains haste until end of turn", "... a Vampire creature spell, it gains bloodthirst 3",
##   "... an artifact spell, that spell gains sunburst"
static func about_the_spell(r: OracleIr, s: String) -> bool:
	if not r._spell_trigger or r._own_cast:
		return false
	## ("it gains haste until end of turn and you draw two cards")
	var more := _m("^(it gains? [a-z ]+? until end of turn) and (you .+)$", s)
	if more != null and r._effects.is_empty():
		return about_the_spell(r, more.get_string(1)) and r._clause(more.get_string(2))
	## ("it enters with an additional +1/+1 counter on it and gains hexproof until your next turn")
	var two := _m("^it (enters with .+? on it) and (gains? .+)$", s)
	if two != null and r._effects.is_empty():
		return r.EnterWords.effect(r, "that creature " + two.get_string(1)) and about_the_spell(r, "that creature " + two.get_string(2))
	var lands := _m("^it (enters with .+)$", s)
	if lands != null and r._effects.is_empty():
		return r.EnterWords.effect(r, "that creature " + lands.get_string(1))
	var m := _m("^(it|that (?:creature|spell|permanent)) gains? (.+?)( until (?:end of turn|your next turn))?$", s)
	if m == null or (m.get_string(1).to_lower() == "it" and not r._effects.is_empty()) or m.get_string(2).contains("\""):
		return false
	var what := m.get_string(2).to_lower()
	var then: Array = []
	var thirst := _m("^bloodthirst (\\d+)$", what)
	if what == "sunburst" and m.get_string(3) == "":
		then = [{"kind": "AS_ENTERS", "params": {"what": "sunburst"}}]
	elif thirst != null and m.get_string(3) == "":
		then = [{"kind": "PUT_COUNTER", "params": {"name": "+1/+1", "n": int(thirst.get_string(1)), "self": true, "if_opp_damaged": true}}]
	elif what == "riot" and m.get_string(3) == "":
		r._effects.append({"kind": "SPELL_RIDER", "params": {"rider": {"ask": true, "then": [{"kind": "RIOT", "params": {}}]}}})
		return true
	elif m.get_string(3) == "" and _m("^(?:haste|flying|trample|vigilance|menace|deathtouch|lifelink|hexproof|indestructible|first strike|double strike|reach)$", what) != null:
		then = [{"kind": "PUMP", "params": {"self": true, "power": 0, "toughness": 0, "keywords": [OracleIr._cap(what)], "duration": "PERMANENT"}}]
	elif m.get_string(3) != "":
		var plain := OracleIr.new()
		if not plain._read_effects("target creature gains %s%s." % [what, m.get_string(3).to_lower()]) or plain._effects.size() != 1 or str(plain._effects[0]["kind"]) != "PUMP":
			return false
		var given: Dictionary = (plain._effects[0]["params"] as Dictionary).duplicate(true)
		given.erase("target")
		given["self"] = true
		then = [{"kind": "PUMP", "params": given}]
	if then.is_empty():
		return false
	r._effects.append({"kind": "SPELL_RIDER", "params": {"rider": {"then": then}}})
	return true


# --- The permission -----------------------------------------------------------------------------------------------------------------------

static func permit(text: String) -> Dictionary:
	var s := text.strip_edges().trim_suffix(".").to_lower().replace("you may play a land from your graveyard or cast", "you may play a land or cast")
	s = s.replace(" from among cards in your graveyard ", " from your graveyard ")
	## "... from your graveyard with mana value less than or equal to the number of quest counters on ~"
	var cap := _m("^(.+ from your graveyard) with mana value less than or equal to (the number of .+)$", s)
	if cap != null:
		var most: Variant = OracleIr.new()._amount_phrase(cap.get_string(2))
		var capped := permit(cap.get_string(1)) if most is Dictionary and OracleIr.words_known(most) else {}
		if not capped.is_empty():
			capped["mv_most"] = most
		return capped
	for t in THERE:
		if s.ends_with(" from your graveyard " + str(t)):
			var fresh := permit(s.trim_suffix(" " + str(t)))
			if fresh.is_empty():
				return {}
			fresh["there"] = THERE[t]
			return fresh
	var m := _m("^(once during each of your turns, |once each turn, |during your turn, |during each of your turns, |as long as [^,]+, )?you may ((?:play|cast) .+?)" \
		+ " from (the top of your library|your graveyard)( if it shares a card type with a card exiled with ~)?(?: by (.+?) in addition to (?:paying )?(?:its|their) other costs)?$", s)
	if m == null:
		return {}
	var out := {"zone": "LIBRARY" if m.get_string(3).begins_with("the") else "GRAVEYARD", "spells": []}
	var lead := m.get_string(1).trim_suffix(", ")
	if lead.begins_with("as long as "):
		var cond := OracleIr.new()._condition(lead.substr(11))
		if cond.is_empty() or not OracleIr.words_known(cond):
			return {}
		out["condition"] = cond
	elif lead != "":
		if lead.begins_with("once"):
			out["once"] = true
		if lead != "once each turn":
			out["my_turn"] = true
	if not _what(m.get_string(2), out):
		return {}
	## ("you may cast a creature spell from your graveyard this turn": one card)
	if _m("\\b(?:play|cast) an? ", m.get_string(2)) != null and not out.has("each_kind"):
		out["once"] = true
	if m.get_string(4) != "":
		for q in out["spells"]:
			(q as Dictionary)["type_of_exiled"] = true
	if m.get_string(5) != "":
		var how := {}
		if not KeywordRules.OwnCasts._how("by %s in addition to paying its other costs" % m.get_string(5), how):
			return {}
		out["parts"] = how["parts"]
		out["text"] = how["text"]
	return out


## "play lands and cast artifact spells", "play a historic land or cast a historic spell", "cast creature and enchantment spells", "play cards"
static func _what(text: String, out: Dictionary) -> bool:
	var m := _m("^play (?:an? )?(?:(.+?) )?(lands?|cards)(?:,? (?:and|or) (cast .+))?$", text)
	var casts := text
	var basics := _m("^play (forests|islands|mountains|plains|swamps)$", text)
	if basics != null:
		out["lands"] = {"subtype": {"forests": "Forest", "islands": "Island", "mountains": "Mountain", "plains": "Plains", "swamps": "Swamp"}[basics.get_string(1)]}
		return true
	if m != null:
		casts = m.get_string(3)
		if m.get_string(2) == "cards":
			if m.get_string(1) != "" or casts != "":
				return false
			out["lands"] = {}
			out["spells"] = [{}]
			return true
		out["lands"] = {}
		if m.get_string(1) != "":
			var q: Variant = OracleIr.new()._card_filter("%s land" % m.get_string(1))
			if not (q is Dictionary) or (q as Dictionary).is_empty() or not OracleIr.words_known(q):
				return false
			out["lands"] = q
		if casts == "":
			return true
	if not casts.begins_with("cast "):
		return false
	var what := RegEx.create_from_string("^an? ").sub(casts.substr(5), "")
	if _m("^permanent spells? of each permanent type$", what) != null:
		out["each_kind"] = true
		what = "permanent spells"
	out["spells"] = spells(what)
	return not (out["spells"] as Array).is_empty()


## The queries of "creature spells with power 4 or greater", "Angel spells and Human spells", "Mutant, Ninja, or Turtle spells", [] when any
## word isn't understood.
static func spells(text: String) -> Array:
	var t := RegEx.create_from_string("\\bspells\\b").sub(text.strip_edges(), "spell", true)
	if t == "spell":
		return [{}]
	if t.contains(" of the chosen type"):
		return OracleIr._unkinded(spells(t.replace(" of the chosen type", "").replace("creature spell", "chosenkind creature spell")))
	var two := _m("^(.+? spell) and (.+? spell)$", t)
	if two != null:
		var a := spells(two.get_string(1))
		var b := spells(two.get_string(2))
		return a + b if not a.is_empty() and not b.is_empty() else []
	var many := _m("^([a-z]+(?:, [a-z]+)*),? (?:and|or) ([a-z]+) spell( .+)?$", t)
	if many != null:
		var all: Array = []
		for w in Array(many.get_string(1).split(", ")) + [many.get_string(2)]:
			var one := spells("%s spell%s" % [w, many.get_string(3)])
			if one.is_empty():
				return []
			all.append_array(one)
		return all
	var words := _m("^(?:(.+?) )?spell(?: (.+))?$", t)
	if words == null:
		return []
	var tail := words.get_string(2)
	if tail in ["that have a cycling ability", "that has a cycling ability"]:
		return [{"keyword": "Cycling"}] if words.get_string(1) == "" else []
	var either := _m("^with ([a-z ]+?) or ([a-z ]+)$", tail)
	if either != null and either.get_string(1) in OracleIr.KEYWORDS + ["flash"] and either.get_string(2) in OracleIr.KEYWORDS + ["flash"]:
		var head := spells("%s spell" % words.get_string(1) if words.get_string(1) != "" else "spell")
		if head.size() != 1:
			return []
		var both: Array = []
		for k in [either.get_string(1), either.get_string(2)]:
			var kq: Dictionary = (head[0] as Dictionary).duplicate()
			kq["keyword"] = str(k).capitalize().left(1) + str(k).substr(1)
			both.append(kq)
		return both
	var small := _m("^with power or toughness (\\d+) or less$", tail)
	if small != null:
		var base := spells(words.get_string(1) + " spell")
		return [_with(base[0], {"power_max": int(small.get_string(1))}), _with(base[0], {"toughness_max": int(small.get_string(1))})] if base.size() == 1 else []
	if words.get_string(1) == "" and tail == "":
		return [{}]
	## (a spell is never a land)
	var q: Variant = OracleIr.new()._card_filter(("%s %s" % [words.get_string(1) if words.get_string(1) != "" else "nonland", tail]).strip_edges())
	if not (q is Dictionary) or (q as Dictionary).is_empty() or not OracleIr.words_known(q):
		return []
	return [q]


static func _with(q: Dictionary, more: Dictionary) -> Dictionary:
	var out := q.duplicate()
	out.merge(more)
	return out


# --- What comes with it -------------------------------------------------------------------------------------------------------------------

static func rider(text: String, spec: Dictionary) -> bool:
	var s := text.strip_edges()
	if not s.ends_with("\""):
		s = s.trim_suffix(".")
	s = RegEx.create_from_string("(?i)\\bthat artifact creature\\b").sub(s, "that creature")
	if _m("^if you cast a spell this way, (?:you )?pay life equal to its mana value rather than pay(?:ing)? its mana cost$", s) != null:
		spec["life"] = true
		return true
	if _m("^if (?:an? |that )(?:.+ )?spell (?:cast this way )?would be put into (?:your|a) graveyard, exile it instead$", s) != null:
		spec["exile"] = true
		return true
	if _m("^if you cast a spell this way, you may cast it as though it had flash$", s) != null:
		spec["flash"] = true
		return true
	var m := _m("^(?:if you do|if you cast an? (?:(.+?) )?spell this way|when you cast an? (.+?) spell this way), ((?:it|that (?:creature|artifact|permanent|enchantment)) .+)$", s)
	if m != null:
		var r := {}
		if not s.to_lower().begins_with("if you do"):
			r["cast"] = true  ## (a land played with it isn't cast)
		var kind := (m.get_string(1) + m.get_string(2)).to_lower()
		if kind != "":
			var only := spells(kind + " spell")
			if only.size() != 1:
				return false
			r["for"] = only[0]
		var said := RegEx.create_from_string("(?i)^(?:it|that (?:creature|artifact|permanent|enchantment)) ").sub(m.get_string(3), "")
		if not _comes(said, r):
			return false
		(spec.get_or_add("riders", []) as Array).append(r)
		return true
	m = _m("^when you do, (.+)$", s)
	if m != null:
		var rd := OracleIr.new()
		if not rd._read_effects(m.get_string(1) + ".") or not rd._targets.is_empty() or rd._effects.is_empty() or str(rd._effects).contains("NOTE_UNREAD"):
			return false
		(spec.get_or_add("riders", []) as Array).append({"when": rd._effects})
		return true
	return false


static func _comes(said: String, r: Dictionary) -> bool:
	if said == "enters tapped":
		r["tapped"] = true
		return true
	var m := _m("^enters with (an?|\\w+)(?: additional)? (\\S+) counters? on it(?: and is an? ([A-Z][a-z]+) in addition to its other types)?$", said)
	if m != null:
		var n := 1 if m.get_string(1) in ["a", "an"] else OracleIr._num(m.get_string(1))
		if n <= 0:
			return false
		r["with"] = {m.get_string(2).to_lower(): n}
		if m.get_string(3) != "":
			var also := OracleIr.new()
			if not also._clause("~ becomes a %s in addition to its other types" % m.get_string(3)) or also._effects.is_empty() or not OracleIr.words_known(also._effects):
				return false
			r["then"] = also._effects
		return true
	if _m("^gains \"if ~ would leave the battlefield, exile it instead of putting it anywhere else\\.?\"$", said) != null:
		r["then"] = [{"kind": "GOES_INSTEAD", "params": {"self": true, "mark": "LEAVES"}}]
		return true
	if said.begins_with("gains \"") and said.ends_with("\""):
		## (for as long as it stays: read as if it were for the turn, then without the end)
		var gq := OracleIr.new()
		if not gq._clause("~ %s until end of turn" % said) or not gq._targets.is_empty() or gq._effects.size() != 1 or not (gq._effects[0]["params"] as Dictionary).has("grant_text"):
			return false
		(gq._effects[0]["params"] as Dictionary)["duration"] = "PERMANENT"
		r["then"] = gq._effects
		return true
	if said.begins_with("gains "):
		var rd := OracleIr.new()
		if not rd._clause("~ " + said) or not rd._targets.is_empty() or rd._effects.is_empty() or not OracleIr.words_known(rd._effects):
			return false
		r["then"] = rd._effects
		return true
	return false
