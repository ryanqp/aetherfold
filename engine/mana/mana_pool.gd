class_name ManaPool
extends RefCounted

var w: int = 0
var u: int = 0
var b: int = 0
var r: int = 0
var g: int = 0
var colorless: int = 0


## Mana that may be spent only on some spells or abilities ("Add four mana in any combination of colors. Spend this mana only to
## cast Dragon spells.", CR 106.6), kept apart from the six counts above: [{"c": "w"|"u"|"b"|"r"|"g"|"colorless", "n": int,
## "spec": spend_only spec, "src": object id}]. `spend_ok` (set by RulesEngine, called with an entry) says whether that mana may pay
## for the spell or ability being paid now; can_pay / pay count it only then, and spend it before unrestricted mana of its color.
var restricted: Array = []
var spend_ok: Callable = Callable()
## The restricted mana spent since reset_spent(): [{"spec", "src"}], for mana that does something for the spell it pays for.
var spent_specs: Array = []

const CHANNELS := ["w", "u", "b", "r", "g", "colorless"]

## How much of each of the six counts came from a snow source: only that can pay for {S} (CR 107.4h). Such mana is otherwise spent last,
## unless `spend_snow` says that what's being paid for counts it ("the amount of {S} spent to cast ~").
var snowy: Dictionary = {}
var spend_snow := false
## Generic mana is paid with as many colors as possible: the spell counts them (converge, sunburst).
var spread := false

## Where the mana in the six counts came from, by channel: [{"n", "src": object id, "kinds": the words of its type line}]. Mana with no record
## came from something nobody asks about. `wanted`: what the spell or ability being paid for counts ("if mana from a Treasure was spent to cast
## it": "treasure", "using mana produced by ~": its id): such mana is spent first.
var origins: Dictionary = {}
var wanted: Array = []
## "Spend only mana produced by basic lands to cast ~": while it's set, only mana from these kinds of sources can pay.
var only: Array = []
## The records of the mana spent since reset_spent(), restricted mana included.
var spent_from: Array = []


## How much of the mana in `used` (spent_from) fits: {kinds: [words]} or {mine: true}, made by the object `me`.
static func came_from(used: Variant, want: Dictionary, me: int = 0) -> int:
	var n := 0
	for e in (used as Array if used is Array else []):
		var one := e as Dictionary
		if (bool(want.get("mine", false)) and int(one["src"]) == me) or (want.get("kinds", []) as Array).any(func(k: Variant) -> bool: return (one["kinds"] as Array).has(k)):
			n += int(one["n"])
	return n


func _is_wanted(one: Dictionary) -> bool:
	return wanted.any(func(k: Variant) -> bool: return (k is int and int(one["src"]) == int(k)) or (one["kinds"] as Array).has(k))


func wanted_in(ch: String) -> int:
	var n := 0
	for one in origins.get(ch, []):
		n += int(one["n"]) if _is_wanted(one) else 0
	return mini(n, int(get(ch)))


## `n` mana of a channel went on what's being paid for: the wanted mana first, then mana nobody knows the origin of.
func _trace(ch: String, n: int, left: int) -> void:
	var list: Array = origins.get(ch, [])
	var due := n
	for pass_no in 2:
		if pass_no == 1:
			var known := 0
			for one in list:
				known += int(one["n"])
			due -= clampi(left + due - known, 0, due)
		for one in list:
			if due <= 0 or (pass_no == 0 and not _is_wanted(one)):
				continue
			var take := mini(due, int(one["n"]))
			one["n"] = int(one["n"]) - take
			due -= take
			if take > 0:
				spent_from.append({"n": take, "src": one["src"], "kinds": one["kinds"]})
	origins[ch] = list.filter(func(one: Dictionary) -> bool: return int(one["n"]) > 0)


## A payment that isn't for the spell or ability being cast (a filter land's own {1}): what was spent on that stays as it was.
func pay_apart(cost: ManaCost) -> bool:
	var kept := [spent_colors, spent_total, spent_amounts, spent_snow, spent_specs, spent_from]
	reset_spent()
	var was_only := only
	only = []
	var ok := pay(cost)
	only = was_only
	spent_colors = kept[0]
	spent_total = kept[1]
	spent_amounts = kept[2]
	spent_snow = kept[3]
	spent_specs = kept[4]
	spent_from = kept[5]
	return ok


