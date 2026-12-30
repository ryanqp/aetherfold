extends RefCounted
## Short sentences nobody else reads, asked after SmallWords, TurnWords, DrawWords and DiceWords: exploring and conniving, "can't be regenerated"
## after anything that destroys, a player choosing one of their own permanents, coins by the handful, doubled life, zones that trade places ...
## `chain` reads sentences that need the ones around them: "Choose odd or even. ... of the chosen quality", "Repeat this process once.",
## "Choose a number. ... that many". What they do is in engine/abilities/short_effects.gd (ShortEffects) unless an older effect fits.
## No class_name: preload it (ShortWords).

const NUM := "(an?|one|two|three|four|five|six|seven|eight|nine|ten|\\d+|x)"
const CARD_TYPES := ["artifact", "battle", "creature", "enchantment", "instant", "land", "planeswalker", "sorcery"]
const PERMANENT_TYPES := ["artifact", "battle", "creature", "enchantment", "land", "planeswalker"]
const LAND_TYPES := ["Plains", "Island", "Swamp", "Mountain", "Forest", "Cave", "Desert", "Gate", "Lair", "Locus", "Mine", "Planet", "Power-Plant", "Sphere",
	"Tower", "Town", "Urza's"]
## The groups of permanents an effect can name (a `query` or `each` of any of these kinds goes through AbilityExecutor._each).
const DOERS := "scry|surveil|earthbend|incubate|recruit|investigate|proliferate|populate|discover|amass|bolster|manifest|cloak|learn|venture"


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _sub(pattern: String, s: String, to: String) -> String:
	return RegEx.create_from_string("(?i)" + pattern).sub(s, to, true)


static func sentence(r: OracleIr, s: String) -> bool:
	for reader in [_plainly, explores, connives, _no_regeneration, _fought, _from_graveyard, _chooses, _of_the_chosen, _coins, _life_and_zones, _hands, _verbs,
			_hosted, _counted, _after_fee, _counters_all, _new_token, _forever, _at_next, _unless_cost, _own_spell, _damaged_one, _in_hand]:
		var e0 := r._effects.size()
		var t0 := r._targets.size()
		if (reader as Callable).call(r, s):
			return true
		r._effects.resize(e0)
		r._targets.resize(t0)
	return false


## "You recruit.", "Then you scry 2.", "Then draw half X cards": the same without the first words
static func _plainly(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:then )?you ((?:%s)\\b.*)$" % DOERS, s)
	if m == null:
		m = _m("^then (.+)$", s)
	if m != null:
		return r._clause(m.get_string(1))
	## (a number word most readers don't know)
	var big := _m("\\b(eleven|twelve|thirteen|fourteen|fifteen|twenty|thirty|forty|fifty)\\b", s)
	return big != null and r._clause(s.substr(0, big.get_start()) + str(OracleIr._num(big.get_string(1))) + s.substr(big.get_end()))


# --- Explore, connive -------------------------------------------------------------------------------------------------------------------

## What a phrase like "it", "that creature", "target creature you control" or "each Merfolk you control" means, as an effect's params: {} when
## that isn't clear.
static func _what(r: OracleIr, phrase: String) -> Dictionary:
	var low := phrase.strip_edges().to_lower()
	if low == "~":
		return {"self": true}
	## ("Whenever ~ or another creature you control enters, that creature explores.": whichever of them it was)
	if low in ["it", "that creature", "that permanent"] and r._self_it and r._other_it and r._targets.is_empty():
		return {"trigger_object": true}
	return r._permanent_ref(phrase)


static func explores(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:(.+?) explores?|explore)( an additional time)?(?: (%s) times)?(?:, then (?:it|he|she|they) explores? again)?(?:, where x is (.+))?$" % NUM.trim_prefix("(").trim_suffix(")"), s)
	if m == null or m.get_string(2) != "":
		return false
	var p := {"self": true} if m.get_string(1) == "" else _what(r, m.get_string(1))
	if p.is_empty():
		return false
	var n: Variant = 1
	if m.get_string(3) != "":
		n = r._amount_phrase(m.get_string(4)) if m.get_string(4) != "" and m.get_string(3).to_lower() == "x" else r._amt(m.get_string(3))
	elif m.get_string(4) != "":
		return false
	elif s.to_lower().ends_with(" again"):
		n = 2
	if n == null or (n is int and int(n) <= 0):
		return false
	if p == {"self": true}:
		p = {}
	if str(n) != "1":
		p["n"] = n
	r._effects.append({"kind": "EXPLORE", "params": p})
	return true


static func connives(r: OracleIr, s: String) -> bool:
	## "You may have it connive.", "you may have ~ explore"
	var may := _m("^you may have (.+?) (connive|explore)(| x| \\d+)$", s)
	if may != null:
		var e0 := r._effects.size()
		var what := "%s %ss%s" % [may.get_string(1), may.get_string(2), may.get_string(3)]
		if not (connives(r, what) or explores(r, what)):
			return false
		r._wrap_may(e0, "have %s %s" % [may.get_string(1), may.get_string(2)])
		return true
	var m := _m("^(.+?) connives?(?: (\\d+|x))?(?:, where x is (.+))?$", s)
	if m == null:
		return false
	var p := {}
	if m.get_string(1).to_lower() == "each creature that convoked ~":
		p = {"each": {"type": "creature", "convoked_it": true}}
	else:
		p = _what(r, m.get_string(1))
	if p.is_empty():
		return false
	var n: Variant = 1
	if m.get_string(3) != "":
		n = r._amount_phrase(m.get_string(3))
	elif m.get_string(2) != "":
		n = r._amt(m.get_string(2))
	if n == null or (n is int and int(n) <= 0):
		return false
	p["n"] = n
	r._effects.append({"kind": "CONNIVE", "params": p})
	return true


# --- Destroying -------------------------------------------------------------------------------------------------------------------------

## "Creatures destroyed this way can't be regenerated.", "The creature can't be regenerated.": said of whatever destroys just before it (CR 701.19c)
static func _no_regeneration(r: OracleIr, s: String) -> bool:
	if _m("^(?:it|~|they|(?:that|the) (?:creature|permanent|artifact|land)|those (?:creatures|permanents|artifacts|lands)|an? [a-z]+ destroyed this way|(?:creatures|permanents|artifacts|lands) destroyed this way) can't be regenerated(?: this turn)?$", s) == null:
		return false
	var found := false
	for i in range(r._effects.size() - 1, -1, -1):
		var fx: Dictionary = r._effects[i]
		var kind := str(fx["kind"])
		var p: Dictionary = fx["params"]
		var hits := kind.begins_with("DESTROY") or (kind in ["ATTACHED_ACT", "SHOWN_ACT"] and str(p.get("act", "")).to_upper() == "DESTROY")
		if not hits:
			if found or kind != "PICK_OBJECT":
				break
			continue
		p["no_regen"] = true
		found = true
	if found:
		return true
	## "Whenever ~ blocks or becomes blocked by a creature, that creature can't be regenerated this turn."
	var m := _m("^(that creature|target creature.*?) can't be regenerated this turn$", s)
	var who := _what(r, m.get_string(1)) if m != null else {}
	if who.is_empty() or not (who.has("target") or who.has("trigger_object")):
		return false
	who["mark"] = "no_regen_turn"
	r._effects.append({"kind": "MARK_TURN", "params": who})
	return true


