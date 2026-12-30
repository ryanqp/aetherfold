class_name ManaCost
extends Resource

var generic: int = 0
var w: int = 0
var u: int = 0
var b: int = 0
var r: int = 0
var g: int = 0
var colorless: int = 0
## Cost side only: {S} symbols, each paid with one mana of any type that came from a snow source (CR 107.4h).
var snow: int = 0
## Produced mana only: one entry per mana whose color is picked when it is made. Each entry lists the
## allowed colors ("W","U","B","R","G"), or ["CI"] for "a color in your commander's color identity".
var choices: Array = []
## Cost side only: hybrid and Phyrexian symbols. One entry per symbol, each a list of the ways to pay it:
## a color letter, "2" (two generic, {2/W}) or "P" (2 life, {B/P}). Resolved to plain pips by RulesEngine.
var hybrid: Array = []
## Produced mana only: no two of the picked colors are the same ("Add two mana of different colors"), written {DIFF} in the mana text.
var differ := false
## Cost side only: number of {X} symbols (an activated ability's X is chosen as it is activated).
var x: int = 0
## Cost side only: the one color X may be paid with ("Spend only black mana on X."), "" for any mana.
var x_only := ""


static func parse(s: String) -> ManaCost:
	var c := ManaCost.new()
	if s.is_empty():
		return c
	## Adventure, split and double-faced cards list both faces ("{2}{B} // {B}"); the front face is cast.
	var cut := s.find(" // ")
	if cut >= 0:
		s = s.substr(0, cut)
	var re := RegEx.new()
	re.compile("\\{([^}]+)\\}")
	for m in re.search_all(s):
		var tok := m.get_string(1)
		if tok.contains("/") and not tok.contains("|"):
			c.hybrid.append(Array(tok.split("/")))
		elif tok == "CI":
			c.choices.append(["CI"])
		elif tok.contains("|"):
			c.choices.append(Array(tok.split("|")))
		elif tok.is_valid_int():
			c.generic += int(tok)
		else:
			match tok:
				"W":
					c.w += 1
				"U":
					c.u += 1
				"B":
					c.b += 1
				"R":
					c.r += 1
				"G":
					c.g += 1
				"C":
					c.colorless += 1
				"X":
					c.x += 1
				"DIFF":
					c.differ = true
				"S":
					c.snow += 1
				_:
					pass
	return c


func cmc() -> int:
	var n := generic + w + u + b + r + g + colorless + snow + choices.size()
	for h in hybrid:
		n += 2 if (h as Array).has("2") else 1
	return n


## The cost of a card from its printed cost and mana value. Symbols the parser doesn't know still count
## toward the printed total as generic, except on two-faced cards whose total is the front face.
static func for_card(mana_cost: String, printed_cmc: int) -> ManaCost:
	var c := parse(mana_cost)
	if not mana_cost.contains("//"):
		c.generic += maxi(0, printed_cmc - c.cmc())
	return c


## This cost with `n` less generic mana and one less of each colour in `colored` ("{B}"), never below nothing (CR 118.7).
func less(n: int, colored: String = "") -> ManaCost:
	var c := duplicate_cost()
	c.generic = maxi(0, c.generic - n)
	if colored != "":
		var off := ManaCost.parse(colored)
		c.w = maxi(0, c.w - off.w)
		c.u = maxi(0, c.u - off.u)
		c.b = maxi(0, c.b - off.b)
		c.r = maxi(0, c.r - off.r)
		c.g = maxi(0, c.g - off.g)
	return c


## This cost reduced by a whole mana cost: each colored mana takes away one of its color, or a generic one when the cost asks for none
## (CR 118.7c). `only_colored`: "This effect reduces only the amount of colored mana you pay."
func minus(off: ManaCost, only_colored: bool = false) -> ManaCost:
	var c := duplicate_cost()
	var spare := off.generic
	var pips: Array = []
	for k in ["w", "u", "b", "r", "g", "colorless"]:
		for _i in int(off.get(k)):
			pips.append([k])
	for h in off.hybrid:
		pips.append((h as Array).map(func(s: Variant) -> String: return str(s).to_lower()))
	for pip in pips:
		var hit := false
		for k in pip:
			if not hit and k in ["w", "u", "b", "r", "g", "colorless"] and int(c.get(k)) > 0:
				c.set(k, int(c.get(k)) - 1)
				hit = true
		for hi in c.hybrid.size():
			if not hit and (c.hybrid[hi] as Array).any(func(s: Variant) -> bool: return (pip as Array).has(str(s).to_lower())):
				c.hybrid.remove_at(hi)
				hit = true
				break
		if not hit:
			spare += 1
	if not only_colored:
		c.generic = maxi(0, c.generic - spare)
	return c


## `n` more mana, for the X that was named (CR 107.3).
## Whether each color may pay for at most one of the hybrid symbols ("No more than one mana of each color may be spent this way.")
var apart: bool = false


func name_x(n: int) -> void:
	if x_only.length() > 1:
		for i in n:
			hybrid.append(Array(x_only.to_upper().split("")))
	elif x_only != "":
		set(x_only.to_lower(), int(get(x_only.to_lower())) + n)
	else:
		generic += n


func is_zero() -> bool:
	return cmc() == 0 and hybrid.is_empty()


func absorb(other: ManaCost) -> void:
	if other == null:
		return
	generic += other.generic
	w += other.w
	u += other.u
	b += other.b
	r += other.r
	g += other.g
	colorless += other.colorless
	snow += other.snow
	choices.append_array(other.choices)
	differ = differ or other.differ
	hybrid.append_array(other.hybrid)
	x += other.x
	if other.x_only != "":
		x_only = other.x_only


func to_text() -> String:
	var s := ""
	if generic > 0:
		s += "{%d}" % generic
	for _i in w:
		s += "{W}"
	for _i in u:
		s += "{U}"
	for _i in b:
		s += "{B}"
	for _i in r:
		s += "{R}"
	for _i in g:
		s += "{G}"
	for _i in colorless:
		s += "{C}"
	for _i in snow:
		s += "{S}"
	return s


func duplicate_cost() -> ManaCost:
	var c := ManaCost.new()
	c.generic = generic
	c.w = w
	c.u = u
	c.b = b
	c.r = r
	c.g = g
	c.colorless = colorless
	c.snow = snow
	c.choices = choices.duplicate(true)
	c.hybrid = hybrid.duplicate(true)
	c.differ = differ
	c.x = x
	c.x_only = x_only
	c.apart = apart
	return c