## With `only`: takes the other mana out of the six counts for a moment; returns what to put back.
func _set_aside() -> Dictionary:
	var out := {}
	for ch in (CHANNELS if not only.is_empty() else []):
		var fit := 0
		for one in origins.get(ch, []):
			fit += int(one["n"]) if (one["kinds"] as Array).any(func(k: Variant) -> bool: return only.has(k)) else 0
		out[ch] = maxi(0, int(get(ch)) - fit)
		set(ch, int(get(ch)) - int(out[ch]))
	return out


func _put_back(aside: Dictionary) -> void:
	for ch in aside:
		set(ch, int(get(ch)) + int(aside[ch]))


func empty() -> void:
	snowy = {}
	origins = {}
	w = 0
	u = 0
	b = 0
	r = 0
	g = 0
	colorless = 0
	restricted = []


func is_empty() -> bool:
	return total() == 0


func total() -> int:
	return w + u + b + r + g + colorless + restricted_total()


func restricted_total() -> int:
	var n := 0
	for e in restricted:
		n += int((e as Dictionary).get("n", 0))
	return n


## Adds restricted mana (see `restricted`): one entry per color channel of `produced`.
## "Until end of turn, spells and abilities you control that would add colored mana instead add that much white mana." (False Dawn)
var all_white: bool = false


func _whitened(made: ManaCost) -> ManaCost:
	if not all_white or made.u + made.b + made.r + made.g == 0:
		return made
	var out := made.duplicate_cost()
	out.w = made.w + made.u + made.b + made.r + made.g
	for ch in ["u", "b", "r", "g"]:
		out.set(ch, 0)
	return out


func add_restricted(produced: ManaCost, spec: Dictionary, src_id: int, kinds: Array = []) -> void:
	if produced == null:
		return
	produced = _whitened(produced)
	for ch in CHANNELS:
		var amt := int(produced.get(ch)) + (int(produced.generic) if ch == "colorless" else 0)
		if amt > 0:
			restricted.append({"c": ch, "n": amt, "spec": spec, "src": src_id, "kinds": kinds})


## Mana of one channel that could pay for the current payment: the unrestricted count plus restricted mana `spend_ok` allows.
func usable(ch: String) -> int:
	var aside := _set_aside()
	var n := int(get(ch))
	_put_back(aside)
	if not only.is_empty():
		return n
	if spend_ok.is_valid():
		for e in restricted:
			if str((e as Dictionary).c) == ch and bool(spend_ok.call(e)):
				n += int((e as Dictionary).n)
	return n


## Moves the restricted mana that may pay for the current payment into the six counts; returns how much per channel (and which
## entries) so _relock can put back what wasn't spent.
## Of the unlocked mana, what can't pay for generic costs ("This mana can't be spent to pay generic mana costs.", Jegantha): channel -> how much.
var _tied: Dictionary = {}


## How much of that color could only pay for a colored symbol.
func colored_only(ch: String) -> int:
	var n := 0
	if only.is_empty() and spend_ok.is_valid():
		for e in restricted:
			if str((e as Dictionary).c) == ch and bool(((e as Dictionary).get("spec", {}) as Dictionary).get("no_generic", false)) and bool(spend_ok.call(e)):
				n += int((e as Dictionary).n)
	return n


func _unlock() -> Dictionary:
	_tied = {}
	var moved := {}
	if restricted.is_empty() or not spend_ok.is_valid():
		return moved
	for i in restricted.size():
		var e: Dictionary = restricted[i]
		if int(e.get("n", 0)) <= 0 or not bool(spend_ok.call(e)):
			continue
		var ch := str(e.c)
		if bool((e.get("spec", {}) as Dictionary).get("no_generic", false)):
			_tied[ch] = int(_tied.get(ch, 0)) + int(e.n)
		set(ch, int(get(ch)) + int(e.n))
		var m: Dictionary = moved.get(ch, {"n": 0, "idx": []})
		m["n"] = int(m.n) + int(e.n)
		(m["idx"] as Array).append(i)
		moved[ch] = m
	return moved


