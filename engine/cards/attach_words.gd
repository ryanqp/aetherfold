extends RefCounted

## Reads what cards say about attaching (CR 301.5, 303.4, 701.3): "attach X to Y", "unattach X", "return ~ to the battlefield attached to Y",
## "destroy all Auras attached to that creature", "for each Equipment attached to it", "as long as ~ is attached to a creature", "whenever an
## Aura becomes attached to ~". What the effects do is in engine/abilities/attach_effects.gd. OracleIr asks these last; like the other word
## files, `effect` appends effects and targets to that reader and says whether it understood.
## Preload this file, it has no class name: const AttachWords := preload("res://engine/cards/attach_words.gd").

const PLURAL := {"auras": "aura", "curses": "curse", "roles": "role", "runes": "rune", "permanents": "permanent", "creatures": "creature", "lands": "land"}
## Effects that put cards onto the battlefield, so "attached to ..." can be said of them.
const PUTS := ["BRING", "RETURN_SELF_FROM_GY", "RETURN_FROM_GRAVEYARD", "RETURN_DIED", "RETURN_MOVED", "SEARCH_LIBRARY", "SEARCH", "TAKE_CARDS", "MOVE_ZONE", "PUT_FROM_HAND",
	"RETURN_ALL_GY", "EXILED_REST", "SELF_RETURN", "RETURN_TRANSFORMED", "GRAVE_CARD_MOVE"]
const THAT := "it|him|her|that (?:creature|permanent|land|artifact|enchantment|aura|equipment|card|vehicle|planeswalker)"
const KINDS := "auras?|equipment|curses?|roles?|permanents?|auras? (?:and|or|and/or) equipment"


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func effect(r: OracleIr, s: String) -> bool:
	if _become(r, s):
		return true
	if _m("\\battach|\\bunattach", s) == null or s.contains("\""):
		return false
	var e0 := r._effects.size()
	var t0 := r._targets.size()
	for way in [_attach, _unattach, _onto, _those_on, _then_attach, _if_gear]:
		if (way as Callable).call(r, s):
			return true
		r._effects.resize(e0)
		r._targets.resize(t0)
	return false


# --- what and where ------------------------------------------------------------------------------------------------------------------------


## "Aura or Equipment you control" -> a query; {} when it isn't understood. Plurals are read as one of them.
static func kinds(r: OracleIr, text: String) -> Dictionary:
	var words: Array = []
	for w in text.to_lower().replace(" and/or ", " or ").replace(" and ", " or ").split(" ", false):
		words.append(PLURAL.get(str(w), str(w)))
	var said := " ".join(PackedStringArray(words)).trim_suffix(" on the battlefield")
	var q: Dictionary = r._general_query("target " + said)
	if q.is_empty() or not r.words_known(q):
		return {}
	q = q.duplicate(true)
	q.erase("permanent")
	return q


## A pronoun, "~", "that creature", "enchanted creature", "that token" as a reference (AttachEffects). {} when it could be about anything.
static func _ref(r: OracleIr, text: String) -> Dictionary:
	var low := text.strip_edges().to_lower()
	if low == "~":
		return {"self": true}
	if _m("^(?:the|that|those|each of those) (?:[a-z]+ )?tokens?$", low) != null:
		return {"created": true} if r._effects.any(func(fx) -> bool: return str((fx as Dictionary)["kind"]) == "CREATE_TOKEN") else {}
	if _m("^(?:enchanted|equipped) [a-z]+$", low) != null:
		return {"attached": true}
	if low == "you":
		return {"player": "CONTROLLER"}
	if low == "that player":
		for i in range(r._targets.size() - 1, -1, -1):
			if str((r._targets[i] as Dictionary)["kind"]) == "PLAYER":
				return {"player": "TARGET_%d" % i}
		return {"player": r._that_player_who()} if r._player_event or r._damaged_player else {}
	if low == "the amassed army":
		return {"created": true} if r._effects.any(func(fx) -> bool: return str((fx as Dictionary)["kind"]) == "AMASS") else {}
	if _m("^(?:%s)$" % THAT, low) != null:
		var it: Dictionary = r._it_ref()
		## ("Whenever equipped creature deals combat damage, you may put an Aura card from your hand onto the battlefield attached to it")
		if it.has("self") and r._host_event:
			return {} if r._died_other else {"trigger_object": true}
		## (in an ability about ~ itself, "that creature" isn't ~)
		return {} if low.begins_with("that ") and it.has("self") else it
	if low in ["them", "they", "those creatures", "those permanents", "those equipment", "those auras"]:
		var many: Dictionary = r._permanent_ref("those permanents")
		if many.is_empty() and r._targets.size() == 1 and not (r._targets[0] as Dictionary).has("any_number"):
			return {}
		return many if not many.is_empty() else ({"targets_from": 0} if r._targets.size() > 1 else {})
	return {}


