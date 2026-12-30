extends "res://engine/cards/reading.gd"
## Rules text that is still left after HeronWords, asked after it. What these write is carried out by engine/abilities/ibis_effects.gd.
## (Rewordings go in TernWords.TEXT_SAME.) Whole lines of permanents are in IbisLines (ibis_lines.gd).
## No class_name: preload it (HeronWords.IbisWords).

const KiteWords := preload("res://engine/cards/kite_words.gd")

const IbisLines := preload("res://engine/cards/ibis_lines.gd")


static func sentence(r: OracleIr, s: String) -> bool:
	return _one_piece(r, s) or _aimed(r, s) or _afterwards(r, s) or KiteWords.sentence(r, s)


## Sentences that say it all: [words, effects [[kind, params]], targets [[kind, query, more]]]. In the params "$1" is the number in the first group,
## "$w1" the words in it, "#0" the first of these targets ("TARGET_#0" for the player in it).
const PIECES := [
	## what everybody gives up or gets
	["^artifacts, creatures, and lands are sacrificed in an order you choose, one, then two, then three by each player$", [["RITE", {}]], []],
	["^each player gives up a third of their life, hand, creatures, and lands, rounded up$", [["POX", {}]], []],
	["^each player puts the permanent cards among as many cards from the top of their library as they control nonland permanents onto the battlefield and the rest into their graveyard$",
		[["OVER_TOP", {}]], []],
	["^one of two piles of each player's nontoken lands, picked by an opponent, is destroyed and the other tapped$", [["SPLIT_LANDS", {}]], []],
	["^an opponent splits up to (\\w+) target creature cards exiled from graveyards into two piles, one of which you put onto the battlefield under your control and the rest into their owners' graveyards$",
		[["EXILE_CARD", {"target": "#0", "each_target": "#0"}], ["PARLEY", {}]], [["CARD_IN_ZONE", {"zone": "GRAVEYARD", "type": "creature"}, {"optional": true, "times": "$1"}]]],
	["^reveal the top (\\w+) cards of your library, of which each opponent in turn picks a different nonland card for your hand, the rest going to the bottom in a random order$",
		[["SHOW", {"n": "$1", "reveal": true, "tally": "shown"}], ["INSIGHTS", {}], ["SHOWN_PUT", {"cards": "ALL", "to": "BOTTOM", "order": "RANDOM"}]], []],
	["^exile the top (\\w+) cards of your library, again and again until the last of them is a land card, for a 1/1 red warrior creature token per nonland card$",
		[["RALLY", {"n": "$1", "spec": {"p": "1", "t": "1", "colors": ["R"], "subtypes": ["Warrior"], "keywords": [], "artifact": false}}]], []],

	## bidding
	["^each player may bid life, starting with any bid of yours, and the high bidder loses that much life and draws (\\w+) cards$",
		[["BID", {"start": "ANY", "then": [{"kind": "DRAW", "params": {"n": "$1", "who": "WINNER"}}]}]], []],
	["^each player may bid life, starting with a bid of (\\d+) from you, and the high bidder loses that much life and gains control of target creature$",
		[["BID", {"start": "$1", "then": [{"kind": "GAIN_CONTROL", "params": {"target": "#0", "who": "WINNER", "duration": "PERMANENT"}}]}]], [["PERMANENT", {"type": "creature"}, {}]]],
	["^you and target spell's controller bid life, starting with a bid of (\\d+) from you, the high bidder loses that much life, and winning counters the spell$",
		[["BID", {"start": "$1", "against": "#0", "then": [{"kind": "COUNTER_SPELL", "params": {"target": "#0"}}], "only_you": true}]], [["SPELL_ON_STACK", {}, {}]]],

	## someone else decides
	["^an opponent keeps (\\w+) of up to (\\w+) target cards in your graveyard there and the rest return to your hand, or all of them do while you control an? (\\w+) planeswalker$",
		[["FOE_SORTS", {"n": "$1", "picked": "STAY", "rest": "HAND", "all_if": {"controls": {"type": "planeswalker", "subtype": "$k3", "controller": "SOURCE_CONTROLLER"}, "min": 1}}]],
		[["CARD_IN_ZONE", {"zone": "GRAVEYARD", "controller": "SOURCE_CONTROLLER"}, {"optional": true, "times": "$2"}]]],
	["^an opponent sends one of up to two target creature cards in your graveyard to your hand and the other comes back under your control with haste until the next end step$",
		[["FOE_SORTS", {"n": 1, "picked": "HAND", "rest": "BATTLEFIELD"}], ["PUMP", {"each": {"just_moved": true}, "power": 0, "toughness": 0, "keywords": ["Haste"], "duration": "PERMANENT"}],
			["DELAY", {"step": "END", "whose": "ANY", "action": "EXILE", "ref": "LAST_MOVED"}]],
		[["CARD_IN_ZONE", {"zone": "GRAVEYARD", "type": "creature", "controller": "SOURCE_CONTROLLER"}, {"optional": true, "times": 2}]]],
	["^search your library for up to (\\w+) monocolored cards with different names, one of which an opponent shuffles back, and cast the others for free from exile$",
		[["SEEK", {"different": "name", "opp": {"n": 1, "who": "OPPONENT"}, "parts": [{"n": "CHOSEN", "to": "SHUFFLE"}, {"n": "REST", "to": "EXILE"}],
			"picks": [{"filter": {"monocolored": true}, "n": "$1", "up_to": true}], "reveal": true, "zones": ["LIBRARY"]}], ["CAST_EXILED", {"cards": "ALL", "any": true}]], []],
	["^name a nonland card and a number, and target player whose library has exactly that many of them takes (\\d+) damage and shuffles$",
		[["NAME_CARD", {"filter": {"not_type": "land"}}], ["MINDBLAZE", {"target": "#0", "n": "$1"}]], [["PLAYER", {}, {}]]],

	## off the top
	["^the owner of target nonenchantment permanent shuffles it into their library, then exiles the top card of it, a land for the battlefield or else a spell they may cast for free$",
		[["TUCK", {"target": "#0", "where": "shuffle"}], ["FREE_PLAY", {"from": "TOP", "who": "OWNER_OF_TARGET_#0", "may": true}]], [["PERMANENT", {"not_type": "enchantment"}, {}]]],
	["^exile all creatures you control, then put as many creature cards from the top of your library onto the battlefield and shuffle the rest back$",
		[["EXILE_ALL", {"query": {"type": "creature", "controller": "SOURCE_CONTROLLER"}, "tally": "gone"}],
			["SHOW", {"reveal": true, "tally": "shown", "found": "found", "until": {"n": {"expr": "TALLY", "key": "gone"}, "filter": {"type": "creature"}}}],
			["SHOWN_PUT", {"cards": "PICKED", "to": "BATTLEFIELD"}], ["SHOWN_PUT", {"cards": "ALL", "to": "SHUFFLE"}]], []],
	["^you may put a land card from among them onto the battlefield, and cast a spell of each nonland card type from among them for free this turn$",
		[["AUGURY", {}]], []],

	## fights and odds

	["^all attackers leave combat, untap, and attack somebody else in an additional combat phase after this one$", [["ABOUT_FACE", {}]], []],
	["^flip a coin for a source you control, whose next damage this turn is doubled if you win and prevented if you lose$", [["CHANCE", {}]], []],

	["^destroy target creature, leaving its controller two tokens of half its size$", [["HALVED", {"target": "#0"}]], [["PERMANENT", {"type": "creature"}, {}]]],

]