## Takes the unlocked restricted mana back out of the six counts. After a payment (`spent`), what was spent of each channel is
## charged to the restricted mana first (it is the less flexible mana).
func _relock(moved: Dictionary, before: Dictionary) -> void:
	_tied = {}
	for ch in moved.keys():
		var m: Dictionary = moved[ch]
		var spent := maxi(0, int(before.get(ch, int(get(ch)))) - int(get(ch))) if not before.is_empty() else 0
		var used := mini(int(m.n), spent)
		set(ch, int(get(ch)) - (int(m.n) - used))
		for i in m.idx:
			if used <= 0:
				break
			var e: Dictionary = restricted[int(i)]
			var take := mini(int(e.n), used)
			e["n"] = int(e.n) - take
			used -= take
			if take > 0:
				spent_specs.append({"spec": e.spec, "src": e.src})
				spent_from.append({"n": take, "src": int(e.src), "kinds": e.get("kinds", [])})
		snowy[ch] = mini(int(snowy.get(ch, 0)), int(get(ch)))
	if not moved.is_empty():
		var keep: Array = []
		for e2 in restricted:
			if int((e2 as Dictionary).get("n", 0)) > 0:
				keep.append(e2)
		restricted = keep


func add_cost(produced: ManaCost, from_snow: bool = false, from: Dictionary = {}) -> void:
	if produced == null:
		return
	produced = _whitened(produced)
	if not from.is_empty():
		for ch in CHANNELS:
			var got := int(produced.get(ch)) + (int(produced.generic) if ch == "colorless" else 0)
			if got > 0:
				(origins.get_or_add(ch, []) as Array).append({"n": got, "src": int(from["src"]), "kinds": from["kinds"]})
	if from_snow:
		for ch in CHANNELS:
			var made := int(produced.get(ch)) + (int(produced.generic) if ch == "colorless" else 0)
			if made > 0:
				snowy[ch] = int(snowy.get(ch, 0)) + made
	w += produced.w
	u += produced.u
	b += produced.b
	r += produced.r
	g += produced.g
	colorless += produced.colorless + produced.generic


func can_pay(cost: ManaCost) -> bool:
	if cost == null:
		return true
	var aside := _set_aside()
	var moved := _unlock() if only.is_empty() else {}
	var ok := _can_pay_now(cost)
	_relock(moved, {})
	_put_back(aside)
	return ok


func _can_pay_now(cost: ManaCost) -> bool:
	if w < cost.w or u < cost.u or b < cost.b or r < cost.r or g < cost.g:
		return false
	if colorless < cost.colorless:
		return false
	var leftover := (w - cost.w) + (u - cost.u) + (b - cost.b) + (r - cost.r) + (g - cost.g) + (colorless - cost.colorless)
	for ch in _tied:
		leftover -= maxi(0, int(_tied[ch]) - int(cost.get(ch)))
	return leftover >= cost.generic + cost.snow and (cost.snow <= 0 or snow_left(cost) >= cost.snow)


## The mana from snow sources there still is once the colored part of `cost` is paid (with other mana where possible).
func snow_left(cost: ManaCost) -> int:
	var n := 0
	for ch in CHANNELS:
		n += clampi(int(get(ch)) - int(cost.get(ch)), 0, int(snowy.get(ch, 0)))
	return n


## Takes `n` mana of one channel out: snow mana last, or first when `snow_first`.
func _use(ch: String, n: int, snow_first: bool = false) -> void:
	if n <= 0:
		return
	var cold := mini(int(snowy.get(ch, 0)), int(get(ch)))
	var out := mini(n, cold) if snow_first else maxi(0, n - (int(get(ch)) - cold))
	set(ch, int(get(ch)) - n)
	if out > 0:
		snowy[ch] = cold - out
		var letter: String = "C" if ch == "colorless" else ch.to_upper()
		spent_snow[letter] = int(spent_snow.get(letter, 0)) + out


## Colors of mana spent since the last reset_spent() (sunburst, CR 702.44) and how much was spent (increment).
var spent_colors: Dictionary = {}
var spent_total: int = 0
## Mana spent since the last reset_spent(), by color letter (C for colorless): adamant (CR 207.2c).
var spent_amounts: Dictionary = {}
## The same for mana from snow sources ("the amount of {S} spent to cast ~").
var spent_snow: Dictionary = {}


func reset_spent() -> void:
	spent_colors = {}
	spent_total = 0
	spent_amounts = {}
	spent_snow = {}
	spent_specs = []
	spent_from = []