## "Whenever equipped creature blocks or becomes blocked by a creature, destroy both creatures.", "..., destroy the other creature."
static func _fought(r: OracleIr, s: String) -> bool:
	var m := _m("^(destroy|exile|tap) (both creatures|the other creature)( at end of combat)?$", s)
	if m == null or not r._host_event or not r._targets.is_empty():
		return false
	if m.get_string(2).to_lower() == "both creatures" and not r._clause("%s equipped creature%s" % [m.get_string(1), m.get_string(3)]):
		return false
	return r._clause("%s that creature%s" % [m.get_string(1), m.get_string(3)])


# --- Cards from a graveyard -------------------------------------------------------------------------------------------------------------

## "Exile two cards from your graveyard.", "target player exiles a card from their graveyard", "that player may exile a creature card from
## their graveyard": the player whose graveyard it is picks them.
static func _from_graveyard(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:(you|they|that player|enchanted player|target (?:player|opponent)|each (?:player|opponent)) )?(may )?exiles? (up to )?%s (?:([a-z ,/'-]+?) )?cards? from (your|their) graveyard$" % NUM, s)
	if m == null:
		return false
	var who := m.get_string(1).to_lower()
	if (who in ["", "you"]) != (m.get_string(6).to_lower() == "your"):
		return false
	var n: Variant = r._amt(m.get_string(4))
	if n == null or (n is int and int(n) <= 0):
		return false
	var p := {"zones": ["GRAVEYARD"]}
	if who.begins_with("target"):
		var slot := r._target(who)
		if slot < 0:
			return false
		p["who"] = "TARGET_%d" % slot
	elif who.begins_with("each"):
		p["who"] = "EACH_PLAYER" if who.ends_with("player") else "EACH_OPPONENT"
	elif who == "enchanted player":
		if not str(r._event_on) == "BEGIN_STEP":
			return false
		p["who"] = "TRIGGER_PLAYER"
	elif not who in ["", "you"]:
		p["who"] = r.AboutWords._whose(r)
		if p["who"] == "":
			return false
	if str(n) != "1":
		p["n"] = n
	if m.get_string(2) + m.get_string(3) != "":
		p["may"] = true
	if m.get_string(5) != "":
		var f: Variant = r._card_filter(m.get_string(5))
		if not (f is Dictionary) or (f as Dictionary).is_empty():
			return false
		p["filter"] = f
	r._effects.append({"kind": "EXILE_FROM", "params": p})
	return true


# --- Players choosing their own ---------------------------------------------------------------------------------------------------------

## "Target opponent chooses a creature they control.": that creature becomes the one the sentences after it are about.
## "Each player chooses six lands they control.": those are "the chosen lands", the others "the rest".
static func _chooses(r: OracleIr, s: String) -> bool:
	var m := _m("^(target (?:player|opponent)|that player|defending player|each player|each opponent) chooses %s ([a-z ,/'-]+?) (?:they|that player) controls?$" % NUM, s)
	if m == null:
		return false
	var who := m.get_string(1).to_lower()
	var n := OracleIr._num(m.get_string(2))
	var one := n == 1
	var noun := m.get_string(3).to_lower()
	var single := noun if one else noun.trim_suffix("s")
	var q := r._general_query("target " + single)
	if q.is_empty() or n <= 0 or not r.words_known(q) or q.has("controller"):
		return false
	if who.begins_with("each"):
		if not _m("^(?:nonland |nontoken |basic )?(?:creature|artifact|enchantment|land|permanent|planeswalker)$", single):
			return false
		r._effects.append({"kind": "EACH_PICKS", "params": {"who": "EACH_PLAYER" if who == "each player" else "EACH_OPPONENT", "query": q, "n": n,
			"noun": ("an " if single.substr(0, 1) in ["a", "e"] else "a ") + single}})
		return true
	if not one:
		return false
	var seat := ""
	if who.begins_with("target"):
		var pslot := r._target(who)
		if pslot < 0:
			return false
		seat = "TARGET_%d" % pslot
	else:
		seat = "DEFENDER" if who == "defending player" else r.AboutWords._whose(r)
	if seat == "":
		return false
	q = q.duplicate(true)
	q["controller"] = seat
	r._targets.append({"kind": "PERMANENT", "query": {"type": q["type"]} if q.has("type") else {"permanent": true}, "chosen": true, "optional": true})
	r._effects.append({"kind": "PICK_OBJECT", "params": {"slot": r._targets.size() - 1, "query": q, "who": seat}})
	return true


## "Destroy the rest.", "Tap and goad the chosen creatures.", "Destroy all other permanents.": after EACH_PICKS
static func _of_the_chosen(r: OracleIr, s: String) -> bool:
	var at := -1
	for i in r._effects.size():
		if str((r._effects[i] as Dictionary)["kind"]) == "EACH_PICKS":
			at = i
	if at < 0:
		return false
	var picks: Dictionary = (r._effects[at] as Dictionary)["params"]
	var noun := str(picks["noun"]).get_slice(" ", str(picks["noun"]).get_slice_count(" ") - 1)
	const YES := "\\b(?:the chosen (?:creature|permanent|land|artifact|enchantment|planeswalker)s?|(?:those|the) (?:creature|permanent|land|artifact|enchantment|planeswalker)s(?: chosen this way)?|each (?:creature|permanent|land) chosen this way|them)(?!\\w)"
	const NO := "\\b(?:the (?:rest|others)|all other ((?:nonland |nontoken )?(?:creature|permanent|land|artifact|enchantment|planeswalker)s)|each other ((?:nonland |nontoken )?(?:creature|permanent|land|artifact|enchantment|planeswalker)))(?!\\w)"
	var not_them := _m(NO, s)
	var them := _m(YES, s) if not_them == null else null
	if not_them == null and them == null:
		return false
	var said := "all %ss" % noun
	if not_them != null and not_them.get_string(1) != "":
		said = "all " + not_them.get_string(1)
	elif not_them != null and not_them.get_string(2) != "":
		said = "all %ss" % not_them.get_string(2)
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	var both := _m("^(tap|untap) and (goad) (.+)$", s)
	var lines: Array = [s] if both == null else [both.get_string(1) + " " + both.get_string(3), both.get_string(2) + " " + both.get_string(3)]
	for line in lines:
		var here := _m(NO if not_them != null else YES, line)
		if here == null or not r._clause(str(line).substr(0, here.get_start()) + said + str(line).substr(here.get_end())):
			return false
	if r._targets.size() != t0 or r._effects.size() == e0:
		return false
	for k in range(e0, r._effects.size()):
		var p: Dictionary = (r._effects[k] as Dictionary)["params"]
		var key := "query" if p.has("query") else "each"
		if not (p.get(key) is Dictionary) or not str((r._effects[k] as Dictionary)["kind"]) in ["DESTROY_ALL", "EXILE_ALL", "TAP_EACH", "UNTAP_EACH", "GOAD", "PUMP", "PUT_COUNTER", "MOVE_ALL", "GAIN_CONTROL", "DEAL_DAMAGE_EACH"]:
			return false
		var q: Dictionary = (p[key] as Dictionary).duplicate(true)
		q["picked"] = not_them == null
		if not_them != null and str(picks["who"]) == "EACH_OPPONENT":
			q["controller"] = "OPPONENT"
		p[key] = q
	return true


# --- Coins, life, zones, hands ----------------------------------------------------------------------------------------------------------

static func _flipped(r: OracleIr) -> bool:
	return r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "FLIP_COINS")


## "Flip two coins.", "If both coins come up heads, ...", "For each flip you win, ...", "If you won five flips this way, ..."
static func _coins(r: OracleIr, s: String) -> bool:
	var m := _m("^flip (two|three|four|five|six|seven|eight|nine|ten|x|that many) coins$", s)
	if m != null:
		var n: Variant = r._that_much() if m.get_string(1).to_lower() == "that many" else r._amt(m.get_string(1))
		if n == null:
			return false
		r._effects.append({"kind": "FLIP_COINS", "params": {"n": n}})
		return true
	if not _flipped(r):
		return false
	m = _m("^if (?:both coins (?:come|came) up (heads|tails)|you (win|won|lose|lost) (two|three|four|five|both|all)(?: of)?(?: the)? flips(?: this way)?), (.+)$", s)
	if m != null:
		var count: int = {"both": 2, "": 2}.get(m.get_string(3).to_lower(), OracleIr._num(m.get_string(3)))
		if m.get_string(3).to_lower() == "all" or count <= 0:
			return false
		var e0 := r._effects.size()
		if not r._clause(m.get_string(4)) or r._effects.size() == e0:
			return false
		r._gate_effects(e0, {"done": {"expr": "FLIPS_LOST" if m.get_string(1).to_lower() == "tails" or m.get_string(2).to_lower().begins_with("lo") else "FLIPS_WON"}, "min": count})
		return true
	m = _m("^for each (?:flip you (win|won|lose|lost)|coin that (?:comes|came) up (heads|tails)), (.+)$", s)
	var back := null if m != null else _m("^(.+) for each (?:flip you (win|won|lose|lost)|coin that (?:comes|came) up (heads|tails))$", s)
	if m == null and back == null:
		return false
	var word := (m.get_string(1) + m.get_string(2) if m != null else back.get_string(2) + back.get_string(3)).to_lower()
	var e1 := r._effects.size()
	var t1 := r._targets.size()
	if not r._clause(m.get_string(3) if m != null else back.get_string(1)) or r._targets.size() != t1:
		return false
	var inner := r._effects.slice(e1)
	if inner.is_empty() or inner.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) in ["NOTE_UNREAD", "SELF_EXILE_ON_RESOLVE", "MODAL", "REFLEXIVE", "REPEAT"]):
		return false
	r._effects.resize(e1)
	r._effects.append({"kind": "REPEAT", "params": {"n": {"expr": "FLIPS_LOST" if word in ["lose", "lost", "tails"] else "FLIPS_WON"}, "do": inner}})
	return true