static func _one_piece(r: OracleIr, s: String) -> bool:
	for row in PIECES:

		var m := _m(str(row[0]), s)
		if m == null:
			continue
		var slots: Array = []
		for t in row[2]:
			var i := int(r._add_target(str(t[0]), _fill(t[1], m, slots)))
			if i < 0:
				return false
			var more: Dictionary = _fill(t[2], m, slots)
			## ("up to three target ...": so many slots of one)
			var times := int(more.get("times", 1))
			more.erase("times")
			(r._targets[i] as Dictionary).merge(more, true)
			slots.append(i)
			for _again in times - 1:
				var j := int(r._add_target(str(t[0]), _fill(t[1], m, slots)))
				(r._targets[j] as Dictionary).merge(more, true)
		for fx in row[1]:
			_add(r, str(fx[0]), _fill(fx[1], m, slots))
		return true
	return false


## The same with what the words said put in: "$1" a number, "$w1" words, "$k1" a subtype, "#0" a target's number.
static func _fill(v: Variant, m: RegExMatch, slots: Array) -> Variant:
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _fill(v[k], m, slots)
		return d
	if v is Array:
		return (v as Array).map(func(x: Variant) -> Variant: return _fill(x, m, slots))
	if not v is String or (not (v as String).contains("$") and not (v as String).contains("#")):
		return v
	var t := v as String
	if t.begins_with("$w"):
		return m.get_string(int(t.substr(2))).to_lower()
	if t.begins_with("$k"):
		return SubtypeDb.canonical(m.get_string(int(t.substr(2))))
	if t.begins_with("$"):
		return OracleIr._num(m.get_string(int(t.substr(1))))
	for i in slots.size():
		if t == "#%d" % i:
			return int(slots[i])
		t = t.replace("#%d" % i, str(slots[i]))
	return t


