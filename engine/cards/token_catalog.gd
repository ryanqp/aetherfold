class_name TokenCatalog
extends RefCounted

const GOBLIN_1_1_R := "goblin_1_1_r"
const DRAKE_2_2_U_FLYING := "drake_2_2_u_flying"
const SOLDIER_1_1_W := "soldier_1_1_w"
const TREASURE := "treasure"
const FOOD := "food"
const CLUE := "clue"
const INCUBATOR := "incubator"
const PHYREXIAN_0_0 := "phyrexian_0_0"


func definition_for(token_id: String) -> CardDefinition:
	var d := CardDefinition.new()
	match token_id:
		GOBLIN_1_1_R:
			d.name = "Goblin"
			d.type_line = "Token Creature — Goblin"
			d.oracle_text = ""
			d.power = "1"
			d.toughness = "1"
			d.colors = PackedStringArray(["R"])
			d.color_identity = PackedStringArray(["R"])
			return d
		DRAKE_2_2_U_FLYING:
			d.name = "Drake"
			d.type_line = "Token Creature — Drake"
			d.oracle_text = "Flying"
			d.power = "2"
			d.toughness = "2"
			d.colors = PackedStringArray(["U"])
			d.color_identity = PackedStringArray(["U"])
			d.keywords = PackedStringArray(["Flying"])
			return d
		SOLDIER_1_1_W:
			d.name = "Soldier"
			d.type_line = "Token Creature — Soldier"
			d.oracle_text = ""
			d.power = "1"
			d.toughness = "1"
			d.colors = PackedStringArray(["W"])
			d.color_identity = PackedStringArray(["W"])
			return d
		TREASURE:
			d.name = "Treasure"
			d.type_line = "Token Artifact — Treasure"
			d.oracle_text = "{T}, Sacrifice this artifact: Add one mana of any color."
			d.abilities = _abilities([{
				"ability_id": "treasure_mana",
				"kind": "MANA",
				"costs": [{"kind": "TAP"}, {"kind": "SACRIFICE_SELF"}],
				"targets": [],
				"effects": [{"kind": "ADD_MANA", "params": {"mana": "{W|U|B|R|G}"}}],
				"restrictions": [],
				"text": d.oracle_text,
			}])
			return d
		FOOD:
			d.name = "Food"
			d.type_line = "Token Artifact — Food"
			d.oracle_text = "{2}, {T}, Sacrifice this artifact: You gain 3 life."
			d.abilities = _abilities([{
				"ability_id": "food_life",
				"kind": "ACTIVATED",
				"costs": [{"kind": "MANA", "mana": "{2}"}, {"kind": "TAP"}, {"kind": "SACRIFICE_SELF"}],
				"targets": [],
				"effects": [{"kind": "GAIN_LIFE", "params": {"n": 3}}],
				"restrictions": [],
				"text": d.oracle_text,
			}])
			return d
		CLUE:
			d.name = "Clue"
			d.type_line = "Token Artifact — Clue"
			d.oracle_text = "{2}, Sacrifice this artifact: Draw a card."
			d.abilities = _abilities([{
				"ability_id": "clue_draw",
				"kind": "ACTIVATED",
				"costs": [{"kind": "MANA", "mana": "{2}"}, {"kind": "SACRIFICE_SELF"}],
				"targets": [],
				"effects": [{"kind": "DRAW", "params": {"n": 1}}],
				"restrictions": [],
				"text": d.oracle_text,
			}])
			return d
		"blood":
			d.name = "Blood"
			d.type_line = "Token Artifact — Blood"
			d.oracle_text = "{1}, {T}, Discard a card, Sacrifice this artifact: Draw a card."
			d.abilities = _abilities([{
				"ability_id": "blood_draw",
				"kind": "ACTIVATED",
				"costs": [{"kind": "MANA", "mana": "{1}"}, {"kind": "TAP"}, {"kind": "DISCARD"}, {"kind": "SACRIFICE_SELF"}],
				"targets": [],
				"effects": [{"kind": "DRAW", "params": {"n": 1}}],
				"restrictions": [],
				"text": d.oracle_text,
			}])
			return d
		"map":
			d.name = "Map"
			d.type_line = "Token Artifact — Map"
			d.oracle_text = "{1}, {T}, Sacrifice this artifact: Target creature you control explores. Activate only as a sorcery."
			d.abilities = _abilities([{
				"ability_id": "map_explore",
				"kind": "ACTIVATED",
				"costs": [{"kind": "MANA", "mana": "{1}"}, {"kind": "TAP"}, {"kind": "SACRIFICE_SELF"}],
				"targets": [{"id": 0, "kind": "PERMANENT", "count": 1, "query": {"type": "creature", "controller": "SOURCE_CONTROLLER"}}],
				"effects": [{"kind": "EXPLORE", "params": {"target": 0}}],
				"restrictions": ["SORCERY_SPEED"],
				"text": d.oracle_text,
			}])
			return d
		"junk":
			d.name = "Junk"
			d.type_line = "Token Artifact — Junk"
			d.oracle_text = "{T}, Sacrifice this artifact: Exile the top card of your library. You may play it this turn. Activate only as a sorcery."
			d.abilities = _abilities([{
				"ability_id": "junk_play",
				"kind": "ACTIVATED",
				"costs": [{"kind": "TAP"}, {"kind": "SACRIFICE_SELF"}],
				"targets": [],
				"effects": [{"kind": "EXILE_TOP", "params": {"n": 1, "may_play": "END_OF_TURN"}}],
				"restrictions": ["SORCERY_SPEED"],
				"text": d.oracle_text,
			}])
			return d
		INCUBATOR:
			d.name = "Incubator"
			d.type_line = "Token Artifact — Incubator"
			d.oracle_text = "{2}: Transform this artifact."
			d.abilities = _abilities([{
				"ability_id": "incubator_flip",
				"kind": "ACTIVATED",
				"costs": [{"kind": "MANA", "mana": "{2}"}],
				"targets": [],
				"effects": [{"kind": "INCUBATOR_FLIP", "params": {}}],
				"restrictions": [],
				"text": d.oracle_text,
			}])
			## (a double-faced token, so "transform target Incubator token" turns it over too, CR 111.10i)
			d.back_face = definition_for(PHYREXIAN_0_0)
			return d
		PHYREXIAN_0_0:
			d.name = "Phyrexian"
			d.type_line = "Token Artifact Creature — Phyrexian"
			d.oracle_text = ""
			d.power = "0"
			d.toughness = "0"
			return d
		"powerstone":
			## "{T}: Add {C}. This mana can't be spent to cast a nonartifact spell." (abilities and artifact spells may use it)
			d.name = "Powerstone"
			d.type_line = "Token Artifact — Powerstone"
			d.oracle_text = "{T}: Add {C}. This mana can't be spent to cast a nonartifact spell."
			d.abilities = _abilities([{
				"ability_id": "powerstone_c",
				"kind": "MANA",
				"costs": [{"kind": "TAP"}],
				"targets": [],
				"effects": [{"kind": "ADD_MANA", "params": {"mana": "{C}"}}],
				"restrictions": [{"spend_only": {"query": {"type": "artifact"}, "abilities": true}}],
				"text": d.oracle_text,
			}])
			return d
		_:
			if TEXT_TOKENS.has(token_id):
				var row: Array = TEXT_TOKENS[token_id]
				d.name = str(row[0])
				d.type_line = str(row[1])
				d.oracle_text = str(row[2])
				if row.size() > 3:
					var more: Dictionary = row[3]
					d.mana_cost = str(more.get("cost", ""))
					d.cmc = ManaCost.parse(d.mana_cost).cmc()
					d.power = str(more.get("p", ""))
					d.toughness = str(more.get("t", ""))
					d.colors = PackedStringArray(more.get("colors", []))
					d.color_identity = d.colors
					d.keywords = PackedStringArray(more.get("keywords", []))
				d.abilities = OracleIr.translate_permanent(d)
				return d
			return null