## What gets attached: a reference, targets, or something chosen as it resolves.
static func _what(r: OracleIr, text: String) -> Dictionary:
	var low := text.strip_edges().to_lower()
	if _m("^(?:up to one )?(?:another |other )?target ", low) != null:
		var slot: int = r._target(text.strip_edges())
		return {"target": slot} if slot >= 0 and str((r._targets[slot] as Dictionary)["kind"]) == "PERMANENT" else {}
	var m := _m("^(an?|any number of|all|each) (.+)$", low)
	if m == null:
		## (which of the two "it" is - the Aura or what it's on - isn't said)
		return _ref(r, low) if low != "it" or not r._host_event or not r._targets.is_empty() else {}
	var q := on_that(r, m.get_string(2))
	if q.is_empty():
		q = kinds(r, m.get_string(2))
	if q.is_empty():
		return {}
	if m.get_string(1) in ["all", "each"]:
		return {"each": q}
	return {"choose": q, "n": -1 if m.get_string(1).begins_with("any") else 1}


static func _where(r: OracleIr, text: String) -> Dictionary:
	var low := text.strip_edges().to_lower()
	if _m("^(?:up to one )?(?:another |other )?target ", low) != null:
		var slot: int = r._target(text.strip_edges())
		return {"target": slot} if slot >= 0 else {}
	if low in ["an opponent of your choice", "an opponent", "one of your opponents"]:
		return {"player": "EACH_OPPONENT"}
	var m := _m("^(an?|another) (.+?)(?: (?:it|~) can enchant)?( with the same controller)?( of their choice)?$", low)
	if m == null:
		return _ref(r, low)
	var q := {} if m.get_string(2) == "permanent" else kinds(r, m.get_string(2))
	if q.is_empty() and m.get_string(2) != "permanent":
		return {}
	var out := {"choose": q if not q.is_empty() else {"permanent": true}}
	if m.get_string(3) != "":
		out["same_controller"] = true
	return out


## "Equipment attached to that creature", "Auras that were attached to them" -> {..., "on": reference}: things on something the effect is
## about (AbilityExecutor._each). {} when it isn't one of those.
static func on_that(r: OracleIr, text: String) -> Dictionary:
	var m := _m("^((?:[a-z]+ )*?(?:%s)(?: you (?:control|own))?)(?: that (?:are|is|was|were))? (?:attached to|enchanting) (.+)$" % KINDS, text.strip_edges())
	if m == null:
		return {}
	var q := kinds(r, m.get_string(1)) if _m("^permanents?$", m.get_string(1)) == null else {"permanent": true}
	if q.is_empty():
		return {}
	var said := m.get_string(2).strip_edges()
	var on := {}
	if _m("^(?:another |other )?target ", said) != null:
		var slot: int = r._target(said)
		if slot >= 0:
			on = {"target": slot}
	elif said.to_lower() == "them" and r._targets.size() > 0:
		on = {"targets_from": 0}
	else:
		on = _ref(r, said)
	if on.is_empty() or on.has("each"):
		return {}
	q["on"] = on
	return q


# --- effects -------------------------------------------------------------------------------------------------------------------------------