## About what was targeted before.
static func _aimed(r: OracleIr, s: String) -> bool:
	## "target attacking Vampire that isn't a Demon becomes a Demon in addition to its other types"
	var m := _m("^(target .+?) that isn't an? (\\w+) becomes an? \\2 in addition to its other types$", s)
	if m != null:
		var kind := SubtypeDb.canonical(m.get_string(2))
		var at := _aim(r, m.get_string(1)) if SubtypeDb.is_creature_type(kind) else -1
		if at < 0:
			return false
		var q: Dictionary = r._targets[at].get_or_add("query", {})
		q["none"] = (q.get("none", []) as Array) + [{"subtype": kind}]
		return _add(r, "PUMP", {"target": at, "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT", "change": {"creature_add": [kind]}})
	## "reveal cards from the top of your library until you reveal a Doctor card, a card with doctor's companion, or a Vehicle card"
	m = _m("^(reveal cards from the top of your library until you reveal an? (\\w+)) card, a card with ([a-z' ]+?), or an? (\\w+) card$", s)
	if m != null:
		var from := r._effects.size()
		if not _said(r, "%s or %s card" % [m.get_string(1), m.get_string(4)]):
			return false
		var show := _of_kind(r, ["SHOW"], from)
		if not show.has("until"):
			return false
		show["until"]["filter"] = {"any": [show["until"]["filter"], {"keyword": OracleIr._cap(m.get_string(3))}]}
		return true
	## "At end of combat, tap each creature that was blocked by one of those creatures this turn and it doesn't untap during its controller's next untap step."
	if _m("^at end of combat, tap each creature that was blocked by one of those creatures this turn and it doesn't untap during its controller's next untap step$", s) != null:
		var slots := range(r._targets.size()).filter(func(i: int) -> bool: return str(r._targets[i]["kind"]) == "PERMANENT")
		return not slots.is_empty() and _add(r, "LATER", {"step": "END_COMBAT", "whose": "ANY", "ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [],
			"restrictions": [], "effects": [{"kind": "HOLD_FOES", "params": {"slots": slots}}]}})
	## "When ~ leaves the battlefield this turn, sacrifice that creature. When the creature leaves the battlefield this turn, sacrifice ~."
	if _m("^~ and that creature share their fate this turn, each sacrificed once the other leaves the battlefield$", s) != null:
		return _it(r) >= 0 and _add(r, "TETHER", {"target": _it(r), "gone": "SELF"}) and _add(r, "TETHER", {"target": _it(r), "gone": "IT"})
	## "until your next turn, those permanents can't attack or block and their activated abilities can't be activated" (what the damage was divided among)
	if _m("^that permanent can't attack, block, or be activated until your next turn$", s) != null:
		return _it(r) >= 0 and _add(r, "PUMP", {"target": _it(r), "power": 0, "toughness": 0, "keywords": ["Can't attack", "Can't block", "Can't activate abilities"], "duration": "UNTIL_YOUR_NEXT_TURN"})
	## (Hunted by The Family)
	m = _m("^the controllers of up to (\\w+) target creatures you don't control each face a villainous choice of having it become a 1/1 white human with no abilities or letting you copy it$", s)
	if m != null:
		for i in OracleIr._num(m.get_string(1)):
			var at := int(r._add_target("PERMANENT", {"type": "creature", "controller": "OPPONENT"}))
			(r._targets[at] as Dictionary)["optional"] = true
			_add(r, "AS_PLAYERS", {"who": "CONTROLLER_OF_TARGET_%d" % at, "link": "hunted", "do": [{"kind": "VILLAINOUS_CHOICE", "params": {
				"a": [{"kind": "PUMP", "params": {"target": at, "power": 0, "toughness": 0, "keywords": [], "lose_all": true, "base_pt": [1, 1], "duration": "PERMANENT",
					"change": {"creature_set": ["Human"], "color_set": ["W"]}}}], "a_text": "Your creature becomes a 1/1 white Human and loses all abilities",
				"b": [{"kind": "CREATE_TOKEN", "params": {"copy_of": "TARGET_%d" % at, "count": 1, "tapped": false}}], "b_text": "Your opponent creates a token that's a copy of it"}}]})
		return true
	## (Jailbreak)
	if _m("^target permanent card in an opponent's graveyard comes back under their control, and then up to one target permanent card of yours that costs no more$", s) != null:
		var theirs := int(r._add_target("CARD_IN_ZONE", {"zone": "GRAVEYARD", "permanent": true, "controller": "OPPONENT"}))
		return theirs >= 0 and _add(r, "GRAVE_CARD_MOVE", {"target": theirs, "to": "BATTLEFIELD", "did_link": "did_1"}) and _add(r, "REFLEXIVE", {"if_link": "did_1", "ability": {
			"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "restrictions": [], "text": "Return up to one target permanent card with equal or lesser mana value from your graveyard to the battlefield.",
			"targets": [{"id": 0, "kind": "CARD_IN_ZONE", "count": 1, "optional": true, "query": {"zone": "GRAVEYARD", "permanent": true, "controller": "SOURCE_CONTROLLER", "limits": {"mv_max": {"expr": "LAST_MOVED_MV"}}}}],
			"effects": [{"kind": "RETURN_FROM_GRAVEYARD", "params": {"target": 0, "to": "BATTLEFIELD"}}]}})
	## (Transforming Flourish, Shape Anew)
	m = _m("^(destroy) (target .+?), whose controller then exiles cards from the top of their library until a nonland card they may cast for free$", s)
	if m != null:
		var gone := _aim(r, m.get_string(2))
		var who := "CONTROLLER_OF_TARGET_%d" % gone
		return gone >= 0 and _add(r, "DESTROY", {"target": gone, "did_link": "did_1"}) and _add(r, "EXILE_UNTIL", {"who": who, "filter": {"not_type": "land"}, "if_link": "did_1"}) \
			and _add(r, "CAST_EXILED", {"who": who, "n": 1, "if_link": "did_1"})
	m = _m("^the controller of (target artifact) sacrifices it, then puts the first artifact card from the top of their library onto the battlefield and shuffles the others back$", s)
	if m != null:
		var shaped := _aim(r, m.get_string(1))
		var by := "CONTROLLER_OF_TARGET_%d" % shaped
		return shaped >= 0 and _add(r, "SACRIFICE", {"target": shaped}) and _add(r, "SHOW", {"who": by, "reveal": true, "tally": "shown", "found": "found", "until": {"n": 1, "filter": {"type": "artifact"}}}) \
			and _add(r, "SHOWN_PUT", {"by": "OWNER", "cards": "PICKED", "to": "BATTLEFIELD", "under": "OWNER"}) and _add(r, "SHOWN_PUT", {"by": "OWNER", "cards": "ALL", "to": "SHUFFLE"})
	## (Stolen Uniform)
	if _m("^target creature you control wears target equipment, yours until end of turn$", s) != null:
		var host := int(r._add_target("PERMANENT", {"type": "creature", "controller": "SOURCE_CONTROLLER"}))
		var gear := int(r._add_target("PERMANENT", {"subtype": "Equipment"}))
		return host >= 0 and gear >= 0 and _add(r, "GAIN_CONTROL", {"target": gear, "duration": "END_OF_TURN"}) and _add(r, "ATTACH", {"what": {"target": gear}, "to": {"target": host}}) \
			and _add(r, "TETHER", {"target": gear, "gone": "LOST", "act": "UNATTACH_YOURS"})
	## (Duel for Dominance: the two creatures were just chosen)
	m = _m("^the creature you control gets a \\+1/\\+1 counter, given (.+), and the two fight$", s)
	if m != null:
		var n := r._targets.size()
		var cond := _cond(r, m.get_string(1))
		return n >= 2 and not cond.is_empty() and _add(r, "PUT_COUNTER", {"target": n - 2, "name": "+1/+1", "n": 1, "if_cond": cond}) and _add(r, "FIGHT", {"a": n - 2, "b": n - 1})
	return false