## Named tokens whose rules are read from their text like any card's (CR 111.10): id -> [name, type line, rules].
const TEXT_TOKENS := {
	"lander": ["Lander", "Token Artifact — Lander", "{2}, {T}, Sacrifice this token: Search your library for a basic land card, put it onto the battlefield tapped, then shuffle."],
	"mutagen": ["Mutagen", "Token Artifact — Mutagen", "{1}, {T}, Sacrifice this token: Put a +1/+1 counter on target creature. Activate only as a sorcery."],
	"gold": ["Gold", "Token Artifact — Gold", "Sacrifice this artifact: Add one mana of any color."],
	"shard": ["Shard", "Token Enchantment — Shard", "{2}, Sacrifice this enchantment: Scry 1, then draw a card."],
	"vibranium": ["Vibranium", "Token Artifact — Vibranium", "Indestructible\n{T}: Add {C}. This mana can't be spent to cast a nonartifact spell.", {"keywords": ["Indestructible"]}],
	"heartwood": ["Heartwood", "Token Artifact — Heartwood", "{T}: Add {R} or {G}.", {"colors": ["R", "G"]}],
	"walker": ["Walker", "Token Creature — Zombie", "", {"p": "2", "t": "2", "colors": ["B"]}],
	## Tokens called after a card (CR 111.11): they have what that card has.
	"tarmogoyf": ["Tarmogoyf", "Token Creature — Lhurgoyf", "Tarmogoyf's power is equal to the number of card types among cards in all graveyards and its toughness is equal to that number plus 1.",
		{"cost": "{1}{G}", "p": "*", "t": "1+*", "colors": ["G"]}],
	"akroma, angel of wrath": ["Akroma, Angel of Wrath", "Token Legendary Creature — Angel", "Flying, first strike, vigilance, trample, haste, protection from black and from red",
		{"cost": "{5}{W}{W}{W}", "p": "6", "t": "6", "colors": ["W"], "keywords": ["Flying", "First strike", "Vigilance", "Trample", "Haste", "Protection"]}],
	"mutavault": ["Mutavault", "Token Land", "{T}: Add {C}.\n{1}: This land becomes a 2/2 creature with all creature types until end of turn. It's still a land."],
	"black lotus": ["Black Lotus", "Token Artifact", "{T}, Sacrifice this artifact: Add three mana of any one color.", {"cost": "{0}"}],
	"giant badger": ["Giant Badger", "Token Creature — Badger", "Whenever this creature blocks, it gets +2/+2 until end of turn.", {"cost": "{1}{G}{G}", "p": "2", "t": "2", "colors": ["G"]}],
	"lord of the pit": ["Lord of the Pit", "Token Creature — Demon", "Flying, trample\nAt the beginning of your upkeep, sacrifice a creature other than this creature. If you can't, this creature deals 7 damage to you.",
		{"cost": "{4}{B}{B}{B}", "p": "7", "t": "7", "colors": ["B"], "keywords": ["Flying", "Trample"]}],
	"gingerbrute": ["Gingerbrute", "Token Artifact Creature — Food Golem", "Haste\n{1}: This creature can't be blocked this turn except by creatures with haste.\n{2}, {T}, Sacrifice this creature: You gain 3 life.",
		{"cost": "{1}", "p": "1", "t": "1", "keywords": ["Haste"]}],
	## Role tokens (CR 111.10, 303.7): Auras; a player keeps only the newest one they control on a permanent (SbaManager._check_roles).
	"cursed_role": ["Cursed Role", "Token Enchantment — Aura Role", "Enchant creature\nEnchanted creature has base power and toughness 1/1."],
	"monster_role": ["Monster Role", "Token Enchantment — Aura Role", "Enchant creature\nEnchanted creature gets +1/+1 and has trample."],
	"royal_role": ["Royal Role", "Token Enchantment — Aura Role", "Enchant creature\nEnchanted creature gets +1/+1 and has ward {1}."],
	"sorcerer_role": ["Sorcerer Role", "Token Enchantment — Aura Role", "Enchant creature\nEnchanted creature gets +1/+1 and has \"Whenever this creature attacks, scry 1.\""],
	"virtuous_role": ["Virtuous Role", "Token Enchantment — Aura Role", "Enchant creature\nEnchanted creature gets +1/+1 for each enchantment you control."],
	"wicked_role": ["Wicked Role", "Token Enchantment — Aura Role", "Enchant creature\nEnchanted creature gets +1/+1.\nWhen this Aura is put into a graveyard from the battlefield, each opponent loses 1 life."],
	"young_hero_role": ["Young Hero Role", "Token Enchantment — Aura Role", "Enchant creature\nEnchanted creature has \"Whenever this creature attacks, if its toughness is 3 or less, put a +1/+1 counter on it.\""],
}


