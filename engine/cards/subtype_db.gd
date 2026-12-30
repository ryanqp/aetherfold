class_name SubtypeDb
extends RefCounted

## The subtypes that exist (CR 205.3g-n: artifact, enchantment, land, planeswalker, spell and creature types), taken from the type
## lines of the Commander-legal catalog plus the types only tokens have (Servo, Scion, Pincher ...). The Oracle reader looks a word
## up here before it treats it as a subtype: a word that isn't one ("historic", "nonbasic", "without") would match nothing, and the
## line would count as read while doing nothing in play. When a set adds a type, add it here (tools: an unread "Foo creature" line).

const NAMES: PackedStringArray = [
	"Adventure", "Advisor", "Aenar", "Aetherborn", "Ajani", "Alien", "Ally", "Aminatou", "Andorian", "Android", "Angel", "Angrath",
	"Antelope", "Ape", "Arcane", "Archer", "Archon", "Arlinn", "Armadillo", "Army", "Artificer", "Arzakon", "Ashiok", "Assassin",
	"Assembly-Worker", "Astartes", "Atog", "Attraction", "Aura", "Aurochs", "Avatar", "Azra", "Background", "Badger", "Bahamut",
	"Bajoran", "Balloon", "Barbarian", "Bard", "Basilisk", "Basri", "Bat", "Bear", "Beast", "Beaver", "Beeble", "Beholder",
	"Berserker", "Betazoid", "Bird", "Bison", "Blinkmoth", "Blood", "Boar", "Bobblehead", "Bolas", "Bolian", "Book", "Borg",
	"Brikar", "Bringer", "Brushwagg", "C'tan", "Caitian", "Calix", "Camarid", "Camel", "Capybara", "Cardassian", "Caribou",
	"Carrier", "Cartouche", "Case", "Cat", "Cave", "Centaur", "Chandra", "Child", "Chimera", "Citizen", "Class", "Cleric", "Clown",
	"Clue", "Cockatrice", "Comet", "Communicator", "Construct", "Coward", "Coyote", "Crab", "Crocodile", "Curse", "Cursed",
	"Custodes", "Cyberman", "Cyclops", "Dack", "Dakkon", "Dalek", "Daretti", "Dauthi", "Davriel", "Dellian", "Demigod", "Demon",
	"Denobulan", "Desert", "Deserter", "Detective", "Devil", "Dihada", "Dinosaur", "Djinn", "Doctor", "Dog", "Domri", "Dovin",
	"Dragon", "Drake", "Dreadnought", "Drix", "Drone", "Druid", "Dryad", "Dwarf", "Dyfed", "Echidna", "Edosian", "Efreet", "Egg",
	"El-Aurian", "Elder", "Eldrazi", "Elemental", "Elephant", "Elf", "Elk", "Ellywick", "Elminster", "Elspeth", "Employee",
	"Equipment", "Estrid", "Eternal", "Excalbian", "Eye", "Faerie", "Ferengi", "Feroz", "Ferret", "Fish", "Flagbearer", "Food",
	"Forest", "Fortification", "Fox", "Fractal", "Freyalise", "Frog", "Fungus", "Gamer", "Gamma", "Gargoyle", "Garruk", "Gate",
	"Germ", "Giant", "Gideon", "Giraffe", "Gith", "Glimmer", "Gnoll", "Gnome", "Goat", "Goblin", "God", "Gold", "Golem", "Gorgon",
	"Gorn", "Graveborn", "Greensleeves", "Gremlin", "Griffin", "Grist", "Guest", "Guff", "Hag", "Halfling", "Hamster", "Harpy",
	"Hedgehog", "Hellion", "Hero", "Hippo", "Hippogriff", "Hirogen", "Homarid", "Homunculus", "Horror", "Horse", "Huatli", "Human",
	"Hydra", "Hyena", "Illusion", "Illyrian", "Imp", "Incarnation", "Incubator", "Inhuman", "Inkling", "Inquisitor", "Insect",
	"Island", "Jace", "Jackal", "Jared", "Jaya", "Jellyfish", "Jem'Hadar", "Jeska", "Juggernaut", "Junk", "Kaito", "Kangaroo",
	"Karn", "Kasmina", "Kavu", "Kaya", "Kelpien", "Kiora", "Kirin", "Kithkin", "Klingon", "Knight", "Kobold", "Kor", "Koth",
	"Kraken", "Kree", "Kwejian", "Lair", "Lamia", "Lammasu", "Lander", "Lanthanite", "Leech", "Lemur", "Lesson", "Leviathan",
	"Lhurgoyf", "Licid", "Liliana", "Lizard", "Llama", "Lobster", "Locus", "Lolth", "Lukka", "Manticore", "Map", "Masticore", "Medusan",
	"Melkotian", "Mercenary", "Merfolk", "Metathran", "Mine", "Minion", "Minotaur", "Minsc", "Mite", "Mole", "Monger", "Mongoose",
	"Monk", "Monkey", "Moogle", "Moonfolk", "Mordenkainen", "Mount", "Mountain", "Mouse", "Mutagen", "Mutant", "Myr", "Mystic",
	"Na'kuhl", "Nahiri", "Narset", "Nautilus", "Necron", "Nephilim", "Nightmare", "Nightstalker", "Niko", "Ninja", "Nissa",
	"Nixilis", "Noble", "Noggle", "Nomad", "Nymph", "Ocampa", "Octopus", "Officer", "Ogre", "Oko", "Omen", "Ooze", "Orb", "Orc",
	"Orgg", "Orion", "Otter", "Ouphe", "Ox", "Oyster", "Pangolin", "Peasant", "Pegasus", "Pentavite", "Performer", "Pest",
	"Phelddagrif", "Phoenix", "Phyrexian", "Pilot", "Pincher", "Pirate", "Plains", "Plan", "Planet", "Plant", "Platypus", "Porcupine",
	"Possum", "Power-Plant", "Powerstone", "Praetor", "Primarch", "Prism", "Processor", "Qu", "Quintorius", "Rabbit", "Raccoon",
	"Ral", "Ranger", "Rat", "Rebel", "Reflection", "Rhino", "Rigger", "Robot", "Rogue", "Role", "Romulan", "Room", "Rowan", "Rune",
	"Sable", "Saga", "Saheeli", "Salamander", "Samurai", "Samut", "Sand", "Saproling", "Sarkhan", "Satyr", "Scarecrow",
	"Scientist", "Scion", "Scorpion", "Scout", "Sculpture", "Seal", "Serf", "Serpent", "Serra", "Servo", "Shade", "Shaman",
	"Shapeshifter", "Shard", "Shark", "Sheep", "Shi'ar", "Shrine", "Siege", "Sifa", "Siren", "Sivitri", "Skeleton", "Skrull",
	"Skunk", "Slith", "Sliver", "Sloth", "Slug", "Snail", "Snake", "Soldier", "Soltari", "Sorcerer", "Sorin", "Spacecraft",
	"Spawn", "Specter", "Spellshaper", "Sphere", "Sphinx", "Spider", "Spike", "Spirit", "Splinter", "Sponge", "Spy", "Squid",
	"Squirrel", "Starfish", "Stone", "Surrakar", "Survivor", "Swamp", "Symbiote", "Synth", "Szat", "Talaxian", "Talosian",
	"Tamarian", "Tamiyo", "Tasha", "Teferi", "Tellarite", "Tentacle", "Tetravite", "Teyo", "Tezzeret", "Thalakos", "Tholian",
	"Thomil", "Thopter", "Thrull", "Tibalt", "Tiefling", "Tosk", "Tower", "Town", "Toy", "Trap", "Treasure", "Treefolk", "Tribble",
	"Trill", "Trilobite", "Triskelavite", "Troll", "Turtle", "Tyranid", "Tyvar", "Ugin", "Unicorn", "Urza", "Urza's", "Utrom",
	"Vampire", "Varmint", "Vau-N'Akat", "Vedalken", "Vehicle", "Venser", "Villain", "Vivien", "Volver", "Vorta", "Vraska",
	"Vronos", "Vulcan", "Wall", "Walrus", "Warlock", "Warrior", "Weasel", "Weird", "Werewolf", "Whale", "Windgrace", "Wizard",
	"Wolf", "Wolverine", "Wombat", "Worm", "Worzel", "Wraith", "Wrenn", "Wurm", "Xenagos", "Xindi", "Yanggu", "Yanling", "Yeti",
	"Zariel", "Zombie", "Zubera"
]

