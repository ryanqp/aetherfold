extends RefCounted
## The names "originally printed in" the Arabian Nights (ARN), Antiquities (ATQ) and Homelands (HML) expansions, as the rules list them (CR 206.3a-c):
## City in a Bottle, Golgothian Sylex and Apocalypse Chime ask for them. Query `first_in`. Names in lower case.
## No class_name: preload it (FirstSets).

const NAMES := {
	"ARN": ["abu ja'far", "aladdin", "aladdin's lamp", "aladdin's ring", "ali baba", "ali from cairo", "army of allah", "bazaar of baghdad", "bird maiden",
		"bottle of suleiman", "brass man", "camel", "city in a bottle", "city of brass", "cuombajj witches", "cyclone", "dancing scimitar", "dandân", "desert",
		"desert nomads", "desert twister", "diamond valley", "drop of honey", "ebony horse", "elephant graveyard", "el-hajjâj", "erg raiders", "erhnam djinn",
		"eye for an eye", "fishliver oil", "flying carpet", "flying men", "ghazbán ogre", "giant tortoise", "guardian beast", "hasran ogress", "hurr jackal",
		"ifh-biff efreet", "ifh-bíff efreet", "island fish jasconius", "island of wak-wak", "jandor's ring", "jandor's saddlebags", "jeweled bird", "jihad", "junún efreet",
		"juzám djinn", "khabál ghoul", "king suleiman", "kird ape", "library of alexandria", "magnetic mountain", "merchant ship", "metamorphosis",
		"mijae djinn", "moorish cavalry", "nafs asp", "oasis", "old man of the sea", "oubliette", "piety", "pyramids", "repentant blacksmith", "ring of ma'rûf",
		"rukh egg", "sandals of abdallah", "sandstorm", "serendib djinn", "serendib efreet", "shahrazad", "sindbad", "singing tree", "sorceress queen",
		"stone-throwing devils", "unstable mutation", "war elephant", "wyluli wolf", "ydwen efreet"],
	"ATQ": ["amulet of kroog", "argivian archaeologist", "argivian blacksmith", "argothian pixies", "argothian treefolk", "armageddon clock", "artifact blast",
		"artifact possession", "artifact ward", "ashnod's altar", "ashnod's battle gear", "ashnod's transmogrant", "atog", "battering ram", "bronze tablet",
		"candelabra of tawnos", "circle of protection: artifacts", "citanul druid", "clay statue", "clockwork avian", "colossus of sardia", "coral helm",
		"crumble", "cursed rack", "damping field", "detonate", "drafna's restoration", "dragon engine", "dwarven weaponsmith", "energy flux", "feldon's cane",
		"gaea's avenger", "gate to phyrexia", "goblin artisans", "golgothian sylex", "grapeshot catapult", "haunting wind", "hurkyl's recall", "ivory tower",
		"jalum tome", "martyrs of korlis", "mightstone", "millstone", "mishra's factory", "mishra's war machine", "mishra's workshop", "obelisk of undoing",
		"onulet", "orcish mechanics", "ornithopter", "phyrexian gremlins", "power artifact", "powerleech", "priest of yawgmoth", "primal clay", "the rack",
		"rakalite", "reconstruction", "reverse polarity", "rocket launcher", "sage of lat-nam", "shapeshifter", "shatterstorm", "staff of zegon", "strip mine",
		"su-chi", "tablet of epityr", "tawnos's coffin", "tawnos's wand", "tawnos's weaponry", "tetravus", "titania's song", "transmute artifact", "triskelion",
		"urza's avenger", "urza's chalice", "urza's mine", "urza's miter", "urza's power plant", "urza's tower", "wall of spears", "weakstone",
		"xenic poltergeist", "yawgmoth demon", "yotian soldier"],
	"HML": ["abbey gargoyles", "abbey matron", "aether storm", "aliban's tower", "ambush", "ambush party", "anaba ancestor", "anaba bodyguard", "anaba shaman",
		"anaba spirit crafter", "an-havva constable", "an-havva inn", "an-havva township", "an-zerrin ruins", "apocalypse chime", "autumn willow",
		"aysen abbey", "aysen bureaucrats", "aysen crusader", "aysen highway", "baki's curse", "baron sengir", "beast walkers", "black carriage",
		"broken visage", "carapace", "castle sengir", "cemetery gate", "chain stasis", "chandler", "clockwork gnomes", "clockwork steed", "clockwork swarm",
		"coral reef", "dark maze", "daughter of autumn", "death speakers", "didgeridoo", "drudge spell", "dry spell", "dwarven pony", "dwarven sea clan",
		"dwarven trader", "ebony rhino", "eron the relentless", "evaporate", "faerie noble", "feast of the unicorn", "feroz's ban", "folk of an-havva",
		"forget", "funeral march", "ghost hounds", "giant albatross", "giant oyster", "grandmother sengir", "greater werewolf", "hazduhr the abbot",
		"headstone", "heart wolf", "hungry mist", "ihsan's shade", "irini sengir", "ironclaw curse", "jinx", "joven", "joven's ferrets", "joven's tools",
		"koskun falls", "koskun keep", "labyrinth minotaur", "leaping lizard", "leeches", "mammoth harness", "marjhan", "memory lapse", "merchant scroll",
		"mesa falcon", "mystic decree", "narwhal", "orcish mine", "primal order", "prophecy", "rashka the slayer", "reef pirates", "renewal", "retribution",
		"reveka, wizard savant", "root spider", "roots", "roterothopter", "rysorian badger", "samite alchemist", "sea sprite", "sea troll", "sengir autocrat",
		"sengir bats", "serra aviary", "serra bestiary", "serra inquisitors", "serra paladin", "serrated arrows", "shrink", "soraya the falconer",
		"spectral bears", "timmerian fiends", "torture", "trade caravan", "truce", "veldrane of sengir", "wall of kelp", "willow faerie", "willow priestess",
		"winter sky", "wizards' school"],
}


static func has(which: String, name: String) -> bool:
	return (NAMES.get(which, []) as Array).has(name.to_lower())