static func _life_and_zones(r: OracleIr, s: String) -> bool:
	## "Double target player's life total.", "double its controller's life total"
	var m := _m("^double (your|(target (?:player|opponent)|its controller|that player|each player|each opponent)'s) life total$", s)
	if m != null:
		var who := r.SmallWords._who(r, "you" if m.get_string(2) == "" else m.get_string(2))
		if m.get_string(2).to_lower() == "its controller" and who == "":
			who = _host_seat(r)
		if who != "":
			r._effects.append({"kind": "DOUBLE_LIFE", "params": {"who": who}})
		return who != ""
	## "Exchange your graveyard and library. Then shuffle your library."
	m = _m("^exchange your (graveyard|hand) and library(?:, then shuffle)?$", s)
	if m != null:
		r._effects.append({"kind": "SWAP_ZONES", "params": {"with": m.get_string(1).to_upper()}})
		if s.to_lower().ends_with("shuffle"):
			r._effects.append({"kind": "SHUFFLE", "params": {}})
		return true
	m = _m("^(that player|target player|target opponent|you) loses? all unspent mana$", s)
	if m != null:
		var seat := r.SmallWords._who(r, m.get_string(1))
		if seat != "":
			r._effects.append({"kind": "NO_MANA", "params": {"who": seat}})
		return seat != ""
	## "Target unblocked attacking creature becomes blocked."
	m = _m("^(target (?:unblocked )?attacking creature) becomes blocked$", s)
	if m != null:
		var slot := r._target(m.get_string(1))
		if slot >= 0:
			r._effects.append({"kind": "BECOME_BLOCKED", "params": {"target": slot}})
		return slot >= 0
	## "Whenever equipped creature attacks, double its power until end of turn."
	m = _m("^double its (power|power and toughness) until end of turn$", s)
	if m != null and r._host_event and r._targets.is_empty():
		r._effects.append({"kind": "DOUBLE_PT", "params": {"attached": true, "power_only": m.get_string(1).to_lower() == "power"}})
		return true
	return false


## Whoever controls what the Aura or Equipment is on (for a trigger about it).
static func _host_seat(r: OracleIr) -> String:
	if not r._host_event:
		return ""
	var e0 := r._effects.size()
	var seat := ""
	if r._clause("its controller loses 1 life") and r._effects.size() == e0 + 1:
		seat = str(((r._effects[e0] as Dictionary)["params"] as Dictionary).get("who", ""))
	r._effects.resize(e0)
	return seat


