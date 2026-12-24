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


func empty() -> void:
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
func add_restricted(produced: ManaCost, spec: Dictionary, src_id: int) -> void:
	if produced == null:
		return
	for ch in CHANNELS:
		var amt := int(produced.get(ch)) + (int(produced.generic) if ch == "colorless" else 0)
		if amt > 0:
			restricted.append({"c": ch, "n": amt, "spec": spec, "src": src_id})


## Mana of one channel that could pay for the current payment: the unrestricted count plus restricted mana `spend_ok` allows.
func usable(ch: String) -> int:
	var n := int(get(ch))
	if spend_ok.is_valid():
		for e in restricted:
			if str((e as Dictionary).c) == ch and bool(spend_ok.call(e)):
				n += int((e as Dictionary).n)
	return n


## Moves the restricted mana that may pay for the current payment into the six counts; returns how much per channel (and which
## entries) so _relock can put back what wasn't spent.
func _unlock() -> Dictionary:
	var moved := {}
	if restricted.is_empty() or not spend_ok.is_valid():
		return moved
	for i in restricted.size():
		var e: Dictionary = restricted[i]
		if int(e.get("n", 0)) <= 0 or not bool(spend_ok.call(e)):
			continue
		var ch := str(e.c)
		set(ch, int(get(ch)) + int(e.n))
		var m: Dictionary = moved.get(ch, {"n": 0, "idx": []})
		m["n"] = int(m.n) + int(e.n)
		(m["idx"] as Array).append(i)
		moved[ch] = m
	return moved


## Takes the unlocked restricted mana back out of the six counts. After a payment (`spent`), what was spent of each channel is
## charged to the restricted mana first (it is the less flexible mana).
func _relock(moved: Dictionary, before: Dictionary) -> void:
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
	if not moved.is_empty():
		var keep: Array = []
		for e2 in restricted:
			if int((e2 as Dictionary).get("n", 0)) > 0:
				keep.append(e2)
		restricted = keep


func add_cost(produced: ManaCost) -> void:
	if produced == null:
		return
	w += produced.w
	u += produced.u
	b += produced.b
	r += produced.r
	g += produced.g
	colorless += produced.colorless + produced.generic


func can_pay(cost: ManaCost) -> bool:
	if cost == null:
		return true
	var moved := _unlock()
	var ok := _can_pay_now(cost)
	_relock(moved, {})
	return ok


func _can_pay_now(cost: ManaCost) -> bool:
	if w < cost.w or u < cost.u or b < cost.b or r < cost.r or g < cost.g:
		return false
	if colorless < cost.colorless:
		return false
	var leftover := (w - cost.w) + (u - cost.u) + (b - cost.b) + (r - cost.r) + (g - cost.g) + (colorless - cost.colorless)
	return leftover >= cost.generic


## Colors of mana spent since the last reset_spent() (sunburst, CR 702.44) and how much was spent (increment).
var spent_colors: Dictionary = {}
var spent_total: int = 0
## Mana spent since the last reset_spent(), by color letter (C for colorless): adamant (CR 207.2c).
var spent_amounts: Dictionary = {}


func reset_spent() -> void:
	spent_colors = {}
	spent_total = 0
	spent_amounts = {}
	spent_specs = []


func pay(cost: ManaCost) -> bool:
	if cost == null:
		return true
	var moved := _unlock()
	if not _can_pay_now(cost):
		_relock(moved, {})
		return false
	var by_ch := {}
	for ch in CHANNELS:
		by_ch[ch] = int(get(ch))
	var ok := _pay_now(cost, moved)
	_relock(moved, by_ch)
	return ok


func _pay_now(cost: ManaCost, moved: Dictionary) -> bool:
	var before := {"W": w, "U": u, "B": b, "R": r, "G": g, "C": colorless}
	spent_total += cost.cmc()
	_note_spent(before)
	w -= cost.w
	u -= cost.u
	b -= cost.b
	r -= cost.r
	g -= cost.g
	colorless -= cost.colorless
	var remain := cost.generic
	## (generic is paid from unlocked restricted mana first, up to what of it is left after the colored part)
	for ch in moved.keys():
		var spent_colored := int(cost.get(ch)) if ch != "colorless" else int(cost.colorless)
		var left_r := maxi(0, int((moved[ch] as Dictionary).n) - spent_colored)
		var use_r := mini(mini(left_r, remain), int(get(ch)))
		set(ch, int(get(ch)) - use_r)
		remain -= use_r
	remain = _take_generic(remain, "colorless")
	remain = _take_generic(remain, "w")
	remain = _take_generic(remain, "u")
	remain = _take_generic(remain, "b")
	remain = _take_generic(remain, "r")
	remain = _take_generic(remain, "g")
	var after := {"W": w, "U": u, "B": b, "R": r, "G": g, "C": colorless}
	for k in after.keys():
		if int(after[k]) < int(_spent_before[k]):
			if k != "C":
				spent_colors[k] = true
			## (how much of each, for adamant: "if at least three blue mana was spent")
			spent_amounts[k] = int(spent_amounts.get(k, 0)) + int(_spent_before[k]) - int(after[k])
	return remain == 0


var _spent_before: Dictionary = {}


func _note_spent(before: Dictionary) -> void:
	_spent_before = before


func _take_generic(remain: int, channel: String) -> int:
	if remain <= 0:
		return 0
	var have := 0
	match channel:
		"w":
			have = w
		"u":
			have = u
		"b":
			have = b
		"r":
			have = r
		"g":
			have = g
		"colorless":
			have = colorless
	var use := mini(have, remain)
	match channel:
		"w":
			w -= use
		"u":
			u -= use
		"b":
			b -= use
		"r":
			r -= use
		"g":
			g -= use
		"colorless":
			colorless -= use
	return remain - use