## "Attach ~ to target creature you control", "attach any number of Equipment you control to it", "that player attaches ~ to a land of their
## choice", "for each of those tokens, attach an Equipment you control to it".
static func _attach(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:then )?(?:for each ([^,]+), )?(?:(you may |that player may |that player |its controller may |its controller |that land's controller |that land's controller may ))??attach(?:es)? (.+)$", s)
	if m == null:
		return false
	var each_of := m.get_string(1).to_lower()
	var by := m.get_string(2).strip_edges().to_lower()
	var body := m.get_string(3)
	var fx := {}
	if by.ends_with(" may"):
		fx["may"] = true
		by = by.trim_suffix(" may")
	if by != "you" and by != "":
		fx["who"] = r._that_player_who() if by == "that player" else "TRIGGER_PLAYER"
	var t0 := r._targets.size()
	## ("attach target Aura attached to a creature to another creature": the split that makes sense)
	var at := body.rfind(" to ")
	while at > 0:
		var left := body.substr(0, at)
		var right := body.substr(at + 4)
		r._targets.resize(t0)
		var got := _pair(r, left, right, each_of)
		if not got.is_empty():
			fx.merge(got)
			r._effects.append({"kind": "ATTACH", "params": fx})
			return true
		at = body.rfind(" to ", at - 1) if at > 1 else -1
	return false


static func _pair(r: OracleIr, left: String, right: String, each_of: String) -> Dictionary:
	var out := {}
	if each_of != "":
		## "for each of those tokens, you may attach an Equipment you control to it"
		if _m("^of (?:those|the) (?:[a-z]+ )*(?:tokens|creatures)$", each_of) != null and right.to_lower() in ["it", "that token", "that creature"]:
			var made := _ref(r, "those tokens")
			var gear := _what(r, left)
			return {"what": gear, "to": made, "each_host": true} if not made.is_empty() and gear.has("choose") else {}
		## "for each Aura and Equipment you control, you may attach it to a creature you control"
		if left.to_lower() in ["it", "that aura", "that equipment"]:
			var all := on_that(r, each_of)
			if all.is_empty():
				all = kinds(r, each_of)
			var there := _where(r, right)
			return {"what": {"each": all}, "to": there} if not all.is_empty() and not there.is_empty() else {}
		return {}
	## a word like "it" is about what came before this sentence, so it's settled before the other half names a target
	var to := {}
	if _m("^(?:%s|~|them|that player|you|(?:the|that|those) (?:[a-z]+ )?tokens?|(?:enchanted|equipped) [a-z]+)$" % THAT, right) != null:
		to = _ref(r, right)
		if to.is_empty():
			return {}
	var what := {}
	## "If that enchantment is an Aura, you may attach it to the token": not the token to itself
	if to.has("created") and left.to_lower() in ["it", "that aura", "that equipment"]:
		what = {"trigger_object": true} if r._other_it and not r._self_it else ({"self": true} if left.to_lower() == "it" else {})
	else:
		what = _what(r, left)
	if what.is_empty():
		return {}
	if to.is_empty():
		to = _where(r, right)
	if to.is_empty() or (what.has("choose") and to.has("choose")) or JSON.stringify(what) == JSON.stringify(to):
		return {}
	if what != {"self": true}:
		out["what"] = what
	out["to"] = to
	## ("attach all Auras enchanting target permanent to another permanent": all to the same one)
	if to.has("choose") and (what.has("each") or what.has("targets_from")):
		out["together"] = true
	return out


## "Unattach ~", "unattach all Equipment from target creature", "unattach enchanted Equipment".
static func _unattach(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:then )?unattach (.+?)(?: from (.+))?$", s)
	if m == null:
		return false
	var said := m.get_string(1)
	var what := {}
	if m.get_string(2) != "":
		if _m("^all ", said) == null:
			return false
		var q := on_that(r, said.substr(4) + " attached to " + m.get_string(2))
		if q.is_empty():
			return false
		what = {"each": q}
	else:
		what = _what(r, said)
	if what.is_empty() or what.has("choose"):
		return false
	r._effects.append({"kind": "UNATTACH", "params": {"what": what} if what != {"self": true} else {}})
	return true