## "Whenever ~ attacks, look at defending player's hand." / "defending player reveals their hand"
static func _hands(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:(look at) (?:defending player|that player|they)'s hand|(?:defending player|that player) reveals their hand)$", s)
	if m == null:
		return false
	var whose := r.AboutWords._whose(r)
	if whose == "" and str(r._event_on) in ["BECOMES_BLOCKED", "NOT_BLOCKED"] and s.to_lower().contains("defending player"):
		whose = "DEFENDER"
	if whose == "" or (s.to_lower().contains("defending player") and whose != "DEFENDER"):
		return false
	r._effects.append({"kind": "SEARCH", "params": {"show": "LOOK" if m.get_string(1) != "" else "REVEAL", "whose": whose, "zones": ["HAND"]}})
	return true


## A slot that holds what `phrase` means, -1 when there is none ("transform it", "you may tap or untap that creature").
static func _slot_for(r: OracleIr, phrase: String) -> int:
	var what := _what(r, phrase)
	if what.has("target"):
		return int(what["target"])
	if what.has("trigger_object"):
		return r.EventWords._slot(r, true, {"event": "OBJECT"})
	return -1


## "Transform it.", "Airbend that creature.", "Tap or untap that creature.", "it becomes saddled until end of turn": things done to what the
## text just talked about
static func _verbs(r: OracleIr, s: String) -> bool:
	var m := _m("^(transform|convert|airbend) (it|that (?:creature|permanent)|~)$", s)
	if m != null:
		var kind := "AIRBEND" if m.get_string(1).to_lower() == "airbend" else "TRANSFORM"
		if m.get_string(2) == "~":
			r._effects.append({"kind": kind, "params": {"self": true}})
			return true
		var slot := _slot_for(r, m.get_string(2))
		if slot >= 0:
			r._effects.append({"kind": kind, "params": {"target": slot}})
		return slot >= 0
	m = _m("^tap or untap (it|that (?:creature|permanent|land|artifact)|equipped creature|enchanted creature)$", s)
	if m != null:
		var on := _slot_for(r, m.get_string(1))
		if on >= 0:
			r._effects.append({"kind": "TAP_OR_UNTAP", "params": {"target": on}})
		return on >= 0
	m = _m("^(it|~|that (?:creature|permanent)|target .+?) becomes saddled until end of turn$", s)
	if m != null:
		var who := _what(r, m.get_string(1))
		if who.is_empty() or not (who.has("self") or who.has("target") or who.has("trigger_object")):
			return false
		r._effects.append({"kind": "SADDLED_NOW", "params": who})
		return true
	## "All suspected creatures are no longer suspected.", "Remove all gold counters from all creatures."
	if _m("^all suspected creatures are no longer suspected$", s) != null:
		r._effects.append({"kind": "SUSPECT", "params": {"each": {"type": "creature", "suspected": true}, "off": true}})
		return true
	m = _m("^remove all (?:(\\S+) )?counters from (all|each) (.+)$", s)
	if m != null and m.get_string(1).to_lower() != "other":
		var q := r._group_of(m.get_string(3))
		if q.is_empty() or not r.words_known(q):
			return false
		var p := {"all": true, "each": q}
		if m.get_string(1) != "":
			p["name"] = m.get_string(1).to_lower()
		else:
			p["any_kind"] = true
		r._effects.append({"kind": "REMOVE_COUNTERS", "params": p})
		return true
	## "Target creature's controller sacrifices it."
	m = _m("^(target .+?)'s controller sacrifices it$", s)
	if m != null:
		var whose := r._target(m.get_string(1))
		if whose < 0:
			return false
		r._effects.append({"kind": "SACRIFICE", "params": {"target": whose, "who": "CONTROLLER_OF_TARGET_%d" % whose}})
		return true
	## "Then exile that player's graveyard.", "exile its controller's graveyard"
	m = _m("^exile (that player|its controller|target player|target opponent)(?:'s) graveyard$", s)
	if m != null:
		var seat := r.SmallWords._who(r, m.get_string(1))
		if seat == "" and m.get_string(1).to_lower() == "its controller":
			var e0 := r._effects.size()
			if r._clause("its controller loses 1 life") and r._effects.size() == e0 + 1:
				seat = str(((r._effects[e0] as Dictionary)["params"] as Dictionary).get("who", ""))
			r._effects.resize(e0)
		if seat != "":
			r._effects.append({"kind": "EXILE_GRAVEYARD", "params": {"who": seat}})
		return seat != ""
	m = _m("^discard (two|three|four|five|x) cards at random$", s)
	if m != null:
		r._effects.append({"kind": "DISCARD", "params": {"n": r._amt(m.get_string(1)), "random": true, "who": "CONTROLLER"}})
		return true
	return false


## What an Aura's or Equipment's text calls "enchanted creature" or, in a trigger about it, "the creature"
static func _hosted(r: OracleIr, s: String) -> bool:
	if _m("^sacrifice (?:enchanted|equipped) (?:creature|permanent|land|artifact|enchantment)$", s) != null:
		r._effects.append({"kind": "SACRIFICE", "params": {"attached": true}})
		return true
	if _m("^shuffle enchanted (?:creature|permanent|artifact) into its owner's library$", s) != null:
		r._effects.append({"kind": "TUCK", "params": {"attached": true, "where": "shuffle"}})
		return true
	return false


## "Investigate for each goaded creature you control.", "investigate four times", "populate twice"
static func _counted(r: OracleIr, s: String) -> bool:
	var m := _m("^(investigate|populate|proliferate|manifest dread|support \\d+|time travel) (?:for each (.+)|(twice|(\\w+) times))$", s)
	if m == null:
		return false
	var n: Variant = null
	if m.get_string(2) != "":
		n = r._count_expr(m.get_string(2))
	elif m.get_string(3).to_lower() == "twice":
		n = 2
	else:
		n = r._amt(m.get_string(4))
	if n == null or (n is int and int(n) <= 0):
		return false
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	if not r._clause(m.get_string(1)) or r._targets.size() != t0:
		return false
	var inner := r._effects.slice(e0)
	r._effects.resize(e0)
	r._effects.append({"kind": "REPEAT", "params": {"n": n, "do": inner}})
	return true


## "Counter target spell unless its controller pays {2}. If they do, surveil 2."
static func _after_fee(r: OracleIr, s: String) -> bool:
	var m := _m("^if (?:they|that player|the player) (do|don't|does|doesn't), (.+)$", s)
	if m == null or r._effects.is_empty() or str((r._effects[-1] as Dictionary)["kind"]) != "COUNTER_UNLESS_PAY":
		return false
	var e0 := r._effects.size()
	if not r._clause(m.get_string(2)) or r._effects.size() == e0:
		return false
	for i in range(e0, r._effects.size()):
		var p: Dictionary = (r._effects[i] as Dictionary)["params"]
		if p.has("if_link") or p.has("if_not_link") or str((r._effects[i] as Dictionary)["kind"]) == "NOTE_UNREAD":
			return false
		p["if_not_link" if m.get_string(1).to_lower().contains("n't") else "if_link"] = "fee_paid"
	return true


## "Counter all other spells. Draw a card for each spell countered this way.", "counter all abilities your opponents control"
static func _counters_all(r: OracleIr, s: String) -> bool:
	var m := _m("^counter all (other )?(spells|abilities)( your opponents control)?$", s)
	if m != null:
		var p := {"what": m.get_string(2).to_upper()}
		if m.get_string(3) != "":
			p["whose"] = "OPPONENT"
		r._effects.append({"kind": "COUNTER_ALL", "params": p})
		return true
	m = _m("^(draw|gain|create|scry) (.+) for each (?:spell|ability) countered this way$", s)
	if m == null or not r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "COUNTER_ALL"):
		return false
	var e0 := r._effects.size()
	if m.get_string(1).to_lower() == "draw" and m.get_string(2).to_lower() == "a card":
		r._effects.append({"kind": "DRAW", "params": {"n": {"expr": "COUNTERED"}}})
		return true
	if not r._clause("%s %s" % [m.get_string(1), m.get_string(2)]):
		return false
	var inner := r._effects.slice(e0)
	r._effects.resize(e0)
	r._effects.append({"kind": "REPEAT", "params": {"n": {"expr": "COUNTERED"}, "do": inner}})
	return true