## Subtypes of noncreature things: a changeling isn't one of these (CR 702.73a says every *creature* type).
const NOT_CREATURE_TYPES: PackedStringArray = [
	"Attraction", "Blood", "Bobblehead", "Clue", "Equipment", "Food", "Fortification", "Gold", "Incubator", "Junk", "Lander", "Map",
	"Mutagen", "Powerstone", "Shard", "Spacecraft", "Treasure", "Vehicle", "Aura", "Background", "Cartouche", "Case", "Class", "Curse",
	"Role", "Room", "Rune", "Saga", "Shrine", "Cave", "Desert", "Forest", "Gate", "Island", "Lair", "Locus", "Mine", "Mountain", "Plains",
	"Plan", "Planet", "Power-Plant", "Sphere", "Swamp", "Tower", "Town", "Urza's", "Adventure", "Arcane", "Lesson", "Omen", "Trap", "Siege",
]

const IRREGULAR := {
	"mice": "Mouse", "oxen": "Ox", "fungi": "Fungus", "homunculi": "Homunculus", "octopi": "Octopus", "pegasi": "Pegasus",
	"cyclopes": "Cyclops", "children": "Child", "wolves": "Wolf", "werewolves": "Werewolf", "elves": "Elf", "dwarves": "Dwarf",
	"time lord": "Time Lord", "time lords": "Time Lord",
}

static var _index: Dictionary = {}


## The subtype `word` names, in the spelling of a type line ("allies" -> "Ally", "Plains" -> "Plains", "mice" -> "Mouse"); "" when
## it isn't a subtype.
static func canonical(word: String) -> String:
	if _index.is_empty():
		_build()
	return str(_index.get(word.strip_edges().to_lower(), ""))


## How many creature types there are (a changeling is all of them).
static func creature_types() -> int:
	if _index.is_empty():
		_build()
	var all := {}
	for t in _index.values():
		if is_creature_type(str(t)):
			all[t] = true
	return all.size()


static func is_creature_type(subtype: String) -> bool:
	return canonical(subtype) == subtype and subtype != "" and not NOT_CREATURE_TYPES.has(subtype)


static func _build() -> void:
	## (plurals first, so that a singular that looks like another type's plural wins: "Plains", "Atog")
	for n in NAMES:
		var low := n.to_lower()
		_index[low + "s"] = n
		if low.ends_with("s") or low.ends_with("x") or low.ends_with("ch") or low.ends_with("sh") or low.ends_with("o"):
			_index[low + "es"] = n
		if low.ends_with("y"):
			_index[low.trim_suffix("y") + "ies"] = n
	for w in IRREGULAR:
		_index[w] = IRREGULAR[w]
	for n2 in NAMES:
		_index[n2.to_lower()] = n2
	## ("creatures you control of the chosen type", put this way by OracleIr._kinded: Query looks at what the source chose)
	_index["chosenkind"] = "$chosen"
	## ("creature that's a Wolf or a Werewolf": SplitWords.mixed)
	_index["mixedkind"] = "$mixed"