## "Return ~ from your graveyard to the battlefield attached to that creature", "put it onto the battlefield attached to ~": what the rest
## says, with `onto` for whatever enters.
static func _onto(r: OracleIr, s: String) -> bool:
	var m := _m("^(.*\\b(?:to|onto) the battlefield(?: tapped| transformed)?(?: under (?:your|its owner's|their owners') control)?) attached to (.+)$", s)
	if m == null:
		return false
	var e0 := r._effects.size()
	var right := m.get_string(2)
	var to := {}
	var early := _m("^(?:%s|~|that player|you|enchanted [a-z]+)$" % THAT, right) != null
	if early:
		to = _ref(r, right)
		if to.is_empty():
			return false
	if not r._try(m.get_string(1)):
		return false
	var put: Array = r._effects.slice(e0).filter(func(fx) -> bool: return str((fx as Dictionary)["kind"]) in PUTS)
	if put.size() != 1:
		return false
	if not early:
		## ("creatures you control": each on one of them)
		to = _where(r, right if _m("^(?:an?|another|up to|target) ", right) != null else "a " + right)
	if to.is_empty() or to.has("same_controller"):
		return false
	((put[0] as Dictionary)["params"] as Dictionary)["onto"] = to
	return true


## "Destroy all Auras attached to target land", "exile target creature and all Equipment attached to it", "return enchanted creature and all
## Auras attached to that creature to their owners' hands". What's attached is dealt with first: it's still known what it is on.
static func _those_on(r: OracleIr, s: String) -> bool:
	var m := _m("^(?:then )?(destroy|exile|return) (?:(.+?) and )?(?:all|each) ([^.]+?)( to (?:their|its) owner'?s'? hands?)?$", s)
	if m == null:
		return false
	var does := m.get_string(1).to_lower()
	if (does == "return") != (m.get_string(4) != ""):
		return false
	var e0 := r._effects.size()
	if m.get_string(2) != "":
		if not r._try("%s %s%s" % [does, m.get_string(2), " to its owner's hand" if does == "return" else ""]) or r._effects.size() != e0 + 1:
			return false
	var host: Dictionary = (r._effects[e0] as Dictionary)["params"] if m.get_string(2) != "" else {}
	var said := m.get_string(3)
	var q := {}
	if not host.is_empty():
		var hm := _m("^(.+?) attached to (?:it|him|her|them|that [a-z]+)$", said)
		var on_host := host.has("attached") or str((r._effects[e0] as Dictionary)["kind"]) == "ATTACHED_ACT"
		if hm == null or not (host.has("target") or on_host):
			return false
		q = kinds(r, hm.get_string(1)) if hm.get_string(1).to_lower() != "permanents" else {"permanent": true}
		if q.is_empty():
			return false
		q["on"] = {"attached": true} if on_host else {"target": int(host["target"])}
	else:
		q = on_that(r, said)
	if q.is_empty():
		return false
	var fx := {"kind": "DESTROY_ALL", "params": {"query": q}}
	if does == "exile":
		fx = {"kind": "EXILE_ALL", "params": {"query": q}}
	elif does == "return":
		fx = {"kind": "MOVE_ALL", "params": {"query": q, "to": "HAND"}}
	if host.is_empty():
		r._effects.append(fx)
	else:
		r._effects.insert(e0, fx)
	return true


## "~ loses this ability and becomes an Aura enchantment with enchant creature. ... You may pay {G} to end this effect." (Licids),
## "it becomes an Aura with enchant creature. Manifest the top card of your library and attach ~ to it." (Lightform)
static func _become(r: OracleIr, s: String) -> bool:
	if _returns_as_aura(r, s):
		return true
	var m := _m("^(?:~ loses this ability and becomes an aura enchantment|(?:it|~) becomes an aura) with enchant creature$", s)
	if m != null:
		if not (r._self_it or s.begins_with("~")):
			return false
		r._effects.append({"kind": "BECOME_AURA", "params": {"enchant": "creature"}})
		return true
	m = _m("^(?:you may )?pay ((?:\\{[0-9wubrgc/p]+\\})+) to end this effect$", s)
	if m != null:
		for fx in r._effects:
			if str((fx as Dictionary)["kind"]) == "BECOME_AURA":
				((fx as Dictionary)["params"] as Dictionary)["end_cost"] = m.get_string(1).to_upper()
				return true
	return false