## "Populate. The token created this way gains haste.", "Populate. The token enters tapped and attacking."
static func _new_token(r: OracleIr, s: String) -> bool:
	if r._effects.is_empty() or str((r._effects[-1] as Dictionary)["kind"]) != "POPULATE":
		return false
	if _m("^the token enters tapped and attacking$", s) != null:
		var p: Dictionary = (r._effects[-1] as Dictionary)["params"]
		p["tapped"] = true
		p["attacking"] = true
		return true
	var m := _m("^(?:the|that) token(?: created this way)? gains ([a-z ,]+?)( until end of turn)?$", s)
	var kws: Array = r._keywords(m.get_string(1)) if m != null else []
	if kws.is_empty():
		return false
	r._effects.append({"kind": "PUMP", "params": {"created": true, "keywords": kws, "power": 0, "toughness": 0, "duration": "END_OF_TURN" if m.get_string(2) != "" else "PERMANENT"}})
	return true


## "Sacrifice those creatures at the beginning of the next end step.", "Return that creature to its owner's hand at end of combat.",
## "Its controller sacrifices it at the beginning of the next end step."
static func _at_next(r: OracleIr, s: String) -> bool:
	const WHEN := "(?:the beginning of (the|your) next (end step|end of combat step|upkeep)|(end of combat))"
	const WHAT := "(it|~|the token|that (?:creature|permanent|land|artifact|token)|those (?:creatures|permanents|lands|tokens)|them)"
	var act := ""
	var whose := ""
	var step := ""
	var m := _m("^(?:you )?(sacrifice|exile|destroy|return) " + WHAT + "(?: to (?:your|its owner's|their owner's|their owners') hands?)? at " + WHEN + "$", s)
	var said := ""
	if m != null:
		act = m.get_string(1).to_lower()
		said = m.get_string(2)
		whose = m.get_string(3)
		step = m.get_string(4) + m.get_string(5)
	else:
		m = _m("^at " + WHEN + ", (?:you )?(sacrifice|exile|destroy|return) " + WHAT + "(?: to (?:your|its owner's|their owner's|their owners') hands?)?$", s)
		if m != null:
			act = m.get_string(4).to_lower()
			said = m.get_string(5)
			whose = m.get_string(1)
			step = m.get_string(2) + m.get_string(3)
	var theirs := _m("^(?:its|that creature's) controller sacrifices it at " + WHEN + "$", s) if m == null else null
	if theirs != null:
		act = "theirs"
		said = "it" if s.to_lower().begins_with("its") else "that creature"
		whose = theirs.get_string(1)
		step = theirs.get_string(2) + theirs.get_string(3)
	if act == "" or (act == "return") != s.to_lower().contains(" hand"):
		return false
	var what := _what(r, said)
	var p := {"step": {"end step": "END", "upkeep": "UPKEEP"}.get(step.to_lower(), "END_COMBAT"), "whose": "YOURS" if whose.to_lower() == "your" else "ANY",
		"action": {"sacrifice": "SACRIFICE", "exile": "EXILE", "destroy": "DESTROY", "return": "RETURN_HAND", "theirs": "SACRIFICED_BY_CONTROLLER"}[act]}
	if what.has("each"):
		p["each"] = what["each"]
	elif what.has("target"):
		p["ref"] = "TARGET_%d" % int(what["target"])
	elif what.has("trigger_object"):
		p["ref"] = "TRIGGER_OBJECT"
	elif what.has("created"):
		p["ref"] = "LAST_CREATED"
	elif what.has("moved"):
		p["ref"] = "LAST_MOVED"
	elif what.has("self") and (said == "~" or r._self_it or r._no_event) and not r._is_spell:
		p["ref"] = "SELF"
	else:
		return false
	r._effects.append({"kind": "DELAY", "params": p})
	return true


## "Sacrifice ~ unless you mill two cards.", "sacrifice it unless you sacrifice five lands"
static func _unless_cost(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:you )?sacrifice (~|it) unless you (.+)$", s)
	if m == null or r._is_spell or not (r._self_it or r._no_event or m.get_string(1) == "~"):
		return false
	var ways: Array = r.AbilityCosts.read(m.get_string(2).to_lower())
	if ways.size() != 1:
		return false
	r._pay_links += 1
	var link := "paid_%d" % r._pay_links
	r._effects.append({"kind": "PAY_OPTIONAL", "params": {"cost": "", "link": link, "costs": ways[0], "who": "CONTROLLER"}})
	r._effects.append({"kind": "SACRIFICE", "params": {"self": true, "if_not_link": link}})
	return true


## "When you cast ~, any player may pay 5 life. If a player does, counter ~.": the spell the trigger is about; and "Whenever ~ becomes the
## target of a spell, that spell's controller loses 5 life."
static func _own_spell(r: OracleIr, s: String) -> bool:
	if _m("^counter ~$", s) != null and r._own_cast:
		r._effects.append({"kind": "COUNTER_SPELL", "params": {"trigger_spell": true}})
		return true
	var m := _m("^that (?:spell|ability|spell or ability)'s controller (.+)$", s)
	return m != null and str(r._event_on) in ["EV_TARGET", "BECOMES_TARGET"] and r._targets.is_empty() and r._clause("that player " + m.get_string(1))


## "Whenever ~ deals combat damage to a creature, put a -1/-1 counter on that creature.": what it was dealt to
static func _damaged_one(r: OracleIr, s: String) -> bool:
	if not r._damaged_creature or not r._targets.is_empty() or _m("\\bthat (?:creature|planeswalker)\\b", s) == null or r._effects.any(func(fx: Dictionary) -> bool: return str(fx["kind"]) == "PICK_OBJECT"):
		return false
	return r.EventWords._with_slot(r, s, _m("\\bthat creature\\b", s) != null, {"event": "OBJECT"})