## What follows something that was just done.
static func _afterwards(r: OracleIr, s: String) -> bool:
	## (Vanish into Memory: the size it has as it's back)
	if _m("^that card returns under its owner's control at the beginning of your next upkeep, at the price of cards from your hand equal to that creature's toughness$", s) != null:
		if r._later(["At the beginning of your next upkeep, return that card to the battlefield under its owner's control"], 0) != 1:
			return false
		var later := _last(r, "LATER")
		if later.is_empty():
			return false
		(later["ability"]["effects"] as Array).append({"kind": "DISCARD", "params": {"who": "CONTROLLER", "n": {"expr": "BACK_TOUGHNESS"}}})
		return true
	## (Beseech the Mirror: the card just exiled face down)
	var bargain := _m("^the exiled card can be cast for free at mana value (\\d+) or less when bargained, else it goes into your hand$", s)
	if bargain != null:
		return _add(r, "CAST_EXILED", {"cards": "ALL", "n": 1, "filter": {"mv_max": int(bargain.get_string(1))}, "if_cond": {"mark": "bargained"}}) and _add(r, "EXILED_REST", {"cards": "ALL", "to": "HAND"})
	## (End-Blaze Epiphany)
	if _m("^exile cards from the top of your library equal to its power, one of which you choose and may play until the end of your next turn$", s) != null:
		return _add(r, "EXILE_TOP", {"n": {"expr": "TRIGGER_POWER"}, "link": true}) and _add(r, "PICK_EXILED", {"cards": "ALL", "n": 1}) and _add(r, "PERMIT", {"cards": "PICKED", "until": "NEXT_TURN"})
	## (The Five Doctors: onto the battlefield when kicked)
	var docs := _m("^(search your library and/or graveyard for up to \\w+ \\w+ cards, reveal them, and put them) into your hand, or when kicked onto the battlefield$", s)
	if docs != null:
		var at := r._effects.size()
		if not _said(r, docs.get_string(1) + " into your hand") or r._effects.size() != at + 1 or _last(r, "SEARCH").is_empty():
			return false
		var other := _last(r, "SEARCH").duplicate(true)
		_last(r, "SEARCH")["if_cond"] = {"not": {"was_kicked": true}}
		return _add(r, "SEARCH", other.merged({"to": "BATTLEFIELD", "if_kicked": true}, true))
	## (Judgment of Alexander: what the shield just made does back)
	if _m("^whenever damage from a creature is prevented this way, each commander creature you control deals damage equal to its power to that creature$", s) != null:
		var shield := _last(r, "SHIELD")
		if shield.is_empty():
			return false
		(shield.get_or_add("then", []) as Array).append({"from": {"q": {"type": "creature"}}, "effects": [{"kind": "COMMANDERS_STRIKE", "params": {}}]})
		return true
	## (Cait Sith: "When you exile a card this way, target creature you control gets +X/+0 until end of turn, where X is that card's mana value.")
	if _m("^when you exile a card this way, target creature you control gets a boost of the card's mana value in power until end of turn$", s) != null:
		var boost: Dictionary = r._reflexive("target creature you control gets +3/+0 until end of turn")
		if boost.is_empty():
			return false
		boost["params"]["ability"]["effects"][0]["params"]["power"] = {"expr": "EXILED_MV"}
		boost["params"]["ability"]["text"] = "Target creature you control gets +X/+0 until end of turn, where X is the exiled card's mana value."
		(boost["params"] as Dictionary)["if_exiled"] = {}
		r._effects.append(boost)
		return true
	## (Noble Heritage: "each player may put two +1/+1 counters on a creature they control. ...")
	if _m("^for each opponent who does, you gain protection from that player until your next turn$", s) != null:
		var each := _last(r, "AS_PLAYERS")
		if each.is_empty() or not bool(each.get("may", false)):
			return false
		(each.get_or_add("then", []) as Array).append({"kind": "WARDED_FROM", "params": {"until": "NEXT_TURN"}})
		return true
	## "you may remove a hit counter from a card that player owns in exile"
	var m := _m("^you may remove an? (\\w+) counter from a card that player owns in exile$", s)
	if m != null:
		return _add(r, "OFF_EXILED", {"name": m.get_string(1).to_lower(), "link": _next_link(r)})
	return false