## "When ~ dies, return it to the battlefield. It's an Aura enchantment with enchant Forest you control and "Enchanted Forest has '{T}: Add
## {G}{G}.'"" (Old-Growth Troll), "... and it loses all other abilities" (Bronzehide Lion)
static func _returns_as_aura(r: OracleIr, s: String) -> bool:
	var n: int = r._effects.size()
	var m := _m("^it's an aura enchantment with enchant ([a-z ]+?) and \"(.+)\"( and it loses all other abilities| ~ loses all other abilities)?$", s)
	if m == null or n == 0 or str(r._effects[n - 1]["kind"]) != "RETURN_FROM_GRAVEYARD" or str((r._effects[n - 1]["params"] as Dictionary).get("to", "")) != "BATTLEFIELD":
		return false
	if OracleIr.enchant_query(m.get_string(1).to_lower()).is_empty():
		return false
	var says := RegEx.create_from_string("'(?=[{A-Z])|(?<=[.}a-z])'(?= and |$)").sub(m.get_string(2), "\"", true).trim_suffix(",")
	if not says.ends_with("\"") and not says.ends_with("."):
		says += "."
	var as_one := OracleIr.aura_def(CardDefinition.new(), "Enchant %s\n%s" % [m.get_string(1), says])
	if as_one.abilities.is_empty() or as_one.abilities.any(func(a: Ability) -> bool: return a.unparsed or str(a.effects.map(func(f: AbilityEffect) -> String: return str(f.kind))).contains("NOTE_UNREAD")):
		return false
	(r._effects[n - 1]["params"] as Dictionary)["as_aura"] = as_one.oracle_text
	return true


## The line that makes Animate Dead, Dance of the Dead and Necromancy: two abilities, as it enters and as it leaves.
static func raise_line(line: String) -> Array:
	var m := _m("^when ~ enters, if it's on the battlefield, it (?:loses \"enchant creature card in a graveyard\" and gains|becomes an aura with) \"enchant creature put onto the battlefield with [^\"]+\" " \
		+ "(?:(?:return|put) enchanted creature card (?:to|onto) the battlefield( tapped)?|put (target creature card from a graveyard) onto the battlefield( tapped)?) under your control and attach ~ to it\\. " \
		+ "when ~ leaves the battlefield, that creature's controller sacrifices it\\.?$", line)
	if m == null:
		return []
	var p := {}
	var slots: Array = []
	if m.get_string(2) != "":
		p["target"] = 0
		slots.append({"id": 0, "kind": "CARD_IN_ZONE", "count": 1, "query": {"zone": "GRAVEYARD", "type": "creature", "any_owner": true}})
	if m.get_string(1) + m.get_string(3) != "":
		p["tapped"] = true
	return [{"kind": "TRIGGERED", "trigger": {"on": "ENTERS_BATTLEFIELD"}, "costs": [], "targets": slots, "effects": [{"kind": "RAISE_HOST", "params": p}], "restrictions": []},
		{"kind": "TRIGGERED", "trigger": {"on": "LEAVES"}, "costs": [], "targets": [], "effects": [{"kind": "SACRIFICE", "params": {"attached": true}}], "restrictions": []}]