## "Reveal your hand."; "It becomes plotted." about a card that was just exiled
static func _in_hand(r: OracleIr, s: String) -> bool:
	if _m("^reveal your hand$", s) != null:
		r._effects.append({"kind": "SHOW_HAND", "params": {"who": "CONTROLLER"}})
		return true
	if _m("^(?:it|that card) becomes plotted$", s) != null and not r._effects.is_empty():
		var last: Dictionary = r._effects[-1]
		var out := str(((last as Dictionary)["params"] as Dictionary).get("to", "")) == "EXILE" or str(last["kind"]) in ["EXILE_FROM", "EXILE_FROM_HAND"] \
			or (str(last["kind"]) == "SHOWN_PUT" and str(last["params"]).contains("EXILE"))
		if out:
			r._effects.append({"kind": "PLOT_CARDS", "params": {}})
		return out
	return false


## "~ gets +2/+0 and gains flying." (with no "until": for good)
static func _forever(r: OracleIr, s: String) -> bool:
	var m := _m("^~ gets ([+-]\\d+)/([+-]\\d+)(?: and gains ([a-z ,]+))?$", s)
	if m == null:
		return false
	var kws: Array = r._keywords(m.get_string(3)) if m.get_string(3) != "" else []
	if m.get_string(3) != "" and kws.is_empty():
		return false
	## ("~ gets +2/+1 and creatures you control gain haste until end of turn": both only until then)
	var at := r._ability_text.to_lower().find(s.to_lower() + " and ")
	if at >= 0 and r._ability_text.substr(at).get_slice(".", 0).to_lower().contains("until "):
		return false
	r._effects.append({"kind": "PUMP", "params": {"self": true, "power": int(m.get_string(1)), "toughness": int(m.get_string(2)), "keywords": kws, "duration": "PERMANENT"}})
	return true


# --- Sentences that belong together -----------------------------------------------------------------------------------------------------

## How many of `sentences` from `i` on were read here (0 = none). `from` is where the effects of this text began.
static func chain(r: OracleIr, sentences: Array, i: int, from: int) -> int:
	var s := str(sentences[i])
	var low := s.to_lower()
	if low.contains("choose") and i + 1 < sentences.size():
		var used := _choice(r, sentences, i)
		if used == 0:
			used = _number(r, sentences, i)
		return used if used != 0 else _becomes_chosen(r, sentences, i)
	if (low.contains("pay any amount of ") or low.contains("you may tap x ") or low.contains("you may sacrifice x ")) and i + 1 < sentences.size():
		return _any_amount(r, sentences, i)
	## "Exile it at end of combat, then return it to the battlefield transformed under your control." (all of it then)
	var trip := _m("^exile (it|~) at end of combat, then return it to the battlefield transformed under (your|its owner's) control$", s)
	if trip != null:
		if trip.get_string(1) == "it" and not r._it_ref().has("self"):
			return 0
		r._effects.append({"kind": "LATER", "params": {"step": "END_COMBAT", "whose": "ANY", "ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [],
			"effects": [{"kind": "BLINK_TRANSFORM", "params": {"control": "OWNER" if trip.get_string(2) != "your" else ""}}], "restrictions": [], "text": s}}})
		return 1
	if low.contains("flips a coin") and i + 1 < sentences.size():
		return _their_coin(r, sentences, i)

	if i + 1 < sentences.size() and _m("^its power is equal to ", str(sentences[i + 1])) != null:
		return _sized_token(r, sentences, i)
	if low.contains("repeat this process") and i > 0:
		return 1 if _repeated(r, s, from) else 0
	var following := _m("^repeat the following process (?:(\\w+) (?:more )?times|once)$", s)
	if following != null and i + 1 < sentences.size():
		var n: Variant = 1 if following.get_string(1) == "" else r._amt(following.get_string(1))
		var e0 := r._effects.size()
		var t0 := r._targets.size()
		if n != null and not (n is int and int(n) <= 0) and _rest(r, ". ".join(PackedStringArray(sentences.slice(i + 1)))) and r._targets.size() == t0:
			var inner := r._effects.slice(e0)
			r._effects.resize(e0)
			r._effects.append({"kind": "REPEAT", "params": {"n": n, "do": inner}})
			return sentences.size() - i
		r._effects.resize(e0)
		r._targets.resize(t0)
	return 0


## The text read as a whole, nothing left out. (What the reader keeps about the text it is in stays as it was.)
static func _rest(r: OracleIr, text: String) -> bool:
	var kept := [r._ability_text, r._prev_start, r._cur_start]
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	var good := r._read_effects(text) and r._effects.size() > e0 and not r._effects.slice(e0).any(func(fx: Dictionary) -> bool: return str(fx).contains("NOTE_UNREAD"))
	r._ability_text = kept[0]
	r._prev_start = kept[1]
	r._cur_start = kept[2]
	if not good:
		r._effects.resize(e0)
		r._targets.resize(t0)
	return good


const CHOSEN := "\\b(?:(?:the|that) chosen (?:quality|kind|type|ability|number)|of the chosen|that (?:ability|type|kind|number)|(?:the|that) (?:chosen )?number|that many)\\b"


## [[word, [[pattern, replacement], ...]], ...]: what "Choose <words>" offers, and how each word reads in the text after it.
static func _offers(r: OracleIr, words: String, rest: String) -> Array:
	var w := words.to_lower()
	var out: Array = []
	if w == "odd or even":
		for one in ["odd", "even"]:
			out.append([one, [["\\bwith (mana value|power|toughness)s? of the chosen quality\\b", "with an %s $1" % one]]])
		return out
	if w == "land or nonland":
		for kind in ["land", "nonland"]:
			out.append([kind, [["\\bcards? of the chosen kind\\b", kind + " card"]]])
		return out
	var types: Array = []
	if w in ["a card type", "a permanent type"]:
		types = PERMANENT_TYPES if w == "a permanent type" or rest.to_lower().contains("permanent") else CARD_TYPES
	elif _m("^(?:%s)(?:, (?:%s))*,? or (?:%s)$" % ["|".join(CARD_TYPES), "|".join(CARD_TYPES), "|".join(CARD_TYPES)], w) != null:
		types = Array(w.replace(", or ", ", ").replace(" or ", ", ").split(", "))
	for t in types:
		var many := "sorceries" if t == "sorcery" else str(t) + "s"
		out.append([t, [["\\bcards of (?:the chosen|that) type\\b", "%s cards" % t], ["\\bcard of (?:the chosen|that) type\\b", "%s card" % t],
			["\\bpermanents of (?:the chosen|that) type\\b", many], ["\\bpermanent( of their choice)? of (?:the chosen|that) type\\b", "%s$1" % t]]])
	if not out.is_empty():
		return out
	if w in ["a land type", "a basic land type"]:
		for l in (LAND_TYPES if w == "a land type" else LAND_TYPES.slice(0, 5)):
			out.append([l, [["\\b(snow )?landwalk of the chosen type\\b", "$1%swalk" % str(l).to_lower()]]])
		return out
	## "choose first strike, vigilance, or lifelink": "that ability"
	var kws := Array(w.replace(", or ", ", ").replace(" or ", ", ").split(", "))
	if kws.size() > 1 and kws.all(func(k: String) -> bool: return not r._keywords(k).is_empty()):
		for k in kws:
			out.append([k, [["\\b(?:that|the chosen) ability\\b", k]]])
	return out


