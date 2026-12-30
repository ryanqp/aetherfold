class_name DeckList
extends Resource

@export var commander_oracle_ids: PackedStringArray = PackedStringArray()
## {name, count, printing?}: "printing" is the edition the deck list chose (NormalizedDeck), for the card's art only.
@export var library: Array[Dictionary] = []
## Commander name -> printing ({set, collector_number, scryfall_id}), when the deck list says.
@export var commander_printings: Dictionary = {}
## {name, printing?}: the companion waiting outside the game, empty without one.
@export var companion: Dictionary = {}
