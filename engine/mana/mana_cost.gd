class_name ManaCost
extends Resource

var generic: int = 0
var w: int = 0
var u: int = 0
var b: int = 0
var r: int = 0
var g: int = 0
var colorless: int = 0
## Produced mana only: one entry per mana whose color is picked when it is made. Each entry lists the
## allowed colors ("W","U","B","R","G"), or ["CI"] for "a color in your commander's color identity".
var choices: Array = []
## Cost side only: hybrid and Phyrexian symbols. One entry per symbol, each a list of the ways to pay it:
## a color letter, "2" (two generic, {2/W}) or "P" (2 life, {B/P}). Resolved to plain pips by RulesEngine.
var hybrid: Array = []
## Cost side only: number of {X} symbols (an activated ability's X is chosen as it is activated).
var x: int = 0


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
				## Snow mana (CR 107.4h) is paid as one generic: the pool doesn't track which mana came from snow sources.
				"S":
					c.generic += 1
				_:
					pass
	return c


func cmc() -> int:
	var n := generic + w + u + b + r + g + colorless + choices.size()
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
## (CR 118.7c).
func minus(off: ManaCost) -> ManaCost:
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
	c.generic = maxi(0, c.generic - spare)
	return c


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
	choices.append_array(other.choices)
	hybrid.append_array(other.hybrid)
	x += other.x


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
	c.choices = choices.duplicate(true)
	c.hybrid = hybrid.duplicate(true)
	c.x = x
	return c