## "Create a 0/0 black Phyrexian Germ creature token and attach that Equipment to it", "you may put a creature card from your hand onto the
## battlefield and attach ~ to it", "search your library for an Equipment card, put it onto the battlefield, attach it to a creature you control,
## then shuffle".
static func _then_attach(r: OracleIr, s: String) -> bool:
	var m := _m("^(search your library for [^.]+?, put it onto the battlefield), attach it to (an? .+), then shuffle$", s)
	if m != null:
		var e0 := r._effects.size()
		if not r._try(m.get_string(1) + ", then shuffle"):
			return false
		var on := _where(r, m.get_string(2))
		var found: Array = r._effects.slice(e0).filter(func(fx) -> bool: return str((fx as Dictionary)["kind"]) in PUTS)
		if on.is_empty() or found.size() != 1:
			return false
		r._effects.append({"kind": "ATTACH", "params": {"what": {"moved": true}, "to": on}})
		return true
	m = _m("^(.+?)(?:,? and|, then) (attach .+)$", s)
	if m == null:
		return false
	var at := r._effects.size()
	if not r._try(m.get_string(1)) or r._effects.size() == at:
		return false
	## ("you may put a creature card from your hand onto the battlefield and attach ~ to it": both, or neither)
	var gate: Variant = ((r._effects[r._effects.size() - 1] as Dictionary)["params"] as Dictionary).get("if_link")
	if not _attach(r, m.get_string(2)):
		return false
	if gate != null:
		((r._effects[r._effects.size() - 1] as Dictionary)["params"] as Dictionary)["if_link"] = gate
	return true


## "If it's an Equipment, attach it to ~", "if an Equipment is put onto the battlefield this way, you may attach it to a creature you control",
## "if that enchantment is an Aura, you may attach it to the token".
static func _if_gear(r: OracleIr, s: String) -> bool:
	var m := _m("^if (?:it's an? (equipment|aura)|an (equipment|aura) is put onto the battlefield this way|that (?:enchantment|artifact|permanent) is an (aura|equipment)), (you may )?attach it to (.+)$", s)
	if m == null:
		return false
	var kind := (m.get_string(1) + m.get_string(2) + m.get_string(3)).capitalize()
	var about := {"moved": true}
	var gate := {"if_moved_subtype": kind}
	if m.get_string(3) != "":
		if not r._other_it or r._self_it or not r._targets.is_empty():
			return false
		about = {"trigger_object": true}
		gate = {"if_trigger_subtype": kind}
	elif not r._effects.any(func(fx) -> bool: return str((fx as Dictionary)["kind"]) in PUTS or str(((fx as Dictionary)["params"] as Dictionary).get("to", "")) == "BATTLEFIELD"):
		return false
	var to := _where(r, m.get_string(5))
	if to.is_empty():
		return false
	var p := {"what": about, "to": to}
	if m.get_string(4) != "":
		if to.has("choose"):
			p["may"] = true
		else:
			r._pay_links += 1
			var ask := {"link": "may_%d" % r._pay_links, "prompt": "Attach it?"}
			ask.merge(gate)
			r._effects.append({"kind": "MAY", "params": ask})
			p["if_link"] = "may_%d" % r._pay_links
	p.merge(gate)
	r._effects.append({"kind": "ATTACH", "params": p})
	return true


# --- queries, amounts, conditions ----------------------------------------------------------------------------------------------------------


## The end of a description: "Aura attached to a creature", "creature with another Aura attached to it", "Equipment attached to ~". Gives the
## words left and the query for the rest: {"low": ..., "q": {...}}, {} when there's no such end, {"no": true} when it isn't understood.
static func described(r: OracleIr, low: String) -> Dictionary:
	var m := _m("^(.+?)(?: that(?:'s| is| are))? attached to (.+)$", low)
	var with := _m("^(.+?) with (an?|another) (.+?) attached to (?:it|them)( you control)?$", low)
	if with != null:
		var hq := kinds(r, with.get_string(3))
		if hq.is_empty():
			return {"no": true}
		if with.get_string(2).to_lower() == "another":
			hq["other"] = true
		return {"low": with.get_string(1) + with.get_string(4), "q": {"has_attached": hq}}
	if m == null:
		return {}
	var host := m.get_string(2).to_lower()
	var q := {}
	if host == "~":
		q = {"attached_to_source": true}
	elif host == "you":
		q = {"attached_to_you": true}
	elif _m("^(?:enchanted|equipped) [a-z]+$", host) != null:
		q = {"attached_to_host": true}
	elif host in ["a permanent", "permanents"]:
		q = {"attached_to": {"permanent": true}}
	else:
		var hw := _m("^(?:an? )?((?!target |it$|them$|that |those ).+)$", host)
		var on := kinds(r, hw.get_string(1)) if hw != null else {}
		if on.is_empty():
			return {"no": true}
		q = {"attached_to": on}
	return {"low": m.get_string(1), "q": q}