func pay(cost: ManaCost) -> bool:
	if cost == null:
		return true
	var aside := _set_aside()
	var free := {}
	for ch in CHANNELS:
		free[ch] = int(get(ch))
	var moved := _unlock() if only.is_empty() else {}
	if not _can_pay_now(cost):
		_relock(moved, {})
		_put_back(aside)
		return false
	var usual := wanted
	if not only.is_empty():
		wanted = only
	var by_ch := {}
	for ch in CHANNELS:
		by_ch[ch] = int(get(ch))
	var ok := _pay_now(cost, moved)
	_relock(moved, by_ch)
	for ch in CHANNELS:
		if int(get(ch)) < int(free[ch]) and origins.has(ch):
			_trace(ch, int(free[ch]) - int(get(ch)), int(get(ch)))
	wanted = usual
	_put_back(aside)
	return ok


func _pay_now(cost: ManaCost, moved: Dictionary) -> bool:
	var before := {"W": w, "U": u, "B": b, "R": r, "G": g, "C": colorless}
	spent_total += cost.cmc()
	_note_spent(before)
	for pc in CHANNELS:
		_use(pc, int(cost.get(pc)), spend_snow and cost.snow == 0)
	## (what's left of the mana that can't pay for generic costs is out of reach till that is paid)
	var held := {}
	for tch in _tied:
		held[tch] = maxi(0, int(_tied[tch]) - int(cost.get(tch)))
		set(tch, int(get(tch)) - int(held[tch]))
	var cold_due := cost.snow
	for sc in ["colorless", "w", "u", "b", "r", "g"]:
		var cold_n := mini(cold_due, mini(int(snowy.get(sc, 0)), int(get(sc))))
		_use(sc, cold_n, true)
		cold_due -= cold_n
	var remain := cost.generic
	if spend_snow:
		for sc2 in ["colorless", "w", "u", "b", "r", "g"]:
			var more_n := mini(remain, mini(int(snowy.get(sc2, 0)), int(get(sc2))))
			_use(sc2, more_n, true)
			remain -= more_n
	## (generic is paid from unlocked restricted mana first, up to what of it is left after the colored part)
	for ch in moved.keys():
		var spent_colored := int(cost.get(ch)) if ch != "colorless" else int(cost.colorless)
		var left_r := maxi(0, int((moved[ch] as Dictionary).n) - spent_colored)
		var use_r := mini(mini(left_r, remain), int(get(ch)))
		_use(ch, use_r)
		remain -= use_r
	if not wanted.is_empty():
		for wc in ["colorless", "w", "u", "b", "r", "g"]:
			var some := clampi(wanted_in(wc) - int(cost.get(wc)), 0, remain)
			remain = remain - some + _take_generic(some, wc)
	if spread:
		for nc in ["w", "u", "b", "r", "g"]:
			if remain > 0 and int(cost.get(nc)) == 0 and int(get(nc)) > 0:
				remain = remain - 1 + _take_generic(1, nc)
	remain = _take_generic(remain, "colorless")
	## (from the color there is most of, so that the others stay)
	while remain > 0:
		var most := ""
		for ch in ["w", "u", "b", "r", "g"]:
			if int(get(ch)) > 0 and (most == "" or int(get(ch)) - (1000 if keep.has(ch) else 0) > int(get(most)) - (1000 if keep.has(most) else 0)):
				most = ch
		if most == "":
			break
		_take_generic(1, most)
		remain -= 1
	for hch in held:
		set(hch, int(get(hch)) + int(held[hch]))
	var after := {"W": w, "U": u, "B": b, "R": r, "G": g, "C": colorless}
	for k in after.keys():
		if int(after[k]) < int(_spent_before[k]):
			if k != "C":
				spent_colors[k] = true
			## (how much of each, for adamant: "if at least three blue mana was spent")
			spent_amounts[k] = int(spent_amounts.get(k, 0)) + int(_spent_before[k]) - int(after[k])
	return remain == 0 and cold_due == 0


## Colors ("b") that generic mana is paid with last: what the ability being paid for makes ("{1}: Add {B}.").
var keep: Array = []
var _spent_before: Dictionary = {}


func _note_spent(before: Dictionary) -> void:
	_spent_before = before


func _take_generic(remain: int, channel: String) -> int:
	if remain <= 0:
		return 0
	var use := mini(int(get(channel)), remain)
	_use(channel, use)
	return remain - use