## A token described by the IR: {name, p, t, colors: ["G"], subtypes: ["Dinosaur"], keywords: ["Trample"],
## artifact: bool}. "Create a 3/3 green Dinosaur creature token with trample."
func from_spec(spec: Dictionary) -> CardDefinition:
	var d := CardDefinition.new()
	var subtypes: Array = spec.get("subtypes", [])
	d.name = str(spec.get("name", " ".join(PackedStringArray(subtypes))))
	var types := "Token Artifact Creature" if bool(spec.get("artifact", false)) else "Token Creature"
	d.type_line = "%s — %s" % [types, " ".join(PackedStringArray(subtypes))] if not subtypes.is_empty() else types
	## (a type line of its own: "Token Artifact — Equipment", "Token Land — Planet", "Token Legendary Creature — Dragon")
	if str(spec.get("type_line", "")) != "":
		d.type_line = str(spec["type_line"])
		if d.name == "":
			d.name = "Token"
	if spec.has("cost"):
		d.mana_cost = str(spec["cost"])
		d.cmc = ManaCost.parse(d.mana_cost).cmc()
	d.power = str(spec.get("p", "0"))
	d.toughness = str(spec.get("t", "0"))
	for c in spec.get("colors", []):
		d.colors.append(str(c))
		d.color_identity.append(str(c))
	for k in spec.get("keywords", []):
		d.keywords.append(str(k))
	d.oracle_text = ", ".join(d.keywords)
	## Toxic N (CR 702.164) is read from the token's text; "This token can't block." as a line of its own.
	if int(spec.get("toxic", 0)) > 0:
		d.keywords.append("Toxic")
		d.oracle_text = ("%s\nToxic %d" % [d.oracle_text, int(spec.toxic)]).strip_edges()
	if bool(spec.get("cant_block", false)):
		d.oracle_text = (d.oracle_text + "\nThis token can't block.").strip_edges()
	## Quoted rules ("... token with "When this creature dies, ..."): read like any permanent's text.
	var rules: Array = spec.get("rules", [])
	if not rules.is_empty():
		d.oracle_text = (d.oracle_text + "\n" + "\n".join(PackedStringArray(rules)).replace("~", "this token")).strip_edges()
	## Quoted rules, and keywords that are abilities of their own (decayed: "when it attacks, sacrifice it at end of combat").
	## (prowess too: "a 1/1 blue and red Otter creature token with prowess", CR 702.108)
	if not rules.is_empty() or d.keywords.has("Decayed") or d.keywords.has("Prowess"):
		d.abilities = OracleIr.translate_permanent(d)
	## A land token with a basic land type taps for that color (CR 305.6: Autumn Willow's Forest Dryad).
	if d.is_land():
		d.abilities.append_array(CardDatabase.new()._infer_basic_mana(d))
	return d


func _abilities(items: Array) -> Array:
	var loader := IrLoader.new()
	return loader.from_dict({"abilities": items})