## "Equipment attached to ~", "Aura attached to it", "Aura and Equipment attached to that creature": the query to count, null when it isn't one.
static func count(r: OracleIr, phrase: String) -> Variant:
	var m := _m("^((?:%s)(?: you (?:control|own))?)(?: that(?:'s| is| are|'re))? attached to (.+)$" % KINDS, phrase.strip_edges())
	if m == null:
		return null
	var q := kinds(r, m.get_string(1)) if _m("^permanents?$", m.get_string(1)) == null else {"permanent": true}
	if q.is_empty():
		return null
	## "for each Aura you control that's attached to a creature"
	if _m("^(?:an? |creatures\\b|permanents\\b)", m.get_string(2)) != null:
		var there := described(r, "aura attached to " + m.get_string(2).to_lower())
		if there.has("no") or there.is_empty():
			return null
		q.merge(there["q"])
		return {"query": q}
	var on := _ref(r, m.get_string(2))
	if on.has("self"):
		q["attached_to_source"] = true
	elif on.has("attached"):
		q["attached_to_host"] = true
	elif on.has("target") or on.has("trigger_object") or on.has("created") or on.has("moved"):
		q["on"] = on
	else:
		return null
	return {"query": q}


## "~ is attached to a creature", "two or more Equipment are attached to it", "another Aura is attached to enchanted creature".
static func condition(r: OracleIr, t: String) -> Dictionary:
	if not t.contains(" attached to "):
		return {}
	var m := _m("^~ is attached to an? (.+)$", t)
	if m != null:
		var hq := kinds(r, m.get_string(1))
		return {"host_is": hq} if not hq.is_empty() else {}
	m = _m("^(another|an?|one or more|two or more|three or more) (.+?) (?:is|are) (attached to .+)$", t)
	if m == null:
		return {}
	var end := m.get_string(3).to_lower()
	var q := {}
	if end in ["attached to it", "attached to him", "attached to her"]:
		q = kinds(r, m.get_string(2))
		if q.is_empty():
			return {}
		q["attached_to_source"] = true
	else:
		q = kinds(r, m.get_string(2) + " " + end)
		if q.is_empty():
			return {}
	if m.get_string(1).to_lower() == "another":
		q["other"] = true
	return {"controls": q, "min": {"two or more": 2, "three or more": 3}.get(m.get_string(1).to_lower(), 1)}


# --- triggers and statics ------------------------------------------------------------------------------------------------------------------


## "~ becomes attached to a creature", "an Aura you control becomes attached to ~", "~ becomes unattached from a permanent"
static func header(r: OracleIr, h: String) -> Dictionary:
	var m := _m("^(~|an? .+?|another .+?) becomes (attached to|unattached from) (~|an? .+)$", h)
	if m == null:
		return {}
	var trig := {"on": "ATTACHED" if m.get_string(2).to_lower() == "attached to" else "UNATTACHED"}
	var who := m.get_string(1).to_lower()
	if who != "~":
		var q := kinds(r, who.substr(who.find(" ") + 1))
		if q.is_empty():
			return {}
		trig["scope"] = "OTHER" if who.begins_with("another ") else "ANY"
		trig["filter"] = q
	var on := m.get_string(3).to_lower()
	if on == "~":
		if who == "~":
			return {}
		trig["host_self"] = true
		return trig
	on = on.substr(on.find(" ") + 1)
	if on != "permanent":
		var hq := kinds(r, on)
		if hq.is_empty():
			return {}
		trig["vs_filter"] = hq
	return trig