## "Choose odd or even. Destroy each creature with mana value of the chosen quality.": the sentences after it are read once for every word, each
## time saying that word. All of them must read, and be about the same targets.
static func _choice(r: OracleIr, sentences: Array, i: int) -> int:
	var m := _m("^(?:then )?(you may )?choose (.+)$", str(sentences[i]))
	if m == null:
		return 0
	var last := -1
	for k in range(i + 1, sentences.size()):
		if _m(CHOSEN, str(sentences[k])) != null:
			last = k
	if last < 0:
		return 0
	var text := ". ".join(PackedStringArray(sentences.slice(i + 1, last + 1)))
	var may := m.get_string(1) != ""
	if may:
		var then := _m("^if you do, (.+)$", text)
		if then == null:
			return 0
		text = then.get_string(1).substr(0, 1).to_upper() + then.get_string(1).substr(1)
	var offers := _offers(r, m.get_string(2), text)
	if offers.is_empty():
		return 0
	r._pay_links += 1
	var link := "pick_%d" % r._pay_links
	var ask := {"kind": "PICK_ONE", "params": {"link": link, "prompt": "Choose %s." % m.get_string(2), "options": offers.map(func(o: Array) -> String: return str(o[0]))}}
	if may:
		(ask["params"] as Dictionary)["optional"] = true
	var e0 := r._effects.size()
	var before := r._effects.duplicate(true)
	var slots := r._targets.duplicate(true)
	var all: Array = []
	var aims: Variant = null
	for o in offers.size():
		var said := text
		for sub in offers[o][1]:
			said = _sub(str(sub[0]), said, str(sub[1]))
		said = _sub("\\ba (?=(?:artifact|enchantment|instant|even|odd)\\b)", said, "an ")
		r._effects = before.duplicate(true)
		r._effects.append(ask.duplicate(true))
		r._targets = slots.duplicate(true)
		if said == text or _m(CHOSEN, said) != null or not _rest(r, said) or (aims != null and str(aims) != str(r._targets)):
			r._effects = before
			r._targets = slots
			return 0
		aims = r._targets.duplicate(true)
		for fx in r._effects.slice(e0 + 1):
			((fx as Dictionary)["params"] as Dictionary)["if_picked"] = {"link": link, "is": o}
			all.append(fx)
	r._effects = before
	r._effects.append(ask)
	r._effects.append_array(all)
	return last - i + 1


## "Choose a number between 0 and 13. Each player sacrifices that many creatures.": read with X for the number
static func _number(r: OracleIr, sentences: Array, i: int) -> int:
	var m := _m("^(?:then )?choose a number(?: between (\\d+) and (\\d+))?$", str(sentences[i]))
	if m == null or r._x_override != null:
		return 0
	var last := -1
	for k in range(i + 1, sentences.size()):
		if _m(CHOSEN, str(sentences[k])) != null:
			last = k
	if last < 0:
		return 0
	var text := ". ".join(PackedStringArray(sentences.slice(i + 1, last + 1)))
	if _m("\\bx\\b", text) != null:
		return 0
	text = _sub("\\bgreater than or equal to (?:the chosen|that) number\\b", text, "x or greater")
	text = _sub("\\bless than or equal to (?:the chosen|that) number\\b", text, "x or less")
	text = _sub("\\bequal to (?:the chosen|that|the) number\\b", text, "x")
	text = _sub("\\b(?:(?:the chosen|that) number|that many)\\b", text, "x")
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	var p := {"min": int(m.get_string(1)), "max": int(m.get_string(2))} if m.get_string(1) != "" else {}
	r._effects.append({"kind": "PICK_NUMBER", "params": p})
	r._x_override = {"expr": "PICKED_NUMBER"}
	var good := _rest(r, text) and str(r._effects.slice(e0 + 1)).contains("PICKED_NUMBER") and not str(r._effects.slice(e0 + 1)).contains("\"expr\": \"X\"")
	r._x_override = null
	if good:
		return last - i + 1
	r._effects.resize(e0)
	r._targets.resize(t0)
	return 0


## "Choose a basic land type. Each land you control becomes that type until end of turn.", "Choose a creature type other than Wall. Target
## creature becomes that type until end of turn."
static func _becomes_chosen(r: OracleIr, sentences: Array, i: int) -> int:
	var m := _m("^choose a (basic land|creature) type(?: other than ([A-Z][a-z]+))?$", str(sentences[i]))
	var now := _m("^(.+ becomes) that type( until end of turn)$", str(sentences[i + 1]))
	if m == null or now == null or _m("\\bthat type\\b", ". ".join(PackedStringArray(sentences.slice(i + 2)))) != null:
		return 0
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	if r._clause("%s the %s type of your choice%s" % [now.get_string(1), m.get_string(1).to_lower(), now.get_string(2)]) and r._effects.size() == e0 + 1 and str((r._effects[e0] as Dictionary)["kind"]) == "PUMP":
		if m.get_string(2) != "":
			((r._effects[e0] as Dictionary)["params"] as Dictionary)["pick_not"] = m.get_string(2)
		return 2
	r._effects.resize(e0)
	r._targets.resize(t0)
	return 0


## "Create a black Spirit creature token. Its power is equal to that creature's power and its toughness is equal to that creature's toughness."
static func _sized_token(r: OracleIr, sentences: Array, i: int) -> int:
	var m := _m("^create an? ((?:(?:white|blue|black|red|green|colorless)(?: and )?)+) (.+ creature token.*)$", str(sentences[i]))
	var size := _m("^its power is equal to (.+?) and its toughness is equal to (.+)$", str(sentences[i + 1]))
	if m == null or size == null:
		return 0
	var p: Variant = r._amount_phrase(size.get_string(1).to_lower())
	var t: Variant = r._amount_phrase(size.get_string(2).to_lower())
	var e0 := r._effects.size()
	if p == null or t == null or not r._clause("create a 1/1 %s %s" % [m.get_string(1), m.get_string(2)]) or r._effects.size() != e0 + 1:
		r._effects.resize(e0)
		return 0
	((r._effects[e0] as Dictionary)["params"] as Dictionary)["pt_each"] = [p, t]
	return 2


## "You may pay any amount of life. If you do, draw that many cards.", "you may pay any amount of {R}. When you do, it deals that much damage ..."
## Every X in what was read becomes the number picked just before.
static func _number_for_x(v: Variant) -> void:
	if v is Array:
		for one in v:
			_number_for_x(one)
	elif v is Dictionary:
		if str((v as Dictionary).get("expr", "")) == "X":
			(v as Dictionary)["expr"] = "PICKED_NUMBER"
		for k in v:
			_number_for_x((v as Dictionary)[k])