static func amount(r: OracleIr, p: String) -> Variant:
	return KiteWords.amount(r, p)


static func count(r: OracleIr, p: String) -> Variant:
	## (Niv-Mizzet, Guildpact)
	if _m("^different color pairs among permanents you control that are exactly two colors$", p) != null:
		return {"expr": "COLOR_PAIRS"}
	## (Odric, Blood-Cursed)
	var m := _m("^abilities from among ([a-z, ]+?) found among creatures you control$", p)
	if m != null:
		var words := Array(m.get_string(1).replace(", and ", ", ").split(", ", false)).map(func(w: String) -> String: return OracleIr._cap(w.strip_edges()))
		return {"expr": "KW_FOUND", "words": words} if words.all(func(w: String) -> bool: return not KeywordDb.lookup(w).is_empty()) else null
	return KiteWords.count(r, p)


static func condition(r: OracleIr, t: String) -> Dictionary:
	## (Monument to Perfection)
	var m := _m("^there are (\\w+) or more lands with different names among the basic, sphere, and locus lands you control$", t)
	if m != null and OracleIr._num(m.get_string(1)) > 0:
		return {"controls": {"type": "land", "controller": "SOURCE_CONTROLLER", "any": [{"basic_land": true}, {"subtype": "Sphere"}, {"subtype": "Locus"}]}, "min": OracleIr._num(m.get_string(1)), "unlike": "name"}
	return KiteWords.condition(r, t)


static func header(r: OracleIr, h: String) -> Dictionary:
	## (Pirated Copy)
	if _m("^~ or another creature with the same name deals combat damage to a player$", h) != null:
		return {"on": "COMBAT_DAMAGE_TO_PLAYER", "scope": "ANY", "filter": {"type": "creature", "named_like": {"self": true}}}
	return KiteWords.header(r, h)


static func line(def: CardDefinition, t: String) -> Array:
	var got := IbisLines.line(def, t)
	return got if not got.is_empty() else KiteWords.line(def, t)