## Statics: "~ can be attached only to a legendary creature", "equipped creature gets +1/+1 for each Aura and Equipment attached to it and has
## ward {2}", "other Kor creatures you control get +2/+2 for each Equipment attached to ~", "equipped creature has double strike as long as two
## or more Equipment are attached to it". {} when it isn't one of them.
static func static_line(r: OracleIr, line: String) -> Dictionary:
	if not line.to_lower().contains("attached "):
		return {}
	var s := OracleIr.ward_words(line.strip_edges().trim_suffix("."))
	var m := _m("^~ can be attached only to an? (.+)$", s)
	if m != null:
		var only := kinds(r, m.get_string(1))
		return {"scope": "NONE", "attach_only": only} if not only.is_empty() else {}
	m = _m("^(enchanted|equipped) (creature|permanent|land) (.+) as long as (.+) attached to (it|(?:enchanted|equipped) creature)$", s)
	if m == null:
		var turned := _m("^as long as (.+) attached to (it|(?:enchanted|equipped) creature), (it|(?:enchanted|equipped) creature) (.+)$", s)
		if turned != null and not (turned.get_string(2).to_lower() == "it" and turned.get_string(3).to_lower() == "it"):
			var who := turned.get_string(2) if turned.get_string(2).to_lower() != "it" else turned.get_string(3)
			m = _m("^(enchanted|equipped) (creature|permanent|land) (.+) as long as (.+) attached to (.+)$", "%s %s as long as %s attached to %s" % [who, turned.get_string(4), turned.get_string(1), who])
	if m != null:
		var cond := condition(r, "%s attached to %s creature" % [m.get_string(4).to_lower(), m.get_string(1).to_lower()])
		var does: Dictionary = r._attached_clauses(m.get_string(3).to_lower(), m.get_string(1).to_upper()) if not cond.is_empty() else {}
		if does.is_empty():
			return {}
		does = does.duplicate(true)
		does["condition"] = cond
		return does
	## for each
	m = _m("^(enchanted|equipped) creature gets ([+-]\\d+)/([+-]\\d+) for each (.+ attached to an? .+)$", s)
	if m != null:
		var there: Variant = count(r, m.get_string(4))
		return {"scope": m.get_string(1).to_upper(), "power": int(m.get_string(2)), "toughness": int(m.get_string(3)), "per": (there as Dictionary)["query"]} if OracleIr.only_query(there) else {}
	m = _m("^(.+?) gets? ([+-]\\d+)/([+-]\\d+) for each (%s) attached to (~|it|him|her|them)(?: and (?:has|have) (.+))?$" % KINDS, s)
	if m == null:
		return {}
	var q := kinds(r, m.get_string(4))
	if q.is_empty():
		return {}
	var who2 := m.get_string(1).to_lower()
	var to := m.get_string(5).to_lower()
	var spec := {"power": int(m.get_string(2)), "toughness": int(m.get_string(3)), "per": q}
	if _m("^(?:enchanted|equipped) creature$", who2) != null:
		spec["scope"] = "ENCHANTED" if who2.begins_with("enchanted") else "EQUIPPED"
		q["attached_to_source" if to == "~" else "attached_to_host"] = true
	elif who2 == "~":
		spec["scope"] = "SELF"
		q["attached_to_source"] = true
	else:
		var all: Dictionary = r._static_line_base("%s get +1/+1" % RegEx.create_from_string("(?i)^each (.*?)creature\\b").sub(who2, "$1creatures"))
		var group: Dictionary = all.get("static", {})
		if group.is_empty() or not group.has("power"):
			return {}
		var own := spec
		spec = group.duplicate(true)
		spec.merge(own, true)
		q["attached_to_source"] = true
		if to != "~":
			spec["per_own"] = true
	if m.get_string(6) != "":
		var kws: Array = r._keywords(m.get_string(6).to_lower())
		if kws.is_empty():
			return {}
		spec["keywords"] = kws
	return spec