static func _any_amount(r: OracleIr, sentences: Array, i: int) -> int:
	var m := _m("^(?:then )?(you may )?pay any amount of (life|\\{[WUBRGC]\\})$", str(sentences[i]))
	## "You may tap X untapped Myr you control. If you do, ~ gets +X/+0 ...", "you may sacrifice X Foods. When you do, up to X target ..."
	var some := _m("^(?:then )?you may (tap|sacrifice) x (.+)$", str(sentences[i])) if m == null else null
	var then := _m("^(if you do|when you do), (.+)$", str(sentences[i + 1]))
	if (m == null and some == null) or then == null or r._x_override != null or (m != null and _m("\\bx\\b", then.get_string(2)) != null):
		return 0
	var said := _sub("\\bthat (?:many|much)\\b", then.get_string(2), "x")
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	r._pay_links += 1
	var link := "paid_%d" % r._pay_links
	if some != null:
		var q := r._group_of(some.get_string(2))
		if q.is_empty() or not r.words_known(q):
			return 0
		if some.get_string(1).to_lower() == "sacrifice":
			q["controller"] = "SOURCE_CONTROLLER"
		r._effects.append({"kind": "DO_SOME", "params": {"act": some.get_string(1).to_upper(), "query": q, "any": true, "who": "CONTROLLER", "counts": true, "did_link": link}})
	else:
		r._effects.append({"kind": "PAY_ANY", "params": {"what": m.get_string(2).to_upper(), "link": link}})
	r._x_override = {"expr": "PICKED_NUMBER"}
	var good := some != null or said != then.get_string(2)
	if good and then.get_string(1).to_lower() == "when you do":
		## (its own ability, with the number it was put on the stack with)
		var later := r._reflexive(said)
		good = not later.is_empty()
		if good:
			r._effects.append(later)
	elif good:
		good = r._clause(said)
	r._x_override = null
	if some != null:
		_number_for_x(r._effects.slice(e0 + 1))
		_number_for_x(r._targets.slice(t0))
	if good and r._effects.size() > e0 + 1 and str(r._effects.slice(e0 + 1)).contains("PICKED_NUMBER") and not str(r._effects.slice(e0 + 1)).contains("NOTE_UNREAD"):
		for k in range(e0 + 1, r._effects.size()):
			var p: Dictionary = (r._effects[k] as Dictionary)["params"]
			if not p.has("if_link"):
				p["if_link"] = link
		return 2
	r._effects.resize(e0)
	r._targets.resize(t0)
	return 0


## "Whenever a player casts a spell, that player flips a coin. If they lose the flip, counter that spell.", "each player flips a coin. Each
## player whose coin comes up tails sacrifices a creature of their choice."
static func _their_coin(r: OracleIr, sentences: Array, i: int) -> int:
	var next := str(sentences[i + 1])
	var each := _m("^each (player|opponent) flips a coin$", str(sentences[i]))
	if each != null:
		var then := _m("^each %s whose coin comes up (heads|tails) (.+)$" % each.get_string(1), next)
		if then == null:
			return 0
		var inner := r._seat_effect("each " + each.get_string(1).to_lower(), false, r._VERBS.get(then.get_string(2).get_slice(" ", 0).to_lower(), "?") + " " + then.get_string(2).get_slice(" ", 1)
			+ then.get_string(2).substr((then.get_string(2).get_slice(" ", 0) + " " + then.get_string(2).get_slice(" ", 1)).length()), "", "")
		if inner.is_empty():
			return 0
		r._pay_links += 1
		var link := "coin_%d" % r._pay_links
		var todo: Array = (inner["params"] as Dictionary)["do"]
		for fx in todo:
			((fx as Dictionary)["params"] as Dictionary)["if_link" if then.get_string(1).to_lower() == "heads" else "if_not_link"] = link
		todo.push_front({"kind": "FLIP_COIN", "params": {"link": link, "as_seat": true}})
		r._effects.append(inner)
		return 2
	if _m("^(?:that player|they) flips a coin$", str(sentences[i])) == null or not r._player_event or not r._targets.is_empty():
		return 0
	var lost := _m("^if (?:they|that player) (win|wins|lose|loses) the flip, (.+)$", next)
	if lost == null:
		return 0
	var e0 := r._effects.size()
	r._pay_links += 1
	var coin := "coin_%d" % r._pay_links
	r._effects.append({"kind": "FLIP_COIN", "params": {"link": coin, "who": "TRIGGER_PLAYER"}})
	if not r._clause(lost.get_string(2)) or r._effects.size() == e0 + 1:
		r._effects.resize(e0)
		return 0
	for k in range(e0 + 1, r._effects.size()):
		((r._effects[k] as Dictionary)["params"] as Dictionary)["if_link" if lost.get_string(1).to_lower().begins_with("win") else "if_not_link"] = coin
	return 2


## "Repeat this process once.", "Repeat this process six more times.", "If you win, repeat this process.": what this text did so far, again
static func _repeated(r: OracleIr, s: String, from: int) -> bool:
	var m := _m("^(?:(?:then )?(if .+?|you may), )?(you may )?repeat this process( once| (\\w+) more times| any number of times)?$", s)
	if m == null or r._effects.size() <= from:
		return false
	var had := r._effects.size()
	if r._effects.slice(from).any(func(fx: Dictionary) -> bool: return str(fx).contains("NOTE_UNREAD") or str(fx["kind"]) in ["SELF_EXILE_ON_RESOLVE", "REFLEXIVE", "MODAL"]):
		return false
	var e0 := r._effects.size()
	var n := 0
	if m.get_string(3).to_lower() == " once":
		n = 1
	elif m.get_string(4) != "":
		n = OracleIr._num(m.get_string(4))
		if n <= 0:
			return false
	var gate := {}
	if m.get_string(1).to_lower().begins_with("if"):
		## (the same "if you win", "if you do" an ordinary sentence would have)
		if not r._clause(m.get_string(1) + ", draw a card") or r._effects.size() != e0 + 1:
			return false
		gate = ((r._effects[e0] as Dictionary)["params"] as Dictionary).duplicate(true)
		gate.erase("n")
		gate.erase("who")
		r._effects.resize(e0)
		if gate.is_empty():
			return false
	elif n == 0 and m.get_string(2) == "":
		return false
	## (after "if you do" was read: what it hangs on is noted on the effects before it)
	var before := r._effects.slice(from, had).duplicate(true)
	var p := {"do": before}
	if m.get_string(2) != "":
		r._pay_links += 1
		var link := "may_%d" % r._pay_links
		var ask := {"kind": "MAY", "params": {"link": link, "prompt": "Repeat this process?", "people_only": true, "bot_declines": true}}
		(ask["params"] as Dictionary).merge(gate)
		r._effects.append(ask)
		before.append(ask.duplicate(true))
		gate = {"if_link": link}
	if n > 0:
		p["n"] = n
	p.merge(gate)
	r._effects.append({"kind": "AGAIN", "params": p})
	return true
