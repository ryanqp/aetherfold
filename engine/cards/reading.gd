extends RefCounted
## What the files that read Oracle text sentence by sentence (SwiftWords and the ones after it) all need: finding a target, an effect or a
## condition in words, reading a sentence as a plainer one. They extend this file.


## Quoted rules text with a capital first letter and the rest as printed ({T} and names stay readable).
static func _big(text: String) -> String:
	var t := text.strip_edges()
	return t.substr(0, 1).to_upper() + t.substr(1)


static func _m(pattern: String, s: String) -> RegExMatch:
	return RegEx.create_from_string("(?i)" + pattern).search(s)


static func _add(r: OracleIr, kind: String, params: Dictionary) -> bool:
	r._effects.append({"kind": kind, "params": params})
	return true


static func _things(r: OracleIr, words: String) -> Dictionary:
	return OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords._things(r, words)


static func _cards(r: OracleIr, words: String) -> Dictionary:
	if words.trim_suffix(" card") == "permanent":
		return {"permanent": true}
	return OracleIr.HemWords.NookWords.BrimWords.CrestWords.DuneWords._cards(r, words.trim_suffix("card").strip_edges())


## The params of the last effect when it's of that kind, else {}.
static func _last(r: OracleIr, kind: String) -> Dictionary:
	return r._effects[-1]["params"] if not r._effects.is_empty() and str(r._effects[-1]["kind"]) == kind else {}


## The number of the last target that's a permanent, -1 when there is none.
static func _it(r: OracleIr) -> int:
	return int(r._last_slot(range(r._targets.size()), ["PERMANENT"]))


## A target found by those words: its slot, -1 when they aren't read.
static func _aim(r: OracleIr, words: String) -> int:
	var t0 := r._targets.size()
	if r._target(words) >= 0 and r._targets.size() == t0 + 1:
		return t0
	r._targets.resize(t0)
	## (a card in a graveyard: read by the sentence that exiles it)
	if words.contains("graveyard"):
		var e0 := r._effects.size()
		if _said(r, "exile " + words.replace(" in your graveyard", " from your graveyard")) and r._targets.size() == t0 + 1 and r._effects.size() == e0 + 1:
			r._effects.resize(e0)
			return t0
		r._effects.resize(e0)
		r._targets.resize(t0)
	## (with a mana value or a power of its own: read by the sentence that destroys it)
	elif words.contains(" with "):
		var e1 := r._effects.size()
		var good: bool = _said(r, "destroy " + words) and r._targets.size() == t0 + 1 and r._effects.size() == e1 + 1 and _last(r, "DESTROY") == {"target": t0}
		r._effects.resize(e1)
		if good:
			return t0
		r._targets.resize(t0)
	return -1


## Effects read on their own, as part of what `r` is reading: [] when they aren't, or when they'd need targets of their own.
static func _inner(r: OracleIr, text: String, about_player: bool = false) -> Array:
	var one := OracleIr.new()
	r._context_to(one)
	one._player_event = one._player_event or about_player
	return one._effects if one._read_effects(text) and one._targets.is_empty() and not one._effects.is_empty() and not OracleIr.has_note({"e": one._effects}) else []


## What a sentence says, done only while `cond` holds.
static func _when(r: OracleIr, from: int, cond: Dictionary) -> bool:
	if cond.is_empty() or r._effects.size() <= from:
		return false
	for fx in r._effects.slice(from):
		OracleIr.LateWords._when(fx, cond)
	return true


static func _said(r: OracleIr, text: String, cond: Dictionary = {}) -> bool:
	var at := r._effects.size()
	return r._clause(text) and r._effects.size() > at and (cond.is_empty() or _when(r, at, cond))


## A line read as a plainer one, [] when that isn't one whole ability.
static func _plain(def: CardDefinition, text: String) -> Array:
	var got := OracleIr._read_clean(def, text)
	return got if got.size() == 1 and not OracleIr.has_note(got) else []


static func _as_enters(effects: Array) -> Dictionary:
	return {"kind": "TRIGGERED", "costs": [], "targets": [], "restrictions": [], "trigger": {"on": "AS_ENTERS"}, "effects": effects}


## The params of the last effect of one of these kinds since `from`, {} when there is none.
static func _of_kind(r: OracleIr, kinds: Array, from: int = 0) -> Dictionary:
	for i in range(r._effects.size() - 1, from - 1, -1):
		if str(r._effects[i]["kind"]) in kinds:
			return r._effects[i]["params"]
	return {}


## What stands in the last target slot that is a player, -1 when there is none.
static func _seat_slot(r: OracleIr) -> int:
	return int(r._last_slot(range(r._targets.size()), ["PLAYER"]))


## A link of its own for something that may or may not be done, the one "If you do" asks for.
static func _next_link(r: OracleIr) -> String:
	r._pay_links += 1
	return "paid_%d" % r._pay_links


## A condition in words, {} when it isn't understood.
static func _cond(r: OracleIr, words: String) -> Dictionary:
	var got: Variant = r._condition(words)
	return got if got is Dictionary and not OracleIr.has_note(got) else {}


static func _atleast(amount: Dictionary, least: int = 1) -> Dictionary:
	return {"done": amount, "min": least}


static func _last_link(r: OracleIr) -> String:
	return str((r._effects[-1]["params"] as Dictionary).get("did_link", ""))
